extends DaoTestSuite
## Unit & UI integration suite for Expansion 3 Lane M4 (Đạo Đồ Cluster Mastery Canvas Sigils,
## Mastery Picker Popover UI, Toolbar Mastery Counter, VI/EN strings, and GameSession.tree_mastery_apply):
## - Deterministic sigil anchors across all 863/863 non-keystone clusters with clearance >= 0.72 units
##   to every tree node (member and nearby) and between sigils, plus 0 sigils on the 43 keystone clusters;
## - Canvas click-to-emit `mastery_sigil_clicked(cluster_id)` for unlocked/committed sigils (locked sigils
##   show info without emitting click), colorblind Okabe-Ito accent remapping, and reduced-motion static draw;
## - Toolbar Mastery badge (`remaining/budget`), Mastery Picker popover with 5 options, staging into
##   `pending_masteries`, `taken_elsewhere` disable state across clusters of the same group, Cancel & Esc
##   dismissal, and Plan -> Apply commit through `GameSession.tree_mastery_apply`.

static var _gd: GameData
static var _tree: DaoDoTree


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
	return _gd


func _make_canvas() -> DaoDoCanvas:
	_data()
	var c: DaoDoCanvas = auto_free(DaoDoCanvas.new())
	c.families = _gd.file("ui_windows").get("dao_do", {}).get("families", {})
	c.size = Vector2(1280, 720)
	add_child(c)
	c.setup(_tree)
	return c


func _make_session(seed_v: int = 84) -> GameSession:
	var g: GameData = _data()
	var s: GameSession = TestFixtures.cached_session(
		84,
		{"mode": "roll", "name": "Hàn Tinh Thông", "gender": "male", "origin": "tan_tu"},
		g
	)
	assert_true(s != null and s.player != null, "cached_session ok")
	s.seed_value = seed_v
	# Set peak realm to R3 (Nguyên Anh) -> budget_by_realm[3] == 4 Mastery Points
	s.player.realm_index = 3
	s.player.stage = 0
	s.player.level = Ladder.stage_first_level(g, 3, 0)
	s.player.level_peak = s.player.level
	s.player.tree_points = 20
	s.player.dao_do_masteries = {}
	s.sync_player()
	return s


func _make_screen(s: GameSession) -> DaoDoScreen:
	var scr: DaoDoScreen = auto_free(DaoDoScreen.new())
	scr.tree = _tree
	scr.cfg = _data().file("ui_windows").get("dao_do", {})
	scr.size = Vector2(1280, 720)
	scr.node_reader = func(id: int, pending: Array) -> Dictionary: return GameQuery.dao_do_node(s, id, pending)
	scr.plan_summary_reader = func(pending: Array) -> Array: return GameQuery.dao_do_plan_summary(s, pending)
	scr.side_trees_reader = func() -> Dictionary: return GameQuery.side_trees(s)
	scr.ways_reader = func() -> Dictionary: return GameQuery.dao_ways(s)
	scr.mastery_reader = func(cid: int, pn: Array, pm: Dictionary) -> Dictionary:
		return GameQuery.dao_do_cluster_mastery(s, cid, pn, pm, scr._loc())
	add_child(scr)
	scr.show_view(GameQuery.dao_do(s), DaoDoScreen.TAB_DAO_DO, false)
	return scr


func _find_two_same_group_clusters() -> Array:
	_data()
	var by_group: Dictionary = {}
	for cid in DaoDoMastery.non_keystone_clusters(_tree):
		var gid: String = DaoDoMastery.cluster_group(_tree, cid)
		if gid == "":
			continue
		var nots: Array[int] = DaoDoMastery.cluster_notables(_tree, cid)
		if nots.is_empty():
			continue
		if not by_group.has(gid):
			by_group[gid] = []
		(by_group[gid] as Array).append(cid)
		if (by_group[gid] as Array).size() >= 2:
			return [gid, int(by_group[gid][0]), int(by_group[gid][1])]
	return []


