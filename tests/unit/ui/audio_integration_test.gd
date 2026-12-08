extends DaoTestSuite
## Unit tests for System #38 Drop-In Audio Integration (`src/ui/audio/`, `default_bus_layout.tres`,
## `assets/data/audio_config.json`, ADR-0006, ADR-0012).


func test_default_bus_layout_and_bus_controller() -> void:
	for bus_name in AudioBusController.BUS_NAMES:
		var idx: int = AudioServer.get_bus_index(StringName(bus_name))
		assert_true(idx >= 0, "AudioServer bus '%s' exists from default_bus_layout.tres" % bus_name)
		if bus_name != "Master":
			assert_eq(AudioServer.get_bus_send(idx), &"Master", "bus '%s' routes to Master" % bus_name)

	assert_near(AudioBusController.percent_to_db(0.0), -80.0, 0.001, "0% maps to -80 dB")
	assert_near(AudioBusController.percent_to_db(-10.0), -80.0, 0.001, "negative pct clamps to -80 dB")
	assert_near(AudioBusController.percent_to_db(100.0), 0.0, 0.001, "100% maps to 0 dB")
	assert_true(AudioBusController.percent_to_db(50.0) < -5.5 and AudioBusController.percent_to_db(50.0) > -6.5, "50% maps to ~-6 dB")

	var gd: GameData = game_data()
	var defs: Dictionary = gd.file("ui_windows").get("settings", {})
	var st := PlayerSettings.new(defs, "")
	var ctrl := AudioBusController.new()
	st.set_value("audio_mute", true)
	st.set_value("audio_music", 50)
	ctrl.apply_settings(st)
	var snap: Dictionary = ctrl.snapshot()
	assert_true(bool((snap["Master"] as Dictionary)["mute"]), "audio_mute mutes Master bus")
	assert_near(float((snap["Music"] as Dictionary)["volume_db"]), AudioBusController.percent_to_db(50.0), 0.05, "Music bus volume matches 50%")
	st.set_value("audio_mute", false)
	st.set_value("audio_music", 80)
	ctrl.apply_settings(st)
	assert_false(bool((ctrl.snapshot()["Master"] as Dictionary)["mute"]), "unmuting restores Master bus")


func test_audio_config_loads_in_data_registry_and_handles_empty_folders_silently() -> void:
	var gd: GameData = game_data()
	assert_true(gd.registry.has_file("audio_config"), "DataRegistry loaded audio_config.json")
	var cfg: Dictionary = gd.file("audio_config")
	assert_eq(int(cfg.get("schema_version", 0)), 1, "audio_config schema_version == 1")
	var cat := AudioCatalog.new(cfg)
	assert_eq(cat.music_pools().size(), 9, "9 music pools configured")
	assert_true(cat.load_stream("res://assets/audio/sfx/nonexistent_cue.ogg") == null, "missing stream returns null silently")


func test_catalog_discovers_import_stubs_titles_and_multivariant_cues() -> void:
	var gd: GameData = game_data()
	var cfg: Dictionary = gd.file("audio_config")
	var fake_files := {
		"res://assets/audio/music/map_peace": [
			"war_council_at_the_sect_gates.ogg",
			"war_council_at_the_sect_gates.ogg.import",
			"where_the_mist_lingers.mp3.import",
			"notes.txt",
		],
		"res://assets/audio/music/sects/thanh_van": [
			"jade_peak_dawn.ogg.import",
		],
		"res://assets/audio/sfx": [
			"turn_settle.ogg.import",
			"combat_hit.wav",
		],
		"res://assets/audio/sfx/combat_hit": [
			"hit_01.ogg.import",
			"hit_02.ogg",
		],
		"res://assets/audio/ui": [
			"window_open.ogg.import",
		],
	}
	var fake_dirs := {
		"res://assets/audio/music/sects": ["thanh_van"],
		"res://assets/audio/sfx": ["combat_hit"],
		"res://assets/audio/ui": [],
	}
	var cat := AudioCatalog.new(
		cfg,
		"",
		func(dir: String) -> Array: return Array(fake_files.get(dir, [])),
		func(dir: String) -> Array: return Array(fake_dirs.get(dir, []))
	)
	var peace: Array[Dictionary] = cat.tracks_for_pool("map_peace")
	assert_eq(peace.size(), 2, "deduplicates .ogg + .ogg.import and ignores .txt")
	assert_eq(str(peace[0]["title"]), "War Council at the Sect Gates", "derives clean title with minor words")
	assert_eq(str(peace[1]["title"]), "Where the Mist Lingers", "derives title from .mp3.import stub")
	assert_true(cat.has_sect_tracks("thanh_van"), "discovers per-sect folder tracks")
	assert_eq(cat.tracks_for_pool("sect_theme", "thanh_van").size(), 1, "loads sect_theme tracks for sect key")
	assert_eq(cat.sfx_cue_files("turn_settle").size(), 1, "single-file SFX cue discovered")
	assert_eq(cat.sfx_cue_files("combat_hit").size(), 3, "combines direct + subfolder multi-variant SFX cues")
	assert_eq(cat.ui_cue_files("window_open").size(), 1, "UI cue discovered from .import stub")


