extends DaoTestSuite
## Thành tựu: earned once, only in Thiên Định lives, kept by AchievementStore.
## Also covers ADR-0011 / achievements.md Rule 9 & F4 crash-safe `<dst>.swap` persistence,
## fault injection (AC-SL-04), orphan `.swap` recovery, `<dst>.corrupt.<ts>.bak` quarantine +
## collision + `take_notice()` (AC-SL-25a), directory-path guard, and Godot JSON float-int validation.

const _AtomicFileStore := preload("res://src/core/save/atomic_file_store.gd")

var _tmp_dir: String = ""
var _seq: int = 0


class AchFaultWriteHandle extends RefCounted:
	var inner: FileAccess
	var fail_store: bool = false
	var post_flush_err: int = OK
	var _err: int = OK


	func _init(f: FileAccess, p_fail_store: bool = false, p_post_flush_err: int = OK) -> void:
		inner = f
		fail_store = p_fail_store
		post_flush_err = p_post_flush_err


	func store_string(s: String) -> bool:
		if fail_store:
			_err = ERR_FILE_CANT_WRITE
			return false
		return inner.store_string(s)


	func flush() -> void:
		inner.flush()
		if post_flush_err != OK:
			_err = post_flush_err


	func get_error() -> int:
		return _err if _err != OK else inner.get_error()


	func close() -> void:
		inner.close()


class AchFaultOps extends _AtomicFileStore.DefaultFileOps:
	var fail_store_string: bool = false
	var post_flush_error: int = OK
	var fail_remove_swap: bool = false
	var fail_rename_dst_to_swap: bool = false
	var fail_rename_tmp_to_dst: bool = false
	var fail_rename_swap_to_dst: bool = false
	var fixed_unix_time: int = 0


	func open_write(abs_path: String) -> Variant:
		var real: FileAccess = FileAccess.open(abs_path, FileAccess.WRITE)
		if real == null:
			return null
		if (fail_store_string or post_flush_error != OK) and abs_path.ends_with(".tmp"):
			return AchFaultWriteHandle.new(real, fail_store_string, post_flush_error)
		return real


	func remove(abs_path: String) -> int:
		if fail_remove_swap and abs_path.ends_with(".swap"):
			return ERR_FILE_CANT_WRITE
		return super.remove(abs_path)


	func rename(abs_from: String, abs_to: String) -> int:
		if fail_rename_dst_to_swap and abs_to.ends_with(".swap"):
			return ERR_FILE_CANT_WRITE
		if fail_rename_tmp_to_dst and abs_from.ends_with(".tmp"):
			return ERR_FILE_CANT_WRITE
		if fail_rename_swap_to_dst and abs_from.ends_with(".swap"):
			return ERR_FILE_CANT_WRITE
		return super.rename(abs_from, abs_to)


	func unix_time() -> int:
		if fixed_unix_time > 0:
			return fixed_unix_time
		return super.unix_time()


func before_test() -> void:
	_seq += 1
	_tmp_dir = "user://ach_unit_tmp_%d_%d" % [OS.get_process_id(), _seq]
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


func _session(mode: String = "roll") -> GameSession:
	var spec: Dictionary = {"mode": "roll", "gender": "male", "origin": "tan_tu"} if mode == "roll" else {"mode": mode, "name": "Thành", "gender": "male", "origin": "tan_tu", "thien_phu": {}, "purities": {"hoa": 60}, "variants": []}
	var s := TestFixtures.cached_session(4242, spec)
	if s.player.name != "Thành":
		s.player.name = "Thành"
		s.sync_player()
	s.pending_event = {}
	return s


func _ids(list: Array) -> Array:
	return list.map(func(a): return str(a.id))


func test_reaching_truc_co_earns_it_once() -> void:
	var s := _session()
	var book := Achievements.new(s.gd, AchievementStore.new())
	assert_false(_ids(book.check(s)).has("truc_co"), "not yet")
	s.player.realm_index = 1
	assert_true(_ids(book.check(s)).has("truc_co"), "earned on reaching Trúc Cơ")
	assert_false(_ids(book.check(s)).has("truc_co"), "only once")
	assert_true(book.store.has("truc_co"), "stored")


func test_tu_dinh_lives_earn_nothing() -> void:
	var s := _session("custom")
	assert_eq(s.player.birth_mode, "tu_dinh", "custom birth is Tự Định")
	var book := Achievements.new(s.gd, AchievementStore.new())
	s.player.realm_index = 2
	assert_eq(book.check(s).size(), 0, "casual lives earn no achievements")


