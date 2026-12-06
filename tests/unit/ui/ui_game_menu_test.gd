extends DaoTestSuite
## GameMenu and PlayerSettings (design/ux/game-menu.md): pages, Esc steps, confirm-in-place quit / load / overwrite,
## the settings-only fight variant, slot names, and the settings store's defaults, clamping and persistence.

const DEFS := {
	"ui_scale": {"default": 100, "options": [75, 90, 100, 115, 125, 150]},
	"reduced_motion": {"default": false},
	"colourblind": {"default": "off", "options": ["off", "red_green"]},
	"tooltip_delay": {"default": 0.3, "min": 0.0, "max": 2.0},
}


func _menu() -> GameMenu:
	var m: GameMenu = auto_free(GameMenu.new())
	m.settings = PlayerSettings.new(DEFS, "")
	m.saves = [{"slot": "a", "name": "A", "date": "Xuân 1200", "realm": "Luyện Khí", "time": "t", "ok": true},
		{"slot": "old", "name": "Old", "ok": false, "reason": "Made on another map version"}]
	add_child(m)
	m.open_menu()
	return m


static func _find(root: Node, name: String) -> Node:
	return root.find_child(name, true, false)


func test_the_menu_page_has_the_six_buttons_in_order() -> void:
	var m := _menu()
	var names: Array = []
	for c in m._box.get_children():   # the page sits in its parchment inset
		if c is Button:
			names.append(str(c.name))
	assert_eq(names, ["Resume", "Save", "Load", "Settings", "Wiki", "Quit"])


func test_esc_goes_back_to_the_menu_from_a_page_then_closes() -> void:
	var m := _menu()
	m.show_page("settings")
	m.back_or_close()
	assert_eq(m.page(), "menu", "back to Menu")
	m.back_or_close()
	assert_false(m.visible, "closed from Menu")


func test_quit_arms_first_and_cancel_emits_nothing() -> void:
	var m := _menu()
	var got: Array = []
	m.quit_requested.connect(func(sf: bool): got.append(sf))
	(_find(m, "Quit") as Button).pressed.emit()
	assert_eq(got, [], "the first press only arms")
	(_find(m, "CancelQuit") as Button).pressed.emit()
	assert_true(_find(m, "Quit") != null, "Cancel disarms")
	(_find(m, "Quit") as Button).pressed.emit()
	(_find(m, "QuitNow") as Button).pressed.emit()
	assert_eq(got, [false])


func test_load_arms_first_and_only_its_confirm_emits() -> void:
	var m := _menu()
	m.show_page("load")
	var got: Array = []
	m.load_requested.connect(func(slot: String): got.append(slot))
	(_find(m, "Load_a") as Button).pressed.emit()
	assert_eq(got, [], "armed, not loaded")
	(_find(m, "ConfirmLoad") as Button).pressed.emit()
	assert_eq(got, ["a"])
	assert_true((_find(m, "Load_old") as Button).disabled, "a save this build cannot load is greyed")


func test_a_new_save_whose_slot_exists_asks_to_overwrite_instead_of_saving() -> void:
	var m := _menu()
	m.show_page("save")
	var got: Array = []
	m.save_requested.connect(func(n: String, slot: String): got.append([n, slot]))
	m._save_as("A", "")
	assert_eq(got, [], "nothing saved over the existing file")
	assert_true(_find(m, "ConfirmOverwrite") != null, "the overwrite confirm is armed")
	(_find(m, "ConfirmOverwrite") as Button).pressed.emit()
	assert_eq(got, [["A", "a"]])
	m._save_as("Brand New", "")
	assert_eq(got[1], ["Brand New", "brand_new"], "a fresh name saves to its own slot")


func test_slot_names_keep_ascii_letters_and_digits() -> void:
	assert_eq(GameMenu.slot_name("Lâm Phong, Xuân 1200"), "lam_phong_xuan_1200")
	assert_eq(GameMenu.slot_name("  ***  "), "save")


