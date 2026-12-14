extends DaoTestSuite
## Integration test suite for Milestone 3 The Way Story 004 (`m3-way-004`, `ADR-0016` Decision 6,
## `ADR-0005`, `ADR-0006`, `ADR-0010`, `AC-DAO-15`):
## - `DaoDoScreen` 3rd `D1` Tab (`TAB_THE_WAY`), unified `D1 Points` counter (`unspent · Đạo Đồ · Side · Way`)
##   & `TooltipLayer` tooltip, and **Keep / Discard / Cancel** guard across all 3 tabs;
## - `WayGraphView`: glimpsed-only Way switcher (`Glimpsed`/`Keystoned`/`Mastered`), empty-state Advisor
##   unused-glimpse heads-up, 151-node `Kiếm Đạo` planar graph, `TextNorm.fold()` search, `2 pts/node`
##   shortest-route planning, unaffordable shortfall markings, rival-capstone & shared-minor lock reasons,
##   curved-stat marginal gains, `Confirm in place` `way_apply`, `D3` Node card (`LIVE_POLITE`, `>= 4.5:1`),
##   and `TooltipLayer` capstone breakdowns;
## - `WayGlimpseModal`: 5-Way offer cards, `TooltipLayer` tips, `Confirm in place` Choose & Decline,
##   `EscRouter` `cancel_inline()`, keyboard flow, dual-resolution fit (`1280x720` & `1920x1080`),
##   and real `GameSession.way_pick_glimpse()` integration;
## - Performance budgets (`<= 200 ms` tab open/switch, `<= 16.7 ms` 151-node redraw, redraw-only-on-change).

static var _gd: GameData
static var _tree: DaoDoTree
static var _eff_rules: Dictionary = {}


static func _data() -> GameData:
	if _gd == null:
		var base: GameData = TestFixtures.game_data()
		var files_copy: Dictionary = base.registry.files().duplicate()
		var wg: Dictionary = base.file("world_generation").duplicate(true)
		wg["people"]["world_cultivators"] = 12
		wg["people"]["world_cultivators_min"] = 0
		files_copy["world_generation"] = wg
		var rk: Dictionary = base.file("combat_rankings").duplicate(true)
		rk["enabled"] = false
		files_copy["combat_rankings"] = rk
		var gd := GameData.new()
		gd.setup(DataRegistry.from_files(files_copy))
		_gd = gd
		_tree = TestFixtures.tree()
		var ef_map: Variant = _gd.file("combat_effects").get("effects", {})
		if ef_map is Dictionary:
			for ek in (ef_map as Dictionary):
				var ev: Variant = (ef_map as Dictionary)[ek]
				if ev is Dictionary and str((ev as Dictionary).get("rule", "")) != "":
					_eff_rules[str(ek)] = str((ev as Dictionary)["rule"])
	return _gd


func _make_session(seed_v: int = 77) -> GameSession:
	var g: GameData = _data()
	var s: GameSession = TestFixtures.cached_session(
		77,
		{"mode": "roll", "name": "Lâm Kiếm", "gender": "male", "origin": "tan_tu"},
		g
	)
	assert_true(s != null and s.player != null, "cached_session ok")
	s.seed_value = seed_v
	# Advance player to Foundation Establishment (realm 1) with unspent points for Way testing
	s.player.realm_index = 1
	s.player.stage = 0
	s.player.tree_points = 30
	s.player.linh_can.elements["hoa"] = 45.0
	s.sync_player()
	return s


func _make_screen(s: GameSession) -> DaoDoScreen:
	var scr: DaoDoScreen = auto_free(DaoDoScreen.new())
	scr.tree = _tree
	scr.cfg = _data().file("ui_windows").get("dao_do", {})
	scr.way_effect_rules = _eff_rules
	scr.size = Vector2(1280, 720)
	scr.node_reader = func(id: int, pending: Array) -> Dictionary: return GameQuery.dao_do_node(s, id, pending)
	scr.plan_summary_reader = func(pending: Array) -> Array: return GameQuery.dao_do_plan_summary(s, pending)
	scr.side_trees_reader = func() -> Dictionary: return GameQuery.side_trees(s)
	scr.ways_reader = func() -> Dictionary: return GameQuery.dao_ways(s)
	add_child(scr)
	scr.show_view(GameQuery.dao_do(s), DaoDoScreen.TAB_THE_WAY, false)
	return scr


