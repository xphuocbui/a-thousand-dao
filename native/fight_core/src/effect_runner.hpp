#pragma once

#include <algorithm>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <limits>
#include <string>
#include <vector>

namespace fc {

constexpr int MAXDT = 16; // damage types
constexpr int MAXEL = 16; // elements
constexpr int MAXST = 64; // statuses
constexpr int MAX_LAYERS = 5;
constexpr int MAX_CTX_TAGS = 16;
constexpr int DT_LEAST_RESISTED = -2;

// Sentinel for "no tag / no mark". Distinct from dense tag IDs (0..N-1) and negative FNV-1a fallback IDs ([-2^31+1, -1]).
constexpr int32_t TAG_NONE = std::numeric_limits<int32_t>::min();

// Deterministic 32-bit FNV-1a hash cast to int32_t (used for extensible R13 Profile::life keys).
inline int32_t life_key_hash(const char *s, size_t len) {
	uint32_t h = 2166136261u;
	for (size_t i = 0; i < len; i++) {
		h ^= static_cast<uint32_t>(static_cast<unsigned char>(s[i]));
		h *= 16777619u;
	}
	return static_cast<int32_t>(h);
}

inline int32_t life_key_hash(const std::string &s) {
	return life_key_hash(s.data(), s.size());
}

// Deterministic negative FNV-1a fallback tag ID in [-2147483647, -1] for any ad-hoc tag not in Constants::tag_names.
inline int32_t fnv1a_neg_tag(const std::string &s) {
	uint32_t h = 2166136261u;
	for (unsigned char c : s) {
		h ^= static_cast<uint32_t>(c);
		h *= 16777619u;
	}
	int32_t neg = -static_cast<int32_t>(h & 0x7FFFFFFFu);
	if (neg == 0) {
		neg = -1;
	}
	return neg;
}

// Deterministic non-zero 64-bit FNV-1a string interning hash (0 is reserved for "key absent").
// Empty string "" hashes to the non-zero offset basis, distinguishing present-empty from absent.
inline uint64_t fnv1a_64(const char *s, size_t len) {
	uint64_t h = 14695981039346656037ULL;
	for (size_t i = 0; i < len; i++) {
		h ^= static_cast<uint64_t>(static_cast<unsigned char>(s[i]));
		h *= 1099511628211ULL;
	}
	return h == 0ULL ? 1ULL : h;
}

inline uint64_t fnv1a_64(const std::string &s) {
	return fnv1a_64(s.data(), s.size());
}

inline uint64_t fnv1a_64(const char *s) {
	if (s == nullptr) {
		return 0ULL;
	}
	size_t len = 0;
	while (s[len] != '\0') {
		len++;
	}
	return fnv1a_64(s, len);
}

constexpr uint64_t EMPTY_STR_HASH = 14695981039346656037ULL;

// Bounds-checked indexed accessors (ADR-0015: debug builds bounds-check every indexed access; exceptions disabled).
template <typename T>
inline T &at_checked(std::vector<T> &v, size_t idx) {
#ifdef DEBUG_ENABLED
	if (idx >= v.size()) {
		std::abort();
	}
#endif
	return v[idx];
}

template <typename T>
inline const T &at_checked(const std::vector<T> &v, size_t idx) {
#ifdef DEBUG_ENABLED
	if (idx >= v.size()) {
		std::abort();
	}
#endif
	return v[idx];
}

template <typename T, size_t N>
inline T &at_checked(T (&arr)[N], size_t idx) {
#ifdef DEBUG_ENABLED
	if (idx >= N) {
		std::abort();
	}
#endif
	return arr[idx];
}

template <typename T, size_t N>
inline const T &at_checked(const T (&arr)[N], size_t idx) {
#ifdef DEBUG_ENABLED
	if (idx >= N) {
		std::abort();
	}
#endif
	return arr[idx];
}

// Seconds to whole milliseconds, matching CombatConstants.ms(): floor(sec * 1000 + 0.5).
inline int64_t ms(double sec) {
	return static_cast<int64_t>(std::floor(sec * 1000.0 + 0.5));
}

// GDScript minf / maxf equivalents (no NaN in play).
inline double fmin_(double a, double b) {
	return a < b ? a : b;
}

inline double fmax_(double a, double b) {
	return a > b ? a : b;
}

constexpr int64_t SOUL_CHARGE_FIGHT = static_cast<int64_t>(1) << 62;

enum HitKind {
	HK_ART,
	HK_BASIC,
	HK_COMPANION,
	HK_TRIGGER,
	HK_PHU_BAO
};

enum LogKind {
	LK_PULSE,
	LK_ART,
	LK_HIT,
	LK_TICK,
	LK_QI_TICK,
	LK_STACKS,
	LK_STATUS,
	LK_SOUL,
	LK_CLEANSE,
	LK_EFFECT,
	LK_BANK,
	LK_CULL,
	LK_DOWN,
	LK_REFLECT,
	LK_RETURN,
	LK_ESCAPE,
	LK_STEP,
	LK_EMPOWER,
	LK_FEED,
	LK_MOVEMENT,
	LK_METER,
	LK_TAL_WARD,
	LK_PB_START,
	LK_PB_INTERRUPT,
	LK_FATIGUE,
	LK_EVADE,
	LK_RHYTHM,
	LK_MISS
};

struct StatusSpec {
	int sid = -1;
	double stacks = 1.0;
	double chance = 1.0;
	int dur_mode = 0; // 0: catalogue default, 1: explicit null (none), 2: explicit dur
	double dur = 0.0;
	int cap_mode = 0; // 0: catalogue default, 1: explicit null (none), 2: explicit cap
	double cap = 0.0;
	bool has_layer = false;
	int layer = 0;
	bool has_tag = false;
	int32_t tag = TAG_NONE;
	bool has_crossing = false;
	bool crossing = false;
	bool has_no_lockout = false;
	bool no_lockout = false;
	bool has_every = false;
	double every = 0.0;
	bool has_cleanse_resist = false;
	double cleanse_resist = 0.0;
	bool has_dur_stack = false;
	bool dur_stack = false;
	int dtype = -1;
};

// ---------------------------------------------------------------- Slice 2 + Slice 3 Effect interpreter enums
enum EventId {
	EV_ALWAYS = 0,
	EV_FIGHT_START,
	EV_PULSE,
	EV_ART_FIRED,
	EV_HIT_LANDED,
	EV_CRIT,
	EV_EVADED,
	EV_WAS_EVADED,
	EV_WAS_HIT,
	EV_HIT_STOPPED,
	EV_TICK_DEALT,
	EV_TICK_TAKEN,
	EV_HEAL_RESTORED,
	EV_HEAL_OVERFLOW,
	EV_OVERFLOW,
	EV_FOE_WARD_PAID,
	EV_FOE_COST_EXTRA,
	EV_SHIELD_BROKEN,
	EV_STATUS_APPLIED,
	EV_CLEANSED,
	EV_SOUL_HIT,
	EV_BUFF_GAINED,
	EV_BATCH_ENDED,
	EV_BLOCKED,
	EV_WARD_ABSORBED,
	EV_WOUNDED,
	EV_BROKEN,
	EV_ESCAPE_FAILED,
	EV_QI_DRAINED,
	EV_DOWN,
	EV_REFUSED,
	EV_STEP_UNLOCKED,
	EV_EMPOWERED,
	EV_KILL,
	EV_PILL_BURNED,
	EV_SOUL_TAKEN,
	EV_DECOY_STRUCK,
	EV_FOE_ART_FIRED,
	EV_COUNT
};
static_assert(EV_COUNT <= 64, "EventId must fit in uint64_t listener_mask");

inline const char *event_id_cstr(EventId id) {
	switch (id) {
		case EV_ALWAYS: return "always";
		case EV_FIGHT_START: return "fight_start";
		case EV_PULSE: return "pulse";
		case EV_ART_FIRED: return "art_fired";
		case EV_HIT_LANDED: return "hit_landed";
		case EV_CRIT: return "crit";
		case EV_EVADED: return "evaded";
		case EV_WAS_EVADED: return "was_evaded";
		case EV_WAS_HIT: return "was_hit";
		case EV_HIT_STOPPED: return "hit_stopped";
		case EV_TICK_DEALT: return "tick_dealt";
		case EV_TICK_TAKEN: return "tick_taken";
		case EV_HEAL_RESTORED: return "heal_restored";
		case EV_HEAL_OVERFLOW: return "heal_overflow";
		case EV_OVERFLOW: return "overflow";
		case EV_FOE_WARD_PAID: return "foe_ward_paid";
		case EV_FOE_COST_EXTRA: return "foe_cost_extra";
		case EV_SHIELD_BROKEN: return "shield_broken";
		case EV_STATUS_APPLIED: return "status_applied";
		case EV_CLEANSED: return "cleansed";
		case EV_SOUL_HIT: return "soul_hit";
		case EV_BUFF_GAINED: return "buff_gained";
		case EV_BATCH_ENDED: return "batch_ended";
		case EV_BLOCKED: return "blocked";
		case EV_WARD_ABSORBED: return "ward_absorbed";
		case EV_WOUNDED: return "wounded";
		case EV_BROKEN: return "broken";
		case EV_ESCAPE_FAILED: return "escape_failed";
		case EV_QI_DRAINED: return "qi_drained";
		case EV_DOWN: return "down";
		case EV_REFUSED: return "refused";
		case EV_STEP_UNLOCKED: return "step_unlocked";
		case EV_EMPOWERED: return "empowered";
		case EV_KILL: return "kill";
		case EV_PILL_BURNED: return "pill_burned";
		case EV_SOUL_TAKEN: return "soul_taken";
		case EV_DECOY_STRUCK: return "decoy_struck";
		case EV_FOE_ART_FIRED: return "foe_art_fired";
		default: return "";
	}
}

enum ModKeyId {
	MK_L1 = 0,
	MK_L2,
	MK_L3,
	MK_L4,
	MK_L5,
	MK_DMG_MORE,
	MK_CRIT,
	MK_CRIT_MULT,
	MK_EVADE,
	MK_ACC,
	MK_RESIST,
	MK_PEN,
	MK_PIERCE,
	MK_BLOCK,
	MK_TICK_BLOCK,
	MK_BYPASS,
	MK_WARD_BILL,
	MK_ART_SPEED,
	MK_BASIC_SPEED,
	MK_OPENING_HASTE,
	MK_BASIC_COEF,
	MK_COST_RED,
	MK_HP_COST_RED,
	MK_ART_COST_HP,
	MK_BLOOD_CAST,
	MK_SHIELD_PAYS,
	MK_REGEN,
	MK_NO_REGEN,
	MK_HREGEN,
	MK_HREGEN_INC,
	MK_HEALING,
	MK_HEAL_TAKEN,
	MK_HEAL_CAP,
	MK_GAIN_ON_HIT,
	MK_LEECH_QI,
	MK_LEECH_HP,
	MK_DAMPEN_TAKEN,
	MK_SOUL_RES,
	MK_FOE_SOUL_RES,
	MK_X_SOUL,
	MK_STACK_GRANT,
	MK_STACK_DUR,
	MK_STATUS_DUR,
	MK_STATUS_RESIST,
	MK_TIMER_RESIST,
	MK_CURSE_EFFECT,
	MK_CURSE_FAST,
	MK_COMPANION_SPEED,
	MK_COMPANION_POWER,
	MK_SHIELD_HOLD,
	MK_QI_ON_CRIT,
	MK_CAST_WARD_DUR,
	MK_ESCAPE,
	MK_LOCK,
	MK_TALISMAN_FAST,
	MK_WARD_PCT,
	MK_NO_BLOCK,
	MK_IGNORE_BLOCK,
	MK_NO_BODY_SHIELD,
	MK_NO_EVADE,
	MK_NO_GAIN_ON_HIT,
	MK_SURE_CRIT,
	MK_CRIT_CAP_TO,
	MK_SPEED_LOCKED,
	MK_OVERHEAT,
	MK_STATUS_IMMUNE,
	MK_TICK_TO_HEAL,
	MK_COUNTED_CRIT,
	MK_DELAY_IMMUNE,
	MK_REFLECT_FIRST,
	MK_STACK_MORE,
	MK_UNMOVED,
	MK_COUNTED_CURSE_PER,
	MK_NEXT_ART_COST,
	MK_WARD_FIXED,
	MK_SOUL_REFLECT,
	MK_CURSE_REFLECT,
	MK_PILL_DOUBLE,
	MK_CLEANSE_RESIST,
	MK_STATUS_DUR_STACK,
	MK_STATUS_CHANCE,
	MK_TICK_EVADE,
	MK_DOUBLE_BLOCK,
	MK_CONVERT_LEAST_RESISTED,
	MK_SOUL_LOCKOUT_PER_ART,
	MK_UNTARGETABLE,
	MK_COMPANION_SINK,
	MK_BODY_STOPS_CHAOS,
	MK_BODY_STOPS_SOUL,
	MK_SHIELD_FLOOR,
	MK_SHIELD_NO_WEAR,
	MK_SWEEP_WARDS,
	MK_MAX_HIT_HP_SHARE,
	MK_IGNORE_DAMPEN,
	MK_IMMUNE_FOE_ON_HIT,
	MK_NO_CONDITIONAL_L5,
	MK_ESCAPE_INSTANT,
	MK_ESCAPE_SURE,
	MK_FOE_LAYER_CLIP,
	MK_FOE_NO_REFUSAL,
	MK_BATCH_GROW,
	MK_BATCH_DECAY_FLAT,
	MK_BATCH_DECAY_SHARE,
	MK_SNAP_CD_TO_PULSE,
	MK_COST_OVER_PULSE,
	MK_LEECH_ON_TICKS,
	// Sprint 3 Wave 1 shared engine hooks
	MK_FOE_DEBUFF_AS_OWN_BUFF,
	MK_COMPANION_TO_PLAYER_PCT,
	MK_UNTAUGHT_VARIANT_EXTRA,
	MK_DISABLE_FULL_SET,
	MK_PROTECT_COUNTER,
	MK_DAMAGE_STAGGER_PCT,
	MK_TRIGGER_CAN_CRIT,
	MK_COUNT
};
static_assert(MK_COUNT <= 128, "ModKeyId must fit in uint64_t[2] bitmask");

enum ReadKeyId {
	RK_TIME = 0,
	RK_TAG,
	RK_EVENT,
	RK_CYCLE,
	RK_HP_SHARE,
	RK_HP_MISSING_SHARE,
	RK_QI_SHARE,
	RK_QI_MISSING_SHARE,
	RK_BUFF,
	RK_DEBUFF,
	RK_STATUS,
	RK_COUNTER,
	RK_LOST_LAST,
	RK_COMPOSED,
	RK_COMPOSED_TIME,
	RK_PRESSING,
	RK_FOE_PRESSED,
	RK_SINCE_ACT,
	RK_FIELD_UP,
	RK_BROKEN,
	RK_WOUNDED,
	RK_COUNTER_HOURS,
	RK_COUNTER_THIS_HOUR,
	RK_DISTINCT_STATUSES,
	RK_FIRED,
	RK_CURSES,
	RK_CLEANSABLE,
	RK_TECH_LAYER,
	RK_WARD_PAID,
	RK_BODY_SHIELD_SHARE,
	RK_WARD_SHARE,
	RK_WARD_PEAK,
	RK_WARD_OF_PEAK,
	RK_BOSS,
	RK_TAM_MA,
	RK_BUFF_ELEMENTS,
	RK_FIRED_WITHIN,
	RK_SINCE,
	RK_EVADE,
	RK_SINCE_HIT,
	RK_HP_MAX_LEAD,
	RK_STATE,
	RK_STATE_ANY,
	RK_STEP,
	RK_LAYER,
	RK_HAS_TAG,
	RK_LIFE,
	RK_DIVINE_SENSE_LEAD,
	// Sprint 3 Wave 1 shared engine hooks
	RK_WEAPON_COUNT,
	RK_SWORD_COUNT,
	RK_ACTIVE_ART_COUNT,
	RK_ART_SPEED_DEFICIT,
	RK_OVERCAP_RES,
	RK_QI_MAX_BONUS_PCT,
	RK_INCOMPLETE_SETS,
	RK_UNTAUGHT_VARIANT
};

enum EventFieldId {
	EF_NONE = 0,
	EF_AMOUNT,
	EF_SHARE,
	EF_OVERFLOW,
	EF_COST,
	EF_HP_PAID_SHARE,
	EF_CRIT,
	EF_STOPPED,
	EF_EMITTED,
	EF_STACKS,
	EF_QI,
	EF_REKINDLED,
	EF_STANCE_WARD,
	EF_TALISMAN_WARD,
	EF_SLOT,
	EF_IN_TURN,
	EF_MOVEMENT,
	EF_STEP,
	EF_GRADE,
	EF_FAILED,
	EF_REFLECTED,
	EF_STRIP
};

enum CondOp {
	OP_GE = 0,
	OP_GT,
	OP_LE,
	OP_LT,
	OP_EQ,
	OP_NE
};

enum VerbId {
	V_MOD = 0,
	V_GAIN_QI,
	V_HEAL,
	V_FREE_HIT,
	V_STACKS,
	V_STATUS,
	V_CLEANSE,
	V_REFUND,
	V_BURN_QI,
	V_SHIELD,
	V_SELF_HIT,
	V_EMIT,
	V_COUNTER,
	V_BANK,
	V_TIMER,
	V_STATE,
	V_SUMMON,
	V_FIRE_ART,
	V_CONSUME,
	V_STRIP,
	V_REFRESH,
	V_PROTECT,
	V_STORE_DAMAGE,
	V_RETURN_DAMAGE,
	V_CULL,
	V_REFUSE_DOWN,
	V_LAST_ACT,
	V_STOP_CLOCK,
	V_LAST_ACT_WINDOW,
	V_BURN_PILL,
	V_BURN_LIFE,
	V_MOVE_OWN_DEBUFFS,
	V_METER,
	V_WARD_GROW,
	V_RELEASE_WARD,
	V_DECOY,
	V_GROUND_TAG,
	V_SWAP_LOADOUT,
	V_REMOVE_ART,
	V_COPY_FOE_ART
};

enum TimerWhich {
	TW_ALL = 0,
	TW_OTHERS,
	TW_LONGEST,
	TW_NEXT
};

enum FireArtWhich {
	FA_LAST = 0,
	FA_LONGEST,
	FA_LAST_ELEM,
	FA_BY_ID
};

enum CtxKind {
	CK_NONE = -1,
	CK_ART = 0,
	CK_BASIC,
	CK_COMPANION,
	CK_TRIGGER,
	CK_BUFF,
	CK_DEBUFF,
	CK_CURSE,
	CK_TICK,
	CK_PULSE,
	CK_PHU_BAO
};

enum FiredWithinWhat {
	FW_ALL = 0,
	FW_TAG,
	FW_GROUP,
	FW_ART
};

inline int hit_kind_to_ctx_kind(int hk) {
	switch (hk) {
		case HK_ART: return CK_ART;
		case HK_BASIC: return CK_BASIC;
		case HK_COMPANION: return CK_COMPANION;
		case HK_TRIGGER: return CK_TRIGGER;
		case HK_PHU_BAO: return CK_PHU_BAO;
		default: return CK_NONE;
	}
}

inline const char *hit_kind_cstr(int hk) {
	switch (hk) {
		case HK_ART: return "art";
		case HK_BASIC: return "basic";
		case HK_COMPANION: return "companion";
		case HK_TRIGGER: return "trigger";
		case HK_PHU_BAO: return "phu_bao";
		default: return "";
	}
}

// ---------------------------------------------------------------- stack-allocated Context / EventData
// Zero heap allocations in the hot loop. Covers every context & event field read by matches(), read(), and run().
struct Context {
	int dtype = -1;            // index into k.dt_names, -1 = absent
	int element = -1;          // index into k.el_names, -1 = absent (element 0 is "")
	bool has_element = false;
	uint32_t extra_elements_mask = 0u; // bitmask (1u << el_idx) of extra elements granted via art_tag_grant
	int kind = CK_NONE;
	uint64_t status_hash = 0;  // 0 = absent; EMPTY_STR_HASH = ""
	uint64_t art_id_hash = 0;  // 0 = absent
	uint64_t source_hash = 0;  // 0 = absent
	uint64_t group_hash = 0;   // 0 = absent
	bool is_crit = false;
	bool stopped = false;
	bool emitted = false;
	bool pass_shields = false;
	bool strip = false;
	// 0.1 / 0.2 / 0.4 runtime flags (zero heap alloc)
	bool is_common_rolled = false;
	bool is_cheap_rolled = false;
	bool is_heavy_slow = false;

