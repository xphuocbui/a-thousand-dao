extends DaoTestSuite
## SaveStore & AtomicFileStore unit tests (ADR-0011 Sections 1, 2, 6; AC-SL-01, AC-SL-02a,
## AC-SL-04, AC-SL-22, AC-SL-26, AC-SL-29).

const _AtomicFileStore := preload("res://src/core/save/atomic_file_store.gd")

var _tmp_dir: String = ""
var _seq: int = 0


## Mock write file handle for injecting Step 2 store_string / post-flush get_error faults.
class FaultWriteHandle extends RefCounted:
	var inner: FileAccess
	var fail_store: bool = false
	var post_flush_err: int = OK
	var flush_called: bool = false
	var close_called: bool = false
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
		flush_called = true
		inner.flush()
		if post_flush_err != OK:
			_err = post_flush_err


	func get_error() -> int:
		return _err if _err != OK else inner.get_error()


	func close() -> void:
		close_called = true
		inner.close()


## Mock read file handle for testing MAX_READ_BYTES without allocating 64+ MiB on disk.
class FakeSizeReadHandle extends RefCounted:
	var fake_length: int = 0
	var fake_text: String = "{}"
	var get_as_text_called: bool = false
	var close_called: bool = false


	func _init(p_len: int, p_text: String = "{}") -> void:
		fake_length = p_len
		fake_text = p_text


	func get_length() -> int:
		return fake_length


	func get_as_text() -> String:
		get_as_text_called = true
		return fake_text


	func get_error() -> int:
		return OK


	func close() -> void:
		close_called = true


## Injectable file-operations delegate supporting deterministic fault injection per phase.
class FaultFileOps extends _AtomicFileStore.DefaultFileOps:
	var fail_open_write: bool = false
	var fail_store_string: bool = false
	var post_flush_error: int = OK
	var fail_remove_swap: bool = false
	var fail_rename_dst_to_swap: bool = false
	var fail_rename_tmp_to_dst: bool = false
	var fail_rename_swap_to_dst: bool = false
	var fake_read_handle: Variant = null
	var last_write_handle: FaultWriteHandle = null


	func open_write(abs_path: String) -> Variant:
		if fail_open_write and abs_path.ends_with(".tmp"):
			return null
		var real: FileAccess = FileAccess.open(abs_path, FileAccess.WRITE)
		if real == null:
			return null
		if (fail_store_string or post_flush_error != OK) and abs_path.ends_with(".tmp"):
			last_write_handle = FaultWriteHandle.new(real, fail_store_string, post_flush_error)
			return last_write_handle
		return real


	func open_read(abs_path: String) -> Variant:
		if fake_read_handle != null:
			return fake_read_handle
		return super.open_read(abs_path)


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


func before_test() -> void:
	_seq += 1
	_tmp_dir = "user://save_store_unit_tmp_%d_%d" % [OS.get_process_id(), _seq]
	_remove_tree(ProjectSettings.globalize_path(_tmp_dir))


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


func test_ac_sl_01_compact_full_precision_round_trip_and_dir_creation() -> void:
	var store := SaveStore.new(_tmp_dir)
	var payload := {"b": 2, "a": 1, "x": 14.123456789012344}
	assert_eq(store.write("my:slot/1", payload), OK, "write creates missing root dir and returns OK")

	var abs_file: String = ProjectSettings.globalize_path(_tmp_dir.path_join("my_slot_1.json"))
	assert_true(FileAccess.file_exists(abs_file), "canonicalized filename my_slot_1.json exists")
	assert_false(FileAccess.file_exists(abs_file + ".tmp"), "no leftover .tmp")
	assert_false(FileAccess.file_exists(abs_file + ".swap"), "no leftover .swap")

	var rf := FileAccess.open(abs_file, FileAccess.READ)
	var raw: String = rf.get_as_text()
	rf.close()
	assert_false(raw.contains("\n"), "compact JSON has no indentation newlines")
	assert_true(raw.contains("14.123456789012344"), "full_precision = true preserves full double digits")

	var doc: Variant = store.read("my:slot/1")
	assert_true(doc is Dictionary, "read returns Dictionary")
	assert_eq(int(doc["a"]), 1, "a round-trips")
	assert_eq(int(doc["b"]), 2, "b round-trips")
	assert_eq(float(doc["x"]), 14.123456789012344, "full-precision float round-trips")
	assert_true(store.list_slots().has("my_slot_1"), "list_slots includes my_slot_1")


