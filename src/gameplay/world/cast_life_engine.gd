class_name CastLifeEngine
extends RefCounted
## Autonomous living-cast engine (`assets/data/cast_life_events.json`).
##
## Drives three deterministic seasonal subsystems without touching `session.rng`:
## 1. Timed & condition-triggered cast arrivals (canonical `WorldDB` + `BuildGenerator` spawn,
##    pool-refill safeguard, zero money creation so MoneyLedger Formula H `|gap| == 0`).
## 2. Authored multi-stage NPC-to-NPC courtship arcs with a hard player-agency guardrail
##    (`is_player_courting`) and live `SectPolitics` war-state branching.
## 3. Condition-triggered autonomous cast-life scenarios over the curated `featured_cast` roster
##    (expeditions, sect-war deployments, organic relationship milestones, trade/sect ripples).
##
## All persistent tracking lives in `WorldDB` table `"world"`, record id `"w_cast_life"`,
## with cross-engine actor reservation coordination in `world:w_npc_arcs.actor_claims` (`ADR-0017`).
##
## Usage:
## [codeblock]
## var ids: Array = CastLifeEngine.tick_season(db, gd, rng, year, season, news, builds, ratings, player_id)
## [/codeblock]

const _EventStore = preload("res://src/gameplay/events/event_store.gd")

## DataRegistry key for the authored cast-life events file.
const DATA_FILE := "cast_life_events"
## WorldDB `world` table record id persisting scenario history, courtships, and arrivals.
const WORLD_STATE_ID := "w_cast_life"
## Canonical `world:w_npc_arcs.actor_claims` reservation owner for `CastLifeEngine` (`ADR-0017` D5.1).
const CLAIM_OWNER := "cast_life"
## Soft safety ceiling on an NPC's total item count before skipping optional `grant_gear`.
const MAX_NPC_ITEMS := 64
## Default cap on autonomous scenarios fired per season across the continent.
const DEFAULT_MAX_SCENARIOS_PER_SEASON := 4
## Default cap on courtship stage advances per season across the continent.
const DEFAULT_MAX_COURTSHIPS_PER_SEASON := 2
## Minimum player attitude that locks an NPC out of NPC-to-NPC courtship progression.
const PLAYER_COURT_ATTITUDE_THRESHOLD := 35

## Per-WorldDB index cache for large worlds (> 256 people), keyed by `db.get_instance_id()`.
static var _idx_cache: Dictionary = {}
## Precompiled static scenario metadata cache, keyed by `scenarios` Array identity.
static var _sc_meta_src: Array = []
static var _sc_meta_list: Array = []


static func _compile_scenarios_meta(scenarios: Array) -> Array:
	if is_same(_sc_meta_src, scenarios) and _sc_meta_list.size() == scenarios.size():
		return _sc_meta_list
	var out: Array = []
	out.resize(scenarios.size())
	for i in scenarios.size():
		var sc_v: Variant = scenarios[i]
		if not (sc_v is Dictionary):
			out[i] = {}
			continue
		var sc: Dictionary = sc_v as Dictionary
		var sc_regions_raw: Array = _arr(sc, "regions")
		var sc_reg_cids: Dictionary = {}
		var sc_reg_ids: Dictionary = {}
		for rv in sc_regions_raw:
			if typeof(rv) == TYPE_INT or typeof(rv) == TYPE_FLOAT:
				sc_reg_cids[int(rv)] = true
			else:
				var rs: String = str(rv).strip_edges()
				if rs != "":
					sc_reg_ids[rs] = true
					if rs.is_valid_int():
						sc_reg_cids[int(rs)] = true
		var req_war_sc: bool = bool(sc.get("requires_sect_war", false))
		var same_region_sc: bool = bool(sc.get("same_region", false))
		var actor_slots: Array = _arr(sc, "actors")
		var n_slots: int = actor_slots.size()
		var slots_meta: Array = []
		slots_meta.resize(n_slots)
		var ck_slot_indices: PackedInt32Array = PackedInt32Array()
		var any_slot_needs_tie: bool = false
		for s_i in n_slots:
			var slot_v: Variant = actor_slots[s_i]
			if not (slot_v is Dictionary):
				slots_meta[s_i] = {}
				continue
			var slot: Dictionary = slot_v as Dictionary
			var cks_raw: Array = _arr(slot, "cast_keys")
			var cks_list: PackedStringArray = PackedStringArray()
			var cks_set: Dictionary = {}
			for ckv in cks_raw:
				var cks: String = str(ckv)
				if not cks_set.has(cks):
					cks_set[cks] = true
					cks_list.append(cks)
			var has_cks: bool = not cks_list.is_empty()
			if has_cks:
				ck_slot_indices.append(s_i)
			var sects_raw: Array = _arr(slot, "sects")
			var sects_set: Dictionary = {}
			for sv in sects_raw:
				var ss: String = str(sv).strip_edges()
				if ss != "":
					sects_set[ss] = true
			var tr_any_raw: Array = _arr(slot, "traits_any")
			var tr_any_clean: PackedStringArray = PackedStringArray()
			for tv in tr_any_raw:
				var ts: String = str(tv).strip_edges()
				if ts != "":
					tr_any_clean.append(ts)
			var ws_s: String = _str(slot, "war_side").to_lower() if req_war_sc else ""
			var check_war0: bool = req_war_sc and (s_i == 0 or (ws_s != "same" and ws_s != "enemy"))
			var toks: Array = _parse_tie_tokens(slot) if s_i > 0 else []
			var parsed_toks: Array = _compile_tie_tokens(toks) if s_i > 0 else []
			var needs_tie: bool = _tie_tokens_require_existing_tie(toks) if s_i > 0 else false
			if needs_tie:
				any_slot_needs_tie = true
			var use_sect_idx: bool = (bool(slot.get("same_sect", sc.get("same_sect", false))) or ws_s == "same") if s_i > 0 else false
			slots_meta[s_i] = {
				"cks_list": cks_list,
				"cks_set": cks_set,
				"has_cks": has_cks,
				"sects_set": sects_set,
				"has_sects": not sects_set.is_empty(),
				"rmin": int(slot.get("realm_min", 0)),
				"rmax": int(slot.get("realm_max", 99)),
				"req_gender": _str(slot, "gender"),
				"tr_any_clean": tr_any_clean,
				"has_tr_any": not tr_any_clean.is_empty(),
				"check_reg0": s_i == 0 and not sc_regions_raw.is_empty(),
				"check_war0": check_war0,
				"toks": toks,
				"parsed_toks": parsed_toks,
				"needs_tie": needs_tie,
				"use_sect_idx": use_sect_idx,
			}
		out[i] = {
			"sc_reg_cids": sc_reg_cids,
			"sc_reg_ids": sc_reg_ids,
			"req_war": req_war_sc,
			"same_region": same_region_sc,
			"once_flag": bool(sc.get("once_per_pair", false)),
			"slots": slots_meta,
			"ck_slot_indices": ck_slot_indices,
			"any_slot_needs_tie": any_slot_needs_tie,
		}
	_sc_meta_src = scenarios
	_sc_meta_list = out
	return out


## Evicts cached lookup tables for [param db_id].
static func evict_db_cache(db_id: int) -> void:
	_idx_cache.erase(db_id)


## Advances timed cast arrivals, authored NPC courtships, and autonomous featured-cast scenarios
## for ([param year], [param season]). Consumes zero draws from [param _rng] (all rolls are
## derived deterministically from [method RngUtils.stable_hash] / [method RngUtils.keyed_rng]).
## Appends logged WorldDB event ids to [param news] (when non-null) and returns all logged ids.
static func tick_season(
	db: WorldDB,
	gd: GameData,
	_rng: RandomNumberGenerator,
	year: int,
	season: int,
	news: Array = [],
	builds: BuildGenerator = null,
	ratings: Variant = null,
	player_id: String = "",
	data_override: Variant = null
) -> Array:
	if db == null or gd == null:
		return []
	var doc: Dictionary = _resolve_data(gd, data_override)
	if doc.is_empty():
		return []

	var timed_arrivals: Array = _arr(doc, "timed_arrivals")
	var courtship_arcs: Array = _arr(doc, "courtship_arcs")
	var scenarios: Array = _arr(doc, "scenarios")
	if timed_arrivals.is_empty() and courtship_arcs.is_empty() and scenarios.is_empty():
		return []

	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var st: Dictionary = _load_state_live(db)
	var logged_ids: Array = []
	var war_pairs: Array = active_sect_wars(db)
	var ctx := {
		"db": db,
		"gd": gd,
		"builds": builds,
		"ratings": ratings,
		"doc": doc,
		"st": st,
		"idx": _build_indices(db, gd),
		"war_pairs": war_pairs,
		"war_lookup": _build_war_lookup(war_pairs),
		"player_id": player_id if player_id != "" else db.player_id(),
		"year": year,
		"season": season,
		"spy": spy,
		"abs_season": year * spy + season,
		"seed_str": _world_seed(db),
		"logged_ids": logged_ids,
		"news": news,
	}

	var state_dirty: bool = false
	if not timed_arrivals.is_empty() and _tick_arrivals(ctx, timed_arrivals):
		state_dirty = true
	if not courtship_arcs.is_empty() and _tick_courtships(ctx, courtship_arcs):
		state_dirty = true
	if not scenarios.is_empty() and _tick_scenarios(ctx, scenarios):
		state_dirty = true

	if state_dirty:
		db.put("world", st)
	return logged_ids


## Returns a deep copy of the persisted `world:w_cast_life` state record from [param db].
static func state(db: WorldDB) -> Dictionary:
	return _empty_state() if db == null else _load_state(db).duplicate(true)


## Returns true when the player is actively courting, bonded with, or holds a protected romance
## claim on [param npc_id] at [param abs_season]. Blocks all NPC-to-NPC courtship stages.
static func is_player_courting(
	db: WorldDB, _gd: GameData, npc_id: String, player_id: String, protected_flags: Array = [], abs_season: int = 0
) -> bool:
	if db == null or npc_id == "":
		return false
	var prec: Dictionary = db.peek_record("people", npc_id)
	if player_id != "":
		if Ties.has_pin(db, player_id, npc_id, "dao_lu"):
			return true
		if not prec.is_empty() and int(prec.get("attitude", 0)) >= PLAYER_COURT_ATTITUDE_THRESHOLD:
			return true

	var flags_to_check: Array = []
	var seen_flags: Dictionary = {}
	for raw_f in protected_flags:
		_add_unique_str(flags_to_check, seen_flags, str(raw_f).strip_edges())
	var ck: String = _str(prec, "cast_key") if not prec.is_empty() else ""
	if ck != "":
		for auto_f in ["ov_her_%s_bonded" % ck, "story_seed2_%s_dao_lu" % ck, "cl_player_claimed_%s" % ck]:
			_add_unique_str(flags_to_check, seen_flags, auto_f)

	for flag_name in flags_to_check:
		var fn: String = str(flag_name)
		if _EventStore.has_flag(db, "world", fn, abs_season):
			return true
		if player_id != "" and _EventStore.has_flag(db, player_id, fn, abs_season):
			return true
	return false


## Returns deterministically sorted canonical `[sect_id_a, sect_id_b]` pairs (`a < b`) for all
## active sect wars found in `SectPolitics.WARS`, `sects[].wars`, or `sects[].relation == "war"`.
static func active_sect_wars(db: WorldDB) -> Array:
	if db == null:
		return []
	var seen: Dictionary = {}
	var pairs: Array = []

	var wars_rec: Dictionary = db.get_record("world", SectPolitics.WARS)
	if not wars_rec.is_empty():
		for w_v in _arr(wars_rec, "wars"):
			if w_v is Dictionary:
				var wd: Dictionary = w_v as Dictionary
				_record_war_pair(db, seen, pairs, _str(wd, "a"), _str(wd, "d"))

	for s_v in db.all("sects"):
		if not (s_v is Dictionary):
			continue
		var s: Dictionary = s_v as Dictionary
		if str(s.get("status", "active")) != "active":
			continue
		var sid: String = _str(s, "id")
		if sid == "":
			continue
		for opp_v in _arr(s, "wars"):
			_record_war_pair(db, seen, pairs, sid, str(opp_v).strip_edges())
		var rel: Dictionary = _dict(s, "relation")
		for opp_k in rel:
			if str(rel[opp_k]) == "war":
				_record_war_pair(db, seen, pairs, sid, str(opp_k).strip_edges())

	pairs.sort_custom(_cmp_war_pair)
	return pairs


# --- State & Index Helpers ------------------------------------------------------------------------


static func _cmp_war_pair(x: Array, y: Array) -> bool:
	return str(x[0]) < str(y[0]) or (str(x[0]) == str(y[0]) and str(x[1]) < str(y[1]))


static func _empty_state() -> Dictionary:
	return {"id": WORLD_STATE_ID, "scenario_history": {}, "courtships": {}, "arrivals": {}, "arrived_featured": []}


static func _load_state_live(db: WorldDB) -> Dictionary:
	var rec: Dictionary = db.get_record("world", WORLD_STATE_ID)
	if rec.is_empty():
		return _empty_state()
	if not (rec.get("scenario_history") is Dictionary):
		rec["scenario_history"] = {}
	if not (rec.get("courtships") is Dictionary):
		rec["courtships"] = {}
	if not (rec.get("arrivals") is Dictionary):
		rec["arrivals"] = {}
	if not (rec.get("arrived_featured") is Array):
		rec["arrived_featured"] = []
	return rec


static func _load_state(db: WorldDB) -> Dictionary:
	var rec: Dictionary = db.get_record("world", WORLD_STATE_ID)
	if rec.is_empty():
		return _empty_state()
	return {
		"id": WORLD_STATE_ID,
		"scenario_history": _dict(rec, "scenario_history").duplicate(true),
		"courtships": _dict(rec, "courtships").duplicate(true),
		"arrivals": _dict(rec, "arrivals").duplicate(true),
		"arrived_featured": _arr(rec, "arrived_featured").duplicate(true),
	}


static func _resolve_data(gd: GameData, data_override: Variant) -> Dictionary:
	if data_override is Dictionary:
		return data_override as Dictionary
	return gd.cast_life_events() if gd != null else {}


static func _arr(d: Dictionary, key: String) -> Array:
	var v: Variant = d.get(key, null)
	return v as Array if v is Array else []


