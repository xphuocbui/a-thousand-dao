extends DaoTestSuite
## TextPanel (Rosewood & Brass illustrated Z6 panel): verifies Place Details (hero banner, brass cartouche fallback,
## recessed parchment cards with 1px sepia #7A5C38 hairlines, links, [Locked] badges, CommitButton primary action),
## Market (spirit stones header, buy/sell good cards, scarcity/price badges, trade signals), People Here (portrait
## medallions, high-contrast cinnabar/ink name links, realm/sect/stance badges, Inspect/Practice fight/Pin actions),
## legacy open_panel compatibility, visible antique-brass scrollbar (no ScrollCue fade), compact 720p layout, and
## zero raw OS lock/warning emoji.


static func _dummy_texture(w: int = 128, h: int = 96, col: Color = Color("#6B4E2E")) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(col)
	return ImageTexture.create_from_image(img)


func _make_panel() -> TextPanel:
	var p: TextPanel = auto_free(TextPanel.new())
	add_child(p)
	return p


static func _all_visible_text(node: Node) -> String:
	var parts: PackedStringArray = []
	for c in node.find_children("*", "", true, false):
		if c is Label:
			parts.append((c as Label).text)
		elif c is Button:
			parts.append((c as Button).text)
		elif c is LinkButton:
			parts.append((c as LinkButton).text)
		elif c is RichTextLabel:
			parts.append((c as RichTextLabel).get_parsed_text())
	return "\n".join(parts)


static func _wcag_luminance(c: Color) -> float:
	var lin := func(v: float) -> float:
		return v / 12.92 if v <= 0.04045 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * lin.call(c.r) + 0.7152 * lin.call(c.g) + 0.0722 * lin.call(c.b)


func test_place_details_banner_recessed_cards_links_and_travel_signal() -> void:
	var p := _make_panel()
	var travel_ids: Array = []
	var action_events: Array = []
	var link_events: Array = []
	p.travel_requested.connect(func(pid: String): travel_ids.append(pid))
	p.action_requested.connect(func(act: String, args: Array): action_events.append([act, args]))
	p.link_activated.connect(func(kind: String, tid: String): link_events.append([kind, tid]))

	var hero := _dummy_texture(320, 180, Color("#4D5C43"))
	p.open_place_details({
		"id": "p_tung_ha",
		"name": "Tùng Hạ Thị",
		"name_han": "松下市",
		"gloss": "Under-Pine Market",
		"kind": "market",
		"region": "Tùng Đào",
		"region_id": "r_tung_dao",
		"holder": "Tùng Đào Cung",
		"holder_id": "s_tung_dao",
		"overview": "A lively roadside market sheltered beneath ancient pines.",
		"density": 1.15,
		"land_match": 1.08,
		"danger": 2,
		"biome": "temperate_forest",
		"tile": [42, 77],
		"climate": "19.5 C, 1180 mm a year",
		"route_seasons": 1.5,
		"route_hops": 3,
		"teleport_fee": 50,
		"here": false,
		"locked": false,
	}, null, hero)

	assert_true(p.visible)
	assert_eq(p.mode(), "place")
	assert_true(p.find_child("PlaceBanner", true, false) != null, "renders hero illustration banner when image exists")
	assert_true(p.find_child("BannerPlate", true, false) != null, "banner carries brass-framed cartouche plate")
	assert_true(p.find_child("PlaceCartouche", true, false) == null, "no duplicate cartouche when banner is shown")

	var ov_card := p.find_child("OverviewCard", true, false) as PanelContainer
	var st_card := p.find_child("StatsCard", true, false) as PanelContainer
	assert_true(ov_card != null and st_card != null, "recessed parchment overview and stats cards exist")
	var ov_sb := ov_card.get_theme_stylebox("panel") as StyleBoxFlat
	var st_sb := st_card.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(ov_sb.border_color, Color("#7A5C38"), "overview card uses 1px sepia hairline #7A5C38")
	assert_eq(st_sb.border_color, Color("#7A5C38"), "stats card uses 1px sepia hairline #7A5C38")

	# High-contrast holder link emits link_activated.
	var holder_link := p.find_child("HolderPill_Link", true, false) as LinkButton
	assert_true(holder_link != null, "holder pill renders clickable link")
	holder_link.pressed.emit()
	assert_eq(link_events, [["sect", "s_tung_dao"]])

	# Primary CommitButton emits travel_requested and action_requested.
	var primary := p.find_child("PrimaryActionButton", true, false) as Button
	assert_true(primary != null)
	assert_eq(primary.theme_type_variation, &"CommitButton", "primary action uses CommitButton variation")
	assert_false(primary.disabled)
	primary.pressed.emit()
	assert_eq(travel_ids, ["p_tung_ha"])
	assert_eq(action_events, [["travel", ["p_tung_ha"]]])


