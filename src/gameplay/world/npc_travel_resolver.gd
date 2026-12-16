class_name NpcTravelResolver
extends RefCounted
## O(T_traveling) place-to-place NPC travel state machine & waypoint stepper
## (EPIC-NA-01 Story 3.2; ADR-0017 Decision 5.3; design/gdd/npc-agency-and-arcs.md #51 Formula C).
##
## Persists only a compact travel sub-dict inside `people[pid].agent.travel`:
## `{origin_id, dest_id, route_step_id, eta_seasons, total_seasons, hook_kind, goal_id, dest_ref_id}`.
## Full waypoint paths are NEVER persisted on person records (keeping `SAVE_VERSION = 3 <= 25 MiB`);
## intermediate `route_step_id` positions are reconstructed on demand from [NpcTravelCostMatrix].
##
## Maintains a lazy per-[WorldDB] in-memory set of currently traveling person IDs so seasonal
## stepping executes strictly in `O(T_traveling)` regardless of total population size. Register
## [method evict_db_cache] in [SessionTeardown] (or call in test teardown) to prevent stale refs.

## Default maximum permissible NPC trip length in seasons (#51 Formula C `max_npc_travel_seasons`).
const DEFAULT_MAX_SEASONS: int = 12
## Agent lifecycle state while stationary / cultivating.
const STATE_IDLE := "IDLE_CULTIVATING"
## Agent lifecycle state while moving between places.
const STATE_TRAVELING := "TRAVELING"
## Agent lifecycle state while bound to an active emergent arc.
const STATE_IN_ARC := "IN_ARC"

const _TravelCostMatrix := preload("res://src/gameplay/world/npc_travel_cost_matrix.gd")

## Lazy per-WorldDB active-traveler sets: `db_instance_id: int -> Dictionary[pid: String, true]`.
static var _traveling_ids_by_db: Dictionary = {}
## WeakRef guard per `db_instance_id` to detect recycled Godot instance IDs automatically.
static var _traveling_refs_by_db: Dictionary = {}
## Packed parallel-array active traveler cache per `db_instance_id` for O(1) C++ batch stepping.
static var _packed_by_db: Dictionary = {}
## Dirty / removed slot hints for C++ `AgencyWorldState` traveler table per `db_instance_id`.
static var _native_tr_dirty_by_db: Dictionary = {}
static var _native_tr_removed_by_db: Dictionary = {}
static var _native_tr_added_by_db: Dictionary = {}
## Tracks PIDs whose stale travel was auto-cleared by `WorldDB.put("people", rec)` so an immediate
## follow-up `clear_travel(db, pid)` call still reports `true` once and `false` thereafter (`CL-P0-1`).
static var _auto_cleared_by_db: Dictionary = {}


static func _static_init() -> void:
	_ensure_world_db_hook()


static func _ensure_world_db_hook() -> void:
	if not WorldDB.has_travel_clear_hook():
		WorldDB.register_travel_clear_hook(NpcTravelResolver._on_world_db_travel_cleared)


static func _on_world_db_travel_cleared(db: WorldDB, pid: String, from_auto_put: bool) -> void:
	if db == null or pid == "":
		return
	var db_id: int = db.get_instance_id()
	_erase_from_existing_index(db_id, pid)
	_packed_remove_pid(db_id, pid)
	if db.is_agency_native_ready():
		var sl_v: Variant = db.person_slots_view().get(pid, null)
		if sl_v != null:
			var rem_v: Variant = _native_tr_removed_by_db.get(db_id, null)
			if rem_v is PackedInt32Array:
				var rem_arr: PackedInt32Array = rem_v as PackedInt32Array
				rem_arr.append(int(sl_v))
				_native_tr_removed_by_db[db_id] = rem_arr
			else:
				_native_tr_removed_by_db[db_id] = PackedInt32Array([int(sl_v)])
		else:
			_native_tr_dirty_by_db[db_id] = true
	if from_auto_put:
		var ac_v: Variant = _auto_cleared_by_db.get(db_id, null)
		if ac_v is Dictionary:
			(ac_v as Dictionary)[pid] = true
		else:
			_auto_cleared_by_db[db_id] = {pid: true}
	elif _auto_cleared_by_db.has(db_id):
		(_auto_cleared_by_db[db_id] as Dictionary).erase(pid)

static var _sr_mask_buf := PackedByteArray()
static var _auc_mask_buf := PackedByteArray()
static var _war_mask_buf := PackedByteArray()

const _PERSON_HOOK_KINDS := {
	"vendetta": true,
	"blood_feud": true,
	"rival": true,
	"courtship": true,
	"hunt_rival": true,
	"pursue_vendetta": true,
}

const _SECRET_REALM_HOOK_KINDS := {
	"secret_realm": true,
	"explore_secret_realm": true,
}

const _AUCTION_HOOK_KINDS := {
	"auction": true,
	"grand_auction": true,
	"trade_or_auction": true,
}

const _WAR_HOOK_KINDS := {
	"war": true,
	"war_enemy": true,
	"campaign_war_front": true,
}

const _RELIC_HOOK_KINDS := {
	"relic": true,
	"relic_contest": true,
	"hunt_lost_relic": true,
}

# Single-lookup validation category map: 1=person, 2=secret_realm, 3=auction, 4=war, 5=relic, 0=none.
const _HOOK_VALID_CAT := {
	"vendetta": 1,
	"blood_feud": 1,
	"rival": 1,
	"courtship": 1,
	"hunt_rival": 1,
	"pursue_vendetta": 1,
	"secret_realm": 2,
	"explore_secret_realm": 2,
	"auction": 3,
	"grand_auction": 3,
	"trade_or_auction": 3,
	"war": 4,
	"war_enemy": 4,
	"campaign_war_front": 4,
	"relic": 5,
	"relic_contest": 5,
	"hunt_lost_relic": 5,
}

const _DEFAULT_IDLE_AGENT_KEYS := {
	"state": true,
	"tier": true,
	"sticky_tier": true,
	"arc_id": true,
	"ambitions": true,
	"goal_cooldowns": true,
	"visited_cycle_ids": true,
	"promoted_season": true,
	"last_notable_season": true,
}


## Evicts cached active-traveler index entries. When [param db_id] is `< 0`, clears all cached
## databases; otherwise removes only the entry for [param db_id].
static func evict_db_cache(db_id: int = -1) -> void:
	if db_id < 0:
		_traveling_ids_by_db.clear()
		_traveling_refs_by_db.clear()
		_packed_by_db.clear()
		_native_tr_dirty_by_db.clear()
		_native_tr_removed_by_db.clear()
		_native_tr_added_by_db.clear()
		_auto_cleared_by_db.clear()
		return
	_traveling_ids_by_db.erase(db_id)
	_traveling_refs_by_db.erase(db_id)
	_packed_by_db.erase(db_id)
	_native_tr_dirty_by_db.erase(db_id)
	_native_tr_removed_by_db.erase(db_id)
	_native_tr_added_by_db.erase(db_id)
	_auto_cleared_by_db.erase(db_id)


## Registers [param pid] in the lazy per-[WorldDB] active-travelers index.
static func register_traveler(db: WorldDB, pid: String) -> void:
	if db == null or pid == "":
		return
	var idx: Dictionary = _ensure_traveling_index(db)
	idx[pid] = true
	var db_id: int = db.get_instance_id()
	if _packed_by_db.has(db_id):
		(_packed_by_db[db_id] as Dictionary)["dirty"] = true
	if db.is_agency_native_ready():
		var sl_v: Variant = db.person_slots_view().get(pid, null)
		if sl_v != null:
			if _native_tr_added_by_db.has(db_id):
				var arr_a: PackedInt32Array = _native_tr_added_by_db[db_id] as PackedInt32Array
				arr_a.append(int(sl_v))
				_native_tr_added_by_db[db_id] = arr_a
			else:
				_native_tr_added_by_db[db_id] = PackedInt32Array([int(sl_v)])
		else:
			_native_tr_dirty_by_db[db_id] = true


## Fast-path batch registration called once per season from `NpcAgencyEngine` after committing new
## trips — detaches PackedArrays once (refcount 1, zero O(N) COW copies per traveler).
static func register_travelers_packed_batch(
	db: WorldDB,
	new_pids: Array[String],
	new_slots: PackedInt32Array,
	new_tr_dicts: Array,
	matrix: _TravelCostMatrix
) -> void:
	var n_new: int = new_pids.size()
	if db == null or n_new == 0:
		return
	var idx: Dictionary = _ensure_traveling_index(db)
	for pid in new_pids:
		idx[pid] = true
	var db_id: int = db.get_instance_id()
	if not _packed_by_db.has(db_id) or matrix == null:
		return
	var st: Dictionary = _packed_by_db[db_id] as Dictionary
	if str(st["mat_key"]) != matrix.cache_key():
		_packed_by_db.erase(db_id)
		return
	var mat_p2i: Dictionary = matrix._place_id_to_idx
	var s2_p2i: Dictionary = db.s2_place_to_idx_view()
	var pslot: Dictionary = db.person_slots_view()
	var pos_map: Dictionary = st["pos_by_pid"] as Dictionary
	var pids: Array[String] = st["pids"] as Array[String]
	var tr_dicts: Array = st["travel_dicts"] as Array
	var ref_ids: Array[String] = st["ref_ids"] as Array[String]

	# Detach all 10 PackedArrays once so every append mutates refcount-1 buffers in O(1) amortized!
	var slots: PackedInt32Array = st["slots"]
	st["slots"] = PackedInt32Array()
	var o_mat: PackedInt32Array = st["o_mat"]
	st["o_mat"] = PackedInt32Array()
	var d_mat: PackedInt32Array = st["d_mat"]
	st["d_mat"] = PackedInt32Array()
	var dest_s2: PackedInt32Array = st["dest_s2"]
	st["dest_s2"] = PackedInt32Array()
	var eta: PackedInt32Array = st["eta"]
	st["eta"] = PackedInt32Array()
	var total: PackedInt32Array = st["total"]
	st["total"] = PackedInt32Array()
	var prev_step: PackedInt32Array = st["prev_step"]
	st["prev_step"] = PackedInt32Array()
	var cat: PackedByteArray = st["cat"]
	st["cat"] = PackedByteArray()
	var ref_slot: PackedInt32Array = st["ref_slot"]
	st["ref_slot"] = PackedInt32Array()
	var has_ref: PackedByteArray = st["has_ref"]
	st["has_ref"] = PackedByteArray()

	for k in n_new:
		var pid: String = new_pids[k]
		var sl: int = new_slots[k]
		var tr_ro: Dictionary = new_tr_dicts[k] as Dictionary
		var orig_s: String = tr_ro["origin_id"] as String
		var dest_s: String = tr_ro["dest_id"] as String
		var step_s: String = tr_ro["route_step_id"] as String
		var oi: int = int(mat_p2i.get(orig_s, -1))
		var di: int = int(mat_p2i.get(dest_s, -1))
		var si: int = oi if step_s == orig_s else int(mat_p2i.get(step_s, -1))
		var ds2: int = int(s2_p2i.get(dest_s, -1))
		var eta_v: int = int(tr_ro["eta_seasons"])
		var tot_v: int = maxi(1, int(tr_ro["total_seasons"]))
		var hk_s: String = tr_ro["hook_kind"] as String
		var cat_v: int = int(_HOOK_VALID_CAT.get(hk_s, 0))
		if cat_v == 0 and hk_s != "":
			var hk_lo: String = hk_s.strip_edges().to_lower()
			if hk_lo != hk_s:
				cat_v = int(_HOOK_VALID_CAT.get(hk_lo, 0))
		var ref_s: String = tr_ro["dest_ref_id"] as String
		var href: int = 1 if ref_s != "" else 0
		var rsl: int = int(pslot.get(ref_s, -1)) if (href == 1 and cat_v == 1) else -1

		var pos_v: Variant = pos_map.get(pid, null)
		if pos_v != null:
			var pos: int = int(pos_v)
			slots[pos] = sl
			o_mat[pos] = oi
			d_mat[pos] = di
			dest_s2[pos] = ds2
			eta[pos] = eta_v
			total[pos] = tot_v
			prev_step[pos] = si
			cat[pos] = cat_v
			ref_slot[pos] = rsl
			has_ref[pos] = href
			tr_dicts[pos] = tr_ro
			ref_ids[pos] = ref_s
		else:
			var pos: int = pids.size()
			pos_map[pid] = pos
			pids.append(pid)
			tr_dicts.append(tr_ro)
			ref_ids.append(ref_s)
			slots.append(sl)
			o_mat.append(oi)
			d_mat.append(di)
			dest_s2.append(ds2)
			eta.append(eta_v)
			total.append(tot_v)
			prev_step.append(si)
			cat.append(cat_v)
			ref_slot.append(rsl)
			has_ref.append(href)

	st["slots"] = slots
	st["o_mat"] = o_mat
	st["d_mat"] = d_mat
	st["dest_s2"] = dest_s2
	st["eta"] = eta
	st["total"] = total
	st["prev_step"] = prev_step
	st["cat"] = cat
	st["ref_slot"] = ref_slot
	st["has_ref"] = has_ref


