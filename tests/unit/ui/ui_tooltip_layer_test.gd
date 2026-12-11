extends DaoTestSuite
## TooltipLayer's pure parts (design/ux/hud.md, Tooltips): source identity, body parsing, term content.


func test_two_texts_of_one_control_are_two_sources() -> void:
	# A map place under the pointer changes the map's one tip text: moving from place A to place B must be a new source,
	# or the chain keeps showing A (found 2026-11-22).
	var layer: TooltipLayer = auto_free(TooltipLayer.new())
	var c: Control = auto_free(Control.new())
	assert_true(layer._source_id(c, {"title": "Place A"}) != layer._source_id(c, {"title": "Place B"}), "place A and place B differ")
	assert_eq(layer._source_id(c, {"id": "x", "title": "A"}), layer._source_id(c, {"id": "x", "title": "A, updated"}),
		"an explicit id keeps one source while its text updates")


func test_parse_body_splits_highlighted_words() -> void:
	var segs: Array = TooltipLayer.parse_body("Stones of [[linh_khi|spiritual qi]]. And [[tu_vi]]")
	assert_eq(segs.size(), 4)
	assert_eq(segs[0], "Stones of ")
	assert_eq(segs[1], {"key": "linh_khi", "text": "spiritual qi"})
	assert_eq(segs[2], ". And ")
	assert_eq(segs[3], {"key": "tu_vi", "text": "tu_vi"})


func test_words_keep_their_spaces_so_punctuation_hugs_a_link() -> void:
	assert_eq(TooltipLayer._words_with_spaces(". And them; they"), [". ", "And ", "them; ", "they"])
	assert_eq(TooltipLayer._words_with_spaces(" price in"), [" price ", "in"], "a leading space stays on the first word")


func test_term_content_reads_an_authored_entry_and_unknown_keys_give_nothing() -> void:
	var terms := {"mua": {"title": "Season (mùa)", "summary": "One turn.", "body": "Costs [[tho_nguyen|lifespan]]."}}
	var c: Dictionary = TooltipLayer.term_content(terms, "mua")
	assert_eq(c.title, "Season (mùa)")
	assert_eq(c.wiki, "mua")
	assert_eq(Array(c.body).size(), 3)
	assert_true(TooltipLayer.term_content(terms, "nope").is_empty(), "unknown key")


