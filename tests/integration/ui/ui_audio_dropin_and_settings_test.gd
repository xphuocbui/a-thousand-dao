extends DaoTestSuite
## Integration tests for System #38 Drop-In Audio Integration (`m3-audio-integration`):
## 1. PlayerSettings persistence & live AudioServer bus sync via AudioManager.
## 2. GameMenu Settings 6 audio controls, initial "80%" readouts, accessibility_name,
##    ADR-0005 zero built-in tooltips, and live slider/toggle -> PlayerSettings -> AudioManager sync.
## 3. MusicDirector + AudioCatalog drop-in track flow with synthetic AudioStreamWAV:
##    map_peace -> war (defer_until_end vs long_fade) -> tribulation (interrupts: true),
##    min_repeat_gap, skip_track(), set_paused(), and ZERO simulation/global RNG draws (ADR-0006).
## 4. Godot 4.7.1 audio API hygiene & all 12 drop-in folders + README.md + default_bus_layout.tres.

var _tmp_files: Array[String] = []
var _saved_bus_state: Dictionary = {}


func before_test() -> void:
	super()
	_saved_bus_state.clear()
	for bus_name in AudioBusController.BUS_NAMES:
		var idx: int = AudioServer.get_bus_index(StringName(bus_name))
		if idx >= 0:
			_saved_bus_state[bus_name] = {
				"volume_db": AudioServer.get_bus_volume_db(idx),
				"mute": AudioServer.is_bus_mute(idx),
			}


func after_test() -> void:
	for bus_name in _saved_bus_state:
		var idx: int = AudioServer.get_bus_index(StringName(bus_name))
		if idx >= 0:
			var st_d: Dictionary = _saved_bus_state[bus_name] as Dictionary
			AudioServer.set_bus_volume_db(idx, float(st_d["volume_db"]))
			AudioServer.set_bus_mute(idx, bool(st_d["mute"]))
	_saved_bus_state.clear()
	for path in _tmp_files:
		var abs_path: String = ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_path):
			DirAccess.remove_absolute(abs_path)
	_tmp_files.clear()
	super()


static func _make_synthetic_wav(duration_sec: float = 1.0, mix_rate: int = 8000) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	var byte_len: int = maxi(2, int(round(duration_sec * float(mix_rate))) * 2)
	var buf := PackedByteArray()
	buf.resize(byte_len)
	wav.data = buf
	return wav


static func _find_child_of_type(root: Node, type_name: String) -> Node:
	if root == null:
		return null
	for n in root.find_children("*", type_name, true, false):
		return n
	return null


func test_player_settings_audio_persistence_and_bus_sync() -> void:
	var gd: GameData = game_data()
	var defs: Dictionary = gd.file("ui_windows").get("settings", {}) as Dictionary
	var cfg_path := "user://test_audio_settings_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
	_tmp_files.append(cfg_path)

	var st := PlayerSettings.new(defs, cfg_path)
	var mgr: AudioManager = auto_free(AudioManager.new())
	add_child(mgr)
	mgr.configure(gd.file("audio_config") as Dictionary, st)

	# Defaults sync immediately on configure
	var master_idx: int = AudioServer.get_bus_index(&"Master")
	var music_idx: int = AudioServer.get_bus_index(&"Music")
	var ambience_idx: int = AudioServer.get_bus_index(&"Ambience")
	var sfx_idx: int = AudioServer.get_bus_index(&"SFX")
	var ui_idx: int = AudioServer.get_bus_index(&"UI")
	assert_true(master_idx >= 0 and music_idx >= 0 and ambience_idx >= 0 and sfx_idx >= 0 and ui_idx >= 0,
		"all 5 AudioServer buses exist")
	assert_false(AudioServer.is_bus_mute(master_idx), "Master starts unmuted")
	assert_near(AudioServer.get_bus_volume_db(music_idx), AudioBusController.percent_to_db(80.0), 0.05,
		"Music starts at 80% dB")

	# Update settings and verify immediate live AudioServer bus sync
	st.set_value("audio_master", 70)
	st.set_value("audio_music", 45)
	st.set_value("audio_ambience", 60)
	st.set_value("audio_sfx", 30)
	st.set_value("audio_ui", 90)
	st.set_value("audio_mute", true)

	assert_true(AudioServer.is_bus_mute(master_idx), "Master bus reflects audio_mute = true immediately")
	assert_near(AudioServer.get_bus_volume_db(master_idx), AudioBusController.percent_to_db(70.0), 0.05,
		"Master bus volume_db synced to 70%")
	assert_near(AudioServer.get_bus_volume_db(music_idx), AudioBusController.percent_to_db(45.0), 0.05,
		"Music bus volume_db synced to 45%")
	assert_near(AudioServer.get_bus_volume_db(ambience_idx), AudioBusController.percent_to_db(60.0), 0.05,
		"Ambience bus volume_db synced to 60%")
	assert_near(AudioServer.get_bus_volume_db(sfx_idx), AudioBusController.percent_to_db(30.0), 0.05,
		"SFX bus volume_db synced to 30%")
	assert_near(AudioServer.get_bus_volume_db(ui_idx), AudioBusController.percent_to_db(90.0), 0.05,
		"UI bus volume_db synced to 90%")

	# Reload a fresh PlayerSettings from the same file path and verify all 6 audio settings persist
	assert_true(FileAccess.file_exists(cfg_path), "settings file written to disk")
	var reloaded := PlayerSettings.new(defs, cfg_path)
	assert_eq(bool(reloaded.value("audio_mute")), true, "audio_mute persisted across reload")
	assert_eq(int(reloaded.value("audio_master")), 70, "audio_master persisted across reload")
	assert_eq(int(reloaded.value("audio_music")), 45, "audio_music persisted across reload")
	assert_eq(int(reloaded.value("audio_ambience")), 60, "audio_ambience persisted across reload")
	assert_eq(int(reloaded.value("audio_sfx")), 30, "audio_sfx persisted across reload")
	assert_eq(int(reloaded.value("audio_ui")), 90, "audio_ui persisted across reload")


