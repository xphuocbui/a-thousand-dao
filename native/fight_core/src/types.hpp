#pragma once

#include "effect_runner.hpp"

#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <limits>
#include <memory>
#include <string>
#include <unordered_map>
#include <unordered_set>
#include <vector>

namespace fc {

// Engine-defined vocabularies for hot-loop tables and enums.
enum BKey {
	B_SPEED,
	B_QI_MAX,
	B_DMG,
	B_DMG_PHYS,
	B_PHYS_DAMPEN,
	B_REGEN,
	B_HREGEN,
	B_EVADE,
	B_ACC,
	B_CRIT,
	NBK
};

enum DKey {
	D_COST_UP,
	D_PHYS_TAKEN,
	D_CRITDMG_TAKEN,
	D_CRIT_TAKEN,
	D_CHAOS_SOUL_TAKEN,
	D_EVADE_DOWN,
	D_ACC_DOWN,
	D_HEAL_TAKEN_DOWN,
	NDK
};

enum Pool {
	POOL_QI,
	POOL_TAM_MA,
	POOL_THAN_THUC
};

enum WardModel {
	WM_DRAIN = 0,
	WM_PER_HIT = 1,
	WM_RESERVED = 2,
	WM_CAST = 3
};

// ---------------------------------------------------------------- constants (immutable once packed)
struct StatusDef {
	std::string name;
	uint64_t name_hash = 0;
	int32_t tag_id = TAG_NONE;
	bool is_tick = false;
	bool is_curse = false;
	bool is_buff = false;
	std::vector<int32_t> extra_tags;
	int dtype = -1;
	double c_tick = 0.0;
	bool has_dur = false;
	double dur = 0.0;
	bool has_cap = false;
	double cap = 0.0;
	bool on_qi = false;
	double qi_pct = 0.0;
	bool has_standing = false;
	double standing = 0.0;
	bool stacking_none = false;
	bool has_lockout = false;
	double lockout = 0.0;
	// Slice 5 world-depth & Track B1 data-driven status flags & parameters (combat_engine.json STATUS)
	bool stack_timers = false;
	bool clock_stop = false;
	bool falloff = false;
	bool timer_resisted = false;
	bool holds_caster = false;
	bool off_guard = false;
	bool no_flee = false;
	bool ignore_block = false;
	bool ends_on_own_hit = false;
	double res_pts = 0.0;
	double res_all = 0.0;
	double slow_per_stack = 0.0;
	double art_speed_down = 0.0;
	double acc_down = 0.0;
	double foe_acc_down = 0.0;
	double evade_down = 0.0;
	double crit_down = 0.0;
	double ward_shield_stop_down = 0.0;
	double qi_spend_cap_pulse = 0.0;
	int hesitate_every = 0;
	double hesitate_delay = 0.0;
	double self_echo_share = 0.0;
	double water_taken_at = 0.0;
	double water_taken = 0.0;
	double wake_cut = 0.0;
};

struct PrepChoiceSpec {
	std::unordered_set<std::string> allowed_situations;
	std::string life_val_key = "val";
	std::unordered_map<std::string, double> option_life_vals;
	std::unordered_map<std::string, std::vector<ModKV>> option_mods;
	std::vector<ModKV> per_pick_mods;
	int max_bonus_picks = 0;
	std::string easy_trial_effect;
	int easy_trial_max_picks = 0;
	int min_val = 0;
	int max_val = 0;
	bool has_min = false;
	bool has_max = false;
	bool clamp_int_range = false;
	std::string sets_life_value;
};

struct Constants {
	double fatigue_start = 0.0;
	double fatigue_units = 0.0;
	double fatigue_pow = 0.0;
	double time_limit = 0.0;
	bool fatigue_by_realm = false;
	double health_mult = 0.0;
	double regen_base = 0.0;
	double regen_k = 0.0;
	double cost_scale = 0.0;
	double drain_scale = 0.0;
	double cooldown_min = 0.0;
	double basic_cooldown = 0.0;
	double pulse = 0.0;
	double bypass_cap = 0.0;
	double pierce_cap = 0.0;
	double health_units = 0.0;
	double qi_units = 0.0;
	double cost_red_cap = 0.0;
	double reserve_cap = 0.0;
	double pay_keep_health = 0.0;
	double min_hit = 0.0;
	double crit_cap = 0.0;
	double evade_cap = 0.0;
	double recharge_delay = 0.0;
	double shield_recharge = 0.0;
	double min_batch = 0.0;
	double curse_duration_max = 0.0;
	double slowed_time_pct = 0.0;
	double status_chance_min = 0.0;
	double status_chance_max = 0.0;
	double cleanse_min_stacks = 0.0;
	double soul_beta = 0.0;
	double rho_min = 0.0;
	double soul_cap = 0.0;
	double curse_heal_taken_max = 0.0;
	double curse_cost_raise_max = 0.5;
	double curse_drain_raise_max = 0.5;
	double broken_threshold = 0.25;
	double escape_realm_step = 0.0;
	double escape_lock_penalty = 0.0;
	double escape_min = 0.0;
	double escape_max = 1.0;
	double stops_cap_chaos = 0.5;
	double stops_cap_soul = 0.3;
	double sundered_res_pts = 0.0;
	double exposed_res_all = 0.0;
	double leaking_bill_up = 0.0;
	double heavy_cost_up = 0.0;
	double stagnation_dampen = 0.0;
	double withering_heal_taken = 0.0;
	double slackened_soul_res = 0.0;
	int curse_slots = 3;
	int slowed_cap = 5;
	int trig_cap = 6;
	int trig_depth = 2;
	int avoid_budget = 2;
	double trig_budget = 0.5;
	double trig_floor_u = 0.5;
	int64_t fire_log_ms = 30000;
	int64_t pulse_ms = 1000;
	int64_t time_limit_ms = 0;
	int64_t fatigue_start_ms = 0;
	int64_t cooldown_min_ms = 500;
	int64_t recharge_delay_ms = 0;
	int64_t soul_lockout_ms = 0;
	int64_t escape_channel_ms = 0;
	int64_t delay_window_ms = 3000;
	int64_t fight_hour_ms = 5000;
	int64_t lost_last_keep_ms = 30000;
	int64_t composed_after_ms = 2000;
	int64_t pressing_after_ms = 1000;
	int64_t act_window_ms = 1000;
	double delay_falloff = 0.5;
	double summon_c = 0.5;
	double summon_for = 10.0;
	double injury_every = 3.0;
	double refuse_down_health = 1.0;

