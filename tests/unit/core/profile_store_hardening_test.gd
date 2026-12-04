extends DaoTestSuite
## Story 001 (AC-1 & AC-2) unit tests:
## - AC-1: Foundation (`src/core/`) has zero upward Gameplay imports, `world_ticker_profiler.gd` lives
##   under `tools/perf/`, `AppBootstrap` keeps dynamic `load()` (never `preload`) for the profiler,
##   and `S7_mean_le_32` enforces the reconciled ADR-0014 `<= 32.0 ms` budget.
## - AC-2: `CodexStore` and `AchievementStore` pass explicit `MAX_READ_BYTES`, reject `{}` and
##   missing/non-integer `schema_version` payloads with quarantine + single-shot `take_notice()`,
##   and `AtomicFileStore.quarantine_corrupt()` bounds chunked copy fallback by `max_bytes`.

const _AtomicFileStore := preload("res://src/core/save/atomic_file_store.gd")
const _AppBootstrap := preload("res://src/app/bootstrap.gd")

var _tmp_dir: String = ""
var _seq: int = 0


class SpyReadHandle extends RefCounted:
	var data: PackedByteArray
	var pos: int = 0
	var max_chunk_requested: int = 0
	var get_as_text_called: bool = false
	var get_buffer_calls: int = 0
	var closed: bool = false


	func _init(bytes: PackedByteArray) -> void:
		data = bytes


	func get_length() -> int:
		return data.size()


	func get_as_text() -> String:
		get_as_text_called = true
		return data.get_string_from_utf8()


	func get_buffer(length: int) -> PackedByteArray:
		get_buffer_calls += 1
		if length > max_chunk_requested:
			max_chunk_requested = length
		if pos >= data.size() or length <= 0:
			return PackedByteArray()
		var end_i: int = mini(data.size(), pos + length)
		var out: PackedByteArray = data.slice(pos, end_i)
		pos = end_i
		return out


	func get_error() -> int:
		return OK


	func close() -> void:
		closed = true


class OversizedFakeOps extends _AtomicFileStore.DefaultFileOps:
	var fake_len: int = 0
	var fail_rename_to_bak: bool = false
	var fixed_unix_time: int = 1796500001
	var last_read_handle: SpyReadHandle = null
	var last_fake_handle: FakeLenReadHandle = null


	func open_read(abs_path: String) -> Variant:
		if fake_len > 0:
			last_fake_handle = FakeLenReadHandle.new(fake_len)
			return last_fake_handle
		var real := FileAccess.open(abs_path, FileAccess.READ)
		if real == null:
			return null
		var bytes: PackedByteArray = real.get_buffer(real.get_length())
		real.close()
		last_read_handle = SpyReadHandle.new(bytes)
		return last_read_handle


	func rename(abs_from: String, abs_to: String) -> int:
		if fail_rename_to_bak and abs_to.contains(".corrupt."):
			return ERR_FILE_CANT_WRITE
		return super.rename(abs_from, abs_to)


	func unix_time() -> int:
		return fixed_unix_time


class FakeLenReadHandle extends RefCounted:
	var fake_length: int = 0
	var get_as_text_called: bool = false
	var get_buffer_called: bool = false
	var close_called: bool = false


	func _init(p_len: int) -> void:
		fake_length = p_len


	func get_length() -> int:
		return fake_length


	func get_as_text() -> String:
		get_as_text_called = true
		return "{}"


	func get_buffer(_length: int) -> PackedByteArray:
		get_buffer_called = true
		return PackedByteArray()


	func get_error() -> int:
		return OK


	func close() -> void:
		close_called = true


func before_test() -> void:
	_seq += 1
	_tmp_dir = "user://profile_hardening_tmp_%d_%d" % [OS.get_process_id(), _seq]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_tmp_dir))


func after_test() -> void:
	if _tmp_dir != "":
		_remove_tree(ProjectSettings.globalize_path(_tmp_dir))
		_tmp_dir = ""


static func _remove_tree(abs_dir: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_dir):
		return
	for sub in DirAccess.get_directories_at(abs_dir):
		_remove_tree(abs_dir.path_join(sub))
	for f in DirAccess.get_files_at(abs_dir):
		DirAccess.remove_absolute(abs_dir.path_join(f))
	DirAccess.remove_absolute(abs_dir)


func _tmp_file(name: String) -> String:
	return _tmp_dir.path_join(name)


