extends RefCounted
## Native C++17 `world_core` bridge and shared couple-commit helpers for Spring procedural
## NPC-to-NPC marriages (`S8_marriages` in [WorldTickerDemographics]). Zero `WorldDB._*` accesses.

const _CastLifeEngine = preload("res://src/gameplay/world/cast_life_engine.gd")


## Invokes C++17 [code]WorldSimCore::procedural_marriages_select_pairs[/code] when native
## execution is enabled and available, returning the validated result Dictionary. Returns an empty
## Dictionary when disabled, unavailable, missing `event_flags`, or if the native call reports
## failure / malformed parallel arrays so the caller falls back to the exact GDScript loop.
static func select_procedural_marriage_pairs(
	db: WorldDB,
	buckets: Dictionary,
	age_by_pid: Dictionary,
	blocked_tie_pairs: Dictionary,
	blocked_endpoints: Dictionary,
	su_do_masters: Dictionary,
	ties_tbl: Dictionary,
	cap_pairs: int,
	max_realm_gap: int,
	max_age_gap: float,
	seed_str: String,
	year: int,
	season: int,
	abs_season: int,
	eff_player_id: String,
	kids_ready: bool,
	kids_view: Dictionary,
	surname_compound_set: Dictionary,
	surname_max_words: int
) -> Dictionary:
	if db == null or WorldSimBackend.force_gdscript or not WorldDB.TABLES.has("event_flags"):
		return {}
	var core: RefCounted = WorldSimBackend.get_core()
	if core == null or not core.has_method(&"procedural_marriages_select_pairs"):
		return {}
	var params: Dictionary = {
		"buckets": buckets,
		"age_by_pid": age_by_pid,
		"blocked_tie_pairs": blocked_tie_pairs,
		"blocked_endpoints": blocked_endpoints,
		"su_do_masters": su_do_masters,
		"cap_pairs": cap_pairs,
		"max_realm_gap": max_realm_gap,
		"max_age_gap": max_age_gap,
		"seed_str": seed_str,
		"year": year,
		"season": season,
		"abs_season": abs_season,
		"eff_player_id": eff_player_id,
		"kids_ready": kids_ready,
		"kids_view": kids_view,
		"people_tbl": db.table_view("people"),
		"sects_tbl": db.table_view("sects"),
		"ties_tbl": ties_tbl,
		"tie_pair": db.tie_pair_view(),
		"event_flags_tbl": db.table_view("event_flags"),
		"surname_compound_set": surname_compound_set,
		"surname_max_words": surname_max_words,
		"player_court_attitude_threshold": _CastLifeEngine.PLAYER_COURT_ATTITUDE_THRESHOLD,
		"check_pin_dao_lu_rules": true,
	}
	var res_v: Variant = core.call(&"procedural_marriages_select_pairs", params)
	if not (res_v is Dictionary):
		return {}
	var res: Dictionary = res_v as Dictionary
	if not bool(res.get("ok", false)):
		return {}
	var m_ids_v: Variant = res.get("male_ids", null)
	var f_ids_v: Variant = res.get("female_ids", null)
	var m_recs_v: Variant = res.get("male_recs", null)
	var f_recs_v: Variant = res.get("female_recs", null)
	var m_rls_v: Variant = res.get("male_realms", null)
	var f_rls_v: Variant = res.get("female_realms", null)
	if (
		not (m_ids_v is PackedStringArray)
		or not (f_ids_v is PackedStringArray)
		or not (m_recs_v is Array)
		or not (f_recs_v is Array)
		or not (m_rls_v is PackedInt32Array)
		or not (f_rls_v is PackedInt32Array)
	):
		return {}
	var n: int = (m_ids_v as PackedStringArray).size()
	if (
		(f_ids_v as PackedStringArray).size() != n
		or (m_recs_v as Array).size() != n
		or (f_recs_v as Array).size() != n
		or (m_rls_v as PackedInt32Array).size() != n
		or (f_rls_v as PackedInt32Array).size() != n
	):
		return {}
	return res