	std::vector<double> realm_def;
	std::vector<double> u;
	std::vector<double> supp;
	std::vector<double> block_unit;
	std::vector<double> realm_lifespan;
	double layer_caps[MAX_LAYERS] = { 0.0, 0.0, 0.0, 0.0, 0.0 };
	double l1_soft[2] = { 0.0, 0.0 };
	std::vector<double> body_as_l3_pts = { 35.0, 50.0, 70.0, 95.0, 125.0 };
	double carried_ground_shares[3] = { 1.0, 0.7, 0.5 };
	std::unordered_map<std::string, PrepChoiceSpec> prep_choices;

	int n_realms() const { return static_cast<int>(u.size()); }
	int max_realm() const { return u.empty() ? -1 : static_cast<int>(u.size()) - 1; }
	int max_supp_gap() const { return supp.empty() ? 0 : static_cast<int>(supp.size()) - 1; }

	int ndt = 0;
	int nel = 0;
	int dt_phys = -1;
	int dt_elem = -1;
	int dt_fire = -1;
	int dt_cold = -1;
	int dt_lightning = -1;
	int dt_force = -1;
	int dt_chaos = -1;
	int dt_soul = -1;
	int dt_light = -1;
	int el_fire = -1;
	int el_water = -1;
	int el_earth = -1;
	int el_metal = -1;
	int el_wood = -1;
	int el_ice = -1;
	int el_thunder = -1;
	int el_wind = -1;
	int el_light = -1;
	int el_dark = -1;
	std::vector<std::string> dt_names;
	std::vector<std::string> el_names;

	// Immutable dense tag vocabulary (0..N-1). Ad-hoc test tags fall back to negative FNV-1a (< 0) without mutating Constants.
	std::vector<std::string> tag_names;
	std::unordered_map<std::string, int32_t> tag_index;
	int32_t tag_talisman = TAG_NONE;
	int32_t tag_rekindled = TAG_NONE;
	int32_t tag_movement = TAG_NONE;
	int32_t tag_art = TAG_NONE;
	int32_t tag_basic = TAG_NONE;
	int32_t tag_companion = TAG_NONE;
	int32_t tag_trigger = TAG_NONE;
	int32_t tag_curse = TAG_NONE;
	int32_t tag_tick = TAG_NONE;
	int32_t tag_buff = TAG_NONE;
	int32_t tag_composed = TAG_NONE;
	int32_t tag_pressing = TAG_NONE;
	int32_t tag_field = TAG_NONE;
	int32_t tag_ward = TAG_NONE;
	int32_t tag_sword = TAG_NONE;
	int32_t tag_saber = TAG_NONE;
	int32_t tag_sabre = TAG_NONE;
	int32_t tag_heavy = TAG_NONE;
	int32_t tag_slow = TAG_NONE;
	int32_t tag_song = TAG_NONE;
	int32_t tag_fire = TAG_NONE;
	int32_t tag_water = TAG_NONE;
	int32_t tag_lightning = TAG_NONE;
	int32_t tag_wind = TAG_NONE;
	int32_t tag_wood = TAG_NONE;
	int32_t tag_light = TAG_NONE;

	double buff_tab[MAXEL][NBK];
	double debuff_tab[MAXEL][NDK];
	double tick_c[MAXEL]; // burn + poison per element
	int tick_dt[MAXEL];   // element tick damage type, -1 none
	int elem_dt[MAXEL];   // "elem" art's damage type by element, -1 none

	std::vector<StatusDef> status;
	int sid_sundered = -1;
	int sid_exposed = -1;
	int sid_leaking = -1;
	int sid_heavy = -1;
	int sid_stagnation = -1;
	int sid_withering = -1;
	int sid_slackened = -1;
	int sid_slowed = -1;
	int sid_silence = -1;
	int sid_sealed = -1;
	int sid_off_guard = -1;
	int sid_bound = -1;
	int sid_sleep = -1;
	int sid_charmed = -1;
	int sid_drunk = -1;
	int sid_internal_injury = -1;
	uint64_t instance_id = 0;

	Constants() {
		static std::atomic<uint64_t> next_id{ 1 };
		instance_id = next_id.fetch_add(1, std::memory_order_relaxed);
		for (int e = 0; e < MAXEL; e++) {
			for (int j = 0; j < NBK; j++) {
				buff_tab[e][j] = 0.0;
			}
			for (int j = 0; j < NDK; j++) {
				debuff_tab[e][j] = 0.0;
			}
			tick_c[e] = 0.0;
			tick_dt[e] = -1;
			elem_dt[e] = -1;
		}
	}

	// Thread-safe immutable tag interning: 0..N-1 if in tag_names, TAG_NONE if empty, deterministic negative FNV-1a otherwise.
	int32_t intern_tag(const std::string &s) const {
		if (s.empty()) {
			return TAG_NONE;
		}
		auto it = tag_index.find(s);
		if (it != tag_index.end()) {
			return it->second;
		}
		return fnv1a_neg_tag(s);
	}

	// Resolve a dense tag ID back to its name (empty string for TAG_NONE or ad-hoc negative IDs).
	const std::string &tag_name(int32_t id) const {
		static const std::string kEmpty;
		if (id >= 0 && static_cast<size_t>(id) < tag_names.size()) {
			return tag_names[static_cast<size_t>(id)];
		}
		return kEmpty;
	}
};

// ---------------------------------------------------------------- profile (immutable once packed)
struct ShieldDef {
	double size = 0.0;
	bool standing = true;
	double stops[MAXDT];
	bool has_stop[MAXDT];
	bool has_ticks = false;
	double ticks = 0.0;
	int pieces = 1;
	double floor_share = 0.0;

	ShieldDef() {
		for (int i = 0; i < MAXDT; i++) {
			stops[i] = 0.0;
			has_stop[i] = false;
		}
	}
};

struct WardDef {
	int model = WM_DRAIN;
	double payload[MAXDT];
	double payload_all = 0.0;
	double block = 0.0;
	double shield = 0.0;
	double cost = 0.0;
	double drain = 0.0;
	double cooldown = 5.0;
	double up = 3.0;
	double evade = 0.0;

