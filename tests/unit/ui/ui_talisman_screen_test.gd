extends DaoTestSuite
## Unit tests for TalismanScreen & QueryTalismans Round-2 regressions:
## - Codex P2-14: active selected template row disables right-hand "Selected" status button,
##   and calling select_template(same_tid) or clicking "Open in Draw Tab →" preserves
##   manual_materials and manual_catalyst_id without resetting them.
## - Codex P2-05 / Claude R2-P2-02: QueryTalismans template desc and payload_summary contain
##   zero raw formula tokens (U_r[, W4_tal, c=, 0-Qi).

const _TalismanScreen := preload("res://src/ui/windows/talisman_screen.gd")


func after_test() -> void:
	GameQuery.register_l10n_provider(null)
	super()


func test_selected_template_button_disabled_and_reselect_or_open_in_draw_preserves_manual_picks() -> void:
	var loc_en: Loc = TestFixtures.test_loc("en")
	var fx: Dictionary = _TalismanScreen.sample_view("default")
	# Include a known slip pattern targeting the active template ("hoa_cau") so Tab 2's
	# "Open in Draw Tab →" button exercises _open_template_in_draw(same_tid).
	var pats: Dictionary = Dictionary(fx.get("patterns", {}))
	var pat_entries: Array = Array(pats.get("entries", []))
	pat_entries.insert(0, {
		"id": "hoa_cau",
		"name": "Hỏa Cầu Phù Pattern",
		"kind": "slip",
		"target_id": "hoa_cau",
		"tier": 0,
		"rarity": 2,
		"status": "known",
		"item_id": "",
		"qty": 0,
		"desc": "Fireball talisman slip pattern.",
		"sourcing_hint": "Starter pattern.",
	})
	pats["entries"] = pat_entries
	fx["patterns"] = pats

	var screen = auto_free(_TalismanScreen.new())
	screen.loc = loc_en
	screen.layout_w = 1920.0
	add_child(screen)
	screen.show_view(fx, "tab:0|return:map", false)

	var active_tid: String = screen.selected_template_id
	assert_eq(active_tid, "hoa_cau", "default selected template is hoa_cau")

	# Right-hand "Selected" status button on active row must be disabled and non-focusable.
	var sel_btn: Button = screen.find_child("TemplateActionBtn_" + active_tid, true, false) as Button
	assert_true(sel_btn != null, "TemplateActionBtn_%s exists in wide row layout" % active_tid)
	assert_true(sel_btn.disabled, "Selected status button on active template row is disabled")
	assert_eq(sel_btn.focus_mode, Control.FOCUS_NONE, "Selected status button is not a redundant focus stop")
	assert_true(sel_btn.text.contains("Selected"), "active row status button displays Selected: %s" % sel_btn.text)

	# Non-selected unlocked template row still offers an enabled action button.
	var other_btn: Button = screen.find_child("TemplateActionBtn_kim_cuong", true, false) as Button
	assert_true(other_btn != null and not other_btn.disabled, "non-selected unlocked template button stays enabled")

	# Populate manual_materials and manual_catalyst_id, then re-select the same template.
	screen.manual_materials = {"m_xd": 2}
	screen.manual_catalyst_id = "m_yd"
	screen.select_template(active_tid)
	assert_eq(screen.manual_materials, {"m_xd": 2}, "select_template(same_tid) preserves manual_materials")
	assert_eq(screen.manual_catalyst_id, "m_yd", "select_template(same_tid) preserves manual_catalyst_id")

	# Switch to Tab 2 (Patterns), select the known pattern for active_tid, and click "Open in Draw Tab →".
	screen.select_tab(_TalismanScreen.TAB_PATTERNS)
	screen.selected_pattern_id = active_tid
	screen._build()
	var open_draw_btn: Button = screen.find_child("PrimaryActionBtn", true, false) as Button
	assert_true(open_draw_btn != null and not open_draw_btn.disabled, "Tab 2 Open in Draw Tab button is enabled")
	assert_true(open_draw_btn.text.contains("Open in Draw Tab"), "Tab 2 button reads Open in Draw Tab: %s" % open_draw_btn.text)
	open_draw_btn.pressed.emit()
	assert_eq(screen.tab_idx, _TalismanScreen.TAB_DRAW, "clicking Open in Draw Tab returns to Tab 1")
	assert_eq(screen.selected_template_id, active_tid, "active template remains unchanged")
	assert_eq(screen.manual_materials, {"m_xd": 2}, "clicking Open in Draw Tab for same_tid preserves manual_materials")
	assert_eq(screen.manual_catalyst_id, "m_yd", "clicking Open in Draw Tab for same_tid preserves manual_catalyst_id")

	# Selecting a genuinely different template clears manual picks cleanly.
	screen.select_template("kim_cuong")
	assert_eq(screen.selected_template_id, "kim_cuong")
	assert_true(screen.manual_materials.is_empty(), "switching to a different template clears manual_materials")
	assert_eq(screen.manual_catalyst_id, "", "switching to a different template clears manual_catalyst_id")


