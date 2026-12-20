extends DaoTestSuite
## Regression suite for Story 1.4 (`EPIC-OG-01`):
## - Observer Mode keyboard & focus arbitration (`Ctrl+L` never hijacked by bare `L`, bare `L`/`O`,
##   `.` vs `Enter` over `Z6`, `Space` pass-through on CheckBox/CheckButton/FoldableContainer vs Pause
##   on action Button/map, `Home` recenter on Spotlight/watched or `zoom_fit()` fallback, canonical Esc ladder)
## - Detached Observer Z2 button classification (`8` shown, `6` hidden)
## - `1280×720` & `1920×1080` zero-overlap responsive layout arbitration (`compute_observer_layout_rects`),
##   including `POSSESSED_SANDBOX` Z1 Option A compact fold & `32 px h / 2 px sep` Z2 slim rail above `Z5`
## - `GameMenu` Observer New Game start & Mid-Run Detach + Watchlist-32 Replacement Picker
## - `MapWindowRouter` detached Observer `character` & `world_legends` routing.

const _MapScreen := preload("res://src/ui/greybox/map_screen.gd")
const _WindowRouter := preload("res://src/ui/greybox/map_window_router.gd")
const _SaveCoord := preload("res://src/ui/greybox/map_save_coordinator.gd")
const _GodModeOps := preload("res://src/gameplay/session/god_mode_ops.gd")
const _GodModeDrawer := preload("res://src/ui/windows/god_mode_drawer.gd")

static var _headless_gd_cached: GameData = null

var _shared_ms: Control = null
var _shared_session: GameSession = null


static func _make_gd() -> GameData:
	if _headless_gd_cached == null:
		var gd: GameData = TestFixtures.clone_game_data(["ui_hud"], TestFixtures.small_game_data())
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


static func _key_ev(
	key: Key, ctrl: bool = false, alt: bool = false, meta: bool = false, shift: bool = false
) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.echo = false
	ev.keycode = key
	ev.physical_keycode = key
	ev.ctrl_pressed = ctrl
	ev.alt_pressed = alt
	ev.meta_pressed = meta
	ev.shift_pressed = shift
	return ev


func before() -> void:
	super.before()
	var gd: GameData = _make_gd()
	var s := GameSession.new(gd, null)
	var r: Dictionary = s.new_game(19, {"start_mode": "observer"}, null, "observer")
	assert_true(bool(r.get("ok", false)), "observer session booted cleanly")
	assert_true(s.is_observer_mode(), "session is in detached Observer Mode")
	assert_true(s.player == null, "observer session has null player")
	_shared_session = s

	var ms: Control = _MapScreen.new()
	ms._args = PackedStringArray(["--ratings-off", "--windowed-run"])
	ms.gd = gd
	ms.session = s
	ms.open_title_on_boot = false
	ms.size = Vector2(1280, 720)
	add_child(ms)
	ms._map.size = Vector2(1280, 720)
	_shared_ms = ms


func before_test() -> void:
	super.before_test()
	if _shared_ms != null and is_instance_valid(_shared_ms):
		if _shared_ms.turn != null:
			_shared_ms.turn.stop_observer()
		if _shared_ms._menu != null and _shared_ms._menu.visible:
			_shared_ms._menu.close_menu()
		if _shared_ms._win != null:
			_shared_ms._win.close_panel()
		if _shared_ms._places != null:
			_shared_ms._places.close_panel()
		if _shared_ms._panel != null:
			_shared_ms._panel.close_panel()
		if _shared_ms._world_legends_win != null and _shared_ms._world_legends_win.has_method(&"close_window"):
			_shared_ms._world_legends_win.call(&"close_window")
		if _shared_ms._observer_watchlist_popover != null:
			if _shared_ms._observer_watchlist_popover is Popup:
				(_shared_ms._observer_watchlist_popover as Popup).hide()
			elif _shared_ms._observer_watchlist_popover is Control:
				(_shared_ms._observer_watchlist_popover as Control).visible = false
		if _shared_ms._season_pause_banner != null and _shared_ms._season_pause_banner.has_method(&"hide_banner"):
			_shared_ms._season_pause_banner.call(&"hide_banner")
		_shared_ms._close_sandbox_consent_modal(true)
		if _shared_ms._journal_win != null and _shared_ms._journal_win.visible:
			_shared_ms._journal_win.close_dialog()
		if _shared_ms._god_drawer != null:
			_shared_ms._god_drawer.visible = false
			NonCombatVfxFx.cleanup_vfx_in(_shared_ms._god_drawer)
		_shared_ms._observer_drawer_open = false
		_shared_ms._observer_followed_pid = ""
		_shared_ms._observer_selected_pid = ""
		_shared_ms._observer_spotlight_cycle_started = false
		_shared_ms._job_kind = ""
		if _shared_ms.turn != null:
			_shared_ms.turn.resolving = false
			_shared_ms.turn.observer_query_pending = false
		if _shared_ms._fight != null and _shared_ms._fight.visible:
			_shared_ms._fight.close_screen()
		if _shared_ms._map != null and _shared_ms._map.has_method(&"clear_historical_border_override"):
			_shared_ms._map.clear_historical_border_override()
		_shared_ms._refresh()


func after() -> void:
	if _shared_ms != null and is_instance_valid(_shared_ms):
		if _shared_ms.turn != null:
			_shared_ms.turn.cancel_and_join()
		_shared_ms._reap_shutdown_jobs(true)
		if _shared_ms.get_parent() != null:
			_shared_ms.get_parent().remove_child(_shared_ms)
		_shared_ms.free()
		_shared_ms = null
	if _shared_session != null:
		_shared_session.shutdown()
		_shared_session = null
	super.after()


func _ensure_booted() -> Control:
	if _shared_ms != null and not _shared_ms._boot_completed:
		for _i in 4:
			await get_tree().process_frame
	return _shared_ms


static func _rect_pairs_overlapping(layout: Dictionary, include_cartouche: bool = true) -> Array:
	var keys: Array = ["z1", "z1a", "z2", "z3", "z4", "z5", "z6", "drawer"]
	if include_cartouche:
		keys.append("z1_cartouche")
	var overlaps: Array = []
	for i in keys.size():
		var ka: String = str(keys[i])
		var ra: Rect2 = layout.get(ka, Rect2())
		if ra.size.x <= 0.0 or ra.size.y <= 0.0:
			continue
		for j in range(i + 1, keys.size()):
			var kb: String = str(keys[j])
			if (ka == "z1" and kb == "z1_cartouche") or (ka == "z1_cartouche" and kb == "z1"):
				continue
			var rb: Rect2 = layout.get(kb, Rect2())
			if rb.size.x <= 0.0 or rb.size.y <= 0.0:
				continue
			if ra.intersects(rb, false):
				overlaps.append("%s %s overlaps %s %s" % [ka, str(ra), kb, str(rb)])
	return overlaps


func test_ctrl_l_opens_load_menu_in_observer_mode_and_is_not_hijacked_by_bare_l() -> void:
	# Pure modifier guard check across all bare Observer keys
	for k in [KEY_L, KEY_O, KEY_G, KEY_SPACE, KEY_PERIOD, KEY_1, KEY_2, KEY_3, KEY_BRACKETRIGHT]:
		var ctrl_act: String = _MapScreen.classify_observer_key_action(
			_key_ev(k, true, false, false),
			{"observer_mode": true, "letter_hotkeys": true, "focus_allows_enter_step": true}
		)
		assert_eq(ctrl_act, "", "Ctrl + key %d must never trigger bare Observer shortcut" % int(k))
		var alt_act: String = _MapScreen.classify_observer_key_action(
			_key_ev(k, false, true, false),
			{"observer_mode": true, "letter_hotkeys": true, "focus_allows_enter_step": true}
		)
		assert_eq(alt_act, "", "Alt + key %d must never trigger bare Observer shortcut" % int(k))

	# Live mounted Observer MapScreen regression: Ctrl+L opens GameMenu("load"), NOT WorldLegendsWindow
	var ms: Control = await _ensure_booted()
	assert_true(ms._world_legends_win != null, "WorldLegendsWindow mounted on MapScreen")

	ms._unhandled_key_input(_key_ev(KEY_L, true))
	assert_true(ms._menu.visible, "Ctrl+L opens GameMenu in Observer Mode")
	assert_eq(ms._menu.page(), "load", "Ctrl+L opens GameMenu directly on Load page")
	assert_false(ms._is_world_legends_open(), "Ctrl+L must NOT open WorldLegendsWindow")

	ms._menu.close_menu()
	assert_false(ms._menu.visible, "GameMenu closed cleanly")

	# Bare L (no modifiers) DOES open WorldLegendsWindow
	ms._unhandled_key_input(_key_ev(KEY_L, false))
	assert_true(ms._is_world_legends_open(), "bare L opens WorldLegendsWindow in Observer Mode")
	assert_false(ms._menu.visible, "bare L does not open GameMenu")

	# Second bare L toggles WorldLegendsWindow closed
	ms._unhandled_key_input(_key_ev(KEY_L, false))
	assert_false(ms._is_world_legends_open(), "second bare L toggles WorldLegendsWindow closed")


func test_observer_bare_shortcuts_watchlist_period_enter_space_and_home() -> void:
	var ms: Control = await _ensure_booted()
	assert_true(ms._observer_watchlist_popover != null, "ObserverWatchlistPopover mounted on MapScreen")
	assert_true(ms._observer_clock_bar != null, "ObserverClockBar mounted on MapScreen")

	# 1. Bare O toggles Watchlist popover
	assert_false(ms._is_watchlist_popover_open(), "Watchlist starts hidden")
	ms._unhandled_key_input(_key_ev(KEY_O, false))
	assert_true(ms._is_watchlist_popover_open(), "bare O opens ObserverWatchlistPopover")
	ms._unhandled_key_input(_key_ev(KEY_O, false))
	assert_false(ms._is_watchlist_popover_open(), "second bare O closes ObserverWatchlistPopover")

	# 2. Period (.) steps even when Z6 (WorldLegendsWindow) is open, while Enter does NOT step when Z6 is open
	ms._unhandled_key_input(_key_ev(KEY_L, false))
	assert_true(ms._is_world_legends_open(), "WorldLegendsWindow open for Z6 test")
	ms.turn.stop_observer()
	ms._unhandled_key_input(_key_ev(KEY_ENTER, false))
	assert_eq(
		ms.turn.observer_speed,
		TurnController.OBSERVER_SPEED_PAUSE,
		"Enter must NOT trigger Step (+1) while Z6 panel is open"
	)
	ms._unhandled_key_input(_key_ev(KEY_PERIOD, false))
	assert_eq(
		ms.turn.observer_speed,
		TurnController.OBSERVER_SPEED_STEP,
		"Period (.) MUST trigger Step (+1) even with non-modal Z6 panel open"
	)

	# Close Z6 and verify Enter triggers Step (+1) when focus is on OC2 (Step button)
	ms._unhandled_key_input(_key_ev(KEY_L, false))
	assert_false(ms._is_world_legends_open(), "WorldLegendsWindow closed")
	ms.turn.stop_observer()
	var step_btn: Control = ms._observer_clock_bar.call(&"get_step_button") as Control
	assert_true(step_btn != null, "ObserverClockBar exposes OC2 Step button")
	step_btn.grab_focus()
	ms._unhandled_key_input(_key_ev(KEY_ENTER, false))
	assert_eq(
		ms.turn.observer_speed,
		TurnController.OBSERVER_SPEED_STEP,
		"Enter triggers Step (+1) when focus is on OC2 Step button and no Z6/Drawer is open"
	)

	# 3. Space pass-through on CheckBox / CheckButton / FoldableContainer vs Pause toggle on action Button
	var cb: CheckBox = auto_free(CheckBox.new())
	var cbtn: CheckButton = auto_free(CheckButton.new())
	var act_btn: Button = auto_free(Button.new())
	ms.add_child(cb)
	ms.add_child(cbtn)
	ms.add_child(act_btn)

	assert_true(_MapScreen.is_space_passthrough_control(cb), "CheckBox receives Space pass-through")
	assert_true(_MapScreen.is_space_passthrough_control(cbtn), "CheckButton receives Space pass-through")
	assert_false(_MapScreen.is_space_passthrough_control(act_btn), "Action Button does NOT pass Space through")
	if ClassDB.class_exists("FoldableContainer"):
		var fc: Control = auto_free(ClassDB.instantiate("FoldableContainer") as Control)
		ms.add_child(fc)
		assert_true(_MapScreen.is_space_passthrough_control(fc), "FoldableContainer receives Space pass-through")
		var inner_btn := Button.new()
		fc.add_child(inner_btn)
		assert_true(
			_MapScreen.is_space_passthrough_control(inner_btn),
			"FoldableContainer child header button receives Space pass-through"
		)

	# Live Space test: focused CheckBox does NOT toggle Observer clock
	ms.turn.stop_observer()
	cb.grab_focus()
	ms._input(_key_ev(KEY_SPACE, false))
	assert_eq(
		ms.turn.observer_speed,
		TurnController.OBSERVER_SPEED_PAUSE,
		"Space on focused CheckBox passes through without starting Observer clock"
	)

	# Live Space test: focused CheckButton does NOT toggle Observer clock
	cbtn.grab_focus()
	ms._input(_key_ev(KEY_SPACE, false))
	assert_eq(
		ms.turn.observer_speed,
		TurnController.OBSERVER_SPEED_PAUSE,
		"Space on focused CheckButton passes through without starting Observer clock"
	)

	# Live Space test: focused action Button toggles Observer clock (Pause -> 1x -> Pause)
	act_btn.grab_focus()
	ms._input(_key_ev(KEY_SPACE, false))
	assert_eq(
		ms.turn.observer_speed,
		TurnController.OBSERVER_SPEED_1X,
		"Space on focused action Button intercepts pre-ui_accept and resumes Observer clock"
	)
	ms._input(_key_ev(KEY_SPACE, false))
	assert_eq(
		ms.turn.observer_speed,
		TurnController.OBSERVER_SPEED_PAUSE,
		"Second Space on focused action Button pauses Observer clock"
	)

	# 4. Home recenters on Spotlight/watched NPC or falls back cleanly to zoom_fit() when none selected
	ms._observer_followed_pid = ""
	ms._observer_selected_pid = ""
	assert_true(ms.recenter_camera_on_player(), "Home falls back cleanly to zoom_fit() when no NPC selected")

	var known: Array = GameQuery.known_places(_shared_session)
	assert_true(not known.is_empty(), "Observer Mode sees continent places omnisciently")
	var picked_pid: String = ""
	for pl in known:
		var ppl: Array = GameQuery.people_at(_shared_session, str((pl as Dictionary).get("id", "")))
		if not ppl.is_empty():
			picked_pid = str((ppl[0] as Dictionary).get("id", ""))
			break
	if picked_pid != "":
		ms._observer_selected_pid = picked_pid
		assert_true(
			ms.recenter_camera_on_player(),
			"Home recenters cleanly on selected watched/Spotlight NPC %s" % picked_pid
		)


func test_detached_observer_z2_button_classification_8_shown_6_hidden() -> void:
	var cls: Dictionary = _MapScreen.classify_z2_buttons(true)
	var shown: Array = Array(cls.get("shown", []))
	var hidden: Array = Array(cls.get("hidden", []))
	assert_eq(shown.size(), 9, "Detached Observer Mode shows exactly 9 world/reference Z2 buttons (incl. Fd Character Finder)")
	assert_eq(hidden.size(), 6, "Detached Observer Mode hides exactly 6 player-only Z2 buttons")
	for exp_s in ["character_finder", "sect", "provinces", "rankings", "news", "places", "codex", "economy", "world_legends"]:
		assert_true(shown.has(exp_s), "Z2 shown includes %s" % exp_s)
	for exp_h in ["character", "inventory", "relationships", "quests", "dao_do", "abode"]:
		assert_true(hidden.has(exp_h), "Z2 hidden includes %s" % exp_h)

	# Verify live mounted Observer MapScreen applies exact 9 visible / 6 hidden Z2 button visibility
	var ms: Control = await _ensure_booted()
	var vis_kinds: Array = []
	var hid_kinds: Array = []
	for k in ms._win_buttons.keys():
		var b: Button = ms._win_buttons[k] as Button
		if b != null and b.visible:
			vis_kinds.append(str(k))
		else:
			hid_kinds.append(str(k))
	assert_eq(vis_kinds.size(), 9, "Live Observer MapScreen has exactly 9 visible Z2 buttons: %s" % str(vis_kinds))
	for exp_s in ["character_finder", "sect", "provinces", "rankings", "news", "places", "codex", "economy", "world_legends"]:
		assert_true(vis_kinds.has(exp_s), "Live Observer Z2 button '%s' is visible" % exp_s)
	for exp_h in ["character", "inventory", "relationships", "quests", "dao_do", "abode"]:
		assert_true(hid_kinds.has(exp_h), "Live Observer Z2 button '%s' is hidden" % exp_h)
	assert_false(ms._z3.visible, "Mortal Z3 portrait hidden in detached Observer Mode")
	assert_false(ms._z5.visible, "Mortal Z5 End-Turn card hidden in detached Observer Mode")


