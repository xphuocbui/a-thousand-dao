class_name EventConditions
extends RefCounted
## Pure deterministic condition AST evaluator, effective weight calculator (Formulas B),
## and keyed text placeholder renderer for the Event Engine (design/gdd/event-engine.md
## Rules 4, 7, 22; Formulas B; AC-EV-05, AC-EV-10, AC-EV-40).
##
## Environment dictionary [code]env[/code]:
##   {root: Dictionary, other: Dictionary, place: Dictionary, sect: Dictionary,
##    story: Dictionary, now_season: int, year: int, season: int,
##    edge: bool, co_duyen_left: int, biome: String, travel_mode: String, extra: Dictionary}

const _EventStore = preload("res://src/gameplay/events/event_store.gd")
const _RANK_LADDER := ["ngoai_mon", "noi_mon", "truong_lao", "tong_chu"]

static var _cast_cache_id: int = 0
static var _cast_by_key: Dictionary = {}
static var _cast_has_want: Dictionary = {}
static var _cast_has_secret: Dictionary = {}
static var _db_cast_season_db_id: int = 0
static var _db_cast_season_map: Dictionary = {}
static var _db_cast_season_active: bool = false
static var _db_cast_cache_id: int = 0
static var _db_cast_people_count: int = -1
static var _db_cast_pid_by_key: Dictionary = {}
static var _weights_gd_id: int = 0
static var _weights_f_lo: float = 0.1
static var _weights_f_hi: float = 10.0
static var _place_kind_gd_id: int = 0
static var _place_kind_legacy_map: Dictionary = {}
static var _evictor_registered: bool = false


static func _ensure_evictor_registered() -> void:
	if not _evictor_registered:
		_evictor_registered = true
		WorldDB.register_cache_evictor(&"EventConditions", Callable(EventConditions, "evict_db_cache"))


## Evicts all per-WorldDB cast caches keyed by [param db_id] without touching GameData caches.
static func evict_db_cache(db_id: int) -> void:
	if db_id == 0:
		return
	if _db_cast_season_db_id == db_id:
		_db_cast_season_active = false
		_db_cast_season_db_id = 0
		_db_cast_season_map = {}
	if _db_cast_cache_id == db_id:
		_db_cast_cache_id = 0
		_db_cast_people_count = -1
		_db_cast_pid_by_key = {}


## Activates a season-scoped O(1) cast_key -> person record cache for [param db] during NPC season passes.
static func set_season_cast_cache(db: WorldDB, cast_by_key: Dictionary) -> void:
	_ensure_evictor_registered()
	_db_cast_season_db_id = db.get_instance_id() if db != null else 0
	_db_cast_season_map = cast_by_key
	_db_cast_season_active = db != null


## Clears the season-scoped cast_key cache at the end of an NPC season pass.
static func clear_season_cast_cache() -> void:
	_db_cast_season_active = false
	_db_cast_season_db_id = 0
	_db_cast_season_map = {}


static func _person_by_cast_key(db: WorldDB, ck: String) -> Dictionary:
	if db == null or ck == "":
		return {}
	var db_id: int = db.get_instance_id()
	if _db_cast_season_active and _db_cast_season_db_id == db_id:
		var hit: Variant = _db_cast_season_map.get(ck)
		return hit as Dictionary if hit is Dictionary else {}
	var pcount: int = db.count("people")
	if _db_cast_cache_id != db_id or _db_cast_people_count != pcount:
		_rebuild_db_cast_index(db, db_id, pcount)
	var pid_v: Variant = _db_cast_pid_by_key.get(ck)
	if pid_v != null:
		var rec: Dictionary = db.get_record("people", str(pid_v))
		if not rec.is_empty() and str(rec.get("cast_key", "")) == ck:
			return rec
		_rebuild_db_cast_index(db, db_id, pcount)
		pid_v = _db_cast_pid_by_key.get(ck)
		if pid_v != null:
			var rec2: Dictionary = db.get_record("people", str(pid_v))
			if not rec2.is_empty() and str(rec2.get("cast_key", "")) == ck:
				return rec2
	return {}


static func _rebuild_db_cast_index(db: WorldDB, db_id: int, pcount: int) -> void:
	_ensure_evictor_registered()
	_db_cast_cache_id = db_id
	_db_cast_people_count = pcount
	_db_cast_pid_by_key = {}
	for rec in db.all("people"):
		var ck_v: Variant = rec.get("cast_key", null)
		if ck_v is String and not (ck_v as String).is_empty():
			var cks: String = ck_v as String
			if not _db_cast_pid_by_key.has(cks):
				_db_cast_pid_by_key[cks] = str(rec.get("id", ""))