func test_query_talismans_desc_and_payload_summary_contain_zero_raw_formula_tokens() -> void:
	var s: GameSession = cached_session(7088, {"mode": "roll", "name": "Lâm Phù", "origin": "tan_tu", "ratings_enabled": false})
	s.player.realm_index = 4
	s.player.skills["phu_luc"] = {"level": 9, "xp": 0.0}
	s.sync_player()

	var forbidden: Array[String] = ["U_r[", "W4_tal", "c=", "0-Qi", "zero-qi", "ward_more", "0-spiritual-power"]
	var root: Dictionary = GameQuery.talismans(s)
	var templates: Array = Array(root.get("templates", []))
	assert_true(templates.size() >= 12, "expected all 12 talisman templates from QueryTalismans")

	for raw_t in templates:
		var td: Dictionary = raw_t as Dictionary
		var tid: String = str(td.get("id", ""))
		var desc_s: String = str(td.get("desc", ""))
		assert_true(desc_s.strip_edges() != "", "template %s has non-empty desc" % tid)
		var tier_v: int = int(td.get("default_tier", 0))
		var pv: Dictionary = GameQuery.talisman_preview(s, {"template_id": tid, "tier": tier_v})
		var payload_s: String = str(pv.get("payload_summary", ""))
		assert_true(payload_s.strip_edges() != "", "template %s has non-empty payload_summary" % tid)
		for tok in forbidden:
			assert_false(
				desc_s.contains(tok),
				"QueryTalismans template '%s' desc leaks raw formula token '%s': %s" % [tid, tok, desc_s]
			)
			assert_false(
				payload_s.contains(tok),
				"QueryTalismans template '%s' payload_summary leaks raw formula token '%s': %s" % [tid, tok, payload_s]
			)
	s.shutdown()


func test_active_template_and_tier_button_clicks_stay_latched_and_preserve_manual_picks() -> void:
	var loc_en: Loc = TestFixtures.test_loc("en")
	var fx: Dictionary = _TalismanScreen.sample_view("default")
	var screen = auto_free(_TalismanScreen.new())
	screen.loc = loc_en
	screen.layout_w = 1920.0
	add_child(screen)
	screen.show_view(fx, "tab:0|return:map", false)

	var active_tid: String = screen.selected_template_id
	var active_tier: int = screen.selected_tier
	screen.toggle_manual_picker(true)
	screen.step_manual_material("m_xd", 2)
	screen.set_manual_catalyst("m_yd")
	assert_true(screen.manual_picker_open, "material picker is open before re-clicking active controls")
	var params_before: Dictionary = screen.current_draw_params()
	assert_true(params_before.has("materials"), "draw params include manual materials")
	assert_eq(str(params_before.get("catalyst_id", "")), "m_yd", "draw params include manual catalyst")

	# Real toggle-button activation on SelectTemplate_<active_tid>: flips pressed -> false then emits pressed.
	var name_btn: Button = screen.find_child("SelectTemplate_" + active_tid, true, false) as Button
	assert_true(name_btn != null and name_btn.toggle_mode and name_btn.button_pressed, "SelectTemplate_%s starts latched" % active_tid)
	name_btn.set_pressed_no_signal(false)
	name_btn.pressed.emit()
	assert_true(name_btn.button_pressed, "clicking active SelectTemplate_%s keeps button latched" % active_tid)
	assert_true(screen.manual_picker_open, "material picker remains open after clicking active template button")
	assert_eq(screen.manual_materials, {"m_xd": 2}, "clicking active SelectTemplate preserves manual_materials")
	assert_eq(screen.manual_catalyst_id, "m_yd", "clicking active SelectTemplate preserves manual_catalyst_id")
	assert_eq(screen.current_draw_params(), params_before, "clicking active SelectTemplate preserves current_draw_params()")

	# Real toggle-button activation on TierBtn_<active_tier>: flips pressed -> false then emits pressed.
	var tier_btn: Button = screen.find_child("TierBtn_%d" % active_tier, true, false) as Button
	assert_true(tier_btn != null and tier_btn.toggle_mode and tier_btn.button_pressed, "TierBtn_%d starts latched" % active_tier)
	tier_btn.set_pressed_no_signal(false)
	tier_btn.pressed.emit()
	assert_true(tier_btn.button_pressed, "clicking active TierBtn_%d keeps button latched" % active_tier)
	assert_true(screen.manual_picker_open, "material picker remains open after clicking active tier button")
	assert_eq(screen.manual_materials, {"m_xd": 2}, "clicking active TierBtn preserves manual_materials")
	assert_eq(screen.manual_catalyst_id, "m_yd", "clicking active TierBtn preserves manual_catalyst_id")
	assert_eq(screen.current_draw_params(), params_before, "clicking active TierBtn preserves current_draw_params()")


