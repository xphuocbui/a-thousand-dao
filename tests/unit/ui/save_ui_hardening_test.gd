extends DaoTestSuite
## Unit tests for Slice 2B Wave 2 (Lane 5) — MapScreen, GameMenu & TerminalApp hardening
## (ADR-0006, ADR-0007, ADR-0011, ADR-0012; AC-SL-17, AC-SL-22, AC-SL-25a, AC-SL-27, AC-SL-29, AC-DC-13, AC-DC-15).

const _MapScreenScript := preload("res://src/ui/greybox/map_screen.gd")
const _MapSaveCoordinator := preload("res://src/ui/greybox/map_save_coordinator.gd")
const _TerminalAppScript := preload("res://src/debug_terminal/terminal_app.gd")


class _MissingDbSession:
	extends GameSession

	func _init(game_data: GameData, llm_service: LlmService, dao_do_tree: DaoDoTree) -> void:
		super(game_data, llm_service, dao_do_tree)

	func to_dict(_copy_tables: bool = true) -> Dictionary:
		return {"version": GameSession.SAVE_VERSION}

var _tmp_dirs: Array[String] = []
var _map_screens: Array[Control] = []
var _seq: int = 0


static func _collect_unparented_nodes(obj: Object, visited: Dictionary, out: Array[Node]) -> void:
	if obj == null or not is_instance_valid(obj):
		return
	var oid: int = obj.get_instance_id()
	if visited.has(oid):
		return
	visited[oid] = true
	for prop in obj.get_property_list():
		var v: Variant = obj.get(str(prop.name))
		if v is Node and is_instance_valid(v):
			var n := v as Node
			_collect_unparented_nodes(n, visited, out)
			if n.get_parent() == null:
				out.append(n)


func before_test() -> void:
	super()


func after_test() -> void:
	for ms in _map_screens:
		if is_instance_valid(ms):
			var visited: Dictionary = {}
			var orphans: Array[Node] = []
			_collect_unparented_nodes(ms, visited, orphans)
			for n in orphans:
				if is_instance_valid(n) and n != ms and n.get_parent() == null:
					n.free()
	_map_screens.clear()
	for dir_path in _tmp_dirs:
		_rm_tree(dir_path)
	_tmp_dirs.clear()
	super()


func _make_map_screen() -> Control:
	var ms: Control = auto_free(_MapScreenScript.new())
	_map_screens.append(ms)
	return ms


func _make_tmp_dir(tag: String) -> String:
	_seq += 1
	var rel: String = "user://test_save_ui_%d_%d_%d_%s" % [OS.get_process_id(), get_instance_id(), _seq, tag]
	var abs_p: String = ProjectSettings.globalize_path(rel)
	DirAccess.make_dir_recursive_absolute(abs_p)
	_tmp_dirs.append(abs_p)
	return rel


