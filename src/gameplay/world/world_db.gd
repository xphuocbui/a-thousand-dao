class_name WorldDB
extends RefCounted
## The world database: every person, sect, place, region, item and event, keyed by id.
## Tables and id prefixes: people "p", sects "s", places "l", regions "r", items "i", events "e".

signal record_added(table: String, record_id: String)
signal event_logged(event_id: String)

const _TextNorm := preload("res://src/core/text_norm.gd")

## Table names mapped to their single-character id prefixes.
const TABLES := {
	"people": "p",
	"sects": "s",
	"places": "l",
	"regions": "r",
	"items": "i",
	"events": "e",
	"ratings": "q",
	"standing": "y",
	"world": "w",
	"money": "m",
	"markets": "k",
	"ties": "t",
	"provinces": "v",
	"event_flags": "f",
	"event_followups": "u",
	"event_stories": "a",
	"event_meta": "g",
	"quests": "d",
	"quest_boards": "b",
	"quest_meta": "h",
	"auctions": "c",
	"great_projects": "x"
}

var _tables: Dictionary = {}
var _next_id: Dictionary = {}
## Entity id -> Array of event ids that mention it (lazily built after [method from_dict]).
var _event_index: Dictionary = {}
var _event_index_on: bool = true
## Living people (id -> record) in table insertion order; lazily rebuilt when stale.
var _living: Dictionary = {}
var _living_ok: bool = true; var _replaced_person_ids: Dictionary = {}
## Cached id of the living player record for O(1) S1 lookup.
var _player_id: String = ""
var _player_id_ok: bool = true
## Lazy owner index: owner_id -> {item_id: true}, inverse `_item_owner_of`, and insertion order `_ord`.
var _owner_ix: Dictionary = {}
var _item_owner_of: Dictionary = {}
var _ord: Dictionary = {}
var _ord_next: int = 0
var _ix_on: bool = false
## Lazy tie index: person_id -> {tie_id: true}, pair key -> tie_id, hook map, and inverse `_tie_meta`.
var _tie_ix: Dictionary = {}
var _tie_pair: Dictionary = {}
var _tie_hook: Dictionary = {}
var _tie_hook_ix: Dictionary = {}
var _tie_meta: Dictionary = {}
var _hook_dirty: Dictionary = {}
var _kids_ix: Dictionary = {}
var _parent_of: Dictionary = {}
var _co_kids_ix: Dictionary = {}
var _co_parent_of: Dictionary = {}
var _kids_on: bool = false
## Lazy living same-clan index: normalized clan_id -> {person_id: true}, plus inverse `_clan_of`.
var _clan_ix: Dictionary = {}
var _clan_of: Dictionary = {}
var _clan_on: bool = false
var _tie_on: bool = false
## Lazy index of Lost items (`item_id -> true`) for O(k) Spring decay (ADR-0014).
var _lost_ix: Dictionary = {}
var _lost_on: bool = false
## Lazy index of named items (`named_id -> {item_id: true}`) plus inverse `_item_named_of`.
var _named_ix: Dictionary = {}
var _item_named_of: Dictionary = {}
var _named_on: bool = false
## Lazy index of unique / legendary / named relic items (`item_id -> true`) plus incremental
## unclaimed-relic and owner-person sub-indices for O(k) agency snapshot & tier scans.
var _relic_ix: Dictionary = {}
var _relic_unclaimed_ix: Dictionary = {}
var _relic_owner_of: Dictionary = {}
var _relic_owner_counts: Dictionary = {}
var _relic_owner_pids: Dictionary = {}
var _relic_on: bool = false
## Monotonic counter bumped whenever any record in `places` is written or removed.
var _places_ver: int = 0
var _geo_places_ver: int = 0
var _quests_ver: int = 0
var _qrefs_cache_ver: int = -1
var _qrefs_cache: Dictionary = {}
## Incremental Agency Tie Index (Phase 3 Story 3.3b): avoids scanning ~7,625 ties every season.
var _ag_tie_on: bool = false
var _ag_tie_meta: Dictionary = {}           # rid -> [a, b, static_mask, static_strong, is_feud_dict, soft_code]
var _ag_tie_counts: Dictionary = {}         # pid -> PackedInt32Array([feud, dao_lu, bond, strong_static, feud_dict])
var _ag_strong_static: Dictionary = {}      # pid -> true
var _ag_static_mask: Dictionary = {}        # pid -> int (bits 1 | 4 | 8)
var _ag_feud_pids: Dictionary = {}          # pid -> true
var _ag_feud_pair_set: Dictionary = {}      # "a|b" -> true
var _ag_feud_pair_counts: Dictionary = {}   # "a|b" -> int
var _ag_hostile_soft: Dictionary = {}       # rid -> tie Dictionary (ONLY rival/enmity soft ties)
var _ag_hostile_soft_fast: Dictionary = {}  # rid -> compact pre-extracted tuple for zero-alloc decay eval
var _ag_hsoft_cache_season: int = -1
var _ag_hsoft_cache_ver: int = -1
var _ag_hsoft_cache_slots := PackedInt32Array()
## Compact swap-pop co-location tie arrays (slot-indexed) for O(1) incremental native coloc Pass A.
var _ag_coloc_tie_on: bool = false
var _ag_coloc_tie_a := PackedInt32Array()
var _ag_coloc_tie_b := PackedInt32Array()
var _ag_coloc_tie_hook := PackedByteArray()
var _ag_coloc_tie_feud := PackedByteArray()
var _ag_coloc_tie_rids: Array[String] = []
var _ag_coloc_tie_pos: Dictionary = {}      # rid -> idx
var _ties_ver: int = 0
var _ties_dirty_rids: Dictionary = {}
var _ties_removed_rids: Dictionary = {}
var _ties_delta_full: bool = true
## Transient monotonic simulation clock (`year * 4 + season`, `-1` pre-start) for cast sect/office ledger sync.
var _sim_abs_season: int = -1
const _RELIC_LEGENDARY_RARITIES := {
	"legendary": true,
	"mythic": true,
	"celestial": true,
	"tien_pham": true,
	"cuc_pham": true,
}
## Secondary Claim Box index: person_id -> {claim_owner_key: true}.
var _claim_by_person: Dictionary = {}
## Lazy inheritance index (`by_master`, `by_sect`, with swap-pop inverse maps).
var _inh_by_master: Dictionary = {}
var _inh_by_sect: Dictionary = {}
var _inh_master_of: Dictionary = {}
var _inh_sect_of: Dictionary = {}
var _inh_m_pos: Dictionary = {}
var _inh_s_pos: Dictionary = {}
var _inh_on: bool = false
## Lazy index of dead uncompacted non-player ids and all player-life ids for Spring S11 compaction.
var _dead_uncompacted: Dictionary = {}
var _dead_legend_meta: Dictionary = {}
var _dead_players: Dictionary = {}
var _dead_ix_on: bool = false
## Lazy index of living people with non-empty `insect_colonies` for O(k) S6 upkeep.
var _colony_holder_ids: Dictionary = {}
var _colony_dirty_ids: Dictionary = {}
var _colony_ix_on: bool = false
## Packed SoA provision & stone_boost multiplier written by WorldMoney; flushed in [method to_dict].
var _econ_recs: Array = []
var _econ_mult := PackedFloat64Array()
var _econ_slots := PackedInt32Array()
var _econ_prov_max: float = 0.0
var _econ_dirty: bool = false
## Permanent append-only person slot table and deferred purse cache.
var _person_slot: Dictionary = {}
var _slot_recs: Array = []
var _slot_ids := PackedStringArray()
var _slots_in_table_order: bool = true
var _purse_buf := PackedFloat64Array()
var _purse_dirty := PackedByteArray()
var _any_purse_dirty: bool = false
var _slots_on: bool = false
var _slot_rec_ver: int = 0

## Bitmask constants for [member _s2_flags] (People Sim SoA, Tier 2C).
const S2_FLAG_ALIVE: int = 1
const S2_FLAG_IS_PLAYER: int = 2
const S2_FLAG_IS_BEAST: int = 4
const S2_FLAG_HAS_WANING: int = 8
const S2_FLAG_IS_CAST: int = 16
const S2_FLAG_IS_SECT_LEADER: int = 32
const S2_FLAG_HAS_ATT_OR_MET: int = 64
const S2_FLAG_HAS_NATAL_CF: int = 128
const S2_NO_EXPIRE: int = 0x7FFFFFFF
const S2_OWNER_PLAYER: int = -2
const S2_OWNER_MISSING: int = -3

## Persistent, lazily-synced People Sim SoA aligned to [member _slot_recs].
var _s2_age := PackedFloat64Array()
var _s2_age_dirty := PackedByteArray()
var _any_age_dirty: bool = false
var _s2_flags := PackedByteArray()
var _s2_realm := PackedInt32Array()
var _s2_stage := PackedInt32Array()
var _s2_n_eff := PackedInt32Array()
var _s2_sect_idx := PackedInt32Array()
var _s2_place_idx := PackedInt32Array()
var _s2_reg_idx := PackedInt32Array()
var _s2_owner_slot := PackedInt32Array()
var _s2_parent_slot := PackedInt32Array()
var _s2_lifespan_bonus := PackedFloat64Array()
var _s2_perk_life_mult := PackedFloat64Array()
var _s2_min_trait_expire := PackedInt32Array()
var _s2_tie_cult_pct := PackedFloat64Array()
var _s2_prov_sb_mult := PackedFloat64Array()
var _s2_bt_fate_realm := PackedInt32Array()
var _s2_bt_fate_ok := PackedByteArray()
var _s2_authored_fate := PackedInt32Array()
var _s2_edge_score_base := PackedFloat64Array()
var _s2_cap_p_step_add := PackedFloat64Array()
## Active living person slots in exact [member _living] insertion order.
var _living_slots := PackedInt32Array()
var _living_slots_ok: bool = false
var _living_slots_missing_adds: bool = false
var _s2_dirty := PackedByteArray()
var _s2_dirty_queue := PackedInt32Array()
var _s2_soa_ready: bool = false
var _s2_geo_sig: String = ""
var _s2_full_builds: int = 0
var _s2_dirty_syncs: int = 0
## Internal cached geo/LUT context for O(dirty) incremental resyncs without re-extracting GameData.
var _s2_player_id: String = ""
var _s2_gd_id: int = 0
var _s2_last_counts := PackedInt32Array([-1, -1, -1])
var _sects_keys_ver: int = 0
var _regions_keys_ver: int = 0
var _s2_sects_keys_ver: int = -1
var _s2_regions_keys_ver: int = -1
var _s2_ctx_sid_to_idx: Dictionary = {}
var _s2_ctx_place_to_idx: Dictionary = {}
var _s2_ctx_reg_to_idx: Dictionary = {}
var _s2_ctx_place_ridx: Dictionary = {}
var _s2_ctx_place_idx_to_ridx := PackedInt32Array()
var _s2_ctx_r_count: int = 5
var _s2_ctx_realm_lifespans := PackedFloat64Array()
var _s2_ctx_n_cap: int = 5
var _s2_ctx_innate_vars: Dictionary = {}
var _s2_ctx_perk_life_pct: Dictionary = {}
var _s2_ctx_perk_valid: Dictionary = {}
var _s2_ctx_cap_p_step_add: Dictionary = {}
var _s2_ctx_pe_sr_from: float = 0.0
var _s2_ctx_pe_sr_span: float = 0.0
var _s2_ctx_pe_sr_w: float = 0.0
var _s2_ctx_pe_sr_pv: float = 0.0
var _s2_ctx_pe_sr_vm: float = 0.0
var _s2_ctx_pe_sect_rank: Dictionary = {}
var _s2_ctx_pe_rich_w: float = 0.0
var _s2_ctx_pe_bless_w: float = 0.0
var _s2_tmp_f: float = 0.0

## Bitmask constants for Agency Person SoA (`_ag_person_flags`, Phase 3 Story 3.3b).
const AG_PF_PRIOR_PLAYER: int = 1
const AG_PF_EVERGREEN_PRODIGY: int = 2
const AG_PF_HAS_CAST_KEY: int = 4
const AG_PF_IS_TONG_CHU: int = 8
const AG_PF_IS_RAW_TONG_CHU: int = 16
const AG_PF_IS_SENIOR_RANK: int = 32
const AG_PF_IS_RAW_SENIOR_RANK: int = 64
const AG_PF_HAS_FEUD_FIELD: int = 128
const AG_PF_HAS_RIVAL_FIELD: int = 256
const AG_PF_INJURED: int = 512
const AG_PF_IS_BOTTLENECK: int = 1024
const AG_PF_NO_MASTER_OR_PARTNER: int = 2048
const AG_PF_LINH_THACH_200: int = 4096

## Bitmask constants for Agency Agent SoA (`_ag_agent_flags`, Phase 3 Story 3.3b).
const AG_AF_HAS_AGENT: int = 1
const AG_AF_HAS_ARC_ID: int = 2
const AG_AF_HAS_TRAVEL: int = 4
const AG_AF_HAS_COOLDOWNS: int = 8
const AG_AF_HAS_AMBITION: int = 16
const AG_AF_HAS_VISITED: int = 32

## Optional hook registered by NpcTravelResolver to stay synchronized when WorldDB auto-clears stale travel.
static var _travel_clear_hook: Callable = Callable()

static func register_travel_clear_hook(cb: Callable) -> void:
	_travel_clear_hook = cb


static func has_travel_clear_hook() -> bool:
	return _travel_clear_hook.is_valid()

const _AG_RAW_SENIOR_RANKS := {
	"tong_chu": true,
	"truong_lao": true,
	"thai_thuong": true,
	"pho_tong": true,
	"pho_tong_chu": true,
	"retired_head": true,
	"khach_khanh": true,
	"chan_truyen": true,
	"chap_su": true,
}

const _AG_COLOC_HOOK_CODES := {
	"blood_feud": 1,
	"vendetta": 1,
	"pursue_vendetta": 1,
	"hunt_rival": 1,
	"courtship": 2,
	"court": 2,
	"court_dao_companion": 2,
	"seek_master_or_dao_lu": 2,
	"dao_lu": 2,
	"fate": 3,
	"wander_for_fate": 3,
	"migrate_for_qi": 3,
	"relic_contest": 4,
	"secret_realm": 4,
	"explore_secret_realm": 4,
	"relic": 4,
	"hunt_lost_relic": 4,
	"seek_treasure": 4,
	"rival": 5,
	"enmity": 5,
	"seek_breakthrough": 5,
	"seek_breakthrough_resource": 5,
	"sect_duty": 6,
	"serve_sect": 6,
	"seek_sect_admission": 6,
	"trade": 7,
	"auction": 7,
	"grand_auction": 7,
	"trade_or_auction": 7,
	"attend_grand_gathering": 7,
	"war_enemy": 8,
	"war": 8,
	"campaign_war_front": 8,
	"none": 0,
	"flee_danger": 0,
	"cultivate_diligently": 0,
	"": 0,
}

## Lazy O(dirty)-synced Agency SoA aligned 1:1 with `_slot_recs` (Phase 3 Story 3.3b).
var _ag_soa_ready: bool = false
var _ag_cfg_sig: String = ""
var _ag_n_ambs: int = 0
var _ag_amb_id_to_idx: Dictionary = {}
var _ag_amb_ttls := PackedInt32Array()
var _ag_trait_weights: Array = []
var _ag_trait_vec: Dictionary = {}
var _ag_slot_tie_static_on: bool = false
var _ag_slot_tie_static_mask := PackedByteArray()
var _ag_senior_ranks: Dictionary = {}
var _ag_rank_aliases: Dictionary = {}
var _ag_phase_prefix_hash: int = -1
var _ag_phase_id := PackedInt32Array()
var _ag_pid_lex_rank := PackedInt32Array()
var _ag_pid_lex_n: int = -1
var _ag_pid_bytes := PackedByteArray()
var _ag_pid_offsets := PackedInt32Array()
var _ag_person_flags := PackedInt32Array()
var _ag_attitude := PackedInt32Array()
var _ag_cast_key_idx := PackedInt32Array()
var _ag_cast_key_map: Dictionary = {}
var _ag_agent_flags := PackedByteArray()
var _ag_tier := PackedByteArray()
var _ag_sticky_tier := PackedByteArray()
var _ag_promoted_season := PackedInt32Array()
var _ag_last_notable := PackedInt32Array()
var _ag_amb_expires := PackedInt32Array()
var _ag_resident_hook := PackedByteArray()
var _ag_trait_sums := PackedFloat64Array()
var _ag_mem_bias := PackedFloat64Array()
var _ag_cd_until := PackedInt32Array()
var _ag_dirty := PackedByteArray()
var _ag_dirty_queue := PackedInt32Array()
## Cached geo lex ranks aligned to `_s2_ctx_place_to_idx` & `_s2_ctx_sid_to_idx`.
var _ag_geo_lex_counts := PackedInt32Array([-1, -1])
var _ag_place_lex_rank := PackedInt32Array()
var _ag_place_idx_to_id := PackedStringArray()
var _ag_sect_lex_rank := PackedInt32Array()
## Persistent native C++ AgencyWorldState sync state (Phase 3 Story 3.3b Part 3).
var _ag_epoch: int = 0
var _ag_native_synced: bool = false
var _ag_native_cfg_sig: String = ""
var _ag_native_tie_ready: bool = false
var _ag_native_tie_dirty: Dictionary = {}
var _ag_nat_dirty := PackedByteArray()
var _ag_nat_dirty_queue := PackedInt32Array()
var _ag_nat_agent_dirty := PackedByteArray()
var _ag_nat_agent_dirty_queue := PackedInt32Array()
var _ag_nat_mem_dirty := PackedByteArray()
var _ag_nat_mem_dirty_queue := PackedInt32Array()
var _ag_purse_dirty_queue := PackedInt32Array()
var _ag_sync_params: Dictionary = {}

const AG_GK_COUNT: int = 11
const _AG_MEM_BIAS_MIN: float = -0.15
const _AG_MEM_BIAS_MAX: float = 0.25
const _AG_MEM_KIND_WEIGHTS: Dictionary = {
	"betrayal": [[5, 0.12], [9, -0.08], [1, -0.05], [4, 0.04]],
	"duel_win": [[5, 0.06], [1, 0.05], [2, 0.05], [4, -0.06]],
	"duel_defeat": [[5, 0.07], [6, 0.06], [10, 0.05], [4, 0.06]],
	"tribulation_scar": [[6, 0.10], [10, 0.09], [4, 0.07], [2, -0.06]],
	"relic_claim": [[3, 0.09], [2, 0.07], [8, 0.05]],
	"sect_fall": [[7, 0.11], [5, 0.08], [4, 0.06], [1, -0.08]],
	"forged_art": [[6, 0.06], [10, 0.06], [9, 0.07], [8, 0.04]],
	"forged_relic": [[3, 0.06], [8, 0.07], [9, 0.05]],
	"founded_clan": [[9, 0.08], [1, 0.04], [7, -0.07]],
	"took_protege": [[9, 0.09], [10, 0.05], [7, -0.04]],
	"usurped_elder": [[1, 0.09], [5, 0.05], [7, -0.06]],
	"ruin_pilgrimage": [[2, 0.09], [3, 0.08], [7, 0.06]],
	"dao_lu_bond": [[9, 0.09], [10, 0.04], [5, -0.04]],
	"arc_climax": [[2, 0.06], [6, 0.05], [5, 0.04]],
	"realm_breakthrough": [[6, 0.06], [10, 0.05], [2, 0.05]],
	"seclusion_insight": [[6, 0.06], [10, 0.07], [2, 0.03]],
	"sought_protege": [[9, 0.06], [7, 0.05], [10, 0.03]],
	"prestige_gain": [[1, 0.07], [6, 0.04], [5, 0.03]],
}


## Builds dense slot indices and deferred purse buffers over the `people` table when not yet active.
func ensure_person_slots() -> void:
	if _slots_on:
		return
	_person_slot.clear()
	_slot_recs.clear()
	var people_tbl: Dictionary = _tables.people
	var n: int = people_tbl.size()
	_slot_recs.resize(n)
	_slot_ids.resize(n)
	_purse_buf.resize(n)
	_purse_dirty.resize(n)
	_purse_dirty.fill(0)
	var sids: PackedStringArray = _slot_ids
	_slot_ids = PackedStringArray()
	var srecs: Array = _slot_recs
	var pslot: Dictionary = _person_slot
	var i: int = 0
	for pid in people_tbl:
		pslot[pid] = i
		srecs[i] = people_tbl[pid]
		sids[i] = pid if pid is String else str(pid)
		i += 1
	_slot_ids = sids
	_slots_in_table_order = true
	_slots_on = true
	_slot_rec_ver += 1


## Monotonic counter bumped whenever any slot's person Dictionary reference is replaced or rebuilt.
func slot_rec_version() -> int:
	return _slot_rec_ver


## Flushes any deferred `linh_thach` balance for person [param pid] back onto their record.
func sync_purse(pid: String) -> void:
	if not _any_purse_dirty:
		return
	var sl_v: Variant = _person_slot.get(pid)
	if sl_v == null:
		return
	var sl: int = int(sl_v)
	if sl < _purse_dirty.size() and _purse_dirty[sl] == 1:
		var rec: Variant = _slot_recs[sl]
		if rec is Dictionary:
			var pval_s: float = _purse_buf[sl]
			(rec as Dictionary)["linh_thach"] = pval_s
			if _ag_soa_ready and sl < _ag_person_flags.size():
				if pval_s >= 200.0:
					_ag_person_flags[sl] |= AG_PF_LINH_THACH_200
				else:
					_ag_person_flags[sl] &= ~AG_PF_LINH_THACH_200
		_purse_dirty[sl] = 0


## Flushes all deferred `linh_thach` balances across every dirty person slot.
func flush_all_purses() -> void:
	if not _any_purse_dirty:
		return
	for sl in _purse_dirty.size():
		if _purse_dirty[sl] == 1:
			var rec: Variant = _slot_recs[sl]
			if rec is Dictionary:
				var pval_f: float = _purse_buf[sl]
				(rec as Dictionary)["linh_thach"] = pval_f
				if _ag_soa_ready and sl < _ag_person_flags.size():
					if pval_f >= 200.0:
						_ag_person_flags[sl] |= AG_PF_LINH_THACH_200
					else:
						_ag_person_flags[sl] &= ~AG_PF_LINH_THACH_200
			_purse_dirty[sl] = 0
	_any_purse_dirty = false


## True when at least one person slot may hold a deferred `linh_thach` balance in `_purse_buf`.
func has_dirty_purses() -> bool: return _any_purse_dirty
## Clears `_purse_dirty` and syncs `_ag_person_flags` for slots already synced in-place by native solvers.
func clear_dirty_purse_slots(slots: PackedInt32Array) -> void:
	if not _any_purse_dirty or slots.is_empty(): return
	var d_n: int = _purse_dirty.size(); var r_n: int = _slot_recs.size(); var f_n: int = _ag_person_flags.size() if _ag_soa_ready else 0
	for sl in slots:
		if sl >= 0 and sl < d_n and _purse_dirty[sl] == 1:
			_purse_dirty[sl] = 0
			if f_n > sl and sl < r_n and _slot_recs[sl] is Dictionary:
				if float((_slot_recs[sl] as Dictionary).get("linh_thach", 0.0)) >= 200.0: _ag_person_flags[sl] |= AG_PF_LINH_THACH_200
				else: _ag_person_flags[sl] &= ~AG_PF_LINH_THACH_200


func _read_purse(pid: String, do_sync: bool) -> float:
	if pid == "":
		return 0.0
	if _any_purse_dirty:
		var sl_v: Variant = _person_slot.get(pid)
		if sl_v != null:
			var sl: int = int(sl_v)
			if sl >= 0 and sl < _purse_dirty.size() and _purse_dirty[sl] == 1 and sl < _purse_buf.size():
				var val: float = _purse_buf[sl]
				if do_sync:
					var rec: Variant = _slot_recs[sl] if sl < _slot_recs.size() else null
					if rec is Dictionary:
						(rec as Dictionary)["linh_thach"] = val
						if _ag_soa_ready and sl < _ag_person_flags.size():
							if val >= 200.0:
								_ag_person_flags[sl] |= AG_PF_LINH_THACH_200
							else:
								_ag_person_flags[sl] &= ~AG_PF_LINH_THACH_200
					_purse_dirty[sl] = 0
				return val
	var people_tbl: Variant = _tables.get("people")
	if people_tbl is Dictionary:
		var rec: Variant = (people_tbl as Dictionary).get(pid)
		if rec is Dictionary:
			return float((rec as Dictionary).get("linh_thach", 0.0))
	return 0.0


## Pure read-only lookup of person [param pid]'s live `linh_thach` balance without mutating dirty flags.
func peek_purse(pid: String) -> float:
	return _read_purse(pid, false)


## Syncs any deferred dirty purse for [param pid] back onto its `people` record and returns the balance.
func sync_and_get_purse(pid: String) -> float:
	return _read_purse(pid, true)


## True when persistent person slot tables (`_person_slot`, `_slot_recs`, `_slot_ids`) are built.
func are_person_slots_ready() -> bool:
	return _slots_on


## Read-only reference to the `person_id -> slot_index` map (zero allocation).
func person_slots_view() -> Dictionary:
	return _person_slot


## Read-only reference to the slot-indexed `people` record array (zero allocation).
func slot_records_view() -> Array:
	return _slot_recs


## Read-only view of slot-indexed `people` record IDs (COW refcount share).
func slot_ids_view() -> PackedStringArray:
	return _slot_ids


## Read-only view of deferred purse balances aligned to person slots (COW refcount share).
func purse_buf_view() -> PackedFloat64Array:
	return _purse_buf


## Read-only view of per-slot dirty flags for [method purse_buf_view] (COW refcount share).
func purse_dirty_view() -> PackedByteArray:
	return _purse_dirty


## Flushes deferred [member _s2_age] onto person [param pid]'s Dictionary in O(1) when dirty.
func sync_age(pid: String) -> void:
	if not _any_age_dirty:
		return
	var sl_v: Variant = _person_slot.get(pid)
	if sl_v != null:
		sync_age_slot(int(sl_v))


## Flushes deferred [member _s2_age] onto slot [param sl]'s Dictionary in O(1) when dirty.
func sync_age_slot(sl: int) -> void:
	if _any_age_dirty and sl >= 0 and sl < _s2_age_dirty.size() and _s2_age_dirty[sl] == 1:
		var rec: Variant = _slot_recs[sl]
		if rec is Dictionary:
			var d_rec: Dictionary = rec as Dictionary
			var a_val: float = _s2_age[sl]
			d_rec["age"] = a_val
			if not bool(d_rec.get("is_beast", false)):
				var r_idx: int = int(d_rec.get("realm_index", 0))
				if r_idx >= 0 and r_idx < _s2_ctx_realm_lifespans.size() and a_val >= 0.92 * _s2_ctx_realm_lifespans[r_idx]:
					d_rec["aged_old"] = true
		_s2_age_dirty[sl] = 0


## Flushes all deferred [member _s2_age] entries back onto person Dictionaries.
func flush_all_ages() -> void:
	if not _any_age_dirty: return
	var core: RefCounted = WorldSimBackend.get_core()
	if core != null and core.has_method(&"flush_s2_ages_native"):
		var tmp_ad: PackedByteArray = _s2_age_dirty; _s2_age_dirty = PackedByteArray()
		var nres: Variant = core.call(&"flush_s2_ages_native", _slot_recs, _living_slots, _s2_age, tmp_ad, _s2_ctx_realm_lifespans)
		if nres is Dictionary and (nres as Dictionary).has("age_dirty"):
			_s2_age_dirty = (nres as Dictionary)["age_dirty"] as PackedByteArray
			_any_age_dirty = false
			return
		_s2_age_dirty = tmp_ad
	var rem: int = _s2_age_dirty.count(1); var d_sz: int = _s2_age_dirty.size(); var fs: int = 0
	for sl in _living_slots:
		if rem == 0: break
		if sl >= 0 and sl < d_sz and _s2_age_dirty[sl] == 1:
			sync_age_slot(sl); rem -= 1
	while rem > 0:
		fs = _s2_age_dirty.find(1, fs)
		if fs < 0: break
		sync_age_slot(fs); fs += 1; rem -= 1
	_any_age_dirty = false


## True when any People Sim SoA slot has an unflushed deferred age in `_s2_age`.
func has_dirty_ages() -> bool:
	return _any_age_dirty


## Returns the SoA `age` stored at slot [param sl] (`0.0` if out of bounds).
func get_s2_age_slot(sl: int) -> float:
	return _s2_age[sl] if (sl >= 0 and sl < _s2_age.size()) else 0.0


## Zero-copy COW view of the People Sim SoA `age` column (`_s2_age`) for hot read loops.
func s2_age_view() -> PackedFloat64Array:
	return _s2_age


func s2_realm_view() -> PackedInt32Array:
	return _s2_realm


func s2_flags_view() -> PackedByteArray:
	return _s2_flags


func s2_parent_slot_view() -> PackedInt32Array:
	return _s2_parent_slot


func s2_place_idx_view() -> PackedInt32Array:
	return _s2_place_idx


func s2_reg_idx_view() -> PackedInt32Array:
	return _s2_reg_idx


## Read-only COW view of the People Sim SoA deferred-age dirty flags (`_s2_age_dirty`).
func s2_age_dirty_view() -> PackedByteArray:
	return _s2_age_dirty


## Returns [param pid]'s deferred SoA `age` when dirty, otherwise [param fallback].
func s2_age_of(pid: String, fallback: float = 0.0) -> float:
	if not _any_age_dirty or pid == "":
		return fallback
	var sl_v: Variant = _person_slot.get(pid)
	if sl_v == null:
		return fallback
	var sl: int = int(sl_v)
	if sl >= 0 and sl < _s2_age_dirty.size() and sl < _s2_age.size() and _s2_age_dirty[sl] == 1:
		return _s2_age[sl]
	return fallback


## Marks person [param pid]'s People Sim SoA slot dirty ONLY (without triggering AgencyWorldState resync).
func mark_s2_only_dirty(pid: String) -> void:
	if not _s2_soa_ready or pid == "":
		return
	var sl_v: Variant = _person_slot.get(pid)
	if sl_v != null:
		var sl: int = int(sl_v)
		if sl >= 0 and sl < _s2_dirty.size() and _s2_dirty[sl] == 0:
			_s2_dirty[sl] = 1
			_s2_dirty_queue.append(sl)


## Marks person [param pid]'s People Sim SoA slot dirty so the next [method ensure_people_soa] resyncs it.
func mark_s2_dirty(pid: String) -> void:
	if (not _s2_soa_ready and not _ag_native_synced) or pid == "":
		return
	var sl_v: Variant = _person_slot.get(pid)
	if sl_v != null:
		mark_s2_dirty_slot(int(sl_v))


## Marks Agency SoA and native Agency slot for person [param pid] dirty without triggering People Sim SoA resync.
func mark_ag_dirty(pid: String) -> void:
	if (not _ag_native_synced and not _ag_soa_ready) or pid == "" or not _slots_on:
		return
	var sl_v: Variant = _person_slot.get(pid)
	if sl_v != null:
		mark_ag_dirty_slot(int(sl_v))


## Marks native AgencyWorldState memory-bias dirty bit for person [param pid] (O(1) deduplicated).
func mark_ag_memory_dirty(pid: String) -> void:
	if (not _ag_native_synced and not _ag_soa_ready) or pid == "" or not _slots_on:
		return
	var sl_v: Variant = _person_slot.get(pid)
	if sl_v == null:
		return
	var sl: int = int(sl_v)
	if sl < 0:
		return
	if _ag_soa_ready and sl < _ag_dirty.size() and _ag_dirty[sl] == 0:
		_ag_dirty[sl] = 1
		_ag_dirty_queue.append(sl)
	if _ag_native_synced:
		if sl < _ag_nat_dirty.size() and _ag_nat_dirty[sl] != 0:
			return
		var cur_sz: int = _ag_nat_mem_dirty.size()
		if sl >= cur_sz:
			var target_sz: int = maxi(_slot_recs.size(), sl + 1)
			_ag_nat_mem_dirty.resize(target_sz)
			for i in range(cur_sz, target_sz):
				_ag_nat_mem_dirty[i] = 0
		if _ag_nat_mem_dirty[sl] == 0:
			_ag_nat_mem_dirty[sl] = 1
			_ag_nat_mem_dirty_queue.append(sl)


## Batch dirty-marking helper for `NpcMilestones` C++ commit batches — avoids hundreds of
## per-PID GDScript method calls while keeping SoA and native dirty queues 100% identical.
func mark_milestone_dirty_batch(
	mem_pids: PackedStringArray,
	s2_pids: PackedStringArray,
	s2_only_pids: PackedStringArray,
	ag_pids: PackedStringArray
) -> void:
	if not _slots_on:
		return
	var pslot: Dictionary = _person_slot
	if not mem_pids.is_empty() and (_ag_native_synced or _ag_soa_ready):
		var ag_d_sz: int = _ag_dirty.size()
		var nd_sz: int = _ag_nat_dirty.size()
		var nmd_sz: int = _ag_nat_mem_dirty.size()
		if _ag_native_synced and nmd_sz < _slot_recs.size():
			var old_nmd: int = nmd_sz
			nmd_sz = _slot_recs.size()
			_ag_nat_mem_dirty.resize(nmd_sz)
			for zi in range(old_nmd, nmd_sz):
				_ag_nat_mem_dirty[zi] = 0
		for pid in mem_pids:
			var sl_v: Variant = pslot.get(pid, null)
			if sl_v == null:
				continue
			var sl: int = int(sl_v)
			if sl < 0:
				continue
			if _ag_soa_ready and sl < ag_d_sz and _ag_dirty[sl] == 0:
				_ag_dirty[sl] = 1
				_ag_dirty_queue.append(sl)
			if _ag_native_synced:
				if sl < nd_sz and _ag_nat_dirty[sl] != 0:
					continue
				if sl < nmd_sz and _ag_nat_mem_dirty[sl] == 0:
					_ag_nat_mem_dirty[sl] = 1
					_ag_nat_mem_dirty_queue.append(sl)
	if not s2_pids.is_empty() and (_s2_soa_ready or _ag_native_synced):
		var s2_sz: int = _s2_dirty.size()
		var ag_d_sz2: int = _ag_dirty.size()
		for pid in s2_pids:
			var sl_v: Variant = pslot.get(pid, null)
			if sl_v == null:
				continue
			var sl: int = int(sl_v)
			if sl < 0:
				continue
			if _s2_soa_ready and sl < s2_sz and _s2_dirty[sl] == 0:
				_s2_dirty[sl] = 1
				_s2_dirty_queue.append(sl)
			if _ag_soa_ready and sl < ag_d_sz2 and _ag_dirty[sl] == 0:
				_ag_dirty[sl] = 1
				_ag_dirty_queue.append(sl)
			if _ag_native_synced:
				_mark_ag_nat_dirty_slot(sl)
	if not s2_only_pids.is_empty() and _s2_soa_ready:
		var s2_sz2: int = _s2_dirty.size()
		for pid in s2_only_pids:
			var sl_v: Variant = pslot.get(pid, null)
			if sl_v == null:
				continue
			var sl: int = int(sl_v)
			if sl >= 0 and sl < s2_sz2 and _s2_dirty[sl] == 0:
				_s2_dirty[sl] = 1
				_s2_dirty_queue.append(sl)
	if not ag_pids.is_empty() and (_ag_native_synced or _ag_soa_ready):
		var ag_d_sz3: int = _ag_dirty.size()
		for pid in ag_pids:
			var sl_v: Variant = pslot.get(pid, null)
			if sl_v == null:
				continue
			var sl: int = int(sl_v)
			if sl < 0:
				continue
			if _ag_soa_ready and sl < ag_d_sz3 and _ag_dirty[sl] == 0:
				_ag_dirty[sl] = 1
				_ag_dirty_queue.append(sl)
			if _ag_native_synced:
				_mark_ag_nat_dirty_slot(sl)


## Marks native AgencyWorldState agent-only dirty bit for slot [param sl] (O(1) deduplicated).
func _mark_ag_nat_agent_dirty_slot(sl: int) -> void:
	if not _ag_native_synced or sl < 0:
		return
	if sl < _ag_nat_dirty.size() and _ag_nat_dirty[sl] != 0:
		return
	var cur_sz: int = _ag_nat_agent_dirty.size()
	if sl >= cur_sz:
		var target_sz: int = maxi(_slot_recs.size(), sl + 1)
		_ag_nat_agent_dirty.resize(target_sz)
		for i in range(cur_sz, target_sz):
			_ag_nat_agent_dirty[i] = 0
	if _ag_nat_agent_dirty[sl] == 0:
		_ag_nat_agent_dirty[sl] = 1
		_ag_nat_agent_dirty_queue.append(sl)


## Marks native AgencyWorldState dirty bit for slot [param sl] (O(1) deduplicated).
func _mark_ag_nat_dirty_slot(sl: int) -> void:
	if not _ag_native_synced or sl < 0:
		return
	var cur_sz: int = _ag_nat_dirty.size()
	if sl >= cur_sz:
		var target_sz: int = maxi(_slot_recs.size(), sl + 1)
		_ag_nat_dirty.resize(target_sz)
		for i in range(cur_sz, target_sz):
			_ag_nat_dirty[i] = 0
	if _ag_nat_dirty[sl] == 0:
		_ag_nat_dirty[sl] = 1
		_ag_nat_dirty_queue.append(sl)


## Marks Agency SoA and native Agency slot [param sl] dirty without triggering a People Sim SoA resync.
func mark_ag_dirty_slot(sl: int) -> void:
	if _ag_soa_ready and sl >= 0 and sl < _ag_dirty.size() and _ag_dirty[sl] == 0:
		_ag_dirty[sl] = 1
		_ag_dirty_queue.append(sl)
	if _ag_native_synced:
		_mark_ag_nat_dirty_slot(sl)


## Marks People Sim SoA slot [param sl] dirty (deduplicated via [member _s2_dirty]).
func mark_s2_dirty_slot(sl: int) -> void:
	if _s2_soa_ready and sl >= 0 and sl < _s2_dirty.size() and _s2_dirty[sl] == 0:
		_s2_dirty[sl] = 1
		_s2_dirty_queue.append(sl)
	mark_ag_dirty_slot(sl)


## Updates `_s2_stage[sl]` synchronously and marks People Sim SoA dirty WITHOUT triggering a full
## native `AgencyWorldState` person re-extraction (`stage` is synced via `s2_stage` memcpy).
func mark_s2_stage_up_slot(sl: int, next_stage: int) -> void:
	if _s2_soa_ready and sl >= 0 and sl < _s2_stage.size():
		_s2_stage[sl] = next_stage
		if _s2_dirty[sl] == 0:
			_s2_dirty[sl] = 1
			_s2_dirty_queue.append(sl)
	if _ag_soa_ready and sl >= 0 and sl < _ag_dirty.size() and _ag_dirty[sl] == 0:
		_ag_dirty[sl] = 1
		_ag_dirty_queue.append(sl)


## Computes non-stacking DaoLineages + bounded milestone cultivation speed bonus (in pct points)
## for S2 people ticks without cyclic preloads (100% identical between Native and Forced-GDScript).
func s2_extra_cult_pct(p: Dictionary) -> float:
	if p.is_empty() or p.get("is_beast") == true:
		return 0.0
	var extra: float = 0.0
	if p.has("dao_lineage_id") or p.has("su_mon_lineage_id"):
		var w_tbl_v: Variant = _tables.get("world", null)
		if w_tbl_v is Dictionary:
			var led_v: Variant = (w_tbl_v as Dictionary).get("w_world_ledgers", null)
			if led_v is Dictionary:
				var lins_v: Variant = (led_v as Dictionary).get("dao_lineages", null)
				if lins_v is Dictionary and not (lins_v as Dictionary).is_empty():
					var lins: Dictionary = lins_v as Dictionary
					var max_cb: float = 0.0
					for k_lin in ["dao_lineage_id", "su_mon_lineage_id"]:
						var lid_v: Variant = p.get(k_lin, null)
						if lid_v is String and (lid_v as String) != "":
							var lv: Variant = lins.get(lid_v as String, null)
							if lv is Dictionary:
								var cb: float = clampf(float((lv as Dictionary).get("cult_bonus", 0.0)), 0.0, 0.08)
								if cb > max_cb:
									max_cb = cb
					extra += max_cb
	var ms_v: Variant = p.get("milestone_cult_bonus", null)
	if ms_v != null:
		var ms_f: float = float(ms_v)
		if ms_f > 0.0:
			extra += clampf(ms_f, 0.0, 0.08)
	return extra * 100.0


## Computes non-stacking DaoLineages breakthrough chance bonus (`<= +0.03`) for S2 people ticks.
func s2_lineage_bt_bonus(p: Dictionary) -> float:
	if p.is_empty() or p.get("is_beast") == true:
		return 0.0
	if not p.has("dao_lineage_id") and not p.has("su_mon_lineage_id"):
		return 0.0
	var w_tbl_v: Variant = _tables.get("world", null)
	if not (w_tbl_v is Dictionary):
		return 0.0
	var led_v: Variant = (w_tbl_v as Dictionary).get("w_world_ledgers", null)
	if not (led_v is Dictionary):
		return 0.0
	var lins_v: Variant = (led_v as Dictionary).get("dao_lineages", null)
	if not (lins_v is Dictionary) or (lins_v as Dictionary).is_empty():
		return 0.0
	var lins: Dictionary = lins_v as Dictionary
	var max_bb: float = 0.0
	for k_lin in ["dao_lineage_id", "su_mon_lineage_id"]:
		var lid_v: Variant = p.get(k_lin, null)
		if lid_v is String and (lid_v as String) != "":
			var lv: Variant = lins.get(lid_v as String, null)
			if lv is Dictionary:
				var bb: float = clampf(float((lv as Dictionary).get("bt_bonus", 0.0)), 0.0, 0.03)
				if bb > max_bb:
					max_bb = bb
	return max_bb


## Adds [param delta_pct] (in percentage points) to [member _s2_tie_cult_pct] in O(1) when only
## `milestone_cult_bonus` changed, avoiding a full 20-column PeopleSoA slot re-extraction.
func add_s2_tie_cult_pct(pid: String, delta_pct: float) -> void:
	if not _s2_soa_ready or pid == "" or delta_pct == 0.0:
		return
	var sl_v: Variant = _person_slot.get(pid)
	if sl_v != null:
		var sl: int = int(sl_v)
		if sl >= 0 and sl < _s2_tie_cult_pct.size() and (sl >= _s2_dirty.size() or _s2_dirty[sl] == 0):
			_s2_tie_cult_pct[sl] += delta_pct


## Updates [member _s2_tie_cult_pct] in place in O(1) when only `tie_rows` changed.
func set_s2_tie_cult_pct(pid: String, pct: float) -> void:
	if not _s2_soa_ready or pid == "": return
	var sl_v: Variant = _person_slot.get(pid)
	if sl_v != null:
		var sl: int = int(sl_v)
		if sl >= 0 and sl < _s2_tie_cult_pct.size():
			var extra_pct: float = 0.0
			var pv: Variant = _tables.people.get(pid, null)
			if pv is Dictionary:
				extra_pct = s2_extra_cult_pct(pv as Dictionary)
			_s2_tie_cult_pct[sl] = pct + extra_pct


## Updates `_s2_tie_cult_pct[sl]` directly by slot index (used by native `ties_hook_pass_cached`).
func set_s2_tie_cult_pct_slot(sl: int, pct: float) -> void:
	if _s2_soa_ready and sl >= 0 and sl < _s2_tie_cult_pct.size():
		var extra_pct: float = 0.0
		if sl < _slot_recs.size() and _slot_recs[sl] is Dictionary:
			extra_pct = s2_extra_cult_pct(_slot_recs[sl] as Dictionary)
		_s2_tie_cult_pct[sl] = pct + extra_pct


## Forces a full People Sim SoA rebuild on the next [method ensure_people_soa].
func invalidate_people_soa() -> void:
	flush_all_ages()
	_s2_soa_ready = false
	_living_slots_ok = false
	_ag_soa_ready = false
	_ag_epoch += 1
	_ag_native_synced = false
	_ag_native_cfg_sig = ""
	_ag_native_tie_ready = false
	_ag_native_tie_dirty.clear()
	_ag_nat_dirty.resize(0)
	_ag_nat_dirty_queue.resize(0)
	_ag_nat_agent_dirty.resize(0)
	_ag_nat_agent_dirty_queue.resize(0)
	_ag_nat_mem_dirty.resize(0)
	_ag_nat_mem_dirty_queue.resize(0)


## Returns active living person slot indices in exact [member _living] insertion order.
func ensure_living_slots() -> PackedInt32Array:
	ensure_person_slots()
	if not _living_ok:
		living_raw()
		_living_slots_ok = false
	if _living_slots_ok:
		return _living_slots
	var nat_ls: Variant = WorldSimBackend.build_living_slots(_living, _person_slot)
	if nat_ls is PackedInt32Array:
		_living_slots = nat_ls as PackedInt32Array
	else:
		_living_slots.resize(_living.size())
		var pslot: Dictionary = _person_slot
		var i: int = 0
		for pid in _living:
			_living_slots[i] = int(pslot[pid])
			i += 1
	_living_slots_ok = true
	_living_slots_missing_adds = false
	return _living_slots


## True when the People Sim SoA has been built at least once.
func is_people_soa_ready() -> bool:
	return _s2_soa_ready


## True when the People Sim SoA needs an incremental or full [method ensure_people_soa] refresh.
func needs_people_soa_refresh() -> bool:
	return (
		not _s2_soa_ready
		or not _s2_dirty_queue.is_empty()
		or _living_slots.is_empty()
		or _living_slots_missing_adds
	)


## True when the People Sim SoA is ready and matches [param gd], [param cur_player_id], and table sizes.
func is_people_soa_current(gd: GameData, cur_player_id: Variant = null) -> bool:
	if not _s2_soa_ready or gd == null or _s2_gd_id != gd.get_instance_id():
		return false
	if cur_player_id != null and _s2_player_id != str(cur_player_id):
		return false
	return _s2_age.size() == _slot_recs.size() and _s2_last_counts[0] == _tables.places.size() and _s2_last_counts[1] == _tables.sects.size() and _s2_last_counts[2] == _tables.regions.size() and _s2_sects_keys_ver == _sects_keys_ver and _s2_regions_keys_ver == _regions_keys_ver


## Read-only view of active living person slot indices (COW refcount share).
func living_slots_view() -> PackedInt32Array:
	return _living_slots


## Read-only reference to the SoA `place_id -> place_idx` mapping (zero allocation).
func s2_place_to_idx_view() -> Dictionary:
	return _s2_ctx_place_to_idx


## Read-only reference to the SoA `sect_id -> sect_idx` mapping (zero allocation).
func s2_sid_to_idx_view() -> Dictionary:
	return _s2_ctx_sid_to_idx


## Read-only reference to the SoA `region_id -> reg_idx` mapping (zero allocation).
func s2_reg_to_idx_view() -> Dictionary:
	return _s2_ctx_reg_to_idx


## Monotonic counter incremented on every `places` write or removal.
func places_version() -> int: return _places_ver
func bump_places_version() -> void: _places_ver += 1
## Monotonic counter incremented only when producing places (`local`/`herb_site`/`site`) change.
func geo_places_version() -> int: return _geo_places_ver
func bump_geo_places_version() -> void: _geo_places_ver += 1


## Populates the 7 People Sim SoA input arrays required by [method TalentPlace.recompute] on [param params].
func fill_talent_place_soa_params(params: Dictionary) -> void:
	params["living_slots"] = _living_slots
	params["flags"] = _s2_flags
	params["n_eff"] = _s2_n_eff
	params["realm"] = _s2_realm
	params["stage"] = _s2_stage
	params["sect_idx"] = _s2_sect_idx
	params["place_idx"] = _s2_place_idx


## Populates all 20 People Sim SoA column views required by `WorldSimBackend.step_people_season` on [param params].
func fill_people_tick_soa_params(params: Dictionary) -> void:
	params["age"] = _s2_age
	params["flags"] = _s2_flags
	params["realm"] = _s2_realm
	params["stage"] = _s2_stage
	params["n_eff"] = _s2_n_eff
	params["sect_idx"] = _s2_sect_idx
	params["place_idx"] = _s2_place_idx
	params["reg_idx"] = _s2_reg_idx
	params["owner_slot"] = _s2_owner_slot
	params["parent_slot"] = _s2_parent_slot
	params["lifespan_bonus"] = _s2_lifespan_bonus
	params["perk_life_mult"] = _s2_perk_life_mult
	params["min_trait_expire"] = _s2_min_trait_expire
	params["tie_cult_pct"] = _s2_tie_cult_pct
	params["prov_sb_mult"] = _s2_prov_sb_mult
	params["bt_fate_realm"] = _s2_bt_fate_realm
	params["bt_fate_ok"] = _s2_bt_fate_ok
	params["authored_fate"] = _s2_authored_fate
	params["edge_score_base"] = _s2_edge_score_base
	params["cap_p_step_add"] = _s2_cap_p_step_add


## Runs Kernel 5 `step_s2_people_batch_inplace` with zero-copy detached mutable SoA columns (Cycle 9 #10).
## Detaches `_s2_age/flags/realm/stage/bt_fate_realm/bt_fate_ok` into `io_bufs` so Godot COW refcount == 1
## inside C++, avoiding 2x full-array copies of 10k+ dead slots every tick. Falls back cleanly to
## `step_s2_people_batch` if the native inplace entry point is unavailable.
func run_s2_step_inplace(params: Dictionary) -> Dictionary:
	params["n_eff"] = _s2_n_eff
	params["sect_idx"] = _s2_sect_idx
	params["place_idx"] = _s2_place_idx
	params["reg_idx"] = _s2_reg_idx
	params["owner_slot"] = _s2_owner_slot
	params["parent_slot"] = _s2_parent_slot
	params["lifespan_bonus"] = _s2_lifespan_bonus
	params["perk_life_mult"] = _s2_perk_life_mult
	params["min_trait_expire"] = _s2_min_trait_expire
	params["tie_cult_pct"] = _s2_tie_cult_pct
	params["prov_sb_mult"] = _s2_prov_sb_mult
	params["authored_fate"] = _s2_authored_fate
	params["edge_score_base"] = _s2_edge_score_base
	params["cap_p_step_add"] = _s2_cap_p_step_add
	var io_bufs := {
		"age": _s2_age,
		"flags": _s2_flags,
		"realm": _s2_realm,
		"stage": _s2_stage,
		"bt_fate_realm": _s2_bt_fate_realm,
		"bt_fate_ok": _s2_bt_fate_ok,
	}
	_s2_age = PackedFloat64Array()
	_s2_flags = PackedByteArray()
	_s2_realm = PackedInt32Array()
	_s2_stage = PackedInt32Array()
	_s2_bt_fate_realm = PackedInt32Array()
	_s2_bt_fate_ok = PackedByteArray()
	var res: Dictionary = WorldSimBackend.step_s2_people_batch_inplace(params, io_bufs)
	if res.is_empty():
		# Restore detached buffers and fall back to copying batch call (e.g. old DLL or forced GDScript).
		_s2_age = io_bufs.get("age", PackedFloat64Array()) as PackedFloat64Array
		_s2_flags = io_bufs.get("flags", PackedByteArray()) as PackedByteArray
		_s2_realm = io_bufs.get("realm", PackedInt32Array()) as PackedInt32Array
		_s2_stage = io_bufs.get("stage", PackedInt32Array()) as PackedInt32Array
		_s2_bt_fate_realm = io_bufs.get("bt_fate_realm", PackedInt32Array()) as PackedInt32Array
		_s2_bt_fate_ok = io_bufs.get("bt_fate_ok", PackedByteArray()) as PackedByteArray
		params["age"] = _s2_age
		params["flags"] = _s2_flags
		params["realm"] = _s2_realm
		params["stage"] = _s2_stage
		params["bt_fate_realm"] = _s2_bt_fate_realm
		params["bt_fate_ok"] = _s2_bt_fate_ok
		return WorldSimBackend.step_s2_people_batch(params)
	return res


## Returns O(living) native realm headcounts `[total, r0, r1, r2, r3, r4plus]` when S2 SoA is ready,
## or an empty PackedInt32Array when SoA/native is not ready.
func count_s2_living_realms() -> PackedInt32Array:
	if not _s2_soa_ready or _s2_flags.is_empty():
		return PackedInt32Array()
	return WorldSimBackend.count_s2_living_realms(living_slots_view(), _s2_flags, _s2_realm)


## Commits Kernel 5 `step_people_season` output columns onto `WorldDB` and marks `_s2_age_dirty` in place.
## Contract: when `res.sparse_commit` is true and `res.has("age_dirty")` (cached native path), returns
## early without populating [param out_soa_recs] — callers must read `res.soa_recs` instead.
func commit_s2_step_result(res: Dictionary, living_slots_snap: PackedInt32Array, seg_start: int, seg_end_excl: int, single_fast: bool, out_soa_recs: Array) -> void:
	_s2_age = res.age as PackedFloat64Array
	var seg_death_slots: PackedInt32Array = res.death_slots as PackedInt32Array
	if bool(res.get("sparse_commit", false)):
		for sl in seg_death_slots: _s2_flags[sl] = _s2_flags[sl] & ~S2_FLAG_ALIVE
		var ws: PackedInt32Array = res.waning_slots
		var wb: PackedByteArray = res.waning_new_bit
		for wi in ws.size():
			var wsl: int = ws[wi]
			_s2_flags[wsl] = (_s2_flags[wsl] | S2_FLAG_HAS_WANING) if wb[wi] != 0 else (_s2_flags[wsl] & ~S2_FLAG_HAS_WANING)
		for sl in res.stage_up_slots as PackedInt32Array: _s2_stage[sl] += 1
		for sl in res.breakthrough_slots as PackedInt32Array:
			_s2_realm[sl] += 1
			_s2_stage[sl] = 0
		var bfs: PackedInt32Array = res.new_bt_fate_slots
		var bfr: PackedInt32Array = res.new_bt_fate_realm
		var bfo: PackedByteArray = res.new_bt_fate_ok
		for fi in bfs.size():
			_s2_bt_fate_realm[bfs[fi]] = bfr[fi]
			_s2_bt_fate_ok[bfs[fi]] = bfo[fi]
		if res.has("age_dirty"):
			_s2_age_dirty = res.age_dirty as PackedByteArray
			if bool(res.get("any_aged", false)): _any_age_dirty = true
			for sl in seg_death_slots: sync_age_slot(sl)
			return
	else:
		_s2_flags = res.flags as PackedByteArray
		_s2_realm = res.realm as PackedInt32Array
		_s2_stage = res.stage as PackedInt32Array
		_s2_bt_fate_realm = res.bt_fate_realm as PackedInt32Array
		_s2_bt_fate_ok = res.bt_fate_ok as PackedByteArray
	var seg_soa_slot: PackedInt32Array = res.soa_slot as PackedInt32Array
	var seg_beast_slots: PackedInt32Array = res.beast_slots as PackedInt32Array
	var seg_orphan_slots: PackedInt32Array = res.beast_orphan_slots as PackedInt32Array
	var any_aged: bool = not seg_soa_slot.is_empty()
	if single_fast:
		var tmp_ad: PackedByteArray = _s2_age_dirty
		_s2_age_dirty = PackedByteArray()
		var nat_ad: Variant = WorldSimBackend.gather_s2_soa_and_mark_age_dirty(
			seg_soa_slot, _slot_recs, tmp_ad, out_soa_recs
		)
		if nat_ad is PackedByteArray:
			_s2_age_dirty = nat_ad as PackedByteArray
		else:
			_s2_age_dirty = tmp_ad
			var sn: int = seg_soa_slot.size()
			out_soa_recs.resize(sn)
			for k in sn:
				var sl: int = seg_soa_slot[k]
				out_soa_recs[k] = _slot_recs[sl]
				_s2_age_dirty[sl] = 1
	else:
		for sl in seg_soa_slot: _s2_age_dirty[sl] = 1
	for arr in [seg_beast_slots, seg_death_slots, seg_orphan_slots]:
		for sl in arr as PackedInt32Array:
			_s2_age_dirty[sl] = 1
			any_aged = true
	if seg_soa_slot.size() + seg_beast_slots.size() + seg_death_slots.size() + seg_orphan_slots.size() < seg_end_excl - seg_start:
		for li in range(seg_start, seg_end_excl):
			var sl_w: int = living_slots_snap[li]
			if _s2_age_dirty[sl_w] == 0:
				var fl_w: int = _s2_flags[sl_w]
				if (fl_w & S2_FLAG_ALIVE) != 0 and (fl_w & S2_FLAG_IS_PLAYER) == 0 and (fl_w & S2_FLAG_IS_BEAST) != 0 and _s2_owner_slot[sl_w] == -1:
					_s2_age_dirty[sl_w] = 1
					any_aged = true
	if any_aged: _any_age_dirty = true
	for sl in seg_death_slots: sync_age_slot(sl)


## Refreshes `_s2_prov_sb_mult` in place from [param soa_slots] and matching [param soa_recs].
func refresh_s2_prov_sb_from_soa(soa_slots: PackedInt32Array, soa_recs: Array) -> void:
	var n_psb: int = _s2_prov_sb_mult.size()
	for k in mini(soa_slots.size(), soa_recs.size()):
		var usl: int = soa_slots[k]
		if usl >= 0 and usl < n_psb:
			var up: Dictionary = soa_recs[k]
			_s2_prov_sb_mult[usl] = (1.0 + float(up.get("prov", 0.0))) * (1.0 + float(up.get("stone_boost", 0.0)))


## Refreshes `_s2_prov_sb_mult` in place from flushed `_econ_recs` entries.
func refresh_s2_prov_sb_from_econ() -> void:
	var fl_n: int = _econ_recs.size()
	var n_sl: int = _s2_prov_sb_mult.size()
	var has_slots: bool = _econ_slots.size() == fl_n
	for fi in fl_n:
		var fp: Dictionary = _econ_recs[fi]
		var fsl: int = _econ_slots[fi] if has_slots else int(_person_slot.get(fp.id, -1))
		if fsl >= 0 and fsl < n_sl:
			_s2_prov_sb_mult[fsl] = (1.0 + float(fp.get("prov", 0.0))) * (1.0 + float(fp.get("stone_boost", 0.0)))


## Flushes pending People Sim SoA dirty slots in place when the SoA dimensions and context still match
## [param cur_player_id] (skipping [method ensure_living_slots] mid-tick); otherwise falls back to
## [method ensure_people_soa]. Returns true when the fast in-place flush ran.
func flush_s2_dirty_queue(cur_player_id: Variant = null) -> bool:
	var eff_pid: String = str(cur_player_id) if cur_player_id != null else player_id()
	if _s2_soa_ready and _s2_age.size() == _slot_recs.size() and _s2_player_id == eff_pid and _s2_last_counts[0] == _tables.places.size() and _s2_last_counts[1] == _tables.sects.size() and _s2_last_counts[2] == _tables.regions.size() and _s2_sects_keys_ver == _sects_keys_ver and _s2_regions_keys_ver == _regions_keys_ver:
		_flush_s2_dirty_queue(eff_pid, _tables.sects, _tables.people, _person_slot)
		return true
	ensure_people_soa()
	return false


func _flush_s2_dirty_queue(cur_pl_id: String, sects_tbl: Dictionary, people_tbl: Dictionary, pslot: Dictionary) -> void:
	var qn: int = _s2_dirty_queue.size()
	if qn == 0:
		return
	if qn >= 4 and WorldSimBackend.is_native_available():
		var params := {
			"dirty_queue": _s2_dirty_queue,
			"slot_recs": _slot_recs,
			"slot_ids": _slot_ids,
			"sects_tbl": sects_tbl,
			"people_tbl": people_tbl,
			"person_slot": pslot,
			"world_tbl": _tables.world,
			"living_dict": _living,
			"living_ok": _living_ok,
			"living_slots_ok": _living_slots_ok,
			"player_id": _player_id,
			"player_id_ok": _player_id_ok,
			"cur_pl_id": cur_pl_id,
			"sid_to_idx": _s2_ctx_sid_to_idx,
			"place_to_idx": _s2_ctx_place_to_idx,
			"place_idx_to_ridx": _s2_ctx_place_idx_to_ridx,
			"place_ridx": _s2_ctx_place_ridx,
			"innate_vars": _s2_ctx_innate_vars,
			"pe_sr_from": _s2_ctx_pe_sr_from,
			"pe_sr_span": _s2_ctx_pe_sr_span,
			"pe_sr_w": _s2_ctx_pe_sr_w,
			"pe_sr_pv": _s2_ctx_pe_sr_pv,
			"pe_sr_vm": _s2_ctx_pe_sr_vm,
			"n_cap": _s2_ctx_n_cap,
			"pe_sect_rank": _s2_ctx_pe_sect_rank,
			"pe_rich_w": _s2_ctx_pe_rich_w,
			"pe_bless_w": _s2_ctx_pe_bless_w,
			"perk_life_pct": _s2_ctx_perk_life_pct,
			"perk_valid": _s2_ctx_perk_valid,
			"cap_p_step_add": _s2_ctx_cap_p_step_add,
			"age": _s2_age,
			"age_dirty": _s2_age_dirty,
			"flags": _s2_flags,
			"realm": _s2_realm,
			"stage": _s2_stage,
			"n_eff": _s2_n_eff,
			"sect_idx": _s2_sect_idx,
			"place_idx": _s2_place_idx,
			"reg_idx": _s2_reg_idx,
			"owner_slot": _s2_owner_slot,
			"parent_slot": _s2_parent_slot,
			"lifespan_bonus": _s2_lifespan_bonus,
			"perk_life_mult": _s2_perk_life_mult,
			"min_trait_expire": _s2_min_trait_expire,
			"tie_cult_pct": _s2_tie_cult_pct,
			"prov_sb_mult": _s2_prov_sb_mult,
			"bt_fate_realm": _s2_bt_fate_realm,
			"bt_fate_ok": _s2_bt_fate_ok,
			"authored_fate": _s2_authored_fate,
			"edge_score_base": _s2_edge_score_base,
			"cap_p_step_add_col": _s2_cap_p_step_add,
			"dirty": _s2_dirty,
		}
		var nres: Dictionary = WorldSimBackend.flush_s2_dirty_slots(params)
		if not nres.is_empty():
			_s2_age = nres["age"] as PackedFloat64Array
			_s2_age_dirty = nres["age_dirty"] as PackedByteArray
			_s2_flags = nres["flags"] as PackedByteArray
			_s2_realm = nres["realm"] as PackedInt32Array
			_s2_stage = nres["stage"] as PackedInt32Array
			_s2_n_eff = nres["n_eff"] as PackedInt32Array
			_s2_sect_idx = nres["sect_idx"] as PackedInt32Array
			_s2_place_idx = nres["place_idx"] as PackedInt32Array
			_s2_reg_idx = nres["reg_idx"] as PackedInt32Array
			_s2_owner_slot = nres["owner_slot"] as PackedInt32Array
			_s2_parent_slot = nres["parent_slot"] as PackedInt32Array
			_s2_lifespan_bonus = nres["lifespan_bonus"] as PackedFloat64Array
			_s2_perk_life_mult = nres["perk_life_mult"] as PackedFloat64Array
			_s2_min_trait_expire = nres["min_trait_expire"] as PackedInt32Array
			_s2_tie_cult_pct = nres["tie_cult_pct"] as PackedFloat64Array
			_s2_prov_sb_mult = nres["prov_sb_mult"] as PackedFloat64Array
			_s2_bt_fate_realm = nres["bt_fate_realm"] as PackedInt32Array
			_s2_bt_fate_ok = nres["bt_fate_ok"] as PackedByteArray
			_s2_authored_fate = nres["authored_fate"] as PackedInt32Array
			_s2_edge_score_base = nres["edge_score_base"] as PackedFloat64Array
			_s2_cap_p_step_add = nres["cap_p_step_add_col"] as PackedFloat64Array
			_s2_dirty = nres["dirty"] as PackedByteArray
			_living_ok = bool(nres["living_ok"])
			_living_slots_ok = bool(nres["living_slots_ok"])
			_player_id = str(nres["player_id"])
			_player_id_ok = bool(nres["player_id_ok"])
			_s2_dirty_syncs += int(nres["synced"])
			var fb_fates: PackedInt32Array = nres["fallback_fates_slots"] as PackedInt32Array
			if not fb_fates.is_empty():
				var rc_af: int = mini(maxi(_s2_ctx_r_count, 5), 15)
				for fsl in fb_fates:
					var fp_v: Variant = _slot_recs[fsl]
					if fp_v is Dictionary:
						_s2_authored_fate[fsl] = _s2_authored_fate_mask(fp_v as Dictionary, rc_af)
			_s2_dirty_queue.resize(0)
			return
	var n_slots: int = _slot_recs.size()
	for qi in qn:
		var sl: int = _s2_dirty_queue[qi]
		if sl >= 0 and sl < n_slots:
			_s2_dirty[sl] = 0
			_sync_s2_slot(sl, cur_pl_id, sects_tbl, people_tbl, pslot)
			_s2_dirty_syncs += 1
	_s2_dirty_queue.resize(0)


static func _index_keys_map(tbl: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var i: int = 0
	for k in tbl:
		out[k if k is String else str(k)] = i
		i += 1
	return out


## Ensures the persistent People Sim SoA is populated and synced for the current world state.
func ensure_people_soa(ctx: Dictionary = {}) -> void:
	ensure_person_slots()
	var cur_pl_id: String = str(ctx["player_id"]) if ctx.has("player_id") else player_id()
	var places_tbl: Dictionary = _tables.places
	var sects_tbl: Dictionary = _tables.sects
	var regs_tbl: Dictionary = _tables.regions
	var people_tbl: Dictionary = _tables.people
	var n_pl: int = places_tbl.size()
	var n_se: int = sects_tbl.size()
	var n_rg: int = regs_tbl.size()
	var pslot: Dictionary = _person_slot
	if ctx.is_empty() and _s2_soa_ready and _s2_age.size() == _slot_recs.size() and _s2_player_id == cur_pl_id and _s2_last_counts[0] == n_pl and _s2_last_counts[1] == n_se and _s2_last_counts[2] == n_rg and _s2_sects_keys_ver == _sects_keys_ver and _s2_regions_keys_ver == _regions_keys_ver:
		_flush_s2_dirty_queue(cur_pl_id, sects_tbl, people_tbl, pslot)
		ensure_living_slots()
		return
	var gd_v: Variant = ctx.get("gd", null)
	var gd: GameData = gd_v as GameData if gd_v is GameData else null
	var cur_gd_id: int = gd.get_instance_id() if gd != null else _s2_gd_id
	var eff_sig: String = str(ctx["geo_sig"]) if ctx.has("geo_sig") else ("%d:%d:%d:%d" % [n_pl, n_se, n_rg, cur_gd_id])
	var lut_changed: bool = false
	if gd != null and _s2_gd_id != cur_gd_id:
		_load_s2_gd_luts(gd)
		lut_changed = true
	if ctx.has("r_count"): _s2_ctx_r_count = int(ctx["r_count"])
	if ctx.has("n_cap"): _s2_ctx_n_cap = int(ctx["n_cap"])
	if ctx.has("innate_vars"): _s2_ctx_innate_vars = ctx["innate_vars"] as Dictionary
	if ctx.has("perk_life_pct"): _s2_ctx_perk_life_pct = ctx["perk_life_pct"] as Dictionary
	if ctx.has("perk_valid"): _s2_ctx_perk_valid = ctx["perk_valid"] as Dictionary
	if ctx.has("cap_p_step_add"): _s2_ctx_cap_p_step_add = ctx["cap_p_step_add"] as Dictionary
	if ctx.has("pe_sr_from"): _s2_ctx_pe_sr_from = float(ctx["pe_sr_from"])
	if ctx.has("pe_sr_span"): _s2_ctx_pe_sr_span = float(ctx["pe_sr_span"])
	if ctx.has("pe_sr_w"): _s2_ctx_pe_sr_w = float(ctx["pe_sr_w"])
	if ctx.has("pe_sr_pv"): _s2_ctx_pe_sr_pv = float(ctx["pe_sr_pv"])
	if ctx.has("pe_sr_vm"): _s2_ctx_pe_sr_vm = float(ctx["pe_sr_vm"])
	if ctx.has("pe_sect_rank"): _s2_ctx_pe_sect_rank = ctx["pe_sect_rank"] as Dictionary
	if ctx.has("pe_rich_w"): _s2_ctx_pe_rich_w = float(ctx["pe_rich_w"])
	if ctx.has("pe_bless_w"): _s2_ctx_pe_bless_w = float(ctx["pe_bless_w"])
	# Decouple append-only place/sect additions from full `_build_all_s2_slots()` rebuilds when tables didn't reorder.
	var geo_append_only: bool = false
	if (
		_s2_soa_ready and not lut_changed and _s2_player_id == cur_pl_id
		and _s2_last_counts[2] == n_rg and n_pl >= _s2_last_counts[0] and n_se >= _s2_last_counts[1]
		and _s2_regions_keys_ver == _regions_keys_ver and (n_se > _s2_last_counts[1] or _s2_sects_keys_ver == _sects_keys_ver)
		and (n_pl > _s2_last_counts[0] or n_se > _s2_last_counts[1])
		and not ctx.has("geo_sig") and not ctx.has("sid_to_idx") and not ctx.has("place_to_idx")
		and not ctx.has("pid_to_idx") and not ctx.has("place_ridx")
		and _s2_geo_sig == ("%d:%d:%d:%d" % [_s2_last_counts[0], _s2_last_counts[1], _s2_last_counts[2], _s2_gd_id])
	):
		var old_n_pl: int = _s2_last_counts[0]
		var old_n_se: int = _s2_last_counts[1]
		var prefix_ok: bool = true
		if n_se > old_n_se:
			prefix_ok = _s2_ctx_sid_to_idx.size() == old_n_se
			var si_k: int = 0
			if prefix_ok:
				for sk in sects_tbl:
					var sk_s: String = sk if sk is String else str(sk)
					if si_k < old_n_se:
						if int(_s2_ctx_sid_to_idx.get(sk_s, -1)) != si_k: prefix_ok = false; break
					else: _s2_ctx_sid_to_idx[sk_s] = si_k
					si_k += 1
		if prefix_ok and n_pl > old_n_pl:
			prefix_ok = _s2_ctx_place_to_idx.size() == old_n_pl
			var pi_k: int = 0
			var new_pks: Array[String] = []
			var new_pvs: Array = []
			if prefix_ok:
				for pk in places_tbl:
					var pk_s: String = pk if pk is String else str(pk)
					if pi_k < old_n_pl:
						if int(_s2_ctx_place_to_idx.get(pk_s, -1)) != pi_k: prefix_ok = false; break
					else: new_pks.append(pk_s); new_pvs.append(places_tbl[pk])
					pi_k += 1
			if prefix_ok:
				var old_pi2r: int = _s2_ctx_place_idx_to_ridx.size()
				if old_pi2r < n_pl:
					_s2_ctx_place_idx_to_ridx.resize(n_pl)
					for ri_z in range(old_pi2r, n_pl): _s2_ctx_place_idx_to_ridx[ri_z] = -1
				for ai in new_pks.size():
					var npk: String = new_pks[ai]
					var nidx: int = old_n_pl + ai
					_s2_ctx_place_to_idx[npk] = nidx
					var pl_v: Variant = new_pvs[ai]
					var ridx_v: int = -1
					if pl_v is Dictionary:
						var rid_s: String = _str_field(pl_v as Dictionary, "region_id")
						if rid_s != "": ridx_v = int(_s2_ctx_reg_to_idx.get(rid_s, -1))
					_s2_ctx_place_ridx[npk] = ridx_v
					_s2_ctx_place_idx_to_ridx[nidx] = ridx_v
		if prefix_ok:
			_s2_last_counts[0] = n_pl
			_s2_last_counts[1] = n_se; _s2_sects_keys_ver = _sects_keys_ver
			_s2_geo_sig = eff_sig
			geo_append_only = true
			if _s2_age.size() == _slot_recs.size():
				_flush_s2_dirty_queue(cur_pl_id, sects_tbl, people_tbl, pslot)
				if not bool(ctx.get("skip_living_slots", false)): ensure_living_slots()
				return
	var geo_changed: bool = (
		not _s2_soa_ready
		or _s2_geo_sig != eff_sig or _s2_last_counts[0] != n_pl or _s2_last_counts[1] != n_se or _s2_last_counts[2] != n_rg or _s2_sects_keys_ver != _sects_keys_ver or _s2_regions_keys_ver != _regions_keys_ver
	)
	if ctx.has("sid_to_idx"): _s2_ctx_sid_to_idx = ctx["sid_to_idx"] as Dictionary
	elif geo_changed and not geo_append_only: _s2_ctx_sid_to_idx = _index_keys_map(sects_tbl)
	var has_ctx_p2i: bool = ctx.has("place_to_idx") or ctx.has("pid_to_idx")
	var has_ctx_pr: bool = ctx.has("place_ridx")
	if ctx.has("place_to_idx"): _s2_ctx_place_to_idx = ctx["place_to_idx"] as Dictionary
	elif ctx.has("pid_to_idx"): _s2_ctx_place_to_idx = ctx["pid_to_idx"] as Dictionary
	elif geo_changed: _s2_ctx_place_to_idx = _index_keys_map(places_tbl)
	if has_ctx_pr:
		_s2_ctx_place_ridx = ctx["place_ridx"] as Dictionary
		if ctx.has("reg_to_idx"): _s2_ctx_reg_to_idx = ctx["reg_to_idx"] as Dictionary
		elif geo_changed: _s2_ctx_reg_to_idx = _index_keys_map(regs_tbl)
	elif geo_changed:
		var rmap: Dictionary = _index_keys_map(regs_tbl)
		_s2_ctx_reg_to_idx = rmap
		var prmap: Dictionary = {}
		for pk in places_tbl:
			var pl_v: Variant = places_tbl[pk]
			var ridx_v: int = -1
			if pl_v is Dictionary:
				var rid_s: String = _str_field(pl_v as Dictionary, "region_id")
				if rid_s != "": ridx_v = int(rmap.get(rid_s, -1))
			prmap[pk if pk is String else str(pk)] = ridx_v
		_s2_ctx_place_ridx = prmap
	if has_ctx_p2i or has_ctx_pr or geo_changed:
		var max_pi: int = -1
		for pk_m in _s2_ctx_place_to_idx: max_pi = maxi(max_pi, int(_s2_ctx_place_to_idx[pk_m]))
		var pi2r := PackedInt32Array()
		pi2r.resize(max_pi + 1)
		pi2r.fill(-1)
		for pk_m in _s2_ctx_place_to_idx:
			var idx_m: int = int(_s2_ctx_place_to_idx[pk_m])
			if idx_m >= 0: pi2r[idx_m] = int(_s2_ctx_place_ridx.get(pk_m, -1))
		_s2_ctx_place_idx_to_ridx = pi2r
	var n_slots: int = _slot_recs.size()
	var old_s2_n: int = _s2_age.size()
	if _s2_soa_ready and _s2_geo_sig == eff_sig and _s2_player_id == cur_pl_id and not lut_changed and n_slots > old_s2_n:
		_resize_s2_columns(n_slots)
		for sl_new in range(old_s2_n, n_slots):
			_s2_age_dirty[sl_new] = 0
			_s2_dirty[sl_new] = 0
			_sync_s2_slot(sl_new, cur_pl_id, sects_tbl, people_tbl, pslot)
		_flush_s2_dirty_queue(cur_pl_id, sects_tbl, people_tbl, pslot)
	elif not _s2_soa_ready or _s2_geo_sig != eff_sig or _s2_player_id != cur_pl_id or lut_changed or old_s2_n != n_slots:
		if _any_age_dirty: flush_all_ages()
		_resize_s2_columns(n_slots)
		_s2_age_dirty.fill(0)
		_s2_dirty.fill(0)
		_s2_dirty_queue.resize(0)
		_build_all_s2_slots(n_slots, cur_pl_id, sects_tbl, pslot)
		_s2_geo_sig = eff_sig
		_s2_player_id = cur_pl_id
		_s2_gd_id = cur_gd_id
		_s2_last_counts[0] = n_pl
		_s2_last_counts[1] = n_se
		_s2_last_counts[2] = n_rg; _s2_sects_keys_ver = _sects_keys_ver; _s2_regions_keys_ver = _regions_keys_ver
		_s2_soa_ready = true
		_s2_full_builds += 1
	else:
		_flush_s2_dirty_queue(cur_pl_id, sects_tbl, people_tbl, pslot)
	if not bool(ctx.get("skip_living_slots", false)):
		ensure_living_slots()


func _load_s2_gd_luts(gd: GameData) -> void:
	var r_arr: Array = gd.realms()
	_s2_ctx_r_count = r_arr.size() if not r_arr.is_empty() else 5
	var rl_n: int = r_arr.size()
	_s2_ctx_realm_lifespans.resize(rl_n)
	for ri_l in rl_n:
		_s2_ctx_realm_lifespans[ri_l] = maxf(1.0, float(gd.realm(ri_l).get("lifespan", 120.0)))
	var attr: Dictionary = gd.attributes()
	_s2_ctx_n_cap = int(Dictionary(attr.get("linh_can", {})).get("n_cap", 5)) if not attr.is_empty() else 5
	var ivars: Dictionary = {}
	for vdef in gd.variant_defs():
		if vdef is Dictionary and str((vdef as Dictionary).get("origin", "")) == "innate":
			ivars[str((vdef as Dictionary).get("id", ""))] = true
	_s2_ctx_innate_vars = ivars
	_s2_ctx_pe_sr_from = 0.0
	_s2_ctx_pe_sr_span = 0.0
	_s2_ctx_pe_sr_w = 0.0
	_s2_ctx_pe_sr_pv = 0.0
	_s2_ctx_pe_sr_vm = 0.0
	_s2_ctx_pe_sect_rank = {}
	_s2_ctx_pe_rich_w = 0.0
	_s2_ctx_pe_bless_w = 0.0
	var plife: Dictionary = {}
	var pval: Dictionary = {}
	if gd.registry.has_file("character_edges"):
		var pe_cfg: Dictionary = ProgressionEdges.config(gd)
		for pk in Array(pe_cfg.get("perks", [])):
			if pk is Dictionary:
				var pkd: Dictionary = pk as Dictionary
				var pkid: String = str(pkd.get("id", ""))
				if pkid != "":
					pval[pkid] = true
					var lpct: float = 0.0
					for fx in Array(pkd.get("effects", [])):
						if fx is Dictionary and str((fx as Dictionary).get("stat", "")) == "lifespan_pct":
							lpct += float((fx as Dictionary).get("value", 0.0))
					if lpct != 0.0:
						plife[pkid] = lpct
		var npc_v: Variant = pe_cfg.get("npc", null)
		if npc_v is Dictionary:
			var npc_cfg: Dictionary = npc_v as Dictionary
			var sr_v: Variant = npc_cfg.get("strong_root", null)
			if sr_v is Dictionary:
				var sr: Dictionary = sr_v as Dictionary
				_s2_ctx_pe_sr_from = float(sr.get("purity_from", 0.0))
				_s2_ctx_pe_sr_span = float(sr.get("purity_to", 0.0)) - _s2_ctx_pe_sr_from
				_s2_ctx_pe_sr_w = float(sr.get("weight", 0.0))
				_s2_ctx_pe_sr_pv = float(sr.get("per_variant", 0.0))
				_s2_ctx_pe_sr_vm = float(sr.get("variant_max", 0.0))
			var srk_v: Variant = npc_cfg.get("sect_rank", null)
			_s2_ctx_pe_sect_rank = srk_v as Dictionary if srk_v is Dictionary else {}
			var rf_v: Variant = npc_cfg.get("rich_family", null)
			_s2_ctx_pe_rich_w = float((rf_v as Dictionary).get("weight", 0.0)) if rf_v is Dictionary else 0.0
			var bl_v: Variant = npc_cfg.get("blessing", null)
			_s2_ctx_pe_bless_w = float((bl_v as Dictionary).get("weight", 0.0)) if bl_v is Dictionary else 0.0
	_s2_ctx_perk_life_pct = plife
	_s2_ctx_perk_valid = pval
	var cadd: Dictionary = {}
	if gd.registry.has_file("dao_do_capabilities"):
		for cap_v in Array(gd.file("dao_do_capabilities").get("capabilities", [])):
			if cap_v is Dictionary:
				var cd: Dictionary = cap_v as Dictionary
				var fx_v: Variant = cd.get("npc_effect")
				if fx_v is Dictionary and str((fx_v as Dictionary).get("type", "")) == "p_step_add":
					cadd[int(cd.get("id", 0))] = float((fx_v as Dictionary).value)
	_s2_ctx_cap_p_step_add = cadd


func _resize_s2_columns(n: int) -> void:
	_s2_age.resize(n)
	_s2_age_dirty.resize(n)
	_s2_flags.resize(n)
	_s2_realm.resize(n)
	_s2_stage.resize(n)
	_s2_n_eff.resize(n)
	_s2_sect_idx.resize(n)
	_s2_place_idx.resize(n)
	_s2_reg_idx.resize(n)
	_s2_owner_slot.resize(n)
	_s2_parent_slot.resize(n)
	_s2_lifespan_bonus.resize(n)
	_s2_perk_life_mult.resize(n)
	_s2_min_trait_expire.resize(n)
	_s2_tie_cult_pct.resize(n)
	_s2_prov_sb_mult.resize(n)
	_s2_bt_fate_realm.resize(n)
	_s2_bt_fate_ok.resize(n)
	_s2_authored_fate.resize(n)
	_s2_edge_score_base.resize(n)
	_s2_cap_p_step_add.resize(n)
	_s2_dirty.resize(n)


func _append_s2_slot(nsl: int) -> void:
	_s2_age.append(0.0)
	_s2_age_dirty.append(0)
	_s2_flags.append(0)
	_s2_realm.append(0)
	_s2_stage.append(0)
	_s2_n_eff.append(-1)
	_s2_sect_idx.append(-1)
	_s2_place_idx.append(-1)
	_s2_reg_idx.append(-1)
	_s2_owner_slot.append(-1)
	_s2_parent_slot.append(-1)
	_s2_lifespan_bonus.append(0.0)
	_s2_perk_life_mult.append(1.0)
	_s2_min_trait_expire.append(S2_NO_EXPIRE)
	_s2_tie_cult_pct.append(0.0)
	_s2_prov_sb_mult.append(1.0)
	_s2_bt_fate_realm.append(-1)
	_s2_bt_fate_ok.append(0)
	_s2_authored_fate.append(0)
	_s2_edge_score_base.append(0.0)
	_s2_cap_p_step_add.append(0.0)
	_s2_dirty.append(1)
	_s2_dirty_queue.append(nsl)


static func _s2_parse_traits(nt: Dictionary) -> Vector2i:
	var waning: int = 0
	var raw_h: Variant = nt.get("health")
	if raw_h is Array:
		if not (raw_h as Array).is_empty() and (raw_h as Array).has("waning_years"):
			waning = S2_FLAG_HAS_WANING
	elif raw_h is String and (raw_h as String) == "waning_years":
		waning = S2_FLAG_HAS_WANING
	var min_exp: int = S2_NO_EXPIRE
	var gained_v: Variant = nt.get("gained")
	if gained_v is Array and not (gained_v as Array).is_empty():
		for ge in gained_v as Array:
			if ge is Dictionary:
				var eg_v: Variant = (ge as Dictionary).get("expires")
				var eg: int = 0 if eg_v == null else int(eg_v)
				if eg >= 0 and eg < min_exp:
					min_exp = eg
	var cop_v: Variant = nt.get("coping")
	if cop_v is Dictionary and not (cop_v as Dictionary).is_empty():
		var cd: Dictionary = cop_v as Dictionary
		var hard_v: Variant = cd.get("hardened")
		if (hard_v == null or not bool(hard_v)) and "expires" in cd:
			var ec: int = int(cd["expires"])
			if ec < min_exp:
				min_exp = ec
	return Vector2i(waning, min_exp)


static func _s2_tie_cult_sum(tr_arr: Array) -> float:
	var tie_pct: float = 0.0
	for r in tr_arr:
		if r is Dictionary and (r as Dictionary).get("stat") == "cultivation_speed_pct":
			var tv_v: Variant = (r as Dictionary).get("value")
			if tv_v != null:
				tie_pct += float(tv_v)
	return tie_pct


static func _s2_authored_fate_mask(p: Dictionary, rc_af: int) -> int:
	var af_mask: int = 0
	for ri_af in rc_af:
		var af_v: Variant = ProgressionEdges.authored_fate(p, ri_af)
		if af_v != null:
			af_mask |= (2 if bool(af_v) else 1) << (ri_af * 2)
	return af_mask


func _s2_eval_linh_can(
	lc: Dictionary,
	innate_vars: Dictionary,
	has_innate_vars: bool,
	pe_sr_from: float,
	pe_sr_span: float,
	pe_sr_w: float,
	pe_sr_pv: float,
	pe_sr_vm: float,
	n_cap: int
) -> int:
	var n_eff: int = 0
	var score_add: float = 0.0
	var els_v: Variant = lc.get("elements")
	var vars_v: Variant = lc.get("variants")
	var has_vars: bool = vars_v is Dictionary and not (vars_v as Dictionary).is_empty()
	if els_v is Dictionary:
		var els: Dictionary = els_v as Dictionary
		var n_els: int = els.size()
		n_eff = n_els
		if n_els > 0:
			if pe_sr_span > 0.0:
				var avg: float = 0.0
				for ev in els.values():
					avg += float(ev)
				var frac: float = clampf((avg / float(n_els) - pe_sr_from) / pe_sr_span, 0.0, 1.0)
				if frac > 0.0:
					score_add += frac * pe_sr_w
			if has_vars:
				var bd: int = (vars_v as Dictionary).size()
				if bd > 0:
					score_add += minf(float(bd) * pe_sr_pv, pe_sr_vm)
	if has_vars and has_innate_vars:
		for vv in vars_v as Dictionary:
			if (vv if vv is String else str(vv)) in innate_vars:
				n_eff += 1
	_s2_tmp_f = score_add
	return n_cap if n_eff > n_cap else n_eff


func _s2_eval_perks(
	pks_arr: Array,
	is_beast: bool,
	perk_life_pct: Dictionary,
	has_perk_life: bool,
	perk_valid: Dictionary,
	has_perk_valid: bool,
	pe_bless_w: float
) -> float:
	var life_pct: float = 0.0
	var score_add: float = 0.0
	var check_life: bool = not is_beast and has_perk_life
	for raw_pk in pks_arr:
		var pks_s: String = raw_pk if raw_pk is String else str(raw_pk)
		if check_life:
			var lpv: Variant = perk_life_pct.get(pks_s)
			if lpv != null:
				life_pct += float(lpv)
		if has_perk_valid and pks_s in perk_valid:
			score_add += pe_bless_w
	_s2_tmp_f = score_add
	return life_pct


static func _s2_eval_caps(caps_arr: Array, cap_p_step_add: Dictionary) -> float:
	var cap_add: float = 0.0
	for raw_c in caps_arr:
		var cv: Variant = cap_p_step_add.get(int(raw_c))
		if cv != null:
			cap_add += float(cv)
	return cap_add


func _build_all_s2_slots(n_slots: int, cur_pl_id: String, sects_tbl: Dictionary, pslot: Dictionary) -> void:
	var sect_leader_set: Dictionary = {}
	var sect_leader_by_sid: Dictionary = {}
	for sk in sects_tbl:
		var srec_v: Variant = sects_tbl[sk]
		if srec_v is Dictionary:
			var lid_s: String = _str_field(srec_v as Dictionary, "leader_id")
			if lid_s != "":
				sect_leader_set[lid_s] = true
				sect_leader_by_sid[sk if sk is String else str(sk)] = lid_s
	var has_sect_leaders: bool = not sect_leader_set.is_empty()
	_s2_sect_idx.fill(-1)
	_s2_place_idx.fill(-1)
	_s2_reg_idx.fill(-1)
	_s2_owner_slot.fill(-1)
	_s2_parent_slot.fill(-1)
	_s2_lifespan_bonus.fill(0.0)
	_s2_perk_life_mult.fill(1.0)
	_s2_min_trait_expire.fill(S2_NO_EXPIRE)
	_s2_tie_cult_pct.fill(0.0)
	_s2_prov_sb_mult.fill(1.0)
	_s2_bt_fate_realm.fill(-1)
	_s2_bt_fate_ok.fill(0)
	_s2_authored_fate.fill(0)
	_s2_cap_p_step_add.fill(0.0)
	# Move PackedArrays to refcount-1 locals so writes never trigger COW duplication.
	var s2_age: PackedFloat64Array = _s2_age
	_s2_age = PackedFloat64Array()
	var s2_flags: PackedByteArray = _s2_flags
	_s2_flags = PackedByteArray()
	var s2_realm: PackedInt32Array = _s2_realm
	_s2_realm = PackedInt32Array()
	var s2_stage: PackedInt32Array = _s2_stage
	_s2_stage = PackedInt32Array()
	var s2_n_eff: PackedInt32Array = _s2_n_eff
	_s2_n_eff = PackedInt32Array()
	var s2_sect_idx: PackedInt32Array = _s2_sect_idx
	_s2_sect_idx = PackedInt32Array()
	var s2_place_idx: PackedInt32Array = _s2_place_idx
	_s2_place_idx = PackedInt32Array()
	var s2_reg_idx: PackedInt32Array = _s2_reg_idx
	_s2_reg_idx = PackedInt32Array()
	var s2_owner_slot: PackedInt32Array = _s2_owner_slot
	_s2_owner_slot = PackedInt32Array()
	var s2_parent_slot: PackedInt32Array = _s2_parent_slot
	_s2_parent_slot = PackedInt32Array()
	var s2_lifespan_bonus: PackedFloat64Array = _s2_lifespan_bonus
	_s2_lifespan_bonus = PackedFloat64Array()
	var s2_perk_life_mult: PackedFloat64Array = _s2_perk_life_mult
	_s2_perk_life_mult = PackedFloat64Array()
	var s2_min_trait_expire: PackedInt32Array = _s2_min_trait_expire
	_s2_min_trait_expire = PackedInt32Array()
	var s2_tie_cult_pct: PackedFloat64Array = _s2_tie_cult_pct
	_s2_tie_cult_pct = PackedFloat64Array()
	var s2_prov_sb_mult: PackedFloat64Array = _s2_prov_sb_mult
	_s2_prov_sb_mult = PackedFloat64Array()
	var s2_bt_fate_realm: PackedInt32Array = _s2_bt_fate_realm
	_s2_bt_fate_realm = PackedInt32Array()
	var s2_bt_fate_ok: PackedByteArray = _s2_bt_fate_ok
	_s2_bt_fate_ok = PackedByteArray()
	var s2_authored_fate: PackedInt32Array = _s2_authored_fate
	_s2_authored_fate = PackedInt32Array()
	var s2_edge_score_base: PackedFloat64Array = _s2_edge_score_base
	_s2_edge_score_base = PackedFloat64Array()
	var s2_cap_p_step_add: PackedFloat64Array = _s2_cap_p_step_add
	_s2_cap_p_step_add = PackedFloat64Array()
	var slot_recs: Array = _slot_recs
	var slot_ids: PackedStringArray = _slot_ids
	var sid_to_idx: Dictionary = _s2_ctx_sid_to_idx
	var place_to_idx: Dictionary = _s2_ctx_place_to_idx
	var place_ridx: Dictionary = _s2_ctx_place_ridx
	var pi2r: PackedInt32Array = _s2_ctx_place_idx_to_ridx
	var pi2r_n: int = pi2r.size()
	var n_cap: int = _s2_ctx_n_cap
	var rc_af: int = mini(maxi(_s2_ctx_r_count, 5), 15)
	var innate_vars: Dictionary = _s2_ctx_innate_vars
	var has_innate_vars: bool = not innate_vars.is_empty()
	var perk_life_pct: Dictionary = _s2_ctx_perk_life_pct
	var has_perk_life: bool = not perk_life_pct.is_empty()
	var perk_valid: Dictionary = _s2_ctx_perk_valid
	var has_perk_valid: bool = not perk_valid.is_empty()
	var cap_p_step_add: Dictionary = _s2_ctx_cap_p_step_add
	var has_cap_add: bool = not cap_p_step_add.is_empty()
	var pe_sr_from: float = _s2_ctx_pe_sr_from
	var pe_sr_span: float = _s2_ctx_pe_sr_span
	var pe_sr_w: float = _s2_ctx_pe_sr_w
	var pe_sr_pv: float = _s2_ctx_pe_sr_pv
	var pe_sr_vm: float = _s2_ctx_pe_sr_vm
	var pe_sect_rank: Dictionary = _s2_ctx_pe_sect_rank
	var has_sect_rank: bool = not pe_sect_rank.is_empty()
	var pe_rich_w: float = _s2_ctx_pe_rich_w
	var pe_bless_w: float = _s2_ctx_pe_bless_w
	var living_dict: Dictionary = _living
	var living_ok: bool = _living_ok
	var pl_id_cur: String = _player_id
	var pl_id_ok: bool = _player_id_ok
	var direct_liv_slots: bool = _slots_in_table_order
	var liv_slots := PackedInt32Array()
	if direct_liv_slots:
		liv_slots.resize(n_slots)
	var liv_n: int = 0
	for sl in n_slots:
		var rec_v: Variant = slot_recs[sl]
		if not (rec_v is Dictionary) or (rec_v as Dictionary).is_empty():
			s2_age[sl] = 0.0
			s2_flags[sl] = 0
			s2_realm[sl] = 0
			s2_stage[sl] = 0
			s2_n_eff[sl] = -1
			s2_sect_idx[sl] = -1
			s2_place_idx[sl] = -1
			s2_reg_idx[sl] = -1
			s2_edge_score_base[sl] = 0.0
			continue
		var p: Dictionary = rec_v as Dictionary
		var pid: String = slot_ids[sl]
		var alive_v: Variant = p.get("alive")
		var alive: bool = true if alive_v == null else bool(alive_v)
		var is_pl: bool = p.get("is_player") != null and bool(p["is_player"])
		var is_beast: bool = p.get("is_beast") != null and bool(p["is_beast"])
		if alive:
			if direct_liv_slots:
				liv_slots[liv_n] = sl
			liv_n += 1
		elif living_ok and pid != "" and pid in living_dict:
			living_dict.erase(pid)
		if is_pl and alive:
			if pl_id_cur != pid:
				pl_id_cur = pid
				pl_id_ok = true
		elif pl_id_cur == pid:
			pl_id_cur = ""
		var age_v: Variant = p.get("age")
		s2_age[sl] = 0.0 if age_v == null else float(age_v)
		var rl_v: Variant = p.get("realm_index")
		var realm_index: int = 0 if rl_v == null else int(rl_v)
		s2_realm[sl] = realm_index
		var st_v: Variant = p.get("stage")
		s2_stage[sl] = 0 if st_v == null else int(st_v)
		var sid_v: Variant = p.get("sect_id")
		var sid_p: String = ""
		if sid_v != null:
			sid_p = sid_v if sid_v is String else str(sid_v)
			if not sid_p.is_empty():
				var si_v: Variant = sid_to_idx.get(sid_p)
				if si_v != null:
					s2_sect_idx[sl] = int(si_v)
		var loc_v: Variant = p.get("location_id")
		if loc_v != null:
			var loc_id: String = loc_v if loc_v is String else str(loc_v)
			if not loc_id.is_empty():
				var pi_v: Variant = place_to_idx.get(loc_id)
				if pi_v != null:
					var pidx: int = int(pi_v)
					s2_place_idx[sl] = pidx
					if pidx >= 0 and pidx < pi2r_n:
						s2_reg_idx[sl] = pi2r[pidx]
					else:
						var ri_v: Variant = place_ridx.get(loc_id)
						if ri_v != null:
							s2_reg_idx[sl] = int(ri_v)
				else:
					var ri_v2: Variant = place_ridx.get(loc_id)
					if ri_v2 != null:
						s2_reg_idx[sl] = int(ri_v2)
		var fl: int = (
			(S2_FLAG_ALIVE if alive else 0)
			| (S2_FLAG_IS_PLAYER if is_pl else 0)
			| (S2_FLAG_IS_BEAST if is_beast else 0)
			| (S2_FLAG_IS_CAST if ((p.get("is_special_cast") == true) or (p.get("fixed") == true) or (p.get("cast_key") is String and not (p["cast_key"] as String).strip_edges().is_empty())) else 0)
		)
		if has_sect_leaders and sid_p != "" and pid in sect_leader_set and sect_leader_by_sid.get(sid_p) == pid:
			fl |= S2_FLAG_IS_SECT_LEADER
		if ("attitude" in p and p["attitude"]) or ("met_player" in p and p["met_player"]):
			fl |= S2_FLAG_HAS_ATT_OR_MET
		if realm_index >= 2 and "natal_item_id" in p:
			var nat_v: Variant = p["natal_item_id"]
			if nat_v != null and (nat_v if nat_v is String else str(nat_v)) != "":
				fl |= S2_FLAG_HAS_NATAL_CF
		var nt_v: Variant = p.get("npc_traits")
		if nt_v is Dictionary and not (nt_v as Dictionary).is_empty():
			var ti: Vector2i = _s2_parse_traits(nt_v as Dictionary)
			fl |= ti.x
			if ti.y != S2_NO_EXPIRE:
				s2_min_trait_expire[sl] = ti.y
		s2_flags[sl] = fl
		if is_beast and "owner_id" in p:
			var oid: String = _str_field(p, "owner_id")
			if oid != "":
				if cur_pl_id != "" and oid == cur_pl_id:
					s2_owner_slot[sl] = S2_OWNER_PLAYER
				else:
					var osl_v: Variant = pslot.get(oid)
					s2_owner_slot[sl] = (
						int(osl_v) if (osl_v != null and slot_recs[int(osl_v)] != null) else S2_OWNER_MISSING
					)
		if "parent_id" in p:
			var par_v: Variant = p["parent_id"]
			if par_v is String and not (par_v as String).is_empty():
				var psl_v: Variant = pslot.get(par_v)
				if psl_v != null and slot_recs[int(psl_v)] != null:
					s2_parent_slot[sl] = int(psl_v)
		if "lifespan_bonus" in p and p["lifespan_bonus"] != null:
			var lb_f: float = float(p["lifespan_bonus"])
			if lb_f != 0.0:
				s2_lifespan_bonus[sl] = lb_f
		var tie_pct_init: float = 0.0
		if "tie_rows" in p:
			var tr_v: Variant = p["tie_rows"]
			if tr_v is Array and not (tr_v as Array).is_empty():
				tie_pct_init = _s2_tie_cult_sum(tr_v as Array)
		if not is_beast:
			tie_pct_init += s2_extra_cult_pct(p)
		if tie_pct_init != 0.0:
			s2_tie_cult_pct[sl] = tie_pct_init
		if "prov" in p or "stone_boost" in p:
			var pv_f: float = float(p["prov"]) if ("prov" in p and p["prov"] != null) else 0.0
			var sb_f: float = float(p["stone_boost"]) if ("stone_boost" in p and p["stone_boost"] != null) else 0.0
			if pv_f != 0.0 or sb_f != 0.0:
				s2_prov_sb_mult[sl] = (1.0 + pv_f) * (1.0 + sb_f)
		var fate_v: Variant = p.get("bt_fate")
		if fate_v is Dictionary and not (fate_v as Dictionary).is_empty():
			var fd: Dictionary = fate_v as Dictionary
			var fr_v: Variant = fd.get("realm")
			s2_bt_fate_realm[sl] = -1 if fr_v == null else int(fr_v)
			s2_bt_fate_ok[sl] = 1 if (fd.get("ok") != null and bool(fd["ok"])) else 0
		if not is_beast and "fates" in p:
			var af_mask: int = _s2_authored_fate_mask(p, rc_af)
			if af_mask != 0:
				s2_authored_fate[sl] = af_mask
		var score_total: float = 0.0
		var lc_v: Variant = p.get("linh_can")
		if lc_v is Dictionary:
			s2_n_eff[sl] = _s2_eval_linh_can(
				lc_v as Dictionary,
				innate_vars,
				has_innate_vars,
				pe_sr_from,
				pe_sr_span,
				pe_sr_w,
				pe_sr_pv,
				pe_sr_vm,
				n_cap
			)
			score_total += _s2_tmp_f
		else:
			s2_n_eff[sl] = 0
		if has_sect_rank:
			var rank_v: Variant = p.get("sect_rank")
			if rank_v != null:
				var rw: Variant = pe_sect_rank.get(rank_v if rank_v is String else str(rank_v))
				if rw != null:
					score_total += float(rw)
		if p.get("background") == "rich_family":
			score_total += pe_rich_w
		if "perks" in p:
			var pks_v: Variant = p["perks"]
			if pks_v is Array and not (pks_v as Array).is_empty():
				var life_pct: float = _s2_eval_perks(
					pks_v as Array, is_beast, perk_life_pct, has_perk_life, perk_valid, has_perk_valid, pe_bless_w
				)
				score_total += _s2_tmp_f
				if life_pct != 0.0:
					s2_perk_life_mult[sl] = maxf(0.0, 1.0 + life_pct / 100.0)
		s2_edge_score_base[sl] = score_total
		var cap_add_init: float = 0.0
		if has_cap_add and "capabilities" in p:
			var caps_v: Variant = p["capabilities"]
			if caps_v is Array and not (caps_v as Array).is_empty():
				cap_add_init = _s2_eval_caps(caps_v as Array, cap_p_step_add)
		if not is_beast:
			cap_add_init += s2_lineage_bt_bonus(p)
		if cap_add_init != 0.0:
			s2_cap_p_step_add[sl] = cap_add_init
	_s2_age = s2_age
	_s2_flags = s2_flags
	_s2_realm = s2_realm
	_s2_stage = s2_stage
	_s2_n_eff = s2_n_eff
	_s2_sect_idx = s2_sect_idx
	_s2_place_idx = s2_place_idx
	_s2_reg_idx = s2_reg_idx
	_s2_owner_slot = s2_owner_slot
	_s2_parent_slot = s2_parent_slot
	_s2_lifespan_bonus = s2_lifespan_bonus
	_s2_perk_life_mult = s2_perk_life_mult
	_s2_min_trait_expire = s2_min_trait_expire
	_s2_tie_cult_pct = s2_tie_cult_pct
	_s2_prov_sb_mult = s2_prov_sb_mult
	_s2_bt_fate_realm = s2_bt_fate_realm
	_s2_bt_fate_ok = s2_bt_fate_ok
	_s2_authored_fate = s2_authored_fate
	_s2_edge_score_base = s2_edge_score_base
	_s2_cap_p_step_add = s2_cap_p_step_add
	if living_ok and living_dict.size() != liv_n:
		living_ok = false
	_living_ok = living_ok
	if direct_liv_slots and living_ok:
		liv_slots.resize(liv_n)
		_living_slots = liv_slots
		_living_slots_ok = true
		_living_slots_missing_adds = false
	else:
		_living_slots_ok = false
		_living_slots_missing_adds = true
	_player_id = pl_id_cur
	_player_id_ok = pl_id_ok


func _sync_s2_slot(
	sl: int, cur_pl_id: String, sects_tbl: Dictionary, people_tbl: Dictionary, pslot: Dictionary
) -> void:
	var rec_v: Variant = _slot_recs[sl]
	if not (rec_v is Dictionary) or (rec_v as Dictionary).is_empty():
		_s2_age[sl] = 0.0
		_s2_age_dirty[sl] = 0
		_s2_flags[sl] = 0
		_s2_realm[sl] = 0
		_s2_stage[sl] = 0
		_s2_n_eff[sl] = -1
		_s2_sect_idx[sl] = -1
		_s2_place_idx[sl] = -1
		_s2_reg_idx[sl] = -1
		_s2_owner_slot[sl] = -1
		_s2_parent_slot[sl] = -1
		_s2_lifespan_bonus[sl] = 0.0
		_s2_perk_life_mult[sl] = 1.0
		_s2_min_trait_expire[sl] = S2_NO_EXPIRE
		_s2_tie_cult_pct[sl] = 0.0
		_s2_prov_sb_mult[sl] = 1.0
		_s2_bt_fate_realm[sl] = -1
		_s2_bt_fate_ok[sl] = 0
		_s2_authored_fate[sl] = 0
		_s2_edge_score_base[sl] = 0.0
		_s2_cap_p_step_add[sl] = 0.0
		return
	var p: Dictionary = rec_v as Dictionary
	var pid: String = _slot_ids[sl] if sl < _slot_ids.size() else ""
	if pid == "":
		pid = _str_field(p, "id")
	var alive_v: Variant = p.get("alive")
	var alive: bool = true if alive_v == null else bool(alive_v)
	var is_pl: bool = p.get("is_player") != null and bool(p["is_player"])
	var is_beast: bool = p.get("is_beast") != null and bool(p["is_beast"])
	if _living_ok and pid != "":
		if alive:
			if not (pid in _living):
				_living_ok = false
				_living_slots_ok = false
		elif pid in _living:
			_living.erase(pid)
			_living_slots_ok = false
	if is_pl and alive:
		if _player_id != pid:
			_player_id = pid
			_player_id_ok = true
	elif _player_id == pid:
		_player_id = ""
	if _s2_age_dirty[sl] == 0:
		var age_v: Variant = p.get("age")
		_s2_age[sl] = 0.0 if age_v == null else float(age_v)
	var rl_v: Variant = p.get("realm_index")
	var realm_index: int = 0 if rl_v == null else int(rl_v)
	var st_v: Variant = p.get("stage")
	_s2_realm[sl] = realm_index
	_s2_stage[sl] = 0 if st_v == null else int(st_v)
	var sid_p: String = _str_field(p, "sect_id")
	var loc_id: String = _str_field(p, "location_id")
	_s2_sect_idx[sl] = int(_s2_ctx_sid_to_idx.get(sid_p, -1)) if sid_p != "" else -1
	if loc_id != "":
		var pidx: int = int(_s2_ctx_place_to_idx.get(loc_id, -1))
		_s2_place_idx[sl] = pidx
		_s2_reg_idx[sl] = (
			_s2_ctx_place_idx_to_ridx[pidx]
			if (pidx >= 0 and pidx < _s2_ctx_place_idx_to_ridx.size())
			else int(_s2_ctx_place_ridx.get(loc_id, -1))
		)
	else:
		_s2_place_idx[sl] = -1
		_s2_reg_idx[sl] = -1
	var fl: int = (
		(S2_FLAG_ALIVE if alive else 0)
		| (S2_FLAG_IS_PLAYER if is_pl else 0)
		| (S2_FLAG_IS_BEAST if is_beast else 0)
		| (S2_FLAG_IS_CAST if ((p.get("is_special_cast") == true) or (p.get("fixed") == true) or (p.get("cast_key") is String and not (p["cast_key"] as String).strip_edges().is_empty())) else 0)
	)
	if sid_p != "":
		var srec_v: Variant = sects_tbl.get(sid_p)
		if srec_v is Dictionary and _str_field(srec_v as Dictionary, "leader_id") == pid:
			fl |= S2_FLAG_IS_SECT_LEADER
	if ("attitude" in p and p["attitude"]) or ("met_player" in p and p["met_player"]):
		fl |= S2_FLAG_HAS_ATT_OR_MET
	if realm_index >= 2 and _str_field(p, "natal_item_id") != "":
		fl |= S2_FLAG_HAS_NATAL_CF
	var min_exp: int = S2_NO_EXPIRE
	var nt_v: Variant = p.get("npc_traits")
	if nt_v is Dictionary and not (nt_v as Dictionary).is_empty():
		var ti: Vector2i = _s2_parse_traits(nt_v as Dictionary)
		fl |= ti.x
		min_exp = ti.y
	_s2_flags[sl] = fl
	_s2_min_trait_expire[sl] = min_exp
	var owner_sl: int = -1
	if is_beast and "owner_id" in p:
		var oid: String = _str_field(p, "owner_id")
		if oid != "":
			if cur_pl_id != "" and oid == cur_pl_id:
				owner_sl = S2_OWNER_PLAYER
			elif oid in people_tbl:
				var osl_v: Variant = pslot.get(oid)
				owner_sl = int(osl_v) if osl_v != null else S2_OWNER_MISSING
			else:
				owner_sl = S2_OWNER_MISSING
	_s2_owner_slot[sl] = owner_sl
	var par_sl: int = -1
	if "parent_id" in p:
		var par_v: Variant = p["parent_id"]
		if par_v is String and not (par_v as String).is_empty() and (par_v as String) in people_tbl:
			var psl_v: Variant = pslot.get(par_v)
			if psl_v != null:
				par_sl = int(psl_v)
	_s2_parent_slot[sl] = par_sl
	_s2_lifespan_bonus[sl] = (
		float(p["lifespan_bonus"]) if ("lifespan_bonus" in p and p["lifespan_bonus"] != null) else 0.0
	)
	var tr_v: Variant = p.get("tie_rows")
	_s2_tie_cult_pct[sl] = (
		(_s2_tie_cult_sum(tr_v as Array) if (tr_v is Array and not (tr_v as Array).is_empty()) else 0.0)
		+ (0.0 if is_beast else s2_extra_cult_pct(p))
	)
	var pv_f: float = float(p["prov"]) if ("prov" in p and p["prov"] != null) else 0.0
	var sb_f: float = float(p["stone_boost"]) if ("stone_boost" in p and p["stone_boost"] != null) else 0.0
	_s2_prov_sb_mult[sl] = (1.0 + pv_f) * (1.0 + sb_f)
	var fate_v: Variant = p.get("bt_fate")
	if fate_v is Dictionary and not (fate_v as Dictionary).is_empty():
		var fd: Dictionary = fate_v as Dictionary
		var fr_v: Variant = fd.get("realm")
		_s2_bt_fate_realm[sl] = -1 if fr_v == null else int(fr_v)
		_s2_bt_fate_ok[sl] = 1 if (fd.get("ok") != null and bool(fd["ok"])) else 0
	else:
		_s2_bt_fate_realm[sl] = -1
		_s2_bt_fate_ok[sl] = 0
	_s2_authored_fate[sl] = (
		_s2_authored_fate_mask(p, mini(maxi(_s2_ctx_r_count, 5), 15)) if (not is_beast and "fates" in p) else 0
	)
	var score_total: float = 0.0
	var lc_v: Variant = p.get("linh_can")
	if lc_v is Dictionary:
		_s2_n_eff[sl] = _s2_eval_linh_can(
			lc_v as Dictionary,
			_s2_ctx_innate_vars,
			not _s2_ctx_innate_vars.is_empty(),
			_s2_ctx_pe_sr_from,
			_s2_ctx_pe_sr_span,
			_s2_ctx_pe_sr_w,
			_s2_ctx_pe_sr_pv,
			_s2_ctx_pe_sr_vm,
			_s2_ctx_n_cap
		)
		score_total += _s2_tmp_f
	else:
		_s2_n_eff[sl] = 0
	if not _s2_ctx_pe_sect_rank.is_empty():
		var rank_v: Variant = p.get("sect_rank")
		if rank_v != null:
			var rw: Variant = _s2_ctx_pe_sect_rank.get(rank_v if rank_v is String else str(rank_v))
			if rw != null:
				score_total += float(rw)
	if p.get("background") == "rich_family":
		score_total += _s2_ctx_pe_rich_w
	var life_mult: float = 1.0
	var pks_v: Variant = p.get("perks")
	if pks_v is Array and not (pks_v as Array).is_empty():
		var life_pct: float = _s2_eval_perks(
			pks_v as Array,
			is_beast,
			_s2_ctx_perk_life_pct,
			not _s2_ctx_perk_life_pct.is_empty(),
			_s2_ctx_perk_valid,
			not _s2_ctx_perk_valid.is_empty(),
			_s2_ctx_pe_bless_w
		)
		score_total += _s2_tmp_f
		if life_pct != 0.0:
			life_mult = maxf(0.0, 1.0 + life_pct / 100.0)
	_s2_perk_life_mult[sl] = life_mult
	_s2_edge_score_base[sl] = score_total
	var caps_v: Variant = p.get("capabilities")
	_s2_cap_p_step_add[sl] = (
		(
			_s2_eval_caps(caps_v as Array, _s2_ctx_cap_p_step_add)
			if (not _s2_ctx_cap_p_step_add.is_empty() and caps_v is Array and not (caps_v as Array).is_empty())
			else 0.0
		)
		+ (0.0 if is_beast else s2_lineage_bt_bonus(p))
	)


func _note_sect_leader_dirty(sid: String, record: Dictionary) -> void:
	if not _s2_soa_ready:
		return
	var old_v: Variant = _tables.sects.get(sid)
	if old_v is Dictionary:
		var old_lid: String = _str_field(old_v as Dictionary, "leader_id")
		if old_lid != "":
			mark_s2_dirty(old_lid)
	elif not _s2_ctx_sid_to_idx.has(sid) and _s2_last_counts[1] == _tables.sects.size() and _s2_ctx_sid_to_idx.size() == _s2_last_counts[1] and _s2_sects_keys_ver == _sects_keys_ver - 1:
		var old_sig: String = "%d:%d:%d:%d" % [_s2_last_counts[0], _s2_last_counts[1], _s2_last_counts[2], _s2_gd_id]
		_s2_ctx_sid_to_idx[sid] = _s2_last_counts[1]
		_s2_last_counts[1] += 1; _s2_sects_keys_ver = _sects_keys_ver
		if _s2_geo_sig == old_sig:
			_s2_geo_sig = "%d:%d:%d:%d" % [_s2_last_counts[0], _s2_last_counts[1], _s2_last_counts[2], _s2_gd_id]
	var new_lid: String = _str_field(record, "leader_id")
	if new_lid != "":
		mark_s2_dirty(new_lid)


## Stores deferred per-person economy multiplier buffers (`prov` / `stone_boost`) for lazy flushing.
func set_econ_cache(
	recs: Array, mult: PackedFloat64Array, prov_max: float, slots: PackedInt32Array = PackedInt32Array()
) -> void:
	_econ_recs = recs
	_econ_mult = mult
	_econ_slots = slots
	_econ_prov_max = prov_max
	_econ_dirty = true


static func _write_econ_one(p: Dictionary, m: float, pmax: float, one_p_pmax: float, inv_one_p_pmax: float) -> void:
	if m < 0.0:
		return
	if m >= one_p_pmax - 1e-12:
		p["prov"] = pmax
		var sb: float = m * inv_one_p_pmax - 1.0
		p["stone_boost"] = sb if sb > 1e-12 else 0.0
	else:
		var pv: float = m - 1.0
		p["prov"] = pv if pv > 1e-12 else 0.0
		p["stone_boost"] = 0.0


## Flushes deferred `prov` and `stone_boost` onto a single person record (O(log N) via person slot).
func flush_econ_for(rid: String) -> void:
	var n: int = _econ_recs.size()
	if not _econ_dirty or rid == "" or n == 0:
		return
	var pmax: float = _econ_prov_max
	var one_p: float = 1.0 + pmax
	var inv_p: float = 1.0 / one_p if one_p > 0.0 else 1.0
	var sl_v: Variant = _person_slot.get(rid)
	if sl_v != null and _econ_slots.size() == n:
		var sl: int = int(sl_v)
		var lo: int = 0
		var hi: int = n - 1
		while lo <= hi:
			var mid: int = (lo + hi) >> 1
			var mv: int = _econ_slots[mid]
			if mv == sl:
				var p: Dictionary = _econ_recs[mid]
				if str(p.get("id", "")) == rid:
					_write_econ_one(p, _econ_mult[mid], pmax, one_p, inv_p)
					return
				break
			elif mv < sl:
				lo = mid + 1
			else:
				hi = mid - 1
	for i in n:
		var p: Dictionary = _econ_recs[i]
		if str(p.get("id", "")) == rid:
			_write_econ_one(p, _econ_mult[i], pmax, one_p, inv_p)
			return


## Flushes all deferred `prov` and `stone_boost` values onto person records and clears the dirty flag.
func flush_econ_fields() -> void:
	if not _econ_dirty: return
	var core: RefCounted = WorldSimBackend.get_core()
	if core != null and core.has_method(&"apply_econ_fields_batch"):
		core.call(&"apply_econ_fields_batch", _econ_recs, _econ_mult, _econ_prov_max)
		_econ_dirty = false
		return
	var pmax: float = _econ_prov_max
	var one_p: float = 1.0 + pmax
	var inv_p: float = 1.0 / one_p if one_p > 0.0 else 1.0
	for i in _econ_recs.size(): _write_econ_one(_econ_recs[i], _econ_mult[i], pmax, one_p, inv_p)
	_econ_dirty = false


## Flushes deferred `prov`/`stone_boost` onto person dicts and updates `_s2_prov_sb_mult` in a single C++ pass.
func flush_econ_fields_and_sync_s2(soa_slot: PackedInt32Array, soa_recs: Array) -> void:
	var n_r: int = soa_recs.size()
	var fused_ok: bool = _econ_dirty and _s2_soa_ready and _econ_recs.size() == n_r and _econ_mult.size() == n_r and soa_slot.size() == n_r and (n_r == 0 or is_same(_econ_recs, soa_recs))
	if fused_ok:
		var core: RefCounted = WorldSimBackend.get_core()
		if core != null and core.has_method(&"apply_econ_fields_batch"):
			var tmp_psb: PackedFloat64Array = _s2_prov_sb_mult
			_s2_prov_sb_mult = PackedFloat64Array()
			var out_psb: Variant = core.call(&"apply_econ_fields_batch", _econ_recs, _econ_mult, _econ_prov_max, soa_slot, tmp_psb)
			_s2_prov_sb_mult = out_psb as PackedFloat64Array if (out_psb is PackedFloat64Array and not (out_psb as PackedFloat64Array).is_empty()) else tmp_psb
			_econ_dirty = false
			return
	if _econ_dirty: flush_econ_fields()
	if _s2_soa_ready: refresh_s2_prov_sb_from_soa(soa_slot, soa_recs)


## True when deferred economy multipliers (`_econ_recs` / `_econ_mult`) have not yet been flushed.
func is_econ_dirty() -> bool:
	return _econ_dirty


## Clears the deferred economy multiplier dirty flag without flushing `_econ_mult` back to dicts.
func clear_econ_dirty() -> void:
	_econ_dirty = false


## Detaches the cached `_econ_mult` buffer (dropping refcount before reusing caller scratch buffers).
func clear_econ_mult() -> void:
	_econ_mult = PackedFloat64Array()


## Read-only reference to the deferred economy multiplier record array (zero allocation).
func econ_recs_view() -> Array:
	return _econ_recs


## Read-only view of deferred economy multipliers aligned to [method econ_recs_view].
func econ_mult_view() -> PackedFloat64Array:
	return _econ_mult


## Read-only view of person slot indices aligned to [method econ_recs_view].
func econ_slots_view() -> PackedInt32Array:
	return _econ_slots


func _init() -> void:
	for t in TABLES.keys():
		_tables[t] = {}
		_next_id[t] = 1


static var _cache_evictor_mutex: Mutex = Mutex.new()
static var _cache_evictors: Dictionary = {}
static var _flush_hook_mutex: Mutex = Mutex.new()
static var _flush_hooks: Dictionary = {}


## Registers a thread-safe pre-serialization flush callback [param fn] under [param key].
static func register_flush_hook(key: StringName, fn: Callable) -> void:
	if key == &"" or not fn.is_valid():
		return
	_flush_hook_mutex.lock()
	_flush_hooks[key] = fn
	_flush_hook_mutex.unlock()


## Unregisters a previously registered pre-serialization flush callback [param key].
static func unregister_flush_hook(key: StringName) -> void:
	if key == &"":
		return
	_flush_hook_mutex.lock()
	_flush_hooks.erase(key)
	_flush_hook_mutex.unlock()


## Registers a thread-safe per-WorldDB cache eviction callback [param fn] under [param key].
static func register_cache_evictor(key: StringName, fn: Callable) -> void:
	if key == &"" or not fn.is_valid():
		return
	_cache_evictor_mutex.lock()
	_cache_evictors[key] = fn
	_cache_evictor_mutex.unlock()


## Unregisters a previously registered cache evictor [param key].
static func unregister_cache_evictor(key: StringName) -> void:
	if key == &"":
		return
	_cache_evictor_mutex.lock()
	_cache_evictors.erase(key)
	_cache_evictor_mutex.unlock()


## Evicts all registered static per-WorldDB caches keyed by [param db_id].
static func evict_all_caches(db_id: int) -> void:
	if db_id == 0:
		return
	_cache_evictor_mutex.lock()
	var fns: Array = _cache_evictors.values()
	_cache_evictor_mutex.unlock()
	for fn_v in fns:
		if fn_v is Callable and (fn_v as Callable).is_valid():
			(fn_v as Callable).call(db_id)


## Reserves and returns the next canonical record id for [param table] without inserting a stub row.
func reserve_id(table: String) -> String:
	if not TABLES.has(table):
		push_error("WorldDB.reserve_id: unknown table %s" % table)
		return ""
	var nid: int = int(_next_id[table])
	var pref: String = str(TABLES[table])
	var rid: String = "%s%d" % [pref, nid]
	while _tables[table].has(rid):
		nid += 1
		rid = "%s%d" % [pref, nid]
	_next_id[table] = nid + 1
	return rid


func _note_write(table: String, rid: String, record: Dictionary) -> void:
	if table == "people":
		_note_person(rid, record)
	elif table == "sects":
		if not _tables.sects.has(rid): _sects_keys_ver += 1
		_note_sect_leader_dirty(rid, record)
	elif table == "items":
		if _ix_on:
			_ix_drop(rid)
			_ix_set(rid, _str_field(record, "owner_id"))
		if _lost_on:
			if bool(record.get("lost", false)):
				_lost_ix[rid] = true
			else:
				_lost_ix.erase(rid)
		if _named_on:
			_named_drop(rid)
			_named_set(rid, _str_field(record, "named"))
		if _relic_on:
			_relic_update(rid, record)
	elif table == "ties":
		_note_tie_write(rid, record)
	elif table == "places":
		_places_ver += 1
		var old_pw: Variant = _tables.places.get(rid, null)
		if record.has("local") or record.has("herb_site") or record.has("site") or (old_pw is Dictionary and ((old_pw as Dictionary).has("local") or (old_pw as Dictionary).has("herb_site") or (old_pw as Dictionary).has("site"))): _geo_places_ver += 1
	elif table == "regions":
		if not _tables.regions.has(rid): _regions_keys_ver += 1
	elif table == "quests": _quests_ver += 1


## Inserts a record, assigning an id unless the record already has one. Returns the id (or "" on invalid table).
func add(table: String, record: Dictionary) -> String:
	if not TABLES.has(table):
		push_error("WorldDB.add: unknown table %s" % table)
		return ""
	var rid: String = _str_field(record, "id")
	if rid == "":
		rid = reserve_id(table)
		record["id"] = rid
	else:
		_bump_next_id(table, rid)
	if table == "items":
		_canonicalize_item_floats(record)
	_note_write(table, rid, record)
	_tables[table][rid] = record
	record_added.emit(table, rid)
	return rid


## Canonicalizes a float to its exact Godot `JSON.stringify(..., full_precision=true)` -> `JSON.parse()`
## round-trip bit pattern so live in-memory values (notably `snappedf(x, 0.1)` 1-ULP offsets like
## `11.100000000000001`) never drift by 1 ULP across save/reload.
static func _canon_json_float(v: float) -> float:
	if not is_finite(v):
		return v
	var a: float = absf(v)
	if a < 1e12:
		var r10: float = round(v * 10.0)
		if absf(v * 10.0 - r10) < 1e-9:
			return r10 / 10.0
	return float(str(v))


static func _canonicalize_item_floats(rec: Dictionary) -> void:
	var atk_v: Variant = rec.get("attack", null)
	if typeof(atk_v) == TYPE_FLOAT:
		rec["attack"] = _canon_json_float(atk_v as float)
	var def_v: Variant = rec.get("defense", null)
	if typeof(def_v) == TYPE_FLOAT:
		rec["defense"] = _canon_json_float(def_v as float)
	for arr_k in ["affixes", "modifiers", "passives", "bonuses"]:
		var arr_v: Variant = rec.get(arr_k, null)
		if arr_v is Array and not (arr_v as Array).is_empty():
			for e_v in arr_v as Array:
				if e_v is Dictionary:
					var ed: Dictionary = e_v as Dictionary
					var vv: Variant = ed.get("value", null)
					if typeof(vv) == TYPE_FLOAT:
						ed["value"] = _canon_json_float(vv as float)


## Records the active simulation `(year, season)` for transient cast sect/office ledger sync.
func set_sim_clock(year_v: int, season_v: int) -> void:
	if year_v > 0:
		_sim_abs_season = year_v * 4 + clampi(season_v, 0, 3)


static func _is_special_cast_only(rec: Dictionary) -> bool:
	if bool(rec.get("is_special_cast", false)) or bool(rec.get("fixed", false)):
		return true
	var ck_v: Variant = rec.get("cast_key", null)
	if ck_v is String and not (ck_v as String).strip_edges().is_empty():
		return true
	return str(rec.get("created_by", "")).strip_edges() == "cast"


func _sync_cast_sect_office_on_put(rid: String, rec: Dictionary) -> void:
	var xfer_reason: String = ""
	if rec.has("_sect_transfer_reason"):
		xfer_reason = _str_field(rec, "_sect_transfer_reason").strip_edges().to_lower()
		rec.erase("_sect_transfer_reason")
	if rec.get("alive") != true or bool(rec.get("is_beast", false)):
		return
	if not _is_special_cast_only(rec):
		return
	var cur_sid: String = _str_field(rec, "sect_id").strip_edges()
	var cur_srk: String = _str_field(rec, "sect_rank").strip_edges().to_lower()
	if cur_srk in ["truong_lao", "tong_chu", "mon_chu"] and rec.has("authored_rank"):
		var ark_c: String = _str_field(rec, "authored_rank").strip_edges().to_lower()
		if ark_c in ["ngoai_mon", "noi_mon", "chap_su", "chan_truyen", "tap_dich"]:
			rec["authored_rank"] = ""
	if not rec.has("last_sect_id"):
		rec["last_sect_id"] = cur_sid
		rec["last_sect_rank"] = cur_srk
		return
	var prev_sid: String = _str_field(rec, "last_sect_id").strip_edges()
	var prev_srk: String = _str_field(rec, "last_sect_rank").strip_edges().to_lower()
	if prev_sid == cur_sid and prev_srk == cur_srk:
		return
	if _sim_abs_season >= 0:
		var ev_y: int = int(_sim_abs_season / 4)
		var ev_sn: int = _sim_abs_season % 4
		var pl_id: String = _str_field(rec, "location_id").strip_edges()
		if prev_sid != cur_sid:
			var is_peaceful_or_collapse_xfer: bool = xfer_reason in [
				"founded_vassal",
				"remnant_founded",
				"schism",
				"sect_shattered",
				"sect_fallen",
			]
			if prev_sid != "" and cur_sid != "":
				if not is_peaceful_or_collapse_xfer:
					NpcMemories.append_life_ledger_on_record(rec, {
						"y": ev_y,
						"sn": ev_sn,
						"kind": "sect_defect",
						"other_id": "",
						"other_name": "",
						"place_id": pl_id,
						"sect_id": prev_sid,
						"item_name": "",
						"detail": "transfer:%s->%s" % [prev_sid, cur_sid],
						"ev_id": "xfer_out:%s:%d:%s" % [rid, _sim_abs_season, prev_sid],
					})
				NpcMemories.append_life_ledger_on_record(rec, {
					"y": ev_y,
					"sn": ev_sn,
					"kind": "sect_join",
					"other_id": "",
					"other_name": "",
					"place_id": pl_id,
					"sect_id": cur_sid,
					"item_name": "",
					"detail": xfer_reason if is_peaceful_or_collapse_xfer else ("transfer:%s->%s" % [prev_sid, cur_sid]),
					"ev_id": "xfer:%s:%d:%s" % [rid, _sim_abs_season, cur_sid],
				})
			elif cur_sid != "":
				NpcMemories.append_life_ledger_on_record(rec, {
					"y": ev_y,
					"sn": ev_sn,
					"kind": "sect_join",
					"other_id": "",
					"other_name": "",
					"place_id": pl_id,
					"sect_id": cur_sid,
					"item_name": "",
					"detail": xfer_reason if xfer_reason != "" else "sect_joined",
					"ev_id": "xfer:%s:%d:%s" % [rid, _sim_abs_season, cur_sid],
				})
			elif not (xfer_reason in ["sect_shattered", "sect_fallen"]):
				NpcMemories.append_life_ledger_on_record(rec, {
					"y": ev_y,
					"sn": ev_sn,
					"kind": "sect_defect",
					"other_id": "",
					"other_name": "",
					"place_id": pl_id,
					"sect_id": prev_sid,
					"item_name": "",
					"detail": "sect_released",
					"ev_id": "xfer:%s:%d:%s" % [rid, _sim_abs_season, cur_sid],
				})
		elif cur_srk != prev_srk and cur_sid != "":
			var prev_tier: int = _cast_sect_rank_tier(prev_srk)
			var cur_tier: int = _cast_sect_rank_tier(cur_srk)
			if cur_srk in ["truong_lao", "tong_chu", "mon_chu"] and cur_tier >= prev_tier:
				var dup_elder: bool = false
				var ll_v: Variant = rec.get("life_ledger", null)
				if ll_v is Array:
					for raw_le in ll_v as Array:
						if raw_le is Dictionary:
							var ld: Dictionary = raw_le as Dictionary
							if str(ld.get("kind", "")) == "sect_elder" and int(ld.get("y", -1)) == ev_y and int(ld.get("sn", -1)) == ev_sn:
								dup_elder = true
								break
				if not dup_elder:
					NpcMemories.append_life_ledger_on_record(rec, {
						"y": ev_y,
						"sn": ev_sn,
						"kind": "sect_elder",
						"other_id": "",
						"other_name": "",
						"place_id": pl_id,
						"sect_id": cur_sid,
						"item_name": "",
						"detail": "promoted:" + cur_srk,
						"ev_id": "rank:%s:%d:%s" % [rid, _sim_abs_season, cur_srk],
					})
			elif prev_tier >= 2 and cur_tier < prev_tier:
				NpcMemories.append_life_ledger_on_record(rec, {
					"y": ev_y,
					"sn": ev_sn,
					"kind": "sect_elder",
					"other_id": "",
					"other_name": "",
					"place_id": pl_id,
					"sect_id": cur_sid,
					"item_name": "",
					"detail": "demoted:%s->%s" % [prev_srk, cur_srk],
					"ev_id": "demote:%s:%d:%s" % [rid, _sim_abs_season, cur_srk],
				})
	rec["last_sect_id"] = cur_sid
	rec["last_sect_rank"] = cur_srk


static func _cast_sect_rank_tier(rk: String) -> int:
	match rk:
		"mon_chu", "tong_chu":
			return 3
		"truong_lao":
			return 2
		"chan_truyen", "chap_su":
			return 1
		_:
			return 0


## Replaces a record (same id). Fails closed if the table is unknown or record lacks a non-empty id.
func put(table: String, record: Dictionary) -> void:
	if not TABLES.has(table):
		push_error("WorldDB.put: unknown table %s" % table)
		return
	var rid: String = _str_field(record, "id")
	if rid == "":
		push_error("WorldDB.put: missing or empty id for table %s" % table)
		return
	_bump_next_id(table, rid)
	if table == "people":
		_sanitize_stale_travel_on_put(rid, record)
		_sync_cast_sect_office_on_put(rid, record)
	elif table == "items":
		_canonicalize_item_floats(record)
	_note_write(table, rid, record)
	_tables[table][rid] = record


static func _is_default_idle_tier2_agent_db(agent: Dictionary) -> bool:
	if agent.is_empty():
		return true
	if agent.has("travel"):
		return false
	for k in agent:
		var ks: String = str(k)
		if ks != "state" and ks != "tier" and ks != "sticky_tier" and ks != "arc_id" and ks != "ambitions" and ks != "goal_cooldowns" and ks != "visited_cycle_ids" and ks != "promoted_season" and ks != "last_notable_season":
			return false
	var st: String = str(agent.get("state", "IDLE_CULTIVATING"))
	if st != "" and st != "IDLE_CULTIVATING":
		return false
	if int(agent.get("tier", 2)) < 2 or int(agent.get("sticky_tier", 2)) < 2:
		return false
	if str(agent.get("arc_id", "")) != "":
		return false
	var ambs_v: Variant = agent.get("ambitions", null)
	if ambs_v is Array and not (ambs_v as Array).is_empty():
		return false
	var cds_v: Variant = agent.get("goal_cooldowns", null)
	if cds_v is Dictionary and not (cds_v as Dictionary).is_empty():
		return false
	var vcyc_v: Variant = agent.get("visited_cycle_ids", null)
	if vcyc_v is Array and not (vcyc_v as Array).is_empty():
		return false
	if vcyc_v is Dictionary and not (vcyc_v as Dictionary).is_empty():
		return false
	if int(agent.get("promoted_season", -1)) >= 0:
		return false
	if int(agent.get("last_notable_season", -1)) >= 0:
		return false
	return true


func _sanitize_stale_travel_on_put(rid: String, record: Dictionary) -> void:
	var ag_v: Variant = record.get("agent", null)
	if not (ag_v is Dictionary):
		return
	var ag: Dictionary = ag_v as Dictionary
	var tr_v: Variant = ag.get("travel", null)
	if not (tr_v is Dictionary) or (tr_v as Dictionary).is_empty():
		return
	var tr: Dictionary = tr_v as Dictionary
	var new_loc: String = _str_field(record, "location_id")
	var orig_id: String = _str_field(tr, "origin_id")
	if new_loc == "" or orig_id == "" or new_loc == orig_id:
		return
	# External relocation changed location_id away from active travel.origin_id -> clear stale travel!
	ag.erase("travel")
	if str(ag.get("state", "")) == "TRAVELING":
		ag["state"] = "IN_ARC" if str(ag.get("arc_id", "")) != "" else "IDLE_CULTIVATING"
	if _is_default_idle_tier2_agent_db(ag):
		record.erase("agent")
	if _travel_clear_hook.is_valid():
		_travel_clear_hook.call(self, rid, true)
	mark_hook_dirty(rid)


func _note_person(rid: String, record: Dictionary) -> void:
	var alive: bool = bool(record.get("alive", true))
	var prev_p_v: Variant = _tables.people.get(rid); var rec_replaced: bool = prev_p_v is Dictionary and not is_same(prev_p_v, record)
	if rec_replaced and alive: _replaced_person_ids[rid] = true
	if _slots_on:
		var sl_v: Variant = _person_slot.get(rid)
		if sl_v == null:
			var nsl: int = _slot_recs.size()
			_person_slot[rid] = nsl
			_slot_recs.append(record)
			_slot_ids.append(rid)
			_purse_buf.append(0.0)
			_purse_dirty.append(0)
			if _s2_soa_ready:
				_append_s2_slot(nsl)
			if _ag_soa_ready:
				_append_ag_slot(nsl, rid)
			if _ag_slot_tie_static_on:
				_ag_slot_tie_static_mask.append(_ag_compute_slot_tie_mask_for_pid(rid))
		else:
			var sl: int = int(sl_v)
			var prev_rec: Variant = _slot_recs[sl]
			if prev_rec == null:
				_slots_in_table_order = false
			var same_rec: bool = is_same(prev_rec, record)
			var was_alive_s2: bool = _s2_soa_ready and sl < _s2_flags.size() and (_s2_flags[sl] & S2_FLAG_ALIVE) != 0
			if not same_rec and (alive or was_alive_s2 or not (prev_rec is Dictionary) or bool((prev_rec as Dictionary).get("alive", true))):
				_slot_rec_ver += 1
			if _s2_soa_ready and sl < _s2_age_dirty.size() and _s2_age_dirty[sl] == 1:
				if same_rec and (alive or was_alive_s2):
					record["age"] = _s2_age[sl]
				_s2_age_dirty[sl] = 0
			_slot_recs[sl] = record
			_slot_ids[sl] = rid
			_purse_dirty[sl] = 0
			if (alive or was_alive_s2 or not _s2_soa_ready) and (_s2_soa_ready or _ag_soa_ready or _ag_native_synced):
				mark_s2_dirty_slot(sl)
	if _kids_on:
		_kids_set(rid, _str_field(record, "parent_id"))
		_co_kids_set(rid, _str_field(record, "co_parent_id"))
	var is_pl: bool = bool(record.get("is_player", false))
	if _clan_on:
		_clan_update_person(rid, record, alive, is_pl)
	if _inh_on:
		if alive:
			_inh_update_person(rid, record, is_pl)
		else:
			_inh_drop_person(rid)
	if not alive:
		_preserve_dead_cast_sect_fields(record)
	if _dead_ix_on:
		if is_pl or bool(record.get("prior_player", false)) or bool(record.get("prior_life", false)) or bool(record.get("was_player", false)):
			_dead_players[rid] = true
			_dead_uncompacted.erase(rid)
			_dead_legend_meta.erase(rid)
		elif not alive and not bool(record.get("compacted", false)) and not bool(record.get("cast_compacted", false)):
			_dead_uncompacted[rid] = true
			_capture_dead_legend_meta(rid, record)
		else:
			_dead_uncompacted.erase(rid)
			_dead_legend_meta.erase(rid)
	if _colony_ix_on:
		_colony_dirty_ids.erase(rid)
		if alive and _has_colonies(record):
			_colony_holder_ids[rid] = true
		else:
			_colony_holder_ids.erase(rid)
	if is_pl and alive:
		_player_id = rid
		_player_id_ok = true
	elif _player_id == rid:
		_player_id = ""
	if not _living_ok:
		_living_slots_ok = false; _living_slots_missing_adds = true; return
	if _living.has(rid):
		if alive:
			_living[rid] = record
		else:
			_living.erase(rid); _living_slots_ok = false
			if rec_replaced or _replaced_person_ids.erase(rid): _living = _living.duplicate(false)
	elif _tables.people.has(rid):
		if alive:
			_living_ok = false; _living_slots_ok = false; _living_slots_missing_adds = true
		elif rec_replaced or _replaced_person_ids.erase(rid):
			_living = _living.duplicate(false)
	elif alive:
		_living[rid] = record
		if _slots_on and _person_slot.has(rid):
			if _living_slots_ok or not _living_slots_missing_adds:
				_living_slots.append(int(_person_slot[rid]))
		else:
			_living_slots_ok = false
			_living_slots_missing_adds = true


## Removes [param rid] from the live-people index immediately when a record is marked dead in place.
func mark_dead(rid: String) -> void:
	sync_age(rid)
	flush_econ_for(rid)
	_living.erase(rid); _living_slots_ok = false
	if _replaced_person_ids.erase(rid) and _living_ok: _living = _living.duplicate(false)
	if _s2_soa_ready or _ag_native_synced:
		var sl_v: Variant = _person_slot.get(rid)
		if sl_v != null:
			var sl: int = int(sl_v)
			if _s2_soa_ready and sl >= 0 and sl < _s2_flags.size():
				_s2_flags[sl] &= ~S2_FLAG_ALIVE
			mark_s2_dirty_slot(sl)
	if _inh_on:
		_inh_drop_person(rid)
	if _clan_on:
		_clan_drop(rid)
	if _player_id == rid:
		_player_id = ""
	var r_dead: Variant = _tables.people.get(rid, null)
	if r_dead is Dictionary:
		var rd_dead: Dictionary = r_dead as Dictionary
		_preserve_dead_cast_sect_fields(rd_dead)
	if _dead_ix_on:
		if r_dead is Dictionary:
			var rd: Dictionary = r_dead as Dictionary
			if bool(rd.get("is_player", false)) or bool(rd.get("prior_player", false)) or bool(rd.get("prior_life", false)) or bool(rd.get("was_player", false)):
				_dead_players[rid] = true
			elif not bool(rd.get("compacted", false)) and not bool(rd.get("cast_compacted", false)):
				_dead_uncompacted[rid] = true
				_capture_dead_legend_meta(rid, rd)
	if _colony_ix_on:
		_colony_holder_ids.erase(rid)
		_colony_dirty_ids.erase(rid)


static func _has_colonies(rec: Dictionary) -> bool:
	var cols_v: Variant = rec.get("insect_colonies", null)
	return cols_v is Array and not (cols_v as Array).is_empty()


## Updates the lazy living colony-holder index for person [param pid].
func note_colony_holder(pid: String, has_colonies: bool) -> void:
	if not _colony_ix_on or pid == "":
		return
	_colony_dirty_ids.erase(pid)
	var rec: Variant = _tables.people.get(pid) if has_colonies else null
	if rec is Dictionary and bool((rec as Dictionary).get("alive", true)):
		_colony_holder_ids[pid] = true
	else:
		_colony_holder_ids.erase(pid)


## Returns living person records with non-empty `insect_colonies` in O(k + dirty).
func living_colony_holders() -> Array:
	var people_tbl: Dictionary = _tables.people
	if not _colony_ix_on:
		_colony_holder_ids = {}
		_colony_dirty_ids = {}
		for raw_p in living_raw():
			var p: Dictionary = raw_p as Dictionary
			if "insect_colonies" in p and _has_colonies(p) and (p.get("alive") == null or bool(p["alive"])):
				var pid: String = _str_field(p, "id")
				if pid != "":
					_colony_holder_ids[pid] = true
		_colony_ix_on = true
	elif not _colony_dirty_ids.is_empty():
		for raw_pid in _colony_dirty_ids:
			var pid: String = raw_pid if raw_pid is String else str(raw_pid)
			var rec: Variant = people_tbl.get(pid)
			if rec is Dictionary and bool((rec as Dictionary).get("alive", true)) and _has_colonies(rec as Dictionary):
				_colony_holder_ids[pid] = true
			else:
				_colony_holder_ids.erase(pid)
		_colony_dirty_ids.clear()
	var out: Array = []
	if _colony_holder_ids.is_empty():
		return out
	var stale: Array = []
	for raw_pid in _colony_holder_ids:
		var pid: String = raw_pid if raw_pid is String else str(raw_pid)
		var rec: Variant = people_tbl.get(pid)
		if rec is Dictionary and bool((rec as Dictionary).get("alive", true)) and _has_colonies(rec as Dictionary):
			out.append(rec)
		else:
			stale.append(pid)
	for pid in stale:
		_colony_holder_ids.erase(pid)
	return out


## Ensures the lazy dead-uncompacted and player-life indexes are built.
func ensure_dead_index() -> void:
	if _dead_ix_on:
		return
	_dead_uncompacted = {}
	_dead_legend_meta = {}
	_dead_players = {}
	var people_tbl: Dictionary = _tables.people
	for key in people_tbl:
		var r: Variant = people_tbl[key]
		if not (r is Dictionary):
			continue
		var rd: Dictionary = r as Dictionary
		var ks: String = str(key)
		if bool(rd.get("is_player", false)) or bool(rd.get("prior_player", false)) or bool(rd.get("prior_life", false)) or bool(rd.get("was_player", false)):
			_dead_players[ks] = true
		elif (
			not bool(rd.get("alive", true))
			and not bool(rd.get("compacted", false))
			and not bool(rd.get("cast_compacted", false))
		):
			_dead_uncompacted[ks] = true
			_capture_dead_legend_meta(ks, rd)
	_dead_ix_on = true


## True when the lazy dead-uncompacted and dead-player index has been built.
func is_dead_index_ready() -> bool:
	return _dead_ix_on


## Read-only reference to the uncompacted dead NPC id set `{pid: true}` (zero allocation).
func dead_uncompacted_view() -> Dictionary:
	return _dead_uncompacted


## Removes stale/non-compactable entry [param pid] from `_dead_uncompacted`.
## When [param pid] was just cast-compacted and carries a `life_ledger` (or was `tier <= 1` /
## a lineage founder / signature forger), restores compact header fields (`npc_traits.personality`,
## `milestone_founded_clan`, `signature_forged_item_name`) so dead legend headers never contradict
## their own `life_ledger`.
func erase_dead_uncompacted(pid: String) -> void:
	_dead_uncompacted.erase(pid)
	var meta_v: Variant = _dead_legend_meta.get(pid, null)
	_dead_legend_meta.erase(pid)
	var rec_v: Variant = (_tables["people"] as Dictionary).get(pid, null)
	if rec_v is Dictionary:
		var p: Dictionary = rec_v as Dictionary
		if bool(p.get("cast_compacted", false)) and not bool(p.get("alive", true)):
			_restore_dead_legend_header(p, meta_v as Dictionary if meta_v is Dictionary else {})


static func _is_cast_or_legend_record(rec: Dictionary) -> bool:
	if bool(rec.get("is_special_cast", false)) or bool(rec.get("fixed", false)):
		return true
	if str(rec.get("cast_key", "")).strip_edges() != "":
		return true
	if str(rec.get("created_by", "")).strip_edges() == "cast":
		return true
	if bool(rec.get("milestone_founded_clan", false)):
		return true
	if str(rec.get("signature_forged_item_name", "")).strip_edges() != "":
		return true
	var ll_v: Variant = rec.get("life_ledger", null)
	if ll_v is Array and not (ll_v as Array).is_empty():
		return true
	var ag_v: Variant = rec.get("agent", null)
	if ag_v is Dictionary and int((ag_v as Dictionary).get("tier", 2)) <= 1:
		return true
	return false


static func _preserve_dead_cast_sect_fields(rec: Dictionary) -> void:
	if bool(rec.get("is_beast", false)):
		return
	if not _is_cast_or_legend_record(rec) and int(rec.get("realm_index", 0)) < 2:
		return
	var sid: String = str(rec.get("sect_id", "")).strip_edges()
	if sid == "":
		sid = str(rec.get("last_sect_id", "")).strip_edges()
	if sid != "":
		rec["last_sect_id"] = sid
		if str(rec.get("sect_id", "")).strip_edges() == "":
			rec["sect_id"] = sid
	var srk: String = str(rec.get("sect_rank", "")).strip_edges()
	if srk == "":
		srk = str(rec.get("last_sect_rank", "")).strip_edges()
	if srk != "":
		rec["last_sect_rank"] = srk
		if str(rec.get("sect_rank", "")).strip_edges() == "":
			rec["sect_rank"] = srk
		if srk in ["truong_lao", "tong_chu", "mon_chu"] and rec.has("authored_rank"):
			var ark: String = str(rec.get("authored_rank", "")).strip_edges().to_lower()
			if ark in ["ngoai_mon", "noi_mon", "chap_su", "chan_truyen", "tap_dich"]:
				rec["authored_rank"] = ""


func _capture_dead_legend_meta(pid: String, rec: Dictionary) -> void:
	var pers: Array = []
	var nt_v: Variant = rec.get("npc_traits", null)
	if nt_v is Dictionary:
		var pv: Variant = (nt_v as Dictionary).get("personality", null)
		if pv is Array:
			for raw_t in pv as Array:
				var ts: String = (
					str((raw_t as Dictionary).get("id", ""))
					if raw_t is Dictionary
					else str(raw_t)
				).strip_edges()
				if ts != "":
					pers.append(ts)
	var founded: bool = bool(rec.get("milestone_founded_clan", false))
	var sig: String = str(rec.get("signature_forged_item_name", "")).strip_edges()
	var ag_v: Variant = rec.get("agent", null)
	var tier01: bool = ag_v is Dictionary and int((ag_v as Dictionary).get("tier", 2)) <= 1
	var is_cast: bool = _is_cast_or_legend_record(rec)
	var sid: String = str(rec.get("sect_id", "")).strip_edges()
	if sid == "":
		sid = str(rec.get("last_sect_id", "")).strip_edges()
	var srk: String = str(rec.get("sect_rank", "")).strip_edges()
	if srk == "":
		srk = str(rec.get("last_sect_rank", "")).strip_edges()
	if not pers.is_empty() or founded or sig != "" or tier01 or is_cast or sid != "":
		_dead_legend_meta[pid] = {
			"pers": pers,
			"founded": founded,
			"sig": sig,
			"tier01": tier01,
			"is_cast": is_cast,
			"sect_id": sid,
			"sect_rank": srk,
		}


static func _ledger_header_hints(p: Dictionary) -> Dictionary:
	var has_ll: bool = false
	var founded_from_ll: bool = false
	var sig_from_ll: String = ""
	var sect_from_ll: String = ""
	var rank_from_ll: String = ""
	var ll_v: Variant = p.get("life_ledger", null)
	if ll_v is Array:
		var ll_arr: Array = ll_v as Array
		if ll_arr.size() >= 2:
			has_ll = true
		for raw_e in ll_arr:
			if not (raw_e is Dictionary):
				continue
			var ed: Dictionary = raw_e as Dictionary
			var ek: String = str(ed.get("kind", ""))
			if ek != "" and ek != "death":
				has_ll = true
			var esid: String = str(ed.get("sect_id", "")).strip_edges()
			if esid != "" and ek != "sect_defect":
				sect_from_ll = esid
			if ek == "sect_elder" and esid != "":
				rank_from_ll = "truong_lao"
			if ek == "lineage_founded":
				var det_l: String = str(ed.get("detail", "")).strip_edges().to_lower()
				if not det_l.begins_with("su_mon:") and det_l != "su_mon":
					founded_from_ll = true
			elif ek == "relic_forged" and sig_from_ll == "":
				var iname: String = str(ed.get("item_name", "")).strip_edges()
				if iname != "":
					sig_from_ll = iname
	return {
		"has_ll": has_ll,
		"founded": founded_from_ll,
		"sig": sig_from_ll,
		"sect_id": sect_from_ll,
		"sect_rank": rank_from_ll,
	}


static func _restore_dead_legend_header(p: Dictionary, meta: Dictionary) -> void:
	var hints: Dictionary = _ledger_header_hints(p)
	var has_ll: bool = bool(hints["has_ll"])
	var was_tier01: bool = bool(meta.get("tier01", false))
	var is_cast: bool = bool(meta.get("is_cast", false)) or _is_cast_or_legend_record(p)
	var was_founded: bool = bool(p.get("milestone_founded_clan", false)) or bool(meta.get("founded", false)) or bool(hints["founded"])
	var sig_name: String = str(p.get("signature_forged_item_name", "")).strip_edges()
	if sig_name == "":
		sig_name = str(meta.get("sig", "")).strip_edges()
	if sig_name == "":
		sig_name = str(hints["sig"])
	var has_legend_header: bool = has_ll or was_tier01 or was_founded or sig_name != ""
	if not (has_legend_header or is_cast):
		return
	if has_legend_header:
		var pers_v: Variant = meta.get("pers", null)
		if pers_v is Array and not (pers_v as Array).is_empty() and not p.has("npc_traits"):
			p["npc_traits"] = {"personality": (pers_v as Array).duplicate(false)}
		if was_founded:
			p["milestone_founded_clan"] = true
		if sig_name != "":
			p["signature_forged_item_name"] = sig_name
	var sid: String = str(p.get("sect_id", "")).strip_edges()
	if sid == "":
		sid = str(p.get("last_sect_id", "")).strip_edges()
	if sid == "":
		sid = str(meta.get("sect_id", "")).strip_edges()
	if sid == "":
		sid = str(hints.get("sect_id", "")).strip_edges()
	if sid != "":
		p["sect_id"] = sid
		p["last_sect_id"] = sid
	var srk: String = str(p.get("sect_rank", "")).strip_edges()
	if srk == "":
		srk = str(p.get("last_sect_rank", "")).strip_edges()
	if srk == "":
		srk = str(meta.get("sect_rank", "")).strip_edges()
	var hint_rk: String = str(hints.get("sect_rank", "")).strip_edges()
	if srk == "":
		srk = hint_rk
	if srk != "":
		p["sect_rank"] = srk
		p["last_sect_rank"] = srk
		if srk in ["truong_lao", "tong_chu", "mon_chu"] and p.has("authored_rank"):
			var ark_r: String = str(p.get("authored_rank", "")).strip_edges().to_lower()
			if ark_r in ["ngoai_mon", "noi_mon", "chap_su", "chan_truyen", "tap_dich"]:
				p["authored_rank"] = ""


## Read-only reference to the recorded player-life id set `{pid: true}` (zero allocation).
func dead_players_view() -> Dictionary:
	return _dead_players


## Returns the id of the living player record in O(1), or "".
func player_id() -> String:
	if not _player_id_ok:
		_player_id = ""
		for key in _tables.people:
			var r: Variant = _tables.people[key]
			if (
				r is Dictionary
				and bool((r as Dictionary).get("is_player", false))
				and bool((r as Dictionary).get("alive", true))
			):
				_player_id = str(key)
				break
		_player_id_ok = true
	elif _player_id != "":
		var pr: Variant = _tables.people.get(_player_id, null)
		if (
			not (pr is Dictionary)
			or not bool((pr as Dictionary).get("is_player", false))
			or not bool((pr as Dictionary).get("alive", true))
		):
			_player_id = ""
	return _player_id


## Fast C++ snapshot of the living index values without per-entry GDScript overhead.
func living_raw() -> Array:
	if not _living_ok:
		_living = {}
		_player_id = ""
		for key in _tables.people:
			var r: Variant = _tables.people[key]
			if r is Dictionary and bool((r as Dictionary).get("alive", true)):
				var skey: String = str(key)
				_living[skey] = r
				if _player_id == "" and bool((r as Dictionary).get("is_player", false)):
					_player_id = skey
		_living_ok = true
		_player_id_ok = true
		_living_slots_ok = false
	return _living.values()


## The living people in the people table's insertion order (fresh Array each call).
func living() -> Array:
	flush_all_ages()
	var vals: Array = living_raw()
	var dead: Array = []
	for r in vals:
		if not bool((r as Dictionary).get("alive", true)):
			dead.append(str((r as Dictionary).id))
	if dead.is_empty():
		return vals
	for rid in dead:
		_living.erase(rid)
		if _s2_soa_ready:
			mark_s2_dirty(str(rid))
	_living_slots_ok = false
	return _living.values()


## True when the `_living` index (`{pid: rec}`) is currently valid without requiring a rebuild.
func is_living_index_ready() -> bool:
	return _living_ok


## Read-only reference to the `{id: rec}` living people map (zero allocation).
func living_table_view() -> Dictionary:
	return _living


## Number of entries currently tracked in `_living` (zero allocation).
func living_count() -> int:
	return _living.size()


## Read-only reference to the raw backing Dictionary for [param table], or `{}` if unknown.
func table_view(table: String) -> Dictionary:
	var tbl: Variant = _tables.get(table)
	return tbl as Dictionary if tbl is Dictionary else {}


## Returns the next sequential id counter currently stored for [param table] without incrementing it.
func next_id_of(table: String) -> int:
	return int(_next_id.get(table, 0))


func _fetch_record(table: String, record_id: String, mark_dirty: bool) -> Dictionary:
	var tbl: Variant = _tables.get(table)
	if tbl is Dictionary:
		var rec: Variant = (tbl as Dictionary).get(record_id)
		if rec is Dictionary:
			if table == "people":
				if mark_dirty and _colony_ix_on:
					_colony_dirty_ids[record_id] = true
				if _slots_on and (mark_dirty or _any_age_dirty):
					var sl_v: Variant = _person_slot.get(record_id)
					if sl_v != null:
						var sl: int = int(sl_v)
						if _any_age_dirty:
							sync_age_slot(sl)
						if mark_dirty and (_s2_soa_ready or _ag_soa_ready or _ag_native_synced):
							mark_s2_dirty_slot(sl)
			return rec as Dictionary
	return {}


## Record by id, or an empty Dictionary.
func get_record(table: String, record_id: String) -> Dictionary:
	return _fetch_record(table, record_id, true)


## Read-only record lookup by id, or an empty Dictionary (flushes deferred age without dirtying SoA/colony).
func peek_record(table: String, record_id: String) -> Dictionary:
	return _fetch_record(table, record_id, false)


## Allowlisted non-simulation top-level metadata flags safe for in-place mutation via
## [method set_person_flag_raw] without flushing `_s2_age` or dirtying People Sim SoA / indexes (`ADR-0017`).
const RAW_PERSON_META_FLAGS: Dictionary = {
	"observer_watched": true,
	"divine_touched": true,
	"has_ledger_or_biography_milestone": true,
}


## Mutates an allowlisted non-simulation metadata flag directly on `_tables["people"][pid]` in place
## without calling [method get_record], [method peek_record], [method sync_age_slot],
## [method mark_s2_dirty_slot], colony dirtying, [method mark_hook_dirty], or [method put] (`ADR-0017`).
## Erases [param key] when [param val] is `null` or `false` (omitted when false). Returns `false` if
## [param key] is not in [constant RAW_PERSON_META_FLAGS] or [param pid] is absent.
func set_person_flag_raw(pid: String, key: String, val: Variant) -> bool:
	if pid == "" or not RAW_PERSON_META_FLAGS.has(key):
		return false
	var tbl_v: Variant = _tables.get("people")
	if not (tbl_v is Dictionary):
		return false
	var tbl: Dictionary = tbl_v as Dictionary
	if not tbl.has(pid):
		return false
	var rec_v: Variant = tbl[pid]
	if not (rec_v is Dictionary):
		return false
	var rec: Dictionary = rec_v as Dictionary
	if val == null or (val is bool and not (val as bool)):
		rec.erase(key)
	else:
		rec[key] = val
	return true


## Mutates `agent` (and optionally `has_ledger_or_biography_milestone`) directly on
## `_tables["people"][pid]` in O(1) without flushing `_s2_age`, dirtying People Sim SoA, or
## updating unrelated secondary indices (`ADR-0017`). Erases `"agent"` when [param agent] is `null`.
## Returns `false` if [param pid] is absent.
func set_person_agent_raw(pid: String, agent: Variant, mark_milestone: bool = false, sync_native: bool = true) -> bool:
	if pid == "":
		return false
	var tbl_v: Variant = _tables.get("people")
	if not (tbl_v is Dictionary):
		return false
	var rec_v: Variant = (tbl_v as Dictionary).get(pid, null)
	if not (rec_v is Dictionary):
		return false
	var rec: Dictionary = rec_v as Dictionary
	if agent == null:
		rec.erase("agent")
	else:
		rec["agent"] = agent
	if mark_milestone:
		rec["has_ledger_or_biography_milestone"] = true
	if sync_native and (_ag_soa_ready or _ag_native_synced) and _slots_on:
		var sl_v: Variant = _person_slot.get(pid)
		if sl_v != null:
			var sl_i: int = int(sl_v)
			if _ag_soa_ready:
				_sync_ag_agent_slot(sl_i, agent)
			if _ag_native_synced:
				_mark_ag_nat_agent_dirty_slot(sl_i)
	return true


## Updates `location_id` and `agent` directly on `_tables["people"][pid]` in O(1), keeping
## People Sim SoA (`_s2_place_idx`, `_s2_reg_idx`) and hook dirty tracking in sync without
## flushing `_s2_age` or running `put()`'s unrelated secondary index updates (`ADR-0017`).
## Erases `"agent"` when [param agent] is `null`. Returns `false` if [param pid] is absent.
func move_person_location_and_agent_fast(pid: String, dest_id: String, agent: Variant) -> bool:
	if pid == "":
		return false
	var tbl_v: Variant = _tables.get("people")
	if not (tbl_v is Dictionary):
		return false
	var rec_v: Variant = (tbl_v as Dictionary).get(pid, null)
	if not (rec_v is Dictionary):
		return false
	var rec: Dictionary = rec_v as Dictionary
	var prev_loc_v: Variant = rec.get("location_id", "")
	rec["location_id"] = dest_id
	if agent == null:
		rec.erase("agent")
	else:
		rec["agent"] = agent
	if _slots_on and (_s2_soa_ready or _ag_soa_ready or _ag_native_synced):
		var sl_v: Variant = _person_slot.get(pid)
		if sl_v != null:
			var sl: int = int(sl_v)
			if _s2_soa_ready and sl >= 0 and sl < _s2_place_idx.size():
				if dest_id != "":
					var pidx: int = int(_s2_ctx_place_to_idx.get(dest_id, -1))
					_s2_place_idx[sl] = pidx
					_s2_reg_idx[sl] = _s2_ctx_place_idx_to_ridx[pidx] if (pidx >= 0 and pidx < _s2_ctx_place_idx_to_ridx.size()) else int(_s2_ctx_place_ridx.get(dest_id, -1))
				else:
					_s2_place_idx[sl] = -1
					_s2_reg_idx[sl] = -1
			if _ag_soa_ready:
				_sync_ag_agent_slot(sl, agent)
			if _ag_native_synced:
				_mark_ag_nat_agent_dirty_slot(sl)
	if (prev_loc_v if prev_loc_v is String else str(prev_loc_v)) != dest_id:
		mark_hook_dirty(pid)
	return true


## Cleanly moves person [param pid] to [param dest_id], clearing any active `agent.travel`
## (preventing stale-trip snapbacks), syncing SoA/indices, and marking hook dirty (`CL-P0-1`).
func move_person(pid: String, dest_id: String) -> bool:
	if pid == "" or dest_id == "":
		return false
	var tbl_v: Variant = _tables.get("people")
	if not (tbl_v is Dictionary):
		return false
	var rec_v: Variant = (tbl_v as Dictionary).get(pid, null)
	if not (rec_v is Dictionary):
		return false
	var rec: Dictionary = rec_v as Dictionary
	var had_travel: bool = false
	var next_agent: Variant = rec.get("agent", null)
	if next_agent is Dictionary:
		var ag: Dictionary = (next_agent as Dictionary).duplicate(false)
		if ag.has("travel"):
			had_travel = true
			ag.erase("travel")
			if str(ag.get("state", "")) == "TRAVELING":
				ag["state"] = "IN_ARC" if str(ag.get("arc_id", "")) != "" else "IDLE_CULTIVATING"
			next_agent = null if _is_default_idle_tier2_agent_db(ag) else ag
	var ok: bool = move_person_location_and_agent_fast(pid, dest_id, next_agent)
	if ok and had_travel and _travel_clear_hook.is_valid():
		_travel_clear_hook.call(self, pid, false)
	return ok


## Returns the `world:w_observer_state` singleton record if present, or `{}` safely without dirtying.
func observer_state() -> Dictionary:
	return peek_record("world", "w_observer_state")


## Canonical `world` table record ID for emergent NPC arcs and `actor_claims` (`ADR-0017`).
const NPC_ARCS_RECORD_ID := "w_npc_arcs"


## Returns a fresh canonical `world:w_npc_arcs` record (`ADR-0017` Decision 6.1).
static func default_npc_arcs_record() -> Dictionary:
	return {
		"id": NPC_ARCS_RECORD_ID,
		"next_arc_seq": 1,
		"season_admitted": 0,
		"season_admitted_season": -1,
		"active": [],
		"recent_closed_ids": [],
		"actor_claims": {},
	}


## Returns the `world:w_world_ledgers` singleton record if present, or `{}` safely without dirtying.
func world_ledgers() -> Dictionary:
	return peek_record("world", "w_world_ledgers")


## Returns the `world:w_npc_arcs` singleton record if present, or `{}` safely without dirtying.
func npc_arcs() -> Dictionary:
	return peek_record("world", NPC_ARCS_RECORD_ID)


## Ensures `world:w_npc_arcs` exists with the canonical ADR-0017 schema, preserving any existing
## valid fields on legacy or loaded saves, and returns the live record Dictionary.
func ensure_npc_arcs() -> Dictionary:
	var world_tbl: Dictionary = _tables.world
	var existing_v: Variant = world_tbl.get(NPC_ARCS_RECORD_ID, null)
	if existing_v is Dictionary:
		var rec: Dictionary = existing_v as Dictionary
		_normalize_npc_arcs_record(rec)
		return rec
	var fresh: Dictionary = default_npc_arcs_record()
	put("world", fresh)
	return fresh


## Alias for [method ensure_npc_arcs] ensuring `world:w_npc_arcs` is initialized with canonical schema.
func ensure_npc_arcs_record() -> Dictionary:
	return ensure_npc_arcs()


## True if the table has this id.
func has_record(table: String, record_id: String) -> bool:
	var tbl: Variant = _tables.get(table)
	return tbl is Dictionary and (tbl as Dictionary).has(record_id)


## Finds the table an id belongs to by its prefix ("" if unknown).
func table_of(record_id: String) -> String:
	for t in TABLES.keys():
		var pref: String = str(TABLES[t])
		if record_id.begins_with(pref) and _is_canonical_id_num(record_id.substr(pref.length())):
			return t
	return ""


## Any record by id regardless of table.
func lookup(record_id: String) -> Dictionary:
	var t: String = table_of(record_id)
	return {} if t == "" else get_record(t, record_id)


## All records of a table, in insertion order.
func all(table: String) -> Array:
	if table == "people":
		flush_all_ages()
	var tbl: Variant = _tables.get(table)
	return (tbl as Dictionary).values() if tbl is Dictionary else []


## Number of records in a table.
func count(table: String) -> int:
	var tbl: Variant = _tables.get(table)
	return (tbl as Dictionary).size() if tbl is Dictionary else 0


## Records for which [param predicate] returns true.
func find(table: String, predicate: Callable) -> Array:
	if table == "people":
		flush_all_ages()
	var out: Array = []
	for r in _tables.get(table, {}).values():
		if predicate.call(r):
			out.append(r)
	return out


## Case-insensitive name search across a table (matches with or without diacritics stripped).
func search(table: String, text: String) -> Array:
	var needle: String = fold(text)
	return find(table, func(r): return fold(_str_field(r, "name")).contains(needle) or _str_field(r, "id") == text)


## Removes a record (items consumed, etc.). Fails closed on unknown tables.
func remove(table: String, record_id: String) -> void:
	if not TABLES.has(table):
		push_error("WorldDB.remove: unknown table %s" % table)
		return
	if table == "items":
		if _ix_on:
			_ix_drop(record_id)
			_ord.erase(record_id)
		if _lost_on:
			_lost_ix.erase(record_id)
		if _named_on:
			_named_drop(record_id)
		if _relic_on:
			_relic_drop(record_id)
	elif table == "sects":
		if _tables.sects.has(record_id): _sects_keys_ver += 1
		if _s2_soa_ready:
			var old_s: Variant = _tables.sects.get(record_id)
			if old_s is Dictionary:
				var old_lid: String = _str_field(old_s as Dictionary, "leader_id")
				if old_lid != "":
					mark_s2_dirty(old_lid)
	elif table == "ties":
		_note_tie_remove(record_id)
	elif table == "places":
		_places_ver += 1
		var old_pr: Variant = _tables.places.get(record_id, null)
		if old_pr is Dictionary and ((old_pr as Dictionary).has("local") or (old_pr as Dictionary).has("herb_site") or (old_pr as Dictionary).has("site")): _geo_places_ver += 1
	elif table == "regions":
		if _tables.regions.has(record_id): _regions_keys_ver += 1
	elif table == "quests": _quests_ver += 1
	elif table == "events":
		if _event_index_on:
			_unindex_event(record_id)
	if table == "places" or table == "sects" or table == "regions":
		var g_ix: int = 0 if table == "places" else (1 if table == "sects" else 2)
		_ag_epoch += 1
		if g_ix < 2:
			_ag_geo_lex_counts[g_ix] = -1
		if _s2_soa_ready:
			_s2_last_counts[g_ix] = -1
			_s2_geo_sig = ""
	_tables[table].erase(record_id)
	if table == "people":
		_living.erase(record_id); _living_slots_ok = false
		if _replaced_person_ids.erase(record_id) and _living_ok: _living = _living.duplicate(false)
		if _slots_on:
			var sl_v: Variant = _person_slot.get(record_id)
			if sl_v != null:
				var sl: int = int(sl_v)
				var prev_rm: Variant = _slot_recs[sl]
				_slot_recs[sl] = null
				if not (prev_rm is Dictionary) or bool((prev_rm as Dictionary).get("alive", true)) or (_s2_soa_ready and sl < _s2_flags.size() and (_s2_flags[sl] & S2_FLAG_ALIVE) != 0): _slot_rec_ver += 1
				if sl < _slot_ids.size():
					_slot_ids[sl] = ""
				if sl < _purse_dirty.size():
					_purse_dirty[sl] = 0
				if _s2_soa_ready and sl < _s2_flags.size():
					_s2_age_dirty[sl] = 0
					_s2_flags[sl] = 0
					mark_s2_dirty_slot(sl)
				elif _ag_native_synced:
					_mark_ag_nat_dirty_slot(sl)
		if _inh_on:
			_inh_drop_person(record_id)
		if _player_id == record_id:
			_player_id = ""
		if _dead_ix_on:
			_dead_uncompacted.erase(record_id)
			_dead_legend_meta.erase(record_id)
			_dead_players.erase(record_id)
		if _colony_ix_on:
			_colony_holder_ids.erase(record_id)
			_colony_dirty_ids.erase(record_id)
		if _kids_on:
			_kids_drop(record_id)
			_co_kids_drop(record_id)
		if _clan_on:
			_clan_drop(record_id)


# --- Items ------------------------------------------------------------------------


## Items owned by an entity id, in table order (bounded to at most one rebuild retry).
func items_of(owner_id: String) -> Array:
	if not _ix_on:
		_build_owner_index()
	for _attempt in 2:
		var ids: Array = Dictionary(_owner_ix.get(owner_id, {})).keys()
		if ids.size() > 1:
			ids.sort_custom(func(a, b): return int(_ord.get(a, 0)) < int(_ord.get(b, 0)))
		var out: Array = []
		var stale: bool = false
		var seen: Dictionary = {}
		for iid in ids:
			var sid: String = str(iid)
			if seen.has(sid):
				continue
			seen[sid] = true
			var r: Dictionary = get_record("items", sid)
			if r.is_empty() or _str_field(r, "owner_id") != owner_id:
				stale = true
				break
			out.append(r)
		if not stale:
			return out
		if _attempt == 0:
			_build_owner_index()
	return []


func _build_owner_index() -> void:
	_owner_ix = {}
	_item_owner_of = {}
	_claim_by_person = {}
	_ord = {}
	_ord_next = 0
	for key in _tables.items:
		var r: Variant = _tables.items[key]
		if not (r is Dictionary):
			continue
		var rid: String = str(key)
		_ord[rid] = _ord_next
		_ord_next += 1
		_ix_set(rid, _str_field(r as Dictionary, "owner_id"))
	_ix_on = true


## True when [param person_id] owns at least one item in any Claim Box bucket (O(1)).
func has_claim_items(person_id: String) -> bool:
	if person_id == "":
		return false
	if not _ix_on:
		_build_owner_index()
	return _claim_by_person.has(person_id)


## True when the lazy item owner/order/claim secondary index is built.
func is_owner_index_ready() -> bool:
	return _ix_on


## Read-only reference to `_owner_ix` (`{owner_id: {item_id: true}}`, zero allocation).
func owner_index_view() -> Dictionary:
	return _owner_ix


## Read-only reference to `_ord` (`{item_id: insertion_order}`, zero allocation).
func item_order_view() -> Dictionary:
	return _ord


## Read-only reference to `_claim_by_person` (`{person_id: {claim_owner_key: true}}`).
func claim_by_person_view() -> Dictionary:
	return _claim_by_person


## Read-only reference to the `{claim_owner_key: true}` bucket map for [param person_id], or `{}`.
func claim_buckets_of(person_id: String) -> Dictionary:
	var buckets: Variant = _claim_by_person.get(person_id)
	return buckets as Dictionary if buckets is Dictionary else {}


## Sets stored item [param item]'s owner to [param owner_id] and keeps the owner index in step.
func set_owner(item: Dictionary, owner_id: String) -> void:
	var iid: String = _str_field(item, "id")
	if _ix_on and iid != "":
		_ix_drop(iid)
		if _tables.items.has(iid):
			_ix_set(iid, owner_id)
	item["owner_id"] = owner_id
	if _relic_on and iid != "" and _tables.items.has(iid):
		if _relic_ix.has(iid) or _is_relic_record(item):
			_relic_update(iid, item)


func _ix_set(item_id: String, owner: String) -> void:
	if not _ord.has(item_id):
		_ord[item_id] = _ord_next
		_ord_next += 1
	if not _owner_ix.has(owner):
		_owner_ix[owner] = {}
		if owner.begins_with("claim:"):
			var lc: int = owner.rfind(":")
			if lc > 5:
				var cpid: String = owner.substr(lc + 1)
				if cpid != "":
					var cb: Variant = _claim_by_person.get(cpid)
					if cb == null:
						_claim_by_person[cpid] = {owner: true}
					else:
						(cb as Dictionary)[owner] = true
	_owner_ix[owner][item_id] = true
	_item_owner_of[item_id] = owner


func _ix_drop(item_id: String) -> void:
	var prev_owner: String = ""
	if _item_owner_of.has(item_id):
		prev_owner = str(_item_owner_of[item_id])
		_item_owner_of.erase(item_id)
	else:
		var old: Dictionary = get_record("items", item_id)
		if old.is_empty():
			return
		prev_owner = _str_field(old, "owner_id")
	if _owner_ix.has(prev_owner):
		_owner_ix[prev_owner].erase(item_id)
		if Dictionary(_owner_ix[prev_owner]).is_empty():
			_owner_ix.erase(prev_owner)
			if prev_owner.begins_with("claim:"):
				var lc: int = prev_owner.rfind(":")
				if lc > 5:
					var cpid: String = prev_owner.substr(lc + 1)
					var cb: Variant = _claim_by_person.get(cpid)
					if cb is Dictionary:
						(cb as Dictionary).erase(prev_owner)
						if (cb as Dictionary).is_empty():
							_claim_by_person.erase(cpid)


## All item records carrying `named == named_id`, read from the lazy named-item index.
func named_items(named_id: String) -> Array:
	if named_id == "":
		return []
	if not _named_on:
		_build_named_index()
	var items_tbl: Dictionary = _tables.items
	for _attempt in 2:
		var bucket_v: Variant = _named_ix.get(named_id)
		if not (bucket_v is Dictionary):
			return []
		var out: Array = []
		var stale: bool = false
		for raw_iid in bucket_v as Dictionary:
			var r: Variant = items_tbl.get(str(raw_iid))
			if not (r is Dictionary) or _str_field(r as Dictionary, "named") != named_id:
				stale = true
				break
			out.append(r)
		if not stale:
			return out
		if _attempt == 0:
			_build_named_index()
	return []


## True when at least one stored item record carries `named == named_id` (O(1) via lazy index).
func has_named_item(named_id: String) -> bool:
	if named_id == "":
		return false
	if not _named_on:
		_build_named_index()
	var bucket_v: Variant = _named_ix.get(named_id)
	if not (bucket_v is Dictionary):
		return false
	var items_tbl: Dictionary = _tables.items
	for raw_iid in bucket_v as Dictionary:
		var r: Variant = items_tbl.get(str(raw_iid))
		if r is Dictionary and _str_field(r as Dictionary, "named") == named_id:
			return true
	return not named_items(named_id).is_empty()


func _build_named_index() -> void:
	_named_ix = {}
	_item_named_of = {}
	var items_tbl: Dictionary = _tables.items
	for key in items_tbl:
		var r: Variant = items_tbl[key]
		if r is Dictionary:
			var nid: String = _str_field(r as Dictionary, "named")
			if nid != "":
				_named_set(str(key), nid)
	_named_on = true


func _named_set(item_id: String, named_id: String) -> void:
	if named_id == "":
		return
	var bucket: Variant = _named_ix.get(named_id)
	if bucket == null:
		_named_ix[named_id] = {item_id: true}
	else:
		(bucket as Dictionary)[item_id] = true
	_item_named_of[item_id] = named_id


func _named_drop(item_id: String) -> void:
	var prev_named: String = ""
	if _item_named_of.has(item_id):
		prev_named = str(_item_named_of[item_id])
		_item_named_of.erase(item_id)
	else:
		var old: Dictionary = get_record("items", item_id)
		if old.is_empty():
			return
		prev_named = _str_field(old, "named")
	if prev_named != "":
		var bucket: Variant = _named_ix.get(prev_named)
		if bucket is Dictionary:
			(bucket as Dictionary).erase(item_id)
			if (bucket as Dictionary).is_empty():
				_named_ix.erase(prev_named)


## Returns the lazy persistent inheritance index `{by_master, by_sect}` maintained in O(1).
func inheritance_index(living_list: Variant = null) -> Dictionary:
	if not _inh_on:
		_inh_by_master = {}
		_inh_by_sect = {}
		_inh_master_of = {}
		_inh_sect_of = {}
		_inh_m_pos = {}
		_inh_s_pos = {}
		var src: Array = living_list as Array if living_list is Array else living_raw()
		for raw_p in src:
			if raw_p is Dictionary and bool((raw_p as Dictionary).get("alive", true)):
				var p: Dictionary = raw_p as Dictionary
				var rid: String = _str_field(p, "id")
				if rid != "":
					_inh_update_person(rid, p, bool(p.get("is_player", false)))
		_inh_on = true
	return {"by_master": _inh_by_master, "by_sect": _inh_by_sect}


## True when the lazy inheritance index (`_inh_by_master`, `_inh_by_sect`) has been built.
func is_inheritance_index_ready() -> bool:
	return _inh_on


## Read-only reference to `_inh_by_sect` (`{sect_id: Array[person_rec]}`, zero allocation).
func inheritance_by_sect_view() -> Dictionary:
	return _inh_by_sect


## Updates the lazy inheritance sect bucket for [param rec] after an in-place `sect_id` change.
func note_inh_sect(rec: Dictionary) -> void:
	if rec.is_empty():
		return
	var rid: String = _str_field(rec, "id")
	if rid != "" and _s2_soa_ready:
		mark_s2_dirty(rid)
	if _inh_on and rid != "" and bool(rec.get("alive", true)):
		_inh_update_person(rid, rec, bool(rec.get("is_player", false)))


static func _inh_set_bucket(
	by_map: Dictionary, key_of: Dictionary, pos_map: Dictionary, rid: String, rec: Dictionary, new_key: String
) -> void:
	var old_v: Variant = key_of.get(rid)
	var old_key: String = str(old_v) if old_v != null else ""
	if old_key == new_key:
		if new_key != "" and pos_map.has(rid):
			var arr_same: Array = by_map[new_key]
			var pos_same: int = int(pos_map[rid])
			if pos_same >= 0 and pos_same < arr_same.size():
				arr_same[pos_same] = rec
		return
	if old_key != "":
		var old_arr_v: Variant = by_map.get(old_key)
		if old_arr_v is Array and pos_map.has(rid):
			var old_arr: Array = old_arr_v as Array
			var pos: int = int(pos_map[rid])
			var last_idx: int = old_arr.size() - 1
			if pos >= 0 and pos <= last_idx:
				if pos != last_idx:
					var moved: Dictionary = old_arr[last_idx] as Dictionary
					old_arr[pos] = moved
					pos_map[_str_field(moved, "id")] = pos
				old_arr.pop_back()
				if old_arr.is_empty():
					by_map.erase(old_key)
		key_of.erase(rid)
		pos_map.erase(rid)
	if new_key != "":
		var arr_v: Variant = by_map.get(new_key)
		var arr: Array = arr_v as Array if arr_v is Array else []
		if not (arr_v is Array):
			by_map[new_key] = arr
		pos_map[rid] = arr.size()
		arr.append(rec)
		key_of[rid] = new_key


func _inh_update_person(rid: String, rec: Dictionary, is_pl: bool) -> void:
	_inh_set_bucket(_inh_by_master, _inh_master_of, _inh_m_pos, rid, rec, _str_field(rec, "master_id"))
	var new_sid: String = "" if (is_pl or bool(rec.get("is_beast", false))) else _str_field(rec, "sect_id")
	_inh_set_bucket(_inh_by_sect, _inh_sect_of, _inh_s_pos, rid, rec, new_sid)


func _inh_drop_person(rid: String) -> void:
	if _inh_master_of.has(rid):
		_inh_set_bucket(_inh_by_master, _inh_master_of, _inh_m_pos, rid, {}, "")
	if _inh_sect_of.has(rid):
		_inh_set_bucket(_inh_by_sect, _inh_sect_of, _inh_s_pos, rid, {}, "")


## Marks [param item] as Lost (or not Lost) and keeps the lazy Lost-item index in step.
func mark_lost(item: Dictionary, is_lost: bool = true) -> void:
	var iid: String = _str_field(item, "id")
	if is_lost:
		item["lost"] = true
		if _lost_on and iid != "" and _tables.items.has(iid):
			_lost_ix[iid] = true
	else:
		item.erase("lost")
		item.erase("lost_since")
		if _lost_on and iid != "":
			_lost_ix.erase(iid)


## All currently Lost item records (`lost == true`), read from the lazy Lost-item index.
func lost_items() -> Array:
	if not _lost_on:
		_build_lost_index()
	var out: Array = []
	var stale: Array = []
	var items_tbl: Dictionary = _tables.items
	var ids: Array = _lost_ix.keys()
	if ids.size() > 1:
		ids.sort()
	for raw_id in ids:
		var iid: String = str(raw_id)
		var r: Variant = items_tbl.get(iid, null)
		if r is Dictionary and bool((r as Dictionary).get("lost", false)):
			out.append(r)
		else:
			stale.append(iid)
	for iid in stale:
		_lost_ix.erase(iid)
	return out


func _build_lost_index() -> void:
	_lost_ix = {}
	var items_tbl: Dictionary = _tables.items
	for key in items_tbl:
		var r: Variant = items_tbl[key]
		if r is Dictionary and "lost" in (r as Dictionary) and bool((r as Dictionary)["lost"]):
			_lost_ix[key if key is String else str(key)] = true
	_lost_on = true


## True when the lazy lost-items index (`_lost_ix`) has been built.
func is_lost_index_ready() -> bool:
	return _lost_on


static func _is_relic_record(it: Dictionary) -> bool:
	if (
		not it.has("unique")
		and not it.has("legendary")
		and not it.has("named")
		and not it.has("named_id")
		and not it.has("rarity")
	):
		return false
	if it.has("destroyed") and bool(it["destroyed"]):
		return false
	if (it.has("unique") and bool(it["unique"])) or (it.has("legendary") and bool(it["legendary"])):
		return true
	if it.has("named"):
		var nv: Variant = it["named"]
		if nv is String:
			if (nv as String) != "" and (nv as String).strip_edges() != "":
				return true
		elif nv != null and str(nv).strip_edges() != "":
			return true
	if it.has("named_id"):
		var niv: Variant = it["named_id"]
		if niv is String:
			if (niv as String) != "" and (niv as String).strip_edges() != "":
				return true
		elif niv != null and str(niv).strip_edges() != "":
			return true
	if it.has("rarity"):
		var rv: Variant = it["rarity"]
		if rv is String:
			var rs: String = rv as String
			if rs != "" and (_RELIC_LEGENDARY_RARITIES.has(rs) or _RELIC_LEGENDARY_RARITIES.has(rs.strip_edges().to_lower())):
				return true
		elif rv != null and _RELIC_LEGENDARY_RARITIES.has(str(rv).strip_edges().to_lower()):
			return true
	return false


func _ensure_relic_index() -> void:
	if _relic_on:
		return
	_relic_ix = {}
	_relic_unclaimed_ix = {}
	_relic_owner_of = {}
	_relic_owner_counts = {}
	_relic_owner_pids = {}
	var items_tbl_b: Dictionary = _tables.items
	for key in items_tbl_b:
		var r_b: Variant = items_tbl_b[key]
		if r_b is Dictionary and _is_relic_record(r_b as Dictionary):
			_relic_update(key if key is String else str(key), r_b as Dictionary)
	_relic_on = true


func _relic_drop(iid: String) -> void:
	_relic_ix.erase(iid)
	_relic_unclaimed_ix.erase(iid)
	var old_owner_v: Variant = _relic_owner_of.get(iid, null)
	if old_owner_v != null:
		var old_owner: String = old_owner_v as String
		_relic_owner_of.erase(iid)
		var nc: int = int(_relic_owner_counts.get(old_owner, 0)) - 1
		if nc <= 0:
			_relic_owner_counts.erase(old_owner)
			_relic_owner_pids.erase(old_owner)
		else:
			_relic_owner_counts[old_owner] = nc


func _relic_update(iid: String, rec: Dictionary) -> void:
	_relic_drop(iid)
	if not _is_relic_record(rec):
		return
	_relic_ix[iid] = true
	var owner_v: Variant = rec.get("owner_id", "")
	var owner_s: String = owner_v as String if owner_v is String else (str(owner_v).strip_edges() if owner_v != null else "")
	if owner_s == "" or _tables.places.has(owner_s):
		_relic_unclaimed_ix[iid] = true
	elif _tables.people.has(owner_s):
		_relic_owner_of[iid] = owner_s
		var nc: int = int(_relic_owner_counts.get(owner_s, 0)) + 1
		_relic_owner_counts[owner_s] = nc
		_relic_owner_pids[owner_s] = true


## All non-destroyed unique / legendary / named relic item records, read in O(k) from the lazy
## relic index (`_relic_ix`).
func relic_items() -> Array:
	_ensure_relic_index()
	var out: Array = []
	if _relic_ix.is_empty():
		return out
	var stale: Array = []
	var items_tbl: Dictionary = _tables.items
	for raw_id in _relic_ix:
		var iid: String = raw_id as String if raw_id is String else str(raw_id)
		var r: Variant = items_tbl.get(iid, null)
		if r is Dictionary and _is_relic_record(r as Dictionary):
			out.append(r)
		else:
			stale.append(iid)
	for iid in stale:
		_relic_drop(iid)
	return out


## All unclaimed or place-owned non-destroyed relic records, read in O(k_unclaimed) (~26 items).
func unclaimed_relic_items() -> Array:
	_ensure_relic_index()
	var out: Array = []
	if _relic_unclaimed_ix.is_empty():
		return out
	var stale: Array = []
	var items_tbl: Dictionary = _tables.items
	var places_tbl: Dictionary = _tables.places
	for raw_id in _relic_unclaimed_ix:
		var iid: String = raw_id as String if raw_id is String else str(raw_id)
		var r: Variant = items_tbl.get(iid, null)
		if r is Dictionary and _is_relic_record(r as Dictionary):
			var rd: Dictionary = r as Dictionary
			var ov: Variant = rd.get("owner_id", "")
			var os: String = ov as String if ov is String else (str(ov).strip_edges() if ov != null else "")
			if os == "" or places_tbl.has(os):
				out.append(rd)
			else:
				stale.append(iid)
		else:
			stale.append(iid)
	for iid in stale:
		var r2: Variant = items_tbl.get(iid, null)
		if r2 is Dictionary:
			_relic_update(iid, r2 as Dictionary)
		else:
			_relic_drop(iid)
	return out


## Read-only view of `{owner_pid: true}` for all living/existing person owners of unique/legendary relics.
func relic_owner_pids_view() -> Dictionary:
	_ensure_relic_index()
	return _relic_owner_pids


## Sets an item's owner (transfer). Returns false if the item is missing.
func give_item(item_id: String, owner_id: String) -> bool:
	var item: Dictionary = get_record("items", item_id)
	if item.is_empty():
		return false
	set_owner(item, owner_id)
	if table_of(owner_id) != "places":
		mark_lost(item, false)
	return true


const _ESTATE_SINK_CUSTODY_PREFIXES: Array[String] = ["claim:", "vault:", "showcase:", "auction:", "market:"]
const _COMPACT_EMPTY_ITEM_ARRAY_KEYS: PackedStringArray = [
	"seal_clusters",
	"bonuses",
	"passives",
	"abilities",
	"affixes",
]
const _COMPACT_FALSE_ITEM_BOOL_KEYS: PackedStringArray = [
	"bound",
	"reserved",
	"consigned",
	"lost",
	"shelf_protected",
]
const _COMPACT_FALSE_PERSON_BOOL_KEYS: PackedStringArray = [
	"ever_joined_sect",
	"is_beast",
	"aged_old",
	"is_player",
]
const _COMPACT_ZERO_PERSON_INT_KEYS: PackedStringArray = [
	"sealing_exhaustion_seasons",
	"attitude",
]
const _COMPACT_EMPTY_PERSON_STRING_KEYS: PackedStringArray = [
	"parent_id",
	"master_id",
	"co_parent_id",
	"dao_lineage_id",
	"nickname",
]
const _COMPACT_EMPTY_DEAD_STUB_STRING_KEYS: PackedStringArray = [
	"location_id",
	"sect_id",
	"sect_rank",
]
const _COMPACT_EMPTY_PERSON_DICT_KEYS: PackedStringArray = [
	"diagram_preset_foreseen",
	"diagram_preset_ambush",
	"pill_uses",
	"stone_boost",
	"quest_boons",
	"interaction_flags",
	"active_visits",
	"interaction_buffs",
	"tribulation_buffs",
	"gp_access_toggles",
	"breakthrough_ages",
]
const _COMPACT_EMPTY_PERSON_ARRAY_KEYS: PackedStringArray = [
	"slotted_talismans",
	"slotted_phu_bao",
	"known_diagrams",
	"known_blueprints",
	"known_talisman_patterns",
	"beasts",
	"insect_colonies",
	"formations",
	"met_list",
	"visited",
	"memories",
	"life_ledger",
	"aux_tech",
]

const _LIFE_LEDGER_EVENT_KIND := {
	"tick_breakthrough": "breakthrough",
	"tick_death": "death",
	"tick_duel_kill": "death",
	"npc_agency_death": "death",
	"dao_lu": "marriage",
	"tick_npc_marriage": "marriage",
	"ket_nghia": "sworn_bond",
	"coloc_betrayal": "betrayal",
	"sect_join": "sect_join",
	"sect_defect": "sect_defect",
	"war_declared": "great_war",
	"great_war": "great_war",
	"lineage_founded": "lineage_founded",
}
## Canonical SAVE_VERSION = 3 integer encoding for `life_ledger` kinds (`0..13`).
## Must match `wc_hydrate_person_life_ledger` in `native/world_core/src/world_sim_core.cpp`.
const _LIFE_LEDGER_PACK_KINDS: PackedStringArray = [
	"breakthrough",
	"sect_join",
	"sect_elder",
	"sect_defect",
	"marriage",
	"sworn_bond",
	"betrayal",
	"arc_climax",
	"relic_forged",
	"relic_claimed",
	"lineage_founded",
	"great_war",
	"milestone_climax",
	"death",
	"widowed",
]
const _LIFE_LEDGER_KIND_TO_CODE := {
	"breakthrough": 0,
	"sect_join": 1,
	"sect_elder": 2,
	"sect_defect": 3,
	"marriage": 4,
	"sworn_bond": 5,
	"betrayal": 6,
	"arc_climax": 7,
	"relic_forged": 8,
	"relic_claimed": 9,
	"lineage_founded": 10,
	"great_war": 11,
	"milestone_climax": 12,
	"death": 13,
	"widowed": 14,
}
const _THIEN_PHU_PACK_KEYS: PackedStringArray = [
	"ngo_tinh",
	"can_cot",
	"than_hon",
	"khi_van",
	"dao_tam",
	"mi_luc",
]
const _NPC_TRAITS_EMPTY_ARR_KEYS: PackedStringArray = [
	"fate",
	"gained",
	"talent",
	"path",
	"health",
]
const _CP_DEF_FIELDS: PackedStringArray = [
	"tier",
	"tier_name",
	"tech_kind",
	"names",
	"layers",
	"bonuses",
	"passives",
	"abilities",
	"effects",
	"seal_clusters",
	"origin",
	"value",
]
const _ART_DEF_FIELDS: PackedStringArray = [
	"base",
	"grade",
	"tier",
	"element",
	"attack",
	"defense",
	"affixes",
	"value",
	"arts",
	"name",
]
const _CONG_PHAP_EMPTY_ARRS: PackedStringArray = [
	"bonuses",
	"passives",
	"abilities",
	"seal_clusters",
]
const _TD_SHARED_FIELDS: PackedStringArray = [
	"tier",
	"tech_kind",
	"names",
	"layers",
	"bonuses",
	"passives",
	"abilities",
	"seal_clusters",
	"origin",
]
const _ERA_ARC_KEYS: PackedStringArray = [
	"seq",
	"era_id",
	"source_id",
	"kind",
	"year",
	"season",
	"start_year",
	"end_year",
	"people",
	"sects",
	"places",
	"event_id",
	"tier",
	"cause_ref",
]


func _collect_player_and_prior_ids() -> Dictionary:
	var out: Dictionary = {}
	var live_pl: String = player_id()
	if live_pl != "":
		out[live_pl] = true
	if _dead_ix_on:
		for pl_id in _dead_players:
			var spl: String = str(pl_id)
			if spl != "":
				out[spl] = true
	else:
		var people_tbl: Dictionary = _tables.people
		for raw_pid in people_tbl:
			var pv: Variant = people_tbl[raw_pid]
			if pv is Dictionary:
				var pd: Dictionary = pv as Dictionary
				if (
					bool(pd.get("is_player", false))
					or bool(pd.get("prior_player", false))
					or bool(pd.get("prior_life", false))
					or bool(pd.get("was_player", false))
				):
					out[str(raw_pid)] = true
	for wk in ["w_meta", "w_codex", "w_lives", "codex"]:
		var wv: Variant = _tables.world.get(wk, null)
		if not (wv is Dictionary):
			continue
		var wd: Dictionary = wv as Dictionary
		var ld_id: String = str(wd.get("last_death_player_id", "")).strip_edges()
		if ld_id != "":
			out[ld_id] = true
		for pk in ["prior_player_ids", "prior_lives", "lives"]:
			var pv: Variant = wd.get(pk, null)
			if pv is Array:
				for entry in pv as Array:
					if entry is String or entry is StringName:
						var es: String = str(entry).strip_edges()
						if es != "":
							out[es] = true
					elif entry is Dictionary:
						var ed: Dictionary = entry as Dictionary
						for fk in ["id", "person_id", "player_id"]:
							var fv: String = str(ed.get(fk, "")).strip_edges()
							if fv != "":
								out[fv] = true
	return out


func _collect_open_quest_refs() -> Dictionary:
	if _qrefs_cache_ver == _quests_ver: return _qrefs_cache
	var open_qids: Dictionary = {}
	var closed_qids: Dictionary = {}
	var item_ids: Dictionary = {}
	var quests_tbl: Dictionary = _tables.quests
	for raw_qid in quests_tbl:
		var qv: Variant = quests_tbl[raw_qid]
		if not (qv is Dictionary):
			continue
		var q: Dictionary = qv as Dictionary
		var qid: String = str(q.get("id", raw_qid)).strip_edges()
		var st: String = str(q.get("status", ""))
		if st in ["completed", "failed", "expired", "abandoned", "cancelled"]:
			if qid != "": closed_qids[qid] = true
			continue
		if qid != "": open_qids[qid] = true
		for ik in ["item_id", "target_item_id", "unique_item_id", "relic_id", "artifact_id"]:
			var iv: String = str(q.get(ik, "")).strip_edges()
			if iv != "": item_ids[iv] = true
		var steps_v: Variant = q.get("steps", null)
		if steps_v is Array:
			for raw_s in steps_v as Array:
				if raw_s is Dictionary:
					var sd: Dictionary = raw_s as Dictionary
					for sik in ["item_id", "unique_item_id", "target_item_id", "relic_id", "artifact_id"]:
						var siv: String = str(sd.get(sik, "")).strip_edges()
						if siv != "": item_ids[siv] = true
		var sc_v: Variant = q.get("scopes", null)
		if sc_v is Dictionary:
			for sv in (sc_v as Dictionary).values():
				var s_id: String = str(sv).strip_edges()
				if s_id != "": item_ids[s_id] = true
	_qrefs_cache = {"open_qids": open_qids, "closed_qids": closed_qids, "items": item_ids}
	_qrefs_cache_ver = _quests_ver
	return _qrefs_cache


func _collect_active_arc_estate_refs() -> Dictionary:
	var pids: Dictionary = {}
	var item_ids: Dictionary = {}
	var arcs_v: Variant = _tables.world.get(NPC_ARCS_RECORD_ID, null)
	if not (arcs_v is Dictionary):
		return {"pids": pids, "items": item_ids}
	var arcs: Dictionary = arcs_v as Dictionary
	var claims_v: Variant = arcs.get("actor_claims", null)
	if claims_v is Dictionary:
		for raw_pid in claims_v as Dictionary:
			var spid: String = str(raw_pid).strip_edges()
			if spid != "":
				pids[spid] = true
	var active_v: Variant = arcs.get("active", null)
	if active_v is Array:
		for raw_arc in active_v as Array:
			if not (raw_arc is Dictionary):
				continue
			var arc: Dictionary = raw_arc as Dictionary
			var roles_v: Variant = arc.get("roles", null)
			if roles_v is Dictionary:
				for rk in roles_v as Dictionary:
					var rpid: String = str((roles_v as Dictionary)[rk]).strip_edges()
					if rpid != "":
						pids[rpid] = true
			for ik in ["item_id", "relic_id", "target_item_id", "artifact_id"]:
				var iv: String = str(arc.get(ik, "")).strip_edges()
				if iv != "":
					item_ids[iv] = true
			var iarr_v: Variant = arc.get("items", null)
			if iarr_v is Array:
				for raw_i in iarr_v as Array:
					var si: String = str(raw_i).strip_edges()
					if si != "":
						item_ids[si] = true
	return {"pids": pids, "items": item_ids}


func _collect_ledger_artifact_ids() -> Dictionary:
	var ledgers_v: Variant = _tables.world.get("w_world_ledgers", null)
	if ledgers_v is Dictionary:
		var arts_v: Variant = (ledgers_v as Dictionary).get("artifacts", null)
		if arts_v is Dictionary:
			return arts_v as Dictionary
	return {}


static func _is_estate_sink_exempt_person(
	pid: String, person: Dictionary, active_arc_pids: Dictionary, player_ids: Dictionary = {}
) -> bool:
	if pid != "" and (active_arc_pids.has(pid) or player_ids.has(pid)):
		return true
	if person.is_empty():
		return false
	if (
		bool(person.get("is_player", false))
		or bool(person.get("prior_player", false))
		or bool(person.get("prior_life", false))
		or bool(person.get("was_player", false))
		or bool(person.get("divine_touched", false))
		or bool(person.get("fixed", false))
		or bool(person.get("history", false))
		or str(person.get("cast_key", "")).strip_edges() != ""
		or str(person.get("created_by", "")) in ["cast", "history"]
	):
		return true
	var ag_v: Variant = person.get("agent", null)
	if ag_v is Dictionary and str((ag_v as Dictionary).get("arc_id", "")).strip_edges() != "":
		return true
	return false


## Returns true when [param item] MUST be preserved from the mundane estate sink (pure item GC).
## Strictly exempts: `bound`, `consigned`, `claim:`/`vault:`/custody prefixes, `reserved`/`shelf_protected`,
## `talisman`/`pill`, `tier >= 2`/`grade >= 2`, untiered/synthetic items, unique/legendary/named/
## provenance/divine items, open-quest items, player-origin/prior-player items, and items belonging
## to player/prior-player/cast/active-arc entities. Never reads `observer_watched` or `memorials`.
static func is_estate_sink_exempt_item(
	item: Dictionary,
	owner_person: Dictionary = {},
	taker_person: Dictionary = {},
	active_arc_pids: Dictionary = {},
	ledger_art_ids: Dictionary = {},
	active_arc_item_ids: Dictionary = {},
	player_ids: Dictionary = {},
	open_quest_refs: Dictionary = {}
) -> bool:
	if item.is_empty():
		return true
	var iid: String = _str_field(item, "id")
	if iid == "":
		return true
	if (
		bool(item.get("bound", false))
		or bool(item.get("consigned", false))
		or bool(item.get("reserved", false))
		or bool(item.get("shelf_protected", false))
		or bool(item.get("divine_touched", false))
		or bool(item.get("player_origin", false))
		or bool(item.get("player_crafted", false))
	):
		return true
	if str(item.get("origin", "")) == "player":
		return true
	if not player_ids.is_empty():
		for pk in ["maker_id", "creator_id", "crafter_id", "forger_id", "origin_holder_id", "prev_owner_id", "last_player_owner_id"]:
			var pv: String = str(item.get(pk, "")).strip_edges()
			if pv != "" and player_ids.has(pv):
				return true
	var qid_on_item: String = str(item.get("quest_id", "")).strip_edges()
	if qid_on_item != "":
		var closed_qids: Dictionary = open_quest_refs.get("closed_qids", {}) as Dictionary
		if not closed_qids.has(qid_on_item):
			return true
	var open_q_items: Dictionary = open_quest_refs.get("items", {}) as Dictionary
	if not open_q_items.is_empty() and open_q_items.has(iid):
		return true
	var owner_id: String = _str_field(item, "owner_id")
	if owner_id.contains(":"):
		return true
	for pref in _ESTATE_SINK_CUSTODY_PREFIXES:
		if owner_id.begins_with(pref):
			return true
	var kind: String = _str_field(item, "kind")
	if kind == "talisman" or kind == "pill":
		return true
	if _is_relic_record(item):
		return true
	if not ledger_art_ids.is_empty() and ledger_art_ids.has(iid):
		return true
	if not active_arc_item_ids.is_empty() and active_arc_item_ids.has(iid):
		return true
	if str(item.get("arc_id", "")).strip_edges() != "":
		return true
	if item.has("provenance"):
		var pv: Variant = item["provenance"]
		if (
			(pv is Array and not (pv as Array).is_empty())
			or (pv is Dictionary and not (pv as Dictionary).is_empty())
			or (pv is String and (pv as String).strip_edges() != "")
		):
			return true
	var has_tier: bool = item.has("tier") and (item["tier"] is int or item["tier"] is float)
	var has_grade: bool = item.has("grade") and (item["grade"] is int or item["grade"] is float)
	if not has_tier and not has_grade:
		return true
	if (has_tier and int(item["tier"]) >= 2) or (has_grade and int(item["grade"]) >= 2):
		return true
	if not taker_person.is_empty() and (bool(taker_person.get("is_player", false)) or bool(taker_person.get("alive", false))):
		return true
	var owner_pid: String = _str_field(owner_person, "id") if not owner_person.is_empty() else owner_id
	if _is_estate_sink_exempt_person(owner_pid, owner_person, active_arc_pids, player_ids):
		return true
	return false


const MAX_NPC_ITEMS_ON_DEATH: int = 16
const MAX_ESTATE_T01_EQUIPPED_TRANSFER: int = 2
const _PROTECTED_ITEM_OWNER_PREFIXES: PackedStringArray = ["claim:", "vault:", "showcase:", "auction:", "market:"]


## Returns true when this DB's `w_observer_state` is in a strict read-only detached observer mode
## (`OBSERVER_READONLY` or `POST_DEATH_OBSERVER`) where watchlist flags must never perturb simulation state.
func is_readonly_observer_mode() -> bool:
	var wtbl_v: Variant = _tables.get("world", null)
	if not (wtbl_v is Dictionary):
		return false
	var obs_v: Variant = (wtbl_v as Dictionary).get("w_observer_state", null)
	if not (obs_v is Dictionary):
		return false
	var sm: String = _str_field(obs_v as Dictionary, "session_mode")
	return sm == "OBSERVER_READONLY" or sm == "POST_DEATH_OBSERVER"


func _is_in_observer_watch_or_memorial(pid: String) -> bool:
	if pid == "":
		return false
	var wtbl_v: Variant = _tables.get("world", null)
	if not (wtbl_v is Dictionary):
		return false
	var obs_v: Variant = (wtbl_v as Dictionary).get("w_observer_state", null)
	if not (obs_v is Dictionary):
		return false
	var obs: Dictionary = obs_v as Dictionary
	for list_key in ["watchlist_npcs", "memorials"]:
		var entries_v: Variant = obs.get(list_key, null)
		if entries_v is Array:
			for raw_e in entries_v as Array:
				if raw_e is Dictionary:
					var ed: Dictionary = raw_e as Dictionary
					var eid: String = str(ed.get("pid", ed.get("person_id", ed.get("id", "")))).strip_edges()
					if eid == pid:
						return true
				elif str(raw_e).strip_edges() == pid:
					return true
		elif entries_v is Dictionary and (entries_v as Dictionary).has(pid):
			return true
	return false


## Collects item IDs currently referenced by active `w_npc_arcs` (`dest_ref_id` / item fields)
## or recorded in `w_world_ledgers.artifacts`.
func collect_active_arc_item_refs() -> Dictionary:
	var out: Dictionary = {}
	var wtbl_v: Variant = _tables.get("world", null)
	if not (wtbl_v is Dictionary):
		return out
	var wtbl: Dictionary = wtbl_v as Dictionary
	var arcs_v: Variant = wtbl.get(NPC_ARCS_RECORD_ID, null)
	if arcs_v is Dictionary:
		var active_v: Variant = (arcs_v as Dictionary).get("active", null)
		if active_v is Array:
			for raw_arc in active_v as Array:
				if not (raw_arc is Dictionary):
					continue
				var arc: Dictionary = raw_arc as Dictionary
				for rk in ["dest_ref_id", "item_id", "relic_id", "target_item_id"]:
					var rv: String = _str_field(arc, rk).strip_edges()
					if rv != "":
						out[rv] = true
				var data_v: Variant = arc.get("data", null)
				if data_v is Dictionary:
					var dd: Dictionary = data_v as Dictionary
					for rk in ["dest_ref_id", "item_id", "relic_id", "target_item_id"]:
						var rv: String = _str_field(dd, rk).strip_edges()
						if rv != "":
							out[rv] = true
	var ledgers_v: Variant = wtbl.get("w_world_ledgers", null)
	if ledgers_v is Dictionary:
		var arts_v: Variant = (ledgers_v as Dictionary).get("artifacts", null)
		if arts_v is Dictionary:
			for aid in arts_v as Dictionary:
				var said: String = str(aid).strip_edges()
				if said != "":
					out[said] = true
	return out


## Returns true if [param item] is protected by mandatory economic/design exemptions and must NEVER
## be scrapped by estate sinks or S11 clutter compaction (#106, #107, #108).
static func is_item_sink_exempt(item: Dictionary, active_arc_item_refs: Dictionary = {}) -> bool:
	if bool(item.get("consigned", false)) or bool(item.get("reserved", false)):
		return true
	if _str_field(item, "auction_id") != "":
		return true
	var owner_id: String = _str_field(item, "owner_id")
	if owner_id.contains(":"):
		return true
	for pref in _PROTECTED_ITEM_OWNER_PREFIXES:
		if owner_id.begins_with(pref):
			return true
	var kind: String = _str_field(item, "kind")
	if kind == "talisman" or kind == "pill":
		return true
	if int(item.get("tier", 0)) >= 2:
		return true
	if bool(item.get("unique", false)) or bool(item.get("legendary", false)):
		return true
	if _str_field(item, "named") != "":
		return true
	var rar_v: Variant = item.get("rarity", null)
	if rar_v is String and _RELIC_LEGENDARY_RARITIES.has((rar_v as String).strip_edges().to_lower()):
		return true
	var prov_v: Variant = item.get("provenance", null)
	if prov_v != null:
		if prov_v is Array and not (prov_v as Array).is_empty():
			return true
		if prov_v is Dictionary and not (prov_v as Dictionary).is_empty():
			return true
		if prov_v is String and (prov_v as String).strip_edges() != "":
			return true
	var iid: String = _str_field(item, "id")
	if iid != "" and not active_arc_item_refs.is_empty() and active_arc_item_refs.has(iid):
		return true
	return false


## Moves a dead person's items to killer, heir, or Lost at [param place_id]; clears `equipped` (Rule 14).
## Applies a pure-GC estate sink (zero cash minted/burned) ONLY on heirless/orphan mundane (`tier < 2` /
## `grade < 2`) estates of dead strangers (never when a living killer or living heir takes the item, and
## never on `bound`, player-origin, open-quest, `consigned`, `claim:*`/`vault:*`, `talisman`/`pill`,
## `tier >= 2`, unique/legendary/provenance, or player/prior-player/cast/active-arc items).
## Never reads `observer_watched` or `memorials` (zero watchlist perturbation).
func items_on_death(person_id: String, place_id: String, killer_id: String = "", heir_id: String = "") -> Array:
	var moved: Array = []
	var taker: String = killer_id if killer_id != "" else heir_id
	var person: Dictionary = get_record("people", person_id)
	var taker_rec: Dictionary = get_record("people", taker) if taker != "" else {}
	var taker_alive: bool = taker != "" and not taker_rec.is_empty() and bool(taker_rec.get("alive", false))
	var taker_is_player: bool = not taker_rec.is_empty() and bool(taker_rec.get("is_player", false))
	var owned: Array = items_of(person_id)
	var can_sink: bool = not owned.is_empty() and not taker_alive and not taker_is_player and not _is_estate_sink_exempt_person(person_id, person, {}, {})
	var player_ids: Dictionary = _collect_player_and_prior_ids() if can_sink else {}
	var open_quest_refs: Dictionary = _collect_open_quest_refs() if can_sink else {}
	var arc_refs: Dictionary = _collect_active_arc_estate_refs() if can_sink else {}
	var active_arc_pids: Dictionary = (arc_refs["pids"] as Dictionary) if can_sink else {}
	var active_arc_item_ids: Dictionary = (arc_refs["items"] as Dictionary) if can_sink else {}
	var ledger_art_ids: Dictionary = _collect_ledger_artifact_ids() if can_sink else {}
	var person_exempt: bool = (not can_sink) or _is_estate_sink_exempt_person(person_id, person, active_arc_pids, player_ids)
	for item in owned:
		var iid: String = _str_field(item, "id")
		var is_bound: bool = bool(item.get("bound", false))
		var to_taker: bool = taker != "" and not is_bound
		if (
			not taker_alive
			and not taker_is_player
			and not person_exempt
			and not is_estate_sink_exempt_item(
				item,
				person,
				taker_rec,
				active_arc_pids,
				ledger_art_ids,
				active_arc_item_ids,
				player_ids,
				open_quest_refs
			)
		):
			remove("items", iid)
			continue
		set_owner(item, taker if to_taker else place_id)
		item.erase("lost_since")
		mark_lost(item, not to_taker)
		moved.append(iid)
	if not person.is_empty():
		person["equipped"] = []
		person["equip_slots"] = {}
	return moved


## Pure item-record GC sweep (zero cash minted/burned) invoked during S11 compaction to remove
## mundane (`tier < 2` / `grade < 2`) unowned or dead-stranger items, and bare-place Lost items
## ONLY once they have reached `lost_decay_years` (honoring `item-database.md` Rule 14 / `AC-ID-92`
## and emitting standard `"tick_item_decay"` logs when expired). Strictly preserves every category
## guarded by [method is_estate_sink_exempt_item] and never reads `observer_watched` or `memorials`.
func gc_mundane_dead_and_unowned_items(year: int = -1, lost_decay_years: int = 30) -> int:
	var items_tbl: Dictionary = _tables.items
	if items_tbl.is_empty():
		return 0
	var people_tbl: Dictionary = _tables.people
	var living_tbl: Dictionary = living_table_view()
	var places_tbl: Dictionary = _tables.places
	var player_ids: Dictionary = _collect_player_and_prior_ids()
	var open_quest_refs: Dictionary = _collect_open_quest_refs()
	var arc_refs: Dictionary = _collect_active_arc_estate_refs()
	var active_arc_pids: Dictionary = arc_refs["pids"] as Dictionary
	var active_arc_item_ids: Dictionary = arc_refs["items"] as Dictionary
	var ledger_art_ids: Dictionary = _collect_ledger_artifact_ids()
	var to_remove: Array[String] = []
	var decayed_lost: Array = []
	var decay_wait: int = maxi(1, lost_decay_years)
	if _ix_on:
		var nat_gc: Variant = WorldSimBackend.scan_gc_mundane_items(
			_owner_ix, items_tbl, people_tbl, living_tbl, places_tbl, year, decay_wait
		)
		if nat_gc is Array:
			for raw_cand in nat_gc as Array:
				var cand: Array = raw_cand as Array
				var iid_s: String = cand[0] as String if typeof(cand[0]) == TYPE_STRING else str(cand[0])
				var it: Dictionary = cand[1] as Dictionary
				var owner_rec: Dictionary = cand[2] as Dictionary
				var is_place_lost: bool = bool(cand[3])
				var owner_id: String = cand[4] as String
				if not is_estate_sink_exempt_item(
					it,
					owner_rec,
					{},
					active_arc_pids,
					ledger_art_ids,
					active_arc_item_ids,
					player_ids,
					open_quest_refs
				):
					to_remove.append(iid_s)
					if is_place_lost:
						decayed_lost.append([iid_s, str(it.get("name", iid_s)), owner_id])
		else:
			for raw_oid in _owner_ix:
				var owner_id: String = raw_oid as String if raw_oid is String else str(raw_oid)
				if owner_id != "" and living_tbl.has(owner_id):
					continue
				if owner_id.contains(":"):
					continue
				var owner_rec: Dictionary = {}
				var is_place_lost: bool = false
				var eligible_owner: bool = false
				if owner_id == "":
					eligible_owner = true
				elif places_tbl.has(owner_id):
					if year < 0:
						continue
					eligible_owner = true
					is_place_lost = true
				elif table_of(owner_id) == "people":
					var pv: Variant = people_tbl.get(owner_id, null)
					if not (pv is Dictionary):
						eligible_owner = true
					else:
						owner_rec = pv as Dictionary
						if not bool(owner_rec.get("alive", true)):
							eligible_owner = true
				if not eligible_owner:
					continue
				var bucket_v: Variant = _owner_ix[raw_oid]
				if not (bucket_v is Dictionary):
					continue
				for raw_iid in bucket_v as Dictionary:
					var it_v: Variant = items_tbl.get(raw_iid, null)
					if not (it_v is Dictionary):
						continue
					var it: Dictionary = it_v as Dictionary
					if is_place_lost:
						if not bool(it.get("lost", false)):
							continue
						if not it.has("lost_since"):
							it["lost_since"] = year
							continue
						if year - int(it["lost_since"]) < decay_wait:
							continue
					if not is_estate_sink_exempt_item(
						it,
						owner_rec,
						{},
						active_arc_pids,
						ledger_art_ids,
						active_arc_item_ids,
						player_ids,
						open_quest_refs
					):
						var iid_s: String = raw_iid as String if raw_iid is String else str(raw_iid)
						to_remove.append(iid_s)
						if is_place_lost:
							decayed_lost.append([iid_s, str(it.get("name", iid_s)), owner_id])
	else:
		for raw_iid in items_tbl:
			var it_v: Variant = items_tbl[raw_iid]
			if not (it_v is Dictionary):
				continue
			var it: Dictionary = it_v as Dictionary
			var owner_id: String = _str_field(it, "owner_id")
			if owner_id != "" and living_tbl.has(owner_id):
				continue
			if owner_id.contains(":"):
				continue
			var owner_rec: Dictionary = {}
			var is_place_lost: bool = false
			var eligible_owner: bool = false
			if owner_id == "":
				eligible_owner = true
			elif places_tbl.has(owner_id):
				if year < 0 or not bool(it.get("lost", false)):
					continue
				if not it.has("lost_since"):
					it["lost_since"] = year
					continue
				if year - int(it["lost_since"]) < decay_wait:
					continue
				eligible_owner = true
				is_place_lost = true
			elif table_of(owner_id) == "people":
				var pv: Variant = people_tbl.get(owner_id, null)
				if not (pv is Dictionary):
					eligible_owner = true
				else:
					owner_rec = pv as Dictionary
					if not bool(owner_rec.get("alive", true)):
						eligible_owner = true
			if not eligible_owner:
				continue
			if not is_estate_sink_exempt_item(
				it,
				owner_rec,
				{},
				active_arc_pids,
				ledger_art_ids,
				active_arc_item_ids,
				player_ids,
				open_quest_refs
			):
				var iid_s: String = raw_iid as String if raw_iid is String else str(raw_iid)
				to_remove.append(iid_s)
				if is_place_lost:
					decayed_lost.append([iid_s, str(it.get("name", iid_s)), owner_id])
	for iid in to_remove:
		remove("items", iid)
	if decayed_lost.size() > 1:
		decayed_lost.sort_custom(func(a: Array, b: Array) -> bool: return str(a[0]) < str(b[0]))
	for dl in decayed_lost:
		var dl_arr: Array = dl as Array
		log_event(
			year,
			0,
			"tick_item_decay",
			"",
			[],
			[str(dl_arr[2])],
			[],
			{"item": str(dl_arr[1]), "place": str(dl_arr[2]), "item_id": str(dl_arr[0])}
		)
	return to_remove.size()


## Releases every surviving Spirit Beast listed under a dying NPC's `beasts` array back to the wilds.
func release_npc_beasts(dead_npc: Dictionary) -> void:
	var pid_s: String = _str_field(dead_npc, "id")
	var owned_beasts: Variant = dead_npc.get("beasts", null)
	if not (owned_beasts is Array) or (owned_beasts as Array).is_empty():
		return
	for raw_bid in (owned_beasts as Array).duplicate():
		var bid: String = str(raw_bid)
		var brec: Dictionary = get_record("people", bid)
		if not brec.is_empty() and _str_field(brec, "owner_id") == pid_s:
			sync_purse(bid)
			brec["owner_id"] = ""
			brec["is_natal"] = false
			brec["bond_years"] = 0.0
			put("people", brec)
	dead_npc["beasts"] = []


# --- Ties -------------------------------------------------------------------------


## NPC Relationships: the tie records person [param person_id] is part of, in record-id order.
func ties_of(person_id: String) -> Array:
	if not _tie_on:
		_build_tie_index()
	var ids: Array = Dictionary(_tie_ix.get(person_id, {})).keys()
	if ids.size() > 1:
		ids.sort_custom(
			func(x, y):
				var sx: String = str(x)
				var sy: String = str(y)
				var nx: int = int(sx.substr(1)) if sx.length() > 1 and sx.substr(1).is_valid_int() else 0
				var ny: int = int(sy.substr(1)) if sy.length() > 1 and sy.substr(1).is_valid_int() else 0
				return nx < ny if nx != ny else sx < sy
		)
	var out: Array = []
	for rid in ids:
		var rec: Dictionary = get_record("ties", str(rid))
		if not rec.is_empty():
			out.append(rec)
	return out


## True when the lazy ties index (`_tie_ix`, `_tie_pair`, `_tie_hook`) has been built.
func is_tie_index_ready() -> bool:
	return _tie_on


## Read-only reference to `_tie_ix` (`{person_id: {tie_id: true}}`, zero allocation).
func tie_index_view() -> Dictionary:
	return _tie_ix


func _ties_from_map(person_id: String, src: Dictionary) -> Array:
	if not _tie_on:
		_build_tie_index()
	var bucket: Variant = _tie_ix.get(person_id, null)
	if bucket == null:
		return []
	var out: Array = []
	for rid in bucket as Dictionary:
		var rec: Variant = src.get(rid, null)
		if rec is Dictionary:
			out.append(rec)
	return out


## [method ties_of] in no set order (faster for order-independent passes).
func ties_of_any(person_id: String) -> Array:
	return _ties_from_map(person_id, _tables.ties)


## Hook ties (`su_do` or `dao_lu`) involving [param person_id] in no set order.
func hook_ties_of(person_id: String) -> Array:
	if not _tie_on:
		_build_tie_index()
	var bucket: Variant = _tie_hook_ix.get(person_id, null)
	if bucket == null:
		return []
	return (bucket as Dictionary).values()


## Zero-allocation read-only Dictionary (`{tie_id: tie_rec}`) of hook ties (`su_do` or `dao_lu`) for [param person_id].
func hook_ties_view_of(person_id: String) -> Dictionary:
	if not _tie_on:
		_build_tie_index()
	var bucket: Variant = _tie_hook_ix.get(person_id, null)
	return bucket as Dictionary if bucket is Dictionary else {}


## O(1) check whether [param person_id] has any hook tie (`su_do` or `dao_lu`).
func has_hook_ties(person_id: String) -> bool:
	if not _tie_on:
		_build_tie_index()
	var b: Variant = _tie_hook_ix.get(person_id, null)
	return b is Dictionary and not (b as Dictionary).is_empty()


## O(1) check whether [param parent_id] has any indexed child matching [param child_id].
func has_living_child_fast(parent_id: String, child_id: String) -> bool:
	if not _kids_on:
		_build_kids_index()
	var ks: Variant = _kids_ix.get(parent_id, null)
	if not (ks is Dictionary) or not (ks as Dictionary).has(child_id):
		return false
	var p_v: Variant = _tables.people.get(child_id)
	return p_v is Dictionary and not (p_v as Dictionary).is_empty() and bool((p_v as Dictionary).get("alive", true))


## The living people whose parent is [param parent_id].
func children_of(parent_id: String) -> Array:
	if not _kids_on:
		_build_kids_index()
	var out: Array = []
	var people_tbl: Dictionary = _tables.people
	for k in _kids_ix.get(parent_id, []):
		var cid: String = str(k)
		var p_v: Variant = people_tbl.get(cid)
		if p_v is Dictionary and not (p_v as Dictionary).is_empty() and bool((p_v as Dictionary).get("alive", true)):
			out.append(cid)
	return out


## The living people whose co-parent (`co_parent_id`) is [param co_parent_id].
func co_children_of(co_parent_id: String) -> Array:
	if co_parent_id == "":
		return []
	if not _kids_on:
		_build_kids_index()
	var out: Array = []
	var people_tbl: Dictionary = _tables.people
	for k in _co_kids_ix.get(co_parent_id, []):
		var cid: String = str(k)
		var p_v: Variant = people_tbl.get(cid)
		if p_v is Dictionary and not (p_v as Dictionary).is_empty() and bool((p_v as Dictionary).get("alive", true)):
			out.append(cid)
	return out


## The deduplicated living people whose primary parent (`parent_id`) OR co-parent (`co_parent_id`) is [param parent_id].
func all_children_of(parent_id: String) -> Array:
	if parent_id == "":
		return []
	if not _kids_on:
		_build_kids_index()
	var out: Array = []
	var seen := {}
	var people_tbl: Dictionary = _tables.people
	for k in _kids_ix.get(parent_id, []):
		var cid: String = str(k)
		if seen.has(cid):
			continue
		var p_v: Variant = people_tbl.get(cid)
		if p_v is Dictionary and not (p_v as Dictionary).is_empty() and bool((p_v as Dictionary).get("alive", true)):
			seen[cid] = true
			out.append(cid)
	for k in _co_kids_ix.get(parent_id, []):
		var cid: String = str(k)
		if seen.has(cid):
			continue
		var p_v: Variant = people_tbl.get(cid)
		if p_v is Dictionary and not (p_v as Dictionary).is_empty() and bool((p_v as Dictionary).get("alive", true)):
			seen[cid] = true
			out.append(cid)
	return out


## True when the lazy children index (`_kids_ix`) has been built.
func is_kids_index_ready() -> bool:
	return _kids_on


## Read-only reference to `_kids_ix` (`{parent_id: Array[child_id]}`, zero allocation).
func kids_index_view() -> Dictionary:
	return _kids_ix


## Families.link: [param child_id] is now [param parent_id]'s child.
func note_child(parent_id: String, child_id: String) -> void:
	if child_id == "":
		return
	if _s2_soa_ready:
		mark_s2_dirty(child_id)
	if _kids_on:
		_kids_set(child_id, parent_id)


## Families.link_with_spouse: [param child_id] now records [param co_parent_id] as co-parent (separate from primary `children_max`).
func note_co_child(co_parent_id: String, child_id: String) -> void:
	if child_id == "":
		return
	if _kids_on:
		_co_kids_set(child_id, co_parent_id)


func _build_kids_index() -> void:
	_kids_ix = {}
	_parent_of = {}
	_co_kids_ix = {}
	_co_parent_of = {}
	for key in _tables.get("people", {}):
		var p: Variant = _tables.people[key]
		if not (p is Dictionary):
			continue
		var pd: Dictionary = p as Dictionary
		var cid: String = str(key)
		var par: String = _str_field(pd, "parent_id")
		if par != "":
			if not _kids_ix.has(par):
				_kids_ix[par] = []
			_kids_ix[par].append(cid)
			_parent_of[cid] = par
		var copar: String = _str_field(pd, "co_parent_id")
		if copar != "":
			if not _co_kids_ix.has(copar):
				_co_kids_ix[copar] = []
			_co_kids_ix[copar].append(cid)
			_co_parent_of[cid] = copar
	_kids_on = true


func _kids_set(child_id: String, parent_id: String) -> void:
	if _parent_of.has(child_id) and str(_parent_of[child_id]) != parent_id:
		_kids_drop(child_id)
	if parent_id != "":
		if not _kids_ix.has(parent_id):
			_kids_ix[parent_id] = []
		if not Array(_kids_ix[parent_id]).has(child_id):
			_kids_ix[parent_id].append(child_id)
		_parent_of[child_id] = parent_id


func _kids_drop(child_id: String) -> void:
	if not _parent_of.has(child_id):
		return
	var old_parent: String = str(_parent_of[child_id])
	_parent_of.erase(child_id)
	if _kids_ix.has(old_parent):
		var bucket: Array = _kids_ix[old_parent]
		bucket.erase(child_id)
		if bucket.is_empty():
			_kids_ix.erase(old_parent)


func _co_kids_set(child_id: String, co_parent_id: String) -> void:
	if _co_parent_of.has(child_id) and str(_co_parent_of[child_id]) != co_parent_id:
		_co_kids_drop(child_id)
	if co_parent_id != "":
		if not _co_kids_ix.has(co_parent_id):
			_co_kids_ix[co_parent_id] = []
		if not Array(_co_kids_ix[co_parent_id]).has(child_id):
			_co_kids_ix[co_parent_id].append(child_id)
		_co_parent_of[child_id] = co_parent_id


func _co_kids_drop(child_id: String) -> void:
	if not _co_parent_of.has(child_id):
		return
	var old_cp: String = str(_co_parent_of[child_id])
	_co_parent_of.erase(child_id)
	if _co_kids_ix.has(old_cp):
		var bucket: Array = _co_kids_ix[old_cp]
		bucket.erase(child_id)
		if bucket.is_empty():
			_co_kids_ix.erase(old_cp)


func _sweep_kids_map(kids_map: Dictionary, parent_of_map: Dictionary, people_tbl: Dictionary) -> int:
	var drop_parents: Array = []
	for raw_par in kids_map:
		var arr: Array = kids_map[raw_par]
		var n: int = arr.size()
		var kept: Variant = null
		for i in n:
			var cid: String = arr[i] if arr[i] is String else str(arr[i])
			var crec: Variant = people_tbl.get(cid, null)
			if crec is Dictionary and bool((crec as Dictionary).get("alive", true)):
				if kept != null:
					(kept as Array).append(cid)
			else:
				if kept == null:
					kept = arr.slice(0, i)
				parent_of_map.erase(cid)
		if n == 0 or (kept != null and (kept as Array).is_empty()):
			drop_parents.append(raw_par)
		elif kept != null:
			kids_map[raw_par] = kept
	for raw_par in drop_parents:
		kids_map.erase(raw_par)
	return drop_parents.size()


## Spring S11 upkeep: removes dead/missing child ids from `_kids_ix` / `_parent_of` and `_co_kids_ix` / `_co_parent_of`.
func sweep_dead_kids_index() -> int:
	if not _kids_on or (_kids_ix.is_empty() and _co_kids_ix.is_empty()):
		return 0
	var people_tbl: Dictionary = _tables.people
	var dropped: int = _sweep_kids_map(_kids_ix, _parent_of, people_tbl)
	if not _co_kids_ix.is_empty():
		_sweep_kids_map(_co_kids_ix, _co_parent_of, people_tbl)
	return dropped


## Returns living non-player, non-beast person ids belonging to normalized [param clan_id] via lazy index.
func clan_members_of(clan_id: String) -> PackedStringArray:
	var ck: String = clan_id.strip_edges().to_lower()
	if ck == "":
		return PackedStringArray()
	if not _clan_on:
		_build_clan_index()
	var bucket: Variant = _clan_ix.get(ck, null)
	if not (bucket is Dictionary) or (bucket as Dictionary).is_empty():
		return PackedStringArray()
	var out := PackedStringArray()
	var people_tbl: Dictionary = _tables.people
	for raw_pid in (bucket as Dictionary).keys():
		var pid: String = str(raw_pid)
		var p_v: Variant = people_tbl.get(pid, null)
		if p_v is Dictionary:
			var pd: Dictionary = p_v as Dictionary
			if (
				bool(pd.get("alive", false))
				and not bool(pd.get("is_player", false))
				and not bool(pd.get("is_beast", false))
				and _str_field(pd, "clan_id").strip_edges().to_lower() == ck
			):
				out.append(pid)
	return out


func _build_clan_index() -> void:
	_clan_ix = {}
	_clan_of = {}
	for key in _tables.get("people", {}):
		var p: Variant = _tables.people[key]
		if not (p is Dictionary):
			continue
		var pd: Dictionary = p as Dictionary
		if not bool(pd.get("alive", false)) or bool(pd.get("is_player", false)) or bool(pd.get("is_beast", false)):
			continue
		var ck: String = _str_field(pd, "clan_id").strip_edges().to_lower()
		if ck == "":
			continue
		var pid: String = str(key)
		if not _clan_ix.has(ck):
			_clan_ix[ck] = {}
		(_clan_ix[ck] as Dictionary)[pid] = true
		_clan_of[pid] = ck
	_clan_on = true


func _clan_update_person(pid: String, record: Dictionary, alive: bool, is_pl: bool) -> void:
	if not alive or is_pl or bool(record.get("is_beast", false)):
		_clan_drop(pid)
		return
	var ck: String = _str_field(record, "clan_id").strip_edges().to_lower()
	var old_ck: String = str(_clan_of.get(pid, ""))
	if old_ck == ck:
		return
	if old_ck != "":
		_clan_drop(pid)
	if ck != "":
		if not _clan_ix.has(ck):
			_clan_ix[ck] = {}
		(_clan_ix[ck] as Dictionary)[pid] = true
		_clan_of[pid] = ck


func _clan_drop(pid: String) -> void:
	if not _clan_of.has(pid):
		return
	var old_ck: String = str(_clan_of[pid])
	_clan_of.erase(pid)
	if _clan_ix.has(old_ck):
		var bucket: Dictionary = _clan_ix[old_ck]
		bucket.erase(pid)
		if bucket.is_empty():
			_clan_ix.erase(old_ck)

## The tie record between [param a] and [param b], or an empty Dictionary.
## Read-only view of the `tie_key(a, b) -> rid` lookup dictionary (builds lazily on first call).
func tie_pair_view() -> Dictionary:
	if not _tie_on:
		_build_tie_index()
	return _tie_pair

func tie_between(a: String, b: String) -> Dictionary:
	if not _tie_on:
		_build_tie_index()
	var rid: String = str(_tie_pair.get(tie_key(a, b), ""))
	return {} if rid == "" else get_record("ties", rid)

## The hook index: tie records holding sư đồ or đạo lữ.
func hook_ties() -> Array:
	if not _tie_on:
		_build_tie_index()
	return _tie_hook.values()

## Zero-copy view of the internal hook-tie map (`{tie_id: tie_rec}`) for read-only hot passes.
func hook_ties_dict_view() -> Dictionary:
	if not _tie_on:
		_build_tie_index()
	return _tie_hook

## Zero-copy view of the internal per-person hook-tie index (`{pid: {tie_id: tie_rec}}`) for hot passes.
func hook_ties_by_person_view() -> Dictionary:
	if not _tie_on:
		_build_tie_index()
	return _tie_hook_ix

## The pair key of a tie record: the two ids, the lower first.
static func tie_key(a: String, b: String) -> String:
	return (a + "|" + b) if a < b else (b + "|" + a)

## Marks [param pid]'s master and đạo lữ rows for an incremental hook recompute.
func mark_hook_dirty(pid: String) -> void:
	if pid != "":
		_hook_dirty[pid] = true

## Returns people marked since the last call and clears the marks.
func take_hook_dirty() -> Array:
	var out: Array = _hook_dirty.keys()
	_hook_dirty = {}
	return out

static func _is_hook_tie(r: Dictionary) -> bool:
	var pin: Variant = r.get("pin", null)
	return pin is Dictionary and ((pin as Dictionary).has("su_do") or (pin as Dictionary).has("dao_lu"))

func _mark_hook_endpoints(a: String, b: String) -> void:
	if a != "":
		_hook_dirty[a] = true
	if b != "":
		_hook_dirty[b] = true

func _su_do_disciple(record: Dictionary) -> PackedStringArray:
	var pin_v: Variant = record.get("pin", null)
	if not (pin_v is Dictionary) or not (pin_v as Dictionary).has("su_do"):
		return PackedStringArray()
	var mid_s: String = str((pin_v as Dictionary)["su_do"])
	if mid_s == "":
		return PackedStringArray()
	var ta: String = _str_field(record, "a")
	var tb: String = _str_field(record, "b")
	var disc_id: String = tb if ta == mid_s else (ta if tb == mid_s else "")
	return PackedStringArray([mid_s, disc_id]) if disc_id != "" else PackedStringArray()

func _track_tie_delta(rid: String, removed: bool) -> void:
	if _ties_delta_full:
		return
	if _ties_dirty_rids.size() + _ties_removed_rids.size() >= 4096:
		_ties_delta_full = true
		_ties_dirty_rids.clear()
		_ties_removed_rids.clear()
		return
	var add_d: Dictionary = _ties_removed_rids if removed else _ties_dirty_rids
	var del_d: Dictionary = _ties_dirty_rids if removed else _ties_removed_rids
	add_d[rid] = true
	del_d.erase(rid)

func _note_tie_write(rid: String, record: Dictionary) -> void:
	_ties_ver += 1
	_track_tie_delta(rid, false)
	if _ag_native_tie_ready:
		_ag_native_tie_dirty[rid] = true
	if _ag_tie_on:
		_ag_tie_drop(rid)
		_ag_tie_set(rid, record)
	if _ag_coloc_tie_on:
		_ag_coloc_tie_drop(rid)
		_ag_coloc_tie_set(rid, record)
	if _inh_on:
		var sd: PackedStringArray = _su_do_disciple(record)
		if sd.size() == 2:
			var drec: Variant = _tables.people.get(sd[1])
			if drec is Dictionary and bool((drec as Dictionary).get("alive", true)):
				_inh_set_bucket(_inh_by_master, _inh_master_of, _inh_m_pos, sd[1], drec as Dictionary, sd[0])
	if _tie_on:
		_tie_drop(rid, true)
		_tie_set(rid, record, true)
		return
	if _tie_meta.has(rid):
		var prev: Array = _tie_meta[rid]
		if bool(prev[2]):
			_mark_hook_endpoints(str(prev[0]), str(prev[1]))
	else:
		var old: Dictionary = get_record("ties", rid)
		if not old.is_empty() and _is_hook_tie(old):
			_mark_hook_endpoints(_str_field(old, "a"), _str_field(old, "b"))
	var a: String = _str_field(record, "a")
	var b: String = _str_field(record, "b")
	var is_hook: bool = _is_hook_tie(record)
	if is_hook:
		_mark_hook_endpoints(a, b)
	_tie_meta[rid] = [a, b, is_hook]


func _note_tie_remove(rid: String) -> void:
	_ties_ver += 1
	_track_tie_delta(rid, true)
	if _ag_native_tie_ready:
		_ag_native_tie_dirty[rid] = true
	if _ag_tie_on:
		_ag_tie_drop(rid)
	if _ag_coloc_tie_on:
		_ag_coloc_tie_drop(rid)
	if _inh_on:
		var old_tie: Variant = _tables.ties.get(rid)
		if old_tie is Dictionary:
			var sd: PackedStringArray = _su_do_disciple(old_tie as Dictionary)
			if sd.size() == 2 and str(_inh_master_of.get(sd[1], "")) == sd[0]:
				_inh_set_bucket(_inh_by_master, _inh_master_of, _inh_m_pos, sd[1], {}, "")
	if _tie_on:
		_tie_drop(rid, true)
		return
	if _tie_meta.has(rid):
		var prev: Array = _tie_meta[rid]
		if bool(prev[2]):
			_mark_hook_endpoints(str(prev[0]), str(prev[1]))
		_tie_meta.erase(rid)
		return
	var old: Dictionary = get_record("ties", rid)
	if not old.is_empty() and _is_hook_tie(old):
		_mark_hook_endpoints(_str_field(old, "a"), _str_field(old, "b"))

func _build_tie_index() -> void:
	_tie_ix = {}
	_tie_pair = {}
	_tie_hook = {}
	_tie_hook_ix = {}
	_tie_meta = {}
	for key in _tables.ties:
		var r: Variant = _tables.ties[key]
		if r is Dictionary:
			_tie_set(str(key), r as Dictionary, false)
	_tie_on = true

func _tie_set(rid: String, r: Dictionary, mark_dirty: bool = true) -> void:
	var a: String = _str_field(r, "a")
	var b: String = _str_field(r, "b")
	for pid in [a, b]:
		if pid == "":
			continue
		if not _tie_ix.has(pid):
			_tie_ix[pid] = {}
		_tie_ix[pid][rid] = true
	if a != "" or b != "":
		_tie_pair[tie_key(a, b)] = rid
	var is_hook: bool = _is_hook_tie(r)
	if is_hook:
		_tie_hook[rid] = r
		if a != "":
			var ba: Variant = _tie_hook_ix.get(a, null)
			if ba == null:
				_tie_hook_ix[a] = {rid: r}
			else:
				(ba as Dictionary)[rid] = r
		if b != "" and b != a:
			var bb: Variant = _tie_hook_ix.get(b, null)
			if bb == null:
				_tie_hook_ix[b] = {rid: r}
			else:
				(bb as Dictionary)[rid] = r
		if mark_dirty:
			_mark_hook_endpoints(a, b)
	_tie_meta[rid] = [a, b, is_hook]

func _tie_drop(rid: String, mark_dirty: bool = true) -> void:
	var oa: String = ""
	var ob: String = ""
	var was_hook: bool = false
	if _tie_meta.has(rid):
		var prev: Array = _tie_meta[rid]
		oa = str(prev[0])
		ob = str(prev[1])
		was_hook = bool(prev[2])
		_tie_meta.erase(rid)
	else:
		var old: Dictionary = get_record("ties", rid)
		if old.is_empty():
			return
		oa = _str_field(old, "a")
		ob = _str_field(old, "b")
		was_hook = _tie_hook.has(rid)
	for pid in [oa, ob]:
		if pid != "" and _tie_ix.has(pid):
			_tie_ix[pid].erase(rid)
			if Dictionary(_tie_ix[pid]).is_empty():
				_tie_ix.erase(pid)
	if was_hook:
		if oa != "" and _tie_hook_ix.has(oa):
			var ha: Dictionary = _tie_hook_ix[oa] as Dictionary
			ha.erase(rid)
			if ha.is_empty():
				_tie_hook_ix.erase(oa)
		if ob != "" and ob != oa and _tie_hook_ix.has(ob):
			var hb: Dictionary = _tie_hook_ix[ob] as Dictionary
			hb.erase(rid)
			if hb.is_empty():
				_tie_hook_ix.erase(ob)
	if oa != "" or ob != "":
		var pk: String = tie_key(oa, ob)
		if str(_tie_pair.get(pk, "")) == rid:
			_tie_pair.erase(pk)
	if was_hook and mark_dirty:
		_mark_hook_endpoints(oa, ob)
	_tie_hook.erase(rid)

# --- Incremental Agency Tie Index & Agency SoA (Phase 3 Story 3.3b) ---------------

## Ensures the incremental Agency Tie Index is built (O(T) once, then O(1) on tie write/remove).
func ensure_agency_tie_index() -> void:
	if _ag_tie_on:
		return
	_ag_tie_meta = {}
	_ag_tie_counts = {}
	_ag_strong_static = {}
	_ag_static_mask = {}
	_ag_feud_pids = {}
	_ag_feud_pair_set = {}
	_ag_feud_pair_counts = {}
	_ag_hostile_soft = {}
	_ag_hostile_soft_fast = {}
	_ag_hsoft_cache_season = -1
	_ag_hsoft_cache_ver = -1
	var ties_tbl: Dictionary = _tables.ties
	for raw_rid in ties_tbl:
		var r: Variant = ties_tbl[raw_rid]
		if r is Dictionary:
			_ag_tie_set(raw_rid if raw_rid is String else str(raw_rid), r as Dictionary)
	_ag_tie_on = true
	_ag_slot_tie_static_on = false

## Returns a slot-indexed `PackedByteArray` of static tie flags maintained O(1) on tie writes:
##   b0 (1) = feud, b2 (4) = dao_lu, b3 (8) = bond, b4 (16) = strong_static, b5 (32) = feud_dict.
func ensure_agency_slot_tie_static_mask() -> PackedByteArray:
	ensure_agency_tie_index()
	ensure_person_slots()
	var n_slots: int = _slot_recs.size()
	if _ag_slot_tie_static_on and _ag_slot_tie_static_mask.size() == n_slots:
		return _ag_slot_tie_static_mask
	var arr := PackedByteArray()
	arr.resize(n_slots)
	arr.fill(0)
	var pslot: Dictionary = _person_slot
	for pid in _ag_tie_counts:
		var sl_v: Variant = pslot.get(pid, null)
		if sl_v == null:
			continue
		var sl: int = int(sl_v)
		if sl >= 0 and sl < n_slots:
			var cnts: Array = _ag_tie_counts[pid] as Array
			arr[sl] = (
				(1 if int(cnts[0]) > 0 else 0)
				| (4 if int(cnts[1]) > 0 else 0)
				| (8 if int(cnts[2]) > 0 else 0)
				| (16 if int(cnts[3]) > 0 else 0)
				| (32 if int(cnts[4]) > 0 else 0)
			)
	_ag_slot_tie_static_mask = arr
	_ag_slot_tie_static_on = true
	return _ag_slot_tie_static_mask


func _ag_compute_slot_tie_mask_for_pid(pid: String) -> int:
	var cnts_v: Variant = _ag_tie_counts.get(pid, null)
	if cnts_v == null:
		return 0
	var cnts: Array = cnts_v as Array
	return (
		(1 if int(cnts[0]) > 0 else 0)
		| (4 if int(cnts[1]) > 0 else 0)
		| (8 if int(cnts[2]) > 0 else 0)
		| (16 if int(cnts[3]) > 0 else 0)
		| (32 if int(cnts[4]) > 0 else 0)
	)


## Monotonic revision counter bumped on every write or removal in the `ties` table.
func ties_version() -> int:
	return _ties_ver

## Returns and clears pending tie RID deltas (`{full, dirty, removed}`) since the last call.
func consume_ties_cause_delta() -> Dictionary:
	var dirty: PackedStringArray = PackedStringArray() if _ties_dirty_rids.is_empty() else PackedStringArray(_ties_dirty_rids.keys())
	var removed: PackedStringArray = PackedStringArray() if _ties_removed_rids.is_empty() else PackedStringArray(_ties_removed_rids.keys())
	var out: Dictionary = {"full": _ties_delta_full, "dirty": dirty, "removed": removed}
	_ties_delta_full = false
	_ties_dirty_rids.clear()
	_ties_removed_rids.clear()
	return out

## Returns slot indices of all living endpoints of currently active (non-decayed) `rival` / `enmity`
## soft ties at [param abs_season] without allocating or duplicating any Dictionaries.
func collect_live_hostile_soft_slots(
	abs_season: int, rate_rival: int, rate_enmity: int, has_tie_rates: bool
) -> PackedInt32Array:
	ensure_agency_tie_index()
	if _ag_hostile_soft_fast.is_empty():
		return PackedInt32Array()
	if _ag_hsoft_cache_season == abs_season and _ag_hsoft_cache_ver == _ties_ver:
		return _ag_hsoft_cache_slots
	ensure_person_slots()
	var pslot: Dictionary = _person_slot
	var out := PackedInt32Array()
	out.resize(_ag_hostile_soft_fast.size() * 2)
	var k: int = 0
	for raw_e in _ag_hostile_soft_fast.values():
		var e: Array = raw_e as Array
		var kind_c: int = int(e[2])
		var live: bool = false
		if kind_c == 1:
			var s_cur: int = int(e[3])
			if has_tie_rates:
				s_cur -= rate_rival * maxi(0, abs_season - int(e[4]))
			live = s_cur > 0
		elif kind_c == 2:
			var n_e: int = e.size()
			var ei: int = 3
			while ei + 1 < n_e:
				var s_dir: int = int(e[ei])
				if has_tie_rates:
					s_dir -= rate_enmity * maxi(0, abs_season - int(e[ei + 1]))
				if s_dir > 0:
					live = true
					break
				ei += 2
		if not live:
			continue
		var sa_v: Variant = pslot.get(e[0], null)
		if sa_v != null:
			out[k] = int(sa_v)
			k += 1
		var sb_v: Variant = pslot.get(e[1], null)
		if sb_v != null:
			out[k] = int(sb_v)
			k += 1
	if k != out.size():
		out.resize(k)
	_ag_hsoft_cache_season = abs_season
	_ag_hsoft_cache_ver = _ties_ver
	_ag_hsoft_cache_slots = out
	return out

## Read-only view of the incremental Agency Tie Index (caller must call [method ensure_agency_tie_index]).
func agency_tie_index_view() -> Dictionary:
	return {
		"strong_static": _ag_strong_static,
		"static_mask": _ag_static_mask,
		"feud_pids": _ag_feud_pids,
		"feud_pair_set": _ag_feud_pair_set,
		"hostile_soft": _ag_hostile_soft,
	}

## Ensures compact slot-indexed co-location tie arrays are built (O(T) once, O(1) on write/remove).
func ensure_agency_coloc_tie_arrays() -> Dictionary:
	ensure_person_slots()
	if not _ag_coloc_tie_on:
		_ag_coloc_tie_a = PackedInt32Array()
		_ag_coloc_tie_b = PackedInt32Array()
		_ag_coloc_tie_hook = PackedByteArray()
		_ag_coloc_tie_feud = PackedByteArray()
		_ag_coloc_tie_rids = []
		_ag_coloc_tie_pos = {}
		var ties_tbl: Dictionary = _tables.ties
		for raw_rid in ties_tbl:
			var r: Variant = ties_tbl[raw_rid]
			if r is Dictionary:
				_ag_coloc_tie_set(raw_rid if raw_rid is String else str(raw_rid), r as Dictionary)
		_ag_coloc_tie_on = true
	return {
		"a_slot": _ag_coloc_tie_a,
		"b_slot": _ag_coloc_tie_b,
		"hook_code": _ag_coloc_tie_hook,
		"is_feud": _ag_coloc_tie_feud,
	}

static func _ag_tie_coloc_hook_code(t: Dictionary) -> int:
	var feud_v: Variant = t.get("feud", null)
	if feud_v is Dictionary and not (feud_v as Dictionary).is_empty():
		return 1
	var soft_v: Variant = t.get("soft", null)
	if soft_v is Dictionary:
		var sk: Variant = (soft_v as Dictionary).get("kind", "")
		if sk == "enmity" or sk == "rival":
			return 5
		if sk == "friend":
			return 3
	var pin_v: Variant = t.get("pin", null)
	if pin_v is Dictionary:
		var pin: Dictionary = pin_v as Dictionary
		if pin.has("dao_lu"):
			return 2
		if pin.has("ket_nghia") or pin.has("su_do"):
			return 3
	return 0


func _ag_coloc_tie_set(rid: String, t: Dictionary) -> void:
	var hk: int = _ag_tie_coloc_hook_code(t)
	var feud_v: Variant = t.get("feud", null)
	var is_feud_dict: int = 1 if (feud_v is Dictionary and not (feud_v as Dictionary).is_empty()) else 0
	if hk == 0 and is_feud_dict == 0:
		return
	var a_v: Variant = t.get("a", "")
	var b_v: Variant = t.get("b", "")
	var a_id: String = a_v as String if a_v is String else str(a_v).strip_edges()
	var b_id: String = b_v as String if b_v is String else str(b_v).strip_edges()
	if a_id == "" or b_id == "" or a_id == b_id:
		return
	var sa_v: Variant = _person_slot.get(a_id)
	var sb_v: Variant = _person_slot.get(b_id)
	if sa_v == null or sb_v == null:
		return
	var pos: int = _ag_coloc_tie_rids.size()
	_ag_coloc_tie_pos[rid] = pos
	_ag_coloc_tie_rids.append(rid)
	_ag_coloc_tie_a.append(int(sa_v))
	_ag_coloc_tie_b.append(int(sb_v))
	_ag_coloc_tie_hook.append(hk)
	_ag_coloc_tie_feud.append(is_feud_dict)


func _ag_coloc_tie_drop(rid: String) -> void:
	var pos_v: Variant = _ag_coloc_tie_pos.get(rid, null)
	if pos_v == null:
		return
	var pos: int = int(pos_v)
	_ag_coloc_tie_pos.erase(rid)
	var last: int = _ag_coloc_tie_rids.size() - 1
	if pos < 0 or pos > last:
		return
	if pos != last:
		var moved_rid: String = _ag_coloc_tie_rids[last]
		_ag_coloc_tie_rids[pos] = moved_rid
		_ag_coloc_tie_a[pos] = _ag_coloc_tie_a[last]
		_ag_coloc_tie_b[pos] = _ag_coloc_tie_b[last]
		_ag_coloc_tie_hook[pos] = _ag_coloc_tie_hook[last]
		_ag_coloc_tie_feud[pos] = _ag_coloc_tie_feud[last]
		_ag_coloc_tie_pos[moved_rid] = pos
	_ag_coloc_tie_rids.pop_back()
	_ag_coloc_tie_a.resize(last)
	_ag_coloc_tie_b.resize(last)
	_ag_coloc_tie_hook.resize(last)
	_ag_coloc_tie_feud.resize(last)


func _ag_tie_apply_person_delta(
	pid: String, d_feud: int, d_dao_lu: int, d_bond: int, d_strong: int, d_feud_dict: int
) -> void:
	var cnts_v: Variant = _ag_tie_counts.get(pid, null)
	var cnts: Array
	if cnts_v == null:
		if d_feud <= 0 and d_dao_lu <= 0 and d_bond <= 0 and d_strong <= 0 and d_feud_dict <= 0:
			return
		cnts = [0, 0, 0, 0, 0]
		_ag_tie_counts[pid] = cnts
	else:
		cnts = cnts_v as Array
	var c0: int = maxi(0, int(cnts[0]) + d_feud)
	var c1: int = maxi(0, int(cnts[1]) + d_dao_lu)
	var c2: int = maxi(0, int(cnts[2]) + d_bond)
	var c3: int = maxi(0, int(cnts[3]) + d_strong)
	var c4: int = maxi(0, int(cnts[4]) + d_feud_dict)
	if c0 == 0 and c1 == 0 and c2 == 0 and c3 == 0 and c4 == 0:
		_ag_tie_counts.erase(pid)
		_ag_strong_static.erase(pid)
		_ag_static_mask.erase(pid)
		_ag_feud_pids.erase(pid)
		if _ag_slot_tie_static_on:
			var sl0_v: Variant = _person_slot.get(pid, null)
			if sl0_v != null:
				var sl0: int = int(sl0_v)
				if sl0 >= 0 and sl0 < _ag_slot_tie_static_mask.size():
					_ag_slot_tie_static_mask[sl0] = 0
		return
	cnts[0] = c0
	cnts[1] = c1
	cnts[2] = c2
	cnts[3] = c3
	cnts[4] = c4
	if c3 > 0:
		_ag_strong_static[pid] = true
	else:
		_ag_strong_static.erase(pid)
	var m: int = (1 if c0 > 0 else 0) | (4 if c1 > 0 else 0) | (8 if c2 > 0 else 0)
	if m != 0:
		_ag_static_mask[pid] = m
	else:
		_ag_static_mask.erase(pid)
	if c4 > 0:
		_ag_feud_pids[pid] = true
	else:
		_ag_feud_pids.erase(pid)
	if _ag_slot_tie_static_on:
		var sl1_v: Variant = _person_slot.get(pid, null)
		if sl1_v != null:
			var sl1: int = int(sl1_v)
			if sl1 >= 0 and sl1 < _ag_slot_tie_static_mask.size():
				_ag_slot_tie_static_mask[sl1] = m | (16 if c3 > 0 else 0) | (32 if c4 > 0 else 0)


func _ag_tie_set(rid: String, t: Dictionary) -> void:
	var a_v: Variant = t.get("a", "")
	var b_v: Variant = t.get("b", "")
	var a_id: String = a_v as String if a_v is String else str(a_v).strip_edges()
	var b_id: String = b_v as String if b_v is String else str(b_v).strip_edges()
	if a_id == "" or b_id == "":
		return
	var has_dao_lu: bool = false
	var has_ket_nghia: bool = false
	var has_su_do: bool = false
	var has_companion: bool = false
	var pin_v: Variant = t.get("pin", null)
	if pin_v is Dictionary and not (pin_v as Dictionary).is_empty():
		var pin: Dictionary = pin_v as Dictionary
		has_dao_lu = pin.get("dao_lu") == true
		has_ket_nghia = pin.get("ket_nghia") == true
		if pin.has("su_do"):
			var sd_v: Variant = pin["su_do"]
			has_su_do = (sd_v is String and (sd_v as String) != "") or (sd_v != null and str(sd_v).strip_edges() != "")
		has_companion = pin.get("companion") == true
	var feud_v: Variant = t.get("feud", null)
	var has_feud_dict: bool = feud_v is Dictionary and not (feud_v as Dictionary).is_empty()
	var has_feud: bool = has_feud_dict or (feud_v is bool and bool(feud_v))
	var soft_code: int = 0
	var soft_v: Variant = t.get("soft", null)
	if soft_v is Dictionary and not (soft_v as Dictionary).is_empty():
		var sk_v: Variant = (soft_v as Dictionary).get("kind", "")
		if sk_v == "rival":
			soft_code = 1
		elif sk_v == "enmity":
			soft_code = 2

	var d_feud: int = 1 if has_feud else 0
	var d_dao_lu: int = 1 if has_dao_lu else 0
	var d_bond: int = 1 if (has_ket_nghia or has_su_do or has_companion) else 0
	var d_strong: int = 1 if (has_dao_lu or has_ket_nghia or has_su_do or has_feud) else 0
	var d_fdict: int = 1 if (has_feud_dict and a_id != b_id) else 0

	if d_feud != 0 or d_dao_lu != 0 or d_bond != 0 or d_strong != 0 or d_fdict != 0 or soft_code != 0:
		_ag_tie_meta[rid] = [a_id, b_id, d_feud, d_dao_lu, d_bond, d_strong, d_fdict, soft_code]
		if d_feud != 0 or d_dao_lu != 0 or d_bond != 0 or d_strong != 0 or d_fdict != 0:
			_ag_tie_apply_person_delta(a_id, d_feud, d_dao_lu, d_bond, d_strong, d_fdict)
			if b_id != a_id:
				_ag_tie_apply_person_delta(b_id, d_feud, d_dao_lu, d_bond, d_strong, d_fdict)
		if d_fdict != 0:
			var pk: String = tie_key(a_id, b_id)
			var pc: int = int(_ag_feud_pair_counts.get(pk, 0)) + 1
			_ag_feud_pair_counts[pk] = pc
			_ag_feud_pair_set[pk] = true
		if soft_code != 0:
			_ag_hostile_soft[rid] = t
			var soft_d: Dictionary = soft_v as Dictionary
			if soft_code == 1:
				_ag_hostile_soft_fast[rid] = [a_id, b_id, 1, int(soft_d.get("s", 0)), int(soft_d.get("set", 0))]
			else:
				var ent: Array = [a_id, b_id, 2]
				var dir_v2: Variant = soft_d.get("dir", null)
				if dir_v2 is Dictionary:
					for raw_p2 in (dir_v2 as Dictionary).values():
						if raw_p2 is Dictionary and not (raw_p2 as Dictionary).is_empty():
							var pd2: Dictionary = raw_p2 as Dictionary
							ent.append(int(pd2.get("s", 0)))
							ent.append(int(pd2.get("set", 0)))
				else:
					ent.append(int(soft_d.get("s", 0)))
					ent.append(int(soft_d.get("set", 0)))
				_ag_hostile_soft_fast[rid] = ent


func _ag_tie_drop(rid: String) -> void:
	var meta_v: Variant = _ag_tie_meta.get(rid, null)
	if meta_v == null:
		return
	var m: Array = meta_v as Array
	_ag_tie_meta.erase(rid)
	var a_id: String = m[0] as String
	var b_id: String = m[1] as String
	var d_feud: int = int(m[2])
	var d_dao_lu: int = int(m[3])
	var d_bond: int = int(m[4])
	var d_strong: int = int(m[5])
	var d_fdict: int = int(m[6])
	var soft_code: int = int(m[7])
	if d_feud != 0 or d_dao_lu != 0 or d_bond != 0 or d_strong != 0 or d_fdict != 0:
		_ag_tie_apply_person_delta(a_id, -d_feud, -d_dao_lu, -d_bond, -d_strong, -d_fdict)
		if b_id != a_id:
			_ag_tie_apply_person_delta(b_id, -d_feud, -d_dao_lu, -d_bond, -d_strong, -d_fdict)
	if d_fdict != 0:
		var pk: String = tie_key(a_id, b_id)
		var pc: int = int(_ag_feud_pair_counts.get(pk, 0)) - 1
		if pc <= 0:
			_ag_feud_pair_counts.erase(pk)
			_ag_feud_pair_set.erase(pk)
		else:
			_ag_feud_pair_counts[pk] = pc
	if soft_code != 0:
		_ag_hostile_soft.erase(rid)
		_ag_hostile_soft_fast.erase(rid)


static func _ag_norm_coloc_hook_code(raw_hook: String, goal_id: String) -> int:
	var src: String = raw_hook if raw_hook != "" else goal_id
	if src == "":
		return 0
	var fast_v: Variant = _AG_COLOC_HOOK_CODES.get(src, null)
	if fast_v != null:
		return int(fast_v)
	var k: String = src.strip_edges().to_lower()
	if k == "" and goal_id != "":
		k = goal_id.strip_edges().to_lower()
	var mapped_v: Variant = _AG_COLOC_HOOK_CODES.get(k, null)
	if mapped_v != null:
		return int(mapped_v)
	return 255


func _append_ag_slot(nsl: int, pid: String) -> void:
	if _ag_phase_prefix_hash < 0:
		_ag_phase_prefix_hash = RngUtils.stable_hash("agency_phase:")
	var ph: int = int(RngUtils.stable_hash_continue(_ag_phase_prefix_hash, pid) & 0x7fffffff)
	_ag_phase_id.append(ph)
	var pb: PackedByteArray = pid.to_utf8_buffer()
	_ag_pid_bytes.append_array(pb)
	_ag_pid_offsets.append(_ag_pid_bytes.size())
	_ag_person_flags.append(0)
	_ag_attitude.append(0)
	_ag_cast_key_idx.append(-1)
	_ag_agent_flags.append(0)
	_ag_tier.append(2)
	_ag_sticky_tier.append(2)
	_ag_promoted_season.append(-1)
	_ag_last_notable.append(-1)
	_ag_amb_expires.append(-1)
	_ag_resident_hook.append(0)
	var old_na: int = _ag_trait_sums.size()
	_ag_trait_sums.resize(old_na + _ag_n_ambs)
	_ag_cd_until.resize(old_na + _ag_n_ambs)
	for g in _ag_n_ambs:
		_ag_trait_sums[old_na + g] = 0.0
		_ag_cd_until[old_na + g] = -1
	_ag_dirty.append(1)
	_ag_dirty_queue.append(nsl)
	_ag_pid_lex_n = -1


func _sync_ag_agent_slot(sl: int, agent_v: Variant) -> void:
	if not _ag_soa_ready or sl < 0 or sl >= _ag_agent_flags.size():
		return
	var base_g: int = sl * _ag_n_ambs
	if not (agent_v is Dictionary):
		_ag_agent_flags[sl] = 0
		_ag_tier[sl] = 2
		_ag_sticky_tier[sl] = 2
		_ag_promoted_season[sl] = -1
		_ag_last_notable[sl] = -1
		_ag_amb_expires[sl] = -1
		_ag_resident_hook[sl] = 0
		return
	var ad: Dictionary = agent_v as Dictionary
	var af: int = AG_AF_HAS_AGENT
	if ad.has("arc_id"):
		var aid_v: Variant = ad["arc_id"]
		if (aid_v is String and (aid_v as String) != "") or (aid_v != null and str(aid_v).strip_edges() != ""):
			af |= AG_AF_HAS_ARC_ID
	var tr_v: Variant = ad.get("travel", null)
	if tr_v is Dictionary and not (tr_v as Dictionary).is_empty():
		af |= AG_AF_HAS_TRAVEL
	var t_val: int = clampi(int(ad["tier"]), 0, 2) if ad.has("tier") else 2
	var st_val: int = clampi(int(ad["sticky_tier"]), 0, 2) if ad.has("sticky_tier") else 2
	_ag_tier[sl] = t_val
	_ag_sticky_tier[sl] = st_val
	_ag_promoted_season[sl] = int(ad["promoted_season"]) if ad.has("promoted_season") else -1
	_ag_last_notable[sl] = int(ad["last_notable_season"]) if ad.has("last_notable_season") else -1

	var amb_exp: int = -1
	var res_hk: int = 0
	var direct_hk_v: Variant = ad.get("hook_kind", null)
	if direct_hk_v is String and (direct_hk_v as String) != "":
		res_hk = _ag_norm_coloc_hook_code(direct_hk_v as String, "")
	var ambs_v: Variant = ad.get("ambitions", null)
	if ambs_v is Array and not (ambs_v as Array).is_empty():
		var first_v: Variant = (ambs_v as Array)[0]
		if first_v is Dictionary:
			var fd: Dictionary = first_v as Dictionary
			var gid: String = str(fd.get("id", "")).strip_edges()
			if gid != "" and gid != "cultivate_diligently":
				var exp_s: int = int(fd.get("expires_season", -1))
				if exp_s >= 0:
					amb_exp = exp_s
					af |= AG_AF_HAS_AMBITION
				else:
					var started_s: int = int(fd.get("started_season", -1))
					if started_s >= 0:
						var gidx_v: Variant = _ag_amb_id_to_idx.get(gid, null)
						var ttl: int = _ag_amb_ttls[int(gidx_v)] if gidx_v != null else 8
						amb_exp = started_s + ttl
						af |= AG_AF_HAS_AMBITION
			if res_hk == 0:
				var hk_v: Variant = fd.get("hook_kind", "")
				var hk_s: String = hk_v as String if hk_v is String else str(hk_v)
				if hk_s != "":
					res_hk = _ag_norm_coloc_hook_code(hk_s, "")
				else:
					var id_v: Variant = fd.get("id", fd.get("goal_id", ""))
					res_hk = _ag_norm_coloc_hook_code("", id_v as String if id_v is String else str(id_v))
		elif res_hk == 0 and first_v is String:
			res_hk = _ag_norm_coloc_hook_code("", first_v as String)
	_ag_amb_expires[sl] = amb_exp
	_ag_resident_hook[sl] = res_hk

	var cds_v: Variant = ad.get("goal_cooldowns", null)
	if cds_v is Dictionary and not (cds_v as Dictionary).is_empty():
		af |= AG_AF_HAS_COOLDOWNS
		for g in _ag_n_ambs:
			_ag_cd_until[base_g + g] = -1
		var cds: Dictionary = cds_v as Dictionary
		for ck in cds:
			var gidx_v: Variant = _ag_amb_id_to_idx.get(ck, null)
			if gidx_v != null:
				_ag_cd_until[base_g + int(gidx_v)] = int(cds[ck])
	var vcyc_v: Variant = ad.get("visited_cycle_ids", null)
	if (vcyc_v is Array and not (vcyc_v as Array).is_empty()) or (vcyc_v is Dictionary and not (vcyc_v as Dictionary).is_empty()):
		af |= AG_AF_HAS_VISITED
	_ag_agent_flags[sl] = af


func _fill_ag_mem_bias_slot(sl: int, p: Dictionary, dst: PackedFloat64Array) -> void:
	var base_m: int = sl * AG_GK_COUNT
	for k in AG_GK_COUNT:
		dst[base_m + k] = 0.0
	if p.is_empty() or not p.has("memories"):
		return
	var mems_v: Variant = p["memories"]
	if not (mems_v is Array):
		return
	var mems: Array = mems_v as Array
	if mems.is_empty():
		return
	var any_hit: bool = false
	for raw_m in mems:
		if not (raw_m is Dictionary):
			continue
		var mk_v: Variant = (raw_m as Dictionary).get("kind", null)
		if mk_v is String:
			var pairs_v: Variant = _AG_MEM_KIND_WEIGHTS.get(mk_v, null)
			if pairs_v is Array:
				any_hit = true
				for pair in pairs_v as Array:
					var gk_i: int = int(pair[0])
					dst[base_m + gk_i] += float(pair[1])
	if any_hit:
		for k in range(1, AG_GK_COUNT):
			dst[base_m + k] = clampf(dst[base_m + k], _AG_MEM_BIAS_MIN, _AG_MEM_BIAS_MAX)


func _sync_ag_person_slot(sl: int) -> void:
	var rec_v: Variant = _slot_recs[sl]
	var base_g: int = sl * _ag_n_ambs
	if not (rec_v is Dictionary) or (rec_v as Dictionary).is_empty():
		_ag_person_flags[sl] = 0
		_ag_attitude[sl] = 0
		_ag_cast_key_idx[sl] = -1
		_sync_ag_agent_slot(sl, null)
		for g in _ag_n_ambs:
			_ag_trait_sums[base_g + g] = 0.0
		if _ag_mem_bias.size() >= (sl + 1) * AG_GK_COUNT:
			var base_m0: int = sl * AG_GK_COUNT
			for k in AG_GK_COUNT:
				_ag_mem_bias[base_m0 + k] = 0.0
		return
	var p: Dictionary = rec_v as Dictionary
	var pf: int = 0
	if p.get("prior_player") == true:
		pf |= AG_PF_PRIOR_PLAYER
	if p.get("evergreen_prodigy") == true:
		pf |= AG_PF_EVERGREEN_PRODIGY
	var ck_idx: int = -1
	var ck_v: Variant = p.get("cast_key", "")
	var ck_s: String = ck_v as String if ck_v is String else str(ck_v).strip_edges()
	if ck_s != "":
		pf |= AG_PF_HAS_CAST_KEY
		var cki_v: Variant = _ag_cast_key_map.get(ck_s, null)
		if cki_v == null:
			ck_idx = _ag_cast_key_map.size()
			_ag_cast_key_map[ck_s] = ck_idx
		else:
			ck_idx = int(cki_v)
	_ag_cast_key_idx[sl] = ck_idx

	var sr_v: Variant = p.get("sect_rank", "")
	if sr_v is String:
		var sr_raw: String = sr_v as String
		if sr_raw != "":
			if sr_raw == "tong_chu":
				pf |= AG_PF_IS_RAW_TONG_CHU
			if _AG_RAW_SENIOR_RANKS.has(sr_raw):
				pf |= AG_PF_IS_RAW_SENIOR_RANK
			var norm_r: String = str(_ag_rank_aliases.get(sr_raw, sr_raw))
			if norm_r == "tong_chu":
				pf |= AG_PF_IS_TONG_CHU
			if _ag_senior_ranks.has(norm_r) or _ag_senior_ranks.has(sr_raw):
				pf |= AG_PF_IS_SENIOR_RANK
	elif sr_v != null:
		var sr_clean: String = str(sr_v).strip_edges().to_lower()
		if sr_clean != "":
			if sr_clean == "tong_chu":
				pf |= AG_PF_IS_RAW_TONG_CHU
			if _AG_RAW_SENIOR_RANKS.has(sr_clean):
				pf |= AG_PF_IS_RAW_SENIOR_RANK
			var norm_r2: String = str(_ag_rank_aliases.get(sr_clean, sr_clean))
			if norm_r2 == "tong_chu":
				pf |= AG_PF_IS_TONG_CHU
			if _ag_senior_ranks.has(norm_r2) or _ag_senior_ranks.has(sr_clean):
				pf |= AG_PF_IS_SENIOR_RANK

	if (p.has("has_feud") and bool(p["has_feud"])) or (p.has("feud_count") and int(p["feud_count"]) > 0):
		pf |= AG_PF_HAS_FEUD_FIELD
	if p.has("rival_id"):
		var rv_id: Variant = p["rival_id"]
		if (rv_id is String and (rv_id as String) != "") or (rv_id != null and str(rv_id).strip_edges() != ""):
			pf |= AG_PF_HAS_RIVAL_FIELD
	if (p.has("injured_seasons") and int(p["injured_seasons"]) > 0) or (p.has("injured_this_season") and bool(p["injured_this_season"])):
		pf |= AG_PF_INJURED
	if (p.has("bottleneck") and bool(p["bottleneck"])) or (p.has("qi_progress") and float(p["qi_progress"]) >= 0.85):
		pf |= AG_PF_IS_BOTTLENECK
	var no_master: bool = not p.has("master_id") or str(p["master_id"]) == ""
	var no_partner: bool = (
		(not p.has("dao_lu_id") or str(p["dao_lu_id"]) == "")
		and (not p.has("marital_status") or str(p["marital_status"]) != "married")
	)
	if no_master or no_partner:
		pf |= AG_PF_NO_MASTER_OR_PARTNER
	if p.has("linh_thach") and float(p["linh_thach"]) >= 200.0:
		pf |= AG_PF_LINH_THACH_200

	_ag_person_flags[sl] = pf
	_ag_attitude[sl] = int(p["attitude"]) if p.has("attitude") else 0

	# Precompute Formula B trait weight sums for all n_ambs goals using O(1) `_ag_trait_vec` LUT.
	var n_ambs_s: int = _ag_n_ambs
	for g in n_ambs_s:
		_ag_trait_sums[base_g + g] = 0.0
	var nt_v: Variant = p.get("npc_traits", null)
	if nt_v is Dictionary and not (nt_v as Dictionary).is_empty():
		var tvec_lut: Dictionary = _ag_trait_vec
		var nt_d: Dictionary = nt_v as Dictionary
		for cat_k in nt_d:
			var raw_list: Variant = nt_d[cat_k]
			if raw_list is Array:
				for raw_t in raw_list as Array:
					var tid_s: String = ""
					if raw_t is String:
						tid_s = raw_t as String
					elif raw_t is Dictionary:
						var id_v: Variant = (raw_t as Dictionary).get("id", "")
						if id_v is String:
							tid_s = id_v as String
						elif id_v != null:
							tid_s = str(id_v).strip_edges()
					if tid_s != "":
						var vec_v: Variant = tvec_lut.get(tid_s, null)
						if vec_v != null:
							var vec: PackedFloat64Array = vec_v as PackedFloat64Array
							for g in n_ambs_s:
								_ag_trait_sums[base_g + g] += vec[g]
	elif nt_v is Array and not (nt_v as Array).is_empty():
		var tvec_lut2: Dictionary = _ag_trait_vec
		for raw_t in nt_v as Array:
			var tid_s2: String = ""
			if raw_t is String:
				tid_s2 = raw_t as String
			elif raw_t is Dictionary:
				var id_v2: Variant = (raw_t as Dictionary).get("id", "")
				if id_v2 is String:
					tid_s2 = id_v2 as String
				elif id_v2 != null:
					tid_s2 = str(id_v2).strip_edges()
			if tid_s2 != "":
				var vec_v2: Variant = tvec_lut2.get(tid_s2, null)
				if vec_v2 != null:
					var vec2: PackedFloat64Array = vec_v2 as PackedFloat64Array
					for g in n_ambs_s:
						_ag_trait_sums[base_g + g] += vec2[g]

	if _ag_mem_bias.size() >= (sl + 1) * AG_GK_COUNT:
		_fill_ag_mem_bias_slot(sl, p, _ag_mem_bias)
	_sync_ag_agent_slot(sl, p.get("agent", null))


## Ensures the lazy Agency SoA and geo lex ranks are synced (O(dirty) on steady-state seasons).
func ensure_agency_soa(
	gd: GameData,
	compiled_ambs: Dictionary,
	senior_rank_set: Dictionary,
	rank_aliases: Dictionary,
	cfg_sig: String
) -> void:
	if _s2_soa_ready and _s2_age.size() == _slot_recs.size() and _s2_last_counts[0] == _tables.places.size() and _s2_last_counts[1] == _tables.sects.size() and _s2_last_counts[2] == _tables.regions.size() and _s2_sects_keys_ver == _sects_keys_ver and _s2_regions_keys_ver == _regions_keys_ver:
		if not _s2_dirty_queue.is_empty():
			_flush_s2_dirty_queue(_s2_player_id, _tables.sects, _tables.people, _person_slot)
		if _living_slots.is_empty() or _living_slots_missing_adds:
			ensure_living_slots()
	else:
		ensure_people_soa({"gd": gd})

	var n_slots: int = _slot_recs.size()
	var ids: Array[String] = compiled_ambs["ids"] as Array[String]
	var n_ambs: int = ids.size()

	# Refresh cached place/sect lex ranks when table counts change.
	_refresh_ag_geo_lex_ranks()

	var need_full: bool = (
		not _ag_soa_ready
		or _ag_cfg_sig != cfg_sig
		or _ag_n_ambs != n_ambs
		or _ag_person_flags.size() != n_slots
		or n_slots < 256
	)
	if need_full:
		_ag_cfg_sig = cfg_sig
		_ag_n_ambs = n_ambs
		_ag_amb_id_to_idx = {}
		for i in n_ambs:
			_ag_amb_id_to_idx[ids[i]] = i
		_ag_amb_ttls = compiled_ambs["ttl_seasons"] as PackedInt32Array
		_ag_trait_weights = compiled_ambs["trait_weights"] as Array
		_ag_trait_vec = {}
		for g in n_ambs:
			var tw_d: Dictionary = _ag_trait_weights[g] as Dictionary
			for raw_tk in tw_d:
				var tk: String = raw_tk if raw_tk is String else str(raw_tk)
				var v_arr: PackedFloat64Array
				if _ag_trait_vec.has(tk):
					v_arr = _ag_trait_vec[tk] as PackedFloat64Array
				else:
					v_arr = PackedFloat64Array()
					v_arr.resize(n_ambs)
					v_arr.fill(0.0)
				v_arr[g] = float(tw_d[raw_tk])
				_ag_trait_vec[tk] = v_arr
		_ag_senior_ranks = senior_rank_set
		_ag_rank_aliases = rank_aliases
		if _ag_phase_prefix_hash < 0:
			_ag_phase_prefix_hash = RngUtils.stable_hash("agency_phase:")

		var pid_tabs: Dictionary = WorldSimBackend.build_pid_tables(_slot_ids, _ag_phase_prefix_hash)
		if not pid_tabs.is_empty():
			_ag_pid_bytes = pid_tabs["pid_bytes"] as PackedByteArray
			_ag_pid_offsets = pid_tabs["pid_offsets"] as PackedInt32Array
			_ag_phase_id = pid_tabs["phase_id"] as PackedInt32Array
			_ag_pid_lex_rank = pid_tabs["lex_rank"] as PackedInt32Array
			_ag_pid_lex_n = n_slots
		else:
			_ag_phase_id.resize(n_slots)
			_ag_pid_offsets.resize(n_slots + 1)
			var pfx: int = _ag_phase_prefix_hash
			var pbytes := PackedByteArray()
			for sl in n_slots:
				var pid: String = _slot_ids[sl]
				_ag_pid_offsets[sl] = pbytes.size()
				if pid != "":
					pbytes.append_array(pid.to_utf8_buffer())
					_ag_phase_id[sl] = int(RngUtils.stable_hash_continue(pfx, pid) & 0x7fffffff)
				else:
					_ag_phase_id[sl] = 0
			_ag_pid_offsets[n_slots] = pbytes.size()
			_ag_pid_bytes = pbytes
			_ag_pid_lex_rank = WorldSimBackend.compute_lex_ranks(_slot_ids)
			_ag_pid_lex_n = n_slots

		_ag_person_flags.resize(n_slots)
		_ag_attitude.resize(n_slots)
		_ag_cast_key_idx.resize(n_slots)
		_ag_cast_key_map = {}
		_ag_agent_flags.resize(n_slots)
		_ag_tier.resize(n_slots)
		_ag_sticky_tier.resize(n_slots)
		_ag_promoted_season.resize(n_slots)
		_ag_last_notable.resize(n_slots)
		_ag_amb_expires.resize(n_slots)
		_ag_resident_hook.resize(n_slots)
		_ag_trait_sums.resize(n_slots * n_ambs)
		_ag_mem_bias.resize(n_slots * AG_GK_COUNT)
		_ag_cd_until.resize(n_slots * n_ambs)
		_ag_cd_until.fill(-1)
		_ag_dirty.resize(n_slots)
		_ag_dirty.fill(0)
		_ag_dirty_queue.resize(0)

		_ag_soa_ready = true
		# Detach PackedArrays to refcount-1 local vars for 3-4x faster initial Season 0 build!
		var p_flags: PackedInt32Array = _ag_person_flags
		_ag_person_flags = PackedInt32Array()
		var p_att: PackedInt32Array = _ag_attitude
		_ag_attitude = PackedInt32Array()
		var p_ck: PackedInt32Array = _ag_cast_key_idx
		_ag_cast_key_idx = PackedInt32Array()
		var a_flags: PackedByteArray = _ag_agent_flags
		_ag_agent_flags = PackedByteArray()
		var a_tier: PackedByteArray = _ag_tier
		_ag_tier = PackedByteArray()
		var a_sticky: PackedByteArray = _ag_sticky_tier
		_ag_sticky_tier = PackedByteArray()
		var a_prom: PackedInt32Array = _ag_promoted_season
		_ag_promoted_season = PackedInt32Array()
		var a_notable: PackedInt32Array = _ag_last_notable
		_ag_last_notable = PackedInt32Array()
		var a_ambexp: PackedInt32Array = _ag_amb_expires
		_ag_amb_expires = PackedInt32Array()
		var a_reshk: PackedByteArray = _ag_resident_hook
		_ag_resident_hook = PackedByteArray()
		var t_sums: PackedFloat64Array = _ag_trait_sums
		_ag_trait_sums = PackedFloat64Array()
		t_sums.fill(0.0)
		var m_bias: PackedFloat64Array = _ag_mem_bias
		_ag_mem_bias = PackedFloat64Array()
		m_bias.fill(0.0)
		a_flags.fill(0)
		a_tier.fill(2)
		a_sticky.fill(2)
		a_prom.fill(-1)
		a_notable.fill(-1)
		a_ambexp.fill(-1)
		a_reshk.fill(0)
		p_flags.fill(0)
		p_att.fill(0)
		p_ck.fill(-1)

		var srecs: Array = _slot_recs
		var ck_map_l: Dictionary = _ag_cast_key_map
		var sr_aliases: Dictionary = _ag_rank_aliases
		var sr_senior: Dictionary = _ag_senior_ranks
		var tvec_lut: Dictionary = _ag_trait_vec
		var has_agent_slots: PackedInt32Array = PackedInt32Array()

		for sl in n_slots:
			var rec_v: Variant = srecs[sl]
			if not (rec_v is Dictionary) or (rec_v as Dictionary).is_empty():
				continue
			var p: Dictionary = rec_v as Dictionary
			var pf: int = 0
			if p.get("prior_player") == true:
				pf |= AG_PF_PRIOR_PLAYER
			if p.get("evergreen_prodigy") == true:
				pf |= AG_PF_EVERGREEN_PRODIGY
			if p.has("cast_key"):
				var ck_v: Variant = p["cast_key"]
				var ck_s: String = ck_v as String if ck_v is String else str(ck_v).strip_edges()
				if ck_s != "":
					pf |= AG_PF_HAS_CAST_KEY
					var cki_v: Variant = ck_map_l.get(ck_s, null)
					if cki_v == null:
						var nci: int = ck_map_l.size()
						ck_map_l[ck_s] = nci
						p_ck[sl] = nci
					else:
						p_ck[sl] = int(cki_v)
			if p.has("sect_rank"):
				var sr_v: Variant = p["sect_rank"]
				var sr_raw: String = sr_v as String if sr_v is String else (str(sr_v).strip_edges().to_lower() if sr_v != null else "")
				if sr_raw != "":
					if sr_raw == "tong_chu":
						pf |= AG_PF_IS_RAW_TONG_CHU
					if _AG_RAW_SENIOR_RANKS.has(sr_raw):
						pf |= AG_PF_IS_RAW_SENIOR_RANK
					var norm_r: String = str(sr_aliases.get(sr_raw, sr_raw))
					if norm_r == "tong_chu":
						pf |= AG_PF_IS_TONG_CHU
					if sr_senior.has(norm_r) or sr_senior.has(sr_raw):
						pf |= AG_PF_IS_SENIOR_RANK
			if (p.has("has_feud") and bool(p["has_feud"])) or (p.has("feud_count") and int(p["feud_count"]) > 0):
				pf |= AG_PF_HAS_FEUD_FIELD
			if p.has("rival_id"):
				var rv_id: Variant = p["rival_id"]
				if (rv_id is String and (rv_id as String) != "") or (rv_id != null and str(rv_id).strip_edges() != ""):
					pf |= AG_PF_HAS_RIVAL_FIELD
			if (p.has("injured_seasons") and int(p["injured_seasons"]) > 0) or (p.has("injured_this_season") and bool(p["injured_this_season"])):
				pf |= AG_PF_INJURED
			if (p.has("bottleneck") and bool(p["bottleneck"])) or (p.has("qi_progress") and float(p["qi_progress"]) >= 0.85):
				pf |= AG_PF_IS_BOTTLENECK
			var no_m: bool = not p.has("master_id") or str(p["master_id"]) == ""
			var no_p: bool = (not p.has("dao_lu_id") or str(p["dao_lu_id"]) == "") and (not p.has("marital_status") or str(p["marital_status"]) != "married")
			if no_m or no_p:
				pf |= AG_PF_NO_MASTER_OR_PARTNER
			if p.has("linh_thach") and float(p["linh_thach"]) >= 200.0:
				pf |= AG_PF_LINH_THACH_200
			p_flags[sl] = pf
			if p.has("attitude"):
				p_att[sl] = int(p["attitude"])
			if p.has("npc_traits"):
				var nt_v: Variant = p["npc_traits"]
				var base_g: int = sl * n_ambs
				if nt_v is Dictionary and not (nt_v as Dictionary).is_empty():
					var nt_d: Dictionary = nt_v as Dictionary
					for cat_k in nt_d:
						var raw_list: Variant = nt_d[cat_k]
						if raw_list is Array:
							for raw_t in raw_list as Array:
								var tid_s: String = raw_t as String if raw_t is String else (str((raw_t as Dictionary).get("id", "")) if raw_t is Dictionary else "")
								if tid_s != "":
									var vec_v: Variant = tvec_lut.get(tid_s, null)
									if vec_v != null:
										var vec: PackedFloat64Array = vec_v as PackedFloat64Array
										for g in n_ambs:
											t_sums[base_g + g] += vec[g]
				elif nt_v is Array and not (nt_v as Array).is_empty():
					for raw_t in nt_v as Array:
						var tid_s2: String = raw_t as String if raw_t is String else (str((raw_t as Dictionary).get("id", "")) if raw_t is Dictionary else "")
						if tid_s2 != "":
							var vec_v2: Variant = tvec_lut.get(tid_s2, null)
							if vec_v2 != null:
								var vec2: PackedFloat64Array = vec_v2 as PackedFloat64Array
								for g in n_ambs:
									t_sums[base_g + g] += vec2[g]
			if p.has("memories"):
				_fill_ag_mem_bias_slot(sl, p, m_bias)
			if p.has("agent"):
				has_agent_slots.append(sl)

		_ag_person_flags = p_flags
		_ag_attitude = p_att
		_ag_cast_key_idx = p_ck
		_ag_agent_flags = a_flags
		_ag_tier = a_tier
		_ag_sticky_tier = a_sticky
		_ag_promoted_season = a_prom
		_ag_last_notable = a_notable
		_ag_amb_expires = a_ambexp
		_ag_resident_hook = a_reshk
		_ag_trait_sums = t_sums
		_ag_mem_bias = m_bias
		for sl_a in has_agent_slots:
			_sync_ag_agent_slot(sl_a, (srecs[sl_a] as Dictionary).get("agent", null))
		return

	# Incremental O(dirty) sync!
	var qn: int = _ag_dirty_queue.size()
	if qn > 0:
		for qi in qn:
			var sl: int = _ag_dirty_queue[qi]
			if sl >= 0 and sl < n_slots:
				_ag_dirty[sl] = 0
				_sync_ag_person_slot(sl)
		_ag_dirty_queue.resize(0)
	if _ag_pid_lex_n != n_slots:
		var fast_lr: PackedInt32Array = WorldSimBackend.compute_lex_ranks_from_bytes(_ag_pid_bytes, _ag_pid_offsets)
		_ag_pid_lex_rank = fast_lr if fast_lr.size() == n_slots else WorldSimBackend.compute_lex_ranks(_slot_ids)
		_ag_pid_lex_n = n_slots


## True when the persistent C++ `AgencyWorldState` is synced for this WorldDB.
func is_agency_native_ready() -> bool: return _ag_native_synced

## Returns and clears pending dirty tie record IDs for native C++ `AgencyWorldState` / `ties_hook_pass_cached`.
func take_ag_native_tie_dirty() -> Dictionary:
	if not _ag_native_tie_ready or _ag_native_tie_dirty.is_empty(): return {}
	var out: Dictionary = _ag_native_tie_dirty
	_ag_native_tie_dirty = {}
	return out
## Restores dirty tie record IDs after a native tie-hook fallback before syncing them.
func restore_ag_native_tie_dirty(rids: Dictionary) -> void:
	for dr in rids: _ag_native_tie_dirty[dr] = true

## Read-only reference to pending native Agency dirty slots (`PackedInt32Array`).
func ag_nat_dirty_queue_view() -> PackedInt32Array:
	return _ag_nat_dirty_queue


## Marks person [param pid]'s cached `linh_thach >= 200` flag dirty in native `AgencyWorldState`.
func mark_ag_purse_dirty(pid: String) -> void:
	if not _ag_native_synced or pid == "" or not _slots_on:
		return
	var sl_v: Variant = _person_slot.get(pid)
	if sl_v != null:
		_ag_purse_dirty_queue.append(int(sl_v))


## Marks every active person slot's cached `linh_thach >= 200` flag dirty in native `AgencyWorldState`
## (used when S7 economy falls back out of the direct native purse-sync path).
func mark_all_ag_purses_dirty() -> void:
	if not _ag_native_synced or not _slots_on:
		return
	var n_slots: int = _slot_recs.size()
	if n_slots <= 0:
		return
	var q := PackedInt32Array()
	q.resize(n_slots)
	for sl in n_slots:
		q[sl] = sl
	_ag_purse_dirty_queue = q


## Returns and clears pending native Agency purse-touched slots (`PackedInt32Array`).
func take_ag_purse_dirty_queue() -> PackedInt32Array:
	if _ag_purse_dirty_queue.is_empty():
		return PackedInt32Array()
	var snap: PackedInt32Array = _ag_purse_dirty_queue
	_ag_purse_dirty_queue = PackedInt32Array()
	return snap


## Read-only reference to `_hook_dirty` (`{pid: true}`, zero allocation).
func hook_dirty_view() -> Dictionary: return _hook_dirty

## Read-only view of `place_idx -> place_id` aligned to `s2_place_to_idx_view()`.
func s2_place_idx_to_id_view() -> PackedStringArray: return _ag_place_idx_to_id


## Applies arrived traveler `(slot, place_idx, reg_idx)` updates back onto `_s2_place_idx` / `_s2_reg_idx`
## after C++ `agency_step_travelers_cached` mutates `location_id` directly on person Dictionaries.
func apply_native_travel_moves(moved_slots: PackedInt32Array, moved_pidx: PackedInt32Array, moved_ridx: PackedInt32Array) -> void:
	if not _s2_soa_ready: return
	var psz: int = _s2_place_idx.size(); var rsz: int = _s2_reg_idx.size()
	for i in moved_slots.size():
		var sl: int = moved_slots[i]
		if sl >= 0 and sl < psz: _s2_place_idx[sl] = moved_pidx[i]
		if sl >= 0 and sl < rsz: _s2_reg_idx[sl] = moved_ridx[i]


func _refresh_ag_geo_lex_ranks() -> void:
	var n_pl: int = _s2_ctx_place_to_idx.size()
	var n_se: int = _s2_ctx_sid_to_idx.size()
	if _ag_geo_lex_counts[0] != n_pl or _ag_geo_lex_counts[1] != n_se or _ag_place_lex_rank.size() != n_pl:
		var p_ids := PackedStringArray()
		p_ids.resize(n_pl)
		for pk in _s2_ctx_place_to_idx:
			var idx: int = int(_s2_ctx_place_to_idx[pk])
			if idx >= 0 and idx < n_pl: p_ids[idx] = pk if pk is String else str(pk)
		_ag_place_idx_to_id = p_ids
		_ag_place_lex_rank = WorldSimBackend.compute_lex_ranks(p_ids)
		var s_ids := PackedStringArray()
		s_ids.resize(n_se)
		for sk in _s2_ctx_sid_to_idx:
			var sidx: int = int(_s2_ctx_sid_to_idx[sk])
			if sidx >= 0 and sidx < n_se: s_ids[sidx] = sk if sk is String else str(sk)
		_ag_sect_lex_rank = WorldSimBackend.compute_lex_ranks(s_ids)
		_ag_geo_lex_counts[0] = n_pl
		_ag_geo_lex_counts[1] = n_se


## Syncs the persistent C++ `AgencyWorldState` for this WorldDB (O(dirty) steady-state, skipping heavy
## GDScript S2 dirty flushes, `ensure_living_slots`, and GDScript Agency/Tie index rebuilds).
func sync_agency_native_state(
	gd: GameData,
	compiled_ambs: Dictionary,
	senior_rank_set: Dictionary,
	rank_aliases: Dictionary,
	cfg_sig: String
) -> bool:
	if not WorldSimBackend.has_agency_cached_kernels():
		return false
	if not (_s2_soa_ready and _s2_age.size() == _slot_recs.size() and _s2_last_counts[0] == _tables.places.size() and _s2_last_counts[1] == _tables.sects.size() and _s2_last_counts[2] == _tables.regions.size() and _s2_sects_keys_ver == _sects_keys_ver and _s2_regions_keys_ver == _regions_keys_ver):
		ensure_people_soa({"gd": gd, "skip_living_slots": true})

	var n_pl: int = _s2_ctx_place_to_idx.size()
	var n_se: int = _s2_ctx_sid_to_idx.size()
	_refresh_ag_geo_lex_ranks()

	if _ag_phase_prefix_hash < 0:
		_ag_phase_prefix_hash = RngUtils.stable_hash("agency_phase:")

	var n_slots: int = _slot_recs.size()
	var ids_arr: Array[String] = compiled_ambs["ids"] as Array[String]
	var n_ambs: int = ids_arr.size()
	var need_cfg: bool = (not _ag_native_synced) or (_ag_native_cfg_sig != cfg_sig)
	var dirty_slots_snap := PackedInt32Array()
	var agent_dirty_slots_snap := PackedInt32Array()
	var mem_dirty_slots_snap := PackedInt32Array()
	if _ag_native_synced:
		if not _ag_nat_dirty_queue.is_empty():
			dirty_slots_snap = _ag_nat_dirty_queue.duplicate()
			var nd_sz: int = _ag_nat_dirty.size()
			for sl in _ag_nat_dirty_queue:
				if sl >= 0 and sl < nd_sz:
					_ag_nat_dirty[sl] = 0
			_ag_nat_dirty_queue.resize(0)
		if not _ag_nat_agent_dirty_queue.is_empty():
			agent_dirty_slots_snap = _ag_nat_agent_dirty_queue.duplicate()
			var nad_sz: int = _ag_nat_agent_dirty.size()
			for sl in _ag_nat_agent_dirty_queue:
				if sl >= 0 and sl < nad_sz:
					_ag_nat_agent_dirty[sl] = 0
			_ag_nat_agent_dirty_queue.resize(0)
		if not _ag_nat_mem_dirty_queue.is_empty():
			mem_dirty_slots_snap = _ag_nat_mem_dirty_queue.duplicate()
			var nmd_sz: int = _ag_nat_mem_dirty.size()
			for sl in _ag_nat_mem_dirty_queue:
				if sl >= 0 and sl < nmd_sz:
					_ag_nat_mem_dirty[sl] = 0
			_ag_nat_mem_dirty_queue.resize(0)
	elif not _s2_dirty_queue.is_empty():
		dirty_slots_snap = _s2_dirty_queue
	if _ag_nat_dirty.size() < n_slots:
		var old_nd: int = _ag_nat_dirty.size()
		_ag_nat_dirty.resize(n_slots)
		for i in range(old_nd, n_slots):
			_ag_nat_dirty[i] = 0
	if _ag_nat_agent_dirty.size() < n_slots:
		var old_nad: int = _ag_nat_agent_dirty.size()
		_ag_nat_agent_dirty.resize(n_slots)
		for i in range(old_nad, n_slots):
			_ag_nat_agent_dirty[i] = 0
	if _ag_nat_mem_dirty.size() < n_slots:
		var old_nmd: int = _ag_nat_mem_dirty.size()
		_ag_nat_mem_dirty.resize(n_slots)
		for i in range(old_nmd, n_slots):
			_ag_nat_mem_dirty[i] = 0

	var full_ties: bool = not _ag_native_tie_ready
	var dirty_ties_snap: Dictionary = {}
	if not full_ties and not _ag_native_tie_dirty.is_empty():
		dirty_ties_snap = _ag_native_tie_dirty
		_ag_native_tie_dirty = {}
	elif full_ties:
		_ag_native_tie_dirty.clear()

	var params: Dictionary = _ag_sync_params
	params["db_id"] = get_instance_id()
	params["epoch"] = _ag_epoch
	params["cfg_sig"] = cfg_sig
	params["n_slots"] = n_slots
	params["n_ambs"] = n_ambs
	params["n_places"] = n_pl
	params["n_sects"] = n_se
	params["n_regs"] = _s2_ctx_reg_to_idx.size()
	params["has_s2_base"] = true
	params["phase_prefix_hash"] = _ag_phase_prefix_hash
	params["slot_recs"] = _slot_recs
	params["slot_ids"] = _slot_ids
	params["person_slot"] = _person_slot
	params["s2_flags"] = _s2_flags
	params["s2_realm"] = _s2_realm
	params["s2_stage"] = _s2_stage
	params["s2_sect_idx"] = _s2_sect_idx
	params["s2_place_idx"] = _s2_place_idx
	params["s2_reg_idx"] = _s2_reg_idx
	params["place_to_idx"] = _s2_ctx_place_to_idx
	params["sid_to_idx"] = _s2_ctx_sid_to_idx
	params["place_idx_to_ridx"] = _s2_ctx_place_idx_to_ridx
	params["place_lex_rank"] = _ag_place_lex_rank
	params["sect_lex_rank"] = _ag_sect_lex_rank
	params["dirty_slots"] = dirty_slots_snap
	params["agent_only_dirty_slots"] = agent_dirty_slots_snap
	params["mem_dirty_slots"] = mem_dirty_slots_snap
	params["ties_tbl"] = _tables.ties
	params["dirty_tie_rids"] = dirty_ties_snap
	params["ties_need_full"] = full_ties
	params.erase("need_full")
	if need_cfg:
		params["amb_ids"] = compiled_ambs["ids_packed"] if compiled_ambs.has("ids_packed") else PackedStringArray(ids_arr)
		params["amb_ttls"] = compiled_ambs["ttl_seasons"]
		params["trait_weights"] = compiled_ambs["trait_weights"]
		params["senior_rank_set"] = senior_rank_set
		params["rank_aliases"] = rank_aliases
	else:
		params.erase("amb_ids")
		params.erase("amb_ttls")
		params.erase("trait_weights")
		params.erase("senior_rank_set")
		params.erase("rank_aliases")

	var res: Dictionary = WorldSimBackend.agency_sync_state(params)
	if not res.is_empty() and bool(res.get("need_cfg", false)) and not need_cfg:
		params["amb_ids"] = compiled_ambs["ids_packed"] if compiled_ambs.has("ids_packed") else PackedStringArray(ids_arr)
		params["amb_ttls"] = compiled_ambs["ttl_seasons"]
		params["trait_weights"] = compiled_ambs["trait_weights"]
		params["senior_rank_set"] = senior_rank_set
		params["rank_aliases"] = rank_aliases
		params["need_full"] = true
		params["ties_need_full"] = true
		res = WorldSimBackend.agency_sync_state(params)
	if res.is_empty() or not bool(res.get("ok", false)):
		_ag_native_synced = false
		_ag_native_tie_ready = false
		return false
	_ag_native_synced = true
	_ag_native_tie_ready = true
	_ag_native_cfg_sig = cfg_sig
	return true


## Read-only view of all Agency SoA packed arrays & geo lex ranks (zero allocation).
func agency_soa_view() -> Dictionary:
	return {
		"living_slots": _living_slots,
		"s2_flags": _s2_flags,
		"s2_realm": _s2_realm,
		"s2_stage": _s2_stage,
		"s2_sect_idx": _s2_sect_idx,
		"s2_place_idx": _s2_place_idx,
		"s2_reg_idx": _s2_reg_idx,
		"ag_phase_id": _ag_phase_id,
		"ag_pid_lex_rank": _ag_pid_lex_rank,
		"ag_pid_bytes": _ag_pid_bytes,
		"ag_pid_offsets": _ag_pid_offsets,
		"ag_person_flags": _ag_person_flags,
		"ag_attitude": _ag_attitude,
		"ag_cast_key_idx": _ag_cast_key_idx,
		"ag_cast_key_map": _ag_cast_key_map,
		"ag_agent_flags": _ag_agent_flags,
		"ag_tier": _ag_tier,
		"ag_sticky_tier": _ag_sticky_tier,
		"ag_promoted_season": _ag_promoted_season,
		"ag_last_notable": _ag_last_notable,
		"ag_amb_expires": _ag_amb_expires,
		"ag_resident_hook": _ag_resident_hook,
		"ag_trait_sums": _ag_trait_sums,
		"ag_mem_bias": _ag_mem_bias,
		"ag_cd_until": _ag_cd_until,
		"place_lex_rank": _ag_place_lex_rank,
		"place_idx_to_id": _ag_place_idx_to_id,
		"sect_lex_rank": _ag_sect_lex_rank,
	}


# --- Events -----------------------------------------------------------------------


## Read-only view of the internal `_next_id` Dictionary (for native coloc event ID allocation).
func next_id_view() -> Dictionary:
	return _next_id


## True when any listener is connected to `record_added` or `event_logged`.
func has_event_signal_listeners() -> bool:
	return record_added.has_connections() or event_logged.has_connections()


## Appends a history/story event taking ownership of caller-allocated [param people], [param places],
## [param items], and [param data] without `.duplicate(true)` overhead. Emits identical signals & index entries.
func log_event_owned(
	year: int,
	season: int,
	type: String,
	text: String,
	people: Array,
	places: Array,
	items: Array,
	data: Dictionary = {}
) -> String:
	var n: int = int(_next_id["events"])
	_next_id["events"] = n + 1
	if year > 0:
		var ev_abss: int = year * 4 + clampi(season, 0, 3)
		if ev_abss > _sim_abs_season:
			_sim_abs_season = ev_abss
	var eid: String = "e" + str(n)
	var rec := {
		"year": year,
		"season": season,
		"type": type,
		"text": text,
		"people": people,
		"places": places,
		"items": items,
		"data": data,
		"id": eid,
	}
	(_tables["events"] as Dictionary)[eid] = rec
	if record_added.has_connections():
		record_added.emit("events", eid)
	if _event_index_on:
		var ev_ix: Dictionary = _event_index
		if items.is_empty() and places.size() <= 1 and people.size() <= 2:
			var r0: String = ""
			if people.size() >= 1:
				r0 = people[0] if people[0] is String else str(people[0])
				if r0 != "":
					var b0: Variant = ev_ix.get(r0, null)
					if b0 == null:
						ev_ix[r0] = [eid]
					else:
						(b0 as Array).append(eid)
			var r1: String = ""
			if people.size() == 2:
				r1 = people[1] if people[1] is String else str(people[1])
				if r1 != "" and r1 != r0:
					var b1: Variant = ev_ix.get(r1, null)
					if b1 == null:
						ev_ix[r1] = [eid]
					else:
						(b1 as Array).append(eid)
			if places.size() == 1:
				var pl0: String = places[0] if places[0] is String else str(places[0])
				if pl0 != "" and pl0 != r0 and pl0 != r1:
					var bp: Variant = ev_ix.get(pl0, null)
					if bp == null:
						ev_ix[pl0] = [eid]
					else:
						(bp as Array).append(eid)
		else:
			_index_event_refs(eid, people, places, items)
	if _LIFE_LEDGER_EVENT_KIND.has(type):
		_maybe_record_event_life_ledger(year, season, type, people, places, data, eid)
	if event_logged.has_connections():
		event_logged.emit(eid)
	return eid


## Appends a history/story event and indexes it by every unique non-empty participant, place and item.
func log_event(
	year: int,
	season: int,
	type: String,
	text: String,
	people: Array,
	places: Array,
	items: Array,
	data: Dictionary = {}
) -> String:
	var rec := {
		"year": year,
		"season": season,
		"type": type,
		"text": text,
		"people": [] if people.is_empty() else people.duplicate(true),
		"places": [] if places.is_empty() else places.duplicate(true),
		"items": [] if items.is_empty() else items.duplicate(true),
		"data": {} if data.is_empty() else data.duplicate(true),
	}
	var eid: String = add("events", rec)
	if _event_index_on:
		_index_event_refs(eid, people, places, items)
	if _LIFE_LEDGER_EVENT_KIND.has(type):
		_maybe_record_event_life_ledger(year, season, type, people, places, data, eid)
	if event_logged.has_connections():
		event_logged.emit(eid)
	return eid


func _maybe_record_event_life_ledger(
	year: int,
	season: int,
	ev_type: String,
	people: Array,
	places: Array,
	data: Dictionary,
	eid: String
) -> void:
	var lkind: String = str(_LIFE_LEDGER_EVENT_KIND.get(ev_type, ""))
	if lkind == "" or people.is_empty():
		return
	var people_tbl: Dictionary = _tables["people"] as Dictionary
	var place_id: String = str(places[0]) if not places.is_empty() else str(data.get("place_id", data.get("place", "")))
	if lkind == "death":
		var victim_id: String = str(data.get("victim", data.get("loser", data.get("loser_id", "")))).strip_edges()
		if victim_id == "":
			for raw_p in people:
				var ps: String = str(raw_p)
				var pv_chk: Variant = people_tbl.get(ps, null)
				if pv_chk is Dictionary and (pv_chk as Dictionary).get("alive") == false:
					victim_id = ps
					break
		if victim_id == "":
			victim_id = str(people[0])
		var vrec_v: Variant = people_tbl.get(victim_id, null)
		if not (vrec_v is Dictionary):
			return
		var vrec: Dictionary = vrec_v as Dictionary
		if not NpcMemories.is_life_ledger_eligible(vrec):
			return
		var killer_id: String = str(data.get("killer", data.get("winner", data.get("winner_id", "")))).strip_edges()
		if killer_id == victim_id:
			killer_id = ""
		var killer_name: String = ""
		if killer_id != "" and people_tbl.get(killer_id) is Dictionary:
			killer_name = str((people_tbl[killer_id] as Dictionary).get("name", killer_id))
		NpcMemories.append_life_ledger_on_record(vrec, {
			"y": year,
			"sn": season,
			"kind": "death",
			"other_id": killer_id,
			"other_name": killer_name,
			"place_id": place_id if place_id != "" else str(vrec.get("location_id", "")),
			"sect_id": str(vrec.get("sect_id", "")),
			"item_name": "",
			"detail": str(data.get("cause", data.get("death_cause", ev_type))),
			"ev_id": eid,
		})
		return

	if lkind == "marriage" or lkind == "sworn_bond" or lkind == "betrayal":
		# Filter `people` to real person IDs present in `people_tbl` (authored/courtship events also append sect IDs `s*` for indexing).
		var person_ids: Array[String] = []
		for raw_ref in people:
			var r_s: String = str(raw_ref).strip_edges()
			if r_s != "" and people_tbl.has(r_s) and not person_ids.has(r_s):
				person_ids.append(r_s)
		var pa_id: String = person_ids[0] if person_ids.size() >= 1 else ""
		var pb_id: String = person_ids[1] if person_ids.size() >= 2 else ""
		if pa_id == "":
			pa_id = str(data.get("a", data.get("a_id", data.get("actor_id", "")))).strip_edges()
		if pb_id == "":
			pb_id = str(data.get("b", data.get("b_id", data.get("target_id", data.get("other_id", ""))))).strip_edges()
		if pa_id == "" or pb_id == "" or pa_id == pb_id:
			return
		var pa_v: Variant = people_tbl.get(pa_id, null)
		var pb_v: Variant = people_tbl.get(pb_id, null)
		if lkind == "marriage" and not (pa_v is Dictionary and pb_v is Dictionary):
			return
		var na: String = str((pa_v as Dictionary).get("name", "")).strip_edges() if pa_v is Dictionary else ""
		if na == "":
			na = str(data.get("a_name", data.get("actor", pa_id))).strip_edges()
		var nb: String = str((pb_v as Dictionary).get("name", "")).strip_edges() if pb_v is Dictionary else ""
		if nb == "":
			nb = str(data.get("b_name", data.get("target", data.get("other_name", pb_id)))).strip_edges()
		if pa_v is Dictionary and NpcMemories.is_life_ledger_eligible(pa_v as Dictionary):
			var pa_d: Dictionary = pa_v as Dictionary
			NpcMemories.append_life_ledger_on_record(pa_d, {
				"y": year,
				"sn": season,
				"kind": lkind,
				"other_id": pb_id,
				"other_name": nb,
				"place_id": place_id if place_id != "" else str(pa_d.get("location_id", "")),
				"sect_id": str(pa_d.get("sect_id", "")),
				"item_name": "",
				"detail": ev_type,
				"ev_id": eid,
			})
		if pb_v is Dictionary and NpcMemories.is_life_ledger_eligible(pb_v as Dictionary):
			var pb_d: Dictionary = pb_v as Dictionary
			NpcMemories.append_life_ledger_on_record(pb_d, {
				"y": year,
				"sn": season,
				"kind": lkind,
				"other_id": pa_id,
				"other_name": na,
				"place_id": place_id if place_id != "" else str(pb_d.get("location_id", "")),
				"sect_id": str(pb_d.get("sect_id", "")),
				"item_name": "",
				"detail": ev_type,
				"ev_id": eid,
			})
		return

	if lkind == "great_war":
		var cap_w: int = mini(people.size(), 4)
		for wi in cap_w:
			var wp_id: String = str(people[wi])
			var wp_v: Variant = people_tbl.get(wp_id, null)
			if wp_v is Dictionary and NpcMemories.is_life_ledger_eligible(wp_v as Dictionary):
				var wp_d: Dictionary = wp_v as Dictionary
				NpcMemories.append_life_ledger_on_record(wp_d, {
					"y": year,
					"sn": season,
					"kind": "great_war",
					"other_id": "",
					"other_name": "",
					"place_id": place_id if place_id != "" else str(wp_d.get("location_id", "")),
					"sect_id": str(data.get("sect_id", wp_d.get("sect_id", ""))),
					"item_name": "",
					"detail": str(data.get("war_id", ev_type)),
					"ev_id": eid,
				})
		return

	var p0_id: String = str(people[0])
	var p0_v: Variant = people_tbl.get(p0_id, null)
	if not (p0_v is Dictionary):
		return
	var p0: Dictionary = p0_v as Dictionary
	if not NpcMemories.is_life_ledger_eligible(p0):
		return
	var det_s: String = ""
	if lkind == "breakthrough":
		det_s = str(data.get("realm", data.get("realm_index", "")))
	elif lkind == "lineage_founded":
		var lk_ev: String = str(data.get("lineage_kind", "")).strip_edges().to_lower()
		var ln_ev: String = str(data.get("lineage_name", data.get("lineage_id", ""))).strip_edges()
		if lk_ev == "blood":
			if ln_ev == "" or ln_ev.begins_with("Gia Tộc "):
				det_s = "blood"
			else:
				det_s = "blood:" + ln_ev
		elif lk_ev == "su_mon":
			det_s = ("su_mon:" + ln_ev) if ln_ev != "" else "su_mon"
		else:
			det_s = ln_ev
	else:
		det_s = ev_type
	NpcMemories.append_life_ledger_on_record(p0, {
		"y": year,
		"sn": season,
		"kind": lkind,
		"other_id": "",
		"other_name": "",
		"place_id": place_id if place_id != "" else str(p0.get("location_id", "")),
		"sect_id": str(data.get("sect_id", p0.get("sect_id", ""))),
		"item_name": "",
		"detail": det_s,
		"ev_id": eid,
	})


func _ensure_event_index() -> void:
	if _event_index_on:
		return
	_event_index.clear()
	var ev_ix: Dictionary = _event_index
	var ev_tbl: Dictionary = _tables.events
	for raw_k in ev_tbl:
		var ev_v: Variant = ev_tbl[raw_k]
		if not (ev_v is Dictionary):
			continue
		var ed: Dictionary = ev_v as Dictionary
		var eid: String = raw_k as String if raw_k is String else str(raw_k)
		var ppl: Variant = ed.get("people", null)
		var pls: Variant = ed.get("places", null)
		var its: Variant = ed.get("items", null)
		var n_p: int = (ppl as Array).size() if ppl is Array else 0
		var n_pl: int = (pls as Array).size() if pls is Array else 0
		var n_i: int = (its as Array).size() if its is Array else 0
		if n_i == 0 and n_pl <= 1 and n_p <= 2:
			var r0: String = ""
			if n_p >= 1:
				var v0: Variant = (ppl as Array)[0]
				if v0 != null:
					r0 = v0 as String if v0 is String else str(v0)
					if r0 != "":
						var b0: Variant = ev_ix.get(r0, null)
						if b0 == null:
							ev_ix[r0] = [eid]
						else:
							(b0 as Array).append(eid)
			var r1: String = ""
			if n_p == 2:
				var v1: Variant = (ppl as Array)[1]
				if v1 != null:
					r1 = v1 as String if v1 is String else str(v1)
					if r1 != "" and r1 != r0:
						var b1: Variant = ev_ix.get(r1, null)
						if b1 == null:
							ev_ix[r1] = [eid]
						else:
							(b1 as Array).append(eid)
			if n_pl == 1:
				var vp: Variant = (pls as Array)[0]
				if vp != null:
					var pl0: String = vp as String if vp is String else str(vp)
					if pl0 != "" and pl0 != r0 and pl0 != r1:
						var bp: Variant = ev_ix.get(pl0, null)
						if bp == null:
							ev_ix[pl0] = [eid]
						else:
							(bp as Array).append(eid)
		else:
			_index_event_refs(
				eid,
				ppl as Array if ppl is Array else [],
				pls as Array if pls is Array else [],
				its as Array if its is Array else []
			)
	_event_index_on = true


## True when `_event_index` is already built and current (read-only; never triggers lazy rebuild).
func is_event_index_ready() -> bool:
	return _event_index_on


## True when at least one stored event mentions [param entity_id] (O(1) once indexed, zero allocations).
func has_events(entity_id: String) -> bool:
	if not _event_index_on:
		_ensure_event_index()
	var bucket: Variant = _event_index.get(entity_id, null)
	return bucket is Array and not (bucket as Array).is_empty()


## Read-only reference to `_event_index` (`{entity_id: Array[event_id]}`, zero allocation once built).
func event_index_view() -> Dictionary:
	if not _event_index_on:
		_ensure_event_index()
	return _event_index


## Events mentioning an entity, oldest first.
func events_of(entity_id: String) -> Array:
	if not _event_index_on:
		_ensure_event_index()
	var out: Array = []
	for eid in _event_index.get(entity_id, []):
		var e: Dictionary = get_record("events", str(eid))
		if not e.is_empty():
			out.append(e)
	return out


## The most recent [param n] events overall.
func recent_events(n: int) -> Array:
	var all_events: Array = all("events")
	return all_events.slice(maxi(0, all_events.size() - n))


## Removes matching event records and cleans all tombstones from `_event_index`. Returns pruned count.
func prune_events(event_ids: Array) -> int:
	if event_ids.is_empty():
		return 0
	var events_tbl: Dictionary = _tables.events
	var nat_pruned: int = WorldSimBackend.prune_events_bulk(events_tbl, _event_index, _event_index_on, event_ids)
	if nat_pruned >= 0:
		return nat_pruned
	var pruned_set: Dictionary = {}
	var affected_entities: Dictionary = {}
	var pruned_count: int = 0
	for raw_id in event_ids:
		if raw_id == null:
			continue
		var eid: String = str(raw_id)
		if eid == "" or pruned_set.has(eid) or not events_tbl.has(eid):
			continue
		var ev: Variant = events_tbl[eid]
		if _event_index_on and ev is Dictionary:
			for field in ["people", "places", "items"]:
				var refs: Variant = (ev as Dictionary).get(field, null)
				if refs is Array:
					for r in refs:
						if r != null:
							var ref_s: String = str(r)
							if ref_s != "":
								affected_entities[ref_s] = true
		events_tbl.erase(eid)
		pruned_set[eid] = true
		pruned_count += 1
	if pruned_count == 0 or not _event_index_on:
		return pruned_count
	for ent_id in affected_entities:
		var bucket_v: Variant = _event_index.get(ent_id, null)
		if typeof(bucket_v) != TYPE_ARRAY:
			continue
		var kept: Array = []
		for raw_eid in bucket_v as Array:
			if not pruned_set.has(raw_eid):
				kept.append(raw_eid)
		if kept.is_empty():
			_event_index.erase(ent_id)
		else:
			_event_index[ent_id] = kept
	return pruned_count


# --- Serialization ----------------------------------------------------------------


const _TECH_DEF_ITEM_FIELDS: PackedStringArray = [
	"name",
	"tier",
	"tier_name",
	"tech_kind",
	"names",
	"layers",
	"bonuses",
	"passives",
	"abilities",
	"seal_clusters",
	"origin",
]
const _TECH_DEF_ITEM_FIELD_SET := {
	"name": true,
	"tier": true,
	"tier_name": true,
	"tech_kind": true,
	"names": true,
	"layers": true,
	"bonuses": true,
	"passives": true,
	"abilities": true,
	"seal_clusters": true,
	"origin": true,
}


static func _val_eq(a: Variant, b: Variant) -> bool:
	var ta: int = typeof(a)
	var tb: int = typeof(b)
	if ta != tb:
		if (ta == TYPE_INT or ta == TYPE_FLOAT) and (tb == TYPE_INT or tb == TYPE_FLOAT):
			return float(a) == float(b)
		return false
	return a == b


static func _compact_event_record(
	ev: Dictionary, copy_tables: bool, ev_tk_list: Array, ev_tk_map: Dictionary
) -> Dictionary:
	var out: Dictionary = ev.duplicate(true) if copy_tables else ev.duplicate(false)
	if out.has("type") and out["type"] is String and (out["type"] as String) != "":
		var tys: String = out["type"] as String
		var tyi: int = int(ev_tk_map.get(tys, -1))
		if tyi < 0:
			tyi = ev_tk_list.size()
			ev_tk_list.append(tys)
			ev_tk_map[tys] = tyi
		out.erase("type")
		out["_ty"] = tyi
	for ak in ["items", "places", "people"]:
		if out.has(ak) and out[ak] is Array and (out[ak] as Array).is_empty():
			out.erase(ak)
	if out.has("text") and out["text"] is String and (out["text"] as String) == "":
		out.erase("text")
	var data_v: Variant = out.get("data", null)
	if data_v is Dictionary:
		var dd_src: Dictionary = data_v as Dictionary
		var dup_tk: bool = out.has("text_key") and dd_src.has("text_key") and _val_eq(out["text_key"], dd_src["text_key"])
		var dup_tp: bool = out.has("text_params") and dd_src.has("text_params") and _val_eq(out["text_params"], dd_src["text_params"])
		if dup_tk and dup_tp:
			out.erase("text_key")
			out.erase("text_params")
			out["_dt"] = 3
		elif dup_tk:
			out.erase("text_key")
			out["_dt"] = 1
		elif dup_tp:
			out.erase("text_params")
			out["_dt"] = 2
		var dd_mut: Dictionary = dd_src if copy_tables else dd_src.duplicate(false)
		var dd_changed: bool = false
		if dd_mut.has("text_key") and dd_mut["text_key"] is String and (dd_mut["text_key"] as String) != "":
			var tks: String = dd_mut["text_key"] as String
			var tki: int = int(ev_tk_map.get(tks, -1))
			if tki < 0:
				tki = ev_tk_list.size()
				ev_tk_list.append(tks)
				ev_tk_map[tks] = tki
			dd_mut.erase("text_key")
			dd_mut["_tk"] = tki
			dd_changed = true
		var tp_v: Variant = dd_mut.get("text_params", null)
		var refs_v: Variant = dd_mut.get("refs", null)
		var tp_for_refs: Dictionary = tp_v as Dictionary if tp_v is Dictionary else {}
		if refs_v is Dictionary and not (refs_v as Dictionary).is_empty() and not tp_for_refs.is_empty():
			var rf_src: Dictionary = refs_v as Dictionary
			var rm_rf: Array = []
			for rk in rf_src:
				if tp_for_refs.has(rk) and _val_eq(rf_src[rk], tp_for_refs[rk]):
					rm_rf.append(rk)
			if not rm_rf.is_empty():
				var rf_mut: Dictionary = rf_src if copy_tables else rf_src.duplicate(false)
				for rk in rm_rf: rf_mut.erase(rk)
				dd_mut["refs"] = rf_mut
				var rf_sig: String = ",".join(rm_rf)
				if not rf_sig.contains("\n") and rm_rf.all(func(x): return not str(x).contains(",")):
					var rfi: int = int(ev_tk_map.get(rf_sig, -1))
					if rfi < 0: rfi = ev_tk_list.size(); ev_tk_list.append(rf_sig); ev_tk_map[rf_sig] = rfi
					dd_mut["_rf_i"] = rfi
				else: dd_mut["_rf_d"] = rm_rf
				dd_changed = true
		if tp_v is Dictionary and not (tp_v as Dictionary).is_empty():
			var tp_src: Dictionary = tp_v as Dictionary
			var rm_tp: Array = []
			for tk in tp_src:
				var tks_k: String = str(tk)
				if tks_k == "year" and out.has("year") and _val_eq(tp_src[tk], out["year"]):
					rm_tp.append(tk)
				elif tks_k == "season" and out.has("season") and _val_eq(tp_src[tk], out["season"]):
					rm_tp.append(tk)
				elif (
					dd_src.has(tk)
					and tks_k != "text_key"
					and tks_k != "text_params"
					and tks_k != "refs"
					and _val_eq(dd_src[tk], tp_src[tk])
				):
					rm_tp.append(tk)
				elif tks_k.ends_with("_name"):
					var base_k: String = tks_k.substr(0, tks_k.length() - 5)
					if tp_src.has(base_k) and _val_eq(tp_src[base_k], tp_src[tk]):
						rm_tp.append(tk)
			if not rm_tp.is_empty():
				var tp_mut: Dictionary = tp_src if copy_tables else tp_src.duplicate(false)
				for tk in rm_tp: tp_mut.erase(tk)
				dd_mut["text_params"] = tp_mut
				var tp_sig: String = ",".join(rm_tp)
				if rm_tp.all(func(x): return not str(x).contains(",")):
					var tpi: int = int(ev_tk_map.get(tp_sig, -1))
					if tpi < 0: tpi = ev_tk_list.size(); ev_tk_list.append(tp_sig); ev_tk_map[tp_sig] = tpi
					dd_mut["_tp_i"] = tpi
				else: dd_mut["_tp_d"] = rm_tp
				dd_changed = true
		var pr_v: Variant = dd_mut.get("prose", null)
		if pr_v is Dictionary:
			var pr_d: Dictionary = pr_v as Dictionary
			if (
				pr_d.size() == 2
				and pr_d.has("comp_id")
				and pr_d.has("slots")
				and pr_d["comp_id"] is String
				and (pr_d["comp_id"] as String) != ""
				and pr_d["slots"] is Dictionary
			):
				var cids: String = pr_d["comp_id"] as String
				var cidi: int = int(ev_tk_map.get(cids, -1))
				if cidi < 0:
					cidi = ev_tk_list.size()
					ev_tk_list.append(cids)
					ev_tk_map[cids] = cidi
				var sl_src: Dictionary = pr_d["slots"] as Dictionary
				var sl_out: Dictionary = sl_src
				var sl_need_copy: bool = false
				if sl_src.has("outcome") and sl_src["outcome"] is String and (sl_src["outcome"] as String) != "":
					sl_need_copy = true
				elif sl_src.has("trait_tag") and sl_src["trait_tag"] is String and (sl_src["trait_tag"] as String) != "":
					sl_need_copy = true
				elif sl_src.has("place_id") and out.has("places") and out["places"] is Array and not (out["places"] as Array).is_empty() and _val_eq(sl_src["place_id"], (out["places"] as Array)[0]):
					sl_need_copy = true
				if sl_need_copy:
					sl_out = sl_src if copy_tables else sl_src.duplicate(false)
					if sl_out.has("outcome") and sl_out["outcome"] is String and (sl_out["outcome"] as String) != "":
						var ocs: String = sl_out["outcome"] as String; var oci: int = int(ev_tk_map.get(ocs, -1))
						if oci < 0: oci = ev_tk_list.size(); ev_tk_list.append(ocs); ev_tk_map[ocs] = oci
						sl_out.erase("outcome"); sl_out["_oc"] = oci
					if sl_out.has("trait_tag") and sl_out["trait_tag"] is String and (sl_out["trait_tag"] as String) != "":
						var tts: String = sl_out["trait_tag"] as String; var tti: int = int(ev_tk_map.get(tts, -1))
						if tti < 0: tti = ev_tk_list.size(); ev_tk_list.append(tts); ev_tk_map[tts] = tti
						sl_out.erase("trait_tag"); sl_out["_tt"] = tti
					if sl_out.has("place_id") and out.has("places") and out["places"] is Array and not (out["places"] as Array).is_empty() and _val_eq(sl_out["place_id"], (out["places"] as Array)[0]):
						sl_out.erase("place_id"); sl_out["_p0"] = 1
				dd_mut.erase("prose"); dd_mut["_pr"] = [cidi, sl_out]; dd_changed = true
		var nf_mask: int = 0
		if dd_mut.has("news") and typeof(dd_mut["news"]) == TYPE_BOOL and bool(dd_mut["news"]): nf_mask |= 1
		if dd_mut.has("newsworthy") and typeof(dd_mut["newsworthy"]) == TYPE_BOOL and bool(dd_mut["newsworthy"]): nf_mask |= 2
		if dd_mut.has("chronicle") and typeof(dd_mut["chronicle"]) == TYPE_BOOL and bool(dd_mut["chronicle"]): nf_mask |= 4
		if nf_mask != 0:
			if (nf_mask & 1) != 0: dd_mut.erase("news")
			if (nf_mask & 2) != 0: dd_mut.erase("newsworthy")
			if (nf_mask & 4) != 0: dd_mut.erase("chronicle")
			dd_mut["_nf"] = nf_mask; dd_changed = true
		for pair_tk in [["kind", "_dk"], ["family", "_df"], ["hook_kind", "_hk"]]:
			var sk_t: String = pair_tk[0]
			if dd_mut.has(sk_t) and dd_mut[sk_t] is String and (dd_mut[sk_t] as String) != "":
				var s_t: String = dd_mut[sk_t] as String; var i_t: int = int(ev_tk_map.get(s_t, -1))
				if i_t < 0: i_t = ev_tk_list.size(); ev_tk_list.append(s_t); ev_tk_map[s_t] = i_t
				dd_mut.erase(sk_t); dd_mut[pair_tk[1]] = i_t; dd_changed = true
		var er_mask: int = 0; var ev_ppl_v: Variant = out.get("people", null)
		if ev_ppl_v is Array:
			var ev_ppl: Array = ev_ppl_v as Array
			if ev_ppl.size() >= 1 and dd_mut.has("a") and _val_eq(dd_mut["a"], ev_ppl[0]): er_mask |= 1
			if ev_ppl.size() >= 2 and dd_mut.has("b") and _val_eq(dd_mut["b"], ev_ppl[1]): er_mask |= 2
		var ev_pl_v: Variant = out.get("places", null)
		if ev_pl_v is Array and not (ev_pl_v as Array).is_empty() and dd_mut.has("place") and _val_eq(dd_mut["place"], (ev_pl_v as Array)[0]): er_mask |= 4
		if er_mask != 0:
			if (er_mask & 1) != 0: dd_mut.erase("a")
			if (er_mask & 2) != 0: dd_mut.erase("b")
			if (er_mask & 4) != 0: dd_mut.erase("place")
			dd_mut["_er"] = er_mask; dd_changed = true
		if dd_changed: out["data"] = dd_mut
	return out


static func _compact_item_record(
	it: Dictionary, copy_tables: bool, tech_defs: Dictionary, tid_counts: Dictionary
) -> Dictionary:
	var is_cp: bool = _str_field(it, "kind") == "cong_phap"
	var tid: String = _str_field(it, "tech_id") if is_cp else ""
	var use_tref: bool = is_cp and tid != "" and int(tid_counts.get(tid, 0)) >= 2
	var cdef: Dictionary = {}
	var tref_mask: int = 0
	var cdef_mask: int = 0
	if use_tref:
		if not tech_defs.has(tid):
			var seeded: Dictionary = {}
			for fk in _TECH_DEF_ITEM_FIELDS:
				if it.has(fk):
					var fv: Variant = it[fk]
					seeded[fk] = fv.duplicate(true) if (copy_tables and (fv is Dictionary or fv is Array)) else fv
			if not seeded.is_empty():
				seeded["tech_id"] = tid
				tech_defs[tid] = seeded
		if tech_defs.has(tid) and tech_defs[tid] is Dictionary:
			cdef = tech_defs[tid] as Dictionary
			# Exact-field guard: every field present in BOTH `it` and `cdef` must match identically,
			# and any field in `cdef` absent from `it` may ONLY be an empty `_CONG_PHAP_EMPTY_ARRS`
			# array (which `cong_phap` hydration always restores to `[]`). Any non-empty missing field
			# (e.g. `origin`) refuses `_tref` so `from_dict()` NEVER synthesizes fields `it` did not have.
			for idx in _TECH_DEF_ITEM_FIELDS.size():
				var fk: String = _TECH_DEF_ITEM_FIELDS[idx]
				if not cdef.has(fk):
					continue
				cdef_mask |= (1 << idx)
				var cv_f: Variant = cdef[fk]
				if not it.has(fk):
					if (
						(fk == "bonuses" or fk == "passives" or fk == "abilities" or fk == "seal_clusters")
						and cv_f is Array
						and (cv_f as Array).is_empty()
					):
						continue
					use_tref = false
					break
				var iv_f: Variant = it[fk]
				if not _val_eq(iv_f, cv_f):
					use_tref = false
					break
				if (
					(iv_f is Dictionary or iv_f is Array)
					and _canon_sig(iv_f) != _canon_sig(cv_f)
				):
					use_tref = false
					break
				tref_mask |= (1 << idx)
			if tref_mask == 0:
				use_tref = false
		else:
			use_tref = false

	var out: Dictionary = it.duplicate(true) if copy_tables else it.duplicate(false)
	var stripped_via_tref: bool = false
	if use_tref:
		for idx in _TECH_DEF_ITEM_FIELDS.size():
			if (tref_mask & (1 << idx)) != 0:
				out.erase(_TECH_DEF_ITEM_FIELDS[idx])
				stripped_via_tref = true
		if stripped_via_tref:
			out["_tref"] = tid
			out.erase("kind")
			if out.has("tech_id") and str(out["tech_id"]) == tid:
				out.erase("tech_id")
	for ak in _COMPACT_EMPTY_ITEM_ARRAY_KEYS:
		if stripped_via_tref and _TECH_DEF_ITEM_FIELD_SET.has(ak) and cdef.has(ak):
			continue
		if out.has(ak) and out[ak] is Array and (out[ak] as Array).is_empty():
			out.erase(ak)
	for bk in _COMPACT_FALSE_ITEM_BOOL_KEYS:
		if out.has(bk) and typeof(out[bk]) == TYPE_BOOL and not bool(out[bk]):
			out.erase(bk)
	return out


static func _canon_val_for_sig(v: Variant) -> Variant:
	var t: int = typeof(v)
	if t == TYPE_FLOAT:
		var f: float = v as float
		if not is_finite(f):
			return 0
		var af: float = absf(f)
		if af < 9007199254740992.0 and floor(f) == f:
			return int(f)
		return f
	if t == TYPE_DICTIONARY:
		var d: Dictionary = v as Dictionary
		var out_d: Dictionary = {}
		for k in d:
			out_d[k] = _canon_val_for_sig(d[k])
		return out_d
	if t == TYPE_ARRAY:
		var a: Array = v as Array
		var out_a: Array = []
		out_a.resize(a.size())
		for i in a.size():
			out_a[i] = _canon_val_for_sig(a[i])
		return out_a
	return v


static func _canon_sig(v: Variant) -> String:
	return JSON.stringify(_canon_val_for_sig(v), "", true, true)


static func _dedup_item_payloads_table(it_out: Dictionary, copy_tables: bool) -> Dictionary:
	# Content-addressed lossless dedup for non-_tref cong_phap (`_cp_defs`) and non-unique/non-named
	# artifacts (`_art_defs`) when identical payloads appear >= 2 times.
	var cp_counts: Dictionary = {}
	var cp_subs: Dictionary = {}
	var cp_item_sig: Dictionary = {}
	var art_counts: Dictionary = {}
	var art_subs: Dictionary = {}
	var art_item_sig: Dictionary = {}
	for raw_ik in it_out:
		var iv: Variant = it_out[raw_ik]
		if not (iv is Dictionary):
			continue
		var it: Dictionary = iv as Dictionary
		var kind: String = _str_field(it, "kind")
		if kind == "cong_phap" and not it.has("_tref"):
			var sub_cp: Dictionary = {}
			for fk in _CP_DEF_FIELDS:
				if it.has(fk):
					sub_cp[fk] = it[fk]
			if not sub_cp.is_empty():
				var sig_cp: String = _canon_sig(sub_cp)
				cp_counts[sig_cp] = int(cp_counts.get(sig_cp, 0)) + 1
				if not cp_subs.has(sig_cp):
					cp_subs[sig_cp] = sub_cp
				cp_item_sig[raw_ik] = sig_cp
		elif kind == "artifact" and not bool(it.get("unique", false)) and _str_field(it, "named") == "":
			var sub_art: Dictionary = {}
			for fk in _ART_DEF_FIELDS:
				if it.has(fk):
					sub_art[fk] = it[fk]
			if not sub_art.is_empty():
				var sig_art: String = _canon_sig(sub_art)
				art_counts[sig_art] = int(art_counts.get(sig_art, 0)) + 1
				if not art_subs.has(sig_art):
					art_subs[sig_art] = sub_art
				art_item_sig[raw_ik] = sig_art

	var cp_defs: Array = []
	var cp_s2i: Dictionary = {}
	for sig_cp in cp_counts:
		if int(cp_counts[sig_cp]) >= 2:
			cp_s2i[sig_cp] = cp_defs.size()
			var s_d: Dictionary = cp_subs[sig_cp] as Dictionary
			cp_defs.append(s_d.duplicate(true) if copy_tables else s_d)
	for raw_ik in cp_item_sig:
		var sig_cp: String = cp_item_sig[raw_ik] as String
		if cp_s2i.has(sig_cp):
			var it: Dictionary = it_out[raw_ik] as Dictionary
			for fk in _CP_DEF_FIELDS:
				it.erase(fk)
			it.erase("kind")
			it["_cp"] = int(cp_s2i[sig_cp])

	var art_defs: Array = []
	var art_s2i: Dictionary = {}
	for sig_art in art_counts:
		if int(art_counts[sig_art]) >= 2:
			art_s2i[sig_art] = art_defs.size()
			var a_d: Dictionary = art_subs[sig_art] as Dictionary
			art_defs.append(a_d.duplicate(true) if copy_tables else a_d)
	for raw_ik in art_item_sig:
		var sig_art: String = art_item_sig[raw_ik] as String
		if art_s2i.has(sig_art):
			var it: Dictionary = it_out[raw_ik] as Dictionary
			for fk in _ART_DEF_FIELDS:
				it.erase(fk)
			it.erase("kind")
			it["_ad"] = int(art_s2i[sig_art])

	return {"cp_defs": cp_defs, "art_defs": art_defs}


static func _compact_tech_defs_map(tech_defs: Dictionary, copy_tables: bool) -> Dictionary:
	if tech_defs.is_empty():
		return {"tech_defs": {}, "td_shared": []}
	var sig_counts: Dictionary = {}
	var sig_subs: Dictionary = {}
	var tid_sig: Dictionary = {}
	for raw_tid in tech_defs:
		var dv: Variant = tech_defs[raw_tid]
		if not (dv is Dictionary):
			continue
		var d: Dictionary = dv as Dictionary
		var sub: Dictionary = {}
		for fk in _TD_SHARED_FIELDS:
			if d.has(fk):
				sub[fk] = d[fk]
		if not sub.is_empty():
			var sig: String = _canon_sig(sub)
			sig_counts[sig] = int(sig_counts.get(sig, 0)) + 1
			if not sig_subs.has(sig):
				sig_subs[sig] = sub
			tid_sig[raw_tid] = sig
	var td_shared: Array = []
	var s2i: Dictionary = {}
	for sig in sig_counts:
		if int(sig_counts[sig]) >= 2:
			s2i[sig] = td_shared.size()
			var sd: Dictionary = sig_subs[sig] as Dictionary
			td_shared.append(sd.duplicate(true) if copy_tables else sd)
	var out_td: Dictionary = {}
	for raw_tid in tech_defs:
		var dv: Variant = tech_defs[raw_tid]
		if not (dv is Dictionary):
			out_td[raw_tid] = dv
			continue
		var d: Dictionary = dv as Dictionary
		var out_d: Dictionary = d.duplicate(true) if copy_tables else d.duplicate(false)
		if out_d.has("tech_id") and str(out_d["tech_id"]) == str(raw_tid):
			out_d.erase("tech_id")
		if tid_sig.has(raw_tid):
			var sig: String = tid_sig[raw_tid] as String
			if s2i.has(sig):
				for fk in _TD_SHARED_FIELDS:
					out_d.erase(fk)
				out_d["_s"] = int(s2i[sig])
		out_td[raw_tid] = out_d
	return {"tech_defs": out_td, "td_shared": td_shared}


static func _compact_world_table(src_world: Dictionary, copy_tables: bool) -> Dictionary:
	var out: Dictionary = src_world.duplicate(true) if copy_tables else src_world.duplicate(false)
	var wl_v: Variant = out.get("w_world_ledgers", null)
	if wl_v is Dictionary:
		var wl_src: Dictionary = wl_v as Dictionary
		var eras_v: Variant = wl_src.get("eras", null)
		if eras_v is Array and (eras_v as Array).size() >= 16:
			var packed_eras: Array = []
			var any_packed: bool = false
			for raw_e in eras_v as Array:
				if raw_e is Dictionary:
					var ed: Dictionary = raw_e as Dictionary
					if (
						ed.size() == 14
						and str(ed.get("kind", "")) == "arc_resolved"
						and str(ed.get("tier", "")) == "emergent_arc"
						and str(ed.get("source_id", "")) == "npc_arc:" + str(ed.get("era_id", ""))
						and ed.has("cause_ref")
						and ed.has("seq")
						and ed.has("year")
						and ed.has("season")
						and ed.has("start_year")
						and ed.has("end_year")
						and ed.has("people")
						and ed.has("sects")
						and ed.has("places")
						and ed.has("event_id")
					):
						packed_eras.append([
							ed["seq"],
							ed["era_id"],
							ed["year"],
							ed["season"],
							ed["start_year"],
							ed["end_year"],
							ed["people"],
							ed["sects"],
							ed["places"],
							ed["event_id"],
							ed["cause_ref"],
						])
						any_packed = true
						continue
				packed_eras.append(raw_e)
			if any_packed:
				var wl_out: Dictionary = wl_src if copy_tables else wl_src.duplicate(false)
				wl_out["eras"] = packed_eras
				out["w_world_ledgers"] = wl_out
	return out


static func _hydrate_world_ledgers_eras(world_tbl: Dictionary) -> void:
	var wl_v: Variant = world_tbl.get("w_world_ledgers", null)
	if not (wl_v is Dictionary):
		return
	var wl: Dictionary = wl_v as Dictionary
	var eras_v: Variant = wl.get("eras", null)
	if not (eras_v is Array):
		return
	var eras: Array = eras_v as Array
	for i in eras.size():
		var e: Variant = eras[i]
		if e is Array and (e as Array).size() == 11:
			var a: Array = e as Array
			var eid: String = str(a[1])
			eras[i] = {
				"seq": int(a[0]),
				"era_id": eid,
				"source_id": "npc_arc:" + eid,
				"kind": "arc_resolved",
				"year": int(a[2]),
				"season": int(a[3]),
				"start_year": int(a[4]),
				"end_year": int(a[5]),
				"people": a[6],
				"sects": a[7],
				"places": a[8],
				"event_id": str(a[9]),
				"tier": "emergent_arc",
				"cause_ref": str(a[10]),
			}


static func _count_shared_tech_ids(people_tbl: Dictionary, items_tbl: Dictionary) -> Dictionary:
	var tid_counts: Dictionary = {}
	for raw_pid in people_tbl:
		var pv: Variant = people_tbl[raw_pid]
		if not (pv is Dictionary):
			continue
		var p: Dictionary = pv as Dictionary
		if bool(p.get("is_player", false)):
			continue
		var tv_map: Variant = p.get("techniques", null)
		if not (tv_map is Dictionary) or (tv_map as Dictionary).is_empty():
			continue
		for raw_tk in tv_map as Dictionary:
			var entry_v: Variant = (tv_map as Dictionary)[raw_tk]
			if entry_v is Dictionary:
				var def_v: Variant = (entry_v as Dictionary).get("def", null)
				if def_v is Dictionary:
					var tid_v: Variant = (def_v as Dictionary).get("tech_id", null)
					if tid_v is String and (tid_v as String) != "":
						var tid: String = tid_v as String
						tid_counts[tid] = int(tid_counts.get(tid, 0)) + 1
	for raw_iid in items_tbl:
		var iv: Variant = items_tbl[raw_iid]
		if iv is Dictionary and _str_field(iv as Dictionary, "kind") == "cong_phap":
			var tid_v: Variant = (iv as Dictionary).get("tech_id", null)
			if tid_v is String and (tid_v as String) != "":
				var tid: String = tid_v as String
				tid_counts[tid] = int(tid_counts.get(tid, 0)) + 1
	return tid_counts


static func _compact_people_table(
	people_tbl: Dictionary, copy_tables: bool, tech_defs_out: Dictionary, tid_counts: Dictionary
) -> Dictionary:
	var canon_json: Dictionary = {}
	var out_people: Dictionary = {}
	for raw_pid in people_tbl:
		var pv: Variant = people_tbl[raw_pid]
		if not (pv is Dictionary):
			out_people[raw_pid] = pv
			continue
		var p: Dictionary = pv as Dictionary
		if bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
			if p.has("life_ledger") and p["life_ledger"] is Array and not (p["life_ledger"] as Array).is_empty():
				var out_pl: Dictionary = p.duplicate(true) if copy_tables else p.duplicate(false)
				out_pl["life_ledger"] = _pack_person_life_ledger(out_pl["life_ledger"] as Array)
				out_people[raw_pid] = out_pl
			else:
				out_people[raw_pid] = p.duplicate(true) if copy_tables else p
			continue
		var is_dead_stub: bool = (
			not bool(p.get("alive", true))
			and (bool(p.get("compacted", false)) or bool(p.get("cast_compacted", false)))
		)
		var out_p: Dictionary = p.duplicate(true) if copy_tables else p.duplicate(false)
		for bk in _COMPACT_FALSE_PERSON_BOOL_KEYS:
			if out_p.has(bk) and typeof(out_p[bk]) == TYPE_BOOL and not bool(out_p[bk]):
				out_p.erase(bk)
		for ik in _COMPACT_ZERO_PERSON_INT_KEYS:
			if out_p.has(ik) and typeof(out_p[ik]) in [TYPE_INT, TYPE_FLOAT] and int(out_p[ik]) == 0:
				out_p.erase(ik)
		for sk in _COMPACT_EMPTY_PERSON_STRING_KEYS:
			if out_p.has(sk) and out_p[sk] is String and (out_p[sk] as String) == "":
				out_p.erase(sk)
		if out_p.has("sealing_job") and out_p["sealing_job"] == null:
			out_p.erase("sealing_job")
		for dk in _COMPACT_EMPTY_PERSON_DICT_KEYS:
			if out_p.has(dk) and out_p[dk] is Dictionary and (out_p[dk] as Dictionary).is_empty():
				out_p.erase(dk)
		for ak in _COMPACT_EMPTY_PERSON_ARRAY_KEYS:
			if out_p.has(ak) and out_p[ak] is Array and (out_p[ak] as Array).is_empty():
				out_p.erase(ak)
		if is_dead_stub:
			for dsk in _COMPACT_EMPTY_DEAD_STUB_STRING_KEYS:
				if out_p.has(dsk) and out_p[dsk] is String and (out_p[dsk] as String) == "":
					out_p.erase(dsk)
			if out_p.has("techniques") and out_p["techniques"] is Dictionary and (out_p["techniques"] as Dictionary).is_empty():
				out_p.erase("techniques")
			if out_p.has("tree_baseline") and str(out_p["tree_baseline"]) == "v5":
				out_p.erase("tree_baseline")
			if out_p.has("level"):
				out_p.erase("level")
		else:
			if out_p.has("thien_phu") and out_p["thien_phu"] is Dictionary:
				var tp_d: Dictionary = out_p["thien_phu"] as Dictionary
				if tp_d.size() == 6:
					var tp_ok: bool = true
					var tp_arr: Array = []
					for tpk in _THIEN_PHU_PACK_KEYS:
						if not tp_d.has(tpk):
							tp_ok = false
							break
						tp_arr.append(tp_d[tpk])
					if tp_ok:
						out_p["thien_phu"] = tp_arr
			if out_p.has("npc_traits") and out_p["npc_traits"] is Dictionary:
				var nt_src: Dictionary = out_p["npc_traits"] as Dictionary
				var nm: int = 0
				for nti in _NPC_TRAITS_EMPTY_ARR_KEYS.size():
					var ntk: String = _NPC_TRAITS_EMPTY_ARR_KEYS[nti]
					if nt_src.has(ntk) and nt_src[ntk] is Array and (nt_src[ntk] as Array).is_empty():
						nm |= (1 << nti)
				if nt_src.has("coping") and nt_src["coping"] is Dictionary and (nt_src["coping"] as Dictionary).is_empty():
					nm |= (1 << 5)
				if nm != 0:
					var nt_c: Dictionary = nt_src if copy_tables else nt_src.duplicate(false)
					for nti in _NPC_TRAITS_EMPTY_ARR_KEYS.size():
						if (nm & (1 << nti)) != 0:
							nt_c.erase(_NPC_TRAITS_EMPTY_ARR_KEYS[nti])
					if (nm & (1 << 5)) != 0:
						nt_c.erase("coping")
					nt_c["_nm"] = nm
					out_p["npc_traits"] = nt_c
			if out_p.has("linh_can") and out_p["linh_can"] is Dictionary:
				var lc_src: Dictionary = out_p["linh_can"] as Dictionary
				var lm: int = 0
				if lc_src.has("variants") and lc_src["variants"] is Dictionary and (lc_src["variants"] as Dictionary).is_empty():
					lm |= 1
				if lc_src.has("declined") and lc_src["declined"] is Array and (lc_src["declined"] as Array).is_empty():
					lm |= 2
				if lc_src.has("rolled") and lc_src["rolled"] is Array and (lc_src["rolled"] as Array).is_empty():
					lm |= 4
				if lm != 0:
					var lc_c: Dictionary = lc_src if copy_tables else lc_src.duplicate(false)
					if (lm & 1) != 0:
						lc_c.erase("variants")
					if (lm & 2) != 0:
						lc_c.erase("declined")
					if (lm & 4) != 0:
						lc_c.erase("rolled")
					if lm != 1 or not lc_src.has("rolled"):
						lc_c["_lm"] = lm
					out_p["linh_can"] = lc_c
			if out_p.has("agent") and out_p["agent"] is Dictionary:
				var ag_src: Dictionary = out_p["agent"] as Dictionary
				var am: int = 0
				if ag_src.has("ambitions") and ag_src["ambitions"] is Array and (ag_src["ambitions"] as Array).is_empty():
					am |= 1
				if ag_src.has("arc_id") and ag_src["arc_id"] is String and (ag_src["arc_id"] as String) == "":
					am |= 2
				if ag_src.has("goal_cooldowns") and ag_src["goal_cooldowns"] is Dictionary and (ag_src["goal_cooldowns"] as Dictionary).is_empty():
					am |= 4
				if ag_src.has("visited_cycle_ids") and ag_src["visited_cycle_ids"] is Array and (ag_src["visited_cycle_ids"] as Array).is_empty():
					am |= 8
				if ag_src.has("last_notable_season") and typeof(ag_src["last_notable_season"]) in [TYPE_INT, TYPE_FLOAT] and int(ag_src["last_notable_season"]) == -1:
					am |= 16
				if ag_src.has("promoted_season") and typeof(ag_src["promoted_season"]) in [TYPE_INT, TYPE_FLOAT] and int(ag_src["promoted_season"]) == -1:
					am |= 32
				if ag_src.has("state") and ag_src["state"] is String and (ag_src["state"] as String) == "IDLE_CULTIVATING":
					am |= 64
				if ag_src.has("sticky_tier") and typeof(ag_src["sticky_tier"]) in [TYPE_INT, TYPE_FLOAT] and int(ag_src["sticky_tier"]) == 2:
					am |= 128
				if ag_src.has("tier") and typeof(ag_src["tier"]) in [TYPE_INT, TYPE_FLOAT] and int(ag_src["tier"]) == 2:
					am |= 256
				if am != 0:
					var ag_c: Dictionary = ag_src if copy_tables else ag_src.duplicate(false)
					if (am & 1) != 0:
						ag_c.erase("ambitions")
					if (am & 2) != 0:
						ag_c.erase("arc_id")
					if (am & 4) != 0:
						ag_c.erase("goal_cooldowns")
					if (am & 8) != 0:
						ag_c.erase("visited_cycle_ids")
					if (am & 16) != 0:
						ag_c.erase("last_notable_season")
					if (am & 32) != 0:
						ag_c.erase("promoted_season")
					if (am & 64) != 0:
						ag_c.erase("state")
					if (am & 128) != 0:
						ag_c.erase("sticky_tier")
					if (am & 256) != 0:
						ag_c.erase("tier")
					ag_c["_am"] = am
					out_p["agent"] = ag_c
		if out_p.has("memories") and out_p["memories"] is Array and not (out_p["memories"] as Array).is_empty():
			out_p["memories"] = _pack_person_memories(out_p["memories"] as Array, copy_tables)
		if out_p.has("life_ledger") and out_p["life_ledger"] is Array:
			var ll_arr: Array = out_p["life_ledger"] as Array
			if ll_arr.is_empty(): out_p.erase("life_ledger")
			else: out_p["life_ledger"] = _pack_person_life_ledger(ll_arr)
		var sm: int = 0
		if out_p.get("created_by", null) is String and out_p["created_by"] == "worldgen": sm |= 1; out_p.erase("created_by")
		if out_p.get("death_cause", null) is String and out_p["death_cause"] == "Thọ nguyên cạn kiệt": sm |= 2; out_p.erase("death_cause")
		var gv_sm: Variant = out_p.get("gender", null)
		if gv_sm is String and gv_sm == "male": sm |= 4; out_p.erase("gender")
		elif gv_sm is String and gv_sm == "female": sm |= 8; out_p.erase("gender")
		if typeof(out_p.get("compacted", null)) == TYPE_BOOL and bool(out_p["compacted"]): sm |= 16; out_p.erase("compacted")
		var srv_sm: Variant = out_p.get("sect_rank", null)
		if srv_sm is String and srv_sm == "ngoai_mon": sm |= 32; out_p.erase("sect_rank")
		elif srv_sm is String and srv_sm == "noi_mon": sm |= 64; out_p.erase("sect_rank")
		if out_p.get("home_id", null) is String and out_p["home_id"] == "": sm |= 128; out_p.erase("home_id")
		if typeof(out_p.get("has_ledger_or_biography_milestone", null)) == TYPE_BOOL and bool(out_p["has_ledger_or_biography_milestone"]): sm |= 256; out_p.erase("has_ledger_or_biography_milestone")
		if typeof(out_p.get("cast_compacted", null)) == TYPE_BOOL and bool(out_p["cast_compacted"]): sm |= 512; out_p.erase("cast_compacted")
		if sm != 0: out_p["_sm"] = sm
		if not is_dead_stub and out_p.get("tree_nodes", null) is Array and (out_p["tree_nodes"] as Array).size() >= 4:
			var tn_a: Array = out_p["tree_nodes"] as Array; var tn_ok: bool = true; var tn_b := PackedByteArray(); tn_b.resize(tn_a.size() * 2)
			for ni in tn_a.size():
				var xv: Variant = tn_a[ni]; var xt: int = typeof(xv)
				if (xt != TYPE_INT and (xt != TYPE_FLOAT or floor(float(xv)) != float(xv))) or int(xv) < 0 or int(xv) > 65535: tn_ok = false; break
				tn_b.encode_u16(ni * 2, int(xv))
			if tn_ok: out_p["tree_nodes"] = Marshalls.raw_to_base64(tn_b)
		if not is_dead_stub and out_p.has("techniques") and out_p["techniques"] is Dictionary and not (out_p["techniques"] as Dictionary).is_empty():
			var src_techs: Dictionary = out_p["techniques"] as Dictionary
			var compact_techs: Dictionary = {}; var any_t_chg: bool = false
			for raw_tk in src_techs:
				var ev: Variant = src_techs[raw_tk]
				if ev is Dictionary and (ev as Dictionary).get("def", null) is Dictionary:
					var ed: Dictionary = ev as Dictionary; var def_d: Dictionary = ed["def"] as Dictionary
					var tid_s: String = str(def_d.get("tech_id", ""))
					if tid_s != "" and int(tid_counts.get(tid_s, 0)) >= 2:
						var dj: String = _canon_sig(def_d)
						if not canon_json.has(tid_s): canon_json[tid_s] = dj; tech_defs_out[tid_s] = def_d.duplicate(true) if copy_tables else def_d
						if canon_json[tid_s] == dj:
							if ed.size() == 4 and tid_s == str(raw_tk) and typeof(ed.get("layer", null)) == TYPE_INT and typeof(ed.get("mastery", null)) == TYPE_FLOAT and float(ed["mastery"]) == 0.0 and typeof(ed.get("seal_seasons", null)) == TYPE_INT and int(ed["seal_seasons"]) == 0:
								compact_techs[raw_tk] = int(ed["layer"]); any_t_chg = true; continue
							var ce: Dictionary = ed.duplicate(false); ce.erase("def"); ce["def_ref"] = tid_s
							compact_techs[raw_tk] = ce; any_t_chg = true; continue
					var tf: int = 0
					if typeof(ed.get("mastery", null)) == TYPE_FLOAT and float(ed["mastery"]) == 0.0: tf |= 1
					if typeof(ed.get("seal_seasons", null)) == TYPE_INT and int(ed["seal_seasons"]) == 0: tf |= 2
					if tid_s != "" and tid_s == str(raw_tk): tf |= 4
					if def_d.get("seal_clusters", null) is Array and (def_d["seal_clusters"] as Array).is_empty(): tf |= 8
					if tf != 0:
						var ce2: Dictionary = ed.duplicate(false); var cd2: Dictionary = def_d.duplicate(false)
						if (tf & 1) != 0: ce2.erase("mastery")
						if (tf & 2) != 0: ce2.erase("seal_seasons")
						if (tf & 4) != 0: cd2.erase("tech_id")
						if (tf & 8) != 0: cd2.erase("seal_clusters")
						ce2["def"] = cd2; ce2["_tf"] = tf; compact_techs[raw_tk] = ce2; any_t_chg = true; continue
				compact_techs[raw_tk] = ev
			if any_t_chg: out_p["techniques"] = compact_techs
		out_people[raw_pid] = out_p
	return out_people


const _MANUAL_TECH_DEF_KEYS: PackedStringArray = [
	"tech_id",
	"name",
	"tier",
	"tech_kind",
	"names",
	"layers",
	"bonuses",
	"passives",
	"abilities",
	"seal_clusters",
	"origin",
	"effects",
]


static func _extract_manual_tech_def(item: Dictionary) -> Dictionary:
	var mdef: Dictionary = {}
	for mk in _MANUAL_TECH_DEF_KEYS:
		if not item.has(mk):
			continue
		var mv: Variant = item[mk]
		if mk == "passives" and mv == null:
			continue
		if mk == "effects" and mv is Array and (mv as Array).is_empty():
			continue
		mdef[mk] = mv
	return mdef


static func _canon_tech_norm_value(v: Variant) -> Variant:
	var t: int = typeof(v)
	if t == TYPE_FLOAT:
		var f: float = v as float
		if is_finite(f) and f == floor(f) and absf(f) < 9007199254740992.0:
			return int(f)
		return v
	if t == TYPE_DICTIONARY:
		var d: Dictionary = v as Dictionary
		var out: Dictionary = {}
		var changed: bool = false
		for k in d:
			var orig: Variant = d[k]
			var nv: Variant = _canon_tech_norm_value(orig)
			if changed:
				out[k] = nv
			elif not is_same(nv, orig):
				changed = true
				out = d.duplicate(false)
				out[k] = nv
		return out if changed else d
	if t == TYPE_ARRAY:
		var a: Array = v as Array
		var out_a: Array = []
		var changed_a: bool = false
		for i in a.size():
			var orig_a: Variant = a[i]
			var nv_a: Variant = _canon_tech_norm_value(orig_a)
			if changed_a:
				out_a[i] = nv_a
			elif not is_same(nv_a, orig_a):
				changed_a = true
				out_a = a.duplicate(false)
				out_a[i] = nv_a
		return out_a if changed_a else a
	return v


static func _canon_tech_key(d: Dictionary) -> String:
	var canon: String = JSON.stringify(d, "", true, true)
	if canon.contains(".0") or canon.contains("e"):
		var norm: Variant = _canon_tech_norm_value(d)
		if not is_same(norm, d):
			return JSON.stringify(norm, "", true, true)
	return canon


## Deduplicates repeated technique definitions across `people[*].techniques[*].def` and
## `items[*]` (`kind == "cong_phap"`) into a deterministic sorted `_tech_pool` array on the
## serialized output copy without ever mutating live [member _tables] records.
static func _build_tech_pool_serialized(tables: Dictionary, copy_tables: bool) -> Dictionary:
	var nat: Dictionary = WorldSimBackend.pack_tech_pool(tables, copy_tables)
	if not nat.is_empty():
		return nat
	var canon_counts: Dictionary = {}
	var canon_defs: Dictionary = {}
	var person_refs: Dictionary = {}  # pid -> {tk -> [canon, has_null_passives]}
	var item_refs: Dictionary = {}    # iid -> [canon, mdef_keys_dict]

	var people_v: Variant = tables.get("people", null)
	if people_v is Dictionary:
		var ptbl: Dictionary = people_v as Dictionary
		for pid in ptbl:
			var pv: Variant = ptbl[pid]
			if not (pv is Dictionary):
				continue
			var p: Dictionary = pv as Dictionary
			var techs_v: Variant = p.get("techniques", null)
			if not (techs_v is Dictionary) or (techs_v as Dictionary).is_empty():
				continue
			var techs: Dictionary = techs_v as Dictionary
			var p_map: Dictionary = {}
			for tk in techs:
				var ev: Variant = techs[tk]
				if not (ev is Dictionary):
					continue
				var ed: Dictionary = ev as Dictionary
				var dv: Variant = ed.get("def", null)
				if not (dv is Dictionary):
					continue
				var dd: Dictionary = dv as Dictionary
				if dd.is_empty() or dd.has("_tref"):
					continue
				var has_np: bool = dd.has("passives") and dd["passives"] == null
				var core: Dictionary = dd
				if has_np:
					core = dd.duplicate(false)
					core.erase("passives")
				if core.is_empty():
					continue
				var canon: String = _canon_tech_key(core)
				var cnt: int = int(canon_counts.get(canon, 0)) + 1
				canon_counts[canon] = cnt
				if cnt == 1:
					canon_defs[canon] = core
				p_map[tk] = [canon, has_np]
			if not p_map.is_empty():
				person_refs[pid] = p_map

	var items_v: Variant = tables.get("items", null)
	if items_v is Dictionary:
		var itbl: Dictionary = items_v as Dictionary
		for iid in itbl:
			var iv: Variant = itbl[iid]
			if not (iv is Dictionary):
				continue
			var it: Dictionary = iv as Dictionary
			if _str_field(it, "kind") != "cong_phap" or it.has("_tref") or not it.has("tech_id"):
				continue
			var mdef: Dictionary = _extract_manual_tech_def(it)
			if mdef.size() < 2:
				continue
			var canon: String = _canon_tech_key(mdef)
			var cnt: int = int(canon_counts.get(canon, 0)) + 1
			canon_counts[canon] = cnt
			if cnt == 1:
				canon_defs[canon] = mdef
			item_refs[iid] = [canon, mdef]

	var shared_keys: Array[String] = []
	for canon_k in canon_counts:
		if int(canon_counts[canon_k]) >= 2:
			shared_keys.append(str(canon_k))
	if shared_keys.is_empty():
		return {"tables": tables.duplicate(true) if copy_tables else tables, "pool": []}

	shared_keys.sort()
	var canon_to_idx: Dictionary = {}
	var tech_pool: Array = []
	tech_pool.resize(shared_keys.size())
	for idx in shared_keys.size():
		var ck: String = shared_keys[idx]
		canon_to_idx[ck] = idx
		var src_def: Dictionary = canon_defs[ck] as Dictionary
		tech_pool[idx] = src_def.duplicate(true) if copy_tables else src_def

	var out_tables: Dictionary = {}
	for t_key in tables:
		var ts: String = str(t_key)
		if ts == "people" and tables[t_key] is Dictionary:
			var src_p: Dictionary = tables[t_key] as Dictionary
			var out_p: Dictionary = {}
			for pid in src_p:
				var raw_p: Variant = src_p[pid]
				if not (raw_p is Dictionary):
					out_p[pid] = raw_p
					continue
				if not person_refs.has(pid):
					out_p[pid] = (raw_p as Dictionary).duplicate(true) if copy_tables else raw_p
					continue
				var p_map: Dictionary = person_refs[pid] as Dictionary
				var any_pooled: bool = false
				for tk in p_map:
					if canon_to_idx.has((p_map[tk] as Array)[0]):
						any_pooled = true
						break
				if not any_pooled:
					out_p[pid] = (raw_p as Dictionary).duplicate(true) if copy_tables else raw_p
					continue
				var p_src: Dictionary = raw_p as Dictionary
				var p_out: Dictionary = p_src.duplicate(true) if copy_tables else p_src.duplicate(false)
				var t_src: Dictionary = p_src["techniques"] as Dictionary
				var t_out: Dictionary = {}
				for tk in t_src:
					var ev: Variant = t_src[tk]
					if p_map.has(tk) and ev is Dictionary:
						var pair: Array = p_map[tk] as Array
						var ck_p: String = str(pair[0])
						if canon_to_idx.has(ck_p):
							var e_out: Dictionary = (
								(ev as Dictionary).duplicate(true) if copy_tables else (ev as Dictionary).duplicate(false)
							)
							if bool(pair[1]):
								e_out["def"] = {"_tref": int(canon_to_idx[ck_p]), "_np": true}
							else:
								e_out["def"] = {"_tref": int(canon_to_idx[ck_p])}
							t_out[tk] = e_out
							continue
					if copy_tables:
						t_out[tk] = ev.duplicate(true) if (ev is Dictionary or ev is Array) else ev
					else:
						t_out[tk] = ev
				p_out["techniques"] = t_out
				out_p[pid] = p_out
			out_tables[t_key] = out_p
		elif ts == "items" and tables[t_key] is Dictionary:
			var src_i: Dictionary = tables[t_key] as Dictionary
			var out_i: Dictionary = {}
			for iid in src_i:
				var raw_i: Variant = src_i[iid]
				if not (raw_i is Dictionary):
					out_i[iid] = raw_i
					continue
				if not item_refs.has(iid):
					out_i[iid] = (raw_i as Dictionary).duplicate(true) if copy_tables else raw_i
					continue
				var ir: Array = item_refs[iid] as Array
				var ck_i: String = str(ir[0])
				if not canon_to_idx.has(ck_i):
					out_i[iid] = (raw_i as Dictionary).duplicate(true) if copy_tables else raw_i
					continue
				var it_src: Dictionary = raw_i as Dictionary
				var extracted_keys: Dictionary = ir[1] as Dictionary
				var i_out: Dictionary = {}
				for fk in it_src:
					if extracted_keys.has(fk):
						continue
					var fv: Variant = it_src[fk]
					if copy_tables and (fv is Dictionary or fv is Array):
						i_out[fk] = fv.duplicate(true)
					else:
						i_out[fk] = fv
				i_out["_tref"] = int(canon_to_idx[ck_i])
				out_i[iid] = i_out
			out_tables[t_key] = out_i
		else:
			var tv: Variant = tables[t_key]
			out_tables[t_key] = (tv as Dictionary).duplicate(true) if (copy_tables and tv is Dictionary) else tv
	return {"tables": out_tables, "pool": tech_pool}


## Transparently expands `_tech_pool` references back into full independent dictionaries
## so runtime gameplay code sees zero shared-mutable-dict aliasing.
## Returns an empty string on success, or a fail-closed error string if any `_tref` is invalid,
## out-of-range, or present when `_tech_pool` is missing/empty (ADR-0011).
static func _expand_tech_pool(db: WorldDB, tech_pool: Array) -> String:
	var nat: Variant = WorldSimBackend.expand_tech_pool(db._tables, tech_pool)
	if nat is String:
		return nat as String
	var pool_size: int = tech_pool.size()
	var ptbl: Dictionary = db._tables.get("people", {}) as Dictionary
	for pid in ptbl:
		var pv: Variant = ptbl[pid]
		if not (pv is Dictionary):
			continue
		var techs_v: Variant = (pv as Dictionary).get("techniques", null)
		if not (techs_v is Dictionary):
			continue
		var techs: Dictionary = techs_v as Dictionary
		for tk in techs:
			var ev: Variant = techs[tk]
			if not (ev is Dictionary):
				continue
			var ed: Dictionary = ev as Dictionary
			var dv: Variant = ed.get("def", null)
			if dv is Dictionary and (dv as Dictionary).has("_tref"):
				var dd: Dictionary = dv as Dictionary
				var raw_tref: Variant = dd["_tref"]
				if not DataRegistry.is_json_int(raw_tref):
					return "Person '%s' technique '%s' has non-integer '_tref'." % [str(pid), str(tk)]
				var tidx: int = int(raw_tref)
				if tidx < 0 or tidx >= pool_size or not (tech_pool[tidx] is Dictionary):
					return "Person '%s' technique '%s' has dangling '_tref' %d (pool size %d)." % [str(pid), str(tk), tidx, pool_size]
				var hydrated: Dictionary = (tech_pool[tidx] as Dictionary).duplicate(true)
				if bool(dd.get("_np", false)):
					hydrated["passives"] = null
				ed["def"] = hydrated
	var itbl: Dictionary = db._tables.get("items", {}) as Dictionary
	for iid in itbl:
		var iv: Variant = itbl[iid]
		if not (iv is Dictionary):
			continue
		var it: Dictionary = iv as Dictionary
		if it.has("_tref"):
			var raw_itref: Variant = it["_tref"]
			if not DataRegistry.is_json_int(raw_itref):
				return "Item '%s' has non-integer '_tref'." % str(iid)
			var itidx: int = int(raw_itref)
			if itidx < 0 or itidx >= pool_size or not (tech_pool[itidx] is Dictionary):
				return "Item '%s' has dangling '_tref' %d (pool size %d)." % [str(iid), itidx, pool_size]
			var tpl: Dictionary = tech_pool[itidx] as Dictionary
			it.erase("_tref")
			for mk in tpl:
				var mv: Variant = tpl[mk]
				if mv is Dictionary:
					it[mk] = (mv as Dictionary).duplicate(true)
				elif mv is Array:
					it[mk] = (mv as Array).duplicate(true)
				else:
					it[mk] = mv
		var idv: Variant = it.get("def", null)
		if idv is Dictionary and (idv as Dictionary).has("_tref"):
			var idd: Dictionary = idv as Dictionary
			var raw_idref: Variant = idd["_tref"]
			if not DataRegistry.is_json_int(raw_idref):
				return "Item '%s' def has non-integer '_tref'." % str(iid)
			var ididx: int = int(raw_idref)
			if ididx < 0 or ididx >= pool_size or not (tech_pool[ididx] is Dictionary):
				return "Item '%s' def has dangling '_tref' %d (pool size %d)." % [str(iid), ididx, pool_size]
			var hydrated_i: Dictionary = (tech_pool[ididx] as Dictionary).duplicate(true)
			if bool(idd.get("_np", false)):
				hydrated_i["passives"] = null
			it["def"] = hydrated_i
	return ""


## Whole database as a JSON-safe Dictionary (`copy_tables = false` avoids peak RAM duplication on disk save).
## Applies backward-compatible `SAVE_VERSION = 3` compaction (omitting default-empty keys on
## `people`/`items`/`events` and deduplicating repeated non-player technique definitions across
## `people` and `cong_phap` `items` into `_tech_defs`) without adding any new `WorldDB.TABLES`
## entry or mutating live records.
func to_dict(copy_tables: bool = true) -> Dictionary:
	flush_econ_fields()
	flush_all_purses()
	flush_all_ages()
	Provinces.flush_values(self)
	_flush_hook_mutex.lock()
	var flush_fns: Array = _flush_hooks.values()
	_flush_hook_mutex.unlock()
	for fn_v in flush_fns:
		if fn_v is Callable and (fn_v as Callable).is_valid():
			(fn_v as Callable).call(self)
	var out_tables: Dictionary = {}
	var tech_defs: Dictionary = {}
	var tid_counts: Dictionary = _count_shared_tech_ids(_tables.people, _tables.items)
	# Compact people first so canonical `_tech_defs` entries come from `people.techniques[*].def`,
	# then compact `items` reusing those shared `_tech_defs` entries across `cong_phap` manuals.
	out_tables["people"] = _compact_people_table(_tables.people, copy_tables, tech_defs, tid_counts)
	var td_sub_list: Array = []; var ll_tk_list: Array = []
	_pack_people_pools(out_tables["people"] as Dictionary, copy_tables, td_sub_list, ll_tk_list)
	var it_out: Dictionary = {}
	var src_items: Dictionary = _tables.items
	for ik in src_items:
		var it_v: Variant = src_items[ik]
		it_out[ik] = (
			_compact_item_record(it_v as Dictionary, copy_tables, tech_defs, tid_counts)
			if it_v is Dictionary
			else it_v
		)
	var item_dedup: Dictionary = _dedup_item_payloads_table(it_out, copy_tables)
	out_tables["items"] = it_out
	var ev_tk_list: Array = []
	var ev_tk_map: Dictionary = {}
	for t in TABLES.keys():
		if t == "people" or t == "items":
			continue
		var src_tbl: Dictionary = _tables[t]
		if t == "events":
			var ev_out: Dictionary = {}
			for ek in src_tbl:
				var ev_v: Variant = src_tbl[ek]
				ev_out[ek] = (
					_compact_event_record(ev_v as Dictionary, copy_tables, ev_tk_list, ev_tk_map)
					if ev_v is Dictionary
					else ev_v
				)
			out_tables[t] = ev_out
		elif t == "world":
			out_tables[t] = _compact_world_table(src_tbl, copy_tables)
		else:
			out_tables[t] = src_tbl.duplicate(true) if copy_tables else src_tbl
	var td_pack: Dictionary = _compact_tech_defs_map(tech_defs, copy_tables)
	var out: Dictionary = {
		"tables": out_tables,
		"next_id": _next_id.duplicate() if copy_tables else _next_id,
	}
	var compact_td: Dictionary = td_pack["tech_defs"] as Dictionary
	var td_shared: Array = td_pack["td_shared"] as Array
	if not compact_td.is_empty():
		out["_tech_defs"] = compact_td
	if not td_shared.is_empty():
		out["_td_shared"] = td_shared
	var cp_defs: Array = item_dedup["cp_defs"] as Array
	var art_defs: Array = item_dedup["art_defs"] as Array
	if not cp_defs.is_empty():
		out["_cp_defs"] = cp_defs
	if not art_defs.is_empty():
		out["_art_defs"] = art_defs
	if not ev_tk_list.is_empty(): out["_ev_tk"] = ev_tk_list
	if not td_sub_list.is_empty(): out["_td_sub"] = td_sub_list
	if not ll_tk_list.is_empty(): out["_ll_tk"] = ll_tk_list
	return out


## Restores from [method to_dict] output, validates records unless [param skip_validation], and rebuilds indexes.
static func from_dict(d: Dictionary, copy_tables: bool = true, skip_validation: bool = false) -> WorldDB:
	var db := WorldDB.new()
	var raw_tables_v: Variant = d.get("tables", null)
	if raw_tables_v != null and not (raw_tables_v is Dictionary):
		push_error("WorldDB.from_dict: 'tables' must be a Dictionary")
	elif raw_tables_v is Dictionary:
		var raw_tables: Dictionary = raw_tables_v
		for t in TABLES.keys():
			if not raw_tables.has(t):
				db._tables[t] = {}
				continue
			var raw_tbl_v: Variant = raw_tables[t]
			if not (raw_tbl_v is Dictionary):
				push_error("WorldDB.from_dict: table '%s' must be a Dictionary" % t)
				db._tables[t] = {}
				continue
			var raw_tbl: Dictionary = raw_tbl_v
			var has_invalid_rec: bool = false
			if not skip_validation:
				for k in raw_tbl:
					if not (raw_tbl[k] is Dictionary):
						push_error("WorldDB.from_dict: non-Dictionary record '%s' in table '%s'" % [str(k), t])
						has_invalid_rec = true
			if not has_invalid_rec:
				db._tables[t] = raw_tbl.duplicate(true) if copy_tables else raw_tbl
			else:
				var clean: Dictionary = {}
				for k in raw_tbl:
					if raw_tbl[k] is Dictionary:
						clean[k] = (raw_tbl[k] as Dictionary).duplicate(true) if copy_tables else raw_tbl[k]
				db._tables[t] = clean
	var raw_pool_v: Variant = d.get("_tech_pool", null)
	if raw_pool_v != null and not (raw_pool_v is Array):
		push_error("WorldDB.from_dict: '_tech_pool' must be an Array")
		return null
	var tech_pool: Array = raw_pool_v as Array if raw_pool_v is Array else []
	if raw_pool_v != null or not d.has("_tech_defs"):
		var pool_err: String = _expand_tech_pool(db, tech_pool)
		if pool_err != "":
			push_error("WorldDB.from_dict: %s" % pool_err)
			return null
	db._living_ok = false
	db._player_id_ok = false
	db._sects_keys_ver += 1; db._regions_keys_ver += 1
	var nid_v: Variant = d.get("next_id", {})
	var nid: Dictionary = nid_v if nid_v is Dictionary else {}
	for t in TABLES.keys():
		db._next_id[t] = maxi(1, _coerce_int(nid.get(t, 1), 1))
	_hydrate_world_ledgers_eras(db._tables.world)
	db._ties_dirty_rids.clear()
	db._ties_removed_rids.clear()
	db._ties_delta_full = true
	for key in db._tables.ties:
		var tr: Variant = db._tables.ties[key]
		if tr is Dictionary and _is_hook_tie(tr as Dictionary):
			var td: Dictionary = tr
			db._tie_meta[str(key)] = [_str_field(td, "a"), _str_field(td, "b"), true]
	var share_defs: bool = not copy_tables
	var tech_defs_v: Variant = d.get("_tech_defs", null)
	var raw_tech_defs: Dictionary = tech_defs_v as Dictionary if tech_defs_v is Dictionary else {}
	var td_shared_v: Variant = d.get("_td_shared", null)
	var td_shared: Array = td_shared_v as Array if td_shared_v is Array else []
	var tech_defs: Dictionary = _hydrate_tech_defs_map(raw_tech_defs, td_shared, share_defs)
	var cp_defs_v: Variant = d.get("_cp_defs", null)
	var cp_defs: Array = cp_defs_v as Array if cp_defs_v is Array else []
	var art_defs_v: Variant = d.get("_art_defs", null)
	var art_defs: Array = art_defs_v as Array if art_defs_v is Array else []
	var ev_tk_v: Variant = d.get("_ev_tk", null)
	var ev_tk: Array = ev_tk_v as Array if ev_tk_v is Array else []
	if not WorldSimBackend.hydrate_events_table(db._tables.events, ev_tk):
		var has_ev_tk: bool = not ev_tk.is_empty()
		var ev_tk_sz: int = ev_tk.size()
		for key in db._tables.events:
			var ev: Variant = db._tables.events[key]
			if not (ev is Dictionary):
				continue
			var ed: Dictionary = ev
			if has_ev_tk and ed.has("_ty"):
				var tyi: int = int(ed["_ty"])
				ed.erase("_ty")
				if tyi >= 0 and tyi < ev_tk_sz and not ed.has("type"):
					ed["type"] = ev_tk[tyi]
			if not ed.has("people"):
				ed["people"] = []
			if not ed.has("places"):
				ed["places"] = []
			if not ed.has("items"):
				ed["items"] = []
			if not ed.has("text"):
				ed["text"] = ""
			var ed_data_v: Variant = ed.get("data", null)
			if ed_data_v is Dictionary:
				var ed_data: Dictionary = ed_data_v as Dictionary
				if has_ev_tk and ed_data.has("_tk"):
					var tki: int = int(ed_data["_tk"]); ed_data.erase("_tk")
					if tki >= 0 and tki < ev_tk_sz and not ed_data.has("text_key"): ed_data["text_key"] = ev_tk[tki]
				if has_ev_tk and ed_data.has("_pr"):
					var pr_arr_v: Variant = ed_data["_pr"]; ed_data.erase("_pr")
					if pr_arr_v is Array and (pr_arr_v as Array).size() == 2:
						var pr_arr: Array = pr_arr_v as Array; var cidi: int = int(pr_arr[0])
						if cidi >= 0 and cidi < ev_tk_sz and not ed_data.has("prose"):
							var sl_v: Variant = pr_arr[1]
							if sl_v is Dictionary:
								var sl_d: Dictionary = sl_v as Dictionary
								if sl_d.has("_oc"):
									var oci: int = int(sl_d["_oc"]); sl_d.erase("_oc")
									if oci >= 0 and oci < ev_tk_sz and not sl_d.has("outcome"): sl_d["outcome"] = ev_tk[oci]
								if sl_d.has("_tt"):
									var tti: int = int(sl_d["_tt"]); sl_d.erase("_tt")
									if tti >= 0 and tti < ev_tk_sz and not sl_d.has("trait_tag"): sl_d["trait_tag"] = ev_tk[tti]
								if sl_d.has("_p0"):
									sl_d.erase("_p0"); var ed_pls0: Array = ed["places"] as Array
									if not ed_pls0.is_empty() and not sl_d.has("place_id"): sl_d["place_id"] = ed_pls0[0]
							ed_data["prose"] = {"comp_id": ev_tk[cidi], "slots": sl_v}
				if ed_data.has("_nf"):
					var nf_m: int = int(ed_data["_nf"]); ed_data.erase("_nf")
					if (nf_m & 1) != 0 and not ed_data.has("news"): ed_data["news"] = true
					if (nf_m & 2) != 0 and not ed_data.has("newsworthy"): ed_data["newsworthy"] = true
					if (nf_m & 4) != 0 and not ed_data.has("chronicle"): ed_data["chronicle"] = true
				if has_ev_tk:
					for pair_h in [["_dk", "kind"], ["_df", "family"], ["_hk", "hook_kind"]]:
						var hk_h: String = pair_h[0]
						if ed_data.has(hk_h):
							var i_h: int = int(ed_data[hk_h]); ed_data.erase(hk_h)
							if i_h >= 0 and i_h < ev_tk_sz and not ed_data.has(pair_h[1]): ed_data[pair_h[1]] = ev_tk[i_h]
				if ed_data.has("_er"):
					var er_m: int = int(ed_data["_er"]); ed_data.erase("_er")
					var ed_ppl_r: Array = ed["people"] as Array; var ed_pls_r: Array = ed["places"] as Array
					if (er_m & 1) != 0 and ed_ppl_r.size() >= 1 and not ed_data.has("a"): ed_data["a"] = ed_ppl_r[0]
					if (er_m & 2) != 0 and ed_ppl_r.size() >= 2 and not ed_data.has("b"): ed_data["b"] = ed_ppl_r[1]
					if (er_m & 4) != 0 and ed_pls_r.size() >= 1 and not ed_data.has("place"): ed_data["place"] = ed_pls_r[0]
				if (has_ev_tk and ed_data.has("_tp_i")) or ed_data.has("_tp_d"):
					var rm_tp_arr: Array = []
					if has_ev_tk and ed_data.has("_tp_i"):
						var tpii: int = int(ed_data["_tp_i"]); ed_data.erase("_tp_i")
						if tpii >= 0 and tpii < ev_tk_sz: rm_tp_arr = Array(str(ev_tk[tpii]).split(",", false))
					elif ed_data.has("_tp_d"):
						var rm_tp_v: Variant = ed_data["_tp_d"]; ed_data.erase("_tp_d")
						if rm_tp_v is Array: rm_tp_arr = rm_tp_v as Array
					var tp_v0: Variant = ed_data.get("text_params", null)
					if not rm_tp_arr.is_empty() and tp_v0 is Dictionary:
						var tp_d: Dictionary = tp_v0 as Dictionary
						for raw_k in rm_tp_arr:
							var ks: String = raw_k as String if raw_k is String else str(raw_k)
							if tp_d.has(ks): continue
							if ks == "year" and ed.has("year"): tp_d[ks] = ed["year"]
							elif ks == "season" and ed.has("season"): tp_d[ks] = ed["season"]
							elif ed_data.has(ks) and ks != "text_key" and ks != "text_params" and ks != "refs": tp_d[ks] = ed_data[ks]
							elif ks.ends_with("_name") and tp_d.has(ks.substr(0, ks.length() - 5)): tp_d[ks] = tp_d[ks.substr(0, ks.length() - 5)]
				if (has_ev_tk and ed_data.has("_rf_i")) or ed_data.has("_rf_d"):
					var rm_rf_arr: Array = []
					if has_ev_tk and ed_data.has("_rf_i"):
						var rfii: int = int(ed_data["_rf_i"]); ed_data.erase("_rf_i")
						if rfii >= 0 and rfii < ev_tk_sz: rm_rf_arr = Array(str(ev_tk[rfii]).split(",", false))
					elif ed_data.has("_rf_d"):
						var rm_rf_v: Variant = ed_data["_rf_d"]; ed_data.erase("_rf_d")
						if rm_rf_v is Array: rm_rf_arr = rm_rf_v as Array
					var rf_v0: Variant = ed_data.get("refs", null); var tp_v1: Variant = ed_data.get("text_params", null)
					if not rm_rf_arr.is_empty() and rf_v0 is Dictionary and tp_v1 is Dictionary:
						var rf_d: Dictionary = rf_v0 as Dictionary; var tp_d2: Dictionary = tp_v1 as Dictionary
						for raw_k in rm_rf_arr:
							var ks: String = raw_k as String if raw_k is String else str(raw_k)
							if not rf_d.has(ks) and tp_d2.has(ks): rf_d[ks] = tp_d2[ks]
			if ed.has("_dt"):
				var dt_mask: int = int(ed["_dt"])
				ed.erase("_dt")
				if ed_data_v is Dictionary:
					var ed_data2: Dictionary = ed_data_v as Dictionary
					if (dt_mask & 1) != 0 and not ed.has("text_key") and ed_data2.has("text_key"):
						ed["text_key"] = ed_data2["text_key"]
					if (dt_mask & 2) != 0 and not ed.has("text_params") and ed_data2.has("text_params"):
						var tp_v: Variant = ed_data2["text_params"]
						ed["text_params"] = tp_v.duplicate(true) if (tp_v is Dictionary or tp_v is Array) else tp_v
	db._event_index_on = db._tables.events.is_empty()
	var has_tech_defs: bool = not tech_defs.is_empty()
	var has_cp_defs: bool = not cp_defs.is_empty()
	var has_art_defs: bool = not art_defs.is_empty()
	var items_tbl_h: Dictionary = db._tables.items
	if not WorldSimBackend.hydrate_items_table(items_tbl_h, tech_defs, cp_defs, art_defs, share_defs):
		var cp_defs_sz: int = cp_defs.size()
		var art_defs_sz: int = art_defs.size()
		# Pre-build merge-ready templates once for share_defs=true so 32k+ deduped items hydrate in
		# a single native C++ Dictionary.merge(tpl, false) call with zero per-item key loops.
		var cp_merge_tpls: Array = []
		var art_merge_tpls: Array = []
		var tref_merge_tpls: Dictionary = {}
		if share_defs:
			if has_cp_defs:
				cp_merge_tpls.resize(cp_defs_sz)
				for ci in cp_defs_sz:
					var cpd_v: Variant = cp_defs[ci]
					if cpd_v is Dictionary:
						var m_cp: Dictionary = (cpd_v as Dictionary).duplicate(false)
						m_cp["kind"] = "cong_phap"
						for ak in _CONG_PHAP_EMPTY_ARRS:
							if not m_cp.has(ak):
								m_cp[ak] = []
						cp_merge_tpls[ci] = m_cp
			if has_art_defs:
				art_merge_tpls.resize(art_defs_sz)
				for ai in art_defs_sz:
					var ard_v: Variant = art_defs[ai]
					if ard_v is Dictionary:
						var m_art: Dictionary = (ard_v as Dictionary).duplicate(false)
						m_art["kind"] = "artifact"
						if not m_art.has("affixes"):
							m_art["affixes"] = []
						art_merge_tpls[ai] = m_art
		for key in items_tbl_h:
			var it_v: Variant = items_tbl_h[key]
			if not (it_v is Dictionary): continue
			var it: Dictionary = it_v as Dictionary
			if has_cp_defs and it.has("_cp"):
				var cpi: int = int(it["_cp"]); it.erase("_cp")
				if share_defs and cpi >= 0 and cpi < cp_defs_sz and cp_merge_tpls[cpi] is Dictionary: it.merge(cp_merge_tpls[cpi] as Dictionary, false); continue
				if not it.has("kind"): it["kind"] = "cong_phap"
				if cpi >= 0 and cpi < cp_defs_sz and cp_defs[cpi] is Dictionary:
					var cpd: Dictionary = cp_defs[cpi] as Dictionary
					for fk in cpd:
						if not it.has(fk):
							var cv: Variant = cpd[fk]; it[fk] = cv.duplicate(true) if (cv is Dictionary or cv is Array) else cv
				for ak in _CONG_PHAP_EMPTY_ARRS:
					if not it.has(ak): it[ak] = []
				continue
			if has_art_defs and it.has("_ad"):
				var adi: int = int(it["_ad"]); it.erase("_ad")
				if share_defs and adi >= 0 and adi < art_defs_sz and art_merge_tpls[adi] is Dictionary: it.merge(art_merge_tpls[adi] as Dictionary, false); continue
				if not it.has("kind"): it["kind"] = "artifact"
				if adi >= 0 and adi < art_defs_sz and art_defs[adi] is Dictionary:
					var ard: Dictionary = art_defs[adi] as Dictionary
					for fk in ard:
						if not it.has(fk):
							var av: Variant = ard[fk]; it[fk] = av.duplicate(true) if (av is Dictionary or av is Array) else av
				if not it.has("affixes"): it["affixes"] = []
				continue
			if has_tech_defs and it.has("_tref"):
				var tref_id: String = str(it["_tref"]); it.erase("_tref"); var tm: int = -1
				if it.has("_tm"): tm = int(it["_tm"]); it.erase("_tm")
				if share_defs and tm < 0:
					var mt_v: Variant = tref_merge_tpls.get(tref_id, null)
					if mt_v == null:
						var cdef_v0: Variant = tech_defs.get(tref_id, null)
						if cdef_v0 is Dictionary:
							var cdef0: Dictionary = cdef_v0 as Dictionary; var mt_d: Dictionary = {"kind": "cong_phap", "tech_id": tref_id}
							for fk in _TECH_DEF_ITEM_FIELDS:
								if cdef0.has(fk): mt_d[fk] = cdef0[fk]
							for ak in _CONG_PHAP_EMPTY_ARRS:
								if not mt_d.has(ak): mt_d[ak] = []
							tref_merge_tpls[tref_id] = mt_d; mt_v = mt_d
					if mt_v is Dictionary: it.merge(mt_v as Dictionary, false); continue
				if not it.has("kind"): it["kind"] = "cong_phap"
				if not it.has("tech_id"): it["tech_id"] = tref_id
				var cdef_v: Variant = tech_defs.get(tref_id, null)
				if cdef_v is Dictionary:
					var cdef: Dictionary = cdef_v as Dictionary
					for idx in _TECH_DEF_ITEM_FIELDS.size():
						if tm >= 0 and (tm & (1 << idx)) == 0: continue
						var fk: String = _TECH_DEF_ITEM_FIELDS[idx]
						if not it.has(fk) and cdef.has(fk):
							var cv: Variant = cdef[fk]; it[fk] = cv if share_defs else (cv.duplicate(true) if (cv is Dictionary or cv is Array) else cv)
				for ak in _CONG_PHAP_EMPTY_ARRS:
					if not it.has(ak): it[ak] = []
				continue
			var kind_v: Variant = it.get("kind", "")
			if kind_v is String:
				var kind_s: String = kind_v as String
				if kind_s == "cong_phap":
					for ak in _CONG_PHAP_EMPTY_ARRS:
						if not it.has(ak):
							it[ak] = []
				elif kind_s == "artifact":
					if not it.has("affixes"):
						it["affixes"] = []
	for key in db._tables.auctions:
		if db._tables.auctions[key] is Dictionary:
			_normalize_auction_record(db._tables.auctions[key] as Dictionary)
	for key in db._tables.great_projects:
		if db._tables.great_projects[key] is Dictionary:
			_normalize_great_project_record(db._tables.great_projects[key] as Dictionary, str(key))
	var people_tbl_h: Dictionary = db._tables.people
	var td_sub_h: Array = d.get("_td_sub", []) as Array if d.get("_td_sub", null) is Array else []
	var ll_tk_h: Array = d.get("_ll_tk", []) as Array if d.get("_ll_tk", null) is Array else []
	var nat_ppl_ok: bool = false
	if not td_sub_h.is_empty() or not ll_tk_h.is_empty():
		var core_hp: RefCounted = WorldSimBackend.get_core() if WorldSimBackend.is_native_available() else null
		if core_hp != null and core_hp.has_method(&"hydrate_people_table"):
			core_hp.call(&"hydrate_people_table", people_tbl_h, tech_defs, share_defs, {"_td_sub": td_sub_h, "_ll_tk": ll_tk_h})
			nat_ppl_ok = true
	else: nat_ppl_ok = WorldSimBackend.hydrate_people_table(people_tbl_h, tech_defs, share_defs)
	if not nat_ppl_ok:
		for key in people_tbl_h:
			var pv: Variant = people_tbl_h[key]
			if typeof(pv) == TYPE_DICTIONARY:
				var person: Dictionary = pv as Dictionary
				_hydrate_person_sm_bits(person)
				if person.get("alive") == false and (person.get("compacted") == true or person.get("cast_compacted") == true):
					if person.has("memories"): _hydrate_person_memories(person)
					if person.has("life_ledger"): _hydrate_person_life_ledger(person, ll_tk_h)
					if person.get("cast_compacted") == true: _restore_dead_legend_header(person, {})
					if not person.has("level"): person["level"] = maxi(1, int(person.get("realm_index", 0)) * 10 + 1)
					if not person.has("techniques"): person["techniques"] = {}
					if not person.has("tree_baseline"): person["tree_baseline"] = "v5"
					continue
				_hydrate_person_compact_fields(person, ll_tk_h)
				if has_tech_defs or not td_sub_h.is_empty() or person.has("techniques"): _hydrate_person_tech_defs(person, tech_defs, share_defs, td_sub_h)
				_normalize_person_gp_fields(person)
				_normalize_person_int_fields(person)
	if db._tables.world.has(NPC_ARCS_RECORD_ID) and db._tables.world[NPC_ARCS_RECORD_ID] is Dictionary:
		_normalize_npc_arcs_record(db._tables.world[NPC_ARCS_RECORD_ID] as Dictionary)
	return db


static func _hydrate_tech_defs_map(raw_td: Dictionary, td_shared: Array, share_defs: bool) -> Dictionary:
	if raw_td.is_empty():
		return {}
	var has_shared: bool = not td_shared.is_empty()
	var shared_sz: int = td_shared.size()
	var out: Dictionary = {}
	for raw_tid in raw_td:
		var dv: Variant = raw_td[raw_tid]
		if not (dv is Dictionary):
			continue
		var d: Dictionary = (dv as Dictionary) if share_defs else (dv as Dictionary).duplicate(true)
		if has_shared and d.has("_s"):
			var si: int = int(d["_s"])
			d.erase("_s")
			if si >= 0 and si < shared_sz and td_shared[si] is Dictionary:
				var sd: Dictionary = td_shared[si] as Dictionary
				if share_defs:
					d.merge(sd, false)
				else:
					for fk in sd:
						if not d.has(fk):
							var sv: Variant = sd[fk]
							d[fk] = sv.duplicate(true) if (sv is Dictionary or sv is Array) else sv
		var tid_s: String = raw_tid as String if raw_tid is String else str(raw_tid)
		if not d.has("tech_id"):
			d["tech_id"] = tid_s
		out[tid_s] = d
	return out


static func _pack_person_memories(mems: Array, copy_tables: bool) -> Array:
	var out: Array = []
	out.resize(mems.size())
	for i in mems.size():
		var mv: Variant = mems[i]
		if mv is Dictionary:
			var md: Dictionary = mv as Dictionary
			if md.has("yr") and md.has("s") and md.has("kind"):
				var known_sz: int = 3
				var has_ref: bool = md.has("ref_id")
				if has_ref:
					known_sz += 1
				var has_params: bool = md.has("params")
				if has_params:
					known_sz += 1
				var has_key: bool = md.has("key")
				if has_key:
					known_sz += 1
				if md.size() == known_sz:
					var yr_v: Variant = md["yr"]
					var s_v: Variant = md["s"]
					var k_v: Variant = md["kind"]
					if has_key:
						var p_v: Variant = md["params"] if has_params else null
						if copy_tables and p_v is Dictionary:
							p_v = (p_v as Dictionary).duplicate(true)
						out[i] = [yr_v, s_v, k_v, md["ref_id"] if has_ref else null, p_v, md["key"]]
					elif has_params:
						var p_v2: Variant = md["params"]
						if copy_tables and p_v2 is Dictionary:
							p_v2 = (p_v2 as Dictionary).duplicate(true)
						out[i] = [yr_v, s_v, k_v, md["ref_id"] if has_ref else null, p_v2]
					elif has_ref:
						out[i] = [yr_v, s_v, k_v, md["ref_id"]]
					else:
						out[i] = [yr_v, s_v, k_v]
					continue
		out[i] = mv.duplicate(true) if (copy_tables and (mv is Dictionary or mv is Array)) else mv
	return out


static func _hydrate_person_memories(person: Dictionary) -> void:
	var mems_v: Variant = person.get("memories")
	if typeof(mems_v) != TYPE_ARRAY:
		return
	var mems: Array = mems_v as Array
	for i in mems.size():
		var mv: Variant = mems[i]
		if typeof(mv) == TYPE_ARRAY:
			var a: Array = mv as Array
			var sz: int = a.size()
			if sz == 4:
				var r4: Variant = a[3]
				var d4: Dictionary = {"yr": int(a[0]), "s": int(a[1]), "kind": a[2] if typeof(a[2]) == TYPE_STRING else str(a[2])}
				if r4 != null: d4["ref_id"] = r4 if typeof(r4) == TYPE_STRING else str(r4)
				mems[i] = d4
			elif sz == 5:
				var r5: Variant = a[3]; var p5: Variant = a[4]
				var d5: Dictionary = {"yr": int(a[0]), "s": int(a[1]), "kind": a[2] if typeof(a[2]) == TYPE_STRING else str(a[2])}
				if r5 != null: d5["ref_id"] = r5 if typeof(r5) == TYPE_STRING else str(r5)
				if typeof(p5) == TYPE_DICTIONARY: d5["params"] = p5
				mems[i] = d5
			elif sz == 3:
				mems[i] = {"yr": int(a[0]), "s": int(a[1]), "kind": a[2] if typeof(a[2]) == TYPE_STRING else str(a[2])}
			elif sz == 6:
				var d6: Dictionary = {"yr": int(a[0]), "s": int(a[1]), "kind": a[2] if typeof(a[2]) == TYPE_STRING else str(a[2])}
				var r6: Variant = a[3]; var p6: Variant = a[4]; var k6: Variant = a[5]
				if r6 != null: d6["ref_id"] = r6 if typeof(r6) == TYPE_STRING else str(r6)
				if typeof(p6) == TYPE_DICTIONARY: d6["params"] = p6
				if k6 != null: d6["key"] = k6 if typeof(k6) == TYPE_STRING else str(k6)
				mems[i] = d6


static func _pack_person_life_ledger(ledger: Array) -> Array:
	var out: Array = []
	out.resize(ledger.size())
	for i in ledger.size():
		var lv: Variant = ledger[i]
		if lv is Dictionary:
			var ld: Dictionary = lv as Dictionary
			if ld.has("y") and ld.has("sn") and ld.has("kind"):
				var kind_s: String = str(ld["kind"])
				var row: Array
				if _LIFE_LEDGER_KIND_TO_CODE.has(kind_s):
					# Compact integer-coded format: frequently-populated fields first so
					# trailing empty strings (`other_id`, `other_name`, `item_name`) trim away.
					row = [
						int(ld["y"]),
						int(ld["sn"]),
						int(_LIFE_LEDGER_KIND_TO_CODE[kind_s]),
						str(ld.get("ev_id", "")),
						str(ld.get("place_id", "")),
						str(ld.get("sect_id", "")),
						str(ld.get("detail", "")),
						str(ld.get("other_id", "")),
						str(ld.get("other_name", "")),
						str(ld.get("item_name", "")),
					]
				else:
					# Fallback legacy string-kind order for any custom/non-canonical kind.
					row = [
						int(ld["y"]),
						int(ld["sn"]),
						kind_s,
						str(ld.get("other_id", "")),
						str(ld.get("other_name", "")),
						str(ld.get("place_id", "")),
						str(ld.get("sect_id", "")),
						str(ld.get("item_name", "")),
						str(ld.get("detail", "")),
						str(ld.get("ev_id", "")),
					]
				var end_sz: int = row.size()
				while end_sz > 3 and str(row[end_sz - 1]) == "":
					end_sz -= 1
				if end_sz < row.size():
					row.resize(end_sz)
				out[i] = row
				continue
		out[i] = lv.duplicate(true) if (lv is Dictionary or lv is Array) else lv
	return out


static func _pack_people_pools(out_people: Dictionary, copy_tables: bool, td_sub_out: Array, ll_tk_out: Array) -> void:
	var sub_cnt := {}; var sub_val := {}; var ll_cnt := {}
	for pid in out_people:
		var pv: Variant = out_people[pid]
		if not (pv is Dictionary): continue
		var p: Dictionary = pv as Dictionary
		var is_dead_stub: bool = p.get("alive") == false and (p.get("compacted") == true or p.get("cast_compacted") == true)
		var tv: Variant = null if is_dead_stub else p.get("techniques", null)
		if tv is Dictionary:
			for tk in tv as Dictionary:
				var ev: Variant = (tv as Dictionary)[tk]
				if ev is Dictionary and (ev as Dictionary).get("def", null) is Dictionary:
					var dd: Dictionary = (ev as Dictionary)["def"] as Dictionary
					for fk in ["abilities", "bonuses", "names"]:
						if dd.has(fk) and not (dd[fk] is Array and (dd[fk] as Array).is_empty()):
							var sg: String = _canon_sig(dd[fk]); sub_cnt[sg] = int(sub_cnt.get(sg, 0)) + 1
							if not sub_val.has(sg): sub_val[sg] = dd[fk]
		var llv: Variant = p.get("life_ledger", null)
		if llv is Array:
			for rv in llv as Array:
				if rv is Array and (rv as Array).size() >= 5 and typeof((rv as Array)[2]) in [TYPE_INT, TYPE_FLOAT]:
					for ci in range(4, (rv as Array).size()):
						var sv: Variant = (rv as Array)[ci]
						if sv is String and (sv as String).length() >= 4: ll_cnt[sv] = int(ll_cnt.get(sv, 0)) + 1
	var sub_idx := {}; var ll_idx := {}
	for sg in sub_cnt:
		if int(sub_cnt[sg]) >= 2 and str(sg).to_utf8_buffer().size() > 6:
			sub_idx[sg] = td_sub_out.size(); td_sub_out.append(sub_val[sg].duplicate(true) if (copy_tables and (sub_val[sg] is Array or sub_val[sg] is Dictionary)) else sub_val[sg])
	for s_l in ll_cnt:
		if int(ll_cnt[s_l]) >= 2 and str(s_l).to_utf8_buffer().size() > 4:
			ll_idx[s_l] = ll_tk_out.size(); ll_tk_out.append(s_l)
	if sub_idx.is_empty() and ll_idx.is_empty(): return
	for pid in out_people:
		var pv: Variant = out_people[pid]
		if not (pv is Dictionary): continue
		var p: Dictionary = pv as Dictionary
		var is_dead_stub: bool = p.get("alive") == false and (p.get("compacted") == true or p.get("cast_compacted") == true)
		var tv: Variant = null if is_dead_stub else p.get("techniques", null)
		if not sub_idx.is_empty() and tv is Dictionary:
			var t_mut: Dictionary = tv as Dictionary; var t_cp: bool = false
			for tk in (tv as Dictionary):
				var ev: Variant = (tv as Dictionary)[tk]
				if ev is Dictionary and (ev as Dictionary).get("def", null) is Dictionary:
					var dd: Dictionary = (ev as Dictionary)["def"] as Dictionary; var d_mut: Dictionary = dd; var d_chg: bool = false
					for pair in [["abilities", "_ab"], ["bonuses", "_bn"], ["names", "_nm"]]:
						var fk: String = pair[0]
						if dd.has(fk) and not (dd[fk] is Array and (dd[fk] as Array).is_empty()):
							var sg2: String = _canon_sig(dd[fk])
							if sub_idx.has(sg2):
								if not d_chg: d_mut = dd.duplicate(false); d_chg = true
								d_mut.erase(fk); d_mut[pair[1]] = int(sub_idx[sg2])
					if d_chg:
						if not t_cp: t_mut = (tv as Dictionary).duplicate(false); t_cp = true
						var e_mut: Dictionary = (ev as Dictionary).duplicate(false); e_mut["def"] = d_mut; t_mut[tk] = e_mut
			if t_cp: p["techniques"] = t_mut
		var llv: Variant = p.get("life_ledger", null)
		if not ll_idx.is_empty() and llv is Array:
			var lla: Array = llv as Array; var ll_cp: Array = []; var ll_chg: bool = false
			for ri in lla.size():
				var rv: Variant = lla[ri]
				if rv is Array and (rv as Array).size() >= 5 and typeof((rv as Array)[2]) in [TYPE_INT, TYPE_FLOAT]:
					var ra: Array = rv as Array; var r_chg: bool = false; var r_mut: Array = ra
					for ci in range(4, ra.size()):
						var sv: Variant = ra[ci]
						if sv is String and ll_idx.has(sv):
							if not r_chg: r_mut = ra.duplicate(false); r_chg = true
							r_mut[ci] = int(ll_idx[sv])
					if r_chg:
						if not ll_chg: ll_cp = lla.duplicate(false); ll_chg = true
						ll_cp[ri] = r_mut
			if ll_chg: p["life_ledger"] = ll_cp


static func _hydrate_person_sm_bits(person: Dictionary) -> void:
	if not person.has("_sm"): return
	var sm: int = int(person["_sm"]); person.erase("_sm")
	if (sm & 1) != 0 and not person.has("created_by"): person["created_by"] = "worldgen"
	if (sm & 2) != 0 and not person.has("death_cause"): person["death_cause"] = "Thọ nguyên cạn kiệt"
	if (sm & 4) != 0 and not person.has("gender"): person["gender"] = "male"
	elif (sm & 8) != 0 and not person.has("gender"): person["gender"] = "female"
	if (sm & 16) != 0 and not person.has("compacted"): person["compacted"] = true
	if (sm & 32) != 0 and not person.has("sect_rank"): person["sect_rank"] = "ngoai_mon"
	elif (sm & 64) != 0 and not person.has("sect_rank"): person["sect_rank"] = "noi_mon"
	if (sm & 128) != 0 and not person.has("home_id"): person["home_id"] = ""
	if (sm & 256) != 0 and not person.has("has_ledger_or_biography_milestone"): person["has_ledger_or_biography_milestone"] = true
	if (sm & 512) != 0 and not person.has("cast_compacted"): person["cast_compacted"] = true


static func _hydrate_person_life_ledger(person: Dictionary, ll_tk: Array = []) -> void:
	var ll_v: Variant = person.get("life_ledger")
	if typeof(ll_v) != TYPE_ARRAY:
		return
	var ll: Array = ll_v as Array
	var n_kinds: int = _LIFE_LEDGER_PACK_KINDS.size()
	var n_ll_tk: int = ll_tk.size()
	var str_at := func(a: Array, sz: int, idx: int) -> String:
		if idx >= sz or a[idx] == null: return ""
		var av: Variant = a[idx]
		if idx >= 4 and n_ll_tk > 0 and (typeof(av) == TYPE_INT or (typeof(av) == TYPE_FLOAT and is_finite(float(av)) and float(av) == floor(float(av)))):
			var ti: int = int(av)
			if ti >= 0 and ti < n_ll_tk: return str(ll_tk[ti])
		return av if typeof(av) == TYPE_STRING else str(av)
	for i in ll.size():
		var lv: Variant = ll[i]
		if typeof(lv) == TYPE_ARRAY:
			var a: Array = lv as Array; var sz: int = a.size()
			if sz >= 3:
				var k_raw: Variant = a[2]
				if typeof(k_raw) == TYPE_INT or typeof(k_raw) == TYPE_FLOAT:
					var ki: int = int(k_raw); var k_str: String = _LIFE_LEDGER_PACK_KINDS[ki] if (ki >= 0 and ki < n_kinds) else str(ki)
					ll[i] = {"y": int(a[0]), "sn": int(a[1]), "kind": k_str, "other_id": str_at.call(a, sz, 7), "other_name": str_at.call(a, sz, 8), "place_id": str_at.call(a, sz, 4), "sect_id": str_at.call(a, sz, 5), "item_name": str_at.call(a, sz, 9), "detail": str_at.call(a, sz, 6), "ev_id": str_at.call(a, sz, 3)}
				else:
					ll[i] = {"y": int(a[0]), "sn": int(a[1]), "kind": k_raw if typeof(k_raw) == TYPE_STRING else str(k_raw), "other_id": str_at.call(a, sz, 3), "other_name": str_at.call(a, sz, 4), "place_id": str_at.call(a, sz, 5), "sect_id": str_at.call(a, sz, 6), "item_name": str_at.call(a, sz, 7), "detail": str_at.call(a, sz, 8), "ev_id": str_at.call(a, sz, 9)}


static func _hydrate_person_compact_fields(person: Dictionary, ll_tk: Array = []) -> void:
	if person.has("memories"): _hydrate_person_memories(person)
	if person.has("life_ledger"): _hydrate_person_life_ledger(person, ll_tk)
	var tn_s_v: Variant = person.get("tree_nodes", null)
	if tn_s_v is String:
		var raw_tn: PackedByteArray = Marshalls.base64_to_raw(tn_s_v as String)
		if (raw_tn.size() & 1) == 0 and raw_tn.size() > 0:
			var dec_tn: Array = []; var nn: int = raw_tn.size() >> 1; dec_tn.resize(nn)
			for ni in nn: dec_tn[ni] = raw_tn.decode_u16(ni * 2)
			person["tree_nodes"] = dec_tn
	var tp_v: Variant = person.get("thien_phu", null)
	if tp_v is Array and (tp_v as Array).size() == 6:
		var tp_arr: Array = tp_v as Array
		person["thien_phu"] = {
			"ngo_tinh": tp_arr[0],
			"can_cot": tp_arr[1],
			"than_hon": tp_arr[2],
			"khi_van": tp_arr[3],
			"dao_tam": tp_arr[4],
			"mi_luc": tp_arr[5],
		}
	var nt_v: Variant = person.get("npc_traits", null)
	if nt_v is Dictionary and (nt_v as Dictionary).has("_nm"):
		var nt_d: Dictionary = nt_v as Dictionary
		var nm: int = int(nt_d["_nm"])
		nt_d.erase("_nm")
		for i in _NPC_TRAITS_EMPTY_ARR_KEYS.size():
			if (nm & (1 << i)) != 0 and not nt_d.has(_NPC_TRAITS_EMPTY_ARR_KEYS[i]):
				nt_d[_NPC_TRAITS_EMPTY_ARR_KEYS[i]] = []
		if (nm & (1 << 5)) != 0 and not nt_d.has("coping"):
			nt_d["coping"] = {}
	var lc_v: Variant = person.get("linh_can", null)
	if lc_v is Dictionary:
		var lc_d: Dictionary = lc_v as Dictionary
		if lc_d.has("_lm"):
			var lm: int = int(lc_d["_lm"])
			lc_d.erase("_lm")
			if (lm & 1) != 0 and not lc_d.has("variants"):
				lc_d["variants"] = {}
			if (lm & 2) != 0 and not lc_d.has("declined"):
				lc_d["declined"] = []
			if (lm & 4) != 0 and not lc_d.has("rolled"):
				lc_d["rolled"] = []
		elif lc_d.has("rolled") and not lc_d.has("variants"):
			lc_d["variants"] = {}
	var ag_v: Variant = person.get("agent", null)
	if ag_v is Dictionary and (ag_v as Dictionary).has("_am"):
		var ag_d: Dictionary = ag_v as Dictionary
		var am: int = int(ag_d["_am"])
		ag_d.erase("_am")
		if (am & 1) != 0 and not ag_d.has("ambitions"):
			ag_d["ambitions"] = []
		if (am & 2) != 0 and not ag_d.has("arc_id"):
			ag_d["arc_id"] = ""
		if (am & 4) != 0 and not ag_d.has("goal_cooldowns"):
			ag_d["goal_cooldowns"] = {}
		if (am & 8) != 0 and not ag_d.has("visited_cycle_ids"):
			ag_d["visited_cycle_ids"] = []
		if (am & 16) != 0 and not ag_d.has("last_notable_season"):
			ag_d["last_notable_season"] = -1
		if (am & 32) != 0 and not ag_d.has("promoted_season"):
			ag_d["promoted_season"] = -1
		if (am & 64) != 0 and not ag_d.has("state"):
			ag_d["state"] = "IDLE_CULTIVATING"
		if (am & 128) != 0 and not ag_d.has("sticky_tier"):
			ag_d["sticky_tier"] = 2
		if (am & 256) != 0 and not ag_d.has("tier"):
			ag_d["tier"] = 2


static func _restore_item_defaults(
	it: Dictionary,
	tech_defs: Dictionary = {},
	share_defs: bool = false,
	cp_defs: Array = [],
	art_defs: Array = []
) -> void:
	if it.has("_cp"):
		var cpi: int = int(it["_cp"])
		it.erase("_cp")
		if not it.has("kind"):
			it["kind"] = "cong_phap"
		if cpi >= 0 and cpi < cp_defs.size() and cp_defs[cpi] is Dictionary:
			var cpd: Dictionary = cp_defs[cpi] as Dictionary
			for fk in cpd:
				if not it.has(fk):
					var cv: Variant = cpd[fk]
					it[fk] = cv if share_defs else (cv.duplicate(true) if (cv is Dictionary or cv is Array) else cv)
	if it.has("_ad"):
		var adi: int = int(it["_ad"])
		it.erase("_ad")
		if not it.has("kind"):
			it["kind"] = "artifact"
		if adi >= 0 and adi < art_defs.size() and art_defs[adi] is Dictionary:
			var ard: Dictionary = art_defs[adi] as Dictionary
			for fk in ard:
				if not it.has(fk):
					var av: Variant = ard[fk]
					it[fk] = av if share_defs else (av.duplicate(true) if (av is Dictionary or av is Array) else av)
	if it.has("_tref"):
		var tref_id: String = str(it["_tref"])
		it.erase("_tref")
		if not it.has("kind"):
			it["kind"] = "cong_phap"
		var tm: int = int(it["_tm"]) if it.has("_tm") else -1
		if it.has("_tm"):
			it.erase("_tm")
		if not it.has("tech_id"):
			it["tech_id"] = tref_id
		if not tech_defs.is_empty() and tech_defs.has(tref_id) and tech_defs[tref_id] is Dictionary:
			var cdef: Dictionary = tech_defs[tref_id] as Dictionary
			for idx in _TECH_DEF_ITEM_FIELDS.size():
				if tm >= 0 and (tm & (1 << idx)) == 0:
					continue
				var fk: String = _TECH_DEF_ITEM_FIELDS[idx]
				if not it.has(fk) and cdef.has(fk):
					var cv: Variant = cdef[fk]
					it[fk] = cv if share_defs else (cv.duplicate(true) if (cv is Dictionary or cv is Array) else cv)
	var kind: String = _str_field(it, "kind")
	if kind == "cong_phap":
		for ak in ["bonuses", "passives", "abilities", "seal_clusters"]:
			if not it.has(ak):
				it[ak] = []
	elif kind == "artifact":
		if not it.has("affixes"):
			it["affixes"] = []


static func _hydrate_person_tech_defs(person: Dictionary, tech_defs: Dictionary, share_defs: bool = false, td_sub: Array = []) -> void:
	var techs_v: Variant = person.get("techniques", null)
	if not (techs_v is Dictionary): return
	var techs: Dictionary = techs_v as Dictionary; var td_sub_sz: int = td_sub.size()
	for tk in techs:
		var entry_v: Variant = techs[tk]
		if (typeof(entry_v) == TYPE_INT or (typeof(entry_v) == TYPE_FLOAT and is_finite(float(entry_v)) and float(entry_v) == floor(float(entry_v)))) and tech_defs.has(tk) and tech_defs[tk] is Dictionary:
			techs[tk] = {"def": tech_defs[tk] if share_defs else (tech_defs[tk] as Dictionary).duplicate(true), "layer": int(entry_v), "mastery": 0.0, "seal_seasons": 0}
		elif entry_v is Dictionary:
			var ed: Dictionary = entry_v as Dictionary
			if ed.has("def_ref") and not ed.has("def"):
				var ref_id: String = str(ed["def_ref"])
				if tech_defs.has(ref_id) and tech_defs[ref_id] is Dictionary:
					ed["def"] = tech_defs[ref_id] if share_defs else (tech_defs[ref_id] as Dictionary).duplicate(true); ed.erase("def_ref")
			var tf: int = 0
			if ed.has("_tf"):
				tf = int(ed["_tf"]); ed.erase("_tf")
				if (tf & 1) != 0 and not ed.has("mastery"): ed["mastery"] = 0.0
				if (tf & 2) != 0 and not ed.has("seal_seasons"): ed["seal_seasons"] = 0
			var dv_i: Variant = ed.get("def", null)
			if dv_i is Dictionary:
				var dd_i: Dictionary = dv_i as Dictionary
				if (tf & 4) != 0 and not dd_i.has("tech_id"): dd_i["tech_id"] = tk
				if (tf & 8) != 0 and not dd_i.has("seal_clusters"): dd_i["seal_clusters"] = []
				if td_sub_sz > 0:
					for pair in [["_ab", "abilities"], ["_bn", "bonuses"], ["_nm", "names"]]:
						var rk: String = pair[0]; var tk_out: String = pair[1]
						if dd_i.has(rk):
							var si: int = int(dd_i[rk]); dd_i.erase(rk)
							if si >= 0 and si < td_sub_sz and not dd_i.has(tk_out):
								var sv: Variant = td_sub[si]
								dd_i[tk_out] = sv if (share_defs or not (sv is Array or sv is Dictionary)) else sv.duplicate(true)


static func _hydrate_compacted_dead_person(person: Dictionary) -> void:
	if bool(person.get("alive", true)):
		return
	if not bool(person.get("compacted", false)) and not bool(person.get("cast_compacted", false)):
		return
	_hydrate_person_memories(person)
	_hydrate_person_life_ledger(person)
	if bool(person.get("cast_compacted", false)) and person.has("life_ledger"):
		_restore_dead_legend_header(person, {})
	# Prevent SessionPersistence.load_dict() from running legacy ladder/tech/tree reallocation
	# migrations across thousands of dead compacted stubs on every load.
	if not person.has("level"):
		person["level"] = maxi(1, int(person.get("realm_index", 0)) * 10 + 1)
	if not person.has("techniques"):
		person["techniques"] = {}
	if not person.has("tree_baseline"):
		person["tree_baseline"] = "v5"


const _GREAT_PROJECT_INT_FIELDS: Array[String] = [
	"continent_id", "stage", "refinement", "damaged_stage", "target_cost",
	"pool_lt", "player_pledged_stage", "seasons_left", "unpaid_seasons", "completed_year",
]
const _AUCTION_INT_FIELDS: Array[String] = [
	"fire_season", "announce_season", "settled_season", "reserve", "reserved_listing_fee",
	"hammer", "v_appraised", "listing_fee", "year", "season",
]


static func _coerce_int(v: Variant, fallback: int) -> int:
	if typeof(v) in [TYPE_INT, TYPE_FLOAT]:
		return int(v)
	if v is String and (v as String).is_valid_int():
		return (v as String).to_int()
	return fallback


static func _coerce_int_dict(raw_v: Variant, clamp_zero: bool) -> Dictionary:
	var out: Dictionary = {}
	if raw_v is Dictionary:
		for k in (raw_v as Dictionary).keys():
			var ks: String = str(k)
			var val: Variant = (raw_v as Dictionary)[k]
			if ks != "" and typeof(val) in [TYPE_INT, TYPE_FLOAT]:
				out[ks] = maxi(0, int(val)) if clamp_zero else int(val)
	return out


static func _coerce_float_arr_to_int(arr: Array) -> void:
	for i in range(arr.size()):
		if typeof(arr[i]) == TYPE_FLOAT:
			arr[i] = int(arr[i])


static func _normalize_great_project_record(rec: Dictionary, table_key: String) -> void:
	var pid: String = str(rec.get("place_id", rec.get("id", table_key)))
	rec["id"] = pid
	rec["place_id"] = pid
	for k in _GREAT_PROJECT_INT_FIELDS:
		if rec.has(k):
			var v: Variant = rec[k]
			if typeof(v) in [TYPE_INT, TYPE_FLOAT]:
				rec[k] = int(v)
			elif v is String and (v as String).is_valid_int():
				rec[k] = (v as String).to_int()
		else:
			rec[k] = -1 if k == "continent_id" else 0
	var clean_patrons: Dictionary = {}
	var raw_patrons: Variant = rec.get("patron_ids", null)
	if raw_patrons is Dictionary:
		for pk in (raw_patrons as Dictionary).keys():
			if bool((raw_patrons as Dictionary)[pk]):
				clean_patrons[str(pk)] = true
	rec["patron_ids"] = clean_patrons
	rec["pledges_total"] = _coerce_int_dict(rec.get("pledges_total", null), true)
	for opt_k in ["pending_npc_alloc", "pending_upkeep"]:
		if rec.has(opt_k):
			var oi: int = _coerce_int(rec[opt_k], 0)
			if oi == 0:
				rec.erase(opt_k)
			else:
				rec[opt_k] = oi


static func _normalize_person_gp_fields(rec: Dictionary) -> void:
	var is_living_player: bool = bool(rec.get("is_player", false)) and bool(rec.get("alive", true))
	if not is_living_player and not rec.has("gp_st_season") and not rec.has("gp_st_raw_used"):
		return
	var sv: Variant = rec.get("gp_st_season", -1)
	rec["gp_st_season"] = int(sv) if typeof(sv) in [TYPE_INT, TYPE_FLOAT] else -1
	rec["gp_st_raw_used"] = _coerce_int_dict(rec.get("gp_st_raw_used", null), true)
	if rec.has("gp_access_toggles"):
		var clean_t: Dictionary = _coerce_int_dict(rec.get("gp_access_toggles", null), false)
		if clean_t.is_empty():
			rec.erase("gp_access_toggles")
		else:
			rec["gp_access_toggles"] = clean_t


static func _normalize_person_int_fields(rec: Dictionary) -> void:
	var cap_v: Variant = rec.get("capabilities", null)
	if cap_v is Array and not (cap_v as Array).is_empty():
		_coerce_float_arr_to_int(cap_v as Array)
	var tn_v: Variant = rec.get("tree_nodes", null)
	if tn_v is Array and not (tn_v as Array).is_empty():
		_coerce_float_arr_to_int(tn_v as Array)
	var wno_v: Variant = rec.get("way_nodes_open", null)
	if wno_v is Dictionary and not (wno_v as Dictionary).is_empty():
		var wno_d: Dictionary = wno_v as Dictionary
		for wk in wno_d:
			var w_arr: Variant = wno_d[wk]
			if w_arr is Array and not (w_arr as Array).is_empty():
				_coerce_float_arr_to_int(w_arr as Array)


static func _coerce_num_fields(d: Dictionary, fields: Array[String]) -> void:
	for k in fields:
		if d.has(k) and typeof(d[k]) in [TYPE_INT, TYPE_FLOAT]:
			d[k] = int(d[k])


static func _normalize_auction_record(rec: Dictionary) -> void:
	_coerce_num_fields(rec, _AUCTION_INT_FIELDS)
	var lots_v: Variant = rec.get("lots", null)
	if lots_v is Array:
		for raw_lot in lots_v as Array:
			if raw_lot is Dictionary:
				_coerce_num_fields(raw_lot as Dictionary, _AUCTION_INT_FIELDS)


static func _normalize_npc_arcs_record(rec: Dictionary) -> void:
	rec["id"] = NPC_ARCS_RECORD_ID
	rec["next_arc_seq"] = maxi(1, _coerce_int(rec.get("next_arc_seq", 1), 1))
	rec["season_admitted"] = maxi(0, _coerce_int(rec.get("season_admitted", 0), 0))
	rec["season_admitted_season"] = _coerce_int(rec.get("season_admitted_season", -1), -1)
	if not (rec.get("active", null) is Array):
		rec["active"] = []
	if not (rec.get("recent_closed_ids", null) is Array):
		rec["recent_closed_ids"] = []
	var claims_v: Variant = rec.get("actor_claims", null)
	if claims_v is Dictionary:
		var claims: Dictionary = claims_v as Dictionary
		for raw_pid in claims.keys():
			var entry_v: Variant = claims[raw_pid]
			if entry_v is Dictionary:
				var entry: Dictionary = entry_v as Dictionary
				if entry.has("until_season"):
					entry["until_season"] = _coerce_int(entry["until_season"], -1)
	else:
		rec["actor_claims"] = {}


func _index_event_refs(event_id: String, people: Array, places: Array, items: Array) -> void:
	if event_id == "":
		return
	var seen: Dictionary = {}
	for arr in [people, places, items]:
		for raw_ref in arr:
			if raw_ref == null:
				continue
			var ref: String = str(raw_ref)
			if ref == "" or seen.has(ref):
				continue
			seen[ref] = true
			_index_event(ref, event_id)


func _index_event(entity_id: String, event_id: String) -> void:
	if entity_id == "" or event_id == "":
		return
	if not _event_index.has(entity_id):
		_event_index[entity_id] = []
	var bucket: Array = _event_index[entity_id]
	if bucket.is_empty() or str(bucket[bucket.size() - 1]) != event_id:
		bucket.append(event_id)


func _unindex_event(event_id: String) -> void:
	if not _event_index_on:
		return
	var ev: Dictionary = get_record("events", event_id)
	if ev.is_empty():
		return
	var seen: Dictionary = {}
	for field in ["people", "places", "items"]:
		var refs: Variant = ev.get(field, null)
		if not (refs is Array):
			continue
		for raw_ref in refs:
			if raw_ref == null:
				continue
			var ref: String = str(raw_ref)
			if ref == "" or seen.has(ref):
				continue
			seen[ref] = true
			if _event_index.has(ref):
				var bucket: Array = _event_index[ref]
				bucket.erase(event_id)
				if bucket.is_empty():
					_event_index.erase(ref)


func _bump_next_id(table: String, rid: String) -> void:
	var pref: String = str(TABLES.get(table, ""))
	if pref == "" or not rid.begins_with(pref):
		return
	var suffix: String = rid.substr(pref.length())
	if _is_canonical_id_num(suffix):
		var n: int = suffix.to_int()
		if n >= int(_next_id.get(table, 1)):
			_next_id[table] = n + 1


static func _is_canonical_id_num(s: String) -> bool:
	var n: int = s.length()
	if n == 0 or n > 15 or (n > 1 and s.unicode_at(0) == 48):
		return false
	for i in n:
		var c: int = s.unicode_at(i)
		if c < 48 or c > 57:
			return false
	return true


static func _str_field(d: Dictionary, key: String) -> String:
	var v: Variant = d.get(key, null)
	return "" if v == null else str(v)


## Lower-case text with Vietnamese diacritics removed, for forgiving search.
static func fold(text: String) -> String:
	return _TextNorm.fold(text)
