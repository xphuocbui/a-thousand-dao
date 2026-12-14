// Headless single-threaded WebAssembly C API for the Godot-free C++17 combat engine.
// Compiles with Emscripten (-std=c++17 -fno-exceptions -ffp-contract=off -O3),
// zero pthreads / SharedArrayBuffer / COOP / COEP headers required.

#include "../c_api/mini_json.hpp"
#include "../src/build_compiler.hpp"
#include "../src/fight_engine.hpp"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <string>
#include <unordered_map>
#include <unordered_set>
#include <vector>

#ifdef __EMSCRIPTEN__
#include <emscripten/emscripten.h>
#define FC_WASM_EXPORT EMSCRIPTEN_KEEPALIVE
#else
#define FC_WASM_EXPORT
#endif

namespace {

constexpr int32_t FC_WASM_API_VERSION = 1;

// Adapter extending mini_json's JsonValAdapter with is_bool, is_empty, and try_get
// so build_compiler.hpp behaves identically to GodotValAdapter (including bool mod detection).
struct WasmJsonValAdapter : fc::json::JsonValAdapter {
	static bool is_bool(const Val &v) {
		return v.type == fc::json::JsonVal::Type::BOOL;
	}

	static bool is_empty(const Val &v) {
		if (v.type == fc::json::JsonVal::Type::OBJECT) {
			return v.obj.empty();
		}
		if (v.type == fc::json::JsonVal::Type::ARRAY) {
			return v.arr.empty();
		}
		return true;
	}

