extends DaoTestSuite
## Stage 3A Front Door, Ergonomics, Accessibility & Succession Chrome tests (`MP-10`, `MP-12`, `MP-20`, `MP-33`).
## Verifies Title Screen mode, Gender & `Tự Định` custom birth round-trip into `GameSession.new_game`,
## clean Year-1200 chronicle (zero raw Power Rankings counts), Settings polish & Display Mode persistence,
## `OnboardingHintBanner` workshop/FightPrep/720p suppression rules, full `_apply_accessibility()` coverage,
## and post-death `SuccessionScreen` chrome (`← Back to map` + alive Z1 vitals hidden).

const _MapScreen := preload("res://src/ui/greybox/map_screen.gd")


static func _find(root: Node, node_name: String) -> Node:
	return root.find_child(node_name, true, false)


static func _assert_no_builtin_tooltips(suite: Object, root: Node, label: String) -> void:
	for desc in root.find_children("*", "Control", true, false):
		var c: Control = desc as Control
		suite.assert_eq(c.tooltip_text, "", "%s: ADR-0005 zero built-in tooltip_text on %s" % [label, c.name])


func test_title_screen_mode_buttons_signals_version_and_esc() -> void:
	var gd: GameData = game_data()
	var wcfg: Dictionary = gd.file("ui_windows") as Dictionary
	var m: GameMenu = auto_free(GameMenu.new())
	m.configure(wcfg)
	m.loc = TestFixtures.test_loc("en", gd)
	m.settings = PlayerSettings.new(wcfg.get("settings", {}), "")
	m.saves = [
		{
			"slot": "latest_run",
			"name": "Lâm Phong",
			"date": "Xuân 1205",
			"realm": "Trúc Cơ",
			"time": "12:00",
			"ok": true,
		}
	]
	add_child(m)

	# With latest save: Continue Latest Save is shown and emits slot
	m.open_title_screen(true, m.saves[0])
	assert_true(m.is_title_screen(), "open_title_screen sets is_title_screen() == true")
	assert_eq(m.page(), "title", "Title screen opens on 'title' page")
	var cont_btn: Button = _find(m, "TitleContinue") as Button
	var new_btn: Button = _find(m, "TitleNewLife") as Button
	var load_btn: Button = _find(m, "TitleLoad") as Button
	var codex_btn: Button = _find(m, "TitleCodex") as Button
	var lang_opt: OptionButton = _find(m, "TitleLanguageOption") as OptionButton
	var set_btn: Button = _find(m, "TitleSettings") as Button
	var quit_btn: Button = _find(m, "TitleQuit") as Button
	assert_true(cont_btn != null and cont_btn.visible, "TitleContinue button present when save exists")
	assert_true(new_btn != null and load_btn != null and codex_btn != null, "Title primary buttons present")
	assert_true(lang_opt != null and set_btn != null and quit_btn != null, "Title language/settings/quit present")
	assert_false(m._close.visible, "Close [x] button hidden on Title landing page")
	assert_false(m._copy.visible, "Copy seed button hidden on Title screen")

	var ver_tag: String = GameMenu.app_version_tag()
	assert_true(ver_tag.begins_with("v"), "app_version_tag reads project.godot version (%s)" % ver_tag)
	assert_true(m._footer.text.contains(ver_tag), "Title footer displays version tag (%s)" % m._footer.text)

	var cont_slots: Array[String] = []
	var codex_hits: Array[bool] = []
	m.continue_latest_requested.connect(func(sl: String): cont_slots.append(sl))
	m.codex_requested.connect(func(): codex_hits.append(true))
	cont_btn.pressed.emit()
	assert_eq(cont_slots, ["latest_run"], "TitleContinue emits continue_latest_requested with latest slot")
	codex_btn.pressed.emit()
	assert_eq(codex_hits, [true], "TitleCodex emits codex_requested")

	# Subpage navigation + Esc stays inside Title mode
	set_btn.pressed.emit()
	assert_eq(m.page(), "settings", "Settings opens from Title")
	assert_true(m.is_title_screen(), "is_title_screen remains true while browsing Title subpages")
	m.back_or_close()
	assert_eq(m.page(), "title", "Esc from Title subpage returns to Title")
	m.back_or_close()
	assert_true(m.visible and m.is_title_screen(), "Esc on Title landing does not close into sessionless void")
	_assert_no_builtin_tooltips(self, m, "GameMenu(title)")

	# Without latest save: Continue omitted, New Life is primary
	m.saves = []
	m.open_title_screen(false, {})
	assert_true(_find(m, "TitleContinue") == null, "TitleContinue hidden when no save exists")
	assert_eq((_find(m, "TitleNewLife") as Button).theme_type_variation, &"CommitButton", "TitleNewLife promoted when no save")

	# Opening normal in-game menu clears Title mode
	m.open_menu("menu")
	assert_false(m.is_title_screen(), "open_menu clears is_title_screen()")


