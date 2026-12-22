extends RefCounted
## Pure-GDScript S11 pruning accelerators (dead-blocker event/tie/ledger pinning,
## single-pass chronicle/permanent event classification, non-recursive tie-cause scan,
## and permanent lost-item exemption caching). Zero `WorldDB._*` accesses.

const _FAST_PRUNE_AGENCY_TYPES := {
	"npc_agency": true, "arc_seeded": true, "arc_stage": true, "arc_stage_advance": true,
	"arc_duel": true, "arc_climax": true, "arc_resolved": true, "arc_aborted": true,
	"arc_fallback": true, "arc_fallback_resolved": true, "coloc_duel": true,
	"npc_agency_death": true, "tie_formed": true, "tie_end": true, "npc_event": true,
	"province_blight": true, "province_raid": true, "province_beast_tide": true,
	"sect_works": true, "tick_item_decay": true, "milestone_intent": true,
	"milestone_outcome": true, "trait_shift": true, "lineage_founded": true,
}
const _EXPIRING_NEWS_TYPES := {
	"npc_event": true, "auction_announced": true, "auction_settled": true,
	"tie_end": true, "sect_feud": true, "sect_pact": true,
	"sect_treaty_signed": true, "sect_war_battle": true,
}
const _EXPIRED_NON_NEWS_TICK_TYPES := {
	"tick_death": true, "tick_duel_kill": true, "tick_duel": true,
	"tick_npc_marriage": true, "tick_item_decay": true,
}
const _LEDGER_PERSON_SCALAR_KEYS := {
	"person_id": true, "pid": true, "npc_id": true, "leader_id": true, "founder_id": true,
	"successor_id": true, "predecessor_id": true, "commander_id": true,
	"attacker_leader_id": true, "defender_leader_id": true, "winner_leader_id": true,
	"loser_leader_id": true, "holder_id": true, "owner_id": true, "forger_id": true,
	"creator_id": true, "origin_holder_id": true, "actor_id": true, "from_id": true,
	"to_id": true, "killer_id": true, "victim_id": true, "apex_id": true, "id": true,
}
const _LEDGER_PERSON_ARRAY_KEYS := {
	"people": true, "commanders": true, "leaders": true, "participants": true,
}
const _RELIC_LEGENDARY_RARITIES := {
	"legendary": true,
	"mythic": true,
	"celestial": true,
	"tien_pham": true,
	"cuc_pham": true,
}
const _MAX_DB_ENTRIES: int = 16

static var _evictor_registered: bool = false
static var _lost_exempt_by_db: Dictionary = {}
static var _cast_dead_idx_by_db: Dictionary = {}
static var _tie_cause_epoch: int = 0
static var _tie_cause_core_ref: WeakRef = null


static func _ensure_evictor() -> void:
	if not _evictor_registered:
		_evictor_registered = true
		WorldDB.register_cache_evictor(&"WorldPruningFast", Callable(load(
			"res://src/gameplay/world/world_pruning_fast.gd"
		), "evict_db_cache"))


static func _prune_weak(cache: Dictionary) -> void:
	if cache.size() < _MAX_DB_ENTRIES:
		return
	var stale: Array = []
	for k in cache:
		var ev: Variant = cache[k]
		if not (ev is Dictionary) or not ((ev as Dictionary).get("ref", null) is WeakRef) or ((ev as Dictionary)["ref"] as WeakRef).get_ref() == null:
			stale.append(k)
	for k in stale:
		cache.erase(k)
	if cache.size() >= _MAX_DB_ENTRIES:
		cache.clear()


## Evicts per-WorldDB caches owned by this accelerator.
static func evict_db_cache(db_id: int) -> void:
	_lost_exempt_by_db.erase(db_id)
	_cast_dead_idx_by_db.erase(db_id)
	var core: RefCounted = WorldSimBackend.get_core()
	if core == null and _tie_cause_core_ref != null:
		core = _tie_cause_core_ref.get_ref() as RefCounted
	if core != null and core.has_method(&"evict_tie_cause_cache"):
		core.call(&"evict_tie_cause_cache", db_id)


static func _is_expiring_rel_lull_cast_life(ev_type: String, data: Dictionary) -> bool:
	if ev_type != "cast_life" or data.is_empty() or not _is_truthy(data.get("rel_lull_kind", "")):
		return false
	return not (
		_is_truthy(data.get("tier", null)) or _is_truthy(data.get("authored", false))
		or _is_truthy(data.get("scripted", false)) or _is_truthy(data.get("chronicle", false))
		or _is_truthy(data.get("secret", false)) or _is_truthy(data.get("divine", false))
		or _is_truthy(data.get("id", null)) or _is_truthy(data.get("milestone", false))
		or _is_truthy(data.get("milestone_id", null)) or _is_truthy(data.get("fact", false))
	)


static func _pid_shard_bucket(pid: String, shard_count: int) -> int:
	if shard_count <= 1 or pid.is_empty():
		return 0
	var n_len: int = pid.length()
	if n_len >= 2 and pid.unicode_at(0) == 112:
		var val: int = 0
		var all_digits: bool = true
		for i in range(1, n_len):
			var c: int = pid.unicode_at(i)
			if c >= 48 and c <= 57:
				val = val * 10 + (c - 48)
			else:
				all_digits = false
				break
		if all_digits:
			return posmod(val, shard_count)
	var acc: int = 2166136261
	for i in n_len:
		acc = ((acc ^ pid.unicode_at(i)) * 16777619) & 0x7FFFFFFF
	return posmod(acc, shard_count)


static func _is_truthy(v: Variant) -> bool:
	if v == null:
		return false
	if v is bool:
		return v as bool
	if v is int:
		return (v as int) != 0
	if v is float:
		return (v as float) != 0.0
	if v is String:
		return not (v as String).is_empty()
	if v is Array:
		return not (v as Array).is_empty()
	if v is Dictionary:
		return not (v as Dictionary).is_empty()
	return true


# --- Single-Pass Chronicle / Permanent Event Blocker Classification ---------------


## Single-pass replacement for `has_chronicle_or_bio_event_fast` + `has_permanent_chronicle_event`.
## Returns:
##   - `""`: no blocking event (eligible to compact)
##   - `"PERM"`: permanently protected intrinsic chronicle/hidden/divine/tier/id event (evict forever)
##   - `"<eid>"`: temporary non-player-only blocking event ID (recheck only if `events_tbl` drops `<eid>`)
##   - `"P:<eid>"`: blocked solely by `ev.people.has(player_id)` (recheck on `<eid>` drop or `player_id` change)
static func classify_event_blocker(db: WorldDB, pid: String, player_id: String) -> String:
	var ev_ix: Dictionary = db.event_index_view()
	var bucket_v: Variant = ev_ix.get(pid, null)
	if not (bucket_v is Array) or (bucket_v as Array).is_empty():
		return ""
	var ev_tbl: Dictionary = db.table_view("events")
	var temp_eid: String = ""
	var player_eid: String = ""
	for raw_eid in bucket_v as Array:
		var ev_v: Variant = ev_tbl.get(raw_eid, null)
		if not (ev_v is Dictionary):
			continue
		var ev: Dictionary = ev_v as Dictionary
		var ev_type_v: Variant = ev.get("type", "")
		var ev_type: String = ev_type_v as String if ev_type_v is String else str(ev_type_v)
		if ev_type == "chronicle" or ev_type == "hidden" or ev_type == "divine_intervention":
			return "PERM"
		var data_v: Variant = ev.get("data", null)
		var data: Dictionary = data_v as Dictionary if data_v is Dictionary else {}
		var is_fe: bool = (
			_FAST_PRUNE_AGENCY_TYPES.has(ev_type)
			or _EXPIRING_NEWS_TYPES.has(ev_type)
			or _EXPIRED_NON_NEWS_TICK_TYPES.has(ev_type)
			or _is_expiring_rel_lull_cast_life(ev_type, data)
		)
		if not data.is_empty():
			if (
				_is_truthy(data.get("chronicle", false))
				or _is_truthy(data.get("secret", false))
				or _is_truthy(data.get("divine", false))
				or (
					(_is_truthy(data.get("tier", null)) or _is_truthy(data.get("id", null)))
					if is_fe
					else (data.has("tier") or data.has("id"))
				)
			):
				return "PERM"
		if temp_eid == "":
			if ev_type == "biography" or (not data.is_empty() and (_is_truthy(data.get("authored", false)) or _is_truthy(data.get("biography", false)))):
				temp_eid = raw_eid as String if raw_eid is String else str(raw_eid)
		if temp_eid == "" and player_eid == "" and player_id != "":
			var ev_ppl_v: Variant = ev.get("people", null)
			if ev_ppl_v is Array and (ev_ppl_v as Array).has(player_id):
				player_eid = raw_eid as String if raw_eid is String else str(raw_eid)
	if temp_eid != "":
		return temp_eid
	if player_eid != "":
		return "P:" + player_eid
	return ""