	WardDef() {
		for (int i = 0; i < MAXDT; i++) {
			payload[i] = 0.0;
		}
	}
};

struct ArtDef;

// Slice 4: multi-step art override, step, empower, and formation feed definitions (matching art_override.gd & fighter_profile.gd).
enum OverrideFieldKind {
	OV_C = 0,
	OV_STATUSES,
	OV_BUFF,
	OV_DEBUFF,
	OV_SPLIT,
	OV_CONVERT,
	OV_BYPASS,
	OV_HEAL,
	OV_QI_RESTORE,
	OV_CLEANSE,
	OV_SOUL_PART,
	OV_DTYPE,
	OV_TAGS
};

struct OverrideOp {
	OverrideFieldKind kind = OV_C;
	double num = 0.0;
	double num2 = -1.0; // buff_dur or debuff_dur
	int int_val = 0;    // cleanse, dtype, or convert_to
	std::vector<double> split;
	std::vector<StatusSpec> statuses;
	std::vector<int32_t> tags;
};

struct ArtOverrideDef {
	std::vector<OverrideOp> ops;
	bool has_c_mult = false;
	double c_mult = 1.0;
	std::vector<StatusSpec> add_statuses;
};

struct ArtStepDef {
	std::vector<CondDef> conds;
	double hp_cost = 0.0;
	std::vector<ActionDef> pay;
	EffectDef pay_effect;
	std::shared_ptr<ArtDef> art;
};

struct ArtEmpowerDef {
	std::vector<CondDef> conds;
	std::vector<ActionDef> pay;
	EffectDef pay_effect;
	ArtOverrideDef ov;
};

struct FeedDef {
	int from_slot = 0;
	int to_slot = 0;
	int64_t ms = 0;
};

struct ArtMovementDef {
	int n = 0;
	std::vector<ActionDef> actions;
	EffectDef pseudo_effect;
};

struct MeterDef {
	std::string id;
	uint64_t id_hash = 0;
	double start = 0.0;
	double p = 0.0;
};

struct TechLayerDef {
	uint64_t id_hash = 0;
	double layer = 0.0;
};

struct PhuBaoPart {
	double share = 1.0;
	int dtype = 0;
	int element = 0;
};

struct PhuBaoDef {
	bool present = false;
	std::string id = "phu_bao";
	uint64_t id_hash = 0;
	int tier = 2;
	double c_pb = 3.0;
	double m_pb = 45.0;
	double neg_dmg_mult = 1.0;
	bool armed = false;
	std::string unarmed_reason = "Safety Latch SAFE";
	int64_t ready_cd_ms = 2500;
	int64_t windup_ms = 0;
	double qi_share = 0.0;
	double blood_ratio = 0.5;
	int uses_per_fight = 1;
	std::vector<PhuBaoPart> parts;
	std::vector<int32_t> tags;
	std::vector<CondDef> guards;
	std::vector<CondDef> gate_conds;
};

// Base art payload copied by value when shaping a multi-step or empowered firing (excludes guards/steps/empower/movements).
struct ArtBase {
	std::string id;
	uint64_t id_hash = 0;
	std::string group;
	uint64_t group_hash = EMPTY_STR_HASH;
	double c = 0.0;
	double cost = 0.0;
	double cd = 3.0;
	int element = 0;
	uint32_t extra_elements_mask = 0u; // bitmask (1u << el_idx) of compile-time granted extra elements
	int dtype = 0;
	double m_mult = 1.0;
	std::vector<double> split;
	int charges = 1;
	double heal = 0.0;
	double qi_restore = 0.0;
	double hp_cost = 0.0;
	double bypass = 0.0;
	int convert_to = -1;
	double convert_share = 0.0;
	double buff_n = 0.0;
	double buff_dur = -1.0;
	double debuff_n = 0.0;
	double debuff_dur = -1.0;
	int cleanse = 0;
	std::vector<StatusSpec> statuses;
	double soul_pct = 0.0;
	double soul_part = 0.0;
	double escape = 0.0;
	int pool = POOL_QI;
	double node_speed_pct = 0.0;
	double node_cost_pct = 0.0;
	std::vector<int32_t> tags;
	// Tag-derived flags (updated when OV_TAGS replaces tags)
	bool has_talisman_tag = false;
	bool is_movement = false;
	// M1 Talismans (story-004) explicit combat talisman metadata (distinct from has_talisman_tag!)
	bool is_talisman = false;
	int talisman_tier = -1;
	int talisman_stock = -1;
	double talisman_ward_s = 0.0;
	double talisman_ward_dur = 0.0;
	double talisman_cleanse_share = 0.0;
	int talisman_cleanse_curses = 0;
	std::string talisman_template;
	bool talisman_free_slot = false;
	double talisman_cost_cd_mult = 1.0;
	// R4: non-talisman free_slots[kind] tag ("" = ordinary slot)
	std::string free_slot_kind;
	// 0.1 / 0.2: rolled common base-weapon art flag (counter-safe & charge-safe)
	bool is_common_rolled = false;
	// Council P1-2 (Q1): explicit user-configured art guard bypasses hardcoded 0.4 AI Guard
	bool has_user_guard = false;
	// Piece movements counter metadata (Nine Shao)
	std::string movement_counter;
	uint64_t movement_counter_hash = 0;
	int movement_counter_idx = -1;
	Context ctx;
};

struct ArtDef : ArtBase {
	std::vector<CondDef> guards;
	std::vector<ArtStepDef> steps;
	std::vector<ArtEmpowerDef> empower;
	std::vector<ArtMovementDef> movements;