func test_tooltip_card_uses_high_contrast_fact_title_divider_and_locked_badge_pill() -> void:
	var layer: TooltipLayer = auto_free(TooltipLayer.new())
	add_child(layer)
	layer.chain.open_keyboard("s1", {
		"title": "Qi Deviation",
		"fact": "Risk +12%",
		"summary": "A dangerous setback.",
		"body": ["Costs ", {"text": "lifespan", "key": "tho_nguyen"}],
		"lines": ["Base: 10%"],
	})
	layer._sync()
	var card: Control = layer.view(0)
	assert_true(card != null, "tooltip card built")
	var plaque: PanelContainer = card.find_child("TooltipHeaderPlaque", true, false) as PanelContainer
	assert_true(plaque != null, "header plaque exists")
	var plaque_sb := plaque.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_true(plaque_sb != null, "header plaque uses StyleBoxFlat")
	assert_eq(plaque_sb.bg_color, Color("#24150E"), "header plaque background is dark rosewood")
	assert_eq(plaque_sb.border_color, Illustrated.BRASS, "header plaque border is antique brass")
	var title: Label = plaque.find_child("TooltipTitle", true, false) as Label
	assert_true(title != null, "title label exists inside header plaque")
	assert_eq(title.theme_type_variation, &"RowLabel", "title uses strong bold face")
	assert_eq(title.get_theme_font_size(&"font_size"), 16, "title uses 16px hierarchy")
	assert_eq(title.get_theme_color(&"font_color"), Illustrated.BONE, "title uses high-contrast bone on dark rosewood plaque")
	var fact: RichTextLabel = card.find_child("TooltipFact", true, false) as RichTextLabel
	assert_true(fact != null, "fact RichTextLabel exists")
	assert_eq(fact.modulate, Color.WHITE, "fact label never washes out ink via pale modulate")
	assert_eq(fact.get_theme_color(&"default_color"), Illustrated.GILT, "fact uses explicit high-contrast dark sepia on parchment")
	assert_true(fact.get_parsed_text().contains("Risk +12%"), "fact RichTextLabel renders fact text")
	var divider: TextureRect = card.find_child("HeaderDivider", true, false) as TextureRect
	assert_true(divider != null, "brass filigree divider separates header from body")
	assert_true(divider.texture != null, "filigree divider has a texture")
	assert_true(divider.custom_minimum_size.y >= 8.0, "filigree divider has expected height")
	var badge: PanelContainer = card.find_child("LockBadge", true, false) as PanelContainer
	assert_true(badge != null and badge.visible, "keyboard-opened tooltip shows compact locked badge pill")
	var sb := badge.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_true(sb != null, "locked badge uses StyleBoxFlat")
	assert_eq(sb.bg_color, Color("#2A1A12"), "locked badge background is dark rosewood")
	assert_eq(sb.border_color, Illustrated.BRASS, "locked badge border is antique brass")
	var pin_icon: TextureRect = badge.find_child("LockPinIcon", true, false) as TextureRect
	assert_true(pin_icon != null and pin_icon.texture != null, "locked badge shows brass pushpin icon")
	var badge_lbl: Label = badge.find_child("LockLabel", true, false) as Label
	assert_true(badge_lbl != null, "locked badge has label")
	assert_eq(badge_lbl.get_theme_color(&"font_color"), Illustrated.BONE, "locked badge text is warm bone on dark rosewood")


func test_title_only_tooltip_omits_dangling_header_divider() -> void:
	var layer: TooltipLayer = auto_free(TooltipLayer.new())
	add_child(layer)
	layer.chain.open_keyboard("s1", {"title": "Close (Esc)"})
	layer._sync()
	var card: Control = layer.view(0)
	assert_true(card != null, "title-only card built")
	assert_true(card.find_child("HeaderDivider", true, false) == null, "no dangling divider without body content")


func test_top_bar_anchor_clamps_card_one_below_z1() -> void:
	var layer: TooltipLayer = auto_free(TooltipLayer.new())
	layer.set_anchors_preset(Control.PRESET_TOP_LEFT)
	layer.size = Vector2(1280, 720)
	add_child(layer)
	var top_box: Control = auto_free(Control.new())
	top_box.position = Vector2(28, 16)
	top_box.size = Vector2(144, 56)
	add_child(top_box)
	layer._root_source = top_box
	layer.chain.open_keyboard("z1_stones", {
		"title": "Spirit stones (linh thạch)",
		"fact": "Held: 30",
		"summary": "The only money.",
	})
	layer._sync()
	layer._place_all()
	var card: Control = layer.view(0)
	assert_true(card != null, "card 1 built")
	assert_true(card.global_position.y >= 74.0, "card 1 top y must clamp >= 74.0 below Z1, got %.1f" % card.global_position.y)

	# Full-width top-bar fallback (vertical placement branch) must also clamp >= 74.0.
	var safe_area := Rect2(Vector2(16.0, 74.0), Vector2(1248.0, 630.0))
	var wide_top := Rect2(Vector2(16.0, 16.0), Vector2(1248.0, 56.0))
	var placed: Vector2 = TooltipLayer._beside(wide_top, Vector2(340.0, 180.0), safe_area, true)
	assert_true(placed.y >= 74.0, "vertical fallback must clamp >= 74.0 below Z1, got %.1f" % placed.y)