## Returns the first live tie `rid` involving [param pid], or `""` when [param pid] has no ties.
static func first_live_tie_rid(db: WorldDB, pid: String) -> String:
	if not db.is_tie_index_ready():
		var ts: Array = db.ties_of_any(pid)
		if ts.is_empty():
			return ""
		return str((ts[0] as Dictionary).get("id", "")) if ts[0] is Dictionary else "1"
	var bkt_v: Variant = db.tie_index_view().get(pid, null)
	if not (bkt_v is Dictionary) or (bkt_v as Dictionary).is_empty():
		return ""
	var ties_tbl: Dictionary = db.table_view("ties")
	for rid in bkt_v as Dictionary:
		if ties_tbl.get(rid, null) is Dictionary:
			return rid as String if rid is String else str(rid)
	return ""


# --- Pinned Dead-Blocker Sync (Zero Thrash on Monotonic Versions) -----------------


static func _append_to_bucket(buckets: Dictionary, year_key: int, item_id: String) -> void:
	var arr_v: Variant = buckets.get(year_key, null)
	if arr_v == null:
		buckets[year_key] = [item_id]
	else:
		(arr_v as Array).append(item_id)


## Synchronizes the per-WorldDB year-bucketed dead index using pinned blocker keys:
## - `tie_blocked`: `[pid, rid]` re-queued ONLY if `ties_tbl` no longer holds `rid`
## - `ev_blocked`: `[pid, eid]` / `[pid, "P:<eid>"]` re-queued ONLY if `ev_tbl` drops `eid` (or `player_id` changed)
## - `ledger_blocked`: `pid` re-queued ONLY when `ledger_idx["shrunk"]` or `raw_person_ids` no longer holds `pid`
## - `other_blocked`: split into `dy_missing`, `att_obs` (rechecked only if `rec` ref changed or `obs_ids` changed),
##   and `prot_blocked` (cheap O(|prot|) check against caller's `protected_entities` without full re-evaluation).
static func sync_dead_index_pinned(
	db: WorldDB,
	dead_idx_by_db: Dictionary,
	event_idx_by_db: Dictionary,
	dead_uncompacted: Dictionary,
	year: int,
	retain_full_years: int,
	dead_cast_retain: int,
	player_id: String,
	ledger_st: Dictionary,
	obs_watched_ids: Dictionary
) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var t_ver: int = db.ties_version()
	var l_ver: int = int(ledger_st.get("ver", 0))
	var l_shrunk: bool = bool(ledger_st.get("shrunk", false))
	var ev_st_v: Variant = event_idx_by_db.get(db_id, null)
	var ev_ver: int = int((ev_st_v as Dictionary).get("ev_pruned_ver", 0)) if ev_st_v is Dictionary else 0
	var hit_v: Variant = dead_idx_by_db.get(db_id, null)
	var st: Dictionary = {}
	if hit_v is Dictionary:
		var hd: Dictionary = hit_v as Dictionary
		var wr_v: Variant = hd.get("ref", null)
		if (
			wr_v is WeakRef and is_same((wr_v as WeakRef).get_ref(), db)
			and is_same(hd.get("dead_ref"), dead_uncompacted)
			and int(hd.get("retain", -1)) == retain_full_years
			and int(hd.get("cast_retain", -1)) == dead_cast_retain
		):
			st = hd
	if st.is_empty():
		st = {
			"ref": weakref(db), "dead_ref": dead_uncompacted,
			"retain": retain_full_years, "cast_retain": dead_cast_retain,
			"last_ties_ver": t_ver, "last_ledger_ver": l_ver, "last_ev_ver": ev_ver, "last_player_id": player_id,
			"seen": {}, "year_buckets": {},
			"tie_blocked": [], "ledger_blocked": [], "ev_blocked": [], "other_blocked": [],
			"tie_pinned": {}, "ev_pinned": {}, "dy_missing": {}, "att_obs": {}, "prot_blocked": {},
			"obs_sig": -1, "prior_players": [],
		}
		_prune_weak(dead_idx_by_db)
		dead_idx_by_db[db_id] = st
	var seen: Dictionary = st["seen"] as Dictionary
	var y_bkts: Dictionary = st["year_buckets"] as Dictionary
	var due: Array = st["other_blocked"] as Array
	st["other_blocked"] = []
	var people_tbl: Dictionary = db.table_view("people")

	# Promote any legacy unpinned entries pushed by external callers.
	var leg_tie: Array = st["tie_blocked"] as Array
	if not leg_tie.is_empty():
		due.append_array(leg_tie)
		st["tie_blocked"] = []
	var leg_ev: Array = st["ev_blocked"] as Array
	if not leg_ev.is_empty():
		due.append_array(leg_ev)
		st["ev_blocked"] = []

	# 1. Pinned tie blockers: O(1) ties_tbl.has(rid) check when ties_ver bumps.
	if int(st["last_ties_ver"]) != t_ver:
		st["last_ties_ver"] = t_ver
		var tie_pinned: Dictionary = st["tie_pinned"] as Dictionary
		if not tie_pinned.is_empty():
			var ties_tbl: Dictionary = db.table_view("ties")
			var freed_t: Array = []
			for pid_k in tie_pinned:
				var rid_s: String = tie_pinned[pid_k] as String
				if rid_s == "" or not (ties_tbl.get(rid_s, null) is Dictionary):
					freed_t.append(pid_k)
			if not freed_t.is_empty():
				for pid_f in freed_t:
					tie_pinned.erase(pid_f)
					due.append(pid_f)

	# 2. Pinned ledger blockers: recheck only if ledger shrank or rebuilt.
	if l_shrunk or int(st["last_ledger_ver"]) != l_ver:
		st["last_ledger_ver"] = l_ver
		if l_shrunk:
			var l_arr: Array = st["ledger_blocked"] as Array
			if not l_arr.is_empty():
				var raw_pids: Dictionary = ledger_st.get("raw_person_ids", {}) as Dictionary
				var w_l: int = 0
				for i in l_arr.size():
					var lpid: Variant = l_arr[i]
					if raw_pids.has(lpid):
						l_arr[w_l] = lpid
						w_l += 1
					else:
						due.append(lpid)
				l_arr.resize(w_l)

	# 3. Pinned event blockers: O(1) ev_tbl.has(eid) check when ev_pruned_ver or player_id changes.
	var pl_changed: bool = str(st["last_player_id"]) != player_id
	if int(st["last_ev_ver"]) != ev_ver or pl_changed:
		st["last_ev_ver"] = ev_ver
		st["last_player_id"] = player_id
		var ev_pinned: Dictionary = st["ev_pinned"] as Dictionary
		if not ev_pinned.is_empty():
			var ev_tbl: Dictionary = db.table_view("events")
			var freed_e: Array = []
			for pid_k in ev_pinned:
				var pin_s: String = ev_pinned[pid_k] as String
				if pin_s.begins_with("P:"):
					if pl_changed or not (ev_tbl.get(pin_s.substr(2), null) is Dictionary):
						freed_e.append(pid_k)
				elif pin_s == "" or not (ev_tbl.get(pin_s, null) is Dictionary):
					freed_e.append(pid_k)
			for pid_e in freed_e:
				ev_pinned.erase(pid_e)
				due.append(pid_e)

	# 4. Split `other_blocked`: dy_missing (recheck if rec replaced or death year set), att_obs (recheck if rec replaced, obs_ids changed, or attitude cleared).
	var dy_miss: Dictionary = st["dy_missing"] as Dictionary
	if not dy_miss.is_empty():
		var freed_d: Array = []
		for pid_k in dy_miss:
			var rec_cur: Variant = people_tbl.get(pid_k, null)
			if not is_same(rec_cur, dy_miss[pid_k]) or (rec_cur is Dictionary and ((rec_cur as Dictionary).has("death_year") or (rec_cur as Dictionary).has("died_year"))):
				freed_d.append(pid_k)
		for pid_d in freed_d:
			dy_miss.erase(pid_d)
			due.append(pid_d)

	var obs_prev_v: Variant = st.get("obs_ids_copy", null)
	var obs_changed: bool = not (obs_prev_v is Dictionary) or (obs_prev_v as Dictionary).size() != obs_watched_ids.size()
	if not obs_changed and not obs_watched_ids.is_empty():
		var obs_prev: Dictionary = obs_prev_v as Dictionary
		for ok in obs_watched_ids:
			if not obs_prev.has(ok):
				obs_changed = true
				break
	if obs_changed:
		st["obs_ids_copy"] = obs_watched_ids.duplicate()
	var att_obs: Dictionary = st["att_obs"] as Dictionary
	if not att_obs.is_empty():
		var freed_a: Array = []
		for pid_k in att_obs:
			var rec_cur: Variant = people_tbl.get(pid_k, null)
			if obs_changed or not is_same(rec_cur, att_obs[pid_k]) or (rec_cur is Dictionary and int((rec_cur as Dictionary).get("attitude", 0)) == 0 and not bool((rec_cur as Dictionary).get("observer_watched", false))):
				freed_a.append(pid_k)
		for pid_a in freed_a:
			att_obs.erase(pid_a)
			due.append(pid_a)

	# 5. Pop year-bucketed dead NPCs whose retention window expired.
	var pop_ys: Array = []
	for y_k in y_bkts:
		if int(y_k) <= year:
			due.append_array(y_bkts[y_k] as Array)
			pop_ys.append(y_k)
	for py in pop_ys:
		y_bkts.erase(py)

	# 6. Register newly added dead_uncompacted entries (single skip check for seen).
	for raw_pid in dead_uncompacted:
		if seen.has(raw_pid):
			continue
		var rec_v: Variant = people_tbl.get(raw_pid, null)
		if not (rec_v is Dictionary):
			seen[raw_pid] = true
			due.append(raw_pid)
			continue
		var p: Dictionary = rec_v as Dictionary
		if bool(p.get("prior_player", false)) or bool(p.get("prior_life", false)) or bool(p.get("was_player", false)):
			seen[raw_pid] = true
			(st["prior_players"] as Array).append(raw_pid)
			continue
		if bool(p.get("alive", true)) or bool(p.get("compacted", false)) or bool(p.get("cast_compacted", false)) or bool(p.get("is_player", false)):
			seen[raw_pid] = true
			due.append(raw_pid)
			continue
		var dy_v: Variant = p.get("death_year", p.get("died_year", null))
		if dy_v == null or not (dy_v is int or dy_v is float):
			seen[raw_pid] = true
			dy_miss[raw_pid] = rec_v
			continue
		var pm_v: Variant = p.get("player_milestones", null)
		var has_pl_ms: bool = pm_v is Dictionary and not (pm_v as Dictionary).is_empty()
		var is_bio_ms_only: bool = (
			bool(p.get("has_ledger_or_biography_milestone", false))
			and int(p.get("hoa_than_root_tier", 0)) <= 0
			and not has_pl_ms
		)
		var is_cast: bool = (
			str(p.get("cast_key", "")).strip_edges() != "" or bool(p.get("fixed", false))
			or bool(p.get("history", false)) or str(p.get("created_by", "")) in ["cast", "history"]
		)
		var elig_y: int = int(dy_v) + (
			(dead_cast_retain + 1) if is_cast
			else ((mini(dead_cast_retain, 10) + 1) if is_bio_ms_only else (retain_full_years + 1))
		)
		seen[raw_pid] = true
		if elig_y > year:
			_append_to_bucket(y_bkts, elig_y, str(raw_pid))
		else:
			due.append(raw_pid)
	return {"st": st, "due": due}


