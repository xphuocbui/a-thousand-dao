extends DaoTestSuite
## Unit tests for Foundation DataRegistry & RatingWorkerPool snapshot contract (ADR-0012;
## AC-DC-01..05, AC-DC-12b, AC-DC-16, AC-DC-17, AC-DC-20, Probes #2 & #3).

var _tmp_dirs: Array[String] = []
var _seq: int = 0


func after_test() -> void:
	for dir_path in _tmp_dirs:
		_rm_tree(dir_path)
	_tmp_dirs.clear()


func _make_tmp_dir(tag: String) -> String:
	_seq += 1
	var p: String = ProjectSettings.globalize_path("user://test_data_reg_%d_%d_%d_%s" % [
		OS.get_process_id(), get_instance_id(), _seq, tag
	])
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


func test_load_dir_flat_json_skips_non_json_and_subdirs() -> void:
	var dir: String = _make_tmp_dir("flat")
	_write_text(dir.path_join("alpha_one.json"), '{"schema_version": 1, "k": 10}')
	_write_text(dir.path_join("beta_two.json"), '{"schema_version": 1, "name": "ok"}')
	_write_text(dir.path_join("notes.txt"), "not json")
	var sub: String = dir.path_join("l10n")
	DirAccess.make_dir_recursive_absolute(sub)
	_write_text(sub.path_join("nested.json"), '{"schema_version": 1, "x": 1}')

	var reg := DataRegistry.new()
	reg.errors.append("stale error")
	assert_true(reg.load_dir(dir), "clean directory loads")
	assert_true(reg.errors.is_empty(), "prior errors cleared")
	assert_true(reg.has_file("alpha_one"), "alpha_one loaded")
	assert_true(reg.has_file("beta_two"), "beta_two loaded")
	assert_eq(reg.get_file("alpha_one")["k"], 10.0, "alpha_one value")
	assert_eq(reg.get_file("beta_two")["name"], "ok", "beta_two value")
	assert_false(reg.has_file("notes"), "non-json skipped")
	assert_false(reg.has_file("nested"), "subdirectory json excluded (0-byte l10n rule)")


func test_load_dir_rejects_syntax_array_scalar_and_null_root() -> void:
	var dir: String = _make_tmp_dir("bad_roots")
	_write_text(dir.path_join("good.json"), '{"schema_version": 1, "ok": true}')
	_write_text(dir.path_join("bad_syntax.json"), '{"broken": [')
	_write_text(dir.path_join("bad_array.json"), '[1, 2, 3]')
	_write_text(dir.path_join("bad_scalar.json"), '42')
	_write_text(dir.path_join("null_root.json"), 'null')

	var reg := DataRegistry.new()
	assert_false(reg.load_dir(dir), "broken files fail load_dir")
	assert_true(reg.has_file("good"), "valid file still loaded in single pass")
	assert_eq(reg.get_file("good")["ok"], true, "valid file content intact")
	assert_false(reg.has_file("bad_syntax"), "bad_syntax excluded")
	assert_false(reg.has_file("bad_array"), "bad_array excluded")
	assert_false(reg.has_file("bad_scalar"), "bad_scalar excluded")
	assert_false(reg.has_file("null_root"), "null_root excluded (AC-DC-02b)")
	assert_eq(reg.errors.size(), 4, "all 4 errors accumulated")
	# Sorted deterministic order: bad_array, bad_scalar, bad_syntax, null_root
	assert_true(reg.errors[0].contains("bad_array.json") and reg.errors[0].contains("top level must be an object"), "error 0 bad_array")
	assert_true(reg.errors[1].contains("bad_scalar.json") and reg.errors[1].contains("top level must be an object"), "error 1 bad_scalar")
	assert_true(reg.errors[2].contains("bad_syntax.json"), "error 2 bad_syntax")
	assert_true(reg.errors[3].contains("null_root.json") and reg.errors[3].contains("top level must be an object"), "error 3 null_root")

	# load_json_file appends without clearing prior errors
	var missing_v: Variant = reg.load_json_file(dir.path_join("does_not_exist.json"))
	assert_true(missing_v == null, "missing file returns null")
	assert_eq(reg.errors.size(), 5, "load_json_file appends without clearing")
	assert_true(reg.errors[4].contains("cannot open"), "cannot open recorded")


