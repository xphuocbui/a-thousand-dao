extends GdUnitTestSuite
## M2 Guidance Layer Story 005 integration, UI surface, and AC-GL-28 determinism parity tests.
## Covers: AlertRow (F1 sort, compact/wide caps, +N ! / +N overflow, snooze, blocking immutability),
## OnboardingHintBanner + PlayerSettings rate-limiting + GameMenu hints/mute controls,
## FocusComparison Check-focus banner + 5-tier risk bands + RetreatUntilRipe preview,
## AbodeScreen Plant Plan + manual-sow downgrade warning, Foreseen vs. Ambush/Blind (0% invariant + W6),
## CharacterWindow Dual Diagram Preset Editor, EscRouter, TooltipLayer signals, and AC-GL-28 UI-vs-headless parity.

const _MapScreen := preload("res://src/ui/greybox/map_screen.gd")
const _AlertRow := preload("res://src/ui/hud/alert_row.gd")
const _OnboardingHintBanner := preload("res://src/ui/hud/onboarding_hint_banner.gd")


func before() -> void:
	HudReadouts.set_active_loc(TestFixtures.test_loc("en"))


func after() -> void:
	HudReadouts.set_active_loc(null)


static func _collect_label_texts(root: Node) -> Array[String]:
	var out: Array[String] = []
	if root == null:
		return out
	if root is Label:
		out.append((root as Label).text)
	elif root is RichTextLabel:
		out.append((root as RichTextLabel).text)
	elif root is Button:
		var bt: String = (root as Button).text
		if bt != "":
			out.append(bt)
	for ch in root.get_children():
		out.append_array(_collect_label_texts(ch))
	return out


class _StubSession:
	extends RefCounted
	func is_life_over() -> bool:
		return false
	func pending_blocker() -> Dictionary:
		return {"kind": "none", "title": "", "reason": ""}
	func has_pending_event() -> bool:
		return false
	func has_pending_mercy() -> bool:
		return false


static var _gd_small: GameData = null


static func _make_gd() -> GameData:
	if _gd_small == null:
		var base: GameData = TestFixtures.game_data()
		var files_copy: Dictionary = base.registry.files().duplicate()
		var wg: Dictionary = base.world_gen().duplicate(true)
		wg["people"]["world_cultivators"] = 80
		wg["people"]["world_cultivators_min"] = 0
		files_copy["world_generation"] = wg
		var rk: Dictionary = base.file("combat_rankings").duplicate(true)
		rk["enabled"] = false
		files_copy["combat_rankings"] = rk
		_gd_small = GameData.new()
		_gd_small.setup(DataRegistry.from_files(files_copy))
	return _gd_small


static func _make_session(seed_val: int, gd: GameData = null) -> GameSession:
	var use_gd: GameData = gd if gd != null else _make_gd()
	var s: GameSession = TestFixtures.cached_session(
		seed_val,
		{"mode": "roll", "name": "Han Li", "gender": "male", "origin": "tan_tu"},
		use_gd
	)
	if str(s.pending_blocker().get("kind", "none")) == "perk_pick":
		var sv: Dictionary = GameQuery.succession_view(s)
		var offers: Array = Array(sv.get("pending_perk_offer", []))
		if not offers.is_empty():
			s.commit_perk_pick(str(offers[0]))
	return s


