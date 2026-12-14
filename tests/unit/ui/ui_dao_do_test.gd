extends DaoTestSuite
## DaoDoCanvas and DaoDoScreen (design/ux/dao-do-view.md): the v5 map loads whole, clusters get the viewer's stat
## families, off-screen nodes are skipped, redraws happen only on a change; the plan grows by routes, Apply is refused
## while the plan costs more than the points (rule 3: nothing spent partway), arms a confirm, emits the plan in order;
## leaving with a plan asks first.

static var _gd: GameData
static var _tree: DaoDoTree


static func _data() -> GameData:
	if _gd == null:
		_gd = TestFixtures.game_data()
		_tree = TestFixtures.tree()
	return _gd


func _canvas() -> DaoDoCanvas:
	_data()
	var c: DaoDoCanvas = auto_free(DaoDoCanvas.new())
	c.families = _gd.file("ui_windows").get("dao_do", {}).get("families", {})
	c.size = Vector2(1200, 800)
	add_child(c)
	c.setup(_tree)
	return c


func test_the_whole_v5_map_loads() -> void:
	var c := _canvas()
	assert_eq(c.node_count(), Array(_gd.file("dao_do_map").nodes).size())


func test_clusters_get_the_viewer_s_stat_families() -> void:
	var c := _canvas()
	var fams: Dictionary = {}
	for nd in Array(_gd.file("dao_do_map").nodes):
		var f: String = c.family_of_cluster(int(nd.get("cluster", -1)))
		if f != "":
			fams[f] = true
	for f in ["offence", "defence", "sustain", "cultivation"]:
		assert_true(fams.has(f), "some cluster is %s" % f)


func test_zoomed_in_only_the_nodes_in_view_are_drawn() -> void:
	var c := _canvas()
	c.centre_on(int(_tree.starts.values()[0]), 20.0)
	c.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(c.drawn_nodes > 0 and c.drawn_nodes < c.node_count() / 4, "%d of %d drawn" % [c.drawn_nodes, c.node_count()])


func test_it_redraws_only_on_a_change() -> void:
	var c := _canvas()
	await get_tree().process_frame
	await get_tree().process_frame
	var before: int = c.draws
	for i in 5:
		await get_tree().process_frame
	assert_eq(c.draws, before, "no change, no redraw")
	c.pan(Vector2(10, 0))
	await get_tree().process_frame
	assert_eq(c.draws, before + 1, "a pan redraws once")


func _screen(points: int) -> DaoDoScreen:
	_data()
	var s: DaoDoScreen = auto_free(DaoDoScreen.new())
	s.tree = _tree
	s.cfg = _gd.file("ui_windows").get("dao_do", {})
	# a fake reader: every node is plannable by a two-node route [id - 1, id]
	s.node_reader = func(id: int, pending: Array) -> Dictionary:
		return {"id": id, "name": "N%d" % id, "kind": "notable", "area": "el:kim", "lines": "+1 attack", "open": false,
			"planned": pending.has(id), "route": [id - 1, id], "cost": 2, "gains": {}, "purity_now": {}, "route_lines": [],
			"stats": ["+4% attack", "+10% fire resistance"], "scale": 1.0, "cap": 0, "effect": "", "closes": "",
			"ok": not pending.has(id), "reason": ""}
	add_child(s)
	s.show_view({"open": [1], "points": points, "start": 1, "starts": [], "frontier": [2], "next_points": "", "gate_open": false}, "x", false)
	return s


func test_planning_adds_the_route_and_reset_clears_it() -> void:
	var s := _screen(5)
	s._on_click(11)
	s._on_click(21)
	assert_eq(s.plan(), [10, 11, 20, 21])
	s.reset_plan()
	assert_eq(s.plan(), [])


func test_apply_is_refused_while_the_plan_costs_more_than_the_points() -> void:
	var s := _screen(3)
	s._on_click(11)
	s._on_click(21)
	assert_true(s._apply.disabled, "4 marks, 3 points")
	assert_true(s._apply.accessibility_name.contains("nothing is spent partway"))


func test_apply_arms_a_confirm_and_emits_the_plan_in_order() -> void:
	var s := _screen(5)
	var got: Array = []
	s.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	s._plan_route(11)
	s._apply.pressed.emit()
	assert_eq(got, [], "armed first")
	(s.find_child("ConfirmApply", true, false) as Button).pressed.emit()
	assert_eq(got, [["allocate_dao_do_plan", [[10, 11], {}]]])


func test_leaving_with_a_plan_asks_first() -> void:
	var s := _screen(5)
	assert_false(s.ask_leave(), "no plan: no question")
	s._plan_route(11)
	assert_true(s.ask_leave(), "a plan: keep, discard or stay")
	var went: Array = []
	s.leave_decided.connect(func(go: bool): went.append(go))
	(s.find_child("Leave_discard", true, false) as Button).pressed.emit()
	assert_eq(went, [true])
	assert_eq(s.plan(), [], "discarded")


func test_hovering_a_mark_shows_its_stats_one_per_line() -> void:
	var s := _screen(5)
	s._show_card(11, Vector2(100, 100))
	var t: String = s.card_text()
	assert_true(t.contains("N11") and t.contains("+4% attack") and t.contains("+10% fire resistance"), t)
	assert_true(t.contains("Click to plan: 2 points"), "what reaching it costs")


func test_clicking_a_planned_mark_takes_it_and_the_rest_back_out() -> void:
	var s := _screen(5)
	s._on_click(11)
	s._on_click(21)
	assert_eq(s.plan(), [10, 11, 20, 21])
	s._on_click(20)
	assert_eq(s.plan(), [10, 11], "20 and everything after it")


func test_the_icon_sheet_covers_every_node() -> void:
	var c := _canvas()
	assert_eq(c.load_icons("res://assets/icons/dao_do/game/icons.json"), c.node_count(), "an icon for every node")


func test_the_bar_is_grouped_and_the_minimap_moves_the_view() -> void:
	var s := _screen(5)
	for g in ["points", "search", "plan", "view"]:
		assert_true(s.find_child("Group_" + g, true, false) != null, "the %s group" % g)
	assert_true(s._apply.get_parent().get_parent().name == "Group_plan", "Apply sits in the Plan group")
	var m: DaoDoMinimap = s.find_child("Minimap", true, false) as DaoDoMinimap
	assert_true(m != null, "the minimap in the corner")
	m.size = Vector2(200, 200)
	var c: DaoDoCanvas = s.canvas()
	var target: Vector2 = m.world_at(Vector2(30, 170))
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = Vector2(30, 170)
	m._gui_input(ev)
	assert_true(c.view_world_rect().get_center().distance_to(target) < 0.01, "a click centres the view there")


func test_the_canvas_takes_the_body_s_place_under_the_bar() -> void:
	var s := _screen(5)
	var holder: Node = s.find_child("CanvasHolder", true, false)
	assert_true(holder.get_index() > s.header.get_index(), "the tree sits under the bar, not above it")
	assert_false(s.body_area().visible, "the empty body area is hidden, so the tree gets the height")


func test_search_placeholder_is_concise_and_land_names_are_humanized() -> void:
	var s := _screen(5)
	assert_eq(s._search.placeholder_text, "Search (Ctrl+F)", "search placeholder never truncates")
	assert_eq(DaoDoScreen.area_label("el:kim"), "Metal Land (Kim)")
	assert_eq(DaoDoScreen.area_label("el:hoa"), "Fire Land (Hỏa)")
	assert_eq(DaoDoScreen.area_label("var:loi"), "Thunder Land (Lôi)")
	assert_eq(DaoDoScreen.area_label("border:kim:thuy"), "Border of Metal (Kim) & Water (Thủy)")
	assert_eq(DaoDoScreen.area_label("chaos"), "Chaos Land")
	s._show_card(11, Vector2(100, 100))
	var t: String = s.card_text()
	assert_true(t.contains("Metal Land (Kim)"), "hover tooltip humanizes el:kim: %s" % t)
	assert_false(t.contains("the kim land"), "no raw key 'the kim land' in tooltip")


