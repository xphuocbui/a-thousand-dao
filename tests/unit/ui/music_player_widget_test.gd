extends DaoTestSuite
## Deterministic unit tests for [MusicPlayerWidget] (`src/ui/audio/music_player_widget.gd`):
## 1. Initial expanded state, ADR-0005 zero built-in tooltips, a11y names, and live `music_track_started` updates.
## 2. Skip button invoking `AudioManager.skip_music()` and Play/Pause toggling `AudioManager.set_music_paused()`.
## 3. `-` / `+` buttons (0..100 clamping), HSlider, Mute toggle, and bidirectional `PlayerSettings` sync.
## 4. Collapse/expand pill toggle + collapsed hover tooltip showing current track.
## 5. `refresh_locale()` across `en` and `vi` with zero RNG draws or setting mutations.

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


func _make_harness() -> Dictionary:
	var gd: GameData = game_data()
	var wcfg: Dictionary = gd.file("ui_windows") as Dictionary
	var st := PlayerSettings.new(wcfg.get("settings", {}) as Dictionary, "")
	var loc := Loc.new(
		gd.file("l10n_config") as Dictionary,
		TranslationDomain.new(),
		Loc.DEFAULT_CATALOG_DIR,
		Loc.DEFAULT_OVERLAY_ROOT,
		gd
	)
	loc.set_locale("en")

	var cfg: Dictionary = (gd.file("audio_config") as Dictionary).duplicate(true)
	var mcfg: Dictionary = (cfg.get("music", {}) as Dictionary).duplicate(true)
	mcfg["fade_sec"] = 0.0
	mcfg["gap_min_sec"] = 0.0
	mcfg["gap_max_sec"] = 0.0
	cfg["music"] = mcfg

	var fake_files := {
		"res://assets/audio/music/map_peace": [
			"ascension_road.ogg",
			"rain_against_the_bamboo.ogg",
			"valley_of_lingering_snow.ogg",
		],
		"res://assets/audio/music/war": [
			"when_the_war_drums_rise.ogg",
		],
	}
	var wav: AudioStreamWAV = _make_synthetic_wav(1.0)
	var cat := AudioCatalog.new(
		cfg,
		"",
		func(dir: String) -> Array: return Array(fake_files.get(dir, [])),
		func(_dir: String) -> Array: return [],
		func(_path: String) -> AudioStream: return wav
	)

	var mgr: AudioManager = auto_free(AudioManager.new())
	add_child(mgr)
	mgr.configure(cfg, st)
	mgr.catalog = cat
	mgr.music.set_rng_seed(12345)
	mgr.music.setup(cat, mcfg)

	var widget: MusicPlayerWidget = auto_free(MusicPlayerWidget.new())
	add_child(widget)
	widget.configure(mgr, st, loc)

	return {"mgr": mgr, "settings": st, "loc": loc, "widget": widget}


