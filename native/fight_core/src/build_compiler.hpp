#pragma once

#include "pack_common.hpp"

#include <algorithm>
#include <cctype>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <memory>
#include <string>
#include <string_view>
#include <unordered_map>
#include <unordered_set>
#include <utility>
#include <vector>

namespace fc {
namespace build {

// ---------------------------------------------------------------- library IR (immutable once packed)

struct PassiveModSpec {
	ModKeyId mk = MK_L1;
	double factor = 1.0;
	bool is_ctx = false;
};

enum StaticModKind {
	SM_KHI_HUYET = 0,
	SM_LINH_LUC,
	SM_BODY_SHIELD,
	SM_DEFENSE,
	SM_WARD_EFF,
	SM_THAN_THUC,
	SM_STACK_EFF,
	SM_STACK_DUR,
	SM_LIFE_SKILL
};

struct StaticModLine {
	StaticModKind kind = SM_KHI_HUYET;
	double val = 0.0;
	int el_idx = MAXEL; // 0..k.nel-1 or MAXEL for "*"
	int kind_idx = 2;   // 0=buff, 1=debuff, 2="*"
	int32_t life_key = 0; // SM_LIFE_SKILL: life_key_hash("skill.<stat>")
};

struct LibWard {
	bool has_fields = false;
	bool own_slot = false;
	int model = WM_DRAIN;
	double payload[MAXDT];
	double payload_all = 0.0;
	double block = 0.0;
	double shield = 0.0;
	bool has_cost = false;
	double cost = 0.0;
	double drain_base = 0.0;
	double reserve = 0.0;
	double cooldown = 5.0;
	double up = 3.0;
	double evade = 0.0;

	LibWard() {
		for (int i = 0; i < MAXDT; i++) {
			payload[i] = 0.0;
		}
	}
};

struct LibEffectRecord {
	EffectDef def;
	bool fixed = false;
	// (action_idx, mod_entry_idx) pairs whose authored JSON value was bool (not scaled by count).
	std::vector<std::pair<size_t, size_t>> bool_mod_pos;
};

struct LibCountSpec {
	bool has_of = false;
	std::string of;
	bool has_cap = false;
	double cap = 0.0;
	bool has_exact = false;
	double exact_val = 0.0;
	bool has_role = false;
	std::string role;
	std::string art_tag;
	int minus = 0;
};

struct ArtTagGrantRule {
	int32_t if_tag_id = TAG_NONE;
	int if_element = -1;
	std::vector<int32_t> add_tags;
	int also_element = -1;
};

struct LibEffectEntry {
	bool not_run = false;
	std::vector<StaticModLine> lines_static;
	bool has_lines_passive = false;
	EffectDef lines_passive;
	double pool_more_body = 1.0;
	double pool_more_qi = 1.0;
	std::vector<std::pair<int, std::vector<int>>> stack_alias;
	bool no_ward = false;
	bool diagram_always = false;
	int32_t only_tag = TAG_NONE;
	bool has_count = false;
	LibCountSpec count_spec;
	std::vector<LibEffectRecord> records;
	std::vector<CounterDef> counters;
	std::vector<StateDef> states;
	std::vector<uint8_t> state_is_start;
	std::vector<StaticModLine> static_lines;
	double reserve = 0.0;
	bool is_pptb = false;
	bool is_sky_array = false;
	// Track C Lane C1 library effect metadata
	std::unordered_map<std::string, int> free_slots;
	double free_slots_min_cd = 0.0;
	bool body_as_l3 = false;
	bool has_x_art = false;
	std::vector<double> sm_defense_vals;
	std::vector<double> sm_ward_eff_vals;
	double unscoped_to_scope = 0.0;
	bool carried_ground = false;
	bool disable_full_set = false;
	std::vector<ArtTagGrantRule> art_tag_grants;
};

struct LibArtEntry {
	ArtDef art;
	double raw_c_art = 0.0;
	double raw_cost_share = 0.05;
	std::vector<int> req_root_has;
	std::vector<int> req_root_lacks;
	std::vector<EffectDef> effects;
	std::vector<CounterDef> counters;
	std::vector<StateDef> states;
	std::vector<uint8_t> state_is_start;
};

struct LibItemEntry {
	std::string role;
	std::vector<std::vector<std::string>> art_tags;
	std::vector<StaticModLine> static_lines;
	bool has_passive = false;
	EffectDef passive;
	std::vector<LibWard> wards;
	double reserve_total = 0.0;
	std::vector<StaticModLine> reserve_static_lines;
	std::vector<EffectDef> reserve_passives;
	std::vector<std::string> effect_shorts;
	std::vector<std::string> effect_shorts_lower;
};

struct LibSetBonus {
	int pieces = 2;
	bool has_pieces = false;
	std::vector<StaticModLine> static_lines;
	bool has_passive = false;
	EffectDef passive;
	bool has_record = false;
	EffectDef inline_record;
	bool has_effect = false;
	std::string effect_short;
};

struct LibSetEntry {
	std::string id;
	std::unordered_set<std::string> pieces;
	std::vector<LibSetBonus> bonuses;
};

struct LibraryData {
	// combat_library.constants
	std::vector<double> typical_ws = { 30.8, 37.9, 47.9, 62.5, 84.1 };
	std::vector<double> typical_block = { 15.0, 15.7, 16.4, 17.7, 19.2 };
	double w_ref = 2.587;
	double drain_44 = 0.2;
	double common_ward = 342.5;
	double layer_caps[5] = { 400.0, 300.0, 250.0, 150.0, 100.0 };
	double l1_soft[2] = { 200.0, 0.5 };
	double defence_layer_caps[4] = { 300.0, 250.0, 150.0, 100.0 };
	double crit_chance_cap = 0.5;
	double crit_mult_cap = 3.0;
	std::vector<int> slots_by_realm = { 3, 4, 5, 6, 7 };
	std::vector<int> ward_slots_by_realm = { 1, 1, 2, 3, 4 };
	double ward_slot_sense_step = 1.75;
	double cost_scale = 0.5;

	// file_defaults
	double file_crit[2] = { 0.15, 1.7 };
	double file_cost_share = 0.05;
	double file_cooldown = 3.0;
	double file_n_body = 1.0883;
	double file_n_qi = 1.053;
	double file_ward_layers[4] = { 40.0, 40.0, 20.0, 10.0 };
	double file_body_layers[4] = { 0.0, 0.0, 0.0, 0.0 };
	double file_drain_base = 0.328;
	double file_ws_floor = 0.1;
	double file_l1_floor = -90.0;
	double file_reserved_cap = 0.9;

	// combat_engine.K stack math constants & crafting_diagrams / items_sets constants
	double purity_stack_power = 0.002;
	double water_ice_share = 0.5;
	std::vector<double> body_as_l3_pts = { 35.0, 50.0, 70.0, 95.0, 125.0 };
	double carried_ground_shares[3] = { 1.0, 0.7, 0.5 };
	double node_cost_min_pct = -50.0;
	int set_bonus_min_pieces = 2;

	// Track C R8: PREP_CHOICES catalog (source_id -> spec)
	std::unordered_map<std::string, PrepChoiceSpec> prep_choices;

	// build_defaults snapshot
	Profile build_defaults;

	// CHARACTER_MODS + vocab
	std::unordered_map<std::string, PassiveModSpec> passive_mods;
	std::unordered_map<std::string, StaticModKind> static_mods;
	std::unordered_set<std::string> out_of_fight;
	std::unordered_map<std::string, int> scope_element;
	std::unordered_map<std::string, int> scope_dtype;
	std::unordered_map<std::string, EventId> event_alias;
	std::unordered_set<std::string> lib_art_keys;
	uint32_t base_element_mask = 0u; // bitmask of fire, water, earth, metal, wood

