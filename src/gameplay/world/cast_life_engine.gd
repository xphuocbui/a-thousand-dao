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
## All persistent tracking lives in `WorldDB` table `"world"`, record id `"w_cast_life"`.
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
## Soft safety ceiling on an NPC's total item count before skipping optional `grant_gear`.
const MAX_NPC_ITEMS := 64
## Default cap on autonomous scenarios fired per season across the continent.
const DEFAULT_MAX_SCENARIOS_PER_SEASON := 2
## Default cap on courtship stage advances per season across the continent.
const DEFAULT_MAX_COURTSHIPS_PER_SEASON := 1
## Minimum player attitude that locks an NPC out of NPC-to-NPC courtship progression.
const PLAYER_COURT_ATTITUDE_THRESHOLD := 35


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
	var abs_season: int = year * spy + season
	var seed_str: String = _world_seed(db)
	var eff_player_id: String = player_id if player_id != "" else db.player_id()

	var st: Dictionary = _load_state(db)
	var state_dirty: bool = false
	var logged_ids: Array = []

	var idx: Dictionary = _build_indices(db, gd)
	var war_pairs: Array = active_sect_wars(db)
	var war_lookup: Dictionary = _build_war_lookup(war_pairs)

	# --- Subsystem 1: Timed & Condition-Triggered Cast Arrivals (runs first) ----------------------
	if not timed_arrivals.is_empty():
		var arr_res: Dictionary = _tick_arrivals(
			db, gd, builds, ratings, doc, timed_arrivals, st, idx, year, season, abs_season, seed_str, news
		)
		if bool(arr_res.dirty):
			state_dirty = true
		logged_ids.append_array(arr_res.ids as Array)

	# --- Subsystem 2: Authored Multi-Stage NPC-to-NPC Courtship Arcs ------------------------------
	if not courtship_arcs.is_empty():
		var court_res: Dictionary = _tick_courtships(
			db, gd, doc, courtship_arcs, st, idx, war_lookup, eff_player_id, year, season, abs_season, news
		)
		if bool(court_res.dirty):
			state_dirty = true
		logged_ids.append_array(court_res.ids as Array)

	# --- Subsystem 3: Condition-Triggered Autonomous Cast Life Scenarios --------------------------
	if not scenarios.is_empty():
		var sc_res: Dictionary = _tick_scenarios(
			db, gd, doc, scenarios, st, idx, war_pairs, war_lookup, year, season, abs_season, seed_str, news
		)
		if bool(sc_res.dirty):
			state_dirty = true
		logged_ids.append_array(sc_res.ids as Array)

	if state_dirty:
		db.put("world", st)

	return logged_ids


## Returns a deep copy of the persisted `world:w_cast_life` state record from [param db].
static func state(db: WorldDB) -> Dictionary:
	if db == null:
		return _empty_state()
	return _load_state(db).duplicate(true)