func test_pure_peek_dao_ways_and_third_tab_empty_state_advisor_heads_up() -> void:
	var s: GameSession = _make_session(101)
	var before_json: String = JSON.stringify(s.to_dict(), "", false, true)
	var before_rng: int = s.rng.state
	var wsnap: Dictionary = GameQuery.dao_ways(s)
	assert_eq(s.rng.state, before_rng, "GameQuery.dao_ways draws 0 RNG")
	assert_eq(JSON.stringify(s.to_dict(), "", false, true), before_json, "GameQuery.dao_ways leaves session.to_dict() bitwise identical")
	assert_eq(Array(wsnap.get("ways", [])).size(), 0, "no Ways glimpsed yet")
	assert_true(bool(wsnap.get("can_glimpse", false)), "Foundation Establishment can glimpse")

	var scr: DaoDoScreen = _make_screen(s)
	assert_eq(scr.active_tab(), DaoDoScreen.TAB_THE_WAY)
	assert_true(scr.header.find_child("Tab_dao_do", true, false) != null, "Tab 1 Đạo Đồ exists")
	assert_true(scr.header.find_child("Tab_side_trees", true, false) != null, "Tab 2 Side-Trees exists")
	assert_true(scr.header.find_child("Tab_the_way", true, false) != null, "Tab 3 The Way exists")

	# Unified D1 Points badge and TooltipLayer breakdown include Đạo Đồ · Side · Way
	assert_true(scr._counters.text.contains("30 points unspent"), scr._counters.text)
	assert_true(scr._counters.text.contains("Đạo Đồ") and scr._counters.text.contains("Side") and scr._counters.text.contains("Way"), scr._counters.text)
	var pt_tip: Dictionary = scr.points_tooltip_content()
	assert_true(str(pt_tip.get("fact", "")).contains("Way 0"), str(pt_tip))

	# Empty state displays Advisor unused-glimpse heads-up with unspent count and 110-170 / 20 pts note
	var wgv: WayGraphView = scr.way_graph_view()
	assert_eq(wgv.glimpsed_ways().size(), 0, "unknown Ways are never listed")
	var adv_txt: String = wgv.advisor_heads_up_text()
	assert_true(adv_txt.contains("30") and adv_txt.contains("110") and adv_txt.contains("20"),
		"empty state shows Advisor unused-glimpse heads-up: %s" % adv_txt)
	s.shutdown()


