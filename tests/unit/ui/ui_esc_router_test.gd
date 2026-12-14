extends DaoTestSuite
## EscRouter (design/ux/hud.md, Platform Adaptation: Esc; acceptance criteria "Windows, Esc and focus"): the focused
## window first, then the ranked list, one thing per press.

const _MapScreenScript := preload("res://src/ui/greybox/map_screen.gd")

var _map_screens: Array[Control] = []


static func _collect_unparented_nodes(obj: Object, visited: Dictionary, out: Array[Node]) -> void:
	if obj == null or not is_instance_valid(obj):
		return
	var oid: int = obj.get_instance_id()
	if visited.has(oid):
		return
	visited[oid] = true
	for prop in obj.get_property_list():
		var v: Variant = obj.get(str(prop.name))
		if v is Node and is_instance_valid(v):
			var n := v as Node
			_collect_unparented_nodes(n, visited, out)
			if n.get_parent() == null:
				out.append(n)


func after_test() -> void:
	for ms in _map_screens:
		if is_instance_valid(ms):
			var visited: Dictionary = {}
			var orphans: Array[Node] = []
			_collect_unparented_nodes(ms, visited, orphans)
			for n in orphans:
				if is_instance_valid(n) and n != ms and n.get_parent() == null:
					n.free()
	_map_screens.clear()
	super()


func _make_map_screen() -> Control:
	var ms: Control = auto_free(_MapScreenScript.new())
	_map_screens.append(ms)
	return ms


func test_fresh_map_screen_people_list_starts_hidden() -> void:
	var ms: Control = auto_free(_MapScreenScript.new())
	_map_screens.append(ms)
	assert_false(
		ms._people_list.visible,
		"freshly instantiated MapScreen starts with legacy _people_list hidden before _ready()/_install_session()"
	)
	assert_true(
		ms._can_quick_save_load(true),
		"freshly instantiated MapScreen allows quick save/load without calling _hide_legacy_people_list()"
	)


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


class _AuctionHouseStub extends AuctionHouse:
	func _build() -> void:
		pass


static func _key_ev(code: Key, ctrl: bool = false, alt: bool = false, meta: bool = false) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = true
	ev.ctrl_pressed = ctrl
	ev.alt_pressed = alt
	ev.meta_pressed = meta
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


# --- F1/F5/F9 shortcut arbitration & _open_wiki() suspension safety (2026-12-14 C1-E) ----------------

func test_full_screen_f1_f5_f9_allowed_in_safe_workshop() -> void:
	var btn: Button = auto_free(Button.new())
	assert_eq(_MapScreenScript.route_full_screen_shortcut(_key_ev(KEY_F1), btn, false),
		"wiki", "F1 opens Wiki inside a safe full-screen workshop")
	assert_eq(_MapScreenScript.route_full_screen_shortcut(_key_ev(KEY_F5), btn, false),
		"quicksave", "F5 triggers Quicksave inside a safe full-screen workshop")
	assert_eq(_MapScreenScript.route_full_screen_shortcut(_key_ev(KEY_F9), null, false),
		"quickload", "F9 triggers Quickload inside a safe full-screen workshop")

	var ms: Control = _make_map_screen()
	ms._full.register(_FullScreenStub.new("dao_do"))
	ms._full.open_view("dao_do", {"ok": true})
	assert_true(ms._full.visible and ms._full.current() != null, "dao_do workshop opens on FullScreenHost")
	assert_false(ms._is_in_locked_full_screen(), "dao_do workshop is not a locked full screen")
	assert_true(ms._can_quick_save_load(true), "F5/F9 quick save/load permitted inside safe dao_do workshop")
	await get_tree().process_frame


