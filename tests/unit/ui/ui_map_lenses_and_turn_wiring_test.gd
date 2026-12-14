extends DaoTestSuite
## Wave C — Lane C3a verification:
## (a) TurnController "way_glimpse" localized label & Safest Roads posture dispatch
## (b) FocusComparison live expected_gain (gross vs retained Tu Vi), 6-stream Projected Upkeep,
##     Threatened Quest Deadlines, and interactive retreat_wake_prefs checkboxes
## (c) MapView 3 strategic lens mode switches (Diplomatic/War, Market/Auctions, Qi Density/Danger)
## (d) MapScreen retreat_wake_prefs wiring, Foreseen War Room prep signal wiring, and
##     modal_action_preflight inline conflict warning rendering (zero raw Unicode emojis)
## (e) PlacesPanel Fastest vs Safest Roads travel posture toggle & Discovery Clue
##     Corroborate / Discard buttons + has_searchable_clues_in_region Search gating.

const _MapScreenScript := preload("res://src/ui/greybox/map_screen.gd")


class FakeTurnSession:
	extends RefCounted
	var blocker: Dictionary = {"kind": "none", "title": "", "reason": ""}
	var travel_calls: Array = []

	func is_life_over() -> bool:
		return false

	func pending_blocker() -> Dictionary:
		return blocker

	func has_pending_event() -> bool:
		return false

	func has_pending_mercy() -> bool:
		return false

	func run(action: Callable) -> Dictionary:
		return action.call()

	func travel(dest: String, how: String = "ground", tal_opts: Variant = null, safe_roads: bool = false) -> Dictionary:
		travel_calls.append({"dest": dest, "how": how, "tal_opts": tal_opts, "safe_roads": safe_roads})
		return {"ok": true, "lines": []}

	func cultivate(_n: int) -> Dictionary:
		return {"ok": true, "lines": []}


static func _has_forbidden_emoji(s: String) -> bool:
	for ch in ["⏳", "⚠", "🔒", "🔥", "⚔", "💰"]:
		if s.contains(ch):
			return true
	return false


func test_a_turn_controller_way_glimpse_label_and_travel_posture() -> void:
	var loc: Loc = TestFixtures.test_loc("en")
	var s := FakeTurnSession.new()
	s.blocker = {"kind": "way_glimpse", "title": "Glimpse", "reason": ""}
	var tc := TurnController.new(s, loc)

	var btn_lbl: String = tc.button_label()
	assert_eq(btn_lbl, "Glimpse of The Way", "way_glimpse blocker renders clean localized label")
	assert_false(btn_lbl.contains("way_glimpse"), "must never leak raw snake_case action key")
	assert_false(btn_lbl.contains("[MISSING:"), "must never emit missing-key sentinel")

	var g: Dictionary = tc.gate()
	assert_false(bool(g.ok), "way_glimpse blocks End turn gate")
	assert_eq(str(g.blocker), "way_glimpse")
	assert_eq(str(g.reason), "Choose a glimpse of The Way first.")

	assert_eq(tc.action_label("way_glimpse"), "Glimpse of The Way")
	tc.reminder_alerts = [{"action": "way_glimpse"}]
	var rtip: Dictionary = tc.reminder_tooltip()
	var rlines: Array = Array(rtip.get("lines", []))
	assert_eq(rlines.size(), 1)
	assert_true(str(rlines[0]).contains("Glimpse of The Way"), "reminder tooltip localizes way_glimpse")
	assert_false(str(rlines[0]).contains("way_glimpse"))

	# Travel posture propagates safe_roads = true to session.travel(...)
	s.blocker = {"kind": "none", "title": "", "reason": ""}
	tc.choose_travel("p_dest", "Jade City")
	tc.travel_safe_roads = true
	var tr_res: Dictionary = tc.end_turn()
	assert_true(bool(tr_res.ok))
	assert_eq(s.travel_calls.size(), 1)
	assert_eq(str(s.travel_calls[0].dest), "p_dest")
	assert_true(bool(s.travel_calls[0].safe_roads), "Safest Roads posture passes safe_roads=true")


