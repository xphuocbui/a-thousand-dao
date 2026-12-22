extends DaoTestSuite
## Unit tests for binary `TTDB` v2 (native key-interned + Zstd) & `TTDB` v1 (`var_to_bytes` + Zstd)
## saves, legacy backward compatibility, security hardening (`allow_objects = false`, zip-bomb & corrupt
## rejection), telemetry accuracy, lazy `WorldDB._event_index` rebuild on `from_dict`, and
## `WorldDB.sweep_dead_kids_index()`.

var _tmp_dir: String = ""
var _seq: int = 0


func before_test() -> void:
	_seq += 1
	_tmp_dir = "user://save_store_binary_unit_tmp_%d_%d" % [OS.get_process_id(), _seq]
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


static func _craft_ttdb_frame(raw_var: PackedByteArray, override_uncompressed_len: int = -1, version: int = 1) -> PackedByteArray:
	var compressed: PackedByteArray = raw_var.compress(FileAccess.COMPRESSION_ZSTD)
	var out := PackedByteArray()
	out.resize(SaveBinaryCodec.HEADER_SIZE)
	out[0] = SaveBinaryCodec.MAGIC_0
	out[1] = SaveBinaryCodec.MAGIC_1
	out[2] = SaveBinaryCodec.MAGIC_2
	out[3] = SaveBinaryCodec.MAGIC_3
	out[4] = version
	var ulen: int = raw_var.size() if override_uncompressed_len < 0 else override_uncompressed_len
	out.encode_u32(5, ulen)
	out.append_array(compressed)
	return out


static func _craft_ttdb_v2_frame(body_bytes: PackedByteArray, override_uncompressed_len: int = -1, flags: int = 1) -> PackedByteArray:
	var compressed: PackedByteArray = body_bytes.compress(FileAccess.COMPRESSION_ZSTD)
	var out := PackedByteArray()
	out.resize(SaveBinaryCodec.V2_HEADER_SIZE)
	out[0] = SaveBinaryCodec.MAGIC_0
	out[1] = SaveBinaryCodec.MAGIC_1
	out[2] = SaveBinaryCodec.MAGIC_2
	out[3] = SaveBinaryCodec.MAGIC_3
	out[4] = SaveBinaryCodec.FORMAT_VERSION_V2
	var ulen: int = body_bytes.size() if override_uncompressed_len < 0 else override_uncompressed_len
	out.encode_u32(5, ulen)
	out.encode_u32(9, flags)
	out.append_array(compressed)
	return out


static func _rich_payload() -> Dictionary:
	var people: Dictionary = {}
	for i in 120:
		var pid: String = "p_%04d" % i
		people[pid] = {
			"id": pid,
			"name": "Hàn Lập — Tu Sĩ #%d" % i,
			"realm": i % 6,
			"level": (i % 9) + 1,
			"alive": (i % 5) != 0,
			"age": 18.25 + float(i) * 0.75,
			"linh_thach": 1000 + i * 37,
			"tags": ["tu_si", "kiếm_tu", "kim", "chính_đạo"],
			"nested": {"a": [1, -2, 0, 3.141592653589793], "empty_d": {}, "empty_a": [], "nil": null},
		}
	return {
		"version": 3,
		"seed": "9007199254740993",
		"int64_pos": 9007199254740993,
		"int64_neg": -4242424242424242421,
		"zero_int": 0,
		"double_precise": 14.123456789012344,
		"neg_float": -0.000123456789,
		"flag_true": true,
		"flag_false": false,
		"nothing": null,
		"vi_text": "Vạn Đạo Trường Sinh — Đạo Đồ Huyền Môn (Tầng 9)",
		"zh_text": "万道长生 — 韩立",
		"empty_str": "",
		"co_duyen_used": {0: 2, 1: 5},
		"db": {"tables": {"people": people}},
	}


func test_ttdb_roundtrip_exact_equality_and_header_format() -> void:
	var store := SaveStore.new(_tmp_dir)
	store.write_format = SaveStore.FORMAT_TTDB
	var payload: Dictionary = _rich_payload()

	assert_eq(store.write("bin_slot", payload), OK, "TTDB write returns OK")
	var abs_path: String = store.describe_path("bin_slot")
	assert_true(FileAccess.file_exists(abs_path), "TTDB file exists on disk")
	assert_false(FileAccess.file_exists(abs_path + ".tmp"), "no leftover .tmp")
	assert_false(FileAccess.file_exists(abs_path + ".swap"), "no leftover .swap")

	var raw_disk: PackedByteArray = FileAccess.get_file_as_bytes(abs_path)
	var has_v2: bool = SaveBinaryCodec.has_native_v2()
	var expected_hdr: int = SaveBinaryCodec.V2_HEADER_SIZE if has_v2 else SaveBinaryCodec.HEADER_SIZE
	var expected_ver: int = SaveBinaryCodec.FORMAT_VERSION_V2 if has_v2 else SaveBinaryCodec.FORMAT_VERSION_V1
	assert_true(raw_disk.size() > expected_hdr, "on-disk file includes header + zstd payload")
	assert_eq(raw_disk[0], 0x54, "magic byte 0 == 'T'")
	assert_eq(raw_disk[1], 0x54, "magic byte 1 == 'T'")
	assert_eq(raw_disk[2], 0x44, "magic byte 2 == 'D'")
	assert_eq(raw_disk[3], 0x42, "magic byte 3 == 'B'")
	assert_eq(raw_disk[4], expected_ver, "format_version == %d" % expected_ver)
	assert_true(SaveStore.is_ttdb_bytes(raw_disk), "SaveStore.is_ttdb_bytes detects TTDB magic")
	assert_false(SaveStore.is_gzip_bytes(raw_disk), "TTDB bytes do not match gzip magic")

	# Default SaveStore (write_format = auto) transparently reads TTDB
	var reader := SaveStore.new(_tmp_dir)
	var loaded: Variant = reader.read("bin_slot")
	assert_true(loaded is Dictionary, "SaveStore.read decodes TTDB into Dictionary")
	assert_eq(loaded, payload, "TTDB roundtrip preserves exact deep equality")
	var doc: Dictionary = loaded as Dictionary
	assert_eq(typeof(doc["version"]), TYPE_INT, "int type preserved natively")
	assert_eq(int(doc["int64_pos"]), 9007199254740993, "64-bit positive int > 2^53 exact")
	assert_eq(int(doc["int64_neg"]), -4242424242424242421, "64-bit negative int exact")
	assert_eq(float(doc["double_precise"]), 14.123456789012344, "double precision float exact")
	assert_eq(str(doc["vi_text"]), "Vạn Đạo Trường Sinh — Đạo Đồ Huyền Môn (Tầng 9)", "Vietnamese Unicode exact")
	assert_eq(str(doc["zh_text"]), "万道长生 — 韩立", "CJK Unicode exact")
	assert_eq(doc["nothing"], null, "null preserved")
	assert_eq(doc["flag_true"], true, "true preserved")
	assert_eq(doc["flag_false"], false, "false preserved")
	assert_eq(Dictionary(doc["db"]["tables"]["people"]).size(), 120, "all 120 nested people preserved")

	# Explicit TTDB v1 backward-compatibility roundtrip via SaveBinaryCodec.encode() + SaveStore.read()
	var v1_enc: Dictionary = SaveBinaryCodec.encode(payload)
	assert_true(bool(v1_enc["ok"]), "explicit TTDB v1 encode succeeds")
	var v1_bytes: PackedByteArray = v1_enc["bytes"] as PackedByteArray
	assert_eq(v1_bytes[4], SaveBinaryCodec.FORMAT_VERSION_V1, "explicit SaveBinaryCodec.encode emits v1")
	assert_eq(SaveBinaryCodec.decode(v1_bytes), payload, "explicit TTDB v1 decode roundtrips identically")
	var v1_path: String = reader.describe_path("legacy_ttdb_v1")
	var v1f := FileAccess.open(v1_path, FileAccess.WRITE)
	v1f.store_buffer(v1_bytes)
	v1f.close()
	assert_eq(reader.read("legacy_ttdb_v1"), payload, "SaveStore.read transparently reads legacy TTDB v1")

	# Also verify use_binary_saves opt-in flag
	var bin_opt := SaveStore.new(_tmp_dir)
	bin_opt.use_binary_saves = true
	assert_eq(bin_opt.write("bin_opt_slot", payload), OK, "use_binary_saves write returns OK")
	assert_true(
		SaveStore.is_ttdb_bytes(FileAccess.get_file_as_bytes(bin_opt.describe_path("bin_opt_slot"))),
		"use_binary_saves writes TTDB header"
	)
	assert_eq(reader.read("bin_opt_slot"), payload, "use_binary_saves roundtrips identically")


