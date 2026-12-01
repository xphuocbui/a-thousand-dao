extends DaoTestSuite
## ADR-0006 Decision 6 & hud.md:544-549 compliance tests for TurnController:
## 1) button_label() and gate() check `if resolving:` FIRST and read NOTHING from _session while running.
## 2) gate() enforces the full hud.md inhibitor chain in order without reading mutable _session.life_over.
## 3) after_turn() resets focus_yield_pct = 100 ONLY when result.ok == true.


class SpySession:
	extends RefCounted
	var read_count: int = 0
	var life_over: bool = false             # Mutable field that TurnController MUST NEVER read directly!
	var life_over_method_value: bool = false
	var blocker: Dictionary = {"kind": "none", "title": "", "reason": ""}
	var pending_event: bool = false
	var pending_mercy: bool = false

	func is_life_over() -> bool:
		read_count += 1
		return life_over_method_value

	func pending_blocker() -> Dictionary:
		read_count += 1
		return blocker

	func has_pending_event() -> bool:
		read_count += 1
		return pending_event

	func has_pending_mercy() -> bool:
		read_count += 1
		return pending_mercy

	func run(action: Callable) -> Dictionary:
		return action.call()

	func cultivate(_n: int) -> Dictionary:
		return {"ok": true, "lines": []}

	func explore() -> Dictionary:
		return {"ok": true, "lines": []}

	func mission() -> Dictionary:
		return {"ok": true, "lines": []}

	func travel(_dest: String) -> Dictionary:
		return {"ok": true, "lines": []}


class LegacyMercySession:
	extends RefCounted
	var pending_event: bool = false
	var pending_mercy: bool = false

	func has_pending_event() -> bool:
		return pending_event

	func has_pending_mercy() -> bool:
		return pending_mercy


func test_resolving_checks_first_and_reads_nothing_from_session() -> void:
	var s := SpySession.new()
	s.pending_event = true
	s.life_over_method_value = true
	s.blocker = {"kind": "event", "title": "Trap", "reason": "Waiting"}
	var tc := TurnController.new(s)
	tc.resolving = true

	assert_eq(tc.button_label(), "The world turns…", "resolving outranks every label including pending event")
	var g: Dictionary = tc.gate()
	assert_false(bool(g.ok), "resolving blocks gate")
	assert_eq(str(g.get("blocker", "")), "resolving")
	assert_eq(s.read_count, 0, "ADR-0006 Decision 6: ZERO session reads while resolving == true")


func test_gate_never_reads_mutable_life_over_property_directly() -> void:
	var s := SpySession.new()
	s.life_over = true                  # Raw mutable field set true...
	s.life_over_method_value = false    # ...while allowlisted is_life_over() returns false
	var tc := TurnController.new(s)
	assert_true(bool(tc.gate().ok), "gate ignores raw mutable _session.life_over")

	s.life_over = false
	s.life_over_method_value = true
	var g: Dictionary = tc.gate()
	assert_false(bool(g.ok), "gate honors allowlisted is_life_over()")
	assert_eq(str(g.get("blocker", "")), "life_over")
	assert_eq(tc.button_label(), "Life ended")


