extends DaoTestSuite
## Unit tests for Tier-0 binary DataRegistry cache, lossless .po Translation cache,
## cached TravelGrid, and cross-process binary world_cache.

const _TerminalMain := preload("res://src/debug_terminal/terminal_main.gd")

var _tmp_dirs: Array[String] = []
var _tmp_cache_files: Array[String] = []
var _seq: int = 0
var _prev_disable_env: String = ""
var _iso_cache_dir: String = ""


func before_test() -> void:
	_prev_disable_env = OS.get_environment("TTD_DISABLE_DATA_CACHE")
	_seq += 1
	_iso_cache_dir = ProjectSettings.globalize_path(
		"user://test_cache_iso_%d_%d_%d" % [OS.get_process_id(), get_instance_id(), _seq]
	)
	DirAccess.make_dir_recursive_absolute(_iso_cache_dir)
	DataBinCache.set_cache_dir_override(_iso_cache_dir)


func after_test() -> void:
	DataBinCache.clear_cache_dir_override()
	OS.set_environment("TTD_DISABLE_DATA_CACHE", _prev_disable_env)
	if not _iso_cache_dir.is_empty():
		_rm_tree(_iso_cache_dir)
		_iso_cache_dir = ""
	for cf in _tmp_cache_files:
		if FileAccess.file_exists(cf):
			DirAccess.remove_absolute(cf)
	_tmp_cache_files.clear()
	for dir_path in _tmp_dirs:
		_rm_tree(dir_path)
	_tmp_dirs.clear()


func _make_tmp_dir(tag: String) -> String:
	_seq += 1
	var p: String = ProjectSettings.globalize_path(
		"user://test_bin_cache_%d_%d_%d_%s" % [OS.get_process_id(), get_instance_id(), _seq, tag]
	)
	DirAccess.make_dir_recursive_absolute(p)
	_tmp_dirs.append(p)
	return p


