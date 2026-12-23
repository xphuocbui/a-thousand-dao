class_name S8FastCache
extends RefCounted
## Pure-GDScript seasonal hot-path caches and indexed helpers shared across S8 / S8b / S8.3
## (`ScriptedWorldEvents`, `CastLifeEngine`, `TieTick`, `EventEngine`, `NpcAgencyEngine`,
## `NpcColocationResolver`, `NpcTravelResolver`).
## Zero gameplay mutations, zero `session.rng` draws, zero WorldDB signal listeners.
## All per-object caches use `WeakRef` guards and bounded caps.

const _MAX_DB_ENTRIES := 16
const _MAX_DOC_ENTRIES := 8

static var _evictor_reg: bool = false
static var _swe_sched_by_gd: Dictionary = {}
static var _swe_cursor_by_db: Dictionary = {}
static var _swe_idx_by_db: Dictionary = {}
static var _cl_doc_cache: Dictionary = {}
static var _tie_slice_by_db: Dictionary = {}
static var _ev_met_by_db: Dictionary = {}
static var _elo_by_db: Dictionary = {}
static var _ag_pull_by_db: Dictionary = {}
static var _tr_vsets_by_db: Dictionary = {}
static var _intro_partners_by_db: Dictionary = {}


static func _ensure_evictor() -> void:
	if not _evictor_reg:
		_evictor_reg = true
		WorldDB.register_cache_evictor(&"S8FastCache", Callable(S8FastCache, "evict_db_cache"))


## Evicts all cached per-WorldDB entries for [param db_id] (or all entries when `< 0`).
static func evict_db_cache(db_id: int = -1) -> void:
	if db_id < 0:
		_swe_cursor_by_db.clear()
		_swe_idx_by_db.clear()
		_tie_slice_by_db.clear()
		_ev_met_by_db.clear()
		_elo_by_db.clear()
		_ag_pull_by_db.clear()
		_tr_vsets_by_db.clear()
		_intro_partners_by_db.clear()
		_swe_sched_by_gd.clear(); _cl_doc_cache.clear()
		return
	_swe_cursor_by_db.erase(db_id)
	_swe_idx_by_db.erase(db_id)
	_tie_slice_by_db.erase(db_id)
	_ev_met_by_db.erase(db_id)
	_elo_by_db.erase(db_id)
	_ag_pull_by_db.erase(db_id)
	_tr_vsets_by_db.erase(db_id)
	_intro_partners_by_db.erase(db_id)


static func _prune_weak_cache(cache: Dictionary, cap: int) -> void:
	if cache.size() < cap:
		return
	var dead: Array = []
	for k in cache:
		var ev: Variant = cache[k]
		if not (ev is Dictionary):
			dead.append(k)
		else:
			var wr_v: Variant = (ev as Dictionary).get("obj_ref", null)
			if not (wr_v is WeakRef) or (wr_v as WeakRef).get_ref() == null:
				dead.append(k)
	for k in dead:
		cache.erase(k)
	if cache.size() >= cap:
		cache.clear()


static func _live_entry(cache: Dictionary, key: int, obj: Object) -> Dictionary:
	var ev: Variant = cache.get(key, null)
	if ev is Dictionary:
		var entry: Dictionary = ev as Dictionary
		var wr_v: Variant = entry.get("obj_ref", null)
		if wr_v is WeakRef and is_same((wr_v as WeakRef).get_ref(), obj):
			return entry
	return {}


# --- 1. ScriptedWorldEvents: sorted year/season cursor & incremental indices ----------------------

static func _compile_scripted_schedule(events: Array) -> Dictionary:
	var n_raw: int = events.size()
	var rows: Array = []
	rows.resize(n_raw)
	var k: int = 0
	for i in n_raw:
		var ev_v: Variant = events[i]
		if not (ev_v is Dictionary):
			continue
		var ev: Dictionary = ev_v as Dictionary
		var ev_id: String = str(ev.get("id", "")).strip_edges()
		if ev_id == "":
			continue
		rows[k] = [int(ev.get("year", 0)), int(ev.get("season", 0)), i, ev_id]
		k += 1
	rows.resize(k)
	rows.sort_custom(func(a: Array, b: Array) -> bool:
		if int(a[0]) != int(b[0]): return int(a[0]) < int(b[0])
		if int(a[1]) != int(b[1]): return int(a[1]) < int(b[1])
		return int(a[2]) < int(b[2])
	)
	var ev_years := PackedInt32Array()
	var ev_seasons := PackedInt32Array()
	var orig_idxs := PackedInt32Array()
	var ev_ids := PackedStringArray()
	ev_years.resize(k); ev_seasons.resize(k); orig_idxs.resize(k); ev_ids.resize(k)
	for i in k:
		var r: Array = rows[i] as Array
		ev_years[i] = int(r[0]); ev_seasons[i] = int(r[1]); orig_idxs[i] = int(r[2]); ev_ids[i] = str(r[3])
	return {
		"events_ref": events, "raw_size": n_raw, "ev_years": ev_years,
		"ev_seasons": ev_seasons, "orig_idxs": orig_idxs, "ev_ids": ev_ids, "count": k,
	}


## Returns due event indices in exact original `0..events.size()-1` order using a year/season
## sorted schedule and per-DB cursor so out-of-window seasons exit in O(1).
static func scripted_due_indices(
	db: WorldDB, gd: GameData, events: Array, fired: Dictionary, year: int, season: int, allow_cache: bool
) -> Array[int]:
	var due_indices: Array[int] = []
	if not allow_cache:
		for i in events.size():
			var ev_v: Variant = events[i]
			if not (ev_v is Dictionary):
				continue
			var ev: Dictionary = ev_v as Dictionary
			var ev_id: String = str(ev.get("id", "")).strip_edges()
			if ev_id == "" or fired.has(ev_id):
				continue
			var ev_year: int = int(ev.get("year", 0))
			if year > ev_year or (year == ev_year and season >= int(ev.get("season", 0))):
				due_indices.append(i)
		return due_indices

	var gd_id: int = gd.get_instance_id()
	var sched: Dictionary = _live_entry(_swe_sched_by_gd, gd_id, gd)
	if sched.is_empty() or not is_same(sched.get("events_ref"), events) or int(sched.get("raw_size", -1)) != events.size():
		sched = _compile_scripted_schedule(events)
		sched["obj_ref"] = weakref(gd)
		_prune_weak_cache(_swe_sched_by_gd, _MAX_DOC_ENTRIES)
		_swe_sched_by_gd[gd_id] = sched

	var count: int = int(sched["count"])
	if count <= 0:
		return due_indices
	var ev_years: PackedInt32Array = sched["ev_years"] as PackedInt32Array
	var ev_seasons: PackedInt32Array = sched["ev_seasons"] as PackedInt32Array
	var orig_idxs: PackedInt32Array = sched["orig_idxs"] as PackedInt32Array
	var ev_ids: PackedStringArray = sched["ev_ids"] as PackedStringArray

	var db_id: int = db.get_instance_id()
	var cur: Dictionary = _live_entry(_swe_cursor_by_db, db_id, db)
	var cursor: int = 0
	var fired_sz: int = fired.size()
	if not cur.is_empty() and is_same(cur.get("sched_ref"), sched) and is_same(cur.get("fired_ref"), fired) and int(cur.get("fired_size", -1)) == fired_sz:
		cursor = int(cur.get("cursor", 0))
	else:
		cur = {"obj_ref": weakref(db), "sched_ref": sched, "fired_ref": fired, "fired_size": fired_sz, "cursor": 0}
		_prune_weak_cache(_swe_cursor_by_db, _MAX_DB_ENTRIES)
		_swe_cursor_by_db[db_id] = cur

	while cursor < count and fired.has(ev_ids[cursor]):
		cursor += 1
	cur["cursor"] = cursor
	if cursor >= count:
		return due_indices
	var cy: int = ev_years[cursor]
	if year < cy or (year == cy and season < ev_seasons[cursor]):
		return due_indices

	var pos: int = cursor
	while pos < count:
		var ey: int = ev_years[pos]
		if year < ey or (year == ey and season < ev_seasons[pos]):
			break
		if not fired.has(ev_ids[pos]):
			due_indices.append(orig_idxs[pos])
		pos += 1
	if due_indices.size() > 1:
		due_indices.sort()
	return due_indices


## Synchronizes cached fired-map metadata for [param db] after `ScriptedWorldEvents.tick_season` writes `fired`.
static func scripted_update_fired_cursor(db: WorldDB, fired: Dictionary) -> void:
	var cur: Dictionary = _live_entry(_swe_cursor_by_db, db.get_instance_id(), db)
	if cur.is_empty():
		return
	cur["fired_ref"] = fired
	cur["fired_size"] = fired.size()
	var sched: Dictionary = cur["sched_ref"] as Dictionary
	var count: int = int(sched["count"])
	var ev_ids: PackedStringArray = sched["ev_ids"] as PackedStringArray
	var cursor: int = int(cur.get("cursor", 0))
	while cursor < count and fired.has(ev_ids[cursor]):
		cursor += 1
	cur["cursor"] = cursor