func test_backward_compat_reads_legacy_gzip_json_and_plain_json() -> void:
	var payload: Dictionary = _rich_payload()
	# JSON stringifies integer dict keys, so remove int-keyed co_duyen_used for strict JSON check
	var json_payload: Dictionary = payload.duplicate(true)
	json_payload["co_duyen_used"] = {"0": 2}
	var json_text: String = JSON.stringify(json_payload, "", false, true)
	var gz_bytes: PackedByteArray = json_text.to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP)
	assert_true(SaveStore.is_gzip_bytes(gz_bytes), "fixture has gzip header 0x1F 0x8B")

	var abs_root: String = ProjectSettings.globalize_path(_tmp_dir)
	DirAccess.make_dir_recursive_absolute(abs_root)

	# 1) Legacy gzipped JSON (0x1F 0x8B)
	var gz_path: String = abs_root.path_join("legacy_gz.json")
	var fg := FileAccess.open(gz_path, FileAccess.WRITE)
	fg.store_buffer(gz_bytes)
	fg.close()

	# 2) Legacy plain JSON starting with '{'
	var plain_path: String = abs_root.path_join("legacy_plain.json")
	var fp := FileAccess.open(plain_path, FileAccess.WRITE)
	fp.store_string(json_text)
	fp.close()

	# 3) Legacy plain JSON starting with leading whitespace before '{'
	var ws_path: String = abs_root.path_join("legacy_ws.json")
	var fw := FileAccess.open(ws_path, FileAccess.WRITE)
	fw.store_string("  \n\t" + json_text)
	fw.close()

	var reader := SaveStore.new(_tmp_dir)
	reader.write_format = SaveStore.FORMAT_TTDB
	for slot_name in ["legacy_gz", "legacy_plain", "legacy_ws"]:
		var loaded: Variant = reader.read(slot_name)
		assert_true(loaded is Dictionary, "%s loads cleanly via TTDB-configured SaveStore" % slot_name)
		var doc: Dictionary = loaded as Dictionary
		assert_eq(int(doc["version"]), 3, "%s version intact" % slot_name)
		assert_eq(str(doc["vi_text"]), str(json_payload["vi_text"]), "%s Vietnamese text intact" % slot_name)
		assert_eq(Dictionary(doc["db"]["tables"]["people"]).size(), 120, "%s people table intact" % slot_name)

	# Explicit FORMAT_JSON writes plain JSON even when compress_saves = true
	var json_writer := SaveStore.new(_tmp_dir)
	json_writer.write_format = SaveStore.FORMAT_JSON
	assert_eq(json_writer.write("explicit_json", json_payload), OK, "FORMAT_JSON write returns OK")
	var raw_plain: PackedByteArray = FileAccess.get_file_as_bytes(json_writer.describe_path("explicit_json"))
	assert_false(SaveStore.is_ttdb_bytes(raw_plain), "FORMAT_JSON is not TTDB")
	assert_false(SaveStore.is_gzip_bytes(raw_plain), "FORMAT_JSON is not gzip")
	assert_eq(raw_plain[0], 0x7B, "FORMAT_JSON starts with '{'")


func test_zip_bomb_header_rejection_before_decompression() -> void:
	var store := SaveStore.new(_tmp_dir)
	var small_raw: PackedByteArray = var_to_bytes({"k": "v"})

	# 1) Header claims > 256 MiB (default MAX_DECOMPRESSED_READ_BYTES) -> rejected BEFORE decompress()
	var huge_frame: PackedByteArray = _craft_ttdb_frame(small_raw, SaveStore.MAX_DECOMPRESSED_READ_BYTES + 4)
	assert_true(
		SaveBinaryCodec.decode(huge_frame) == null,
		"SaveBinaryCodec.decode rejects uncompressed_len > 256 MiB"
	)

	# 2) Custom per-instance cap: header claims 8192 B while cap is 4096 B -> rejected cleanly
	var abs_root: String = ProjectSettings.globalize_path(_tmp_dir)
	DirAccess.make_dir_recursive_absolute(abs_root)
	var bomb_path: String = store.describe_path("zip_bomb")
	var bomb_bytes: PackedByteArray = _craft_ttdb_frame(small_raw, 8192)
	var bf := FileAccess.open(bomb_path, FileAccess.WRITE)
	bf.store_buffer(bomb_bytes)
	bf.close()

	var tight_reader := SaveStore.new(_tmp_dir)
	tight_reader.max_decompressed_read_bytes = 4096
	assert_true(tight_reader.read("zip_bomb") == null, "SaveStore.read rejects zip-bomb header exceeding custom cap")
	assert_eq(FileAccess.get_file_as_bytes(bomb_path), bomb_bytes, "zip-bomb file left untouched on disk")

	# 3) Header claims slightly LARGER than actual decompressed output (mismatch) -> rejected
	var inflated_header: PackedByteArray = _craft_ttdb_frame(small_raw, small_raw.size() + 64)
	assert_true(
		SaveBinaryCodec.decode(inflated_header) == null,
		"rejects TTDB frame whose header uncompressed_len > actual decompressed size"
	)

	# 4) Header claims SMALLER than actual decompressed output -> rejected
	var shrunk_header: PackedByteArray = _craft_ttdb_frame(small_raw, 4)
	assert_true(
		SaveBinaryCodec.decode(shrunk_header) == null,
		"rejects TTDB frame whose header uncompressed_len < actual decompressed size"
	)


func test_corrupt_truncated_and_bad_version_rejection_plus_swap_recovery() -> void:
	var store := SaveStore.new(_tmp_dir)
	var abs_root: String = ProjectSettings.globalize_path(_tmp_dir)
	DirAccess.make_dir_recursive_absolute(abs_root)

	var valid_enc: Dictionary = SaveBinaryCodec.encode({"ok": true, "n": 42})
	assert_true(bool(valid_enc["ok"]), "valid encode succeeds")
	var valid_bytes: PackedByteArray = valid_enc["bytes"]

	var bad_cases: Dictionary = {
		"trunc_4": PackedByteArray([0x54, 0x54, 0x44, 0x42]),
		"trunc_5": PackedByteArray([0x54, 0x54, 0x44, 0x42, 0x01]),
		"trunc_8": valid_bytes.slice(0, 8),
		"trunc_9_empty_body": valid_bytes.slice(0, 9),
		"trunc_mid_body": valid_bytes.slice(0, valid_bytes.size() - 3),
		"bad_ver_0": _craft_ttdb_frame(var_to_bytes({"a": 1}), -1, 0),
		"bad_ver_2": _craft_ttdb_frame(var_to_bytes({"a": 1}), -1, 2),
		"unaligned_len": _craft_ttdb_frame(var_to_bytes({"a": 1}), 7, 1),
		"zero_len": _craft_ttdb_frame(var_to_bytes({"a": 1}), 0, 1),
		"corrupt_zstd": PackedByteArray([0x54, 0x54, 0x44, 0x42, 0x01, 0x10, 0x00, 0x00, 0x00, 0xFF, 0xEE, 0xDD, 0xCC]),
		"non_dict_array_root": _craft_ttdb_frame(var_to_bytes([1, 2, 3])),
		"non_dict_int_root": _craft_ttdb_frame(var_to_bytes(12345)),
		"non_dict_str_root": _craft_ttdb_frame(var_to_bytes("hello")),
	}
	for case_name in bad_cases:
		var raw: PackedByteArray = bad_cases[case_name]
		assert_true(SaveBinaryCodec.decode(raw) == null, "decode rejects %s" % case_name)
		var slot_path: String = store.describe_path(case_name)
		var wf := FileAccess.open(slot_path, FileAccess.WRITE)
		wf.store_buffer(raw)
		wf.close()
		assert_true(store.read(case_name) == null, "SaveStore.read returns null for %s" % case_name)
		assert_eq(FileAccess.get_file_as_bytes(slot_path), raw, "%s file untouched on disk" % case_name)
	for f in DirAccess.get_files_at(abs_root):
		assert_false(f.contains(".corrupt."), "never creates .corrupt quarantine files")

	# Orphan TTDB <slot>.json.swap recovers cleanly on read()
	var swap_dst: String = store.describe_path("orphan_ttdb")
	var sf := FileAccess.open(swap_dst + ".swap", FileAccess.WRITE)
	sf.store_buffer(valid_bytes)
	sf.close()
	var recovered: Variant = store.read("orphan_ttdb")
	assert_true(recovered is Dictionary and int((recovered as Dictionary)["n"]) == 42, "orphan TTDB .swap recovers cleanly")
	assert_true(FileAccess.file_exists(swap_dst), "orphan TTDB .swap promoted to .json")
	assert_false(FileAccess.file_exists(swap_dst + ".swap"), "recovered .swap removed")