func test_alert_row_f1_overflow_and_snooze_rules() -> void:
	var row: Control = auto_free(_AlertRow.new())
	add_child(row)
	var activated: Array = []
	var snoozed: Array = []
	row.alert_activated.connect(func(a: Dictionary): activated.append(str(a.get("id", ""))))
	row.alert_snoozed.connect(func(aid: String): snoozed.append(aid))

	var alerts: Array = [
		{"id": "b1", "group": "blocking", "kind": "modal", "severity": "urgent", "icon_key": "event", "summary": "Blocking 1", "target_window": "event"},
		{"id": "b2", "group": "blocking", "kind": "modal", "severity": "urgent", "icon_key": "mercy", "summary": "Blocking 2", "target_window": "mercy"},
		{"id": "b3", "group": "blocking", "kind": "modal", "severity": "urgent", "icon_key": "perk", "summary": "Blocking 3", "target_window": "perk_pick"},
		{"id": "b4", "group": "blocking", "kind": "modal", "severity": "urgent", "icon_key": "event", "summary": "Blocking 4", "target_window": "event"},
		{"id": "b5", "group": "blocking", "kind": "modal", "severity": "urgent", "icon_key": "event", "summary": "Blocking 5", "target_window": "event"},
		{"id": "w1", "group": "warning", "kind": "warning", "severity": "warn", "icon_key": "lifespan", "summary": "Warn 1", "target_window": "character"},
		{"id": "o1", "group": "opportunity", "kind": "harvest", "severity": "info", "icon_key": "harvest", "summary": "Harvest 1", "target_window": "abode"},
	]
	# Compact cap 4 with 5 blocking -> 3 blocking + "+2 !" blocking overflow + "+2" non-blocking overflow
	row.show_alerts(alerts, true, 640.0)
	assert_bool(row.visible).is_true()
	assert_int(row.visible_alert_count()).is_equal(3)
	assert_int(row.overflow_blocking_count()).is_equal(2)
	assert_int(row.overflow_non_blocking_count()).is_equal(2)
	assert_str(row.blocking_overflow_text()).contains("+2 !")
	assert_str(row.non_blocking_overflow_text()).contains("+2")

	# Wide cap 8 with 1 blocking + 2 non-blocking: click activates, Delete snoozes non-blocking ONLY
	var mix: Array = [alerts[0], alerts[5], alerts[6]]
	row.show_alerts(mix, false, 640.0)
	assert_int(row.visible_alert_count()).is_equal(3)
	var b_blk: Button = row.alert_button("b1")
	var b_warn: Button = row.alert_button("w1")
	assert_object(b_blk).is_not_null()
	assert_object(b_warn).is_not_null()

	b_blk.pressed.emit()
	assert_array(activated).contains(["b1"])

	var del_ev := InputEventKey.new()
	del_ev.pressed = true
	del_ev.keycode = KEY_DELETE
	b_blk.gui_input.emit(del_ev)
	assert_array(snoozed).is_empty()   # blocking alert CANNOT be snoozed

	b_warn.gui_input.emit(del_ev)
	assert_array(snoozed).contains(["w1"])

	var pad_x := InputEventJoypadButton.new()
	pad_x.pressed = true
	pad_x.button_index = JOY_BUTTON_X
	var b_opp: Button = row.alert_button("o1")
	b_opp.gui_input.emit(pad_x)
	assert_array(snoozed).contains(["w1", "o1"])


func test_esc_router_and_turn_controller_escalation() -> void:
	assert_str(EscRouter.pick({"text_input_active": true})).is_equal("text_blur")
	assert_str(EscRouter.pick({"running": true})).is_equal("stop")
	assert_str(EscRouter.pick({"modal_open": true, "running": true})).is_equal("modal")

	var stub := _StubSession.new()
	var tc := TurnController.new(stub)
	tc.reminder_alerts = [{"id": "herbs_ripe", "text": "Herbs ripe", "summary": "Herbs ripe", "escalate_seasons": 0}]
	assert_int(tc.reminder_count()).is_equal(1)
	var rtip: Dictionary = tc.reminder_tooltip()
	assert_str("\n".join(Array(rtip.get("lines", [])))).contains("Herbs ripe")
	assert_bool(bool(tc.gate().ok)).is_true()   # reminders never block End Turn

	tc.check_focus_reason = "bottleneck reached"
	assert_bool(bool(tc.gate().ok)).is_false()
	assert_str(tc.button_label()).is_equal("Check focus: bottleneck reached")

	tc.choose_retreat_until_ripe("r_demo", "Foundation Pill")
	assert_str(tc.focus).is_equal(TurnController.FOCUS_RETREAT_UNTIL_RIPE)
	assert_str(tc.focus_label()).contains("Retreat until ripe")


