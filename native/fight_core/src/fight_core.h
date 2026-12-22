#pragma once

#include "build_compiler.hpp"
#include "fight_engine.hpp"
#include "pack_common.hpp"
#include "rating_batch.hpp"

#include <godot_cpp/classes/ref.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/string.hpp>

#include <atomic>
#include <memory>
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
	std::shared_ptr<fc::Profile> p_shared;
	fc::Profile &p;
	godot::String error;

	NativeProfile() : p_shared(std::make_shared<fc::Profile>()), p(*p_shared) {}

	godot::String get_error() const { return error; }

protected:
	static void _bind_methods();
};

// Immutable pre-compiled combat library (arts, items, sets, effects, constants; safe to share across threads).
class NativeLibrary : public godot::RefCounted {
	GDCLASS(NativeLibrary, godot::RefCounted)

public:
	fc::build::LibraryData lib;
	godot::String error;

	godot::String get_error() const { return error; }

protected:
	static void _bind_methods();
};

// Immutable pre-scaled rating ladder across all realms (safe to share across threads once packed).
class NativeLadder : public godot::RefCounted {
	GDCLASS(NativeLadder, godot::RefCounted)

public:
	fc::LadderData data;
	godot::String error;

	godot::String get_error() const { return error; }
	int get_k_min() const { return data.k_min; }
	int get_k_max() const { return data.k_max; }
	int get_rung_div() const { return data.rung_div; }
	int get_realm_count() const { return data.realm_count(); }

protected:
	static void _bind_methods();
};

// Thread-safe cooperative cancellation token for native std::thread batch calls.
class NativeBatchCancel : public godot::RefCounted {
	GDCLASS(NativeBatchCancel, godot::RefCounted)

public:
	std::atomic<bool> flag{ false };

	void cancel() { flag.store(true, std::memory_order_release); }
	void reset() { flag.store(false, std::memory_order_release); }
	bool is_cancelled() const { return flag.load(std::memory_order_acquire); }

protected:
	static void _bind_methods();
};

