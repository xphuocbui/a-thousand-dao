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
	"sect_works": true, "tick_item_decay": true,
}
const _EXPIRING_NEWS_TYPES := {
	"npc_event": true, "auction_announced": true, "auction_settled": true,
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
		var is_fe: bool = _FAST_PRUNE_AGENCY_TYPES.has(ev_type) or _EXPIRING_NEWS_TYPES.has(ev_type)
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
		if bool(p.get("alive", true)) or bool(p.get("compacted", false)) or bool(p.get("is_player", false)):
			seen[raw_pid] = true
			due.append(raw_pid)
			continue
		var dy_v: Variant = p.get("death_year", p.get("died_year", null))
		if dy_v == null or not (dy_v is int or dy_v is float):
			seen[raw_pid] = true
			dy_miss[raw_pid] = rec_v
			continue
		var is_cast: bool = (
			str(p.get("cast_key", "")) != "" or str(p.get("cast_id", "")) != ""
			or bool(p.get("fixed", false)) or str(p.get("created_by", "")) in ["cast", "history"]
		)
		var elig_y: int = int(dy_v) + (dead_cast_retain if is_cast else retain_full_years + 1)
		seen[raw_pid] = true
		if elig_y > year:
			_append_to_bucket(y_bkts, elig_y, str(raw_pid))
		else:
			due.append(raw_pid)
	return {"st": st, "due": due}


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
			added += _mark_ledger_person_raw(raw_pids, earr[i])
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
	for sub_k in ["cause", "death", "origin"]:
		var sv: Variant = root.get(sub_k, null)
		if sv is Dictionary and not (sv as Dictionary).is_empty():
			_mark_cause_node_iter(out, sv as Dictionary)
	var dir_v: Variant = root.get("dir", null)
	if dir_v is Dictionary and not (dir_v as Dictionary).is_empty():
		var dd: Dictionary = dir_v as Dictionary
		for dk in dd:
			var dv: Variant = dd[dk]
			if dv is Dictionary and not (dv as Dictionary).is_empty():
				_mark_cause_node_iter(out, dv as Dictionary)


## Fast cache builder for tie-cause event IDs without allocating `.values()` arrays.
static func get_tie_cause_events_fast(db: WorldDB, tie_causes_by_db: Dictionary) -> Dictionary:
	var ties_tbl: Dictionary = db.table_view("ties")
	if ties_tbl.is_empty():
		tie_causes_by_db.erase(db.get_instance_id())
		return {}
	var db_id: int = db.get_instance_id()
	var t_ver: int = db.ties_version()
	var t_cnt: int = ties_tbl.size()
	var hit_v: Variant = tie_causes_by_db.get(db_id, null)
	if hit_v is Dictionary:
		var hd: Dictionary = hit_v as Dictionary
		var wr_v: Variant = hd.get("ref", null)
		if (
			wr_v is WeakRef and is_same((wr_v as WeakRef).get_ref(), db)
			and int(hd.get("ties_ver", -1)) == t_ver
			and int(hd.get("cnt", -1)) == t_cnt
			and is_same(hd.get("tbl_ref"), ties_tbl)
		):
			return hd["out"] as Dictionary
	var out: Dictionary = {}
	for tk in ties_tbl:
		var raw_t: Variant = ties_tbl[tk]
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t as Dictionary
		var soft_v: Variant = t.get("soft", null)
		if soft_v is Dictionary and not (soft_v as Dictionary).is_empty():
			_mark_cause_node_iter(out, soft_v as Dictionary)
		var debt_v: Variant = t.get("debt", null)
		if debt_v is Dictionary and not (debt_v as Dictionary).is_empty():
			_mark_cause_node_iter(out, debt_v as Dictionary)
		var feud_v: Variant = t.get("feud", null)
		if feud_v is Dictionary and not (feud_v as Dictionary).is_empty():
			var fd: Dictionary = feud_v as Dictionary
			for fk in fd:
				var fv: Variant = fd[fk]
				if fv is Dictionary and not (fv as Dictionary).is_empty():
					_mark_cause_node_iter(out, fv as Dictionary)
		var hist_v: Variant = t.get("history", null)
		if hist_v is Array and not (hist_v as Array).is_empty():
			for h in hist_v as Array:
				if h is Dictionary and not (h as Dictionary).is_empty():
					_mark_cause_node_iter(out, h as Dictionary)
	_prune_weak(tie_causes_by_db)
	tie_causes_by_db[db_id] = {"ref": weakref(db), "tbl_ref": ties_tbl, "ties_ver": t_ver, "cnt": t_cnt, "out": out}
	return out


## Keeps still-held `tie_held` events out of age buckets instead of dumping all of them
## every Spring when `ties_version()` bumps; returns the live `protected_events` dict (or `{}` if unneeded).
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
	var ag_b: Dictionary = idx_entry["agency_buckets"] as Dictionary
	var nm_b: Dictionary = idx_entry["normal_buckets"] as Dictionary
	var freed: Array = []
	for th_eid in tie_held:
		if not protected_events.has(th_eid):
			var info: Array = tie_held[th_eid] as Array
			_append_to_bucket(ag_b if int(info[0]) == 1 else nm_b, int(info[1]), th_eid as String)
			freed.append(th_eid)
	for fe in freed:
		tie_held.erase(fe)
	idx_entry["last_ties_ver"] = t_ver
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
