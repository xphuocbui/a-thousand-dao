#pragma once

#include "fight_engine.hpp"
#include "pack_common.hpp"

#include <godot_cpp/classes/ref.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/string.hpp>

#include <string>
#include <unordered_map>

// Immutable packed copy of CombatConstants (safe to share across threads once packed).
class NativeConstants : public godot::RefCounted {
	GDCLASS(NativeConstants, godot::RefCounted)

public:
	fc::Constants k;
	godot::String error;

	godot::String get_error() const { return error; }

protected:
	static void _bind_methods();
};

// Immutable packed copy of one FighterProfile (safe to share across threads once packed).
class NativeProfile : public godot::RefCounted {
	GDCLASS(NativeProfile, godot::RefCounted)

public:
	fc::Profile p;
	godot::String error;

	godot::String get_error() const { return error; }

protected:
	static void _bind_methods();
};

// One-call fight core boundary (ADR-0015): pack constants/profiles once, run a whole fight per call.
class FightCore : public godot::RefCounted {
	GDCLASS(FightCore, godot::RefCounted)

public:
	godot::Ref<NativeConstants> pack_constants(const godot::Dictionary &k);
	godot::Ref<NativeProfile> pack_profile(const godot::Ref<NativeConstants> &k, const godot::Dictionary &p);
	godot::PackedFloat64Array rng_probe(int64_t seed, int n);
	bool is_debug_build() const;
	godot::Dictionary run(const godot::Ref<NativeProfile> &a, const godot::Ref<NativeProfile> &b,
			const godot::Ref<NativeConstants> &k, int64_t seed, bool fixed_order, const godot::Dictionary &setup,
			bool log_enabled);

protected:
	static void _bind_methods();
};

// Shared conversion helpers used by both FightCore and DEBUG_ENABLED FightProbe so formats never drift.
namespace fc_bridge {

int index_of_name(const std::vector<std::string> &v, const godot::String &name);
int index_of_status(const fc::Constants &k, const godot::String &name);
int buff_key_id(const godot::String &s);
int debuff_key_id(const godot::String &s);
fc::Setup unpack_setup(const fc::Constants &k, const godot::Dictionary &setup);
bool unpack_status_spec(const fc::Constants &k, const godot::Dictionary &sd, fc::StatusSpec &out, godot::String &err,
		bool allow_flat_extras = false);
bool unpack_filter(const fc::Constants &k, const godot::Dictionary &fd, fc::FilterDef &dst, godot::String &err);
bool unpack_read(const fc::Constants &k, const std::unordered_map<std::string, int> &counter_index,
		const godot::Dictionary &rd, fc::ReadDef &out, godot::String &err);
bool unpack_cond(const fc::Constants &k, const std::unordered_map<std::string, int> &counter_index,
		const godot::Dictionary &cd, fc::CondDef &out, godot::String &err);
bool unpack_action(const fc::Constants &k, const std::unordered_map<std::string, int> &counter_index,
		const std::unordered_map<std::string, int> &state_index,
		const std::unordered_map<std::string, int> &meter_index, const godot::Dictionary &ad, fc::ActionDef &out,
		godot::String &err);
void unpack_context(const fc::Constants &k, const godot::Dictionary &d, fc::Context &out,
		std::unordered_map<int32_t, std::string> *extra_tag_names = nullptr);
godot::Array row_to_array(const fc::LogRow &r);
godot::Dictionary side_end_to_dict(fc::Fight &f, fc::Side &s);
godot::Dictionary result_to_dict(fc::Fight &f, const fc::Result &res, bool log_enabled);

} // namespace fc_bridge
