class_name WorldDB
extends RefCounted
## The world database: every person, sect, place, region, item and event, keyed by id.
## This is the single source of truth the engine, the LLM context and the terminal's
## `db` commands read from (pillar: A World That Remembers).
##
## Tables and id prefixes:
##   people "p", sects "s", places "l", regions "r", items "i", events "e".
## Records are plain Dictionaries so the whole database serializes to JSON.
##
## Usage:
## [codeblock]
## var db := WorldDB.new()
## var pid: String = db.add("people", {"name": "Hàn Lập Phong"})
## var eid: String = db.log_event(300, 0, "breakthrough", "…", [pid], [], [])
## for e in db.events_of(pid): print(e.text)
## [/codeblock]

signal record_added(table: String, record_id: String)
signal event_logged(event_id: String)

const _TextNorm := preload("res://src/core/text_norm.gd")

## "ratings" holds Power Rankings records under their person's id (RatingService); "standing" holds each (sect, person)
## record of Sects & Missions under "<sect id>:<person id>" (SectMembers). Neither prefix is ever generated. "world" holds
## the built world's own record "w_meta" (WorldBuilder: builder, data and map versions, seed, and the never-shown ledger
## of rolled hidden spots, World Generation Core Rules 10 and 13). "money" holds the commons and lost-stash pools and the
## season's money books (MoneyLedger, Regional Economy & Trade Formula H); "markets" one record per great sect's market
## (WorldEconomy, rules 1-11). "ties" holds NPC Relationships' records, one per pair (Ties; npc-relationships.md
## rule 1), indexed from both people.
const TABLES := {"people": "p", "sects": "s", "places": "l", "regions": "r", "items": "i", "events": "e", "ratings": "q",
	"standing": "y", "world": "w", "money": "m", "markets": "k", "ties": "t", "provinces": "v",
	"event_flags": "f", "event_followups": "u", "event_stories": "a", "event_meta": "g",
	"quests": "d", "quest_boards": "b", "quest_meta": "h", "auctions": "c", "great_projects": "x"}

var _tables: Dictionary = {}
var _next_id: Dictionary = {}
## Entity id -> Array of event ids that mention it.
var _event_index: Dictionary = {}
## The living people (id -> record) in the people table's insertion order; the dead drop out when [method living]
## next reads them. Rebuilt from the table when an edit could break the order (a revived or re-added record, a load).
var _living: Dictionary = {}
var _living_ok: bool = true
## Cached id of the living player record (`is_player == true` and `alive != false`) for O(1) S1 lookup.
var _player_id: String = ""
var _player_id_ok: bool = true
## The owner index: owner id -> {item id: true}, with each item's place in the table so [method items_of] keeps table
## order, plus inverse lookup `_item_owner_of` (item id -> indexed owner id) so live-Dictionary mutations before
## [method put] or [method remove] cannot orphan stale owner buckets. Built on first use (and after a load).
var _owner_ix: Dictionary = {}
var _item_owner_of: Dictionary = {}
var _ord: Dictionary = {}
var _ord_next: int = 0
var _ix_on: bool = false
## The tie index (NPC Relationships rule 1): person id -> {tie record id: true}, "<lower id>|<higher id>" -> the
## pair's record id, and inverse `_tie_meta` (tie id -> [a, b, is_hook]) so live-Dictionary mutations before
## [method put] or [method remove] cleanly evict old endpoints and hooks. Built on first use and after a load.
var _tie_ix: Dictionary = {}
var _tie_pair: Dictionary = {}
var _tie_hook: Dictionary = {}   # the hook index (rule 15a): records holding sư đồ or đạo lữ
var _tie_meta: Dictionary = {}   # tie id -> [a, b, is_hook] inverse map for safe drop & dirty tracking
var _hook_dirty: Dictionary = {}   # people whose hook rows may have changed (TieTick.hook_pass)
var _kids_ix: Dictionary = {}   # parent id -> [child ids] (children_of)
var _parent_of: Dictionary = {}   # child id -> indexed parent id (inverse map for _kids_ix)
var _kids_on: bool = false
var _tie_on: bool = false
## Lazy index of Lost items (`item_id -> true`) for O(k) Spring decay instead of scanning ~200k items (ADR-0014).
var _lost_ix: Dictionary = {}
var _lost_on: bool = false
## Lazy index of named items: named template id -> {item id: true}, plus inverse `_item_named_of`
## (item id -> indexed named id) so live-Dictionary mutations before [method put] or [method remove]
## cleanly evict old buckets (AC-WD-18b). Built on first use (and after a load).
var _named_ix: Dictionary = {}
var _item_named_of: Dictionary = {}
var _named_on: bool = false
## Secondary Claim Box index maintained alongside `_owner_ix`: person_id -> {claim_owner_key: true} for O(1) death checks.
var _claim_by_person: Dictionary = {}
## Lazy inheritance index for O(1) seasonal deaths in WorldTicker (`by_master`, `by_sect`, with swap-pop inverse maps).
var _inh_by_master: Dictionary = {}
var _inh_by_sect: Dictionary = {}
var _inh_master_of: Dictionary = {}
var _inh_sect_of: Dictionary = {}
var _inh_m_pos: Dictionary = {}
var _inh_s_pos: Dictionary = {}
var _inh_on: bool = false
## Lazy index of dead, uncompacted non-player person ids (`pid -> true`) plus all player/prior-life ids
## for O(D_dead) Spring S11 compaction instead of scanning all living people every Spring (ADR-0014).
var _dead_uncompacted: Dictionary = {}
var _dead_players: Dictionary = {}
var _dead_ix_on: bool = false
## Lazy index of living people with non-empty `insect_colonies` (`pid -> true`) for O(k) S6_beasts upkeep
## instead of scanning all living people every season (ADR-0014). `_colony_dirty_ids` reconciles in-place mutations
## obtained via [method get_record] on the next [method living_colony_holders] query.
var _colony_holder_ids: Dictionary = {}
var _colony_dirty_ids: Dictionary = {}
var _colony_ix_on: bool = false
## Packed SoA provision & stone_boost multiplier written by WorldMoney on the WorldTicker path;
## flushed back onto person Dictionaries automatically in [method to_dict] so saves stay bit-identical.
var _econ_recs: Array = []
var _econ_mult := PackedFloat64Array()
var _econ_slots := PackedInt32Array()
var _econ_prov_max: float = 0.0
var _econ_dirty: bool = false
## Permanent append-only person slot table and packed purse cache for WorldMoney on the WorldTicker path.
## External readers call [method sync_purse] (O(1)) or [method flush_all_purses] (in to_dict / total audits).
var _person_slot: Dictionary = {}
var _slot_recs: Array = []
var _slot_ids := PackedStringArray()
var _slots_in_table_order: bool = true
var _purse_buf := PackedFloat64Array()
var _purse_dirty := PackedByteArray()
var _any_purse_dirty: bool = false
var _slots_on: bool = false

## Bitmask constants for [member _s2_flags] (People Sim SoA, Tier 2C).
const S2_FLAG_ALIVE: int = 1                # b0 = alive
const S2_FLAG_IS_PLAYER: int = 2            # b1 = is_player
const S2_FLAG_IS_BEAST: int = 4             # b2 = is_beast
const S2_FLAG_HAS_WANING: int = 8           # b3 = has_waning
const S2_FLAG_IS_CAST: int = 16             # b4 = is_cast (has("cast_key"))
const S2_FLAG_IS_SECT_LEADER: int = 32      # b5 = is_sect_leader
const S2_FLAG_HAS_ATT_OR_MET: int = 64      # b6 = has_attitude_or_met
const S2_FLAG_HAS_NATAL_CF: int = 128       # b7 = has_natal_cf (realm >= 2 and natal_item_id != "")
const S2_NO_EXPIRE: int = 0x7FFFFFFF        # sentinel when no expiring gained/coping trait exists
const S2_OWNER_PLAYER: int = -2             # sentinel for player-owned beast in _s2_owner_slot
const S2_OWNER_MISSING: int = -3            # sentinel for beast with dangling/missing owner_id

## Persistent, lazily-synced People Sim SoA aligned to [member _slot_recs] (append-only, Tier 2C).
## Consumed directly by WorldTicker S2 Kernel 5, TalentPlace Kernel 6, and EventEngine sel_loop.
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
## Active living person slots in exact [member _living] insertion order (rebuilt lazily when [member _living_slots_ok] is false).
var _living_slots := PackedInt32Array()
var _living_slots_ok: bool = false
var _s2_dirty := PackedByteArray()
var _s2_dirty_queue := PackedInt32Array()
var _s2_soa_ready: bool = false
var _s2_geo_sig: String = ""
var _s2_full_builds: int = 0
var _s2_dirty_syncs: int = 0
## Internal cached geo/LUT context for O(dirty) incremental resyncs without re-extracting GameData.
var _s2_player_id: String = ""
var _s2_gd_id: int = -1
var _s2_last_counts := PackedInt32Array([-1, -1, -1])
var _s2_ctx_sid_to_idx: Dictionary = {}
var _s2_ctx_place_to_idx: Dictionary = {}
var _s2_ctx_place_ridx: Dictionary = {}
var _s2_ctx_place_idx_to_ridx := PackedInt32Array()
var _s2_ctx_r_count: int = 5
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
			(rec as Dictionary)["linh_thach"] = _purse_buf[sl]
		_purse_dirty[sl] = 0


## Flushes all deferred `linh_thach` balances across every dirty person slot.
func flush_all_purses() -> void:
	if not _any_purse_dirty:
		return
	var n: int = _purse_dirty.size()
	for sl in n:
		if _purse_dirty[sl] == 1:
			var rec: Variant = _slot_recs[sl]
			if rec is Dictionary:
				(rec as Dictionary)["linh_thach"] = _purse_buf[sl]
			_purse_dirty[sl] = 0
	_any_purse_dirty = false


## True when at least one person slot may hold a deferred `linh_thach` balance in `_purse_buf`.
func has_dirty_purses() -> bool:
	return _any_purse_dirty


## Pure read-only lookup of person [param pid]'s live `linh_thach` balance: returns `_purse_buf[sl]`
## when that slot has a deferred dirty purse, without mutating records or clearing `_purse_dirty`.
func peek_purse(pid: String) -> float:
	if pid == "":
		return 0.0
	if _any_purse_dirty:
		var sl_v: Variant = _person_slot.get(pid)
		if sl_v != null:
			var sl: int = int(sl_v)
			if sl >= 0 and sl < _purse_dirty.size() and _purse_dirty[sl] == 1 and sl < _purse_buf.size():
				return _purse_buf[sl]
	var people_tbl: Variant = _tables.get("people")
	if people_tbl is Dictionary:
		var rec: Variant = (people_tbl as Dictionary).get(pid)
		if rec is Dictionary:
			return float((rec as Dictionary).get("linh_thach", 0.0))
	return 0.0


## Syncs any deferred dirty purse for [param pid] back onto its `people` record (clearing `_purse_dirty[sl]`
## in place inside `WorldDB` without COW aliasing) and returns the live `linh_thach` balance.
func sync_and_get_purse(pid: String) -> float:
	if pid == "":
		return 0.0
	if _any_purse_dirty:
		var sl_v: Variant = _person_slot.get(pid)
		if sl_v != null:
			var sl: int = int(sl_v)
			if sl >= 0 and sl < _purse_dirty.size() and _purse_dirty[sl] == 1 and sl < _purse_buf.size():
				var val: float = _purse_buf[sl]
				var rec: Variant = _slot_recs[sl] if sl < _slot_recs.size() else null
				if rec is Dictionary:
					(rec as Dictionary)["linh_thach"] = val
				_purse_dirty[sl] = 0
				return val
	var people_tbl: Variant = _tables.get("people")
	if people_tbl is Dictionary:
		var rec: Variant = (people_tbl as Dictionary).get(pid)
		if rec is Dictionary:
			return float((rec as Dictionary).get("linh_thach", 0.0))
	return 0.0


## True when persistent person slot tables (`_person_slot`, `_slot_recs`, `_slot_ids`) are built.
func are_person_slots_ready() -> bool:
	return _slots_on


## Read-only reference to the `person_id -> slot_index` map (zero allocation). Call [method ensure_person_slots] first.
func person_slots_view() -> Dictionary:
	return _person_slot


## Read-only reference to the slot-indexed `people` record array (zero allocation). Call [method ensure_person_slots] first.
func slot_records_view() -> Array:
	return _slot_recs


## Read-only view of slot-indexed `people` record IDs (COW refcount share, zero element copy).
func slot_ids_view() -> PackedStringArray:
	return _slot_ids


## Read-only view of deferred purse balances aligned to person slots (COW refcount share, zero element copy).
func purse_buf_view() -> PackedFloat64Array:
	return _purse_buf


## Read-only view of per-slot dirty flags for [method purse_buf_view] (COW refcount share, zero element copy).
func purse_dirty_view() -> PackedByteArray:
	return _purse_dirty


## Flushes deferred [member _s2_age] onto person [param pid]'s Dictionary in O(1) when dirty.
func sync_age(pid: String) -> void:
	if not _any_age_dirty:
		return
	var sl_v: Variant = _person_slot.get(pid)
	if sl_v == null:
		return
	sync_age_slot(int(sl_v))


