class_name WorldCacheBin
extends RefCounted
## Cross-process Zstd-compressed binary disk caches for [TravelGrid] static continent arrays and
## [WorldDB] test world snapshots (`user://cache/travel_grid_*.bin`, `user://cache/test_world_*.bin`).

const TRAVEL_GRID_VERSION := 2
const WORLD_SNAP_VERSION := 2

const _WORLD_CODE_WATCH_DIRS: Array[String] = [
	"res://src/gameplay",
	"res://src/core",
]

const _WORLD_EXPLICIT_WATCH_PATHS: Array[String] = [
	"res://assets/data/world_generation.json",
	"res://assets/map/continent_11_grid.bin",
	"res://assets/map/continent_11_qi.bin",
	"res://assets/map/continent_11_province_ids.bin",
]

const _TEST_FIXTURES_WATCH_PATH := "res://tests/framework/test_fixtures.gd"

const _WORLD_MAP_BIN_DIR := "res://assets/map"

const _TRAVEL_GRID_WATCH_PATHS: Array[String] = [
	"res://assets/data/world_continent.json",
	"res://assets/data/world_provinces.json",
	"res://assets/data/provinces.json",
	"res://src/gameplay/world/travel_grid.gd",
	"res://src/gameplay/world/world_cache_bin.gd",
	"res://src/gameplay/world/continent_grid.gd",
	"res://src/gameplay/world/continent_data.gd",
]


## Returns platform-matching native `world_core` library paths for the current OS.
static func platform_world_core_paths() -> Array[String]:
	match OS.get_name():
		"Windows":
			return [
				"res://bin/windows/world_core.windows.template_debug.x86_64.dll",
				"res://bin/windows/world_core.windows.template_release.x86_64.dll",
			]
		"Linux", "FreeBSD", "NetBSD", "OpenBSD", "BSD":
			return [
				"res://bin/linux/libworld_core.linux.template_debug.x86_64.so",
				"res://bin/linux/libworld_core.linux.template_release.x86_64.so",
			]
		_:
			return []


static func _append_unique(seen: Dictionary, out: Array[String], path: String) -> void:
	if path.is_empty() or seen.has(path):
		return
	seen[path] = true
	out.append(path)


static func _collect_gd_files_recursive(dir_path: String, seen: Dictionary, out: Array[String]) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		push_error("WorldCacheBin: watched script directory missing on disk: %s" % dir_path)
		return
	for file_name in DirAccess.get_files_at(dir_path):
		if file_name.ends_with(".gd"):
			_append_unique(seen, out, dir_path.path_join(file_name))
		elif file_name.ends_with(".gdc"):
			var gd_path: String = dir_path.path_join(file_name.left(file_name.length() - 1))
			if not FileAccess.file_exists(gd_path):
				_append_unique(seen, out, dir_path.path_join(file_name))
	for sub_name in DirAccess.get_directories_at(dir_path):
		if sub_name.begins_with("."):
			continue
		_collect_gd_files_recursive(dir_path.path_join(sub_name), seen, out)


static func _collect_top_level_bin_files(dir_path: String, seen: Dictionary, out: Array[String]) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		push_error("WorldCacheBin: watched map binary directory missing on disk: %s" % dir_path)
		return
	for file_name in DirAccess.get_files_at(dir_path):
		if file_name.ends_with(".bin"):
			_append_unique(seen, out, dir_path.path_join(file_name))


static func _require_watched_file_fp(path: String, now_sec: int, context: String) -> String:
	if FileAccess.file_exists(path):
		return DataBinCache.file_fingerprint(path, now_sec)
	if path.ends_with(".gd"):
		var gdc_path: String = path + "c"
		if FileAccess.file_exists(gdc_path):
			return DataBinCache.file_fingerprint(gdc_path, now_sec)
	push_error("WorldCacheBin.%s: watched path missing on disk: %s" % [context, path])
	return "missing"


