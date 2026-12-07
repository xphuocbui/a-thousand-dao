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
