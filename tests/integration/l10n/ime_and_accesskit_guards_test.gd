extends DaoTestSuite
## Integration tests for Story m3-l10n-004 AC-3 & AC-4 (AC-L10N-16, AC-L10N-20):
## - Godot 4.7.1 AccessKit tri-state accessibility_*() == 1 checks (headless -1 -> false)
## - Hidden _a11y_live_region with AccessibilityServer.LIVE_POLITE, localized locale-switch
##   announcements, duplicate-switch suppression, startup quarantine notice announcement,
##   and immediate ResourceBox.accessibility_name update on locale_changed
## - Vietnamese Telex/Unikey/EVKey IME + focused LineEdit focus guard (InputGuards.is_text_input_active)
##   suppressing single-letter hotkeys (C, I, M, S, J, R, W, B, Q, V, P, D) with 0 engine errors
## - TextNorm.fold() diacritic-insensitive matching ("truc co" & "trúc cơ" -> "Trúc Cơ")
## - First-Esc blurs LineEdit / cancels IME preedit without closing active window or GameMenu;
##   second-Esc closes normally

const _MapScreenScript := preload("res://src/ui/greybox/map_screen.gd")

static var _suite_loc: Loc = null
static var _headless_gd_cached: GameData = null

var _shared_ms: Control = null
var _shared_session: GameSession = null
var _startup_live_text: String = ""
var _startup_live_mode: int = -1
var _tmp_dirs: Array[String] = []
var _seq: int = 0
var _orig_ts_locale: String = ""


static func _light_gd() -> GameData:
	if _headless_gd_cached == null:
		var gd: GameData = TestFixtures.clone_game_data(
			["ui_hud"], TestFixtures.small_game_data(false, 120, 60, 12)
		)
		var hud_cfg: Dictionary = gd.file("ui_hud")
		var gb: Dictionary = Dictionary(hud_cfg.get("greybox", {})).duplicate(true)
		for k in ["far_layer", "near_layer", "place_sprites", "near_hi", "provinces_file", "province_ids_file"]:
			gb[k] = ""
		gb["terrain_shader"] = {}
		gb["alive"] = {}
		hud_cfg["greybox"] = gb
		gd.freeze()
		_headless_gd_cached = gd
	return _headless_gd_cached


static func _get_suite_loc() -> Loc:
	if _suite_loc == null:
		_suite_loc = TestFixtures.test_loc("en", _light_gd())
	return _suite_loc


func before() -> void:
	super.before()
	_orig_ts_locale = TranslationServer.get_locale()
	var tmp_dir: String = _make_tmp_dir("a11y_quarantine")
	var ach_path: String = tmp_dir.path_join("achievements.json")
	_write_text(ach_path, "{broken json")
	var ach_store := AchievementStore.new(ach_path)
	var gd: GameData = _light_gd()
	var llm := LlmService.new(gd)
	llm.enabled = false
	_shared_session = TestFixtures.cached_session(
		42,
		{"mode": "roll", "name": "Lâm Phong", "gender": "male", "origin": "tan_tu"},
		gd,
		llm,
		null,
		ach_store
	)
	var ms: Control = _MapScreenScript.new()
	var l: Loc = _get_suite_loc()
	l.set_locale("en")
	ms._args = PackedStringArray(["--demo"])
	ms.gd = gd
	ms.loc = l
	ms.session = _shared_session
	ms._llm = llm
	ms._achievement_store = ach_store
	add_child(ms)
	_shared_ms = ms
	var live: Label = ms.a11y_live_region()
	_startup_live_text = live.text if live != null else ""
	_startup_live_mode = live.accessibility_live if live != null else -1


func before_test() -> void:
	super.before_test()
	InputGuards.clear_test_ime_preedit()
	if _shared_ms != null and is_instance_valid(_shared_ms):
		var loc_svc: Loc = _shared_ms.loc_service()
		if loc_svc != null and loc_svc.active_locale() != "en":
			_shared_ms._settings.set_value("locale", "en")
		if _shared_ms._win != null:
			_shared_ms._win.reset_session()
		if _shared_ms._full != null:
			_shared_ms._full.reset_session()
		if _shared_ms._places != null:
			_shared_ms._places.close_panel()
		if _shared_ms._menu != null:
			_shared_ms._menu.close_menu()
		if _shared_ms._tips != null:
			_shared_ms._tips.close_all()
		if _shared_ms.has_method("_dismiss_profile_notice"):
			_shared_ms._dismiss_profile_notice()