func test_ac_sl_02a_missing_and_corrupt_save_returns_null_and_leaves_file_untouched() -> void:
	var store := SaveStore.new(_tmp_dir)
	assert_true(store.read("nonexistent") == null, "missing slot returns null")

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_tmp_dir))
	var bad_path: String = ProjectSettings.globalize_path(_tmp_dir.path_join("broken.json"))
	var bad_text := "{corrupt json!!!"
	var wf := FileAccess.open(bad_path, FileAccess.WRITE)
	wf.store_string(bad_text)
	wf.close()

	assert_true(store.read("broken") == null, "corrupt JSON returns null")
	assert_true(FileAccess.file_exists(bad_path), "corrupt save file stays on disk untouched")
	var rf := FileAccess.open(bad_path, FileAccess.READ)
	assert_eq(rf.get_as_text(), bad_text, "corrupt save contents completely unchanged")
	rf.close()
	for f in DirAccess.get_files_at(ProjectSettings.globalize_path(_tmp_dir)):
		assert_false(f.contains(".corrupt."), "SaveStore never creates .corrupt.<ts>.bak quarantine files")


func test_ac_sl_22_canonical_slot_validation_blocks_dos_devices_control_chars_and_overlong_names() -> void:
	var store := SaveStore.new(_tmp_dir)
	# Vietnamese diacritics & DOS reserved device names (post-folding)
	assert_eq(SaveStore.normalize_slot("  Lâm — Trúc Cơ #2!  "), "lam_truc_co_2", "folds Vietnamese diacritics")
	for reserved in ["CON", "Con", "Còn", "Côn", "NUL", "aux", "PRN", "COM1", "LPT9"]:
		var stem: String = SaveStore.normalize_slot(reserved)
		assert_true(stem.begins_with("slot_"), "reserved stem <%s> prefixed -> <%s>" % [reserved, stem])
		assert_eq(store.write(reserved, {"src": reserved}), OK, "writing <%s> safely writes prefixed file" % reserved)
		var abs_path: String = store.describe_path(reserved)
		assert_true(abs_path.ends_with("/" + stem + ".json"), "describe_path uses prefixed stem for <%s>" % reserved)

	# Control characters (0x00-0x1F, 0x7F) stripped
	var ctrl_name: String = "ab" + String.chr(0x07) + String.chr(0x1F) + String.chr(0x7F) + "cd"
	assert_eq(SaveStore.normalize_slot(ctrl_name), "abcd", "control chars stripped")
	assert_eq(store.write(ctrl_name, {"ok": true}), OK, "control-char slot writes cleanly")
	assert_true(store.read("abcd") is Dictionary, "readable under stripped stem")

	# Empty and dot-only stems fall back safely to "save" on write
	for deg in ["", ".", ".."]:
		assert_eq(SaveStore.normalize_slot(deg), "save", "degenerate <%s> normalizes to save" % deg)
		assert_eq(store.write(deg, {"deg": deg}), OK, "degenerate write safely targets save.json")
	assert_true(store.describe_path("..").ends_with("/save.json"), "dot stem never traverses parent directory")

	# 300-character slot name capped at <= 64 UTF-8 bytes
	var long_slot: String = "a".repeat(300)
	var long_stem: String = SaveStore.normalize_slot(long_slot)
	assert_true(long_stem.to_utf8_buffer().size() <= 64, "long slot truncated to <= 64 UTF-8 bytes")
	assert_eq(store.write(long_slot, {"long": true}), OK, "long slot writes cleanly")
	assert_true(store.read(long_slot) is Dictionary, "long slot readable")