## Flushes deferred [member _s2_age] onto slot [param sl]'s Dictionary in O(1) when dirty.
func sync_age_slot(sl: int) -> void:
	if not _any_age_dirty:
		return
	if sl >= 0 and sl < _s2_age_dirty.size() and _s2_age_dirty[sl] == 1:
		var rec: Variant = _slot_recs[sl]
		if rec is Dictionary:
			(rec as Dictionary)["age"] = _s2_age[sl]
		_s2_age_dirty[sl] = 0


## Flushes all deferred [member _s2_age] entries back onto person Dictionaries and clears [member _any_age_dirty].
func flush_all_ages() -> void:
	if not _any_age_dirty:
		return
	var n: int = _s2_age_dirty.size()
	for sl in n:
		if _s2_age_dirty[sl] == 1:
			var rec: Variant = _slot_recs[sl]
			if rec is Dictionary:
				(rec as Dictionary)["age"] = _s2_age[sl]
			_s2_age_dirty[sl] = 0
	_any_age_dirty = false


## True when any People Sim SoA slot has an unflushed deferred age in `_s2_age`.
func has_dirty_ages() -> bool:
	return _any_age_dirty


## Returns the SoA `age` stored at slot [param sl] (`0.0` if out of bounds).
func get_s2_age_slot(sl: int) -> float:
	return _s2_age[sl] if (sl >= 0 and sl < _s2_age.size()) else 0.0


## Marks person [param pid]'s People Sim SoA slot dirty so the next [method ensure_people_soa] resyncs it in O(1).
func mark_s2_dirty(pid: String) -> void:
	if not _s2_soa_ready or pid == "":
		return
	var sl_v: Variant = _person_slot.get(pid)
	if sl_v != null:
		mark_s2_dirty_slot(int(sl_v))


## Marks People Sim SoA slot [param sl] dirty (deduplicated via [member _s2_dirty]).
func mark_s2_dirty_slot(sl: int) -> void:
	if not _s2_soa_ready or sl < 0 or sl >= _s2_dirty.size():
		return
	if _s2_dirty[sl] == 0:
		_s2_dirty[sl] = 1
		_s2_dirty_queue.append(sl)


## Updates [member _s2_tie_cult_pct] in place in O(1) when only `tie_rows` changed (e.g. TieTick.hook_pass),
## avoiding a full 21-column [method _sync_s2_slot] resync.
func set_s2_tie_cult_pct(pid: String, pct: float) -> void:
	if not _s2_soa_ready or pid == "":
		return
	var sl_v: Variant = _person_slot.get(pid)
	if sl_v != null:
		var sl: int = int(sl_v)
		if sl >= 0 and sl < _s2_tie_cult_pct.size():
			_s2_tie_cult_pct[sl] = pct


## Forces a full People Sim SoA rebuild on the next [method ensure_people_soa] (flushing any deferred ages first).
func invalidate_people_soa() -> void:
	flush_all_ages()
	_s2_soa_ready = false
	_living_slots_ok = false


## Returns active living person slot indices in exact [member _living] insertion order, rebuilding lazily when stale.
func ensure_living_slots() -> PackedInt32Array:
	ensure_person_slots()
	if not _living_ok:
		living_raw()
		_living_slots_ok = false
	if _living_slots_ok:
		return _living_slots
	var n: int = _living.size()
	_living_slots.resize(n)
	var pslot: Dictionary = _person_slot
	var i: int = 0
	for pid in _living:
		_living_slots[i] = int(pslot[pid])
		i += 1
	_living_slots_ok = true
	return _living_slots


## True when the People Sim SoA has been built at least once (does not verify geo/count currency).
func is_people_soa_ready() -> bool:
	return _s2_soa_ready


## True when the People Sim SoA is ready and matches [param gd], optional [param cur_player_id],
## current slot count, and `places` / `sects` / `regions` table sizes.
func is_people_soa_current(gd: GameData, cur_player_id: Variant = null) -> bool:
	if not _s2_soa_ready or gd == null or _s2_gd_id != gd.get_instance_id():
		return false
	if cur_player_id != null and _s2_player_id != str(cur_player_id):
		return false
	if _s2_age.size() != _slot_recs.size():
		return false
	return _s2_last_counts[0] == _tables.places.size() \
		and _s2_last_counts[1] == _tables.sects.size() \
		and _s2_last_counts[2] == _tables.regions.size()


## Read-only view of active living person slot indices (COW refcount share; caller `.duplicate()`s if snapshotting).
func living_slots_view() -> PackedInt32Array:
	return _living_slots


## Read-only reference to the SoA `place_id -> place_idx` mapping (zero allocation).
func s2_place_to_idx_view() -> Dictionary:
	return _s2_ctx_place_to_idx


## Read-only reference to the SoA `sect_id -> sect_idx` mapping (zero allocation).
func s2_sid_to_idx_view() -> Dictionary:
	return _s2_ctx_sid_to_idx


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


## Commits Kernel 5 `step_people_season` output columns onto `WorldDB`, fills [param out_soa_recs] when
## [param single_fast] is true, and marks `_s2_age_dirty` / `_any_age_dirty` in place without COW copies.
func commit_s2_step_result(
	res: Dictionary,
	living_slots_snap: PackedInt32Array,
	seg_start: int,
	seg_end_excl: int,
	single_fast: bool,
	out_soa_recs: Array
) -> void:
	_s2_age = res.age as PackedFloat64Array
	_s2_flags = res.flags as PackedByteArray
	_s2_realm = res.realm as PackedInt32Array
	_s2_stage = res.stage as PackedInt32Array
	_s2_bt_fate_realm = res.bt_fate_realm as PackedInt32Array
	_s2_bt_fate_ok = res.bt_fate_ok as PackedByteArray

	var seg_soa_slot: PackedInt32Array = res.soa_slot as PackedInt32Array
	var seg_beast_slots: PackedInt32Array = res.beast_slots as PackedInt32Array
	var seg_death_slots: PackedInt32Array = res.death_slots as PackedInt32Array
	var seg_orphan_slots: PackedInt32Array = res.beast_orphan_slots as PackedInt32Array

	var any_aged: bool = false
	if single_fast:
		var sn: int = seg_soa_slot.size()
		out_soa_recs.resize(sn)
		for k in sn:
			var sl: int = seg_soa_slot[k]
			out_soa_recs[k] = _slot_recs[sl]
			_s2_age_dirty[sl] = 1
		if sn > 0:
			any_aged = true
	else:
		for sl in seg_soa_slot:
			_s2_age_dirty[sl] = 1
		if not seg_soa_slot.is_empty():
			any_aged = true
	for sl in seg_beast_slots:
		_s2_age_dirty[sl] = 1
		any_aged = true
	for sl in seg_death_slots:
		_s2_age_dirty[sl] = 1
		any_aged = true
	for sl in seg_orphan_slots:
		_s2_age_dirty[sl] = 1
		any_aged = true
	var seg_len: int = seg_end_excl - seg_start
	var aged_known: int = seg_soa_slot.size() + seg_beast_slots.size() + seg_death_slots.size() + seg_orphan_slots.size()
	if aged_known < seg_len:
		for li in range(seg_start, seg_end_excl):
			var sl_w: int = living_slots_snap[li]
			if _s2_age_dirty[sl_w] == 0:
				var fl_w: int = _s2_flags[sl_w]
				if (fl_w & S2_FLAG_ALIVE) != 0 and (fl_w & S2_FLAG_IS_PLAYER) == 0:
					if (fl_w & S2_FLAG_IS_BEAST) != 0 and _s2_owner_slot[sl_w] == -1:
						_s2_age_dirty[sl_w] = 1
						any_aged = true
	if any_aged:
		_any_age_dirty = true


## Refreshes `_s2_prov_sb_mult` in place from [param soa_slots] and matching [param soa_recs] without COW copying.
func refresh_s2_prov_sb_from_soa(soa_slots: PackedInt32Array, soa_recs: Array) -> void:
	var n_psb: int = _s2_prov_sb_mult.size()
	var n_k: int = mini(soa_slots.size(), soa_recs.size())
	for k in n_k:
		var usl: int = soa_slots[k]
		if usl >= 0 and usl < n_psb:
			var up: Dictionary = soa_recs[k]
			_s2_prov_sb_mult[usl] = (1.0 + float(up.get("prov", 0.0))) * (1.0 + float(up.get("stone_boost", 0.0)))


## Refreshes `_s2_prov_sb_mult` in place from flushed `_econ_recs` entries without COW copying.
func refresh_s2_prov_sb_from_econ() -> void:
	var fl_n: int = _econ_recs.size()
	var n_sl_chk: int = _s2_prov_sb_mult.size()
	if _econ_slots.size() == fl_n:
		for fi in fl_n:
			var fsl: int = _econ_slots[fi]
			if fsl >= 0 and fsl < n_sl_chk:
				var fp: Dictionary = _econ_recs[fi]
				_s2_prov_sb_mult[fsl] = (1.0 + float(fp.get("prov", 0.0))) * (1.0 + float(fp.get("stone_boost", 0.0)))
	else:
		for fi in fl_n:
			var fp: Dictionary = _econ_recs[fi]
			var fsl: int = int(_person_slot.get(fp.id, -1))
			if fsl >= 0 and fsl < n_sl_chk:
				_s2_prov_sb_mult[fsl] = (1.0 + float(fp.get("prov", 0.0))) * (1.0 + float(fp.get("stone_boost", 0.0)))