func test_observer_and_possessed_sandbox_layout_rects_have_zero_overlaps_at_720p_and_1080p() -> void:
	# 1. OBSERVER_READONLY at 1280x720 with Pause Banner expanded (Z6 & Drawer closed)
	var l_obs_base: Dictionary = _MapScreen.compute_observer_layout_rects(
		Vector2(1280, 720), {"mode": "OBSERVER_READONLY", "banner_open": true}
	)
	assert_eq(_rect_pairs_overlapping(l_obs_base), [], "OBSERVER_READONLY 720p base has 0 overlaps")
	assert_true(float(l_obs_base.z1_bar_used_w) <= float(l_obs_base.z1_bar_usable_w), "Observer Z1 fits 1228 px bar")
	assert_eq(Rect2(l_obs_base.z5), Rect2(), "Z5 hidden in Observer Mode")

	# 2. OBSERVER_GOD at 1280x720: Z6 + Drawer + Z2 slim + Z1a corridor-docked pill
	var l_obs_stress: Dictionary = _MapScreen.compute_observer_layout_rects(
		Vector2(1280, 720),
		{"mode": "OBSERVER_GOD", "z6_open": true, "z6_kind": "world_legends", "drawer_open": true, "banner_open": true}
	)
	assert_eq(_rect_pairs_overlapping(l_obs_stress), [], "OBSERVER_GOD 720p Z6+Drawer+Banner has 0 overlaps")
	assert_true(bool(l_obs_stress.z2_slim_rail), "Z2 collapses to 52 px slim rail when Drawer opens < 1600 px")
	assert_near(Rect2(l_obs_stress.z2).size.x, 52.0, 0.1, "Z2 slim rail is 52 px wide")
	assert_true(Rect2(l_obs_stress.z6).size.x <= 540.0, "Z6 clamps <= 540 px alongside 340 px Drawer at 720p")
	var z1a_s: Rect2 = l_obs_stress.z1a
	assert_near(z1a_s.position.y, 78.0, 0.1, "Z1a pill docks at y = 78 px when clear of cartouche")
	assert_true(
		z1a_s.position.x >= float(l_obs_stress.corridor_left) - 0.1
		and z1a_s.end.x <= float(l_obs_stress.corridor_right) + 0.1,
		"Z1a pill stays strictly inside live-map corridor"
	)

	# 3. OBSERVER_GOD at 1280x720: Wide Z6 (794 px) + Drawer closed + Banner open -> cartouche fallback y = 90 px
	var l_obs_wide_z6: Dictionary = _MapScreen.compute_observer_layout_rects(
		Vector2(1280, 720),
		{"mode": "OBSERVER_GOD", "z6_open": true, "z6_kind": "character", "drawer_open": false, "banner_open": true}
	)
	assert_eq(_rect_pairs_overlapping(l_obs_wide_z6), [], "OBSERVER_GOD 720p wide Z6 + Banner has 0 overlaps")
	assert_near(Rect2(l_obs_wide_z6.z1a).position.y, 90.0, 0.1, "Z1a falls back to y = 90 px to clear cartouche")

	# 4. POSSESSED_SANDBOX at 1280x720: Option A Z1 compact fold + 32 px h / 2 px sep Z2 slim rail clearance above Z5
	var l_pos_sb: Dictionary = _MapScreen.compute_observer_layout_rects(
		Vector2(1280, 720),
		{"mode": "POSSESSED_SANDBOX", "z6_open": true, "drawer_open": true, "banner_open": false}
	)
	assert_eq(_rect_pairs_overlapping(l_pos_sb), [], "POSSESSED_SANDBOX 720p Z6+Drawer+Z5 has 0 overlaps")
	assert_true(bool(l_pos_sb.z1_compact_fold), "POSSESSED_SANDBOX triggers Option A Z1 fold when vw < 1360")
	assert_true(
		float(l_pos_sb.z1_bar_used_w) <= 1228.0,
		"POSSESSED_SANDBOX Option A Z1 bar width (%.1f) <= 1228 px" % float(l_pos_sb.z1_bar_used_w)
	)
	assert_true(bool(l_pos_sb.z2_slim_rail), "POSSESSED_SANDBOX uses 1-col Z2 slim rail with Drawer open < 1600")
	assert_near(float(l_pos_sb.z2_btn_h), 32.0, 0.1, "POSSESSED_SANDBOX slim rail uses 32 px button height")
	assert_near(float(l_pos_sb.z2_sep), 2.0, 0.1, "POSSESSED_SANDBOX slim rail uses 2 px separation")
	var z2_sb: Rect2 = l_pos_sb.z2
	var z5_sb: Rect2 = l_pos_sb.z5
	assert_near(z2_sb.position.y, 88.0, 0.1, "POSSESSED_SANDBOX Z2 top starts at y = 88 px")
	assert_near(z2_sb.end.y, 562.0, 0.1, "POSSESSED_SANDBOX 14-btn slim Z2 ends at y = 562 px")
	assert_true(
		z5_sb.position.y - z2_sb.end.y >= 34.0 - 0.1,
		"POSSESSED_SANDBOX Z2 clears Z5 by >= 34 px (got %.1f)" % (z5_sb.position.y - z2_sb.end.y)
	)

	# 5. 1920x1080 stress check (both OBSERVER_GOD and POSSESSED_SANDBOX)
	for mode_1080 in ["OBSERVER_GOD", "POSSESSED_SANDBOX"]:
		var l_1080: Dictionary = _MapScreen.compute_observer_layout_rects(
			Vector2(1920, 1080),
			{"mode": mode_1080, "z6_open": true, "drawer_open": true, "banner_open": mode_1080 == "OBSERVER_GOD"}
		)
		assert_eq(_rect_pairs_overlapping(l_1080), [], "%s 1080p Z6+Drawer has 0 overlaps" % mode_1080)


func test_canonical_observer_escape_ladder_priority_order() -> void:
	# 1. Text input -> 3. Modal -> 4. Tooltip -> 5. Drawer -> 6. Pause Banner -> 7. Watchlist -> 8. Pause Clock -> 9. Menu
	assert_eq(
		_MapScreen.pick_observer_escape_action({"text_input_active": true, "modal_open": true}),
		"text_blur",
		"Rung 1: IME / text input blur wins first"
	)
	assert_eq(
		_MapScreen.pick_observer_escape_action({"modal_open": true, "tooltip_open": true}),
		"modal",
		"Rung 3: Modal wins over locked tooltip"
	)
	assert_eq(
		_MapScreen.pick_observer_escape_action({"tooltip_open": true, "drawer_open": true}),
		"tooltip",
		"Rung 4: Locked tooltip wins over God Drawer"
	)
	assert_eq(
		_MapScreen.pick_observer_escape_action({"drawer_open": true, "pause_banner_open": true}),
		"close_drawer",
		"Rung 5: God Drawer wins over Pause Banner"
	)
	assert_eq(
		_MapScreen.pick_observer_escape_action({"pause_banner_open": true, "watchlist_open": true}),
		"dismiss_pause_banner",
		"Rung 6: Pause Banner / Recap wins over Watchlist Popover"
	)
	assert_eq(
		_MapScreen.pick_observer_escape_action({"watchlist_open": true, "observer_clock_running": true}),
		"close_watchlist",
		"Rung 7: Watchlist Popover wins over Pause Clock"
	)
	assert_eq(
		_MapScreen.pick_observer_escape_action({"observer_clock_running": true, "z6_focused": false}),
		"pause_clock",
		"Rung 8: Pause running Observer Clock wins over GameMenu"
	)
	assert_eq(
		_MapScreen.pick_observer_escape_action({"observer_clock_running": false, "z6_open": false}),
		"menu",
		"Rung 9: Opens GameMenu when nothing higher is active"
	)


func test_game_menu_observer_new_game_and_mid_run_detach_watchlist_picker() -> void:
	var m: GameMenu = auto_free(GameMenu.new())
	m.settings = PlayerSettings.new({}, "")
	add_child(m)

	# 1. New Game Observer start mode hides mortal fields & emits start_mode == "observer"
	m.open_menu("new_game")
	assert_eq(m.selected_start_mode(), "mortal", "default start mode is mortal")
	var obs_btn: Button = m.find_child("NewStartMode_observer", true, false) as Button
	assert_true(obs_btn != null, "New Game page offers Observer (Thiên Đạo) start mode")
	obs_btn.pressed.emit()
	assert_eq(m.selected_start_mode(), "observer", "clicking Observer button switches start mode")
	assert_true(m.find_child("ObserverStartCard", true, false) != null, "Observer explanation card shown")
	assert_true(m.find_child("NewName", true, false) == null, "Mortal character name field hidden in Observer start")
	assert_true(m.find_child("NewSeed", true, false) != null, "World seed field remains available in Observer start")
	var specs: Array = []
	m.new_game_requested.connect(func(spec: Dictionary): specs.append(spec))
	(m.find_child("StartNewGame", true, false) as Button).pressed.emit()
	assert_eq(specs.size(), 1, "StartNewGame emits spec")
	assert_eq(str(specs[0].get("start_mode", "")), "observer", "emitted spec carries start_mode == 'observer'")

	# 2. Mid-run detach button: disabled when blocked, Watchlist-32 replacement picker when full
	m.open_menu("menu")
	assert_true(m.find_child("AscendToObserver", true, false) == null, "Detach button hidden by default")

	m.configure_observer_detach({"visible": true, "blocked_reason": "Event waiting", "subject_label": "Lâm Phong"})
	var blocked_btn: Button = m.find_child("AscendToObserver", true, false) as Button
	assert_true(blocked_btn != null and blocked_btn.disabled, "Detach button disabled when pending blocker exists")
	assert_eq(blocked_btn.tooltip_text, "", "ADR-0005: no built-in tooltip_text on blocked Detach button")

	# Full watchlist (32 entries) opens Watchlist Replacement Picker BEFORE confirmation
	var full_wl: Array = []
	for i in 32:
		full_wl.append({"id": "npc_%d" % i, "name": "Cultivator %d" % i, "realm_label": "Kết Đan 1"})
	m.configure_observer_detach(
		{
			"visible": true,
			"blocked_reason": "",
			"subject_label": "Lâm Phong (Kết Đan 2)",
			"watchlist_npcs": full_wl,
			"watchlist_cap": 32,
		}
	)
	var detach_calls: Array = []
	m.detach_to_observer_requested.connect(func(rep_pid: String): detach_calls.append(rep_pid))
	(m.find_child("AscendToObserver", true, false) as Button).pressed.emit()
	assert_true(
		m.find_child("DetachReplacePanel", true, false) != null,
		"Full Watchlist-32 opens inline Watchlist Replacement Picker before confirm"
	)
	assert_eq(detach_calls, [], "No detach emitted before replacement & confirm")

	# Cancel in Replacement Picker aborts cleanly with zero state change
	(m.find_child("CancelDetachReplace", true, false) as Button).pressed.emit()
	assert_true(m.find_child("DetachReplacePanel", true, false) == null, "Cancel closes Replacement Picker")
	assert_eq(detach_calls, [], "Cancel in Replacement Picker emits nothing")

	# Pick npc_5 -> Confirm -> emits detach_to_observer_requested("npc_5")
	(m.find_child("AscendToObserver", true, false) as Button).pressed.emit()
	(m.find_child("ReplaceWatch_npc_5", true, false) as Button).pressed.emit()
	assert_true(m.find_child("DetachConfirmPanel", true, false) != null, "Selecting replacement opens confirmation modal")
	(m.find_child("ConfirmDetach", true, false) as Button).pressed.emit()
	assert_eq(detach_calls, ["npc_5"], "Confirming detach emits chosen replace_pid")


func test_map_window_router_observer_character_and_world_legends_routing() -> void:
	var wl_dto: Dictionary = _WindowRouter.read_window(
		"world_legends", "wars", {"session": _shared_session, "gd": _make_gd()}
	)
	assert_eq(str(wl_dto.get("tab", "")), "wars", "read_window('world_legends') carries requested tab")
	assert_true(bool(wl_dto.get("observer_mode", false)), "world_legends DTO reflects Observer Mode")
	assert_true(wl_dto.get("eras", null) is Dictionary, "world_legends DTO includes eras ledger")

	var nav_p: Dictionary = _WindowRouter.resolve_entity_navigation("person", "p42")
	assert_true(bool(nav_p.get("ok", false)) and str(nav_p.get("action", "")) == "person", "person navigation resolves")
	var nav_s: Dictionary = _WindowRouter.resolve_entity_navigation("sect", "s3")
	assert_true(bool(nav_s.get("ok", false)) and str(nav_s.get("action", "")) == "sect", "sect navigation resolves")
	var nav_pl: Dictionary = _WindowRouter.resolve_entity_navigation("place", "l12")
	assert_true(bool(nav_pl.get("ok", false)) and str(nav_pl.get("action", "")) == "place", "place navigation resolves")

	# Opening character with empty subject in detached Observer Mode returns {} safely (no null crash)
	assert_eq(
		_WindowRouter.read_window("character", "", {"session": _shared_session, "gd": _make_gd()}),
		{},
		"detached Observer character read with empty pid returns {} cleanly"
	)


func _assert_signal_connected(obj: Object, sig_name: StringName, label: String) -> void:
	assert_true(obj != null, "%s exists before signal check (%s)" % [label, String(sig_name)])
	if obj == null:
		return
	assert_true(obj.has_signal(sig_name), "%s declares signal '%s'" % [label, String(sig_name)])
	assert_true(
		obj.get_signal_connection_list(sig_name).size() > 0,
		"%s signal '%s' MUST be connected on mounted MapScreen" % [label, String(sig_name)]
	)


func _pick_living_observer_pids(count: int = 2) -> Array[String]:
	var out: Array[String] = []
	var seen: Dictionary = {}
	for pl in GameQuery.known_places(_shared_session):
		var pl_id: String = str((pl as Dictionary).get("id", "")).strip_edges()
		if pl_id == "":
			continue
		for raw_p in GameQuery.people_at(_shared_session, pl_id):
			var pid: String = str((raw_p as Dictionary).get("id", "")).strip_edges()
			if pid == "" or seen.has(pid):
				continue
			var full_p: Dictionary = GameQuery.person(_shared_session, pid)
			if str(full_p.get("place_id", "")).strip_edges() != "":
				seen[pid] = true
				out.append(pid)
				if out.size() >= count:
					return out
	return out


func test_observer_signal_connection_completeness_gate() -> void:
	# CL-P1-10: Zero silent unconnected signals across all mounted Observer widgets & windows.
	var ms: Control = await _ensure_booted()

	# 1. ObserverClockBar
	var cb: Control = ms._observer_clock_bar
	for sig in [&"speed_selected", &"step_requested", &"run_until_requested", &"watchlist_toggled", &"refresh_ratings_requested"]:
		_assert_signal_connected(cb, sig, "ObserverClockBar")

	# 2. ObserverWatchlistPopover
	var wl_pop: Node = ms._observer_watchlist_popover
	for sig in [&"watch_changed", &"auto_pause_changed", &"entity_selected", &"follow_requested"]:
		_assert_signal_connected(wl_pop, sig, "ObserverWatchlistPopover")

	# 3. ObserverSpotlightStrip
	var sp: Control = ms._observer_spotlight_strip
	for sig in [&"follow_toggled", &"inspect_requested", &"locate_requested"]:
		_assert_signal_connected(sp, sig, "ObserverSpotlightStrip")

	# 4. SeasonPauseBanner
	var banner: Control = ms._season_pause_banner
	for sig in [&"resume_requested", &"step_requested", &"spectate_requested", &"entity_clicked", &"spoiler_safe_toggled", &"dismissed"]:
		_assert_signal_connected(banner, sig, "SeasonPauseBanner")

	# 5. WorldLegendsWindow
	var wl_win: Control = ms._world_legends_win
	for sig in [&"closed", &"entity_clicked", &"border_scrubber_changed"]:
		_assert_signal_connected(wl_win, sig, "WorldLegendsWindow")
	assert_true(
		wl_win != null and (wl_win.get("is_busy_fn") as Callable).is_valid(),
		"WorldLegendsWindow.is_busy_fn is wired and valid"
	)

	# 6. SuccessionScreen
	_assert_signal_connected(ms._succession_screen, &"keep_watching_world_requested", "SuccessionScreen")

	# 7. GameMenu
	for sig in [&"detach_to_observer_requested", &"keep_watching_world_requested"]:
		_assert_signal_connected(ms._menu, sig, "GameMenu")

	# 8. CharacterWindow
	var char_w: CharacterWindow = ms._win.window("character") as CharacterWindow
	for sig in [&"observer_watch_toggled", &"observer_follow_requested", &"detach_to_observer_requested", &"cause_ref_clicked"]:
		_assert_signal_connected(char_w, sig, "CharacterWindow")
	assert_true(
		char_w != null and char_w.biography_reader.is_valid(),
		"CharacterWindow.biography_reader is wired and valid"
	)

	# 9. SectWindow
	var sect_w: SectWindow = ms._win.window("sect") as SectWindow
	_assert_signal_connected(sect_w, &"observer_watch_sect_toggled", "SectWindow")

	# 10. FightScreen
	_assert_signal_connected(ms._fight, &"spectator_replay_closed", "FightScreen")