	// Shallow firing copy (matching ArtDef.copy() with steps/empower/guards cleared; zero shared_ptr refcount traffic).
	ArtDef copy_for_firing() const {
		ArtDef b;
		static_cast<ArtBase &>(b) = static_cast<const ArtBase &>(*this);
		return b;
	}
};

// Rebuilds b.ctx from b's current fields while preserving b.group_hash (matches art_override.gd:92-93).
inline void rebuild_art_ctx(ArtDef &b, const Constants &k) {
	b.ctx = Context();
	b.ctx.dtype = b.dtype;
	b.ctx.element = b.element;
	b.ctx.has_element = true;
	b.ctx.extra_elements_mask = b.extra_elements_mask;
	b.ctx.kind = CK_ART;
	b.ctx.art_id_hash = b.id_hash;
	b.ctx.group_hash = b.group_hash;
	b.ctx.is_common_rolled = b.is_common_rolled;
	b.ctx.is_cheap_rolled = (b.is_common_rolled && b.cd <= 2.5 + 1e-9);
	b.ctx.is_heavy_slow = (b.cd >= 5.0 - 1e-9);
	for (int32_t tid : b.tags) {
		b.ctx.add_tag(tid);
	}
	// 0.1 Conversion tag propagation: when an art has >= 15% Phys->Element conversion,
	// propagate the target element into extra_elements_mask and ctx tags so [sword, hoa]/[fire] scoped mods match.
	if (b.dtype == k.dt_phys && b.convert_share >= 0.15 - 1e-9 && b.convert_to >= 0) {
		int conv_el = -1;
		int32_t conv_tag = TAG_NONE;
		if (b.convert_to == k.dt_fire) {
			conv_el = k.el_fire;
			conv_tag = k.tag_fire;
		} else if (b.convert_to == k.dt_cold) {
			conv_el = k.el_water;
			conv_tag = k.tag_water;
			if (k.el_ice >= 0 && k.el_ice < 32) {
				b.ctx.extra_elements_mask |= (1u << k.el_ice);
			}
		} else if (b.convert_to == k.dt_lightning) {
			conv_el = k.el_thunder;
			conv_tag = k.tag_lightning;
		} else if (b.convert_to == k.dt_force) {
			conv_el = k.el_wind;
			conv_tag = k.tag_wind;
		} else if (b.convert_to == k.dt_chaos) {
			conv_el = k.el_wood;
			conv_tag = k.tag_wood;
		} else if (b.convert_to == k.dt_light) {
			conv_el = k.el_light;
			conv_tag = k.tag_light;
		}
		if (conv_el >= 0 && conv_el < 32) {
			b.ctx.extra_elements_mask |= (1u << conv_el);
		}
		if (conv_tag != TAG_NONE) {
			b.ctx.add_tag(conv_tag);
		}
	}
}

// Applies an ArtOverrideDef in place to a firing copy (exact spec key order -> c_mult -> add_statuses -> rebuild ctx).
inline void apply_override(ArtDef &b, const ArtOverrideDef &ov, const Constants &k) {
	b.steps.clear();
	b.empower.clear();
	for (const OverrideOp &op : ov.ops) {
		switch (op.kind) {
			case OV_C:
				b.c = op.num;
				break;
			case OV_STATUSES:
				b.statuses = op.statuses;
				break;
			case OV_BUFF:
				b.buff_n = op.num;
				b.buff_dur = op.num2;
				break;
			case OV_DEBUFF:
				b.debuff_n = op.num;
				b.debuff_dur = op.num2;
				break;
			case OV_SPLIT:
				b.split = op.split;
				break;
			case OV_CONVERT:
				b.convert_share = op.num;
				b.convert_to = (b.convert_share != 0.0) ? op.int_val : -1;
				break;
			case OV_BYPASS:
				b.bypass = op.num;
				break;
			case OV_HEAL:
				b.heal = op.num;
				break;
			case OV_QI_RESTORE:
				b.qi_restore = op.num;
				break;
			case OV_CLEANSE:
				b.cleanse = op.int_val;
				break;
			case OV_SOUL_PART:
				b.soul_part = op.num;
				break;
			case OV_DTYPE:
				b.dtype = op.int_val;
				break;
			case OV_TAGS:
				b.tags = op.tags;
				b.has_talisman_tag = false;
				b.is_movement = false;
				for (int32_t tid : b.tags) {
					if (tid == k.tag_talisman) {
						b.has_talisman_tag = true;
					}
					if (tid == k.tag_movement) {
						b.is_movement = true;
					}
				}
				break;
		}
	}
	if (ov.has_c_mult) {
		b.c = b.c * ov.c_mult;
	}
	if (!ov.add_statuses.empty()) {
		b.statuses.insert(b.statuses.end(), ov.add_statuses.begin(), ov.add_statuses.end());
	}
	rebuild_art_ctx(b, k);
}

struct CompanionDef {
	double c = 0.0;
	int dtype = 0;
	double cd = 1.0;
	std::string comp_id;
	std::vector<int32_t> tags;
};

struct NatalPatchExtraWard {
	int model = WM_DRAIN;
	double payload_all = 0.0;
	double payload[MAXDT];
	double block = 0.0;
	double shield = 0.0;
	bool has_cost = false;
	double cost = 0.0;
	double drain_base = 0.0;

	NatalPatchExtraWard() {
		for (int i = 0; i < MAXDT; i++) {
			payload[i] = 0.0;
		}
	}
};

struct NatalPatchState {
	bool can_patch = false;
	bool has_body_layers = false;
	double ward_layers[4] = { 40.0, 40.0, 20.0, 10.0 };
	double ward_shield_prep_pts = 0.0;
	double ward_payload = 0.0;
	double ward_drain_base = 0.0;
	double body_layers[4] = { 0.0, 0.0, 0.0, 0.0 };
	std::vector<double> sm_defense_vals;
	std::vector<double> sm_ward_eff_vals;
	std::vector<NatalPatchExtraWard> extra_wards;
};

struct Profile {
	int realm = 0;
	double m = 3.273;
	double n_body = 1.0;
	double n_qi = 1.0;
	double crit = 0.0;
	double crit_mult = 1.7;
	double evade = 0.0;
	double acc = 0.0;
	double body_shield = 0.0;
	std::vector<ShieldDef> shields;
	std::vector<WardDef> wards;
	double ward_pts = 0.0;
	double ward_layer = 1.0;
	double drain = 0.0;
	double block = 0.0;
	double body_pts = 0.0;
	double body_block = 0.0;
	double bs_mult = 1.0;
	double resist[MAXDT];
	double regen_bonus = 0.0;
	double hregen = 0.0;
	double healing = 0.0;
	double cost_red = 0.0;
	double hp_pay = 0.0;
	double gain_on_hit = 0.0;
	double leech_qi = 0.0;
	double leech_hp = 0.0;
	double reserved = 0.0;
	double stage_mult = 1.0;
	double art_speed_pct = 0.0;
	double basic_speed_pct = 0.0;
	double opening_haste_pct = 0.0;
	double ward_bill_pct = 0.0;
	double stack_power[2][MAXEL]; // [kind: 0 buff, 1 debuff][element]
	bool stack_dur_has = false;
	double stack_dur_pct[2][MAXEL];
	std::vector<int> alias[MAXEL]; // buff stacks of element e also count as these elements
	bool has_alias = false;
	int cleanse_pulse = 0;
	double cleanse_cost = 0.0;
	double cleanse_share = 0.0;
	double divine_sense = 1.0;
	double soul_res = 0.0;
	double x_soul = 0.0;
	double tam_ma = 0.0;
	double timer_resist = 0.0;
	double basic_coef_add = 0.0;
	std::vector<ArtDef> arts;
	std::vector<ArtDef> alt_arts;
	int max_art_slots = 0;
	std::vector<FeedDef> feeds;
	std::vector<CompanionDef> companions;
	bool has_layers = false;
	double layers[MAX_LAYERS];
	bool boss = false;
	bool formation_standing = false;
	double base_lifespan = 0.0;
	bool has_art_guards = false;
	bool has_art_steps_or_empower = false;
	bool has_art_movements = false;
	bool has_phu_bao_conds = false;
	// True if any Effect listens to "batch_ended" (prevents Option A debuff merging).
	bool has_batch_ended_listener = false;
	// True if any Effect listens to "batch_ended" with kind == "buff" (R35 Fading Bloom / Forest Outlives).
	bool has_buff_batch_ended_listener = false;