func test_gender_and_tu_dinh_customizer_round_trip_and_clean_year_1200_chronicle() -> void:
	var gd: GameData = game_data()
	var wcfg: Dictionary = gd.file("ui_windows") as Dictionary
	var m: GameMenu = auto_free(GameMenu.new())
	m.configure(wcfg)
	m.loc = TestFixtures.test_loc("en", gd)
	m.settings = PlayerSettings.new(wcfg.get("settings", {}), "")
	add_child(m)
	m.open_menu("new_game")

	# Updated 2-step Thiên Kiếp copy replaces stale 3-wave Hóa Thần gauntlet copy
	var tk_on: Button = _find(m, "NewTribulation_on") as Button
	assert_true(tk_on != null, "NewTribulation_on exists")
	assert_true(tk_on.text.contains("2-step"), "2-step Thiên Kiếp label present (%s)" % tk_on.text)
	assert_false(tk_on.text.contains("3-wave"), "Stale 3-wave copy replaced")

	# Painted Origin cards keep NewOrigin_<id> button contract
	for oid in ["tan_tu", "tong_mon", "gia_toc"]:
		assert_true(_find(m, "NewOriginCard_" + oid) != null, "Painted OriginCard_%s rendered" % oid)
		assert_true(_find(m, "NewOrigin_" + oid) != null, "NewOrigin_%s button preserved" % oid)

	# Select Female, Tong Mon, Self-made (Tự Định), customize Thiên Phú + Linh Căn + Variants
	(_find(m, "NewGender_female") as Button).pressed.emit()
	assert_eq(m.selected_gender(), "female", "Gender picker switches to female")
	(_find(m, "NewOrigin_tong_mon") as Button).pressed.emit()
	(_find(m, "NewBirth_tu_dinh") as Button).pressed.emit()
	assert_true(_find(m, "CustomBirthPanel") != null, "Tự Định customizer panel mounts when Self-made selected")

	m.set_custom_stat("ngo_tinh", 92)
	m.set_custom_stat("can_cot", 88)
	m.set_custom_element("hoa", true, 90)
	m.set_custom_element("kim", true, 85)
	m.set_custom_element("moc", false)
	# Thunder (hoa+kim) and Wind (innate) qualify; Ice (requires thuy) does not
	var btn_loi: Button = _find(m, "CustomVariant_loi") as Button
	var btn_bang: Button = _find(m, "CustomVariant_bang") as Button
	assert_true(btn_loi != null and not btn_loi.disabled, "Thunder variant enabled when Fire+Metal selected")
	assert_true(btn_bang != null and btn_bang.disabled, "Ice variant disabled without Water")
	m.set_custom_variant("loi", true)
	m.set_custom_variant("phong", true)
	m.set_custom_variant("bang", true)  # rejected silently
	_assert_no_builtin_tooltips(self, m, "GameMenu(new_game tu_dinh)")

	var got: Array = []
	m.new_game_requested.connect(func(sp: Dictionary): got.append(sp))
	(_find(m, "StartNewGame") as Button).pressed.emit()
	assert_eq(got.size(), 1, "New Game emitted custom spec")
	var spec: Dictionary = got[0] as Dictionary
	assert_eq(str(spec.get("gender", "")), "female", "spec carries gender=female")
	assert_eq(str(spec.get("mode", "")), "custom", "spec carries mode=custom")
	assert_true(bool(spec.get("defer_perk_pick", false)), "spec carries defer_perk_pick=true")
	assert_eq(int(Dictionary(spec.get("thien_phu", {})).get("ngo_tinh", 0)), 92, "spec carries custom ngo_tinh")
	assert_eq(int(Dictionary(spec.get("purities", {})).get("hoa", 0)), 90, "spec carries custom hoa purity")
	assert_true(Array(spec.get("variants", [])).has("loi"), "spec carries qualifying variant loi")
	assert_false(Array(spec.get("variants", [])).has("bang"), "spec rejects ineligible variant bang")

	# Round-trip emitted spec directly into GameSession.new_game()
	var s: GameSession = track_session(GameSession.new(TestFixtures.small_game_data(), null))
	s.ratings_background = false
	var res: Dictionary = s.new_game(77, spec)
	assert_true(bool(res.get("ok", false)), "GameSession.new_game accepts custom GameMenu spec")
	assert_eq(s.player.gender, "female", "Player created with female gender")
	assert_eq(s.player.birth_mode, "tu_dinh", "Player created in tu_dinh birth_mode")
	assert_eq(s.player.origin, "tong_mon", "Player created with tong_mon origin")
	assert_eq(s.player.base_stat("ngo_tinh"), 92, "Custom ngo_tinh round-tripped cleanly")
	assert_eq(s.player.base_stat("can_cot"), 88, "Custom can_cot round-tripped cleanly")
	assert_near(float(s.player.linh_can.elements.get("hoa", 0.0)), 90.0, 0.01, "Custom hoa purity round-tripped")
	assert_near(float(s.player.linh_can.elements.get("kim", 0.0)), 85.0, 0.01, "Custom kim purity round-tripped")
	assert_false(s.player.linh_can.elements.has("moc"), "Unchecked moc omitted from custom Linh Căn")
	assert_true(s.player.linh_can.variants.has("loi"), "Custom Thunder variant round-tripped")
	assert_true(s.player.linh_can.variants.has("phong"), "Custom Wind variant round-tripped")
	assert_false(s.pending_perk_offer.is_empty(), "defer_perk_pick queued birth perk offer")

	# Clean Year-1200 chronicle: no raw Power Rankings / worldgen debug counts
	var joined: String = "\n".join(Array(res.get("lines", [])).map(func(x): return str(x)))
	assert_true(joined.contains("1200"), "Opening chronicle includes Year 1200 (%s)" % joined)
	assert_true(joined.contains(s.player.name), "Opening chronicle names the player")
	assert_false(joined.contains("Power Rankings:"), "Opening chronicle strips raw Power Rankings debug line")
	assert_false(joined.contains("coarse panels"), "Opening chronicle strips coarse panels debug count")
	assert_false(joined.contains("precomputed cast"), "Opening chronicle strips precomputed cast debug count")
	assert_false(joined.contains("recorded events"), "Opening chronicle strips raw DB table count")
	s.shutdown()

	# SuccessionScreen Tự Định customizer emits custom payload too
	var ss: SuccessionScreen = auto_free(SuccessionScreen.new())
	ss.loc = TestFixtures.test_loc("en", gd)
	add_child(ss)
	ss.show_view(
		{
			"status": KarmicRules.STATUS_SUCCESSION,
			"mode": KarmicRules.MODE_CONTINUE,
			"epitaph": "A long life ends.",
			"karma": 4,
			"karma_earned": 4,
			"birth_mode": "thien_dinh",
			"heirs": [],
			"lineage": {"sect_id": "", "sect_alive": false, "clan_available": false, "cost": 3, "affordable": true},
			"origins": [{"id": "tan_tu", "name": "Tán tu", "desc": "Loose cultivator."}],
		},
		"",
		false
	)
	ss.set_rebirth_birth_mode("tu_dinh")
	ss.set_rebirth_gender("female")
	ss.set_custom_stat("dao_tam", 84)
	ss.set_custom_element("thuy", true, 78)
	ss.set_custom_element("moc", false)
	ss.set_custom_variant("bang", true)
	assert_true(ss.select_rebirth_origin("tan_tu"), "Selected rebirth origin")
	var r_emitted: Array = []
	ss.rebirth_chosen.connect(func(opts: Dictionary): r_emitted.append(opts))
	assert_true(ss.confirm_selection(), "SuccessionScreen confirmed custom rebirth")
	assert_eq(r_emitted.size(), 1)
	var ropts: Dictionary = r_emitted[0] as Dictionary
	assert_eq(str(ropts.get("gender", "")), "female", "Succession rebirth emits female gender")
	assert_eq(int(Dictionary(ropts.get("thien_phu", {})).get("dao_tam", 0)), 84, "Succession rebirth emits custom dao_tam")
	assert_eq(int(Dictionary(ropts.get("purities", {})).get("thuy", 0)), 78, "Succession rebirth emits custom thuy purity")
	assert_true(Array(ropts.get("variants", [])).has("bang"), "Succession rebirth emits qualifying Ice variant")


