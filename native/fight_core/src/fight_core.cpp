#include "fight_core.h"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>

#include <algorithm>
#include <memory>
#include <string>
#include <unordered_map>

using namespace godot;

namespace {

// Safe Dictionary reader that records the first missing or malformed key instead of crashing.
struct Reader {
	String err;

	bool ok() const { return err.is_empty(); }

	bool has(const Dictionary &d, const char *key) const {
		return d.has(String(key));
	}

	double num(const Dictionary &d, const char *key) {
		String k(key);
		if (!d.has(k)) {
			fail(String("missing key: ") + k);
			return 0.0;
		}
		return static_cast<double>(d[k]);
	}

	double num_or(const Dictionary &d, const char *key, double def) const {
		String k(key);
		if (!d.has(k) || d[k].get_type() == Variant::NIL) {
			return def;
		}
		return static_cast<double>(d[k]);
	}

	bool flag(const Dictionary &d, const char *key) const {
		String k(key);
		return d.has(k) && d[k].get_type() != Variant::NIL ? static_cast<bool>(d[k]) : false;
	}

	bool flag_or(const Dictionary &d, const char *key, bool def) const {
		String k(key);
		if (!d.has(k) || d[k].get_type() == Variant::NIL) {
			return def;
		}
		return static_cast<bool>(d[k]);
	}

	bool read_doubles(const Dictionary &d, const char *key, std::vector<double> &dst, int want) {
		String k(key);
		if (!d.has(k)) {
			fail(String("missing key: ") + k);
			return false;
		}
		Variant v = d[k];
		dst.clear();
		if (v.get_type() == Variant::PACKED_FLOAT64_ARRAY) {
			PackedFloat64Array a = v;
			dst.reserve(static_cast<size_t>(a.size()));
			for (int i = 0; i < a.size(); i++) {
				dst.push_back(a[i]);
			}
		} else if (v.get_type() == Variant::ARRAY) {
			Array a = v;
			dst.reserve(static_cast<size_t>(a.size()));
			for (int i = 0; i < a.size(); i++) {
				dst.push_back(static_cast<double>(a[i]));
			}
		} else {
			fail(String("expected array for key: ") + k);
			return false;
		}
		if (want >= 0 && static_cast<int>(dst.size()) != want) {
			fail(String("bad length: ") + k);
			return false;
		}
		return true;
	}

	bool read_strings(const Variant &v, std::vector<std::string> &dst) {
		dst.clear();
		if (v.get_type() == Variant::PACKED_STRING_ARRAY) {
			PackedStringArray a = v;
			dst.reserve(static_cast<size_t>(a.size()));
			for (int i = 0; i < a.size(); i++) {
				dst.push_back(a[i].utf8().get_data());
			}
			return true;
		}
		if (v.get_type() == Variant::ARRAY) {
			Array a = v;
			dst.reserve(static_cast<size_t>(a.size()));
			for (int i = 0; i < a.size(); i++) {
				dst.push_back(String(a[i]).utf8().get_data());
			}
			return true;
		}
		return false;
	}