func test_unified_busy_gate_and_session_swap_teardown() -> void:
	# CL-P0-1: Unified busy gate blocks observer_step & WorldLegends reads during save/host jobs,
	# and _swap_session() cleanly tears down follow state, WorldLegendsWindow, and historical borders.
	var ms: Control = await _ensure_booted()
	var wl_win: Control = ms._world_legends_win
	assert_true(wl_win != null, "WorldLegendsWindow mounted")

	# 1. Active save/host job blocks observer_step via _is_any_job_busy() and turn.observer_query_pending
	ms.turn.stop_observer()
	ms.turn.set_observer_speed(TurnController.OBSERVER_SPEED_1X, true)
	ms._job_kind = "save"
	ms.turn.resolving = true
	assert_true(ms._is_any_job_busy(), "_is_any_job_busy() reports true while save/host job is active")
	ms._poll_observer_clock(0.016)
	assert_true(ms.turn.observer_query_pending, "_poll_observer_clock latches observer_query_pending during host job")
	assert_false(ms.turn.is_observer_job_running(), "observer_step must NOT launch while save/host job is active")

	# Even if resolving were cleared while _job_kind == "save", observer_query_pending still defers poll_observer
	ms.turn.resolving = false
	ms._poll_observer_clock(0.016)
	assert_true(ms.turn.observer_query_pending, "save _job_kind keeps observer_query_pending true")
	var poll_res: Dictionary = ms.turn.poll_observer(0.016)
	assert_false(bool(poll_res.get("dispatched", true)), "poll_observer does not dispatch while observer_query_pending == true")
	assert_true(bool(poll_res.get("deferred", false)), "poll_observer marks tick deferred while observer_query_pending == true")
	assert_false(ms.turn.is_observer_job_running(), "observer job stays unlaunched while save/host job is pending")

	# 2. WorldLegendsWindow refuses GameQuery reads while is_busy_fn.call() == true and defers cleanly
	ms.turn.stop_observer()
	ms._job_kind = "save"
	ms.turn.resolving = true
	var busy_fn: Callable = wl_win.get("is_busy_fn") as Callable
	assert_true(busy_fn.is_valid() and bool(busy_fn.call()), "WorldLegendsWindow.is_busy_fn() reflects active host job")
	wl_win._last_payload = {}
	wl_win._deferred_refresh_needed = false
	wl_win._is_open = true
	wl_win.visible = true
	wl_win.refresh_from_session(ms.session)
	assert_true(wl_win._deferred_refresh_needed, "WorldLegendsWindow defers refresh while is_busy_fn() == true")
	assert_true((wl_win._last_payload as Dictionary).is_empty(), "WorldLegendsWindow executes zero WorldDB reads while busy")

	var char_w: CharacterWindow = ms._win.window("character") as CharacterWindow
	assert_true(
		(char_w.biography_reader.call("p0", {}) as Dictionary).is_empty(),
		"CharacterWindow.biography_reader refuses reads while _is_any_job_busy() == true"
	)

	# Clearing busy lets deferred WorldLegends refresh succeed
	ms._job_kind = ""
	ms.turn.resolving = false
	ms.turn.observer_query_pending = false
	assert_false(ms._is_any_job_busy(), "_is_any_job_busy() clears when no job runs")
	wl_win.set_busy(false)
	assert_false(wl_win._deferred_refresh_needed, "Deferred WorldLegends refresh runs once unbusy")
	assert_false((wl_win._last_payload as Dictionary).is_empty(), "WorldLegends payload populates once unbusy")

	# 3. _swap_session() resets follow target, closes/resets WorldLegendsWindow, and clears historical border override
	ms._observer_followed_pid = "npc_follow_before_swap"
	ms._open_world_legends_at("eras", "", ms._map)
	assert_true(ms._is_world_legends_open(), "WorldLegendsWindow open prior to _swap_session")
	ms._map.set_historical_border_override({"r0": "sect_demo"})
	assert_true(ms._map.has_historical_border_override(), "historical border override active prior to _swap_session")

	var next_s := GameSession.new(_make_gd(), null)
	var nr: Dictionary = next_s.new_game(23, {"start_mode": "observer"}, null, "observer")
	assert_true(bool(nr.get("ok", false)), "replacement observer session booted cleanly")
	ms._swap_session({"session": next_s}, false)
	_shared_session = next_s
	ms._reap_shutdown_jobs(true)

	assert_eq(ms._observer_followed_pid, "", "_swap_session() resets _observer_followed_pid")
	assert_false(ms._is_world_legends_open(), "_swap_session() closes WorldLegendsWindow")
	assert_false(wl_win.visible, "WorldLegendsWindow hidden after _swap_session()")
	assert_true(wl_win._session == null, "WorldLegendsWindow session reference cleared by reset_session()")
	assert_false(
		ms._map.has_historical_border_override(),
		"_swap_session() clears _map.has_historical_border_override()"
	)


func test_follow_cam_home_bracket_cycle_and_manual_pan_release() -> void:
	# CL-P0-3 & CL-P2-6: _center_camera_on_npc reads place_id (not zoom_fit fallback),
	# first ']' press selects index 0, and manual_pan_started releases _observer_followed_pid.
	var ms: Control = await _ensure_booted()
	var pids: Array[String] = _pick_living_observer_pids(2)
	assert_true(pids.size() >= 2, "Observer world provides at least 2 living cultivators with place_id")
	var pid0: String = pids[0]
	var pid1: String = pids[1]

	# 1. _center_camera_on_npc(real_pid) reads place_id and zooms/centers on the place (NOT zoom_fit fallback)
	var p0_dto: Dictionary = GameQuery.person(_shared_session, pid0)
	var p0_place_id: String = str(p0_dto.get("place_id", "")).strip_edges()
	assert_true(p0_place_id != "", "GameQuery.person exposes place_id")
	var p0_place: Dictionary = GameQuery.place(_shared_session, p0_place_id)
	var p0_tile_arr: Array = Array(p0_place.get("tile", []))
	assert_true(p0_tile_arr.size() >= 2, "NPC place has valid map tile coordinates")
	var expected_center := Vector2(int(p0_tile_arr[0]), int(p0_tile_arr[1])) + Vector2(0.5, 0.5)

	ms._map.zoom_fit()
	ms._map._process(1.0)
	assert_false(ms._map.is_region_zoom(), "zoom_fit() settles out of region zoom")
	assert_true(ms._center_camera_on_npc(pid0), "_center_camera_on_npc(real_pid) returns true via place_id")
	assert_eq(
		ms._map._glide_to_c,
		expected_center,
		"_center_camera_on_npc targets the NPC's exact place_id tile center"
	)
	ms._map._process(1.0)
	assert_true(
		ms._map.is_region_zoom(),
		"_center_camera_on_npc zooms/centers onto NPC place instead of falling back to zoom_fit()"
	)

	# Home recenter uses followed/selected NPC instead of falling back to zoom_fit()
	ms._map.zoom_fit()
	ms._map._process(1.0)
	assert_false(ms._map.is_region_zoom(), "zoom_fit() settled before Home recenter test")
	ms._observer_followed_pid = pid0
	assert_true(ms.recenter_camera_for_observer(), "recenter_camera_for_observer() succeeds")
	assert_eq(
		ms._map._glide_to_c,
		expected_center,
		"Home targets followed NPC's exact place_id tile instead of continent center"
	)
	ms._map._process(1.0)
	assert_true(ms._map.is_region_zoom(), "Home centers on followed NPC instead of zoom_fit() fallback")

	# 2. First ']' press selects index 0 (does NOT skip to index 1), second ']' advances to index 1
	ms._observer_followed_pid = ""
	ms._observer_selected_pid = ""
	ms._observer_spotlight_cycle_started = false
	var spotlight_entries: Array = [
		{"pid": pid0, "name": str(p0_dto.get("name", pid0)), "alive": true, "place_id": str(p0_dto.get("place_id", ""))},
		{"pid": pid1, "name": pid1, "alive": true, "place_id": str(GameQuery.person(_shared_session, pid1).get("place_id", ""))},
	]
	ms._observer_last_spotlight_rows = spotlight_entries.duplicate(true)
	ms._observer_spotlight_strip.call(&"refresh", spotlight_entries, "")

	ms._unhandled_key_input(_key_ev(KEY_BRACKETRIGHT, false))
	assert_eq(ms._observer_selected_pid, pid0, "First ']' press selects Spotlight index 0")
	ms._unhandled_key_input(_key_ev(KEY_BRACKETRIGHT, false))
	assert_eq(ms._observer_selected_pid, pid1, "Second ']' press advances to Spotlight index 1")

	# 3. Emitting _map.manual_pan_started auto-releases follow lock
	ms._on_observer_follow_requested(pid0)
	assert_eq(ms._observer_followed_pid, pid0, "Follow camera locks onto pid0")
	ms._map.manual_pan_started.emit()
	assert_eq(ms._observer_followed_pid, "", "manual_pan_started clears _observer_followed_pid")


func test_run_until_cancel_two_tab_pause_recap_and_spectator_replay() -> void:
	# CL-P1-7 & CL-P1-8: Run Until cancel, 2-tab SeasonPauseBanner + EN date + reveal_replay_spoilers,
	# and FightScreen.open_spectator_replay localized fallback + spectator_replay_closed.
	var ms: Control = await _ensure_booted()

	# 1. TurnController.arm_run_until({}) clears observer_run_until cleanly (direct + clock-bar cancel chip)
	assert_true(ms.turn.arm_run_until({"kind": "next_era"}), "arm_run_until arms a valid stop predicate")
	assert_eq(str(ms.turn.observer_run_until.get("kind", "")), "next_era", "observer_run_until stores armed predicate")
	assert_false(ms.turn.arm_run_until({}), "arm_run_until({}) returns false when clearing")
	assert_true(ms.turn.observer_run_until.is_empty(), "arm_run_until({}) clears observer_run_until cleanly")

	assert_true(ms.turn.arm_run_until({"kind": "year_n", "target_year": 1210}), "arm_run_until re-armed for UI cancel check")
	ms._observer_clock_bar.call(&"set_state", {"run_until_active": {"kind": "year_n", "target_year": 1210}})
	var cancel_ru_btn: Button = ms._observer_clock_bar.find_child("BtnRunUntilCancel", true, false) as Button
	assert_true(cancel_ru_btn != null and cancel_ru_btn.visible, "BtnRunUntilCancel visible when Run Until armed")
	cancel_ru_btn.pressed.emit()
	assert_true(ms.turn.observer_run_until.is_empty(), "Pressing BtnRunUntilCancel clears observer_run_until via signal")
	ms.turn.stop_observer()

	# 2. SeasonPauseBanner 2-tab [This Season | While You Watched], EN date (no "Thiên Nguyên lịch"),
	# and reveal_replay_spoilers(replay_id)
	var banner: SeasonPauseBanner = ms._season_pause_banner as SeasonPauseBanner
	assert_true(banner != null, "SeasonPauseBanner mounted")
	var en_loc := Loc.new()
	en_loc.set_locale("en")
	banner.setup(en_loc)

	var replay_id := "rep_qa_duel_101"
	var pause_payload := {
		"year": 1205,
		"season": 2,
		"total_matches": 2,
		"rows": [
			{
				"event_id": "ev_duel_101",
				"trigger_key": "watched_npc_duel",
				"type": "tick_duel",
				"title": "Han Li defeated Mo Juren",
				"fighter_a_name": "Han Li",
				"fighter_b_name": "Mo Juren",
				"replay_id": replay_id,
				"linked_event_ids": ["ev_death_101"],
			},
			{
				"event_id": "ev_death_101",
				"trigger_key": "watched_npc_death",
				"type": "tick_death",
				"title": "Mo Juren perished after the clash",
			},
		],
		"recap": {
			"seasons_elapsed": 6,
			"items": [
				{"title": "Azure Cloud Sect expanded across the river", "category": "war"},
				{"title": "Elder Zhou ascended to Nascent Soul", "category": "realm"},
			],
		},
	}
	banner.show_pause_banner(pause_payload, true)
	assert_true(banner.is_showing(), "SeasonPauseBanner visible after show_pause_banner")

	var tabs_bar: Control = banner.find_child("BannerSegmentTabs", true, false) as Control
	var tab_season: Button = banner.find_child("BtnTabSeason", true, false) as Button
	var tab_recap: Button = banner.find_child("BtnTabRecap", true, false) as Button
	var header_lbl: Label = banner.find_child("HeaderTitle", true, false) as Label
	var rows_box: VBoxContainer = banner.find_child("RowsList", true, false) as VBoxContainer
	assert_true(tabs_bar != null and tabs_bar.visible, "2-tab segment switch visible when recap is attached")
	assert_true(tab_season != null and tab_season.text.contains("This Season"), "Season tab shows 'This Season'")
	assert_true(tab_recap != null and tab_recap.text.contains("While You Watched"), "Recap tab shows 'While You Watched'")
	assert_true(
		header_lbl.text.contains("Autumn") and header_lbl.text.contains("1205"),
		"SeasonPauseBanner renders localized EN date (got '%s')" % header_lbl.text
	)
	assert_false(
		header_lbl.text.contains("Thiên Nguyên lịch") or header_lbl.text.contains("Thiên Nguyên"),
		"EN SeasonPauseBanner must never leak 'Thiên Nguyên lịch' (got '%s')" % header_lbl.text
	)

	# Switch to Recap tab and back to Season tab
	tab_recap.pressed.emit()
	assert_eq(banner._active_tab, "recap", "Clicking Recap tab switches to While You Watched view")
	assert_true(header_lbl.text.to_upper().contains("WHILE YOU WATCHED"), "Recap tab renders While You Watched header")
	tab_season.pressed.emit()
	assert_eq(banner._active_tab, "season", "Clicking Season tab returns to This Season view")

	# Verify legacy VN date_label string also normalizes to localized EN date without "Thiên Nguyên lịch"
	var vn_formatted: String = banner._format_banner_date({"date_label": "Thiên Nguyên lịch 1208 · Xuân"})
	assert_false(vn_formatted.contains("Thiên Nguyên"), "Legacy date_label normalized out of 'Thiên Nguyên lịch'")
	assert_true(vn_formatted.contains("Spring") and vn_formatted.contains("1208"), "Normalized EN date renders Spring, Y1208")

	# Spoiler-safe duel row hides linked death row before replay close; reveal_replay_spoilers reveals it
	assert_eq(rows_box.get_child_count(), 1, "Spoiler-safe mode defers linked death row before replay")
	banner.reveal_replay_spoilers(replay_id)
	assert_eq(rows_box.get_child_count(), 2, "reveal_replay_spoilers reveals deferred linked death row")
	var revealed_texts: Array[String] = []
	for ch in rows_box.find_children("*", "Label", true, false):
		revealed_texts.append((ch as Label).text)
	for ch_b in rows_box.find_children("*", "Button", true, false):
		revealed_texts.append((ch_b as Button).text)
	var joined_revealed: String = " | ".join(revealed_texts)
	assert_true(
		joined_revealed.contains("Han Li defeated Mo Juren") and joined_revealed.contains("Mo Juren perished"),
		"Revealed banner renders unmasked winner and linked death row"
	)

	# 3. FightScreen.open_spectator_replay(...) localized fighter fallback + spectator_replay_closed(replay_id)
	# Re-show spoiler-masked banner so closing FightScreen also tests live MapScreen spoiler reveal wiring!
	banner.show_pause_banner(pause_payload, true)
	assert_eq(rows_box.get_child_count(), 1, "Banner re-masked before spectator replay")

	var closed_ids: Array[String] = []
	var spy_cb := func(rid: String) -> void: closed_ids.append(rid)
	ms._fight.spectator_replay_closed.connect(spy_cb)
	var blank_side := {
		"name": "",
		"realm": "",
		"roots": "",
		"sect_name": "",
		"portrait": {},
		"arts": [],
		"companions": [],
		"wards": [],
		"shields": [],
		"feeds": [],
		"effects": [],
		"effect_info": {},
		"items": [],
		"slotted_combat": [],
		"slotted_phu_bao": {},
		"hp_max": 100.0,
		"sheet": {},
	}
	ms._fight.open_spectator_replay(
		{
			"ok": true,
			"replay_id": replay_id,
			"replay_kind": "reenactment",
			"fallback": true,
			"fight": {
				"a": blank_side.duplicate(true),
				"b": blank_side.duplicate(true),
				"winner": "A",
				"ending": "ko",
				"seconds": 3.5,
				"rows": [],
				"a_end": {"health": 100.0, "health_max": 100.0, "hp_max": 100.0, "linh_luc": 50.0, "linh_luc_base": 50.0, "down": false},
				"b_end": {"health": 0.0, "health_max": 100.0, "hp_max": 100.0, "linh_luc": 0.0, "linh_luc_base": 50.0, "down": true},
			},
		}
	)
	assert_true(ms._fight.visible, "FightScreen visible after open_spectator_replay")
	assert_true(ms._fight.is_spectator_replay(), "FightScreen enters spectator mode")
	assert_eq(ms._fight.spectator_replay_id(), replay_id, "FightScreen stores replay_id")
	assert_true(
		ms._fight._situation.text.contains("Fighter A") and ms._fight._situation.text.contains("Fighter B"),
		"FightScreen applies localized Fighter A / Fighter B fallback when names are blank (got '%s')"
		% ms._fight._situation.text
	)
	var res_parts: Dictionary = ms._fight._result_parts()
	var heading_s: String = str(res_parts.get("head", ""))
	assert_true(
		heading_s.contains("Fighter A") and not heading_s.to_lower().contains("you won"),
		"Spectator verdict uses localized fighter fallback instead of 'You won' (got '%s')" % heading_s
	)

	ms._fight.close_screen()
	if ms._fight.spectator_replay_closed.is_connected(spy_cb):
		ms._fight.spectator_replay_closed.disconnect(spy_cb)
	assert_false(ms._fight.is_spectator_replay(), "FightScreen clears spectator mode on close")
	assert_eq(closed_ids, [replay_id], "FightScreen emits spectator_replay_closed(replay_id) on close")
	assert_eq(
		rows_box.get_child_count(),
		2,
		"Live MapScreen wiring auto-reveals deferred SeasonPauseBanner rows on spectator_replay_closed"
	)

	# Restore MapScreen's original Loc on banner
	banner.setup(ms._loc())