	// Pre-compiled tables
	std::unordered_map<std::string, LibArtEntry> arts;
	std::unordered_map<std::string, LibItemEntry> items;
	std::unordered_map<std::string, LibEffectEntry> effects;
	std::vector<LibSetEntry> sets;
};

// ---------------------------------------------------------------- internal helpers

namespace detail {

inline double at_realm_d(const std::vector<double> &v, int r, double def = 0.0) {
	if (v.empty()) {
		return def;
	}
	int idx = (r < 0) ? 0 : ((r >= static_cast<int>(v.size())) ? static_cast<int>(v.size()) - 1 : r);
	return v[static_cast<size_t>(idx)];
}

inline int at_realm_i(const std::vector<int> &v, int r, int def = 0) {
	if (v.empty()) {
		return def;
	}
	int idx = (r < 0) ? 0 : ((r >= static_cast<int>(v.size())) ? static_cast<int>(v.size()) - 1 : r);
	return v[static_cast<size_t>(idx)];
}

inline std::string to_ascii_lower(std::string_view s) {
	std::string out(s.size(), '\0');
	for (size_t i = 0; i < s.size(); i++) {
		unsigned char c = static_cast<unsigned char>(s[i]);
		out[i] = (c >= 'A' && c <= 'Z') ? static_cast<char>(c - 'A' + 'a') : static_cast<char>(c);
	}
	return out;
}

inline std::string split_effect_short(const std::string &name) {
	size_t pos = name.find(" (");
	return (pos == std::string::npos) ? name : name.substr(0, pos);
}

inline bool parse_strict_int(std::string_view s, int64_t &out) {
	if (s.empty()) {
		return false;
	}
	std::string tmp(s);
	char *endp = nullptr;
	long long v = std::strtoll(tmp.c_str(), &endp, 10);
	if (endp == tmp.c_str() || *endp != '\0') {
		return false;
	}
	out = static_cast<int64_t>(v);
	return true;
}

inline bool parse_strict_double(std::string_view s, double &out) {
	if (s.empty()) {
		return false;
	}
	std::string tmp(s);
	char *endp = nullptr;
	double v = std::strtod(tmp.c_str(), &endp);
	if (endp == tmp.c_str() || *endp != '\0' || !std::isfinite(v)) {
		return false;
	}
	out = v;
	return true;
}

inline bool is_allowed_build_key(std::string_view k) {
	static const std::unordered_set<std::string_view> kSet = {
		"name", "realm", "layers", "n_body", "n_qi", "ward", "arts", "items", "modifiers", "purity", "effects",
		"counters", "states", "unmodelled", "wards", "reserved", "stack_eff", "stack_dur", "body", "divine_sense",
		"stage_mult", "tree_effects", "tree_lines_on_sheet", "counts", "stack_alias", "no_ward", "diagram_always",
		"pill", "tech_layers", "tech_effects", "meters", "companions", "bonus_slots", "max_companions", "phu_bao",
		"diagram", "tags", "life", "free_slots", "prep_choices", "alt_arts", "chosen_tag",
		"art_guards", "plain_order"
	};
	return kSet.find(k) != kSet.end();
}

inline bool is_allowed_free_slot_kind(std::string_view k) {
	return k == "talisman" || k == "artifact_active" || k == "escape" || k == "pill" || k == "feint" || k == "palm";
}

inline bool art_matches_free_slot_kind(const Constants &k, const ArtDef &a, std::string_view kind) {
	if (kind == "talisman") {
		return a.is_talisman || a.has_talisman_tag;
	}
	if (kind == "escape") {
		if (a.escape > 0.0) {
			return true;
		}
	}
	int32_t tid = k.intern_tag(std::string(kind));
	return tid != TAG_NONE && std::find(a.tags.begin(), a.tags.end(), tid) != a.tags.end();
}

inline bool is_allowed_ward_key(std::string_view k) {
	static const std::unordered_set<std::string_view> kSet = {
		"model", "payload", "drain_base", "ws_base", "we", "layers", "block", "shield_prep_pts"
	};
	return kSet.find(k) != kSet.end();
}

inline bool is_allowed_body_key(std::string_view k) {
	return k == "block" || k == "resistance" || k == "shield" || k == "layers";
}

inline bool is_allowed_art_key(std::string_view k) {
	static const std::unordered_set<std::string_view> kSet = {
		"id", "c_art", "cost_share", "cooldown", "element", "kind", "buff", "debuff", "c_heal", "qi_restore",
		"cleanse", "x", "_comment", "tags", "guards", "statuses", "split", "soul_pct", "soul_part", "bypass",
		"pool", "convert", "hp_cost", "charges", "group", "steps", "empower", "escape", "movements",
		"movement_counter", "is_talisman", "talisman_tier", "talisman_stock", "talisman_ward_s",
		"talisman_ward_dur", "talisman_cleanse_share", "talisman_cleanse_curses", "talisman_template",
		"talisman_free_slot", "talisman_cost_cd_mult", "free_slot_kind", "extra_elements", "is_common_rolled",
		"has_user_guard", "adapted_copy"
	};
	return kSet.find(k) != kSet.end();
}

inline bool is_allowed_effect_key(std::string_view k, bool allow_fixed) {
	static const std::unordered_set<std::string_view> kSet = {
		"id", "on", "filter", "if", "scale", "limit", "chance", "held", "do", "name", "text", "source"
	};
	if (allow_fixed && k == "fixed") {
		return true;
	}
	return kSet.find(k) != kSet.end();
}

inline bool is_allowed_companion_key(std::string_view k) {
	return k == "c" || k == "dtype" || k == "cd" || k == "tags" || k == "comp_id" || k == "comp_name"
			|| k == "comp_kind" || k == "count" || k == "share_dr_applied";
}

inline bool is_allowed_status_key(std::string_view k) {
	return k == "id" || k == "stacks" || k == "chance" || k == "dur" || k == "cap" || k == "layer" || k == "tag"
			|| k == "crossing" || k == "no_lockout" || k == "every" || k == "cleanse_resist" || k == "dur_stack"
			|| k == "dtype";
}

inline bool is_allowed_raw_op(std::string_view s, CondOp &out) {
	if (s == ">=") {
		out = OP_GE;
	} else if (s == ">") {
		out = OP_GT;
	} else if (s == "<=") {
		out = OP_LE;
	} else if (s == "<") {
		out = OP_LT;
	} else if (s == "==") {
		out = OP_EQ;
	} else {
		return false;
	}
	return true;
}

inline double offence_m(const LibraryData &lib, const double x[5]) {
	double x1 = fmax_(lib.file_l1_floor, x[0]);
	double start = lib.l1_soft[0];
	double slope = lib.l1_soft[1];
	double x1e = (x1 <= start) ? x1 : (start + slope * (x1 - start));
	double m = 1.0 + fmin_(x1e, lib.layer_caps[0]) / 100.0;
	for (int i = 1; i < 5; i++) {
		m *= 1.0 + fmin_(fmax_(0.0, x[i]), lib.layer_caps[i]) / 100.0;
	}
	return m;
}

inline double defence_layers(const LibraryData &lib, const double y[4]) {
	double m = 1.0;
	for (int i = 0; i < 4; i++) {
		m *= 1.0 + fmin_(fmax_(0.0, y[i]), lib.defence_layer_caps[i]) / 100.0;
	}
	return m;
}

// ---------------------------------------------------------------- raw Effect / Cond / Read / Action compilers

inline bool compile_raw_read(const Constants &k, const std::string &key, ReadDef &out, std::string &err) {
	out = ReadDef();
	if (key == "time") {
		out.side = 2;
		out.key = RK_TIME;
		return true;
	}
	if (key.size() >= 6 && key.compare(0, 6, "event.") == 0) {
		out.side = 2;
		out.key = RK_EVENT;
		std::string param = key.substr(6);
		if (!fc::pack::parse_event_field(param, out.event_field)) {
			err = "unknown event readable: " + key;
			return false;
		}
		return true;
	}
	if (key.size() >= 4 && key.compare(0, 4, "tag.") == 0) {
		out.side = 2;
		out.key = RK_TAG;
		out.tag_id = k.intern_tag(key.substr(4));
		return true;
	}
	if (key.size() >= 6 && key.compare(0, 6, "cycle.") == 0) {
		out.side = 2;
		out.key = RK_CYCLE;
		int64_t n = 0;
		if (!parse_strict_int(std::string_view(key).substr(6), n) || n < 1) {
			err = "read " + key + ": cycle.<n> needs a whole n of at least 1";
			return false;
		}
		out.window_ms = n;
		return true;
	}

	size_t dot = key.find('.');
	if (dot == std::string::npos) {
		err = "unknown readable " + key;
		return false;
	}
	std::string_view side_sv(key.data(), dot);
	if (side_sv == "own") {
		out.side = 0;
	} else if (side_sv == "foe") {
		out.side = 1;
	} else {
		err = "unknown readable " + key;
		return false;
	}

	std::string_view rest(key.data() + dot + 1, key.size() - dot - 1);
	if (fc::pack::parse_simple_side_read(rest, out.key)) {
		return true;
	}

	auto starts_with = [](std::string_view sv, std::string_view pre) -> bool {
		return sv.size() >= pre.size() && sv.compare(0, pre.size(), pre) == 0;
	};

	if (starts_with(rest, "tech_layer.")) {
		out.key = RK_TECH_LAYER;
		std::string_view p = rest.substr(11);
		out.str_hash = fnv1a_64(p.data(), p.size());
		return true;
	}
	if (starts_with(rest, "layer.")) {
		std::string_view p = rest.substr(6);
		int lidx = fc::pack::parse_layer_idx(p);
		if (lidx < 0) {
			err = "read " + key + ": unknown layer";
			return false;
		}
		out.key = RK_LAYER;
		out.layer_idx = lidx;
		return true;
	}
	if (starts_with(rest, "has_tag.")) {
		std::string_view p = rest.substr(8);
		if (p.empty()) {
			err = "read " + key + ": missing tag";
			return false;
		}
		out.key = RK_HAS_TAG;
		out.tag_id = k.intern_tag(std::string(p));
		return true;
	}
	if (starts_with(rest, "life.")) {
		std::string_view p = rest.substr(5);
		if (p.empty()) {
			err = "read " + key + ": missing life key";
			return false;
		}
		out.key = RK_LIFE;
		out.life_key = life_key_hash(p.data(), p.size());
		return true;
	}
	if (rest == "overcap_res") {
		out.key = RK_OVERCAP_RES;
		out.dt = -1;
		return true;
	}
	if (starts_with(rest, "overcap_res.")) {
		std::string_view p = rest.substr(12);
		out.key = RK_OVERCAP_RES;
		if (p.empty() || p == "all") {
			out.dt = -1;
			return true;
		}
		int dt = fc::pack::index_of_name(k.dt_names, p);
		if (dt < 0) {
			int el = fc::pack::index_of_name(k.el_names, p);
			if (el >= 0 && el < MAXEL) {
				dt = k.elem_dt[el];
			}
		}
		if (dt < 0) {
			err = "read " + key + ": unknown dtype/element";
			return false;
		}
		out.dt = dt;
		return true;
	}
	if (starts_with(rest, "buff.") || starts_with(rest, "stack.")) {
		std::string_view p = starts_with(rest, "buff.") ? rest.substr(5) : rest.substr(6);
		int el = p.empty() ? -1 : fc::pack::index_of_name(k.el_names, p);
		if (el < 0) {
			err = "read " + key + ": unknown element";
			return false;
		}
		out.key = RK_BUFF;
		out.el = el;
		return true;
	}
	if (starts_with(rest, "debuff.")) {
		std::string_view p = rest.substr(7);
		int el = p.empty() ? -1 : fc::pack::index_of_name(k.el_names, p);
		if (el < 0) {
			err = "read " + key + ": unknown element";
			return false;
		}
		out.key = RK_DEBUFF;
		out.el = el;
		return true;
	}
	if (starts_with(rest, "status.")) {
		std::string_view p = rest.substr(7);
		int sid = fc::pack::index_of_status(k, p);
		if (sid < 0) {
			err = "read " + key + ": unknown status";
			return false;
		}
		out.key = RK_STATUS;
		out.sid = sid;
		return true;
	}
	if (starts_with(rest, "counter.")) {
		std::string_view p = rest.substr(8);
		out.key = RK_COUNTER;
		out.str_hash = fnv1a_64(p.data(), p.size());
		out.own_counter_idx = -1;
		return true;
	}
	if (starts_with(rest, "state.")) {
		std::string_view p = rest.substr(6);
		out.key = RK_STATE;
		out.str_hash = fnv1a_64(p.data(), p.size());
		return true;
	}
	if (starts_with(rest, "since.")) {
		std::string_view p = rest.substr(6);
		out.key = RK_SINCE;
		out.str_hash = fnv1a_64(p.data(), p.size());
		return true;
	}
	if (starts_with(rest, "step.")) {
		std::string_view p = rest.substr(5);
		out.key = RK_STEP;
		out.str_hash = fnv1a_64(p.data(), p.size());
		return true;
	}
	if (starts_with(rest, "lost_last.")) {
		std::string_view tail = rest.substr(10);
		size_t d1 = tail.find('.');
		if (d1 == std::string_view::npos) {
			err = "read " + key + ": lost_last.<hp|qi>.<seconds>";
			return false;
		}
		std::string_view what_sv = tail.substr(0, d1);
		std::string_view sec_sv = tail.substr(d1 + 1);
		double secs = 0.0;
		if ((what_sv != "hp" && what_sv != "qi") || !parse_strict_double(sec_sv, secs)) {
			err = "read " + key + ": lost_last.<hp|qi>.<seconds>";
			return false;
		}
		out.key = RK_LOST_LAST;
		out.lost_last_hp = (what_sv == "hp");
		out.window_ms = ms(secs);
		return true;
	}
	if (starts_with(rest, "counter_hours.")) {
		std::string_view p = rest.substr(14);
		out.key = RK_COUNTER_HOURS;
		out.str_hash = fnv1a_64(p.data(), p.size());
		out.own_counter_idx = -1;
		return true;
	}
	if (starts_with(rest, "counter_this_hour.")) {
		std::string_view p = rest.substr(18);
		out.key = RK_COUNTER_THIS_HOUR;
		out.str_hash = fnv1a_64(p.data(), p.size());
		out.own_counter_idx = -1;
		return true;
	}
	if (starts_with(rest, "fired_within.")) {
		// fired_within.<seconds>.<all|tag|group|art>[.<param>]
		// Match GDScript split("."): parts[0]=fired_within, parts[1]=seconds, parts[2]=what, parts[3..]=param
		std::vector<std::string_view> parts;
		size_t cur = 0;
		while (true) {
			size_t nx = rest.find('.', cur);
			if (nx == std::string_view::npos) {
				parts.push_back(rest.substr(cur));
				break;
			}
			parts.push_back(rest.substr(cur, nx - cur));
			cur = nx + 1;
		}
		if (parts.size() < 3) {
			err = "read " + key + ": fired_within.<seconds>.<all|tag|group|art>[.<value>]";
			return false;
		}
		double secs = 0.0;
		if (!parse_strict_double(parts[1], secs)) {
			err = "read " + key + ": bad seconds";
			return false;
		}
		std::string param;
		for (size_t i = 3; i < parts.size(); i++) {
			if (i > 3) {
				param.push_back('.');
			}
			param.append(parts[i].data(), parts[i].size());
		}
		out.key = RK_FIRED_WITHIN;
		out.window_ms = ms(secs);
		if (parts[2] == "all") {
			out.what = FW_ALL;
		} else if (parts[2] == "tag") {
			out.what = FW_TAG;
			out.tag_id = k.intern_tag(param);
		} else if (parts[2] == "group") {
			out.what = FW_GROUP;
			out.str_hash = fnv1a_64(param);
		} else if (parts[2] == "art") {
			out.what = FW_ART;
			out.str_hash = fnv1a_64(param);
		} else {
			err = "read " + key + ": fired_within.<seconds>.<all|tag|group|art>[.<value>]";
			return false;
		}
		return true;
	}

	err = "unknown readable " + key;
	return false;
}

template <typename Adapter>
inline bool compile_raw_cond(const Constants &k, const typename Adapter::Val &cv, CondDef &out, std::string &err) {
	using Val = typename Adapter::Val;
	if (!Adapter::is_dict(cv)) {
		err = "condition must be a Dictionary";
		return false;
	}
	out = CondDef();
	Val any_v;
	if (fc::pack::detail::try_get_field<Adapter>(cv, "any", any_v)) {
		if (!Adapter::is_array(any_v)) {
			err = "any condition must have Array";
			return false;
		}
		out.is_any = true;
		bool ok = true;
		Adapter::for_each_elem(any_v, [&](const Val &elem) -> bool {
			CondDef sub;
			if (!compile_raw_cond<Adapter>(k, elem, sub, err)) {
				ok = false;
				return false;
			}
			out.any.push_back(std::move(sub));
			return true;
		});
		return ok;
	}
	fc::pack::detail::Reader<Adapter> r;
	std::string read_s = r.str_or(cv, "read");
	if (!compile_raw_read(k, read_s, out.read, err)) {
		return false;
	}
	std::string op_s = r.str_or(cv, "op", ">=");
	if (!is_allowed_raw_op(op_s, out.op)) {
		err = "unknown op " + op_s;
		return false;
	}
	out.value = r.num_or(cv, "value", 0.0);
	return true;
}

template <typename Adapter>
inline bool compile_raw_conds(const Constants &k, const typename Adapter::Val &arr, std::vector<CondDef> &out,
		std::string &err) {
	using Val = typename Adapter::Val;
	if (!Adapter::is_array(arr)) {
		return true;
	}
	bool ok = true;
	Adapter::for_each_elem(arr, [&](const Val &elem) -> bool {
		CondDef c;
		if (!compile_raw_cond<Adapter>(k, elem, c, err)) {
			ok = false;
			return false;
		}
		out.push_back(std::move(c));
		return true;
	});
	return ok;
}

template <typename Adapter>
inline bool compile_raw_status(const Constants &k, const typename Adapter::Val &sd, StatusSpec &out, std::string &err,
		bool strict_keys = true) {
	using Val = typename Adapter::Val;
	if (!Adapter::is_dict(sd)) {
		err = "status spec must be a Dictionary";
		return false;
	}
	if (strict_keys) {
		bool ok = true;
		Adapter::for_each_key(sd, [&](const std::string &ks, const Val &) -> bool {
			if (!is_allowed_status_key(ks)) {
				err = "unknown status field " + ks;
				ok = false;
				return false;
			}
			return true;
		});
		if (!ok) {
			return false;
		}
	}
	return fc::pack::unpack_status_spec<Adapter>(k, sd, out, err, true);
}

template <typename Adapter>
inline bool compile_raw_action(const Constants &k, const LibraryData &lib, const typename Adapter::Val &av,
		ActionDef &out, std::string &err,
		std::vector<size_t> *bool_mod_indices_out = nullptr) {
	using Val = typename Adapter::Val;
	if (!Adapter::is_dict(av)) {
		err = "action must be a Dictionary";
		return false;
	}
	std::string verb_s;
	Val arg;
	int n_keys = 0;
	Adapter::for_each_key(av, [&](const std::string &ks, const Val &val) -> bool {
		n_keys++;
		if (n_keys == 1) {
			verb_s = ks;
			arg = val;
		}
		return true;
	});
	if (n_keys != 1) {
		err = "one verb per action";
		return false;
	}

	out = ActionDef();
	if (!fc::pack::parse_verb_id(verb_s, out.verb)) {
		err = "action " + verb_s + " is not in the engine";
		return false;
	}

	fc::pack::detail::Reader<Adapter> r;
	bool has_arg_dict = Adapter::is_dict(arg);

	switch (out.verb) {
		case V_MOD: {
			if (!has_arg_dict) {
				err = "mod action requires Dictionary arg";
				return false;
			}
			bool ok = true;
			Adapter::for_each_key(arg, [&](const std::string &ks, const Val &v) -> bool {
				if (ks == "for") {
					out.mod_dur = Adapter::is_nil(v) ? 0.0 : Adapter::as_double(v);
				} else if (ks == "stack") {
					out.mod_stack = Adapter::as_bool(v);
				} else if (fc::pack::is_filter_key(ks)) {
					if (!fc::pack::unpack_filter_key<Adapter>(k, ks, v, out.mod_filt, err)) {
						ok = false;
						return false;
					}
					if (fc::pack::is_temp_mod_filter_key(ks)) {
						if (!fc::pack::unpack_filter_key<Adapter>(k, ks, v, out.temp_mod_filt, err)) {
							ok = false;
							return false;
						}
					}
					if (fc::pack::is_next_cost_filter_key(ks)) {
						if (!fc::pack::unpack_filter_key<Adapter>(k, ks, v, out.next_cost_filt, err)) {
							ok = false;
							return false;
						}
					}
				} else {
					ModKeyId mk = MK_L1;
					if (!fc::pack::parse_mod_key(ks, mk)) {
						err = "mod key " + ks + " is not in the engine";
						ok = false;
						return false;
					}
					double mv = Adapter::as_double(v);
					if (mk == MK_COST_RED && std::abs(mv) > 1.0) {
						err = "cost_red must be a share (|cost_red| <= 1.0)";
						ok = false;
						return false;
					}
					if (mk == MK_NEXT_ART_COST) {
						out.has_next_art_cost = true;
						out.next_art_cost = mv;
					} else if (mk == MK_SOUL_REFLECT) {
						out.has_soul_reflect = true;
						out.soul_reflect = mv;
					} else if (mk == MK_CURSE_REFLECT) {
						out.has_curse_reflect = true;
						out.curse_reflect = mv;
					}
					if (bool_mod_indices_out != nullptr && fc::pack::detail::adapter_is_bool<Adapter>(v)) {
						bool_mod_indices_out->push_back(out.mod_entries.size());
					}
					out.mod_entries.push_back(ModKV{ mk, mv });
				}
				return true;
			});
			return ok;
		}
		case V_GAIN_QI: {
			std::string of_s = has_arg_dict ? r.str_or(arg, "of") : std::string();
			out.of_amount = (of_s == "amount");
			out.share = has_arg_dict ? r.num_or(arg, "share", 0.0) : 0.0;
			return true;
		}
		case V_HEAL: {
			std::string of_s = has_arg_dict ? r.str_or(arg, "of") : std::string();
			out.of_amount = (of_s == "amount");
			out.share = has_arg_dict ? r.num_or(arg, "share", 0.0) : 0.0;
			out.body_shield = has_arg_dict ? r.flag(arg, "body_shield") : false;
			out.ignore_taken = has_arg_dict ? r.flag(arg, "ignore_taken") : false;
			return true;
		}
		case V_FREE_HIT: {
			out.c = has_arg_dict ? r.num_or(arg, "c", 0.0) : 0.0;
			std::string dt_s = has_arg_dict ? r.str_or(arg, "dtype", "phys") : std::string("phys");
			if (dt_s == "same") {
				out.dtype_same = true;
				out.dtype = k.dt_phys;
			} else {
				int dt = fc::pack::index_of_name(k.dt_names, dt_s);
				if (dt < 0) {
					err = "free_hit dtype " + dt_s + " is not a damage type";
					return false;
				}
				out.dtype = dt;
			}
			out.pass_shields = has_arg_dict ? r.flag(arg, "pass_shields") : false;
			out.outside_budget = has_arg_dict ? r.flag(arg, "outside_budget") : false;
			return true;
		}
		case V_STACKS: {
			Val el_v;
			if (!has_arg_dict || !fc::pack::detail::try_get_field<Adapter>(arg, "el", el_v)) {
				err = "stacks action missing el";
				return false;
			}
			std::string el_s = Adapter::as_string(el_v);
			int el = fc::pack::index_of_name(k.el_names, el_s);
			if (el < 0) {
				err = "stacks element " + el_s + " is not an element";
				return false;
			}
			out.el = el;
			out.n = r.num_or(arg, "n", 0.0);
			Val for_v;
			if (fc::pack::detail::try_get_non_nil<Adapter>(arg, "for", for_v)) {
				out.has_dur = true;
				out.dur = Adapter::as_double(for_v);
			}
			std::string side_s = r.str_or(arg, "side", "foe");
			if (side_s == "foe") {
				out.side_foe = true;
			} else if (side_s == "own") {
				out.side_foe = false;
			} else {
				err = "stacks action unknown side: " + side_s;
				return false;
			}
			Val kind_v;
			if (fc::pack::detail::try_get_non_nil<Adapter>(arg, "kind", kind_v)) {
				std::string ks = Adapter::as_string(kind_v);
				if (ks == "buff") {
					out.has_kind = true;
					out.kind_is_buff = true;
				} else if (ks == "debuff") {
					out.has_kind = true;
					out.kind_is_buff = false;
				} else {
					err = "stacks action unknown kind: " + ks;
					return false;
				}
			}
			Val mark_v;
			if (fc::pack::detail::try_get_non_nil<Adapter>(arg, "mark", mark_v)) {
				out.mark_tag = k.intern_tag(Adapter::as_string(mark_v));
			}
			out.is_companion = r.flag(arg, "is_companion");
			return true;
		}
		case V_STATUS: {
			if (!has_arg_dict || !fc::pack::unpack_status_spec<Adapter>(k, arg, out.status_spec, err, true)) {
				if (err.empty()) {
					err = "status spec missing id";
				}
				return false;
			}
			std::string side_s = r.str_or(arg, "side", "foe");
			if (side_s == "foe") {
				out.side_foe = true;
			} else if (side_s == "own") {
				out.side_foe = false;
			} else {
				err = "status action unknown side: " + side_s;
				return false;
			}
			return true;
		}
		case V_CLEANSE: {
			Val st_v;
			if (has_arg_dict && fc::pack::detail::try_get_non_nil<Adapter>(arg, "status", st_v)) {
				std::string ss = Adapter::as_string(st_v);
				if (!ss.empty()) {
					int sid = fc::pack::index_of_status(k, ss);
					if (sid < 0) {
						err = "cleanse action unknown status: " + ss;
						return false;
					}
					out.cleanse_sid = sid;
				}
			}
			out.cleanse_curses = has_arg_dict ? r.num_or(arg, "curses", 0.0) : 0.0;
			out.n = has_arg_dict ? r.num_or(arg, "n", 1.0) : 1.0;
			out.el = -1;
			Val el_v;
			if (has_arg_dict && fc::pack::detail::try_get_non_nil<Adapter>(arg, "el", el_v)) {
				std::string els = Adapter::as_string(el_v);
				if (!els.empty()) {
					int el = fc::pack::index_of_name(k.el_names, els);
					if (el < 0) {
						err = "cleanse action unknown element: " + els;
						return false;
					}
					out.el = el;
				}
			}
			return true;
		}
		case V_REFUND: {
			out.share = has_arg_dict ? r.num_or(arg, "share", 1.0) : 1.0;
			return true;
		}
		case V_BURN_QI: {
			std::string of_s = has_arg_dict ? r.str_or(arg, "of", "amount") : std::string("amount");
			out.of_amount = (of_s == "amount");
			out.share = has_arg_dict ? r.num_or(arg, "share", 0.0) : 0.0;
			out.to_self = has_arg_dict ? r.num_or(arg, "to_self", 0.0) : 0.0;
			return true;
		}
		case V_SHIELD: {
			Val ref_v;
			if (has_arg_dict && fc::pack::detail::try_get_non_nil<Adapter>(arg, "refill", ref_v)) {
				out.has_refill = true;
				out.refill = Adapter::as_double(ref_v);
			}
			out.body = has_arg_dict ? r.num_or(arg, "body", 0.0) : 0.0;
			return true;
		}
		case V_SELF_HIT: {
			out.c = has_arg_dict ? r.num_or(arg, "c", 0.0) : 0.0;
			std::string dt_s = has_arg_dict ? r.str_or(arg, "dtype", "phys") : std::string("phys");
			int dt = fc::pack::index_of_name(k.dt_names, dt_s);
			if (dt < 0) {
				err = "self_hit dtype " + dt_s + " is not a damage type";
				return false;
			}
			out.dtype = dt;
			return true;
		}
		case V_EMIT: {
			Val ev_v;
			if (!has_arg_dict || !fc::pack::detail::try_get_field<Adapter>(arg, "event", ev_v)) {
				err = "emit action missing event";
				return false;
			}
			std::string ev_s = Adapter::as_string(ev_v);
			EventId ev_id = EV_ALWAYS;
			if (!fc::pack::parse_event_id(ev_s, ev_id) || ev_id == EV_ALWAYS) {
				err = "emit event " + ev_s + " is not in the engine";
				return false;
			}
			out.emit_event = ev_id;
			return true;
		}
		case V_COUNTER: {
			if (!has_arg_dict) {
				err = "counter action missing arg";
				return false;
			}
			std::string side_s = r.str_or(arg, "side", "own");
			if (side_s == "own") {
				out.side_foe = false;
				out.own_counter_idx = -1; // bound in bind pass (and validated)
			} else if (side_s == "foe") {
				out.side_foe = true;
				out.own_counter_idx = -1;
			} else {
				err = "counter action unknown side: " + side_s;
				return false;
			}
			std::string tag_s = r.str_or(arg, "tag");
			if (tag_s == "growing") {
				out.by_growing = true;
			} else {
				if (!tag_s.empty()) {
					err = "counter action unknown tag: " + tag_s;
					return false;
				}
				Val id_v;
				if (!fc::pack::detail::try_get_field<Adapter>(arg, "id", id_v)) {
					err = "counter action missing id";
					return false;
				}
				std::string cid = Adapter::as_string(id_v);
				if (cid.empty()) {
					err = "counter action missing id";
					return false;
				}
				out.cid_hash = fnv1a_64(cid);
			}
			out.add_val = r.num_or(arg, "add", 1.0);
			Val set_v;
			if (fc::pack::detail::try_get_non_nil<Adapter>(arg, "set", set_v)) {
				out.has_set = true;
				out.set_val = Adapter::as_double(set_v);
			}
			return true;
		}
		case V_BANK:
			return true;
		case V_TIMER: {
			std::string side_s = has_arg_dict ? r.str_or(arg, "side", "own") : std::string("own");
			if (side_s == "own") {
				out.side_foe = false;
			} else if (side_s == "foe") {
				out.side_foe = true;
			} else {
				err = "timer action unknown side: " + side_s;
				return false;
			}
			out.by = has_arg_dict ? r.num_or(arg, "by", 0.0) : 0.0;
			std::string which_s = has_arg_dict ? r.str_or(arg, "which", "all") : std::string("all");
			if (which_s == "all") {
				out.timer_which = TW_ALL;
			} else if (which_s == "others") {
				out.timer_which = TW_OTHERS;
			} else if (which_s == "longest") {
				out.timer_which = TW_LONGEST;
			} else if (which_s == "next") {
				out.timer_which = TW_NEXT;
			} else {
				err = "timer action unknown which: " + which_s;
				return false;
			}
			return true;
		}
		case V_STATE: {
			out.state_idx = -1;
			out.cid_hash = 0ULL; // stores target state id hash for bind pass!
			Val set_v;
			if (has_arg_dict && fc::pack::detail::try_get_non_nil<Adapter>(arg, "set", set_v)) {
				std::string set_s = Adapter::as_string(set_v);
				if (!set_s.empty()) {
					out.cid_hash = fnv1a_64(set_s);
				}
			}
			out.state_toggle = has_arg_dict ? r.flag(arg, "toggle") : false;
			return true;
		}
		case V_SUMMON: {
			Val v;
			if (has_arg_dict && fc::pack::detail::try_get_non_nil<Adapter>(arg, "c", v)) {
				out.has_c = true;
				out.c = Adapter::as_double(v);
			}
			if (has_arg_dict && fc::pack::detail::try_get_non_nil<Adapter>(arg, "cd", v)) {
				out.has_cd = true;
				out.cd = Adapter::as_double(v);
			}
			if (has_arg_dict && fc::pack::detail::try_get_non_nil<Adapter>(arg, "for", v)) {
				out.has_dur = true;
				out.dur = Adapter::as_double(v);
			}
			std::string dt_s = has_arg_dict ? r.str_or(arg, "dtype", "phys") : std::string("phys");
			int dt = fc::pack::index_of_name(k.dt_names, dt_s);
			if (dt < 0) {
				err = "summon unknown dtype: " + dt_s;
				return false;
			}
			out.dtype = dt;
			return true;
		}
		case V_FIRE_ART: {
			std::string which_s = has_arg_dict ? r.str_or(arg, "which", "last") : std::string("last");
			out.share = has_arg_dict ? r.num_or(arg, "share", 1.0) : 1.0;
			if (which_s == "longest") {
				out.fire_art_which = FA_LONGEST;
			} else if (which_s == "last") {
				Val fd;
				if (has_arg_dict && fc::pack::detail::try_get_field<Adapter>(arg, "filter", fd) && Adapter::is_dict(fd)) {
					Val el_v;
					if (fc::pack::detail::try_get_non_nil<Adapter>(fd, "element", el_v)) {
						std::string el_s = Adapter::as_string(el_v);
						int el = fc::pack::index_of_name(k.el_names, el_s);
						if (el < 0) {
							err = "fire_art filter unknown element: " + el_s;
							return false;
						}
						out.fire_art_which = FA_LAST_ELEM;
						out.el = el;
					} else {
						out.fire_art_which = FA_LAST;
					}
				} else {
					out.fire_art_which = FA_LAST;
				}
			} else {
				out.fire_art_which = FA_BY_ID;
				out.cid_hash = fnv1a_64(which_s);
			}
			return true;
		}
		case V_CONSUME: {
			Val el_v;
			if (!has_arg_dict || !fc::pack::detail::try_get_field<Adapter>(arg, "el", el_v)) {
				err = "consume action missing el";
				return false;
			}
			std::string el_s = Adapter::as_string(el_v);
			int el = fc::pack::index_of_name(k.el_names, el_s);
			if (el < 0) {
				err = "consume action unknown element: " + el_s;
				return false;
			}
			out.el = el;
			std::string side_s = r.str_or(arg, "side", "foe");
			if (side_s == "foe") {
				out.side_foe = true;
			} else if (side_s == "own") {
				out.side_foe = false;
			} else {
				err = "consume action unknown side: " + side_s;
				return false;
			}
			std::string kind_s = r.str_or(arg, "kind", "debuff");
			if (kind_s == "debuff") {
				out.kind_is_buff = false;
			} else if (kind_s == "buff") {
				out.kind_is_buff = true;
			} else {
				err = "consume action unknown kind: " + kind_s;
				return false;
			}
			int n_int = static_cast<int>(r.num_or(arg, "n", static_cast<double>(1 << 30)));
			out.n = static_cast<double>(n_int);
			out.per = r.num_or(arg, "per", 1.0);
			if (out.per == 0.0) {
				err = "consume action per cannot be 0";
				return false;
			}
			Val subs;
			if (fc::pack::detail::try_get_field<Adapter>(arg, "then", subs) && Adapter::is_array(subs)) {
				bool ok = true;
				Adapter::for_each_elem(subs, [&](const Val &elem) -> bool {
					ActionDef sub;
					if (!compile_raw_action<Adapter>(k, lib, elem, sub, err)) {
						ok = false;
						return false;
					}
					out.then_actions.push_back(std::move(sub));
					return true;
				});
				if (!ok) {
					return false;
				}
			}
			return true;
		}
		case V_STRIP: {
			out.n = has_arg_dict ? r.num_or(arg, "n", 1.0) : 1.0;
			out.el = -1;
			Val el_v;
			if (has_arg_dict && fc::pack::detail::try_get_non_nil<Adapter>(arg, "el", el_v)) {
				std::string els = Adapter::as_string(el_v);
				if (!els.empty()) {
					int el = fc::pack::index_of_name(k.el_names, els);
					if (el < 0) {
						err = "strip action unknown element: " + els;
						return false;
					}
					out.el = el;
				}
			}
			out.steal = has_arg_dict ? r.flag(arg, "steal") : false;
			out.as_status = has_arg_dict ? r.flag(arg, "as_status") : false;
			return true;
		}
		case V_REFRESH: {
			std::string side_s = has_arg_dict ? r.str_or(arg, "side", "foe") : std::string("foe");
			if (side_s == "foe") {
				out.side_foe = true;
			} else if (side_s == "own") {
				out.side_foe = false;
			} else {
				err = "refresh action unknown side: " + side_s;
				return false;
			}
			std::string kind_s = has_arg_dict ? r.str_or(arg, "kind", "debuff") : std::string("debuff");
			if (kind_s == "debuff") {
				out.kind_is_buff = false;
			} else if (kind_s == "buff") {
				out.kind_is_buff = true;
			} else {
				err = "refresh action unknown kind: " + kind_s;
				return false;
			}
			out.el = -1;
			Val el_v;
			if (has_arg_dict && fc::pack::detail::try_get_non_nil<Adapter>(arg, "el", el_v)) {
				std::string els = Adapter::as_string(el_v);
				if (!els.empty()) {
					int el = fc::pack::index_of_name(k.el_names, els);
					if (el < 0) {
						err = "refresh action unknown element: " + els;
						return false;
					}
					out.el = el;
				}
			}
			out.hold = has_arg_dict ? r.flag(arg, "hold") : false;
			Val al_v;
			if (has_arg_dict && fc::pack::detail::try_get_non_nil<Adapter>(arg, "at_least", al_v)) {
				out.has_at_least = true;
				out.at_least = Adapter::as_double(al_v);
			}
			return true;
		}
		case V_PROTECT: {
			Val el_v;
			if (!has_arg_dict || !fc::pack::detail::try_get_field<Adapter>(arg, "el", el_v)) {
				err = "protect action missing el";
				return false;
			}
			std::string el_s = Adapter::as_string(el_v);
			int el = fc::pack::index_of_name(k.el_names, el_s);
			if (el < 0) {
				err = "protect action unknown element: " + el_s;
				return false;
			}
			out.el = el;
			Val ff_v;
			if (fc::pack::detail::try_get_non_nil<Adapter>(arg, "for_first", ff_v)) {
				out.has_for_first = true;
				out.for_first = Adapter::as_double(ff_v);
			}
			out.swap_buff = r.flag(arg, "swap_buff");
			return true;
		}
		case V_STORE_DAMAGE: {
			out.share = has_arg_dict ? r.num_or(arg, "share", 0.0) : 0.0;
			Val ev_v;
			if (has_arg_dict && fc::pack::detail::try_get_non_nil<Adapter>(arg, "every", ev_v)) {
				out.has_every = true;
				out.every = Adapter::as_double(ev_v);
			}
			return true;
		}
		case V_RETURN_DAMAGE: {
			out.share = has_arg_dict ? r.num_or(arg, "share", 0.0) : 0.0;
			std::string dt_s = has_arg_dict ? r.str_or(arg, "dtype", "phys") : std::string("phys");
			int dt = fc::pack::index_of_name(k.dt_names, dt_s);
			if (dt < 0) {
				err = "return_damage unknown dtype: " + dt_s;
				return false;
			}
			out.dtype = dt;
			return true;
		}
		case V_CULL: {
			if (!fc::pack::detail::adapter_is_number<Adapter>(arg)) {
				err = "cull action requires numeric threshold arg";
				return false;
			}
			out.share = Adapter::as_double(arg);
			return true;
		}
		case V_REFUSE_DOWN: {
			out.share = has_arg_dict ? r.num_or(arg, "hp_share", 0.0) : 0.0;
			return true;
		}
		case V_LAST_ACT: {
			out.c = has_arg_dict ? r.num_or(arg, "c", 0.0) : 0.0;
			std::string dt_s = has_arg_dict ? r.str_or(arg, "dtype", "phys") : std::string("phys");
			int dt = fc::pack::index_of_name(k.dt_names, dt_s);
			if (dt < 0) {
				err = "last_act unknown dtype: " + dt_s;
				return false;
			}
			out.dtype = dt;
			return true;
		}
		case V_STOP_CLOCK: {
			std::string side_s = has_arg_dict ? r.str_or(arg, "side", "foe") : std::string("foe");
			if (side_s == "foe") {
				out.side_foe = true;
			} else if (side_s == "own") {
				out.side_foe = false;
			} else {
				err = "stop_clock unknown side: " + side_s;
				return false;
			}
			out.dur = has_arg_dict ? r.num_or(arg, "seconds", 0.0) : 0.0;
			return true;
		}
		case V_LAST_ACT_WINDOW: {
			out.window_spec = LastActWindowSpec();
			out.window_spec.seconds = has_arg_dict ? r.num_or(arg, "seconds", 0.0) : 0.0;
			out.window_spec.every = has_arg_dict ? r.num_or(arg, "every", 1.0) : 1.0;
			Val sp_v;
			if (has_arg_dict && fc::pack::detail::try_get_non_nil<Adapter>(arg, "spend", sp_v)) {
				std::string sp_s = Adapter::as_string(sp_v);
				if (!sp_s.empty()) {
					out.window_spec.spend_hash = fnv1a_64(sp_s);
					out.window_spec.spend_counter_idx = -1;
				}
			}
			Val hits;
			if (has_arg_dict && fc::pack::detail::try_get_field<Adapter>(arg, "hits", hits) && Adapter::is_array(hits)) {
				bool ok = true;
				Adapter::for_each_elem(hits, [&](const Val &elem) -> bool {
					if (!Adapter::is_dict(elem)) {
						err = "last_act_window hits entry must be a Dictionary";
						ok = false;
						return false;
					}
					WindowHit wh;
					wh.c = r.num_or(elem, "c", 0.0);
					std::string dt_s = r.str_or(elem, "dtype", "phys");
					int dt = fc::pack::index_of_name(k.dt_names, dt_s);
					if (dt < 0) {
						err = "last_act_window unknown dtype: " + dt_s;
						ok = false;
						return false;
					}
					wh.dtype = dt;
					out.window_spec.hits.push_back(wh);
					return true;
				});
				if (!ok) {
					return false;
				}
			}
			return true;
		}
		case V_BURN_PILL: {
			out.n = has_arg_dict ? r.num_or(arg, "stacks_per_grade", 4.0) : 4.0;
			out.dur = has_arg_dict ? r.num_or(arg, "for", 6.0) : 6.0;
			if (has_arg_dict) {
				std::string bmode = r.str_or(arg, "belt_effect");
				if (bmode == "heal_hp_pct") {
					out.belt_pill_mode = 1;
				} else if (bmode == "gain_qi_pct") {
					out.belt_pill_mode = 2;
				} else if (bmode == "cleanse_debuffs") {
					out.belt_pill_mode = 3;
				} else if (bmode == "soul_shield_pct") {
					out.belt_pill_mode = 4;
				}
				if (out.belt_pill_mode > 0) {
					out.belt_pill_val = r.num_or(arg, "value", 0.0);
				}
			}
			return true;
		}
		case V_BURN_LIFE: {
			out.share = has_arg_dict ? r.num_or(arg, "share", 0.0) : 0.0;
			out.n = has_arg_dict ? r.num_or(arg, "years", 0.0) : 0.0;
			return true;
		}
		case V_MOVE_OWN_DEBUFFS: {
			out.share = has_arg_dict ? r.num_or(arg, "pay_per_stack", 0.0) : 0.0;
			return true;
		}
		case V_METER: {
			std::string mid = has_arg_dict ? r.str_or(arg, "id") : std::string();
			out.cid_hash = fnv1a_64(mid);
			out.meter_idx = -1;
			Val succ_v;
			if (has_arg_dict && fc::pack::detail::try_get_field<Adapter>(arg, "success", succ_v)
					&& Adapter::is_array(succ_v)) {
				bool ok = true;
				Adapter::for_each_elem(succ_v, [&](const Val &elem) -> bool {
					ActionDef sub;
					if (!compile_raw_action<Adapter>(k, lib, elem, sub, err)) {
						ok = false;
						return false;
					}
					out.then_actions.push_back(std::move(sub));
					return true;
				});
				if (!ok) {
					return false;
				}
			}
			Val fail_v;
			if (has_arg_dict && fc::pack::detail::try_get_field<Adapter>(arg, "failure", fail_v)
					&& Adapter::is_array(fail_v)) {
				bool ok = true;
				Adapter::for_each_elem(fail_v, [&](const Val &elem) -> bool {
					ActionDef sub;
					if (!compile_raw_action<Adapter>(k, lib, elem, sub, err)) {
						ok = false;
						return false;
					}
					out.otherwise_actions.push_back(std::move(sub));
					return true;
				});
				if (!ok) {
					return false;
				}
			}
			return true;
		}
		case V_WARD_GROW: {
			std::string of_s = has_arg_dict ? r.str_or(arg, "of", "hp") : std::string("hp");
			out.ward_of_hp = (of_s == "hp");
			out.share = has_arg_dict ? r.num_or(arg, "share", 0.0) : 0.0;
			out.past_peak = has_arg_dict ? r.flag(arg, "past_peak") : false;
			return true;
		}
		case V_RELEASE_WARD: {
			out.el = -1;
			Val c_v;
			if (has_arg_dict && fc::pack::detail::try_get_non_nil<Adapter>(arg, "consume", c_v)) {
				std::string cs = Adapter::as_string(c_v);
				if (!cs.empty()) {
					int el = fc::pack::index_of_name(k.el_names, cs);
					if (el < 0) {
						err = "release_ward unknown consume element: " + cs;
						return false;
					}
					out.el = el;
				}
			}
			out.more_per_stack = has_arg_dict ? r.num_or(arg, "more_per_stack", 0.0) : 0.0;
			std::string dt_s = has_arg_dict ? r.str_or(arg, "dtype", "cold") : std::string("cold");
			int dt = fc::pack::index_of_name(k.dt_names, dt_s);
			if (dt < 0) {
				err = "release_ward unknown dtype: " + dt_s;
				return false;
			}
			out.dtype = dt;
			return true;
		}
		case V_DECOY: {
			out.n = has_arg_dict ? r.num_or(arg, "n", 1.0) : 1.0;
			return true;
		}
		case V_GROUND_TAG: {
			std::string ts = has_arg_dict ? r.str_or(arg, "tag") : std::string();
			if (ts.empty()) {
				err = "ground_tag action missing tag";
				return false;
			}
			out.ground_tag_id = k.intern_tag(ts);
			Val for_v;
			if (has_arg_dict && fc::pack::detail::try_get_non_nil<Adapter>(arg, "for", for_v)) {
				out.has_dur = true;
				out.dur = Adapter::as_double(for_v);
			}
			out.cost_qi_share = has_arg_dict ? r.num_or(arg, "cost_qi_share", 0.0) : 0.0;
			return true;
		}
		case V_SWAP_LOADOUT: {
			out.min_cd = has_arg_dict ? r.num_or(arg, "min_cd", 0.0) : 0.0;
			return true;
		}
		case V_REMOVE_ART: {
			out.slot = has_arg_dict ? static_cast<int>(r.num_or(arg, "slot", -1.0)) : -1;
			out.refund_qi_share = has_arg_dict ? r.num_or(arg, "refund_qi_share", 0.0) : 0.0;
			return true;
		}
		case V_COPY_FOE_ART: {
			out.dmg_mult = has_arg_dict ? r.num_or(arg, "dmg_mult", 1.0) : 1.0;
			out.half_first_cd = has_arg_dict ? r.flag(arg, "half_first_cd") : false;
			out.free_cost_cap = has_arg_dict ? r.num_or(arg, "free_cost_cap", 0.0) : 0.0;
			out.lock_one = has_arg_dict ? r.flag(arg, "lock_one") : false;
			return true;
		}
	}
	err = "unhandled verb: " + verb_s;
	return false;
}

template <typename Adapter>
inline bool compile_raw_effect(const Constants &k, const LibraryData &lib, const typename Adapter::Val &ed,
		EffectDef &out, std::string &err, bool allow_fixed = false, bool *fixed_out = nullptr,
		std::vector<std::pair<size_t, size_t>> *bool_mod_pos_out = nullptr) {
	using Val = typename Adapter::Val;
	if (!Adapter::is_dict(ed)) {
		err = "effect entry must be a Dictionary";
		return false;
	}
	fc::pack::detail::Reader<Adapter> r;
	out = EffectDef();
	out.id = r.str_or(ed, "id");
	if (out.id.empty()) {
		err = "an Effect has no id";
		return false;
	}
	out.id_hash = fnv1a_64(out.id);

	bool ok_keys = true;
	Adapter::for_each_key(ed, [&](const std::string &ks, const Val &) -> bool {
		if (!is_allowed_effect_key(ks, allow_fixed)) {
			err = "Effect " + out.id + ": unknown Effect field " + ks;
			ok_keys = false;
			return false;
		}
		return true;
	});
	if (!ok_keys) {
		return false;
	}

	if (fixed_out != nullptr) {
		*fixed_out = r.flag(ed, "fixed");
	}

	std::string on_s = r.str_or(ed, "on");
	auto al_it = lib.event_alias.find(on_s);
	if (al_it != lib.event_alias.end()) {
		out.on = al_it->second;
	} else if (!fc::pack::parse_event_id(on_s, out.on)) {
		err = "Effect " + out.id + ": event " + on_s + " is not in the engine";
		return false;
	}

	Val filt_v;
	if (fc::pack::detail::try_get_field<Adapter>(ed, "filter", filt_v) && Adapter::is_dict(filt_v)) {
		std::string ferr;
		if (!fc::pack::unpack_filter<Adapter>(k, filt_v, out.filter, ferr)) {
			err = "Effect " + out.id + ": " + ferr;
			return false;
		}
	}

	Val if_v;
	if (fc::pack::detail::try_get_field<Adapter>(ed, "if", if_v) && Adapter::is_array(if_v)) {
		if (!compile_raw_conds<Adapter>(k, if_v, out.conds, err)) {
			err = "Effect " + out.id + ": " + err;
			return false;
		}
	}

	Val sc_v;
	if (fc::pack::detail::try_get_field<Adapter>(ed, "scale", sc_v) && Adapter::is_dict(sc_v)) {
		out.has_scale = true;
		std::string rs = r.str_or(sc_v, "read");
		if (!compile_raw_read(k, rs, out.scale.read, err)) {
			err = "Effect " + out.id + ": " + err;
			return false;
		}
		out.scale.per = r.num_or(sc_v, "per", 1.0);
		if (out.scale.per == 0.0) {
			err = "Effect " + out.id + ": scale per cannot be 0";
			return false;
		}
		out.scale.do_floor = r.flag_or(sc_v, "floor", true);
		Val cap_v;
		if (fc::pack::detail::try_get_non_nil<Adapter>(sc_v, "cap", cap_v)) {
			out.scale.has_cap = true;
			out.scale.cap = Adapter::as_double(cap_v);
		}
	}

	Val lim_v;
	if (fc::pack::detail::try_get_field<Adapter>(ed, "limit", lim_v) && Adapter::is_dict(lim_v)) {
		Val v;
		if (fc::pack::detail::try_get_non_nil<Adapter>(lim_v, "per_fight", v)) {
			out.per_fight = static_cast<int>(Adapter::as_int(v));
		}
		if (fc::pack::detail::try_get_non_nil<Adapter>(lim_v, "per_pulse", v)) {
			out.per_pulse = static_cast<int>(Adapter::as_int(v));
		}
		if (fc::pack::detail::try_get_non_nil<Adapter>(lim_v, "cooldown", v)) {
			out.cooldown = Adapter::as_double(v);
		}
		if (fc::pack::detail::try_get_non_nil<Adapter>(lim_v, "per_firing", v)) {
			out.per_firing = static_cast<int>(Adapter::as_int(v));
		}
		if (fc::pack::detail::try_get_non_nil<Adapter>(lim_v, "scale_per_pulse", v)) {
			out.scale_per_pulse = Adapter::as_double(v);
		}
	}

	out.chance = r.num_or(ed, "chance", 1.0);

	Val held_v;
	if (fc::pack::detail::try_get_field<Adapter>(ed, "held", held_v) && Adapter::is_dict(held_v)) {
		out.held = true;
		std::string hu_s = r.str_or(held_v, "until");
		EventId hu_ev = EV_ALWAYS;
		auto hal = lib.event_alias.find(hu_s);
		if (hal != lib.event_alias.end()) {
			hu_ev = hal->second;
		} else if (!fc::pack::parse_event_id(hu_s, hu_ev)) {
			err = "Effect " + out.id + ": unknown held_until " + hu_s;
			return false;
		}
		if (hu_ev == EV_ALWAYS) {
			err = "Effect " + out.id + ": held_until cannot be always";
			return false;
		}
		out.held_until = hu_ev;
		Val cap_v;
		if (fc::pack::detail::try_get_non_nil<Adapter>(held_v, "cap", cap_v)) {
			out.held_cap = Adapter::as_double(cap_v);
		}
	}

	Val do_v;
	if (fc::pack::detail::try_get_field<Adapter>(ed, "do", do_v) && Adapter::is_array(do_v)) {
		bool ok = true;
		Adapter::for_each_elem(do_v, [&](const Val &av) -> bool {
			ActionDef act;
			std::vector<size_t> bpos;
			if (!compile_raw_action<Adapter>(k, lib, av, act, err,
						bool_mod_pos_out != nullptr ? &bpos : nullptr)) {
				err = "Effect " + out.id + ": " + err;
				ok = false;
				return false;
			}
			size_t aidx = out.actions.size();
			if (bool_mod_pos_out != nullptr) {
				for (size_t mi : bpos) {
					bool_mod_pos_out->emplace_back(aidx, mi);
				}
			}
			out.actions.push_back(std::move(act));
			return true;
		});
		if (!ok) {
			return false;
		}
	}
	return true;
}

template <typename Adapter>
inline bool compile_raw_counter(const typename Adapter::Val &cd, CounterDef &out, std::string &err) {
	using Val = typename Adapter::Val;
	if (!Adapter::is_dict(cd)) {
		err = "counter must be a Dictionary";
		return false;
	}
	fc::pack::detail::Reader<Adapter> r;
	out = CounterDef();
	out.id = r.str_or(cd, "id");
	if (out.id.empty()) {
		err = "a counter has no id";
		return false;
	}
	out.id_hash = fnv1a_64(out.id);
	Val cap_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(cd, "cap", cap_v)) {
		out.has_cap = true;
		out.cap = Adapter::as_double(cap_v);
		out.cap_int = static_cast<int>(out.cap);
	}
	out.decay_per_pulse = r.num_or(cd, "decay_per_pulse", 0.0);
	out.decay_share = r.num_or(cd, "decay_share", 0.0);
	out.each_for = r.num_or(cd, "each_for", 0.0);
	out.growing = r.flag(cd, "growing");
	Val up_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(cd, "upkeep", up_v)) {
		if (!Adapter::is_dict(up_v)) {
			err = "malformed counter upkeep on " + out.id;
			return false;
		}
		if (!fc::pack::detail::dict_is_empty<Adapter>(up_v)) {
			std::string pool_s = r.str_or(up_v, "pool", "qi");
			if (pool_s != "qi" && pool_s != "hp") {
				err = "counter " + out.id + ": unknown upkeep pool " + pool_s;
				return false;
			}
			out.has_upkeep = true;
			out.upkeep_is_qi = (pool_s == "qi");
			out.upkeep_per_stack = r.num_or(up_v, "per_stack", 0.0);
		}
	}
	return true;
}

template <typename Adapter>
inline bool compile_raw_state(const Constants &k, const typename Adapter::Val &sd, StateDef &out, bool &is_start,
		std::string &err) {
	using Val = typename Adapter::Val;
	if (!Adapter::is_dict(sd)) {
		err = "state must be a Dictionary";
		return false;
	}
	fc::pack::detail::Reader<Adapter> r;
	out = StateDef();
	out.id = r.str_or(sd, "id");
	if (out.id.empty()) {
		err = "a state has no id";
		return false;
	}
	out.id_hash = fnv1a_64(out.id);
	is_start = r.flag(sd, "start");

	Val tags_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(sd, "tags", tags_v)) {
		std::vector<std::string> stags;
		if (!r.read_strings(tags_v, stags)) {
			err = "state " + out.id + " tags must be a string array";
			return false;
		}
		for (const std::string &tg : stags) {
			int32_t tid = k.intern_tag(tg);
			if (tid != TAG_NONE) {
				out.tags.push_back(tid);
				if (tid == k.tag_composed) {
					out.is_composed = true;
				} else if (tid == k.tag_pressing) {
					out.is_pressing = true;
				} else if (tid == k.tag_field) {
					out.is_field = true;
				}
			}
		}
	}