static func _dict(d: Dictionary, key: String) -> Dictionary:
	var v: Variant = d.get(key, null)
	return v as Dictionary if v is Dictionary else {}


static func _str(d: Dictionary, key: String, fallback: String = "") -> String:
	return str(d.get(key, fallback)).strip_edges()


static func _as_dict_list(v: Variant) -> Array:
	if v is Array:
		return v as Array
	if v is Dictionary and not (v as Dictionary).is_empty():
		return [v]
	return []


static func _pair_key(a: String, b: String) -> String:
	return "%s|%s" % ([a, b] if a < b else [b, a])


static func _add_unique_str(arr: Array, seen: Dictionary, val: String) -> void:
	if val != "" and not seen.has(val):
		seen[val] = true
		arr.append(val)


static func _record_name(db: WorldDB, table: String, id: String) -> String:
	return str(db.peek_record(table, id).get("name", "")) if id != "" else ""


static func _alive_record(db: WorldDB, pid: String) -> Dictionary:
	if pid == "":
		return {}
	var rec: Dictionary = db.peek_record("people", pid)
	return rec if (not rec.is_empty() and bool(rec.get("alive", false))) else {}


static func _world_seed(db: WorldDB) -> String:
	if db != null and db.has_record("world", "w_meta"):
		return str(db.get_record("world", "w_meta").get("seed", ""))
	return ""


static func _build_indices(db: WorldDB, gd: GameData) -> Dictionary:
	var ppl_tbl: Dictionary = db.table_view("people")
	var cur_people: int = ppl_tbl.size()
	var cur_sects: int = db.count("sects")
	var cur_places: int = db.count("places")
	var cur_regions: int = db.count("regions")
	var db_id: int = db.get_instance_id()
	var use_cache: bool = cur_people > 256
	var entry: Dictionary = _idx_cache.get(db_id, {}) if use_cache else {}

	var same_ppl_tbl: bool = use_cache and not entry.is_empty() and is_same(entry.get("ppl_tbl_ref"), ppl_tbl)
	var cast_by_key: Dictionary
	if (
		same_ppl_tbl
		and cur_people >= int(entry.get("n_people", -1))
	):
		cast_by_key = entry["cast_by_key"] as Dictionary
		var prev_n: int = int(entry["n_people"])
		if cur_people > prev_n:
			var s_recs: Array = db.slot_records_view()
			if s_recs.size() == cur_people:
				for i in range(prev_n, cur_people):
					var rec: Dictionary = s_recs[i] as Dictionary
					var ck_v: Variant = rec.get("cast_key", null)
					if ck_v is String and not (ck_v as String).is_empty() and not cast_by_key.has(ck_v):
						cast_by_key[ck_v] = str(rec.get("id", ""))
			else:
				var pkeys: Array = ppl_tbl.keys()
				for i in range(prev_n, cur_people):
					var rec: Dictionary = ppl_tbl[pkeys[i]] as Dictionary
					var ck_v: Variant = rec.get("cast_key", null)
					if ck_v is String and not (ck_v as String).is_empty() and not cast_by_key.has(ck_v):
						cast_by_key[ck_v] = str(rec.get("id", ""))
			entry["n_people"] = cur_people
	else:
		cast_by_key = {}
		for rec_v in ppl_tbl.values():
			var rec: Dictionary = rec_v as Dictionary
			var ck_v: Variant = rec.get("cast_key", null)
			if ck_v is String and not (ck_v as String).is_empty() and not cast_by_key.has(ck_v):
				cast_by_key[ck_v] = str(rec.get("id", ""))
		if use_cache:
			if _idx_cache.size() >= 8 and not _idx_cache.has(db_id):
				_idx_cache.clear()
			entry["ppl_tbl_ref"] = ppl_tbl
			entry["n_people"] = cur_people
			entry["cast_by_key"] = cast_by_key

	var sect_by_key: Dictionary
	var sect_key_by_id: Dictionary
	if same_ppl_tbl and int(entry.get("n_sects", -1)) == cur_sects and entry.has("sect_by_key"):
		sect_by_key = entry["sect_by_key"] as Dictionary
		sect_key_by_id = entry["sect_key_by_id"] as Dictionary
	else:
		sect_by_key = {}
		sect_key_by_id = {}
		for s_v in db.all("sects"):
			var srec: Dictionary = s_v as Dictionary
			var sid: String = str(srec.get("id", ""))
			var sk_v: Variant = srec.get("key", null)
			if sk_v is String and not (sk_v as String).is_empty():
				if not sect_by_key.has(sk_v):
					sect_by_key[sk_v] = sid
				if sid != "":
					sect_key_by_id[sid] = sk_v
		if use_cache:
			entry["n_sects"] = cur_sects
			entry["sect_by_key"] = sect_by_key
			entry["sect_key_by_id"] = sect_key_by_id

	var place_by_cid: Dictionary
	if same_ppl_tbl and int(entry.get("n_places", -1)) == cur_places and entry.has("place_by_cid"):
		place_by_cid = entry["place_by_cid"] as Dictionary
	else:
		place_by_cid = {}
		for p_v in db.all("places"):
			var pd: Dictionary = p_v as Dictionary
			if pd.has("continent_id") and pd["continent_id"] != null:
				var cid: int = int(pd["continent_id"])
				if not place_by_cid.has(cid):
					place_by_cid[cid] = str(pd.get("id", ""))
		if use_cache:
			entry["n_places"] = cur_places
			entry["place_by_cid"] = place_by_cid

	var region_cid_by_id: Dictionary
	if same_ppl_tbl and int(entry.get("n_regions", -1)) == cur_regions and entry.has("region_cid_by_id"):
		region_cid_by_id = entry["region_cid_by_id"] as Dictionary
	else:
		region_cid_by_id = {}
		for r_v in db.all("regions"):
			var rd: Dictionary = r_v as Dictionary
			var rid: String = str(rd.get("id", ""))
			if rid != "" and rd.has("continent_id") and rd["continent_id"] != null:
				region_cid_by_id[rid] = int(rd["continent_id"])
		if use_cache:
			entry["n_regions"] = cur_regions
			entry["region_cid_by_id"] = region_cid_by_id

	if use_cache:
		_idx_cache[db_id] = entry

	var wg: Dictionary = gd.world_gen() if (gd.registry != null and gd.registry.has_file("world_generation")) else {}
	return {
		"cast_by_key": cast_by_key,
		"sect_by_key": sect_by_key,
		"sect_key_by_id": sect_key_by_id,
		"place_by_cid": place_by_cid,
		"region_cid_by_id": region_cid_by_id,
		"authored_ranks": _dict(_dict(wg, "continent"), "authored_rank"),
	}


static func _record_war_pair(db: WorldDB, seen: Dictionary, pairs: Array, sa: String, sb: String) -> void:
	if sa == "" or sb == "" or sa == sb:
		return
	for sid in [sa, sb]:
		var rec: Dictionary = db.peek_record("sects", sid)
		if not rec.is_empty() and str(rec.get("status", "active")) != "active":
			return
	var key: String = _pair_key(sa, sb)
	if seen.has(key):
		return
	seen[key] = true
	pairs.append([sa, sb] if sa < sb else [sb, sa])


static func _build_war_lookup(war_pairs: Array) -> Dictionary:
	var pair_set: Dictionary = {}
	var enemies: Dictionary = {}
	for wp in war_pairs:
		if not (wp is Array) or (wp as Array).size() < 2:
			continue
		var a: String = str((wp as Array)[0])
		var b: String = str((wp as Array)[1])
		pair_set[_pair_key(a, b)] = true
		for ep in [[a, b], [b, a]]:
			if not enemies.has(ep[0]):
				enemies[ep[0]] = {}
			(enemies[ep[0]] as Dictionary)[ep[1]] = true
	return {"pair_set": pair_set, "enemies": enemies}


static func _are_sects_at_war(war_lookup: Dictionary, sid_a: String, sid_b: String) -> bool:
	if sid_a == "" or sid_b == "" or sid_a == sid_b:
		return false
	return (war_lookup.pair_set as Dictionary).has(_pair_key(sid_a, sid_b))


static func _has_any_dao_lu(db: WorldDB, pid: String) -> bool:
	if pid == "":
		return false
	for rec in db.ties_of(pid):
		var rd: Dictionary = rec as Dictionary
		if not _dict(rd, "pin").has("dao_lu"):
			continue
		var a: String = str(rd.get("a", ""))
		var other: String = str(rd.get("b", "")) if a == pid else a
		if not _alive_record(db, other).is_empty():
			return true
	return false


static func _all_world_flags(db: WorldDB, flags: Array, abs_season: int) -> bool:
	for f_v in flags:
		var fn: String = str(f_v).strip_edges()
		if fn != "" and not _EventStore.has_flag(db, "world", fn, abs_season):
			return false
	return true


static func _any_world_flag(db: WorldDB, flags: Array, abs_season: int) -> bool:
	for f_v in flags:
		var fn: String = str(f_v).strip_edges()
		if fn != "" and _EventStore.has_flag(db, "world", fn, abs_season):
			return true
	return false


static func _apply_world_flags(db: WorldDB, set_flags: Array, clear_flags: Array) -> void:
	for wf_v in set_flags:
		var wf: String = str(wf_v).strip_edges()
		if wf != "":
			_EventStore.set_flag(db, "world", wf, -1, true)
	for cf_v in clear_flags:
		var cf: String = str(cf_v).strip_edges()
		if cf != "":
			_EventStore.clear_flag(db, "world", cf)


static func _soft_score_points(
	gd: GameData, db: WorldDB, pid_a: String, pid_b: String, kind: String, abs_season: int
) -> float:
	if not Ties.enabled(gd) or pid_a == "" or pid_b == "" or pid_a == pid_b:
		return 0.0
	var rec: Dictionary = db.tie_between(pid_a, pid_b)
	if rec.is_empty() or str(_dict(rec, "soft").get("kind", "")) != kind:
		return 0.0
	return float(Ties.soft_s(Ties.cfg(gd), rec, pid_a, abs_season)) / 100.0


static func _resolve_realm_index(gd: GameData, val: Variant) -> int:
	var n_realms: int = gd.realms().size()
	if n_realms <= 0:
		return 0
	if typeof(val) == TYPE_INT or typeof(val) == TYPE_FLOAT:
		return clampi(int(val), 0, n_realms - 1)
	var s: String = str(val).strip_edges()
	if s.is_valid_int():
		return clampi(int(s), 0, n_realms - 1)
	var ri: int = gd.realm_index(s)
	return ri if ri >= 0 else 0


static func _resolve_sect_id(db: WorldDB, sect_by_key: Dictionary, raw_val: Variant) -> String:
	var s: String = str(raw_val).strip_edges()
	if s == "":
		return ""
	if sect_by_key.has(s):
		return str(sect_by_key[s])
	return s if db.has_record("sects", s) else ""


static func _resolve_place_id(db: WorldDB, place_by_cid: Dictionary, raw_val: Variant) -> String:
	if raw_val == null:
		return ""
	if typeof(raw_val) == TYPE_INT or typeof(raw_val) == TYPE_FLOAT:
		return str(place_by_cid.get(int(raw_val), ""))
	var s: String = str(raw_val).strip_edges()
	if s == "":
		return ""
	if s.is_valid_int():
		var by_c: String = str(place_by_cid.get(int(s), ""))
		if by_c != "":
			return by_c
	return s if db.has_record("places", s) else ""


static func _featured_roster(doc: Dictionary, st: Dictionary) -> Array:
	var seen: Dictionary = {}
	var out: Array = []
	for raw_ck in _arr(doc, "featured_cast") + _arr(st, "arrived_featured"):
		_add_unique_str(out, seen, str(raw_ck).strip_edges())
	out.sort()
	return out


static func _count_unattached_female_featured(db: WorldDB, cast_by_key: Dictionary, roster: Array) -> int:
	var count: int = 0
	for ck_v in roster:
		var pid: String = str(cast_by_key.get(str(ck_v), ""))
		var prec: Dictionary = _alive_record(db, pid)
		if not prec.is_empty() and str(prec.get("gender", "")) == "female" and not _has_any_dao_lu(db, pid):
			count += 1
	return count


# --- Subsystem 1: Timed & Condition-Triggered Cast Arrivals ---------------------------------------


static func _tick_arrivals(ctx: Dictionary, timed_arrivals: Array) -> bool:
	var db: WorldDB = ctx.db as WorldDB
	var gd: GameData = ctx.gd as GameData
	var year: int = int(ctx.year)
	var season: int = int(ctx.season)
	var abs_season: int = int(ctx.abs_season)
	var cast_by_key: Dictionary = (ctx.idx as Dictionary).cast_by_key as Dictionary
	var st: Dictionary = ctx.st as Dictionary
	var arrivals: Dictionary = st.arrivals as Dictionary
	var arrived_featured: Array = st.arrived_featured as Array
	var roster: Array = _featured_roster(ctx.doc as Dictionary, st)
	var unattached_female: int = -1
	var dirty: bool = false

	for entry_v in timed_arrivals:
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v as Dictionary
		var cast_key: String = _str(entry, "cast_key")
		if cast_key == "" or arrivals.has(cast_key) or cast_by_key.has(cast_key):
			continue

		var trig: Dictionary = _dict(entry, "trigger")
		var year_min: int = int(trig.get("year_min", 0))
		var year_max: int = int(trig.get("year_max", 0))
		var req_season: int = int(trig.get("season", -1))
		if (year_max > 0 and year > year_max) or (req_season >= 0 and season != req_season):
			continue

		var forb_flags: Array = _arr(trig, "forbidden_flags")
		var normal_ok: bool = (
			year >= year_min
			and _all_world_flags(db, _arr(trig, "requires_flags"), abs_season)
			and not _any_world_flag(db, forb_flags, abs_season)
		)
		var refill_ok: bool = false
		var refill_below: int = int(trig.get("or_pool_refill_below", 0))
		if not normal_ok and refill_below > 0 and year >= maxi(1208, year_min - 6):
			if unattached_female < 0:
				unattached_female = _count_unattached_female_featured(db, cast_by_key, roster)
			if unattached_female < refill_below and not _any_world_flag(db, forb_flags, abs_season):
				refill_ok = true
		if not normal_ok and not refill_ok:
			continue

		var pid: String = _spawn_arrival_person(ctx, entry, cast_key)
		if pid == "":
			continue

		cast_by_key[cast_key] = pid
		arrivals[cast_key] = {"year": year, "season": season, "person_id": pid}
		if not arrived_featured.has(cast_key):
			arrived_featured.append(cast_key)
		if not roster.has(cast_key):
			roster.append(cast_key)
		if unattached_female >= 0 and str(entry.get("gender", "female")) == "female":
			unattached_female += 1
		dirty = true

		# Apply arrival ties (`ties_add`: supports {"other", "kind", "delta"} or {"a", "b", ...}).
		if Ties.enabled(gd):
			for t_v in _arr(entry, "ties_add"):
				if not (t_v is Dictionary):
					continue
				var td: Dictionary = t_v as Dictionary
				var has_other: bool = td.has("other")
				var pid_a: String = pid if has_other else str(cast_by_key.get(_str(td, "a", cast_key), ""))
				var pid_b: String = str(cast_by_key.get(_str(td, "other" if has_other else "b"), ""))
				_apply_tie_mutation(
					gd, db, pid_a, pid_b, td, abs_season, {"kind": "cast_arrival", "cast_key": cast_key}, false
				)

		_apply_world_flags(db, _arr(entry, "set_world_flags"), _arr(entry, "clear_world_flags"))

		var prec: Dictionary = db.peek_record("people", pid)
		var sid: String = str(prec.get("sect_id", ""))
		var pl_id: String = str(prec.get("location_id", ""))
		var tokens := {
			"{a}": str(prec.get("name", cast_key)),
			"{sect_a}": _record_name(db, "sects", sid),
			"{place}": _record_name(db, "places", pl_id),
		}
		_log_cast_event(
			ctx,
			"cast_arrival",
			"CL-ARR-%s-%d-%d" % [cast_key, year, season],
			entry,
			tokens,
			[pid] if sid == "" else [pid, sid],
			[pl_id] if pl_id != "" else [],
			[],
			{"arrival": true, "cast_key": cast_key, "refill_triggered": refill_ok and not normal_ok}
		)

	return dirty