func test_ac_sl_04_step2_write_and_post_flush_error_leave_dst_intact_and_remove_tmp() -> void:
	var base := SaveStore.new(_tmp_dir)
	assert_eq(base.write("slot1", {"v": 1}), OK, "seed committed v1")
	var abs_dst: String = base.describe_path("slot1")
	var abs_tmp: String = abs_dst + ".tmp"

	# 2a: open_write returns null
	var ops_open := FaultFileOps.new()
	ops_open.fail_open_write = true
	var store_open := SaveStore.new(_tmp_dir, ops_open)
	assert_true(store_open.write("slot1", {"v": 2}) != OK, "open_write failure returns error")
	assert_eq(int(base.read("slot1")["v"]), 1, "dst remains v1 after open_write failure")

	# 2b: store_string() returns false
	var ops_store := FaultFileOps.new()
	ops_store.fail_store_string = true
	var store_s := SaveStore.new(_tmp_dir, ops_store)
	assert_true(store_s.write("slot1", {"v": 2}) != OK, "store_string false returns error")
	assert_true(ops_store.last_write_handle != null and ops_store.last_write_handle.close_called, "handle closed")
	assert_false(FileAccess.file_exists(abs_tmp), ".tmp cleaned up on store_string failure")
	assert_eq(int(base.read("slot1")["v"]), 1, "dst remains v1")

	# 2c: store_string() succeeds, flush() runs, get_error() returns ERR_FILE_CANT_WRITE
	var ops_flush := FaultFileOps.new()
	ops_flush.post_flush_error = ERR_FILE_CANT_WRITE
	var store_f := SaveStore.new(_tmp_dir, ops_flush)
	assert_eq(store_f.write("slot1", {"v": 2}), ERR_FILE_CANT_WRITE, "post-flush get_error returned")
	assert_true(ops_flush.last_write_handle != null and ops_flush.last_write_handle.flush_called, "flush() called")
	assert_true(ops_flush.last_write_handle.close_called, "close() called")
	assert_false(FileAccess.file_exists(abs_tmp), ".tmp cleaned up on post-flush error")
	assert_eq(int(base.read("slot1")["v"]), 1, "dst remains v1 after post-flush error")


func test_ac_sl_04_step3_stale_swap_remove_fail_and_dst_to_swap_fail_abort_cleanly() -> void:
	var base := SaveStore.new(_tmp_dir)
	assert_eq(base.write("slot1", {"v": 1}), OK, "seed committed v1")
	var abs_dst: String = base.describe_path("slot1")
	var abs_tmp: String = abs_dst + ".tmp"
	var abs_swap: String = abs_dst + ".swap"

	# Plant stale .swap and fail removing it
	var sf := FileAccess.open(abs_swap, FileAccess.WRITE)
	sf.store_string("{\"v\":0}")
	sf.close()

	var ops_rm := FaultFileOps.new()
	ops_rm.fail_remove_swap = true
	var store_rm := SaveStore.new(_tmp_dir, ops_rm)
	assert_eq(store_rm.write("slot1", {"v": 2}), ERR_FILE_CANT_WRITE, "stale swap remove failure aborts")
	assert_false(FileAccess.file_exists(abs_tmp), ".tmp removed on stale-swap failure")
	assert_true(FileAccess.file_exists(abs_dst), "dst untouched")
	assert_eq(int(base.read("slot1")["v"]), 1, "dst still v1")

	# Remove stale .swap, then fail rename(dst -> swap)
	DirAccess.remove_absolute(abs_swap)
	var ops_bak := FaultFileOps.new()
	ops_bak.fail_rename_dst_to_swap = true
	var store_bak := SaveStore.new(_tmp_dir, ops_bak)
	assert_eq(store_bak.write("slot1", {"v": 2}), ERR_FILE_CANT_WRITE, "dst->swap rename failure aborts")
	assert_false(FileAccess.file_exists(abs_tmp), ".tmp removed on dst->swap failure")
	assert_false(FileAccess.file_exists(abs_swap), "no .swap created")
	assert_eq(int(base.read("slot1")["v"]), 1, "dst still v1")