## Ensures the persistent People Sim SoA is populated and synced for the current world state.
## Performs a full O(N) build once when [member _s2_soa_ready] is false or geography/player/GameData signature
## changes; on subsequent calls syncs only [member _s2_dirty_queue] in O(dirty).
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

	# Fast path: empty ctx when SoA is already built and world geography + player_id are unchanged.
	if ctx.is_empty() and _s2_soa_ready and _s2_age.size() == _slot_recs.size() \
			and _s2_player_id == cur_pl_id \
			and _s2_last_counts[0] == n_pl and _s2_last_counts[1] == n_se and _s2_last_counts[2] == n_rg:
		var qn_fast: int = _s2_dirty_queue.size()
		if qn_fast > 0:
			var slot_n_fast: int = _slot_recs.size()
			for qi in qn_fast:
				var sl: int = _s2_dirty_queue[qi]
				if sl >= 0 and sl < slot_n_fast:
					_s2_dirty[sl] = 0
					_sync_s2_slot(sl, cur_pl_id, sects_tbl, people_tbl, pslot)
					_s2_dirty_syncs += 1
			_s2_dirty_queue.resize(0)
		ensure_living_slots()
		return

	var gd_v: Variant = ctx.get("gd", null)
	var gd: GameData = gd_v as GameData if gd_v is GameData else null
	var cur_gd_id: int = gd.get_instance_id() if gd != null else _s2_gd_id
	if cur_gd_id < 0:
		cur_gd_id = 0
	var eff_sig: String = str(ctx["geo_sig"]) if ctx.has("geo_sig") else ("%d:%d:%d:%d" % [n_pl, n_se, n_rg, cur_gd_id])

	# Resolve LUTs: explicit ctx overrides win; otherwise extract from gd once per gd instance.
	var lut_changed: bool = false
	if gd != null and _s2_gd_id != cur_gd_id:
		_load_s2_gd_luts(gd)
		lut_changed = true
	if ctx.has("r_count"):
		_s2_ctx_r_count = int(ctx["r_count"])
	if ctx.has("n_cap"):
		_s2_ctx_n_cap = int(ctx["n_cap"])
	if ctx.has("innate_vars"):
		_s2_ctx_innate_vars = ctx["innate_vars"] as Dictionary
	if ctx.has("perk_life_pct"):
		_s2_ctx_perk_life_pct = ctx["perk_life_pct"] as Dictionary
	if ctx.has("perk_valid"):
		_s2_ctx_perk_valid = ctx["perk_valid"] as Dictionary
	if ctx.has("cap_p_step_add"):
		_s2_ctx_cap_p_step_add = ctx["cap_p_step_add"] as Dictionary
	if ctx.has("pe_sr_from"):
		_s2_ctx_pe_sr_from = float(ctx["pe_sr_from"])
	if ctx.has("pe_sr_span"):
		_s2_ctx_pe_sr_span = float(ctx["pe_sr_span"])
	if ctx.has("pe_sr_w"):
		_s2_ctx_pe_sr_w = float(ctx["pe_sr_w"])
	if ctx.has("pe_sr_pv"):
		_s2_ctx_pe_sr_pv = float(ctx["pe_sr_pv"])
	if ctx.has("pe_sr_vm"):
		_s2_ctx_pe_sr_vm = float(ctx["pe_sr_vm"])
	if ctx.has("pe_sect_rank"):
		_s2_ctx_pe_sect_rank = ctx["pe_sect_rank"] as Dictionary
	if ctx.has("pe_rich_w"):
		_s2_ctx_pe_rich_w = float(ctx["pe_rich_w"])
	if ctx.has("pe_bless_w"):
		_s2_ctx_pe_bless_w = float(ctx["pe_bless_w"])

	var geo_changed: bool = (
		not _s2_soa_ready
		or _s2_geo_sig != eff_sig
		or _s2_last_counts[0] != n_pl
		or _s2_last_counts[1] != n_se
		or _s2_last_counts[2] != n_rg
	)
	if ctx.has("sid_to_idx"):
		_s2_ctx_sid_to_idx = ctx["sid_to_idx"] as Dictionary
	elif geo_changed:
		var smap: Dictionary = {}
		var si: int = 0
		for sk in sects_tbl:
			smap[sk if sk is String else str(sk)] = si
			si += 1
		_s2_ctx_sid_to_idx = smap

	var has_ctx_p2i: bool = ctx.has("place_to_idx") or ctx.has("pid_to_idx")
	var has_ctx_pr: bool = ctx.has("place_ridx")
	if not has_ctx_p2i and not has_ctx_pr and geo_changed:
		var rmap: Dictionary = {}
		var ri: int = 0
		for rk in regs_tbl:
			rmap[rk if rk is String else str(rk)] = ri
			ri += 1
		var pmap: Dictionary = {}
		var prmap: Dictionary = {}
		var pi2r := PackedInt32Array()
		pi2r.resize(n_pl)
		var pi: int = 0
		for pk in places_tbl:
			var pk_s: String = pk if pk is String else str(pk)
			pmap[pk_s] = pi
			var pl_v: Variant = places_tbl[pk]
			var ridx_v: int = -1
			if pl_v is Dictionary:
				var rid_v: Variant = (pl_v as Dictionary).get("region_id")
				if rid_v != null:
					var rid_s: String = rid_v if rid_v is String else str(rid_v)
					if rid_s != "":
						ridx_v = int(rmap.get(rid_s, -1))
			prmap[pk_s] = ridx_v
			pi2r[pi] = ridx_v
			pi += 1
		_s2_ctx_place_to_idx = pmap
		_s2_ctx_place_ridx = prmap
		_s2_ctx_place_idx_to_ridx = pi2r
	else:
		var rebuild_pi2r: bool = has_ctx_p2i or has_ctx_pr or geo_changed
		if ctx.has("place_to_idx"):
			_s2_ctx_place_to_idx = ctx["place_to_idx"] as Dictionary
		elif ctx.has("pid_to_idx"):
			_s2_ctx_place_to_idx = ctx["pid_to_idx"] as Dictionary
		elif geo_changed:
			var pmap2: Dictionary = {}
			var pi2: int = 0
			for pk in places_tbl:
				pmap2[pk if pk is String else str(pk)] = pi2
				pi2 += 1
			_s2_ctx_place_to_idx = pmap2

		if has_ctx_pr:
			_s2_ctx_place_ridx = ctx["place_ridx"] as Dictionary
		elif geo_changed:
			var rmap2: Dictionary = {}
			var ri2: int = 0
			for rk in regs_tbl:
				rmap2[rk if rk is String else str(rk)] = ri2
				ri2 += 1
			var prmap2: Dictionary = {}
			for pk in places_tbl:
				var pl_v2: Variant = places_tbl[pk]
				if pl_v2 is Dictionary:
					var rid_s2: String = _str_field(pl_v2 as Dictionary, "region_id")
					prmap2[pk if pk is String else str(pk)] = int(rmap2.get(rid_s2, -1)) if rid_s2 != "" else -1
			_s2_ctx_place_ridx = prmap2

		if rebuild_pi2r:
			var max_pi: int = -1
			for pk_m in _s2_ctx_place_to_idx:
				var idx_m: int = int(_s2_ctx_place_to_idx[pk_m])
				if idx_m > max_pi:
					max_pi = idx_m
			var pi2r2 := PackedInt32Array()
			pi2r2.resize(max_pi + 1)
			pi2r2.fill(-1)
			for pk_m in _s2_ctx_place_to_idx:
				var idx_m: int = int(_s2_ctx_place_to_idx[pk_m])
				if idx_m >= 0:
					pi2r2[idx_m] = int(_s2_ctx_place_ridx.get(pk_m, -1))
			_s2_ctx_place_idx_to_ridx = pi2r2

	var n_slots: int = _slot_recs.size()
	var need_full: bool = (
		not _s2_soa_ready
		or _s2_geo_sig != eff_sig
		or _s2_player_id != cur_pl_id
		or lut_changed
		or _s2_age.size() != n_slots
	)
	if need_full:
		if _any_age_dirty:
			flush_all_ages()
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
		_s2_last_counts[2] = n_rg
		_s2_soa_ready = true
		_s2_full_builds += 1
	else:
		var qn: int = _s2_dirty_queue.size()
		if qn > 0:
			for qi in qn:
				var sl: int = _s2_dirty_queue[qi]
				if sl >= 0 and sl < n_slots:
					_s2_dirty[sl] = 0
					_sync_s2_slot(sl, cur_pl_id, sects_tbl, people_tbl, pslot)
					_s2_dirty_syncs += 1
			_s2_dirty_queue.resize(0)
	ensure_living_slots()


func _load_s2_gd_luts(gd: GameData) -> void:
	var r_arr: Array = gd.realms()
	_s2_ctx_r_count = r_arr.size() if not r_arr.is_empty() else 5
	var attr: Dictionary = gd.attributes()
	_s2_ctx_n_cap = int(Dictionary(attr.get("linh_can", {})).get("n_cap", 5)) if not attr.is_empty() else 5
	var ivars: Dictionary = {}
	for vdef in gd.variant_defs():
		if vdef is Dictionary and str((vdef as Dictionary).get("origin", "")) == "innate":
			ivars[str((vdef as Dictionary).get("id", ""))] = true
	_s2_ctx_innate_vars = ivars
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
	else:
		_s2_ctx_pe_sr_from = 0.0
		_s2_ctx_pe_sr_span = 0.0
		_s2_ctx_pe_sr_w = 0.0
		_s2_ctx_pe_sr_pv = 0.0
		_s2_ctx_pe_sr_vm = 0.0
		_s2_ctx_pe_sect_rank = {}
		_s2_ctx_pe_rich_w = 0.0
		_s2_ctx_pe_bless_w = 0.0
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


## Cold O(N) People Sim SoA build with hoisted LUTs, C++-filled sparse defaults, single-pass perks,
## zero 2-arg Dictionary.get() calls, and direct _living_slots assembly. Produces bit-identical column values to [method _sync_s2_slot].
func _build_all_s2_slots(n_slots: int, cur_pl_id: String, sects_tbl: Dictionary, pslot: Dictionary) -> void:
	var sect_leader_set: Dictionary = {}
	var sect_leader_by_sid: Dictionary = {}
	for sk in sects_tbl:
		var srec_v: Variant = sects_tbl[sk]
		if srec_v is Dictionary:
			var lid_v: Variant = (srec_v as Dictionary).get("leader_id")
			if lid_v != null:
				var lid_s: String = lid_v if lid_v is String else str(lid_v)
				if lid_s != "":
					sect_leader_set[lid_s] = true
					sect_leader_by_sid[sk if sk is String else str(sk)] = lid_s
	var has_sect_leaders: bool = not sect_leader_set.is_empty()

	# Pre-fill sparse columns once in C++ so the >95% default NPCs skip indexed GDScript writes.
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

	# Move PackedArrays to refcount-1 locals so writes never trigger Copy-on-Write duplication.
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
		var is_pl_v: Variant = p.get("is_player")
		var is_pl: bool = is_pl_v != null and bool(is_pl_v)
		var is_b_v: Variant = p.get("is_beast")
		var is_beast: bool = is_b_v != null and bool(is_b_v)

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

		var fl: int = 0
		if alive:
			fl |= S2_FLAG_ALIVE
		if is_pl:
			fl |= S2_FLAG_IS_PLAYER
		if is_beast:
			fl |= S2_FLAG_IS_BEAST
		if "cast_key" in p:
			fl |= S2_FLAG_IS_CAST
		if has_sect_leaders and sid_p != "" and pid in sect_leader_set and sect_leader_by_sid.get(sid_p) == pid:
			fl |= S2_FLAG_IS_SECT_LEADER
		if ("attitude" in p and p["attitude"]) or ("met_player" in p and p["met_player"]):
			fl |= S2_FLAG_HAS_ATT_OR_MET
		if realm_index >= 2 and "natal_item_id" in p:
			var nat_v: Variant = p["natal_item_id"]
			if nat_v != null and (nat_v if nat_v is String else str(nat_v)) != "":
				fl |= S2_FLAG_HAS_NATAL_CF

		var nt_v: Variant = p.get("npc_traits")
		if nt_v is Dictionary:
			var nt: Dictionary = nt_v as Dictionary
			if not nt.is_empty():
				var raw_h: Variant = nt.get("health")
				if raw_h is Array:
					if not (raw_h as Array).is_empty() and (raw_h as Array).has("waning_years"):
						fl |= S2_FLAG_HAS_WANING
				elif raw_h is String and (raw_h as String) == "waning_years":
					fl |= S2_FLAG_HAS_WANING
				var min_exp: int = S2_NO_EXPIRE
				var gained_v: Variant = nt.get("gained")
				if gained_v is Array and not (gained_v as Array).is_empty():
					for ge in gained_v as Array:
						if ge is Dictionary:
							var eg_v: Variant = (ge as Dictionary).get("expires")
							var eg: int = 0 if eg_v == null else int(eg_v)
							if eg < min_exp:
								min_exp = eg
				var cop_v: Variant = nt.get("coping")
				if cop_v is Dictionary and not (cop_v as Dictionary).is_empty():
					var cd: Dictionary = cop_v as Dictionary
					var hard_v: Variant = cd.get("hardened")
					if (hard_v == null or not bool(hard_v)) and "expires" in cd:
						var ec: int = int(cd["expires"])
						if ec < min_exp:
							min_exp = ec
				if min_exp != S2_NO_EXPIRE:
					s2_min_trait_expire[sl] = min_exp
		s2_flags[sl] = fl

		if is_beast and "owner_id" in p:
			var oid_v: Variant = p["owner_id"]
			var oid: String = oid_v if oid_v is String else ("" if oid_v == null else str(oid_v))
			if oid != "":
				if cur_pl_id != "" and oid == cur_pl_id:
					s2_owner_slot[sl] = S2_OWNER_PLAYER
				else:
					var osl_v: Variant = pslot.get(oid)
					if osl_v != null and slot_recs[int(osl_v)] != null:
						s2_owner_slot[sl] = int(osl_v)
					else:
						s2_owner_slot[sl] = S2_OWNER_MISSING

		if "parent_id" in p:
			var par_v: Variant = p["parent_id"]
			if par_v is String and not (par_v as String).is_empty():
				var psl_v: Variant = pslot.get(par_v)
				if psl_v != null and slot_recs[int(psl_v)] != null:
					s2_parent_slot[sl] = int(psl_v)

		if "lifespan_bonus" in p:
			var lb_v: Variant = p["lifespan_bonus"]
			if lb_v != null:
				var lb_f: float = float(lb_v)
				if lb_f != 0.0:
					s2_lifespan_bonus[sl] = lb_f

		if "tie_rows" in p:
			var tr_v: Variant = p["tie_rows"]
			if tr_v is Array:
				var tr_arr: Array = tr_v as Array
				if not tr_arr.is_empty():
					var tie_pct: float = 0.0
					for r in tr_arr:
						if r is Dictionary and (r as Dictionary).get("stat") == "cultivation_speed_pct":
							var tv_v: Variant = (r as Dictionary).get("value")
							if tv_v != null:
								tie_pct += float(tv_v)
					if tie_pct != 0.0:
						s2_tie_cult_pct[sl] = tie_pct

		var has_prov: bool = "prov" in p
		var has_sb: bool = "stone_boost" in p
		if has_prov or has_sb:
			var prov_v: Variant = p["prov"] if has_prov else null
			var sb_v: Variant = p["stone_boost"] if has_sb else null
			var pv_f: float = 0.0 if prov_v == null else float(prov_v)
			var sb_f: float = 0.0 if sb_v == null else float(sb_v)
			if pv_f != 0.0 or sb_f != 0.0:
				s2_prov_sb_mult[sl] = (1.0 + pv_f) * (1.0 + sb_f)

		var fate_v: Variant = p.get("bt_fate")
		if fate_v is Dictionary:
			var fd: Dictionary = fate_v as Dictionary
			if not fd.is_empty():
				var fr_v: Variant = fd.get("realm")
				s2_bt_fate_realm[sl] = -1 if fr_v == null else int(fr_v)
				var fo_v: Variant = fd.get("ok")
				s2_bt_fate_ok[sl] = 1 if (fo_v != null and bool(fo_v)) else 0

		if not is_beast and "fates" in p:
			var af_mask: int = 0
			for ri_af in rc_af:
				var af_v: Variant = ProgressionEdges.authored_fate(p, ri_af)
				if af_v != null:
					af_mask |= (2 if bool(af_v) else 1) << (ri_af * 2)
			if af_mask != 0:
				s2_authored_fate[sl] = af_mask

		var n_eff: int = 0
		var score_total: float = 0.0
		var lc_v: Variant = p.get("linh_can")
		if lc_v is Dictionary:
			var lc: Dictionary = lc_v as Dictionary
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
						avg /= float(n_els)
						var frac: float = clampf((avg - pe_sr_from) / pe_sr_span, 0.0, 1.0)
						if frac > 0.0:
							score_total += frac * pe_sr_w
					if has_vars:
						var bd: int = (vars_v as Dictionary).size()
						if bd > 0:
							score_total += minf(float(bd) * pe_sr_pv, pe_sr_vm)
			if has_vars and has_innate_vars:
				for vv in vars_v as Dictionary:
					if (vv if vv is String else str(vv)) in innate_vars:
						n_eff += 1
		if n_eff > n_cap:
			n_eff = n_cap
		s2_n_eff[sl] = n_eff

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
			if pks_v is Array:
				var pks_arr: Array = pks_v as Array
				if not pks_arr.is_empty():
					var life_pct: float = 0.0
					var check_life: bool = not is_beast and has_perk_life
					for raw_pk in pks_arr:
						var pks_s: String = raw_pk if raw_pk is String else str(raw_pk)
						if check_life:
							var lpv: Variant = perk_life_pct.get(pks_s)
							if lpv != null:
								life_pct += float(lpv)
						if has_perk_valid and pks_s in perk_valid:
							score_total += pe_bless_w
					if life_pct != 0.0:
						s2_perk_life_mult[sl] = maxf(0.0, 1.0 + life_pct / 100.0)
		s2_edge_score_base[sl] = score_total

		if has_cap_add and "capabilities" in p:
			var caps_v: Variant = p["capabilities"]
			if caps_v is Array:
				var caps_arr: Array = caps_v as Array
				if not caps_arr.is_empty():
					var cap_add: float = 0.0
					for raw_c in caps_arr:
						var cv: Variant = cap_p_step_add.get(int(raw_c))
						if cv != null:
							cap_add += float(cv)
					if cap_add != 0.0:
						s2_cap_p_step_add[sl] = cap_add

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
	else:
		_living_slots_ok = false
	_player_id = pl_id_cur
	_player_id_ok = pl_id_ok


