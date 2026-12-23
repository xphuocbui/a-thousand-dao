#include "fight_core.h"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/error_macros.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/rid.hpp>

#include <algorithm>
#include <cmath>
#include <string>
#include <string_view>
#include <unordered_map>
#include <vector>

using namespace godot;

namespace {

// Read-only key cache populated once in initialize_fight_core() and cleared in uninitialize_fight_core().
// Lock-free lookups for all known ASCII keys, avoiding per-call String::utf8() and Variant allocations.
std::unordered_map<std::string_view, Variant> g_godot_key_cache;

// Module-owned persistent worker pool and fighter registry: stored as shared_ptr under g_runtime_mtx
// and returned by value so concurrent callers hold ownership safely across uninitialize_fight_core() teardown.
std::mutex g_runtime_mtx;
std::shared_ptr<fc::BatchThreadPool> g_batch_pool;
std::shared_ptr<fc::FighterRegistry> g_fighter_registry;
bool g_runtime_shutdown = false;

inline String to_godot_utf8(const std::string &s) {
	return String::utf8(s.c_str(), static_cast<int64_t>(s.size()));
}

inline std::string from_godot_utf8(const String &s) {
	CharString cs = s.utf8();
	return std::string(cs.get_data(), static_cast<size_t>(cs.length()));
}

inline bool lookup_dict_fast(const Dictionary &dd, const char *key, Variant &out) {
	const Variant sentinel{ RID() };
	auto it = g_godot_key_cache.find(std::string_view(key));
	Variant v = (it != g_godot_key_cache.end())
			? dd.get(it->second, sentinel)
			: dd.get(Variant(String::utf8(key)), sentinel);
	if (v.get_type() == Variant::RID) {
		return false;
	}
	out = std::move(v);
	return true;
}

// Thin Godot Variant adapter for the Godot-free pack_common.hpp and build_compiler.hpp unpackers.
struct GodotValAdapter {
	using Val = Variant;

	static bool is_nil(const Val &v) {
		return v.get_type() == Variant::NIL;
	}

	static bool is_bool(const Val &v) {
		return v.get_type() == Variant::BOOL;
	}

	static bool is_dict(const Val &v) {
		return v.get_type() == Variant::DICTIONARY;
	}

	static bool is_array(const Val &v) {
		Variant::Type t = v.get_type();
		return t == Variant::ARRAY || t == Variant::PACKED_FLOAT64_ARRAY || t == Variant::PACKED_STRING_ARRAY
				|| t == Variant::PACKED_INT32_ARRAY || t == Variant::PACKED_INT64_ARRAY;
	}

	static bool is_string(const Val &v) {
		Variant::Type t = v.get_type();
		return t == Variant::STRING || t == Variant::STRING_NAME;
	}

	static bool is_number(const Val &v) {
		Variant::Type t = v.get_type();
		return t == Variant::FLOAT || t == Variant::INT;
	}

	static bool is_empty(const Val &v) {
		Variant::Type t = v.get_type();
		if (t == Variant::DICTIONARY) {
			return Dictionary(v).is_empty();
		}
		if (t == Variant::ARRAY) {
			return Array(v).is_empty();
		}
		if (t == Variant::PACKED_FLOAT64_ARRAY) {
			return PackedFloat64Array(v).is_empty();
		}
		if (t == Variant::PACKED_STRING_ARRAY) {
			return PackedStringArray(v).is_empty();
		}
		if (t == Variant::PACKED_INT32_ARRAY) {
			return PackedInt32Array(v).is_empty();
		}
		if (t == Variant::PACKED_INT64_ARRAY) {
			return PackedInt64Array(v).is_empty();
		}
		return true;
	}

	static bool try_get(const Val &d, const char *key, Val &out) {
		if (d.get_type() != Variant::DICTIONARY) {
			return false;
		}
		return lookup_dict_fast(Dictionary(d), key, out);
	}

	static bool has(const Val &d, const char *key) {
		if (d.get_type() != Variant::DICTIONARY) {
			return false;
		}
		Dictionary dd = d;
		auto it = g_godot_key_cache.find(std::string_view(key));
		if (it != g_godot_key_cache.end()) {
			return dd.has(it->second);
		}
		return dd.has(String::utf8(key));
	}

	static Val get(const Val &d, const char *key) {
		Val out;
		if (try_get(d, key, out)) {
			return out;
		}
		return Variant();
	}

	static double as_double(const Val &v) {
		return static_cast<double>(v);
	}

	static int64_t as_int(const Val &v) {
		return static_cast<int64_t>(v);
	}

	static bool as_bool(const Val &v) {
		return static_cast<bool>(v);
	}

	static std::string as_string(const Val &v) {
		return from_godot_utf8(String(v));
	}

	template <typename Fn>
	static void for_each_key(const Val &d, Fn &&fn) {
		if (d.get_type() != Variant::DICTIONARY) {
			return;
		}
		const Dictionary dd = d;
		const Array keys = dd.keys();
		const Array vals = dd.values();
		const int n = keys.size();
		for (int i = 0; i < n; i++) {
			std::string ks = from_godot_utf8(String(keys[i]));
			if (!fn(ks, vals[i])) {
				break;
			}
		}
	}

	template <typename Fn>
	static void for_each_elem(const Val &a, Fn &&fn) {
		Variant::Type t = a.get_type();
		if (t == Variant::ARRAY) {
			// Keep Array/Packed*Array const so operator[] uses *_operator_index_const:
			// in Godot 4.7.1, non-const Array::operator[] mutates _p->read_only on frozen
			// Arrays (data race under concurrent threads), and non-const Packed*Array::operator[] triggers COW.
			const Array arr = a;
			const int n = arr.size();
			for (int i = 0; i < n; i++) {
				if (!fn(arr[i])) {
					break;
				}
			}
		} else if (t == Variant::PACKED_FLOAT64_ARRAY) {
			const PackedFloat64Array arr = a;
			const int64_t n = arr.size();
			for (int64_t i = 0; i < n; i++) {
				if (!fn(Variant(arr[i]))) {
					break;
				}
			}
		} else if (t == Variant::PACKED_STRING_ARRAY) {
			const PackedStringArray arr = a;
			const int64_t n = arr.size();
			for (int64_t i = 0; i < n; i++) {
				if (!fn(Variant(arr[i]))) {
					break;
				}
			}
		} else if (t == Variant::PACKED_INT32_ARRAY) {
			const PackedInt32Array arr = a;
			const int64_t n = arr.size();
			for (int64_t i = 0; i < n; i++) {
				if (!fn(Variant(arr[i]))) {
					break;
				}
			}
		} else if (t == Variant::PACKED_INT64_ARRAY) {
			const PackedInt64Array arr = a;
			const int64_t n = arr.size();
			for (int64_t i = 0; i < n; i++) {
				if (!fn(Variant(arr[i]))) {
					break;
				}
			}
		}
	}
};

} // namespace