## Commits every pair returned by [method select_procedural_marriage_pairs] using the exact same
## tie-pinning, stat-sync, status update, and chronicle event logging as the GDScript fallback.
## Returns the number of newly committed marriages.
static func commit_selected_pairs(
	gd: GameData,
	db: WorldDB,
	nat_sel: Dictionary,
	year: int,
	season: int,
	abs_season: int,
	tick_met_set: Dictionary,
	logged: Array,
	news: Variant
) -> int:
	var m_ids: PackedStringArray = nat_sel["male_ids"] as PackedStringArray
	var f_ids: PackedStringArray = nat_sel["female_ids"] as PackedStringArray
	var m_recs: Array = nat_sel["male_recs"] as Array
	var f_recs: Array = nat_sel["female_recs"] as Array
	var m_rls: PackedInt32Array = nat_sel["male_realms"] as PackedInt32Array
	var f_rls: PackedInt32Array = nat_sel["female_realms"] as PackedInt32Array
	var committed: int = 0
	for i in m_ids.size():
		var mr_v: Variant = m_recs[i]
		var fr_v: Variant = f_recs[i]
		if not (mr_v is Dictionary) or not (fr_v is Dictionary):
			continue
		if commit_procedural_marriage(
			gd,
			db,
			m_ids[i],
			f_ids[i],
			mr_v as Dictionary,
			fr_v as Dictionary,
			m_rls[i],
			f_rls[i],
			year,
			season,
			abs_season,
			tick_met_set,
			logged,
			news
		):
			committed += 1
	return committed


## Pins a single authored [code]dao_lu[/code] union between [param mid] and [param fid], syncs
## age/purse/marital status on both records, and records the `tick_npc_marriage` event in [param logged]
## (and [param news] when newsworthy). Returns [code]true[/code] when a new marriage was committed.
static func commit_procedural_marriage(
	gd: GameData,
	db: WorldDB,
	mid: String,
	fid: String,
	m: Dictionary,
	b: Dictionary,
	m_rl: int,
	f_rl: int,
	year: int,
	season: int,
	abs_season: int,
	tick_met_set: Dictionary,
	logged: Array,
	news: Variant
) -> bool:
	var res: Dictionary = Ties.add_pinned(gd, db, mid, fid, "dao_lu", abs_season, true)
	if not bool(res.get("ok", false)) or bool(res.get("already_spouses", false)):
		return false
	db.sync_age(mid)
	db.sync_age(fid)
	db.sync_purse(mid)
	db.sync_purse(fid)
	m["marital_status"] = "married"
	b["marital_status"] = "married"
	db.put("people", m)
	db.put("people", b)
	var a_name: String = str(m.get("name", mid))
	var b_name: String = str(b.get("name", fid))
	var loc_id: String = str(m.get("location_id", ""))
	var loc_rec: Dictionary = db.get_record("places", loc_id) if loc_id != "" else {}
	var pl_name: String = str(loc_rec.get("name", loc_id)) if not loc_rec.is_empty() else "Cửu Châu"
	var is_news: bool = (
		tick_met_set.has(mid)
		or tick_met_set.has(fid)
		or m_rl >= 2
		or f_rl >= 2
		or str(m.get("cast_key", "")) != ""
		or str(b.get("cast_key", "")) != ""
	)
	var tparams: Dictionary = {
		"year": year,
		"season": season,
		"a": a_name,
		"a_id": mid,
		"b": b_name,
		"b_id": fid,
		"place": pl_name,
		"place_id": loc_id,
	}
	var eid: String = db.log_event(
		year,
		season,
		"tick_npc_marriage",
		"%s và %s kết thành đạo lữ tại %s." % [a_name, b_name, pl_name],
		[mid, fid],
		[loc_id] if loc_id != "" else [],
		[],
		{
			"news": is_news,
			"newsworthy": is_news,
			"text_key": "history.tick_npc_marriage",
			"text_params": tparams,
		}
	)
	logged.append(eid)
	if is_news and news is Array:
		(news as Array).append(eid)
	return true