func test_long_tooltip_caps_height_with_scroll_container_at_720p_keeping_wiki_visible() -> void:
	var layer: TooltipLayer = auto_free(TooltipLayer.new())
	layer.set_anchors_preset(Control.PRESET_TOP_LEFT)
	layer.size = Vector2(1280, 720)
	add_child(layer)
	var src: Control = auto_free(Control.new())
	src.position = Vector2(40, 120)
	src.size = Vector2(100, 40)
	add_child(src)
	layer._root_source = src
	var many_lines: Array = []
	for i in 35:
		many_lines.append("Modifier line %d: +%.1f%% cultivation rate from spiritual vein resonance" % [i + 1, float(i + 1) * 1.5])
	layer.chain.open_keyboard("tall_tip", {
		"title": "Cultivation Rate Breakdown",
		"fact": "+184.0 / season",
		"summary": "Total spiritual qi intake per season.",
		"body": ["Governed by ", {"text": "linh lực", "key": "linh_luc"}, " and local vein quality."],
		"lines": many_lines,
		"wiki": "tu_vi",
	})
	layer._sync()
	layer._place_all()
	var card: Control = layer.view(0)
	assert_true(card != null, "tall tooltip card built")
	var max_usable_h: float = 720.0 - TooltipLayer.TOP_BAR_SAFE_Y - 16.0
	assert_true(card.size.y <= max_usable_h + 1.0,
		"tall 720p tooltip height (%.1f) capped <= usable height (%.1f)" % [card.size.y, max_usable_h])
	assert_true(card.global_position.y >= TooltipLayer.TOP_BAR_SAFE_Y, "card top clears Z1")
	assert_true(card.global_position.y + card.size.y <= 720.0 - 16.0 + 1.0, "card bottom stays inside 720p viewport")
	var scroll: ScrollContainer = card.find_child("BodyScroll", true, false) as ScrollContainer
	assert_true(scroll != null, "BodyScroll container wraps body and lines")
	assert_eq(scroll.vertical_scroll_mode, ScrollContainer.SCROLL_MODE_AUTO, "overflowing tooltip enables vertical scroll")
	var wiki_btn: Button = card.find_child("WikiButton", true, false) as Button
	assert_true(wiki_btn != null, "Open in wiki button exists")
	assert_false(scroll.is_ancestor_of(wiki_btn), "Open in wiki stays pinned outside scroll so it never clips off-screen")

	# Compact tooltip that already fits stays unscrollable and compact.
	layer.close_all()
	layer._root_source = src
	layer.chain.open_keyboard("short_tip", {
		"title": "Spirit Stones",
		"fact": "Held: 42",
		"summary": "The only money.",
		"lines": ["Base upkeep: 0"],
		"wiki": "linh_thach",
	})
	layer._sync()
	layer._place_all()
	var short_card: Control = layer.view(0)
	var short_scroll: ScrollContainer = short_card.find_child("BodyScroll", true, false) as ScrollContainer
	assert_eq(short_scroll.vertical_scroll_mode, ScrollContainer.SCROLL_MODE_DISABLED,
		"compact tooltip that fits keeps scroll disabled")
	assert_true(short_card.size.y < 320.0, "compact tooltip stays compact (%.1f)" % short_card.size.y)


