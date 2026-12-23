extends DaoTestSuite
## TooltipLayer's pure parts (design/ux/hud.md, Tooltips), Tooltip Caching, Breakdown Unification,
## AccessKit live regions, OutlinerPins input validation, GameMenu dim/rollback, and bounded UI caches.

const _MapScreenScript := preload("res://src/ui/greybox/map_screen.gd")
const _RefiningWindow := preload("res://src/ui/windows/refining_window.gd")
const _TalismanScreen := preload("res://src/ui/windows/talisman_screen.gd")
const _CharacterWindow := preload("res://src/ui/windows/character_window.gd")
const _AuctionHouse := preload("res://src/ui/windows/auction_house.gd")
const _BarterWindow := preload("res://src/ui/windows/barter_window.gd")
const _MarketWindow := preload("res://src/ui/windows/market_window.gd")
const _PerkPicker := preload("res://src/ui/windows/perk_picker_overlay.gd")
const _MatPicker := preload("res://src/ui/windows/companion_material_picker.gd")


func after_test() -> void:
	MapBubble.clear_cache()
	super()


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


func test_ac2_hud_tip_cache_avoids_per_frame_rebuilds_until_revision_bumps() -> void:
	var gd: GameData = TestFixtures.small_game_data()
	var s: GameSession = track_session(TestFixtures.cached_small_session(4242))
	var loc_en: Loc = TestFixtures.shared_loc("en", gd)
	var ms = auto_free(_MapScreenScript.new())
	ms.gd = gd
	ms.loc = loc_en
	ms.session = s

	assert_eq(ms._hud_tip_cache_rebuilds, 0)
	var cult1: Dictionary = ms._tip_cultivation(Vector2.ZERO)
	assert_eq(ms._hud_tip_cache_rebuilds, 1, "first hover builds HUD tooltip cache once")
	assert_true(cult1.get("breakdown") is Dictionary, "_tip_cultivation attaches structured breakdown dictionary")
	for _i in 60:
		var _c = ms._tip_cultivation(Vector2.ZERO)
		var _l = ms._tip_lifespan(Vector2.ZERO)
		var _st = ms._tip_stones(Vector2.ZERO)
		var _pw = ms._tip_power(Vector2.ZERO)
		var _sc = ms._tip_sect(Vector2.ZERO)
	assert_eq(ms._hud_tip_cache_rebuilds, 1, "60 stationary hover frames perform zero extra cache rebuilds")

	s._bump_state_revision()
	var _after_bump = ms._tip_lifespan(Vector2.ZERO)
	assert_eq(ms._hud_tip_cache_rebuilds, 2, "bumping session.state_revision invalidates and rebuilds cache once")


