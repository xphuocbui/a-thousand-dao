extends DaoTestSuite
## Unit tests for Stage 2 Audio Revival (`MP-05`, `MP-13`, `MP-14` Music half, `MP-26` Audio half):
## 1. `GameQuery.sect()` exports canonical `"key"` & `"at_war"`, and `GameQuery.in_calamity()` reads
##    active calamity world flags — reviving all 22 Great Sect tracks, 3 Calamity tracks, and map war music.
## 2. `MusicDirector` dual-player A/B crossfade, instant combat `in_fight` interrupt, smooth combat exit,
##    no Pause-menu Title hijack, Realm Breakthrough `dawn_of_a_new_realm` stinger, and zero-orphan teardown.
## 3. `AudioCueRouter` global UI control binder (`button_click`, `tab_switch`, `slider_tick` with opt-out &
##    programmatic slider guard), `AlertRow.warning_alerts_appeared`, orphaned gameplay SFX (`hatch_beast`,
##    `hatch_insect`, `multi_begin`/`multi_step`, `auction_won`, `craft`), and Refining failure audio fix.
## 4. Đạo Đồ / Trade / Sect `$0` cues, `pitch_jitter`, and `-6 dB` fight ambience ducking (zero orphans).

static var _small_gd: GameData


static func _gd_small() -> GameData:
	if _small_gd == null:
		_small_gd = GameData.load_from("res://assets/data")
		_small_gd.world_gen().people.world_cultivators = 60
		_small_gd.world_gen().people.world_cultivators_min = 0
	return _small_gd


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


func _session() -> GameSession:
	return TestFixtures.cached_session(
		62026,
		{"mode": "roll", "name": "Âm Nhạc Thử", "gender": "male", "origin": "tan_tu"},
		_gd_small()
	)