	Val mods_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(sd, "mods", mods_v)) {
		if (!Adapter::is_dict(mods_v)) {
			err = "state " + out.id + " mods must be a Dictionary";
			return false;
		}
		bool ok = true;
		Adapter::for_each_key(mods_v, [&](const std::string &ks, const Val &mv) -> bool {
			ModKeyId mk = MK_L1;
			if (!fc::pack::parse_mod_key(ks, mk)) {
				err = "state " + out.id + ": mod key " + ks + " is not in the engine";
				ok = false;
				return false;
			}
			double v = Adapter::as_double(mv);
			if (mk == MK_COST_RED && std::abs(v) > 1.0) {
				err = "state " + out.id + ": cost_red must be a share";
				ok = false;
				return false;
			}
			out.mods.push_back(ModKV{ mk, v });
			int ki = static_cast<int>(mk);
			out.mod_mask[ki >> 6] |= (uint64_t(1) << (ki & 63));
			return true;
		});
		if (!ok) {
			return false;
		}
	}

	Val sup_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(sd, "suppress", sup_v)) {
		std::vector<std::string> sup;
		if (!r.read_strings(sup_v, sup)) {
			err = "state " + out.id + " suppress must be a string array";
			return false;
		}
		for (const std::string &aid : sup) {
			out.suppress_art_hashes.push_back(fnv1a_64(aid));
		}
	}
	std::string ov_el = r.str_or(sd, "override_element");
	if (!ov_el.empty()) {
		int el_i = fc::pack::index_of_name(k.el_names, ov_el);
		if (el_i < 0) {
			err = "state " + out.id + ": unknown override_element " + ov_el;
			return false;
		}
		out.override_element = el_i;
	}
	std::string sg = r.str_or(sd, "stance_group");
	if (!sg.empty()) {
		out.stance_group_hash = fnv1a_64(sg);
	}
	Val cw_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(sd, "coexists_with", cw_v)) {
		if (fc::pack::detail::adapter_is_bool<Adapter>(cw_v)) {
			out.coexists_any = Adapter::as_bool(cw_v);
		} else if (fc::pack::detail::adapter_is_string<Adapter>(cw_v)) {
			std::string cws = Adapter::as_string(cw_v);
			if (cws == "*" || cws == "any") {
				out.coexists_any = true;
			} else if (!cws.empty()) {
				out.coexists_with_hashes.push_back(fnv1a_64(cws));
			}
		} else if (Adapter::is_array(cw_v)) {
			std::vector<std::string> cw_raw;
			if (!r.read_strings(cw_v, cw_raw)) {
				err = "state " + out.id + " coexists_with must be a string array, string, or bool";
				return false;
			}
			for (const std::string &cws : cw_raw) {
				if (cws == "*" || cws == "any") {
					out.coexists_any = true;
				} else if (!cws.empty()) {
					out.coexists_with_hashes.push_back(fnv1a_64(cws));
				}
			}
		}
	}
	return true;
}

template <typename Adapter>
inline bool compile_raw_override(const Constants &k, const typename Adapter::Val &spec, ArtOverrideDef &ov,
		bool is_step, std::string &err) {
	using Val = typename Adapter::Val;
	ov = ArtOverrideDef();
	bool ok = true;
	Adapter::for_each_key(spec, [&](const std::string &ks, const Val &val) -> bool {
		if (is_step && (ks == "unlock" || ks == "pay" || ks == "hp_cost")) {
			return true;
		}
		if (!is_step && (ks == "if" || ks == "pay")) {
			return true;
		}
		if (ks == "c_mult") {
			ov.has_c_mult = true;
			ov.c_mult = Adapter::as_double(val);
			return true;
		}
		if (ks == "add_statuses") {
			if (!Adapter::is_array(val)) {
				err = "override add_statuses must be an Array";
				ok = false;
				return false;
			}
			Adapter::for_each_elem(val, [&](const Val &elem) -> bool {
				StatusSpec sp;
				if (!compile_raw_status<Adapter>(k, elem, sp, err, true)) {
					ok = false;
					return false;
				}
				ov.add_statuses.push_back(sp);
				return true;
			});
			return ok;
		}
		if (ks == "statuses") {
			if (!Adapter::is_array(val)) {
				err = "override statuses must be an Array";
				ok = false;
				return false;
			}
			OverrideOp op;
			op.kind = OV_STATUSES;
			Adapter::for_each_elem(val, [&](const Val &elem) -> bool {
				StatusSpec sp;
				if (!compile_raw_status<Adapter>(k, elem, sp, err, true)) {
					ok = false;
					return false;
				}
				op.statuses.push_back(sp);
				return true;
			});
			if (!ok) {
				return false;
			}
			ov.ops.push_back(std::move(op));
			return true;
		}
		OverrideOp op;
		if (!fc::pack::unpack_override_field<Adapter>(k, ks, val, op, err)) {
			ok = false;
			return false;
		}
		ov.ops.push_back(std::move(op));
		return true;
	});
	return ok;
}

// Parses modifier lines into static lines AND an optional always-on passive EffectDef.
template <typename Adapter>
inline bool parse_modifier_lines(const Constants &k, const LibraryData &lib, const typename Adapter::Val &lines_arr,
		const std::string &effect_id, std::vector<StaticModLine> &static_out, bool &has_passive_out,
		EffectDef &passive_out, std::string &err) {
	using Val = typename Adapter::Val;
	has_passive_out = false;
	passive_out = EffectDef();
	if (!Adapter::is_array(lines_arr)) {
		return true;
	}
	fc::pack::detail::Reader<Adapter> r;
	bool ok = true;
	Adapter::for_each_elem(lines_arr, [&](const Val &ln) -> bool {
		if (!Adapter::is_dict(ln)) {
			return true;
		}
		std::string key = r.str_or(ln, "key");
		double val = r.num_or(ln, "value", 0.0);
		std::vector<std::string> scope;
		Val sc_v;
		if (fc::pack::detail::try_get_non_nil<Adapter>(ln, "scope", sc_v)) {
			r.read_strings(sc_v, scope);
		}
		auto st_it = lib.static_mods.find(key);
		if (st_it != lib.static_mods.end()) {
			StaticModLine sl;
			sl.kind = st_it->second;
			sl.val = val;
			if (sl.kind == SM_STACK_EFF || sl.kind == SM_STACK_DUR) {
				sl.el_idx = MAXEL;
				sl.kind_idx = 2;
				for (const std::string &t : scope) {
					auto eit = lib.scope_element.find(t);
					if (eit != lib.scope_element.end()) {
						if (sl.el_idx == MAXEL) {
							sl.el_idx = eit->second;
						}
					} else if (t == "buff") {
						if (sl.kind_idx == 2) {
							sl.kind_idx = 0;
						}
					} else if (t == "debuff") {
						if (sl.kind_idx == 2) {
							sl.kind_idx = 1;
						}
					}
				}
			}
			static_out.push_back(sl);
			return true;
		}
		if (lib.out_of_fight.find(key) != lib.out_of_fight.end()) {
			if (key == "travel_speed_pct" || key == "pill_effect_pct" || key == "herb_growth_pct"
					|| key == "alchemy_success" || key == "refining_success" || key == "dan_doc_resist_pct") {
				StaticModLine sl;
				sl.kind = SM_LIFE_SKILL;
				sl.val = val;
				sl.life_key = life_key_hash("skill." + key);
				static_out.push_back(sl);
			}
			return true;
		}
		auto pm_it = lib.passive_mods.find(key);
		if (pm_it == lib.passive_mods.end()) {
			// Unknown passive key is reported as unmodelled (skipped, not error, matching BuildFileCompiler._passive_effect)
			return true;
		}
		const PassiveModSpec &spec = pm_it->second;
		double mv = val * spec.factor;
		if (spec.mk == MK_COST_RED && std::abs(mv) > 1.0) {
			err = "passive " + effect_id + ": cost_red out of range (> 1.0)";
			ok = false;
			return false;
		}
		ActionDef act;
		act.verb = V_MOD;
		act.mod_entries.push_back(ModKV{ spec.mk, mv });
		if (spec.mk == MK_NEXT_ART_COST) {
			act.has_next_art_cost = true;
			act.next_art_cost = mv;
		} else if (spec.mk == MK_SOUL_REFLECT) {
			act.has_soul_reflect = true;
			act.soul_reflect = mv;
		} else if (spec.mk == MK_CURSE_REFLECT) {
			act.has_curse_reflect = true;
			act.curse_reflect = mv;
		}
		if (!scope.empty() && spec.is_ctx) {
			for (const std::string &tag : scope) {
				auto eit = lib.scope_element.find(tag);
				if (eit != lib.scope_element.end()) {
					act.mod_filt.has_element = true;
					act.mod_filt.element = eit->second;
					act.mod_filt.has_any = true;
					act.temp_mod_filt.has_element = true;
					act.temp_mod_filt.element = eit->second;
					act.temp_mod_filt.has_any = true;
					act.next_cost_filt.has_element = true;
					act.next_cost_filt.element = eit->second;
					act.next_cost_filt.has_any = true;
				} else {
					auto dit = lib.scope_dtype.find(tag);
					if (dit != lib.scope_dtype.end()) {
						act.mod_filt.has_dtype = true;
						act.mod_filt.dtype = dit->second;
						act.mod_filt.has_any = true;
						act.temp_mod_filt.has_dtype = true;
						act.temp_mod_filt.dtype = dit->second;
						act.temp_mod_filt.has_any = true;
						act.next_cost_filt.has_dtype = true;
						act.next_cost_filt.dtype = dit->second;
						act.next_cost_filt.has_any = true;
					} else if ((tag == "buff" || tag == "debuff") && spec.mk == MK_STACK_GRANT) {
						int ck = (tag == "buff") ? CK_BUFF : CK_DEBUFF;
						act.mod_filt.has_kind = true;
						act.mod_filt.kind = ck;
						act.mod_filt.has_any = true;
						act.temp_mod_filt.has_kind = true;
						act.temp_mod_filt.kind = ck;
						act.temp_mod_filt.has_any = true;
					} else {
						int32_t tid = k.intern_tag(tag);
						act.mod_filt.has_tags = true;
						act.mod_filt.has_any = true;
						act.mod_filt.tags.push_back(tid);
						act.temp_mod_filt.has_tags = true;
						act.temp_mod_filt.has_any = true;
						act.temp_mod_filt.tags.push_back(tid);
						act.next_cost_filt.has_tags = true;
						act.next_cost_filt.has_any = true;
						act.next_cost_filt.tags.push_back(tid);
					}
				}
			}
		}
		passive_out.actions.push_back(std::move(act));
		return true;
	});
	if (!ok) {
		return false;
	}
	if (!passive_out.actions.empty()) {
		passive_out.id = effect_id;
		passive_out.id_hash = fnv1a_64(effect_id);
		passive_out.on = EV_ALWAYS;
		has_passive_out = true;
	}
	return true;
}

template <typename Adapter>
inline bool parse_lib_ward(const Constants &k, const typename Adapter::Val &wd, bool own_slot_override,
		bool use_override, LibWard &out, std::string &err) {
	using Val = typename Adapter::Val;
	out = LibWard();
	if (!Adapter::is_dict(wd)) {
		return true;
	}
	fc::pack::detail::Reader<Adapter> r;
	out.own_slot = use_override ? own_slot_override : r.flag(wd, "own_slot");
	Val fv;
	if (!fc::pack::detail::try_get_non_nil<Adapter>(wd, "fields", fv) || !Adapter::is_dict(fv)) {
		out.has_fields = false;
		return true;
	}
	out.has_fields = true;
	std::string model_s = r.str_or(fv, "model");
	if (model_s == "drain") {
		out.model = WM_DRAIN;
	} else if (model_s == "per_hit") {
		out.model = WM_PER_HIT;
	} else if (model_s == "reserved") {
		out.model = WM_RESERVED;
	} else if (model_s == "cast") {
		out.model = WM_CAST;
	} else {
		err = "ward model " + model_s + " is not drain, per_hit, reserved or cast";
		return false;
	}
	Val pay_v;
	if (fc::pack::detail::try_get_field<Adapter>(fv, "payload", pay_v) && Adapter::is_dict(pay_v)) {
		bool ok = true;
		Adapter::for_each_key(pay_v, [&](const std::string &nm, const Val &pv) -> bool {
			if (nm == "all") {
				out.payload_all = Adapter::as_double(pv);
				return true;
			}
			int dt = fc::pack::index_of_name(k.dt_names, nm);
			if (dt < 0) {
				err = "ward payload unknown dtype: " + nm;
				ok = false;
				return false;
			}
			out.payload[dt] = Adapter::as_double(pv);
			return true;
		});
		if (!ok) {
			return false;
		}
	}
	out.block = r.num_or(fv, "block", 0.0);
	out.shield = r.num_or(fv, "shield", 0.0);
	Val cost_v;
	if (fc::pack::detail::try_get_field<Adapter>(fv, "cost", cost_v)) {
		out.has_cost = true;
		out.cost = Adapter::is_nil(cost_v) ? 0.0 : Adapter::as_double(cost_v);
	}
	out.drain_base = r.num_or(fv, "drain_base", 0.0);
	out.reserve = r.num_or(fv, "reserve", 0.0);
	out.cooldown = r.num_or(fv, "cooldown", 5.0);
	out.up = r.num_or(fv, "up", 3.0);
	out.evade = r.num_or(fv, "evade", 0.0);
	return true;
}

template <typename Adapter>
inline bool compile_raw_art(const Constants &k, const LibraryData &lib, const typename Adapter::Val &ad,
		const std::string &default_id, bool is_library_art, const std::string &default_mov_counter,
		const double *base_x, double base_m, ArtDef &a, double &raw_c_art_out, double &raw_cost_share_out,
		std::string &err, bool *has_x_out = nullptr) {
	using Val = typename Adapter::Val;
	if (!Adapter::is_dict(ad)) {
		err = "art entry must be a Dictionary";
		return false;
	}
	if (!is_library_art) {
		bool ok_k = true;
		Adapter::for_each_key(ad, [&](const std::string &ks, const Val &) -> bool {
			if (!is_allowed_art_key(ks)) {
				err = "art: unknown field " + ks;
				ok_k = false;
				return false;
			}
			return true;
		});
		if (!ok_k) {
			return false;
		}
	}

	fc::pack::detail::Reader<Adapter> r;
	a = ArtDef();
	a.id = r.str_or(ad, "id", default_id);
	a.id_hash = fnv1a_64(a.id);
	a.group = r.str_or(ad, "group");
	a.group_hash = fnv1a_64(a.group);

	std::string el_s = r.str_or(ad, "element", "");
	a.element = fc::pack::index_of_name(k.el_names, el_s);
	if (a.element < 0 && !el_s.empty()) {
		auto sit = lib.scope_element.find(to_ascii_lower(el_s));
		if (sit != lib.scope_element.end()) {
			a.element = sit->second;
		}
	}
	if (a.element < 0) {
		err = a.id + ": element " + el_s + " is not an engine element";
		return false;
	}

	std::string kind_s = r.str_or(ad, "kind", "phys");
	if (kind_s != "phys" && kind_s != "elem") {
		err = a.id + ": kind must be phys or elem";
		return false;
	}
	a.dtype = fc::pack::index_of_name(k.dt_names, kind_s);
	if (a.dtype < 0) {
		err = a.id + ": unknown dtype " + kind_s;
		return false;
	}

	raw_c_art_out = r.num_or(ad, "c_art", 0.0);
	raw_cost_share_out = r.num_or(ad, "cost_share", lib.file_cost_share);
	a.c = raw_c_art_out;
	a.cost = raw_cost_share_out / lib.cost_scale;
	a.cd = r.num_or(ad, "cooldown", lib.file_cooldown);

	a.m_mult = 1.0;
	Val x_v;
	if (base_x != nullptr && base_m > 0.0 && fc::pack::detail::try_get_non_nil<Adapter>(ad, "x", x_v)) {
		if (has_x_out != nullptr) {
			*has_x_out = true;
		}
		std::vector<double> ax;
		if (Adapter::is_array(x_v)) {
			Adapter::for_each_elem(x_v, [&](const Val &e) -> bool {
				ax.push_back(Adapter::as_double(e));
				return true;
			});
		}
		double mx[5];
		for (int j = 0; j < 5; j++) {
			mx[j] = base_x[j] + (static_cast<size_t>(j) < ax.size() ? ax[static_cast<size_t>(j)] : 0.0);
		}
		a.m_mult = offence_m(lib, mx) / base_m;
	}

	Val bf_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(ad, "buff", bf_v) && Adapter::is_array(bf_v)) {
		std::vector<Val> elems;
		Adapter::for_each_elem(bf_v, [&](const Val &e) -> bool {
			elems.push_back(e);
			return true;
		});
		if (!elems.empty()) {
			a.buff_n = Adapter::as_double(elems[0]);
			a.buff_dur = (elems.size() < 2 || Adapter::is_nil(elems[1])) ? -1.0 : Adapter::as_double(elems[1]);
		}
	}
	Val dbf_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(ad, "debuff", dbf_v) && Adapter::is_array(dbf_v)) {
		std::vector<Val> elems;
		Adapter::for_each_elem(dbf_v, [&](const Val &e) -> bool {
			elems.push_back(e);
			return true;
		});
		if (!elems.empty()) {
			a.debuff_n = Adapter::as_double(elems[0]);
			a.debuff_dur = (elems.size() < 2 || Adapter::is_nil(elems[1])) ? -1.0 : Adapter::as_double(elems[1]);
		}
	}

	a.heal = r.num_or(ad, "c_heal", 0.0);
	a.qi_restore = r.num_or(ad, "qi_restore", 0.0);
	a.cleanse = static_cast<int>(r.num_or(ad, "cleanse", 0.0));
	a.hp_cost = r.num_or(ad, "hp_cost", 0.0);
	a.bypass = r.num_or(ad, "bypass", 0.0);
	a.charges = static_cast<int>(r.num_or(ad, "charges", 1.0));
	if (a.charges < 1) {
		err = a.id + ": charges must be at least 1";
		return false;
	}

	a.soul_pct = r.num_or(ad, "soul_pct", 0.0);
	if (a.soul_pct != 0.0) {
		a.c = 0.0;
	}
	a.soul_part = r.num_or(ad, "soul_part", 0.0);
	if (a.soul_part > 0.30 + 1e-9) {
		err = a.id + ": added Soul part is over 0.30 (R11)";
		return false;
	}
	a.escape = r.num_or(ad, "escape", 0.0);

	std::string pool_s = r.str_or(ad, "pool", "qi");
	a.pool = (pool_s == "qi") ? POOL_QI
			: ((pool_s == "tam_ma") ? POOL_TAM_MA : ((pool_s == "than_thuc") ? POOL_THAN_THUC : -1));
	if (a.pool < 0) {
		err = a.id + ": pool " + pool_s + " is not qi, tam_ma or than_thuc";
		return false;
	}

	Val split_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(ad, "split", split_v) && Adapter::is_array(split_v)) {
		Adapter::for_each_elem(split_v, [&](const Val &e) -> bool {
			a.split.push_back(Adapter::as_double(e));
			return true;
		});
	}

	Val conv_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(ad, "convert", conv_v) && Adapter::is_dict(conv_v)) {
		double share = r.num_or(conv_v, "share", 0.0);
		if (share != 0.0) {
			std::string cto = r.str_or(conv_v, "to");
			a.convert_share = share;
			if (cto == "least_resisted") {
				a.convert_to = DT_LEAST_RESISTED;
			} else {
				a.convert_to = fc::pack::index_of_name(k.dt_names, cto);
				if (a.convert_to < 0) {
					err = a.id + ": convert to " + cto + " is not a damage type";
					return false;
				}
			}
		}
	}

	a.is_talisman = r.flag(ad, "is_talisman");
	if (a.is_talisman) {
		a.cost = 0.0;
	}
	a.talisman_tier = static_cast<int>(r.num_or(ad, "talisman_tier", -1.0));
	if (a.talisman_tier < -1 || (k.max_realm() >= 0 && a.talisman_tier > k.max_realm())) {
		err = a.id + ": talisman_tier out of range";
		return false;
	}
	a.talisman_stock = static_cast<int>(r.num_or(ad, "talisman_stock", -1.0));
	a.talisman_ward_s = r.num_or(ad, "talisman_ward_s", 0.0);
	a.talisman_ward_dur = r.num_or(ad, "talisman_ward_dur", 0.0);
	a.talisman_cleanse_share = r.num_or(ad, "talisman_cleanse_share", 0.0);
	a.talisman_cleanse_curses = static_cast<int>(r.num_or(ad, "talisman_cleanse_curses", 0.0));
	a.talisman_template = r.str_or(ad, "talisman_template");
	a.talisman_free_slot = r.flag(ad, "talisman_free_slot");
	a.talisman_cost_cd_mult = r.num_or(ad, "talisman_cost_cd_mult", 1.0);
	a.free_slot_kind = r.str_or(ad, "free_slot_kind");
	a.is_common_rolled = r.flag(ad, "is_common_rolled");
	a.has_user_guard = r.flag(ad, "has_user_guard");

	Val extra_els_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(ad, "extra_elements", extra_els_v)) {
		std::vector<std::string> raw_extra_els;
		if (r.read_strings(extra_els_v, raw_extra_els)) {
			for (const std::string &es : raw_extra_els) {
				if (es.empty()) {
					continue;
				}
				int eel = fc::pack::index_of_name(k.el_names, es);
				if (eel < 0 || eel >= 32) {
					err = a.id + ": extra_element " + es + " is not an engine element";
					return false;
				}
				a.extra_elements_mask |= (1u << eel);
			}
		}
	}

	Val tags_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(ad, "tags", tags_v)) {
		std::vector<std::string> raw_tags;
		if (r.read_strings(tags_v, raw_tags)) {
			a.tags.reserve(raw_tags.size());
			for (const std::string &ts : raw_tags) {
				int32_t tid = k.intern_tag(ts);
				if (tid != TAG_NONE) {
					a.tags.push_back(tid);
					if (tid == k.tag_talisman) {
						a.has_talisman_tag = true;
					}
					if (tid == k.tag_movement) {
						a.is_movement = true;
					}
				}
			}
		}
	}

	Val sts_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(ad, "statuses", sts_v) && Adapter::is_array(sts_v)) {
		bool ok = true;
		Adapter::for_each_elem(sts_v, [&](const Val &elem) -> bool {
			StatusSpec sp;
			if (!compile_raw_status<Adapter>(k, elem, sp, err, true)) {
				err = a.id + ": " + err;
				ok = false;
				return false;
			}
			a.statuses.push_back(sp);
			return true;
		});
		if (!ok) {
			return false;
		}
	}

	Val guards_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(ad, "guards", guards_v) && Adapter::is_array(guards_v)) {
		if (!compile_raw_conds<Adapter>(k, guards_v, a.guards, err)) {
			err = a.id + ".guards: " + err;
			return false;
		}
	}

	// 0.1 Elemental base weapon tag inheritance: ensure rolled common art carries its element tag
	if (a.is_common_rolled && a.element > 0 && static_cast<size_t>(a.element) < k.el_names.size()) {
		int32_t el_tid = k.intern_tag(k.el_names[static_cast<size_t>(a.element)]);
		if (el_tid != TAG_NONE && std::find(a.tags.begin(), a.tags.end(), el_tid) == a.tags.end()) {
			a.tags.push_back(el_tid);
		}
	}

	// Build ctx before steps so step.art gets complete base fields + ctx.
	rebuild_art_ctx(a, k);

	Val mvs_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(ad, "movements", mvs_v) && Adapter::is_array(mvs_v)) {
		bool ok = true;
		Adapter::for_each_elem(mvs_v, [&](const Val &mvd) -> bool {
			if (!Adapter::is_dict(mvd)) {
				err = a.id + ": movement must be a Dictionary";
				ok = false;
				return false;
			}
			ArtMovementDef mv;
			mv.n = static_cast<int>(r.num_or(mvd, "n", 0.0));
			Val do_v;
			if (fc::pack::detail::try_get_field<Adapter>(mvd, "do", do_v) && Adapter::is_array(do_v)) {
				Adapter::for_each_elem(do_v, [&](const Val &av) -> bool {
					ActionDef act;
					if (!compile_raw_action<Adapter>(k, lib, av, act, err)) {
						err = a.id + " movement: " + err;
						ok = false;
						return false;
					}
					mv.actions.push_back(std::move(act));
					return true;
				});
				if (!ok) {
					return false;
				}
			}
			mv.pseudo_effect = EffectDef();
			mv.pseudo_effect.id = a.id + "-movement";
			mv.pseudo_effect.id_hash = fnv1a_64(mv.pseudo_effect.id);
			mv.pseudo_effect.on = EV_ART_FIRED;
			a.movements.push_back(std::move(mv));
			return true;
		});
		if (!ok) {
			return false;
		}
	}
	a.movement_counter = r.str_or(ad, "movement_counter");
	if (!a.movements.empty() && a.movement_counter.empty() && !default_mov_counter.empty()) {
		a.movement_counter = default_mov_counter;
	}
	a.movement_counter_hash = a.movement_counter.empty() ? 0ULL : fnv1a_64(a.movement_counter);

	Val steps_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(ad, "steps", steps_v) && Adapter::is_array(steps_v)) {
		bool ok = true;
		Adapter::for_each_elem(steps_v, [&](const Val &sd) -> bool {
			if (!Adapter::is_dict(sd)) {
				err = a.id + ": step must be a Dictionary";
				ok = false;
				return false;
			}
			ArtStepDef step;
			Val unl_v;
			if (fc::pack::detail::try_get_field<Adapter>(sd, "unlock", unl_v) && Adapter::is_array(unl_v)) {
				if (!compile_raw_conds<Adapter>(k, unl_v, step.conds, err)) {
					err = a.id + " step unlock: " + err;
					ok = false;
					return false;
				}
			}
			step.hp_cost = r.num_or(sd, "hp_cost", 0.0);
			Val pay_v;
			if (fc::pack::detail::try_get_field<Adapter>(sd, "pay", pay_v) && Adapter::is_array(pay_v)) {
				Adapter::for_each_elem(pay_v, [&](const Val &pv) -> bool {
					ActionDef act;
					if (!compile_raw_action<Adapter>(k, lib, pv, act, err)) {
						err = a.id + " step pay: " + err;
						ok = false;
						return false;
					}
					step.pay.push_back(std::move(act));
					return true;
				});
				if (!ok) {
					return false;
				}
			}
			step.pay_effect = EffectDef();
			step.pay_effect.id = a.id + "-step";
			step.pay_effect.id_hash = fnv1a_64(step.pay_effect.id);
			step.pay_effect.on = EV_ART_FIRED;

			ArtOverrideDef ov;
			if (!compile_raw_override<Adapter>(k, sd, ov, true, err)) {
				err = a.id + " step override: " + err;
				ok = false;
				return false;
			}
			auto step_art = std::make_shared<ArtDef>(a.copy_for_firing());
			apply_override(*step_art, ov, k);
			step.art = std::move(step_art);
			a.steps.push_back(std::move(step));
			return true;
		});
		if (!ok) {
			return false;
		}
	}

	Val emp_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(ad, "empower", emp_v) && Adapter::is_array(emp_v)) {
		bool ok = true;
		Adapter::for_each_elem(emp_v, [&](const Val &ed) -> bool {
			if (!Adapter::is_dict(ed)) {
				err = a.id + ": empower must be a Dictionary";
				ok = false;
				return false;
			}
			ArtEmpowerDef em;
			Val if_v;
			if (fc::pack::detail::try_get_field<Adapter>(ed, "if", if_v) && Adapter::is_array(if_v)) {
				if (!compile_raw_conds<Adapter>(k, if_v, em.conds, err)) {
					err = a.id + " empower if: " + err;
					ok = false;
					return false;
				}
			}
			Val pay_v;
			if (fc::pack::detail::try_get_field<Adapter>(ed, "pay", pay_v) && Adapter::is_array(pay_v)) {
				Adapter::for_each_elem(pay_v, [&](const Val &pv) -> bool {
					ActionDef act;
					if (!compile_raw_action<Adapter>(k, lib, pv, act, err)) {
						err = a.id + " empower pay: " + err;
						ok = false;
						return false;
					}
					em.pay.push_back(std::move(act));
					return true;
				});
				if (!ok) {
					return false;
				}
			}
			em.pay_effect = EffectDef();
			em.pay_effect.id = a.id + "-empower";
			em.pay_effect.id_hash = fnv1a_64(em.pay_effect.id);
			em.pay_effect.on = EV_ART_FIRED;

			if (!compile_raw_override<Adapter>(k, ed, em.ov, false, err)) {
				err = a.id + " empower override: " + err;
				ok = false;
				return false;
			}
			a.empower.push_back(std::move(em));
			return true;
		});
		if (!ok) {
			return false;
		}
	}

	return true;
}

// ---------------------------------------------------------------- post-assembly binding helpers