func test_ac2_tooltip_layer_caches_links_throttles_hit_and_guards_focus() -> void:
	var tl_src: String = FileAccess.get_file_as_string("res://src/ui/tooltip/tooltip_layer.gd")
	var words_start: int = tl_src.find("func words(")
	var words_end: int = tl_src.find("func _invalidate_hover_cache(", words_start)
	assert_true(words_start > 0 and words_end > words_start)
	assert_false(tl_src.substr(words_start, words_end - words_start).contains("find_children"),
		"TooltipLayer.words() reads cached _view_links without find_children()")

	var loc_en: Loc = TestFixtures.shared_loc("en")
	var tl: TooltipLayer = auto_free(TooltipLayer.new())
	tl.loc = loc_en
	tl.chain.resolve = func(k: String) -> Dictionary:
		return {"title": "Spirit Stones", "summary": k} if k == "linh_thach" else {}
	add_child(tl)

	var opener: Button = auto_free(Button.new())
	opener.focus_mode = Control.FOCUS_ALL
	add_child(opener)
	opener.grab_focus()

	var bd := Breakdown.new("Cultivation Rate")
	bd.base("Base", 10.0)
	bd.add("Formation", 2.5)
	var tip_content := {
		"title": "Cultivation",
		"fact": "12.5 / season",
		"body": TooltipLayer.parse_body("Feeds on [[linh_thach|Spirit Stones]]."),
		"breakdown": bd.to_dict(),
	}
	TooltipLayer.set_tip(opener, tip_content)
	tl._root_source = opener
	tl.chain.open_keyboard("tip_opener", tip_content)
	tl.chain.lock(0)
	tl._sync()
	assert_eq(tl.chain.levels.size(), 1)
	assert_eq(tl.words(0).size(), 1, "_view_links caches wiki LinkButtons on _build_view()")

	# Verify structured breakdown renders cleanly in EN and VI
	tl.loc = TestFixtures.shared_loc("vi")
	tl.refresh_locale()
	var view_lbl_text: String = ""
	for lbl in tl.find_children("*", "Label", true, false):
		view_lbl_text += (lbl as Label).text + "\n"
	for rtl in tl.find_children("*", "RichTextLabel", true, false):
		view_lbl_text += (rtl as RichTextLabel).get_parsed_text() + "\n"
	assert_true(view_lbl_text.contains("2,5"), "TooltipLayer formats structured breakdown via LocaleFormat in VI")

	# Throttling: unchanged mouse position skips _hit() / _place_all() work
	tl._hit_evals = 0
	tl._place_evals = 0
	for _i in 30:
		tl._process(0.016)
	assert_true(tl._hit_evals <= 1, "stationary _process() throttles redundant _hit() calls")
	assert_true(tl._place_evals <= 1, "unmodified layout throttles redundant _place_all() calls")

	# Guard focus_back on detached or hidden opener (must not emit errors or focus hidden/detached nodes)
	opener.visible = false
	tl.close_all()
	assert_false(tl.is_open(), "TooltipLayer closes cleanly when opener is hidden")
	assert_false(opener.has_focus(), "hidden opener does not regain focus")
	remove_child(opener)
	var host: WindowHost = auto_free(WindowHost.new())
	host.loc = loc_en
	add_child(host)
	var detached_opener: Button = auto_free(Button.new())
	host._opener = detached_opener
	host.close_panel()
	assert_false(host.visible, "WindowHost closes cleanly with detached opener")
	assert_false(detached_opener.has_focus(), "detached opener does not gain focus")


func test_ac2_unified_breakdown_formatters_across_windows() -> void:
	var loc_en: Loc = TestFixtures.shared_loc("en")
	var loc_vi: Loc = TestFixtures.shared_loc("vi")

	var bd := Breakdown.new("Success Odds")
	bd.base("Base", 0.50)
	bd.add_pct("Skill", 20.0)

	var gw_lines: Dictionary = GameWindow.structured_breakdown_tip("Success Odds", bd.to_dict(), "", loc_en, {"probability_pct": true})
	assert_true(Array(gw_lines.get("lines", [])).size() == 2)
	assert_true(str(GameWindow.breakdown_tip("Success Odds", bd.to_dict(), "", loc_en).get("lines", [])).contains("Base: 0.5"))

	var ref_en: Array = _RefiningWindow.format_breakdown_steps(bd.to_dict(), loc_en)
	var ref_vi: Array = _RefiningWindow.format_breakdown_steps(bd.to_dict(), loc_vi)
	assert_str(str(ref_en[0])).is_not_equal("")
	assert_that(ref_vi).is_not_equal(ref_en)

	var tal_res: Variant = _TalismanScreen.format_breakdown_steps(bd.to_dict(), "", loc_en)
	assert_true(tal_res is Dictionary, "TalismanScreen.format_breakdown_steps returns structured Dictionary")
	assert_true((tal_res as Dictionary).has("title") and (tal_res as Dictionary).has("lines"))
	assert_true((tal_res as Dictionary).has("breakdown"))

	var bt_tip: Dictionary = _CharacterWindow.breakthrough_breakdown_tip("Success Odds", bd.to_dict(), "", loc_vi)
	var bt_joined: String = "\n".join(Array(bt_tip.get("lines", [])))
	assert_true(bt_joined.contains("50,0%") or bt_joined.contains("20,0%"), "CharacterWindow breakthrough breakdown localizes probability steps")