func test_mp05_game_query_sect_key_at_war_and_in_calamity_revive_25_ost_tracks() -> void:
	var s: GameSession = _session()
	var cfg: Dictionary = s.gd.file("audio_config") as Dictionary
	var real_cat := AudioCatalog.new(cfg)
	var director: MusicDirector = auto_free(MusicDirector.new())
	director.set_rng_seed(101)
	add_child(director)
	director.setup(real_cat, cfg.get("music", {}) as Dictionary)

	# 1. All 7 Great Sects export canonical `key` (not DB id "s1"..) and resolve `sect_theme` with tracks
	var expected_great_keys: Array[String] = [
		"bang_tam",
		"lac_ha",
		"phuong_minh",
		"thien_xu",
		"thinh_vu",
		"thuy_vi",
		"tung_dao",
	]
	var found_great: Dictionary = {}
	for rec in s.db.all("sects"):
		var k: String = str(rec.get("key", ""))
		if expected_great_keys.has(k):
			found_great[k] = str(rec.id)
	assert_eq(found_great.size(), 7, "all 7 Great Sects exist in generated WorldDB")

	var total_sect_tracks: int = 0
	for sk in expected_great_keys:
		var sid: String = str(found_great[sk])
		s.player.sect_id = sid
		var sv: Dictionary = GameQuery.sect(s)
		var sect_d: Dictionary = sv.get("sect", {}) as Dictionary
		assert_eq(str(sect_d.get("id", "")), sid, "sect.id remains DB id")
		assert_eq(str(sect_d.get("key", "")), sk, "GameQuery.sect() exports canonical key '%s'" % sk)
		assert_false(bool(sv.get("at_war", true)), "peaceful sect '%s' reports at_war == false" % sk)
		var tracks: Array[Dictionary] = real_cat.tracks_for_pool("sect_theme", sk)
		assert_true(tracks.size() >= 3, "Great Sect '%s' has >= 3 shipped OST tracks" % sk)
		total_sect_tracks += tracks.size()
		# FP-10: sect_theme shares priority tier 0 with the map_peace* pools (weight 0.75 vs 1.0) so all 22 map_peace tracks stay reachable.
		var calm_pools := ["sect_theme", "map_peace", "map_peace_solo", "map_peace_medieval"]
		var picked_pools: Dictionary = {}
		for _draw in 40:
			var p: String = director.select_active_pool({"sect_key": str(sect_d.get("key", ""))})
			assert_true(
				p in calm_pools,
				"MusicDirector selects a calm tier-0 pool for Great Sect '%s' (got '%s')" % [sk, p]
			)
			picked_pools[p] = true
		var hit_peace: bool = (
			picked_pools.has("map_peace")
			or picked_pools.has("map_peace_solo")
			or picked_pools.has("map_peace_medieval")
		)
		assert_true(
			picked_pools.has("sect_theme") and hit_peace,
			"Great Sect '%s' blends both 'sect_theme' and 'map_peace*' pools (got %s)" % [sk, str(picked_pools.keys())]
		)
	assert_eq(total_sect_tracks, 22, "all 22 Great Sect OST tracks are reachable via canonical sect key")

	# 2. Sect war exposes `at_war == true` and selects `war` pool on map
	var sid_a: String = str(found_great["thien_xu"])
	var sid_b: String = str(found_great["tung_dao"])
	s.player.sect_id = sid_a
	SectPolitics.open_scripted_war(s.db, sid_a, sid_b, {"kind": "prestige"}, 1200, 0)
	var sv_war: Dictionary = GameQuery.sect(s)
	assert_true(bool(sv_war.get("at_war", false)), "GameQuery.sect() exports at_war == true during active SectPolitics war")
	assert_eq(
		director.select_active_pool({"sect_key": "thien_xu", "at_war": bool(sv_war.get("at_war", false))}),
		"war",
		"active Sect War resolves 'war' music pool on the map"
	)

	# 3. `GameQuery.in_calamity()` reads active calamity world flags (pure read-only) & unlocks 3 Calamity tracks
	var state_before: String = JSON.stringify(s.to_dict(), "", false, true)
	assert_false(GameQuery.in_calamity(s), "fresh world starts with in_calamity == false")
	assert_eq(JSON.stringify(s.to_dict(), "", false, true), state_before, "GameQuery.in_calamity() is strictly read-only")

	# Scripted era crisis flags are strictly bounded to their trigger window [Y, Y+3] (never lock Calamity forever!)
	var orig_year: int = s.year
	ScriptedWorldEvents.set_world_flag(s.db, "ov_cr_1325_demonic_tide_surged", true)
	s.year = 1324
	assert_false(GameQuery.in_calamity(s), "scripted 1325 demonic tide does not activate before year 1325")
	s.year = 1325
	assert_true(GameQuery.in_calamity(s), "demonic tide world flag activates GameQuery.in_calamity() during 1325..1328")
	assert_eq(real_cat.tracks_for_pool("calamity").size(), 3, "all 3 Calamity OST tracks are present on disk")
	assert_eq(
		director.select_active_pool({"in_calamity": GameQuery.in_calamity(s), "at_war": true, "sect_key": "thien_xu"}),
		"calamity",
		"active Calamity selects 'calamity' pool over map war and sect_theme"
	)
	# Active FightScreen combat suppresses in_calamity so combat music wins during duels
	assert_eq(
		director.select_active_pool({"in_calamity": false, "at_war": true, "in_fight": true, "sect_key": "thien_xu"}),
		"war",
		"active combat selects 'war' pool when in_calamity is suppressed during in_fight"
	)
	s.year = 1329
	assert_false(GameQuery.in_calamity(s), "scripted 1325 demonic tide expires cleanly after year 1328")

	s.year = 1326
	ScriptedWorldEvents.set_world_flag(s.db, "ov_cr_1325_demonic_truce_held", true)
	assert_false(GameQuery.in_calamity(s), "demonic truce clears active calamity state even within window")
	s.year = orig_year

	ScriptedWorldEvents.set_world_flag(s.db, "custom_northern_calamity", true)
	assert_true(GameQuery.in_calamity(s), "dynamic '*calamity*' world flag activates GameQuery.in_calamity()")
	ScriptedWorldEvents.clear_world_flag(s.db, "custom_northern_calamity")
	assert_false(GameQuery.in_calamity(s), "clearing calamity flag restores in_calamity == false")

	s.shutdown()