namespace fc_bridge {

void init_godot_key_cache() {
	static const char *const kKnownKeys[] = {
		// Common & build_file keys
		"name", "realm", "layers", "n_body", "n_qi", "ward", "arts", "items", "modifiers", "purity", "effects",
		"counters", "states", "unmodelled", "wards", "reserved", "stack_eff", "stack_dur", "body", "divine_sense",
		"stage_mult", "tree_effects", "tree_lines_on_sheet", "counts", "stack_alias", "no_ward", "diagram_always",
		"pill", "tech_layers", "tech_effects", "meters", "companions", "bonus_slots", "max_companions", "phu_bao",
		"diagram", "tags", "life", "free_slots", "prep_choices", "alt_arts", "chosen_tag", "_situation",
		"free_slot_kind", "max_art_slots", "body_as_L3", "unscoped_to_scope", "carried_ground",
		"art_tag_grant", "if_tag", "add_tags", "also_element", "extra_elements",
		"body_as_l3_pts", "carried_ground_shares", "PREP_CHOICES", "allowed_situations", "situations",
		"cost_qi_share", "min_cd", "slot", "refund_qi_share", "dmg_mult", "half_first_cd", "free_cost_cap", "lock_one",
		"last_seen_foe_art_id",
		// Modifier / ward / body / art / effect / cond / action keys
		"id", "lib", "key", "value", "scope", "model", "payload", "drain_base", "ws_base", "we", "block",
		"shield_prep_pts", "resistance", "shield", "c_art", "cost_share", "cooldown", "element", "kind", "buff",
		"debuff", "c_heal", "qi_restore", "cleanse", "x", "tags", "guards", "statuses", "split", "soul_pct",
		"soul_part", "bypass", "pool", "convert", "hp_cost", "charges", "group", "steps", "empower", "escape",
		"movements", "movement_counter", "is_talisman", "talisman_tier", "talisman_stock", "talisman_ward_s",
		"talisman_ward_dur", "talisman_cleanse_share", "talisman_cleanse_curses", "talisman_template",
		"talisman_free_slot", "talisman_cost_cd_mult", "has_user_guard", "on", "filter", "if", "conds", "scale", "has_scale",
		"limit", "chance", "held", "held_until", "held_cap", "do", "actions", "fixed", "verb", "arg", "then",
		"otherwise", "side", "param", "window_ms", "what", "is_any", "any", "read", "op", "per", "do_floor",
		"floor", "has_cap", "cap", "per_fight", "per_pulse", "per_firing", "scale_per_pulse", "until", "for",
		"stack", "of", "share", "body_shield", "ignore_taken", "c", "dtype", "pass_shields", "outside_budget",
		"el", "n", "mark", "is_companion", "status", "curses", "to_self", "refill", "event", "add", "set",
		"by", "which", "toggle", "cd", "steal", "as_status", "hold", "at_least", "for_first", "swap_buff",
		"every", "hp_share", "seconds", "spend", "hits", "stacks_per_grade", "pay_per_stack", "success",
		"failure", "past_peak", "consume", "more_per_stack", "dur", "layer", "tag", "crossing", "no_lockout",
		"stacks", "extra", "unlock", "pay", "pay_effect_id", "art", "override", "ov", "keys", "values", "fields",
		"has_c_mult", "c_mult", "add_statuses", "to", "convert_to", "convert_share", "cost", "m_mult", "heal",
		"buff_n", "buff_dur", "debuff_n", "debuff_dur", "node_speed_pct", "node_cost_pct", "effect_id",
		"decay_per_pulse", "decay_share", "each_for", "upkeep", "per_stack", "mods", "suppress", "start",
		"p", "grade", "fail", "comp_id", "comp_name", "comp_kind", "count",
		// Profile / constants / library keys
		"refused", "m", "M", "crit", "crit_mult", "evade", "acc", "ward_pts", "ward_layer", "drain", "body_pts",
		"body_block", "bs_mult", "regen_bonus", "hregen", "healing", "cost_red", "hp_pay", "gain_on_hit",
		"leech_qi", "leech_hp", "art_speed_pct", "basic_speed_pct", "opening_haste_pct", "ward_bill_pct",
		"cleanse_pulse", "cleanse_cost", "cleanse_share", "soul_res", "x_soul", "tam_ma", "timer_resist",
		"basic_coef_add", "boss", "formation_standing", "base_lifespan", "realm_lifespan", "laid", "years",
		"has_batch_ended_listener", "refusals", "state_start", "counter_def", "resist",
		"stack_power", "stack_dur_has", "stack_dur_pct", "shields", "standing", "pieces", "floor_share", "stops",
		"up", "feeds", "from", "from_slot", "to_slot", "ms",
		// Phu Bao & diagram keys
		"tier", "c_pb", "M_pb", "m_pb", "parts", "armed", "unarmed_reason", "ready_cd", "ready_cd_ms", "windup_ms",
		"qi_share", "blood_ratio", "uses_per_fight", "neg_dmg_mult", "gate_conds",
		"record", "placement", "level", "slots", "s", "eff", "nodes", "links", "reserve_share", "polarity",
		"rule", "type", "cond", "a", "b",
		// Library packing keys
		"combat_library", "combat_effects", "items_sets", "combat_engine", "node_cost_min_pct", "K",
		"EVENT_ALIAS", "CHARACTER_MODS", "ctx_mods", "out_of_fight", "static", "scope_element", "scope_dtype",
		"passive", "constants", "typical_ws", "typical_block", "w_ref", "drain_44", "common_ward", "layer_caps",
		"l1_soft", "defence_layer_caps", "crit_chance_cap", "crit_mult_cap", "slots_by_realm",
		"ward_slots_by_realm", "ward_slot_sense_step", "cost_scale", "lib_art_keys", "file_defaults",
		"build_defaults", "ward_layers", "body_layers", "ws_floor", "l1_floor", "reserved_cap",
		"purity_stack_power", "water_ice_share", "set_bonus_min_pieces", "sets", "bonuses", "effect",
		"requires", "root_has", "root_lacks", "role", "art_tags", "reserve_arts", "reserve", "grants",
		"own_slot", "not_run", "lines", "pool_more", "only_tag", "minus", "art_tag", "records",
		// Setup keys
		"no_heal", "start_health_share", "start_qi_share",
	};
	g_godot_key_cache.clear();
	g_godot_key_cache.reserve(sizeof(kKnownKeys) / sizeof(kKnownKeys[0]) * 2);
	for (const char *k : kKnownKeys) {
		g_godot_key_cache.emplace(std::string_view(k), Variant(String::utf8(k)));
	}
}

void clear_godot_key_cache() {
	g_godot_key_cache.clear();
}

void init_runtime_services() {
	std::lock_guard<std::mutex> lk(g_runtime_mtx);
	g_runtime_shutdown = false;
	if (!g_batch_pool) {
		g_batch_pool = std::make_shared<fc::BatchThreadPool>();
	}
	if (!g_fighter_registry) {
		g_fighter_registry = std::make_shared<fc::FighterRegistry>();
	}
}

void shutdown_runtime_services() {
	std::shared_ptr<fc::BatchThreadPool> pool_to_shutdown;
	std::shared_ptr<fc::FighterRegistry> reg_to_clear;
	{
		std::lock_guard<std::mutex> lk(g_runtime_mtx);
		g_runtime_shutdown = true;
		pool_to_shutdown = std::move(g_batch_pool);
		reg_to_clear = std::move(g_fighter_registry);
	}
	if (pool_to_shutdown) {
		pool_to_shutdown->shutdown();
	}
	if (reg_to_clear) {
		reg_to_clear->clear_world(-1);
	}
}

std::shared_ptr<fc::BatchThreadPool> get_batch_pool() {
	std::lock_guard<std::mutex> lk(g_runtime_mtx);
	if (g_runtime_shutdown) {
		return nullptr;
	}
	if (!g_batch_pool) {
		g_batch_pool = std::make_shared<fc::BatchThreadPool>();
	}
	return g_batch_pool;
}

std::shared_ptr<fc::FighterRegistry> get_fighter_registry() {
	std::lock_guard<std::mutex> lk(g_runtime_mtx);
	if (g_runtime_shutdown) {
		return nullptr;
	}
	if (!g_fighter_registry) {
		g_fighter_registry = std::make_shared<fc::FighterRegistry>();
	}
	return g_fighter_registry;
}

int index_of_name(const std::vector<std::string> &v, const String &name) {
	return fc::pack::index_of_name(v, from_godot_utf8(name));
}

int index_of_status(const fc::Constants &k, const String &name) {
	return fc::pack::index_of_status(k, from_godot_utf8(name));
}

int buff_key_id(const String &s) {
	return fc::pack::buff_key_id(from_godot_utf8(s));
}

int debuff_key_id(const String &s) {
	return fc::pack::debuff_key_id(from_godot_utf8(s));
}

fc::Setup unpack_setup(const fc::Constants &k, const Dictionary &setup) {
	return fc::pack::unpack_setup<GodotValAdapter>(k, Variant(setup));
}

bool unpack_status_spec(const fc::Constants &k, const Dictionary &sd, fc::StatusSpec &out, String &err,
		bool allow_flat_extras) {
	std::string serr;
	bool ok = fc::pack::unpack_status_spec<GodotValAdapter>(k, Variant(sd), out, serr, allow_flat_extras);
	if (!ok) {
		err = to_godot_utf8(serr);
	}
	return ok;
}

bool unpack_filter(const fc::Constants &k, const Dictionary &fd, fc::FilterDef &dst, String &err) {
	std::string ferr;
	bool ok = fc::pack::unpack_filter<GodotValAdapter>(k, Variant(fd), dst, ferr);
	if (!ok) {
		err = to_godot_utf8(ferr);
	}
	return ok;
}

bool unpack_read(const fc::Constants &k, const std::unordered_map<std::string, int> &counter_index,
		const Dictionary &rd, fc::ReadDef &out, String &err) {
	std::string rerr;
	bool ok = fc::pack::unpack_read<GodotValAdapter>(k, counter_index, Variant(rd), out, rerr);
	if (!ok) {
		err = to_godot_utf8(rerr);
	}
	return ok;
}

bool unpack_cond(const fc::Constants &k, const std::unordered_map<std::string, int> &counter_index,
		const Dictionary &cd, fc::CondDef &out, String &err) {
	std::string cerr;
	bool ok = fc::pack::unpack_cond<GodotValAdapter>(k, counter_index, Variant(cd), out, cerr);
	if (!ok) {
		err = to_godot_utf8(cerr);
	}
	return ok;
}

bool unpack_action(const fc::Constants &k, const std::unordered_map<std::string, int> &counter_index,
		const std::unordered_map<std::string, int> &state_index,
		const std::unordered_map<std::string, int> &meter_index, const Dictionary &ad, fc::ActionDef &out,
		String &err) {
	std::string aerr;
	bool ok = fc::pack::unpack_action<GodotValAdapter>(k, counter_index, state_index, meter_index, Variant(ad), out,
			aerr);
	if (!ok) {
		err = to_godot_utf8(aerr);
	}
	return ok;
}

void unpack_context(const fc::Constants &k, const Dictionary &d, fc::Context &out,
		std::unordered_map<int32_t, std::string> *extra_tag_names) {
	fc::pack::unpack_context<GodotValAdapter>(k, Variant(d), out, extra_tag_names);
}

Array row_to_array(const fc::LogRow &r) {
	Array out;
	static const char *kinds[] = {
		"pulse", "art", "hit", "tick", "qi_tick", "stacks", "status", "soul", "cleanse", "effect", "bank", "cull",
		"down", "reflect", "return", "escape", "step", "empower", "feed", "movement", "meter", "tal_ward", "pb_start",
		"pb_interrupt", "fatigue", "evade", "rhythm", "miss"
	};
	out.push_back(String(kinds[r.kind]));
	out.push_back(static_cast<int64_t>(r.t));
	out.push_back(String::chr(r.side));
	switch (r.kind) {
		case fc::LK_HIT:
		case fc::LK_EVADE:
		case fc::LK_MISS:
			out.push_back(to_godot_utf8(r.hit_kind));
			out.push_back(to_godot_utf8(r.name));
			break;
		case fc::LK_STACKS:
		case fc::LK_STATUS:
			out.push_back(String::chr(r.other));
			out.push_back(to_godot_utf8(r.name));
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
			out.push_back(to_godot_utf8(r.name));
			break;
		default:
			break;
	}
	for (int i = 0; i < r.nv; i++) {
		out.push_back(r.v[i]);
	}
	return out;
}

Dictionary side_end_to_dict(fc::Fight &f, fc::Side &s) {
	Dictionary d;
	d["hp"] = s.hp;
	d["hp_max"] = s.hp_max;
	d["qi"] = s.qi;
	d["qi_max"] = f.qi_max(s);
	d["qi_base"] = s.qi_base;
	d["dealt"] = s.dealt;
	d["spent"] = s.spent;
	d["fat"] = s.fat;
	d["healed"] = s.healed;
	d["ward_paid"] = s.ward_paid;
	d["dry_at_ms"] = static_cast<int64_t>(s.dry_at_ms);
	PackedInt32Array fired;
	fired.resize(static_cast<int64_t>(s.fired.size()));
	for (size_t i = 0; i < s.fired.size(); i++) {
		fired[static_cast<int64_t>(i)] = s.fired[i];
	}
	d["fired"] = fired;
	d["down"] = s.down;
	d["fled"] = s.fled;
	d["crossed"] = s.crossed;
	d["wound"] = 0; // FighterEnd.Wound.NONE (wound grades enter in a later slice)
	Dictionary meters;
	for (size_t i = 0; i < s.p->meters.size() && i < s.meters.size(); i++) {
		const std::string &mid = s.p->meters[i].id;
		meters[to_godot_utf8(mid)] = static_cast<double>(s.meters[i]) / 1000.0;
	}
	d["meters"] = meters;
	return d;
}

static Array side_talisman_usages(const fc::Side &s) {
	Array arr;
	for (const fc::Side::TalismanUsageRecord &rec : fc::collect_side_talisman_usages(s)) {
		Dictionary item;
		item["slot"] = rec.slot;
		item["art_id"] = to_godot_utf8(rec.art_id);
		item["template"] = to_godot_utf8(rec.tpl);
		item["tier"] = rec.tier;
		item["free_slot"] = rec.free_slot;
		item["fired"] = rec.fired;
		item["stock_start"] = rec.stock_start;
		item["stock_left"] = rec.stock_left;
		arr.push_back(item);
	}
	return arr;
}

static Array side_talisman_reasons(const fc::Side &s) {
	Array arr;
	for (const std::string &rsn : s.talisman_non_fire_reasons) {
		arr.push_back(to_godot_utf8(rsn));
	}
	return arr;
}

static Dictionary side_art_miss_summary(const fc::Side &s) {
	Dictionary out;
	if (s.art_misses.empty()) {
		return out;
	}
	std::vector<std::string> art_keys;
	art_keys.reserve(s.art_misses.size());
	for (const auto &kv : s.art_misses) {
		art_keys.push_back(kv.first);
	}
	std::sort(art_keys.begin(), art_keys.end());
	for (const std::string &ak : art_keys) {
		const fc::Side::ArtMissEntry &ent = s.art_misses.at(ak);
		Dictionary item;
		item["first_t_ms"] = static_cast<int64_t>(ent.first_t_ms);
		item["first_reason"] = to_godot_utf8(ent.first_reason);
		Dictionary by_r;
		std::vector<std::string> r_keys;
		r_keys.reserve(ent.by_reason.size());
		for (const auto &rkv : ent.by_reason) {
			r_keys.push_back(rkv.first);
		}
		std::sort(r_keys.begin(), r_keys.end());
		for (const std::string &rk : r_keys) {
			by_r[to_godot_utf8(rk)] = ent.by_reason.at(rk);
		}
		item["by_reason"] = by_r;
		out[to_godot_utf8(ak)] = item;
	}
	return out;
}

Dictionary result_to_dict(fc::Fight &f, const fc::Result &res, bool log_enabled) {
	Dictionary out;
	out["winner"] = res.winner;
	out["ending"] = res.ending;
	out["timed_out"] = res.timed_out;
	out["fled_side"] = String(
			res.fled_side == 3 ? "both" : (res.fled_side == 1 ? "a" : (res.fled_side == 2 ? "b" : "none")));
	out["t_ms"] = static_cast<int64_t>(res.t_ms);
	out["seconds"] = static_cast<double>(res.t_ms) / 1000.0;
	out["deciding_layer"] = res.deciding_layer;
	out["a_end"] = side_end_to_dict(f, f.a);
	out["b_end"] = side_end_to_dict(f, f.b);
	Array rows;
	if (log_enabled) {
		for (const fc::LogRow &r : res.log) {
			rows.push_back(row_to_array(r));
		}
	}
	out["log"] = rows;
	Dictionary tal_u;
	tal_u["A"] = side_talisman_usages(f.a);
	tal_u["B"] = side_talisman_usages(f.b);
	out["talisman_usages"] = tal_u;
	Dictionary pb_used;
	pb_used["A"] = f.a.pb_charges_used;
	pb_used["B"] = f.b.pb_charges_used;
	out["phu_bao_charges_used"] = pb_used;
	Dictionary pb_hp;
	pb_hp["A"] = f.a.pb_blood_hp_paid;
	pb_hp["B"] = f.b.pb_blood_hp_paid;
	out["blood_essence_hp_paid"] = pb_hp;
	Dictionary tal_rsn;
	tal_rsn["A"] = side_talisman_reasons(f.a);
	tal_rsn["B"] = side_talisman_reasons(f.b);
	out["talisman_non_fire_reasons"] = tal_rsn;
	Dictionary lc;
	lc["A"] = f.a.life_cost_years;
	lc["B"] = f.b.life_cost_years;
	out["life_costs"] = lc;
	Dictionary lsf;
	lsf["A"] = to_godot_utf8(f.a.last_seen_foe_art_id);
	lsf["B"] = to_godot_utf8(f.b.last_seen_foe_art_id);
	out["last_seen_foe_art_id"] = lsf;
	if (log_enabled) {
		Dictionary ams;
		ams["A"] = side_art_miss_summary(f.a);
		ams["B"] = side_art_miss_summary(f.b);
		out["art_miss_summary"] = ams;
	}
	return out;
}

} // namespace fc_bridge