func test_all_863_cluster_sigils_meet_clearance_and_determinism() -> void:
	var c1 := _make_canvas()
	var c2 := _make_canvas()
	assert_false(c1.show_mastery_sigils, "archived floating sigils default to disabled")
	assert_false(c2.show_mastery_sigils, "second canvas also disables floating sigils by default")
	c1.show_mastery_sigils = true
	c2.show_mastery_sigils = true
	c1.ensure_mastery_sigils()
	c2.ensure_mastery_sigils()
	var cids: PackedInt32Array = c1.mastery_sigil_clusters()
	assert_eq(c1.mastery_sigil_count(), 863, "all 863 non-keystone clusters receive a Mastery sigil")
	assert_eq(c2.mastery_sigil_count(), 863, "second canvas builds identical sigil count")

	# Verify 0 sigils on the 58 keystone clusters
	var ks_cids: Array[int] = DaoDoMastery.keystone_clusters(_tree)
	assert_eq(ks_cids.size(), 58, "58 keystone clusters on map")
	for kcid in ks_cids:
		assert_eq(c1.mastery_sigil_world_pos(kcid), Vector2.INF, "keystone cluster %d has no Mastery sigil" % kcid)

	# Build spatial hash over all 8,051 tree nodes to verify min_dist >= 0.72 against BOTH cluster and nearby nodes
	var node_grid: Dictionary = {}
	var indexed_nodes: int = 0
	for raw_id in _tree.nodes:
		var nd: Dictionary = _tree.nodes[raw_id]
		var np := Vector2(float(nd.get("x", 0.0)), float(nd.get("y", 0.0)))
		var cell := Vector2i(int(floor(np.x * 0.5)), int(floor(np.y * 0.5)))
		if not node_grid.has(cell):
			node_grid[cell] = []
		(node_grid[cell] as Array).append(np)
		indexed_nodes += 1
	assert_eq(indexed_nodes, _tree.nodes.size(), "all tree nodes indexed in spatial grid")

	var worst_node_dist: float = INF
	var sigil_grid: Dictionary = {}
	var worst_sigil_dist: float = INF
	var checked_node_pairs: int = 0
	for cid in cids:
		var p1: Vector2 = c1.mastery_sigil_world_pos(cid)
		var p2: Vector2 = c2.mastery_sigil_world_pos(cid)
		assert_eq(p1, p2, "sigil anchor for cluster %d is deterministic" % cid)
		assert_true(c1.mastery_sigil_group(cid) != "", "cluster %d has valid mastery group" % cid)
		var gx: int = int(floor(p1.x * 0.5))
		var gy: int = int(floor(p1.y * 0.5))
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var cell := Vector2i(gx + dx, gy + dy)
				if node_grid.has(cell):
					for np in node_grid[cell] as Array:
						checked_node_pairs += 1
						var d: float = p1.distance_to(np as Vector2)
						if d < worst_node_dist:
							worst_node_dist = d
				if sigil_grid.has(cell):
					for sp in sigil_grid[cell] as Array:
						var ds: float = p1.distance_to(sp as Vector2)
						if ds < worst_sigil_dist:
							worst_sigil_dist = ds
		var scell := Vector2i(gx, gy)
		if not sigil_grid.has(scell):
			sigil_grid[scell] = []
		(sigil_grid[scell] as Array).append(p1)

	assert_true(checked_node_pairs > 5000, "spatial clearance test actually evaluated nearby nodes (%d)" % checked_node_pairs)
	assert_true(worst_node_dist >= 0.72 and worst_node_dist < INF, "min sigil-to-node distance across all 863 clusters must be >= 0.72 (got %.4f)" % worst_node_dist)
	assert_true(worst_sigil_dist >= 0.72 and worst_sigil_dist < INF, "min sigil-to-sigil distance across all 863 clusters must be >= 0.72 (got %.4f)" % worst_sigil_dist)


func test_canvas_sigil_click_signal_colorblind_and_reduced_motion() -> void:
	var c := _make_canvas()
	assert_false(c.show_mastery_sigils, "show_mastery_sigils defaults to false")
	c.show_mastery_sigils = true
	c.ensure_mastery_sigils()
	var cids: PackedInt32Array = c.mastery_sigil_clusters()
	var cid: int = int(cids[0])
	var wpos: Vector2 = c.mastery_sigil_world_pos(cid)
	c.centre_at(wpos)
	c.zoom_by(12.0)   # ensure well above icons_from * 0.75
	await get_tree().process_frame

	var clicked: Array = []
	var hovered: Array = []
	c.mastery_sigil_clicked.connect(func(id: int): clicked.append(id))
	c.mastery_hovered.connect(func(id: int, _at: Vector2): hovered.append(id))

	var spos: Vector2 = c.mastery_sigil_screen_pos(cid)
	assert_eq(c.mastery_sigil_at(spos), cid, "mastery_sigil_at hits the centered sigil")
	assert_eq(c.node_at(spos), -1, "no node at sigil pos (scale=%.2f, spos=%s, node=%d)" % [c.scale_px(), str(spos), c.node_at(spos)])

	# Locked sigil click: does NOT emit mastery_sigil_clicked; emits mastery_hovered instead
	var ev_down := InputEventMouseButton.new()
	ev_down.button_index = MOUSE_BUTTON_LEFT
	ev_down.pressed = true
	ev_down.position = spos
	var ev_up := InputEventMouseButton.new()
	ev_up.button_index = MOUSE_BUTTON_LEFT
	ev_up.pressed = false
	ev_up.position = spos
	c._gui_input(ev_down)
	c._gui_input(ev_up)
	assert_eq(clicked, [], "locked sigil click must not emit mastery_sigil_clicked")
	assert_true(hovered.has(cid), "locked sigil click surfaces hover info for cluster")

	# Unlocked sigil click: emits mastery_sigil_clicked(cid)
	c.set_mastery_state([cid], {}, {}, 2)
	assert_true(c.is_processing(), "spendable unlocked sigil pulses when reduced_motion is false")
	c._gui_input(ev_down)
	c._gui_input(ev_up)
	assert_eq(clicked, [cid], "unlocked sigil click emits mastery_sigil_clicked(cluster_id)")

	# Reduced motion stops pulse animation
	c.set_accessibility(true, false)
	assert_false(c.is_processing(), "reduced_motion disables pulse processing")

	# Colorblind mode remaps Wood & Fire Mastery group accents to Okabe-Ito distinct colours
	var fire_default: Color = c.mastery_accent_colour("fire_offense")
	var wood_default: Color = c.mastery_accent_colour("wood_wind")
	c.set_accessibility(true, true)
	var fire_cb: Color = c.mastery_accent_colour("fire_offense")
	var wood_cb: Color = c.mastery_accent_colour("wood_wind")
	assert_true(fire_cb != fire_default, "colorblind mode swaps fire_offense accent")
	assert_true(wood_cb != wood_default, "colorblind mode swaps wood_wind accent")
	assert_true(fire_cb != wood_cb, "colorblind fire_offense and wood_wind remain distinct")

	# Committed sigil click also emits mastery_sigil_clicked(cid) for inspection
	clicked.clear()
	c.set_mastery_state([cid], {str(cid): "fire_cluster_amp"}, {}, 1)
	c._gui_input(ev_down)
	c._gui_input(ev_up)
	assert_eq(clicked, [cid], "committed sigil click emits mastery_sigil_clicked(cluster_id)")