inline void bind_read(ReadDef &rd, const std::unordered_map<uint64_t, int> &counter_idx) {
	if (rd.side == 0 && (rd.key == RK_COUNTER || rd.key == RK_COUNTER_HOURS || rd.key == RK_COUNTER_THIS_HOUR)) {
		auto it = counter_idx.find(rd.str_hash);
		rd.own_counter_idx = (it != counter_idx.end()) ? it->second : -1;
	}
}

inline void bind_conds(std::vector<CondDef> &conds, const std::unordered_map<uint64_t, int> &counter_idx) {
	for (CondDef &c : conds) {
		if (c.is_any) {
			bind_conds(c.any, counter_idx);
		} else {
			bind_read(c.read, counter_idx);
		}
	}
}

inline bool bind_actions(std::vector<ActionDef> &actions, const std::unordered_map<uint64_t, int> &counter_idx,
		const std::unordered_map<uint64_t, int> &state_idx, const std::unordered_map<uint64_t, int> &meter_idx,
		std::string &err) {
	for (ActionDef &a : actions) {
		switch (a.verb) {
			case V_COUNTER:
				if (!a.side_foe && !a.by_growing) {
					auto it = counter_idx.find(a.cid_hash);
					if (it == counter_idx.end()) {
						err = "counter action targets undefined own counter";
						return false;
					}
					a.own_counter_idx = it->second;
				}
				break;
			case V_STATE:
				if (a.cid_hash != 0ULL) {
					auto it = state_idx.find(a.cid_hash);
					if (it == state_idx.end()) {
						err = "state action targets undefined state";
						return false;
					}
					a.state_idx = it->second;
				} else {
					a.state_idx = -1;
				}
				break;
			case V_LAST_ACT_WINDOW:
				if (a.window_spec.spend_hash != 0ULL) {
					auto it = counter_idx.find(a.window_spec.spend_hash);
					a.window_spec.spend_counter_idx = (it != counter_idx.end()) ? it->second : -1;
				}
				break;
			case V_METER: {
				auto it = meter_idx.find(a.cid_hash);
				a.meter_idx = (it != meter_idx.end()) ? it->second : -1;
				if (!bind_actions(a.then_actions, counter_idx, state_idx, meter_idx, err)) {
					return false;
				}
				if (!bind_actions(a.otherwise_actions, counter_idx, state_idx, meter_idx, err)) {
					return false;
				}
				break;
			}
			case V_CONSUME:
				if (!bind_actions(a.then_actions, counter_idx, state_idx, meter_idx, err)) {
					return false;
				}
				break;
			default:
				break;
		}
	}
	return true;
}

} // namespace detail

// ---------------------------------------------------------------- pack_library

template <typename Adapter>
inline bool unpack_library(const Constants &k, const typename Adapter::Val &d, LibraryData &lib, std::string &err) {
	using Val = typename Adapter::Val;
	lib = LibraryData();
	if (!Adapter::is_dict(d)) {
		err = "library payload must be a Dictionary";
		return false;
	}

	fc::pack::detail::Reader<Adapter> r;
	Val clib_v, ceff_v, sets_v, ceng_v;
	if (!fc::pack::detail::try_get_field<Adapter>(d, "combat_library", clib_v) || !Adapter::is_dict(clib_v)) {
		err = "library missing combat_library Dictionary";
		return false;
	}
	if (!fc::pack::detail::try_get_field<Adapter>(d, "combat_engine", ceng_v) || !Adapter::is_dict(ceng_v)) {
		err = "library missing combat_engine Dictionary";
		return false;
	}
	fc::pack::detail::try_get_field<Adapter>(d, "combat_effects", ceff_v);
	fc::pack::detail::try_get_field<Adapter>(d, "items_sets", sets_v);
	lib.node_cost_min_pct = r.num_or(d, "node_cost_min_pct", -50.0);

	// 1. combat_engine: K (purity_stack_power, water_ice_share, body_as_l3_pts, carried_ground_shares), PREP_CHOICES, EVENT_ALIAS, CHARACTER_MODS
	Val eng_k;
	if (fc::pack::detail::try_get_field<Adapter>(ceng_v, "K", eng_k) && Adapter::is_dict(eng_k)) {
		lib.purity_stack_power = r.num_or(eng_k, "purity_stack_power", 0.002);
		lib.water_ice_share = r.num_or(eng_k, "water_ice_share", 0.5);
		std::vector<double> tmp_b;
		if (r.read_doubles(eng_k, "body_as_l3_pts", tmp_b, -1) && !tmp_b.empty()) {
			lib.body_as_l3_pts = std::move(tmp_b);
		}
		std::vector<double> tmp_g;
		if (r.read_doubles(eng_k, "carried_ground_shares", tmp_g, 3)) {
			for (int i = 0; i < 3; i++) {
				lib.carried_ground_shares[i] = tmp_g[static_cast<size_t>(i)];
			}
		}
	}
	Val pc_v;
	if (fc::pack::detail::try_get_field<Adapter>(ceng_v, "PREP_CHOICES", pc_v) && Adapter::is_dict(pc_v)) {
		if (!fc::pack::unpack_prep_choices_map<Adapter>(pc_v, lib.prep_choices, err)) {
			return false;
		}
	}
	Val ev_al;
	if (fc::pack::detail::try_get_field<Adapter>(ceng_v, "EVENT_ALIAS", ev_al) && Adapter::is_dict(ev_al)) {
		Adapter::for_each_key(ev_al, [&](const std::string &ak, const Val &av) -> bool {
			EventId ev = EV_ALWAYS;
			if (fc::pack::parse_event_id(Adapter::as_string(av), ev)) {
				lib.event_alias[ak] = ev;
			}
			return true;
		});
	}

	Val cm;
	if (!fc::pack::detail::try_get_field<Adapter>(ceng_v, "CHARACTER_MODS", cm) || !Adapter::is_dict(cm)) {
		err = "combat_engine missing CHARACTER_MODS";
		return false;
	}
	std::unordered_set<std::string> ctx_mods;
	Val ctx_v;
	if (fc::pack::detail::try_get_field<Adapter>(cm, "ctx_mods", ctx_v) && Adapter::is_array(ctx_v)) {
		Adapter::for_each_elem(ctx_v, [&](const Val &e) -> bool {
			ctx_mods.insert(Adapter::as_string(e));
			return true;
		});
	}
	Val oof_v;
	if (fc::pack::detail::try_get_field<Adapter>(cm, "out_of_fight", oof_v) && Adapter::is_array(oof_v)) {
		Adapter::for_each_elem(oof_v, [&](const Val &e) -> bool {
			lib.out_of_fight.insert(Adapter::as_string(e));
			return true;
		});
	}
	Val stat_v;
	if (fc::pack::detail::try_get_field<Adapter>(cm, "static", stat_v) && Adapter::is_array(stat_v)) {
		Adapter::for_each_elem(stat_v, [&](const Val &e) -> bool {
			std::string s = Adapter::as_string(e);
			if (s == "khi_huyet_pct") {
				lib.static_mods[s] = SM_KHI_HUYET;
			} else if (s == "linh_luc_pct") {
				lib.static_mods[s] = SM_LINH_LUC;
			} else if (s == "body_shield_pct") {
				lib.static_mods[s] = SM_BODY_SHIELD;
			} else if (s == "defense_pct") {
				lib.static_mods[s] = SM_DEFENSE;
			} else if (s == "ward_efficiency_pct") {
				lib.static_mods[s] = SM_WARD_EFF;
			} else if (s == "than_thuc_pct") {
				lib.static_mods[s] = SM_THAN_THUC;
			} else if (s == "stack_effect_pct") {
				lib.static_mods[s] = SM_STACK_EFF;
			} else if (s == "stack_duration_pct") {
				lib.static_mods[s] = SM_STACK_DUR;
			}
			return true;
		});
	}
	Val sc_el;
	if (fc::pack::detail::try_get_field<Adapter>(cm, "scope_element", sc_el) && Adapter::is_dict(sc_el)) {
		Adapter::for_each_key(sc_el, [&](const std::string &sk, const Val &sv) -> bool {
			int ei = fc::pack::index_of_name(k.el_names, Adapter::as_string(sv));
			if (ei >= 0) {
				lib.scope_element[sk] = ei;
			}
			return true;
		});
	}
	Val sc_dt;
	if (fc::pack::detail::try_get_field<Adapter>(cm, "scope_dtype", sc_dt) && Adapter::is_dict(sc_dt)) {
		Adapter::for_each_key(sc_dt, [&](const std::string &sk, const Val &sv) -> bool {
			int di = fc::pack::index_of_name(k.dt_names, Adapter::as_string(sv));
			if (di >= 0) {
				lib.scope_dtype[sk] = di;
			}
			return true;
		});
	}
	Val pass_v;
	if (!fc::pack::detail::try_get_field<Adapter>(cm, "passive", pass_v) || !Adapter::is_dict(pass_v)) {
		err = "CHARACTER_MODS missing passive";
		return false;
	}
	{
		bool ok = true;
		Adapter::for_each_key(pass_v, [&](const std::string &pk, const Val &pv) -> bool {
			if (!Adapter::is_array(pv)) {
				return true;
			}
			std::vector<Val> elems;
			Adapter::for_each_elem(pv, [&](const Val &e) -> bool {
				elems.push_back(e);
				return true;
			});
			if (elems.size() < 2) {
				return true;
			}
			std::string mks = Adapter::as_string(elems[0]);
			ModKeyId mk = MK_L1;
			if (!fc::pack::parse_mod_key(mks, mk)) {
				err = "CHARACTER_MODS.passive unknown mod key: " + mks;
				ok = false;
				return false;
			}
			lib.passive_mods[pk] = PassiveModSpec{ mk, Adapter::as_double(elems[1]),
				ctx_mods.find(mks) != ctx_mods.end() };
			return true;
		});
		if (!ok) {
			return false;
		}
	}

	// Base elements mask (fire, water, earth, metal, wood)
	static const char *kBaseEls[5] = { "fire", "water", "earth", "metal", "wood" };
	lib.base_element_mask = 0u;
	for (int i = 0; i < 5; i++) {
		int ei = fc::pack::index_of_name(k.el_names, kBaseEls[i]);
		if (ei >= 0 && ei < 32) {
			lib.base_element_mask |= (1u << ei);
		}
	}

	// 2. combat_library.constants
	Val c_v;
	if (!fc::pack::detail::try_get_field<Adapter>(clib_v, "constants", c_v) || !Adapter::is_dict(c_v)) {
		err = "combat_library missing constants";
		return false;
	}
	auto read_arr_d = [&](const Val &obj, const char *key, double *dst, int n) {
		std::vector<double> tmp;
		if (r.read_doubles(obj, key, tmp, n)) {
			for (int i = 0; i < n; i++) {
				dst[i] = tmp[static_cast<size_t>(i)];
			}
		}
	};
	auto read_vec_d = [&](const Val &obj, const char *key, std::vector<double> &dst) {
		std::vector<double> tmp;
		if (r.read_doubles(obj, key, tmp, -1) && !tmp.empty()) {
			dst = std::move(tmp);
		}
	};
	auto read_vec_i = [&](const Val &obj, const char *key, std::vector<int> &dst) {
		std::vector<double> tmp;
		if (r.read_doubles(obj, key, tmp, -1) && !tmp.empty()) {
			dst.resize(tmp.size());
			for (size_t i = 0; i < tmp.size(); i++) {
				dst[i] = static_cast<int>(tmp[i]);
			}
		}
	};
	read_vec_d(c_v, "typical_ws", lib.typical_ws);
	read_vec_d(c_v, "typical_block", lib.typical_block);
	lib.w_ref = r.num_or(c_v, "w_ref", 2.587);
	lib.drain_44 = r.num_or(c_v, "drain_44", 0.2);
	lib.common_ward = r.num_or(c_v, "common_ward", 342.5);
	read_arr_d(c_v, "layer_caps", lib.layer_caps, 5);
	read_arr_d(c_v, "l1_soft", lib.l1_soft, 2);
	read_arr_d(c_v, "defence_layer_caps", lib.defence_layer_caps, 4);
	lib.crit_chance_cap = r.num_or(c_v, "crit_chance_cap", 0.5);
	lib.crit_mult_cap = r.num_or(c_v, "crit_mult_cap", 3.0);
	read_vec_i(c_v, "slots_by_realm", lib.slots_by_realm);
	read_vec_i(c_v, "ward_slots_by_realm", lib.ward_slots_by_realm);
	lib.ward_slot_sense_step = r.num_or(c_v, "ward_slot_sense_step", 1.75);
	lib.cost_scale = r.num_or(c_v, "cost_scale", 0.5);

	Val lak_v;
	if (fc::pack::detail::try_get_field<Adapter>(c_v, "lib_art_keys", lak_v) && Adapter::is_array(lak_v)) {
		Adapter::for_each_elem(lak_v, [&](const Val &e) -> bool {
			lib.lib_art_keys.insert(Adapter::as_string(e));
			return true;
		});
	}

	Val fd_v;
	if (fc::pack::detail::try_get_field<Adapter>(c_v, "file_defaults", fd_v) && Adapter::is_dict(fd_v)) {
		read_arr_d(fd_v, "crit", lib.file_crit, 2);
		lib.file_cost_share = r.num_or(fd_v, "cost_share", 0.05);
		lib.file_cooldown = r.num_or(fd_v, "cooldown", 3.0);
		lib.file_n_body = r.num_or(fd_v, "n_body", 1.0883);
		lib.file_n_qi = r.num_or(fd_v, "n_qi", 1.053);
		read_arr_d(fd_v, "ward_layers", lib.file_ward_layers, 4);
		read_arr_d(fd_v, "body_layers", lib.file_body_layers, 4);
		lib.file_drain_base = r.num_or(fd_v, "drain_base", 0.328);
		lib.file_ws_floor = r.num_or(fd_v, "ws_floor", 0.1);
		lib.file_l1_floor = r.num_or(fd_v, "l1_floor", -90.0);
		lib.file_reserved_cap = r.num_or(fd_v, "reserved_cap", 0.9);
	}

	Val bd_v;
	if (!fc::pack::detail::try_get_field<Adapter>(c_v, "build_defaults", bd_v) || !Adapter::is_dict(bd_v)) {
		err = "combat_library.constants missing build_defaults";
		return false;
	}
	{
		Profile &bd = lib.build_defaults;
		bd = Profile();
		bd.realm = static_cast<int>(r.num_or(bd_v, "realm", 0.0));
		bd.m = r.num_or(bd_v, "M", 3.273);
		bd.crit = r.num_or(bd_v, "crit", 0.15);
		bd.crit_mult = r.num_or(bd_v, "crit_mult", 1.7);
		bd.evade = r.num_or(bd_v, "evade", 0.0);
		bd.acc = r.num_or(bd_v, "acc", 0.0);
		bd.n_body = r.num_or(bd_v, "n_body", 1.0883);
		bd.n_qi = r.num_or(bd_v, "n_qi", 1.053);
		bd.ward_pts = r.num_or(bd_v, "ward_pts", 448.0);
		bd.drain = r.num_or(bd_v, "drain", 0.959);
		bd.block = r.num_or(bd_v, "block", 15.0);
		bd.regen_bonus = r.num_or(bd_v, "regen_bonus", 0.0);
		bd.hregen = r.num_or(bd_v, "hregen", 0.0);
		bd.cost_red = r.num_or(bd_v, "cost_red", 0.0);
		bd.gain_on_hit = r.num_or(bd_v, "gain_on_hit", 0.0);
		bd.leech_qi = r.num_or(bd_v, "leech_qi", 0.0);
		bd.leech_hp = r.num_or(bd_v, "leech_hp", 0.0);
		bd.hp_pay = r.num_or(bd_v, "hp_pay", 0.0);
		bd.healing = r.num_or(bd_v, "healing", 0.0);
		bd.cleanse_pulse = static_cast<int>(r.num_or(bd_v, "cleanse_pulse", 0.0));
		bd.cleanse_cost = r.num_or(bd_v, "cleanse_cost", 0.0);
		bd.cleanse_share = r.num_or(bd_v, "cleanse_share", 0.0);
		bd.art_speed_pct = r.num_or(bd_v, "art_speed_pct", 0.0);
		bd.basic_speed_pct = r.num_or(bd_v, "basic_speed_pct", 0.0);
		bd.opening_haste_pct = r.num_or(bd_v, "opening_haste_pct", 0.0);
		bd.basic_coef_add = r.num_or(bd_v, "basic_coef_add", 0.0);
		bd.ward_layer = r.num_or(bd_v, "ward_layer", 1.0);
		bd.body_pts = r.num_or(bd_v, "body_pts", 0.0);
		bd.body_block = r.num_or(bd_v, "body_block", 0.0);
		bd.bs_mult = r.num_or(bd_v, "bs_mult", 1.0);
		bd.body_shield = r.num_or(bd_v, "body_shield", 0.0);
		bd.divine_sense = r.num_or(bd_v, "divine_sense", 1.0);
		bd.soul_res = r.num_or(bd_v, "soul_res", 0.0);
		bd.x_soul = r.num_or(bd_v, "x_soul", 0.0);
		bd.tam_ma = r.num_or(bd_v, "tam_ma", 0.0);
		bd.timer_resist = r.num_or(bd_v, "timer_resist", 0.0);
		bd.ward_bill_pct = r.num_or(bd_v, "ward_bill_pct", 0.0);
		bd.refusals = static_cast<int>(r.num_or(bd_v, "refusals", 1.0));
		bd.boss = r.flag(bd_v, "boss");
		bd.reserved = r.num_or(bd_v, "reserved", 0.0);
		bd.stage_mult = r.num_or(bd_v, "stage_mult", 1.0);
	}
	if (!r.ok()) {
		err = r.err;
		return false;
	}

	// 3. combat_library.arts
	Val arts_v;
	if (!fc::pack::detail::try_get_field<Adapter>(clib_v, "arts", arts_v) || !Adapter::is_dict(arts_v)) {
		err = "combat_library missing arts";
		return false;
	}
	{
		bool ok = true;
		Adapter::for_each_key(arts_v, [&](const std::string &aid, const Val &ad) -> bool {
			if (!Adapter::is_dict(ad)) {
				return true;
			}
			LibArtEntry entry;
			// Requires (root_has / root_lacks)
			Val req_v;
			if (fc::pack::detail::try_get_non_nil<Adapter>(ad, "requires", req_v) && Adapter::is_dict(req_v)) {
				auto parse_req_list = [&](const char *rk, std::vector<int> &dst) {
					Val rv;
					if (!fc::pack::detail::try_get_non_nil<Adapter>(req_v, rk, rv)) {
						return;
					}
					if (fc::pack::detail::adapter_is_string<Adapter>(rv)) {
						int ei = fc::pack::index_of_name(k.el_names, Adapter::as_string(rv));
						dst.push_back(ei);
					} else if (Adapter::is_array(rv)) {
						Adapter::for_each_elem(rv, [&](const Val &e) -> bool {
							int ei = fc::pack::index_of_name(k.el_names, Adapter::as_string(e));
							dst.push_back(ei);
							return true;
						});
					}
				};
				parse_req_list("root_has", entry.req_root_has);
				parse_req_list("root_lacks", entry.req_root_lacks);
			}

			// Counters first so we know counters[0].id for default movement_counter
			Val ctrs_v;
			std::string first_cid;
			if (fc::pack::detail::try_get_non_nil<Adapter>(ad, "counters", ctrs_v) && Adapter::is_array(ctrs_v)) {
				Adapter::for_each_elem(ctrs_v, [&](const Val &cv) -> bool {
					CounterDef c;
					if (!detail::compile_raw_counter<Adapter>(cv, c, err)) {
						err = "lib art " + aid + ": " + err;
						ok = false;
						return false;
					}
					if (first_cid.empty()) {
						first_cid = c.id;
					}
					entry.counters.push_back(std::move(c));
					return true;
				});
				if (!ok) {
					return false;
				}
			}

			// States
			Val sts_v;
			if (fc::pack::detail::try_get_non_nil<Adapter>(ad, "states", sts_v) && Adapter::is_array(sts_v)) {
				Adapter::for_each_elem(sts_v, [&](const Val &sv) -> bool {
					StateDef st;
					bool is_start = false;
					if (!detail::compile_raw_state<Adapter>(k, sv, st, is_start, err)) {
						err = "lib art " + aid + ": " + err;
						ok = false;
						return false;
					}
					entry.states.push_back(std::move(st));
					entry.state_is_start.push_back(is_start ? 1 : 0);
					return true;
				});
				if (!ok) {
					return false;
				}
			}

			// Effects
			Val effs_v;
			if (fc::pack::detail::try_get_non_nil<Adapter>(ad, "effects", effs_v) && Adapter::is_array(effs_v)) {
				Adapter::for_each_elem(effs_v, [&](const Val &ev) -> bool {
					EffectDef ef;
					if (!detail::compile_raw_effect<Adapter>(k, lib, ev, ef, err)) {
						err = "lib art " + aid + ": " + err;
						ok = false;
						return false;
					}
					entry.effects.push_back(std::move(ef));
					return true;
				});
				if (!ok) {
					return false;
				}
			}

			if (!detail::compile_raw_art<Adapter>(k, lib, ad, aid, true, first_cid, nullptr, 0.0, entry.art,
						entry.raw_c_art, entry.raw_cost_share, err)) {
				err = "lib art " + aid + ": " + err;
				ok = false;
				return false;
			}
			lib.arts.emplace(aid, std::move(entry));
			return true;
		});
		if (!ok) {
			return false;
		}
	}

	// 4. combat_library.items
	Val items_v;
	if (fc::pack::detail::try_get_field<Adapter>(clib_v, "items", items_v) && Adapter::is_dict(items_v)) {
		bool ok = true;
		Adapter::for_each_key(items_v, [&](const std::string &iid, const Val &it) -> bool {
			if (!Adapter::is_dict(it)) {
				return true;
			}
			LibItemEntry entry;
			entry.role = r.str_or(it, "role");
			bool is_armour = (entry.role == "body_gear");

			Val atags_v;
			if (fc::pack::detail::try_get_non_nil<Adapter>(it, "art_tags", atags_v) && Adapter::is_array(atags_v)) {
				Adapter::for_each_elem(atags_v, [&](const Val &sub) -> bool {
					std::vector<std::string> tags;
					if (r.read_strings(sub, tags)) {
						entry.art_tags.push_back(std::move(tags));
					}
					return true;
				});
			}

			Val mods_v;
			if (fc::pack::detail::try_get_non_nil<Adapter>(it, "modifiers", mods_v)) {
				if (!detail::parse_modifier_lines<Adapter>(k, lib, mods_v, "item:" + iid, entry.static_lines,
							entry.has_passive, entry.passive, err)) {
					ok = false;
					return false;
				}
			}

			Val wards_v;
			if (fc::pack::detail::try_get_non_nil<Adapter>(it, "wards", wards_v) && Adapter::is_array(wards_v)) {
				Adapter::for_each_elem(wards_v, [&](const Val &wv) -> bool {
					LibWard lw;
					if (!detail::parse_lib_ward<Adapter>(k, wv, is_armour, true, lw, err)) {
						err = "item " + iid + ": " + err;
						ok = false;
						return false;
					}
					if (lw.has_fields) {
						entry.wards.push_back(std::move(lw));
					}
					return true;
				});
				if (!ok) {
					return false;
				}
			}

			Val res_v;
			if (fc::pack::detail::try_get_non_nil<Adapter>(it, "reserve_arts", res_v) && Adapter::is_array(res_v)) {
				Adapter::for_each_elem(res_v, [&](const Val &rv) -> bool {
					if (!Adapter::is_dict(rv)) {
						return true;
					}
					entry.reserve_total += r.num_or(rv, "reserve", 0.0);
					std::string rid = r.str_or(rv, "id");
					Val gv;
					if (fc::pack::detail::try_get_non_nil<Adapter>(rv, "grants", gv)) {
						bool has_rp = false;
						EffectDef rp;
						if (!detail::parse_modifier_lines<Adapter>(k, lib, gv, "reserve:" + iid + ":" + rid,
									entry.reserve_static_lines, has_rp, rp, err)) {
							ok = false;
							return false;
						}
						if (has_rp) {
							entry.reserve_passives.push_back(std::move(rp));
						}
					}
					return true;
				});
				if (!ok) {
					return false;
				}
			}

			Val effs_v;
			if (fc::pack::detail::try_get_non_nil<Adapter>(it, "effects", effs_v) && Adapter::is_array(effs_v)) {
				Adapter::for_each_elem(effs_v, [&](const Val &efv) -> bool {
					std::string sh = detail::split_effect_short(Adapter::as_string(efv));
					entry.effect_shorts_lower.push_back(detail::to_ascii_lower(sh));
					entry.effect_shorts.push_back(std::move(sh));
					return true;
				});
			}

			lib.items.emplace(iid, std::move(entry));
			return true;
		});
		if (!ok) {
			return false;
		}
	}

	// 5. combat_effects.effects
	if (Adapter::is_dict(ceff_v)) {
		Val eff_map;
		if (fc::pack::detail::try_get_field<Adapter>(ceff_v, "effects", eff_map) && Adapter::is_dict(eff_map)) {
			bool ok = true;
			Adapter::for_each_key(eff_map, [&](const std::string &ename, const Val &ev) -> bool {
				if (!Adapter::is_dict(ev)) {
					return true;
				}
				LibEffectEntry entry;
				entry.is_pptb = (ename == "Playing Past the Break");
				entry.is_sky_array = (ename == "The Sky Is Your Array");
				Val nr_v;
				if (fc::pack::detail::try_get_non_nil<Adapter>(ev, "not_run", nr_v)) {
					bool is_nr = fc::pack::detail::adapter_is_string<Adapter>(nr_v)
							? !Adapter::as_string(nr_v).empty()
							: Adapter::as_bool(nr_v);
					if (is_nr) {
						entry.not_run = true;
						lib.effects.emplace(ename, std::move(entry));
						return true;
					}
				}

				Val lines_v;
				if (fc::pack::detail::try_get_non_nil<Adapter>(ev, "lines", lines_v)) {
					if (!detail::parse_modifier_lines<Adapter>(k, lib, lines_v, "lines:" + ename, entry.lines_static,
								entry.has_lines_passive, entry.lines_passive, err)) {
						ok = false;
						return false;
					}
				}

				Val pm_v;
				if (fc::pack::detail::try_get_non_nil<Adapter>(ev, "pool_more", pm_v) && Adapter::is_dict(pm_v)) {
					entry.pool_more_body = r.num_or(pm_v, "n_body", 1.0);
					entry.pool_more_qi = r.num_or(pm_v, "n_qi", 1.0);
				}

				Val sa_v;
				if (fc::pack::detail::try_get_non_nil<Adapter>(ev, "stack_alias", sa_v) && Adapter::is_dict(sa_v)) {
					Adapter::for_each_key(sa_v, [&](const std::string &el_name, const Val &lst) -> bool {
						int ei = fc::pack::index_of_name(k.el_names, el_name);
						if (ei < 0) {
							return true;
						}
						std::vector<int> targets;
						Adapter::for_each_elem(lst, [&](const Val &e2) -> bool {
							int ei2 = fc::pack::index_of_name(k.el_names, Adapter::as_string(e2));
							if (ei2 >= 0) {
								targets.push_back(ei2);
							}
							return true;
						});
						entry.stack_alias.emplace_back(ei, std::move(targets));
						return true;
					});
				}

				entry.no_ward = r.flag(ev, "no_ward");
				entry.diagram_always = r.flag(ev, "diagram_always");
				Val ot_v;
				if (fc::pack::detail::try_get_non_nil<Adapter>(ev, "only_tag", ot_v)) {
					std::string ts = Adapter::as_string(ot_v);
					if (!ts.empty()) {
						entry.only_tag = k.intern_tag(ts);
					}
				}

				Val cnt_v;
				if (fc::pack::detail::try_get_non_nil<Adapter>(ev, "count", cnt_v) && Adapter::is_dict(cnt_v)) {
					entry.has_count = true;
					Val ex_v;
					if (fc::pack::detail::try_get_non_nil<Adapter>(cnt_v, "exact", ex_v)) {
						entry.count_spec.has_exact = true;
						entry.count_spec.exact_val = Adapter::as_double(ex_v);
					}
					Val of_v;
					if (fc::pack::detail::try_get_non_nil<Adapter>(cnt_v, "of", of_v)) {
						entry.count_spec.has_of = true;
						entry.count_spec.of = Adapter::as_string(of_v);
						Val cap_v;
						if (fc::pack::detail::try_get_non_nil<Adapter>(cnt_v, "cap", cap_v)) {
							entry.count_spec.has_cap = true;
							entry.count_spec.cap = Adapter::as_double(cap_v);
						}
					} else {
						Val role_v;
						if (fc::pack::detail::try_get_non_nil<Adapter>(cnt_v, "role", role_v)) {
							entry.count_spec.has_role = true;
							entry.count_spec.role = Adapter::as_string(role_v);
						} else {
							entry.count_spec.art_tag = r.str_or(cnt_v, "art_tag");
						}
						entry.count_spec.minus = static_cast<int>(r.num_or(cnt_v, "minus", 0.0));
					}
				}

				Val recs_v;
				if (fc::pack::detail::try_get_non_nil<Adapter>(ev, "records", recs_v) && Adapter::is_array(recs_v)) {
					Adapter::for_each_elem(recs_v, [&](const Val &rv) -> bool {
						LibEffectRecord rec;
						if (!detail::compile_raw_effect<Adapter>(k, lib, rv, rec.def, err, true, &rec.fixed,
									&rec.bool_mod_pos)) {
							err = "lib effect " + ename + ": " + err;
							ok = false;
							return false;
						}
						entry.records.push_back(std::move(rec));
						return true;
					});
					if (!ok) {
						return false;
					}
				}

				Val ctrs_v;
				if (fc::pack::detail::try_get_non_nil<Adapter>(ev, "counters", ctrs_v) && Adapter::is_array(ctrs_v)) {
					Adapter::for_each_elem(ctrs_v, [&](const Val &cv) -> bool {
						CounterDef c;
						if (!detail::compile_raw_counter<Adapter>(cv, c, err)) {
							err = "lib effect " + ename + ": " + err;
							ok = false;
							return false;
						}
						entry.counters.push_back(std::move(c));
						return true;
					});
					if (!ok) {
						return false;
					}
				}

				Val sts_v;
				if (fc::pack::detail::try_get_non_nil<Adapter>(ev, "states", sts_v) && Adapter::is_array(sts_v)) {
					Adapter::for_each_elem(sts_v, [&](const Val &sv) -> bool {
						StateDef st;
						bool is_start = false;
						if (!detail::compile_raw_state<Adapter>(k, sv, st, is_start, err)) {
							err = "lib effect " + ename + ": " + err;
							ok = false;
							return false;
						}
						entry.states.push_back(std::move(st));
						entry.state_is_start.push_back(is_start ? 1 : 0);
						return true;
					});
					if (!ok) {
						return false;
					}
				}

				Val st_v;
				if (fc::pack::detail::try_get_non_nil<Adapter>(ev, "static", st_v)) {
					bool dummy_hp = false;
					EffectDef dummy_p;
					if (!detail::parse_modifier_lines<Adapter>(k, lib, st_v, "static:" + ename, entry.static_lines,
								dummy_hp, dummy_p, err)) {
						ok = false;
						return false;
					}
				}

				entry.reserve = r.num_or(ev, "reserve", 0.0);
				Val fs_v;
				if (fc::pack::detail::try_get_non_nil<Adapter>(ev, "free_slots", fs_v) && Adapter::is_dict(fs_v)) {
					Adapter::for_each_key(fs_v, [&](const std::string &fk, const Val &fv) -> bool {
						entry.free_slots[fk] += static_cast<int>(Adapter::as_int(fv));
						return true;
					});
				}
				entry.free_slots_min_cd = r.num_or(ev, "free_slots_min_cd", 0.0);
				entry.body_as_l3 = r.flag(ev, "body_as_L3");
				entry.unscoped_to_scope = r.num_or(ev, "unscoped_to_scope", 0.0);
				entry.carried_ground = r.flag(ev, "carried_ground");
				entry.disable_full_set = r.flag(ev, "disable_full_set");
				Val atg_v;
				if (fc::pack::detail::try_get_non_nil<Adapter>(ev, "art_tag_grant", atg_v) && Adapter::is_array(atg_v)) {
					Adapter::for_each_elem(atg_v, [&](const Val &rv) -> bool {
						if (!Adapter::is_dict(rv)) {
							return true;
						}
						std::string if_s = r.str_or(rv, "if_tag");
						if (if_s.empty()) {
							return true;
						}
						ArtTagGrantRule rule;
						rule.if_tag_id = k.intern_tag(if_s);
						rule.if_element = fc::pack::index_of_name(k.el_names, if_s);
						if (rule.if_element < 0) {
							auto eit = lib.scope_element.find(if_s);
							if (eit != lib.scope_element.end()) {
								rule.if_element = eit->second;
							}
						}
						Val add_v;
						if (fc::pack::detail::try_get_non_nil<Adapter>(rv, "add_tags", add_v)
								&& Adapter::is_array(add_v)) {
							Adapter::for_each_elem(add_v, [&](const Val &tv) -> bool {
								std::string ts = Adapter::as_string(tv);
								if (!ts.empty()) {
									int32_t tid = k.intern_tag(ts);
									if (tid != TAG_NONE) {
										rule.add_tags.push_back(tid);
									}
								}
								return true;
							});
						}
						std::string also_el = r.str_or(rv, "also_element");
						if (!also_el.empty()) {
							int eel = fc::pack::index_of_name(k.el_names, also_el);
							if (eel < 0) {
								auto eit = lib.scope_element.find(also_el);
								if (eit != lib.scope_element.end()) {
									eel = eit->second;
								}
							}
							if (eel >= 0 && eel < 32) {
								rule.also_element = eel;
							}
						}
						entry.art_tag_grants.push_back(std::move(rule));
						return true;
					});
				}
				lib.effects.emplace(ename, std::move(entry));
				return true;
			});
			if (!ok) {
				return false;
			}
		}
	}

	// 6. items_sets
	if (Adapter::is_dict(sets_v)) {
		Val sc_v;
		if (fc::pack::detail::try_get_field<Adapter>(sets_v, "constants", sc_v) && Adapter::is_dict(sc_v)) {
			lib.set_bonus_min_pieces = static_cast<int>(r.num_or(sc_v, "set_bonus_min_pieces", 2.0));
		}
		Val slist_v;
		if (fc::pack::detail::try_get_field<Adapter>(sets_v, "sets", slist_v) && Adapter::is_array(slist_v)) {
			bool ok = true;
			Adapter::for_each_elem(slist_v, [&](const Val &sv) -> bool {
				if (!Adapter::is_dict(sv)) {
					return true;
				}
				LibSetEntry se;
				se.id = r.str_or(sv, "id");
				Val pcs_v;
				if (fc::pack::detail::try_get_field<Adapter>(sv, "pieces", pcs_v) && Adapter::is_array(pcs_v)) {
					Adapter::for_each_elem(pcs_v, [&](const Val &pc) -> bool {
						se.pieces.insert(Adapter::as_string(pc));
						return true;
					});
				}
				Val bon_v;
				if (fc::pack::detail::try_get_field<Adapter>(sv, "bonuses", bon_v) && Adapter::is_array(bon_v)) {
					Adapter::for_each_elem(bon_v, [&](const Val &bv) -> bool {
						if (!Adapter::is_dict(bv)) {
							return true;
						}
						LibSetBonus sb;
						Val bp_v;
						if (fc::pack::detail::try_get_non_nil<Adapter>(bv, "pieces", bp_v)) {
							sb.has_pieces = true;
							sb.pieces = static_cast<int>(Adapter::as_int(bp_v));
						} else {
							sb.pieces = lib.set_bonus_min_pieces;
						}
						Val mods_v;
						if (fc::pack::detail::try_get_non_nil<Adapter>(bv, "modifiers", mods_v)) {
							if (!detail::parse_modifier_lines<Adapter>(k, lib, mods_v, "set:" + se.id, sb.static_lines,
										sb.has_passive, sb.passive, err)) {
								ok = false;
								return false;
							}
						}
						Val rec_v;
						if (fc::pack::detail::try_get_non_nil<Adapter>(bv, "record", rec_v) && Adapter::is_dict(rec_v)) {
							sb.has_record = true;
							if (!detail::compile_raw_effect<Adapter>(k, lib, rec_v, sb.inline_record, err)) {
								err = "set " + se.id + ": " + err;
								ok = false;
								return false;
							}
							int eff_need = sb.has_pieces ? sb.pieces : static_cast<int>(se.pieces.size());
							sb.inline_record.id = (eff_need == static_cast<int>(se.pieces.size()))
									? ("set:" + se.id + ":full")
									: ("set:" + se.id + ":" + std::to_string(eff_need));
							sb.inline_record.id_hash = fnv1a_64(sb.inline_record.id);
						} else {
							Val ef_v;
							if (fc::pack::detail::try_get_non_nil<Adapter>(bv, "effect", ef_v)) {
								sb.has_effect = true;
								sb.effect_short = detail::split_effect_short(Adapter::as_string(ef_v));
							}
						}
						se.bonuses.push_back(std::move(sb));
						return true;
					});
					if (!ok) {
						return false;
					}
				}
				lib.sets.push_back(std::move(se));
				return true;
			});
			if (!ok) {
				return false;
			}
		}
	}

	return true;
}