## Returns all sorted, deduplicated non-platform paths fingerprinted by [method world_code_version_sig].
static func world_code_watched_paths() -> Array[String]:
	var seen: Dictionary = {}
	var paths: Array[String] = []
	for dir_path in _WORLD_CODE_WATCH_DIRS:
		_collect_gd_files_recursive(dir_path, seen, paths)
	for explicit_path in _WORLD_EXPLICIT_WATCH_PATHS:
		_append_unique(seen, paths, explicit_path)
	_collect_top_level_bin_files(_WORLD_MAP_BIN_DIR, seen, paths)
	paths.sort()
	return paths


## Returns all non-platform paths fingerprinted by [method travel_grid_fingerprint].
static func travel_grid_watched_paths() -> Array[String]:
	return _TRAVEL_GRID_WATCH_PATHS.duplicate()


## Computes the in-memory content key for [TravelGrid] from [param gd]'s continent & travel rules.
static func travel_grid_mem_key(gd: GameData) -> String:
	var cont: Dictionary = gd.file(ContinentData.DATA_FILE)
	var raw_places: Array = cont.get("places", [])
	var place_coords := PackedInt32Array()
	place_coords.resize(raw_places.size() * 2)
	for idx in raw_places.size():
		var t: Array = raw_places[idx].tile
		place_coords[idx * 2] = int(t[0])
		place_coords[idx * 2 + 1] = int(t[1])
	return (
		"%s|%s|%s|%s|%d|%s"
		% [
			str(cont.get("map_version", "")),
			str(cont.get("grid_file", "")),
			str(cont.get("qi_file", "")),
			JSON.stringify(cont.get("legend", {}).get("biome_ids", {}), "", true, true).sha256_text(),
			hash(place_coords),
			JSON.stringify(gd.file(TravelGrid.RULES_FILE), "", true, true).sha256_text(),
		]
	)


## Computes a content-addressed fingerprint for [TravelGrid] from its in-memory key plus the
## on-disk continent/province/grid files. Returns `""` when caching is disabled or grid is absent.
static func travel_grid_fingerprint(gd: GameData, mem_key: String) -> String:
	if DataBinCache.is_disabled() or gd == null or mem_key.is_empty():
		return ""
	var cont: Dictionary = gd.file(ContinentData.DATA_FILE)
	var grid_file: String = str(cont.get("grid_file", ""))
	if grid_file.is_empty() or not FileAccess.file_exists(grid_file):
		return ""
	if not gd.file(TravelGrid.RULES_FILE).has("speed"):
		return ""
	var qi_file: String = str(cont.get("qi_file", ""))
	var now_sec: int = int(Time.get_unix_time_from_system())
	var qi_fp: String = "none"
	if not qi_file.is_empty():
		qi_fp = _require_watched_file_fp(qi_file, now_sec, "travel_grid_fingerprint")
	var parts := PackedStringArray([
		"tg_v%d" % TRAVEL_GRID_VERSION,
		DataBinCache.godot_version_sig(),
		mem_key,
		"grid=%s" % DataBinCache.file_fingerprint(grid_file, now_sec),
		"qi=%s" % qi_fp,
	])
	for p in _TRAVEL_GRID_WATCH_PATHS:
		parts.append("%s=%s" % [p, _require_watched_file_fp(p, now_sec, "travel_grid_fingerprint")])
	return "\n".join(parts).sha256_text().substr(0, 24)


## Returns the absolute cache path for a [TravelGrid] [param fingerprint].
static func travel_grid_cache_path(fingerprint: String) -> String:
	return DataBinCache.cache_dir().path_join("travel_grid_%s.bin" % fingerprint)