func test_ac_sl_04_step4_tmp_to_dst_fail_never_deletes_tmp_and_restores_or_recovers_swap() -> void:
	var base := SaveStore.new(_tmp_dir)
	assert_eq(base.write("slot1", {"v": 1}), OK, "seed committed v1")
	var abs_dst: String = base.describe_path("slot1")
	var abs_tmp: String = abs_dst + ".tmp"
	var abs_swap: String = abs_dst + ".swap"

	# 4a: tmp->dst fails, restore swap->dst succeeds -> dst restored AND .tmp NOT deleted
	var ops_a := FaultFileOps.new()
	ops_a.fail_rename_tmp_to_dst = true
	var store_a := SaveStore.new(_tmp_dir, ops_a)
	assert_eq(store_a.write("slot1", {"v": 2}), ERR_FILE_CANT_WRITE, "tmp->dst failure returns error")
	assert_true(FileAccess.file_exists(abs_tmp), "INVARIANT: .tmp MUST NOT be deleted after dst->swap")
	assert_true(FileAccess.file_exists(abs_dst), "dst restored from .swap")
	assert_eq(int(base.read("slot1")["v"]), 1, "restored dst holds v1")

	# 4b: tmp->dst fails AND restore swap->dst also fails -> both .swap and .tmp preserved,
	# then read() and list_slots() recover orphan .swap
	var ops_b := FaultFileOps.new()
	ops_b.fail_rename_tmp_to_dst = true
	ops_b.fail_rename_swap_to_dst = true
	var store_b := SaveStore.new(_tmp_dir, ops_b)
	assert_eq(store_b.write("slot1", {"v": 3}), ERR_FILE_CANT_WRITE, "double-rename failure returns error")
	assert_false(FileAccess.file_exists(abs_dst), "dst absent while both renames failed")
	assert_true(FileAccess.file_exists(abs_swap), "prior committed save preserved in .swap")
	assert_true(FileAccess.file_exists(abs_tmp), "new staged save preserved in .tmp (zero double-deletion)")

	# Even if rename(swap->dst) still fails on read, read() reads .swap directly
	var ops_ro := FaultFileOps.new()
	ops_ro.fail_rename_swap_to_dst = true
	var store_ro := SaveStore.new(_tmp_dir, ops_ro)
	var direct_doc: Variant = store_ro.read("slot1")
	assert_true(direct_doc is Dictionary and int(direct_doc["v"]) == 1, "read() falls back to reading .swap directly")

	# With normal ops, list_slots() surfaces AND recovers orphan .swap
	var slots: PackedStringArray = base.list_slots()
	assert_true(slots.has("slot1"), "list_slots surfaces orphaned slot1.json.swap")
	assert_true(FileAccess.file_exists(abs_dst), "list_slots recovered slot1.json from .swap")
	assert_eq(int(base.read("slot1")["v"]), 1, "recovered save contains committed v1")


func test_list_slots_ignores_tmp_and_bak_and_deduplicates_when_both_json_and_swap_exist() -> void:
	var store := SaveStore.new(_tmp_dir)
	assert_eq(store.write("alpha", {"a": 1}), OK, "write alpha")
	var abs_root: String = ProjectSettings.globalize_path(_tmp_dir)

	# Plant extra files: alpha.json.swap (duplicate), orphan.json.swap (should surface),
	# stage.json.tmp (ignored), bad.json.corrupt.123.bak (ignored)
	for pair in [
		["alpha.json.swap", "{\"a\":0}"],
		["orphan.json.swap", "{\"o\":9}"],
		["stage.json.tmp", "{\"t\":1}"],
		["bad.json.corrupt.123.bak", "{bad"],
	]:
		var f := FileAccess.open(abs_root.path_join(str(pair[0])), FileAccess.WRITE)
		f.store_string(str(pair[1]))
		f.close()

	var slots: PackedStringArray = store.list_slots()
	var alpha_count: int = 0
	for s in slots:
		if s == "alpha":
			alpha_count += 1
	assert_eq(alpha_count, 1, "alpha listed exactly once")
	assert_true(slots.has("orphan"), "orphan.json.swap surfaced")
	assert_false(slots.has("stage"), ".tmp never listed")
	assert_false(slots.has("bad"), ".bak never listed")
	assert_eq(int(store.read("alpha")["a"]), 1, "existing alpha.json NOT overwritten by stale alpha.json.swap")
	assert_eq(int(store.read("orphan")["o"]), 9, "orphan recovered cleanly")


func test_directory_path_refusal_guard_protects_directories() -> void:
	var store := SaveStore.new(_tmp_dir)
	var abs_dir_slot: String = store.describe_path("dirslot")
	DirAccess.make_dir_recursive_absolute(abs_dir_slot)
	assert_true(DirAccess.dir_exists_absolute(abs_dir_slot), "fixture directory created")

	assert_eq(store.write("dirslot", {"x": 1}), ERR_FILE_CANT_WRITE, "write refuses directory path")
	assert_true(store.read("dirslot") == null, "read refuses directory path")
	assert_eq(store.delete("dirslot"), ERR_FILE_CANT_WRITE, "delete refuses directory path")
	assert_true(DirAccess.dir_exists_absolute(abs_dir_slot), "directory untouched after write/read/delete")