static func _spawn_arrival_person(ctx: Dictionary, entry: Dictionary, cast_key: String) -> String:
	var db: WorldDB = ctx.db as WorldDB
	var gd: GameData = ctx.gd as GameData
	var builds: BuildGenerator = ctx.builds as BuildGenerator
	var ratings: Variant = ctx.ratings
	var idx: Dictionary = ctx.idx as Dictionary
	var year: int = int(ctx.year)
	var abs_season: int = int(ctx.abs_season)
	var seed_str: String = str(ctx.seed_str)

	var name_vi: String = _str(entry, "name", cast_key)
	var name_en: String = _str(entry, "name_en")
	var gender: String = _str(entry, "gender", "female")
	var born: int = int(entry.get("born", year + int(entry.get("born_offset_years", -18))))
	var age: float = maxf(1.0, float(year - born))
	var realm_idx: int = _resolve_realm_index(gd, entry.get("realm", entry.get("realm_index", 0)))
	var stage_idx: int = clampi(int(entry.get("stage", 0)), 0, maxi(0, gd.stage_count(realm_idx) - 1))
	var level_v: int = maxi(1, Ladder.stage_first_level(gd, realm_idx, stage_idx))
	var r_def: Dictionary = gd.realm(realm_idx)

	var sect_id: String = _resolve_sect_id(db, idx.sect_by_key as Dictionary, entry.get("sect", ""))
	var sect_rec: Dictionary = db.get_record("sects", sect_id) if sect_id != "" else {}
	var raw_rank: String = _str(entry, "rank")
	var sect_rank: String = (
		str((idx.authored_ranks as Dictionary).get(raw_rank, raw_rank)) if (sect_id != "" and raw_rank != "") else ""
	)

	var home_id: String = _resolve_place_id(db, idx.place_by_cid as Dictionary, entry.get("home", null))
	if home_id == "" and not sect_rec.is_empty():
		home_id = str(sect_rec.get("hq_place_id", ""))

	var raw_tp: Dictionary = _dict(entry, "thien_phu")
	var tp_clean: Dictionary = {}
	for tk in raw_tp:
		tp_clean[str(tk)] = int(raw_tp[tk])

	var raw_dao: String = _str(entry, "canonical_dao")
	var live_way: String = DaoWay.resolve_live_way_id(gd, raw_dao, "") if raw_dao != "" else ""
	var ways_unlocked: Array = [live_way] if live_way != "" else []
	var canonical_dao: String = live_way if live_way != "" else raw_dao
	var dao_facet: String = _str(entry, "dao_facet")

	var pid: String = ""
	if builds != null:
		var crng: RandomNumberGenerator = RngUtils.keyed_rng("cast_arrival:%s:%s" % [seed_str, cast_key])
		var opts: Dictionary = {
			"realm_index": realm_idx,
			"stage": stage_idx,
			"sect_id": sect_id,
			"sect_rank": sect_rank,
			"location_id": home_id,
			"birthplace": home_id,
			"name": name_vi,
			"gender": gender,
			"age": age,
			"created_by": "cast",
			"tree_alloc_budget_ms": 0.0,
			"skip_power": true,
			"game_seed": seed_str,
		}
		if not tp_clean.is_empty():
			opts["thien_phu"] = tp_clean
		if not ways_unlocked.is_empty():
			opts["ways_unlocked"] = ways_unlocked
		var arch_v: String = _str(entry, "archetype")
		if arch_v != "":
			opts["archetype"] = arch_v
		elif not sect_rec.is_empty() and str(sect_rec.get("specialty", "")) != "":
			opts["archetype"] = str(sect_rec.get("specialty", ""))
		pid = builds.create_person(crng, opts)
	else:
		var c := Character.new()
		c.name = name_vi
		c.gender = gender
		c.alive = true
		c.age = age
		c.realm_index = realm_idx
		c.stage = stage_idx
		c.level = level_v
		c.level_peak = level_v
		c.tu_vi = 0.0
		c.sect_id = sect_id
		c.sect_rank = sect_rank
		c.location_id = home_id
		c.linh_thach = 0
		if not tp_clean.is_empty():
			c.thien_phu = tp_clean.duplicate()
		c.ways_unlocked = ways_unlocked.duplicate()
		var base_rec: Dictionary = c.to_dict()
		base_rec["created_by"] = "cast"
		pid = db.add("people", base_rec)

	var prec: Dictionary = db.get_record("people", pid)
	if prec.is_empty():
		return ""

	# Strictly zero money creation so MoneyLedger Formula H |gap| == 0 stays invariant.
	(
		prec
		. merge(
			{
				"cast_key": cast_key,
				"name": name_vi,
				"gender": gender,
				"romanceable": bool(entry.get("romanceable", true)),
				"alive": true,
				"born": born,
				"born_year": born,
				"age": age,
				"realm_index": realm_idx,
				"stage": stage_idx,
				"level": level_v,
				"level_peak": maxi(int(prec.get("level_peak", 0)), level_v),
				"lifespan": float(r_def.get("lifespan", 120.0)),
				"max_tu_vi": float(r_def.get("bottleneck_bar", 230.0)),
				"tu_vi": 0.0,
				"sect_id": sect_id,
				"sect_rank": sect_rank,
				"home_id": home_id,
				"location_id": home_id,
				"birthplace": home_id,
				"bio": str(entry.get("bio_vi", entry.get("bio", ""))).strip_edges(),
				"bio_en": _str(entry, "bio_en"),
				"attitude": 0,
				"authored_arrival": true,
				"linh_thach": 0.0,
				"money": 0.0,
			},
			true
		)
	)
	if name_en != "":
		prec["name_en"] = name_en
	if not tp_clean.is_empty():
		prec["thien_phu"] = tp_clean.duplicate()

	var fallback_traits := {
		"personality": _arr(entry, "personality").duplicate(),
		"gained": [],
		"path": [],
		"health": [],
		"coping": {},
	}
	if gd.registry != null and gd.registry.has_file(NpcTraits.FILE):
		var authored_traits: Dictionary = _dict(entry, "traits")
		if authored_traits.is_empty() and entry.has("personality"):
			authored_traits = {"personality": _arr(entry, "personality")}
		if not authored_traits.is_empty():
			prec["npc_traits"] = NpcTraits.from_authored(gd, authored_traits, abs_season)
			var gained_list: Array = _arr(authored_traits, "gained")
			if not gained_list.is_empty():
				NpcTraits.grant_authored(gd, prec, gained_list, abs_season)
		elif _dict(prec, "npc_traits").is_empty():
			prec["npc_traits"] = fallback_traits
	else:
		prec["npc_traits"] = fallback_traits

	if not ways_unlocked.is_empty():
		var wu: Array = Character.normalize_ways_unlocked(prec.get("ways_unlocked", []))
		for wid in ways_unlocked:
			if not wu.has(wid):
				wu.append(wid)
		prec["ways_unlocked"] = wu
	elif not prec.has("ways_unlocked"):
		prec["ways_unlocked"] = []
	if canonical_dao != "":
		prec["canonical_dao"] = canonical_dao
	if dao_facet != "":
		prec["dao_facet"] = dao_facet

	db.put("people", prec)

	if not sect_rec.is_empty():
		var members: Array = _arr(sect_rec, "members")
		if not members.has(pid):
			members.append(pid)
			sect_rec["members"] = members
			db.put("sects", sect_rec)

	if builds != null:
		builds.refresh_power(pid)
	if ratings is RatingService and (ratings as RatingService).enabled():
		(ratings as RatingService).ensure(Character.from_dict(db.peek_record("people", pid)))

	db.mark_s2_dirty(pid)
	db.mark_hook_dirty(pid)
	return pid


# --- Subsystem 2: Authored Multi-Stage NPC-to-NPC Courtship Arcs ----------------------------------