func after_test() -> void:
	InputGuards.clear_test_ime_preedit()
	super.after_test()


func after() -> void:
	if _shared_ms != null and is_instance_valid(_shared_ms):
		if _suite_loc != null and _suite_loc.locale_changed.is_connected(_shared_ms._on_locale_changed):
			_suite_loc.locale_changed.disconnect(_shared_ms._on_locale_changed)
		_shared_ms._reap_shutdown_jobs(true)
		if _shared_ms.get_parent() != null:
			_shared_ms.get_parent().remove_child(_shared_ms)
		_shared_ms.free()
		_shared_ms = null
	if _shared_session != null:
		_shared_session.shutdown()
		_shared_session = null
	if _orig_ts_locale != "":
		TranslationServer.set_locale(_orig_ts_locale)
	for d in _tmp_dirs:
		_rm_tree(d)
	_tmp_dirs.clear()
	WikiData.clear_cache()
	super.after()


func _make_tmp_dir(tag: String) -> String:
	_seq += 1
	var rel: String = "user://test_l10n_004_ime_%d_%d_%d_%s" % [OS.get_process_id(), get_instance_id(), _seq, tag]
	var abs_p: String = ProjectSettings.globalize_path(rel)
	DirAccess.make_dir_recursive_absolute(abs_p)
	_tmp_dirs.append(abs_p)
	return abs_p