func test_initial_state_and_live_track_updates() -> void:
	var h: Dictionary = _make_harness()
	var mgr: AudioManager = h["mgr"] as AudioManager
	var st: PlayerSettings = h["settings"] as PlayerSettings
	var loc: Loc = h["loc"] as Loc
	var widget: MusicPlayerWidget = h["widget"] as MusicPlayerWidget

	assert_true(widget.is_expanded(), "MusicPlayerWidget starts expanded by default")
	assert_eq(widget.current_track_title(), "Quiet", "shows localized idle label before any track starts")
	assert_eq(widget.volume_percent(), 80, "starts synced to default 80% music volume")
	assert_false(widget.is_muted(), "starts unmuted")

	# ADR-0005: zero built-in tooltip_text on root or any descendant control
	assert_eq(widget.tooltip_text, "", "root widget has zero built-in tooltip_text")
	for desc in widget.find_children("*", "Control", true, false):
		var c: Control = desc as Control
		assert_eq(c.tooltip_text, "", "descendant %s has zero built-in tooltip_text" % c.name)
	for ctrl_name in [
		"MusicToggleBtn",
		"MusicPlayPauseBtn",
		"MusicSkipBtn",
		"MusicMuteBtn",
		"MusicVolDownBtn",
		"MusicVolSlider",
		"MusicVolUpBtn",
	]:
		var ctrl: Control = widget.find_child(ctrl_name, true, false) as Control
		assert_true(ctrl != null, "%s exists" % ctrl_name)
		assert_true(ctrl.accessibility_name.strip_edges() != "", "%s has accessibility_name" % ctrl_name)
		assert_true(ctrl.has_meta(TooltipLayer.META), "%s registers TooltipLayer tip" % ctrl_name)

	# Starting playback emits music_track_started -> updates widget live
	mgr.update_music_context({})
	var tr_now: Dictionary = mgr.current_music_track()
	var expected_title: String = str(tr_now.get("title", ""))
	assert_true(expected_title != "", "AudioManager started a map_peace track")
	assert_eq(widget.current_track_title(), expected_title, "widget live-updates title on music_track_started")

	var track_lbl: Label = widget.find_child("MusicTrackLabel", true, false) as Label
	var tip_cb: Variant = track_lbl.get_meta(TooltipLayer.META)
	assert_true(tip_cb is Callable, "track label uses dynamic TooltipLayer callable")
	var tip_dict: Dictionary = (tip_cb as Callable).call(Vector2.ZERO) as Dictionary
	assert_eq(str(tip_dict.get("title", "")), expected_title, "tooltip shows full track title")
	assert_eq(str(tip_dict.get("fact", "")), "Playing", "tooltip shows Playing state")
	assert_true(str(tip_dict.get("summary", "")).contains("Peaceful Journey"), "tooltip shows localized pool name")

	# Configuring a fresh widget while a track is already playing initializes immediately
	var late_widget: MusicPlayerWidget = auto_free(MusicPlayerWidget.new())
	add_child(late_widget)
	late_widget.configure(mgr, st, loc)
	assert_eq(late_widget.current_track_title(), expected_title, "late-configured widget initializes from current_music_track()")


func test_skip_and_pause_resume_controls() -> void:
	var h: Dictionary = _make_harness()
	var mgr: AudioManager = h["mgr"] as AudioManager
	var widget: MusicPlayerWidget = h["widget"] as MusicPlayerWidget

	mgr.update_music_context({})
	var first_id: String = str(mgr.current_music_track().get("id", ""))
	var first_title: String = widget.current_track_title()
	assert_true(first_id != "", "initial track is playing")

	# Skip button triggers AudioManager.skip_music() and updates track title
	var skip_btn: Button = widget.find_child("MusicSkipBtn", true, false) as Button
	skip_btn.pressed.emit()
	var second_id: String = str(mgr.current_music_track().get("id", ""))
	var second_title: String = str(mgr.current_music_track().get("title", ""))
	assert_true(second_id != "" and second_id != first_id, "Skip button advances to a new track")
	assert_eq(widget.current_track_title(), second_title, "track label updates to skipped track")
	assert_true(widget.current_track_title() != first_title, "displayed title changed after skip")

	# Play / Pause button pauses and resumes AudioManager
	var pp_btn: Button = widget.find_child("MusicPlayPauseBtn", true, false) as Button
	assert_false(mgr.is_music_paused(), "music starts unpaused")
	pp_btn.pressed.emit()
	assert_true(mgr.is_music_paused(), "clicking Play/Pause pauses music")
	assert_eq(widget.current_track_title(), "Paused — %s" % second_title, "paused readout includes current title")
	assert_eq(pp_btn.accessibility_name, "Resume music", "Play/Pause a11y label switches to Resume")

	pp_btn.pressed.emit()
	assert_false(mgr.is_music_paused(), "clicking Play/Pause again resumes music")
	assert_eq(widget.current_track_title(), second_title, "resuming restores track title")
	assert_eq(pp_btn.accessibility_name, "Pause music", "Play/Pause a11y label restores to Pause")