	int32_t tags[MAX_CTX_TAGS];
	int n_tags = 0;

	double amount = 0.0;
	double share = 0.0;
	double overflow = 0.0;
	double cost = 0.0;
	double hp_paid_share = 0.0;
	double stacks = 0.0;
	double qi = 0.0;
	double rekindled = 0.0;
	double stance_ward = 0.0;
	double talisman_ward = 0.0;
	double in_turn = 0.0;
	double movement = 0.0;
	double step = 0.0;
	double grade = 0.0;
	double failed = 0.0;
	double reflected = 0.0;
	int slot = -1;

	void add_tag(int32_t tid) {
		if (tid == TAG_NONE) {
			return;
		}
		for (int i = 0; i < n_tags; i++) {
			if (tags[i] == tid) {
				return;
			}
		}
		if (n_tags < MAX_CTX_TAGS) {
			tags[n_tags++] = tid;
		}
	}

	bool has_tag(int32_t tid) const {
		for (int i = 0; i < n_tags; i++) {
			if (tags[i] == tid) {
				return true;
			}
		}
		return false;
	}
};

using EventData = Context;

// ---------------------------------------------------------------- compiled Effect definitions (immutable once packed)
struct FilterDef {
	bool has_any = false;
	bool has_tags = false;
	bool has_not_tags = false;
	bool has_not_art_id = false;
	bool has_is_crit = false;
	bool has_dtype = false;
	bool has_element = false;
	bool has_kind = false;
	bool has_status = false;
	bool has_art_id = false;
	bool has_source = false;
	bool has_group = false;

	bool is_crit = false;
	int dtype = -1;
	int element = -1;
	int kind = CK_NONE;
	uint64_t status_hash = 0;
	uint64_t art_id_hash = 0;
	uint64_t source_hash = 0;
	uint64_t group_hash = 0;

	std::vector<int32_t> tags;
	std::vector<int32_t> not_tags;
	std::vector<uint64_t> not_art_ids;

	bool is_empty() const { return !has_any; }
};

struct ReadDef {
	int side = 0; // 0: own, 1: foe, 2: no side
	ReadKeyId key = RK_TIME;
	EventFieldId event_field = EF_NONE;
	int el = -1;
	int sid = -1;
	int32_t tag_id = TAG_NONE;
	uint64_t str_hash = 0;    // counter id, art id, tech id, or group hash
	int own_counter_idx = -1; // fast O(1) index when side == 0 and counter is defined on own profile
	int64_t window_ms = 0;
	FiredWithinWhat what = FW_ALL;
	bool lost_last_hp = true; // true: hp, false: qi
	int layer_idx = -1;       // 0..4 for RK_LAYER (L1..L5)
	int32_t life_key = 0;     // fnv1a_32 key for RK_LIFE
	int dt = -1;              // damage type index for RK_OVERCAP_RES (-1 = total across non-soul/non-elem dtypes)
};

struct CondDef {
	bool is_any = false;
	std::vector<CondDef> any;
	ReadDef read;
	CondOp op = OP_GE;
	double value = 0.0;
};

struct ScaleDef {
	ReadDef read;
	double per = 1.0;
	bool do_floor = true;
	bool has_cap = false;
	double cap = 0.0;
};

struct ModKV {
	ModKeyId key = MK_L1;
	double val = 0.0;
};

struct WindowHit {
	double c = 0.0;
	int dtype = 0;
};

struct LastActWindowSpec {
	double seconds = 0.0;
	double every = 1.0;
	uint64_t spend_hash = 0;
	int spend_counter_idx = -1;
	std::vector<WindowHit> hits;
};

struct NextCostEntry {
	double mult = 1.0;
	FilterDef filt;
};

struct ActionDef {
	VerbId verb = V_BANK;

	// V_MOD
	std::vector<ModKV> mod_entries;
	FilterDef mod_filt;      // full filter keys from mod arg (always-on & banked)
	FilterDef temp_mod_filt; // only ["dtype", "element", "tags", "kind"] per effect_runner.gd:522
	FilterDef next_cost_filt; // only ["group", "tags", "element", "dtype", "art_id"] per effect_runner.gd:509
	double mod_dur = 0.0;
	bool mod_stack = false;
	bool has_next_art_cost = false;
	double next_art_cost = 0.0;
	bool has_soul_reflect = false;
	double soul_reflect = 0.0;
	bool has_curse_reflect = false;
	double curse_reflect = 0.0;

	// V_GAIN_QI, V_HEAL, V_REFUND, V_BURN_QI
	bool of_amount = false;
	double share = 0.0;
	bool body_shield = false;
	bool ignore_taken = false;
	double to_self = 0.0;

	// V_FREE_HIT, V_SELF_HIT
	double c = 0.0;
	int dtype = -1;
	bool dtype_same = false;
	bool pass_shields = false;
	bool outside_budget = false;

	// V_STACKS, V_CLEANSE, V_RELEASE_WARD, V_BURN_PILL, V_DECOY
	int el = -1;
	double n = 1.0;
	bool has_dur = false;
	double dur = -1.0;
	bool side_foe = true;
	bool has_kind = false;
	bool kind_is_buff = false;
	int32_t mark_tag = TAG_NONE;
	bool is_companion = false;

	// V_STATUS
	StatusSpec status_spec;

	// V_CLEANSE (by status / curses)
	int cleanse_sid = -1;
	double cleanse_curses = 0.0;

	// V_SHIELD
	bool has_refill = false;
	double refill = 0.0;
	double body = 0.0;

	// V_WARD_GROW, V_RELEASE_WARD
	bool ward_of_hp = true;
	bool past_peak = false;
	double more_per_stack = 0.0;

	// V_EMIT
	EventId emit_event = EV_ALWAYS;

