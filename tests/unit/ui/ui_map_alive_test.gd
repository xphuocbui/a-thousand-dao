extends DaoTestSuite
## The map's alive layer (design/ux/hud.md Map zoom, Alive layer; user 2026-11-23: "animated water, cloud shadows,
## seasonal snow, chimney smoke") and the border line patterns (user 2026-11-23: "double border for country borders,
## dash for regions, dash + dot for provinces, one thickness"). The clock is driven through _process with a fixed step.

const _BackgroundCall := preload("res://src/ui/turn/background_call.gd")

const DT := 1.0 / 60.0

var _saved_audio: Dictionary = {}


func before_test() -> void:
	super()
	_saved_audio.clear()
	for bus_name in AudioBusController.BUS_NAMES:
		var idx: int = AudioServer.get_bus_index(StringName(bus_name))
		if idx >= 0:
			_saved_audio[bus_name] = {
				"db": AudioServer.get_bus_volume_db(idx),
				"mute": AudioServer.is_bus_mute(idx),
			}


func after_test() -> void:
	for bus_name in _saved_audio:
		var idx: int = AudioServer.get_bus_index(StringName(bus_name))
		if idx >= 0:
			var st: Dictionary = _saved_audio[bus_name] as Dictionary
			AudioServer.set_bus_volume_db(idx, float(st["db"]))
			AudioServer.set_bus_mute(idx, bool(st["mute"]))
	_saved_audio.clear()
	super()


func _make_map_view(reduced: bool = false, with_alive: bool = false, with_terrain: bool = false) -> MapView:
	var gd := game_data()
	var cfg: Dictionary = gd.file("ui_hud").get("greybox", {}).duplicate(true)
	cfg["far_layer"] = ""
	cfg["near_layer"] = ""
	cfg["place_sprites"] = ""
	cfg["near_hi"] = ""
	if not with_terrain:
		cfg["terrain_shader"] = {}
	if not with_alive:
		cfg["alive"] = {}
	var v := MapView.new()
	v.size = Vector2(1920, 1080)
	v.set_accessibility(reduced, false)
	v.setup(ContinentGrid.from_continent(gd), cfg, 4.0)
	auto_free(v)
	return v


func _layer(cfg: Dictionary) -> AliveLayer:
	var a := AliveLayer.new()
	a.setup(cfg, null)
	auto_free(a)
	return a


func test_the_clock_runs_when_enabled_and_motion_is_allowed() -> void:
	# Arrange
	var a := _layer({"enabled": true})
	# Act
	for i in 60:
		a._process(DT)
	# Assert
	assert_true(a.is_running(), "enabled and not reduced: running")
	assert_near(a.clock(), 1.0, 0.001, "60 frames of 1/60 s make one second")


func test_reduced_motion_stops_the_clock_at_zero_and_hides_the_smoke() -> void:
	# Arrange
	var a := _layer({"enabled": true})
	for i in 30:
		a._process(DT)
	# Act
	a.set_reduced_motion(true)
	# Assert
	assert_false(a.is_running(), "reduced motion: nothing moves")
	assert_near(a.clock(), 0.0, 0.0001, "the clock is held at zero (the shader's water and clouds stand still)")
	assert_false(a.is_processing(), "no per-frame work while still")


func test_a_disabled_layer_never_runs() -> void:
	var a := _layer({"enabled": false})
	assert_false(a.is_running(), "greybox.alive.enabled false: off")


func test_smoke_kinds_and_zoom_come_from_the_config() -> void:
	var a := _layer({"enabled": true, "smoke": {"kinds": ["city"], "from_px": 20.0}})
	assert_eq(a.smoke_kinds(), ["city"], "kinds from greybox.alive.smoke.kinds")
	assert_near(a.smoke_from_px(), 20.0, 0.0001, "from_px from the config")


func test_the_shipped_config_shifts_winter_colder_than_summer() -> void:
	var alive: Dictionary = game_data().file("ui_hud").get("greybox", {}).get("alive", {})
	var sh: Array = alive.get("season_temp_shift", [])
	assert_eq(sh.size(), 4, "one shift per season (Xuan, Ha, Thu, Dong)")
	assert_true(float(sh[3]) < float(sh[0]) and float(sh[0]) < float(sh[1]), "winter colder than spring, spring than summer")