## Incremental cached index builder for `ScriptedWorldEvents` (`cast_by_key`, `sect_by_key`, `place_by_cid`, `region_by_cid`).
static func scripted_indices(db: WorldDB) -> Dictionary:
	var ppl_tbl: Dictionary = db.table_view("people")
	var cur_people: int = ppl_tbl.size()
	var cur_sects: int = db.count("sects")
	var cur_places: int = db.count("places")
	var cur_regions: int = db.count("regions")
	var db_id: int = db.get_instance_id()
	var use_cache: bool = cur_people > 256
	var entry: Dictionary = _live_entry(_swe_idx_by_db, db_id, db) if use_cache else {}
	var same_ppl: bool = use_cache and not entry.is_empty() and is_same(entry.get("ppl_tbl_ref"), ppl_tbl)

	var cast_by_key: Dictionary
	if same_ppl and cur_people >= int(entry.get("n_people", -1)):
		cast_by_key = entry["cast_by_key"] as Dictionary
		var prev_n: int = int(entry["n_people"])
		if cur_people > prev_n:
			var pkeys: Array = ppl_tbl.keys()
			for i in range(prev_n, cur_people):
				var rec: Dictionary = ppl_tbl[pkeys[i]] as Dictionary
				var kv: Variant = rec.get("cast_key", null)
				if kv is String and not (kv as String).is_empty() and not cast_by_key.has(kv):
					cast_by_key[kv] = str(rec.get("id", ""))
			entry["n_people"] = cur_people
	else:
		cast_by_key = {}
		for rec_v in ppl_tbl.values():
			if rec_v is Dictionary:
				var rec: Dictionary = rec_v as Dictionary
				var kv: Variant = rec.get("cast_key", null)
				if kv is String and not (kv as String).is_empty() and not cast_by_key.has(kv):
					cast_by_key[kv] = str(rec.get("id", ""))
		if use_cache:
			entry["obj_ref"] = weakref(db); entry["ppl_tbl_ref"] = ppl_tbl
			entry["n_people"] = cur_people; entry["cast_by_key"] = cast_by_key

	var sect_by_key: Dictionary
	if same_ppl and int(entry.get("n_sects", -1)) == cur_sects and entry.has("sect_by_key"):
		sect_by_key = entry["sect_by_key"] as Dictionary
	else:
		sect_by_key = {}
		for srec in db.all("sects"):
			var sv: Variant = (srec as Dictionary).get("key", null)
			if sv is String and not (sv as String).is_empty() and not sect_by_key.has(sv):
				sect_by_key[sv] = str((srec as Dictionary).get("id", ""))
		if use_cache:
			entry["n_sects"] = cur_sects; entry["sect_by_key"] = sect_by_key

	var place_by_cid: Dictionary
	if same_ppl and int(entry.get("n_places", -1)) == cur_places and int(entry.get("places_ver", -1)) == db.places_version() and entry.has("place_by_cid"):
		place_by_cid = entry["place_by_cid"] as Dictionary
	else:
		place_by_cid = {}
		for prec in db.all("places"):
			var pd: Dictionary = prec as Dictionary
			if pd.has("continent_id") and pd["continent_id"] != null:
				var cid: int = int(pd["continent_id"])
				if not place_by_cid.has(cid):
					place_by_cid[cid] = str(pd.get("id", ""))
		if use_cache:
			entry["n_places"] = cur_places; entry["places_ver"] = db.places_version(); entry["place_by_cid"] = place_by_cid

	var region_by_cid: Dictionary
	if same_ppl and int(entry.get("n_regions", -1)) == cur_regions and entry.has("region_by_cid"):
		region_by_cid = entry["region_by_cid"] as Dictionary
	else:
		region_by_cid = {}
		for rrec in db.all("regions"):
			var rd: Dictionary = rrec as Dictionary
			if rd.has("continent_id") and rd["continent_id"] != null:
				var rcid: int = int(rd["continent_id"])
				if not region_by_cid.has(rcid):
					region_by_cid[rcid] = str(rd.get("id", ""))
		if use_cache:
			entry["n_regions"] = cur_regions; entry["region_by_cid"] = region_by_cid

	if use_cache:
		_prune_weak_cache(_swe_idx_by_db, _MAX_DB_ENTRIES)
		_swe_idx_by_db[db_id] = entry
	return {"cast_by_key": cast_by_key, "sect_by_key": sect_by_key, "place_by_cid": place_by_cid, "region_by_cid": region_by_cid}


# --- 2. CastLifeEngine: precompiled scenario metadata, COW state & indexed candidate pools --------

static func _parse_tie_tokens_raw(slot: Dictionary) -> Array:
	var tokens: Array = []
	var ttf: Variant = slot.get("tie_to_first", "")
	if ttf is String:
		for part in (ttf as String).strip_edges().split(",", false):
			var ps: String = part.strip_edges()
			if ps != "" and ps != "any":
				tokens.append(ps)
	elif ttf is Array:
		for item in ttf as Array:
			var ps: String = str(item).strip_edges()
			if ps != "" and ps != "any":
				tokens.append(ps)
	var opt_min_f: int = int(slot.get("min_friend", 0))
	if opt_min_f > 0:
		tokens.append("min_friend:%d" % opt_min_f)
	var opt_np: Variant = slot.get("not_pinned", null)
	for np_v in [opt_np] if opt_np is String else (opt_np as Array if opt_np is Array else []):
		var nps: String = str(np_v).strip_edges()
		if nps != "":
			tokens.append("not_pinned:%s" % nps)
	return tokens


static func _compile_tie_tokens_raw(tokens: Array) -> Array:
	var out: Array = []
	for tok_v in tokens:
		var tok: String = str(tok_v)
		if tok == "friend" or tok == "rival" or tok == "enmity":
			out.append([0, tok, 0.0])
		elif tok == "debt":
			out.append([1, "", 0.0])
		elif tok.begins_with("min_friend:") or tok.begins_with("min_rival:"):
			var parts: PackedStringArray = tok.split(":", true, 1)
			out.append([4, parts[0].substr(4), float(parts[1].strip_edges()) - 1e-6])
		elif tok.begins_with("pinned:"):
			out.append([2, tok.substr(7).strip_edges(), 0.0])
		elif tok.begins_with("not_pinned:"):
			out.append([3, tok.substr(11).strip_edges(), 0.0])
	return out


static func _tie_tokens_need_existing(tokens: Array) -> bool:
	for tok_v in tokens:
		var tok: String = str(tok_v)
		if tok in ["friend", "rival", "enmity", "debt"] or tok.begins_with("min_friend:") or tok.begins_with("min_rival:") or tok.begins_with("pinned:"):
			return true
	return false