## Extracts packed `MAIN` biome and `REGN` region tile arrays from [param grid] so cached
## [TravelGrid] instances serve `biome_at()` and `region_at()` without re-parsing [ContinentGrid].
static func extract_tile_meta(grid: ContinentGrid) -> Dictionary:
	var n: int = grid.width * grid.height
	var main_arr := PackedInt32Array()
	var regn_arr := PackedInt32Array()
	main_arr.resize(n)
	regn_arr.resize(n)
	var main_l: Dictionary = grid.layer_info("MAIN")
	var regn_l: Dictionary = grid.layer_info("REGN")
	if not main_l.is_empty() and not regn_l.is_empty():
		var main_d: PackedByteArray = main_l.data
		var regn_d: PackedByteArray = regn_l.data
		var main_u8: bool = int(main_l.bytes) == 1
		var main_s: bool = bool(main_l.signed)
		var regn_u8: bool = int(regn_l.bytes) == 1
		var regn_s: bool = bool(regn_l.signed)
		for i in n:
			main_arr[i] = (
				main_d[i] if main_u8 else (main_d.decode_s16(i << 1) if main_s else main_d.decode_u16(i << 1))
			)
			regn_arr[i] = (
				regn_d[i] if regn_u8 else (regn_d.decode_s16(i << 1) if regn_s else regn_d.decode_u16(i << 1))
			)
	else:
		var i: int = 0
		for y in grid.height:
			for x in grid.width:
				main_arr[i] = grid.main_biome(x, y)
				regn_arr[i] = grid.region(x, y)
				i += 1
	return {"main_biome": main_arr, "regn_tile": regn_arr}


## Creates an empty [AStarGrid2D] sized for `[param width] x [param height]`.
static func new_astar(width: int, height: int) -> AStarGrid2D:
	var a := AStarGrid2D.new()
	a.region = Rect2i(0, 0, width, height)
	a.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ALWAYS
	a.update()
	return a


## Rebuilds the ground [AStarGrid2D] from cached [param mode] and [param cost] arrays.
static func build_ground_astar(
	width: int,
	height: int,
	mode: PackedByteArray,
	cost: PackedFloat32Array,
	rules: Dictionary,
	unit: float
) -> AStarGrid2D:
	var a: AStarGrid2D = new_astar(width, height)
	var sp: Dictionary = rules.speed
	var sp_lut := PackedFloat64Array([1.0, float(sp.wilderness), float(sp.road), float(sp.river_up), float(sp.sea)])
	var i: int = 0
	for y in height:
		for x in width:
			var m: int = mode[i]
			if m == TravelGrid.MODE_NONE:
				a.set_point_solid(Vector2i(x, y), true)
			else:
				a.set_point_weight_scale(Vector2i(x, y), float(cost[i]) / sp_lut[m] / unit)
			i += 1
	return a


## Populates [param tg] from its binary disk cache for [param fingerprint]; returns true on hit.
static func try_load_travel_grid(tg: TravelGrid, fingerprint: String) -> bool:
	if fingerprint.is_empty() or DataBinCache.is_disabled():
		return false
	var path: String = travel_grid_cache_path(fingerprint)
	var raw_v: Variant = DataBinCache.read_zstd_var(path, TRAVEL_GRID_VERSION)
	if not (raw_v is Dictionary):
		return false
	if not tg.import_cache_payload(raw_v as Dictionary):
		DirAccess.remove_absolute(path)
		return false
	return true


## Writes [param tg]'s computed static continent arrays atomically to disk for [param fingerprint].
static func save_travel_grid(tg: TravelGrid, fingerprint: String) -> bool:
	if fingerprint.is_empty() or DataBinCache.is_disabled() or not tg.errors.is_empty():
		return false
	return DataBinCache.write_zstd_var(
		travel_grid_cache_path(fingerprint),
		tg.export_cache_payload(),
		TRAVEL_GRID_VERSION,
		"travel_grid_",
		8
	)


## Returns `"small:<key>"` if [param gd] is a cached entry of [param small_gds], else `""`.
static func find_small_gd_sig(small_gds: Dictionary, gd: GameData) -> String:
	for k in small_gds:
		if small_gds[k] == gd:
			return "small:" + str(k)
	return ""


static var _standalone_world_code_sig: String = ""