## Evaluates a condition AST node [param cond] against [param env], [param gd], and [param db].
## Empty conditions evaluate to true. Unknown condition types evaluate to false.
static func evaluate(cond: Dictionary, env: Dictionary, gd: GameData, db: WorldDB) -> bool:
	if cond.is_empty():
		return true
	var ctype: String = str(cond.get("type", ""))
	if ctype == "":
		return true
	match ctype:
		"all":
			for sub in Array(cond.get("items", [])):
				if not (sub is Dictionary) or not evaluate(sub as Dictionary, env, gd, db):
					return false
			return true
		"any":
			var items: Array = Array(cond.get("items", []))
			if items.is_empty():
				return false
			for sub in items:
				if sub is Dictionary and evaluate(sub as Dictionary, env, gd, db):
					return true
			return false
		"not":
			var sub: Variant = cond.get("item", cond.get("cond", {}))
			if sub is Dictionary:
				return not evaluate(sub as Dictionary, env, gd, db)
			return false
		"realm_min":
			var p: Dictionary = _person(cond, env, db, "root")
			return not p.is_empty() and int(p.get("realm_index", 0)) >= _realm_idx(gd, cond.get("value", 0))
		"realm_max":
			var p: Dictionary = _person(cond, env, db, "root")
			return not p.is_empty() and int(p.get("realm_index", 0)) <= _realm_idx(gd, cond.get("value", 99))
		"stage_min":
			var p: Dictionary = _person(cond, env, db, "root")
			return not p.is_empty() and int(p.get("stage", 0)) >= int(cond.get("value", 0))
		"stage_max":
			var p: Dictionary = _person(cond, env, db, "root")
			return not p.is_empty() and int(p.get("stage", 0)) <= int(cond.get("value", 99))
		"age_min":
			var p: Dictionary = _person(cond, env, db, "root")
			return not p.is_empty() and float(p.get("age", 0.0)) >= float(cond.get("value", 0.0))
		"age_max":
			var p: Dictionary = _person(cond, env, db, "root")
			return not p.is_empty() and float(p.get("age", 0.0)) <= float(cond.get("value", 0.0))
		"lifespan_left_max":
			var p: Dictionary = _person(cond, env, db, "root")
			return not p.is_empty() and _lifespan_left(gd, p) <= float(cond.get("value", 0.0))
		"lifespan_left_min":
			var p: Dictionary = _person(cond, env, db, "root")
			return not p.is_empty() and _lifespan_left(gd, p) >= float(cond.get("value", 0.0))
		"has_sect":
			var p: Dictionary = _person(cond, env, db, "root")
			var want: bool = bool(cond.get("value", true))
			return (str(p.get("sect_id", "")) != "") == want
		"sect_id":
			var s: Dictionary = _sect(cond, env, db)
			var want_s: String = str(cond.get("value", ""))
			if s.is_empty():
				return want_s == ""
			return str(s.get("id", "")) == want_s or str(s.get("key", "")) == want_s
		"sect_rank":
			var p: Dictionary = _person(cond, env, db, "root")
			return str(p.get("sect_rank", "")) == str(cond.get("value", ""))
		"sect_rank_min":
			var p: Dictionary = _person(cond, env, db, "root")
			var cur_i: int = _RANK_LADDER.find(str(p.get("sect_rank", "")))
			var min_i: int = _RANK_LADDER.find(str(cond.get("value", "")))
			return cur_i >= 0 and min_i >= 0 and cur_i >= min_i
		"sect_alignment":
			var s: Dictionary = _sect(cond, env, db)
			return not s.is_empty() and str(s.get("alignment", "")) == str(cond.get("value", ""))
		"attitude_min":
			var p: Dictionary = _person(cond, env, db, "other")
			return not p.is_empty() and int(p.get("attitude", 0)) >= int(cond.get("value", 0))
		"attitude_max":
			var p: Dictionary = _person(cond, env, db, "other")
			return not p.is_empty() and int(p.get("attitude", 0)) <= int(cond.get("value", 0))
		"has_trait":
			var p: Dictionary = _person(cond, env, db, "root")
			var tid: String = str(cond.get("trait", cond.get("value", "")))
			if p.is_empty() or tid == "":
				return false
			return NpcTraits.held(p).has(tid) or Array(p.get("traits", [])).has(tid)
		"has_event_hook":
			var p: Dictionary = _person(cond, env, db, "root")
			var hk: String = str(cond.get("hook", cond.get("value", "")))
			if p.is_empty() or hk == "" or gd == null:
				return false
			if not hk.begins_with("event:"):
				hk = "event:" + hk
			return NpcTraits.opened_hooks(gd, p).has(hk)
		"has_flag":
			var sid: String = _scope_id(cond, env, "root")
			var fname: String = str(cond.get("flag", cond.get("value", "")))
			var now_s: int = int(env.get("now_season", 0))
			return _EventStore.has_flag(db, sid, fname, now_s)
		"var_cmp":
			var sid: String = _scope_id(cond, env, "root")
			var vname: String = str(cond.get("var", ""))
			var cur_v: int = _EventStore.get_var(db, sid, vname, 0)
			if str(cond.get("scope", "")) == "story":
				var st_vars: Dictionary = Dictionary(env.get("story", {}).get("variables", {}))
				if st_vars.has(vname) and _EventStore.get_var(db, sid, vname, -999999999) == -999999999:
					cur_v = int(st_vars[vname])
			return _cmp_int(cur_v, str(cond.get("op", ">=")), int(cond.get("value", 0)))
		"has_item":
			var p: Dictionary = _person(cond, env, db, "root")
			if p.is_empty() or db == null:
				return false
			var target: String = str(cond.get("value", cond.get("item", "")))
			for it in db.items_of(str(p.get("id", ""))):
				if int(it.get("qty", 1)) <= 0:
					continue
				if str(it.get("id", "")) == target or str(it.get("template_id", "")) == target \
						or str(it.get("template", "")) == target \
						or str(it.get("herb", "")) == target or str(it.get("material", "")) == target \
						or str(it.get("recipe", "")) == target or str(it.get("named_id", "")) == target \
						or str(it.get("talisman", "")) == target or str(it.get("treasure", "")) == target \
						or str(it.get("kind", "")) == target:
					return true
			return false
		"has_item_tag":
			var p: Dictionary = _person(cond, env, db, "root")
			if p.is_empty() or db == null:
				return false
			var tag: String = str(cond.get("value", cond.get("tag", "")))
			for it in db.items_of(str(p.get("id", ""))):
				if str(it.get("kind", "")) == tag or Array(it.get("tags", [])).has(tag):
					return true
			return false
		"linh_thach_min":
			var p: Dictionary = _person(cond, env, db, "root")
			if not p.is_empty() and db != null:
				db.sync_purse(str(p.get("id", "")))
			return not p.is_empty() and float(p.get("linh_thach", 0.0)) >= float(cond.get("value", 0.0))
		"place_kind":
			var pl: Dictionary = Dictionary(env.get("place", {}))
			var pk: String = place_kind_of(pl, gd)
			return _matches_str_or_array(pk, cond.get("value", ""), true)
		"biome":
			var pl: Dictionary = Dictionary(env.get("place", {}))
			var b: String = str(env.get("biome", ""))
			if b == "":
				b = str(pl.get("biome", Dictionary(pl.get("qi", {})).get("part_biome", "")))
			return _matches_biome(b, cond.get("value", ""))
		"travel_mode":
			var tm: String = str(env.get("travel_mode", ""))
			return _matches_str_or_array(tm, cond.get("value", ""), true)
		"danger_min":
			var pl: Dictionary = Dictionary(env.get("place", {}))
			return int(pl.get("danger", 1)) >= int(cond.get("value", 1))
		"danger_max":
			var pl: Dictionary = Dictionary(env.get("place", {}))
			return int(pl.get("danger", 1)) <= int(cond.get("value", 4))
		"place_owner":
			var pl: Dictionary = Dictionary(env.get("place", {}))
			var want_o: String = str(cond.get("value", ""))
			var holder_id: String = str(pl.get("holder", pl.get("sect_id", "")))
			if want_o == "none" or want_o == "":
				return holder_id == ""
			if holder_id == want_o:
				return true
			if db != null and holder_id != "":
				var srec: Dictionary = db.get_record("sects", holder_id)
				return str(srec.get("key", "")) == want_o
			return false
		"region_id":
			var pl: Dictionary = Dictionary(env.get("place", {}))
			var want_r: String = str(cond.get("value", ""))
			var rid: String = str(pl.get("region_id", ""))
			if rid == want_r:
				return true
			if db != null and rid != "":
				var rrec: Dictionary = db.get_record("regions", rid)
				return str(rrec.get("continent_id", "")) == want_r
			return false
		"place_known":
			var pl: Dictionary = Dictionary(env.get("place", {}))
			var extra: Dictionary = Dictionary(env.get("extra", {}))
			var known: bool = bool(extra.get("place_known", not bool(pl.get("hidden", false))))
			return known == bool(cond.get("value", true))
		"season_of_year":
			var s_idx: int = int(env.get("season", 0))
			var v: Variant = cond.get("value", 0)
			if v is Array:
				return (v as Array).any(func(x): return int(x) == s_idx)
			return s_idx == int(v)
		"year_min":
			return int(env.get("year", 0)) >= int(cond.get("value", 0))
		"year_max":
			return int(env.get("year", 0)) <= int(cond.get("value", 0))
		"event_logged_within":
			if db == null:
				return false
			var sid: String = _scope_id(cond, env, "root")
			var kind_v: String = str(cond.get("event_kind", cond.get("value", "")))
			var within: int = int(cond.get("seasons", 4))
			var spy: int = int(gd.cultivation_rules().get("seasons_per_year", 4)) if gd != null else 4
			var now_s: int = int(env.get("now_season", int(env.get("year", 0)) * spy + int(env.get("season", 0))))
			for e in db.events_of(sid):
				var et: String = str(e.get("type", ""))
				var dt: String = str(Dictionary(e.get("data", {})).get("template_id", ""))
				if et != kind_v and dt != kind_v:
					continue
				var es: int = int(e.get("year", 0)) * spy + int(e.get("season", 0))
				if now_s - es >= 0 and now_s - es <= within:
					return true
			return false
		"story_stage":
			var want_stage: String = str(cond.get("stage", cond.get("value", "")))
			var st: Dictionary = Dictionary(env.get("story", {}))
			var want_sid: String = str(cond.get("story_id", ""))
			if not st.is_empty() and (want_sid == "" or str(st.get("story_id", "")) == want_sid):
				return str(st.get("stage", "")) == want_stage
			if db != null and want_sid != "":
				var root_id: String = str(Dictionary(env.get("root", {})).get("id", ""))
				for srec in _EventStore.active_stories(db, root_id, true):
					if str(srec.get("story_id", "")) == want_sid and str(srec.get("stage", "")) == want_stage:
						return true
			return false
		"person_alive":
			var want_alive: bool = bool(cond.get("value", true))
			var p: Dictionary = _person(cond, env, db, "other")
			if p.is_empty() and str(cond.get("cast_key", "")) != "" and db != null:
				p = _person_by_cast_key(db, str(cond.cast_key))
			return (not p.is_empty() and bool(p.get("alive", false))) == want_alive
		"has_edge":
			return bool(env.get("edge", false)) == bool(cond.get("value", true))
		"co_duyen_left":
			return int(env.get("co_duyen_left", 0)) >= int(cond.get("value", 1))
		"at_bottleneck":
			var p: Dictionary = _person(cond, env, db, "root")
			var extra: Dictionary = Dictionary(env.get("extra", {}))
			var bn: bool = bool(p.get("at_bottleneck", extra.get("at_bottleneck", false)))
			return bn == bool(cond.get("value", true))
		"tam_ma_min":
			var p: Dictionary = _person(cond, env, db, "root")
			return not p.is_empty() and float(p.get("tam_ma", 0.0)) >= float(cond.get("value", 0.0))
		"cast_key":
			var p: Dictionary = _person(cond, env, db, "other")
			return _matches_str_or_array(str(p.get("cast_key", "")), cond.get("value", ""), false)
		"has_secret":
			var p: Dictionary = _person(cond, env, db, "other")
			var want_sec: bool = bool(cond.get("value", true))
			return (_cast_field(p, "secret", gd) != "") == want_sec
		"has_want":
			var p: Dictionary = _person(cond, env, db, "root")
			var want_w: bool = bool(cond.get("value", true))
			return (_cast_field(p, "wants", gd) != "") == want_w
		"chronicle_hidden":
			var cid: String = str(cond.get("chronicle_id", cond.get("value", "")))
			return _is_chronicle_hidden(db, cid)
		"tie_kind":
			if db == null:
				return false
			var r: Dictionary = Dictionary(env.get("root", {}))
			var o: Dictionary = Dictionary(env.get("other", {}))
			if r.is_empty() or o.is_empty():
				return false
			var tie: Dictionary = db.tie_between(str(r.get("id", "")), str(o.get("id", "")))
			if tie.is_empty():
				return false
			var want_k: String = str(cond.get("value", ""))
			var pin: Dictionary = Dictionary(tie.get("pin", {}))
			return pin.has(want_k) or str(tie.get("kind", "")) == want_k
		"sect_at_war":
			var s: Dictionary = _sect(cond, env, db)
			var want_war: bool = bool(cond.get("value", true))
			var at_war: bool = not s.is_empty() and not Array(s.get("wars", [])).is_empty()
			return at_war == want_war
		"needs_breakthrough_herb":
			var p: Dictionary = _person(cond, env, db, "root")
			var want_nbh: bool = bool(cond.get("value", true))
			var extra_nbh: Dictionary = Dictionary(env.get("extra", {}))
			var pid_nbh: String = str(p.get("id", ""))
			var needs: bool = false
			if gd != null and db != null and pid_nbh != "":
				needs = needs_breakthrough_herb(gd, db, pid_nbh, int(p.get("realm_index", 0)))
			else:
				needs = bool(p.get("needs_breakthrough_herb", extra_nbh.get("needs_breakthrough_herb", false)))
			return needs == want_nbh
		"talisman_used":
			var p: Dictionary = _person(cond, env, db, "root")
			var extra_tu: Dictionary = Dictionary(env.get("extra", {}))
			var used_t: bool = bool(p.get("talisman_used", extra_tu.get("talisman_used", false)))
			return used_t == bool(cond.get("value", true))
		"has_insight":
			var p: Dictionary = _person(cond, env, db, "root")
			var extra_hi: Dictionary = Dictionary(env.get("extra", {}))
			var has_i: bool = bool(p.get("has_insight", extra_hi.get("has_insight", false)))
			return has_i == bool(cond.get("value", true))
		"npc_has_scripted_dao":
			var p: Dictionary = _person(cond, env, db, "other")
			if p.is_empty() and str(cond.get("cast_key", "")) != "" and db != null:
				p = _person_by_cast_key(db, str(cond.cast_key))
			elif not p.is_empty() and db != null:
				var pid_sd: String = str(p.get("id", ""))
				if pid_sd != "":
					var live_sd: Dictionary = db.get_record("people", pid_sd)
					if not live_sd.is_empty():
						p = live_sd
			var want_sd: bool = bool(cond.get("value", true))
			var has_sd: bool = false
			if not p.is_empty() and bool(p.get("alive", false)) \
					and not bool(p.get("is_player", false)) and not bool(p.get("is_beast", false)):
				var wu_v: Variant = p.get("ways_unlocked", null)
				var wu_empty: bool = not (wu_v is Array) or (wu_v as Array).is_empty()
				var sd_v: Variant = p.get("scripted_dao", null)
				if wu_empty and sd_v is Dictionary and not (sd_v as Dictionary).is_empty():
					has_sd = not bool((sd_v as Dictionary).get("awakened", false))
			return has_sd == want_sd
		"player_has_way":
			var p_hw: Dictionary = _player_root_rec(cond, env, db)
			if p_hw.is_empty():
				return false
			var want_hw: bool = true
			var wid_hw: String = str(cond.get("way_id", "")).strip_edges()
			if cond.has("value"):
				if typeof(cond["value"]) == TYPE_BOOL:
					want_hw = bool(cond["value"])
				elif wid_hw == "" and cond["value"] is String:
					wid_hw = (cond["value"] as String).strip_edges()
			var cat_hw: String = str(cond.get("category", "")).strip_edges()
			var min_cnt: int = maxi(1, int(cond.get("min_count", 1)))
			var req_state: String = str(cond.get("state", "")).strip_edges()
			var matched_hw: bool = false
			if req_state == "":
				matched_hw = DaoWay.has_way_rec(p_hw, gd, wid_hw, cat_hw, min_cnt)
			elif gd != null and DaoWay.has_way_rec(p_hw, gd, wid_hw, cat_hw, min_cnt):
				var c_hw: Character = _char_from_player_rec(p_hw)
				if wid_hw != "":
					matched_hw = DaoWay.way_state(c_hw, gd, wid_hw) == req_state
				else:
					var seen_st: Dictionary = {}
					var cnt_st: int = 0
					for raw_w in c_hw.ways_unlocked:
						var ws: String = str(raw_w).strip_edges()
						if ws == "" or seen_st.has(ws):
							continue
						seen_st[ws] = true
						if cat_hw != "" and str(DaoWay.way(gd, ws).get("category", "")) != cat_hw:
							continue
						if DaoWay.way_state(c_hw, gd, ws) == req_state:
							cnt_st += 1
							if cnt_st >= min_cnt:
								matched_hw = true
								break
			return matched_hw == want_hw
		"player_can_glimpse_way":
			var p_cg: Dictionary = _player_root_rec(cond, env, db)
			if p_cg.is_empty() or gd == null:
				return false
			var want_cg: bool = true
			var wid_cg: String = str(cond.get("way_id", "")).strip_edges()
			if cond.has("value"):
				if typeof(cond["value"]) == TYPE_BOOL:
					want_cg = bool(cond["value"])
				elif wid_cg == "" and cond["value"] is String:
					wid_cg = (cond["value"] as String).strip_edges()
			var cat_cg: String = str(cond.get("category", "")).strip_edges()
			var c_cg: Character = _char_from_player_rec(p_cg)
			return DaoWay.can_glimpse_way(c_cg, gd, wid_cg, cat_cg) == want_cg
	return false