func test_watchlist_busy_tooltip_static_vs_callable_phase1_god_mode_and_legends_width() -> void:
	# CL-P1-7 & CL-P1-8: Watchlist busy button disabling (no root MOUSE_BEHAVIOR_DISABLED),
	# TooltipLayer static String allowed vs Callable refused while busy, Phase-1 BtnGodMode hidden/disabled,
	# and WorldLegendsWindow width ~62% of viewport (not 33%).
	var ms: Control = await _ensure_booted()

	# 1. ObserverWatchlistPopover.set_busy(true) disables mutating buttons without disabling root mouse behavior
	var pop: ObserverWatchlistPopover = ms._observer_watchlist_popover as ObserverWatchlistPopover
	assert_true(pop != null, "ObserverWatchlistPopover mounted")
	pop.refresh(
		{
			"watchlist_npcs": [
				{
					"id": "npc_watch_1",
					"name": "Lin Feng",
					"realm_label": "Qi Condensation 5",
					"star_level": 2,
					"alive": true,
				},
			],
			"busy": false,
		}
	)
	assert_true(pop._mutating_controls.size() > 0, "Watchlist popover registered mutating controls")
	pop.set_busy(true)
	for btn in pop._mutating_controls:
		assert_true(btn.disabled, "Mutating button '%s' disabled while busy == true" % btn.name)
	assert_true(pop._busy_banner.visible, "Inline busy header banner visible while busy == true")
	assert_true(
		pop._shell.mouse_behavior_recursive != Control.MOUSE_BEHAVIOR_DISABLED,
		"Watchlist root shell MUST NOT set MOUSE_BEHAVIOR_DISABLED while busy"
	)
	pop.set_busy(false)
	for btn in pop._mutating_controls:
		assert_false(btn.disabled, "Mutating button '%s' re-enabled after set_busy(false)" % btn.name)

	# 2. TooltipLayer renders static String tips while busy.call() == true while refusing Callable tips
	var tl: TooltipLayer = auto_free(TooltipLayer.new())
	add_child(tl)
	tl.busy = func() -> bool: return true

	var static_btn: Button = auto_free(Button.new())
	static_btn.focus_mode = Control.FOCUS_ALL
	TooltipLayer.set_tip(static_btn, "Finishing current season...")
	add_child(static_btn)

	var callable_invoked: Array[bool] = [false]
	var dynamic_btn: Button = auto_free(Button.new())
	dynamic_btn.focus_mode = Control.FOCUS_ALL
	TooltipLayer.set_tip(
		dynamic_btn,
		func(_local_pos: Vector2) -> Dictionary:
			callable_invoked[0] = true
			return {"title": "Unsafe DB read"}
	)
	add_child(dynamic_btn)

	# Static String tip opens cleanly via keyboard while busy == true
	static_btn.grab_focus()
	tl._input(_key_ev(KEY_Q, false))
	assert_true(tl.is_open(), "TooltipLayer opens static String tip even when busy.call() == true")
	assert_true(tl.view(0) != null, "TooltipLayer renders card for static String tip while busy")
	tl.close_all()

	# Callable tip is strictly refused and never invoked while busy == true
	dynamic_btn.grab_focus()
	tl._input(_key_ev(KEY_Q, false))
	assert_false(tl.is_open(), "TooltipLayer refuses Callable tip while busy.call() == true")
	assert_false(callable_invoked[0], "Callable tip MUST NOT be invoked while busy.call() == true")

	# 3. Phase 2 (`Council P1-7`): BtnGodMode is visible & enabled (`phase2_god_mode_enabled == true`);
	# clicking it in OBSERVER_READONLY opens GodModeDrawer in read-only preview mode (zero taint),
	# and clicking an actual commit action pops Surface 1.3 Sandbox Consent Modal.
	var cb: ObserverClockBar = ms._observer_clock_bar as ObserverClockBar
	assert_true(cb != null, "ObserverClockBar mounted")
	assert_true(cb.phase2_god_mode_enabled, "Phase 2 enables phase2_god_mode_enabled == true")
	var god_btn: Button = cb.find_child("BtnGodMode", true, false) as Button
	assert_true(god_btn != null, "BtnGodMode exists on ObserverClockBar")
	assert_true(god_btn.visible, "BtnGodMode is visible in Phase 2")
	assert_false(god_btn.disabled, "BtnGodMode is enabled in Phase 2")
	god_btn.pressed.emit()
	assert_true(ms._observer_drawer_open and ms._god_drawer.visible, "Clicking BtnGodMode in OBSERVER_READONLY opens GodModeDrawer in read-only preview mode")
	assert_false(ms._is_sandbox_consent_open(), "Opening GodModeDrawer in read-only preview mode does NOT immediately pop Consent Modal")
	assert_false(ms.session.is_sandbox_mode(), "Opening GodModeDrawer in read-only preview mode causes zero sandbox taint")
	var grant_btn_ro: Button = ms._god_drawer.find_child("BtnGrantStones", true, false) as Button
	assert_true(grant_btn_ro != null and not grant_btn_ro.disabled, "Read-only preview drawer shows enabled commit button to trigger consent")
	grant_btn_ro.pressed.emit()
	assert_true(ms._is_sandbox_consent_open(), "Clicking an actual commit action in read-only drawer pops Surface 1.3 Sandbox Consent Modal")
	assert_false(ms.session.is_sandbox_mode(), "Opening Sandbox Consent Modal causes zero sandbox taint")
	ms._close_sandbox_consent_modal(true)
	ms._close_god_drawer()

	# 4. WorldLegendsWindow width is ~62% of viewport (NOT 33%) when GodModeDrawer is closed
	ms._open_world_legends_at("eras", "", ms._map)
	assert_true(ms._is_world_legends_open(), "WorldLegendsWindow opens for width check")
	var vp_w: float = ms.get_viewport_rect().size.x
	var wl_w: float = ms._world_legends_win.size.x
	var ratio: float = wl_w / maxf(1.0, vp_w)
	assert_near(
		ratio,
		0.62,
		0.03,
		"WorldLegendsWindow width (%.1f / %.1f = %.3f) should be ~62%% of viewport, not 33%%" % [wl_w, vp_w, ratio]
	)
	var l_wl: Dictionary = _MapScreen.compute_observer_layout_rects(
		Vector2(1280, 720),
		{"mode": "OBSERVER_READONLY", "z6_open": true, "z6_kind": "world_legends", "drawer_open": false}
	)
	assert_near(
		Rect2(l_wl.z6).size.x,
		roundf(1280.0 * 0.62),
		1.0,
		"WorldLegendsWindow 1280px layout width is ~62% (794 px)"
	)


func test_observer_auctions_lens_ones_to_watch_categories_and_frame_ready_updates() -> void:
	# P1-2 & P1 closure regressions:
	# 1. _build_market_auctions_lens skips "settled"/"closed" Observer auctions and preserves rank-0 "open" over "announced".
	# 2. _build_observer_ones_to_watch delegates to GameQuery.ones_to_watch() and surfaces prodigies, relics, and successors.
	# 3. _on_observer_frame_ready accumulates _news_unread_count while News is closed and refreshes active province lens.
	var ms: Control = await _ensure_booted()
	var s: GameSession = _shared_session
	var s_now: int = s.season_index()

	# --- 1. Auctions lens: settled/closed skipped, open wins over announced at same venue ---
	var tiled_places: Array = []
	for raw_pl in GameQuery.known_places(s):
		if not (raw_pl is Dictionary):
			continue
		var pl: Dictionary = raw_pl as Dictionary
		var pl_id: String = str(pl.get("id", "")).strip_edges()
		var t_v: Variant = pl.get("tile", null)
		var has_tile: bool = (t_v is Vector2i) or (t_v is Array and (t_v as Array).size() >= 2)
		if pl_id != "" and has_tile:
			tiled_places.append(pl)
		if tiled_places.size() >= 2:
			break
	assert_true(tiled_places.size() >= 2, "Observer world provides at least 2 tiled places for auction lens test")
	var pl_a: Dictionary = tiled_places[0] as Dictionary
	var pl_b: Dictionary = tiled_places[1] as Dictionary
	var pid_a: String = str(pl_a.get("id", ""))
	var pid_b: String = str(pl_b.get("id", ""))
	var tile_a: Variant = pl_a.get("tile", null)
	var tile_b: Variant = pl_b.get("tile", null)

	var injected_auc_ids: Array[String] = [
		"auc_qa_open_a",
		"auc_qa_ann_a",
		"auc_qa_settled_a",
		"auc_qa_settled_b",
		"auc_qa_closed_b",
	]
	s.db.put("auctions", {
		"id": "auc_qa_open_a",
		"place_id": pid_a,
		"place_name": str(pl_a.get("name", pid_a)),
		"status": "open",
		"announce_season": s_now - 2,
		"fire_season": s_now,
		"lots": [],
	})
	s.db.put("auctions", {
		"id": "auc_qa_ann_a",
		"place_id": pid_a,
		"place_name": str(pl_a.get("name", pid_a)),
		"status": "announced",
		"announce_season": s_now,
		"fire_season": s_now + 3,
		"lots": [],
	})
	s.db.put("auctions", {
		"id": "auc_qa_settled_a",
		"place_id": pid_a,
		"place_name": str(pl_a.get("name", pid_a)),
		"status": "settled",
		"announce_season": s_now - 4,
		"fire_season": s_now - 1,
		"settled_season": s_now,
		"lots": [],
	})
	s.db.put("auctions", {
		"id": "auc_qa_settled_b",
		"place_id": pid_b,
		"place_name": str(pl_b.get("name", pid_b)),
		"status": "settled",
		"announce_season": s_now - 4,
		"fire_season": s_now - 1,
		"settled_season": s_now,
		"lots": [],
	})
	s.db.put("auctions", {
		"id": "auc_qa_closed_b",
		"place_id": pid_b,
		"place_name": str(pl_b.get("name", pid_b)),
		"status": "closed",
		"announce_season": s_now - 5,
		"fire_season": s_now - 2,
		"settled_season": s_now,
		"lots": [],
	})

	# Precondition: Observer continental_auctions_view DOES include the recent settled auctions.
	var cal_obs: Dictionary = GameQuery.continental_auctions_view(s, ms._loc())
	assert_true(
		int(cal_obs.get("settled_count", 0)) >= 2,
		"Observer continental_auctions_view surfaces recent settled/closed auctions"
	)

	var provs: Array = GameQuery.provinces(s)
	var lens: Dictionary = ms._build_market_auctions_lens(provs, false)
	var markers: Array = Array(lens.get("markers", []))
	var badge_a: String = ""
	var found_b_marker: bool = false
	for raw_m in markers:
		if not (raw_m is Dictionary):
			continue
		var md: Dictionary = raw_m as Dictionary
		if str(md.get("kind", "")) != "auction":
			continue
		var mt: Variant = md.get("tile", null)
		var btxt: String = str(md.get("badge", ""))
		assert_false(
			btxt.contains("0s"),
			"Market/Auctions lens must never render 'AUCTION 0s' for settled auctions (got '%s')" % btxt
		)
		if mt == tile_a:
			badge_a = btxt
		if mt == tile_b:
			found_b_marker = true

	assert_true(
		badge_a != "" and badge_a.to_upper().contains("OPEN"),
		"Venue with open + announced + settled auctions keeps rank-0 'AUCTION OPEN' badge (got '%s')" % badge_a
	)
	assert_false(
		found_b_marker,
		"Venue with only settled/closed Observer auctions must NOT emit an auction ring marker"
	)

	# Clean up injected auction fixtures
	for aid in injected_auc_ids:
		s.db.remove("auctions", aid)

	# --- 2. _build_observer_ones_to_watch delegates to GameQuery.ones_to_watch() across all 3 categories ---
	var sample_pids: Array[String] = _pick_living_observer_pids(3)
	assert_true(sample_pids.size() >= 1, "Observer world provides living cultivator for relic check")
	var orig_ledger: Dictionary = s.db.peek_record("world", "w_world_ledgers").duplicate(true)
	var had_orig_ledger: bool = not orig_ledger.is_empty()
	var injected_relic_item: String = ""
	var initial_otw: Array = GameQuery.ones_to_watch(s, 24)
	var has_relic_already: bool = false
	for r_v in initial_otw:
		if r_v is Dictionary and str((r_v as Dictionary).get("category", "")) == "relics":
			has_relic_already = true
			break
	if not has_relic_already:
		injected_relic_item = "it_qa_observer_relic"
		var led_rec: Dictionary = orig_ledger.duplicate(true) if had_orig_ledger else {"id": "w_world_ledgers"}
		var arts_d: Dictionary = Dictionary(led_rec.get("artifacts", {})).duplicate(true)
		arts_d[injected_relic_item] = {
			"id": injected_relic_item,
			"name": "Thanh Vân Cổ Kiếm",
			"events": [{"kind": "claimed", "person_id": sample_pids[0], "season": s_now}],
		}
		led_rec["artifacts"] = arts_d
		s.db.put("world", led_rec)

	var gq_otw: Array = GameQuery.ones_to_watch(s, 24)
	var ui_otw: Array = ms._build_observer_ones_to_watch({}, {})
	assert_eq(
		ui_otw.size(),
		gq_otw.size(),
		"_build_observer_ones_to_watch delegates to GameQuery.ones_to_watch(session, 24)"
	)
	var cat_counts: Dictionary = {}
	for raw_e in ui_otw:
		if raw_e is Dictionary:
			var cat_s: String = str((raw_e as Dictionary).get("category", "")).strip_edges().to_lower()
			cat_counts[cat_s] = int(cat_counts.get(cat_s, 0)) + 1
	assert_true(int(cat_counts.get("prodigies", 0)) > 0, "Ones to Watch surfaces prodigies entries")
	assert_true(int(cat_counts.get("relics", 0)) > 0, "Ones to Watch surfaces relics entries")
	assert_true(int(cat_counts.get("successors", 0)) > 0, "Ones to Watch surfaces successors entries")

	# Restore ledger if modified
	if injected_relic_item != "":
		if had_orig_ledger:
			s.db.put("world", orig_ledger)
		else:
			s.db.remove("world", "w_world_ledgers")

	# --- 3. _on_observer_frame_ready accumulates _news_unread_count and refreshes active province lens ---
	ms._news_unread_count = 0
	if ms._win != null:
		ms._win.close_panel()
	ms._set_province_mode(MapView.MODE_MARKET_AUCTIONS)
	assert_eq(ms._active_map_mode, MapView.MODE_MARKET_AUCTIONS, "Active map mode set to market_auctions")
	ms._on_observer_frame_ready(
		{"year": 1201, "season": 1, "speed_id": TurnController.OBSERVER_SPEED_1X, "news_unread": 2, "clock_label": "Y1201"}
	)
	assert_eq(ms._news_unread_count, 2, "First Observer frame adds news_unread (+2)")
	ms._on_observer_frame_ready(
		{"year": 1201, "season": 2, "speed_id": TurnController.OBSERVER_SPEED_1X, "news_unread": 3, "clock_label": "Y1201"}
	)
	assert_eq(ms._news_unread_count, 5, "Second Observer frame accumulates news_unread (2 + 3 = 5)")
	ms._on_observer_frame_ready(
		{"year": 1201, "season": 3, "speed_id": TurnController.OBSERVER_SPEED_1X, "news_unread": 0, "clock_label": "Y1201"}
	)
	assert_eq(ms._news_unread_count, 5, "Quiet Observer season preserves accumulated news_unread (5)")
	ms._set_province_mode("")


# --- Phase 2 (EPIC-OG-02 Story 2.3) Signal Completeness, 720p Arbitration, Shortcuts, VFX/Audio & Checkpoints ---