## Computes a signature over all gameplay/core scripts, explicit data/map-binary paths,
## and platform-matching `world_core` native libs so any worldgen code or data edit
## auto-invalidates cached worlds. Memoized in-process when `OS.has_feature("standalone")`
## (immutable `.pck`), and computed fresh per call in editor/dev runs so in-process edits
## invalidate immediately. Excludes `res://tests/` so exported builds never hit missing test paths.
static func world_code_version_sig() -> String:
	var is_standalone: bool = OS.has_feature("standalone")
	if is_standalone and not _standalone_world_code_sig.is_empty():
		return _standalone_world_code_sig
	var now_sec: int = int(Time.get_unix_time_from_system())
	var parts := PackedStringArray([
		"world_v%d" % WORLD_SNAP_VERSION,
		DataBinCache.godot_version_sig(),
	])
	for p in world_code_watched_paths():
		parts.append("%s=%s" % [p, _require_watched_file_fp(p, now_sec, "world_code_version_sig")])
	for p in platform_world_core_paths():
		parts.append("%s=%s" % [p, DataBinCache.file_fingerprint(p, now_sec)])
	var sig: String = "\n".join(parts).sha256_text().substr(0, 24)
	if is_standalone:
		_standalone_world_code_sig = sig
	return sig


## Computes the cross-process test world snapshot fingerprint for `(data_fp, seed, cfg_sig, code_sig, fixtures_fp)`.
static func world_snap_fingerprint(seed_v: int, cfg_sig: String) -> String:
	if cfg_sig.is_empty() or DataBinCache.is_disabled():
		return ""
	var data_fp: String = DataBinCache.fingerprint_res_data("res://assets/data")
	if data_fp.is_empty():
		return ""
	var now_sec: int = int(Time.get_unix_time_from_system())
	var code_sig: String = world_code_version_sig()
	var fixtures_fp: String = _require_watched_file_fp(_TEST_FIXTURES_WATCH_PATH, now_sec, "world_snap_fingerprint")
	var key: String = "%s|%d|%s|%s|%s" % [data_fp, seed_v, cfg_sig, code_sig, fixtures_fp]
	return key.sha256_text().substr(0, 24)


## Returns the absolute cache path for a world snapshot [param fingerprint].
static func world_snap_cache_path(fingerprint: String) -> String:
	return DataBinCache.cache_dir().path_join("test_world_%s.bin" % fingerprint)


## Loads a cross-process binary [WorldDB] snapshot for canonical [param cfg_sig], or builds one via
## [WorldBuilder]/[WorldGenerator] and publishes it atomically for sibling test workers.
static func load_or_build_world_snap(
	seed_v: int,
	gd: GameData,
	tree: DaoDoTree,
	cfg_sig: String = ""
) -> Dictionary:
	var fp: String = world_snap_fingerprint(seed_v, cfg_sig)
	if not fp.is_empty():
		var cached: Variant = DataBinCache.read_zstd_var(world_snap_cache_path(fp), WORLD_SNAP_VERSION)
		if cached is Dictionary and (cached as Dictionary).has("tables"):
			return cached as Dictionary
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	var wdb: WorldDB
	var build_ok: bool = true
	if gd.registry.has_file(WorldBuilder.HISTORY_FILE) and gd.registry.has_file(ContinentData.DATA_FILE):
		var wb := WorldBuilder.new(gd, tree)
		wdb = wb.generate(r, str(seed_v))
		if not wb.errors.is_empty():
			build_ok = false
			push_error("TestFixtures.cached_world: WorldBuilder errors: %s" % "; ".join(wb.errors))
	else:
		wdb = WorldGenerator.new(gd, tree).generate(r)
	var snap: Dictionary = wdb.to_dict(false)
	if build_ok and not fp.is_empty():
		DataBinCache.write_zstd_var(
			world_snap_cache_path(fp),
			snap,
			WORLD_SNAP_VERSION,
			"test_world_",
			32
		)
	return snap