func test_full_screen_host_clears_map_bleed_margins_and_abode_humanizes_clamps() -> void:
	var host: FullScreenHost = auto_free(FullScreenHost.new())
	host.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.offset_top = 92.0
	host.offset_left = 16.0
	host.offset_right = -16.0
	host.offset_bottom = -16.0
	add_child(host)
	host.register(AbodeScreen.new())
	host.open_view("abode", AbodeScreen.sample_view())
	assert_eq(host.offset_left, 0.0, "no left sea bleed")
	assert_eq(host.offset_right, 0.0, "no right sea bleed")
	assert_eq(host.offset_bottom, 0.0, "no bottom sea bleed")
	assert_eq(host.offset_top, FullScreenHost.TOP_BAR_BOTTOM, "flush under Z1 top bar")
	var parsed: Dictionary = AbodeScreen.format_clamp_line("Layer 1 upkept density +0.85 clamped at 0.75 (Formula B)")
	assert_eq(parsed.ref, "Formula B")
	assert_true(str(parsed.text).contains("Home array density") and str(parsed.text).contains("clamped at 0.75"))
	assert_false(str(parsed.text).contains("Layer 1 upkept"))
	for lbl in host.find_children("*", "Label", true, false):
		assert_false((lbl as Label).text.contains("⚠"), "no raw OS warning emoji in Abode")


func test_hover_card_uses_rosewood_palette_toolbar_is_aligned_and_unallocated_rims_brightened() -> void:
	var s := _screen(5)
	s.node_reader = func(id: int, pending: Array) -> Dictionary:
		return {"id": id, "name": "Small mark", "kind": "small", "area": "el:kim", "open": false,
			"planned": pending.has(id), "route": [id - 1, id], "cost": 1, "gains": {}, "purity_now": {},
			"stats": ["+0.46 Căn cốt"], "scale": 1.16, "cap": 0, "effect": "", "closes": "", "ok": true, "reason": ""}
	s._show_card(11, Vector2(100, 100))
	var saw_stat := false
	var saw_affinity := false
	var saw_hint := false
	for lbl in s._card_box.find_children("*", "Label", true, false):
		var l := lbl as Label
		var col: Color = l.get_theme_color(&"font_color")
		assert_false(col.b > col.r + 0.15, "no cornflower blue in DaoDo hover card: %s (%s)" % [l.text, col.to_html()])
		if l.text.contains("+0.46"):
			assert_eq(col, DaoDoScreen.STAT_COLOUR, "stat bonus uses warm antique gold #E8C678")
			saw_stat = true
		elif l.text.contains("purity"):
			assert_eq(col, DaoDoScreen.AFFINITY_COLOUR, "element affinity uses muted jade #7EC8A4")
			saw_affinity = true
		elif l.text.contains("Click to plan"):
			assert_eq(col, DaoDoScreen.HINT_COLOUR, "action hint uses warm parchment/brass #D7C29E")
			saw_hint = true
	assert_true(saw_stat and saw_affinity and saw_hint, "all hover card semantic lines verified")
	assert_true(s.header.find_child("ToolbarStrip", true, false) != null, "toolbar sits in a balanced carved header strip")
	for g in ["points", "search", "plan", "view"]:
		var grp: Control = s.header.find_child("Group_" + g, true, false) as Control
		assert_true(grp != null and grp.custom_minimum_size.y >= 40.0, "Group_%s has consistent vertical sizing" % g)
	assert_true(float(DaoDoCanvas.DIM["rest"]) >= 0.65 and float(DaoDoCanvas.DIM["rest"]) < float(DaoDoCanvas.DIM["frontier"]),
		"unallocated outer nodes are gently brightened while staying dimmer than frontier")


func test_toolbar_alignment_and_active_start_brass_accent() -> void:
	var s := _screen(5)
	s.show_view({"open": [1], "points": 2, "start": 1, "can_change_start": true,
		"starts": [
			{"key": "earth", "name": "Earth start", "current": false},
			{"key": "metal", "name": "Metal start", "current": true},
			{"key": "water", "name": "Water start", "current": false},
		],
		"frontier": [2], "next_points": "", "gate_open": false}, "x", false)
	var expected_h: float = DaoDoScreen.TOOLBAR_CONTROL_H
	assert_eq(s._search.custom_minimum_size.y, expected_h, "Search matches toolbar control height")
	assert_eq(s._apply.custom_minimum_size.y, expected_h, "Apply matches toolbar control height")
	assert_eq(s._reset.custom_minimum_size.y, expected_h, "Reset matches toolbar control height")
	for g in ["points", "search", "plan", "view"]:
		var grp: PanelContainer = s.header.find_child("Group_" + g, true, false) as PanelContainer
		assert_eq(grp.custom_minimum_size.y, DaoDoScreen.TOOLBAR_GROUP_H, "Group_%s shares unified height" % g)
		var inner: HBoxContainer = grp.get_child(0) as HBoxContainer
		assert_eq(inner.get_theme_constant("separation"), DaoDoScreen.TOOLBAR_GAP, "Group_%s shares unified inner gap" % g)
	var view_grp: Control = s.header.find_child("Group_view", true, false) as Control
	var view_btns: Array = view_grp.find_children("*", "Button", true, false)
	assert_eq(view_btns.size(), 4, "zoom and view buttons present")
	for b in view_btns:
		assert_eq((b as Button).custom_minimum_size.y, expected_h, "view button %s matches toolbar height" % (b as Button).text)
	var start_row: HBoxContainer = s.header.find_child("StartRow", true, false) as HBoxContainer
	assert_true(start_row != null and start_row.get_theme_constant("separation") == DaoDoScreen.TOOLBAR_GAP, "StartRow uses unified gap")
	var active_btn: Button = s.header.find_child("Start_metal", true, false) as Button
	var other_btn: Button = s.header.find_child("Start_earth", true, false) as Button
	assert_true(active_btn != null and active_btn.disabled and active_btn.text.contains("✓"), "active start button is marked and non-clickable")
	assert_eq(active_btn.custom_minimum_size.y, expected_h, "active start matches toolbar height")
	assert_true(other_btn != null and not other_btn.disabled and other_btn.custom_minimum_size.y == expected_h, "other start option is enabled and aligned")
	var active_sb: StyleBoxFlat = active_btn.get_theme_stylebox(&"disabled") as StyleBoxFlat
	assert_true(active_sb != null and active_sb.border_color == Illustrated.BRASS and active_sb.border_width_left == 2,
		"active start button carries crisp 2px antique-brass border accent")
	assert_eq(active_btn.get_theme_color(&"font_disabled_color"), Illustrated.BONE, "active start text keeps full bone contrast")
	var reset_sb: StyleBoxFlat = s._reset.get_theme_stylebox(&"disabled") as StyleBoxFlat
	assert_true(reset_sb != null and reset_sb.border_color == Illustrated.BRASS_DIM and reset_sb.border_width_left == 1,
		"regular disabled button keeps dimmed 1px plaque distinct from active start")


func test_singular_and_plural_points_formatting_in_toolbar_and_hover_card() -> void:
	assert_eq(DaoDoScreen.points_text(0), "0 points")
	assert_eq(DaoDoScreen.points_text(1), "1 point")
	assert_eq(DaoDoScreen.points_text(2), "2 points")
	var s1 := _screen(1)
	assert_true(s1._counters.text.contains("1 point unspent"), "toolbar uses singular '1 point unspent': %s" % s1._counters.text)
	assert_false(s1._counters.text.contains("1 points") or s1._counters.text.contains("point(s)"))
	s1.node_reader = func(id: int, pending: Array) -> Dictionary:
		return {"id": id, "name": "N%d" % id, "kind": "small", "area": "el:kim", "open": false,
			"planned": pending.has(id), "route": [id], "cost": 1, "gains": {}, "purity_now": {},
			"stats": ["+0.46 Căn cốt"], "scale": 1.0, "cap": 0, "effect": "", "closes": "", "ok": not pending.has(id), "reason": ""}
	s1._show_card(11, Vector2(100, 100))
	var t_single: String = s1.card_text()
	assert_true(t_single.contains("Click to plan: 1 point"), "hover card uses singular '1 point': %s" % t_single)
	assert_false(t_single.contains("point(s)"), "hover card never uses 'point(s)': %s" % t_single)
	s1._on_click(11)
	s1._show_card(12, Vector2(100, 100))
	var t_after: String = s1.card_text()
	assert_true(t_after.contains("Click to plan: 1 point after the plan"), "hover card after plan uses singular: %s" % t_after)
	assert_false(t_after.contains("point(s)"), "no 'point(s)' after plan: %s" % t_after)
	var s2 := _screen(2)
	assert_true(s2._counters.text.contains("2 points unspent"), "toolbar uses plural '2 points unspent': %s" % s2._counters.text)
	s2._show_card(11, Vector2(100, 100))
	var t_plural: String = s2.card_text()
	assert_true(t_plural.contains("Click to plan: 2 points"), "hover card uses plural '2 points': %s" % t_plural)
	assert_false(t_plural.contains("point(s)"))