func test_b_focus_comparison_live_seclusion_upkeep_progress_and_wake_prefs() -> void:
	var orph_b0: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var loc: Loc = TestFixtures.shared_loc("en")
	var fc := FocusComparison.new()
	fc.loc = loc
	add_child(fc)

	var wake_events: Array = []
	fc.retreat_wake_pref_toggled.connect(func(k: String, on: bool): wake_events.append({"k": k, "on": on}))

	var cd_opt := {
		"id": TurnController.FOCUS_CLOSED_DOOR,
		"label": "Closed-door retreat (5 yr)",
		"note": "Multi-season seclusion",
		"enabled": true,
		"years": 5,
		"seasons": 20,
		"expected_gain": {
			"kind": "range",
			"stat": "tu_vi",
			"min": 120.0,
			"max": 120.0,
			"gross_tu_vi": 180.0,
			"retained_tu_vi": 120.0,
			"discarded_tu_vi": 60.0,
			"expected_stop_seasons": 14,
			"planned_seasons": 20,
			"stops_at_bottleneck": true,
			"upkeep_shortfall": 35,
			"threatened_quests": [
				{
					"id": "q_urgent",
					"name": "Deliver Spirit Herb",
					"seasons_left": 3,
					"expires_during_run": true,
				}
			],
		},
		"cost": {
			"linh_thach": 165,
			"upkeep_breakdown": {
				"residence": 20,
				"abode": 30,
				"works": 40,
				"gp": 10,
				"formations": 25,
				"beasts": 50,
				"colonies": 15,
				"total": 165,
			},
		},
		"projected_upkeep": {
			"residence": 20,
			"abode": 30,
			"works": 40,
			"gp": 10,
			"formations": 25,
			"beasts": 50,
			"colonies": 15,
			"total": 165,
		},
		"threatened_quests": [
			{
				"id": "q_urgent",
				"name": "Deliver Spirit Herb",
				"seasons_left": 3,
				"expires_during_run": true,
			}
		],
		"retreat_wake_prefs": GameSession.DEFAULT_RETREAT_WAKE_PREFS.duplicate(),
	}
	fc.open([cd_opt], TurnController.FOCUS_CLOSED_DOOR)

	var prog_lbl: Label = fc.find_child("SeclusionProgressLabel", true, false) as Label
	assert_true(prog_lbl != null, "SeclusionProgressLabel rendered on ClosedDoor card")
	assert_true(prog_lbl.text.contains("120"), "retained Tu Vi shown")
	assert_true(prog_lbl.text.contains("180"), "gross Tu Vi shown")
	assert_true(prog_lbl.text.contains("14"), "expected bottleneck stop season shown")
	assert_false(_has_forbidden_emoji(prog_lbl.text), "zero raw emojis in progress label")

	var up_title: Label = fc.find_child("SeclusionUpkeepTitle", true, false) as Label
	assert_true(up_title != null, "SeclusionUpkeepTitle rendered")
	assert_true(up_title.text.contains("Projected Upkeep"), "relabeled clearly as Projected Upkeep")
	assert_false(up_title.text.to_lower().contains("cost"), "must not label seclusion upkeep as Cost")
	assert_true(up_title.text.contains("Shortfall"), "shortfall displayed when upkeep exceeds stones")

	var up_streams: Label = fc.find_child("SeclusionUpkeepStreams", true, false) as Label
	assert_true(up_streams != null, "6-stream upkeep breakdown rendered")
	for stream_word in ["Residence", "Abode", "Works & Projects", "Formations", "Beasts", "Colonies"]:
		assert_true(up_streams.text.contains(stream_word), "6-stream breakdown includes %s" % stream_word)

	var tq_box: Control = fc.find_child("SeclusionThreatenedQuestsBox", true, false) as Control
	assert_true(tq_box != null and tq_box.visible, "Threatened Quest Deadlines box rendered")

	var cb_realm: CheckBox = fc.find_child("WakePref_open_secret_realm", true, false) as CheckBox
	assert_true(cb_realm != null, "WakePref_open_secret_realm checkbox exists")
	assert_false(cb_realm.button_pressed, "open_secret_realm defaults false")
	cb_realm.button_pressed = true
	assert_eq(wake_events.size(), 1, "toggling wake checkbox emits retreat_wake_pref_toggled")
	assert_eq(str(wake_events[0].k), "open_secret_realm")
	assert_true(bool(wake_events[0].on))

	# Live in-place update_option_preview refreshes gross/retained Tu Vi
	var updated := cd_opt.duplicate(true)
	updated["expected_gain"]["retained_tu_vi"] = 45.0
	updated["expected_gain"]["gross_tu_vi"] = 45.0
	updated["expected_gain"]["stops_at_bottleneck"] = false
	assert_true(fc.update_option_preview(TurnController.FOCUS_CLOSED_DOOR, updated))
	var prog_after: Label = fc.find_child("SeclusionProgressLabel", true, false) as Label
	assert_true(prog_after != null and prog_after.text.contains("45"), "update_option_preview updates progress live")

	remove_child(fc)
	fc.free()
	await get_tree().process_frame
	assert_eq(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) - orph_b0, 0, "test_b 0 orphans")