	// Slice 5 world-depth & M1 Talismans profile fields
	bool has_pill = false;
	int pill_smoke_el = -1;
	int pill_grade = 1;
	int pill_count = -1; // -1 = unset (eligible for 0.6 NPC belt auto-preload), 0 = explicitly empty, >= 1 = stocked
	double pill_fail = 0.0;
	bool has_soul_art = false; // 0.3 dual-bar min(HP%, Soul%) threshold parity
	std::vector<MeterDef> meters;
	std::vector<TechLayerDef> tech_layers;
	PhuBaoDef phu_bao;

	// Slice 2 + Slice 3: compiled Effects, counters, stances, culls, always-on mod index, and event listeners.
	std::vector<CounterDef> counter_defs;
	std::vector<StateDef> states;
	int state_start_idx = -1;
	std::vector<int> state_start_indices; // Sprint 3 E5: all coexisting start:true state indices
	int refusals = 1;
	std::vector<EffectDef> effects;
	std::vector<CullEntry> culls;
	std::vector<int32_t> tags;                      // Lane B3b: fighter-level tags (own/foe.has_tag.<tag>)
	std::vector<std::pair<int32_t, double>> life;   // Lane B3b R13: extensible life map keyed by fnv1a_32
	// Sprint 3 Wave 1 compile-time counts & derived build metadata
	int weapon_count = 0;
	int sword_count = 0;
	int incomplete_sets = 0;
	double qi_max_bonus_pct = 0.0;
	int untaught_variant_elem = -1;
	bool has_full_set_bonus = false;
	bool has_stack_more = false;
	size_t n_unique_eids = 0;
	std::vector<AlwaysModEntry> always_by_key[MK_COUNT];
	ModSplitMeta always_splits[MK_COUNT];
	uint64_t always_mask[2] = { 0ULL, 0ULL };
	bool has_any_always = false;
	std::vector<uint32_t> listeners[EV_COUNT];
	uint64_t listener_mask = 0ULL;
	NatalPatchState natal_patch;

	Profile() {
		for (int i = 0; i < MAXDT; i++) {
			resist[i] = 0.0;
		}
		for (int a = 0; a < 2; a++) {
			for (int i = 0; i < MAXEL; i++) {
				stack_power[a][i] = 1.0;
				stack_dur_pct[a][i] = 0.0;
			}
		}
		for (int i = 0; i < MAX_LAYERS; i++) {
			layers[i] = 0.0;
		}
	}
};

// ---------------------------------------------------------------- fight runtime state
struct StackBatch {
	uint64_t id = 0;
	int el = 0;
	double n = 0.0;
	int64_t until = -1;
	int src_idx = 0;
	int64_t length = -1;
	double power = 1.0;
	int32_t mark = TAG_NONE;
	// R35: self-growing debuffs (last growth timestamp ms) and fading timed buffs
	int64_t last_grow_ms = 0;
	bool fading = false;
};

struct TimedTag {
	int32_t tag_id = TAG_NONE;
	int64_t until_ms = -1; // -1 = fight-long
};

enum ClockKind {
	CLK_READY = 0,
	CLK_COMP_READY,
	CLK_BASIC_READY,
	CLK_SOUL_READY,
	CLK_ART_SOUL_READY,
	CLK_PB_READY,
	CLK_TAL_SHIELD_UNTIL,
	CLK_SUMMON_NEXT,
	CLK_SUMMON_UNTIL,
	CLK_BUFF_UNTIL,
	CLK_DEBUFF_UNTIL,
	CLK_STATUS_UNTIL,
	CLK_STATUS_EACH,
	CLK_STATUS_BASE_UNTIL,
	CLK_STATUS_DTYPE_UNTIL
};

struct ClockRec {
	ClockKind kind = CLK_READY;
	uint64_t id = 0;   // slot index, batch id, summon id, tal shield uid, status uid, or stack_timer id
	uint64_t uid2 = 0; // status uid for CLK_STATUS_EACH
	int sid = -1;      // status sid for CLK_STATUS_UNTIL / CLK_STATUS_EACH
	int64_t val = 0;
};

struct StatusState {
	struct StackTimer {
		double stacks = 0.0;
		int64_t until = -1;
		uint64_t id = 0;
	};

	struct DtypeEntry {
		int dtype = -1;
		double stacks = 0.0;
		int64_t until = -1;
		int src_idx = 0;
	};