// ---------------------------------------------------------------- ClassDB bindings
void NativeConstants::_bind_methods() {
	ClassDB::bind_method(D_METHOD("get_error"), &NativeConstants::get_error);
}

void NativeProfile::_bind_methods() {
	ClassDB::bind_method(D_METHOD("get_error"), &NativeProfile::get_error);
}

void NativeLibrary::_bind_methods() {
	ClassDB::bind_method(D_METHOD("get_error"), &NativeLibrary::get_error);
}

void NativeLadder::_bind_methods() {
	ClassDB::bind_method(D_METHOD("get_error"), &NativeLadder::get_error);
	ClassDB::bind_method(D_METHOD("get_k_min"), &NativeLadder::get_k_min);
	ClassDB::bind_method(D_METHOD("get_k_max"), &NativeLadder::get_k_max);
	ClassDB::bind_method(D_METHOD("get_rung_div"), &NativeLadder::get_rung_div);
	ClassDB::bind_method(D_METHOD("get_realm_count"), &NativeLadder::get_realm_count);
}

void NativeBatchCancel::_bind_methods() {
	ClassDB::bind_method(D_METHOD("cancel"), &NativeBatchCancel::cancel);
	ClassDB::bind_method(D_METHOD("reset"), &NativeBatchCancel::reset);
	ClassDB::bind_method(D_METHOD("is_cancelled"), &NativeBatchCancel::is_cancelled);
}