func test_c_map_view_three_strategic_lens_mode_switches() -> void:
	var orph_c0: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var mv := MapView.new()
	add_child(mv)

	assert_true(MapView.is_strategic_lens(MapView.MODE_DIPLO_WAR))
	assert_true(MapView.is_strategic_lens(MapView.MODE_MARKET_AUCTIONS))
	assert_true(MapView.is_strategic_lens(MapView.MODE_QI_DANGER))
	assert_false(MapView.is_strategic_lens(MapView.MODE_TERRAIN))
	assert_false(MapView.is_strategic_lens(MapView.MODE_DEV))

	# 1. Diplomatic / War lens
	mv.set_strategic_lens(
		MapView.MODE_DIPLO_WAR,
		{1: Color(0.65, 0.15, 0.15, 0.7)},
		[{"tile": Vector2i(10, 12), "kind": "war", "badge": "WAR", "ring_color": Color.RED}],
		{1: {"title": "North March", "fact": "Diplomatic / War", "lines": ["At war with Azure Sect (score 12)"]}}
	)
	assert_eq(mv.province_mode(), MapView.MODE_DIPLO_WAR)
	assert_eq(mv.lens_markers().size(), 1)
	var war_tip: Dictionary = mv.lens_hover_tooltip(1)
	assert_eq(str(war_tip.get("title", "")), "North March")
	assert_true(Array(war_tip.get("lines", []))[0].contains("Azure Sect"))

	# 2. Market / Auctions lens
	mv.set_strategic_lens(
		MapView.MODE_MARKET_AUCTIONS,
		{2: Color(0.8, 0.6, 0.2, 0.7)},
		[{"tile": Vector2i(20, 22), "kind": "auction", "badge": "AUCTION OPEN", "ring_color": Color.GOLD}],
		{2: {"title": "Jade Port", "fact": "Market / Auctions", "lines": ["Jade Port: Auction open now"]}}
	)
	assert_eq(mv.province_mode(), MapView.MODE_MARKET_AUCTIONS)
	assert_eq(mv.lens_markers().size(), 1)

	# 3. Qi Density / Danger lens
	mv.set_strategic_lens(
		MapView.MODE_QI_DANGER,
		{3: Color(0.2, 0.55, 0.42, 0.6)},
		[{"tile": Vector2i(30, 15), "kind": "beast_tide", "badge": "BEAST TIDE", "ring_color": Color.ORANGE_RED}],
		{3: {"title": "Misty Gorge", "fact": "Qi Density / Danger", "lines": ["Ambient Qi: 1.85", "Beast Tide active"]}}
	)
	assert_eq(mv.province_mode(), MapView.MODE_QI_DANGER)
	assert_eq(mv.lens_markers().size(), 1)

	# Reset back to Terrain clears lens markers cleanly
	mv.set_strategic_lens(MapView.MODE_TERRAIN)
	assert_eq(mv.province_mode(), MapView.MODE_TERRAIN)
	assert_true(mv.lens_markers().is_empty())

	remove_child(mv)
	mv.free()
	await get_tree().process_frame
	assert_eq(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) - orph_c0, 0, "test_c 0 orphans")


