extends DaoTestSuite
## M2 Achievements Story 001 (`m2-ach-001`):
## - AC-1: 40-badge / 6-category `meta_achievements.json` schema, 18-ID compatibility,
##   zero-reward invariant, frozen read-only DataRegistry contract.
## - AC-2: `AchievementStore` Formula F4 fault injection, Godot 4.7.1 float-int validation,
##   orphan `.swap` recovery, `<dst>.corrupt.<ts>.bak` quarantine, directory refusal, unknown
##   legacy/modded earned-ID preservation, and `AchievementStore.new("")` zero-I/O guarantee.
## - AC-3: Unified test-run isolation and `--achievements-file` precedence across
##   `MapScreen` and `TerminalMain`.

const _AtomicFileStore := preload("res://src/core/save/atomic_file_store.gd")
const _MapScreenScript := preload("res://src/ui/greybox/map_screen.gd")
const _TerminalMain := preload("res://src/debug_terminal/terminal_main.gd")

const _LEGACY_IDS: PackedStringArray = [
	"truc_co",
	"ket_dan",
	"nguyen_anh",
	"thieu_nien_truc_co",
	"tan_tu_ket_dan",
	"ngu_hanh_ket_dan",
	"dan_su",
	"luyen_khi_su",
	"phu_su",
	"tran_dao",
	"ngu_thu",
	"di_linh_can",
	"truong_tho",
	"thay_can",
	"one_life_truc_co",
	"one_life_ket_dan",
	"one_life_nguyen_anh",
	"one_life_hoa_than",
]

const _EXPECTED_CATEGORIES: PackedStringArray = [
	"realms_roots",
	"crafts_abode",
	"combat_rankings",
	"world_ties",
	"dao_do_builds",
	"one_life_prestige",
]

const _EXPECTED_CATEGORY_COUNTS: Dictionary = {
	"realms_roots": 13,
	"crafts_abode": 16,
	"combat_rankings": 6,
	"world_ties": 7,
	"dao_do_builds": 4,
	"one_life_prestige": 4,
}

const _VALID_CRAFT_SKILLS: PackedStringArray = [
	"dan_dao",
	"luyen_khi",
	"phu_luc",
	"tran_phap",
	"linh_thuc",
	"ngu_thu",
]

const _FORBIDDEN_REWARD_KEYS: PackedStringArray = [
	"reward",
	"rewards",
	"stat",
	"stats",
	"bonus",
	"bonuses",
	"mod",
	"mods",
	"modifiers",
	"item",
	"items",
	"karma",
	"perk",
	"perks",
	"dao_points",
	"tree_points",
	"effect",
	"effects",
]

var _tmp_dir: String = ""
var _seq: int = 0


class FaultWriteHandle extends RefCounted:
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


class FaultOps extends _AtomicFileStore.DefaultFileOps:
	var fail_store_string: bool = false
	var post_flush_error: int = OK
	var fail_remove_swap: bool = false
	var fail_rename_dst_to_swap: bool = false
	var fail_rename_tmp_to_dst: bool = false
	var fail_rename_swap_to_dst: bool = false
	var fixed_unix_time: int = 0
	var call_count: int = 0


	func globalize_path(path: String) -> String:
		call_count += 1
		return super.globalize_path(path)


	func dir_exists(abs_path: String) -> bool:
		call_count += 1
		return super.dir_exists(abs_path)


	func file_exists(path: String) -> bool:
		call_count += 1
		return super.file_exists(path)


	func make_dir_recursive(abs_path: String) -> int:
		call_count += 1
		return super.make_dir_recursive(abs_path)


	func open_read(abs_path: String) -> Variant:
		call_count += 1
		return super.open_read(abs_path)


	func open_write(abs_path: String) -> Variant:
		call_count += 1
		var real: FileAccess = FileAccess.open(abs_path, FileAccess.WRITE)
		if real == null:
			return null
		if (fail_store_string or post_flush_error != OK) and abs_path.ends_with(".tmp"):
			return FaultWriteHandle.new(real, fail_store_string, post_flush_error)
		return real


	func remove(abs_path: String) -> int:
		call_count += 1
		if fail_remove_swap and abs_path.ends_with(".swap"):
			return ERR_FILE_CANT_WRITE
		return super.remove(abs_path)


	func rename(abs_from: String, abs_to: String) -> int:
		call_count += 1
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
	_tmp_dir = "user://m2_ach001_tmp_%d_%d" % [OS.get_process_id(), _seq]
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