func test_onboarding_hint_banner_player_settings_and_game_menu_controls() -> void:
	var banner: Control = auto_free(_OnboardingHintBanner.new())
	add_child(banner)
	var wiki_calls: Array[String] = []
	var dismissed_ids: Array[String] = []
	banner.wiki_requested.connect(func(k: String): wiki_calls.append(k))
	banner.hint_dismissed.connect(func(hid: String): dismissed_ids.append(hid))

	banner.show_hint({"id": "hint_first_focus_turn", "summary": "Pick a focus and press End Turn.", "wiki_key": "mua"})
	assert_bool(banner.visible).is_true()
	assert_str(banner.current_hint_id()).is_equal("hint_first_focus_turn")
	var wbtn: Button = banner.wiki_button()
	var dbtn: Button = banner.dismiss_button()
	assert_object(wbtn).is_not_null()
	assert_object(dbtn).is_not_null()
	wbtn.pressed.emit()
	assert_array(wiki_calls).contains(["mua"])
	dbtn.pressed.emit()
	assert_array(dismissed_ids).contains(["hint_first_focus_turn"])
	assert_bool(banner.visible).is_false()

	# PlayerSettings: Life 1 ON, Life 2+ OFF, rate-limited per (season, screen_open_id), locale-rebuild immune
	var gd: GameData = TestFixtures.game_data()
	var ps := PlayerSettings.new(gd.file("ui_windows").get("settings", {}), "")
	assert_bool(ps.should_show_hint("hint_first_focus_turn", 0, true, 3)).is_true()
	assert_bool(ps.should_show_hint("hint_first_focus_turn", 1, true, 3)).is_false()
	assert_bool(ps.increment_hint_shown("hint_first_focus_turn", 1, 10, true)).is_false()   # locale rebuild ignored
	assert_bool(ps.increment_hint_shown("hint_first_focus_turn", 1, 10, false)).is_true()
	assert_bool(ps.increment_hint_shown("hint_first_focus_turn", 1, 10, false)).is_false()  # same (season, open_id)
	assert_bool(ps.increment_hint_shown("hint_first_focus_turn", 1, 11, false)).is_true()
	assert_bool(ps.increment_hint_shown("hint_first_focus_turn", 2, 12, false)).is_true()
	assert_bool(ps.should_show_hint("hint_first_focus_turn", 0, true, 3)).is_false()        # max 3 reached
	ps.reset_seen_hints()
	assert_bool(ps.should_show_hint("hint_first_focus_turn", 0, true, 3)).is_true()

	# GameMenu: New Player Hints + Reset Seen Hints + Notification Settings mute-by-kind
	var menu: GameMenu = auto_free(GameMenu.new())
	menu.loc = TestFixtures.test_loc("en", gd)
	add_child(menu)
	menu.configure(gd.file("ui_windows"))
	menu.settings = ps
	var resets: Array[bool] = []
	var mutes: Array = []
	menu.hints_reset_requested.connect(func(): resets.append(true))
	menu.alert_kind_mute_changed.connect(func(k: String, m: bool): mutes.append([k, m]))
	menu.open_menu("settings", null, false)
	var reset_btn: Button = menu.find_child("ResetSeenHintsBtn", true, false) as Button
	assert_object(reset_btn).is_not_null()
	reset_btn.pressed.emit()
	assert_int(resets.size()).is_equal(1)

	var notif_toggle: Button = menu.find_child("NotificationSettingsToggle", true, false) as Button
	assert_object(notif_toggle).is_not_null()
	notif_toggle.pressed.emit()
	var mute_chk: CheckButton = menu.find_child("MuteToggle_field", true, false) as CheckButton
	assert_object(mute_chk).is_not_null()
	mute_chk.button_pressed = true
	assert_bool(mutes.size() >= 1 and mutes[-1][0] == "field" and bool(mutes[-1][1])).is_true()