	bool present = false;
	uint64_t uid = 0;
	double stacks = 0.0;
	int64_t until = -1;
	int src_idx = 0;
	bool has_tag = false;
	int32_t tag = TAG_NONE;
	int layer = 4;
	bool crossing = false;
	bool no_lockout = false;
	bool fast = false;
	double cleanse_resist = 0.0;
	// Per-dtype scoped status entries (R27 sundered per dtype without extra curse slot)
	double base_stacks = 0.0;
	int64_t base_until = -1;
	std::vector<DtypeEntry> by_dtype;
	// Internal Injury (stored damage, periodic release)
	double stored = 0.0;
	double every = 3.0;
	int64_t next_release = 0;
	// Drunk (stack_timers): each landing on its own timer
	std::vector<StackTimer> each;
	// Sleep (clock_stop): shifted entries for restart_clock on early wake
	std::vector<ClockRec> clock;
	// First-applied timestamp (ms) and per-side sequence number for deterministic oldest-first cleanse ordering
	int64_t applied_ms = 0;
	int64_t seq = 0;
};

struct TalShieldState {
	uint64_t uid = 0;
	std::string id;
	uint64_t id_hash = 0;
	double left = 0.0;
	int64_t until = 0;
};

struct LossLogEntry {
	int64_t t = 0;
	double hp_loss = 0.0;
	double qi_loss = 0.0;
};

struct ShieldState {
	ShieldDef def;
	double left = 0.0;
	int64_t quiet_since = 0;
	int pieces_left = 1;
	int bar_id = 0;
};

struct WardState {
	const WardDef *def = nullptr;
	bool up = true;
	int64_t until = 0;
	int64_t ready = 0;
	int bar_id = -1;
	int64_t paid_hit = -1;
};

struct Side {
	const Profile *p = nullptr;
	char label = 'A';
	int idx = 0;
	double u = 0.0;
	double u_att = 0.0;
	double g = 0.0;
	double hp_max = 0.0;
	double qi_base = 0.0;
	double hp = 0.0;
	double qi = 0.0;
	double reserve_keep = 1.0;
	std::vector<int64_t> ready;
	std::vector<int> charges;
	std::vector<int> fired;
	std::vector<int> step;
	// R30: Copy-on-Write mutable art list (0 copies/allocs in non-R30 fights) + slot state
	const std::vector<ArtDef> *arts_ptr = nullptr;
	std::vector<ArtDef> live_arts;
	std::vector<uint8_t> art_removed;
	std::vector<uint8_t> art_locked;
	std::vector<uint8_t> art_copied;
	std::vector<uint8_t> art_half_first_cd;
	bool using_alt_loadout = false;
	int max_art_slots = 0;
	std::string last_seen_foe_art_id;
	// R9: Dynamic carried ground / Domain / Landscape tags
	std::vector<TimedTag> ground_tags;
	// R37: Clot deferred net HP art cost paid at pulse
	double deferred_hp_cost = 0.0;
	bool deferred_hp_blood = false;
	// M1 Talismans (story-004): per-art remaining talisman stock (-1 = unlimited) and extra-fire tallies
	std::vector<int> art_stock;
	std::vector<int> tal_extra_fired;
	struct TalismanUsageRecord {
		int slot = 0;
		std::string art_id;
		uint64_t art_id_hash = 0;
		std::string tpl;
		int tier = -1;
		bool free_slot = false;
		int fired = 0;
		int stock_start = -1;
		int stock_left = -1;
	};
	std::vector<TalismanUsageRecord> pre_swap_talisman_usages;
	std::vector<TalShieldState> tal_shields;
	uint64_t next_tal_shield_uid = 1;
	bool has_talisman_cleanse = false;
	int64_t status_seq = 0;
	uint64_t next_status_uid = 1;
	uint64_t next_status_timer_id = 1;
	// Independent Phu Bao activation channel state
	bool pb_armed = false;
	int64_t pb_ready_cd_ms = 0;
	int pb_uses_left = 0;
	int64_t pb_ready = -1;
	int64_t pb_windup_until = -1;
	int pb_charges_used = 0;
	double pb_blood_hp_paid = 0.0;
	std::vector<std::string> pb_non_fire_reasons;
	std::vector<std::string> talisman_non_fire_reasons;
	int64_t basic_ready = 0;
	std::vector<int64_t> comp_ready;
	bool down = false;
	bool fled = false;
	bool crossed = false;
	double body_bar = 0.0;
	double sward = 0.0;
	double sward_peak = 0.0;
	std::vector<ShieldState> wshields;
	std::vector<WardState> xwards;
	int next_bar_id = 1;
	uint64_t next_batch_id = 1;
	std::vector<StackBatch> buffs;
	std::vector<StackBatch> debuffs;
	StatusState sts[MAXST];
	int order[MAXST];
	int n_order = 0;
	int64_t lockouts[MAXST];
	uint64_t lockout_mask = 0ULL;
	double tam_ma = 0.0;
	double ts_spent = 0.0;
	int64_t soul_ready = 0;
	double dealt = 0.0;
	double direct_dmg = 0.0;
	double trig_dmg = 0.0;
	int trig_count = 0;
	int decoys = 0;
	int avoided = 0;
	double spent = 0.0;
	double qi_spent_pulse = 0.0;
	int hesitate_count = 0;
	double fat = 0.0;
	double healed = 0.0;
	double ward_paid = 0.0;
	double last_cost = 0.0;
	double hp_paid = 0.0;
	int64_t dry_at_ms = -1;
	int64_t channel_until = -1;
	double channel_e = 0.0;
	int64_t t_act = -1;
	int64_t t_move = -1;
	int64_t last_hit_t = 0;
	// Log-only rhythm transition tracker & art miss/refusal summary (populated strictly when log_enabled == true)
	int8_t last_rhythm_state = -1;
	struct ArtMissEntry {
		std::string art_id;
		std::string first_reason;
		int64_t first_t_ms = -1;
		std::unordered_map<std::string, int> by_reason;
	};
	std::unordered_map<std::string, ArtMissEntry> art_misses;
	// Slice 5 world-depth runtime state
	bool pill_used = false;
	int pills_left = 0;
	bool pill_doubled = false;
	bool belt_pill_used = false;
	// 0.3 / 0.4 runtime state: Soul-bar share, non-rolled payoff flag, Held Rest charge
	double soul_bar_share = 1.0;
	bool dealt_soul = false;
	bool has_non_rolled_payoff = false;
	int held_rest_counter_idx = -1;
	double held_rest_charge = 0.0;
	double held_rest_active_bonus = 0.0;
	double life_cost_years = 0.0;
	std::vector<int64_t> meters; // permille, indexed parallel to p->meters
	bool window_on = false;
	int64_t window_until = 0;
	int64_t window_next = 0;
	int64_t window_every = 0;
	LastActWindowSpec window_spec;
	bool window_used = false;
	std::vector<LossLogEntry> loss_log;
	double loss_prev_hp = 0.0;
	double loss_prev_qi = 0.0;
	bool has_loss_prev = false;
	std::vector<NextCostEntry> next_cost;
	int nc_idx = -1;
	std::vector<int64_t> soul_charges;
	std::vector<int64_t> curse_charges;
	// Slice 3: elements whose own debuff batches a cleanse skips ({for_first, swap_buff}).
	ProtectRule protect[MAXEL];
	double bc[NBK];
	bool bc_ok = false;
	double dc[NDK];
	bool dc_ok = false;

