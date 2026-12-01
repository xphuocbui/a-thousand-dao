#pragma once

#ifdef DEBUG_ENABLED

#include "fight_core.h"

#include <godot_cpp/classes/ref.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/string.hpp>

#include <memory>
#include <string>
#include <unordered_map>

// Tier-1 white-box test probe (ADR-0015 decision 6b). Compiled ONLY in DEBUG_ENABLED builds, never in template_release.
// Calls the exact same fc::Fight methods as FightCore::run().
class FightProbe : public godot::RefCounted {
	GDCLASS(FightProbe, godot::RefCounted)

public:
	bool create(const godot::Ref<NativeProfile> &na, const godot::Ref<NativeProfile> &nb,
			const godot::Ref<NativeConstants> &nk, int64_t seed, bool fixed_order, const godot::Dictionary &setup,
			bool log_enabled);
	godot::Dictionary run();
	godot::Array log_rows() const;
	godot::String get_error() const { return last_error; }

	int64_t get_t() const;
	void set_t(int64_t ms);
	void set_no_heal(bool v);
	void set_tags(const godot::PackedStringArray &tags);
	int64_t get_rng_state() const;
	void set_rng_seed(int64_t seed);

	godot::Dictionary get_side_state(int si);
	void set_side_hp(int si, double v);
	void set_side_hp_max(int si, double v);
	void set_side_qi(int si, double v);
	void set_side_down(int si, bool v);
	void set_side_ready(int si, int slot, int64_t ms);
	void set_side_basic_ready(int si, int64_t ms);
	void set_side_comp_ready(int si, int idx, int64_t ms);
	void set_side_t_act(int si, int64_t ms);
	void set_side_t_move(int si, int64_t ms);
	void set_side_direct_dmg(int si, double v);
	void set_side_last_art(int si, int slot);
	void set_side_shield_left(int si, int idx, double v);
	void set_side_body_bar(int si, double v);
	void set_side_protect_swap(int si, const godot::String &el, bool swap_buff);
	void clear_side_debuffs(int si);
	void clear_side_statuses(int si);

	void pulse(int si);
	void act(int si);
	double hit(int att_i, int dfn_i, double c, const godot::String &dtype, int art_idx = -1,
			const godot::String &kind = "art", bool trig = false,
			const godot::PackedStringArray &extra_tags = godot::PackedStringArray(), bool pass_shields = false,
			const godot::String &comp_id = "");
	double defend(int att_i, int dfn_i, double amt, const godot::String &dtype, int art_idx = -1,
			bool is_tick = false, bool is_companion = false);
	godot::Dictionary extra_wards(int si, const godot::String &dtype, int64_t hit_id, bool is_companion = false);
	double tick(int src_i, int tgt_i, double amt, const godot::String &dtype, const godot::String &sid);
	double soul_hit(int att_i, int dfn_i, int art_idx);
	double heal(int si, double amt, const godot::String &source = "", bool ignore_taken = false);
	bool pay(int si, int art_idx);
	void add_stacks(int src_i, int tgt_i, const godot::String &el, double n, double dur, bool is_buff,
			const godot::String &mark = "");
	bool apply_status(int src_i, int tgt_i, const godot::Dictionary &spec_dict);
	double cleanse(int si, int n, const godot::String &el = "");
	void cast_wards(int si);
	double evade_chance(int att_i, int dfn_i);
	double crit_chance(int att_i, int dfn_i);
	double slow(int si);
	double layers_m(int si, int art_idx = -1);
	double supp(int att_i, int dfn_i, double pierce = 0.0);
	double art_speed(int si, int art_idx);
	void feed(int si, int art_idx);
	void stop_clock(int si, int64_t ms);
	double talisman_cleanse(int si, int art_idx);
	double fire_phu_bao_strike(int att_i, int dfn_i);
	void try_start_pb(int si, int foe_i);
	double bsum(int si, const godot::String &key);
	double dsum(int si, const godot::String &key);
	void escape_rolls();
	void defeat_check();

	// Slice 2-5 white-box inspection & entry-point methods
	double m(int si, const godot::String &key, const godot::Dictionary &ctx = godot::Dictionary());
	double reading(int si, const godot::String &key);
	double lost_last(int si, const godot::String &pool, int64_t window_ms);
	double charge_hours(int si, const godot::String &cid, bool this_hour = false);
	void upkeep(int si, const godot::String &cid);
	void move_own_debuffs(int si, double per);
	int counted_curses(int holder_i, int target_i);
	void fire_event(int si, const godot::String &ev_name, const godot::Dictionary &ev = godot::Dictionary());
	void spend_banked(int si, const godot::String &ev_name, const godot::Dictionary &ev = godot::Dictionary());
	void run_actions(int si, const godot::Array &packed_actions, const godot::Dictionary &ev = godot::Dictionary());
	double eval_read(int si, const godot::Dictionary &packed_read, const godot::Dictionary &ev = godot::Dictionary());
	bool holds(int si, const godot::Array &packed_conds, const godot::Dictionary &ev = godot::Dictionary());
	bool matches(const godot::Dictionary &filt, const godot::Dictionary &ctx);

	double get_counter(int si, const godot::String &cid);
	void set_counter(int si, const godot::String &cid, double val);
	godot::PackedInt64Array get_counter_times(int si, const godot::String &cid);
	void set_counter_times(int si, const godot::String &cid, const godot::PackedInt64Array &times);
	godot::Array get_fire_log(int si);
	void set_fire_log(int si, const godot::Array &entries);

	godot::Dictionary get_meters(int si);
	double get_sward(int si);
	int get_decoys(int si);
	godot::PackedInt64Array get_soul_charges(int si);
	godot::PackedInt64Array get_curse_charges(int si);
	godot::Array get_summons(int si);
	godot::Dictionary get_statuses(int si);
	godot::Array get_buffs(int si);
	godot::Array get_debuffs(int si);

protected:
	static void _bind_methods();

private:
	godot::Ref<NativeProfile> ref_a;
	godot::Ref<NativeProfile> ref_b;
	godot::Ref<NativeConstants> ref_k;
	std::unique_ptr<fc::Fight> fight;
	godot::String last_error;
	std::unordered_map<int32_t, std::string> extra_tag_names;
	std::unordered_map<uint64_t, std::string> extra_hash_names;

	bool valid_side(int si) const { return fight != nullptr && (si == 0 || si == 1); }
	godot::String resolve_tag_name(int32_t tid) const;
	godot::String resolve_hash_name(const fc::Side &s, uint64_t h) const;
	godot::Array pack_batches(const std::vector<fc::StackBatch> &lst) const;
	godot::Dictionary pack_statuses(const fc::Side &s) const;
};

#endif // DEBUG_ENABLED