	// V_COUNTER / V_FIRE_ART (by id) / V_METER
	uint64_t cid_hash = 0;
	int own_counter_idx = -1;
	int meter_idx = -1;
	double add_val = 1.0;
	bool has_set = false;
	double set_val = 0.0;
	bool by_growing = false; // R7/R37: counter action with {tag: "growing"} drains all growing counters on target side

	// V_TIMER
	double by = 0.0;
	TimerWhich timer_which = TW_ALL;

	// V_STATE
	int state_idx = -1;
	bool state_toggle = false;

	// V_SUMMON
	bool has_c = false;
	bool has_cd = false;
	double cd = 1.0;

	// V_FIRE_ART
	FireArtWhich fire_art_which = FA_LAST;

	// V_CONSUME, V_METER
	double per = 1.0;
	std::vector<ActionDef> then_actions;
	std::vector<ActionDef> otherwise_actions;

	// V_STRIP
	bool steal = false;
	bool as_status = false;

	// V_REFRESH
	bool hold = false;
	bool has_at_least = false;
	double at_least = 0.0;

	// V_PROTECT
	bool has_for_first = false;
	double for_first = 0.0;
	bool swap_buff = false;

	// V_STORE_DAMAGE
	bool has_every = false;
	double every = 0.0;

	// V_LAST_ACT_WINDOW
	LastActWindowSpec window_spec;

	// V_BURN_PILL active Combat Belt Pill (MP-30; 0 = legacy smoke, 1 = heal_hp_pct, 2 = gain_qi_pct, 3 = cleanse_debuffs, 4 = soul_shield_pct)
	uint8_t belt_pill_mode = 0;
	double belt_pill_val = 0.0;

	// V_GROUND_TAG (R9)
	int32_t ground_tag_id = TAG_NONE;
	double cost_qi_share = 0.0;

	// V_REMOVE_ART (R30 ky_go)
	double min_cd = 6.0;
	int slot = -1;
	double refund_qi_share = 0.30;

	// V_COPY_FOE_ART (R30 thau)
	double dmg_mult = 0.7;
	bool half_first_cd = false;
	double free_cost_cap = 0.0;
	bool lock_one = false;
};

struct EffectDef {
	std::string id;
	uint64_t id_hash = 0;
	uint32_t eff_state_idx = 0; // dense index per unique effect id on Profile
	EventId on = EV_ALWAYS;
	FilterDef filter;
	std::vector<CondDef> conds;
	bool has_scale = false;
	ScaleDef scale;
	int per_fight = -1;
	int per_pulse = -1;
	double cooldown = -1.0;
	int per_firing = -1;
	double scale_per_pulse = -1.0;
	double chance = 1.0;
	bool held = false;
	EventId held_until = EV_ALWAYS;
	double held_cap = -1.0;
	bool is_down_special = false; // true if any action is refuse_down or last_act (skipped in EffectRunner::fire on EV_DOWN)
	bool is_full_set_bonus = false; // Sprint 3 C5: true for set:<id>:full effects (suppressed by MK_DISABLE_FULL_SET)
	std::vector<ActionDef> actions;
	uint64_t bank_mod_mask[2] = { 0ULL, 0ULL }; // bitmask of ModKeyIds modified by this effect's V_MOD actions
};

struct StateDef {
	std::string id;
	uint64_t id_hash = 0;
	std::vector<ModKV> mods;
	uint64_t mod_mask[2] = { 0ULL, 0ULL };
	std::vector<uint64_t> suppress_art_hashes;
	std::vector<int32_t> tags;
	bool is_composed = false;
	bool is_pressing = false;
	bool is_field = false;
	int override_element = -1; // R29: optional element index overriding art element while state is active
	// Sprint 3 E5: multi-stance coexistence policy
	std::vector<uint64_t> coexists_with_hashes;
	bool coexists_any = false;
	uint64_t stance_group_hash = 0ULL;

	bool can_coexist_with(const StateDef &other) const {
		if (stance_group_hash != 0ULL && other.stance_group_hash != 0ULL
				&& stance_group_hash == other.stance_group_hash) {
			return false;
		}
		if (coexists_any || other.coexists_any) {
			return true;
		}
		for (uint64_t h : coexists_with_hashes) {
			if (h == other.id_hash) {
				return true;
			}
		}
		for (uint64_t h : other.coexists_with_hashes) {
			if (h == id_hash) {
				return true;
			}
		}
		if (stance_group_hash != 0ULL && other.stance_group_hash != 0ULL
				&& stance_group_hash != other.stance_group_hash) {
			return true;
		}
		return false;
	}
};

struct CullEntry {
	uint32_t eff_idx = 0;
	double threshold = 0.0;
};

struct SummonState {
	uint64_t id = 0;
	double c = 0.0;
	int dtype = 0;
	int64_t cd_ms = 0;
	int64_t next_ms = 0;
	int64_t until_ms = 0;
	double base_cd = 1.0;
};

struct ProtectRule {
	bool active = false;
	bool has_for_first = false;
	double for_first = 0.0;
	bool swap_buff = false;
};

struct CounterDef {
	std::string id;
	uint64_t id_hash = 0;
	bool has_cap = false;
	double cap = 0.0;
	int cap_int = 0;
	double decay_per_pulse = 0.0;
	double decay_share = 0.0;
	double each_for = 0.0;
	bool has_upkeep = false;
	bool upkeep_is_qi = true;
	double upkeep_per_stack = 0.0;
	bool growing = false; // R7/R37: marks self-counters drainable by {side: "foe", tag: "growing", add: -1}
};

// Always-on mod index entry: points by index into Profile::effects / actions (no raw pointers, safe on move).
struct AlwaysModEntry {
	uint32_t eff_idx = 0;
	uint32_t act_idx = 0;
	double val = 0.0;
};

// Precomputed ModSplit metadata for one ModKeyId on Profile (matches FighterState.ModSplit fold order).
struct ModSplitMeta {
	uint32_t n_fixed = 0; // leading entries with conds.empty() && !has_scale
	bool all_fixed = false;
	bool all_unfiltered_fixed = false;
	double unfiltered_sum = 0.0;
	double null_ctx_sum = 0.0;
};

// ---------------------------------------------------------------- per-fight runtime Effect structs
struct EffectLimitState {
	int fight = 0;
	int pulse = 0;
	int64_t next_ms = 0;
	int firing = 0;
};

struct TempMod {
	ModKeyId key = MK_L1;
	double v = 0.0;
	int64_t until = 0;
	FilterDef filt;
	uint64_t eid_hash = 0;
};

struct Banked {
	uint32_t eff_idx = 0;
	double n = 0.0;
};

struct FireLogEntry {
	int64_t t = 0;
	uint64_t art_id_hash = 0;
	uint64_t group_hash = 0;
	int32_t tags[MAX_CTX_TAGS];
	int n_tags = 0;

	bool has_tag(int32_t tid) const {
		for (int i = 0; i < n_tags; i++) {
			if (tags[i] == tid) {
				return true;
			}
		}
		return false;
	}
};

struct ExtraCounter {
	uint64_t id_hash = 0;
	double val = 0.0;
};

// ---------------------------------------------------------------- EffectRunner (pure C++17 static templates)
struct EffectRunner {
	// 0.1 Weapon-family & heavy/slow tag aliasing helper
	template <typename ConstantsT>
	static bool ctx_has_tag_aliased(const ConstantsT &k, const Context &ctx, int32_t tg) {
		if (ctx.has_tag(tg)) {
			return true;
		}
		if (tg == k.tag_art && ctx.kind == CK_ART) {
			return true;
		}
		if (tg == k.tag_sword && (ctx.has_tag(k.tag_saber) || ctx.has_tag(k.tag_sabre))) {
			return true;
		}
		if ((tg == k.tag_saber || tg == k.tag_sabre)
				&& (ctx.has_tag(k.tag_sword) || ctx.has_tag(k.tag_saber) || ctx.has_tag(k.tag_sabre))) {
			return true;
		}
		if (tg == k.tag_slow && ctx.is_heavy_slow && ctx.has_tag(k.tag_heavy)) {
			return true;
		}
		if (tg == k.tag_heavy && ctx.is_heavy_slow && ctx.has_tag(k.tag_slow)) {
			return true;
		}
		return false;
	}

	// 0.2 Counter-safe rolled common base-weapon art exemption:
	// exempts rolled vanilla pokes from resetting canon purity/sequence/alternation counters
	// and breaking patience / no-hit / stillness clocks.
	static bool is_counter_safe_exempt_effect(uint64_t id_hash) {
		static const uint64_t kHandleDamaging = fnv1a_64("handle-damaging");
		static const uint64_t kHandleLoseOrder = fnv1a_64("handle-lose-order");
		static const uint64_t kRemnantBroken = fnv1a_64("remnant-broken");
		static const uint64_t kCounterweightPanClear = fnv1a_64("counterweight-pan-clear");
		static const uint64_t kServeTermHit = fnv1a_64("eff:Serve a Term:mark_hit");
		static const uint64_t kServeTermEvaded = fnv1a_64("eff:Serve a Term:mark_evaded");
		static const uint64_t kNotADropSpend = fnv1a_64("eff:Not a Drop Spilled:spend");
		static const uint64_t kNotADropMark = fnv1a_64("eff:Not a Drop Spilled:mark_act");
		static const uint64_t kScabbardMark = fnv1a_64("eff:Return to the Scabbard:mark_act");
		return id_hash == kHandleDamaging || id_hash == kHandleLoseOrder || id_hash == kRemnantBroken
				|| id_hash == kCounterweightPanClear || id_hash == kServeTermHit || id_hash == kServeTermEvaded
				|| id_hash == kNotADropSpend || id_hash == kNotADropMark || id_hash == kScabbardMark;
	}

	// Sprint 3 C7 (Unbroken Cadence): cross-[song] musical sequence reset effects guarded by MK_PROTECT_COUNTER.
	static bool is_musical_sequence_reset_effect(uint64_t id_hash) {
		static const uint64_t kRemnantBroken = fnv1a_64("remnant-broken");
		static const uint64_t kNineShaoSongInterrupt = fnv1a_64("nineshao-song-interrupt");
		return id_hash == kRemnantBroken || id_hash == kNineShaoSongInterrupt;
	}

	// 0.4 Next-hit empower charge protection:
	// prevents cheap (<= 2.5s) rolled vanilla weapon strikes from consuming limited-charge empowers
	// when the fighter has a non-rolled canon payoff art.
	static bool is_cheap_rolled_empower_spend_effect(uint64_t id_hash) {
		static const uint64_t kThirdPriceSpend = fnv1a_64("third-price-spend");
		static const uint64_t kSilentPlaceSpend = fnv1a_64("silent-place-spend");
		static const uint64_t kAssaySpendCrit = fnv1a_64("assay-spend-crit");
		static const uint64_t kPlActivateFull = fnv1a_64("pl-activate-full");
		static const uint64_t kPlActivateHalf = fnv1a_64("pl-activate-half");
		static const uint64_t kPlExpireActive = fnv1a_64("pl-expire-active");
		return id_hash == kThirdPriceSpend || id_hash == kSilentPlaceSpend || id_hash == kAssaySpendCrit
				|| id_hash == kPlActivateFull || id_hash == kPlActivateHalf || id_hash == kPlExpireActive;
	}

	static bool is_cheap_rolled_empower_mod_effect(uint64_t id_hash) {
		static const uint64_t kThirdPriceMod = fnv1a_64("third-price-mod");
		static const uint64_t kSilentPlaceIgnore = fnv1a_64("silent-place-ignore");
		static const uint64_t kAssaySureCrit = fnv1a_64("assay-sure-crit");
		static const uint64_t kPlModFull = fnv1a_64("pl-held-mod-full");
		static const uint64_t kPlModHalf = fnv1a_64("pl-held-mod-half");
		return id_hash == kThirdPriceMod || id_hash == kSilentPlaceIgnore || id_hash == kAssaySureCrit
				|| id_hash == kPlModFull || id_hash == kPlModHalf;
	}