func test_game_menu_settings_audio_controls_and_a11y() -> void:
	var gd: GameData = game_data()
	var wcfg: Dictionary = gd.file("ui_windows") as Dictionary
	var defs: Dictionary = wcfg.get("settings", {}) as Dictionary
	var st := PlayerSettings.new(defs, "")
	var loc := Loc.new(
		gd.file("l10n_config") as Dictionary,
		TranslationDomain.new(),
		Loc.DEFAULT_CATALOG_DIR,
		Loc.DEFAULT_OVERLAY_ROOT,
		gd
	)
	loc.set_locale("en")

	var mgr: AudioManager = auto_free(AudioManager.new())
	add_child(mgr)
	mgr.configure(gd.file("audio_config") as Dictionary, st)

	var menu: GameMenu = auto_free(GameMenu.new())
	menu.loc = loc
	menu.settings = st
	menu.configure(wcfg)
	add_child(menu)
	menu.open_menu("settings")
	await get_tree().process_frame

	var row_names: Array[String] = [
		"Setting_audio_mute",
		"Setting_audio_master",
		"Setting_audio_music",
		"Setting_audio_ambience",
		"Setting_audio_sfx",
		"Setting_audio_ui",
	]
	for rname in row_names:
		var row: Control = menu.find_child(rname, true, false) as Control
		assert_true(row != null, "%s row exists on Settings page" % rname)
		# ADR-0005: zero built-in tooltip_text on row or any descendant control
		assert_eq(row.tooltip_text, "", "%s row has zero built-in tooltip_text" % rname)
		for desc in row.find_children("*", "Control", true, false):
			assert_eq((desc as Control).tooltip_text, "", "%s descendant %s has zero built-in tooltip_text" % [rname, desc.name])

	# Verify audio_mute CheckButton a11y and initial state
	var mute_row: Control = menu.find_child("Setting_audio_mute", true, false) as Control
	var mute_btn: CheckButton = _find_child_of_type(mute_row, "CheckButton") as CheckButton
	assert_true(mute_btn != null, "Setting_audio_mute has CheckButton")
	assert_false(mute_btn.button_pressed, "audio_mute starts unchecked")
	assert_true(mute_btn.accessibility_name.strip_edges() != "", "audio_mute has non-empty accessibility_name")

	# Verify all 5 volume sliders show "80%" initially and have non-empty accessibility_name
	var slider_keys: Array[String] = ["audio_master", "audio_music", "audio_ambience", "audio_sfx", "audio_ui"]
	var sliders: Dictionary = {}
	var value_labels: Dictionary = {}
	for skey in slider_keys:
		var srow: Control = menu.find_child("Setting_" + skey, true, false) as Control
		var sl: HSlider = _find_child_of_type(srow, "HSlider") as HSlider
		assert_true(sl != null, "Setting_%s has HSlider" % skey)
		assert_near(sl.value, 80.0, 0.001, "Setting_%s starts at 80" % skey)
		assert_true(sl.accessibility_name.strip_edges() != "", "Setting_%s slider has non-empty accessibility_name" % skey)
		var pct_label: Label = null
		for ch in srow.get_children():
			if ch is Label and (ch as Label).text == "80%":
				pct_label = ch as Label
		assert_true(pct_label != null, "Setting_%s displays '80%%' readout initially" % skey)
		sliders[skey] = sl
		value_labels[skey] = pct_label

	# Moving a slider updates PlayerSettings, readout label, accessibility_name, and AudioManager live
	var music_sl: HSlider = sliders["audio_music"] as HSlider
	var music_lbl: Label = value_labels["audio_music"] as Label
	music_sl.value = 35.0
	assert_eq(int(st.value("audio_music")), 35, "moving music slider updates PlayerSettings to 35")
	assert_eq(music_lbl.text, "35%", "moving music slider updates readout label to 35%")
	assert_true(music_sl.accessibility_name.contains("35%"), "moving music slider updates accessibility_name")
	var music_idx: int = AudioServer.get_bus_index(&"Music")
	assert_near(AudioServer.get_bus_volume_db(music_idx), AudioBusController.percent_to_db(35.0), 0.05,
		"moving music slider updates AudioManager / AudioServer Music bus live")

	# Toggling mute updates PlayerSettings and Master bus mute live
	mute_btn.button_pressed = true
	assert_true(bool(st.value("audio_mute")), "toggling mute updates PlayerSettings")
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Master")), "toggling mute mutes Master bus live")