static func _tick_courtships(ctx: Dictionary, courtship_arcs: Array) -> bool:
	var db: WorldDB = ctx.db as WorldDB
	var gd: GameData = ctx.gd as GameData
	var idx: Dictionary = ctx.idx as Dictionary
	var cast_by_key: Dictionary = idx.cast_by_key as Dictionary
	var courtships: Dictionary = (ctx.st as Dictionary).courtships as Dictionary
	var max_per_season: int = maxi(
		0, int((ctx.doc as Dictionary).get("max_courtships_per_season", DEFAULT_MAX_COURTSHIPS_PER_SEASON))
	)
	if max_per_season <= 0:
		return false

	var player_id: String = str(ctx.player_id)
	var year: int = int(ctx.year)
	var spy: int = int(ctx.spy)
	var abs_season: int = int(ctx.abs_season)
	var dirty: bool = false
	var advanced: int = 0

	for arc_v in courtship_arcs:
		if not (arc_v is Dictionary):
			continue
		var arc: Dictionary = arc_v as Dictionary
		var arc_id: String = _str(arc, "id")
		if arc_id == "":
			continue

		var prog: Dictionary = _dict(courtships, arc_id)
		if _str(prog, "outcome") != "":
			continue
		var cur_stage: int = int(prog.get("stage", 0))
		if advanced >= max_per_season and cur_stage <= 0:
			continue
		var ref_id: String = "courtship:" + arc_id
		var last_season: int = int(prog.get("last_season", -999999))

		var ck_a: String = _str(arc, "actor_a")
		var ck_b: String = _str(arc, "actor_b")
		var pid_a: String = str(cast_by_key.get(ck_a, ""))
		var pid_b: String = str(cast_by_key.get(ck_b, ""))
		if pid_a == "" or pid_b == "" or pid_a == pid_b:
			if cur_stage > 0:
				WorldTicker.release_actor_claims(db, CLAIM_OWNER, ref_id)
			continue
		var pa: Dictionary = _alive_record(db, pid_a)
		var pb: Dictionary = _alive_record(db, pid_b)
		if (
			pa.is_empty()
			or pb.is_empty()
			or bool(pa.get("is_player", false))
			or bool(pb.get("is_player", false))
			or not bool(can_pair_marry(db, pid_a, pid_b, true).get("ok", false))
		):
			if cur_stage > 0:
				WorldTicker.release_actor_claims(db, CLAIM_OWNER, ref_id)
			continue

		# HARD PLAYER-AGENCY GUARDRAIL: blocks ALL stages (1, 2, 3) when player courts/claims either actor.
		var protected_flags: Array = _arr(arc, "protected_romance_flags")
		if (
			is_player_courting(db, gd, pid_a, player_id, protected_flags, abs_season)
			or is_player_courting(db, gd, pid_b, player_id, protected_flags, abs_season)
		):
			if cur_stage > 0:
				WorldTicker.release_actor_claims(db, CLAIM_OWNER, ref_id)
			continue

		if advanced >= max_per_season:
			continue

		# Shared `actor_claims` coordination (`ADR-0017` D5.1): skip cleanly if another engine/arc/courtship claims either actor.
		if (
			WorldTicker.is_actor_claimed(db, pid_a, abs_season, CLAIM_OWNER, ref_id)
			or WorldTicker.is_actor_claimed(db, pid_b, abs_season, CLAIM_OWNER, ref_id)
		):
			continue

		var stages: Array = _arr(arc, "stages")
		var next_stage_num: int = cur_stage + 1
		var st_def: Dictionary = _find_courtship_stage(stages, next_stage_num)
		if st_def.is_empty():
			if cur_stage > 0:
				WorldTicker.release_actor_claims(db, CLAIM_OWNER, ref_id)
			continue

		var min_year: int = int(st_def.get("min_year", 0))
		var max_year: int = int(st_def.get("max_year", 0))
		if year < min_year or (max_year > 0 and year > max_year):
			continue
		if cur_stage > 0 and (abs_season - last_season) < int(st_def.get("min_seasons_since_prev", 0)):
			continue
		var min_friend: int = int(st_def.get("min_friend", 0))
		if min_friend > 0 and _soft_score_points(gd, db, pid_a, pid_b, "friend", abs_season) < float(min_friend) - 1e-6:
			continue
		if not _all_world_flags(db, _arr(st_def, "requires_flags"), abs_season):
			continue
		var req_any_flags: Array = _arr(st_def, "requires_any_flags")
		if not req_any_flags.is_empty() and not _any_world_flag(db, req_any_flags, abs_season):
			continue
		if _any_world_flag(db, _arr(st_def, "forbidden_flags"), abs_season):
			continue

		var live_sect_a: String = str(pa.get("sect_id", "")).strip_edges()
		var live_sect_b: String = str(pb.get("sect_id", "")).strip_edges()
		var origin_sect_a: String = _str(prog, "origin_sect_a")
		var origin_sect_b: String = _str(prog, "origin_sect_b")
		if origin_sect_a == "":
			origin_sect_a = live_sect_a
			if origin_sect_a == "":
				origin_sect_a = str(pa.get("former_sect_id", "")).strip_edges()
			if origin_sect_a == "":
				origin_sect_a = _resolve_sect_id(db, idx.sect_by_key as Dictionary, arc.get("sect_a", ""))
		if origin_sect_b == "":
			origin_sect_b = live_sect_b
			if origin_sect_b == "":
				origin_sect_b = str(pb.get("former_sect_id", "")).strip_edges()
			if origin_sect_b == "":
				origin_sect_b = _resolve_sect_id(db, idx.sect_by_key as Dictionary, arc.get("sect_b", ""))
		var sect_a: String = live_sect_a if live_sect_a != "" else origin_sect_a
		var sect_b: String = live_sect_b if live_sect_b != "" else origin_sect_b
		var branch: Dictionary = _select_courtship_branch(
			db, _arr(st_def, "branches"), _are_sects_at_war(ctx.war_lookup as Dictionary, sect_a, sect_b), abs_season
		)
		if branch.is_empty():
			continue

		var branch_id: String = _str(branch, "branch_id", "stage_%d" % next_stage_num)
		if branch_id == "":
			branch_id = "stage_%d" % next_stage_num
		var outcome: String = str(branch.get("outcome", st_def.get("outcome", ""))).strip_edges()
		var grant_dao_lu: bool = bool(branch.get("grant_dao_lu", outcome == "dao_lu"))
		var is_parted: bool = outcome == "parted"
		var follow_stage: Dictionary = _find_courtship_stage(stages, next_stage_num + 1)
		var is_terminal: bool = grant_dao_lu or outcome != "" or follow_stage.is_empty()

		if not is_terminal:
			var next_min_seasons: int = int(follow_stage.get("min_seasons_since_prev", 0))
			var next_min_year: int = int(follow_stage.get("min_year", 0))
			var year_wait: int = maxi(0, (next_min_year - year) * spy) if next_min_year > 0 else 0
			var cooldown_seasons: int = maxi(next_min_seasons, mini(year_wait, 24))
			var until_season: int = abs_season + maxi(4, cooldown_seasons + 2)
			if not WorldTicker.try_claim_actors(db, [pid_a, pid_b], CLAIM_OWNER, ref_id, until_season, abs_season):
				continue

		if grant_dao_lu:
			var allow_vow_break: bool = bool(branch.get("allow_vow_break", false))
			var elig: Dictionary = can_pair_marry(db, pid_a, pid_b, allow_vow_break)
			if not bool(elig.get("ok", false)):
				continue
			var dao_lu_ok: bool = false
			if Ties.enabled(gd):
				var dl_res: Dictionary = Ties.add_pinned(gd, db, pid_a, pid_b, "dao_lu", abs_season, true)
				dao_lu_ok = bool(dl_res.get("ok", false))
			if not dao_lu_ok:
				continue
			for married_pid in [pid_a, pid_b]:
				db.sync_purse(married_pid)
				var mrec: Dictionary = db.get_record("people", married_pid)
				if not mrec.is_empty():
					mrec["marital_status"] = "married"
					db.put("people", mrec)
				db.mark_s2_dirty(married_pid)
				db.mark_hook_dirty(married_pid)
			if outcome == "":
				outcome = "dao_lu"

		if Ties.enabled(gd):
			var cause := {"kind": "cast_courtship", "arc": arc_id, "stage": next_stage_num}
			for t_item in _as_dict_list(branch.get("tie_delta", null)) + _arr(branch, "ties_add"):
				if t_item is Dictionary:
					_apply_tie_mutation(gd, db, pid_a, pid_b, t_item as Dictionary, abs_season, cause, is_parted)

		for ls_item in _as_dict_list(branch.get("leave_sect", null)):
			if ls_item is Dictionary:
				var ls_spec: Dictionary = ls_item as Dictionary
				var ls_pid: String = _resolve_courtship_actor(ls_spec, pid_a, pid_b, cast_by_key)
				if ls_pid != "":
					_apply_leave_sect(db, ls_pid, ls_spec)

		var sr_delta: float = float(branch.get("sect_relations_delta", 0.0))
		if absf(sr_delta) > 1e-6 and sect_a != "" and sect_b != "" and sect_a != sect_b:
			_apply_sect_relations(
				db, idx.sect_by_key as Dictionary, [], [{"a": sect_a, "b": sect_b, "delta": sr_delta}]
			)

		_apply_world_flags(
			db,
			_arr(st_def, "set_world_flags") + _arr(branch, "set_world_flags"),
			_arr(st_def, "clear_world_flags") + _arr(branch, "clear_world_flags")
		)

		var pl_id: String = str(pa.get("location_id", ""))
		var tokens := {
			"{a}": str(pa.get("name", ck_a)),
			"{b}": str(pb.get("name", ck_b)),
			"{sect_a}": _record_name(db, "sects", sect_a),
			"{sect_b}": _record_name(db, "sects", sect_b),
			"{place}": _record_name(db, "places", pl_id),
		}
		var people_refs: Array = [pid_a, pid_b]
		if sect_a != "":
			people_refs.append(sect_a)
		if sect_b != "" and sect_b != sect_a:
			people_refs.append(sect_b)
		_log_cast_event(
			ctx,
			"dao_lu" if grant_dao_lu else "cast_courtship",
			"CL-CRT-%s-S%d-%s" % [arc_id, next_stage_num, branch_id],
			branch,
			tokens,
			people_refs,
			[pl_id] if pl_id != "" else [],
			[],
			{
				"courtship": true,
				"courtship_id": arc_id,
				"stage": next_stage_num,
				"branch_id": branch_id,
				"outcome": outcome,
			}
		)

		var next_prog := {
			"stage": next_stage_num,
			"last_season": abs_season,
			"outcome": outcome,
		}
		if origin_sect_a != "":
			next_prog["origin_sect_a"] = origin_sect_a
		if origin_sect_b != "":
			next_prog["origin_sect_b"] = origin_sect_b
		courtships[arc_id] = next_prog
		if is_terminal:
			WorldTicker.release_actor_claims(db, CLAIM_OWNER, ref_id)
		dirty = true
		advanced += 1

	return dirty


static func _find_courtship_stage(stages: Array, target_stage: int) -> Dictionary:
	for i in stages.size():
		if stages[i] is Dictionary and int((stages[i] as Dictionary).get("stage", i + 1)) == target_stage:
			return stages[i] as Dictionary
	return {}


static func _select_courtship_branch(db: WorldDB, branches: Array, sects_at_war: bool, abs_season: int) -> Dictionary:
	for br_v in branches:
		if not (br_v is Dictionary):
			continue
		var br: Dictionary = br_v as Dictionary
		var rsw: Variant = br.get("requires_sect_war", false)
		if typeof(rsw) == TYPE_BOOL:
			if bool(rsw) and not sects_at_war:
				continue
		elif typeof(rsw) == TYPE_STRING:
			var rsw_s: String = str(rsw).strip_edges().to_lower()
			if (rsw_s == "peace" and sects_at_war) or (rsw_s == "war" and not sects_at_war):
				continue
		if (
			not _all_world_flags(db, _arr(br, "requires_flags"), abs_season)
			or _any_world_flag(db, _arr(br, "forbidden_flags"), abs_season)
		):
			continue
		return br
	return {}


# --- Subsystem 3: Condition-Triggered Autonomous Cast Life Scenarios ------------------------------


static func _tick_scenarios(ctx: Dictionary, scenarios: Array) -> bool:
	var doc: Dictionary = ctx.doc as Dictionary
	var max_per_season: int = maxi(0, int(doc.get("max_scenarios_per_season", DEFAULT_MAX_SCENARIOS_PER_SEASON)))
	if max_per_season <= 0:
		return false

	var db: WorldDB = ctx.db as WorldDB
	var st: Dictionary = ctx.st as Dictionary
	var roster: Array = _featured_roster(doc, st)
	if roster.is_empty():
		return false
	var candidates: Array = _build_featured_candidates(db, roster, ctx.idx as Dictionary)
	if candidates.is_empty():
		return false

	var history_map: Dictionary = st.scenario_history as Dictionary
	var year: int = int(ctx.year)
	var season: int = int(ctx.season)
	var abs_season: int = int(ctx.abs_season)
	var seed_str: String = str(ctx.seed_str)
	var has_market_shock: int = -1  # lazy -1=unknown, 0=false, 1=true
	var busy_pids: Dictionary = {}
	var claimed_cand_pids: Dictionary = {}
	var arcs_v: Variant = db.table_view("world").get(WorldDB.NPC_ARCS_RECORD_ID, null)
	if arcs_v is Dictionary:
		var claims_v: Variant = (arcs_v as Dictionary).get("actor_claims", null)
		if claims_v is Dictionary and not (claims_v as Dictionary).is_empty():
			var claims_d: Dictionary = claims_v as Dictionary
			for c_v in candidates:
				var cpid: String = str((c_v as Dictionary).pid)
				if claims_d.has(cpid) and WorldTicker.is_actor_claimed(db, cpid, abs_season):
					claimed_cand_pids[cpid] = true
	var fired_count: int = 0
	var dirty: bool = false

	var n_sc: int = scenarios.size()
	var sc_rot: int = RngUtils.keyed_index("cl_sc_rot:%s:%d:%d" % [seed_str, year, season], n_sc) if n_sc > 1 else 0
	var sc_metas: Array = _compile_scenarios_meta(scenarios)
	var cand_idx_by_ck: Dictionary = {}
	var feat_pid_set: Dictionary = {}
	for ci_ck in candidates.size():
		var cd_ck: Dictionary = candidates[ci_ck] as Dictionary
		cand_idx_by_ck[str(cd_ck.ck)] = ci_ck
		feat_pid_set[str(cd_ck.pid)] = true
	ctx["_cand_idx_by_ck"] = cand_idx_by_ck
	ctx["_feat_pid_set"] = feat_pid_set

	for step_i in n_sc:
		if fired_count >= max_per_season:
			break
		var sc_idx: int = (sc_rot + step_i) % n_sc
		var sc_v: Variant = scenarios[sc_idx]
		if not (sc_v is Dictionary):
			continue
		var sc: Dictionary = sc_v as Dictionary
		var sc_id: String = _str(sc, "id")
		if sc_id == "":
			continue

		var hist: Dictionary = _dict(history_map, sc_id)
		var fires: int = int(hist.get("fires", 0))
		var max_fires: int = int(sc.get("max_fires", 1))
		if max_fires > 0 and fires >= max_fires:
			continue
		if fires > 0 and (abs_season - int(hist.get("last_season", -999999))) < int(sc.get("cooldown_seasons", 0)):
			continue

		var year_min: int = int(sc.get("year_min", 0))
		var year_max: int = int(sc.get("year_max", 0))
		var req_season: int = int(sc.get("season", -1))
		if year < year_min or (year_max > 0 and year > year_max) or (req_season >= 0 and season != req_season):
			continue

		if (
			not _all_world_flags(db, _arr(sc, "requires_flags"), abs_season)
			or _any_world_flag(db, _arr(sc, "forbidden_flags"), abs_season)
		):
			continue
		if bool(sc.get("requires_sect_war", false)) and (ctx.war_pairs as Array).is_empty():
			continue
		if bool(sc.get("requires_market_shock", false)):
			if has_market_shock < 0:
				has_market_shock = 1 if _has_active_market_shock(db, abs_season) else 0
			if has_market_shock == 0:
				continue

		var actor_slots: Array = _arr(sc, "actors")
		var outcomes: Array = _arr(sc, "outcomes")
		if actor_slots.is_empty() or outcomes.is_empty():
			continue

		var pairs_done_raw: Array = _arr(hist, "pairs_done")
		var pairs_done_set: Dictionary = {}
		if not pairs_done_raw.is_empty():
			for pk in pairs_done_raw:
				pairs_done_set[str(pk)] = true

		var cand_rot: int = RngUtils.keyed_index(
			"cl_rot:%s:%d:%d:%s" % [seed_str, year, season, sc_id], candidates.size()
		)
		var scen_ref_id: String = "scenario:" + sc_id + ":" + str(abs_season)
		var picked: Array = _match_scenario_actors(
			ctx, sc, actor_slots, candidates, cand_rot, busy_pids, pairs_done_set, claimed_cand_pids, scen_ref_id, sc_metas[sc_idx] as Dictionary
		)
		if picked.is_empty():
			continue

		var pair_key: String = _canonical_group_key(picked)
		var outcome: Dictionary = _pick_scenario_outcome(outcomes, picked, seed_str, year, season, sc_id, pair_key)
		if outcome.is_empty():
			continue

		var picked_pids: Array = []
		var any_claimed: bool = false
		for a_cand in picked:
			var apid: String = str((a_cand as Dictionary).pid)
			if WorldTicker.is_actor_claimed(db, apid, abs_season, CLAIM_OWNER, scen_ref_id):
				any_claimed = true
				break
			picked_pids.append(apid)
		if any_claimed or picked_pids.is_empty():
			continue
		if not WorldTicker.try_claim_actors(db, picked_pids, CLAIM_OWNER, scen_ref_id, abs_season, abs_season):
			continue

		_execute_scenario_outcome(ctx, sc, sc_id, outcome, picked)
		for apid in picked_pids:
			busy_pids[str(apid)] = true
		var pairs_done: Array = pairs_done_raw.duplicate()
		if pair_key != "" and not pairs_done_set.has(pair_key):
			pairs_done.append(pair_key)
		history_map[sc_id] = {"fires": fires + 1, "last_season": abs_season, "pairs_done": pairs_done}
		dirty = true
		fired_count += 1

	return dirty


