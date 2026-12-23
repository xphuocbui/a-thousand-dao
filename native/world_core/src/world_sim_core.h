#pragma once

#include "dao_do_tree_solver.hpp"
#include "world_agency_solver.hpp"
#include "world_economy_solver.hpp"
#include "world_geo_solver.hpp"
#include "world_misc_solver.hpp"
#include "world_money_solver.hpp"
#include "world_people_solver.hpp"

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/string.hpp>

#include <atomic>
#include <deque>
#include <memory>
#include <mutex>
#include <shared_mutex>
#include <string>
#include <unordered_map>

namespace wc_bridge {
void init_godot_key_cache();
void clear_godot_key_cache();
} // namespace wc_bridge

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
	godot::Dictionary patch_place_territories(
			const godot::PackedStringArray &place_ids,
			const godot::PackedStringArray &new_territory_ids);
	godot::Dictionary patch_site_grades(const godot::Dictionary &params);

	godot::String get_error() const;
	int32_t get_province_count() const;
	int32_t get_territory_count() const;
	godot::PackedStringArray get_territory_names() const;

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
	std::vector<int32_t> ev_hits_buf;
	bool has_cached_own = false;
	godot::String error;
};

// Stateless / scratch-reusing native world simulation kernels (ADR-0015).
class WorldSimCore : public godot::RefCounted {
	GDCLASS(WorldSimCore, godot::RefCounted)

public:
	godot::Dictionary step_money_npcs(const godot::Dictionary &params);
	void evict_money_cache(int64_t db_id);
	godot::Dictionary step_money_npcs_cached(const godot::Dictionary &params);
	godot::Dictionary flush_money_purses_cached(const godot::Dictionary &params);
	godot::PackedFloat64Array get_money_cached_purses(int64_t db_id);

	godot::Dictionary apply_mission_payouts_and_sum(
			const godot::PackedFloat64Array &purses,
			const godot::PackedFloat64Array &old_purses,
			const godot::PackedInt32Array &soa_s5,
			const godot::PackedFloat64Array &miss_pay_s5,
			const godot::PackedByteArray &alive_mask);

	double sum_living_purses(
			const godot::PackedFloat64Array &purses,
			const godot::PackedByteArray &alive_mask,
			double init_sum = 0.0);
	double sum_living_purses_packed(
			const godot::PackedFloat64Array &purses,
			const godot::PackedByteArray &alive_mask,
			double init_sum = 0.0);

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

	godot::Dictionary step_sect_attitudes(
			const godot::Dictionary &params,
			const godot::Dictionary &extra = godot::Dictionary());
	godot::Dictionary step_cave_abode(const godot::Dictionary &params);
	godot::Dictionary step_cave_abode_cached(const godot::Dictionary &params);
	godot::Dictionary step_s2_people_batch(const godot::Dictionary &params);
	void evict_s2_cache(int64_t db_id);
	godot::Dictionary step_s2_people_cached(const godot::Dictionary &params);
	godot::Dictionary recompute_talent_place(const godot::Dictionary &params);

	// Phase 3 Story 3.3b Native Agency Kernels (ADR-0017).
	godot::Dictionary build_travel_cost_matrix(const godot::Dictionary &params);
	bool register_travel_matrix(const godot::Dictionary &params);
	godot::PackedInt32Array agency_step_travelers_batch(
			const godot::String &cache_key,
			const godot::PackedInt32Array &o_idx,
			const godot::PackedInt32Array &d_idx,
			const godot::PackedInt32Array &realm,
			const godot::PackedInt32Array &elapsed,
			const godot::PackedInt32Array &total);
	godot::Dictionary agency_step_active_travelers(const godot::Dictionary &params);
	godot::Dictionary agency_eval_due_batch(const godot::Dictionary &params);
	godot::Dictionary agency_filter_due_batch(const godot::Dictionary &params);
	godot::Dictionary agency_score_and_plan_batch(const godot::Dictionary &params);
	godot::Dictionary agency_build_coloc_shortlists(const godot::Dictionary &params);
	godot::PackedInt32Array compute_string_lex_ranks(const godot::PackedStringArray &keys);
	godot::PackedInt32Array compute_lex_ranks_from_bytes(
			const godot::PackedByteArray &bytes,
			const godot::PackedInt32Array &offsets);
	godot::Dictionary build_pid_tables(const godot::PackedStringArray &keys, int64_t phase_prefix_hash);