## Returns a read-only view of the lazy active-traveler set (`{pid: true}`) for [param db].
static func traveling_index_view(db: WorldDB) -> Dictionary:
	if db == null:
		return {}
	return _ensure_traveling_index(db)


## Validates eligibility & route reachability for [param pid] traveling to [param dest_id], then
## commits compact `agent.travel` (`waypoints` omitted) and registers [param pid] in the lazy
## active-travelers index (unless [param commit_db] is `false`, in which case the caller commits
## the returned `travel` dict alongside ambition updates in a single write and calls
## [method register_traveler]). Disqualifies unreachable (`eta < 0`), same-place (`eta == 0`), or
## `> max_seasons` routes with zero mutation to [param db].
##
## Returns `{ok: true, travel: Dictionary}` on success, or `{ok: false, reason: String}` on reject.
static func start_travel(
	db: WorldDB,
	gd: GameData,
	pid: String,
	dest_id: String,
	goal_id: String = "",
	hook_kind: String = "",
	dest_ref_id: String = "",
	travel_mult: float = 1.0,
	max_seasons: int = DEFAULT_MAX_SEASONS,
	matrix: _TravelCostMatrix = null,
	commit_db: bool = true
) -> Dictionary:
	if db == null or pid == "" or dest_id == "":
		return {"ok": false, "reason": "invalid_args"}
	if max_seasons <= 0:
		return {"ok": false, "reason": "invalid_max_seasons"}

	var raw_p: Variant = db.table_view("people").get(pid, null)
	if not (raw_p is Dictionary):
		return {"ok": false, "reason": "missing_person"}
	var p_ro: Dictionary = raw_p as Dictionary
	if not bool(p_ro.get("alive", false)):
		return {"ok": false, "reason": "dead"}
	if bool(p_ro.get("is_beast", false)):
		return {"ok": false, "reason": "beast"}
	if bool(p_ro.get("is_player", false)):
		return {"ok": false, "reason": "player"}

	var loc_v: Variant = p_ro.get("location_id", "")
	var origin_id: String = loc_v as String if loc_v is String else str(loc_v).strip_edges()
	if origin_id == "":
		return {"ok": false, "reason": "missing_origin"}
	if origin_id == dest_id:
		return {"ok": false, "reason": "same_place"}
	if db.count("places") > 0 and not db.has_record("places", dest_id):
		return {"ok": false, "reason": "unknown_destination"}

	var mat: _TravelCostMatrix = matrix if matrix != null else _TravelCostMatrix.get_or_build(gd, db)
	var realm_index: int = clampi(int(p_ro.get("realm_index", 0)), 0, 4)
	var eta: int = mat.eta_seasons(origin_id, dest_id, realm_index, max_seasons, travel_mult)
	if eta == 0:
		return {"ok": false, "reason": "same_place"}
	if eta < 0:
		if not commit_db:
			return {"ok": false, "reason": "unreachable"}
		var uncapped: int = mat.eta_seasons(origin_id, dest_id, realm_index, 1 << 20, travel_mult)
		if uncapped > max_seasons:
			return {"ok": false, "reason": "exceeds_max_seasons"}
		return {"ok": false, "reason": "unreachable"}

	var travel := {
		"origin_id": origin_id,
		"dest_id": dest_id,
		"route_step_id": origin_id,
		"eta_seasons": eta,
		"total_seasons": eta,
		"hook_kind": hook_kind,
		"goal_id": goal_id,
		"dest_ref_id": dest_ref_id,
	}
	if not commit_db:
		return {"ok": true, "travel": travel}

	var agent_v: Variant = p_ro.get("agent", null)
	var agent: Dictionary = (agent_v as Dictionary).duplicate(false) if agent_v is Dictionary else {}
	agent["travel"] = travel
	agent["state"] = STATE_TRAVELING
	db.set_person_agent_raw(pid, agent)

	var idx: Dictionary = _ensure_traveling_index(db)
	_ensure_world_db_hook()
	idx[pid] = true
	var db_id_st: int = db.get_instance_id()
	if _auto_cleared_by_db.has(db_id_st):
		(_auto_cleared_by_db[db_id_st] as Dictionary).erase(pid)
	if _packed_by_db.has(db_id_st):
		(_packed_by_db[db_id_st] as Dictionary)["dirty"] = true
	if db.is_agency_native_ready():
		var sl_v_st: Variant = db.person_slots_view().get(pid, null)
		if sl_v_st != null:
			if _native_tr_added_by_db.has(db_id_st):
				var arr_a_st: PackedInt32Array = _native_tr_added_by_db[db_id_st] as PackedInt32Array
				arr_a_st.append(int(sl_v_st))
				_native_tr_added_by_db[db_id_st] = arr_a_st
			else:
				_native_tr_added_by_db[db_id_st] = PackedInt32Array([int(sl_v_st)])
		else:
			_native_tr_dirty_by_db[db_id_st] = true
	return {"ok": true, "travel": travel.duplicate(true)}


## Clears `agent.travel` for [param pid] (preserving other `agent` fields and omitting the `agent`
## dict entirely when idle Tier-2) via [method WorldDB.set_person_agent_raw] and removes [param pid]
## from the lazy traveling index. Returns `true` if active travel state was cleared.
static func clear_travel(db: WorldDB, pid: String) -> bool:
	if db == null or pid == "":
		return false
	var db_id: int = db.get_instance_id()
	var raw_p: Variant = db.table_view("people").get(pid, null)
	if not (raw_p is Dictionary):
		_erase_from_existing_index(db_id, pid)
		if _auto_cleared_by_db.has(db_id):
			(_auto_cleared_by_db[db_id] as Dictionary).erase(pid)
		return false
	var agent_v: Variant = (raw_p as Dictionary).get("agent", null)
	if not (agent_v is Dictionary) or not (agent_v as Dictionary).has("travel"):
		_erase_from_existing_index(db_id, pid)
		if _auto_cleared_by_db.has(db_id):
			var ac_d: Dictionary = _auto_cleared_by_db[db_id] as Dictionary
			if ac_d.has(pid):
				ac_d.erase(pid)
				return true
		return false

	var agent: Dictionary = (agent_v as Dictionary).duplicate(false)
	agent.erase("travel")
	if str(agent.get("state", "")) == STATE_TRAVELING:
		agent["state"] = STATE_IN_ARC if str(agent.get("arc_id", "")) != "" else STATE_IDLE
	db.set_person_agent_raw(pid, null if _is_default_idle_tier2_agent(agent) else agent)
	_erase_from_existing_index(db_id, pid)
	_packed_remove_pid(db_id, pid)
	if db.is_agency_native_ready():
		var sl_v: Variant = db.person_slots_view().get(pid, null)
		if sl_v != null:
			var rem_v: Variant = _native_tr_removed_by_db.get(db_id, null)
			if rem_v is PackedInt32Array:
				var rem_arr: PackedInt32Array = rem_v as PackedInt32Array
				rem_arr.append(int(sl_v))
				_native_tr_removed_by_db[db_id] = rem_arr
			else:
				_native_tr_removed_by_db[db_id] = PackedInt32Array([int(sl_v)])
		else:
			_native_tr_dirty_by_db[db_id] = true
	return true


