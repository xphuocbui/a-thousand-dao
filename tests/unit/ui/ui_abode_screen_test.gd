extends DaoTestSuite
## AbodeScreen and FullScreenHost (design/ux/abode-screen.md): works' states in words (dormant; no level cap),
## the clamp lines, confirms before every build or raise, the element chooser for a share work, Sleep / Wake swaps,
## away is read-only, the no-home view's rent confirm warns that the old home is left, Esc order, the back request.


func _screen(v: Dictionary = AbodeScreen.sample_view(), locked: bool = false) -> AbodeScreen:
	var w: AbodeScreen = auto_free(AbodeScreen.new())
	add_child(w)
	w.show_view(v, "", locked)
	return w


static func _find(root: Node, name: String) -> Node:
	return root.find_child(name, true, false)


static func _texts(n: Node) -> String:
	var out: PackedStringArray = []
	for l in n.find_children("*", "Label", true, false):
		out.append((l as Label).text)
	return "\n".join(out)


func test_work_states_are_in_words_and_the_clamps_show() -> void:
	var w := _screen()
	var t: String = _texts(w.body)
	assert_true(t.contains("Dưỡng động phủ  ·  level 3  ·"), "a work has no highest level (max 0): just its level")
	assert_true(t.contains("level 5 / 5"), "an array keeps its Trận Pháp cap")
	assert_false(t.contains("ceiling"), "no grade ceiling any more (works scale without a cap, 2026-11-24)")
	assert_true(t.contains("dormant: gives nothing"), "the dormant spring")
	assert_true(t.contains("clamped at 0.75"), "the clamp line")
	assert_true(w.section_keys() == ["home", "works", "clamps", "build"], str(w.section_keys()))


func test_raising_a_work_arms_first_and_runs_on_confirm() -> void:
	var w := _screen()
	var got: Array = []
	w.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	(_find(w, "Raise_focus_array") as Button).pressed.emit()
	assert_eq(got, [], "armed")
	assert_eq(w.armed(), "build_work")
	(_find(w, "Confirm") as Button).pressed.emit()
	assert_eq(got, [["build_work", ["focus_array", "hoa"]]], "the work's own element is kept")


func test_the_next_grade_needs_a_higher_realm_and_says_so() -> void:
	var w := _screen()
	var b: Button = _find(w, "RaiseGrade")
	assert_true(b.disabled and b.accessibility_name.contains("needs a higher realm"))


func test_waking_a_dormant_work_swaps_with_the_latest_active_one() -> void:
	var w := _screen()
	var got: Array = []
	w.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	(_find(w, "Wake_private_spring") as Button).pressed.emit()
	assert_eq(got, [["abode_sleep", ["focus_array", "private_spring"]]], "bare work ids (CaveAbode.sleep)")


func test_a_share_work_in_the_catalogue_asks_for_its_element() -> void:
	var v := AbodeScreen.sample_view()
	v["catalogue"] = [{"id": "private_spring", "name": "Linh tuyền", "stat": "share", "per_level": 2.0, "gain": "+2 share", "next_cost": {"lt": 300, "materials": 1, "seasons": 1},
		"upkeep": 0, "kind": "permanent", "max": 0, "free_level": 3, "surcharge": 1.0, "ok": true, "reason": "", "share": true}]
	var w := _screen(v)
	var got: Array = []
	w.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	(_find(w, "Build_private_spring") as Button).pressed.emit()
	(_find(w, "Element_moc") as Button).pressed.emit()
	(_find(w, "Confirm") as Button).pressed.emit()
	assert_eq(got, [["build_work", ["private_spring", "moc"]]])


func test_away_from_home_everything_is_read_only() -> void:
	var v := AbodeScreen.sample_view()
	v["here"] = false
	v["at"] = "Chợ Đông"
	var w := _screen(v)
	var b: Button = _find(w, "Raise_focus_array")
	assert_true(b.disabled and b.accessibility_name.contains("away"))
	assert_true(_texts(w.header).contains("You are away (at Chợ Đông)"))


func test_renting_warns_that_the_current_home_is_left() -> void:
	var w := _screen({"has_home": false, "here": false, "home_place": {"id": "", "name": ""}, "rent": [{"grade": 1, "rent": 5, "price": 80, "realm_ok": true, "realm_need": "", "slots": 2}],
		"claim": {}, "catalogue": [], "works": []})
	var buttons: Array = w.body.find_children("*", "Button", true, false).filter(func(b): return (b as Button).text == "Rent")
	(buttons[0] as Button).pressed.emit()
	assert_true(_texts(w.body).contains("your current home is left"))