	// Matches EffectRunner.matches() (effect_runner.gd:245-288).
	template <typename ConstantsT>
	static bool matches(const ConstantsT &k, const FilterDef &filt, const Context *ctx) {
		if (!filt.has_any) {
			return true;
		}
		if (filt.has_tags) {
			bool one = false;
			if (ctx != nullptr) {
				for (int32_t tg : filt.tags) {
					if (ctx_has_tag_aliased(k, *ctx, tg)) {
						one = true;
						break;
					}
				}
			}
			if (!one) {
				return false;
			}
		}
		if (filt.has_not_tags && ctx != nullptr) {
			for (int32_t tg : filt.not_tags) {
				if (ctx->has_tag(tg) || (tg == k.tag_art && ctx->kind == CK_ART)) {
					return false;
				}
			}
		}
		if (filt.has_not_art_id) {
			uint64_t got = (ctx != nullptr && ctx->art_id_hash != 0ULL) ? ctx->art_id_hash : EMPTY_STR_HASH;
			for (uint64_t bad : filt.not_art_ids) {
				if (got == bad) {
					return false;
				}
			}
		}
		if (filt.has_is_crit) {
			bool got = ctx != nullptr ? ctx->is_crit : false;
			if (got != filt.is_crit) {
				return false;
			}
		}
		if (filt.has_dtype) {
			int got = ctx != nullptr ? ctx->dtype : -1;
			if (got != filt.dtype) {
				bool elem_match = (got == k.dt_elem && ctx != nullptr && ctx->element >= 0
						&& at_checked(k.elem_dt, static_cast<size_t>(ctx->element)) == filt.dtype);
				if (!elem_match) {
					return false;
				}
			}
		}
		if (filt.has_element) {
			bool el_ok = (ctx != nullptr && ctx->has_element
					&& (ctx->element == filt.element
							|| (filt.element >= 0 && filt.element < 32
									&& (ctx->extra_elements_mask & (1u << filt.element)) != 0u)));
			if (!el_ok) {
				return false;
			}
		}
		if (filt.has_kind) {
			if (ctx == nullptr || ctx->kind != filt.kind) {
				return false;
			}
		}
		if (filt.has_status) {
			if (ctx == nullptr || ctx->status_hash == 0ULL || ctx->status_hash != filt.status_hash) {
				return false;
			}
		}
		if (filt.has_art_id) {
			if (ctx == nullptr || ctx->art_id_hash == 0ULL || ctx->art_id_hash != filt.art_id_hash) {
				return false;
			}
		}
		if (filt.has_source) {
			if (ctx == nullptr || ctx->source_hash == 0ULL || ctx->source_hash != filt.source_hash) {
				return false;
			}
		}
		if (filt.has_group) {
			if (ctx == nullptr || ctx->group_hash == 0ULL || ctx->group_hash != filt.group_hash) {
				return false;
			}
		}
		return true;
	}

	template <typename BatchVecT>
	static double count_batches(const BatchVecT &lst, int el) {
		double tot = 0.0;
		for (const auto &x : lst) {
			if (x.el == el) {
				tot += x.n;
			}
		}
		return tot;
	}

	template <typename SideT>
	static double count_buffs(const SideT &s, int el) {
		double tot = count_batches(s.buffs, el);
		if (s.p->has_alias) {
			for (const auto &x : s.buffs) {
				const auto &al = at_checked(s.p->alias, static_cast<size_t>(x.el));
				for (int el2 : al) {
					if (el2 == el) {
						tot += x.n;
						break;
					}
				}
			}
		}
		return tot;
	}

	static void prune_live_times(std::vector<int64_t> &times, int64_t t) {
		size_t dst = 0;
		for (size_t i = 0; i < times.size(); i++) {
			if (times[i] > t) {
				times[dst++] = times[i];
			}
		}
		times.resize(dst);
	}

	static double read_event_field(const Context *ev, EventFieldId fid) {
		if (ev == nullptr) {
			return 0.0;
		}
		switch (fid) {
			case EF_AMOUNT: return ev->amount;
			case EF_SHARE: return ev->share;
			case EF_OVERFLOW: return ev->overflow;
			case EF_COST: return ev->cost;
			case EF_HP_PAID_SHARE: return ev->hp_paid_share;
			case EF_CRIT: return ev->is_crit ? 1.0 : 0.0;
			case EF_STOPPED: return ev->stopped ? 1.0 : 0.0;
			case EF_EMITTED: return ev->emitted ? 1.0 : 0.0;
			case EF_STACKS: return ev->stacks;
			case EF_QI: return ev->qi;
			case EF_REKINDLED: return ev->rekindled;
			case EF_STANCE_WARD: return ev->stance_ward;
			case EF_TALISMAN_WARD: return ev->talisman_ward;
			case EF_SLOT: return ev->slot >= 0 ? static_cast<double>(ev->slot) : 0.0;
			case EF_IN_TURN: return ev->in_turn;
			case EF_MOVEMENT: return ev->movement;
			case EF_STEP: return ev->step;
			case EF_GRADE: return ev->grade;
			case EF_FAILED: return ev->failed;
			case EF_REFLECTED: return ev->reflected;
			case EF_STRIP: return ev->strip ? 1.0 : 0.0;
			default: return 0.0;
		}
	}

	// Matches EffectRunner.read() (effect_runner.gd:23-135).
	template <typename FightT, typename SideT>
	static double read(FightT &f, SideT &s, const ReadDef &r, const Context *ev) {
		if (r.side == 2) {
			switch (r.key) {
				case RK_TIME:
					return static_cast<double>(f.t) / 1000.0;
				case RK_TAG: {
					if (std::find(f.tags.begin(), f.tags.end(), r.tag_id) != f.tags.end()) {
						return 1.0;
					}
					for (const auto &gt : s.ground_tags) {
						if (gt.tag_id == r.tag_id && (gt.until_ms < 0 || gt.until_ms > f.t)) {
							return 1.0;
						}
					}
					return 0.0;
				}
				case RK_CYCLE:
					return static_cast<double>((f.t / f.k.pulse_ms) % r.window_ms);
				case RK_EVENT:
					return read_event_field(ev, r.event_field);
				default:
					return 0.0;
			}
		}
		SideT &x = (r.side == 0) ? s : f.foe_of(s);
		switch (r.key) {
			case RK_HP_SHARE: {
				double hp_sh = fmax_(0.0, x.hp) / x.hp_max;
				// 0.3 Dual-bar min(foe_hp_share, foe_soul_share) parity for Soul-bar canons (e.g. add-a-voice)
				if (r.side == 1 && (s.dealt_soul || s.p->has_soul_art)) {
					double soul_sh = fmin_(x.soul_bar_share, fmax_(0.0, 1.0 - x.ts_spent));
					return fmin_(hp_sh, soul_sh);
				}
				return hp_sh;
			}
			case RK_HP_MISSING_SHARE: {
				double hp_sh = fmax_(0.0, x.hp) / x.hp_max;
				if (r.side == 1 && (s.dealt_soul || s.p->has_soul_art)) {
					double soul_sh = fmin_(x.soul_bar_share, fmax_(0.0, 1.0 - x.ts_spent));
					return 1.0 - fmin_(hp_sh, soul_sh);
				}
				return 1.0 - hp_sh;
			}
			case RK_QI_SHARE:
				return x.qi / f.qi_max(x);
			case RK_QI_MISSING_SHARE:
				return 1.0 - x.qi / f.qi_max(x);
			case RK_BUFF: {
				double tot = count_buffs(x, r.el);
				// Sprint 3 C2 (Petrified Heartwood): count share of foe debuffs as own buffs with non-recursive guard
				if (!x.in_foe_debuff_read && f.has_mods(x) && f.may_mod(x, MK_FOE_DEBUFF_AS_OWN_BUFF)) {
					x.in_foe_debuff_read = true;
					Context bctx;
					bctx.element = r.el;
					bctx.has_element = true;
					bctx.kind = CK_BUFF;
					double share = fmax_(0.0, f.m(x, MK_FOE_DEBUFF_AS_OWN_BUFF, &bctx));
					if (share > 0.0) {
						SideT &foe_x = f.foe_of(x);
						double foe_deb = count_batches(foe_x.debuffs, r.el);
						if (x.p->has_alias) {
							for (int src_el = 0; src_el < f.k.nel; src_el++) {
								if (src_el == r.el) {
									continue;
								}
								const auto &al = at_checked(x.p->alias, static_cast<size_t>(src_el));
								for (int el2 : al) {
									if (el2 == r.el) {
										foe_deb += count_batches(foe_x.debuffs, src_el);
										break;
									}
								}
							}
						}
						if (foe_deb > 0.0) {
							tot += std::floor(share * foe_deb + 1e-9);
						}
					}
					x.in_foe_debuff_read = false;
				}
				return tot;
			}
			case RK_DEBUFF:
				return count_batches(x.debuffs, r.el);
			case RK_STATUS:
				return x.st(r.sid);
			case RK_COUNTER: {
				int ci = -1;
				if (r.side == 0 && r.own_counter_idx >= 0) {
					ci = r.own_counter_idx;
				} else {
					for (size_t i = 0; i < x.p->counter_defs.size(); i++) {
						if (x.p->counter_defs[i].id_hash == r.str_hash) {
							ci = static_cast<int>(i);
							break;
						}
					}
				}
				if (ci >= 0) {
					const CounterDef &cd = at_checked(x.p->counter_defs, static_cast<size_t>(ci));
					if (cd.each_for != 0.0) {
						auto &times = at_checked(x.counter_times, static_cast<size_t>(ci));
						prune_live_times(times, f.t);
						return static_cast<double>(times.size());
					}
					return at_checked(x.counters, static_cast<size_t>(ci));
				}
				for (const ExtraCounter &ec : x.extra_counters) {
					if (ec.id_hash == r.str_hash) {
						return ec.val;
					}
				}
				return 0.0;
			}
			case RK_LOST_LAST:
				return f.lost_last(x, r.lost_last_hp, r.window_ms);
			case RK_COMPOSED:
			case RK_COMPOSED_TIME:
			case RK_PRESSING:
			case RK_FOE_PRESSED:
			case RK_SINCE_ACT:
			case RK_FIELD_UP:
			case RK_BROKEN:
			case RK_WOUNDED:
				return f.reading(x, r.key);
			case RK_COUNTER_HOURS:
			case RK_COUNTER_THIS_HOUR:
				return f.charge_hours(x, r.side == 0 ? r.own_counter_idx : -1, r.str_hash,
						r.key == RK_COUNTER_THIS_HOUR);
			case RK_DISTINCT_STATUSES: {
				int n = 0;
				for (int i = 0; i < x.n_order; i++) {
					int sid = at_checked(x.order, static_cast<size_t>(i));
					if (at_checked(x.sts, static_cast<size_t>(sid)).present
							&& at_checked(x.sts, static_cast<size_t>(sid)).stacks > 0.0) {
						n++;
					}
				}
				uint32_t el_bits = 0u;
				int n_els = 0;
				for (const auto &d : x.debuffs) {
					uint32_t bit = 1u << static_cast<uint32_t>(d.el);
					if ((el_bits & bit) == 0u) {
						el_bits |= bit;
						n_els++;
					}
				}
				return static_cast<double>(n + n_els + f.counted_curses(s, x));
			}
			case RK_FIRED: {
				int tot = 0;
				for (int v : x.fired) {
					tot += v;
				}
				return static_cast<double>(tot);
			}
			case RK_CURSES: {
				int c = 0;
				for (int i = 0; i < x.n_order; i++) {
					int sid = at_checked(x.order, static_cast<size_t>(i));
					if (at_checked(x.sts, static_cast<size_t>(sid)).present
							&& at_checked(x.sts, static_cast<size_t>(sid)).stacks > 0.0
							&& at_checked(f.k.status, static_cast<size_t>(sid)).is_curse) {
						c++;
					}
				}
				return static_cast<double>(c + f.counted_curses(s, x));
			}
			case RK_CLEANSABLE:
				return static_cast<double>(f.cleansable_count(x));
			case RK_TECH_LAYER: {
				for (const auto &tl : x.p->tech_layers) {
					if (tl.id_hash == r.str_hash) {
						return tl.layer;
					}
				}
				return 0.0;
			}
			case RK_WARD_PAID:
				return x.ward_paid / f.qi_max(x);
			case RK_BODY_SHIELD_SHARE:
				return x.body_bar / x.hp_max;
			case RK_WARD_SHARE:
				return x.sward / x.hp_max;
			case RK_WARD_PEAK:
				return x.sward_peak / x.hp_max;
			case RK_WARD_OF_PEAK:
				return x.sward_peak > 0.0 ? x.sward / x.sward_peak : 0.0;
			case RK_BOSS:
				return x.p->boss ? 1.0 : 0.0;
			case RK_TAM_MA:
				return x.tam_ma;
			case RK_EVADE:
				return f.m(x, MK_NO_EVADE, nullptr) > 0.0 ? 0.0 : x.p->evade * 100.0 + f.m(x, MK_EVADE, nullptr);
			case RK_SINCE_HIT:
				return static_cast<double>(f.t - x.last_hit_t) / 1000.0;
			case RK_HP_MAX_LEAD:
				return fmax_(0.0, x.hp_max / f.foe_of(x).hp_max - 1.0);
			case RK_STATE_ANY:
				return x.n_active_states > 0 ? 1.0 : 0.0;
			case RK_STATE:
				return x.has_active_state_hash(r.str_hash) ? 1.0 : 0.0;
			case RK_BUFF_ELEMENTS: {
				uint32_t seen = 0u;
				int cnt = 0;
				for (const auto &d : x.buffs) {
					if (d.n > 0.0) {
						uint32_t bit = 1u << static_cast<uint32_t>(d.el);
						if ((seen & bit) == 0u) {
							seen |= bit;
							cnt++;
						}
					}
				}
				return static_cast<double>(cnt);
			}
			case RK_FIRED_WITHIN: {
				uint64_t seen_inline[32];
				int n_seen = 0;
				std::vector<uint64_t> seen_extra;
				for (const FireLogEntry &row : x.fire_log) {
					if (f.t - row.t > r.window_ms) {
						continue;
					}
					bool ok = false;
					switch (r.what) {
						case FW_ALL: ok = true; break;
						case FW_TAG: ok = row.has_tag(r.tag_id); break;
						case FW_GROUP: ok = row.group_hash == r.str_hash; break;
						case FW_ART: ok = row.art_id_hash == r.str_hash; break;
					}
					if (!ok) {
						continue;
					}
					bool dup = false;
					for (int i = 0; i < n_seen; i++) {
						if (seen_inline[i] == row.art_id_hash) {
							dup = true;
							break;
						}
					}
					if (!dup) {
						for (uint64_t h : seen_extra) {
							if (h == row.art_id_hash) {
								dup = true;
								break;
							}
						}
					}
					if (!dup) {
						if (n_seen < 32) {
							seen_inline[n_seen++] = row.art_id_hash;
						} else {
							seen_extra.push_back(row.art_id_hash);
						}
					}
				}
				return static_cast<double>(n_seen + static_cast<int>(seen_extra.size()));
			}
			case RK_SINCE: {
				int64_t last = -1;
				for (const FireLogEntry &row : x.fire_log) {
					if (row.art_id_hash == r.str_hash) {
						last = row.t;
					}
				}
				return last >= 0 ? static_cast<double>(f.t - last) / 1000.0 : 1e9;
			}
			case RK_STEP: {
				const auto &xarts = x.arts();
				for (size_t i = 0; i < xarts.size(); i++) {
					if (xarts[i].id_hash == r.str_hash) {
						return static_cast<double>(at_checked(x.step, i));
					}
				}
				return 0.0;
			}
			case RK_LAYER:
				return f.read_layer(x, r.layer_idx, ev);
			case RK_HAS_TAG: {
				if (r.tag_id == TAG_NONE) {
					return 0.0;
				}
				const auto &ftags = x.p->tags;
				return std::find(ftags.begin(), ftags.end(), r.tag_id) != ftags.end() ? 1.0 : 0.0;
			}
			case RK_LIFE: {
				for (const auto &kv : x.p->life) {
					if (kv.first == r.life_key) {
						return kv.second;
					}
				}
				return 0.0;
			}
			case RK_DIVINE_SENSE_LEAD: {
				SideT &foe_x = f.foe_of(x);
				double own_ds = x.p->divine_sense * (1.0 - x.ts_spent);
				double foe_ds = foe_x.p->divine_sense * (1.0 - foe_x.ts_spent);
				return foe_ds > 0.0 ? (own_ds / foe_ds - 1.0) : (own_ds > 0.0 ? 1e9 : 0.0);
			}
			case RK_WEAPON_COUNT:
				return static_cast<double>(x.p->weapon_count);
			case RK_SWORD_COUNT:
				return static_cast<double>(x.p->sword_count);
			case RK_ACTIVE_ART_COUNT: {
				const auto &xarts = x.arts();
				int cnt = 0;
				for (size_t i = 0; i < xarts.size(); i++) {
					if (i < x.art_removed.size() && x.art_removed[i] != 0) {
						continue;
					}
					if (!xarts[i].is_common_rolled) {
						cnt++;
					}
				}
				return static_cast<double>(cnt);
			}
			case RK_ART_SPEED_DEFICIT: {
				if (x.in_art_speed_deficit_read) {
					return 0.0;
				}
				x.in_art_speed_deficit_read = true;
				double spd_pct = x.p->art_speed_pct + (f.has_mods(x) ? f.m(x, MK_ART_SPEED, nullptr) : 0.0)
						+ f.speed_buff_pct(x) - f.status_art_speed_down(x) * 100.0;
				x.in_art_speed_deficit_read = false;
				return fmin_(0.40, fmax_(0.0, -spd_pct / 100.0));
			}
			case RK_OVERCAP_RES: {
				if (x.in_overcap_res_read) {
					return 0.0;
				}
				x.in_overcap_res_read = true;
				double ov_r = f.overcap_res(x, r.dt);
				x.in_overcap_res_read = false;
				return ov_r;
			}
			case RK_QI_MAX_BONUS_PCT:
				return fmin_(1.50, fmax_(0.0, x.p->qi_max_bonus_pct + f.qi_max_buff_share(x)));
			case RK_INCOMPLETE_SETS: {
				int inc = x.p->incomplete_sets;
				return static_cast<double>(inc < 0 ? 0 : (inc > 3 ? 3 : inc));
			}
			case RK_UNTAUGHT_VARIANT:
				return x.p->untaught_variant_elem >= 0 ? 1.0 : 0.0;
			default:
				return 0.0;
		}
	}