static func _find_child_node(root: Node, node_name: String) -> Node:
	return root.find_child(node_name, true, false)


static func _all_label_and_rtxt(root: Node) -> String:
	var out := PackedStringArray()
	if root is Label and (root as Label).text != "":
		out.append((root as Label).text)
	elif root is RichTextLabel and (root as RichTextLabel).get_parsed_text() != "":
		out.append((root as RichTextLabel).get_parsed_text())
	for l in root.find_children("*", "Label", true, false):
		var t: String = (l as Label).text
		if t != "":
			out.append(t)
	for r in root.find_children("*", "RichTextLabel", true, false):
		var rt: String = (r as RichTextLabel).get_parsed_text()
		if rt != "":
			out.append(rt)
	return "\n".join(out)


static func _assert_no_builtin_tooltips(suite: DaoTestSuite, root: Node, label: String) -> void:
	var stack: Array = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Control:
			suite.assert_eq(
				(cur as Control).tooltip_text,
				"",
				"%s: %s must have empty tooltip_text (use TooltipLayer)" % [label, cur.name]
			)
		for ch in cur.get_children():
			stack.append(ch)


static func _find_tree_chain(t: DaoDoTree) -> Array[int]:
	var start_id: int = int(t.starts.values()[0])
	for raw_mid in t.neighbors(start_id):
		var mid_id: int = int(raw_mid)
		if mid_id == start_id:
			continue
		for raw_leaf in t.neighbors(mid_id):
			var leaf_id: int = int(raw_leaf)
			if leaf_id == start_id or leaf_id == mid_id:
				continue
			if not t.neighbors(start_id).has(leaf_id):
				return [start_id, mid_id, leaf_id]
	return []


func _make_search_dao_do_screen(l: Loc, vp_size: Vector2 = Vector2(1280, 720)) -> DaoDoScreen:
	var gd: GameData = _data()
	var s: DaoDoScreen = auto_free(DaoDoScreen.new())
	s.loc = l
	s.tree = _tree
	s.cfg = gd.file("ui_windows").get("dao_do", {})
	s.size = vp_size
	s.custom_minimum_size = vp_size
	s.node_reader = func(id: int, pending: Array) -> Dictionary:
		var nd: Dictionary = _tree.node(id)
		return {
			"id": id,
			"name": str(nd.get("name", "Mark #%d" % id)),
			"kind": str(nd.get("kind", "small")),
			"area": str(nd.get("area", "el:hoa")),
			"lines": "+4% attack",
			"open": false,
			"planned": pending.has(id),
			"route": [id],
			"cost": 1,
			"gains": {},
			"purity_now": {},
			"route_lines": [],
			"stats": ["+4% attack"],
			"scale": 1.0,
			"cap": int(nd.get("cap", 0)),
			"cap_name": "",
			"cap_desc": "",
			"effect": str(nd.get("effect", "")),
			"effect_rule": "",
			"closes": str(nd.get("closes", "")),
			"ok": true,
			"reason": "",
		}
	s.mastery_reader = func(cid: int, _pn: Array, _pm: Dictionary) -> Dictionary:
		var gid: String = DaoDoMastery.cluster_group(_tree, cid)
		if gid == "":
			return {}
		var gdef: Dictionary = DaoDoMastery.group(gd, gid)
		var opts_out: Array = []
		for raw_o in DaoDoMastery.group_options(gd, gid):
			if raw_o is Dictionary:
				var od: Dictionary = raw_o as Dictionary
				var oid: String = str(od.get("id", ""))
				var oname: String = l.resolve_optional_data("dao_do_masteries", oid, "name")
				if oname == "":
					oname = str(od.get("name", oid))
				var osum: String = l.resolve_optional_data("dao_do_masteries", oid, "desc")
				if osum == "":
					osum = str(od.get("summary", ""))
				opts_out.append({"id": oid, "name": oname, "summary": osum, "mod_lines": []})
		var gname: String = l.resolve_optional_data("dao_do_masteries", "group:" + gid, "name")
		if gname == "":
			gname = str(gdef.get("name", gid))
		return {
			"valid": true,
			"cluster_id": cid,
			"group_id": gid,
			"group_name": gname,
			"budget": 2,
			"remaining_after_plan": 2,
			"unlocked": true,
			"chosen_mastery_id": "",
			"planned_mastery_id": "",
			"options": opts_out,
		}
	add_child(s)
	s.show_view(
		{
			"open": [int(_tree.starts.values()[0])],
			"points": 10,
			"start": int(_tree.starts.values()[0]),
			"starts": [],
			"frontier": [],
			"next_points": "",
			"gate_open": false,
			"mastery_budget": 2,
			"mastery_remaining": 2,
			"unlocked_mastery_clusters": [],
			"masteries": {},
		},
		DaoDoScreen.TAB_DAO_DO,
		false
	)
	return s


func _make_respec_dao_do_screen(l: Loc, open_ids: Array, start_id: int, extra_view: Dictionary = {}) -> DaoDoScreen:
	var gd: GameData = _data()
	var s: DaoDoScreen = auto_free(DaoDoScreen.new())
	s.loc = l
	s.tree = _tree
	s.cfg = gd.file("ui_windows").get("dao_do", {})
	s.size = Vector2(1280, 720)
	s.custom_minimum_size = Vector2(1280, 720)
	s.node_reader = func(id: int, pending: Array) -> Dictionary:
		var nd: Dictionary = _tree.node(id)
		var is_open: bool = open_ids.has(id)
		return {
			"id": id,
			"name": str(nd.get("name", "Mark #%d" % id)),
			"kind": str(nd.get("kind", "small")),
			"area": str(nd.get("area", "el:hoa")),
			"lines": "+4% attack",
			"open": is_open,
			"planned": pending.has(id),
			"route": [] if is_open else [id],
			"cost": 0 if is_open else 1,
			"gains": {},
			"purity_now": {},
			"route_lines": [],
			"stats": ["+4% attack"],
			"scale": 1.0,
			"cap": int(nd.get("cap", 0)),
			"cap_name": "",
			"cap_desc": "",
			"effect": str(nd.get("effect", "")),
			"effect_rule": "",
			"closes": str(nd.get("closes", "")),
			"ok": not is_open,
			"reason": "already open" if is_open else "",
		}
	add_child(s)
	var v: Dictionary = {
		"open": open_ids.duplicate(),
		"points": 5,
		"start": start_id,
		"starts": [],
		"frontier": [],
		"next_points": "",
		"gate_open": false,
		"realm": 1,
		"mastery_budget": 1,
		"mastery_remaining": 1,
		"unlocked_mastery_clusters": [],
		"masteries": {},
	}
	for k in extra_view:
		v[k] = extra_view[k]
	s.show_view(v, DaoDoScreen.TAB_DAO_DO, false)
	return s