// ---------------------------------------------------------------- compile_build_file

namespace detail {

// Mutable scratch state during one compile_build_file() call (stack/local only, thread-safe).
struct CompileState {
	int realm = 0;
	int bonus_slots = 0;
	double base_x[5] = { 0.0, 0.0, 0.0, 0.0, 0.0 };
	double base_m = 1.0;

	bool has_n_body = false;
	double n_body = 1.0883;
	bool has_n_qi = false;
	double n_qi = 1.053;
	bool pool_pct_init = false;
	double pool_base_body = 1.0883;
	double pool_base_qi = 1.053;
	double pool_pct_body = 0.0;
	double pool_pct_qi = 0.0;
	double pool_more_body = 1.0;
	double pool_more_qi = 1.0;

	// Ward state
	bool ward_has_ws_base = false;
	double ward_ws_base = 0.0;
	bool ward_has_we = false;
	double ward_we = 0.0;
	bool ward_has_payload = false;
	double ward_payload = 0.0;
	bool ward_has_drain_base = false;
	double ward_drain_base = 0.0;
	bool ward_has_block = false;
	double ward_block = 0.0;
	double ward_shield_prep_pts = 0.0;
	bool ward_has_layers = false;
	double ward_layers[4] = { 40.0, 40.0, 20.0, 10.0 };

	// Body state
	bool body_present = false;
	double body_block = 0.0;
	double body_resistance = 0.0;
	double body_shield = 0.0;
	bool body_has_layers = false;
	double body_layers[4] = { 0.0, 0.0, 0.0, 0.0 };

	bool has_divine_sense = false;
	double divine_sense = 1.0;
	bool has_stage_mult = false;
	double stage_mult = 1.0;

	double reserved = 0.0;
	bool no_ward = false;
	bool diagram_always = false;

	// Stack tables: [0..nel-1 or MAXEL for "*"][0=buff, 1=debuff, 2="*"]
	double stack_eff[MAXEL + 1][3];
	bool has_stack_eff = false;
	double stack_dur[MAXEL + 1][3];
	bool has_stack_dur = false;

	double purity[MAXEL];
	bool purity_pos[MAXEL];

	// stack_alias: bitmask of target elements per source element
	uint32_t stack_alias_mask[MAXEL];

	std::vector<int32_t> only_tags;
	std::vector<LibWard> extra_wards;
	std::vector<ArtDef> arts;
	std::vector<ArtDef> alt_arts;
	std::vector<EffectDef> effects;
	std::vector<CounterDef> counters;
	std::unordered_map<uint64_t, int> counter_idx;
	std::vector<StateDef> states;
	std::unordered_map<uint64_t, int> state_idx;
	int state_start_idx = -1;
	std::vector<int> state_start_indices;
	std::vector<MeterDef> meters;
	std::unordered_map<uint64_t, int> meter_idx;
	std::unordered_set<std::string> lib_done;
	std::vector<std::string> src_eff_lower; // lowercase ids of src.effects starting with "eff:"
	// Track C Lane C1 compile state
	struct FreeSlotCdRule {
		int count = 0;
		double min_cd = 0.0;
	};
	std::unordered_map<std::string, int> free_slots;
	std::unordered_map<std::string, std::vector<FreeSlotCdRule>> free_slots_cd_rules;
	bool body_as_l3 = false;
	bool has_x_art = false;
	std::vector<double> sm_defense_vals;
	std::vector<double> sm_ward_eff_vals;
	double unscoped_to_scope = 0.0;
	bool carried_ground = false;
	bool disable_full_set = false;
	int incomplete_sets = 0;
	int weapon_count = 0;
	int sword_count = 0;
	std::vector<ArtTagGrantRule> art_tag_grants;
	std::vector<std::pair<int32_t, double>> life_extra;
	std::vector<std::pair<int32_t, double>> life_add;

	CompileState() {
		for (int e = 0; e <= MAXEL; e++) {
			for (int k = 0; k < 3; k++) {
				stack_eff[e][k] = 0.0;
				stack_dur[e][k] = 0.0;
			}
		}
		for (int e = 0; e < MAXEL; e++) {
			purity[e] = 0.0;
			purity_pos[e] = false;
			stack_alias_mask[e] = 0u;
		}
	}

	void ensure_pool_pct(const LibraryData &lib) {
		if (!pool_pct_init) {
			pool_pct_init = true;
			pool_base_body = has_n_body ? n_body : lib.file_n_body;
			pool_base_qi = has_n_qi ? n_qi : lib.file_n_qi;
			pool_pct_body = 0.0;
			pool_pct_qi = 0.0;
		}
	}

	void apply_static_lines(const LibraryData &lib, const std::vector<StaticModLine> &lines) {
		if (lines.empty()) {
			return;
		}
		ensure_pool_pct(lib);
		for (const StaticModLine &ln : lines) {
			switch (ln.kind) {
				case SM_KHI_HUYET:
					pool_pct_body += ln.val;
					n_body = pool_base_body * (1.0 + pool_pct_body / 100.0);
					has_n_body = true;
					break;
				case SM_LINH_LUC:
					pool_pct_qi += ln.val;
					n_qi = pool_base_qi * (1.0 + pool_pct_qi / 100.0);
					has_n_qi = true;
					break;
				case SM_BODY_SHIELD:
					body_present = true;
					body_shield += ln.val / 100.0;
					break;
				case SM_DEFENSE: {
					double ws = ward_has_ws_base ? ward_ws_base : at_realm_d(lib.typical_ws, realm);
					if (!ward_has_we) {
						ward_we = ws;
						ward_has_we = true;
					}
					ward_ws_base = ws + ln.val;
					ward_has_ws_base = true;
					sm_defense_vals.push_back(ln.val);
					break;
				}
				case SM_WARD_EFF: {
					double ws = ward_has_ws_base ? ward_ws_base : at_realm_d(lib.typical_ws, realm);
					if (!ward_has_we) {
						ward_we = ws;
						ward_has_we = true;
					}
					ward_we += ln.val;
					sm_ward_eff_vals.push_back(ln.val);
					break;
				}
				case SM_THAN_THUC:
					divine_sense = (has_divine_sense ? divine_sense : 1.0) * (1.0 + ln.val / 100.0);
					has_divine_sense = true;
					break;
				case SM_STACK_EFF:
					stack_eff[ln.el_idx][ln.kind_idx] += ln.val;
					has_stack_eff = true;
					break;
				case SM_STACK_DUR:
					stack_dur[ln.el_idx][ln.kind_idx] += ln.val;
					has_stack_dur = true;
					break;
				case SM_LIFE_SKILL: {
					bool found = false;
					for (auto &kv : life_add) {
						if (kv.first == ln.life_key) {
							kv.second += ln.val;
							found = true;
							break;
						}
					}
					if (!found) {
						life_add.emplace_back(ln.life_key, ln.val);
					}
					break;
				}
			}
		}
	}

	void add_counter_dedup(const CounterDef &c) {
		if (counter_idx.find(c.id_hash) == counter_idx.end()) {
			counter_idx[c.id_hash] = static_cast<int>(counters.size());
			counters.push_back(c);
		}
	}

	void add_state_dedup(const StateDef &st, bool is_start) {
		if (state_idx.find(st.id_hash) == state_idx.end()) {
			int idx = static_cast<int>(states.size());
			state_idx[st.id_hash] = idx;
			states.push_back(st);
			if (is_start) {
				if (state_start_idx < 0) {
					state_start_idx = idx;
				}
				state_start_indices.push_back(idx);
			}
		}
	}

	bool has_own_effect_override(const std::string &short_lower) const {
		for (const std::string &xid : src_eff_lower) {
			if (xid.find(short_lower) != std::string::npos) {
				return true;
			}
		}
		return false;
	}

	int max_art_slots(const LibraryData &lib) const {
		if (lib.slots_by_realm.empty()) {
			return bonus_slots > 1 ? bonus_slots : 1;
		}
		int max_r = static_cast<int>(lib.slots_by_realm.size()) - 1;
		int r = (realm < 0) ? 0 : ((realm > max_r) ? max_r : realm);
		int s = lib.slots_by_realm[static_cast<size_t>(r)] + bonus_slots;
		return s > 1 ? s : 1;
	}

	double compute_lib_count(const LibCountSpec &spec,
			const std::vector<const LibItemEntry *> &worn_items,
			const std::unordered_map<std::string, double> &build_counts) const {
		double res = 0.0;
		if (spec.has_of) {
			auto it = build_counts.find(spec.of);
			double c = (it != build_counts.end()) ? it->second : 0.0;
			res = spec.has_cap ? fmin_(c, spec.cap) : c;
		} else {
			int n = 0;
			for (const LibItemEntry *it : worn_items) {
				if (it == nullptr) {
					continue;
				}
				if (spec.has_role) {
					if (!spec.role.empty() && it->role == spec.role) {
						n++;
					}
				} else {
					for (const auto &tags : it->art_tags) {
						if (std::find(tags.begin(), tags.end(), spec.art_tag) != tags.end()) {
							n++;
							break;
						}
					}
				}
			}
			int diff = n - spec.minus;
			res = static_cast<double>(diff > 0 ? diff : 0);
		}
		if (spec.has_exact) {
			return (std::fabs(res - spec.exact_val) < 1e-9) ? 1.0 : 0.0;
		}
		return res;
	}

	bool add_library_effect(const LibraryData &lib, const std::string &name,
			const std::vector<const LibItemEntry *> &worn_items,
			const std::unordered_map<std::string, double> &counts, bool apply_lines, std::string &err) {
		auto it = lib.effects.find(name);
		if (it == lib.effects.end()) {
			return true; // not in combat_effects.json -> unmodelled, not an error
		}
		const LibEffectEntry &le = it->second;
		if (le.not_run) {
			return true;
		}
		if (apply_lines) {
			apply_static_lines(lib, le.lines_static);
			if (le.has_lines_passive) {
				effects.push_back(le.lines_passive);
			}
		}
		pool_more_body *= le.pool_more_body;
		pool_more_qi *= le.pool_more_qi;
		for (const auto &kv : le.stack_alias) {
			for (int t : kv.second) {
				if (kv.first >= 0 && kv.first < MAXEL && t >= 0 && t < 32) {
					stack_alias_mask[kv.first] |= (1u << t);
				}
			}
		}
		if (le.no_ward) {
			no_ward = true;
		}
		if (le.diagram_always) {
			diagram_always = true;
		}
		if (le.only_tag != TAG_NONE) {
			only_tags.push_back(le.only_tag);
		}

		double n = le.has_count ? compute_lib_count(le.count_spec, worn_items, counts) : 1.0;

		// Snapshot existing effect IDs before iterating records (exact match to BuildFileCompiler._add_library_effect)
		std::unordered_set<uint64_t> have_eff;
		have_eff.reserve(effects.size());
		for (const EffectDef &e : effects) {
			have_eff.insert(e.id_hash);
		}
		for (const LibEffectRecord &rec : le.records) {
			if (have_eff.find(rec.def.id_hash) != have_eff.end()) {
				continue;
			}
			if (n > 0.0 || rec.fixed) {
				EffectDef e = rec.def;
				if (n != 1.0 && !rec.fixed) {
					for (size_t ai = 0; ai < e.actions.size(); ai++) {
						ActionDef &act = e.actions[ai];
						if (act.verb != V_MOD) {
							continue;
						}
						for (size_t mi = 0; mi < act.mod_entries.size(); mi++) {
							bool is_b = false;
							for (const auto &bp : rec.bool_mod_pos) {
								if (bp.first == ai && bp.second == mi) {
									is_b = true;
									break;
								}
							}
							if (!is_b) {
								act.mod_entries[mi].val *= n;
								ModKeyId mk = act.mod_entries[mi].key;
								if (mk == MK_COST_RED && std::abs(act.mod_entries[mi].val) > 1.0) {
									err = "Effect " + e.id + ": scaled cost_red out of range";
									return false;
								}
								if (mk == MK_NEXT_ART_COST) {
									act.next_art_cost = act.mod_entries[mi].val;
								} else if (mk == MK_SOUL_REFLECT) {
									act.soul_reflect = act.mod_entries[mi].val;
								} else if (mk == MK_CURSE_REFLECT) {
									act.curse_reflect = act.mod_entries[mi].val;
								}
							}
						}
					}
				}
				effects.push_back(std::move(e));
			}
		}

		for (const CounterDef &c : le.counters) {
			add_counter_dedup(c);
		}
		for (size_t si = 0; si < le.states.size(); si++) {
			add_state_dedup(le.states[si], si < le.state_is_start.size() && le.state_is_start[si] != 0);
		}
		apply_static_lines(lib, le.static_lines);
		reserved += le.reserve;
		for (const auto &kv : le.free_slots) {
			free_slots[kv.first] += kv.second;
			if (kv.second > 0) {
				free_slots_cd_rules[kv.first].push_back(FreeSlotCdRule{ kv.second, le.free_slots_min_cd });
			}
		}
		if (le.body_as_l3) {
			body_as_l3 = true;
		}
		if (le.unscoped_to_scope > 0.0) {
			unscoped_to_scope = le.unscoped_to_scope;
		}
		if (le.carried_ground) {
			carried_ground = true;
		}
		if (le.is_sky_array) {
			// FP-15: The Sky Is Your Array grants full 1.0 carried strength in every encounter situation.
			int32_t h = life_key_hash("carried_ground_share");
			bool updated = false;
			for (auto &kv : life_extra) {
				if (kv.first == h) {
					kv.second = 1.0;
					updated = true;
					break;
				}
			}
			if (!updated) {
				life_extra.emplace_back(h, 1.0);
			}
		}
		if (le.disable_full_set) {
			disable_full_set = true;
		}
		for (const ArtTagGrantRule &rule : le.art_tag_grants) {
			art_tag_grants.push_back(rule);
		}

		if (le.is_pptb) {
			uint64_t h = fnv1a_64("playing_past_the_break");
			if (meter_idx.find(h) == meter_idx.end()) {
				MeterDef md;
				md.id = "playing_past_the_break";
				md.id_hash = h;
				md.start = 0.0;
				md.p = 0.25;
				meter_idx[h] = static_cast<int>(meters.size());
				meters.push_back(std::move(md));
			}
		}
		return true;
	}
};

// Apply per-slot override fields on a library art entry {"lib": id, ...overrides}
template <typename Adapter>
inline bool apply_lib_art_overrides(const Constants &k, const LibraryData &lib, const typename Adapter::Val &ad,
		const LibArtEntry &la, const double base_x[5], double base_m, ArtDef &a, std::string &err,
		bool *has_x_out = nullptr) {
	using Val = typename Adapter::Val;
	fc::pack::detail::Reader<Adapter> r;
	bool any_override = false;
	bool base_changed = false;
	bool ok = true;
	double cur_c_art = la.raw_c_art;
	double cur_cost_share = la.raw_cost_share;

	Adapter::for_each_key(ad, [&](const std::string &ks, const Val &val) -> bool {
		if (ks == "lib") {
			return true;
		}
		any_override = true;
		if (!is_allowed_art_key(ks)) {
			err = "art override: unknown field " + ks;
			ok = false;
			return false;
		}
		if (ks == "_comment") {
			return true;
		}
		if (ks == "id") {
			a.id = Adapter::as_string(val);
			a.id_hash = fnv1a_64(a.id);
			base_changed = true;
		} else if (ks == "group") {
			a.group = Adapter::as_string(val);
			a.group_hash = fnv1a_64(a.group);
			base_changed = true;
		} else if (ks == "c_art") {
			cur_c_art = Adapter::as_double(val);
			a.c = cur_c_art;
			base_changed = true;
		} else if (ks == "cost_share") {
			cur_cost_share = Adapter::as_double(val);
			a.cost = cur_cost_share / lib.cost_scale;
			base_changed = true;
		} else if (ks == "cooldown") {
			a.cd = Adapter::as_double(val);
			base_changed = true;
		} else if (ks == "element") {
			std::string es = Adapter::as_string(val);
			a.element = fc::pack::index_of_name(k.el_names, es);
			if (a.element < 0 && !es.empty()) {
				auto sit = lib.scope_element.find(to_ascii_lower(es));
				if (sit != lib.scope_element.end()) {
					a.element = sit->second;
				}
			}
			if (a.element < 0) {
				err = a.id + ": element " + es + " is not an engine element";
				ok = false;
				return false;
			}
			base_changed = true;
		} else if (ks == "kind") {
			std::string ks_v = Adapter::as_string(val);
			if (ks_v != "phys" && ks_v != "elem") {
				err = a.id + ": kind must be phys or elem";
				ok = false;
				return false;
			}
			a.dtype = fc::pack::index_of_name(k.dt_names, ks_v);
			base_changed = true;
		} else if (ks == "x") {
			if (has_x_out != nullptr) {
				*has_x_out = true;
			}
			std::vector<double> ax;
			if (Adapter::is_array(val)) {
				Adapter::for_each_elem(val, [&](const Val &e) -> bool {
					ax.push_back(Adapter::as_double(e));
					return true;
				});
			}
			double mx[5];
			for (int j = 0; j < 5; j++) {
				mx[j] = base_x[j] + (static_cast<size_t>(j) < ax.size() ? ax[static_cast<size_t>(j)] : 0.0);
			}
			a.m_mult = offence_m(lib, mx) / base_m;
			base_changed = true;
		} else if (ks == "buff" || ks == "debuff") {
			std::vector<Val> elems;
			if (Adapter::is_array(val)) {
				Adapter::for_each_elem(val, [&](const Val &e) -> bool {
					elems.push_back(e);
					return true;
				});
			}
			double n = !elems.empty() ? Adapter::as_double(elems[0]) : 0.0;
			double dur = (elems.size() < 2 || Adapter::is_nil(elems[1])) ? -1.0 : Adapter::as_double(elems[1]);
			if (ks == "buff") {
				a.buff_n = n;
				a.buff_dur = dur;
			} else {
				a.debuff_n = n;
				a.debuff_dur = dur;
			}
			base_changed = true;
		} else if (ks == "c_heal") {
			a.heal = Adapter::as_double(val);
			base_changed = true;
		} else if (ks == "qi_restore") {
			a.qi_restore = Adapter::as_double(val);
			base_changed = true;
		} else if (ks == "cleanse") {
			a.cleanse = static_cast<int>(Adapter::as_int(val));
			base_changed = true;
		} else if (ks == "hp_cost") {
			a.hp_cost = Adapter::as_double(val);
			base_changed = true;
		} else if (ks == "bypass") {
			a.bypass = Adapter::as_double(val);
			base_changed = true;
		} else if (ks == "charges") {
			a.charges = static_cast<int>(Adapter::as_int(val));
			if (a.charges < 1) {
				err = a.id + ": charges must be at least 1";
				ok = false;
				return false;
			}
			base_changed = true;
		} else if (ks == "soul_pct") {
			a.soul_pct = Adapter::as_double(val);
			base_changed = true;
		} else if (ks == "soul_part") {
			a.soul_part = Adapter::as_double(val);
			if (a.soul_part > 0.30 + 1e-9) {
				err = a.id + ": added Soul part is over 0.30 (R11)";
				ok = false;
				return false;
			}
			base_changed = true;
		} else if (ks == "escape") {
			a.escape = Adapter::as_double(val);
			base_changed = true;
		} else if (ks == "pool") {
			std::string ps = Adapter::as_string(val);
			a.pool = (ps == "qi") ? POOL_QI : ((ps == "tam_ma") ? POOL_TAM_MA : ((ps == "than_thuc") ? POOL_THAN_THUC : -1));
			if (a.pool < 0) {
				err = a.id + ": unknown pool " + ps;
				ok = false;
				return false;
			}
			base_changed = true;
		} else if (ks == "split") {
			a.split.clear();
			if (Adapter::is_array(val)) {
				Adapter::for_each_elem(val, [&](const Val &e) -> bool {
					a.split.push_back(Adapter::as_double(e));
					return true;
				});
			}
			base_changed = true;
		} else if (ks == "convert") {
			a.convert_share = 0.0;
			a.convert_to = -1;
			if (Adapter::is_dict(val)) {
				double sh = r.num_or(val, "share", 0.0);
				if (sh != 0.0) {
					std::string cto = r.str_or(val, "to");
					a.convert_share = sh;
					if (cto == "least_resisted") {
						a.convert_to = DT_LEAST_RESISTED;
					} else {
						a.convert_to = fc::pack::index_of_name(k.dt_names, cto);
						if (a.convert_to < 0) {
							err = a.id + ": convert to " + cto + " is not a damage type";
							ok = false;
							return false;
						}
					}
				}
			}
			base_changed = true;
		} else if (ks == "tags") {
			a.tags.clear();
			a.has_talisman_tag = false;
			a.is_movement = false;
			std::vector<std::string> raw;
			if (r.read_strings(val, raw)) {
				for (const std::string &ts : raw) {
					int32_t tid = k.intern_tag(ts);
					if (tid != TAG_NONE) {
						a.tags.push_back(tid);
						if (tid == k.tag_talisman) {
							a.has_talisman_tag = true;
						}
						if (tid == k.tag_movement) {
							a.is_movement = true;
						}
					}
				}
			}
			base_changed = true;
		} else if (ks == "statuses") {
			a.statuses.clear();
			if (Adapter::is_array(val)) {
				Adapter::for_each_elem(val, [&](const Val &elem) -> bool {
					StatusSpec sp;
					if (!compile_raw_status<Adapter>(k, elem, sp, err, true)) {
						ok = false;
						return false;
					}
					a.statuses.push_back(sp);
					return true;
				});
			}
			base_changed = true;
		} else if (ks == "guards") {
			a.guards.clear();
			if (!compile_raw_conds<Adapter>(k, val, a.guards, err)) {
				ok = false;
				return false;
			}
		} else if (ks == "movement_counter") {
			a.movement_counter = Adapter::as_string(val);
			a.movement_counter_hash = a.movement_counter.empty() ? 0ULL : fnv1a_64(a.movement_counter);
		} else if (ks == "is_talisman") {
			a.is_talisman = Adapter::as_bool(val);
			base_changed = true;
		} else if (ks == "talisman_tier") {
			a.talisman_tier = static_cast<int>(Adapter::as_int(val));
			if (a.talisman_tier < -1 || (k.max_realm() >= 0 && a.talisman_tier > k.max_realm())) {
				err = a.id + ": talisman_tier out of range";
				ok = false;
				return false;
			}
			base_changed = true;
		} else if (ks == "talisman_stock") {
			a.talisman_stock = static_cast<int>(Adapter::as_int(val));
			base_changed = true;
		} else if (ks == "talisman_ward_s") {
			a.talisman_ward_s = Adapter::as_double(val);
			base_changed = true;
		} else if (ks == "talisman_ward_dur") {
			a.talisman_ward_dur = Adapter::as_double(val);
			base_changed = true;
		} else if (ks == "talisman_cleanse_share") {
			a.talisman_cleanse_share = Adapter::as_double(val);
			base_changed = true;
		} else if (ks == "talisman_cleanse_curses") {
			a.talisman_cleanse_curses = static_cast<int>(Adapter::as_int(val));
			base_changed = true;
		} else if (ks == "talisman_template") {
			a.talisman_template = Adapter::as_string(val);
			base_changed = true;
		} else if (ks == "talisman_free_slot") {
			a.talisman_free_slot = Adapter::as_bool(val);
			base_changed = true;
		} else if (ks == "talisman_cost_cd_mult") {
			a.talisman_cost_cd_mult = Adapter::as_double(val);
			base_changed = true;
		} else if (ks == "free_slot_kind") {
			a.free_slot_kind = Adapter::as_string(val);
			base_changed = true;
		} else if (ks == "is_common_rolled") {
			a.is_common_rolled = Adapter::as_bool(val);
			base_changed = true;
		} else if (ks == "has_user_guard") {
			a.has_user_guard = Adapter::as_bool(val);
			base_changed = true;
		} else if (ks == "adapted_copy") {
			// Compile-time root-gate bypass flag (handled in expand_arts_arr)
			return true;
		} else if (ks == "extra_elements") {
			a.extra_elements_mask = 0u;
			if (Adapter::is_array(val)) {
				Adapter::for_each_elem(val, [&](const Val &ev) -> bool {
					std::string es = Adapter::as_string(ev);
					if (es.empty()) {
						return true;
					}
					int eel = fc::pack::index_of_name(k.el_names, es);
					if (eel < 0 || eel >= 32) {
						err = a.id + ": extra_element " + es + " is not an engine element";
						ok = false;
						return false;
					}
					a.extra_elements_mask |= (1u << eel);
					return true;
				});
			}
			base_changed = true;
		}
		return ok;
	});
	if (!ok) {
		return false;
	}
	if (any_override && base_changed) {
		if (a.soul_pct != 0.0) {
			a.c = 0.0;
		} else {
			a.c = cur_c_art;
		}
		if (a.is_talisman) {
			a.cost = 0.0;
		} else {
			a.cost = cur_cost_share / lib.cost_scale;
		}
		if (a.is_common_rolled && a.element > 0 && static_cast<size_t>(a.element) < k.el_names.size()) {
			int32_t el_tid = k.intern_tag(k.el_names[static_cast<size_t>(a.element)]);
			if (el_tid != TAG_NONE && std::find(a.tags.begin(), a.tags.end(), el_tid) == a.tags.end()) {
				a.tags.push_back(el_tid);
			}
		}
		rebuild_art_ctx(a, k);
		// Propagate scalar changes (like m_mult from x) into step.art if steps existed on base library art.
		for (ArtStepDef &step : a.steps) {
			if (step.art) {
				auto updated = std::make_shared<ArtDef>(*step.art);
				updated->m_mult = a.m_mult;
				updated->cost = a.cost;
				updated->cd = a.cd;
				updated->element = a.element;
				updated->extra_elements_mask = a.extra_elements_mask;
				updated->is_common_rolled = a.is_common_rolled;
				updated->has_user_guard = a.has_user_guard;
				updated->group = a.group;
				updated->group_hash = a.group_hash;
				updated->id = a.id;
				updated->id_hash = a.id_hash;
				rebuild_art_ctx(*updated, k);
				step.art = std::move(updated);
			}
		}
	}
	return true;
}

// Applies Diagrams.panel_payload identically to Diagrams.apply_payload() / Diagrams.apply().
template <typename Adapter>
inline bool apply_diagram_payload(const Constants &k, const LibraryData &lib, Profile &p, double &pb_ready_cd,
		const typename Adapter::Val &pay, std::string &err) {
	using Val = typename Adapter::Val;
	if (!Adapter::is_dict(pay) || fc::pack::detail::dict_is_empty<Adapter>(pay)) {
		return true;
	}
	fc::pack::detail::Reader<Adapter> r;
	Val rec_v;
	if (!fc::pack::detail::try_get_non_nil<Adapter>(pay, "record", rec_v) || !Adapter::is_dict(rec_v)
			|| fc::pack::detail::dict_is_empty<Adapter>(rec_v)) {
		return true;
	}

	int level = static_cast<int>(r.num_or(pay, "level", 99.0));
	int slots = static_cast<int>(r.num_or(pay, "slots", 0.0));
	double eff = r.num_or(pay, "eff", 0.0);
	double s_val = r.num_or(pay, "s", 1.0);
	double share = r.num_or(pay, "share", 1.0);

	Val nodes_v;
	std::vector<Val> nodes;
	if (fc::pack::detail::try_get_field<Adapter>(rec_v, "nodes", nodes_v) && Adapter::is_array(nodes_v)) {
		Adapter::for_each_elem(nodes_v, [&](const Val &n) -> bool {
			nodes.push_back(n);
			return true;
		});
	}
	auto is_open = [&](const Val &entry) -> bool {
		return static_cast<int>(r.num_or(entry, "unlock", 1.0)) <= level;
	};
	int open_n = 0;
	for (const Val &n : nodes) {
		if (is_open(n)) {
			open_n++;
		}
	}
	double res_share = r.num_or(rec_v, "reserve_share", 0.0);
	double res_diag = res_share * (1.0 - fmin_(eff, 50.0) / 100.0);
	if (open_n > slots || p.reserved + res_diag > k.reserve_cap + 1e-9) {
		return true; // can_set returned false -> default line
	}

	std::vector<std::string> placement;
	Val pl_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(pay, "placement", pl_v)) {
		r.read_strings(pl_v, placement);
	}