func test_a_dash_pattern_draws_only_its_on_lengths() -> void:
	# Arrange: a straight 100 px line, dashes of 9 on / 5 off
	var segs := PackedVector2Array()
	# Act
	MapView._pattern_segments(PackedVector2Array([Vector2(0, 0), Vector2(100, 0)]), [9.0, 5.0], segs)
	# Assert: 100 = 7 x 14 + 2, so 7 full dashes and a 2 px start of the eighth
	var on: float = 0.0
	for i in range(0, segs.size(), 2):
		on += segs[i].distance_to(segs[i + 1])
	assert_eq(segs.size() / 2, 8, "eight dashes on a 100 px line")
	assert_near(on, 7 * 9.0 + 2.0, 0.001, "only the on lengths are drawn")


func test_the_dash_pattern_carries_across_a_corner() -> void:
	# a 6 px leg then a 6 px leg: the 9 px dash runs 6 + 3 across the corner, not restarting at it
	var segs := PackedVector2Array()
	MapView._pattern_segments(PackedVector2Array([Vector2(0, 0), Vector2(6, 0), Vector2(6, 6)]), [9.0, 5.0], segs)
	var first_leg_on: float = segs[0].distance_to(segs[1])
	var second_on: float = segs[2].distance_to(segs[3])
	assert_near(first_leg_on, 6.0, 0.001, "the dash fills the first leg")
	assert_near(second_on, 3.0, 0.001, "and its last 3 px continue round the corner")


func test_a_double_border_is_two_strokes_the_gap_apart() -> void:
	var line := PackedVector2Array([Vector2(0, 0), Vector2(50, 0), Vector2(100, 0)])
	var a: PackedVector2Array = MapView._offset_line(line, 1.5)
	var b: PackedVector2Array = MapView._offset_line(line, -1.5)
	for i in line.size():
		assert_near(a[i].distance_to(b[i]), 3.0, 0.001, "the two strokes stay 3 px apart at point %d" % i)


func test_map_view_syncs_terrain_and_alive_smoke_in_relayout_before_draw() -> void:
	var v := _make_map_view(false, true, true)
	var dummy_img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	var dummy_tex := ImageTexture.create_from_image(dummy_img)
	v._near = dummy_tex
	v._symbols["city"] = dummy_tex
	v._symbol_px["city"] = 32.0
	v.set_state([
		{"id": "p_city", "name": "Thanh Hà Thành", "tile": Vector2i(270, 180), "kind": "city", "rec": {}},
	], Vector2i(270, 180), "p_city", "")
	# Focus and glide onto the city marker above smoke_from_px() (14 px/tile) and wait for fade w >= 0.5 without calling _draw()
	assert_true(v.jump_to_place("p_city", 16.0), "jump_to_place focuses on p_city")
	for _i in 45:
		v._process(DT)
	assert_true(v.near_weight() >= 0.5, "near_weight reaches >= 0.5 after glide")
	if v.terrain_active() and v._terrain.is_painted():
		assert_true(v._terrain._layers.size() >= 1, "TerrainView painted layers synced ahead of _draw()")
	if v.alive_layer() != null and v.alive_layer().is_running():
		assert_true(v.tile_scale() >= v.alive_layer().smoke_from_px(), "zoom reaches >= smoke_from_px()")
		assert_true(v.alive_layer().smoke_count() >= 1, "AliveLayer smoke sources synced ahead of _draw()")