func test_music_director_priority_repeat_gap_and_transition_rules() -> void:
	var gd: GameData = game_data()
	var cfg: Dictionary = gd.file("audio_config")
	var fake_files := {
		"res://assets/audio/music/map_peace": ["t1.ogg", "t2.ogg", "t3.ogg"],
		"res://assets/audio/music/war": ["w1.ogg", "w2.ogg"],
		"res://assets/audio/music/tribulation": ["tr1.ogg"],
		"res://assets/audio/music/menu": ["m1.ogg"],
	}
	var cat := AudioCatalog.new(
		cfg,
		"",
		func(dir: String) -> Array: return Array(fake_files.get(dir, [])),
		func(_dir: String) -> Array: return []
	)
	var dir_node: MusicDirector = auto_free(MusicDirector.new())
	dir_node.set_rng_seed(42)
	dir_node.setup(cat, cfg.get("music", {}) as Dictionary)

	assert_eq(dir_node.select_active_pool({}), "map_peace", "default map pool selected")
	assert_eq(dir_node.select_active_pool({"at_war": true}), "war", "war beats map_peace")
	assert_eq(dir_node.select_active_pool({"at_war": true, "in_tribulation": true}), "tribulation", "tribulation beats war")
	assert_eq(dir_node.select_active_pool({"in_tribulation": true, "in_menu": true}), "menu", "menu beats tribulation")

	# Shuffle memory: 3 tracks with min_repeat_gap=5 clamps to 2 -> all 3 distinct before any repeat
	var seen_first_three: Dictionary = {}
	for _i in 3:
		var tr_d: Dictionary = dir_node.pick_next_track("map_peace")
		seen_first_three[str(tr_d["id"])] = true
	assert_eq(seen_first_three.size(), 3, "all 3 tracks cycle before repeating")

	# Non-interrupting vs long_remaining_sec vs interrupts transitions
	var r0: Dictionary = dir_node.evaluate_context({})
	assert_eq(str(r0["action"]), "switch_immediate", "initial pool starts immediately")
	dir_node.set_simulated_remaining_sec(25.0)
	var r_short: Dictionary = dir_node.evaluate_context({"at_war": true})
	assert_eq(str(r_short["action"]), "defer_until_end", "non-interrupting switch with <=60s left defers until track ends")
	dir_node.set_simulated_remaining_sec(90.0)
	var r_long: Dictionary = dir_node.evaluate_context({"at_war": true})
	assert_eq(str(r_long["action"]), "long_fade", "non-interrupting switch with >60s left fades out")
	dir_node.set_simulated_remaining_sec(15.0)
	var r_int: Dictionary = dir_node.evaluate_context({"in_tribulation": true})
	assert_eq(str(r_int["action"]), "interrupt_fade", "interrupts pool fades immediately even with 15s left")