void FightCore::_bind_methods() {
	ClassDB::bind_method(D_METHOD("pack_constants", "k"), &FightCore::pack_constants);
	ClassDB::bind_method(D_METHOD("pack_profile", "k", "p"), &FightCore::pack_profile);
	ClassDB::bind_method(D_METHOD("pack_library", "k", "lib_dict"), &FightCore::pack_library);
	ClassDB::bind_method(D_METHOD("compile_build_file", "k", "lib", "build_file"), &FightCore::compile_build_file);
	ClassDB::bind_method(
			D_METHOD("patch_natal_profile", "k", "lib", "base_profile", "new_l3", "patch_ward", "new_w_l1",
					"new_ws_base", "new_we", "new_w_block", "patch_body", "new_b_l1", "new_b_block"),
			&FightCore::patch_natal_profile);
	ClassDB::bind_method(D_METHOD("inspect_profile_natal_fields", "prof"), &FightCore::inspect_profile_natal_fields);
	ClassDB::bind_method(D_METHOD("scale_profile_rung", "base_profile", "g"), &FightCore::scale_profile_rung);
	ClassDB::bind_method(D_METHOD("pack_ladder", "k", "typical_profiles", "ladders", "k_max", "rung_div", "k_min"),
			&FightCore::pack_ladder, DEFVAL(0x7FFFFFFF));
	ClassDB::bind_method(D_METHOD("rng_probe", "seed", "n"), &FightCore::rng_probe);
	ClassDB::bind_method(D_METHOD("stable_hash_probe", "s"), &FightCore::stable_hash_probe);
	ClassDB::bind_method(D_METHOD("pair_seeds_batch", "game_seed", "season", "a_ids", "b_ids", "indices"),
			&FightCore::pair_seeds_batch);
	ClassDB::bind_method(D_METHOD("is_debug_build"), &FightCore::is_debug_build);
	ClassDB::bind_method(D_METHOD("run", "a", "b", "k", "seed", "fixed_order", "setup", "log_enabled"),
			&FightCore::run);
	ClassDB::bind_method(
			D_METHOD("run_pairs_batch", "k", "profiles", "a_idx", "b_idx", "seeds", "as_a", "threads", "cancel"),
			&FightCore::run_pairs_batch, DEFVAL(Ref<NativeBatchCancel>()));
	ClassDB::bind_method(D_METHOD("run_panels_batch", "k", "ladder", "jobs", "knobs", "game_seed", "season", "threads",
								 "cancel"),
			&FightCore::run_panels_batch, DEFVAL(Ref<NativeBatchCancel>()));
	ClassDB::bind_method(D_METHOD("run_mirrors_batch", "k", "profiles", "a_idx", "b_idx", "seeds", "swap_sides",
								 "threads", "cancel"),
			&FightCore::run_mirrors_batch, DEFVAL(Ref<NativeBatchCancel>()));
	ClassDB::bind_method(D_METHOD("upsert_fighters_packed", "k", "world_id", "key_hashes", "profiles"),
			&FightCore::upsert_fighters_packed);
	ClassDB::bind_method(D_METHOD("clear_fighter_registry", "world_id"), &FightCore::clear_fighter_registry,
			DEFVAL(-1));
	ClassDB::bind_method(D_METHOD("get_fighter_registry_size"), &FightCore::get_fighter_registry_size);
	ClassDB::bind_method(D_METHOD("run_pairs_by_handle", "k", "a_handles", "b_handles", "seeds", "as_a", "threads",
								 "cancel"),
			&FightCore::run_pairs_by_handle, DEFVAL(Ref<NativeBatchCancel>()));
	ClassDB::bind_method(D_METHOD("run_panels_by_handle", "k", "ladder", "handles", "ids", "realms", "warms",
								 "start_ks", "coarses", "counts_arr", "knobs", "game_seed", "season", "threads",
								 "cancel"),
			&FightCore::run_panels_by_handle, DEFVAL(Ref<NativeBatchCancel>()));
	ClassDB::bind_method(D_METHOD("run_mirrors_by_handle", "k", "a_handles", "b_handles", "seeds", "swap_sides",
								 "threads", "cancel"),
			&FightCore::run_mirrors_by_handle, DEFVAL(Ref<NativeBatchCancel>()));
}

// ---------------------------------------------------------------- FightCore methods
bool FightCore::is_debug_build() const {
#ifdef DEBUG_ENABLED
	return true;
#else
	return false;
#endif
}

Ref<NativeConstants> FightCore::pack_constants(const Dictionary &d) {
	Ref<NativeConstants> out;
	out.instantiate();
	std::string err;
	if (!fc::pack::unpack_constants<GodotValAdapter>(Variant(d), out->k, err)) {
		out->error = to_godot_utf8(err);
	}
	return out;
}

Ref<NativeProfile> FightCore::pack_profile(const Ref<NativeConstants> &kref, const Dictionary &d) {
	Ref<NativeProfile> out;
	out.instantiate();
	if (kref.is_null() || !kref->error.is_empty()) {
		out->error = "constants missing or broken";
		return out;
	}
	std::string err;
	if (!fc::pack::unpack_profile<GodotValAdapter>(kref->k, Variant(d), out->p, err)) {
		out->error = to_godot_utf8(err);
	}
	return out;
}

Ref<NativeLibrary> FightCore::pack_library(const Ref<NativeConstants> &kref, const Dictionary &lib_dict) {
	Ref<NativeLibrary> out;
	out.instantiate();
	if (kref.is_null() || !kref->error.is_empty()) {
		out->error = "constants missing or broken";
		return out;
	}
	std::string err;
	if (!fc::build::unpack_library<GodotValAdapter>(kref->k, Variant(lib_dict), out->lib, err)) {
		out->error = to_godot_utf8(err);
	}
	return out;
}