func _sync_s2_slot(sl: int, cur_pl_id: String, sects_tbl: Dictionary, people_tbl: Dictionary, pslot: Dictionary) -> void:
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
		var pid_v: Variant = p.get("id")
		pid = pid_v if pid_v is String else ("" if pid_v == null else str(pid_v))
	var alive_v: Variant = p.get("alive")
	var alive: bool = true if alive_v == null else bool(alive_v)
	var is_pl_v: Variant = p.get("is_player")
	var is_pl: bool = is_pl_v != null and bool(is_pl_v)
	var is_b_v: Variant = p.get("is_beast")
	var is_beast: bool = is_b_v != null and bool(is_b_v)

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
	var stage: int = 0 if st_v == null else int(st_v)
	_s2_realm[sl] = realm_index
	_s2_stage[sl] = stage

	var sid_v: Variant = p.get("sect_id")
	var sid_p: String = sid_v if sid_v is String else ("" if sid_v == null else str(sid_v))
	var loc_v: Variant = p.get("location_id")
	var loc_id: String = loc_v if loc_v is String else ("" if loc_v == null else str(loc_v))
	if sid_p != "":
		var si_v: Variant = _s2_ctx_sid_to_idx.get(sid_p)
		_s2_sect_idx[sl] = -1 if si_v == null else int(si_v)
	else:
		_s2_sect_idx[sl] = -1
	if loc_id != "":
		var pi_v: Variant = _s2_ctx_place_to_idx.get(loc_id)
		var pidx: int = -1 if pi_v == null else int(pi_v)
		_s2_place_idx[sl] = pidx
		if pidx >= 0 and pidx < _s2_ctx_place_idx_to_ridx.size():
			_s2_reg_idx[sl] = _s2_ctx_place_idx_to_ridx[pidx]
		else:
			var ri_v: Variant = _s2_ctx_place_ridx.get(loc_id)
			_s2_reg_idx[sl] = -1 if ri_v == null else int(ri_v)
	else:
		_s2_place_idx[sl] = -1
		_s2_reg_idx[sl] = -1

	var fl: int = 0
	if alive:
		fl |= S2_FLAG_ALIVE
	if is_pl:
		fl |= S2_FLAG_IS_PLAYER
	if is_beast:
		fl |= S2_FLAG_IS_BEAST
	if "cast_key" in p:
		fl |= S2_FLAG_IS_CAST
	if sid_p != "":
		var srec_v: Variant = sects_tbl.get(sid_p)
		if srec_v is Dictionary:
			var lid_v: Variant = (srec_v as Dictionary).get("leader_id")
			if lid_v != null and (lid_v if lid_v is String else str(lid_v)) == pid:
				fl |= S2_FLAG_IS_SECT_LEADER
	if ("attitude" in p and p["attitude"]) or ("met_player" in p and p["met_player"]):
		fl |= S2_FLAG_HAS_ATT_OR_MET
	if realm_index >= 2 and "natal_item_id" in p:
		var nat_v: Variant = p["natal_item_id"]
		if nat_v != null and (nat_v if nat_v is String else str(nat_v)) != "":
			fl |= S2_FLAG_HAS_NATAL_CF

	var min_exp: int = S2_NO_EXPIRE
	var nt_v: Variant = p.get("npc_traits")
	if nt_v is Dictionary:
		var nt: Dictionary = nt_v as Dictionary
		if not nt.is_empty():
			var raw_h: Variant = nt.get("health")
			if raw_h is Array:
				if not (raw_h as Array).is_empty() and (raw_h as Array).has("waning_years"):
					fl |= S2_FLAG_HAS_WANING
			elif raw_h is String and (raw_h as String) == "waning_years":
				fl |= S2_FLAG_HAS_WANING
			var gained_v: Variant = nt.get("gained")
			if gained_v is Array and not (gained_v as Array).is_empty():
				for ge in gained_v as Array:
					if ge is Dictionary:
						var eg_v: Variant = (ge as Dictionary).get("expires")
						var eg: int = 0 if eg_v == null else int(eg_v)
						if eg < min_exp:
							min_exp = eg
			var cop_v: Variant = nt.get("coping")
			if cop_v is Dictionary and not (cop_v as Dictionary).is_empty():
				var cd: Dictionary = cop_v as Dictionary
				var hard_v: Variant = cd.get("hardened")
				if (hard_v == null or not bool(hard_v)) and "expires" in cd:
					var ec: int = int(cd["expires"])
					if ec < min_exp:
						min_exp = ec
	_s2_flags[sl] = fl
	_s2_min_trait_expire[sl] = min_exp

	var owner_sl: int = -1
	if is_beast and "owner_id" in p:
		var oid_v: Variant = p["owner_id"]
		var oid: String = oid_v if oid_v is String else ("" if oid_v == null else str(oid_v))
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
		if par_v is String and not (par_v as String).is_empty():
			var par_id: String = par_v as String
			if par_id in people_tbl:
				var psl_v: Variant = pslot.get(par_id)
				if psl_v != null:
					par_sl = int(psl_v)
	_s2_parent_slot[sl] = par_sl

	var lb_v: Variant = p["lifespan_bonus"] if "lifespan_bonus" in p else null
	_s2_lifespan_bonus[sl] = 0.0 if lb_v == null else float(lb_v)

	var tie_pct: float = 0.0
	if "tie_rows" in p:
		var tr_v: Variant = p["tie_rows"]
		if tr_v is Array and not (tr_v as Array).is_empty():
			for r in tr_v as Array:
				if r is Dictionary and (r as Dictionary).get("stat") == "cultivation_speed_pct":
					var tv_v: Variant = (r as Dictionary).get("value")
					if tv_v != null:
						tie_pct += float(tv_v)
	_s2_tie_cult_pct[sl] = tie_pct

	var has_prov: bool = "prov" in p
	var has_sb: bool = "stone_boost" in p
	if not has_prov and not has_sb:
		_s2_prov_sb_mult[sl] = 1.0
	else:
		var prov_v: Variant = p["prov"] if has_prov else null
		var sb_v: Variant = p["stone_boost"] if has_sb else null
		_s2_prov_sb_mult[sl] = (1.0 + (0.0 if prov_v == null else float(prov_v))) * (1.0 + (0.0 if sb_v == null else float(sb_v)))

	var fate_v: Variant = p.get("bt_fate")
	if fate_v is Dictionary and not (fate_v as Dictionary).is_empty():
		var fd: Dictionary = fate_v as Dictionary
		var fr_v: Variant = fd.get("realm")
		_s2_bt_fate_realm[sl] = -1 if fr_v == null else int(fr_v)
		var fo_v: Variant = fd.get("ok")
		_s2_bt_fate_ok[sl] = 1 if (fo_v != null and bool(fo_v)) else 0
	else:
		_s2_bt_fate_realm[sl] = -1
		_s2_bt_fate_ok[sl] = 0

	var af_mask: int = 0
	if not is_beast and "fates" in p:
		var rc_af: int = mini(maxi(_s2_ctx_r_count, 5), 15)
		for ri_af in rc_af:
			var af_v: Variant = ProgressionEdges.authored_fate(p, ri_af)
			if af_v != null:
				af_mask |= (2 if bool(af_v) else 1) << (ri_af * 2)
	_s2_authored_fate[sl] = af_mask

	var n_eff: int = 0
	var score_total: float = 0.0
	var lc_v: Variant = p.get("linh_can")
	if lc_v is Dictionary:
		var lc: Dictionary = lc_v as Dictionary
		var els_v: Variant = lc.get("elements")
		var vars_v: Variant = lc.get("variants")
		var has_vars: bool = vars_v is Dictionary and not (vars_v as Dictionary).is_empty()
		if els_v is Dictionary:
			var els: Dictionary = els_v as Dictionary
			var n_els: int = els.size()
			n_eff = n_els
			if n_els > 0:
				if _s2_ctx_pe_sr_span > 0.0:
					var avg: float = 0.0
					for ev in els.values():
						avg += float(ev)
					avg /= float(n_els)
					var frac: float = clampf((avg - _s2_ctx_pe_sr_from) / _s2_ctx_pe_sr_span, 0.0, 1.0)
					if frac > 0.0:
						score_total += frac * _s2_ctx_pe_sr_w
				if has_vars:
					var bd: int = (vars_v as Dictionary).size()
					if bd > 0:
						score_total += minf(float(bd) * _s2_ctx_pe_sr_pv, _s2_ctx_pe_sr_vm)
		if has_vars and not _s2_ctx_innate_vars.is_empty():
			for vv in (vars_v as Dictionary):
				if (vv if vv is String else str(vv)) in _s2_ctx_innate_vars:
					n_eff += 1
	if n_eff > _s2_ctx_n_cap:
		n_eff = _s2_ctx_n_cap
	_s2_n_eff[sl] = n_eff

	var rank_v: Variant = p.get("sect_rank")
	if rank_v != null and not _s2_ctx_pe_sect_rank.is_empty():
		var rw: Variant = _s2_ctx_pe_sect_rank.get(rank_v if rank_v is String else str(rank_v))
		if rw != null:
			score_total += float(rw)
	if p.get("background") == "rich_family":
		score_total += _s2_ctx_pe_rich_w
	var life_mult: float = 1.0
	if "perks" in p:
		var pks_v: Variant = p["perks"]
		if pks_v is Array and not (pks_v as Array).is_empty():
			var check_life: bool = not is_beast and not _s2_ctx_perk_life_pct.is_empty()
			var check_valid: bool = not _s2_ctx_perk_valid.is_empty()
			var life_pct: float = 0.0
			for raw_pk in pks_v as Array:
				var pks_s: String = raw_pk if raw_pk is String else str(raw_pk)
				if check_life:
					var lpv: Variant = _s2_ctx_perk_life_pct.get(pks_s)
					if lpv != null:
						life_pct += float(lpv)
				if check_valid and pks_s in _s2_ctx_perk_valid:
					score_total += _s2_ctx_pe_bless_w
			if life_pct != 0.0:
				life_mult = maxf(0.0, 1.0 + life_pct / 100.0)
	_s2_perk_life_mult[sl] = life_mult
	_s2_edge_score_base[sl] = score_total

	var cap_add: float = 0.0
	if "capabilities" in p and not _s2_ctx_cap_p_step_add.is_empty():
		var caps_v: Variant = p["capabilities"]
		if caps_v is Array and not (caps_v as Array).is_empty():
			for raw_c in caps_v as Array:
				var cv: Variant = _s2_ctx_cap_p_step_add.get(int(raw_c))
				if cv != null:
					cap_add += float(cv)
	_s2_cap_p_step_add[sl] = cap_add


func _note_sect_leader_dirty(sid: String, record: Dictionary) -> void:
	if not _s2_soa_ready:
		return
	var old_v: Variant = _tables.sects.get(sid)
	if old_v is Dictionary:
		var old_lid: String = _str_field(old_v as Dictionary, "leader_id")
		if old_lid != "":
			mark_s2_dirty(old_lid)
	var new_lid: String = _str_field(record, "leader_id")
	if new_lid != "":
		mark_s2_dirty(new_lid)


## Stores deferred per-person economy multiplier buffers (`prov` / `stone_boost`) for lazy flushing.
func set_econ_cache(recs: Array, mult: PackedFloat64Array, prov_max: float, slots: PackedInt32Array = PackedInt32Array()) -> void:
	_econ_recs = recs
	_econ_mult = mult
	_econ_slots = slots
	_econ_prov_max = prov_max
	_econ_dirty = true


