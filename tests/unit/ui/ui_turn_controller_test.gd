extends DaoTestSuite
## TurnController (design/ux/hud.md, The turn): the End turn gate, the label precedence and the default-focus
## fallback, against a fake session (no world, no files).


class FakePlayer:
	extends RefCounted
	var location_id: String = "here"


class FakeSession:
	extends RefCounted
	var player := FakePlayer.new()
	var pending: bool = false
	var calls: Array = []
	var travel_ok: bool = true
	var travel_arrives: bool = true

	func has_pending_event() -> bool:
		return pending

	func run(action: Callable) -> Dictionary:
		var r: Dictionary = action.call()
		r["events"] = []
		return r

	func cultivate(seasons: int) -> Dictionary:
		calls.append(["cultivate", seasons])
		return {"ok": true, "lines": ["cultivated"]}

	var mission_ok: bool = true

	func explore() -> Dictionary:
		calls.append(["explore"])
		return {"ok": true, "lines": ["explored"]}

	func mission() -> Dictionary:
		calls.append(["mission"])
		return {"ok": mission_ok, "lines": ["mission"]}

	func travel(dest: String) -> Dictionary:
		calls.append(["travel", dest])
		if travel_ok and travel_arrives:
			player.location_id = dest
		return {"ok": travel_ok, "lines": ["travelled"]}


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


func test_default_focus_is_cultivate_and_end_turn_cultivates_one_season() -> void:
	var s := FakeSession.new()
	var tc := TurnController.new(s)
	assert_eq(tc.focus, TurnController.FOCUS_CULTIVATE, "first season starts on Cultivate")
	assert_true(tc.gate().ok, "nothing blocks")
	tc.end_turn()
	assert_eq(s.calls, [["cultivate", 1]], "one season of cultivation")


func test_pending_event_blocks_end_turn_and_names_it_first() -> void:
	var s := FakeSession.new()
	s.pending = true
	var tc := TurnController.new(s)
	tc.window_open = true
	assert_false(tc.gate().ok, "an event blocks End turn")
	assert_eq(tc.button_label(), "Event waiting", "the event outranks every other label")


func test_open_window_and_resolving_block_end_turn() -> void:
	var tc := TurnController.new(FakeSession.new())
	tc.window_open = true
	assert_false(tc.gate().ok, "a Z7 window blocks")
	tc.window_open = false
	tc.resolving = true
	assert_false(tc.gate().ok, "a resolving season blocks")
	assert_eq(tc.button_label(), "The world turns…", "the label says the world is turning")


func test_travel_without_destination_is_refused() -> void:
	var tc := TurnController.new(FakeSession.new())
	tc.focus = TurnController.FOCUS_TRAVEL
	assert_false(tc.gate().ok, "Travel needs a destination")


func test_travel_focus_calls_travel_and_carries_over_until_arrival() -> void:
	var s := FakeSession.new()
	s.travel_arrives = false
	var tc := TurnController.new(s)
	tc.choose_travel("far", "Far Town")
	assert_eq(tc.button_label(), "End turn: Travel to Far Town", "the label names the focus")
	var r: Dictionary = tc.end_turn()
	tc.after_turn(r, str(s.player.location_id))
	assert_eq(s.calls, [["travel", "far"]], "End turn travels")
	assert_eq(tc.focus, TurnController.FOCUS_TRAVEL, "the focus carries over while still on the way")
	assert_eq(tc.fallback_note, "", "no fallback yet")


func test_arrival_falls_back_to_cultivate_with_a_note() -> void:
	var s := FakeSession.new()
	var tc := TurnController.new(s)
	tc.choose_travel("near", "Near Village")
	tc.after_turn(tc.end_turn(), str(s.player.location_id))
	assert_eq(tc.focus, TurnController.FOCUS_CULTIVATE, "arrived: back to Cultivate")
	assert_true(tc.fallback_note.contains("Near Village") and tc.fallback_note.contains("arrived"), "the note names the old focus and why: %s" % tc.fallback_note)


func test_failed_journey_falls_back_to_cultivate() -> void:
	var s := FakeSession.new()
	s.travel_ok = false
	var tc := TurnController.new(s)
	tc.choose_travel("nowhere", "Nowhere")
	tc.after_turn(tc.end_turn(), str(s.player.location_id))
	assert_eq(tc.focus, TurnController.FOCUS_CULTIVATE, "a journey that could not start falls back")
	assert_true(tc.fallback_note.contains("could not start"), "the note says why: %s" % tc.fallback_note)


func test_fallback_note_clears_after_the_next_turn() -> void:
	var s := FakeSession.new()
	var tc := TurnController.new(s)
	tc.choose_travel("near", "Near Village")
	tc.after_turn(tc.end_turn(), str(s.player.location_id))
	assert_true(tc.fallback_note != "", "arrival leaves a note")
	tc.after_turn(tc.end_turn(), str(s.player.location_id))
	assert_eq(tc.fallback_note, "", "the note is shown once, not carried into the next season")


func test_cultivate_focus_carries_over_after_a_turn() -> void:
	var s := FakeSession.new()
	var tc := TurnController.new(s)
	tc.after_turn(tc.end_turn(), str(s.player.location_id))
	assert_eq(tc.focus, TurnController.FOCUS_CULTIVATE, "Cultivate carries over")
	assert_eq(tc.fallback_note, "", "no note")


func test_explore_focus_explores_and_carries_over() -> void:
	var s := FakeSession.new()
	var tc := TurnController.new(s)
	tc.choose_explore()
	assert_eq(tc.button_label(), "End turn: Explore", "the label names the focus")
	tc.after_turn(tc.end_turn(), str(s.player.location_id))
	assert_eq(s.calls, [["explore"]], "End turn explores")
	assert_eq(tc.focus, TurnController.FOCUS_EXPLORE, "Explore carries over")


func test_mission_that_cannot_be_done_falls_back_to_cultivate() -> void:
	var s := FakeSession.new()
	s.mission_ok = false
	var tc := TurnController.new(s)
	tc.choose_mission()
	tc.after_turn(tc.end_turn(), str(s.player.location_id))
	assert_eq(s.calls, [["mission"]], "End turn tries the mission")
	assert_eq(tc.focus, TurnController.FOCUS_CULTIVATE, "a refused mission falls back to Cultivate")
	assert_true(tc.fallback_note.contains("Mission") and tc.fallback_note.contains("could not be done"), "the note names it: %s" % tc.fallback_note)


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
