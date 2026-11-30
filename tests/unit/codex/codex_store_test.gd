extends DaoTestSuite
## CodexStore unit tests: in-memory isolation, Windows-safe `<dst>.swap` atomic persistence,
## fault injection (AC-SL-04), orphan `.swap` recovery, monotonic level promotion, save-rollback
## independence (AC-CK-15), `<dst>.corrupt.<ts>.bak` quarantine + collision + single notice
## (AC-CK-16, AC-SL-25a), directory-path refusal guard, and playthrough death lookup (Rule 11).

const _AtomicFileStore := preload("res://src/core/save/atomic_file_store.gd")

var _tmp_dir: String = ""
var _seq: int = 0


class CodexFaultWriteHandle extends RefCounted:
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


class CodexFaultOps extends _AtomicFileStore.DefaultFileOps:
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
			return CodexFaultWriteHandle.new(real, fail_store_string, post_flush_error)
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
	_tmp_dir = "user://codex_unit_tmp_%d_%d" % [OS.get_process_id(), _seq]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_tmp_dir))


func after_test() -> void:
	if _tmp_dir == "":
		return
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


func test_default_store_is_in_memory_without_disk_io() -> void:
	var store := CodexStore.new()
	assert_eq(store.path, "", "default path is empty (pure in-memory)")
	var r: Dictionary = store.promote("recipes", "tu_khi_dan", CodexStore.LEVEL_KNOWN, {"year": 1201, "life": "Lâm"})
	assert_true(bool(r.changed), "promoted")
	assert_true(bool(r.newly_known), "newly known")
	assert_true(bool(r.saved), "in-memory save returns true")
	assert_eq(store.level_of("recipes", "tu_khi_dan"), CodexStore.LEVEL_KNOWN, "stored in memory")
	assert_eq(store.take_notice(), "", "no notice in memory mode")


func test_promotion_is_monotonic_and_never_downgrades() -> void:
	var store := CodexStore.new()
	var r1: Dictionary = store.promote("recipes", "tu_khi_dan", CodexStore.LEVEL_SEEN, {"year": 1201, "life": "A"})
	assert_true(bool(r1.changed), "none -> seen changes")
	assert_false(bool(r1.newly_known), "seen is not newly_known")
	assert_eq(store.level_of("recipes", "tu_khi_dan"), CodexStore.LEVEL_SEEN, "level is seen")

	var r2: Dictionary = store.promote("recipes", "tu_khi_dan", CodexStore.LEVEL_SEEN, {"year": 1202, "life": "A"})
	assert_false(bool(r2.changed), "seen -> seen is no-op")
	assert_false(bool(r2.newly_known), "still not newly_known")

	var r3: Dictionary = store.promote("recipes", "tu_khi_dan", CodexStore.LEVEL_KNOWN, {"year": 1203, "life": "A"})
	assert_true(bool(r3.changed), "seen -> known changes")
	assert_true(bool(r3.newly_known), "first time known returns newly_known")
	assert_eq(store.level_of("recipes", "tu_khi_dan"), CodexStore.LEVEL_KNOWN, "level is known")

	var r4: Dictionary = store.promote("recipes", "tu_khi_dan", CodexStore.LEVEL_SEEN, {"year": 1204, "life": "B"})
	assert_false(bool(r4.changed), "known never downgrades to seen")
	assert_eq(store.level_of("recipes", "tu_khi_dan"), CodexStore.LEVEL_KNOWN, "remains known")

	var r5: Dictionary = store.promote("recipes", "tu_khi_dan", CodexStore.LEVEL_KNOWN, {"year": 1205, "life": "B"})
	assert_false(bool(r5.changed), "known -> known is no-op")
	assert_false(bool(r5.newly_known), "second known does not recount")


func test_atomic_persistence_round_trip_and_overwrite() -> void:
	var path: String = _tmp_file("codex.json")
	var store := CodexStore.new(path)
	store.promote("recipes", "tu_khi_dan", CodexStore.LEVEL_SEEN, {"year": 1200, "life": "Lâm"})
	store.promote("recipes", "tu_khi_dan", CodexStore.LEVEL_KNOWN, {"year": 1201, "life": "Lâm"})
	store.add_cast_fate("doan_ngoc_hanh", {"year": 1202, "life": "Lâm", "fate": "Met at Thiên Xu"})
	store.add_life({"playthrough_id": "pt_1", "mode": "one_life", "name": "Lâm", "cause": "Old age"})

	assert_true(FileAccess.file_exists(path), "codex file written")
	assert_false(FileAccess.file_exists(path + ".tmp"), "atomic tmp file cleaned up")
	assert_false(FileAccess.file_exists(path + ".swap"), "transient swap file cleaned up")

	var reloaded := CodexStore.new(path)
	assert_eq(reloaded.level_of("recipes", "tu_khi_dan"), CodexStore.LEVEL_KNOWN, "known entry persisted")
	assert_eq(reloaded.level_of("cast", "doan_ngoc_hanh"), CodexStore.LEVEL_SEEN, "cast entry persisted")
	assert_eq(Array(reloaded.entry("cast", "doan_ngoc_hanh").get("fates", [])).size(), 1, "cast fate persisted")
	assert_eq(reloaded.lives.size(), 1, "lives entry persisted")
	assert_true(reloaded.has_life_for_playthrough("pt_1"), "playthrough id indexed")
	assert_false(reloaded.has_life_for_playthrough("pt_other"), "unrelated playthrough id absent")
	assert_eq(reloaded.take_notice(), "", "clean reload produces no notice")


