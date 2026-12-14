class_name TestFixtures
extends RefCounted
## Shared read-only fixtures for unit tests: the real data files (loaded once) and
## factory functions that build characters, trimmed worlds, and cached sessions with exact values.

static var _gd: GameData = null
static var _small_gds: Dictionary = {}
static var _tree: DaoDoTree = null
static var _shared_locs: Dictionary = {}
static var _session_snaps: Dictionary = {}
static var _session_snap_order: Array[String] = []
static var _world_snaps: Dictionary = {}
static var _world_snap_order: Array[String] = []
const _SNAP_CACHE_CAP: int = 32


## The project's real data, loaded once and frozen read-only so suites cannot pollute shared data.
## Worlds stay small here so suites run fast: a test that needs the real world size reads it from
## the data file itself. Use [method small_game_data] (frozen, trimmed cast) or
## [method mutable_game_data] / [method clone_game_data] for isolated mutations.
static func game_data() -> GameData:
	if _gd == null:
		_gd = GameData.load_from("res://assets/data")
		# 80 random cultivators beside the authored cast (the world-depth cast grows with each exported sect, Stage 7)
		var cast: int = 0
		for n in Dictionary(_gd.file("world_history").get("living_cast_by_realm", {})).values():
			cast += int(n)
		_gd.world_gen().people.world_cultivators = cast + 80
		_gd.world_gen().people.world_cultivators_min = 0
		# Power Rankings is on in the shipped data; with it, every session these suites start would run world-
		# generation panels and a 10,000-fight batch a season. The suites here test other systems, so it is off;
		# tests/unit/ranking runs it on its own data.
		_gd.file("combat_rankings")["enabled"] = false
		_gd.freeze()
	return _gd