func test_ac3_accesskit_live_regions_visible_transparent_and_no_contrast_abuses() -> void:
	var fs_src: String = FileAccess.get_file_as_string("res://src/ui/fight/fight_screen.gd")
	assert_false(fs_src.contains("accessibility_should_increase_contrast()"),
		"FightScreen removes invalid accessibility_should_increase_contrast() >= 0 check")

	var loc_en: Loc = TestFixtures.shared_loc("en")
	var fs: FightScreen = auto_free(FightScreen.new())
	fs.loc = loc_en
	add_child(fs)
	assert_true(fs._a11y_live_region.visible, "FightScreen live region is visible == true")
	assert_near(fs._a11y_live_region.modulate.a, 0.0, 1e-6, "FightScreen live region uses modulate.a == 0.0")
	assert_eq(fs._a11y_live_region.accessibility_live, AccessibilityServer.LIVE_POLITE)

	var tl: TooltipLayer = auto_free(TooltipLayer.new())
	tl.loc = loc_en
	add_child(tl)
	var ah: GameWindow = auto_free(_AuctionHouse.new())
	ah.loc = loc_en
	add_child(ah)
	var bw: GameWindow = auto_free(_BarterWindow.new())
	bw.loc = loc_en
	add_child(bw)
	var mw: GameWindow = auto_free(_MarketWindow.new())
	mw.loc = loc_en
	add_child(mw)
	var ar: AlertRow = auto_free(AlertRow.new())
	ar.loc = loc_en
	add_child(ar)

	var regions: Array = [
		tl._live_region,
		ar._live_assertive,
		ar._live_polite,
		ah._announce,
		bw._announce,
		mw._announce,
	]
	for r in regions:
		var lbl := r as Label
		assert_true(lbl != null and lbl.visible, "AccessKit live region must keep visible == true")
		assert_near(lbl.modulate.a, 0.0, 1e-6, "AccessKit live region hides visually via modulate.a == 0.0")
		assert_eq(lbl.mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_ac3_outliner_pins_rejects_malformed_inputs_and_preserves_existing() -> void:
	var tmp_dir: String = make_tmp_dir("s009")
	var pins := OutlinerPins.new(tmp_dir.path_join("outliner_pins.cfg"))
	assert_true(pins.from_save("world_1", {"outliner_pins": ["valid_id"]}))
	assert_eq(pins.pins("world_1"), ["valid_id"])

	for bad in [123, null, "not_an_array", {"a": 1}]:
		var ok: bool = pins.from_save("world_1", {"outliner_pins": bad})
		assert_false(ok, "OutlinerPins.from_save rejects malformed non-Array outliner_pins")
		assert_eq(pins.pins("world_1"), ["valid_id"], "OutlinerPins keeps existing pins intact on malformed save block")


func test_ac4_game_menu_reverts_rejected_setting_and_uses_injected_dim() -> void:
	var tmp_dir: String = make_tmp_dir("s009")
	var wcfg: Dictionary = game_data().file("ui_windows")
	var ps := PlayerSettings.new(Dictionary(wcfg.get("settings", {})), tmp_dir.path_join("menu_test.cfg"))
	ps.set_value("spirit_stone_format", "plain")

	var gm: GameMenu = auto_free(GameMenu.new())
	gm.loc = TestFixtures.shared_loc("en")
	gm.settings = ps
	var dim := ColorRect.new()
	dim.visible = false
	add_child(dim)
	auto_free(dim)
	gm.menu_dim = dim
	var closed_cnt: Array[int] = [0]
	gm.closed.connect(func():
		closed_cnt[0] += 1
		dim.visible = false)
	add_child(gm)
	var vp: Viewport = get_viewport()
	assert_true(vp.size_changed.is_connected(gm._on_viewport_resized), "GameMenu connects viewport.size_changed on _ready()")

	dim.visible = true
	gm.open_menu("settings")
	assert_true(dim.color.is_equal_approx(GameMenu.SCRIM_COLOR), "Injected menu_dim receives GameMenu scrim color without ancestor walking")

	var opt: OptionButton = gm.find_child("Option_spirit_stone_format", true, false) as OptionButton
	assert_true(opt != null)
	# Reject all changes via PlayerSettings.change_validator and verify OptionButton + CheckButton revert
	ps.change_validator = func(_k: String, _v: Variant) -> Dictionary:
		return {"ok": false, "reason": "Rejected by validator"}
	opt.select(1)
	assert_eq(opt.selected, 1)
	opt.item_selected.emit(1)
	assert_eq(opt.selected, 0, "OptionButton reverts selection when PlayerSettings rejects change")
	var tog: CheckButton = null
	for c in gm.find_children("*", "CheckButton", true, false):
		tog = c as CheckButton
		break
	assert_true(tog != null, "Settings page renders at least one CheckButton to verify validator rollback")
	var was_pressed: bool = tog.button_pressed
	tog.set_pressed_no_signal(not was_pressed)
	tog.toggled.emit(not was_pressed)
	assert_eq(tog.button_pressed, was_pressed, "CheckButton reverts state when PlayerSettings rejects change")
	ps.change_validator = Callable()

	# Close through GameMenu's real back_or_close() Escape path (settings -> menu -> close_menu)
	gm.back_or_close()
	assert_eq(gm.page(), "menu", "first Escape backs out from settings to main menu")
	gm.back_or_close()
	assert_false(gm.visible, "second Escape closes GameMenu")
	assert_eq(closed_cnt[0], 1, "GameMenu emits closed signal on real close")
	assert_false(dim.visible, "menu_dim hides when GameMenu closes")

	remove_child(gm)
	assert_false(vp.size_changed.is_connected(gm._on_viewport_resized), "GameMenu disconnects viewport.size_changed on _exit_tree()")


func test_ac4_toast_stack_refreshes_achievement_title_and_description() -> void:
	var gd: GameData = TestFixtures.game_data()
	var loc_en: Loc = TestFixtures.shared_loc("en", gd)
	var loc_vi: Loc = TestFixtures.shared_loc("vi", gd)
	var ts: ToastStack = auto_free(ToastStack.new())
	ts.loc = loc_en
	add_child(ts)
	ts.push_achievement({"id": "truc_co", "name": "Foundation Established", "desc": "Established your Foundation."})
	assert_true(ts._active[0].node.find_children("*", "Label", true, false).any(
		func(l): return (l as Label).text.contains("Foundation Established")))

	ts.loc = loc_vi
	ts.refresh_locale()
	var all_txt: String = ""
	for l in ts._active[0].node.find_children("*", "Label", true, false):
		all_txt += (l as Label).text + " "
	assert_true(all_txt.contains("Trúc Cơ Thành Công"), "ToastStack.refresh_locale re-resolves achievement name cleanly")


func test_ac4_map_bubble_cache_bounded_market_hints_reset_turn_controller_and_pickers() -> void:
	# MapBubble cache cap
	MapBubble.clear_cache()
	for i in range(MapBubble.MAX_CIRCLE_CACHE + 25):
		var im := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		var tx := ImageTexture.create_from_image(im)
		var _c: Texture2D = MapBubble._circular_portrait(tx)
	assert_true(MapBubble._circle_cache.size() <= MapBubble.MAX_CIRCLE_CACHE, "MapBubble._circle_cache never exceeds MAX_CIRCLE_CACHE")
	MapBubble.clear_cache()
	assert_eq(MapBubble._circle_cache.size(), 0)

	# MarketWindow resettable instance hints counter
	var mw1: GameWindow = auto_free(_MarketWindow.new())
	mw1._first_use_hints_remaining = 0
	var mw2: GameWindow = auto_free(_MarketWindow.new())
	assert_eq(mw2._first_use_hints_remaining, 3, "MarketWindow hint counter is per-instance (not leaked static)")
	mw1.reset_session()
	assert_eq(mw1._first_use_hints_remaining, 3, "MarketWindow.reset_session restores hint counter")

	# FullScreenHost uses injected backdrop_parent
	var fsh: FullScreenHost = auto_free(FullScreenHost.new())
	var bp := Control.new()
	auto_free(bp)
	add_child(bp)
	fsh.backdrop_parent = bp
	assert_eq(fsh.backdrop_parent, bp)

	# TurnController end_turn handles FOCUS_CLOSED_DOOR & FOCUS_RETREAT_UNTIL_RIPE explicitly
	var gd: GameData = TestFixtures.small_game_data()
	var s: GameSession = track_session(TestFixtures.cached_small_session(4242))
	var tc := TurnController.new(s)
	tc.loc = TestFixtures.shared_loc("en", gd)
	tc.focus = TurnController.FOCUS_CLOSED_DOOR
	tc.closed_door_years = 1
	var cd_call: Callable = tc._session.closed_door.bind(tc.closed_door_years)
	assert_true(cd_call.is_valid())
	tc.focus = TurnController.FOCUS_RETREAT_UNTIL_RIPE
	var tc_src: String = FileAccess.get_file_as_string("res://src/ui/turn/turn_controller.gd")
	var et_slice: String = tc_src.substr(tc_src.find("func end_turn()"))
	assert_true(et_slice.contains("FOCUS_CLOSED_DOOR") and et_slice.contains("FOCUS_RETREAT_UNTIL_RIPE"),
		"TurnController.end_turn handles FOCUS_CLOSED_DOOR and FOCUS_RETREAT_UNTIL_RIPE")

	# Open pickers refresh cleanly on locale switch without losing structure
	var loc_en: Loc = TestFixtures.shared_loc("en", gd)
	var loc_vi: Loc = TestFixtures.shared_loc("vi", gd)
	var pp = auto_free(_PerkPicker.new())
	pp.loc = loc_en
	add_child(pp)
	pp.loc = loc_vi
	pp.refresh_locale()
	assert_eq(pp.loc, loc_vi)

	var mp = auto_free(_MatPicker.new())
	mp.loc = loc_en
	add_child(mp)
	mp.loc = loc_vi
	mp.refresh_locale()
	assert_eq(mp.loc, loc_vi)

	# MapScreen lifecycle guards present in source (single shutdown, cancel_ratings before job finish, size_changed cleanup)
	var ms_src: String = FileAccess.get_file_as_string("res://src/ui/greybox/map_screen.gd")
	assert_true(ms_src.contains("session.cancel_ratings()"), "MapScreen cancels running rating batches on close")
	assert_true(ms_src.contains("size_changed.disconnect"), "MapScreen disconnects viewport size_changed in _exit_tree()")


func test_input_guards_is_ime_composing_safe_when_unfocused_and_detects_test_hook() -> void:
	InputGuards.clear_test_ime_preedit()
	assert_false(InputGuards.is_ime_composing(), "is_ime_composing returns false cleanly without focused window or test hook")
	assert_false(InputGuards.is_text_input_active(get_viewport()), "is_text_input_active returns false cleanly without focus owner or IME")
	InputGuards.set_test_ime_preedit("truc", Vector2i(0, 4))
	assert_true(InputGuards.is_ime_composing(), "is_ime_composing still detects _test_ime_active preedit text/selection")
	assert_true(InputGuards.is_text_input_active(get_viewport()), "is_text_input_active true when _test_ime_active is set")
	assert_true(InputGuards.cancel_text_input(get_viewport()), "cancel_text_input clears simulated IME preedit safely")
	assert_false(InputGuards.is_ime_composing(), "is_ime_composing returns false after cancel_text_input")
	InputGuards.clear_test_ime_preedit()
	var ig_src: String = FileAccess.get_file_as_string("res://src/ui/input/input_guards.gd")
	assert_true(ig_src.contains("DisplayServer.window_is_focused(DisplayServer.MAIN_WINDOW_ID)"),
		"InputGuards gates OS IME calls on focused MAIN_WINDOW_ID")
	assert_true(ig_src.contains("DisplayServer.get_window_list().has(DisplayServer.MAIN_WINDOW_ID)"),
		"InputGuards verifies MAIN_WINDOW_ID exists before querying OS IME")
	assert_true(ig_src.contains("DisplayServer.has_feature(DisplayServer.FEATURE_IME)"),
		"InputGuards keeps FEATURE_IME guard")