## Pure read helper mirroring [EventResolver]'s [code]plan_herb[/code] missing-ingredient check
## for [code]realm(realm_index + 1)[/code]'s breakthrough pill (progression-edges.md Rule 6, AC-PE-12).
## Returns false at max realm ([code]realm_index >= realms.size() - 1[/code]), out-of-range realms,
## or when sufficient aged main herbs and companion element value are already owned.
static func needs_breakthrough_herb(gd: GameData, db: WorldDB, owner_id: String, realm_index: int) -> bool:
	if gd == null or db == null or owner_id == "":
		return false
	if realm_index < 0 or realm_index >= gd.realms().size() - 1:
		return false
	var next_realm: Dictionary = gd.realm(realm_index + 1)
	var item_tag: String = str(Dictionary(next_realm.get("entry_requirement", {})).get("item_tag", ""))
	if item_tag == "":
		return false
	var recipe: Dictionary = _recipe_for_tag(gd, item_tag)
	if recipe.is_empty():
		return false
	var owned: Array = db.items_of(owner_id)
	for ing in Array(recipe.get("ingredients", [])):
		if not (ing is Dictionary):
			continue
		var ing_d: Dictionary = ing as Dictionary
		if not Alchemy.is_herb_entry(ing_d):
			var el: String = str(ing_d.get("element", ""))
			if el == "":
				continue
			var held: float = 0.0
			for it in owned:
				if str(it.get("kind", "")) == "herb" and ItemFactory.herb_elements(gd.herb(str(it.get("template", "")))).has(el):
					held += Alchemy.value_at(gd, str(it.get("template", "")), float(it.get("age", 0.0)))
			if held < float(ing_d.get("value", 0.0)) - 1e-9 and Alchemy.basic_herb(gd, el) != "":
				return true
			continue
		var have_n: int = 0
		var req_herb: String = str(ing_d.get("herb", ""))
		var min_age: float = float(ing_d.get("min_age", 0.0))
		for it in owned:
			if str(it.get("kind", "")) == "herb" and str(it.get("template", "")) == req_herb and float(it.get("age", 0.0)) >= min_age - 1e-9:
				have_n += 1
		if have_n < int(ing_d.get("qty", 1)):
			return true
	return false