func test_music_director_zero_session_rng_and_dropin_flow() -> void:
	var gd: GameData = game_data()
	var cfg: Dictionary = (gd.file("audio_config") as Dictionary).duplicate(true)
	var mcfg: Dictionary = (cfg.get("music", {}) as Dictionary).duplicate(true)
	# Keep fade_sec = 0.0 for deterministic synchronous fade completion in headless integration test
	mcfg["fade_sec"] = 0.0
	mcfg["gap_min_sec"] = 0.0
	mcfg["gap_max_sec"] = 0.0
	cfg["music"] = mcfg

	var fake_files := {
		"res://assets/audio/music/map_peace": ["p1.ogg", "p2.ogg", "p3.ogg", "p4.ogg"],
		"res://assets/audio/music/war": ["w1.ogg", "w2.ogg"],
		"res://assets/audio/music/tribulation": ["tr1.ogg", "tr2.ogg"],
		"res://assets/audio/sfx": ["turn_settle.ogg"],
		"res://assets/audio/ui": ["button_click.ogg"],
	}
	var synthetic_wav: AudioStreamWAV = _make_synthetic_wav(1.0)
	var cat := AudioCatalog.new(
		cfg,
		"",
		func(dir: String) -> Array: return Array(fake_files.get(dir, [])),
		func(_dir: String) -> Array: return [],
		func(_path: String) -> AudioStream: return synthetic_wav
	)

	var director: MusicDirector = auto_free(MusicDirector.new())
	director.set_rng_seed(777)
	add_child(director)
	director.setup(cat, mcfg)

	var started_tracks: Array[Dictionary] = []
	var changed_pools: Array[String] = []
	director.track_started.connect(func(tr_d: Dictionary): started_tracks.append(tr_d))
	director.pool_changed.connect(func(pid: String): changed_pools.append(pid))

	# Snapshot both an independent simulation RNG and Godot's global RNG (ADR-0006)
	var sim_rng := RandomNumberGenerator.new()
	sim_rng.seed = 20261202
	var sim_state_before: int = sim_rng.state
	seed(135792468)
	var expected_global_next: int = randi()
	seed(135792468)

	# 1. Start in map_peace
	var r_peace: Dictionary = director.evaluate_context({})
	assert_eq(str(r_peace["action"]), "switch_immediate", "initial map_peace starts immediately")
	assert_eq(director.active_pool(), "map_peace", "active pool is map_peace")
	assert_eq(started_tracks.size(), 1, "track_started fired for initial map_peace track")
	assert_eq(str(director.current_track().get("pool", "")), "map_peace", "current track belongs to map_peace")

	# 2. Transition map_peace -> war with <= 60s left: no-cut-mid-phrase (defer_until_end)
	director.set_simulated_remaining_sec(25.0)
	var r_war_defer: Dictionary = director.evaluate_context({"at_war": true})
	assert_eq(str(r_war_defer["action"]), "defer_until_end", "war switch with <=60s remaining defers until track end")
	assert_eq(director.active_pool(), "map_peace", "map_peace stays active until phrase ends")

	# 3. Transition map_peace -> war with > 60s left: long_fade
	director.set_simulated_remaining_sec(95.0)
	var r_war_fade: Dictionary = director.evaluate_context({"at_war": true})
	assert_eq(str(r_war_fade["action"]), "long_fade", "war switch with >60s remaining fades out")
	assert_eq(director.active_pool(), "war", "active pool switched to war after fade")
	assert_eq(str(director.current_track().get("pool", "")), "war", "current track belongs to war")

	# 4. Transition war -> tribulation (interrupts: true) even with only 12s remaining
	director.set_simulated_remaining_sec(12.0)
	var r_trib: Dictionary = director.evaluate_context({"at_war": true, "in_tribulation": true})
	assert_eq(str(r_trib["action"]), "interrupt_fade", "tribulation interrupts war even with 12s remaining")
	assert_eq(director.active_pool(), "tribulation", "active pool switched to tribulation")
	assert_eq(changed_pools, ["map_peace", "war", "tribulation"], "pool_changed emitted exact sequence")

	# 5. min_repeat_gap: 4 tracks in map_peace (gap=5 clamped to 3) -> 4 distinct picks in a row
	var distinct_ids: Dictionary = {}
	for _i in 4:
		var picked: Dictionary = director.pick_next_track("map_peace")
		distinct_ids[str(picked.get("id", ""))] = true
	assert_eq(distinct_ids.size(), 4, "min_repeat_gap ensures all 4 tracks cycle before repeating")

	# 6. set_paused() and skip_track()
	director.set_simulated_remaining_sec(-1.0)
	director.set_paused(true)
	assert_true(director.is_paused(), "set_paused(true) pauses MusicDirector")
	director.set_paused(false)
	assert_false(director.is_paused(), "set_paused(false) resumes MusicDirector")
	var before_skip_count: int = started_tracks.size()
	var prev_track_id: String = str(director.current_track().get("id", ""))
	director.skip_track()
	assert_eq(started_tracks.size(), before_skip_count + 1, "skip_track() immediately starts next track")
	assert_true(str(director.current_track().get("id", "")) != prev_track_id, "skip_track() picks a different track")

	# Also exercise AudioCueRouter drop-in playback to prove zero RNG leakage across all audio nodes
	var router: AudioCueRouter = auto_free(AudioCueRouter.new())
	router.set_rng_seed(888)
	add_child(router)
	router.setup(cat, cfg)
	assert_true(router.play_ui("button_click"), "injected UI cue plays cleanly")
	assert_true(router.play_sfx("turn_settle"), "injected SFX cue plays cleanly")

	# 7. ADR-0006: ZERO draws on simulation RNG or Godot global RNG
	assert_eq(sim_rng.state, sim_state_before, "simulation RNG state untouched by audio stack")
	assert_eq(randi(), expected_global_next, "Godot global RNG untouched by audio stack")