func test_the_fight_variant_is_settings_only_and_esc_closes_it() -> void:
	var m := _menu()
	m.close_menu()
	m.open_menu("menu", null, true)
	assert_eq(m.page(), "settings", "settings only")
	var has_back: bool = false
	for c in m._box.get_children():   # the page sits in its parchment inset
		if c is Button and str((c as Button).text) == "Back":
			has_back = true
	assert_false(has_back, "no Back to the menu in a fight")
	assert_false(m._back.visible, "sticky Back button is hidden in settings-only fight variant")
	m.back_or_close()
	assert_false(m.visible, "Esc closes it")


func test_esc_while_busy_is_consumed_and_keeps_the_page() -> void:
	var m := _menu()
	m.show_page("save")
	m.set_busy(true, "Saving…")
	m.back_or_close()
	assert_eq(m.page(), "save")
	assert_true(m.status_text().contains("wait"), "the status says to wait")


func test_settings_use_the_data_defaults_and_clamp() -> void:
	var st := PlayerSettings.new(DEFS, "")
	assert_eq(int(st.value("ui_scale")), 100)
	assert_eq(st.value("reduced_motion"), false)
	assert_near(float(st.set_value("tooltip_delay", 9.0)), 2.0, 0.001, "clamped to the max")
	assert_eq(int(st.set_value("ui_scale", 115)), 115, "an int option matches the JSON float")
	assert_eq(int(st.set_value("ui_scale", 333)), 100, "an unknown option falls back to the default")
	assert_eq(st.set_value("colourblind", "red_green"), "red_green")


func test_settings_persist_across_a_reload() -> void:
	var path := "user://test_settings_%d.cfg" % Time.get_ticks_usec()
	var st := PlayerSettings.new(DEFS, path)
	st.set_value("reduced_motion", true)
	var again := PlayerSettings.new(DEFS, path)
	assert_eq(again.value("reduced_motion"), true, "kept in the file")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_menu_shortcut_hints_are_right_aligned_and_not_glued_to_labels() -> void:
	var m := _menu()
	for pair in [["Resume", "Resume", "Esc"], ["Save", "Save game", "Ctrl+S"], ["Load", "Load game", "Ctrl+L"], ["Wiki", "Wiki", "F1"]]:
		var btn: Button = _find(m, str(pair[0])) as Button
		assert_eq(btn.text, str(pair[1]), "button label is clean without glued shortcut")
		var hint: Label = btn.find_child("Hint", false, false) as Label
		assert_true(hint != null, "%s has a dedicated Hint label" % str(pair[0]))
		assert_eq(hint.text, str(pair[2]))
		assert_eq(hint.horizontal_alignment, HORIZONTAL_ALIGNMENT_RIGHT, "shortcut hint is right-aligned")


func test_all_six_main_menu_buttons_fit_unclipped_at_1080p_and_720p() -> void:
	var gd: GameData = game_data()
	var built: Dictionary = RosewoodTheme.build(gd.file("ui_hud").get("theme", {}), {}, "paper")
	var m := _menu()
	m.theme = built.theme
	m.theme_type_variation = &"WindowPanel"
	m.footer_text = "World seed 7 · Xuân, year 1200"
	m.seed_text = "7"
	for layout_h in [1080.0, 720.0]:
		m.fit_height(layout_h)
		m.size = m.get_combined_minimum_size()
		await get_tree().process_frame
		await get_tree().process_frame
		var scroll_h: float = m._scroll.size.y
		var body_min_h: float = m._body.get_combined_minimum_size().y
		assert_true(scroll_h >= body_min_h, "scroll viewport (%.1f) fits full menu body (%.1f) at %.0fp" % [scroll_h, body_min_h, layout_h])
		assert_true(m.get_combined_minimum_size().y <= layout_h - 32.0, "whole menu modal fits comfortably inside %.0fp viewport" % layout_h)
		var scroll_bottom: float = m._scroll.global_position.y + m._scroll.size.y
		for btn_name in ["Resume", "Save", "Load", "Settings", "Wiki", "Quit"]:
			var btn: Button = _find(m, btn_name) as Button
			assert_true(btn != null and btn.visible, "%s button exists at %.0fp" % [btn_name, layout_h])
			var btn_top: float = btn.global_position.y
			var btn_bottom: float = btn.global_position.y + btn.size.y
			assert_true(btn_top >= m._scroll.global_position.y - 0.5, "%s top is unclipped at %.0fp" % [btn_name, layout_h])
			assert_true(btn_bottom <= scroll_bottom + 0.5, "%s bottom (%.1f) fits inside scroll viewport bottom (%.1f) at %.0fp" % [btn_name, btn_bottom, scroll_bottom, layout_h])