	template <typename FightT, typename SideT>
	static bool holds_one(FightT &f, SideT &s, const CondDef &c, const Context *ev) {
		if (c.is_any) {
			for (const CondDef &x : c.any) {
				if (holds_one(f, s, x, ev)) {
					return true;
				}
			}
			return false;
		}
		double v = read(f, s, c.read, ev);
		switch (c.op) {
			case OP_LE: return v <= c.value;
			case OP_GE: return v >= c.value;
			case OP_LT: return v < c.value;
			case OP_GT: return v > c.value;
			case OP_NE: return v != c.value;
			case OP_EQ:
			default:
				return v == c.value;
		}
	}

	// Matches EffectRunner.holds() (effect_runner.gd:165-191).
	template <typename FightT, typename SideT>
	static bool holds(FightT &f, SideT &s, const std::vector<CondDef> &conds, const Context *ev) {
		for (const CondDef &c : conds) {
			if (!holds_one(f, s, c, ev)) {
				return false;
			}
		}
		return true;
	}

	// Matches EffectRunner.scale() (effect_runner.gd:195-203).
	template <typename FightT, typename SideT>
	static double scale(FightT &f, SideT &s, const EffectDef &e, const Context *ev) {
		if (!e.has_scale) {
			return 1.0;
		}
		double n = read(f, s, e.scale.read, ev) / e.scale.per;
		if (e.scale.do_floor) {
			n = std::floor(n + 1e-9);
		}
		if (e.scale.has_cap) {
			n = fmin_(n, e.scale.cap);
		}
		return fmax_(0.0, n);
	}

	// Matches EffectRunner.mod() (effect_runner.gd:208-240) with exact fold order:
	// always-on entries in Effect/action order -> temp_mods in append order -> stance mods -> banked in bank order.
	template <typename FightT, typename SideT>
	static double mod(FightT &f, SideT &s, ModKeyId key, const Context *ctx) {
		const auto &always = at_checked(s.p->always_by_key, static_cast<size_t>(key));
		if (always.empty() && s.temp_mods.empty() && s.banked.empty() && s.state_idx < 0) {
			return 0.0;
		}
		bool suppress_cond_l5 = (key == MK_L5 && f.may_mod(s, MK_NO_CONDITIONAL_L5)
				&& mod(f, s, MK_NO_CONDITIONAL_L5, nullptr) > 0.0);
		bool disable_full_set = (key != MK_DISABLE_FULL_SET && s.p->has_full_set_bonus
				&& f.may_mod(s, MK_DISABLE_FULL_SET) && mod(f, s, MK_DISABLE_FULL_SET, nullptr) > 0.0);
		double tot = 0.0;
		if (!always.empty()) {
			const ModSplitMeta &sp = at_checked(s.p->always_splits, static_cast<size_t>(key));
			if (!disable_full_set && sp.all_unfiltered_fixed) {
				tot = sp.unfiltered_sum;
			} else if (!disable_full_set && ctx == nullptr && sp.all_fixed) {
				tot = sp.null_ctx_sum;
			} else {
				const size_t nf = static_cast<size_t>(sp.n_fixed);
				for (size_t i = 0; i < nf; i++) {
					const AlwaysModEntry &entry = always[i];
					const EffectDef &e = at_checked(s.p->effects, entry.eff_idx);
					if (disable_full_set && e.is_full_set_bonus) {
						continue;
					}
					const ActionDef &a = at_checked(e.actions, entry.act_idx);
					if (matches(f.k, a.mod_filt, ctx)) {
						tot += entry.val * 1.0;
					}
				}
				if (!suppress_cond_l5) {
					const bool skip_cheap_emp = (ctx != nullptr && ctx->is_cheap_rolled && s.has_non_rolled_payoff);
					for (size_t i = nf; i < always.size(); i++) {
						const AlwaysModEntry &entry = always[i];
						const EffectDef &e = at_checked(s.p->effects, entry.eff_idx);
						if (disable_full_set && e.is_full_set_bonus) {
							continue;
						}
						if (skip_cheap_emp && is_cheap_rolled_empower_mod_effect(e.id_hash)) {
							continue;
						}
						if (!e.conds.empty() && !holds(f, s, e.conds, nullptr)) {
							continue;
						}
						double n = e.has_scale ? scale(f, s, e, nullptr) : 1.0;
						const ActionDef &a = at_checked(e.actions, entry.act_idx);
						if (matches(f.k, a.mod_filt, ctx)) {
							tot += entry.val * n;
						}
					}
				}
			}
		}
		if (!suppress_cond_l5 && !s.temp_mods.empty()) {
			for (const TempMod &tm : s.temp_mods) {
				if (tm.key == key && tm.until > f.t && matches(f.k, tm.filt, ctx)) {
					tot += tm.v;
				}
			}
		}
		if (s.n_active_states > 0) {
			const uint64_t bit = uint64_t(1) << (static_cast<int>(key) & 63);
			const int w = static_cast<int>(key) >> 6;
			for (int si = 0; si < s.n_active_states; si++) {
				const int st_idx = s.active_states[si];
				if (st_idx < 0) {
					continue;
				}
				const StateDef &sd = at_checked(s.p->states, static_cast<size_t>(st_idx));
				if ((sd.mod_mask[w] & bit) != 0ULL) {
					for (const ModKV &kv : sd.mods) {
						if (kv.key == key) {
							double v = kv.val;
							// Unmoved Stance: a stance's speed penalties do not apply
							if (!(v < 0.0 && (key == MK_ART_SPEED || key == MK_BASIC_SPEED)
									&& f.m(s, MK_UNMOVED, nullptr) > 0.0)) {
								tot += v;
							}
							break;
						}
					}
				}
			}
		}
		if (!suppress_cond_l5 && !s.banked.empty()) {
			const uint64_t bit = uint64_t(1) << (static_cast<int>(key) & 63);
			const int w = static_cast<int>(key) >> 6;
			for (const Banked &x : s.banked) {
				const EffectDef &e = at_checked(s.p->effects, x.eff_idx);
				if ((e.bank_mod_mask[w] & bit) == 0ULL) {
					continue;
				}
				for (const ActionDef &a : e.actions) {
					if (a.verb != V_MOD) {
						continue;
					}
					for (const ModKV &kv : a.mod_entries) {
						if (kv.key == key) {
							if (matches(f.k, a.mod_filt, ctx)) {
								tot += kv.val * x.n;
							}
							break;
						}
					}
				}
			}
		}
		return tot;
	}

	// Matches EffectRunner.allowed() (effect_runner.gd:427-441).
	template <typename FightT, typename SideT>
	static bool allowed(const FightT &f, SideT &s, const EffectDef &e) {
		const EffectLimitState &st = at_checked(s.eff_state, e.eff_state_idx);
		if (e.per_fight >= 0 && st.fight >= e.per_fight) {
			return false;
		}
		if (e.per_pulse >= 0 && st.pulse >= e.per_pulse) {
			if (f.track_telemetry) {
				s.clipped[e.id] += 1;
			}
			return false;
		}
		if (e.per_firing >= 0 && st.firing >= e.per_firing) {
			return false;
		}
		if (f.t < st.next_ms) {
			return false;
		}
		return true;
	}

	// Matches EffectRunner.mark() (effect_runner.gd:445-451).
	template <typename FightT, typename SideT>
	static void mark(FightT &f, SideT &s, const EffectDef &e) {
#ifdef FC_PROBE_ENABLED
		if (f.record_replay) {
			f.on_replay_mark(s, e);
		}
#endif
		EffectLimitState &st = at_checked(s.eff_state, e.eff_state_idx);
		st.fight += 1;
		st.pulse += 1;
		st.firing += 1;
		if (e.cooldown >= 0.0) {
			st.next_ms = f.t + ms(e.cooldown);
		}
	}

	// Matches EffectRunner.bank() (effect_runner.gd:456-471) and engine.py bank().
	// Note: intentionally checks allowed() and holds() without e.filter, matching both engines.
	template <typename FightT, typename SideT>
	static void bank(FightT &f, SideT &s, uint32_t eff_idx, const EffectDef &e, const Context &ev) {
		if (!allowed(f, s, e) || (!e.conds.empty() && !holds(f, s, e.conds, &ev))) {
			return;
		}
		mark(f, s, e);
		double n = scale(f, s, e, &ev);
		if (f.log_enabled) {
			f.log_effect(LK_BANK, s, e.id, { n });
		}
		s.mods_ver += 1;
		for (Banked &x : s.banked) {
			if (x.eff_idx == eff_idx) {
				x.n = e.held_cap < 0.0 ? n : fmin_(e.held_cap, x.n + n);
				return;
			}
		}
		Banked b;
		b.eff_idx = eff_idx;
		b.n = e.held_cap < 0.0 ? n : fmin_(e.held_cap, n);
		s.banked.push_back(b);
	}