func test_deep_nested_tooltips_cascade_offset_on_narrow_viewport_preserving_parent_headers() -> void:
	# Direct _beside check on narrow 1280x720 usable area (width 1248 < 1450) when level 4 clamps leftward onto level 2.
	var area := Rect2(Vector2(16.0, 74.0), Vector2(1248.0, 630.0))
	var sz := Vector2(340.0, 180.0)
	var r0 := Rect2(Vector2(178.0, 74.0), sz)
	var r1 := Rect2(Vector2(524.0, 74.0), sz)
	var r2 := Rect2(Vector2(870.0, 74.0), sz)
	var p3: Vector2 = TooltipLayer._beside(r2, sz, area, false, [r0, r1, r2])
	assert_near(p3.x, 524.0 + TooltipLayer.CASCADE_STEP_X, 0.5,
		"clamped level-4 tooltip cascades +24 px horizontally over level 2 (got %.1f)" % p3.x)
	assert_near(p3.y, 74.0 + TooltipLayer.CASCADE_STEP_Y, 0.5,
		"clamped level-4 tooltip cascades +28 px vertically so level 2 header stays clickable (got %.1f)" % p3.y)

	# Ultra-narrow area where neither right nor left fits: clamped child still cascades (+24, +28) from anchor.
	var tight := Rect2(Vector2(16.0, 74.0), Vector2(680.0, 630.0))
	var mid := Rect2(Vector2(200.0, 74.0), sz)
	var clamped: Vector2 = TooltipLayer._beside(mid, sz, tight, false, [mid])
	assert_near(clamped.x, 200.0 + TooltipLayer.CASCADE_STEP_X, 0.5, "ultra-narrow clamp offsets +24 px X")
	assert_near(clamped.y, 74.0 + TooltipLayer.CASCADE_STEP_Y, 0.5, "ultra-narrow clamp offsets +28 px Y")

	# Live 5-level chain at 1280x720: every card fits inside viewport and no deep child covers an ancestor's header.
	var layer: TooltipLayer = auto_free(TooltipLayer.new())
	layer.set_anchors_preset(Control.PRESET_TOP_LEFT)
	layer.size = Vector2(1280, 720)
	layer.chain.resolve = func(key: String) -> Dictionary:
		var next_i: int = int(key.substr(1)) + 1
		return {
			"id": key,
			"title": "Term " + key,
			"summary": "Summary for " + key,
			"body": ["See ", {"text": "next", "key": "t%d" % next_i}],
		}
	add_child(layer)
	var src: Control = auto_free(Control.new())
	src.position = Vector2(28, 16)
	src.size = Vector2(144, 56)
	add_child(src)
	layer._root_source = src
	layer.chain.open_keyboard("root", {
		"id": "t0",
		"title": "Term t0",
		"summary": "Root summary",
		"body": ["See ", {"text": "next", "key": "t1"}],
	})
	for lvl in 4:
		layer.chain.press_word(lvl, "t%d" % (lvl + 1), true)
	layer._sync()
	layer._place_all()
	assert_eq(layer.chain.levels.size(), 5, "5-level chain opened")
	for i in 5:
		var vi: Control = layer.view(i)
		var ri := Rect2(vi.global_position, vi.size)
		assert_true(area.encloses(ri.grow(-0.5)), "level %d stays inside 720p usable bounds" % i)
		for j in i:
			var vj: Control = layer.view(j)
			var hdr := Rect2(vj.global_position, Vector2(vj.size.x, minf(vj.size.y, TooltipLayer.CASCADE_STEP_Y)))
			assert_false(hdr.intersects(ri),
				"level %d (%s) leaves ancestor level %d header (%s) visible and clickable" % [i, str(ri), j, str(hdr)])


func test_place_all_preserves_keyboard_focus_on_link_inside_body_scroll() -> void:
	var layer: TooltipLayer = auto_free(TooltipLayer.new())
	layer.set_anchors_preset(Control.PRESET_TOP_LEFT)
	layer.size = Vector2(1280, 720)
	add_child(layer)
	var src: Control = auto_free(Control.new())
	src.position = Vector2(28, 16)
	src.size = Vector2(144, 56)
	add_child(src)
	layer._root_source = src
	layer.chain.open_keyboard("stones", {
		"title": "Spirit stones (linh thạch)",
		"fact": "Held: 30",
		"summary": "The only money.",
		"body": ["Pays for ", {"text": "cultivation", "key": "tu_vi"}, " and ", {"text": "lifespan", "key": "tho_nguyen"}, "."],
		"wiki": "linh_thach",
	})
	layer._sync()
	var card: Control = layer.view(0)
	var scroll: ScrollContainer = card.find_child("BodyScroll", true, false) as ScrollContainer
	var ws: Array = layer.words(0)
	assert_true(scroll != null and not ws.is_empty(), "BodyScroll and LinkButton exist")
	var link_btn: LinkButton = ws[0] as LinkButton
	assert_true(scroll.is_ancestor_of(link_btn), "LinkButton lives inside BodyScroll")
	link_btn.grab_focus()
	assert_eq(get_viewport().gui_get_focus_owner(), link_btn, "LinkButton holds focus before _place_all")
	for _frame in 5:
		layer._place_all()
		assert_eq(get_viewport().gui_get_focus_owner(), link_btn, "repeated _place_all preserves keyboard focus on LinkButton")
	await get_tree().process_frame
	layer._place_all()
	assert_eq(get_viewport().gui_get_focus_owner(), link_btn, "keyboard focus survives across frames and _place_all")