## Year-bucketed, shard-aware incremental index for `compact_dead_cast_records`.
## Buckets `is_biography_ms_only` at `mini(retain_cast_years, 10) + 1`, skips `cast_compacted`
## records, and pins living-tie blockers by `[rid, other_id]` to avoid per-Winter full scans.
static func sync_cast_dead_index(
	db: WorldDB,
	dead_uncompacted: Dictionary,
	year: int,
	retain_cast_years: int,
	shard_idx: int,
	shard_count: int
) -> Dictionary:
	_ensure_evictor()
	var db_id: int = db.get_instance_id()
	var t_ver: int = db.ties_version()
	var hit_v: Variant = _cast_dead_idx_by_db.get(db_id, null)
	var st: Dictionary = {}
	if hit_v is Dictionary:
		var hd: Dictionary = hit_v as Dictionary
		var wr_v: Variant = hd.get("ref", null)
		if (
			wr_v is WeakRef and is_same((wr_v as WeakRef).get_ref(), db)
			and is_same(hd.get("dead_ref"), dead_uncompacted)
			and int(hd.get("retain", -1)) == retain_cast_years
		):
			st = hd
	if st.is_empty():
		st = {
			"ref": weakref(db), "dead_ref": dead_uncompacted, "retain": retain_cast_years,
			"last_ties_ver": t_ver, "seen": {}, "year_buckets": {},
			"pending": [[], [], [], []], "dy_missing": {}, "tie_pinned": {},
		}
		_prune_weak(_cast_dead_idx_by_db)
		_cast_dead_idx_by_db[db_id] = st
	var seen: Dictionary = st["seen"] as Dictionary
	var y_bkts: Dictionary = st["year_buckets"] as Dictionary
	var pending: Array = st["pending"] as Array
	var dy_miss: Dictionary = st["dy_missing"] as Dictionary
	var tie_pin: Dictionary = st["tie_pinned"] as Dictionary
	var people_tbl: Dictionary = db.table_view("people")
	var living_tbl: Dictionary = db.living_table_view()

	if not dy_miss.is_empty():
		var freed_d: Array = []
		for pid_k in dy_miss:
			var rc: Variant = people_tbl.get(pid_k, null)
			if not is_same(rc, dy_miss[pid_k]) or (rc is Dictionary and ((rc as Dictionary).has("death_year") or (rc as Dictionary).has("died_year"))):
				freed_d.append(pid_k)
		for pid_d in freed_d:
			dy_miss.erase(pid_d)
			seen.erase(pid_d)

	if not tie_pin.is_empty():
		var ties_changed: bool = int(st["last_ties_ver"]) != t_ver
		var ties_tbl: Dictionary = db.table_view("ties") if ties_changed else {}
		var freed_t: Array = []
		for pid_k in tie_pin:
			var info: Array = tie_pin[pid_k] as Array
			var other_id: String = info[1] as String
			if not living_tbl.has(other_id) or (ties_changed and not (ties_tbl.get(info[0], null) is Dictionary)):
				freed_t.append(pid_k)
		for pid_f in freed_t:
			tie_pin.erase(pid_f)
			var sp_f: String = pid_f as String
			(pending[_pid_shard_bucket(sp_f, 4)] as Array).append(sp_f)
	st["last_ties_ver"] = t_ver

	var pop_ys: Array = []
	for y_k in y_bkts:
		if int(y_k) <= year:
			for e_pid in y_bkts[y_k] as Array:
				var sp_e: String = e_pid as String
				(pending[_pid_shard_bucket(sp_e, 4)] as Array).append(sp_e)
			pop_ys.append(y_k)
	for py in pop_ys:
		y_bkts.erase(py)

	var bio_retain: int = mini(retain_cast_years, 10)
	for raw_pid in dead_uncompacted:
		if seen.has(raw_pid):
			continue
		var rec_v: Variant = people_tbl.get(raw_pid, null)
		seen[raw_pid] = true
		if not (rec_v is Dictionary):
			continue
		var p: Dictionary = rec_v as Dictionary
		if (
			bool(p.get("alive", true)) or bool(p.get("compacted", false))
			or bool(p.get("cast_compacted", false)) or bool(p.get("is_player", false))
			or bool(p.get("prior_player", false)) or bool(p.get("prior_life", false))
			or bool(p.get("was_player", false)) or bool(p.get("divine_touched", false))
			or bool(p.get("met_player", false))
		):
			continue
		var dy_v: Variant = p.get("death_year", p.get("died_year", null))
		if dy_v == null or not (dy_v is int or dy_v is float):
			dy_miss[raw_pid] = rec_v
			continue
		var pm_v: Variant = p.get("player_milestones", null)
		var has_pl_ms: bool = pm_v is Dictionary and not (pm_v as Dictionary).is_empty()
		var is_bio_ms_only: bool = (
			bool(p.get("has_ledger_or_biography_milestone", false))
			and int(p.get("hoa_than_root_tier", 0)) <= 0
			and not has_pl_ms
		)
		var is_true_cast: bool = (
			str(p.get("cast_key", "")).strip_edges() != "" or bool(p.get("fixed", false))
			or bool(p.get("history", false)) or str(p.get("created_by", "")) in ["cast", "history"]
		)
		if not is_true_cast and not is_bio_ms_only and (int(p.get("hoa_than_root_tier", 0)) > 0 or has_pl_ms):
			continue
		var elig_y: int = int(dy_v) + (bio_retain if is_bio_ms_only else retain_cast_years) + 1
		var pid_s: String = raw_pid as String if raw_pid is String else str(raw_pid)
		if elig_y > year:
			_append_to_bucket(y_bkts, elig_y, pid_s)
		else:
			(pending[_pid_shard_bucket(pid_s, 4)] as Array).append(pid_s)

	var use_sh4: bool = shard_idx >= 0 and shard_count == 4 and dead_uncompacted.size() >= 64
	var due: Array = []
	if use_sh4:
		due = pending[shard_idx] as Array
		pending[shard_idx] = []
	else:
		var use_sh_any: bool = shard_idx >= 0 and shard_count > 1 and dead_uncompacted.size() >= 64
		for bi in 4:
			var arr: Array = pending[bi] as Array
			if arr.is_empty():
				continue
			if not use_sh_any:
				due.append_array(arr)
				pending[bi] = []
			else:
				var keep: Array = []
				for e_pid in arr:
					var sp_e: String = e_pid as String
					if _pid_shard_bucket(sp_e, shard_count) == shard_idx:
						due.append(sp_e)
					else:
						keep.append(sp_e)
				pending[bi] = keep
	return {"st": st, "due": due}