func test_focus_comparison_check_focus_risk_bands_and_frontend_block() -> void:
	var fc: FocusComparison = auto_free(FocusComparison.new())
	fc.loc = TestFixtures.test_loc("en")
	add_child(fc)
	var opts: Array = [
		{"id": TurnController.FOCUS_CULTIVATE, "label": "Cultivate", "note": "safe here", "enabled": true, "risk_band": "none"},
		{"id": TurnController.FOCUS_EXPLORE, "label": "Explore", "note": "wilderness", "enabled": true, "risk_band": "high"},
		{
			"id": TurnController.FOCUS_RETREAT_UNTIL_RIPE,
			"label": "Retreat Until Ripe",
			"note": "4 seasons",
			"enabled": true,
			"risk_band": "low",
			"retreat_preview": {
				"ok": true, "seasons_spent": 4, "harvest_summary": "Azure Spirit Grass ×6",
				"stopping_conditions": ["bottleneck", "blocking event", "Esc Stop"],
			},
		},
	]
	fc.open(opts, TurnController.FOCUS_CULTIVATE, "Check focus: cultivation bottleneck reached")
	var banner: Control = fc.find_child("CheckFocusBanner", true, false) as Control
	assert_object(banner).is_not_null()
	var card_cult: Control = fc.find_child("OptionCard_cultivate", true, false) as Control
	var card_exp: Control = fc.find_child("OptionCard_explore", true, false) as Control
	assert_object(card_cult).is_not_null()
	assert_object(card_exp).is_not_null()
	assert_str("\n".join(_collect_label_texts(card_cult))).contains("Safe")
	assert_str("\n".join(_collect_label_texts(card_exp))).contains("High risk")
	var ripe_box: Control = fc.find_child("RetreatRipePreviewBox", true, false) as Control
	assert_object(ripe_box).is_not_null()

	# ADR-0007 4-key frontend block parser resilience
	var parsed: Dictionary = _MapScreen.parse_frontend_block({
		"outliner_pins": ["p1", "p2"],
		"focus_baselines": {"Explore": "mild"},
		"once_per_bottleneck": true,
		"once_per_lifespan": true,
	})
	assert_bool(bool(parsed.has_pins)).is_true()
	assert_int(Array(parsed.outliner_pins).size()).is_equal(2)
	assert_str(str(Dictionary(parsed.focus_baselines).get("Explore", ""))).is_equal("mild")
	assert_bool(bool(parsed.once_per_bottleneck)).is_true()
	assert_bool(bool(parsed.once_per_lifespan)).is_true()


func test_abode_plant_plan_apply_and_manual_sow_downgrade_warning() -> void:
	var ab: AbodeScreen = auto_free(AbodeScreen.new())
	add_child(ab)
	var actions: Array = []
	ab.action_requested.connect(func(act: String, args: Array): actions.append([act, args]))
	ab.manual_sow_evaluator = func(_pi: int, _hid: String) -> Dictionary:
		return {"ok": true, "downgrade": true, "b_plan": 2, "b_manual": 1, "warning": "Manual sow drops batches from 2 to 1."}
	ab.show_view(AbodeScreen.sample_plant_plan_view(), "", false)

	var sec: Control = ab.find_child("Section_plant_plan", true, false) as Control
	assert_object(sec).is_not_null()
	var texts: String = "\n".join(_collect_label_texts(sec))
	assert_str(texts).contains("2")
	assert_str(texts).contains("P_none")
	assert_str(texts).contains("DOWNGRADE")

	# Confirm-in-place Apply Plan button
	var apply_btn: Button = ab.find_child("ApplyPlanBtn", true, false) as Button
	assert_object(apply_btn).is_not_null()
	apply_btn.pressed.emit()
	assert_array(actions).is_empty()   # first click arms confirm-in-place
	var apply_box: Control = ab.find_child("ApplyPlanBox", true, false) as Control
	assert_object(apply_box).is_not_null()
	var confirm_btn: Button = null
	for b in apply_box.find_children("*", "Button", true, false):
		if (b as Button).text.to_lower().contains("confirm"):
			confirm_btn = b as Button
			break
	assert_object(confirm_btn).is_not_null()
	confirm_btn.pressed.emit()
	assert_int(actions.size()).is_equal(1)
	assert_str(str(actions[0][0])).is_equal("apply_plant_plan")

	# Grade-1 unpaid wording fix check
	var all_txt: String = "\n".join(_collect_label_texts(ab))
	assert_str(all_txt).not_contains("upkeep unpaid")