func test_load_dir_empty_missing_and_non_json_only_dirs() -> void:
	var empty_dir: String = _make_tmp_dir("empty")
	var reg := DataRegistry.new()
	assert_false(reg.load_dir(empty_dir), "empty dir fails")
	assert_true(reg.errors.size() == 1 and reg.errors[0] == "No files found in %s" % empty_dir, "empty dir error message")

	var missing_dir: String = empty_dir.path_join("no_such_subdir")
	assert_false(reg.load_dir(missing_dir), "missing dir fails")
	assert_true(reg.errors.size() == 1 and reg.errors[0] == "No files found in %s" % missing_dir, "missing dir error message")

	var non_json_dir: String = _make_tmp_dir("non_json")
	_write_text(non_json_dir.path_join("readme.txt"), "hello")
	_write_text(non_json_dir.path_join("blob.bin"), "bin")
	assert_false(reg.load_dir(non_json_dir), "non-json-only dir fails (AC-DC-17)")
	assert_true(reg.errors.size() == 1 and reg.errors[0] == "No JSON files found in %s" % non_json_dir, "non-json-only error message")
	assert_true(reg.files().is_empty(), "files map remains empty")


func test_load_dir_clears_stale_files_on_reload() -> void:
	var dir_a: String = _make_tmp_dir("reload_a")
	var dir_b: String = _make_tmp_dir("reload_b")
	_write_text(dir_a.path_join("only_a.json"), '{"schema_version": 1}')
	_write_text(dir_b.path_join("only_b.json"), '{"schema_version": 1}')

	var reg := DataRegistry.new()
	assert_true(reg.load_dir(dir_a), "load dir_a")
	assert_true(reg.has_file("only_a"), "only_a loaded")
	assert_true(reg.load_dir(dir_b), "load dir_b")
	assert_true(reg.has_file("only_b"), "only_b loaded")
	assert_false(reg.has_file("only_a"), "stale only_a cleared (AC-DC-16)")


func test_schema_version_validation_sorted_errors_and_set_file_exemption() -> void:
	var dir: String = _make_tmp_dir("schema_ver")
	_write_text(dir.path_join("valid_int.json"), '{"schema_version": 1}')
	_write_text(dir.path_join("valid_float.json"), '{"schema_version": 2.0}')
	_write_text(dir.path_join("missing_sv.json"), '{"k": 1}')
	_write_text(dir.path_join("zero_sv.json"), '{"schema_version": 0}')
	_write_text(dir.path_join("neg_sv.json"), '{"schema_version": -1}')
	_write_text(dir.path_join("frac_sv.json"), '{"schema_version": 1.5}')
	_write_text(dir.path_join("str_sv.json"), '{"schema_version": "1"}')
	_write_text(dir.path_join("null_sv.json"), '{"schema_version": null}')
	_write_text(dir.path_join("huge_sv.json"), '{"schema_version": 9007199254740994}')

	var reg := DataRegistry.new()
	assert_false(reg.load_dir(dir), "invalid schema_version files fail load_dir")
	assert_true(reg.has_file("valid_int"), "schema_version 1 accepted")
	assert_true(reg.has_file("valid_float"), "schema_version 2.0 accepted")
	for bad_id in ["missing_sv", "zero_sv", "neg_sv", "frac_sv", "str_sv", "null_sv", "huge_sv"]:
		assert_false(reg.has_file(bad_id), "%s excluded" % bad_id)
	assert_eq(reg.errors.size(), 7, "exactly 7 schema_version errors")
	var expected_order: Array[String] = [
		"frac_sv.json", "huge_sv.json", "missing_sv.json", "neg_sv.json", "null_sv.json", "str_sv.json", "zero_sv.json"
	]
	for i in expected_order.size():
		assert_true(reg.errors[i].contains(expected_order[i]), "sorted error %d names %s (got %s)" % [i, expected_order[i], reg.errors[i]])
		assert_true(reg.errors[i].contains("missing or invalid schema_version (expected integer >= 1)"), "canonical schema_version message")

	# set_file() is exempt from schema_version for minimal unit fixtures
	reg.set_file("minimal_fixture", {"k": 1})
	assert_true(reg.has_file("minimal_fixture"), "set_file exempt from schema_version")
	assert_eq(reg.get_file("minimal_fixture")["k"], 1, "set_file stored value")


func test_is_json_int_boundaries() -> void:
	assert_true(DataRegistry.is_json_int(1), "int 1")
	assert_true(DataRegistry.is_json_int(1.0), "float 1.0")
	assert_true(DataRegistry.is_json_int(0), "int 0")
	assert_true(DataRegistry.is_json_int(-5.0), "float -5.0")
	assert_true(DataRegistry.is_json_int(9007199254740992), "int 2^53")
	assert_true(DataRegistry.is_json_int(-9007199254740992), "int -2^53")
	assert_true(DataRegistry.is_json_int(9007199254740992.0), "float 2^53")
	assert_false(DataRegistry.is_json_int(9007199254740993), "int 2^53+1 rejected")
	assert_false(DataRegistry.is_json_int(-9007199254740993), "int -(2^53+1) rejected")
	assert_false(DataRegistry.is_json_int(1e20), "float > 2^53 rejected")
	assert_false(DataRegistry.is_json_int(1.5), "fractional float rejected")
	assert_false(DataRegistry.is_json_int(NAN), "NAN rejected")
	assert_false(DataRegistry.is_json_int(INF), "INF rejected")
	assert_false(DataRegistry.is_json_int(-INF), "-INF rejected")
	assert_false(DataRegistry.is_json_int("1"), "string rejected")
	assert_false(DataRegistry.is_json_int(true), "bool rejected")
	assert_false(DataRegistry.is_json_int(null), "null rejected")