func test_esc_disarms_first_and_the_host_then_asks_to_go_back() -> void:
	var host: FullScreenHost = auto_free(FullScreenHost.new())
	add_child(host)
	host.register(AbodeScreen.new())
	host.open_view("abode", AbodeScreen.sample_view())
	var back: Array = []
	host.back_requested.connect(func(): back.append(true))
	(_find(host, "Raise_focus_array") as Button).pressed.emit()
	assert_true(host.escape(), "handled")
	assert_eq(back, [], "the first Esc disarms")
	host.escape()
	assert_eq(back, [true], "the second goes back")


static func _rel_lum(c: Color) -> float:
	var lin := func(x: float) -> float: return x / 12.92 if x <= 0.03928 else pow((x + 0.055) / 1.055, 2.4)
	return 0.2126 * lin.call(c.r) + 0.7152 * lin.call(c.g) + 0.0722 * lin.call(c.b)


static func _contrast(a: Color, b: Color) -> float:
	var l1: float = _rel_lum(a)
	var l2: float = _rel_lum(b)
	return (maxf(l1, l2) + 0.05) / (minf(l1, l2) + 0.05)


func test_upkeep_tile_is_single_line_and_disabled_buttons_have_legible_contrast() -> void:
	var w := _screen()
	var tile: Control = _find(w, "UpkeepTile") as Control
	assert_true(tile != null, "UpkeepTile present")
	var val: Label = tile.find_child("TileValue", true, false) as Label
	assert_eq(val.text, "40 / season", "upkeep formatted cleanly on 1 line")
	assert_true(tile.find_child("TileNote", true, false) == null, "no wrapping bottom note on Upkeep tile")
	for bname in ["RaiseGrade", "Leave"]:
		var b: Button = _find(w, bname) as Button
		assert_true(b != null and b.disabled, "%s is disabled" % bname)
		var fg: Color = b.get_theme_color(&"font_disabled_color")
		var sb: StyleBoxFlat = b.get_theme_stylebox(&"disabled") as StyleBoxFlat
		assert_true(sb != null, "%s has recessed disabled stylebox" % bname)
		assert_true(_contrast(fg, sb.bg_color) >= 3.5, "%s disabled contrast >= 3.5:1 (got %.2f)" % [bname, _contrast(fg, sb.bg_color)])


func test_starting_abode_balances_build_a_work_in_right_column_with_all_build_cards_unclipped() -> void:
	var start_v := {
		"has_home": true, "here": true,
		"home_place": {"id": "pl_start", "name": "Tùng Hạ Thị", "art": 0}, "at": "Tùng Hạ Thị",
		"event_waiting": false, "kind": "residence", "grade": 1, "slots": 2, "used": 0,
		"upkeep": 0, "rent_paid": 0, "origin": true, "pending": 0, "unpaid": 0, "next": {},
		"works": [], "clamps": [],
		"density": {"total": 1.45, "lines": ["density = 1.45"]},
		"catalogue": [
			{"id": "tended_abode", "name": "Dưỡng động phủ", "stat": "density", "gain": "+0.02 linh khí density",
				"next_cost": {"lt": 300, "materials": 1, "seasons": 1}, "upkeep": 0, "max": 0, "free_level": 3, "ok": true, "reason": "", "share": false},
			{"id": "private_spring", "name": "Linh tuyền", "stat": "share", "gain": "+2 share",
				"next_cost": {"lt": 300, "materials": 1, "seasons": 1}, "upkeep": 0, "max": 0, "free_level": 3, "ok": true, "reason": "", "share": true},
			{"id": "focus_array", "name": "Tụ nguyên trận", "stat": "share", "gain": "+4 share",
				"next_cost": {"lt": 200, "materials": 1, "seasons": 1}, "upkeep": 3, "max": 0, "free_level": 3, "ok": true, "reason": "", "share": true},
		],
		"rent": [], "claim": {}
	}
	var w := _screen(start_v)
	var left_col: Control = _find(w, "LeftCol") as Control
	var right_col: Control = _find(w, "RightCol") as Control
	var sec_home: Control = _find(w, "Section_home") as Control
	var sec_clamps: Control = _find(w, "Section_clamps") as Control
	var sec_works: Control = _find(w, "Section_works") as Control
	var sec_build: Control = _find(w, "Section_build") as Control
	assert_true(left_col != null and right_col != null, "two columns created at 1080p")
	assert_true(left_col.is_ancestor_of(sec_home) and left_col.is_ancestor_of(sec_clamps), "Home and Clamps sit in LeftCol")
	assert_true(right_col.is_ancestor_of(sec_works) and right_col.is_ancestor_of(sec_build),
		"starting abode moves Build a work into RightCol directly below Works (0) to balance columns")
	assert_true(sec_works.get_index() < sec_build.get_index(), "Build a work sits directly below Works (0)")
	for cid in ["tended_abode", "private_spring", "focus_array"]:
		var card: PanelContainer = _find(w, "CatCard_" + cid) as PanelContainer
		assert_true(card != null, "catalogue item %s rendered as recessed parchment card" % cid)
		var csb: StyleBoxFlat = card.get_theme_stylebox("panel") as StyleBoxFlat
		assert_true(csb != null and csb.bg_color == Illustrated.PAPER_TILE and csb.border_color == Illustrated.BRASS_DIM,
			"card %s uses recessed parchment palette" % cid)
		var btn: Button = _find(w, "Build_" + cid) as Button
		assert_true(btn != null and right_col.is_ancestor_of(btn), "Build_%s button sits in RightCol" % cid)
	var body_txt: String = _texts(w.body)
	assert_true(body_txt.contains("1 material, 1 season"), "clean singular formatting for cost counts")
	assert_false(body_txt.contains("material(s)") or body_txt.contains("season(s)"), "no template (s) suffix")
	# Lay out at 1080p FullScreenHost column dimensions (1440 x 920) and verify all 3 Build buttons sit unclipped inside scroll.
	w.size = Vector2(1440.0, 920.0)
	await get_tree().process_frame
	await get_tree().process_frame
	var scroll_bottom: float = w.scroll.get_global_rect().end.y
	for cid in ["tended_abode", "private_spring", "focus_array"]:
		var btn: Button = _find(w, "Build_" + cid) as Button
		assert_true(btn.get_global_rect().end.y <= scroll_bottom,
			"Build_%s fits unclipped at 1080p (btn_end=%.1f <= scroll_end=%.1f)" % [cid, btn.get_global_rect().end.y, scroll_bottom])
	# When many works exist (>= 2), Build a work remains in LeftCol to balance against the long Works list.
	var busy_w := _screen(AbodeScreen.sample_view())
	assert_true((_find(busy_w, "LeftCol") as Control).is_ancestor_of(_find(busy_w, "Section_build")),
		"with 4 works in RightCol, Build a work stays in LeftCol")