func test_cue_router_pools_and_action_event_mapping() -> void:
	var gd: GameData = game_data()
	var cfg: Dictionary = gd.file("audio_config")
	var mgr: AudioManager = auto_free(AudioManager.new())
	var st := PlayerSettings.new(gd.file("ui_windows").get("settings", {}), "")
	mgr.configure(cfg, st)
	assert_eq(mgr.cues.sfx_pool_size(), 8, "pre-allocates 8 SFX players")
	assert_eq(mgr.cues.ui_pool_size(), 4, "pre-allocates 4 UI players")
	assert_eq(mgr.cues.ambience_player_count(), 2, "pre-allocates 2 Ambience A/B players")
	assert_eq(AudioCueRouter.resolve_action_cues("end_season", {"ok": true, "events": []}), ["turn_settle"])
	assert_eq(AudioCueRouter.resolve_action_cues("breakthrough", {"ok": true, "events": []}), ["breakthrough_success"])
	assert_eq(AudioCueRouter.resolve_action_cues("breakthrough", {"ok": false, "events": []}), ["breakthrough_fail"])
	assert_eq(AudioCueRouter.resolve_action_cues("custom_forge", {"ok": true, "events": []}), ["craft_forge"])
	assert_eq(AudioCueRouter.resolve_action_cues("craft_pill", {"ok": true, "events": []}), ["craft_pill"])
	assert_eq(AudioCueRouter.resolve_action_cues("draw_talisman", {"ok": true, "events": []}), ["craft_talisman"])
	assert_eq(AudioCueRouter.resolve_action_cues("auction_bid", {"ok": true, "events": []}), ["auction_bid"])
	assert_eq(AudioCueRouter.resolve_action_cues("tame", {"ok": true, "events": []}), ["beast_tame"])
	assert_eq(AudioCueRouter.resolve_event_cues([
		{"kind": "tribulation", "survived": true},
		{"kind": "combat", "won": false},
		{"kind": "achievement"},
	]), ["tribulation_pass", "combat_loss", "achievement_unlock"])
	# Populated UI & SFX cue folders resolve and play cleanly with 0 errors
	assert_true(mgr.play_ui("window_open"), "populated UI cue folder returns true")
	assert_true(mgr.play_sfx("turn_settle"), "populated SFX cue folder returns true")
	# Missing / empty cue folders stay completely silent with false return and 0 errors
	assert_false(mgr.play_ui("__missing_ui_cue__"), "empty/missing UI cue folder safely returns false")
	assert_false(mgr.play_sfx("__missing_sfx_cue__"), "empty/missing SFX cue folder safely returns false")


func test_ambience_seamless_loop_flag_and_ab_rotation_safety() -> void:
	var gd: GameData = game_data()
	var cfg: Dictionary = (gd.file("audio_config") as Dictionary).duplicate(true)
	var amb_cfg: Dictionary = (cfg.get("ambience", {}) as Dictionary).duplicate(true)
	amb_cfg["rotate_sec"] = 95.0
	cfg["ambience"] = amb_cfg

	var fake_files := {
		"res://assets/audio/ambience/map_peace": ["bed_a.ogg", "bed_b.ogg"],
		"res://assets/audio/ambience/cave": ["cave_single.ogg"],
	}
	var cat := AudioCatalog.new(
		cfg,
		"",
		func(dir: String) -> Array: return Array(fake_files.get(dir, [])),
		func(_dir: String) -> Array: return []
	)
	var router: AudioCueRouter = auto_free(AudioCueRouter.new())
	add_child(router)
	router.set_rng_seed(7)
	router.setup(cat, cfg)

	assert_near(router.ambience_rotate_sec(), 95.0, 0.001, "ambience_rotate_sec reads configured ambience.rotate_sec")

	# Verify _enable_ambience_loop enables seamless looping across Ogg, MP3, and WAV streams.
	var ogg := AudioStreamOggVorbis.new()
	ogg.loop = false
	AudioCueRouter._enable_ambience_loop(ogg)
	assert_true(ogg.loop, "AudioStreamOggVorbis ambience bed has seamless loop=true")

	var mp3 := AudioStreamMP3.new()
	mp3.loop = false
	AudioCueRouter._enable_ambience_loop(mp3)
	assert_true(mp3.loop, "AudioStreamMP3 ambience bed has seamless loop=true")

	var wav := AudioStreamWAV.new()
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	AudioCueRouter._enable_ambience_loop(wav)
	assert_eq(wav.loop_mode, AudioStreamWAV.LOOP_FORWARD, "AudioStreamWAV ambience bed uses LOOP_FORWARD")

	# On real on-disk ambience beds (when present), verify set_ambience enables seamless looping and safe A/B rotation.
	var real_cat := AudioCatalog.new(cfg)
	var real_router: AudioCueRouter = auto_free(AudioCueRouter.new())
	add_child(real_router)
	real_router.set_rng_seed(11)
	real_router.setup(real_cat, cfg)

	assert_false(real_router.rotate_ambience_now(), "rotate_ambience_now safely returns false when silent")
	var peace_beds: PackedStringArray = real_cat.ambience_files("map_peace")
	if not peace_beds.is_empty():
		assert_true(real_router.set_ambience("map_peace"), "set_ambience('map_peace') loads real bed cleanly")
		var active_slot0: int = real_router._ambience_active_slot
		var active_p0: AudioStreamPlayer = real_router._ambience_players[active_slot0]
		if active_p0.stream is AudioStreamOggVorbis:
			assert_true((active_p0.stream as AudioStreamOggVorbis).loop, "Loaded map_peace Ogg bed has seamless loop=true")
		if peace_beds.size() >= 2:
			assert_true(real_router.rotate_ambience_now(), "rotate_ambience_now crossfades to another bed on multi-bed pool")
			assert_eq(real_router._ambience_active_slot, 1 - active_slot0, "A/B ambience slot alternates cleanly on rotation")
	real_router.set_ambience("")
	assert_eq(real_router.active_ambience_pool(), "", "Clearing ambience resets active_ambience_pool to empty")