func test_phase2_god_mode_and_contextual_window_signal_completeness() -> void:
	var ms: Control = await _ensure_booted()

	# 1. ObserverClockBar Phase 2 signals
	var cb: Control = ms._observer_clock_bar
	for sig in [&"god_drawer_toggled", &"sandbox_seal_clicked"]:
		_assert_signal_connected(cb, sig, "ObserverClockBar")

	# 2. GodModeDrawer: all 10 signals MUST be connected on live MapScreen
	var drawer: Control = ms._god_drawer
	assert_true(drawer != null, "GodModeDrawer mounted on MapScreen")
	for sig in [
		&"op_requested",
		&"possess_requested",
		&"detach_requested",
		&"quick_branch_save_requested",
		&"pick_on_map_requested",
		&"pick_open_sheet_requested",
		&"open_journal_requested",
		&"open_entity_requested",
		&"close_requested",
		&"story_seed_requested",
	]:
		_assert_signal_connected(drawer, sig, "GodModeDrawer")

	# 3. ObserverJournalWindow
	_assert_signal_connected(ms._journal_win, &"close_requested", "ObserverJournalWindow")

	# 4. CharacterWindow Phase 2 contextual signals
	var char_w: CharacterWindow = ms._win.window("character") as CharacterWindow
	for sig in [&"intervene_npc_requested", &"possess_npc_requested", &"open_ripple_requested"]:
		_assert_signal_connected(char_w, sig, "CharacterWindow")

	# 5. SectWindow Phase 2 contextual signal
	var sect_w: SectWindow = ms._win.window("sect") as SectWindow
	_assert_signal_connected(sect_w, &"intervene_sect_requested", "SectWindow")

	# 6. ProvinceWindow Phase 2 contextual signal
	var prov_w: Control = ms._province
	_assert_signal_connected(prov_w, &"intervene_place_requested", "ProvinceWindow")

	# 7. NewsWindow Phase 2 Last Digest signal
	var news_w: GameWindow = ms._win.window("news")
	_assert_signal_connected(news_w, &"last_digest_requested", "NewsWindow")


func test_phase2_720p_possessed_sandbox_zero_overlap_arbitration() -> void:
	var ms: Control = await _ensure_booted()

	# 1. Pure 1280x720 POSSESSED_SANDBOX stress layout with Z6 + Drawer + Z5 + Z1a pill
	var layout_sb: Dictionary = _MapScreen.compute_observer_layout_rects(
		Vector2(1280, 720),
		{
			"mode": "POSSESSED_SANDBOX",
			"z6_open": true,
			"z6_kind": "character",
			"drawer_open": true,
			"banner_open": true,
			"z5_visible": true,
		}
	)
	assert_eq(
		_rect_pairs_overlapping(layout_sb),
		[],
		"POSSESSED_SANDBOX 1280x720 with Z1+Z1a+Z2+Z5+Z6+Drawer has strictly 0 px overlap"
	)
	assert_true(bool(layout_sb.z1_compact_fold), "Z1 Option A compact fold engages at 1280x720 (< 1360 px)")
	assert_true(
		float(layout_sb.z1_bar_used_w) <= 1228.0,
		"Z1 Option A compact fold width (%.1f px) <= 1228 px usable bar width" % float(layout_sb.z1_bar_used_w)
	)
	var z2_r: Rect2 = layout_sb.z2
	var z5_r: Rect2 = layout_sb.z5
	var d_r: Rect2 = layout_sb.drawer
	var z6_r: Rect2 = layout_sb.z6
	var z1a_r: Rect2 = layout_sb.z1a
	assert_near(z2_r.size.x, 52.0, 0.1, "Z2 slim rail is 52 px wide")
	assert_near(float(layout_sb.z2_btn_h), 32.0, 0.1, "Z2 slim rail uses 32 px button height in POSSESSED_SANDBOX")
	assert_near(float(layout_sb.z2_sep), 2.0, 0.1, "Z2 slim rail uses 2 px separation in POSSESSED_SANDBOX")
	assert_true(
		z2_r.end.y < z5_r.position.y and (z5_r.position.y - z2_r.end.y) >= 34.0 - 0.1,
		"Z2 slim rail ends strictly above Z5 with >= 34 px clearance (bottom=%.1f, z5_top=%.1f)" % [z2_r.end.y, z5_r.position.y]
	)
	assert_near(d_r.size.x, 340.0, 0.1, "GodModeDrawer width is 340 px")
	assert_true(d_r.end.x <= z2_r.position.x - 8.0 + 0.1, "GodModeDrawer sits cleanly left of Z2 slim rail")
	assert_true(z6_r.size.x <= 540.0 + 0.1, "Open Z6 window clamps <= 540 px alongside GodModeDrawer at 1280x720")
	assert_true(
		d_r.position.x - z6_r.end.x >= 300.0 - 0.1,
		"Live map corridor between Z6 and GodModeDrawer stays >= 300 px (got %.1f)" % (d_r.position.x - z6_r.end.x)
	)
	assert_true(z1a_r.size.x > 0.0 and z1a_r.size.y > 0.0, "Z1a auto-docked pill renders inside live-map corridor")
	assert_false(z1a_r.intersects(Rect2(layout_sb.z1), false), "Z1a pill has 0 px overlap with Z1")
	assert_false(z1a_r.intersects(z6_r, false), "Z1a pill has 0 px overlap with Z6")
	assert_false(z1a_r.intersects(d_r, false), "Z1a pill has 0 px overlap with GodModeDrawer")
	assert_false(z1a_r.intersects(z2_r, false), "Z1a pill has 0 px overlap with Z2")
	assert_false(z1a_r.intersects(z5_r, false), "Z1a pill has 0 px overlap with Z5")

	# 2. Live mounted POSSESSED_SANDBOX MapScreen verification at 1280x720
	var sb_s := GameSession.new(_make_gd(), null)
	var nr: Dictionary = sb_s.new_game(31, {"name": "PossessHero"}, null, "mortal")
	assert_true(bool(nr.get("ok", false)), "mortal session booted for live POSSESSED_SANDBOX layout test")
	var en_r: Dictionary = sb_s.enable_sandbox_mode()
	assert_true(bool(en_r.get("ok", false)), "sandbox mode enabled on mortal session -> POSSESSED_SANDBOX")
	assert_eq(sb_s.get_session_mode(), "POSSESSED_SANDBOX", "session reports POSSESSED_SANDBOX mode")

	var orig_s: GameSession = _shared_session
	ms._swap_session({"session": sb_s}, false)
	ms.size = Vector2(1280, 720)
	ms._open_window("sect", "", "", ms._map)
	ms._open_god_drawer()
	await get_tree().process_frame

	assert_true(ms._z1_sandbox_bar.visible, "Live POSSESSED_SANDBOX shows Z1SandboxBar")
	assert_true(ms._z1_sandbox_menu_btn.visible, "Live POSSESSED_SANDBOX shows folded 44 px Sandbox Menu Button")
	assert_near(ms._z1_sandbox_menu_btn.custom_minimum_size.x, 44.0, 0.1, "Sandbox Menu Button folds to 44 px at 1280x720")
	assert_false(ms._z1_sandbox_seal_btn.visible, "Separate Sandbox Seal folds inside 44 px button at < 1360 px")
	assert_true(ms._god_drawer.visible, "GodModeDrawer is visible in live POSSESSED_SANDBOX")
	assert_near(ms._god_drawer.size.x, 340.0, 1.0, "Live GodModeDrawer width is 340 px")
	assert_eq(ms._z2_box.columns, 1, "Live Z2 collapses to 1-col slim rail with Drawer open at 1280x720")
	var live_z2_bottom: float = ms._z2_box.offset_bottom
	var live_z5_top: float = 720.0 - 16.0 - 108.0
	assert_true(
		live_z2_bottom < live_z5_top,
		"Live Z2 1-col slim rail bottom (%.1f) stays strictly above Z5 top (%.1f)" % [live_z2_bottom, live_z5_top]
	)
	var live_z6_w: float = ms._win.size.x
	assert_true(live_z6_w <= 544.0, "Live open Z6 window clamps <= 540 px with Drawer open (got %.1f)" % live_z6_w)
	assert_true(
		ms._god_drawer.position.x >= ms._win.position.x + live_z6_w + 296.0,
		"Live map corridor between Z6 and GodModeDrawer stays >= 300 px"
	)

	# Restore shared observer session cleanly (avoiding shutdown of _shared_session)
	ms._close_god_drawer()
	ms._win.close_panel()
	ms.session = orig_s
	ms.turn = TurnController.new(orig_s)
	ms.turn.loc = ms._loc()
	ms._connect_turn_observer_signals()
	ms._sync_god_mode_session_bindings()
	ms._refresh()
	sb_s.shutdown()


func test_phase2_g_shortcut_consent_modal_esc_step5_and_p2_fixes() -> void:
	var ms: Control = await _ensure_booted()

	# 1. Ctrl+G MUST be ignored (modifier guard)
	assert_eq(
		_MapScreen.classify_observer_key_action(
			_key_ev(KEY_G, true, false, false),
			{"observer_mode": true, "letter_hotkeys": true}
		),
		"",
		"Ctrl+G never triggers God-Mode Drawer"
	)
	ms._unhandled_key_input(_key_ev(KEY_G, true))
	assert_false(ms._is_sandbox_consent_open(), "Live Ctrl+G does not open Sandbox Consent Modal")
	assert_false(ms._observer_drawer_open, "Live Ctrl+G does not open GodModeDrawer")

	# 2. Bare G in OBSERVER_READONLY opens GodModeDrawer in read-only preview mode (`Council P1-7`);
	# clicking an actual commit action pops Surface 1.3 Sandbox Consent Modal; Esc closes with ZERO taint.
	assert_false(ms.session.is_sandbox_mode(), "Observer session starts unsandboxed")
	ms._unhandled_key_input(_key_ev(KEY_G, false))
	assert_true(ms._observer_drawer_open and ms._god_drawer.visible, "Bare G opens GodModeDrawer in read-only preview mode when not yet sandboxed")
	assert_false(ms._is_sandbox_consent_open(), "Bare G in OBSERVER_READONLY does not immediately pop Consent Modal")
	assert_false(ms.session.is_sandbox_mode(), "Opening read-only GodModeDrawer via G causes zero sandbox taint")
	var commit_btn_g: Button = ms._god_drawer.find_child("BtnGrantStones", true, false) as Button
	assert_true(commit_btn_g != null and not commit_btn_g.disabled, "Commit button available in read-only preview drawer")
	commit_btn_g.pressed.emit()
	assert_true(ms._is_sandbox_consent_open(), "Clicking commit action in read-only drawer pops Surface 1.3 Sandbox Consent Modal")
	assert_true(
		ms._sandbox_consent_modal.size.x >= 540.0 - 0.1,
		"Surface 1.3 Sandbox Consent Modal width >= 540 px (got %.1f)" % ms._sandbox_consent_modal.size.x
	)
	assert_false(ms.session.is_sandbox_mode(), "Opening Consent Modal does not taint save")
	ms._unhandled_key_input(_key_ev(KEY_ESCAPE, false))
	assert_false(ms._is_sandbox_consent_open(), "Esc closes Sandbox Consent Modal cleanly")
	assert_false(ms.session.is_sandbox_mode(), "Cancelling Consent Modal via Esc leaves sandbox_mode == false")
	ms._unhandled_key_input(_key_ev(KEY_ESCAPE, false))
	assert_false(ms._observer_drawer_open, "Second Esc closes read-only GodModeDrawer cleanly")

	# 3. Once sandboxed, bare G toggles GodModeDrawer open/closed; Esc Step 5 closes Drawer BEFORE Step 6 Banner
	var sb_obs := GameSession.new(_make_gd(), null)
	var or_res: Dictionary = sb_obs.new_game(37, {"start_mode": "observer"}, null, "observer")
	assert_true(bool(or_res.get("ok", false)), "sandbox observer session booted")
	sb_obs.enable_sandbox_mode()
	var orig_s: GameSession = _shared_session
	ms.session = sb_obs
	ms.turn = TurnController.new(sb_obs)
	ms.turn.loc = ms._loc()
	ms._connect_turn_observer_signals()
	ms._sync_god_mode_session_bindings()
	ms._refresh()

	# Bare G opens GodModeDrawer directly when already sandboxed
	ms._unhandled_key_input(_key_ev(KEY_G, false))
	assert_true(ms._observer_drawer_open and ms._god_drawer.visible, "Bare G opens GodModeDrawer in OBSERVER_GOD")

	# Show SeasonPauseBanner alongside open GodModeDrawer -> Esc Step 5 closes Drawer BEFORE Step 6 Banner
	var banner: SeasonPauseBanner = ms._season_pause_banner as SeasonPauseBanner
	banner.show_pause_banner({"year": 1203, "season": 1, "total_matches": 1, "rows": [{"event_id": "ev1", "title": "Milestone"}]}, true)
	assert_true(banner.is_showing(), "SeasonPauseBanner open alongside GodModeDrawer")

	ms._unhandled_key_input(_key_ev(KEY_ESCAPE, false))
	assert_false(ms._observer_drawer_open, "First Esc (Step 5) closes GodModeDrawer")
	assert_false(ms._god_drawer.visible, "First Esc hides GodModeDrawer")
	assert_true(banner.is_showing(), "First Esc leaves SeasonPauseBanner open (Step 5 strictly before Step 6)")

	ms._unhandled_key_input(_key_ev(KEY_ESCAPE, false))
	assert_false(banner.is_showing(), "Second Esc (Step 6) dismisses SeasonPauseBanner")

	# Second bare G opens and closes cleanly
	ms._unhandled_key_input(_key_ev(KEY_G, false))
	assert_true(ms._observer_drawer_open, "Bare G re-opens GodModeDrawer")
	ms._unhandled_key_input(_key_ev(KEY_G, false))
	assert_false(ms._observer_drawer_open, "Bare G toggles GodModeDrawer closed")

	# 4. Phase 1 P2 fix: _has_sandbox_death_event detects nested summary.sandbox_death as well as top-level
	assert_true(
		ms._has_sandbox_death_event({"events": [{"kind": "life_ended", "sandbox_death": true}]}),
		"_has_sandbox_death_event detects direct ev.sandbox_death"
	)
	assert_true(
		ms._has_sandbox_death_event({"events": [{"kind": "life_ended", "summary": {"sandbox_death": true}}]}),
		"_has_sandbox_death_event detects nested ev.summary.sandbox_death"
	)
	assert_false(
		ms._has_sandbox_death_event({"events": [{"kind": "life_ended", "summary": {"sandbox_death": false}}]}),
		"_has_sandbox_death_event ignores mortal life_ended without sandbox_death"
	)

	# 5. Phase 1 P2 fix: GameMenu re-detach at 32/32 skips Watchlist Replacement Picker when host is ALREADY watched
	var gm: GameMenu = auto_free(GameMenu.new())
	gm.settings = PlayerSettings.new({}, "")
	add_child(gm)
	gm.open_menu("menu")
	var full_wl_with_host: Array = []
	for i in 32:
		full_wl_with_host.append({"id": "npc_%d" % i, "name": "Cultivator %d" % i, "realm_label": "Kết Đan 1"})
	gm.configure_observer_detach(
		{
			"visible": true,
			"blocked_reason": "",
			"subject_label": "Cultivator 7",
			"player_id": "npc_7",
			"is_sandbox": true,
			"watchlist_npcs": full_wl_with_host,
			"watchlist_cap": 32,
		}
	)
	(gm.find_child("AscendToObserver", true, false) as Button).pressed.emit()
	assert_true(
		gm.find_child("DetachReplacePanel", true, false) == null,
		"Already-watched host at 32/32 skips Watchlist Replacement Picker"
	)
	assert_true(
		gm.find_child("DetachConfirmPanel", true, false) != null,
		"Already-watched host at 32/32 goes directly to Detach Confirmation"
	)

	# 6. GameMenu renders localized Divine Checkpoint badge on divine_checkpoint save rows
	gm.saves = [
		{
			"slot": "divine_checkpoint_1",
			"name": "Divine Checkpoint (divine_checkpoint_1)",
			"date": "Y1205",
			"realm": "Observer View",
			"time": "2026-12-15 02:00",
			"ok": true,
			"playthrough_status": "observer",
			"sandbox_mode": true,
			"divine_checkpoint": true,
		}
	]
	gm.open_menu("load")
	assert_true(
		gm.find_child("DivineCheckpointBadge_divine_checkpoint_1", true, false) != null,
		"GameMenu Load page renders localized Divine Checkpoint badge for divine_checkpoint rows"
	)

	# Restore shared observer session cleanly
	ms.session = orig_s
	ms.turn = TurnController.new(orig_s)
	ms.turn.loc = ms._loc()
	ms._connect_turn_observer_signals()
	ms._sync_god_mode_session_bindings()
	ms._refresh()
	sb_obs.shutdown()


