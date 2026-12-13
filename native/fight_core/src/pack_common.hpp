#pragma once

#include "types.hpp"

#include <algorithm>
#include <cstddef>
#include <cstdint>
#include <memory>
#include <string>
#include <string_view>
#include <type_traits>
#include <unordered_map>
#include <utility>
#include <vector>

namespace fc {
namespace pack {

namespace detail {

template <typename Adapter, typename = void>
struct HasIsString : std::false_type {};

template <typename Adapter>
struct HasIsString<Adapter,
		std::void_t<decltype(Adapter::is_string(std::declval<const typename Adapter::Val &>()))>> : std::true_type {};

template <typename Adapter, typename = void>
struct HasIsNumber : std::false_type {};

template <typename Adapter>
struct HasIsNumber<Adapter,
		std::void_t<decltype(Adapter::is_number(std::declval<const typename Adapter::Val &>()))>> : std::true_type {};

template <typename Adapter, typename = void>
struct HasIsBool : std::false_type {};

template <typename Adapter>
struct HasIsBool<Adapter,
		std::void_t<decltype(Adapter::is_bool(std::declval<const typename Adapter::Val &>()))>> : std::true_type {};

template <typename Adapter, typename = void>
struct HasTryGet : std::false_type {};

template <typename Adapter>
struct HasTryGet<Adapter,
		std::void_t<decltype(Adapter::try_get(std::declval<const typename Adapter::Val &>(),
				std::declval<const char *>(), std::declval<typename Adapter::Val &>()))>> : std::true_type {};

template <typename Adapter, typename = void>
struct HasIsEmpty : std::false_type {};

template <typename Adapter>
struct HasIsEmpty<Adapter,
		std::void_t<decltype(Adapter::is_empty(std::declval<const typename Adapter::Val &>()))>> : std::true_type {};

template <typename Adapter>
inline bool adapter_is_string(const typename Adapter::Val &v) {
	if constexpr (HasIsString<Adapter>::value) {
		return Adapter::is_string(v);
	} else {
		return !Adapter::is_nil(v) && !Adapter::is_dict(v) && !Adapter::is_array(v);
	}
}

template <typename Adapter>
inline bool adapter_is_number(const typename Adapter::Val &v) {
	if constexpr (HasIsNumber<Adapter>::value) {
		return Adapter::is_number(v);
	} else {
		return !Adapter::is_nil(v) && !Adapter::is_dict(v) && !Adapter::is_array(v);
	}
}

template <typename Adapter>
inline bool adapter_is_bool(const typename Adapter::Val &v) {
	if constexpr (HasIsBool<Adapter>::value) {
		return Adapter::is_bool(v);
	} else {
		return false;
	}
}

template <typename Adapter>
inline bool try_get_field(const typename Adapter::Val &d, const char *key, typename Adapter::Val &out) {
	if constexpr (HasTryGet<Adapter>::value) {
		return Adapter::try_get(d, key, out);
	} else {
		if (!Adapter::has(d, key)) {
			return false;
		}
		out = Adapter::get(d, key);
		return true;
	}
}

template <typename Adapter>
inline bool try_get_non_nil(const typename Adapter::Val &d, const char *key, typename Adapter::Val &out) {
	return try_get_field<Adapter>(d, key, out) && !Adapter::is_nil(out);
}

template <typename Adapter>
inline bool dict_is_empty(const typename Adapter::Val &d) {
	if (!Adapter::is_dict(d)) {
		return true;
	}
	if constexpr (HasIsEmpty<Adapter>::value) {
		return Adapter::is_empty(d);
	} else {
		bool empty = true;
		Adapter::for_each_key(d, [&](const std::string &, const typename Adapter::Val &) -> bool {
			empty = false;
			return false;
		});
		return empty;
	}
}

template <typename Adapter>
inline bool array_is_empty(const typename Adapter::Val &a) {
	if (!Adapter::is_array(a)) {
		return true;
	}
	if constexpr (HasIsEmpty<Adapter>::value) {
		return Adapter::is_empty(a);
	} else {
		bool empty = true;
		Adapter::for_each_elem(a, [&](const typename Adapter::Val &) -> bool {
			empty = false;
			return false;
		});
		return empty;
	}
}

template <typename Adapter>
inline bool has_non_nil(const typename Adapter::Val &d, const char *key) {
	typename Adapter::Val tmp;
	return try_get_non_nil<Adapter>(d, key, tmp);
}

template <typename Adapter>
struct Reader {
	using Val = typename Adapter::Val;
	std::string err;

	bool ok() const { return err.empty(); }

	bool has(const Val &d, const char *key) const {
		return Adapter::has(d, key);
	}

	double num(const Val &d, const char *key) {
		Val v;
		if (!try_get_field<Adapter>(d, key, v)) {
			fail(std::string("missing key: ") + key);
			return 0.0;
		}
		return Adapter::as_double(v);
	}

	double num_or(const Val &d, const char *key, double def) const {
		Val v;
		if (!try_get_non_nil<Adapter>(d, key, v)) {
			return def;
		}
		return Adapter::as_double(v);
	}

	bool flag(const Val &d, const char *key) const {
		Val v;
		if (!try_get_non_nil<Adapter>(d, key, v)) {
			return false;
		}
		return Adapter::as_bool(v);
	}

	bool flag_or(const Val &d, const char *key, bool def) const {
		Val v;
		if (!try_get_non_nil<Adapter>(d, key, v)) {
			return def;
		}
		return Adapter::as_bool(v);
	}

	std::string str_or(const Val &d, const char *key, const std::string &def = std::string()) const {
		Val v;
		if (!try_get_non_nil<Adapter>(d, key, v)) {
			return def;
		}
		return Adapter::as_string(v);
	}

	bool read_doubles(const Val &d, const char *key, std::vector<double> &dst, int want) {
		Val v;
		if (!try_get_field<Adapter>(d, key, v)) {
			fail(std::string("missing key: ") + key);
			return false;
		}
		dst.clear();
		if (!Adapter::is_array(v)) {
			fail(std::string("expected array for key: ") + key);
			return false;
		}
		Adapter::for_each_elem(v, [&](const Val &elem) -> bool {
			dst.push_back(Adapter::as_double(elem));
			return true;
		});
		if (want >= 0 && static_cast<int>(dst.size()) != want) {
			fail(std::string("bad length: ") + key);
			return false;
		}
		return true;
	}

	bool read_strings(const Val &v, std::vector<std::string> &dst) {
		dst.clear();
		if (!Adapter::is_array(v)) {
			return false;
		}
		Adapter::for_each_elem(v, [&](const Val &elem) -> bool {
			dst.push_back(Adapter::as_string(elem));
			return true;
		});
		return true;
	}