## Returns a process-cached, frozen [GameData] whose `world_history` cast is trimmed to essential
## living sect leaders, beast owners, and legendary-item holders (~84 NPCs vs ~2,014), cutting
## [method WorldBuilder.generate] and snapshot restore time by ~3x with zero build errors.
static func small_game_data(
	ratings_enabled: bool = false,
	season_budget: int = 120,
	worldgen_budget: int = 60,
	extra_cultivators: int = 30
) -> GameData:
	var key: String = "%d|%d|%d|%d" % [
		1 if ratings_enabled else 0,
		season_budget if ratings_enabled else 0,
		worldgen_budget if ratings_enabled else 0,
		extra_cultivators,
	]
	if _small_gds.has(key):
		return _small_gds[key] as GameData

	var src: GameData = game_data()
	var files: Dictionary = src.registry.files().duplicate(false)

	var kept_living: int = 0
	if files.has(WorldBuilder.HISTORY_FILE) and files[WorldBuilder.HISTORY_FILE] is Dictionary:
		var base_hist: Dictionary = files[WorldBuilder.HISTORY_FILE] as Dictionary
		var hist: Dictionary = base_hist.duplicate(false)
		var kept_keys: Dictionary = {}
		for s_v in Array(base_hist.get("sects", [])):
			if s_v is Dictionary:
				var sd: Dictionary = s_v as Dictionary
				var lk: String = str(sd.get("leader", "")).strip_edges()
				if lk != "":
					kept_keys[lk] = true
				var lid: String = str(sd.get("leader_id", "")).strip_edges()
				if lid != "":
					kept_keys[lid] = true
		for b_v in Array(base_hist.get("beasts", [])):
			if b_v is Dictionary:
				var ok: String = str((b_v as Dictionary).get("owner_id", "")).strip_edges()
				if ok != "":
					kept_keys[ok] = true
		for l_v in Array(base_hist.get("legendary_items", [])):
			if l_v is Dictionary:
				var ld: Dictionary = l_v as Dictionary
				var hk: String = str(ld.get("holder", "")).strip_edges()
				if hk != "":
					kept_keys[hk] = true
				var hid: String = str(ld.get("holder_id", "")).strip_edges()
				if hid != "":
					kept_keys[hid] = true
		var raw_people: Array = Array(base_hist.get("people", []))
		for p_v in raw_people:
			if p_v is Dictionary:
				var pd: Dictionary = p_v as Dictionary
				if bool(pd.get("alive", false)):
					var rnk: String = str(pd.get("rank", "")).strip_edges()
					if rnk == "tong_chu" or rnk == "leader":
						var pk: String = str(pd.get("key", "")).strip_edges()
						if pk != "":
							kept_keys[pk] = true

		var kept_people: Array = []
		var by_realm: Dictionary = {}
		for p_v in raw_people:
			if not (p_v is Dictionary):
				continue
			var pd: Dictionary = p_v as Dictionary
			var pk: String = str(pd.get("key", "")).strip_edges()
			if not kept_keys.has(pk):
				continue
			var out_p: Dictionary = pd.duplicate(true)
			if out_p.has("master") and not kept_keys.has(str(out_p.get("master", "")).strip_edges()):
				out_p.erase("master")
			kept_people.append(out_p)
			if bool(out_p.get("alive", false)):
				kept_living += 1
				var rm: String = str(out_p.get("realm", ""))
				if rm != "":
					by_realm[rm] = int(by_realm.get(rm, 0)) + 1

		var kept_builds: Dictionary = {}
		var raw_builds_v: Variant = base_hist.get("cast_builds", {})
		if raw_builds_v is Dictionary:
			var raw_builds: Dictionary = raw_builds_v as Dictionary
			for k in kept_keys:
				if raw_builds.has(k):
					var bv: Variant = raw_builds[k]
					kept_builds[k] = bv.duplicate(true) if (bv is Dictionary or bv is Array) else bv

		var kept_ties: Array = []
		for t_v in Array(base_hist.get("ties", [])):
			if t_v is Dictionary:
				var td: Dictionary = t_v as Dictionary
				if kept_keys.has(str(td.get("a", ""))) and kept_keys.has(str(td.get("b", ""))):
					kept_ties.append(td.duplicate(true))

		var kept_events: Array = []
		for e_v in Array(base_hist.get("events", [])):
			if not (e_v is Dictionary):
				continue
			var ed: Dictionary = e_v as Dictionary
			var e_people: Array = Array(ed.get("people", []))
			var keep_ev: bool = true
			for ep in e_people:
				if not kept_keys.has(str(ep)):
					keep_ev = false
					break
			if keep_ev:
				kept_events.append(ed.duplicate(true))

		hist["people"] = kept_people
		hist["living_cast_by_realm"] = by_realm
		hist["cast_builds"] = kept_builds
		hist["ties"] = kept_ties
		hist["events"] = kept_events
		files[WorldBuilder.HISTORY_FILE] = hist

	if files.has("world_generation") and files["world_generation"] is Dictionary:
		var wg: Dictionary = (files["world_generation"] as Dictionary).duplicate(true)
		if wg.has("people") and wg["people"] is Dictionary:
			var wg_people: Dictionary = wg["people"] as Dictionary
			wg_people["world_cultivators"] = kept_living + maxi(0, extra_cultivators)
			wg_people["world_cultivators_min"] = 0
		files["world_generation"] = wg

	if files.has("combat_rankings") and files["combat_rankings"] is Dictionary:
		var cr: Dictionary = (files["combat_rankings"] as Dictionary).duplicate(true)
		cr["enabled"] = ratings_enabled
		if ratings_enabled:
			cr["season_fight_budget"] = maxi(1, season_budget)
			cr["worldgen_fight_budget"] = maxi(1, worldgen_budget)
		files["combat_rankings"] = cr

	var reg := DataRegistry.from_files(files)
	var sgd := GameData.new()
	sgd.setup(reg)
	sgd.freeze()
	_small_gds[key] = sgd
	return sgd


## Shallow-clones [param base_gd] (default [method game_data]) into a fresh mutable [GameData],
## deep-duplicating every data file stem listed in [param unfreeze_stems] so callers can safely
## mutate those files without affecting any shared or frozen [GameData].
static func clone_game_data(unfreeze_stems: Array = [], base_gd: GameData = null) -> GameData:
	var src: GameData = base_gd if base_gd != null else game_data()
	var files: Dictionary = src.registry.files().duplicate(false)
	for stem_v in unfreeze_stems:
		var stem: String = str(stem_v)
		if files.has(stem) and files[stem] is Dictionary:
			files[stem] = (files[stem] as Dictionary).duplicate(true)
	var reg := DataRegistry.from_files(files)
	var out := GameData.new()
	out.setup(reg)
	return out