func test_dao_do_localized_search_en_vi_caps_masteries_and_locale_invalidation() -> void:
	var l: Loc = TestFixtures.test_loc("en", _data())
	var scr: DaoDoScreen = _make_search_dao_do_screen(l)
	await get_tree().process_frame

	# EN stat terms that previously returned 0 matches
	scr._on_search("health")
	assert_true(scr.search_matches().size() > 0, "EN 'health' matches vitality/health nodes")

	scr._on_search("qi")
	assert_true(scr.search_matches().size() > 0, "EN 'qi' matches linh_luc / qi nodes")

	scr._on_search("pill toxicity")
	assert_true(scr.search_matches().size() > 0, "EN 'pill toxicity' matches dan_doc nodes")

	# Capability name/desc search
	scr._on_search("Twin Arms")
	var cap_hits: Array = scr.search_matches()
	assert_true(cap_hits.size() > 0, "EN capability search matches 'Twin Arms in Harmony'")
	var found_cap_node: bool = false
	for nid in cap_hits:
		if int(_tree.node(int(nid)).get("cap", 0)) > 0:
			found_cap_node = true
			break
	assert_true(found_cap_node, "capability search hit includes an actual capability node")

	# Cluster Mastery group & option search
	scr._on_search("Kindling Surge")
	var mastery_hits: Array = scr.search_matches()
	assert_true(mastery_hits.size() > 0, "EN Cluster Mastery option search matches 'Kindling Surge'")

	# Locale switch invalidates search cache automatically (even without calling refresh_locale manually)
	var before_loc: String = scr._names_locale
	assert_eq(before_loc, "en", "search index built for EN")
	l.set_locale("vi")
	scr._on_search("bạo kích")
	assert_eq(scr._names_locale, "vi", "search cache invalidated and rebuilt automatically for VI")
	assert_true(scr.search_matches().size() > 0, "VI 'bạo kích' matches crit nodes")

	scr._on_search("phòng thủ")
	assert_true(scr.search_matches().size() > 0, "VI 'phòng thủ' matches defense nodes")

	scr._on_search("khí huyết")
	assert_true(scr.search_matches().size() > 0, "VI 'khí huyết' matches vitality nodes")

	# Explicit refresh_locale back to EN also clears and re-runs active search
	l.set_locale("en")
	scr._search.text = "Vitality"
	scr.refresh_locale()
	assert_eq(scr._names_locale, "en", "refresh_locale rebuilds cache for EN")
	assert_true(scr.search_matches().size() > 0, "EN 'Vitality' matches after refresh_locale")


func test_dao_do_search_prev_next_shift_enter_and_filter_chips() -> void:
	var l: Loc = TestFixtures.shared_loc("en", _data())
	var scr: DaoDoScreen = _make_search_dao_do_screen(l)
	await get_tree().process_frame

	var prev_btn: Button = scr.find_child("SearchPrevBtn", true, false) as Button
	var next_btn: Button = scr.find_child("SearchNextBtn", true, false) as Button
	assert_true(prev_btn != null and next_btn != null, "< Prev and Next > buttons exist in search bar")
	assert_true(prev_btn.disabled and next_btn.disabled, "nav buttons disabled when no search/filter active")

	# Filter-only browse: Keystone chip with empty search box
	scr.set_search_filter(DaoDoScreen.SEARCH_FILTER_KEYSTONE)
	var ks_matches: Array = scr.search_matches()
	assert_true(ks_matches.size() > 10, "Keystone filter chip finds keystones with empty query")
	for nid in ks_matches:
		assert_eq(str(_tree.node(int(nid)).get("kind", "")), "keystone", "Keystone filter restricts strictly to keystones")
	assert_false(prev_btn.disabled or next_btn.disabled, "nav buttons enabled when matches exist")

	# Capability filter chip
	scr.set_search_filter(DaoDoScreen.SEARCH_FILTER_CAPABILITY)
	var cap_matches: Array = scr.search_matches()
	assert_true(cap_matches.size() > 0, "Cap filter chip finds capability nodes")
	for nid in cap_matches:
		assert_true(int(_tree.node(int(nid)).get("cap", 0)) > 0, "Cap filter restricts strictly to capability nodes")

	# Mastery filter chip
	scr.set_search_filter(DaoDoScreen.SEARCH_FILTER_MASTERY)
	var mast_matches: Array = scr.search_matches()
	assert_true(mast_matches.size() > 0, "Mastery filter chip finds mastery cluster notables")

	# Next > / < Prev / Shift+Enter wrap-around cycling
	var n0: int = scr.next_match()
	assert_eq(scr.current_match_index(), 0, "first next_match lands on index 0")
	assert_eq(n0, int(mast_matches[0]))
	var n1: int = scr.next_match()
	assert_eq(scr.current_match_index(), 1, "second next_match lands on index 1")
	assert_eq(n1, int(mast_matches[1]))
	var back0: int = scr.prev_match()
	assert_eq(scr.current_match_index(), 0, "prev_match steps back to index 0")
	assert_eq(back0, int(mast_matches[0]))

	# Shift+Enter on search LineEdit wraps from index 0 back to last match
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_ENTER
	ev.pressed = true
	ev.shift_pressed = true
	scr._on_search_gui_input(ev)
	assert_eq(scr.current_match_index(), mast_matches.size() - 1, "Shift+Enter cycles backward with wrap-around")


func test_dao_do_hover_card_resets_height_and_clamps_inside_viewport() -> void:
	var l: Loc = TestFixtures.shared_loc("en", _data())
	var scr: DaoDoScreen = _make_search_dao_do_screen(l, Vector2(1280, 720))
	var tall_id: int = 999901
	var short_id: int = 999902
	scr.node_reader = func(id: int, _pending: Array) -> Dictionary:
		if id == tall_id:
			var long_stats: Array = []
			for i in 14:
				long_stats.append("+%d%% Fire Spiritual Power & Elemental Mastery Resonance Line %d" % [i + 5, i])
			return {
				"id": tall_id,
				"name": "Blazing Heaven Sovereign Keystone",
				"kind": "keystone",
				"area": "el:hoa",
				"open": false,
				"planned": false,
				"route": [1, 2, 3, 4],
				"cost": 4,
				"gains": {},
				"purity_now": {},
				"stats": long_stats,
				"scale": 1.25,
				"cap": 1,
				"cap_name": "Twin Arms in Harmony",
				"cap_desc": "Two magic treasures of the same kind work as a pair and amplify every flame strike across all realms.",
				"effect": "Sun That Never Sets",
				"effect_rule": "While your solar furnace burns, every strike ignites the heavens and extends burn stacks across the arena for many seasons.",
				"closes": "Cannot conceal breath while radiating solar majesty.",
				"route_net_stats": ["+20% Attack", "+15% Vitality", "+12% Fire Resist", "+8% Crit", "+6% Speed"],
				"ok": true,
				"reason": "",
			}
		return {
			"id": short_id,
			"name": "Đạo văn",
			"kind": "small",
			"area": "el:hoa",
			"open": false,
			"planned": false,
			"route": [short_id],
			"cost": 1,
			"gains": {},
			"purity_now": {},
			"stats": ["+4% Fire attack"],
			"scale": 1.0,
			"cap": 0,
			"effect": "",
			"closes": "",
			"ok": true,
			"reason": "",
		}
	await get_tree().process_frame
	await get_tree().process_frame

	# 1. Hover tall Keystone near bottom-right corner
	scr._show_card(tall_id, Vector2(1220, 680))
	await get_tree().process_frame
	await get_tree().process_frame
	var area: Vector2 = scr._floating_area()
	var tall_r: Rect2 = scr.hover_card_rect()
	assert_true(tall_r.position.x >= DaoDoScreen.CARD_MARGIN - 0.5, "tall card x >= margin")
	assert_true(tall_r.position.y >= DaoDoScreen.CARD_MARGIN - 0.5, "tall card y >= margin")
	assert_true(tall_r.end.x <= area.x - DaoDoScreen.CARD_MARGIN + 0.5, "tall card stays inside right bound")
	assert_true(tall_r.end.y <= area.y - DaoDoScreen.CARD_MARGIN + 0.5, "tall card never clips past bottom bound")
	assert_true(tall_r.size.y <= area.y - DaoDoScreen.CARD_MARGIN * 2.0 + 0.5, "tall card height bounded to viewport")

	# 2. Hover short small mark: vertical size must reset cleanly downward (no ~450px leftover void!)
	scr._show_card(short_id, Vector2(600, 300))
	await get_tree().process_frame
	await get_tree().process_frame
	var short_r: Rect2 = scr.hover_card_rect()
	assert_true(
		short_r.size.y < tall_r.size.y - 80.0,
		"short hover card resets vertical height cleanly (short=%.1f vs tall=%.1f)" % [short_r.size.y, tall_r.size.y]
	)
	assert_true(short_r.end.y <= area.y - DaoDoScreen.CARD_MARGIN + 0.5, "short card stays inside bottom bound")