func _flush_econ_one(p: Dictionary, m: float) -> void:
	if m < 0.0:
		return
	var pmax: float = _econ_prov_max
	var one_p_pmax: float = 1.0 + pmax
	var inv_one_p_pmax: float = 1.0 / one_p_pmax if one_p_pmax > 0.0 else 1.0
	if m >= one_p_pmax - 1e-12:
		p["prov"] = pmax
		var sb: float = m * inv_one_p_pmax - 1.0
		p["stone_boost"] = sb if sb > 1e-12 else 0.0
	else:
		var pv: float = m - 1.0
		p["prov"] = pv if pv > 1e-12 else 0.0
		p["stone_boost"] = 0.0


## Flushes deferred `prov` and `stone_boost` onto a single person record (O(log N) via person slot) so
## dying records retain the exact fields they would have after a save/load flush.
func flush_econ_for(rid: String) -> void:
	if not _econ_dirty or rid == "":
		return
	var n: int = _econ_recs.size()
	if n == 0:
		return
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
					_flush_econ_one(p, _econ_mult[mid])
					return
				break
			elif mv < sl:
				lo = mid + 1
			else:
				hi = mid - 1
	for i in n:
		var p: Dictionary = _econ_recs[i]
		if str(p.get("id", "")) == rid:
			_flush_econ_one(p, _econ_mult[i])
			return


## Flushes all deferred `prov` and `stone_boost` values onto person records and clears the dirty flag.
func flush_econ_fields() -> void:
	if not _econ_dirty:
		return
	var n: int = _econ_recs.size()
	var pmax: float = _econ_prov_max
	var one_p_pmax: float = 1.0 + pmax
	var inv_one_p_pmax: float = 1.0 / one_p_pmax if one_p_pmax > 0.0 else 1.0
	for i in n:
		var m: float = _econ_mult[i]
		if m >= 0.0:
			var p: Dictionary = _econ_recs[i]
			if m >= one_p_pmax - 1e-12:
				p["prov"] = pmax
				var sb: float = m * inv_one_p_pmax - 1.0
				p["stone_boost"] = sb if sb > 1e-12 else 0.0
			else:
				var pv: float = m - 1.0
				p["prov"] = pv if pv > 1e-12 else 0.0
				p["stone_boost"] = 0.0
	_econ_dirty = false


## True when deferred economy multipliers (`_econ_recs` / `_econ_mult`) have not yet been flushed to dicts.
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


## Read-only view of deferred economy multipliers aligned to [method econ_recs_view] (COW refcount share).
func econ_mult_view() -> PackedFloat64Array:
	return _econ_mult


## Read-only view of person slot indices aligned to [method econ_recs_view] (COW refcount share).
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


## Registers a thread-safe pre-serialization flush callback [param fn] (`Callable(db: WorldDB) -> void`)
## under [param key] so [method to_dict] flushes external lazy buffers without upward coupling.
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


## Registers a thread-safe per-WorldDB cache eviction callback [param fn] (`Callable(db_id: int) -> void`)
## under [param key] so [method evict_all_caches] runs without upward module dependencies.
static func register_cache_evictor(key: StringName, fn: Callable) -> void:
	if key == &"" or not fn.is_valid():
		return
	_cache_evictor_mutex.lock()
	_cache_evictors[key] = fn
	_cache_evictor_mutex.unlock()


## Unregisters a previously registered cache evictor [param key] (primarily for unit test isolation).
static func unregister_cache_evictor(key: StringName) -> void:
	if key == &"":
		return
	_cache_evictor_mutex.lock()
	_cache_evictors.erase(key)
	_cache_evictor_mutex.unlock()


## Evicts all registered static per-WorldDB caches keyed by [param db_id] without upward coupling.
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
## Used by [BuildGenerator.create_person] so a freshly built record is inserted in a single [method add] call.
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


## Inserts a record, assigning an id unless the record already has one. Returns the id (or "" on invalid table).
func add(table: String, record: Dictionary) -> String:
	if not TABLES.has(table):
		push_error("WorldDB.add: unknown table %s" % table)
		return ""
	var rid: String = _str_field(record, "id")
	if rid == "":
		var nid: int = int(_next_id[table])
		var pref: String = str(TABLES[table])
		rid = "%s%d" % [pref, nid]
		while _tables[table].has(rid):
			nid += 1
			rid = "%s%d" % [pref, nid]
		_next_id[table] = nid + 1
		record["id"] = rid
	else:
		_bump_next_id(table, rid)
	if table == "people":
		_note_person(rid, record)
	elif table == "sects":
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
	elif table == "ties":
		_note_tie_write(rid, record)
	_tables[table][rid] = record
	record_added.emit(table, rid)
	return rid


## Replaces a record (same id). Fails closed with an error if the table is unknown or record lacks a non-empty id.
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
		_note_person(rid, record)
	elif table == "sects":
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
	elif table == "ties":
		_note_tie_write(rid, record)
	_tables[table][rid] = record


# Keeps the living view and parent-child index in step with an add or put of person [param rid] (called before the table write).
func _note_person(rid: String, record: Dictionary) -> void:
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
		else:
			var sl: int = int(sl_v)
			if _slot_recs[sl] == null:
				_slots_in_table_order = false
			if _s2_soa_ready and sl < _s2_age_dirty.size() and _s2_age_dirty[sl] == 1:
				if is_same(_slot_recs[sl], record):
					record["age"] = _s2_age[sl]
				_s2_age_dirty[sl] = 0
			_slot_recs[sl] = record
			_slot_ids[sl] = rid
			_purse_dirty[sl] = 0
			if _s2_soa_ready:
				mark_s2_dirty_slot(sl)
	if _kids_on:
		_kids_set(rid, _str_field(record, "parent_id"))
	var alive: bool = bool(record.get("alive", true))
	var is_pl: bool = bool(record.get("is_player", false))
	if _inh_on:
		if alive:
			_inh_update_person(rid, record, is_pl)
		else:
			_inh_drop_person(rid)
	if _dead_ix_on:
		if is_pl:
			_dead_players[rid] = true
			_dead_uncompacted.erase(rid)
		elif not alive and not bool(record.get("compacted", false)):
			_dead_uncompacted[rid] = true
		else:
			_dead_uncompacted.erase(rid)
	if _colony_ix_on:
		_colony_dirty_ids.erase(rid)
		if alive and _has_colonies(record):
			_colony_holder_ids[rid] = true
		else:
			_colony_holder_ids.erase(rid)
	if is_pl:
		if alive:
			_player_id = rid
			_player_id_ok = true
		elif _player_id == rid:
			_player_id = ""
	elif _player_id == rid:
		_player_id = ""
	if not _living_ok:
		_living_slots_ok = false
		return
	if _living.has(rid):
		if alive:
			_living[rid] = record   # same place in the order
		else:
			_living.erase(rid)
			_living_slots_ok = false
	elif _tables.people.has(rid):
		if alive:   # a record that was dead (or never living) comes back: the order needs a rebuild
			_living_ok = false
			_living_slots_ok = false
	elif alive:
		_living[rid] = record
		if _living_slots_ok:
			if _slots_on and _person_slot.has(rid):
				_living_slots.append(int(_person_slot[rid]))
			else:
				_living_slots_ok = false


## Removes [param rid] from the live-people index immediately when a record is marked dead in place.
func mark_dead(rid: String) -> void:
	sync_age(rid)
	flush_econ_for(rid)
	_living.erase(rid)
	_living_slots_ok = false
	if _s2_soa_ready:
		var sl_v: Variant = _person_slot.get(rid)
		if sl_v != null:
			var sl: int = int(sl_v)
			if sl >= 0 and sl < _s2_flags.size():
				_s2_flags[sl] &= ~S2_FLAG_ALIVE
			mark_s2_dirty_slot(sl)
	if _inh_on:
		_inh_drop_person(rid)
	if _player_id == rid:
		_player_id = ""
	if _dead_ix_on:
		var r: Variant = _tables.people.get(rid, null)
		if r is Dictionary:
			var rd: Dictionary = r as Dictionary
			if bool(rd.get("is_player", false)):
				_dead_players[rid] = true
			elif not bool(rd.get("compacted", false)):
				_dead_uncompacted[rid] = true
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
	if has_colonies:
		var rec: Variant = _tables.people.get(pid)
		if rec is Dictionary and bool((rec as Dictionary).get("alive", true)):
			_colony_holder_ids[pid] = true
		else:
			_colony_holder_ids.erase(pid)
	else:
		_colony_holder_ids.erase(pid)


## Returns living person records with non-empty `insect_colonies` in O(k + dirty) instead of scanning all living people.
## Lazily builds on first call and reconciles any people fetched via [method get_record] so in-place mutations are caught.
func living_colony_holders() -> Array:
	var people_tbl: Dictionary = _tables.people
	if not _colony_ix_on:
		_colony_holder_ids = {}
		_colony_dirty_ids = {}
		for raw_p in living_raw():
			var p: Dictionary = raw_p as Dictionary
			if "insect_colonies" in p:
				var cols_v: Variant = p["insect_colonies"]
				if cols_v is Array and not (cols_v as Array).is_empty():
					var al_v: Variant = p.get("alive")
					if al_v == null or bool(al_v):
						var pid_v: Variant = p.get("id")
						if pid_v != null:
							var pid: String = pid_v if pid_v is String else str(pid_v)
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


## Ensures the lazy dead-uncompacted and player-life indexes are built (O(N) once, then O(1) per mutation).
func ensure_dead_index() -> void:
	if _dead_ix_on:
		return
	_dead_uncompacted = {}
	_dead_players = {}
	var people_tbl: Dictionary = _tables.people
	for key in people_tbl:
		var r: Variant = people_tbl[key]
		if not (r is Dictionary):
			continue
		var rd: Dictionary = r as Dictionary
		if bool(rd.get("is_player", false)):
			_dead_players[str(key)] = true
		elif not bool(rd.get("alive", true)) and not bool(rd.get("compacted", false)):
			_dead_uncompacted[str(key)] = true
	_dead_ix_on = true


## True when the lazy dead-uncompacted and dead-player index has been built.
func is_dead_index_ready() -> bool:
	return _dead_ix_on


## Read-only reference to the uncompacted dead NPC id set `{pid: true}` (zero allocation). Call [method ensure_dead_index] first.
func dead_uncompacted_view() -> Dictionary:
	return _dead_uncompacted


## Removes stale/non-compactable entry [param pid] from `_dead_uncompacted`.
func erase_dead_uncompacted(pid: String) -> void:
	_dead_uncompacted.erase(pid)


## Read-only reference to the recorded player-life id set `{pid: true}` (zero allocation). Call [method ensure_dead_index] first.
func dead_players_view() -> Dictionary:
	return _dead_players


## Returns the id of the living player record (`is_player == true` and `alive != false`) in O(1), or "".
func player_id() -> String:
	if not _player_id_ok:
		_player_id = ""
		for key in _tables.people:
			var r: Variant = _tables.people[key]
			if r is Dictionary and bool((r as Dictionary).get("is_player", false)) and bool((r as Dictionary).get("alive", true)):
				_player_id = str(key)
				break
		_player_id_ok = true
	elif _player_id != "":
		var pr: Variant = _tables.people.get(_player_id, null)
		if not (pr is Dictionary) or not bool((pr as Dictionary).get("is_player", false)) or not bool((pr as Dictionary).get("alive", true)):
			_player_id = ""
	return _player_id


## Fast C++ snapshot of the living index values (callers must check `alive` if external code could mutate records
## in place without calling [method put] or [method mark_dead]). Zero per-entry GDScript loop overhead.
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


## The living people (records whose alive is not false), in the people table's insertion order: what a scan of
## [method all] that skips the dead sees, without walking the dead. A fresh Array each call.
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


## Read-only reference to the `{id: rec}` living people map (zero allocation). Call [method living_raw] first if dirty.
func living_table_view() -> Dictionary:
	return _living


## Number of entries currently tracked in `_living` (zero allocation).
func living_count() -> int:
	return _living.size()


## Read-only reference to the raw backing Dictionary for [param table] (zero allocation), or `{}` if unknown.
func table_view(table: String) -> Dictionary:
	var tbl: Variant = _tables.get(table)
	return tbl as Dictionary if tbl is Dictionary else {}


## Returns the next sequential id counter currently stored for [param table] without incrementing it.
func next_id_of(table: String) -> int:
	return int(_next_id.get(table, 0))


## Record by id, or an empty Dictionary.
func get_record(table: String, record_id: String) -> Dictionary:
	var tbl: Variant = _tables.get(table)
	if tbl is Dictionary:
		var rec: Variant = (tbl as Dictionary).get(record_id)
		if rec is Dictionary:
			if table == "people":
				if _colony_ix_on:
					_colony_dirty_ids[record_id] = true
				if _slots_on:
					var sl_v: Variant = _person_slot.get(record_id)
					if sl_v != null:
						var sl: int = int(sl_v)
						if _any_age_dirty:
							sync_age_slot(sl)
						if _s2_soa_ready:
							mark_s2_dirty_slot(sl)
			return rec as Dictionary
	return {}


