extends DaoTestSuite
## Unit tests for Story 008: Map Terrain Shader, TerrainView, MapView, BackgroundCall,
## AudioBusController, and MusicDirector remediation fixes.

const _BackgroundCall := preload("res://src/ui/turn/background_call.gd")
const _TerrainShader := preload("res://src/ui/map/canvas_map_terrain.gdshader")

const DT_60 := 1.0 / 60.0

var _tmp_dirs: Array[String] = []
var _seq: int = 0
var _saved_audio: Dictionary = {}


func before_test() -> void:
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
	for dir_path in _tmp_dirs:
		_rm_tree(dir_path)
	_tmp_dirs.clear()


func _make_tmp_dir(tag: String) -> String:
	_seq += 1
	var rel: String = "user://test_story008_%d_%d_%d_%s" % [OS.get_process_id(), get_instance_id(), _seq, tag]
	var abs_p: String = ProjectSettings.globalize_path(rel)
	DirAccess.make_dir_recursive_absolute(abs_p)
	_tmp_dirs.append(abs_p)
	return rel


static func _rm_tree(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	for sub in DirAccess.get_directories_at(dir_path):
		_rm_tree(dir_path.path_join(sub))
	for fname in DirAccess.get_files_at(dir_path):
		DirAccess.remove_absolute(dir_path.path_join(fname))
	DirAccess.remove_absolute(dir_path)


static func _write_text(path: String, text: String) -> void:
	var abs_p: String = ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(abs_p.get_base_dir())
	var f := FileAccess.open(abs_p, FileAccess.WRITE)
	assert(f != null, "failed to write text: " + abs_p)
	f.store_string(text)
	f.close()


static func _write_bytes(path: String, bytes: PackedByteArray) -> void:
	var abs_p: String = ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(abs_p.get_base_dir())
	var f := FileAccess.open(abs_p, FileAccess.WRITE)
	assert(f != null, "failed to write bytes: " + abs_p)
	f.store_buffer(bytes)
	f.close()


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


# --- AC-1: Terrain Shader Precision Guards, HDR Clamp & Dead Uniform Removal ---

func test_terrain_shader_removes_dead_uniforms_and_guards_branches_and_hdr() -> void:
	assert_true(_TerrainShader != null, "terrain shader resource loads")
	var code: String = _TerrainShader.code
	assert_false(code.contains("rect_size"), "dead uniform rect_size removed")
	assert_false(code.contains("relief_scale"), "dead uniform relief_scale removed")
	assert_false(code.contains("light_dir"), "dead uniform light_dir removed")
	assert_true(code.contains("if (!painted_land)"), "procedural land fetches gated by !painted_land")
	assert_true(code.contains("if (water_cov > 0.001)"), "water shading gated by water coverage")
	assert_true(code.contains("if (water_motion > 0.0)"), "second animated water fetch gated by water_motion > 0.0")
	assert_true(code.contains("pow(max("), "pow() base clamped away from zero")
	assert_true(code.contains("max(px_per_tile, 1e-4)"), "px_per_tile division guarded")
	assert_true(code.contains("max(fine, vec2(1e-4))"), "fine division guarded")
	assert_true(code.contains("max(tex_tiles, 1e-4)"), "tex_tiles division guarded")
	assert_true(code.contains("max(grid, vec2(1e-4))"), "grid division guarded")
	assert_true(code.contains("clamp(inside ? col : deep_col, vec3(0.0), vec3(1.0))"), "Forward+ HDR output clamped to [0, 1]")


# --- AC-2: TerrainView Control Migration, Defensive Guards & Decorrelated Noise ---

func test_terrain_view_extends_control_and_decorrelates_noise_channels() -> void:
	var tv: TerrainView = auto_free(TerrainView.new())
	assert_true(tv is Control, "TerrainView extends Control")
	var ctrl: Control = tv
	assert_false(ctrl is ColorRect, "TerrainView no longer extends ColorRect")
	assert_false(tv.is_class("ColorRect"), "TerrainView is_class ColorRect is false")

	var noise_tex: ImageTexture = TerrainView._decorrelated_noise_texture()
	assert_true(noise_tex != null, "decorrelated noise texture builds synchronously")
	var img: Image = noise_tex.get_image()
	assert_true(img != null and not img.is_empty(), "noise texture has readable image")
	assert_eq(img.get_format(), Image.FORMAT_RGB8, "noise texture has 3 independent RGB8 channels")
	var diff_rg: int = 0
	var diff_gb: int = 0
	for y in range(0, img.get_height(), 16):
		for x in range(0, img.get_width(), 16):
			var c: Color = img.get_pixel(x, y)
			if absf(c.r - c.g) > 0.02:
				diff_rg += 1
			if absf(c.g - c.b) > 0.02:
				diff_gb += 1
	assert_true(diff_rg > 50 and diff_gb > 50, "RGB noise channels are decorrelated across pixels (rg=%d, gb=%d)" % [diff_rg, diff_gb])


func test_terrain_view_rejects_malformed_json_missing_and_truncated_raw_files() -> void:
	var tv: TerrainView = auto_free(TerrainView.new())
	assert_false(tv.load_data("user://nonexistent_terrain_dir_story008"), "missing terrain directory fails cleanly")
	assert_false(tv.is_ready(), "is_ready stays false on missing directory")

	# Direct _raw() guards: missing file, truncated file, invalid dims
	var tmp_dir: String = _make_tmp_dir("raw_guards")
	var missing_tex: ImageTexture = TerrainView._raw(tmp_dir + "/missing.bin", 4, 4, Image.FORMAT_R8)
	assert_true(missing_tex == null, "_raw returns null for missing file")

	var trunc_path: String = tmp_dir + "/truncated.bin"
	_write_bytes(trunc_path, PackedByteArray([1, 2, 3]))
	assert_true(TerrainView._raw(trunc_path, 4, 4, Image.FORMAT_R8) == null, "_raw rejects truncated R8 file")
	assert_true(TerrainView._raw(trunc_path, 4, 4, Image.FORMAT_RF) == null, "_raw rejects truncated RF file")
	assert_true(TerrainView._raw(trunc_path, 0, 4, Image.FORMAT_R8) == null, "_raw rejects zero width")

	# Corrupt JSON, non-Dictionary JSON, and zero dimensions fail cleanly
	var bad_json_dir: String = _make_tmp_dir("bad_json")
	_write_text(bad_json_dir + "/meta.json", "{corrupt json")
	assert_true(TerrainView._parse_meta(bad_json_dir + "/meta.json").is_empty(), "corrupt meta.json returns empty dict without crashing")
	assert_false(tv.load_data(bad_json_dir), "load_data rejects corrupt meta directory")

	_write_text(bad_json_dir + "/meta.json", "[1, 2, 3]")
	assert_true(TerrainView._parse_meta(bad_json_dir + "/meta.json").is_empty(), "non-Dictionary meta.json returns empty dict")

	_write_text(bad_json_dir + "/meta.json", "{\"width\": 0, \"height\": 16}")
	assert_true(TerrainView._parse_meta(bad_json_dir + "/meta.json").is_empty(), "zero-width meta.json returns empty dict")

	# Live terrain load check (if shipped terrain data is present)
	if FileAccess.file_exists("res://assets/map/terrain/meta.json"):
		var ok: bool = tv.load_data("res://assets/map/terrain", {"painted_land": true})
		assert_true(ok and tv.is_ready(), "shipped terrain data loads cleanly")
		assert_true(tv.is_painted(), "painted_land knob takes effect")
		tv.set_view(Vector2(10, 20), 12.0, Vector2(540, 360))
		var mat := tv.material as ShaderMaterial
		assert_eq(mat.get_shader_parameter("rect_size"), null, "set_view no longer sets removed rect_size uniform")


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
		v._process(DT_60)
	assert_true(v.near_weight() >= 0.5, "near_weight reaches >= 0.5 after glide")
	if v.terrain_active() and v._terrain.is_painted():
		assert_true(v._terrain._layers.size() >= 1, "TerrainView painted layers synced ahead of _draw()")
	if v.alive_layer() != null and v.alive_layer().is_running():
		assert_true(v.tile_scale() >= v.alive_layer().smoke_from_px(), "zoom reaches >= smoke_from_px()")
		assert_true(v.alive_layer().smoke_count() >= 1, "AliveLayer smoke sources synced ahead of _draw()")


# --- AC-3: MapView Trigger Zoom Rate Independence, Reduced Motion, Line Widths & Label Caching ---

func test_map_view_gamepad_trigger_zoom_depends_on_delta_not_event_count() -> void:
	# Case A: 1 trigger press event over 30 frames at 60 Hz (total 0.5 s)
	var v_low := _make_map_view(false)
	var z0_low: float = v_low.tile_scale()
	var ev_in := InputEventJoypadMotion.new()
	ev_in.axis = JOY_AXIS_TRIGGER_RIGHT
	ev_in.axis_value = 0.9
	v_low._gui_input(ev_in)
	for _i in 30:
		v_low._process(DT_60)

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
		v_dead._process(DT_60)
	assert_near(v_dead.tile_scale(), z0_dead, 0.001, "trigger below 0.6 deadzone does not zoom")

	# Reduced motion: 1 event vs 60 events over 0.5 s match closely and zoom out restores
	var v_rm1 := _make_map_view(true)
	var v_rm2 := _make_map_view(true)
	v_rm1._gui_input(ev_in)
	for _i in 30:
		v_rm1._process(DT_60)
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
		v_rm1._process(DT_60)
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
	var loc_inst := Loc.new(gd.file("l10n_config"), TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd)
	loc_inst.set_locale("en")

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


# --- AC-4: BackgroundCall Lifecycle, AudioBusController Unmute & MusicDirector Null Stream ---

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