## Formulas B (Rule 7, AC-EV-10) & Progression Edges Q1 Channel 2 (AC-PE-15):
## effective weight of [param rec] in [param env].
## Returns 0.0 if [code]w_base <= 0[/code] or any active modifier has [code]factor <= 0[/code];
## for [code]kind == "pulse"[/code] templates tagged [code]"co_duyen"[/code], multiplies the product by
## [code]clamp(1.0 + co_duyen_pct / 100.0, f_lo, f_hi)[/code] before clamping to [code][f_lo, f_hi][/code].
static func effective_weight(rec: Dictionary, env: Dictionary, gd: GameData, db: WorldDB) -> float:
	var w_base: float = float(rec.get("weight", 1.0))
	if w_base <= 0.0:
		return 0.0
	var prod: float = 1.0
	if rec.has("weight_mods"):
		var wmods_v: Variant = rec["weight_mods"]
		if wmods_v is Array and not (wmods_v as Array).is_empty():
			for mod in (wmods_v as Array):
				if not (mod is Dictionary):
					continue
				var md: Dictionary = mod as Dictionary
				var mcond_v: Variant = md.get("conditions", null)
				if mcond_v is Dictionary and not (mcond_v as Dictionary).is_empty() and not evaluate(mcond_v as Dictionary, env, gd, db):
					continue
				var f: float = float(md.get("factor", 1.0))
				if f <= 0.0:
					return 0.0
				prod *= f
	var extra_v: Variant = env.get("extra", null)
	if extra_v is Dictionary and (extra_v as Dictionary).has("weight_factors"):
		var extra_factors: Variant = (extra_v as Dictionary)["weight_factors"]
		if extra_factors is Array:
			for f_val in (extra_factors as Array):
				var fv: float = float(f_val)
				if fv <= 0.0:
					return 0.0
				prod *= fv
	var f_lo: float = 0.1
	var f_hi: float = 10.0
	if gd != null:
		var gid: int = gd.get_instance_id()
		if _weights_gd_id != gid:
			_weights_gd_id = gid
			var w_cfg: Dictionary = gd.budgets().get("weights", {})
			_weights_f_lo = float(w_cfg.get("f_lo", 0.1))
			_weights_f_hi = float(w_cfg.get("f_hi", 10.0))
		f_lo = _weights_f_lo
		f_hi = _weights_f_hi
	if rec.has("tags"):
		var tags_v: Variant = rec["tags"]
		if tags_v is Array and (tags_v as Array).has("co_duyen") and str(rec.get("kind", "pulse")) == "pulse" and str(rec.get("hook", "")) == "":
			var cd_pct: float = float(env.get("co_duyen_pct", 0.0))
			var f_cd: float = clampf(1.0 + cd_pct / 100.0, f_lo, f_hi)
			prod *= f_cd
	return w_base * clampf(prod, f_lo, f_hi)