## Compiles `cast_life_events.json` once per frozen dict identity to avoid re-parsing slot filters per season.
## Mutable dictionaries (e.g. unit-test fixtures) bypass the cache so in-place edits are never aliased stale.
static func cast_life_compiled(doc: Dictionary) -> Dictionary:
	var cacheable: bool = doc.is_read_only()
	if cacheable:
		for k in _cl_doc_cache:
			var ev: Dictionary = _cl_doc_cache[k] as Dictionary
			if is_same(ev.get("doc_ref"), doc):
				return ev
		if _cl_doc_cache.size() >= _MAX_DOC_ENTRIES:
			_cl_doc_cache.clear()

	var scenarios: Array = doc["scenarios"] as Array if doc.get("scenarios", null) is Array else []
	var sc_compiled: Array = []
	sc_compiled.resize(scenarios.size())
	var sc_buckets: Array = [[], [], [], [], [], [], [], []]
	var sc_bmin_y := PackedInt32Array(); sc_bmin_y.resize(8); sc_bmin_y.fill(999999999)
	var sc_min_year: int = 999999999
	for i in scenarios.size():
		if not (scenarios[i] is Dictionary):
			sc_compiled[i] = {}
			continue
		var sc: Dictionary = scenarios[i] as Dictionary
		var sc_id: String = str(sc.get("id", "")).strip_edges()
		var ymin: int = int(sc.get("year_min", 0))
		if sc_id != "" and ymin < sc_min_year:
			sc_min_year = ymin
		var reg_ids := {}
		var reg_cids := {}
		var regs_v: Variant = sc.get("regions", null)
		if regs_v is Array:
			for rv in regs_v as Array:
				if typeof(rv) == TYPE_INT or typeof(rv) == TYPE_FLOAT:
					reg_cids[int(rv)] = true
				else:
					var rs: String = str(rv).strip_edges()
					if rs != "":
						reg_ids[rs] = true
						if rs.is_valid_int():
							reg_cids[int(rs)] = true
		var req_war: bool = bool(sc.get("requires_sect_war", false))
		var same_reg: bool = bool(sc.get("same_region", false))
		var sc_same_sect: bool = bool(sc.get("same_sect", false))
		var actors: Array = sc["actors"] as Array if sc.get("actors", null) is Array else []
		var cslots: Array = []
		cslots.resize(actors.size())
		var valid_slots: bool = true
		var any_needs_tie: bool = false
		for s_i in actors.size():
			if not (actors[s_i] is Dictionary):
				valid_slots = false; cslots[s_i] = {}; continue
			var slot: Dictionary = actors[s_i] as Dictionary
			var ck_set := {}
			if slot.get("cast_keys", null) is Array:
				for ckv in slot["cast_keys"] as Array:
					ck_set[str(ckv)] = true
			var sect_set := {}
			if slot.get("sects", null) is Array:
				for sv in slot["sects"] as Array:
					var ss: String = str(sv).strip_edges()
					if ss != "": sect_set[ss] = true
			var traits_any := PackedStringArray()
			if slot.get("traits_any", null) is Array:
				for tv in slot["traits_any"] as Array:
					var ts: String = str(tv).strip_edges()
					if ts != "": traits_any.append(ts)
			var ws: String = str(slot.get("war_side", "")).strip_edges().to_lower()
			var toks: Array = _parse_tie_tokens_raw(slot) if s_i > 0 else []
			var parsed_toks: Array = _compile_tie_tokens_raw(toks) if not toks.is_empty() else []
			var needs_tie: bool = s_i > 0 and _tie_tokens_need_existing(toks)
			if needs_tie: any_needs_tie = true
			var use_sect_idx: bool = s_i > 0 and (bool(slot.get("same_sect", sc_same_sect)) or (req_war and ws == "same"))
			cslots[s_i] = {
				"ck_set": ck_set, "sect_set": sect_set,
				"realm_min": int(slot.get("realm_min", 0)), "realm_max": int(slot.get("realm_max", 99)),
				"gender": str(slot.get("gender", "")).strip_edges(), "traits_any": traits_any,
				"war_side": ws, "same_sect": bool(slot.get("same_sect", sc_same_sect)),
				"different_sect": bool(slot.get("different_sect", false)),
				"tie_tokens": toks, "parsed_toks": parsed_toks, "needs_tie": needs_tie,
				"use_sect_idx": use_sect_idx, "use_reg_idx": s_i > 0 and not use_sect_idx and same_reg,
				"req_war_unary": req_war and (s_i == 0 or (ws != "same" and ws != "enemy")),
			}
		var out_arr: Array = sc["outcomes"] as Array if sc.get("outcomes", null) is Array else []
		sc_compiled[i] = {
			"raw": sc, "id": sc_id, "max_fires": int(sc.get("max_fires", 1)),
			"cooldown_seasons": int(sc.get("cooldown_seasons", 0)),
			"year_min": ymin, "year_max": int(sc.get("year_max", 0)), "season": int(sc.get("season", -1)),
			"req_flags": sc["requires_flags"] if sc.get("requires_flags", null) is Array else [],
			"forb_flags": sc["forbidden_flags"] if sc.get("forbidden_flags", null) is Array else [],
			"requires_sect_war": req_war, "requires_market_shock": bool(sc.get("requires_market_shock", false)),
			"same_region": same_reg, "once_per_pair": bool(sc.get("once_per_pair", false)),
			"reg_ids": reg_ids, "reg_cids": reg_cids,
			"has_regions": not reg_ids.is_empty() or not reg_cids.is_empty(),
			"slots": cslots, "n_slots": actors.size() if valid_slots else 0,
			"any_needs_tie": any_needs_tie, "outcomes": out_arr,
			"eligible_shape": sc_id != "" and valid_slots and not actors.is_empty() and not out_arr.is_empty(),
		}
		var sc_el: Dictionary = sc_compiled[i] as Dictionary
		if bool(sc_el["eligible_shape"]):
			var rs_i: int = int(sc_el["season"])
			if rs_i < 4:
				var s_lo: int = rs_i if rs_i >= 0 else 0
				var s_hi: int = rs_i + 1 if rs_i >= 0 else 4
				for sb in range(s_lo, s_hi):
					for wb in range(1 if req_war else 0, 2):
						var bk: int = sb * 2 + wb
						(sc_buckets[bk] as Array).append(i)
						if ymin < sc_bmin_y[bk]: sc_bmin_y[bk] = ymin
	for bk in 8: sc_buckets[bk] = PackedInt32Array(sc_buckets[bk] as Array)
	if sc_min_year == 999999999: sc_min_year = 0

	var crt_arr: Array = doc["courtship_arcs"] as Array if doc.get("courtship_arcs", null) is Array else []
	var crt_stage_maps: Array = []
	crt_stage_maps.resize(crt_arr.size())
	var crt_min_year: int = 999999999
	for i in crt_arr.size():
		var smap := {}
		if crt_arr[i] is Dictionary and (crt_arr[i] as Dictionary).get("stages", null) is Array:
			var stages: Array = (crt_arr[i] as Dictionary)["stages"] as Array
			for si in stages.size():
				if stages[si] is Dictionary:
					var sd: Dictionary = stages[si] as Dictionary
					var snum: int = int(sd.get("stage", si + 1))
					smap[snum] = sd
					if int(sd.get("min_year", 0)) < crt_min_year:
						crt_min_year = int(sd.get("min_year", 0))
		crt_stage_maps[i] = smap
	if crt_min_year == 999999999: crt_min_year = 0

	var compiled := {
		"doc_ref": doc, "sc_compiled": sc_compiled, "sc_min_year": sc_min_year,
		"sc_buckets": sc_buckets, "sc_bmin_y": sc_bmin_y,
		"crt_stage_maps": crt_stage_maps, "crt_min_year": crt_min_year,
	}
	if cacheable:
		_cl_doc_cache[_cl_doc_cache.size()] = compiled
	return compiled


## Lazy copy-on-write mutator for `CastLifeEngine` state sub-containers.
static func cast_life_cow(st: Dictionary, key: String, cow_flags: Dictionary) -> Variant:
	if cow_flags.has(key):
		return st[key]
	var cur: Variant = st.get(key, null)
	var dup_v: Variant = cur.duplicate(true) if (cur is Dictionary or cur is Array) else cur
	st[key] = dup_v
	cow_flags[key] = true
	return dup_v


static func _add_bucket(tbl: Dictionary, key: Variant, idx: int) -> void:
	var arr_v: Variant = tbl.get(key, null)
	if arr_v is Array:
		(arr_v as Array).append(idx)
	else:
		tbl[key] = [idx]


const _CL_TRAIT_BUCKETS: PackedStringArray = ["personality", "fate", "gained", "path", "lifestyle", "health"]


## Lazily extracts and caches a featured candidate's trait set from `_prec["npc_traits"]`.
static func cast_life_cand_traits(cand: Dictionary, cidx: Dictionary = {}) -> Dictionary:
	var cached: Variant = cand.get("traits", null)
	if cached is Dictionary:
		return cached as Dictionary
	var tr_set := {}
	var prec_v: Variant = cand.get("_prec", null)
	if prec_v is Dictionary:
		var ntd_v: Variant = (prec_v as Dictionary).get("npc_traits", null)
		if ntd_v is Dictionary and not (ntd_v as Dictionary).is_empty():
			var ntd: Dictionary = ntd_v as Dictionary
			for tk in _CL_TRAIT_BUCKETS:
				var arr_v: Variant = ntd.get(tk, null)
				if arr_v is Array:
					for item in arr_v as Array:
						if item is String:
							if not (item as String).is_empty(): tr_set[item] = true
						elif item is Dictionary:
							var tid_v: Variant = (item as Dictionary).get("id", "")
							if tid_v != null and tid_v != "": tr_set[str(tid_v)] = true
			var call_v: Variant = ntd.get("calling", null)
			if call_v != null and call_v != "":
				var call_s: String = (call_v as String if call_v is String else str(call_v)).strip_edges()
				if call_s != "": tr_set[call_s] = true
	cand["traits"] = tr_set
	if not cidx.is_empty(): cidx["traits_touched"] = true
	return tr_set


static func _ensure_cand_by_trait(cidx: Dictionary) -> Dictionary:
	var by_trait: Dictionary = cidx["by_trait"] as Dictionary
	if bool(cidx.get("by_trait_ready", false)):
		return by_trait
	var cands: Array = cidx["cands"] as Array
	for i in cands.size():
		var tr_d: Dictionary = cast_life_cand_traits(cands[i] as Dictionary, cidx)
		for tk in tr_d: _add_bucket(by_trait, tk, i)
	cidx["by_trait_ready"] = true
	cidx["traits_touched"] = true
	return by_trait


## Builds inverted lookup indices over [param candidates] (in exact sorted `roster` order).
## Defers `by_trait` extraction until a scenario slot actually filters by `traits_any`.
static func cast_life_build_cand_index(candidates: Array) -> Dictionary:
	var n: int = candidates.size()
	var by_ck := {}; var by_pid := {}; var by_sect := {}; var by_trait := {}
	var by_reg := {}; var by_rcid := {}; var by_gender := {}
	var realms := PackedInt32Array(); var rcids := PackedInt32Array()
	var pids := PackedStringArray(); var g_arr := PackedStringArray()
	var seen_stamp: Array = []
	realms.resize(n); rcids.resize(n); pids.resize(n); g_arr.resize(n); seen_stamp.resize(n)
	seen_stamp.fill(0)
	for i in n:
		var c: Dictionary = candidates[i] as Dictionary
		by_ck[str(c.ck)] = i
		pids[i] = str(c.pid); by_pid[pids[i]] = true
		realms[i] = int(c.realm)
		var g: String = str(c.gender)
		g_arr[i] = g
		if g != "": _add_bucket(by_gender, g, i)
		var sid: String = str(c.sect_id)
		var sk: String = str(c.sect_key)
		if sid != "": _add_bucket(by_sect, sid, i)
		if sk != "" and sk != sid: _add_bucket(by_sect, sk, i)
		var rid: String = str(c.region_id)
		if rid != "": _add_bucket(by_reg, rid, i)
		var rcid: int = int(c.region_cid)
		rcids[i] = rcid
		if rcid >= 0: _add_bucket(by_rcid, rcid, i)
	return {
		"cands": candidates, "n": n, "by_ck": by_ck, "by_pid": by_pid, "by_sect": by_sect, "by_trait": by_trait,
		"by_trait_ready": false, "traits_touched": false, "by_reg": by_reg, "by_rcid": by_rcid,
		"by_gender": by_gender, "realms": realms, "rcids": rcids, "pids": pids, "genders": g_arr,
		"seen_stamp": seen_stamp, "stamp": [0],
	}


static func _append_unique_idx(idx: int, stamp_arr: Array, stamp_v: int, out: Array) -> void:
	if int(stamp_arr[idx]) != stamp_v:
		stamp_arr[idx] = stamp_v
		out.append(idx)