	std::unordered_map<std::string, size_t> by_id;
	by_id.reserve(p.arts.size());
	for (size_t i = 0; i < p.arts.size(); i++) {
		by_id[p.arts[i].id] = i;
	}

	const size_t n_nodes = nodes.size();
	std::vector<ArtDef> node_arts(n_nodes);
	std::vector<uint8_t> has_node_art(n_nodes, 0);
	std::unordered_set<std::string> placed;
	const std::string pb_id = p.phu_bao.present ? p.phu_bao.id : std::string();
	const bool pb_armed = p.phu_bao.present && p.phu_bao.armed;
	int pb_node = -1;

	for (size_t ni = 0; ni < n_nodes; ni++) {
		std::string aid = (ni < placement.size()) ? placement[ni] : std::string();
		if (!is_open(nodes[ni])) {
			aid.clear();
		}
		if (!aid.empty() && !pb_id.empty() && (aid == pb_id || aid == "phu_bao")) {
			if (pb_armed && p.phu_bao.uses_per_fight > 0) {
				pb_node = static_cast<int>(ni);
			}
			continue;
		}
		if (!aid.empty() && placed.find(aid) == placed.end()) {
			auto it = by_id.find(aid);
			if (it != by_id.end()) {
				const ArtDef &cand = p.arts[it->second];
				if (cand.talisman_free_slot || !cand.free_slot_kind.empty()
						|| (cand.is_talisman && cand.talisman_stock == 0)) {
					continue;
				}
				placed.insert(aid);
				node_arts[ni] = cand;
				has_node_art[ni] = 1;
			}
		}
	}

	// Build adjacency from open "adj" links
	std::vector<std::vector<size_t>> adj(n_nodes);
	Val links_v;
	std::vector<Val> links;
	if (fc::pack::detail::try_get_field<Adapter>(rec_v, "links", links_v) && Adapter::is_array(links_v)) {
		Adapter::for_each_elem(links_v, [&](const Val &l) -> bool {
			links.push_back(l);
			return true;
		});
	}
	for (const Val &l : links) {
		if (r.str_or(l, "kind") == "adj" && is_open(l)) {
			int a_i = static_cast<int>(r.num_or(l, "a", 0.0)) - 1;
			int b_i = static_cast<int>(r.num_or(l, "b", 0.0)) - 1;
			if (a_i >= 0 && static_cast<size_t>(a_i) < n_nodes && b_i >= 0 && static_cast<size_t>(b_i) < n_nodes) {
				adj[static_cast<size_t>(a_i)].push_back(static_cast<size_t>(b_i));
				adj[static_cast<size_t>(b_i)].push_back(static_cast<size_t>(a_i));
			}
		}
	}

	auto has_tag_in = [](const std::vector<int32_t> &tags, int32_t tid) -> bool {
		return std::find(tags.begin(), tags.end(), tid) != tags.end();
	};
	auto node_has_tag = [&](size_t idx, int32_t tid) -> bool {
		if (static_cast<int>(idx) == pb_node) {
			return has_tag_in(p.phu_bao.tags, tid);
		}
		return has_node_art[idx] && has_tag_in(node_arts[idx].tags, tid);
	};
	auto matches_scope = [&](const Val &rule, const std::vector<int32_t> &tags) -> bool {
		Val sc_v;
		if (!fc::pack::detail::try_get_non_nil<Adapter>(rule, "scope", sc_v) || !Adapter::is_array(sc_v)) {
			return true;
		}
		bool all_ok = true;
		Adapter::for_each_elem(sc_v, [&](const Val &tv) -> bool {
			int32_t tid = k.intern_tag(Adapter::as_string(tv));
			if (!has_tag_in(tags, tid)) {
				all_ok = false;
				return false;
			}
			return true;
		});
		return all_ok;
	};
	auto scaled = [&](double v, const std::string &pol) -> double {
		return (pol == "-") ? (v * share) : (v * s_val * share);
	};

	for (size_t ni = 0; ni < n_nodes; ni++) {
		const Val &node = nodes[ni];
		Val rule_v;
		if (!fc::pack::detail::try_get_field<Adapter>(node, "rule", rule_v) || !Adapter::is_dict(rule_v)) {
			continue;
		}
		std::string pol = r.str_or(node, "polarity", "+");
		std::string rtype = r.str_or(rule_v, "type");

		if (static_cast<int>(ni) == pb_node) {
			auto apply_pb_mod = [&](const std::string &mkey, double v) {
				if (mkey == "art_cost_pct") {
					if (v > 0.0) {
						pb_ready_cd = pb_ready_cd * (1.0 + v / 100.0);
						p.phu_bao.ready_cd_ms = ms(pb_ready_cd);
					}
				} else if (mkey == "damage_pct") {
					if (v < 0.0) {
						p.phu_bao.neg_dmg_mult = fmax_(0.50, p.phu_bao.neg_dmg_mult * (1.0 + v / 100.0));
					}
				}
			};
			if (rtype == "mod") {
				if (matches_scope(rule_v, p.phu_bao.tags)) {
					apply_pb_mod(r.str_or(rule_v, "key"), scaled(r.num_or(rule_v, "value", 0.0), pol));
				}
			} else if (rtype == "adj_mod") {
				int32_t need_tid = k.intern_tag(r.str_or(rule_v, "tag"));
				bool hit = false;
				for (size_t o : adj[ni]) {
					if (node_has_tag(o, need_tid)) {
						hit = true;
						break;
					}
				}
				if (hit) {
					apply_pb_mod(r.str_or(rule_v, "key"), scaled(r.num_or(rule_v, "value", 0.0), pol));
				}
			} else if (rtype == "gate") {
				Val cond_v;
				if (fc::pack::detail::try_get_field<Adapter>(rule_v, "cond", cond_v)) {
					CondDef gc;
					if (!compile_raw_cond<Adapter>(k, cond_v, gc, err)) {
						return false;
					}
					p.phu_bao.gate_conds.push_back(std::move(gc));
					p.has_phu_bao_conds = true;
				}
			}
			continue;
		}

		if (!has_node_art[ni]) {
			continue;
		}
		ArtDef &art = node_arts[ni];
		auto apply_art_mod = [&](const std::string &mkey, double v) {
			if (mkey == "art_speed_pct") {
				art.node_speed_pct += v;
			} else if (mkey == "art_cost_pct") {
				if (art.is_talisman) {
					if (v > 0.0) {
						art.talisman_cost_cd_mult *= 1.0 + v / 100.0;
					}
				} else {
					art.node_cost_pct = fmax_(lib.node_cost_min_pct, art.node_cost_pct + v);
				}
			} else if (mkey == "damage_pct") {
				art.m_mult *= 1.0 + v / 100.0;
			}
		};

		if (rtype == "mod") {
			if (matches_scope(rule_v, art.tags)) {
				apply_art_mod(r.str_or(rule_v, "key"), scaled(r.num_or(rule_v, "value", 0.0), pol));
			}
		} else if (rtype == "adj_mod") {
			int32_t need_tid = k.intern_tag(r.str_or(rule_v, "tag"));
			bool hit = false;
			for (size_t o : adj[ni]) {
				if (node_has_tag(o, need_tid)) {
					hit = true;
					break;
				}
			}
			if (hit) {
				apply_art_mod(r.str_or(rule_v, "key"), scaled(r.num_or(rule_v, "value", 0.0), pol));
			}
		} else if (rtype == "gate") {
			Val cond_v;
			if (fc::pack::detail::try_get_field<Adapter>(rule_v, "cond", cond_v)) {
				CondDef gc;
				if (!compile_raw_cond<Adapter>(k, cond_v, gc, err)) {
					return false;
				}
				art.guards.push_back(std::move(gc));
				p.has_art_guards = true;
			}
		}
	}

	// Reorder arts: diagram node arts first, then remaining plain slots in original order
	std::vector<ArtDef> new_arts;
	new_arts.reserve(p.arts.size());
	std::vector<int> node_slot(n_nodes, -1);
	for (size_t ni = 0; ni < n_nodes; ni++) {
		if (has_node_art[ni]) {
			node_slot[ni] = static_cast<int>(new_arts.size());
			new_arts.push_back(std::move(node_arts[ni]));
		}
	}
	for (ArtDef &a : p.arts) {
		if (placed.find(a.id) == placed.end()) {
			new_arts.push_back(std::move(a));
		}
	}
	p.arts = std::move(new_arts);

	// Feeds from open "feed" links
	p.feeds.clear();
	for (const Val &l : links) {
		if (r.str_or(l, "kind") != "feed" || !is_open(l)) {
			continue;
		}
		int fi = static_cast<int>(r.num_or(l, "from", 0.0)) - 1;
		int ti = static_cast<int>(r.num_or(l, "to", 0.0)) - 1;
		if (fi < 0 || static_cast<size_t>(fi) >= n_nodes || ti < 0 || static_cast<size_t>(ti) >= n_nodes) {
			continue;
		}
		if (node_slot[static_cast<size_t>(fi)] < 0 || node_slot[static_cast<size_t>(ti)] < 0) {
			continue;
		}
		double secs = scaled(r.num_or(l, "seconds", 0.0), "+");
		p.feeds.push_back(FeedDef{ node_slot[static_cast<size_t>(fi)], node_slot[static_cast<size_t>(ti)], ms(secs) });
	}

	if (res_diag > 0.0) {
		p.reserved += res_diag;
	}
	bool diag_laid = r.has(pay, "laid") ? r.flag(pay, "laid") : (share >= 1.0 - 1e-6);
	p.formation_standing = diag_laid;
	return true;
}

} // namespace detail