func test_ac_ck_15_codex_survives_loading_older_save_snapshot() -> void:
	var path: String = _tmp_file("codex_ac15.json")
	var store := CodexStore.new(path)
	for i in 7:
		store.promote("herbs", "herb_%d" % i, CodexStore.LEVEL_KNOWN, {"year": 1200 + i, "life": "Lâm"})
	assert_eq(store.total_entries(), 7, "7 entries at save time")
	var save_snapshot := {"year": 1206, "k_new_this_life": 7}

	for j in 3:
		store.promote("recipes", "recipe_%d" % j, CodexStore.LEVEL_KNOWN, {"year": 1207 + j, "life": "Lâm"})
	assert_eq(store.total_entries(), 10, "10 entries after post-save discoveries")

	var after_load := CodexStore.new(path)
	assert_eq(int(save_snapshot.k_new_this_life), 7, "save counter stays at saved value")
	assert_eq(after_load.total_entries(), 10, "AC-CK-15: Codex still holds all 10 entries after loading earlier save")


func test_ac_ck_16_corrupt_json_quarantines_to_corrupt_ts_bak_and_survives_subsequent_saves() -> void:
	var path: String = _tmp_file("codex_corrupt.json")
	var bad_bytes := "{not valid json!!!"
	var f := FileAccess.open(path, FileAccess.WRITE)
	assert_true(f != null, "opened fixture file")
	f.store_string(bad_bytes)
	f.close()

	var ops := CodexFaultOps.new()
	ops.fixed_unix_time = 1795880000
	var store := CodexStore.new(path, ops)
	assert_eq(store.total_entries(), 0, "AC-CK-16: starts with empty Codex books")
	assert_eq(store.lives.size(), 0, "AC-CK-16: starts with empty Lives")
	assert_eq(store.backup_path, path + ".corrupt.1795880000.bak", "uses <dst>.corrupt.<ts>.bak suffix")
	assert_true(FileAccess.file_exists(store.backup_path), "AC-CK-16: backup file exists on disk")

	var bf := FileAccess.open(store.backup_path, FileAccess.READ)
	assert_true(bf != null, "backup readable")
	assert_eq(bf.get_as_text(), bad_bytes, "backup preserves original corrupt contents")
	bf.close()

	var first_notice: String = store.take_notice()
	assert_true(first_notice != "", "AC-CK-16: emits one notice")
	assert_eq(store.take_notice(), "", "AC-CK-16: notice only shown once")

	# Restarting while only .corrupt.<ts>.bak exists NEVER auto-recovers the corrupt backup
	var fresh_restart := CodexStore.new(path, ops)
	assert_eq(fresh_restart.total_entries(), 0, "never auto-recovers .corrupt.<ts>.bak")
	assert_eq(fresh_restart.take_notice(), "", "no spurious notice on clean restart")

	# Subsequent saves succeed and NEVER delete .corrupt.<ts>.bak
	var r: Dictionary = store.promote("recipes", "tu_khi_dan", CodexStore.LEVEL_KNOWN, {"year": 1200, "life": "Lâm"})
	assert_true(bool(r.saved), "new entries save cleanly after recovery")
	assert_true(FileAccess.file_exists(store.backup_path), "subsequent save preserves .corrupt.<ts>.bak")


func test_ac_sl_25a_quarantine_collision_disambiguator_and_nested_schema_validation() -> void:
	var path: String = _tmp_file("codex_bad_schema.json")
	var ops := CodexFaultOps.new()
	ops.fixed_unix_time = 1795880111

	var invalid_payloads := [
		"[1, 2, 3]",
		"{\"schema_version\":\"bad\",\"books\":{},\"lives\":[]}",
		"{\"schema_version\":2,\"books\":{},\"lives\":[]}",
		"{\"schema_version\":1.5,\"books\":{},\"lives\":[]}",
		"{\"schema_version\":1,\"books\":{\"recipes\":{\"a\":123}},\"lives\":[]}",
		"{\"schema_version\":1,\"books\":{},\"lives\":[\"bad\"]}",
	]
	var expected_suffixes := [
		".corrupt.1795880111.bak",
		".corrupt.1795880111.1.bak",
		".corrupt.1795880111.2.bak",
		".corrupt.1795880111.3.bak",
		".corrupt.1795880111.4.bak",
		".corrupt.1795880111.5.bak",
	]
	for i in invalid_payloads.size():
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(str(invalid_payloads[i]))
		f.close()
		var store := CodexStore.new(path, ops)
		assert_eq(store.total_entries(), 0, "invalid payload %d resets empty" % i)
		assert_eq(store.backup_path, path + str(expected_suffixes[i]), "collision disambiguator %d" % i)
		assert_true(FileAccess.file_exists(store.backup_path), "quarantined file %d exists" % i)
		assert_true(store.take_notice() != "", "notice emitted for payload %d" % i)
		assert_eq(store.take_notice(), "", "notice drained for payload %d" % i)