func test_allow_objects_false_security_enforcement() -> void:
	var store := SaveStore.new(_tmp_dir)
	var obj := RefCounted.new()

	# 1) Encode side rejects non-Dictionary root and any embedded TYPE_OBJECT
	assert_false(bool(SaveBinaryCodec.encode([1, 2, 3])["ok"]), "encode rejects Array root")
	assert_false(bool(SaveBinaryCodec.encode(obj)["ok"]), "encode rejects bare Object root")
	assert_false(bool(SaveBinaryCodec.encode({"obj": obj})["ok"]), "encode rejects direct Object value")
	assert_false(bool(SaveBinaryCodec.encode({"nested": [{"deep": obj}]})["ok"]), "encode rejects deeply nested Object")
	assert_eq(store.write_binary("bad_obj", {"obj": obj}), ERR_INVALID_DATA, "write_binary rejects Object payload")
	assert_false(FileAccess.file_exists(store.describe_path("bad_obj")), "rejected write creates no file")

	# 2) Decode side rejects crafted TTDB containing full serialized Object (var_to_bytes_with_objects)
	var full_obj_frame: PackedByteArray = _craft_ttdb_frame(var_to_bytes_with_objects({"obj": obj}))
	assert_true(SaveBinaryCodec.decode(full_obj_frame) == null, "decode rejects var_to_bytes_with_objects dict payload")

	var bare_obj_frame: PackedByteArray = _craft_ttdb_frame(var_to_bytes_with_objects(obj))
	assert_true(SaveBinaryCodec.decode(bare_obj_frame) == null, "decode rejects bare serialized Object")

	# 3) Decode side rejects crafted TTDB containing EncodedObjectAsID (var_to_bytes on dict with Object)
	var raw_id: PackedByteArray = var_to_bytes({"nested": [obj]})
	var id_obj_frame: PackedByteArray = _craft_ttdb_frame(raw_id)
	assert_true(SaveBinaryCodec.decode(id_obj_frame) == null, "decode rejects nested EncodedObjectAsID")

	# 4) Bit-17 mutated EncodedObjectAsID header (0x00030018) still decodes to TYPE_OBJECT under raw
	# bytes_to_var(), so unconditional _contains_object(decoded) must reject it on both decode() and SaveStore.read().
	var raw_id_bit17: PackedByteArray = raw_id.duplicate()
	var id_words: PackedInt32Array = raw_id_bit17.to_int32_array()
	var hdr_idx: int = id_words.find(0x00010018)
	assert_true(hdr_idx != -1, "precondition: var_to_bytes emitted EncodedObjectAsID header 0x00010018")
	raw_id_bit17.encode_u32(hdr_idx * 4, 0x00030018)
	assert_eq(raw_id_bit17.to_int32_array().find(0x00010018), -1, "precondition: bit-17 header evades exact 0x00010018 scan")
	var raw_bit17_var: Variant = bytes_to_var(raw_id_bit17)
	assert_true(
		raw_bit17_var is Dictionary and typeof(((raw_bit17_var as Dictionary)["nested"] as Array)[0]) == TYPE_OBJECT,
		"precondition: bit-17 header 0x00030018 still decodes to TYPE_OBJECT under bytes_to_var"
	)
	var bit17_obj_frame: PackedByteArray = _craft_ttdb_frame(raw_id_bit17)
	assert_true(
		SaveBinaryCodec.decode(bit17_obj_frame) == null,
		"decode rejects bit-17 mutated EncodedObjectAsID (0x00030018)"
	)

	# 5) Dictionary key containing nested Object is rejected by both encode() and decode().
	var key_obj_dict: Dictionary = {[obj]: 1}
	assert_false(bool(SaveBinaryCodec.encode(key_obj_dict)["ok"]), "encode rejects Object nested inside Dictionary key")
	var key_obj_frame: PackedByteArray = _craft_ttdb_frame(var_to_bytes(key_obj_dict))
	assert_true(SaveBinaryCodec.decode(key_obj_frame) == null, "decode rejects Object nested inside Dictionary key")

	# Also verify SaveStore.read refuses all crafted object files on disk
	var abs_root: String = ProjectSettings.globalize_path(_tmp_dir)
	DirAccess.make_dir_recursive_absolute(abs_root)
	for pair in [
		["obj_full", full_obj_frame],
		["obj_id", id_obj_frame],
		["obj_id_bit17", bit17_obj_frame],
		["obj_key", key_obj_frame],
	]:
		var p: String = store.describe_path(str(pair[0]))
		var wf := FileAccess.open(p, FileAccess.WRITE)
		wf.store_buffer(pair[1] as PackedByteArray)
		wf.close()
		assert_true(store.read(str(pair[0])) == null, "SaveStore.read refuses %s" % str(pair[0]))


func test_telemetry_byte_counts_and_size_warnings_accuracy() -> void:
	var payload: Dictionary = _rich_payload()
	var expected_raw_len: int = var_to_bytes(payload).size()
	var has_v2: bool = SaveBinaryCodec.has_native_v2()

	var writer := SaveStore.new(_tmp_dir)
	assert_eq(writer.write_binary("telemetry_slot", payload), OK, "write_binary succeeds")
	var disk_bytes: PackedByteArray = FileAccess.get_file_as_bytes(writer.describe_path("telemetry_slot"))
	if has_v2:
		assert_eq(disk_bytes[4], SaveBinaryCodec.FORMAT_VERSION_V2, "write_binary writes TTDB v2 when native v2 is available")
		assert_true(
			writer.last_write_uncompressed_bytes > 0 and writer.last_write_uncompressed_bytes < expected_raw_len,
			"TTDB v2 key-interned uncompressed bytes (%d) < var_to_bytes() length (%d)" % [
				writer.last_write_uncompressed_bytes, expected_raw_len
			]
		)
	else:
		assert_eq(disk_bytes[4], SaveBinaryCodec.FORMAT_VERSION_V1, "write_binary falls back to TTDB v1 without native v2")
		assert_eq(
			writer.last_write_uncompressed_bytes,
			expected_raw_len,
			"last_write_uncompressed_bytes matches exact var_to_bytes() length"
		)
	assert_eq(
		writer.last_write_stored_bytes,
		disk_bytes.size(),
		"last_write_stored_bytes matches exact on-disk TTDB byte count"
	)
	assert_true(
		writer.last_write_stored_bytes < writer.last_write_uncompressed_bytes / 2,
		"Zstd compresses world-like binary payload by >2x (%d -> %d B)" % [
			writer.last_write_uncompressed_bytes, writer.last_write_stored_bytes
		]
	)
	assert_eq(writer.last_write_size_warning, "", "no warning emitted below thresholds")

	# Verify force_gdscript fallback writes TTDB v1 with exact var_to_bytes() uncompressed telemetry.
	var prev_force: bool = WorldSimBackend.force_gdscript
	WorldSimBackend.force_gdscript = true
	var fb_writer := SaveStore.new(_tmp_dir)
	var fb_err: int = fb_writer.write_binary("telemetry_v1_fallback", payload)
	var fb_disk: PackedByteArray = FileAccess.get_file_as_bytes(fb_writer.describe_path("telemetry_v1_fallback"))
	WorldSimBackend.force_gdscript = prev_force
	assert_eq(fb_err, OK, "force_gdscript write_binary falls back cleanly")
	assert_eq(fb_disk[4], SaveBinaryCodec.FORMAT_VERSION_V1, "force_gdscript writes TTDB v1 header")
	assert_eq(
		fb_writer.last_write_uncompressed_bytes,
		expected_raw_len,
		"force_gdscript last_write_uncompressed_bytes matches exact var_to_bytes() length"
	)
	assert_eq(fb_writer.last_write_stored_bytes, fb_disk.size(), "force_gdscript stored_bytes matches disk file")

	# 50% threshold warning accuracy
	var warn_writer := SaveStore.new(_tmp_dir)
	warn_writer.write_warn_decompressed_bytes = 512
	warn_writer.max_decompressed_read_bytes = expected_raw_len * 4
	assert_eq(warn_writer.write_binary("telemetry_warn", payload), OK, "write succeeds with warning")
	assert_true(warn_writer.last_write_size_warning.contains("50%"), "50% size warning recorded")

	# Split compressed vs decompressed read caps on TTDB
	var split_reader := SaveStore.new(_tmp_dir)
	split_reader.max_compressed_read_bytes = writer.last_write_stored_bytes + 64
	split_reader.max_decompressed_read_bytes = writer.last_write_uncompressed_bytes + 64
	assert_true(split_reader.read("telemetry_slot") is Dictionary, "split cap allows valid TTDB load")

	var tight_raw_reader := SaveStore.new(_tmp_dir)
	tight_raw_reader.max_compressed_read_bytes = writer.last_write_stored_bytes - 1
	assert_true(tight_raw_reader.read("telemetry_slot") == null, "rejects TTDB file exceeding max_compressed_read_bytes")