// Compiles a compact Character build_file directly into an immutable, fully indexed fc::Profile.
template <typename Adapter>
inline bool compile_build_file(const Constants &k, const LibraryData &lib, const typename Adapter::Val &d, Profile &p,
		std::string &err) {
	using Val = typename Adapter::Val;
	p = Profile();
	if (!Adapter::is_dict(d)) {
		err = "build_file must be a Dictionary";
		return false;
	}

	fc::pack::detail::Reader<Adapter> r;
	std::string who = r.str_or(d, "name", "character");

	// 1. Validate top-level keys (strict parity with BuildFileCompiler._KEYS_SET + "diagram")
	{
		bool ok_k = true;
		Adapter::for_each_key(d, [&](const std::string &ks, const Val &) -> bool {
			if (!detail::is_allowed_build_key(ks)) {
				err = who + ": field " + ks + " is not compiled for a Character";
				ok_k = false;
				return false;
			}
			return true;
		});
		if (!ok_k) {
			return false;
		}
	}

	detail::CompileState st;
	st.realm = static_cast<int>(r.num_or(d, "realm", 0.0));
	int max_r = k.max_realm();
	if (max_r < 0 || st.realm < 0 || st.realm > max_r) {
		err = who + ": realm " + std::to_string(st.realm) + " is not 0-" + std::to_string(max_r);
		return false;
	}
	Val layers_v, arts_in_v;
	if (!fc::pack::detail::try_get_field<Adapter>(d, "layers", layers_v) || !Adapter::is_array(layers_v)) {
		err = who + ": \"layers\" is required";
		return false;
	}
	if (!fc::pack::detail::try_get_field<Adapter>(d, "arts", arts_in_v) || !Adapter::is_array(arts_in_v)) {
		err = who + ": \"arts\" is required";
		return false;
	}
	{
		size_t idx = 0;
		Adapter::for_each_elem(layers_v, [&](const Val &e) -> bool {
			if (idx < 5) {
				st.base_x[idx] = Adapter::as_double(e);
			}
			idx++;
			return true;
		});
		st.base_m = detail::offence_m(lib, st.base_x);
	}

	st.bonus_slots = static_cast<int>(r.num_or(d, "bonus_slots", 0.0));
	Val v_tmp;
	if (fc::pack::detail::try_get_non_nil<Adapter>(d, "n_body", v_tmp)) {
		st.has_n_body = true;
		st.n_body = Adapter::as_double(v_tmp);
	}
	if (fc::pack::detail::try_get_non_nil<Adapter>(d, "n_qi", v_tmp)) {
		st.has_n_qi = true;
		st.n_qi = Adapter::as_double(v_tmp);
	}
	if (fc::pack::detail::try_get_non_nil<Adapter>(d, "divine_sense", v_tmp)) {
		st.has_divine_sense = true;
		st.divine_sense = Adapter::as_double(v_tmp);
	}
	if (fc::pack::detail::try_get_non_nil<Adapter>(d, "stage_mult", v_tmp)) {
		st.has_stage_mult = true;
		st.stage_mult = Adapter::as_double(v_tmp);
	}
	st.reserved = r.num_or(d, "reserved", 0.0);
	st.no_ward = r.flag(d, "no_ward");
	st.diagram_always = r.flag(d, "diagram_always");

	// Read ward
	Val ward_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(d, "ward", ward_v)) {
		if (!Adapter::is_dict(ward_v)) {
			err = who + ".ward must be a Dictionary";
			return false;
		}
		bool ok_wk = true;
		Adapter::for_each_key(ward_v, [&](const std::string &wk, const Val &) -> bool {
			if (!detail::is_allowed_ward_key(wk)) {
				err = who + ".ward: unknown field " + wk;
				ok_wk = false;
				return false;
			}
			return true;
		});
		if (!ok_wk) {
			return false;
		}
		std::string model_s = r.str_or(ward_v, "model", "drain");
		if (model_s != "drain") {
			err = who + ".ward: model " + model_s + " is not compiled for a Character (a drain ward)";
			return false;
		}
		if (fc::pack::detail::try_get_non_nil<Adapter>(ward_v, "ws_base", v_tmp)) {
			st.ward_has_ws_base = true;
			st.ward_ws_base = Adapter::as_double(v_tmp);
		}
		if (fc::pack::detail::try_get_non_nil<Adapter>(ward_v, "we", v_tmp)) {
			st.ward_has_we = true;
			st.ward_we = Adapter::as_double(v_tmp);
		}
		if (fc::pack::detail::try_get_non_nil<Adapter>(ward_v, "payload", v_tmp)) {
			st.ward_has_payload = true;
			st.ward_payload = Adapter::as_double(v_tmp);
		}
		if (fc::pack::detail::try_get_non_nil<Adapter>(ward_v, "drain_base", v_tmp)) {
			st.ward_has_drain_base = true;
			st.ward_drain_base = Adapter::as_double(v_tmp);
		}
		if (fc::pack::detail::try_get_non_nil<Adapter>(ward_v, "block", v_tmp)) {
			st.ward_has_block = true;
			st.ward_block = Adapter::as_double(v_tmp);
		}
		st.ward_shield_prep_pts = r.num_or(ward_v, "shield_prep_pts", 0.0);
		if (fc::pack::detail::try_get_non_nil<Adapter>(ward_v, "layers", v_tmp) && Adapter::is_array(v_tmp)) {
			st.ward_has_layers = true;
			for (int j = 0; j < 4; j++) {
				st.ward_layers[j] = 0.0;
			}
			int j = 0;
			Adapter::for_each_elem(v_tmp, [&](const Val &e) -> bool {
				if (j < 4) {
					st.ward_layers[j] = Adapter::as_double(e);
				}
				j++;
				return true;
			});
		}
	}

	// Read body
	Val body_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(d, "body", body_v)) {
		if (!Adapter::is_dict(body_v)) {
			err = who + ".body must be a Dictionary";
			return false;
		}
		bool ok_bk = true;
		Adapter::for_each_key(body_v, [&](const std::string &bk, const Val &) -> bool {
			if (!detail::is_allowed_body_key(bk)) {
				err = who + ".body: unknown field " + bk;
				ok_bk = false;
				return false;
			}
			return true;
		});
		if (!ok_bk) {
			return false;
		}
		if (!fc::pack::detail::dict_is_empty<Adapter>(body_v)) {
			st.body_present = true;
			st.body_block = r.num_or(body_v, "block", 0.0);
			st.body_resistance = r.num_or(body_v, "resistance", 0.0);
			st.body_shield = r.num_or(body_v, "shield", 0.0);
			if (fc::pack::detail::try_get_non_nil<Adapter>(body_v, "layers", v_tmp) && Adapter::is_array(v_tmp)) {
				st.body_has_layers = true;
				for (int j = 0; j < 4; j++) {
					st.body_layers[j] = 0.0;
				}
				int j = 0;
				Adapter::for_each_elem(v_tmp, [&](const Val &e) -> bool {
					if (j < 4) {
						st.body_layers[j] = Adapter::as_double(e);
					}
					j++;
					return true;
				});
			}
		}
	}

	// Read purity (needed before arts expansion for _root_gate!)
	Val pur_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(d, "purity", pur_v) && Adapter::is_dict(pur_v)) {
		bool ok_p = true;
		Adapter::for_each_key(pur_v, [&](const std::string &el_s, const Val &pv) -> bool {
			int ei = el_s.empty() ? -1 : fc::pack::index_of_name(k.el_names, el_s);
			if (ei < 0) {
				err = who + ".purity: unknown field " + el_s;
				ok_p = false;
				return false;
			}
			double v = Adapter::as_double(pv);
			st.purity[ei] = v;
			if (v > 0.0) {
				st.purity_pos[ei] = true;
			}
			return true;
		});
		if (!ok_p) {
			return false;
		}
	}

	// Read pre-existing stack_eff / stack_dur / stack_alias from build_file
	auto parse_stack_dict = [&](const char *key, double dst[MAXEL + 1][3], bool &has_flag) {
		Val sv;
		if (!fc::pack::detail::try_get_non_nil<Adapter>(d, key, sv) || !Adapter::is_dict(sv)) {
			return;
		}
		Adapter::for_each_key(sv, [&](const std::string &sk, const Val &vv) -> bool {
			size_t bar = sk.find('|');
			if (bar == std::string::npos) {
				return true;
			}
			std::string_view el_sv(sk.data(), bar);
			std::string_view kd_sv(sk.data() + bar + 1, sk.size() - bar - 1);
			int ei = (el_sv == "*") ? MAXEL : fc::pack::index_of_name(k.el_names, el_sv);
			int ki = (kd_sv == "buff") ? 0 : ((kd_sv == "debuff") ? 1 : ((kd_sv == "*") ? 2 : -1));
			if (ei >= 0 && ki >= 0) {
				dst[ei][ki] += Adapter::as_double(vv);
				has_flag = true;
			}
			return true;
		});
	};
	parse_stack_dict("stack_eff", st.stack_eff, st.has_stack_eff);
	parse_stack_dict("stack_dur", st.stack_dur, st.has_stack_dur);

	Val sa_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(d, "stack_alias", sa_v) && Adapter::is_dict(sa_v)) {
		bool ok_sa = true;
		Adapter::for_each_key(sa_v, [&](const std::string &el_s, const Val &lst) -> bool {
			int ei = fc::pack::index_of_name(k.el_names, el_s);
			if (ei < 0) {
				err = who + ": stack_alias element " + el_s + " is not an element";
				ok_sa = false;
				return false;
			}
			Adapter::for_each_elem(lst, [&](const Val &e2v) -> bool {
				std::string e2s = Adapter::as_string(e2v);
				int ei2 = fc::pack::index_of_name(k.el_names, e2s);
				if (ei2 < 0) {
					err = who + ": stack_alias element " + e2s + " is not an element";
					ok_sa = false;
					return false;
				}
				st.stack_alias_mask[ei] |= (1u << ei2);
				return true;
			});
			return ok_sa;
		});
		if (!ok_sa) {
			return false;
		}
	}

	// Read pre-existing counters, states, effects, meters, wards from build_file
	Val ctrs_in_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(d, "counters", ctrs_in_v) && Adapter::is_array(ctrs_in_v)) {
		bool ok = true;
		Adapter::for_each_elem(ctrs_in_v, [&](const Val &cv) -> bool {
			CounterDef c;
			if (!detail::compile_raw_counter<Adapter>(cv, c, err)) {
				ok = false;
				return false;
			}
			st.add_counter_dedup(c);
			return true;
		});
		if (!ok) {
			return false;
		}
	}

	Val states_in_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(d, "states", states_in_v) && Adapter::is_array(states_in_v)) {
		bool ok = true;
		Adapter::for_each_elem(states_in_v, [&](const Val &sv) -> bool {
			StateDef sd;
			bool is_start = false;
			if (!detail::compile_raw_state<Adapter>(k, sv, sd, is_start, err)) {
				ok = false;
				return false;
			}
			st.add_state_dedup(sd, is_start);
			return true;
		});
		if (!ok) {
			return false;
		}
	}

	Val effs_in_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(d, "effects", effs_in_v) && Adapter::is_array(effs_in_v)) {
		bool ok = true;
		Adapter::for_each_elem(effs_in_v, [&](const Val &ev) -> bool {
			EffectDef ef;
			if (!detail::compile_raw_effect<Adapter>(k, lib, ev, ef, err)) {
				ok = false;
				return false;
			}
			if (ef.id.size() >= 4 && ef.id.compare(0, 4, "eff:") == 0) {
				st.src_eff_lower.push_back(detail::to_ascii_lower(ef.id));
			}
			st.effects.push_back(std::move(ef));
			return true;
		});
		if (!ok) {
			return false;
		}
	}

	Val meters_in_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(d, "meters", meters_in_v) && Adapter::is_dict(meters_in_v)) {
		bool ok = true;
		Adapter::for_each_key(meters_in_v, [&](const std::string &mid, const Val &md) -> bool {
			if (!Adapter::is_dict(md)) {
				err = "meter " + mid + " must be a Dictionary";
				ok = false;
				return false;
			}
			MeterDef m;
			m.id = mid;
			m.id_hash = fnv1a_64(mid);
			m.start = r.num_or(md, "start", 0.0);
			m.p = r.num_or(md, "p", 0.0);
			st.meter_idx[m.id_hash] = static_cast<int>(st.meters.size());
			st.meters.push_back(std::move(m));
			return true;
		});
		if (!ok) {
			return false;
		}
	}

	Val wards_in_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(d, "wards", wards_in_v) && Adapter::is_array(wards_in_v)) {
		bool ok = true;
		Adapter::for_each_elem(wards_in_v, [&](const Val &wv) -> bool {
			LibWard lw;
			if (!detail::parse_lib_ward<Adapter>(k, wv, false, false, lw, err)) {
				ok = false;
				return false;
			}
			if (lw.has_fields) {
				st.extra_wards.push_back(std::move(lw));
			}
			return true;
		});
		if (!ok) {
			return false;
		}
	}

	// 2. Expand arts (exact order of BuildFileCompiler._expand)
	auto expand_arts_arr = [&](const Val &arr_v, std::vector<ArtDef> &dst_arts, bool add_extras,
			const char *field_name) -> bool {
		bool ok = true;
		size_t art_ord = 0;
		Adapter::for_each_elem(arr_v, [&](const Val &av) -> bool {
			art_ord++;
			if (!Adapter::is_dict(av)) {
				err = who + "." + field_name + ": entry must be a Dictionary";
				ok = false;
				return false;
			}
			Val lib_id_v;
			if (fc::pack::detail::try_get_field<Adapter>(av, "lib", lib_id_v)) {
				std::string aid = Adapter::as_string(lib_id_v);
				auto it = lib.arts.find(aid);
				if (it == lib.arts.end()) {
					err = std::string(field_name) + ": library art '" + aid + "' not found in combat_library.json";
					ok = false;
					return false;
				}
				const LibArtEntry &la = it->second;
				// Check root gate against build purity
				bool gate_fail = false;
				for (int req_el : la.req_root_has) {
					if (req_el < 0 || req_el >= MAXEL || !st.purity_pos[req_el]) {
						gate_fail = true;
						break;
					}
				}
				if (!gate_fail) {
					for (int lack_el : la.req_root_lacks) {
						if (lack_el >= 0 && lack_el < MAXEL && st.purity_pos[lack_el]) {
							gate_fail = true;
							break;
						}
					}
				}
				bool adapted_copy = r.flag(av, "adapted_copy");
				if (gate_fail && !adapted_copy) {
					return true;
				}
				ArtDef art = la.art;
				if (!detail::apply_lib_art_overrides<Adapter>(
							k, lib, av, la, st.base_x, st.base_m, art, err, &st.has_x_art)) {
					ok = false;
					return false;
				}
				if (gate_fail && adapted_copy) {
					// 0.6 SYS-A14: adapted_copy lineage root bypass at -10% efficiency
					art.m_mult *= 0.90;
					art.heal *= 0.90;
					art.soul_pct *= 0.90;
					rebuild_art_ctx(art, k);
				}
				dst_arts.push_back(std::move(art));
				if (add_extras) {
					for (const EffectDef &e : la.effects) {
						st.effects.push_back(e);
					}
					for (const CounterDef &c : la.counters) {
						st.add_counter_dedup(c);
					}
					for (size_t si = 0; si < la.states.size(); si++) {
						st.add_state_dedup(la.states[si], si < la.state_is_start.size() && la.state_is_start[si] != 0);
					}
				}
			} else {
				ArtDef art;
				double rc = 0.0, rcs = 0.0;
				std::string def_id = "art" + std::to_string(art_ord);
				if (!detail::compile_raw_art<Adapter>(k, lib, av, def_id, false, std::string(), st.base_x, st.base_m,
							art, rc, rcs, err, &st.has_x_art)) {
					ok = false;
					return false;
				}
				dst_arts.push_back(std::move(art));
			}
			return true;
		});
		return ok;
	};
	if (!expand_arts_arr(arts_in_v, st.arts, true, "arts")) {
		return false;
	}
	Val alt_arts_in_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(d, "alt_arts", alt_arts_in_v) && Adapter::is_array(alt_arts_in_v)) {
		if (!expand_arts_arr(alt_arts_in_v, st.alt_arts, false, "alt_arts")) {
			return false;
		}
	}

	// Build-level R4 free_slots budgets
	Val fs_in_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(d, "free_slots", fs_in_v)) {
		if (!Adapter::is_dict(fs_in_v)) {
			err = who + ".free_slots must be a Dictionary";
			return false;
		}
		bool ok_fs = true;
		Adapter::for_each_key(fs_in_v, [&](const std::string &fk, const Val &fv) -> bool {
			if (!detail::is_allowed_free_slot_kind(fk)) {
				err = who + ".free_slots: unknown kind " + fk;
				ok_fs = false;
				return false;
			}
			int cnt = static_cast<int>(Adapter::as_int(fv));
			if (cnt > 0) {
				st.free_slots[fk] += cnt;
				st.free_slots_cd_rules[fk].push_back(detail::CompileState::FreeSlotCdRule{ cnt, 0.0 });
			}
			return true;
		});
		if (!ok_fs) {
			return false;
		}
	}

	// 3. Sheet modifiers ("tech:character")
	Val mods_in_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(d, "modifiers", mods_in_v)) {
		std::vector<StaticModLine> sheet_static;
		bool has_sheet_p = false;
		EffectDef sheet_p;
		if (!detail::parse_modifier_lines<Adapter>(k, lib, mods_in_v, "tech:character", sheet_static, has_sheet_p,
					sheet_p, err)) {
			return false;
		}
		st.apply_static_lines(lib, sheet_static);
		if (has_sheet_p) {
			st.effects.push_back(std::move(sheet_p));
		}
	}

	// Collect worn items list (validating existence right when iterating items, matching BuildFileCompiler)
	std::vector<std::string> worn_ids;
	std::vector<const LibItemEntry *> worn_ptrs;
	Val items_in_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(d, "items", items_in_v) && Adapter::is_array(items_in_v)) {
		Adapter::for_each_elem(items_in_v, [&](const Val &iv) -> bool {
			std::string iid = Adapter::as_string(iv);
			worn_ids.push_back(iid);
			auto it = lib.items.find(iid);
			worn_ptrs.push_back(it != lib.items.end() ? &it->second : nullptr);
			return true;
		});
	}

	static const std::unordered_map<std::string, double> kEmptyCounts;

	// Track C R37: if worn_ids is empty and build holds any body_as_L3 library effect,
	// suppress "Flesh Beats Treasure" order-independently.
	if (worn_ids.empty()) {
		auto check_has_body_as_l3 = [&](const char *arr_key) -> bool {
			Val av;
			if (!fc::pack::detail::try_get_non_nil<Adapter>(d, arr_key, av) || !Adapter::is_array(av)) {
				return false;
			}
			bool found = false;
			Adapter::for_each_elem(av, [&](const Val &efv) -> bool {
				std::string sh = detail::split_effect_short(Adapter::as_string(efv));
				auto it = lib.effects.find(sh);
				if (it != lib.effects.end() && !it->second.not_run && it->second.body_as_l3) {
					found = true;
					return false;
				}
				return true;
			});
			return found;
		};
		if (check_has_body_as_l3("tech_effects") || check_has_body_as_l3("tree_effects")) {
			st.lib_done.insert("Flesh Beats Treasure");
		}
	}

	// 4. tech_effects
	Val teffs_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(d, "tech_effects", teffs_v) && Adapter::is_array(teffs_v)) {
		bool ok = true;
		Adapter::for_each_elem(teffs_v, [&](const Val &efv) -> bool {
			std::string tshort = detail::split_effect_short(Adapter::as_string(efv));
			if (tshort.empty()) {
				return true;
			}
			if (st.has_own_effect_override(detail::to_ascii_lower(tshort))
					|| st.lib_done.find(tshort) != st.lib_done.end()) {
				return true;
			}
			st.lib_done.insert(tshort);
			if (!st.add_library_effect(lib, tshort, worn_ptrs, kEmptyCounts, true, err)) {
				ok = false;
				return false;
			}
			return true;
		});
		if (!ok) {
			return false;
		}
	}

	// 5. Named items
	for (size_t i = 0; i < worn_ids.size(); i++) {
		const LibItemEntry *it = worn_ptrs[i];
		if (it == nullptr) {
			err = "items: '" + worn_ids[i] + "' not found in combat_library.json";
			return false;
		}
		st.apply_static_lines(lib, it->static_lines);
		if (it->has_passive) {
			st.effects.push_back(it->passive);
		}
		for (const LibWard &lw : it->wards) {
			st.extra_wards.push_back(lw);
		}
		st.reserved += it->reserve_total;
		st.apply_static_lines(lib, it->reserve_static_lines);
		for (const EffectDef &rp : it->reserve_passives) {
			st.effects.push_back(rp);
		}
		for (size_t ei = 0; ei < it->effect_shorts.size(); ei++) {
			const std::string &sh = it->effect_shorts[ei];
			if (st.has_own_effect_override(it->effect_shorts_lower[ei])
					|| st.lib_done.find(sh) != st.lib_done.end()) {
				continue;
			}
			st.lib_done.insert(sh);
			if (!st.add_library_effect(lib, sh, worn_ptrs, kEmptyCounts, true, err)) {
				return false;
			}
		}
	}

	// 6. Item sets (exact BuildFileCompiler._add_sets order + Sprint 3 D5/C5 pieces:1, incomplete_sets & disable_full_set)
	auto effect_has_disable_full_set = [](const EffectDef &ef) -> bool {
		for (const ActionDef &act : ef.actions) {
			if (act.verb != V_MOD) {
				continue;
			}
			for (const ModKV &kv : act.mod_entries) {
				if (kv.key == MK_DISABLE_FULL_SET && kv.val > 0.0) {
					return true;
				}
			}
		}
		return false;
	};
	auto lib_effect_disables_full_set = [&](const std::string &sh) -> bool {
		auto it = lib.effects.find(sh);
		if (it == lib.effects.end() || it->second.not_run) {
			return false;
		}
		if (it->second.disable_full_set) {
			return true;
		}
		if (it->second.has_lines_passive && effect_has_disable_full_set(it->second.lines_passive)) {
			return true;
		}
		for (const LibEffectRecord &rec : it->second.records) {
			if (effect_has_disable_full_set(rec.def)) {
				return true;
			}
		}
		return false;
	};
	if (!st.disable_full_set) {
		for (const EffectDef &ef : st.effects) {
			if (effect_has_disable_full_set(ef)) {
				st.disable_full_set = true;
				break;
			}
		}
	}
	if (!st.disable_full_set) {
		Val tree_scan_v;
		if (fc::pack::detail::try_get_non_nil<Adapter>(d, "tree_effects", tree_scan_v) && Adapter::is_array(tree_scan_v)) {
			Adapter::for_each_elem(tree_scan_v, [&](const Val &efv) -> bool {
				std::string sh = detail::split_effect_short(Adapter::as_string(efv));
				if (lib_effect_disables_full_set(sh)) {
					st.disable_full_set = true;
					return false;
				}
				return true;
			});
		}
	}
	if (!worn_ids.empty() && !lib.sets.empty()) {
		std::unordered_set<std::string> worn_set(worn_ids.begin(), worn_ids.end());
		for (const LibSetEntry &se : lib.sets) {
			int n = 0;
			for (const std::string &pc : se.pieces) {
				if (worn_set.find(pc) != worn_set.end()) {
					n++;
				}
			}
			if (n <= 0) {
				continue;
			}
			const int total_pieces = static_cast<int>(se.pieces.size());
			if (n < total_pieces) {
				st.incomplete_sets++;
			}
			for (const LibSetBonus &sb : se.bonuses) {
				int mod_need = sb.has_pieces ? sb.pieces : lib.set_bonus_min_pieces;
				if ((!sb.static_lines.empty() || sb.has_passive) && n >= mod_need) {
					if (!(st.disable_full_set && mod_need >= total_pieces)) {
						st.apply_static_lines(lib, sb.static_lines);
						if (sb.has_passive) {
							st.effects.push_back(sb.passive);
						}
					}
				}
				int eff_need = sb.has_pieces ? sb.pieces : total_pieces;
				if ((sb.has_effect || sb.has_record) && n >= eff_need) {
					if (!(st.disable_full_set && eff_need >= total_pieces)) {
						if (sb.has_record) {
							st.effects.push_back(sb.inline_record);
						} else if (!st.add_library_effect(lib, sb.effect_short, worn_ptrs, kEmptyCounts, true, err)) {
							return false;
						}
					}
				}
			}
		}
	}

	// Sprint 3 (C4/C5/C10): Compute compile-time weapon, sword, active_art, and incomplete_sets counts unconditionally.
	for (const LibItemEntry *it : worn_ptrs) {
		if (it == nullptr) {
			continue;
		}
		if (it->role == "weapon") {
			st.weapon_count++;
		}
		for (const auto &tags : it->art_tags) {
			if (std::find(tags.begin(), tags.end(), std::string("sword")) != tags.end()) {
				st.sword_count++;
				break;
			}
		}
	}
	std::unordered_map<std::string, double> counts;
	{
		Val cnt_in_v;
		if (fc::pack::detail::try_get_non_nil<Adapter>(d, "counts", cnt_in_v) && Adapter::is_dict(cnt_in_v)) {
			Adapter::for_each_key(cnt_in_v, [&](const std::string &ck, const Val &cv) -> bool {
				counts[ck] = Adapter::as_double(cv);
				return true;
			});
		}
		if (counts.find("weapon_count") == counts.end()) {
			counts["weapon_count"] = static_cast<double>(st.weapon_count);
		}
		if (counts.find("sword_count") == counts.end()) {
			auto cs_it = counts.find("carried_sword");
			counts["sword_count"] = (cs_it != counts.end()) ? cs_it->second : static_cast<double>(st.sword_count);
		}
		if (counts.find("incomplete_sets") == counts.end()) {
			counts["incomplete_sets"] = static_cast<double>(std::min(3, st.incomplete_sets));
		}
		if (counts.find("active_art_count") == counts.end()) {
			int act_cnt = 0;
			for (const ArtDef &a : st.arts) {
				if (!a.is_common_rolled) {
					act_cnt++;
				}
			}
			counts["active_art_count"] = static_cast<double>(act_cnt);
		}
	}

	// 7. Đạo Đồ tree_effects
	Val tree_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(d, "tree_effects", tree_v) && Adapter::is_array(tree_v)
			&& !fc::pack::detail::array_is_empty<Adapter>(tree_v)) {
		bool on_sheet = r.flag(d, "tree_lines_on_sheet");
		if (counts.find("empty_art_slots") == counts.end()) {
			int ord_cnt = 0;
			for (const ArtDef &a : st.arts) {
				if (!a.talisman_free_slot && a.free_slot_kind.empty()) {
					ord_cnt++;
				}
			}
			int emp = st.max_art_slots(lib) - ord_cnt;
			counts["empty_art_slots"] = static_cast<double>(emp > 0 ? emp : 0);
		}
		if (counts.find("art_elements") == counts.end()) {
			uint32_t el_seen = 0u;
			int el_cnt = 0;
			for (const ArtDef &a : st.arts) {
				if (a.element >= 0 && a.element < 32) {
					uint32_t bit = 1u << a.element;
					if ((lib.base_element_mask & bit) != 0u && (el_seen & bit) == 0u) {
						el_seen |= bit;
						el_cnt++;
					}
				}
			}
			counts["art_elements"] = static_cast<double>(el_cnt);
		}
		bool ok = true;
		Adapter::for_each_elem(tree_v, [&](const Val &efv) -> bool {
			std::string sh = detail::split_effect_short(Adapter::as_string(efv));
			if (st.lib_done.find(sh) != st.lib_done.end()) {
				return true;
			}
			st.lib_done.insert(sh);
			if (!st.add_library_effect(lib, sh, worn_ptrs, counts, !on_sheet, err)) {
				ok = false;
				return false;
			}
			return true;
		});
		if (!ok) {
			return false;
		}
	}

	// 8. Apply _pool_more
	if (st.pool_more_body != 1.0) {
		st.n_body = (st.has_n_body ? st.n_body : lib.file_n_body) * st.pool_more_body;
		st.has_n_body = true;
	}
	if (st.pool_more_qi != 1.0) {
		st.n_qi = (st.has_n_qi ? st.n_qi : lib.file_n_qi) * st.pool_more_qi;
		st.has_n_qi = true;
	}

	// 8b. Apply compile-time art_tag_grant rules to arts (and alt_arts) before _only_tag filtering
	if (!st.art_tag_grants.empty()) {
		auto apply_grants = [&](std::vector<ArtDef> &arts_vec) {
			for (ArtDef &a : arts_vec) {
				bool changed = false;
				std::vector<int32_t> newly_added_tags;
				for (const ArtTagGrantRule &rule : st.art_tag_grants) {
					bool matched = (rule.if_tag_id != TAG_NONE
							&& std::find(a.tags.begin(), a.tags.end(), rule.if_tag_id) != a.tags.end())
							|| (rule.if_element >= 0 && a.element == rule.if_element);
					if (!matched) {
						continue;
					}
					for (int32_t tid : rule.add_tags) {
						if (tid == TAG_NONE) {
							continue;
						}
						if (std::find(a.tags.begin(), a.tags.end(), tid) != a.tags.end()) {
							continue;
						}
						if (static_cast<int>(a.tags.size()) >= MAX_CTX_TAGS) {
							break;
						}
						a.tags.push_back(tid);
						newly_added_tags.push_back(tid);
						if (tid == k.tag_talisman) {
							a.has_talisman_tag = true;
						}
						if (tid == k.tag_movement) {
							a.is_movement = true;
						}
						changed = true;
					}
					if (rule.also_element >= 0 && rule.also_element < 32) {
						uint32_t bit = (1u << rule.also_element);
						if ((a.extra_elements_mask & bit) == 0u) {
							a.extra_elements_mask |= bit;
							changed = true;
						}
					}
				}
				if (changed) {
					rebuild_art_ctx(a, k);
					for (ArtStepDef &step : a.steps) {
						if (step.art) {
							auto updated = std::make_shared<ArtDef>(*step.art);
							updated->extra_elements_mask |= a.extra_elements_mask;
							for (int32_t tid : newly_added_tags) {
								if (std::find(updated->tags.begin(), updated->tags.end(), tid) == updated->tags.end()
										&& static_cast<int>(updated->tags.size()) < MAX_CTX_TAGS) {
									updated->tags.push_back(tid);
									if (tid == k.tag_talisman) {
										updated->has_talisman_tag = true;
									}
									if (tid == k.tag_movement) {
										updated->is_movement = true;
									}
								}
							}
							rebuild_art_ctx(*updated, k);
							step.art = std::move(updated);
						}
					}
				}
			}
		};
		apply_grants(st.arts);
		apply_grants(st.alt_arts);
	}

	// 9. Apply _only_tag filter to arts
	for (int32_t req_tid : st.only_tags) {
		std::vector<ArtDef> kept;
		kept.reserve(st.arts.size());
		for (ArtDef &a : st.arts) {
			if (std::find(a.tags.begin(), a.tags.end(), req_tid) != a.tags.end()) {
				kept.push_back(std::move(a));
			}
		}
		st.arts = std::move(kept);
	}

	// 10. Validate ordinary art slot count & R4 non-talisman free_slots[kind]
	int max_art_slots = st.max_art_slots(lib);
	std::unordered_map<std::string, int> used_free_slots;
	std::unordered_map<std::string, std::vector<double>> used_free_slot_cds;
	int ord_arts = 0;
	for (const ArtDef &a : st.arts) {
		if (a.talisman_free_slot) {
			continue;
		}
		if (!a.free_slot_kind.empty()) {
			if (!detail::is_allowed_free_slot_kind(a.free_slot_kind)) {
				err = who + ": art " + a.id + " unknown free_slot_kind " + a.free_slot_kind;
				return false;
			}
			if (!detail::art_matches_free_slot_kind(k, a, a.free_slot_kind)) {
				err = who + ": art " + a.id + " does not match free_slot_kind " + a.free_slot_kind;
				return false;
			}
			int used = ++used_free_slots[a.free_slot_kind];
			auto bit = st.free_slots.find(a.free_slot_kind);
			int budget = (bit != st.free_slots.end()) ? bit->second : 0;
			if (used > budget) {
				err = who + ": " + std::to_string(used) + " free_slot_kind=" + a.free_slot_kind
						+ " arts exceed budget " + std::to_string(budget);
				return false;
			}
			used_free_slot_cds[a.free_slot_kind].push_back(a.cd);
			continue;
		}
		ord_arts++;
	}
	// FP-14: enforce free_slots_min_cd (e.g. Hundred Weapons Answer: artifact_active cooldown >= 10 s)
	for (auto &kv : used_free_slot_cds) {
		const std::string &fsk_cd = kv.first;
		std::vector<double> &cds_arr = kv.second;
		auto rit = st.free_slots_cd_rules.find(fsk_cd);
		if (rit == st.free_slots_cd_rules.end()) {
			continue;
		}
		std::vector<double> thresholds;
		bool has_min_cd = false;
		for (const auto &rr : rit->second) {
			if (rr.min_cd > 0.0) {
				has_min_cd = true;
			}
			for (int ri = 0; ri < rr.count; ri++) {
				thresholds.push_back(rr.min_cd);
			}
		}
		if (!has_min_cd || thresholds.size() < cds_arr.size()) {
			continue;
		}
		std::sort(cds_arr.begin(), cds_arr.end());
		std::sort(thresholds.begin(), thresholds.end());
		for (size_t ci = 0; ci < cds_arr.size(); ci++) {
			double art_cd = cds_arr[ci];
			double req_cd = thresholds[ci];
			if (art_cd + 1e-6 < req_cd) {
				char num_buf[64];
				std::snprintf(num_buf, sizeof(num_buf), "%.2f below free_slots_min_cd %.2f", art_cd, req_cd);
				err = who + ": free_slot_kind=" + fsk_cd + " art cooldown " + num_buf;
				return false;
			}
		}
	}
	if (ord_arts > max_art_slots) {
		err = who + ": " + std::to_string(ord_arts) + " arts in " + std::to_string(max_art_slots)
				+ " slots (slots_by_realm + bonus_slots)";
		return false;
	}
	if (!st.alt_arts.empty()) {
		int alt_ord = 0;
		for (const ArtDef &a : st.alt_arts) {
			if (!a.talisman_free_slot && a.free_slot_kind.empty()) {
				alt_ord++;
			}
		}
		if (alt_ord > max_art_slots) {
			err = who + ": " + std::to_string(alt_ord) + " alt_arts in " + std::to_string(max_art_slots)
					+ " slots (slots_by_realm + bonus_slots)";
			return false;
		}
	}

	// 10b. Track C R8: pre-fight preparation choices (situation-gated)
	Val prep_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(d, "prep_choices", prep_v) && Adapter::is_dict(prep_v)
			&& !fc::pack::detail::dict_is_empty<Adapter>(prep_v)) {
		std::string situation = r.str_or(prep_v, "_situation", "foreseen");
		auto set_prep_life = [&](const std::string &lk, double val) {
			int32_t h = life_key_hash(lk);
			for (auto &kv : st.life_extra) {
				if (kv.first == h) {
					kv.second = val;
					return;
				}
			}
			st.life_extra.emplace_back(h, val);
		};
		auto add_prep_passive = [&](const std::string &eid, std::vector<ModKV> mods) {
			EffectDef ef;
			ef.id = eid;
			ef.id_hash = fnv1a_64(eid);
			ef.on = EV_ALWAYS;
			ActionDef act;
			act.verb = V_MOD;
			act.mod_entries = std::move(mods);
			ef.actions.push_back(std::move(act));
			st.effects.push_back(std::move(ef));
		};
		auto find_prep_spec = [&](const std::string &src_id) -> const PrepChoiceSpec * {
			auto kit = k.prep_choices.find(src_id);
			if (kit != k.prep_choices.end()) {
				return &kit->second;
			}
			auto lit = lib.prep_choices.find(src_id);
			return (lit != lib.prep_choices.end()) ? &lit->second : nullptr;
		};
		auto scale_mods = [](const std::vector<ModKV> &base, double factor) -> std::vector<ModKV> {
			std::vector<ModKV> out;
			out.reserve(base.size());
			for (const ModKV &kv : base) {
				out.push_back(ModKV{ kv.key, kv.val * factor });
			}
			return out;
		};
		auto effective_max_picks = [&](const PrepChoiceSpec *spec, int fallback) -> int {
			if (spec == nullptr) {
				return fallback;
			}
			if (!spec->easy_trial_effect.empty() && spec->easy_trial_max_picks > 0
					&& st.lib_done.find(spec->easy_trial_effect) != st.lib_done.end()) {
				return spec->easy_trial_max_picks;
			}
			return spec->max_bonus_picks > 0 ? spec->max_bonus_picks : fallback;
		};
		Adapter::for_each_key(prep_v, [&](const std::string &src_id, const Val &val) -> bool {
			if (src_id == "_situation" || Adapter::is_nil(val)) {
				return true;
			}
			const PrepChoiceSpec *spec = find_prep_spec(src_id);
			if (spec != nullptr && !spec->allowed_situations.empty()) {
				if (spec->allowed_situations.find(situation) == spec->allowed_situations.end()) {
					return true; // gated out by fight situation
				}
			}
			if (fc::pack::detail::adapter_is_string<Adapter>(val)) {
				std::string sv = Adapter::as_string(val);
				if (sv.empty()) {
					return true;
				}
				set_prep_life("prep." + src_id, 1.0);
				set_prep_life("prep." + src_id + "." + sv, 1.0);
				set_prep_life("prep." + src_id + ".first." + sv, 1.0);
				if (spec != nullptr) {
					auto olit = spec->option_life_vals.find(sv);
					if (olit != spec->option_life_vals.end()) {
						set_prep_life("prep." + src_id + "." + spec->life_val_key, olit->second);
					}
					auto omit = spec->option_mods.find(sv);
					if (omit != spec->option_mods.end() && !omit->second.empty()) {
						add_prep_passive("prep:" + src_id + ":" + sv, omit->second);
					}
				}
			} else if (Adapter::is_array(val)) {
				std::vector<std::string> unique_opts;
				std::unordered_set<std::string> seen_opts;
				Adapter::for_each_elem(val, [&](const Val &elem) -> bool {
					if (fc::pack::detail::adapter_is_string<Adapter>(elem)) {
						std::string es = Adapter::as_string(elem);
						if (!es.empty() && seen_opts.insert(es).second) {
							set_prep_life("prep." + src_id + "." + es, 1.0);
							unique_opts.push_back(std::move(es));
						}
					}
					return true;
				});
				int cnt = static_cast<int>(unique_opts.size());
				set_prep_life("prep." + src_id + ".count", static_cast<double>(cnt));
				if (!unique_opts.empty()) {
					set_prep_life("prep." + src_id + ".first." + unique_opts[0], 1.0);
				}
				if (unique_opts.size() >= 2) {
					set_prep_life("prep." + src_id + ".second." + unique_opts[1], 1.0);
				}
				if (spec != nullptr) {
					if (spec->sets_life_value == "flag_nonzero" && cnt > 0) {
						set_prep_life("prep." + src_id, 1.0);
					} else if (spec->sets_life_value == "clamped_count") {
						int max_t = effective_max_picks(spec, cnt);
						int clamped = cnt < 0 ? 0 : (cnt > max_t ? max_t : cnt);
						set_prep_life("prep." + src_id, static_cast<double>(clamped));
					}
					for (const std::string &es : unique_opts) {
						auto omit = spec->option_mods.find(es);
						if (omit != spec->option_mods.end() && !omit->second.empty()) {
							add_prep_passive("prep:" + src_id + ":" + es, omit->second);
						}
					}
					if (!spec->per_pick_mods.empty() && cnt > 0) {
						int max_t = effective_max_picks(spec, cnt);
						int capped = cnt < 0 ? 0 : (cnt > max_t ? max_t : cnt);
						if (capped > 0) {
							add_prep_passive("prep:" + src_id, scale_mods(spec->per_pick_mods, static_cast<double>(capped)));
						}
					}
				}
			} else if (fc::pack::detail::adapter_is_bool<Adapter>(val)) {
				set_prep_life("prep." + src_id, Adapter::as_bool(val) ? 1.0 : 0.0);
			} else if (fc::pack::detail::adapter_is_number<Adapter>(val)) {
				double nv = Adapter::as_double(val);
				if (spec != nullptr) {
					if (!spec->per_pick_mods.empty() || spec->sets_life_value == "clamped_count") {
						int iv = static_cast<int>(nv);
						if (iv < 0) {
							iv = 0;
						}
						int max_t = effective_max_picks(spec, iv);
						if (iv > max_t) {
							iv = max_t;
						}
						nv = static_cast<double>(iv);
						if (iv > 0 && !spec->per_pick_mods.empty()) {
							add_prep_passive("prep:" + src_id, scale_mods(spec->per_pick_mods, nv));
						}
					} else if (spec->clamp_int_range) {
						int iv = static_cast<int>(nv);
						if (spec->has_min && iv < spec->min_val) {
							iv = spec->min_val;
						}
						if (spec->has_max && iv > spec->max_val) {
							iv = spec->max_val;
						}
						nv = static_cast<double>(iv);
					}
				}
				set_prep_life("prep." + src_id, nv);
			}
			return true;
		});
	}

	// 10c. Track C R37: unscoped_to_scope + chosen_tag (Si Dao Single Obsession)
	std::string chosen_tag = r.str_or(d, "chosen_tag");
	if (st.unscoped_to_scope > 0.0 && !chosen_tag.empty()) {
		int32_t chosen_tid = k.intern_tag(chosen_tag);
		if (chosen_tid != TAG_NONE) {
			for (EffectDef &ef : st.effects) {
				if (ef.on != EV_ALWAYS || !ef.conds.empty()) {
					continue;
				}
				std::vector<ActionDef> extra_acts;
				for (ActionDef &act : ef.actions) {
					if (act.verb != V_MOD || act.mod_dur != 0.0 || !act.mod_filt.is_empty()) {
						continue;
					}
					std::vector<ModKV> kept;
					std::vector<ModKV> moved;
					for (const ModKV &kv : act.mod_entries) {
						if (kv.key == MK_L1 || kv.key == MK_L2) {
							moved.push_back(ModKV{ kv.key, kv.val * st.unscoped_to_scope });
						} else {
							kept.push_back(kv);
						}
					}
					if (!moved.empty()) {
						act.mod_entries = std::move(kept);
						ActionDef sc_act;
						sc_act.verb = V_MOD;
						sc_act.mod_filt.has_any = true;
						sc_act.mod_filt.has_tags = true;
						sc_act.mod_filt.tags.push_back(chosen_tid);
						sc_act.mod_entries = std::move(moved);
						extra_acts.push_back(std::move(sc_act));
					}
				}
				for (ActionDef &ea : extra_acts) {
					ef.actions.push_back(std::move(ea));
				}
			}
		}
	}

	// 10d. Track C R37: body_as_L3 (The Dao Body Is the Treasure — empty gear floors L3)
	double body_l3_floor = 0.0;
	if (st.body_as_l3 && worn_ids.empty()) {
		const std::vector<double> &bl3_pts = !k.body_as_l3_pts.empty() ? k.body_as_l3_pts : lib.body_as_l3_pts;
		body_l3_floor = detail::at_realm_d(bl3_pts, st.realm);
		if (st.base_x[2] < body_l3_floor) {
			st.base_x[2] = body_l3_floor;
			st.base_m = detail::offence_m(lib, st.base_x);
		}
	}

	// 10e. Raw build-file art_guards & plain_order parity (FighterCompiler.apply_art_guards_and_plain_order_to_build)
	{
		auto trim_ws = [](const std::string &s) -> std::string {
			size_t b = 0;
			while (b < s.size() && (s[b] == ' ' || s[b] == '\t' || s[b] == '\r' || s[b] == '\n')) {
				b++;
			}
			size_t e = s.size();
			while (e > b && (s[e - 1] == ' ' || s[e - 1] == '\t' || s[e - 1] == '\r' || s[e - 1] == '\n')) {
				e--;
			}
			return s.substr(b, e - b);
		};
		auto is_regular_plain_art = [](const ArtDef &a) -> bool {
			return !a.is_talisman && !a.talisman_free_slot && a.free_slot_kind.empty();
		};
		Val ag_v;
		if (fc::pack::detail::try_get_non_nil<Adapter>(d, "art_guards", ag_v)) {
			if (!Adapter::is_dict(ag_v)) {
				err = who + ".art_guards must be a Dictionary";
				return false;
			}
			Adapter::for_each_key(ag_v, [&](const std::string &raw_aid, const Val &spec_v) -> bool {
				std::string aid = trim_ws(raw_aid);
				if (aid.empty() || !Adapter::is_array(spec_v)) {
					return true;
				}
				std::vector<CondDef> compiled_spec;
				bool spec_ok = true;
				size_t spec_count = 0;
				Adapter::for_each_elem(spec_v, [&](const Val &cv) -> bool {
					spec_count++;
					if (spec_count > 2 || !Adapter::is_dict(cv)) {
						spec_ok = false;
						return false;
					}
					Val rk_v, op_v, val_v;
					if (!fc::pack::detail::try_get_non_nil<Adapter>(cv, "read", rk_v)
							|| !fc::pack::detail::try_get_non_nil<Adapter>(cv, "op", op_v)
							|| !fc::pack::detail::try_get_non_nil<Adapter>(cv, "value", val_v)) {
						spec_ok = false;
						return false;
					}
					if (!fc::pack::detail::adapter_is_number<Adapter>(val_v)
							|| fc::pack::detail::adapter_is_bool<Adapter>(val_v)) {
						spec_ok = false;
						return false;
					}
					std::string rk_raw = trim_ws(Adapter::as_string(rk_v));
					std::string op_s = trim_ws(Adapter::as_string(op_v));
					if (rk_raw.empty() || op_s.empty()) {
						spec_ok = false;
						return false;
					}
					std::string rk_norm = (rk_raw == "fight.time") ? std::string("time") : rk_raw;
					CondDef cd;
					std::string tmp_err;
					if (!detail::compile_raw_read(k, rk_norm, cd.read, tmp_err)
							|| !detail::is_allowed_raw_op(op_s, cd.op)) {
						spec_ok = false;
						return false;
					}
					if (cd.read.side == 0
							&& (cd.read.key == RK_COUNTER || cd.read.key == RK_COUNTER_HOURS
									|| cd.read.key == RK_COUNTER_THIS_HOUR)
							&& st.counter_idx.find(cd.read.str_hash) == st.counter_idx.end()) {
						spec_ok = false;
						return false;
					}
					cd.value = Adapter::as_double(val_v);
					compiled_spec.push_back(std::move(cd));
					return true;
				});
				if (!spec_ok || compiled_spec.empty()) {
					return true;
				}
				for (ArtDef &a : st.arts) {
					if (!is_regular_plain_art(a) || a.id != aid) {
						continue;
					}
					for (const CondDef &cd : compiled_spec) {
						a.guards.push_back(cd);
					}
					a.has_user_guard = true;
				}
				return true;
			});
		}
		Val po_v;
		if (fc::pack::detail::try_get_non_nil<Adapter>(d, "plain_order", po_v)) {
			if (!Adapter::is_array(po_v)) {
				err = who + ".plain_order must be an Array";
				return false;
			}
			std::unordered_map<std::string, int> order_rank;
			int next_rank = 0;
			Adapter::for_each_elem(po_v, [&](const Val &ov) -> bool {
				if (Adapter::is_nil(ov)) {
					return true;
				}
				std::string oid = trim_ws(Adapter::as_string(ov));
				if (!oid.empty() && order_rank.find(oid) == order_rank.end()) {
					order_rank.emplace(std::move(oid), next_rank++);
				}
				return true;
			});
			if (!order_rank.empty()) {
				static constexpr int kUnlistedRank = 1000000000;
				struct PlainItem {
					int rank;
					size_t orig_idx;
					ArtDef art;
				};
				std::vector<size_t> reg_slots;
				std::vector<PlainItem> reg_items;
				bool matched_any = false;
				for (size_t i = 0; i < st.arts.size(); i++) {
					if (!is_regular_plain_art(st.arts[i])) {
						continue;
					}
					auto it = order_rank.find(st.arts[i].id);
					int rk = (it != order_rank.end()) ? it->second : kUnlistedRank;
					if (rk < kUnlistedRank) {
						matched_any = true;
					}
					reg_slots.push_back(i);
					reg_items.push_back(PlainItem{ rk, i, st.arts[i] });
				}
				if (matched_any && reg_items.size() > 1) {
					std::sort(reg_items.begin(), reg_items.end(), [](const PlainItem &lhs, const PlainItem &rhs) {
						if (lhs.rank != rhs.rank) {
							return lhs.rank < rhs.rank;
						}
						return lhs.orig_idx < rhs.orig_idx;
					});
					for (size_t idx_r = 0; idx_r < reg_slots.size(); idx_r++) {
						st.arts[reg_slots[idx_r]] = std::move(reg_items[idx_r].art);
					}
				}
			}
		}
	}

	// 11. Build final Profile (exact BuildFileCompiler._to_build + FighterProfileLoader.from_sim_build)
	p = lib.build_defaults;
	p.max_art_slots = max_art_slots;
	p.realm = st.realm;
	p.m = st.base_m;
	p.crit = fmin_(lib.file_crit[0], lib.crit_chance_cap);
	p.crit_mult = fmin_(lib.file_crit[1], lib.crit_mult_cap);
	if (st.has_n_body) {
		p.n_body = st.n_body;
	}
	if (st.has_n_qi) {
		p.n_qi = st.n_qi;
	}

	double ws_base = st.ward_has_ws_base ? st.ward_ws_base : detail::at_realm_d(lib.typical_ws, st.realm);
	double we_main = st.ward_has_we ? st.ward_we : ws_base;
	double w_layers[4];
	for (int j = 0; j < 4; j++) {
		w_layers[j] = st.ward_has_layers ? st.ward_layers[j] : lib.file_ward_layers[j];
	}
	if (body_l3_floor > 0.0 && w_layers[1] < body_l3_floor) {
		w_layers[1] = body_l3_floor;
	}
	double m_w = detail::defence_layers(lib, w_layers);
	double ws_mult = fmax_(lib.file_ws_floor, 1.0 + ws_base / 100.0) * m_w / lib.w_ref;
	double ws_shield_mult = ws_mult;
	if (st.ward_shield_prep_pts > 0.0) {
		double wl_sh[4] = { w_layers[0], w_layers[1], w_layers[2] + st.ward_shield_prep_pts, w_layers[3] };
		ws_shield_mult = fmax_(lib.file_ws_floor, 1.0 + ws_base / 100.0) * detail::defence_layers(lib, wl_sh) / lib.w_ref;
	}
	double drain_base = st.ward_has_drain_base ? st.ward_drain_base : lib.file_drain_base;
	double ward_payload = st.ward_has_payload ? st.ward_payload : lib.common_ward;
	double eff_w = fmax_(lib.file_ws_floor, 1.0 + we_main / 100.0);
	p.ward_pts = ward_payload * ws_mult;
	p.drain = drain_base / lib.drain_44 / (ws_mult * eff_w);
	p.block = st.ward_has_block ? st.ward_block : detail::at_realm_d(lib.typical_block, st.realm);

	// Extra wards
	double xres = 0.0;
	bool has_reserved_extra_ward = false;
	std::vector<NatalPatchExtraWard> np_extra_wards;
	double ds = st.has_divine_sense ? st.divine_sense : 1.0;
	int ds_bonus = static_cast<int>(std::floor(ds / lib.ward_slot_sense_step));
	if (ds_bonus > 2) {
		ds_bonus = 2;
	}
	int free_ward = detail::at_realm_i(lib.ward_slots_by_realm, st.realm) + ds_bonus - 1; // main == 1 for drain ward
	int free_art = max_art_slots - ord_arts;
	if (free_art < 0) {
		free_art = 0;
	}
	for (const LibWard &lw : st.extra_wards) {
		if (!lw.has_fields) {
			continue;
		}
		if (lw.own_slot) {
			// armour's own slot
		} else if (free_ward > 0) {
			free_ward--;
		} else if (free_art > 0) {
			free_art--;
		} else {
			continue;
		}
		WardDef w;
		w.model = lw.model;
		w.payload_all = lw.payload_all * ws_mult;
		for (int dt = 0; dt < k.ndt; dt++) {
			w.payload[dt] = lw.payload[dt] * ws_mult;
		}
		w.block = (lw.block != 0.0) ? (lw.block * ws_mult) : 0.0;
		w.shield = (lw.shield != 0.0) ? (lw.shield * ws_shield_mult) : 0.0;
		w.cost = lw.has_cost ? (lw.cost / eff_w) : 0.0;
		w.drain = (lw.model == WM_DRAIN) ? (lw.drain_base / lib.drain_44 / (ws_mult * eff_w)) : 0.0;
		if (lw.model == WM_RESERVED) {
			xres += lw.reserve / eff_w;
			has_reserved_extra_ward = true;
		}
		w.cooldown = lw.cooldown;
		w.up = lw.up;
		w.evade = lw.evade;
		p.wards.push_back(w);
		NatalPatchExtraWard npw;
		npw.model = lw.model;
		npw.payload_all = lw.payload_all;
		for (int dt = 0; dt < k.ndt; dt++) {
			npw.payload[dt] = lw.payload[dt];
		}
		npw.block = lw.block;
		npw.shield = lw.shield;
		npw.has_cost = lw.has_cost;
		npw.cost = lw.cost;
		npw.drain_base = lw.drain_base;
		np_extra_wards.push_back(npw);
	}

	double final_b_layers[4] = { 0.0, 0.0, 0.0, 0.0 };
	if (st.body_present) {
		for (int j = 0; j < 4; j++) {
			final_b_layers[j] = st.body_has_layers ? st.body_layers[j] : lib.file_body_layers[j];
		}
		if (body_l3_floor > 0.0 && final_b_layers[1] < body_l3_floor) {
			final_b_layers[1] = body_l3_floor;
		}
		p.bs_mult = detail::defence_layers(lib, final_b_layers);
		p.body_block = st.body_block;
		p.body_pts = st.body_resistance;
		p.body_shield = st.body_shield;
	}

	// Populate exact Natal-Delta fast-patch metadata (guarded against all fallback conditions).
	p.natal_patch = NatalPatchState();
	p.natal_patch.can_patch = !st.no_ward && !st.body_as_l3 && !st.has_x_art && !has_reserved_extra_ward;
	p.natal_patch.has_body_layers = st.body_present && st.body_has_layers;
	for (int j = 0; j < 4; j++) {
		p.natal_patch.ward_layers[j] = w_layers[j];
		p.natal_patch.body_layers[j] = final_b_layers[j];
	}
	p.natal_patch.ward_shield_prep_pts = st.ward_shield_prep_pts;
	p.natal_patch.ward_payload = ward_payload;
	p.natal_patch.ward_drain_base = drain_base;
	p.natal_patch.sm_defense_vals = std::move(st.sm_defense_vals);
	p.natal_patch.sm_ward_eff_vals = std::move(st.sm_ward_eff_vals);
	if (p.natal_patch.can_patch) {
		p.natal_patch.extra_wards = std::move(np_extra_wards);
	}

	p.cleanse_pulse = 0;
	p.cleanse_cost = 0.0;
	p.cleanse_share = 0.0;
	if (st.has_divine_sense) {
		p.divine_sense = st.divine_sense;
	}
	if (st.has_stage_mult) {
		p.stage_mult = st.stage_mult;
	}

	if (st.no_ward) {
		p.ward_pts = 0.0;
		p.drain = 0.0;
		p.wards.clear();
		p.reserved = fmin_(lib.file_reserved_cap, fmax_(0.0, st.reserved));
	} else {
		p.reserved = fmin_(lib.file_reserved_cap, fmax_(0.0, st.reserved + xres));
	}

	p.has_layers = true;
	for (int i = 0; i < 5; i++) {
		p.layers[i] = st.base_x[i];
	}

	// Stack power and duration % (exact match to StackMath.stack_power & StackMath.stack_pct)
	auto stack_pct = [](const double tbl[MAXEL + 1][3], int el, int kind) -> double {
		return tbl[el][kind] + tbl[el][2] + tbl[MAXEL][kind] + tbl[MAXEL][2];
	};
	for (int ki = 0; ki < 2; ki++) {
		for (int e = 0; e < k.nel; e++) {
			double pur = st.purity[e];
			if (e == k.el_water && k.el_ice >= 0) {
				pur += lib.water_ice_share * st.purity[k.el_ice];
			} else if (e == k.el_ice && k.el_water >= 0) {
				pur += lib.water_ice_share * st.purity[k.el_water];
			}
			double extra = st.has_stack_eff ? stack_pct(st.stack_eff, e, ki) : 0.0;
			p.stack_power[ki][e] = (1.0 + lib.purity_stack_power * pur) * (1.0 + extra / 100.0);
		}
	}
	p.stack_dur_has = st.has_stack_dur;
	if (p.stack_dur_has) {
		for (int ki = 0; ki < 2; ki++) {
			for (int e = 0; e < k.nel; e++) {
				p.stack_dur_pct[ki][e] = stack_pct(st.stack_dur, e, ki);
			}
		}
	}

	// Stack aliases (sorted by element name to match GDScript _union)
	for (int e = 0; e < k.nel; e++) {
		if (st.stack_alias_mask[e] != 0u) {
			std::vector<int> targets;
			for (int e2 = 0; e2 < k.nel; e2++) {
				if ((st.stack_alias_mask[e] & (1u << e2)) != 0u) {
					targets.push_back(e2);
				}
			}
			std::sort(targets.begin(), targets.end(), [&](int a_i, int b_i) {
				return k.el_names[static_cast<size_t>(a_i)] < k.el_names[static_cast<size_t>(b_i)];
			});
			p.alias[e] = std::move(targets);
			p.has_alias = true;
		}
	}

	// Companions + max_companions check + 0.1 multi-beast power_share diminishing returns
	Val comps_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(d, "companions", comps_v) && Adapter::is_array(comps_v)) {
		bool ok = true;
		std::vector<size_t> beast_indices;
		bool any_dr_applied = false;
		Adapter::for_each_elem(comps_v, [&](const Val &cd) -> bool {
			if (!Adapter::is_dict(cd)) {
				err = who + ".companions: entry must be a Dictionary";
				ok = false;
				return false;
			}
			Adapter::for_each_key(cd, [&](const std::string &ck, const Val &) -> bool {
				if (!detail::is_allowed_companion_key(ck)) {
					err = who + ".companions: unknown companion field " + ck;
					ok = false;
					return false;
				}
				return true;
			});
			if (!ok) {
				return false;
			}
			CompanionDef c;
			c.c = r.num_or(cd, "c", 0.0);
			std::string dt_s = r.str_or(cd, "dtype", "phys");
			c.dtype = fc::pack::index_of_name(k.dt_names, dt_s);
			if (c.dtype < 0) {
				err = who + ".companions: unknown dtype " + dt_s;
				ok = false;
				return false;
			}
			c.cd = r.num_or(cd, "cd", k.basic_cooldown);
			c.comp_id = r.str_or(cd, "comp_id");
			if (r.flag(cd, "share_dr_applied")) {
				any_dr_applied = true;
			}
			bool is_beast_comp = (r.str_or(cd, "comp_kind") == "beast");
			Val tgv;
			if (fc::pack::detail::try_get_non_nil<Adapter>(cd, "tags", tgv)) {
				std::vector<std::string> raw_tags;
				if (r.read_strings(tgv, raw_tags)) {
					for (const std::string &ts : raw_tags) {
						if (ts == "beast") {
							is_beast_comp = true;
						}
						int32_t tid = k.intern_tag(ts);
						if (tid != TAG_NONE) {
							c.tags.push_back(tid);
						}
					}
				}
			}
			if (is_beast_comp) {
				beast_indices.push_back(p.companions.size());
			}
			p.companions.push_back(std::move(c));
			return true;
		});
		if (!ok) {
			return false;
		}
		if (!any_dr_applied && beast_indices.size() >= 2) {
			static constexpr double kMultiBeastMults[3] = { 1.0, 0.75, 0.55 };
			static constexpr double kMultiBeastFloor = 0.45;
			std::stable_sort(beast_indices.begin(), beast_indices.end(), [&](size_t lhs, size_t rhs) {
				return p.companions[lhs].c > p.companions[rhs].c;
			});
			for (size_t bi = 0; bi < beast_indices.size(); bi++) {
				double mult = (bi < 3) ? kMultiBeastMults[bi] : kMultiBeastFloor;
				p.companions[beast_indices[bi]].c *= mult;
			}
		}
	}
	Val max_c_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(d, "max_companions", max_c_v)) {
		int max_c = static_cast<int>(Adapter::as_int(max_c_v));
		if (static_cast<int>(p.companions.size()) > max_c) {
			err = who + ": " + std::to_string(p.companions.size()) + " companions exceed max_companions "
					+ std::to_string(max_c);
			return false;
		}
	}

	// Pill
	Val pill_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(d, "pill", pill_v) && Adapter::is_dict(pill_v)
			&& !fc::pack::detail::dict_is_empty<Adapter>(pill_v)) {
		int pcount = static_cast<int>(r.num_or(pill_v, "count", 1.0));
		if (pcount <= 0) {
			p.has_pill = false;
			p.pill_count = 0;
		} else {
			std::string pel = r.str_or(pill_v, "element");
			int smoke_el = -1;
			if (pel == "water") {
				smoke_el = k.el_ice;
			} else if (pel.empty()) {
				smoke_el = k.el_wood;
			} else {
				smoke_el = fc::pack::index_of_name(k.el_names, pel);
			}
			if (smoke_el < 0) {
				err = "pill unknown element: " + pel;
				return false;
			}
			p.has_pill = true;
			p.pill_smoke_el = smoke_el;
			p.pill_grade = static_cast<int>(r.num_or(pill_v, "grade", 1.0));
			p.pill_count = pcount;
			p.pill_fail = r.num_or(pill_v, "fail", 0.0);
		}
	}

	// Tech layers
	Val tl_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(d, "tech_layers", tl_v) && Adapter::is_dict(tl_v)) {
		Adapter::for_each_key(tl_v, [&](const std::string &tid, const Val &tv) -> bool {
			TechLayerDef tdef;
			tdef.id_hash = fnv1a_64(tid);
			tdef.layer = static_cast<double>(Adapter::as_int(tv));
			p.tech_layers.push_back(tdef);
			return true;
		});
	}

	// Fighter-level tags (Lane B3b: own/foe.has_tag.<tag>)
	Val ftags_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(d, "tags", ftags_v)) {
		std::vector<std::string> raw_ftags;
		if (!r.read_strings(ftags_v, raw_ftags)) {
			err = who + ".tags: must be a string array";
			return false;
		}
		p.tags.reserve(raw_ftags.size());
		for (const std::string &ts : raw_ftags) {
			int32_t tid = k.intern_tag(ts);
			if (tid != TAG_NONE) {
				p.tags.push_back(tid);
			}
		}
	}

	// Extensible R13 life map (Lane B3b: own/foe.life.<key>) + Sprint 3 bridged out_of_fight skills + R8 prep.* readables
	Val life_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(d, "life", life_v) && Adapter::is_dict(life_v)) {
		Adapter::for_each_key(life_v, [&](const std::string &lk, const Val &lv) -> bool {
			p.life.emplace_back(life_key_hash(lk), Adapter::as_double(lv));
			return true;
		});
	}
	for (const auto &kv : st.life_add) {
		bool exists = false;
		for (const auto &ex : p.life) {
			if (ex.first == kv.first) {
				exists = true;
				break;
			}
		}
		if (!exists) {
			p.life.push_back(kv);
		}
	}
	for (const auto &kv : st.life_extra) {
		bool updated = false;
		for (auto &ex : p.life) {
			if (ex.first == kv.first) {
				ex.second = kv.second;
				updated = true;
				break;
			}
		}
		if (!updated) {
			p.life.push_back(kv);
		}
	}

	// Phu Bao
	double pb_ready_cd = 2.5;
	Val pb_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(d, "phu_bao", pb_v) && Adapter::is_dict(pb_v)
			&& !fc::pack::detail::dict_is_empty<Adapter>(pb_v)) {
		PhuBaoDef &pbd = p.phu_bao;
		pbd = PhuBaoDef();
		pbd.present = true;
		pbd.id = r.str_or(pb_v, "id", "phu_bao");
		pbd.id_hash = fnv1a_64(pbd.id);
		pbd.tier = static_cast<int>(r.num_or(pb_v, "tier", 2.0));
		if (pbd.tier < 0 || (k.max_realm() >= 0 && pbd.tier > k.max_realm())) {
			err = "phu_bao " + pbd.id + ": tier out of range";
			return false;
		}
		pbd.c_pb = r.num_or(pb_v, "c_pb", 3.0);
		Val mpb_v;
		if (fc::pack::detail::try_get_non_nil<Adapter>(pb_v, "M_pb", mpb_v)) {
			pbd.m_pb = Adapter::as_double(mpb_v);
		} else {
			pbd.m_pb = r.num_or(pb_v, "m_pb", 45.0);
		}
		std::string pb_dt_s = r.str_or(pb_v, "dtype", "phys");
		int pb_dtype = fc::pack::index_of_name(k.dt_names, pb_dt_s);
		if (pb_dtype < 0) {
			err = "phu_bao " + pbd.id + ": unknown dtype " + pb_dt_s;
			return false;
		}
		std::string pb_el_s = r.str_or(pb_v, "element", "");
		int pb_element = fc::pack::index_of_name(k.el_names, pb_el_s);
		if (pb_element < 0) {
			err = "phu_bao " + pbd.id + ": unknown element " + pb_el_s;
			return false;
		}
		Val pts_v;
		if (fc::pack::detail::try_get_non_nil<Adapter>(pb_v, "parts", pts_v) && Adapter::is_array(pts_v)
				&& !fc::pack::detail::array_is_empty<Adapter>(pts_v)) {
			bool ok = true;
			Adapter::for_each_elem(pts_v, [&](const Val &pt) -> bool {
				std::vector<Val> elems;
				if (Adapter::is_array(pt)) {
					Adapter::for_each_elem(pt, [&](const Val &e) -> bool {
						elems.push_back(e);
						return true;
					});
				}
				if (elems.size() < 3) {
					err = "phu_bao " + pbd.id + ": malformed parts entry";
					ok = false;
					return false;
				}
				PhuBaoPart part;
				part.share = Adapter::as_double(elems[0]);
				part.dtype = fc::pack::index_of_name(k.dt_names, Adapter::as_string(elems[1]));
				part.element = fc::pack::index_of_name(k.el_names, Adapter::as_string(elems[2]));
				if (part.dtype < 0 || part.element < 0) {
					err = "phu_bao " + pbd.id + ": part unknown dtype or element";
					ok = false;
					return false;
				}
				pbd.parts.push_back(part);
				return true;
			});
			if (!ok) {
				return false;
			}
		} else {
			pbd.parts.push_back(PhuBaoPart{ 1.0, pb_dtype, pb_element });
		}
		Val tags_v;
		if (fc::pack::detail::try_get_non_nil<Adapter>(pb_v, "tags", tags_v)) {
			std::vector<std::string> raw_tags;
			if (r.read_strings(tags_v, raw_tags)) {
				for (const std::string &ts : raw_tags) {
					int32_t tid = k.intern_tag(ts);
					if (tid != TAG_NONE) {
						pbd.tags.push_back(tid);
					}
				}
			}
		} else {
			pbd.tags.push_back(k.intern_tag("talisman"));
			pbd.tags.push_back(k.intern_tag("hit"));
		}
		pbd.armed = r.flag(pb_v, "armed");
		pbd.unarmed_reason = r.str_or(pb_v, "unarmed_reason", "Safety Latch SAFE");
		pb_ready_cd = r.num_or(pb_v, "ready_cd", 2.5);
		Val rcd_ms_v;
		pbd.ready_cd_ms = fc::pack::detail::try_get_non_nil<Adapter>(pb_v, "ready_cd_ms", rcd_ms_v)
				? Adapter::as_int(rcd_ms_v)
				: ms(pb_ready_cd);
		pbd.windup_ms = static_cast<int64_t>(r.num_or(pb_v, "windup_ms", 0.0));
		pbd.qi_share = r.num_or(pb_v, "qi_share", 0.0);
		pbd.blood_ratio = r.num_or(pb_v, "blood_ratio", 0.50);
		pbd.uses_per_fight = static_cast<int>(r.num_or(pb_v, "uses_per_fight", 1.0));
		pbd.neg_dmg_mult = r.num_or(pb_v, "neg_dmg_mult", 1.0);

		Val gs_v;
		if (fc::pack::detail::try_get_non_nil<Adapter>(pb_v, "guards", gs_v) && Adapter::is_array(gs_v)) {
			if (!detail::compile_raw_conds<Adapter>(k, gs_v, pbd.guards, err)) {
				err = "phu_bao " + pbd.id + " guards: " + err;
				return false;
			}
		}
		Val gcs_v;
		if (fc::pack::detail::try_get_non_nil<Adapter>(pb_v, "gate_conds", gcs_v) && Adapter::is_array(gcs_v)) {
			if (!detail::compile_raw_conds<Adapter>(k, gcs_v, pbd.gate_conds, err)) {
				err = "phu_bao " + pbd.id + " gate_conds: " + err;
				return false;
			}
		}
	}

	// Move assembled counters, states, meters, arts, effects onto Profile
	p.counter_defs = std::move(st.counters);
	p.states = std::move(st.states);
	p.state_start_idx = st.state_start_idx;
	p.state_start_indices = std::move(st.state_start_indices);
	p.meters = std::move(st.meters);
	p.arts = std::move(st.arts);
	p.alt_arts = std::move(st.alt_arts);
	p.effects = std::move(st.effects);

	// Sprint 3 compile-time Profile metadata (C4, C5, C10, C11, C16)
	p.weapon_count = static_cast<int>(counts["weapon_count"]);
	p.sword_count = static_cast<int>(counts["sword_count"]);
	p.incomplete_sets = std::max(0, std::min(3, static_cast<int>(counts["incomplete_sets"])));
	p.qi_max_bonus_pct = fmax_(0.0, (1.0 + st.pool_pct_qi / 100.0) * st.pool_more_qi - 1.0);
	p.untaught_variant_elem = -1;
	{
		static constexpr const char *kVariantNames[5] = { "ice", "thunder", "wind", "light", "dark" };
		int best_ve = -1;
		double best_pur = 0.0;
		for (int e = 0; e < k.nel; e++) {
			bool is_var = false;
			for (const char *vn : kVariantNames) {
				if (k.el_names[static_cast<size_t>(e)] == vn) {
					is_var = true;
					break;
				}
			}
			if (!is_var || st.purity[e] <= 0.0) {
				continue;
			}
			bool has_art = false;
			uint32_t bit = (e < 32) ? (1u << e) : 0u;
			for (const ArtDef &a : p.arts) {
				if (a.is_common_rolled) {
					continue;
				}
				if (a.element == e || (bit != 0u && (a.extra_elements_mask & bit) != 0u)) {
					has_art = true;
					break;
				}
			}
			if (!has_art && st.purity[e] > best_pur) {
				best_pur = st.purity[e];
				best_ve = e;
			}
		}
		p.untaught_variant_elem = best_ve;
	}

	// 12. Bind all fighter-local indices (counter_idx, state_idx, meter_idx, movement_counter_idx, eff_state_idx)
	auto bind_arts_vec = [&](std::vector<ArtDef> &vec) -> bool {
		for (ArtDef &a : vec) {
			if (!a.movement_counter.empty()) {
				auto mcit = st.counter_idx.find(a.movement_counter_hash);
				a.movement_counter_idx = (mcit != st.counter_idx.end()) ? mcit->second : -1;
			}
			if (!a.movements.empty()) {
				if (a.movement_counter_idx < 0
						|| p.counter_defs[static_cast<size_t>(a.movement_counter_idx)].each_for != 0.0) {
					err = a.id + ": movement_counter " + a.movement_counter + " is not a plain counter of this fighter";
					return false;
				}
			}
			detail::bind_conds(a.guards, st.counter_idx);
			for (ArtMovementDef &mv : a.movements) {
				if (!detail::bind_actions(mv.actions, st.counter_idx, st.state_idx, st.meter_idx, err)) {
					err = a.id + " movement: " + err;
					return false;
				}
			}
			for (ArtStepDef &step : a.steps) {
				detail::bind_conds(step.conds, st.counter_idx);
				if (!detail::bind_actions(step.pay, st.counter_idx, st.state_idx, st.meter_idx, err)) {
					err = a.id + " step pay: " + err;
					return false;
				}
			}
			for (ArtEmpowerDef &em : a.empower) {
				detail::bind_conds(em.conds, st.counter_idx);
				if (!detail::bind_actions(em.pay, st.counter_idx, st.state_idx, st.meter_idx, err)) {
					err = a.id + " empower pay: " + err;
					return false;
				}
			}
		}
		return true;
	};
	if (!bind_arts_vec(p.arts) || !bind_arts_vec(p.alt_arts)) {
		return false;
	}

	if (p.phu_bao.present) {
		detail::bind_conds(p.phu_bao.guards, st.counter_idx);
		detail::bind_conds(p.phu_bao.gate_conds, st.counter_idx);
	}

	std::unordered_map<std::string, uint32_t> eid_to_idx;
	eid_to_idx.reserve(p.effects.size());
	for (EffectDef &e : p.effects) {
		auto it = eid_to_idx.find(e.id);
		if (it == eid_to_idx.end()) {
			uint32_t idx = static_cast<uint32_t>(eid_to_idx.size());
			eid_to_idx.emplace(e.id, idx);
			e.eff_state_idx = idx;
		} else {
			e.eff_state_idx = it->second;
		}
		detail::bind_conds(e.conds, st.counter_idx);
		if (e.has_scale) {
			detail::bind_read(e.scale.read, st.counter_idx);
		}
		if (!detail::bind_actions(e.actions, st.counter_idx, st.state_idx, st.meter_idx, err)) {
			err = "Effect " + e.id + ": " + err;
			return false;
		}
	}
	p.n_unique_eids = eid_to_idx.size();
	fc::pack::index_effects(k, p);

	// 13. Apply optional rating panel diagram payload (Diagrams.apply_payload)
	Val diag_v;
	if (fc::pack::detail::try_get_non_nil<Adapter>(d, "diagram", diag_v)) {
		if (!detail::apply_diagram_payload<Adapter>(k, lib, p, pb_ready_cd, diag_v, err)) {
			return false;
		}
	}

	// 14. Finalize profile fast-path flags
	p.has_art_guards = false;
	p.has_art_steps_or_empower = false;
	p.has_art_movements = false;
	p.has_soul_art = false;
	auto scan_art_flags = [&](const std::vector<ArtDef> &vec) {
		for (const ArtDef &a : vec) {
			if (!a.guards.empty()) {
				p.has_art_guards = true;
			}
			if (!a.steps.empty() || !a.empower.empty()) {
				p.has_art_steps_or_empower = true;
			}
			if (!a.movements.empty()) {
				p.has_art_movements = true;
			}
			if (a.soul_pct > 0.0 || a.soul_part > 0.0 || a.dtype == k.dt_soul) {
				p.has_soul_art = true;
			}
		}
	};
	scan_art_flags(p.arts);
	scan_art_flags(p.alt_arts);
	p.has_phu_bao_conds = p.phu_bao.present && (!p.phu_bao.guards.empty() || !p.phu_bao.gate_conds.empty());

	return true;
}