func test_map_view_gamepad_trigger_zoom_depends_on_delta_not_event_count() -> void:
	# Case A: 1 trigger press event over 30 frames at 60 Hz (total 0.5 s)
	var v_low := _make_map_view(false)
	var z0_low: float = v_low.tile_scale()
	var ev_in := InputEventJoypadMotion.new()
	ev_in.axis = JOY_AXIS_TRIGGER_RIGHT
	ev_in.axis_value = 0.9
	v_low._gui_input(ev_in)
	for _i in 30:
		v_low._process(DT)

	# Case B: 100 repeated trigger events at 200 Hz over the same 0.5 s total delta
	var v_high := _make_map_view(false)
	var z0_high: float = v_high.tile_scale()
	for _i in 100:
		v_high._gui_input(ev_in)
		v_high._process(0.5 / 100.0)

	assert_true(v_low.tile_scale() > z0_low * 1.1, "right trigger zooms in over 0.5 s")
	assert_near(v_low.tile_scale(), v_high.tile_scale(), v_low.tile_scale() * 0.08,
		"trigger zoom speed matches across 1 event vs 100 events for fixed 0.5 s delta (%.3f vs %.3f)" % [v_low.tile_scale(), v_high.tile_scale()])

	# Release right trigger cleanly stops acceleration
	var ev_in_rel := InputEventJoypadMotion.new()
	ev_in_rel.axis = JOY_AXIS_TRIGGER_RIGHT
	ev_in_rel.axis_value = 0.0
	v_low._gui_input(ev_in_rel)
	assert_near(v_low._joy_zoom_in, 0.0, 0.0001, "trigger release clears _joy_zoom_in")

	# Below deadzone (0.5 <= 0.6) should not zoom
	var v_dead := _make_map_view(false)
	var z0_dead: float = v_dead.tile_scale()
	var ev_dead := InputEventJoypadMotion.new()
	ev_dead.axis = JOY_AXIS_TRIGGER_RIGHT
	ev_dead.axis_value = 0.5
	v_dead._gui_input(ev_dead)
	for _i in 20:
		v_dead._process(DT)
	assert_near(v_dead.tile_scale(), z0_dead, 0.001, "trigger below 0.6 deadzone does not zoom")

	# Reduced motion: 1 event vs 60 events over 0.5 s match closely and zoom out restores
	var v_rm1 := _make_map_view(true)
	var v_rm2 := _make_map_view(true)
	v_rm1._gui_input(ev_in)
	for _i in 30:
		v_rm1._process(DT)
	for _i in 60:
		v_rm2._gui_input(ev_in)
		v_rm2._process(0.5 / 60.0)
	assert_near(v_rm1.tile_scale(), v_rm2.tile_scale(), 0.01, "reduced-motion trigger zoom is delta-scaled")

	v_rm1._gui_input(ev_in_rel)
	var ev_out := InputEventJoypadMotion.new()
	ev_out.axis = JOY_AXIS_TRIGGER_LEFT
	ev_out.axis_value = 0.95
	v_rm1._gui_input(ev_out)
	for _i in 30:
		v_rm1._process(DT)
	assert_near(v_rm1.tile_scale(), z0_low, 0.05, "left trigger zooms back out cleanly")


func test_map_view_load_alive_honors_reduced_motion_and_caches_name_layouts() -> void:
	var gd := game_data()
	var alive_cfg: Dictionary = gd.file("ui_hud").get("greybox", {}).get("alive", {}).duplicate(true)
	alive_cfg["enabled"] = true
	var v := _make_map_view(true, false, false)
	v._load_alive(alive_cfg)
	assert_true(v.alive_layer() != null, "AliveLayer instantiated")
	assert_false(v.alive_layer().is_running(), "_load_alive respects reduced motion immediately")

	var cont: Dictionary = gd.file("world_continent")
	var regions: Array = []
	for r in Array(cont.get("regions", [])):
		regions.append({
			"name": str(r.get("name", "")),
			"centre": r.get("centre_tile", [0, 0]),
			"grid_id": int(r.get("id", 0)),
			"holder_key": str(r.get("holder", "")),
			"holder_name": str(r.get("holder", "")),
		})
	var heading_path: String = str(gd.file("ui_hud").get("theme", {}).get("fonts", {}).get("heading", ""))
	var heading_font: Font = load(heading_path) as Font if heading_path != "" and ResourceLoader.exists(heading_path) else null
	v.set_regions(regions, heading_font)
	v.zoom_fit()

	var rb0: int = v.name_layout_rebuild_count()
	var fm0: int = v.font_measure_call_count()
	var first_plan: Array = v.realm_name_layout(heading_font)
	var rb1: int = v.name_layout_rebuild_count()
	var fm1: int = v.font_measure_call_count()
	assert_eq(rb1, rb0 + 1, "first realm_name_layout builds once")
	assert_true(fm1 > fm0, "first realm_name_layout measures font strings")
	assert_true(first_plan.size() == 7, "all 7 realm labels planned")

	# Repeat stationary calls hit cache with zero rebuilds and zero font measurements
	for _i in 5:
		var repeat_plan: Array = v.realm_name_layout(heading_font)
		assert_eq(repeat_plan.size(), 7)
	assert_eq(v.name_layout_rebuild_count(), rb1, "repeat stationary calls hit realm layout cache")
	assert_eq(v.font_measure_call_count(), fm1, "repeat stationary calls perform zero get_string_size calls")

	# Panning re-uses pre-measured font widths (zero new font measurements for identical texts/sizes)
	v._center += Vector2(4.0, 0.0)
	v._clamp_center()
	v._relayout()
	var _pan_plan: Array = v.realm_name_layout(heading_font)
	assert_eq(v.font_measure_call_count(), fm1, "pan frame reuses cached string measurements")

	# refresh_locale() invalidates cached layouts cleanly
	v.refresh_locale()
	var _loc_plan: Array = v.realm_name_layout(heading_font)
	assert_true(v.name_layout_rebuild_count() > rb1, "refresh_locale invalidates and rebuilds layout cache")