## Read-only record lookup by id, or an empty Dictionary.
## Flushes deferred `_s2_age` for `people` records when `_any_age_dirty` is true, without marking the SoA slot
## or colony index dirty. Callers MUST NOT mutate People Sim SoA fields or `insect_colonies` on the returned Dictionary
## (use [method get_record] or call [method mark_s2_dirty] / [method note_colony_holder] on mutation).
func peek_record(table: String, record_id: String) -> Dictionary:
	var tbl: Variant = _tables.get(table)
	if tbl is Dictionary:
		var rec: Variant = (tbl as Dictionary).get(record_id)
		if rec is Dictionary:
			if table == "people" and _any_age_dirty and _slots_on:
				var sl_v: Variant = _person_slot.get(record_id)
				if sl_v != null:
					sync_age_slot(int(sl_v))
			return rec as Dictionary
	return {}


## True if the table has this id.
func has_record(table: String, record_id: String) -> bool:
	var tbl: Variant = _tables.get(table)
	return tbl is Dictionary and (tbl as Dictionary).has(record_id)


## Finds the table an id belongs to by its prefix ("" if unknown). Rejects signed or zero-padded numeric suffixes.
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


## Removes a record (items consumed, etc.). Fails closed with an error on unknown tables.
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
	elif table == "sects":
		if _s2_soa_ready:
			var old_s: Variant = _tables.sects.get(record_id)
			if old_s is Dictionary:
				var old_lid: String = _str_field(old_s as Dictionary, "leader_id")
				if old_lid != "":
					mark_s2_dirty(old_lid)
	elif table == "ties":
		_note_tie_remove(record_id)
	elif table == "events":
		_unindex_event(record_id)
	_tables[table].erase(record_id)
	if table == "people":
		_living.erase(record_id)
		_living_slots_ok = false
		if _slots_on:
			var sl_v: Variant = _person_slot.get(record_id)
			if sl_v != null:
				var sl: int = int(sl_v)
				_slot_recs[sl] = null
				if sl < _slot_ids.size():
					_slot_ids[sl] = ""
				if sl < _purse_dirty.size():
					_purse_dirty[sl] = 0
				if _s2_soa_ready and sl < _s2_flags.size():
					_s2_age_dirty[sl] = 0
					_s2_flags[sl] = 0
					mark_s2_dirty_slot(sl)
		if _inh_on:
			_inh_drop_person(record_id)
		if _player_id == record_id:
			_player_id = ""
		if _dead_ix_on:
			_dead_uncompacted.erase(record_id)
			_dead_players.erase(record_id)
		if _colony_ix_on:
			_colony_holder_ids.erase(record_id)
			_colony_dirty_ids.erase(record_id)
		if _kids_on:
			_kids_drop(record_id)


# --- Items ------------------------------------------------------------------------

## Items owned by an entity id, in table order (read from the owner index).
## Bounded to at most one rebuild retry so corrupted keys or cyclic ownership can never recurse unboundedly.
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
			if r.is_empty() or _str_field(r, "owner_id") != owner_id:   # an owner set by hand: rebuild and answer once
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


## True when [param person_id] owns at least one item in any `"claim:<place_id>:<person_id>"` Claim Box bucket (O(1)).
func has_claim_items(person_id: String) -> bool:
	if person_id == "":
		return false
	if not _ix_on:
		_build_owner_index()
	return _claim_by_person.has(person_id)


## True when the lazy item owner/order/claim secondary index (`_owner_ix`, `_ord`, `_claim_by_person`) is built.
func is_owner_index_ready() -> bool:
	return _ix_on


## Read-only reference to `_owner_ix` (`{owner_id: {item_id: true}}`, zero allocation).
func owner_index_view() -> Dictionary:
	return _owner_ix


## Read-only reference to `_ord` (`{item_id: insertion_order}`, zero allocation).
func item_order_view() -> Dictionary:
	return _ord


## Read-only reference to `_claim_by_person` (`{person_id: {claim_owner_key: true}}`, zero allocation).
func claim_by_person_view() -> Dictionary:
	return _claim_by_person


## Read-only reference to the `{claim_owner_key: true}` bucket map for [param person_id] (zero allocation), or `{}`.
func claim_buckets_of(person_id: String) -> Dictionary:
	var buckets: Variant = _claim_by_person.get(person_id)
	return buckets as Dictionary if buckets is Dictionary else {}


## Sets stored item [param item]'s owner to [param owner_id] and keeps the owner index in step (no other field changes;
## [method give_item] also clears Lost).
func set_owner(item: Dictionary, owner_id: String) -> void:
	var iid: String = _str_field(item, "id")
	if _ix_on and iid != "":
		_ix_drop(iid)
		if _tables.items.has(iid):
			_ix_set(iid, owner_id)
	item["owner_id"] = owner_id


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
	if _item_owner_of.has(item_id):
		var prev_owner: String = str(_item_owner_of[item_id])
		_item_owner_of.erase(item_id)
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
		return
	var old: Dictionary = get_record("items", item_id)
	if old.is_empty():
		return
	var o: String = _str_field(old, "owner_id")
	if _owner_ix.has(o):
		_owner_ix[o].erase(item_id)
		if Dictionary(_owner_ix[o]).is_empty():
			_owner_ix.erase(o)
			if o.begins_with("claim:"):
				var lc2: int = o.rfind(":")
				if lc2 > 5:
					var cpid2: String = o.substr(lc2 + 1)
					var cb2: Variant = _claim_by_person.get(cpid2)
					if cb2 is Dictionary:
						(cb2 as Dictionary).erase(o)
						if (cb2 as Dictionary).is_empty():
							_claim_by_person.erase(cpid2)


## All item records carrying `named == named_id`, read from the lazy named-item index (O(k) instead of O(N) over all items).
## Bounded to at most one rebuild retry if a record's `named` field was mutated in place without [method put].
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
		for raw_iid in (bucket_v as Dictionary):
			var sid: String = str(raw_iid)
			var r: Variant = items_tbl.get(sid)
			if not (r is Dictionary) or _str_field(r as Dictionary, "named") != named_id:
				stale = true
				break
			out.append(r)
		if not stale:
			return out
		if _attempt == 0:
			_build_named_index()
	return []


## True when at least one stored item record carries `named == named_id` (O(1) via lazy named-item index).
func has_named_item(named_id: String) -> bool:
	if named_id == "":
		return false
	if not _named_on:
		_build_named_index()
	var bucket_v: Variant = _named_ix.get(named_id)
	if not (bucket_v is Dictionary):
		return false
	var items_tbl: Dictionary = _tables.items
	for raw_iid in (bucket_v as Dictionary):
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
		if not (r is Dictionary):
			continue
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
	if _item_named_of.has(item_id):
		var prev_named: String = str(_item_named_of[item_id])
		_item_named_of.erase(item_id)
		var bucket: Variant = _named_ix.get(prev_named)
		if bucket is Dictionary:
			(bucket as Dictionary).erase(item_id)
			if (bucket as Dictionary).is_empty():
				_named_ix.erase(prev_named)
		return
	var old: Dictionary = get_record("items", item_id)
	if old.is_empty():
		return
	var prev: String = _str_field(old, "named")
	if prev != "":
		var bucket2: Variant = _named_ix.get(prev)
		if bucket2 is Dictionary:
			(bucket2 as Dictionary).erase(item_id)
			if (bucket2 as Dictionary).is_empty():
				_named_ix.erase(prev)


## Returns the lazy persistent inheritance index `{by_master, by_sect}` maintained in O(1) across mutations,
## avoiding full O(N) living scans on every season's first NPC death.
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
			if not (raw_p is Dictionary):
				continue
			var p: Dictionary = raw_p as Dictionary
			if not bool(p.get("alive", true)):
				continue
			var rid: String = _str_field(p, "id")
			if rid != "":
				_inh_update_person(rid, p, bool(p.get("is_player", false)))
		_inh_on = true
	return {"by_master": _inh_by_master, "by_sect": _inh_by_sect}


## True when the lazy inheritance index (`_inh_by_master`, `_inh_by_sect`) has been built.
func is_inheritance_index_ready() -> bool:
	return _inh_on


## Read-only reference to `_inh_by_sect` (`{sect_id: Array[person_rec]}`, zero allocation). Call [method inheritance_index] first.
func inheritance_by_sect_view() -> Dictionary:
	return _inh_by_sect


## Updates the lazy inheritance sect bucket for [param rec] after an in-place `sect_id` change (e.g. S3 sect founding).
func note_inh_sect(rec: Dictionary) -> void:
	if rec.is_empty():
		return
	var rid: String = _str_field(rec, "id")
	if rid != "" and _s2_soa_ready:
		mark_s2_dirty(rid)
	if not _inh_on:
		return
	if rid != "" and bool(rec.get("alive", true)):
		_inh_update_person(rid, rec, bool(rec.get("is_player", false)))


func _inh_set_master(rid: String, rec: Dictionary, new_mid: String) -> void:
	var old_mid_v: Variant = _inh_master_of.get(rid)
	var old_mid: String = str(old_mid_v) if old_mid_v != null else ""
	if old_mid == new_mid:
		if new_mid != "" and _inh_m_pos.has(rid):
			var arr_same: Array = _inh_by_master[new_mid]
			var pos_same: int = int(_inh_m_pos[rid])
			if pos_same >= 0 and pos_same < arr_same.size():
				arr_same[pos_same] = rec
		return
	if old_mid != "":
		var old_arr_v: Variant = _inh_by_master.get(old_mid)
		if old_arr_v is Array and _inh_m_pos.has(rid):
			var old_arr: Array = old_arr_v as Array
			var pos: int = int(_inh_m_pos[rid])
			var last_idx: int = old_arr.size() - 1
			if pos >= 0 and pos <= last_idx:
				if pos != last_idx:
					var moved: Dictionary = old_arr[last_idx] as Dictionary
					old_arr[pos] = moved
					_inh_m_pos[_str_field(moved, "id")] = pos
				old_arr.pop_back()
				if old_arr.is_empty():
					_inh_by_master.erase(old_mid)
		_inh_master_of.erase(rid)
		_inh_m_pos.erase(rid)
	if new_mid != "":
		var arr_v: Variant = _inh_by_master.get(new_mid)
		var arr: Array
		if arr_v is Array:
			arr = arr_v as Array
		else:
			arr = []
			_inh_by_master[new_mid] = arr
		_inh_m_pos[rid] = arr.size()
		arr.append(rec)
		_inh_master_of[rid] = new_mid


func _inh_set_sect(rid: String, rec: Dictionary, new_sid: String) -> void:
	var old_sid_v: Variant = _inh_sect_of.get(rid)
	var old_sid: String = str(old_sid_v) if old_sid_v != null else ""
	if old_sid == new_sid:
		if new_sid != "" and _inh_s_pos.has(rid):
			var arr_same: Array = _inh_by_sect[new_sid]
			var pos_same: int = int(_inh_s_pos[rid])
			if pos_same >= 0 and pos_same < arr_same.size():
				arr_same[pos_same] = rec
		return
	if old_sid != "":
		var old_arr_v: Variant = _inh_by_sect.get(old_sid)
		if old_arr_v is Array and _inh_s_pos.has(rid):
			var old_arr: Array = old_arr_v as Array
			var pos: int = int(_inh_s_pos[rid])
			var last_idx: int = old_arr.size() - 1
			if pos >= 0 and pos <= last_idx:
				if pos != last_idx:
					var moved: Dictionary = old_arr[last_idx] as Dictionary
					old_arr[pos] = moved
					_inh_s_pos[_str_field(moved, "id")] = pos
				old_arr.pop_back()
				if old_arr.is_empty():
					_inh_by_sect.erase(old_sid)
		_inh_sect_of.erase(rid)
		_inh_s_pos.erase(rid)
	if new_sid != "":
		var arr_v: Variant = _inh_by_sect.get(new_sid)
		var arr: Array
		if arr_v is Array:
			arr = arr_v as Array
		else:
			arr = []
			_inh_by_sect[new_sid] = arr
		_inh_s_pos[rid] = arr.size()
		arr.append(rec)
		_inh_sect_of[rid] = new_sid


func _inh_update_person(rid: String, rec: Dictionary, is_pl: bool) -> void:
	_inh_set_master(rid, rec, _str_field(rec, "master_id"))
	var new_sid: String = "" if (is_pl or bool(rec.get("is_beast", false))) else _str_field(rec, "sect_id")
	_inh_set_sect(rid, rec, new_sid)


func _inh_drop_person(rid: String) -> void:
	if _inh_master_of.has(rid):
		_inh_set_master(rid, {}, "")
	if _inh_sect_of.has(rid):
		_inh_set_sect(rid, {}, "")


## Marks [param item] as Lost (or not Lost) and keeps the lazy Lost-item index in step (ADR-0014).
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


## All currently Lost item records (`lost == true`), read from the lazy Lost-item index (O(k) instead of O(N) over 200k items).
func lost_items() -> Array:
	if not _lost_on:
		_build_lost_index()
	var out: Array = []
	var stale: Array = []
	var items_tbl: Dictionary = _tables.items
	for raw_id in _lost_ix:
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