func test_display_mode_persistence_audio_icons_and_settings_height_clamp() -> void:
	var gd: GameData = game_data()
	var wcfg: Dictionary = gd.file("ui_windows") as Dictionary
	var sdefs: Dictionary = wcfg.get("settings", {}) as Dictionary

	# Display mode & VSync persistence + clamping
	var cfg_path := "user://test_s3a_display_%d.cfg" % Time.get_ticks_usec()
	var ps := PlayerSettings.new(sdefs, cfg_path)
	assert_eq(str(ps.value("window_mode")), "fullscreen", "window_mode defaults to fullscreen")
	assert_eq(ps.value("vsync"), true, "vsync defaults to true")
	assert_eq(str(ps.set_value("window_mode", "borderless")), "borderless", "borderless accepted")
	assert_eq(ps.set_value("vsync", false), false, "vsync=false accepted")
	assert_eq(str(ps.set_value("window_mode", "invalid_mode")), "fullscreen", "invalid window_mode falls back to fullscreen")
	ps.set_value("window_mode", "windowed")
	var reloaded := PlayerSettings.new(sdefs, cfg_path)
	assert_eq(str(reloaded.value("window_mode")), "windowed", "window_mode persists across reload")
	assert_eq(reloaded.value("vsync"), false, "vsync persists across reload")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(cfg_path))

	# resolve_window_mode headless skip + mode mapping
	assert_eq(_MapScreen.resolve_window_mode("fullscreen", PackedStringArray(), true), -1, "headless/test skips window mode")
	assert_eq(
		_MapScreen.resolve_window_mode("fullscreen", PackedStringArray(), false),
		DisplayServer.WINDOW_MODE_FULLSCREEN,
		"fullscreen maps to WINDOW_MODE_FULLSCREEN"
	)
	assert_eq(
		_MapScreen.resolve_window_mode("borderless", PackedStringArray(), false),
		DisplayServer.WINDOW_MODE_MAXIMIZED,
		"borderless maps to WINDOW_MODE_MAXIMIZED"
	)
	assert_eq(
		_MapScreen.resolve_window_mode("windowed", PackedStringArray(), false),
		DisplayServer.WINDOW_MODE_WINDOWED,
		"windowed maps to WINDOW_MODE_WINDOWED"
	)
	assert_eq(
		_MapScreen.resolve_window_mode("fullscreen", PackedStringArray(["--windowed"]), false),
		DisplayServer.WINDOW_MODE_WINDOWED,
		"--windowed CLI flag overrides fullscreen"
	)

	# All 6 audio settings use proper distinct non-sym_event icons
	for ak in ["audio_mute", "audio_master", "audio_music", "audio_ambience", "audio_sfx", "audio_ui"]:
		var sym_id: String = str(GameMenu.SETTING_ICONS.get(ak, ""))
		assert_true(sym_id != "sym_event", "%s no longer uses sym_event" % ak)
		assert_true(UiSymbols.tex(sym_id) != null, "%s icon '%s' resolves to a valid texture" % [ak, sym_id])

	# Settings modal height clamps cleanly inside [74, H - 68] at 720p, 900p, and 1080p
	var built: Dictionary = RosewoodTheme.build(gd.file("ui_hud").get("theme", {}), {}, "paper")
	var stage: CenterContainer = auto_free(CenterContainer.new())
	add_child(stage)
	var m := GameMenu.new()
	m.theme = built.theme
	m.theme_type_variation = &"WindowPanel"
	m.configure(wcfg)
	m.loc = TestFixtures.test_loc("en", gd)
	m.settings = PlayerSettings.new(sdefs, "")
	m.footer_text = "World seed 7 · Xuân, year 1200"
	m.seed_text = "7"
	stage.add_child(m)
	m.open_menu("settings")

	assert_true(_find(m, "Option_window_mode") != null, "Option_window_mode rendered in Settings")
	assert_true(_find(m, "Setting_vsync") != null, "Setting_vsync rendered in Settings")
	var hk_row: Control = _find(m, "Setting_letter_hotkeys") as Control
	var hk_txt: String = ""
	for ch in hk_row.get_children():
		if ch is Label:
			hk_txt += (ch as Label).text
	assert_false(hk_txt.contains("(Q and V stay on)"), "Misleading (Q and V stay on) copy replaced")

	for vp_sz in [Vector2(1280, 720), Vector2(1600, 900), Vector2(1920, 1080)]:
		stage.size = vp_sz
		m.fit_height(vp_sz.y)
		for _f in 3:
			await get_tree().process_frame
		var top_y: float = m.global_position.y
		var bot_y: float = top_y + m.size.y
		assert_true(top_y >= 72.0, "Settings top (%.1f) clears Z1 at %.0fp" % [top_y, vp_sz.y])
		assert_true(bot_y <= vp_sz.y - 64.0, "Settings bottom (%.1f) clears Z4 at %.0fp" % [bot_y, vp_sz.y])