func test_menu_darkens_modal_dim_scrim_to_60_percent_alpha() -> void:
	var host: Control = auto_free(Control.new())
	add_child(host)
	var dim := ColorRect.new()
	dim.name = "MenuDim"
	dim.color = Color(0, 0, 0, 0.35)
	host.add_child(dim)
	var center := CenterContainer.new()
	host.add_child(center)
	var m := GameMenu.new()
	m.menu_dim = dim
	m.settings = PlayerSettings.new(DEFS, "")
	center.add_child(m)
	m.open_menu()
	assert_eq(dim.color, GameMenu.SCRIM_COLOR, "MenuDim uses ~60% warm dark scrim")
	assert_near(dim.color.a, 0.60, 0.01, "scrim alpha is ~0.60")


func test_settings_and_fight_settings_keep_sticky_back_and_unclipped_note_at_1080p_and_720p() -> void:
	var gd: GameData = game_data()
	var built: Dictionary = RosewoodTheme.build(gd.file("ui_hud").get("theme", {}), {}, "paper")
	var full_defs: Dictionary = gd.file("ui_windows").get("settings", {})
	var stage: CenterContainer = auto_free(CenterContainer.new())
	stage.position = Vector2.ZERO
	stage.size = Vector2(1920, 1080)
	add_child(stage)
	var m := GameMenu.new()
	m.theme = built.theme
	m.theme_type_variation = &"WindowPanel"
	m.settings = PlayerSettings.new(full_defs, "")
	m.footer_text = "World seed 7 · Xuân, year 1200"
	m.seed_text = "7"
	stage.add_child(m)

	var close_btn: Button = _find(m, "CloseButton") as Button
	assert_true(close_btn != null, "CloseButton exists")
	assert_eq(close_btn.custom_minimum_size, Vector2(30, 30), "close [x] button is unified to 30x30")

	var back_btn: Button = _find(m, "BackButton") as Button
	assert_true(back_btn != null, "sticky BackButton exists")
	assert_false(m._scroll.is_ancestor_of(back_btn), "BackButton lives outside _scroll in the sticky footer")

	# Normal Settings subpage: sticky Back stays visible outside _scroll at both 1080p & 720p; full note unclipped at 1080p
	m.open_menu("settings", null, false)
	for layout_size in [Vector2(1920, 1080), Vector2(1280, 720)]:
		var layout_h: float = layout_size.y
		stage.size = layout_size
		m.fit_height(layout_h)
		await get_tree().process_frame
		await get_tree().process_frame
		await get_tree().process_frame
		assert_true(back_btn.visible, "Back stays visible on Settings at %.0fp" % layout_h)
		assert_false(m._scroll.is_ancestor_of(back_btn), "Back stays outside _scroll at %.0fp" % layout_h)
		assert_true(back_btn.global_position.y + back_btn.size.y <= m.global_position.y + m.size.y + 0.5,
			"Back fits inside modal footer at %.0fp" % layout_h)
		assert_true(m.size.y <= layout_h - 32.0, "Settings modal (%.1f) fits comfortably inside %.0fp" % [m.size.y, layout_h])
		assert_true(_find(m, "SettingsNote") == null, "Settings omits developer roadmap stub")
		var last_row: Control = _find(m, "Setting_outliner_open") as Control
		assert_true(last_row != null, "last setting row is present")
		if layout_h >= 1000.0:
			var scroll_bottom: float = m._scroll.global_position.y + m._scroll.size.y
			assert_true(m._scroll.size.y >= m._body.get_combined_minimum_size().y - 0.5,
				"Settings scroll (%.1f) fits full body (%.1f) at 1080p" % [m._scroll.size.y, m._body.get_combined_minimum_size().y])
			assert_true(last_row.global_position.y + last_row.size.y <= scroll_bottom + 0.5,
				"Settings last row bottom (%.1f) is unclipped inside scroll (%.1f) at 1080p" % [last_row.global_position.y + last_row.size.y, scroll_bottom])
		else:
			assert_true(m._body.get_combined_minimum_size().y > m._scroll.size.y or last_row.global_position.y + last_row.size.y <= m._scroll.global_position.y + m._scroll.size.y + 0.5,
				"720p Settings either fits or scrolls cleanly without losing Back")

	back_btn.pressed.emit()
	assert_eq(m.page(), "menu", "clicking sticky Back returns to main menu")

	# Fight Settings (settings_only = true): no Back button to menu, all rows unclipped at 1080p, fits 720p cleanly
	m.close_menu()
	m.open_menu("settings", null, true)
	for layout_size in [Vector2(1920, 1080), Vector2(1280, 720)]:
		var layout_h: float = layout_size.y
		stage.size = layout_size
		m.fit_height(layout_h)
		await get_tree().process_frame
		await get_tree().process_frame
		await get_tree().process_frame
		assert_eq(m.page(), "settings", "Fight Settings opens on settings page at %.0fp" % layout_h)
		assert_false(back_btn.visible, "Fight Settings hides Back (no menu to return to) at %.0fp" % layout_h)
		assert_true(m.size.y <= layout_h - 32.0, "Fight Settings modal (%.1f) fits comfortably inside %.0fp" % [m.size.y, layout_h])
		assert_true(_find(m, "SettingsNote") == null, "Fight Settings omits developer roadmap stub")
		var last_row: Control = _find(m, "Setting_outliner_open") as Control
		assert_true(last_row != null, "Fight Settings has all setting rows")
		if layout_h >= 1000.0:
			var scroll_bottom: float = m._scroll.global_position.y + m._scroll.size.y
			assert_true(last_row.global_position.y + last_row.size.y <= scroll_bottom + 0.5,
				"Fight Settings last row bottom (%.1f) is unclipped inside scroll (%.1f) at 1080p" % [last_row.global_position.y + last_row.size.y, scroll_bottom])