static func _rm_tree(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	for sub in DirAccess.get_directories_at(dir_path):
		_rm_tree(dir_path.path_join(sub))
	for fname in DirAccess.get_files_at(dir_path):
		DirAccess.remove_absolute(dir_path.path_join(fname))
	DirAccess.remove_absolute(dir_path)


func _write_text(abs_path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var f := FileAccess.open(abs_path, FileAccess.WRITE)
	assert_true(f != null, "failed to open %s" % abs_path)
	f.store_string(text)
	f.flush()
	f.close()


static func _find_first_line_edit(root: Node) -> LineEdit:
	if root is LineEdit:
		return root as LineEdit
	for c in root.get_children():
		var found: LineEdit = _find_first_line_edit(c)
		if found != null:
			return found
	return null


static func _make_key(keycode: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	ev.keycode = keycode
	ev.pressed = true
	ev.echo = false
	return ev


func _mount_map_screen() -> Control:
	return _shared_ms


# --- AC-3: AccessKit Tri-State == 1 & LIVE_POLITE Live Region ------------------------------------

func test_ac3_tristate_accessibility_queries_strict_eq_1_in_headless() -> void:
	# In headless CI, DisplayServer.accessibility_*() returns -1 (unsupported).
	# Strict `== 1` comparison must return false (never truthy on -1).
	assert_false(InputGuards.is_screen_reader_active(), "screen reader tri-state -1 must be false")
	assert_false(InputGuards.should_increase_contrast(), "high contrast tri-state -1 must be false")
	assert_false(InputGuards.should_reduce_animation(), "reduced motion tri-state -1 must be false")
	assert_false(InputGuards.should_reduce_transparency(), "reduced transparency tri-state -1 must be false")


func test_ac3_accesskit_live_region_locale_switch_dedup_and_quarantine_notice() -> void:
	var ms: Control = _mount_map_screen()
	await get_tree().process_frame

	var live: Label = ms.a11y_live_region()
	assert_true(live != null, "MapScreen mounts hidden _a11y_live_region")
	assert_int(_startup_live_mode).is_equal(AccessibilityServer.LIVE_POLITE)
	assert_int(live.accessibility_live).is_equal(AccessibilityServer.LIVE_POLITE)
	assert_true(_startup_live_text.contains("Achievements") or _startup_live_text.contains(".corrupt."),
		"Startup quarantine notice announced through LIVE_POLITE region: %s" % _startup_live_text)

	# Switch en -> vi -> announces localized Vietnamese switch message & updates ResourceBox a11y name
	ms._settings.set_value("locale", "vi")
	assert_true(live.text.contains("Tiếng Việt"), "LIVE_POLITE announces switch to Tiếng Việt: %s" % live.text)
	assert_true(ms._stones.accessibility_name.contains("Linh thạch"), "ResourceBox accessibility_name updated to VI")

	# Duplicate switch to active locale "vi" must NOT re-emit a duplicate announcement
	live.text = ""
	ms.loc_service().set_locale("vi")
	assert_str(live.text).is_equal("")

	# Switch vi -> en -> announces localized English switch message & updates ResourceBox a11y name
	ms._settings.set_value("locale", "en")
	assert_true(live.text.contains("English"), "LIVE_POLITE announces switch to English: %s" % live.text)
	assert_true(ms._stones.accessibility_name.contains("Spirit Stones"), "ResourceBox accessibility_name updated to EN")


# --- AC-4: Vietnamese IME, Unikey/EVKey Focus Guard & Esc Unwind --------------------------------

func test_ac4_ime_preedit_and_focused_line_edit_suppress_single_letter_hotkeys() -> void:
	var ms: Control = _mount_map_screen()
	await get_tree().process_frame
	ms._settings.set_value("locale", "en")

	var hotkeys: Array[Key] = [KEY_C, KEY_I, KEY_M, KEY_S, KEY_J, KEY_R, KEY_W, KEY_B, KEY_Q, KEY_V, KEY_P, KEY_D]

	# 1. TextNorm.fold() diacritic-insensitive search equivalence
	assert_str(TextNorm.fold("truc co")).is_equal(TextNorm.fold("trúc cơ"))
	assert_true(TextNorm.fold("Trúc Cơ").contains(TextNorm.fold("truc co")))
	assert_true(TextNorm.fold("Trúc Cơ").contains(TextNorm.fold("trúc cơ")))

	# 2. Simulated IME preedit (without focused LineEdit): zero engine errors in headless CI, suppresses all hotkeys
	InputGuards.set_test_ime_preedit("truc")
	assert_true(InputGuards.is_ime_composing(), "IME preedit detected")
	assert_true(InputGuards.is_text_input_active(ms.get_viewport()), "is_text_input_active true during IME preedit")
	for k in hotkeys:
		ms._unhandled_key_input(_make_key(k))
	assert_false(ms._win.visible, "No Z6 window opened by single-letter hotkeys during IME preedit")
	assert_false(ms._places.visible, "PlacesPanel not opened by P during IME preedit")
	assert_false(ms._full.visible, "No full screen opened during IME preedit")
	InputGuards.clear_test_ime_preedit()

	# 3. Focused WikiWindow search LineEdit suppresses hotkeys (switching/closing windows)
	assert_true(ms._win.open("wiki", "", ""), "WikiWindow opened")
	var wiki_search: LineEdit = _find_first_line_edit(ms._win.current())
	assert_true(wiki_search != null, "WikiWindow has search LineEdit")
	wiki_search.grab_focus()
	await get_tree().process_frame
	assert_true(InputGuards.is_text_input_active(ms.get_viewport()), "Wiki search LineEdit detected as text input")
	for k in hotkeys:
		ms._unhandled_key_input(_make_key(k))
	assert_true(ms._win.visible and ms._win.current_kind() == "wiki", "WikiWindow remains active; hotkeys suppressed")
	assert_false(ms._places.visible, "P hotkey suppressed while typing in WikiWindow search")

	# 4. Focused PlacesPanel search LineEdit suppresses hotkeys
	ms._win.close_panel()
	ms._toggle_places(ms._places_button)
	await get_tree().process_frame
	assert_true(ms._places.visible, "PlacesPanel opened")
	var places_search: LineEdit = _find_first_line_edit(ms._places)
	assert_true(places_search != null, "PlacesPanel has search LineEdit")
	places_search.grab_focus()
	await get_tree().process_frame
	assert_true(InputGuards.is_text_input_active(ms.get_viewport()), "PlacesPanel search LineEdit detected as text input")
	for k in hotkeys:
		ms._unhandled_key_input(_make_key(k))
	assert_true(ms._places.visible, "PlacesPanel stays open; P & other hotkeys suppressed")
	assert_false(ms._win.visible, "No Z6 window opened while typing in PlacesPanel search")


func test_ac4_first_esc_blurs_or_cancels_ime_second_esc_closes() -> void:
	var ms: Control = _mount_map_screen()
	await get_tree().process_frame
	ms._settings.set_value("locale", "en")

	# Case A: WikiWindow search LineEdit focused -> 1st Esc blurs LineEdit, 2nd Esc closes WikiWindow
	assert_true(ms._win.open("wiki", "", ""), "WikiWindow opened")
	await get_tree().process_frame
	var wiki_search: LineEdit = _find_first_line_edit(ms._win.current())
	wiki_search.grab_focus()
	await get_tree().process_frame
	assert_true(wiki_search.has_focus(), "Wiki search LineEdit focused")

	ms._unhandled_key_input(_make_key(KEY_ESCAPE))
	assert_false(wiki_search.has_focus(), "1st Esc releases Wiki search LineEdit focus")
	assert_true(ms._win.visible, "1st Esc does NOT close WikiWindow while blurring LineEdit")

	ms._unhandled_key_input(_make_key(KEY_ESCAPE))
	assert_false(ms._win.visible, "2nd Esc closes WikiWindow normally")

	# Case B: PlacesPanel search LineEdit focused -> 1st Esc blurs, 2nd Esc closes PlacesPanel
	ms._toggle_places(ms._places_button)
	await get_tree().process_frame
	assert_true(ms._places.visible, "PlacesPanel opened")
	var places_search: LineEdit = _find_first_line_edit(ms._places)
	places_search.grab_focus()
	await get_tree().process_frame
	assert_true(places_search.has_focus(), "Places search LineEdit focused")

	ms._unhandled_key_input(_make_key(KEY_ESCAPE))
	assert_false(places_search.has_focus(), "1st Esc releases Places search LineEdit focus")
	assert_true(ms._places.visible, "1st Esc does NOT close PlacesPanel")

	ms._unhandled_key_input(_make_key(KEY_ESCAPE))
	assert_false(ms._places.visible, "2nd Esc closes PlacesPanel normally")

	# Case C: GameMenu Save slot name LineEdit focused -> 1st Esc blurs without closing GameMenu, 2nd Esc backs out
	ms._open_menu("save", ms._menu_button)
	await get_tree().process_frame
	assert_true(ms._menu.visible, "GameMenu opened on Save page")
	var save_edit: LineEdit = _find_first_line_edit(ms._menu)
	assert_true(save_edit != null, "GameMenu Save page has slot name LineEdit")
	save_edit.grab_focus()
	await get_tree().process_frame
	assert_true(save_edit.has_focus(), "GameMenu Save LineEdit focused")

	ms._unhandled_key_input(_make_key(KEY_ESCAPE))
	assert_false(save_edit.has_focus(), "1st Esc blurs GameMenu Save LineEdit")
	assert_true(ms._menu.visible, "1st Esc does NOT close GameMenu while blurring Save LineEdit")

	ms._unhandled_key_input(_make_key(KEY_ESCAPE))
	ms._unhandled_key_input(_make_key(KEY_ESCAPE))
	assert_false(ms._menu.visible, "Subsequent Esc closes GameMenu normally")

	# Case D: Simulated IME preedit while WikiWindow is open -> 1st Esc cancels IME without closing, 2nd Esc closes
	assert_true(ms._win.open("wiki", "", ""), "WikiWindow re-opened for IME Esc check")
	InputGuards.set_test_ime_preedit("truc")
	assert_true(InputGuards.is_ime_composing(), "IME preedit active")

	ms._unhandled_key_input(_make_key(KEY_ESCAPE))
	assert_false(InputGuards.is_ime_composing(), "1st Esc cancels IME preedit")
	assert_true(ms._win.visible, "1st Esc does NOT close WikiWindow while cancelling IME preedit")

	ms._unhandled_key_input(_make_key(KEY_ESCAPE))
	assert_false(ms._win.visible, "2nd Esc closes WikiWindow after IME preedit cleared")