	static bool try_get(const Val &d, const char *key, Val &out) {
		const Val *p = d.find(key);
		if (p == nullptr) {
			return false;
		}
		out = *p;
		return true;
	}
};

// Global immutable engine state packed once per WASM instance via fc_wasm_init().
struct WasmEngineState {
	bool constants_loaded = false;
	bool library_loaded = false;
	fc::Constants k;
	fc::build::LibraryData lib;
	double purity_stack_power = 0.002;
	double water_ice_share = 0.5;
	std::string last_error;
};

WasmEngineState g_state;

inline void set_last_error(const std::string &msg) {
	g_state.last_error = msg;
}

inline void clear_last_error() {
	g_state.last_error.clear();
}

inline char *dup_str(const std::string &s) {
	char *out = static_cast<char *>(std::malloc(s.size() + 1));
	if (out != nullptr) {
		std::memcpy(out, s.data(), s.size());
		out[s.size()] = '\0';
	}
	return out;
}

inline char *make_error_json(const std::string &msg) {
	set_last_error(msg);
	fc::json::JsonWriter w(256);
	w.begin_obj();
	w.kv_bool("ok", false);
	w.kv_str("error", msg);
	w.end_obj();
	return dup_str(w.buf);
}

// ---------------------------------------------------------------- raw combat_engine.json normalizer
// Exact C++ mirror of tools/design/combat_sim/_native_pack.py:constants_to_dict().

inline const char *const kDtypesList[] = {
	"phys", "elem", "fire", "cold", "lightning", "force", "chaos", "soul", "light"
};

inline const char *const kElementsList[] = {
	"", "fire", "water", "earth", "metal", "wood", "ice", "thunder", "wind", "light", "dark"
};

inline const char *const kStandardTags[] = {
	"hit", "over_time", "curse", "ward", "art", "artifact", "talisman", "formation", "companion", "basic",
	"quick", "slow", "cheap", "costly", "sword", "palm", "seal", "beast", "song", "bow", "mist", "pierce",
	"lock", "poison", "cleanse", "escape", "bleed", "burn", "trigger", "return",
	"movement", "rekindled", "tick", "composed", "pressing", "field", "phu_bao", "heal", "buff", "debuff",
	"hoa", "thuy", "tho", "kim", "moc", "bang", "loi", "phong", "quang", "am",
	"saber", "spear", "feint", "forbidden", "demonic", "ghost", "undead", "creature",
	"domain", "landscape", "pill", "artifact_active"
};

inline double jnum(const fc::json::JsonVal &obj, const char *key, double def) {
	const fc::json::JsonVal *v = obj.find(key);
	if (v == nullptr || v->type == fc::json::JsonVal::Type::NIL) {
		return def;
	}
	return WasmJsonValAdapter::as_double(*v);
}

inline bool jbool(const fc::json::JsonVal &obj, const char *key, bool def) {
	const fc::json::JsonVal *v = obj.find(key);
	if (v == nullptr || v->type == fc::json::JsonVal::Type::NIL) {
		return def;
	}
	return WasmJsonValAdapter::as_bool(*v);
}

inline std::string jstr(const fc::json::JsonVal &obj, const char *key, const char *def = "") {
	const fc::json::JsonVal *v = obj.find(key);
	if (v == nullptr || v->type == fc::json::JsonVal::Type::NIL) {
		return std::string(def);
	}
	return WasmJsonValAdapter::as_string(*v);
}

inline bool is_raw_combat_engine_json(const fc::json::JsonVal &root) {
	return root.type == fc::json::JsonVal::Type::OBJECT
			&& root.find("K") != nullptr
			&& root.find("U") != nullptr
			&& root.find("STATUS") != nullptr;
}

inline bool normalize_raw_combat_engine_json(const fc::json::JsonVal &raw, fc::json::JsonVal &out, std::string &err) {
	using fc::json::JsonVal;
	const JsonVal *K = raw.find("K");
	const JsonVal *U = raw.find("U");
	const JsonVal *SUPP = raw.find("SUPP");
	const JsonVal *BLOCK_UNIT = raw.find("BLOCK_UNIT");
	const JsonVal *BUFF = raw.find("BUFF");
	const JsonVal *DEBUFF = raw.find("DEBUFF");
	const JsonVal *STATUS = raw.find("STATUS");
	const JsonVal *TICK_TYPE = raw.find("TICK_TYPE");
	const JsonVal *ELEM_TYPE = raw.find("ELEM_TYPE");
	if (!K || K->type != JsonVal::Type::OBJECT || !U || !SUPP || !BLOCK_UNIT || !BUFF || !DEBUFF
			|| !STATUS || STATUS->type != JsonVal::Type::OBJECT || !TICK_TYPE || !ELEM_TYPE) {
		err = "raw combat_engine.json missing required top-level tables";
		return false;
	}

	auto status_num = [&](const char *sname, const char *field, double def) -> double {
		const JsonVal *sd = STATUS->find(sname);
		if (sd == nullptr || sd->type != JsonVal::Type::OBJECT) {
			return def;
		}
		return jnum(*sd, field, def);
	};

	out = JsonVal::make_object();
	auto set_d = [&](const char *k, double v) { out.obj_set(k, JsonVal::make_double(v)); };
	auto set_i = [&](const char *k, int64_t v) { out.obj_set(k, JsonVal::make_int(v)); };
	auto set_b = [&](const char *k, bool v) { out.obj_set(k, JsonVal::make_bool(v)); };

	set_d("fatigue_start", jnum(*K, "fatigue_start", 60.0));
	set_d("fatigue_units", jnum(*K, "fatigue_units", 0.5));
	set_d("fatigue_pow", jnum(*K, "fatigue_pow", 2.0));
	set_d("time_limit", jnum(*K, "time_limit", 300.0));
	set_b("fatigue_by_realm", jbool(*K, "fatigue_by_realm", true));
	set_d("health_mult", jnum(*K, "health_mult", 4.0));
	set_d("regen_base", jnum(*K, "regen_base", 0.035));
	set_d("regen_k", jnum(*K, "regen_k", 0.08));
	set_d("cost_scale", jnum(*K, "cost_scale", 0.5));
	set_d("drain_scale", jnum(*K, "drain_scale", 0.2));
	set_d("cooldown_min", jnum(*K, "cooldown_min", 0.5));
	set_d("basic_cooldown", jnum(*K, "basic_cooldown", 1.0));
	set_d("pulse", jnum(*K, "pulse", 1.0));
	set_d("bypass_cap", jnum(*K, "bypass_cap", 0.5));
	set_d("avoid_budget", jnum(*K, "avoid_budget", 2.0));
	set_d("pierce_cap", jnum(*K, "pierce_cap", 0.75));
	set_d("health_units", jnum(*K, "health_units", 16.0));
	set_d("qi_units", jnum(*K, "qi_units", 26.0));
	set_d("cost_red_cap", jnum(*K, "cost_red_cap", 0.95));
	set_d("reserve_cap", jnum(*K, "reserve_cap", 0.9));
	set_d("pay_keep_health", jnum(*K, "pay_keep_health", 1.0));
	set_d("min_hit", jnum(*K, "min_hit", 1.0));
	set_d("crit_cap", jnum(*K, "crit_cap", 1.0));
	set_d("evade_cap", jnum(*K, "evade_cap", 0.4));
	set_d("recharge_delay", jnum(*K, "recharge_delay", 2.0));
	set_d("shield_recharge", jnum(*K, "shield_recharge", 0.25));
	set_d("min_batch", jnum(*K, "min_batch", 2.0));
	set_d("curse_duration_max", jnum(*K, "curse_duration_max", 5.0));
	set_d("slowed_time_pct", jnum(*K, "slowed_time_pct", 0.06));
	set_d("status_chance_min", jnum(*K, "status_chance_min", 0.05));
	set_d("status_chance_max", jnum(*K, "status_chance_max", 0.95));
	set_d("purity_stack_power", jnum(*K, "purity_stack_power", 0.002));
	set_d("water_ice_share", jnum(*K, "water_ice_share", 0.5));
	set_d("cleanse_min_stacks", jnum(*K, "cleanse_min_stacks", 0.05));
	set_i("trig_cap", static_cast<int64_t>(jnum(*K, "trig_cap", 6.0)));
	set_i("trig_depth", static_cast<int64_t>(jnum(*K, "trig_depth", 2.0)));
	set_d("trig_budget", jnum(*K, "trig_budget", 0.5));
	set_d("trig_floor_u", jnum(*K, "trig_floor_u", 0.5));
	set_d("delay_window", jnum(*K, "delay_window", 3.0));
	set_i("delay_window_ms", fc::ms(jnum(*K, "delay_window", 3.0)));
	set_d("delay_falloff", jnum(*K, "delay_falloff", 0.5));
	set_d("summon_c", jnum(*K, "summon_c", 0.5));
	set_d("summon_for", jnum(*K, "summon_for", 10.0));
	set_d("injury_every", jnum(*K, "injury_every", 3.0));
	set_d("refuse_down_health", jnum(*K, "refuse_down_health", 1.0));
	set_d("soul_beta", jnum(*K, "soul_beta", 2.0));
	set_d("rho_min", jnum(*K, "rho_min", 0.25));
	set_d("soul_cap", jnum(*K, "soul_cap", 0.3));
	set_d("soul_lockout", jnum(*K, "soul_lockout", 1.0));
	set_d("curse_heal_taken_max", jnum(*K, "curse_heal_taken_max", 0.5));
	set_d("curse_cost_raise_max", jnum(*K, "curse_cost_raise_max", 0.5));
	set_d("curse_drain_raise_max", jnum(*K, "curse_drain_raise_max", 0.5));
	set_d("c_comp_cap", jnum(*K, "c_comp_cap", 1.0));
	set_d("broken_threshold", jnum(*K, "broken_threshold", 0.25));
	set_d("escape_realm_step", jnum(*K, "escape_realm_step", 0.1));
	set_d("escape_lock_penalty", jnum(*K, "escape_lock_penalty", 0.15));
	set_d("escape_min", jnum(*K, "escape_min", 0.05));
	set_d("escape_max", jnum(*K, "escape_max", 0.95));
	set_d("stops_cap_chaos", jnum(*K, "stops_cap_chaos", 0.5));
	set_d("stops_cap_soul", jnum(*K, "stops_cap_soul", 0.3));

	set_d("sundered_res_pts", status_num("sundered", "res_pts", -150.0));
	set_d("exposed_res_all", status_num("exposed", "res_all", -100.0));
	set_d("leaking_bill_up", status_num("leaking_ward", "bill_up", 0.5));
	set_d("heavy_cost_up", status_num("heavy_breath", "cost_up", 0.25));
	set_d("stagnation_dampen", status_num("stagnation", "regen_dampen", 1.0));
	set_d("withering_heal_taken", status_num("withering", "heal_taken", -0.5));
	set_d("slackened_soul_res", status_num("slackened_soul", "soul_res", -15.0));
	set_i("curse_slots", static_cast<int64_t>(jnum(*K, "curse_slots", 3.0)));
	set_i("slowed_cap", static_cast<int64_t>(status_num("slowed_time", "cap", 5.0)));

	set_d("fire_log_ms", 30000.0);
	set_i("pulse_ms", fc::ms(jnum(*K, "pulse", 1.0)));
	set_i("time_limit_ms", fc::ms(jnum(*K, "time_limit", 300.0)));
	set_i("fatigue_start_ms", fc::ms(jnum(*K, "fatigue_start", 60.0)));
	set_i("cooldown_min_ms", fc::ms(jnum(*K, "cooldown_min", 0.5)));
	set_i("recharge_delay_ms", fc::ms(jnum(*K, "recharge_delay", 2.0)));
	set_i("soul_lockout_ms", fc::ms(jnum(*K, "soul_lockout", 1.0)));
	set_i("escape_channel_ms", fc::ms(jnum(*K, "escape_channel", 1.0)));
	set_i("fight_hour_ms", fc::ms(jnum(*K, "fight_hour", 5.0)));
	set_i("lost_last_keep_ms", fc::ms(jnum(*K, "lost_last_keep", 30.0)));
	set_i("composed_after_ms", fc::ms(jnum(*K, "composed_after", 2.0)));
	set_i("pressing_after_ms", fc::ms(jnum(*K, "pressing_after", 1.0)));
	set_i("act_window_ms", fc::ms(jnum(*K, "act_window", 1.0)));

	set_d("sleep_wake_cut", status_num("sleep", "wake_cut", 0.2));
	set_d("drunk_slow", status_num("drunk", "slow", 0.08));
	set_d("drunk_acc_down", status_num("drunk", "acc_down", 0.1));
	set_d("drunk_water_taken_at", status_num("drunk", "water_taken_at", 3.0));
	set_d("drunk_water_taken", status_num("drunk", "water_taken", 0.1));

	if (const JsonVal *rdef = K->find("realm_def")) {
		out.obj_set("realm_def", *rdef);
	}
	out.obj_set("u", *U);
	out.obj_set("supp", *SUPP);
	out.obj_set("block_unit", *BLOCK_UNIT);
	if (const JsonVal *rl = raw.find("REALM_LIFESPAN")) {
		out.obj_set("realm_lifespan", *rl);
	} else if (const JsonVal *rl2 = raw.find("realm_lifespan")) {
		out.obj_set("realm_lifespan", *rl2);
	}
	if (const JsonVal *lc = K->find("layer_caps")) {
		out.obj_set("layer_caps", *lc);
	}
	if (const JsonVal *ls = K->find("l1_soft")) {
		out.obj_set("l1_soft", *ls);
	}
	if (const JsonVal *bl3 = K->find("body_as_l3_pts")) {
		out.obj_set("body_as_l3_pts", *bl3);
	}
	if (const JsonVal *cgs = K->find("carried_ground_shares")) {
		out.obj_set("carried_ground_shares", *cgs);
	}
	if (const JsonVal *pc = raw.find("PREP_CHOICES")) {
		out.obj_set("prep_choices", *pc);
	} else if (const JsonVal *pc2 = raw.find("prep_choices")) {
		out.obj_set("prep_choices", *pc2);
	}

	JsonVal dtypes_arr = JsonVal::make_array();
	for (const char *dt : kDtypesList) {
		dtypes_arr.arr.push_back(JsonVal::make_string(dt));
	}
	out.obj_set("dtypes", std::move(dtypes_arr));

	JsonVal elems_arr = JsonVal::make_array();
	for (const char *el : kElementsList) {
		elems_arr.arr.push_back(JsonVal::make_string(el));
	}
	out.obj_set("elements", std::move(elems_arr));

	std::vector<std::string> req_tags;
	if (const JsonVal *rtv = raw.find("REQUEST_TAGS"); rtv && rtv->type == JsonVal::Type::ARRAY) {
		for (const auto &e : rtv->arr) {
			std::string s = WasmJsonValAdapter::as_string(e);
			if (!s.empty() && std::find(req_tags.begin(), req_tags.end(), s) == req_tags.end()) {
				req_tags.push_back(std::move(s));
			}
		}
	} else {
		req_tags.push_back("tribulation");
	}
	JsonVal req_arr = JsonVal::make_array();
	for (const auto &s : req_tags) {
		req_arr.arr.push_back(JsonVal::make_string(s));
	}
	out.obj_set("request_tags", std::move(req_arr));

	std::unordered_set<std::string> seen_tags;
	auto add_tag = [&](const std::string &s) {
		if (!s.empty()) {
			seen_tags.insert(s);
		}
	};
	for (const char *dt : kDtypesList) {
		add_tag(dt);
	}
	for (const char *el : kElementsList) {
		add_tag(el);
	}
	for (const char *tg : kStandardTags) {
		add_tag(tg);
	}
	for (const auto &rt : req_tags) {
		add_tag(rt);
	}
	for (const auto &kv : STATUS->obj) {
		add_tag(kv.first);
		if (kv.second.type == JsonVal::Type::OBJECT) {
			if (const JsonVal *tgs = kv.second.find("tags"); tgs && tgs->type == JsonVal::Type::ARRAY) {
				for (const auto &t : tgs->arr) {
					add_tag(WasmJsonValAdapter::as_string(t));
				}
			}
			if (const JsonVal *tg = kv.second.find("tag"); tg && tg->type != JsonVal::Type::NIL) {
				add_tag(WasmJsonValAdapter::as_string(*tg));
			}
		}
	}
	std::vector<std::string> all_tags(seen_tags.begin(), seen_tags.end());
	std::sort(all_tags.begin(), all_tags.end());
	JsonVal tags_arr = JsonVal::make_array();
	tags_arr.arr.reserve(all_tags.size());
	for (auto &t : all_tags) {
		tags_arr.arr.push_back(JsonVal::make_string(std::move(t)));
	}
	out.obj_set("tags", std::move(tags_arr));

	out.obj_set("buff", *BUFF);
	out.obj_set("debuff", *DEBUFF);
	out.obj_set("tick_type", *TICK_TYPE);
	out.obj_set("elem_type", *ELEM_TYPE);
	out.obj_set("status", *STATUS);
	return true;
}

// ---------------------------------------------------------------- resolved Build -> packed Profile normalizer
// Accepts combat_reference_fighters.json entries (typical[r], top_end[r]) AND tests/parity/expected/*.json
// resolved Build dicts (with "M", arts[].name, arts[].buff=[n,dur], stack_eff/purity) as well as
// already-packed Profile dicts (with "m", "stack_power", arts[].id).

inline bool is_packed_profile_json(const fc::json::JsonVal &d) {
	return d.type == fc::json::JsonVal::Type::OBJECT
			&& d.find("m") != nullptr
			&& d.find("stack_power") != nullptr;
}

inline double eval_stack_pct_map(const fc::json::JsonVal *tbl, const std::string &el, const char *kind) {
	if (tbl == nullptr || tbl->type != fc::json::JsonVal::Type::OBJECT) {
		return 0.0;
	}
	auto read_pair = [&](const std::string &e_key, const char *k_key) -> double {
		std::string pipe_key = e_key + "|" + k_key;
		if (const fc::json::JsonVal *pv = tbl->find(pipe_key); pv != nullptr) {
			return WasmJsonValAdapter::as_double(*pv);
		}
		const fc::json::JsonVal *sub = tbl->find(e_key);
		if (sub == nullptr) {
			return 0.0;
		}
		if (sub->type == fc::json::JsonVal::Type::OBJECT) {
			return jnum(*sub, k_key, 0.0);
		}
		if (std::strcmp(k_key, "*") == 0) {
			return WasmJsonValAdapter::as_double(*sub);
		}
		return 0.0;
	};
	return read_pair(el, kind) + read_pair(el, "*") + read_pair("*", kind) + read_pair("*", "*");
}

inline fc::json::JsonVal normalize_resolved_art(const fc::json::JsonVal &a);

inline fc::json::JsonVal normalize_step_or_empower_entry(const fc::json::JsonVal &sd, bool is_step) {
	using fc::json::JsonVal;
	if (sd.type != JsonVal::Type::OBJECT) {
		return sd;
	}
	if (is_step) {
		if (const JsonVal *art_v = sd.find("art"); art_v && art_v->type == JsonVal::Type::OBJECT) {
			JsonVal out = sd;
			out.obj_set("art", normalize_resolved_art(*art_v));
			return out;
		}
	}
	if (sd.find("override") != nullptr || sd.find("ov") != nullptr) {
		return sd;
	}
	JsonVal out = JsonVal::make_object();
	JsonVal ov = JsonVal::make_object();
	for (const auto &kv : sd.obj) {
		bool is_wrapper = (kv.first == "conds" || kv.first == "pay" || kv.first == "pay_effect_id")
				|| (is_step ? (kv.first == "unlock" || kv.first == "hp_cost") : (kv.first == "if"));
		if (is_wrapper) {
			out.obj_set(kv.first, kv.second);
		} else {
			ov.obj_set(kv.first, kv.second);
		}
	}
	out.obj_set("override", std::move(ov));
	return out;
}

inline fc::json::JsonVal normalize_resolved_art(const fc::json::JsonVal &a) {
	using fc::json::JsonVal;
	JsonVal out = JsonVal::make_object();
	std::string id = a.find("id") ? jstr(a, "id") : jstr(a, "name", "art");
	out.obj_set("id", JsonVal::make_string(id));
	out.obj_set("group", JsonVal::make_string(jstr(a, "group", "")));
	out.obj_set("movement_counter", JsonVal::make_string(jstr(a, "movement_counter", "")));
	out.obj_set("c", JsonVal::make_double(jnum(a, "c", 0.0)));
	out.obj_set("cost", JsonVal::make_double(jnum(a, "cost", 0.0)));
	out.obj_set("cd", JsonVal::make_double(jnum(a, "cd", 1.0)));
	out.obj_set("element", JsonVal::make_string(jstr(a, "element", "")));
	out.obj_set("dtype", JsonVal::make_string(jstr(a, "dtype", "phys")));
	if (const JsonVal *ee = a.find("extra_elements"); ee && ee->type == JsonVal::Type::ARRAY) {
		out.obj_set("extra_elements", *ee);
	} else {
		out.obj_set("extra_elements", JsonVal::make_array());
	}
	out.obj_set("m_mult", JsonVal::make_double(jnum(a, "m_mult", 1.0)));
	if (const JsonVal *sp = a.find("split"); sp && sp->type == JsonVal::Type::ARRAY) {
		out.obj_set("split", *sp);
	} else {
		out.obj_set("split", JsonVal::make_array());
	}
	out.obj_set("charges", JsonVal::make_int(static_cast<int64_t>(jnum(a, "charges", 1.0))));
	out.obj_set("heal", JsonVal::make_double(jnum(a, "heal", 0.0)));
	out.obj_set("qi_restore", JsonVal::make_double(jnum(a, "qi_restore", 0.0)));
	out.obj_set("hp_cost", JsonVal::make_double(jnum(a, "hp_cost", 0.0)));
	out.obj_set("bypass", JsonVal::make_double(jnum(a, "bypass", 0.0)));

	double conv_share = jnum(a, "convert_share", 0.0);
	std::string conv_to = jstr(a, "convert_to", "");
	if (const JsonVal *cv = a.find("convert"); cv && cv->type == JsonVal::Type::OBJECT && !cv->obj.empty()) {
		conv_to = jstr(*cv, "to", "");
		conv_share = jnum(*cv, "share", 0.0);
	}
	out.obj_set("convert_share", JsonVal::make_double(conv_share));
	if (conv_share != 0.0) {
		out.obj_set("convert_to", JsonVal::make_string(conv_to));
	}

	double buff_n = jnum(a, "buff_n", 0.0);
	double buff_dur = jnum(a, "buff_dur", -1.0);
	if (const JsonVal *bv = a.find("buff"); bv && bv->type == JsonVal::Type::ARRAY && bv->arr.size() >= 2) {
		buff_n = (bv->arr[0].type == JsonVal::Type::NIL) ? 0.0 : WasmJsonValAdapter::as_double(bv->arr[0]);
		buff_dur = (bv->arr[1].type == JsonVal::Type::NIL) ? -1.0 : WasmJsonValAdapter::as_double(bv->arr[1]);
	}
	out.obj_set("buff_n", JsonVal::make_double(buff_n));
	out.obj_set("buff_dur", JsonVal::make_double(buff_dur));

	double debuff_n = jnum(a, "debuff_n", 0.0);
	double debuff_dur = jnum(a, "debuff_dur", -1.0);
	if (const JsonVal *dv = a.find("debuff"); dv && dv->type == JsonVal::Type::ARRAY && dv->arr.size() >= 2) {
		debuff_n = (dv->arr[0].type == JsonVal::Type::NIL) ? 0.0 : WasmJsonValAdapter::as_double(dv->arr[0]);
		debuff_dur = (dv->arr[1].type == JsonVal::Type::NIL) ? -1.0 : WasmJsonValAdapter::as_double(dv->arr[1]);
	}
	out.obj_set("debuff_n", JsonVal::make_double(debuff_n));
	out.obj_set("debuff_dur", JsonVal::make_double(debuff_dur));

	out.obj_set("cleanse", JsonVal::make_int(static_cast<int64_t>(jnum(a, "cleanse", 0.0))));
	out.obj_set("soul_pct", JsonVal::make_double(jnum(a, "soul_pct", 0.0)));
	out.obj_set("soul_part", JsonVal::make_double(jnum(a, "soul_part", 0.0)));
	out.obj_set("escape", JsonVal::make_double(jnum(a, "escape", 0.0)));
	out.obj_set("pool", JsonVal::make_string(jstr(a, "pool", "qi")));
	out.obj_set("node_speed_pct", JsonVal::make_double(jnum(a, "node_speed_pct", 0.0)));
	out.obj_set("node_cost_pct", JsonVal::make_double(jnum(a, "node_cost_pct", 0.0)));
	out.obj_set("is_talisman", JsonVal::make_bool(jbool(a, "is_talisman", false)));
	out.obj_set("talisman_tier", JsonVal::make_int(static_cast<int64_t>(jnum(a, "talisman_tier", -1.0))));
	out.obj_set("talisman_stock", JsonVal::make_int(static_cast<int64_t>(jnum(a, "talisman_stock", -1.0))));
	out.obj_set("talisman_ward_s", JsonVal::make_double(jnum(a, "talisman_ward_s", 0.0)));
	out.obj_set("talisman_ward_dur", JsonVal::make_double(jnum(a, "talisman_ward_dur", 0.0)));
	out.obj_set("talisman_cleanse_share", JsonVal::make_double(jnum(a, "talisman_cleanse_share", 0.0)));
	out.obj_set("talisman_cleanse_curses", JsonVal::make_int(static_cast<int64_t>(jnum(a, "talisman_cleanse_curses", 0.0))));
	out.obj_set("talisman_template", JsonVal::make_string(jstr(a, "talisman_template", "")));
	out.obj_set("talisman_free_slot", JsonVal::make_bool(jbool(a, "talisman_free_slot", false)));
	out.obj_set("talisman_cost_cd_mult", JsonVal::make_double(jnum(a, "talisman_cost_cd_mult", 1.0)));
	out.obj_set("free_slot_kind", JsonVal::make_string(jstr(a, "free_slot_kind", "")));
	out.obj_set("is_common_rolled", JsonVal::make_bool(jbool(a, "is_common_rolled", false)));
	out.obj_set("has_user_guard", JsonVal::make_bool(jbool(a, "has_user_guard", false)));

	if (const JsonVal *tg = a.find("tags"); tg && tg->type == JsonVal::Type::ARRAY) {
		out.obj_set("tags", *tg);
	} else {
		out.obj_set("tags", JsonVal::make_array());
	}
	if (const JsonVal *sts = a.find("statuses"); sts && sts->type == JsonVal::Type::ARRAY) {
		out.obj_set("statuses", *sts);
	} else {
		out.obj_set("statuses", JsonVal::make_array());
	}
	if (const JsonVal *gr = a.find("guards"); gr && gr->type == JsonVal::Type::ARRAY) {
		out.obj_set("guards", *gr);
	} else {
		out.obj_set("guards", JsonVal::make_array());
	}
	if (const JsonVal *mv = a.find("movements"); mv && mv->type == JsonVal::Type::ARRAY) {
		out.obj_set("movements", *mv);
	} else {
		out.obj_set("movements", JsonVal::make_array());
	}
	JsonVal steps_arr = JsonVal::make_array();
	if (const JsonVal *st = a.find("steps"); st && st->type == JsonVal::Type::ARRAY) {
		steps_arr.arr.reserve(st->arr.size());
		for (const JsonVal &entry : st->arr) {
			steps_arr.arr.push_back(normalize_step_or_empower_entry(entry, true));
		}
	}
	out.obj_set("steps", std::move(steps_arr));
	JsonVal emp_arr = JsonVal::make_array();
	if (const JsonVal *em = a.find("empower"); em && em->type == JsonVal::Type::ARRAY) {
		emp_arr.arr.reserve(em->arr.size());
		for (const JsonVal &entry : em->arr) {
			emp_arr.arr.push_back(normalize_step_or_empower_entry(entry, false));
		}
	}
	out.obj_set("empower", std::move(emp_arr));
	return out;
}

inline bool normalize_resolved_build_json(const fc::Constants &k, const fc::json::JsonVal &d,
		fc::json::JsonVal &out, std::string &err) {
	using fc::json::JsonVal;
	if (d.type != JsonVal::Type::OBJECT) {
		err = "profile JSON must be an object";
		return false;
	}
	out = JsonVal::make_object();
	if (const JsonVal *rf = d.find("refused")) {
		out.obj_set("refused", *rf);
	}
	auto set_d = [&](const char *key, double v) { out.obj_set(key, JsonVal::make_double(v)); };
	auto set_i = [&](const char *key, int64_t v) { out.obj_set(key, JsonVal::make_int(v)); };
	auto set_b = [&](const char *key, bool v) { out.obj_set(key, JsonVal::make_bool(v)); };

	set_i("realm", static_cast<int64_t>(jnum(d, "realm", 0.0)));
	double m_val = d.find("m") ? jnum(d, "m", 3.273) : jnum(d, "M", 3.273);
	set_d("m", m_val);
	set_d("n_body", jnum(d, "n_body", 1.0883));
	set_d("n_qi", jnum(d, "n_qi", 1.053));
	set_d("crit", jnum(d, "crit", 0.15));
	set_d("crit_mult", jnum(d, "crit_mult", 1.7));
	set_d("evade", jnum(d, "evade", 0.0));
	set_d("acc", jnum(d, "acc", 0.0));
	set_d("body_shield", jnum(d, "body_shield", 0.0));
	set_d("ward_pts", jnum(d, "ward_pts", 448.0));
	set_d("ward_layer", jnum(d, "ward_layer", 1.0));
	set_d("drain", jnum(d, "drain", 0.959));
	set_d("block", jnum(d, "block", 15.0));
	set_d("body_pts", jnum(d, "body_pts", 0.0));
	set_d("body_block", jnum(d, "body_block", 0.0));
	set_d("bs_mult", jnum(d, "bs_mult", 1.0));
	set_d("regen_bonus", jnum(d, "regen_bonus", 0.0));
	set_d("hregen", jnum(d, "hregen", 0.0));
	set_d("healing", jnum(d, "healing", 0.0));
	set_d("cost_red", jnum(d, "cost_red", 0.0));
	set_d("hp_pay", jnum(d, "hp_pay", 0.0));
	set_d("gain_on_hit", jnum(d, "gain_on_hit", 0.0));
	set_d("leech_qi", jnum(d, "leech_qi", 0.0));
	set_d("leech_hp", jnum(d, "leech_hp", 0.0));
	set_d("reserved", jnum(d, "reserved", 0.0));
	set_d("stage_mult", jnum(d, "stage_mult", 1.0));
	set_d("art_speed_pct", jnum(d, "art_speed_pct", 0.0));
	set_d("basic_speed_pct", jnum(d, "basic_speed_pct", 0.0));
	set_d("opening_haste_pct", jnum(d, "opening_haste_pct", 0.0));
	set_d("ward_bill_pct", jnum(d, "ward_bill_pct", 0.0));
	set_i("cleanse_pulse", static_cast<int64_t>(jnum(d, "cleanse_pulse", 0.0)));
	set_d("cleanse_cost", jnum(d, "cleanse_cost", 0.0));
	set_d("cleanse_share", jnum(d, "cleanse_share", 0.0));
	set_d("divine_sense", jnum(d, "divine_sense", 1.0));
	set_d("soul_res", jnum(d, "soul_res", 0.0));
	set_d("x_soul", jnum(d, "x_soul", 0.0));
	set_d("tam_ma", jnum(d, "tam_ma", 0.0));
	set_d("timer_resist", jnum(d, "timer_resist", 0.0));
	set_d("basic_coef_add", jnum(d, "basic_coef_add", 0.0));
	set_b("boss", jbool(d, "boss", false));
	set_b("diagram_always", jbool(d, "diagram_always", false));
	set_b("formation_standing", jbool(d, "formation_standing", false));
	set_d("base_lifespan", jnum(d, "base_lifespan", 0.0));
	set_b("has_batch_ended_listener", jbool(d, "has_batch_ended_listener", false));
	set_i("refusals", static_cast<int64_t>(jnum(d, "refusals", 1.0)));
	set_i("max_art_slots", static_cast<int64_t>(jnum(d, "max_art_slots", 0.0)));

	if (const JsonVal *rv = d.find("resist"); rv && rv->type == JsonVal::Type::OBJECT) {
		out.obj_set("resist", *rv);
	} else {
		out.obj_set("resist", JsonVal::make_object());
	}

	if (const JsonVal *lv = d.find("layers"); lv && lv->type == JsonVal::Type::ARRAY) {
		out.obj_set("layers", *lv);
	} else {
		out.obj_set("layers", JsonVal::make_array());
	}

	// Compute stack_power [2 * nel] and optional stack_dur_pct
	const JsonVal *pur_v = d.find("purity");
	const JsonVal *seff_v = d.find("stack_eff");
	const JsonVal *sdur_v = d.find("stack_dur");
	auto purity_of = [&](const std::string &el) -> double {
		if (!pur_v || pur_v->type != JsonVal::Type::OBJECT) {
			return 0.0;
		}
		return jnum(*pur_v, el.c_str(), 0.0);
	};
	JsonVal sp_arr = JsonVal::make_array();
	sp_arr.arr.reserve(static_cast<size_t>(2 * k.nel));
	const char *kKinds[2] = { "buff", "debuff" };
	for (int ki = 0; ki < 2; ki++) {
		for (int e = 0; e < k.nel; e++) {
			const std::string &el_name = k.el_names[static_cast<size_t>(e)];
			double pur = purity_of(el_name);
			if (e == k.el_water && k.el_ice >= 0) {
				pur += g_state.water_ice_share * purity_of(k.el_names[static_cast<size_t>(k.el_ice)]);
			} else if (e == k.el_ice && k.el_water >= 0) {
				pur += g_state.water_ice_share * purity_of(k.el_names[static_cast<size_t>(k.el_water)]);
			}
			double extra = eval_stack_pct_map(seff_v, el_name, kKinds[ki]);
			double val = (1.0 + g_state.purity_stack_power * pur) * (1.0 + extra / 100.0);
			sp_arr.arr.push_back(JsonVal::make_double(val));
		}
	}
	out.obj_set("stack_power", std::move(sp_arr));

	bool has_sdur = (sdur_v != nullptr && sdur_v->type == JsonVal::Type::OBJECT && !sdur_v->obj.empty());
	set_b("stack_dur_has", has_sdur);
	JsonVal sdp_arr = JsonVal::make_array();
	if (has_sdur) {
		sdp_arr.arr.reserve(static_cast<size_t>(2 * k.nel));
		for (int ki = 0; ki < 2; ki++) {
			for (int e = 0; e < k.nel; e++) {
				const std::string &el_name = k.el_names[static_cast<size_t>(e)];
				sdp_arr.arr.push_back(JsonVal::make_double(eval_stack_pct_map(sdur_v, el_name, kKinds[ki])));
			}
		}
	}
	out.obj_set("stack_dur_pct", std::move(sdp_arr));

	if (const JsonVal *sa = d.find("stack_alias"); sa && sa->type == JsonVal::Type::OBJECT) {
		out.obj_set("stack_alias", *sa);
	} else {
		out.obj_set("stack_alias", JsonVal::make_object());
	}

	// Shields
	JsonVal shields_arr = JsonVal::make_array();
	if (const JsonVal *shv = d.find("shields"); shv && shv->type == JsonVal::Type::ARRAY) {
		for (const auto &s : shv->arr) {
			if (s.type != JsonVal::Type::OBJECT) {
				continue;
			}
			JsonVal so = JsonVal::make_object();
			so.obj_set("size", JsonVal::make_double(jnum(s, "size", 0.0)));
			so.obj_set("standing", JsonVal::make_bool(jbool(s, "standing", false)));
			so.obj_set("pieces", JsonVal::make_int(static_cast<int64_t>(jnum(s, "pieces", 1.0))));
			double fsh = s.find("floor_share") ? jnum(s, "floor_share", 0.0) : jnum(s, "floor", 0.0);
			so.obj_set("floor_share", JsonVal::make_double(fsh));
			if (const JsonVal *st = s.find("stops"); st && st->type == JsonVal::Type::OBJECT) {
				so.obj_set("stops", *st);
			} else {
				so.obj_set("stops", JsonVal::make_object());
			}
			shields_arr.arr.push_back(std::move(so));
		}
	}
	out.obj_set("shields", std::move(shields_arr));

	// Wards
	JsonVal wards_arr = JsonVal::make_array();
	if (const JsonVal *wv = d.find("wards"); wv && wv->type == JsonVal::Type::ARRAY) {
		for (const auto &w : wv->arr) {
			if (w.type != JsonVal::Type::OBJECT) {
				continue;
			}
			JsonVal wo = JsonVal::make_object();
			int mid = 0;
			if (const JsonVal *mv = w.find("model")) {
				if (mv->type == JsonVal::Type::INT || mv->type == JsonVal::Type::DOUBLE) {
					mid = static_cast<int>(WasmJsonValAdapter::as_int(*mv));
				} else {
					std::string ms = WasmJsonValAdapter::as_string(*mv);
					if (ms == "per_hit") mid = 1;
					else if (ms == "reserved") mid = 2;
					else if (ms == "cast") mid = 3;
					else mid = 0;
				}
			}
			wo.obj_set("model", JsonVal::make_int(mid));
			if (const JsonVal *pv = w.find("payload"); pv && pv->type == JsonVal::Type::OBJECT) {
				wo.obj_set("payload", *pv);
			} else {
				wo.obj_set("payload", JsonVal::make_object());
			}
			wo.obj_set("block", JsonVal::make_double(jnum(w, "block", 0.0)));
			wo.obj_set("shield", JsonVal::make_double(jnum(w, "shield", 0.0)));
			wo.obj_set("cost", JsonVal::make_double(jnum(w, "cost", 0.0)));
			wo.obj_set("drain", JsonVal::make_double(jnum(w, "drain", 0.0)));
			wo.obj_set("cooldown", JsonVal::make_double(jnum(w, "cooldown", 5.0)));
			wo.obj_set("up", JsonVal::make_double(jnum(w, "up", 3.0)));
			wo.obj_set("evade", JsonVal::make_double(jnum(w, "evade", 0.0)));
			wards_arr.arr.push_back(std::move(wo));
		}
	}
	out.obj_set("wards", std::move(wards_arr));

	// Arts
	JsonVal arts_arr = JsonVal::make_array();
	if (const JsonVal *av = d.find("arts"); av && av->type == JsonVal::Type::ARRAY) {
		for (const auto &a : av->arr) {
			if (a.type == JsonVal::Type::OBJECT) {
				arts_arr.arr.push_back(normalize_resolved_art(a));
			}
		}
	}
	out.obj_set("arts", std::move(arts_arr));

	JsonVal alt_arts_arr = JsonVal::make_array();
	if (const JsonVal *aav = d.find("alt_arts"); aav && aav->type == JsonVal::Type::ARRAY) {
		for (const auto &a : aav->arr) {
			if (a.type == JsonVal::Type::OBJECT) {
				alt_arts_arr.arr.push_back(normalize_resolved_art(a));
			}
		}
	}
	out.obj_set("alt_arts", std::move(alt_arts_arr));

	// Optional passthrough fields
	if (const JsonVal *cv = d.find("companions"); cv && cv->type == JsonVal::Type::ARRAY) {
		out.obj_set("companions", *cv);
	} else {
		out.obj_set("companions", JsonVal::make_array());
	}
	if (const JsonVal *tg = d.find("tags"); tg && tg->type == JsonVal::Type::ARRAY) {
		out.obj_set("tags", *tg);
	} else {
		out.obj_set("tags", JsonVal::make_array());
	}
	if (const JsonVal *lf = d.find("life"); lf && lf->type == JsonVal::Type::OBJECT) {
		out.obj_set("life", *lf);
	}
	if (const JsonVal *pl = d.find("pill"); pl && pl->type == JsonVal::Type::OBJECT) {
		out.obj_set("pill", *pl);
	}
	if (const JsonVal *mt = d.find("meters"); mt && mt->type == JsonVal::Type::OBJECT) {
		out.obj_set("meters", *mt);
	}
	if (const JsonVal *tl = d.find("tech_layers"); tl && tl->type == JsonVal::Type::OBJECT) {
		out.obj_set("tech_layers", *tl);
	}
	if (const JsonVal *pb = d.find("phu_bao"); pb && pb->type == JsonVal::Type::OBJECT) {
		out.obj_set("phu_bao", *pb);
	}
	if (const JsonVal *fd = d.find("feeds"); fd && fd->type == JsonVal::Type::ARRAY) {
		out.obj_set("feeds", *fd);
	}
	if (const JsonVal *st = d.find("states")) {
		out.obj_set("states", *st);
	}
	if (const JsonVal *ss = d.find("state_start")) {
		out.obj_set("state_start", *ss);
	}
	if (const JsonVal *wc = d.find("weapon_count")) {
		out.obj_set("weapon_count", *wc);
	}
	if (const JsonVal *sc = d.find("sword_count")) {
		out.obj_set("sword_count", *sc);
	}
	if (const JsonVal *isv = d.find("incomplete_sets")) {
		out.obj_set("incomplete_sets", *isv);
	}
	if (const JsonVal *qmb = d.find("qi_max_bonus_pct")) {
		out.obj_set("qi_max_bonus_pct", *qmb);
	}
	if (const JsonVal *uve = d.find("untaught_variant_elem")) {
		out.obj_set("untaught_variant_elem", *uve);
	}
	JsonVal cdef = JsonVal::make_object();
	bool has_cdef = false;
	if (const JsonVal *cd = d.find("counter_def"); cd && cd->type == JsonVal::Type::OBJECT) {
		cdef = *cd;
		has_cdef = true;
	}
	if (const JsonVal *cs = d.find("counters"); cs && cs->type == JsonVal::Type::ARRAY && !cs->arr.empty()) {
		for (const JsonVal &entry : cs->arr) {
			if (entry.type != JsonVal::Type::OBJECT) {
				continue;
			}
			std::string cid = jstr(entry, "id", "");
			if (!cid.empty() && cdef.find(cid) == nullptr) {
				cdef.obj_set(cid, entry);
			}
		}
		has_cdef = true;
	}
	if (has_cdef) {
		out.obj_set("counter_def", std::move(cdef));
	}
	if (const JsonVal *ef = d.find("effects"); ef && ef->type == JsonVal::Type::ARRAY && !ef->arr.empty()) {
		out.obj_set("effects", *ef);
	} else {
		out.obj_set("effects", JsonVal::make_array());
	}
	return true;
}

inline bool load_profile_val(const fc::json::JsonVal &val, fc::Profile &out, std::string &err) {
	if (val.type != fc::json::JsonVal::Type::OBJECT) {
		err = "profile JSON must be an object";
		return false;
	}
	if (is_packed_profile_json(val)) {
		return fc::pack::unpack_profile<WasmJsonValAdapter>(g_state.k, val, out, err);
	}
	fc::json::JsonVal norm;
	if (!normalize_resolved_build_json(g_state.k, val, norm, err)) {
		return false;
	}
	return fc::pack::unpack_profile<WasmJsonValAdapter>(g_state.k, norm, out, err);
}

inline bool load_fighter_json(const char *json_str, bool is_profile, int32_t default_realm,
		fc::Profile &out, std::string &out_name, std::string &err) {
	fc::json::JsonVal root;
	if (!fc::json::parse_json(json_str, root, err)) {
		return false;
	}
	if (root.type != fc::json::JsonVal::Type::OBJECT) {
		err = "fighter JSON must be an object";
		return false;
	}
	out_name = jstr(root, "name", "planner");
	if (is_profile) {
		return load_profile_val(root, out, err);
	}
	// Graceful auto-detect if a pre-resolved profile (having "M"/"m" + "ward_pts") is passed
	if ((root.find("M") != nullptr || root.find("m") != nullptr) && root.find("ward_pts") != nullptr) {
		return load_profile_val(root, out, err);
	}
	if (!g_state.library_loaded) {
		err = "library not initialized (pass combat_library + combat_effects + items_sets to fc_wasm_init)";
		return false;
	}
	if (default_realm >= 0 && default_realm <= g_state.k.max_realm() && root.find("realm") == nullptr) {
		root.obj_set("realm", fc::json::JsonVal::make_int(default_realm));
	}
	return fc::build::compile_build_file<WasmJsonValAdapter>(g_state.k, g_state.lib, root, out, err);
}

// ---------------------------------------------------------------- single-threaded PanelSearch + Formula E
// Exact match to native/fight_core/src/rating_batch.hpp and src/gameplay/combat/ranking/rating_ladder.gd,
// with zero <thread>/<mutex> dependencies for single-threaded WASM.

inline uint32_t wasm_fnv1a_32(const char *data, size_t len) {
	uint32_t h = 2166136261u;
	for (size_t i = 0; i < len; i++) {
		h = (h ^ static_cast<uint32_t>(static_cast<uint8_t>(data[i]))) * 16777619u;
	}
	return h;
}

inline int64_t wasm_panel_probe_base_seed(int64_t game_seed, int64_t season, const std::string &fid, int realm, int k) {
	std::string key;
	key.reserve(48 + fid.size());
	key += "rankp:";
	key += std::to_string(game_seed);
	key += ':';
	key += std::to_string(season);
	key += ':';
	key += fid;
	key += ':';
	key += std::to_string(realm);
	key += ':';
	key += std::to_string(k);
	return static_cast<int64_t>(wasm_fnv1a_32(key.data(), key.size()));
}

inline double wasm_fight_score(const fc::Result &res, bool as_a) {
	if (res.timed_out || res.ending == 2) {
		return 0.5;
	}
	if (res.winner == 0) {
		return as_a ? 1.0 : 0.0;
	}
	if (res.winner == 1) {
		return as_a ? 0.0 : 1.0;
	}
	return 0.5;
}

inline fc::Profile wasm_scale_profile_rung(const fc::Profile &base, double g) {
	fc::Profile out = base;
	out.stage_mult *= g;
	out.n_body *= g;
	out.n_qi *= g;
	out.block /= g;
	out.body_block /= g;
	return out;
}

inline double wasm_expected_score(double ra, double rb) {
	return 1.0 / (1.0 + std::pow(10.0, (rb - ra) / 400.0));
}

struct WasmPanelProbe {
	int k = 0;
	int fights = 0;
	double score = 0.0;
};

inline double wasm_solve_base(const std::vector<WasmPanelProbe> &probes, double start_rating,
		const std::vector<double> &ladder_row, int k_min, double prior) {
	constexpr int BISECT_STEPS = 60;
	double lo = ladder_row.front() - 2000.0;
	double hi = ladder_row.back() + 2000.0;
	double want = prior * 0.5;
	for (const WasmPanelProbe &p : probes) {
		want += p.score;
	}
	for (int i = 0; i < BISECT_STEPS; i++) {
		const double mid = (lo + hi) / 2.0;
		double got = prior * wasm_expected_score(mid, start_rating);
		for (const WasmPanelProbe &p : probes) {
			got += static_cast<double>(p.fights)
					* wasm_expected_score(mid, ladder_row[static_cast<size_t>(p.k - k_min)]);
		}
		if (got < want) {
			lo = mid;
		} else {
			hi = mid;
		}
	}
	return (lo + hi) / 2.0;
}

struct WasmPanelWalk {
	enum Phase { PHASE_INIT = 0, PHASE_STEP = 1, PHASE_BISECT = 2, PHASE_DONE = 3 };
	Phase phase = PHASE_INIT;
	int k_min = 0;
	int k_max = 0;
	int step = 64;
	int bracket_stop = 1;
	int fights = 8;
	int cur_k = 0;
	bool has_win = false;
	bool has_loss = false;
	int last_win = 0;
	int last_loss = 0;