func test_popover_staging_taken_elsewhere_dismissal_and_session_apply() -> void:
	var s: GameSession = _make_session(85)
	var pair: Array = _find_two_same_group_clusters()
	assert_eq(pair.size(), 3, "found two distinct clusters sharing a Mastery group")
	var gid: String = str(pair[0])
	var cid_a: int = int(pair[1])
	var cid_b: int = int(pair[2])

	# Unlock both clusters by adding one notable from each to player.tree_nodes
	var not_a: int = int(DaoDoMastery.cluster_notables(_tree, cid_a)[0])
	var not_b: int = int(DaoDoMastery.cluster_notables(_tree, cid_b)[0])
	if not s.player.tree_nodes.has(not_a):
		s.player.tree_nodes.append(not_a)
	if not s.player.tree_nodes.has(not_b):
		s.player.tree_nodes.append(not_b)
	s.sync_player()

	var scr: DaoDoScreen = _make_screen(s)
	assert_true(scr.mastery_badge_text().contains("4/4"), "toolbar mastery badge shows 4/4: %s" % scr.mastery_badge_text())
	assert_false(scr.is_mastery_popover_open(), "popover starts closed")

	# Opening popover on unlocked cluster A shows group name and all 5 options
	var opened: bool = scr.open_mastery_popover(cid_a, Vector2(360, 260))
	assert_true(opened, "popover opens for unlocked cluster A")
	assert_true(scr.is_mastery_popover_open())
	assert_eq(scr.open_mastery_popover_cluster(), cid_a)
	var dto_a: Dictionary = GameQuery.dao_do_cluster_mastery(s, cid_a, [], {}, scr._loc())
	var opts_a: Array = Array(dto_a.get("options", []))
	assert_eq(opts_a.size(), 5, "group %s exposes 5 Mastery options" % gid)
	var title_lbl: Label = scr.mastery_popover().find_child("MasteryGroupTitle", true, false) as Label
	assert_true(title_lbl != null and title_lbl.text.contains(str(dto_a.get("group_name", ""))), "popover header shows group_name")

	# Stage option 0 on cluster A via its button
	var opt0_id: String = str((opts_a[0] as Dictionary).get("id", ""))
	var opt1_id: String = str((opts_a[1] as Dictionary).get("id", ""))
	var opt0_btn: Button = scr.mastery_popover().find_child("MasteryOptBtn_" + opt0_id, true, false) as Button
	assert_true(opt0_btn != null and not opt0_btn.disabled, "option 0 button is enabled on cluster A")
	opt0_btn.pressed.emit()
	assert_eq(scr.mastery_plan(), {str(cid_a): opt0_id}, "option 0 staged for cluster A")
	assert_true(scr.mastery_badge_text().contains("3/4 (-1)"), "toolbar badge reflects staged mastery: %s" % scr.mastery_badge_text())

	# Open popover on cluster B (same group): option 0 must be disabled with taken_elsewhere reason
	assert_true(scr.open_mastery_popover(cid_b, Vector2(400, 280)), "popover opens for unlocked cluster B")
	var opt0_b_btn: Button = scr.mastery_popover().find_child("MasteryOptBtn_" + opt0_id, true, false) as Button
	var opt0_b_reason: Label = scr.mastery_popover().find_child("MasteryOptReason_" + opt0_id, true, false) as Label
	var opt1_b_btn: Button = scr.mastery_popover().find_child("MasteryOptBtn_" + opt1_id, true, false) as Button
	assert_true(opt0_b_btn != null and opt0_b_btn.disabled, "option 0 is disabled on cluster B (taken_elsewhere)")
	assert_true(opt0_b_reason != null and not opt0_b_reason.text.is_empty(), "taken_elsewhere disable_reason is shown")
	assert_true(opt1_b_btn != null and not opt1_b_btn.disabled, "option 1 remains selectable on cluster B")

	# Cancel button dismisses popover while preserving staged plan
	var cancel_btn: Button = scr.mastery_popover().find_child("MasteryCancelBtn", true, false) as Button
	assert_true(cancel_btn != null)
	cancel_btn.pressed.emit()
	assert_false(scr.is_mastery_popover_open(), "Cancel button dismisses popover")
	assert_eq(scr.mastery_plan(), {str(cid_a): opt0_id}, "Cancel preserves staged mastery pick")

	# Re-open popover and dismiss with Esc (cancel_inline)
	assert_true(scr.open_mastery_popover(cid_b, Vector2(400, 280)))
	assert_true(scr.cancel_inline(), "Esc cancel_inline closes open Mastery popover first")
	assert_false(scr.is_mastery_popover_open(), "popover closed after Esc")

	# Re-open cluster B, stage option 1, verify Apply flow emits tree_mastery_apply and commits on GameSession
	assert_true(scr.open_mastery_popover(cid_b, Vector2(400, 280)))
	var opt1_b_btn2: Button = scr.mastery_popover().find_child("MasteryOptBtn_" + opt1_id, true, false) as Button
	opt1_b_btn2.pressed.emit()
	assert_eq(scr.mastery_plan().size(), 2, "two Masteries staged across clusters A and B")

	# Verify no banned/emoji glyphs inside popover labels
	for lbl in scr.mastery_popover().find_children("*", "Label", true, false):
		var lt: String = (lbl as Label).text
		assert_false(lt.contains("⚠") or lt.contains("⭐") or lt.contains("🔥"), "no banned emoji glyphs in popover: %s" % lt)

	var emitted: Array = []
	scr.action_requested.connect(func(act: String, args: Array): emitted.append([act, args]))
	scr._apply.pressed.emit()
	assert_eq(emitted, [], "Apply arms confirmation before emitting")
	var confirm_btn: Button = scr.find_child("ConfirmApply", true, false) as Button
	assert_true(confirm_btn != null, "ConfirmApply button present")
	confirm_btn.pressed.emit()
	assert_eq(emitted.size(), 1, "ConfirmApply emits once")
	assert_eq(str(emitted[0][0]), "allocate_dao_do_plan", "emits atomic allocate_dao_do_plan for mastery-only plan")
	assert_eq(Array(emitted[0][1][0]), [], "node list empty for mastery-only plan")
	var picks: Dictionary = Dictionary(emitted[0][1][1])
	assert_eq(picks, {str(cid_a): opt0_id, str(cid_b): opt1_id})

	# Commit via real GameSession.tree_mastery_apply and refresh DaoDoScreen
	var res: Dictionary = s.tree_mastery_apply(picks)
	assert_true(bool(res.get("ok", false)), "GameSession.tree_mastery_apply succeeded: %s" % str(res))
	assert_eq(int(res.get("budget", -1)), 4)
	assert_eq(int(res.get("spent", -1)), 2)
	assert_eq(int(res.get("remaining", -1)), 2)
	assert_eq(str(Dictionary(res.get("masteries", {})).get(str(cid_a), "")), opt0_id)
	assert_eq(str(Dictionary(res.get("masteries", {})).get(str(cid_b), "")), opt1_id)

	scr.show_view(GameQuery.dao_do(s), DaoDoScreen.TAB_DAO_DO, false)
	assert_eq(scr.mastery_plan(), {}, "committed Masteries pruned from staged plan")
	assert_true(scr.mastery_badge_text().contains("2/4"), "toolbar badge updated to 2/4 after commit: %s" % scr.mastery_badge_text())

	# Inspecting committed cluster A shows opt0 Active and opt1 Taken (taken_elsewhere)
	assert_true(scr.open_mastery_popover(cid_a, Vector2(360, 260)))
	var committed_btn: Button = scr.mastery_popover().find_child("MasteryOptBtn_" + opt0_id, true, false) as Button
	var taken_btn: Button = scr.mastery_popover().find_child("MasteryOptBtn_" + opt1_id, true, false) as Button
	assert_true(committed_btn != null and committed_btn.disabled and committed_btn.text == "Active", "opt0 marked Active")
	assert_true(taken_btn != null and taken_btn.disabled and taken_btn.text == "Taken", "opt1 marked Taken on cluster A")
	s.shutdown()