func test_ac_sl_26_max_read_bytes_64_mib_cap() -> void:
	var base := SaveStore.new(_tmp_dir)
	assert_eq(base.write("huge", {"ok": true}), OK, "create placeholder file on disk")

	# 64 MiB + 1 byte -> refused BEFORE get_as_text()
	var ops_over := FaultFileOps.new()
	var over_handle := FakeSizeReadHandle.new(SaveStore.MAX_READ_BYTES + 1, "{\"ok\":true}")
	ops_over.fake_read_handle = over_handle
	var store_over := SaveStore.new(_tmp_dir, ops_over)
	assert_true(store_over.read("huge") == null, "file > 64 MiB returns null")
	assert_false(over_handle.get_as_text_called, "get_as_text() NOT called above 64 MiB cap")
	assert_true(over_handle.close_called, "handle closed cleanly when refused")

	# Exact 64 MiB boundary -> allowed
	var ops_exact := FaultFileOps.new()
	var exact_handle := FakeSizeReadHandle.new(SaveStore.MAX_READ_BYTES, "{\"ok\":true}")
	ops_exact.fake_read_handle = exact_handle
	var store_exact := SaveStore.new(_tmp_dir, ops_exact)
	var doc: Variant = store_exact.read("huge")
	assert_true(doc is Dictionary and bool(doc["ok"]), "exact 64 MiB boundary allowed")
	assert_true(exact_handle.get_as_text_called, "get_as_text() called at exact cap")


func test_ac_sl_29_delete_removes_json_and_orphan_swap_and_guards_degenerate_slots() -> void:
	var store := SaveStore.new(_tmp_dir)
	assert_eq(store.write("slot_a", {"v": 1}), OK, "write slot_a")
	assert_eq(store.write("save", {"protected": true}), OK, "write save.json")
	assert_eq(store.write("Còn", {"v": 2}), OK, "write reserved Vietnamese slot")

	# Plant an orphaned .swap alongside slot_a.json and a swap-only slot_b
	var abs_a_swap: String = store.describe_path("slot_a") + ".swap"
	var f1 := FileAccess.open(abs_a_swap, FileAccess.WRITE)
	f1.store_string("{\"v\":0}")
	f1.close()
	var abs_b_swap: String = store.describe_path("slot_b") + ".swap"
	var f2 := FileAccess.open(abs_b_swap, FileAccess.WRITE)
	f2.store_string("{\"v\":0}")
	f2.close()

	# Degenerate stems rejected without touching save.json
	for bad in ["", ".", "..", "   ", "!!!"]:
		assert_eq(store.delete(bad), ERR_INVALID_PARAMETER, "delete rejects degenerate <%s>" % bad)
	assert_true(store.read("save") is Dictionary, "save.json untouched by degenerate delete calls")

	# Delete slot_a removes both .json and .json.swap
	assert_eq(store.delete("slot_a"), OK, "delete slot_a succeeds")
	assert_false(FileAccess.file_exists(store.describe_path("slot_a")), "slot_a.json removed")
	assert_false(FileAccess.file_exists(abs_a_swap), "slot_a.json.swap removed")

	# Delete swap-only slot_b removes orphaned .json.swap
	assert_eq(store.delete("slot_b"), OK, "delete swap-only slot_b succeeds")
	assert_false(FileAccess.file_exists(abs_b_swap), "slot_b.json.swap removed")

	# Delete canonicalizes Vietnamese reserved name
	assert_eq(store.delete("Còn"), OK, "delete Còn removes slot_con.json")
	assert_false(FileAccess.file_exists(store.describe_path("slot_con")), "slot_con.json removed")

	# Deleting already-absent slot is idempotent OK
	assert_eq(store.delete("slot_a"), OK, "idempotent delete returns OK")


