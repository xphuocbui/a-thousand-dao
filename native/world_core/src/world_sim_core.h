#pragma once

#include "dao_do_tree_solver.hpp"
#include "world_economy_solver.hpp"
#include "world_geo_solver.hpp"
#include "world_misc_solver.hpp"
#include "world_money_solver.hpp"
#include "world_people_solver.hpp"

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/string.hpp>

#include <atomic>
#include <shared_mutex>

namespace wc {

// Lock-free single-slot acquisition guard matching DaoDoAllocator: reuses persistent scratch
// buffers on uncontended ticks (zero allocations) and falls back to local buffers on contention.
struct AtomicFlagGuard {
	std::atomic_flag &flag;
	bool acquired;

	explicit AtomicFlagGuard(std::atomic_flag &f) noexcept
			: flag(f), acquired(!f.test_and_set(std::memory_order_acquire)) {}

	~AtomicFlagGuard() {
		if (acquired) {
			flag.clear(std::memory_order_release);
		}
	}

	AtomicFlagGuard(const AtomicFlagGuard &) = delete;
	AtomicFlagGuard &operator=(const AtomicFlagGuard &) = delete;
};

} // namespace wc

// Persistent static world geography & production topology handle baked once per world.
class NativeWorldGeo : public godot::RefCounted {
	GDCLASS(NativeWorldGeo, godot::RefCounted)

public:
	bool bake(const godot::Dictionary &desc);
	bool set_event_seed(const godot::String &seed_s, const godot::PackedStringArray &prov_ids);

	godot::String get_error() const;
	int32_t get_province_count() const;

	godot::PackedInt32Array roll_province_events(
			int64_t abs_s,
			const godot::PackedByteArray &active_mod_flags,
			const godot::PackedByteArray &ev_names_utf8,
			const godot::PackedInt32Array &ev_offsets,
			const godot::PackedFloat64Array &ev_chances,
			const godot::PackedByteArray &ev_wild_mask);

	godot::Dictionary step_map_production(const godot::Dictionary &params);
	godot::Dictionary step_provinces(const godot::Dictionary &params);

protected:
	static void _bind_methods();

private:
	mutable std::shared_mutex geo_rw_mutex;
	std::atomic_flag ev_busy = ATOMIC_FLAG_INIT;
	wc::WorldGeoTopology topo;
	wc::MapProductionOutputs prod_out;
	wc::ProvincesStepOutputs prov_out;
	std::vector<int32_t> cached_own_nz_offsets;
	std::vector<int32_t> cached_own_nz_gi;
	std::vector<int32_t> ev_hits_buf;
	bool has_cached_own = false;
	godot::String error;
};

// Stateless / scratch-reusing native world simulation kernels (ADR-0015).
class WorldSimCore : public godot::RefCounted {
	GDCLASS(WorldSimCore, godot::RefCounted)

public:
	godot::Dictionary step_money_npcs(const godot::Dictionary &params);

	godot::Dictionary apply_mission_payouts_and_sum(
			const godot::PackedFloat64Array &purses,
			const godot::PackedFloat64Array &old_purses,
			const godot::PackedInt32Array &soa_s5,
			const godot::PackedFloat64Array &miss_pay_s5,
			const godot::PackedByteArray &alive_mask);

	double sum_living_purses(
			const godot::PackedFloat64Array &purses,
			const godot::PackedByteArray &alive_mask);

	godot::Dictionary step_economy_markets(const godot::Dictionary &params);

	godot::Dictionary step_trade_compose(
			const godot::PackedFloat64Array &pool_in,
			const godot::PackedFloat64Array &own_in,
			const godot::PackedFloat64Array &imp_in,
			const godot::PackedFloat64Array &sold_in,
			const godot::PackedFloat64Array &bought_in,
			const godot::PackedFloat64Array &uval_in,
			double draw,
			double exports,
			double dust,
			bool need_ex);

	godot::Dictionary step_sect_attitudes(const godot::Dictionary &params);
	godot::Dictionary step_cave_abode(const godot::Dictionary &params);
	godot::Dictionary step_s2_people_batch(const godot::Dictionary &params);
	godot::Dictionary recompute_talent_place(const godot::Dictionary &params);

protected:
	static void _bind_methods();

private:
	std::atomic_flag money_busy = ATOMIC_FLAG_INIT;
	std::atomic_flag miss_busy = ATOMIC_FLAG_INIT;
	std::atomic_flag econ_busy = ATOMIC_FLAG_INIT;
	std::atomic_flag compose_busy = ATOMIC_FLAG_INIT;
	std::atomic_flag sect_busy = ATOMIC_FLAG_INIT;
	std::atomic_flag abode_busy = ATOMIC_FLAG_INIT;
	std::atomic_flag s2_busy = ATOMIC_FLAG_INIT;
	std::atomic_flag tp_busy = ATOMIC_FLAG_INIT;
	wc::MoneyNpcOutputs money_out;
	wc::MissionPayoutResult miss_out;
	wc::EconomyMarketOutputs econ_out;
	wc::ComposeOutput compose_out;
	wc::SectAttitudesOutputs sect_out;
	wc::CaveAbodeOutputs abode_out;
	wc::S2PeopleOutputs s2_out;
	wc::TalentPlaceOutputs tp_out;
};

// Persistent static Đạo Đồ CSR handle baked once per DaoDoTree (Kernel 7A, ADR-0015).
class NativeDaoDoTree : public godot::RefCounted {
	GDCLASS(NativeDaoDoTree, godot::RefCounted)

public:
	bool bake(const godot::Dictionary &desc);
	godot::String get_error() const;
	int32_t get_node_count() const;

	godot::PackedInt32Array path_to(
			const godot::PackedInt32Array &open_nodes,
			int32_t target_id,
			int32_t block_mask,
			const godot::PackedFloat64Array &area_scales,
			double road_purity,
			double purity_price);

	godot::Dictionary sum_plain_mods(
			const godot::PackedInt32Array &open_nodes,
			const godot::PackedFloat64Array &area_scales,
			const godot::PackedFloat64Array &units_by_stat_idx);

protected:
	static void _bind_methods();

private:
	mutable std::shared_mutex tree_rw_mutex;
	std::atomic_flag path_busy = ATOMIC_FLAG_INIT;
	std::atomic_flag mod_busy = ATOMIC_FLAG_INIT;
	wc::DaoDoTreeData tree;
	wc::DaoDoPathScratch path_scratch;
	wc::DaoDoModScratch mod_scratch;
	wc::DaoDoModSumsOutput mod_out;
	std::vector<int32_t> path_out;
	godot::String error;
};