## Validates whether a mid-transit [param travel] destination is still valid in [param db] (and
## optional prebuilt [NpcWorldPull] [param snap]). Purely read-only (zero mutations).
static func is_destination_valid(db: WorldDB, snap: Dictionary, travel: Dictionary) -> bool:
	if db == null or travel.is_empty():
		return false
	var dest_id: String = str(travel.get("dest_id", "")).strip_edges()
	if dest_id == "":
		return false

	var places_tbl: Dictionary = db.table_view("places")
	if not places_tbl.is_empty():
		if not places_tbl.has(dest_id):
			return false
		var pl_v: Variant = places_tbl.get(dest_id, null)
		if pl_v is Dictionary and bool((pl_v as Dictionary).get("hidden", false)):
			return false

	var hook_kind: String = str(travel.get("hook_kind", "")).strip_edges().to_lower()
	var dest_ref_id: String = str(travel.get("dest_ref_id", "")).strip_edges()
	var people_tbl: Dictionary = db.table_view("people")

	# 1. Target person validation (vendetta / courtship / rival or explicit person ref).
	var is_person_ref: bool = (
		dest_ref_id != ""
		and (
			_PERSON_HOOK_KINDS.has(hook_kind)
			or people_tbl.has(dest_ref_id)
			or (dest_ref_id.begins_with("p") and db.table_of(dest_ref_id) == "people")
		)
	)
	if is_person_ref:
		var trec_v: Variant = people_tbl.get(dest_ref_id, null)
		if not (trec_v is Dictionary):
			return false
		var trec_d: Dictionary = trec_v as Dictionary
		if not bool(trec_d.get("alive", false)):
			return false
		return str(trec_d.get("location_id", "")) == dest_id

	# 2. Secret Realm cycle validation.
	if _SECRET_REALM_HOOK_KINDS.has(hook_kind):
		return _is_secret_realm_active(db, snap, dest_id, dest_ref_id)

	# 3. Auction venue validation.
	if _AUCTION_HOOK_KINDS.has(hook_kind):
		return _is_auction_active(db, snap, dest_id, dest_ref_id)

	# 4. Sect war validation.
	if _WAR_HOOK_KINDS.has(hook_kind):
		return _is_war_active(db, snap, dest_id, dest_ref_id)

	# 5. Unclaimed relic / secret-realm relic contest validation.
	if _RELIC_HOOK_KINDS.has(hook_kind) and dest_ref_id != "":
		var items_tbl: Dictionary = db.table_view("items")
		if items_tbl.has(dest_ref_id) or (dest_ref_id.begins_with("i") and db.table_of(dest_ref_id) == "items"):
			var it_v: Variant = items_tbl.get(dest_ref_id, null)
			if not (it_v is Dictionary):
				return false
			var it: Dictionary = it_v as Dictionary
			if bool(it.get("destroyed", false)):
				return false
			var owner_id: String = str(it.get("owner_id", ""))
			if owner_id != "" and not places_tbl.has(owner_id):
				return false
			return true
		# Otherwise dest_ref_id may refer to an open secret-realm cycle.
		return _is_secret_realm_active(db, snap, dest_id, dest_ref_id)

	return true


## Advances all active travelers by one season strictly in `O(T_traveling)` over the lazy
## active-travelers index (sorted canonically for 100% determinism).
##
## - Dead, missing, beast, player, or invalidated-destination travelers are cleared (`cancelled += 1`).
## - Mid-transit travelers decrement `eta_seasons` and step `route_step_id` proportionally along
##   on-demand reconstructed waypoints from [NpcTravelCostMatrix].
## - Arriving travelers (`eta_seasons <= 0`) update `location_id = dest_id`, clear `agent.travel`,
##   stamp `agent.last_notable_season = abs_season` when Tier 0/1, call `db.mark_hook_dirty(pid)`,
##   and emit `{pid, origin_id, dest_id, goal_id, hook_kind, dest_ref_id}` in `arrived`.
##
## Returns `{stepped: int, arrived: Array, cancelled: int}`.
static func step_season(
	db: WorldDB,
	gd: GameData,
	abs_season: int,
	snap: Dictionary = {},
	matrix: _TravelCostMatrix = null,
	build_arrival_dicts: bool = true
) -> Dictionary:
	var arrivals: Array = []
	var stepped: int = 0
	var cancelled: int = 0
	if db == null:
		return {"stepped": 0, "arrived": arrivals, "cancelled": 0}

	var idx: Dictionary = _ensure_traveling_index(db)
	if idx.is_empty():
		return {"stepped": 0, "arrived": arrivals, "cancelled": 0}

	var people_tbl: Dictionary = db.table_view("people")
	var places_tbl: Dictionary = db.table_view("places")
	var items_tbl: Dictionary = db.table_view("items")
	var has_places: bool = not places_tbl.is_empty()
	var sc_v: Variant = snap.get("_static_cache", null)
	var has_hidden_places: bool = true
	var hidden_places_set: Dictionary = {}
	if sc_v is Dictionary:
		has_hidden_places = bool((sc_v as Dictionary).get("has_hidden_places", true))
		if has_hidden_places:
			hidden_places_set = (sc_v as Dictionary).get("hidden_places", {}) as Dictionary
	var vsets: Dictionary = _build_snap_valid_sets(db, snap)
	var has_sr_snap: bool = bool(vsets["has_sr_snap"])
	var sr_ref_set: Dictionary = vsets["sr_ref_set"] as Dictionary
	var sr_place_set: Dictionary = vsets["sr_place_set"] as Dictionary
	var has_auc_snap: bool = bool(vsets["has_auc_snap"])
	var auc_open_ref_set: Dictionary = vsets["auc_open_ref_set"] as Dictionary
	var auc_place_set: Dictionary = vsets["auc_place_set"] as Dictionary
	var war_ref_set: Dictionary = vsets["war_ref_set"] as Dictionary
	var has_war_places: bool = bool(vsets["has_war_places"])
	var war_place_set: Dictionary = vsets["war_place_set"] as Dictionary

	var mat: _TravelCostMatrix = matrix
	var use_native: bool = WorldSimBackend.is_native_available()
	var mat_p2i: Dictionary = {}
	var native_mat_ok: bool = false
	if use_native and mat != null:
		native_mat_ok = WorldSimBackend.ensure_travel_matrix_registered(mat)
		if native_mat_ok:
			mat_p2i = mat._place_id_to_idx
		else:
			use_native = false

	# Native C++ cached AgencyWorldState fast path (zero GDScript arrival/cancel/sort loops).
	if (
		use_native
		and native_mat_ok
		and db.is_agency_native_ready()
		and WorldSimBackend.has_agency_cached_kernels()
	):
		var cached_res: Dictionary = _step_season_native_cached(
			db,
			abs_season,
			snap,
			mat,
			idx,
			places_tbl,
			items_tbl,
			has_places,
			has_hidden_places,
			hidden_places_set,
			vsets,
			build_arrival_dicts
		)
		if not cached_res.is_empty():
			return cached_res

	# Native C++ packed active-traveler fast path (`~1.5 ms` vs `~9-14 ms` for 1,400+ travelers).
	if use_native and native_mat_ok and idx.size() >= 64 and db.is_people_soa_ready():
		var packed_res: Dictionary = _step_season_native_packed(
			db,
			abs_season,
			snap,
			mat,
			idx,
			people_tbl,
			places_tbl,
			items_tbl,
			has_places,
			has_hidden_places,
			hidden_places_set,
			vsets
		)
		if not packed_res.is_empty():
			return packed_res

	var n_trav: int = idx.size()
	var mid_travel_dicts: Array = []
	var mid_o_idx := PackedInt32Array()
	var mid_d_idx := PackedInt32Array()
	var mid_realm := PackedInt32Array()
	var mid_elapsed := PackedInt32Array()
	var mid_total := PackedInt32Array()
	if use_native:
		mid_travel_dicts.resize(n_trav)
		mid_o_idx.resize(n_trav)
		mid_d_idx.resize(n_trav)
		mid_realm.resize(n_trav)
		mid_elapsed.resize(n_trav)
		mid_total.resize(n_trav)
	var n_mid: int = 0
	var to_erase: Array[String] = []
	var to_cancel: Array[String] = []
	var to_arrive: Array = []

	for raw_pid in idx:
		var pid: String = raw_pid as String if raw_pid is String else str(raw_pid)
		var raw_p: Variant = people_tbl.get(pid, null)
		if not (raw_p is Dictionary):
			to_erase.append(pid)
			cancelled += 1
			continue
		var p_ro: Dictionary = raw_p as Dictionary
		var agent_v: Variant = p_ro.get("agent", null)
		if not (agent_v is Dictionary):
			to_erase.append(pid)
			continue
		var agent_ro: Dictionary = agent_v as Dictionary
		var travel_v: Variant = agent_ro.get("travel", null)
		if not (travel_v is Dictionary) or (travel_v as Dictionary).is_empty():
			to_erase.append(pid)
			continue
		var travel_ro: Dictionary = travel_v as Dictionary

		if p_ro.get("alive") != true or p_ro.get("is_beast") == true or p_ro.get("is_player") == true:
			to_cancel.append(pid)
			continue

		var dest_v: Variant = travel_ro.get("dest_id", "")
		var dest_id: String = dest_v as String if dest_v is String else str(dest_v).strip_edges()
		var dest_ok: bool = dest_id != ""
		if dest_ok and has_places:
			if not places_tbl.has(dest_id):
				dest_ok = false
			elif has_hidden_places:
				if not hidden_places_set.is_empty():
					dest_ok = not hidden_places_set.has(dest_id)
				else:
					var pl_v: Variant = places_tbl[dest_id]
					if pl_v is Dictionary and (pl_v as Dictionary).get("hidden") == true:
						dest_ok = false

		if dest_ok:
			var hk_v: Variant = travel_ro.get("hook_kind", "")
			var hook_kind: String = hk_v as String if hk_v is String else str(hk_v).strip_edges().to_lower()
			var ref_v: Variant = travel_ro.get("dest_ref_id", "")
			var dest_ref_id: String = ref_v as String if ref_v is String else str(ref_v).strip_edges()
			var cat: int = int(_HOOK_VALID_CAT.get(hook_kind, 0))
			if cat == 0 and hook_kind != "":
				var hk_lo: String = hook_kind.strip_edges().to_lower()
				if hk_lo != hook_kind:
					cat = int(_HOOK_VALID_CAT.get(hk_lo, 0))
			if dest_ref_id != "" and (cat == 1 or people_tbl.has(dest_ref_id) or (dest_ref_id.begins_with("p") and db.table_of(dest_ref_id) == "people")):
				var trec_v: Variant = people_tbl.get(dest_ref_id, null)
				dest_ok = (
					trec_v is Dictionary
					and (trec_v as Dictionary).get("alive") == true
					and str((trec_v as Dictionary).get("location_id", "")) == dest_id
				)
			elif cat == 2:
				if has_sr_snap:
					dest_ok = (sr_ref_set.has(dest_ref_id) or (dest_ref_id == dest_id and sr_place_set.has(dest_id))) if dest_ref_id != "" else sr_place_set.has(dest_id)
				else:
					dest_ok = _is_secret_realm_active(db, snap, dest_id, dest_ref_id)
			elif cat == 3:
				if has_auc_snap:
					dest_ok = auc_open_ref_set.has(dest_ref_id) if dest_ref_id != "" else auc_place_set.has(dest_id)
				else:
					dest_ok = _is_auction_active(db, snap, dest_id, dest_ref_id)
			elif cat == 4:
				if dest_ref_id != "":
					dest_ok = war_ref_set.has(dest_ref_id)
				elif has_war_places:
					dest_ok = war_place_set.has(dest_id)
				else:
					dest_ok = _is_war_active(db, snap, dest_id, dest_ref_id)
			elif cat == 5 and dest_ref_id != "":
				dest_ok = _is_destination_valid_fast(db, snap, travel_ro, places_tbl, has_places, people_tbl, items_tbl, vsets)

		if not dest_ok:
			to_cancel.append(pid)
			continue

		var next_eta: int = int(travel_ro.get("eta_seasons", 1)) - 1
		var orig_v: Variant = travel_ro.get("origin_id", p_ro.get("location_id", ""))
		var origin_id: String = orig_v as String if orig_v is String else str(orig_v)

		if next_eta > 0:
			var total_seasons: int = maxi(1, int(travel_ro.get("total_seasons", next_eta + 1)))
			if mat == null:
				mat = _TravelCostMatrix.get_or_build(gd, db)
			var realm_index: int = clampi(int(p_ro.get("realm_index", 0)), 0, 4)
			travel_ro["eta_seasons"] = next_eta
			if agent_ro.get("state") != STATE_TRAVELING:
				agent_ro["state"] = STATE_TRAVELING
			if use_native:
				if not native_mat_ok:
					native_mat_ok = WorldSimBackend.ensure_travel_matrix_registered(mat)
					mat_p2i = mat._place_id_to_idx
					if not native_mat_ok:
						use_native = false
				if native_mat_ok:
					var oi_v: Variant = mat_p2i.get(origin_id, null)
					var di_v: Variant = mat_p2i.get(dest_id, null)
					if oi_v != null and di_v != null:
						mid_travel_dicts[n_mid] = travel_ro
						mid_o_idx[n_mid] = int(oi_v)
						mid_d_idx[n_mid] = int(di_v)
						mid_realm[n_mid] = realm_index
						mid_elapsed[n_mid] = total_seasons - next_eta
						mid_total[n_mid] = total_seasons
						n_mid += 1
				else:
					var next_step_fb: String = mat.step_place_id(
						origin_id, dest_id, realm_index, total_seasons - next_eta, total_seasons
					)
					if next_step_fb != "":
						travel_ro["route_step_id"] = next_step_fb
			else:
				var next_step: String = mat.step_place_id(
					origin_id, dest_id, realm_index, total_seasons - next_eta, total_seasons
				)
				if next_step != "":
					travel_ro["route_step_id"] = next_step
			stepped += 1
		else:
			var goal_id: String = str(travel_ro.get("goal_id", ""))
			var hook_kind_a: String = str(travel_ro.get("hook_kind", ""))
			var dest_ref_id_a: String = str(travel_ro.get("dest_ref_id", ""))
			var agent: Dictionary = agent_ro.duplicate(false)
			agent.erase("travel")
			agent.erase("ambitions")
			_record_visited_cycle_on_arrival(agent, hook_kind_a, dest_ref_id_a)
			var eff_tier: int = mini(int(agent.get("tier", 2)), int(agent.get("sticky_tier", 2)))
			if eff_tier <= 1:
				agent["last_notable_season"] = abs_season
			agent["state"] = STATE_IN_ARC if str(agent.get("arc_id", "")) != "" else STATE_IDLE
			var next_agent: Variant = null if _is_default_idle_tier2_agent(agent) else agent
			to_arrive.append([pid, dest_id, next_agent])
			to_erase.append(pid)
			stepped += 1
			arrivals.append({
				"pid": pid,
				"origin_id": origin_id,
				"dest_id": dest_id,
				"goal_id": goal_id,
				"hook_kind": hook_kind_a,
				"dest_ref_id": dest_ref_id_a,
			})

	for arr_commit in to_arrive:
		db.move_person_location_and_agent_fast(arr_commit[0] as String, arr_commit[1] as String, arr_commit[2])
	for pid_e in to_erase:
		idx.erase(pid_e)
	if not to_cancel.is_empty():
		to_cancel.sort()
		for pid_c in to_cancel:
			clear_travel(db, pid_c)
			cancelled += 1
	if arrivals.size() > 1:
		arrivals.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["pid"]) < str(b["pid"]))

	if n_mid > 0 and mat != null:
		if n_mid != mid_o_idx.size():
			mid_o_idx.resize(n_mid)
			mid_d_idx.resize(n_mid)
			mid_realm.resize(n_mid)
			mid_elapsed.resize(n_mid)
			mid_total.resize(n_mid)
		var step_idxs: PackedInt32Array = WorldSimBackend.agency_step_travelers_batch(
			mat.cache_key(), mid_o_idx, mid_d_idx, mid_realm, mid_elapsed, mid_total
		)
		var mat_pids: PackedStringArray = mat.place_ids
		if step_idxs.size() == n_mid:
			var n_mp: int = mat_pids.size()
			for mi in n_mid:
				var sidx: int = step_idxs[mi]
				if sidx >= 0 and sidx < n_mp:
					(mid_travel_dicts[mi] as Dictionary)["route_step_id"] = mat_pids[sidx]
		else:
			for mi in n_mid:
				var tr_d: Dictionary = mid_travel_dicts[mi] as Dictionary
				var ns: String = mat.step_place_id(
					mat_pids[mid_o_idx[mi]], mat_pids[mid_d_idx[mi]], mid_realm[mi], mid_elapsed[mi], mid_total[mi]
				)
				if ns != "":
					tr_d["route_step_id"] = ns

	return {
		"stepped": stepped,
		"arrived": arrivals,
		"cancelled": cancelled,
	}


