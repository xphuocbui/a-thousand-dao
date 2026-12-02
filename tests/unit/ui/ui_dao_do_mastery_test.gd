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
	var cids: PackedInt32Array = c1.mastery_sigil_clusters()
	assert_eq(c1.mastery_sigil_count(), 863, "all 863 non-keystone clusters receive a Mastery sigil")
	assert_eq(c2.mastery_sigil_count(), 863, "second canvas builds identical sigil count")

	# Verify 0 sigils on the 43 keystone clusters
	var ks_cids: Array[int] = DaoDoMastery.keystone_clusters(_tree)
	assert_eq(ks_cids.size(), 43, "43 keystone clusters on frozen v5 map")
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
	assert_eq(str(emitted[0][0]), "tree_mastery_apply", "emits tree_mastery_apply for mastery-only plan")
	var picks: Dictionary = Dictionary(emitted[0][1][0])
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