## Returns a fresh mutable [GameData] cloned from [param base_gd] (default [method game_data]) with
## each `stem -> Dictionary` entry in [param overrides] deep-merged onto an unfrozen copy of that
## file (or installed as a new file if absent). Never mutates [param base_gd].
static func mutable_game_data(overrides: Dictionary = {}, base_gd: GameData = null) -> GameData:
	var src: GameData = base_gd if base_gd != null else game_data()
	var files: Dictionary = src.registry.files().duplicate(false)
	for stem_v in overrides:
		var stem: String = str(stem_v)
		var patch_v: Variant = overrides[stem_v]
		if not (patch_v is Dictionary):
			continue
		if files.has(stem) and files[stem] is Dictionary:
			var merged: Dictionary = (files[stem] as Dictionary).duplicate(true)
			_deep_merge_into(merged, patch_v as Dictionary)
			files[stem] = merged
		else:
			files[stem] = (patch_v as Dictionary).duplicate(true)
	var reg := DataRegistry.from_files(files)
	var out := GameData.new()
	out.setup(reg)
	return out


static func _deep_merge_into(target: Dictionary, patch: Dictionary) -> void:
	for k in patch:
		var pv: Variant = patch[k]
		if target.has(k) and target[k] is Dictionary and pv is Dictionary:
			_deep_merge_into(target[k] as Dictionary, pv as Dictionary)
		else:
			target[k] = pv.duplicate(true) if (pv is Dictionary or pv is Array) else pv


## The Đạo Đồ generated from the real data, built once.
static func tree() -> DaoDoTree:
	if _tree == null:
		_tree = DaoDoTree.load_map(game_data())
	return _tree


## A character with every thiên phú at [param stat_value] and the given purities.
static func character(purities: Dictionary, stat_value: int = 50, realm_index: int = 0, stage: int = 0) -> Character:
	var c := Character.new()
	c.name = "Test"
	for def in game_data().thien_phu_defs():
		c.thien_phu[def.id] = stat_value
	for e in purities.keys():
		c.linh_can.elements[e] = float(purities[e])
	c.realm_index = realm_index
	c.stage = stage
	c.level = Ladder.stage_first_level(game_data(), realm_index, stage)
	c.level_peak = c.level
	var t := tree()
	var start: int = t.npc_start(c.linh_can, game_data())
	c.tree_nodes = [start] if start >= 0 else []
	return c


## Deterministic canonical key for JSON-compatible values; returns "" if an uncacheable Object/Callable is present.
static func _canonical_key(v: Variant) -> String:
	match typeof(v):
		TYPE_NIL:
			return "null"
		TYPE_BOOL:
			return "b:1" if bool(v) else "b:0"
		TYPE_INT:
			return "i:%d" % int(v)
		TYPE_FLOAT:
			return "f:%s" % JSON.stringify(float(v))
		TYPE_STRING, TYPE_STRING_NAME:
			return "s:%s" % JSON.stringify(str(v))
		TYPE_ARRAY:
			var parts := PackedStringArray()
			for elem in v as Array:
				var ek: String = _canonical_key(elem)
				if ek == "":
					return ""
				parts.append(ek)
			return "[" + ",".join(parts) + "]"
		TYPE_DICTIONARY:
			var d: Dictionary = v as Dictionary
			var pairs: Array = []
			for k in d.keys():
				var kk: String = _canonical_key(k)
				var vk: String = _canonical_key(d[k])
				if kk == "" or vk == "":
					return ""
				pairs.append([kk, vk])
			pairs.sort_custom(func(a, b): return str(a[0]) < str(b[0]))
			var parts := PackedStringArray()
			for p in pairs:
				parts.append("%s=%s" % [str(p[0]), str(p[1])])
			return "{" + ",".join(parts) + "}"
		_:
			return ""


## Returns a fresh, isolated [Loc] initialized from [method game_data]'s [code]l10n_config[/code] without touching disk.
## Use this when a test mutates locale state dynamically; prefer [method shared_loc] for read-only suites.
static func test_loc(locale_code: String = "en", gd: GameData = null) -> Loc:
	var use_gd: GameData = gd if gd != null else game_data()
	var cfg: Dictionary = use_gd.file("l10n_config") if (use_gd != null and use_gd.registry != null and use_gd.registry.has_file("l10n_config")) else {}
	var l := Loc.new(cfg, TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, use_gd)
	l.set_locale(locale_code)
	return l