func test_ttdb_v2_roundtrip_and_security() -> void:
	var store := SaveStore.new(_tmp_dir)
	var prev_force: bool = WorldSimBackend.force_gdscript
	var obj := RefCounted.new()

	var p_bytes := PackedByteArray([0, 1, 127, 255])
	var p_i32 := PackedInt32Array([-2147483648, 0, 42, 2147483647])
	var p_i64 := PackedInt64Array([-4242424242424242421, 0, 9007199254740993])
	var p_f32 := PackedFloat32Array([-1.5, 0.0, 3.25])
	var p_f64 := PackedFloat64Array([-0.000123456789, 0.0, 14.123456789012344])
	var p_str := PackedStringArray(["", "Hàn Lập", "万道长生"])
	var p_v2 := PackedVector2Array([Vector2(-1.5, 2.25), Vector2(0.0, 9.0)])
	var p_v3 := PackedVector3Array([Vector3(1.0, -2.0, 3.5)])
	var p_col := PackedColorArray([Color(0.25, 0.5, 0.75, 1.0)])
	var p_v4 := PackedVector4Array([Vector4(1.0, 2.0, 3.0, 4.0)])

	var ordered_str_dict: Dictionary = {"z_key": 1, "a_key": 2, "m_key": 3, "b_key": 4}
	var ordered_mixed_dict: Dictionary = {2: "two", 0: "zero", 1: "one", &"sn_k": "name_val"}
	var rich_v2: Dictionary = {
		"int_zero": 0,
		"float_zero": 0.0,
		"int_one": 1,
		"float_one": 1.0,
		"int_small": 42,
		"float_small": 42.0,
		"int64_pos": 9007199254740993,
		"int64_neg": -4242424242424242421,
		"double_precise": 14.123456789012344,
		"str_val": "Hàn Lập — Tu Sĩ",
		"str_empty": "",
		"sn_val": &"realm_nguyen_anh",
		"sn_empty": &"",
		"p_bytes": p_bytes,
		"p_i32": p_i32,
		"p_i64": p_i64,
		"p_f32": p_f32,
		"p_f64": p_f64,
		"p_str": p_str,
		"p_v2": p_v2,
		"p_v3": p_v3,
		"p_col": p_col,
		"p_v4": p_v4,
		"ordered_str": ordered_str_dict,
		"ordered_mixed": ordered_mixed_dict,
		"rich": _rich_payload(),
	}

	var enc: Dictionary = SaveBinaryCodec.encode_v2(rich_v2)
	assert_true(bool(enc["ok"]), "encode_v2 succeeds on rich typed payload")
	var raw_v2: PackedByteArray = enc["bytes"] as PackedByteArray
	var has_v2: bool = SaveBinaryCodec.has_native_v2()

	if not has_v2:
		# Graceful v1 fallback when native world_core v2 is unavailable
		assert_eq(raw_v2[4], SaveBinaryCodec.FORMAT_VERSION_V1, "encode_v2 falls back to v1 when native v2 absent")
		assert_eq(SaveBinaryCodec.decode(raw_v2), rich_v2, "v1 fallback roundtrips identically")
		return

	# Native TTDB v2 header and roundtrip fidelity
	assert_true(raw_v2.size() > SaveBinaryCodec.V2_HEADER_SIZE, "TTDB v2 frame includes 13-byte header + body")
	assert_eq(raw_v2[4], SaveBinaryCodec.FORMAT_VERSION_V2, "encode_v2 emits format version 2")
	assert_eq(raw_v2.decode_u32(5), int(enc["uncompressed_bytes"]), "v2 header uncompressed_len matches telemetry")
	assert_eq(raw_v2.decode_u32(9), 1, "v2 header flags == 1 (Zstd)")
	assert_eq(SaveBinaryCodec.decode(raw_v2) is Dictionary, true, "decode handles TTDB v2")

	var loaded: Dictionary = SaveBinaryCodec.decode(raw_v2) as Dictionary
	assert_eq(typeof(loaded["int_zero"]), TYPE_INT, "v2 preserves int 0")
	assert_eq(typeof(loaded["float_zero"]), TYPE_FLOAT, "v2 preserves float 0.0")
	assert_eq(typeof(loaded["int_one"]), TYPE_INT, "v2 preserves int 1")
	assert_eq(typeof(loaded["float_one"]), TYPE_FLOAT, "v2 preserves float 1.0")
	assert_eq(typeof(loaded["int_small"]), TYPE_INT, "v2 preserves int 42")
	assert_eq(typeof(loaded["float_small"]), TYPE_FLOAT, "v2 preserves float 42.0")
	assert_eq(int(loaded["int64_pos"]), 9007199254740993, "v2 preserves 64-bit positive int")
	assert_eq(int(loaded["int64_neg"]), -4242424242424242421, "v2 preserves 64-bit negative int")
	assert_eq(float(loaded["double_precise"]), 14.123456789012344, "v2 preserves double precision float")
	assert_eq(typeof(loaded["str_val"]), TYPE_STRING, "v2 preserves String type")
	assert_eq(str(loaded["str_val"]), "Hàn Lập — Tu Sĩ", "v2 preserves UTF-8 String value")
	assert_eq(typeof(loaded["str_empty"]), TYPE_STRING, "v2 preserves empty String type")
	assert_eq(typeof(loaded["sn_val"]), TYPE_STRING_NAME, "v2 preserves StringName type")
	assert_eq(loaded["sn_val"], &"realm_nguyen_anh", "v2 preserves StringName value")
	assert_eq(typeof(loaded["sn_empty"]), TYPE_STRING_NAME, "v2 preserves empty StringName type")
	assert_eq(loaded["p_bytes"], p_bytes, "v2 preserves PackedByteArray")
	assert_eq(loaded["p_i32"], p_i32, "v2 preserves PackedInt32Array")
	assert_eq(loaded["p_i64"], p_i64, "v2 preserves PackedInt64Array")
	assert_eq(loaded["p_f32"], p_f32, "v2 preserves PackedFloat32Array")
	assert_eq(loaded["p_f64"], p_f64, "v2 preserves PackedFloat64Array")
	assert_eq(loaded["p_str"], p_str, "v2 preserves PackedStringArray")
	assert_eq(loaded["p_v2"], p_v2, "v2 preserves PackedVector2Array")
	assert_eq(loaded["p_v3"], p_v3, "v2 preserves PackedVector3Array")
	assert_eq(loaded["p_col"], p_col, "v2 preserves PackedColorArray")
	assert_eq(loaded["p_v4"], p_v4, "v2 preserves PackedVector4Array")
	assert_eq((loaded["ordered_str"] as Dictionary).keys(), ordered_str_dict.keys(), "v2 preserves string-key dict insertion order")
	assert_eq((loaded["ordered_mixed"] as Dictionary).keys(), ordered_mixed_dict.keys(), "v2 preserves mixed-key dict insertion order")
	assert_eq(typeof((loaded["ordered_mixed"] as Dictionary).keys()[3]), TYPE_STRING_NAME, "v2 preserves StringName key type in mixed dict")

	# Security: non-Dictionary roots, Objects (value & Dict key), cycles, and depth >= 1024
	assert_false(bool(SaveBinaryCodec.encode_v2([1, 2, 3])["ok"]), "encode_v2 rejects Array root")
	assert_false(bool(SaveBinaryCodec.encode_v2(42)["ok"]), "encode_v2 rejects int root")
	assert_false(bool(SaveBinaryCodec.encode_v2(obj)["ok"]), "encode_v2 rejects Object root")
	assert_false(bool(SaveBinaryCodec.encode_v2({"obj": obj})["ok"]), "encode_v2 rejects direct Object value")
	assert_false(bool(SaveBinaryCodec.encode_v2({"nested": [{"deep": obj}]})["ok"]), "encode_v2 rejects nested Object")
	assert_false(bool(SaveBinaryCodec.encode_v2({obj: 1})["ok"]), "encode_v2 rejects direct Object Dict key")
	assert_false(bool(SaveBinaryCodec.encode_v2({[obj]: 1})["ok"]), "encode_v2 rejects nested Object in Dict key")
	assert_eq(store.write_binary("v2_bad_obj", {"obj": obj}), ERR_INVALID_DATA, "write_binary rejects Object via v2")
	assert_false(FileAccess.file_exists(store.describe_path("v2_bad_obj")), "rejected v2 write creates no file")

	var cyc_arr: Array = []
	cyc_arr.append(cyc_arr)
	var cyc_dict: Dictionary = {}
	cyc_dict["self"] = cyc_dict
	var cyc_mut_a: Array = []
	var cyc_mut_d: Dictionary = {"a": cyc_mut_a}
	cyc_mut_a.append(cyc_mut_d)
	assert_false(bool(SaveBinaryCodec.encode_v2({"c": cyc_arr})["ok"]), "encode_v2 rejects cyclic Array")
	assert_false(bool(SaveBinaryCodec.encode_v2(cyc_dict)["ok"]), "encode_v2 rejects cyclic Dictionary")
	assert_false(bool(SaveBinaryCodec.encode_v2(cyc_mut_d)["ok"]), "encode_v2 rejects mutually cyclic containers")
	cyc_arr.clear()
	cyc_dict.clear()
	cyc_mut_a.clear()
	cyc_mut_d.clear()

	# Depth >= 1024 rejected
	var deep_root: Dictionary = {}
	var cur: Dictionary = deep_root
	for _i in 1025:
		var nxt: Dictionary = {}
		cur["k"] = nxt
		cur = nxt
	assert_false(bool(SaveBinaryCodec.encode_v2(deep_root)["ok"]), "encode_v2 rejects depth >= 1024")
	assert_eq(store.write_binary("v2_too_deep", deep_root), ERR_INVALID_DATA, "write_binary rejects depth >= 1024")

	# Zip-bomb, mismatched length, bad flags, bad body magic, truncated, and corrupt Zstd rejection
	var small_enc: Dictionary = SaveBinaryCodec.encode_v2({"k": "v"})
	assert_true(bool(small_enc["ok"]), "small encode_v2 succeeds")
	var small_v2: PackedByteArray = small_enc["bytes"] as PackedByteArray
	var small_ulen: int = int(small_enc["uncompressed_bytes"])
	var small_body: PackedByteArray = small_v2.slice(SaveBinaryCodec.V2_HEADER_SIZE).decompress(small_ulen, FileAccess.COMPRESSION_ZSTD)
	assert_eq(small_body.size(), small_ulen, "precondition: extracted TKV2 body")
	assert_eq(small_body[0], SaveBinaryCodec.V2_BODY_MAGIC_0, "body magic 'T'")
	assert_eq(small_body[1], SaveBinaryCodec.V2_BODY_MAGIC_1, "body magic 'K'")
	assert_eq(small_body[2], SaveBinaryCodec.V2_BODY_MAGIC_2, "body magic 'V'")
	assert_eq(small_body[3], SaveBinaryCodec.V2_BODY_MAGIC_3, "body magic '2'")

	assert_true(
		SaveBinaryCodec.decode(_craft_ttdb_v2_frame(small_body, SaveStore.MAX_DECOMPRESSED_READ_BYTES + 4)) == null,
		"decode rejects v2 zip-bomb > 256 MiB"
	)
	assert_true(
		SaveBinaryCodec.decode(_craft_ttdb_v2_frame(small_body, 8192), 4096) == null,
		"decode rejects v2 zip-bomb exceeding custom cap"
	)
	assert_true(
		SaveBinaryCodec.decode(_craft_ttdb_v2_frame(small_body, small_ulen + 16)) == null,
		"decode rejects v2 mismatched uncompressed_len > actual"
	)
	assert_true(
		SaveBinaryCodec.decode(_craft_ttdb_v2_frame(small_body, small_ulen - 1)) == null,
		"decode rejects v2 mismatched uncompressed_len < actual"
	)
	assert_true(
		SaveBinaryCodec.decode(_craft_ttdb_v2_frame(small_body, -1, 0x10)) == null,
		"decode rejects v2 unknown flag bit 0x10"
	)
	assert_true(
		SaveBinaryCodec.decode(_craft_ttdb_v2_frame(small_body, -1, 0x08)) == null,
		"decode rejects v2 unsupported checksum flag bit 0x08"
	)
	assert_true(
		SaveBinaryCodec.decode(_craft_ttdb_v2_frame(small_body, -1, 0x02)) == null,
		"decode rejects v2 unsupported compression mode 0x02"
	)
	var bad_magic_body: PackedByteArray = small_body.duplicate()
	bad_magic_body[0] = 0x58 # 'X'
	assert_true(
		SaveBinaryCodec.decode(_craft_ttdb_v2_frame(bad_magic_body)) == null,
		"decode rejects v2 body without TKV2 magic"
	)
	for trunc_len in [4, 8, 12, 13, small_v2.size() - 3]:
		assert_true(
			SaveBinaryCodec.decode(small_v2.slice(0, trunc_len)) == null,
			"decode rejects truncated v2 frame of length %d" % trunc_len
		)
	var corrupt_v2: PackedByteArray = PackedByteArray([
		0x54, 0x54, 0x44, 0x42, 0x02,
		0x10, 0x00, 0x00, 0x00,
		0x01, 0x00, 0x00, 0x00,
		0xFF, 0xEE, 0xDD, 0xCC,
	])
	assert_true(SaveBinaryCodec.decode(corrupt_v2) == null, "decode rejects corrupt Zstd v2 payload")

	# On-disk SaveStore.read rejects v2 zip-bomb exceeding custom cap
	var bomb_v2_path: String = store.describe_path("zip_bomb_v2")
	assert_eq(
		DirAccess.make_dir_recursive_absolute(bomb_v2_path.get_base_dir()),
		OK,
		"creates parent directory for %s" % bomb_v2_path
	)
	var bf := FileAccess.open(bomb_v2_path, FileAccess.WRITE)
	assert_true(bf != null, "opens %s for writing" % bomb_v2_path)
	if bf != null:
		bf.store_buffer(_craft_ttdb_v2_frame(small_body, 8192))
		bf.close()
	var tight_reader := SaveStore.new(_tmp_dir)
	tight_reader.max_decompressed_read_bytes = 4096
	assert_true(tight_reader.read("zip_bomb_v2") == null, "SaveStore.read rejects v2 zip-bomb exceeding custom cap")

	# With force_gdscript = true, decode returns null on v2 frames and encode_v2 falls back to v1
	WorldSimBackend.force_gdscript = true
	var v2_decode_forced: Variant = SaveBinaryCodec.decode(raw_v2)
	var fb_enc: Dictionary = SaveBinaryCodec.encode_v2({"k": "v"})
	WorldSimBackend.force_gdscript = prev_force
	assert_true(v2_decode_forced == null, "decode returns null for TTDB v2 when force_gdscript is true")
	assert_true(bool(fb_enc["ok"]), "encode_v2 falls back to v1 when force_gdscript is true")
	assert_eq((fb_enc["bytes"] as PackedByteArray)[4], SaveBinaryCodec.FORMAT_VERSION_V1, "force_gdscript fallback emits v1")