	// Slice 2 + Slice 3 runtime Effect state
	std::vector<EffectLimitState> eff_state;
	std::vector<double> eff_pulse_n;
	std::vector<TempMod> temp_mods;
	std::vector<Banked> banked;
	std::vector<double> counters;
	std::vector<std::vector<int64_t>> counter_times;
	std::vector<ExtraCounter> extra_counters;
	std::vector<FireLogEntry> fire_log;
	bool has_cur_ev = false;
	Context cur_ev;
	int last_art = -1;
	int state_idx = -1;
	uint64_t state_hash = EMPTY_STR_HASH;
	int64_t state_since = 0;
	// Sprint 3 E5: multi-stance coexistence set (state_idx/state_hash always mirror most-recently entered active state)
	static constexpr int MAX_ACTIVE_STATES = 4;
	int active_states[MAX_ACTIVE_STATES] = { -1, -1, -1, -1 };
	int n_active_states = 0;
	uint64_t active_states_mask = 0ULL;
	// Sprint 3 C14: 4-pulse damage stagger pool
	double stagger_pool = 0.0;
	double stagger_buckets[4] = { 0.0, 0.0, 0.0, 0.0 };
	// Sprint 3 recursion guards (C2 foe debuff read, C17 art speed deficit read, E1 overcap res read)
	bool in_foe_debuff_read = false;
	bool in_art_speed_deficit_read = false;
	bool in_overcap_res_read = false;
	std::vector<int64_t> delays;
	std::vector<SummonState> summons;
	uint64_t next_summon_id = 1;
	int refusals_left = 1;
	bool reflected = false;
	int64_t crit_meter = 0;
	bool in_more = false;
	bool has_body_shield = false;       // R25: true when profile started with or gained a body shield (enables MK_SHIELD_FLOOR past 0)
	uint8_t layer_read_mask = 0;        // R15d: per-layer re-entrancy guard for RK_LAYER / MK_FOE_LAYER_CLIP
	std::vector<int64_t> art_soul_ready; // R32: per-art soul lockout timestamps (MK_SOUL_LOCKOUT_PER_ART)
	int64_t mods_ver = 0;
	mutable int64_t live_mask_ver = -1;
	mutable uint64_t live_mask[2] = { 0ULL, 0ULL };
	// Optional telemetry (populated only when Fight::track_telemetry is true)
	std::unordered_map<std::string, int> clipped;
	std::unordered_map<std::string, int> engine_counts;
	std::unordered_map<std::string, int> effect_counts;

	Side() {
		for (int i = 0; i < MAXST; i++) {
			lockouts[i] = -1;
			order[i] = -1;
		}
		for (int i = 0; i < MAXEL; i++) {
			protect[i] = ProtectRule();
		}
		for (int i = 0; i < NBK; i++) {
			bc[i] = 0.0;
		}
		for (int i = 0; i < NDK; i++) {
			dc[i] = 0.0;
		}
	}

	double st(int sid) const {
		if (sid < 0) {
			return 0.0;
		}
		const StatusState &x = at_checked(sts, static_cast<size_t>(sid));
		return x.present ? x.stacks : 0.0;
	}

	inline const std::vector<ArtDef> &arts() const {
		return (arts_ptr != nullptr) ? *arts_ptr : p->arts;
	}

	bool statuses_empty() const {
		return n_order == 0;
	}

	bool has_active_state(int idx) const {
		if (idx < 0) {
			return false;
		}
		if (idx < 64) {
			return (active_states_mask & (uint64_t(1) << idx)) != 0ULL;
		}
		for (int i = 0; i < n_active_states; i++) {
			if (active_states[i] == idx) {
				return true;
			}
		}
		return false;
	}

	bool has_active_state_hash(uint64_t h) const {
		if (p == nullptr || n_active_states == 0) {
			return false;
		}
		for (int i = 0; i < n_active_states; i++) {
			int idx = active_states[i];
			if (idx >= 0 && at_checked(p->states, static_cast<size_t>(idx)).id_hash == h) {
				return true;
			}
		}
		return false;
	}

	void rebuild_active_state_mask_and_primary() {
		active_states_mask = 0ULL;
		for (int i = 0; i < n_active_states; i++) {
			int idx = active_states[i];
			if (idx >= 0 && idx < 64) {
				active_states_mask |= (uint64_t(1) << idx);
			}
		}
		if (n_active_states > 0 && p != nullptr) {
			state_idx = active_states[n_active_states - 1];
			state_hash = at_checked(p->states, static_cast<size_t>(state_idx)).id_hash;
		} else {
			state_idx = -1;
			state_hash = EMPTY_STR_HASH;
		}
	}

	void clear_active_states(int64_t now_t) {
		if (n_active_states > 0) {
			state_since = now_t;
		}
		for (int i = 0; i < MAX_ACTIVE_STATES; i++) {
			active_states[i] = -1;
		}
		n_active_states = 0;
		active_states_mask = 0ULL;
		state_idx = -1;
		state_hash = EMPTY_STR_HASH;
		mods_ver += 1;
	}

	void enter_state(int idx, bool toggle, int64_t now_t, int max_slots = 2) {
		if (idx < 0 || p == nullptr || static_cast<size_t>(idx) >= p->states.size()) {
			clear_active_states(now_t);
			return;
		}
		if (max_slots < 1) {
			max_slots = 1;
		}
		if (max_slots > MAX_ACTIVE_STATES) {
			max_slots = MAX_ACTIVE_STATES;
		}
		// Check if already active
		int existing_pos = -1;
		for (int i = 0; i < n_active_states; i++) {
			if (active_states[i] == idx) {
				existing_pos = i;
				break;
			}
		}
		if (existing_pos >= 0) {
			if (toggle) {
				// Toggle off only this stance; keep any coexisting stance intact
				for (int j = existing_pos; j + 1 < n_active_states; j++) {
					active_states[j] = active_states[j + 1];
				}
				n_active_states -= 1;
				active_states[n_active_states] = -1;
				state_since = now_t;
				rebuild_active_state_mask_and_primary();
				mods_ver += 1;
			} else {
				// Already active, non-toggle: preserve state_since, keep primary synced
				mods_ver += 1;
			}
			return;
		}
		// Entering a new stance: remove any currently active stance that cannot coexist with it
		const StateDef &entering = at_checked(p->states, static_cast<size_t>(idx));
		int dst = 0;
		for (int i = 0; i < n_active_states; i++) {
			int old_idx = active_states[i];
			const StateDef &old_sd = at_checked(p->states, static_cast<size_t>(old_idx));
			if (entering.can_coexist_with(old_sd)) {
				active_states[dst++] = old_idx;
			}
		}
		n_active_states = dst;
		// Enforce max_slots by evicting oldest active stance(s)
		while (n_active_states >= max_slots) {
			for (int j = 0; j + 1 < n_active_states; j++) {
				active_states[j] = active_states[j + 1];
			}
			n_active_states -= 1;
		}
		active_states[n_active_states++] = idx;
		for (int j = n_active_states; j < MAX_ACTIVE_STATES; j++) {
			active_states[j] = -1;
		}
		state_since = now_t;
		rebuild_active_state_mask_and_primary();
		mods_ver += 1;
	}