## Filters unary candidates for one scenario slot via the narrowest inverted bucket, returning
## matches sorted in exact rotated order `(idx - cand_rot + n) % n`.
static func cast_life_filter_slot_pool(
	cidx: Dictionary, csc: Dictionary, cslot: Dictionary, slot_idx: int,
	cand_rot: int, busy_pids: Dictionary, claimed_skip: Dictionary, enemies_map: Dictionary
) -> Array:
	var cands: Array = cidx["cands"] as Array
	var n: int = int(cidx["n"])
	var realms: PackedInt32Array = cidx["realms"] as PackedInt32Array
	var pids: PackedStringArray = cidx["pids"] as PackedStringArray
	var genders: PackedStringArray = cidx["genders"] as PackedStringArray
	var rmin: int = int(cslot["realm_min"])
	var rmax: int = int(cslot["realm_max"])
	var req_g: String = str(cslot["gender"])
	var ck_set: Dictionary = cslot["ck_set"] as Dictionary
	var has_ck: bool = not ck_set.is_empty()
	var sect_set: Dictionary = cslot["sect_set"] as Dictionary
	var has_sect: bool = not sect_set.is_empty()
	var traits_any: PackedStringArray = cslot["traits_any"] as PackedStringArray
	var has_tr: bool = not traits_any.is_empty()
	var check_reg: bool = slot_idx == 0 and bool(csc["has_regions"])
	var reg_ids: Dictionary = csc["reg_ids"] as Dictionary
	var reg_cids: Dictionary = csc["reg_cids"] as Dictionary
	var req_war_unary: bool = bool(cslot["req_war_unary"])
	var has_busy: bool = not busy_pids.is_empty()
	var has_claim: bool = not claimed_skip.is_empty()

	var stamp_box: Array = cidx["stamp"] as Array
	var stamp_v: int = int(stamp_box[0]) + 1
	var stamp_arr: Array = cidx["seen_stamp"] as Array
	if stamp_v >= 0x7fffffff:
		stamp_arr.fill(0); stamp_v = 1
	stamp_box[0] = stamp_v

	var src_idxs: Array = []
	var use_all: bool = false
	if has_ck:
		var by_ck: Dictionary = cidx["by_ck"] as Dictionary
		for ckv in ck_set:
			var ci_v: Variant = by_ck.get(ckv, null)
			if ci_v != null: _append_unique_idx(int(ci_v), stamp_arr, stamp_v, src_idxs)
	elif has_sect:
		var by_sect: Dictionary = cidx["by_sect"] as Dictionary
		for sv in sect_set:
			var bs_v: Variant = by_sect.get(sv, null)
			if bs_v is Array:
				for ci in bs_v as Array: _append_unique_idx(int(ci), stamp_arr, stamp_v, src_idxs)
	elif has_tr:
		var by_trait: Dictionary = _ensure_cand_by_trait(cidx)
		for tk in traits_any:
			var bt_v: Variant = by_trait.get(tk, null)
			if bt_v is Array:
				for ci in bt_v as Array: _append_unique_idx(int(ci), stamp_arr, stamp_v, src_idxs)
	elif check_reg:
		var by_reg: Dictionary = cidx["by_reg"] as Dictionary
		var by_rcid: Dictionary = cidx["by_rcid"] as Dictionary
		for rid_k in reg_ids:
			var br_v: Variant = by_reg.get(rid_k, null)
			if br_v is Array:
				for ci in br_v as Array: _append_unique_idx(int(ci), stamp_arr, stamp_v, src_idxs)
		for rcid_k in reg_cids:
			var brc_v: Variant = by_rcid.get(rcid_k, null)
			if brc_v is Array:
				for ci in brc_v as Array: _append_unique_idx(int(ci), stamp_arr, stamp_v, src_idxs)
	elif req_war_unary:
		var by_sect_w: Dictionary = cidx["by_sect"] as Dictionary
		for esid in enemies_map:
			var bsw_v: Variant = by_sect_w.get(esid, null)
			if bsw_v is Array:
				for ci in bsw_v as Array: _append_unique_idx(int(ci), stamp_arr, stamp_v, src_idxs)
	elif req_g != "":
		var bg_v: Variant = (cidx["by_gender"] as Dictionary).get(req_g, null)
		if bg_v is Array: src_idxs = bg_v as Array
	else:
		use_all = true

	var hits: Array = []
	var n_src: int = n if use_all else src_idxs.size()
	for pos in n_src:
		var ci: int = ((cand_rot + pos) % n) if use_all else int(src_idxs[pos])
		var cpid: String = pids[ci]
		if (has_busy and busy_pids.has(cpid)) or (has_claim and claimed_skip.has(cpid)):
			continue
		var rl: int = realms[ci]
		if rl < rmin or rl > rmax or (req_g != "" and genders[ci] != req_g):
			continue
		var cand: Dictionary = cands[ci] as Dictionary
		if has_sect and not sect_set.has(str(cand.sect_key)) and not sect_set.has(str(cand.sect_id)):
			continue
		if has_tr:
			var cand_tr: Dictionary = cast_life_cand_traits(cand, cidx)
			var ok_tr: bool = false
			for tk in traits_any:
				if cand_tr.has(tk): ok_tr = true; break
			if not ok_tr: continue
		if check_reg and not reg_ids.has(str(cand.region_id)) and not reg_cids.has(int(cand.region_cid)):
			continue
		if req_war_unary:
			var csid: String = str(cand.sect_id)
			if csid == "" or not enemies_map.has(csid): continue
		hits.append(ci)

	var nh: int = hits.size()
	if nh == 0:
		return []
	if not use_all and nh > 1:
		var ranked: Array = []
		ranked.resize(nh)
		for i in nh:
			var rk: int = int(hits[i]) - cand_rot
			ranked[i] = rk + n if rk < 0 else rk
		ranked.sort()
		var out_sorted: Array = []
		out_sorted.resize(nh)
		for i in nh:
			out_sorted[i] = cands[(int(ranked[i]) + cand_rot) % n]
		return out_sorted
	var out: Array = []
	out.resize(nh)
	for i in nh:
		out[i] = cands[int(hits[i])]
	return out


# --- 3. TieTick: zero-alloc hook_dirty filtering & bucketed rolling 1/k slice ---------------------

static func _is_hook_rec(rec: Dictionary) -> bool:
	var pin_v: Variant = rec.get("pin", null)
	return pin_v is Dictionary and ((pin_v as Dictionary).has("su_do") or (pin_v as Dictionary).has("dao_lu"))