## Read-only helper returning canonically sorted IDs of all living non-beast non-player NPCs
## currently holding an active `agent.travel` record (for `GameQuery.active_travelers()` /
## `incoming_travelers()`).
static func active_traveler_ids(db: WorldDB) -> PackedStringArray:
	var out := PackedStringArray()
	if db == null:
		return out
	var idx: Dictionary = _ensure_traveling_index(db)
	if idx.is_empty():
		return out
	var people_tbl: Dictionary = db.table_view("people")
	var valid: Array[String] = []
	for raw_pid in idx:
		var pid: String = str(raw_pid)
		var raw_p: Variant = people_tbl.get(pid, null)
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
			continue
		var av: Variant = p.get("agent", null)
		if av is Dictionary and (av as Dictionary).get("travel", null) is Dictionary and not ((av as Dictionary)["travel"] as Dictionary).is_empty():
			valid.append(pid)
	valid.sort()
	out.resize(valid.size())
	for i in valid.size():
		out[i] = valid[i]
	return out


# --- Internal Helpers -----------------------------------------------------------------------------


static func _packed_new_store(db: WorldDB, mat_key: String) -> Dictionary:
	return {
		"db_ref": weakref(db),
		"mat_key": mat_key,
		"dirty": true,
		"pids": [] as Array[String],
		"slots": PackedInt32Array(),
		"o_mat": PackedInt32Array(),
		"d_mat": PackedInt32Array(),
		"dest_s2": PackedInt32Array(),
		"eta": PackedInt32Array(),
		"total": PackedInt32Array(),
		"prev_step": PackedInt32Array(),
		"cat": PackedByteArray(),
		"ref_slot": PackedInt32Array(),
		"has_ref": PackedByteArray(),
		"travel_dicts": [] as Array,
		"ref_ids": [] as Array[String],
		"pos_by_pid": {} as Dictionary,
	}


static func _packed_remove_pid(db_id: int, pid: String) -> void:
	var st_v: Variant = _packed_by_db.get(db_id, null)
	if not (st_v is Dictionary):
		return
	var st: Dictionary = st_v as Dictionary
	var pos_map: Dictionary = st["pos_by_pid"] as Dictionary
	var pos_v: Variant = pos_map.get(pid, null)
	if pos_v == null:
		return
	_packed_swap_pop(st, int(pos_v))


static func _packed_swap_pop(st: Dictionary, pos: int) -> void:
	var pids: Array[String] = st["pids"] as Array[String]
	var last: int = pids.size() - 1
	if pos < 0 or pos > last:
		return
	var pos_map: Dictionary = st["pos_by_pid"] as Dictionary
	var rem_pid: String = pids[pos]
	pos_map.erase(rem_pid)
	var slots: PackedInt32Array = st["slots"]
	st["slots"] = PackedInt32Array()
	var o_mat: PackedInt32Array = st["o_mat"]
	st["o_mat"] = PackedInt32Array()
	var d_mat: PackedInt32Array = st["d_mat"]
	st["d_mat"] = PackedInt32Array()
	var dest_s2: PackedInt32Array = st["dest_s2"]
	st["dest_s2"] = PackedInt32Array()
	var eta: PackedInt32Array = st["eta"]
	st["eta"] = PackedInt32Array()
	var total: PackedInt32Array = st["total"]
	st["total"] = PackedInt32Array()
	var prev_step: PackedInt32Array = st["prev_step"]
	st["prev_step"] = PackedInt32Array()
	var cat: PackedByteArray = st["cat"]
	st["cat"] = PackedByteArray()
	var ref_slot: PackedInt32Array = st["ref_slot"]
	st["ref_slot"] = PackedInt32Array()
	var has_ref: PackedByteArray = st["has_ref"]
	st["has_ref"] = PackedByteArray()
	var tr_dicts: Array = st["travel_dicts"] as Array
	var ref_ids: Array[String] = st["ref_ids"] as Array[String]
	if pos != last:
		var moved_pid: String = pids[last]
		pids[pos] = moved_pid
		slots[pos] = slots[last]
		o_mat[pos] = o_mat[last]
		d_mat[pos] = d_mat[last]
		dest_s2[pos] = dest_s2[last]
		eta[pos] = eta[last]
		total[pos] = total[last]
		prev_step[pos] = prev_step[last]
		cat[pos] = cat[last]
		ref_slot[pos] = ref_slot[last]
		has_ref[pos] = has_ref[last]
		tr_dicts[pos] = tr_dicts[last]
		ref_ids[pos] = ref_ids[last]
		pos_map[moved_pid] = pos
	pids.pop_back()
	tr_dicts.pop_back()
	ref_ids.pop_back()
	slots.resize(last)
	o_mat.resize(last)
	d_mat.resize(last)
	dest_s2.resize(last)
	eta.resize(last)
	total.resize(last)
	prev_step.resize(last)
	cat.resize(last)
	ref_slot.resize(last)
	has_ref.resize(last)
	st["slots"] = slots
	st["o_mat"] = o_mat
	st["d_mat"] = d_mat
	st["dest_s2"] = dest_s2
	st["eta"] = eta
	st["total"] = total
	st["prev_step"] = prev_step
	st["cat"] = cat
	st["ref_slot"] = ref_slot
	st["has_ref"] = has_ref


