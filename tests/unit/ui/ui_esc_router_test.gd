extends DaoTestSuite
## EscRouter (design/ux/hud.md, Platform Adaptation: Esc; acceptance criteria "Windows, Esc and focus"): the focused
## window first, then the ranked list, one thing per press.


func test_a_pointer_locked_tooltip_over_a_focused_summary_closes_the_summary_first() -> void:
	var s := {"focus": "z7", "z7_open": true, "tooltip_open": true}
	assert_eq(EscRouter.pick(s), "z7", "first Esc closes the summary")
	s.focus = ""
	s.z7_open = false
	assert_eq(EscRouter.pick(s), "tooltip", "second Esc closes the tooltip")


func test_a_tooltip_opened_with_q_from_a_panel_closes_before_the_panel() -> void:
	assert_eq(EscRouter.pick({"focus": "tooltip", "tooltip_open": true, "panel_open": true}), "tooltip")
	assert_eq(EscRouter.pick({"focus": "panel", "panel_open": true}), "panel", "then the panel, focus back on it")


func test_an_armed_confirm_is_cancelled_before_a_pointer_locked_tooltip_closes() -> void:
	var s := {"confirm_armed": true, "tooltip_open": true}
	assert_eq(EscRouter.pick(s), "confirm")
	s.confirm_armed = false
	assert_eq(EscRouter.pick(s), "tooltip")


func test_the_banner_is_skipped_first() -> void:
	assert_eq(EscRouter.pick({"banner": true, "tooltip_open": true, "confirm_armed": true}), "banner")


func test_a_focused_panel_over_a_blocking_card_closes_and_the_card_is_only_minimised_after() -> void:
	assert_eq(EscRouter.pick({"focus": "panel", "panel_open": true, "z7_open": true, "card_blocking": true}), "panel")
	assert_eq(EscRouter.pick({"focus": "z7", "z7_open": true, "card_blocking": true}), "card", "minimised, never dismissed")


func test_a_closed_door_run_goes_on_when_a_focused_panel_closes() -> void:
	assert_eq(EscRouter.pick({"focus": "panel", "panel_open": true, "running": true}), "panel")
	assert_eq(EscRouter.pick({"running": true}), "stop", "Esc again stops the run")


func test_a_modal_takes_esc_whatever_has_focus() -> void:
	assert_eq(EscRouter.pick({"modal_open": true, "focus": "panel", "tooltip_open": true}), "modal")


func test_with_nothing_open_esc_opens_the_game_menu_and_in_a_fight_only_settings() -> void:
	assert_eq(EscRouter.pick({}), "menu")
	assert_eq(EscRouter.pick({"in_fight": true, "tooltip_open": true}), "settings")


func test_unfocused_panels_close_in_the_ranked_order() -> void:
	assert_eq(EscRouter.pick({"panel_open": true, "places_open": true}), "panel")
	assert_eq(EscRouter.pick({"places_open": true}), "places")


class _FullScreenStub extends GameWindow:
	var _k: String
	func _init(k: String) -> void:
		super._init()
		_k = k
	func kind() -> String:
		return _k
	func window_title(_v: Dictionary) -> String:
		return _k
	func _build() -> void:
		line(_k)


static func _key_ev(code: Key, ctrl: bool = false, alt: bool = false) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = true
	ev.ctrl_pressed = ctrl
	ev.alt_pressed = alt
	return ev