## Builds `todo` for `TieTick.hook_pass` without calling `db.hook_ties_of(spid)` or copying
## `_tie_hook.values()` on incremental ticks. Iterates `tie_ix[spid]` directly so each `rid`
## also registers its partner and rolling-slice bucket in the same pass.
static func tie_hook_pass_prepare(
	db: WorldDB, season: int, full: bool, meta: Dictionary, k: int, marked: Array
) -> Array:
	if not db.is_tie_index_ready():
		db.hook_ties()
	var tie_ix: Dictionary = db.tie_index_view()
	var ties_tbl: Dictionary = db.table_view("ties")
	var people_tbl: Dictionary = db.table_view("people")
	var holders: Dictionary = meta.get("holders", {}) as Dictionary
	var todo := {}
	var inc_mode: bool = not full and bool(meta.get("inc", false))

	var db_id: int = db.get_instance_id()
	var st: Dictionary = _live_entry(_tie_slice_by_db, db_id, db)
	var need_rebuild: bool = (
		not inc_mode or st.is_empty() or int(st.get("k", -1)) != k
		or not is_same(st.get("tie_ix_ref"), tie_ix) or not is_same(st.get("ties_tbl_ref"), ties_tbl)
	)
	if need_rebuild:
		var raw_hooks: Array = db.hook_ties()
		var buckets: Array = []
		buckets.resize(k)
		for bi in k:
			var arr_b: Array[String] = []
			buckets[bi] = arr_b
		var rid_to_slice := {}
		var bi_next: int = 0
		for rec_v in raw_hooks:
			var rec: Dictionary = rec_v as Dictionary
			var rid: String = str(rec.get("id", ""))
			if rid != "":
				var sl: int = bi_next % k
				(buckets[sl] as Array[String]).append(rid)
				rid_to_slice[rid] = sl
				bi_next += 1
			if not inc_mode:
				todo[str(rec.a)] = true
				todo[str(rec.b)] = true
		if not inc_mode:
			for pid_h in holders:
				todo[str(pid_h)] = true
			meta["inc"] = true
		st = {
			"obj_ref": weakref(db), "tie_ix_ref": tie_ix, "ties_tbl_ref": ties_tbl, "k": k,
			"buckets": buckets, "rid_to_slice": rid_to_slice, "next_i": bi_next,
			"p_realm": {}, "p_sudo_sig": {}, "p_had_dl": {}, "p_had_rows": {},
		}
		_prune_weak_cache(_tie_slice_by_db, _MAX_DB_ENTRIES)
		_tie_slice_by_db[db_id] = st
	if inc_mode:
		var buckets: Array = st["buckets"] as Array
		var rid_to_slice: Dictionary = st["rid_to_slice"] as Dictionary
		var next_i: int = int(st["next_i"])
		var p_realm_c: Dictionary = st["p_realm"] as Dictionary
		var p_sudo_c: Dictionary = st["p_sudo_sig"] as Dictionary
		var p_dl_c: Dictionary = st["p_had_dl"] as Dictionary
		var p_rows_c: Dictionary = st["p_had_rows"] as Dictionary
		for pid in marked:
			var spid: String = str(pid)
			var pv_m: Variant = people_tbl.get(spid, null)
			var p_alive: bool = pv_m is Dictionary and bool((pv_m as Dictionary).get("alive", false))
			var cur_rl: int = int((pv_m as Dictionary).get("realm_index", 0)) if p_alive else -1
			var has_rows_now: bool = p_alive and (pv_m as Dictionary).has("tie_rows")
			var bkt_v: Variant = tie_ix.get(spid, null)
			var has_hook: bool = false
			var has_dl: bool = false
			var sudo_cnt: int = 0
			var new_hook_added: bool = false
			var dl_partners: Array[String] = []
			var sd_partners: Array[String] = []
			if bkt_v is Dictionary and not (bkt_v as Dictionary).is_empty():
				for rid in bkt_v as Dictionary:
					var rec_v: Variant = ties_tbl.get(rid, null)
					if not (rec_v is Dictionary):
						continue
					var rec: Dictionary = rec_v as Dictionary
					var pin_v: Variant = rec.get("pin", null)
					if not (pin_v is Dictionary):
						continue
					var pin_d: Dictionary = pin_v as Dictionary
					var is_dl: bool = pin_d.has("dao_lu")
					var is_sd: bool = pin_d.has("su_do")
					if not is_dl and not is_sd:
						continue
					has_hook = true
					var rids: String = str(rid)
					if not rid_to_slice.has(rids):
						var sl_new: int = next_i % k
						(buckets[sl_new] as Array[String]).append(rids)
						rid_to_slice[rids] = sl_new
						next_i += 1
						new_hook_added = true
					var ra: String = str(rec.a)
					var oid: String = str(rec.b) if ra == spid else ra
					if is_dl:
						has_dl = true
						dl_partners.append(oid)
					if is_sd:
						sudo_cnt += 1
						sd_partners.append(oid)
			# Location-only travel marks do NOT affect `su_do` hooks; skip when alive/realm/hook-set/tie_rows unchanged.
			var prev_rl_v: Variant = p_realm_c.get(spid, null)
			var state_same: bool = (
				p_alive and prev_rl_v != null and int(prev_rl_v) == cur_rl
				and not new_hook_added and bool(p_dl_c.get(spid, false)) == has_dl
				and int(p_sudo_c.get(spid, -1)) == sudo_cnt
				and bool(p_rows_c.get(spid, false)) == has_rows_now
				and (holders.has(spid) == has_rows_now)
			)
			if p_alive:
				p_realm_c[spid] = cur_rl; p_sudo_c[spid] = sudo_cnt
				p_dl_c[spid] = has_dl; p_rows_c[spid] = has_rows_now
			else:
				p_realm_c.erase(spid); p_sudo_c.erase(spid); p_dl_c.erase(spid); p_rows_c.erase(spid)
			if state_same and not has_dl:
				continue
			if state_same:
				for dpid in dl_partners:
					todo[dpid] = true
				todo[spid] = true
				continue
			for dpid in dl_partners:
				todo[dpid] = true
			for sp_o in sd_partners:
				todo[sp_o] = true
			if has_hook or holders.has(spid) or has_rows_now or (pv_m is Dictionary and (pv_m as Dictionary).has("tie_rows")):
				todo[spid] = true
		st["next_i"] = next_i
		var bucket: Array[String] = buckets[posmod(season, k)] as Array[String]
		var bi: int = 0
		while bi < bucket.size():
			var rid_s: String = bucket[bi]
			var rec_v: Variant = ties_tbl.get(rid_s, null)
			if rec_v is Dictionary and _is_hook_rec(rec_v as Dictionary):
				var rec: Dictionary = rec_v as Dictionary
				todo[str(rec.a)] = true
				todo[str(rec.b)] = true
				bi += 1
			else:
				rid_to_slice.erase(rid_s)
				var last_i: int = bucket.size() - 1
				if bi != last_i: bucket[bi] = bucket[last_i]
				bucket.resize(last_i)

	return [todo, tie_ix, ties_tbl, people_tbl]


# --- 4. EventEngine: incremental `met_att` tracking & sorted exclusion ----------------------------

## Marks cached `EventEngine` `met_att` state dirty for [param db_id] (e.g. after a player choice).
static func mark_event_met_att_dirty(db_id: int) -> void:
	var ev: Variant = _ev_met_by_db.get(db_id, null)
	if ev is Dictionary:
		(ev as Dictionary)["dirty"] = true


## Fetches or initializes the incremental `met_att` tracker for [param db].
static func event_met_att_state(db: WorldDB, ppl_tbl: Dictionary) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var st: Dictionary = _live_entry(_ev_met_by_db, db_id, db)
	if st.is_empty() or not is_same(st.get("tbl_ref"), ppl_tbl):
		st = {"obj_ref": weakref(db), "tbl_ref": ppl_tbl, "met_att_pids": {}, "last_met_list": [], "dirty": true, "synced": false}
		_prune_weak_cache(_ev_met_by_db, _MAX_DB_ENTRIES)
		_ev_met_by_db[db_id] = st
	return st


## Returns a copy of [param sorted_src] with [param exclude_list] removed via binary search.
static func exclude_sorted_pids(sorted_src: Array[String], exclude_list: Array[String]) -> Array[String]:
	if exclude_list.is_empty():
		return sorted_src
	var out: Array[String] = sorted_src.duplicate()
	for pid in exclude_list:
		var lo: int = 0
		var hi: int = out.size() - 1
		while lo <= hi:
			var mid: int = (lo + hi) >> 1
			var cur: String = out[mid]
			if cur == pid:
				out.remove_at(mid); break
			elif cur < pid:
				lo = mid + 1
			else:
				hi = mid - 1
	return out


## Populates `met_att_recs`, `extra_must`, and `other_pool` for `EventEngine.run_npc_season`.
## Only enables `skip_full` in observer mode (`pl_id_chk == ""` and `not has_met`) so mortal-play
## attitude/`met_player` ripples always match full-scan save/reload parity.
static func event_prepare_met_att(
	db: WorldDB, ppl_tbl: Dictionary, c_pids: Array[String], o_pids: Array[String],
	exact_dead_synced: bool, idx_people_total: int, pl_id_chk: String,
	met_list_arr: Array, met_set: Dictionary
) -> Array:
	var has_met: bool = not met_set.is_empty()
	var met_att_recs: Array = []
	var extra_must: Array[String] = []
	var other_filtered: Array[String] = []
	var filtering_other: bool = false
	var ma_st: Dictionary = event_met_att_state(db, ppl_tbl)
	var ma_pids: Dictionary = ma_st["met_att_pids"] as Dictionary
	var skip_full: bool = (
		exact_dead_synced and idx_people_total > 256 and bool(ma_st["synced"])
		and not bool(ma_st["dirty"]) and (ma_st["last_met_list"] as Array) == met_list_arr
		and pl_id_chk == "" and not has_met
	)
	if pl_id_chk != "":
		var pl_chk: Dictionary = db.peek_record("people", pl_id_chk)
		if not pl_chk.is_empty() and pl_chk.get("alive", false) and not pl_chk.get("is_beast", false) and (pl_chk.get("attitude") or pl_chk.get("met_player")):
			met_att_recs.append(pl_chk)
	if skip_full:
		if ma_pids.is_empty() and not has_met:
			return [met_att_recs, extra_must, o_pids]
		if not ma_pids.is_empty() or has_met:
			var seen_ex := {}
			var drop_ma: Array = []
			for mp_k in ma_pids:
				var mps: String = str(mp_k)
				var pv: Variant = ppl_tbl.get(mps, null)
				if not (pv is Dictionary) or not (pv as Dictionary)["alive"]:
					drop_ma.append(mp_k); continue
				var pd: Dictionary = pv as Dictionary
				if pd.get("attitude") or pd.get("met_player"):
					if mps != pl_id_chk and not pd.get("is_beast"):
						met_att_recs.append(pd)
					if not pd.get("is_player") and not pd.get("is_beast"):
						var ck_m: Variant = pd.get("cast_key")
						if (ck_m == null or ck_m == "") and not seen_ex.has(mps):
							seen_ex[mps] = true; extra_must.append(mps)
				else:
					drop_ma.append(mp_k)
			for dk_m in drop_ma: ma_pids.erase(dk_m)
			for ms_k in met_set:
				var mss: String = str(ms_k)
				if seen_ex.has(mss): continue
				var pv2: Variant = ppl_tbl.get(mss, null)
				if not (pv2 is Dictionary) or not (pv2 as Dictionary)["alive"] or (pv2 as Dictionary).get("is_beast") or (pv2 as Dictionary).get("is_player"):
					continue
				var pd2: Dictionary = pv2 as Dictionary
				if pd2.get("attitude") or pd2.get("met_player"):
					ma_pids[mss] = true; met_att_recs.append(pd2)
				var ck_m2: Variant = pd2.get("cast_key")
				if ck_m2 == null or ck_m2 == "":
					seen_ex[mss] = true; extra_must.append(mss)
			if not extra_must.is_empty():
				filtering_other = true
				other_filtered = exclude_sorted_pids(o_pids, extra_must)
	else:
		ma_pids.clear()
		var w_c: int = 0
		var n_c: int = c_pids.size()
		for i in n_c:
			var pid: String = c_pids[i]
			var p: Dictionary = ppl_tbl[pid]
			if p["alive"] and not bool(p.get("is_player", false)):
				if w_c != i: c_pids[w_c] = pid
				w_c += 1
				if p.get("attitude") or p.get("met_player"):
					met_att_recs.append(p); ma_pids[pid] = true
		if w_c != n_c: c_pids.resize(w_c)
		var w_o: int = 0
		var n_o_raw: int = o_pids.size()
		for i in n_o_raw:
			var pid: String = o_pids[i]
			var p: Dictionary = ppl_tbl[pid]
			if p["alive"] and not bool(p.get("is_player", false)):
				if w_o != i: o_pids[w_o] = pid
				var met_or_att: bool = true if (p.get("attitude") or p.get("met_player")) else false
				if met_or_att:
					met_att_recs.append(p); ma_pids[pid] = true
				if met_or_att or (has_met and met_set.has(pid)):
					if not filtering_other:
						filtering_other = true; other_filtered = o_pids.slice(0, w_o)
					extra_must.append(pid)
				elif filtering_other:
					other_filtered.append(pid)
				w_o += 1
		if w_o != n_o_raw: o_pids.resize(w_o)
		ma_st["synced"] = true
		ma_st["dirty"] = false
		ma_st["last_met_list"] = met_list_arr.duplicate()
	return [met_att_recs, extra_must, other_filtered if filtering_other else o_pids]