static func _build_featured_candidates(db: WorldDB, roster: Array, idx: Dictionary) -> Array:
	var cast_by_key: Dictionary = idx.cast_by_key as Dictionary
	var sect_key_by_id: Dictionary = idx.sect_key_by_id as Dictionary
	var region_cid_by_id: Dictionary = idx.region_cid_by_id as Dictionary
	var people_tbl: Dictionary = db.table_view("people")
	var places_tbl: Dictionary = db.table_view("places")
	var out: Array = []
	for ck_v in roster:
		var ck: String = ck_v as String if ck_v is String else str(ck_v)
		var pid_v: Variant = cast_by_key.get(ck, null)
		if pid_v == null:
			continue
		var pid: String = pid_v as String if pid_v is String else str(pid_v)
		var prec_v: Variant = people_tbl.get(pid, null)
		if not (prec_v is Dictionary):
			continue
		var prec: Dictionary = prec_v as Dictionary
		if prec.get("alive") != true or prec.get("is_player") == true:
			continue
		var sid_v: Variant = prec.get("sect_id", "")
		var sid: String = sid_v as String if sid_v is String else str(sid_v)
		var pl_v: Variant = prec.get("location_id", "")
		var pl_id: String = pl_v as String if pl_v is String else str(pl_v)
		var pl_rec_v: Variant = places_tbl.get(pl_id, null) if pl_id != "" else null
		var pl_rec: Dictionary = pl_rec_v as Dictionary if pl_rec_v is Dictionary else {}
		var rid_v: Variant = pl_rec.get("region_id", "")
		var rid: String = rid_v as String if rid_v is String else str(rid_v)
		var tp_v: Variant = prec.get("thien_phu", null)
		var kv_val: float = float((tp_v as Dictionary).get("khi_van", 50.0)) if tp_v is Dictionary else 50.0
		(
			out
			. append(
				{
					"ck": ck,
					"pid": pid,
					"name": str(prec.get("name", ck)),
					"gender": str(prec.get("gender", "")),
					"realm": int(prec.get("realm_index", 0)),
					"sect_id": sid,
					"sect_key": str(sect_key_by_id.get(sid, "")),
					"place_id": pl_id,
					"place_name": str(pl_rec.get("name", "")),
					"region_id": rid,
					"region_cid": int(region_cid_by_id.get(rid, -1)),
					"khi_van": kv_val,
					"_prec": prec,
				}
			)
		)
	return out


const _TRAIT_BUCKET_KEYS: PackedStringArray = ["personality", "fate", "gained", "path", "lifestyle", "health"]


static func _cand_traits(cand: Dictionary) -> Dictionary:
	var cached: Variant = cand.get("traits", null)
	if cached is Dictionary:
		return cached as Dictionary
	var tr_set: Dictionary = {}
	var prec_v: Variant = cand.get("_prec", null)
	if prec_v is Dictionary:
		var ntd_v: Variant = (prec_v as Dictionary).get("npc_traits", null)
		if ntd_v is Dictionary and not (ntd_v as Dictionary).is_empty():
			var ntd: Dictionary = ntd_v as Dictionary
			for tk in _TRAIT_BUCKET_KEYS:
				var arr_v: Variant = ntd.get(tk, null)
				if arr_v is Array:
					for item in arr_v as Array:
						if item is String:
							if not (item as String).is_empty():
								tr_set[item] = true
						elif item is Dictionary:
							var tid_v: Variant = (item as Dictionary).get("id", "")
							if tid_v != null and tid_v != "":
								tr_set[str(tid_v)] = true
			var call_v: Variant = ntd.get("calling", null)
			if call_v != null and call_v != "":
				var call_s: String = (call_v as String if call_v is String else str(call_v)).strip_edges()
				if call_s != "":
					tr_set[call_s] = true
	cand["traits"] = tr_set
	return tr_set


static func _has_active_market_shock(db: WorldDB, abs_season: int) -> bool:
	for mk_v in db.all(WorldEconomy.TABLE):
		if not (mk_v is Dictionary):
			continue
		for sh_v in _arr(mk_v as Dictionary, "event_shocks"):
			if sh_v is Dictionary and int((sh_v as Dictionary).get("expires_season", 0)) > abs_season:
				return true
	return false


static func _match_scenario_actors(
	ctx: Dictionary,
	sc: Dictionary,
	actor_slots: Array,
	candidates: Array,
	cand_rot: int,
	busy_pids: Dictionary,
	pairs_done_set: Dictionary,
	claimed_cand_pids: Dictionary = {},
	scen_ref_id: String = "",
	sc_meta: Dictionary = {}
) -> Array:
	var n_slots: int = actor_slots.size()
	var n_cands: int = candidates.size()
	if n_slots == 0 or n_cands < n_slots:
		return []

	var db_ref: WorldDB = ctx.db as WorldDB
	var abs_season: int = int(ctx.abs_season)
	var has_claimed_cands: bool = not claimed_cand_pids.is_empty()
	var use_meta: bool = not sc_meta.is_empty() and (sc_meta.get("slots", []) as Array).size() == n_slots
	var req_war_unary_sc: bool = bool(sc_meta["req_war"]) if use_meta else bool(sc.get("requires_sect_war", false))
	var war_enemies_map: Dictionary = (
		((ctx.war_lookup as Dictionary).enemies as Dictionary) if req_war_unary_sc else {}
	)
	var sc_reg_cids: Dictionary
	var sc_reg_ids: Dictionary
	var has_sc_regions: bool
	if use_meta:
		sc_reg_cids = sc_meta["sc_reg_cids"] as Dictionary
		sc_reg_ids = sc_meta["sc_reg_ids"] as Dictionary
		has_sc_regions = not sc_reg_cids.is_empty() or not sc_reg_ids.is_empty()
	else:
		var sc_regions_raw: Array = _arr(sc, "regions")
		has_sc_regions = not sc_regions_raw.is_empty()
		sc_reg_cids = {}
		sc_reg_ids = {}
		if has_sc_regions:
			for rv in sc_regions_raw:
				if typeof(rv) == TYPE_INT or typeof(rv) == TYPE_FLOAT:
					sc_reg_cids[int(rv)] = true
				else:
					var rs: String = str(rv).strip_edges()
					if rs != "":
						sc_reg_ids[rs] = true
						if rs.is_valid_int():
							sc_reg_cids[int(rs)] = true

	var unary_pools: Array = []
	unary_pools.resize(n_slots)

	# Fast O(1) pre-pass over cast_keys-constrained slots BEFORE building the full 150-element rotated array.
	var cand_idx_by_ck: Dictionary = ctx.get("_cand_idx_by_ck", {}) as Dictionary
	var slots_meta_arr: Array = sc_meta["slots"] as Array if use_meta else []
	if use_meta and not cand_idx_by_ck.is_empty():
		var ck_s_idxs: PackedInt32Array = sc_meta["ck_slot_indices"] as PackedInt32Array
		for s_i in ck_s_idxs:
			var sm: Dictionary = slots_meta_arr[s_i] as Dictionary
			var cks_list: PackedStringArray = sm["cks_list"] as PackedStringArray
			var has_sects: bool = bool(sm["has_sects"])
			var sects_set: Dictionary = sm["sects_set"] as Dictionary
			var rmin: int = int(sm["rmin"])
			var rmax: int = int(sm["rmax"])
			var req_gender: String = sm["req_gender"] as String
			var has_tr_any: bool = bool(sm["has_tr_any"])
			var tr_any_clean: PackedStringArray = sm["tr_any_clean"] as PackedStringArray
			var check_reg0: bool = bool(sm["check_reg0"])
			var check_war0: bool = bool(sm["check_war0"])
			var keyed_hits: Array = []
			for ck_s in cks_list:
				var idx_v: Variant = cand_idx_by_ck.get(ck_s, null)
				if idx_v == null:
					continue
				var raw_idx: int = int(idx_v)
				var cand: Dictionary = candidates[raw_idx] as Dictionary
				var cpid: String = str(cand.pid)
				if busy_pids.has(cpid):
					continue
				if (
					has_claimed_cands
					and claimed_cand_pids.has(cpid)
					and WorldTicker.is_actor_claimed(db_ref, cpid, abs_season, CLAIM_OWNER, scen_ref_id)
				):
					continue
				if has_sects and not (sects_set.has(cand.sect_key) or sects_set.has(cand.sect_id)):
					continue
				var crl: int = int(cand.realm)
				if crl < rmin or crl > rmax:
					continue
				if req_gender != "" and cand.gender != req_gender:
					continue
				if has_tr_any:
					var cand_tr: Dictionary = _cand_traits(cand)
					var ok_tr: bool = false
					for ts in tr_any_clean:
						if cand_tr.has(ts):
							ok_tr = true
							break
					if not ok_tr:
						continue
				if check_reg0 and not (sc_reg_cids.has(int(cand.region_cid)) or sc_reg_ids.has(cand.region_id)):
					continue
				if check_war0:
					var csid: String = cand.sect_id as String
					if csid == "" or not war_enemies_map.has(csid):
						continue
				var rot_pos: int = (raw_idx - cand_rot) % n_cands
				if rot_pos < 0:
					rot_pos += n_cands
				keyed_hits.append([rot_pos, cand])
			if keyed_hits.is_empty():
				return []
			if keyed_hits.size() > 1:
				keyed_hits.sort()
			var pool_ck: Array = []
			pool_ck.resize(keyed_hits.size())
			for hi_ck in keyed_hits.size():
				pool_ck[hi_ck] = (keyed_hits[hi_ck] as Array)[1]
			unary_pools[s_i] = pool_ck

	var rotated: Array = []
	var rotated_built: bool = false
	for s_i in n_slots:
		if unary_pools[s_i] != null:
			continue
		if not rotated_built:
			rotated_built = true
			for i in n_cands:
				var cand_r: Dictionary = candidates[(cand_rot + i) % n_cands] as Dictionary
				var cpid_r: String = str(cand_r.pid)
				if busy_pids.has(cpid_r):
					continue
				if (
					has_claimed_cands
					and claimed_cand_pids.has(cpid_r)
					and WorldTicker.is_actor_claimed(db_ref, cpid_r, abs_season, CLAIM_OWNER, scen_ref_id)
				):
					continue
				rotated.append(cand_r)
			if rotated.size() < n_slots:
				return []
		var slot_v: Variant = actor_slots[s_i]
		if not (slot_v is Dictionary):
			return []
		var slot: Dictionary = slot_v as Dictionary
		var has_cks: bool
		var cks_set: Dictionary
		var has_sects: bool
		var sects_set: Dictionary
		var rmin: int
		var rmax: int
		var req_gender: String
		var has_tr_any: bool
		var tr_any_clean: PackedStringArray
		var check_reg0: bool
		var check_war0: bool
		if use_meta:
			var sm2: Dictionary = slots_meta_arr[s_i] as Dictionary
			has_cks = bool(sm2["has_cks"])
			cks_set = sm2["cks_set"] as Dictionary
			has_sects = bool(sm2["has_sects"])
			sects_set = sm2["sects_set"] as Dictionary
			rmin = int(sm2["rmin"])
			rmax = int(sm2["rmax"])
			req_gender = sm2["req_gender"] as String
			has_tr_any = bool(sm2["has_tr_any"])
			tr_any_clean = sm2["tr_any_clean"] as PackedStringArray
			check_reg0 = bool(sm2["check_reg0"])
			check_war0 = bool(sm2["check_war0"])
		else:
			var cks_raw: Array = _arr(slot, "cast_keys")
			has_cks = not cks_raw.is_empty()
			cks_set = {}
			if has_cks:
				for ckv in cks_raw:
					cks_set[str(ckv)] = true
			var sects_raw: Array = _arr(slot, "sects")
			has_sects = not sects_raw.is_empty()
			sects_set = {}
			if has_sects:
				for sv in sects_raw:
					var ss: String = str(sv).strip_edges()
					if ss != "":
						sects_set[ss] = true
			rmin = int(slot.get("realm_min", 0))
			rmax = int(slot.get("realm_max", 99))
			req_gender = _str(slot, "gender")
			var tr_any_raw: Array = _arr(slot, "traits_any")
			tr_any_clean = PackedStringArray()
			if not tr_any_raw.is_empty():
				for tv in tr_any_raw:
					var ts: String = str(tv).strip_edges()
					if ts != "":
						tr_any_clean.append(ts)
			has_tr_any = not tr_any_clean.is_empty()
			check_reg0 = s_i == 0 and has_sc_regions
			check_war0 = false
			if req_war_unary_sc:
				var ws_u: String = _str(slot, "war_side").to_lower() if s_i > 0 else ""
				check_war0 = ws_u != "same" and ws_u != "enemy"
		var pool: Array = []
		for c_v in rotated:
			var cand: Dictionary = c_v as Dictionary
			if has_cks and not cks_set.has(cand.ck):
				continue
			if has_sects and not (sects_set.has(cand.sect_key) or sects_set.has(cand.sect_id)):
				continue
			var crl: int = int(cand.realm)
			if crl < rmin or crl > rmax:
				continue
			if req_gender != "" and cand.gender != req_gender:
				continue
			if has_tr_any:
				var cand_tr: Dictionary = _cand_traits(cand)
				var ok_tr: bool = false
				for ts in tr_any_clean:
					if cand_tr.has(ts):
						ok_tr = true
						break
				if not ok_tr:
					continue
			if check_reg0 and not (sc_reg_cids.has(int(cand.region_cid)) or sc_reg_ids.has(cand.region_id)):
				continue
			if check_war0:
				var csid: String = cand.sect_id as String
				if csid == "" or not war_enemies_map.has(csid):
					continue
			pool.append(cand)
		if pool.is_empty():
			return []
		unary_pools[s_i] = pool

	var once_flag: bool = bool(sc_meta["once_flag"]) if use_meta else bool(sc.get("once_per_pair", false))
	var fallback: Array = []
	var pool0: Array = unary_pools[0] as Array

	if n_slots == 1:
		for c0_v in pool0:
			var picked1: Array = [c0_v]
			if not pairs_done_set.has(_canonical_group_key(picked1)):
				return picked1
			if not once_flag and fallback.is_empty():
				fallback = picked1
		return fallback

	var same_region_sc: bool = bool(sc_meta["same_region"]) if use_meta else bool(sc.get("same_region", false))
	var req_war_sc: bool = req_war_unary_sc
	var slot_tie_tokens: Array = []
	var slot_parsed_tokens: Array = []
	var slot_needs_tie: Array[bool] = []
	var slot_by_sect: Array = []
	var slot_by_region: Array = []
	var slot_pos_by_pid: Array = []
	slot_tie_tokens.resize(n_slots)
	slot_parsed_tokens.resize(n_slots)
	slot_needs_tie.resize(n_slots)
	slot_by_sect.resize(n_slots)
	slot_by_region.resize(n_slots)
	slot_pos_by_pid.resize(n_slots)
	for s_i in range(1, n_slots):
		var slot: Dictionary = actor_slots[s_i] as Dictionary
		var toks: Array
		var ptoks: Array
		var needs_tie: bool
		var use_sect_idx: bool
		if use_meta:
			var sm3: Dictionary = slots_meta_arr[s_i] as Dictionary
			toks = sm3["toks"] as Array
			ptoks = sm3["parsed_toks"] as Array
			needs_tie = bool(sm3["needs_tie"])
			use_sect_idx = bool(sm3["use_sect_idx"])
		else:
			toks = _parse_tie_tokens(slot)
			ptoks = _compile_tie_tokens(toks)
			needs_tie = _tie_tokens_require_existing_tie(toks)
			var ws_s: String = _str(slot, "war_side").to_lower() if req_war_sc else ""
			use_sect_idx = bool(slot.get("same_sect", sc.get("same_sect", false))) or ws_s == "same"
		slot_tie_tokens[s_i] = toks
		slot_parsed_tokens[s_i] = ptoks
		slot_needs_tie[s_i] = needs_tie
		var upool: Array = unary_pools[s_i] as Array
		if needs_tie:
			var pos_map: Dictionary = {}
			for ui in upool.size():
				pos_map[str((upool[ui] as Dictionary).pid)] = ui
			slot_pos_by_pid[s_i] = pos_map
		if use_sect_idx:
			var bsect: Dictionary = {}
			for c_v in upool:
				var sid_k: String = str((c_v as Dictionary).sect_id)
				if sid_k == "":
					continue
				if not bsect.has(sid_k):
					bsect[sid_k] = []
				(bsect[sid_k] as Array).append(c_v)
			slot_by_sect[s_i] = bsect
		elif same_region_sc:
			var breg: Dictionary = {}
			for c_v in upool:
				var rid_k: String = str((c_v as Dictionary).region_id)
				if not breg.has(rid_k):
					breg[rid_k] = []
				(breg[rid_k] as Array).append(c_v)
			slot_by_region[s_i] = breg

	var any_slot_needs_tie: bool = bool(sc_meta["any_slot_needs_tie"]) if use_meta else false
	if not use_meta:
		for s_i in range(1, n_slots):
			if slot_needs_tie[s_i]:
				any_slot_needs_tie = true
				break

	var gd_ref: GameData = ctx.gd as GameData
	var ties_on_sc: bool = Ties.enabled(gd_ref) if gd_ref != null else false
	var ties_cfg_sc: Dictionary = Ties.cfg(gd_ref) if ties_on_sc else {}
	if any_slot_needs_tie and not ties_on_sc:
		return []

	var ties_others_cache: Dictionary
	if ctx.has("_ties_others_cache"):
		ties_others_cache = ctx["_ties_others_cache"] as Dictionary
	else:
		ties_others_cache = {}
		ctx["_ties_others_cache"] = ties_others_cache
	var feat_pid_set_m: Dictionary = ctx.get("_feat_pid_set", {}) as Dictionary
	var has_feat_pid_set: bool = not feat_pid_set_m.is_empty()
	var tie_ix_view: Dictionary = {}
	var ties_tbl_view: Dictionary = {}
	if any_slot_needs_tie:
		if not db_ref.is_tie_index_ready():
			db_ref.ties_of("")
		tie_ix_view = db_ref.tie_index_view()
		ties_tbl_view = db_ref.table_view("ties")

	var a0_pools: Array = []
	a0_pools.resize(n_slots)
	for c0_v in pool0:
		var a0: Dictionary = c0_v as Dictionary
		var pid0: String = str(a0.pid)
		var a0_reg: String = str(a0.region_id)
		var a0_sid: String = str(a0.sect_id)
		var a0_tie_others: Array = []
		if any_slot_needs_tie:
			var cached_to: Variant = ties_others_cache.get(pid0, null)
			if cached_to is Array:
				a0_tie_others = cached_to as Array
			else:
				var rmap_v: Variant = tie_ix_view.get(pid0, null)
				if rmap_v is Dictionary:
					for rid_t in rmap_v as Dictionary:
						var tr_v: Variant = ties_tbl_view.get(rid_t, null)
						if not (tr_v is Dictionary):
							continue
						var trd: Dictionary = tr_v as Dictionary
						var ta_v: Variant = trd.get("a", "")
						var ta: String = ta_v as String if ta_v is String else str(ta_v)
						var other_v: Variant = trd.get("b", "") if ta == pid0 else ta
						var other_pid: String = other_v as String if other_v is String else str(other_v)
						if other_pid != "" and other_pid != pid0 and (not has_feat_pid_set or feat_pid_set_m.has(other_pid)):
							a0_tie_others.append([other_pid, trd])
				ties_others_cache[pid0] = a0_tie_others
			if a0_tie_others.is_empty():
				continue

		var feasible: bool = true
		for s_i in range(1, n_slots):
			var slot: Dictionary = actor_slots[s_i] as Dictionary
			var toks: Array = slot_tie_tokens[s_i] as Array
			var ptoks: Array = slot_parsed_tokens[s_i] as Array
			var src_pool: Array
			var ties_already_checked: bool = false
			if slot_needs_tie[s_i]:
				var pos_map: Dictionary = slot_pos_by_pid[s_i] as Dictionary
				var upool: Array = unary_pools[s_i] as Array
				var check_sr_tie: bool = same_region_sc and a0_reg != ""
				var check_ss_tie: bool = slot_by_sect[s_i] != null
				if check_ss_tie and a0_sid == "":
					feasible = false
					break
				var hit_indices: Array[int] = []
				for pair_to in a0_tie_others:
					var pa_arr: Array = pair_to as Array
					var other_pid: String = pa_arr[0] as String
					var pi_v: Variant = pos_map.get(other_pid, null)
					if pi_v == null:
						continue
					var pi_i: int = int(pi_v)
					if check_sr_tie and str((upool[pi_i] as Dictionary).region_id) != a0_reg:
						continue
					if check_ss_tie and str((upool[pi_i] as Dictionary).sect_id) != a0_sid:
						continue
					if not _matches_parsed_tie_tokens_rec(ties_cfg_sc, ties_on_sc, pa_arr[1] as Dictionary, pid0, ptoks, abs_season):
						continue
					hit_indices.append(pi_i)
				if hit_indices.is_empty():
					feasible = false
					break
				if hit_indices.size() > 1:
					hit_indices.sort()
				src_pool = []
				for hi in hit_indices:
					src_pool.append(upool[hi])
				ties_already_checked = true
			elif slot_by_sect[s_i] != null:
				var sid0: String = str(a0.sect_id)
				if sid0 == "":
					feasible = false
					break
				var bsect_hit: Variant = (slot_by_sect[s_i] as Dictionary).get(sid0, null)
				if bsect_hit == null:
					feasible = false
					break
				src_pool = bsect_hit as Array
			elif slot_by_region[s_i] != null and str(a0.region_id) != "":
				var breg_hit: Variant = (slot_by_region[s_i] as Dictionary).get(str(a0.region_id), null)
				if breg_hit == null:
					feasible = false
					break
				src_pool = breg_hit as Array
			else:
				src_pool = unary_pools[s_i] as Array

			var eff_toks: Array = [] if ties_already_checked else toks
			if n_slots == 2:
				var ck0: String = str(a0.ck)
				for c_v in src_pool:
					var cand: Dictionary = c_v as Dictionary
					var cpid2: String = str(cand.pid)
					if cpid2 == pid0:
						continue
					if not _candidate_matches_slot_pair(ctx, sc, slot, cand, a0, eff_toks):
						continue
					var pair2: Array = [a0, cand]
					var cck2: String = str(cand.ck)
					var pk2: String = (ck0 + "|" + cck2) if ck0 < cck2 else (cck2 + "|" + ck0)
					if not pairs_done_set.has(pk2):
						return pair2
					if not once_flag and fallback.is_empty():
						fallback = pair2
				feasible = false
				break

			var filtered: Array = []
			for c_v in src_pool:
				var cand: Dictionary = c_v as Dictionary
				if str(cand.pid) == pid0:
					continue
				if _candidate_matches_slot_pair(ctx, sc, slot, cand, a0, eff_toks):
					filtered.append(cand)
			if filtered.is_empty():
				feasible = false
				break
			a0_pools[s_i] = filtered
		if not feasible:
			continue

		var sctx := {
			"pools": a0_pools,
			"n_slots": n_slots,
			"done": pairs_done_set,
			"once": once_flag,
			"fallback": fallback,
		}
		var used_pids: Dictionary = {pid0: true}
		var picked: Array = [a0]
		var found_fresh: Array = _backtrack_filtered(sctx, 1, picked, used_pids)
		if not found_fresh.is_empty():
			return found_fresh
	return fallback