Ref<NativeProfile> FightCore::compile_build_file(const Ref<NativeConstants> &kref, const Ref<NativeLibrary> &libref,
		const Dictionary &build_file) {
	Ref<NativeProfile> out;
	out.instantiate();
	if (kref.is_null() || !kref->error.is_empty()) {
		out->error = "constants missing or broken";
		return out;
	}
	if (libref.is_null() || !libref->error.is_empty()) {
		out->error = "library missing or broken";
		return out;
	}
	std::string err;
	if (!fc::build::compile_build_file<GodotValAdapter>(kref->k, libref->lib, Variant(build_file), out->p, err)) {
		out->error = to_godot_utf8(err);
	}
	return out;
}

Ref<NativeProfile> FightCore::patch_natal_profile(const Ref<NativeConstants> &kref, const Ref<NativeLibrary> &libref,
		const Ref<NativeProfile> &base_profile, double new_l3, bool patch_ward, double new_w_l1, double new_ws_base,
		double new_we, double new_w_block, bool patch_body, double new_b_l1, double new_b_block) {
	Ref<NativeProfile> out;
	out.instantiate();
	if (kref.is_null() || !kref->error.is_empty()) {
		out->error = "constants missing or broken";
		return out;
	}
	if (libref.is_null() || !libref->error.is_empty()) {
		out->error = "library missing or broken";
		return out;
	}
	if (base_profile.is_null() || !base_profile->error.is_empty()) {
		out->error = "base_profile missing or broken";
		return out;
	}
	if (!base_profile->p.natal_patch.can_patch) {
		out->error = "profile not eligible for natal fast-patch";
		return out;
	}
	out->p = base_profile->p;
	std::string err;
	if (!fc::build::patch_profile_natal(kref->k, libref->lib, out->p, new_l3, patch_ward, new_w_l1, new_ws_base,
				new_we, new_w_block, patch_body, new_b_l1, new_b_block, err)) {
		out->error = to_godot_utf8(err);
	}
	return out;
}

Dictionary FightCore::inspect_profile_natal_fields(const Ref<NativeProfile> &prof) const {
	Dictionary out;
	if (prof.is_null() || !prof->error.is_empty()) {
		return out;
	}
	const fc::Profile &p = prof->p;
	out["can_patch_natal"] = p.natal_patch.can_patch;
	out["has_body_layers"] = p.natal_patch.has_body_layers;
	out["m"] = p.m;
	PackedFloat64Array layers;
	layers.resize(5);
	for (int i = 0; i < 5; i++) {
		layers[i] = p.layers[i];
	}
	out["layers"] = layers;
	out["ward_pts"] = p.ward_pts;
	out["drain"] = p.drain;
	out["block"] = p.block;
	out["bs_mult"] = p.bs_mult;
	out["body_block"] = p.body_block;
	out["reserved"] = p.reserved;
	Array wards_arr;
	wards_arr.resize(static_cast<int>(p.wards.size()));
	for (size_t i = 0; i < p.wards.size(); i++) {
		const fc::WardDef &w = p.wards[i];
		Dictionary wd;
		wd["model"] = w.model;
		wd["payload_all"] = w.payload_all;
		PackedFloat64Array wp;
		wp.resize(fc::MAXDT);
		for (int dt = 0; dt < fc::MAXDT; dt++) {
			wp[dt] = w.payload[dt];
		}
		wd["payload"] = wp;
		wd["block"] = w.block;
		wd["shield"] = w.shield;
		wd["cost"] = w.cost;
		wd["drain"] = w.drain;
		wards_arr[static_cast<int>(i)] = wd;
	}
	out["wards"] = wards_arr;
	return out;
}

Ref<NativeProfile> FightCore::scale_profile_rung(const Ref<NativeProfile> &base_profile, double g) {
	Ref<NativeProfile> out;
	out.instantiate();
	if (base_profile.is_null() || !base_profile->error.is_empty()) {
		out->error = "base_profile missing or broken";
		ERR_PRINT("FightCore::scale_profile_rung: base_profile missing or broken");
		return out;
	}
	if (!std::isfinite(g) || g <= 0.0) {
		out->error = "g must be finite and > 0";
		ERR_PRINT("FightCore::scale_profile_rung: g must be finite and > 0");
		return out;
	}
	out->p = fc::scale_profile_rung(base_profile->p, g);
	return out;
}

Ref<NativeLadder> FightCore::pack_ladder(const Ref<NativeConstants> &kref, const Array &typical_profiles,
		const Array &ladders, int k_max, int rung_div, int k_min) {
	Ref<NativeLadder> out;
	out.instantiate();
	if (kref.is_null() || !kref->error.is_empty()) {
		out->error = "constants missing or broken";
		ERR_PRINT("FightCore::pack_ladder: constants missing or broken");
		return out;
	}
	if (typical_profiles.is_empty() || typical_profiles.size() != ladders.size()) {
		out->error = "typical_profiles and ladders must be non-empty and match in realm count";
		ERR_PRINT("FightCore::pack_ladder: typical_profiles and ladders realm count mismatch");
		return out;
	}
	const int n_realms = typical_profiles.size();
	std::vector<const fc::Profile *> typ_ptrs;
	typ_ptrs.reserve(static_cast<size_t>(n_realms));
	for (int r = 0; r < n_realms; r++) {
		Variant pv = typical_profiles[r];
		NativeProfile *np = (pv.get_type() == Variant::OBJECT) ? Object::cast_to<NativeProfile>(pv.operator Object *())
															   : nullptr;
		if (np == nullptr || !np->error.is_empty()) {
			out->error = "invalid NativeProfile in typical_profiles";
			ERR_PRINT("FightCore::pack_ladder: invalid NativeProfile in typical_profiles");
			return out;
		}
		typ_ptrs.push_back(&np->p);
	}
	std::vector<std::vector<double>> lad_rows(static_cast<size_t>(n_realms));
	for (int r = 0; r < n_realms; r++) {
		Variant lv = ladders[r];
		if (lv.get_type() == Variant::PACKED_FLOAT64_ARRAY) {
			const PackedFloat64Array arr = lv;
			const int64_t sz = arr.size();
			lad_rows[static_cast<size_t>(r)].resize(static_cast<size_t>(sz));
			const double *src = arr.ptr();
			for (int64_t i = 0; i < sz; i++) {
				lad_rows[static_cast<size_t>(r)][static_cast<size_t>(i)] = src[i];
			}
		} else if (lv.get_type() == Variant::ARRAY) {
			const Array arr = lv;
			const int sz = arr.size();
			lad_rows[static_cast<size_t>(r)].resize(static_cast<size_t>(sz));
			for (int i = 0; i < sz; i++) {
				lad_rows[static_cast<size_t>(r)][static_cast<size_t>(i)] = static_cast<double>(arr[i]);
			}
		} else {
			out->error = "ladder row must be PackedFloat64Array or Array";
			ERR_PRINT("FightCore::pack_ladder: ladder row must be PackedFloat64Array or Array");
			return out;
		}
	}
	const int eff_k_min = (k_min == 0x7FFFFFFF) ? -k_max : k_min;
	std::string err;
	if (!fc::build_ladder_data(typ_ptrs, lad_rows, eff_k_min, k_max, rung_div, out->data, err)) {
		out->error = to_godot_utf8(err);
		ERR_PRINT(String("FightCore::pack_ladder: ") + out->error);
	}
	return out;
}

Dictionary FightCore::run(const Ref<NativeProfile> &pa, const Ref<NativeProfile> &pb, const Ref<NativeConstants> &kref,
		int64_t seed, bool fixed_order, const Dictionary &setup, bool log_enabled) {
	Dictionary out;
	if (pa.is_null() || pb.is_null() || kref.is_null() || !pa->error.is_empty() || !pb->error.is_empty()
			|| !kref->error.is_empty()) {
		out["error"] = "a handle is missing or broken";
		return out;
	}
	fc::FightOptions opt;
	opt.fixed_order = fixed_order;
	opt.log_enabled = log_enabled;
	opt.setup = fc_bridge::unpack_setup(kref->k, setup);

	fc::Fight f(pa->p, pb->p, kref->k, seed, opt);
	fc::Result res = f.run();
	return fc_bridge::result_to_dict(f, res, log_enabled);
}