func test_foreseen_vs_ambush_zero_percent_w6_and_dual_diagram_presets() -> void:
	# Foreseen formatting vs Ambush/Blind zero-% invariant
	var f_fmt: Dictionary = HudReadouts.format_foreseen_odds({"p_hat": 0.74, "ci_95": 0.06, "wilson_lo": 0.65, "n_trials": 200})
	assert_str(str(f_fmt.text)).is_equal("74%")
	assert_str(str(f_fmt.detail)).contains("65%")

	var q_fmt: Dictionary = HudReadouts.format_qualitative_band({"mode": "qualitative_band", "band_key": "even", "situation": "ambush"})
	assert_str(str(q_fmt.pill_text)).not_contains("%")
	assert_str(str(q_fmt.band_display)).not_contains("%")
	assert_str("\n".join(Array(q_fmt.tooltip_lines))).not_contains("%")

	# FightScreen Fight Prep overlay: Ambush/Blind MUST have ZERO '%' anywhere in FightPrepOddsPanel + non-spoiler W6 chip
	var fs: FightScreen = auto_free(FightScreen.new())
	add_child(fs)
	fs.open_fight_prep({
		"situation": "ambush",
		"held_prep": [],
		"has_slotted_shield_ward": false,
		"slotted_phu_bao": {},
		"odds_preview": {
			"mode": "qualitative_band",
			"situation": "ambush",
			"chance": -1.0,
			"band": "close",
			"band_label": "Close",
			"enemy_talisman_caution": true,
			"alarm_stepped": true,
		},
	})
	var odds_panel: Control = fs.find_child("FightPrepOddsPanel", true, false) as Control
	assert_object(odds_panel).is_not_null()
	var panel_txt: String = "\n".join(_collect_label_texts(odds_panel))
	assert_str(panel_txt).not_contains("%")
	assert_str(panel_txt).contains("Talisman caution")
	assert_str(panel_txt).contains("Alarm Array")
	assert_object(fs.find_child("FightPrepW6Chip", true, false)).is_not_null()

	# CharacterWindow Dual Diagram Preset Editor
	var cw: CharacterWindow = auto_free(CharacterWindow.new())
	add_child(cw)
	var cw_actions: Array = []
	cw.action_requested.connect(func(act: String, args: Array): cw_actions.append([act, args]))
	cw.show_view({
		"name": "Test Cultivator", "realm_label": "Foundation Early",
		"formations": CharacterWindow.sample_dual_presets_formations(),
		"cultivation": {}, "talents": [], "traits": [], "roots": [], "vitals": [], "cong_phap": [],
	}, "formation", false)
	assert_object(cw.find_child("PresetSwitcherRow", true, false)).is_not_null()
	assert_object(cw.find_child("PresetNoticesBox", true, false)).is_not_null()
	assert_str(cw.formation_preset_slot()).is_equal("foreseen")
	var lay_f: Button = cw.find_child("LayToggle", true, false) as Button
	assert_bool(lay_f.disabled).is_false()

	cw.set_formation_preset_slot("ambush")
	assert_str(cw.formation_preset_slot()).is_equal("ambush")
	var lay_a: Button = cw.find_child("LayToggle", true, false) as Button
	assert_bool(lay_a.disabled).is_true()
	var f_plain: Button = cw.find_child("Formation_plain", true, false) as Button
	assert_object(f_plain).is_not_null()
	f_plain.pressed.emit()
	assert_int(cw_actions.size()).is_equal(1)
	assert_str(str(cw_actions[0][0])).is_equal("set_diagram_preset")
	assert_str(str(cw_actions[0][1][0])).is_equal("ambush")


func test_tooltip_layer_signals_and_action_diff_delta_guards() -> void:
	var tips: TooltipLayer = auto_free(TooltipLayer.new())
	add_child(tips)
	var opened_events: Array = []
	var locked_events: Array = []
	tips.tooltip_opened.connect(func(sid: String, _c: Dictionary): opened_events.append(sid))
	tips.tooltip_locked.connect(func(cnt: int): locked_events.append(cnt))
	var btn: Button = auto_free(Button.new())
	add_child(btn)
	TooltipLayer.set_tip(btn, {"title": "Test Tip", "summary": "Test summary"})
	btn.grab_focus()
	var q_ev := InputEventKey.new()
	q_ev.pressed = true
	q_ev.keycode = KEY_Q
	q_ev.physical_keycode = KEY_Q
	tips._input(q_ev)
	assert_int(opened_events.size()).is_equal(1)
	assert_int(locked_events.size()).is_equal(1)
	assert_int(int(locked_events[0])).is_equal(1)
	tips.close_all()

	# Rating unrated (-1 -> >= 0) seasonal delta guard
	assert_float(_MapScreen.box_delta_for("power", -1.0, 1250.0)).is_equal(0.0)
	assert_float(_MapScreen.box_delta_for("stones", 100.0, 250.0)).is_equal(150.0)