func test_place_details_cartouche_fallback_and_locked_badge_without_emoji() -> void:
	var p := _make_panel()
	p.open_place_details({
		"id": "p_peak",
		"name": "Thanh Phong Đỉnh",
		"kind": "peak",
		"region": "Tùng Đào",
		"holder": "Lạc Hà Tông",
		"overview": "⚠️ Steep stone steps 🔒 closed during the storm.",
		"danger": 4,
		"locked": true,
		"lock_reason": "Wait for the active event first.",
	}, null, null)

	assert_true(p.find_child("PlaceBanner", true, false) == null)
	assert_true(p.find_child("PlaceCartouche", true, false) != null, "falls back to brass-accented cartouche without art")
	assert_true(p.find_child("HeaderLockedBadge", true, false) != null)
	assert_true(p.find_child("PlaceLockedBadge", true, false) != null)
	assert_true(p.is_locked())

	var primary := p.find_child("PrimaryActionButton", true, false) as Button
	assert_true(primary.disabled, "primary action disabled while locked")
	assert_true(primary.text.contains("[Locked]"), primary.text)

	var all_txt := _all_visible_text(p)
	assert_false(all_txt.contains("🔒"), "zero raw OS lock emoji")
	assert_false(all_txt.contains("⚠"), "zero raw OS warning emoji")
	assert_true(all_txt.contains("[Warning]"), "warning emoji sanitized to themed tag")
	assert_true(all_txt.contains("[Locked]"), "locked badge present")


func test_legacy_open_panel_place_details_and_close_returns_focus() -> void:
	var opener: Button = auto_free(Button.new())
	add_child(opener)
	var p := _make_panel()
	var closed_count: Array = [0]
	p.closed.connect(func(): closed_count[0] += 1)

	var lines := [
		"Bình Thủy Môn — minor seat",
		"",
		"Stone pavilions perched over quiet mist.",
		"",
		"  Land: coastal forest (tile 12,34), land density 1.25, shares Mộc 25, Thủy 30",
		"  Climate: 18.2 C, 1300 mm a year",
		"  Density for you: 1.38 (place 1.25); land match for you: x1.090",
	]
	p.open_panel("Place", lines, opener, null)

	assert_true(p.visible)
	assert_eq(p.mode(), "place")
	assert_eq(p.title_text(), "Bình Thủy Môn")
	assert_true(p.body_text().contains("Stone pavilions perched over quiet mist."))
	assert_true(p.body_text().contains("coastal forest"))

	p.close_panel()
	assert_false(p.visible)
	assert_eq(closed_count[0], 1)
	# Calling close_panel again while hidden is a safe no-op.
	p.close_panel()
	assert_eq(closed_count[0], 1)