PackedFloat64Array FightCore::run_pairs_batch(const Ref<NativeConstants> &kref, const Array &profiles,
		const PackedInt32Array &a_idx, const PackedInt32Array &b_idx, const PackedInt64Array &seeds,
		const PackedByteArray &as_a, int threads, const Ref<NativeBatchCancel> &cancel) {
	PackedFloat64Array out;
	if (kref.is_null() || !kref->error.is_empty()) {
		ERR_PRINT("FightCore::run_pairs_batch: constants handle missing or broken");
		return out;
	}
	const int64_t n = a_idx.size();
	if (b_idx.size() != n || seeds.size() != n || as_a.size() != n) {
		ERR_PRINT("FightCore::run_pairs_batch: input array lengths mismatch");
		return out;
	}
	if (n == 0) {
		return out;
	}
	const int n_prof = profiles.size();
	std::vector<const fc::Profile *> prof_ptrs;
	prof_ptrs.reserve(static_cast<size_t>(n_prof));
	for (int i = 0; i < n_prof; i++) {
		Variant pv = profiles[i];
		NativeProfile *np = (pv.get_type() == Variant::OBJECT) ? Object::cast_to<NativeProfile>(pv.operator Object *())
															   : nullptr;
		if (np == nullptr || !np->error.is_empty()) {
			ERR_PRINT("FightCore::run_pairs_batch: invalid NativeProfile in profiles array");
			return out;
		}
		prof_ptrs.push_back(&np->p);
	}
	const int32_t *ap = a_idx.ptr();
	const int32_t *bp = b_idx.ptr();
	for (int64_t i = 0; i < n; i++) {
		if (ap[i] < 0 || ap[i] >= n_prof || bp[i] < 0 || bp[i] >= n_prof) {
			ERR_PRINT("FightCore::run_pairs_batch: profile index out of bounds");
			return out;
		}
	}

	const std::atomic<bool> *cancel_ptr = cancel.is_valid() ? &cancel->flag : nullptr;
	std::vector<double> scores;
	auto pool = fc_bridge::get_batch_pool();
	fc::run_pairs_batch(kref->k, prof_ptrs, ap, bp, seeds.ptr(), as_a.ptr(), static_cast<size_t>(n), threads,
			cancel_ptr, scores, pool.get());

	out.resize(n);
	double *dst = out.ptrw();
	for (int64_t i = 0; i < n; i++) {
		dst[i] = scores[static_cast<size_t>(i)];
	}
	return out;
}

namespace {

bool unpack_panel_knobs(const Dictionary &knobs, fc::PanelKnobs &pk) {
	if (knobs.has("warm_step")) {
		pk.warm_step = static_cast<int>(int64_t(knobs["warm_step"]));
	}
	if (knobs.has("cold_step")) {
		pk.cold_step = static_cast<int>(int64_t(knobs["cold_step"]));
	}
	if (knobs.has("probe_fights")) {
		pk.probe_fights = static_cast<int>(int64_t(knobs["probe_fights"]));
	}
	if (knobs.has("coarse_probe_fights")) {
		pk.coarse_probe_fights = static_cast<int>(int64_t(knobs["coarse_probe_fights"]));
	}
	if (knobs.has("coarse_bracket")) {
		pk.coarse_bracket = static_cast<int>(int64_t(knobs["coarse_bracket"]));
	}
	if (knobs.has("prior_games")) {
		pk.prior_games = static_cast<double>(knobs["prior_games"]);
	}
	return pk.warm_step >= 1 && pk.cold_step >= 1 && pk.probe_fights >= 1 && pk.coarse_probe_fights >= 1
			&& pk.coarse_bracket >= 1;
}

void unpack_counts_dict(const Variant &cv, fc::RungCountList &out_counts) {
	if (cv.get_type() != Variant::DICTIONARY) {
		return;
	}
	const Dictionary cd = cv;
	if (cd.is_empty()) {
		return;
	}
	const Array ckeys = cd.keys();
	const int n_keys = ckeys.size();
	out_counts.reserve(static_cast<size_t>(n_keys));
	for (int ci = 0; ci < n_keys; ci++) {
		const Variant &ck = ckeys[ci];
		int rk_int = (ck.get_type() == Variant::INT) ? static_cast<int>(int64_t(ck))
													 : static_cast<int>(String(ck).to_int());
		fc::rung_count_ref(out_counts, rk_int) = static_cast<int>(int64_t(cd[ck]));
	}
}

Array pack_panel_results(const std::vector<fc::PanelJobOut> &native_out) {
	const int n = static_cast<int>(native_out.size());
	Array out;
	out.resize(n);
	for (int i = 0; i < n; i++) {
		const fc::PanelJobOut &po = native_out[static_cast<size_t>(i)];
		if (!po.completed) {
			out[i] = Dictionary();
			continue;
		}
		Array probes_arr;
		probes_arr.resize(static_cast<int>(po.probes.size()));
		for (size_t pi = 0; pi < po.probes.size(); pi++) {
			Array row;
			row.resize(3);
			row[0] = po.probes[pi].k;
			row[1] = po.probes[pi].fights;
			row[2] = po.probes[pi].score;
			probes_arr[static_cast<int>(pi)] = row;
		}
		Dictionary res_dict;
		res_dict["base"] = po.base;
		res_dict["probes"] = probes_arr;
		res_dict["fights"] = po.fights;

		Dictionary counts_dict;
		for (const auto &kv : po.counts) {
			counts_dict[String::num_int64(kv.first)] = kv.second;
		}

		Dictionary entry;
		entry["result"] = res_dict;
		entry["counts"] = counts_dict;
		out[i] = entry;
	}
	return out;
}

} // namespace

Array FightCore::run_panels_batch(const Ref<NativeConstants> &kref, const Ref<NativeLadder> &ladder, const Array &jobs,
		const Dictionary &knobs, int64_t game_seed, int64_t season, int threads,
		const Ref<NativeBatchCancel> &cancel) {
	Array out;
	if (kref.is_null() || !kref->error.is_empty()) {
		ERR_PRINT("FightCore::run_panels_batch: constants handle missing or broken");
		return out;
	}
	if (ladder.is_null() || !ladder->error.is_empty() || ladder->data.realm_count() <= 0) {
		ERR_PRINT("FightCore::run_panels_batch: ladder handle missing or broken");
		return out;
	}
	const int n = jobs.size();
	if (n == 0) {
		return out;
	}

	fc::PanelKnobs pk;
	if (!unpack_panel_knobs(knobs, pk)) {
		ERR_PRINT("FightCore::run_panels_batch: step/fights/bracket knobs must be >= 1");
		return out;
	}

	const int realm_count = ladder->data.realm_count();
	const int k_min = ladder->data.k_min;
	const int k_max = ladder->data.k_max;
	std::vector<fc::PanelJobIn> native_jobs;
	native_jobs.reserve(static_cast<size_t>(n));
	for (int i = 0; i < n; i++) {
		Variant jv = jobs[i];
		if (jv.get_type() != Variant::DICTIONARY) {
			ERR_PRINT("FightCore::run_panels_batch: job entry must be a Dictionary");
			return out;
		}
		Dictionary jd = jv;
		Variant pv = jd.get("profile", Variant());
		NativeProfile *np = (pv.get_type() == Variant::OBJECT) ? Object::cast_to<NativeProfile>(pv.operator Object *())
															   : nullptr;
		if (np == nullptr || !np->error.is_empty()) {
			ERR_PRINT("FightCore::run_panels_batch: invalid NativeProfile in job entry");
			return out;
		}
		const int realm = static_cast<int>(int64_t(jd.get("realm", 0)));
		const int start_k = static_cast<int>(int64_t(jd.get("start_k", 0)));
		if (realm < 0 || realm >= realm_count) {
			ERR_PRINT("FightCore::run_panels_batch: job realm out of range");
			return out;
		}
		if (start_k < k_min || start_k > k_max) {
			ERR_PRINT("FightCore::run_panels_batch: job start_k out of range");
			return out;
		}
		fc::PanelJobIn ji;
		ji.profile = &np->p;
		ji.id = from_godot_utf8(String(jd.get("id", String())));
		ji.realm = realm;
		ji.warm = static_cast<bool>(jd.get("warm", false));
		ji.start_k = start_k;
		ji.coarse = static_cast<bool>(jd.get("coarse", false));
		unpack_counts_dict(jd.get("counts", Variant()), ji.counts);
		native_jobs.push_back(std::move(ji));
	}

	const std::atomic<bool> *cancel_ptr = cancel.is_valid() ? &cancel->flag : nullptr;
	std::vector<fc::PanelJobOut> native_out;
	auto pool = fc_bridge::get_batch_pool();
	fc::run_panels_batch(kref->k, ladder->data, native_jobs, pk, game_seed, season, threads, cancel_ptr, native_out,
			pool.get());
	return pack_panel_results(native_out);
}