func test_save_and_load_trim_excess_void_and_center_slot_action_buttons() -> void:
	var gd: GameData = game_data()
	var built: Dictionary = RosewoodTheme.build(gd.file("ui_hud").get("theme", {}), {}, "paper")
	var m := _menu()
	m.theme = built.theme
	m.theme_type_variation = &"WindowPanel"
	m.footer_text = "World seed 7 · Xuân, year 1200"
	m.seed_text = "7"

	m.show_page("save")
	m.fit_height(1080.0)
	m.size = m.get_combined_minimum_size()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(m._back.visible and not m._scroll.is_ancestor_of(m._back), "Save page shows sticky Back outside _scroll")
	assert_true(m._scroll.custom_minimum_size.y < 360.0, "Save page trims excess vertical void (%.1f < 360)" % m._scroll.custom_minimum_size.y)
	var ow_btn: Button = _find(m, "Overwrite_a") as Button
	assert_true(ow_btn != null, "Overwrite button exists inside slot card")
	assert_eq(ow_btn.size_flags_vertical, Control.SIZE_SHRINK_CENTER, "Overwrite button is vertically centered")

	m.show_page("load")
	m.fit_height(1080.0)
	m.size = m.get_combined_minimum_size()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(m._back.visible and not m._scroll.is_ancestor_of(m._back), "Load page shows sticky Back outside _scroll")
	assert_true(m._scroll.custom_minimum_size.y < 360.0, "Load page trims excess vertical void (%.1f < 360)" % m._scroll.custom_minimum_size.y)
	var load_btn: Button = _find(m, "Load_a") as Button
	assert_true(load_btn != null, "Load button exists inside slot card")
	assert_eq(load_btn.size_flags_vertical, Control.SIZE_SHRINK_CENTER, "Load button is vertically centered")