func test_market_header_good_cards_scarcity_badges_and_trade_signals() -> void:
	var p := _make_panel()
	var trades: Array = []
	var actions: Array = []
	p.trade_requested.connect(func(act: String, iid: String, qty: int): trades.append([act, iid, qty]))
	p.action_requested.connect(func(act: String, args: Array): actions.append([act, args]))

	p.open_market({
		"title": "Market",
		"place_name": "Tùng Hạ Thị",
		"trader": "Master Trần's Hall",
		"spirit_stones": 1240,
		"buy_goods": [
			{
				"id": "herb_1",
				"name": "Thanh Linh Thảo",
				"grade": "Wood · 25y",
				"scarcity": "Abundant",
				"price_tag": "Fair",
				"qty": 4,
				"price": 120,
				"detail": "Qi refinement herb, E 1.45",
			},
			{
				"id": "pill_rare",
				"name": "Trúc Cơ Đan",
				"grade": "Tier 2",
				"scarcity": "Rare",
				"price_tag": "High",
				"qty": 1,
				"price": 2500,
				"detail": "Breakthrough pill",
			},
		],
		"sell_goods": [
			{
				"id": "ore_bag",
				"name": "Huyền Thiết Quặng",
				"grade": "Metal",
				"scarcity": "Scarce",
				"qty": 3,
				"price": 85,
				"detail": "Refined iron ore",
			},
		],
	})

	assert_eq(p.mode(), "market")
	var stones_lbl := p.find_child("SpiritStonesLabel", true, false) as Label
	assert_true(stones_lbl != null and stones_lbl.text.contains("1,240"), "header formats spirit stones")
	var ctx_lbl := p.find_child("TraderContextLabel", true, false) as Label
	assert_true(ctx_lbl != null and ctx_lbl.text.contains("Master Trần's Hall"))

	var buy_well := p.find_child("MarketBuyWell", true, false) as PanelContainer
	var sell_well := p.find_child("MarketSellWell", true, false) as PanelContainer
	assert_true(buy_well != null and sell_well != null)
	assert_eq((buy_well.get_theme_stylebox("panel") as StyleBoxFlat).border_color, Color("#7A5C38"))

	var buy_btn := p.find_child("TradeButton_buy_herb_1", true, false) as Button
	var exp_btn := p.find_child("TradeButton_buy_pill_rare", true, false) as Button
	var sell_btn := p.find_child("TradeButton_sell_ore_bag", true, false) as Button
	assert_true(buy_btn != null and not buy_btn.disabled, "affordable good can be bought")
	assert_true(exp_btn != null and exp_btn.disabled, "unaffordable good disables Buy button")
	assert_true(sell_btn != null and not sell_btn.disabled, "bag good can be sold")

	buy_btn.pressed.emit()
	sell_btn.pressed.emit()
	assert_eq(trades, [["buy", "herb_1", 1], ["sell", "ore_bag", 1]])
	assert_eq(actions, [["buy", ["herb_1", 1]], ["sell", ["ore_bag", 1]]])


func test_legacy_open_panel_market_parses_stock_lines_cleanly() -> void:
	var p := _make_panel()
	p.open_panel("Market", [
		"The trade window is not in the greybox yet.",
		"",
		"Hồi Nguyên Đan x3 (phẩm 2)",
		"Linh Thảo [Mộc] 10.0 năm, E 1.25",
	])
	assert_eq(p.mode(), "market")
	assert_true(p.find_child("MarketNoticeCard", true, false) != null)
	assert_true(p.find_child("GoodCard_stock_0", true, false) != null)
	assert_true(p.find_child("GoodCard_stock_1", true, false) != null)
	var txt := p.body_text()
	assert_true(txt.contains("Hồi Nguyên Đan") and txt.contains("Qty 3"))
	assert_true(txt.contains("Linh Thảo") and txt.contains("Mộc"))


func test_people_here_medallion_high_contrast_link_badges_and_actions() -> void:
	var p := _make_panel()
	var inspected: Array = []
	var fights: Array = []
	var pins: Array = []
	var links: Array = []
	p.person_requested.connect(func(pid: String): inspected.append(pid))
	p.practice_fight_requested.connect(func(pid: String): fights.append(pid))
	p.pin_toggled.connect(func(pid: String, on: bool): pins.append([pid, on]))
	p.link_activated.connect(func(k: String, tid: String): links.append([k, tid]))

	var face := _dummy_texture(64, 64, Color("#8C6A4A"))
	p.open_people_here({
		"title": "People here",
		"place_name": "Tùng Hạ Thị",
		"people": [
			{
				"id": "npc_lin",
				"name": "Lâm Thanh",
				"realm_label": "Trúc Cơ trung kỳ",
				"sect": "Tùng Đào Cung",
				"sect_id": "s_tung_dao",
				"stance": "Friendly",
				"met": true,
				"pinned": false,
				"portrait": face,
			},
			{
				"id": "npc_stranger",
				"name": "Hắc Y Khách",
				"realm_label": "Luyện Khí hậu kỳ",
				"stance": "Wary",
				"met": false,
				"pinned": true,
			},
		],
	})

	assert_eq(p.mode(), "people")
	assert_true(p.find_child("PersonPortrait_npc_lin", true, false) != null, "shows portrait medallion when available")
	assert_true(p.find_child("PersonPortrait_npc_stranger", true, false) == null, "omits medallion cleanly when unavailable")

	# Verify high-contrast name link color against recessed card parchment (WCAG AA >= 4.5:1).
	var name_link := p.find_child("NameLink_npc_lin", true, false) as LinkButton
	assert_true(name_link != null)
	var fg: Color = name_link.get_theme_color("font_color")
	var bg: Color = TextPanel.CARD_BG
	var contrast: float = (maxf(_wcag_luminance(bg), _wcag_luminance(fg)) + 0.05) / (minf(_wcag_luminance(bg), _wcag_luminance(fg)) + 0.05)
	assert_true(contrast >= 4.5, "name link contrast on parchment must be >= 4.5, got %.2f" % contrast)

	name_link.pressed.emit()
	var inspect_btn := p.find_child("InspectButton_npc_lin", true, false) as Button
	var fight_btn := p.find_child("FightButton_npc_lin", true, false) as Button
	var pin_btn := p.find_child("PinButton_npc_lin", true, false) as Button
	assert_true(inspect_btn != null and fight_btn != null and pin_btn != null)

	inspect_btn.pressed.emit()
	fight_btn.pressed.emit()
	pin_btn.button_pressed = true
	assert_eq(inspected, ["npc_lin", "npc_lin"])
	assert_eq(fights, ["npc_lin"])
	assert_eq(pins, [["npc_lin", true]])
	assert_eq(pin_btn.text, "Pinned")
	assert_eq(links, [["person", "npc_lin"]])