static func _rm_tree(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	for sub in DirAccess.get_directories_at(dir_path):
		_rm_tree(dir_path.path_join(sub))
	for name in DirAccess.get_files_at(dir_path):
		DirAccess.remove_absolute(dir_path.path_join(name))
	DirAccess.remove_absolute(dir_path)


static func _find(root: Node, node_name: String) -> Node:
	return root.find_child(node_name, true, false)


func _write_raw(path: String, text: String) -> void:
	var abs_p: String = ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(abs_p.get_base_dir())
	var f := FileAccess.open(abs_p, FileAccess.WRITE)
	assert_true(f != null, "failed to open temp file: " + abs_p)
	if f != null:
		f.store_string(text)
		f.close()


static func _file_stat(path: String) -> Dictionary:
	var abs_p: String = ProjectSettings.globalize_path(path)
	var f := FileAccess.open(abs_p, FileAccess.READ)
	var sz: int = int(f.get_length()) if f != null else -1
	if f != null:
		f.close()
	return {"mtime": int(FileAccess.get_modified_time(abs_p)), "size": sz}


func _make_menu(rows: Array = []) -> GameMenu:
	var m: GameMenu = auto_free(GameMenu.new())
	m.settings = PlayerSettings.new({"reduced_motion": {"default": false}}, "")
	m.saves = rows
	add_child(m)
	m.open_menu()
	return m


# --- 1. ADR-0012 GameMenu single-reader compliance & config injection --------------------------------

func test_game_menu_has_no_direct_fileaccess_assets_data_bypass_adr_0012() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/ui/windows/game_menu.gd")
	assert_false(src.contains("FileAccess"), "game_menu.gd must not use FileAccess directly (ADR-0012)")
	assert_false(src.contains("res://assets/data/"), "game_menu.gd must not hardcode assets/data JSON paths")

	var m := _make_menu()
	m.configure({"menu": {"banner": ""}, "saves": {"name_max": 32, "autosave_slots": 5}})
	m.show_page("save")
	var field := _find(m, "SaveName") as LineEdit
	assert_true(field != null, "SaveName LineEdit exists")
	assert_eq(field.max_length, 32, "SaveName max_length honors injected saves.name_max")


func test_ui_windows_json_defines_rolling_autosave_defaults_and_schema_version() -> void:
	var gd: GameData = TestFixtures.game_data()
	var wcfg: Dictionary = gd.file("ui_windows")
	assert_true(DataRegistry.is_json_int(wcfg.get("schema_version", null)) and int(wcfg["schema_version"]) >= 1,
		"ui_windows.json preserves schema_version >= 1")
	var saves_cfg: Dictionary = Dictionary(wcfg.get("saves", {}))
	assert_true(DataRegistry.is_json_int(saves_cfg.get("autosave_interval_seasons", null)) and int(saves_cfg["autosave_interval_seasons"]) >= 1,
		"ui_windows.json defines positive saves.autosave_interval_seasons")
	assert_true(DataRegistry.is_json_int(saves_cfg.get("autosave_slots", null)) and int(saves_cfg["autosave_slots"]) >= 2,
		"ui_windows.json defines rolling saves.autosave_slots ring size")
	assert_true(saves_cfg.get("autosave_on_quit", null) is bool, "ui_windows.json defines bool saves.autosave_on_quit")


# --- 2. GameMenu.slot_name (TextNorm.safe_slot_stem + DOS device defense) ----------------------------

func test_game_menu_slot_name_uses_text_norm_and_blocks_dos_devices() -> void:
	assert_eq(GameMenu.slot_name("  Lâm — Trúc Cơ #2!  "), "lam_truc_co_2", "folds Vietnamese diacritics")
	assert_eq(GameMenu.slot_name("L\u0061\u0302m Phong"), "lam_phong", "canonicalizes NFD before folding")
	assert_eq(GameMenu.slot_name("CON"), "slot_con", "prefixes Windows reserved CON")
	assert_eq(GameMenu.slot_name("Còn"), "slot_con", "prefixes Vietnamese Còn after folding to con")
	assert_eq(GameMenu.slot_name("Côn"), "slot_con", "prefixes Vietnamese Côn after folding to con")
	assert_eq(GameMenu.slot_name("NUL"), "slot_nul", "prefixes Windows reserved NUL")
	assert_eq(GameMenu.slot_name("com1"), "slot_com1", "prefixes Windows reserved COM1")
	assert_eq(GameMenu.slot_name("LPT9"), "slot_lpt9", "prefixes Windows reserved LPT9")
	assert_eq(GameMenu.slot_name(".."), "save", "dot-only falls back to save")
	assert_eq(GameMenu.slot_name("\u0001\u001f"), "save", "control chars stripped and fall back to save")
	var long_stem: String = GameMenu.slot_name("a".repeat(120))
	assert_true(long_stem.to_utf8_buffer().size() <= 64, "slot_name stays <= 64 UTF-8 bytes")


# --- 3. Case-insensitive overwrite guard & confirmed slot deletion -----------------------------------

func test_game_menu_case_insensitive_overwrite_arms_existing_slot_casing() -> void:
	var m := _make_menu([
		{"slot": "MySave", "name": "MySave", "date": "Xuân 1200", "realm": "Luyện Khí", "time": "t", "ok": true},
	])
	m.show_page("save")
	var got: Array = []
	m.save_requested.connect(func(n: String, slot: String): got.append([n, slot]))
	m._save_as("mysave", "")
	assert_eq(got, [], "case-insensitive collision does not silently overwrite")
	var confirm := _find(m, "ConfirmOverwrite") as Button
	assert_true(confirm != null, "ConfirmOverwrite activates on the matched MySave row")
	assert_true(m.status_text().contains("MySave"), "status names the existing slot casing")
	confirm.pressed.emit()
	assert_eq(got, [["mysave", "MySave"]], "confirming overwrite targets the existing matched slot")


func test_game_menu_delete_requires_confirm_and_cleans_slot_and_sidecar() -> void:
	var m := _make_menu([
		{"slot": "alpha", "name": "Alpha", "date": "Xuân 1200", "realm": "Trúc Cơ", "time": "t", "ok": true},
		{"slot": "bad_old", "name": "Old", "date": "", "realm": "", "time": "", "ok": false, "reason": "Incompatible"},
	])
	m.show_page("load")
	var deleted: Array = []
	m.delete_requested.connect(func(slot: String): deleted.append(slot))

	# First click arms; cancel emits nothing
	(_find(m, "Delete_alpha") as Button).pressed.emit()
	assert_eq(deleted, [], "first Delete press only arms confirmation")
	(_find(m, "CancelDelete") as Button).pressed.emit()
	assert_true(_find(m, "Delete_alpha") != null, "CancelDelete disarms cleanly")

	# Incompatible (ok == false) saves remain deletable
	var bad_del := _find(m, "Delete_bad_old") as Button
	assert_true(bad_del != null and not bad_del.disabled, "Delete stays enabled on incompatible saves")
	bad_del.pressed.emit()
	(_find(m, "ConfirmDelete") as Button).pressed.emit()
	assert_eq(deleted, ["bad_old"], "ConfirmDelete emits delete_requested for armed slot")

	# Disk cleanup: delete_save_slot removes <slot>.json, <slot>.json.swap, and meta/<slot>.json
	var dir: String = _make_tmp_dir("delete_slot")
	var store := SaveStore.new(dir)
	var meta_store := SaveStore.new(dir.path_join("meta"))
	assert_eq(store.write("alpha", {"version": 3}), OK)
	assert_eq(meta_store.write("alpha", {"name": "Alpha", "version": 3}), OK)
	var abs_swap: String = store.describe_path("alpha") + ".swap"
	_write_raw(abs_swap, '{"version": 3}')
	assert_eq(_MapScreenScript.delete_save_slot(dir, "alpha"), OK)
	assert_false(FileAccess.file_exists(store.describe_path("alpha")), "save file removed")
	assert_false(FileAccess.file_exists(abs_swap), "orphan .swap removed")
	assert_false(FileAccess.file_exists(meta_store.describe_path("alpha")), "paired meta sidecar removed")


func test_game_menu_renders_sidecarless_reason_without_blank_separators_and_ended_readonly() -> void:
	var m := _make_menu([
		{"slot": "term_save", "name": "term_save", "date": "", "realm": "", "time": "", "ok": true,
			"reason": "No details for this file (an older save).", "playthrough_mode": KarmicRules.MODE_ONE_LIFE},
	])
	m.show_page("load")
	var card: Node = _find(m, "LoadCard_term_save")
	assert_true(card != null, "sidecar-less row card exists")
	var labels: Array = card.find_children("*", "Label", true, false)
	var main_label: Label = labels[0] as Label
	assert_true(main_label.text.contains("No details for this file (an older save)."),
		"ok == true sidecar-less row displays non-empty reason")
	assert_false(main_label.text.contains(" ·  · "), "no blank metadata separators rendered")
	assert_false(main_label.text.contains("One Life"), "mode badge is not duplicated in main label text")
	assert_true(_find(m, "ModeBadge_term_save") != null, "dedicated mode badge label exists")
	assert_true(main_label.accessibility_name.contains("One Life"), "screen-reader name retains playthrough mode")

	# Read-only "ended" mode disables Save & SaveAndQuit while keeping New Game / Load Game enabled
	m.read_only_ended = true
	m.show_page("menu")
	assert_true((_find(m, "Save") as Button).disabled, "Save is disabled in ended read-only mode")
	assert_false((_find(m, "Load") as Button).disabled, "Load remains enabled in ended read-only mode")
	assert_false((_find(m, "NewGame") as Button).disabled, "NewGame remains enabled in ended read-only mode")
	assert_false((_find(m, "Resume") as Button).disabled, "Resume remains enabled for chronicle inspection")
	(_find(m, "Quit") as Button).pressed.emit()
	assert_true((_find(m, "SaveAndQuit") as Button).disabled, "SaveAndQuit is disabled in ended read-only mode")
	assert_false((_find(m, "QuitNow") as Button).disabled, "QuitNow remains enabled in ended read-only mode")


# --- 4. ADR-0007 4-key "frontend" typed load guards & malformed-key fallbacks ------------------------

func test_frontend_block_typed_load_guards_and_malformed_fallbacks_adr_0007() -> void:
	# Valid 4-key payload
	var full: Dictionary = _MapScreenScript.parse_frontend_block({
		"outliner_pins": ["p1", "p2"],
		"focus_baselines": {"cultivate": "safe", "explore": "caution"},
		"once_per_bottleneck": true,
		"once_per_lifespan": true,
	})
	assert_true(bool(full.has_pins))
	assert_eq(full.outliner_pins, ["p1", "p2"])
	assert_eq(full.focus_baselines, {"cultivate": "safe", "explore": "caution"})
	assert_true(bool(full.once_per_bottleneck))
	assert_true(bool(full.once_per_lifespan))

	# Null or non-Dictionary block -> live pins untouched, Phase C keys defaulted
	for bad_root in [null, 42, "oops", [1, 2, 3]]:
		var res: Dictionary = _MapScreenScript.parse_frontend_block(bad_root)
		assert_false(bool(res.has_pins), "non-Dictionary block leaves live pins untouched")
		assert_eq(res.focus_baselines, {})
		assert_false(bool(res.once_per_bottleneck))
		assert_false(bool(res.once_per_lifespan))

	# Legacy 2026-11-24 block (only outliner_pins)
	var legacy: Dictionary = _MapScreenScript.parse_frontend_block({"outliner_pins": ["p9"]})
	assert_true(bool(legacy.has_pins))
	assert_eq(legacy.outliner_pins, ["p9"])
	assert_eq(legacy.focus_baselines, {})
	assert_false(bool(legacy.once_per_bottleneck))
	assert_false(bool(legacy.once_per_lifespan))

	# Mixed malformed keys: each key validated independently without aborting valid siblings
	var mixed_a: Dictionary = _MapScreenScript.parse_frontend_block({
		"outliner_pins": 123,
		"focus_baselines": {"travel:l1": "high"},
		"once_per_bottleneck": true,
		"once_per_lifespan": "yes",
	})
	assert_false(bool(mixed_a.has_pins), "mistyped outliner_pins (int) ignored cleanly")
	assert_eq(mixed_a.focus_baselines, {"travel:l1": "high"}, "valid focus_baselines still restored")
	assert_true(bool(mixed_a.once_per_bottleneck), "valid bool still restored")
	assert_false(bool(mixed_a.once_per_lifespan), "mistyped string bool defaults to false")

	var mixed_b: Dictionary = _MapScreenScript.parse_frontend_block({
		"outliner_pins": ["p3"],
		"focus_baselines": ["not", "a", "dict"],
		"once_per_bottleneck": 1,
		"once_per_lifespan": null,
	})
	assert_true(bool(mixed_b.has_pins) and mixed_b.outliner_pins == ["p3"], "mistyped siblings never abort pin restore")
	assert_eq(mixed_b.focus_baselines, {})
	assert_false(bool(mixed_b.once_per_bottleneck))
	assert_false(bool(mixed_b.once_per_lifespan))

	# Verify live OutlinerPins stays untouched when MapScreen restores malformed outliner_pins
	var ms: Control = _make_map_screen()
	ms._pins = OutlinerPins.new("", 12)
	ms._pins.pin("7:p0", "keep_me")
	ms._restore_frontend_block("7:p0", {"outliner_pins": 999, "once_per_lifespan": true})
	assert_eq(ms._pins.pins("7:p0"), ["keep_me"], "live pins untouched on malformed outliner_pins")
	assert_true(ms._once_per_lifespan, "valid sibling key restored")
	ms._clear_frontend_life_flags()
	assert_eq(ms._focus_baselines, {})
	assert_false(ms._once_per_bottleneck)
	assert_false(ms._once_per_lifespan)


# --- 5. build_save_rows() allowlist, staleness, fail-closed version gates & v2 refusal ---------------

func test_build_save_rows_allowlist_staleness_fail_closed_and_v2_refusal() -> void:
	var dir: String = _make_tmp_dir("save_rows")
	var store := SaveStore.new(dir)
	var meta := SaveStore.new(dir.path_join("meta"))
	var versions := {"map_version": "map_v1", "provinces_version": 2, "world_data_version": 1}

	# 1) Fresh valid save + sidecar
	store.write("good_slot", {"version": 3, "payload": "ok"})
	var st_good: Dictionary = _file_stat(store.describe_path("good_slot"))
	meta.write("good_slot", {
		"name": "Good Save", "date": "Xuân, Year 1200", "realm": "Luyện Khí", "time": "2026-11-30",
		"unix": 5000, "playthrough_mode": KarmicRules.MODE_CONTINUE, "playthrough_status": KarmicRules.STATUS_ACTIVE,
		"version": 3, "map_version": "map_v1", "provinces_version": 2, "world_data_version": 1,
		"save_mtime": st_good.mtime, "save_size": st_good.size,
	})

	# 2) Hostile/poisoned sidecar trying to spoof ok/slot/reason + extra keys with bad version
	store.write("poison_slot", {"version": 99})
	var st_poison: Dictionary = _file_stat(store.describe_path("poison_slot"))
	meta.write("poison_slot", {
		"slot": "hijacked", "ok": true, "reason": "", "injected_key": "boom",
		"name": "Poison", "unix": 4000, "version": 99,
		"map_version": "map_v1", "provinces_version": 2, "world_data_version": 1,
		"save_mtime": st_poison.mtime, "save_size": st_poison.size,
	})

	# 3) Retired v2 300-level ladder sidecar
	store.write("v2_slot", {"version": 2})
	var st_v2: Dictionary = _file_stat(store.describe_path("v2_slot"))
	meta.write("v2_slot", {
		"name": "Old 300 Ladder", "unix": 3500, "version": 2,
		"map_version": "map_v1", "provinces_version": 2, "world_data_version": 1,
		"save_mtime": st_v2.mtime, "save_size": st_v2.size,
	})

	# 4) Fresh sidecar omitting provinces_version -> MUST fail closed
	store.write("missing_prov", {"version": 3})
	var st_mp: Dictionary = _file_stat(store.describe_path("missing_prov"))
	meta.write("missing_prov", {
		"name": "Missing Prov", "unix": 3000, "version": 3,
		"map_version": "map_v1", "world_data_version": 1,
		"save_mtime": st_mp.mtime, "save_size": st_mp.size,
	})

	# 5) Fresh sidecar omitting world_data_version -> MUST fail closed
	store.write("missing_wdv", {"version": 3})
	var st_mw: Dictionary = _file_stat(store.describe_path("missing_wdv"))
	meta.write("missing_wdv", {
		"name": "Missing WDV", "unix": 2500, "version": 3,
		"map_version": "map_v1", "provinces_version": 2,
		"save_mtime": st_mw.mtime, "save_size": st_mw.size,
	})

	# 6) Fresh sidecar omitting map_version -> MUST fail closed
	store.write("missing_map", {"version": 3})
	var st_mm: Dictionary = _file_stat(store.describe_path("missing_map"))
	meta.write("missing_map", {
		"name": "Missing Map", "unix": 2000, "version": 3,
		"provinces_version": 2, "world_data_version": 1,
		"save_mtime": st_mm.mtime, "save_size": st_mm.size,
	})

	# 7) Stale sidecar (save_size mismatch) -> falls back to sidecar-less notice (ok == true)
	store.write("stale_slot", {"version": 3, "payload": "rewritten_by_external_tool_longer"})
	var st_stale: Dictionary = _file_stat(store.describe_path("stale_slot"))
	meta.write("stale_slot", {
		"name": "Stale Old Name", "date": "Fake Date", "unix": 99999,
		"version": 99, "map_version": "wrong", "provinces_version": 999, "world_data_version": 999,
		"save_mtime": st_stale.mtime, "save_size": st_stale.size + 123,
	})

	var raw_rows: Array = _MapScreenScript.build_save_rows(dir, versions)
	var rows: Array = _MapScreenScript.localize_save_rows(raw_rows, TestFixtures.test_loc("en"))
	var by_slot: Dictionary = {}
	for r in rows:
		by_slot[str(r.slot)] = r

	assert_true(bool(by_slot["good_slot"].ok) and str(by_slot["good_slot"].reason) == "", "fresh matching sidecar is ok")
	assert_eq(str(by_slot["good_slot"].name), "Good Save")
	assert_eq(str(by_slot["good_slot"].playthrough_mode), KarmicRules.MODE_CONTINUE)

	assert_true(by_slot.has("poison_slot"), "allowlist preserves real slot name against hijack")
	assert_false(by_slot["poison_slot"].has("injected_key"), "allowlist drops arbitrary sidecar keys")
	assert_false(bool(by_slot["poison_slot"].ok), "poisoned ok:true cannot bypass version gate")

	assert_false(bool(by_slot["v2_slot"].ok), "v2 sidecar refused")
	assert_eq(str(by_slot["v2_slot"].reason), "This save uses the old 300-level ladder and cannot be loaded.",
		"v2 sidecar mirrors load_dict 300-level ladder refusal message")

	assert_false(bool(by_slot["missing_prov"].ok), "missing provinces_version fails closed")
	assert_false(bool(by_slot["missing_wdv"].ok), "missing world_data_version fails closed")
	assert_false(bool(by_slot["missing_map"].ok), "missing map_version fails closed")

	assert_true(bool(by_slot["stale_slot"].ok), "stale sidecar falls back to loadable sidecar-less row")
	assert_eq(str(by_slot["stale_slot"].name), "stale_slot", "stale sidecar display name is discarded")
	assert_eq(str(by_slot["stale_slot"].date), "", "stale sidecar date is discarded")
	assert_true(str(by_slot["stale_slot"].reason).contains("No details"), "stale sidecar shows fallback notice")


# --- 6. Rolling autosave ring rotation & manual-slot safety (AC-SL-29) -------------------------------

func test_rolling_autosave_rotates_ring_and_never_touches_manual_slots() -> void:
	var dir: String = _make_tmp_dir("autosave_ring")
	var store := SaveStore.new(dir)
	var meta := SaveStore.new(dir.path_join("meta"))
	# Seed manual player saves that must NEVER be overwritten
	store.write("hero_manual", {"marker": "manual_1"})
	store.write("autosave", {"marker": "terminal_default"})

	# Cold start fills autosave_1, autosave_2, autosave_3, then wraps to autosave_1
	var p1: Dictionary = _MapScreenScript.next_autosave_slot(dir, 3, 0)
	assert_eq(p1.slot, "autosave_1")
	store.write(p1.slot, {"seq": 1})
	meta.write(p1.slot, {"unix": 100})

	var p2: Dictionary = _MapScreenScript.next_autosave_slot(dir, 3, int(p1.index))
	assert_eq(p2.slot, "autosave_2")
	store.write(p2.slot, {"seq": 2})
	meta.write(p2.slot, {"unix": 200})

	var p3: Dictionary = _MapScreenScript.next_autosave_slot(dir, 3, int(p2.index))
	assert_eq(p3.slot, "autosave_3")
	store.write(p3.slot, {"seq": 3})
	meta.write(p3.slot, {"unix": 300})

	var p4: Dictionary = _MapScreenScript.next_autosave_slot(dir, 3, int(p3.index))
	assert_eq(p4.slot, "autosave_1", "ring wraps from K back to 1")

	# Fresh session bootstrap (last_index == 0) picks oldest unix timestamp (autosave_2 if autosave_1 was just updated)
	meta.write("autosave_1", {"unix": 400})
	var p_boot: Dictionary = _MapScreenScript.next_autosave_slot(dir, 3, 0)
	assert_eq(p_boot.slot, "autosave_2", "cold bootstrap recycles oldest autosave slot")

	# Manual saves remain completely untouched
	assert_eq(Dictionary(store.read("hero_manual")).get("marker"), "manual_1")
	assert_eq(Dictionary(store.read("autosave")).get("marker"), "terminal_default")


# --- 7. Quit & Save auto-disambiguation within <= 64 UTF-8 bytes -------------------------------------

func test_quit_and_save_disambiguate_slot_ci_and_64_byte_cap() -> void:
	var existing := PackedStringArray(["Lam_Phong_Xuan_1200", "lam_phong_xuan_1200_2"])
	assert_eq(_MapScreenScript.disambiguate_slot("Brand New", existing), "brand_new", "free stem stays as-is")
	assert_eq(_MapScreenScript.disambiguate_slot("Lâm Phong, Xuân 1200", existing), "lam_phong_xuan_1200_3",
		"skips case-insensitive base and _2 to pick _3")

	var max_base: String = "x".repeat(64)
	var full_existing := PackedStringArray([max_base, "x".repeat(62) + "_2"])
	var disamb: String = _MapScreenScript.disambiguate_slot(max_base, full_existing)
	assert_eq(disamb, "x".repeat(62) + "_3", "trims 64-byte base so disambiguated suffix fits")
	assert_true(disamb.to_utf8_buffer().size() <= 64, "disambiguated slot stays <= 64 UTF-8 bytes")


# --- 8. Fail-fast startup guard (ADR-0012), unified _is_test_run & quarantine notices (ADR-0011) -----

func test_map_screen_startup_data_error_guard_and_quarantine_notice_alert() -> void:
	var broken_dir: String = _make_tmp_dir("broken_data")
	_write_raw(broken_dir.path_join("broken.json"), '{"not_valid": [')
	var broken_gd: GameData = GameData.load_from(broken_dir)
	assert_false(broken_gd.registry.errors.is_empty(), "broken dir records registry errors")

	var ms: Control = _make_map_screen()
	var halted: bool = ms._handle_startup_data_errors(broken_gd, false)
	assert_true(halted, "startup guard halts on non-empty gd.registry.errors")
	assert_true(ms.session == null and ms._job_kind == "", "session stays null and no job starts")
	var fatal_panel: Node = _find(ms, "FatalDataErrorPanel")
	assert_true(fatal_panel != null, "unthemed FatalDataErrorPanel is displayed")
	var fatal_body := _find(ms, "FatalDataErrorBody") as Label
	assert_true(fatal_body != null and fatal_body.text.contains("broken.json"), "fatal panel lists error details")

	# Unified _is_test_run() isolates --demo, --shot-and-quit, AND --windowed-run across stores
	ms._wcfg = {"saves": {"dir": "user://saves"}}
	for flag_set in [
		PackedStringArray(["--demo"]),
		PackedStringArray(["--shot-and-quit=out.png"]),
		PackedStringArray(["--windowed-run"]),
	]:
		ms._args = flag_set
		assert_true(ms._is_test_run(), "test flag recognized: %s" % str(flag_set))
		assert_eq(ms._saves_dir(), "user://saves_test", "saves isolated for %s" % str(flag_set))
		assert_eq(ms._codex_path(), "", "CodexStore isolated in-memory for %s" % str(flag_set))
		assert_eq(ms._achievements_path(), "", "AchievementStore isolated in-memory for %s" % str(flag_set))

	ms._args = PackedStringArray(["--windowed-run", "--codex-file=user://c.json", "--achievements-file=user://a.json"])
	assert_eq(ms._codex_path(), "user://c.json", "--codex-file overrides test isolation")
	assert_eq(ms._achievements_path(), "user://a.json", "--achievements-file overrides test isolation")

	# Profile quarantine notices drain from CodexStore & AchievementStore into non-auto-dismissing alert
	var pdir: String = _make_tmp_dir("quarantine_ui")
	var cpath: String = pdir.path_join("codex.json")
	var apath: String = pdir.path_join("achievements.json")
	_write_raw(cpath, "{not json")
	_write_raw(apath, "[1, 2, 3]")
	ms._codex_store = CodexStore.new(cpath)
	ms._achievement_store = AchievementStore.new(apath)
	var drained: Array[String] = ms._drain_profile_notices()
	assert_eq(drained.size(), 2, "both Codex and Achievements quarantine notices drained")
	assert_eq(ms._codex_store.take_notice(), "", "Codex notice cleared after drain")
	assert_eq(ms._achievement_store.take_notice(), "", "Achievement notice cleared after drain")
	var alert_panel: Node = _find(ms, "ProfileNoticeAlert")
	assert_true(alert_panel != null and (alert_panel as Control).visible, "persistent ProfileNoticeAlert is visible")
	var alert_body := _find(ms, "ProfileNoticeBody") as Label
	assert_true(alert_body.text.contains("Codex") and alert_body.text.contains("Achievements"),
		"alert displays both quarantine notices")
	(_find(ms, "DismissProfileNotice") as Button).pressed.emit()
	await get_tree().process_frame
	assert_true(ms._profile_notice_panel == null, "alert closes only when explicitly dismissed")


# --- 9. TerminalApp._save() stale sidecar removal & _load() old.shutdown() ---------------------------

func test_terminal_app_save_removes_stale_sidecar_and_load_shuts_down_old_session() -> void:
	var gd: GameData = TestFixtures.game_data()
	var dir: String = _make_tmp_dir("terminal_sidecar")
	var meta_store := SaveStore.new(dir.path_join("meta"))
	assert_eq(meta_store.write("term_slot", {"name": "Stale UI Sidecar", "version": 3}), OK)
	assert_true(FileAccess.file_exists(meta_store.describe_path("term_slot")), "pre-existing sidecar present")

	var io := TerminalIO.new()
	io.capture = true
	var llm := LlmService.new(gd)
	llm.enabled = false
	var app := _TerminalAppScript.new(gd, llm, io)
	app.store = SaveStore.new(dir)
	var s: GameSession = TestFixtures.cached_session(7, {"mode": "roll", "name": "Test", "gender": "male", "origin": "tan_tu"}, gd, llm, CodexStore.new(""))
	app.session = s

	app._save(["term_slot"])
	assert_true(FileAccess.file_exists(app.store.describe_path("term_slot")), "terminal save file written")
	assert_false(FileAccess.file_exists(meta_store.describe_path("term_slot")),
		"TerminalApp._save removes stale meta/<slot>.json sidecar (ADR-0011 §6.3 / AC-SL-17)")

	# Reloading into a new session replaces app.session cleanly and calls old.shutdown()
	var old_session: GameSession = app.session
	app._load(["term_slot"])
	assert_true(app.session != null and app.session != old_session, "TerminalApp._load swaps to loaded session")
	if app.session != null:
		app.session.shutdown()


# --- 10. MapSaveCoordinator UTF-8 byte-cap disambiguation & missing-db execute_save_job guard --------

func test_map_save_coordinator_disambiguate_utf8_byte_cap_and_missing_db_save_job() -> void:
	# 1. _trim_utf8_bytes never cuts mid-codepoint on 3-byte CJK or multi-byte Vietnamese strings.
	var cjk_trimmed: String = _MapSaveCoordinator._trim_utf8_bytes("太上忘情道君", 7)
	assert_eq(cjk_trimmed, "太上", "7-byte cap trims 3-byte CJK cleanly to 2 chars (6 bytes)")
	assert_true(cjk_trimmed.to_utf8_buffer().size() <= 7, "trimmed CJK stays within UTF-8 byte cap")
	var vi_trimmed: String = _MapSaveCoordinator._trim_utf8_bytes("Đạo Hữu", 5)
	assert_true(vi_trimmed.to_utf8_buffer().size() <= 5, "trimmed Vietnamese stays within 5 UTF-8 bytes")

	# 2. Multi-byte Vietnamese stem right at the 64-byte UTF-8 cap disambiguates cleanly without stripping suffix.
	var long_vi_raw: String = "Đạo Hữu Trường Sinh Bất Lão " + "Ất ".repeat(24)
	var base_vi: String = TextNorm.safe_slot_stem(long_vi_raw, TextNorm.DEFAULT_SLOT_MAX_BYTES)
	assert_true(base_vi.to_utf8_buffer().size() <= 64, "base Vietnamese stem <= 64 UTF-8 bytes")
	var taken_vi := PackedStringArray([base_vi])
	for expected_n in range(2, 12):
		var picked: String = _MapSaveCoordinator.disambiguate_slot(long_vi_raw, taken_vi, 64)
		assert_true(picked.to_utf8_buffer().size() <= 64, "disambiguated slot #%d <= 64 UTF-8 bytes" % expected_n)
		assert_true(picked.ends_with("_%d" % expected_n), "disambiguated slot #%d keeps _%d suffix: %s" % [expected_n, expected_n, picked])
		assert_false(taken_vi.has(picked), "disambiguated slot #%d never collides with existing slots" % expected_n)
		taken_vi.append(picked)

	# 3. Pure CJK stem under tight 16-byte cap crossing _9 -> _10 suffix width stays <= 16 bytes with zero collisions.
	var cjk_raw: String = "太上忘情道君".repeat(8)
	var base_cjk: String = TextNorm.safe_slot_stem(cjk_raw, 16)
	var taken_cjk := PackedStringArray([base_cjk])
	for expected_n in range(2, 12):
		var picked_cjk: String = _MapSaveCoordinator.disambiguate_slot(cjk_raw, taken_cjk, 16)
		assert_true(picked_cjk.to_utf8_buffer().size() <= 16, "CJK slot #%d <= 16 UTF-8 bytes" % expected_n)
		assert_true(picked_cjk.ends_with("_%d" % expected_n), "CJK slot #%d retains _%d suffix: %s" % [expected_n, expected_n, picked_cjk])
		assert_false(taken_cjk.has(picked_cjk), "CJK slot #%d never collides" % expected_n)
		taken_cjk.append(picked_cjk)

	# 4. execute_save_job fails cleanly with ERR_INVALID_DATA when serialized payload omits "db" and writes no files.
	var gd: GameData = TestFixtures.game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var stub_session := _MissingDbSession.new(gd, llm, TestFixtures.tree())
	var dir: String = _make_tmp_dir("missing_db_job")
	var job_res: Dictionary = _MapSaveCoordinator.execute_save_job(
		stub_session,
		{
			"saves_dir": dir,
			"slot": "missing_db_slot",
			"name": "Missing DB",
			"autosave": false,
			"versions": {},
		}
	)
	assert_false(bool(job_res.get("ok", true)), "execute_save_job fails cleanly when db is missing")
	assert_eq(int(job_res.get("err", OK)), ERR_INVALID_DATA, "missing db returns ERR_INVALID_DATA")
	assert_eq(str(job_res.get("slot", "")), "missing_db_slot", "result echoes normalized slot name")
	assert_true(job_res.get("rows") is Array, "result returns save rows array")
	assert_false(FileAccess.file_exists(SaveStore.new(dir).describe_path("missing_db_slot")), "no save json written on missing db")
	assert_false(FileAccess.file_exists(SaveStore.new(dir.path_join("meta")).describe_path("missing_db_slot")), "no meta sidecar written on missing db")


# --- 11. Save-and-Quit / Autosave Failure Recovery & Quick-Load Failure Safety (2026-12-14 C1-E) ----

func test_save_and_quit_primary_failure_cancels_quit_releases_busy_and_surfaces_error() -> void:
	var ms: Control = _make_map_screen()
	ms._menu.visible = true
	ms._menu.set_busy(true, "Saving...")
	ms._quit_after_save = true
	ms._quit_mode = "save_and_quit"
	ms._quitting_in_progress = true
	ms._save_target = {"name": "Hero Save", "slot": "hero_save", "autosave": false, "quicksave": false}

	ms._on_save_done({
		"ok": false,
		"err": ERR_FILE_CANT_WRITE,
		"meta_err": OK,
		"slot": "hero_save",
		"name": "Hero Save",
		"autosave": false,
		"rows": [],
	})

	assert_false(ms._quit_after_save, "primary save failure clears armed _quit_after_save flag")
	assert_eq(ms._quit_mode, "", "primary save failure clears _quit_mode")
	assert_false(ms._quitting_in_progress, "primary save failure cancels _quitting_in_progress")
	assert_false(ms._menu._busy, "primary save failure releases GameMenu busy state")
	assert_true(ms._save_target.is_empty(), "primary save failure clears _save_target")
	assert_true(ms._menu.status_text().contains(str(ERR_FILE_CANT_WRITE)),
		"visible menu status surfaces primary save error code")
	assert_true(ms._menu._status.visible, "menu status label is visible on primary save failure")

	# Even when menu is closed, a manual save-and-quit failure must still surface visible HUD feedback
	ms._menu.visible = false
	ms._menu.set_busy(true, "Saving...")
	ms._quit_after_save = true
	ms._quit_mode = "save_and_quit"
	ms._quitting_in_progress = true
	ms._toast_stack.clear_all()
	ms._on_save_done({
		"ok": false,
		"err": ERR_CANT_CREATE,
		"meta_err": OK,
		"slot": "hero_save",
		"name": "Hero Save",
		"autosave": false,
		"rows": [],
	})
	assert_false(ms._quit_after_save, "closed-menu save failure cancels quit")
	assert_false(ms._menu._busy, "closed-menu save failure releases busy state")
	assert_true(ms._turn_note.visible and ms._turn_note.text.contains(str(ERR_CANT_CREATE)),
		"closed-menu save failure surfaces visible turn note")
	assert_eq(ms._toast_stack.visible_count(), 1, "closed-menu save failure pushes visible warning toast")
	await get_tree().process_frame


func test_autosave_on_quit_failure_cancels_quit_and_surfaces_visible_error() -> void:
	var ms: Control = _make_map_screen()

	# 1. WM-close / menu-closed autosave-on-quit failure: must NOT exit, must surface toast & turn note
	ms._menu.visible = false
	ms._menu.set_busy(true, "Autosaving...")
	ms._quit_after_save = true
	ms._quit_mode = "autosave_and_quit"
	ms._quitting_in_progress = true
	ms._save_target = {"name": "Autosave 1", "slot": "autosave_1", "autosave": true, "quicksave": false}

	ms._on_save_done({
		"ok": false,
		"err": ERR_CANT_CREATE,
		"meta_err": OK,
		"slot": "autosave_1",
		"name": "Autosave 1",
		"autosave": true,
		"rows": [],
	})

	assert_false(ms._quit_after_save, "failed autosave on quit cancels armed quit flag")
	assert_eq(ms._quit_mode, "", "failed autosave on quit clears _quit_mode")
	assert_false(ms._quitting_in_progress, "failed autosave on quit resets _quitting_in_progress")
	assert_false(ms._menu._busy, "failed autosave on quit releases GameMenu busy state")
	assert_true(ms._turn_note.visible and ms._turn_note.text.contains(str(ERR_CANT_CREATE)),
		"failed autosave on quit surfaces visible HUD error note")
	assert_eq(ms._toast_stack.visible_count(), 1, "failed autosave on quit pushes visible warning toast")
	assert_eq(str(ms._toast_stack.visible_records()[0].get("kind", "")), "warning",
		"failed autosave toast uses warning kind")

	# 2. Menu-open autosave-on-quit failure: cancels quit, releases busy, surfaces error in GameMenu
	ms._toast_stack.clear_all()
	ms._menu.visible = true
	ms._menu.set_busy(true, "Autosaving...")
	ms._quit_after_save = true
	ms._quit_mode = "autosave_and_quit"
	ms._quitting_in_progress = true
	ms._save_target = {"name": "Autosave 2", "slot": "autosave_2", "autosave": true, "quicksave": false}

	ms._on_save_done({
		"ok": false,
		"err": ERR_FILE_CANT_WRITE,
		"meta_err": OK,
		"slot": "autosave_2",
		"name": "Autosave 2",
		"autosave": true,
		"rows": [],
	})

	assert_false(ms._quit_after_save, "menu-open autosave failure cancels quit")
	assert_eq(ms._quit_mode, "", "menu-open autosave failure clears _quit_mode")
	assert_false(ms._quitting_in_progress, "menu-open autosave failure clears _quitting_in_progress")
	assert_false(ms._menu._busy, "menu-open autosave failure releases GameMenu busy state")
	assert_true(ms._menu.status_text().contains(str(ERR_FILE_CANT_WRITE)),
		"menu-open autosave failure displays error code in GameMenu status")
	await get_tree().process_frame


func test_save_done_metadata_only_partial_failure_surfaces_warning_and_releases_busy() -> void:
	var ms: Control = _make_map_screen()

	# 1. Menu-open save: primary save OK, sidecar metadata write failed -> releases busy & shows partial warning
	ms._menu.visible = true
	ms._menu.set_busy(true, "Saving...")
	ms._quit_after_save = false
	ms._save_target = {"name": "Hero Slot", "slot": "hero_slot", "autosave": false, "quicksave": false}
	ms._on_save_done({
		"ok": true,
		"err": OK,
		"meta_err": ERR_CANT_CREATE,
		"slot": "hero_slot",
		"name": "Hero Slot",
		"autosave": false,
		"rows": [],
	})
	var expected_warn: String = ms._t(
		"ui.map.saved_as_file_json_but_save_details_could_no",
		{"p0": "Hero Slot", "p1": "hero_slot"}
	)
	assert_false(ms._menu._busy, "metadata-only warning still releases GameMenu busy state")
	assert_eq(ms._menu.status_text(), expected_warn,
		"metadata-only sidecar failure displays partial-save warning in GameMenu")

	# 2. Quicksave with menu closed: primary save OK, sidecar failed -> surfaces warning toast (not plain ok)
	ms._menu.visible = false
	ms._toast_stack.clear_all()
	ms._save_target = {"name": "Quicksave", "slot": "quicksave", "autosave": false, "quicksave": true}
	ms._on_save_done({
		"ok": true,
		"err": OK,
		"meta_err": ERR_FILE_CANT_WRITE,
		"slot": "quicksave",
		"name": "Quicksave",
		"autosave": false,
		"rows": [],
	})
	var qs_warn: String = ms._t(
		"ui.map.saved_as_file_json_but_save_details_could_no",
		{"p0": "Quicksave", "p1": "quicksave"}
	)
	assert_eq(ms._turn_note.text, qs_warn, "quicksave partial metadata failure surfaces warning note")
	assert_eq(ms._toast_stack.visible_count(), 1, "quicksave partial metadata failure pushes warning toast")

	# 3. Inconsistent payload (ok == false despite err == OK) fails closed and cancels quit
	ms._menu.visible = true
	ms._menu.set_busy(true, "Saving...")
	ms._quit_after_save = true
	ms._quit_mode = "save_and_quit"
	ms._on_save_done({
		"ok": false,
		"err": OK,
		"meta_err": OK,
		"slot": "hero_slot",
		"name": "Hero Slot",
		"autosave": false,
		"rows": [],
	})
	assert_false(ms._quit_after_save, "ok == false fails closed and cancels quit even if err == OK")
	assert_false(ms._menu._busy, "ok == false releases busy state")
	assert_false(ms._menu.status_text() == expected_warn, "ok == false does not report save success")
	await get_tree().process_frame


func test_quickload_corrupt_save_with_menu_closed_retains_session_and_shows_toast() -> void:
	var dir: String = _make_tmp_dir("quickload_corrupt")
	var active_session: GameSession = track_session(TestFixtures.minimal_session(4242))
	var ms: Control = _make_map_screen()
	ms.gd = TestFixtures.game_data()
	ms.session = active_session
	ms._wcfg = {"saves": {"dir": dir}}
	ms._args = PackedStringArray([])
	ms._menu.visible = false

	# 1. Malformed JSON syntax in quicksave.json
	_write_raw(dir.path_join("quicksave.json"), "{corrupt json without closing brace")
	ms._menu.set_busy(true, "Loading...")
	var bad_json_out: Dictionary = ms._load_game("quicksave", "en")
	assert_false(bool(bad_json_out.get("ok", true)), "corrupt JSON fails _load_game")
	assert_true(bad_json_out.get("session") == null, "failed _load_game returns null session")
	ms._on_load_done(bad_json_out)

	assert_eq(ms.session, active_session, "quick-load failure retains exact active session identity")
	assert_false(ms._menu._busy, "quick-load failure releases GameMenu busy state")
	assert_true(ms._turn_note.visible and ms._turn_note.text != "",
		"quick-load failure with menu closed surfaces visible turn note")
	assert_eq(ms._toast_stack.visible_count(), 1,
		"quick-load failure with menu closed pushes visible warning toast")
	assert_eq(str(ms._toast_stack.visible_records()[0].get("kind", "")), "warning",
		"quick-load failure toast has warning kind")

	# 2. Valid JSON dictionary with corrupt/incompatible save schema
	_write_raw(dir.path_join("quicksave.json"), '{"version": 999, "db": "not_a_world"}')
	ms._toast_stack.clear_all()
	ms._set_turn_note("")
	ms._menu.set_busy(true, "Loading...")
	var bad_schema_out: Dictionary = ms._load_game("quicksave", "en")
	assert_false(bool(bad_schema_out.get("ok", true)), "corrupt save schema fails _load_game")
	ms._on_load_done(bad_schema_out)

	assert_eq(ms.session, active_session, "schema-corrupt quick-load retains exact active session identity")
	assert_false(ms._menu._busy, "schema-corrupt quick-load releases GameMenu busy state")
	assert_true(ms._turn_note.visible and ms._turn_note.text != "",
		"schema-corrupt quick-load surfaces visible error note when menu is closed")
	assert_eq(ms._toast_stack.visible_count(), 1,
		"schema-corrupt quick-load pushes visible warning toast when menu is closed")
	await get_tree().process_frame


func test_load_done_missing_file_and_null_session_fails_cleanly_without_crash() -> void:
	var dir: String = _make_tmp_dir("load_missing")
	var ms: Control = _make_map_screen()
	ms.gd = TestFixtures.game_data()
	ms.session = null
	ms._wcfg = {"saves": {"dir": dir}}
	ms._args = PackedStringArray([])
	ms._menu.visible = false

	# 1. Missing / unreadable slot with session == null
	ms._menu.set_busy(true, "Loading...")
	var missing_out: Dictionary = ms._load_game("does_not_exist", "en")
	assert_false(bool(missing_out.get("ok", true)), "missing file returns ok == false")
	assert_eq(str(missing_out.get("error_key", "")), "ui.map.cannot_read_this_file",
		"missing file reports cannot_read_this_file key")
	ms._on_load_done(missing_out)
	assert_true(ms.session == null, "session remains null after missing-file load failure")
	assert_false(ms._menu._busy, "busy state released after missing-file load failure")
	assert_true(ms._turn_note.visible and ms._turn_note.text != "", "missing-file error shown visibly")
	assert_eq(ms._toast_stack.visible_count(), 1, "missing-file error pushed to toast stack")

	# 2. Empty lines array and no error_key -> falls back to non-empty localized generic failure message
	ms._toast_stack.clear_all()
	ms._menu.set_busy(true, "Loading...")
	ms._on_load_done({"ok": false, "lines": [], "session": null})
	var fallback_msg: String = ms._t("ui.map.the_save_could_not_be_loaded")
	assert_false(ms._menu._busy, "empty-lines load failure releases busy state")
	assert_eq(ms._menu.status_text(), fallback_msg, "empty lines falls back to localized load error text")
	assert_eq(ms._turn_note.text, fallback_msg, "closed-menu turn note receives non-empty fallback text")

	# 3. ok == true with null session -> fails closed without crashing or swapping
	ms._toast_stack.clear_all()
	ms._menu.set_busy(true, "Loading...")
	ms._on_load_done({"ok": true, "lines": [], "session": null})
	assert_true(ms.session == null, "ok == true with null session fails closed")
	assert_false(ms._menu._busy, "null-session payload releases busy state")
	assert_eq(ms._menu.status_text(), fallback_msg, "null-session payload surfaces fallback load error")
	await get_tree().process_frame


func test_should_quit_after_save_decision_helper_only_allows_ok_true_when_armed() -> void:
	assert_true(_MapScreenScript._should_quit_after_save({"ok": true, "err": OK}, true),
		"armed quit proceeds when ok == true and err == OK")
	assert_true(_MapScreenScript._should_quit_after_save({"ok": true}, true),
		"armed quit proceeds when ok == true without error code")
	assert_true(_MapScreenScript._should_quit_after_save({"ok": true, "err": OK, "meta_err": ERR_CANT_CREATE}, true),
		"armed quit proceeds when primary save succeeded even if sidecar meta_err != OK")
	assert_false(_MapScreenScript._should_quit_after_save({"ok": true, "err": OK}, false),
		"unarmed quit never exits even on successful save")
	assert_false(_MapScreenScript._should_quit_after_save({"ok": false, "err": ERR_FILE_CANT_WRITE}, true),
		"failed primary save cancels armed quit")
	assert_false(_MapScreenScript._should_quit_after_save({"ok": false, "err": OK}, true),
		"explicit ok == false cancels armed quit even if err == OK")
	assert_false(_MapScreenScript._should_quit_after_save({"ok": true, "err": ERR_CANT_CREATE}, true),
		"non-OK err cancels armed quit even if ok == true")
	assert_false(_MapScreenScript._should_quit_after_save({"ok": false, "err": ERR_CANT_CREATE, "autosave": true}, true),
		"failed autosave cancels armed quit")
	assert_false(_MapScreenScript._should_quit_after_save({}, true),
		"empty save result dictionary fails closed")