func test_volume_buttons_slider_mute_and_bidirectional_settings_sync() -> void:
	var h: Dictionary = _make_harness()
	var st: PlayerSettings = h["settings"] as PlayerSettings
	var widget: MusicPlayerWidget = h["widget"] as MusicPlayerWidget

	var down_btn: Button = widget.find_child("MusicVolDownBtn", true, false) as Button
	var up_btn: Button = widget.find_child("MusicVolUpBtn", true, false) as Button
	var slider: HSlider = widget.find_child("MusicVolSlider", true, false) as HSlider
	var pct_lbl: Label = widget.find_child("MusicVolPctLabel", true, false) as Label
	var mute_btn: Button = widget.find_child("MusicMuteBtn", true, false) as Button
	var music_idx: int = AudioServer.get_bus_index(&"Music")
	var master_idx: int = AudioServer.get_bus_index(&"Master")

	# Decrement via `-` button (80 -> 70)
	down_btn.pressed.emit()
	assert_eq(int(st.value("audio_music")), 70, "`-` decrements audio_music by 10")
	assert_near(slider.value, 70.0, 0.001, "slider reflects 70")
	assert_eq(pct_lbl.text, "70%", "percentage label reflects 70%")
	assert_near(
		AudioServer.get_bus_volume_db(music_idx),
		AudioBusController.percent_to_db(70.0),
		0.05,
		"Music bus synced to 70%"
	)

	# Clamp at 0%
	for _i in 10:
		down_btn.pressed.emit()
	assert_eq(int(st.value("audio_music")), 0, "`-` clamps at 0")
	assert_near(slider.value, 0.0, 0.001, "slider clamped at 0")
	assert_eq(pct_lbl.text, "0%", "percentage label clamped at 0%")

	# Increment via `+` button and clamp at 100%
	up_btn.pressed.emit()
	assert_eq(int(st.value("audio_music")), 10, "`+` increments audio_music by 10")
	st.set_value("audio_music", 95)
	up_btn.pressed.emit()
	assert_eq(int(st.value("audio_music")), 100, "`+` clamps at 100")
	assert_near(slider.value, 100.0, 0.001, "slider clamped at 100")
	assert_eq(pct_lbl.text, "100%", "percentage label clamped at 100%")

	# Dragging HSlider updates PlayerSettings and Music bus
	slider.value = 42.0
	assert_eq(int(st.value("audio_music")), 42, "slider updates PlayerSettings audio_music")
	assert_eq(pct_lbl.text, "42%", "slider updates readout label")
	assert_near(
		AudioServer.get_bus_volume_db(music_idx),
		AudioBusController.percent_to_db(42.0),
		0.05,
		"slider updates Music bus live"
	)

	# External PlayerSettings change updates widget bidirectionally (Settings <-> HUD)
	st.set_value("audio_music", 25)
	st.set_value("audio_mute", true)
	assert_near(slider.value, 25.0, 0.001, "external audio_music change updates slider")
	assert_eq(pct_lbl.text, "25%", "external audio_music change updates readout")
	assert_true(mute_btn.button_pressed, "external audio_mute=true updates mute toggle")
	assert_true(widget.is_muted(), "widget reflects muted state")
	assert_true(AudioServer.is_bus_mute(master_idx), "Master bus muted")

	# Toggling Mute button on HUD updates PlayerSettings and unmutes Master bus
	mute_btn.button_pressed = false
	assert_false(bool(st.value("audio_mute")), "HUD mute toggle updates PlayerSettings audio_mute")
	assert_false(AudioServer.is_bus_mute(master_idx), "Master bus unmuted")