func test_gate_enforces_full_hud_inhibitor_chain_in_order() -> void:
	var s := SpySession.new()
	s.life_over_method_value = true
	s.blocker = {"kind": "perk_pick", "title": "Perk", "reason": "Pick a Destiny Perk."}
	var tc := TurnController.new(s)
	tc.resolving = true
	tc.multi_run_active = true
	tc.fight_running = true
	tc.post_turn_pending = true
	tc.arm_cooldown(0.5)
	tc.full_screen_open = true
	tc.menu_open = true
	tc.window_open = true
	tc.check_focus_reason = "Risk rose to High"
	tc.checking_preview = true
	tc.focus = TurnController.FOCUS_TRAVEL
	tc.destination_id = ""
	tc.focus_can_do_reason = "No work here"

	# Peel inhibitors off one by one in exact hud.md:544-549 / ADR-0006 order:
	assert_eq(str(tc.gate().blocker), "resolving")
	tc.resolving = false

	assert_eq(str(tc.gate().blocker), "multi_run")
	tc.multi_run_active = false

	assert_eq(str(tc.gate().blocker), "fight")
	tc.fight_running = false

	assert_eq(str(tc.gate().blocker), "post_turn")
	tc.post_turn_pending = false

	assert_eq(str(tc.gate().blocker), "cooldown")
	tc.tick_cooldown(0.3)
	assert_eq(str(tc.gate().blocker), "cooldown", "0.2s still left on cooldown")
	tc.tick_cooldown(0.25)

	assert_eq(str(tc.gate().blocker), "full_screen")
	tc.full_screen_open = false

	assert_eq(str(tc.gate().blocker), "menu")
	tc.menu_open = false

	assert_eq(str(tc.gate().blocker), "window_open")
	tc.window_open = false

	assert_eq(str(tc.gate().blocker), "life_over")
	s.life_over_method_value = false

	# pending_blocker(): perk_pick -> event -> mercy -> none
	assert_eq(str(tc.gate().blocker), "perk_pick")
	assert_eq(tc.button_label(), "Choose Destiny Perk")

	s.blocker = {"kind": "event", "title": "Storm", "reason": "Event waits."}
	assert_eq(str(tc.gate().blocker), "event")
	assert_eq(tc.button_label(), "Event waiting")

	s.blocker = {"kind": "mercy", "title": "Mercy", "reason": "Spare or kill."}
	assert_eq(str(tc.gate().blocker), "mercy")
	assert_eq(tc.button_label(), "Mercy waiting")

	s.blocker = {"kind": "none", "title": "", "reason": ""}

	assert_eq(str(tc.gate().blocker), "check_focus")
	assert_eq(tc.button_label(), "Check focus: Risk rose to High")
	tc.check_focus_reason = ""

	var g_prev: Dictionary = tc.gate()
	assert_eq(str(g_prev.blocker), "checking_preview")
	assert_eq(str(g_prev.reason), "Checking focus…")
	assert_eq(tc.button_label(), "Checking focus…")
	tc.checking_preview = false

	assert_eq(str(tc.gate().blocker), "can_do", "travel without destination blocked by can_do")
	tc.destination_id = "l1"
	tc.destination_name = "Lạc Hà"

	var g_cd: Dictionary = tc.gate()
	assert_eq(str(g_cd.blocker), "can_do", "explicit focus_can_do_reason blocks gate")
	assert_eq(str(g_cd.reason), "No work here")
	tc.focus_can_do_reason = ""

	assert_true(bool(tc.gate().ok), "once all inhibitors clear, gate allows End turn")


func test_legacy_mercy_fallback_blocks_when_pending_blocker_absent() -> void:
	var s := LegacyMercySession.new()
	s.pending_mercy = true
	var tc := TurnController.new(s)
	var g: Dictionary = tc.gate()
	assert_false(bool(g.ok), "legacy session with has_pending_mercy() blocks End turn")
	assert_eq(str(g.get("blocker", "")), "mercy")
	assert_eq(tc.button_label(), "Mercy waiting")


func test_after_turn_resets_focus_yield_only_when_ok_is_true() -> void:
	var s := SpySession.new()
	var tc := TurnController.new(s)

	# 1. Failed turn on Cultivate: focus_yield_pct MUST NOT reset
	tc.set_focus_yield(75)
	tc.after_turn({"ok": false, "lines": ["blocked"]}, "loc_1")
	assert_eq(tc.focus_yield_pct, 75, "failed turn preserves focus_yield_pct")

	# 2. Missing ok key (non-ok result): focus_yield_pct MUST NOT reset
	tc.after_turn({}, "loc_1")
	assert_eq(tc.focus_yield_pct, 75, "missing ok key preserves focus_yield_pct")

	# 3. Failed turn on Mission: falls back to Cultivate but preserves focus_yield_pct
	tc.choose_mission()
	tc.after_turn({"ok": false, "lines": ["no work"]}, "loc_1")
	assert_eq(tc.focus, TurnController.FOCUS_CULTIVATE, "failed mission falls back to Cultivate")
	assert_eq(tc.focus_yield_pct, 75, "failed mission preserves focus_yield_pct")

	# 4. Successful turn: resets focus_yield_pct back to 100
	tc.after_turn({"ok": true, "lines": ["cultivated"]}, "loc_1")
	assert_eq(tc.focus_yield_pct, 100, "successful turn resets focus_yield_pct to 100")