func test_popover_and_card_deduplicate_summary_vs_mod_lines_and_fit_1080p() -> void:
	var s: GameSession = _make_session(86)
	var scr: DaoDoScreen = _make_screen(s)
	scr.size = Vector2(1920, 1080)
	await get_tree().process_frame

	var mock_cid: int = 777
	var mock_dto: Dictionary = {
		"valid": true,
		"cluster_id": mock_cid,
		"group_id": "fire_offense",
		"group_name": "Flame Mastery",
		"accent": "#E86A3A",
		"budget": 4,
		"remaining_after_plan": 3,
		"unlocked": true,
		"unlocked_committed": true,
		"chosen_mastery_id": "opt_with_summary",
		"planned_mastery_id": "",
		"allow_reallocate": false,
		"options": [
			{
				"id": "opt_with_summary",
				"name": "Blazing Amplification",
				"summary": "+20% to all modifiers in this cluster and +12% Fire damage",
				"cluster_amp_pct": 20.0,
				"mod_lines": ["+12% Sát thương Hỏa (legacy fallback)"],
				"committed": true,
				"planned": false,
				"taken_elsewhere": false,
				"selectable": false,
				"disable_reason": "",
			},
			{
				"id": "opt_fallback_only",
				"name": "Raw Stat Fallback",
				"summary": "",
				"cluster_amp_pct": 15.0,
				"mod_lines": ["+10% Fire Penetration", "+5% Burn Chance"],
				"committed": false,
				"planned": false,
				"taken_elsewhere": false,
				"selectable": true,
				"disable_reason": "",
			},
			{
				"id": "opt_three",
				"name": "Cinder Surge",
				"summary": "+15% Ignition damage over time against burning targets",
				"cluster_amp_pct": 0.0,
				"mod_lines": ["+15% Sát thương Thiêu Đốt (duplicate)"],
				"committed": false,
				"planned": false,
				"taken_elsewhere": false,
				"selectable": true,
				"disable_reason": "",
			},
			{
				"id": "opt_four",
				"name": "Ashen Resilience",
				"summary": "+8% Fire Resistance and +4% Linh Lực recovery while ignited",
				"cluster_amp_pct": 0.0,
				"mod_lines": ["+8% Kháng Hỏa (duplicate)"],
				"committed": false,
				"planned": false,
				"taken_elsewhere": false,
				"selectable": true,
				"disable_reason": "",
			},
			{
				"id": "opt_disabled_reason",
				"name": "Solar Nova",
				"summary": "+25% Fire critical strike multiplier on skills with Fire tag",
				"cluster_amp_pct": 0.0,
				"mod_lines": ["+25% Bội số Bạo kích Hỏa (duplicate)"],
				"committed": false,
				"planned": false,
				"taken_elsewhere": true,
				"selectable": false,
				"disable_reason": "Already chosen in another Flame Mastery cluster on your Dao Do tree.",
			},
		],
	}
	scr.mastery_reader = func(_cid: int, _pn: Array, _pm: Dictionary) -> Dictionary:
		return mock_dto

	assert_true(scr.open_mastery_popover(mock_cid, Vector2(600, 320)), "mock popover opens")
	await get_tree().process_frame

	# 1. Option with non-empty summary renders summary ONCE and does NOT render duplicate mod_lines or amp line
	var row_sum: PanelContainer = scr.mastery_popover().find_child("MasteryOpt_opt_with_summary", true, false) as PanelContainer
	assert_true(row_sum != null, "MasteryOpt_opt_with_summary exists")
	var sum_texts: Array[String] = []
	for lbl in row_sum.find_children("*", "Label", true, false):
		sum_texts.append((lbl as Label).text)
	var sum_joined: String = "\n".join(sum_texts)
	var sum_hits: int = 0
	for t in sum_texts:
		if t == "+20% to all modifiers in this cluster and +12% Fire damage":
			sum_hits += 1
	assert_eq(sum_hits, 1, "summary rendered exactly once when present: %s" % sum_joined)
	assert_false(sum_joined.contains("legacy fallback"), "mod_lines suppressed when summary is non-empty: %s" % sum_joined)

	# 2. Option with empty summary falls back to rendering cluster_amp_line + mod_lines
	var row_fb: PanelContainer = scr.mastery_popover().find_child("MasteryOpt_opt_fallback_only", true, false) as PanelContainer
	assert_true(row_fb != null, "MasteryOpt_opt_fallback_only exists")
	var fb_texts: Array[String] = []
	for lbl in row_fb.find_children("*", "Label", true, false):
		fb_texts.append((lbl as Label).text)
	var fb_joined: String = "\n".join(fb_texts)
	assert_true(fb_joined.contains("+10% Fire Penetration"), "fallback renders mod_lines when summary is empty: %s" % fb_joined)
	assert_true(fb_joined.contains("+5% Burn Chance"), "fallback renders all mod_lines when summary is empty: %s" % fb_joined)
	assert_true(fb_joined.contains("15"), "fallback includes cluster_amp_pct when summary is empty: %s" % fb_joined)

	# 3. Hover card (_show_mastery_card) also deduplicates summary vs mod_lines and falls back when summary == ""
	scr._show_mastery_card(mock_cid, Vector2(500, 300))
	var card_with_sum: String = scr.card_text()
	assert_true(card_with_sum.contains("+20% to all modifiers in this cluster and +12% Fire damage"), "card shows summary")
	assert_false(card_with_sum.contains("legacy fallback"), "card suppresses mod_lines when summary is non-empty: %s" % card_with_sum)

	var fallback_dto: Dictionary = mock_dto.duplicate(true)
	fallback_dto["chosen_mastery_id"] = "opt_fallback_only"
	scr.mastery_reader = func(_cid: int, _pn: Array, _pm: Dictionary) -> Dictionary:
		return fallback_dto
	scr._show_mastery_card(mock_cid, Vector2(500, 300))
	var card_fb: String = scr.card_text()
	assert_true(card_fb.contains("+10% Fire Penetration") and card_fb.contains("+5% Burn Chance"), "card falls back to mod_lines when summary is empty: %s" % card_fb)

	# 4. At 1920x1080, 5 options (including 1 disabled with a 2-line reason) fit cleanly without vertical scroll clipping
	var pop: PanelContainer = scr.mastery_popover()
	assert_true(pop.size.y <= 720.0 + 1.0, "popover height clamped within 720px at 1080p (got %.1f)" % pop.size.y)
	assert_true(scr._mastery_box.size.y <= scr._mastery_scroll.size.y + 1.0,
		"all 5 options + header + footer fit without vertical scroll clipping (box=%.1f scroll=%.1f pop=%.1f)" % [
			scr._mastery_box.size.y, scr._mastery_scroll.size.y, pop.size.y])
	s.shutdown()