func test_conditions_with_origin_age_and_skill() -> void:
	var s := _session()
	var book := Achievements.new(s.gd, AchievementStore.new())
	assert_eq(book.categories().size(), 6, "6 canonical achievement categories")
	var by_id: Dictionary = {}
	for a in book.all():
		by_id[a.id] = a
	s.player.realm_index = 2
	assert_true(book.met(s, by_id.tan_tu_ket_dan.condition), "sectless Kết Đan earns tan_tu_ket_dan")
	s.player.sect_id = "sect_test"
	assert_false(book.met(s, by_id.tan_tu_ket_dan.condition), "sect member fails tan_tu_ket_dan")
	s.player.sect_id = ""
	if "ever_joined_sect" in s.player:
		s.player.set("ever_joined_sect", true)
	else:
		s.player.set_meta("ever_joined_sect", true)
	assert_false(book.met(s, by_id.tan_tu_ket_dan.condition), "former sect member (ever_joined_sect) fails tan_tu_ket_dan")
	var origin_cond: Dictionary = {"type": "realm", "realm": "ket_dan", "origin": "tan_tu"}
	assert_true(book.met(s, origin_cond), "legacy origin condition matches tán tu at Kết Đan")
	s.player.origin = "gia_toc"
	assert_false(book.met(s, origin_cond), "legacy origin condition rejects wrong origin")
	s.player.age = 60.0
	s.player.realm_index = 1
	assert_false(book.met(s, by_id.thieu_nien_truc_co.condition), "too old for the young Trúc Cơ")
	s.player.add_skill_xp("dan_dao", 99999.0, 100.0, 9)
	assert_true(book.met(s, by_id.dan_su.condition), "Đan Đạo 6+")


func test_achievement_store_atomic_round_trip_and_meta_normalization() -> void:
	var path: String = _tmp_file("nested/achievements.json")
	var store := AchievementStore.new(path)
	assert_eq(store.take_notice(), "", "missing file emits no notice")
	store.earn("truc_co", {"life": "Lâm", "year": 312, "age": 38})
	store.meta["hoa_than_root_tiers"] = [4, 2, 4, 1]
	assert_true(store.save(), "creates parent dir and saves atomically")
	assert_true(FileAccess.file_exists(path), "achievements.json exists")
	assert_false(FileAccess.file_exists(path + ".tmp"), ".tmp cleaned up")
	assert_false(FileAccess.file_exists(path + ".swap"), ".swap cleaned up")

	# Reload parses JSON numbers as floats (1.0, [4.0, 2.0, 4.0, 1.0]) -> accepted & normalized
	var reloaded := AchievementStore.new(path)
	assert_eq(reloaded.take_notice(), "", "valid reload has no notice")
	assert_true(reloaded.has("truc_co"), "truc_co persisted")
	var tiers: Array = reloaded.meta.get("hoa_than_root_tiers", [])
	assert_eq(tiers, [1, 2, 4], "hoa_than_root_tiers normalized to deduplicated sorted ints")

	# Pre-Phase-B1 file lacking "meta" loads cleanly
	var legacy_path: String = _tmp_file("legacy_ach.json")
	var wf := FileAccess.open(legacy_path, FileAccess.WRITE)
	wf.store_string("{\"schema_version\": 1, \"earned\": {\"truc_co\": {\"life\": \"A\", \"year\": 100}}}")
	wf.close()
	var legacy := AchievementStore.new(legacy_path)
	assert_true(legacy.has("truc_co"), "legacy earned preserved")
	assert_eq(legacy.meta.get("hoa_than_root_tiers", []), [], "missing meta defaults cleanly")
	assert_eq(legacy.take_notice(), "", "legacy load sets no notice")