func test_way_glimpse_modal_rosewood_restyle_and_reroll_signal() -> void:
	var gd: GameData = _data()
	var l: Loc = TestFixtures.shared_loc("en", gd)
	var modal: WayGlimpseModal = auto_free(WayGlimpseModal.new())
	modal.loc = l
	add_child(modal)

	var view0: Dictionary = WayGlimpseModal.sample_view(gd, ["kiem", "hoa", "thoi"])
	modal.open_modal(view0)
	await get_tree().process_frame

	# Rosewood craft: header emblem, badge icon, filigree rules, card emblems & watermarks
	var hdr_ic: TextureRect = modal.find_child("GlimpseHeaderEmblem", true, false) as TextureRect
	var badge_ic: TextureRect = modal.find_child("GlimpseBadgeIcon", true, false) as TextureRect
	assert_true(hdr_ic != null and hdr_ic.texture != null, "header renders painted Dao emblem")
	assert_true(badge_ic != null and badge_ic.texture != null, "header badge renders painted mark icon")
	assert_true(modal.find_child("GlimpseTopFiligree", true, false) != null, "top brass filigree divider present")
	assert_true(modal.find_child("GlimpseBottomFiligree", true, false) != null, "bottom brass filigree divider present")

	var card0: Control = modal.card_control("hoa")
	assert_true(card0 != null, "Fire Way card created")
	var card_emblem: TextureRect = card0.find_child("CardEmblemIcon", true, false) as TextureRect
	assert_true(card_emblem != null and card_emblem.texture != null, "Way card renders painted element/Dao emblem")
	assert_true(card0.find_child("CardOrnaments", true, false) != null, "Way card renders Bagua/corner ornaments")

	# Zero built-in tooltip_text on modal controls (ADR-0005)
	for ctl in modal.find_children("*", "Control", true, false):
		assert_eq((ctl as Control).tooltip_text, "", "zero built-in tooltip_text on %s" % ctl.name)

	# Reroll Glimpse button & signal contract
	var reroll_btn: Button = modal.reroll_button()
	assert_true(reroll_btn != null and reroll_btn.visible and not reroll_btn.disabled, "Reroll button visible & enabled when rerolls_used == 0")
	assert_eq(modal.rerolls_remaining(), 1, "1 reroll remaining initially")
	var reroll_hits: Array[int] = [0]
	modal.reroll_requested.connect(func(): reroll_hits[0] += 1)
	reroll_btn.pressed.emit()
	assert_eq(reroll_hits[0], 1, "clicking Reroll emits reroll_requested once")

	# After reroll commit: refresh_view with rerolls_used == 1 disables/hides reroll button
	var view1: Dictionary = WayGlimpseModal.sample_view(gd, ["moc", "thuy", "tho"])
	view1["rerolls_used"] = 1
	modal.refresh_view(view1)
	await get_tree().process_frame
	assert_eq(modal.rerolls_remaining(), 0, "0 rerolls remaining after rerolls_used == 1")
	assert_true(reroll_btn.disabled and not reroll_btn.visible, "Reroll button disabled/hidden once spent")
	reroll_btn.pressed.emit()
	assert_eq(reroll_hits[0], 1, "spent Reroll button does not emit reroll_requested again")


func test_formation_board_rosewood_plain_row_and_cb_polarity_indicators() -> void:
	var l: Loc = TestFixtures.shared_loc("en", _data())
	var fb: FormationBoard = auto_free(FormationBoard.new())
	fb.loc = l
	fb.size = Vector2(360, 180)
	add_child(fb)

	# Warm Rosewood lacquer instead of flat #140E0B void
	assert_true(FormationBoard.BOARD != Color("#140E0B"), "FormationBoard upgraded from flat #140E0B void")

	# Plain Row compacts excessive empty height and identifies as plain row
	fb.custom_minimum_size = Vector2(0, 148)
	fb.show_view({
		"plain": true,
		"name": "Plain Row",
		"nodes": [
			{"n": 1, "polarity": "", "words": "Plain", "pos": [0, 0], "open": true, "unlock": 1, "art": "", "art_name": "", "icon": ""},
			{"n": 2, "polarity": "", "words": "Plain", "pos": [1, 0], "open": true, "unlock": 1, "art": "", "art_name": "", "icon": ""},
		],
		"links": [],
		"figure": [],
	})
	assert_true(fb.is_plain_row(), "plain view detected as Plain Row")
	assert_true(fb.custom_minimum_size.y <= 108.0, "Plain Row compacts vertical height (got %.1f)" % fb.custom_minimum_size.y)

	# Distinct non-colour geometric shapes for +, -, ?
	assert_eq(FormationBoard.polarity_shape("+"), "diamond", "Benefit polarity uses distinct diamond shape")
	assert_eq(FormationBoard.polarity_shape("-"), "square", "Drawback polarity uses distinct square shape")
	assert_eq(FormationBoard.polarity_shape("?"), "circle", "Condition polarity uses distinct circle shape")

	# Standard vs colourblind Okabe-Ito polarity palette
	fb.set_colourblind(false)
	var std_plus: Dictionary = fb.polarity_badge_info("+")
	var std_minus: Dictionary = fb.polarity_badge_info("-")
	assert_eq(std_plus["color"], FormationBoard.POL["+"], "standard + uses green POL")
	assert_eq(std_minus["color"], FormationBoard.POL["-"], "standard - uses red POL")

	fb.set_colourblind(true)
	var cb_plus: Dictionary = fb.polarity_badge_info("+")
	var cb_minus: Dictionary = fb.polarity_badge_info("-")
	var cb_cond: Dictionary = fb.polarity_badge_info("?")
	assert_true(bool(cb_plus["colourblind"]), "CB flag active on polarity badge info")
	assert_eq(cb_plus["color"], FormationBoard.POL_CB["+"], "CB + uses Okabe-Ito sky-blue")
	assert_eq(cb_minus["color"], FormationBoard.POL_CB["-"], "CB - uses Okabe-Ito vermilion")
	assert_eq(cb_cond["color"], FormationBoard.POL_CB["?"], "CB ? uses Okabe-Ito rose-purple")
	assert_true(cb_plus["color"] != std_plus["color"], "CB + differs from standard green")
	assert_true(cb_minus["color"] != std_minus["color"], "CB - differs from standard red")
	assert_true(cb_plus["shape"] != cb_minus["shape"], "+ and - use distinct non-colour shapes")