func test_all_863_mastery_sigils_clear_edges_and_prefer_own_cluster() -> void:
	_data()
	DaoDoCanvas.clear_sigil_layout_cache()
	var c := _make_canvas()
	assert_false(c.show_mastery_sigils, "floating sigils archived/disabled by default")
	c.show_mastery_sigils = true
	var t0: int = Time.get_ticks_usec()
	c.ensure_mastery_sigils()
	var cold_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0

	var c_cached := _make_canvas()
	c_cached.show_mastery_sigils = true
	var t1: int = Time.get_ticks_usec()
	c_cached.ensure_mastery_sigils()
	var warm_ms: float = float(Time.get_ticks_usec() - t1) / 1000.0

	var cids: PackedInt32Array = c.mastery_sigil_clusters()
	assert_eq(cids.size(), 863, "all 863 non-keystone clusters receive a Mastery sigil")
	assert_eq(c_cached.mastery_sigil_count(), 863, "cached canvas builds identical sigil count")

	# Build spatial hashes for all tree nodes and all undirected tree edges
	var cell_inv: float = 0.5
	var node_grid: Dictionary = {}
	var pos_by_id: Dictionary = {}
	for raw_id in _tree.nodes:
		var nid: int = int(raw_id)
		var nd: Dictionary = _tree.nodes[raw_id]
		var np := Vector2(float(nd.get("x", 0.0)), float(nd.get("y", 0.0)))
		pos_by_id[nid] = np
		var cell := Vector2i(int(floor(np.x * cell_inv)), int(floor(np.y * cell_inv)))
		if not node_grid.has(cell):
			node_grid[cell] = []
		(node_grid[cell] as Array).append([nid, np])

	var edge_grid: Dictionary = {}
	var edge_count: int = 0
	for raw_id in _tree.nodes:
		var u: int = int(raw_id)
		var pa: Vector2 = pos_by_id[u]
		for nb in _tree.neighbors(u):
			var v: int = int(nb)
			if v <= u or not pos_by_id.has(v):
				continue
			var pb: Vector2 = pos_by_id[v]
			var min_gx: int = int(floor(minf(pa.x, pb.x) * cell_inv))
			var max_gx: int = int(floor(maxf(pa.x, pb.x) * cell_inv))
			var min_gy: int = int(floor(minf(pa.y, pb.y) * cell_inv))
			var max_gy: int = int(floor(maxf(pa.y, pb.y) * cell_inv))
			var seg: Array = [pa, pb]
			for gx in range(min_gx, max_gx + 1):
				for gy in range(min_gy, max_gy + 1):
					var ecell := Vector2i(gx, gy)
					if not edge_grid.has(ecell):
						edge_grid[ecell] = []
					(edge_grid[ecell] as Array).append(seg)
			edge_count += 1
	assert_true(edge_count > 8000, "all undirected tree edges indexed (%d)" % edge_count)

	var sigil_grid: Dictionary = {}
	var worst_node_dist: float = INF
	var worst_sigil_dist: float = INF
	var worst_edge_dist: float = INF
	var worst_foreign_dist: float = INF
	var edge_lt_035: int = 0
	var edge_lt_045: int = 0
	var closer_to_foreign: int = 0
	var foreign_lt_090: int = 0
	var empty_members: int = 0
	var empty_notables: int = 0

	for cid in cids:
		var p: Vector2 = c.mastery_sigil_world_pos(cid)
		assert_eq(p, c_cached.mastery_sigil_world_pos(cid), "cached anchor matches cold solve for cluster %d" % cid)
		var mem_idx: PackedInt32Array = c.mastery_sigil_member_indices(cid)
		var not_idx: PackedInt32Array = c.mastery_sigil_notable_indices(cid)
		if mem_idx.is_empty():
			empty_members += 1
		if not_idx.is_empty():
			empty_notables += 1

		var own_nodes: Array[int] = DaoDoMastery.cluster_nodes(_tree, cid)
		var own_set: Dictionary = {}
		var d_own: float = INF
		for nid in own_nodes:
			own_set[nid] = true
			if pos_by_id.has(nid):
				var d0: float = p.distance_to(pos_by_id[nid] as Vector2)
				if d0 < d_own:
					d_own = d0

		var gx: int = int(floor(p.x * cell_inv))
		var gy: int = int(floor(p.y * cell_inv))
		var d_nd: float = INF
		var d_for: float = INF
		var d_ed: float = INF
		for dx in range(-2, 3):
			for dy in range(-2, 3):
				var cell := Vector2i(gx + dx, gy + dy)
				if node_grid.has(cell):
					for item in node_grid[cell] as Array:
						var nid: int = int(item[0])
						var np: Vector2 = item[1] as Vector2
						var d: float = p.distance_to(np)
						if d < d_nd:
							d_nd = d
						if not own_set.has(nid) and d < d_for:
							d_for = d
				if abs(dx) <= 1 and abs(dy) <= 1:
					if sigil_grid.has(cell):
						for sp in sigil_grid[cell] as Array:
							var ds: float = p.distance_to(sp as Vector2)
							if ds < worst_sigil_dist:
								worst_sigil_dist = ds
					if edge_grid.has(cell):
						for seg in edge_grid[cell] as Array:
							var de: float = sqrt(DaoDoCanvas._dist_sq_point_segment(p, seg[0] as Vector2, seg[1] as Vector2))
							if de < d_ed:
								d_ed = de

		if d_nd < worst_node_dist:
			worst_node_dist = d_nd
		if d_ed < worst_edge_dist:
			worst_edge_dist = d_ed
		if d_for < worst_foreign_dist:
			worst_foreign_dist = d_for
		if d_ed < 0.35:
			edge_lt_035 += 1
		if d_ed < 0.45:
			edge_lt_045 += 1
		if d_for < d_own:
			closer_to_foreign += 1
		if d_for < 0.90:
			foreign_lt_090 += 1

		var scell := Vector2i(gx, gy)
		if not sigil_grid.has(scell):
			sigil_grid[scell] = []
		(sigil_grid[scell] as Array).append(p)

	if OS.has_environment("DAO_TEST_VERBOSE"):
		print(
			"MASTERY_SIGIL_METRICS cold_ms=%.2f warm_ms=%.2f worst_node=%.4f worst_sigil=%.4f worst_edge=%.4f worst_foreign=%.4f edge_lt_035=%d edge_lt_045=%d closer_to_foreign=%d foreign_lt_090=%d" % [
				cold_ms, warm_ms, worst_node_dist, worst_sigil_dist, worst_edge_dist, worst_foreign_dist,
				edge_lt_035, edge_lt_045, closer_to_foreign, foreign_lt_090
			]
		)
	assert_eq(empty_members, 0, "all 863 clusters populate _sigil_members")
	assert_eq(empty_notables, 0, "all 863 clusters populate _sigil_notables")
	assert_true(worst_node_dist >= 0.72 and worst_node_dist < INF, "min sigil-to-node distance >= 0.72 (got %.4f)" % worst_node_dist)
	assert_true(worst_sigil_dist >= 0.72 and worst_sigil_dist < INF, "min sigil-to-sigil distance >= 0.72 (got %.4f)" % worst_sigil_dist)
	assert_eq(edge_lt_035, 0, "zero sigils sit on top of an edge segment (< 0.35); worst=%.4f" % worst_edge_dist)
	assert_eq(edge_lt_045, 0, "zero sigils crowd an edge segment (< 0.45); worst=%.4f" % worst_edge_dist)
	assert_eq(closer_to_foreign, 0, "zero sigils are closer to a foreign node than their own cluster")
	assert_eq(foreign_lt_090, 0, "zero sigils crowd a foreign node (< 0.90); worst=%.4f" % worst_foreign_dist)

	# Exercise diegetic tether + cluster halo draw paths across locked-hovered, unlocked, planned, and committed states
	var cid0: int = int(cids[0])
	var cid1: int = int(cids[1])
	var cid2: int = int(cids[2])
	var cid3: int = int(cids[3])
	c.centre_at(c.mastery_sigil_world_pos(cid0))
	c.zoom_by(12.0)
	c.set_mastery_state([cid0, cid1, cid2], {str(cid0): "fire_cluster_amp"}, {str(cid1): "water_cluster_amp"}, 2)
	c.select_mastery(cid0)
	await get_tree().process_frame
	c.select_mastery(cid1)
	await get_tree().process_frame
	c.select_mastery(cid2)
	await get_tree().process_frame
	c.select_mastery(cid3)   # locked + selected halo & tether path
	await get_tree().process_frame
	assert_true(c.drawn_sigils >= 1, "at least one mastery sigil drawn in zoomed view")