func test_ac_sl_04_fault_injection_and_orphan_swap_recovery() -> void:
	var path: String = _tmp_file("codex_fault.json")
	var seed := CodexStore.new(path)
	seed.promote("recipes", "tu_khi_dan", CodexStore.LEVEL_KNOWN, {"year": 1201, "life": "Lâm"})
	var abs_dst: String = ProjectSettings.globalize_path(path)
	var abs_tmp: String = abs_dst + ".tmp"
	var abs_swap: String = abs_dst + ".swap"

	# Step 2: post-flush get_error fails -> dst intact, .tmp removed
	var ops2 := CodexFaultOps.new()
	ops2.post_flush_error = ERR_FILE_CANT_WRITE
	var s2 := CodexStore.new(path, ops2)
	assert_false(bool(s2.promote("herbs", "h1", CodexStore.LEVEL_SEEN).saved), "Step 2 error returns saved=false")
	assert_false(FileAccess.file_exists(abs_tmp), "Step 2 cleans up .tmp")
	assert_eq(CodexStore.new(path).total_entries(), 1, "committed codex untouched")

	# Step 3: stale .swap remove fails -> aborts cleanly
	var sf := FileAccess.open(abs_swap, FileAccess.WRITE)
	sf.store_string("{}")
	sf.close()
	var ops3 := CodexFaultOps.new()
	ops3.fail_remove_swap = true
	var s3 := CodexStore.new(path, ops3)
	assert_false(bool(s3.promote("herbs", "h2", CodexStore.LEVEL_SEEN).saved), "Step 3 stale swap fail aborts")
	assert_false(FileAccess.file_exists(abs_tmp), "Step 3 removes .tmp")
	assert_eq(CodexStore.new(path).total_entries(), 1, "dst still intact")
	DirAccess.remove_absolute(abs_swap)

	# Step 3: dst->swap rename fails -> aborts cleanly
	var ops3b := CodexFaultOps.new()
	ops3b.fail_rename_dst_to_swap = true
	var s3b := CodexStore.new(path, ops3b)
	assert_false(bool(s3b.promote("herbs", "h3", CodexStore.LEVEL_SEEN).saved), "Step 3 dst->swap fail aborts")
	assert_false(FileAccess.file_exists(abs_tmp), "Step 3b removes .tmp")
	assert_eq(CodexStore.new(path).total_entries(), 1, "dst still intact")

	# Step 4: tmp->dst fails AND restore swap->dst fails -> zero double-deletion, orphan .swap recovers on load
	var ops4 := CodexFaultOps.new()
	ops4.fail_rename_tmp_to_dst = true
	ops4.fail_rename_swap_to_dst = true
	var s4 := CodexStore.new(path, ops4)
	assert_false(bool(s4.promote("herbs", "h4", CodexStore.LEVEL_SEEN).saved), "Step 4 fail returns saved=false")
	assert_false(FileAccess.file_exists(abs_dst), "dst absent")
	assert_true(FileAccess.file_exists(abs_swap), "prior committed codex preserved in .swap")
	assert_true(FileAccess.file_exists(abs_tmp), "staged .tmp NOT deleted after dst->swap")

	var recovered := CodexStore.new(path)
	assert_eq(recovered.level_of("recipes", "tu_khi_dan"), CodexStore.LEVEL_KNOWN, "orphan .swap recovered cleanly")
	assert_eq(recovered.take_notice(), "", "clean orphan .swap recovery sets no corruption notice")
	assert_true(FileAccess.file_exists(abs_dst), "dst restored on disk from .swap")


func test_directory_path_refusal_guard() -> void:
	var dir_path: String = _tmp_file("codex_is_dir")
	var abs_dir: String = ProjectSettings.globalize_path(dir_path)
	DirAccess.make_dir_recursive_absolute(abs_dir)

	var store := CodexStore.new(dir_path)
	assert_eq(store.total_entries(), 0, "directory path loads empty")
	assert_eq(store.backup_path, "", "directory is never quarantined")
	assert_true(store.take_notice() != "", "emits non-destructive directory notice")
	assert_eq(store.take_notice(), "", "directory notice drained once")
	assert_false(store.save(), "save refuses directory path")
	assert_true(DirAccess.dir_exists_absolute(abs_dir), "directory remains completely untouched")