## Returns `[rid, other_id]` for the first tie connecting [param pid] to a living NPC, else `[]`.
static func first_living_tie_pin(db: WorldDB, pid: String, living_tbl: Dictionary) -> Array:
	if not db.is_tie_index_ready():
		for t_v in db.ties_of_any(pid):
			if not (t_v is Dictionary):
				continue
			var td: Dictionary = t_v as Dictionary
			var ta: String = str(td.get("a", ""))
			var other_id: String = str(td.get("b", "")) if ta == pid else ta
			if other_id != "" and living_tbl.has(other_id):
				return [str(td.get("id", "")), other_id]
		return []
	var bkt_v: Variant = db.tie_index_view().get(pid, null)
	if not (bkt_v is Dictionary) or (bkt_v as Dictionary).is_empty():
		return []
	var ties_tbl: Dictionary = db.table_view("ties")
	for rid in bkt_v as Dictionary:
		var t_v: Variant = ties_tbl.get(rid, null)
		if not (t_v is Dictionary):
			continue
		var td: Dictionary = t_v as Dictionary
		var ta: String = str(td.get("a", ""))
		var other_id: String = str(td.get("b", "")) if ta == pid else ta
		if other_id != "" and living_tbl.has(other_id):
			return [rid as String if rid is String else str(rid), other_id]
	return []


# --- Fast Ledger Index (Skip .strip_edges / str() on Seen Artifact Keys) ----------


static func _mark_ledger_person_raw(out: Dictionary, node: Variant) -> int:
	if not (node is Dictionary):
		return 0
	var added: int = 0
	var d: Dictionary = node as Dictionary
	for k in d:
		if _LEDGER_PERSON_SCALAR_KEYS.has(k):
			var v: Variant = d[k]
			if v != null:
				var sv: String = v as String if v is String else str(v)
				if sv != "" and not out.has(sv):
					out[sv] = true
					added += 1
		elif _LEDGER_PERSON_ARRAY_KEYS.has(k):
			var av: Variant = d[k]
			if av is Array:
				for raw_id in av as Array:
					if raw_id != null:
						var sv: String = raw_id as String if raw_id is String else str(raw_id)
						if sv != "" and not out.has(sv):
							out[sv] = true
							added += 1
	return added


