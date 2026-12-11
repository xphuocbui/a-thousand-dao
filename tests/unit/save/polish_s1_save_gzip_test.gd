extends DaoTestSuite
## Stage 1 Polish (MP-23) unit tests for transparent gzip save compression in SaveStore:
## verifies RFC 1952 `0x1F 0x8B` magic header, `< 25%` size reduction, full-precision & Unicode
## round-trip, 100% backward-compatible plain-text UTF-8 JSON loading, corrupt gzip handling,
## and orphan `.swap` recovery for gzipped saves.

var _tmp_dir: String = ""
var _seq: int = 0


func before_test() -> void:
	_seq += 1
	_tmp_dir = "user://polish_s1_save_gzip_tmp_%d_%d" % [OS.get_process_id(), _seq]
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