func test_dao_do_screen_leaf_respec_non_leaf_hint_and_zero_never_refunded() -> void:
	_data()
	var l: Loc = TestFixtures.shared_loc("en", _gd)
	HudReadouts.set_active_loc(l)
	var chain: Array[int] = _find_tree_chain(_tree)
	assert_eq(chain.size(), 3, "v5 DaoDoTree yields a 3-node chain start -> mid -> leaf")
	var start_id: int = chain[0]
	var mid_id: int = chain[1]
	var leaf_id: int = chain[2]

	var scr: DaoDoScreen = _make_respec_dao_do_screen(l, [start_id, mid_id, leaf_id], start_id, {"respec_pills": 2})
	var got: Array = []
	scr.action_requested.connect(func(action: String, args: Array): got.append([action, args]))

	# 1. Outer leaf node is eligible for refund -> RefundNodeBtn visible & emits tree_unallocate
	var leaf_chk: Dictionary = scr.can_unallocate_node(leaf_id)
	assert_true(bool(leaf_chk.get("ok", false)), "outer leaf passes BFS connectivity check")
	assert_eq(int(leaf_chk.get("cost_lt", 0)), 120, "realm 1 respec cost matches DaoDoTree.RESPEC_COST_LT_BY_REALM[1]")

	scr.select_node(leaf_id)
	var refund_btn: Button = _find_child_node(scr, "RefundNodeBtn") as Button
	assert_true(refund_btn != null and refund_btn.visible and not refund_btn.disabled, "RefundNodeBtn visible & enabled on allocated leaf")
	assert_eq(refund_btn.text, l.t("ui.dao_do.unallocate_node"), "RefundNodeBtn uses ui.dao_do.unallocate_node key")
	assert_true(_find_child_node(scr, "RefundNotLeafHint") == null, "leaf node does not display non-leaf warning")

	# 720p viewport clamp check on pinned card
	await get_tree().process_frame
	var card_r: Rect2 = scr.hover_card_rect()
	assert_true(card_r.position.x >= DaoDoScreen.CARD_MARGIN - 1.0, "pinned card stays within left margin at 720p")
	assert_true(card_r.position.y >= DaoDoScreen.CARD_MARGIN - 1.0, "pinned card stays within top margin at 720p")
	assert_true(card_r.end.x <= 1280.0, "pinned card stays within 720p width")
	assert_true(card_r.end.y <= 720.0, "pinned card stays within 720p height")

	# Click RefundNodeBtn -> confirm options for Spirit Stones & Pill appear
	refund_btn.pressed.emit()
	var stones_btn: Button = _find_child_node(scr, "RefundStonesBtn") as Button
	var pill_btn: Button = _find_child_node(scr, "RefundPillBtn") as Button
	assert_true(stones_btn != null and stones_btn.visible, "RefundStonesBtn appears on confirm")
	assert_true(pill_btn != null and pill_btn.visible, "RefundPillBtn appears when player owns respec pills")
	assert_eq(stones_btn.text, l.t("ui.dao_do.refund_stones_btn", {"p0": 120}), "RefundStonesBtn formats realm cost")
	assert_eq(pill_btn.text, l.t("ui.dao_do.refund_pill_btn"), "RefundPillBtn uses ui.dao_do.refund_pill_btn key")

	stones_btn.pressed.emit()
	assert_eq(got.size(), 1, "RefundStonesBtn emits one action")
	assert_eq(got[0], ["tree_unallocate", [leaf_id, false]], "RefundStonesBtn emits tree_unallocate([nid, false])")

	# Re-select leaf and test use_pill = true path
	scr.select_node(leaf_id)
	(_find_child_node(scr, "RefundNodeBtn") as Button).pressed.emit()
	(_find_child_node(scr, "RefundPillBtn") as Button).pressed.emit()
	assert_eq(got.size(), 2, "RefundPillBtn emits one action")
	assert_eq(got[1], ["tree_unallocate", [leaf_id, true]], "RefundPillBtn emits tree_unallocate([nid, true])")

	# 2. When respec_pills == 0 explicitly, RefundPillBtn is hidden and stones-only hint renders
	var scr_no_pill: DaoDoScreen = _make_respec_dao_do_screen(l, [start_id, mid_id, leaf_id], start_id, {"respec_pills": 0})
	scr_no_pill.select_node(leaf_id)
	(_find_child_node(scr_no_pill, "RefundNodeBtn") as Button).pressed.emit()
	assert_true(_find_child_node(scr_no_pill, "RefundStonesBtn") != null, "stones option still available with 0 pills")
	assert_true(_find_child_node(scr_no_pill, "RefundPillBtn") == null, "pill option hidden when respec_pills == 0")

	# 2b. When respec_pills key is omitted, fail closed (RefundPillBtn hidden)
	var scr_absent_pill: DaoDoScreen = _make_respec_dao_do_screen(l, [start_id, mid_id, leaf_id], start_id)
	scr_absent_pill.select_node(leaf_id)
	(_find_child_node(scr_absent_pill, "RefundNodeBtn") as Button).pressed.emit()
	assert_true(_find_child_node(scr_absent_pill, "RefundStonesBtn") != null, "stones option still available when respec_pills omitted")
	assert_true(_find_child_node(scr_absent_pill, "RefundPillBtn") == null, "pill option hidden (fail-closed) when respec_pills omitted")

	# 3. Interior non-leaf node and starting root show disabled hint (no RefundNodeBtn)
	var mid_chk: Dictionary = scr.can_unallocate_node(mid_id)
	assert_false(bool(mid_chk.get("ok", true)), "interior node fails BFS leaf check")
	assert_eq(str(mid_chk.get("reason_code", "")), "would_disconnect", "interior node reports would_disconnect")
	scr.select_node(mid_id)
	assert_true(_find_child_node(scr, "RefundNodeBtn") == null, "non-leaf interior node hides RefundNodeBtn")
	var nl_hint: Label = _find_child_node(scr, "RefundNotLeafHint") as Label
	assert_true(nl_hint != null and nl_hint.visible, "non-leaf interior node displays disabled hint")
	assert_eq(nl_hint.text, l.t("ui.dao_do.unallocate_not_leaf"), "non-leaf hint uses ui.dao_do.unallocate_not_leaf key")

	var root_chk: Dictionary = scr.can_unallocate_node(start_id)
	assert_false(bool(root_chk.get("ok", true)), "root start node cannot be unallocated")
	assert_eq(str(root_chk.get("reason_code", "")), "root_node", "root start node reports root_node")

	# 4. Stale "never refunded" text is completely gone from Apply confirm row & tooltip
	var frontier_id: int = -1
	for raw_nb in _tree.neighbors(leaf_id):
		var nb: int = int(raw_nb)
		if nb != start_id and nb != mid_id and nb != leaf_id:
			frontier_id = nb
			break
	assert_true(frontier_id >= 0, "found an unallocated neighbor to plan")
	scr.select_node(frontier_id)
	var apply_tip: Dictionary = scr._apply_tooltip(Vector2.ZERO, "", DaoDoScreen.TAB_DAO_DO)
	var tip_summary: String = str(apply_tip.get("summary", ""))
	assert_false(tip_summary.to_lower().contains("never refunded"), "apply tooltip has zero 'never refunded' text")
	assert_eq(tip_summary, l.t("ui.dao_do.respec_footer_note"), "apply tooltip uses ui.dao_do.respec_footer_note")

	scr._arm_apply()
	var hdr_txt: String = _all_label_and_rtxt(scr.header)
	assert_false(hdr_txt.to_lower().contains("never refunded"), "apply confirm bar has zero 'never refunded' text")
	assert_true(hdr_txt.contains(l.t("ui.dao_do.respec_footer_note")), "apply confirm bar displays respec_footer_note")
	_assert_no_builtin_tooltips(self, scr, "DaoDoScreen")