func test_compact_viewport_height_shrinks_hero_banner_and_tightens_margins() -> void:
	var full_w: AbodeScreen = auto_free(AbodeScreen.new())
	full_w.layout_h = 1080.0
	add_child(full_w)
	full_w.show_view(AbodeScreen.sample_view(), "", false)
	var compact_w: AbodeScreen = auto_free(AbodeScreen.new())
	compact_w.layout_h = 720.0
	add_child(compact_w)
	compact_w.show_view(AbodeScreen.sample_view(), "", false)
	assert_false(full_w.is_compact_height(), "1080p uses full height layout")
	assert_true(compact_w.is_compact_height(), "720p (<= 760) triggers compact height layout")
	var full_hero: Control = _find(full_w, "Hero") as Control
	var compact_hero: Control = _find(compact_w, "Hero") as Control
	assert_eq(full_hero.custom_minimum_size.y, AbodeScreen.HERO_HEIGHT_FULL, "full layout keeps 180px hero banner")
	assert_true(compact_hero.custom_minimum_size.y >= 84.0 and compact_hero.custom_minimum_size.y <= 96.0,
		"compact 720p shrinks hero banner into ~88-96px band (got %.1f)" % compact_hero.custom_minimum_size.y)
	assert_true(_find(compact_w, "LeftCol") != null and _find(compact_w, "RightCol") != null,
		"720p full-screen Abode keeps balanced two-column layout")
	var tiles: GridContainer = _find(compact_w, "StatTiles") as GridContainer
	assert_true(tiles != null and tiles.columns == 4, "720p keeps 4-across stat tiles")
	var full_sec_sb: StyleBoxFlat = (_find(full_w, "Section_works") as PanelContainer).get_theme_stylebox("panel") as StyleBoxFlat
	var compact_sec_sb: StyleBoxFlat = (_find(compact_w, "Section_works") as PanelContainer).get_theme_stylebox("panel") as StyleBoxFlat
	assert_true(compact_sec_sb.content_margin_top < full_sec_sb.content_margin_top,
		"compact height tightens section vertical padding")
	compact_w.size = Vector2(1200.0, 580.0)
	await get_tree().process_frame
	await get_tree().process_frame
	var scroll_bottom: float = compact_w.scroll.get_global_rect().end.y
	var work2: Control = _find(compact_w, "Work_tu_linh") as Control
	assert_true(work2 != null and work2.get_global_rect().position.y < scroll_bottom - 20.0,
		"second work card sits cleanly above the fold at 720p (top=%.1f < scroll=%.1f)" % [work2.get_global_rect().position.y, scroll_bottom])