func test_godot_4_7_audio_api_and_dropin_folders_exist() -> void:
	var expected_dirs: Array[String] = [
		"res://assets/audio/music/map_peace",
		"res://assets/audio/music/map_peace_solo",
		"res://assets/audio/music/map_peace_medieval",
		"res://assets/audio/music/war",
		"res://assets/audio/music/calamity",
		"res://assets/audio/music/tribulation",
		"res://assets/audio/music/event_special",
		"res://assets/audio/music/menu",
		"res://assets/audio/music/sects",
		"res://assets/audio/ambience/map_default",
		"res://assets/audio/sfx",
		"res://assets/audio/ui",
	]
	assert_eq(expected_dirs.size(), 12, "12 canonical drop-in directories checked")
	for dpath in expected_dirs:
		assert_true(DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(dpath)),
			"drop-in directory exists: %s" % dpath)

	assert_true(FileAccess.file_exists("res://assets/audio/README.md"), "assets/audio/README.md exists")
	assert_true(FileAccess.get_file_as_string("res://assets/audio/README.md").length() > 100,
		"assets/audio/README.md is populated")

	# Verify default_bus_layout.tres exists and defines all 5 buses
	assert_true(FileAccess.file_exists("res://default_bus_layout.tres"), "default_bus_layout.tres exists")
	var layout_txt: String = FileAccess.get_file_as_string("res://default_bus_layout.tres")
	var layout_res: Resource = ResourceLoader.load("res://default_bus_layout.tres")
	assert_true(layout_res is AudioBusLayout, "default_bus_layout.tres loads as AudioBusLayout")
	for bus_name in ["Master", "Music", "Ambience", "SFX", "UI"]:
		assert_true(layout_txt.contains('"%s"' % bus_name),
			"default_bus_layout.tres declares bus '%s'" % bus_name)
		assert_true(AudioServer.get_bus_index(StringName(bus_name)) >= 0,
			"AudioServer has loaded bus '%s'" % bus_name)

	# Verify no file in src/ui/audio/ references removed 4.7 tap_back_pos or simulation WorldDB
	var audio_dir := "res://src/ui/audio"
	var files: PackedStringArray = DirAccess.get_files_at(audio_dir)
	var gd_count: int = 0
	for fname in files:
		if not fname.ends_with(".gd"):
			continue
		gd_count += 1
		var src_path: String = audio_dir.path_join(fname)
		var content: String = FileAccess.get_file_as_string(src_path)
		assert_false(content.contains("tap_back_pos"), "%s must not reference removed Godot 4.7 tap_back_pos" % src_path)
		assert_false(content.contains("WorldDB"), "%s must not reference simulation WorldDB (ADR-0006)" % src_path)
	assert_true(gd_count >= 5, "scanned all src/ui/audio/*.gd scripts (%d found)" % gd_count)