## Returns a process-cached read-only [Loc] per `(gd, locale_code)` so read-only suites do not
## re-parse `.po` catalogs from disk on every test. Do not call `set_locale()` on the returned instance.
static func shared_loc(locale_code: String = "en", gd: GameData = null) -> Loc:
	var use_gd: GameData = gd if gd != null else game_data()
	var gd_key: String = "default" if use_gd == game_data() else str(use_gd.get_instance_id())
	var key: String = "%s|%s" % [gd_key, locale_code]
	if not _shared_locs.has(key):
		_shared_locs[key] = test_loc(locale_code, use_gd)
	return _shared_locs[key] as Loc


## Returns a canonical deterministic digest string for [param s] using zero-copy `to_dict(false)`.
static func state_digest(s: GameSession) -> String:
	return JSON.stringify(s.to_dict(false), "", false, true)


## Returns a fresh, isolated GameSession restored from a process-wide cached to_dict() snapshot.
## Decouples world build from player spec by reusing [method cached_world] via [method GameSession.new_game_with_world],
## captures the snapshot zero-copy via `to_dict(false)`, and restores with trusted `skip_validation = true`
## while preserving full table deep-copy isolation (`owns_dict = false`).
static func cached_session(
	seed_v: int = 4242,
	spec: Dictionary = {},
	gd: GameData = null,
	llm: LlmService = null,
	codex_inst: Variant = null,
	achievements_inst: Variant = null
) -> GameSession:
	var use_gd: GameData = gd if gd != null else game_data()
	var use_llm: LlmService = llm
	if use_llm == null:
		use_llm = LlmService.new(use_gd)
		use_llm.enabled = false
	var spec_key: String = _canonical_key(spec)
	if spec_key == "":
		var direct := GameSession.new(use_gd, use_llm, tree(), codex_inst, achievements_inst)
		direct.ratings_background = false
		direct.new_game_with_world(seed_v, spec, cached_world(seed_v, use_gd))
		return direct
	var gd_key: String = "default" if use_gd == game_data() else str(use_gd.get_instance_id())
	var key: String = "%s|%d|%s" % [gd_key, seed_v, spec_key]
	if not _session_snaps.has(key):
		var pre_db: WorldDB = cached_world(seed_v, use_gd)
		var llm0 := LlmService.new(use_gd)
		llm0.enabled = false
		var s0 := GameSession.new(use_gd, llm0, tree())
		s0.ratings_background = false
		s0.new_game_with_world(seed_v, spec, pre_db)
		var snap: Dictionary = s0.to_dict(false)
		s0.shutdown()
		if _session_snaps.size() >= _SNAP_CACHE_CAP and not _session_snap_order.is_empty():
			var oldest: String = _session_snap_order.pop_front()
			_session_snaps.erase(oldest)
		_session_snaps[key] = snap
		_session_snap_order.append(key)
	var s := GameSession.new(use_gd, use_llm, tree(), codex_inst, achievements_inst)
	s.ratings_background = false
	var lr: Dictionary = s.load_dict(_session_snaps[key] as Dictionary, false, true)
	if not bool(lr.get("ok", false)):
		push_error("TestFixtures.cached_session: load_dict failed for key %s: %s" % [key, str(lr.get("lines", []))])
	return s


## Returns a fresh, isolated WorldDB restored from a process-wide cached to_dict() snapshot.
static func cached_world(seed_v: int = 4242, gd: GameData = null) -> WorldDB:
	var use_gd: GameData = gd if gd != null else game_data()
	var gd_key: String = "default" if use_gd == game_data() else str(use_gd.get_instance_id())
	var key: String = "%s|%d" % [gd_key, seed_v]
	if not _world_snaps.has(key):
		var r := RandomNumberGenerator.new()
		r.seed = seed_v
		var wdb: WorldDB
		if use_gd.registry.has_file(WorldBuilder.HISTORY_FILE) and use_gd.registry.has_file(ContinentData.DATA_FILE):
			var wb := WorldBuilder.new(use_gd, tree())
			wdb = wb.generate(r, str(seed_v))
			if not wb.errors.is_empty():
				push_error("TestFixtures.cached_world: WorldBuilder errors: %s" % "; ".join(wb.errors))
		else:
			wdb = WorldGenerator.new(use_gd, tree()).generate(r)
		if _world_snaps.size() >= _SNAP_CACHE_CAP and not _world_snap_order.is_empty():
			var oldest: String = _world_snap_order.pop_front()
			_world_snaps.erase(oldest)
		_world_snaps[key] = wdb.to_dict(false)
		_world_snap_order.append(key)
	return WorldDB.from_dict(_world_snaps[key] as Dictionary, true, true)


