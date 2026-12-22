extends SceneTree
## Run-and-observe evidence for the UI motion changes (production/qa/reports/ui-motion-review-2026-12-19.md).
## Real map screen, real observer world (seed 11), live Vulkan window. Captures timed frames of:
##   1. the Watchlist popover opening (fade + grow from its trigger corner, 0.15 s),
##   2. a window closing and re-opening 40 ms into its exit fade (resume, no blink),
##   3. a pointer press on a HUD button (0.97 press scale), and its release.
## Frames go to production/qa/evidence/ui-motion-implementation-2026-12-19/raw/ with the ms since the trigger in the
## name; tools/qa/ui_motion_contact_sheet.py turns them into labelled contact sheets.
##
## Usage:
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1920x1080 --path . -s res://tools/qa/capture_ui_motion_evidence.gd

const OUT_DIR := "res://production/qa/evidence/ui-motion-implementation-2026-12-19/raw"
const MAP_SCENE_PATH := "res://src/ui/greybox/map_screen.tscn"
const TMP_JOURNAL_FILE := "user://qa_ui_motion_journal_tmp.json"
const WINDOW_KINDS := ["news", "rankings", "economy", "sects", "places", "codex"]


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _suppress_tooltips(ms: Control) -> void:
	if ms != null and ms._tips != null:
		ms._tips.close_all()
		ms._tips.set_process(false)
		ms._tips.visible = false


## Grabs [param count] consecutive rendered frames, naming each with the ms since [param t0].
func _burst(tag: String, t0: int, count: int) -> void:
	var shots: Array = []
	for _i in count:
		await RenderingServer.frame_post_draw
		shots.append([Time.get_ticks_msec() - t0, root.get_viewport().get_texture().get_image()])
	for s in shots:
		_save(tag, int(s[0]), s[1] as Image)


func _save(tag: String, ms_since: int, img: Image) -> void:
	var abs_out: String = ProjectSettings.globalize_path(OUT_DIR.path_join("%s_%04dms.png" % [tag, maxi(0, ms_since)]))
	DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
	var err: Error = img.save_png(abs_out)
	print("MOTION_QA_SHOT %s %d ms -> %s (err=%d)" % [tag, ms_since, abs_out, int(err)])


func _run() -> void:
	var gd: GameData = GameData.load_from("res://assets/data")
	if gd == null or gd.registry == null or not gd.registry.errors.is_empty():
		printerr("MOTION_QA_ERR GameData load errors")
		quit(1)
		return
	gd.freeze()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var session := GameSession.new(gd, llm)
	var boot_r: Dictionary = session.new_game(11, {"start_mode": "observer"}, null, "observer")
	if not bool(boot_r.get("ok", false)):
		printerr("MOTION_QA_ERR failed to boot observer session: %s" % str(boot_r))
		session.shutdown()
		quit(1)
		return
	var grid: ContinentGrid = ContinentGrid.from_continent(gd)
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var ms: Control = scene.instantiate() as Control
	ms._args = PackedStringArray(["--windowed-run", "--locale=en", "--observer-journal-file=" + TMP_JOURNAL_FILE])
	ms.gd = gd
	ms.session = session
	ms.open_title_on_boot = false
	ms.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.size = Vector2i(1920, 1080)
	root.add_child(ms)
	await _frames(4)
	if grid != null and grid.errors.is_empty():
		ms._continent_grid = grid
		ms._update_map_safe_margins()
		ms._map.setup(grid, ms._greybox(), float(ms._bubble_cfg().get("region_zoom", 4.0)))
	ms._map.zoom_fit()
	ms._refresh()
	ms._sync_observer_chrome()
	ms._layout_observer_hud()
	ms._layout_bottom_toolbar()
	await _frames(20)
	_suppress_tooltips(ms)
	print("MOTION_QA_STATE reduced_motion=%s press_feedback=%s" % [
		str(ms._is_reduced_motion_now()), str(ms.get_node_or_null(^"ButtonPressFeedback") != null)
	])

	# 1. Watchlist popover: pointer-style open (animate = true).
	var t0: int = Time.get_ticks_msec()
	ms._toggle_observer_watchlist(true)
	await _burst("01-popover-open", t0, 14)
	await _frames(10)
	_save("01-popover-open", Time.get_ticks_msec() - t0, root.get_viewport().get_texture().get_image())
	ms._toggle_observer_watchlist(false)
	await _frames(10)

	# 2. Window close, then re-open 40 ms into the 0.10 s exit fade.
	var kind: String = ""
	for k in WINDOW_KINDS:
		if ms._win != null and ms._win.has_kind(k) and ms._win.open(k):
			kind = k
			break
	print("MOTION_QA_WINDOW kind=%s" % kind)
	if kind != "":
		await _frames(30)
		t0 = Time.get_ticks_msec()
		ms._win.close_panel()
		while Time.get_ticks_msec() - t0 < 40:
			await process_frame
		var alpha_at_reopen: float = ms._win.modulate.a
		ms._win.open(kind)
		print("MOTION_QA_REOPEN alpha_at_reopen=%.3f alpha_after_open=%.3f" % [alpha_at_reopen, ms._win.modulate.a])
		await _burst("02-window-reopen", t0, 12)
		ms._win.close_panel()
		await _frames(20)

	# 3. Pointer press on the menu button, held, then released off the button (no click).
	var btn: Control = ms._menu_button as Control
	if btn != null and btn.is_visible_in_tree():
		var c: Vector2 = btn.get_global_rect().get_center()
		var vp: Viewport = root.get_viewport()
		vp.warp_mouse(c)
		await _frames(3)
		_suppress_tooltips(ms)
		await RenderingServer.frame_post_draw
		_save("03-button-press", 0, vp.get_texture().get_image())
		var down := InputEventMouseButton.new()
		down.button_index = MOUSE_BUTTON_LEFT
		down.pressed = true
		down.position = c
		down.global_position = c
		t0 = Time.get_ticks_msec()
		Input.parse_input_event(down)
		await _burst("03-button-press", t0, 10)
		print("MOTION_QA_PRESS scale=%s rect=%s" % [str(btn.offset_transform_scale), str(btn.get_global_rect())])
		var away: Vector2 = c + Vector2(0, 300)
		vp.warp_mouse(away)
		var up := InputEventMouseButton.new()
		up.button_index = MOUSE_BUTTON_LEFT
		up.pressed = false
		up.position = away
		up.global_position = away
		t0 = Time.get_ticks_msec()
		Input.parse_input_event(up)
		await _burst("04-button-release", t0, 14)
	else:
		print("MOTION_QA_PRESS menu button not visible")

	session.shutdown()
	quit(0)