func test_mp14_music_ab_crossfade_instant_combat_pause_menu_and_breakthrough_stinger() -> void:
	var gd: GameData = game_data()
	var cfg: Dictionary = (gd.file("audio_config") as Dictionary).duplicate(true)
	var mcfg: Dictionary = (cfg.get("music", {}) as Dictionary).duplicate(true)
	mcfg["fade_sec"] = 0.25
	mcfg["interrupt_fade_sec"] = 0.10
	mcfg["gap_min_sec"] = 0.0
	mcfg["gap_max_sec"] = 0.0
	cfg["music"] = mcfg

	var fake_files := {
		"res://assets/audio/music/map_peace": ["p1.ogg", "p2.ogg"],
		"res://assets/audio/music/war": ["w1.ogg", "w2.ogg"],
		"res://assets/audio/music/event_special": [
			"after_the_tribulation_rain.ogg",
			"dawn_of_a_new_realm.ogg",
		],
		"res://assets/audio/music/menu": ["crown_of_the_immortal_sea.ogg"],
		"res://assets/audio/music/sects/thien_xu": ["pivot_of_heaven.ogg"],
	}
	var fake_dirs := {
		"res://assets/audio/music/sects": ["thien_xu"],
	}
	var wav: AudioStreamWAV = _make_synthetic_wav(1.0)
	var cat := AudioCatalog.new(
		cfg,
		"",
		func(dir: String) -> Array: return Array(fake_files.get(dir, [])),
		func(dir: String) -> Array: return Array(fake_dirs.get(dir, [])),
		func(_path: String) -> AudioStream: return wav
	)

	var mgr: AudioManager = auto_free(AudioManager.new())
	add_child(mgr)
	mgr.configure(cfg)
	mgr.catalog = cat
	mgr.music.set_rng_seed(55)
	mgr.music.setup(cat, mcfg)

	assert_eq(mgr.music.player_count(), 2, "MusicDirector pre-allocates 2 A/B AudioStreamPlayers")
	assert_eq(mgr.music.active_slot(), 0, "starts on slot 0")

	# Start in peaceful sect context (FP-10: shares priority tier 0 between sect_theme and map_peace)
	var r0: Dictionary = mgr.update_music_context({"sect_key": "thien_xu", "in_menu": false})
	assert_eq(str(r0["action"]), "switch_immediate", "initial peaceful sect track starts immediately")
	var calm_pool: String = mgr.music.active_pool()
	assert_true(calm_pool in ["sect_theme", "map_peace"], "active pool is sect_theme or map_peace (got '%s')" % calm_pool)

	# Pause/Settings menu mid-game passes in_menu == false -> keeps active calm pool (NO Title hijack!)
	mgr.music.set_simulated_remaining_sec(20.0)
	var r_pause: Dictionary = mgr.update_music_context({"sect_key": "thien_xu", "in_menu": false})
	assert_eq(str(r_pause["action"]), "keep", "opening Pause/Settings keeps active soundtrack without Title hijack")
	assert_eq(mgr.music.active_pool(), calm_pool, "active calm pool remains active during Pause")

	# Map-level at_war (NOT in_fight) with <= 60s left still defers until phrase end
	var r_map_war: Dictionary = mgr.update_music_context({"sect_key": "thien_xu", "at_war": true, "in_fight": false})
	assert_eq(str(r_map_war["action"]), "defer_until_end", "map-level at_war obeys defer_until_end with 20s left")

	# Active FightScreen combat (in_fight == true) interrupts IMMEDIATELY via A/B crossfade even with 15s left!
	mgr.music.set_simulated_remaining_sec(15.0)
	var slot_before_fight: int = mgr.music.active_slot()
	var r_fight: Dictionary = mgr.update_music_context({"sect_key": "thien_xu", "at_war": true, "in_fight": true})
	assert_eq(str(r_fight["action"]), "interrupt_fade", "active combat (in_fight) interrupts calm music immediately")
	assert_eq(mgr.music.active_pool(), "war", "active pool switched immediately to 'war' for combat")
	assert_eq(mgr.music.active_slot(), 1 - slot_before_fight, "A/B crossfade alternates player slot (0 -> 1)")
	assert_true(mgr.music.is_crossfading(), "A/B crossfade tween is active while fading in/out")

	# Exiting active combat crossfades smoothly back to peaceful tier even with <= 60s remaining
	mgr.music.set_simulated_remaining_sec(18.0)
	var slot_before_exit: int = mgr.music.active_slot()
	var r_exit: Dictionary = mgr.update_music_context({"sect_key": "thien_xu", "at_war": false, "in_fight": false})
	assert_eq(str(r_exit["action"]), "long_fade", "leaving active fight crossfades back immediately without 60s war drum tail")
	assert_true(
		mgr.music.active_pool() in ["sect_theme", "map_peace"],
		"returned to calm sect_theme/map_peace tier after combat (got '%s')" % mgr.music.active_pool()
	)
	assert_eq(mgr.music.active_slot(), 1 - slot_before_exit, "A/B crossfade alternates slot again (1 -> 0)")

	# Realm Breakthrough stinger plays `dawn_of_a_new_realm` in `event_special`
	assert_true(mgr.trigger_breakthrough_stinger(10.0), "trigger_breakthrough_stinger returns true")
	assert_true(mgr.music.is_stinger_active(), "breakthrough stinger is active")
	assert_eq(mgr.music.active_pool(), "event_special", "breakthrough stinger switches to event_special pool")
	assert_eq(
		str(mgr.current_music_track().get("id", "")),
		"dawn_of_a_new_realm",
		"breakthrough stinger selects dawn_of_a_new_realm track"
	)

	# Clean exit tears down active crossfade tween and timers cleanly (zero orphans)
	remove_child(mgr)
	assert_false(mgr.music.is_crossfading(), "_exit_tree cancels active crossfade tween cleanly")