static func _tie_tokens_require_existing_tie(tokens: Array) -> bool:
	for tok_v in tokens:
		var tok: String = str(tok_v)
		if (
			tok in ["friend", "rival", "enmity", "debt"]
			or tok.begins_with("min_friend:")
			or tok.begins_with("min_rival:")
			or tok.begins_with("pinned:")
		):
			return true
	return false


static func _backtrack_filtered(sctx: Dictionary, slot_idx: int, picked: Array, used_pids: Dictionary) -> Array:
	if slot_idx >= int(sctx.n_slots):
		if not (sctx.done as Dictionary).has(_canonical_group_key(picked)):
			return picked.duplicate()
		var fb: Array = sctx.fallback as Array
		if not bool(sctx.once) and fb.is_empty():
			fb.append_array(picked)
		return []

	var pool: Array = (sctx.pools as Array)[slot_idx] as Array
	for c_v in pool:
		var cand: Dictionary = c_v as Dictionary
		var pid: String = str(cand.pid)
		if used_pids.has(pid):
			continue
		used_pids[pid] = true
		picked.append(cand)
		var res: Array = _backtrack_filtered(sctx, slot_idx + 1, picked, used_pids)
		picked.pop_back()
		used_pids.erase(pid)
		if not res.is_empty():
			return res
	return []


static func _candidate_matches_slot_unary(
	ctx: Dictionary, sc: Dictionary, slot: Dictionary, slot_idx: int, cand: Dictionary
) -> bool:
	# 1. Explicit cast_keys whitelist.
	var cks: Array = _arr(slot, "cast_keys")
	if not cks.is_empty() and not cks.has(str(cand.ck)):
		return false

	# 2. Sect whitelist (matches sect_key or sect_id).
	var sects: Array = _arr(slot, "sects")
	if not sects.is_empty():
		var ok_s: bool = false
		for sv in sects:
			var ss: String = str(sv).strip_edges()
			if ss != "" and (ss == str(cand.sect_key) or ss == str(cand.sect_id)):
				ok_s = true
				break
		if not ok_s:
			return false

	# 3. Realm, gender, and trait bounds.
	var cand_realm: int = int(cand.realm)
	if cand_realm < int(slot.get("realm_min", 0)) or cand_realm > int(slot.get("realm_max", 99)):
		return false
	var req_gender: String = _str(slot, "gender")
	if req_gender != "" and str(cand.gender) != req_gender:
		return false
	var tr_any: Array = _arr(slot, "traits_any")
	if not tr_any.is_empty():
		var cand_tr: Dictionary = _dict(cand, "traits")
		var ok_tr: bool = false
		for tv in tr_any:
			var ts: String = str(tv).strip_edges()
			if ts != "" and cand_tr.has(ts):
				ok_tr = true
				break
		if not ok_tr:
			return false

	# 4. Scenario region whitelist on actor 0.
	if slot_idx == 0:
		var regions: Array = _arr(sc, "regions")
		if not regions.is_empty():
			var ok_r: bool = false
			for rv in regions:
				if (typeof(rv) == TYPE_INT or typeof(rv) == TYPE_FLOAT) and int(cand.region_cid) == int(rv):
					ok_r = true
					break
				var rs: String = str(rv).strip_edges()
				if rs == str(cand.region_id) or (rs.is_valid_int() and int(cand.region_cid) == int(rs)):
					ok_r = true
					break
			if not ok_r:
				return false

	# 5a. Unary sect-war constraints (slots without `same`/`enemy` relative to actor 0).
	if bool(sc.get("requires_sect_war", false)):
		var ws: String = _str(slot, "war_side").to_lower() if slot_idx > 0 else ""
		if ws != "same" and ws != "enemy":
			var cand_sid: String = str(cand.sect_id)
			var enemies_map: Dictionary = (ctx.war_lookup as Dictionary).enemies as Dictionary
			if cand_sid == "" or not enemies_map.has(cand_sid):
				return false

	return true


static func _candidate_matches_slot_pair(
	ctx: Dictionary, sc: Dictionary, slot: Dictionary, cand: Dictionary, a0: Dictionary, tie_tokens: Array
) -> bool:
	var cand_sid: String = str(cand.sect_id)
	# 5b. Pairwise sect-war constraints vs actor 0.
	if bool(sc.get("requires_sect_war", false)):
		var ws: String = _str(slot, "war_side").to_lower()
		if ws == "same":
			if cand_sid == "" or cand_sid != str(a0.sect_id):
				return false
		elif ws == "enemy":
			if not _are_sects_at_war(ctx.war_lookup as Dictionary, str(a0.sect_id), cand_sid):
				return false

	# 6. Pairwise constraints vs actor 0.
	if bool(sc.get("same_region", false)):
		var r0: String = str(a0.region_id)
		if r0 != "":
			if str(cand.region_id) != r0:
				return false
		elif str(a0.place_id) != "" and str(cand.place_id) != str(a0.place_id):
			return false
	if bool(slot.get("same_sect", sc.get("same_sect", false))) and (cand_sid == "" or cand_sid != str(a0.sect_id)):
		return false
	if bool(slot.get("different_sect", sc.get("different_sect", false))) and cand_sid == str(a0.sect_id):
		return false
	if not tie_tokens.is_empty():
		if not _matches_tie_tokens(
			ctx.db as WorldDB, ctx.gd as GameData, str(a0.pid), str(cand.pid), tie_tokens, int(ctx.abs_season)
		):
			return false
	return true


static func _parse_tie_tokens(slot: Dictionary) -> Array:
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


static func _compile_tie_tokens(tokens: Array) -> Array:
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