	// Phase 3 Story 3.3b Part 3: Cached C++ Agency World State Kernels (zero per-season marshaling).
	void evict_agency_cache(int64_t db_id);
	godot::Dictionary agency_sync_state(const godot::Dictionary &params);
	godot::Dictionary agency_step_travelers_cached(const godot::Dictionary &params);
	godot::Dictionary agency_eval_and_commit_cached(const godot::Dictionary &params);
	godot::Dictionary agency_coloc_cached(const godot::Dictionary &params);
	godot::Dictionary agency_resolve_coloc_chunk(const godot::Dictionary &params);
	godot::Dictionary collect_war_enemies_by_sect(const godot::Variant &world_wars_v, const godot::Dictionary &sects_tbl) const;
	godot::PackedInt32Array agency_find_vowed_dao_bond_slots(int64_t db_id, const godot::Array &slot_recs);
	bool agency_coloc_chunk_supports_elo() const { return true; }
	godot::Dictionary build_static_place_cache(
			const godot::Dictionary &places_tbl,
			const godot::Dictionary &markets_tbl,
			const godot::PackedStringArray &canon_sr_names);

	// Phase 4 Wave 4D: Fast C++17 Save-Load Validation, Hydration, Talisman/People Migration,
	// S11 Event Pruning Scan & Milestone Wanderer Protégé Location Scan.
	bool contains_object_variant(const godot::Variant &v);
	godot::String validate_db_dict(
			const godot::Dictionary &raw_db,
			const godot::PackedStringArray &table_names);
	godot::Dictionary pack_tech_pool(const godot::Dictionary &tables, bool copy_tables);
	godot::String expand_tech_pool(const godot::Dictionary &tables, const godot::Array &tech_pool);
	godot::Dictionary scan_items_for_talisman_migration(const godot::Dictionary &items_tbl);
	void hydrate_events_table(const godot::Dictionary &events_tbl, const godot::Array &ev_tk);
	void hydrate_items_table(
			const godot::Dictionary &items_tbl,
			const godot::Dictionary &tech_defs,
			const godot::Array &cp_defs,
			const godot::Array &art_defs,
			bool share_defs);
	void hydrate_people_table(
			const godot::Dictionary &people_tbl,
			const godot::Dictionary &tech_defs,
			bool share_defs,
			const godot::Dictionary &extra_pools = godot::Dictionary());
	godot::Dictionary scan_people_for_load_migration(
			const godot::Dictionary &people_tbl,
			const godot::Dictionary &tree_nodes_map,
			const godot::String &tree_baseline,
			const godot::String &player_id,
			const godot::Dictionary &owners_with_reserved);
	godot::Dictionary scan_prune_old_events_candidates(
			const godot::Dictionary &events_tbl,
			int32_t year,
			const godot::String &player_id,
			int32_t keep_years,
			int32_t agency_keep_years);
	godot::Dictionary collect_protege_by_loc(
			const godot::Array &living_raw,
			const godot::Dictionary &need_locs);
	godot::Dictionary collect_milestone_lookup_cache(
			const godot::Dictionary &sects_tbl,
			const godot::Dictionary &people_tbl,
			const godot::Array &living_raw,
			const godot::Dictionary &need_protege_sects,
			const godot::Dictionary &need_protege_locs,
			const godot::Dictionary &need_elder_sects);
	godot::Array apply_coloc_v2_postpass(
			const godot::Dictionary &events_tbl,
			const godot::Dictionary &people_tbl,
			const godot::Array &event_ids,
			const godot::Dictionary &ties_tbl = godot::Dictionary(),
			const godot::Dictionary &tie_pair = godot::Dictionary());
	godot::Dictionary apply_coloc_v2_postpass_full(
			const godot::Dictionary &events_tbl,
			const godot::Dictionary &people_tbl,
			const godot::Array &event_ids,
			int32_t year,
			int32_t season,
			int32_t abs_season,
			const godot::Dictionary &ties_tbl = godot::Dictionary(),
			const godot::Dictionary &tie_pair = godot::Dictionary());
	godot::Dictionary prefill_coloc_slot_elo(
			const godot::Array &slot_recs,
			const godot::Dictionary &ratings_tbl,
			const godot::PackedInt32Array &trig_asl,
			const godot::PackedInt32Array &trig_bsl,
			const godot::Dictionary &prov_cache,
			int32_t max_rl,
			const godot::PackedFloat64Array &slot_elo_in,
			const godot::PackedByteArray &slot_has_elo_in);
	godot::Dictionary run_tie_hook_pass(
			const godot::Dictionary &hook_map,
			const godot::Dictionary &hook_by_pid,
			const godot::Dictionary &people_tbl,
			const godot::Dictionary &places_tbl,
			const godot::Dictionary &holders,
			const godot::Array &marked,
			int32_t season,
			int32_t slice_k,
			bool full_pass,
			double d_pct,
			double m_pct);
	godot::Dictionary flush_s2_dirty_slots(const godot::Dictionary &params);
	godot::Dictionary milestone_eval_ready_bucket(const godot::Dictionary &params);
	godot::Dictionary milestone_commit_events_batch(const godot::Dictionary &params);
	godot::Dictionary collect_watched_people(
			const godot::Dictionary &people_tbl,
			const godot::Dictionary &world_view = godot::Dictionary());
	godot::Dictionary collect_watched_people_fast(const godot::Dictionary &params);
	godot::Dictionary prune_expired_event_state(const godot::Dictionary &params);
	godot::Array scan_gc_mundane_items(
			const godot::Dictionary &owner_ix,
			const godot::Dictionary &items_tbl,
			const godot::Dictionary &people_tbl,
			const godot::Dictionary &living_tbl,
			const godot::Dictionary &places_tbl,
			int32_t year,
			int32_t decay_wait);
	godot::Dictionary filter_prune_event_candidates(
			const godot::Array &candidates,
			const godot::PackedStringArray &cand_types,
			const godot::Array &cand_datas,
			const godot::Dictionary &people_tbl,
			const godot::Dictionary &protected_events,
			const godot::Dictionary &protected_entities,
			const godot::Dictionary &active_arc_ids,
			const godot::Dictionary &active_arc_event_ids,
			const godot::Dictionary &obs_watched_ids);
	godot::Dictionary scan_dead_compaction_candidates(
			const godot::Dictionary &dead_uncompacted,
			const godot::Dictionary &people_tbl,
			const godot::Dictionary &obs_watched_ids,
			int32_t year,
			int32_t retain_full_years);
	godot::Dictionary collect_tie_cause_events(const godot::Dictionary &ties_tbl);
	int32_t prune_events_bulk(
			const godot::Dictionary &events_tbl,
			const godot::Dictionary &event_index,
			bool event_index_ok,
			const godot::Array &event_ids);
	godot::Dictionary scan_procedural_marriage_buckets(const godot::Dictionary &params);
	godot::PackedStringArray filter_npc_event_pulses(
			const godot::PackedStringArray &c_pids,
			const godot::PackedStringArray &sampled_ids,
			int64_t h_pulse_pref,
			int32_t abs_season,
			double p_npc0);
	godot::PackedFloat64Array scatter_econ_mults_to_slots(
			const godot::Array &slot_recs,
			const godot::Array &econ_recs,
			const godot::PackedInt32Array &econ_slots,
			const godot::PackedFloat64Array &econ_mults,
			const godot::Dictionary &pslot_map,
			godot::PackedFloat64Array out_by_slot);
	godot::PackedByteArray gather_s2_soa_and_mark_age_dirty(
			const godot::PackedInt32Array &seg_soa_slot,
			const godot::Array &slot_recs,
			godot::PackedByteArray s2_age_dirty,
			godot::Array out_soa_recs);
	godot::Dictionary collect_recent_beat_pids(
			const godot::Dictionary &events_tbl,
			const godot::Array &event_ids);
	godot::Dictionary milestone_pick_kinds_batch(
			const godot::Dictionary &people_tbl,
			const godot::PackedStringArray &to_launch,
			int32_t season_abs,
			int32_t max_forged_npc,
			double ruin_pilg_mult,
			const godot::Array &milestone_kinds_cfg = godot::Array());
	godot::Dictionary pack_agency_eval_inputs(const godot::Dictionary &params);
	godot::Dictionary collect_top50_rating_pids(
			const godot::Dictionary &ratings_tbl,
			const godot::Dictionary &people_tbl,
			int32_t cutoff);
	godot::PackedInt32Array milestone_spring_scan_realm3(
			const godot::PackedInt32Array &s2_rlm,
			const godot::PackedByteArray &s2_fl,
			const godot::PackedStringArray &slot_ids,
			const godot::Dictionary &tracked);
	godot::Dictionary gather_money_old_purses(
			const godot::Array &soa_recs,
			godot::PackedFloat64Array soa_old_purses,
			godot::PackedByteArray alive_mask,
			bool check_dead,
			bool has_lt_key);
	void apply_purse_writes_batch(
			const godot::Array &soa_recs,
			const godot::PackedFloat64Array &final_purses,
			const godot::PackedInt32Array &changed_indices);
	godot::PackedFloat64Array apply_econ_fields_batch(
			const godot::Array &econ_recs,
			const godot::PackedFloat64Array &econ_mult,
			double prov_max,
			const godot::PackedInt32Array &econ_slots = godot::PackedInt32Array(),
			godot::PackedFloat64Array s2_prov_sb_mult = godot::PackedFloat64Array());
	godot::Dictionary gather_s2_post_arrays(
			const godot::Array &slot_recs,
			const godot::PackedInt32Array &soa_slot,
			bool multi_seg,
			const godot::PackedInt32Array &acc_loose_slots,
			const godot::PackedInt32Array &acc_beast_slots,
			const godot::PackedInt32Array &acc_fam_elig,
			const godot::PackedInt32Array &acc_fam_child,
			const godot::PackedInt32Array &acc_fam_parent,
			bool track_families);
	godot::Dictionary filter_npc_event_candidates(
			const godot::Array &cand_meta,
			const godot::String &pid,
			int32_t abs_season,
			double npc_tam_ma,
			double w_unit,
			bool has_pctx,
			const godot::Dictionary &p_fw,
			const godot::Dictionary &p_fl,
			const godot::Dictionary &p_lf);
	godot::Dictionary pack_map_production_inputs(const godot::Dictionary &params);
	godot::Dictionary commit_map_production_writeback(const godot::Dictionary &params);
	godot::Dictionary collect_milestone_lookup_cache_cached(
			int64_t db_id,
			const godot::Array &slot_recs,
			const godot::PackedStringArray &slot_ids,
			const godot::PackedInt32Array &dirty_slots,
			const godot::Dictionary &need_protege_sects,
			const godot::Dictionary &need_protege_locs,
			const godot::Dictionary &need_elder_sects);
	void sync_agency_purses_from_s7(
			int64_t db_id,
			const godot::PackedInt32Array &soa_slot,
			const godot::PackedFloat64Array &final_purses,
			const godot::Dictionary &head_upd);
	godot::Dictionary arc_phase1_filter_batch(const godot::Dictionary &params);
	godot::Dictionary gather_auction_region_pools(
			const godot::Array &slot_recs,
			const godot::PackedByteArray &s2_flags,
			const godot::PackedInt32Array &s2_reg_idx,
			const godot::PackedByteArray &wanted_reg_mask,
			const godot::PackedStringArray &reg_ids);
	godot::String dao_lineage_pick_evict(
			const godot::Dictionary &lineages,
			const godot::Dictionary &people_tbl,
			const godot::String &player_id);
	godot::PackedInt32Array build_living_slots(
			const godot::Dictionary &living,
			const godot::Dictionary &pslot);
	godot::Dictionary arc_sample_o1_candidates(const godot::Dictionary &params);
	godot::Variant arc_stage_commit_native(const godot::Dictionary &params);
	godot::Dictionary step_s2_people_batch_inplace(const godot::Dictionary &params, godot::Dictionary io_bufs);
	godot::PackedInt32Array count_s2_living_realms(
			const godot::PackedInt32Array &living_slots,
			const godot::PackedByteArray &flags,
			const godot::PackedInt32Array &realm);
	godot::Dictionary scan_rating_refresh_fast(
			const godot::Array &living_recs,
			const godot::Dictionary &ratings_tbl,
			const godot::Dictionary &items_tbl,
			const godot::Dictionary &people_tbl,
			const godot::String &data_version,
			int32_t max_realm,
			int32_t season_key,
			int32_t now_season,
			double spy,
			double natal_sig_step,
			const godot::Dictionary &sig_fp_cache,
			const godot::Dictionary &collect_opts = godot::Dictionary());