func test_full_screen_f1_f5_f9_blocked_in_locked_screens() -> void:
	var btn: Button = auto_free(Button.new())
	assert_eq(_MapScreenScript.route_full_screen_shortcut(_key_ev(KEY_F1), btn, true),
		"blocked_locked", "F1 is consumed and blocked inside locked full screens")
	assert_eq(_MapScreenScript.route_full_screen_shortcut(_key_ev(KEY_F5), btn, true),
		"blocked_locked", "F5 is consumed and blocked inside locked full screens")
	assert_eq(_MapScreenScript.route_full_screen_shortcut(_key_ev(KEY_F9), btn, true),
		"blocked_locked", "F9 is consumed and blocked inside locked full screens")

	var ms: Control = _make_map_screen()
	ms._full.register(_AuctionHouseStub.new())
	ms._full.open_view("auction", {"ok": true})
	assert_true(ms._full.visible and ms._full.current() != null, "AuctionHouse opens on FullScreenHost")
	assert_true(ms._is_in_locked_full_screen(), "AuctionHouse is recognized as a locked full screen")
	assert_false(ms._can_quick_save_load(true), "F5/F9 quick save/load blocked inside AuctionHouse")

	ms._full._current = ms._tribulation_screen
	ms._full.visible = true
	assert_true(ms._is_in_locked_full_screen(), "TribulationScreen is recognized as a locked full screen")
	assert_false(ms._can_quick_save_load(true), "F5/F9 quick save/load blocked inside TribulationScreen")

	ms._full._current = ms._succession_screen
	ms._full.visible = true
	assert_true(ms._is_in_locked_full_screen(), "SuccessionScreen is recognized as a locked full screen")
	assert_false(ms._can_quick_save_load(true), "F5/F9 quick save/load blocked inside SuccessionScreen")
	await get_tree().process_frame


func test_full_screen_f1_f5_f9_suppressed_by_focused_text_input_and_modifiers() -> void:
	var le: LineEdit = auto_free(LineEdit.new())
	var te: TextEdit = auto_free(TextEdit.new())
	var btn: Button = auto_free(Button.new())

	for code in [KEY_F1, KEY_F5, KEY_F9]:
		assert_eq(_MapScreenScript.route_full_screen_shortcut(_key_ev(code), le, false),
			"", "LineEdit focus suppresses F1/F5/F9 shortcut")
		assert_eq(_MapScreenScript.route_full_screen_shortcut(_key_ev(code), te, false),
			"", "TextEdit focus suppresses F1/F5/F9 shortcut")
		assert_eq(_MapScreenScript.route_full_screen_shortcut(_key_ev(code, true, false, false), btn, false),
			"", "Ctrl modifier suppresses bare F1/F5/F9 shortcut")
		assert_eq(_MapScreenScript.route_full_screen_shortcut(_key_ev(code, false, true, false), btn, false),
			"", "Alt modifier suppresses bare F1/F5/F9 shortcut")
		assert_eq(_MapScreenScript.route_full_screen_shortcut(_key_ev(code, false, false, true), btn, false),
			"", "Meta modifier suppresses bare F1/F5/F9 shortcut")

	assert_eq(_MapScreenScript.route_full_screen_shortcut(_key_ev(KEY_F2), btn, false),
		"", "unrelated function key returns empty action")


func test_open_wiki_blocked_by_busy_job_never_strands_workshop() -> void:
	var ms: Control = _make_map_screen()
	var s: GameSession = track_session(TestFixtures.minimal_session(4242))
	ms.session = s
	ms.turn = TurnController.new(s)
	ms.turn.resolving = true
	ms._full.register(_FullScreenStub.new("dao_do"))
	ms._full.open_view("dao_do", {"ok": true})
	assert_true(ms._full.visible and ms._full.current() != null, "dao_do workshop starts visible")
	ms._win.register(_FullScreenStub.new("wiki"))
	ms._win.reader = func(k: String, _subj: String) -> Dictionary:
		return {"title": "Wiki"} if k == "wiki" else {}

	var opened: bool = ms._open_wiki("")
	assert_false(opened, "_open_wiki returns false while a background turn/job is resolving")
	assert_false(ms._win.visible, "Wiki host remains closed when blocked by busy job")
	assert_true(ms._full.visible, "active full-screen workshop stays visible and is never stranded")
	assert_false(ms._wiki_suspended_full, "_wiki_suspended_full remains false when Wiki did not open")
	await get_tree().process_frame