static func _append_varuint(buf: PackedByteArray, val: int) -> void:
	var v: int = val
	while v >= 0x80:
		buf.append((v & 0x7F) | 0x80)
		v >>= 7
	buf.append(v)


func test_ttdb_v2_rejects_nested_container_oom_bombs() -> void:
	# REV-OPUS P1-2: deeply nested OP_ARRAY / OP_DICT / OP_DICT_STRKEYS with large counts backed by
	# a single shared run of trailing 0x00 (OP_NIL) bytes compress into tiny (~57 B) TTDB v2 Zstd
	# frames. Without a shared remaining-node budget, 1022 nested OP_ARRAY(100000) calls allocate
	# ~102.2M Variant slots (~2.4 GiB) against the same rem() before hitting EOF.
	var nest_depth: int = 1022
	var trailing_zeros := PackedByteArray()
	trailing_zeros.resize(100000)
	trailing_zeros.fill(0)

	# 1) Nested OP_ARRAY bomb: "TKV2" + u32_le(0) + OP_DICT(1){0: ...} + 1022 * (OP_ARRAY, varuint(100000)) + 100000 * 0x00
	var arr_body := PackedByteArray([
		SaveBinaryCodec.V2_BODY_MAGIC_0, SaveBinaryCodec.V2_BODY_MAGIC_1,
		SaveBinaryCodec.V2_BODY_MAGIC_2, SaveBinaryCodec.V2_BODY_MAGIC_3,
		0x00, 0x00, 0x00, 0x00,
		0x11, 0x01, 0x03,
	])
	for _i in nest_depth:
		arr_body.append(0x10)
		_append_varuint(arr_body, 100000)
	arr_body.append_array(trailing_zeros)
	var arr_bomb_v2: PackedByteArray = _craft_ttdb_v2_frame(arr_body)
	assert_true(arr_bomb_v2.size() < 256, "nested OP_ARRAY bomb compresses cleanly into a tiny frame (%d B)" % arr_bomb_v2.size())
	assert_true(SaveBinaryCodec.decode(arr_bomb_v2) == null, "decode rejects 1022-deep OP_ARRAY(100000) OOM bomb cleanly")

	# 2) Nested OP_DICT bomb: "TKV2" + u32_le(0) + OP_DICT(1){0: ...} + 1022 * (OP_DICT, varuint(50000)) + 100000 * 0x00
	var dict_body := PackedByteArray([
		SaveBinaryCodec.V2_BODY_MAGIC_0, SaveBinaryCodec.V2_BODY_MAGIC_1,
		SaveBinaryCodec.V2_BODY_MAGIC_2, SaveBinaryCodec.V2_BODY_MAGIC_3,
		0x00, 0x00, 0x00, 0x00,
		0x11, 0x01, 0x03,
	])
	for _i in nest_depth:
		dict_body.append(0x11)
		_append_varuint(dict_body, 50000)
	dict_body.append_array(trailing_zeros)
	var dict_bomb_v2: PackedByteArray = _craft_ttdb_v2_frame(dict_body)
	assert_true(dict_bomb_v2.size() < 256, "nested OP_DICT bomb compresses cleanly into a tiny frame (%d B)" % dict_bomb_v2.size())
	assert_true(SaveBinaryCodec.decode(dict_bomb_v2) == null, "decode rejects 1022-deep OP_DICT(50000) bomb cleanly")

	# 3) Nested OP_DICT_STRKEYS bomb: 1-entry string table {"k"} + OP_DICT_STRKEYS(1){"k": ...} + 1022 * (OP_DICT_STRKEYS, varuint(50000), kid=0) + 100000 * 0x00
	var dict_sk_body := PackedByteArray([
		SaveBinaryCodec.V2_BODY_MAGIC_0, SaveBinaryCodec.V2_BODY_MAGIC_1,
		SaveBinaryCodec.V2_BODY_MAGIC_2, SaveBinaryCodec.V2_BODY_MAGIC_3,
		0x01, 0x00, 0x00, 0x00, 0x00, 0x01, 0x6B,
		0x12, 0x01, 0x00,
	])
	for _i in nest_depth:
		dict_sk_body.append(0x12)
		_append_varuint(dict_sk_body, 50000)
		dict_sk_body.append(0x00)
	dict_sk_body.append_array(trailing_zeros)
	var dict_sk_bomb_v2: PackedByteArray = _craft_ttdb_v2_frame(dict_sk_body)
	assert_true(dict_sk_bomb_v2.size() < 256, "nested OP_DICT_STRKEYS bomb compresses cleanly into a tiny frame (%d B)" % dict_sk_bomb_v2.size())
	assert_true(SaveBinaryCodec.decode(dict_sk_bomb_v2) == null, "decode rejects 1022-deep OP_DICT_STRKEYS(50000) bomb cleanly")