func test_settings_modal_stays_within_safe_720p_corridor_with_styled_scrollbar() -> void:
	var gd: GameData = game_data()
	var built: Dictionary = RosewoodTheme.build(gd.file("ui_hud").get("theme", {}), {}, "paper")
	var full_defs: Dictionary = gd.file("ui_windows").get("settings", {})
	var stage: CenterContainer = auto_free(CenterContainer.new())
	stage.position = Vector2.ZERO
	stage.size = Vector2(1280, 720)
	add_child(stage)
	var m := GameMenu.new()
	m.theme = built.theme
	m.theme_type_variation = &"WindowPanel"
	m.settings = PlayerSettings.new(full_defs, "")
	m.footer_text = "World seed 7 · Xuân, year 1200"
	m.seed_text = "7"
	stage.add_child(m)

	var vbar: VScrollBar = m._scroll.get_v_scroll_bar()
	var grab: StyleBoxFlat = vbar.get_theme_stylebox(&"grabber") as StyleBoxFlat
	assert_true(grab != null, "Settings vertical scrollbar uses styled brass grabber")
	assert_eq(grab.bg_color, GameMenu.SCROLL_THUMB_BG, "scrollbar thumb uses antique-brass fill")
	assert_eq(grab.border_color, Illustrated.BRASS, "scrollbar thumb has antique-brass border")

	var footer_row: HBoxContainer = _find(m, "FooterRow") as HBoxContainer
	var back_btn: Button = _find(m, "BackButton") as Button
	assert_true(footer_row != null and back_btn != null, "FooterRow and sticky BackButton exist")

	for settings_only in [false, true]:
		m.close_menu()
		m.open_menu("settings", null, settings_only)
		m.fit_height(720.0)
		for _f in 3:
			await get_tree().process_frame
		var modal_top: float = m.global_position.y
		var modal_bottom: float = modal_top + m.size.y
		assert_true(modal_top >= 74.0,
			"720p Settings modal top (%.1f) stays cleanly below Z1 (>= 74, settings_only=%s)" % [modal_top, str(settings_only)])
		assert_true(modal_bottom <= 656.0,
			"720p Settings modal bottom (%.1f) stays cleanly above Z4 (<= 656, settings_only=%s)" % [modal_bottom, str(settings_only)])
		assert_true(modal_bottom <= 652.0,
			"720p Settings modal bottom (%.1f) respects [74, 652] safe corridor (settings_only=%s)" % [modal_bottom, str(settings_only)])
		assert_false(m._scroll.is_ancestor_of(footer_row), "FooterRow stays sticky outside _scroll")
		assert_eq(back_btn.visible, not settings_only, "sticky Back visibility matches settings_only=%s" % str(settings_only))
		assert_true(footer_row.global_position.y + footer_row.size.y <= modal_bottom + 0.5,
			"FooterRow sits unclipped inside modal bottom at 720p")