func test_ac_gl_28_ui_vs_headless_determinism_parity() -> void:
	var gd: GameData = _make_gd()
	var seed_sess: GameSession = _make_session(104729, gd)
	var init_json: String = JSON.stringify(seed_sess.to_dict(), "", false, true)
	seed_sess.shutdown()

	var llm_ui := LlmService.new(gd)
	llm_ui.enabled = false
	var s_ui := GameSession.new(gd, llm_ui, TestFixtures.tree())
	s_ui.ratings_background = false
	assert_bool(bool(s_ui.load_dict(JSON.parse_string(init_json)).get("ok", false))).is_true()

	var llm_hd := LlmService.new(gd)
	llm_hd.enabled = false
	var s_hd := GameSession.new(gd, llm_hd, TestFixtures.tree())
	s_hd.ratings_background = false
	assert_bool(bool(s_hd.load_dict(JSON.parse_string(init_json)).get("ok", false))).is_true()

	var before_ui_rng: int = s_ui.rng.state
	var before_hd_rng: int = s_hd.rng.state
	assert_int(before_ui_rng).is_equal(before_hd_rng)

	for step_i in 4:
		var r0: int = s_ui.rng.state
		var d0_ui: String = JSON.stringify(s_ui.to_dict(), "", false, true).sha256_text()
		var d0_hd: String = JSON.stringify(s_hd.to_dict(), "", false, true).sha256_text()
		var snap_before: Dictionary = StateSnapshot.take(s_ui)
		assert_int(s_ui.rng.state).is_equal(r0)
		var _alerts: Array = Advisor.alerts(s_ui)
		assert_int(s_ui.rng.state).is_equal(r0)
		var _fp: Dictionary = GameQuery.focus_previews(s_ui)
		assert_int(s_ui.rng.state).is_equal(r0)
		var _pp: Dictionary = GameQuery.plant_plan(s_ui)
		assert_int(s_ui.rng.state).is_equal(r0)
		var _fm: Dictionary = GameQuery.formations(s_ui)
		assert_int(s_ui.rng.state).is_equal(r0)
		var _rr: Dictionary = GameQuery.retreat_until_ripe_preview(s_ui)
		assert_int(s_ui.rng.state).is_equal(r0)
		var _hints: Array = Advisor.active_onboarding_hints(s_ui, {"on_map_screen": true, "focus_taken": step_i > 0})
		assert_int(s_ui.rng.state).is_equal(r0)
		var _ev_q: Dictionary = GameQuery.pending_event(s_ui)
		assert_int(s_ui.rng.state).is_equal(r0)
		var d1_ui: String = JSON.stringify(s_ui.to_dict(), "", false, true).sha256_text()
		assert_str(d0_ui).is_equal(d0_hd)
		assert_str(d1_ui).is_equal(d0_ui)

		# Apply identical actions to both sessions
		if s_ui.has_pending_event():
			var _co: Dictionary = Advisor.choice_odds(s_ui, 0)
			assert_int(s_ui.rng.state).is_equal(r0)
			s_ui.choose(0)
			s_hd.choose(0)
		elif s_ui.has_pending_mercy():
			s_ui.choose_mercy(false)
			s_hd.choose_mercy(false)
		else:
			if step_i % 2 == 0:
				s_ui.cultivate(1)
				s_hd.cultivate(1)
			else:
				s_ui.explore()
				s_hd.explore()

		var snap_after: Dictionary = StateSnapshot.take(s_ui)
		var _diff_action: Array = StateSnapshot.diff(snap_before, snap_after, s_ui.gd, "action")
		assert_int(s_ui.rng.state).is_equal(s_hd.rng.state)

	var d_ui: Dictionary = s_ui.to_dict()
	var d_hd: Dictionary = s_hd.to_dict()
	var diff_keys: Array[String] = []
	for k in d_ui.keys():
		var a_s: String = JSON.stringify(d_ui[k], "", false, true)
		var b_s: String = JSON.stringify(d_hd.get(k, null), "", false, true)
		if a_s != b_s:
			diff_keys.append(str(k))
	assert_array(diff_keys).is_empty()
	var h_ui: String = JSON.stringify(d_ui, "", false, true).sha256_text()
	var h_hd: String = JSON.stringify(d_hd, "", false, true).sha256_text()
	assert_str(h_ui).is_equal(h_hd)
	assert_int(s_ui.rng.state).is_equal(s_hd.rng.state)
	s_ui.shutdown()
	s_hd.shutdown()