func test_confirm_seal_modal_traps_f6_ctrl_tab_and_gamepad_y_until_cancel_or_confirm() -> void:
	var loc_en: Loc = TestFixtures.test_loc("en")
	var fx: Dictionary = _TalismanScreen.sample_view("default")
	var screen = auto_free(_TalismanScreen.new())
	screen.loc = loc_en
	screen.layout_w = 1920.0
	add_child(screen)
	screen.show_view(fx, "tab:2|return:map", false)

	screen.toggle_manual_picker(true)
	screen.step_manual_material("m_xd", 2)
	screen.set_manual_catalyst("m_yd")
	assert_true(screen.open_confirm_seal_modal(), "Confirm Seal modal opens on Tab 3")
	await get_tree().process_frame

	var tab_before: int = screen.tab_idx
	var picker_before: bool = screen.manual_picker_open
	var draw_params_before: Dictionary = screen.current_draw_params()
	var seal_params_before: Dictionary = screen.current_seal_params()

	var ev_f6 := InputEventKey.new()
	ev_f6.pressed = true
	ev_f6.keycode = KEY_F6
	ev_f6.physical_keycode = KEY_F6
	screen._input(ev_f6)

	var ev_ctrl_tab := InputEventKey.new()
	ev_ctrl_tab.pressed = true
	ev_ctrl_tab.ctrl_pressed = true
	ev_ctrl_tab.keycode = KEY_TAB
	ev_ctrl_tab.physical_keycode = KEY_TAB
	screen._input(ev_ctrl_tab)

	var ev_joy_y := InputEventJoypadButton.new()
	ev_joy_y.pressed = true
	ev_joy_y.button_index = JOY_BUTTON_Y
	screen._input(ev_joy_y)

	assert_eq(screen.tab_idx, tab_before, "Confirm Seal modal blocks Ctrl+Tab tab switches")
	assert_eq(screen.manual_picker_open, picker_before, "Confirm Seal modal blocks gamepad Y picker toggle")
	assert_eq(screen.current_draw_params(), draw_params_before, "Confirm Seal modal preserves current_draw_params()")
	assert_eq(screen.current_seal_params(), seal_params_before, "Confirm Seal modal preserves current_seal_params()")
	assert_true(screen.confirm_seal_open, "Confirm Seal modal remains open after F6, Ctrl+Tab, and gamepad Y")
	assert_true(screen.find_child("ConfirmSealModal", true, false) != null, "ConfirmSealModal overlay remains mounted")

	# Cancel cleanly dismisses the modal without mutating state.
	var cancel_btn: Button = screen.find_child("ConfirmSealCancelBtn", true, false) as Button
	assert_true(cancel_btn != null, "ConfirmSealCancelBtn exists inside modal")
	cancel_btn.pressed.emit()
	assert_false(screen.confirm_seal_open, "Cancel closes Confirm Seal modal")
	assert_eq(screen.tab_idx, tab_before, "Cancel keeps active tab unchanged")
	assert_eq(screen.current_draw_params(), draw_params_before, "Cancel preserves current_draw_params()")

	# Re-open and Confirm closes modal and emits canonical multi_begin action.
	assert_true(screen.open_confirm_seal_modal(), "Confirm Seal modal re-opens cleanly")
	var actions: Array = []
	screen.action_requested.connect(func(act: String, args: Array): actions.append([act, args]))
	var commit_btn: Button = screen.find_child("ConfirmSealCommitBtn", true, false) as Button
	assert_true(commit_btn != null, "ConfirmSealCommitBtn exists inside modal")
	commit_btn.pressed.emit()
	assert_false(screen.confirm_seal_open, "Confirm closes Confirm Seal modal")
	assert_eq(actions.size(), 1, "Confirm emits one multi_begin action")
	assert_eq(str(actions[0][0]), "multi_begin", "Confirm emits multi_begin action")