func test_main_menu_720p_clears_z1_top_bar_with_all_six_buttons_unclipped() -> void:
	var gd: GameData = game_data()
	var built: Dictionary = RosewoodTheme.build(gd.file("ui_hud").get("theme", {}), {}, "paper")
	var stage: CenterContainer = auto_free(CenterContainer.new())
	stage.position = Vector2.ZERO
	stage.size = Vector2(1280, 720)
	add_child(stage)
	var m := GameMenu.new()
	m.theme = built.theme
	m.theme_type_variation = &"WindowPanel"
	m.settings = PlayerSettings.new(DEFS, "")
	m.footer_text = "World seed 7 · Xuân, year 1200"
	m.seed_text = "7"
	stage.add_child(m)

	m.open_menu("menu")
	m.fit_height(720.0)
	for _f in 3:
		await get_tree().process_frame
	var modal_top: float = m.global_position.y
	var modal_bottom: float = modal_top + m.size.y
	assert_true(modal_top >= 80.0,
		"720p main menu modal top (%.1f) sits cleanly below Z1 top bar (>= 80)" % modal_top)
	assert_true(modal_bottom <= 652.0,
		"720p main menu modal bottom (%.1f) sits cleanly above Z4 bottom bar (<= 652)" % modal_bottom)
	var scroll_bottom: float = m._scroll.global_position.y + m._scroll.size.y
	for btn_name in ["Resume", "Save", "Load", "Settings", "Wiki", "Quit"]:
		var btn: Button = _find(m, btn_name) as Button
		assert_true(btn != null and btn.visible, "%s visible at 720p" % btn_name)
		assert_true(btn.global_position.y + btn.size.y <= scroll_bottom + 0.5,
			"%s bottom (%.1f) unclipped inside scroll (%.1f) at 720p" % [btn_name, btn.global_position.y + btn.size.y, scroll_bottom])


func test_modal_tab_focus_trapping_across_game_menu_centre_window_and_focus_comparison() -> void:
	# 1. GameMenu wraps first (_close) <-> last (_copy) on both Menu and Settings pages
	var m := _menu()
	var m_first: Control = _find(m, "CloseButton") as Control
	var m_last: Control = m._copy
	assert_eq(m_first.get_node_or_null(m_first.focus_previous), m_last, "GameMenu menu: Shift+Tab from first wraps to last")
	assert_eq(m_last.get_node_or_null(m_last.focus_next), m_first, "GameMenu menu: Tab from last wraps to first")
	m.show_page("settings")
	assert_eq(m_first.get_node_or_null(m_first.focus_previous), m_last, "GameMenu settings: Shift+Tab wraps to last")
	assert_eq(m_last.get_node_or_null(m_last.focus_next), m_first, "GameMenu settings: Tab wraps to first")

	# 2. CentreWindow wraps both single-button summary and multi-choice blocking event cards
	var cw: CentreWindow = auto_free(CentreWindow.new())
	add_child(cw)
	cw.show_summary("Season summary", ["All is quiet."])
	var cont: Button = _find(cw, "ContinueButton") as Button
	assert_eq(cont.get_node_or_null(cont.focus_next), cont, "CentreWindow summary traps Tab on ContinueButton")
	assert_eq(cont.get_node_or_null(cont.focus_previous), cont, "CentreWindow summary traps Shift+Tab on ContinueButton")
	cw.show_event({"title": "Stele", "text": "A stele hums.", "choices": [
		{"label": "Trace"}, {"label": "Force"}, {"label": "Locked choice"}]},
		[{"ok": true, "chance": 0.8}, {"ok": true, "chance": 0.3}, {"ok": false, "reason": "Need Kim Đan"}])
	var c0: Button = _find(cw, "Choice_0") as Button
	var c1: Button = _find(cw, "Choice_1") as Button
	var c2: Button = _find(cw, "Choice_2") as Button
	assert_eq(c2.focus_mode, Control.FOCUS_NONE, "CentreWindow event: disabled choice cannot take focus")
	# The disabled last choice is skipped, so the trap wraps first <-> last ENABLED choice.
	assert_eq(c0.get_node_or_null(c0.focus_previous), c1, "CentreWindow event: Shift+Tab from first choice wraps to last enabled")
	assert_eq(c1.get_node_or_null(c1.focus_next), c0, "CentreWindow event: Tab from last enabled choice wraps to first")

	# 3. FocusComparison wraps CloseButton <-> ConfirmButton
	var fc: FocusComparison = auto_free(FocusComparison.new())
	add_child(fc)
	fc.open([
		{"id": TurnController.FOCUS_CULTIVATE, "label": "Cultivate", "note": "1 season", "enabled": true},
		{"id": TurnController.FOCUS_EXPLORE, "label": "Explore", "note": "1 season", "enabled": true},
	], TurnController.FOCUS_CULTIVATE)
	var fc_first: Control = _find(fc, "CloseButton") as Control
	var fc_last: Control = _find(fc, "ConfirmButton") as Control
	assert_eq(fc_first.get_node_or_null(fc_first.focus_previous), fc_last, "FocusComparison: Shift+Tab wraps to Confirm")
	assert_eq(fc_last.get_node_or_null(fc_last.focus_next), fc_first, "FocusComparison: Tab wraps to Close")