	// Wave 4 Native Ties & EventEngine Kernels.
	godot::Dictionary ties_hook_pass_cached(const godot::Dictionary &params);
	godot::Dictionary event_pulse_prefilter(const godot::Dictionary &params);
	godot::Dictionary event_filter_cand_meta(const godot::Dictionary &params);

	// Wave 5.5 Native S11 Pruning Kernels.
	godot::PackedStringArray scan_living_item_clutter(const godot::Dictionary &params);
	int32_t sync_event_index_inc(const godot::Dictionary &params);
	godot::Dictionary collect_aged_event_candidates(const godot::Dictionary &params);

	// Wave 5.5 Focused C++17 Batch: Ties sweep/harden filter, EventEngine NPC batch filter, Streaming Canonical SHA-256.
	godot::Variant ties_sweep_and_harden_batch(const godot::Dictionary &params);
	godot::Dictionary event_filter_npc_batch(const godot::Dictionary &params);
	godot::String canonical_sha256(const godot::Variant &v, bool strip_top_frontend = false);

	// Wave 6 C++17 Batch: S7b non-artifact auction bidder filter/scoring, S8.3 relational lull & launch scan.
	godot::Dictionary auction_filter_non_artifact_bidders(const godot::Dictionary &params);
	godot::Dictionary milestone_scan_lull_and_launch(const godot::Dictionary &params);