func test_compact_720p_mode_tightens_spacing_and_scrollbar_has_no_scroll_cue() -> void:
	var p := _make_panel()
	p.open_people_here([
		{"id": "p1", "name": "Trần Hạo", "realm_label": "Luyện Khí tầng 6", "sect": "Bình Thủy Môn", "stance": "Neutral"},
	])
	assert_false(p.compact)
	var root := p.find_child("TextPanelRoot", true, false) as VBoxContainer
	var scroll := p.find_child("BodyScroll", true, false) as ScrollContainer
	assert_true(scroll != null)
	assert_true(p.find_child("ScrollCue", true, false) == null, "no raw ScrollCue fade overlay")

	# Verify visible antique-brass scrollbar styling.
	var vbar := scroll.get_v_scroll_bar()
	var grab := vbar.get_theme_stylebox("grabber") as StyleBoxFlat
	assert_true(grab != null, "scrollbar grabber is explicitly styled")
	assert_eq(grab.bg_color, TextPanel.SCROLL_THUMB, "scrollbar uses antique-brass thumb")
	assert_eq(grab.border_color, Illustrated.BRASS, "scrollbar thumb has brass rim")

	var normal_sep: int = root.get_theme_constant("separation")
	p.compact = true
	assert_true(p.compact)
	assert_true(root.get_theme_constant("separation") < normal_sep, "compact mode tightens outer separation")
	var fight_btn := p.find_child("FightButton_p1", true, false) as Button
	assert_true(fight_btn != null and fight_btn.text == "Spar", "compact mode uses compact action label")
	assert_true(scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_SHOW_NEVER, "never overflows horizontally")

	# Verify zero raw OS emoji across People Here locked view as well.
	p.open_people_here({"title": "People here", "locked": true, "people": [{"id": "p1", "name": "🔒 Guard", "realm_label": "Kim Đan"}]})
	var txt := _all_visible_text(p)
	assert_false(txt.contains("🔒"))
	assert_false(txt.contains("⚠"))
	assert_true(txt.contains("[Locked]"))