func test_settings_ui_scale_syncs_with_runtime_content_scale_and_bounds_option_popups() -> void:
	var win: Window = get_tree().root
	var prev_scale: float = win.content_scale_factor
	win.content_scale_factor = 1.25
	var m := _menu()
	m.show_page("settings")
	var opt: OptionButton = _find(m, "Option_ui_scale") as OptionButton
	var cb_opt: OptionButton = _find(m, "Option_colourblind") as OptionButton
	win.content_scale_factor = prev_scale
	assert_true(opt != null and cb_opt != null, "Settings OptionButtons exist")
	assert_eq(opt.get_item_text(opt.selected), "125 %", "UI scale dropdown reflects active 125% runtime content_scale_factor")
	assert_eq(opt.get_popup().max_size, Vector2i(360, 320), "UI scale popup enforces Vector2i(360, 320) max_size")
	assert_eq(cb_opt.get_popup().max_size, Vector2i(360, 320), "Colourblind popup enforces Vector2i(360, 320) max_size")


func test_new_game_heavenly_tribulation_toggle_defaults_on_and_emits_in_spec() -> void:
	var m := _menu()
	m.show_page("new_game")
	assert_true(m.selected_tribulation_enabled(), "Heavenly Tribulation toggle defaults ON")
	var btn_on: Button = _find(m, "NewTribulation_on") as Button
	var btn_off: Button = _find(m, "NewTribulation_off") as Button
	assert_true(btn_on != null and btn_off != null, "both tribulation toggle buttons rendered")
	assert_eq(btn_on.tooltip_text, "", "ADR-0005: no built-in tooltip on NewTribulation_on")
	assert_eq(btn_off.tooltip_text, "", "ADR-0005: no built-in tooltip on NewTribulation_off")

	var got: Array = []
	m.new_game_requested.connect(func(spec: Dictionary): got.append(spec))
	(_find(m, "StartNewGame") as Button).pressed.emit()
	assert_eq(got.size(), 1, "default spec emitted")
	assert_true(bool(got[0].get("tribulation_enabled", false)), "default spec emits tribulation_enabled == true")

	(_find(m, "NewTribulation_off") as Button).pressed.emit()
	assert_false(m.selected_tribulation_enabled(), "clicking NewTribulation_off switches toggle OFF")
	(_find(m, "StartNewGame") as Button).pressed.emit()
	assert_eq(got.size(), 2, "toggled-OFF spec emitted")
	assert_false(bool(got[1].get("tribulation_enabled", true)), "toggled-OFF spec emits tribulation_enabled == false")

	m.set_tribulation_enabled(true)
	assert_true(m.selected_tribulation_enabled(), "set_tribulation_enabled(true) restores ON")