## Returns cached [code](f_lo, f_hi)[/code] effective-weight clamp bounds for [param gd] (Formulas B).
static func weight_bounds(gd: GameData) -> Vector2:
	if gd == null:
		return Vector2(0.1, 10.0)
	var gid: int = gd.get_instance_id()
	if _weights_gd_id != gid:
		_weights_gd_id = gid
		var w_cfg: Dictionary = gd.budgets().get("weights", {})
		_weights_f_lo = float(w_cfg.get("f_lo", 0.1))
		_weights_f_hi = float(w_cfg.get("f_hi", 10.0))
	return Vector2(_weights_f_lo, _weights_f_hi)


## Fast boolean check matching [code]_cast_field(p, field, gd) != ""[/code] with early-out for non-cast NPCs.
static func has_cast_field(p: Dictionary, field: String, gd: GameData) -> bool:
	if p.is_empty():
		return false
	if p.has(field):
		var dv: Variant = p[field]
		if dv != null and not str(dv).strip_edges().is_empty():
			return true
	if field == "secret" and p.has("secrets"):
		var av: Variant = p["secrets"]
		if av != null and not str(av).strip_edges().is_empty():
			return true
	if not p.has("cast_key") or gd == null:
		return false
	var ck_v: Variant = p["cast_key"]
	if ck_v == null:
		return false
	var ck: String = ck_v as String if ck_v is String else str(ck_v)
	if ck.is_empty():
		return false
	var gid: int = gd.get_instance_id()
	if _cast_cache_id != gid:
		_rebuild_cast_cache(gd, gid)
	if field == "wants":
		return _cast_has_want.has(ck)
	if field == "secret":
		return _cast_has_secret.has(ck)
	var crec: Variant = _cast_by_key.get(ck, null)
	if crec is Dictionary:
		var cv: Variant = (crec as Dictionary).get(field, null)
		return cv != null and not str(cv).strip_edges().is_empty()
	return false


