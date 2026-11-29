extends DaoTestSuite
## DaoDoCanvas and DaoDoScreen (design/ux/dao-do-view.md): the v5 map loads whole, clusters get the viewer's stat
## families, off-screen nodes are skipped, redraws happen only on a change; the plan grows by routes, Apply is refused
## while the plan costs more than the points (rule 3: nothing spent partway), arms a confirm, emits the plan in order;
## leaving with a plan asks first.

static var _gd: GameData
static var _tree: DaoDoTree


static func _data() -> GameData:
	if _gd == null:
		_gd = GameData.load_from("res://assets/data")
		_tree = DaoDoTree.load_map(_gd)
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
	assert_eq(got, [["tree_apply", [[10, 11]]]])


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