func test_d_map_screen_wake_prefs_preflight_warning_and_foreseen_prep_wiring() -> void:
	var orph_d0: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var loc: Loc = TestFixtures.shared_loc("en")
	var s: GameSession = track_session(TestFixtures.cached_session(42))

	var ms: Control = _MapScreenScript.new()
	ms._args = PackedStringArray(["--shot-and-quit"])
	ms.loc = loc
	ms.gd = s.gd
	ms.session = s
	add_child(ms)

	# 1. retreat_wake_prefs UI callback mutates GameSession asynchronously via BackgroundCall (_job)
	assert_false(bool(s.retreat_wake_prefs.get("open_secret_realm", true)))
	ms.call("_on_retreat_wake_pref_toggled", "open_secret_realm", true)
	while ms._job.is_running() or ms._job_kind != "":
		await get_tree().process_frame
	assert_true(bool(GameQuery.retreat_wake_prefs(s).get("open_secret_realm", false)), "wake pref toggled ON in session")
	ms.call("_on_retreat_wake_pref_toggled", "quest_deadline", false)
	while ms._job.is_running() or ms._job_kind != "":
		await get_tree().process_frame
	assert_false(bool(GameQuery.retreat_wake_prefs(s).get("quest_deadline", true)), "wake pref toggled OFF in session")

	# 2. modal_action_preflight warning rendering (zero raw Unicode emojis, Cancel & Proceed buttons)
	var pf: Dictionary = ms.call("preflight_time_action", "closed_door", {"years": 5})
	assert_true(bool(pf.get("ok", false)), "preflight_time_action returns valid GameQuery.modal_action_preflight payload")
	assert_true(int(pf.get("seasons", 0)) > 0)
	assert_false(_has_forbidden_emoji(str(pf.get("season_cost_text", ""))), "season_cost_text has zero raw emojis")

	var synthetic_pf := {
		"ok": true,
		"action_id": "closed_door",
		"seasons": 20,
		"season_cost_text": ms.call("format_season_cost_text", 20),
		"threatened_quests": [{"id": "q1", "name": "Escort Jade Caravan", "seasons_left": 2}],
		"watched_auctions": [{"id": "a1", "venue": "Azure Pavilion", "status": "announced", "seasons_until_open": 3}],
		"upkeep_shortfall": true,
		"projected_upkeep_lt": 500,
		"shortfall_lt": 320,
		"warnings": [],
	}
	var confirmed_flag := [false]
	var warn_panel: PanelContainer = ms.call(
		"show_preflight_warning", synthetic_pf, func(): confirmed_flag[0] = true
	)
	assert_true(warn_panel != null and warn_panel.visible, "preflight warning panel rendered")
	assert_true(ms.call("active_preflight_warning") == warn_panel)
	var cost_badge: Node = warn_panel.find_child("PreflightTimeCostBadge", true, false)
	assert_true(cost_badge != null, "PreflightTimeCostBadge rendered with UiSymbols sym_time")
	var q_line: Label = warn_panel.find_child("PreflightQuestLine", true, false) as Label
	var a_line: Label = warn_panel.find_child("PreflightAuctionLine", true, false) as Label
	var u_line: Label = warn_panel.find_child("PreflightUpkeepLine", true, false) as Label
	assert_true(q_line != null and q_line.text.contains("Escort Jade Caravan"))
	assert_true(a_line != null and a_line.text.contains("Azure Pavilion"))
	assert_true(u_line != null and u_line.text.contains("320"))
	for lbl in [q_line, a_line, u_line]:
		assert_false(_has_forbidden_emoji((lbl as Label).text), "preflight warning contains zero raw emojis")

	var proceed_btn: Button = warn_panel.find_child("PreflightProceedBtn", true, false) as Button
	assert_true(proceed_btn != null)
	proceed_btn.pressed.emit()
	assert_true(confirmed_flag[0], "Proceed Anyway invokes guarded action callback")
	assert_true(ms.call("active_preflight_warning") == null, "warning panel dismissed after proceed")

	# 2b. Secondary warnings rendered alongside quest/upkeep conflicts, and severity=='error' disables Proceed Anyway (Codex #18)
	var err_pf := {
		"ok": true,
		"action_id": "closed_door",
		"seasons": 20,
		"season_cost_text": ms.call("format_season_cost_text", 20),
		"threatened_quests": [{"id": "q1", "name": "Escort Jade Caravan", "seasons_left": 2}],
		"watched_auctions": [],
		"upkeep_shortfall": false,
		"warnings": [
			{"code": "quest_deadline_threatened", "severity": "warn", "count": 1, "text": "raw english ignored"},
			{"code": "at_bottleneck", "severity": "warn", "text": "raw english ignored"},
			{"code": "unsafe_seclusion_location", "severity": "error", "text": "raw english ignored"},
		],
	}
	var err_panel: PanelContainer = ms.call("show_preflight_warning", err_pf, func(): confirmed_flag[0] = true)
	assert_true(err_panel.find_child("PreflightWarnLine_at_bottleneck", true, false) != null, "secondary at_bottleneck warning is NOT hidden behind quest warning")
	assert_true(err_panel.find_child("PreflightErrorLine_unsafe_seclusion_location", true, false) != null, "blocking error warning rendered")
	var blocked_proceed: Button = err_panel.find_child("PreflightProceedBtn", true, false) as Button
	assert_true(blocked_proceed != null and blocked_proceed.disabled, "Proceed Anyway is disabled when severity=='error' exists")
	ms.call("dismiss_preflight_warning")

	# 3. Foreseen War Room prep wiring through LIVE FightScreen -> MapScreen signal (WC-P0-02, Codex #01)
	var known_diag_id: String = ""
	if not s.player.known_diagrams.is_empty() and s.player.known_diagrams[0] is Dictionary:
		known_diag_id = str((s.player.known_diagrams[0] as Dictionary).get("id", ""))
	if known_diag_id == "":
		var raw_diags: Variant = s.gd.file("crafting_diagrams").get("diagrams", [])
		if raw_diags is Array and not (raw_diags as Array).is_empty() and (raw_diags as Array)[0] is Dictionary:
			known_diag_id = str(((raw_diags as Array)[0] as Dictionary).get("id", ""))
			s.player.known_diagrams.append({"id": known_diag_id, "level": 1})
		elif raw_diags is Dictionary and not (raw_diags as Dictionary).is_empty():
			known_diag_id = str((raw_diags as Dictionary).keys()[0])
			s.player.known_diagrams.append({"id": known_diag_id, "level": 1})
	assert_true(known_diag_id != "", "at least one crafting diagram exists")
	# First clear to Plain Row, then select known_diag_id via live FightScreen preset_id signal
	s.player.diagram_preset_foreseen = {}
	ms._fight.fight_prep_changed.emit("set_diagram_preset", {"preset_id": known_diag_id})
	while ms._job.is_running() or ms._job_kind != "":
		await get_tree().process_frame
	assert_eq(str(s.player.diagram_preset_foreseen.get("id", "")), known_diag_id, "Live FightScreen preset_id signal selects foreseen diagram")

	# Missing preset_id/diagram_id/id key MUST be rejected and NOT wipe formation to Plain Row!
	ms._fight.fight_prep_changed.emit("set_diagram_preset", {"slot": "foreseen"})
	while ms._job.is_running() or ms._job_kind != "":
		await get_tree().process_frame
	assert_eq(str(s.player.diagram_preset_foreseen.get("id", "")), known_diag_id, "Missing preset key does NOT wipe formation to Plain Row")

	# Explicit empty preset_id selects Plain Row cleanly
	ms._fight.fight_prep_changed.emit("set_diagram_preset", {"slot": "foreseen", "preset_id": ""})
	while ms._job.is_running() or ms._job_kind != "":
		await get_tree().process_frame
	assert_true(s.player.diagram_preset_foreseen.is_empty(), "Explicit empty preset_id clears foreseen preset to Plain Row")

	ms._fight.fight_prep_changed.emit("set_fight_prep_beast_active", {"beast_id": "nonexistent_b", "active": false})
	while ms._job.is_running() or ms._job_kind != "":
		await get_tree().process_frame
	ms._fight.fight_prep_changed.emit("set_fight_prep_colony_deploy", {"colony_id": "nonexistent_c", "count": 0})
	while ms._job.is_running() or ms._job_kind != "":
		await get_tree().process_frame

	# 4. Codex #03: has_any_prep_options includes controllable beasts, swarms, and selectable non-plain formations
	assert_false(_MapScreenScript.has_any_prep_options({"situation": "blind", "held_prep": [{"id": "t1"}]}), "Blind stays fast")
	assert_false(
		_MapScreenScript.has_any_prep_options({
			"situation": "foreseen",
			"formation_presets": [{"id": "", "can_switch": true, "can_select": true}],
		}),
		"Single inert Plain Row stays fast"
	)
	assert_true(
		_MapScreenScript.has_any_prep_options({
			"situation": "foreseen",
			"formation_presets": [
				{"id": "", "can_switch": true, "can_select": true},
				{"id": "seven_stars", "can_switch": true, "can_select": true},
			],
		}),
		"Selectable non-plain formation preset opens War Room"
	)
	assert_true(
		_MapScreenScript.has_any_prep_options({
			"situation": "foreseen",
			"companions": {"beasts": [{"id": "b1", "can_toggle": true}], "swarms": []},
		}),
		"Controllable Spirit Beast opens War Room"
	)
	assert_true(
		_MapScreenScript.has_any_prep_options({
			"situation": "foreseen",
			"companions": {"beasts": [], "swarms": [{"id": "c1", "count": 5, "can_deploy": true}]},
		}),
		"Deployable Insect Swarm opens War Room"
	)

	# 5. Prep cancel clears transient fight prep via session.clear_fight_prep()
	s._fight_prep_talismans["phu_bao_armed"] = true
	ms._pending_prep_action = {"kind": "verb", "person_id": "", "enemy_id": "", "situation": "foreseen"}
	ms._fight.closed.emit()
	while ms._job.is_running() or ms._job_kind != "":
		await get_tree().process_frame
	assert_false(bool(s._fight_prep_talismans.get("phu_bao_armed", true)), "Cancelling FightPrepOverlay clears transient fight prep")

	var dds: Node = ms.get("_dao_do_screen") as Node
	if dds != null:
		for prop in ["_benchmark_panel", "_benchmark_box", "_seeds_panel", "_seeds_box"]:
			var orphan_n: Variant = dds.get(prop)
			if orphan_n is Node and is_instance_valid(orphan_n) and (orphan_n as Node).get_parent() == null:
				(orphan_n as Node).free()
	remove_child(ms)
	ms.free()
	await get_tree().process_frame
	assert_eq(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) - orph_d0, 0, "test_d 0 orphans")