# --- 5. S8.3 Agency: versioned Elo buffer, marshaled pull arrays & travel masks -------------------

## Returns a slot-indexed Elo buffer populated strictly for `trig_asl`/`trig_bsl` entries (zero
## 5,000-slot `.fill(NAN)`): resets only previously-touched slots to `NAN` and refreshes each
## triggered slot once per call so results stay 100% bit-identical even if tests mutate ratings directly.
static func coloc_fill_elo_slots(
	db: WorldDB, r_svc: RatingService, r_tbl: Dictionary, slot_recs: Array,
	_slot_ids: PackedStringArray, trig_asl: PackedInt32Array, trig_bsl: PackedInt32Array, n_trig: int
) -> PackedFloat64Array:
	var n_sl: int = slot_recs.size()
	var db_id: int = db.get_instance_id()
	var st: Dictionary = _live_entry(_elo_by_db, db_id, db)
	var buf: PackedFloat64Array
	var touched: PackedInt32Array
	if st.is_empty():
		buf = PackedFloat64Array()
		buf.resize(n_sl)
		buf.fill(NAN)
		touched = PackedInt32Array()
		st = {"obj_ref": weakref(db), "buf": buf, "touched": touched}
		_prune_weak_cache(_elo_by_db, _MAX_DB_ENTRIES)
		_elo_by_db[db_id] = st
	else:
		buf = st["buf"] as PackedFloat64Array
		touched = st["touched"] as PackedInt32Array

	st["buf"] = PackedFloat64Array()
	st["touched"] = PackedInt32Array()
	var old_n: int = buf.size()
	if old_n != n_sl:
		buf.resize(n_sl)
		if n_sl > old_n:
			for i in range(old_n, n_sl):
				buf[i] = NAN
	for tsl in touched:
		if tsl >= 0 and tsl < n_sl:
			buf[tsl] = NAN
	touched.resize(0)

	for ti in n_trig:
		var sa: int = trig_asl[ti]
		if sa >= 0 and sa < n_sl and is_nan(buf[sa]):
			buf[sa] = r_svc._peek_world_fight_rating(slot_recs[sa] as Dictionary, r_tbl)
			touched.append(sa)
		var sb: int = trig_bsl[ti]
		if sb >= 0 and sb < n_sl and is_nan(buf[sb]):
			buf[sb] = r_svc._peek_world_fight_rating(slot_recs[sb] as Dictionary, r_tbl)
			touched.append(sb)
	st["buf"] = buf
	st["touched"] = touched
	return buf


static func _dict_keys_eq(cur: Dictionary, cached: Variant) -> bool:
	if not (cached is Dictionary) or cur.size() != (cached as Dictionary).size():
		return false
	var cd: Dictionary = cached as Dictionary
	for k in cur:
		if not cd.has(k):
			return false
	return true


static func _dicts_eq_shallow(cur: Dictionary, cached: Variant) -> bool:
	if not (cached is Dictionary) or cur.size() != (cached as Dictionary).size():
		return false
	var cd: Dictionary = cached as Dictionary
	for k in cur:
		if not cd.has(k) or cd[k] != cur[k]:
			return false
	return true


static func _wf_eq(cur: Dictionary, cached: Variant) -> bool:
	if not (cached is Dictionary) or cur.size() != (cached as Dictionary).size():
		return false
	var cd: Dictionary = cached as Dictionary
	for k in cur:
		if not cd.has(k) or (cd[k] as Array) != (cur[k] as Array):
			return false
	return true


static func _entries_match_cached(entries: Array, cached: Variant, ref_key: String, include_fs: bool, default_fs: int) -> bool:
	if not (cached is Array):
		return false
	var ca: Array = cached as Array
	var n: int = entries.size()
	if ca.size() != n:
		return false
	for i in n:
		var ev: Variant = entries[i]
		var cv: Variant = ca[i]
		if not (ev is Dictionary):
			if cv != null: return false
			continue
		if not (cv is Array): return false
		var ed: Dictionary = ev as Dictionary
		var c: Array = cv as Array
		if str(ed.get("place_id", "")) != str(c[0]) or str(ed.get("region_id", "")) != str(c[1]):
			return false
		if ref_key != "" and str(ed.get(ref_key, "")) != str(c[2]):
			return false
		if include_fs and int(ed.get("fire_season", default_fs)) != int(c[3]):
			return false
	return true


static func _entries_sig(entries: Array, ref_key: String, include_fs: bool, default_fs: int) -> Array:
	var n: int = entries.size()
	var sig: Array = []
	sig.resize(n)
	for i in n:
		var ev: Variant = entries[i]
		if not (ev is Dictionary):
			sig[i] = null; continue
		var ed: Dictionary = ev as Dictionary
		var pid: String = str(ed.get("place_id", ""))
		var rid: String = str(ed.get("region_id", ""))
		if include_fs:
			sig[i] = [pid, rid, str(ed.get(ref_key, "")), int(ed.get("fire_season", default_fs))]
		elif ref_key != "":
			sig[i] = [pid, rid, str(ed.get(ref_key, ""))]
		else:
			sig[i] = [pid, rid]
	return sig


static func _pack_entries_fast(
	entries: Array, place_to_idx: Dictionary, reg_to_idx: Dictionary, place_region: Dictionary,
	ref_key: String, include_fs: bool, default_fs: int
) -> Array:
	var n: int = entries.size()
	if n == 0:
		return [PackedInt32Array(), PackedInt32Array(), PackedStringArray(), PackedInt32Array()]
	var pidxs := PackedInt32Array(); var ridxs := PackedInt32Array()
	var ref_ids := PackedStringArray(); var fire_seasons := PackedInt32Array()
	pidxs.resize(n); ridxs.resize(n)
	if ref_key != "": ref_ids.resize(n)
	if include_fs: fire_seasons.resize(n)
	var k: int = 0
	for raw_e in entries:
		if not (raw_e is Dictionary): continue
		var ed: Dictionary = raw_e as Dictionary
		var pid: String = str(ed.get("place_id", ""))
		if pid == "": continue
		var mi_v: Variant = place_to_idx.get(pid, null)
		if mi_v == null: continue
		var rid_s: String = str(ed.get("region_id", place_region.get(pid, "")))
		var ri_v: Variant = reg_to_idx.get(rid_s, null) if rid_s != "" else null
		pidxs[k] = int(mi_v); ridxs[k] = int(ri_v) if ri_v != null else -1
		if ref_key != "": ref_ids[k] = str(ed.get(ref_key, ""))
		if include_fs: fire_seasons[k] = int(ed.get("fire_season", default_fs))
		k += 1
	if k != n:
		pidxs.resize(k); ridxs.resize(k)
		if ref_key != "": ref_ids.resize(k)
		if include_fs: fire_seasons.resize(k)
	return [pidxs, ridxs, ref_ids, fire_seasons]


static func _fill_flag_mask(buf: PackedByteArray, dicts: Array, bits: Array, idx_map: Dictionary) -> void:
	buf.fill(0)
	for di in dicts.size():
		var d: Dictionary = dicts[di] as Dictionary
		var bit: int = int(bits[di])
		if not d.is_empty():
			for k in d:
				var idx_v: Variant = idx_map.get(k)
				if idx_v != null: buf[int(idx_v)] |= bit


