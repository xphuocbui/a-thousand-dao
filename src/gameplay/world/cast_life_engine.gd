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
const _S8FastCache = preload("res://src/gameplay/world/s8_fast_cache.gd")
const _AgencyGuards = preload("res://src/gameplay/world/npc_agency_guards.gd")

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
static var _cidx_cache: Dictionary = {}
static var _cl_evictor_reg: bool = false


## Evicts cached lookup tables for [param db_id].
static func evict_db_cache(db_id: int) -> void:
	if db_id < 0:
		_idx_cache.clear()
		_cidx_cache.clear()
	else:
		_idx_cache.erase(db_id)
		_cidx_cache.erase(db_id)
	_S8FastCache.evict_db_cache(db_id)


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
	var cdoc: Dictionary = _S8FastCache.cast_life_compiled(doc)
	var st: Dictionary = _load_state_ro(db)
	var cow_flags: Dictionary = {}
	var logged_ids: Array = []
	var ctx := {
		"db": db,
		"gd": gd,
		"builds": builds,
		"ratings": ratings,
		"doc": doc,
		"cdoc": cdoc,
		"st": st,
		"cow": cow_flags,
		"idx": _build_indices(db, gd),
		"war_ready": false,
		"war_pairs": [],
		"war_lookup": {},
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
	if not courtship_arcs.is_empty() and (year >= int(cdoc["crt_min_year"]) or not (st.get("courtships", {}) as Dictionary).is_empty()) and _tick_courtships(ctx, courtship_arcs):
		state_dirty = true
	if not scenarios.is_empty() and (year >= int(cdoc["sc_min_year"]) or not (st.get("scenario_history", {}) as Dictionary).is_empty()) and _tick_scenarios(ctx, scenarios):
		state_dirty = true
	if state_dirty:
		db.put("world", st)
	return logged_ids


## Returns a deep copy of the persisted `world:w_cast_life` state record from [param db].
static func state(db: WorldDB) -> Dictionary:
	return _empty_state() if db == null else _load_state_ro(db).duplicate(true)


## Returns true when the player is actively courting, bonded with, or holds a protected romance
## claim on [param npc_id] at [param abs_season]. Blocks all NPC-to-NPC courtship stages.
static func is_player_courting(
	db: WorldDB, _gd: GameData, npc_id: String, player_id: String, protected_flags: Array = [], abs_season: int = 0
) -> bool:
	if db == null or npc_id == "" or player_id == "":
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


static func _load_state_ro(db: WorldDB) -> Dictionary:
	var rec: Dictionary = db.peek_record("world", WORLD_STATE_ID)
	if rec.is_empty():
		return _empty_state()
	return {
		"id": WORLD_STATE_ID,
		"scenario_history": _dict(rec, "scenario_history"),
		"courtships": _dict(rec, "courtships"),
		"arrivals": _dict(rec, "arrivals"),
		"arrived_featured": _arr(rec, "arrived_featured"),
	}


static func _ensure_wars(ctx: Dictionary) -> void:
	if bool(ctx["war_ready"]):
		return
	var wp: Array = active_sect_wars(ctx.db as WorldDB)
	ctx["war_pairs"] = wp
	ctx["war_lookup"] = _build_war_lookup(wp)
	ctx["war_ready"] = true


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
	var cow: Dictionary = ctx.cow as Dictionary
	var arrivals: Dictionary = st.arrivals as Dictionary
	var roster: Array = []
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
			if roster.is_empty():
				roster = _featured_roster(ctx.doc as Dictionary, st)
			if unattached_female < 0:
				unattached_female = _count_unattached_female_featured(db, cast_by_key, roster)
			if unattached_female < refill_below and not _any_world_flag(db, forb_flags, abs_season):
				refill_ok = true
		if not normal_ok and not refill_ok:
			continue

		var pid: String = _spawn_arrival_person(ctx, entry, cast_key)
		if pid == "":
			continue

		arrivals = _S8FastCache.cast_life_cow(st, "arrivals", cow) as Dictionary
		var arrived_featured: Array = _S8FastCache.cast_life_cow(st, "arrived_featured", cow) as Array
		cast_by_key[cast_key] = pid
		arrivals[cast_key] = {"year": year, "season": season, "person_id": pid}
		if not arrived_featured.has(cast_key):
			arrived_featured.append(cast_key)
		if not roster.is_empty() and not roster.has(cast_key):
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
	var st: Dictionary = ctx.st as Dictionary
	var cow: Dictionary = ctx.cow as Dictionary
	var courtships: Dictionary = st.courtships as Dictionary
	var crt_stage_maps: Array = (ctx.cdoc as Dictionary)["crt_stage_maps"] as Array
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

	for arc_i in courtship_arcs.size():
		var arc_v: Variant = courtship_arcs[arc_i]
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
		var last_season: int = int(prog.get("last_season", -999999))
		var smap: Dictionary = crt_stage_maps[arc_i] as Dictionary
		var next_stage_num: int = cur_stage + 1
		var st_def: Dictionary = smap.get(next_stage_num, {}) as Dictionary
		if cur_stage <= 0:
			if st_def.is_empty():
				continue
			var min_y0: int = int(st_def.get("min_year", 0))
			var max_y0: int = int(st_def.get("max_year", 0))
			if year < min_y0 or (max_y0 > 0 and year > max_y0):
				continue
		var ref_id: String = "courtship:" + arc_id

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
		_ensure_wars(ctx)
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
		var follow_stage: Dictionary = smap.get(next_stage_num + 1, {}) as Dictionary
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
				dao_lu_ok = bool(dl_res.get("ok", false)) and not bool(dl_res.get("already_spouses", false))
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
		courtships = _S8FastCache.cast_life_cow(st, "courtships", cow) as Dictionary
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
	var cow: Dictionary = ctx.cow as Dictionary
	var history_map: Dictionary = st.scenario_history as Dictionary
	var cdoc: Dictionary = ctx.cdoc as Dictionary
	var sc_compiled: Array = cdoc["sc_compiled"] as Array
	var year: int = int(ctx.year)
	var season: int = int(ctx.season)
	var abs_season: int = int(ctx.abs_season)
	var seed_str: String = str(ctx.seed_str)
	var has_market_shock: int = -1
	var n_sc: int = scenarios.size()
	var sc_rot: int = RngUtils.keyed_index("cl_sc_rot:%s:%d:%d" % [seed_str, year, season], n_sc) if n_sc > 1 else 0

	# Filter static-eligible scenarios BEFORE building the 246-member candidate roster or trait sets.
	# Dynamic gates (world flags, market shocks) are checked here only for early no-op exit and
	# re-evaluated inside the fire loop so intra-season scenario chaining matches sequential parity.
	var iter_idxs: PackedInt32Array = PackedInt32Array()
	var n_iter: int = n_sc
	var iter_start: int = 0
	var use_bucket: bool = season >= 0 and season < 4 and cdoc.has("sc_buckets")
	if use_bucket:
		var buckets: Array = cdoc["sc_buckets"] as Array
		var bmin_y: PackedInt32Array = cdoc["sc_bmin_y"] as PackedInt32Array
		var b_war: PackedInt32Array = buckets[season * 2 + 1] as PackedInt32Array
		var b_peace: PackedInt32Array = buckets[season * 2] as PackedInt32Array
		if b_war.is_empty() or year < bmin_y[season * 2 + 1]:
			return false
		var wb: int = 0
		if b_war.size() > b_peace.size():
			_ensure_wars(ctx)
			if not (ctx.war_pairs as Array).is_empty():
				wb = 1
		if year < bmin_y[season * 2 + wb]:
			return false
		iter_idxs = b_war if wb == 1 else b_peace
		n_iter = iter_idxs.size()
		if n_iter == 0:
			return false
		var lo: int = 0
		var hi: int = n_iter
		while lo < hi:
			var mid: int = (lo + hi) >> 1
			if iter_idxs[mid] < sc_rot:
				lo = mid + 1
			else:
				hi = mid
		iter_start = lo if lo < n_iter else 0

	var static_idxs: Array[int] = []
	var any_initially_ready: bool = false
	for step_i in n_iter:
		var raw_i: int = (sc_rot + step_i) % n_sc
		if use_bucket:
			var bpos: int = iter_start + step_i
			if bpos >= n_iter:
				bpos -= n_iter
			raw_i = iter_idxs[bpos]
		var csc: Dictionary = sc_compiled[raw_i] as Dictionary
		if csc.is_empty() or not bool(csc["eligible_shape"]):
			continue
		var sc_id: String = str(csc["id"])
		var hist: Dictionary = _dict(history_map, sc_id)
		var fires: int = int(hist.get("fires", 0))
		var max_fires: int = int(csc["max_fires"])
		if max_fires > 0 and fires >= max_fires:
			continue
		if fires > 0 and (abs_season - int(hist.get("last_season", -999999))) < int(csc["cooldown_seasons"]):
			continue
		var y_min: int = int(csc["year_min"])
		var y_max: int = int(csc["year_max"])
		var r_sea: int = int(csc["season"])
		if year < y_min or (y_max > 0 and year > y_max) or (r_sea >= 0 and season != r_sea):
			continue
		if bool(csc["requires_sect_war"]):
			_ensure_wars(ctx)
			if (ctx.war_pairs as Array).is_empty():
				continue
		static_idxs.append(raw_i)
		if (
			not any_initially_ready
			and _all_world_flags(db, csc["req_flags"] as Array, abs_season)
			and not _any_world_flag(db, csc["forb_flags"] as Array, abs_season)
		):
			if bool(csc["requires_market_shock"]):
				if has_market_shock < 0:
					has_market_shock = 1 if _has_active_market_shock(db, abs_season) else 0
				if has_market_shock != 0:
					any_initially_ready = true
			else:
				any_initially_ready = true
	if not any_initially_ready:
		return false

	var roster: Array = _featured_roster(doc, st)
	if roster.is_empty():
		return false
	var cidx: Dictionary = _cached_cand_index(db, doc, st, roster, ctx.idx as Dictionary)
	var candidates: Array = cidx["cands"] as Array
	if candidates.is_empty():
		return false

	var busy_pids: Dictionary = {}
	var claimed_cand_pids: Dictionary = {}
	var claims_d: Dictionary = {}
	var arcs_v: Variant = db.table_view("world").get(WorldDB.NPC_ARCS_RECORD_ID, null)
	if arcs_v is Dictionary:
		var claims_v: Variant = (arcs_v as Dictionary).get("actor_claims", null)
		if claims_v is Dictionary and not (claims_v as Dictionary).is_empty():
			claims_d = claims_v as Dictionary
			var by_pid_v: Variant = cidx.get("by_pid", null)
			if claims_d.size() < candidates.size() and by_pid_v is Dictionary:
				var by_pid: Dictionary = by_pid_v as Dictionary
				for raw_cpid in claims_d:
					var cpid: String = raw_cpid as String if raw_cpid is String else str(raw_cpid)
					if by_pid.has(cpid) and WorldTicker.is_actor_claimed(db, cpid, abs_season):
						claimed_cand_pids[cpid] = true
			else:
				for c_v in candidates:
					var cpid: String = str((c_v as Dictionary).pid)
					if claims_d.has(cpid) and WorldTicker.is_actor_claimed(db, cpid, abs_season):
						claimed_cand_pids[cpid] = true
	var fired_count: int = 0
	var dirty: bool = false
	var n_static: int = static_idxs.size()
	var pos: int = 0
	var core: RefCounted = null if WorldSimBackend.force_gdscript else WorldSimBackend.get_core()
	var use_native: bool = (
		core != null and core.has_method(&"cast_life_match_scenarios_batch")
		and db.is_tie_index_ready() and WorldDB.TABLES.has("event_flags")
	)
	var native_params: Dictionary = {}
	if use_native:
		var gd_ref: GameData = ctx.gd as GameData
		var ties_on: bool = Ties.enabled(gd_ref)
		var tie_rates_v: Variant = Ties.cfg(gd_ref).get("rate", null) if ties_on else null
		var tie_rates: Dictionary = tie_rates_v as Dictionary if tie_rates_v is Dictionary else {}
		var war_en_v: Variant = (ctx.war_lookup as Dictionary).get("enemies", null)
		native_params = {
			"sc_compiled": sc_compiled, "static_idxs": PackedInt32Array(static_idxs),
			"cidx": cidx, "check_world_flags": true, "ties_on": ties_on, "rates": tie_rates,
			"rate_friend": int(tie_rates.get("friend", 0)), "rate_rival": int(tie_rates.get("rival", 0)),
			"rate_enmity": int(tie_rates.get("enmity", 0)), "rate_debt": int(tie_rates.get("debt", 0)),
			"abs_season": abs_season, "year": year, "season": season, "seed_str": seed_str,
			"busy_pids": busy_pids, "actor_claims": claims_d,
			"claimed_cand_pids": claimed_cand_pids, "claim_owner": CLAIM_OWNER,
			"war_enemies": war_en_v as Dictionary if war_en_v is Dictionary else {},
		}

	has_market_shock = -1
	while fired_count < max_per_season and pos < n_static:
		var raw_i: int = static_idxs[pos]
		var csc: Dictionary; var sc: Dictionary; var sc_id: String; var hist: Dictionary
		var fires: int; var pairs_done_ro: Array; var pairs_done_set: Dictionary
		var scen_ref_id: String; var picked: Array; var pair_key: String
		var matched_native: bool = false
		if use_native and db.is_tie_index_ready():
			native_params["start_pos"] = pos
			native_params["tie_index"] = db.tie_index_view()
			native_params["ties_tbl"] = db.table_view("ties")
			native_params["event_flags_tbl"] = db.table_view("event_flags")
			native_params["history_map"] = history_map
			native_params["has_market_shock"] = has_market_shock
			var nres_v: Variant = core.call(&"cast_life_match_scenarios_batch", native_params)
			if nres_v is Dictionary and bool((nres_v as Dictionary).get("ok", false)):
				var nres: Dictionary = nres_v as Dictionary
				if bool(nres.get("need_market_shock", false)):
					has_market_shock = 1 if _has_active_market_shock(db, abs_season) else 0
					pos = int(nres.get("next_pos", nres.get("pos", pos)))
					continue
				if not bool(nres.get("matched", false)):
					break
				var sc_idx_n: int = int(nres.get("sc_idx", -1))
				var pidx_v: Variant = nres.get("picked_indices", null)
				if sc_idx_n >= 0 and sc_idx_n < sc_compiled.size() and pidx_v is PackedInt32Array:
					var pidx: PackedInt32Array = pidx_v as PackedInt32Array
					var pidx_ok: bool = not pidx.is_empty()
					if pidx_ok:
						picked = []
						picked.resize(pidx.size())
						for k in pidx.size():
							var ci: int = pidx[k]
							if ci < 0 or ci >= candidates.size():
								pidx_ok = false
								break
							picked[k] = candidates[ci]
					if pidx_ok:
						raw_i = sc_idx_n
						pos = int(nres.get("next_pos", int(nres.get("pos", pos)) + 1))
						csc = sc_compiled[raw_i] as Dictionary
						sc = csc["raw"] as Dictionary
						sc_id = str(nres.get("sc_id", csc["id"]))
						pair_key = str(nres.get("pair_key", ""))
						hist = _dict(history_map, sc_id)
						fires = int(hist.get("fires", 0))
						pairs_done_ro = _arr(hist, "pairs_done")
						pairs_done_set = {}
						for pk in pairs_done_ro:
							pairs_done_set[str(pk)] = true
						scen_ref_id = "scenario:" + sc_id + ":" + str(abs_season)
						matched_native = true
					else:
						use_native = false
				else:
					use_native = false
			else:
				use_native = false
		else:
			use_native = false
		if not matched_native:
			pos += 1
			csc = sc_compiled[raw_i] as Dictionary
			if not _all_world_flags(db, csc["req_flags"] as Array, abs_season) or _any_world_flag(db, csc["forb_flags"] as Array, abs_season):
				continue
			if bool(csc["requires_market_shock"]):
				if has_market_shock < 0:
					has_market_shock = 1 if _has_active_market_shock(db, abs_season) else 0
				if has_market_shock == 0:
					continue
			sc = csc["raw"] as Dictionary
			sc_id = str(csc["id"])
			hist = _dict(history_map, sc_id)
			fires = int(hist.get("fires", 0))
			pairs_done_ro = _arr(hist, "pairs_done")
			pairs_done_set = {}
			for pk in pairs_done_ro:
				pairs_done_set[str(pk)] = true
			var cand_rot: int = RngUtils.keyed_index(
				"cl_rot:%s:%d:%d:%s" % [seed_str, year, season, sc_id], candidates.size()
			)
			scen_ref_id = "scenario:" + sc_id + ":" + str(abs_season)
			picked = _match_scenario_actors_fast(
				ctx, csc, _arr(sc, "actors"), cidx, cand_rot, busy_pids, pairs_done_set, claimed_cand_pids, scen_ref_id
			)
			if picked.is_empty():
				continue
			pair_key = _canonical_group_key(picked)

		var outcome: Dictionary = _pick_scenario_outcome(csc["outcomes"] as Array, picked, seed_str, year, season, sc_id, pair_key)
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
		var pairs_done: Array = pairs_done_ro.duplicate()
		if pair_key != "" and not pairs_done_set.has(pair_key):
			pairs_done.append(pair_key)
		history_map = _S8FastCache.cast_life_cow(st, "scenario_history", cow) as Dictionary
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


static func _cand_traits(cand: Dictionary) -> Dictionary:
	return _S8FastCache.cast_life_cand_traits(cand)


static func _add_cidx_bucket(tbl: Dictionary, key: Variant, idx: int) -> void:
	var arr_v: Variant = tbl.get(key, null)
	if arr_v is Array:
		(arr_v as Array).append(idx)
	else:
		tbl[key] = [idx]


static func _cached_cand_index(
	db: WorldDB, doc: Dictionary, st: Dictionary, roster: Array, idx: Dictionary
) -> Dictionary:
	var cast_by_key: Dictionary = idx.cast_by_key as Dictionary
	var sect_key_by_id: Dictionary = idx.sect_key_by_id as Dictionary
	var region_cid_by_id: Dictionary = idx.region_cid_by_id as Dictionary
	var ppl_tbl: Dictionary = db.table_view("people")
	var places_tbl: Dictionary = db.table_view("places")
	var db_id: int = db.get_instance_id()
	var p_ver: int = db.places_version()
	var n_sects: int = db.count("sects")
	var use_cache: bool = ppl_tbl.size() > 256
	var doc_ro: bool = doc.is_read_only()
	var doc_fc: Variant = doc.get("featured_cast", null)
	var arr_len: int = (st.get("arrived_featured", []) as Array).size() if st.get("arrived_featured") is Array else 0
	var ent: Dictionary = {}
	if use_cache:
		var ev: Variant = _cidx_cache.get(db_id, null)
		if ev is Dictionary:
			var wr: Variant = (ev as Dictionary).get("obj_ref", null)
			if wr is WeakRef and is_same((wr as WeakRef).get_ref(), db):
				ent = ev as Dictionary
	var can_reuse: bool = (
		use_cache and not ent.is_empty() and is_same(ent.get("ppl_tbl_ref"), ppl_tbl)
		and is_same(ent.get("places_tbl_ref"), places_tbl) and int(ent.get("p_ver", -1)) == p_ver
		and int(ent.get("n_sects", -1)) == n_sects and int(ent.get("cbk_len", -1)) == cast_by_key.size()
		and int(ent.get("roster_len", -1)) == roster.size()
		and ((doc_ro and is_same(ent.get("doc_fc_ref"), doc_fc) and int(ent.get("arr_len", -1)) == arr_len)
			or (not doc_ro and ent.get("roster_copy") == roster))
	)
	if can_reuse:
		for mpid in ent["missing_pids"] as Array:
			var mp_v: Variant = ppl_tbl.get(mpid, null)
			if mp_v is Dictionary and (mp_v as Dictionary).get("alive") == true and (mp_v as Dictionary).get("is_player") != true:
				can_reuse = false
				break
	if can_reuse:
		var cidx: Dictionary = ent["cidx"] as Dictionary
		var cands: Array = cidx["cands"] as Array
		var pids: PackedStringArray = cidx["pids"] as PackedStringArray
		var realms: PackedInt32Array = cidx["realms"] as PackedInt32Array
		var rcids: PackedInt32Array = cidx["rcids"] as PackedInt32Array
		var genders: PackedStringArray = cidx["genders"] as PackedStringArray
		var n_c: int = int(cidx["n"])
		var realm_dirty: bool = false
		var reg_dirty: bool = false; var sect_dirty: bool = false; var gen_dirty: bool = false
		var clear_tr: bool = bool(cidx["traits_touched"])
		for i in n_c:
			var c: Dictionary = cands[i] as Dictionary
			var prec_v: Variant = ppl_tbl.get(pids[i], null)
			if not is_same(prec_v, c["_prec"]):
				can_reuse = false
				break
			var prec: Dictionary = prec_v as Dictionary
			if prec.get("alive") != true or prec.get("is_player") == true:
				can_reuse = false
				break
			var rl: int = int(prec.get("realm_index", 0))
			if rl != realms[i]:
				realms[i] = rl; c["realm"] = rl; realm_dirty = true
			var pl_v: Variant = prec.get("location_id", "")
			var pl_id: String = pl_v as String if pl_v is String else str(pl_v)
			if pl_id != str(c["place_id"]):
				var pl_rec_v: Variant = places_tbl.get(pl_id, null) if pl_id != "" else null
				var pl_rec: Dictionary = pl_rec_v as Dictionary if pl_rec_v is Dictionary else {}
				var rid_v: Variant = pl_rec.get("region_id", "")
				var rid: String = rid_v as String if rid_v is String else str(rid_v)
				var rcid: int = int(region_cid_by_id.get(rid, -1))
				if rid != str(c["region_id"]) or rcid != rcids[i]:
					reg_dirty = true
				c["place_id"] = pl_id
				c["place_name"] = str(pl_rec.get("name", ""))
				c["region_id"] = rid
				c["region_cid"] = rcid
				rcids[i] = rcid
			var sid_v: Variant = prec.get("sect_id", "")
			var sid: String = sid_v as String if sid_v is String else str(sid_v)
			if sid != str(c["sect_id"]):
				c["sect_id"] = sid
				c["sect_key"] = str(sect_key_by_id.get(sid, ""))
				sect_dirty = true
			var tp_v: Variant = prec.get("thien_phu", null)
			c["khi_van"] = float((tp_v as Dictionary).get("khi_van", 50.0)) if tp_v is Dictionary else 50.0
			var gv: Variant = prec.get("gender", "")
			var gs: String = gv as String if gv is String else str(gv)
			if gs != genders[i]:
				genders[i] = gs
				c["gender"] = gs
				gen_dirty = true
			var nv: Variant = prec.get("name", c["ck"])
			if nv != c["name"]:
				c["name"] = str(nv)
			if clear_tr:
				c.erase("traits")
		if can_reuse:
			if clear_tr:
				(cidx["by_trait"] as Dictionary).clear()
				cidx["by_trait_ready"] = false
				cidx["traits_touched"] = false
			if realm_dirty:
				cidx["realms"] = realms
			if reg_dirty:
				cidx["rcids"] = rcids
				var by_reg := {}
				var by_rcid := {}
				for i in n_c:
					var rid_s: String = str((cands[i] as Dictionary)["region_id"])
					if rid_s != "": _add_cidx_bucket(by_reg, rid_s, i)
					if rcids[i] >= 0: _add_cidx_bucket(by_rcid, rcids[i], i)
				cidx["by_reg"] = by_reg; cidx["by_rcid"] = by_rcid
			if sect_dirty:
				var by_sect := {}
				for i in n_c:
					var cd: Dictionary = cands[i] as Dictionary
					var sid_s: String = str(cd["sect_id"])
					var sk_s: String = str(cd["sect_key"])
					if sid_s != "": _add_cidx_bucket(by_sect, sid_s, i)
					if sk_s != "" and sk_s != sid_s: _add_cidx_bucket(by_sect, sk_s, i)
				cidx["by_sect"] = by_sect
			if gen_dirty:
				cidx["genders"] = genders
				var by_g := {}
				for i in n_c:
					if genders[i] != "": _add_cidx_bucket(by_g, genders[i], i)
				cidx["by_gender"] = by_g
			return cidx

	var out: Array = _build_featured_candidates(db, roster, idx)
	var built: Dictionary = _S8FastCache.cast_life_build_cand_index(out)
	if use_cache:
		if not _cl_evictor_reg:
			_cl_evictor_reg = true
			WorldDB.register_cache_evictor(&"CastLifeEngine", Callable(CastLifeEngine, "evict_db_cache"))
		var missing_pids: Array = []
		for ck_v in roster:
			var pid_v: Variant = cast_by_key.get(ck_v as String if ck_v is String else str(ck_v), null)
			if pid_v != null:
				var pid: String = pid_v as String if pid_v is String else str(pid_v)
				var prec_v: Variant = ppl_tbl.get(pid, null)
				if prec_v is Dictionary and ((prec_v as Dictionary).get("alive") != true or (prec_v as Dictionary).get("is_player") == true):
					missing_pids.append(pid)
		if _cidx_cache.size() >= 16:
			_cidx_cache.clear()
		_cidx_cache[db_id] = {
			"obj_ref": weakref(db), "ppl_tbl_ref": ppl_tbl, "places_tbl_ref": places_tbl,
			"p_ver": p_ver, "n_sects": n_sects, "cbk_len": cast_by_key.size(),
			"roster_len": roster.size(), "doc_fc_ref": doc_fc, "arr_len": arr_len,
			"roster_copy": [] if doc_ro else roster.duplicate(), "missing_pids": missing_pids, "cidx": built,
		}
	return built


static func _has_active_market_shock(db: WorldDB, abs_season: int) -> bool:
	for mk_v in db.all(WorldEconomy.TABLE):
		if not (mk_v is Dictionary):
			continue
		for sh_v in _arr(mk_v as Dictionary, "event_shocks"):
			if sh_v is Dictionary and int((sh_v as Dictionary).get("expires_season", 0)) > abs_season:
				return true
	return false


static func _match_scenario_actors_fast(
	ctx: Dictionary, csc: Dictionary, _actor_slots: Array, cidx: Dictionary,
	cand_rot: int, busy_pids: Dictionary, pairs_done_set: Dictionary,
	claimed_cand_pids: Dictionary, scen_ref_id: String
) -> Array:
	var n_slots: int = int(csc["n_slots"])
	if n_slots == 0 or int(cidx["n"]) < n_slots:
		return []
	var db_ref: WorldDB = ctx.db as WorldDB
	var abs_season: int = int(ctx.abs_season)
	var claimed_skip: Dictionary = {}
	if not claimed_cand_pids.is_empty():
		for cpid in claimed_cand_pids:
			var cs: String = str(cpid)
			if WorldTicker.is_actor_claimed(db_ref, cs, abs_season, CLAIM_OWNER, scen_ref_id):
				claimed_skip[cs] = true
	var cslots: Array = csc["slots"] as Array
	var enemies_map: Dictionary = (ctx.war_lookup as Dictionary).get("enemies", {}) as Dictionary if bool(csc["requires_sect_war"]) else {}
	var unary_pools: Array = []
	unary_pools.resize(n_slots)
	for s_i in n_slots:
		var pool: Array = _S8FastCache.cast_life_filter_slot_pool(cidx, csc, cslots[s_i] as Dictionary, s_i, cand_rot, busy_pids, claimed_skip, enemies_map)
		if pool.is_empty():
			return []
		unary_pools[s_i] = pool
	var once_flag: bool = bool(csc["once_per_pair"])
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
	var slot_by_sect: Array = []
	var slot_by_region: Array = []
	var slot_pos_by_pid: Array = []
	slot_by_sect.resize(n_slots)
	slot_by_region.resize(n_slots)
	slot_pos_by_pid.resize(n_slots)
	for s_i in range(1, n_slots):
		var csl: Dictionary = cslots[s_i] as Dictionary
		var upool: Array = unary_pools[s_i] as Array
		if bool(csl["needs_tie"]):
			var pos_map: Dictionary = {}
			for ui in upool.size():
				pos_map[str((upool[ui] as Dictionary).pid)] = ui
			slot_pos_by_pid[s_i] = pos_map
		if bool(csl["use_sect_idx"]):
			var bsect: Dictionary = {}
			for c_v in upool:
				var sid_k: String = str((c_v as Dictionary).sect_id)
				if sid_k != "":
					if not bsect.has(sid_k):
						bsect[sid_k] = []
					(bsect[sid_k] as Array).append(c_v)
			slot_by_sect[s_i] = bsect
		elif bool(csl["use_reg_idx"]):
			var breg: Dictionary = {}
			for c_v in upool:
				var rid_k: String = str((c_v as Dictionary).region_id)
				if not breg.has(rid_k):
					breg[rid_k] = []
				(breg[rid_k] as Array).append(c_v)
			slot_by_region[s_i] = breg
	var any_slot_needs_tie: bool = bool(csc["any_needs_tie"])
	var gd_ref: GameData = ctx.gd as GameData
	var ties_on: bool = Ties.enabled(gd_ref)
	var ties_cfg: Dictionary = Ties.cfg(gd_ref) if ties_on else {}
	var a0_pools: Array = []
	a0_pools.resize(n_slots)
	for c0_v in pool0:
		var a0: Dictionary = c0_v as Dictionary
		var pid0: String = str(a0.pid)
		var a0_tie_others: Array = []
		var a0_tie_by_other: Dictionary = {}
		if any_slot_needs_tie:
			var ties_arr: Array = db_ref.ties_of(pid0)
			if ties_arr.is_empty():
				continue
			for tr_v in ties_arr:
				var trd: Dictionary = tr_v as Dictionary
				var ta: String = str(trd.get("a", ""))
				var other_pid: String = str(trd.get("b", "")) if ta == pid0 else ta
				if other_pid != "" and other_pid != pid0:
					a0_tie_others.append(other_pid)
					a0_tie_by_other[other_pid] = trd
			if a0_tie_others.is_empty():
				continue
		var feasible: bool = true
		for s_i in range(1, n_slots):
			var csl: Dictionary = cslots[s_i] as Dictionary
			var src_pool: Array
			if bool(csl["needs_tie"]):
				var pos_map: Dictionary = slot_pos_by_pid[s_i] as Dictionary
				var upool: Array = unary_pools[s_i] as Array
				var hit_indices: Array[int] = []
				for other_pid in a0_tie_others:
					var pi_v: Variant = pos_map.get(other_pid, null)
					if pi_v != null:
						hit_indices.append(int(pi_v))
				if hit_indices.is_empty():
					feasible = false
					break
				if hit_indices.size() > 1:
					hit_indices.sort()
				src_pool = []
				for hi in hit_indices:
					src_pool.append(upool[hi])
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
			var filtered: Array = []
			var ptoks: Array = csl["parsed_toks"] as Array
			var has_ptoks: bool = not ptoks.is_empty()
			for c_v in src_pool:
				var cand: Dictionary = c_v as Dictionary
				var cpid: String = str(cand.pid)
				if cpid == pid0:
					continue
				if not _candidate_matches_slot_pair(ctx, csc, csl, cand, a0):
					continue
				if has_ptoks:
					var trec: Dictionary = (
						(a0_tie_by_other.get(cpid, {}) as Dictionary)
						if any_slot_needs_tie
						else db_ref.tie_between(pid0, cpid)
					)
					if not _matches_parsed_tie_tokens_rec(ties_cfg, ties_on, trec, pid0, ptoks, abs_season):
						continue
				filtered.append(cand)
			if filtered.is_empty():
				feasible = false
				break
			a0_pools[s_i] = filtered
		if not feasible:
			continue
		var sctx := {"pools": a0_pools, "n_slots": n_slots, "done": pairs_done_set, "once": once_flag, "fallback": fallback}
		var found_fresh: Array = _backtrack_filtered(sctx, 1, [a0], {pid0: true})
		if not found_fresh.is_empty():
			return found_fresh
	return fallback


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


static func _candidate_matches_slot_pair(
	ctx: Dictionary, csc: Dictionary, csl: Dictionary, cand: Dictionary, a0: Dictionary
) -> bool:
	var cand_sid: String = str(cand.sect_id)
	# 5b. Pairwise sect-war constraints vs actor 0.
	if bool(csc["requires_sect_war"]):
		var ws: String = str(csl["war_side"])
		if ws == "same":
			if cand_sid == "" or cand_sid != str(a0.sect_id):
				return false
		elif ws == "enemy":
			if not _are_sects_at_war(ctx.war_lookup as Dictionary, str(a0.sect_id), cand_sid):
				return false

	# 6. Pairwise constraints vs actor 0.
	if bool(csc["same_region"]):
		var r0: String = str(a0.region_id)
		if r0 != "":
			if str(cand.region_id) != r0:
				return false
		elif str(a0.place_id) != "" and str(cand.place_id) != str(a0.place_id):
			return false
	if bool(csl["same_sect"]) and (cand_sid == "" or cand_sid != str(a0.sect_id)):
		return false
	if bool(csl["different_sect"]) and cand_sid == str(a0.sect_id):
		return false
	return true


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
			if not ties_on or rec.is_empty() or Ties.debt_s(ties_cfg, rec, abs_season) <= 0:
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
		if _AgencyGuards.has_su_do_fallout_or_feud_block(db, db.peek_record("people", pid_a), db.peek_record("people", pid_b), pid_a, pid_b): return
		if bool(Ties.set_master(gd, db, pid_b, pid_a, abs_season).get("ok", false)): db.mark_hook_dirty(pid_a); db.mark_hook_dirty(pid_b)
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