func test_achievement_store_ac_sl_04_fault_injection_and_orphan_swap_recovery() -> void:
	var path: String = _tmp_file("ach_fault.json")
	var seed := AchievementStore.new(path)
	seed.earn("truc_co", {"life": "Lâm", "year": 312})
	assert_true(seed.save(), "seed v1 saved")
	var abs_dst: String = ProjectSettings.globalize_path(path)
	var abs_tmp: String = abs_dst + ".tmp"
	var abs_swap: String = abs_dst + ".swap"

	# Step 2: store_string false
	var ops2a := AchFaultOps.new()
	ops2a.fail_store_string = true
	var s2a := AchievementStore.new(path, ops2a)
	s2a.earn("ket_dan", {"life": "Lâm", "year": 400})
	assert_false(s2a.save(), "Step 2a store_string false fails")
	assert_false(FileAccess.file_exists(abs_tmp), "Step 2a deletes .tmp")
	assert_false(AchievementStore.new(path).has("ket_dan"), "dst untouched")

	# Step 2: post-flush get_error
	var ops2b := AchFaultOps.new()
	ops2b.post_flush_error = ERR_FILE_CANT_WRITE
	var s2b := AchievementStore.new(path, ops2b)
	s2b.earn("ket_dan", {"life": "Lâm", "year": 400})
	assert_false(s2b.save(), "Step 2b post-flush error fails")
	assert_false(FileAccess.file_exists(abs_tmp), "Step 2b deletes .tmp")
	assert_false(AchievementStore.new(path).has("ket_dan"), "dst untouched")

	# Step 3: stale .swap remove fails
	var sf := FileAccess.open(abs_swap, FileAccess.WRITE)
	sf.store_string("{}")
	sf.close()
	var ops3a := AchFaultOps.new()
	ops3a.fail_remove_swap = true
	var s3a := AchievementStore.new(path, ops3a)
	s3a.earn("ket_dan", {"life": "Lâm", "year": 400})
	assert_false(s3a.save(), "Step 3a stale swap remove fail aborts")
	assert_false(FileAccess.file_exists(abs_tmp), "Step 3a removes .tmp")
	assert_true(AchievementStore.new(path).has("truc_co"), "dst remains intact")
	DirAccess.remove_absolute(abs_swap)

	# Step 3: dst->swap rename fails
	var ops3b := AchFaultOps.new()
	ops3b.fail_rename_dst_to_swap = true
	var s3b := AchievementStore.new(path, ops3b)
	s3b.earn("ket_dan", {"life": "Lâm", "year": 400})
	assert_false(s3b.save(), "Step 3b dst->swap fail aborts")
	assert_false(FileAccess.file_exists(abs_tmp), "Step 3b removes .tmp")

	# Step 4: tmp->dst fails and restore swap->dst fails -> zero double-deletion + orphan recovery
	var ops4 := AchFaultOps.new()
	ops4.fail_rename_tmp_to_dst = true
	ops4.fail_rename_swap_to_dst = true
	var s4 := AchievementStore.new(path, ops4)
	s4.earn("ket_dan", {"life": "Lâm", "year": 400})
	assert_false(s4.save(), "Step 4 fails")
	assert_false(FileAccess.file_exists(abs_dst), "dst absent")
	assert_true(FileAccess.file_exists(abs_swap), "prior committed achievements preserved in .swap")
	assert_true(FileAccess.file_exists(abs_tmp), "staged .tmp NOT deleted after dst->swap")

	var recovered := AchievementStore.new(path)
	assert_true(recovered.has("truc_co"), "orphan .swap recovered prior achievement")
	assert_false(recovered.has("ket_dan"), "uncommitted write not partially applied")
	assert_eq(recovered.take_notice(), "", "clean swap recovery emits no notice")
	assert_true(FileAccess.file_exists(abs_dst), "dst restored on disk")


func test_achievement_store_ac_sl_25a_corrupt_quarantine_collision_and_schema_checks() -> void:
	var path: String = _tmp_file("ach_corrupt.json")
	var ops := AchFaultOps.new()
	ops.fixed_unix_time = 1795880222

	var bad_payloads := [
		"{broken json",
		"{\"schema_version\":\"bad\",\"earned\":{}}",
		"{\"schema_version\":2,\"earned\":{}}",
		"{\"schema_version\":1,\"earned\":[1,2]}",
		"{\"schema_version\":1,\"earned\":{\"truc_co\":42}}",
		"{\"schema_version\":1,\"earned\":{},\"meta\":{\"hoa_than_root_tiers\":[1.5]}}",
		"{\"schema_version\":1,\"earned\":{},\"meta\":{\"hoa_than_root_tiers\":[6]}}",
		"{\"schema_version\":1,\"earned\":{},\"meta\":{\"hoa_than_root_tiers\":[\"1\"]}}",
	]
	for i in bad_payloads.size():
		var wf := FileAccess.open(path, FileAccess.WRITE)
		wf.store_string(str(bad_payloads[i]))
		wf.close()
		var store := AchievementStore.new(path, ops)
		assert_eq(store.earned.size(), 0, "bad payload %d resets earned" % i)
		var expected_bak: String = ("%s.corrupt.1795880222.bak" % path) if i == 0 else ("%s.corrupt.1795880222.%d.bak" % [path, i])
		assert_eq(store.backup_path, expected_bak, "quarantine path %d" % i)
		assert_true(FileAccess.file_exists(expected_bak), "quarantine file %d exists" % i)
		assert_true(store.take_notice() != "", "notice emitted for bad payload %d" % i)
		assert_eq(store.take_notice(), "", "notice drained once for bad payload %d" % i)

	# Subsequent save NEVER deletes .corrupt.<ts>.bak and restart NEVER auto-recovers it
	var clean := AchievementStore.new(path, ops)
	assert_eq(clean.earned.size(), 0, "clean restart does not auto-recover .corrupt.<ts>.bak")
	assert_eq(clean.take_notice(), "", "clean restart has no notice")
	clean.earn("truc_co", {"life": "Lâm", "year": 312})
	assert_true(clean.save(), "subsequent save succeeds")
	assert_true(FileAccess.file_exists(path + ".corrupt.1795880222.bak"), "quarantine backup preserved after save")


func test_achievement_store_directory_path_refusal_guard() -> void:
	var dir_path: String = _tmp_file("ach_is_dir")
	var abs_dir: String = ProjectSettings.globalize_path(dir_path)
	DirAccess.make_dir_recursive_absolute(abs_dir)

	var store := AchievementStore.new(dir_path)
	assert_eq(store.earned.size(), 0, "directory loads empty")
	assert_eq(store.backup_path, "", "directory never quarantined")
	assert_true(store.take_notice() != "", "directory load sets one-time notice")
	assert_eq(store.take_notice(), "", "notice drained once")
	assert_false(store.save(), "save refuses directory path")
	assert_true(DirAccess.dir_exists_absolute(abs_dir), "directory untouched")