func test_ac1_catalogue_40_badges_categories_legacy_ids_and_zero_rewards() -> void:
	var gd: GameData = GameData.load_from("res://assets/data")
	assert_true(gd.registry.errors.is_empty(), "DataRegistry loads with zero errors: %s" % str(gd.registry.errors))
	gd.freeze()

	var cat: Dictionary = gd.file("meta_achievements")
	assert_eq(DataRegistry.validate_json_value(cat, "meta_achievements"), "", "catalogue is pure JSON with String keys")
	assert_true(DataRegistry.is_json_int(cat.get("schema_version")), "schema_version is exact JSON int")
	assert_eq(int(cat.get("schema_version", 0)), 1, "schema_version == 1")

	var doc_text: String = str(cat.get("_doc", ""))
	assert_false(doc_text.contains("event {type}"), "_doc has no stale event {type} typo")
	assert_true(doc_text.contains("design/gdd/achievements.md"), "_doc references achievements.md")

	# 6 ordered categories
	var categories: Array = cat.get("categories", [])
	assert_eq(categories.size(), 6, "exactly 6 categories")
	var cat_ids: PackedStringArray = PackedStringArray()
	for i in categories.size():
		var c_entry: Dictionary = categories[i]
		var cid: String = str(c_entry.get("id", ""))
		cat_ids.append(cid)
		assert_eq(cid, _EXPECTED_CATEGORIES[i], "category %d matches canonical order" % i)
		assert_true(str(c_entry.get("name", "")).strip_edges() != "", "category %s has non-empty name" % cid)

	# 50 achievements with unique snake_case IDs and 13/16/6/7/4/4 category counts (FP-61 added hoa_than_dai_vien_man; FP-73 added phi_thang_thuong_gioi)
	var entries: Array = cat.get("achievements", [])
	assert_eq(entries.size(), 50, "exactly 50 achievements")

	var snake_re := RegEx.new()
	snake_re.compile("^[a-z][a-z0-9_]*$")

	var by_id: Dictionary = {}
	var per_cat: Dictionary = {}
	var one_life_ids: PackedStringArray = PackedStringArray()
	var trib_ids: PackedStringArray = PackedStringArray()

	for raw_entry in entries:
		assert_true(raw_entry is Dictionary, "achievement entry is Dictionary")
		var a: Dictionary = raw_entry
		var id: String = str(a.get("id", ""))
		assert_true(snake_re.search(id) != null, "unique snake_case id: %s" % id)
		assert_false(by_id.has(id), "duplicate achievement id: %s" % id)
		by_id[id] = a

		var cid: String = str(a.get("category", ""))
		assert_true(cat_ids.has(cid), "badge %s belongs to valid category %s" % [id, cid])
		per_cat[cid] = int(per_cat.get(cid, 0)) + 1

		assert_true(str(a.get("name", "")).strip_edges() != "", "badge %s has name" % id)
		assert_true(str(a.get("desc", "")).strip_edges() != "", "badge %s has desc" % id)
		assert_true(a.get("condition") is Dictionary, "badge %s has condition dict" % id)

		# Zero mechanical reward keys anywhere on entry or condition
		for rk in _FORBIDDEN_REWARD_KEYS:
			assert_false(a.has(rk), "badge %s must not carry reward key '%s'" % [id, rk])
		var cond: Dictionary = a["condition"]
		for rk in _FORBIDDEN_REWARD_KEYS:
			assert_false(cond.has(rk), "badge %s condition must not carry reward key '%s'" % [id, rk])

		if bool(a.get("one_life", false)):
			one_life_ids.append(id)
		if bool(a.get("requires_tribulation", false)):
			trib_ids.append(id)

		if cond.has("realm"):
			var realm_id: String = str(cond["realm"])
			assert_true(gd.realm_index(realm_id) >= 0, "badge %s realm '%s' resolves >= 0" % [id, realm_id])
		if cond.has("skill"):
			var skill_id: String = str(cond["skill"])
			assert_true(_VALID_CRAFT_SKILLS.has(skill_id), "badge %s skill '%s' is valid craft skill" % [id, skill_id])

	# Exact per-category counts: 11 / 11 / 4 / 6 / 4 / 4
	for cid in _EXPECTED_CATEGORIES:
		assert_eq(int(per_cat.get(cid, 0)), int(_EXPECTED_CATEGORY_COUNTS[cid]), "category %s count" % cid)

	# All 18 legacy IDs preserved verbatim
	for legacy_id in _LEGACY_IDS:
		assert_true(by_id.has(legacy_id), "legacy ID preserved verbatim: %s" % legacy_id)

	# Specific Q2d / Q2a / Category 6 invariants
	assert_eq(str(by_id["thieu_nien_truc_co"]["desc"]), "Reach Foundation Establishment (Trúc Cơ) by age 45.",
		"thieu_nien_truc_co updated description")
	assert_eq(int(by_id["thieu_nien_truc_co"]["condition"]["max_age"]), 45, "thieu_nien_truc_co max_age == 45")

	var tan_tu_cond: Dictionary = by_id["tan_tu_ket_dan"]["condition"]
	assert_eq(str(tan_tu_cond.get("type", "")), "realm", "tan_tu_ket_dan type == realm")
	assert_eq(str(tan_tu_cond.get("realm", "")), "ket_dan", "tan_tu_ket_dan realm == ket_dan")
	assert_true(bool(tan_tu_cond.get("sectless_life", false)), "tan_tu_ket_dan carries sectless_life == true")
	assert_false(tan_tu_cond.has("origin"), "tan_tu_ket_dan drops legacy origin check")

	assert_eq(trib_ids.size(), 4, "exactly 4 badges carry requires_tribulation")
	assert_true(trib_ids.has("do_kiep_thanh_cong"), "do_kiep_thanh_cong requires_tribulation")
	assert_true(trib_ids.has("do_kiep_nguyen_anh"), "do_kiep_nguyen_anh requires_tribulation")
	assert_true(trib_ids.has("do_kiep_hoa_than"), "do_kiep_hoa_than requires_tribulation")
	assert_true(trib_ids.has("one_life_hoa_than"), "one_life_hoa_than requires_tribulation")

	assert_eq(one_life_ids.size(), 4, "exactly 4 Category 6 badges carry one_life")
	for ol_id in ["one_life_truc_co", "one_life_ket_dan", "one_life_nguyen_anh", "one_life_hoa_than"]:
		assert_true(one_life_ids.has(ol_id), "one_life flag on %s" % ol_id)
		assert_eq(str(by_id[ol_id]["category"]), "one_life_prestige", "%s in one_life_prestige" % ol_id)

	# Edge case: frozen read-only guarantees on top-level, arrays, entries, and nested conditions
	assert_true(cat.is_read_only(), "frozen catalogue dict is read-only")
	assert_true(categories.is_read_only(), "frozen categories array is read-only")
	assert_true(entries.is_read_only(), "frozen achievements array is read-only")
	for raw_entry in entries:
		var a: Dictionary = raw_entry
		assert_true(a.is_read_only(), "frozen entry %s is read-only" % str(a.get("id", "")))
		assert_true((a["condition"] as Dictionary).is_read_only(), "frozen condition on %s is read-only" % str(a.get("id", "")))