func test_market_locked_state_legacy_people_generic_text_and_720p_fit() -> void:
	var p := _make_panel()
	p.compact = true
	p.size = Vector2(406, 520)

	# Market locked view: disables Buy/Sell with [Locked] badge, zero raw OS emoji, fits 720p Z6 width (<= 406px).
	p.open_market({
		"place_name": "Tùng Hạ Thị",
		"trader": "⚠️ Night Stall",
		"spirit_stones": 500,
		"locked": true,
		"buy_goods": [{"id": "g1", "name": "🔒 Sealed Scroll", "scarcity": "Rare", "price_tag": "High", "qty": 2, "price": 100}],
	})
	var buy_btn := p.find_child("TradeButton_buy_g1", true, false) as Button
	assert_true(buy_btn != null and buy_btn.disabled)
	assert_true(buy_btn.text.contains("[Locked]"))
	var mkt_txt := _all_visible_text(p)
	assert_false(mkt_txt.contains("🔒"))
	assert_false(mkt_txt.contains("⚠"))
	assert_true(p.get_combined_minimum_size().x <= 406.0, "Market compact min width fits 720p Z6 panel: %.1f" % p.get_combined_minimum_size().x)

	# Legacy People here with parsed person lines & resize notification safety.
	p.open_panel("People here", ["Lâm Thanh · Trúc Cơ sơ kỳ · Tùng Đào Cung", "Khách lạ · Luyện Khí tầng 4 (not met)"])
	assert_eq(p.mode(), "people")
	assert_true(p.find_child("PersonCard_person_0", true, false) != null)
	assert_true(p.find_child("PersonCard_person_1", true, false) != null)
	assert_true(p.get_combined_minimum_size().x <= 406.0, "People Here compact min width fits 720p Z6 panel: %.1f" % p.get_combined_minimum_size().x)

	# Legacy generic text fallback (e.g. missing person record) + safe resize notification.
	p.open_panel("Person", ["No record of this person."])
	assert_eq(p.mode(), "text")
	assert_true(p.body_text().contains("No record of this person."))
	p.notification(Control.NOTIFICATION_RESIZED)
	assert_true(p.get_combined_minimum_size().x <= 406.0)


func test_close_button_chrome_is_30x30_and_scroll_container_has_bottom_padding() -> void:
	var p := _make_panel()
	p.open_panel("Place", ["Bình Thủy Môn — minor seat", "", "Calm harbor beneath misty peaks."])
	var close_btn := p.find_child("CloseButton", true, false) as Button
	assert_true(close_btn != null, "close button exists")
	assert_eq(close_btn.custom_minimum_size, Vector2(30, 30), "close button chrome matches WindowHost 30x30 at 1080p")
	p.compact = true
	assert_eq(close_btn.custom_minimum_size, Vector2(30, 30), "close button chrome stays 30x30 in compact 720p mode")

	var scroll_pad := p.find_child("BodyScrollPad", true, false) as MarginContainer
	assert_true(scroll_pad != null, "scroll bottom padding container exists")
	assert_true(scroll_pad.get_theme_constant("margin_bottom") >= 12, "scroll container has >= 12 px bottom padding")


func test_empty_market_never_duplicates_no_stock_notice() -> void:
	var p := _make_panel()
	p.open_market({
		"title": "Market",
		"place_name": "Tùng Hạ Thị",
		"trader": "Local Exchange",
		"spirit_stones": 30,
		"can_trade": false,
		"notice": "The trade window is not in the greybox yet.\nNo stock seen yet: it appears when you trade here.",
		"buy_goods": [],
	})
	var txt := p.body_text()
	assert_eq(txt.to_lower().count("no stock seen yet"), 1, "open_market renders empty-stock notice only once: %s" % txt)
	assert_true(txt.contains("The trade window is not in the greybox yet."))

	p.open_panel("Market", [
		"The trade window is not in the greybox yet.",
		"",
		"No stock seen yet: it appears when you trade here.",
	])
	var legacy_txt := p.body_text()
	assert_eq(legacy_txt.to_lower().count("no stock seen yet"), 1, "legacy open_panel Market renders empty-stock notice only once: %s" % legacy_txt)