## Fast incremental index over `world:w_world_ledgers` avoiding `.strip_edges()` / `str()`
## on previously indexed artifacts and exposing `shrunk` for pinned dead-ledger blockers.
static func sync_ledger_index_fast(db: WorldDB, ledger_idx_by_db: Dictionary) -> Dictionary:
	var ledgers: Dictionary = db.peek_record("world", "w_world_ledgers")
	var db_id: int = db.get_instance_id()
	if ledgers.is_empty():
		var had: bool = ledger_idx_by_db.has(db_id)
		ledger_idx_by_db.erase(db_id)
		return {"raw_person_ids": {}, "artifact_ids": {}, "ver": 0, "shrunk": had}
	var hit_v: Variant = ledger_idx_by_db.get(db_id, null)
	var st: Dictionary = {}
	var full: bool = true
	if hit_v is Dictionary:
		var hd: Dictionary = hit_v as Dictionary
		var wr_v: Variant = hd.get("ref", null)
		if wr_v is WeakRef and is_same((wr_v as WeakRef).get_ref(), db) and is_same(hd.get("ledgers_ref"), ledgers):
			st = hd
			full = false
	if full:
		var prev_ver: int = int((hit_v as Dictionary).get("ver", 0)) if hit_v is Dictionary else 0
		st = {
			"ref": weakref(db), "ledgers_ref": ledgers, "ver": prev_ver + 1, "shrunk": false,
			"raw_person_ids": {}, "artifact_ids": {},
			"dyn_cursors": {}, "dyn_arr_cur": 0,
			"wars_cur": 0, "wars_open": PackedInt32Array(),
			"arts_meta": {}, "eras_cur": 0,
		}
		_prune_weak(ledger_idx_by_db)
		ledger_idx_by_db[db_id] = st
	var raw_pids: Dictionary = st["raw_person_ids"] as Dictionary
	var art_ids: Dictionary = st["artifact_ids"] as Dictionary
	var added: int = 0
	var shrunk: bool = full and hit_v is Dictionary

	var dyn_v: Variant = ledgers.get("dynasties", null)
	var arts_v: Variant = ledgers.get("artifacts", null)
	var wars_v: Variant = ledgers.get("wars", null)
	var eras_v: Variant = ledgers.get("eras", null)
	if not full:
		if (
			(dyn_v is Dictionary and (dyn_v as Dictionary).size() < (st["dyn_cursors"] as Dictionary).size())
			or (dyn_v is Array and (dyn_v as Array).size() < int(st["dyn_arr_cur"]))
			or (wars_v is Array and (wars_v as Array).size() < int(st["wars_cur"]))
			or (arts_v is Dictionary and (arts_v as Dictionary).size() < (st["arts_meta"] as Dictionary).size())
			or (eras_v is Array and (eras_v as Array).size() < int(st["eras_cur"]))
		):
			full = true
			shrunk = true
			raw_pids.clear()
			art_ids.clear()
			(st["dyn_cursors"] as Dictionary).clear()
			(st["arts_meta"] as Dictionary).clear()
			st["dyn_arr_cur"] = 0
			st["wars_cur"] = 0
			st["wars_open"] = PackedInt32Array()
			st["eras_cur"] = 0
	if dyn_v is Dictionary:
		var dc: Dictionary = st["dyn_cursors"] as Dictionary
		var dyn_d: Dictionary = dyn_v as Dictionary
		for sk in dyn_d:
			var arr_v: Variant = dyn_d[sk]
			if not (arr_v is Array):
				continue
			var arr: Array = arr_v as Array
			var cur_len: int = arr.size()
			var prev_len: int = int(dc.get(sk, 0))
			if not full and cur_len < prev_len:
				shrunk = true
			for i in range(0 if (full or cur_len < prev_len) else maxi(0, prev_len - 1), cur_len):
				added += _mark_ledger_person_raw(raw_pids, arr[i])
			dc[sk] = cur_len
	elif dyn_v is Array:
		var darr: Array = dyn_v as Array
		var dcur: int = int(st["dyn_arr_cur"])
		for i in range(0 if (full or darr.size() < dcur) else maxi(0, dcur - 1), darr.size()):
			added += _mark_ledger_person_raw(raw_pids, darr[i])
		st["dyn_arr_cur"] = darr.size()
	if wars_v is Array:
		var warr: Array = wars_v as Array
		var wcur: int = 0 if full else int(st["wars_cur"])
		var wopen: PackedInt32Array = PackedInt32Array() if full else st["wars_open"] as PackedInt32Array
		var next_open := PackedInt32Array()
		for wi in wopen:
			if wi >= 0 and wi < warr.size():
				var wv: Variant = warr[wi]
				added += _mark_ledger_person_raw(raw_pids, wv)
				if wv is Dictionary and str((wv as Dictionary).get("status", "")) != "ended" and int((wv as Dictionary).get("end_year", -1)) < 0:
					next_open.append(wi)
		for wi in range(wcur, warr.size()):
			var wv2: Variant = warr[wi]
			added += _mark_ledger_person_raw(raw_pids, wv2)
			if wv2 is Dictionary and str((wv2 as Dictionary).get("status", "")) != "ended" and int((wv2 as Dictionary).get("end_year", -1)) < 0:
				next_open.append(wi)
		st["wars_cur"] = warr.size()
		st["wars_open"] = next_open
	if arts_v is Dictionary:
		var adict: Dictionary = arts_v as Dictionary
		var ameta: Dictionary = st["arts_meta"] as Dictionary
		for aid_k in adict:
			var rec_v: Variant = adict[aid_k]
			var m_v: Variant = ameta.get(aid_k, null)
			if m_v == null:
				var said_t: String = (aid_k as String if aid_k is String else str(aid_k)).strip_edges()
				if said_t != "" and not art_ids.has(said_t):
					art_ids[said_t] = true
					added += 1
				if not (rec_v is Dictionary):
					ameta[aid_k] = [0, null, ""]
					continue
				var ad: Dictionary = rec_v as Dictionary
				var evs_v: Variant = ad.get("events", null)
				var evs_len: int = (evs_v as Array).size() if evs_v is Array else 0
				var last_ref: Variant = (evs_v as Array)[evs_len - 1] if evs_len > 0 else null
				var hv: Variant = ad.get("holder_id", "")
				var h_str: String = hv as String if hv is String else ("" if hv == null else str(hv))
				added += _mark_ledger_person_raw(raw_pids, ad)
				if evs_len > 0:
					for aev in evs_v as Array:
						added += _mark_ledger_person_raw(raw_pids, aev)
				ameta[aid_k] = [evs_len, last_ref, h_str]
			else:
				if not (rec_v is Dictionary):
					continue
				var ad2: Dictionary = rec_v as Dictionary
				var m: Array = m_v as Array
				var hv2: Variant = ad2.get("holder_id", "")
				var h_str2: String = hv2 as String if hv2 is String else ("" if hv2 == null else str(hv2))
				if (m[2] as String) != h_str2:
					added += _mark_ledger_person_raw(raw_pids, ad2)
					m[2] = h_str2
				var evs_v2: Variant = ad2.get("events", null)
				var evs_len2: int = (evs_v2 as Array).size() if evs_v2 is Array else 0
				var prev_el: int = int(m[0])
				var last_ref2: Variant = (evs_v2 as Array)[evs_len2 - 1] if evs_len2 > 0 else null
				if evs_len2 != prev_el or (evs_len2 > 0 and not is_same(m[1], last_ref2)):
					if not full and evs_len2 < prev_el:
						shrunk = true
					var es: int = prev_el if (evs_len2 > prev_el and prev_el > 0 and evs_len2 < 32) else 0
					if evs_v2 is Array:
						for ei in range(es, evs_len2):
							added += _mark_ledger_person_raw(raw_pids, (evs_v2 as Array)[ei])
					m[0] = evs_len2
					m[1] = last_ref2
	if eras_v is Array:
		var earr: Array = eras_v as Array
		var ecur: int = int(st["eras_cur"])
		for i in range(0 if (full or earr.size() < ecur) else maxi(0, ecur - 1), earr.size()):
			var era_e: Variant = earr[i]
			if era_e is Dictionary:
				var ed_e: Dictionary = era_e as Dictionary
				if str(ed_e.get("kind", "")) == "arc_resolved" or str(ed_e.get("tier", "")) == "emergent_arc":
					continue
			added += _mark_ledger_person_raw(raw_pids, era_e)
		st["eras_cur"] = earr.size()
	st["shrunk"] = shrunk
	if shrunk or (added > 0 and not full):
		st["ver"] = int(st["ver"]) + 1
	return st


## Collects only active-arc item IDs without duplicating `ledger_idx["artifact_ids"]`.
static func collect_active_arc_only_item_refs(db: WorldDB) -> Dictionary:
	var out: Dictionary = {}
	var arcs_v: Variant = db.table_view("world").get(WorldDB.NPC_ARCS_RECORD_ID, null)
	if arcs_v is Dictionary and (arcs_v as Dictionary).get("active", null) is Array:
		for raw_arc in (arcs_v as Dictionary)["active"] as Array:
			if not (raw_arc is Dictionary):
				continue
			var arc: Dictionary = raw_arc as Dictionary
			for rk in ["dest_ref_id", "item_id", "relic_id", "target_item_id"]:
				var rv: Variant = arc.get(rk, "")
				if rv != null:
					var rs: String = (rv as String if rv is String else str(rv)).strip_edges()
					if rs != "":
						out[rs] = true
			var data_v: Variant = arc.get("data", null)
			if data_v is Dictionary:
				var dd: Dictionary = data_v as Dictionary
				for rk in ["dest_ref_id", "item_id", "relic_id", "target_item_id"]:
					var rv2: Variant = dd.get(rk, "")
					if rv2 != null:
						var rs2: String = (rv2 as String if rv2 is String else str(rv2)).strip_edges()
						if rs2 != "":
							out[rs2] = true
	return out


# --- Non-Recursive Tie-Cause Scan (Zero .values() Allocations) --------------------


static func _mark_cause_node_iter(out: Dictionary, root: Dictionary) -> void:
	var ev_v: Variant = root.get("event", null)
	if ev_v != null:
		var ev_id: String = ev_v as String if ev_v is String else str(ev_v)
		if ev_id != "":
			out[ev_id] = true
	var c_v: Variant = root.get("cause", null)
	if c_v is Dictionary and not (c_v as Dictionary).is_empty():
		_mark_cause_node_iter(out, c_v as Dictionary)
	var d_v: Variant = root.get("death", null)
	if d_v is Dictionary and not (d_v as Dictionary).is_empty():
		_mark_cause_node_iter(out, d_v as Dictionary)
	var o_v: Variant = root.get("origin", null)
	if o_v is Dictionary and not (o_v as Dictionary).is_empty():
		_mark_cause_node_iter(out, o_v as Dictionary)
	var dir_v: Variant = root.get("dir", null)
	if dir_v is Dictionary and not (dir_v as Dictionary).is_empty():
		var dd: Dictionary = dir_v as Dictionary
		for dk in dd:
			var dv: Variant = dd[dk]
			if dv is Dictionary and not (dv as Dictionary).is_empty():
				_mark_cause_node_iter(out, dv as Dictionary)