	// Wave 7 Batch 1 C++17 Kernels: Artifact Stage-1/2A pre-filter, S8 CastLife batch scenario matcher.
	godot::Dictionary auction_filter_artifact_stage1(const godot::Dictionary &params);
	godot::Dictionary cast_life_match_scenarios_batch(const godot::Dictionary &params);

	// Wave 8 Batch 2 C++17 Kernels: S2 age flush, S8 procedural marriage selection, TTDB v2 binary save codec.
	godot::Dictionary flush_s2_ages_native(
			const godot::Array &slot_recs,
			const godot::PackedInt32Array &living_slots,
			const godot::PackedFloat64Array &age_buf,
			godot::PackedByteArray age_dirty,
			const godot::PackedFloat64Array &realm_lifespans = godot::PackedFloat64Array());
	godot::Dictionary procedural_marriages_select_pairs(const godot::Dictionary &params);
	godot::Dictionary encode_ttdb_v2(const godot::Variant &data);
	godot::Variant decode_ttdb_v2(
			const godot::PackedByteArray &bytes,
			int64_t max_uncompressed_bytes = 268435456);

	// Wave 9 C++17 Batch: Resident MoneyWorldCache (OPT-15B), S11 tie-cause scan,
	// S8.3 tier-context builder, and OPT-16C bilingual prose composer batch renderer.
	void invalidate_money_world_cache(int64_t db_id);
	godot::Dictionary money_world_cache_sync_and_step(const godot::Dictionary &params);
	godot::Dictionary scan_tie_cause_events_native(
			const godot::Dictionary &ties_tbl,
			const godot::Dictionary &event_ids_filter = godot::Dictionary());
	godot::Dictionary build_tier_context_native(const godot::Dictionary &params);
	bool prose_register_bilingual_banks(
			const godot::String &cache_key,
			const godot::Dictionary &en_bank,
			const godot::Dictionary &vi_bank,
			const godot::Dictionary &pair_bank = godot::Dictionary());
	void evict_prose_cache(const godot::String &cache_key = godot::String());
	godot::Dictionary prose_compose_bilingual_batch(const godot::Dictionary &params);