func test_collapse_expand_toggle_and_tooltip() -> void:
	var h: Dictionary = _make_harness()
	var mgr: AudioManager = h["mgr"] as AudioManager
	var widget: MusicPlayerWidget = h["widget"] as MusicPlayerWidget

	mgr.update_music_context({})
	var title: String = widget.current_track_title()
	var events: Array[bool] = []
	widget.layout_changed.connect(func(exp: bool): events.append(exp))

	var toggle_btn: Button = widget.find_child("MusicToggleBtn", true, false) as Button
	var track_lbl: Control = widget.find_child("MusicTrackLabel", true, false) as Control
	var vol_row: Control = widget.find_child("MusicVolumeRow", true, false) as Control

	assert_true(widget.is_expanded(), "starts expanded")
	assert_near(widget.preferred_width(), MusicPlayerWidget.EXPANDED_WIDTH, 0.01, "expanded preferred_width")
	assert_true(track_lbl.visible and vol_row.visible, "controls visible when expanded")

	# Collapse to compact pill
	toggle_btn.pressed.emit()
	assert_false(widget.is_expanded(), "collapses on click")
	assert_near(widget.preferred_width(), MusicPlayerWidget.COLLAPSED_SIZE, 0.01, "collapsed preferred_width")
	assert_false(track_lbl.visible, "track label hidden when collapsed")
	assert_false(vol_row.visible, "volume row hidden when collapsed")
	assert_eq(events, [false], "layout_changed emitted false on collapse")

	# Collapsed hover tooltip shows current song and expand hint
	var tip_cb: Callable = toggle_btn.get_meta(TooltipLayer.META) as Callable
	var collapsed_tip: Dictionary = tip_cb.call(Vector2.ZERO) as Dictionary
	assert_eq(str(collapsed_tip.get("title", "")), title, "collapsed tooltip shows current song title")
	assert_true(str(collapsed_tip.get("summary", "")).contains("Expand music player"), "collapsed tooltip hints expand")

	# Expand again
	toggle_btn.pressed.emit()
	assert_true(widget.is_expanded(), "expands again on second click")
	assert_true(track_lbl.visible and vol_row.visible, "controls restored when expanded")
	assert_eq(events, [false, true], "layout_changed emitted true on expand")


func test_refresh_locale_switches_en_and_vi_cleanly() -> void:
	var h: Dictionary = _make_harness()
	var mgr: AudioManager = h["mgr"] as AudioManager
	var loc: Loc = h["loc"] as Loc
	var widget: MusicPlayerWidget = h["widget"] as MusicPlayerWidget

	var pp_btn: Button = widget.find_child("MusicPlayPauseBtn", true, false) as Button
	var skip_btn: Button = widget.find_child("MusicSkipBtn", true, false) as Button
	var mute_btn: Button = widget.find_child("MusicMuteBtn", true, false) as Button
	var track_lbl: Label = widget.find_child("MusicTrackLabel", true, false) as Label

	# Idle in Vietnamese
	loc.set_locale("vi")
	widget.refresh_locale()
	assert_eq(widget.current_track_title(), "Yên tĩnh", "idle readout localizes to Vietnamese")
	assert_eq(pp_btn.accessibility_name, "Tạm dừng nhạc", "pause button a11y localizes to Vietnamese")
	assert_eq(skip_btn.accessibility_name, "Chuyển bài", "skip button a11y localizes to Vietnamese")
	assert_eq(mute_btn.accessibility_name, "Tắt âm thanh", "mute button a11y localizes to Vietnamese")

	# Playing + Paused in Vietnamese
	mgr.update_music_context({})
	var title: String = str(mgr.current_music_track().get("title", ""))
	var tip_vi: Dictionary = (track_lbl.get_meta(TooltipLayer.META) as Callable).call(Vector2.ZERO) as Dictionary
	assert_eq(str(tip_vi.get("fact", "")), "Đang phát", "playing tooltip state localizes to Vietnamese")
	assert_true(str(tip_vi.get("summary", "")).contains("Du hành thanh bình"), "pool name localizes to Vietnamese")

	pp_btn.pressed.emit()
	assert_eq(widget.current_track_title(), "Tạm dừng — %s" % title, "paused track line localizes to Vietnamese")

	# Switch back to English
	loc.set_locale("en")
	widget.refresh_locale()
	assert_eq(widget.current_track_title(), "Paused — %s" % title, "paused track line restores to English")
	assert_eq(skip_btn.accessibility_name, "Skip track", "skip button a11y restores to English")