	// Matches EffectRunner.spend_banked() (effect_runner.gd:476-494):
	// indexed while loop over live s.banked so payloads banked during spend are also seen.
	template <typename FightT, typename SideT>
	static void spend_banked(FightT &f, SideT &s, EventId ev_id, const Context &ev) {
		if (s.banked.empty()) {
			return;
		}
		std::vector<Banked> keep;
		keep.reserve(s.banked.size());
		size_t i = 0;
		while (i < s.banked.size()) {
			Banked x = s.banked[i]; // copy by value before run() may push_back into s.banked
			const EffectDef &e = at_checked(s.p->effects, x.eff_idx);
			if (e.held_until == ev_id) {
				run(f, s, e, e.actions, x.n, ev, true);
			} else {
				keep.push_back(x);
			}
			i += 1;
		}
		s.banked = std::move(keep);
		s.mods_ver += 1;
	}

	// Hard C++ stack-safety ceiling for pathological recursive event cycles (e.g. mirrored ward_absorbed ->
	// return_damage -> defend -> ward_absorbed, which hits GDScript's 1024-frame stack overflow). Normal fights
	// stay well below k.trig_depth (~2), so this guard never triggers on non-cyclic graphs.
	static constexpr int MAX_EFFECT_DEPTH = 64;

	// Matches EffectRunner.fire() (effect_runner.gd:393-423):
	// held -> bank; else filter -> allowed -> holds -> chance -> scale -> scale_per_pulse -> mark -> log -> depth/run.
	template <typename FightT, typename SideT>
	static void fire(FightT &f, SideT &s, EventId ev_id, const Context &ev) {
		if (f.depth >= MAX_EFFECT_DEPTH) {
			return;
		}
#ifdef FC_PROBE_ENABLED
		if (f.record_events) {
			f.on_probe_event(s, ev_id, ev);
		}
		if (f.record_replay) {
			f.on_replay_event_push(s, ev_id, ev);
		}
#endif
		f.ev_count += 1;
		const auto &listeners = at_checked(s.p->listeners, static_cast<size_t>(ev_id));
		const bool is_down = (ev_id == EV_DOWN);
		for (uint32_t eff_idx : listeners) {
			const EffectDef &e = at_checked(s.p->effects, eff_idx);
			if (is_down && e.is_down_special) {
				continue;
			}
			// Sprint 3 C5: MK_DISABLE_FULL_SET suppresses set:<id>:full effects
			if (e.is_full_set_bonus && f.may_mod(s, MK_DISABLE_FULL_SET) && f.m(s, MK_DISABLE_FULL_SET, nullptr) > 0.0) {
				continue;
			}
			// 0.2 Counter-safe rolled common weapons & 0.4 cheap-rolled empower charge protection
			if (ev.is_common_rolled && is_counter_safe_exempt_effect(e.id_hash)) {
				continue;
			}
			// Sprint 3 C7 (Unbroken Cadence): MK_PROTECT_COUNTER shields musical sequence counters from cross-[song] resets
			if (ev_id == EV_ART_FIRED && f.may_mod(s, MK_PROTECT_COUNTER)
					&& is_musical_sequence_reset_effect(e.id_hash)
					&& f.m(s, MK_PROTECT_COUNTER, &ev) > 0.0) {
				continue;
			}
			if (ev.is_cheap_rolled && s.has_non_rolled_payoff && is_cheap_rolled_empower_spend_effect(e.id_hash)) {
				continue;
			}
			if (e.held) {
				bank(f, s, eff_idx, e, ev);
				continue;
			}
			if (e.filter.has_any && !matches(f.k, e.filter, &ev)) {
				continue;
			}
			if (!allowed(f, s, e)) {
				continue;
			}
			if (!e.conds.empty() && !holds(f, s, e.conds, &ev)) {
				continue;
			}
			if (e.chance < 1.0 && static_cast<double>(f.rng.randf()) >= e.chance) {
				continue;
			}
			double n_fire = !e.has_scale ? 1.0 : scale(f, s, e, &ev);
			if (e.scale_per_pulse >= 0.0) {
				double used = at_checked(s.eff_pulse_n, e.eff_state_idx);
				n_fire = fmin_(n_fire, e.scale_per_pulse - used);
				if (n_fire <= 0.0) {
					continue;
				}
				at_checked(s.eff_pulse_n, e.eff_state_idx) = used + n_fire;
			}
			mark(f, s, e);
			if (f.log_enabled) {
				f.log_effect(LK_EFFECT, s, e.id, {});
			}
			f.depth += 1;
			run(f, s, e, e.actions, n_fire, ev, false);
			f.depth -= 1;
		}
#ifdef FC_PROBE_ENABLED
		if (f.record_replay) {
			f.on_replay_event_pop();
		}
#endif
	}