	void fail(const String &msg) {
		if (err.is_empty()) {
			err = msg;
		}
	}
};

void add_dense_tag(fc::Constants &k, const std::string &tag) {
	if (tag.empty()) {
		return;
	}
	if (k.tag_index.find(tag) == k.tag_index.end()) {
		int32_t id = static_cast<int32_t>(k.tag_names.size());
		k.tag_names.push_back(tag);
		k.tag_index.emplace(tag, id);
	}
}

void apply_status_extra(const fc::Constants &k, const Dictionary &ex, fc::StatusSpec &sp) {
	if (ex.has("dur")) {
		sp.dur_mode = ex["dur"].get_type() == Variant::NIL ? 1 : 2;
		sp.dur = sp.dur_mode == 2 ? static_cast<double>(ex["dur"]) : 0.0;
	}
	if (ex.has("cap")) {
		sp.cap_mode = ex["cap"].get_type() == Variant::NIL ? 1 : 2;
		sp.cap = sp.cap_mode == 2 ? static_cast<double>(ex["cap"]) : 0.0;
	}
	if (ex.has("layer")) {
		sp.has_layer = true;
		sp.layer = static_cast<int>(ex["layer"]);
	}
	if (ex.has("tag")) {
		sp.has_tag = true;
		sp.tag = k.intern_tag(String(ex["tag"]).utf8().get_data());
	}
	if (ex.has("crossing")) {
		sp.has_crossing = true;
		sp.crossing = static_cast<bool>(ex["crossing"]);
	}
	if (ex.has("no_lockout")) {
		sp.has_no_lockout = true;
		sp.no_lockout = static_cast<bool>(ex["no_lockout"]);
	}
	if (ex.has("every") && ex["every"].get_type() != Variant::NIL) {
		sp.has_every = true;
		sp.every = static_cast<double>(ex["every"]);
	}
}

// ---------------------------------------------------------------- Slice 2..5a Effect vocabulary parsers (strict refusal)
bool parse_event_id(const std::string &s, fc::EventId &out) {
	static const struct {
		const char *name;
		fc::EventId id;
	} kEvents[] = {
		{ "always", fc::EV_ALWAYS },
		{ "fight_start", fc::EV_FIGHT_START },
		{ "pulse", fc::EV_PULSE },
		{ "art_fired", fc::EV_ART_FIRED },
		{ "hit_landed", fc::EV_HIT_LANDED },
		{ "crit", fc::EV_CRIT },
		{ "evaded", fc::EV_EVADED },
		{ "was_evaded", fc::EV_WAS_EVADED },
		{ "was_hit", fc::EV_WAS_HIT },
		{ "hit_stopped", fc::EV_HIT_STOPPED },
		{ "tick_dealt", fc::EV_TICK_DEALT },
		{ "tick_taken", fc::EV_TICK_TAKEN },
		{ "heal_restored", fc::EV_HEAL_RESTORED },
		{ "healed", fc::EV_HEAL_RESTORED },
		{ "heal_overflow", fc::EV_HEAL_OVERFLOW },
		{ "overflow", fc::EV_OVERFLOW },
		{ "foe_ward_paid", fc::EV_FOE_WARD_PAID },
		{ "foe_cost_extra", fc::EV_FOE_COST_EXTRA },
		{ "shield_broken", fc::EV_SHIELD_BROKEN },
		{ "status_applied", fc::EV_STATUS_APPLIED },
		{ "cleansed", fc::EV_CLEANSED },
		{ "soul_hit", fc::EV_SOUL_HIT },
		{ "buff_gained", fc::EV_BUFF_GAINED },
		{ "batch_ended", fc::EV_BATCH_ENDED },
		{ "batch_expired", fc::EV_BATCH_ENDED },
		{ "blocked", fc::EV_BLOCKED },
		{ "ward_absorbed", fc::EV_WARD_ABSORBED },
		{ "wounded", fc::EV_WOUNDED },
		{ "broken", fc::EV_BROKEN },
		{ "escape_failed", fc::EV_ESCAPE_FAILED },
		{ "qi_drained", fc::EV_QI_DRAINED },
		{ "down", fc::EV_DOWN },
		{ "refused", fc::EV_REFUSED },
		{ "step_unlocked", fc::EV_STEP_UNLOCKED },
		{ "empowered", fc::EV_EMPOWERED },
		{ "kill", fc::EV_KILL },
		{ "pill_burned", fc::EV_PILL_BURNED },
		{ "soul_taken", fc::EV_SOUL_TAKEN },
		{ "decoy_struck", fc::EV_DECOY_STRUCK },
	};
	for (const auto &e : kEvents) {
		if (s == e.name) {
			out = e.id;
			return true;
		}
	}
	return false;
}

bool parse_mod_key(const std::string &s, fc::ModKeyId &out) {
	static const struct {
		const char *name;
		fc::ModKeyId id;
	} kModKeys[] = {
		{ "L1", fc::MK_L1 },
		{ "L2", fc::MK_L2 },
		{ "L3", fc::MK_L3 },
		{ "L4", fc::MK_L4 },
		{ "L5", fc::MK_L5 },
		{ "dmg_more", fc::MK_DMG_MORE },
		{ "crit", fc::MK_CRIT },
		{ "crit_mult", fc::MK_CRIT_MULT },
		{ "evade", fc::MK_EVADE },
		{ "acc", fc::MK_ACC },
		{ "resist", fc::MK_RESIST },
		{ "pen", fc::MK_PEN },
		{ "pierce", fc::MK_PIERCE },
		{ "block", fc::MK_BLOCK },
		{ "tick_block", fc::MK_TICK_BLOCK },
		{ "bypass", fc::MK_BYPASS },
		{ "ward_bill", fc::MK_WARD_BILL },
		{ "art_speed", fc::MK_ART_SPEED },
		{ "basic_speed", fc::MK_BASIC_SPEED },
		{ "opening_haste", fc::MK_OPENING_HASTE },
		{ "basic_coef", fc::MK_BASIC_COEF },
		{ "cost_red", fc::MK_COST_RED },
		{ "hp_cost_red", fc::MK_HP_COST_RED },
		{ "art_cost_hp", fc::MK_ART_COST_HP },
		{ "blood_cast", fc::MK_BLOOD_CAST },
		{ "shield_pays", fc::MK_SHIELD_PAYS },
		{ "regen", fc::MK_REGEN },
		{ "no_regen", fc::MK_NO_REGEN },
		{ "hregen", fc::MK_HREGEN },
		{ "hregen_inc", fc::MK_HREGEN_INC },
		{ "healing", fc::MK_HEALING },
		{ "heal_taken", fc::MK_HEAL_TAKEN },
		{ "heal_cap", fc::MK_HEAL_CAP },
		{ "gain_on_hit", fc::MK_GAIN_ON_HIT },
		{ "leech_qi", fc::MK_LEECH_QI },
		{ "leech_hp", fc::MK_LEECH_HP },
		{ "dampen_taken", fc::MK_DAMPEN_TAKEN },
		{ "soul_res", fc::MK_SOUL_RES },
		{ "foe_soul_res", fc::MK_FOE_SOUL_RES },
		{ "x_soul", fc::MK_X_SOUL },
		{ "stack_grant", fc::MK_STACK_GRANT },
		{ "stack_dur", fc::MK_STACK_DUR },
		{ "status_dur", fc::MK_STATUS_DUR },
		{ "status_resist", fc::MK_STATUS_RESIST },
		{ "timer_resist", fc::MK_TIMER_RESIST },
		{ "curse_effect", fc::MK_CURSE_EFFECT },
		{ "curse_fast", fc::MK_CURSE_FAST },
		{ "companion_speed", fc::MK_COMPANION_SPEED },
		{ "companion_power", fc::MK_COMPANION_POWER },
		{ "shield_hold", fc::MK_SHIELD_HOLD },
		{ "qi_on_crit", fc::MK_QI_ON_CRIT },
		{ "cast_ward_dur", fc::MK_CAST_WARD_DUR },
		{ "escape", fc::MK_ESCAPE },
		{ "lock", fc::MK_LOCK },
		{ "talisman_fast", fc::MK_TALISMAN_FAST },
		{ "ward_pct", fc::MK_WARD_PCT },
		{ "no_block", fc::MK_NO_BLOCK },
		{ "ignore_block", fc::MK_IGNORE_BLOCK },
		{ "no_body_shield", fc::MK_NO_BODY_SHIELD },
		{ "no_evade", fc::MK_NO_EVADE },
		{ "no_gain_on_hit", fc::MK_NO_GAIN_ON_HIT },
		{ "sure_crit", fc::MK_SURE_CRIT },
		{ "crit_cap_to", fc::MK_CRIT_CAP_TO },
		{ "speed_locked", fc::MK_SPEED_LOCKED },
		{ "overheat", fc::MK_OVERHEAT },
		{ "status_immune", fc::MK_STATUS_IMMUNE },
		{ "tick_to_heal", fc::MK_TICK_TO_HEAL },
		{ "counted_crit", fc::MK_COUNTED_CRIT },
		{ "delay_immune", fc::MK_DELAY_IMMUNE },
		{ "reflect_first", fc::MK_REFLECT_FIRST },
		{ "stack_more", fc::MK_STACK_MORE },
		{ "unmoved", fc::MK_UNMOVED },
		{ "counted_curse_per", fc::MK_COUNTED_CURSE_PER },
		{ "next_art_cost", fc::MK_NEXT_ART_COST },
		{ "ward_fixed", fc::MK_WARD_FIXED },
		{ "soul_reflect", fc::MK_SOUL_REFLECT },
		{ "curse_reflect", fc::MK_CURSE_REFLECT },
	};
	for (const auto &m : kModKeys) {
		if (s == m.name) {
			out = m.id;
			return true;
		}
	}
	return false;
}

bool parse_ctx_kind(const std::string &s, int &out) {
	if (s == "art") {
		out = fc::CK_ART;
	} else if (s == "basic") {
		out = fc::CK_BASIC;
	} else if (s == "companion") {
		out = fc::CK_COMPANION;
	} else if (s == "trigger") {
		out = fc::CK_TRIGGER;
	} else if (s == "buff") {
		out = fc::CK_BUFF;
	} else if (s == "debuff") {
		out = fc::CK_DEBUFF;
	} else if (s == "curse") {
		out = fc::CK_CURSE;
	} else if (s == "tick") {
		out = fc::CK_TICK;
	} else if (s == "pulse") {
		out = fc::CK_PULSE;
	} else if (s == "phu_bao") {
		out = fc::CK_PHU_BAO;
	} else {
		return false;
	}
	return true;
}

bool parse_cond_op(const std::string &s, fc::CondOp &out) {
	if (s == ">=") {
		out = fc::OP_GE;
	} else if (s == ">") {
		out = fc::OP_GT;
	} else if (s == "<=") {
		out = fc::OP_LE;
	} else if (s == "<") {
		out = fc::OP_LT;
	} else if (s == "==") {
		out = fc::OP_EQ;
	} else if (s == "!=") {
		out = fc::OP_NE;
	} else {
		return false;
	}
	return true;
}

bool parse_verb_id(const std::string &s, fc::VerbId &out) {
	static const struct {
		const char *name;
		fc::VerbId id;
	} kVerbs[] = {
		{ "mod", fc::V_MOD },
		{ "gain_qi", fc::V_GAIN_QI },
		{ "heal", fc::V_HEAL },
		{ "free_hit", fc::V_FREE_HIT },
		{ "stacks", fc::V_STACKS },
		{ "status", fc::V_STATUS },
		{ "cleanse", fc::V_CLEANSE },
		{ "refund", fc::V_REFUND },
		{ "burn_qi", fc::V_BURN_QI },
		{ "shield", fc::V_SHIELD },
		{ "self_hit", fc::V_SELF_HIT },
		{ "emit", fc::V_EMIT },
		{ "counter", fc::V_COUNTER },
		{ "bank", fc::V_BANK },
		{ "timer", fc::V_TIMER },
		{ "state", fc::V_STATE },
		{ "summon", fc::V_SUMMON },
		{ "fire_art", fc::V_FIRE_ART },
		{ "consume", fc::V_CONSUME },
		{ "strip", fc::V_STRIP },
		{ "refresh", fc::V_REFRESH },
		{ "protect", fc::V_PROTECT },
		{ "store_damage", fc::V_STORE_DAMAGE },
		{ "return_damage", fc::V_RETURN_DAMAGE },
		{ "cull", fc::V_CULL },
		{ "refuse_down", fc::V_REFUSE_DOWN },
		{ "last_act", fc::V_LAST_ACT },
		{ "stop_clock", fc::V_STOP_CLOCK },
		{ "last_act_window", fc::V_LAST_ACT_WINDOW },
		{ "burn_pill", fc::V_BURN_PILL },
		{ "move_own_debuffs", fc::V_MOVE_OWN_DEBUFFS },
		{ "meter", fc::V_METER },
		{ "ward_grow", fc::V_WARD_GROW },
		{ "release_ward", fc::V_RELEASE_WARD },
		{ "decoy", fc::V_DECOY },
	};
	for (const auto &v : kVerbs) {
		if (s == v.name) {
			out = v.id;
			return true;
		}
	}
	return false;
}

bool parse_event_field(const std::string &s, fc::EventFieldId &out) {
	static const struct {
		const char *name;
		fc::EventFieldId id;
	} kFields[] = {
		{ "amount", fc::EF_AMOUNT },
		{ "share", fc::EF_SHARE },
		{ "overflow", fc::EF_OVERFLOW },
		{ "cost", fc::EF_COST },
		{ "hp_paid_share", fc::EF_HP_PAID_SHARE },
		{ "crit", fc::EF_CRIT },
		{ "stopped", fc::EF_STOPPED },
		{ "emitted", fc::EF_EMITTED },
		{ "stacks", fc::EF_STACKS },
		{ "qi", fc::EF_QI },
		{ "rekindled", fc::EF_REKINDLED },
		{ "stance_ward", fc::EF_STANCE_WARD },
		{ "slot", fc::EF_SLOT },
		{ "in_turn", fc::EF_IN_TURN },
		{ "movement", fc::EF_MOVEMENT },
		{ "step", fc::EF_STEP },
		{ "grade", fc::EF_GRADE },
		{ "failed", fc::EF_FAILED },
		{ "reflected", fc::EF_REFLECTED },
		{ "strip", fc::EF_STRIP },
		{ "talisman_ward", fc::EF_TALISMAN_WARD },
	};
	for (const auto &f : kFields) {
		if (s == f.name) {
			out = f.id;
			return true;
		}
	}
	return false;
}

bool is_filter_key(const std::string &s) {
	return s == "tags" || s == "not_tags" || s == "not_art_id" || s == "is_crit" || s == "dtype" || s == "element"
			|| s == "kind" || s == "status" || s == "art_id" || s == "source" || s == "group";
}

bool is_temp_mod_filter_key(const std::string &s) {
	return s == "dtype" || s == "element" || s == "tags" || s == "kind";
}

bool is_next_cost_filter_key(const std::string &s) {
	return s == "group" || s == "tags" || s == "element" || s == "dtype" || s == "art_id";
}

bool unpack_filter_key(const fc::Constants &k, const std::string &fk, const Variant &val, fc::FilterDef &dst,
		String &err) {
	Reader r;
	if (fk == "tags") {
		std::vector<std::string> raw;
		if (val.get_type() == Variant::STRING || val.get_type() == Variant::STRING_NAME) {
			raw.push_back(String(val).utf8().get_data());
		} else if (!r.read_strings(val, raw)) {
			err = "filter tags must be a string array";
			return false;
		}
		dst.has_tags = true;
		dst.has_any = true;
		dst.tags.clear();
		for (const std::string &ts : raw) {
			dst.tags.push_back(k.intern_tag(ts));
		}
		return true;
	}
	if (fk == "not_tags") {
		std::vector<std::string> raw;
		if (val.get_type() == Variant::STRING || val.get_type() == Variant::STRING_NAME) {
			raw.push_back(String(val).utf8().get_data());
		} else if (!r.read_strings(val, raw)) {
			err = "filter not_tags must be a string array";
			return false;
		}
		dst.has_not_tags = true;
		dst.has_any = true;
		dst.not_tags.clear();
		for (const std::string &ts : raw) {
			dst.not_tags.push_back(k.intern_tag(ts));
		}
		return true;
	}
	if (fk == "not_art_id") {
		std::vector<std::string> raw;
		if (val.get_type() == Variant::STRING || val.get_type() == Variant::STRING_NAME) {
			raw.push_back(String(val).utf8().get_data());
		} else if (!r.read_strings(val, raw)) {
			err = "filter not_art_id must be a string or string array";
			return false;
		}
		dst.has_not_art_id = true;
		dst.has_any = true;
		dst.not_art_ids.clear();
		for (const std::string &as : raw) {
			dst.not_art_ids.push_back(fc::fnv1a_64(as));
		}
		return true;
	}
	if (fk == "is_crit") {
		dst.has_is_crit = true;
		dst.has_any = true;
		dst.is_crit = static_cast<bool>(val);
		return true;
	}
	if (fk == "dtype") {
		int dt = fc_bridge::index_of_name(k.dt_names, String(val));
		if (dt < 0) {
			err = String("filter unknown dtype: ") + String(val);
			return false;
		}
		dst.has_dtype = true;
		dst.has_any = true;
		dst.dtype = dt;
		return true;
	}
	if (fk == "element") {
		int el = fc_bridge::index_of_name(k.el_names, String(val));
		if (el < 0) {
			err = String("filter unknown element: ") + String(val);
			return false;
		}
		dst.has_element = true;
		dst.has_any = true;
		dst.element = el;
		return true;
	}
	if (fk == "kind") {
		std::string ks = String(val).utf8().get_data();
		int ck = fc::CK_NONE;
		if (!parse_ctx_kind(ks, ck)) {
			err = String("filter unknown kind: ") + String(val);
			return false;
		}
		dst.has_kind = true;
		dst.has_any = true;
		dst.kind = ck;
		return true;
	}
	if (fk == "status") {
		std::string ss = String(val).utf8().get_data();
		dst.has_status = true;
		dst.has_any = true;
		dst.status_hash = fc::fnv1a_64(ss);
		return true;
	}
	if (fk == "art_id") {
		std::string as = String(val).utf8().get_data();
		dst.has_art_id = true;
		dst.has_any = true;
		dst.art_id_hash = fc::fnv1a_64(as);
		return true;
	}
	if (fk == "source") {
		std::string ss = String(val).utf8().get_data();
		dst.has_source = true;
		dst.has_any = true;
		dst.source_hash = fc::fnv1a_64(ss);
		return true;
	}
	if (fk == "group") {
		std::string gs = String(val).utf8().get_data();
		dst.has_group = true;
		dst.has_any = true;
		dst.group_hash = fc::fnv1a_64(gs);
		return true;
	}
	err = String("unknown filter key: ") + String(fk.c_str());
	return false;
}

bool unpack_filter(const fc::Constants &k, const Dictionary &fd, fc::FilterDef &dst, String &err) {
	Array keys = fd.keys();
	for (int i = 0; i < keys.size(); i++) {
		std::string fk = String(keys[i]).utf8().get_data();
		if (!unpack_filter_key(k, fk, fd[keys[i]], dst, err)) {
			return false;
		}
	}
	return true;
}

bool unpack_read(const fc::Constants &k, const std::unordered_map<std::string, int> &counter_index,
		const Dictionary &rd, fc::ReadDef &out, String &err) {
	if (!rd.has("side") || !rd.has("key")) {
		err = "read missing side or key";
		return false;
	}
	out = fc::ReadDef();
	out.side = static_cast<int>(rd["side"]);
	std::string key = String(rd["key"]).utf8().get_data();
	std::string param = (rd.has("param") && rd["param"].get_type() != Variant::NIL)
			? std::string(String(rd["param"]).utf8().get_data())
			: std::string();
	int64_t window_ms = (rd.has("window_ms") && rd["window_ms"].get_type() != Variant::NIL)
			? static_cast<int64_t>(rd["window_ms"])
			: 0;
	std::string what = (rd.has("what") && rd["what"].get_type() != Variant::NIL)
			? std::string(String(rd["what"]).utf8().get_data())
			: std::string();

	if (out.side == 2) {
		if (key == "time") {
			out.key = fc::RK_TIME;
			return true;
		}
		if (key == "tag") {
			out.key = fc::RK_TAG;
			out.tag_id = k.intern_tag(param);
			return true;
		}
		if (key == "cycle") {
			if (window_ms < 1) {
				err = "cycle readable requires window_ms >= 1";
				return false;
			}
			out.key = fc::RK_CYCLE;
			out.window_ms = window_ms;
			return true;
		}
		if (key == "event") {
			fc::EventFieldId fid = fc::EF_NONE;
			if (!parse_event_field(param, fid)) {
				err = String("unknown event readable: event.") + String(param.c_str());
				return false;
			}
			out.key = fc::RK_EVENT;
			out.event_field = fid;
			return true;
		}
		err = String("unknown no-side readable: ") + String(key.c_str());
		return false;
	}

	if (out.side != 0 && out.side != 1) {
		err = String("read invalid side: ") + String::num_int64(out.side);
		return false;
	}

	if (key == "hp_share") {
		out.key = fc::RK_HP_SHARE;
	} else if (key == "hp_missing_share") {
		out.key = fc::RK_HP_MISSING_SHARE;
	} else if (key == "qi_share") {
		out.key = fc::RK_QI_SHARE;
	} else if (key == "qi_missing_share") {
		out.key = fc::RK_QI_MISSING_SHARE;
	} else if (key == "buff") {
		int el = fc_bridge::index_of_name(k.el_names, String(param.c_str()));
		if (el < 0) {
			err = String("read buff unknown element: ") + String(param.c_str());
			return false;
		}
		out.key = fc::RK_BUFF;
		out.el = el;
	} else if (key == "debuff") {
		int el = fc_bridge::index_of_name(k.el_names, String(param.c_str()));
		if (el < 0) {
			err = String("read debuff unknown element: ") + String(param.c_str());
			return false;
		}
		out.key = fc::RK_DEBUFF;
		out.el = el;
	} else if (key == "status") {
		int sid = fc_bridge::index_of_status(k, String(param.c_str()));
		if (sid < 0) {
			err = String("read status unknown status: ") + String(param.c_str());
			return false;
		}
		out.key = fc::RK_STATUS;
		out.sid = sid;
	} else if (key == "counter") {
		out.key = fc::RK_COUNTER;
		out.str_hash = fc::fnv1a_64(param);
		out.own_counter_idx = -1;
		if (out.side == 0) {
			auto it = counter_index.find(param);
			if (it != counter_index.end()) {
				out.own_counter_idx = it->second;
			}
		}
	} else if (key == "distinct_statuses") {
		out.key = fc::RK_DISTINCT_STATUSES;
	} else if (key == "fired") {
		out.key = fc::RK_FIRED;
	} else if (key == "curses") {
		out.key = fc::RK_CURSES;
	} else if (key == "ward_paid") {
		out.key = fc::RK_WARD_PAID;
	} else if (key == "body_shield_share") {
		out.key = fc::RK_BODY_SHIELD_SHARE;
	} else if (key == "boss") {
		out.key = fc::RK_BOSS;
	} else if (key == "tam_ma") {
		out.key = fc::RK_TAM_MA;
	} else if (key == "buff_elements") {
		out.key = fc::RK_BUFF_ELEMENTS;
	} else if (key == "evade") {
		out.key = fc::RK_EVADE;
	} else if (key == "since_hit") {
		out.key = fc::RK_SINCE_HIT;
	} else if (key == "hp_max_lead") {
		out.key = fc::RK_HP_MAX_LEAD;
	} else if (key == "state.any") {
		out.key = fc::RK_STATE_ANY;
	} else if (key == "state") {
		out.key = fc::RK_STATE;
		out.str_hash = fc::fnv1a_64(param);
	} else if (key == "fired_within") {
		out.key = fc::RK_FIRED_WITHIN;
		out.window_ms = window_ms;
		if (what == "all") {
			out.what = fc::FW_ALL;
		} else if (what == "tag") {
			out.what = fc::FW_TAG;
			out.tag_id = k.intern_tag(param);
		} else if (what == "group") {
			out.what = fc::FW_GROUP;
			out.str_hash = fc::fnv1a_64(param);
		} else if (what == "art") {
			out.what = fc::FW_ART;
			out.str_hash = fc::fnv1a_64(param);
		} else {
			err = String("fired_within unknown what: ") + String(what.c_str());
			return false;
		}
	} else if (key == "since") {
		out.key = fc::RK_SINCE;
		out.str_hash = fc::fnv1a_64(param);
	} else if (key == "step") {
		out.key = fc::RK_STEP;
		out.str_hash = fc::fnv1a_64(param);
	} else if (key == "lost_last") {
		out.key = fc::RK_LOST_LAST;
		out.lost_last_hp = (param == "hp");
		out.window_ms = window_ms;
	} else if (key == "composed") {
		out.key = fc::RK_COMPOSED;
	} else if (key == "composed_time") {
		out.key = fc::RK_COMPOSED_TIME;
	} else if (key == "pressing") {
		out.key = fc::RK_PRESSING;
	} else if (key == "foe_pressed") {
		out.key = fc::RK_FOE_PRESSED;
	} else if (key == "since_act") {
		out.key = fc::RK_SINCE_ACT;
	} else if (key == "field_up") {
		out.key = fc::RK_FIELD_UP;
	} else if (key == "broken") {
		out.key = fc::RK_BROKEN;
	} else if (key == "wounded") {
		out.key = fc::RK_WOUNDED;
	} else if (key == "counter_hours") {
		out.key = fc::RK_COUNTER_HOURS;
		out.str_hash = fc::fnv1a_64(param);
		out.own_counter_idx = -1;
		if (out.side == 0) {
			auto it = counter_index.find(param);
			if (it != counter_index.end()) {
				out.own_counter_idx = it->second;
			}
		}
	} else if (key == "counter_this_hour") {
		out.key = fc::RK_COUNTER_THIS_HOUR;
		out.str_hash = fc::fnv1a_64(param);
		out.own_counter_idx = -1;
		if (out.side == 0) {
			auto it = counter_index.find(param);
			if (it != counter_index.end()) {
				out.own_counter_idx = it->second;
			}
		}
	} else if (key == "cleansable") {
		out.key = fc::RK_CLEANSABLE;
	} else if (key == "tech_layer") {
		out.key = fc::RK_TECH_LAYER;
		out.str_hash = fc::fnv1a_64(param);
	} else if (key == "ward_share") {
		out.key = fc::RK_WARD_SHARE;
	} else if (key == "ward_peak") {
		out.key = fc::RK_WARD_PEAK;
	} else if (key == "ward_of_peak") {
		out.key = fc::RK_WARD_OF_PEAK;
	} else {
		err = String("unknown or unported readable: ") + String(key.c_str());
		return false;
	}
	return true;
}

bool unpack_cond(const fc::Constants &k, const std::unordered_map<std::string, int> &counter_index,
		const Dictionary &cd, fc::CondDef &out, String &err) {
	Reader r;
	out = fc::CondDef();
	out.is_any = r.flag(cd, "is_any");
	if (out.is_any) {
		if (!cd.has("any") || cd["any"].get_type() != Variant::ARRAY) {
			err = "any condition missing any array";
			return false;
		}
		Array subs = cd["any"];
		out.any.reserve(static_cast<size_t>(subs.size()));
		for (int i = 0; i < subs.size(); i++) {
			if (subs[i].get_type() != Variant::DICTIONARY) {
				err = "any sub-condition must be a Dictionary";
				return false;
			}
			fc::CondDef sub;
			if (!unpack_cond(k, counter_index, subs[i], sub, err)) {
				return false;
			}
			out.any.push_back(std::move(sub));
		}
		return true;
	}
	if (!cd.has("read") || cd["read"].get_type() != Variant::DICTIONARY) {
		err = "condition missing read Dictionary";
		return false;
	}
	if (!unpack_read(k, counter_index, cd["read"], out.read, err)) {
		return false;
	}
	std::string op_s = (cd.has("op") && cd["op"].get_type() != Variant::NIL)
			? std::string(String(cd["op"]).utf8().get_data())
			: std::string(">=");
	if (!parse_cond_op(op_s, out.op)) {
		err = String("unknown condition op: ") + String(op_s.c_str());
		return false;
	}
	out.value = r.num_or(cd, "value", 0.0);
	return true;
}

bool unpack_scale(const fc::Constants &k, const std::unordered_map<std::string, int> &counter_index,
		const Dictionary &sd, fc::ScaleDef &out, String &err) {
	Reader r;
	out = fc::ScaleDef();
	if (!sd.has("read") || sd["read"].get_type() != Variant::DICTIONARY) {
		err = "scale missing read Dictionary";
		return false;
	}
	if (!unpack_read(k, counter_index, sd["read"], out.read, err)) {
		return false;
	}
	out.per = r.num_or(sd, "per", 1.0);
	if (out.per == 0.0) {
		err = "scale per cannot be 0";
		return false;
	}
	if (sd.has("do_floor") && sd["do_floor"].get_type() != Variant::NIL) {
		out.do_floor = static_cast<bool>(sd["do_floor"]);
	} else {
		out.do_floor = r.flag_or(sd, "floor", true);
	}
	if (sd.has("has_cap") && sd["has_cap"].get_type() != Variant::NIL) {
		out.has_cap = static_cast<bool>(sd["has_cap"]);
	} else {
		out.has_cap = sd.has("cap") && sd["cap"].get_type() != Variant::NIL;
	}
	out.cap = out.has_cap ? r.num_or(sd, "cap", 0.0) : 0.0;
	return true;
}

bool unpack_action(const fc::Constants &k, const std::unordered_map<std::string, int> &counter_index,
		const std::unordered_map<std::string, int> &state_index,
		const std::unordered_map<std::string, int> &meter_index, const Dictionary &ad, fc::ActionDef &out,
		String &err) {
	Reader r;
	out = fc::ActionDef();
	if (!ad.has("verb")) {
		err = "action missing verb";
		return false;
	}
	std::string verb_s = String(ad["verb"]).utf8().get_data();
	if (!parse_verb_id(verb_s, out.verb)) {
		err = String("unknown or unported verb: ") + String(verb_s.c_str());
		return false;
	}
	if (out.verb != fc::V_CONSUME && out.verb != fc::V_METER && ad.has("then") && ad["then"].get_type() == Variant::ARRAY
			&& Array(ad["then"]).size() > 0) {
		err = String("action ") + String(verb_s.c_str()) + " has unexpected non-empty 'then'";
		return false;
	}
	if (out.verb != fc::V_METER && ad.has("otherwise") && ad["otherwise"].get_type() == Variant::ARRAY
			&& Array(ad["otherwise"]).size() > 0) {
		err = String("action ") + String(verb_s.c_str()) + " has unexpected non-empty 'otherwise'";
		return false;
	}
	Dictionary arg;
	if (ad.has("arg") && ad["arg"].get_type() == Variant::DICTIONARY) {
		arg = ad["arg"];
	}

	switch (out.verb) {
		case fc::V_MOD: {
			if (!ad.has("arg") || ad["arg"].get_type() != Variant::DICTIONARY) {
				err = "mod action requires Dictionary arg";
				return false;
			}
			Array keys = arg.keys();
			for (int i = 0; i < keys.size(); i++) {
				std::string ks = String(keys[i]).utf8().get_data();
				Variant v = arg[keys[i]];
				if (ks == "for") {
					out.mod_dur = v.get_type() == Variant::NIL ? 0.0 : static_cast<double>(v);
				} else if (ks == "stack") {
					out.mod_stack = static_cast<bool>(v);
				} else if (is_filter_key(ks)) {
					if (!unpack_filter_key(k, ks, v, out.mod_filt, err)) {
						return false;
					}
					if (is_temp_mod_filter_key(ks)) {
						if (!unpack_filter_key(k, ks, v, out.temp_mod_filt, err)) {
							return false;
						}
					}
					if (is_next_cost_filter_key(ks)) {
						if (!unpack_filter_key(k, ks, v, out.next_cost_filt, err)) {
							return false;
						}
					}
				} else {
					fc::ModKeyId mk = fc::MK_L1;
					if (!parse_mod_key(ks, mk)) {
						err = String("unknown or unported mod key: ") + String(ks.c_str());
						return false;
					}
					double mv = static_cast<double>(v);
					if (mk == fc::MK_NEXT_ART_COST) {
						out.has_next_art_cost = true;
						out.next_art_cost = mv;
					} else if (mk == fc::MK_SOUL_REFLECT) {
						out.has_soul_reflect = true;
						out.soul_reflect = mv;
					} else if (mk == fc::MK_CURSE_REFLECT) {
						out.has_curse_reflect = true;
						out.curse_reflect = mv;
					}
					out.mod_entries.push_back(fc::ModKV{ mk, mv });
				}
			}
			return true;
		}
		case fc::V_GAIN_QI: {
			std::string of_s = (arg.has("of") && arg["of"].get_type() != Variant::NIL)
					? std::string(String(arg["of"]).utf8().get_data())
					: std::string();
			out.of_amount = (of_s == "amount");
			out.share = r.num_or(arg, "share", 0.0);
			return true;
		}
		case fc::V_HEAL: {
			std::string of_s = (arg.has("of") && arg["of"].get_type() != Variant::NIL)
					? std::string(String(arg["of"]).utf8().get_data())
					: std::string();
			out.of_amount = (of_s == "amount");
			out.share = r.num_or(arg, "share", 0.0);
			out.body_shield = r.flag(arg, "body_shield");
			out.ignore_taken = r.flag(arg, "ignore_taken");
			return true;
		}
		case fc::V_FREE_HIT: {
			out.c = r.num_or(arg, "c", 0.0);
			std::string dt_s = (arg.has("dtype") && arg["dtype"].get_type() != Variant::NIL)
					? std::string(String(arg["dtype"]).utf8().get_data())
					: std::string("phys");
			if (dt_s == "same") {
				out.dtype_same = true;
				out.dtype = k.dt_phys;
			} else {
				int dt = fc_bridge::index_of_name(k.dt_names, String(dt_s.c_str()));
				if (dt < 0) {
					err = String("free_hit unknown dtype: ") + String(dt_s.c_str());
					return false;
				}
				out.dtype = dt;
			}
			out.pass_shields = r.flag(arg, "pass_shields");
			out.outside_budget = r.flag(arg, "outside_budget");
			return true;
		}
		case fc::V_STACKS: {
			if (!arg.has("el")) {
				err = "stacks action missing el";
				return false;
			}
			int el = fc_bridge::index_of_name(k.el_names, String(arg["el"]));
			if (el < 0) {
				err = String("stacks action unknown element: ") + String(arg["el"]);
				return false;
			}
			out.el = el;
			out.n = r.num_or(arg, "n", 0.0);
			if (arg.has("for") && arg["for"].get_type() != Variant::NIL) {
				out.has_dur = true;
				out.dur = static_cast<double>(arg["for"]);
			}
			std::string side_s = (arg.has("side") && arg["side"].get_type() != Variant::NIL)
					? std::string(String(arg["side"]).utf8().get_data())
					: std::string("foe");
			if (side_s == "foe") {
				out.side_foe = true;
			} else if (side_s == "own") {
				out.side_foe = false;
			} else {
				err = String("stacks action unknown side: ") + String(side_s.c_str());
				return false;
			}
			if (arg.has("kind") && arg["kind"].get_type() != Variant::NIL) {
				std::string ks = String(arg["kind"]).utf8().get_data();
				if (ks == "buff") {
					out.has_kind = true;
					out.kind_is_buff = true;
				} else if (ks == "debuff") {
					out.has_kind = true;
					out.kind_is_buff = false;
				} else {
					err = String("stacks action unknown kind: ") + String(ks.c_str());
					return false;
				}
			}
			if (arg.has("mark") && arg["mark"].get_type() != Variant::NIL) {
				std::string ms_str = String(arg["mark"]).utf8().get_data();
				out.mark_tag = k.intern_tag(ms_str);
			}
			out.is_companion = r.flag(arg, "is_companion");
			return true;
		}
		case fc::V_STATUS: {
			if (!fc_bridge::unpack_status_spec(k, arg, out.status_spec, err, true)) {
				return false;
			}
			std::string side_s = (arg.has("side") && arg["side"].get_type() != Variant::NIL)
					? std::string(String(arg["side"]).utf8().get_data())
					: std::string("foe");
			if (side_s == "foe") {
				out.side_foe = true;
			} else if (side_s == "own") {
				out.side_foe = false;
			} else {
				err = String("status action unknown side: ") + String(side_s.c_str());
				return false;
			}
			return true;
		}
		case fc::V_CLEANSE: {
			if (arg.has("status") && arg["status"].get_type() != Variant::NIL) {
				String ss = String(arg["status"]);
				if (!ss.is_empty()) {
					int sid = fc_bridge::index_of_status(k, ss);
					if (sid < 0) {
						err = String("cleanse action unknown status: ") + ss;
						return false;
					}
					out.cleanse_sid = sid;
				}
			}
			out.cleanse_curses = r.num_or(arg, "curses", 0.0);
			out.n = r.num_or(arg, "n", 1.0);
			out.el = -1;
			if (arg.has("el") && arg["el"].get_type() != Variant::NIL) {
				String els = String(arg["el"]);
				if (!els.is_empty()) {
					int el = fc_bridge::index_of_name(k.el_names, els);
					if (el < 0) {
						err = String("cleanse action unknown element: ") + els;
						return false;
					}
					out.el = el;
				}
			}
			return true;
		}
		case fc::V_REFUND: {
			out.share = r.num_or(arg, "share", 1.0);
			return true;
		}
		case fc::V_BURN_QI: {
			// Note: burn_qi defaults "of" to "amount" (effect_runner.gd:609)!
			std::string of_s = (arg.has("of") && arg["of"].get_type() != Variant::NIL)
					? std::string(String(arg["of"]).utf8().get_data())
					: std::string("amount");
			out.of_amount = (of_s == "amount");
			out.share = r.num_or(arg, "share", 0.0);
			out.to_self = r.num_or(arg, "to_self", 0.0);
			return true;
		}
		case fc::V_SHIELD: {
			if (arg.has("refill") && arg["refill"].get_type() != Variant::NIL) {
				out.has_refill = true;
				out.refill = static_cast<double>(arg["refill"]);
			}
			out.body = r.num_or(arg, "body", 0.0);
			return true;
		}
		case fc::V_SELF_HIT: {
			out.c = r.num_or(arg, "c", 0.0);
			std::string dt_s = (arg.has("dtype") && arg["dtype"].get_type() != Variant::NIL)
					? std::string(String(arg["dtype"]).utf8().get_data())
					: std::string("phys");
			int dt = fc_bridge::index_of_name(k.dt_names, String(dt_s.c_str()));
			if (dt < 0) {
				err = String("self_hit unknown dtype: ") + String(dt_s.c_str());
				return false;
			}
			out.dtype = dt;
			return true;
		}
		case fc::V_EMIT: {
			if (!arg.has("event")) {
				err = "emit action missing event";
				return false;
			}
			std::string ev_s = String(arg["event"]).utf8().get_data();
			fc::EventId ev_id = fc::EV_ALWAYS;
			if (!parse_event_id(ev_s, ev_id) || ev_id == fc::EV_ALWAYS) {
				err = String("emit action unknown or unported event: ") + String(ev_s.c_str());
				return false;
			}
			out.emit_event = ev_id;
			return true;
		}
		case fc::V_COUNTER: {
			if (!arg.has("id") || String(arg["id"]).is_empty()) {
				err = "counter action missing id";
				return false;
			}
			std::string cid = String(arg["id"]).utf8().get_data();
			out.cid_hash = fc::fnv1a_64(cid);
			std::string side_s = (arg.has("side") && arg["side"].get_type() != Variant::NIL)
					? std::string(String(arg["side"]).utf8().get_data())
					: std::string("own");
			if (side_s == "own") {
				out.side_foe = false;
				auto it = counter_index.find(cid);
				if (it == counter_index.end()) {
					err = String("counter action targets undefined own counter: ") + String(cid.c_str());
					return false;
				}
				out.own_counter_idx = it->second;
			} else if (side_s == "foe") {
				out.side_foe = true;
				out.own_counter_idx = -1;
			} else {
				err = String("counter action unknown side: ") + String(side_s.c_str());
				return false;
			}
			out.add_val = r.num_or(arg, "add", 1.0);
			if (arg.has("set") && arg["set"].get_type() != Variant::NIL) {
				out.has_set = true;
				out.set_val = static_cast<double>(arg["set"]);
			}
			return true;
		}
		case fc::V_BANK:
			return true;
		case fc::V_TIMER: {
			std::string side_s = (arg.has("side") && arg["side"].get_type() != Variant::NIL)
					? std::string(String(arg["side"]).utf8().get_data())
					: std::string("own");
			if (side_s == "own") {
				out.side_foe = false;
			} else if (side_s == "foe") {
				out.side_foe = true;
			} else {
				err = String("timer action unknown side: ") + String(side_s.c_str());
				return false;
			}
			out.by = r.num_or(arg, "by", 0.0);
			std::string which_s = (arg.has("which") && arg["which"].get_type() != Variant::NIL)
					? std::string(String(arg["which"]).utf8().get_data())
					: std::string("all");
			if (which_s == "all") {
				out.timer_which = fc::TW_ALL;
			} else if (which_s == "others") {
				out.timer_which = fc::TW_OTHERS;
			} else if (which_s == "longest") {
				out.timer_which = fc::TW_LONGEST;
			} else if (which_s == "next") {
				out.timer_which = fc::TW_NEXT;
			} else {
				err = String("timer action unknown which: ") + String(which_s.c_str());
				return false;
			}
			return true;
		}
		case fc::V_STATE: {
			out.state_idx = -1;
			if (arg.has("set") && arg["set"].get_type() != Variant::NIL) {
				std::string set_s = String(arg["set"]).utf8().get_data();
				if (!set_s.empty()) {
					auto it = state_index.find(set_s);
					if (it == state_index.end()) {
						err = String("state action targets undefined state: ") + String(set_s.c_str());
						return false;
					}
					out.state_idx = it->second;
				}
			}
			out.state_toggle = r.flag(arg, "toggle");
			return true;
		}
		case fc::V_SUMMON: {
			if (arg.has("c") && arg["c"].get_type() != Variant::NIL) {
				out.has_c = true;
				out.c = static_cast<double>(arg["c"]);
			}
			if (arg.has("cd") && arg["cd"].get_type() != Variant::NIL) {
				out.has_cd = true;
				out.cd = static_cast<double>(arg["cd"]);
			}
			if (arg.has("for") && arg["for"].get_type() != Variant::NIL) {
				out.has_dur = true;
				out.dur = static_cast<double>(arg["for"]);
			}
			std::string dt_s = (arg.has("dtype") && arg["dtype"].get_type() != Variant::NIL)
					? std::string(String(arg["dtype"]).utf8().get_data())
					: std::string("phys");
			int dt = fc_bridge::index_of_name(k.dt_names, String(dt_s.c_str()));
			if (dt < 0) {
				err = String("summon unknown dtype: ") + String(dt_s.c_str());
				return false;
			}
			out.dtype = dt;
			return true;
		}
		case fc::V_FIRE_ART: {
			std::string which_s = (arg.has("which") && arg["which"].get_type() != Variant::NIL)
					? std::string(String(arg["which"]).utf8().get_data())
					: std::string("last");
			out.share = r.num_or(arg, "share", 1.0);
			if (which_s == "longest") {
				out.fire_art_which = fc::FA_LONGEST;
			} else if (which_s == "last") {
				if (arg.has("filter") && arg["filter"].get_type() == Variant::DICTIONARY) {
					Dictionary fd = arg["filter"];
					if (fd.has("element") && fd["element"].get_type() != Variant::NIL) {
						int el = fc_bridge::index_of_name(k.el_names, String(fd["element"]));
						if (el < 0) {
							err = String("fire_art filter unknown element: ") + String(fd["element"]);
							return false;
						}
						out.fire_art_which = fc::FA_LAST_ELEM;
						out.el = el;
					} else {
						out.fire_art_which = fc::FA_LAST;
					}
				} else {
					out.fire_art_which = fc::FA_LAST;
				}
			} else {
				out.fire_art_which = fc::FA_BY_ID;
				out.cid_hash = fc::fnv1a_64(which_s);
			}
			return true;
		}
		case fc::V_CONSUME: {
			if (!arg.has("el")) {
				err = "consume action missing el";
				return false;
			}
			int el = fc_bridge::index_of_name(k.el_names, String(arg["el"]));
			if (el < 0) {
				err = String("consume action unknown element: ") + String(arg["el"]);
				return false;
			}
			out.el = el;
			std::string side_s = (arg.has("side") && arg["side"].get_type() != Variant::NIL)
					? std::string(String(arg["side"]).utf8().get_data())
					: std::string("foe");
			if (side_s == "foe") {
				out.side_foe = true;
			} else if (side_s == "own") {
				out.side_foe = false;
			} else {
				err = String("consume action unknown side: ") + String(side_s.c_str());
				return false;
			}
			std::string kind_s = (arg.has("kind") && arg["kind"].get_type() != Variant::NIL)
					? std::string(String(arg["kind"]).utf8().get_data())
					: std::string("debuff");
			if (kind_s == "debuff") {
				out.kind_is_buff = false;
			} else if (kind_s == "buff") {
				out.kind_is_buff = true;
			} else {
				err = String("consume action unknown kind: ") + String(kind_s.c_str());
				return false;
			}
			int n_int = static_cast<int>(r.num_or(arg, "n", static_cast<double>(1 << 30)));
			out.n = static_cast<double>(n_int);
			out.per = r.num_or(arg, "per", 1.0);
			if (out.per == 0.0) {
				err = "consume action per cannot be 0";
				return false;
			}
			if (ad.has("then") && ad["then"].get_type() == Variant::ARRAY) {
				Array subs = ad["then"];
				out.then_actions.reserve(static_cast<size_t>(subs.size()));
				for (int i = 0; i < subs.size(); i++) {
					if (subs[i].get_type() != Variant::DICTIONARY) {
						err = "consume 'then' entry must be a Dictionary";
						return false;
					}
					fc::ActionDef sub;
					if (!unpack_action(k, counter_index, state_index, meter_index, subs[i], sub, err)) {
						return false;
					}
					out.then_actions.push_back(std::move(sub));
				}
			}
			return true;
		}
		case fc::V_STRIP: {
			out.n = r.num_or(arg, "n", 1.0);
			out.el = -1;
			if (arg.has("el") && arg["el"].get_type() != Variant::NIL) {
				String els = String(arg["el"]);
				if (!els.is_empty()) {
					int el = fc_bridge::index_of_name(k.el_names, els);
					if (el < 0) {
						err = String("strip action unknown element: ") + els;
						return false;
					}
					out.el = el;
				}
			}
			out.steal = r.flag(arg, "steal");
			out.as_status = r.flag(arg, "as_status");
			return true;
		}
		case fc::V_REFRESH: {
			std::string side_s = (arg.has("side") && arg["side"].get_type() != Variant::NIL)
					? std::string(String(arg["side"]).utf8().get_data())
					: std::string("foe");
			if (side_s == "foe") {
				out.side_foe = true;
			} else if (side_s == "own") {
				out.side_foe = false;
			} else {
				err = String("refresh action unknown side: ") + String(side_s.c_str());
				return false;
			}
			std::string kind_s = (arg.has("kind") && arg["kind"].get_type() != Variant::NIL)
					? std::string(String(arg["kind"]).utf8().get_data())
					: std::string("debuff");
			if (kind_s == "debuff") {
				out.kind_is_buff = false;
			} else if (kind_s == "buff") {
				out.kind_is_buff = true;
			} else {
				err = String("refresh action unknown kind: ") + String(kind_s.c_str());
				return false;
			}
			out.el = -1;
			if (arg.has("el") && arg["el"].get_type() != Variant::NIL) {
				String els = String(arg["el"]);
				if (!els.is_empty()) {
					int el = fc_bridge::index_of_name(k.el_names, els);
					if (el < 0) {
						err = String("refresh action unknown element: ") + els;
						return false;
					}
					out.el = el;
				}
			}
			out.hold = r.flag(arg, "hold");
			if (arg.has("at_least") && arg["at_least"].get_type() != Variant::NIL) {
				out.has_at_least = true;
				out.at_least = static_cast<double>(arg["at_least"]);
			}
			return true;
		}
		case fc::V_PROTECT: {
			if (!arg.has("el")) {
				err = "protect action missing el";
				return false;
			}
			int el = fc_bridge::index_of_name(k.el_names, String(arg["el"]));
			if (el < 0) {
				err = String("protect action unknown element: ") + String(arg["el"]);
				return false;
			}
			out.el = el;
			if (arg.has("for_first") && arg["for_first"].get_type() != Variant::NIL) {
				out.has_for_first = true;
				out.for_first = static_cast<double>(arg["for_first"]);
			}
			out.swap_buff = r.flag(arg, "swap_buff");
			return true;
		}
		case fc::V_STORE_DAMAGE: {
			out.share = r.num_or(arg, "share", 0.0);
			if (arg.has("every") && arg["every"].get_type() != Variant::NIL) {
				out.has_every = true;
				out.every = static_cast<double>(arg["every"]);
			}
			return true;
		}
		case fc::V_RETURN_DAMAGE: {
			out.share = r.num_or(arg, "share", 0.0);
			std::string dt_s = (arg.has("dtype") && arg["dtype"].get_type() != Variant::NIL)
					? std::string(String(arg["dtype"]).utf8().get_data())
					: std::string("phys");
			int dt = fc_bridge::index_of_name(k.dt_names, String(dt_s.c_str()));
			if (dt < 0) {
				err = String("return_damage unknown dtype: ") + String(dt_s.c_str());
				return false;
			}
			out.dtype = dt;
			return true;
		}
		case fc::V_CULL: {
			if (!ad.has("arg")
					|| (ad["arg"].get_type() != Variant::FLOAT && ad["arg"].get_type() != Variant::INT)) {
				err = "cull action requires numeric threshold arg";
				return false;
			}
			out.share = static_cast<double>(ad["arg"]);
			return true;
		}
		case fc::V_REFUSE_DOWN: {
			out.share = r.num_or(arg, "hp_share", 0.0);
			return true;
		}
		case fc::V_LAST_ACT: {
			out.c = r.num_or(arg, "c", 0.0);
			std::string dt_s = (arg.has("dtype") && arg["dtype"].get_type() != Variant::NIL)
					? std::string(String(arg["dtype"]).utf8().get_data())
					: std::string("phys");
			int dt = fc_bridge::index_of_name(k.dt_names, String(dt_s.c_str()));
			if (dt < 0) {
				err = String("last_act unknown dtype: ") + String(dt_s.c_str());
				return false;
			}
			out.dtype = dt;
			return true;
		}
		case fc::V_STOP_CLOCK: {
			std::string side_s = (arg.has("side") && arg["side"].get_type() != Variant::NIL)
					? std::string(String(arg["side"]).utf8().get_data())
					: std::string("foe");
			if (side_s == "foe") {
				out.side_foe = true;
			} else if (side_s == "own") {
				out.side_foe = false;
			} else {
				err = String("stop_clock unknown side: ") + String(side_s.c_str());
				return false;
			}
			out.dur = r.num_or(arg, "seconds", 0.0);
			return true;
		}
		case fc::V_LAST_ACT_WINDOW: {
			out.window_spec = fc::LastActWindowSpec();
			out.window_spec.seconds = r.num_or(arg, "seconds", 0.0);
			out.window_spec.every = r.num_or(arg, "every", 1.0);
			if (arg.has("spend") && arg["spend"].get_type() != Variant::NIL) {
				std::string sp_s = String(arg["spend"]).utf8().get_data();
				if (!sp_s.empty()) {
					out.window_spec.spend_hash = fc::fnv1a_64(sp_s);
					auto it = counter_index.find(sp_s);
					out.window_spec.spend_counter_idx = (it != counter_index.end()) ? it->second : -1;
				}
			}
			if (arg.has("hits") && arg["hits"].get_type() == Variant::ARRAY) {
				Array hits = arg["hits"];
				out.window_spec.hits.reserve(static_cast<size_t>(hits.size()));
				for (int i = 0; i < hits.size(); i++) {
					if (hits[i].get_type() != Variant::DICTIONARY) {
						err = "last_act_window hits entry must be a Dictionary";
						return false;
					}
					Dictionary hd = hits[i];
					fc::WindowHit wh;
					wh.c = r.num_or(hd, "c", 0.0);
					std::string dt_s = (hd.has("dtype") && hd["dtype"].get_type() != Variant::NIL)
							? std::string(String(hd["dtype"]).utf8().get_data())
							: std::string("phys");
					int dt = fc_bridge::index_of_name(k.dt_names, String(dt_s.c_str()));
					if (dt < 0) {
						err = String("last_act_window unknown dtype: ") + String(dt_s.c_str());
						return false;
					}
					wh.dtype = dt;
					out.window_spec.hits.push_back(wh);
				}
			}
			return true;
		}
		case fc::V_BURN_PILL: {
			out.n = r.num_or(arg, "stacks_per_grade", 4.0);
			out.dur = r.num_or(arg, "for", 6.0);
			return true;
		}
		case fc::V_MOVE_OWN_DEBUFFS: {
			out.share = r.num_or(arg, "pay_per_stack", 0.0);
			return true;
		}
		case fc::V_METER: {
			std::string mid = (arg.has("id") && arg["id"].get_type() != Variant::NIL)
					? std::string(String(arg["id"]).utf8().get_data())
					: std::string();
			out.cid_hash = fc::fnv1a_64(mid);
			auto it = meter_index.find(mid);
			out.meter_idx = (it != meter_index.end()) ? it->second : -1;
			if (ad.has("then") && ad["then"].get_type() == Variant::ARRAY) {
				Array subs = ad["then"];
				out.then_actions.reserve(static_cast<size_t>(subs.size()));
				for (int i = 0; i < subs.size(); i++) {
					if (subs[i].get_type() != Variant::DICTIONARY) {
						err = "meter 'then' entry must be a Dictionary";
						return false;
					}
					fc::ActionDef sub;
					if (!unpack_action(k, counter_index, state_index, meter_index, subs[i], sub, err)) {
						return false;
					}
					out.then_actions.push_back(std::move(sub));
				}
			}
			if (ad.has("otherwise") && ad["otherwise"].get_type() == Variant::ARRAY) {
				Array subs = ad["otherwise"];
				out.otherwise_actions.reserve(static_cast<size_t>(subs.size()));
				for (int i = 0; i < subs.size(); i++) {
					if (subs[i].get_type() != Variant::DICTIONARY) {
						err = "meter 'otherwise' entry must be a Dictionary";
						return false;
					}
					fc::ActionDef sub;
					if (!unpack_action(k, counter_index, state_index, meter_index, subs[i], sub, err)) {
						return false;
					}
					out.otherwise_actions.push_back(std::move(sub));
				}
			}
			return true;
		}
		case fc::V_WARD_GROW: {
			std::string of_s = (arg.has("of") && arg["of"].get_type() != Variant::NIL)
					? std::string(String(arg["of"]).utf8().get_data())
					: std::string("hp");
			out.ward_of_hp = (of_s == "hp");
			out.share = r.num_or(arg, "share", 0.0);
			out.past_peak = r.flag(arg, "past_peak");
			return true;
		}
		case fc::V_RELEASE_WARD: {
			out.el = -1;
			if (arg.has("consume") && arg["consume"].get_type() != Variant::NIL) {
				String cs = String(arg["consume"]);
				if (!cs.is_empty()) {
					int el = fc_bridge::index_of_name(k.el_names, cs);
					if (el < 0) {
						err = String("release_ward unknown consume element: ") + cs;
						return false;
					}
					out.el = el;
				}
			}
			out.more_per_stack = r.num_or(arg, "more_per_stack", 0.0);
			std::string dt_s = (arg.has("dtype") && arg["dtype"].get_type() != Variant::NIL)
					? std::string(String(arg["dtype"]).utf8().get_data())
					: std::string("cold");
			int dt = fc_bridge::index_of_name(k.dt_names, String(dt_s.c_str()));
			if (dt < 0) {
				err = String("release_ward unknown dtype: ") + String(dt_s.c_str());
				return false;
			}
			out.dtype = dt;
			return true;
		}
		case fc::V_DECOY: {
			out.n = r.num_or(arg, "n", 1.0);
			return true;
		}
	}
	err = String("unhandled verb: ") + String(verb_s.c_str());
	return false;
}

bool unpack_override_field(const fc::Constants &k, const std::string &ks, const Variant &val, fc::OverrideOp &op,
		String &err) {
	Reader r;
	op = fc::OverrideOp();
	if (ks == "c_art" || ks == "c") {
		op.kind = fc::OV_C;
		op.num = static_cast<double>(val);
		return true;
	}
	if (ks == "statuses") {
		if (val.get_type() != Variant::ARRAY) {
			err = "override statuses must be an Array";
			return false;
		}
		op.kind = fc::OV_STATUSES;
		Array sts = val;
		op.statuses.reserve(static_cast<size_t>(sts.size()));
		for (int j = 0; j < sts.size(); j++) {
			if (sts[j].get_type() != Variant::DICTIONARY) {
				err = "override statuses entry must be a Dictionary";
				return false;
			}
			fc::StatusSpec sp;
			if (!fc_bridge::unpack_status_spec(k, sts[j], sp, err, true)) {
				return false;
			}
			op.statuses.push_back(sp);
		}
		return true;
	}
	if (ks == "buff" || ks == "debuff") {
		op.kind = (ks == "buff") ? fc::OV_BUFF : fc::OV_DEBUFF;
		if (val.get_type() == Variant::ARRAY) {
			Array arr = val;
			op.num = arr.size() > 0 ? static_cast<double>(arr[0]) : 0.0;
			op.num2 = (arr.size() < 2 || arr[1].get_type() == Variant::NIL) ? -1.0 : static_cast<double>(arr[1]);
			return true;
		}
		if (val.get_type() == Variant::PACKED_FLOAT64_ARRAY) {
			PackedFloat64Array arr = val;
			op.num = arr.size() > 0 ? arr[0] : 0.0;
			op.num2 = arr.size() < 2 ? -1.0 : arr[1];
			return true;
		}
		if (val.get_type() == Variant::DICTIONARY) {
			Dictionary bd = val;
			op.num = r.num_or(bd, "n", 0.0);
			op.num2 = r.num_or(bd, "dur", -1.0);
			return true;
		}
		err = String("override ") + String(ks.c_str()) + " must be an Array or Dictionary";
		return false;
	}
	if (ks == "split") {
		op.kind = fc::OV_SPLIT;
		if (val.get_type() == Variant::PACKED_FLOAT64_ARRAY) {
			PackedFloat64Array arr = val;
			op.split.reserve(static_cast<size_t>(arr.size()));
			for (int j = 0; j < arr.size(); j++) {
				op.split.push_back(arr[j]);
			}
			return true;
		}
		if (val.get_type() == Variant::ARRAY) {
			Array arr = val;
			op.split.reserve(static_cast<size_t>(arr.size()));
			for (int j = 0; j < arr.size(); j++) {
				op.split.push_back(static_cast<double>(arr[j]));
			}
			return true;
		}
		err = "override split must be an Array";
		return false;
	}
	if (ks == "convert") {
		op.kind = fc::OV_CONVERT;
		if (val.get_type() == Variant::NIL) {
			op.num = 0.0;
			op.int_val = -1;
			return true;
		}
		if (val.get_type() != Variant::DICTIONARY) {
			err = "override convert must be a Dictionary";
			return false;
		}
		Dictionary conv = val;
		double share = conv.has("share") ? r.num_or(conv, "share", 0.0) : r.num_or(conv, "convert_share", 0.0);
		op.num = share;
		if (share != 0.0) {
			Variant to_v = conv.has("to") ? conv["to"] : (conv.has("convert_to") ? conv["convert_to"] : Variant());
			if (to_v.get_type() == Variant::NIL) {
				err = "override convert missing to";
				return false;
			}
			int dt = fc_bridge::index_of_name(k.dt_names, String(to_v));
			if (dt < 0) {
				err = String("override convert unknown dtype: ") + String(to_v);
				return false;
			}
			op.int_val = dt;
		} else {
			op.int_val = -1;
		}
		return true;
	}
	if (ks == "bypass") {
		op.kind = fc::OV_BYPASS;
		op.num = static_cast<double>(val);
		return true;
	}
	if (ks == "c_heal" || ks == "heal") {
		op.kind = fc::OV_HEAL;
		op.num = static_cast<double>(val);
		return true;
	}
	if (ks == "qi_restore") {
		op.kind = fc::OV_QI_RESTORE;
		op.num = static_cast<double>(val);
		return true;
	}
	if (ks == "cleanse") {
		op.kind = fc::OV_CLEANSE;
		op.int_val = static_cast<int>(val);
		return true;
	}
	if (ks == "soul_part") {
		op.kind = fc::OV_SOUL_PART;
		op.num = static_cast<double>(val);
		return true;
	}
	if (ks == "dtype" || ks == "kind") {
		int dt = fc_bridge::index_of_name(k.dt_names, String(val));
		if (dt < 0) {
			err = String("override unknown dtype: ") + String(val);
			return false;
		}
		op.kind = fc::OV_DTYPE;
		op.int_val = dt;
		return true;
	}
	if (ks == "tags") {
		std::vector<std::string> raw;
		if (!r.read_strings(val, raw)) {
			err = "override tags must be a string array";
			return false;
		}
		op.kind = fc::OV_TAGS;
		op.tags.reserve(raw.size());
		for (const std::string &ts : raw) {
			int32_t tid = k.intern_tag(ts);
			if (tid != fc::TAG_NONE) {
				op.tags.push_back(tid);
			}
		}
		return true;
	}
	err = String("unknown art override key: ") + String(ks.c_str());
	return false;
}

bool unpack_override(const fc::Constants &k, const Dictionary &ovd, fc::ArtOverrideDef &ov, String &err) {
	Reader r;
	ov = fc::ArtOverrideDef();
	bool has_values_dict = ovd.has("values") && ovd["values"].get_type() == Variant::DICTIONARY;
	bool has_fields_dict = ovd.has("fields") && ovd["fields"].get_type() == Variant::DICTIONARY;
	if (has_values_dict || has_fields_dict) {
		Dictionary vals = has_values_dict ? Dictionary(ovd["values"]) : Dictionary(ovd["fields"]);
		if (ovd.has("keys") && ovd["keys"].get_type() != Variant::NIL) {
			std::vector<std::string> keys_order;
			if (!r.read_strings(ovd["keys"], keys_order)) {
				err = "override keys must be a string array";
				return false;
			}
			ov.ops.reserve(keys_order.size());
			for (const std::string &ks : keys_order) {
				String gks(ks.c_str());
				if (!vals.has(gks)) {
					err = String("override missing value for key: ") + gks;
					return false;
				}
				fc::OverrideOp op;
				if (!unpack_override_field(k, ks, vals[gks], op, err)) {
					return false;
				}
				ov.ops.push_back(std::move(op));
			}
		} else {
			Array vk = vals.keys();
			ov.ops.reserve(static_cast<size_t>(vk.size()));
			for (int i = 0; i < vk.size(); i++) {
				std::string ks = String(vk[i]).utf8().get_data();
				fc::OverrideOp op;
				if (!unpack_override_field(k, ks, vals[vk[i]], op, err)) {
					return false;
				}
				ov.ops.push_back(std::move(op));
			}
		}
	} else {
		if (ovd.has("keys") && ovd["keys"].get_type() != Variant::NIL) {
			std::vector<std::string> keys_order;
			if (!r.read_strings(ovd["keys"], keys_order)) {
				err = "override keys must be a string array";
				return false;
			}
			if (!keys_order.empty()) {
				err = "override has non-empty keys without values/fields Dictionary";
				return false;
			}
		}
		Array ok = ovd.keys();
		for (int i = 0; i < ok.size(); i++) {
			std::string ks = String(ok[i]).utf8().get_data();
			if (ks == "keys" || ks == "values" || ks == "fields" || ks == "has_c_mult" || ks == "c_mult"
					|| ks == "add_statuses") {
				continue;
			}
			fc::OverrideOp op;
			if (!unpack_override_field(k, ks, ovd[ok[i]], op, err)) {
				return false;
			}
			ov.ops.push_back(std::move(op));
		}
	}
	if (ovd.has("has_c_mult") && ovd["has_c_mult"].get_type() != Variant::NIL) {
		ov.has_c_mult = static_cast<bool>(ovd["has_c_mult"]);
		if (ov.has_c_mult) {
			ov.c_mult = r.num_or(ovd, "c_mult", 1.0);
		}
	} else if (ovd.has("c_mult") && ovd["c_mult"].get_type() != Variant::NIL) {
		ov.has_c_mult = true;
		ov.c_mult = static_cast<double>(ovd["c_mult"]);
	}
	if (ovd.has("add_statuses") && ovd["add_statuses"].get_type() != Variant::NIL) {
		if (ovd["add_statuses"].get_type() != Variant::ARRAY) {
			err = "override add_statuses must be an Array";
			return false;
		}
		Array asts = ovd["add_statuses"];
		ov.add_statuses.reserve(static_cast<size_t>(asts.size()));
		for (int j = 0; j < asts.size(); j++) {
			if (asts[j].get_type() != Variant::DICTIONARY) {
				err = "override add_statuses entry must be a Dictionary";
				return false;
			}
			fc::StatusSpec sp;
			if (!fc_bridge::unpack_status_spec(k, asts[j], sp, err, true)) {
				return false;
			}
			ov.add_statuses.push_back(sp);
		}
	}
	return true;
}

bool unpack_art_base(const fc::Constants &k, const Dictionary &ad, fc::ArtDef &a, String &err) {
	Reader r;
	a = fc::ArtDef();
	if (!ad.has("id") || !ad.has("element") || !ad.has("dtype") || !ad.has("pool")) {
		err = "art missing required field (id, element, dtype, or pool)";
		return false;
	}
	a.id = String(ad["id"]).utf8().get_data();
	a.id_hash = fc::fnv1a_64(a.id);
	if (ad.has("group") && ad["group"].get_type() != Variant::NIL) {
		a.group = String(ad["group"]).utf8().get_data();
	}
	a.group_hash = fc::fnv1a_64(a.group);
	if (ad.has("movement_counter") && ad["movement_counter"].get_type() != Variant::NIL) {
		a.movement_counter = String(ad["movement_counter"]).utf8().get_data();
	}
	a.movement_counter_hash = a.movement_counter.empty() ? 0ULL : fc::fnv1a_64(a.movement_counter);
	a.c = r.num(ad, "c");
	a.cost = r.num(ad, "cost");
	a.cd = r.num(ad, "cd");
	a.element = fc_bridge::index_of_name(k.el_names, ad["element"]);
	a.dtype = fc_bridge::index_of_name(k.dt_names, ad["dtype"]);
	if (a.element < 0 || a.dtype < 0) {
		err = String("art ") + String(a.id.c_str()) + " has an unknown element or type";
		return false;
	}
	a.m_mult = r.num(ad, "m_mult");
	if (ad.has("split") && !r.read_doubles(ad, "split", a.split, -1)) {
		err = r.err;
		return false;
	}
	a.charges = static_cast<int>(r.num(ad, "charges"));
	a.heal = r.num(ad, "heal");
	a.qi_restore = r.num(ad, "qi_restore");
	a.hp_cost = r.num(ad, "hp_cost");
	a.bypass = r.num(ad, "bypass");
	a.convert_share = r.num(ad, "convert_share");
	if (a.convert_share != 0.0) {
		if (!ad.has("convert_to")) {
			err = String("art ") + String(a.id.c_str()) + " missing convert_to";
			return false;
		}
		a.convert_to = fc_bridge::index_of_name(k.dt_names, ad["convert_to"]);
		if (a.convert_to < 0) {
			err = String("art ") + String(a.id.c_str()) + " converts to an unknown type: " + String(ad["convert_to"]);
			return false;
		}
	}
	a.buff_n = r.num(ad, "buff_n");
	a.buff_dur = r.num(ad, "buff_dur");
	a.debuff_n = r.num(ad, "debuff_n");
	a.debuff_dur = r.num(ad, "debuff_dur");
	a.cleanse = static_cast<int>(r.num(ad, "cleanse"));
	a.soul_pct = r.num(ad, "soul_pct");
	a.soul_part = r.num(ad, "soul_part");
	a.escape = r.num(ad, "escape");
	String pool = ad["pool"];
	a.pool = pool == "qi" ? fc::POOL_QI
			: (pool == "tam_ma" ? fc::POOL_TAM_MA : (pool == "than_thuc" ? fc::POOL_THAN_THUC : -1));
	if (a.pool < 0) {
		err = String("unknown pool: ") + pool;
		return false;
	}
	a.node_speed_pct = r.num(ad, "node_speed_pct");
	a.node_cost_pct = r.num(ad, "node_cost_pct");
	a.is_talisman = r.flag(ad, "is_talisman");
	a.talisman_tier = static_cast<int>(r.num_or(ad, "talisman_tier", -1.0));
	a.talisman_stock = static_cast<int>(r.num_or(ad, "talisman_stock", -1.0));
	a.talisman_ward_s = r.num_or(ad, "talisman_ward_s", 0.0);
	a.talisman_ward_dur = r.num_or(ad, "talisman_ward_dur", 0.0);
	a.talisman_cleanse_share = r.num_or(ad, "talisman_cleanse_share", 0.0);
	a.talisman_cleanse_curses = static_cast<int>(r.num_or(ad, "talisman_cleanse_curses", 0.0));
	if (ad.has("talisman_template") && ad["talisman_template"].get_type() != Variant::NIL) {
		a.talisman_template = String(ad["talisman_template"]).utf8().get_data();
	}
	a.talisman_free_slot = r.flag(ad, "talisman_free_slot");
	a.talisman_cost_cd_mult = r.num_or(ad, "talisman_cost_cd_mult", 1.0);
	if (!r.ok()) {
		err = r.err;
		return false;
	}
	if (ad.has("tags") && ad["tags"].get_type() != Variant::NIL) {
		std::vector<std::string> raw_tags;
		if (!r.read_strings(ad["tags"], raw_tags)) {
			err = String("art ") + String(a.id.c_str()) + " tags must be a string array";
			return false;
		}
		a.tags.reserve(raw_tags.size());
		for (const std::string &ts : raw_tags) {
			int32_t tid = k.intern_tag(ts);
			if (tid != fc::TAG_NONE) {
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
	if (ad.has("statuses")) {
		Array sts = ad["statuses"];
		a.statuses.reserve(static_cast<size_t>(sts.size()));
		for (int j = 0; j < sts.size(); j++) {
			Dictionary sd = sts[j];
			fc::StatusSpec sp;
			String serr;
			if (!fc_bridge::unpack_status_spec(k, sd, sp, serr, false)) {
				err = String("art ") + String(a.id.c_str()) + ": " + serr;
				return false;
			}
			a.statuses.push_back(sp);
		}
	}
	fc::rebuild_art_ctx(a);
	return true;
}

void index_effects(const fc::Constants &k, fc::Profile &p) {
	p.always_mask[0] = 0ULL;
	p.always_mask[1] = 0ULL;
	p.has_any_always = false;
	p.has_stack_more = false;
	p.culls.clear();
	p.listener_mask = 0ULL;
	for (int mk = 0; mk < fc::MK_COUNT; mk++) {
		p.always_by_key[mk].clear();
		p.always_splits[mk] = fc::ModSplitMeta();
	}
	for (int ev = 0; ev < fc::EV_COUNT; ev++) {
		p.listeners[ev].clear();
	}

	for (uint32_t ei = 0; ei < static_cast<uint32_t>(p.effects.size()); ei++) {
		fc::EffectDef &e = p.effects[ei];
		e.bank_mod_mask[0] = 0ULL;
		e.bank_mod_mask[1] = 0ULL;
		e.is_down_special = false;
		for (uint32_t ai = 0; ai < static_cast<uint32_t>(e.actions.size()); ai++) {
			const fc::ActionDef &a = e.actions[ai];
			if (a.verb == fc::V_MOD) {
				for (const fc::ModKV &kv : a.mod_entries) {
					int ki = static_cast<int>(kv.key);
					e.bank_mod_mask[ki >> 6] |= (uint64_t(1) << (ki & 63));
				}
			} else if (a.verb == fc::V_CULL) {
				p.culls.push_back(fc::CullEntry{ ei, a.share });
			} else if (a.verb == fc::V_REFUSE_DOWN || a.verb == fc::V_LAST_ACT || a.verb == fc::V_LAST_ACT_WINDOW) {
				e.is_down_special = true;
			}
		}

		if (e.on == fc::EV_ALWAYS) {
			for (uint32_t ai = 0; ai < static_cast<uint32_t>(e.actions.size()); ai++) {
				const fc::ActionDef &a = e.actions[ai];
				if (a.verb != fc::V_MOD) {
					continue;
				}
				for (const fc::ModKV &kv : a.mod_entries) {
					int ki = static_cast<int>(kv.key);
					p.always_by_key[ki].push_back(fc::AlwaysModEntry{ ei, ai, kv.val });
					p.always_mask[ki >> 6] |= (uint64_t(1) << (ki & 63));
					p.has_any_always = true;
				}
			}
		} else {
			int evi = static_cast<int>(e.on);
			p.listeners[evi].push_back(ei);
			p.listener_mask |= (uint64_t(1) << evi);
			if (e.on == fc::EV_BATCH_ENDED) {
				p.has_batch_ended_listener = true;
			}
		}
	}
	p.has_stack_more = !p.always_by_key[fc::MK_STACK_MORE].empty();

	// Precompute ModSplitMeta for every always-on ModKeyId preserving exact fold order.
	for (int ki = 0; ki < fc::MK_COUNT; ki++) {
		const auto &entries = p.always_by_key[ki];
		if (entries.empty()) {
			continue;
		}
		fc::ModSplitMeta &sp = p.always_splits[ki];
		uint32_t n_fixed = 0;
		bool all_unfilt = true;
		double unfilt_sum = 0.0;
		double null_sum = 0.0;
		for (size_t i = 0; i < entries.size(); i++) {
			const fc::AlwaysModEntry &entry = entries[i];
			const fc::EffectDef &e = p.effects[entry.eff_idx];
			if (e.conds.empty() && !e.has_scale) {
				n_fixed++;
				const fc::ActionDef &a = e.actions[entry.act_idx];
				if (a.mod_filt.has_any) {
					all_unfilt = false;
				} else {
					unfilt_sum += entry.val * 1.0;
				}
				if (fc::EffectRunner::matches(k, a.mod_filt, nullptr)) {
					null_sum += entry.val * 1.0;
				}
			} else {
				all_unfilt = false;
				break;
			}
		}
		sp.n_fixed = n_fixed;
		sp.all_fixed = (n_fixed == static_cast<uint32_t>(entries.size()));
		sp.all_unfiltered_fixed = sp.all_fixed && all_unfilt;
		sp.unfiltered_sum = sp.all_unfiltered_fixed ? unfilt_sum : 0.0;
		sp.null_ctx_sum = sp.all_fixed ? null_sum : 0.0;
	}
}

} // namespace

namespace fc_bridge {

int index_of_name(const std::vector<std::string> &v, const String &name) {
	std::string n = name.utf8().get_data();
	for (size_t i = 0; i < v.size(); i++) {
		if (v[i] == n) {
			return static_cast<int>(i);
		}
	}
	return -1;
}

int index_of_status(const fc::Constants &k, const String &name) {
	std::string n = name.utf8().get_data();
	for (size_t i = 0; i < k.status.size(); i++) {
		if (k.status[i].name == n) {
			return static_cast<int>(i);
		}
	}
	return -1;
}

int buff_key_id(const String &s) {
	static const char *names[fc::NBK] = {
		"speed", "qi_max", "dmg", "dmg_phys", "phys_dampen", "regen", "hregen", "evade", "acc", "crit"
	};
	for (int i = 0; i < fc::NBK; i++) {
		if (s == String(names[i])) {
			return i;
		}
	}
	return -1;
}

int debuff_key_id(const String &s) {
	static const char *names[fc::NDK] = {
		"cost_up", "phys_taken", "critdmg_taken", "crit_taken", "chaos_soul_taken", "evade_down", "acc_down",
		"heal_taken_down"
	};
	for (int i = 0; i < fc::NDK; i++) {
		if (s == String(names[i])) {
			return i;
		}
	}
	return -1;
}

fc::Setup unpack_setup(const fc::Constants &k, const Dictionary &setup) {
	fc::Setup out;
	if (setup.has("no_heal")) {
		out.no_heal = static_cast<bool>(setup["no_heal"]);
	}
	if (setup.has("start_health_share") && setup["start_health_share"].get_type() != Variant::NIL) {
		out.start_health_share = static_cast<double>(setup["start_health_share"]);
	}
	if (setup.has("start_qi_share") && setup["start_qi_share"].get_type() != Variant::NIL) {
		out.start_qi_share = static_cast<double>(setup["start_qi_share"]);
	}
	if (setup.has("tags") && setup["tags"].get_type() != Variant::NIL) {
		Reader r;
		std::vector<std::string> raw;
		if (r.read_strings(setup["tags"], raw)) {
			out.tags.reserve(raw.size());
			for (const std::string &ts : raw) {
				int32_t tid = k.intern_tag(ts);
				if (tid != fc::TAG_NONE && std::find(out.tags.begin(), out.tags.end(), tid) == out.tags.end()) {
					out.tags.push_back(tid);
				}
			}
		}
	}
	return out;
}

bool unpack_status_spec(const fc::Constants &k, const Dictionary &sd, fc::StatusSpec &out, String &err,
		bool allow_flat_extras) {
	if (!sd.has("id")) {
		err = "status spec missing id";
		return false;
	}
	String id_str = String(sd["id"]);
	out = fc::StatusSpec();
	out.sid = index_of_status(k, id_str);
	if (out.sid < 0) {
		err = String("unknown status: ") + id_str;
		return false;
	}
	if (sd.has("stacks") && sd["stacks"].get_type() != Variant::NIL) {
		out.stacks = static_cast<double>(sd["stacks"]);
	} else if (!allow_flat_extras) {
		err = String("status ") + id_str + " missing stacks";
		return false;
	} else {
		out.stacks = 1.0;
	}
	if (sd.has("chance") && sd["chance"].get_type() != Variant::NIL) {
		out.chance = static_cast<double>(sd["chance"]);
	} else if (!allow_flat_extras) {
		err = String("status ") + id_str + " missing chance";
		return false;
	} else {
		out.chance = 1.0;
	}
	if (sd.has("extra") && sd["extra"].get_type() == Variant::DICTIONARY) {
		Dictionary ex = sd["extra"];
		apply_status_extra(k, ex, out);
	}
	if (allow_flat_extras) {
		apply_status_extra(k, sd, out);
	}
	return true;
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
			out.push_back(String::utf8(r.hit_kind.c_str(), static_cast<int64_t>(r.hit_kind.size())));
			out.push_back(String::utf8(r.name.c_str(), static_cast<int64_t>(r.name.size())));
			break;
		case fc::LK_STACKS:
		case fc::LK_STATUS:
			out.push_back(String::chr(r.other));
			out.push_back(String::utf8(r.name.c_str(), static_cast<int64_t>(r.name.size())));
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
			out.push_back(String::utf8(r.name.c_str(), static_cast<int64_t>(r.name.size())));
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
		meters[String::utf8(mid.c_str(), static_cast<int64_t>(mid.size()))] = static_cast<double>(s.meters[i]) / 1000.0;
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
		item["art_id"] = String::utf8(art.id.c_str(), static_cast<int64_t>(art.id.size()));
		const std::string &tpl = art.talisman_template.empty() ? art.id : art.talisman_template;
		item["template"] = String::utf8(tpl.c_str(), static_cast<int64_t>(tpl.size()));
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
		arr.push_back(String::utf8(rsn.c_str(), static_cast<int64_t>(rsn.size())));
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
	fc::Constants &k = out->k;
	Reader r;

#define NUM(x) k.x = r.num(d, #x)
	NUM(fatigue_start);
	NUM(fatigue_units);
	NUM(fatigue_pow);
	NUM(time_limit);
	k.fatigue_by_realm = r.flag(d, "fatigue_by_realm");
	NUM(health_mult);
	NUM(regen_base);
	NUM(regen_k);
	NUM(cost_scale);
	NUM(drain_scale);
	NUM(cooldown_min);
	NUM(basic_cooldown);
	NUM(pulse);
	NUM(bypass_cap);
	NUM(pierce_cap);
	NUM(health_units);
	NUM(qi_units);
	NUM(cost_red_cap);
	NUM(reserve_cap);
	NUM(pay_keep_health);
	NUM(min_hit);
	NUM(crit_cap);
	NUM(evade_cap);
	NUM(recharge_delay);
	NUM(shield_recharge);
	NUM(min_batch);
	NUM(curse_duration_max);
	NUM(slowed_time_pct);
	NUM(status_chance_min);
	NUM(status_chance_max);
	NUM(cleanse_min_stacks);
	NUM(soul_beta);
	NUM(rho_min);
	NUM(soul_cap);
	NUM(curse_heal_taken_max);
	NUM(curse_cost_raise_max);
	NUM(curse_drain_raise_max);
	NUM(broken_threshold);
	NUM(escape_realm_step);
	NUM(escape_lock_penalty);
	NUM(escape_min);
	NUM(escape_max);
	NUM(sundered_res_pts);
	NUM(exposed_res_all);
	NUM(leaking_bill_up);
	NUM(heavy_cost_up);
	NUM(stagnation_dampen);
	NUM(withering_heal_taken);
	NUM(slackened_soul_res);
	NUM(trig_budget);
	NUM(trig_floor_u);
#undef NUM

	k.curse_slots = static_cast<int>(r.num(d, "curse_slots"));
	k.slowed_cap = static_cast<int>(r.num(d, "slowed_cap"));
	k.trig_cap = static_cast<int>(r.num(d, "trig_cap"));
	k.trig_depth = static_cast<int>(r.num(d, "trig_depth"));
	k.avoid_budget = static_cast<int>(r.num_or(d, "avoid_budget", 2.0));
	k.fire_log_ms = static_cast<int64_t>(r.num_or(d, "fire_log_ms", 30000.0));
	k.pulse_ms = static_cast<int64_t>(r.num(d, "pulse_ms"));
	k.time_limit_ms = static_cast<int64_t>(r.num(d, "time_limit_ms"));
	k.fatigue_start_ms = static_cast<int64_t>(r.num(d, "fatigue_start_ms"));
	k.cooldown_min_ms = static_cast<int64_t>(r.num(d, "cooldown_min_ms"));
	k.recharge_delay_ms = static_cast<int64_t>(r.num(d, "recharge_delay_ms"));
	k.soul_lockout_ms = static_cast<int64_t>(r.num(d, "soul_lockout_ms"));
	k.escape_channel_ms = static_cast<int64_t>(r.num(d, "escape_channel_ms"));
	if (r.has(d, "delay_window_ms")) {
		k.delay_window_ms = static_cast<int64_t>(r.num_or(d, "delay_window_ms", 3000.0));
	} else if (r.has(d, "delay_window")) {
		k.delay_window_ms = fc::ms(r.num_or(d, "delay_window", 3.0));
	} else {
		k.delay_window_ms = 3000;
	}
	k.fight_hour_ms = r.has(d, "fight_hour_ms") ? static_cast<int64_t>(r.num_or(d, "fight_hour_ms", 15000.0))
			: (r.has(d, "fight_hour") ? fc::ms(r.num_or(d, "fight_hour", 15.0)) : 15000);
	k.lost_last_keep_ms = r.has(d, "lost_last_keep_ms") ? static_cast<int64_t>(r.num_or(d, "lost_last_keep_ms", 10000.0))
			: (r.has(d, "lost_last_keep") ? fc::ms(r.num_or(d, "lost_last_keep", 10.0)) : 10000);
	k.composed_after_ms = r.has(d, "composed_after_ms") ? static_cast<int64_t>(r.num_or(d, "composed_after_ms", 3000.0))
			: (r.has(d, "composed_after") ? fc::ms(r.num_or(d, "composed_after", 3.0)) : 3000);
	k.pressing_after_ms = r.has(d, "pressing_after_ms") ? static_cast<int64_t>(r.num_or(d, "pressing_after_ms", 3000.0))
			: (r.has(d, "pressing_after") ? fc::ms(r.num_or(d, "pressing_after", 3.0)) : 3000);
	k.act_window_ms = r.has(d, "act_window_ms") ? static_cast<int64_t>(r.num_or(d, "act_window_ms", 3000.0))
			: (r.has(d, "act_window") ? fc::ms(r.num_or(d, "act_window", 3.0)) : 3000);
	k.delay_falloff = r.num_or(d, "delay_falloff", 0.5);
	k.summon_c = r.num_or(d, "summon_c", 0.5);
	k.summon_for = r.num_or(d, "summon_for", 10.0);
	k.injury_every = r.num_or(d, "injury_every", 3.0);
	k.refuse_down_health = r.num_or(d, "refuse_down_health", 1.0);

	if (!r.ok()) {
		out->error = r.err;
		return out;
	}

	r.read_doubles(d, "realm_def", k.realm_def, 5);
	r.read_doubles(d, "u", k.u, 5);
	r.read_doubles(d, "supp", k.supp, 5);
	r.read_doubles(d, "block_unit", k.block_unit, 5);

	std::vector<double> layer_caps_vec;
	std::vector<double> l1_soft_vec;
	r.read_doubles(d, "layer_caps", layer_caps_vec, fc::MAX_LAYERS);
	r.read_doubles(d, "l1_soft", l1_soft_vec, 2);
	if (!r.ok()) {
		out->error = r.err;
		return out;
	}
	for (int i = 0; i < fc::MAX_LAYERS; i++) {
		k.layer_caps[i] = layer_caps_vec[static_cast<size_t>(i)];
	}
	k.l1_soft[0] = l1_soft_vec[0];
	k.l1_soft[1] = l1_soft_vec[1];

	// Vocabularies: dtypes, elements, optional tags & request_tags
	if (!d.has("dtypes") || !d.has("elements")) {
		out->error = "missing dtypes or elements vocabulary";
		return out;
	}
	if (!r.read_strings(d["dtypes"], k.dt_names) || !r.read_strings(d["elements"], k.el_names)) {
		out->error = "dtypes and elements must be string arrays";
		return out;
	}
	if (static_cast<int>(k.dt_names.size()) > fc::MAXDT || static_cast<int>(k.el_names.size()) > fc::MAXEL) {
		out->error = "vocabulary too large";
		return out;
	}
	k.ndt = static_cast<int>(k.dt_names.size());
	k.nel = static_cast<int>(k.el_names.size());
	k.dt_phys = fc_bridge::index_of_name(k.dt_names, "phys");
	k.dt_elem = fc_bridge::index_of_name(k.dt_names, "elem");
	k.dt_chaos = fc_bridge::index_of_name(k.dt_names, "chaos");
	k.dt_soul = fc_bridge::index_of_name(k.dt_names, "soul");
	k.dt_cold = fc_bridge::index_of_name(k.dt_names, "cold");
	k.el_ice = fc_bridge::index_of_name(k.el_names, "ice");
	k.el_water = fc_bridge::index_of_name(k.el_names, "water");
	k.el_wood = fc_bridge::index_of_name(k.el_names, "wood");
	if (k.dt_phys < 0 || k.dt_elem < 0 || k.dt_chaos < 0 || k.dt_soul < 0) {
		out->error = "dtypes lacks phys, elem, chaos or soul";
		return out;
	}

	// Dense tag vocabulary (0..N-1) from k["tags"] (and k["request_tags"] if provided)
	if (d.has("tags") && d["tags"].get_type() != Variant::NIL) {
		std::vector<std::string> raw_tags;
		if (!r.read_strings(d["tags"], raw_tags)) {
			out->error = "tags must be a string array";
			return out;
		}
		k.tag_names.reserve(raw_tags.size());
		for (const std::string &ts : raw_tags) {
			add_dense_tag(k, ts);
		}
	}
	if (d.has("request_tags") && d["request_tags"].get_type() != Variant::NIL) {
		std::vector<std::string> req_tags;
		if (r.read_strings(d["request_tags"], req_tags)) {
			for (const std::string &ts : req_tags) {
				add_dense_tag(k, ts);
			}
		}
	}
	k.tag_talisman = k.intern_tag("talisman");
	k.tag_rekindled = k.intern_tag("rekindled");
	k.tag_movement = k.intern_tag("movement");
	k.tag_art = k.intern_tag("art");
	k.tag_basic = k.intern_tag("basic");
	k.tag_companion = k.intern_tag("companion");
	k.tag_trigger = k.intern_tag("trigger");
	k.tag_curse = k.intern_tag("curse");
	k.tag_tick = k.intern_tag("tick");
	k.tag_composed = k.intern_tag("composed");
	k.tag_pressing = k.intern_tag("pressing");
	k.tag_field = k.intern_tag("field");

	// Element buff/debuff/tick/elem_type tables
	if (!d.has("buff") || !d.has("debuff") || !d.has("tick_type") || !d.has("elem_type") || !d.has("status")) {
		out->error = "missing required table (buff, debuff, tick_type, elem_type, or status)";
		return out;
	}
	Dictionary buff = d["buff"];
	Dictionary debuff = d["debuff"];
	Dictionary tick_type = d["tick_type"];
	Dictionary elem_type = d["elem_type"];

	Array bk = buff.keys();
	for (int i = 0; i < bk.size(); i++) {
		int e = fc_bridge::index_of_name(k.el_names, bk[i]);
		if (e < 0) {
			out->error = String("BUFF names an unknown element: ") + String(bk[i]);
			return out;
		}
		Dictionary tab = buff[bk[i]];
		Array tk = tab.keys();
		for (int j = 0; j < tk.size(); j++) {
			int key = fc_bridge::buff_key_id(tk[j]);
			if (key < 0) {
				out->error = String("BUFF has an unknown stat: ") + String(tk[j]);
				return out;
			}
			k.buff_tab[e][key] = static_cast<double>(tab[tk[j]]);
		}
	}

	Array dk = debuff.keys();
	for (int i = 0; i < dk.size(); i++) {
		int e = fc_bridge::index_of_name(k.el_names, dk[i]);
		if (e < 0) {
			out->error = String("DEBUFF names an unknown element: ") + String(dk[i]);
			return out;
		}
		Dictionary tab = debuff[dk[i]];
		Array tk = tab.keys();
		double burn = 0.0;
		double poison = 0.0;
		for (int j = 0; j < tk.size(); j++) {
			String name = tk[j];
			double v = static_cast<double>(tab[tk[j]]);
			if (name == "burn") {
				burn = v;
			} else if (name == "poison") {
				poison = v;
			} else {
				int key = fc_bridge::debuff_key_id(name);
				if (key < 0) {
					out->error = String("DEBUFF has an unknown stat: ") + name;
					return out;
				}
				k.debuff_tab[e][key] = v;
			}
		}
		k.tick_c[e] = burn + poison;
	}

	Array tt = tick_type.keys();
	for (int i = 0; i < tt.size(); i++) {
		int e = fc_bridge::index_of_name(k.el_names, tt[i]);
		int dt = fc_bridge::index_of_name(k.dt_names, tick_type[tt[i]]);
		if (e < 0 || dt < 0) {
			out->error = "TICK_TYPE names an unknown element or type";
			return out;
		}
		k.tick_dt[e] = dt;
	}

	Array et = elem_type.keys();
	for (int i = 0; i < et.size(); i++) {
		int e = fc_bridge::index_of_name(k.el_names, et[i]);
		int dt = fc_bridge::index_of_name(k.dt_names, elem_type[et[i]]);
		if (e < 0 || dt < 0) {
			out->error = "ELEM_TYPE names an unknown element or type";
			return out;
		}
		k.elem_dt[e] = dt;
	}

	for (int e = 0; e < k.nel; e++) {
		if (k.tick_c[e] != 0.0 && k.tick_dt[e] < 0) {
			out->error = "an element ticks but has no TICK_TYPE";
			return out;
		}
	}

	// Status catalogue (+ synthetic internal_injury slot for store_damage)
	Dictionary status = d["status"];
	Array sk = status.keys();
	if (sk.size() + 1 > fc::MAXST) {
		out->error = "too many statuses";
		return out;
	}
	for (int i = 0; i < sk.size(); i++) {
		Dictionary sd = status[sk[i]];
		fc::StatusDef s;
		s.name = String(sk[i]).utf8().get_data();
		s.name_hash = fc::fnv1a_64(s.name);
		s.tag_id = k.intern_tag(s.name);
		if (!sd.has("kind")) {
			out->error = String("status ") + String(sk[i]) + " missing kind";
			return out;
		}
		String kind = sd["kind"];
		s.is_tick = kind == "tick";
		s.is_curse = kind == "curse";
		if (sd.has("dtype") && sd["dtype"].get_type() != Variant::NIL) {
			s.dtype = fc_bridge::index_of_name(k.dt_names, sd["dtype"]);
			if (s.dtype < 0) {
				out->error = String("status ") + String(sk[i]) + " has an unknown dtype";
				return out;
			}
		}
		s.c_tick = r.num_or(sd, "c_tick", 0.0);
		s.has_dur = sd.has("dur") && sd["dur"].get_type() != Variant::NIL;
		s.dur = s.has_dur ? static_cast<double>(sd["dur"]) : 0.0;
		s.has_cap = sd.has("cap") && sd["cap"].get_type() != Variant::NIL;
		s.cap = s.has_cap ? static_cast<double>(sd["cap"]) : 0.0;
		s.on_qi = r.flag(sd, "on_qi");
		s.has_standing = sd.has("standing") && sd["standing"].get_type() != Variant::NIL;
		s.standing = s.has_standing ? static_cast<double>(sd["standing"]) : 0.0;
		s.stacking_none = sd.has("stacking") && String(sd["stacking"]) == "none";
		s.has_lockout = sd.has("lockout") && sd["lockout"].get_type() != Variant::NIL;
		s.lockout = s.has_lockout ? static_cast<double>(sd["lockout"]) : 0.0;
		s.stack_timers = r.flag(sd, "stack_timers");
		s.clock_stop = r.flag(sd, "clock_stop");
		s.falloff = r.flag(sd, "falloff");
		s.timer_resisted = r.flag(sd, "timer_resisted");
		s.holds_caster = r.flag(sd, "holds_caster");
		s.slow_per_stack = r.num_or(sd, "slow", s.name == "drunk" ? r.num_or(d, "drunk_slow", 0.08) : 0.0);
		s.acc_down = r.num_or(sd, "acc_down", s.name == "drunk" ? r.num_or(d, "drunk_acc_down", 0.1) : 0.0);
		s.water_taken_at = r.num_or(sd, "water_taken_at", s.name == "drunk" ? r.num_or(d, "drunk_water_taken_at", 3.0) : 0.0);
		s.water_taken = r.num_or(sd, "water_taken", s.name == "drunk" ? r.num_or(d, "drunk_water_taken", 0.1) : 0.0);
		s.wake_cut = r.num_or(sd, "wake_cut", s.name == "sleep" ? r.num_or(d, "sleep_wake_cut", 0.2) : 0.0);
		k.status.push_back(std::move(s));
	}

	int ii_idx = fc_bridge::index_of_status(k, String("internal_injury"));
	if (ii_idx < 0) {
		fc::StatusDef ii;
		ii.name = "internal_injury";
		ii.name_hash = fc::fnv1a_64(ii.name);
		ii.tag_id = k.intern_tag(ii.name);
		ii.is_tick = false;
		ii.is_curse = false;
		ii_idx = static_cast<int>(k.status.size());
		k.status.push_back(std::move(ii));
	}
	k.sid_internal_injury = ii_idx;

	auto sidx = [&](const char *n) { return fc_bridge::index_of_status(k, String(n)); };
	k.sid_sundered = sidx("sundered");
	k.sid_exposed = sidx("exposed");
	k.sid_leaking = sidx("leaking_ward");
	k.sid_heavy = sidx("heavy_breath");
	k.sid_stagnation = sidx("stagnation");
	k.sid_withering = sidx("withering");
	k.sid_slackened = sidx("slackened_soul");
	k.sid_slowed = sidx("slowed_time");
	k.sid_silence = sidx("silence");
	k.sid_sealed = sidx("sealed_meridian");
	k.sid_off_guard = sidx("off_guard");
	k.sid_bound = sidx("bound");
	k.sid_sleep = sidx("sleep");
	k.sid_charmed = sidx("charmed");
	k.sid_drunk = sidx("drunk");
	if (k.sid_sundered < 0 || k.sid_exposed < 0 || k.sid_leaking < 0 || k.sid_heavy < 0 || k.sid_stagnation < 0
			|| k.sid_withering < 0 || k.sid_slackened < 0 || k.sid_slowed < 0 || k.sid_silence < 0 || k.sid_sealed < 0
			|| k.sid_off_guard < 0 || k.sid_bound < 0) {
		out->error = "the status catalogue lacks a status the engine reads";
		return out;
	}
	if (!r.ok()) {
		out->error = r.err;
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
	if (d.has("refused")) {
		String reason = String(d["refused"]);
		out->error = reason.is_empty() ? String("profile refused") : (String("profile refused: ") + reason);
		return out;
	}

	const fc::Constants &k = kref->k;
	fc::Profile &p = out->p;
	Reader r;

	p.realm = static_cast<int>(r.num(d, "realm"));
	if (!r.ok()) {
		out->error = r.err;
		return out;
	}
	if (p.realm < 0 || p.realm > 4) {
		out->error = "realm out of range";
		return out;
	}

#define NUM(x) p.x = r.num(d, #x)
	NUM(m);
	NUM(n_body);
	NUM(n_qi);
	NUM(crit);
	NUM(crit_mult);
	NUM(evade);
	NUM(acc);
	NUM(body_shield);
	NUM(ward_pts);
	NUM(ward_layer);
	NUM(drain);
	NUM(block);
	NUM(body_pts);
	NUM(body_block);
	NUM(bs_mult);
	NUM(regen_bonus);
	NUM(hregen);
	NUM(healing);
	NUM(cost_red);
	NUM(hp_pay);
	NUM(gain_on_hit);
	NUM(leech_qi);
	NUM(leech_hp);
	NUM(reserved);
	NUM(stage_mult);
	NUM(art_speed_pct);
	NUM(basic_speed_pct);
	NUM(opening_haste_pct);
	NUM(ward_bill_pct);
	NUM(cleanse_cost);
	NUM(cleanse_share);
	NUM(divine_sense);
	NUM(soul_res);
	NUM(x_soul);
	NUM(tam_ma);
	NUM(timer_resist);
	NUM(basic_coef_add);
#undef NUM
	p.cleanse_pulse = static_cast<int>(r.num(d, "cleanse_pulse"));
	p.boss = r.flag(d, "boss");
	p.has_batch_ended_listener = r.flag(d, "has_batch_ended_listener");
	p.refusals = static_cast<int>(r.num_or(d, "refusals", 1.0));
	if (!r.ok()) {
		out->error = r.err;
		return out;
	}

	// Stances / states (Slice 3 + Slice 5a tags) — unpacked before effects so V_STATE resolves densely.
	// Accepts both Dictionary ({id: state_dict}) and Array ([{id, ...}]) layouts.
	std::unordered_map<std::string, int> state_index;
	auto unpack_one_state = [&](const std::string &sid, const Dictionary &sd) -> bool {
		if (sid.empty()) {
			out->error = "state has empty id";
			return false;
		}
		Array sdk = sd.keys();
		for (int j = 0; j < sdk.size(); j++) {
			std::string f = String(sdk[j]).utf8().get_data();
			if (f != "id" && f != "mods" && f != "suppress" && f != "start" && f != "tags" && f != "name"
					&& f != "text") {
				out->error = String("state ") + String(sid.c_str()) + " unknown field: " + String(f.c_str());
				return false;
			}
		}
		fc::StateDef st;
		st.id = sid;
		st.id_hash = fc::fnv1a_64(sid);
		if (sd.has("tags") && sd["tags"].get_type() != Variant::NIL) {
			std::vector<std::string> stags;
			if (!r.read_strings(sd["tags"], stags)) {
				out->error = String("state ") + String(sid.c_str()) + " tags must be a string array";
				return false;
			}
			st.tags.reserve(stags.size());
			for (const std::string &tg : stags) {
				int32_t tid = k.intern_tag(tg);
				if (tid != fc::TAG_NONE) {
					st.tags.push_back(tid);
					if (tid == k.tag_composed) {
						st.is_composed = true;
					} else if (tid == k.tag_pressing) {
						st.is_pressing = true;
					} else if (tid == k.tag_field) {
						st.is_field = true;
					}
				}
			}
		}
		if (sd.has("mods") && sd["mods"].get_type() != Variant::NIL) {
			if (sd["mods"].get_type() != Variant::DICTIONARY) {
				out->error = String("state ") + String(sid.c_str()) + " mods must be a Dictionary";
				return false;
			}
			Dictionary sm = sd["mods"];
			Array smk = sm.keys();
			for (int j = 0; j < smk.size(); j++) {
				std::string ks = String(smk[j]).utf8().get_data();
				fc::ModKeyId mk = fc::MK_L1;
				if (!parse_mod_key(ks, mk)) {
					out->error = String("state ") + String(sid.c_str()) + " unknown or unported mod key: "
							+ String(ks.c_str());
					return false;
				}
				double v = static_cast<double>(sm[smk[j]]);
				st.mods.push_back(fc::ModKV{ mk, v });
				int ki = static_cast<int>(mk);
				st.mod_mask[ki >> 6] |= (uint64_t(1) << (ki & 63));
			}
		}
		if (sd.has("suppress") && sd["suppress"].get_type() != Variant::NIL) {
			std::vector<std::string> sup_raw;
			if (!r.read_strings(sd["suppress"], sup_raw)) {
				out->error = String("state ") + String(sid.c_str()) + " suppress must be a string array";
				return false;
			}
			st.suppress_art_hashes.reserve(sup_raw.size());
			for (const std::string &aid : sup_raw) {
				st.suppress_art_hashes.push_back(fc::fnv1a_64(aid));
			}
		}
		int idx = static_cast<int>(p.states.size());
		state_index[sid] = idx;
		p.states.push_back(std::move(st));
		if (r.flag(sd, "start") && p.state_start_idx < 0) {
			p.state_start_idx = idx;
		}
		return true;
	};
	if (d.has("states") && d["states"].get_type() != Variant::NIL) {
		if (d["states"].get_type() == Variant::DICTIONARY) {
			Dictionary sdict = d["states"];
			Array skeys = sdict.keys();
			p.states.reserve(static_cast<size_t>(skeys.size()));
			for (int i = 0; i < skeys.size(); i++) {
				std::string sid = String(skeys[i]).utf8().get_data();
				if (sdict[skeys[i]].get_type() != Variant::DICTIONARY) {
					out->error = String("state ") + String(sid.c_str()) + " must be a Dictionary";
					return out;
				}
				if (!unpack_one_state(sid, sdict[skeys[i]])) {
					return out;
				}
			}
		} else if (d["states"].get_type() == Variant::ARRAY) {
			Array sarr = d["states"];
			p.states.reserve(static_cast<size_t>(sarr.size()));
			for (int i = 0; i < sarr.size(); i++) {
				if (sarr[i].get_type() != Variant::DICTIONARY) {
					out->error = "state entry must be a Dictionary";
					return out;
				}
				Dictionary sd = sarr[i];
				std::string sid = (sd.has("id") && sd["id"].get_type() != Variant::NIL)
						? std::string(String(sd["id"]).utf8().get_data())
						: std::string();
				if (!unpack_one_state(sid, sd)) {
					return out;
				}
			}
		} else {
			out->error = "states must be a Dictionary or Array";
			return out;
		}
	}
	if (d.has("state_start") && d["state_start"].get_type() != Variant::NIL) {
		std::string ss = String(d["state_start"]).utf8().get_data();
		if (!ss.empty()) {
			auto it = state_index.find(ss);
			if (it == state_index.end()) {
				out->error = String("state_start names undefined state: ") + String(ss.c_str());
				return out;
			}
			p.state_start_idx = it->second;
		}
	}

	// Self-counter definitions (Slice 2) — unpacked before arts & effects so own.counter.* resolves densely.
	std::unordered_map<std::string, int> counter_index;
	if (d.has("counter_def") && d["counter_def"].get_type() == Variant::DICTIONARY) {
		Dictionary cdefs = d["counter_def"];
		Array ckeys = cdefs.keys();
		p.counter_defs.reserve(static_cast<size_t>(ckeys.size()));
		for (int i = 0; i < ckeys.size(); i++) {
			std::string cid = String(ckeys[i]).utf8().get_data();
			if (cid.empty()) {
				out->error = "counter_def has empty counter id";
				return out;
			}
			if (cdefs[ckeys[i]].get_type() != Variant::DICTIONARY) {
				out->error = String("counter_def ") + String(cid.c_str()) + " must be a Dictionary";
				return out;
			}
			Dictionary cd = cdefs[ckeys[i]];
			Array cdk = cd.keys();
			for (int j = 0; j < cdk.size(); j++) {
				std::string f = String(cdk[j]).utf8().get_data();
				if (f != "id" && f != "cap" && f != "has_cap" && f != "decay_per_pulse" && f != "decay_share" && f != "each_for"
						&& f != "name" && f != "text" && f != "upkeep") {
					out->error = String("counter ") + String(cid.c_str()) + " unknown field: " + String(f.c_str());
					return out;
				}
			}
			fc::CounterDef c;
			c.id = cid;
			c.id_hash = fc::fnv1a_64(cid);
			if (cd.has("has_cap") && cd["has_cap"].get_type() != Variant::NIL) {
				c.has_cap = static_cast<bool>(cd["has_cap"]);
			} else {
				c.has_cap = cd.has("cap") && cd["cap"].get_type() != Variant::NIL;
			}
			c.cap = c.has_cap ? r.num_or(cd, "cap", 0.0) : 0.0;
			c.cap_int = c.has_cap ? static_cast<int>(c.cap) : 0;
			c.decay_per_pulse = r.num_or(cd, "decay_per_pulse", 0.0);
			c.decay_share = r.num_or(cd, "decay_share", 0.0);
			c.each_for = r.num_or(cd, "each_for", 0.0);
			if (cd.has("upkeep") && cd["upkeep"].get_type() == Variant::DICTIONARY) {
				Dictionary upd = cd["upkeep"];
				if (!upd.is_empty()) {
					std::string pool_s = (upd.has("pool") && upd["pool"].get_type() != Variant::NIL)
							? std::string(String(upd["pool"]).utf8().get_data())
							: std::string("qi");
					if (pool_s != "qi" && pool_s != "hp") {
						out->error = String("counter ") + String(cid.c_str()) + " unknown upkeep pool: "
								+ String(pool_s.c_str());
						return out;
					}
					c.has_upkeep = true;
					c.upkeep_is_qi = (pool_s == "qi");
					c.upkeep_per_stack = r.num_or(upd, "per_stack", 0.0);
				}
			}
			counter_index[cid] = static_cast<int>(p.counter_defs.size());
			p.counter_defs.push_back(std::move(c));
		}
	}

	// Typed resistance by damage type
	if (!d.has("resist")) {
		out->error = "missing key: resist";
		return out;
	}
	Dictionary resist = d["resist"];
	Array rk = resist.keys();
	for (int i = 0; i < rk.size(); i++) {
		int dt = fc_bridge::index_of_name(k.dt_names, rk[i]);
		if (dt < 0) {
			out->error = String("resist names an unknown type: ") + String(rk[i]);
			return out;
		}
		p.resist[dt] = static_cast<double>(resist[rk[i]]);
	}

	// Layers (0 or 5 values)
	if (!d.has("layers")) {
		out->error = "missing key: layers";
		return out;
	}
	std::vector<double> layers_vec;
	if (!r.read_doubles(d, "layers", layers_vec, -1)) {
		out->error = r.err;
		return out;
	}
	if (layers_vec.size() == fc::MAX_LAYERS) {
		p.has_layers = true;
		for (int i = 0; i < fc::MAX_LAYERS; i++) {
			p.layers[i] = layers_vec[static_cast<size_t>(i)];
		}
	} else if (!layers_vec.empty()) {
		out->error = "layers must list 5 values";
		return out;
	}

	// Stack power and duration %, flat [kind * nel + element]
	std::vector<double> spw;
	if (!r.read_doubles(d, "stack_power", spw, 2 * k.nel)) {
		out->error = "stack_power has the wrong length";
		return out;
	}
	for (int ki = 0; ki < 2; ki++) {
		for (int e = 0; e < k.nel; e++) {
			p.stack_power[ki][e] = spw[static_cast<size_t>(ki * k.nel + e)];
		}
	}

	p.stack_dur_has = r.flag(d, "stack_dur_has");
	if (p.stack_dur_has) {
		std::vector<double> sdp;
		if (!r.read_doubles(d, "stack_dur_pct", sdp, 2 * k.nel)) {
			out->error = "stack_dur_pct has the wrong length";
			return out;
		}
		for (int ki = 0; ki < 2; ki++) {
			for (int e = 0; e < k.nel; e++) {
				p.stack_dur_pct[ki][e] = sdp[static_cast<size_t>(ki * k.nel + e)];
			}
		}
	}

	// Stack aliases
	if (d.has("stack_alias")) {
		Dictionary alias = d["stack_alias"];
		Array ak = alias.keys();
		for (int i = 0; i < ak.size(); i++) {
			int e = fc_bridge::index_of_name(k.el_names, ak[i]);
			if (e < 0) {
				out->error = String("stack_alias names an unknown element: ") + String(ak[i]);
				return out;
			}
			Array lst = alias[ak[i]];
			for (int j = 0; j < lst.size(); j++) {
				int e2 = fc_bridge::index_of_name(k.el_names, lst[j]);
				if (e2 < 0) {
					out->error = String("stack_alias names an unknown element: ") + String(lst[j]);
					return out;
				}
				p.alias[e].push_back(e2);
				p.has_alias = true;
			}
		}
	}

	// Shields
	if (!d.has("shields")) {
		out->error = "missing key: shields";
		return out;
	}
	Array shields = d["shields"];
	p.shields.reserve(static_cast<size_t>(shields.size()));
	for (int i = 0; i < shields.size(); i++) {
		Dictionary sd = shields[i];
		fc::ShieldDef s;
		s.size = r.num(sd, "size");
		s.standing = r.flag(sd, "standing");
		s.pieces = static_cast<int>(r.num(sd, "pieces"));
		s.floor_share = r.num(sd, "floor_share");
		if (!sd.has("stops")) {
			out->error = "shield missing stops";
			return out;
		}
		Dictionary stops = sd["stops"];
		Array stk = stops.keys();
		for (int j = 0; j < stk.size(); j++) {
			String nm = stk[j];
			if (nm == "ticks") {
				s.has_ticks = true;
				s.ticks = static_cast<double>(stops[stk[j]]);
				continue;
			}
			int dt = fc_bridge::index_of_name(k.dt_names, nm);
			if (dt < 0) {
				out->error = String("shield stops names an unknown type: ") + nm;
				return out;
			}
			s.has_stop[dt] = true;
			s.stops[dt] = static_cast<double>(stops[stk[j]]);
		}
		p.shields.push_back(s);
	}

	// Extra wards
	if (!d.has("wards")) {
		out->error = "missing key: wards";
		return out;
	}
	Array wards = d["wards"];
	p.wards.reserve(static_cast<size_t>(wards.size()));
	for (int i = 0; i < wards.size(); i++) {
		Dictionary wd = wards[i];
		fc::WardDef w;
		w.model = static_cast<int>(r.num(wd, "model"));
		if (w.model < fc::WM_DRAIN || w.model > fc::WM_CAST) {
			out->error = String("ward has unknown model: ") + String::num_int64(w.model);
			return out;
		}
		w.block = r.num(wd, "block");
		w.shield = r.num(wd, "shield");
		w.cost = r.num(wd, "cost");
		w.drain = r.num(wd, "drain");
		w.cooldown = r.num(wd, "cooldown");
		w.up = r.num(wd, "up");
		w.evade = r.num(wd, "evade");
		if (!wd.has("payload")) {
			out->error = "ward missing payload";
			return out;
		}
		Dictionary pay = wd["payload"];
		Array pk = pay.keys();
		for (int j = 0; j < pk.size(); j++) {
			String nm = pk[j];
			if (nm == "all") {
				w.payload_all = static_cast<double>(pay[pk[j]]);
				continue;
			}
			int dt = fc_bridge::index_of_name(k.dt_names, nm);
			if (dt < 0) {
				out->error = String("ward payload names an unknown type: ") + nm;
				return out;
			}
			w.payload[dt] = static_cast<double>(pay[pk[j]]);
		}
		p.wards.push_back(w);
	}

	// Slice 5a world-depth: prepared pill, meters, tech_layers, and M1 Phu Bao
	if (d.has("pill") && d["pill"].get_type() == Variant::DICTIONARY && !Dictionary(d["pill"]).is_empty()) {
		Dictionary pd = d["pill"];
		std::string pel = (pd.has("element") && pd["element"].get_type() != Variant::NIL)
				? std::string(String(pd["element"]).utf8().get_data())
				: std::string();
		int smoke_el = -1;
		if (pel == "water") {
			smoke_el = k.el_ice;
		} else if (pel.empty()) {
			smoke_el = k.el_wood;
		} else {
			smoke_el = fc_bridge::index_of_name(k.el_names, String(pel.c_str()));
		}
		if (smoke_el < 0) {
			out->error = String("pill unknown element: ") + String(pel.c_str());
			return out;
		}
		p.has_pill = true;
		p.pill_smoke_el = smoke_el;
		p.pill_grade = static_cast<int>(r.num_or(pd, "grade", 1.0));
		p.pill_fail = r.num_or(pd, "fail", 0.0);
	}

	std::unordered_map<std::string, int> meter_index;
	if (d.has("meters") && d["meters"].get_type() == Variant::DICTIONARY) {
		Dictionary mdict = d["meters"];
		Array mkeys = mdict.keys();
		p.meters.reserve(static_cast<size_t>(mkeys.size()));
		for (int i = 0; i < mkeys.size(); i++) {
			std::string mid = String(mkeys[i]).utf8().get_data();
			if (mdict[mkeys[i]].get_type() != Variant::DICTIONARY) {
				out->error = String("meter ") + String(mid.c_str()) + " must be a Dictionary";
				return out;
			}
			Dictionary md = mdict[mkeys[i]];
			fc::MeterDef mdef;
			mdef.id = mid;
			mdef.id_hash = fc::fnv1a_64(mid);
			mdef.start = r.num_or(md, "start", 0.0);
			mdef.p = r.num_or(md, "p", 0.0);
			meter_index[mid] = static_cast<int>(p.meters.size());
			p.meters.push_back(std::move(mdef));
		}
	}

	if (d.has("tech_layers") && d["tech_layers"].get_type() == Variant::DICTIONARY) {
		Dictionary tdict = d["tech_layers"];
		Array tkeys = tdict.keys();
		p.tech_layers.reserve(static_cast<size_t>(tkeys.size()));
		for (int i = 0; i < tkeys.size(); i++) {
			std::string tid = String(tkeys[i]).utf8().get_data();
			fc::TechLayerDef tdef;
			tdef.id_hash = fc::fnv1a_64(tid);
			tdef.layer = static_cast<int>(tdict[tkeys[i]]);
			p.tech_layers.push_back(tdef);
		}
	}

	if (d.has("phu_bao") && d["phu_bao"].get_type() == Variant::DICTIONARY && !Dictionary(d["phu_bao"]).is_empty()) {
		Dictionary pb = d["phu_bao"];
		fc::PhuBaoDef &pbd = p.phu_bao;
		pbd = fc::PhuBaoDef();
		pbd.present = true;
		pbd.id = (pb.has("id") && pb["id"].get_type() != Variant::NIL)
				? std::string(String(pb["id"]).utf8().get_data())
				: std::string("phu_bao");
		pbd.id_hash = fc::fnv1a_64(pbd.id);
		pbd.tier = static_cast<int>(r.num_or(pb, "tier", 2.0));
		if (pbd.tier < 0 || pbd.tier > 4) {
			out->error = String("phu_bao ") + String(pbd.id.c_str()) + ": tier out of range";
			return out;
		}
		pbd.c_pb = r.num_or(pb, "c_pb", 3.0);
		pbd.m_pb = pb.has("M_pb") ? r.num_or(pb, "M_pb", 45.0) : r.num_or(pb, "m_pb", 45.0);
		std::string pb_dt_s = (pb.has("dtype") && pb["dtype"].get_type() != Variant::NIL)
				? std::string(String(pb["dtype"]).utf8().get_data())
				: std::string("phys");
		int pb_dtype = fc_bridge::index_of_name(k.dt_names, String(pb_dt_s.c_str()));
		if (pb_dtype < 0) {
			out->error = String("phu_bao ") + String(pbd.id.c_str()) + ": unknown dtype " + String(pb_dt_s.c_str());
			return out;
		}
		std::string pb_el_s = (pb.has("element") && pb["element"].get_type() != Variant::NIL)
				? std::string(String(pb["element"]).utf8().get_data())
				: std::string();
		int pb_element = fc_bridge::index_of_name(k.el_names, String(pb_el_s.c_str()));
		if (pb_element < 0) {
			out->error = String("phu_bao ") + String(pbd.id.c_str()) + ": unknown element " + String(pb_el_s.c_str());
			return out;
		}
		if (pb.has("parts") && pb["parts"].get_type() == Variant::ARRAY && Array(pb["parts"]).size() > 0) {
			Array pts = pb["parts"];
			pbd.parts.reserve(static_cast<size_t>(pts.size()));
			for (int i = 0; i < pts.size(); i++) {
				if (pts[i].get_type() != Variant::ARRAY || Array(pts[i]).size() < 3) {
					out->error = String("phu_bao ") + String(pbd.id.c_str()) + ": malformed parts entry";
					return out;
				}
				Array pt = pts[i];
				fc::PhuBaoPart part;
				part.share = static_cast<double>(pt[0]);
				part.dtype = fc_bridge::index_of_name(k.dt_names, String(pt[1]));
				part.element = fc_bridge::index_of_name(k.el_names, String(pt[2]));
				if (part.dtype < 0 || part.element < 0) {
					out->error = String("phu_bao ") + String(pbd.id.c_str()) + ": part unknown dtype or element";
					return out;
				}
				pbd.parts.push_back(part);
			}
		} else {
			pbd.parts.push_back(fc::PhuBaoPart{ 1.0, pb_dtype, pb_element });
		}
		if (pb.has("tags") && pb["tags"].get_type() != Variant::NIL) {
			std::vector<std::string> raw_tags;
			if (r.read_strings(pb["tags"], raw_tags)) {
				pbd.tags.reserve(raw_tags.size());
				for (const std::string &ts : raw_tags) {
					int32_t tid = k.intern_tag(ts);
					if (tid != fc::TAG_NONE) {
						pbd.tags.push_back(tid);
					}
				}
			}
		} else {
			pbd.tags.push_back(k.intern_tag("talisman"));
			pbd.tags.push_back(k.intern_tag("hit"));
		}
		pbd.armed = r.flag(pb, "armed");
		if (pb.has("unarmed_reason") && pb["unarmed_reason"].get_type() != Variant::NIL) {
			pbd.unarmed_reason = String(pb["unarmed_reason"]).utf8().get_data();
		}
		double pb_ready_cd = r.num_or(pb, "ready_cd", 2.5);
		pbd.ready_cd_ms = pb.has("ready_cd_ms") && pb["ready_cd_ms"].get_type() != Variant::NIL
				? static_cast<int64_t>(pb["ready_cd_ms"])
				: fc::ms(pb_ready_cd);
		pbd.windup_ms = static_cast<int64_t>(r.num_or(pb, "windup_ms", 0.0));
		pbd.qi_share = r.num_or(pb, "qi_share", 0.0);
		pbd.blood_ratio = r.num_or(pb, "blood_ratio", 0.50);
		pbd.uses_per_fight = static_cast<int>(r.num_or(pb, "uses_per_fight", 1.0));
		pbd.neg_dmg_mult = r.num_or(pb, "neg_dmg_mult", 1.0);
		if (pb.has("guards") && pb["guards"].get_type() == Variant::ARRAY) {
			Array gs = pb["guards"];
			pbd.guards.reserve(static_cast<size_t>(gs.size()));
			for (int i = 0; i < gs.size(); i++) {
				if (gs[i].get_type() != Variant::DICTIONARY) {
					out->error = String("phu_bao ") + String(pbd.id.c_str()) + ": guard must be a Dictionary";
					return out;
				}
				fc::CondDef gc;
				String gerr;
				if (!unpack_cond(k, counter_index, gs[i], gc, gerr)) {
					out->error = String("phu_bao ") + String(pbd.id.c_str()) + " guard: " + gerr;
					return out;
				}
				pbd.guards.push_back(std::move(gc));
			}
		}
		if (pb.has("gate_conds") && pb["gate_conds"].get_type() == Variant::ARRAY) {
			Array gcs = pb["gate_conds"];
			pbd.gate_conds.reserve(static_cast<size_t>(gcs.size()));
			for (int i = 0; i < gcs.size(); i++) {
				if (gcs[i].get_type() != Variant::DICTIONARY) {
					out->error = String("phu_bao ") + String(pbd.id.c_str()) + ": gate_cond must be a Dictionary";
					return out;
				}
				fc::CondDef gc;
				String gerr;
				if (!unpack_cond(k, counter_index, gcs[i], gc, gerr)) {
					out->error = String("phu_bao ") + String(pbd.id.c_str()) + " gate_cond: " + gerr;
					return out;
				}
				pbd.gate_conds.push_back(std::move(gc));
			}
		}
		p.has_phu_bao_conds = !pbd.guards.empty() || !pbd.gate_conds.empty();
	}

	// Arts
	if (!d.has("arts")) {
		out->error = "missing key: arts";
		return out;
	}
	Array arts = d["arts"];
	p.arts.reserve(static_cast<size_t>(arts.size()));
	for (int i = 0; i < arts.size(); i++) {
		if (arts[i].get_type() != Variant::DICTIONARY) {
			out->error = "art entry must be a Dictionary";
			return out;
		}
		Dictionary ad = arts[i];
		fc::ArtDef a;
		String aerr;
		if (!unpack_art_base(k, ad, a, aerr)) {
			out->error = aerr;
			return out;
		}
		if (!a.movement_counter.empty()) {
			auto mcit = counter_index.find(a.movement_counter);
			a.movement_counter_idx = (mcit != counter_index.end()) ? mcit->second : -1;
		}
		if (ad.has("movements") && ad["movements"].get_type() == Variant::ARRAY) {
			Array mvs = ad["movements"];
			a.movements.reserve(static_cast<size_t>(mvs.size()));
			for (int j = 0; j < mvs.size(); j++) {
				if (mvs[j].get_type() != Variant::DICTIONARY) {
					out->error = String("art ") + String(a.id.c_str()) + ": movement must be a Dictionary";
					return out;
				}
				Dictionary mvd = mvs[j];
				fc::ArtMovementDef mv;
				mv.n = static_cast<int>(r.num_or(mvd, "n", 0.0));
				Variant do_v = mvd.has("do") ? mvd["do"] : (mvd.has("actions") ? mvd["actions"] : Variant());
				if (do_v.get_type() == Variant::ARRAY) {
					Array acts = do_v;
					mv.actions.reserve(static_cast<size_t>(acts.size()));
					for (int ai = 0; ai < acts.size(); ai++) {
						if (acts[ai].get_type() != Variant::DICTIONARY) {
							out->error = String("art ") + String(a.id.c_str()) + " movement action must be a Dictionary";
							return out;
						}
						fc::ActionDef act;
						String merr;
						if (!unpack_action(k, counter_index, state_index, meter_index, acts[ai], act, merr)) {
							out->error = String("art ") + String(a.id.c_str()) + " movement action: " + merr;
							return out;
						}
						mv.actions.push_back(std::move(act));
					}
				}
				mv.pseudo_effect = fc::EffectDef();
				if (mvd.has("effect_id") && mvd["effect_id"].get_type() != Variant::NIL
						&& !String(mvd["effect_id"]).is_empty()) {
					mv.pseudo_effect.id = String(mvd["effect_id"]).utf8().get_data();
				} else {
					mv.pseudo_effect.id = a.id + "-movement";
				}
				mv.pseudo_effect.id_hash = fc::fnv1a_64(mv.pseudo_effect.id);
				mv.pseudo_effect.on = fc::EV_ART_FIRED;
				a.movements.push_back(std::move(mv));
			}
			if (!a.movements.empty()) {
				p.has_art_movements = true;
			}
		}
		if (ad.has("guards") && ad["guards"].get_type() == Variant::ARRAY) {
			Array gs = ad["guards"];
			a.guards.reserve(static_cast<size_t>(gs.size()));
			for (int j = 0; j < gs.size(); j++) {
				if (gs[j].get_type() != Variant::DICTIONARY) {
					out->error = String("art ") + String(a.id.c_str()) + ": guard must be a Dictionary";
					return out;
				}
				fc::CondDef gc;
				String gerr;
				if (!unpack_cond(k, counter_index, gs[j], gc, gerr)) {
					out->error = String("art ") + String(a.id.c_str()) + " guard: " + gerr;
					return out;
				}
				a.guards.push_back(std::move(gc));
			}
			if (!a.guards.empty()) {
				p.has_art_guards = true;
			}
		}
		if (ad.has("steps") && ad["steps"].get_type() != Variant::NIL) {
			if (ad["steps"].get_type() != Variant::ARRAY) {
				out->error = String("art ") + String(a.id.c_str()) + ": steps must be an Array";
				return out;
			}
			Array steps = ad["steps"];
			a.steps.reserve(static_cast<size_t>(steps.size()));
			for (int j = 0; j < steps.size(); j++) {
				if (steps[j].get_type() != Variant::DICTIONARY) {
					out->error = String("art ") + String(a.id.c_str()) + ": step must be a Dictionary";
					return out;
				}
				Dictionary sd = steps[j];
				fc::ArtStepDef step;
				Variant conds_v = sd.has("conds") ? sd["conds"] : (sd.has("unlock") ? sd["unlock"] : Variant());
				if (conds_v.get_type() == Variant::ARRAY) {
					Array cs = conds_v;
					step.conds.reserve(static_cast<size_t>(cs.size()));
					for (int ci = 0; ci < cs.size(); ci++) {
						if (cs[ci].get_type() != Variant::DICTIONARY) {
							out->error = String("art ") + String(a.id.c_str()) + " step cond must be a Dictionary";
							return out;
						}
						fc::CondDef c;
						String cerr;
						if (!unpack_cond(k, counter_index, cs[ci], c, cerr)) {
							out->error = String("art ") + String(a.id.c_str()) + " step cond: " + cerr;
							return out;
						}
						step.conds.push_back(std::move(c));
					}
				}
				step.hp_cost = r.num_or(sd, "hp_cost", 0.0);
				if (sd.has("pay") && sd["pay"].get_type() == Variant::ARRAY) {
					Array pays = sd["pay"];
					step.pay.reserve(static_cast<size_t>(pays.size()));
					for (int pi = 0; pi < pays.size(); pi++) {
						if (pays[pi].get_type() != Variant::DICTIONARY) {
							out->error = String("art ") + String(a.id.c_str()) + " step pay must be a Dictionary";
							return out;
						}
						fc::ActionDef act;
						String perr;
						if (!unpack_action(k, counter_index, state_index, meter_index, pays[pi], act, perr)) {
							out->error = String("art ") + String(a.id.c_str()) + " step pay: " + perr;
							return out;
						}
						step.pay.push_back(std::move(act));
					}
				}
				step.pay_effect = fc::EffectDef();
				if (sd.has("pay_effect_id") && sd["pay_effect_id"].get_type() != Variant::NIL
						&& !String(sd["pay_effect_id"]).is_empty()) {
					step.pay_effect.id = String(sd["pay_effect_id"]).utf8().get_data();
				} else {
					step.pay_effect.id = a.id + "-step";
				}
				step.pay_effect.id_hash = fc::fnv1a_64(step.pay_effect.id);
				step.pay_effect.on = fc::EV_ART_FIRED;
				if (sd.has("art") && sd["art"].get_type() == Variant::DICTIONARY) {
					auto step_art = std::make_shared<fc::ArtDef>();
					String serr;
					if (!unpack_art_base(k, sd["art"], *step_art, serr)) {
						out->error = String("art ") + String(a.id.c_str()) + " step art: " + serr;
						return out;
					}
					step_art->guards.clear();
					step_art->steps.clear();
					step_art->empower.clear();
					step_art->movements.clear();
					step.art = std::move(step_art);
				} else if ((sd.has("override") && sd["override"].get_type() == Variant::DICTIONARY)
						|| (sd.has("ov") && sd["ov"].get_type() == Variant::DICTIONARY)) {
					Dictionary ovd = sd.has("override") ? Dictionary(sd["override"]) : Dictionary(sd["ov"]);
					fc::ArtOverrideDef ov;
					String oerr;
					if (!unpack_override(k, ovd, ov, oerr)) {
						out->error = String("art ") + String(a.id.c_str()) + " step override: " + oerr;
						return out;
					}
					auto step_art = std::make_shared<fc::ArtDef>(a.copy_for_firing());
					fc::apply_override(*step_art, ov, k);
					step.art = std::move(step_art);
				} else {
					out->error = String("art ") + String(a.id.c_str()) + ": step missing art or override Dictionary";
					return out;
				}
				a.steps.push_back(std::move(step));
			}
			if (!a.steps.empty()) {
				p.has_art_steps_or_empower = true;
			}
		}
		if (ad.has("empower") && ad["empower"].get_type() != Variant::NIL) {
			if (ad["empower"].get_type() != Variant::ARRAY) {
				out->error = String("art ") + String(a.id.c_str()) + ": empower must be an Array";
				return out;
			}
			Array emps = ad["empower"];
			a.empower.reserve(static_cast<size_t>(emps.size()));
			for (int j = 0; j < emps.size(); j++) {
				if (emps[j].get_type() != Variant::DICTIONARY) {
					out->error = String("art ") + String(a.id.c_str()) + ": empower entry must be a Dictionary";
					return out;
				}
				Dictionary ed = emps[j];
				fc::ArtEmpowerDef em;
				Variant conds_v = ed.has("conds") ? ed["conds"] : (ed.has("if") ? ed["if"] : Variant());
				if (conds_v.get_type() == Variant::ARRAY) {
					Array cs = conds_v;
					em.conds.reserve(static_cast<size_t>(cs.size()));
					for (int ci = 0; ci < cs.size(); ci++) {
						if (cs[ci].get_type() != Variant::DICTIONARY) {
							out->error = String("art ") + String(a.id.c_str()) + " empower cond must be a Dictionary";
							return out;
						}
						fc::CondDef c;
						String cerr;
						if (!unpack_cond(k, counter_index, cs[ci], c, cerr)) {
							out->error = String("art ") + String(a.id.c_str()) + " empower cond: " + cerr;
							return out;
						}
						em.conds.push_back(std::move(c));
					}
				}
				if (ed.has("pay") && ed["pay"].get_type() == Variant::ARRAY) {
					Array pays = ed["pay"];
					em.pay.reserve(static_cast<size_t>(pays.size()));
					for (int pi = 0; pi < pays.size(); pi++) {
						if (pays[pi].get_type() != Variant::DICTIONARY) {
							out->error = String("art ") + String(a.id.c_str()) + " empower pay must be a Dictionary";
							return out;
						}
						fc::ActionDef act;
						String perr;
						if (!unpack_action(k, counter_index, state_index, meter_index, pays[pi], act, perr)) {
							out->error = String("art ") + String(a.id.c_str()) + " empower pay: " + perr;
							return out;
						}
						em.pay.push_back(std::move(act));
					}
				}
				em.pay_effect = fc::EffectDef();
				if (ed.has("pay_effect_id") && ed["pay_effect_id"].get_type() != Variant::NIL
						&& !String(ed["pay_effect_id"]).is_empty()) {
					em.pay_effect.id = String(ed["pay_effect_id"]).utf8().get_data();
				} else {
					em.pay_effect.id = a.id + "-empower";
				}
				em.pay_effect.id_hash = fc::fnv1a_64(em.pay_effect.id);
				em.pay_effect.on = fc::EV_ART_FIRED;
				Dictionary ovd;
				if (ed.has("override") && ed["override"].get_type() == Variant::DICTIONARY) {
					ovd = ed["override"];
				} else if (ed.has("ov") && ed["ov"].get_type() == Variant::DICTIONARY) {
					ovd = ed["ov"];
				} else {
					out->error = String("art ") + String(a.id.c_str()) + ": empower missing override/ov Dictionary";
					return out;
				}
				String oerr;
				if (!unpack_override(k, ovd, em.ov, oerr)) {
					out->error = String("art ") + String(a.id.c_str()) + " empower override: " + oerr;
					return out;
				}
				a.empower.push_back(std::move(em));
			}
			if (!a.empower.empty()) {
				p.has_art_steps_or_empower = true;
			}
		}
		p.arts.push_back(std::move(a));
	}

	// Formations feeds (Slice 4; fighter_profile.gd:94-96): accepts [from, to, ms] arrays or {from/from_slot, to/to_slot, ms} dicts.
	if (d.has("feeds") && d["feeds"].get_type() != Variant::NIL) {
		if (d["feeds"].get_type() != Variant::ARRAY) {
			out->error = "feeds must be an Array";
			return out;
		}
		Array feeds = d["feeds"];
		p.feeds.reserve(static_cast<size_t>(feeds.size()));
		for (int i = 0; i < feeds.size(); i++) {
			fc::FeedDef fd;
			if (feeds[i].get_type() == Variant::ARRAY) {
				Array fa = feeds[i];
				if (fa.size() < 3) {
					out->error = "feed entry array must have 3 elements [from, to, ms]";
					return out;
				}
				fd.from_slot = static_cast<int>(fa[0]);
				fd.to_slot = static_cast<int>(fa[1]);
				fd.ms = static_cast<int64_t>(fa[2]);
			} else if (feeds[i].get_type() == Variant::DICTIONARY) {
				Dictionary fdict = feeds[i];
				if (fdict.has("from")) {
					fd.from_slot = static_cast<int>(fdict["from"]);
				} else if (fdict.has("from_slot")) {
					fd.from_slot = static_cast<int>(fdict["from_slot"]);
				} else {
					out->error = "feed entry missing from/from_slot";
					return out;
				}
				if (fdict.has("to")) {
					fd.to_slot = static_cast<int>(fdict["to"]);
				} else if (fdict.has("to_slot")) {
					fd.to_slot = static_cast<int>(fdict["to_slot"]);
				} else {
					out->error = "feed entry missing to/to_slot";
					return out;
				}
				fd.ms = static_cast<int64_t>(r.num_or(fdict, "ms", 0.0));
			} else {
				out->error = "feed entry must be an Array or Dictionary";
				return out;
			}
			if (fd.from_slot < 0 || static_cast<size_t>(fd.from_slot) >= p.arts.size()
					|| fd.to_slot < 0 || static_cast<size_t>(fd.to_slot) >= p.arts.size()) {
				out->error = "feed slot out of range";
				return out;
			}
			p.feeds.push_back(fd);
		}
	}

	// Companions
	if (!d.has("companions")) {
		out->error = "missing key: companions";
		return out;
	}
	Array comps = d["companions"];
	p.companions.reserve(static_cast<size_t>(comps.size()));
	for (int i = 0; i < comps.size(); i++) {
		Dictionary cd = comps[i];
		fc::CompanionDef c;
		c.c = r.num(cd, "c");
		if (!cd.has("dtype")) {
			out->error = "companion missing dtype";
			return out;
		}
		c.dtype = fc_bridge::index_of_name(k.dt_names, cd["dtype"]);
		c.cd = r.num(cd, "cd");
		c.comp_id = cd.has("comp_id") ? String(cd["comp_id"]).utf8().get_data() : "";
		if (c.dtype < 0) {
			out->error = String("companion has an unknown type: ") + String(cd["dtype"]);
			return out;
		}
		if (cd.has("tags") && cd["tags"].get_type() != Variant::NIL) {
			std::vector<std::string> raw_tags;
			if (r.read_strings(cd["tags"], raw_tags)) {
				for (const std::string &ts : raw_tags) {
					int32_t tid = k.intern_tag(ts);
					if (tid != fc::TAG_NONE) {
						c.tags.push_back(tid);
					}
				}
			}
		}
		p.companions.push_back(std::move(c));
	}

	// Effects (Slice 2)
	if (d.has("effects") && d["effects"].get_type() == Variant::ARRAY) {
		Array effs = d["effects"];
		p.effects.reserve(static_cast<size_t>(effs.size()));
		std::unordered_map<std::string, uint32_t> eid_to_idx;
		for (int i = 0; i < effs.size(); i++) {
			if (effs[i].get_type() != Variant::DICTIONARY) {
				out->error = "effect entry must be a Dictionary";
				return out;
			}
			Dictionary ed = effs[i];
			if (!ed.has("id") || !ed.has("on")) {
				out->error = "effect missing id or on";
				return out;
			}
			fc::EffectDef e;
			e.id = String(ed["id"]).utf8().get_data();
			if (e.id.empty()) {
				out->error = "effect has empty id";
				return out;
			}
			e.id_hash = fc::fnv1a_64(e.id);
			auto eid_it = eid_to_idx.find(e.id);
			if (eid_it == eid_to_idx.end()) {
				uint32_t idx = static_cast<uint32_t>(eid_to_idx.size());
				eid_to_idx.emplace(e.id, idx);
				e.eff_state_idx = idx;
			} else {
				e.eff_state_idx = eid_it->second;
			}

			std::string on_s = String(ed["on"]).utf8().get_data();
			if (!parse_event_id(on_s, e.on)) {
				out->error = String("effect ") + String(e.id.c_str()) + ": unknown or unported event: "
						+ String(on_s.c_str());
				return out;
			}

			if (ed.has("filter") && ed["filter"].get_type() == Variant::DICTIONARY) {
				String ferr;
				if (!unpack_filter(k, ed["filter"], e.filter, ferr)) {
					out->error = String("effect ") + String(e.id.c_str()) + ": " + ferr;
					return out;
				}
			}

			if (ed.has("conds") && ed["conds"].get_type() == Variant::ARRAY) {
				Array cs = ed["conds"];
				e.conds.reserve(static_cast<size_t>(cs.size()));
				for (int j = 0; j < cs.size(); j++) {
					if (cs[j].get_type() != Variant::DICTIONARY) {
						out->error = String("effect ") + String(e.id.c_str()) + ": cond must be a Dictionary";
						return out;
					}
					fc::CondDef c;
					String cerr;
					if (!unpack_cond(k, counter_index, cs[j], c, cerr)) {
						out->error = String("effect ") + String(e.id.c_str()) + ": " + cerr;
						return out;
					}
					e.conds.push_back(std::move(c));
				}
			}

			bool has_sc = ed.has("has_scale") && ed["has_scale"].get_type() != Variant::NIL
					? static_cast<bool>(ed["has_scale"])
					: (ed.has("scale") && ed["scale"].get_type() == Variant::DICTIONARY
							&& !Dictionary(ed["scale"]).is_empty());
			if (has_sc) {
				if (!ed.has("scale") || ed["scale"].get_type() != Variant::DICTIONARY) {
					out->error = String("effect ") + String(e.id.c_str()) + ": has_scale set without scale Dictionary";
					return out;
				}
				String serr;
				if (!unpack_scale(k, counter_index, ed["scale"], e.scale, serr)) {
					out->error = String("effect ") + String(e.id.c_str()) + ": " + serr;
					return out;
				}
				e.has_scale = true;
			}

			e.per_fight = static_cast<int>(r.num_or(ed, "per_fight", -1.0));
			e.per_pulse = static_cast<int>(r.num_or(ed, "per_pulse", -1.0));
			e.cooldown = r.num_or(ed, "cooldown", -1.0);
			e.per_firing = static_cast<int>(r.num_or(ed, "per_firing", -1.0));
			e.scale_per_pulse = r.num_or(ed, "scale_per_pulse", -1.0);
			e.chance = r.num_or(ed, "chance", 1.0);
			e.held = r.flag(ed, "held");
			if (e.held) {
				std::string hu_s = (ed.has("held_until") && ed["held_until"].get_type() != Variant::NIL)
						? std::string(String(ed["held_until"]).utf8().get_data())
						: std::string();
				if (!parse_event_id(hu_s, e.held_until) || e.held_until == fc::EV_ALWAYS) {
					out->error = String("effect ") + String(e.id.c_str()) + ": unknown or unported held_until: "
							+ String(hu_s.c_str());
					return out;
				}
				e.held_cap = r.num_or(ed, "held_cap", -1.0);
			}

			if (ed.has("actions") && ed["actions"].get_type() == Variant::ARRAY) {
				Array acts = ed["actions"];
				e.actions.reserve(static_cast<size_t>(acts.size()));
				for (int j = 0; j < acts.size(); j++) {
					if (acts[j].get_type() != Variant::DICTIONARY) {
						out->error = String("effect ") + String(e.id.c_str()) + ": action must be a Dictionary";
						return out;
					}
					fc::ActionDef act;
					String aerr;
					if (!unpack_action(k, counter_index, state_index, meter_index, acts[j], act, aerr)) {
						out->error = String("effect ") + String(e.id.c_str()) + ": " + aerr;
						return out;
					}
					e.actions.push_back(std::move(act));
				}
			}
			p.effects.push_back(std::move(e));
		}
		p.n_unique_eids = eid_to_idx.size();
		index_effects(k, p);
	}

	if (!r.ok()) {
		out->error = r.err;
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
