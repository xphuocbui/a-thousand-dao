extends DaoTestSuite
## Phase 4 (Wave 4B): End-to-End UI Integration & Contract Test Suite for Living World Grand-Sim v2.
##
## Verifies the full live `MapScreen` + `WindowHost` + Observer & Mortal `GameSession` flows:
## - Observer Mode launches on `"sect_realms"` default lens (`ADR-0007`) + Z1 Dynamic Era Pill populated
## - Bare `F` opens `CharacterFinderWindow` in Observer Mode (`Ctrl+F` in Mortal, keeping bare `F` for Refining)
## - `CharacterFinderWindow` signals (`character_selected`, `watch_toggled`, `locate_requested`, `intervene_requested`)
##   and `< 1600 px` compact clamp (`<= 540 px`, `>= 300 px` map corridor beside `GodModeDrawer`)
## - `Shift+1..0` switches all 10 Map Lenses across all modes (`Shift+2` -> `live_dramas` with live pins)
##   while preserving bare `1/2/3` Observer speeds and bare `0` Mortal zoom-fit
## - End-to-end follow loop: `sect_realms` default -> `live_dramas` hotspot -> click -> `CharacterWindow` / Watch / `[Meddle]`
## - Clicking Z1 Dynamic Era Pill opens `WorldLegendsWindow` Tab 6 `"ledger"`
## - Clicking `[Meddle]` in `CharacterWindow` opens `GodModeDrawer` targeted on that cultivator
## - Clicking `[Lenses]` opens `MapLensesPopover` (10 lenses) and `Esc` closes it cleanly; Z4 `<= 480 px` at `720p`
## - Zero `"WorldDB"` references in `src/ui/` (`ADR-0006`).

const _MapScreen := preload("res://src/ui/greybox/map_screen.gd")
const _MapLensesPopover := preload("res://src/ui/hud/map_lenses_popover.gd")
const _GodModeDrawer := preload("res://src/ui/windows/god_mode_drawer.gd")

static var _headless_gd_cached: GameData = null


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


func _mount_map_screen(s: GameSession, res: Vector2 = Vector2(1280, 720)) -> Control:
	var ms: Control = _MapScreen.new()
	ms._args = PackedStringArray(["--ratings-off", "--windowed-run"])
	ms.gd = _make_gd()
	ms.session = s
	ms.open_title_on_boot = false
	ms.size = res
	add_child(ms)
	ms._map.size = res
	return ms


func _teardown_map_screen(ms: Control) -> void:
	if ms == null or not is_instance_valid(ms):
		return
	if ms.turn != null:
		ms.turn.cancel_and_join()
	ms._reap_shutdown_jobs(true)
	if ms.get_parent() != null:
		ms.get_parent().remove_child(ms)
	ms.free()


func _make_observer_session(seed_v: int = 4419) -> GameSession:
	var gd: GameData = _make_gd()
	var s := GameSession.new(gd, null, TestFixtures.tree())
	track_session(s)
	s.ratings_background = false
	var r: Dictionary = s.new_game_with_world(
		seed_v, {"start_mode": "observer"}, TestFixtures.cached_small_world(seed_v, false), "observer"
	)
	assert_true(bool(r.get("ok", false)), "observer session booted cleanly")
	return s


func _make_mortal_session(seed_v: int = 4423) -> GameSession:
	var gd: GameData = _make_gd()
	var s := GameSession.new(gd, null, TestFixtures.tree())
	track_session(s)
	s.ratings_background = false
	var r: Dictionary = s.new_game_with_world(
		seed_v,
		{"mode": "roll", "name": "Lâm Đạo", "gender": "male", "origin": "tan_tu"},
		TestFixtures.cached_small_world(seed_v, false)
	)
	assert_true(bool(r.get("ok", false)), "mortal session booted cleanly")
	return s