## Caches marshaled pull-flag arrays, `sect_hq_pidx`, `sect_places_pidx`, `wf_*`, and
## `sr_pr`/`auc_pr`/`trn_pr`/`rel_pr`/`hub_pr` across unchanged snapshots.
static func agency_cached_pull_arrays(
	db: WorldDB, place_to_idx: Dictionary, sid_to_idx: Dictionary, reg_to_idx: Dictionary,
	n_places: int, n_sects: int, n_regs: int, snap: Dictionary, sf: Dictionary, abs_season: int
) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var p_ver: int = db.places_version()
	var st: Dictionary = _live_entry(_ag_pull_by_db, db_id, db)
	if (
		st.is_empty() or int(st.get("n_places", -1)) != n_places or int(st.get("n_sects", -1)) != n_sects
		or int(st.get("n_regs", -1)) != n_regs or int(st.get("p_ver", -1)) != p_ver
		or not is_same(st.get("p2i_ref"), place_to_idx) or not is_same(st.get("s2i_ref"), sid_to_idx)
		or not is_same(st.get("r2i_ref"), reg_to_idx)
	):
		var ppf := PackedByteArray(); ppf.resize(n_places)
		var rpf := PackedByteArray(); rpf.resize(n_regs)
		var swf := PackedByteArray(); swf.resize(n_sects)
		st = {
			"obj_ref": weakref(db), "n_places": n_places, "n_sects": n_sects, "n_regs": n_regs,
			"p_ver": p_ver, "p2i_ref": place_to_idx, "s2i_ref": sid_to_idx, "r2i_ref": reg_to_idx,
			"place_pull_flags": ppf, "reg_pull_flags": rpf, "sect_has_war_front": swf,
			"pf_sig": null, "rf_sig": null, "wf_sig": null, "hq_sig": null, "sp_sig": null,
			"sr_sig": null, "auc_sig": null, "trn_sig": null, "rel_sig": null, "hub_sig": null,
		}
		_prune_weak_cache(_ag_pull_by_db, _MAX_DB_ENTRIES)
		_ag_pull_by_db[db_id] = st

	var place_region: Dictionary = sf["place_region"] as Dictionary
	var pf_dicts: Array = [sf["auc_place_set"], sf["sr_place_set"], sf["relic_place_set"], sf["crisis_place_set"], sf["war_place_set"]]
	var pf_c: Variant = st["pf_sig"]
	var pf_same: bool = pf_c is Array
	if pf_same:
		var pfa: Array = pf_c as Array
		for i in 5:
			if not _dict_keys_eq(pf_dicts[i] as Dictionary, pfa[i]):
				pf_same = false; break
	if not pf_same:
		var ppf_b: PackedByteArray = st["place_pull_flags"] as PackedByteArray
		st["place_pull_flags"] = PackedByteArray()
		_fill_flag_mask(ppf_b, pf_dicts, [1, 2, 4, 8, 16], place_to_idx)
		st["place_pull_flags"] = ppf_b
		st["pf_sig"] = [(pf_dicts[0] as Dictionary).duplicate(), (pf_dicts[1] as Dictionary).duplicate(), (pf_dicts[2] as Dictionary).duplicate(), (pf_dicts[3] as Dictionary).duplicate(), (pf_dicts[4] as Dictionary).duplicate()]

	var rf_dicts: Array = [sf["auc_region_set"], sf["sr_region_set"], sf["relic_region_set"], sf["trn_region_set"], sf["crisis_region_set"], sf["war_region_set"], sf["hub_region_set"]]
	var rf_c: Variant = st["rf_sig"]
	var rf_same: bool = rf_c is Array
	if rf_same:
		var rfa: Array = rf_c as Array
		for i in 7:
			if not _dict_keys_eq(rf_dicts[i] as Dictionary, rfa[i]):
				rf_same = false; break
	if not rf_same:
		var rpf_b: PackedByteArray = st["reg_pull_flags"] as PackedByteArray
		st["reg_pull_flags"] = PackedByteArray()
		_fill_flag_mask(rpf_b, rf_dicts, [1, 2, 4, 8, 16, 32, 64], reg_to_idx)
		st["reg_pull_flags"] = rpf_b
		st["rf_sig"] = [(rf_dicts[0] as Dictionary).duplicate(), (rf_dicts[1] as Dictionary).duplicate(), (rf_dicts[2] as Dictionary).duplicate(), (rf_dicts[3] as Dictionary).duplicate(), (rf_dicts[4] as Dictionary).duplicate(), (rf_dicts[5] as Dictionary).duplicate(), (rf_dicts[6] as Dictionary).duplicate()]

	var wf_dict: Dictionary = sf["war_fronts"] as Dictionary
	if not _wf_eq(wf_dict, st["wf_sig"]):
		var swf_b: PackedByteArray = st["sect_has_war_front"] as PackedByteArray
		st["sect_has_war_front"] = PackedByteArray()
		swf_b.fill(0)
		var wf_offsets := PackedInt32Array(); wf_offsets.resize(n_sects + 1)
		var wf_pidx := PackedInt32Array()
		if not wf_dict.is_empty():
			var wf_buckets: Array = []; wf_buckets.resize(n_sects)
			var tot_wf: int = 0
			for sk in wf_dict:
				var si_v: Variant = sid_to_idx.get(sk, null)
				if si_v != null:
					swf_b[int(si_v)] = 1
					var lst: Array = wf_dict[sk] as Array
					wf_buckets[int(si_v)] = lst; tot_wf += lst.size()
			wf_pidx.resize(tot_wf)
			var cw: int = 0
			for si in n_sects:
				wf_offsets[si] = cw
				if wf_buckets[si] is Array:
					for wp in wf_buckets[si] as Array:
						var pi_v: Variant = place_to_idx.get(wp, null)
						if pi_v != null: wf_pidx[cw] = int(pi_v); cw += 1
			wf_offsets[n_sects] = cw
			if cw != tot_wf: wf_pidx.resize(cw)
		else:
			wf_offsets.fill(0)
		var wf_copy: Dictionary = {}
		for sk in wf_dict: wf_copy[sk] = (wf_dict[sk] as Array).duplicate()
		st["sect_has_war_front"] = swf_b; st["wf_offsets"] = wf_offsets
		st["wf_pidx"] = wf_pidx; st["wf_sig"] = wf_copy

	var sect_hq_map: Dictionary = snap.get("_sect_hq", {}) as Dictionary
	if not _dicts_eq_shallow(sect_hq_map, st["hq_sig"]):
		var sect_hq_pidx := PackedInt32Array(); sect_hq_pidx.resize(n_sects); sect_hq_pidx.fill(-1)
		for sk in sect_hq_map:
			var si_v: Variant = sid_to_idx.get(sk, null)
			if si_v != null:
				var pi_v: Variant = place_to_idx.get(sect_hq_map[sk], null)
				if pi_v != null: sect_hq_pidx[int(si_v)] = int(pi_v)
		st["sect_hq_pidx"] = sect_hq_pidx; st["hq_sig"] = sect_hq_map.duplicate()

	var sp_arr: Array = snap.get("_sect_places", []) as Array
	if st["sp_sig"] == null or st["sp_sig"] != sp_arr:
		var sp_pidx := PackedInt32Array(); sp_pidx.resize(sp_arr.size())
		var sp_k: int = 0
		for sp_id in sp_arr:
			var pi_v: Variant = place_to_idx.get(sp_id, null)
			if pi_v != null: sp_pidx[sp_k] = int(pi_v); sp_k += 1
		if sp_k != sp_pidx.size(): sp_pidx.resize(sp_k)
		st["sect_places_pidx"] = sp_pidx; st["sp_sig"] = sp_arr.duplicate()

	for spec in [
		["sr", "secret_realms", "cycle_id", false, 0],
		["auc", "auction_venues", "auction_id", true, abs_season],
		["trn", "tournaments", "cycle_id", false, 0],
		["rel", "unclaimed_relics", "item_id", false, 0],
		["hub", "scripted_hubs", "", false, 0],
	]:
		var pref: String = str(spec[0])
		var arr: Array = snap.get(str(spec[1]), []) as Array
		var rkey: String = str(spec[2])
		var inc_fs: bool = bool(spec[3])
		var def_fs: int = int(spec[4])
		var sig_k: String = pref + "_sig"
		if not _entries_match_cached(arr, st[sig_k], rkey, inc_fs, def_fs):
			st[pref + "_pr"] = _pack_entries_fast(arr, place_to_idx, reg_to_idx, place_region, rkey, inc_fs, def_fs)
			st[sig_k] = _entries_sig(arr, rkey, inc_fs, def_fs)
	return st