func test_way_graph_view_planning_shortfalls_rivals_search_contrast_and_apply() -> void:
	var s: GameSession = _make_session(102)
	# Grant Kiếm Đạo and Hỏa Đạo; open path up to Nhất Kiếm ("One Sword") in Kiếm Đạo so Vạn Kiếm Quy Tông is rival-locked
	s.player.ways_unlocked = ["kiem", "hoa"]
	var one_sword_id: int = -1
	var ten_k_id: int = -1
	for nv in DaoWay.way_nodes(s.gd, "kiem"):
		var nd: Dictionary = nv as Dictionary
		var eff: String = str(nd.get("effect", ""))
		if eff == "One Sword":
			one_sword_id = int(nd["id"])
		elif eff == "Ten Thousand Swords":
			ten_k_id = int(nd["id"])
	assert_true(one_sword_id >= 0, "Found 'One Sword' capstone in kiem")
	assert_true(ten_k_id >= 0, "Found 'Ten Thousand Swords' capstone in kiem")
	var p_one_sword: PackedInt32Array = DaoWay.shortest_path(s.gd, "kiem", 0, one_sword_id)
	var kiem_open: Array = []
	for nid in p_one_sword:
		kiem_open.append(int(nid))
	s.player.way_nodes_open = {"kiem": kiem_open, "hoa": [0]}
	s.player.way_glimpses_used = {"1": true}
	s.player.tree_points = 5   # Enough for 2 nodes (4 pts), short 1 pt for 3 nodes (6 pts)
	s.sync_player()

	var scr: DaoDoScreen = _make_screen(s)
	var wgv: WayGraphView = scr.way_graph_view()
	await get_tree().process_frame

	# Glimpsed-only switcher lists exactly 2 Ways with derived states (Keystoned + Glimpsed)
	assert_eq(wgv.glimpsed_ways().size(), 2)
	assert_eq(wgv.active_way_id(), "kiem")
	assert_eq(wgv.advisor_heads_up_text(), "", "Advisor unused-glimpse heads-up absent once realm glimpse is used")

	# Rival capstone cannot be planned and D3 Node card names rival lock
	assert_false(wgv.plan_route_to(ten_k_id), "rival capstone #%d refused" % ten_k_id)
	wgv.focus_node(ten_k_id)
	var rival_card: String = wgv.card_text()
	assert_true(rival_card.contains("Vạn Kiếm Quy Tông") and rival_card.contains("Rival"),
		"D3 Node card shows rival lock: %s" % rival_card)

	# D3 Node card is mouse-transparent, AccessKit LIVE_POLITE, and >= 4.5:1 WCAG contrast
	assert_eq(wgv._node_card.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(wgv._node_card.accessibility_live, AccessibilityServer.LIVE_POLITE)
	for col in [WayGraphView.STAT_COLOUR, WayGraphView.AFFINITY_COLOUR, WayGraphView.HINT_COLOUR, WayGraphView.NOTE_COLOUR, WayGraphView.WARN_COLOUR]:
		var cr: float = DaoDoScreen.contrast_ratio(col, WayGraphView.CARD_BG)
		assert_true(cr >= 4.5, "contrast %.2f >= 4.5 for %s" % [cr, col.to_html()])

	# Shortest-route planning at 2 pts/node (pick node #1 -> 2 pts, then #2 -> 4 pts total)
	assert_true(wgv.click_node(1), "plan node #1 (2 pts)")
	assert_eq(wgv.plan(), [1])
	assert_eq(wgv.plan_cost(), 2)
	assert_true(wgv.click_node(2), "plan node #2 (4 pts total)")
	assert_eq(wgv.plan(), [1, 2])
	assert_eq(wgv.plan_cost(), 4)
	assert_false(scr._apply.disabled, "4 pts <= 5 unspent: Apply enabled")

	# Planning a 3rd adjacent node (6 pts total > 5 unspent) marks shortfall and disables Apply
	var third_node_id: int = -1
	for base_id in [2, 1, 0]:
		for nb in DaoWay.neighbors(s.gd, "kiem", base_id):
			var cand: int = int(nb)
			if cand != 1 and cand != 2 and not kiem_open.has(cand):
				third_node_id = cand
				break
		if third_node_id >= 0:
			break
	assert_true(third_node_id >= 0, "Found adjacent unopen 3rd node in kiem")
	assert_true(wgv.click_node(third_node_id), "theorycraft 3rd node (6 pts total)")
	assert_eq(wgv.plan_cost(), 6)
	assert_true(scr._apply.disabled, "6 pts > 5 unspent: Apply disabled")
	assert_true(scr._counters.text.contains("1 short"), "D1 Points shows exact shortfall: %s" % scr._counters.text)

	# Clicking planned 3rd node removes it cleanly back to 4 pts
	assert_true(wgv.click_node(third_node_id), "clicking planned node removes it")
	assert_eq(wgv.plan(), [1, 2])
	assert_eq(wgv.plan_cost(), 4)
	assert_false(scr._apply.disabled)

	# Switching tabs with uncommitted Way plan triggers Keep / Discard / Cancel guard
	assert_false(scr.switch_tab(DaoDoScreen.TAB_DAO_DO), "dirty Way plan arms tab-switch guard")
	assert_true(scr.find_child("Switch_keep", true, false) != null)
	assert_true(scr.find_child("Switch_discard", true, false) != null)
	assert_true(scr.find_child("Switch_cancel", true, false) != null)
	(scr.find_child("Switch_cancel", true, false) as Button).pressed.emit()
	assert_eq(scr.active_tab(), DaoDoScreen.TAB_THE_WAY)
	assert_eq(wgv.plan(), [1, 2], "Cancel preserved pending Way plan")

	# Leaving with pending Way plan asks Keep / Discard / Cancel
	assert_true(scr.ask_leave(), "ask_leave prompts when Way plan pending")
	assert_true(scr.cancel_inline(), "Esc/cancel_inline disarms leave prompt")

	# Confirm in place Apply emits way_apply(way_id, node_ids) and commits cleanly via GameSession
	var emitted: Array = []
	scr.action_requested.connect(func(a: String, args: Array): emitted.append([a, args]))
	scr._apply.pressed.emit()
	assert_eq(emitted.size(), 0, "Apply arms Confirm in place first")
	var confirm_btn: Button = scr.find_child("ConfirmApply", true, false) as Button
	assert_true(confirm_btn != null, "ConfirmApply button armed")
	confirm_btn.pressed.emit()
	assert_eq(emitted, [["way_apply", ["kiem", [1, 2]]]])

	var apply_res: Dictionary = s.way_apply("kiem", [1, 2])
	assert_true(bool(apply_res.get("ok", false)), "real GameSession.way_apply succeeded")
	assert_eq(s.player.tree_points, 1, "5 - 4 = 1 shared point remaining")

	# Search folded via TextNorm.fold() finds Vietnamese diacritic capstone without diacritics
	scr.show_view(GameQuery.dao_do(s), DaoDoScreen.TAB_THE_WAY, false)
	var m_cnt: int = wgv.apply_search("nhat kiem")
	assert_true(m_cnt >= 1, "TextNorm.fold() matched 'nhat kiem' -> Nhất Kiếm")
	var matched_id: int = wgv.next_match()
	assert_eq(matched_id, one_sword_id, "next_match focused Nhất Kiếm (#%d)" % one_sword_id)
	assert_true(wgv.card_text().contains("Nhất Kiếm"), "D3 Node card displayed matched capstone")

	# Capstone TooltipLayer content includes capstones and closes rules
	var ctip: Dictionary = wgv.capstone_tooltip_content()
	assert_true(str(ctip.get("title", "")).contains("Kiếm Đạo"), str(ctip))
	assert_true(Array(ctip.get("lines", [])).size() >= 6, "lists all Kiếm Đạo capstones")
	s.shutdown()


func test_way_glimpse_modal_choose_decline_esc_and_real_session_commit() -> void:
	var s: GameSession = _make_session(103)
	var offer: Array = DaoWay.roll_glimpse_offer(s.player, s.gd, str(s.seed_value))
	assert_eq(offer.size(), 5, "5 distinct Ways offered")
	s.pending_way_glimpse = {"realm": 1, "offer": offer, "source_event": "test_glimpse"}
	assert_eq(str(s.pending_blocker().get("kind", "")), "way_glimpse")

	var modal: WayGlimpseModal = auto_free(WayGlimpseModal.new())
	add_child(modal)
	var wdata: Dictionary = GameQuery.dao_ways(s)
	var gview: Dictionary = WayGlimpseModal.build_view(wdata, _eff_rules, {
		"name": s.player.name, "realm_label": "Trúc Cơ Sơ Kỳ", "resumed": false,
	})
	modal.open_modal(gview)
	await get_tree().process_frame

	assert_eq(modal.card_count(), 5, "renders 5 offered Way cards")
	var chosen_id: String = str(offer[0])
	var card_tip: Dictionary = modal.card_tooltip_content(chosen_id)
	assert_true(str(card_tip.get("title", "")) != "" and not Array(card_tip.get("lines", [])).is_empty(),
		"TooltipLayer card breakdown populated")

	# Dual-resolution fit_viewport checks (1280x720 and 1920x1080)
	modal.fit_viewport(1280.0, 720.0)
	assert_true(modal.custom_minimum_size.x <= 1280.0 - 70.0, "fits 720p width")
	modal.fit_viewport(1920.0, 1080.0)
	assert_true(modal.custom_minimum_size.x <= 1160.0, "fits 1080p width")

	# Choose -> Confirm in place -> Esc disarms -> Re-arm -> Confirm -> commits on GameSession
	var picked: Array = []
	modal.way_chosen.connect(func(wid: String): picked.append(wid))
	assert_true(modal.select_way(chosen_id))
	assert_true(modal.arm_choose())
	assert_eq(modal.armed_action(), "choose")
	assert_true(modal.cancel_inline(), "Esc disarms Choose confirm")
	assert_eq(modal.armed_action(), "")
	assert_eq(picked.size(), 0)

	assert_true(modal.arm_choose())
	assert_true(modal.confirm_armed())
	assert_eq(picked, [chosen_id])

	var pick_res: Dictionary = s.way_pick_glimpse(chosen_id)
	assert_true(bool(pick_res.get("ok", false)), "real way_pick_glimpse succeeded")
	assert_true(s.player.ways_unlocked.has(chosen_id), "chosen Way unlocked")
	assert_eq(str(s.pending_blocker().get("kind", "")), "none")

	# Test Decline flow on a fresh session: consumes realm allowance & removes unused-glimpse heads-up
	var s2: GameSession = _make_session(104)
	var offer2: Array = DaoWay.roll_glimpse_offer(s2.player, s2.gd, str(s2.seed_value))
	s2.pending_way_glimpse = {"realm": 1, "offer": offer2, "source_event": "test_decline"}
	var gview2: Dictionary = WayGlimpseModal.build_view(GameQuery.dao_ways(s2), _eff_rules, {"name": s2.player.name})
	modal.open_modal(gview2)
	picked.clear()
	assert_true(modal.arm_decline())
	assert_eq(modal.armed_action(), "decline")
	assert_true(modal.confirm_armed())
	assert_eq(picked, [""])
	var dec_res: Dictionary = s2.way_pick_glimpse("")
	assert_true(bool(dec_res.get("ok", false)) and bool(dec_res.get("declined", false)))
	assert_false(bool(GameQuery.dao_ways(s2).get("can_glimpse", true)), "realm glimpse consumed after decline")
	assert_true(s2.player.ways_unlocked.is_empty(), "no Way unlocked on decline")

	# Zero built-in tooltip_text on modal or its descendants
	for ctl in modal.find_children("*", "Control", true, false):
		assert_eq((ctl as Control).tooltip_text, "", "zero built-in tooltip_text on %s" % ctl.name)
	s.shutdown()
	s2.shutdown()


func test_performance_tab_open_and_151_node_redraw_budgets() -> void:
	var s: GameSession = _make_session(105)
	s.player.ways_unlocked = ["kiem"]
	s.player.way_nodes_open = {"kiem": [0, 1, 2, 5, 6]}
	s.sync_player()

	var t0: int = Time.get_ticks_usec()
	var scr: DaoDoScreen = _make_screen(s)
	var open_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_true(open_ms <= 200.0, "The Way tab open %.2f ms <= 200 ms" % open_ms)

	var t_sw: int = Time.get_ticks_usec()
	scr.switch_tab(DaoDoScreen.TAB_DAO_DO, true)
	scr.switch_tab(DaoDoScreen.TAB_THE_WAY, true)
	var switch_ms: float = float(Time.get_ticks_usec() - t_sw) / 1000.0
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_true(switch_ms <= 200.0, "Tab switch %.2f ms <= 200 ms" % switch_ms)

	var wgv: WayGraphView = scr.way_graph_view()
	var can: Control = wgv.graph_canvas()
	can.size = Vector2(980, 620)
	wgv.fit_graph()
	await get_tree().process_frame
	await get_tree().process_frame
	var draw_ms: float = float(can.get("last_draw_ms"))
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_true(draw_ms <= 16.7, "151-node Kiếm Đạo redraw %.2f ms <= 16.7 ms" % draw_ms)
	assert_eq(int(can.get("drawn_nodes")), 151, "all 151 Kiếm Đạo nodes rendered at fit zoom")

	# Redraw-only-on-change check
	var draws_before: int = int(can.get("draws"))
	for _i in 4:
		await get_tree().process_frame
	assert_eq(int(can.get("draws")), draws_before, "idle frames trigger 0 redraws")
	wgv.pan(Vector2(18, 0))
	await get_tree().process_frame
	assert_eq(int(can.get("draws")), draws_before + 1, "pan triggers exactly 1 redraw")

	# Zero built-in tooltip_text across DaoDoScreen + WayGraphView
	for ctl in scr.find_children("*", "Control", true, false):
		assert_eq((ctl as Control).tooltip_text, "", "zero built-in tooltip_text on %s" % ctl.name)
	s.shutdown()