func test_hint_banner_workshop_rules_accessibility_propagation_and_succession_chrome() -> void:
	var gd: GameData = TestFixtures.small_game_data()
	var s: GameSession = track_session(GameSession.new(gd, null))
	s.ratings_background = false
	s.new_game(11, {"mode": "roll", "name": "TestCultivator", "gender": "male", "origin": "tan_tu"})
	var ms: Control = auto_free(_MapScreen.new())
	ms.gd = gd
	ms.session = s
	ms.open_title_on_boot = false
	add_child(ms)
	for _f in 3:
		await get_tree().process_frame

	# 1. Headless never opens title screen on boot
	assert_false(ms._should_open_title_on_boot(), "Headless / injected session never forces Title overlay on boot")

	# 2. MP-12: OnboardingHintBanner allowed on workshop full screens & FightPrepOverlay, suppressed on tribulation/succession
	ms._centre.hide_window()
	ms._open_full("abode")
	assert_false(ms._is_hint_banner_suppressed(), "Hint banner allowed on Abode workshop full screen")
	ms._open_full("dao_do")
	assert_false(ms._is_hint_banner_suppressed(), "Hint banner allowed on Đạo Đồ workshop full screen")
	ms._open_full("refining")
	assert_false(ms._is_hint_banner_suppressed(), "Hint banner allowed on Refining workshop full screen")
	ms._open_full("talismans")
	assert_false(ms._is_hint_banner_suppressed(), "Hint banner allowed on Talismans workshop full screen")

	# 2b. R3-P3-08: Automatic music track changes push 0 toasts to ToastStack
	ms._toast_stack.clear_all()
	ms._on_music_track_started({"id": "bgm_spring_01", "title": "Spring Mountain Wind", "pool": "map"})
	ms._on_music_track_started({"id": "bgm_succession", "title": "Elegy of Dust", "pool": "succession"})
	assert_eq(ms._toast_stack.visible_count(), 0, "R3-P3-08: _on_music_track_started pushes 0 visible toasts to ToastStack")
	assert_eq(ms._toast_stack.deferred_count(), 0, "R3-P3-08: _on_music_track_started queues 0 deferred toasts to ToastStack")

	# 2c. R3-P2-01: _is_hint_relevant_to_full_screen scopes workbench hints cleanly
	assert_false(
		ms._is_hint_relevant_to_full_screen("refining", "hint_first_dao_do_point"),
		"R3-P2-01: Refining blocks unrelated global hint_first_dao_do_point"
	)
	assert_false(
		ms._is_hint_relevant_to_full_screen("talismans", "hint_first_dao_do_point"),
		"R3-P2-01: Talismans blocks unrelated global hint_first_dao_do_point"
	)
	assert_false(
		ms._is_hint_relevant_to_full_screen("dao_do", "hint_first_dao_do_point"),
		"R3-P2-01: Đạo Đồ blocks unrelated global hint_first_dao_do_point while open"
	)
	assert_true(
		ms._is_hint_relevant_to_full_screen("abode", "hint_first_abode"),
		"R3-P2-01: Abode allows screen-relevant hint_first_abode"
	)
	ms._open_full("refining")
	ms._hint_banner.show_hint({"id": "hint_first_dao_do_point", "text": "Open Đạo Đồ to spend a point."})
	ms._update_hint_banner_visibility()
	assert_false(ms._hint_banner.visible, "R3-P2-01: unrelated global hint stays hidden while Refining is open")
	ms._open_full("abode")
	ms._hint_banner.show_hint({"id": "hint_first_abode", "text": "Welcome to your Cave Abode."})
	ms._update_hint_banner_visibility()
	assert_true(ms._hint_banner.visible, "R3-P2-01: hint_first_abode displays while Abode is open")
	ms._hint_banner.clear_hint()

	ms._open_full_fixture("tribulation", {"mode": "confirm", "preview": {"active": true, "waves": []}})
	assert_true(ms._is_hint_banner_suppressed(), "Hint banner suppressed on Tribulation full screen")

	# 3. MP-33: Post-death SuccessionScreen hides `← Back to map` and alive Z1 vitals; closing restores them
	ms._open_full_fixture(
		"succession",
		{
			"status": KarmicRules.STATUS_SUCCESSION,
			"mode": KarmicRules.MODE_CONTINUE,
			"epitaph": "End of a life.",
			"karma": 3,
			"karma_earned": 3,
			"heirs": [],
			"lineage": {"sect_id": "", "sect_alive": false, "clan_available": false, "cost": 3, "affordable": true},
			"origins": [{"id": "tan_tu", "name": "Tán tu", "desc": "Loose cultivator."}],
		}
	)
	assert_true(ms._is_hint_banner_suppressed(), "Hint banner suppressed on Succession screen")
	assert_false(ms._z1_boxes.visible, "MP-33: alive Z1 vitals hidden while post-death SuccessionScreen is open")
	if ms._full.has_method("is_back_visible"):
		assert_false(bool(ms._full.call("is_back_visible")), "MP-33: Back to map hidden on post-death SuccessionScreen")
	ms._close_full()
	assert_true(ms._z1_boxes.visible, "MP-33: alive Z1 vitals restored after closing SuccessionScreen")
	if ms._full.has_method("is_back_visible"):
		assert_true(bool(ms._full.call("is_back_visible")), "MP-33: Back to map restored after closing SuccessionScreen")

	# 4. MP-20: _apply_accessibility propagates globally to UiSymbols and all previously missed windows
	ms._apply_accessibility(true, true)
	assert_true(UiSymbols.is_colourblind(), "MP-20: UiSymbols global colourblind toggled ON")
	assert_true(ms._tips.colourblind, "MP-20: TooltipLayer colourblind set")
	assert_true(ms._abode_screen.reduced_motion, "MP-20: AbodeScreen reduced_motion set")
	assert_true(ms._tribulation_screen.reduced_motion, "MP-20: TribulationScreen reduced_motion set")
	assert_true(ms._refining_screen.colourblind and ms._refining_screen.reduced_motion, "MP-20: RefiningWindow a11y set")
	assert_true(ms._talisman_screen.colourblind and ms._talisman_screen.reduced_motion, "MP-20: TalismanScreen a11y set")
	var cw: GameWindow = ms._win.window("character")
	var cw_cb_v: Variant = cw.get("colourblind") if cw != null else null
	var cw_rm_v: Variant = cw.get("reduced_motion") if cw != null else null
	assert_true(
		cw != null and (cw_cb_v is bool and (cw_cb_v as bool)) and (cw_rm_v is bool and (cw_rm_v as bool)),
		"MP-20: CharacterWindow a11y set"
	)
	# Restore clean global state
	ms._apply_accessibility(false, false)
	assert_false(UiSymbols.is_colourblind(), "UiSymbols global colourblind cleanly reset")
	s.shutdown()


