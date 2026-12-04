class_name TestFixtures
extends RefCounted
## Shared read-only fixtures for unit tests: the real data files (loaded once) and
## factory functions that build characters with exact values (no random inputs).

static var _gd: GameData = null
static var _tree: DaoDoTree = null
static var _session_snaps: Dictionary = {}
static var _session_snap_order: Array[String] = []
static var _world_snaps: Dictionary = {}
static var _world_snap_order: Array[String] = []
const _SNAP_CACHE_CAP: int = 16


## The project's real data, loaded once. Worlds stay small here so suites run fast: a test that
## needs the real world size reads it from the data file itself.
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
	return _gd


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
static func test_loc(locale_code: String = "en", gd: GameData = null) -> Loc:
	var use_gd: GameData = gd if gd != null else game_data()
	var cfg: Dictionary = use_gd.file("l10n_config") if (use_gd != null and use_gd.registry != null and use_gd.registry.has_file("l10n_config")) else {}
	var l := Loc.new(cfg, TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, use_gd)
	l.set_locale(locale_code)
	return l


## Returns a fresh, isolated GameSession restored from a process-wide cached to_dict() snapshot.
## Avoids re-running WorldBuilder.generate() across tests sharing (gd, seed_v, spec) and avoids
## duplicating the 15 MB db twice because GameSession.load_dict() calls WorldDB.from_dict(raw_db, true)
## and deep-copies every mutable sub-container without mutating its input Dictionary.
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
		direct.new_game(seed_v, spec)
		return direct
	var gd_key: String = "default" if use_gd == game_data() else str(use_gd.get_instance_id())
	var key: String = "%s|%d|%s" % [gd_key, seed_v, spec_key]
	if not _session_snaps.has(key):
		var llm0 := LlmService.new(use_gd)
		llm0.enabled = false
		var s0 := GameSession.new(use_gd, llm0, tree())
		s0.ratings_background = false
		s0.new_game(seed_v, spec)
		var snap: Dictionary = s0.to_dict()
		s0.shutdown()
		if _session_snaps.size() >= _SNAP_CACHE_CAP and not _session_snap_order.is_empty():
			var oldest: String = _session_snap_order.pop_front()
			_session_snaps.erase(oldest)
		_session_snaps[key] = snap
		_session_snap_order.append(key)
	var s := GameSession.new(use_gd, use_llm, tree(), codex_inst, achievements_inst)
	s.ratings_background = false
	var lr: Dictionary = s.load_dict(_session_snaps[key] as Dictionary)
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
			wdb = WorldBuilder.new(use_gd, tree()).generate(r, str(seed_v))
		else:
			wdb = WorldGenerator.new(use_gd, tree()).generate(r)
		if _world_snaps.size() >= _SNAP_CACHE_CAP and not _world_snap_order.is_empty():
			var oldest: String = _world_snap_order.pop_front()
			_world_snaps.erase(oldest)
		_world_snaps[key] = wdb.to_dict()
		_world_snap_order.append(key)
	return WorldDB.from_dict(_world_snaps[key] as Dictionary, true)