func test_people_here_23_cultivators_scroll_inside_people_well_with_zero_spill() -> void:
	var p := _make_panel()
	var face := _dummy_texture(48, 48, Color("#7A5C38"))
	var people: Array = []
	for i in 23:
		people.append({
			"id": "npc_%02d" % i,
			"name": "Cultivator %02d" % (i + 1),
			"realm_label": "Luyện Khí tầng %d" % ((i % 9) + 1),
			"sect": "Tùng Đào Cung" if i % 2 == 0 else "",
			"sect_id": "s_tung_dao" if i % 2 == 0 else "",
			"stance": "Friendly" if i % 3 == 0 else "Neutral",
			"met": i < 5,
			"pinned": i == 0,
			"portrait": face if i % 2 == 0 else null,
		})

	for cfg in [[false, Vector2(618, 868)], [true, Vector2(406, 508)]]:
		var is_compact: bool = bool(cfg[0])
		var target_size: Vector2 = cfg[1] as Vector2
		p.compact = is_compact
		p.size = target_size
		p.open_people_here({
			"title": "People here",
			"place_name": "Tùng Hạ Thị",
			"people": people,
		})
		var well := p.find_child("PeopleWell", true, false) as PanelContainer
		var scroll := p.find_child("BodyScroll", true, false) as ScrollContainer
		assert_true(well != null and scroll != null, "PeopleWell and BodyScroll exist")
		assert_true(scroll.clip_contents, "BodyScroll clips overflowing person cards")
		assert_eq(scroll.vertical_scroll_mode, ScrollContainer.SCROLL_MODE_AUTO, "BodyScroll scrolls vertically")
		assert_eq(scroll.horizontal_scroll_mode, ScrollContainer.SCROLL_MODE_SHOW_NEVER, "BodyScroll never scrolls horizontally")

		# All 23 people must be rendered inside PeopleWell (no 14-item cap!).
		for i in 23:
			assert_true(well.find_child("PersonCard_npc_%02d" % i, true, false) != null, "renders person %d of 23" % (i + 1))

		var pill := p.find_child("PeopleCountPill", true, false) as PanelContainer
		assert_true(pill != null and _all_visible_text(pill).contains("23"), "header badge shows all 23 people")

		# TextPanel's combined minimum size must stay bounded below panel height (zero spill over Z3/Z4 at 720p & 1080p).
		var min_sz: Vector2 = p.get_combined_minimum_size()
		assert_true(min_sz.y <= target_size.y, "panel min height %.1f must fit within %.1f (compact=%s)" % [min_sz.y, target_size.y, str(is_compact)])
		assert_true(min_sz.x <= target_size.x, "panel min width %.1f must fit within %.1f (compact=%s)" % [min_sz.x, target_size.x, str(is_compact)])
		# PeopleWell content height exceeds panel height, proving vertical scrolling is needed and contained inside BodyScroll.
		assert_true(well.get_combined_minimum_size().y > target_size.y, "23 cards exceed viewport height and scroll inside BodyScroll")


func test_people_here_23_cultivators_opens_at_scroll_top_with_card_1_fully_visible() -> void:
	var p := _make_panel()
	var face := _dummy_texture(48, 48, Color("#7A5C38"))
	var people: Array = []
	for i in 23:
		people.append({
			"id": "npc_%02d" % i,
			"name": "Cultivator %02d" % (i + 1),
			"realm_label": "Luyện Khí tầng %d" % ((i % 9) + 1),
			"sect": "Tùng Đào Cung" if i % 2 == 0 else "",
			"sect_id": "s_tung_dao" if i % 2 == 0 else "",
			"stance": "Friendly" if i % 3 == 0 else "Neutral",
			"met": i < 5,
			"pinned": i == 0,
			"portrait": face if i % 2 == 0 else null,
		})

	for cfg in [[false, Vector2(618, 868)], [true, Vector2(406, 508)]]:
		var is_compact: bool = bool(cfg[0])
		var target_size: Vector2 = cfg[1] as Vector2
		p.compact = is_compact
		p.position = Vector2.ZERO
		p.size = target_size
		p.open_people_here({
			"title": "People here",
			"place_name": "Tùng Hạ Thị",
			"people": people,
		})
		for _f in 4:
			await get_tree().process_frame
		var scroll := p.find_child("BodyScroll", true, false) as ScrollContainer
		var card0 := p.find_child("PersonCard_npc_00", true, false) as PanelContainer
		assert_true(scroll != null and card0 != null, "BodyScroll and card #1 exist (compact=%s)" % str(is_compact))
		assert_eq(scroll.scroll_vertical, 0,
			"People Here opens at scroll_vertical == 0 after deferred focus (got %d, compact=%s)" % [scroll.scroll_vertical, str(is_compact)])
		var scroll_top: float = scroll.global_position.y
		var scroll_bottom: float = scroll_top + scroll.size.y
		var card_top: float = card0.global_position.y
		var card_bottom: float = card_top + card0.size.y
		assert_true(card0.size.y > 0.0, "card #1 has rendered height")
		assert_true(card_top >= scroll_top - 0.5,
			"card #1 top (%.1f) must not be clipped above BodyScroll top (%.1f, compact=%s)" % [card_top, scroll_top, str(is_compact)])
		assert_true(card_bottom <= scroll_bottom + 0.5,
			"card #1 bottom (%.1f) fits completely inside BodyScroll bottom (%.1f, compact=%s)" % [card_bottom, scroll_bottom, str(is_compact)])