func test_ac2_store_fault_injection_and_orphan_swap_recovery() -> void:
	var path: String = _tmp_file("ach_f4.json")
	var seed := AchievementStore.new(path)
	seed.earn("truc_co", {"life": "Lâm", "year": 312, "age": 38})
	seed.meta["hoa_than_root_tiers"] = [3, 1]
	assert_true(seed.save(), "initial seed saves cleanly")

	var abs_dst: String = ProjectSettings.globalize_path(path)
	var abs_tmp: String = abs_dst + ".tmp"
	var abs_swap: String = abs_dst + ".swap"

	# (a1) Injected store_string() failure leaves committed dst untouched and cleans .tmp
	var ops_store := FaultOps.new()
	ops_store.fail_store_string = true
	var s_store := AchievementStore.new(path, ops_store)
	s_store.earn("ket_dan", {"life": "Lâm", "year": 410, "age": 120})
	assert_false(s_store.save(), "store_string failure returns false")
	assert_false(FileAccess.file_exists(abs_tmp), "store_string failure deletes .tmp")
	assert_true(AchievementStore.new(path).has("truc_co"), "dst preserved after store_string failure")
	assert_false(AchievementStore.new(path).has("ket_dan"), "uncommitted badge absent after store_string failure")

	# (a2) Injected stale .swap removal failure aborts without touching dst
	_write_raw(abs_swap, "{}")
	var ops_rm_swap := FaultOps.new()
	ops_rm_swap.fail_remove_swap = true
	var s_rm_swap := AchievementStore.new(path, ops_rm_swap)
	s_rm_swap.earn("ket_dan", {"life": "Lâm", "year": 410, "age": 120})
	assert_false(s_rm_swap.save(), "stale .swap remove failure returns false")
	assert_false(FileAccess.file_exists(abs_tmp), "stale .swap remove failure cleans .tmp")
	assert_true(AchievementStore.new(path).has("truc_co"), "dst untouched after stale .swap remove failure")
	DirAccess.remove_absolute(abs_swap)

	# (a3) Injected rename(dst, swap) failure aborts without touching dst
	var ops_bak := FaultOps.new()
	ops_bak.fail_rename_dst_to_swap = true
	var s_bak := AchievementStore.new(path, ops_bak)
	s_bak.earn("ket_dan", {"life": "Lâm", "year": 410, "age": 120})
	assert_false(s_bak.save(), "rename(dst, swap) failure returns false")
	assert_false(FileAccess.file_exists(abs_tmp), "rename(dst, swap) failure cleans .tmp")
	assert_true(AchievementStore.new(path).has("truc_co"), "dst untouched after rename(dst, swap) failure")

	# (a4) Injected rename(tmp, dst) failure with restore working -> dst restored, .tmp NOT deleted
	var ops_commit_restore := FaultOps.new()
	ops_commit_restore.fail_rename_tmp_to_dst = true
	var s_cr := AchievementStore.new(path, ops_commit_restore)
	s_cr.earn("ket_dan", {"life": "Lâm", "year": 410, "age": 120})
	assert_false(s_cr.save(), "rename(tmp, dst) failure returns false")
	assert_true(FileAccess.file_exists(abs_dst), "best-effort restore puts dst back")
	assert_true(FileAccess.file_exists(abs_tmp), "zero double-deletion: .tmp is NEVER deleted after dst moved")
	DirAccess.remove_absolute(abs_tmp)

	# (a5) Injected rename(tmp, dst) AND swap->dst restore both failing -> .swap + .tmp survive, (b) auto-recovery restores earned + meta
	var ops_both := FaultOps.new()
	ops_both.fail_rename_tmp_to_dst = true
	ops_both.fail_rename_swap_to_dst = true
	var s_both := AchievementStore.new(path, ops_both)
	s_both.earn("ket_dan", {"life": "Lâm", "year": 410, "age": 120})
	assert_false(s_both.save(), "double rename failure returns false")
	assert_false(FileAccess.file_exists(abs_dst), "dst absent during crash window")
	assert_true(FileAccess.file_exists(abs_swap), "committed backup survives in .swap")
	assert_true(FileAccess.file_exists(abs_tmp), ".tmp never deleted after dst moved to .swap")

	var recovered := AchievementStore.new(path)
	assert_true(recovered.has("truc_co"), "orphan .swap auto-recovers earned")
	assert_false(recovered.has("ket_dan"), "uncommitted badge not applied")
	assert_eq(recovered.meta.get("hoa_than_root_tiers", []), [1, 3], "orphan .swap auto-recovers normalized meta")
	assert_eq(recovered.take_notice(), "", "clean .swap recovery emits no notice")
	assert_true(FileAccess.file_exists(abs_dst), "dst restored on disk after .swap recovery")