Dictionary FightCore::run_mirrors_batch(const Ref<NativeConstants> &kref, const Array &profiles,
		const PackedInt32Array &a_idx, const PackedInt32Array &b_idx, const PackedInt64Array &seeds,
		const PackedByteArray &swap_sides, int threads, const Ref<NativeBatchCancel> &cancel) {
	Dictionary out;
	if (kref.is_null() || !kref->error.is_empty()) {
		ERR_PRINT("FightCore::run_mirrors_batch: constants handle missing or broken");
		return out;
	}
	const int64_t n = a_idx.size();
	if (b_idx.size() != n || seeds.size() != n || swap_sides.size() != n) {
		ERR_PRINT("FightCore::run_mirrors_batch: input array lengths mismatch");
		return out;
	}
	if (n == 0) {
		out["win_codes"] = PackedByteArray();
		out["a_hp_frac"] = PackedFloat64Array();
		out["b_hp_frac"] = PackedFloat64Array();
		return out;
	}
	const int n_prof = profiles.size();
	std::vector<const fc::Profile *> prof_ptrs;
	prof_ptrs.reserve(static_cast<size_t>(n_prof));
	for (int i = 0; i < n_prof; i++) {
		Variant pv = profiles[i];
		NativeProfile *np = (pv.get_type() == Variant::OBJECT) ? Object::cast_to<NativeProfile>(pv.operator Object *())
															   : nullptr;
		if (np == nullptr || !np->error.is_empty()) {
			ERR_PRINT("FightCore::run_mirrors_batch: invalid NativeProfile in profiles array");
			return out;
		}
		prof_ptrs.push_back(&np->p);
	}
	const int32_t *ap = a_idx.ptr();
	const int32_t *bp = b_idx.ptr();
	for (int64_t i = 0; i < n; i++) {
		if (ap[i] < 0 || ap[i] >= n_prof || bp[i] < 0 || bp[i] >= n_prof) {
			ERR_PRINT("FightCore::run_mirrors_batch: profile index out of bounds");
			return out;
		}
	}

	const std::atomic<bool> *cancel_ptr = cancel.is_valid() ? &cancel->flag : nullptr;
	std::vector<fc::MirrorOut> mirrors;
	auto pool = fc_bridge::get_batch_pool();
	fc::run_mirrors_batch(kref->k, prof_ptrs, ap, bp, seeds.ptr(), swap_sides.ptr(), static_cast<size_t>(n), threads,
			cancel_ptr, mirrors, pool.get());

	PackedByteArray win_codes;
	PackedFloat64Array a_hp;
	PackedFloat64Array b_hp;
	win_codes.resize(n);
	a_hp.resize(n);
	b_hp.resize(n);
	uint8_t *wp = win_codes.ptrw();
	double *ahp = a_hp.ptrw();
	double *bhp = b_hp.ptrw();
	for (int64_t i = 0; i < n; i++) {
		const fc::MirrorOut &m = mirrors[static_cast<size_t>(i)];
		wp[i] = m.win_code;
		ahp[i] = m.a_hp_frac;
		bhp[i] = m.b_hp_frac;
	}
	out["win_codes"] = win_codes;
	out["a_hp_frac"] = a_hp;
	out["b_hp_frac"] = b_hp;
	return out;
}

PackedInt32Array FightCore::upsert_fighters_packed(const Ref<NativeConstants> &kref, int64_t world_id,
		const PackedInt64Array &key_hashes, const Array &profiles) {
	PackedInt32Array out;
	const int64_t n = key_hashes.size();
	if (n == 0) {
		return out;
	}
	if (profiles.size() != n) {
		ERR_PRINT("FightCore::upsert_fighters_packed: key_hashes and profiles length mismatch");
		return out;
	}
	auto reg = fc_bridge::get_fighter_registry();
	if (!reg) {
		ERR_PRINT("FightCore::upsert_fighters_packed: fighter registry unavailable");
		return out;
	}
	out.resize(n);
	int32_t *dst = out.ptrw();
	const int64_t *kptr = key_hashes.ptr();
	for (int64_t i = 0; i < n; i++) {
		const uint64_t kh = static_cast<uint64_t>(kptr[i]);
		Variant pv = profiles[static_cast<int>(i)];
		if (pv.get_type() == Variant::NIL) {
			dst[i] = reg->upsert(world_id, kh, nullptr);
			continue;
		}
		if (pv.get_type() == Variant::OBJECT) {
			NativeProfile *np = Object::cast_to<NativeProfile>(pv.operator Object *());
			if (np == nullptr || !np->error.is_empty()) {
				dst[i] = 0;
				continue;
			}
			dst[i] = reg->upsert(world_id, kh, np->p_shared);
			continue;
		}
		if (pv.get_type() == Variant::DICTIONARY) {
			if (kref.is_null() || !kref->error.is_empty()) {
				dst[i] = 0;
				continue;
			}
			auto sp = std::make_shared<fc::Profile>();
			std::string err;
			if (!fc::pack::unpack_profile<GodotValAdapter>(kref->k, pv, *sp, err)) {
				dst[i] = 0;
				continue;
			}
			dst[i] = reg->upsert(world_id, kh, std::move(sp));
			continue;
		}
		dst[i] = 0;
	}
	return out;
}

int32_t FightCore::clear_fighter_registry(int64_t world_id) {
	auto reg = fc_bridge::get_fighter_registry();
	if (!reg) {
		return 0;
	}
	return reg->clear_world(world_id);
}

int32_t FightCore::get_fighter_registry_size() const {
	auto reg = fc_bridge::get_fighter_registry();
	if (!reg) {
		return 0;
	}
	return static_cast<int32_t>(reg->size());
}

PackedFloat64Array FightCore::run_pairs_by_handle(const Ref<NativeConstants> &kref, const PackedInt32Array &a_handles,
		const PackedInt32Array &b_handles, const PackedInt64Array &seeds, const PackedByteArray &as_a, int threads,
		const Ref<NativeBatchCancel> &cancel) {
	PackedFloat64Array out;
	if (kref.is_null() || !kref->error.is_empty()) {
		ERR_PRINT("FightCore::run_pairs_by_handle: constants handle missing or broken");
		return out;
	}
	const int64_t n = a_handles.size();
	if (b_handles.size() != n || seeds.size() != n || as_a.size() != n) {
		ERR_PRINT("FightCore::run_pairs_by_handle: input array lengths mismatch");
		return out;
	}
	if (n == 0) {
		return out;
	}
	auto reg = fc_bridge::get_fighter_registry();
	if (!reg) {
		return out;
	}
	std::vector<std::shared_ptr<const fc::Profile>> keep_alive;
	std::vector<const fc::Profile *> prof_ptrs;
	std::vector<int32_t> a_idx;
	std::vector<int32_t> b_idx;
	if (!reg->resolve_pair_batch(a_handles.ptr(), b_handles.ptr(), static_cast<size_t>(n), keep_alive, prof_ptrs, a_idx,
				b_idx)) {
		return out; // stale or evicted handle: caller re-upserts and retries cleanly
	}
	const std::atomic<bool> *cancel_ptr = cancel.is_valid() ? &cancel->flag : nullptr;
	std::vector<double> scores;
	auto pool = fc_bridge::get_batch_pool();
	fc::run_pairs_batch(kref->k, prof_ptrs, a_idx.data(), b_idx.data(), seeds.ptr(), as_a.ptr(),
			static_cast<size_t>(n), threads, cancel_ptr, scores, pool.get());
	out.resize(n);
	double *dst = out.ptrw();
	for (int64_t i = 0; i < n; i++) {
		dst[i] = scores[static_cast<size_t>(i)];
	}
	return out;
}