func test_map_view_realm_and_province_name_layouts_use_injected_loc_active_locale() -> void:
	var gd := game_data()
	var loc_inst: Loc = TestFixtures.test_loc("en", gd)

	var svp: SubViewport = auto_free(SubViewport.new())
	svp.size = Vector2i(1920, 1080)
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(svp)

	var cfg: Dictionary = gd.file("ui_hud").get("greybox", {}).duplicate(true)
	cfg["far_layer"] = ""
	cfg["near_layer"] = ""
	cfg["place_sprites"] = ""
	cfg["near_hi"] = ""
	cfg["terrain_shader"] = {}
	cfg["alive"] = {}

	var v := MapView.new()
	v.size = Vector2(1920, 1080)
	v.loc = loc_inst
	v.set_accessibility(true, false)
	v.setup(ContinentGrid.from_continent(gd), cfg, 4.0)
	svp.add_child(v)

	var cont: Dictionary = gd.file("world_continent")
	var regions: Array = []
	for r in Array(cont.get("regions", [])):
		regions.append({
			"name": str(r.get("name", "")),
			"centre": r.get("centre_tile", [0, 0]),
			"grid_id": int(r.get("id", 0)),
			"holder_key": str(r.get("holder", "")),
			"holder_name": str(r.get("holder", "")),
		})
	var heading_path: String = str(gd.file("ui_hud").get("theme", {}).get("fonts", {}).get("heading", ""))
	var heading_font: Font = load(heading_path) as Font if heading_path != "" and ResourceLoader.exists(heading_path) else null
	v.set_regions(regions, heading_font)
	v.zoom_fit()

	# Realm name layout executes _loc().active_locale() without crashing and reflects active_locale() in cache key
	var rb_en: int = v.name_layout_rebuild_count()
	var plan_en: Array = v.realm_name_layout(heading_font)
	assert_eq(plan_en.size(), 7, "all 7 realm labels planned with injected Loc (en)")
	assert_eq(v.name_layout_rebuild_count(), rb_en + 1, "realm layout builds once for en locale")
	assert_true(v._realm_layout_cache_key.contains("|en|"), "realm layout cache key records _loc().active_locale() == en")

	loc_inst.set_locale("vi")
	var plan_vi: Array = v.realm_name_layout(heading_font)
	assert_eq(plan_vi.size(), 7, "all 7 realm labels planned with injected Loc (vi)")
	assert_eq(v.name_layout_rebuild_count(), rb_en + 2, "changing Loc.active_locale() invalidates realm layout cache")
	assert_true(v._realm_layout_cache_key.contains("|vi|"), "realm layout cache key updates to _loc().active_locale() == vi")

	# Zoom to province-name band and render via SubViewport so _draw_province_names() executes _loc().active_locale()
	if v._prov_names.is_empty():
		v._prov_names = [{"name": "Thanh Hà", "upper": "THANH HÀ", "at": Vector2(270.5, 180.5), "kind": "city"}]
	v.set_region_zoom(true, Vector2(270, 180))
	v.set_borders(true)
	var prov_rb0: int = v.province_name_layout_rebuild_count()
	v.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(v.province_name_layout_rebuild_count() > prov_rb0, "_draw_province_names() builds province name layout with injected Loc")
	assert_true(v._prov_name_layout_cache_key.contains("|vi|"), "province name layout cache key records _loc().active_locale() == vi")

	loc_inst.set_locale("en")
	var prov_rb1: int = v.province_name_layout_rebuild_count()
	v.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(v.province_name_layout_rebuild_count() > prov_rb1, "changing Loc.active_locale() rebuilds province name layout")
	assert_true(v._prov_name_layout_cache_key.contains("|en|"), "province name layout cache key updates to _loc().active_locale() == en")