## Caches `vsets` plus `sr_mask`, `auc_mask`, and `war_mask` for `NpcTravelResolver`.
static func travel_cached_vsets_and_masks(db: WorldDB, snap: Dictionary) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var s2_p2i: Dictionary = db.s2_place_to_idx_view()
	var n_s2_places: int = s2_p2i.size()
	var p_ver: int = db.places_version()

	var has_sr_snap: bool = snap.has("secret_realms") and snap["secret_realms"] is Array
	var sr_arr: Array = snap["secret_realms"] as Array if has_sr_snap else []
	var has_auc_snap: bool = snap.has("auction_venues") and snap["auction_venues"] is Array
	var auc_arr: Array = snap["auction_venues"] as Array if has_auc_snap else []
	var wf_dict_t: Dictionary = snap["war_fronts"] as Dictionary if (snap.has("war_fronts") and snap["war_fronts"] is Dictionary) else {}
	var w_wars_v: Variant = db.table_view("world").get(SectPolitics.WARS, null)
	var wars_arr: Array = (w_wars_v as Dictionary)["wars"] as Array if (w_wars_v is Dictionary and (w_wars_v as Dictionary).get("wars", null) is Array) else []
	var sects_tbl: Dictionary = db.table_view("sects")
	var has_war_places: bool = snap.has("_war_place_set") and snap["_war_place_set"] is Dictionary
	var war_place_set: Dictionary = snap["_war_place_set"] as Dictionary if has_war_places else {}

	var st: Dictionary = _live_entry(_tr_vsets_by_db, db_id, db)
	var cache_hit: bool = (
		not st.is_empty() and int(st.get("n_s2_places", -1)) == n_s2_places and int(st.get("p_ver", -1)) == p_ver
		and is_same(st.get("s2_p2i_ref"), s2_p2i) and bool(st.get("has_sr_snap", false)) == has_sr_snap
		and bool(st.get("has_auc_snap", false)) == has_auc_snap and bool(st.get("has_war_places", false)) == has_war_places
		and _dict_keys_eq(wf_dict_t, st.get("wf_keys_d")) and _dict_keys_eq(war_place_set, st.get("wp_d"))
	)
	if cache_hit:
		var sr_c: Array = st["sr_sig"] as Array
		if sr_c.size() != sr_arr.size(): cache_hit = false
		else:
			for i in sr_arr.size():
				var d: Variant = sr_arr[i]; var c: Variant = sr_c[i]
				if (d is Dictionary) != (c is Array): cache_hit = false; break
				if d is Dictionary:
					var dd: Dictionary = d as Dictionary; var ca: Array = c as Array
					if str(dd.get("cycle_id", "")) != str(ca[0]) or str(dd.get("id", "")) != str(ca[1]) or str(dd.get("place_id", "")) != str(ca[2]): cache_hit = false; break
	if cache_hit:
		var auc_c: Array = st["auc_sig"] as Array
		if auc_c.size() != auc_arr.size(): cache_hit = false
		else:
			for i in auc_arr.size():
				var d: Variant = auc_arr[i]; var c: Variant = auc_c[i]
				if (d is Dictionary) != (c is Array): cache_hit = false; break
				if d is Dictionary:
					var dd: Dictionary = d as Dictionary; var ca: Array = c as Array
					if str(dd.get("place_id", "")) != str(ca[0]) or str(dd.get("status", "open")) != str(ca[1]) or str(dd.get("auction_id", dd.get("id", ""))) != str(ca[2]): cache_hit = false; break
	if cache_hit:
		var wc: Array = st["wars_sig"] as Array
		var wi_chk: int = 0
		for raw_w in wars_arr:
			if raw_w is Dictionary:
				if wi_chk >= wc.size(): cache_hit = false; break
				var w: Dictionary = raw_w as Dictionary; var ca: Array = wc[wi_chk] as Array
				if str(w.get("id", w.get("war_id", ""))) != str(ca[0]) or str(w.get("a", "")) != str(ca[1]) or str(w.get("d", "")) != str(ca[2]): cache_hit = false; break
				wi_chk += 1
		if wi_chk != wc.size(): cache_hit = false
	if cache_hit:
		var sw_d: Dictionary = st["sect_war_d"] as Dictionary
		var sw_cnt: int = 0
		for raw_sid in sects_tbl:
			var sv: Variant = sects_tbl[raw_sid]
			if sv is Dictionary and (sv as Dictionary).get("wars", null) is Array and not ((sv as Dictionary)["wars"] as Array).is_empty():
				if not sw_d.has(str(raw_sid)): cache_hit = false; break
				sw_cnt += 1
		if sw_cnt != sw_d.size(): cache_hit = false
	if cache_hit:
		return st

	var sr_sig: Array = []
	sr_sig.resize(sr_arr.size())
	for i in sr_arr.size():
		if sr_arr[i] is Dictionary:
			var d: Dictionary = sr_arr[i] as Dictionary
			sr_sig[i] = [str(d.get("cycle_id", "")), str(d.get("id", "")), str(d.get("place_id", ""))]
	var auc_sig: Array = []
	auc_sig.resize(auc_arr.size())
	for i in auc_arr.size():
		if auc_arr[i] is Dictionary:
			var d: Dictionary = auc_arr[i] as Dictionary
			auc_sig[i] = [str(d.get("place_id", "")), str(d.get("status", "open")), str(d.get("auction_id", d.get("id", "")))]
	var wars_sig: Array = []
	for raw_w in wars_arr:
		if raw_w is Dictionary:
			var w: Dictionary = raw_w as Dictionary
			wars_sig.append([str(w.get("id", w.get("war_id", ""))), str(w.get("a", "")), str(w.get("d", ""))])
	var sect_war_d: Dictionary = {}
	for raw_sid in sects_tbl:
		var sv: Variant = sects_tbl[raw_sid]
		if sv is Dictionary and (sv as Dictionary).get("wars", null) is Array and not ((sv as Dictionary)["wars"] as Array).is_empty():
			sect_war_d[str(raw_sid)] = true

	var sr_ref_set := {}; var sr_place_set := {}
	for entry_v in sr_sig:
		if entry_v is Array:
			var e: Array = entry_v as Array
			if str(e[0]) != "": sr_ref_set[str(e[0])] = true
			if str(e[1]) != "": sr_ref_set[str(e[1])] = true
			if str(e[2]) != "": sr_place_set[str(e[2])] = true
	var auc_open_ref_set := {}; var auc_place_set := {}
	for entry_v in auc_sig:
		if entry_v is Array:
			var e: Array = entry_v as Array
			if str(e[0]) != "": auc_place_set[str(e[0])] = true
			var st_s: String = str(e[1])
			if (st_s == "" or st_s == "announced" or st_s == "open") and str(e[2]) != "":
				auc_open_ref_set[str(e[2])] = true
	var war_ref_set := {}
	for wk in wf_dict_t: war_ref_set[str(wk)] = true
	for entry_v in wars_sig:
		var e: Array = entry_v as Array
		var wid: String = str(e[0]); var aid: String = str(e[1]); var did: String = str(e[2])
		if wid != "": war_ref_set[wid] = true
		if aid != "": war_ref_set[aid] = true
		if did != "": war_ref_set[did] = true
		if aid != "" and did != "":
			war_ref_set["%s|%s" % [aid, did]] = true; war_ref_set["%s|%s" % [did, aid]] = true
	for sid_s in sect_war_d: war_ref_set[sid_s] = true

	var sr_mask := PackedByteArray(); var auc_mask := PackedByteArray(); var war_mask := PackedByteArray()
	if has_sr_snap:
		sr_mask.resize(n_s2_places); _fill_flag_mask(sr_mask, [sr_place_set], [1], s2_p2i)
	if has_auc_snap:
		auc_mask.resize(n_s2_places); _fill_flag_mask(auc_mask, [auc_place_set], [1], s2_p2i)
	if has_war_places:
		war_mask.resize(n_s2_places); _fill_flag_mask(war_mask, [war_place_set], [1], s2_p2i)

	st = {
		"obj_ref": weakref(db), "n_s2_places": n_s2_places, "p_ver": p_ver, "s2_p2i_ref": s2_p2i,
		"has_sr_snap": has_sr_snap, "has_auc_snap": has_auc_snap, "has_war_places": has_war_places,
		"sr_sig": sr_sig, "auc_sig": auc_sig, "wf_keys_d": wf_dict_t.duplicate(), "wars_sig": wars_sig,
		"sect_war_d": sect_war_d, "wp_d": war_place_set.duplicate(), "sr_mask": sr_mask, "auc_mask": auc_mask, "war_mask": war_mask,
		"vsets": {
			"has_sr_snap": has_sr_snap, "sr_ref_set": sr_ref_set, "sr_place_set": sr_place_set,
			"has_auc_snap": has_auc_snap, "auc_open_ref_set": auc_open_ref_set, "auc_place_set": auc_place_set,
			"war_ref_set": war_ref_set, "has_war_places": has_war_places, "war_place_set": war_place_set,
		},
	}
	_prune_weak_cache(_tr_vsets_by_db, _MAX_DB_ENTRIES)
	_tr_vsets_by_db[db_id] = st
	return st


static func _person_intro_has(cache_d: Dictionary, p: Dictionary, pid: String, other: String) -> bool:
	var ll_v: Variant = p.get("life_ledger", null)
	var mem_v: Variant = p.get("memories", null)
	var has_ll: bool = ll_v is Array and not (ll_v as Array).is_empty()
	var has_m: bool = mem_v is Array and not (mem_v as Array).is_empty()
	if not has_ll and not has_m: return false
	var ll_n: int = (ll_v as Array).size() if has_ll else 0
	var ll_h: Variant = (ll_v as Array)[0] if has_ll else null
	var ll_t: Variant = (ll_v as Array)[ll_n - 1] if has_ll else null
	var m_n: int = (mem_v as Array).size() if has_m else 0
	var m_h: Variant = (mem_v as Array)[0] if has_m else null
	var m_t: Variant = (mem_v as Array)[m_n - 1] if has_m else null
	var cv: Variant = cache_d.get(pid, null)
	if cv is Array:
		var e: Array = cv as Array
		if is_same(e[0], ll_v) and int(e[1]) == ll_n and is_same(e[2], ll_t) and is_same(e[3], ll_h) and is_same(e[4], mem_v) and int(e[5]) == m_n and is_same(e[6], m_t) and is_same(e[7], m_h):
			return (e[8] as Dictionary).has(other)
	var partners := {}
	if has_ll:
		for raw_e in ll_v as Array:
			if raw_e is Dictionary:
				var oid: String = str((raw_e as Dictionary).get("other_id", "")).strip_edges()
				if oid != "": partners[oid] = true
	if has_m:
		for raw_m in mem_v as Array:
			if raw_m is Dictionary:
				var mp_v: Variant = (raw_m as Dictionary).get("params", null)
				if mp_v is Dictionary:
					var ck_m: String = NpcMemories._memory_counterpart_key(mp_v as Dictionary)
					if ck_m != "": partners[ck_m] = true
	if cache_d.size() >= 2048: cache_d.clear()
	cache_d[pid] = [ll_v, ll_n, ll_t, ll_h, mem_v, m_n, m_t, m_h, partners]
	return partners.has(other)


## Cached O(1) counterpart check for `Ties._pair_introduced_in_ledger_or_memories`.
static func pair_introduced_in_ledger_or_memories(db: WorldDB, aid: String, bid: String) -> bool:
	if db == null or aid == "" or bid == "": return false
	var ppl_tbl: Dictionary = db.table_view("people")
	var pa_v: Variant = ppl_tbl.get(aid, null)
	var pb_v: Variant = ppl_tbl.get(bid, null)
	var db_id: int = db.get_instance_id()
	var st: Dictionary = _live_entry(_intro_partners_by_db, db_id, db)
	if st.is_empty():
		st = {"obj_ref": weakref(db), "by_pid": {}}
		_ensure_evictor(); _prune_weak_cache(_intro_partners_by_db, _MAX_DB_ENTRIES)
		_intro_partners_by_db[db_id] = st
	var by_pid: Dictionary = st["by_pid"] as Dictionary
	if pa_v is Dictionary and _person_intro_has(by_pid, pa_v as Dictionary, aid, bid): return true
	return pb_v is Dictionary and _person_intro_has(by_pid, pb_v as Dictionary, bid, aid)