static func _matches_parsed_tie_tokens_rec(
	ties_cfg: Dictionary, ties_on: bool, rec: Dictionary, pid0: String, ptoks: Array, abs_season: int
) -> bool:
	for pt_v in ptoks:
		var pt: Array = pt_v as Array
		var kind_i: int = int(pt[0])
		if kind_i == 0:
			if not ties_on:
				return false
			var sv: Variant = rec.get("soft", null)
			if not (sv is Dictionary):
				return false
			var sd0: Dictionary = sv as Dictionary
			if sd0.get("kind") != pt[1]:
				return false
			if pt[1] != "enmity" and int(sd0.get("s", 0)) <= 0:
				return false
			if Ties.soft_s(ties_cfg, rec, pid0, abs_season) <= 0:
				return false
		elif kind_i == 4:
			if not ties_on:
				return false
			var sv4: Variant = rec.get("soft", null)
			if not (sv4 is Dictionary):
				return false
			var sd4: Dictionary = sv4 as Dictionary
			if sd4.get("kind") != pt[1]:
				return false
			if float(int(sd4.get("s", 0))) / 100.0 < float(pt[2]):
				return false
			if float(Ties.soft_s(ties_cfg, rec, pid0, abs_season)) / 100.0 < float(pt[2]):
				return false
		elif kind_i == 1:
			if not ties_on or Ties.debt_s(ties_cfg, rec, abs_season) <= 0:
				return false
		elif kind_i == 2:
			var pv2: Variant = rec.get("pin", null)
			if not (pv2 is Dictionary) or not (pv2 as Dictionary).has(pt[1]):
				return false
		elif kind_i == 3:
			var pv3: Variant = rec.get("pin", null)
			if pv3 is Dictionary and (pv3 as Dictionary).has(pt[1]):
				return false
	return true


static func _matches_tie_tokens(
	db: WorldDB, gd: GameData, pid0: String, pid_c: String, tokens: Array, abs_season: int
) -> bool:
	for tok_v in tokens:
		var tok: String = str(tok_v)
		if tok in ["friend", "rival", "enmity"]:
			if _soft_score_points(gd, db, pid0, pid_c, tok, abs_season) <= 0.0:
				return false
		elif tok == "debt":
			if not Ties.enabled(gd):
				return false
			var rec: Dictionary = db.tie_between(pid0, pid_c)
			if rec.is_empty() or Ties.debt_s(Ties.cfg(gd), rec, abs_season) <= 0:
				return false
		elif tok.begins_with("min_friend:") or tok.begins_with("min_rival:"):
			var parts: PackedStringArray = tok.split(":", true, 1)
			var thr: float = float(parts[1].strip_edges())
			if _soft_score_points(gd, db, pid0, pid_c, parts[0].substr(4), abs_season) < thr - 1e-6:
				return false
		elif tok.begins_with("pinned:"):
			if not Ties.has_pin(db, pid0, pid_c, tok.substr(7).strip_edges()):
				return false
		elif tok.begins_with("not_pinned:"):
			if Ties.has_pin(db, pid0, pid_c, tok.substr(11).strip_edges()):
				return false
	return true


static func _canonical_group_key(picked: Array) -> String:
	var keys: Array = []
	for c_v in picked:
		keys.append(str((c_v as Dictionary).ck))
	keys.sort()
	return "|".join(keys)


static func _pick_scenario_outcome(
	outcomes: Array, picked: Array, seed_str: String, year: int, season: int, sc_id: String, pair_key: String
) -> Dictionary:
	var sum_realm: float = 0.0
	var sum_kv: float = 0.0
	for c_v in picked:
		var cd: Dictionary = c_v as Dictionary
		sum_realm += float(cd.realm)
		sum_kv += float(cd.khi_van)
	var n_p: float = maxf(1.0, float(picked.size()))
	var avg_realm: float = sum_realm / n_p
	var avg_kv: float = sum_kv / n_p

	var eligible: Array = []
	for o_v in outcomes:
		if o_v is Dictionary and avg_realm >= float((o_v as Dictionary).get("min_avg_realm", 0.0)) - 1e-6:
			eligible.append(o_v)
	if eligible.is_empty():
		for o_v in outcomes:
			if o_v is Dictionary:
				eligible.append(o_v)
	if eligible.is_empty():
		return {}

	var weights: Array = []
	var total_w: float = 0.0
	var last_pos: int = -1
	for i in eligible.size():
		var od: Dictionary = eligible[i] as Dictionary
		var w: float = maxf(0.0, float(od.get("weight", 1.0)))
		if str(od.get("id", "")) == "triumph" and w > 0.0:
			var bonus: float = clampf((avg_realm - 1.0) * 0.08 + (avg_kv - 50.0) * 0.005, -0.2, 0.4)
			w *= (1.0 + bonus)
		weights.append(w)
		total_w += w
		if w > 0.0:
			last_pos = i
	if total_w <= 0.0 or last_pos < 0:
		return eligible[0] as Dictionary

	var lrng: RandomNumberGenerator = RngUtils.keyed_rng(
		"cl_out:%s:%d:%d:%s:%s" % [seed_str, year, season, sc_id, pair_key]
	)
	var roll: float = lrng.randf() * total_w
	for i in eligible.size():
		roll -= float(weights[i])
		if roll < 0.0:
			return eligible[i] as Dictionary
	return eligible[last_pos] as Dictionary


static func _execute_scenario_outcome(
	ctx: Dictionary, sc: Dictionary, sc_id: String, outcome: Dictionary, picked: Array
) -> void:
	var db: WorldDB = ctx.db as WorldDB
	var gd: GameData = ctx.gd as GameData
	var idx: Dictionary = ctx.idx as Dictionary
	var cast_by_key: Dictionary = idx.cast_by_key as Dictionary
	var sect_by_key: Dictionary = idx.sect_by_key as Dictionary
	var abs_season: int = int(ctx.abs_season)
	var outcome_id: String = _str(outcome, "id", "default")
	var category: String = _str(sc, "category", "cast_life")
	var is_dispute: bool = outcome_id == "dispute"
	var granted_items: Array = []

	# 1. Ties mutations (`ties_add`).
	if Ties.enabled(gd):
		var cause := {"kind": "cast_life", "scenario": sc_id, "outcome": outcome_id}
		for t_v in _arr(outcome, "ties_add"):
			if t_v is Dictionary:
				var td: Dictionary = t_v as Dictionary
				_apply_tie_mutation(
					gd,
					db,
					_resolve_actor_ref(td, "a_idx", "a", picked, cast_by_key),
					_resolve_actor_ref(td, "b_idx", "b", picked, cast_by_key),
					td,
					abs_season,
					cause,
					is_dispute
				)

	# 2. Trait grants (`grant_traits`).
	if gd.registry != null and gd.registry.has_file(NpcTraits.FILE):
		for tr_v in _arr(outcome, "grant_traits"):
			if not (tr_v is Dictionary):
				continue
			var trd: Dictionary = tr_v as Dictionary
			var pid: String = _resolve_actor_ref(trd, "actor_idx", "actor", picked, cast_by_key)
			if pid == "":
				continue
			var prec: Dictionary = db.get_record("people", pid)
			if prec.is_empty() or not bool(prec.get("alive", false)):
				continue
			var t_list: Array = _arr(trd, "traits")
			if t_list.is_empty():
				var single_t: String = _str(trd, "trait")
				if single_t != "":
					t_list = [single_t]
			var is_permanent: bool = bool(trd.get("permanent", false)) or bool(outcome.get("permanent", false))
			if not t_list.is_empty() and _apply_grant_traits(db, gd, prec, t_list, abs_season, is_permanent):
				db.put("people", prec)
				db.mark_s2_dirty(pid)
				db.mark_hook_dirty(pid)
				BuildGenerator.erase_db_power_cache(db, pid)

	# 3. Flavor gear grants (`grant_gear`, bounded by MAX_NPC_ITEMS).
	var gi: int = 0
	for g_v in _arr(outcome, "grant_gear"):
		if g_v is Dictionary:
			var gd_d: Dictionary = g_v as Dictionary
			var pid: String = _resolve_actor_ref(gd_d, "actor_idx", "actor", picked, cast_by_key)
			var prec: Dictionary = _alive_record(db, pid)
			if not prec.is_empty():
				var iid: String = _apply_grant_gear(ctx, prec, pid, gd_d, sc_id, outcome_id, gi)
				if iid != "":
					granted_items.append(iid)
					db.mark_s2_dirty(pid)
					BuildGenerator.erase_db_power_cache(db, pid)
		gi += 1

	# 4. Systemic ripples: sect_relations & market_shock (zero money creation).
	var ripples := {
		"sect_relations": _apply_sect_relations(db, sect_by_key, picked, _arr(outcome, "sect_relations")),
		"market_shocks":
		_apply_market_shocks(db, gd, sect_by_key, picked, _as_dict_list(outcome.get("market_shock", null)), abs_season),
	}

	# 5. Persistent world flags.
	_apply_world_flags(db, _arr(outcome, "set_world_flags"), _arr(outcome, "clear_world_flags"))

	# 6. Token interpolation & bilingual chronicle/news logging.
	var a0: Dictionary = picked[0] as Dictionary
	var a1: Dictionary = picked[1] as Dictionary if picked.size() >= 2 else {}
	var a2: Dictionary = picked[2] as Dictionary if picked.size() >= 3 else {}
	var tokens := {
		"{a}": str(a0.get("name", "")),
		"{b}": str(a1.get("name", "")),
		"{c}": str(a2.get("name", "")),
		"{sect_a}": _record_name(db, "sects", str(a0.get("sect_id", ""))),
		"{sect_b}": _record_name(db, "sects", str(a1.get("sect_id", ""))),
		"{place}": str(a0.get("place_name", "")),
	}
	var people_refs: Array = []
	var seen_refs: Dictionary = {}
	for c_v in picked:
		_add_unique_str(people_refs, seen_refs, str((c_v as Dictionary).pid))
	for c_v in picked:
		_add_unique_str(people_refs, seen_refs, str((c_v as Dictionary).sect_id))

	var extra := {"category": category, "scenario_id": sc_id, "outcome_id": outcome_id}
	if int(ripples.sect_relations) > 0 or int(ripples.market_shocks) > 0:
		extra["ripples"] = ripples
	var kind: String = str(outcome.get("kind", sc.get("kind", "cast_life"))).strip_edges()
	if kind == "":
		kind = "cast_life"
	_log_cast_event(
		ctx,
		kind,
		"CL-%s-%d-%d" % [sc_id, int(ctx.year), int(ctx.season)],
		outcome,
		tokens,
		people_refs,
		[str(a0.place_id)] if str(a0.place_id) != "" else [],
		granted_items,
		extra
	)


# --- Shared Mutation & Formatting Helpers ---------------------------------------------------------


static func _log_cast_event(
	ctx: Dictionary,
	kind: String,
	ev_id: String,
	src: Dictionary,
	tokens: Dictionary,
	people_refs: Array,
	place_refs: Array,
	items: Array,
	extra: Dictionary
) -> String:
	var h_vi: String = _interpolate(_str(src, "headline_vi"), tokens)
	var h_en: String = _interpolate(_str(src, "headline_en"), tokens)
	var t_vi: String = _interpolate(_str(src, "text_vi"), tokens)
	var t_en: String = _interpolate(_str(src, "text_en"), tokens)
	if h_vi == "" and t_vi != "":
		h_vi = _first_sentence(t_vi)
	if h_en == "" and t_en != "":
		h_en = _first_sentence(t_en)
	var body: String = t_vi if t_vi != "" else (h_vi if h_vi != "" else (t_en if t_en != "" else h_en))
	if body == "":
		return ""
	var ev_data := {
		"id": ev_id,
		"tier": "annal",
		"authored": true,
		"scripted": true,
		"cast_life": true,
		"chronicle": true,
		"newsworthy": true,
		"text_vi": t_vi,
		"text_en": t_en,
		"headline_vi": h_vi,
		"headline_en": h_en,
	}
	ev_data.merge(extra, true)
	var eid: String = (ctx.db as WorldDB).log_event(
		int(ctx.year), int(ctx.season), kind, body, people_refs, place_refs, items, ev_data
	)
	if eid != "":
		(ctx.logged_ids as Array).append(eid)
		if ctx.news != null:
			(ctx.news as Array).append(eid)
	return eid


static func _resolve_actor_ref(
	entry: Dictionary, idx_key: String, ck_key: String, picked: Array, cast_by_key: Dictionary
) -> String:
	if entry.has(idx_key) and entry[idx_key] != null:
		var ai: int = int(entry[idx_key])
		if ai >= 0 and ai < picked.size():
			return str((picked[ai] as Dictionary).pid)
	if entry.has(ck_key):
		var ck: String = _str(entry, ck_key)
		if ck != "":
			return str(cast_by_key.get(ck, ""))
	return ""


static func _resolve_courtship_actor(
	spec: Dictionary, pid_a: String, pid_b: String, cast_by_key: Dictionary
) -> String:
	var who: String = _str(spec, "actor")
	if who == "a":
		return pid_a
	if who == "b":
		return pid_b
	if who != "":
		return str(cast_by_key.get(who, ""))
	return ""


static func _apply_leave_sect(db: WorldDB, actor_id: String, spec: Dictionary) -> bool:
	if db == null or actor_id == "":
		return false
	db.sync_purse(actor_id)
	var rec: Dictionary = db.get_record("people", actor_id)
	if rec.is_empty() or not bool(rec.get("alive", false)):
		return false
	var old_sect_id: String = str(rec.get("sect_id", "")).strip_edges()
	var clear_vow: bool = bool(spec.get("clear_vow", false))
	var changed: bool = false

	if old_sect_id != "":
		var srec: Dictionary = db.get_record("sects", old_sect_id)
		if not srec.is_empty():
			var members: Array = _arr(srec, "members").duplicate(false)
			var sect_dirty: bool = false
			var idx_m: int = members.find(actor_id)
			while idx_m >= 0:
				members.remove_at(idx_m)
				sect_dirty = true
				idx_m = members.find(actor_id)
			if sect_dirty:
				srec["members"] = members
			if str(srec.get("leader_id", "")) == actor_id:
				srec["leader_id"] = ""
				sect_dirty = true
			if sect_dirty:
				db.put("sects", srec)
		rec["former_sect_id"] = old_sect_id
		rec["sect_id"] = ""
		rec["sect_rank"] = ""
		rec["authored_rank"] = ""
		changed = true

	if clear_vow and str(rec.get("marital_status", "")).strip_edges().to_lower() == "vowed":
		rec["marital_status"] = "single"
		changed = true

	if changed:
		db.put("people", rec)
		db.mark_s2_dirty(actor_id)
		db.mark_hook_dirty(actor_id)
	return changed