func test_session_save_to_store_uses_ttdb_and_roundtrips_deterministically() -> void:
	var gd := TestFixtures.small_game_data(false, 120, 60)
	var s := TestFixtures.cached_session(7741, {
		"mode": "roll", "name": "Hàn Lập Nhị Phân", "gender": "male", "origin": "tan_tu",
		"playthrough_mode": "one_life",
	}, gd)
	s.pending_event = {}
	var store := SaveStore.new(_tmp_dir)

	assert_eq(s.save_to_store(store, "session_bin"), OK, "GameSession.save_to_store succeeds")
	var disk_bytes: PackedByteArray = FileAccess.get_file_as_bytes(store.describe_path("session_bin"))
	assert_true(SaveStore.is_ttdb_bytes(disk_bytes), "save_to_store writes TTDB binary envelope by default")
	assert_eq(store.last_write_stored_bytes, disk_bytes.size(), "stored telemetry matches disk file")
	assert_true(store.last_write_uncompressed_bytes > store.last_write_stored_bytes, "TTDB shrinks session payload")

	var llm2 := LlmService.new(gd)
	llm2.enabled = false
	var s2 := GameSession.new(gd, llm2, TestFixtures.tree())
	s2.ratings_background = false
	var lres: Dictionary = s2.load_from_store(store, "session_bin")
	assert_true(bool(lres.get("ok", false)), "load_from_store succeeds: %s" % str(lres.get("lines", [])))
	assert_eq(s2.seed_value, s.seed_value, "seed_value exact")
	assert_eq(s2.rng.seed, s.rng.seed, "rng.seed exact")
	assert_eq(s2.rng.state, s.rng.state, "rng.state exact")
	assert_eq(s2.rng.randi(), s.rng.randi(), "next RNG draw bit-exact after TTDB reload")
	assert_eq(s2.player.name, s.player.name, "Vietnamese player name exact")
	assert_eq(s2.db.count("people"), s.db.count("people"), "people count exact")
	assert_eq(s2.db.count("events"), s.db.count("events"), "events count exact")

	# Explicit FORMAT_JSON override on SaveStore still honored by save_to_store
	var json_store := SaveStore.new(_tmp_dir)
	json_store.write_format = SaveStore.FORMAT_JSON
	assert_eq(s.save_to_store(json_store, "session_json"), OK, "save_to_store honors FORMAT_JSON override")
	var json_disk: PackedByteArray = FileAccess.get_file_as_bytes(json_store.describe_path("session_json"))
	assert_false(SaveStore.is_ttdb_bytes(json_disk), "FORMAT_JSON override writes plain JSON")
	assert_eq(json_disk[0], 0x7B, "FORMAT_JSON starts with '{'")

	s.shutdown()
	s2.shutdown()


func test_world_db_lazy_event_index_and_sweep_dead_kids_index() -> void:
	# 1) WorldDB.from_dict defers _event_index rebuild until first access, then materializes identically.
	var db := WorldDB.new()
	db.put("people", {"id": "p1", "alive": true})
	db.put("people", {"id": "p2", "alive": true})
	var e1: String = db.log_event(1200, 0, "chronicle", "first", ["p1", "p2"], ["l1"], [])
	var e2: String = db.log_event(1200, 1, "chronicle", "second", ["p1"], [], ["i1"])

	var loaded: WorldDB = WorldDB.from_dict(db.to_dict(true), false, true)
	assert_false(loaded._event_index_on, "from_dict defers _event_index build when events are non-empty")
	assert_true(loaded._event_index.is_empty(), "_event_index unpopulated before first query")

	# Logging & pruning while deferred stay completely consistent upon first query
	var e3: String = loaded.log_event(1201, 0, "chronicle", "third", ["p2"], ["l1"], [])
	assert_false(loaded._event_index_on, "log_event does not force eager _event_index build")
	assert_eq(loaded.prune_events([e1]), 1, "prune_events works while _event_index is deferred")
	assert_false(loaded._event_index_on, "prune_events does not force eager _event_index build")

	assert_true(loaded.has_events("p1"), "has_events lazily builds _event_index")
	assert_true(loaded._event_index_on, "_event_index_on flipped true on first query")
	assert_eq(loaded.events_of("p1").map(func(x): return str(x.id)), [e2], "p1 events match post-prune state")
	assert_eq(loaded.events_of("p2").map(func(x): return str(x.id)), [e3], "p2 events match post-prune state")
	assert_eq(loaded.events_of("l1").map(func(x): return str(x.id)), [e3], "l1 events match post-prune state")
	assert_false(loaded.has_events("missing_entity"), "missing entity has no events")

	# 2) sweep_dead_kids_index lazy-allocation: clean parents untouched, dead children pruned, empty parents dropped.
	var kdb := WorldDB.new()
	kdb.put("people", {"id": "par_clean", "alive": true})
	kdb.put("people", {"id": "par_mixed", "alive": true})
	kdb.put("people", {"id": "par_all_dead", "alive": true})
	kdb.put("people", {"id": "co_par", "alive": true})
	kdb.put("people", {"id": "c_alive_1", "alive": true, "parent_id": "par_clean"})
	kdb.put("people", {"id": "c_alive_2", "alive": true, "parent_id": "par_clean"})
	kdb.put("people", {"id": "c_mix_alive", "alive": true, "parent_id": "par_mixed", "co_parent_id": "co_par"})
	kdb.put("people", {"id": "c_mix_dead", "alive": true, "parent_id": "par_mixed", "co_parent_id": "co_par"})
	kdb.put("people", {"id": "c_dead_only", "alive": true, "parent_id": "par_all_dead"})

	# Trigger lazy kids index build
	assert_eq(kdb.children_of("par_clean").size(), 2, "par_clean has 2 living children")
	assert_eq(kdb.children_of("par_mixed").size(), 2, "par_mixed has 2 living children")
	assert_eq(kdb.children_of("par_all_dead").size(), 1, "par_all_dead has 1 living child")
	var clean_arr_ref: Array = kdb._kids_ix["par_clean"]

	# Kill c_mix_dead and c_dead_only in place
	kdb.get_record("people", "c_mix_dead")["alive"] = false
	kdb.get_record("people", "c_dead_only")["alive"] = false

	var dropped: int = kdb.sweep_dead_kids_index()
	assert_eq(dropped, 1, "sweep_dead_kids_index reports 1 fully emptied primary parent")
	assert_true(is_same(kdb._kids_ix["par_clean"], clean_arr_ref), "clean parent bucket reused with zero reallocation")
	assert_eq(kdb._kids_ix["par_mixed"], ["c_mix_alive"], "mixed parent retains only living child")
	assert_false(kdb._kids_ix.has("par_all_dead"), "all-dead parent bucket erased")
	assert_eq(kdb._co_kids_ix["co_par"], ["c_mix_alive"], "co-parent bucket pruned dead child")
	assert_false(kdb._parent_of.has("c_mix_dead"), "dead child removed from _parent_of")
	assert_false(kdb._co_parent_of.has("c_mix_dead"), "dead child removed from _co_parent_of")
	assert_false(kdb._parent_of.has("c_dead_only"), "all-dead child removed from _parent_of")
	assert_eq(kdb.sweep_dead_kids_index(), 0, "second sweep is idempotent (0 dropped)")