func test_open_wiki_failed_reader_never_strands_suspended_workshop() -> void:
	var ms: Control = _make_map_screen()
	ms.session = track_session(TestFixtures.minimal_session(4242))
	ms._full.register(_FullScreenStub.new("refining"))
	ms._full.open_view("refining", {"ok": true})
	assert_true(ms._full.visible and ms._full.current() != null, "refining workshop starts visible")
	ms._win.register(_FullScreenStub.new("wiki"))
	ms._win.reader = func(_k: String, _subj: String) -> Dictionary:
		return {}

	var opened_empty: bool = ms._open_wiki("missing_term")
	assert_false(opened_empty, "_open_wiki returns false when Wiki reader returns empty dictionary")
	assert_false(ms._win.visible, "Wiki host remains closed on reader failure")
	assert_true(ms._full.visible, "refining workshop stays visible on Wiki reader failure")
	assert_false(ms._wiki_suspended_full, "_wiki_suspended_full stays false on Wiki reader failure")

	# Also verify unregistered wiki window refuses cleanly without stranding workshop
	var ms_no_wiki: Control = _make_map_screen()
	ms_no_wiki.session = track_session(TestFixtures.minimal_session(4243))
	ms_no_wiki._full.register(_FullScreenStub.new("talismans"))
	ms_no_wiki._full.open_view("talismans", {"ok": true})
	assert_true(ms_no_wiki._full.visible and ms_no_wiki._full.current() != null, "talismans workshop starts visible")
	var opened_unreg: bool = ms_no_wiki._open_wiki("")
	assert_false(opened_unreg, "_open_wiki returns false when wiki window is not registered")
	assert_true(ms_no_wiki._full.visible, "talismans workshop stays visible when wiki window is missing")
	assert_false(ms_no_wiki._wiki_suspended_full, "_wiki_suspended_full stays false when wiki window is missing")
	await get_tree().process_frame


func test_open_wiki_suspends_workshop_on_success_and_restores_on_close() -> void:
	var ms: Control = _make_map_screen()
	ms.session = track_session(TestFixtures.minimal_session(4242))
	ms._full.register(_FullScreenStub.new("abode"))
	ms._full.open_view("abode", {"ok": true})
	assert_true(ms._full.visible and ms._full.current() != null, "abode workshop starts visible")
	ms._win.register(_FullScreenStub.new("wiki"))
	ms._win.reader = func(k: String, _subj: String) -> Dictionary:
		return {"title": "Wiki"} if k == "wiki" else {}
	ms._win.closed.connect(ms._on_window_closed)
	ms._tips.chain.open_keyboard("tip_abode", {"title": "Cave Abode"})
	ms._tips._sync()
	assert_true(ms._tips.is_open(), "tooltip starts open over abode workshop")

	var opened: bool = ms._open_wiki("abode_term")
	assert_true(opened, "_open_wiki returns true when Wiki opens cleanly")
	assert_true(ms._win.visible and ms._win.current_kind() == "wiki", "Wiki window is open")
	assert_true(ms._wiki_suspended_full, "workshop suspension flag is armed only after Wiki opens")
	assert_false(ms._full.visible, "active workshop is suspended hidden behind Wiki")
	assert_true(ms._full.has_suspended_screen(), "FullScreenHost retains suspended abode workshop")
	assert_false(ms._tips.is_open(), "open tooltips close once Wiki opens")

	ms._win.close_panel()
	assert_false(ms._win.visible, "Wiki closes cleanly")
	assert_false(ms._wiki_suspended_full, "closing Wiki disarms suspension flag")
	assert_true(ms._full.visible, "closing Wiki restores suspended workshop visibility")
	assert_eq(ms._full.current().kind(), "abode", "restored workshop is still abode")
	await get_tree().process_frame


func test_open_wiki_nested_link_failure_preserves_existing_suspended_workshop() -> void:
	var ms: Control = _make_map_screen()
	ms.session = track_session(TestFixtures.minimal_session(4242))
	ms._full.register(_FullScreenStub.new("dao_do"))
	ms._full.open_view("dao_do", {"ok": true})
	assert_true(ms._full.visible and ms._full.current() != null, "dao_do workshop starts visible")
	ms._win.register(_FullScreenStub.new("wiki"))
	ms._win.reader = func(k: String, _subj: String) -> Dictionary:
		return {"title": "Wiki"} if k == "wiki" else {}
	ms._win.closed.connect(ms._on_window_closed)

	assert_true(ms._open_wiki("index"), "initial Wiki open suspends dao_do workshop")
	assert_true(ms._wiki_suspended_full and not ms._full.visible, "workshop is suspended while Wiki is open")

	# Simulate a broken nested term link while Wiki is already open over the suspended workshop
	ms._win.reader = func(_k: String, _subj: String) -> Dictionary:
		return {}
	assert_false(ms._open_wiki("broken_term"), "failed nested Wiki term returns false")
	assert_true(ms._win.visible, "previous Wiki page remains open after failed nested navigation")
	assert_true(ms._wiki_suspended_full, "existing workshop suspension flag remains armed")

	ms._win.close_panel()
	assert_false(ms._wiki_suspended_full, "closing Wiki clears suspension flag")
	assert_true(ms._full.visible and ms._full.current().kind() == "dao_do",
		"closing Wiki still restores suspended dao_do workshop after failed nested link")
	await get_tree().process_frame