	void fail(const std::string &msg) {
		if (err.empty()) {
			err = msg;
		}
	}
};

} // namespace detail

// ---------------------------------------------------------------- vocabulary lookup & parser helpers
inline int index_of_name(const std::vector<std::string> &v, std::string_view name) {
	for (size_t i = 0; i < v.size(); i++) {
		if (v[i] == name) {
			return static_cast<int>(i);
		}
	}
	return -1;
}

inline int index_of_status(const Constants &k, std::string_view name) {
	for (size_t i = 0; i < k.status.size(); i++) {
		if (k.status[i].name == name) {
			return static_cast<int>(i);
		}
	}
	return -1;
}

inline int buff_key_id(std::string_view s) {
	static const std::unordered_map<std::string_view, int> kMap = {
		{ "speed", B_SPEED },
		{ "qi_max", B_QI_MAX },
		{ "dmg", B_DMG },
		{ "dmg_phys", B_DMG_PHYS },
		{ "phys_dampen", B_PHYS_DAMPEN },
		{ "regen", B_REGEN },
		{ "hregen", B_HREGEN },
		{ "evade", B_EVADE },
		{ "acc", B_ACC },
		{ "crit", B_CRIT },
	};
	auto it = kMap.find(s);
	return it != kMap.end() ? it->second : -1;
}

inline int debuff_key_id(std::string_view s) {
	static const std::unordered_map<std::string_view, int> kMap = {
		{ "cost_up", D_COST_UP },
		{ "phys_taken", D_PHYS_TAKEN },
		{ "critdmg_taken", D_CRITDMG_TAKEN },
		{ "crit_taken", D_CRIT_TAKEN },
		{ "chaos_soul_taken", D_CHAOS_SOUL_TAKEN },
		{ "evade_down", D_EVADE_DOWN },
		{ "acc_down", D_ACC_DOWN },
		{ "heal_taken_down", D_HEAL_TAKEN_DOWN },
	};
	auto it = kMap.find(s);
	return it != kMap.end() ? it->second : -1;
}

inline void add_dense_tag(Constants &k, const std::string &tag) {
	if (tag.empty()) {
		return;
	}
	if (k.tag_index.find(tag) == k.tag_index.end()) {
		int32_t id = static_cast<int32_t>(k.tag_names.size());
		k.tag_names.push_back(tag);
		k.tag_index.emplace(tag, id);
	}
}

inline bool parse_event_id(std::string_view s, EventId &out) {
	static const std::unordered_map<std::string_view, EventId> kMap = {
		{ "always", EV_ALWAYS },
		{ "fight_start", EV_FIGHT_START },
		{ "pulse", EV_PULSE },
		{ "art_fired", EV_ART_FIRED },
		{ "hit_landed", EV_HIT_LANDED },
		{ "crit", EV_CRIT },
		{ "evaded", EV_EVADED },
		{ "was_evaded", EV_WAS_EVADED },
		{ "was_hit", EV_WAS_HIT },
		{ "hit_stopped", EV_HIT_STOPPED },
		{ "tick_dealt", EV_TICK_DEALT },
		{ "tick_taken", EV_TICK_TAKEN },
		{ "heal_restored", EV_HEAL_RESTORED },
		{ "healed", EV_HEAL_RESTORED },
		{ "heal_overflow", EV_HEAL_OVERFLOW },
		{ "overflow", EV_OVERFLOW },
		{ "foe_ward_paid", EV_FOE_WARD_PAID },
		{ "foe_cost_extra", EV_FOE_COST_EXTRA },
		{ "shield_broken", EV_SHIELD_BROKEN },
		{ "status_applied", EV_STATUS_APPLIED },
		{ "cleansed", EV_CLEANSED },
		{ "soul_hit", EV_SOUL_HIT },
		{ "buff_gained", EV_BUFF_GAINED },
		{ "batch_ended", EV_BATCH_ENDED },
		{ "batch_expired", EV_BATCH_ENDED },
		{ "blocked", EV_BLOCKED },
		{ "ward_absorbed", EV_WARD_ABSORBED },
		{ "wounded", EV_WOUNDED },
		{ "broken", EV_BROKEN },
		{ "escape_failed", EV_ESCAPE_FAILED },
		{ "qi_drained", EV_QI_DRAINED },
		{ "down", EV_DOWN },
		{ "refused", EV_REFUSED },
		{ "step_unlocked", EV_STEP_UNLOCKED },
		{ "empowered", EV_EMPOWERED },
		{ "kill", EV_KILL },
		{ "pill_burned", EV_PILL_BURNED },
		{ "soul_taken", EV_SOUL_TAKEN },
		{ "decoy_struck", EV_DECOY_STRUCK },
		{ "foe_art_fired", EV_FOE_ART_FIRED },
	};
	auto it = kMap.find(s);
	if (it != kMap.end()) {
		out = it->second;
		return true;
	}
	return false;
}

inline bool parse_mod_key(std::string_view s, ModKeyId &out) {
	static const std::unordered_map<std::string_view, ModKeyId> kMap = {
		{ "L1", MK_L1 },
		{ "L2", MK_L2 },
		{ "L3", MK_L3 },
		{ "L4", MK_L4 },
		{ "L5", MK_L5 },
		{ "dmg_more", MK_DMG_MORE },
		{ "crit", MK_CRIT },
		{ "crit_mult", MK_CRIT_MULT },
		{ "evade", MK_EVADE },
		{ "acc", MK_ACC },
		{ "resist", MK_RESIST },
		{ "pen", MK_PEN },
		{ "pierce", MK_PIERCE },
		{ "block", MK_BLOCK },
		{ "tick_block", MK_TICK_BLOCK },
		{ "bypass", MK_BYPASS },
		{ "ward_bill", MK_WARD_BILL },
		{ "art_speed", MK_ART_SPEED },
		{ "basic_speed", MK_BASIC_SPEED },
		{ "opening_haste", MK_OPENING_HASTE },
		{ "basic_coef", MK_BASIC_COEF },
		{ "cost_red", MK_COST_RED },
		{ "hp_cost_red", MK_HP_COST_RED },
		{ "art_cost_hp", MK_ART_COST_HP },
		{ "blood_cast", MK_BLOOD_CAST },
		{ "shield_pays", MK_SHIELD_PAYS },
		{ "regen", MK_REGEN },
		{ "no_regen", MK_NO_REGEN },
		{ "hregen", MK_HREGEN },
		{ "hregen_inc", MK_HREGEN_INC },
		{ "healing", MK_HEALING },
		{ "heal_taken", MK_HEAL_TAKEN },
		{ "heal_cap", MK_HEAL_CAP },
		{ "gain_on_hit", MK_GAIN_ON_HIT },
		{ "leech_qi", MK_LEECH_QI },
		{ "leech_hp", MK_LEECH_HP },
		{ "dampen_taken", MK_DAMPEN_TAKEN },
		{ "soul_res", MK_SOUL_RES },
		{ "foe_soul_res", MK_FOE_SOUL_RES },
		{ "x_soul", MK_X_SOUL },
		{ "stack_grant", MK_STACK_GRANT },
		{ "stack_dur", MK_STACK_DUR },
		{ "status_dur", MK_STATUS_DUR },
		{ "status_resist", MK_STATUS_RESIST },
		{ "timer_resist", MK_TIMER_RESIST },
		{ "curse_effect", MK_CURSE_EFFECT },
		{ "curse_fast", MK_CURSE_FAST },
		{ "companion_speed", MK_COMPANION_SPEED },
		{ "companion_power", MK_COMPANION_POWER },
		{ "shield_hold", MK_SHIELD_HOLD },
		{ "qi_on_crit", MK_QI_ON_CRIT },
		{ "cast_ward_dur", MK_CAST_WARD_DUR },
		{ "escape", MK_ESCAPE },
		{ "lock", MK_LOCK },
		{ "talisman_fast", MK_TALISMAN_FAST },
		{ "ward_pct", MK_WARD_PCT },
		{ "no_block", MK_NO_BLOCK },
		{ "ignore_block", MK_IGNORE_BLOCK },
		{ "no_body_shield", MK_NO_BODY_SHIELD },
		{ "no_evade", MK_NO_EVADE },
		{ "no_gain_on_hit", MK_NO_GAIN_ON_HIT },
		{ "sure_crit", MK_SURE_CRIT },
		{ "crit_cap_to", MK_CRIT_CAP_TO },
		{ "speed_locked", MK_SPEED_LOCKED },
		{ "overheat", MK_OVERHEAT },
		{ "status_immune", MK_STATUS_IMMUNE },
		{ "tick_to_heal", MK_TICK_TO_HEAL },
		{ "counted_crit", MK_COUNTED_CRIT },
		{ "delay_immune", MK_DELAY_IMMUNE },
		{ "reflect_first", MK_REFLECT_FIRST },
		{ "stack_more", MK_STACK_MORE },
		{ "unmoved", MK_UNMOVED },
		{ "counted_curse_per", MK_COUNTED_CURSE_PER },
		{ "next_art_cost", MK_NEXT_ART_COST },
		{ "ward_fixed", MK_WARD_FIXED },
		{ "soul_reflect", MK_SOUL_REFLECT },
		{ "curse_reflect", MK_CURSE_REFLECT },
		{ "pill_double", MK_PILL_DOUBLE },
		{ "cleanse_resist", MK_CLEANSE_RESIST },
		{ "status_dur_stack", MK_STATUS_DUR_STACK },
		{ "status_chance", MK_STATUS_CHANCE },
		{ "status_chance_pct", MK_STATUS_CHANCE },
		{ "tick_evade", MK_TICK_EVADE },
		{ "double_block", MK_DOUBLE_BLOCK },
		{ "convert_least_resisted", MK_CONVERT_LEAST_RESISTED },
		{ "soul_lockout_per_art", MK_SOUL_LOCKOUT_PER_ART },
		{ "untargetable", MK_UNTARGETABLE },
		{ "companion_sink", MK_COMPANION_SINK },
		{ "body_stops_chaos", MK_BODY_STOPS_CHAOS },
		{ "body_stops_soul", MK_BODY_STOPS_SOUL },
		{ "shield_floor", MK_SHIELD_FLOOR },
		{ "shield_no_wear", MK_SHIELD_NO_WEAR },
		{ "sweep_wards", MK_SWEEP_WARDS },
		{ "max_hit_hp_share", MK_MAX_HIT_HP_SHARE },
		{ "ignore_dampen", MK_IGNORE_DAMPEN },
		{ "immune_foe_on_hit", MK_IMMUNE_FOE_ON_HIT },
		{ "no_conditional_l5", MK_NO_CONDITIONAL_L5 },
		{ "escape_instant", MK_ESCAPE_INSTANT },
		{ "escape_sure", MK_ESCAPE_SURE },
		{ "foe_layer_clip", MK_FOE_LAYER_CLIP },
		{ "foe_no_refusal", MK_FOE_NO_REFUSAL },
		{ "batch_grow", MK_BATCH_GROW },
		{ "batch_decay_flat", MK_BATCH_DECAY_FLAT },
		{ "batch_decay_share", MK_BATCH_DECAY_SHARE },
		{ "snap_cd_to_pulse", MK_SNAP_CD_TO_PULSE },
		{ "cost_over_pulse", MK_COST_OVER_PULSE },
		{ "leech_on_ticks", MK_LEECH_ON_TICKS },
		{ "foe_debuff_as_own_buff", MK_FOE_DEBUFF_AS_OWN_BUFF },
		{ "companion_to_player_pct", MK_COMPANION_TO_PLAYER_PCT },
		{ "untaught_variant_extra", MK_UNTAUGHT_VARIANT_EXTRA },
		{ "disable_full_set", MK_DISABLE_FULL_SET },
		{ "protect_counter", MK_PROTECT_COUNTER },
		{ "damage_stagger_pct", MK_DAMAGE_STAGGER_PCT },
		{ "trigger_can_crit", MK_TRIGGER_CAN_CRIT },
	};
	auto it = kMap.find(s);
	if (it != kMap.end()) {
		out = it->second;
		return true;
	}
	return false;
}

inline bool parse_ctx_kind(std::string_view s, int &out) {
	static const std::unordered_map<std::string_view, int> kMap = {
		{ "art", CK_ART },
		{ "basic", CK_BASIC },
		{ "companion", CK_COMPANION },
		{ "trigger", CK_TRIGGER },
		{ "buff", CK_BUFF },
		{ "debuff", CK_DEBUFF },
		{ "curse", CK_CURSE },
		{ "tick", CK_TICK },
		{ "pulse", CK_PULSE },
		{ "phu_bao", CK_PHU_BAO },
	};
	auto it = kMap.find(s);
	if (it != kMap.end()) {
		out = it->second;
		return true;
	}
	return false;
}

inline bool parse_cond_op(std::string_view s, CondOp &out) {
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
	} else if (s == "!=") {
		out = OP_NE;
	} else {
		return false;
	}
	return true;
}

inline bool parse_verb_id(std::string_view s, VerbId &out) {
	static const std::unordered_map<std::string_view, VerbId> kMap = {
		{ "mod", V_MOD },
		{ "gain_qi", V_GAIN_QI },
		{ "heal", V_HEAL },
		{ "free_hit", V_FREE_HIT },
		{ "stacks", V_STACKS },
		{ "status", V_STATUS },
		{ "cleanse", V_CLEANSE },
		{ "refund", V_REFUND },
		{ "burn_qi", V_BURN_QI },
		{ "shield", V_SHIELD },
		{ "self_hit", V_SELF_HIT },
		{ "emit", V_EMIT },
		{ "counter", V_COUNTER },
		{ "bank", V_BANK },
		{ "timer", V_TIMER },
		{ "state", V_STATE },
		{ "summon", V_SUMMON },
		{ "fire_art", V_FIRE_ART },
		{ "consume", V_CONSUME },
		{ "strip", V_STRIP },
		{ "refresh", V_REFRESH },
		{ "protect", V_PROTECT },
		{ "store_damage", V_STORE_DAMAGE },
		{ "return_damage", V_RETURN_DAMAGE },
		{ "cull", V_CULL },
		{ "refuse_down", V_REFUSE_DOWN },
		{ "last_act", V_LAST_ACT },
		{ "stop_clock", V_STOP_CLOCK },
		{ "last_act_window", V_LAST_ACT_WINDOW },
		{ "burn_pill", V_BURN_PILL },
		{ "burn_life", V_BURN_LIFE },
		{ "move_own_debuffs", V_MOVE_OWN_DEBUFFS },
		{ "meter", V_METER },
		{ "ward_grow", V_WARD_GROW },
		{ "release_ward", V_RELEASE_WARD },
		{ "decoy", V_DECOY },
		{ "ground_tag", V_GROUND_TAG },
		{ "swap_loadout", V_SWAP_LOADOUT },
		{ "remove_art", V_REMOVE_ART },
		{ "copy_foe_art", V_COPY_FOE_ART },
	};
	auto it = kMap.find(s);
	if (it != kMap.end()) {
		out = it->second;
		return true;
	}
	return false;
}

inline bool parse_event_field(std::string_view s, EventFieldId &out) {
	static const std::unordered_map<std::string_view, EventFieldId> kMap = {
		{ "amount", EF_AMOUNT },
		{ "share", EF_SHARE },
		{ "overflow", EF_OVERFLOW },
		{ "cost", EF_COST },
		{ "hp_paid_share", EF_HP_PAID_SHARE },
		{ "crit", EF_CRIT },
		{ "stopped", EF_STOPPED },
		{ "emitted", EF_EMITTED },
		{ "stacks", EF_STACKS },
		{ "qi", EF_QI },
		{ "rekindled", EF_REKINDLED },
		{ "stance_ward", EF_STANCE_WARD },
		{ "slot", EF_SLOT },
		{ "in_turn", EF_IN_TURN },
		{ "movement", EF_MOVEMENT },
		{ "step", EF_STEP },
		{ "grade", EF_GRADE },
		{ "failed", EF_FAILED },
		{ "reflected", EF_REFLECTED },
		{ "strip", EF_STRIP },
		{ "talisman_ward", EF_TALISMAN_WARD },
	};
	auto it = kMap.find(s);
	if (it != kMap.end()) {
		out = it->second;
		return true;
	}
	return false;
}

inline int parse_layer_idx(std::string_view s) {
	if (s == "L1") return 0;
	if (s == "L2") return 1;
	if (s == "L3") return 2;
	if (s == "L4") return 3;
	if (s == "L5") return 4;
	return -1;
}

inline bool parse_simple_side_read(std::string_view s, ReadKeyId &out) {
	static const std::unordered_map<std::string_view, ReadKeyId> kMap = {
		{ "hp_share", RK_HP_SHARE },
		{ "hp_missing_share", RK_HP_MISSING_SHARE },
		{ "qi_share", RK_QI_SHARE },
		{ "qi_missing_share", RK_QI_MISSING_SHARE },
		{ "distinct_statuses", RK_DISTINCT_STATUSES },
		{ "fired", RK_FIRED },
		{ "curses", RK_CURSES },
		{ "cleansable", RK_CLEANSABLE },
		{ "divine_sense_lead", RK_DIVINE_SENSE_LEAD },
		{ "ward_paid", RK_WARD_PAID },
		{ "body_shield_share", RK_BODY_SHIELD_SHARE },
		{ "boss", RK_BOSS },
		{ "tam_ma", RK_TAM_MA },
		{ "state.any", RK_STATE_ANY },
		{ "buff_elements", RK_BUFF_ELEMENTS },
		{ "evade", RK_EVADE },
		{ "since_hit", RK_SINCE_HIT },
		{ "hp_max_lead", RK_HP_MAX_LEAD },
		{ "composed", RK_COMPOSED },
		{ "composed_time", RK_COMPOSED_TIME },
		{ "pressing", RK_PRESSING },
		{ "foe_pressed", RK_FOE_PRESSED },
		{ "since_act", RK_SINCE_ACT },
		{ "field_up", RK_FIELD_UP },
		{ "broken", RK_BROKEN },
		{ "wounded", RK_WOUNDED },
		{ "ward_share", RK_WARD_SHARE },
		{ "ward_peak", RK_WARD_PEAK },
		{ "ward_of_peak", RK_WARD_OF_PEAK },
		{ "weapon_count", RK_WEAPON_COUNT },
		{ "sword_count", RK_SWORD_COUNT },
		{ "active_art_count", RK_ACTIVE_ART_COUNT },
		{ "art_speed_deficit", RK_ART_SPEED_DEFICIT },
		{ "qi_max_bonus_pct", RK_QI_MAX_BONUS_PCT },
		{ "incomplete_sets", RK_INCOMPLETE_SETS },
		{ "untaught_variant", RK_UNTAUGHT_VARIANT },
	};
	auto it = kMap.find(s);
	if (it != kMap.end()) {
		out = it->second;
		return true;
	}
	return false;
}

inline bool is_filter_key(std::string_view s) {
	return s == "tags" || s == "not_tags" || s == "not_art_id" || s == "is_crit" || s == "dtype" || s == "element"
			|| s == "kind" || s == "status" || s == "art_id" || s == "source" || s == "group";
}

inline bool is_temp_mod_filter_key(std::string_view s) {
	return s == "dtype" || s == "element" || s == "tags" || s == "kind";
}

inline bool is_next_cost_filter_key(std::string_view s) {
	return s == "group" || s == "tags" || s == "element" || s == "dtype" || s == "art_id";
}

// ---------------------------------------------------------------- Effect indexing
inline void index_effects(const Constants &k, Profile &p) {
	p.always_mask[0] = 0ULL;
	p.always_mask[1] = 0ULL;
	p.has_any_always = false;
	p.has_stack_more = false;
	p.has_buff_batch_ended_listener = false;
	p.has_full_set_bonus = false;
	p.culls.clear();
	p.listener_mask = 0ULL;
	for (int mk = 0; mk < MK_COUNT; mk++) {
		p.always_by_key[mk].clear();
		p.always_splits[mk] = ModSplitMeta();
	}
	for (int ev = 0; ev < EV_COUNT; ev++) {
		p.listeners[ev].clear();
	}

	for (uint32_t ei = 0; ei < static_cast<uint32_t>(p.effects.size()); ei++) {
		EffectDef &e = p.effects[ei];
		e.bank_mod_mask[0] = 0ULL;
		e.bank_mod_mask[1] = 0ULL;
		e.is_down_special = false;
		e.is_full_set_bonus = (e.id.size() > 9 && e.id.compare(0, 4, "set:") == 0
				&& e.id.compare(e.id.size() - 5, 5, ":full") == 0);
		if (e.is_full_set_bonus) {
			p.has_full_set_bonus = true;
		}
		for (uint32_t ai = 0; ai < static_cast<uint32_t>(e.actions.size()); ai++) {
			const ActionDef &a = e.actions[ai];
			if (a.verb == V_MOD) {
				for (const ModKV &kv : a.mod_entries) {
					int ki = static_cast<int>(kv.key);
					e.bank_mod_mask[ki >> 6] |= (uint64_t(1) << (ki & 63));
				}
			} else if (a.verb == V_CULL) {
				p.culls.push_back(CullEntry{ ei, a.share });
			} else if (a.verb == V_REFUSE_DOWN || a.verb == V_LAST_ACT || a.verb == V_LAST_ACT_WINDOW) {
				e.is_down_special = true;
			}
		}

		if (e.on == EV_ALWAYS) {
			for (uint32_t ai = 0; ai < static_cast<uint32_t>(e.actions.size()); ai++) {
				const ActionDef &a = e.actions[ai];
				if (a.verb != V_MOD) {
					continue;
				}
				for (const ModKV &kv : a.mod_entries) {
					int ki = static_cast<int>(kv.key);
					p.always_by_key[ki].push_back(AlwaysModEntry{ ei, ai, kv.val });
					p.always_mask[ki >> 6] |= (uint64_t(1) << (ki & 63));
					p.has_any_always = true;
				}
			}
		} else {
			int evi = static_cast<int>(e.on);
			p.listeners[evi].push_back(ei);
			p.listener_mask |= (uint64_t(1) << evi);
			if (e.on == EV_BATCH_ENDED) {
				p.has_batch_ended_listener = true;
				if (e.filter.has_kind && e.filter.kind == CK_BUFF) {
					p.has_buff_batch_ended_listener = true;
				}
			}
		}
	}
	p.has_stack_more = !p.always_by_key[MK_STACK_MORE].empty();

	// Precompute ModSplitMeta for every always-on ModKeyId preserving exact fold order.
	for (int ki = 0; ki < MK_COUNT; ki++) {
		const auto &entries = p.always_by_key[ki];
		if (entries.empty()) {
			continue;
		}
		ModSplitMeta &sp = p.always_splits[ki];
		uint32_t n_fixed = 0;
		bool all_unfilt = true;
		double unfilt_sum = 0.0;
		double null_sum = 0.0;
		for (size_t i = 0; i < entries.size(); i++) {
			const AlwaysModEntry &entry = entries[i];
			const EffectDef &e = p.effects[entry.eff_idx];
			if (e.conds.empty() && !e.has_scale) {
				n_fixed++;
				const ActionDef &a = e.actions[entry.act_idx];
				if (a.mod_filt.has_any) {
					all_unfilt = false;
				} else {
					unfilt_sum += entry.val * 1.0;
				}
				if (EffectRunner::matches(k, a.mod_filt, nullptr)) {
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

	// 0.6 SYS-A07: Auto-preload 2 realm-appropriate default combat pills if fighter has V_BURN_PILL (pill-smoke)
	// or MK_PILL_DOUBLE (Alchemist's Heart) and no explicit pill belt was supplied (unless disabled via pill_count == 0).
	if (!p.has_pill && p.pill_count != 0) {
		bool needs_pill = false;
		for (const EffectDef &e : p.effects) {
			for (const ActionDef &a : e.actions) {
				if (a.verb == V_BURN_PILL) {
					needs_pill = true;
					break;
				}
				if (a.verb == V_MOD) {
					for (const ModKV &kv : a.mod_entries) {
						if (kv.key == MK_PILL_DOUBLE) {
							needs_pill = true;
							break;
						}
					}
				}
			}
			if (needs_pill) {
				break;
			}
		}
		if (needs_pill) {
			p.has_pill = true;
			p.pill_smoke_el = (k.el_wood >= 0) ? k.el_wood : 0;
			p.pill_grade = std::max(1, std::min(5, p.realm + 1));
			p.pill_count = 2;
			p.pill_fail = 0.0;
		}
	}
}

// ---------------------------------------------------------------- generic unpackers (templated on ValAdapter)
template <typename Adapter>
inline bool apply_status_extra(const Constants &k, const typename Adapter::Val &ex, StatusSpec &sp, std::string &err) {
	using Val = typename Adapter::Val;
	Val v;
	if (detail::try_get_field<Adapter>(ex, "dur", v)) {
		sp.dur_mode = Adapter::is_nil(v) ? 1 : 2;
		sp.dur = sp.dur_mode == 2 ? Adapter::as_double(v) : 0.0;
	}
	if (detail::try_get_field<Adapter>(ex, "cap", v)) {
		sp.cap_mode = Adapter::is_nil(v) ? 1 : 2;
		sp.cap = sp.cap_mode == 2 ? Adapter::as_double(v) : 0.0;
	}
	if (detail::try_get_field<Adapter>(ex, "layer", v)) {
		sp.has_layer = true;
		sp.layer = static_cast<int>(Adapter::as_int(v));
	}
	if (detail::try_get_field<Adapter>(ex, "tag", v)) {
		sp.has_tag = true;
		sp.tag = k.intern_tag(Adapter::as_string(v));
	}
	if (detail::try_get_field<Adapter>(ex, "crossing", v)) {
		sp.has_crossing = true;
		sp.crossing = Adapter::as_bool(v);
	}
	if (detail::try_get_field<Adapter>(ex, "no_lockout", v)) {
		sp.has_no_lockout = true;
		sp.no_lockout = Adapter::as_bool(v);
	}
	if (detail::try_get_non_nil<Adapter>(ex, "every", v)) {
		sp.has_every = true;
		sp.every = Adapter::as_double(v);
	}
	if (detail::try_get_non_nil<Adapter>(ex, "cleanse_resist", v)) {
		sp.has_cleanse_resist = true;
		sp.cleanse_resist = Adapter::as_double(v);
	}
	if (detail::try_get_non_nil<Adapter>(ex, "dur_stack", v)) {
		sp.has_dur_stack = true;
		sp.dur_stack = Adapter::as_bool(v);
	}
	if (detail::try_get_non_nil<Adapter>(ex, "dtype", v)) {
		std::string ds = Adapter::as_string(v);
		if (!ds.empty()) {
			int dt = index_of_name(k.dt_names, ds);
			if (dt < 0) {
				err = "status spec unknown dtype: " + ds;
				return false;
			}
			sp.dtype = dt;
		}
	}
	return true;
}

template <typename Adapter>
inline bool unpack_status_spec(const Constants &k, const typename Adapter::Val &sd, StatusSpec &out, std::string &err,
		bool allow_flat_extras = false) {
	using Val = typename Adapter::Val;
	Val v;
	if (!detail::try_get_field<Adapter>(sd, "id", v)) {
		err = "status spec missing id";
		return false;
	}
	std::string id_str = Adapter::as_string(v);
	out = StatusSpec();
	out.sid = index_of_status(k, id_str);
	if (out.sid < 0) {
		err = "unknown status: " + id_str;
		return false;
	}
	if (detail::try_get_non_nil<Adapter>(sd, "stacks", v)) {
		out.stacks = Adapter::as_double(v);
	} else if (!allow_flat_extras) {
		err = "status " + id_str + " missing stacks";
		return false;
	} else {
		out.stacks = 1.0;
	}
	if (detail::try_get_non_nil<Adapter>(sd, "chance", v)) {
		out.chance = Adapter::as_double(v);
	} else if (!allow_flat_extras) {
		err = "status " + id_str + " missing chance";
		return false;
	} else {
		out.chance = 1.0;
	}
	if (detail::try_get_field<Adapter>(sd, "extra", v) && Adapter::is_dict(v)) {
		if (!apply_status_extra<Adapter>(k, v, out, err)) {
			return false;
		}
	}
	if (allow_flat_extras) {
		if (!apply_status_extra<Adapter>(k, sd, out, err)) {
			return false;
		}
	}
	return true;
}

template <typename Adapter>
inline Setup unpack_setup(const Constants &k, const typename Adapter::Val &setup) {
	using Val = typename Adapter::Val;
	Setup out;
	if (!Adapter::is_dict(setup)) {
		return out;
	}
	Val v;
	if (detail::try_get_field<Adapter>(setup, "no_heal", v)) {
		out.no_heal = Adapter::as_bool(v);
	}
	if (detail::try_get_non_nil<Adapter>(setup, "start_health_share", v)) {
		out.start_health_share = Adapter::as_double(v);
	}
	if (detail::try_get_non_nil<Adapter>(setup, "start_qi_share", v)) {
		out.start_qi_share = Adapter::as_double(v);
	}
	if (detail::try_get_non_nil<Adapter>(setup, "tags", v)) {
		detail::Reader<Adapter> r;
		std::vector<std::string> raw;
		if (r.read_strings(v, raw)) {
			out.tags.reserve(raw.size());
			for (const std::string &ts : raw) {
				int32_t tid = k.intern_tag(ts);
				if (tid != TAG_NONE && std::find(out.tags.begin(), out.tags.end(), tid) == out.tags.end()) {
					out.tags.push_back(tid);
				}
			}
		}
	}
	return out;
}

template <typename Adapter>
inline void unpack_context(const Constants &k, const typename Adapter::Val &d, Context &out,
		std::unordered_map<int32_t, std::string> *extra_tag_names = nullptr) {
	using Val = typename Adapter::Val;
	out = Context();
	if (!Adapter::is_dict(d)) {
		return;
	}
	if (detail::has_non_nil<Adapter>(d, "dtype")) {
		int dt = index_of_name(k.dt_names, Adapter::as_string(Adapter::get(d, "dtype")));
		if (dt >= 0) {
			out.dtype = dt;
		}
	}
	if (detail::has_non_nil<Adapter>(d, "element")) {
		int el = index_of_name(k.el_names, Adapter::as_string(Adapter::get(d, "element")));
		if (el >= 0) {
			out.element = el;
			out.has_element = true;
		}
	}
	if (detail::has_non_nil<Adapter>(d, "extra_elements")) {
		Val eev = Adapter::get(d, "extra_elements");
		if (Adapter::is_array(eev)) {
			Adapter::for_each_elem(eev, [&](const Val &elem) -> bool {
				std::string es = Adapter::as_string(elem);
				if (!es.empty()) {
					int eel = index_of_name(k.el_names, es);
					if (eel >= 0 && eel < 32) {
						out.extra_elements_mask |= (1u << eel);
					}
				}
				return true;
			});
		}
	}
	if (detail::has_non_nil<Adapter>(d, "kind")) {
		int ck = CK_NONE;
		if (parse_ctx_kind(Adapter::as_string(Adapter::get(d, "kind")), ck)) {
			out.kind = ck;
		}
	}
	if (detail::has_non_nil<Adapter>(d, "status")) {
		out.status_hash = fnv1a_64(Adapter::as_string(Adapter::get(d, "status")));
	}
	if (detail::has_non_nil<Adapter>(d, "art_id")) {
		out.art_id_hash = fnv1a_64(Adapter::as_string(Adapter::get(d, "art_id")));
	}
	if (detail::has_non_nil<Adapter>(d, "source")) {
		out.source_hash = fnv1a_64(Adapter::as_string(Adapter::get(d, "source")));
	}
	if (detail::has_non_nil<Adapter>(d, "group")) {
		out.group_hash = fnv1a_64(Adapter::as_string(Adapter::get(d, "group")));
	}
	if (detail::has_non_nil<Adapter>(d, "is_crit")) {
		out.is_crit = Adapter::as_bool(Adapter::get(d, "is_crit"));
	} else if (detail::has_non_nil<Adapter>(d, "crit")) {
		out.is_crit = Adapter::as_bool(Adapter::get(d, "crit"));
	}
	if (detail::has_non_nil<Adapter>(d, "stopped")) {
		out.stopped = Adapter::as_bool(Adapter::get(d, "stopped"));
	}
	if (detail::has_non_nil<Adapter>(d, "emitted")) {
		out.emitted = Adapter::as_bool(Adapter::get(d, "emitted"));
	}
	if (detail::has_non_nil<Adapter>(d, "pass_shields")) {
		out.pass_shields = Adapter::as_bool(Adapter::get(d, "pass_shields"));
	}
	if (detail::has_non_nil<Adapter>(d, "strip")) {
		out.strip = Adapter::as_bool(Adapter::get(d, "strip"));
	}
	if (detail::has_non_nil<Adapter>(d, "tags")) {
		Val tv = Adapter::get(d, "tags");
		if (Adapter::is_array(tv)) {
			Adapter::for_each_elem(tv, [&](const Val &elem) -> bool {
				std::string ts = Adapter::as_string(elem);
				int32_t tid = k.intern_tag(ts);
				if (extra_tag_names != nullptr && tid < 0 && tid != TAG_NONE) {
					(*extra_tag_names)[tid] = ts;
				}
				out.add_tag(tid);
				return true;
			});
		}
	}
	auto read_num = [&](const char *key, double &dst) {
		if (detail::has_non_nil<Adapter>(d, key)) {
			dst = Adapter::as_double(Adapter::get(d, key));
		}
	};
	read_num("amount", out.amount);
	read_num("share", out.share);
	read_num("overflow", out.overflow);
	read_num("cost", out.cost);
	read_num("hp_paid_share", out.hp_paid_share);
	read_num("stacks", out.stacks);
	read_num("qi", out.qi);
	read_num("rekindled", out.rekindled);
	read_num("stance_ward", out.stance_ward);
	read_num("talisman_ward", out.talisman_ward);
	read_num("in_turn", out.in_turn);
	read_num("movement", out.movement);
	read_num("step", out.step);
	read_num("grade", out.grade);
	read_num("failed", out.failed);
	read_num("reflected", out.reflected);
	if (detail::has_non_nil<Adapter>(d, "slot")) {
		out.slot = static_cast<int>(Adapter::as_int(Adapter::get(d, "slot")));
	}
}

template <typename Adapter>
inline bool unpack_filter_key(const Constants &k, const std::string &fk, const typename Adapter::Val &val,
		FilterDef &dst, std::string &err) {
	detail::Reader<Adapter> r;
	if (fk == "tags") {
		std::vector<std::string> raw;
		if (detail::adapter_is_string<Adapter>(val)) {
			raw.push_back(Adapter::as_string(val));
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
		if (detail::adapter_is_string<Adapter>(val)) {
			raw.push_back(Adapter::as_string(val));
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
		if (detail::adapter_is_string<Adapter>(val)) {
			raw.push_back(Adapter::as_string(val));
		} else if (!r.read_strings(val, raw)) {
			err = "filter not_art_id must be a string or string array";
			return false;
		}
		dst.has_not_art_id = true;
		dst.has_any = true;
		dst.not_art_ids.clear();
		for (const std::string &as : raw) {
			dst.not_art_ids.push_back(fnv1a_64(as));
		}
		return true;
	}
	if (fk == "is_crit") {
		dst.has_is_crit = true;
		dst.has_any = true;
		dst.is_crit = Adapter::as_bool(val);
		return true;
	}
	if (fk == "dtype") {
		std::string ds = Adapter::as_string(val);
		int dt = index_of_name(k.dt_names, ds);
		if (dt < 0) {
			err = "filter unknown dtype: " + ds;
			return false;
		}
		dst.has_dtype = true;
		dst.has_any = true;
		dst.dtype = dt;
		return true;
	}
	if (fk == "element") {
		std::string es = Adapter::as_string(val);
		int el = index_of_name(k.el_names, es);
		if (el < 0) {
			err = "filter unknown element: " + es;
			return false;
		}
		dst.has_element = true;
		dst.has_any = true;
		dst.element = el;
		return true;
	}
	if (fk == "kind") {
		std::string ks = Adapter::as_string(val);
		int ck = CK_NONE;
		if (!parse_ctx_kind(ks, ck)) {
			err = "filter unknown kind: " + ks;
			return false;
		}
		dst.has_kind = true;
		dst.has_any = true;
		dst.kind = ck;
		return true;
	}
	if (fk == "status") {
		dst.has_status = true;
		dst.has_any = true;
		dst.status_hash = fnv1a_64(Adapter::as_string(val));
		return true;
	}
	if (fk == "art_id") {
		dst.has_art_id = true;
		dst.has_any = true;
		dst.art_id_hash = fnv1a_64(Adapter::as_string(val));
		return true;
	}
	if (fk == "source") {
		dst.has_source = true;
		dst.has_any = true;
		dst.source_hash = fnv1a_64(Adapter::as_string(val));
		return true;
	}
	if (fk == "group") {
		dst.has_group = true;
		dst.has_any = true;
		dst.group_hash = fnv1a_64(Adapter::as_string(val));
		return true;
	}
	err = "unknown filter key: " + fk;
	return false;
}

template <typename Adapter>
inline bool unpack_filter(const Constants &k, const typename Adapter::Val &fd, FilterDef &dst, std::string &err) {
	using Val = typename Adapter::Val;
	bool ok = true;
	Adapter::for_each_key(fd, [&](const std::string &fk, const Val &val) -> bool {
		if (!unpack_filter_key<Adapter>(k, fk, val, dst, err)) {
			ok = false;
			return false;
		}
		return true;
	});
	return ok;
}

template <typename Adapter>
inline bool unpack_read(const Constants &k, const std::unordered_map<std::string, int> &counter_index,
		const typename Adapter::Val &rd, ReadDef &out, std::string &err) {
	using Val = typename Adapter::Val;
	detail::Reader<Adapter> r;
	Val side_v, key_v, w_v;
	if (!detail::try_get_field<Adapter>(rd, "side", side_v) || !detail::try_get_field<Adapter>(rd, "key", key_v)) {
		err = "read missing side or key";
		return false;
	}
	out = ReadDef();
	out.side = static_cast<int>(Adapter::as_int(side_v));
	std::string key = Adapter::as_string(key_v);
	std::string param = r.str_or(rd, "param");
	int64_t window_ms = detail::try_get_non_nil<Adapter>(rd, "window_ms", w_v) ? Adapter::as_int(w_v) : 0;
	std::string what = r.str_or(rd, "what");

	if (out.side == 2) {
		if (key == "time") {
			out.key = RK_TIME;
			return true;
		}
		if (key == "tag") {
			out.key = RK_TAG;
			out.tag_id = k.intern_tag(param);
			return true;
		}
		if (key == "cycle") {
			if (window_ms < 1) {
				err = "cycle readable requires window_ms >= 1";
				return false;
			}
			out.key = RK_CYCLE;
			out.window_ms = window_ms;
			return true;
		}
		if (key == "event") {
			EventFieldId fid = EF_NONE;
			if (!parse_event_field(param, fid)) {
				err = "unknown event readable: event." + param;
				return false;
			}
			out.key = RK_EVENT;
			out.event_field = fid;
			return true;
		}
		err = "unknown no-side readable: " + key;
		return false;
	}

	if (out.side != 0 && out.side != 1) {
		err = "read invalid side: " + std::to_string(out.side);
		return false;
	}

	if (parse_simple_side_read(key, out.key)) {
		return true;
	}
	if (key == "buff" || key == "stack") {
		int el = index_of_name(k.el_names, param);
		if (el < 0) {
			err = "read " + key + " unknown element: " + param;
			return false;
		}
		out.key = RK_BUFF;
		out.el = el;
	} else if (key == "overcap_res") {
		out.key = RK_OVERCAP_RES;
		if (param.empty() || param == "all") {
			out.dt = -1;
		} else {
			int dt = index_of_name(k.dt_names, param);
			if (dt < 0) {
				int el = index_of_name(k.el_names, param);
				if (el >= 0 && el < MAXEL) {
					dt = k.elem_dt[el];
				}
			}
			if (dt < 0) {
				err = "read overcap_res unknown dtype/element: " + param;
				return false;
			}
			out.dt = dt;
		}
	} else if (key == "debuff") {
		int el = index_of_name(k.el_names, param);
		if (el < 0) {
			err = "read debuff unknown element: " + param;
			return false;
		}
		out.key = RK_DEBUFF;
		out.el = el;
	} else if (key == "status") {
		int sid = index_of_status(k, param);
		if (sid < 0) {
			err = "read status unknown status: " + param;
			return false;
		}
		out.key = RK_STATUS;
		out.sid = sid;
	} else if (key == "counter") {
		out.key = RK_COUNTER;
		out.str_hash = fnv1a_64(param);
		out.own_counter_idx = -1;
		if (out.side == 0) {
			auto it = counter_index.find(param);
			if (it != counter_index.end()) {
				out.own_counter_idx = it->second;
			}
		}
	} else if (key == "state") {
		out.key = RK_STATE;
		out.str_hash = fnv1a_64(param);
	} else if (key == "fired_within") {
		out.key = RK_FIRED_WITHIN;
		out.window_ms = window_ms;
		if (what == "all") {
			out.what = FW_ALL;
		} else if (what == "tag") {
			out.what = FW_TAG;
			out.tag_id = k.intern_tag(param);
		} else if (what == "group") {
			out.what = FW_GROUP;
			out.str_hash = fnv1a_64(param);
		} else if (what == "art") {
			out.what = FW_ART;
			out.str_hash = fnv1a_64(param);
		} else {
			err = "fired_within unknown what: " + what;
			return false;
		}
	} else if (key == "since") {
		out.key = RK_SINCE;
		out.str_hash = fnv1a_64(param);
	} else if (key == "step") {
		out.key = RK_STEP;
		out.str_hash = fnv1a_64(param);
	} else if (key == "lost_last") {
		out.key = RK_LOST_LAST;
		out.lost_last_hp = (param == "hp");
		out.window_ms = window_ms;
	} else if (key == "counter_hours") {
		out.key = RK_COUNTER_HOURS;
		out.str_hash = fnv1a_64(param);
		out.own_counter_idx = -1;
		if (out.side == 0) {
			auto it = counter_index.find(param);
			if (it != counter_index.end()) {
				out.own_counter_idx = it->second;
			}
		}
	} else if (key == "counter_this_hour") {
		out.key = RK_COUNTER_THIS_HOUR;
		out.str_hash = fnv1a_64(param);
		out.own_counter_idx = -1;
		if (out.side == 0) {
			auto it = counter_index.find(param);
			if (it != counter_index.end()) {
				out.own_counter_idx = it->second;
			}
		}
	} else if (key == "tech_layer") {
		out.key = RK_TECH_LAYER;
		out.str_hash = fnv1a_64(param);
	} else if (key == "layer") {
		int lidx = parse_layer_idx(param);
		if (lidx < 0) {
			err = "read layer unknown layer: " + param;
			return false;
		}
		out.key = RK_LAYER;
		out.layer_idx = lidx;
	} else if (key == "has_tag") {
		if (param.empty()) {
			err = "read has_tag missing tag";
			return false;
		}
		out.key = RK_HAS_TAG;
		out.tag_id = k.intern_tag(param);
	} else if (key == "life") {
		if (param.empty()) {
			err = "read life missing key";
			return false;
		}
		out.key = RK_LIFE;
		out.life_key = life_key_hash(param);
	} else {
		err = "unknown or unported readable: " + key;
		return false;
	}
	return true;
}

template <typename Adapter>
inline bool unpack_cond(const Constants &k, const std::unordered_map<std::string, int> &counter_index,
		const typename Adapter::Val &cd, CondDef &out, std::string &err) {
	using Val = typename Adapter::Val;
	detail::Reader<Adapter> r;
	out = CondDef();
	out.is_any = r.flag(cd, "is_any");
	if (out.is_any) {
		Val subs;
		if (!detail::try_get_field<Adapter>(cd, "any", subs) || !Adapter::is_array(subs)) {
			err = "any condition missing any array";
			return false;
		}
		bool ok = true;
		Adapter::for_each_elem(subs, [&](const Val &elem) -> bool {
			if (!Adapter::is_dict(elem)) {
				err = "any sub-condition must be a Dictionary";
				ok = false;
				return false;
			}
			CondDef sub;
			if (!unpack_cond<Adapter>(k, counter_index, elem, sub, err)) {
				ok = false;
				return false;
			}
			out.any.push_back(std::move(sub));
			return true;
		});
		return ok;
	}
	Val read_v;
	if (!detail::try_get_field<Adapter>(cd, "read", read_v) || !Adapter::is_dict(read_v)) {
		err = "condition missing read Dictionary";
		return false;
	}
	if (!unpack_read<Adapter>(k, counter_index, read_v, out.read, err)) {
		return false;
	}
	std::string op_s = r.str_or(cd, "op", ">=");
	if (!parse_cond_op(op_s, out.op)) {
		err = "unknown condition op: " + op_s;
		return false;
	}
	out.value = r.num_or(cd, "value", 0.0);
	return true;
}

template <typename Adapter>
inline bool unpack_scale(const Constants &k, const std::unordered_map<std::string, int> &counter_index,
		const typename Adapter::Val &sd, ScaleDef &out, std::string &err) {
	using Val = typename Adapter::Val;
	detail::Reader<Adapter> r;
	out = ScaleDef();
	Val read_v;
	if (!detail::try_get_field<Adapter>(sd, "read", read_v) || !Adapter::is_dict(read_v)) {
		err = "scale missing read Dictionary";
		return false;
	}
	if (!unpack_read<Adapter>(k, counter_index, read_v, out.read, err)) {
		return false;
	}
	out.per = r.num_or(sd, "per", 1.0);
	if (out.per == 0.0) {
		err = "scale per cannot be 0";
		return false;
	}
	Val v;
	if (detail::try_get_non_nil<Adapter>(sd, "do_floor", v)) {
		out.do_floor = Adapter::as_bool(v);
	} else {
		out.do_floor = r.flag_or(sd, "floor", true);
	}
	if (detail::try_get_non_nil<Adapter>(sd, "has_cap", v)) {
		out.has_cap = Adapter::as_bool(v);
	} else {
		out.has_cap = detail::has_non_nil<Adapter>(sd, "cap");
	}
	out.cap = out.has_cap ? r.num_or(sd, "cap", 0.0) : 0.0;
	return true;
}

template <typename Adapter>
inline bool unpack_action(const Constants &k, const std::unordered_map<std::string, int> &counter_index,
		const std::unordered_map<std::string, int> &state_index,
		const std::unordered_map<std::string, int> &meter_index, const typename Adapter::Val &ad, ActionDef &out,
		std::string &err) {
	using Val = typename Adapter::Val;
	detail::Reader<Adapter> r;
	out = ActionDef();
	Val verb_v;
	if (!detail::try_get_field<Adapter>(ad, "verb", verb_v)) {
		err = "action missing verb";
		return false;
	}
	std::string verb_s = Adapter::as_string(verb_v);
	if (!parse_verb_id(verb_s, out.verb)) {
		err = "unknown or unported verb: " + verb_s;
		return false;
	}
	Val then_v;
	if (out.verb != V_CONSUME && out.verb != V_METER && detail::try_get_field<Adapter>(ad, "then", then_v)
			&& Adapter::is_array(then_v) && !detail::array_is_empty<Adapter>(then_v)) {
		err = "action " + verb_s + " has unexpected non-empty 'then'";
		return false;
	}
	Val oth_v;
	if (out.verb != V_METER && detail::try_get_field<Adapter>(ad, "otherwise", oth_v)
			&& Adapter::is_array(oth_v) && !detail::array_is_empty<Adapter>(oth_v)) {
		err = "action " + verb_s + " has unexpected non-empty 'otherwise'";
		return false;
	}
	Val arg;
	bool has_arg_dict = detail::try_get_field<Adapter>(ad, "arg", arg) && Adapter::is_dict(arg);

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
				} else if (is_filter_key(ks)) {
					if (!unpack_filter_key<Adapter>(k, ks, v, out.mod_filt, err)) {
						ok = false;
						return false;
					}
					if (is_temp_mod_filter_key(ks)) {
						if (!unpack_filter_key<Adapter>(k, ks, v, out.temp_mod_filt, err)) {
							ok = false;
							return false;
						}
					}
					if (is_next_cost_filter_key(ks)) {
						if (!unpack_filter_key<Adapter>(k, ks, v, out.next_cost_filt, err)) {
							ok = false;
							return false;
						}
					}
				} else {
					ModKeyId mk = MK_L1;
					if (!parse_mod_key(ks, mk)) {
						err = "unknown or unported mod key: " + ks;
						ok = false;
						return false;
					}
					double mv = Adapter::as_double(v);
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
				int dt = index_of_name(k.dt_names, dt_s);
				if (dt < 0) {
					err = "free_hit unknown dtype: " + dt_s;
					return false;
				}
				out.dtype = dt;
			}
			out.pass_shields = has_arg_dict ? r.flag(arg, "pass_shields") : false;
			out.outside_budget = has_arg_dict ? r.flag(arg, "outside_budget") : false;
			return true;
		}
		case V_STACKS: {
			if (!has_arg_dict || !Adapter::has(arg, "el")) {
				err = "stacks action missing el";
				return false;
			}
			std::string el_s = Adapter::as_string(Adapter::get(arg, "el"));
			int el = index_of_name(k.el_names, el_s);
			if (el < 0) {
				err = "stacks action unknown element: " + el_s;
				return false;
			}
			out.el = el;
			out.n = r.num_or(arg, "n", 0.0);
			if (detail::has_non_nil<Adapter>(arg, "for")) {
				out.has_dur = true;
				out.dur = Adapter::as_double(Adapter::get(arg, "for"));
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
			if (detail::has_non_nil<Adapter>(arg, "kind")) {
				std::string ks = Adapter::as_string(Adapter::get(arg, "kind"));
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
			if (detail::has_non_nil<Adapter>(arg, "mark")) {
				out.mark_tag = k.intern_tag(Adapter::as_string(Adapter::get(arg, "mark")));
			}
			out.is_companion = r.flag(arg, "is_companion");
			return true;
		}
		case V_STATUS: {
			if (!has_arg_dict || !unpack_status_spec<Adapter>(k, arg, out.status_spec, err, true)) {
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
			if (has_arg_dict && detail::has_non_nil<Adapter>(arg, "status")) {
				std::string ss = Adapter::as_string(Adapter::get(arg, "status"));
				if (!ss.empty()) {
					int sid = index_of_status(k, ss);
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
			if (has_arg_dict && detail::has_non_nil<Adapter>(arg, "el")) {
				std::string els = Adapter::as_string(Adapter::get(arg, "el"));
				if (!els.empty()) {
					int el = index_of_name(k.el_names, els);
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
			// Note: burn_qi defaults "of" to "amount" (effect_runner.gd:609)!
			std::string of_s = has_arg_dict ? r.str_or(arg, "of", "amount") : std::string("amount");
			out.of_amount = (of_s == "amount");
			out.share = has_arg_dict ? r.num_or(arg, "share", 0.0) : 0.0;
			out.to_self = has_arg_dict ? r.num_or(arg, "to_self", 0.0) : 0.0;
			return true;
		}
		case V_SHIELD: {
			if (has_arg_dict && detail::has_non_nil<Adapter>(arg, "refill")) {
				out.has_refill = true;
				out.refill = Adapter::as_double(Adapter::get(arg, "refill"));
			}
			out.body = has_arg_dict ? r.num_or(arg, "body", 0.0) : 0.0;
			return true;
		}
		case V_SELF_HIT: {
			out.c = has_arg_dict ? r.num_or(arg, "c", 0.0) : 0.0;
			std::string dt_s = has_arg_dict ? r.str_or(arg, "dtype", "phys") : std::string("phys");
			int dt = index_of_name(k.dt_names, dt_s);
			if (dt < 0) {
				err = "self_hit unknown dtype: " + dt_s;
				return false;
			}
			out.dtype = dt;
			return true;
		}
		case V_EMIT: {
			if (!has_arg_dict || !Adapter::has(arg, "event")) {
				err = "emit action missing event";
				return false;
			}
			std::string ev_s = Adapter::as_string(Adapter::get(arg, "event"));
			EventId ev_id = EV_ALWAYS;
			if (!parse_event_id(ev_s, ev_id) || ev_id == EV_ALWAYS) {
				err = "emit action unknown or unported event: " + ev_s;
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
			} else if (side_s == "foe") {
				out.side_foe = true;
			} else {
				err = "counter action unknown side: " + side_s;
				return false;
			}
			std::string tag_s = r.str_or(arg, "tag");
			if (tag_s == "growing") {
				out.by_growing = true;
				out.own_counter_idx = -1;
			} else {
				if (!tag_s.empty()) {
					err = "counter action unknown tag: " + tag_s;
					return false;
				}
				if (!Adapter::has(arg, "id")) {
					err = "counter action missing id";
					return false;
				}
				std::string cid = Adapter::as_string(Adapter::get(arg, "id"));
				if (cid.empty()) {
					err = "counter action missing id";
					return false;
				}
				out.cid_hash = fnv1a_64(cid);
				if (!out.side_foe) {
					auto it = counter_index.find(cid);
					if (it == counter_index.end()) {
						err = "counter action targets undefined own counter: " + cid;
						return false;
					}
					out.own_counter_idx = it->second;
				} else {
					out.own_counter_idx = -1;
				}
			}
			out.add_val = r.num_or(arg, "add", 1.0);
			if (detail::has_non_nil<Adapter>(arg, "set")) {
				out.has_set = true;
				out.set_val = Adapter::as_double(Adapter::get(arg, "set"));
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
			if (has_arg_dict && detail::has_non_nil<Adapter>(arg, "set")) {
				std::string set_s = Adapter::as_string(Adapter::get(arg, "set"));
				if (!set_s.empty()) {
					auto it = state_index.find(set_s);
					if (it == state_index.end()) {
						err = "state action targets undefined state: " + set_s;
						return false;
					}
					out.state_idx = it->second;
				}
			}
			out.state_toggle = has_arg_dict ? r.flag(arg, "toggle") : false;
			return true;
		}
		case V_SUMMON: {
			if (has_arg_dict && detail::has_non_nil<Adapter>(arg, "c")) {
				out.has_c = true;
				out.c = Adapter::as_double(Adapter::get(arg, "c"));
			}
			if (has_arg_dict && detail::has_non_nil<Adapter>(arg, "cd")) {
				out.has_cd = true;
				out.cd = Adapter::as_double(Adapter::get(arg, "cd"));
			}
			if (has_arg_dict && detail::has_non_nil<Adapter>(arg, "for")) {
				out.has_dur = true;
				out.dur = Adapter::as_double(Adapter::get(arg, "for"));
			}
			std::string dt_s = has_arg_dict ? r.str_or(arg, "dtype", "phys") : std::string("phys");
			int dt = index_of_name(k.dt_names, dt_s);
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
				if (has_arg_dict && Adapter::has(arg, "filter") && Adapter::is_dict(Adapter::get(arg, "filter"))) {
					Val fd = Adapter::get(arg, "filter");
					if (detail::has_non_nil<Adapter>(fd, "element")) {
						std::string el_s = Adapter::as_string(Adapter::get(fd, "element"));
						int el = index_of_name(k.el_names, el_s);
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
			if (!has_arg_dict || !Adapter::has(arg, "el")) {
				err = "consume action missing el";
				return false;
			}
			std::string el_s = Adapter::as_string(Adapter::get(arg, "el"));
			int el = index_of_name(k.el_names, el_s);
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
			if (Adapter::has(ad, "then") && Adapter::is_array(Adapter::get(ad, "then"))) {
				Val subs = Adapter::get(ad, "then");
				bool ok = true;
				Adapter::for_each_elem(subs, [&](const Val &elem) -> bool {
					if (!Adapter::is_dict(elem)) {
						err = "consume 'then' entry must be a Dictionary";
						ok = false;
						return false;
					}
					ActionDef sub;
					if (!unpack_action<Adapter>(k, counter_index, state_index, meter_index, elem, sub, err)) {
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
			if (has_arg_dict && detail::has_non_nil<Adapter>(arg, "el")) {
				std::string els = Adapter::as_string(Adapter::get(arg, "el"));
				if (!els.empty()) {
					int el = index_of_name(k.el_names, els);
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
			if (has_arg_dict && detail::has_non_nil<Adapter>(arg, "el")) {
				std::string els = Adapter::as_string(Adapter::get(arg, "el"));
				if (!els.empty()) {
					int el = index_of_name(k.el_names, els);
					if (el < 0) {
						err = "refresh action unknown element: " + els;
						return false;
					}
					out.el = el;
				}
			}
			out.hold = has_arg_dict ? r.flag(arg, "hold") : false;
			if (has_arg_dict && detail::has_non_nil<Adapter>(arg, "at_least")) {
				out.has_at_least = true;
				out.at_least = Adapter::as_double(Adapter::get(arg, "at_least"));
			}
			return true;
		}
		case V_PROTECT: {
			if (!has_arg_dict || !Adapter::has(arg, "el")) {
				err = "protect action missing el";
				return false;
			}
			std::string el_s = Adapter::as_string(Adapter::get(arg, "el"));
			int el = index_of_name(k.el_names, el_s);
			if (el < 0) {
				err = "protect action unknown element: " + el_s;
				return false;
			}
			out.el = el;
			if (detail::has_non_nil<Adapter>(arg, "for_first")) {
				out.has_for_first = true;
				out.for_first = Adapter::as_double(Adapter::get(arg, "for_first"));
			}
			out.swap_buff = r.flag(arg, "swap_buff");
			return true;
		}
		case V_STORE_DAMAGE: {
			out.share = has_arg_dict ? r.num_or(arg, "share", 0.0) : 0.0;
			if (has_arg_dict && detail::has_non_nil<Adapter>(arg, "every")) {
				out.has_every = true;
				out.every = Adapter::as_double(Adapter::get(arg, "every"));
			}
			return true;
		}
		case V_RETURN_DAMAGE: {
			out.share = has_arg_dict ? r.num_or(arg, "share", 0.0) : 0.0;
			std::string dt_s = has_arg_dict ? r.str_or(arg, "dtype", "phys") : std::string("phys");
			int dt = index_of_name(k.dt_names, dt_s);
			if (dt < 0) {
				err = "return_damage unknown dtype: " + dt_s;
				return false;
			}
			out.dtype = dt;
			return true;
		}
		case V_CULL: {
			if (!Adapter::has(ad, "arg") || !detail::adapter_is_number<Adapter>(Adapter::get(ad, "arg"))) {
				err = "cull action requires numeric threshold arg";
				return false;
			}
			out.share = Adapter::as_double(Adapter::get(ad, "arg"));
			return true;
		}
		case V_REFUSE_DOWN: {
			out.share = has_arg_dict ? r.num_or(arg, "hp_share", 0.0) : 0.0;
			return true;
		}
		case V_LAST_ACT: {
			out.c = has_arg_dict ? r.num_or(arg, "c", 0.0) : 0.0;
			std::string dt_s = has_arg_dict ? r.str_or(arg, "dtype", "phys") : std::string("phys");
			int dt = index_of_name(k.dt_names, dt_s);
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
			if (out.window_spec.every <= 0.0 || ms(out.window_spec.every) <= 0) {
				err = "last_act_window every must be > 0";
				return false;
			}
			if (has_arg_dict && detail::has_non_nil<Adapter>(arg, "spend")) {
				std::string sp_s = Adapter::as_string(Adapter::get(arg, "spend"));
				if (!sp_s.empty()) {
					out.window_spec.spend_hash = fnv1a_64(sp_s);
					auto it = counter_index.find(sp_s);
					out.window_spec.spend_counter_idx = (it != counter_index.end()) ? it->second : -1;
				}
			}
			if (has_arg_dict && Adapter::has(arg, "hits") && Adapter::is_array(Adapter::get(arg, "hits"))) {
				Val hits = Adapter::get(arg, "hits");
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
					int dt = index_of_name(k.dt_names, dt_s);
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
			auto it = meter_index.find(mid);
			out.meter_idx = (it != meter_index.end()) ? it->second : -1;
			if (Adapter::has(ad, "then") && Adapter::is_array(Adapter::get(ad, "then"))) {
				Val subs = Adapter::get(ad, "then");
				bool ok = true;
				Adapter::for_each_elem(subs, [&](const Val &elem) -> bool {
					if (!Adapter::is_dict(elem)) {
						err = "meter 'then' entry must be a Dictionary";
						ok = false;
						return false;
					}
					ActionDef sub;
					if (!unpack_action<Adapter>(k, counter_index, state_index, meter_index, elem, sub, err)) {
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
			if (Adapter::has(ad, "otherwise") && Adapter::is_array(Adapter::get(ad, "otherwise"))) {
				Val subs = Adapter::get(ad, "otherwise");
				bool ok = true;
				Adapter::for_each_elem(subs, [&](const Val &elem) -> bool {
					if (!Adapter::is_dict(elem)) {
						err = "meter 'otherwise' entry must be a Dictionary";
						ok = false;
						return false;
					}
					ActionDef sub;
					if (!unpack_action<Adapter>(k, counter_index, state_index, meter_index, elem, sub, err)) {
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
			if (has_arg_dict && detail::has_non_nil<Adapter>(arg, "consume")) {
				std::string cs = Adapter::as_string(Adapter::get(arg, "consume"));
				if (!cs.empty()) {
					int el = index_of_name(k.el_names, cs);
					if (el < 0) {
						err = "release_ward unknown consume element: " + cs;
						return false;
					}
					out.el = el;
				}
			}
			out.more_per_stack = has_arg_dict ? r.num_or(arg, "more_per_stack", 0.0) : 0.0;
			std::string dt_s = has_arg_dict ? r.str_or(arg, "dtype", "cold") : std::string("cold");
			int dt = index_of_name(k.dt_names, dt_s);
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
			if (!has_arg_dict) {
				err = "ground_tag action requires Dictionary arg";
				return false;
			}
			std::string tg = r.str_or(arg, "tag");
			if (tg.empty()) {
				err = "ground_tag action missing tag";
				return false;
			}
			out.ground_tag_id = k.intern_tag(tg);
			if (detail::has_non_nil<Adapter>(arg, "for")) {
				out.has_dur = true;
				out.dur = Adapter::as_double(Adapter::get(arg, "for"));
			}
			out.cost_qi_share = r.num_or(arg, "cost_qi_share", 0.0);
			return true;
		}
		case V_SWAP_LOADOUT: {
			return true;
		}
		case V_REMOVE_ART: {
			out.min_cd = has_arg_dict ? r.num_or(arg, "min_cd", 6.0) : 6.0;
			out.slot = has_arg_dict ? static_cast<int>(r.num_or(arg, "slot", -1.0)) : -1;
			out.refund_qi_share = has_arg_dict ? r.num_or(arg, "refund_qi_share", 0.30) : 0.30;
			return true;
		}
		case V_COPY_FOE_ART: {
			out.dmg_mult = has_arg_dict ? r.num_or(arg, "dmg_mult", 0.7) : 0.7;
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
inline bool unpack_override_field(const Constants &k, const std::string &ks, const typename Adapter::Val &val,
		OverrideOp &op, std::string &err) {
	using Val = typename Adapter::Val;
	detail::Reader<Adapter> r;
	op = OverrideOp();
	if (ks == "c_art" || ks == "c") {
		op.kind = OV_C;
		op.num = Adapter::as_double(val);
		return true;
	}
	if (ks == "statuses") {
		if (!Adapter::is_array(val)) {
			err = "override statuses must be an Array";
			return false;
		}
		op.kind = OV_STATUSES;
		bool ok = true;
		Adapter::for_each_elem(val, [&](const Val &elem) -> bool {
			if (!Adapter::is_dict(elem)) {
				err = "override statuses entry must be a Dictionary";
				ok = false;
				return false;
			}
			StatusSpec sp;
			if (!unpack_status_spec<Adapter>(k, elem, sp, err, true)) {
				ok = false;
				return false;
			}
			op.statuses.push_back(sp);
			return true;
		});
		return ok;
	}
	if (ks == "buff" || ks == "debuff") {
		op.kind = (ks == "buff") ? OV_BUFF : OV_DEBUFF;
		if (Adapter::is_array(val)) {
			std::vector<Val> elems;
			Adapter::for_each_elem(val, [&](const Val &e) -> bool {
				elems.push_back(e);
				return true;
			});
			op.num = !elems.empty() ? Adapter::as_double(elems[0]) : 0.0;
			op.num2 = (elems.size() < 2 || Adapter::is_nil(elems[1])) ? -1.0 : Adapter::as_double(elems[1]);
			return true;
		}
		if (Adapter::is_dict(val)) {
			op.num = r.num_or(val, "n", 0.0);
			op.num2 = r.num_or(val, "dur", -1.0);
			return true;
		}
		err = "override " + ks + " must be an Array or Dictionary";
		return false;
	}
	if (ks == "split") {
		if (!Adapter::is_array(val)) {
			err = "override split must be an Array";
			return false;
		}
		op.kind = OV_SPLIT;
		Adapter::for_each_elem(val, [&](const Val &e) -> bool {
			op.split.push_back(Adapter::as_double(e));
			return true;
		});
		return true;
	}
	if (ks == "convert") {
		op.kind = OV_CONVERT;
		if (Adapter::is_nil(val)) {
			op.num = 0.0;
			op.int_val = -1;
			return true;
		}
		if (!Adapter::is_dict(val)) {
			err = "override convert must be a Dictionary";
			return false;
		}
		double share = Adapter::has(val, "share") ? r.num_or(val, "share", 0.0) : r.num_or(val, "convert_share", 0.0);
		op.num = share;
		if (share != 0.0) {
			bool has_to = Adapter::has(val, "to");
			bool has_cto = Adapter::has(val, "convert_to");
			Val to_v = has_to ? Adapter::get(val, "to") : (has_cto ? Adapter::get(val, "convert_to") : Val());
			if ((!has_to && !has_cto) || Adapter::is_nil(to_v)) {
				err = "override convert missing to";
				return false;
			}
			std::string to_s = Adapter::as_string(to_v);
			if (to_s == "least_resisted") {
				op.int_val = DT_LEAST_RESISTED;
			} else {
				int dt = index_of_name(k.dt_names, to_s);
				if (dt < 0) {
					err = "override convert unknown dtype: " + to_s;
					return false;
				}
				op.int_val = dt;
			}
		} else {
			op.int_val = -1;
		}
		return true;
	}
	if (ks == "bypass") {
		op.kind = OV_BYPASS;
		op.num = Adapter::as_double(val);
		return true;
	}
	if (ks == "c_heal" || ks == "heal") {
		op.kind = OV_HEAL;
		op.num = Adapter::as_double(val);
		return true;
	}
	if (ks == "qi_restore") {
		op.kind = OV_QI_RESTORE;
		op.num = Adapter::as_double(val);
		return true;
	}
	if (ks == "cleanse") {
		op.kind = OV_CLEANSE;
		op.int_val = static_cast<int>(Adapter::as_int(val));
		return true;
	}
	if (ks == "soul_part") {
		op.kind = OV_SOUL_PART;
		op.num = Adapter::as_double(val);
		return true;
	}
	if (ks == "dtype" || ks == "kind") {
		std::string ds = Adapter::as_string(val);
		int dt = index_of_name(k.dt_names, ds);
		if (dt < 0) {
			err = "override unknown dtype: " + ds;
			return false;
		}
		op.kind = OV_DTYPE;
		op.int_val = dt;
		return true;
	}
	if (ks == "tags") {
		std::vector<std::string> raw;
		if (!r.read_strings(val, raw)) {
			err = "override tags must be a string array";
			return false;
		}
		op.kind = OV_TAGS;
		op.tags.reserve(raw.size());
		for (const std::string &ts : raw) {
			int32_t tid = k.intern_tag(ts);
			if (tid != TAG_NONE) {
				op.tags.push_back(tid);
			}
		}
		return true;
	}
	err = "unknown art override key: " + ks;
	return false;
}

template <typename Adapter>
inline bool unpack_override(const Constants &k, const typename Adapter::Val &ovd, ArtOverrideDef &ov,
		std::string &err) {
	using Val = typename Adapter::Val;
	detail::Reader<Adapter> r;
	ov = ArtOverrideDef();
	bool has_values_dict = Adapter::has(ovd, "values") && Adapter::is_dict(Adapter::get(ovd, "values"));
	bool has_fields_dict = Adapter::has(ovd, "fields") && Adapter::is_dict(Adapter::get(ovd, "fields"));
	if (has_values_dict || has_fields_dict) {
		Val vals = has_values_dict ? Adapter::get(ovd, "values") : Adapter::get(ovd, "fields");
		if (detail::has_non_nil<Adapter>(ovd, "keys")) {
			std::vector<std::string> keys_order;
			if (!r.read_strings(Adapter::get(ovd, "keys"), keys_order)) {
				err = "override keys must be a string array";
				return false;
			}
			ov.ops.reserve(keys_order.size());
			for (const std::string &ks : keys_order) {
				if (!Adapter::has(vals, ks.c_str())) {
					err = "override missing value for key: " + ks;
					return false;
				}
				OverrideOp op;
				if (!unpack_override_field<Adapter>(k, ks, Adapter::get(vals, ks.c_str()), op, err)) {
					return false;
				}
				ov.ops.push_back(std::move(op));
			}
		} else {
			bool ok = true;
			Adapter::for_each_key(vals, [&](const std::string &ks, const Val &v) -> bool {
				OverrideOp op;
				if (!unpack_override_field<Adapter>(k, ks, v, op, err)) {
					ok = false;
					return false;
				}
				ov.ops.push_back(std::move(op));
				return true;
			});
			if (!ok) {
				return false;
			}
		}
	} else {
		if (detail::has_non_nil<Adapter>(ovd, "keys")) {
			std::vector<std::string> keys_order;
			if (!r.read_strings(Adapter::get(ovd, "keys"), keys_order)) {
				err = "override keys must be a string array";
				return false;
			}
			if (!keys_order.empty()) {
				err = "override has non-empty keys without values/fields Dictionary";
				return false;
			}
		}
		bool ok = true;
		Adapter::for_each_key(ovd, [&](const std::string &ks, const Val &v) -> bool {
			if (ks == "keys" || ks == "values" || ks == "fields" || ks == "has_c_mult" || ks == "c_mult"
					|| ks == "add_statuses") {
				return true;
			}
			OverrideOp op;
			if (!unpack_override_field<Adapter>(k, ks, v, op, err)) {
				ok = false;
				return false;
			}
			ov.ops.push_back(std::move(op));
			return true;
		});
		if (!ok) {
			return false;
		}
	}
	if (detail::has_non_nil<Adapter>(ovd, "has_c_mult")) {
		ov.has_c_mult = Adapter::as_bool(Adapter::get(ovd, "has_c_mult"));
		if (ov.has_c_mult) {
			ov.c_mult = r.num_or(ovd, "c_mult", 1.0);
		}
	} else if (detail::has_non_nil<Adapter>(ovd, "c_mult")) {
		ov.has_c_mult = true;
		ov.c_mult = Adapter::as_double(Adapter::get(ovd, "c_mult"));
	}
	if (detail::has_non_nil<Adapter>(ovd, "add_statuses")) {
		Val asts = Adapter::get(ovd, "add_statuses");
		if (!Adapter::is_array(asts)) {
			err = "override add_statuses must be an Array";
			return false;
		}
		bool ok = true;
		Adapter::for_each_elem(asts, [&](const Val &elem) -> bool {
			if (!Adapter::is_dict(elem)) {
				err = "override add_statuses entry must be a Dictionary";
				ok = false;
				return false;
			}
			StatusSpec sp;
			if (!unpack_status_spec<Adapter>(k, elem, sp, err, true)) {
				ok = false;
				return false;
			}
			ov.add_statuses.push_back(sp);
			return true;
		});
		if (!ok) {
			return false;
		}
	}
	return true;
}

template <typename Adapter>
inline bool unpack_art_base(const Constants &k, const typename Adapter::Val &ad, ArtDef &a, std::string &err) {
	using Val = typename Adapter::Val;
	detail::Reader<Adapter> r;
	a = ArtDef();
	Val id_v, el_v, dt_v, pool_v;
	if (!detail::try_get_field<Adapter>(ad, "id", id_v) || !detail::try_get_field<Adapter>(ad, "element", el_v)
			|| !detail::try_get_field<Adapter>(ad, "dtype", dt_v) || !detail::try_get_field<Adapter>(ad, "pool", pool_v)) {
		err = "art missing required field (id, element, dtype, or pool)";
		return false;
	}
	a.id = Adapter::as_string(id_v);
	a.id_hash = fnv1a_64(a.id);
	a.group = r.str_or(ad, "group");
	a.group_hash = fnv1a_64(a.group);
	a.movement_counter = r.str_or(ad, "movement_counter");
	a.movement_counter_hash = a.movement_counter.empty() ? 0ULL : fnv1a_64(a.movement_counter);
	a.c = r.num(ad, "c");
	a.cost = r.num(ad, "cost");
	a.cd = r.num(ad, "cd");
	a.element = index_of_name(k.el_names, Adapter::as_string(el_v));
	a.dtype = index_of_name(k.dt_names, Adapter::as_string(dt_v));
	if (a.element < 0 || a.dtype < 0) {
		err = "art " + a.id + " has an unknown element or type";
		return false;
	}
	Val extra_els_v;
	if (detail::try_get_non_nil<Adapter>(ad, "extra_elements", extra_els_v)) {
		std::vector<std::string> raw_extra_els;
		if (!r.read_strings(extra_els_v, raw_extra_els)) {
			err = "art " + a.id + " extra_elements must be a string array";
			return false;
		}
		for (const std::string &es : raw_extra_els) {
			if (es.empty()) {
				continue;
			}
			int eel = index_of_name(k.el_names, es);
			if (eel < 0 || eel >= 32) {
				err = "art " + a.id + " has unknown extra_element: " + es;
				return false;
			}
			a.extra_elements_mask |= (1u << eel);
		}
	}
	a.m_mult = r.num(ad, "m_mult");
	Val split_v;
	if (detail::try_get_field<Adapter>(ad, "split", split_v)) {
		if (!Adapter::is_array(split_v)) {
			err = "expected array for key: split";
			return false;
		}
		Adapter::for_each_elem(split_v, [&](const Val &elem) -> bool {
			a.split.push_back(Adapter::as_double(elem));
			return true;
		});
	}
	a.charges = static_cast<int>(r.num(ad, "charges"));
	a.heal = r.num(ad, "heal");
	a.qi_restore = r.num(ad, "qi_restore");
	a.hp_cost = r.num(ad, "hp_cost");
	a.bypass = r.num(ad, "bypass");
	a.convert_share = r.num(ad, "convert_share");
	if (a.convert_share != 0.0) {
		Val cto_v;
		if (!detail::try_get_field<Adapter>(ad, "convert_to", cto_v)) {
			err = "art " + a.id + " missing convert_to";
			return false;
		}
		std::string cto = Adapter::as_string(cto_v);
		if (cto == "least_resisted") {
			a.convert_to = DT_LEAST_RESISTED;
		} else {
			a.convert_to = index_of_name(k.dt_names, cto);
			if (a.convert_to < 0) {
				err = "art " + a.id + " converts to an unknown type: " + cto;
				return false;
			}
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
	std::string pool = Adapter::as_string(pool_v);
	a.pool = pool == "qi" ? POOL_QI : (pool == "tam_ma" ? POOL_TAM_MA : (pool == "than_thuc" ? POOL_THAN_THUC : -1));
	if (a.pool < 0) {
		err = "unknown pool: " + pool;
		return false;
	}
	a.node_speed_pct = r.num(ad, "node_speed_pct");
	a.node_cost_pct = r.num(ad, "node_cost_pct");
	a.is_talisman = r.flag(ad, "is_talisman");
	a.talisman_tier = static_cast<int>(r.num_or(ad, "talisman_tier", -1.0));
	if (a.talisman_tier < -1 || (k.max_realm() >= 0 && a.talisman_tier > k.max_realm())) {
		err = "art " + a.id + ": talisman_tier out of range";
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
	if (!r.ok()) {
		err = r.err;
		return false;
	}
	Val tags_v;
	if (detail::try_get_non_nil<Adapter>(ad, "tags", tags_v)) {
		std::vector<std::string> raw_tags;
		if (!r.read_strings(tags_v, raw_tags)) {
			err = "art " + a.id + " tags must be a string array";
			return false;
		}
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
	Val sts;
	if (detail::try_get_field<Adapter>(ad, "statuses", sts) && Adapter::is_array(sts)) {
		bool ok = true;
		Adapter::for_each_elem(sts, [&](const Val &elem) -> bool {
			StatusSpec sp;
			std::string serr;
			if (!unpack_status_spec<Adapter>(k, elem, sp, serr, false)) {
				err = "art " + a.id + ": " + serr;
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
	if (a.is_common_rolled && a.element > 0 && static_cast<size_t>(a.element) < k.el_names.size()) {
		int32_t el_tid = k.intern_tag(k.el_names[static_cast<size_t>(a.element)]);
		if (el_tid != TAG_NONE && std::find(a.tags.begin(), a.tags.end(), el_tid) == a.tags.end()) {
			a.tags.push_back(el_tid);
		}
	}
	rebuild_art_ctx(a, k);
	return true;
}

template <typename Adapter>
inline bool unpack_prep_choices_map(const typename Adapter::Val &pc_v,
		std::unordered_map<std::string, PrepChoiceSpec> &dst, std::string &err) {
	using Val = typename Adapter::Val;
	detail::Reader<Adapter> r;
	bool ok = true;
	Adapter::for_each_key(pc_v, [&](const std::string &src_id, const Val &spec) -> bool {
		if (!Adapter::is_dict(spec)) {
			return true;
		}
		PrepChoiceSpec ps;
		Val sits_v;
		if ((detail::try_get_field<Adapter>(spec, "allowed_situations", sits_v)
					|| detail::try_get_field<Adapter>(spec, "situations", sits_v))
				&& Adapter::is_array(sits_v)) {
			Adapter::for_each_elem(sits_v, [&](const Val &e) -> bool {
				ps.allowed_situations.insert(Adapter::as_string(e));
				return true;
			});
		}
		ps.life_val_key = r.str_or(spec, "life_val_key", "val");
		ps.sets_life_value = r.str_or(spec, "sets_life_value", "");
		ps.easy_trial_effect = r.str_or(spec, "easy_trial_effect", "");
		ps.easy_trial_max_picks = static_cast<int>(r.num_or(spec, "easy_trial_max_picks", 0.0));
		ps.max_bonus_picks = static_cast<int>(r.num_or(spec, "max_bonus_picks", 0.0));
		ps.clamp_int_range = r.flag_or(spec, "clamp_int_range", false);
		Val min_v, max_v;
		if (detail::try_get_non_nil<Adapter>(spec, "min", min_v)) {
			ps.has_min = true;
			ps.min_val = static_cast<int>(Adapter::as_double(min_v));
		}
		if (detail::try_get_non_nil<Adapter>(spec, "max", max_v)) {
			ps.has_max = true;
			ps.max_val = static_cast<int>(Adapter::as_double(max_v));
		}
		Val olv;
		if (detail::try_get_non_nil<Adapter>(spec, "option_life_vals", olv) && Adapter::is_dict(olv)) {
			Adapter::for_each_key(olv, [&](const std::string &opt_k, const Val &opt_v) -> bool {
				if (!Adapter::is_nil(opt_v)) {
					ps.option_life_vals[opt_k] = Adapter::as_double(opt_v);
				}
				return true;
			});
		}
		Val omv;
		if (detail::try_get_non_nil<Adapter>(spec, "option_mods", omv) && Adapter::is_dict(omv)) {
			Adapter::for_each_key(omv, [&](const std::string &opt_k, const Val &md_v) -> bool {
				if (!Adapter::is_dict(md_v)) {
					return true;
				}
				std::vector<ModKV> kvs;
				Adapter::for_each_key(md_v, [&](const std::string &mks, const Val &mv) -> bool {
					ModKeyId mk = MK_L1;
					if (!parse_mod_key(mks, mk)) {
						err = "prep_choices " + src_id + "." + opt_k + ": unknown mod key " + mks;
						ok = false;
						return false;
					}
					kvs.push_back(ModKV{ mk, Adapter::as_double(mv) });
					return true;
				});
				if (!ok) {
					return false;
				}
				ps.option_mods[opt_k] = std::move(kvs);
				return true;
			});
			if (!ok) {
				return false;
			}
		}
		Val ppm;
		if (detail::try_get_non_nil<Adapter>(spec, "per_pick_mods", ppm) && Adapter::is_dict(ppm)) {
			Adapter::for_each_key(ppm, [&](const std::string &mks, const Val &mv) -> bool {
				ModKeyId mk = MK_L1;
				if (!parse_mod_key(mks, mk)) {
					err = "prep_choices " + src_id + ".per_pick_mods: unknown mod key " + mks;
					ok = false;
					return false;
				}
				ps.per_pick_mods.push_back(ModKV{ mk, Adapter::as_double(mv) });
				return true;
			});
			if (!ok) {
				return false;
			}
		}
		dst[src_id] = std::move(ps);
		return true;
	});
	return ok;
}

template <typename Adapter>
inline bool unpack_constants(const typename Adapter::Val &d, Constants &k, std::string &err) {
	using Val = typename Adapter::Val;
	k = Constants();
	detail::Reader<Adapter> r;

#define FC_PACK_NUM(x) k.x = r.num(d, #x)
	FC_PACK_NUM(fatigue_start);
	FC_PACK_NUM(fatigue_units);
	FC_PACK_NUM(fatigue_pow);
	FC_PACK_NUM(time_limit);
	k.fatigue_by_realm = r.flag(d, "fatigue_by_realm");
	FC_PACK_NUM(health_mult);
	FC_PACK_NUM(regen_base);
	FC_PACK_NUM(regen_k);
	FC_PACK_NUM(cost_scale);
	FC_PACK_NUM(drain_scale);
	FC_PACK_NUM(cooldown_min);
	FC_PACK_NUM(basic_cooldown);
	FC_PACK_NUM(pulse);
	FC_PACK_NUM(bypass_cap);
	FC_PACK_NUM(pierce_cap);
	FC_PACK_NUM(health_units);
	FC_PACK_NUM(qi_units);
	FC_PACK_NUM(cost_red_cap);
	FC_PACK_NUM(reserve_cap);
	FC_PACK_NUM(pay_keep_health);
	FC_PACK_NUM(min_hit);
	FC_PACK_NUM(crit_cap);
	FC_PACK_NUM(evade_cap);
	FC_PACK_NUM(recharge_delay);
	FC_PACK_NUM(shield_recharge);
	FC_PACK_NUM(min_batch);
	FC_PACK_NUM(curse_duration_max);
	FC_PACK_NUM(slowed_time_pct);
	FC_PACK_NUM(status_chance_min);
	FC_PACK_NUM(status_chance_max);
	FC_PACK_NUM(cleanse_min_stacks);
	FC_PACK_NUM(soul_beta);
	FC_PACK_NUM(rho_min);
	FC_PACK_NUM(soul_cap);
	FC_PACK_NUM(curse_heal_taken_max);
	FC_PACK_NUM(curse_cost_raise_max);
	FC_PACK_NUM(curse_drain_raise_max);
	FC_PACK_NUM(broken_threshold);
	FC_PACK_NUM(escape_realm_step);
	FC_PACK_NUM(escape_lock_penalty);
	FC_PACK_NUM(escape_min);
	FC_PACK_NUM(escape_max);
	FC_PACK_NUM(sundered_res_pts);
	FC_PACK_NUM(exposed_res_all);
	FC_PACK_NUM(leaking_bill_up);
	FC_PACK_NUM(heavy_cost_up);
	FC_PACK_NUM(stagnation_dampen);
	FC_PACK_NUM(withering_heal_taken);
	FC_PACK_NUM(slackened_soul_res);
	FC_PACK_NUM(trig_budget);
	FC_PACK_NUM(trig_floor_u);
#undef FC_PACK_NUM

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
		k.delay_window_ms = ms(r.num_or(d, "delay_window", 3.0));
	} else {
		k.delay_window_ms = 3000;
	}
	k.fight_hour_ms = r.has(d, "fight_hour_ms") ? static_cast<int64_t>(r.num_or(d, "fight_hour_ms", 15000.0))
			: (r.has(d, "fight_hour") ? ms(r.num_or(d, "fight_hour", 15.0)) : 15000);
	k.lost_last_keep_ms = r.has(d, "lost_last_keep_ms") ? static_cast<int64_t>(r.num_or(d, "lost_last_keep_ms", 10000.0))
			: (r.has(d, "lost_last_keep") ? ms(r.num_or(d, "lost_last_keep", 10.0)) : 10000);
	k.composed_after_ms = r.has(d, "composed_after_ms") ? static_cast<int64_t>(r.num_or(d, "composed_after_ms", 3000.0))
			: (r.has(d, "composed_after") ? ms(r.num_or(d, "composed_after", 3.0)) : 3000);
	k.pressing_after_ms = r.has(d, "pressing_after_ms") ? static_cast<int64_t>(r.num_or(d, "pressing_after_ms", 3000.0))
			: (r.has(d, "pressing_after") ? ms(r.num_or(d, "pressing_after", 3.0)) : 3000);
	k.act_window_ms = r.has(d, "act_window_ms") ? static_cast<int64_t>(r.num_or(d, "act_window_ms", 3000.0))
			: (r.has(d, "act_window") ? ms(r.num_or(d, "act_window", 3.0)) : 3000);
	k.delay_falloff = r.num_or(d, "delay_falloff", 0.5);
	k.summon_c = r.num_or(d, "summon_c", 0.5);
	k.summon_for = r.num_or(d, "summon_for", 10.0);
	k.injury_every = r.num_or(d, "injury_every", 3.0);
	k.refuse_down_health = r.num_or(d, "refuse_down_health", 1.0);
	k.stops_cap_chaos = r.num_or(d, "stops_cap_chaos", 0.5);
	k.stops_cap_soul = r.num_or(d, "stops_cap_soul", 0.3);

	if (!r.ok()) {
		err = r.err;
		return false;
	}

	r.read_doubles(d, "u", k.u, -1);
	const int n_realms = static_cast<int>(k.u.size());
	if (r.ok() && n_realms < 1) {
		r.fail("bad length: u (must have >= 1 realm)");
	}
	r.read_doubles(d, "realm_def", k.realm_def, n_realms);
	r.read_doubles(d, "supp", k.supp, n_realms);
	r.read_doubles(d, "block_unit", k.block_unit, n_realms);
	if (Adapter::has(d, "realm_lifespan")) {
		r.read_doubles(d, "realm_lifespan", k.realm_lifespan, -1);
	} else {
		k.realm_lifespan.clear();
	}

	std::vector<double> layer_caps_vec;
	std::vector<double> l1_soft_vec;
	r.read_doubles(d, "layer_caps", layer_caps_vec, MAX_LAYERS);
	r.read_doubles(d, "l1_soft", l1_soft_vec, 2);
	if (!r.ok()) {
		err = r.err;
		return false;
	}
	for (int i = 0; i < MAX_LAYERS; i++) {
		k.layer_caps[i] = layer_caps_vec[static_cast<size_t>(i)];
	}
	k.l1_soft[0] = l1_soft_vec[0];
	k.l1_soft[1] = l1_soft_vec[1];
	if (Adapter::has(d, "body_as_l3_pts")) {
		std::vector<double> bl3;
		if (r.read_doubles(d, "body_as_l3_pts", bl3, -1) && !bl3.empty()) {
			k.body_as_l3_pts = std::move(bl3);
		}
	}
	if (Adapter::has(d, "carried_ground_shares")) {
		std::vector<double> cgs;
		if (r.read_doubles(d, "carried_ground_shares", cgs, 3)) {
			for (int i = 0; i < 3; i++) {
				k.carried_ground_shares[i] = cgs[static_cast<size_t>(i)];
			}
		}
	}
	Val pc_v;
	if ((detail::try_get_non_nil<Adapter>(d, "prep_choices", pc_v)
				|| detail::try_get_non_nil<Adapter>(d, "PREP_CHOICES", pc_v))
			&& Adapter::is_dict(pc_v)) {
		if (!unpack_prep_choices_map<Adapter>(pc_v, k.prep_choices, err)) {
			return false;
		}
	}

	// Vocabularies: dtypes, elements, optional tags & request_tags
	if (!Adapter::has(d, "dtypes") || !Adapter::has(d, "elements")) {
		err = "missing dtypes or elements vocabulary";
		return false;
	}
	if (!r.read_strings(Adapter::get(d, "dtypes"), k.dt_names)
			|| !r.read_strings(Adapter::get(d, "elements"), k.el_names)) {
		err = "dtypes and elements must be string arrays";
		return false;
	}
	if (static_cast<int>(k.dt_names.size()) > MAXDT || static_cast<int>(k.el_names.size()) > MAXEL) {
		err = "vocabulary too large";
		return false;
	}
	k.ndt = static_cast<int>(k.dt_names.size());
	k.nel = static_cast<int>(k.el_names.size());
	k.dt_phys = index_of_name(k.dt_names, "phys");
	k.dt_elem = index_of_name(k.dt_names, "elem");
	k.dt_fire = index_of_name(k.dt_names, "fire");
	k.dt_cold = index_of_name(k.dt_names, "cold");
	k.dt_lightning = index_of_name(k.dt_names, "lightning");
	k.dt_force = index_of_name(k.dt_names, "force");
	k.dt_chaos = index_of_name(k.dt_names, "chaos");
	k.dt_soul = index_of_name(k.dt_names, "soul");
	k.dt_light = index_of_name(k.dt_names, "light");
	k.el_fire = index_of_name(k.el_names, "fire");
	k.el_water = index_of_name(k.el_names, "water");
	k.el_earth = index_of_name(k.el_names, "earth");
	k.el_metal = index_of_name(k.el_names, "metal");
	k.el_wood = index_of_name(k.el_names, "wood");
	k.el_ice = index_of_name(k.el_names, "ice");
	k.el_thunder = index_of_name(k.el_names, "thunder");
	k.el_wind = index_of_name(k.el_names, "wind");
	k.el_light = index_of_name(k.el_names, "light");
	k.el_dark = index_of_name(k.el_names, "dark");
	if (k.dt_phys < 0 || k.dt_elem < 0 || k.dt_chaos < 0 || k.dt_soul < 0) {
		err = "dtypes lacks phys, elem, chaos or soul";
		return false;
	}

	// Dense tag vocabulary (0..N-1) from k["tags"] (and k["request_tags"] if provided)
	if (detail::has_non_nil<Adapter>(d, "tags")) {
		std::vector<std::string> raw_tags;
		if (!r.read_strings(Adapter::get(d, "tags"), raw_tags)) {
			err = "tags must be a string array";
			return false;
		}
		k.tag_names.reserve(raw_tags.size());
		for (const std::string &ts : raw_tags) {
			add_dense_tag(k, ts);
		}
	}
	if (detail::has_non_nil<Adapter>(d, "request_tags")) {
		std::vector<std::string> req_tags;
		if (r.read_strings(Adapter::get(d, "request_tags"), req_tags)) {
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
	k.tag_buff = k.intern_tag("buff");
	k.tag_composed = k.intern_tag("composed");
	k.tag_pressing = k.intern_tag("pressing");
	k.tag_field = k.intern_tag("field");
	k.tag_ward = k.intern_tag("ward");
	k.tag_sword = k.intern_tag("sword");
	k.tag_saber = k.intern_tag("saber");
	k.tag_sabre = k.intern_tag("sabre");
	k.tag_heavy = k.intern_tag("heavy");
	k.tag_slow = k.intern_tag("slow");
	k.tag_song = k.intern_tag("song");
	k.tag_fire = k.intern_tag("fire");
	k.tag_water = k.intern_tag("water");
	k.tag_lightning = k.intern_tag("lightning");
	k.tag_wind = k.intern_tag("wind");
	k.tag_wood = k.intern_tag("wood");
	k.tag_light = k.intern_tag("light");

	// Element buff/debuff/tick/elem_type tables
	if (!Adapter::has(d, "buff") || !Adapter::has(d, "debuff") || !Adapter::has(d, "tick_type")
			|| !Adapter::has(d, "elem_type") || !Adapter::has(d, "status")) {
		err = "missing required table (buff, debuff, tick_type, elem_type, or status)";
		return false;
	}
	Val buff = Adapter::get(d, "buff");
	Val debuff = Adapter::get(d, "debuff");
	Val tick_type = Adapter::get(d, "tick_type");
	Val elem_type = Adapter::get(d, "elem_type");

	bool ok = true;
	Adapter::for_each_key(buff, [&](const std::string &el_name, const Val &tab) -> bool {
		int e = index_of_name(k.el_names, el_name);
		if (e < 0) {
			err = "BUFF names an unknown element: " + el_name;
			ok = false;
			return false;
		}
		Adapter::for_each_key(tab, [&](const std::string &stat_name, const Val &sv) -> bool {
			int key = buff_key_id(stat_name);
			if (key < 0) {
				err = "BUFF has an unknown stat: " + stat_name;
				ok = false;
				return false;
			}
			k.buff_tab[e][key] = Adapter::as_double(sv);
			return true;
		});
		return ok;
	});
	if (!ok) {
		return false;
	}

	Adapter::for_each_key(debuff, [&](const std::string &el_name, const Val &tab) -> bool {
		int e = index_of_name(k.el_names, el_name);
		if (e < 0) {
			err = "DEBUFF names an unknown element: " + el_name;
			ok = false;
			return false;
		}
		double burn = 0.0;
		double poison = 0.0;
		Adapter::for_each_key(tab, [&](const std::string &name, const Val &sv) -> bool {
			double v = Adapter::as_double(sv);
			if (name == "burn") {
				burn = v;
			} else if (name == "poison") {
				poison = v;
			} else {
				int key = debuff_key_id(name);
				if (key < 0) {
					err = "DEBUFF has an unknown stat: " + name;
					ok = false;
					return false;
				}
				k.debuff_tab[e][key] = v;
			}
			return true;
		});
		if (!ok) {
			return false;
		}
		k.tick_c[e] = burn + poison;
		return true;
	});
	if (!ok) {
		return false;
	}

	Adapter::for_each_key(tick_type, [&](const std::string &el_name, const Val &dt_v) -> bool {
		int e = index_of_name(k.el_names, el_name);
		int dt = index_of_name(k.dt_names, Adapter::as_string(dt_v));
		if (e < 0 || dt < 0) {
			err = "TICK_TYPE names an unknown element or type";
			ok = false;
			return false;
		}
		k.tick_dt[e] = dt;
		return true;
	});
	if (!ok) {
		return false;
	}

	Adapter::for_each_key(elem_type, [&](const std::string &el_name, const Val &dt_v) -> bool {
		int e = index_of_name(k.el_names, el_name);
		int dt = index_of_name(k.dt_names, Adapter::as_string(dt_v));
		if (e < 0 || dt < 0) {
			err = "ELEM_TYPE names an unknown element or type";
			ok = false;
			return false;
		}
		k.elem_dt[e] = dt;
		return true;
	});
	if (!ok) {
		return false;
	}

	for (int e = 0; e < k.nel; e++) {
		if (k.tick_c[e] != 0.0 && k.tick_dt[e] < 0) {
			err = "an element ticks but has no TICK_TYPE";
			return false;
		}
	}

	// Status catalogue (+ synthetic internal_injury slot for store_damage)
	Val status = Adapter::get(d, "status");
	int status_count = 0;
	Adapter::for_each_key(status, [&](const std::string &, const Val &) -> bool {
		status_count++;
		return true;
	});
	if (status_count + 1 > MAXST) {
		err = "too many statuses";
		return false;
	}
	Adapter::for_each_key(status, [&](const std::string &sname, const Val &sd) -> bool {
		StatusDef s;
		s.name = sname;
		s.name_hash = fnv1a_64(s.name);
		s.tag_id = k.intern_tag(s.name);
		if (!Adapter::has(sd, "kind")) {
			err = "status " + sname + " missing kind";
			ok = false;
			return false;
		}
		std::string kind = Adapter::as_string(Adapter::get(sd, "kind"));
		s.is_tick = (kind == "tick");
		s.is_curse = (kind == "curse");
		s.is_buff = (kind == "buff");
		if (detail::has_non_nil<Adapter>(sd, "tags")) {
			std::vector<std::string> raw_st_tags;
			if (r.read_strings(Adapter::get(sd, "tags"), raw_st_tags)) {
				for (const std::string &ts : raw_st_tags) {
					int32_t tid = k.intern_tag(ts);
					if (tid != TAG_NONE) {
						s.extra_tags.push_back(tid);
					}
				}
			}
		}
		if (detail::has_non_nil<Adapter>(sd, "tag")) {
			int32_t tid = k.intern_tag(Adapter::as_string(Adapter::get(sd, "tag")));
			if (tid != TAG_NONE) {
				s.extra_tags.push_back(tid);
			}
		}
		if (detail::has_non_nil<Adapter>(sd, "dtype")) {
			s.dtype = index_of_name(k.dt_names, Adapter::as_string(Adapter::get(sd, "dtype")));
			if (s.dtype < 0) {
				err = "status " + sname + " has an unknown dtype";
				ok = false;
				return false;
			}
		}
		s.c_tick = r.num_or(sd, "c_tick", 0.0);
		s.has_dur = detail::has_non_nil<Adapter>(sd, "dur");
		s.dur = s.has_dur ? Adapter::as_double(Adapter::get(sd, "dur")) : 0.0;
		s.has_cap = detail::has_non_nil<Adapter>(sd, "cap");
		s.cap = s.has_cap ? Adapter::as_double(Adapter::get(sd, "cap")) : 0.0;
		s.on_qi = r.flag(sd, "on_qi");
		s.qi_pct = r.num_or(sd, "qi_pct", 0.0);
		s.has_standing = detail::has_non_nil<Adapter>(sd, "standing");
		s.standing = s.has_standing ? Adapter::as_double(Adapter::get(sd, "standing")) : 0.0;
		s.stacking_none = Adapter::has(sd, "stacking") && Adapter::as_string(Adapter::get(sd, "stacking")) == "none";
		s.has_lockout = detail::has_non_nil<Adapter>(sd, "lockout");
		s.lockout = s.has_lockout ? Adapter::as_double(Adapter::get(sd, "lockout")) : 0.0;
		s.stack_timers = r.flag(sd, "stack_timers");
		s.clock_stop = r.flag(sd, "clock_stop");
		s.falloff = r.flag(sd, "falloff");
		s.timer_resisted = r.flag(sd, "timer_resisted");
		s.holds_caster = r.flag(sd, "holds_caster");
		s.off_guard = r.flag(sd, "off_guard");
		s.no_flee = r.flag(sd, "no_flee");
		s.ignore_block = r.flag(sd, "ignore_block");
		s.ends_on_own_hit = r.flag(sd, "ends_on_own_hit");
		s.res_pts = r.num_or(sd, "res_pts", 0.0);
		s.res_all = r.num_or(sd, "res_all", 0.0);
		s.slow_per_stack = r.num_or(sd, "slow", s.name == "drunk" ? r.num_or(d, "drunk_slow", 0.08) : 0.0);
		s.art_speed_down = r.num_or(sd, "art_speed_down", 0.0);
		s.acc_down = r.num_or(sd, "acc_down", s.name == "drunk" ? r.num_or(d, "drunk_acc_down", 0.1) : 0.0);
		s.foe_acc_down = r.num_or(sd, "foe_acc_down", 0.0);
		s.evade_down = r.num_or(sd, "evade_down", 0.0);
		s.crit_down = r.num_or(sd, "crit_down", 0.0);
		s.ward_shield_stop_down = r.num_or(sd, "ward_shield_stop_down", 0.0);
		s.qi_spend_cap_pulse = r.num_or(sd, "qi_spend_cap_pulse", 0.0);
		s.hesitate_every = static_cast<int>(r.num_or(sd, "hesitate_every", 0.0));
		s.hesitate_delay = r.num_or(sd, "hesitate_delay", 0.0);
		s.self_echo_share = r.num_or(sd, "self_echo_share", 0.0);
		s.water_taken_at = r.num_or(sd, "water_taken_at", s.name == "drunk" ? r.num_or(d, "drunk_water_taken_at", 3.0) : 0.0);
		s.water_taken = r.num_or(sd, "water_taken", s.name == "drunk" ? r.num_or(d, "drunk_water_taken", 0.1) : 0.0);
		s.wake_cut = r.num_or(sd, "wake_cut", s.name == "sleep" ? r.num_or(d, "sleep_wake_cut", 0.2) : 0.0);
		k.status.push_back(std::move(s));
		return true;
	});
	if (!ok) {
		return false;
	}

	int ii_idx = index_of_status(k, "internal_injury");
	if (ii_idx < 0) {
		StatusDef ii;
		ii.name = "internal_injury";
		ii.name_hash = fnv1a_64(ii.name);
		ii.tag_id = k.intern_tag(ii.name);
		ii.is_tick = false;
		ii.is_curse = false;
		ii_idx = static_cast<int>(k.status.size());
		k.status.push_back(std::move(ii));
	}
	k.sid_internal_injury = ii_idx;

	auto sidx = [&](const char *n) { return index_of_status(k, n); };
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
		err = "the status catalogue lacks a status the engine reads";
		return false;
	}
	if (!r.ok()) {
		err = r.err;
		return false;
	}
	return true;
}

template <typename Adapter>
inline bool unpack_profile(const Constants &k, const typename Adapter::Val &d, Profile &p, std::string &err) {
	using Val = typename Adapter::Val;
	p = Profile();
	if (Adapter::has(d, "refused")) {
		std::string reason = Adapter::as_string(Adapter::get(d, "refused"));
		err = reason.empty() ? std::string("profile refused") : ("profile refused: " + reason);
		return false;
	}

	detail::Reader<Adapter> r;

	p.realm = static_cast<int>(r.num(d, "realm"));
	if (!r.ok()) {
		err = r.err;
		return false;
	}
	const int max_r = k.max_realm();
	if (max_r < 0 || p.realm < 0 || p.realm > max_r) {
		err = "realm out of range";
		return false;
	}

#define FC_PACK_PNUM(x) p.x = r.num(d, #x)
	FC_PACK_PNUM(m);
	FC_PACK_PNUM(n_body);
	FC_PACK_PNUM(n_qi);
	FC_PACK_PNUM(crit);
	FC_PACK_PNUM(crit_mult);
	FC_PACK_PNUM(evade);
	FC_PACK_PNUM(acc);
	FC_PACK_PNUM(body_shield);
	FC_PACK_PNUM(ward_pts);
	FC_PACK_PNUM(ward_layer);
	FC_PACK_PNUM(drain);
	FC_PACK_PNUM(block);
	FC_PACK_PNUM(body_pts);
	FC_PACK_PNUM(body_block);
	FC_PACK_PNUM(bs_mult);
	FC_PACK_PNUM(regen_bonus);
	FC_PACK_PNUM(hregen);
	FC_PACK_PNUM(healing);
	FC_PACK_PNUM(cost_red);
	FC_PACK_PNUM(hp_pay);
	FC_PACK_PNUM(gain_on_hit);
	FC_PACK_PNUM(leech_qi);
	FC_PACK_PNUM(leech_hp);
	FC_PACK_PNUM(reserved);
	FC_PACK_PNUM(stage_mult);
	FC_PACK_PNUM(art_speed_pct);
	FC_PACK_PNUM(basic_speed_pct);
	FC_PACK_PNUM(opening_haste_pct);
	FC_PACK_PNUM(ward_bill_pct);
	FC_PACK_PNUM(cleanse_cost);
	FC_PACK_PNUM(cleanse_share);
	FC_PACK_PNUM(divine_sense);
	FC_PACK_PNUM(soul_res);
	FC_PACK_PNUM(x_soul);
	FC_PACK_PNUM(tam_ma);
	FC_PACK_PNUM(timer_resist);
	FC_PACK_PNUM(basic_coef_add);
#undef FC_PACK_PNUM
	p.cleanse_pulse = static_cast<int>(r.num(d, "cleanse_pulse"));
	p.boss = r.flag(d, "boss");
	p.formation_standing = r.flag(d, "formation_standing");
	p.base_lifespan = r.num_or(d, "base_lifespan", 0.0);
	p.has_batch_ended_listener = r.flag(d, "has_batch_ended_listener");
	p.refusals = static_cast<int>(r.num_or(d, "refusals", 1.0));
	p.max_art_slots = static_cast<int>(r.num_or(d, "max_art_slots", 0.0));
	p.weapon_count = static_cast<int>(r.num_or(d, "weapon_count", 0.0));
	p.sword_count = static_cast<int>(r.num_or(d, "sword_count", 0.0));
	p.incomplete_sets = static_cast<int>(r.num_or(d, "incomplete_sets", 0.0));
	p.qi_max_bonus_pct = r.num_or(d, "qi_max_bonus_pct", 0.0);
	p.untaught_variant_elem = -1;
	{
		Val uv;
		if (detail::try_get_non_nil<Adapter>(d, "untaught_variant_elem", uv)) {
			if (detail::adapter_is_string<Adapter>(uv)) {
				std::string us = Adapter::as_string(uv);
				if (!us.empty()) {
					int uel = index_of_name(k.el_names, us);
					if (uel < 0) {
						err = "untaught_variant_elem unknown element: " + us;
						return false;
					}
					p.untaught_variant_elem = uel;
				}
			} else if (detail::adapter_is_number<Adapter>(uv)) {
				int uel = static_cast<int>(Adapter::as_int(uv));
				if (uel >= 0 && uel < k.nel) {
					p.untaught_variant_elem = uel;
				}
			}
		}
	}
	if (!r.ok()) {
		err = r.err;
		return false;
	}

	// Stances / states (Slice 3 + Slice 5a tags + Sprint 3 E5 coexistence) — unpacked before effects so V_STATE resolves densely.
	// Accepts both Dictionary ({id: state_dict}) and Array ([{id, ...}]) layouts.
	std::unordered_map<std::string, int> state_index;
	auto unpack_one_state = [&](const std::string &sid, const Val &sd) -> bool {
		if (sid.empty()) {
			err = "state has empty id";
			return false;
		}
		bool ok_fields = true;
		Adapter::for_each_key(sd, [&](const std::string &f, const Val &) -> bool {
			if (f != "id" && f != "mods" && f != "suppress" && f != "start" && f != "tags" && f != "name"
					&& f != "text" && f != "override_element" && f != "coexists_with" && f != "stance_group") {
				err = "state " + sid + " unknown field: " + f;
				ok_fields = false;
				return false;
			}
			return true;
		});
		if (!ok_fields) {
			return false;
		}
		StateDef st;
		st.id = sid;
		st.id_hash = fnv1a_64(sid);
		{
			std::string sg = r.str_or(sd, "stance_group");
			if (!sg.empty()) {
				st.stance_group_hash = fnv1a_64(sg);
			}
			Val cw;
			if (detail::try_get_non_nil<Adapter>(sd, "coexists_with", cw)) {
				if (detail::adapter_is_bool<Adapter>(cw)) {
					st.coexists_any = Adapter::as_bool(cw);
				} else if (detail::adapter_is_string<Adapter>(cw)) {
					std::string cws = Adapter::as_string(cw);
					if (cws == "*" || cws == "any") {
						st.coexists_any = true;
					} else if (!cws.empty()) {
						st.coexists_with_hashes.push_back(fnv1a_64(cws));
					}
				} else if (Adapter::is_array(cw)) {
					std::vector<std::string> cw_raw;
					if (!r.read_strings(cw, cw_raw)) {
						err = "state " + sid + " coexists_with must be a string array, string, or bool";
						return false;
					}
					st.coexists_with_hashes.reserve(cw_raw.size());
					for (const std::string &cws : cw_raw) {
						if (cws == "*" || cws == "any") {
							st.coexists_any = true;
						} else if (!cws.empty()) {
							st.coexists_with_hashes.push_back(fnv1a_64(cws));
						}
					}
				}
			}
		}
		if (detail::has_non_nil<Adapter>(sd, "tags")) {
			std::vector<std::string> stags;
			if (!r.read_strings(Adapter::get(sd, "tags"), stags)) {
				err = "state " + sid + " tags must be a string array";
				return false;
			}
			st.tags.reserve(stags.size());
			for (const std::string &tg : stags) {
				int32_t tid = k.intern_tag(tg);
				if (tid != TAG_NONE) {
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
		if (detail::has_non_nil<Adapter>(sd, "mods")) {
			Val sm = Adapter::get(sd, "mods");
			if (!Adapter::is_dict(sm)) {
				err = "state " + sid + " mods must be a Dictionary";
				return false;
			}
			bool ok_mods = true;
			Adapter::for_each_key(sm, [&](const std::string &ks, const Val &mv) -> bool {
				ModKeyId mk = MK_L1;
				if (!parse_mod_key(ks, mk)) {
					err = "state " + sid + " unknown or unported mod key: " + ks;
					ok_mods = false;
					return false;
				}
				double v = Adapter::as_double(mv);
				st.mods.push_back(ModKV{ mk, v });
				int ki = static_cast<int>(mk);
				st.mod_mask[ki >> 6] |= (uint64_t(1) << (ki & 63));
				return true;
			});
			if (!ok_mods) {
				return false;
			}
		}
		if (detail::has_non_nil<Adapter>(sd, "suppress")) {
			std::vector<std::string> sup_raw;
			if (!r.read_strings(Adapter::get(sd, "suppress"), sup_raw)) {
				err = "state " + sid + " suppress must be a string array";
				return false;
			}
			st.suppress_art_hashes.reserve(sup_raw.size());
			for (const std::string &aid : sup_raw) {
				st.suppress_art_hashes.push_back(fnv1a_64(aid));
			}
		}
		std::string ov_el = r.str_or(sd, "override_element");
		if (!ov_el.empty()) {
			int el_i = index_of_name(k.el_names, ov_el);
			if (el_i < 0) {
				err = "state " + sid + " unknown override_element: " + ov_el;
				return false;
			}
			st.override_element = el_i;
		}
		int idx = static_cast<int>(p.states.size());
		state_index[sid] = idx;
		p.states.push_back(std::move(st));
		if (r.flag(sd, "start")) {
			if (p.state_start_idx < 0) {
				p.state_start_idx = idx;
			}
			p.state_start_indices.push_back(idx);
		}
		return true;
	};

	if (detail::has_non_nil<Adapter>(d, "states")) {
		Val st_v = Adapter::get(d, "states");
		if (Adapter::is_dict(st_v)) {
			bool ok = true;
			Adapter::for_each_key(st_v, [&](const std::string &sid, const Val &sd) -> bool {
				if (!Adapter::is_dict(sd)) {
					err = "state " + sid + " must be a Dictionary";
					ok = false;
					return false;
				}
				if (!unpack_one_state(sid, sd)) {
					ok = false;
					return false;
				}
				return true;
			});
			if (!ok) {
				return false;
			}
		} else if (Adapter::is_array(st_v)) {
			bool ok = true;
			Adapter::for_each_elem(st_v, [&](const Val &elem) -> bool {
				if (!Adapter::is_dict(elem)) {
					err = "state entry must be a Dictionary";
					ok = false;
					return false;
				}
				std::string sid = r.str_or(elem, "id");
				if (!unpack_one_state(sid, elem)) {
					ok = false;
					return false;
				}
				return true;
			});
			if (!ok) {
				return false;
			}
		} else {
			err = "states must be a Dictionary or Array";
			return false;
		}
	}
	if (detail::has_non_nil<Adapter>(d, "state_start")) {
		std::string ss = Adapter::as_string(Adapter::get(d, "state_start"));
		if (!ss.empty()) {
			auto it = state_index.find(ss);
			if (it == state_index.end()) {
				err = "state_start names undefined state: " + ss;
				return false;
			}
			p.state_start_idx = it->second;
		}
	}

	// Self-counter definitions (Slice 2) — unpacked before arts & effects so own.counter.* resolves densely.
	std::unordered_map<std::string, int> counter_index;
	if (Adapter::has(d, "counter_def") && Adapter::is_dict(Adapter::get(d, "counter_def"))) {
		Val cdefs = Adapter::get(d, "counter_def");
		bool ok = true;
		Adapter::for_each_key(cdefs, [&](const std::string &cid, const Val &cd) -> bool {
			if (cid.empty()) {
				err = "counter_def has empty counter id";
				ok = false;
				return false;
			}
			if (!Adapter::is_dict(cd)) {
				err = "counter_def " + cid + " must be a Dictionary";
				ok = false;
				return false;
			}
			bool ok_fields = true;
			Adapter::for_each_key(cd, [&](const std::string &f, const Val &) -> bool {
				if (f != "id" && f != "cap" && f != "has_cap" && f != "decay_per_pulse" && f != "decay_share"
						&& f != "each_for" && f != "name" && f != "text" && f != "upkeep" && f != "growing") {
					err = "counter " + cid + " unknown field: " + f;
					ok_fields = false;
					return false;
				}
				return true;
			});
			if (!ok_fields) {
				ok = false;
				return false;
			}
			CounterDef c;
			c.id = cid;
			c.id_hash = fnv1a_64(cid);
			if (detail::has_non_nil<Adapter>(cd, "has_cap")) {
				c.has_cap = Adapter::as_bool(Adapter::get(cd, "has_cap"));
			} else {
				c.has_cap = detail::has_non_nil<Adapter>(cd, "cap");
			}
			c.cap = c.has_cap ? r.num_or(cd, "cap", 0.0) : 0.0;
			c.cap_int = c.has_cap ? static_cast<int>(c.cap) : 0;
			c.decay_per_pulse = r.num_or(cd, "decay_per_pulse", 0.0);
			c.decay_share = r.num_or(cd, "decay_share", 0.0);
			c.each_for = r.num_or(cd, "each_for", 0.0);
			c.growing = r.flag(cd, "growing");
			if (Adapter::has(cd, "upkeep") && Adapter::is_dict(Adapter::get(cd, "upkeep"))) {
				Val upd = Adapter::get(cd, "upkeep");
				if (!detail::dict_is_empty<Adapter>(upd)) {
					std::string pool_s = r.str_or(upd, "pool", "qi");
					if (pool_s != "qi" && pool_s != "hp") {
						err = "counter " + cid + " unknown upkeep pool: " + pool_s;
						ok = false;
						return false;
					}
					c.has_upkeep = true;
					c.upkeep_is_qi = (pool_s == "qi");
					c.upkeep_per_stack = r.num_or(upd, "per_stack", 0.0);
				}
			}
			counter_index[cid] = static_cast<int>(p.counter_defs.size());
			p.counter_defs.push_back(std::move(c));
			return true;
		});
		if (!ok) {
			return false;
		}
	}

	// Typed resistance by damage type
	if (!Adapter::has(d, "resist")) {
		err = "missing key: resist";
		return false;
	}
	{
		Val resist = Adapter::get(d, "resist");
		bool ok = true;
		Adapter::for_each_key(resist, [&](const std::string &rname, const Val &rv) -> bool {
			int dt = index_of_name(k.dt_names, rname);
			if (dt < 0) {
				err = "resist names an unknown type: " + rname;
				ok = false;
				return false;
			}
			p.resist[dt] = Adapter::as_double(rv);
			return true;
		});
		if (!ok) {
			return false;
		}
	}

	// Layers (0 or 5 values)
	if (!Adapter::has(d, "layers")) {
		err = "missing key: layers";
		return false;
	}
	std::vector<double> layers_vec;
	if (!r.read_doubles(d, "layers", layers_vec, -1)) {
		err = r.err;
		return false;
	}
	if (layers_vec.size() == MAX_LAYERS) {
		p.has_layers = true;
		for (int i = 0; i < MAX_LAYERS; i++) {
			p.layers[i] = layers_vec[static_cast<size_t>(i)];
		}
	} else if (!layers_vec.empty()) {
		err = "layers must list 5 values";
		return false;
	}

	// Stack power and duration %, flat [kind * nel + element]
	std::vector<double> spw;
	if (!r.read_doubles(d, "stack_power", spw, 2 * k.nel)) {
		err = "stack_power has the wrong length";
		return false;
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
			err = "stack_dur_pct has the wrong length";
			return false;
		}
		for (int ki = 0; ki < 2; ki++) {
			for (int e = 0; e < k.nel; e++) {
				p.stack_dur_pct[ki][e] = sdp[static_cast<size_t>(ki * k.nel + e)];
			}
		}
	}

	// Stack aliases
	if (Adapter::has(d, "stack_alias")) {
		Val alias = Adapter::get(d, "stack_alias");
		bool ok = true;
		Adapter::for_each_key(alias, [&](const std::string &el_name, const Val &lst) -> bool {
			int e = index_of_name(k.el_names, el_name);
			if (e < 0) {
				err = "stack_alias names an unknown element: " + el_name;
				ok = false;
				return false;
			}
			Adapter::for_each_elem(lst, [&](const Val &elem) -> bool {
				std::string e2_name = Adapter::as_string(elem);
				int e2 = index_of_name(k.el_names, e2_name);
				if (e2 < 0) {
					err = "stack_alias names an unknown element: " + e2_name;
					ok = false;
					return false;
				}
				p.alias[e].push_back(e2);
				p.has_alias = true;
				return true;
			});
			return ok;
		});
		if (!ok) {
			return false;
		}
	}

	// Shields
	if (!Adapter::has(d, "shields")) {
		err = "missing key: shields";
		return false;
	}
	{
		Val shields = Adapter::get(d, "shields");
		bool ok = true;
		Adapter::for_each_elem(shields, [&](const Val &sd) -> bool {
			ShieldDef s;
			s.size = r.num(sd, "size");
			s.standing = r.flag(sd, "standing");
			s.pieces = static_cast<int>(r.num(sd, "pieces"));
			s.floor_share = r.num(sd, "floor_share");
			if (!Adapter::has(sd, "stops")) {
				err = "shield missing stops";
				ok = false;
				return false;
			}
			Val stops = Adapter::get(sd, "stops");
			Adapter::for_each_key(stops, [&](const std::string &nm, const Val &sv) -> bool {
				if (nm == "ticks") {
					s.has_ticks = true;
					s.ticks = Adapter::as_double(sv);
					return true;
				}
				int dt = index_of_name(k.dt_names, nm);
				if (dt < 0) {
					err = "shield stops names an unknown type: " + nm;
					ok = false;
					return false;
				}
				s.has_stop[dt] = true;
				s.stops[dt] = Adapter::as_double(sv);
				return true;
			});
			if (!ok) {
				return false;
			}
			p.shields.push_back(s);
			return true;
		});
		if (!ok) {
			return false;
		}
	}

	// Extra wards
	if (!Adapter::has(d, "wards")) {
		err = "missing key: wards";
		return false;
	}
	{
		Val wards = Adapter::get(d, "wards");
		bool ok = true;
		Adapter::for_each_elem(wards, [&](const Val &wd) -> bool {
			WardDef w;
			w.model = static_cast<int>(r.num(wd, "model"));
			if (w.model < WM_DRAIN || w.model > WM_CAST) {
				err = "ward has unknown model: " + std::to_string(w.model);
				ok = false;
				return false;
			}
			w.block = r.num(wd, "block");
			w.shield = r.num(wd, "shield");
			w.cost = r.num(wd, "cost");
			w.drain = r.num(wd, "drain");
			w.cooldown = r.num(wd, "cooldown");
			w.up = r.num(wd, "up");
			w.evade = r.num(wd, "evade");
			if (!Adapter::has(wd, "payload")) {
				err = "ward missing payload";
				ok = false;
				return false;
			}
			Val pay = Adapter::get(wd, "payload");
			Adapter::for_each_key(pay, [&](const std::string &nm, const Val &pv) -> bool {
				if (nm == "all") {
					w.payload_all = Adapter::as_double(pv);
					return true;
				}
				int dt = index_of_name(k.dt_names, nm);
				if (dt < 0) {
					err = "ward payload names an unknown type: " + nm;
					ok = false;
					return false;
				}
				w.payload[dt] = Adapter::as_double(pv);
				return true;
			});
			if (!ok) {
				return false;
			}
			p.wards.push_back(w);
			return true;
		});
		if (!ok) {
			return false;
		}
	}

	// Slice 5a world-depth: prepared pill, meters, tech_layers, and M1 Phu Bao
	if (Adapter::has(d, "pill") && Adapter::is_dict(Adapter::get(d, "pill"))
			&& !detail::dict_is_empty<Adapter>(Adapter::get(d, "pill"))) {
		Val pd = Adapter::get(d, "pill");
		int pcount = static_cast<int>(r.num_or(pd, "count", 1.0));
		if (pcount <= 0) {
			p.has_pill = false;
			p.pill_count = 0;
		} else {
			std::string pel = r.str_or(pd, "element");
			int smoke_el = -1;
			if (pel == "water") {
				smoke_el = k.el_ice;
			} else if (pel.empty()) {
				smoke_el = k.el_wood;
			} else {
				smoke_el = index_of_name(k.el_names, pel);
			}
			if (smoke_el < 0) {
				err = "pill unknown element: " + pel;
				return false;
			}
			p.has_pill = true;
			p.pill_smoke_el = smoke_el;
			p.pill_grade = static_cast<int>(r.num_or(pd, "grade", 1.0));
			p.pill_count = pcount;
			p.pill_fail = r.num_or(pd, "fail", 0.0);
		}
	}

	std::unordered_map<std::string, int> meter_index;
	if (Adapter::has(d, "meters") && Adapter::is_dict(Adapter::get(d, "meters"))) {
		Val mdict = Adapter::get(d, "meters");
		bool ok = true;
		Adapter::for_each_key(mdict, [&](const std::string &mid, const Val &md) -> bool {
			if (!Adapter::is_dict(md)) {
				err = "meter " + mid + " must be a Dictionary";
				ok = false;
				return false;
			}
			MeterDef mdef;
			mdef.id = mid;
			mdef.id_hash = fnv1a_64(mid);
			mdef.start = r.num_or(md, "start", 0.0);
			mdef.p = r.num_or(md, "p", 0.0);
			meter_index[mid] = static_cast<int>(p.meters.size());
			p.meters.push_back(std::move(mdef));
			return true;
		});
		if (!ok) {
			return false;
		}
	}

	if (Adapter::has(d, "tech_layers") && Adapter::is_dict(Adapter::get(d, "tech_layers"))) {
		Val tdict = Adapter::get(d, "tech_layers");
		Adapter::for_each_key(tdict, [&](const std::string &tid, const Val &tv) -> bool {
			TechLayerDef tdef;
			tdef.id_hash = fnv1a_64(tid);
			tdef.layer = static_cast<double>(Adapter::as_int(tv));
			p.tech_layers.push_back(tdef);
			return true;
		});
	}

	if (detail::has_non_nil<Adapter>(d, "tags")) {
		std::vector<std::string> raw_ftags;
		if (!r.read_strings(Adapter::get(d, "tags"), raw_ftags)) {
			err = "profile tags must be a string array";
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

	if (Adapter::has(d, "life") && Adapter::is_dict(Adapter::get(d, "life"))) {
		Val ldict = Adapter::get(d, "life");
		Adapter::for_each_key(ldict, [&](const std::string &lk, const Val &lv) -> bool {
			p.life.emplace_back(life_key_hash(lk), Adapter::as_double(lv));
			return true;
		});
	}

	if (Adapter::has(d, "phu_bao") && Adapter::is_dict(Adapter::get(d, "phu_bao"))
			&& !detail::dict_is_empty<Adapter>(Adapter::get(d, "phu_bao"))) {
		Val pb = Adapter::get(d, "phu_bao");
		PhuBaoDef &pbd = p.phu_bao;
		pbd = PhuBaoDef();
		pbd.present = true;
		pbd.id = r.str_or(pb, "id", "phu_bao");
		pbd.id_hash = fnv1a_64(pbd.id);
		pbd.tier = static_cast<int>(r.num_or(pb, "tier", 2.0));
		if (pbd.tier < 0 || (k.max_realm() >= 0 && pbd.tier > k.max_realm())) {
			err = "phu_bao " + pbd.id + ": tier out of range";
			return false;
		}
		pbd.c_pb = r.num_or(pb, "c_pb", 3.0);
		pbd.m_pb = Adapter::has(pb, "M_pb") ? r.num_or(pb, "M_pb", 45.0) : r.num_or(pb, "m_pb", 45.0);
		std::string pb_dt_s = r.str_or(pb, "dtype", "phys");
		int pb_dtype = index_of_name(k.dt_names, pb_dt_s);
		if (pb_dtype < 0) {
			err = "phu_bao " + pbd.id + ": unknown dtype " + pb_dt_s;
			return false;
		}
		std::string pb_el_s = r.str_or(pb, "element");
		int pb_element = index_of_name(k.el_names, pb_el_s);
		if (pb_element < 0) {
			err = "phu_bao " + pbd.id + ": unknown element " + pb_el_s;
			return false;
		}
		if (Adapter::has(pb, "parts") && Adapter::is_array(Adapter::get(pb, "parts"))
				&& !detail::array_is_empty<Adapter>(Adapter::get(pb, "parts"))) {
			Val pts = Adapter::get(pb, "parts");
			bool ok = true;
			Adapter::for_each_elem(pts, [&](const Val &pt) -> bool {
				if (!Adapter::is_array(pt)) {
					err = "phu_bao " + pbd.id + ": malformed parts entry";
					ok = false;
					return false;
				}
				std::vector<Val> elems;
				Adapter::for_each_elem(pt, [&](const Val &e) -> bool {
					elems.push_back(e);
					return true;
				});
				if (elems.size() < 3) {
					err = "phu_bao " + pbd.id + ": malformed parts entry";
					ok = false;
					return false;
				}
				PhuBaoPart part;
				part.share = Adapter::as_double(elems[0]);
				part.dtype = index_of_name(k.dt_names, Adapter::as_string(elems[1]));
				part.element = index_of_name(k.el_names, Adapter::as_string(elems[2]));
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
		if (detail::has_non_nil<Adapter>(pb, "tags")) {
			std::vector<std::string> raw_tags;
			if (r.read_strings(Adapter::get(pb, "tags"), raw_tags)) {
				pbd.tags.reserve(raw_tags.size());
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
		pbd.armed = r.flag(pb, "armed");
		if (detail::has_non_nil<Adapter>(pb, "unarmed_reason")) {
			pbd.unarmed_reason = Adapter::as_string(Adapter::get(pb, "unarmed_reason"));
		}
		double pb_ready_cd = r.num_or(pb, "ready_cd", 2.5);
		pbd.ready_cd_ms = detail::has_non_nil<Adapter>(pb, "ready_cd_ms")
				? Adapter::as_int(Adapter::get(pb, "ready_cd_ms"))
				: ms(pb_ready_cd);
		pbd.windup_ms = static_cast<int64_t>(r.num_or(pb, "windup_ms", 0.0));
		pbd.qi_share = r.num_or(pb, "qi_share", 0.0);
		pbd.blood_ratio = r.num_or(pb, "blood_ratio", 0.50);
		pbd.uses_per_fight = static_cast<int>(r.num_or(pb, "uses_per_fight", 1.0));
		pbd.neg_dmg_mult = r.num_or(pb, "neg_dmg_mult", 1.0);
		if (Adapter::has(pb, "guards") && Adapter::is_array(Adapter::get(pb, "guards"))) {
			Val gs = Adapter::get(pb, "guards");
			bool ok = true;
			Adapter::for_each_elem(gs, [&](const Val &g) -> bool {
				if (!Adapter::is_dict(g)) {
					err = "phu_bao " + pbd.id + ": guard must be a Dictionary";
					ok = false;
					return false;
				}
				CondDef gc;
				std::string gerr;
				if (!unpack_cond<Adapter>(k, counter_index, g, gc, gerr)) {
					err = "phu_bao " + pbd.id + " guard: " + gerr;
					ok = false;
					return false;
				}
				pbd.guards.push_back(std::move(gc));
				return true;
			});
			if (!ok) {
				return false;
			}
		}
		if (Adapter::has(pb, "gate_conds") && Adapter::is_array(Adapter::get(pb, "gate_conds"))) {
			Val gcs = Adapter::get(pb, "gate_conds");
			bool ok = true;
			Adapter::for_each_elem(gcs, [&](const Val &g) -> bool {
				if (!Adapter::is_dict(g)) {
					err = "phu_bao " + pbd.id + ": gate_cond must be a Dictionary";
					ok = false;
					return false;
				}
				CondDef gc;
				std::string gerr;
				if (!unpack_cond<Adapter>(k, counter_index, g, gc, gerr)) {
					err = "phu_bao " + pbd.id + " gate_cond: " + gerr;
					ok = false;
					return false;
				}
				pbd.gate_conds.push_back(std::move(gc));
				return true;
			});
			if (!ok) {
				return false;
			}
		}
		p.has_phu_bao_conds = !pbd.guards.empty() || !pbd.gate_conds.empty();
	}

	// Arts & optional alt_arts (R30 luan_hoi 2nd loadout)
	if (!Adapter::has(d, "arts")) {
		err = "missing key: arts";
		return false;
	}
	auto unpack_arts_list = [&](const Val &arts_val, std::vector<ArtDef> &dst_arts) -> bool {
		bool ok = true;
		Adapter::for_each_elem(arts_val, [&](const Val &ad) -> bool {
			if (!Adapter::is_dict(ad)) {
				err = "art entry must be a Dictionary";
				ok = false;
				return false;
			}
			ArtDef a;
			std::string aerr;
			if (!unpack_art_base<Adapter>(k, ad, a, aerr)) {
				err = aerr;
				ok = false;
				return false;
			}
			if (!a.movement_counter.empty()) {
				auto mcit = counter_index.find(a.movement_counter);
				a.movement_counter_idx = (mcit != counter_index.end()) ? mcit->second : -1;
			}
			if (Adapter::has(ad, "movements") && Adapter::is_array(Adapter::get(ad, "movements"))) {
				Val mvs = Adapter::get(ad, "movements");
				Adapter::for_each_elem(mvs, [&](const Val &mvd) -> bool {
					if (!Adapter::is_dict(mvd)) {
						err = "art " + a.id + ": movement must be a Dictionary";
						ok = false;
						return false;
					}
					ArtMovementDef mv;
					mv.n = static_cast<int>(r.num_or(mvd, "n", 0.0));
					bool has_do = Adapter::has(mvd, "do");
					bool has_acts = Adapter::has(mvd, "actions");
					Val do_v = has_do ? Adapter::get(mvd, "do") : (has_acts ? Adapter::get(mvd, "actions") : Val());
					if ((has_do || has_acts) && Adapter::is_array(do_v)) {
						Adapter::for_each_elem(do_v, [&](const Val &act_v) -> bool {
							if (!Adapter::is_dict(act_v)) {
								err = "art " + a.id + " movement action must be a Dictionary";
								ok = false;
								return false;
							}
							ActionDef act;
							std::string merr;
							if (!unpack_action<Adapter>(k, counter_index, state_index, meter_index, act_v, act, merr)) {
								err = "art " + a.id + " movement action: " + merr;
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
					std::string meid = r.str_or(mvd, "effect_id");
					mv.pseudo_effect.id = !meid.empty() ? meid : (a.id + "-movement");
					mv.pseudo_effect.id_hash = fnv1a_64(mv.pseudo_effect.id);
					mv.pseudo_effect.on = EV_ART_FIRED;
					a.movements.push_back(std::move(mv));
					return true;
				});
				if (!ok) {
					return false;
				}
				if (!a.movements.empty()) {
					p.has_art_movements = true;
				}
			}
			if (Adapter::has(ad, "guards") && Adapter::is_array(Adapter::get(ad, "guards"))) {
				Val gs = Adapter::get(ad, "guards");
				Adapter::for_each_elem(gs, [&](const Val &g) -> bool {
					if (!Adapter::is_dict(g)) {
						err = "art " + a.id + ": guard must be a Dictionary";
						ok = false;
						return false;
					}
					CondDef gc;
					std::string gerr;
					if (!unpack_cond<Adapter>(k, counter_index, g, gc, gerr)) {
						err = "art " + a.id + " guard: " + gerr;
						ok = false;
						return false;
					}
					a.guards.push_back(std::move(gc));
					return true;
				});
				if (!ok) {
					return false;
				}
				if (!a.guards.empty()) {
					p.has_art_guards = true;
				}
			}
			if (detail::has_non_nil<Adapter>(ad, "steps")) {
				Val steps = Adapter::get(ad, "steps");
				if (!Adapter::is_array(steps)) {
					err = "art " + a.id + ": steps must be an Array";
					ok = false;
					return false;
				}
				Adapter::for_each_elem(steps, [&](const Val &sd) -> bool {
					if (!Adapter::is_dict(sd)) {
						err = "art " + a.id + ": step must be a Dictionary";
						ok = false;
						return false;
					}
					ArtStepDef step;
					bool has_conds = Adapter::has(sd, "conds");
					bool has_unlock = Adapter::has(sd, "unlock");
					Val conds_v = has_conds ? Adapter::get(sd, "conds")
							: (has_unlock ? Adapter::get(sd, "unlock") : Val());
					if ((has_conds || has_unlock) && Adapter::is_array(conds_v)) {
						Adapter::for_each_elem(conds_v, [&](const Val &cv) -> bool {
							if (!Adapter::is_dict(cv)) {
								err = "art " + a.id + " step cond must be a Dictionary";
								ok = false;
								return false;
							}
							CondDef c;
							std::string cerr;
							if (!unpack_cond<Adapter>(k, counter_index, cv, c, cerr)) {
								err = "art " + a.id + " step cond: " + cerr;
								ok = false;
								return false;
							}
							step.conds.push_back(std::move(c));
							return true;
						});
						if (!ok) {
							return false;
						}
					}
					step.hp_cost = r.num_or(sd, "hp_cost", 0.0);
					if (Adapter::has(sd, "pay") && Adapter::is_array(Adapter::get(sd, "pay"))) {
						Val pays = Adapter::get(sd, "pay");
						Adapter::for_each_elem(pays, [&](const Val &pv) -> bool {
							if (!Adapter::is_dict(pv)) {
								err = "art " + a.id + " step pay must be a Dictionary";
								ok = false;
								return false;
							}
							ActionDef act;
							std::string perr;
							if (!unpack_action<Adapter>(k, counter_index, state_index, meter_index, pv, act, perr)) {
								err = "art " + a.id + " step pay: " + perr;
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
					std::string peid = r.str_or(sd, "pay_effect_id");
					step.pay_effect.id = !peid.empty() ? peid : (a.id + "-step");
					step.pay_effect.id_hash = fnv1a_64(step.pay_effect.id);
					step.pay_effect.on = EV_ART_FIRED;
					if (Adapter::has(sd, "art") && Adapter::is_dict(Adapter::get(sd, "art"))) {
						auto step_art = std::make_shared<ArtDef>();
						std::string serr;
						if (!unpack_art_base<Adapter>(k, Adapter::get(sd, "art"), *step_art, serr)) {
							err = "art " + a.id + " step art: " + serr;
							ok = false;
							return false;
						}
						step_art->guards.clear();
						step_art->steps.clear();
						step_art->empower.clear();
						step_art->movements.clear();
						step.art = std::move(step_art);
					} else if ((Adapter::has(sd, "override") && Adapter::is_dict(Adapter::get(sd, "override")))
							|| (Adapter::has(sd, "ov") && Adapter::is_dict(Adapter::get(sd, "ov")))) {
						Val ovd = Adapter::has(sd, "override") ? Adapter::get(sd, "override") : Adapter::get(sd, "ov");
						ArtOverrideDef ov;
						std::string oerr;
						if (!unpack_override<Adapter>(k, ovd, ov, oerr)) {
							err = "art " + a.id + " step override: " + oerr;
							ok = false;
							return false;
						}
						auto step_art = std::make_shared<ArtDef>(a.copy_for_firing());
						apply_override(*step_art, ov, k);
						step.art = std::move(step_art);
					} else {
						err = "art " + a.id + ": step missing art or override Dictionary";
						ok = false;
						return false;
					}
					a.steps.push_back(std::move(step));
					return true;
				});
				if (!ok) {
					return false;
				}
				if (!a.steps.empty()) {
					p.has_art_steps_or_empower = true;
				}
			}
			if (detail::has_non_nil<Adapter>(ad, "empower")) {
				Val emps = Adapter::get(ad, "empower");
				if (!Adapter::is_array(emps)) {
					err = "art " + a.id + ": empower must be an Array";
					ok = false;
					return false;
				}
				Adapter::for_each_elem(emps, [&](const Val &ed) -> bool {
					if (!Adapter::is_dict(ed)) {
						err = "art " + a.id + ": empower entry must be a Dictionary";
						ok = false;
						return false;
					}
					ArtEmpowerDef em;
					bool has_conds = Adapter::has(ed, "conds");
					bool has_if = Adapter::has(ed, "if");
					Val conds_v = has_conds ? Adapter::get(ed, "conds")
							: (has_if ? Adapter::get(ed, "if") : Val());
					if ((has_conds || has_if) && Adapter::is_array(conds_v)) {
						Adapter::for_each_elem(conds_v, [&](const Val &cv) -> bool {
							if (!Adapter::is_dict(cv)) {
								err = "art " + a.id + " empower cond must be a Dictionary";
								ok = false;
								return false;
							}
							CondDef c;
							std::string cerr;
							if (!unpack_cond<Adapter>(k, counter_index, cv, c, cerr)) {
								err = "art " + a.id + " empower cond: " + cerr;
								ok = false;
								return false;
							}
							em.conds.push_back(std::move(c));
							return true;
						});
						if (!ok) {
							return false;
						}
					}
					if (Adapter::has(ed, "pay") && Adapter::is_array(Adapter::get(ed, "pay"))) {
						Val pays = Adapter::get(ed, "pay");
						Adapter::for_each_elem(pays, [&](const Val &pv) -> bool {
							if (!Adapter::is_dict(pv)) {
								err = "art " + a.id + " empower pay must be a Dictionary";
								ok = false;
								return false;
							}
							ActionDef act;
							std::string perr;
							if (!unpack_action<Adapter>(k, counter_index, state_index, meter_index, pv, act, perr)) {
								err = "art " + a.id + " empower pay: " + perr;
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
					std::string peid = r.str_or(ed, "pay_effect_id");
					em.pay_effect.id = !peid.empty() ? peid : (a.id + "-empower");
					em.pay_effect.id_hash = fnv1a_64(em.pay_effect.id);
					em.pay_effect.on = EV_ART_FIRED;
					Val ovd;
					if (Adapter::has(ed, "override") && Adapter::is_dict(Adapter::get(ed, "override"))) {
						ovd = Adapter::get(ed, "override");
					} else if (Adapter::has(ed, "ov") && Adapter::is_dict(Adapter::get(ed, "ov"))) {
						ovd = Adapter::get(ed, "ov");
					} else {
						err = "art " + a.id + ": empower missing override/ov Dictionary";
						ok = false;
						return false;
					}
					std::string oerr;
					if (!unpack_override<Adapter>(k, ovd, em.ov, oerr)) {
						err = "art " + a.id + " empower override: " + oerr;
						ok = false;
						return false;
					}
					a.empower.push_back(std::move(em));
					return true;
				});
				if (!ok) {
					return false;
				}
				if (!a.empower.empty()) {
					p.has_art_steps_or_empower = true;
				}
			}
			dst_arts.push_back(std::move(a));
			return true;
		});
		return ok;
	};
	if (!unpack_arts_list(Adapter::get(d, "arts"), p.arts)) {
		return false;
	}
	if (detail::has_non_nil<Adapter>(d, "alt_arts") && Adapter::is_array(Adapter::get(d, "alt_arts"))) {
		if (!unpack_arts_list(Adapter::get(d, "alt_arts"), p.alt_arts)) {
			return false;
		}
	}

	// Formations feeds (Slice 4; fighter_profile.gd:94-96): accepts [from, to, ms] arrays or {from/from_slot, to/to_slot, ms} dicts.
	if (detail::has_non_nil<Adapter>(d, "feeds")) {
		Val feeds = Adapter::get(d, "feeds");
		if (!Adapter::is_array(feeds)) {
			err = "feeds must be an Array";
			return false;
		}
		bool ok = true;
		Adapter::for_each_elem(feeds, [&](const Val &fe) -> bool {
			FeedDef fd;
			if (Adapter::is_array(fe)) {
				std::vector<Val> elems;
				Adapter::for_each_elem(fe, [&](const Val &e) -> bool {
					elems.push_back(e);
					return true;
				});
				if (elems.size() < 3) {
					err = "feed entry array must have 3 elements [from, to, ms]";
					ok = false;
					return false;
				}
				fd.from_slot = static_cast<int>(Adapter::as_int(elems[0]));
				fd.to_slot = static_cast<int>(Adapter::as_int(elems[1]));
				fd.ms = Adapter::as_int(elems[2]);
			} else if (Adapter::is_dict(fe)) {
				if (Adapter::has(fe, "from")) {
					fd.from_slot = static_cast<int>(Adapter::as_int(Adapter::get(fe, "from")));
				} else if (Adapter::has(fe, "from_slot")) {
					fd.from_slot = static_cast<int>(Adapter::as_int(Adapter::get(fe, "from_slot")));
				} else {
					err = "feed entry missing from/from_slot";
					ok = false;
					return false;
				}
				if (Adapter::has(fe, "to")) {
					fd.to_slot = static_cast<int>(Adapter::as_int(Adapter::get(fe, "to")));
				} else if (Adapter::has(fe, "to_slot")) {
					fd.to_slot = static_cast<int>(Adapter::as_int(Adapter::get(fe, "to_slot")));
				} else {
					err = "feed entry missing to/to_slot";
					ok = false;
					return false;
				}
				fd.ms = static_cast<int64_t>(r.num_or(fe, "ms", 0.0));
			} else {
				err = "feed entry must be an Array or Dictionary";
				ok = false;
				return false;
			}
			if (fd.from_slot < 0 || static_cast<size_t>(fd.from_slot) >= p.arts.size()
					|| fd.to_slot < 0 || static_cast<size_t>(fd.to_slot) >= p.arts.size()) {
				err = "feed slot out of range";
				ok = false;
				return false;
			}
			p.feeds.push_back(fd);
			return true;
		});
		if (!ok) {
			return false;
		}
	}

	// Companions
	if (!Adapter::has(d, "companions")) {
		err = "missing key: companions";
		return false;
	}
	{
		Val comps = Adapter::get(d, "companions");
		bool ok = true;
		Adapter::for_each_elem(comps, [&](const Val &cd) -> bool {
			CompanionDef c;
			c.c = r.num(cd, "c");
			if (!Adapter::has(cd, "dtype")) {
				err = "companion missing dtype";
				ok = false;
				return false;
			}
			std::string dt_s = Adapter::as_string(Adapter::get(cd, "dtype"));
			c.dtype = index_of_name(k.dt_names, dt_s);
			c.cd = r.num(cd, "cd");
			c.comp_id = Adapter::has(cd, "comp_id") ? Adapter::as_string(Adapter::get(cd, "comp_id")) : "";
			if (c.dtype < 0) {
				err = "companion has an unknown type: " + dt_s;
				ok = false;
				return false;
			}
			if (detail::has_non_nil<Adapter>(cd, "tags")) {
				std::vector<std::string> raw_tags;
				if (r.read_strings(Adapter::get(cd, "tags"), raw_tags)) {
					for (const std::string &ts : raw_tags) {
						int32_t tid = k.intern_tag(ts);
						if (tid != TAG_NONE) {
							c.tags.push_back(tid);
						}
					}
				}
			}
			p.companions.push_back(std::move(c));
			return true;
		});
		if (!ok) {
			return false;
		}
	}

	// Effects (Slice 2)
	Val effs;
	if (detail::try_get_field<Adapter>(d, "effects", effs) && Adapter::is_array(effs)) {
		std::unordered_map<std::string, uint32_t> eid_to_idx;
		bool ok = true;
		Adapter::for_each_elem(effs, [&](const Val &ed) -> bool {
			if (!Adapter::is_dict(ed)) {
				err = "effect entry must be a Dictionary";
				ok = false;
				return false;
			}
			Val eid_v, on_v;
			if (!detail::try_get_field<Adapter>(ed, "id", eid_v) || !detail::try_get_field<Adapter>(ed, "on", on_v)) {
				err = "effect missing id or on";
				ok = false;
				return false;
			}
			EffectDef e;
			e.id = Adapter::as_string(eid_v);
			if (e.id.empty()) {
				err = "effect has empty id";
				ok = false;
				return false;
			}
			e.id_hash = fnv1a_64(e.id);
			auto eid_it = eid_to_idx.find(e.id);
			if (eid_it == eid_to_idx.end()) {
				uint32_t idx = static_cast<uint32_t>(eid_to_idx.size());
				eid_to_idx.emplace(e.id, idx);
				e.eff_state_idx = idx;
			} else {
				e.eff_state_idx = eid_it->second;
			}

			std::string on_s = Adapter::as_string(on_v);
			if (!parse_event_id(on_s, e.on)) {
				err = "effect " + e.id + ": unknown or unported event: " + on_s;
				ok = false;
				return false;
			}

			Val filt_v;
			if (detail::try_get_field<Adapter>(ed, "filter", filt_v) && Adapter::is_dict(filt_v)) {
				std::string ferr;
				if (!unpack_filter<Adapter>(k, filt_v, e.filter, ferr)) {
					err = "effect " + e.id + ": " + ferr;
					ok = false;
					return false;
				}
			}

			Val cs;
			if (detail::try_get_field<Adapter>(ed, "conds", cs) && Adapter::is_array(cs)) {
				Adapter::for_each_elem(cs, [&](const Val &cv) -> bool {
					if (!Adapter::is_dict(cv)) {
						err = "effect " + e.id + ": cond must be a Dictionary";
						ok = false;
						return false;
					}
					CondDef c;
					std::string cerr;
					if (!unpack_cond<Adapter>(k, counter_index, cv, c, cerr)) {
						err = "effect " + e.id + ": " + cerr;
						ok = false;
						return false;
					}
					e.conds.push_back(std::move(c));
					return true;
				});
				if (!ok) {
					return false;
				}
			}

			Val hs_v, sc_v;
			bool has_sc = false;
			bool got_sc = false;
			if (detail::try_get_non_nil<Adapter>(ed, "has_scale", hs_v)) {
				has_sc = Adapter::as_bool(hs_v);
			} else {
				got_sc = detail::try_get_field<Adapter>(ed, "scale", sc_v);
				has_sc = got_sc && Adapter::is_dict(sc_v) && !detail::dict_is_empty<Adapter>(sc_v);
			}
			if (has_sc) {
				if (!got_sc) {
					got_sc = detail::try_get_field<Adapter>(ed, "scale", sc_v);
				}
				if (!got_sc || !Adapter::is_dict(sc_v)) {
					err = "effect " + e.id + ": has_scale set without scale Dictionary";
					ok = false;
					return false;
				}
				std::string serr;
				if (!unpack_scale<Adapter>(k, counter_index, sc_v, e.scale, serr)) {
					err = "effect " + e.id + ": " + serr;
					ok = false;
					return false;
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
				std::string hu_s = r.str_or(ed, "held_until");
				if (!parse_event_id(hu_s, e.held_until) || e.held_until == EV_ALWAYS) {
					err = "effect " + e.id + ": unknown or unported held_until: " + hu_s;
					ok = false;
					return false;
				}
				e.held_cap = r.num_or(ed, "held_cap", -1.0);
			}

			Val acts;
			if (detail::try_get_field<Adapter>(ed, "actions", acts) && Adapter::is_array(acts)) {
				Adapter::for_each_elem(acts, [&](const Val &av) -> bool {
					if (!Adapter::is_dict(av)) {
						err = "effect " + e.id + ": action must be a Dictionary";
						ok = false;
						return false;
					}
					ActionDef act;
					std::string aerr;
					if (!unpack_action<Adapter>(k, counter_index, state_index, meter_index, av, act, aerr)) {
						err = "effect " + e.id + ": " + aerr;
						ok = false;
						return false;
					}
					e.actions.push_back(std::move(act));
					return true;
				});
				if (!ok) {
					return false;
				}
			}
			p.effects.push_back(std::move(e));
			return true;
		});
		if (!ok) {
			return false;
		}
		p.n_unique_eids = eid_to_idx.size();
		index_effects(k, p);
	}

	p.has_soul_art = false;
	for (const ArtDef &a : p.arts) {
		if (a.soul_pct > 0.0 || a.soul_part > 0.0 || a.dtype == k.dt_soul) {
			p.has_soul_art = true;
			break;
		}
	}
	if (!p.has_soul_art) {
		for (const ArtDef &a : p.alt_arts) {
			if (a.soul_pct > 0.0 || a.soul_part > 0.0 || a.dtype == k.dt_soul) {
				p.has_soul_art = true;
				break;
			}
		}
	}
	if (!r.ok()) {
		err = r.err;
		return false;
	}
	return true;
}

} // namespace pack
} // namespace fc