static func _rebuild_cast_cache(gd: GameData, gid: int) -> void:
	_cast_cache_id = gid
	_cast_by_key = {}
	_cast_has_want = {}
	_cast_has_secret = {}
	for cp in Array(gd.file("world_history").get("people", [])):
		if cp is Dictionary:
			var cpd: Dictionary = cp as Dictionary
			var ck_s: String = str(cpd.get("key", ""))
			if ck_s != "":
				_cast_by_key[ck_s] = cpd
				var wv: Variant = cpd.get("wants", null)
				if wv != null and not str(wv).strip_edges().is_empty():
					_cast_has_want[ck_s] = true
				var sv: Variant = cpd.get("secret", null)
				if sv != null and not str(sv).strip_edges().is_empty():
					_cast_has_secret[ck_s] = true


## Resolves a place's canonical fixed-world kind (falling back from legacy [code]type[/code] if absent).
static func place_kind_of(place: Dictionary, gd: GameData) -> String:
	var pk_v: Variant = place.get("kind", null)
	if pk_v is String and not (pk_v as String).is_empty():
		return pk_v as String
	var legacy: String = str(place.get("type", ""))
	if legacy == "" or gd == null:
		return legacy
	var gid: int = gd.get_instance_id()
	if _place_kind_gd_id != gid:
		_place_kind_gd_id = gid
		_place_kind_legacy_map = {}
		var kinds: Dictionary = Dictionary(gd.world_gen().get("continent", {})).get("kinds", {})
		for k in kinds:
			var t_str: String = str(Dictionary(kinds[k]).get("type", ""))
			if t_str != "" and not _place_kind_legacy_map.has(t_str):
				_place_kind_legacy_map[t_str] = str(k)
	return str(_place_kind_legacy_map.get(legacy, legacy))