func test_fp09_split_compressed_and_decompressed_caps_and_write_warning() -> void:
	# Verify split cap constants match FP-09 (64 MiB compressed / 256 MiB decompressed / 128 MiB warn).
	assert_eq(SaveStore.MAX_COMPRESSED_READ_BYTES, 67108864, "MAX_COMPRESSED_READ_BYTES is 64 MiB")
	assert_eq(SaveStore.MAX_DECOMPRESSED_READ_BYTES, 268435456, "MAX_DECOMPRESSED_READ_BYTES is 256 MiB")
	assert_eq(SaveStore.WRITE_WARN_DECOMPRESSED_BYTES, 134217728, "WRITE_WARN_DECOMPRESSED_BYTES is 128 MiB (50%)")
	assert_eq(SaveStore.MAX_READ_BYTES, SaveStore.MAX_COMPRESSED_READ_BYTES, "MAX_READ_BYTES aliases compressed cap")

	# Highly compressible ~16 KiB payload compresses to < 256 B on disk.
	var payload := {"tag": "long_run", "blob": "a".repeat(16384)}
	var writer := SaveStore.new(_tmp_dir)
	assert_eq(writer.write("gz_split", payload), OK, "write compressed payload succeeds")
	assert_true(writer.last_write_uncompressed_bytes > 16384, "tracks uncompressed byte size")
	assert_true(writer.last_write_stored_bytes < 1024, "gzip payload shrinks well below uncompressed size")
	assert_eq(writer.last_write_size_warning, "", "no warning emitted below 50% threshold")

	# Verify gzip magic header on disk
	var abs_gz: String = writer.describe_path("gz_split")
	var rf := FileAccess.open(abs_gz, FileAccess.READ)
	var disk_bytes: PackedByteArray = rf.get_buffer(rf.get_length())
	rf.close()
	assert_true(SaveStore.is_gzip_bytes(disk_bytes), "large save written with RFC 1952 gzip header")

	# Split cap proof: raw file cap (2048 B) < uncompressed size (~16.4 KiB) <= decompressed cap (32 KiB) -> LOADS!
	var split_reader := SaveStore.new(_tmp_dir)
	split_reader.max_compressed_read_bytes = 2048
	split_reader.max_decompressed_read_bytes = 32768
	var loaded: Variant = split_reader.read("gz_split")
	assert_true(loaded is Dictionary and str(loaded["tag"]) == "long_run", "loads when uncompressed > raw cap but <= decompressed cap")
	assert_eq(str(loaded["blob"]).length(), 16384, "full decompressed payload round-trips intact")

	# Exceeding decompressed cap -> fails closed cleanly with null
	var tight_reader := SaveStore.new(_tmp_dir)
	tight_reader.max_compressed_read_bytes = 2048
	tight_reader.max_decompressed_read_bytes = 4096
	assert_true(tight_reader.read("gz_split") == null, "rejects gzip payload exceeding max_decompressed_read_bytes")

	# Write-side 50% warning triggers when uncompressed payload crosses write_warn_decompressed_bytes
	var warn_writer := SaveStore.new(_tmp_dir)
	warn_writer.write_warn_decompressed_bytes = 8192
	warn_writer.max_decompressed_read_bytes = 32768
	assert_eq(warn_writer.write("gz_warn", payload), OK, "write still succeeds when 50% warning triggers")
	assert_true(warn_writer.last_write_size_warning.contains("50%"), "50% threshold warning recorded")

	# Legacy uncompressed plain-JSON save (> GZIP_MIN_BYTES) remains readable by default gzip-enabled SaveStore
	var legacy_writer := SaveStore.new(_tmp_dir)
	legacy_writer.compress_saves = false
	assert_eq(legacy_writer.write("legacy_plain", payload), OK, "write legacy uncompressed save")
	var abs_plain: String = legacy_writer.describe_path("legacy_plain")
	var pf := FileAccess.open(abs_plain, FileAccess.READ)
	var plain_bytes: PackedByteArray = pf.get_buffer(pf.get_length())
	pf.close()
	assert_false(SaveStore.is_gzip_bytes(plain_bytes), "legacy save stored as plain UTF-8 JSON")
	var legacy_loaded: Variant = writer.read("legacy_plain")
	assert_true(legacy_loaded is Dictionary and str(legacy_loaded["tag"]) == "long_run", "default SaveStore reads legacy plain-JSON saves")