func test_observer_launch_defaults_finder_lenses_era_pill_meddle_and_compact_corridor() -> void:
	var s: GameSession = _make_observer_session(4419)
	# Seed a personal ambition milestone & active arc so live_dramas has clickable pins.
	var people_tbl: Dictionary = s.db.table_view("people")
	var sample_pid: String = ""
	var sample_place: String = ""
	for raw_k in people_tbl.keys():
		var p: Dictionary = people_tbl[raw_k] as Dictionary
		if bool(p.get("alive", true)) and not bool(p.get("is_beast", false)):
			sample_pid = str(raw_k)
			sample_place = str(p.get("location_id", p.get("home_id", "")))
			if sample_place != "":
				break
	assert_true(sample_pid != "" and sample_place != "", "found living cultivator and place in observer world")
	var p_rec: Dictionary = s.db.get_record("people", sample_pid)
	var ag: Dictionary = Dictionary(p_rec.get("agent", {})).duplicate(true)
	ag["milestone"] = {
		"kind": "forge_signature_art_or_relic",
		"stage": 1,
		"started_season": s.season_index() - 1,
		"resolve_season": s.season_index() + 2,
		"place_id": sample_place,
		"target_id": "",
		"creation_kind": "art",
		"name_parts": {"k": "art", "p": 0, "c": 1, "s": 0},
	}
	p_rec["agent"] = ag
	s.db.put("people", p_rec)
	s._bump_state_revision()

	var ms: Control = _mount_map_screen(s, Vector2(1280, 720))
	for _i in 3:
		await get_tree().process_frame

	# 1. Observer Mode launches on "sect_realms" default lens (ADR-0007)
	assert_eq(
		ms._active_map_mode,
		MapView.OBSERVER_DEFAULT_LENS,
		"Observer Mode launches on sect_realms default map lens"
	)
	assert_eq(
		ms._map.get_active_strategic_lens(),
		"sect_realms",
		"MapView active strategic lens is sect_realms on Observer launch"
	)
	assert_true(ms._map.get_strategic_lens_pin_count() > 0, "sect_realms renders active sect/great-power pins")

	# 2. Z4 bottom toolbar <= 480 px at 720p with 4 pinned Observer lenses + [Lenses] popover button
	ms._layout_bottom_toolbar()
	await get_tree().process_frame
	assert_eq(ms._mode_buttons.size(), 4, "Z4 mounts exactly 4 pinned lens buttons in Observer Mode")
	for lid in _MapLensesPopover.get_pinned_lenses(true):
		var internal_k: String = "" if lid == "terrain" else lid
		assert_true(ms._mode_buttons.has(internal_k), "Observer Z4 pinned buttons include %s" % lid)
	assert_true(ms._lenses_popover_btn != null and ms._lenses_popover_btn.visible, "Z4 [Lenses] popover button is visible")
	assert_true(
		ms._z4.size.x <= 480.5,
		"Z4 bottom toolbar width (%.1f px) fits <= 480 px at 720p" % ms._z4.size.x
	)
	# Verify 720p VI Z4 toolbar sits cleanly on 2 rows (zero lonely 3rd-row wrap for "Tên gọi")
	var prev_loc: String = ms._loc().active_locale()
	ms._loc().set_locale("vi")
	ms._sync_hud_chrome_locale()
	ms._layout_bottom_toolbar()
	await get_tree().process_frame
	assert_true(
		ms._z4.size.x <= 480.5,
		"VI Z4 bottom toolbar width (%.1f px) fits <= 480 px at 720p" % ms._z4.size.x
	)
	assert_true(
		ms._z4_controls_row.size.y <= 32.0,
		"VI 720p Z4 controls row stays strictly single-line (no 3rd-row wrap for 'Tên gọi'; got h=%.1f)" % ms._z4_controls_row.size.y
	)
	ms._loc().set_locale(prev_loc)
	ms._sync_hud_chrome_locale()
	ms._layout_bottom_toolbar()
	await get_tree().process_frame

	# 3. Clicking [Lenses] opens MapLensesPopover (all 10 lenses), Esc closes it cleanly (without opening GameMenu)
	ms._lenses_popover_btn.pressed.emit()
	await get_tree().process_frame
	assert_true(ms._lenses_popover.visible, "Clicking [Lenses] opens MapLensesPopover")
	assert_eq(ms._lenses_popover.get_lens_count(), 10, "MapLensesPopover lists all 10 strategic lenses")
	ms._unhandled_key_input(_key_ev(KEY_ESCAPE))
	assert_false(ms._lenses_popover.visible, "Esc closes MapLensesPopover")
	assert_false(ms._menu.visible, "Esc closing MapLensesPopover does not open GameMenu")

	# 4. Shift+2 switches to live_dramas with live pins, while bare 1/2/3 preserve Observer speeds
	ms._unhandled_key_input(_key_ev(KEY_2, false, false, false, true))
	assert_eq(ms._active_map_mode, "live_dramas", "Shift+2 switches active map lens to live_dramas")
	assert_eq(ms._map.get_active_strategic_lens(), "live_dramas", "MapView reflects live_dramas lens")
	assert_true(ms._map.get_strategic_lens_pin_count() > 0, "live_dramas renders live hotspot pins")
	assert_eq(
		ms.turn.observer_speed,
		TurnController.OBSERVER_SPEED_PAUSE,
		"Shift+2 must NOT trigger Observer 4x speed"
	)
	ms._unhandled_key_input(_key_ev(KEY_2, false, false, false, false))
	assert_eq(
		ms.turn.observer_speed,
		TurnController.OBSERVER_SPEED_4X,
		"Bare 2 still triggers Observer 4x speed"
	)
	ms.turn.stop_observer()

	# 5. Bare F in Observer Mode opens CharacterFinderWindow
	ms._unhandled_key_input(_key_ev(KEY_F, false, false, false, false))
	await get_tree().process_frame
	assert_true(ms._win.visible and ms._win.current_kind() == "character_finder", "Bare F opens CharacterFinderWindow in Observer Mode")
	assert_true(
		ms._character_finder_win.get_visible_row_count() > 0,
		"CharacterFinderWindow renders living cultivators from live Observer session"
	)

	# 6. Opening GodModeDrawer alongside CharacterFinderWindow on 720p clamps Finder <= 540 px & >= 300 px corridor
	ms._character_finder_win.intervene_requested.emit(sample_pid)
	await get_tree().process_frame
	assert_true(ms._god_drawer.visible and ms._observer_drawer_open, "Intervene opens GodModeDrawer")
	assert_true(ms._character_finder_win.compact, "CharacterFinderWindow clamps to compact mode beside GodModeDrawer on <1600px")
	var win_right_x: float = ms._win.position.x + ms._win.size.x
	var drawer_left_x: float = ms._god_drawer.position.x
	assert_true(ms._win.size.x <= 541.0, "Clamped CharacterFinderWindow width (%.1f px) <= 540 px" % ms._win.size.x)
	assert_true(
		drawer_left_x - win_right_x >= 300.0,
		"Open map corridor between Finder (%.1f) and Drawer (%.1f) is %.1f px >= 300 px" % [win_right_x, drawer_left_x, drawer_left_x - win_right_x]
	)
	var compact_vis_rows: int = ms._character_finder_win.get_viewport_visible_row_count()
	assert_true(
		compact_vis_rows >= 4,
		"720p compact CharacterFinderWindow beside GodModeDrawer shows >= 4 full rows (got %d)" % compact_vis_rows
	)
	var rb_btn_e2e: Button = ms._god_drawer.get_rollback_button()
	assert_true(rb_btn_e2e != null and rb_btn_e2e.visible, "GodModeDrawer displays one-click Rollback button")
	ms._close_god_drawer()

	# 7. Clicking a live_dramas milestone pin opens CharacterWindow -> [Meddle] opens GodModeDrawer
	ms._win.close_panel()
	ms._map.strategic_lens_pin_clicked.emit("live_dramas", sample_place, "milestone", sample_pid, {})
	await get_tree().process_frame
	assert_true(ms._win.visible and ms._win.current_kind() == "character", "Clicking live_dramas milestone pin opens CharacterWindow")
	var char_w: CharacterWindow = ms._win.window("character") as CharacterWindow
	assert_true(char_w != null, "CharacterWindow mounted")
	char_w.meddle_requested.emit(sample_pid)
	await get_tree().process_frame
	assert_true(ms._god_drawer.visible and ms._observer_drawer_open, "CharacterWindow [Meddle] opens GodModeDrawer")
	ms._close_god_drawer()

	# 8. Clicking Z1 Dynamic Era Pill opens WorldLegendsWindow Tab 6 "ledger"
	var era_btn: Button = ms._observer_clock_bar.call(&"get_era_pill_button") as Button
	assert_true(era_btn != null and era_btn.visible, "Z1 Dynamic Era Pill is mounted and visible")
	assert_true(era_btn.size.x <= 141.0, "Z1 Dynamic Era Pill width (%.1f px) <= 140 px at 720p" % era_btn.size.x)
	ms._observer_clock_bar.emit_signal(&"era_pill_pressed")
	await get_tree().process_frame
	assert_true(ms._is_world_legends_open(), "Clicking Era Pill opens WorldLegendsWindow")
	assert_eq(str(ms._world_legends_win.call(&"active_tab")), "ledger", "Era Pill opens WorldLegendsWindow directly on Tab 6 'ledger'")

	_teardown_map_screen(ms)