func test_mp13_ui_binder_alert_warn_orphaned_sfx_and_refining_failure_fix() -> void:
	var gd: GameData = game_data()
	var cfg: Dictionary = gd.file("audio_config") as Dictionary
	var wav: AudioStreamWAV = _make_synthetic_wav(0.25)
	var fake_files := {
		"res://assets/audio/ui": ["button_click.ogg", "tab_switch.ogg", "slider_tick.ogg", "alert_warn.ogg"],
		"res://assets/audio/sfx": [
			"craft_forge.ogg",
			"craft_pill.ogg",
			"craft_talisman.ogg",
			"beast_tame.ogg",
			"auction_bid.ogg",
			"auction_won.ogg",
			"achievement_unlock.ogg",
			"sfx_gp_setback.ogg",
			"sfx_gp_pledge.ogg",
			"sfx_gp_stage_complete.ogg",
		],
	}
	var cat := AudioCatalog.new(
		cfg,
		"",
		func(dir: String) -> Array: return Array(fake_files.get(dir, [])),
		func(_dir: String) -> Array: return [],
		func(_path: String) -> AudioStream: return wav
	)
	var mgr: AudioManager = auto_free(AudioManager.new())
	add_child(mgr)
	mgr.configure(cfg)
	mgr.catalog = cat
	mgr.cues.set_rng_seed(33)
	mgr.cues.setup(cat, cfg)

	var ui_played: Array[String] = []
	mgr.cues.ui_cue_played.connect(func(cid: String): ui_played.append(cid))

	# 1. Global UI control binder: Button, silent opt-out, TabBar, Slider (interactive vs programmatic), dynamic node_added
	var ui_root: Control = auto_free(Control.new())
	add_child(ui_root)
	var btn := Button.new()
	ui_root.add_child(btn)
	var silent_btn := Button.new()
	silent_btn.set_meta(AudioCueRouter.UI_AUDIO_SILENT_META, true)
	ui_root.add_child(silent_btn)
	var tabs := TabBar.new()
	tabs.add_tab("One")
	tabs.add_tab("Two")
	ui_root.add_child(tabs)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 100.0
	ui_root.add_child(slider)

	mgr.bind_ui_tree(ui_root)

	silent_btn.pressed.emit()
	assert_eq(ui_played.size(), 0, "button marked ui_audio_silent does not play button_click")

	btn.pressed.emit()
	assert_eq(ui_played, ["button_click"], "bound Button emits button_click on pressed")

	tabs.current_tab = 1
	assert_true(ui_played.has("tab_switch"), "bound TabBar emits tab_switch on tab change")

	# Programmatic slider update while unfocused OR merely focused (without drag or arrow keys) does NOT spam slider_tick
	slider.value = 30.0
	assert_false(ui_played.has("slider_tick"), "programmatic unfocused slider update does not spam slider_tick")
	slider.focus_mode = Control.FOCUS_ALL
	slider.grab_focus()
	slider.value = 45.0
	assert_false(ui_played.has("slider_tick"), "programmatic slider update while merely focused does not spam slider_tick")

	# User drag DOES emit slider_tick
	slider.drag_started.emit()
	slider.value = 65.0
	slider.drag_ended.emit(true)
	assert_true(ui_played.has("slider_tick"), "interactive dragged Slider emits slider_tick")

	# Dynamically added button after bind_ui_tree is auto-bound via SceneTree.node_added
	mgr.cues._last_button_ms = -1000
	var count_before_dyn: int = ui_played.size()
	var dyn_btn := Button.new()
	ui_root.add_child(dyn_btn)
	dyn_btn.pressed.emit()
	assert_eq(ui_played.size(), count_before_dyn + 1, "dynamically added Button is auto-bound")
	assert_eq(ui_played[-1], "button_click", "dynamically added Button plays button_click")

	# unbind_ui_tree() disconnects bound controls, clears metadata, and stops firing cues
	mgr.unbind_ui_tree()
	assert_false(btn.has_meta(AudioCueRouter._UI_AUDIO_BOUND_META), "unbind_ui_tree clears bound metadata on controls")
	mgr.cues._last_button_ms = -1000
	var count_after_unbind: int = ui_played.size()
	btn.pressed.emit()
	assert_eq(ui_played.size(), count_after_unbind, "pressing button after unbind_ui_tree does not emit cues")

	# Re-binding the same tree after unbind_ui_tree works cleanly (no stale meta blocking rebind)
	mgr.bind_ui_tree(ui_root)
	mgr.cues._last_button_ms = -1000
	btn.pressed.emit()
	assert_eq(ui_played.size(), count_after_unbind + 1, "re-binding UI tree after unbind works cleanly")
	mgr.unbind_ui_tree()

	# 2. AlertRow emits warning_alerts_appeared ONLY on newly appeared warning/blocking alerts
	var alert_row: AlertRow = auto_free(AlertRow.new())
	add_child(alert_row)
	var appeared_batches: Array = []
	alert_row.warning_alerts_appeared.connect(func(ids: Array[String]): appeared_batches.append(ids))
	alert_row.show_alerts([{"id": "opp_1", "group": "opportunity", "severity": "tip", "text": "Tip"}])
	assert_eq(appeared_batches.size(), 0, "opportunity-only alert does not trigger alert_warn")

	var warn_alert := {"id": "warn_hp", "group": "warning", "severity": "warn", "text": "Low health"}
	alert_row.show_alerts([warn_alert])
	assert_eq(appeared_batches.size(), 1, "newly appeared warning alert triggers warning_alerts_appeared")
	assert_eq(appeared_batches[0], ["warn_hp"], "warning_alerts_appeared carries new warning alert ID")

	# Re-showing same alert (e.g. locale refresh) does NOT re-trigger
	alert_row.show_alerts([warn_alert])
	assert_eq(appeared_batches.size(), 1, "unchanged warning alert does not double-chime")

	# 3. Orphaned gameplay SFX & Refining failure audio fix (Stage 4 bespoke cues: MP-37)
	assert_eq(AudioCueRouter.resolve_action_cues("hatch_beast", {"ok": true}), ["beast_tame"])
	assert_eq(AudioCueRouter.resolve_action_cues("hatch_insect", {"ok": true}), ["beast_tame"])
	assert_eq(AudioCueRouter.resolve_action_cues("multi_begin", {"ok": true}), ["sfx_talisman_brush_seal"])
	assert_eq(AudioCueRouter.resolve_action_cues("multi_step", {"ok": true}), ["sfx_talisman_brush_seal"])
	assert_eq(AudioCueRouter.resolve_action_cues("craft", {"ok": true}), ["craft_pill"])
	assert_eq(
		AudioCueRouter.resolve_action_cues(
			"auction_bid",
			{"ok": true, "player_id": "p1", "settlement": {"status": "sold", "winner_id": "p1"}}
		),
		["auction_won"],
		"winning auction lot resolves auction_won"
	)

	var cracked_cues: Array[String] = AudioCueRouter.resolve_action_cues(
		"custom_forge", {"ok": true, "outcome_kind": "cracked_billet"}
	)
	assert_false(cracked_cues.has("craft_forge"), "cracked_billet refining failure must NOT play craft_forge success chime")
	assert_eq(cracked_cues, ["sfx_refine_crack_fail"], "cracked_billet routes to bespoke refining crack cue")

	var safe_fail_cues: Array[String] = AudioCueRouter.resolve_action_cues(
		"tier_raise", {"ok": true, "outcome_kind": "safe_fail"}
	)
	assert_false(safe_fail_cues.has("craft_forge"), "safe_fail refining failure must NOT play craft_forge success chime")
	assert_eq(safe_fail_cues, ["sfx_refine_crack_fail"], "safe_fail routes to bespoke refining crack cue")

	var crit_cues: Array[String] = AudioCueRouter.resolve_action_cues(
		"custom_forge", {"ok": true, "outcome_kind": "crit"}
	)
	assert_eq(crit_cues, ["craft_forge", "achievement_unlock"], "refining crit plays forge + sparkle layer")