func test_e_places_panel_travel_posture_and_discovery_clue_actions() -> void:
	var orph_e0: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var loc: Loc = TestFixtures.shared_loc("en")
	var pp := PlacesPanel.new()
	pp.loc = loc
	add_child(pp)

	var posture_events: Array = []
	var corr_events: Array = []
	var disc_events: Array = []
	pp.travel_posture_changed.connect(func(safe: bool): posture_events.append(safe))
	pp.clue_corroborate_requested.connect(func(cid: String, nid: String): corr_events.append({"c": cid, "n": nid}))
	pp.clue_discard_requested.connect(func(cid: String): disc_events.append(cid))

	var rows := [
		{
			"id": "p_here",
			"name": "Azure Village",
			"region": "East Reach",
			"kind": "village",
			"danger": 1,
			"match": 1.0,
			"holder": "Azure Sect",
			"here": true,
			"seasons": 0.0,
			"seasons_known": true,
			"actions": ["people"],
		},
		{
			"id": "p_far",
			"name": "Crimson Peak",
			"region": "West Wastes",
			"kind": "peak",
			"danger": 4,
			"match": 1.6,
			"holder": "",
			"here": false,
			"seasons": 2.0,
			"seasons_known": true,
			"actions": [],
		},
	]
	pp.open_panel("Azure Village", ["people"], false, rows, [], null)
	pp.select_place("p_far")
	pp.set_route_comparison(
		"p_far",
		{"ok": true, "seasons": 1.5, "encounter_chance": 0.42},
		{"ok": true, "seasons": 2.3, "encounter_chance": 0.14}
	)

	var cmp_lbl: Label = pp.find_child("RouteComparisonLabel", true, false) as Label
	assert_true(cmp_lbl != null and cmp_lbl.visible, "RouteComparisonLabel visible for selected destination")
	assert_true(cmp_lbl.text.contains("42%") and cmp_lbl.text.contains("14%"), "ambush risks compared side by side")
	assert_false(pp.is_safe_roads_posture(), "defaults to Fastest posture")

	var safe_btn: Button = pp.find_child("PostureSafestBtn", true, false) as Button
	assert_true(safe_btn != null)
	safe_btn.pressed.emit()
	assert_true(pp.is_safe_roads_posture(), "toggled to Safest Roads posture")
	assert_eq(posture_events.size(), 1)
	assert_true(bool(posture_events[0]))

	# Discovery clues: active clue (corroboratable & discardable) + debunked clue (corroborate disabled, discard enabled)
	var clues := [
		{
			"id": "slot_1|reg_east",
			"slot": "slot_1",
			"kind": "rumour",
			"region_id": "reg_east",
			"region_name": "East Reach",
			"target_words": "the gate of a secret realm",
			"quality": 0.78,
			"searches_done": 1,
			"cumulative_coverage": 0.42,
			"debunked": false,
			"corroborated": "",
			"corroborated_by_ids": [],
			"found": false,
		},
		{
			"id": "slot_2|reg_west",
			"slot": "slot_2",
			"kind": "rumour",
			"region_id": "reg_west",
			"region_name": "West Wastes",
			"target_words": "a dead cultivator's cave abode",
			"quality": 0.60,
			"searches_done": 3,
			"cumulative_coverage": 0.90,
			"debunked": true,
			"corroborated": "contradicted",
			"corroborated_by_ids": ["npc_1"],
			"found": false,
		},
	]
	var contacts := [{"id": "npc_elder", "name": "Elder Lin", "attitude": 40, "region_id": "reg_east", "at_here": true}]
	pp.set_discovery_clues(clues, true, contacts)

	var search_btn: Button = pp.find_child("SearchWildsButton", true, false) as Button
	assert_true(search_btn != null and not search_btn.disabled, "Search enabled when has_searchable_in_region is true")

	var corr_active: Button = pp.find_child("CorroborateClueBtn_slot_1_reg_east", true, false) as Button
	var corr_debunked: Button = pp.find_child("CorroborateClueBtn_slot_2_reg_west", true, false) as Button
	var disc_debunked: Button = pp.find_child("DiscardClueBtn_slot_2_reg_west", true, false) as Button
	assert_true(corr_active != null and not corr_active.disabled, "Corroborate Clue enabled on active clue with contact")
	assert_true(corr_debunked != null and corr_debunked.disabled, "Corroborate Clue disabled on debunked clue")
	assert_true(disc_debunked != null and not disc_debunked.disabled, "Discard Clue enabled on debunked clue")

	corr_active.pressed.emit()
	assert_eq(corr_events.size(), 1)
	assert_eq(str(corr_events[0].c), "slot_1|reg_east")
	assert_eq(str(corr_events[0].n), "npc_elder")

	disc_debunked.pressed.emit()
	assert_eq(disc_events.size(), 1)
	assert_eq(str(disc_events[0]), "slot_2|reg_west")

	# When no searchable clues remain in region, SearchWildsButton disables cleanly with hint
	pp.set_discovery_clues(clues, false, contacts)
	assert_true(search_btn.disabled, "Search disabled when has_searchable_in_region is false")
	var hint_lbl: Label = pp.find_child("SearchWildsHint", true, false) as Label
	assert_true(hint_lbl != null and hint_lbl.visible and hint_lbl.text.contains("No active searchable leads"))

	remove_child(pp)
	pp.free()
	await get_tree().process_frame
	assert_eq(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) - orph_e0, 0, "test_e 0 orphans")