func test_ac2_store_quarantine_legacy_float_int_dir_unknown_ids_and_memory_mode() -> void:
	# (c) Corrupt JSON, mistyped earned, invalid schema_version, invalid hoa_than_root_tiers -> quarantine + collision + single-shot notice
	var cpath: String = _tmp_file("corrupt_cases.json")
	var ops := FaultOps.new()
	ops.fixed_unix_time = 1796000001
	var bad_payloads := [
		"{bad",
		"{\"schema_version\": 1, \"earned\": [1, 2]}",
		"{\"schema_version\": 1, \"earned\": {\"truc_co\": 42}}",
		"{\"schema_version\": \"bad\", \"earned\": {}}",
		"{\"schema_version\": 2, \"earned\": {}}",
		"{\"schema_version\": 1.5, \"earned\": {}}",
		"{\"schema_version\": 1, \"earned\": {}, \"meta\": {\"hoa_than_root_tiers\": [1.5]}}",
		"{\"schema_version\": 1, \"earned\": {}, \"meta\": {\"hoa_than_root_tiers\": [6]}}",
		"{\"schema_version\": 1, \"earned\": {}, \"meta\": {\"hoa_than_root_tiers\": [\"1\"]}}",
	]
	for i in bad_payloads.size():
		_write_raw(cpath, str(bad_payloads[i]))
		var st := AchievementStore.new(cpath, ops)
		assert_eq(st.earned.size(), 0, "corrupt case %d resets earned" % i)
		assert_eq(st.meta.get("hoa_than_root_tiers", []), [], "corrupt case %d resets meta" % i)
		var expected_bak: String = ("%s.corrupt.1796000001.bak" % cpath) if i == 0 else ("%s.corrupt.1796000001.%d.bak" % [cpath, i])
		assert_eq(st.backup_path, expected_bak, "corrupt case %d disambiguated backup path" % i)
		assert_true(FileAccess.file_exists(expected_bak), "corrupt case %d quarantine file exists" % i)
		assert_true(st.take_notice() != "", "corrupt case %d sets notice" % i)
		assert_eq(st.take_notice(), "", "corrupt case %d drains notice to empty" % i)

	# Subsequent save must never touch quarantined backups
	var after_corrupt := AchievementStore.new(cpath, ops)
	assert_eq(after_corrupt.earned.size(), 0, "fresh load ignores quarantined backups")
	assert_eq(after_corrupt.take_notice(), "", "fresh load has empty notice")
	after_corrupt.earn("truc_co", {"life": "Lâm", "year": 300, "age": 40})
	assert_true(after_corrupt.save(), "subsequent save succeeds")
	assert_true(FileAccess.file_exists("%s.corrupt.1796000001.bak" % cpath), "first quarantine backup untouched by save()")
	assert_true(FileAccess.file_exists("%s.corrupt.1796000001.1.bak" % cpath), "collision quarantine backup untouched by save()")

	# (d) Legacy pre-Phase-B1 file lacking "meta" loads cleanly with hoa_than_root_tiers == []
	var lpath: String = _tmp_file("pre_b1.json")
	_write_raw(lpath, "{\"schema_version\": 1, \"earned\": {\"truc_co\": {\"life\": \"Cố\", \"year\": 120}}}")
	var legacy := AchievementStore.new(lpath)
	assert_true(legacy.has("truc_co"), "legacy earned loaded verbatim")
	var legacy_tiers: Array = legacy.meta.get("hoa_than_root_tiers", [])
	assert_eq(legacy_tiers, [], "legacy file defaults hoa_than_root_tiers to []")
	assert_eq(legacy_tiers.get_typed_builtin(), TYPE_INT, "legacy hoa_than_root_tiers is typed Array[int]")
	assert_eq(legacy.take_notice(), "", "legacy file emits no notice")

	# (e) Save/reload meta.hoa_than_root_tiers = [3, 1] through Godot float JSON parsing -> sorted unique Array[int] [1, 3]
	var rpath: String = _tmp_file("roundtrip_tiers.json")
	var rt := AchievementStore.new(rpath)
	rt.meta["hoa_than_root_tiers"] = [3, 1, 3]
	assert_true(rt.save(), "save with unsorted duplicate tiers succeeds")
	var reloaded := AchievementStore.new(rpath)
	assert_eq(reloaded.take_notice(), "", "float-int JSON reload triggers zero false quarantine")
	assert_eq(reloaded.backup_path, "", "float-int JSON reload creates no quarantine backup")
	var rt_tiers: Array = reloaded.meta.get("hoa_than_root_tiers", [])
	assert_eq(rt_tiers, [1, 3], "reloaded tiers normalized to sorted unique [1, 3]")
	assert_eq(rt_tiers.get_typed_builtin(), TYPE_INT, "reloaded tiers is typed Array[int]")

	# (f) Existing directory path refused cleanly without touching directory
	var dpath: String = _tmp_file("existing_dir")
	var abs_dir: String = ProjectSettings.globalize_path(dpath)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var dir_store := AchievementStore.new(dpath)
	assert_eq(dir_store.earned.size(), 0, "directory load leaves earned empty")
	assert_eq(dir_store.backup_path, "", "directory never quarantined")
	assert_true(dir_store.take_notice() != "", "directory load sets one-time notice")
	assert_eq(dir_store.take_notice(), "", "directory notice drained once")
	assert_false(dir_store.save(), "directory save() returns false")
	assert_true(DirAccess.dir_exists_absolute(abs_dir), "directory remains untouched")

	# (g) Unknown legacy/modded earned IDs survive save() / reload untouched
	var upath: String = _tmp_file("unknown_ids.json")
	_write_raw(upath, "{\"schema_version\": 1, \"earned\": {\"truc_co\": {\"life\": \"A\", \"year\": 100, \"age\": 30}, \"mod_custom_dao\": {\"life\": \"Mod\", \"year\": 999, \"age\": 88}}}")
	var ustore := AchievementStore.new(upath)
	assert_true(ustore.has("mod_custom_dao"), "unknown modded ID loaded")
	ustore.earn("ket_dan", {"life": "A", "year": 200, "age": 90})
	assert_true(ustore.save(), "save with unknown ID succeeds")
	var ureload := AchievementStore.new(upath)
	assert_true(ureload.has("truc_co"), "known ID preserved")
	assert_true(ureload.has("ket_dan"), "new ID persisted")
	assert_true(ureload.has("mod_custom_dao"), "unknown modded ID preserved intact across save/reload")
	assert_eq(str(ureload.earned["mod_custom_dao"]["life"]), "Mod", "unknown modded ID payload preserved")

	# Edge case: AchievementStore.new("") performs 0 filesystem calls and returns save() == true
	var spy := FaultOps.new()
	var mem := AchievementStore.new("", spy)
	mem.earn("truc_co", {"life": "Mem", "year": 1, "age": 20})
	assert_true(mem.save(), "in-memory store save() returns true")
	assert_eq(spy.call_count, 0, "AchievementStore.new('') performs zero filesystem calls")