static func _packed_swap_pop_many(st: Dictionary, sorted_desc_indices: PackedInt32Array) -> void:
	var n_rem: int = sorted_desc_indices.size()
	if n_rem == 0:
		return
	var pids: Array[String] = st["pids"] as Array[String]
	var pos_map: Dictionary = st["pos_by_pid"] as Dictionary
	var tr_dicts: Array = st["travel_dicts"] as Array
	var ref_ids: Array[String] = st["ref_ids"] as Array[String]
	# Detach all 10 PackedArrays ONCE (refcount 1!) and resize ONCE at end!
	var slots: PackedInt32Array = st["slots"]
	st["slots"] = PackedInt32Array()
	var o_mat: PackedInt32Array = st["o_mat"]
	st["o_mat"] = PackedInt32Array()
	var d_mat: PackedInt32Array = st["d_mat"]
	st["d_mat"] = PackedInt32Array()
	var dest_s2: PackedInt32Array = st["dest_s2"]
	st["dest_s2"] = PackedInt32Array()
	var eta: PackedInt32Array = st["eta"]
	st["eta"] = PackedInt32Array()
	var total: PackedInt32Array = st["total"]
	st["total"] = PackedInt32Array()
	var prev_step: PackedInt32Array = st["prev_step"]
	st["prev_step"] = PackedInt32Array()
	var cat: PackedByteArray = st["cat"]
	st["cat"] = PackedByteArray()
	var ref_slot: PackedInt32Array = st["ref_slot"]
	st["ref_slot"] = PackedInt32Array()
	var has_ref: PackedByteArray = st["has_ref"]
	st["has_ref"] = PackedByteArray()

	var cur_n: int = pids.size()
	for k in range(n_rem - 1, -1, -1):
		var pos: int = sorted_desc_indices[k]
		var last: int = cur_n - 1
		if pos < 0 or pos > last:
			continue
		pos_map.erase(pids[pos])
		if pos != last:
			var moved_pid: String = pids[last]
			pids[pos] = moved_pid
			slots[pos] = slots[last]
			o_mat[pos] = o_mat[last]
			d_mat[pos] = d_mat[last]
			dest_s2[pos] = dest_s2[last]
			eta[pos] = eta[last]
			total[pos] = total[last]
			prev_step[pos] = prev_step[last]
			cat[pos] = cat[last]
			ref_slot[pos] = ref_slot[last]
			has_ref[pos] = has_ref[last]
			tr_dicts[pos] = tr_dicts[last]
			ref_ids[pos] = ref_ids[last]
			pos_map[moved_pid] = pos
		cur_n = last

	pids.resize(cur_n)
	tr_dicts.resize(cur_n)
	ref_ids.resize(cur_n)
	slots.resize(cur_n)
	o_mat.resize(cur_n)
	d_mat.resize(cur_n)
	dest_s2.resize(cur_n)
	eta.resize(cur_n)
	total.resize(cur_n)
	prev_step.resize(cur_n)
	cat.resize(cur_n)
	ref_slot.resize(cur_n)
	has_ref.resize(cur_n)
	st["slots"] = slots
	st["o_mat"] = o_mat
	st["d_mat"] = d_mat
	st["dest_s2"] = dest_s2
	st["eta"] = eta
	st["total"] = total
	st["prev_step"] = prev_step
	st["cat"] = cat
	st["ref_slot"] = ref_slot
	st["has_ref"] = has_ref


static func _packed_upsert_one(
	st: Dictionary,
	_db: WorldDB,
	pid: String,
	sl: int,
	travel_ro: Dictionary,
	mat_p2i: Dictionary,
	s2_p2i: Dictionary,
	pslot: Dictionary
) -> void:
	var orig_v: Variant = travel_ro.get("origin_id", "")
	var orig_s: String = orig_v as String if orig_v is String else str(orig_v)
	var dest_v: Variant = travel_ro.get("dest_id", "")
	var dest_s: String = dest_v as String if dest_v is String else str(dest_v).strip_edges()
	var step_v: Variant = travel_ro.get("route_step_id", orig_s)
	var step_s: String = step_v as String if step_v is String else str(step_v)
	var oi: int = int(mat_p2i.get(orig_s, -1))
	var di: int = int(mat_p2i.get(dest_s, -1))
	var si: int = int(mat_p2i.get(step_s, -1))
	var ds2: int = int(s2_p2i.get(dest_s, -1))
	var eta_v: int = int(travel_ro.get("eta_seasons", 1))
	var tot_v: int = maxi(1, int(travel_ro.get("total_seasons", eta_v)))
	var hk_v: Variant = travel_ro.get("hook_kind", "")
	var hk_s: String = hk_v as String if hk_v is String else str(hk_v).strip_edges().to_lower()
	var cat_v: int = int(_HOOK_VALID_CAT.get(hk_s, 0))
	if cat_v == 0 and hk_s != "":
		var hk_lo: String = hk_s.strip_edges().to_lower()
		if hk_lo != hk_s:
			cat_v = int(_HOOK_VALID_CAT.get(hk_lo, 0))
	var ref_v: Variant = travel_ro.get("dest_ref_id", "")
	var ref_s: String = ref_v as String if ref_v is String else str(ref_v).strip_edges()
	var href: int = 1 if ref_s != "" else 0
	var rsl: int = int(pslot.get(ref_s, -1)) if (href == 1 and cat_v == 1) else -1

	var pos_map: Dictionary = st["pos_by_pid"] as Dictionary
	var slots: PackedInt32Array = st["slots"]
	st["slots"] = PackedInt32Array()
	var o_mat: PackedInt32Array = st["o_mat"]
	st["o_mat"] = PackedInt32Array()
	var d_mat: PackedInt32Array = st["d_mat"]
	st["d_mat"] = PackedInt32Array()
	var dest_s2: PackedInt32Array = st["dest_s2"]
	st["dest_s2"] = PackedInt32Array()
	var eta: PackedInt32Array = st["eta"]
	st["eta"] = PackedInt32Array()
	var total: PackedInt32Array = st["total"]
	st["total"] = PackedInt32Array()
	var prev_step: PackedInt32Array = st["prev_step"]
	st["prev_step"] = PackedInt32Array()
	var cat: PackedByteArray = st["cat"]
	st["cat"] = PackedByteArray()
	var ref_slot: PackedInt32Array = st["ref_slot"]
	st["ref_slot"] = PackedInt32Array()
	var has_ref: PackedByteArray = st["has_ref"]
	st["has_ref"] = PackedByteArray()
	var pids: Array[String] = st["pids"] as Array[String]
	var tr_dicts: Array = st["travel_dicts"] as Array
	var ref_ids: Array[String] = st["ref_ids"] as Array[String]

	var pos_v: Variant = pos_map.get(pid, null)
	if pos_v != null:
		var pos: int = int(pos_v)
		slots[pos] = sl
		o_mat[pos] = oi
		d_mat[pos] = di
		dest_s2[pos] = ds2
		eta[pos] = eta_v
		total[pos] = tot_v
		prev_step[pos] = si
		cat[pos] = cat_v
		ref_slot[pos] = rsl
		has_ref[pos] = href
		tr_dicts[pos] = travel_ro
		ref_ids[pos] = ref_s
	else:
		var pos: int = pids.size()
		pos_map[pid] = pos
		pids.append(pid)
		tr_dicts.append(travel_ro)
		ref_ids.append(ref_s)
		slots.append(sl)
		o_mat.append(oi)
		d_mat.append(di)
		dest_s2.append(ds2)
		eta.append(eta_v)
		total.append(tot_v)
		prev_step.append(si)
		cat.append(cat_v)
		ref_slot.append(rsl)
		has_ref.append(href)
	st["slots"] = slots
	st["o_mat"] = o_mat
	st["d_mat"] = d_mat
	st["dest_s2"] = dest_s2
	st["eta"] = eta
	st["total"] = total
	st["prev_step"] = prev_step
	st["cat"] = cat
	st["ref_slot"] = ref_slot
	st["has_ref"] = has_ref


static func _step_season_native_cached(
	db: WorldDB,
	abs_season: int,
	snap: Dictionary,
	mat: _TravelCostMatrix,
	idx: Dictionary,
	places_tbl: Dictionary,
	items_tbl: Dictionary,
	has_places: bool,
	has_hidden_places: bool,
	hidden_places_set: Dictionary,
	vsets: Dictionary,
	build_arrival_dicts: bool = true
) -> Dictionary:
	var mat_key: String = mat.cache_key()
	if mat_key == "":
		return {}
	var db_id: int = db.get_instance_id()
	var s2_p2i: Dictionary = db.s2_place_to_idx_view()
	var n_s2_places: int = s2_p2i.size()

	var hidden_mask := PackedByteArray()
	if has_hidden_places and not hidden_places_set.is_empty():
		var sc_d: Dictionary = snap.get("_static_cache", {}) as Dictionary
		var cached_hm: Variant = sc_d.get("_hidden_mask", null) if not sc_d.is_empty() else null
		if cached_hm is PackedByteArray and (cached_hm as PackedByteArray).size() == n_s2_places:
			hidden_mask = cached_hm as PackedByteArray
		else:
			hidden_mask.resize(n_s2_places)
			hidden_mask.fill(0)
			for hk in hidden_places_set:
				var hi_v: Variant = s2_p2i.get(hk, null)
				if hi_v != null:
					hidden_mask[int(hi_v)] = 1
			if not sc_d.is_empty():
				sc_d["_hidden_mask"] = hidden_mask

	var sr_mask: PackedByteArray
	var has_sr_snap: bool = bool(vsets["has_sr_snap"])
	if has_sr_snap:
		if _sr_mask_buf.size() != n_s2_places:
			_sr_mask_buf.resize(n_s2_places)
		_sr_mask_buf.fill(0)
		for sp in vsets["sr_place_set"] as Dictionary:
			var si_v: Variant = s2_p2i.get(sp, null)
			if si_v != null:
				_sr_mask_buf[int(si_v)] = 1
		sr_mask = _sr_mask_buf
	else:
		sr_mask = PackedByteArray()

	var auc_mask: PackedByteArray
	var has_auc_snap: bool = bool(vsets["has_auc_snap"])
	if has_auc_snap:
		if _auc_mask_buf.size() != n_s2_places:
			_auc_mask_buf.resize(n_s2_places)
		_auc_mask_buf.fill(0)
		for ap in vsets["auc_place_set"] as Dictionary:
			var ai_v: Variant = s2_p2i.get(ap, null)
			if ai_v != null:
				_auc_mask_buf[int(ai_v)] = 1
		auc_mask = _auc_mask_buf
	else:
		auc_mask = PackedByteArray()

	var war_mask: PackedByteArray
	var has_war_places: bool = bool(vsets["has_war_places"])
	if has_war_places:
		if _war_mask_buf.size() != n_s2_places:
			_war_mask_buf.resize(n_s2_places)
		_war_mask_buf.fill(0)
		for wp in vsets["war_place_set"] as Dictionary:
			var wi_v: Variant = s2_p2i.get(wp, null)
			if wi_v != null:
				_war_mask_buf[int(wi_v)] = 1
		war_mask = _war_mask_buf
	else:
		war_mask = PackedByteArray()

	var tr_dirty: bool = bool(_native_tr_dirty_by_db.get(db_id, false))
	if tr_dirty:
		_native_tr_dirty_by_db.erase(db_id)
	var rem_slots := PackedInt32Array()
	if _native_tr_removed_by_db.has(db_id):
		rem_slots = _native_tr_removed_by_db[db_id] as PackedInt32Array
		_native_tr_removed_by_db.erase(db_id)
	var add_slots := PackedInt32Array()
	if _native_tr_added_by_db.has(db_id):
		add_slots = _native_tr_added_by_db[db_id] as PackedInt32Array
		_native_tr_added_by_db.erase(db_id)

	var res: Dictionary = WorldSimBackend.agency_step_travelers_cached({
		"db_id": db_id,
		"cache_key": mat_key,
		"abs_season": abs_season,
		"slot_recs": db.slot_records_view(),
		"slot_ids": db.slot_ids_view(),
		"traveling_idx": idx,
		"hook_dirty": db.hook_dirty_view(),
		"person_slot": db.person_slots_view(),
		"mat_p2i": mat._place_id_to_idx,
		"mat_place_ids": mat.place_ids,
		"s2_place_ids": db.s2_place_idx_to_id_view(),
		"places_tbl": places_tbl,
		"items_tbl": items_tbl,
		"tr_dirty": tr_dirty,
		"tr_removed_slots": rem_slots,
		"tr_added_slots": add_slots,
		"has_places": has_places,
		"has_hidden_places": has_hidden_places,
		"has_sr_snap": has_sr_snap,
		"has_auc_snap": has_auc_snap,
		"has_war_places": has_war_places,
		"hidden_place_mask": hidden_mask,
		"sr_place_mask": sr_mask,
		"auc_place_mask": auc_mask,
		"war_place_mask": war_mask,
		"auc_open_ref_set": vsets["auc_open_ref_set"],
		"sr_ref_set": vsets["sr_ref_set"],
		"war_ref_set": vsets["war_ref_set"],
		"relic_id_set": snap.get("_relic_id_set", {}),
		"build_arrival_dicts": build_arrival_dicts,
	})
	if res.is_empty():
		return {}
	var moved_slots: PackedInt32Array = res["moved_slots"] as PackedInt32Array
	if not moved_slots.is_empty():
		db.apply_native_travel_moves(
			moved_slots,
			res["moved_pidx"] as PackedInt32Array,
			res["moved_ridx"] as PackedInt32Array
		)
	var arr_list: Array = res.get("arrived", []) as Array
	return {
		"stepped": int(res.get("stepped", 0)),
		"arrived": arr_list,
		"arrived_count": int(res.get("arrived_count", arr_list.size())),
		"cancelled": int(res.get("cancelled", 0)),
		"_used_native_cached": true,
	}