## Returns true when the player is actively courting, bonded with, or holds a protected romance
## claim on [param npc_id] at [param abs_season]. Blocks all NPC-to-NPC courtship stages.
static func is_player_courting(
	db: WorldDB,
	_gd: GameData,
	npc_id: String,
	player_id: String,
	protected_flags: Array = [],
	abs_season: int = 0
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
	for raw_f in protected_flags:
		var fs: String = str(raw_f).strip_edges()
		if fs != "" and not flags_to_check.has(fs):
			flags_to_check.append(fs)
	var ck: String = str(prec.get("cast_key", "")).strip_edges() if not prec.is_empty() else ""
	if ck != "":
		for auto_f in [
			"ov_her_%s_bonded" % ck,
			"story_seed2_%s_dao_lu" % ck,
			"cl_player_claimed_%s" % ck,
		]:
			if not flags_to_check.has(auto_f):
				flags_to_check.append(auto_f)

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
		var w_list: Array = _arr(wars_rec, "wars")
		for w_v in w_list:
			if not (w_v is Dictionary):
				continue
			var wd: Dictionary = w_v as Dictionary
			var sa: String = str(wd.get("a", "")).strip_edges()
			var sb: String = str(wd.get("d", "")).strip_edges()
			_record_war_pair(db, seen, pairs, sa, sb)

	for s_v in db.all("sects"):
		if not (s_v is Dictionary):
			continue
		var s: Dictionary = s_v as Dictionary
		if str(s.get("status", "active")) != "active":
			continue
		var sid: String = str(s.get("id", "")).strip_edges()
		if sid == "":
			continue
		for opp_v in _arr(s, "wars"):
			_record_war_pair(db, seen, pairs, sid, str(opp_v).strip_edges())
		var rel_v: Variant = s.get("relation", null)
		if rel_v is Dictionary:
			var rel: Dictionary = rel_v as Dictionary
			for opp_k in rel:
				if str(rel[opp_k]) == "war":
					_record_war_pair(db, seen, pairs, sid, str(opp_k).strip_edges())

	pairs.sort_custom(func(x: Array, y: Array) -> bool:
		return str(x[0]) < str(y[0]) or (str(x[0]) == str(y[0]) and str(x[1]) < str(y[1]))
	)
	return pairs


# --- State & Index Helpers ------------------------------------------------------------------------

static func _empty_state() -> Dictionary:
	return {
		"id": WORLD_STATE_ID,
		"scenario_history": {},
		"courtships": {},
		"arrivals": {},
		"arrived_featured": [],
	}


static func _load_state(db: WorldDB) -> Dictionary:
	var rec: Dictionary = db.get_record("world", WORLD_STATE_ID)
	if rec.is_empty():
		return _empty_state()
	var sh_v: Variant = rec.get("scenario_history", null)
	var ct_v: Variant = rec.get("courtships", null)
	var ar_v: Variant = rec.get("arrivals", null)
	var af_v: Variant = rec.get("arrived_featured", null)
	return {
		"id": WORLD_STATE_ID,
		"scenario_history": (sh_v as Dictionary).duplicate(true) if sh_v is Dictionary else {},
		"courtships": (ct_v as Dictionary).duplicate(true) if ct_v is Dictionary else {},
		"arrivals": (ar_v as Dictionary).duplicate(true) if ar_v is Dictionary else {},
		"arrived_featured": (af_v as Array).duplicate(true) if af_v is Array else [],
	}


static func _resolve_data(gd: GameData, data_override: Variant) -> Dictionary:
	if data_override is Dictionary:
		return data_override as Dictionary
	if gd == null:
		return {}
	return gd.cast_life_events()


static func _arr(d: Dictionary, key: String) -> Array:
	var v: Variant = d.get(key, null)
	return v as Array if v is Array else []


static func _dict(d: Dictionary, key: String) -> Dictionary:
	var v: Variant = d.get(key, null)
	return v as Dictionary if v is Dictionary else {}


static func _world_seed(db: WorldDB) -> String:
	if db != null and db.has_record("world", "w_meta"):
		return str(db.get_record("world", "w_meta").get("seed", ""))
	return ""


static func _build_indices(db: WorldDB, gd: GameData) -> Dictionary:
	var cast_by_key: Dictionary = {}
	for rec_v in db.table_view("people").values():
		var rec: Dictionary = rec_v as Dictionary
		var ck_v: Variant = rec.get("cast_key", null)
		if ck_v is String and not (ck_v as String).is_empty():
			var ck: String = ck_v as String
			if not cast_by_key.has(ck):
				cast_by_key[ck] = str(rec.get("id", ""))

	var sect_by_key: Dictionary = {}
	var sect_key_by_id: Dictionary = {}
	for s_v in db.all("sects"):
		var srec: Dictionary = s_v as Dictionary
		var sid: String = str(srec.get("id", ""))
		var sk_v: Variant = srec.get("key", null)
		if sk_v is String and not (sk_v as String).is_empty():
			var sk: String = sk_v as String
			if not sect_by_key.has(sk):
				sect_by_key[sk] = sid
			if sid != "":
				sect_key_by_id[sid] = sk

	var place_by_cid: Dictionary = {}
	for p_v in db.all("places"):
		var pd: Dictionary = p_v as Dictionary
		if pd.has("continent_id") and pd["continent_id"] != null:
			var cid: int = int(pd["continent_id"])
			if not place_by_cid.has(cid):
				place_by_cid[cid] = str(pd.get("id", ""))

	var region_cid_by_id: Dictionary = {}
	for r_v in db.all("regions"):
		var rd: Dictionary = r_v as Dictionary
		var rid: String = str(rd.get("id", ""))
		if rid != "" and rd.has("continent_id") and rd["continent_id"] != null:
			region_cid_by_id[rid] = int(rd["continent_id"])

	var wg: Dictionary = gd.world_gen() if (gd.registry != null and gd.registry.has_file("world_generation")) else {}
	var authored_ranks: Dictionary = _dict(_dict(wg, "continent"), "authored_rank")

	return {
		"cast_by_key": cast_by_key,
		"sect_by_key": sect_by_key,
		"sect_key_by_id": sect_key_by_id,
		"place_by_cid": place_by_cid,
		"region_cid_by_id": region_cid_by_id,
		"authored_ranks": authored_ranks,
	}


static func _record_war_pair(db: WorldDB, seen: Dictionary, pairs: Array, sa: String, sb: String) -> void:
	if sa == "" or sb == "" or sa == sb:
		return
	var ra: Dictionary = db.peek_record("sects", sa)
	var rb: Dictionary = db.peek_record("sects", sb)
	if not ra.is_empty() and str(ra.get("status", "active")) != "active":
		return
	if not rb.is_empty() and str(rb.get("status", "active")) != "active":
		return
	var lo: String = sa if sa < sb else sb
	var hi: String = sb if sa < sb else sa
	var key: String = "%s|%s" % [lo, hi]
	if seen.has(key):
		return
	seen[key] = true
	pairs.append([lo, hi])


static func _build_war_lookup(war_pairs: Array) -> Dictionary:
	var pair_set: Dictionary = {}
	var enemies: Dictionary = {}
	for wp in war_pairs:
		if not (wp is Array) or (wp as Array).size() < 2:
			continue
		var a: String = str((wp as Array)[0])
		var b: String = str((wp as Array)[1])
		var lo: String = a if a < b else b
		var hi: String = b if a < b else a
		pair_set["%s|%s" % [lo, hi]] = true
		if not enemies.has(a):
			enemies[a] = {}
		(enemies[a] as Dictionary)[b] = true
		if not enemies.has(b):
			enemies[b] = {}
		(enemies[b] as Dictionary)[a] = true
	return {"pair_set": pair_set, "enemies": enemies}


static func _are_sects_at_war(war_lookup: Dictionary, sid_a: String, sid_b: String) -> bool:
	if sid_a == "" or sid_b == "" or sid_a == sid_b:
		return false
	var lo: String = sid_a if sid_a < sid_b else sid_b
	var hi: String = sid_b if sid_a < sid_b else sid_a
	return (war_lookup.pair_set as Dictionary).has("%s|%s" % [lo, hi])


static func _has_any_dao_lu(db: WorldDB, pid: String) -> bool:
	if pid == "":
		return false
	for rec in db.ties_of(pid):
		var pin_v: Variant = (rec as Dictionary).get("pin", null)
		if not (pin_v is Dictionary) or not (pin_v as Dictionary).has("dao_lu"):
			continue
		var a: String = str((rec as Dictionary).get("a", ""))
		var b: String = str((rec as Dictionary).get("b", ""))
		var other: String = b if a == pid else a
		if other != "" and bool(db.peek_record("people", other).get("alive", false)):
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


static func _soft_score_points(gd: GameData, db: WorldDB, pid_a: String, pid_b: String, kind: String, abs_season: int) -> float:
	if not Ties.enabled(gd) or pid_a == "" or pid_b == "" or pid_a == pid_b:
		return 0.0
	var rec: Dictionary = db.tie_between(pid_a, pid_b)
	if rec.is_empty():
		return 0.0
	var soft: Dictionary = _dict(rec, "soft")
	if str(soft.get("kind", "")) != kind:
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
	for raw_ck in _arr(doc, "featured_cast"):
		var ck: String = str(raw_ck).strip_edges()
		if ck != "" and not seen.has(ck):
			seen[ck] = true
			out.append(ck)
	for raw_ck in _arr(st, "arrived_featured"):
		var ck: String = str(raw_ck).strip_edges()
		if ck != "" and not seen.has(ck):
			seen[ck] = true
			out.append(ck)
	out.sort()
	return out


static func _count_unattached_female_featured(db: WorldDB, cast_by_key: Dictionary, roster: Array) -> int:
	var count: int = 0
	for ck_v in roster:
		var pid: String = str(cast_by_key.get(str(ck_v), ""))
		if pid == "":
			continue
		var prec: Dictionary = db.peek_record("people", pid)
		if prec.is_empty() or not bool(prec.get("alive", false)):
			continue
		if str(prec.get("gender", "")) != "female":
			continue
		if _has_any_dao_lu(db, pid):
			continue
		count += 1
	return count


# --- Subsystem 1: Timed & Condition-Triggered Cast Arrivals ---------------------------------------

static func _tick_arrivals(
	db: WorldDB,
	gd: GameData,
	builds: BuildGenerator,
	ratings: Variant,
	doc: Dictionary,
	timed_arrivals: Array,
	st: Dictionary,
	idx: Dictionary,
	year: int,
	season: int,
	abs_season: int,
	seed_str: String,
	news: Array
) -> Dictionary:
	var cast_by_key: Dictionary = idx.cast_by_key as Dictionary
	var sect_by_key: Dictionary = idx.sect_by_key as Dictionary
	var place_by_cid: Dictionary = idx.place_by_cid as Dictionary
	var authored_ranks: Dictionary = idx.authored_ranks as Dictionary

	var arrivals: Dictionary = st.arrivals as Dictionary
	var arrived_featured: Array = st.arrived_featured as Array
	var roster: Array = _featured_roster(doc, st)
	var unattached_female: int = -1

	var dirty: bool = false
	var ids: Array = []

	for entry_v in timed_arrivals:
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v as Dictionary
		var cast_key: String = str(entry.get("cast_key", "")).strip_edges()
		if cast_key == "" or arrivals.has(cast_key) or cast_by_key.has(cast_key):
			continue

		var trig: Dictionary = _dict(entry, "trigger")
		var year_min: int = int(trig.get("year_min", 0))
		var year_max: int = int(trig.get("year_max", 0))
		var req_season: int = int(trig.get("season", -1))
		if year_max > 0 and year > year_max:
			continue
		if req_season >= 0 and season != req_season:
			continue

		var req_flags: Array = _arr(trig, "requires_flags")
		var forb_flags: Array = _arr(trig, "forbidden_flags")
		var normal_ok: bool = (
			year >= year_min
			and _all_world_flags(db, req_flags, abs_season)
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

		var pid: String = _spawn_arrival_person(
			db, gd, builds, ratings, entry, cast_key, year, abs_season, seed_str,
			sect_by_key, place_by_cid, authored_ranks
		)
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
		var ties_add: Array = _arr(entry, "ties_add")
		if not ties_add.is_empty() and Ties.enabled(gd):
			for t_v in ties_add:
				if not (t_v is Dictionary):
					continue
				var td: Dictionary = t_v as Dictionary
				var pid_a: String = pid
				var pid_b: String = ""
				if td.has("other"):
					pid_b = str(cast_by_key.get(str(td.get("other", "")).strip_edges(), ""))
				else:
					var ck_a: String = str(td.get("a", cast_key)).strip_edges()
					var ck_b: String = str(td.get("b", "")).strip_edges()
					pid_a = str(cast_by_key.get(ck_a, ""))
					pid_b = str(cast_by_key.get(ck_b, ""))
				_apply_tie_mutation(gd, db, pid_a, pid_b, td, abs_season, {"kind": "cast_arrival", "cast_key": cast_key}, false)

		# Apply world flags.
		for wf_v in _arr(entry, "set_world_flags"):
			var wf: String = str(wf_v).strip_edges()
			if wf != "":
				_EventStore.set_flag(db, "world", wf, -1, true)
		for cf_v in _arr(entry, "clear_world_flags"):
			var cf: String = str(cf_v).strip_edges()
			if cf != "":
				_EventStore.clear_flag(db, "world", cf)

		# Log bilingual chronicle / news.
		var prec: Dictionary = db.peek_record("people", pid)
		var sid: String = str(prec.get("sect_id", ""))
		var pl_id: String = str(prec.get("location_id", ""))
		var tokens: Dictionary = {
			"{a}": str(prec.get("name", cast_key)),
			"{sect_a}": str(db.peek_record("sects", sid).get("name", "")) if sid != "" else "",
			"{place}": str(db.peek_record("places", pl_id).get("name", "")) if pl_id != "" else "",
		}
		var h_vi: String = _interpolate(str(entry.get("headline_vi", "")).strip_edges(), tokens)
		var h_en: String = _interpolate(str(entry.get("headline_en", "")).strip_edges(), tokens)
		var t_vi: String = _interpolate(str(entry.get("text_vi", "")).strip_edges(), tokens)
		var t_en: String = _interpolate(str(entry.get("text_en", "")).strip_edges(), tokens)
		if h_vi == "" and t_vi != "":
			h_vi = _first_sentence(t_vi)
		if h_en == "" and t_en != "":
			h_en = _first_sentence(t_en)
		var body: String = t_vi if t_vi != "" else (h_vi if h_vi != "" else (t_en if t_en != "" else h_en))
		if body != "":
			var people_refs: Array = [pid]
			if sid != "":
				people_refs.append(sid)
			var place_refs: Array = [pl_id] if pl_id != "" else []
			var ev_data: Dictionary = {
				"id": "CL-ARR-%s-%d-%d" % [cast_key, year, season],
				"tier": "annal",
				"authored": true,
				"scripted": true,
				"cast_life": true,
				"arrival": true,
				"chronicle": true,
				"newsworthy": true,
				"cast_key": cast_key,
				"refill_triggered": refill_ok and not normal_ok,
				"text_vi": t_vi,
				"text_en": t_en,
				"headline_vi": h_vi,
				"headline_en": h_en,
			}
			var eid: String = db.log_event(year, season, "cast_arrival", body, people_refs, place_refs, [], ev_data)
			if eid != "":
				ids.append(eid)
				if news != null:
					news.append(eid)

	return {"dirty": dirty, "ids": ids}


static func _spawn_arrival_person(
	db: WorldDB,
	gd: GameData,
	builds: BuildGenerator,
	ratings: Variant,
	entry: Dictionary,
	cast_key: String,
	year: int,
	abs_season: int,
	seed_str: String,
	sect_by_key: Dictionary,
	place_by_cid: Dictionary,
	authored_ranks: Dictionary
) -> String:
	var name_vi: String = str(entry.get("name", cast_key)).strip_edges()
	var name_en: String = str(entry.get("name_en", "")).strip_edges()
	var gender: String = str(entry.get("gender", "female")).strip_edges()
	var born: int = int(entry.get("born", year + int(entry.get("born_offset_years", -18))))
	var age: float = maxf(1.0, float(year - born))
	var realm_idx: int = _resolve_realm_index(gd, entry.get("realm", entry.get("realm_index", 0)))
	var max_st: int = maxi(0, gd.stage_count(realm_idx) - 1)
	var stage_idx: int = clampi(int(entry.get("stage", 0)), 0, max_st)
	var level_v: int = maxi(1, Ladder.stage_first_level(gd, realm_idx, stage_idx))
	var r_def: Dictionary = gd.realm(realm_idx)
	var lifespan: float = float(r_def.get("lifespan", 120.0))
	var max_tu_vi: float = float(r_def.get("bottleneck_bar", 230.0))

	var sect_id: String = _resolve_sect_id(db, sect_by_key, entry.get("sect", ""))
	var sect_rec: Dictionary = db.get_record("sects", sect_id) if sect_id != "" else {}
	var raw_rank: String = str(entry.get("rank", "")).strip_edges()
	var sect_rank: String = str(authored_ranks.get(raw_rank, raw_rank)) if (sect_id != "" and raw_rank != "") else ""

	var home_id: String = _resolve_place_id(db, place_by_cid, entry.get("home", null))
	if home_id == "" and not sect_rec.is_empty():
		home_id = str(sect_rec.get("hq_place_id", ""))

	var raw_tp: Dictionary = _dict(entry, "thien_phu")
	var tp_clean: Dictionary = {}
	for tk in raw_tp:
		tp_clean[str(tk)] = int(raw_tp[tk])

	var raw_dao: String = str(entry.get("canonical_dao", "")).strip_edges()
	var live_way: String = DaoWay.resolve_live_way_id(gd, raw_dao, "") if raw_dao != "" else ""
	var ways_unlocked: Array = [live_way] if live_way != "" else []
	var canonical_dao: String = live_way if live_way != "" else raw_dao
	var dao_facet: String = str(entry.get("dao_facet", "")).strip_edges()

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
		var arch_v: String = str(entry.get("archetype", "")).strip_edges()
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

	prec["cast_key"] = cast_key
	prec["name"] = name_vi
	if name_en != "":
		prec["name_en"] = name_en
	prec["gender"] = gender
	prec["romanceable"] = bool(entry.get("romanceable", true))
	prec["alive"] = true
	prec["born"] = born
	prec["born_year"] = born
	prec["age"] = age
	prec["realm_index"] = realm_idx
	prec["stage"] = stage_idx
	prec["level"] = level_v
	prec["level_peak"] = maxi(int(prec.get("level_peak", 0)), level_v)
	prec["lifespan"] = lifespan
	prec["max_tu_vi"] = max_tu_vi
	prec["tu_vi"] = 0.0
	prec["sect_id"] = sect_id
	prec["sect_rank"] = sect_rank
	prec["home_id"] = home_id
	prec["location_id"] = home_id
	prec["birthplace"] = home_id
	if not tp_clean.is_empty():
		prec["thien_phu"] = tp_clean.duplicate()

	if gd.registry != null and gd.registry.has_file(NpcTraits.FILE):
		var authored_traits: Dictionary = _dict(entry, "traits")
		if authored_traits.is_empty() and entry.has("personality"):
			authored_traits = {"personality": _arr(entry, "personality")}
		if not authored_traits.is_empty():
			prec["npc_traits"] = NpcTraits.from_authored(gd, authored_traits, abs_season)
			var gained_list: Array = _arr(authored_traits, "gained")
			if not gained_list.is_empty():
				NpcTraits.grant_authored(gd, prec, gained_list, abs_season)
		elif not (prec.get("npc_traits", null) is Dictionary) or (prec.get("npc_traits", {}) as Dictionary).is_empty():
			prec["npc_traits"] = {"personality": _arr(entry, "personality").duplicate(), "gained": [], "path": [], "health": [], "coping": {}}
	else:
		prec["npc_traits"] = {"personality": _arr(entry, "personality").duplicate(), "gained": [], "path": [], "health": [], "coping": {}}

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

	prec["bio"] = str(entry.get("bio_vi", entry.get("bio", ""))).strip_edges()
	prec["bio_en"] = str(entry.get("bio_en", "")).strip_edges()
	prec["attitude"] = 0
	prec["authored_arrival"] = true
	# Strictly zero money creation so MoneyLedger Formula H |gap| == 0 stays invariant.
	prec["linh_thach"] = 0.0
	prec["money"] = 0.0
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

static func _tick_courtships(
	db: WorldDB,
	gd: GameData,
	doc: Dictionary,
	courtship_arcs: Array,
	st: Dictionary,
	idx: Dictionary,
	war_lookup: Dictionary,
	player_id: String,
	year: int,
	season: int,
	abs_season: int,
	news: Array
) -> Dictionary:
	var cast_by_key: Dictionary = idx.cast_by_key as Dictionary
	var courtships: Dictionary = st.courtships as Dictionary
	var max_per_season: int = maxi(0, int(doc.get("max_courtships_per_season", DEFAULT_MAX_COURTSHIPS_PER_SEASON)))
	if max_per_season <= 0:
		return {"dirty": false, "ids": []}

	var dirty: bool = false
	var ids: Array = []
	var advanced: int = 0

	for arc_v in courtship_arcs:
		if advanced >= max_per_season:
			break
		if not (arc_v is Dictionary):
			continue
		var arc: Dictionary = arc_v as Dictionary
		var arc_id: String = str(arc.get("id", "")).strip_edges()
		if arc_id == "":
			continue

		var prog: Dictionary = _dict(courtships, arc_id)
		var cur_outcome: String = str(prog.get("outcome", "")).strip_edges()
		if cur_outcome != "":
			continue
		var cur_stage: int = int(prog.get("stage", 0))
		var last_season: int = int(prog.get("last_season", -999999))

		var ck_a: String = str(arc.get("actor_a", "")).strip_edges()
		var ck_b: String = str(arc.get("actor_b", "")).strip_edges()
		var pid_a: String = str(cast_by_key.get(ck_a, ""))
		var pid_b: String = str(cast_by_key.get(ck_b, ""))
		if pid_a == "" or pid_b == "" or pid_a == pid_b:
			continue
		var pa: Dictionary = db.peek_record("people", pid_a)
		var pb: Dictionary = db.peek_record("people", pid_b)
		if pa.is_empty() or pb.is_empty():
			continue
		if not bool(pa.get("alive", false)) or not bool(pb.get("alive", false)):
			continue
		if _has_any_dao_lu(db, pid_a) or _has_any_dao_lu(db, pid_b):
			continue

		# HARD PLAYER-AGENCY GUARDRAIL: blocks ALL stages (1, 2, 3) when player courts/claims either actor.
		var protected_flags: Array = _arr(arc, "protected_romance_flags")
		if is_player_courting(db, gd, pid_a, player_id, protected_flags, abs_season):
			continue
		if is_player_courting(db, gd, pid_b, player_id, protected_flags, abs_season):
			continue

		var next_stage_num: int = cur_stage + 1
		var st_def: Dictionary = _find_courtship_stage(_arr(arc, "stages"), next_stage_num)
		if st_def.is_empty():
			continue

		var min_year: int = int(st_def.get("min_year", 0))
		var max_year: int = int(st_def.get("max_year", 0))
		if year < min_year or (max_year > 0 and year > max_year):
			continue
		var min_gap: int = int(st_def.get("min_seasons_since_prev", 0))
		if cur_stage > 0 and (abs_season - last_season) < min_gap:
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

		var sect_a: String = str(pa.get("sect_id", ""))
		var sect_b: String = str(pb.get("sect_id", ""))
		var sects_at_war: bool = _are_sects_at_war(war_lookup, sect_a, sect_b)
		var branch: Dictionary = _select_courtship_branch(db, _arr(st_def, "branches"), sects_at_war, abs_season)
		if branch.is_empty():
			continue

		var branch_id: String = str(branch.get("branch_id", "stage_%d" % next_stage_num)).strip_edges()
		if branch_id == "":
			branch_id = "stage_%d" % next_stage_num
		var outcome: String = str(branch.get("outcome", st_def.get("outcome", ""))).strip_edges()
		var grant_dao_lu: bool = bool(branch.get("grant_dao_lu", outcome == "dao_lu"))
		var is_parted: bool = (outcome == "parted")

		# Apply tie deltas.
		if Ties.enabled(gd):
			var cause := {"kind": "cast_courtship", "arc": arc_id, "stage": next_stage_num}
			var td_v: Variant = branch.get("tie_delta", null)
			if td_v is Dictionary and not (td_v as Dictionary).is_empty():
				_apply_tie_mutation(gd, db, pid_a, pid_b, td_v as Dictionary, abs_season, cause, is_parted)
			elif td_v is Array:
				for t_item in td_v as Array:
					if t_item is Dictionary:
						_apply_tie_mutation(gd, db, pid_a, pid_b, t_item as Dictionary, abs_season, cause, is_parted)
			for t_item in _arr(branch, "ties_add"):
				if t_item is Dictionary:
					_apply_tie_mutation(gd, db, pid_a, pid_b, t_item as Dictionary, abs_season, cause, is_parted)
			if grant_dao_lu:
				Ties.add_pinned(gd, db, pid_a, pid_b, "dao_lu", abs_season, true)
				db.mark_hook_dirty(pid_a)
				db.mark_hook_dirty(pid_b)
				if outcome == "":
					outcome = "dao_lu"

		# Apply optional sect relation delta on courtship branch (e.g. blessed cross-sect vow).
		var sr_delta: float = float(branch.get("sect_relations_delta", 0.0))
		if absf(sr_delta) > 1e-6 and sect_a != "" and sect_b != "" and sect_a != sect_b:
			_apply_sect_relations(db, idx.sect_by_key as Dictionary, [], [{"a": sect_a, "b": sect_b, "delta": sr_delta}])

		# Apply world flags from stage & branch.
		for wf_v in _arr(st_def, "set_world_flags") + _arr(branch, "set_world_flags"):
			var wf: String = str(wf_v).strip_edges()
			if wf != "":
				_EventStore.set_flag(db, "world", wf, -1, true)
		for cf_v in _arr(st_def, "clear_world_flags") + _arr(branch, "clear_world_flags"):
			var cf: String = str(cf_v).strip_edges()
			if cf != "":
				_EventStore.clear_flag(db, "world", cf)

		# Log bilingual chronicle / news.
		var pl_id: String = str(pa.get("location_id", ""))
		var tokens: Dictionary = {
			"{a}": str(pa.get("name", ck_a)),
			"{b}": str(pb.get("name", ck_b)),
			"{sect_a}": str(db.peek_record("sects", sect_a).get("name", "")) if sect_a != "" else "",
			"{sect_b}": str(db.peek_record("sects", sect_b).get("name", "")) if sect_b != "" else "",
			"{place}": str(db.peek_record("places", pl_id).get("name", "")) if pl_id != "" else "",
		}
		var h_vi: String = _interpolate(str(branch.get("headline_vi", "")).strip_edges(), tokens)
		var h_en: String = _interpolate(str(branch.get("headline_en", "")).strip_edges(), tokens)
		var t_vi: String = _interpolate(str(branch.get("text_vi", "")).strip_edges(), tokens)
		var t_en: String = _interpolate(str(branch.get("text_en", "")).strip_edges(), tokens)
		if h_vi == "" and t_vi != "":
			h_vi = _first_sentence(t_vi)
		if h_en == "" and t_en != "":
			h_en = _first_sentence(t_en)
		var body: String = t_vi if t_vi != "" else (h_vi if h_vi != "" else (t_en if t_en != "" else h_en))
		if body != "":
			var people_refs: Array = [pid_a, pid_b]
			if sect_a != "":
				people_refs.append(sect_a)
			if sect_b != "" and sect_b != sect_a:
				people_refs.append(sect_b)
			var place_refs: Array = [pl_id] if pl_id != "" else []
			var ev_data: Dictionary = {
				"id": "CL-CRT-%s-S%d-%s" % [arc_id, next_stage_num, branch_id],
				"tier": "annal",
				"authored": true,
				"scripted": true,
				"cast_life": true,
				"courtship": true,
				"chronicle": true,
				"newsworthy": true,
				"courtship_id": arc_id,
				"stage": next_stage_num,
				"branch_id": branch_id,
				"outcome": outcome,
				"text_vi": t_vi,
				"text_en": t_en,
				"headline_vi": h_vi,
				"headline_en": h_en,
			}
			var kind: String = "dao_lu" if grant_dao_lu else "cast_courtship"
			var eid: String = db.log_event(year, season, kind, body, people_refs, place_refs, [], ev_data)
			if eid != "":
				ids.append(eid)
				if news != null:
					news.append(eid)

		courtships[arc_id] = {
			"stage": next_stage_num,
			"last_season": abs_season,
			"outcome": outcome,
		}
		dirty = true
		advanced += 1

	return {"dirty": dirty, "ids": ids}


static func _find_courtship_stage(stages: Array, target_stage: int) -> Dictionary:
	for i in stages.size():
		var s_v: Variant = stages[i]
		if not (s_v is Dictionary):
			continue
		var sd: Dictionary = s_v as Dictionary
		if int(sd.get("stage", i + 1)) == target_stage:
			return sd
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
			if rsw_s == "peace" and sects_at_war:
				continue
			if rsw_s == "war" and not sects_at_war:
				continue
		if not _all_world_flags(db, _arr(br, "requires_flags"), abs_season):
			continue
		if _any_world_flag(db, _arr(br, "forbidden_flags"), abs_season):
			continue
		return br
	return {}


# --- Subsystem 3: Condition-Triggered Autonomous Cast Life Scenarios ------------------------------

static func _tick_scenarios(
	db: WorldDB,
	gd: GameData,
	doc: Dictionary,
	scenarios: Array,
	st: Dictionary,
	idx: Dictionary,
	war_pairs: Array,
	war_lookup: Dictionary,
	year: int,
	season: int,
	abs_season: int,
	seed_str: String,
	news: Array
) -> Dictionary:
	var max_per_season: int = maxi(0, int(doc.get("max_scenarios_per_season", DEFAULT_MAX_SCENARIOS_PER_SEASON)))
	if max_per_season <= 0:
		return {"dirty": false, "ids": []}

	var roster: Array = _featured_roster(doc, st)
	if roster.is_empty():
		return {"dirty": false, "ids": []}

	var candidates: Array = _build_featured_candidates(db, roster, idx)
	if candidates.is_empty():
		return {"dirty": false, "ids": []}

	var history_map: Dictionary = st.scenario_history as Dictionary
	var has_market_shock: int = -1 # lazy -1=unknown, 0=false, 1=true
	var busy_pids: Dictionary = {}
	var fired_count: int = 0
	var dirty: bool = false
	var ids: Array = []

	var n_sc: int = scenarios.size()
	var sc_rot: int = RngUtils.keyed_index("cl_sc_rot:%s:%d:%d" % [seed_str, year, season], n_sc) if n_sc > 1 else 0

	for step_i in n_sc:
		if fired_count >= max_per_season:
			break
		var sc_v: Variant = scenarios[(sc_rot + step_i) % n_sc]
		if not (sc_v is Dictionary):
			continue
		var sc: Dictionary = sc_v as Dictionary
		var sc_id: String = str(sc.get("id", "")).strip_edges()
		if sc_id == "":
			continue

		var hist: Dictionary = _dict(history_map, sc_id)
		var fires: int = int(hist.get("fires", 0))
		var last_s: int = int(hist.get("last_season", -999999))
		var max_fires: int = int(sc.get("max_fires", 1))
		if max_fires > 0 and fires >= max_fires:
			continue
		var cd: int = int(sc.get("cooldown_seasons", 0))
		if fires > 0 and (abs_season - last_s) < cd:
			continue

		var year_min: int = int(sc.get("year_min", 0))
		var year_max: int = int(sc.get("year_max", 0))
		var req_season: int = int(sc.get("season", -1))
		if year < year_min or (year_max > 0 and year > year_max):
			continue
		if req_season >= 0 and season != req_season:
			continue

		if not _all_world_flags(db, _arr(sc, "requires_flags"), abs_season):
			continue
		if _any_world_flag(db, _arr(sc, "forbidden_flags"), abs_season):
			continue

		var req_war: bool = bool(sc.get("requires_sect_war", false))
		if req_war and war_pairs.is_empty():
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

		var pairs_done: Array = _arr(hist, "pairs_done").duplicate()
		var pairs_done_set: Dictionary = {}
		for pk in pairs_done:
			pairs_done_set[str(pk)] = true

		var cand_rot: int = RngUtils.keyed_index("cl_rot:%s:%d:%d:%s" % [seed_str, year, season, sc_id], candidates.size())
		var picked: Array = _match_scenario_actors(
			db, gd, sc, actor_slots, candidates, cand_rot, busy_pids,
			war_lookup, abs_season, pairs_done_set, bool(sc.get("once_per_pair", false))
		)
		if picked.is_empty():
			continue

		var pair_key: String = _canonical_group_key(picked)
		var outcome: Dictionary = _pick_scenario_outcome(outcomes, picked, seed_str, year, season, sc_id, pair_key)
		if outcome.is_empty():
			continue

		var eid: String = _execute_scenario_outcome(
			db, gd, sc, sc_id, outcome, picked, idx, year, season, abs_season, seed_str
		)
		if eid != "":
			ids.append(eid)
			if news != null:
				news.append(eid)

		for a_cand in picked:
			busy_pids[str((a_cand as Dictionary).pid)] = true

		if pair_key != "" and not pairs_done_set.has(pair_key):
			pairs_done.append(pair_key)
		history_map[sc_id] = {
			"fires": fires + 1,
			"last_season": abs_season,
			"pairs_done": pairs_done,
		}
		dirty = true
		fired_count += 1

	return {"dirty": dirty, "ids": ids}


static func _build_featured_candidates(db: WorldDB, roster: Array, idx: Dictionary) -> Array:
	var cast_by_key: Dictionary = idx.cast_by_key as Dictionary
	var sect_key_by_id: Dictionary = idx.sect_key_by_id as Dictionary
	var region_cid_by_id: Dictionary = idx.region_cid_by_id as Dictionary
	var out: Array = []
	for ck_v in roster:
		var ck: String = str(ck_v)
		var pid: String = str(cast_by_key.get(ck, ""))
		if pid == "":
			continue
		var prec: Dictionary = db.peek_record("people", pid)
		if prec.is_empty() or not bool(prec.get("alive", false)):
			continue
		var sid: String = str(prec.get("sect_id", ""))
		var pl_id: String = str(prec.get("location_id", ""))
		var pl_rec: Dictionary = db.peek_record("places", pl_id) if pl_id != "" else {}
		var rid: String = str(pl_rec.get("region_id", ""))
		var tp: Dictionary = _dict(prec, "thien_phu")
		var tr_set: Dictionary = {}
		var nt_v: Variant = prec.get("npc_traits", null)
		if nt_v is Dictionary:
			var ntd: Dictionary = nt_v as Dictionary
			for tk in ["personality", "fate", "gained", "path", "lifestyle", "health"]:
				for item in _arr(ntd, tk):
					if item is String and not (item as String).is_empty():
						tr_set[item as String] = true
					elif item is Dictionary and str((item as Dictionary).get("id", "")) != "":
						tr_set[str((item as Dictionary)["id"])] = true
			var call_s: String = str(ntd.get("calling", "")).strip_edges()
			if call_s != "":
				tr_set[call_s] = true
		out.append({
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
			"khi_van": float(tp.get("khi_van", 50.0)),
			"traits": tr_set,
		})
	return out


static func _has_active_market_shock(db: WorldDB, abs_season: int) -> bool:
	for mk_v in db.all(WorldEconomy.TABLE):
		if not (mk_v is Dictionary):
			continue
		for sh_v in _arr(mk_v as Dictionary, "event_shocks"):
			if sh_v is Dictionary and int((sh_v as Dictionary).get("expires_season", 0)) > abs_season:
				return true
	return false


static func _match_scenario_actors(
	db: WorldDB,
	gd: GameData,
	sc: Dictionary,
	actor_slots: Array,
	candidates: Array,
	cand_rot: int,
	busy_pids: Dictionary,
	war_lookup: Dictionary,
	abs_season: int,
	pairs_done_set: Dictionary,
	once_per_pair: bool
) -> Array:
	var n_cands: int = candidates.size()
	var n_slots: int = actor_slots.size()
	if n_cands < n_slots:
		return []

	var rotated: Array = []
	rotated.resize(n_cands)
	for i in n_cands:
		rotated[i] = candidates[(cand_rot + i) % n_cands]

	var first_fallback: Array = []
	var picked: Array = []
	var used_pids: Dictionary = {}
	var found_fresh: Array = _backtrack_actors(
		db, gd, sc, actor_slots, rotated, 0, picked, used_pids, busy_pids,
		war_lookup, abs_season, pairs_done_set, once_per_pair, first_fallback
	)
	if not found_fresh.is_empty():
		return found_fresh
	return first_fallback


static func _backtrack_actors(
	db: WorldDB,
	gd: GameData,
	sc: Dictionary,
	actor_slots: Array,
	rotated: Array,
	slot_idx: int,
	picked: Array,
	used_pids: Dictionary,
	busy_pids: Dictionary,
	war_lookup: Dictionary,
	abs_season: int,
	pairs_done_set: Dictionary,
	once_per_pair: bool,
	first_fallback: Array
) -> Array:
	if slot_idx >= actor_slots.size():
		var gkey: String = _canonical_group_key(picked)
		if not pairs_done_set.has(gkey):
			return picked.duplicate()
		if not once_per_pair and first_fallback.is_empty():
			first_fallback.append_array(picked)
		return []

	var slot_v: Variant = actor_slots[slot_idx]
	if not (slot_v is Dictionary):
		return []
	var slot: Dictionary = slot_v as Dictionary

	for c_v in rotated:
		var cand: Dictionary = c_v as Dictionary
		var pid: String = str(cand.pid)
		if busy_pids.has(pid) or used_pids.has(pid):
			continue
		if not _candidate_matches_slot(db, gd, sc, slot, slot_idx, cand, picked, war_lookup, abs_season):
			continue
		used_pids[pid] = true
		picked.append(cand)
		var res: Array = _backtrack_actors(
			db, gd, sc, actor_slots, rotated, slot_idx + 1, picked, used_pids, busy_pids,
			war_lookup, abs_season, pairs_done_set, once_per_pair, first_fallback
		)
		picked.pop_back()
		used_pids.erase(pid)
		if not res.is_empty():
			return res
	return []


static func _candidate_matches_slot(
	db: WorldDB,
	gd: GameData,
	sc: Dictionary,
	slot: Dictionary,
	slot_idx: int,
	cand: Dictionary,
	picked: Array,
	war_lookup: Dictionary,
	abs_season: int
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

	# 3. Realm & optional gender bounds.
	var r_min: int = int(slot.get("realm_min", 0))
	var r_max: int = int(slot.get("realm_max", 99))
	if int(cand.realm) < r_min or int(cand.realm) > r_max:
		return false
	var req_gender: String = str(slot.get("gender", "")).strip_edges()
	if req_gender != "" and str(cand.gender) != req_gender:
		return false
	var tr_any: Array = _arr(slot, "traits_any")
	if not tr_any.is_empty():
		var cand_tr: Dictionary = cand.get("traits", {}) as Dictionary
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

	# 5. Sect-war constraints.
	var req_war: bool = bool(sc.get("requires_sect_war", false))
	var enemies_map: Dictionary = war_lookup.enemies as Dictionary
	if req_war:
		if slot_idx == 0:
			if str(cand.sect_id) == "" or not enemies_map.has(str(cand.sect_id)):
				return false
		else:
			var a0: Dictionary = picked[0] as Dictionary
			var ws: String = str(slot.get("war_side", "")).strip_edges().to_lower()
			if ws == "same":
				if str(cand.sect_id) == "" or str(cand.sect_id) != str(a0.sect_id):
					return false
			elif ws == "enemy":
				if not _are_sects_at_war(war_lookup, str(a0.sect_id), str(cand.sect_id)):
					return false
			else:
				if str(cand.sect_id) == "" or not enemies_map.has(str(cand.sect_id)):
					return false

	# 6. Pairwise constraints vs actor 0.
	if slot_idx > 0 and not picked.is_empty():
		var a0: Dictionary = picked[0] as Dictionary
		if bool(sc.get("same_region", false)):
			var r0: String = str(a0.region_id)
			if r0 != "":
				if str(cand.region_id) != r0:
					return false
			elif str(a0.place_id) != "" and str(cand.place_id) != str(a0.place_id):
				return false
		if bool(slot.get("same_sect", sc.get("same_sect", false))):
			if str(cand.sect_id) == "" or str(cand.sect_id) != str(a0.sect_id):
				return false
		if bool(slot.get("different_sect", sc.get("different_sect", false))):
			if str(cand.sect_id) == str(a0.sect_id):
				return false
		if not _matches_tie_constraints(db, gd, str(a0.pid), str(cand.pid), slot, abs_season):
			return false

	return true


static func _matches_tie_constraints(
	db: WorldDB,
	gd: GameData,
	pid0: String,
	pid_c: String,
	slot: Dictionary,
	abs_season: int
) -> bool:
	var tokens: Array = []
	var ttf: Variant = slot.get("tie_to_first", "")
	if ttf is String:
		var s: String = (ttf as String).strip_edges()
		if s != "":
			for part in s.split(","):
				var ps: String = part.strip_edges()
				if ps != "":
					tokens.append(ps)
	elif ttf is Array:
		for item in ttf as Array:
			var ps: String = str(item).strip_edges()
			if ps != "":
				tokens.append(ps)

	var opt_min_f: int = int(slot.get("min_friend", 0))
	if opt_min_f > 0:
		tokens.append("min_friend:%d" % opt_min_f)
	var opt_np: Variant = slot.get("not_pinned", null)
	if opt_np is String and (opt_np as String).strip_edges() != "":
		tokens.append("not_pinned:%s" % (opt_np as String).strip_edges())
	elif opt_np is Array:
		for np_v in opt_np as Array:
			var nps: String = str(np_v).strip_edges()
			if nps != "":
				tokens.append("not_pinned:%s" % nps)

	for tok_v in tokens:
		var tok: String = str(tok_v).strip_edges()
		if tok == "" or tok == "any":
			continue
		if tok == "friend":
			if _soft_score_points(gd, db, pid0, pid_c, "friend", abs_season) <= 0.0:
				return false
		elif tok == "rival":
			if _soft_score_points(gd, db, pid0, pid_c, "rival", abs_season) <= 0.0:
				return false
		elif tok == "enmity":
			if _soft_score_points(gd, db, pid0, pid_c, "enmity", abs_season) <= 0.0:
				return false
		elif tok == "debt":
			if not Ties.enabled(gd):
				return false
			var rec: Dictionary = db.tie_between(pid0, pid_c)
			if rec.is_empty() or Ties.debt_s(Ties.cfg(gd), rec, abs_season) <= 0:
				return false
		elif tok.begins_with("min_friend:"):
			var thr: float = float(tok.substr(11).strip_edges())
			if _soft_score_points(gd, db, pid0, pid_c, "friend", abs_season) < thr - 1e-6:
				return false
		elif tok.begins_with("min_rival:"):
			var thr: float = float(tok.substr(10).strip_edges())
			if _soft_score_points(gd, db, pid0, pid_c, "rival", abs_season) < thr - 1e-6:
				return false
		elif tok.begins_with("pinned:"):
			var pk: String = tok.substr(7).strip_edges()
			if not Ties.has_pin(db, pid0, pid_c, pk):
				return false
		elif tok.begins_with("not_pinned:"):
			var pk: String = tok.substr(11).strip_edges()
			if Ties.has_pin(db, pid0, pid_c, pk):
				return false
	return true


static func _canonical_group_key(picked: Array) -> String:
	var keys: Array = []
	for c_v in picked:
		keys.append(str((c_v as Dictionary).ck))
	keys.sort()
	return "|".join(keys)


static func _pick_scenario_outcome(
	outcomes: Array,
	picked: Array,
	seed_str: String,
	year: int,
	season: int,
	sc_id: String,
	pair_key: String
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
		if not (o_v is Dictionary):
			continue
		var od: Dictionary = o_v as Dictionary
		if avg_realm >= float(od.get("min_avg_realm", 0.0)) - 1e-6:
			eligible.append(od)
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

	var lrng: RandomNumberGenerator = RngUtils.keyed_rng("cl_out:%s:%d:%d:%s:%s" % [seed_str, year, season, sc_id, pair_key])
	var roll: float = lrng.randf() * total_w
	for i in eligible.size():
		roll -= float(weights[i])
		if roll < 0.0:
			return eligible[i] as Dictionary
	return eligible[last_pos] as Dictionary


static func _execute_scenario_outcome(
	db: WorldDB,
	gd: GameData,
	sc: Dictionary,
	sc_id: String,
	outcome: Dictionary,
	picked: Array,
	idx: Dictionary,
	year: int,
	season: int,
	abs_season: int,
	seed_str: String
) -> String:
	var cast_by_key: Dictionary = idx.cast_by_key as Dictionary
	var sect_by_key: Dictionary = idx.sect_by_key as Dictionary
	var outcome_id: String = str(outcome.get("id", "default")).strip_edges()
	var category: String = str(sc.get("category", "cast_life")).strip_edges()
	var is_dispute: bool = (outcome_id == "dispute")
	var granted_items: Array = []

	# 1. Ties mutations (`ties_add`).
	if Ties.enabled(gd):
		var cause := {"kind": "cast_life", "scenario": sc_id, "outcome": outcome_id}
		for t_v in _arr(outcome, "ties_add"):
			if not (t_v is Dictionary):
				continue
			var td: Dictionary = t_v as Dictionary
			var pid_a: String = _resolve_actor_ref(td, "a_idx", "a", picked, cast_by_key)
			var pid_b: String = _resolve_actor_ref(td, "b_idx", "b", picked, cast_by_key)
			_apply_tie_mutation(gd, db, pid_a, pid_b, td, abs_season, cause, is_dispute)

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
				var single_t: String = str(trd.get("trait", "")).strip_edges()
				if single_t != "":
					t_list = [single_t]
			if not t_list.is_empty() and _apply_grant_traits(db, gd, prec, t_list, abs_season):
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
			if pid != "":
				var prec: Dictionary = db.peek_record("people", pid)
				if not prec.is_empty() and bool(prec.get("alive", false)):
					var iid: String = _apply_grant_gear(db, gd, prec, pid, gd_d, year, seed_str, sc_id, outcome_id, gi)
					if iid != "":
						granted_items.append(iid)
						db.mark_s2_dirty(pid)
						BuildGenerator.erase_db_power_cache(db, pid)
		gi += 1

	# 4. Systemic ripples: sect_relations & market_shock (zero money creation).
	var ripples := {"sect_relations": 0, "market_shocks": 0}
	var sr_arr: Array = _arr(outcome, "sect_relations")
	if not sr_arr.is_empty():
		ripples["sect_relations"] = _apply_sect_relations(db, sect_by_key, picked, sr_arr)

	var ms_v: Variant = outcome.get("market_shock", null)
	if ms_v is Dictionary and not (ms_v as Dictionary).is_empty():
		ripples["market_shocks"] = _apply_market_shocks(db, gd, sect_by_key, picked, [ms_v], abs_season)
	elif ms_v is Array and not (ms_v as Array).is_empty():
		ripples["market_shocks"] = _apply_market_shocks(db, gd, sect_by_key, picked, ms_v as Array, abs_season)

	# 5. Persistent world flags.
	for wf_v in _arr(outcome, "set_world_flags"):
		var wf: String = str(wf_v).strip_edges()
		if wf != "":
			_EventStore.set_flag(db, "world", wf, -1, true)
	for cf_v in _arr(outcome, "clear_world_flags"):
		var cf: String = str(cf_v).strip_edges()
		if cf != "":
			_EventStore.clear_flag(db, "world", cf)

	# 6. Token interpolation & bilingual chronicle/news logging.
	var a0: Dictionary = picked[0] as Dictionary
	var a1: Dictionary = picked[1] as Dictionary if picked.size() >= 2 else {}
	var a2: Dictionary = picked[2] as Dictionary if picked.size() >= 3 else {}
	var sid_a: String = str(a0.get("sect_id", ""))
	var sid_b: String = str(a1.get("sect_id", ""))
	var tokens: Dictionary = {
		"{a}": str(a0.get("name", "")),
		"{b}": str(a1.get("name", "")),
		"{c}": str(a2.get("name", "")),
		"{sect_a}": str(db.peek_record("sects", sid_a).get("name", "")) if sid_a != "" else "",
		"{sect_b}": str(db.peek_record("sects", sid_b).get("name", "")) if sid_b != "" else "",
		"{place}": str(a0.get("place_name", "")),
	}
	var h_vi: String = _interpolate(str(outcome.get("headline_vi", "")).strip_edges(), tokens)
	var h_en: String = _interpolate(str(outcome.get("headline_en", "")).strip_edges(), tokens)
	var t_vi: String = _interpolate(str(outcome.get("text_vi", "")).strip_edges(), tokens)
	var t_en: String = _interpolate(str(outcome.get("text_en", "")).strip_edges(), tokens)
	if h_vi == "" and t_vi != "":
		h_vi = _first_sentence(t_vi)
	if h_en == "" and t_en != "":
		h_en = _first_sentence(t_en)
	var body: String = t_vi if t_vi != "" else (h_vi if h_vi != "" else (t_en if t_en != "" else h_en))
	if body == "":
		return ""

	var people_refs: Array = []
	var seen_refs: Dictionary = {}
	for c_v in picked:
		var cd: Dictionary = c_v as Dictionary
		var pid: String = str(cd.pid)
		if pid != "" and not seen_refs.has(pid):
			seen_refs[pid] = true
			people_refs.append(pid)
	for c_v in picked:
		var sid: String = str((c_v as Dictionary).sect_id)
		if sid != "" and not seen_refs.has(sid):
			seen_refs[sid] = true
			people_refs.append(sid)

	var place_refs: Array = []
	if str(a0.place_id) != "":
		place_refs.append(str(a0.place_id))

	var ev_data: Dictionary = {
		"id": "CL-%s-%d-%d" % [sc_id, year, season],
		"tier": "annal",
		"authored": true,
		"scripted": true,
		"cast_life": true,
		"chronicle": true,
		"newsworthy": true,
		"category": category,
		"scenario_id": sc_id,
		"outcome_id": outcome_id,
		"text_vi": t_vi,
		"text_en": t_en,
		"headline_vi": h_vi,
		"headline_en": h_en,
	}
	if int(ripples.sect_relations) > 0 or int(ripples.market_shocks) > 0:
		ev_data["ripples"] = ripples
	var kind: String = str(outcome.get("kind", sc.get("kind", "cast_life"))).strip_edges()
	if kind == "":
		kind = "cast_life"
	return db.log_event(year, season, kind, body, people_refs, place_refs, granted_items, ev_data)


# --- Shared Mutation & Formatting Helpers ---------------------------------------------------------

static func _resolve_actor_ref(
	entry: Dictionary,
	idx_key: String,
	ck_key: String,
	picked: Array,
	cast_by_key: Dictionary
) -> String:
	if entry.has(idx_key) and entry[idx_key] != null:
		var ai: int = int(entry[idx_key])
		if ai >= 0 and ai < picked.size():
			return str((picked[ai] as Dictionary).pid)
	if entry.has(ck_key):
		var ck: String = str(entry.get(ck_key, "")).strip_edges()
		if ck != "":
			return str(cast_by_key.get(ck, ""))
	return ""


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
	if pid_a == "" or pid_b == "" or pid_a == pid_b:
		return
	var pa: Dictionary = db.peek_record("people", pid_a)
	var pb: Dictionary = db.peek_record("people", pid_b)
	if pa.is_empty() or pb.is_empty() or not bool(pa.get("alive", false)) or not bool(pb.get("alive", false)):
		return
	var tkind: String = str(td.get("kind", "friend")).strip_edges()
	var delta: int = int(td.get("delta", td.get("s", 20)))
	if tkind == "debt":
		Ties.write_debt(gd, db, pid_a, pid_b, delta, abs_season, {"cause": cause})
	elif tkind == "su_do":
		Ties.set_master(gd, db, pid_b, pid_a, abs_season)
		db.mark_hook_dirty(pid_a)
		db.mark_hook_dirty(pid_b)
	elif tkind in Ties.PINNED:
		Ties.add_pinned(gd, db, pid_a, pid_b, tkind, abs_season, true)
		db.mark_hook_dirty(pid_a)
		db.mark_hook_dirty(pid_b)
	elif tkind in Ties.SOFT:
		var deed: bool = bool(td.get("deed", default_deed and tkind != "friend"))
		Ties.write_soft(gd, db, pid_a, pid_b, tkind, delta, abs_season, {"cause": cause, "deed": deed})


static func _apply_grant_traits(db: WorldDB, gd: GameData, prec: Dictionary, traits_arr: Array, abs_season: int) -> bool:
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
			var nt_v: Variant = prec.get("npc_traits", null)
			var already: bool = false
			if nt_v is Dictionary:
				for ge in _arr(nt_v as Dictionary, "gained"):
					if ge is Dictionary and str((ge as Dictionary).get("id", "")) == tid:
						already = true
						break
			if not already:
				var res: String = NpcTraits.grant(gd, prec, tid, abs_season, "", db)
				if res != "refused":
					changed = true
		elif kind in ["path", "lifestyle", "health", "coping"]:
			var res2: String = NpcTraits.grant_v2(gd, prec, tid, abs_season, db)
			if res2 != "refused":
				changed = true
	return changed


static func _apply_grant_gear(
	db: WorldDB,
	gd: GameData,
	prec: Dictionary,
	pid: String,
	gear_d: Dictionary,
	year: int,
	seed_str: String,
	sc_id: String,
	outcome_id: String,
	gear_idx: int
) -> String:
	if db.items_of(pid).size() >= MAX_NPC_ITEMS:
		return ""
	var items := ItemFactory.new(gd)
	var ri: int = int(prec.get("realm_index", 0))
	var art: Dictionary = {}
	if gear_d.has("named") and str(gear_d["named"]).strip_edges() != "":
		art = items.named_artifact(str(gear_d["named"]).strip_edges(), ri, db, year)
	else:
		var base_id: String = str(gear_d.get("base", "")).strip_edges()
		if base_id == "" or gd.artifact_base(base_id).is_empty():
			return ""
		var item_rng: RandomNumberGenerator = RngUtils.keyed_rng("cl_gear:%s:%d:%s:%s:%d" % [seed_str, year, sc_id, outcome_id, gear_idx])
		art = items.artifact(item_rng, ri, int(gear_d.get("grade", 1)), str(gear_d.get("element", "none")), base_id)
	if art.is_empty():
		return ""
	var name_vi: String = str(gear_d.get("name_vi", "")).strip_edges()
	var name_en: String = str(gear_d.get("name_en", "")).strip_edges()
	if name_vi != "":
		art["name"] = name_vi
		art["name_vi"] = name_vi
	if name_en != "":
		art["name_en"] = name_en
	art["owner_id"] = pid
	art["authored_scripted"] = true
	return db.add("items", art)


static func _resolve_sect_ref(
	db: WorldDB,
	sect_by_key: Dictionary,
	picked: Array,
	entry: Dictionary,
	idx_key: String,
	sect_key: String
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
		var att_a: Dictionary = _dict(sa, "attitude").duplicate(false)
		att_a[sid_b] = clampf(float(att_a.get(sid_b, 0.0)) + delta, -100.0, 100.0)
		sa["attitude"] = att_a
		db.put("sects", sa)
		var att_b: Dictionary = _dict(sb, "attitude").duplicate(false)
		att_b[sid_a] = clampf(float(att_b.get(sid_a, 0.0)) + delta, -100.0, 100.0)
		sb["attitude"] = att_b
		db.put("sects", sb)
		count += 1
	return count


static func _apply_market_shocks(
	db: WorldDB,
	gd: GameData,
	sect_by_key: Dictionary,
	picked: Array,
	entries: Array,
	abs_season: int
) -> int:
	var count: int = 0
	var eco_cfg: Dictionary = _dict(gd.file(WorldEconomy.FILE), "classes") if (gd.registry != null and gd.registry.has_file(WorldEconomy.FILE)) else {}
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
		var classes: Dictionary = _dict(mk, "classes")
		for cid in classes:
			if str(cid) == gk or str(_dict(classes, str(cid)).get("kind", "")) == gk:
				var cl: Dictionary = classes[cid] as Dictionary
				cl["p"] = clampf(float(cl.get("p", 1.0)) * (1.0 + delta), p_min, p_max)
		var crafted: Dictionary = _dict(mk, "crafted")
		for ccid in crafted:
			if str(ccid) == gk or str(_dict(crafted, str(ccid)).get("kind", "")) == gk:
				var ccl: Dictionary = crafted[ccid] as Dictionary
				ccl["p"] = clampf(float(ccl.get("p", 1.0)) * (1.0 + delta), p_min, p_max)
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
	if best > 0:
		return s.substr(0, best).strip_edges()
	return s