	// Wave 10 C++17 Batch: Resident incremental TieCauseCache (S11), standalone ties_hook_pass_batch (S8b),
	// plus enhancements to auction_filter_artifact_stage1, money_world_cache_sync_and_step,
	// flush_money_purses_cached, and step_cave_abode_cached.
	void evict_tie_cause_cache(int64_t db_id);
	godot::Dictionary tie_cause_cache_sync_and_scan(
			int64_t db_id,
			const godot::Dictionary &ties_tbl,
			const godot::PackedStringArray &dirty_rids,
			const godot::PackedStringArray &removed_rids,
			bool force_full = false);
	void evict_tie_hook_cache(int64_t db_id);
	godot::Dictionary ties_hook_pass_batch(const godot::Dictionary &params);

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
	std::atomic_flag ag_eval_busy = ATOMIC_FLAG_INIT;
	std::atomic_flag ag_filter_busy = ATOMIC_FLAG_INIT;
	std::atomic_flag ag_plan_busy = ATOMIC_FLAG_INIT;
	std::atomic_flag ag_coloc_busy = ATOMIC_FLAG_INIT;
	std::atomic_flag ag_step_busy = ATOMIC_FLAG_INIT;
	std::atomic_flag ag_act_step_busy = ATOMIC_FLAG_INIT;
	std::mutex travel_cache_mutex;
	std::unordered_map<std::string, std::shared_ptr<wc::AgencyTravelMatrix>> travel_cache;
	std::deque<std::string> travel_cache_order;
	struct AgencyGodotCache;
	struct MoneyWorldCache;
	struct S2WorldCache;
	struct ProseBilingualBankCache;
	struct TieCauseCacheEntry;
	struct TieHookBatchCache;
	std::mutex agency_cache_mutex;
	std::unordered_map<int64_t, std::shared_ptr<wc::AgencyWorldState>> agency_cache;
	std::unordered_map<int64_t, std::shared_ptr<AgencyGodotCache>> agency_gd_cache;
	std::deque<int64_t> agency_cache_order;
	std::mutex money_cache_mutex;
	std::unordered_map<int64_t, std::shared_ptr<MoneyWorldCache>> money_cache;
	std::deque<int64_t> money_cache_order;
	std::mutex s2_cache_mutex;
	std::unordered_map<int64_t, std::shared_ptr<S2WorldCache>> s2_cache;
	std::deque<int64_t> s2_cache_order;
	std::mutex prose_cache_mutex;
	std::unordered_map<std::string, std::shared_ptr<ProseBilingualBankCache>> prose_cache;
	std::deque<std::string> prose_cache_order;
	std::mutex tie_cause_cache_mutex;
	std::unordered_map<int64_t, std::shared_ptr<TieCauseCacheEntry>> tie_cause_cache;
	std::deque<int64_t> tie_cause_cache_order;
	std::mutex tie_hook_cache_mutex;
	std::unordered_map<int64_t, std::shared_ptr<TieHookBatchCache>> tie_hook_cache;
	std::deque<int64_t> tie_hook_cache_order;
	struct AgencyKeyPool;
	std::unique_ptr<AgencyKeyPool> ag_keys;
	std::mutex ag_keys_mutex;
	const AgencyKeyPool &get_ag_keys();
	std::mutex mp_key_mutex;
	godot::PackedStringArray mp_res_names_cached;
	std::vector<godot::Variant> mp_res_keys_cached;
	godot::PackedStringArray mp_good_names_cached;
	std::vector<godot::Variant> mp_good_keys_cached;
	std::shared_ptr<wc::AgencyWorldState> get_or_create_agency_state(int64_t db_id, std::shared_ptr<AgencyGodotCache> *out_gd = nullptr);
	std::shared_ptr<wc::AgencyWorldState> find_agency_state(int64_t db_id, std::shared_ptr<AgencyGodotCache> *out_gd = nullptr);
	std::shared_ptr<MoneyWorldCache> get_or_create_money_cache(int64_t db_id);
	std::shared_ptr<MoneyWorldCache> find_money_cache(int64_t db_id);
	std::shared_ptr<S2WorldCache> get_or_create_s2_cache(int64_t db_id);
	std::shared_ptr<TieCauseCacheEntry> get_or_create_tie_cause_cache(int64_t db_id);
	std::shared_ptr<TieHookBatchCache> get_or_create_tie_hook_cache(int64_t db_id);

public:
	WorldSimCore();
	~WorldSimCore();

private:
	std::vector<int32_t> ag_step_hop_scratch;
	std::vector<int32_t> ag_step_out_buf;
	wc::MoneyNpcOutputs money_out;
	wc::MissionPayoutResult miss_out;
	wc::EconomyMarketOutputs econ_out;
	wc::ComposeOutput compose_out;
	wc::SectAttitudesOutputs sect_out;
	wc::CaveAbodeOutputs abode_out;
	wc::S2PeopleOutputs s2_out;
	wc::TalentPlaceOutputs tp_out;
	wc::AgencyEvalDueOutputs ag_eval_out;
	wc::AgencyFilterDueOutputs ag_filter_out;
	wc::AgencyScoreAndPlanOutputs ag_plan_out;
	wc::AgencyColocOutputs ag_coloc_out;
	wc::AgencyStepActiveTravelersOutputs ag_act_step_out;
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