## Sets an item's owner (transfer). Returns false if the item is missing.
func give_item(item_id: String, owner_id: String) -> bool:
	var item: Dictionary = get_record("items", item_id)
	if item.is_empty():
		return false
	set_owner(item, owner_id)
	if table_of(owner_id) != "places":   # a person or a market takes it: it is no longer Lost (rule 14 decay)
		mark_lost(item, false)
	return true


## Moves a dead person's items (item-database.md rule 14): unbound items go to [param killer_id] if there is one,
## else to [param heir_id] (a close relationship or the sect successor: see Inheritance), else they are Lost at
## [param place_id]; bound items are always Lost there. The system resolving the death calls this. Clears the dead
## person's `equipped` list. Returns the ids moved.
func items_on_death(person_id: String, place_id: String, killer_id: String = "", heir_id: String = "") -> Array:
	var moved: Array = []
	var taker: String = killer_id if killer_id != "" else heir_id
	for item in items_of(person_id):
		var to_taker: bool = taker != "" and not bool(item.get("bound", false))
		set_owner(item, taker if to_taker else place_id)
		item.erase("lost_since")
		mark_lost(item, not to_taker)
		moved.append(_str_field(item, "id"))
	var person: Dictionary = get_record("people", person_id)
	if not person.is_empty():
		person["equipped"] = []
		person["equip_slots"] = {}
	return moved


## Releases every surviving Spirit Beast listed under a dying NPC's `beasts` array back to the wilds
## (`owner_id = ""`, `is_natal = false`, `bond_years = 0.0`) via [method put].
func release_npc_beasts(dead_npc: Dictionary) -> void:
	var pid_s: String = _str_field(dead_npc, "id")
	var owned_beasts: Variant = dead_npc.get("beasts", null)
	if not (owned_beasts is Array) or (owned_beasts as Array).is_empty():
		return
	for raw_bid in (owned_beasts as Array).duplicate():
		var bid: String = str(raw_bid)
		var brec: Dictionary = get_record("people", bid)
		if brec.is_empty():
			continue
		if _str_field(brec, "owner_id") == pid_s:
			sync_purse(bid)
			brec["owner_id"] = ""
			brec["is_natal"] = false
			brec["bond_years"] = 0.0
			put("people", brec)
	dead_npc["beasts"] = []


# --- Ties -------------------------------------------------------------------------

