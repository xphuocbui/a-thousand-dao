#include "fight_core.h"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>

#include <string>
#include <unordered_map>

using namespace godot;

namespace {

inline String to_godot_utf8(const std::string &s) {
	return String::utf8(s.c_str(), static_cast<int64_t>(s.size()));
}

inline std::string from_godot_utf8(const String &s) {
	CharString cs = s.utf8();
	return std::string(cs.get_data(), static_cast<size_t>(cs.length()));
}

// Thin Godot Variant adapter for the Godot-free pack_common.hpp unpacker.
struct GodotValAdapter {
	using Val = Variant;

	static bool is_nil(const Val &v) {
		return v.get_type() == Variant::NIL;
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

	static bool has(const Val &d, const char *key) {
		if (d.get_type() != Variant::DICTIONARY) {
			return false;
		}
		return Dictionary(d).has(String::utf8(key));
	}

	static Val get(const Val &d, const char *key) {
		if (d.get_type() != Variant::DICTIONARY) {
			return Variant();
		}
		Dictionary dd = d;
		String k = String::utf8(key);
		return dd.has(k) ? dd[k] : Variant();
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
		Dictionary dd = d;
		Array keys = dd.keys();
		for (int i = 0; i < keys.size(); i++) {
			std::string ks = from_godot_utf8(String(keys[i]));
			if (!fn(ks, dd[keys[i]])) {
				break;
			}
		}
	}

	template <typename Fn>
	static void for_each_elem(const Val &a, Fn &&fn) {
		Variant::Type t = a.get_type();
		if (t == Variant::ARRAY) {
			Array arr = a;
			for (int i = 0; i < arr.size(); i++) {
				if (!fn(arr[i])) {
					break;
				}
			}
		} else if (t == Variant::PACKED_FLOAT64_ARRAY) {
			PackedFloat64Array arr = a;
			for (int64_t i = 0; i < arr.size(); i++) {
				if (!fn(Variant(arr[i]))) {
					break;
				}
			}
		} else if (t == Variant::PACKED_STRING_ARRAY) {
			PackedStringArray arr = a;
			for (int64_t i = 0; i < arr.size(); i++) {
				if (!fn(Variant(arr[i]))) {
					break;
				}
			}
		} else if (t == Variant::PACKED_INT32_ARRAY) {
			PackedInt32Array arr = a;
			for (int64_t i = 0; i < arr.size(); i++) {
				if (!fn(Variant(arr[i]))) {
					break;
				}
			}
		} else if (t == Variant::PACKED_INT64_ARRAY) {
			PackedInt64Array arr = a;
			for (int64_t i = 0; i < arr.size(); i++) {
				if (!fn(Variant(arr[i]))) {
					break;
				}
			}
		}
	}
};

} // namespace

namespace fc_bridge {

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
		"pb_interrupt"
	};
	out.push_back(String(kinds[r.kind]));
	out.push_back(static_cast<int64_t>(r.t));
	out.push_back(String::chr(r.side));
	switch (r.kind) {
		case fc::LK_HIT:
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
	for (size_t i = 0; i < s.p->arts.size(); i++) {
		const fc::ArtDef &art = s.p->arts[i];
		if (!art.is_talisman) {
			continue;
		}
		int fired_n = (i < s.fired.size() ? s.fired[i] : 0) + (i < s.tal_extra_fired.size() ? s.tal_extra_fired[i] : 0);
		int stock_left = (i < s.art_stock.size()) ? s.art_stock[i] : art.talisman_stock;
		Dictionary item;
		item["slot"] = static_cast<int>(i);
		item["art_id"] = to_godot_utf8(art.id);
		const std::string &tpl = art.talisman_template.empty() ? art.id : art.talisman_template;
		item["template"] = to_godot_utf8(tpl);
		item["tier"] = art.talisman_tier;
		item["free_slot"] = art.talisman_free_slot;
		item["fired"] = fired_n;
		item["stock_start"] = art.talisman_stock;
		item["stock_left"] = stock_left;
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

void FightCore::_bind_methods() {
	ClassDB::bind_method(D_METHOD("pack_constants", "k"), &FightCore::pack_constants);
	ClassDB::bind_method(D_METHOD("pack_profile", "k", "p"), &FightCore::pack_profile);
	ClassDB::bind_method(D_METHOD("rng_probe", "seed", "n"), &FightCore::rng_probe);
	ClassDB::bind_method(D_METHOD("is_debug_build"), &FightCore::is_debug_build);
	ClassDB::bind_method(D_METHOD("run", "a", "b", "k", "seed", "fixed_order", "setup", "log_enabled"),
			&FightCore::run);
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