static func _collect_cause_node_eids(buf: Array, root: Dictionary) -> void:
	var ev_v: Variant = root.get("event", null)
	if ev_v != null:
		var ev_id: String = ev_v as String if ev_v is String else str(ev_v)
		if ev_id != "":
			buf.append(ev_id)
	var c_v: Variant = root.get("cause", null)
	if c_v is Dictionary and not (c_v as Dictionary).is_empty():
		_collect_cause_node_eids(buf, c_v as Dictionary)
	var d_v: Variant = root.get("death", null)
	if d_v is Dictionary and not (d_v as Dictionary).is_empty():
		_collect_cause_node_eids(buf, d_v as Dictionary)
	var o_v: Variant = root.get("origin", null)
	if o_v is Dictionary and not (o_v as Dictionary).is_empty():
		_collect_cause_node_eids(buf, o_v as Dictionary)
	var dir_v: Variant = root.get("dir", null)
	if dir_v is Dictionary and not (dir_v as Dictionary).is_empty():
		var dd: Dictionary = dir_v as Dictionary
		for dk in dd:
			var dv: Variant = dd[dk]
			if dv is Dictionary and not (dv as Dictionary).is_empty():
				_collect_cause_node_eids(buf, dv as Dictionary)


static func _snap_sub_dict(d: Dictionary, include_ref: bool) -> Array:
	var sz: int = d.size()
	if sz > 2:
		return [d, -1] if include_ref else [-1]
	if sz == 0:
		return [d, 0] if include_ref else [0]
	var snap: Array = [d, sz] if include_ref else [sz]
	for k in d:
		snap.append(k)
		snap.append(d[k])
	return snap


static func _sub_dict_matches(d: Dictionary, snap: Array, base_idx: int) -> bool:
	var sz: int = snap[base_idx] as int
	if sz < 0 or d.size() != sz:
		return false
	if sz >= 1:
		var k0: Variant = snap[base_idx + 1]
		var v0: Variant = snap[base_idx + 2]
		if v0 == null:
			if not d.has(k0) or d[k0] != null:
				return false
		elif not is_same(d.get(k0, null), v0):
			return false
	if sz == 2:
		var k1: Variant = snap[base_idx + 3]
		var v1: Variant = snap[base_idx + 4]
		if v1 == null:
			if not d.has(k1) or d[k1] != null:
				return false
		elif not is_same(d.get(k1, null), v1):
			return false
	return true


static func _pack_eids(buf: Array) -> Variant:
	var n: int = buf.size()
	if n == 0:
		return null
	if n == 1:
		return buf[0]
	if n == 2:
		var e0: String = buf[0] as String
		var e1: String = buf[1] as String
		if e0 == e1:
			return e0
		return PackedStringArray([e0, e1])
	var packed := PackedStringArray()
	if n <= 8:
		for i in n:
			var es: String = buf[i] as String
			var dup: bool = false
			for j in packed.size():
				if packed[j] == es:
					dup = true
					break
			if not dup:
				packed.append(es)
	else:
		var seen: Dictionary = {}
		for i in n:
			var es2: String = buf[i] as String
			if not seen.has(es2):
				seen[es2] = true
				packed.append(es2)
	if packed.size() == 1:
		return packed[0]
	return packed


static func _add_eids_ref(eids: Variant, refcounts: Dictionary, out: Dictionary) -> void:
	if eids == null:
		return
	if eids is String:
		var es: String = eids as String
		var cnt: int = int(refcounts.get(es, 0))
		refcounts[es] = cnt + 1
		if cnt == 0:
			out[es] = true
	else:
		for es_p in eids as PackedStringArray:
			var cnt_p: int = int(refcounts.get(es_p, 0))
			refcounts[es_p] = cnt_p + 1
			if cnt_p == 0:
				out[es_p] = true


static func _sub_eids_ref(eids: Variant, refcounts: Dictionary, out: Dictionary) -> bool:
	if eids == null:
		return false
	var erased: bool = false
	if eids is String:
		var es: String = eids as String
		var nxt: int = int(refcounts.get(es, 0)) - 1
		if nxt <= 0:
			refcounts.erase(es)
			out.erase(es)
			erased = true
		else:
			refcounts[es] = nxt
	else:
		for es_p in eids as PackedStringArray:
			var nxt_p: int = int(refcounts.get(es_p, 0)) - 1
			if nxt_p <= 0:
				refcounts.erase(es_p)
				out.erase(es_p)
				erased = true
			else:
				refcounts[es_p] = nxt_p
	return erased


static func _scan_tie_cause_entry(t: Dictionary, buf: Array) -> Array:
	buf.clear()
	var flags: int = 0
	var dir_snap: Variant = null
	var feud_snap: Variant = null
	var s_v: Variant = t.get("soft", null)
	if s_v is Dictionary and not (s_v as Dictionary).is_empty():
		var sd: Dictionary = s_v as Dictionary
		_collect_cause_node_eids(buf, sd)
		var drv: Variant = sd.get("dir", null)
		if drv is Dictionary:
			flags |= 1
			dir_snap = _snap_sub_dict(drv as Dictionary, true)
	var d_v: Variant = t.get("debt", null)
	if d_v is Dictionary and not (d_v as Dictionary).is_empty():
		_collect_cause_node_eids(buf, d_v as Dictionary)
	var f_v: Variant = t.get("feud", null)
	if f_v is Dictionary and not (f_v as Dictionary).is_empty():
		var fd: Dictionary = f_v as Dictionary
		flags |= 2
		feud_snap = _snap_sub_dict(fd, false)
		for fk in fd:
			var fv: Variant = fd[fk]
			if fv is Dictionary and not (fv as Dictionary).is_empty():
				_collect_cause_node_eids(buf, fv as Dictionary)
	var h_v: Variant = t.get("history", null)
	if h_v is Array and not (h_v as Array).is_empty():
		flags |= 4
		for h in h_v as Array:
			if h is Dictionary and not (h as Dictionary).is_empty():
				_collect_cause_node_eids(buf, h as Dictionary)
	return [s_v, d_v, f_v, h_v, flags, dir_snap, feud_snap, _pack_eids(buf)]


static func _tie_entry_matches(ent: Array, s_v: Variant, d_v: Variant, f_v: Variant, h_v: Variant) -> bool:
	var fl: int = ent[4] as int
	if (
		(fl & 4) != 0
		or not is_same(s_v, ent[0])
		or not is_same(d_v, ent[1])
		or not is_same(f_v, ent[2])
		or not is_same(h_v, ent[3])
	):
		return false
	if (fl & 1) != 0:
		var ds: Array = ent[5] as Array
		var dd: Dictionary = ds[0] as Dictionary
		if not is_same((s_v as Dictionary).get("dir", null), dd) or not _sub_dict_matches(dd, ds, 1):
			return false
	if (fl & 2) != 0:
		if not _sub_dict_matches(f_v as Dictionary, ent[6] as Array, 0):
			return false
	elif f_v is Dictionary and not (f_v as Dictionary).is_empty():
		return false
	return true