## NPC Relationships: the tie records person [param person_id] is part of, in record-id order (a fresh Array).
func ties_of(person_id: String) -> Array:
	if not _tie_on:
		_build_tie_index()
	var ids: Array = Dictionary(_tie_ix.get(person_id, {})).keys()
	if ids.size() > 1:
		ids.sort_custom(func(x, y):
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


## [method ties_of] in no set order (faster; for passes whose result does not depend on the order).
func ties_of_any(person_id: String) -> Array:
	if not _tie_on:
		_build_tie_index()
	var bucket: Variant = _tie_ix.get(person_id, null)
	if bucket == null:
		return []
	var out: Array = []
	var ties_tbl: Dictionary = _tables.ties
	for rid in (bucket as Dictionary):
		var rec: Variant = ties_tbl.get(rid, null)
		if rec is Dictionary:
			out.append(rec)
	return out


## Hook ties (`su_do` or `dao_lu`) involving [param person_id] in no set order (fast path for TieTick.hook_pass).
func hook_ties_of(person_id: String) -> Array:
	if not _tie_on:
		_build_tie_index()
	var bucket: Variant = _tie_ix.get(person_id, null)
	if bucket == null:
		return []
	var out: Array = []
	for rid in (bucket as Dictionary):
		var rec: Variant = _tie_hook.get(rid, null)
		if rec is Dictionary:
			out.append(rec)
	return out


## The living people whose parent is [param parent_id] (Families; NPC Relationships rule 13's children). Uses the same
## omitted-alive default (true) as [method living]. The index is built lazily and kept in step by [method note_child],
## [method add], [method put], and [method remove].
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


## True when the lazy children index (`_kids_ix`) has been built.
func is_kids_index_ready() -> bool:
	return _kids_on


## Read-only reference to `_kids_ix` (`{parent_id: Array[child_id]}`, zero allocation).
func kids_index_view() -> Dictionary:
	return _kids_ix


## Families.link: [param child_id] is now [param parent_id]'s child (evicting any prior parent bucket when reparented).
func note_child(parent_id: String, child_id: String) -> void:
	if child_id == "":
		return
	if _s2_soa_ready:
		mark_s2_dirty(child_id)
	if not _kids_on:
		return
	_kids_set(child_id, parent_id)


func _build_kids_index() -> void:
	_kids_ix = {}
	_parent_of = {}
	for key in _tables.get("people", {}):
		var p: Variant = _tables.people[key]
		if not (p is Dictionary):
			continue
		var par: String = _str_field(p as Dictionary, "parent_id")
		if par != "":
			var cid: String = str(key)
			if not _kids_ix.has(par):
				_kids_ix[par] = []
			_kids_ix[par].append(cid)
			_parent_of[cid] = par
	_kids_on = true


func _kids_set(child_id: String, parent_id: String) -> void:
	if _parent_of.has(child_id):
		var old_parent: String = str(_parent_of[child_id])
		if old_parent == parent_id:
			if parent_id != "":
				if not _kids_ix.has(parent_id):
					_kids_ix[parent_id] = []
				if not Array(_kids_ix[parent_id]).has(child_id):
					_kids_ix[parent_id].append(child_id)
			return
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


## Spring S11 upkeep (ADR-0014): removes dead or missing child ids from `_kids_ix` / `_parent_of` and drops
## empty parent buckets without breaking [method children_of] lookups for living or exempt parents with living children.
## Returns the number of empty parent buckets dropped.
func sweep_dead_kids_index() -> int:
	if not _kids_on or _kids_ix.is_empty():
		return 0
	var people_tbl: Dictionary = _tables.people
	var drop_parents: Array = []
	for raw_par in _kids_ix:
		var bucket: Array = _kids_ix[raw_par]
		var kept: Array = []
		var changed: bool = false
		for raw_cid in bucket:
			var cid: String = str(raw_cid)
			var crec: Variant = people_tbl.get(cid, null)
			if crec is Dictionary and bool((crec as Dictionary).get("alive", true)):
				kept.append(cid)
			else:
				changed = true
				_parent_of.erase(cid)
		if kept.is_empty():
			drop_parents.append(raw_par)
		elif changed:
			_kids_ix[raw_par] = kept
	for raw_par in drop_parents:
		_kids_ix.erase(raw_par)
	return drop_parents.size()


## The tie record between [param a] and [param b], or an empty Dictionary.
func tie_between(a: String, b: String) -> Dictionary:
	if not _tie_on:
		_build_tie_index()
	var rid: String = str(_tie_pair.get(tie_key(a, b), ""))
	return {} if rid == "" else get_record("ties", rid)


## The hook index (NPC Relationships rule 15a): the records holding sư đồ or đạo lữ, in the order they joined the
## index (table order after a load); the hook pass writes per person, so the order changes no result.
func hook_ties() -> Array:
	if not _tie_on:
		_build_tie_index()
	return _tie_hook.values()


## The pair key of a tie record: the two ids, the lower first.
static func tie_key(a: String, b: String) -> String:
	return "%s|%s" % ([a, b] if a < b else [b, a])


## NPC Relationships rule 15a, incremental hook pass: marks [param pid]'s master and đạo lữ rows for a recompute (a
## realm or a place changed). Records with sư đồ or đạo lữ mark both people whenever they are written or dropped,
## even before the tie index has been lazily warmed.
func mark_hook_dirty(pid: String) -> void:
	if pid != "":
		_hook_dirty[pid] = true


## The people marked since the last call (and clears the marks).
func take_hook_dirty() -> Array:
	var out: Array = _hook_dirty.keys()
	_hook_dirty = {}
	return out


static func _is_hook_tie(r: Dictionary) -> bool:
	var pin: Variant = r.get("pin", null)
	if not (pin is Dictionary):
		return false
	var pd: Dictionary = pin
	return pd.has("su_do") or pd.has("dao_lu")


func _mark_hook_endpoints(a: String, b: String) -> void:
	if a != "":
		_hook_dirty[a] = true
	if b != "":
		_hook_dirty[b] = true


func _note_tie_write(rid: String, record: Dictionary) -> void:
	if _inh_on:
		var pin_v: Variant = record.get("pin", null)
		if pin_v is Dictionary and (pin_v as Dictionary).has("su_do"):
			var mid_s: String = str((pin_v as Dictionary)["su_do"])
			if mid_s != "":
				var ta: String = _str_field(record, "a")
				var tb: String = _str_field(record, "b")
				var disc_id: String = tb if ta == mid_s else (ta if tb == mid_s else "")
				if disc_id != "":
					var drec: Variant = _tables.people.get(disc_id)
					if drec is Dictionary and bool((drec as Dictionary).get("alive", true)):
						_inh_set_master(disc_id, drec as Dictionary, mid_s)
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
	if _inh_on:
		var old_tie: Variant = _tables.ties.get(rid)
		if old_tie is Dictionary:
			var pin_v: Variant = (old_tie as Dictionary).get("pin", null)
			if pin_v is Dictionary and (pin_v as Dictionary).has("su_do"):
				var mid_s: String = str((pin_v as Dictionary)["su_do"])
				if mid_s != "":
					var ta: String = _str_field(old_tie as Dictionary, "a")
					var tb: String = _str_field(old_tie as Dictionary, "b")
					var disc_id: String = tb if ta == mid_s else (ta if tb == mid_s else "")
					if disc_id != "" and str(_inh_master_of.get(disc_id, "")) == mid_s:
						_inh_set_master(disc_id, {}, "")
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


# Pure read rebuild: never mutates _hook_dirty so post-load reads do not trigger a dirty-all storm (AC-WD-10b).
func _build_tie_index() -> void:
	_tie_ix = {}
	_tie_pair = {}
	_tie_hook = {}
	_tie_meta = {}
	for key in _tables.ties:
		var r: Variant = _tables.ties[key]
		if not (r is Dictionary):
			continue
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
		if mark_dirty:
			_mark_hook_endpoints(a, b)
	_tie_meta[rid] = [a, b, is_hook]


func _tie_drop(rid: String, mark_dirty: bool = true) -> void:
	if _tie_meta.has(rid):
		var prev: Array = _tie_meta[rid]
		var old_a: String = str(prev[0])
		var old_b: String = str(prev[1])
		var old_hook: bool = bool(prev[2])
		_tie_meta.erase(rid)
		for pid in [old_a, old_b]:
			if pid != "" and _tie_ix.has(pid):
				_tie_ix[pid].erase(rid)
				if Dictionary(_tie_ix[pid]).is_empty():
					_tie_ix.erase(pid)
		if old_a != "" or old_b != "":
			var pk: String = tie_key(old_a, old_b)
			if str(_tie_pair.get(pk, "")) == rid:
				_tie_pair.erase(pk)
		if old_hook and mark_dirty:
			_mark_hook_endpoints(old_a, old_b)
		_tie_hook.erase(rid)
		return
	var old: Dictionary = get_record("ties", rid)
	if old.is_empty():
		return
	var oa: String = _str_field(old, "a")
	var ob: String = _str_field(old, "b")
	for pid in [oa, ob]:
		if pid != "" and _tie_ix.has(pid):
			_tie_ix[pid].erase(rid)
			if Dictionary(_tie_ix[pid]).is_empty():
				_tie_ix.erase(pid)
	if oa != "" or ob != "":
		var pk2: String = tie_key(oa, ob)
		if str(_tie_pair.get(pk2, "")) == rid:
			_tie_pair.erase(pk2)
	if _tie_hook.has(rid) and mark_dirty:
		_mark_hook_endpoints(oa, ob)
	_tie_hook.erase(rid)


# --- Events -----------------------------------------------------------------------

## Appends a history/story event and indexes it by every unique non-empty participant, place and item.
## [param data] is deep-copied so post-call caller mutations cannot rewrite stored history.
func log_event(year: int, season: int, type: String, text: String, people: Array, places: Array, items: Array, data: Dictionary = {}) -> String:
	var rec := {
		"year": year, "season": season, "type": type, "text": text,
		"people": [] if people.is_empty() else people.duplicate(true),
		"places": [] if places.is_empty() else places.duplicate(true),
		"items": [] if items.is_empty() else items.duplicate(true),
		"data": {} if data.is_empty() else data.duplicate(true),
	}
	var eid: String = add("events", rec)
	_index_event_refs(eid, people, places, items)
	event_logged.emit(eid)
	return eid


## True when at least one stored event mentions [param entity_id] (O(1), zero allocations).
func has_events(entity_id: String) -> bool:
	var bucket: Variant = _event_index.get(entity_id, null)
	return bucket is Array and not (bucket as Array).is_empty()


## Read-only reference to `_event_index` (`{entity_id: Array[event_id]}`, zero allocation).
func event_index_view() -> Dictionary:
	return _event_index


## Events mentioning an entity, oldest first.
func events_of(entity_id: String) -> Array:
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


## Removes matching event records from the events table and cleans all tombstones from `_event_index`
## (erasing emptied entity buckets). Never modifies `ties` records or their cause payloads (ADR-0011, ADR-0014).
## Returns the exact number of event records pruned.
func prune_events(event_ids: Array) -> int:
	if event_ids.is_empty():
		return 0
	var events_tbl: Dictionary = _tables.events
	var pruned_set: Dictionary = {}
	var affected_entities: Dictionary = {}
	var pruned_count: int = 0
	for raw_id in event_ids:
		if raw_id == null:
			continue
		var eid: String = str(raw_id)
		if eid == "" or pruned_set.has(eid):
			continue
		if not events_tbl.has(eid):
			continue
		var ev: Variant = events_tbl[eid]
		if ev is Dictionary:
			var ed: Dictionary = ev
			for field in ["people", "places", "items"]:
				var refs: Variant = ed.get(field, null)
				if refs is Array:
					for r in refs:
						if r != null:
							var ref_s: String = str(r)
							if ref_s != "":
								affected_entities[ref_s] = true
		events_tbl.erase(eid)
		pruned_set[eid] = true
		pruned_count += 1
	if pruned_count == 0:
		return 0
	for ent_id in affected_entities:
		if not _event_index.has(ent_id):
			continue
		var bucket: Array = _event_index[ent_id]
		var kept: Array = []
		for raw_eid in bucket:
			var bid: String = str(raw_eid)
			if not pruned_set.has(bid) and events_tbl.has(bid):
				kept.append(bid)
		if kept.is_empty():
			_event_index.erase(ent_id)
		else:
			_event_index[ent_id] = kept
	return pruned_count


# --- Serialization ----------------------------------------------------------------

## Whole database as a JSON-safe Dictionary.
## Defaults [param copy_tables] to true so caller mutations cannot alias live records;
## disk-save paths writing straight to JSON without mutation may pass false to avoid peak RAM duplication (ADR-0011 D4).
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
	if not copy_tables:
		return {"tables": _tables, "next_id": _next_id}
	return {"tables": _tables.duplicate(true), "next_id": _next_id.duplicate()}


## Restores from [method to_dict] output and rebuilds the event index.
## Defaults [param copy_tables] to true so caller mutations after restoration cannot alias live records;
## disk-load paths owning freshly parsed JSON may pass false to avoid peak RAM duplication (ADR-0011 D4).
## Validates every table and record is a Dictionary before populating `_tables` unless [param skip_validation]
## is true (used when [method SessionPersistence.validate_db_dict] already verified every table and record).
static func from_dict(d: Dictionary, copy_tables: bool = true, skip_validation: bool = false) -> WorldDB:
	var db := WorldDB.new()
	var raw_tables_v: Variant = d.get("tables", null)
	if raw_tables_v != null and not (raw_tables_v is Dictionary):
		push_error("WorldDB.from_dict: 'tables' must be a Dictionary")
	elif raw_tables_v is Dictionary:
		var raw_tables: Dictionary = raw_tables_v
		var validated: Dictionary = {}
		for t in TABLES.keys():
			if not raw_tables.has(t):
				validated[t] = {}
				continue
			var raw_tbl_v: Variant = raw_tables[t]
			if not (raw_tbl_v is Dictionary):
				push_error("WorldDB.from_dict: table '%s' must be a Dictionary" % t)
				validated[t] = {}
				continue
			var raw_tbl: Dictionary = raw_tbl_v
			var has_invalid_rec: bool = false
			if not skip_validation:
				for k in raw_tbl:
					if not (raw_tbl[k] is Dictionary):
						push_error("WorldDB.from_dict: non-Dictionary record '%s' in table '%s'" % [str(k), t])
						has_invalid_rec = true
			if not has_invalid_rec:
				validated[t] = raw_tbl.duplicate(true) if copy_tables else raw_tbl
			else:
				var clean: Dictionary = {}
				for k in raw_tbl:
					if raw_tbl[k] is Dictionary:
						clean[k] = (raw_tbl[k] as Dictionary).duplicate(true) if copy_tables else raw_tbl[k]
				validated[t] = clean
		for t in TABLES.keys():
			db._tables[t] = validated[t]
	db._living_ok = false   # rebuilt lazily on first use, as are owner, tie, kids and lost indexes
	db._living_slots_ok = false
	db._slots_on = false
	db._slots_in_table_order = true
	db._any_purse_dirty = false
	db._any_age_dirty = false
	db._s2_soa_ready = false
	db._s2_geo_sig = ""
	db._s2_player_id = ""
	db._s2_gd_id = -1
	db._s2_full_builds = 0
	db._s2_dirty_syncs = 0
	db.flush_all_ages()
	db._player_id = ""
	db._player_id_ok = false
	db._ix_on = false
	db._claim_by_person = {}
	db._tie_on = false
	db._kids_on = false
	db._lost_on = false
	db._named_on = false
	db._named_ix = {}
	db._item_named_of = {}
	db._inh_on = false
	db._inh_by_master = {}
	db._inh_by_sect = {}
	db._inh_master_of = {}
	db._inh_sect_of = {}
	db._inh_m_pos = {}
	db._inh_s_pos = {}
	db._dead_ix_on = false
	db._dead_uncompacted = {}
	db._dead_players = {}
	db._colony_ix_on = false
	db._colony_holder_ids = {}
	db._colony_dirty_ids = {}
	db._hook_dirty = {}
	var nid_v: Variant = d.get("next_id", {})
	var nid: Dictionary = nid_v if nid_v is Dictionary else {}
	for t in TABLES.keys():
		var nv: Variant = nid.get(t, 1)
		if nv is int or nv is float:
			db._next_id[t] = maxi(1, int(nv))
		elif nv is String and (nv as String).is_valid_int():
			db._next_id[t] = maxi(1, (nv as String).to_int())
		else:
			db._next_id[t] = 1
	for key in db._tables.ties:
		var tr: Variant = db._tables.ties[key]
		if tr is Dictionary and _is_hook_tie(tr as Dictionary):
			var td: Dictionary = tr
			db._tie_meta[str(key)] = [_str_field(td, "a"), _str_field(td, "b"), true]
	for key in db._tables.events:
		var ev: Variant = db._tables.events[key]
		if not (ev is Dictionary):
			continue
		var ed: Dictionary = ev
		var p_arr: Array = ed.get("people", []) if ed.get("people", null) is Array else []
		var l_arr: Array = ed.get("places", []) if ed.get("places", null) is Array else []
		var i_arr: Array = ed.get("items", []) if ed.get("items", null) is Array else []
		db._index_event_refs(str(key), p_arr, l_arr, i_arr)
	for key in db._tables.auctions:
		var auc: Variant = db._tables.auctions[key]
		if auc is Dictionary:
			_normalize_auction_record(auc as Dictionary)
	for key in db._tables.great_projects:
		var gp: Variant = db._tables.great_projects[key]
		if gp is Dictionary:
			_normalize_great_project_record(gp as Dictionary, str(key))
	for key in db._tables.people:
		var person: Variant = db._tables.people[key]
		if person is Dictionary:
			_normalize_person_gp_fields(person as Dictionary)
			_normalize_person_int_fields(person as Dictionary)
	return db


## Integer fields on `"great_projects"` records coerced back to `int` after JSON.parse() (ADR-0011).
const _GREAT_PROJECT_INT_FIELDS: Array[String] = [
	"continent_id", "stage", "refinement", "damaged_stage", "target_cost",
	"pool_lt", "player_pledged_stage", "seasons_left", "unpaid_seasons", "completed_year",
]


## Normalizes JSON-deserialized Great Project fields (ints, `patron_ids`, `pledges_total`) in place (ADR-0011).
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
	var raw_patrons: Variant = rec.get("patron_ids", null)
	if raw_patrons is Dictionary:
		var clean_patrons: Dictionary = {}
		for pk in (raw_patrons as Dictionary).keys():
			if bool((raw_patrons as Dictionary)[pk]):
				clean_patrons[str(pk)] = true
		rec["patron_ids"] = clean_patrons
	else:
		rec["patron_ids"] = {}
	var raw_pledges: Variant = rec.get("pledges_total", null)
	if raw_pledges is Dictionary:
		var clean_pledges: Dictionary = {}
		for pk in (raw_pledges as Dictionary).keys():
			var pv: Variant = (raw_pledges as Dictionary)[pk]
			if typeof(pv) in [TYPE_INT, TYPE_FLOAT]:
				clean_pledges[str(pk)] = maxi(0, int(pv))
		rec["pledges_total"] = clean_pledges
	else:
		rec["pledges_total"] = {}
	for opt_k in ["pending_npc_alloc", "pending_upkeep"]:
		if rec.has(opt_k):
			var ov: Variant = rec[opt_k]
			if typeof(ov) in [TYPE_INT, TYPE_FLOAT]:
				var oi: int = int(ov)
				if oi == 0:
					rec.erase(opt_k)
				else:
					rec[opt_k] = oi
			elif ov is String and (ov as String).is_valid_int():
				var oi2: int = (ov as String).to_int()
				if oi2 == 0:
					rec.erase(opt_k)
				else:
					rec[opt_k] = oi2
			else:
				rec.erase(opt_k)


## Additive idempotent normalization for Great Projects seasonal standing-cap state on `"people"`
## (`gp_st_season: int`, `gp_st_raw_used: {sect_id: int}`; ADR-0011, SAVE_VERSION = 3).
static func _normalize_person_gp_fields(rec: Dictionary) -> void:
	var is_living_player: bool = bool(rec.get("is_player", false)) and bool(rec.get("alive", true))
	if not is_living_player and not rec.has("gp_st_season") and not rec.has("gp_st_raw_used"):
		return
	var sv: Variant = rec.get("gp_st_season", -1)
	if typeof(sv) in [TYPE_INT, TYPE_FLOAT]:
		rec["gp_st_season"] = int(sv)
	else:
		rec["gp_st_season"] = -1
	var raw_u: Variant = rec.get("gp_st_raw_used", null)
	var clean_u: Dictionary = {}
	if raw_u is Dictionary:
		for sk in (raw_u as Dictionary).keys():
			var ks: String = str(sk)
			var uv: Variant = (raw_u as Dictionary)[sk]
			if ks != "" and typeof(uv) in [TYPE_INT, TYPE_FLOAT]:
				clean_u[ks] = maxi(0, int(uv))
	rec["gp_st_raw_used"] = clean_u
	if rec.has("gp_access_toggles"):
		var raw_t: Variant = rec.get("gp_access_toggles", null)
		var clean_t: Dictionary = {}
		if raw_t is Dictionary:
			for tk in (raw_t as Dictionary).keys():
				var tks: String = str(tk)
				var tv: Variant = (raw_t as Dictionary)[tk]
				if tks != "" and typeof(tv) in [TYPE_INT, TYPE_FLOAT]:
					clean_t[tks] = int(tv)
		if clean_t.is_empty():
			rec.erase("gp_access_toggles")
		else:
			rec["gp_access_toggles"] = clean_t


## Coerces JSON-deserialized integer arrays (`capabilities`, `tree_nodes`) and `way_nodes_open` values
## on a person record back to exact `int`s (ADR-0011).
static func _normalize_person_int_fields(rec: Dictionary) -> void:
	for k in ["capabilities", "tree_nodes"]:
		if not rec.has(k):
			continue
		var v: Variant = rec[k]
		if v is Array:
			var arr: Array = v as Array
			for i in range(arr.size()):
				var el: Variant = arr[i]
				if typeof(el) == TYPE_FLOAT:
					arr[i] = int(el)
	if rec.has("way_nodes_open"):
		var wno_v: Variant = rec["way_nodes_open"]
		if wno_v is Dictionary:
			var wno_d: Dictionary = wno_v as Dictionary
			for wk in wno_d.keys():
				var warr_v: Variant = wno_d[wk]
				if warr_v is Array:
					var warr: Array = warr_v as Array
					for i in range(warr.size()):
						var el: Variant = warr[i]
						if typeof(el) == TYPE_FLOAT:
							warr[i] = int(el)


## Integer fields on `"auctions"` records (and nested `"lots"` entries) coerced back to `int` after JSON.parse() (ADR-0011).
const _AUCTION_INT_FIELDS: Array[String] = [
	"fire_season", "announce_season", "settled_season", "reserve", "reserved_listing_fee", "hammer",
	"v_appraised", "listing_fee", "year", "season",
]


## Normalizes JSON-deserialized numeric auction fields back to exact `int` values in place (ADR-0011).
static func _normalize_auction_record(rec: Dictionary) -> void:
	for k in _AUCTION_INT_FIELDS:
		if rec.has(k):
			var v: Variant = rec[k]
			if typeof(v) in [TYPE_INT, TYPE_FLOAT]:
				rec[k] = int(v)
	var lots_v: Variant = rec.get("lots", null)
	if lots_v is Array:
		for raw_lot in (lots_v as Array):
			if raw_lot is Dictionary:
				var lot: Dictionary = raw_lot as Dictionary
				for lk in _AUCTION_INT_FIELDS:
					if lot.has(lk):
						var lv: Variant = lot[lk]
						if typeof(lv) in [TYPE_INT, TYPE_FLOAT]:
							lot[lk] = int(lv)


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
	if n == 0 or n > 15:
		return false
	if n > 1 and s.unicode_at(0) == 48:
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
## Delegates to [method TextNorm.fold] (kept for backward compatibility).
static func fold(text: String) -> String:
	return _TextNorm.fold(text)