func test_title_screen_sessionless_actions_unblocked_and_way_glimpse_cb_live() -> void:
	var gd: GameData = TestFixtures.small_game_data()
	var s: GameSession = track_session(GameSession.new(gd, null))
	s.ratings_background = false
	s.new_game(19, {"mode": "roll", "name": "TempInit", "gender": "male", "origin": "tan_tu"})
	var ms: Control = auto_free(_MapScreen.new())
	ms.gd = gd
	ms.session = s
	ms.open_title_on_boot = false
	add_child(ms)
	for _f in 3:
		await get_tree().process_frame

	# Transition MapScreen into exact Title-Screen sessionless state (`session == null`)
	s.shutdown()
	ms.session = null
	ms.turn = null
	ms._z1.visible = false
	ms._set_zones_shown(false)
	ms._open_title_screen()
	await get_tree().process_frame

	assert_true(ms._busy(), "Gameplay _busy() stays true when session == null")
	assert_false(ms._job_busy(), "P0 #1: _job_busy() is false when idle on Title screen")
	assert_true(ms._menu.is_title_screen(), "Title screen is open")

	# 1. Title -> Language switch works without 'Season resolving' rejection
	var rejected: Array[String] = []
	ms._settings.change_rejected.connect(func(k: String, _v: Variant, r: String): rejected.append("%s:%s" % [k, r]))
	ms._settings.set_value("locale", "vi")
	assert_eq(rejected, [], "P0 #1: Title screen language switch is NOT rejected by change_validator")
	assert_eq(ms._loc().active_locale(), "vi", "P0 #1: Title screen switched live locale to vi")
	ms._settings.set_value("locale", "en")
	assert_eq(ms._loc().active_locale(), "en", "Title screen restored locale to en")

	# 2. Title -> Subpage hides [x] Close button and never drops onto empty map (P0 #2)
	ms._menu.show_page("settings")
	assert_false(ms._menu._close.visible, "P0 #2: Close [x] button hidden on Title subpages")
	ms._menu._close.pressed.emit()
	assert_true(ms._menu.visible and ms._menu.is_title_screen() and ms._menu.page() == "title",
		"P0 #2: Triggering _close on Title subpage returns to title instead of closing")

	# 3. Title -> Codex opens cleanly with session == null and closing returns to Title (P0 #1)
	ms._on_title_codex()
	await get_tree().process_frame
	assert_true(ms._win.visible and ms._win.current_kind() == "codex", "P0 #1: Codex opens cleanly from Title screen")
	ms._win.close_panel()
	await get_tree().process_frame
	assert_true(ms._menu.visible and ms._menu.is_title_screen(), "P0 #1: Closing Codex returns to Title screen")

	# 4. Title -> Delete Save is NOT blocked by _busy() and updates latest-save state
	ms._menu.set_title_latest_save(true, {"slot": "ghost_slot", "name": "Ghost"})
	ms._on_delete_requested("ghost_slot")
	assert_false(ms._menu.status_text().contains("resolving"), "P0 #1: Delete on Title screen is not blocked by _busy()")

	# 5. Title -> Load starts background job instead of aborting with 'Season resolving' (P0 #1)
	ms._on_load_requested("__nonexistent_s3a_slot__")
	assert_eq(ms._job_kind, "load", "P0 #1: Load on Title screen dispatches background job")
	var guard: int = 0
	while ms._job.is_running() and guard < 120:
		await get_tree().process_frame
		guard += 1
	await get_tree().process_frame
	assert_false(ms._menu.status_text().contains("resolving"), "P0 #1: Load completed without busy-rejection")

	# 6. P0 #2 safety net: closing _menu directly while session == null & _win closed reopens Title screen
	ms._menu.close_menu()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(ms._menu.visible and ms._menu.is_title_screen(), "P0 #2: Safety net reopens Title if menu closes sessionless")

	# 7. P1 #3: Live colourblind toggle propagates to WayGlimpseModal via set_colourblind() (not masked by set())
	ms._apply_accessibility(false, false)
	ms._way_glimpse_modal.open_modal(
		{
			"title": "Way Glimpse",
			"realm_label": "Trúc Cơ",
			"offer_cards": [{"id": "w_test", "name": "Sword Way", "elements": ["kim"], "facets": [], "capstones": []}],
			"rerolls_used": 0,
			"max_rerolls": 1,
		},
		null
	)
	assert_false(ms._way_glimpse_modal.colourblind, "WayGlimpseModal starts with colourblind == false")
	ms._apply_accessibility(false, true)
	assert_true(ms._way_glimpse_modal.colourblind, "P1 #3: Live _apply_accessibility updates WayGlimpseModal colourblind")
	ms._way_glimpse_modal.close_modal()
	ms._apply_accessibility(false, false)
	assert_false(UiSymbols.is_colourblind(), "Global colourblind restored to false")