Array FightCore::run_panels_by_handle(const Ref<NativeConstants> &kref, const Ref<NativeLadder> &ladder,
		const PackedInt32Array &handles, const PackedStringArray &ids, const PackedInt32Array &realms,
		const PackedByteArray &warms, const PackedInt32Array &start_ks, const PackedByteArray &coarses,
		const Array &counts_arr, const Dictionary &knobs, int64_t game_seed, int64_t season, int threads,
		const Ref<NativeBatchCancel> &cancel) {
	Array out;
	if (kref.is_null() || !kref->error.is_empty()) {
		ERR_PRINT("FightCore::run_panels_by_handle: constants handle missing or broken");
		return out;
	}
	if (ladder.is_null() || !ladder->error.is_empty() || ladder->data.realm_count() <= 0) {
		ERR_PRINT("FightCore::run_panels_by_handle: ladder handle missing or broken");
		return out;
	}
	const int64_t n = handles.size();
	if (n == 0) {
		return out;
	}
	if (ids.size() != n || realms.size() != n || warms.size() != n || start_ks.size() != n || coarses.size() != n
			|| (!counts_arr.is_empty() && counts_arr.size() != n)) {
		ERR_PRINT("FightCore::run_panels_by_handle: input array lengths mismatch");
		return out;
	}
	fc::PanelKnobs pk;
	if (!unpack_panel_knobs(knobs, pk)) {
		ERR_PRINT("FightCore::run_panels_by_handle: step/fights/bracket knobs must be >= 1");
		return out;
	}
	auto reg = fc_bridge::get_fighter_registry();
	if (!reg) {
		return out;
	}
	std::vector<std::shared_ptr<const fc::Profile>> keep_alive;
	std::vector<const fc::Profile *> prof_ptrs;
	std::vector<int32_t> local_idx;
	if (!reg->resolve_batch(handles.ptr(), static_cast<size_t>(n), keep_alive, prof_ptrs, local_idx)) {
		return out; // stale or evicted handle: caller re-upserts and retries cleanly
	}
	const int realm_count = ladder->data.realm_count();
	const int k_min = ladder->data.k_min;
	const int k_max = ladder->data.k_max;
	const int32_t *rptr = realms.ptr();
	const uint8_t *wptr = warms.ptr();
	const int32_t *skptr = start_ks.ptr();
	const uint8_t *cptr = coarses.ptr();
	const bool has_counts = !counts_arr.is_empty();

	std::vector<fc::PanelJobIn> native_jobs;
	native_jobs.reserve(static_cast<size_t>(n));
	for (int64_t i = 0; i < n; i++) {
		const int realm = rptr[i];
		const int start_k = skptr[i];
		if (realm < 0 || realm >= realm_count) {
			ERR_PRINT("FightCore::run_panels_by_handle: job realm out of range");
			return out;
		}
		if (start_k < k_min || start_k > k_max) {
			ERR_PRINT("FightCore::run_panels_by_handle: job start_k out of range");
			return out;
		}
		fc::PanelJobIn ji;
		ji.profile = prof_ptrs[static_cast<size_t>(local_idx[static_cast<size_t>(i)])];
		ji.id = from_godot_utf8(ids[i]);
		ji.realm = realm;
		ji.warm = (wptr[i] != 0);
		ji.start_k = start_k;
		ji.coarse = (cptr[i] != 0);
		if (has_counts) {
			unpack_counts_dict(counts_arr[static_cast<int>(i)], ji.counts);
		}
		native_jobs.push_back(std::move(ji));
	}

	const std::atomic<bool> *cancel_ptr = cancel.is_valid() ? &cancel->flag : nullptr;
	std::vector<fc::PanelJobOut> native_out;
	auto pool = fc_bridge::get_batch_pool();
	fc::run_panels_batch(kref->k, ladder->data, native_jobs, pk, game_seed, season, threads, cancel_ptr, native_out,
			pool.get());
	return pack_panel_results(native_out);
}

Dictionary FightCore::run_mirrors_by_handle(const Ref<NativeConstants> &kref, const PackedInt32Array &a_handles,
		const PackedInt32Array &b_handles, const PackedInt64Array &seeds, const PackedByteArray &swap_sides,
		int threads, const Ref<NativeBatchCancel> &cancel) {
	Dictionary out;
	if (kref.is_null() || !kref->error.is_empty()) {
		ERR_PRINT("FightCore::run_mirrors_by_handle: constants handle missing or broken");
		return out;
	}
	const int64_t n = a_handles.size();
	if (b_handles.size() != n || seeds.size() != n || swap_sides.size() != n) {
		ERR_PRINT("FightCore::run_mirrors_by_handle: input array lengths mismatch");
		return out;
	}
	if (n == 0) {
		out["win_codes"] = PackedByteArray();
		out["a_hp_frac"] = PackedFloat64Array();
		out["b_hp_frac"] = PackedFloat64Array();
		return out;
	}
	auto reg = fc_bridge::get_fighter_registry();
	if (!reg) {
		return out;
	}
	std::vector<std::shared_ptr<const fc::Profile>> keep_alive;
	std::vector<const fc::Profile *> prof_ptrs;
	std::vector<int32_t> a_idx;
	std::vector<int32_t> b_idx;
	if (!reg->resolve_pair_batch(a_handles.ptr(), b_handles.ptr(), static_cast<size_t>(n), keep_alive, prof_ptrs, a_idx,
				b_idx)) {
		return out;
	}
	const std::atomic<bool> *cancel_ptr = cancel.is_valid() ? &cancel->flag : nullptr;
	std::vector<fc::MirrorOut> mirrors;
	auto pool = fc_bridge::get_batch_pool();
	fc::run_mirrors_batch(kref->k, prof_ptrs, a_idx.data(), b_idx.data(), seeds.ptr(), swap_sides.ptr(),
			static_cast<size_t>(n), threads, cancel_ptr, mirrors, pool.get());
	PackedByteArray win_codes;
	PackedFloat64Array a_hp;
	PackedFloat64Array b_hp;
	win_codes.resize(n);
	a_hp.resize(n);
	b_hp.resize(n);
	uint8_t *wp = win_codes.ptrw();
	double *ahp = a_hp.ptrw();
	double *bhp = b_hp.ptrw();
	for (int64_t i = 0; i < n; i++) {
		const fc::MirrorOut &m = mirrors[static_cast<size_t>(i)];
		wp[i] = m.win_code;
		ahp[i] = m.a_hp_frac;
		bhp[i] = m.b_hp_frac;
	}
	out["win_codes"] = win_codes;
	out["a_hp_frac"] = a_hp;
	out["b_hp_frac"] = b_hp;
	return out;
}

PackedFloat64Array FightCore::rng_probe(int64_t seed, int n) {
	fc::Pcg32 g;
	g.seed(static_cast<uint64_t>(seed));
	PackedFloat64Array out;
	if (n > 0) {
		out.resize(n);
		for (int i = 0; i < n; i++) {
			out[i] = static_cast<double>(g.randf());
		}
	}
	return out;
}

int64_t FightCore::stable_hash_probe(const String &s) const {
	std::string utf8 = from_godot_utf8(s);
	return static_cast<int64_t>(fc::fnv1a_32(utf8.data(), utf8.size()));
}

PackedInt64Array FightCore::pair_seeds_batch(int64_t game_seed, int64_t season, const PackedStringArray &a_ids,
		const PackedStringArray &b_ids, const PackedInt32Array &indices) const {
	PackedInt64Array out;
	const int64_t n = a_ids.size();
	if (n == 0 || b_ids.size() != n || indices.size() != n) {
		return out;
	}
	out.resize(n);
	int64_t *dst = out.ptrw();
	const int32_t *idx_ptr = indices.ptr();
	const uint32_t prefix_h = fc::pair_seed_prefix(game_seed, season);
	for (int64_t i = 0; i < n; i++) {
		CharString ca = a_ids[i].utf8();
		CharString cb = b_ids[i].utf8();
		dst[i] = fc::pair_seed_from_prefix(prefix_h, ca.get_data(), static_cast<size_t>(ca.length()), cb.get_data(),
				static_cast<size_t>(cb.length()), idx_ptr[i]);
	}
	return out;
}