static func _sample_world_save() -> Dictionary:
	var people: Dictionary = {}
	for i in 220:
		var pid: String = "p_%04d" % i
		people[pid] = {
			"id": pid,
			"name": "Lâm Phong #%d" % i,
			"realm": i % 5,
			"level": (i % 9) + 1,
			"alive": true,
			"linh_thach": 1200 + i * 17,
			"sect_id": "s_%d" % (i % 7),
			"location_id": "pl_%03d" % (i % 40),
			"attributes": {"the_chat": 62, "linh_luc": 71, "ngo_tinh": 68, "tam_tinh": 65, "khi_van": 54},
			"tags": ["cultivator", "sword", "metal", "orthodox"],
		}
	var items: Dictionary = {}
	for j in 180:
		var iid: String = "it_%04d" % j
		items[iid] = {
			"id": iid,
			"kind": "weapon" if j % 2 == 0 else "pill",
			"grade": (j % 4) + 1,
			"owner_id": "p_%04d" % (j % 220),
			"value": 350 + j * 11,
		}
	return {
		"version": 3,
		"seed": "9007199254740993",
		"player_name_vi": "Vạn Đạo Trường Sinh — Lâm Phong",
		"player_name_zh": "万道长生",
		"precision_probe": 14.123456789012344,
		"db": {
			"tables": {
				"people": people,
				"items": items,
			},
		},
	}


func test_gzip_save_roundtrip_magic_header_and_size_reduction() -> void:
	var store := SaveStore.new(_tmp_dir)
	var payload: Dictionary = _sample_world_save()
	var plain_bytes: PackedByteArray = JSON.stringify(payload, "", false, true).to_utf8_buffer()
	assert_true(plain_bytes.size() >= SaveStore.GZIP_MIN_BYTES, "fixture exceeds GZIP_MIN_BYTES threshold")

	assert_eq(store.write("gzip_slot", payload), OK, "gzip SaveStore.write returns OK")
	var abs_file: String = store.describe_path("gzip_slot")
	assert_true(FileAccess.file_exists(abs_file), "saved file exists on disk")
	assert_false(FileAccess.file_exists(abs_file + ".tmp"), "no leftover .tmp file")
	assert_false(FileAccess.file_exists(abs_file + ".swap"), "no leftover .swap file")

	var raw: PackedByteArray = FileAccess.get_file_as_bytes(abs_file)
	assert_true(raw.size() >= 2, "compressed save has header bytes")
	assert_eq(raw[0], 0x1F, "RFC 1952 gzip magic byte 0 == 0x1F")
	assert_eq(raw[1], 0x8B, "RFC 1952 gzip magic byte 1 == 0x8B")
	assert_true(SaveStore.is_gzip_bytes(raw), "SaveStore.is_gzip_bytes detects gzip header")

	var ratio: float = float(raw.size()) / float(plain_bytes.size())
	assert_true(
		ratio < 0.25,
		"gzip save size (%d B) must be < 25%% of plain JSON (%d B), got %.1f%%" % [raw.size(), plain_bytes.size(), ratio * 100.0]
	)

	var loaded: Variant = store.read("gzip_slot")
	assert_true(loaded is Dictionary, "SaveStore.read transparently decompresses gzipped save")
	var doc: Dictionary = loaded as Dictionary
	assert_eq(int(doc["version"]), 3, "version round-trips")
	assert_eq(str(doc["seed"]), "9007199254740993", "64-bit string seed round-trips")
	assert_eq(str(doc["player_name_vi"]), "Vạn Đạo Trường Sinh — Lâm Phong", "Vietnamese UTF-8 round-trips")
	assert_eq(str(doc["player_name_zh"]), "万道长生", "CJK UTF-8 round-trips")
	assert_eq(float(doc["precision_probe"]), 14.123456789012344, "full-precision double round-trips")
	assert_eq(Dictionary(doc["db"]["tables"]["people"]).size(), 220, "all 220 people round-trip")
	assert_eq(Dictionary(doc["db"]["tables"]["items"]).size(), 180, "all 180 items round-trip")