func test_fighter_card_view_builds_all_sections_and_graceful_fallbacks() -> void:
	var layer: TooltipLayer = auto_free(TooltipLayer.new())
	layer.set_anchors_preset(Control.PRESET_TOP_LEFT)
	layer.size = Vector2(1920, 1080)
	add_child(layer)
	layer.chain.open_keyboard("fighter:A", {
		"id": "fighter:A",
		"title": "Vô Danh",
		"fact": "Luyện Khí Hậu kỳ",
		"fighter_card": {
			"hp_cur": 65.0,
			"hp_max": 100.0,
			"qi_cur": 32.0,
			"qi_max": 50.0,
			"reserved_pct": 20.0,
			"side": "A",
			"is_player": true,
			"name": "Vô Danh",
			"realm": "Luyện Khí Hậu kỳ",
			"sect_name": "Thanh Vân Tông",
			"power": "power 142",
			"portrait": {},
			"roots": "Dual root: Kim 72, Lôi 58",
			"roots_grade": "Dual Root",
			"roots_list": [
				{"id": "kim", "label": "Kim", "purity": 72.0, "variant": false},
				{"id": "loi", "label": "Lôi", "purity": 58.5, "variant": true},
			],
			"ward_pts": 80.0,
			"ward_layer": 1.25,
			"drain": 4.0,
			"body_shield_val": "15 (15%)",
			"block": 12.0,
			"evade": 0.08,
			"crit": 0.15,
			"crit_mult": 1.75,
			"divine_sense": 1.15,
			"resist": {"fire": 18.0, "cold": 12.0},
			"soul_res": 5.0,
			"techniques": ["Thanh Vân Kiếm Quyết", "Liệt Hỏa Công"],
			"formation_label": "Long Serpent Line · laid 100 %",
			"colourblind": false,
		},
	})
	layer._sync()
	layer._place_all()
	var card: Control = layer.view(0)
	assert_true(card != null, "fighter dossier card built")
	assert_true(card.custom_minimum_size.x >= FighterCardView.MIN_WIDTH, "card width >= 404 px")
	for node_name in [
		"FighterCardHeader",
		"FighterLinhCanSection",
		"FighterVitalsGrid",
		"FighterStatsStrip",
		"FighterResistSection",
		"FighterTechniquesSection",
		"FighterCardFooter",
	]:
		assert_true(card.find_child(node_name, true, false) != null, "fighter card builds %s" % node_name)
	var roots_flow: HFlowContainer = card.find_child("FighterRootsFlow", true, false) as HFlowContainer
	assert_true(roots_flow != null and roots_flow.get_child_count() == 2, "renders 2 Art Bible §7.5 element chips")
	var power_lbl: Label = card.find_child("FighterPowerLabel", true, false) as Label
	assert_true(power_lbl != null and power_lbl.text == "Power 142", "normalizes power pill without duplicate prefix: %s" % (power_lbl.text if power_lbl != null else ""))
	var lock_badge: Control = card.find_child("LockBadge", true, false) as Control
	assert_true(lock_badge != null and lock_badge.visible, "keyboard-opened fighter card shows Locked badge")
	var tech_lbl: Label = card.find_child("FighterTechniquesList", true, false) as Label
	assert_true(tech_lbl != null and tech_lbl.text == "Thanh Vân Kiếm Quyết · Liệt Hỏa Công", "joins techniques with middle dot")

	# Graceful fallback when roots_list, techniques, resist, and sect_name are absent
	layer.close_all()
	layer.chain.open_keyboard("fighter:B", {
		"id": "fighter:B",
		"title": "Khâu Phục Linh",
		"fighter_card": {
			"hp_cur": 200.0,
			"hp_max": 200.0,
			"qi_cur": 80.0,
			"qi_max": 80.0,
			"reserved_pct": 0.0,
			"side": "B",
			"is_player": false,
			"name": "Khâu Phục Linh",
			"realm": "Trúc Cơ Trung kỳ",
			"sect_name": "",
			"power": "",
			"portrait": {},
			"roots": "Single root: Mộc 86",
			"roots_grade": "",
			"roots_list": [],
			"ward_pts": 0.0,
			"ward_layer": 1.0,
			"drain": 0.0,
			"body_shield_val": "",
			"block": 0.0,
			"evade": 0.0,
			"crit": 0.05,
			"crit_mult": 1.7,
			"divine_sense": 1.0,
			"resist": {},
			"soul_res": 0.0,
			"techniques": [],
			"formation_label": "",
			"colourblind": true,
		},
	})
	layer._sync()
	layer._place_all()
	var fb_card: Control = layer.view(0)
	assert_true(fb_card != null, "fallback fighter dossier card built")
	assert_true(fb_card.find_child("FighterRootsFlow", true, false) == null, "omits chip flow when roots_list is empty")
	var roots_fb: Label = fb_card.find_child("FighterRootsFallback", true, false) as Label
	assert_true(roots_fb != null and roots_fb.text == "Single root: Mộc 86", "falls back to roots string when roots_list is empty")
	assert_true(fb_card.find_child("FighterTechniquesSection", true, false) == null, "omits techniques section when techniques is empty")
	assert_true(fb_card.find_child("FighterResistNone", true, false) != null, "shows 'None by type' when resist is empty")
	var sect_lbl: Label = fb_card.find_child("FighterSectLabel", true, false) as Label
	assert_true(sect_lbl != null and sect_lbl.text == "Rogue Cultivator", "falls back to Rogue Cultivator when sect_name is empty")
	assert_true(fb_card.find_child("FighterPowerPill", true, false) == null, "omits power pill when power is empty")