static func _make_synthetic_wav() -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 8000
	wav.stereo = false
	var buf := PackedByteArray()
	buf.resize(1600)
	wav.data = buf
	return wav


func test_ambience_volume_db_and_per_track_attenuation() -> void:
	var gd: GameData = game_data()
	var prod_cfg: Dictionary = gd.file("audio_config") as Dictionary
	var prod_amb: Dictionary = prod_cfg.get("ambience", {}) as Dictionary
	assert_true(float(prod_amb.get("volume_db", 0.0)) <= -6.0,
		"production audio_config sets negative ambience.volume_db (<= -6.0 dB)")

	var prod_router: AudioCueRouter = auto_free(AudioCueRouter.new())
	add_child(prod_router)
	prod_router.setup(AudioCatalog.new(prod_cfg), prod_cfg)

	var stillness_db: float = prod_router.ambience_target_volume_db(
		"map_default", "res://assets/audio/ambience/map_default/amb_twilight_valley_stillness.ogg"
	)
	var stream_db: float = prod_router.ambience_target_volume_db(
		"map_default", "res://assets/audio/ambience/map_default/amb_bamboo_grove_stream.ogg"
	)
	var rain_db: float = prod_router.ambience_target_volume_db(
		"map_default", "res://assets/audio/ambience/map_default/amb_courtyard_rain_eaves.ogg"
	)
	var wind_db: float = prod_router.ambience_target_volume_db(
		"map_default", "res://assets/audio/ambience/map_default/amb_misty_mountain_wind.ogg"
	)
	assert_near(stillness_db, -10.0, 0.001, "default bed uses -10.0 dB base ambience trim")
	assert_true(stream_db < stillness_db, "amb_bamboo_grove_stream is attenuated strictly below default beds")
	assert_true(rain_db < stillness_db, "amb_courtyard_rain_eaves is attenuated strictly below default beds")
	assert_true(wind_db < stillness_db, "amb_misty_mountain_wind is attenuated strictly below default beds")
	assert_near(stream_db, -16.0, 0.001, "amb_bamboo_grove_stream combines -10.0 base and -6.0 track trim")
	assert_near(rain_db, -14.0, 0.001, "amb_courtyard_rain_eaves combines -10.0 base and -4.0 track trim")
	assert_near(wind_db, -13.0, 0.001, "amb_misty_mountain_wind combines -10.0 base and -3.0 track trim")

	# Verify base + pool + track combination (stem, filename, exact path) and default 0.0 when omitted
	var empty_router: AudioCueRouter = auto_free(AudioCueRouter.new())
	add_child(empty_router)
	empty_router.setup(AudioCatalog.new({}), {})
	assert_near(empty_router.ambience_target_volume_db("map_default", "any_bed.ogg"), 0.0, 0.001,
		"omitted ambience config defaults target volume to 0.0 dB")

	var custom_cfg: Dictionary = prod_cfg.duplicate(true)
	var custom_amb: Dictionary = (custom_cfg.get("ambience", {}) as Dictionary).duplicate(true)
	custom_amb["fade_sec"] = 0.0
	var custom_pools: Dictionary = (custom_amb.get("pools", {}) as Dictionary).duplicate(true)
	var map_pool: Dictionary = (custom_pools.get("map_default", {}) as Dictionary).duplicate(true)
	map_pool["volume_db"] = -2.5
	custom_pools["map_default"] = map_pool
	custom_amb["pools"] = custom_pools
	var custom_tracks: Dictionary = (custom_amb.get("track_volumes_db", {}) as Dictionary).duplicate(true)
	custom_tracks["amb_exact_file.ogg"] = -5.0
	custom_tracks["res://assets/audio/ambience/map_default/amb_exact_path.ogg"] = -7.0
	custom_amb["track_volumes_db"] = custom_tracks
	custom_cfg["ambience"] = custom_amb

	var fake_files := {
		"res://assets/audio/ambience/map_default": [
			"amb_bamboo_grove_stream.ogg",
			"amb_courtyard_rain_eaves.ogg",
			"amb_twilight_valley_stillness.ogg",
		],
	}
	var synthetic_wav: AudioStreamWAV = _make_synthetic_wav()
	var synth_cat := AudioCatalog.new(
		custom_cfg,
		"",
		func(dir: String) -> Array: return Array(fake_files.get(dir, [])),
		func(_dir: String) -> Array: return [],
		func(_path: String) -> AudioStream: return synthetic_wav
	)
	var router: AudioCueRouter = auto_free(AudioCueRouter.new())
	add_child(router)
	router.set_rng_seed(19)
	router.setup(synth_cat, custom_cfg)

	assert_near(router.ambience_target_volume_db("map_default", "amb_bamboo_grove_stream"), -18.5, 0.001,
		"stem match combines base (-10.0) + pool (-2.5) + track (-6.0)")
	assert_near(
		router.ambience_target_volume_db(
			"map_default", "res://assets/audio/ambience/map_default/amb_bamboo_grove_stream.ogg"
		),
		-18.5,
		0.001,
		"full path falls back to stem match and combines base + pool + track"
	)
	assert_near(
		router.ambience_target_volume_db("map_default", "res://assets/audio/ambience/map_default/amb_exact_file.ogg"),
		-17.5,
		0.001,
		"filename match combines base + pool + track"
	)
	assert_near(
		router.ambience_target_volume_db("map_default", "res://assets/audio/ambience/map_default/amb_exact_path.ogg"),
		-19.5,
		0.001,
		"exact path match combines base + pool + track"
	)

	# Verify set_ambience, rotate_ambience_now, and _on_ambience_finished all apply negative target_volume_db
	assert_near(router.active_ambience_volume_db(), AudioBusController.MIN_DB, 0.001,
		"silent router reports MIN_DB active_ambience_volume_db")

	assert_true(router.set_ambience("map_default"), "set_ambience('map_default') starts synthetic bed")
	var expected_db0: float = router.ambience_target_volume_db("map_default", router._active_ambience_path)
	var active_player0: AudioStreamPlayer = router._ambience_players[router._ambience_active_slot]
	assert_true(expected_db0 < -10.0, "initial bed target volume is strongly negative")
	assert_near(router.active_ambience_volume_db(), expected_db0, 0.001,
		"active_ambience_volume_db matches initial bed target")
	assert_near(active_player0.volume_db, expected_db0, 0.001,
		"set_ambience applies computed negative target_volume_db to active AudioStreamPlayer")

	var path_before_rotate: String = router._active_ambience_path
	assert_true(router.rotate_ambience_now(), "rotate_ambience_now switches to another synthetic bed")
	assert_true(router._active_ambience_path != path_before_rotate, "rotate_ambience_now updates _active_ambience_path")
	var expected_db1: float = router.ambience_target_volume_db("map_default", router._active_ambience_path)
	var active_player1: AudioStreamPlayer = router._ambience_players[router._ambience_active_slot]
	assert_true(expected_db1 < -10.0, "rotated bed target volume is strongly negative")
	assert_near(router.active_ambience_volume_db(), expected_db1, 0.001,
		"active_ambience_volume_db updates after rotate_ambience_now")
	assert_near(active_player1.volume_db, expected_db1, 0.001,
		"rotate_ambience_now applies computed negative target_volume_db (never reverts to 0.0)")

	var slot_for_finish: int = router._ambience_active_slot
	var path_before_finish: String = router._active_ambience_path
	router._on_ambience_finished(slot_for_finish)
	assert_true(router._active_ambience_path != path_before_finish, "_on_ambience_finished updates _active_ambience_path")
	var expected_db2: float = router.ambience_target_volume_db("map_default", router._active_ambience_path)
	var active_player2: AudioStreamPlayer = router._ambience_players[slot_for_finish]
	assert_true(expected_db2 < -10.0, "finished-callback bed target volume is strongly negative")
	assert_near(router.active_ambience_volume_db(), expected_db2, 0.001,
		"active_ambience_volume_db updates after _on_ambience_finished")
	assert_near(active_player2.volume_db, expected_db2, 0.001,
		"_on_ambience_finished applies computed negative target_volume_db (never reverts to 0.0)")

	router.set_ambience("")
	assert_eq(router.active_ambience_pool(), "", "set_ambience('') clears active_ambience_pool")
	assert_eq(router._active_ambience_path, "", "set_ambience('') clears _active_ambience_path")
	assert_near(router.active_ambience_volume_db(), AudioBusController.MIN_DB, 0.001,
		"set_ambience('') resets active_ambience_volume_db to MIN_DB")