func test_f_round2_war_room_concurrency_preflight_cancel_lay_scope_and_async_previews() -> void:
	var orph_f0: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var loc: Loc = TestFixtures.shared_loc("en")
	var gd: GameData = TestFixtures.small_game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s: GameSession = track_session(GameSession.new(gd, llm, TestFixtures.tree()))
	s.ratings_background = false
	assert_true(bool(s.new_game(91, {}).get("ok", false)), "fresh session boots cleanly")

	var ms: Control = _MapScreenScript.new()
	ms._args = PackedStringArray(["--shot-and-quit"])
	ms.open_title_on_boot = false
	ms.loc = loc
	ms.gd = gd
	ms.session = s
	add_child(ms)

	# Pick a real living NPC for spar / event combat tests
	var target_npc_id: String = ""
	for raw_p in s.db.all("people"):
		if raw_p is Dictionary and bool((raw_p as Dictionary).get("alive", false)):
			var pid: String = str((raw_p as Dictionary).get("id", ""))
			if pid != "" and pid != s.player.id:
				target_npc_id = pid
				break
	assert_true(target_npc_id != "", "world has at least one living NPC")

	# 1. Codex R15 + Codex R02: _on_verb("spar") opens FightPrepOverlay with encounter_kind="spar",
	#    dispatches odds preview asynchronously through _job, and rejects stale tokens!
	ms.call("_on_verb", target_npc_id, "spar", {})
	assert_true(ms._fight.is_fight_prep_open(), "spar opens FightPrepOverlay")
	assert_eq(str(ms._fight._prep_ctx.get("encounter_kind", "")), "spar", "friendly spar passes encounter_kind='spar' to fight_prep_context")
	assert_true(bool(ms._fight._prep_ctx.get("exempt_from_attrition", false)), "friendly spar marks exempt_from_attrition=true")
	assert_eq(str(ms._job_kind), "prep_action_preview", "spar odds preview dispatched asynchronously via _job")
	assert_true(ms._fight.is_fight_prep_odds_busy(), "FightPrepOverlay shows pending odds indicator while preview runs")
	# Advance token to verify stale-result rejection
	var stale_tok: int = int(ms._prep_odds_preview_token)
	ms._prep_odds_preview_token = stale_tok + 1
	while ms._job.is_running() or ms._job_kind != "":
		await get_tree().process_frame
	assert_true(ms._prep_action_last_odds.is_empty(), "Stale prep_action_preview result rejected cleanly")
	assert_false(ms._fight.is_fight_prep_odds_busy(), "Busy indicator cleared after preview finishes")

	# 2. Codex R03 (Escape/_fight.closed while worker running): closing FightPrepOverlay while _job runs
	#    defers cancel into _pending_fight_prep_cancel without touching session until worker finishes!
	s._fight_prep_talismans["phu_bao_armed"] = true
	ms.call("_request_prep_action_odds_preview", target_npc_id, "foreseen")
	assert_true(ms._job.is_running() or ms._job_kind == "prep_action_preview", "async preview running")
	ms._fight.close_screen()
	assert_false(ms._pending_fight_prep_cancel.is_empty(), "Closing FightPrepOverlay during active worker defers cancel cleanly")
	while ms._job.is_running() or ms._job_kind != "":
		await get_tree().process_frame
	assert_true(ms._pending_fight_prep_cancel.is_empty(), "Deferred cancel flushed after worker collection")
	assert_false(bool(s._fight_prep_talismans.get("phu_bao_armed", true)), "Deferred cancel cleared transient fight prep")

	# 3. Codex R06: cancelling or Escape-dismissing a preflight warning clears transient fight prep cleanly
	s._fight_prep_talismans["phu_bao_armed"] = true
	var pf_stub := {
		"ok": true,
		"action_id": "quest_start_stage",
		"seasons": 2,
		"season_cost_text": ms.call("format_season_cost_text", 2),
		"threatened_quests": [{"id": "q1", "name": "Urgent Quest", "seasons_left": 1}],
		"watched_auctions": [],
		"upkeep_shortfall": false,
		"warnings": [],
	}
	ms.call("show_preflight_warning", pf_stub)
	assert_true(ms.call("active_preflight_warning") != null)
	# Simulate Escape dismissal through _close_z7_companion_modals()
	ms.call("_close_z7_companion_modals")
	while ms._job.is_running() or ms._job_kind != "":
		await get_tree().process_frame
	assert_true(ms.call("active_preflight_warning") == null, "Escape dismisses preflight warning")
	assert_false(bool(s._fight_prep_talismans.get("phu_bao_armed", true)), "Escape dismissal of preflight warning clears transient fight prep")

	# 4. Codex R03 (_on_window_action_done early return) + Codex R07 (cancel clears prep & recomputes previews off-thread)
	#    + Codex R10 (lay override scoped cleanly to current event)
	s.pending_event = {
		"id": "ev_r2_alpha",
		"template_id": "tpl_alpha",
		"title": "Alpha Encounter",
		"body": "An opponent blocks the mountain pass.",
		"npc_id": target_npc_id,
		"situation": "foreseen",
		"choices": [
			{"label": "Fight", "check": {"type": "combat", "enemy": target_npc_id, "situation": "foreseen"}},
			{"label": "Withdraw"},
		],
	}
	ms.call("_show_event")
	ms._event_preview_override = {"lay": false}
	# Open FightPrepOverlay for choice 0 while pending event is active
	ms._centre.hide_window()
	ms._pending_prep_choice_index = 0
	ms._fight.open_fight_prep(GameQuery.fight_prep_context(s, 0, "foreseen", {}, target_npc_id))
	# Simulate completing a prep window action (set_phu_bao_safety_latch) while FightPrepOverlay is open:
	# MUST arm the 250ms debounced event_preview recompute and return immediately WITHOUT falling through to _show_event()!
	ms._win_action = "set_phu_bao_safety_latch"
	ms._on_window_action_done({"ok": true, "lines": ["Armed."]})
	assert_false(ms._centre.visible, "Codex R03: _on_window_action_done returns early and does NOT show Event Card over FightPrepOverlay")
	if str(ms._job_kind) == "" and ms._prep_odds_debounce_timer != null and not ms._prep_odds_debounce_timer.is_stopped():
		ms._prep_odds_debounce_timer.stop()
		ms.call("_on_prep_odds_debounce_timeout")
	assert_eq(str(ms._job_kind), "event_preview", "Codex R03: async event_preview started cleanly")
	while ms._job.is_running() or ms._job_kind != "":
		await get_tree().process_frame

	# Codex R07: cancelling choice prep runs _clear_fight_prep_async() then recomputes previews off-thread before _show_event()
	s._fight_prep_talismans["phu_bao_armed"] = true
	ms._fight.close_screen()
	assert_eq(str(ms._job_kind), "clear_fight_prep", "Codex R07: cancelling choice prep starts clear_fight_prep first")
	assert_false(ms._centre.visible, "Event Card waits until clear_fight_prep and preview recompute complete")
	while ms._job.is_running() or ms._job_kind != "":
		await get_tree().process_frame
	assert_false(bool(s._fight_prep_talismans.get("phu_bao_armed", true)), "Codex R07: transient prep cleared")
	assert_true(ms._centre.visible, "Codex R07: Event Card reopens after clear + off-thread preview recompute")

	# Codex R10: opening a DIFFERENT event clears temporary _event_preview_override cleanly
	assert_false(ms._event_preview_override.is_empty(), "Same event retained its lay override during reopen")
	s.pending_event = {
		"id": "ev_r2_beta",
		"template_id": "tpl_beta",
		"title": "Beta Encounter",
		"body": "A different traveler greets you.",
		"text": "A different traveler greets you.",
		"npc_id": target_npc_id,
		"situation": "foreseen",
		"choices": [
			{
				"label": "Greet",
				"always": [],
				"check": {"type": "none"},
				"success": {"effects": [], "text": "You exchange a polite greeting."},
				"failure": {"effects": [], "text": "The traveler moves on."},
			}
		],
	}
	ms.call("_show_event")
	assert_true(ms._event_preview_override.is_empty(), "Codex R10: opening a different event clears temporary lay override")

	# 5. Codex R05: _on_fight_prep_inline_done clears busy guard and consumes queued confirmation cleanly
	ms._fight.set_fight_prep_busy(true)
	ms._pending_confirmed_prep_choice = 0
	ms._fight_prep_inline_action = "set_diagram_preset"
	ms._on_fight_prep_inline_done({"ok": true, "lines": []})
	assert_false(ms._fight.is_fight_prep_busy(), "Codex R05: fight_prep_inline completion clears fight prep busy guard")
	assert_eq(int(ms._pending_confirmed_prep_choice), -1, "Codex R05: fight_prep_inline completion consumes queued confirmation")
	while ms._job.is_running() or ms._job_kind != "":
		await get_tree().process_frame

	var dds: Node = ms.get("_dao_do_screen") as Node
	if dds != null:
		for prop in ["_benchmark_panel", "_benchmark_box", "_seeds_panel", "_seeds_box"]:
			var orphan_n: Variant = dds.get(prop)
			if orphan_n is Node and is_instance_valid(orphan_n) and (orphan_n as Node).get_parent() == null:
				(orphan_n as Node).free()
	remove_child(ms)
	ms.free()
	await get_tree().process_frame
	s.shutdown()
	assert_eq(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) - orph_f0, 0, "test_f 0 orphans")