	void init(int p_k_min, int p_k_max, int p_start_k, int p_step, int p_bracket_stop, int p_fights) {
		phase = PHASE_INIT;
		k_min = p_k_min;
		k_max = p_k_max;
		step = p_step;
		bracket_stop = p_bracket_stop;
		fights = p_fights;
		cur_k = p_start_k;
		has_win = false;
		has_loss = false;
		last_win = 0;
		last_loss = 0;
	}

	bool done() const { return phase == PHASE_DONE; }

	int clamp_k(int v) const {
		if (v < k_min) return k_min;
		if (v > k_max) return k_max;
		return v;
	}

	void enter_bisect() {
		if (has_win && has_loss && last_loss > last_win && (last_loss - last_win > bracket_stop)) {
			phase = PHASE_BISECT;
			cur_k = static_cast<int>(std::floor(static_cast<double>(last_win + last_loss) / 2.0));
		} else {
			phase = PHASE_DONE;
		}
	}

	void advance(double score) {
		const bool won = score > (static_cast<double>(fights) / 2.0);
		if (phase == PHASE_INIT) {
			if (won) {
				has_win = true;
				last_win = cur_k;
			} else {
				has_loss = true;
				last_loss = cur_k;
			}
			phase = PHASE_STEP;
			const int nk = clamp_k(cur_k + (won ? step : -step));
			if (nk == cur_k) {
				enter_bisect();
			} else {
				cur_k = nk;
			}
			return;
		}
		if (phase == PHASE_STEP) {
			if (won) {
				if (!has_win || cur_k > last_win) {
					has_win = true;
					last_win = cur_k;
				}
			} else {
				if (!has_loss || cur_k < last_loss) {
					has_loss = true;
					last_loss = cur_k;
				}
			}
			if ((has_win && has_loss && last_loss > last_win) || cur_k == k_min || cur_k == k_max) {
				enter_bisect();
				return;
			}
			step *= 2;
			const int nk = clamp_k(cur_k + (won ? step : -step));
			if (nk == cur_k) {
				enter_bisect();
			} else {
				cur_k = nk;
			}
			return;
		}
		if (phase == PHASE_BISECT) {
			if (won) {
				last_win = cur_k;
			} else {
				last_loss = cur_k;
			}
			if (last_loss - last_win > bracket_stop) {
				cur_k = static_cast<int>(std::floor(static_cast<double>(last_win + last_loss) / 2.0));
			} else {
				phase = PHASE_DONE;
			}
		}
	}
};

// Exact match to RatingLadder.round_3sf() and RatingLadder.power_number() (Formulas E).
inline double wasm_round_3sf(double x) {
	if (x <= 0.0 || !std::isfinite(x)) {
		return 0.0;
	}
	int e = static_cast<int>(std::floor(std::log10(x)));
	double scale = std::pow(10.0, static_cast<double>(e - 2));
	return std::round(x / scale) * scale;
}

inline int64_t wasm_formula_e_power_number(double rating, const std::vector<double> &anchors,
		const std::vector<double> &power_base) {
	const int n = static_cast<int>(anchors.size());
	if (n < 2 || power_base.size() < static_cast<size_t>(n)) {
		return 1;
	}
	int rs = 0;
	int hi = n - 2;
	for (int r = hi; r >= 0; r--) {
		if (anchors[static_cast<size_t>(r)] <= rating) {
			rs = r;
			break;
		}
	}
	double denom = anchors[static_cast<size_t>(rs + 1)] - anchors[static_cast<size_t>(rs)];
	if (std::abs(denom) < 1e-12) {
		return 1;
	}
	double raw = power_base[static_cast<size_t>(rs)]
			* std::pow(10.0, (rating - anchors[static_cast<size_t>(rs)]) / denom);
	int64_t rounded = static_cast<int64_t>(std::llround(wasm_round_3sf(raw)));
	return rounded < 1 ? 1 : rounded;
}

// Single-fight JSON writer (matching fight_c_internal.hpp for exact parity checks).
inline void write_log_row_wasm(fc::json::JsonWriter &w, const fc::LogRow &r) {
	static const char *kKinds[] = {
		"pulse", "art", "hit", "tick", "qi_tick", "stacks", "status", "soul", "cleanse", "effect", "bank", "cull",
		"down", "reflect", "return", "escape", "step", "empower", "feed", "movement", "meter", "tal_ward", "pb_start",
		"pb_interrupt", "fatigue", "evade", "rhythm", "miss"
	};
	w.begin_arr();
	int kind_idx = (r.kind >= 0 && r.kind < static_cast<int>(sizeof(kKinds) / sizeof(kKinds[0]))) ? r.kind : 0;
	w.val_str(kKinds[kind_idx]);
	w.val_int(r.t);
	w.val_char(r.side);
	switch (r.kind) {
		case fc::LK_HIT:
		case fc::LK_EVADE:
		case fc::LK_MISS:
			w.val_str(r.hit_kind);
			w.val_str(r.name);
			break;
		case fc::LK_STACKS:
		case fc::LK_STATUS:
			w.val_char(r.other);
			w.val_str(r.name);
			break;
		case fc::LK_ART:
		case fc::LK_TICK:
		case fc::LK_QI_TICK:
		case fc::LK_SOUL:
		case fc::LK_EFFECT:
		case fc::LK_BANK:
		case fc::LK_DOWN:
		case fc::LK_ESCAPE:
		case fc::LK_STEP:
		case fc::LK_EMPOWER:
		case fc::LK_FEED:
		case fc::LK_MOVEMENT:
		case fc::LK_METER:
		case fc::LK_TAL_WARD:
		case fc::LK_PB_START:
		case fc::LK_PB_INTERRUPT:
		case fc::LK_RHYTHM:
			w.val_str(r.name);
			break;
		default:
			break;
	}
	for (int i = 0; i < r.nv; i++) {
		w.val_double(r.v[i]);
	}
	w.end_arr();
}

inline void write_side_art_miss_summary_wasm(fc::json::JsonWriter &w, const fc::Side &s) {
	w.begin_obj();
	if (!s.art_misses.empty()) {
		std::vector<std::string> art_keys;
		art_keys.reserve(s.art_misses.size());
		for (const auto &kv : s.art_misses) {
			art_keys.push_back(kv.first);
		}
		std::sort(art_keys.begin(), art_keys.end());
		for (const std::string &ak : art_keys) {
			const fc::Side::ArtMissEntry &ent = s.art_misses.at(ak);
			w.key(ak);
			w.begin_obj();
			w.kv_int("first_t_ms", ent.first_t_ms);
			w.kv_str("first_reason", ent.first_reason);
			w.key("by_reason");
			w.begin_obj();
			std::vector<std::string> r_keys;
			r_keys.reserve(ent.by_reason.size());
			for (const auto &rkv : ent.by_reason) {
				r_keys.push_back(rkv.first);
			}
			std::sort(r_keys.begin(), r_keys.end());
			for (const std::string &rk : r_keys) {
				w.kv_int(rk.c_str(), ent.by_reason.at(rk));
			}
			w.end_obj();
			w.end_obj();
		}
	}
	w.end_obj();
}

inline void write_side_end_wasm(fc::json::JsonWriter &w, fc::Fight &f, fc::Side &s) {
	w.begin_obj();
	w.kv_double("hp", s.hp);
	w.kv_double("hp_max", s.hp_max);
	w.kv_double("qi", s.qi);
	w.kv_double("qi_max", f.qi_max(s));
	w.kv_double("qi_base", s.qi_base);
	w.kv_double("dealt", s.dealt);
	w.kv_double("spent", s.spent);
	w.kv_double("fat", s.fat);
	w.kv_double("healed", s.healed);
	w.kv_double("ward_paid", s.ward_paid);
	w.kv_int("dry_at_ms", s.dry_at_ms);
	w.key("dry_at");
	if (s.dry_at_ms < 0) {
		w.val_null();
	} else {
		w.val_double(static_cast<double>(s.dry_at_ms) / 1000.0);
	}
	w.key("fired");
	w.begin_arr();
	for (int fv : s.fired) {
		w.val_int(fv);
	}
	w.end_arr();
	w.kv_bool("down", s.down);
	w.kv_bool("fled", s.fled);
	w.kv_bool("crossed", s.crossed);
	w.end_obj();
}

} // namespace