func test_mastery_mode_toggle_esc_cluster_hover_and_node_click_popover() -> void:
	var s: GameSession = _make_session(87)
	var pair: Array = _find_two_same_group_clusters()
	assert_eq(pair.size(), 3, "found two clusters sharing a Mastery group")
	var cid_unlocked: int = int(pair[1])
	var cid_locked: int = int(pair[2])
	var not_a: int = int(DaoDoMastery.cluster_notables(_tree, cid_unlocked)[0])
	if not s.player.tree_nodes.has(not_a):
		s.player.tree_nodes.append(not_a)
	s.sync_player()

	var scr: DaoDoScreen = _make_screen(s)
	var c: DaoDoCanvas = scr.canvas()
	assert_false(c.show_mastery_sigils, "floating sigils disabled by default on screen canvas")
	assert_false(scr.is_mastery_mode(), "screen starts in Normal Mode")
	assert_false(c.is_mastery_mode(), "canvas starts in Normal Mode")

	# Normal mode renders zero floating octagon sigils
	c.centre_on(not_a, 24.0)
	await get_tree().process_frame
	assert_eq(c.drawn_sigils, 0, "Normal Mode draws zero floating sigils")

	# Pick a non-notable member node if available (otherwise the notable) to verify ANY node in cluster works
	var members_u: Array[int] = DaoDoMastery.cluster_nodes(_tree, cid_unlocked)
	var target_nid: int = not_a
	for mn in members_u:
		if mn != not_a:
			target_nid = mn
			break
	assert_eq(c.node_cluster_id(target_nid), cid_unlocked, "node_cluster_id maps cluster member to its cluster")
	assert_false(c.mastery_sigil_member_indices(cid_unlocked).is_empty(), "cluster member indices populated without building sigils")
	assert_false((c._cluster_edges.get(cid_unlocked, PackedInt32Array()) as PackedInt32Array).is_empty(), "cluster internal edges populated")

	# Clicking toolbar MasteryBadge button toggles Mastery Mode ON
	scr._mastery_badge.pressed.emit()
	assert_true(scr.is_mastery_mode(), "clicking MasteryBadge activates Mastery Mode")
	assert_true(c.is_mastery_mode(), "canvas synced to Mastery Mode")
	assert_true(scr.mastery_badge_text().contains("Mastery Mode"), "badge switches to Mastery Mode label: %s" % scr.mastery_badge_text())

	# Mastery Mode also draws zero floating octagon sigils
	c.centre_on(target_nid, 24.0)
	await get_tree().process_frame
	assert_eq(c.drawn_sigils, 0, "Mastery Mode draws zero floating sigils")

	# Hovering ANY node in the unlocked cluster illuminates the whole cluster and shows cluster hover card
	var spos_u: Vector2 = c.screen_pos_of(target_nid)
	var mm := InputEventMouseMotion.new()
	mm.position = spos_u
	c._gui_input(mm)
	await get_tree().process_frame
	assert_eq(c._hover_mastery, cid_unlocked, "hovering any cluster node sets _hover_mastery to cluster_id")
	var dto_u: Dictionary = GameQuery.dao_do_cluster_mastery(s, cid_unlocked, [], {}, scr._loc())
	var hcard_u: String = scr.card_text()
	assert_true(hcard_u.contains(str(dto_u.get("group_name", ""))), "Mastery Mode hover card shows group name: %s" % hcard_u)
	assert_true(hcard_u.contains("Click any node in this cluster"), "Mastery Mode hover card uses cluster click prompt: %s" % hcard_u)

	# Hovering a locked cluster's node previews all 5 option names above the locked hint
	var locked_nodes: Array[int] = DaoDoMastery.cluster_nodes(_tree, cid_locked)
	var locked_nid: int = int(locked_nodes[0])
	c.centre_on(locked_nid, 24.0)
	await get_tree().process_frame
	var mm_lk := InputEventMouseMotion.new()
	mm_lk.position = c.screen_pos_of(locked_nid)
	c._gui_input(mm_lk)
	await get_tree().process_frame
	assert_eq(c._hover_mastery, cid_locked, "hovering locked cluster node illuminates locked cluster")
	var dto_lk: Dictionary = GameQuery.dao_do_cluster_mastery(s, cid_locked, [], {}, scr._loc())
	var hcard_lk: String = scr.card_text()
	for raw_opt in Array(dto_lk.get("options", [])):
		var oname: String = str((raw_opt as Dictionary).get("name", ""))
		assert_true(hcard_lk.contains("◇ " + oname), "locked cluster hover card previews option '%s': %s" % [oname, hcard_lk])

	# Clicking ANY node in the unlocked cluster opens MasteryPopover and stages an option
	c.centre_on(target_nid, 24.0)
	await get_tree().process_frame
	var click_pos: Vector2 = c.screen_pos_of(target_nid)
	var mb_down := InputEventMouseButton.new()
	mb_down.button_index = MOUSE_BUTTON_LEFT
	mb_down.pressed = true
	mb_down.position = click_pos
	var mb_up := InputEventMouseButton.new()
	mb_up.button_index = MOUSE_BUTTON_LEFT
	mb_up.pressed = false
	mb_up.position = click_pos
	c._gui_input(mb_down)
	c._gui_input(mb_up)
	await get_tree().process_frame
	assert_true(scr.is_mastery_popover_open(), "clicking cluster node in Mastery Mode opens MasteryPopover")
	assert_eq(scr.open_mastery_popover_cluster(), cid_unlocked, "popover opened for clicked cluster")

	var opt0_id: String = str((Array(dto_u.get("options", []))[0] as Dictionary).get("id", ""))
	var opt0_btn: Button = scr.mastery_popover().find_child("MasteryOptBtn_" + opt0_id, true, false) as Button
	assert_true(opt0_btn != null and not opt0_btn.disabled, "option 0 selectable in Mastery Mode popover")
	opt0_btn.pressed.emit()
	assert_eq(scr.mastery_plan(), {str(cid_unlocked): opt0_id}, "Mastery staged from Mastery Mode popover")
	assert_true(scr.mastery_badge_text().contains("Mastery Mode") and scr.mastery_badge_text().contains("(-1)"),
		"Mastery Mode badge shows staged count: %s" % scr.mastery_badge_text())

	# Pressing Esc first closes the open popover while keeping Mastery Mode active
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	scr._unhandled_input(esc)
	assert_false(scr.is_mastery_popover_open(), "first Esc closes MasteryPopover")
	assert_true(scr.is_mastery_mode(), "first Esc stays in Mastery Mode")

	# Pressing Esc again exits Mastery Mode cleanly
	scr._unhandled_input(esc)
	assert_false(scr.is_mastery_mode(), "second Esc exits Mastery Mode")
	assert_false(c.is_mastery_mode(), "canvas exited Mastery Mode")
	assert_false(scr.mastery_badge_text().contains("Mastery Mode"), "badge returns to Normal Mode text: %s" % scr.mastery_badge_text())

	# Pressing M toggles Mastery Mode back on, and switching tab exits Mastery Mode
	var key_m := InputEventKey.new()
	key_m.physical_keycode = KEY_M
	key_m.pressed = true
	scr._unhandled_input(key_m)
	assert_true(scr.is_mastery_mode(), "pressing M activates Mastery Mode")
	scr.switch_tab(DaoDoScreen.TAB_SIDE_TREES, true)
	assert_false(scr.is_mastery_mode(), "switching away from Dao Do tab exits Mastery Mode")
	s.shutdown()