func _push_mouse_motion(vp: Viewport, pos: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = pos
	mm.global_position = pos
	vp.push_input(mm)


func _push_mouse_click(vp: Viewport, pos: Vector2, button: int = MOUSE_BUTTON_LEFT) -> void:
	var dn := InputEventMouseButton.new()
	dn.button_index = button
	dn.pressed = true
	dn.position = pos
	dn.global_position = pos
	vp.push_input(dn)
	var up := InputEventMouseButton.new()
	up.button_index = button
	up.pressed = false
	up.position = pos
	up.global_position = pos
	vp.push_input(up)


func test_clickable_non_button_left_click_closes_tooltip_without_locking_or_swallowing() -> void:
	var svp: SubViewport = auto_free(SubViewport.new())
	svp.size = Vector2i(1280, 720)
	svp.handle_input_locally = true
	svp.gui_disable_input = false
	add_child(svp)
	svp.notification(Viewport.NOTIFICATION_VP_MOUSE_ENTER)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	svp.add_child(root)

	# Clickable non-BaseButton control (same shape as MapView) with dynamic tip text.
	var clickable_ctrl := Control.new()
	clickable_ctrl.position = Vector2(40, 120)
	clickable_ctrl.size = Vector2(360, 240)
	clickable_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
	TooltipLayer.set_tip(clickable_ctrl, "Province A")
	TooltipLayer.set_clickable(clickable_ctrl, true)
	root.add_child(clickable_ctrl)

	# Plain non-clickable non-BaseButton control (text/label readout) to verify click-to-lock still works there.
	var static_ctrl := Control.new()
	static_ctrl.position = Vector2(460, 120)
	static_ctrl.size = Vector2(200, 120)
	static_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
	TooltipLayer.set_tip(static_ctrl, "Static Readout")
	root.add_child(static_ctrl)

	var layer := TooltipLayer.new()
	layer.chain.configure({
		"tooltip_delay": 0.3,
		"tooltip_lock_delay": 1.0,
		"tooltip_close_grace": 0.3,
		"tooltip_lock": ["timer", "middle", "click"],
	})
	root.add_child(layer)

	var clicks: Array[String] = []
	var middle_clicks: Array[int] = []
	clickable_ctrl.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed:
			var mb := ev as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				clicks.append(str(clickable_ctrl.get_meta(TooltipLayer.META, "")))
				clickable_ctrl.accept_event()
			elif mb.button_index == MOUSE_BUTTON_MIDDLE:
				middle_clicks.append(1)
				clickable_ctrl.accept_event())

	await get_tree().process_frame
	var p_a := Vector2(120, 200)
	var p_b := Vector2(280, 220)

	# 1. Hover clickable non-BaseButton until its unlocked tooltip opens, then left-click it.
	_push_mouse_motion(svp, p_a)
	await get_tree().process_frame
	assert_eq(svp.gui_get_hovered_control(), clickable_ctrl, "clickable control hovered")
	layer._process(0.35)
	assert_true(layer.is_open(), "hover tooltip opens on clickable non-BaseButton")
	assert_false(layer.chain.is_locked(), "hover tooltip starts unlocked")

	_push_mouse_click(svp, p_a, MOUSE_BUTTON_LEFT)
	await get_tree().process_frame
	assert_false(layer.is_open(), "left-clicking clickable non-BaseButton closes unlocked tooltip")
	assert_false(layer.chain.is_locked(), "left-clicking clickable non-BaseButton does NOT lock tooltip")
	assert_eq(clicks, ["Province A"], "first left-click reaches clickable control without being swallowed")

	# 2. Switch hovered target to Province B, hover until tooltip opens, then left-click once.
	TooltipLayer.set_tip(clickable_ctrl, "Province B")
	_push_mouse_motion(svp, p_b)
	await get_tree().process_frame
	layer._process(0.35)
	assert_true(layer.is_open() and not layer.chain.is_locked(), "second province tooltip opens unlocked")

	_push_mouse_click(svp, p_b, MOUSE_BUTTON_LEFT)
	await get_tree().process_frame
	assert_false(layer.is_open(), "second province tooltip closes cleanly on click")
	assert_eq(clicks, ["Province A", "Province B"], "subsequent click on a different province opens on the very first click")

	# 3. Middle-click locking remains 100% intact on clickable non-BaseButton controls.
	_push_mouse_motion(svp, p_b)
	await get_tree().process_frame
	layer._process(0.35)
	assert_true(layer.is_open() and not layer.chain.is_locked(), "tooltip reopened before middle-click check")
	_push_mouse_click(svp, p_b, MOUSE_BUTTON_MIDDLE)
	await get_tree().process_frame
	assert_true(layer.is_open() and layer.chain.is_locked(), "middle-click still locks tooltip on clickable control")
	assert_eq(middle_clicks.size(), 0, "middle-click lock consumes the middle-click press")
	layer.close_all()

	# 4. Non-clickable Control without TooltipLayer.set_clickable keeps left-click-to-lock behavior.
	var p_static := Vector2(540, 170)
	_push_mouse_motion(svp, p_static)
	await get_tree().process_frame
	layer._process(0.35)
	assert_true(layer.is_open() and not layer.chain.is_locked(), "static control tooltip opens unlocked")
	_push_mouse_click(svp, p_static, MOUSE_BUTTON_LEFT)
	await get_tree().process_frame
	assert_true(layer.is_open() and layer.chain.is_locked(), "non-clickable control still locks on left-click")

	# 5. set_clickable(ctrl, false) cleanly removes the metadata flag.
	TooltipLayer.set_clickable(clickable_ctrl, false)
	assert_false(clickable_ctrl.has_meta(TooltipLayer.CLICKABLE_META), "set_clickable(false) removes metadata")