func test_mortal_mode_hotkeys_ctrl_f_finder_bare_f_refining_shift_0_vs_bare_0_and_zero_worlddb_refs() -> void:
	var s: GameSession = _make_mortal_session(4423)
	var ms: Control = _mount_map_screen(s, Vector2(1280, 720))
	for _i in 3:
		await get_tree().process_frame

	# 1. Mortal Mode starts on terrain ("") with 4 Mortal pinned lenses + [Lenses] button (<= 480 px)
	assert_eq(ms._active_map_mode, "", "Mortal Mode defaults to terrain map mode")
	assert_eq(ms._mode_buttons.size(), 4, "Mortal Z4 mounts exactly 4 pinned lens buttons")
	for lid in _MapLensesPopover.get_pinned_lenses(false):
		var internal_k: String = "" if lid == "terrain" else lid
		assert_true(ms._mode_buttons.has(internal_k), "Mortal Z4 pinned buttons include %s" % lid)
	assert_true(ms._z4.size.x <= 480.5, "Mortal Z4 toolbar width (%.1f px) <= 480 px at 720p" % ms._z4.size.x)

	# 2. Ctrl+F opens CharacterFinderWindow in Mortal Mode
	ms._unhandled_key_input(_key_ev(KEY_F, true, false, false, false))
	await get_tree().process_frame
	assert_true(ms._win.visible and ms._win.current_kind() == "character_finder", "Ctrl+F opens CharacterFinderWindow in Mortal Mode")
	ms._win.close_panel()

	# 3. Bare F in Mortal Mode preserves Artifact Refining full-screen workshop
	ms._unhandled_key_input(_key_ev(KEY_F, false, false, false, false))
	await get_tree().process_frame
	assert_true(ms._full.visible and ms._full.current() != null and ms._full.current().kind() == "refining", "Bare F in Mortal Mode opens Artifact Refining")
	ms._close_full()

	# 4. Shift+0 switches to qi_danger lens while bare 0 keeps zoom_fit without changing lens
	ms._unhandled_key_input(_key_ev(KEY_0, false, false, false, true))
	assert_eq(ms._active_map_mode, "qi_danger", "Shift+0 switches map lens to qi_danger across all modes")
	ms._unhandled_key_input(_key_ev(KEY_0, false, false, false, false))
	assert_eq(ms._active_map_mode, "qi_danger", "Bare 0 zoom-fit does not hijack active strategic lens")

	# 5. ADR-0006 strict zero "WorldDB" code references across all Wave 4A/4B UI files
	for rel_p in [
		"res://src/ui/greybox/map_screen.gd",
		"res://src/ui/greybox/map_window_router.gd",
		"res://src/ui/windows/window_host.gd",
		"res://src/ui/windows/character_finder_window.gd",
		"res://src/ui/windows/world_legends_window.gd",
		"res://src/ui/windows/character_window.gd",
		"res://src/ui/hud/observer_clock_bar.gd",
		"res://src/ui/hud/map_lenses_popover.gd",
		"res://src/ui/map/map_view.gd",
	]:
		var src: String = FileAccess.get_file_as_string(rel_p)
		for raw_line in src.split("\n"):
			var trimmed: String = raw_line.strip_edges()
			if trimmed.begins_with("#"):
				continue
			var code_part: String = raw_line.split("#")[0]
			assert_false(code_part.contains("WorldDB"), "ADR-0006: zero WorldDB code refs in %s" % rel_p)

	_teardown_map_screen(ms)