static func _step_season_native_packed(
	db: WorldDB,
	abs_season: int,
	snap: Dictionary,
	mat: _TravelCostMatrix,
	idx: Dictionary,
	people_tbl: Dictionary,
	places_tbl: Dictionary,
	items_tbl: Dictionary,
	has_places: bool,
	has_hidden_places: bool,
	hidden_places_set: Dictionary,
	vsets: Dictionary
) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var mat_key: String = mat.cache_key()
	var mat_p2i: Dictionary = mat._place_id_to_idx
	var mat_pids: PackedStringArray = mat.place_ids
	var s2_p2i: Dictionary = db.s2_place_to_idx_view()
	var pslot: Dictionary = db.person_slots_view()
	var slot_recs: Array = db.slot_records_view()
	var n_s2_places: int = s2_p2i.size()

	var st: Dictionary
	var st_v: Variant = _packed_by_db.get(db_id, null)
	if (
		st_v is Dictionary
		and is_same(((st_v as Dictionary)["db_ref"] as WeakRef).get_ref(), db)
		and str((st_v as Dictionary)["mat_key"]) == mat_key
	):
		st = st_v as Dictionary
	else:
		st = _packed_new_store(db, mat_key)
		_packed_by_db[db_id] = st

	# Sync any externally registered / removed travelers (O(delta) in steady state).
	var pos_map: Dictionary = st["pos_by_pid"] as Dictionary
	if bool(st["dirty"]) or pos_map.size() != idx.size():
		var stale_p: Array[String] = []
		for k_pid in pos_map:
			if not idx.has(k_pid):
				stale_p.append(str(k_pid))
		for sp in stale_p:
			_packed_remove_pid(db_id, sp)
		var missing_erase: Array[String] = []
		for raw_pid in idx:
			var pid_s: String = raw_pid as String if raw_pid is String else str(raw_pid)
			if pos_map.has(pid_s):
				continue
			var raw_p: Variant = people_tbl.get(pid_s, null)
			if not (raw_p is Dictionary):
				missing_erase.append(pid_s)
				continue
			var av: Variant = (raw_p as Dictionary).get("agent", null)
			if not (av is Dictionary):
				missing_erase.append(pid_s)
				continue
			var tv: Variant = (av as Dictionary).get("travel", null)
			if not (tv is Dictionary) or (tv as Dictionary).is_empty():
				missing_erase.append(pid_s)
				continue
			var sl_v: Variant = pslot.get(pid_s, null)
			if sl_v == null:
				return {}
			_packed_upsert_one(st, db, pid_s, int(sl_v), tv as Dictionary, mat_p2i, s2_p2i, pslot)
		for mp in missing_erase:
			idx.erase(mp)
		st["dirty"] = false

	var pids: Array[String] = st["pids"] as Array[String]
	var n_trav: int = pids.size()
	if n_trav == 0:
		return {"stepped": 0, "arrived": [], "cancelled": 0}

	var hidden_mask := PackedByteArray()
	if has_hidden_places and not hidden_places_set.is_empty():
		var sc_d: Dictionary = snap.get("_static_cache", {}) as Dictionary
		var cached_hm: Variant = sc_d.get("_hidden_mask", null) if not sc_d.is_empty() else null
		if cached_hm is PackedByteArray and (cached_hm as PackedByteArray).size() == n_s2_places:
			hidden_mask = cached_hm as PackedByteArray
		else:
			hidden_mask.resize(n_s2_places)
			hidden_mask.fill(0)
			for hk in hidden_places_set:
				var hi_v: Variant = s2_p2i.get(hk, null)
				if hi_v != null:
					hidden_mask[int(hi_v)] = 1
			if not sc_d.is_empty():
				sc_d["_hidden_mask"] = hidden_mask

	var sr_mask: PackedByteArray
	var has_sr_snap: bool = bool(vsets["has_sr_snap"])
	if has_sr_snap:
		if _sr_mask_buf.size() != n_s2_places:
			_sr_mask_buf.resize(n_s2_places)
		_sr_mask_buf.fill(0)
		for sp in vsets["sr_place_set"] as Dictionary:
			var si_v: Variant = s2_p2i.get(sp, null)
			if si_v != null:
				_sr_mask_buf[int(si_v)] = 1
		sr_mask = _sr_mask_buf
	else:
		sr_mask = PackedByteArray()

	var auc_mask: PackedByteArray
	var has_auc_snap: bool = bool(vsets["has_auc_snap"])
	if has_auc_snap:
		if _auc_mask_buf.size() != n_s2_places:
			_auc_mask_buf.resize(n_s2_places)
		_auc_mask_buf.fill(0)
		for ap in vsets["auc_place_set"] as Dictionary:
			var ai_v: Variant = s2_p2i.get(ap, null)
			if ai_v != null:
				_auc_mask_buf[int(ai_v)] = 1
		auc_mask = _auc_mask_buf
	else:
		auc_mask = PackedByteArray()

	var war_mask: PackedByteArray
	var has_war_places: bool = bool(vsets["has_war_places"])
	if has_war_places:
		if _war_mask_buf.size() != n_s2_places:
			_war_mask_buf.resize(n_s2_places)
		_war_mask_buf.fill(0)
		for wp in vsets["war_place_set"] as Dictionary:
			var wi_v: Variant = s2_p2i.get(wp, null)
			if wi_v != null:
				_war_mask_buf[int(wi_v)] = 1
		war_mask = _war_mask_buf
	else:
		war_mask = PackedByteArray()

	var soa: Dictionary = db.agency_soa_view()
	var res: Dictionary = WorldSimBackend.agency_step_active_travelers({
		"cache_key": mat_key,
		"n_places": n_s2_places,
		"has_places": has_places,
		"has_hidden_places": has_hidden_places,
		"has_sr_snap": has_sr_snap,
		"has_auc_snap": has_auc_snap,
		"has_war_places": has_war_places,
		"s2_flags": soa["s2_flags"],
		"s2_realm": soa["s2_realm"],
		"s2_place_idx": soa["s2_place_idx"],
		"hidden_place_mask": hidden_mask,
		"sr_place_mask": sr_mask,
		"auc_place_mask": auc_mask,
		"war_place_mask": war_mask,
		"tr_slot": st["slots"],
		"tr_o_mat": st["o_mat"],
		"tr_d_mat": st["d_mat"],
		"tr_dest_s2": st["dest_s2"],
		"tr_eta": st["eta"],
		"tr_total": st["total"],
		"tr_prev_step_mat": st["prev_step"],
		"tr_cat": st["cat"],
		"tr_ref_slot": st["ref_slot"],
		"tr_has_ref": st["has_ref"],
	})
	if res.is_empty():
		return {}

	var out_eta: PackedInt32Array = res["out_eta"] as PackedInt32Array
	var out_step: PackedInt32Array = res["out_step_mat"] as PackedInt32Array
	var arrived_idx: PackedInt32Array = res["arrived_idx"] as PackedInt32Array
	var cancelled_idx: PackedInt32Array = res["cancelled_idx"] as PackedInt32Array
	var verify_idx: PackedInt32Array = res["verify_idx"] as PackedInt32Array
	var mid_valid_idx: PackedInt32Array = res["mid_valid_idx"] as PackedInt32Array
	var step_changed_idx: PackedInt32Array = res["step_changed_idx"] as PackedInt32Array

	var tr_dicts: Array = st["travel_dicts"] as Array
	var slots: PackedInt32Array = st["slots"] as PackedInt32Array
	var prev_step: PackedInt32Array = st["prev_step"] as PackedInt32Array
	var eta_arr: PackedInt32Array = out_eta
	var n_mp: int = mat_pids.size()

	# 1. Fast in-place update of confirmed valid mid-transit travelers!
	var stepped: int = mid_valid_idx.size()
	for i in mid_valid_idx:
		(tr_dicts[i] as Dictionary)["eta_seasons"] = eta_arr[i]
	for i in step_changed_idx:
		var sm: int = out_step[i]
		if sm >= 0 and sm < n_mp:
			(tr_dicts[i] as Dictionary)["route_step_id"] = mat_pids[sm]
			prev_step[i] = sm

	# 2. Fast O(1) validation for verify_idx (auction/relic/SR/war with non-empty dest_ref_id).
	var ref_ids_arr: Array[String] = st["ref_ids"] as Array[String]
	var cats_arr: PackedByteArray = st["cat"] as PackedByteArray
	var auc_open_ref_set: Dictionary = vsets["auc_open_ref_set"] as Dictionary
	var war_ref_set: Dictionary = vsets["war_ref_set"] as Dictionary
	var sr_ref_set: Dictionary = vsets["sr_ref_set"] as Dictionary
	var relic_id_set: Dictionary = snap.get("_relic_id_set", {}) as Dictionary
	var extra_arrived: PackedInt32Array = PackedInt32Array()
	var extra_cancelled: PackedInt32Array = PackedInt32Array()
	for i in verify_idx:
		var cat_i: int = cats_arr[i]
		var rid_i: String = ref_ids_arr[i]
		var ok_v: bool = false
		if cat_i == 3 and has_auc_snap and rid_i != "":
			ok_v = auc_open_ref_set.has(rid_i)
		elif cat_i == 5 and rid_i != "" and relic_id_set.has(rid_i):
			ok_v = true
		elif cat_i == 4 and rid_i != "":
			ok_v = war_ref_set.has(rid_i)
		elif cat_i == 2 and has_sr_snap and rid_i != "" and sr_ref_set.has(rid_i):
			ok_v = true
		else:
			ok_v = _is_destination_valid_fast(db, snap, tr_dicts[i] as Dictionary, places_tbl, has_places, people_tbl, items_tbl, vsets)
		if not ok_v:
			extra_cancelled.append(i)
			continue
		var ne: int = eta_arr[i]
		if ne > 0:
			var tr_d: Dictionary = tr_dicts[i] as Dictionary
			tr_d["eta_seasons"] = ne
			var sm: int = out_step[i]
			if sm >= 0 and sm < n_mp and sm != prev_step[i]:
				tr_d["route_step_id"] = mat_pids[sm]
				prev_step[i] = sm
			stepped += 1
		else:
			extra_arrived.append(i)

	st["eta"] = eta_arr
	st["prev_step"] = prev_step

	# 3. Process arrivals & cancellations, then swap-remove in descending index order.
	var arrivals: Array = []
	var to_remove: PackedInt32Array = PackedInt32Array()
	var n_arr_tot: int = arrived_idx.size() + extra_arrived.size()
	var n_can_tot: int = cancelled_idx.size() + extra_cancelled.size()
	to_remove.resize(n_arr_tot + n_can_tot)
	var rem_k: int = 0

	for arr_list in [arrived_idx, extra_arrived]:
		for i in arr_list as PackedInt32Array:
			var pid: String = pids[i]
			var sl: int = slots[i]
			var tr_ro: Dictionary = tr_dicts[i] as Dictionary
			var p_ro: Dictionary = slot_recs[sl] as Dictionary
			var agent_v: Variant = p_ro.get("agent", null)
			var agent: Dictionary = (agent_v as Dictionary).duplicate(false) if agent_v is Dictionary else {}
			agent.erase("travel")
			agent.erase("ambitions")
			var hook_kind_p: String = str(tr_ro.get("hook_kind", ""))
			var dest_ref_id_p: String = str(tr_ro.get("dest_ref_id", ""))
			_record_visited_cycle_on_arrival(agent, hook_kind_p, dest_ref_id_p)
			var eff_tier: int = mini(int(agent.get("tier", 2)), int(agent.get("sticky_tier", 2)))
			if eff_tier <= 1:
				agent["last_notable_season"] = abs_season
			agent["state"] = STATE_IN_ARC if str(agent.get("arc_id", "")) != "" else STATE_IDLE
			var next_agent: Variant = null if _is_default_idle_tier2_agent(agent) else agent
			var dest_id: String = str(tr_ro.get("dest_id", ""))
			db.move_person_location_and_agent_fast(pid, dest_id, next_agent)
			idx.erase(pid)
			stepped += 1
			arrivals.append({
				"pid": pid,
				"origin_id": str(tr_ro.get("origin_id", "")),
				"dest_id": dest_id,
				"goal_id": str(tr_ro.get("goal_id", "")),
				"hook_kind": hook_kind_p,
				"dest_ref_id": dest_ref_id_p,
			})
			to_remove[rem_k] = i
			rem_k += 1

	var cancelled: int = 0
	var cancel_pids: Array[String] = []
	for can_list in [cancelled_idx, extra_cancelled]:
		for i in can_list as PackedInt32Array:
			cancel_pids.append(pids[i])
			to_remove[rem_k] = i
			rem_k += 1

	if rem_k > 0:
		to_remove.sort()
		_packed_swap_pop_many(st, to_remove)

	if not cancel_pids.is_empty():
		cancel_pids.sort()
		for pid_c in cancel_pids:
			clear_travel(db, pid_c)
			cancelled += 1

	if arrivals.size() > 1:
		arrivals.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["pid"]) < str(b["pid"]))

	return {
		"stepped": stepped,
		"arrived": arrivals,
		"cancelled": cancelled,
	}