func test_phase2_divine_ripple_limiter_reduced_motion_and_bell_cooldown() -> void:
	# 1. NonCombatVfxFx.play_divine_ripple rolling <= 2 flashes/s (>= 500 ms gap) & reduced_motion static rim
	NonCombatVfxFx.reset_divine_ripple_limiter()
	var host: PanelContainer = auto_free(PanelContainer.new())
	host.size = Vector2(340, 480)
	add_child(host)

	assert_true(NonCombatVfxFx.play_divine_ripple(host, false, 1000), "First divine ripple at t=1000ms succeeds")
	assert_false(
		NonCombatVfxFx.play_divine_ripple(host, false, 1250),
		"Divine ripple at t=1250ms (< 500 ms min gap) is rate-limited"
	)
	assert_true(
		NonCombatVfxFx.play_divine_ripple(host, false, 1500),
		"Second divine ripple at t=1500ms (>= 500 ms gap, 2nd in 1 s window) succeeds"
	)
	assert_false(
		NonCombatVfxFx.play_divine_ripple(host, false, 1950),
		"Third divine ripple within 1000 ms window (t=1950ms) is rate-limited (<= 2 flashes/s)"
	)
	assert_true(
		NonCombatVfxFx.play_divine_ripple(host, true, 2000),
		"Divine ripple at t=2000ms (after 1000 ms rolling window) succeeds with reduced_motion=true"
	)
	var ripple_node: Panel = host.get_node_or_null(NonCombatVfxFx.NAME_DIVINE_RIPPLE) as Panel
	assert_true(ripple_node != null, "Divine ripple overlay node mounted on host")
	if ripple_node != null:
		assert_true(
			bool(ripple_node.get_meta(NonCombatVfxFx.META_REDUCED_MOTION, false)),
			"Reduced-motion divine ripple tags META_REDUCED_MOTION=true"
		)
		var sb: StyleBoxFlat = ripple_node.get_theme_stylebox(&"panel") as StyleBoxFlat
		assert_true(sb != null and not sb.draw_center, "Reduced-motion divine ripple uses static outline (draw_center=false)")
		assert_eq(sb.border_width_left, 2, "Reduced-motion divine ripple uses static 2 px rim")
	NonCombatVfxFx.cleanup_vfx_in(host)
	assert_true(
		host.get_node_or_null(NonCombatVfxFx.NAME_DIVINE_RIPPLE) == null,
		"cleanup_vfx_in removes divine ripple cleanly with 0 orphans"
	)
	NonCombatVfxFx.reset_divine_ripple_limiter()

	# 2. AudioCueRouter.play_divine_bell >= 500 ms cooldown
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = 8000
	wav.data = PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0])
	var bell_cfg := {
		"sfx": {
			"folder": "res://assets/audio/sfx",
			"cues": {
				"divine_commit": {"volume_db": -1.0},
			}
		}
	}
	var bell_cat := AudioCatalog.new(
		bell_cfg,
		"",
		func(dir: String) -> Array:
			return ["divine_commit.wav"] if dir == "res://assets/audio/sfx" else [],
		func(_dir: String) -> Array: return [],
		func(_path: String) -> AudioStream: return wav
	)
	var router: AudioCueRouter = auto_free(AudioCueRouter.new())
	add_child(router)
	router.setup(bell_cat, bell_cfg)
	router.reset_observer_audio_cooldowns()

	assert_true(router.play_divine_bell(1000), "First play_divine_bell at t=1000ms plays")
	assert_false(router.play_divine_bell(1200), "play_divine_bell at t=1200ms (< 500 ms cooldown) is throttled")
	assert_false(router.play_divine_bell(1499), "play_divine_bell at t=1499ms (< 500 ms cooldown) is throttled")
	assert_true(router.play_divine_bell(1500), "play_divine_bell at t=1500ms (>= 500 ms cooldown) plays cleanly")


func test_phase2_divine_checkpoint_rotation_throttle_and_quick_branch_slot() -> void:
	# 1. Empty ring starts at divine_checkpoint_1
	assert_eq(
		_SaveCoord.next_divine_checkpoint_slot({"divine_checkpoints": []}, 1000, 120, false),
		"divine_checkpoint_1",
		"Empty divine_checkpoints ring starts at divine_checkpoint_1"
	)
	# 2. Wall-time throttle (< 120 s) returns "" unless force_first == true
	var st1 := {"divine_checkpoints": [{"slot": "divine_checkpoint_1", "unix": 1000}]}
	assert_eq(
		_SaveCoord.next_divine_checkpoint_slot(st1, 1050, 120, false),
		"",
		"Checkpoint within 120 s wall-time throttle returns empty string"
	)
	assert_eq(
		_SaveCoord.next_divine_checkpoint_slot(st1, 1050, 120, true),
		"divine_checkpoint_2",
		"force_first=true bypasses wall-time throttle and rotates 1 -> 2"
	)
	# 3. 1 -> 2 -> 3 -> 1 ring rotation once >= 120 s elapsed
	assert_eq(
		_SaveCoord.next_divine_checkpoint_slot(st1, 1120, 120, false),
		"divine_checkpoint_2",
		"Rotates divine_checkpoint_1 -> divine_checkpoint_2 after >= 120 s"
	)
	var st2 := {
		"divine_checkpoints": [
			{"slot": "divine_checkpoint_1", "unix": 1000},
			{"slot": "divine_checkpoint_2", "unix": 1120},
		]
	}
	assert_eq(
		_SaveCoord.next_divine_checkpoint_slot(st2, 1240, 120, false),
		"divine_checkpoint_3",
		"Rotates divine_checkpoint_2 -> divine_checkpoint_3 after >= 120 s"
	)
	var st3 := {
		"divine_checkpoints": [
			{"slot": "divine_checkpoint_1", "unix": 1000},
			{"slot": "divine_checkpoint_2", "unix": 1120},
			{"slot": "divine_checkpoint_3", "unix": 1240},
		]
	}
	assert_eq(
		_SaveCoord.next_divine_checkpoint_slot(st3, 1360, 120, false),
		"divine_checkpoint_1",
		"Wraps divine_checkpoint_3 -> divine_checkpoint_1 after >= 120 s"
	)
	# 4. Quick-branch save slot formatting
	assert_eq(
		_SaveCoord.quick_branch_save_slot(1214, 2),
		"sandbox_branch_Y1214S2",
		"quick_branch_save_slot formats canonical sandbox_branch_Y<year>S<season>"
	)


# --- Phase 2 QA Re-Verification Lane 5A: 19-Op + 5-Seed Contract, Consent/Checkpoint & Layout Bounds ---


func _wait_map_jobs_idle(ms: Control, max_ms: int = 20000) -> bool:
	var deadline: int = Time.get_ticks_msec() + max_ms
	var frames: int = 0
	while Time.get_ticks_msec() < deadline or frames < 10:
		await get_tree().process_frame
		frames += 1
		if not ms._is_any_job_busy() and not ms._pending_checkpoint_followup.is_valid():
			return true
		if frames >= 3:
			OS.delay_msec(5)
	return false


func _cleanup_test_divine_checkpoints(ms: Control) -> void:
	if ms == null:
		return
	var sdir: String = ms._saves_dir()
	var store := SaveStore.new(sdir)
	for slot_n in store.list_slots():
		if str(slot_n).begins_with("divine_checkpoint_"):
			_MapScreen.delete_save_slot(sdir, str(slot_n))


func _bind_temp_session_to_map(ms: Control, new_s: GameSession) -> void:
	ms.session = new_s
	ms.turn = TurnController.new(new_s)
	ms.turn.loc = ms._loc()
	ms._connect_turn_observer_signals()
	ms._sync_god_mode_session_bindings()
	ms._refresh()


func _collect_living_non_beast_npcs(s: GameSession, max_count: int = 16) -> Array[String]:
	var out: Array[String] = []
	for raw_p in s.db.living():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		var pid: String = str(p.get("id", "")).strip_edges()
		if (
			pid == ""
			or bool(p.get("is_player", false))
			or bool(p.get("is_beast", false))
			or bool(p.get("compacted", false))
			or bool(p.get("archived_stub", false))
		):
			continue
		out.append(pid)
		if out.size() >= max_count:
			break
	return out


func _find_tribulation_eligible_npc(s: GameSession, candidates: Array[String], exclude: Array = []) -> String:
	for pid in candidates:
		if exclude.has(pid):
			continue
		var odds: Dictionary = GameQuery.preview_tribulation_odds(s, pid)
		if bool(odds.get("ok", false)):
			return pid
	# Elevate a candidate to a realm with a valid tribulation step if none in the sample is already eligible.
	for pid in candidates:
		if exclude.has(pid):
			continue
		for target_r in [2, 3, 4]:
			var adv: Dictionary = s.god_mode_op("advance_realm", {"target_id": pid, "realm_index": target_r, "stage": 0})
			if bool(adv.get("ok", false)) and bool(GameQuery.preview_tribulation_odds(s, pid).get("ok", false)):
				return pid
	return ""


const _CONTRACT_FORBIDDEN_REASONS: Array[String] = [
	"missing_target",
	"invalid_qi_mult",
	"unknown_sect",
	"missing_realm_index",
	"missing_trait",
	"stale_target",
]