## Incremental cache builder for tie-cause event IDs without `.values()` allocations.
## Uses native `WorldSimCore::tie_cause_cache_sync_and_scan` fed by `WorldDB.consume_ties_cause_delta()`
## when available (`native_mode`), preserving `erase_ver` parity for `sync_tie_held_selective`.
## Returned Dictionary is the live cached `{event_id: true}` map — callers MUST treat it as read-only.
## Note: native also scans dict entries under `pin`, which `ties.gd` only populates with bool/String scalars.
## GDScript fallback tracks per-tie `(soft, debt, feud, history)` identities plus in-place
## `soft.dir`/`feud` sub-dict snapshots (handling empty-to-nonempty `rec.feud[h] = ...` writes).
static func get_tie_cause_events_fast(db: WorldDB, tie_causes_by_db: Dictionary) -> Dictionary:
	var ties_tbl: Dictionary = db.table_view("ties")
	var db_id: int = db.get_instance_id()
	if ties_tbl.is_empty():
		if tie_causes_by_db.erase(db_id):
			var empty_core: RefCounted = WorldSimBackend.get_core()
			if empty_core != null and empty_core.has_method(&"evict_tie_cause_cache"):
				empty_core.call(&"evict_tie_cause_cache", db_id)
		return {}
	var t_ver: int = db.ties_version()
	var t_cnt: int = ties_tbl.size()
	var hit_v: Variant = tie_causes_by_db.get(db_id, null)
	var core: RefCounted = WorldSimBackend.get_core() if not WorldSimBackend.force_gdscript else null
	var use_native: bool = core != null and core.has_method(&"tie_cause_cache_sync_and_scan")
	var hd: Dictionary = {}
	var reuse: bool = false
	if hit_v is Dictionary:
		var cand: Dictionary = hit_v as Dictionary
		var wr_v: Variant = cand.get("ref", null)
		if wr_v is WeakRef and is_same((wr_v as WeakRef).get_ref(), db) and is_same(cand.get("tbl_ref"), ties_tbl):
			var cand_native: bool = bool(cand.get("native_mode", false))
			if int(cand.get("ties_ver", -1)) == t_ver and int(cand.get("cnt", -1)) == t_cnt and cand_native == use_native:
				return cand["out"] as Dictionary
			if use_native or not cand_native:
				hd = cand
				reuse = true
	if use_native:
		_ensure_evictor()
		if _tie_cause_core_ref == null or _tie_cause_core_ref.get_ref() != core:
			_tie_cause_core_ref = weakref(core)
		var delta: Dictionary = db.consume_ties_cause_delta()
		var force_full: bool = (not reuse) or (not bool(hd.get("native_mode", false))) or bool(delta.get("full", false))
		var dirty_rids: PackedStringArray = delta["dirty"] as PackedStringArray
		var removed_rids: PackedStringArray = delta["removed"] as PackedStringArray
		var res_v: Variant = core.call(&"tie_cause_cache_sync_and_scan", db_id, ties_tbl, dirty_rids, removed_rids, force_full)
		if res_v is Dictionary:
			var res: Dictionary = res_v as Dictionary
			var nat_v: Variant = res.get("out", null)
			if nat_v is Dictionary:
				var nat_out: Dictionary = nat_v as Dictionary
				if not reuse:
					_tie_cause_epoch += 1
					_prune_weak(tie_causes_by_db)
					hd = {
						"ref": weakref(db),
						"tbl_ref": ties_tbl,
						"ties_ver": t_ver,
						"cnt": t_cnt,
						"out": nat_out,
						"native_mode": true,
						"erase_ver": _tie_cause_epoch,
					}
					tie_causes_by_db[db_id] = hd
					return nat_out
				if bool(res.get("erased", true)):
					_tie_cause_epoch += 1
					hd["erase_ver"] = _tie_cause_epoch
				if not bool(hd.get("native_mode", false)):
					hd.erase("refcounts")
					hd.erase("per_tie")
					hd["native_mode"] = true
				hd["out"] = nat_out
				hd["ties_ver"] = t_ver
				hd["cnt"] = t_cnt
				return nat_out
		if reuse and bool(hd.get("native_mode", false)):
			reuse = false
	if not reuse:
		_tie_cause_epoch += 1
		_prune_weak(tie_causes_by_db)
		hd = {
			"ref": weakref(db),
			"tbl_ref": ties_tbl,
			"ties_ver": t_ver,
			"cnt": t_cnt,
			"out": {},
			"refcounts": {},
			"per_tie": {},
			"native_mode": false,
			"erase_ver": _tie_cause_epoch,
		}
		tie_causes_by_db[db_id] = hd
	var out: Dictionary = hd["out"] as Dictionary
	var refcounts: Dictionary = hd["refcounts"] as Dictionary
	var per_tie: Dictionary = hd["per_tie"] as Dictionary
	var prev_sz: int = per_tie.size()
	var matched: int = 0
	var any_erased: bool = false
	var buf: Array = []
	for tk in ties_tbl:
		var raw_t: Variant = ties_tbl[tk]
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t as Dictionary
		var ent_v: Variant = per_tie.get(tk, null)
		if ent_v != null:
			var ent: Array = ent_v as Array
			var s_v: Variant = t.get("soft", null)
			var d_v: Variant = t.get("debt", null)
			var f_v: Variant = t.get("feud", null)
			var h_v: Variant = t.get("history", null)
			var fl: int = ent[4] as int
			if (
				fl == 0
				and is_same(s_v, ent[0])
				and is_same(d_v, ent[1])
				and is_same(f_v, ent[2])
				and is_same(h_v, ent[3])
				and (not (f_v is Dictionary) or (f_v as Dictionary).is_empty())
			):
				matched += 1
				continue
			if fl != 0 and _tie_entry_matches(ent, s_v, d_v, f_v, h_v):
				matched += 1
				continue
			matched += 1
			var old_eids: Variant = ent[7]
			var new_ent: Array = _scan_tie_cause_entry(t, buf)
			var new_eids: Variant = new_ent[7]
			if typeof(old_eids) != typeof(new_eids) or old_eids != new_eids:
				if _sub_eids_ref(old_eids, refcounts, out):
					any_erased = true
				_add_eids_ref(new_eids, refcounts, out)
			per_tie[tk] = new_ent
		else:
			var add_ent: Array = _scan_tie_cause_entry(t, buf)
			_add_eids_ref(add_ent[7], refcounts, out)
			per_tie[tk] = add_ent
	# Pigeonhole sweep: `prev_sz - matched` is exact count of removed/non-dict tie entries.
	if matched < prev_sz:
		var stale_tks: Array = []
		for ok in per_tie:
			if not (ties_tbl.get(ok, null) is Dictionary):
				stale_tks.append(ok)
		for stk in stale_tks:
			if _sub_eids_ref((per_tie[stk] as Array)[7], refcounts, out):
				any_erased = true
			per_tie.erase(stk)
	if any_erased:
		_tie_cause_epoch += 1
		hd["erase_ver"] = _tie_cause_epoch
	hd["ties_ver"] = t_ver
	hd["cnt"] = t_cnt
	return out


## Keeps still-held `tie_held` events out of age buckets instead of dumping all of them
## every Spring when `ties_version()` bumps; skips scanning `tie_held` when no cause event
## ID left `protected_events` (`erase_ver` unchanged). Returns `protected_events` (or `{}`).
static func sync_tie_held_selective(
	db: WorldDB, idx_entry: Dictionary, tie_causes_by_db: Dictionary
) -> Dictionary:
	var t_ver: int = db.ties_version()
	if int(idx_entry.get("last_ties_ver", -2)) == t_ver:
		return {}
	var tie_held: Dictionary = idx_entry["tie_held"] as Dictionary
	if tie_held.is_empty():
		idx_entry["last_ties_ver"] = t_ver
		return {}
	var protected_events: Dictionary = get_tie_cause_events_fast(db, tie_causes_by_db)
	var hd_v: Variant = tie_causes_by_db.get(db.get_instance_id(), null)
	var cur_ever: int = int((hd_v as Dictionary).get("erase_ver", -1)) if hd_v is Dictionary else -1
	var has_prot: bool = not protected_events.is_empty()
	if has_prot and cur_ever >= 0 and int(idx_entry.get("last_tc_erase_ver", -2)) == cur_ever:
		idx_entry["last_ties_ver"] = t_ver
		return protected_events
	var freed: Array = []
	for th_eid in tie_held:
		if not has_prot or not protected_events.has(th_eid):
			var info: Array = tie_held[th_eid] as Array
			var b_cls: int = int(info[0])
			var b_key: String = (
				"agency_buckets" if b_cls == 1
				else ("normal_buckets" if b_cls == 2 else ("short_buckets" if b_cls == 3 else "intent_buckets"))
			)
			_append_to_bucket(idx_entry[b_key] as Dictionary, int(info[1]), th_eid as String)
			freed.append(th_eid)
	if not freed.is_empty():
		for fe in freed:
			tie_held.erase(fe)
	idx_entry["last_ties_ver"] = t_ver
	idx_entry["last_tc_erase_ver"] = cur_ever
	return protected_events


# --- Permanent Lost-Item Exemption Cache & Zero-Alloc Event Check -----------------


## Returns the per-WorldDB `WeakRef`-guarded cache mapping permanently exempt lost item IDs to item dict refs.
static func lost_perm_exempt_map(db: WorldDB) -> Dictionary:
	_ensure_evictor()
	var db_id: int = db.get_instance_id()
	var hit_v: Variant = _lost_exempt_by_db.get(db_id, null)
	if hit_v is Dictionary:
		var hd: Dictionary = hit_v as Dictionary
		var wr: Variant = hd.get("ref", null)
		if wr is WeakRef and is_same((wr as WeakRef).get_ref(), db):
			var existing: Dictionary = hd["map"] as Dictionary
			if not existing.is_empty():
				var items_tbl: Dictionary = db.table_view("items")
				var gone: Array = []
				for iid in existing:
					if not items_tbl.has(iid):
						gone.append(iid)
				for iid in gone:
					existing.erase(iid)
			return existing
	_prune_weak(_lost_exempt_by_db)
	var m: Dictionary = {}
	_lost_exempt_by_db[db_id] = {"ref": weakref(db), "map": m}
	return m