	void refresh_live_mask() const {
		if (live_mask_ver == mods_ver) {
			return;
		}
		live_mask_ver = mods_ver;
		live_mask[0] = 0ULL;
		live_mask[1] = 0ULL;
		for (const TempMod &tm : temp_mods) {
			int ki = static_cast<int>(tm.key);
			live_mask[ki >> 6] |= (uint64_t(1) << (ki & 63));
		}
		if (p != nullptr) {
			for (int si = 0; si < n_active_states; si++) {
				int idx = active_states[si];
				if (idx >= 0) {
					const StateDef &st = at_checked(p->states, static_cast<size_t>(idx));
					live_mask[0] |= st.mod_mask[0];
					live_mask[1] |= st.mod_mask[1];
				}
			}
			for (const Banked &b : banked) {
				const EffectDef &e = at_checked(p->effects, b.eff_idx);
				live_mask[0] |= e.bank_mod_mask[0];
				live_mask[1] |= e.bank_mod_mask[1];
			}
		}
	}
};

inline std::vector<Side::TalismanUsageRecord> collect_side_talisman_usages(const Side &s) {
	std::vector<Side::TalismanUsageRecord> out;
	if (s.p == nullptr) {
		return out;
	}
	const auto &arts = s.arts();
	for (size_t i = 0; i < arts.size(); i++) {
		const ArtDef &art = arts[i];
		if (!art.is_talisman) {
			continue;
		}
		Side::TalismanUsageRecord rec;
		rec.slot = static_cast<int>(i);
		rec.art_id = art.id;
		rec.art_id_hash = art.id_hash;
		rec.tpl = art.talisman_template.empty() ? art.id : art.talisman_template;
		rec.tier = art.talisman_tier;
		rec.free_slot = art.talisman_free_slot;
		rec.fired = (i < s.fired.size() ? s.fired[i] : 0) + (i < s.tal_extra_fired.size() ? s.tal_extra_fired[i] : 0);
		rec.stock_start = art.talisman_stock;
		rec.stock_left = (i < s.art_stock.size()) ? s.art_stock[i] : art.talisman_stock;
		out.push_back(std::move(rec));
	}
	for (const Side::TalismanUsageRecord &pre : s.pre_swap_talisman_usages) {
		bool merged = false;
		for (Side::TalismanUsageRecord &cur : out) {
			if (cur.slot == pre.slot && cur.art_id_hash == pre.art_id_hash && cur.tier == pre.tier
					&& cur.free_slot == pre.free_slot) {
				cur.fired += pre.fired;
				if (cur.stock_start >= 0) {
					cur.stock_left = std::max(0, cur.stock_start - cur.fired);
				}
				merged = true;
				break;
			}
		}
		if (!merged) {
			out.push_back(pre);
		}
	}
	return out;
}

struct HitDefendTelemetry {
	double ward_sh = 0.0;
	double body_sh = 0.0;
	double ward_drain = 0.0;
};

struct LogRow {
	int kind = LK_PULSE;
	int64_t t = 0;
	char side = 'A';
	char other = 0; // 0: none
	std::string hit_kind;
	std::string name;
	double v[10] = { 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0 };
	int nv = 0;
};

struct Result {
	int winner = 2; // 0 A, 1 B, 2 draw
	int ending = 1; // 0 knockout, 1 draw, 2 flight
	bool timed_out = false;
	int fled_side = 0; // 0 none, 1 a, 2 b, 3 both
	int64_t t_ms = 0;
	int deciding_layer = -1;
	std::vector<LogRow> log;
};

struct Setup {
	bool no_heal = false;
	std::vector<int32_t> tags;
	double start_health_share = 1.0;
	double start_qi_share = 1.0;
};

#ifdef FC_PROBE_ENABLED
struct EventTraceEntry {
	int64_t t_ms = 0;
	int side_idx = 0;
	EventId ev_id = EV_ALWAYS;
	std::string event_name;
	Context ctx;
};

enum ReplayLogKind {
	RLK_EVENT = 0,
	RLK_EFFECT = 1,
	RLK_DEFEND = 2
};

struct ReplayLogEntry {
	ReplayLogKind kind = RLK_EVENT;
	int64_t t_ms = 0;
	int side_idx = 0;
	int from_idx = -1;
	std::string ev_name;
	std::string id;
	std::string on_name;
	std::string src;
	std::string art_id;
	std::string dtype;
	std::string element;
	std::string status;
	bool has_art_id = false;
	bool has_step = false;
	bool has_amount = false;
	bool has_crit = false;
	bool has_dtype = false;
	bool has_element = false;
	bool has_status = false;
	bool has_stacks = false;
	bool has_slot = false;
	bool has_cost = false;
	double step = 0.0;
	double amount = 0.0;
	bool crit = false;
	double stacks = 0.0;
	int slot = -1;
	double cost = 0.0;
	double raw = 0.0;
	double ward_sh = 0.0;
	double body_taken = 0.0;
	double hp_taken = 0.0;
	double drain = 0.0;
};

struct ReplayWshEntry {
	double left = 0.0;
	double cap = 0.0;
};

struct ReplayStackEntry {
	int el = 0;
	double n = 0.0;
};

struct ReplayStatusEntry {
	int sid = -1;
	double stacks = 0.0;
};

struct ReplayCounterEntry {
	std::string id;
	double val = 0.0;
};

struct ReplaySideSnap {
	double hp = 0.0;
	double body = 0.0;
	double qi = 0.0;
	double qm = 0.0;
	std::vector<ReplayWshEntry> wsh;
	std::vector<ReplayStackEntry> buffs;
	std::vector<ReplayStackEntry> debuffs;
	std::vector<ReplayStatusEntry> statuses;
	std::vector<ReplayCounterEntry> counters;
	std::vector<int64_t> ready;
	std::vector<int> step;
	std::vector<int> charges;
	std::string state;
	bool down = false;
};

struct ReplaySnap {
	int64_t t_ms = 0;
	ReplaySideSnap a;
	ReplaySideSnap b;
};
#endif // FC_PROBE_ENABLED

struct FightOptions {
	bool fixed_order = false;
	bool log_enabled = false;
	bool track_telemetry = false;
#ifdef FC_PROBE_ENABLED
	bool record_events = false;
	bool record_replay = false;
#endif
	Setup setup;
};

} // namespace fc