## Returns a fresh, isolated [WorldDB] built from [method small_game_data].
static func cached_small_world(seed_v: int = 4242, ratings_enabled: bool = false) -> WorldDB:
	return cached_world(seed_v, small_game_data(ratings_enabled))


## Returns a fresh, isolated [GameSession] built from [method small_game_data].
static func cached_small_session(
	seed_v: int = 4242,
	spec: Dictionary = {},
	ratings_enabled: bool = false,
	llm: LlmService = null,
	codex_inst: Variant = null,
	achievements_inst: Variant = null
) -> GameSession:
	return cached_session(seed_v, spec, small_game_data(ratings_enabled), llm, codex_inst, achievements_inst)


## Builds a lightweight (<1ms) [WorldDB] with optional [param places] and [param people] records
## for unit tests that do not need full continent generation.
static func minimal_world(places: Array = [], people: Array = []) -> WorldDB:
	var db := WorldDB.new()
	Ties.set_now(db, 1200 * 4)
	var reg := {"id": "r1", "name": "Test Region", "places": []}
	db.put("regions", reg)
	if places.is_empty():
		var p0 := {
			"id": "l1",
			"name": "Test Place",
			"type": "thanh",
			"kind": "town",
			"region_id": "r1",
			"density": 1.0,
			"danger": 1,
			"market": true,
			"bounties": true,
			"links": [],
			"sect_id": "",
		}
		db.put("places", p0)
		(db.get_record("regions", "r1")["places"] as Array).append("l1")
	else:
		for p_v in places:
			if not (p_v is Dictionary):
				continue
			var p: Dictionary = (p_v as Dictionary).duplicate(true)
			if not p.has("region_id"):
				p["region_id"] = "r1"
			if not p.has("links"):
				p["links"] = []
			var pid: String = str(p["id"]) if p.has("id") else ""
			if pid != "":
				db.put("places", p)
			else:
				pid = db.add("places", p)
			if str(p.get("region_id", "")) == "r1":
				var rplaces: Array = db.get_record("regions", "r1")["places"] as Array
				if not rplaces.has(pid):
					rplaces.append(pid)
	for per_v in people:
		if not (per_v is Dictionary):
			continue
		var per: Dictionary = (per_v as Dictionary).duplicate(true)
		if per.has("id") and str(per["id"]) != "":
			db.put("people", per)
		else:
			db.add("people", per)
	return db


## Builds a lightweight (<1ms) wired [GameSession] backed by [param db] (default [method minimal_world])
## without running [WorldBuilder.generate].
static func minimal_session(seed_v: int = 4242, db: WorldDB = null, gd: GameData = null) -> GameSession:
	var use_gd: GameData = gd if gd != null else game_data()
	var use_db: WorldDB = db if db != null else minimal_world()
	var llm := LlmService.new(use_gd)
	llm.enabled = false
	var s := GameSession.new(use_gd, llm, tree())
	s.ratings_background = false
	s.seed_value = seed_v
	s.rng.seed = RngUtils.stable_hash("player:%d" % seed_v)
	s.year = (
		int(use_gd.file(WorldBuilder.HISTORY_FILE).get("start_year", 1200))
		if (use_gd.registry != null and use_gd.registry.has_file(WorldBuilder.HISTORY_FILE))
		else 1200
	)
	s.season = 0
	s.db = use_db
	var existing_player: Dictionary = {}
	for p in use_db.all("people"):
		if bool(p.get("is_player", false)):
			existing_player = p
			break
	if not existing_player.is_empty():
		s.player = Character.from_dict(existing_player)
	else:
		s.player = character({"kim": 50}, 50, 0, 0)
		s.player.is_player = true
		var all_places: Array = use_db.all("places")
		if not all_places.is_empty():
			var first_place: String = str(all_places[0].get("id", ""))
			s.player.home_id = first_place
			s.player.location_id = first_place
		s.player.id = use_db.add("people", s.player.to_dict())
	s._wire()
	s.sync_player()
	return s