func test_phase2_exhaustive_19_ops_and_5_story_seeds_drawer_to_ops_contract() -> void:
	# P0-1, P0-3, CL-P0-1: Mount live MapScreen + GodModeDrawer in sandbox mode and exercise
	# EVERY one of the 19 op families + all 5 Story Seeds via real GodModeDrawer payload & preview builders
	# against real GameQuery.god_mode_preview and GameSession.god_mode_op, asserting ZERO contract failures!
	var ms: Control = await _ensure_booted()
	var orig_s: GameSession = _shared_session
	var sb_s := GameSession.new(_make_gd(), null)
	var nr: Dictionary = sb_s.new_game(41, {"start_mode": "observer"}, null, "observer")
	assert_true(bool(nr.get("ok", false)), "sandbox observer session booted for 19-op + 5-seed contract test")
	assert_true(bool(sb_s.enable_sandbox_mode().get("ok", false)), "sandbox mode enabled")

	# Pre-seed an observer checkpoint timestamp so cinnabar ops don't stall on disk I/O during this contract sweep.
	var obs0: Dictionary = sb_s.db.get_record("world", "w_observer_state")
	obs0["divine_checkpoints"] = [{"slot": "divine_checkpoint_1", "unix": int(Time.get_unix_time_from_system())}]
	obs0["intervention_count"] = 1
	sb_s.db.put("world", obs0)

	_bind_temp_session_to_map(ms, sb_s)
	ms._open_god_drawer(0, "", "")
	var drawer: Control = ms._god_drawer
	assert_true(drawer != null and drawer.visible, "GodModeDrawer mounted and visible")

	var npcs: Array[String] = _collect_living_non_beast_npcs(sb_s, 20)
	assert_true(npcs.size() >= 8, "found at least 8 living NPCs for exhaustive contract sweep")
	var npc_main: String = npcs[0]
	var npc_other: String = npcs[1]
	var npc_tie_a: String = npcs[2]
	var npc_tie_b: String = npcs[3]
	var npc_duel_a: String = npcs[4]
	var npc_duel_b: String = npcs[5]
	var npc_trib: String = _find_tribulation_eligible_npc(sb_s, npcs, [npc_main, npc_other, npc_tie_a, npc_tie_b, npc_duel_a, npc_duel_b])
	assert_true(npc_trib != "", "found tribulation-eligible NPC")

	# Pick a realm < 3 NPC for advance_realm (both stage & breakthrough).
	var npc_adv: String = npc_main
	for cand in npcs:
		if int(sb_s.db.peek_record("people", cand).get("realm_index", 0)) < 3:
			npc_adv = cand
			break

	# Capture emitted op_requested / story_seed_requested payloads alongside live MapScreen execution!
	var captured_ops: Array = []
	var cap_op_cb := func(op: String, params: Dictionary, is_cin: bool) -> void:
		captured_ops.append({"op": op, "params": params.duplicate(true), "is_cinnabar": is_cin})
	drawer.op_requested.connect(cap_op_cb)

	var captured_seeds: Array = []
	var cap_seed_cb := func(sid: String, steps: Array, is_cin: bool) -> void:
		captured_seeds.append({"seed_id": sid, "steps": steps.duplicate(true), "is_cinnabar": is_cin})
	drawer.story_seed_requested.connect(cap_seed_cb)

	var assert_no_contract_err := func(label: String, res: Dictionary) -> void:
		var reason: String = str(res.get("reason", res.get("error", ""))).strip_edges()
		assert_false(
			_CONTRACT_FORBIDDEN_REASONS.has(reason),
			"%s MUST NOT fail with contract error '%s' (res=%s)" % [label, reason, str(res)]
		)

	var run_drawer_op := func(label: String, click_fn: Callable, expect_ok: bool = true) -> Dictionary:
		var before_n: int = captured_ops.size()
		click_fn.call()
		assert_eq(captured_ops.size(), before_n + 1, "%s emitted op_requested from GodModeDrawer" % label)
		var em: Dictionary = captured_ops[captured_ops.size() - 1] as Dictionary
		var op_id: String = str(em["op"])
		var params: Dictionary = (em["params"] as Dictionary).duplicate(true)
		# Wait for MapScreen's live host job to finish processing the emitted signal.
		assert_true(await _wait_map_jobs_idle(ms), "%s MapScreen host job finished cleanly" % label)
		# Verify real GameQuery.god_mode_preview contract on the exact emitted payload (excluding post-commit noops).
		var pv_check: Dictionary = GameQuery.god_mode_preview(sb_s, op_id, params)
		assert_no_contract_err.call(label + " preview", pv_check)
		if expect_ok:
			assert_false(
				drawer._reply_lbl.get_theme_color(&"font_color") == RosewoodTheme.semantic_bad_wood(),
				"%s MapScreen live execution succeeded without error reply (reply='%s')" % [label, drawer._reply_lbl.text]
			)
		return em

	# --- TAB 0: SCULPT (10 ops) ---
	drawer._target_npc_id = npc_adv
	drawer._active_tab = _GodModeDrawer.TAB_SCULPT
	drawer._fold_states["sculpt_stones"] = false
	drawer._fold_states["sculpt_items"] = false
	drawer._fold_states["sculpt_cult"] = false
	drawer._fold_states["sculpt_body"] = false
	drawer._stones_amount = 2000
	drawer.refresh_from_session(sb_s)

	# 1. grant_stones
	var em_grant: Dictionary = await run_drawer_op.call("grant_stones", func() -> void:
		(drawer.find_child("BtnGrantStones", true, false) as Button).pressed.emit()
	)
	assert_eq(str(em_grant["op"]), "grant_stones")

	# 2. drain_stones
	drawer._stones_amount = 500
	drawer.refresh_from_session(sb_s)
	var em_drain: Dictionary = await run_drawer_op.call("drain_stones", func() -> void:
		(drawer.find_child("BtnDrainStones", true, false) as Button).pressed.emit()
	)
	assert_eq(str(em_drain["op"]), "drain_stones")

	# 3. spawn_item (non-unique)
	var item_fac := ItemFactory.new(sb_s.gd)
	var non_uniq_id: String = ""
	var uniq_id: String = ""
	for raw_ci in drawer._catalog_items:
		var cid: String = str(raw_ci.get("id", ""))
		if cid == "":
			continue
		if bool(raw_ci.get("unique", false)) and item_fac.is_unique(cid):
			if uniq_id == "":
				uniq_id = cid
		elif not bool(raw_ci.get("unique", false)):
			if non_uniq_id == "":
				non_uniq_id = cid
	assert_true(non_uniq_id != "" and uniq_id != "", "GodModeDrawer catalog has both non-unique and genuinely unique items")
	drawer._selected_item_id = non_uniq_id
	drawer._selected_item_unique = false
	drawer._item_qty = 1
	drawer.refresh_from_session(sb_s)
	var em_spawn: Dictionary = await run_drawer_op.call("spawn_item", func() -> void:
		(drawer.find_child("BtnGrantItem", true, false) as Button).pressed.emit()
	)
	assert_eq(str(em_spawn["op"]), "spawn_item")

	# 4. transfer_artifact (unique artifact currently held by npc_other -> transfer to npc_adv)
	assert_true(
		bool(sb_s.god_mode_op("spawn_item", {"target_id": npc_other, "template_id": uniq_id, "confirm_transfer": true}).get("ok", false)),
		"seeded unique artifact onto npc_other"
	)
	drawer._selected_item_id = uniq_id
	drawer._selected_item_unique = true
	drawer.refresh_from_session(sb_s)
	var em_xfer: Dictionary = await run_drawer_op.call("transfer_artifact", func() -> void:
		(drawer.find_child("BtnGrantItem", true, false) as Button).pressed.emit()
		var conf_box: Node = drawer.find_child("InlineConfirm_transfer_artifact", true, false)
		assert_true(conf_box != null, "transfer_artifact armed InlineConfirm_transfer_artifact")
		(conf_box.find_child("BtnConfirmCommit", true, false) as Button).pressed.emit()
	)
	assert_eq(str(em_xfer["op"]), "transfer_artifact")

	# 5a. advance_realm (stage)
	drawer.refresh_from_session(sb_s)
	var em_adv_stg: Dictionary = await run_drawer_op.call("advance_realm(stage)", func() -> void:
		(drawer.find_child("BtnAdvanceStage", true, false) as Button).pressed.emit()
	)
	assert_eq(str(em_adv_stg["op"]), "advance_realm")

	# 5b. advance_realm (breakthrough)
	var cur_r_adv: int = int(sb_s.db.peek_record("people", npc_adv).get("realm_index", 0))
	drawer._target_realm_idx = mini(4, cur_r_adv + 1)
	drawer.refresh_from_session(sb_s)
	var em_adv_brk: Dictionary = await run_drawer_op.call("advance_realm(breakthrough)", func() -> void:
		(drawer.find_child("BtnForceBreakthrough", true, false) as Button).pressed.emit()
	)
	assert_eq(str(em_adv_brk["op"]), "advance_realm")

	# 6. grant_technique
	var npc_techs_c: Dictionary = Dictionary(sb_s.db.peek_record("people", npc_adv).get("techniques", {}))
	var chosen_tech: String = ""
	for raw_ct in drawer._catalog_techs:
		var tid_c: String = str(raw_ct.get("id", ""))
		if tid_c != "" and not npc_techs_c.has(tid_c):
			chosen_tech = tid_c
			break
	assert_true(chosen_tech != "", "found unlearned technique in drawer catalog")
	drawer._selected_tech_id = chosen_tech
	drawer.refresh_from_session(sb_s)
	var em_tech: Dictionary = await run_drawer_op.call("grant_technique", func() -> void:
		(drawer.find_child("BtnGrantTechnique", true, false) as Button).pressed.emit()
	)
	assert_eq(str(em_tech["op"]), "grant_technique")

	# 7. restore_vitality (injure npc_adv first so op mutates cleanly)
	sb_s.db.sync_purse(npc_adv)
	var rec_inj: Dictionary = sb_s.db.get_record("people", npc_adv)
	rec_inj["vitality"] = 0.45
	rec_inj["dan_doc"] = 20.0
	sb_s.db.put("people", rec_inj)
	drawer.refresh_from_session(sb_s)
	var em_vit: Dictionary = await run_drawer_op.call("restore_vitality", func() -> void:
		(drawer.find_child("BtnRestoreVitality", true, false) as Button).pressed.emit()
	)
	assert_eq(str(em_vit["op"]), "restore_vitality")

	# 8. adjust_lifespan
	drawer._lifespan_delta = 50
	drawer.refresh_from_session(sb_s)
	var em_life: Dictionary = await run_drawer_op.call("adjust_lifespan", func() -> void:
		(drawer.find_child("BtnApplyLifespan", true, false) as Button).pressed.emit()
	)
	assert_eq(str(em_life["op"]), "adjust_lifespan")

	# 9a & 9b. edit_trait (add & remove)
	var cat_tr: Dictionary = NpcTraits.catalogue(sb_s.gd)
	var nt_adv: Dictionary = Dictionary(sb_s.db.peek_record("people", npc_adv).get("npc_traits", {}))
	var chosen_tr: String = ""
	for raw_tr in drawer._catalog_traits:
		var tr_id: String = str(raw_tr.get("id", ""))
		if tr_id != "" and (cat_tr.by_id as Dictionary).has(tr_id) and not _GodModeOps._person_has_trait_pure(nt_adv, cat_tr, tr_id):
			var tk_s: String = str((cat_tr.kind as Dictionary).get(tr_id, ""))
			if tk_s in ["personality", "gained"]:
				chosen_tr = tr_id
				break
	assert_true(chosen_tr != "", "found addable trait in drawer catalog")
	drawer._selected_trait_id = chosen_tr
	drawer.refresh_from_session(sb_s)
	var em_tr_add: Dictionary = await run_drawer_op.call("edit_trait(add)", func() -> void:
		(drawer.find_child("BtnAddTrait", true, false) as Button).pressed.emit()
	)
	assert_eq(str(em_tr_add["op"]), "edit_trait")
	assert_eq(str((em_tr_add["params"] as Dictionary).get("add_trait", "")), chosen_tr)

	drawer.refresh_from_session(sb_s)
	var em_tr_rem: Dictionary = await run_drawer_op.call("edit_trait(remove)", func() -> void:
		(drawer.find_child("BtnRemoveTrait", true, false) as Button).pressed.emit()
	)
	assert_eq(str(em_tr_rem["op"]), "edit_trait")
	assert_eq(str((em_tr_rem["params"] as Dictionary).get("remove_trait", "")), chosen_tr)

	# 10. trigger_tribulation
	drawer._target_npc_id = npc_trib
	drawer.refresh_from_session(sb_s)
	var em_trib: Dictionary = await run_drawer_op.call("trigger_tribulation", func() -> void:
		(drawer.find_child("BtnHeavenlyTribulation", true, false) as Button).pressed.emit()
		var conf_t: Node = drawer.find_child("InlineConfirm_trigger_tribulation", true, false)
		assert_true(conf_t != null, "trigger_tribulation armed InlineConfirm_trigger_tribulation")
		(conf_t.find_child("BtnConfirmCommit", true, false) as Button).pressed.emit()
	)
	assert_eq(str(em_trib["op"]), "trigger_tribulation")

	# --- TAB 1: WEAVE (5 ops: force_duel, edit_tie, relocate_npc, trigger_event, trigger_arc) ---
	drawer._active_tab = _GodModeDrawer.TAB_WEAVE
	drawer._fold_states["weave_duel"] = false
	drawer._fold_states["weave_ties"] = false
	drawer._fold_states["weave_relocate"] = false
	drawer._fold_states["weave_event"] = false
	drawer._fold_states["weave_seeds"] = false

	# 11. force_duel (with watch_both == true)
	drawer._fighter_a_id = npc_duel_a
	drawer._fighter_b_id = npc_duel_b
	drawer._duel_lethal = false
	drawer._duel_watch_both = true
	drawer.refresh_from_session(sb_s)
	var em_duel: Dictionary = await run_drawer_op.call("force_duel(watch_both)", func() -> void:
		(drawer.find_child("BtnLaunchDuel", true, false) as Button).pressed.emit()
	)
	assert_eq(str(em_duel["op"]), "force_duel")
	assert_true(bool((em_duel["params"] as Dictionary).get("watch_both", false)), "force_duel payload carries watch_both: true")
	var wl_after_duel: Array = Array(sb_s.observer_state().get("watchlist_npcs", []))
	var wl_ids: Array[String] = []
	for raw_w in wl_after_duel:
		wl_ids.append(str((raw_w as Dictionary).get("pid", "")) if raw_w is Dictionary else str(raw_w))
	assert_true(wl_ids.has(npc_duel_a) and wl_ids.has(npc_duel_b), "force_duel(watch_both) watched both fighters (got %s)" % str(wl_ids))
	# Close auto-launched spectator replay if FightScreen opened so subsequent tabs stay unobstructed.
	if ms._fight != null and ms._fight.visible:
		ms._fight.close_screen()

	# 12. edit_tie (dao_lu with override_vows == true)
	for pid_u in [npc_tie_a, npc_tie_b]:
		sb_s.db.sync_purse(pid_u)
		sb_s.db.sync_age(pid_u)
		var ru: Dictionary = sb_s.db.get_record("people", pid_u)
		ru["age"] = maxf(25.0, float(ru.get("age", 25.0)))
		ru["parent_id"] = ""
		ru["master_id"] = ""
		for t_ex in sb_s.db.ties_of(pid_u):
			if Dictionary(t_ex.get("pin", {})).has("dao_lu"):
				Ties.end_record(sb_s.gd, sb_s.db, t_ex, "test_reset", sb_s.season_index())
		sb_s.db.put("people", ru)
	drawer._tie_a_id = npc_tie_a
	drawer._tie_b_id = npc_tie_b
	drawer._tie_kind = "dao_lu"
	drawer._tie_override_vows = true
	drawer.refresh_from_session(sb_s)
	var em_tie: Dictionary = await run_drawer_op.call("edit_tie(override_vows)", func() -> void:
		(drawer.find_child("BtnApplyTie", true, false) as Button).pressed.emit()
	)
	assert_eq(str(em_tie["op"]), "edit_tie")
	assert_true(bool((em_tie["params"] as Dictionary).get("override_vows", false)), "edit_tie payload carries override_vows: true")

	# 13. relocate_npc
	var npc_reloc: String = npc_adv
	var cur_loc_r: String = str(sb_s.db.peek_record("people", npc_reloc).get("location_id", ""))
	var dest_pl_id: String = ""
	for raw_cp in drawer._cached_places:
		var pl_cid: String = str(raw_cp.get("id", ""))
		if pl_cid != "" and pl_cid != cur_loc_r:
			dest_pl_id = pl_cid
			break
	assert_true(dest_pl_id != "", "found destination place for relocate_npc")
	drawer._target_npc_id = npc_reloc
	drawer._relocate_place_id = dest_pl_id
	drawer.refresh_from_session(sb_s)
	var em_reloc: Dictionary = await run_drawer_op.call("relocate_npc", func() -> void:
		(drawer.find_child("BtnRelocate", true, false) as Button).pressed.emit()
	)
	assert_eq(str(em_reloc["op"]), "relocate_npc")

	# 14. trigger_event (real eligible NPC-capable event)
	var ev_npc: String = ""
	var ev_tpl_id: String = ""
	for cand in npcs:
		if not bool(sb_s.db.peek_record("people", cand).get("alive", false)):
			continue
		var elig: Array = _GodModeOps.list_npc_eligible_events(sb_s, cand)
		if not elig.is_empty():
			ev_npc = cand
			ev_tpl_id = str((elig[0] as Dictionary).get("id", ""))
			break
	assert_true(ev_npc != "" and ev_tpl_id != "", "found NPC with eligible event for trigger_event contract test")
	drawer._event_trigger_mode = "event"
	drawer._target_npc_id = ev_npc
	drawer._selected_event_id = ev_tpl_id
	drawer.refresh_from_session(sb_s)
	var em_ev: Dictionary = await run_drawer_op.call("trigger_event", func() -> void:
		(drawer.find_child("BtnTriggerEvent", true, false) as Button).pressed.emit()
	)
	assert_eq(str(em_ev["op"]), "trigger_event")

	# 15. trigger_arc (exercise arc mode preview & direct contract check against GodModeOps)
	drawer._event_trigger_mode = "arc"
	drawer._target_npc_id = npc_adv
	drawer._selected_arc_family = "vengeance"
	drawer.refresh_from_session(sb_s)
	var arc_params := {
		"target_id": drawer._target_npc_id,
		"family": drawer._selected_arc_family,
		"expected_state_revision": sb_s.get_state_revision(),
	}
	var pv_arc: Dictionary = GameQuery.god_mode_preview(sb_s, "trigger_arc", arc_params)
	assert_no_contract_err.call("trigger_arc preview", pv_arc)
	var res_arc: Dictionary = sb_s.god_mode_op("trigger_arc", arc_params)
	assert_no_contract_err.call("trigger_arc apply", res_arc)
	assert_true(
		bool(res_arc.get("ok", false)) or str(res_arc.get("reason", "")) == "arcs_phase4_pending",
		"trigger_arc either succeeds (Phase 4) or cleanly reports arcs_phase4_pending (got %s)" % str(res_arc)
	)

	# --- TAB 2: WORLD (4 ops: shift_land_qi, trigger_world_cycle, edit_sect_politics x4, edit_sect_treasury) ---
	drawer._active_tab = _GodModeDrawer.TAB_WORLD
	drawer._fold_states["world_qi"] = false
	drawer._fold_states["world_cycles"] = false
	drawer._fold_states["world_sects"] = false
	drawer._target_place_id = dest_pl_id
	drawer._qi_mult = 2.5
	drawer.refresh_from_session(sb_s)

	# 16. shift_land_qi (apply + reset)
	var em_qi: Dictionary = await run_drawer_op.call("shift_land_qi(apply)", func() -> void:
		(drawer.find_child("BtnApplyQi", true, false) as Button).pressed.emit()
	)
	assert_eq(str(em_qi["op"]), "shift_land_qi")
	drawer.refresh_from_session(sb_s)
	var em_qi_rst: Dictionary = await run_drawer_op.call("shift_land_qi(reset)", func() -> void:
		(drawer.find_child("BtnResetQi", true, false) as Button).pressed.emit()
	)
	assert_eq(str(em_qi_rst["op"]), "shift_land_qi")

	# 17. trigger_world_cycle
	drawer._selected_cycle_id = "secret_realm"
	drawer.refresh_from_session(sb_s)
	var em_cyc: Dictionary = await run_drawer_op.call("trigger_world_cycle", func() -> void:
		(drawer.find_child("BtnTriggerCrisis", true, false) as Button).pressed.emit()
	)
	assert_eq(str(em_cyc["op"]), "trigger_world_cycle")

	# 18. edit_sect_politics — ALL 4 actions: set_relation, set_vassal_loyalty, force_rebellion, force_succession
	assert_true(drawer._cached_sects.size() >= 3, "at least 3 active sects in drawer cache")
	var s_a: String = str(drawer._cached_sects[0]["id"])
	var s_b: String = str(drawer._cached_sects[1]["id"])
	var s_vas: String = str(drawer._cached_sects[2]["id"])
	# Establish clean vassalage on s_vas -> s_a so set_vassal_loyalty & force_rebellion both pass live!
	var v_rec: Dictionary = sb_s.db.get_record("sects", s_vas)
	var l_rec: Dictionary = sb_s.db.get_record("sects", s_a)
	v_rec["lord_id"] = s_a
	v_rec["loyalty"] = 40.0
	v_rec["loyalty_state"] = "loyal"
	var l_vas_arr: Array = Array(l_rec.get("vassals", [])).duplicate()
	if not l_vas_arr.has(s_vas):
		l_vas_arr.append(s_vas)
	l_rec["vassals"] = l_vas_arr
	sb_s.db.put("sects", v_rec)
	sb_s.db.put("sects", l_rec)

	# 18a. set_relation ("pact")
	drawer._sect_a_id = s_a
	drawer._sect_b_id = s_b
	drawer._sect_relation = "pact"
	drawer.refresh_from_session(sb_s)
	var em_pol_rel: Dictionary = await run_drawer_op.call("edit_sect_politics(set_relation)", func() -> void:
		(drawer.find_child("BtnSetRelation", true, false) as Button).pressed.emit()
	)
	assert_eq(str(em_pol_rel["op"]), "edit_sect_politics")
	assert_eq(str((em_pol_rel["params"] as Dictionary).get("action", "")), "set_relation")

	# 18b. set_vassal_loyalty
	drawer._sect_a_id = s_vas
	drawer._vassal_loyalty = 78
	drawer.refresh_from_session(sb_s)
	var em_pol_loy: Dictionary = await run_drawer_op.call("edit_sect_politics(set_vassal_loyalty)", func() -> void:
		(drawer.find_child("BtnSetLoyalty", true, false) as Button).pressed.emit()
	)
	assert_eq(str(em_pol_loy["op"]), "edit_sect_politics")
	assert_eq(str((em_pol_loy["params"] as Dictionary).get("action", "")), "set_vassal_loyalty")

	# 18c. force_rebellion
	drawer._sect_a_id = s_vas
	drawer.refresh_from_session(sb_s)
	var em_pol_reb: Dictionary = await run_drawer_op.call("edit_sect_politics(force_rebellion)", func() -> void:
		(drawer.find_child("BtnForceRebellion", true, false) as Button).pressed.emit()
		var conf_r: Node = drawer.find_child("InlineConfirm_force_rebellion", true, false)
		assert_true(conf_r != null, "force_rebellion armed InlineConfirm_force_rebellion")
		(conf_r.find_child("BtnConfirmCommit", true, false) as Button).pressed.emit()
	)
	assert_eq(str(em_pol_reb["op"]), "edit_sect_politics")
	assert_eq(str((em_pol_reb["params"] as Dictionary).get("action", "")), "force_rebellion")

	# 18d. force_succession
	drawer._sect_a_id = s_a
	drawer._sect_successor_id = ""
	drawer.refresh_from_session(sb_s)
	var em_pol_suc: Dictionary = await run_drawer_op.call("edit_sect_politics(force_succession)", func() -> void:
		(drawer.find_child("BtnForceSuccession", true, false) as Button).pressed.emit()
		var conf_s: Node = drawer.find_child("InlineConfirm_force_succession", true, false)
		assert_true(conf_s != null, "force_succession armed InlineConfirm_force_succession")
		(conf_s.find_child("BtnConfirmCommit", true, false) as Button).pressed.emit()
	)
	assert_eq(str(em_pol_suc["op"]), "edit_sect_politics")
	assert_eq(str((em_pol_suc["params"] as Dictionary).get("action", "")), "force_succession")

	# 19. edit_sect_treasury (grant & drain)
	drawer._sect_a_id = s_a
	drawer._sect_treasury_amount = 5000
	drawer.refresh_from_session(sb_s)
	var em_tr_g: Dictionary = await run_drawer_op.call("edit_sect_treasury(grant)", func() -> void:
		(drawer.find_child("BtnGrantTreasury", true, false) as Button).pressed.emit()
	)
	assert_eq(str(em_tr_g["op"]), "edit_sect_treasury")
	drawer._sect_treasury_amount = 1000
	drawer.refresh_from_session(sb_s)
	var em_tr_d: Dictionary = await run_drawer_op.call("edit_sect_treasury(drain)", func() -> void:
		(drawer.find_child("BtnDrainTreasury", true, false) as Button).pressed.emit()
	)
	assert_eq(str(em_tr_d["op"]), "edit_sect_treasury")

	# --- ALL 5 STORY SEEDS ---
	var seed_npcs: Array[String] = _collect_living_non_beast_npcs(sb_s, 20)
	var seed_trib_npc: String = _find_tribulation_eligible_npc(sb_s, seed_npcs, [npc_adv, npc_other])
	assert_true(seed_trib_npc != "", "found tribulation-eligible NPC for heavenly_tribulation_storm seed")

	var expected_seeds: Array[String] = [
		"anoint_underdog",
		"spark_great_war",
		"awaken_rival_prodigies",
		"ancient_relic_awakening",
		"heavenly_tribulation_storm",
	]
	drawer._active_tab = _GodModeDrawer.TAB_WEAVE
	drawer._fold_states["weave_seeds"] = false
	for sid_seed in expected_seeds:
		if sid_seed == "heavenly_tribulation_storm":
			drawer._target_npc_id = seed_trib_npc
		else:
			drawer._target_npc_id = npc_adv
			drawer._fighter_a_id = npc_adv
			drawer._fighter_b_id = npc_other
		drawer._sect_a_id = s_a
		drawer._sect_b_id = s_b
		drawer._target_place_id = dest_pl_id
		drawer.refresh_from_session(sb_s)

		var pre_seed_cnt: int = captured_seeds.size()
		var seed_btn: Button = drawer.find_child("BtnSeed_" + sid_seed, true, false) as Button
		assert_true(seed_btn != null and not seed_btn.disabled, "Story Seed button BtnSeed_%s exists and is enabled" % sid_seed)
		if seed_btn == null or seed_btn.disabled:
			continue
		seed_btn.pressed.emit()
		var conf_seed: Node = drawer.find_child("InlineConfirm_story_seed_" + sid_seed, true, false)
		assert_true(conf_seed != null, "Story Seed '%s' armed inline confirmation" % sid_seed)
		if conf_seed == null:
			continue
		(conf_seed.find_child("BtnConfirmCommit", true, false) as Button).pressed.emit()
		assert_eq(captured_seeds.size(), pre_seed_cnt + 1, "Story Seed '%s' emitted story_seed_requested" % sid_seed)
		var em_seed: Dictionary = captured_seeds[captured_seeds.size() - 1] as Dictionary
		var steps_arr: Array = Array(em_seed.get("steps", []))
		assert_true(steps_arr.size() >= 3, "Story Seed '%s' composed >= 3 steps" % sid_seed)

		# Wait for MapScreen's live multi-step execution to complete.
		assert_true(await _wait_map_jobs_idle(ms), "Story Seed '%s' MapScreen execution finished cleanly" % sid_seed)
		assert_false(
			drawer._reply_lbl.get_theme_color(&"font_color") == RosewoodTheme.semantic_bad_wood(),
			"Story Seed '%s' completed with ZERO step errors (reply='%s')" % [sid_seed, drawer._reply_lbl.text]
		)
		# Verify every step's exact payload shape passes GameQuery.god_mode_preview with ZERO contract errors.
		for st_raw in steps_arr:
			var st_d: Dictionary = st_raw as Dictionary
			var st_pv: Dictionary = GameQuery.god_mode_preview(sb_s, str(st_d.get("op", "")), Dictionary(st_d.get("params", {})))
			assert_no_contract_err.call("Story Seed '%s' step '%s'" % [sid_seed, str(st_d.get("op", ""))], st_pv)

	drawer.op_requested.disconnect(cap_op_cb)
	drawer.story_seed_requested.disconnect(cap_seed_cb)
	ms._close_god_drawer()
	_cleanup_test_divine_checkpoints(ms)
	_bind_temp_session_to_map(ms, orig_s)
	sb_s.shutdown()