func _write_raw(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	assert_true(f != null, "open %s for write" % path)
	f.store_string(text)
	f.close()


static func _collect_gd_files(res_dir: String, out: Array[String]) -> void:
	var abs_dir: String = ProjectSettings.globalize_path(res_dir)
	for sub in DirAccess.get_directories_at(abs_dir):
		_collect_gd_files(res_dir.path_join(sub), out)
	for fname in DirAccess.get_files_at(abs_dir):
		if fname.ends_with(".gd"):
			out.append(res_dir.path_join(fname))


func test_ac1_foundation_layering_bootstrap_and_profiler_s7_budget() -> void:
	assert_false(FileAccess.file_exists("res://src/core/perf/world_ticker_profiler.gd"),
		"world_ticker_profiler.gd removed from Foundation src/core/perf/")
	assert_true(FileAccess.file_exists("res://tools/perf/world_ticker_profiler.gd"),
		"world_ticker_profiler.gd relocated to tools/perf/")

	var core_files: Array[String] = []
	_collect_gd_files("res://src/core", core_files)
	assert_true(core_files.size() > 0, "found Foundation .gd files under src/core/")
	var forbidden_tokens: PackedStringArray = [
		"res://src/gameplay",
		"res://src/ui",
		"WorldTicker",
		"WorldBuilder",
		"WorldDB",
		"GameData",
		"DaoDoTree",
		"BuildGenerator",
		"RatingService",
		"EventEngine",
		"ItemFactory",
		"GameSession",
	]
	for gd_path in core_files:
		var rf := FileAccess.open(gd_path, FileAccess.READ)
		assert_true(rf != null, "readable %s" % gd_path)
		var lines: PackedStringArray = rf.get_as_text().split("\n")
		rf.close()
		for raw_line in lines:
			var stripped: String = raw_line.strip_edges()
			if stripped.begins_with("#"):
				continue
			for tok in forbidden_tokens:
				assert_false(stripped.contains(tok),
					"Foundation file %s must not reference Gameplay/UI token '%s': %s" % [gd_path, tok, stripped])

	# AppBootstrap uses dynamic load() for the relocated profiler path and never preloads it or UI scenes
	assert_eq(_AppBootstrap.WORLD_PROFILER_SCRIPT, "res://tools/perf/world_ticker_profiler.gd",
		"AppBootstrap points to relocated profiler")
	assert_eq(_AppBootstrap.EXIT_NESTED_WORKER, 9, "EXIT_NESTED_WORKER remains 9")
	assert_eq(_AppBootstrap.resolve_action(PackedStringArray(["--rating-worker"]), ""), _AppBootstrap.ACTION_WORKER)
	assert_eq(_AppBootstrap.resolve_action(PackedStringArray(["--world-ticker-profile"]), ""), _AppBootstrap.ACTION_WORLD_PROFILE)
	assert_eq(_AppBootstrap.resolve_action(PackedStringArray(["--rating-worker", "--world-ticker-profile"]), ""),
		_AppBootstrap.ACTION_WORKER, "rating worker precedes world profile flag")
	assert_eq(_AppBootstrap.resolve_action(PackedStringArray([]), "1"), _AppBootstrap.ACTION_ABORT_NESTED)

	var bf := FileAccess.open("res://src/app/bootstrap.gd", FileAccess.READ)
	var bsrc: String = bf.get_as_text()
	bf.close()
	assert_false(bsrc.contains("preload(\"res://tools/perf/world_ticker_profiler.gd\")"),
		"bootstrap.gd never preloads world_ticker_profiler.gd")
	assert_false(bsrc.contains("preload(\"res://src/ui/"),
		"bootstrap.gd never preloads UI scenes")
	assert_true(bsrc.contains("load(WORLD_PROFILER_SCRIPT)"),
		"bootstrap.gd loads profiler dynamically via load()")

	var profiler_script: Script = load(_AppBootstrap.WORLD_PROFILER_SCRIPT) as Script
	assert_true(profiler_script != null, "relocated profiler script loads cleanly")
	var budgets_ok: Dictionary = profiler_script.call("_eval_budgets", {
		"TOTAL": {"mean": 140.0, "p99": 220.0},
		"S3_sects": {"mean": 5.0, "p99": 10.0},
		"S6_TOTAL": {"mean": 15.0, "p95": 30.0},
		"S6_provinces": {"mean": 3.0},
		"S7_TOTAL": {"mean": 32.0},
		"S8b_ties": {"p95": 5.0},
		"S9_traits": {"p50": 1.0, "p99": 3.0},
	})
	assert_false(budgets_ok.has("S7_mean_le_8"), "stale S7_mean_le_8 key removed")
	assert_true(bool(budgets_ok.get("S7_mean_le_32", false)), "S7_mean_le_32 passes at 32.0 ms")
	var budgets_over: Dictionary = profiler_script.call("_eval_budgets", {"S7_TOTAL": {"mean": 32.01}})
	assert_false(bool(budgets_over.get("S7_mean_le_32", true)), "S7_mean_le_32 fails above 32.0 ms")


func test_ac2_codex_and_achievement_reject_empty_and_missing_schema_version() -> void:
	var bad_payloads: Array[String] = [
		"{}",
		"{\"foo\":\"bar\"}",
		"{\"schema_version\":1.5}",
		"{\"schema_version\":\"1\"}",
		"{\"schema_version\":true}",
		"{\"schema_version\":0}",
	]

	var cpath: String = _tmp_file("codex_strict.json")
	var ops_c := OversizedFakeOps.new()
	ops_c.fixed_unix_time = 1796500100
	for i in bad_payloads.size():
		_write_raw(cpath, bad_payloads[i])
		var cs := CodexStore.new(cpath, ops_c)
		assert_eq(cs.total_entries(), 0, "CodexStore rejects invalid payload %d" % i)
		assert_eq(cs.lives.size(), 0, "CodexStore resets lives on payload %d" % i)
		assert_false(FileAccess.file_exists(cpath), "CodexStore moved corrupt payload %d" % i)
		assert_true(cs.backup_path.contains(".corrupt.1796500100"), "CodexStore quarantined payload %d" % i)
		assert_true(FileAccess.file_exists(cs.backup_path), "CodexStore backup exists for payload %d" % i)
		assert_true(cs.take_notice() != "", "CodexStore sets notice for payload %d" % i)
		assert_eq(cs.take_notice(), "", "CodexStore drains notice once for payload %d" % i)

	# Valid minimal v1 Codex payload loads cleanly
	var cvalid: String = _tmp_file("codex_valid_min.json")
	_write_raw(cvalid, "{\"schema_version\":1}")
	var cs_ok := CodexStore.new(cvalid)
	assert_eq(cs_ok.backup_path, "", "valid v1 Codex creates no backup")
	assert_eq(cs_ok.take_notice(), "", "valid v1 Codex creates no notice")

	var apath: String = _tmp_file("ach_strict.json")
	var ops_a := OversizedFakeOps.new()
	ops_a.fixed_unix_time = 1796500200
	for i in bad_payloads.size():
		_write_raw(apath, bad_payloads[i])
		var ast := AchievementStore.new(apath, ops_a)
		assert_eq(ast.earned.size(), 0, "AchievementStore rejects invalid payload %d" % i)
		assert_eq(ast.meta.get("hoa_than_root_tiers", []), [], "AchievementStore resets meta on payload %d" % i)
		assert_false(FileAccess.file_exists(apath), "AchievementStore moved corrupt payload %d" % i)
		assert_true(ast.backup_path.contains(".corrupt.1796500200"), "AchievementStore quarantined payload %d" % i)
		assert_true(FileAccess.file_exists(ast.backup_path), "AchievementStore backup exists for payload %d" % i)
		assert_true(ast.take_notice() != "", "AchievementStore sets notice for payload %d" % i)
		assert_eq(ast.take_notice(), "", "AchievementStore drains notice once for payload %d" % i)

	var avalid: String = _tmp_file("ach_valid_min.json")
	_write_raw(avalid, "{\"schema_version\":1}")
	var ast_ok := AchievementStore.new(avalid)
	assert_eq(ast_ok.backup_path, "", "valid v1 Achievements creates no backup")
	assert_eq(ast_ok.take_notice(), "", "valid v1 Achievements creates no notice")


func test_ac2_profile_stores_enforce_max_read_bytes_and_quarantine_oversized() -> void:
	assert_true(CodexStore.MAX_READ_BYTES > 0 and CodexStore.MAX_READ_BYTES <= 67108864,
		"CodexStore.MAX_READ_BYTES defined and bounded")
	assert_true(AchievementStore.MAX_READ_BYTES > 0 and AchievementStore.MAX_READ_BYTES <= 67108864,
		"AchievementStore.MAX_READ_BYTES defined and bounded")

	var cpath: String = _tmp_file("codex_oversized.json")
	_write_raw(cpath, "{\"schema_version\":1,\"books\":{},\"lives\":[]}")
	var ops_c := OversizedFakeOps.new()
	ops_c.fake_len = CodexStore.MAX_READ_BYTES + 1
	ops_c.fixed_unix_time = 1796500300
	var cs := CodexStore.new(cpath, ops_c)
	assert_eq(cs.total_entries(), 0, "oversized CodexStore resets empty")
	assert_true(ops_c.last_fake_handle != null and not ops_c.last_fake_handle.get_as_text_called and not ops_c.last_fake_handle.get_buffer_called and ops_c.last_fake_handle.close_called,
		"oversized CodexStore closes handle before get_as_text/get_buffer")
	assert_eq(cs.backup_path, cpath + ".corrupt.1796500300.bak", "oversized Codex quarantined via O(1) rename")
	assert_true(FileAccess.file_exists(cs.backup_path), "oversized Codex backup exists")
	assert_true(cs.take_notice() != "", "oversized Codex sets notice")
	assert_eq(cs.take_notice(), "", "oversized Codex notice drains once")

	var apath: String = _tmp_file("ach_oversized.json")
	_write_raw(apath, "{\"schema_version\":1,\"earned\":{}}")
	var ops_a := OversizedFakeOps.new()
	ops_a.fake_len = AchievementStore.MAX_READ_BYTES + 1
	ops_a.fixed_unix_time = 1796500400
	var ast := AchievementStore.new(apath, ops_a)
	assert_eq(ast.earned.size(), 0, "oversized AchievementStore resets empty")
	assert_true(ops_a.last_fake_handle != null and not ops_a.last_fake_handle.get_as_text_called and not ops_a.last_fake_handle.get_buffer_called and ops_a.last_fake_handle.close_called,
		"oversized AchievementStore closes handle before get_as_text/get_buffer")
	assert_eq(ast.backup_path, apath + ".corrupt.1796500400.bak", "oversized Achievement quarantined via O(1) rename")
	assert_true(FileAccess.file_exists(ast.backup_path), "oversized Achievement backup exists")
	assert_true(ast.take_notice() != "", "oversized Achievement sets notice")
	assert_eq(ast.take_notice(), "", "oversized Achievement notice drains once")


func test_ac2_atomic_file_store_quarantine_bounded_chunk_copy_and_cap() -> void:
	# 1. Fallback copy when rename fails: multi-chunk file within cap copies in <= QUARANTINE_CHUNK_BYTES chunks
	var chunked_path: String = _tmp_file("chunked_corrupt.json")
	var payload: String = "x".repeat(150000)
	_write_raw(chunked_path, payload)
	var ops_chunk := OversizedFakeOps.new()
	ops_chunk.fail_rename_to_bak = true
	ops_chunk.fixed_unix_time = 1796500500
	var bak_path: String = _AtomicFileStore.quarantine_corrupt(chunked_path, "", ops_chunk, 200000)
	assert_eq(bak_path, chunked_path + ".corrupt.1796500500.bak", "chunked fallback returns .corrupt.<ts>.bak")
	assert_false(FileAccess.file_exists(chunked_path), "original corrupt file removed after chunked copy")
	assert_true(FileAccess.file_exists(bak_path), "chunked backup file exists")
	assert_true(ops_chunk.last_read_handle != null, "spy read handle captured")
	assert_true(ops_chunk.last_read_handle.get_buffer_calls >= 3, "read in multiple bounded chunks")
	assert_true(ops_chunk.last_read_handle.max_chunk_requested <= _AtomicFileStore.QUARANTINE_CHUNK_BYTES,
		"never called unbounded get_buffer(get_length())")
	var rf := FileAccess.open(bak_path, FileAccess.READ)
	assert_eq(rf.get_as_text().length(), payload.length(), "chunked backup preserves exact byte length")
	rf.close()

	# 2. Fallback copy refuses oversized file (> max_bytes) cleanly without OOM or silent truncation
	var over_path: String = _tmp_file("too_big_fallback.json")
	_write_raw(over_path, "y".repeat(2048))
	var ops_over := OversizedFakeOps.new()
	ops_over.fail_rename_to_bak = true
	ops_over.fixed_unix_time = 1796500600
	var over_bak: String = _AtomicFileStore.quarantine_corrupt(over_path, "", ops_over, 1024)
	assert_eq(over_bak, "", "oversized fallback copy refuses cleanly")
	assert_true(FileAccess.file_exists(over_path), "original file preserved when fallback copy refuses")
	assert_false(FileAccess.file_exists(over_path + ".corrupt.1796500600.bak"), "no partial corrupt backup created")
	assert_false(FileAccess.file_exists(over_path + ".swap"), "quarantine never touches .swap")

	# 3. Directory path refusal
	var dir_path: String = _tmp_file("not_a_file_dir")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
	assert_eq(_AtomicFileStore.quarantine_corrupt(dir_path), "", "directory target refused cleanly")
	assert_true(DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(dir_path)), "directory left intact")