func test_auction_fast_helpers_weakref_pruning_and_nonplayer_heat_decay() -> void:
	const _AFH := preload("res://src/gameplay/economy/auction_fast_helpers.gd")
	var gd: GameData = game_data()
	_AFH.clear_caches()

	# 1) Non-player thien_xu_heat added after initial same-year tick must decay on year rollover,
	#    and note_thien_xu_heat() enables immediate same-year decay when last_decay_year < w_year.
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "year": 1200, "season": 0})
	db.put("people", {"id": "p_npc_roll", "alive": true, "is_player": false})
	db.put("people", {"id": "p_npc_note", "alive": true, "is_player": false})
	db.put("people", {"id": "p_pl", "alive": true, "is_player": true})
	_AFH.decay_black_market_heat_sparse(gd, db)
	assert_true(_AFH._bm_heat_by_db.has(db.get_instance_id()), "bm heat cache populated for db")
	var entry0: Dictionary = _AFH._bm_heat_by_db[db.get_instance_id()] as Dictionary
	assert_true(entry0.get("db_ref") is WeakRef and is_same((entry0["db_ref"] as WeakRef).get_ref(), db), "bm heat stores db_ref WeakRef")

	# Same-year non-player heat tracked via note_thien_xu_heat()
	var npc_note: Dictionary = db.peek_record("people", "p_npc_note")
	npc_note["thien_xu_heat"] = 5
	npc_note["thien_xu_heat_last_decay_year"] = 1198
	_AFH.note_thien_xu_heat(db, "p_npc_note")
	_AFH.decay_black_market_heat_sparse(gd, db)
	assert_eq(int(npc_note.get("thien_xu_heat", -1)), 3, "same-year note_thien_xu_heat decays 5 -> 3")

	# Non-player heat mutated without note_thien_xu_heat() must still decay on year rollover (1200 -> 1201)
	var npc_roll: Dictionary = db.peek_record("people", "p_npc_roll")
	npc_roll["thien_xu_heat"] = 4
	npc_roll["thien_xu_heat_last_decay_year"] = 1200
	db.peek_record("world", "w_meta")["year"] = 1201
	_AFH.decay_black_market_heat_sparse(gd, db)
	assert_eq(int(npc_roll.get("thien_xu_heat", -1)), 3, "year rollover rescans living_raw and decays non-player heat 4 -> 3")
	assert_eq(int(npc_note.get("thien_xu_heat", -1)), 2, "year rollover continues decaying tracked heat 3 -> 2")

	# 2) WeakRef eviction via WorldDB.evict_all_caches(&"AuctionFastHelpers") and dead-WeakRef pruning at size >= 16.
	db.put("regions", {"id": "r0"})
	db.put("places", {"id": "pl0", "region_id": "r0"})
	db.put(GreatProjects.TABLE, {"id": "gp0", "kind": "thuong_hoi_quan", "place_id": "pl0", "status": "active"})
	var gpc: Dictionary = _AFH.gp_econ_cache(gd, db)
	assert_true(gpc.get("db_ref") is WeakRef and is_same((gpc["db_ref"] as WeakRef).get_ref(), db), "gp cache stores db_ref WeakRef")
	assert_true(gpc.get("gd_ref") is WeakRef and is_same((gpc["gd_ref"] as WeakRef).get_ref(), gd), "gp cache stores gd_ref WeakRef")
	WorldDB.evict_all_caches(db.get_instance_id())
	assert_false(_AFH._gp_cache_by_db.has(db.get_instance_id()), "evict_all_caches clears _gp_cache_by_db via AuctionFastHelpers evictor")
	assert_false(_AFH._bm_heat_by_db.has(db.get_instance_id()), "evict_all_caches clears _bm_heat_by_db via AuctionFastHelpers evictor")

	# Spin up 16 transient WorldDBs that go out of scope without manual eviction; 17th prunes all 16 dead entries.
	_AFH.clear_caches()
	for i in 16:
		var tmp_db := WorldDB.new()
		tmp_db.put("world", {"id": "w_meta", "year": 1200})
		tmp_db.put("regions", {"id": "r0"})
		tmp_db.put("places", {"id": "pl0", "region_id": "r0"})
		tmp_db.put(GreatProjects.TABLE, {"id": "gp0", "kind": "thuong_hoi_quan", "place_id": "pl0", "status": "active"})
		_AFH.decay_black_market_heat_sparse(gd, tmp_db)
		_AFH.gp_econ_cache(gd, tmp_db)
	assert_eq(_AFH._bm_heat_by_db.size(), 16, "precondition: 16 dead entries queued in _bm_heat_by_db")
	assert_eq(_AFH._gp_cache_by_db.size(), 16, "precondition: 16 dead entries queued in _gp_cache_by_db")
	_AFH.decay_black_market_heat_sparse(gd, db)
	_AFH.gp_econ_cache(gd, db)
	assert_eq(_AFH._bm_heat_by_db.size(), 1, "17th _bm_heat_by_db insert prunes all 16 dead WeakRefs")
	assert_eq(_AFH._gp_cache_by_db.size(), 1, "17th _gp_cache_by_db insert prunes all 16 dead WeakRefs")
	WorldDB.evict_all_caches(db.get_instance_id())