func test_p0_1_province_mode_busy_queue_defers_reads_and_flushes_on_idle() -> void:
	var s: GameSession = _make_observer_session(4429)
	var ms: Control = _mount_map_screen(s, Vector2(1280, 720))
	for _i in 3:
		await get_tree().process_frame

	assert_eq(ms._active_map_mode, "sect_realms", "starts on sect_realms")
	assert_eq(ms._pending_province_mode, "", "pending queue starts empty")

	# Simulate background worker tick in flight (`_is_any_job_busy() == true`).
	ms.turn.resolving = true
	assert_true(ms._is_any_job_busy(), "turn.resolving marks host busy")

	# Pressing Shift+3 while busy queues titans_relics without touching GameQuery.
	ms._unhandled_key_input(_key_ev(KEY_3, false, false, false, true))
	assert_eq(ms._active_map_mode, "sect_realms", "Shift+3 while busy does not mutate active mode mid-tick")
	assert_eq(ms._pending_province_mode, "titans_relics", "Shift+3 while busy queues titans_relics")

	# Subsequent direct _set_province_mode while busy overwrites pending queue cleanly without reading WorldDB.
	ms._set_province_mode("legacy_ruins", true)
	assert_eq(ms._active_map_mode, "sect_realms", "direct _set_province_mode while busy does not tear WorldDB")
	assert_eq(ms._pending_province_mode, "legacy_ruins", "latest busy lens selection queued cleanly")

	# Completing the worker tick flushes the queued mode immediately.
	ms.turn.resolving = false
	ms._sync_observer_busy_targets(false)
	assert_eq(ms._pending_province_mode, "", "pending queue cleared after flush")
	assert_eq(ms._active_map_mode, "legacy_ruins", "queued legacy_ruins applied immediately on idle")
	assert_eq(ms._map.get_active_strategic_lens(), "legacy_ruins", "MapView updated to flushed legacy_ruins")

	# Queueing terrain (Shift+4 -> internal "") while busy also flushes cleanly back to terrain.
	ms.turn.resolving = true
	ms._unhandled_key_input(_key_ev(KEY_4, false, false, false, true))
	assert_eq(ms._pending_province_mode, "terrain", "Shift+4 while busy queues terrain")
	assert_eq(ms._active_map_mode, "legacy_ruins", "terrain switch deferred while busy")
	ms.turn.resolving = false
	ms._sync_observer_busy_targets(false)
	assert_eq(ms._pending_province_mode, "", "terrain pending queue cleared")
	assert_eq(ms._active_map_mode, "", "flushed terrain sets internal mode to empty string")
	assert_eq(ms._map.get_active_strategic_lens(), "terrain", "MapView reset to terrain on flush")

	_teardown_map_screen(ms)