func test_normal_mode_node_card_mastery_summary_and_crest_draw() -> void:
	var s: GameSession = _make_session(88)
	var pair: Array = _find_two_same_group_clusters()
	assert_eq(pair.size(), 3, "found two clusters sharing a Mastery group")
	var cid_a: int = int(pair[1])
	var cid_b: int = int(pair[2])
	var not_a: int = int(DaoDoMastery.cluster_notables(_tree, cid_a)[0])
	var not_b: int = int(DaoDoMastery.cluster_notables(_tree, cid_b)[0])
	if not s.player.tree_nodes.has(not_a):
		s.player.tree_nodes.append(not_a)
	if not s.player.tree_nodes.has(not_b):
		s.player.tree_nodes.append(not_b)
	s.sync_player()

	var scr: DaoDoScreen = _make_screen(s)
	var c: DaoDoCanvas = scr.canvas()
	assert_false(scr.is_mastery_mode(), "starts in Normal Mode")
	assert_false(c.show_mastery_sigils, "floating sigils disabled")

	# Hovering a node in an unlocked cluster with points remaining shows available hint in Normal Mode
	scr._show_card(not_a, Vector2(400, 300))
	var card_avail: String = scr.card_text()
	assert_true(card_avail.contains("Cluster Mastery available"), "Normal Mode node card hints available Mastery: %s" % card_avail)

	# Stage a Mastery on cluster A and hover its notable in Normal Mode -> shows Staged Mastery + summary
	var dto_a: Dictionary = GameQuery.dao_do_cluster_mastery(s, cid_a, [], {}, scr._loc())
	var opt0: Dictionary = Array(dto_a.get("options", []))[0] as Dictionary
	var opt0_id: String = str(opt0.get("id", ""))
	var opt0_name: String = str(opt0.get("name", ""))
	assert_true(scr.stage_mastery(cid_a, opt0_id), "staged Mastery on cluster A")
	scr._show_card(not_a, Vector2(400, 300))
	var card_staged: String = scr.card_text()
	assert_true(card_staged.contains("Staged Mastery") and card_staged.contains(opt0_name),
		"Normal Mode node card shows staged Mastery name: %s" % card_staged)

	# Commit cluster A Mastery and stage cluster B Mastery, exercise Normal Mode draw with crests & edge auras
	var res: Dictionary = s.tree_mastery_apply({str(cid_a): opt0_id})
	assert_true(bool(res.get("ok", false)), "tree_mastery_apply committed cluster A Mastery")
	scr.show_view(GameQuery.dao_do(s), DaoDoScreen.TAB_DAO_DO, false)
	var opt1: Dictionary = Array(dto_a.get("options", []))[1] as Dictionary
	var opt1_id: String = str(opt1.get("id", ""))
	assert_true(scr.stage_mastery(cid_b, opt1_id), "staged Mastery on cluster B")

	scr._show_card(not_a, Vector2(400, 300))
	var card_active: String = scr.card_text()
	assert_true(card_active.contains("Cluster Mastery: " + opt0_name),
		"Normal Mode node card shows active committed Mastery: %s" % card_active)
	var opt0_sum: String = str(opt0.get("summary", ""))
	if opt0_sum != "":
		assert_true(card_active.contains(opt0_sum), "Normal Mode node card includes committed Mastery summary: %s" % card_active)

	c.centre_on(not_a, 24.0)
	await get_tree().process_frame
	assert_eq(c.drawn_sigils, 0, "Normal Mode renders crests and edge auras with zero floating sigils")
	s.shutdown()