static func _build_snap_valid_sets(db: WorldDB, snap: Dictionary) -> Dictionary:
	var has_sr_snap: bool = snap.has("secret_realms") and snap["secret_realms"] is Array
	var sr_ref_set: Dictionary = {}
	var sr_place_set: Dictionary = {}
	if has_sr_snap:
		for raw_sr in snap["secret_realms"] as Array:
			if not (raw_sr is Dictionary):
				continue
			var sr: Dictionary = raw_sr as Dictionary
			var cid: String = str(sr.get("cycle_id", ""))
			if cid != "":
				sr_ref_set[cid] = true
			var id_s: String = str(sr.get("id", ""))
			if id_s != "":
				sr_ref_set[id_s] = true
			var pid_s: String = str(sr.get("place_id", ""))
			if pid_s != "":
				sr_place_set[pid_s] = true

	var has_auc_snap: bool = snap.has("auction_venues") and snap["auction_venues"] is Array
	var auc_open_ref_set: Dictionary = {}
	var auc_place_set: Dictionary = {}
	if has_auc_snap:
		for raw_a in snap["auction_venues"] as Array:
			if not (raw_a is Dictionary):
				continue
			var ad: Dictionary = raw_a as Dictionary
			var pid_s: String = str(ad.get("place_id", ""))
			if pid_s != "":
				auc_place_set[pid_s] = true
			var st_s: String = str(ad.get("status", "open"))
			if st_s == "" or st_s == "announced" or st_s == "open":
				var aid_s: String = str(ad.get("auction_id", ad.get("id", "")))
				if aid_s != "":
					auc_open_ref_set[aid_s] = true

	var war_ref_set: Dictionary = {}
	if snap.has("war_fronts") and snap["war_fronts"] is Dictionary:
		for wk in snap["war_fronts"] as Dictionary:
			war_ref_set[str(wk)] = true
	var w_wars_v: Variant = db.table_view("world").get(SectPolitics.WARS, null)
	if w_wars_v is Dictionary:
		var wars_v: Variant = (w_wars_v as Dictionary).get("wars", null)
		if wars_v is Array:
			for raw_w in wars_v as Array:
				if not (raw_w is Dictionary):
					continue
				var w: Dictionary = raw_w as Dictionary
				var wid: String = str(w.get("id", w.get("war_id", "")))
				var aid: String = str(w.get("a", ""))
				var did: String = str(w.get("d", ""))
				if wid != "":
					war_ref_set[wid] = true
				if aid != "":
					war_ref_set[aid] = true
				if did != "":
					war_ref_set[did] = true
				if aid != "" and did != "":
					war_ref_set["%s|%s" % [aid, did]] = true
					war_ref_set["%s|%s" % [did, aid]] = true
	for raw_sid in db.table_view("sects"):
		var sv: Variant = db.table_view("sects")[raw_sid]
		if sv is Dictionary:
			var sw_v: Variant = (sv as Dictionary).get("wars", null)
			if sw_v is Array and not (sw_v as Array).is_empty():
				war_ref_set[str(raw_sid)] = true

	var has_war_places: bool = snap.has("_war_place_set") and snap["_war_place_set"] is Dictionary
	var war_place_set: Dictionary = snap["_war_place_set"] as Dictionary if has_war_places else {}

	return {
		"has_sr_snap": has_sr_snap,
		"sr_ref_set": sr_ref_set,
		"sr_place_set": sr_place_set,
		"has_auc_snap": has_auc_snap,
		"auc_open_ref_set": auc_open_ref_set,
		"auc_place_set": auc_place_set,
		"war_ref_set": war_ref_set,
		"has_war_places": has_war_places,
		"war_place_set": war_place_set,
	}


static func _is_destination_valid_fast(
	db: WorldDB,
	snap: Dictionary,
	travel: Dictionary,
	places_tbl: Dictionary,
	has_places: bool,
	people_tbl: Dictionary,
	items_tbl: Dictionary,
	vsets: Dictionary
) -> bool:
	var dest_v: Variant = travel.get("dest_id", "")
	var dest_id: String = dest_v as String if dest_v is String else str(dest_v).strip_edges()
	if dest_id == "":
		return false
	if has_places:
		var pl_v: Variant = places_tbl.get(dest_id, null)
		if pl_v == null:
			return false
		if pl_v is Dictionary and (pl_v as Dictionary).get("hidden") == true:
			return false

	var hk_v: Variant = travel.get("hook_kind", "")
	var hook_kind: String = hk_v as String if hk_v is String else str(hk_v).strip_edges().to_lower()
	var ref_v: Variant = travel.get("dest_ref_id", "")
	var dest_ref_id: String = ref_v as String if ref_v is String else str(ref_v).strip_edges()

	if dest_ref_id != "" and (_PERSON_HOOK_KINDS.has(hook_kind) or people_tbl.has(dest_ref_id) or (dest_ref_id.begins_with("p") and db.table_of(dest_ref_id) == "people")):
		var trec_v: Variant = people_tbl.get(dest_ref_id, null)
		return (
			trec_v is Dictionary
			and (trec_v as Dictionary).get("alive") == true
			and str((trec_v as Dictionary).get("location_id", "")) == dest_id
		)

	if _SECRET_REALM_HOOK_KINDS.has(hook_kind):
		if bool(vsets["has_sr_snap"]):
			if dest_ref_id != "":
				return (vsets["sr_ref_set"] as Dictionary).has(dest_ref_id) or (dest_ref_id == dest_id and (vsets["sr_place_set"] as Dictionary).has(dest_id))
			return (vsets["sr_place_set"] as Dictionary).has(dest_id)
		return _is_secret_realm_active(db, snap, dest_id, dest_ref_id)

	if _AUCTION_HOOK_KINDS.has(hook_kind):
		if bool(vsets["has_auc_snap"]):
			if dest_ref_id != "":
				return (vsets["auc_open_ref_set"] as Dictionary).has(dest_ref_id)
			return (vsets["auc_place_set"] as Dictionary).has(dest_id)
		return _is_auction_active(db, snap, dest_id, dest_ref_id)

	if _WAR_HOOK_KINDS.has(hook_kind):
		if dest_ref_id != "":
			return (vsets["war_ref_set"] as Dictionary).has(dest_ref_id)
		if bool(vsets["has_war_places"]):
			return (vsets["war_place_set"] as Dictionary).has(dest_id)
		return _is_war_active(db, snap, dest_id, dest_ref_id)

	if _RELIC_HOOK_KINDS.has(hook_kind) and dest_ref_id != "":
		if items_tbl.has(dest_ref_id) or (dest_ref_id.begins_with("i") and db.table_of(dest_ref_id) == "items"):
			var it_v: Variant = items_tbl.get(dest_ref_id, null)
			if not (it_v is Dictionary):
				return false
			var it: Dictionary = it_v as Dictionary
			if it.get("destroyed") == true:
				return false
			var owner_v: Variant = it.get("owner_id", "")
			var owner_id: String = owner_v as String if owner_v is String else str(owner_v)
			if owner_id != "" and not places_tbl.has(owner_id):
				return false
			return true
		if bool(vsets["has_sr_snap"]):
			return (vsets["sr_ref_set"] as Dictionary).has(dest_ref_id) or (dest_ref_id == dest_id and (vsets["sr_place_set"] as Dictionary).has(dest_id))
		return _is_secret_realm_active(db, snap, dest_id, dest_ref_id)

	return true