func _write_text(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	assert_true(f != null, "failed to open temp file: " + path)
	if f == null:
		return
	f.store_string(text)
	f.close()


static func _rm_tree(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	for sub in DirAccess.get_directories_at(dir_path):
		_rm_tree(dir_path.path_join(sub))
	for name in DirAccess.get_files_at(dir_path):
		DirAccess.remove_absolute(dir_path.path_join(name))
	DirAccess.remove_absolute(dir_path)


static func _deep_exact_eq(a: Variant, b: Variant) -> bool:
	var ta: int = typeof(a)
	if ta != typeof(b):
		return false
	match ta:
		TYPE_DICTIONARY:
			var da: Dictionary = a as Dictionary
			var db: Dictionary = b as Dictionary
			if da.size() != db.size():
				return false
			for k in da:
				if not db.has(k) or not _deep_exact_eq(da[k], db[k]):
					return false
			return true
		TYPE_ARRAY:
			var aa: Array = a as Array
			var ab: Array = b as Array
			if aa.size() != ab.size():
				return false
			for i in aa.size():
				if not _deep_exact_eq(aa[i], ab[i]):
					return false
			return true
		TYPE_FLOAT:
			var fa: float = float(a)
			var fb: float = float(b)
			return (is_nan(fa) and is_nan(fb)) or fa == fb
		_:
			return a == b


func test_data_registry_binary_cache_matches_raw_json_and_accelerates_reload() -> void:
	var data_dir := "res://assets/data"
	# 1. Raw JSON load with cache explicitly disabled via TTD_DISABLE_DATA_CACHE=1
	OS.set_environment("TTD_DISABLE_DATA_CACHE", "1")
	assert_true(DataBinCache.is_disabled(), "TTD_DISABLE_DATA_CACHE=1 disables cache")
	var t_raw0: int = Time.get_ticks_usec()
	var raw_gd: GameData = GameData.load_from(data_dir)
	var raw_ms: float = float(Time.get_ticks_usec() - t_raw0) / 1000.0
	assert_true(raw_gd.registry.errors.is_empty(), "raw JSON load succeeds cleanly")

	# 2. Cold binary cache write (delete any existing entry for this fingerprint first)
	OS.set_environment("TTD_DISABLE_DATA_CACHE", "")
	assert_false(DataBinCache.is_disabled(), "cache enabled when env unset")
	var fp: String = DataBinCache.fingerprint_res_data(data_dir)
	assert_true(not fp.is_empty(), "res://assets/data fingerprint non-empty")
	var cpath: String = DataBinCache.registry_cache_path(fp)
	if FileAccess.file_exists(cpath):
		DirAccess.remove_absolute(cpath)

	var t_cold0: int = Time.get_ticks_usec()
	var cold_gd: GameData = GameData.load_from(data_dir)
	var cold_ms: float = float(Time.get_ticks_usec() - t_cold0) / 1000.0
	assert_true(cold_gd.registry.errors.is_empty(), "cold cache-writing load succeeds")
	assert_true(FileAccess.file_exists(cpath), "binary cache file created on disk")

	# 3. Warm binary cache HIT load
	var t_hit0: int = Time.get_ticks_usec()
	var cached_gd: GameData = GameData.load_from(data_dir)
	var hit_ms: float = float(Time.get_ticks_usec() - t_hit0) / 1000.0
	assert_true(cached_gd.registry.errors.is_empty(), "cached binary load succeeds")

	# 4. Verify 100% bit-identical data structure & Variant types
	var raw_files: Dictionary = raw_gd.registry.files()
	var cached_files: Dictionary = cached_gd.registry.files()
	assert_eq(cached_files.size(), raw_files.size(), "same file count loaded")
	for fid in raw_files:
		assert_true(cached_files.has(fid), "cached registry contains %s" % str(fid))
		assert_true(
			_deep_exact_eq(raw_files[fid], cached_files[fid]),
			"binary cache roundtrip is bit-identical for %s" % str(fid)
		)

	# 5. Verify freeze() & GameData indexes match identically
	raw_gd.freeze()
	cached_gd.freeze()
	assert_true(cached_gd.is_frozen(), "cached GameData freezes cleanly")
	assert_eq(cached_gd.realms().size(), raw_gd.realms().size(), "realms count identical")
	assert_true(_deep_exact_eq(cached_gd.realm(0), raw_gd.realm(0)), "realm(0) identical")
	assert_true(_deep_exact_eq(cached_gd.origins(), raw_gd.origins()), "origins identical")
	print(
		"[CACHE_BENCH] DataRegistry res://assets/data: raw_json=%.1fms cold_write=%.1fms cached_hit=%.1fms speedup=%.2fx"
		% [raw_ms, cold_ms, hit_ms, raw_ms / maxf(0.1, hit_ms)]
	)


func test_data_registry_cache_invalidates_immediately_on_temp_json_modify_add_remove() -> void:
	OS.set_environment("TTD_DISABLE_DATA_CACHE", "")
	var dir: String = _make_tmp_dir("invalidate")
	var alpha_p: String = dir.path_join("alpha.json")
	var beta_p: String = dir.path_join("beta.json")
	_write_text(alpha_p, '{"schema_version": 1, "val": 100}')
	_write_text(beta_p, '{"schema_version": 1, "tag": "v1"}')

	var fp1: String = DataBinCache.fingerprint_res_data(dir)
	var cpath1: String = DataBinCache.registry_cache_path(fp1)
	_tmp_cache_files.append(cpath1)

	var reg1 := DataRegistry.new()
	assert_true(reg1.load_dir(dir), "initial load succeeds")
	assert_eq(reg1.get_file("alpha")["val"], 100.0, "initial alpha val")
	assert_true(FileAccess.file_exists(cpath1), "initial cache written")

	# Modify alpha.json within the SAME second with the EXACT same byte length!
	_write_text(alpha_p, '{"schema_version": 1, "val": 200}')
	var fp2: String = DataBinCache.fingerprint_res_data(dir)
	var cpath2: String = DataBinCache.registry_cache_path(fp2)
	_tmp_cache_files.append(cpath2)
	assert_true(fp2 != fp1, "same-second same-size edit changes fingerprint immediately")

	var reg2 := DataRegistry.new()
	assert_true(reg2.load_dir(dir), "post-edit load succeeds")
	assert_eq(reg2.get_file("alpha")["val"], 200.0, "post-edit value reflects new JSON immediately")

	# Add a new JSON file
	var gamma_p: String = dir.path_join("gamma.json")
	_write_text(gamma_p, '{"schema_version": 1, "added": true}')
	var fp3: String = DataBinCache.fingerprint_res_data(dir)
	_tmp_cache_files.append(DataBinCache.registry_cache_path(fp3))
	assert_true(fp3 != fp2, "adding file changes fingerprint")
	var reg3 := DataRegistry.new()
	assert_true(reg3.load_dir(dir), "post-add load succeeds")
	assert_true(reg3.has_file("gamma"), "new file loaded")

	# Remove a JSON file
	DirAccess.remove_absolute(beta_p)
	var fp4: String = DataBinCache.fingerprint_res_data(dir)
	_tmp_cache_files.append(DataBinCache.registry_cache_path(fp4))
	assert_true(fp4 != fp3, "removing file changes fingerprint")
	var reg4 := DataRegistry.new()
	assert_true(reg4.load_dir(dir), "post-remove load succeeds")
	assert_false(reg4.has_file("beta"), "removed file no longer present")


func test_data_registry_cache_handles_corrupt_cache_files_cleanly() -> void:
	OS.set_environment("TTD_DISABLE_DATA_CACHE", "")
	var dir: String = _make_tmp_dir("corrupt")
	_write_text(dir.path_join("good.json"), '{"schema_version": 1, "k": "clean", "n": 42}')
	var fp: String = DataBinCache.fingerprint_res_data(dir)
	var cpath: String = DataBinCache.registry_cache_path(fp)
	_tmp_cache_files.append(cpath)

	# Prime a valid cache file
	var reg0 := DataRegistry.new()
	assert_true(reg0.load_dir(dir), "prime load succeeds")
	assert_true(FileAccess.file_exists(cpath), "valid cache exists")

	# Case 1: Garbage bytes
	_write_text(cpath, "THIS_IS_CORRUPT_GARBAGE_NOT_A_CACHE_FILE_1234567890")
	var reg1 := DataRegistry.new()
	assert_true(reg1.load_dir(dir), "falls back cleanly on garbage cache")
	assert_true(reg1.errors.is_empty(), "no errors after garbage fallback")
	assert_eq(reg1.get_file("good")["k"], "clean", "exact JSON data loaded on garbage fallback")
	assert_eq(reg1.get_file("good")["n"], 42.0, "exact JSON number loaded on garbage fallback")

	# Case 2: Truncated file (< HEADER_SIZE)
	var rf := FileAccess.open(cpath, FileAccess.READ)
	var valid_bytes: PackedByteArray = rf.get_buffer(rf.get_length())
	rf.close()
	var wf2 := FileAccess.open(cpath, FileAccess.WRITE)
	wf2.store_buffer(valid_bytes.slice(0, 12))
	wf2.close()
	var reg2 := DataRegistry.new()
	assert_true(reg2.load_dir(dir), "falls back cleanly on truncated cache")
	assert_eq(reg2.get_file("good")["k"], "clean", "exact JSON data after truncated fallback")

	# Case 3: Valid magic with absurd raw_size (OOM guard)
	var evil := valid_bytes.duplicate()
	evil.encode_u32(12, 0x7FFFFFFF)
	var wf3 := FileAccess.open(cpath, FileAccess.WRITE)
	wf3.store_buffer(evil)
	wf3.close()
	var reg3 := DataRegistry.new()
	assert_true(reg3.load_dir(dir), "falls back cleanly on absurd raw_size header")
	assert_eq(reg3.get_file("good")["k"], "clean", "exact JSON data after raw_size guard")

	# Case 4: Single bit-flip inside compressed payload (SHA-256 checksum guard)
	var flipped := valid_bytes.duplicate()
	var last_idx: int = flipped.size() - 1
	flipped[last_idx] = flipped[last_idx] ^ 0xFF
	var wf4 := FileAccess.open(cpath, FileAccess.WRITE)
	wf4.store_buffer(flipped)
	wf4.close()
	var reg4 := DataRegistry.new()
	assert_true(reg4.load_dir(dir), "falls back cleanly on bit-flipped compressed payload")
	assert_eq(reg4.get_file("good")["k"], "clean", "exact JSON data after checksum failure")

	# Verify cache was repaired and is now readable directly
	var repaired: Variant = DataBinCache.try_load_registry(fp)
	assert_true(repaired is Dictionary and (repaired as Dictionary).has("good"), "corrupt cache repaired on fallback")


func test_loc_po_translation_cache_hits_and_invalidates() -> void:
	OS.set_environment("TTD_DISABLE_DATA_CACHE", "")
	DataBinCache.clear_translation_cache()
	var en_po := "res://assets/l10n/ui/en.po"
	var t0: int = Time.get_ticks_usec()
	var tr1: Translation = DataBinCache.load_translation_cached(en_po, "en")
	var cold_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	assert_true(tr1 != null, "en.po loaded")

	var t1: int = Time.get_ticks_usec()
	var tr2: Translation = DataBinCache.load_translation_cached(en_po, "en")
	var hit_ms: float = float(Time.get_ticks_usec() - t1) / 1000.0
	assert_true(tr1 == tr2, "second load returns cached Translation instance")
	print(
		"[CACHE_BENCH] Loc en.po: cold=%.2fms cached_hit=%.3fms speedup=%.1fx"
		% [cold_ms, hit_ms, cold_ms / maxf(0.001, hit_ms)]
	)

	# Verify immediate invalidation when a temp .po file is modified in-place
	var dir: String = _make_tmp_dir("po_inval")
	var po_path: String = dir.path_join("en.po")
	_write_text(po_path, 'msgid ""\nmsgstr ""\n"Language: en\\n"\n\nmsgid "ui.test.k"\nmsgstr "First"\n')
	var loc1 := Loc.new({"enabled_locales": ["en"]}, TranslationDomain.new(), dir, "")
	assert_eq(loc1.t("ui.test.k"), "First", "initial temp .po value")

	_write_text(po_path, 'msgid ""\nmsgstr ""\n"Language: en\\n"\n\nmsgid "ui.test.k"\nmsgstr "Secnd"\n')
	var loc2 := Loc.new({"enabled_locales": ["en"]}, TranslationDomain.new(), dir, "")
	assert_eq(loc2.t("ui.test.k"), "Secnd", "same-second same-size .po edit invalidates cache immediately")


func test_travel_grid_and_world_cache_bin_roundtrip_and_speedup() -> void:
	OS.set_environment("TTD_DISABLE_DATA_CACHE", "")
	var gd: GameData = TestFixtures.game_data()

	# 1. TravelGrid binary disk cache cold vs cached
	var mem_key: String = WorldCacheBin.travel_grid_mem_key(gd)
	var tg_fp: String = WorldCacheBin.travel_grid_fingerprint(gd, mem_key)
	assert_true(not tg_fp.is_empty(), "TravelGrid fingerprint non-empty")
	var tg_cpath: String = WorldCacheBin.travel_grid_cache_path(tg_fp)
	if FileAccess.file_exists(tg_cpath):
		DirAccess.remove_absolute(tg_cpath)

	var tg_cold := TravelGrid.new()
	var t_tg0: int = Time.get_ticks_usec()
	tg_cold.build(gd, mem_key)
	var tg_cold_ms: float = float(Time.get_ticks_usec() - t_tg0) / 1000.0
	assert_true(tg_cold.errors.is_empty(), "cold TravelGrid build succeeds")
	assert_true(FileAccess.file_exists(tg_cpath), "TravelGrid cache file written")

	var tg_hit := TravelGrid.new()
	var t_tg1: int = Time.get_ticks_usec()
	tg_hit.build(gd, mem_key)
	var tg_hit_ms: float = float(Time.get_ticks_usec() - t_tg1) / 1000.0
	assert_true(tg_hit.errors.is_empty(), "cached TravelGrid build succeeds")

	assert_eq(tg_hit.width, tg_cold.width, "TravelGrid width identical")
	assert_eq(tg_hit.height, tg_cold.height, "TravelGrid height identical")
	assert_eq(tg_hit.min_tile_unit(), tg_cold.min_tile_unit(), "TravelGrid min_tile_unit identical")
	assert_eq(tg_hit.region_stats(1), tg_cold.region_stats(1), "TravelGrid region_stats(1) identical")

	var places: Array = gd.file(ContinentData.DATA_FILE).get("places", [])
	assert_true(places.size() >= 2, "continent has at least 2 places")
	var t_a := Vector2i(int(places[0].tile[0]), int(places[0].tile[1]))
	var t_b := Vector2i(int(places[1].tile[0]), int(places[1].tile[1]))
	for sample_t in [t_a, t_b, Vector2i(0, 0), Vector2i(200, 150), Vector2i(-1, -1)]:
		assert_eq(tg_hit.passable(sample_t), tg_cold.passable(sample_t), "passable matches at %s" % str(sample_t))
		assert_eq(tg_hit.biome_at(sample_t), tg_cold.biome_at(sample_t), "biome_at matches at %s" % str(sample_t))
		assert_eq(tg_hit.region_at(sample_t), tg_cold.region_at(sample_t), "region_at matches at %s" % str(sample_t))
	assert_eq(
		tg_hit.ground_step_distance(t_a, t_b),
		tg_cold.ground_step_distance(t_a, t_b),
		"ground_step_distance identical"
	)
	var trip_cold: Dictionary = tg_cold.trip(t_a, t_b, "ground", 1.0)
	var trip_hit: Dictionary = tg_hit.trip(t_a, t_b, "ground", 1.0)
	assert_eq(trip_hit.get("tiles", []), trip_cold.get("tiles", []), "trip tiles identical")
	assert_true(
		is_equal_approx(float(trip_hit.get("seasons", 0.0)), float(trip_cold.get("seasons", 0.0))),
		"trip seasons identical"
	)
	print(
		"[CACHE_BENCH] TravelGrid: cold=%.1fms cached_hit=%.1fms speedup=%.2fx"
		% [tg_cold_ms, tg_hit_ms, tg_cold_ms / maxf(0.1, tg_hit_ms)]
	)

	# 2. Cross-process WorldCacheBin roundtrip & speedup (small_game_data)
	var sgd: GameData = TestFixtures.small_game_data(false)
	var cfg_sig: String = "small:0|0|0|30"
	var w_fp: String = WorldCacheBin.world_snap_fingerprint(4242, cfg_sig)
	assert_true(not w_fp.is_empty(), "world_snap fingerprint non-empty")
	var w_cpath: String = WorldCacheBin.world_snap_cache_path(w_fp)
	if FileAccess.file_exists(w_cpath):
		DirAccess.remove_absolute(w_cpath)

	var t_w0: int = Time.get_ticks_usec()
	var snap_cold: Dictionary = WorldCacheBin.load_or_build_world_snap(4242, sgd, TestFixtures.tree(), cfg_sig)
	var w_cold_ms: float = float(Time.get_ticks_usec() - t_w0) / 1000.0
	assert_true(FileAccess.file_exists(w_cpath), "world_snap binary cache written")

	var t_w1: int = Time.get_ticks_usec()
	var snap_hit: Dictionary = WorldCacheBin.load_or_build_world_snap(4242, sgd, TestFixtures.tree(), cfg_sig)
	var w_hit_ms: float = float(Time.get_ticks_usec() - t_w1) / 1000.0

	assert_true(_deep_exact_eq(snap_cold["next_id"], snap_hit["next_id"]), "world next_id identical")
	var cold_tables: Dictionary = snap_cold["tables"]
	var hit_tables: Dictionary = snap_hit["tables"]
	assert_eq(hit_tables.size(), cold_tables.size(), "world table count identical")
	for tbl in cold_tables:
		assert_eq(
			(hit_tables[tbl] as Dictionary).size(),
			(cold_tables[tbl] as Dictionary).size(),
			"world table '%s' record count identical" % str(tbl)
		)
	var restored: WorldDB = WorldDB.from_dict(snap_hit, true, true)
	assert_true(restored != null and restored.all("places").size() > 0, "WorldDB restores cleanly from cached snap")
	print(
		"[CACHE_BENCH] WorldCacheBin(small): cold=%.1fms cached_hit=%.1fms speedup=%.2fx"
		% [w_cold_ms, w_hit_ms, w_cold_ms / maxf(0.1, w_hit_ms)]
	)


func test_world_cache_bin_watched_paths_exist_and_cover_all_required_scripts() -> void:
	assert_true(WorldCacheBin.TRAVEL_GRID_VERSION >= 2, "TRAVEL_GRID_VERSION bumped to ignore stale v1 caches")
	assert_true(WorldCacheBin.WORLD_SNAP_VERSION >= 2, "WORLD_SNAP_VERSION bumped to ignore stale v1 caches")

	var world_paths: Array[String] = WorldCacheBin.world_code_watched_paths()
	assert_true(world_paths.size() > 100, "recursive src scan discovered gameplay and core scripts")
	var sorted_copy: Array[String] = world_paths.duplicate()
	sorted_copy.sort()
	assert_eq(world_paths, sorted_copy, "world_code_watched_paths() is deterministically sorted")
	var seen: Dictionary = {}
	for p in world_paths:
		assert_false(seen.has(p), "world_code_watched_paths() has no duplicate: %s" % p)
		seen[p] = true
		assert_true(FileAccess.file_exists(p), "world watched path exists on disk: %s" % p)
		assert_false(p.begins_with("res://tests/"), "world_code_watched_paths() excludes res://tests/: %s" % p)

	var tg_paths: Array[String] = WorldCacheBin.travel_grid_watched_paths()
	assert_true(not tg_paths.is_empty(), "travel_grid_watched_paths() non-empty")
	for p in tg_paths:
		assert_true(FileAccess.file_exists(p), "travel_grid watched path exists on disk: %s" % p)

	var required_world_paths: Array[String] = [
		"res://src/gameplay/relationships/families.gd",
		"res://src/gameplay/sects/sect_economy.gd",
		"res://src/gameplay/world/npc_arc_engine.gd",
		"res://src/gameplay/items/item_factory.gd",
		"res://src/gameplay/world/world_generator.gd",
		"res://src/gameplay/world/world_cache_bin.gd",
		"res://assets/data/world_generation.json",
		"res://assets/map/continent_11_grid.bin",
		"res://assets/map/continent_11_qi.bin",
		"res://assets/map/continent_11_province_ids.bin",
	]
	for req_p in required_world_paths:
		assert_true(world_paths.has(req_p), "world_code_version_sig() watches %s" % req_p)
	assert_false(
		world_paths.has("res://tests/framework/test_fixtures.gd"),
		"world_code_version_sig() excludes stripped test_fixtures.gd"
	)

	# Old typo paths must be gone.
	assert_false(world_paths.has("res://src/gameplay/world/families.gd"), "typo path world/families.gd removed")
	assert_false(world_paths.has("res://src/gameplay/economy/sect_economy.gd"), "typo path economy/sect_economy.gd removed")

	for req_tg_p in [
		"res://src/gameplay/world/world_cache_bin.gd",
		"res://src/gameplay/world/continent_grid.gd",
		"res://src/gameplay/world/continent_data.gd",
		"res://src/gameplay/world/travel_grid.gd",
	]:
		assert_true(tg_paths.has(req_tg_p), "travel_grid_fingerprint() watches %s" % req_tg_p)

	# Verify world_code_version_sig() actually hashes the full watched list + platform native libs.
	var t0: int = int(Time.get_unix_time_from_system())
	var t_sig0: int = Time.get_ticks_usec()
	var actual_sig: String = WorldCacheBin.world_code_version_sig()
	var sig_ms: float = float(Time.get_ticks_usec() - t_sig0) / 1000.0
	var t1: int = int(Time.get_unix_time_from_system())
	assert_eq(actual_sig.length(), 24, "world_code_version_sig() returns 24-char hash prefix")
	var expected_t0: String = _expected_world_code_sig(world_paths, WorldCacheBin.platform_world_core_paths(), t0)
	var expected_t1: String = _expected_world_code_sig(world_paths, WorldCacheBin.platform_world_core_paths(), t1)
	assert_true(
		actual_sig == expected_t0 or actual_sig == expected_t1,
		"world_code_version_sig() matches SHA-256 over all watched paths (incl. families/sect_economy/npc_arc_engine/item_factory)"
	)
	print("[CACHE_BENCH] world_code_version_sig(%d paths): %.2fms" % [world_paths.size(), sig_ms])

	# Verify world_snap_fingerprint() includes res://tests/framework/test_fixtures.gd.
	OS.set_environment("TTD_DISABLE_DATA_CACHE", "")
	var data_fp: String = DataBinCache.fingerprint_res_data("res://assets/data")
	var snap_t0: int = int(Time.get_unix_time_from_system())
	var actual_snap_fp: String = WorldCacheBin.world_snap_fingerprint(4242, "small:0|0|0|30")
	var snap_t1: int = int(Time.get_unix_time_from_system())
	var exp_snap_t0: String = (
		"%s|%d|%s|%s|%s"
		% [
			data_fp,
			4242,
			"small:0|0|0|30",
			_expected_world_code_sig(world_paths, WorldCacheBin.platform_world_core_paths(), snap_t0),
			DataBinCache.file_fingerprint("res://tests/framework/test_fixtures.gd", snap_t0),
		]
	).sha256_text().substr(0, 24)
	var exp_snap_t1: String = (
		"%s|%d|%s|%s|%s"
		% [
			data_fp,
			4242,
			"small:0|0|0|30",
			_expected_world_code_sig(world_paths, WorldCacheBin.platform_world_core_paths(), snap_t1),
			DataBinCache.file_fingerprint("res://tests/framework/test_fixtures.gd", snap_t1),
		]
	).sha256_text().substr(0, 24)
	assert_true(
		actual_snap_fp == exp_snap_t0 or actual_snap_fp == exp_snap_t1,
		"world_snap_fingerprint() hashes code_sig plus res://tests/framework/test_fixtures.gd"
	)

	# Verify travel_grid_fingerprint() actually hashes travel_grid_watched_paths().
	var gd: GameData = TestFixtures.game_data()
	var mem_key: String = WorldCacheBin.travel_grid_mem_key(gd)
	var tg0: int = int(Time.get_unix_time_from_system())
	var actual_tg_fp: String = WorldCacheBin.travel_grid_fingerprint(gd, mem_key)
	var tg1: int = int(Time.get_unix_time_from_system())
	var exp_tg0: String = _expected_travel_grid_fp(gd, mem_key, tg_paths, tg0)
	var exp_tg1: String = _expected_travel_grid_fp(gd, mem_key, tg_paths, tg1)
	assert_true(
		actual_tg_fp == exp_tg0 or actual_tg_fp == exp_tg1,
		"travel_grid_fingerprint() matches SHA-256 over all travel_grid_watched_paths()"
	)

	# Verify stale v1 binary cache files are rejected by the bumped schema versions.
	var tmp_dir: String = _make_tmp_dir("stale_v1")
	var stale_tg: String = tmp_dir.path_join("travel_grid_old.bin")
	assert_true(DataBinCache.write_zstd_var(stale_tg, {"w": 1, "h": 1}, 1), "wrote synthetic v1 travel_grid cache")
	assert_true(
		DataBinCache.read_zstd_var(stale_tg, WorldCacheBin.TRAVEL_GRID_VERSION) == null,
		"stale v1 travel_grid cache rejected"
	)
	var stale_w: String = tmp_dir.path_join("test_world_old.bin")
	assert_true(DataBinCache.write_zstd_var(stale_w, {"tables": {}}, 1), "wrote synthetic v1 world_snap cache")
	assert_true(
		DataBinCache.read_zstd_var(stale_w, WorldCacheBin.WORLD_SNAP_VERSION) == null,
		"stale v1 world_snap cache rejected"
	)


static func _expected_world_code_sig(
	paths: Array[String],
	platform_paths: Array[String],
	now_sec: int
) -> String:
	var parts := PackedStringArray([
		"world_v%d" % WorldCacheBin.WORLD_SNAP_VERSION,
		DataBinCache.godot_version_sig(),
	])
	for p in paths:
		parts.append("%s=%s" % [p, DataBinCache.file_fingerprint(p, now_sec)])
	for p in platform_paths:
		parts.append("%s=%s" % [p, DataBinCache.file_fingerprint(p, now_sec)])
	return "\n".join(parts).sha256_text().substr(0, 24)


static func _expected_travel_grid_fp(
	gd: GameData,
	mem_key: String,
	tg_paths: Array[String],
	now_sec: int
) -> String:
	var cont: Dictionary = gd.file(ContinentData.DATA_FILE)
	var grid_file: String = str(cont.get("grid_file", ""))
	var qi_file: String = str(cont.get("qi_file", ""))
	var qi_fp: String = DataBinCache.file_fingerprint(qi_file, now_sec) if not qi_file.is_empty() else "none"
	var parts := PackedStringArray([
		"tg_v%d" % WorldCacheBin.TRAVEL_GRID_VERSION,
		DataBinCache.godot_version_sig(),
		mem_key,
		"grid=%s" % DataBinCache.file_fingerprint(grid_file, now_sec),
		"qi=%s" % qi_fp,
	])
	for p in tg_paths:
		parts.append("%s=%s" % [p, DataBinCache.file_fingerprint(p, now_sec)])
	return "\n".join(parts).sha256_text().substr(0, 24)


func test_world_cache_bin_gdc_fallback() -> void:
	var dir: String = _make_tmp_dir("gdc_fallback")
	var only_gdc: String = dir.path_join("only_compiled.gdc")
	var only_gd_missing: String = dir.path_join("only_compiled.gd")
	var both_gd: String = dir.path_join("both_present.gd")
	var both_gdc: String = dir.path_join("both_present.gdc")
	var ignored_txt: String = dir.path_join("notes.txt")
	_write_text(only_gdc, "GDC_BYTECODE_V1")
	_write_text(both_gd, "extends RefCounted\n")
	_write_text(both_gdc, "GDC_BOTH_V1")
	_write_text(ignored_txt, "ignore me")

	var now_sec: int = int(Time.get_unix_time_from_system())
	var expected_fp: String = DataBinCache.file_fingerprint(only_gdc, now_sec)
	var actual_fp: String = WorldCacheBin._require_watched_file_fp(only_gd_missing, now_sec, "gdc_fallback_test")
	assert_eq(actual_fp, expected_fp, "missing .gd falls back to .gdc fingerprint without push_error")
	assert_true(actual_fp != "missing", "fallback fingerprint is not 'missing'")

	# Same-second, same-size edit to .gdc immediately updates the fallback fingerprint.
	_write_text(only_gdc, "GDC_BYTECODE_V2")
	var updated_fp: String = WorldCacheBin._require_watched_file_fp(only_gd_missing, now_sec, "gdc_fallback_test")
	assert_true(updated_fp != actual_fp, "same-second .gdc edit changes fallback fingerprint")

	# Recursive collector accepts .gd or .gdc, skips duplicate .gdc when .gd exists, and ignores other files.
	var seen: Dictionary = {}
	var collected: Array[String] = []
	WorldCacheBin._collect_gd_files_recursive(dir, seen, collected)
	collected.sort()
	var expected_list: Array[String] = [both_gd, only_gdc]
	expected_list.sort()
	assert_eq(collected, expected_list, "recursive collector returns deduped .gd and fallback .gdc only")


func _wb_with_hist(gd: GameData, tree: DaoDoTree) -> WorldBuilder:
	var wb := WorldBuilder.new(gd, tree)
	wb._cd = ContinentData.from_game_data(gd)
	wb._hist = gd.file(WorldBuilder.HISTORY_FILE)
	return wb


func test_world_builder_cache_bit_exact_parity_across_seeds() -> void:
	assert_true(
		WorldBuilderCache.PREFIX_CACHE_VERSION >= 2,
		"PREFIX_CACHE_VERSION bumped to ignore stale v1 prefix caches"
	)
	var tmp_dir: String = _make_tmp_dir("stale_wb_v1")
	var stale_wb: String = tmp_dir.path_join("cast_builds_prebaked_old.bin")
	assert_true(DataBinCache.write_zstd_var(stale_wb, {"db_snap": {}}, 1), "wrote synthetic v1 prefix cache")
	assert_true(
		DataBinCache.read_zstd_var(stale_wb, WorldBuilderCache.PREFIX_CACHE_VERSION) == null,
		"stale v1 prefix cache rejected"
	)

	var gd: GameData = TestFixtures.game_data()
	var tree: DaoDoTree = TestFixtures.tree()
	OS.set_environment("TTD_DISABLE_DATA_CACHE", "")
	var probe_wb: WorldBuilder = _wb_with_hist(gd, tree)
	var fp: String = WorldBuilderCache.prefix_fingerprint(gd, probe_wb)
	assert_eq(fp.length(), 24, "canonical frozen GameData produces 24-char prefix fingerprint")
	var cpath: String = WorldBuilderCache.cache_path(fp)
	if FileAccess.file_exists(cpath):
		DirAccess.remove_absolute(cpath)

	for seed_v in [101, 999]:
		var seed_str: String = str(seed_v)

		OS.set_environment("TTD_DISABLE_DATA_CACHE", "1")
		var r_unc := RandomNumberGenerator.new()
		r_unc.seed = seed_v
		var wb_unc := WorldBuilder.new(gd, tree)
		var db_unc: WorldDB = wb_unc.generate(r_unc, seed_str)
		assert_true(wb_unc.errors.is_empty(), "uncached build errors empty for seed %d" % seed_v)
		var snap_unc: Dictionary = db_unc.to_dict(true)

		OS.set_environment("TTD_DISABLE_DATA_CACHE", "")
		if seed_v == 101:
			assert_false(FileAccess.file_exists(cpath), "disabled pass did not write prefix cache")
		var r_cold := RandomNumberGenerator.new()
		r_cold.seed = seed_v
		var wb_cold := WorldBuilder.new(gd, tree)
		var db_cold: WorldDB = wb_cold.generate(r_cold, seed_str)
		assert_true(wb_cold.errors.is_empty(), "cold/first cached build errors empty for seed %d" % seed_v)
		assert_true(FileAccess.file_exists(cpath), "prefix cache exists on disk after build for seed %d" % seed_v)
		var snap_cold: Dictionary = db_cold.to_dict(true)

		var r_warm := RandomNumberGenerator.new()
		r_warm.seed = seed_v
		var wb_warm := WorldBuilder.new(gd, tree)
		var db_warm: WorldDB = wb_warm.generate(r_warm, seed_str)
		assert_true(wb_warm.errors.is_empty(), "warm cached build errors empty for seed %d" % seed_v)
		var snap_warm: Dictionary = db_warm.to_dict(true)

		assert_true(
			_deep_exact_eq(snap_unc, snap_cold),
			"cold prefix cache matches uncached WorldDB.to_dict(true) bit-exactly for seed %d" % seed_v
		)
		assert_true(
			_deep_exact_eq(snap_unc, snap_warm),
			"warm prefix cache matches uncached WorldDB.to_dict(true) bit-exactly for seed %d" % seed_v
		)


func test_world_builder_cache_bypasses_non_canonical_and_same_count_overrides() -> void:
	OS.set_environment("TTD_DISABLE_DATA_CACHE", "")
	var canon_gd: GameData = TestFixtures.game_data()
	var tree: DaoDoTree = TestFixtures.tree()
	assert_true(
		canon_gd.registry.is_canonical_disk_dir("res://assets/data"),
		"TestFixtures.game_data() keeps canonical disk provenance"
	)

	# Prime canonical cache and snapshot its exact file bytes hash.
	var fp: String = WorldBuilderCache.prefix_fingerprint(canon_gd, _wb_with_hist(canon_gd, tree))
	assert_eq(fp.length(), 24, "canonical prefix fingerprint non-empty")
	var cpath: String = WorldBuilderCache.cache_path(fp)
	var r_prime := RandomNumberGenerator.new()
	r_prime.seed = 101
	var wb_prime := WorldBuilder.new(canon_gd, tree)
	var db_prime: WorldDB = wb_prime.generate(r_prime, "101")
	assert_true(wb_prime.errors.is_empty(), "canonical prime build clean")
	assert_true(FileAccess.file_exists(cpath), "canonical prefix cache present on disk")
	var cache_sha_before: String = FileAccess.get_sha256(cpath)
	var canon_pid: String = str(wb_prime.person_ids.get("cat_luu_quang", ""))
	assert_true(canon_pid != "", "cat_luu_quang present in canonical world")
	var canon_rec: Dictionary = db_prime.get_record("people", canon_pid)
	var canon_stage: int = int(canon_rec.get("stage", -1))

	# Same-count in-memory override on cat_luu_quang (no array size changes anywhere).
	var peak_stage: int = canon_gd.stage_count(canon_gd.realm_index("ket_dan")) - 1
	var wh_patch: Dictionary = canon_gd.file(WorldBuilder.HISTORY_FILE).duplicate(true)
	var orig_people_cnt: int = (wh_patch["people"] as Array).size()
	var orig_cb_cnt: int = (wh_patch["cast_builds"] as Dictionary).size()
	var patched_found: bool = false
	for i in (wh_patch["people"] as Array).size():
		var row: Dictionary = wh_patch["people"][i] as Dictionary
		if str(row.get("key", "")) == "cat_luu_quang":
			row["stage"] = peak_stage
			row["fates"] = {"2": "will"}
			patched_found = true
			break
	assert_true(patched_found, "found cat_luu_quang in world_history.people")
	(wh_patch["cast_builds"]["cat_luu_quang"] as Dictionary)["stage"] = peak_stage
	assert_eq((wh_patch["people"] as Array).size(), orig_people_cnt, "people count unchanged")
	assert_eq((wh_patch["cast_builds"] as Dictionary).size(), orig_cb_cnt, "cast_builds count unchanged")

	var ov_gd: GameData = TestFixtures.mutable_game_data({WorldBuilder.HISTORY_FILE: wh_patch}, canon_gd)
	assert_false(
		ov_gd.registry.is_canonical_disk_dir("res://assets/data"),
		"from_files()/mutable_game_data() registry is non-canonical"
	)
	assert_eq(
		WorldBuilderCache.prefix_fingerprint(ov_gd, _wb_with_hist(ov_gd, tree)),
		"",
		"same-count mutable_game_data override bypasses prefix cache (unfrozen)"
	)
	ov_gd.freeze()
	assert_eq(
		WorldBuilderCache.prefix_fingerprint(ov_gd, _wb_with_hist(ov_gd, tree)),
		"",
		"same-count mutable_game_data override bypasses prefix cache (even after freeze)"
	)

	var r_ov := RandomNumberGenerator.new()
	r_ov.seed = 101
	var wb_ov := WorldBuilder.new(ov_gd, tree)
	var db_ov: WorldDB = wb_ov.generate(r_ov, "101")
	assert_true(wb_ov.errors.is_empty(), "overridden WorldBuilder build clean")
	var ov_pid: String = str(wb_ov.person_ids.get("cat_luu_quang", ""))
	var ov_rec: Dictionary = db_ov.get_record("people", ov_pid)
	assert_eq(int(ov_rec.get("stage", -1)), peak_stage, "overridden cat_luu_quang stage preserved")
	assert_eq(ov_rec.get("fates", {}), {"2": "will"}, "overridden cat_luu_quang fates preserved")
	assert_eq(
		ov_rec.get("bt_fate", {}),
		{"realm": 2, "ok": true, "authored": true},
		"overridden cat_luu_quang authored bt_fate preserved"
	)

	# Unfrozen disk-loaded GameData, set_file() mutation, and custom DaoDoTree all bypass cache.
	var unfrozen_gd: GameData = GameData.load_from("res://assets/data")
	assert_true(
		unfrozen_gd.registry.is_canonical_disk_dir("res://assets/data"),
		"fresh disk load reports canonical dir provenance"
	)
	assert_eq(
		WorldBuilderCache.prefix_fingerprint(unfrozen_gd, _wb_with_hist(unfrozen_gd, tree)),
		"",
		"unfrozen disk-loaded GameData bypasses prefix cache to guard in-place mutation"
	)
	unfrozen_gd.registry.set_file("synthetic_marker", {"schema_version": 1})
	assert_false(
		unfrozen_gd.registry.is_canonical_disk_dir("res://assets/data"),
		"set_file() clears canonical disk provenance"
	)
	unfrozen_gd.freeze()
	assert_eq(
		WorldBuilderCache.prefix_fingerprint(unfrozen_gd, _wb_with_hist(unfrozen_gd, DaoDoTree.load_map(unfrozen_gd))),
		"",
		"set_file()-mutated GameData bypasses prefix cache even after freeze"
	)
	assert_eq(
		WorldBuilderCache.prefix_fingerprint(canon_gd, _wb_with_hist(canon_gd, DaoDoTree.new())),
		"",
		"non-default injected DaoDoTree bypasses prefix cache"
	)

	# Canonical cache file on disk must be untouched and subsequent canonical build un-poisoned.
	assert_eq(FileAccess.get_sha256(cpath), cache_sha_before, "canonical disk cache file bytes untouched")
	var r_after := RandomNumberGenerator.new()
	r_after.seed = 101
	var wb_after := WorldBuilder.new(canon_gd, tree)
	var db_after: WorldDB = wb_after.generate(r_after, "101")
	assert_true(wb_after.errors.is_empty(), "post-override canonical build clean")
	var after_rec: Dictionary = db_after.get_record("people", str(wb_after.person_ids.get("cat_luu_quang", "")))
	assert_eq(int(after_rec.get("stage", -1)), canon_stage, "canonical cat_luu_quang stage not poisoned")
	assert_false(after_rec.has("fates"), "canonical cat_luu_quang fates not poisoned")


func test_world_builder_cache_bypasses_terminal_apply_override() -> void:
	OS.set_environment("TTD_DISABLE_DATA_CACHE", "")
	var canon_gd: GameData = TestFixtures.game_data()
	var tree: DaoDoTree = TestFixtures.tree()
	var fp: String = WorldBuilderCache.prefix_fingerprint(canon_gd, _wb_with_hist(canon_gd, tree))
	assert_eq(fp.length(), 24, "canonical prefix fingerprint non-empty")
	var cpath: String = WorldBuilderCache.cache_path(fp)
	var r_prime := RandomNumberGenerator.new()
	r_prime.seed = 101
	var wb_prime := WorldBuilder.new(canon_gd, tree)
	var db_prime: WorldDB = wb_prime.generate(r_prime, "101")
	assert_true(wb_prime.errors.is_empty(), "canonical prime build clean")
	assert_true(FileAccess.file_exists(cpath), "canonical prefix cache present on disk")
	var cache_sha_before: String = FileAccess.get_sha256(cpath)
	var canon_pid: String = str(wb_prime.person_ids.get("cat_luu_quang", ""))
	assert_true(canon_pid != "", "cat_luu_quang present in canonical world")
	var canon_stage: int = int(db_prime.get_record("people", canon_pid).get("stage", -1))

	var gd: GameData = GameData.load_from("res://assets/data")
	assert_true(
		gd.registry.is_canonical_disk_dir("res://assets/data"),
		"fresh disk load reports canonical dir provenance before apply_override"
	)
	var ov_err: String = _TerminalMain.apply_override(gd, "world_history.cast_builds.cat_luu_quang.stage=1", true)
	assert_eq(ov_err, "", "TerminalMain.apply_override succeeds for cast_builds stage")
	assert_false(
		gd.registry.is_canonical_disk_dir("res://assets/data"),
		"TerminalMain.apply_override clears canonical disk provenance"
	)
	gd.setup(gd.registry)
	gd.freeze()
	var ov_wb: WorldBuilder = _wb_with_hist(gd, DaoDoTree.load_map(gd))
	assert_eq(
		WorldBuilderCache.prefix_fingerprint(gd, ov_wb),
		"",
		"TerminalMain.apply_override-mutated GameData bypasses prefix cache after setup/freeze"
	)

	assert_eq(FileAccess.get_sha256(cpath), cache_sha_before, "canonical disk cache file bytes untouched")
	var r_after := RandomNumberGenerator.new()
	r_after.seed = 101
	var wb_after := WorldBuilder.new(canon_gd, tree)
	var db_after: WorldDB = wb_after.generate(r_after, "101")
	assert_true(wb_after.errors.is_empty(), "post-override canonical build clean")
	var after_rec: Dictionary = db_after.get_record("people", str(wb_after.person_ids.get("cat_luu_quang", "")))
	assert_eq(int(after_rec.get("stage", -1)), canon_stage, "canonical cat_luu_quang stage not poisoned")