func test_mp26_dao_do_trade_sect_cues_pitch_jitter_and_fight_ambience_ducking() -> void:
	var gd: GameData = game_data()
	var cfg: Dictionary = (gd.file("audio_config") as Dictionary).duplicate(true)

	# 1. Đạo Đồ / Trade / Sect / Quest bespoke action mappings (upgraded in Stage 4 MP-37)
	assert_eq(AudioCueRouter.resolve_action_cues("tree_step", {"ok": true}), ["sfx_daodo_mark_allocate"])
	assert_eq(AudioCueRouter.resolve_action_cues("tree_mastery_apply", {"ok": true}), ["sfx_daodo_notable_unlock"])
	assert_eq(AudioCueRouter.resolve_action_cues("way_apply", {"ok": true}), ["sfx_way_unlock_guqin"])
	assert_eq(AudioCueRouter.resolve_action_cues("promote", {"ok": true}), ["sfx_sect_rank_bell"])
	assert_eq(AudioCueRouter.resolve_action_cues("join_sect", {"ok": true}), ["sfx_gp_pledge"])
	assert_eq(AudioCueRouter.resolve_action_cues("buy_bulk", {"ok": true}), ["sfx_trade_spirit_stones"])
	assert_eq(AudioCueRouter.resolve_action_cues("commit_barter", {"ok": true}), ["sfx_trade_spirit_stones"])
	assert_eq(AudioCueRouter.resolve_action_cues("quest_deliver", {"ok": true}), ["sfx_gp_stage_complete"])

	# 2. pitch_jitter configured in audio_config.json and applied by AudioCueRouter
	var ui_cues_cfg: Dictionary = (cfg.get("ui", {}) as Dictionary).get("cues", {}) as Dictionary
	var sfx_cues_cfg: Dictionary = (cfg.get("sfx", {}) as Dictionary).get("cues", {}) as Dictionary
	for ui_k in ["button_click", "tab_switch", "slider_tick", "window_open", "window_close"]:
		var jit: float = float((ui_cues_cfg.get(ui_k, {}) as Dictionary).get("pitch_jitter", 0.0))
		assert_true(jit >= 0.02 and jit <= 0.06, "UI cue '%s' has subtle pitch_jitter in [0.02, 0.06]" % ui_k)
	for sfx_k in ["turn_settle", "craft_forge", "craft_pill", "craft_talisman", "auction_bid"]:
		var jit_s: float = float((sfx_cues_cfg.get(sfx_k, {}) as Dictionary).get("pitch_jitter", 0.0))
		assert_true(jit_s >= 0.02 and jit_s <= 0.06, "SFX cue '%s' has subtle pitch_jitter in [0.02, 0.06]" % sfx_k)

	var amb_cfg: Dictionary = (cfg.get("ambience", {}) as Dictionary).duplicate(true)
	amb_cfg["fade_sec"] = 0.0
	cfg["ambience"] = amb_cfg

	var wav: AudioStreamWAV = _make_synthetic_wav(0.25)
	var fake_files := {
		"res://assets/audio/ui": ["button_click.ogg"],
		"res://assets/audio/ambience/map_default": ["amb_twilight_valley_stillness.ogg"],
	}
	var cat := AudioCatalog.new(
		cfg,
		"",
		func(dir: String) -> Array: return Array(fake_files.get(dir, [])),
		func(_dir: String) -> Array: return [],
		func(_path: String) -> AudioStream: return wav
	)
	var mgr: AudioManager = auto_free(AudioManager.new())
	add_child(mgr)
	mgr.configure(cfg)
	mgr.catalog = cat
	mgr.cues.set_rng_seed(909)
	mgr.cues.setup(cat, cfg)

	var seen_pitches: Dictionary = {}
	for _i in 6:
		assert_true(mgr.play_ui("button_click"), "button_click plays")
		var p: float = mgr.cues.last_played_pitch_scale()
		assert_true(p >= 0.959 and p <= 1.041, "button_click pitch stays within +/-0.04 jitter")
		seen_pitches[snappedf(p, 0.0001)] = true
	assert_true(seen_pitches.size() >= 3, "pitch_jitter produces varied pitch scales across repeated clicks")

	# 3. -6 dB fight ambience ducking attenuates active ambience player and restores cleanly
	assert_true(mgr.set_ambience("map_default"), "map_default ambience starts")
	var base_db: float = mgr.cues.active_ambience_volume_db()
	var active_p: AudioStreamPlayer = mgr.cues._ambience_players[mgr.cues._ambience_active_slot]
	assert_near(active_p.volume_db, base_db, 0.001, "unducked ambience starts at base target dB")

	mgr.set_ambience_duck_db(-6.0, 0.0)
	assert_near(mgr.current_ambience_duck_db(), -6.0, 0.001, "current_ambience_duck_db reports -6.0 dB")
	assert_near(active_p.volume_db, base_db - 6.0, 0.001, "active ambience player attenuated by -6.0 dB during fight")

	mgr.set_ambience_duck_db(0.0, 0.0)
	assert_near(mgr.current_ambience_duck_db(), 0.0, 0.001, "current_ambience_duck_db restores to 0.0 dB")
	assert_near(active_p.volume_db, base_db, 0.001, "active ambience player restores exact base volume after fight")

	# Ambience ducking mid-crossfade cancels the competing _ambience_tween cleanly (no race overwriting -6 dB duck)
	var fade_cfg: Dictionary = cfg.duplicate(true)
	var fade_amb: Dictionary = (fade_cfg.get("ambience", {}) as Dictionary).duplicate(true)
	fade_amb["fade_sec"] = 2.5
	fade_cfg["ambience"] = fade_amb
	var fade_mgr: AudioManager = auto_free(AudioManager.new())
	add_child(fade_mgr)
	fade_mgr.configure(fade_cfg)
	fade_mgr.catalog = cat
	fade_mgr.cues.setup(cat, fade_cfg)
	assert_true(fade_mgr.set_ambience("map_default"), "ambience starts with 2.5s crossfade")
	assert_true(
		fade_mgr.cues._ambience_tween != null and fade_mgr.cues._ambience_tween.is_valid(),
		"2.5s ambience crossfade tween is active"
	)
	fade_mgr.set_ambience_duck_db(-6.0, 0.0)
	assert_true(
		fade_mgr.cues._ambience_tween == null,
		"set_ambience_duck_db kills competing _ambience_tween so duck is not overwritten"
	)
	var duck_p: AudioStreamPlayer = fade_mgr.cues._ambience_players[fade_mgr.cues._ambience_active_slot]
	assert_near(
		duck_p.volume_db,
		fade_mgr.cues.active_ambience_volume_db() - 6.0,
		0.001,
		"active ambience player immediately reflects -6 dB duck after cancelling crossfade"
	)