static func _ensure_traveling_index(db: WorldDB) -> Dictionary:
	var db_id: int = db.get_instance_id()
	if _traveling_ids_by_db.has(db_id):
		var wr_v: Variant = _traveling_refs_by_db.get(db_id, null)
		if wr_v is WeakRef and is_same((wr_v as WeakRef).get_ref(), db):
			return _traveling_ids_by_db[db_id] as Dictionary
	var idx: Dictionary = {}
	var people_tbl: Dictionary = db.table_view("people")
	for raw_pid in people_tbl:
		var raw_p: Variant = people_tbl[raw_pid]
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		var av: Variant = p.get("agent", null)
		if not (av is Dictionary):
			continue
		var tv: Variant = (av as Dictionary).get("travel", null)
		if tv is Dictionary and not (tv as Dictionary).is_empty():
			var pid: String = raw_pid if raw_pid is String else str(p.get("id", raw_pid))
			if pid != "":
				idx[pid] = true
	_traveling_ids_by_db[db_id] = idx
	_traveling_refs_by_db[db_id] = weakref(db)
	return idx


static func _erase_from_existing_index(db_id: int, pid: String) -> void:
	if _traveling_ids_by_db.has(db_id):
		(_traveling_ids_by_db[db_id] as Dictionary).erase(pid)


static func _is_cycle_ref_hook(hk_lo: String) -> bool:
	return (
		_SECRET_REALM_HOOK_KINDS.has(hk_lo)
		or _AUCTION_HOOK_KINDS.has(hk_lo)
		or _RELIC_HOOK_KINDS.has(hk_lo)
		or hk_lo == "tournament"
		or hk_lo == "trade"
	)


static func _record_visited_cycle_on_arrival(agent: Dictionary, hook_kind: String, dest_ref_id: String) -> void:
	if dest_ref_id == "":
		return
	var hk_lo: String = hook_kind.strip_edges().to_lower()
	if not _is_cycle_ref_hook(hk_lo):
		return
	var vc_v: Variant = agent.get("visited_cycle_ids", null)
	var vc: Array = (vc_v as Array).duplicate(false) if vc_v is Array else []
	if not vc.has(dest_ref_id):
		vc.append(dest_ref_id)
		while vc.size() > 8:
			vc.pop_front()
	agent["visited_cycle_ids"] = vc


static func _is_default_idle_tier2_agent(agent: Dictionary) -> bool:
	if agent.is_empty():
		return true
	if agent.has("travel"):
		return false
	for k in agent:
		var ks: String = str(k)
		if not _DEFAULT_IDLE_AGENT_KEYS.has(ks):
			return false
	var st: String = str(agent.get("state", STATE_IDLE))
	if st != "" and st != STATE_IDLE:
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


static func _is_secret_realm_active(db: WorldDB, snap: Dictionary, dest_id: String, dest_ref_id: String) -> bool:
	if snap.has("secret_realms") and snap["secret_realms"] is Array:
		var srs: Array = snap["secret_realms"] as Array
		if dest_ref_id != "":
			for raw_sr in srs:
				if not (raw_sr is Dictionary):
					continue
				var sr: Dictionary = raw_sr as Dictionary
				if (
					str(sr.get("cycle_id", "")) == dest_ref_id
					or str(sr.get("id", "")) == dest_ref_id
					or (dest_ref_id == dest_id and str(sr.get("place_id", "")) == dest_id)
				):
					return true
			return false
		if snap.has("_sr_place_set") and snap["_sr_place_set"] is Dictionary:
			return (snap["_sr_place_set"] as Dictionary).has(dest_id)
		for raw_sr in srs:
			if raw_sr is Dictionary and str((raw_sr as Dictionary).get("place_id", "")) == dest_id:
				return true
		return false

	# Fallback without prebuilt snap: inspect live EvergreenWorldCycles & MapChange cycle state.
	var cur_season: int = int(snap.get("abs_season", Ties.now(db)))
	var active_cycles: Array = EvergreenWorldCycles.get_active_cycles(db, cur_season)
	if dest_ref_id != "":
		for raw_c in active_cycles:
			if not (raw_c is Dictionary):
				continue
			var cyc: Dictionary = raw_c as Dictionary
			if str(cyc.get("id", "")) == dest_ref_id or str(cyc.get("cycle_id", "")) == dest_ref_id:
				return true
		if dest_ref_id == "open_site:" + dest_id or dest_ref_id == dest_id:
			var pl_v: Variant = db.table_view("places").get(dest_id, null)
			if pl_v is Dictionary:
				var pl: Dictionary = pl_v as Dictionary
				var cy_v: Variant = pl.get("cycle", null)
				if cy_v is Dictionary and not (cy_v as Dictionary).is_empty():
					var meta_v: Variant = db.table_view("world").get("w_meta", null)
					var seed_s: String = str((meta_v as Dictionary).get("seed", "")) if meta_v is Dictionary else ""
					return bool(MapChange.realm_state(pl, cur_season, seed_s).get("open", false))
				return true
		return false

	# No dest_ref_id and no snap: verify place cycle if it carries one.
	var pl_v2: Variant = db.table_view("places").get(dest_id, null)
	if pl_v2 is Dictionary:
		var pl2: Dictionary = pl_v2 as Dictionary
		var cy_v2: Variant = pl2.get("cycle", null)
		if cy_v2 is Dictionary and not (cy_v2 as Dictionary).is_empty():
			var meta_v2: Variant = db.table_view("world").get("w_meta", null)
			var seed_s2: String = str((meta_v2 as Dictionary).get("seed", "")) if meta_v2 is Dictionary else ""
			return bool(MapChange.realm_state(pl2, cur_season, seed_s2).get("open", false))
	return true


static func _is_auction_active(db: WorldDB, snap: Dictionary, dest_id: String, dest_ref_id: String) -> bool:
	if snap.has("auction_venues") and snap["auction_venues"] is Array:
		var aucs: Array = snap["auction_venues"] as Array
		if dest_ref_id != "":
			for raw_a in aucs:
				if not (raw_a is Dictionary):
					continue
				var ad: Dictionary = raw_a as Dictionary
				if str(ad.get("auction_id", ad.get("id", ""))) == dest_ref_id:
					var st_s: String = str(ad.get("status", "open"))
					return st_s == "" or st_s == "announced" or st_s == "open"
			return false
		if snap.has("_auction_place_set") and snap["_auction_place_set"] is Dictionary:
			return (snap["_auction_place_set"] as Dictionary).has(dest_id)
		for raw_a in aucs:
			if raw_a is Dictionary and str((raw_a as Dictionary).get("place_id", "")) == dest_id:
				return true
		return false

	if dest_ref_id != "":
		var auc_v: Variant = db.table_view(MarketAuctions.TABLE).get(dest_ref_id, null)
		if auc_v is Dictionary:
			var st: String = str((auc_v as Dictionary).get("status", ""))
			return st == "announced" or st == "open"
		var cur_season: int = int(snap.get("abs_season", Ties.now(db)))
		for raw_c in EvergreenWorldCycles.get_active_cycles(db, cur_season):
			if not (raw_c is Dictionary):
				continue
			var cyc: Dictionary = raw_c as Dictionary
			if (
				str(cyc.get("id", "")) == dest_ref_id
				or str(cyc.get("auction_id", "")) == dest_ref_id
			):
				return true
		return false
	return true


static func _is_war_active(db: WorldDB, snap: Dictionary, dest_id: String, dest_ref_id: String) -> bool:
	if dest_ref_id != "":
		if snap.has("war_fronts") and snap["war_fronts"] is Dictionary:
			var wf: Dictionary = snap["war_fronts"] as Dictionary
			if wf.has(dest_ref_id):
				return true
		var w_wars_v: Variant = db.table_view("world").get(SectPolitics.WARS, null)
		if w_wars_v is Dictionary:
			var wars_v: Variant = (w_wars_v as Dictionary).get("wars", null)
			if wars_v is Array:
				for raw_w in wars_v as Array:
					if not (raw_w is Dictionary):
						continue
					var w: Dictionary = raw_w as Dictionary
					var wid: String = str(w.get("id", w.get("war_id", "")))
					var aid: String = str(w.get("a", ""))
					var did: String = str(w.get("d", ""))
					if (
						(wid != "" and wid == dest_ref_id)
						or (aid != "" and aid == dest_ref_id)
						or (did != "" and did == dest_ref_id)
						or (aid != "" and did != "" and ("%s|%s" % [aid, did] == dest_ref_id or "%s|%s" % [did, aid] == dest_ref_id))
					):
						return true
		var s_v: Variant = db.table_view("sects").get(dest_ref_id, null)
		if s_v is Dictionary:
			var sw_v: Variant = (s_v as Dictionary).get("wars", null)
			if sw_v is Array and not (sw_v as Array).is_empty():
				return true
		return false

	if snap.has("_war_place_set") and snap["_war_place_set"] is Dictionary:
		return (snap["_war_place_set"] as Dictionary).has(dest_id)
	if snap.has("all_war_places") and snap["all_war_places"] is Array:
		return (snap["all_war_places"] as Array).has(dest_id)
	return true