## Zero-allocation check for whether [param item] has intrinsic permanent sink-exemption fields
## (independent of `owner_id`, `consigned`, `reserved`, `auction_id`, or active arc refs).
static func is_item_intrinsically_perm_exempt(item: Dictionary) -> bool:
	var kind_v: Variant = item.get("kind", "")
	var kind: String = kind_v as String if kind_v is String else str(kind_v)
	if kind == "talisman" or kind == "pill":
		return true
	if int(item.get("tier", 0)) >= 2:
		return true
	if bool(item.get("unique", false)) or bool(item.get("legendary", false)) or bool(item.get("discoverable", false)):
		return true
	var named_v: Variant = item.get("named", "")
	if (named_v as String if named_v is String else str(named_v)) != "":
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
	if kind == "artifact" or kind == "cong_phap":
		if int(item.get("tier", 0)) > 1:
			return true
	elif kind == "herb" or kind == "material":
		if int(item.get("rarity", 1)) > 1:
			return true
	elif kind == "diagram_manual" or kind == "artifact_blueprint":
		if int(item.get("grade", 0)) > 1:
			return true
	else:
		return true
	var cb: String = str(item.get("created_by", "")).strip_edges().to_lower()
	if cb == "worldgen" or cb == "history" or cb == "treasure_lost":
		return true
	var src: String = str(item.get("source", "")).strip_edges().to_lower()
	if src == "worldgen" or src == "history" or src == "treasure_lost":
		return true
	return false


## Zero-allocation check for discoverable-treasure events on [param iid] via `event_index_view()`.
static func has_discoverable_event_fast(db: WorldDB, iid: String) -> bool:
	if iid == "":
		return false
	var bkt_v: Variant = db.event_index_view().get(iid, null)
	if not (bkt_v is Array) or (bkt_v as Array).is_empty():
		return false
	var ev_tbl: Dictionary = db.table_view("events")
	for raw_eid in bkt_v as Array:
		var ev_v: Variant = ev_tbl.get(raw_eid, null)
		if ev_v is Dictionary:
			var et_v: Variant = (ev_v as Dictionary).get("type", "")
			var et: String = et_v as String if et_v is String else str(et_v)
			if et == "treasure_lost" or et == "chronicle" or et == "hidden":
				return true
	return false


# --- S11 Native Kernel Bridges (Direct WorldSimBackend.get_core()) -----------------


## Collects `observer_watched` person IDs plus `world:w_observer_state` watchlist/memorial IDs.
## Uses native `WorldSimCore::collect_watched_people_fast` over dense `slot_recs`/`slot_ids` when
## slots are ready and aligned to `people_view`, falling back cleanly to `people_tbl` / GDScript.
static func collect_watched_people_fast(
	db: WorldDB, world_view: Dictionary, people_view: Dictionary
) -> Dictionary:
	var use_slots: bool = (
		db != null
		and db.are_person_slots_ready()
		and is_same(people_view, db.table_view("people"))
	)
	var slot_recs: Array = db.slot_records_view() if use_slots else []
	var slot_ids: PackedStringArray = db.slot_ids_view() if use_slots else PackedStringArray()
	if use_slots and (slot_recs.size() != people_view.size() or slot_ids.size() != slot_recs.size()):
		use_slots = false
	if not WorldSimBackend.force_gdscript:
		var core: RefCounted = WorldSimBackend.get_core()
		if core != null and core.has_method(&"collect_watched_people_fast"):
			var params: Dictionary = {
				"world_view": world_view,
				"people_tbl": people_view,
			}
			if use_slots:
				params["slot_recs"] = slot_recs
				params["slot_ids"] = slot_ids
				params["db_id"] = db.get_instance_id()
			var nat_w: Variant = core.call(&"collect_watched_people_fast", params)
			if nat_w is Dictionary:
				return nat_w as Dictionary
	var out: Dictionary = {}
	var obs_v: Variant = world_view.get("w_observer_state", null)
	if obs_v is Dictionary:
		var obs: Dictionary = obs_v as Dictionary
		for list_key in ["watchlist_npcs", "memorials"]:
			var entries_v: Variant = obs.get(list_key, null)
			if entries_v is Array:
				for raw_entry in entries_v as Array:
					var eid: String = ""
					if raw_entry is Dictionary:
						var ed: Dictionary = raw_entry as Dictionary
						eid = str(ed.get("pid", ed.get("person_id", ed.get("id", "")))).strip_edges()
					else:
						eid = str(raw_entry).strip_edges()
					if eid != "":
						out[eid] = true
			elif entries_v is Dictionary:
				for k in entries_v as Dictionary:
					var eid_d: String = str(k).strip_edges()
					if eid_d != "":
						out[eid_d] = true
	if use_slots:
		var ns: int = slot_recs.size()
		for i in ns:
			var pv: Variant = slot_recs[i]
			if pv is Dictionary and bool((pv as Dictionary).get("observer_watched", false)):
				out[slot_ids[i]] = true
		return out
	for pid_k in people_view:
		var prec_v: Variant = people_view[pid_k]
		if prec_v is Dictionary and bool((prec_v as Dictionary).get("observer_watched", false)):
			out[pid_k if pid_k is String else str(pid_k)] = true
	return out


## Calls native `WorldSimCore::prune_expired_event_state` when available and applies
## `db.remove(...)` / `db.put("event_meta", pacing)` in exact GDScript parity order.
## Returns `-1` when native is unavailable or fails so the caller runs the GDScript fallback.
static func try_prune_expired_event_state_native(
	db: WorldDB,
	abs_season: int,
	eff_player: String,
	followup_grace: int,
	pacing_keep: int,
	season_counts_keep: int
) -> int:
	if WorldSimBackend.force_gdscript:
		return -1
	var core: RefCounted = WorldSimBackend.get_core()
	if core == null or not core.has_method(&"prune_expired_event_state"):
		return -1
	var fu_tbl: Dictionary = db.table_view("event_followups")
	var fl_tbl: Dictionary = db.table_view("event_flags")
	var st_tbl: Dictionary = db.table_view("standing")
	var pacing_v: Variant = db.table_view("event_meta").get("pacing", null)
	var has_pacing: bool = pacing_v is Dictionary
	if fu_tbl.is_empty() and fl_tbl.is_empty() and st_tbl.is_empty() and (not has_pacing or (pacing_v as Dictionary).is_empty()):
		return 0
	var params: Dictionary = {
		"abs_season": abs_season,
		"people_tbl": db.table_view("people"),
		"player_id": eff_player,
		"dead_players": db.dead_players_view(),
		"event_followups": fu_tbl,
		"pacing": pacing_v if has_pacing else null,
		"event_flags": fl_tbl,
		"standing": st_tbl,
		"followup_grace": followup_grace,
		"pacing_keep": pacing_keep,
		"season_counts_keep": season_counts_keep,
		"apply_pacing_erases": true,
	}
	var res_v: Variant = core.call(&"prune_expired_event_state", params)
	if not (res_v is Dictionary):
		return -1
	var res: Dictionary = res_v as Dictionary
	if not bool(res.get("ok", false)):
		return -1
	var fu_drop_v: Variant = res.get("fu_drop", null)
	if fu_drop_v is PackedStringArray:
		for fid in fu_drop_v as PackedStringArray:
			db.remove("event_followups", fid)
	if has_pacing and bool(res.get("pacing_dirty", false)):
		db.put("event_meta", pacing_v as Dictionary)
	var fl_drop_v: Variant = res.get("fl_drop", null)
	if fl_drop_v is PackedStringArray:
		for flid in fl_drop_v as PackedStringArray:
			db.remove("event_flags", flid)
	var st_drop_v: Variant = res.get("st_drop", null)
	if st_drop_v is PackedStringArray:
		for stid in st_drop_v as PackedStringArray:
			db.remove("standing", stid)
	return int(res.get("total_pruned", 0))