// Fast-patches an already compiled fc::Profile in place for a Natal nourishment delta without re-parsing
// the full build_file Dictionary. Exact instruction-for-instruction parity with compile_build_file() lines 5806-5908.
// Returns false (with reason in err) on any unsupported/fallback condition so callers fall back to full compile.
inline bool patch_profile_natal(const Constants &k, const LibraryData &lib, Profile &p, double new_l3,
		bool patch_ward, double new_w_l1, double new_ws_base, double new_we, double new_w_block,
		bool patch_body, double new_b_l1, double new_b_block, std::string &err) {
	const NatalPatchState &np = p.natal_patch;
	if (!np.can_patch) {
		err = "profile not eligible for natal fast-patch";
		return false;
	}
	if (!p.has_layers || !std::isfinite(new_l3)) {
		err = "invalid layers or non-finite new_l3";
		return false;
	}
	if (patch_ward) {
		if (!std::isfinite(new_w_l1) || !std::isfinite(new_ws_base) || !std::isfinite(new_we)
				|| !std::isfinite(new_w_block)) {
			err = "non-finite ward patch parameter";
			return false;
		}
		if (p.wards.size() != np.extra_wards.size()) {
			err = "extra_wards metadata mismatch";
			return false;
		}
	}
	if (patch_body) {
		if (!np.has_body_layers || !std::isfinite(new_b_l1) || !std::isfinite(new_b_block)) {
			err = "body layers absent or non-finite body patch parameter";
			return false;
		}
	}

	p.layers[2] = new_l3;
	p.m = detail::offence_m(lib, p.layers);

	if (patch_ward) {
		double w_layers[4] = { np.ward_layers[0], new_w_l1, np.ward_layers[2], np.ward_layers[3] };
		double ws_base = new_ws_base;
		for (double v : np.sm_defense_vals) {
			ws_base += v;
		}
		double we_main = new_we;
		for (double v : np.sm_ward_eff_vals) {
			we_main += v;
		}
		double m_w = detail::defence_layers(lib, w_layers);
		double ws_mult = fmax_(lib.file_ws_floor, 1.0 + ws_base / 100.0) * m_w / lib.w_ref;
		double ws_shield_mult = ws_mult;
		if (np.ward_shield_prep_pts > 0.0) {
			double wl_sh[4] = { w_layers[0], w_layers[1], w_layers[2] + np.ward_shield_prep_pts, w_layers[3] };
			ws_shield_mult = fmax_(lib.file_ws_floor, 1.0 + ws_base / 100.0) * detail::defence_layers(lib, wl_sh)
					/ lib.w_ref;
		}
		double eff_w = fmax_(lib.file_ws_floor, 1.0 + we_main / 100.0);
		p.ward_pts = np.ward_payload * ws_mult;
		p.drain = np.ward_drain_base / lib.drain_44 / (ws_mult * eff_w);
		p.block = new_w_block;
		for (size_t i = 0; i < p.wards.size(); i++) {
			const NatalPatchExtraWard &ew = np.extra_wards[i];
			WardDef &w = p.wards[i];
			w.payload_all = ew.payload_all * ws_mult;
			for (int dt = 0; dt < k.ndt; dt++) {
				w.payload[dt] = ew.payload[dt] * ws_mult;
			}
			w.block = (ew.block != 0.0) ? (ew.block * ws_mult) : 0.0;
			w.shield = (ew.shield != 0.0) ? (ew.shield * ws_shield_mult) : 0.0;
			w.cost = ew.has_cost ? (ew.cost / eff_w) : 0.0;
			w.drain = (ew.model == WM_DRAIN) ? (ew.drain_base / lib.drain_44 / (ws_mult * eff_w)) : 0.0;
		}
		p.natal_patch.ward_layers[1] = new_w_l1;
	}

	if (patch_body) {
		double b_layers[4] = { np.body_layers[0], new_b_l1, np.body_layers[2], np.body_layers[3] };
		p.bs_mult = detail::defence_layers(lib, b_layers);
		p.body_block = new_b_block;
		p.natal_patch.body_layers[1] = new_b_l1;
	}

	return true;
}

} // namespace build
} // namespace fc