func test_provinces_and_world_history_version_headers() -> void:
	var bad_dir: String = _make_tmp_dir("bad_ver_headers")
	_write_text(bad_dir.path_join("provinces.json"), '{"schema_version": 1, "provinces_version": 0}')
	_write_text(bad_dir.path_join("world_history.json"), '{"schema_version": 1, "world_data_version": 0}')
	var reg := DataRegistry.new()
	assert_false(reg.load_dir(bad_dir), "zero provinces_version / world_data_version rejected")
	assert_eq(reg.errors.size(), 2, "both version header errors reported")
	assert_false(reg.has_file("provinces"), "provinces excluded")
	assert_false(reg.has_file("world_history"), "world_history excluded")

	var good_dir: String = _make_tmp_dir("good_ver_headers")
	_write_text(good_dir.path_join("provinces.json"), '{"schema_version": 1, "provinces_version": 2}')
	_write_text(good_dir.path_join("world_history.json"), '{"schema_version": 1, "world_data_version": 1}')
	assert_true(reg.load_dir(good_dir), "positive version headers accepted")
	assert_true(reg.has_file("provinces") and reg.has_file("world_history"), "both loaded")


func test_validate_json_value_and_set_file_rejects_non_json() -> void:
	var good := {
		"n": null, "b": true, "i": 42, "f": 3.5, "s": "ok",
		"arr": [1, {"nested": ["a", false, null]}]
	}
	assert_eq(DataRegistry.validate_json_value(good), "", "pure JSON tree valid")

	var bad_obj := {"deep": [{"leak": RefCounted.new()}]}
	var err_obj: String = DataRegistry.validate_json_value(bad_obj, "root")
	assert_true(err_obj != "" and err_obj.contains("root.deep[0].leak"), "nested RefCounted rejected with path: %s" % err_obj)

	var bad_vec := {"pos": Vector2(1, 2)}
	var err_vec: String = DataRegistry.validate_json_value(bad_vec, "root")
	assert_true(err_vec != "" and err_vec.contains("root.pos"), "Vector2 rejected")

	var bad_key := {123: "v"}
	var err_key: String = DataRegistry.validate_json_value(bad_key, "root")
	assert_true(err_key != "" and err_key.contains("non-string"), "integer dict key rejected")

	var reg := DataRegistry.new()
	assert_false(reg.has_file("missing"), "missing file check silent")
	reg.set_file("custom", {"k": 1})
	assert_eq(reg.get_file("custom")["k"], 1, "set_file stores value")
	reg.set_file("custom", {"k": 2})
	assert_eq(reg.get_file("custom")["k"], 2, "set_file overwrites value")
	reg.set_file("poison", bad_obj)
	assert_false(reg.has_file("poison"), "set_file refuses RefCounted payload")