func test_query_talismans_en_to_vi_locale_switch_has_zero_hardcoded_english_or_r2_tokens() -> void:
	var s: GameSession = cached_session(7089, {"mode": "roll", "name": "Lâm Phù", "origin": "tan_tu", "ratings_enabled": false})
	s.player.realm_index = 0
	s.player.skills["phu_luc"] = {"level": 0, "xp": 0.0}
	s.sync_player()

	var loc: Loc = TestFixtures.test_loc("en", s.gd)
	GameQuery.register_l10n_provider(loc)
	var en_root: Dictionary = GameQuery.talismans(s)
	var en_hints: Array = GameQuery.talisman_material_hints(s)
	assert_true(Array(en_root.get("templates", [])).size() >= 12, "EN query returns all 12 talisman templates")
	assert_true(en_hints.size() >= 8, "EN query returns all 8 material hints")

	# Switch live EN -> VI and verify all lock reasons, pattern sourcing hints, and material hints are clean VI.
	assert_eq(loc.set_locale("vi"), "vi", "switched live Loc provider to vi")
	var vi_root: Dictionary = GameQuery.talismans(s)
	var vi_hints: Array = GameQuery.talisman_material_hints(s)
	var forbidden_vi: Array[String] = ["Requires Way of Talismans", "Sect pavilions", "Core Formation", "(R2 "]

	var locked_checked: int = 0
	for raw_t in Array(vi_root.get("templates", [])):
		var td: Dictionary = raw_t as Dictionary
		var tid: String = str(td.get("id", ""))
		var lock_s: String = str(td.get("lock_reason", ""))
		var desc_s: String = str(td.get("desc", ""))
		if lock_s != "":
			locked_checked += 1
		for tok in forbidden_vi:
			assert_false(lock_s.contains(tok), "VI template '%s' lock_reason leaks '%s': %s" % [tid, tok, lock_s])
			assert_false(desc_s.contains(tok), "VI template '%s' desc leaks '%s': %s" % [tid, tok, desc_s])
	assert_true(locked_checked >= 1, "verified at least one locked template lock_reason under VI locale")

	var pat_entries: Array = Array(Dictionary(vi_root.get("patterns", {})).get("entries", []))
	assert_true(pat_entries.size() >= 4, "expected Pattern Codex entries (slip + Phù Bảo T2-T4)")
	for raw_p in pat_entries:
		var pd: Dictionary = raw_p as Dictionary
		var pid: String = str(pd.get("id", ""))
		var shint: String = str(pd.get("sourcing_hint", ""))
		var pname: String = str(pd.get("name", ""))
		var pdesc: String = str(pd.get("desc", ""))
		assert_true(shint.strip_edges() != "", "VI pattern '%s' has non-empty sourcing_hint" % pid)
		for tok in forbidden_vi:
			assert_false(shint.contains(tok), "VI pattern '%s' sourcing_hint leaks '%s': %s" % [pid, tok, shint])
			assert_false(pname.contains(tok), "VI pattern '%s' name leaks '%s': %s" % [pid, tok, pname])
			assert_false(pdesc.contains(tok), "VI pattern '%s' desc leaks '%s': %s" % [pid, tok, pdesc])

	assert_true(vi_hints.size() >= 8, "VI query returns all 8 material hints")
	for raw_h in vi_hints:
		var hd: Dictionary = raw_h as Dictionary
		var hid: String = str(hd.get("id", ""))
		var h_sourcing: String = str(hd.get("sourcing_hint", ""))
		var h_forb: String = str(hd.get("forbidden_note", ""))
		assert_true(h_sourcing.strip_edges() != "", "VI material hint '%s' has non-empty sourcing_hint" % hid)
		for tok in forbidden_vi:
			assert_false(h_sourcing.contains(tok), "VI material '%s' sourcing_hint leaks '%s': %s" % [hid, tok, h_sourcing])
			assert_false(h_forb.contains(tok), "VI material '%s' forbidden_note leaks '%s': %s" % [hid, tok, h_forb])

	GameQuery.register_l10n_provider(null)
	s.shutdown()