	// Matches EffectRunner.run() (effect_runner.gd:497-691, 900-901) for all Slice 2 verbs.
	template <typename FightT, typename SideT>
	static void run(FightT &f, SideT &s, const EffectDef &e, const std::vector<ActionDef> &actions, double n,
			const Context &ev, bool skip_mod = false) {
		f.ev_count += 1;
		if (f.track_telemetry) {
			s.effect_counts[e.id] += 1;
		}
		SideT &o = f.foe_of(s);
		const auto &k = f.k;
		for (const ActionDef &a : actions) {
			if (skip_mod && a.verb == V_MOD) {
				continue;
			}
			switch (a.verb) {
				case V_MOD: {
					if (a.has_next_art_cost && e.on != EV_ALWAYS) {
						s.next_cost.push_back(NextCostEntry{ a.next_art_cost, a.next_cost_filt });
					}
					if (e.on != EV_ALWAYS) {
						s.mods_ver += 1;
						if (!a.mod_stack) {
							s.temp_mods.erase(std::remove_if(s.temp_mods.begin(), s.temp_mods.end(),
													  [&](const TempMod &tm) { return tm.eid_hash == e.id_hash; }),
									s.temp_mods.end());
						}
						if (a.has_soul_reflect) {
							int64_t until_s = a.mod_dur != 0.0 ? f.t + ms(a.mod_dur) : SOUL_CHARGE_FIGHT;
							int cnt_s = static_cast<int>(std::round(a.soul_reflect * n));
							for (int i = 0; i < cnt_s; i++) {
								s.soul_charges.push_back(until_s);
							}
						}
						if (a.has_curse_reflect) {
							int64_t until_c = a.mod_dur != 0.0 ? f.t + ms(a.mod_dur) : SOUL_CHARGE_FIGHT;
							int cnt_c = static_cast<int>(std::round(a.curse_reflect * n));
							for (int i = 0; i < cnt_c; i++) {
								s.curse_charges.push_back(until_c);
							}
						}
						int64_t until = a.mod_dur != 0.0 ? f.t + ms(a.mod_dur) : f.t + 1;
						for (const ModKV &kv : a.mod_entries) {
							if (kv.key == MK_NEXT_ART_COST || kv.key == MK_SOUL_REFLECT || kv.key == MK_CURSE_REFLECT) {
								continue;
							}
							TempMod tm;
							tm.key = kv.key;
							tm.v = kv.val * n;
							tm.until = until;
							tm.filt = a.temp_mod_filt;
							tm.eid_hash = e.id_hash;
							s.temp_mods.push_back(std::move(tm));
						}
					}
					break;
				}
				case V_GAIN_QI: {
					double base_q = a.of_amount ? ev.amount : f.qi_max(s);
					double amt_q = a.share * base_q * n;
					double q_cap = f.qi_use(s);
					double room = fmax_(0.0, q_cap - s.qi);
					s.qi = fmin_(q_cap, s.qi + amt_q);
					// Sprint 3 E1/C11/C12: emit EV_OVERFLOW on Qi gain exceeding max usable Qi
					if (amt_q > room && f.listens(s, EV_OVERFLOW)) {
						double ov_q = amt_q - room;
						Context oev;
						oev.amount = ov_q;
						oev.share = ov_q / f.qi_max(s);
						f.fire_event(s, EV_OVERFLOW, oev);
					}
					break;
				}
				case V_HEAL: {
					double base_h = a.of_amount ? ev.amount : s.hp_max;
					double amt_h = a.share * base_h * n;
					if (a.body_shield) {
						double add_b = amt_h * f.shield_hold(s);
						s.body_bar += add_b;
						if (add_b > 0.0) {
							s.has_body_shield = true;
						}
					} else {
						f.heal(s, amt_h, "", a.ignore_taken);
					}
					break;
				}
				case V_FREE_HIT: {
					if (s.trig_count >= k.trig_cap) {
						if (f.track_telemetry) {
							s.clipped["trig_cap"] += 1;
						}
						continue;
					}
					double budget = k.trig_budget * fmax_(s.direct_dmg, k.trig_floor_u * s.u_att) - s.trig_dmg;
					if (budget <= 0.0) {
						if (f.track_telemetry) {
							s.clipped["trig_budget"] += 1;
						}
						continue;
					}
					s.trig_count += 1;
					double before = o.hp;
					int dt = a.dtype;
					if (a.dtype_same) {
						dt = (ev.dtype >= 0 && ev.dtype < k.ndt) ? ev.dtype : k.dt_phys;
					}
					f.hit(s, o, a.c * n, dt, nullptr, HK_TRIGGER, true, nullptr, a.pass_shields);
					double over = (before - o.hp) - budget;
					if (over > 0.0 && !a.outside_budget) {
						o.hp += over;
						s.dealt -= over;
						s.trig_dmg -= over;
						if (f.track_telemetry) {
							s.clipped["trig_budget"] += 1;
						}
					}
					break;
				}
				case V_STACKS: {
					SideT &tgt = a.side_foe ? o : s;
					double dur_s = a.has_dur ? a.dur : -1.0;
					bool is_buff = a.has_kind ? a.kind_is_buff : (&tgt == &s);
					bool from_comp = (ev.kind == CK_COMPANION) || a.is_companion;
					f.add_stacks(s, tgt, a.el, a.n * n, dur_s, is_buff, a.mark_tag, from_comp);
					break;
				}
				case V_STATUS: {
					StatusSpec spec = a.status_spec;
					spec.stacks = a.status_spec.stacks * n;
					SideT &tgt = a.side_foe ? o : s;
					f.apply_status(s, tgt, spec, false);
					break;
				}
				case V_CLEANSE: {
					bool by_status = a.cleanse_sid >= 0;
					bool by_curses = a.cleanse_curses != 0.0;
					if (by_status || by_curses) {
						int gone[MAXST];
						int n_gone = 0;
						for (int i = 0; i < s.n_order; i++) {
							int sid = at_checked(s.order, static_cast<size_t>(i));
							const auto &stt = at_checked(s.sts, static_cast<size_t>(sid));
							if (!stt.present || stt.fast) {
								continue;
							}
							if ((by_status && sid == a.cleanse_sid)
									|| (by_curses && at_checked(k.status, static_cast<size_t>(sid)).is_curse)) {
								gone[n_gone++] = sid;
							}
						}
						if (by_curses) {
							int limit = static_cast<int>(a.cleanse_curses * n);
							if (limit < 0) {
								limit = 0;
							}
							if (limit < n_gone) {
								n_gone = limit;
							}
						}
						int removed_cnt = 0;
						for (int i = 0; i < n_gone; i++) {
							int gsid = gone[i];
							double cr = f.status_cleanse_resist(s, gsid);
							bool resisted = (cr >= 1.0 - 1e-9)
									|| (cr > 0.0 && static_cast<double>(f.rng.randf()) < cr);
							if (!resisted) {
								f.erase_status_no_lockout(s, gsid);
								removed_cnt++;
							}
						}
						if (removed_cnt > 0) {
							Context cev;
							cev.amount = static_cast<double>(removed_cnt);
							fire(f, o, EV_CLEANSED, cev);
						}
					} else {
						f.cleanse(s, static_cast<int>(a.n * n), a.el);
					}
					break;
				}
				case V_REFUND: {
					s.qi = fmin_(f.qi_use(s), s.qi + fmin_(1.0, a.share * n) * ev.cost);
					break;
				}
				case V_BURN_QI: {
					double base_b = a.of_amount ? ev.amount : f.qi_max(o);
					double amt_b = a.share * base_b * n;
					double burned_b = fmin_(o.qi, fmax_(0.0, amt_b));
					o.qi = fmax_(0.0, o.qi - amt_b);
					if (a.to_self != 0.0 && burned_b > 0.0) {
						double got_b = burned_b * a.to_self;
						s.qi = fmin_(f.qi_use(s), s.qi + got_b);
						Context qev;
						qev.amount = got_b;
						fire(f, s, EV_QI_DRAINED, qev);
					}
					break;
				}
				case V_SHIELD: {
					if (a.has_refill) {
						double cap_b = s.p->body_shield * s.hp_max * f.shield_hold(s);
						if (s.body_bar < cap_b) {
							s.body_bar = fmin_(cap_b, s.body_bar + a.refill * cap_b * n);
						}
					} else {
						s.body_bar += a.body * s.hp_max * n * f.shield_hold(s);
					}
					if (s.body_bar > 0.0) {
						s.has_body_shield = true;
					}
					break;
				}
				case V_SELF_HIT: {
					f.hit(o, s, a.c * n, a.dtype, nullptr, HK_TRIGGER, true, nullptr, false);
					break;
				}
				case V_EMIT: {
					if (f.depth <= k.trig_depth) {
						Context ev2 = ev;
						ev2.emitted = true;
						fire(f, s, a.emit_event, ev2);
					}
					break;
				}
				case V_COUNTER: {
					// Sprint 3 C7: MK_PROTECT_COUNTER blocks cross-[song] sequence counter resets to 0
					if (!a.side_foe && a.has_set && a.set_val == 0.0 && e.on == EV_ART_FIRED
							&& (e.filter.has_not_art_id || is_musical_sequence_reset_effect(e.id_hash))
							&& f.may_mod(s, MK_PROTECT_COUNTER)) {
						static const uint64_t kRemnantMovementHash = fnv1a_64("remnant_movement");
						static const uint64_t kShaoMovementHash = fnv1a_64("shao_movement");
						if ((a.cid_hash == kRemnantMovementHash || a.cid_hash == kShaoMovementHash)
								&& f.m(s, MK_PROTECT_COUNTER, &ev) > 0.0) {
							break;
						}
					}
					SideT &tgt_c = a.side_foe ? o : s;
					auto apply_one = [&](int ci_idx) {
						const CounterDef &cdef = at_checked(tgt_c.p->counter_defs, static_cast<size_t>(ci_idx));
						if (cdef.each_for != 0.0) {
							auto &times = at_checked(tgt_c.counter_times, static_cast<size_t>(ci_idx));
							prune_live_times(times, f.t);
							std::sort(times.begin(), times.end());
							int kk = a.has_set
									? (static_cast<int>(a.set_val) - static_cast<int>(times.size()))
									: static_cast<int>(a.add_val * n);
							if (kk < 0) {
								size_t drop = std::min(times.size(), static_cast<size_t>(-kk));
								times.erase(times.begin(), times.begin() + static_cast<std::ptrdiff_t>(drop));
							} else {
								int64_t end_t = f.t + ms(cdef.each_for);
								for (int i = 0; i < kk; i++) {
									times.push_back(end_t);
								}
							}
							std::sort(times.begin(), times.end());
							if (cdef.has_cap && cdef.cap_int > 0
									&& times.size() > static_cast<size_t>(cdef.cap_int)) {
								size_t drop = times.size() - static_cast<size_t>(cdef.cap_int);
								times.erase(times.begin(), times.begin() + static_cast<std::ptrdiff_t>(drop));
							}
						} else {
							double &cur = at_checked(tgt_c.counters, static_cast<size_t>(ci_idx));
							double v = cur + a.add_val * n;
							if (a.has_set) {
								v = a.set_val;
							}
							cur = fmax_(0.0, cdef.has_cap ? fmin_(cdef.cap, v) : v);
						}
					};
					if (a.by_growing) {
						for (size_t i = 0; i < tgt_c.p->counter_defs.size(); i++) {
							if (tgt_c.p->counter_defs[i].growing) {
								apply_one(static_cast<int>(i));
							}
						}
						break;
					}
					int ci = -1;
					if (!a.side_foe && a.own_counter_idx >= 0) {
						ci = a.own_counter_idx;
					} else {
						for (size_t i = 0; i < tgt_c.p->counter_defs.size(); i++) {
							if (tgt_c.p->counter_defs[i].id_hash == a.cid_hash) {
								ci = static_cast<int>(i);
								break;
							}
						}
					}
					if (ci >= 0) {
						apply_one(ci);
					} else {
						// Plain counter on foe (not defined in foe's counter_def)
						ExtraCounter *found = nullptr;
						for (ExtraCounter &ec : tgt_c.extra_counters) {
							if (ec.id_hash == a.cid_hash) {
								found = &ec;
								break;
							}
						}
						if (found == nullptr) {
							tgt_c.extra_counters.push_back(ExtraCounter{ a.cid_hash, 0.0 });
							found = &tgt_c.extra_counters.back();
						}
						double v = found->val + a.add_val * n;
						if (a.has_set) {
							v = a.set_val;
						}
						found->val = fmax_(0.0, v);
					}
					break;
				}
				case V_BANK:
				case V_CULL:
				case V_REFUSE_DOWN:
				case V_LAST_ACT:
				case V_LAST_ACT_WINDOW:
					break;
				case V_TIMER: {
					SideT &tgt_t = a.side_foe ? o : s;
					double by = a.by * n;
					if (&tgt_t == &o && by > 0.0 && f.m(o, MK_DELAY_IMMUNE, nullptr) > 0.0) {
						continue;
					}
					if (&tgt_t == &o) {
						size_t dst = 0;
						for (size_t i = 0; i < o.delays.size(); i++) {
							if (f.t - o.delays[i] < k.delay_window_ms) {
								o.delays[dst++] = o.delays[i];
							}
						}
						o.delays.resize(dst);
						double tr_m = f.m(o, MK_TIMER_RESIST, nullptr);
						by = by * std::pow(k.delay_falloff, static_cast<double>(o.delays.size()))
								* (1.0 - (o.p->timer_resist + tr_m) / 100.0);
						o.delays.push_back(f.t);
					}
					size_t n_arts = tgt_t.ready.size();
					if (n_arts == 0) {
						break;
					}
					int64_t delta_ms = ms(by);
					int64_t floor_t = (by < 0.0) ? ((&tgt_t == &s) ? (f.t + k.cooldown_min_ms) : int64_t(0)) : int64_t(0);
					if (a.timer_which == TW_LONGEST) {
						size_t best = n_arts;
						for (size_t i = 0; i < n_arts; i++) {
							if (i < tgt_t.art_removed.size() && tgt_t.art_removed[i] != 0) {
								continue;
							}
							if (best == n_arts || tgt_t.ready[i] > tgt_t.ready[best]) {
								best = i;
							}
						}
						if (best < n_arts) {
							tgt_t.ready[best] = std::max(floor_t, tgt_t.ready[best] + delta_ms);
						}
					} else if (a.timer_which == TW_NEXT) {
						size_t first = n_arts;
						for (size_t i = 0; i < n_arts; i++) {
							if (i < tgt_t.art_removed.size() && tgt_t.art_removed[i] != 0) {
								continue;
							}
							if (first == n_arts || tgt_t.ready[i] < tgt_t.ready[first]) {
								first = i;
							}
						}
						if (first < n_arts) {
							tgt_t.ready[first] = std::max(floor_t, tgt_t.ready[first] + delta_ms);
						}
					} else {
						for (size_t i = 0; i < n_arts; i++) {
							if (i < tgt_t.art_removed.size() && tgt_t.art_removed[i] != 0) {
								continue;
							}
							if (a.timer_which == TW_OTHERS && &tgt_t == &s && ev.slot == static_cast<int>(i)) {
								continue;
							}
							tgt_t.ready[i] = std::max(floor_t, tgt_t.ready[i] + delta_ms);
						}
					}
					break;
				}
				case V_STATE: {
					s.enter_state(a.state_idx, a.state_toggle, f.t);
					break;
				}
				case V_SUMMON: {
					double base_cd = a.has_cd ? a.cd : k.basic_cooldown;
					double cs = fmax_(0.01, 1.0 + f.m(s, MK_COMPANION_SPEED, nullptr) / 100.0);
					int64_t cd_ms = ms(fmax_(k.cooldown_min, base_cd / cs));
					SummonState sm;
					sm.id = s.next_summon_id++;
					sm.c = (a.has_c ? a.c : k.summon_c) * n;
					sm.dtype = a.dtype;
					sm.cd_ms = cd_ms;
					sm.next_ms = f.t + cd_ms;
					sm.until_ms = f.t + ms(a.has_dur ? a.dur : k.summon_for);
					sm.base_cd = base_cd;
					s.summons.push_back(sm);
					break;
				}
				case V_FIRE_ART: {
					if (f.depth > k.trig_depth) {
						continue;
					}
					int ai = -1;
					const auto &arts = s.arts();
					if (a.fire_art_which == FA_LONGEST) {
						for (size_t i = 0; i < arts.size(); i++) {
							if (i < s.art_removed.size() && s.art_removed[i] != 0) {
								continue;
							}
							const auto &x = arts[i];
							if (x.c != 0.0 && x.soul_pct == 0.0 && at_checked(s.art_stock, i) != 0
									&& (ai < 0 || x.cd > arts[static_cast<size_t>(ai)].cd)) {
								ai = static_cast<int>(i);
							}
						}
					} else if (a.fire_art_which == FA_LAST_ELEM) {
						for (size_t ri = s.fire_log.size(); ri > 0; ri--) {
							uint64_t nm_h = s.fire_log[ri - 1].art_id_hash;
							for (size_t i = 0; i < arts.size(); i++) {
								if (i < s.art_removed.size() && s.art_removed[i] != 0) {
									continue;
								}
								if (arts[i].id_hash == nm_h
										&& (arts[i].element == a.el
												|| (a.el >= 0 && a.el < 32
														&& (arts[i].extra_elements_mask & (1u << a.el)) != 0u))) {
									ai = static_cast<int>(i);
									break;
								}
							}
							if (ai >= 0) {
								break;
							}
						}
					} else if (a.fire_art_which == FA_LAST) {
						ai = s.last_art;
					} else {
						for (size_t i = 0; i < arts.size(); i++) {
							if (i < s.art_removed.size() && s.art_removed[i] != 0) {
								continue;
							}
							if (arts[i].id_hash == a.cid_hash) {
								ai = static_cast<int>(i);
								break;
							}
						}
					}
					auto has_non_rolled_dmg_art = [&]() -> bool {
						for (size_t i = 0; i < arts.size(); i++) {
							if (i < s.art_removed.size() && s.art_removed[i] != 0) {
								continue;
							}
							if (!arts[i].is_common_rolled && arts[i].c > 0.0 && arts[i].soul_pct == 0.0) {
								return true;
							}
						}
						return false;
					};
					auto fire_ink_reflection = [&]() {
						int refl_dt = (k.dt_force >= 0) ? k.dt_force
								: ((k.el_wood >= 0 && at_checked(k.elem_dt, static_cast<size_t>(k.el_wood)) >= 0)
												  ? at_checked(k.elem_dt, static_cast<size_t>(k.el_wood))
												  : k.dt_phys);
						f.hit(s, o, 0.65 * n, refl_dt, nullptr, HK_ART, false, nullptr, false);
					};
					if (ai < 0 || static_cast<size_t>(ai) >= arts.size()
							|| (static_cast<size_t>(ai) < s.art_removed.size() && s.art_removed[static_cast<size_t>(ai)] != 0)) {
						// 0.2 0-c_art echo fallback (e.g. cloud-in-the-pool on pure-painter builds)
						if (!has_non_rolled_dmg_art()) {
							fire_ink_reflection();
						}
						continue;
					}
					const auto fa_copy = arts[static_cast<size_t>(ai)];
					if (fa_copy.is_talisman && at_checked(s.art_stock, static_cast<size_t>(ai)) == 0) {
						continue;
					}
					if (fa_copy.c != 0.0 && fa_copy.soul_pct == 0.0) {
						if (fa_copy.is_talisman && at_checked(s.art_stock, static_cast<size_t>(ai)) > 0) {
							at_checked(s.art_stock, static_cast<size_t>(ai)) -= 1;
							at_checked(s.tal_extra_fired, static_cast<size_t>(ai)) += 1;
						}
						f.hit(s, o, fa_copy.c * a.share * n, fa_copy.dtype, &fa_copy, HK_ART, false, nullptr, false);
					} else if (!has_non_rolled_dmg_art()) {
						// 0.2 0-c_art echo fallback: utility/summon cast echoed as 0.65c ink-reflection spirit strike
						fire_ink_reflection();
					}
					break;
				}
				case V_CONSUME: {
					SideT &tgt_c = a.side_foe ? o : s;
					bool is_debuff = !a.kind_is_buff;
					auto &lst = is_debuff ? tgt_c.debuffs : tgt_c.buffs;
					FightT::sort_by_until(lst);
					double left = a.n;
					double got = 0.0;
					size_t i = 0;
					while (left > 0.0 && i < lst.size()) {
						auto &x = lst[i];
						if (x.el != a.el) {
							i++;
							continue;
						}
						double kk = fmin_(left, x.n);
						x.n -= kk;
						left -= kk;
						got += kk;
						if (x.n <= 0.0) {
							lst.erase(lst.begin() + static_cast<std::ptrdiff_t>(i));
						} else {
							i++;
						}
					}
					if (is_debuff) {
						f.touch_debuffs(tgt_c);
					} else {
						f.touch_buffs(tgt_c);
					}
					if (!a.then_actions.empty()) {
						run(f, s, e, a.then_actions, got / a.per, ev, false);
					}
					break;
				}
				case V_STRIP: {
					double left_s = static_cast<double>(static_cast<int>(a.n * n));
					int pile = a.el;
					if (pile < 0) {
						double best_n = -1.0;
						for (const auto &x : o.buffs) {
							double cnt = count_buffs(o, x.el);
							if (cnt > best_n) {
								best_n = cnt;
								pile = x.el;
							}
						}
					}
					FightT::sort_by_until(o.buffs);
					double taken = 0.0;
					if (pile >= 0) {
						size_t i = 0;
						while (left_s > 0.0 && i < o.buffs.size()) {
							auto &x = o.buffs[i];
							if (x.el != pile) {
								i++;
								continue;
							}
							double ks = fmin_(left_s, x.n);
							x.n -= ks;
							left_s -= ks;
							taken += ks;
							if (a.steal) {
								f.steal_batch(s, x, ks);
							}
							if (x.n <= 0.0) {
								o.buffs.erase(o.buffs.begin() + static_cast<std::ptrdiff_t>(i));
							} else {
								i++;
							}
						}
					}
					f.touch_buffs(o);
					if (taken != 0.0 && a.as_status) {
						Context sev;
						sev.element = pile;
						sev.has_element = true;
						sev.stacks = taken;
						sev.strip = true;
						fire(f, s, EV_STATUS_APPLIED, sev);
					}
					break;
				}
				case V_REFRESH: {
					SideT &tgt_r = a.side_foe ? o : s;
					auto &lst_r = a.kind_is_buff ? tgt_r.buffs : tgt_r.debuffs;
					int me_r = s.idx;
					int64_t least_r = 0;
					bool least_set = false;
					for (auto &x : lst_r) {
						if (x.src_idx != me_r || (a.el >= 0 && x.el != a.el)) {
							continue;
						}
						if (a.hold) {
							x.until = -1;
						} else if (a.has_at_least) {
							if (x.until != -1) {
								if (!least_set) {
									least_r = f.t + ms(a.at_least);
									least_set = true;
								}
								x.until = std::max(x.until, least_r);
							}
						} else if (x.length != -1 && x.until != -1) {
							x.until = f.t + x.length;
						}
					}
					break;
				}
				case V_PROTECT: {
					ProtectRule &pr = at_checked(s.protect, static_cast<size_t>(a.el));
					pr.active = true;
					pr.has_for_first = a.has_for_first;
					pr.for_first = a.for_first;
					pr.swap_buff = a.swap_buff;
					break;
				}
				case V_STORE_DAMAGE: {
					auto &inj = at_checked(o.sts, static_cast<size_t>(k.sid_internal_injury));
					if (!inj.present) {
						StatusSpec spec;
						spec.sid = k.sid_internal_injury;
						spec.has_every = true;
						spec.every = a.has_every ? a.every : k.injury_every;
						f.apply_status(s, o, spec, false);
					}
					inj.stored += a.share * ev.amount * n;
					break;
				}
				case V_RETURN_DAMAGE: {
					double amt_r = a.share * ev.amount * n;
					if (amt_r > 0.0) {
						Context rctx;
						rctx.dtype = a.dtype;
						rctx.kind = CK_TRIGGER;
						rctx.add_tag(k.tag_trigger);
						bool r_crit = false;
						if (f.has_mods(s) && f.may_mod(s, MK_TRIGGER_CAN_CRIT)
								&& f.m(s, MK_TRIGGER_CAN_CRIT, &rctx) > 0.0) {
							double ch = f.crit_chance(s, o, &rctx);
							if (f.m(s, MK_COUNTED_CRIT, nullptr) > 0.0) {
								s.crit_meter += static_cast<int64_t>(std::floor(fmax_(0.0, ch) * 1000.0 + 0.5));
								if (s.crit_meter >= 1000) {
									s.crit_meter -= 1000;
									r_crit = true;
								}
							} else {
								r_crit = static_cast<double>(f.rng.randf()) < ch;
							}
							if (f.m(s, MK_SURE_CRIT, &rctx) > 0.0) {
								r_crit = true;
							}
							if (r_crit) {
								rctx.is_crit = true;
								double cmult = s.p->crit_mult + f.m(s, MK_CRIT_MULT, &rctx) / 100.0
										+ f.critdmg_taken_debuff(o);
								amt_r *= cmult;
							}
						}
						double got_r = f.defend_ctx(s, o, amt_r, a.dtype, nullptr, rctx, false, false);
						s.dealt += got_r;
						if (r_crit && f.fx && f.depth < k.trig_depth) {
							Context cev = rctx;
							cev.amount = got_r;
							fire(f, s, EV_CRIT, cev);
						}
						if (f.log_enabled) {
							f.log_effect(LK_RETURN, s, "", { amt_r, got_r, o.hp, o.qi });
						}
					}
					break;
				}
				case V_WARD_GROW: {
					double nw = s.sward + a.share * n * (a.ward_of_hp ? s.hp_max : s.sward_peak);
					if (!a.ward_of_hp && !a.past_peak) {
						nw = fmin_(nw, fmax_(s.sward, s.sward_peak));
					}
					s.sward = fmax_(0.0, nw);
					s.sward_peak = fmax_(s.sward_peak, s.sward);
					break;
				}
				case V_RELEASE_WARD: {
					double left_w = s.sward;
					s.sward = 0.0;
					double kw = 0.0;
					if (a.el >= 0) {
						size_t dst = 0;
						for (size_t i = 0; i < o.debuffs.size(); i++) {
							if (o.debuffs[i].el == a.el) {
								kw += o.debuffs[i].n;
								// Option B: zero stacks BEFORE erasing so an in-progress pulse group never ticks erased stacks.
								o.debuffs[i].n = 0.0;
							} else {
								if (dst != i) {
									o.debuffs[dst] = o.debuffs[i];
								}
								dst++;
							}
						}
						o.debuffs.resize(dst);
						f.touch_debuffs(o);
					}
					double amt_w = left_w * (1.0 + a.more_per_stack * kw);
					if (amt_w > 0.0) {
						Context wctx;
						wctx.dtype = a.dtype;
						wctx.kind = CK_TRIGGER;
						wctx.add_tag(k.tag_trigger);
						bool w_crit = false;
						if (f.has_mods(s) && f.may_mod(s, MK_TRIGGER_CAN_CRIT)
								&& f.m(s, MK_TRIGGER_CAN_CRIT, &wctx) > 0.0) {
							double ch = f.crit_chance(s, o, &wctx);
							if (f.m(s, MK_COUNTED_CRIT, nullptr) > 0.0) {
								s.crit_meter += static_cast<int64_t>(std::floor(fmax_(0.0, ch) * 1000.0 + 0.5));
								if (s.crit_meter >= 1000) {
									s.crit_meter -= 1000;
									w_crit = true;
								}
							} else {
								w_crit = static_cast<double>(f.rng.randf()) < ch;
							}
							if (f.m(s, MK_SURE_CRIT, &wctx) > 0.0) {
								w_crit = true;
							}
							if (w_crit) {
								wctx.is_crit = true;
								double cmult = s.p->crit_mult + f.m(s, MK_CRIT_MULT, &wctx) / 100.0
										+ f.critdmg_taken_debuff(o);
								amt_w *= cmult;
							}
						}
						double got_w = f.defend_ctx(s, o, amt_w, a.dtype, nullptr, wctx, false, false);
						s.dealt += got_w;
						if (w_crit && f.fx && f.depth < k.trig_depth) {
							Context cev = wctx;
							cev.amount = got_w;
							fire(f, s, EV_CRIT, cev);
						}
					}
					break;
				}
				case V_DECOY: {
					s.decoys += static_cast<int>(std::round(a.n * n));
					break;
				}
				case V_MOVE_OWN_DEBUFFS: {
					f.move_own_debuffs(s, a.share);
					break;
				}
				case V_METER: {
					int mi = a.meter_idx;
					if (mi < 0) {
						for (size_t i = 0; i < s.p->meters.size(); i++) {
							if (s.p->meters[i].id_hash == a.cid_hash) {
								mi = static_cast<int>(i);
								break;
							}
						}
					}
					if (mi < 0 || static_cast<size_t>(mi) >= s.meters.size()) {
						continue;
					}
					const auto &md = at_checked(s.p->meters, static_cast<size_t>(mi));
					int64_t &mv = at_checked(s.meters, static_cast<size_t>(mi));
					mv += static_cast<int64_t>(std::floor(fmax_(0.0, md.p) * 1000.0 + 0.5));
					bool ok_m = mv >= 1000;
					if (ok_m) {
						mv -= 1000;
					}
					if (f.log_enabled) {
						f.log_effect(LK_METER, s, md.id, { ok_m ? 1.0 : 0.0, static_cast<double>(mv) });
					}
					run(f, s, e, ok_m ? a.then_actions : a.otherwise_actions, n, ev, false);
					break;
				}
				case V_BURN_PILL: {
					if (a.belt_pill_mode > 0) {
						if (s.belt_pill_used) {
							continue;
						}
						s.belt_pill_used = true;
						double bval = fmax_(0.0, a.belt_pill_val * n);
						if (a.belt_pill_mode == 1) {
							f.heal(s, s.hp_max * bval, "", false);
						} else if (a.belt_pill_mode == 2) {
							double amt_q = f.qi_max(s) * bval;
							double q_cap = f.qi_use(s);
							double room = fmax_(0.0, q_cap - s.qi);
							s.qi = fmin_(q_cap, s.qi + amt_q);
							if (amt_q > room && f.listens(s, EV_OVERFLOW)) {
								double ov_q = amt_q - room;
								Context oev;
								oev.amount = ov_q;
								oev.share = ov_q / f.qi_max(s);
								f.fire_event(s, EV_OVERFLOW, oev);
							}
						} else if (a.belt_pill_mode == 3) {
							int n_cl = std::max(1, static_cast<int>(std::floor(bval + 0.5)));
							f.cleanse(s, n_cl, -1);
							for (int i = 0; i < s.n_order; i++) {
								int sid = at_checked(s.order, static_cast<size_t>(i));
								const auto &stt = at_checked(s.sts, static_cast<size_t>(sid));
								if (stt.present && !stt.fast && at_checked(k.status, static_cast<size_t>(sid)).is_curse) {
									f.erase_status_no_lockout(s, sid);
									break;
								}
							}
						} else if (a.belt_pill_mode == 4) {
							double add_b = s.hp_max * bval * f.shield_hold(s);
							if (add_b > 0.0) {
								s.body_bar += add_b;
								s.has_body_shield = true;
							}
							if (s.soul_bar_share < 1.0) {
								s.soul_bar_share = fmin_(1.0, s.soul_bar_share + bval);
							}
						}
						break;
					}
					if (!s.p->has_pill || s.pills_left <= 0) {
						continue;
					}
					s.pills_left -= 1;
					if (s.pills_left <= 0) {
						s.pill_used = true;
					}
					int pel = s.p->pill_smoke_el;
					int grade = s.p->pill_grade;
					bool double_first = (!s.pill_doubled && f.m(s, MK_PILL_DOUBLE, nullptr) > 0.0);
					if (double_first) {
						s.pill_doubled = true;
					}
					int passes = double_first ? 2 : 1;
					double fail = s.p->pill_fail;
					// Draw RNG ONLY when 0.0 < fail && fail < 1.0 (matches effect_runner.gd:888).
					bool failed = (fail >= 1.0) || (fail > 0.0 && static_cast<double>(f.rng.randf()) < fail);
					for (int pi = 0; pi < passes; pi++) {
						f.add_stacks(s, o, pel, a.n * static_cast<double>(grade), a.dur, false);
						Context pev;
						pev.element = pel;
						pev.has_element = true;
						pev.grade = static_cast<double>(grade);
						pev.failed = failed ? 1.0 : 0.0;
						fire(f, s, EV_PILL_BURNED, pev);
					}
					break;
				}
				case V_BURN_LIFE: {
					double l_base = s.p->base_lifespan;
					if (l_base <= 0.0 && s.p->realm >= 0
							&& static_cast<size_t>(s.p->realm) < f.k.realm_lifespan.size()) {
						l_base = f.k.realm_lifespan[static_cast<size_t>(s.p->realm)];
					}
					double burned = (a.n > 0.0 ? a.n : 0.0) + (a.share > 0.0 ? a.share * l_base : 0.0);
					if (burned > 0.0) {
						s.life_cost_years += burned * n;
					}
					break;
				}
				case V_STOP_CLOCK: {
					SideT &tgt_c = a.side_foe ? o : s;
					double sec = a.dur * n;
					if (&tgt_c == &o) {
						sec *= fmax_(0.0, 1.0 - (o.p->timer_resist + f.m(o, MK_TIMER_RESIST, nullptr)) / 100.0);
					}
					f.stop_clock(tgt_c, ms(sec));
					break;
				}
				case V_GROUND_TAG: {
					if (a.ground_tag_id == TAG_NONE) {
						break;
					}
					if (a.cost_qi_share > 0.0) {
						double qcost = a.cost_qi_share * f.qi_max(s);
						if (s.qi + 1e-9 < qcost) {
							break;
						}
						s.qi = fmax_(0.0, s.qi - qcost);
						s.spent += qcost;
					}
					int64_t until_t = (a.has_dur && a.dur > 0.0) ? (f.t + ms(a.dur)) : -1;
					bool updated = false;
					for (auto &gt : s.ground_tags) {
						if (gt.tag_id == a.ground_tag_id) {
							if (until_t < 0) {
								gt.until_ms = -1;
							} else if (gt.until_ms >= 0 && until_t > gt.until_ms) {
								gt.until_ms = until_t;
							}
							updated = true;
							break;
						}
					}
					if (!updated) {
						s.ground_tags.push_back({ a.ground_tag_id, until_t });
					}
					s.mods_ver += 1;
					break;
				}
				case V_SWAP_LOADOUT: {
					f.swap_loadout(s);
					break;
				}
				case V_REMOVE_ART: {
					f.remove_art(s, a.min_cd, a.slot, a.refund_qi_share);
					break;
				}
				case V_COPY_FOE_ART: {
					f.copy_foe_art(s, ev.slot, a.dmg_mult, a.half_first_cd, a.free_cost_cap, a.lock_one);
					break;
				}
			}
		}
	}
};

} // namespace fc