func test_side_tree_view_leaf_respec_non_leaf_hint_and_dao_do_forwarding() -> void:
	_data()
	var l: Loc = TestFixtures.shared_loc("en", _gd)
	HudReadouts.set_active_loc(l)
	var side_dto: Dictionary = {
		"points": 4,
		"open_dao_marks": 2,
		"side_tree_points_spent": 3,
		"way_points_spent": 0,
		"points_total": 9,
		"realm": 1,
		"respec_pills": 1,
		"event_waiting": false,
		"trees": [
			{
				"tree_id": "tech:dia_kim",
				"kind": "technique",
				"source_id": "dia_kim",
				"name": "Canh Kim Kiếm Quyết",
				"badge": "Main Technique",
				"template_id": "tech_kim",
				"template_title": "Metal Edge Meridian",
				"subtitle": "Metal & Sword Mastery",
				"element": "kim",
				"active": true,
				"points_spent": 3,
				"max_points": 5,
				"free_allowance": 0,
				"free_remaining": 0,
				"nodes": [
					{
						"id": "root",
						"name": "Sword Breath Opening",
						"kind": "root",
						"x": 0.5,
						"y": 0.85,
						"rank": 1,
						"max_rank": 1,
						"parents": [],
						"mod_lines_per_rank": ["+3% Attack"],
						"mod_lines_active": ["+3% Attack"],
						"desc": "Root meridian.",
					},
					{
						"id": "edge_1",
						"name": "Honed Intent",
						"kind": "minor",
						"x": 0.35,
						"y": 0.55,
						"rank": 1,
						"max_rank": 2,
						"parents": ["root"],
						"mod_lines_per_rank": ["+4% Attack"],
						"mod_lines_active": ["+4% Attack"],
						"desc": "Branch node.",
					},
					{
						"id": "edge_cap",
						"name": "Splitting Blade",
						"kind": "keystone",
						"x": 0.35,
						"y": 0.2,
						"rank": 1,
						"max_rank": 1,
						"parents": ["edge_1"],
						"mod_lines_per_rank": ["+10% Crit Damage"],
						"mod_lines_active": ["+10% Crit Damage"],
						"desc": "Outer leaf capstone.",
					},
				],
			}
		],
	}

	var stv: SideTreeView = auto_free(SideTreeView.new())
	stv.loc = l
	add_child(stv)
	var got: Array = []
	stv.action_requested.connect(func(action: String, args: Array): got.append([action, args]))
	stv.set_view(side_dto, false)

	# 1. Outer leaf node ("edge_cap") can be refunded via Stones or Pill
	var leaf_chk: Dictionary = stv.can_unallocate_node("edge_cap")
	assert_true(bool(leaf_chk.get("ok", false)), "side-tree outer leaf passes DAG connectivity check")
	assert_eq(int(leaf_chk.get("cost_lt", 0)), 120, "side-tree leaf refund uses realm 1 cost (120 LT)")

	stv.select_node("edge_cap")
	var refund_btn: Button = _find_child_node(stv, "SideTreeRefundBtn") as Button
	assert_true(refund_btn != null and refund_btn.visible and not refund_btn.disabled, "SideTreeRefundBtn visible & enabled on leaf")
	assert_eq(refund_btn.text, l.t("ui.dao_do.unallocate_node"), "SideTreeRefundBtn uses ui.dao_do.unallocate_node key")

	refund_btn.pressed.emit()
	var confirm_box: Control = _find_child_node(stv, "SideTreeRefundConfirm") as Control
	var stones_btn: Button = _find_child_node(stv, "SideTreeRefundStonesBtn") as Button
	var pill_btn: Button = _find_child_node(stv, "SideTreeRefundPillBtn") as Button
	assert_true(confirm_box.visible, "SideTreeRefundConfirm expands on click")
	assert_true(stones_btn.visible and pill_btn.visible, "both Spirit Stones and Pill options visible")

	stones_btn.pressed.emit()
	assert_eq(got.size(), 1, "SideTreeRefundStonesBtn emits once")
	assert_eq(
		got[0],
		["side_tree_unallocate", ["tech:dia_kim", "edge_cap", false]],
		"SideTreeRefundStonesBtn emits side_tree_unallocate([tree_id, nid, false])"
	)

	# Pill toggle path (use_pill = true)
	(_find_child_node(stv, "SideTreeRefundBtn") as Button).pressed.emit()
	(_find_child_node(stv, "SideTreeRefundPillBtn") as Button).pressed.emit()
	assert_eq(got.size(), 2, "SideTreeRefundPillBtn emits once")
	assert_eq(
		got[1],
		["side_tree_unallocate", ["tech:dia_kim", "edge_cap", true]],
		"SideTreeRefundPillBtn emits side_tree_unallocate([tree_id, nid, true])"
	)

	# 1b. When respec_pills == 0 or key is omitted, SideTreeRefundPillBtn is hidden (fail-closed)
	var side_dto_zero: Dictionary = side_dto.duplicate(true)
	side_dto_zero["respec_pills"] = 0
	var stv_zero: SideTreeView = auto_free(SideTreeView.new())
	stv_zero.loc = l
	add_child(stv_zero)
	stv_zero.set_view(side_dto_zero, false)
	stv_zero.select_node("edge_cap")
	(_find_child_node(stv_zero, "SideTreeRefundBtn") as Button).pressed.emit()
	assert_true((_find_child_node(stv_zero, "SideTreeRefundStonesBtn") as Button).visible, "side-tree stones option visible with 0 pills")
	assert_false((_find_child_node(stv_zero, "SideTreeRefundPillBtn") as Button).visible, "side-tree pill option hidden when respec_pills == 0")

	var side_dto_absent: Dictionary = side_dto.duplicate(true)
	side_dto_absent.erase("respec_pills")
	var stv_absent: SideTreeView = auto_free(SideTreeView.new())
	stv_absent.loc = l
	add_child(stv_absent)
	stv_absent.set_view(side_dto_absent, false)
	stv_absent.select_node("edge_cap")
	(_find_child_node(stv_absent, "SideTreeRefundBtn") as Button).pressed.emit()
	assert_true((_find_child_node(stv_absent, "SideTreeRefundStonesBtn") as Button).visible, "side-tree stones option visible when respec_pills omitted")
	assert_false((_find_child_node(stv_absent, "SideTreeRefundPillBtn") as Button).visible, "side-tree pill option hidden (fail-closed) when respec_pills omitted")

	# 2. Interior node ("edge_1" rank 1 with allocated child "edge_cap") cannot be unallocated
	var mid_chk: Dictionary = stv.can_unallocate_node("edge_1")
	assert_false(bool(mid_chk.get("ok", true)), "interior side-tree node fails DAG check")
	assert_eq(str(mid_chk.get("reason_code", "")), "would_disconnect", "interior side-tree node reports would_disconnect")
	stv.select_node("edge_1")
	assert_false((_find_child_node(stv, "SideTreeRefundBtn") as Button).visible, "SideTreeRefundBtn hidden on non-leaf")
	var hint_lbl: Label = _find_child_node(stv, "SideTreeRefundHint") as Label
	assert_true(hint_lbl.visible, "SideTreeRefundHint visible on non-leaf")
	assert_eq(hint_lbl.text, l.t("ui.dao_do.unallocate_not_leaf"), "non-leaf hint uses ui.dao_do.unallocate_not_leaf key")

	# 3. Verify DaoDoScreen forwards SideTreeView.action_requested cleanly
	var start_id: int = int(_tree.starts.values()[0])
	var scr: DaoDoScreen = _make_respec_dao_do_screen(l, [start_id], start_id)
	scr.side_trees_reader = func() -> Dictionary: return side_dto
	var fwd: Array = []
	scr.action_requested.connect(func(action: String, args: Array): fwd.append([action, args]))
	scr.switch_tab(DaoDoScreen.TAB_SIDE_TREES, true)
	scr.side_tree_view().select_node("edge_cap")
	(_find_child_node(scr.side_tree_view(), "SideTreeRefundBtn") as Button).pressed.emit()
	(_find_child_node(scr.side_tree_view(), "SideTreeRefundPillBtn") as Button).pressed.emit()
	assert_eq(fwd.size(), 1, "DaoDoScreen forwards SideTreeView refund action")
	assert_eq(fwd[0], ["side_tree_unallocate", ["tech:dia_kim", "edge_cap", true]])
	_assert_no_builtin_tooltips(self, stv, "SideTreeView")


static func _multi_tab_side_dto() -> Dictionary:
	return {
		"points": 5,
		"open_dao_marks": 1,
		"side_tree_points_spent": 2,
		"way_points_spent": 0,
		"points_total": 8,
		"realm": 1,
		"respec_pills": 0,
		"event_waiting": false,
		"trees": [
			{
				"tree_id": "tech:dia_kim",
				"kind": "technique",
				"source_id": "dia_kim",
				"name": "Canh Kim Kiếm Quyết",
				"badge": "Main Technique",
				"template_id": "tech_kim",
				"template_title": "Metal Edge Meridian",
				"subtitle": "Metal & Sword Mastery",
				"element": "kim",
				"active": true,
				"points_spent": 2,
				"max_points": 5,
				"free_allowance": 0,
				"free_remaining": 0,
				"nodes": [
					{
						"id": "root",
						"name": "Sword Breath Opening",
						"kind": "root",
						"x": 0.5,
						"y": 0.8,
						"rank": 1,
						"max_rank": 1,
						"parents": [],
						"mod_lines_per_rank": ["+3% Attack"],
						"mod_lines_active": ["+3% Attack"],
						"desc": "Root meridian.",
					},
					{
						"id": "edge_1",
						"name": "Honed Intent",
						"kind": "minor",
						"x": 0.4,
						"y": 0.45,
						"rank": 1,
						"max_rank": 2,
						"parents": ["root"],
						"mod_lines_per_rank": ["+4% Attack"],
						"mod_lines_active": ["+4% Attack"],
						"desc": "Branch node.",
					},
				],
			}
		],
	}