func test_full_screen_esc_closes_open_tooltips_before_escaping_host() -> void:
	var map_screen_script: GDScript = load("res://src/ui/greybox/map_screen.gd") as GDScript
	assert_true(map_screen_script != null, "map_screen.gd script loads")
	var full: FullScreenHost = auto_free(FullScreenHost.new())
	var tips: TooltipLayer = auto_free(TooltipLayer.new())
	add_child(full)
	add_child(tips)
	full.register(_FullScreenStub.new("dao_do"))
	full.back_requested.connect(full.close_screen)
	full.open_view("dao_do", {})
	tips.chain.open_keyboard("tip1", {"title": "Dao Mark"})
	tips._sync()
	assert_true(full.visible and tips.is_open(), "both full screen and tooltip start open")

	var esc_ev := _key_ev(KEY_ESCAPE)
	var first_action: String = map_screen_script.call("route_full_screen_key", esc_ev, null, tips.is_open(), true, "dao_do", "")
	assert_eq(first_action, "tooltip", "first Esc closes open tooltip before exiting FullScreenHost")
	tips.close_top()
	assert_false(tips.is_open(), "tooltip closed on first Esc")
	assert_true(full.visible, "FullScreenHost stays open when tooltip consumed Esc")

	var second_action: String = map_screen_script.call("route_full_screen_key", esc_ev, null, tips.is_open(), true, "dao_do", "")
	assert_eq(second_action, "escape", "second Esc escapes FullScreenHost once tooltips are closed")
	full.escape()
	assert_false(full.visible, "FullScreenHost closes on second Esc")


func test_full_screen_hotkeys_ignore_ctrl_alt_and_text_input_focus() -> void:
	var map_screen_script: GDScript = load("res://src/ui/greybox/map_screen.gd") as GDScript
	var le: LineEdit = auto_free(LineEdit.new())
	var te: TextEdit = auto_free(TextEdit.new())
	var btn: Button = auto_free(Button.new())

	# Ctrl+A / Ctrl+D / Alt+A / Alt+D must never close FullScreenHost.
	assert_eq(map_screen_script.call("route_full_screen_key", _key_ev(KEY_A, true, false), btn, false, true, "abode", "abode"),
		"", "Ctrl+A is ignored inside FullScreenHost (e.g. select-all in text fields)")
	assert_eq(map_screen_script.call("route_full_screen_key", _key_ev(KEY_D, true, false), btn, false, true, "dao_do", "dao_do"),
		"", "Ctrl+D is ignored inside FullScreenHost")
	assert_eq(map_screen_script.call("route_full_screen_key", _key_ev(KEY_A, false, true), btn, false, true, "abode", "abode"),
		"", "Alt+A is ignored inside FullScreenHost")
	assert_eq(map_screen_script.call("route_full_screen_key", _key_ev(KEY_D, false, true), btn, false, true, "dao_do", "dao_do"),
		"", "Alt+D is ignored inside FullScreenHost")

	# Typing A or D inside a LineEdit or TextEdit must not close FullScreenHost.
	assert_eq(map_screen_script.call("route_full_screen_key", _key_ev(KEY_D), le, false, true, "dao_do", "dao_do"),
		"", "plain D with LineEdit focus does not close FullScreenHost")
	assert_eq(map_screen_script.call("route_full_screen_key", _key_ev(KEY_A), te, false, true, "abode", "abode"),
		"", "plain A with TextEdit focus does not close FullScreenHost")

	# Plain A/D without modifiers or text focus still closes its matching FullScreenHost; Ctrl+S/L reach menu.
	assert_eq(map_screen_script.call("route_full_screen_key", _key_ev(KEY_D), btn, false, true, "dao_do", "dao_do"),
		"close_hotkey", "unmodified D closes dao_do when focus is not a text input")
	assert_eq(map_screen_script.call("route_full_screen_key", _key_ev(KEY_A), null, false, true, "abode", "abode"),
		"close_hotkey", "unmodified A closes abode when focus is null")
	assert_eq(map_screen_script.call("route_full_screen_key", _key_ev(KEY_S, true, false), le, false, true, "dao_do", ""),
		"menu_save", "Ctrl+S still routes to Save menu")
	assert_eq(map_screen_script.call("route_full_screen_key", _key_ev(KEY_L, true, false), le, false, true, "dao_do", ""),
		"menu_load", "Ctrl+L still routes to Load menu")