func test_native_and_gdscript_save_security_and_tech_pool_parity() -> void:
	const _SessionPersistence := preload("res://src/gameplay/session/session_persistence.gd")
	var prev_force: bool = WorldSimBackend.force_gdscript
	var obj := RefCounted.new()

	# 1) contains_object_variant: native vs GDScript parity across clean, shared DAG, Objects, Dict-key Objects,
	#    bit-17 EncodedObjectAsID, and cyclic containers.
	var shared_leaf: Dictionary = {"name": "Huyền Kiếm", "vals": [1, 2.5, true, null]}
	var dag_payload: Dictionary = {"a": shared_leaf, "b": [shared_leaf, shared_leaf], "empty": {}}
	var key_obj_direct: Dictionary = {obj: "val"}
	var key_obj_nested: Dictionary = {[obj]: 1}
	var raw_id: PackedByteArray = var_to_bytes({"nested": [obj]})
	var raw_id_bit17: PackedByteArray = raw_id.duplicate()
	var hdr_idx: int = raw_id_bit17.to_int32_array().find(0x00010018)
	assert_true(hdr_idx != -1, "precondition: EncodedObjectAsID header present")
	raw_id_bit17.encode_u32(hdr_idx * 4, 0x00030018)
	var bit17_frame: PackedByteArray = _craft_ttdb_frame(raw_id_bit17)

	var cyc_arr: Array = []
	cyc_arr.append(cyc_arr)
	var cyc_dict: Dictionary = {}
	cyc_dict["self"] = cyc_dict
	var cyc_mut_a: Array = []
	var cyc_mut_d: Dictionary = {"a": cyc_mut_a}
	cyc_mut_a.append(cyc_mut_d)

	for mode_force in [false, true]:
		WorldSimBackend.force_gdscript = mode_force
		var tag: String = "gdscript" if mode_force else "native"
		assert_false(SaveBinaryCodec._contains_object(_rich_payload()), "%s accepts clean rich payload" % tag)
		assert_false(SaveBinaryCodec._contains_object(dag_payload), "%s accepts shared DAG without false cycle" % tag)
		assert_true(SaveBinaryCodec._contains_object(obj), "%s rejects root Object" % tag)
		assert_true(SaveBinaryCodec._contains_object({"deep": [{"x": obj}]}), "%s rejects nested Object" % tag)
		assert_true(SaveBinaryCodec._contains_object(key_obj_direct), "%s rejects direct Object Dict key" % tag)
		assert_true(SaveBinaryCodec._contains_object(key_obj_nested), "%s rejects Array-in-Dict-key Object" % tag)
		assert_true(SaveBinaryCodec._contains_object(cyc_arr), "%s rejects cyclic Array" % tag)
		assert_true(SaveBinaryCodec._contains_object(cyc_dict), "%s rejects cyclic Dictionary" % tag)
		assert_true(SaveBinaryCodec._contains_object(cyc_mut_d), "%s rejects mutually cyclic containers" % tag)
		assert_true(SaveBinaryCodec.decode(bit17_frame) == null, "%s rejects bit-17 EncodedObjectAsID" % tag)
		assert_false(bool(SaveBinaryCodec.encode(key_obj_nested)["ok"]), "%s encode rejects Dict-key Object" % tag)
		assert_false(bool(SaveBinaryCodec.encode(cyc_dict)["ok"]), "%s encode rejects cyclic Dictionary" % tag)

	# Break cycles immediately so test teardown leaks zero objects.
	cyc_arr.clear()
	cyc_dict.clear()
	cyc_mut_a.clear()
	cyc_mut_d.clear()

	# 2) pack_tech_pool & expand_tech_pool + validate_db_dict bit-exact parity (native vs GDScript).
	var db := WorldDB.new()
	var tech_a_int: Dictionary = {
		"tech_id": "t_kiem_01",
		"name": "Thanh Liên Kiếm Quyết",
		"tier": 2,
		"bonuses": {"atk": 15, "spd": 0.125, "crit": 1.0},
		"passives": null,
	}
	var tech_a_float: Dictionary = {
		"tech_id": "t_kiem_01",
		"name": "Thanh Liên Kiếm Quyết",
		"tier": 2.0,
		"bonuses": {"atk": 15.0, "spd": 0.125, "crit": 1},
	}
	var tech_unique: Dictionary = {"tech_id": "t_unique", "name": "Độc Môn", "tier": 3}
	db.put("people", {"id": "p1", "alive": true, "techniques": {"main": {"lv": 3, "def": tech_a_int.duplicate(true)}}})
	db.put("people", {"id": "p2", "alive": true, "techniques": {"main": {"lv": 4, "def": tech_a_float.duplicate(true)}, "sub": {"lv": 1, "def": tech_unique.duplicate(true)}}})
	db.put("items", {"id": "i1", "kind": "cong_phap", "tech_id": "t_manual", "name": "Thái Thanh Công", "tier": 1, "owner_id": "p1", "passives": null, "effects": []})
	db.put("items", {"id": "i2", "kind": "cong_phap", "tech_id": "t_manual", "name": "Thái Thanh Công", "tier": 1.0, "owner_id": "p2"})

	# Verify live WorldDB.to_dict(true) emits the V3 _tech_defs schema cleanly.
	var v3_doc: Dictionary = db.to_dict(true)
	assert_true(v3_doc.has("_tech_defs") and not v3_doc.has("_tech_pool"), "WorldDB.to_dict emits V3 _tech_defs schema")
	assert_eq(_SessionPersistence.validate_db_dict(v3_doc), "", "validate_db_dict accepts V3 _tech_defs doc")

	# Test _tech_pool packing/expansion/validation directly via WorldSimBackend.pack_tech_pool / WorldDB._build_tech_pool_serialized.
	WorldSimBackend.force_gdscript = false
	var nat_pack: Dictionary = WorldDB._build_tech_pool_serialized(db._tables, true)
	var nat_doc: Dictionary = {"tables": nat_pack["tables"], "next_id": db._next_id.duplicate(), "_tech_pool": nat_pack["pool"]}
	var nat_val_err: String = _SessionPersistence.validate_db_dict(nat_doc)
	WorldSimBackend.force_gdscript = true
	var gd_pack: Dictionary = WorldDB._build_tech_pool_serialized(db._tables, true)
	var gd_doc: Dictionary = {"tables": gd_pack["tables"], "next_id": db._next_id.duplicate(), "_tech_pool": gd_pack["pool"]}
	var gd_val_err: String = _SessionPersistence.validate_db_dict(gd_doc)

	assert_eq(nat_val_err, "", "native validate_db_dict accepts valid pooled DB")
	assert_eq(gd_val_err, "", "GDScript validate_db_dict accepts valid pooled DB")
	assert_eq(nat_doc["_tech_pool"].size(), 2, "2 shared tech defs pooled (person tech + manual)")
	assert_eq(
		JSON.stringify(nat_doc, "", true, true),
		JSON.stringify(gd_doc, "", true, true),
		"pack_tech_pool native vs GDScript output is bit-exact"
	)

	# Verify expansion parity and zero shared-mutable-dict aliasing on both paths.
	WorldSimBackend.force_gdscript = false
	var db_nat: WorldDB = WorldDB.from_dict(nat_doc, true, false)
	WorldSimBackend.force_gdscript = true
	var db_gd: WorldDB = WorldDB.from_dict(gd_doc, true, false)
	assert_true(db_nat != null and db_gd != null, "both native and GDScript from_dict succeed")
	assert_eq(
		JSON.stringify(db_nat._tables, "", true, true),
		JSON.stringify(db_gd._tables, "", true, true),
		"expand_tech_pool native vs GDScript hydrated tables are bit-exact"
	)
	assert_false(
		is_same(db_nat.get_record("people", "p1")["techniques"]["main"]["def"], db_nat.get_record("people", "p2")["techniques"]["main"]["def"]),
		"native expand_tech_pool produces independent dicts with zero aliasing"
	)
	assert_true(
		db_nat.get_record("people", "p1")["techniques"]["main"]["def"].has("passives")
		and db_nat.get_record("people", "p1")["techniques"]["main"]["def"]["passives"] == null,
		"native expand_tech_pool restores _np -> passives = null"
	)

	# 3) Malformed _tref & validate_db_dict error parity (native vs GDScript).
	var bad_cases: Array = [
		{"tables": "not_a_dict"},
		{"tables": {}, "next_id": []},
		{"tables": {}, "_tech_pool": {}},
		{"tables": {}, "_tech_pool": ["not_dict"]},
		{"tables": {"people": {"p1": {"id": "p_wrong"}}}},
		{"tables": {"people": {"p1": {"id": "p1", "techniques": {"m": {"def": {"_tref": 1.5}}}}}}, "_tech_pool": [{}]},
		{"tables": {"people": {"p1": {"id": "p1", "techniques": {"m": {"def": {"_tref": 9}}}}}}, "_tech_pool": [{}]},
		{"tables": {"items": {"i1": {"id": "i1", "_tref": -1}}}, "_tech_pool": [{}]},
		{"tables": {"items": {"i1": {"id": "i1", "def": {"_tref": "bad"}}}}, "_tech_pool": [{}]},
	]
	for bad_d in bad_cases:
		WorldSimBackend.force_gdscript = false
		var e_nat: String = _SessionPersistence.validate_db_dict(bad_d as Dictionary)
		WorldSimBackend.force_gdscript = true
		var e_gd: String = _SessionPersistence.validate_db_dict(bad_d as Dictionary)
		assert_true(e_nat != "", "native validate_db_dict rejects malformed DB")
		assert_eq(e_nat, e_gd, "native vs GDScript validate_db_dict error string matches identically")

	# Malformed _tref rejected identically by WorldDB._expand_tech_pool (native vs GDScript).
	var bad_exp_docs: Array = [
		{"tables": {"people": {"p1": {"id": "p1", "techniques": {"m": {"def": {"_tref": 5}}}}}}, "_tech_pool": [{}]},
		{"tables": {"people": {"p1": {"id": "p1", "techniques": {"m": {"def": {"_tref": 1.25}}}}}}, "_tech_pool": [{}]},
		{"tables": {"items": {"i1": {"id": "i1", "_tref": 2}}}, "_tech_pool": [{}]},
		{"tables": {"items": {"i1": {"id": "i1", "def": {"_tref": -1}}}}, "_tech_pool": [{}]},
	]
	for bdoc in bad_exp_docs:
		WorldSimBackend.force_gdscript = false
		var r_nat: WorldDB = WorldDB.from_dict((bdoc as Dictionary).duplicate(true), false, true)
		WorldSimBackend.force_gdscript = true
		var r_gd: WorldDB = WorldDB.from_dict((bdoc as Dictionary).duplicate(true), false, true)
		assert_true(r_nat == null and r_gd == null, "both native and GDScript from_dict reject malformed _tref")

	# 4) Incremental WorldDB sect index append skips full _build_all_s2_slots rebuild & dead compaction doesn't dirty S2.
	var gd_sm: GameData = game_data()
	var sdb := WorldDB.new()
	sdb.put("regions", {"id": "r1"})
	sdb.put("places", {"id": "pl1", "region_id": "r1"})
	sdb.put("sects", {"id": "s1", "status": "active", "leader_id": "p1"})
	sdb.put("people", {"id": "p1", "alive": true, "sect_id": "s1", "location_id": "pl1", "realm_index": 0})
	sdb.put("people", {"id": "p_dead", "alive": false, "sect_id": "", "location_id": "pl1", "realm_index": 0})
	sdb.ensure_people_soa({"gd": gd_sm})
	var builds_before: int = sdb._s2_full_builds
	sdb.add("sects", {"id": "s2", "status": "active", "leader_id": ""})
	sdb.ensure_people_soa({"gd": gd_sm})
	assert_eq(sdb._s2_full_builds, builds_before, "appending a sect does NOT trigger full _build_all_s2_slots rebuild")
	assert_eq(int(sdb.s2_sid_to_idx_view().get("s2", -1)), 1, "new sect assigned incremental index 1")
	sdb.put("people", {"id": "p_dead", "alive": false, "compacted": true})
	assert_eq(sdb._s2_dirty_queue.size(), 0, "compacting an already-dead person does not dirty S2 queue")

	WorldSimBackend.force_gdscript = prev_force