func test_background_call_start_error_result_release_and_predelete_join() -> void:
	# 1. Thread.start() failure does not leave is_running() stuck true
	var bg_fail := _BackgroundCall.new()
	bg_fail._thread_starter = func(_t: Thread, _cb: Callable) -> Error: return ERR_CANT_CREATE
	var ok_fail: bool = bg_fail.start(func() -> int: return 123)
	assert_false(ok_fail, "start() returns false when Thread.start fails")
	assert_false(bg_fail.is_running(), "is_running() is false after start() failure")
	assert_false(bg_fail.is_done(), "is_done() is false after start() failure")

	# 2. finish() returns result and clears _result = null
	var bg_ok := _BackgroundCall.new()
	assert_true(bg_ok.start(func() -> Dictionary: return {"payload": "secret_data", "n": 42}), "worker starts cleanly")
	while not bg_ok.is_done():
		OS.delay_msec(2)
	var out: Variant = bg_ok.finish()
	assert_true(out is Dictionary and int((out as Dictionary)["n"]) == 42, "finish() returns worker payload")
	assert_eq(bg_ok._result, null, "finish() clears _result to null after capture")
	assert_false(bg_ok.is_running(), "is_running() is false after finish()")
	assert_false(bg_ok.is_done(), "is_done() is false after finish()")

	# 3. Dropping BackgroundCall on PREDELETE while worker runs joins cleanly without crash or leak
	var done_flag: Array[bool] = [false]
	var bg_drop: BackgroundCall = _BackgroundCall.new()
	assert_true(bg_drop.start(func() -> bool:
		OS.delay_msec(25)
		done_flag[0] = true
		return true
	), "drop-test worker started")
	bg_drop = null   # triggers RefCounted unref -> NOTIFICATION_PREDELETE inline wait_to_finish()
	assert_true(done_flag[0], "NOTIFICATION_PREDELETE joined active worker thread before destruction")


func test_audio_bus_controller_unmutes_above_zero_and_preserves_explicit_master_mute() -> void:
	var ctrl := AudioBusController.new()
	var music_idx: int = AudioServer.get_bus_index(&"Music")
	var master_idx: int = AudioServer.get_bus_index(&"Master")
	assert_true(music_idx >= 0 and master_idx >= 0, "Music and Master buses exist")

	ctrl.set_bus_volume_pct("Music", 0.0)
	assert_true(AudioServer.is_bus_mute(music_idx), "Music bus muted at 0%")
	ctrl.set_bus_volume_pct("Music", 60.0)
	assert_false(AudioServer.is_bus_mute(music_idx), "Music bus unmuted when raised above 0%")

	# Master: unmuted by default -> 0% mutes, >0% unmutes
	ctrl.set_master_mute(false)
	ctrl.set_bus_volume_pct("Master", 0.0)
	assert_true(AudioServer.is_bus_mute(master_idx), "Master muted at 0%")
	ctrl.set_bus_volume_pct("Master", 60.0)
	assert_false(AudioServer.is_bus_mute(master_idx), "Master unmuted when raised to 60%")

	# Explicit Master mute stays muted even when Master volume slider moves
	ctrl.set_master_mute(true)
	ctrl.set_bus_volume_pct("Master", 75.0)
	assert_true(AudioServer.is_bus_mute(master_idx), "explicit Master mute preserved at 75% volume")


func test_music_director_preserves_current_track_when_stream_is_null() -> void:
	var gd := game_data()
	var cfg: Dictionary = gd.file("audio_config")
	var wav := AudioStreamWAV.new()
	var streams_by_file: Dictionary = {
		"res://assets/audio/music/map_peace/valid_peace.ogg": wav,
	}
	var fake_files := {
		"res://assets/audio/music/map_peace": ["valid_peace.ogg"],
		"res://assets/audio/music/war": ["missing_war.ogg"],
	}
	var cat := AudioCatalog.new(
		cfg,
		"",
		func(dir: String) -> Array: return Array(fake_files.get(dir, [])),
		func(_dir: String) -> Array: return [],
		func(path: String) -> AudioStream: return streams_by_file.get(path, null) as AudioStream
	)

	var dir_node: MusicDirector = auto_free(MusicDirector.new())
	dir_node.setup(cat, cfg.get("music", {}) as Dictionary)

	var started_ok: bool = dir_node._start_next_track("map_peace", "")
	assert_true(started_ok, "valid stream starts cleanly")
	var initial_id: String = str(dir_node.current_track().get("id", ""))
	assert_true(initial_id != "", "current_track populated when stream is valid")

	var missing_ok: bool = dir_node._start_next_track("war", "")
	assert_false(missing_ok, "missing stream returns false")
	assert_eq(str(dir_node.current_track().get("id", "")), initial_id,
		"current_track remains unchanged when load_stream returns null")