## Renders a Vietnamese text string or variant array using keyed selection and placeholder substitution
## (Rule 22, AC-EV-40). Supports {player}, {root}, {other}, {npc}, {place}, {region}, {sect},
## {other_history}, {npc_history}, {paid}, {story_name}, and {var:<name>}.
static func render_text(raw_text: Variant, subs: Dictionary, seed_key: String = "") -> String:
	var chosen: String = ""
	if raw_text is Array:
		var arr: Array = raw_text as Array
		if arr.is_empty():
			return ""
		var idx: int = RngUtils.keyed_index(seed_key, arr.size()) if seed_key != "" else 0
		chosen = str(arr[idx])
	else:
		chosen = str(raw_text) if raw_text != null else ""
	var out: String = chosen
	if out == "" or not out.contains("{"):
		return out
	for k in subs:
		var ks: String = str(k)
		var token: String = ks if (ks.begins_with("{") and ks.ends_with("}")) else ("{%s}" % ks)
		out = out.replace(token, str(subs[k]))
	return out


# --- Internal Helpers ----------------------------------------------------------------------------

static func _person(cond: Dictionary, env: Dictionary, db: WorldDB, default_scope: String) -> Dictionary:
	var sc: String = str(cond.get("scope", default_scope))
	match sc:
		"root", "player":
			return Dictionary(env.get("root", {}))
		"other", "npc":
			return Dictionary(env.get("other", {}))
	if db != null and sc != "":
		return db.get_record("people", sc)
	return {}


static func _player_root_rec(cond: Dictionary, env: Dictionary, db: WorldDB) -> Dictionary:
	if bool(env.get("npc_mode", false)):
		return {}
	var p: Dictionary = _person(cond, env, db, "root")
	if p.is_empty():
		return {}
	var pid: String = str(p.get("id", ""))
	var live_p: Dictionary = db.get_record("people", pid) if (db != null and pid != "") else {}
	var is_pl: bool = bool(p.get("is_player", live_p.get("is_player", false)))
	var is_bst: bool = bool(p.get("is_beast", live_p.get("is_beast", false)))
	if not is_pl or is_bst:
		return {}
	if live_p.is_empty():
		return p
	# Backfill structured Way/LinhCan fields from live WorldDB record if absent or stringified on env.root.
	var needs_merge: bool = false
	for k in ["ways_unlocked", "way_nodes_open", "way_glimpses_used", "avatar_way_id", "techniques"]:
		if not p.has(k) and live_p.has(k):
			needs_merge = true
			break
	if not needs_merge:
		var lc_v: Variant = p.get("linh_can", null)
		if (not (lc_v is Dictionary) and not (lc_v is LinhCan)) and live_p.get("linh_can", null) is Dictionary:
			needs_merge = true
	if not needs_merge:
		return p
	var merged: Dictionary = p.duplicate()
	for k in ["ways_unlocked", "way_nodes_open", "way_glimpses_used", "avatar_way_id", "techniques"]:
		if not merged.has(k) and live_p.has(k):
			merged[k] = live_p[k]
	var lc_cur: Variant = merged.get("linh_can", null)
	if (not (lc_cur is Dictionary) and not (lc_cur is LinhCan)) and live_p.get("linh_can", null) is Dictionary:
		merged["linh_can"] = live_p["linh_can"]
	return merged


static func _char_from_player_rec(p: Dictionary) -> Character:
	var c := Character.new()
	c.id = str(p.get("id", ""))
	c.is_player = true
	c.is_beast = false
	c.realm_index = int(p.get("realm_index", 0))
	c.ways_unlocked = Character.normalize_ways_unlocked(p.get("ways_unlocked", []))
	c.way_nodes_open = Character.normalize_way_nodes_open(p.get("way_nodes_open", {}))
	c.way_glimpses_used = Character.normalize_way_glimpses_used(p.get("way_glimpses_used", {}))
	c.avatar_way_id = str(p.get("avatar_way_id", "")).strip_edges()
	var lc_v: Variant = p.get("linh_can", null)
	if lc_v is LinhCan:
		c.linh_can = lc_v as LinhCan
	elif lc_v is Dictionary:
		c.linh_can = LinhCan.from_dict(lc_v as Dictionary)
	else:
		c.linh_can = LinhCan.new()
	var techs_v: Variant = p.get("techniques", null)
	if techs_v is Dictionary:
		c.techniques = techs_v as Dictionary
	return c