func test_recursive_post_order_freeze_and_binary_roundtrip() -> void:
	var reg := DataRegistry.new()
	reg.set_file("cfg", {
		"flag": true,
		"nested": {"list": [{"depth": 3}, [10, 20]]}
	})
	# Pre-freeze mutation allowed
	reg.get_file("cfg")["flag"] = false
	assert_false(reg.is_frozen(), "not frozen before freeze()")

	reg.freeze()
	assert_true(reg.is_frozen(), "is_frozen() true after freeze()")
	reg.freeze()  # idempotent

	# Verify post-order recursive read-only at every depth (ADR-0012 Probe #2)
	assert_true(reg.files().is_read_only(), "outer _files read-only")
	var cfg: Dictionary = reg.get_file("cfg")
	assert_true(cfg.is_read_only(), "depth-1 dict read-only")
	var nested: Dictionary = cfg["nested"]
	assert_true(nested.is_read_only(), "depth-2 dict read-only")
	var list: Array = nested["list"]
	assert_true(list.is_read_only(), "depth-3 array read-only")
	assert_true((list[0] as Dictionary).is_read_only(), "depth-4 dict read-only")
	assert_true((list[1] as Array).is_read_only(), "depth-4 array read-only")

	# Calling duplicate(true) gives a mutable copy
	var copy: Dictionary = cfg.duplicate(true)
	assert_false(copy.is_read_only(), "duplicate(true) outer mutable")
	assert_false((copy["nested"] as Dictionary).is_read_only(), "duplicate(true) nested mutable")

	# Binary Variant round-trip (AC-DC-05 & Probe #2): store_var succeeds on frozen tree; get_var yields mutable copy
	var tmp_dir: String = _make_tmp_dir("bin_rt")
	var bin_path: String = tmp_dir.path_join("snap.bin")
	var wf := FileAccess.open(bin_path, FileAccess.WRITE)
	assert_true(wf != null, "open bin for write")
	var wrote: bool = wf.store_var(reg.files(), false)
	wf.flush()
	assert_eq(wf.get_error(), OK, "write error OK")
	wf.close()
	assert_true(wrote, "store_var(frozen, false) returns true")

	var rf := FileAccess.open(bin_path, FileAccess.READ)
	var loaded: Variant = rf.get_var(false)
	rf.close()
	assert_true(loaded is Dictionary, "loaded snapshot is Dictionary")
	assert_eq(DataRegistry.validate_json_value(loaded, "snap"), "", "loaded snapshot is pure JSON")
	assert_false((loaded as Dictionary).is_read_only(), "get_var(false) returns mutable container")

	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(loaded))
	gd.freeze()
	assert_eq(gd.file("cfg")["flag"], false, "in-memory mutation preserved across snapshot")
	assert_true((gd.file("cfg")["nested"] as Dictionary).is_read_only(), "re-frozen in worker")


func test_rating_worker_pool_prepare_validation_and_atomic_fault_injection() -> void:
	# 1. Object leak inside _files is refused before writing data.bin (Probe #3)
	var bad_reg := DataRegistry.from_files({"bad": {"obj": RefCounted.new()}})
	var bad_gd := GameData.new()
	bad_gd.registry = bad_reg
	var bad_pool := RatingWorkerPool.new(bad_gd, 1, 5.0)
	assert_false(bad_pool._prepare(), "_prepare rejects nested RefCounted")
	assert_eq(bad_pool._data_file, "", "_data_file stays empty on validation failure")

	# 2. Injected write failure removes .tmp and leaves _data_file empty (AC-DC-20)
	var reg := DataRegistry.new()
	reg.set_file("cfg", {"a": 1})
	var gd := GameData.new()
	gd.setup(reg)
	var fail_write_pool := RatingWorkerPool.new(gd, 1, 5.0)
	var observed_tmp: Array[String] = []
	fail_write_pool._write_var_fn = func(tmp_path: String, _payload: Variant) -> bool:
		observed_tmp.append(tmp_path)
		var f := FileAccess.open(tmp_path, FileAccess.WRITE)
		if f != null:
			f.store_string("partial")
			f.close()
		return false
	assert_false(fail_write_pool._prepare(), "_prepare returns false on write failure")
	assert_eq(fail_write_pool._data_file, "", "_data_file unset on write failure")
	assert_eq(observed_tmp.size(), 1, "write seam called once")
	assert_false(FileAccess.file_exists(observed_tmp[0]), "leftover .tmp deleted on write failure")

	# 3. Injected rename failure removes .tmp and leaves _data_file empty (AC-DC-20)
	var fail_ren_pool := RatingWorkerPool.new(gd, 1, 5.0)
	var ren_tmps: Array[String] = []
	fail_ren_pool._rename_fn = func(tmp_path: String, _dst: String) -> int:
		ren_tmps.append(tmp_path)
		return ERR_FILE_CANT_WRITE
	assert_false(fail_ren_pool._prepare(), "_prepare returns false on rename failure")
	assert_eq(fail_ren_pool._data_file, "", "_data_file unset on rename failure")
	assert_eq(ren_tmps.size(), 1, "rename seam called once")
	assert_false(FileAccess.file_exists(ren_tmps[0]), "leftover .tmp deleted on rename failure")

	# 4. Clean _prepare succeeds, writes data.bin atomically, freezes GameData, no leftover .tmp
	var ok_pool := RatingWorkerPool.new(gd, 1, 5.0)
	assert_true(ok_pool._prepare(), "_prepare succeeds cleanly")
	assert_true(ok_pool._data_file != "" and FileAccess.file_exists(ok_pool._data_file), "data.bin exists")
	assert_false(FileAccess.file_exists(ok_pool._data_file + ".tmp"), "no .tmp left behind")
	assert_true(gd.is_frozen(), "_prepare freezes GameData")
	_rm_tree(ok_pool._root)