extern "C" {

FC_WASM_EXPORT int32_t fc_wasm_version(void) {
	return FC_WASM_API_VERSION;
}

FC_WASM_EXPORT const char *fc_wasm_last_error(void) {
	return g_state.last_error.c_str();
}

FC_WASM_EXPORT void *fc_wasm_alloc(size_t n) {
	return std::malloc(n);
}

FC_WASM_EXPORT void fc_wasm_free(void *p) {
	std::free(p);
}

FC_WASM_EXPORT void fc_wasm_free_str(char *s) {
	std::free(s);
}

FC_WASM_EXPORT int32_t fc_wasm_init(const char *constants_json, const char *library_json) {
	clear_last_error();
	g_state.constants_loaded = false;
	g_state.library_loaded = false;

	if (constants_json == nullptr || constants_json[0] == '\0') {
		set_last_error("constants_json is null or empty");
		return -1;
	}

	fc::json::JsonVal raw_const;
	std::string err;
	if (!fc::json::parse_json(constants_json, raw_const, err)) {
		set_last_error("constants_json: " + err);
		return -1;
	}
	if (raw_const.type != fc::json::JsonVal::Type::OBJECT) {
		set_last_error("constants_json must be a JSON object");
		return -1;
	}

	bool was_raw_engine = is_raw_combat_engine_json(raw_const);
	fc::json::JsonVal packed_const;
	const fc::json::JsonVal *const_to_unpack = &raw_const;
	if (was_raw_engine) {
		if (!normalize_raw_combat_engine_json(raw_const, packed_const, err)) {
			set_last_error("constants_json normalize: " + err);
			return -1;
		}
		const_to_unpack = &packed_const;
		if (const fc::json::JsonVal *kv = raw_const.find("K"); kv && kv->type == fc::json::JsonVal::Type::OBJECT) {
			g_state.purity_stack_power = jnum(*kv, "purity_stack_power", 0.002);
			g_state.water_ice_share = jnum(*kv, "water_ice_share", 0.5);
		}
	} else {
		g_state.purity_stack_power = jnum(raw_const, "purity_stack_power", 0.002);
		g_state.water_ice_share = jnum(raw_const, "water_ice_share", 0.5);
	}

	fc::Constants k_new;
	if (!fc::pack::unpack_constants<WasmJsonValAdapter>(*const_to_unpack, k_new, err)) {
		set_last_error("unpack_constants: " + err);
		return -1;
	}
	g_state.k = std::move(k_new);
	g_state.constants_loaded = true;

	// Optional library packing (combat_library + combat_effects + items_sets + combat_engine)
	if (library_json != nullptr && library_json[0] != '\0') {
		fc::json::JsonVal lib_val;
		if (!fc::json::parse_json(library_json, lib_val, err)) {
			set_last_error("library_json: " + err);
			return -1;
		}
		if (lib_val.type == fc::json::JsonVal::Type::OBJECT && !lib_val.obj.empty()) {
			if (lib_val.find("combat_engine") == nullptr && was_raw_engine) {
				lib_val.obj_set("combat_engine", std::move(raw_const));
			}
			fc::build::LibraryData lib_new;
			if (!fc::build::unpack_library<WasmJsonValAdapter>(g_state.k, lib_val, lib_new, err)) {
				set_last_error("unpack_library: " + err);
				return -1;
			}
			g_state.purity_stack_power = lib_new.purity_stack_power;
			g_state.water_ice_share = lib_new.water_ice_share;
			g_state.lib = std::move(lib_new);
			g_state.library_loaded = true;
		}
	}

	return 0;
}

FC_WASM_EXPORT char *fc_wasm_benchmark_build(
		const char *build_file_json,
		const char *target_profile_or_build_json,
		int32_t target_is_profile,
		int32_t realm,
		int32_t n_fights,
		double seed0) {
	clear_last_error();
	if (!g_state.constants_loaded) {
		return make_error_json("engine not initialized; call fc_wasm_init first");
	}
	if (build_file_json == nullptr || target_profile_or_build_json == nullptr) {
		return make_error_json("build_file_json and target_profile_or_build_json are required");
	}
	if (n_fights < 1) {
		return make_error_json("n_fights must be >= 1");
	}

	const auto t0 = std::chrono::steady_clock::now();

	fc::Profile prof_a;
	fc::Profile prof_b;
	std::string name_a, name_b, err;
	if (!load_fighter_json(build_file_json, false, realm, prof_a, name_a, err)) {
		return make_error_json("compile build A failed: " + err);
	}
	if (!load_fighter_json(target_profile_or_build_json, target_is_profile != 0, realm, prof_b, name_b, err)) {
		return make_error_json("load target B failed: " + err);
	}

	fc::FightOptions opt;
	opt.fixed_order = false;
	opt.log_enabled = false;
	opt.track_telemetry = false;

	const int64_t base_seed = static_cast<int64_t>(seed0);
	int32_t wins = 0;
	int32_t losses = 0;
	int32_t draws = 0;
	int32_t timeouts = 0;
	int32_t flights = 0;
	int32_t dry_count = 0;
	double sum_dps = 0.0;
	double sum_taken_dps = 0.0;
	double sum_t_sec = 0.0;
	double sum_hp_left_share = 0.0;
	double sum_dry_at_sec = 0.0;
	double sum_healed_ps = 0.0;
	double sum_ward_paid_ps = 0.0;

	fc::Fight f(g_state.k);
	for (int32_t i = 0; i < n_fights; i++) {
		const bool swapped = ((i & 1) != 0);
		if (swapped) {
			f.init(prof_b, prof_a, base_seed + static_cast<int64_t>(i), opt);
		} else {
			f.init(prof_a, prof_b, base_seed + static_cast<int64_t>(i), opt);
		}
		const fc::Result res = f.run();
		if (res.ending == 2) {
			flights++;
		} else if (res.timed_out) {
			timeouts++;
		} else if (res.winner == 0) {
			if (swapped) losses++;
			else wins++;
		} else if (res.winner == 1) {
			if (swapped) wins++;
			else losses++;
		} else {
			draws++;
		}

		const double t_sec = static_cast<double>(res.t_ms) / 1000.0;
		const double denom_t = std::max(0.1, t_sec);
		const fc::Side &sa = swapped ? f.b : f.a;
		const fc::Side &sb = swapped ? f.a : f.b;

		sum_t_sec += t_sec;
		sum_dps += sa.dealt / denom_t;
		sum_taken_dps += sb.dealt / denom_t;
		if (sa.hp_max > 0.0) {
			sum_hp_left_share += std::max(0.0, sa.hp) / sa.hp_max;
		}
		if (sa.dry_at_ms >= 0) {
			dry_count++;
			sum_dry_at_sec += static_cast<double>(sa.dry_at_ms) / 1000.0;
		}
		sum_healed_ps += sa.healed / denom_t;
		sum_ward_paid_ps += sa.ward_paid / denom_t;
	}

	const auto t1 = std::chrono::steady_clock::now();
	const double elapsed_ms = std::chrono::duration<double, std::milli>(t1 - t0).count();
	const double inv_n = 1.0 / static_cast<double>(n_fights);
	const double win_rate = (static_cast<double>(wins) + 0.5 * static_cast<double>(draws + timeouts + flights)) * inv_n;
	const double raw_win_rate = static_cast<double>(wins) * inv_n;
	const double avg_hp_left_share = sum_hp_left_share * inv_n;

	fc::json::JsonWriter w(512);
	w.begin_obj();
	w.kv_bool("ok", true);
	w.kv_str("error", "");
	w.kv_int("n_fights", n_fights);
	w.kv_int("wins", wins);
	w.kv_int("losses", losses);
	w.kv_int("draws", draws);
	w.kv_int("timeouts", timeouts);
	w.kv_int("flights", flights);
	w.kv_double("win_rate", win_rate);
	w.kv_double("raw_win_rate", raw_win_rate);
	w.kv_double("avg_dps", sum_dps * inv_n);
	w.kv_double("avg_taken_dps", sum_taken_dps * inv_n);
	w.kv_double("avg_t_sec", sum_t_sec * inv_n);
	w.kv_double("avg_hp_left_pct", avg_hp_left_share * 100.0);
	w.kv_double("avg_hp_left_share", avg_hp_left_share);
	w.key("avg_dry_at_sec");
	if (dry_count > 0) {
		w.val_double(sum_dry_at_sec / static_cast<double>(dry_count));
	} else {
		w.val_null();
	}
	w.kv_double("dry_rate", static_cast<double>(dry_count) * inv_n);
	w.kv_double("avg_healed_ps", sum_healed_ps * inv_n);
	w.kv_double("avg_ward_paid_ps", sum_ward_paid_ps * inv_n);
	w.kv_double("elapsed_ms", elapsed_ms);
	w.end_obj();
	return dup_str(w.buf);
}

FC_WASM_EXPORT char *fc_wasm_rate_build(
		const char *build_file_json,
		const char *ladder_json,
		int32_t realm,
		int32_t n_probe,
		double seed0) {
	clear_last_error();
	if (!g_state.constants_loaded) {
		return make_error_json("engine not initialized; call fc_wasm_init first");
	}
	if (build_file_json == nullptr || ladder_json == nullptr) {
		return make_error_json("build_file_json and ladder_json are required");
	}

	const auto t0 = std::chrono::steady_clock::now();

	fc::Profile prof;
	std::string fid, err;
	if (!load_fighter_json(build_file_json, false, realm, prof, fid, err)) {
		return make_error_json("compile build failed: " + err);
	}
	const int max_r = g_state.k.max_realm();
	const int use_realm = (realm >= 0 && realm <= max_r) ? realm : prof.realm;
	if (use_realm < 0 || use_realm > max_r) {
		return make_error_json("realm out of range");
	}

	fc::json::JsonVal lad_root;
	if (!fc::json::parse_json(ladder_json, lad_root, err)) {
		return make_error_json("ladder_json parse error: " + err);
	}
	if (lad_root.type != fc::json::JsonVal::Type::OBJECT) {
		return make_error_json("ladder_json must be a JSON object");
	}

	// Read anchors
	std::vector<double> anchors;
	if (const fc::json::JsonVal *av = lad_root.find("anchors"); av && av->type == fc::json::JsonVal::Type::ARRAY) {
		for (const auto &e : av->arr) {
			anchors.push_back(WasmJsonValAdapter::as_double(e));
		}
	}
	if (anchors.size() < 2) {
		return make_error_json("ladder_json missing anchors array");
	}

	// Read power_base (defaults to canonical [100, 1000, 10000, 100000, 1000000])
	std::vector<double> power_base;
	if (const fc::json::JsonVal *pbv = lad_root.find("power_base"); pbv && pbv->type == fc::json::JsonVal::Type::ARRAY) {
		for (const auto &e : pbv->arr) {
			power_base.push_back(WasmJsonValAdapter::as_double(e));
		}
	} else {
		power_base = { 100.0, 1000.0, 10000.0, 100000.0, 1000000.0 };
	}

	// Read ladder row for use_realm (supports either "ladder": [...] or "ladders": [[...], ...])
	std::vector<double> ladder_row;
	const fc::json::JsonVal *row_v = lad_root.find("ladder");
	if (row_v == nullptr) {
		const fc::json::JsonVal *all_lads = lad_root.find("ladders");
		if (all_lads && all_lads->type == fc::json::JsonVal::Type::ARRAY
				&& static_cast<size_t>(use_realm) < all_lads->arr.size()) {
			row_v = &all_lads->arr[static_cast<size_t>(use_realm)];
		}
	}
	if (row_v == nullptr || row_v->type != fc::json::JsonVal::Type::ARRAY || row_v->arr.empty()) {
		return make_error_json("ladder_json missing ladder row for realm");
	}
	ladder_row.reserve(row_v->arr.size());
	for (const auto &e : row_v->arr) {
		ladder_row.push_back(WasmJsonValAdapter::as_double(e));
	}

	int k_max = static_cast<int>(jnum(lad_root, "k_max", -1.0));
	if (k_max < 0) {
		k_max = static_cast<int>((ladder_row.size() - 1) / 2);
	}
	const int k_min = static_cast<int>(jnum(lad_root, "k_min", static_cast<double>(-k_max)));
	if (k_min > k_max || ladder_row.size() != static_cast<size_t>(k_max - k_min + 1)) {
		return make_error_json("ladder row length does not match k_max - k_min + 1");
	}
	const int rung_div = static_cast<int>(jnum(lad_root, "rung_div", 32.0));
	const int cold_step = static_cast<int>(jnum(lad_root, "cold_step", 64.0));
	const int bracket_stop = static_cast<int>(jnum(lad_root, "bracket_stop", 1.0));
	const double prior_games = jnum(lad_root, "prior_games", 1.0);
	const int start_k = std::max(k_min, std::min(k_max, static_cast<int>(jnum(lad_root, "start_k", 0.0))));
	const int fights_per_probe = (n_probe > 0) ? n_probe : static_cast<int>(jnum(lad_root, "probe_fights", 8.0));
	if (rung_div < 1 || cold_step < 1 || bracket_stop < 1 || fights_per_probe < 1) {
		return make_error_json("invalid ladder knobs (rung_div, cold_step, bracket_stop, n_probe must be >= 1)");
	}

	// Read typical fighter base profile for use_realm
	const fc::json::JsonVal *typ_v = lad_root.find("typical_profile");
	if (typ_v == nullptr) {
		const fc::json::JsonVal *typ_arr = lad_root.find("typical");
		if (typ_arr == nullptr) {
			if (const fc::json::JsonVal *fighters = lad_root.find("fighters");
					fighters && fighters->type == fc::json::JsonVal::Type::OBJECT) {
				typ_arr = fighters->find("typical");
			}
		}
		if (typ_arr && typ_arr->type == fc::json::JsonVal::Type::ARRAY
				&& static_cast<size_t>(use_realm) < typ_arr->arr.size()) {
			typ_v = &typ_arr->arr[static_cast<size_t>(use_realm)];
		}
	}
	if (typ_v == nullptr || typ_v->type != fc::json::JsonVal::Type::OBJECT) {
		return make_error_json("ladder_json missing typical_profile or typical[realm]");
	}

	fc::Profile typical_base;
	if (!load_profile_val(*typ_v, typical_base, err)) {
		return make_error_json("load typical profile failed: " + err);
	}

	// Run exact single-threaded PanelSearch walk, scaling only probed rungs on demand.
	WasmPanelWalk walk;
	walk.init(k_min, k_max, start_k, cold_step, bracket_stop, fights_per_probe);

	std::unordered_map<int, int> counts;
	std::vector<WasmPanelProbe> probes;
	probes.reserve(16);

	fc::Fight f(g_state.k);
	fc::FightOptions opt;
	opt.fixed_order = false;
	opt.log_enabled = false;
	opt.track_telemetry = false;

	const int64_t game_seed = static_cast<int64_t>(seed0);
	const double denom = 2.0 * static_cast<double>(rung_div);
	int total_fights = 0;

	while (!walk.done()) {
		const int rk = walk.cur_k;
		const double g = std::pow(2.0, static_cast<double>(rk) / denom);
		const fc::Profile rung = wasm_scale_profile_rung(typical_base, g);
		const int64_t base_seed = wasm_panel_probe_base_seed(game_seed, 0, fid, use_realm, rk);
		int &cnt = counts[rk];
		const int idx0 = cnt;
		double s = 0.0;
		for (int i = 0; i < fights_per_probe; i++) {
			const bool as_a = ((i & 1) == 0);
			if (as_a) {
				f.init(prof, rung, base_seed + static_cast<int64_t>(idx0 + i), opt);
			} else {
				f.init(rung, prof, base_seed + static_cast<int64_t>(idx0 + i), opt);
			}
			const fc::Result res = f.run();
			s += wasm_fight_score(res, as_a);
		}
		cnt = idx0 + fights_per_probe;
		probes.push_back(WasmPanelProbe{ rk, fights_per_probe, s });
		total_fights += fights_per_probe;
		walk.advance(s);
	}

	const double start_rating = ladder_row[static_cast<size_t>(start_k - k_min)];
	const double rating = wasm_solve_base(probes, start_rating, ladder_row, k_min, prior_games);
	const int64_t power_number = wasm_formula_e_power_number(rating, anchors, power_base);

	const auto t1 = std::chrono::steady_clock::now();
	const double elapsed_ms = std::chrono::duration<double, std::milli>(t1 - t0).count();

	fc::json::JsonWriter w(1024);
	w.begin_obj();
	w.kv_bool("ok", true);
	w.kv_str("error", "");
	w.kv_int("realm", use_realm);
	w.kv_double("rating", rating);
	w.kv_int("power_number", power_number);
	w.kv_int("fights", total_fights);
	w.key("probes");
	w.begin_arr();
	for (const WasmPanelProbe &pr : probes) {
		w.begin_arr();
		w.val_int(pr.k);
		w.val_int(pr.fights);
		w.val_double(pr.score);
		w.end_arr();
	}
	w.end_arr();
	w.kv_double("elapsed_ms", elapsed_ms);
	w.end_obj();
	return dup_str(w.buf);
}

// Single-fight runner for bit-exact parity testing and diagnostics.
// flags bit 0 (1): include full combat log ("plog").
FC_WASM_EXPORT char *fc_wasm_run_fight(
		const char *a_json,
		int32_t a_is_profile,
		const char *b_json,
		int32_t b_is_profile,
		double seed,
		int32_t fixed_order,
		const char *setup_json,
		int32_t flags) {
	clear_last_error();
	if (!g_state.constants_loaded) {
		return make_error_json("engine not initialized; call fc_wasm_init first");
	}
	if (a_json == nullptr || b_json == nullptr) {
		return make_error_json("a_json and b_json are required");
	}

	fc::Profile pa, pb;
	std::string na, nb, err;
	if (!load_fighter_json(a_json, a_is_profile != 0, -1, pa, na, err)) {
		return make_error_json("load A failed: " + err);
	}
	if (!load_fighter_json(b_json, b_is_profile != 0, -1, pb, nb, err)) {
		return make_error_json("load B failed: " + err);
	}

	fc::FightOptions opt;
	opt.fixed_order = (fixed_order != 0);
	opt.log_enabled = ((flags & 1) != 0);
	opt.track_telemetry = false;
	if (setup_json != nullptr && setup_json[0] != '\0') {
		fc::json::JsonVal sv;
		if (!fc::json::parse_json(setup_json, sv, err)) {
			return make_error_json("setup_json: " + err);
		}
		if (sv.type == fc::json::JsonVal::Type::OBJECT) {
			opt.setup = fc::pack::unpack_setup<WasmJsonValAdapter>(g_state.k, sv);
		} else if (sv.type != fc::json::JsonVal::Type::NIL) {
			return make_error_json("setup_json must be a JSON object or null");
		}
	}

	fc::Fight f(pa, pb, g_state.k, static_cast<int64_t>(seed), opt);
	const fc::Result res = f.run();

	const char *win_str = "draw";
	if (res.ending == 2) win_str = "flight";
	else if (res.timed_out) win_str = "time";
	else if (res.winner == 0) win_str = "A";
	else if (res.winner == 1) win_str = "B";

	fc::json::JsonWriter w(4096);
	w.begin_obj();
	w.kv_bool("ok", true);
	w.kv_str("error", "");
	w.kv_int("winner", res.winner);
	w.kv_str("win", win_str);
	w.kv_int("ending", res.ending);
	w.kv_bool("timed_out", res.timed_out);
	w.kv_int("fled_side", res.fled_side);
	w.kv_int("deciding_layer", res.deciding_layer);
	w.kv_int("t_ms", res.t_ms);
	w.kv_double("seconds", static_cast<double>(res.t_ms) / 1000.0);
	w.key("a_end");
	write_side_end_wasm(w, f, f.a);
	w.key("b_end");
	write_side_end_wasm(w, f, f.b);
	if ((flags & 1) != 0) {
		w.key("plog");
		w.begin_arr();
		for (const fc::LogRow &r : res.log) {
			write_log_row_wasm(w, r);
		}
		w.end_arr();
		w.key("art_miss_summary");
		w.begin_obj();
		w.key("A");
		write_side_art_miss_summary_wasm(w, f.a);
		w.key("B");
		write_side_art_miss_summary_wasm(w, f.b);
		w.end_obj();
	}
	w.end_obj();
	return dup_str(w.buf);
}

} // extern "C"