static func _sect(cond: Dictionary, env: Dictionary, db: WorldDB) -> Dictionary:
	var sc: String = str(cond.get("scope", "sect"))
	if sc == "sect":
		var s: Dictionary = Dictionary(env.get("sect", {}))
		if not s.is_empty():
			return s
		var r_sid: String = str(Dictionary(env.get("root", {})).get("sect_id", ""))
		return db.get_record("sects", r_sid) if (db != null and r_sid != "") else {}
	if sc == "root" or sc == "other":
		var p: Dictionary = _person({"scope": sc}, env, db, sc)
		var sid: String = str(p.get("sect_id", ""))
		return db.get_record("sects", sid) if (db != null and sid != "") else {}
	if db != null and sc != "":
		return db.get_record("sects", sc)
	return {}


static func _scope_id(cond: Dictionary, env: Dictionary, default_scope: String) -> String:
	var sc: String = str(cond.get("scope", default_scope))
	match sc:
		"world":
			return "world"
		"root", "player":
			return str(Dictionary(env.get("root", {})).get("id", ""))
		"other", "npc":
			return str(Dictionary(env.get("other", {})).get("id", ""))
		"place":
			return str(Dictionary(env.get("place", {})).get("id", ""))
		"sect":
			return str(Dictionary(env.get("sect", {})).get("id", ""))
		"story":
			return str(Dictionary(env.get("story", {})).get("id", ""))
	return sc


static func _realm_idx(gd: GameData, val: Variant) -> int:
	if typeof(val) == TYPE_INT or typeof(val) == TYPE_FLOAT:
		return int(val)
	var s: String = str(val)
	if s.is_valid_int():
		return int(s)
	if gd != null:
		var idx: int = gd.realm_index(s)
		if idx >= 0:
			return idx
	return 0


static func _lifespan_left(gd: GameData, p: Dictionary) -> float:
	if p.has("lifespan_left"):
		return float(p.lifespan_left)
	var age: float = float(p.get("age", 16.0))
	var bonus: float = float(p.get("lifespan_bonus", 0.0))
	var base_life: float = 100.0
	if gd != null:
		var r: Dictionary = gd.realm(int(p.get("realm_index", 0)))
		base_life = float(r.get("lifespan", 100.0))
	return maxf(0.0, base_life + bonus - age)


static func _cmp_int(a: int, op: String, b: int) -> bool:
	match op:
		"==", "=":
			return a == b
		"!=":
			return a != b
		">":
			return a > b
		">=":
			return a >= b
		"<":
			return a < b
		"<=":
			return a <= b
	return false


static func _matches_str_or_array(actual: String, expected: Variant, allow_any: bool) -> bool:
	if expected is Array:
		for x in (expected as Array):
			var xs: String = str(x)
			if (allow_any and xs == "any") or xs == actual:
				return true
		return false
	var es: String = str(expected)
	return (allow_any and es == "any") or es == actual


static func _matches_biome(actual: String, expected: Variant) -> bool:
	var norm_a: String = actual.strip_edges().to_lower().replace(" ", "_")
	if expected is Array:
		for x in (expected as Array):
			var nx: String = str(x).strip_edges().to_lower().replace(" ", "_")
			if nx == "any" or nx == norm_a:
				return true
		return false
	var ne: String = str(expected).strip_edges().to_lower().replace(" ", "_")
	return ne == "any" or ne == norm_a


static func _cast_field(p: Dictionary, field: String, gd: GameData) -> String:
	if p.is_empty():
		return ""
	var direct_v: Variant = p.get(field, null)
	if direct_v != null:
		var direct: String = str(direct_v).strip_edges()
		if direct != "":
			return direct
	if field == "secret":
		var alt_v: Variant = p.get("secrets", null)
		if alt_v != null:
			var alt: String = str(alt_v).strip_edges()
			if alt != "":
				return alt
	var ck_v: Variant = p.get("cast_key", null)
	if ck_v == null or gd == null:
		return ""
	var ck: String = str(ck_v)
	if ck == "":
		return ""
	var gid: int = gd.get_instance_id()
	if _cast_cache_id != gid:
		_rebuild_cast_cache(gd, gid)
	var crec: Variant = _cast_by_key.get(ck, null)
	if crec is Dictionary:
		return str((crec as Dictionary).get(field, "")).strip_edges()
	return ""


static func _is_chronicle_hidden(db: WorldDB, cid: String) -> bool:
	if db == null or cid == "":
		return false
	for e in db.all("events"):
		var data: Dictionary = Dictionary(e.get("data", {}))
		if str(data.get("id", "")) == cid:
			return str(e.get("type", "")) == "hidden" or bool(data.get("secret", false))
	return false


static func _recipe_for_tag(gd: GameData, tag: String) -> Dictionary:
	for r in gd.recipes():
		if r is Dictionary and str(Dictionary((r as Dictionary).get("effect", {})).get("tag", "")) == tag:
			return r as Dictionary
	return {}