## Shared structural marriage invariant check for automated NPC-to-NPC marriages
## (cast-life courtships, scenario ties, and scripted-world royal marriages).
## Enforces: distinct living people, age >= [constant InteractionRules.ROMANCE_MIN_AGE] (18),
## not kin, not master/disciple ([code]su_do[/code]), neither has a living [code]dao_lu[/code]
## or [code]"married"[/code] status, and (unless [param allow_vow_break] is explicitly true)
## neither is bound by a personal vow ([code]vowed[/code], [code]vowed_widow[/code],
## [code]solitary[/code]) or an incompatible celibate sect policy ([code]celibate_strict[/code],
## or [code]celibate_elders[/code] at an elder rank).
## Returns [code]{ok: bool, reason: String}[/code].
static func can_pair_marry(
	db: WorldDB, pid_a: String, pid_b: String, allow_vow_break: bool = false
) -> Dictionary:
	if db == null or pid_a == "" or pid_b == "" or pid_a == pid_b:
		return {"ok": false, "reason": "invalid_pair"}
	var pa: Dictionary = db.peek_record("people", pid_a)
	var pb: Dictionary = db.peek_record("people", pid_b)
	if (
		pa.is_empty()
		or pb.is_empty()
		or not bool(pa.get("alive", false))
		or not bool(pb.get("alive", false))
	):
		return {"ok": false, "reason": "not_alive"}
	if (
		float(pa.get("age", InteractionRules.ROMANCE_MIN_AGE)) < InteractionRules.ROMANCE_MIN_AGE
		or float(pb.get("age", InteractionRules.ROMANCE_MIN_AGE)) < InteractionRules.ROMANCE_MIN_AGE
	):
		return {"ok": false, "reason": "underage"}
	if InteractionRules.shares_kin_relation(db, pid_a, pa, pid_b, pb):
		return {"ok": false, "reason": "kin"}
	if InteractionRules.shares_su_do_relation(db, pid_a, pa, pid_b, pb):
		return {"ok": false, "reason": "su_do"}
	if Ties.has_pin(db, pid_a, pid_b, "ket_nghia"):
		return {"ok": false, "reason": "ket_nghia"}
	if InteractionRules.has_living_dao_lu(db, pid_a) or InteractionRules.has_living_dao_lu(db, pid_b):
		return {"ok": false, "reason": "has_living_spouse"}
	for prec in [pa, pb]:
		var rec: Dictionary = prec as Dictionary
		var ms: String = str(rec.get("marital_status", "single")).strip_edges().to_lower()
		if ms == "married":
			return {"ok": false, "reason": "already_married"}
		if not allow_vow_break:
			if ms in InteractionRules.DUAL_CULT_MARITAL_BLOCKS:
				return {"ok": false, "reason": "vowed_status:" + ms}
			var sid: String = str(rec.get("sect_id", "")).strip_edges()
			if sid != "":
				var srec: Dictionary = db.peek_record("sects", sid)
				var policy: String = str(srec.get("marriage_policy", "open")).strip_edges().to_lower()
				if policy == "celibate_strict":
					return {"ok": false, "reason": "celibate_strict"}
				if policy == "celibate_elders":
					var rk_a: String = str(rec.get("authored_rank", "")).strip_edges().to_lower()
					var rk_s: String = str(rec.get("sect_rank", "")).strip_edges().to_lower()
					if (
						rk_a in InteractionRules.CELIBATE_ELDER_RANKS
						or rk_s in InteractionRules.CELIBATE_ELDER_RANKS
					):
						return {"ok": false, "reason": "celibate_elders"}
	return {"ok": true, "reason": ""}


static func _apply_tie_mutation(
	gd: GameData,
	db: WorldDB,
	pid_a: String,
	pid_b: String,
	td: Dictionary,
	abs_season: int,
	cause: Dictionary,
	default_deed: bool
) -> void:
	if (
		pid_a == ""
		or pid_b == ""
		or pid_a == pid_b
		or _alive_record(db, pid_a).is_empty()
		or _alive_record(db, pid_b).is_empty()
	):
		return
	var tkind: String = _str(td, "kind", "friend")
	var delta: int = int(td.get("delta", td.get("s", 20)))
	if tkind == "debt":
		Ties.write_debt(gd, db, pid_a, pid_b, delta, abs_season, {"cause": cause})
	elif tkind == "su_do":
		Ties.set_master(gd, db, pid_b, pid_a, abs_season)
		db.mark_hook_dirty(pid_a)
		db.mark_hook_dirty(pid_b)
	elif tkind == "dao_lu":
		var allow_vow: bool = bool(td.get("allow_vow_break", false))
		if not bool(can_pair_marry(db, pid_a, pid_b, allow_vow).get("ok", false)):
			return
		var dl_res: Dictionary = Ties.add_pinned(gd, db, pid_a, pid_b, "dao_lu", abs_season, true)
		if bool(dl_res.get("ok", false)):
			for married_pid in [pid_a, pid_b]:
				db.sync_purse(married_pid)
				var mrec: Dictionary = db.get_record("people", married_pid)
				if not mrec.is_empty():
					mrec["marital_status"] = "married"
					db.put("people", mrec)
				db.mark_s2_dirty(married_pid)
				db.mark_hook_dirty(married_pid)
	elif tkind == "ket_nghia":
		var pa_kn: Dictionary = db.peek_record("people", pid_a)
		var pb_kn: Dictionary = db.peek_record("people", pid_b)
		if (
			Ties.has_pin(db, pid_a, pid_b, "dao_lu")
			or str(pa_kn.get("spouse_id", "")).strip_edges() == pid_b
			or str(pb_kn.get("spouse_id", "")).strip_edges() == pid_a
		):
			return
		var kn_res: Dictionary = Ties.add_pinned(gd, db, pid_a, pid_b, "ket_nghia", abs_season, true)
		if bool(kn_res.get("ok", false)):
			db.mark_hook_dirty(pid_a)
			db.mark_hook_dirty(pid_b)
	elif tkind in Ties.PINNED:
		Ties.add_pinned(gd, db, pid_a, pid_b, tkind, abs_season, true)
		db.mark_hook_dirty(pid_a)
		db.mark_hook_dirty(pid_b)
	elif tkind in Ties.SOFT:
		var deed: bool = bool(td.get("deed", default_deed and tkind != "friend"))
		Ties.write_soft(gd, db, pid_a, pid_b, tkind, delta, abs_season, {"cause": cause, "deed": deed})


static func _apply_grant_traits(
	db: WorldDB, gd: GameData, prec: Dictionary, traits_arr: Array, abs_season: int, permanent: bool = false
) -> bool:
	var cat: Dictionary = NpcTraits.catalogue(gd)
	var changed: bool = false
	for raw_t in traits_arr:
		var raw_s: String = str(raw_t).strip_edges()
		if raw_s == "":
			continue
		var tid: String = raw_s if cat.by_id.has(raw_s) else str(cat.by_name.get(raw_s.to_lower(), ""))
		if tid == "":
			continue
		var kind: String = str(cat.kind.get(tid, ""))
		if kind == "gained":
			if permanent:
				var already: bool = false
				for ge in _arr(_dict(prec, "npc_traits"), "gained"):
					if ge is Dictionary and str((ge as Dictionary).get("id", "")) == tid:
						already = true
						break
				if not already:
					NpcTraits.grant_authored(gd, prec, [tid], abs_season)
					changed = true
			else:
				var gr_res: String = NpcTraits.grant(gd, prec, tid, abs_season, "", db)
				if gr_res != "refused":
					changed = true
		elif (
			kind in ["path", "lifestyle", "health", "coping"]
			and NpcTraits.grant_v2(gd, prec, tid, abs_season, db) != "refused"
		):
			changed = true
	return changed


static func _apply_grant_gear(
	ctx: Dictionary, prec: Dictionary, pid: String, gear_d: Dictionary, sc_id: String, outcome_id: String, gear_idx: int
) -> String:
	var db: WorldDB = ctx.db as WorldDB
	if db.items_of(pid).size() >= MAX_NPC_ITEMS:
		return ""
	var gd: GameData = ctx.gd as GameData
	var year: int = int(ctx.year)
	var items := ItemFactory.new(gd)
	var ri: int = int(prec.get("realm_index", 0))
	var art: Dictionary = {}
	var named_s: String = _str(gear_d, "named")
	if named_s != "":
		art = items.named_artifact(named_s, ri, db, year)
	else:
		var base_id: String = _str(gear_d, "base")
		if base_id == "" or gd.artifact_base(base_id).is_empty():
			return ""
		var item_rng: RandomNumberGenerator = RngUtils.keyed_rng(
			"cl_gear:%s:%d:%s:%s:%d" % [str(ctx.seed_str), year, sc_id, outcome_id, gear_idx]
		)
		art = items.artifact(item_rng, ri, int(gear_d.get("grade", 1)), str(gear_d.get("element", "none")), base_id)
	if art.is_empty():
		return ""
	var name_vi: String = _str(gear_d, "name_vi")
	var name_en: String = _str(gear_d, "name_en")
	if name_vi != "":
		art["name"] = name_vi
		art["name_vi"] = name_vi
	if name_en != "":
		art["name_en"] = name_en
	art["owner_id"] = pid
	art["authored_scripted"] = true
	return db.add("items", art)


static func _resolve_sect_ref(
	db: WorldDB, sect_by_key: Dictionary, picked: Array, entry: Dictionary, idx_key: String, sect_key: String
) -> String:
	if entry.has(idx_key) and entry[idx_key] != null:
		var ai: int = int(entry[idx_key])
		if ai >= 0 and ai < picked.size():
			return str((picked[ai] as Dictionary).sect_id)
	var raw_v: Variant = entry.get(sect_key, "")
	var raw_s: String = str(raw_v).strip_edges()
	if raw_s == "{sect_a}" and picked.size() >= 1:
		return str((picked[0] as Dictionary).sect_id)
	if raw_s == "{sect_b}" and picked.size() >= 2:
		return str((picked[1] as Dictionary).sect_id)
	return _resolve_sect_id(db, sect_by_key, raw_v)


static func _apply_sect_relations(db: WorldDB, sect_by_key: Dictionary, picked: Array, entries: Array) -> int:
	var count: int = 0
	for raw_e in entries:
		if not (raw_e is Dictionary):
			continue
		var entry: Dictionary = raw_e as Dictionary
		var sid_a: String = _resolve_sect_ref(db, sect_by_key, picked, entry, "a_idx", "a")
		var sid_b: String = _resolve_sect_ref(db, sect_by_key, picked, entry, "b_idx", "b")
		if sid_a == "" or sid_b == "" or sid_a == sid_b:
			continue
		var sa: Dictionary = db.get_record("sects", sid_a)
		var sb: Dictionary = db.get_record("sects", sid_b)
		if sa.is_empty() or sb.is_empty():
			continue
		var delta: float = float(entry.get("delta", 0.0))
		for pair in [[sa, sid_b], [sb, sid_a]]:
			var srec: Dictionary = pair[0]
			var other_id: String = pair[1]
			var att: Dictionary = _dict(srec, "attitude").duplicate(false)
			att[other_id] = clampf(float(att.get(other_id, 0.0)) + delta, -100.0, 100.0)
			srec["attitude"] = att
			db.put("sects", srec)
		count += 1
	return count


static func _apply_market_shocks(
	db: WorldDB, gd: GameData, sect_by_key: Dictionary, picked: Array, entries: Array, abs_season: int
) -> int:
	if entries.is_empty():
		return 0
	var count: int = 0
	var eco_cfg: Dictionary = (
		_dict(gd.file(WorldEconomy.FILE), "classes")
		if (gd.registry != null and gd.registry.has_file(WorldEconomy.FILE))
		else {}
	)
	var p_min_map: Dictionary = _dict(eco_cfg, "p_min")
	var p_max_map: Dictionary = _dict(eco_cfg, "p_max")
	for raw_e in entries:
		if not (raw_e is Dictionary):
			continue
		var entry: Dictionary = raw_e as Dictionary
		var sid: String = _resolve_sect_ref(db, sect_by_key, picked, entry, "actor_idx", "sect")
		if sid == "":
			continue
		var mk: Dictionary = db.get_record(WorldEconomy.TABLE, WorldEconomy.market_id(sid))
		if mk.is_empty():
			continue
		var gk: String = str(entry.get("good_kind", entry.get("class_id", "herb"))).strip_edges()
		if gk == "":
			gk = "herb"
		var delta: float = clampf(float(entry.get("delta", 0.15)), -0.6, 1.0)
		var dur: int = clampi(int(entry.get("duration_seasons", 4)), 1, 24)
		var p_min: float = float(p_min_map.get(gk, 0.5))
		var p_max: float = float(p_max_map.get(gk, 3.0))
		for bucket_key in ["classes", "crafted"]:
			var bucket: Dictionary = _dict(mk, bucket_key)
			for cid in bucket:
				if bucket[cid] is Dictionary:
					var cl: Dictionary = bucket[cid] as Dictionary
					if str(cid) == gk or str(cl.get("kind", "")) == gk:
						cl["p"] = clampf(float(cl.get("p", 1.0)) * (1.0 + delta), p_min, p_max)
		var shocks: Array = _arr(mk, "event_shocks").duplicate(false)
		shocks.append({"kind": gk, "delta": delta, "expires_season": abs_season + dur})
		mk["event_shocks"] = shocks
		db.put(WorldEconomy.TABLE, mk)
		count += 1
	return count


static func _interpolate(text: String, tokens: Dictionary) -> String:
	if text == "" or text.find("{") < 0:
		return text
	var out: String = text
	for tok in tokens:
		out = out.replace(str(tok), str(tokens[tok]))
	return out


static func _first_sentence(text: String) -> String:
	var s: String = text.strip_edges()
	if s == "":
		return ""
	var best: int = -1
	for sep in [". ", "! ", "? ", "。", "！", "？"]:
		var idx: int = s.find(sep)
		if idx >= 0 and (best < 0 or idx < best):
			best = idx + (1 if sep.length() > 1 else sep.length())
	return s.substr(0, best).strip_edges() if best > 0 else s