// One-call fight core boundary (ADR-0015): pack constants/profiles once, run a whole fight or batch per call.
class FightCore : public godot::RefCounted {
	GDCLASS(FightCore, godot::RefCounted)

public:
	godot::Ref<NativeConstants> pack_constants(const godot::Dictionary &k);
	godot::Ref<NativeProfile> pack_profile(const godot::Ref<NativeConstants> &k, const godot::Dictionary &p);
	godot::Ref<NativeLibrary> pack_library(const godot::Ref<NativeConstants> &k, const godot::Dictionary &lib_dict);
	godot::Ref<NativeProfile> compile_build_file(const godot::Ref<NativeConstants> &k,
			const godot::Ref<NativeLibrary> &lib, const godot::Dictionary &build_file);
	godot::Ref<NativeProfile> patch_natal_profile(const godot::Ref<NativeConstants> &k,
			const godot::Ref<NativeLibrary> &lib, const godot::Ref<NativeProfile> &base_profile, double new_l3,
			bool patch_ward, double new_w_l1, double new_ws_base, double new_we, double new_w_block,
			bool patch_body, double new_b_l1, double new_b_block);
	godot::Dictionary inspect_profile_natal_fields(const godot::Ref<NativeProfile> &prof) const;
	godot::Ref<NativeProfile> scale_profile_rung(const godot::Ref<NativeProfile> &base_profile, double g);
	godot::Ref<NativeLadder> pack_ladder(const godot::Ref<NativeConstants> &k, const godot::Array &typical_profiles,
			const godot::Array &ladders, int k_max, int rung_div, int k_min = 0x7FFFFFFF);
	godot::PackedFloat64Array rng_probe(int64_t seed, int n);
	int64_t stable_hash_probe(const godot::String &s) const;
	godot::PackedInt64Array pair_seeds_batch(int64_t game_seed, int64_t season, const godot::PackedStringArray &a_ids,
			const godot::PackedStringArray &b_ids, const godot::PackedInt32Array &indices) const;
	bool is_debug_build() const;
	godot::Dictionary run(const godot::Ref<NativeProfile> &a, const godot::Ref<NativeProfile> &b,
			const godot::Ref<NativeConstants> &k, int64_t seed, bool fixed_order, const godot::Dictionary &setup,
			bool log_enabled);
	godot::PackedFloat64Array run_pairs_batch(const godot::Ref<NativeConstants> &k, const godot::Array &profiles,
			const godot::PackedInt32Array &a_idx, const godot::PackedInt32Array &b_idx,
			const godot::PackedInt64Array &seeds, const godot::PackedByteArray &as_a, int threads,
			const godot::Ref<NativeBatchCancel> &cancel = godot::Ref<NativeBatchCancel>());
	godot::Array run_panels_batch(const godot::Ref<NativeConstants> &k, const godot::Ref<NativeLadder> &ladder,
			const godot::Array &jobs, const godot::Dictionary &knobs, int64_t game_seed, int64_t season, int threads,
			const godot::Ref<NativeBatchCancel> &cancel = godot::Ref<NativeBatchCancel>());
	godot::Dictionary run_mirrors_batch(const godot::Ref<NativeConstants> &k, const godot::Array &profiles,
			const godot::PackedInt32Array &a_idx, const godot::PackedInt32Array &b_idx,
			const godot::PackedInt64Array &seeds, const godot::PackedByteArray &swap_sides, int threads,
			const godot::Ref<NativeBatchCancel> &cancel = godot::Ref<NativeBatchCancel>());
	// Persistent native FighterRegistry + handle-addressed batch runners (zero per-stride Object/Dict marshaling).
	godot::PackedInt32Array upsert_fighters_packed(const godot::Ref<NativeConstants> &k, int64_t world_id,
			const godot::PackedInt64Array &key_hashes, const godot::Array &profiles);
	int32_t clear_fighter_registry(int64_t world_id = -1);
	int32_t get_fighter_registry_size() const;
	godot::PackedFloat64Array run_pairs_by_handle(const godot::Ref<NativeConstants> &k,
			const godot::PackedInt32Array &a_handles, const godot::PackedInt32Array &b_handles,
			const godot::PackedInt64Array &seeds, const godot::PackedByteArray &as_a, int threads,
			const godot::Ref<NativeBatchCancel> &cancel = godot::Ref<NativeBatchCancel>());
	godot::Array run_panels_by_handle(const godot::Ref<NativeConstants> &k, const godot::Ref<NativeLadder> &ladder,
			const godot::PackedInt32Array &handles, const godot::PackedStringArray &ids,
			const godot::PackedInt32Array &realms, const godot::PackedByteArray &warms,
			const godot::PackedInt32Array &start_ks, const godot::PackedByteArray &coarses,
			const godot::Array &counts_arr, const godot::Dictionary &knobs, int64_t game_seed, int64_t season,
			int threads, const godot::Ref<NativeBatchCancel> &cancel = godot::Ref<NativeBatchCancel>());
	godot::Dictionary run_mirrors_by_handle(const godot::Ref<NativeConstants> &k,
			const godot::PackedInt32Array &a_handles, const godot::PackedInt32Array &b_handles,
			const godot::PackedInt64Array &seeds, const godot::PackedByteArray &swap_sides, int threads,
			const godot::Ref<NativeBatchCancel> &cancel = godot::Ref<NativeBatchCancel>());

protected:
	static void _bind_methods();
};

// Shared conversion helpers used by both FightCore and DEBUG_ENABLED FightProbe so formats never drift.
namespace fc_bridge {

void init_godot_key_cache();
void clear_godot_key_cache();
void init_runtime_services();
void shutdown_runtime_services();
std::shared_ptr<fc::BatchThreadPool> get_batch_pool();
std::shared_ptr<fc::FighterRegistry> get_fighter_registry();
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