func test_ac3_unified_test_run_isolation_and_achievements_file_precedence() -> void:
	var custom_path: String = _tmp_file("custom_ach.json")

	# Normal launch (empty args) -> user://achievements.json
	assert_eq(_MapScreenScript.resolve_achievements_path(PackedStringArray()), "user://achievements.json",
		"MapScreen normal launch uses user://achievements.json")
	var tm_normal: Dictionary = _TerminalMain.resolve_achievements_path(PackedStringArray())
	assert_true(bool(tm_normal.get("ok", false)), "TerminalMain normal launch ok")
	assert_eq(str(tm_normal.get("path", "")), "user://achievements.json", "TerminalMain normal launch uses user://achievements.json")

	# Every test flag without --achievements-file -> "" (in-memory only)
	var test_flag_sets: Array = [
		PackedStringArray(["--demo"]),
		PackedStringArray(["--shot-and-quit=out.png"]),
		PackedStringArray(["--shot-and-quit", "out.png"]),
		PackedStringArray(["--windowed-run"]),
		PackedStringArray(["--commands", "script.txt"]),
		PackedStringArray(["--commands=script.txt"]),
	]
	for flags in test_flag_sets:
		assert_eq(_MapScreenScript.resolve_achievements_path(flags), "", "MapScreen isolates %s to in-memory ''" % str(flags))
		var tm_iso: Dictionary = _TerminalMain.resolve_achievements_path(flags)
		assert_true(bool(tm_iso.get("ok", false)), "TerminalMain isolates %s cleanly" % str(flags))
		assert_eq(str(tm_iso.get("path", "")), "", "TerminalMain isolates %s to in-memory ''" % str(flags))

	# Explicit --achievements-file ALWAYS wins even alongside test flags (both space and = forms)
	var override_sets: Array = [
		PackedStringArray(["--achievements-file", custom_path]),
		PackedStringArray(["--achievements-file=" + custom_path]),
		PackedStringArray(["--demo", "--achievements-file", custom_path]),
		PackedStringArray(["--shot-and-quit=out.png", "--achievements-file", custom_path]),
		PackedStringArray(["--windowed-run", "--achievements-file=" + custom_path]),
		PackedStringArray(["--commands", "script.txt", "--achievements-file", custom_path]),
		PackedStringArray(["--demo", "--windowed-run", "--commands", "s.txt", "--achievements-file", custom_path]),
	]
	for flags in override_sets:
		assert_eq(_MapScreenScript.resolve_achievements_path(flags), custom_path, "MapScreen --achievements-file wins for %s" % str(flags))
		var tm_ov: Dictionary = _TerminalMain.resolve_achievements_path(flags)
		assert_true(bool(tm_ov.get("ok", false)), "TerminalMain --achievements-file ok for %s" % str(flags))
		assert_eq(str(tm_ov.get("path", "")), custom_path, "TerminalMain --achievements-file wins for %s" % str(flags))

	# Edge cases: missing path argument after --achievements-file fails cleanly without touching user://achievements.json
	var missing_sets: Array = [
		PackedStringArray(["--achievements-file"]),
		PackedStringArray(["--achievements-file="]),
		PackedStringArray(["--achievements-file", "--demo"]),
		PackedStringArray(["--achievements-file", "--commands"]),
	]
	for flags in missing_sets:
		assert_eq(_MapScreenScript.resolve_achievements_path(flags), "", "MapScreen missing --achievements-file value isolates to '' for %s" % str(flags))
		var tm_miss: Dictionary = _TerminalMain.resolve_achievements_path(flags)
		assert_false(bool(tm_miss.get("ok", true)), "TerminalMain rejects missing --achievements-file value for %s" % str(flags))
		assert_eq(str(tm_miss.get("path", "")), "", "TerminalMain missing value never falls back to user:// for %s" % str(flags))
		assert_true(str(tm_miss.get("error", "")) != "", "TerminalMain reports descriptive error for %s" % str(flags))

	# End-to-end TerminalMain.run() exits 1 on trailing --achievements-file
	assert_eq(_TerminalMain.run(PackedStringArray(["--achievements-file"])), 1,
		"TerminalMain.run() exits 1 cleanly on missing --achievements-file path")