func test_legacy_plain_json_save_loads_transparently_and_upgrades_on_resave() -> void:
	var store := SaveStore.new(_tmp_dir)
	var payload: Dictionary = _sample_world_save()
	var plain_json: String = JSON.stringify(payload, "", false, true)
	var plain_bytes: PackedByteArray = plain_json.to_utf8_buffer()

	var abs_legacy: String = store.describe_path("legacy_plain")
	DirAccess.make_dir_recursive_absolute(abs_legacy.get_base_dir())
	var wf := FileAccess.open(abs_legacy, FileAccess.WRITE)
	assert_true(wf != null, "open legacy plain JSON file for write")
	wf.store_string(plain_json)
	wf.close()

	var raw_before: PackedByteArray = FileAccess.get_file_as_bytes(abs_legacy)
	assert_false(SaveStore.is_gzip_bytes(raw_before), "legacy save on disk is plain UTF-8 JSON (no gzip magic)")
	assert_eq(raw_before.size(), plain_bytes.size(), "legacy file size matches uncompressed UTF-8 bytes")

	var loaded: Variant = store.read("legacy_plain")
	assert_true(loaded is Dictionary, "SaveStore.read loads legacy plain-text UTF-8 JSON transparently")
	var doc: Dictionary = loaded as Dictionary
	assert_eq(str(doc["player_name_vi"]), "Vạn Đạo Trường Sinh — Lâm Phong", "legacy Vietnamese UTF-8 preserved")
	assert_eq(Dictionary(doc["db"]["tables"]["people"]).size(), 220, "legacy people table intact")

	# Re-saving the same slot transparently upgrades it to gzip on disk
	assert_eq(store.write("legacy_plain", doc), OK, "re-saving legacy slot returns OK")
	var raw_after: PackedByteArray = FileAccess.get_file_as_bytes(abs_legacy)
	assert_true(SaveStore.is_gzip_bytes(raw_after), "re-saved slot upgraded to gzip (0x1F 0x8B)")
	assert_true(float(raw_after.size()) < float(raw_before.size()) * 0.25, "upgraded save < 25% of legacy plain size")
	var reloaded: Variant = store.read("legacy_plain")
	assert_true(reloaded is Dictionary and int((reloaded as Dictionary)["version"]) == 3, "upgraded save reloads cleanly")


func test_corrupt_gzip_leaves_file_untouched_and_orphan_gzip_swap_recovers() -> void:
	var store := SaveStore.new(_tmp_dir)
	var abs_root: String = ProjectSettings.globalize_path(_tmp_dir)
	DirAccess.make_dir_recursive_absolute(abs_root)

	# 1) Corrupt bytes with valid 0x1F 0x8B magic header -> returns null and leaves file untouched
	var corrupt_bytes := PackedByteArray([0x1F, 0x8B, 0x08, 0x00, 0xFF, 0xEE, 0xDD, 0xCC, 0x11, 0x22])
	var abs_corrupt: String = store.describe_path("corrupt_gz")
	var cf := FileAccess.open(abs_corrupt, FileAccess.WRITE)
	cf.store_buffer(corrupt_bytes)
	cf.close()

	assert_true(store.read("corrupt_gz") == null, "corrupt gzip payload returns null")
	assert_true(FileAccess.file_exists(abs_corrupt), "corrupt gzip file stays untouched on disk")
	assert_eq(FileAccess.get_file_as_bytes(abs_corrupt), corrupt_bytes, "corrupt gzip bytes completely unchanged")
	for f in DirAccess.get_files_at(abs_root):
		assert_false(f.contains(".corrupt."), "SaveStore never creates .corrupt quarantine files")

	# 2) Orphan gzipped <slot>.json.swap recovers cleanly on read()
	var payload: Dictionary = _sample_world_save()
	var gz_bytes: PackedByteArray = JSON.stringify(payload, "", false, true).to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP)
	assert_true(SaveStore.is_gzip_bytes(gz_bytes), "compressed orphan fixture has gzip header")
	var abs_orphan_dst: String = store.describe_path("orphan_gz")
	var abs_orphan_swap: String = abs_orphan_dst + ".swap"
	var sf := FileAccess.open(abs_orphan_swap, FileAccess.WRITE)
	sf.store_buffer(gz_bytes)
	sf.close()

	var recovered: Variant = store.read("orphan_gz")
	assert_true(recovered is Dictionary, "orphan gzipped .swap recovers and decompresses on read()")
	assert_eq(int((recovered as Dictionary)["version"]), 3, "recovered gzipped save data intact")
	assert_true(FileAccess.file_exists(abs_orphan_dst), "orphan .swap renamed back to .json")
	assert_false(FileAccess.file_exists(abs_orphan_swap), "recovered .swap no longer present")