func _screen_with_two_tab_plans() -> DaoDoScreen:
	var s: DaoDoScreen = _screen(5)
	var side_dto: Dictionary = _multi_tab_side_dto()
	s.side_trees_reader = func() -> Dictionary: return side_dto
	s._on_click(11)
	assert_eq(s.plan(), [10, 11], "main Dao Do tab holds seeded plan")
	assert_true(s.switch_tab(DaoDoScreen.TAB_SIDE_TREES, true), "switch to Side-Trees tab")
	assert_true(s.side_tree_view().plan_add_rank("edge_1"), "Side-Trees tab plans +1 rank on edge_1")
	assert_eq(s.side_tree_plan(), ["edge_1"], "Side-Trees tab holds seeded plan")
	assert_true(s.has_uncommitted(), "has_uncommitted reports true with two tab plans")
	return s


func test_multi_tab_switch_discard_clears_only_active_tab_and_preserves_other_tab() -> void:
	var s: DaoDoScreen = _screen_with_two_tab_plans()
	var actions: Array = []
	s.action_requested.connect(func(action: String, args: Array): actions.append([action, args]))

	# Active tab is Side-Trees: switch-discard clears Side-Trees while retaining main Dao Do plan.
	assert_false(s.switch_tab(DaoDoScreen.TAB_DAO_DO), "dirty Side-Trees tab arms switch guard")
	var disc_side: Button = _find_child_node(s, "Switch_discard") as Button
	assert_true(disc_side != null, "Switch_discard button rendered for Side-Trees")
	disc_side.pressed.emit()
	assert_eq(s.active_tab(), DaoDoScreen.TAB_DAO_DO, "switched to main Dao Do tab")
	assert_eq(s.side_tree_plan(), [], "Side-Trees plan cleared by Switch_discard")
	assert_eq(s.plan(), [10, 11], "main Dao Do plan preserved across Side-Trees Switch_discard")
	assert_true(s.has_uncommitted(), "has_uncommitted stays true while main plan remains")

	# Re-seed Side-Trees plan, switch back to main tab, and exercise Switch_discard from main tab.
	assert_true(s.switch_tab(DaoDoScreen.TAB_SIDE_TREES, true), "re-enter Side-Trees tab")
	assert_true(s.side_tree_view().plan_add_rank("edge_1"), "re-seed Side-Trees plan")
	assert_true(s.switch_tab(DaoDoScreen.TAB_DAO_DO, true), "return to main tab keeping both plans")
	assert_false(s.switch_tab(DaoDoScreen.TAB_SIDE_TREES), "dirty main tab arms switch guard")
	var disc_main: Button = _find_child_node(s, "Switch_discard") as Button
	assert_true(disc_main != null, "Switch_discard button rendered for main tab")
	disc_main.pressed.emit()
	assert_eq(s.active_tab(), DaoDoScreen.TAB_SIDE_TREES, "switched to Side-Trees tab")
	assert_eq(s.plan(), [], "main Dao Do plan cleared by Switch_discard")
	assert_eq(s.side_tree_plan(), ["edge_1"], "Side-Trees plan preserved across main-tab Switch_discard")
	assert_true(s.has_uncommitted(), "has_uncommitted stays true while Side-Trees plan remains")
	assert_eq(actions, [], "switch-discard never emits gameplay actions")


func test_multi_tab_switch_keep_and_cancel_preserve_both_plans() -> void:
	var s: DaoDoScreen = _screen_with_two_tab_plans()
	var actions: Array = []
	s.action_requested.connect(func(action: String, args: Array): actions.append([action, args]))

	# Switch-cancel stays on Side-Trees with both plans intact.
	assert_false(s.switch_tab(DaoDoScreen.TAB_DAO_DO), "dirty Side-Trees tab arms switch guard")
	(_find_child_node(s, "Switch_cancel") as Button).pressed.emit()
	assert_eq(s.active_tab(), DaoDoScreen.TAB_SIDE_TREES, "Switch_cancel stays on Side-Trees")
	assert_eq(s.plan(), [10, 11], "main plan retained after Switch_cancel")
	assert_eq(s.side_tree_plan(), ["edge_1"], "Side-Trees plan retained after Switch_cancel")

	# Switch-keep moves to main tab with both plans intact.
	assert_false(s.switch_tab(DaoDoScreen.TAB_DAO_DO), "re-arm switch guard")
	(_find_child_node(s, "Switch_keep") as Button).pressed.emit()
	assert_eq(s.active_tab(), DaoDoScreen.TAB_DAO_DO, "Switch_keep moves to Dao Do tab")
	assert_eq(s.plan(), [10, 11], "main plan retained after Switch_keep")
	assert_eq(s.side_tree_plan(), ["edge_1"], "Side-Trees plan retained after Switch_keep")
	assert_true(s.has_uncommitted(), "has_uncommitted remains true")
	assert_eq(actions, [], "switch-keep and switch-cancel emit zero gameplay actions")


func test_multi_tab_leave_keep_preserves_both_plans_and_emits_leave_decided_true() -> void:
	var s: DaoDoScreen = _screen_with_two_tab_plans()
	var decisions: Array = []
	var actions: Array = []
	s.leave_decided.connect(func(go: bool): decisions.append(go))
	s.action_requested.connect(func(action: String, args: Array): actions.append([action, args]))

	assert_true(s.ask_leave(), "ask_leave arms leave prompt when multi-tab plans exist")
	(_find_child_node(s, "Leave_keep") as Button).pressed.emit()
	assert_eq(decisions, [true], "Leave_keep emits leave_decided(true) exactly once")
	assert_eq(s.plan(), [10, 11], "Leave_keep preserves main Dao Do plan")
	assert_eq(s.side_tree_plan(), ["edge_1"], "Leave_keep preserves Side-Trees plan")
	assert_true(s.has_uncommitted(), "has_uncommitted stays true after Leave_keep")
	assert_eq(actions, [], "Leave_keep emits zero gameplay actions")


func test_multi_tab_leave_stay_preserves_both_plans_and_emits_leave_decided_false() -> void:
	var s: DaoDoScreen = _screen_with_two_tab_plans()
	var decisions: Array = []
	var actions: Array = []
	s.leave_decided.connect(func(go: bool): decisions.append(go))
	s.action_requested.connect(func(action: String, args: Array): actions.append([action, args]))

	assert_true(s.ask_leave(), "ask_leave arms leave prompt")
	(_find_child_node(s, "Leave_stay") as Button).pressed.emit()
	assert_eq(decisions, [false], "Leave_stay emits leave_decided(false) exactly once")
	assert_eq(s.plan(), [10, 11], "Leave_stay preserves main Dao Do plan")
	assert_eq(s.side_tree_plan(), ["edge_1"], "Leave_stay preserves Side-Trees plan")
	assert_true(s.has_uncommitted(), "has_uncommitted stays true after Leave_stay")
	assert_eq(actions, [], "Leave_stay emits zero gameplay actions")


func test_multi_tab_leave_discard_clears_all_tab_plans_and_emits_leave_decided_true() -> void:
	var s: DaoDoScreen = _screen_with_two_tab_plans()
	var decisions: Array = []
	var actions: Array = []
	s.leave_decided.connect(func(go: bool): decisions.append(go))
	s.action_requested.connect(func(action: String, args: Array): actions.append([action, args]))

	assert_true(s.ask_leave(), "ask_leave arms leave prompt")
	(_find_child_node(s, "Leave_discard") as Button).pressed.emit()
	assert_eq(decisions, [true], "Leave_discard emits leave_decided(true) exactly once")
	assert_eq(s.plan(), [], "Leave_discard clears main Dao Do plan")
	assert_eq(s.side_tree_plan(), [], "Leave_discard clears Side-Trees plan")
	assert_eq(s.way_plan(), [], "Leave_discard keeps Way plan empty")
	assert_false(s.has_uncommitted(), "has_uncommitted becomes false after Leave_discard")
	assert_false(s.ask_leave(), "subsequent ask_leave returns false once all plans are cleared")
	assert_eq(actions, [], "Leave_discard emits zero gameplay actions")