func test_phase2_consent_accept_then_cancel_zero_latch_and_clears_followup() -> void:
	# CL-P0-4: Trigger SandboxConsentModal, simulate Accept -> Cancel during checkpoint save / before commit,
	# assert sandbox_latched == false and _pending_checkpoint_followup is cleared.
	var ms: Control = await _ensure_booted()
	var orig_s: GameSession = _shared_session
	var clean_s := GameSession.new(_make_gd(), null)
	var nr: Dictionary = clean_s.new_game(43, {"start_mode": "observer"}, null, "observer")
	assert_true(bool(nr.get("ok", false)), "clean OBSERVER_READONLY session booted")
	assert_false(clean_s.is_sandbox_mode(), "precondition: sandbox_latched == false")

	_bind_temp_session_to_map(ms, clean_s)
	ms._open_god_drawer(0, "", "")
	var grant_btn: Button = ms._god_drawer.find_child("BtnGrantStones", true, false) as Button
	assert_true(grant_btn != null and not grant_btn.disabled, "BtnGrantStones available in read-only drawer")
	grant_btn.pressed.emit()
	assert_true(ms._is_sandbox_consent_open(), "SandboxConsentModal popped on commit attempt")
	assert_true(ms._sandbox_consent_accept_btn != null and ms._sandbox_consent_cancel_btn != null, "Consent modal buttons mounted")

	# Click Accept (starts async pre-sandbox checkpoint save job), then immediately Cancel before commit!
	ms._sandbox_consent_accept_btn.pressed.emit()
	assert_true(ms._consent_modal_saving, "Accept started pre-sandbox checkpoint save")
	assert_true(ms._pending_checkpoint_followup.is_valid(), "Accept registered _pending_checkpoint_followup")
	ms._sandbox_consent_cancel_btn.pressed.emit()

	assert_false(ms._is_sandbox_consent_open(), "Cancel closed SandboxConsentModal")
	assert_false(ms._pending_checkpoint_followup.is_valid(), "Cancel immediately cleared _pending_checkpoint_followup")
	assert_true(await _wait_map_jobs_idle(ms), "in-flight save job finished cleanly without crash")

	assert_false(clean_s.is_sandbox_mode(), "CL-P0-4: sandbox_latched remains strictly false after Accept -> Cancel")
	assert_false(ms._pending_checkpoint_followup.is_valid(), "_pending_checkpoint_followup remains cleared after save finishes")
	assert_eq(int(clean_s.observer_state().get("intervention_count", 0)), 0, "aborted decree did not execute")

	ms._close_god_drawer()
	_cleanup_test_divine_checkpoints(ms)
	_bind_temp_session_to_map(ms, orig_s)
	clean_s.shutdown()


func test_phase2_consent_checkpoint_op_chaining_and_5_consecutive_decrees_stability() -> void:
	# P0-2 & CL-P0-3: Execute Consent -> Checkpoint -> Op chain, followed by 5 consecutive checkpointed
	# decrees through live MapScreen verifying zero stale_target, zero main-thread DB race, and exact mutation!
	var ms: Control = await _ensure_booted()
	var orig_s: GameSession = _shared_session
	var chain_s := GameSession.new(_make_gd(), null)
	var nr: Dictionary = chain_s.new_game(47, {"start_mode": "observer"}, null, "observer")
	assert_true(bool(nr.get("ok", false)), "fresh observer session booted for consent->checkpoint->op test")

	_bind_temp_session_to_map(ms, chain_s)
	var npcs: Array[String] = _collect_living_non_beast_npcs(chain_s, 4)
	assert_true(npcs.size() >= 1, "found living NPC target")
	var pid: String = npcs[0]
	var bal0: float = chain_s.db.peek_purse(pid)

	# 1. Consent -> Checkpoint -> First Op via live drawer button + Consent Accept.
	ms._open_god_drawer(0, "npc", pid)
	var drawer: Control = ms._god_drawer
	drawer._stones_amount = 500
	drawer.refresh_from_session(chain_s)
	(drawer.find_child("BtnGrantStones", true, false) as Button).pressed.emit()
	assert_true(ms._is_sandbox_consent_open(), "Consent modal opened for first unsandboxed decree")
	ms._sandbox_consent_accept_btn.pressed.emit()
	assert_true(await _wait_map_jobs_idle(ms), "Consent -> Checkpoint -> Enable -> Op chain settled cleanly")

	assert_true(chain_s.is_sandbox_mode(), "sandbox mode latched after Consent Accept")
	assert_near(chain_s.db.peek_purse(pid), bal0 + 500.0, 1e-5, "first decree mutated balance by +500 LT")
	assert_eq(int(chain_s.observer_state().get("intervention_count", 0)), 1, "intervention_count == 1 after first decree")
	assert_false(
		drawer._reply_lbl.get_theme_color(&"font_color") == RosewoodTheme.semantic_bad_wood(),
		"first chained decree succeeded without stale_target/error (reply='%s')" % drawer._reply_lbl.text
	)

	# 2. Five consecutive checkpointed decrees (backdating checkpoint unix by 200s before each so
	# every decree runs the full Save Checkpoint -> _on_save_done -> Host Job god_mode_op pipeline!).
	var expected_bal: float = bal0 + 500.0
	for step_i in range(1, 6):
		var obs_rec: Dictionary = chain_s.db.get_record("world", "w_observer_state")
		var cps: Array = Array(obs_rec.get("divine_checkpoints", [])).duplicate(true)
		for cp_v in cps:
			if cp_v is Dictionary:
				(cp_v as Dictionary)["unix"] = int((cp_v as Dictionary).get("unix", 0)) - 200
		obs_rec["divine_checkpoints"] = cps
		chain_s.db.put("world", obs_rec)

		ms._on_god_drawer_op_requested(
			"grant_stones",
			{
				"target_id": pid,
				"amount": 200,
				"expected_state_revision": chain_s.get_state_revision(),
			},
			true
		)
		assert_true(ms._is_any_job_busy(), "decree #%d launched async checkpoint/op pipeline" % step_i)
		assert_true(await _wait_map_jobs_idle(ms), "decree #%d completed checkpoint + op cleanly" % step_i)
		expected_bal += 200.0
		assert_near(
			chain_s.db.peek_purse(pid),
			expected_bal,
			1e-5,
			"decree #%d mutated balance cleanly to %.1f" % [step_i, expected_bal]
		)
		assert_eq(
			int(chain_s.observer_state().get("intervention_count", 0)),
			1 + step_i,
			"decree #%d incremented intervention_count to %d" % [step_i, 1 + step_i]
		)
		assert_false(
			drawer._reply_lbl.get_theme_color(&"font_color") == RosewoodTheme.semantic_bad_wood(),
			"decree #%d produced zero stale_target/error (reply='%s')" % [step_i, drawer._reply_lbl.text]
		)

	ms._close_god_drawer()
	_cleanup_test_divine_checkpoints(ms)
	_bind_temp_session_to_map(ms, orig_s)
	chain_s.shutdown()


func test_phase2_layout_bounds_consent_journal_drawer_locales_and_music_player_clearance() -> void:
	# P0-3 & P0-4:
	# 1) SandboxConsentModal.size.y <= vp.y - 24 at both 1280x720 and 1920x1080.
	# 2) ObserverJournalWindow.size.y <= vp.y - 32 and FooterBar / BtnCloseFooter completely inside viewport.
	# 3) _GodModeDrawer.size.x <= 340.5 across en, vi, AND en_PSEUDO (all tabs).
	# 4) Floating Music Player has 0 px overlap with Z1SandboxMenuBtn and ObserverClockBar at 1280x720 EN & VI.
	var ms: Control = await _ensure_booted()
	var orig_s: GameSession = _shared_session
	var orig_win_sz: Vector2i = get_tree().root.size
	var orig_locale: String = ms._loc().active_locale()

	# 1. SandboxConsentModal height bounds at both 1280x720 and 1920x1080.
	for vp_target in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		get_tree().root.size = vp_target
		ms.size = Vector2(vp_target)
		ms._open_sandbox_consent_modal()
		await get_tree().process_frame
		ms._layout_observer_hud()
		await get_tree().process_frame
		var vp_now: Vector2 = ms.get_viewport_rect().size
		assert_true(ms._is_sandbox_consent_open(), "SandboxConsentModal open at %s" % str(vp_target))
		assert_true(
			ms._sandbox_consent_modal.size.y <= vp_now.y - 24.0 + 0.5,
			"SandboxConsentModal.size.y (%.1f) <= vp.y - 24 (%.1f) at %s" % [ms._sandbox_consent_modal.size.y, vp_now.y - 24.0, str(vp_target)]
		)
		var cm_rect: Rect2 = ms._sandbox_consent_modal.get_global_rect()
		assert_true(
			cm_rect.position.y >= 0.0 and cm_rect.end.y <= vp_now.y + 0.5,
			"SandboxConsentModal fits vertically inside viewport at %s (rect=%s, vp=%s)" % [str(vp_target), str(cm_rect), str(vp_now)]
		)
		ms._close_sandbox_consent_modal(true)

	# 2. ObserverJournalWindow height bounds & FooterBar / BtnCloseFooter completely inside viewport at 1280x720 & 1920x1080.
	for vp_j in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		get_tree().root.size = vp_j
		ms.size = Vector2(vp_j)
		ms._on_god_drawer_open_journal_requested()
		await get_tree().process_frame
		ms._layout_observer_hud()
		await get_tree().process_frame
		var vp_now_j: Vector2 = ms.get_viewport_rect().size
		assert_true(ms._journal_win != null and ms._journal_win.visible, "ObserverJournalWindow visible at %s" % str(vp_j))
		assert_true(
			ms._journal_win.size.y <= vp_now_j.y - 32.0 + 0.5,
			"ObserverJournalWindow.size.y (%.1f) <= vp.y - 32 (%.1f) at %s" % [ms._journal_win.size.y, vp_now_j.y - 32.0, str(vp_j)]
		)
		var footer_bar: Control = ms._journal_win.find_child("FooterBar", true, false) as Control
		var btn_close_ft: Control = ms._journal_win.find_child("BtnCloseFooter", true, false) as Control
		assert_true(footer_bar != null and footer_bar.visible, "FooterBar visible at %s" % str(vp_j))
		assert_true(btn_close_ft != null and btn_close_ft.visible, "BtnCloseFooter visible at %s" % str(vp_j))
		var vp_rect_j := Rect2(Vector2.ZERO, vp_now_j + Vector2(0.5, 0.5))
		assert_true(
			vp_rect_j.encloses(footer_bar.get_global_rect()),
			"FooterBar (%s) completely inside viewport (%s) at %s" % [str(footer_bar.get_global_rect()), str(vp_now_j), str(vp_j)]
		)
		assert_true(
			vp_rect_j.encloses(btn_close_ft.get_global_rect()),
			"BtnCloseFooter (%s) completely inside viewport (%s) at %s" % [str(btn_close_ft.get_global_rect()), str(vp_now_j), str(vp_j)]
		)
		ms._journal_win.close_dialog()

	# 3. _GodModeDrawer.size.x <= 340.5 across en, vi, AND en_PSEUDO (across all 5 tabs).
	get_tree().root.size = Vector2i(1280, 720)
	ms.size = Vector2(1280, 720)
	ms._open_god_drawer(0, "", "")
	for loc_code in ["en", "vi", Loc.PSEUDO_LOCALE]:
		ms._loc().set_locale(loc_code)
		for tab_i in range(5):
			ms._god_drawer.open_for_target(tab_i, "", "")
			ms._layout_observer_hud()
			await get_tree().process_frame
			assert_true(
				ms._god_drawer.size.x <= 340.5,
				"_GodModeDrawer.size.x (%.2f) <= 340.5 in locale '%s' tab %d" % [ms._god_drawer.size.x, loc_code, tab_i]
			)
	ms._close_god_drawer()

	# 4. Floating Music Player has 0 px overlap with ObserverClockBar AND Z1SandboxMenuBtn at 1280x720 EN & VI.
	# 4a. Detached Observer Mode (ObserverClockBar).
	for loc_m in ["en", "vi"]:
		ms._loc().set_locale(loc_m)
		ms._refresh()
		await get_tree().process_frame
		ms._position_music_player()
		await get_tree().process_frame
		if ms._music_player.visible and ms._observer_clock_bar != null and ms._observer_clock_bar.visible:
			var mp_r: Rect2 = ms._music_player.get_global_rect()
			var oc_r: Rect2 = ms._observer_clock_bar.get_global_rect()
			assert_false(
				mp_r.intersects(oc_r, false),
				"MusicPlayer (%s) has 0 px overlap with ObserverClockBar (%s) at 1280x720 '%s'" % [str(mp_r), str(oc_r), loc_m]
			)

	# 4b. POSSESSED_SANDBOX Mode (Z1SandboxMenuBtn).
	var sb_pos := GameSession.new(_make_gd(), null)
	assert_true(bool(sb_pos.new_game(53, {"name": "MusicClearHero"}, null, "mortal").get("ok", false)))
	assert_true(bool(sb_pos.enable_sandbox_mode().get("ok", false)))
	_bind_temp_session_to_map(ms, sb_pos)
	for loc_m2 in ["en", "vi"]:
		ms._loc().set_locale(loc_m2)
		ms.size = Vector2(1280, 720)
		ms._refresh()
		await get_tree().process_frame
		ms._position_music_player()
		await get_tree().process_frame
		assert_true(ms._z1_sandbox_bar.visible, "Z1SandboxBar visible in POSSESSED_SANDBOX (%s)" % loc_m2)
		if ms._music_player.visible and ms._z1_sandbox_menu_btn != null and ms._z1_sandbox_menu_btn.visible:
			var mp_r2: Rect2 = ms._music_player.get_global_rect()
			var z1m_r: Rect2 = ms._z1_sandbox_menu_btn.get_global_rect()
			var z1b_r: Rect2 = ms._z1_sandbox_bar.get_global_rect()
			assert_false(
				mp_r2.intersects(z1m_r, false),
				"MusicPlayer (%s) has 0 px overlap with Z1SandboxMenuBtn (%s) at 1280x720 '%s'" % [str(mp_r2), str(z1m_r), loc_m2]
			)
			assert_false(
				mp_r2.intersects(z1b_r, false),
				"MusicPlayer (%s) has 0 px overlap with Z1SandboxBar (%s) at 1280x720 '%s'" % [str(mp_r2), str(z1b_r), loc_m2]
			)

	# Restore locale, viewport size, and shared session cleanly.
	ms._loc().set_locale(orig_locale)
	get_tree().root.size = orig_win_sz
	ms.size = Vector2(orig_win_sz)
	_bind_temp_session_to_map(ms, orig_s)
	sb_pos.shutdown()
