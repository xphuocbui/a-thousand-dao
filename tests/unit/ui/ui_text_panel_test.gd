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
	assert_true(p.body_text().to_lower().contains("coastal forest"))
	assert_true(p.find_child("ElementSpectrumBar", true, false) != null, "legacy open_panel normalizes shares into ElementSpectrumBar")
	assert_true(p.find_child("ElementChip_moc", true, false) != null)
	assert_false(p.body_text().contains("shares Mộc 25"), "legacy raw shares string is promoted to structured widgets")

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


func test_place_banner_unobstructed_16_9_crisp_painting_and_province_link() -> void:
	var p := _make_panel()
	var links: Array = []
	p.link_activated.connect(func(kind: String, tid: String): links.append([kind, tid]))

	# continent_id 11 = Vạn Hác Viện (1536x864 landscape painting in assets/art/places/11.webp).
	var expected_tex: Texture2D = PortraitPicker.place_painting(11)
	assert_true(expected_tex != null, "PortraitPicker.place_painting(11) loads Vạn Hác Viện painting")
	assert_true(expected_tex.get_width() >= 1024 and expected_tex.get_height() >= 576,
		"place painting is high-resolution 16:9 (%dx%d)" % [expected_tex.get_width(), expected_tex.get_height()])

	for is_compact in [false, true]:
		p.compact = is_compact
		p.size = Vector2(406, 540) if is_compact else Vector2(618, 868)
		p.open_place_details({
			"id": "p_van_hac",
			"continent_id": 11,
			"name": "Vạn Hác Viện",
			"name_han": "萬壑院",
			"gloss": "Ten-Thousand-Ravine Academy",
			"kind": "minor_seat",
			"province_id": 42,
			"province_name": "Thâm Tùng Hải",
			"region": "Tùng Đào",
			"holder": "Tùng Đào Cung",
			"holder_id": "s_tung_dao",
			"overview": "Atop a solitary rock spire perches a hexagonal timber pavilion.",
		}, null, null)
		await get_tree().process_frame

		var banner := p.find_child("PlaceBanner", true, false) as PanelContainer
		var plate := p.find_child("BannerPlate", true, false) as PanelContainer
		var art := banner.find_child("Art", true, false) as TextureRect if banner != null else null
		assert_true(banner != null and plate != null and art != null, "PlaceBanner, Art, and BannerPlate exist")
		assert_false(banner.is_ancestor_of(plate), "BannerPlate sits BELOW PlaceBanner, never overlapping artwork")
		assert_true(plate.get_index() > banner.get_index(), "BannerPlate follows PlaceBanner in PlaceBannerGroup")
		assert_eq(art.texture, expected_tex, "PlaceBanner renders crisp PortraitPicker.place_painting texture")
		assert_eq(art.texture_filter, CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, "PlaceBanner uses mipmapped linear filter")
		assert_true(banner.custom_minimum_size.y >= 170.0,
			"PlaceBanner maintains generous 16:9-class height >= 170px (got %.1f, compact=%s)" % [banner.custom_minimum_size.y, str(is_compact)])

	var prov_link := p.find_child("ProvincePill_Link", true, false) as LinkButton
	assert_true(prov_link != null, "ProvincePill renders clickable link")
	prov_link.pressed.emit()
	assert_eq(links, [["province", "42"]])


func test_place_banner_click_opens_lightbox_and_esc_dismisses_with_zero_orphans() -> void:
	await get_tree().process_frame
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	var p := TextPanel.new()
	add_child(p)
	p.size = Vector2(618, 868)
	var hero := _dummy_texture(1536, 864, Color("#3B4D36"))
	p.open_place_details({
		"id": "p_lb",
		"name": "Vạn Hác Viện",
		"name_han": "萬壑院",
		"gloss": "Ten-Thousand-Ravine Academy",
		"kind": "minor_seat",
		"province_id": 42,
		"province_name": "Thâm Tùng Hải",
	}, null, hero)
	await get_tree().process_frame

	var banner := p.find_child("PlaceBanner", true, false) as PanelContainer
	assert_true(banner != null)
	assert_false(p.is_lightbox_open(), "lightbox starts closed")

	# Left-clicking PlaceBanner opens the full-size lightbox overlay.
	var click_ev := InputEventMouseButton.new()
	click_ev.button_index = MOUSE_BUTTON_LEFT
	click_ev.pressed = true
	banner.gui_input.emit(click_ev)
	await get_tree().process_frame
	assert_true(p.is_lightbox_open(), "left-clicking PlaceBanner opens lightbox")
	var lb_art := p.find_child("LightboxArt", true, false) as TextureRect
	assert_true(lb_art != null and lb_art.texture == hero, "lightbox displays the exact hero painting")

	# Pressing Esc dismisses only the lightbox while keeping Place Details open.
	var esc_ev := InputEventKey.new()
	esc_ev.keycode = KEY_ESCAPE
	esc_ev.pressed = true
	p._input(esc_ev)
	assert_false(p.is_lightbox_open(), "Esc closes lightbox")
	assert_true(p.visible, "Esc from lightbox leaves Place Details open")

	# Re-open and dismiss via Close button.
	p.open_lightbox()
	assert_true(p.is_lightbox_open())
	var close_btn := p.find_child("LightboxCloseButton", true, false) as Button
	assert_true(close_btn != null)
	close_btn.pressed.emit()
	assert_false(p.is_lightbox_open(), "Close button dismisses lightbox")

	# Re-open and close the panel directly; lightbox closes too.
	p.open_lightbox()
	assert_true(p.is_lightbox_open())
	p.close_panel()
	assert_false(p.is_lightbox_open(), "close_panel also closes lightbox")
	assert_false(p.visible)

	p.queue_free()
	for _i in 4:
		await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0,
		"zero orphan nodes leaked after lightbox open/close teardown (before=%d, after=%d)" % [orphans_before, orphans_after])


func test_map_screen_place_click_opens_place_details_travel_and_province_links() -> void:
	await get_tree().process_frame
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	var base: GameData = TestFixtures.game_data()
	var files_copy: Dictionary = base.registry.files().duplicate(true)
	var hud_cfg: Dictionary = base.file("ui_hud").duplicate(true)
	var gb: Dictionary = Dictionary(hud_cfg.get("greybox", {})).duplicate(true)
	for k in ["far_layer", "near_layer", "place_sprites", "near_hi"]:
		gb[k] = ""
	gb["terrain_shader"] = {}
	gb["alive"] = {}
	hud_cfg["greybox"] = gb
	files_copy["ui_hud"] = hud_cfg
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))

	var packed: PackedScene = load("res://src/ui/greybox/map_screen.tscn") as PackedScene
	assert_true(packed != null, "map_screen.tscn loads")
	var ms: Control = packed.instantiate() as Control
	ms.gd = gd
	ms._args = PackedStringArray(["--windowed-run", "--ratings-off", "--seed=7331", "--locale=en"])
	add_child(ms)

	var waited: int = 0
	while (ms.session == null or ms._loading.visible or ms._job.is_running()) and waited < 3600:
		await get_tree().process_frame
		waited += 1
	assert_true(ms.session != null, "MapScreen booted GameSession")
	for _i in 4:
		await get_tree().process_frame
	if ms._centre.visible:
		ms._centre.hide_window()
		ms._on_centre_closed()
	if ms.session.has_pending_event():
		ms.session.run(ms.session.choose.bind(0))
	if ms.session.has_pending_mercy():
		ms.session.run(ms.session.mercy.bind(0))
	ms._refresh()
	await get_tree().process_frame

	var here_id: String = ms._here_id()
	var other_id: String = ""
	var other_cid: int = -1
	for pl in GameQuery.known_places(ms.session):
		var pid: String = str(pl.get("id", ""))
		var cid: int = int(pl.get("continent_id", -1))
		if pid != "" and pid != here_id and cid >= 0 and PortraitPicker.place_painting(cid) != null:
			other_id = pid
			other_cid = cid
			break
	assert_true(other_id != "", "found a known non-here place with a painted 16:9 artwork")

	# 1) Left-clicking a place on the map opens Place Details directly (not comparison modal).
	ms._on_place_clicked(other_id)
	await get_tree().process_frame
	assert_true(ms._panel.visible, "clicking a place opens TextPanel")
	assert_eq(ms._panel.mode(), "place", "TextPanel opens in structured place mode")
	assert_false(ms._comparison.visible, "clicking a place does not jump straight to travel comparison")

	var banner := ms._panel.find_child("PlaceBanner", true, false) as PanelContainer
	var plate := ms._panel.find_child("BannerPlate", true, false) as PanelContainer
	var art := banner.find_child("Art", true, false) as TextureRect if banner != null else null
	assert_true(banner != null and plate != null and art != null)
	assert_false(banner.is_ancestor_of(plate), "MapScreen Place Details artwork is 100% unobstructed")
	assert_eq(art.texture, PortraitPicker.place_painting(other_cid), "MapScreen wires crisp PortraitPicker.place_painting")

	# 2) Clicking the parent Province link jumps cleanly to the Province window.
	var prov_link := ms._panel.find_child("ProvincePill_Link", true, false) as LinkButton
	assert_true(prov_link != null, "MapScreen resolves parent Province and exposes clickable Province link")
	prov_link.pressed.emit()
	await get_tree().process_frame
	assert_true(ms._win.visible and ms._win.current_kind() == "provinces", "Province link opens ProvinceWindow")
	assert_false(ms._panel.visible, "ProvinceWindow closes Place Details cleanly")

	# 3) Re-opening Place Details and clicking Travel here opens Travel comparison modal.
	ms._on_place_clicked(other_id)
	await get_tree().process_frame
	var travel_btn := ms._panel.find_child("PrimaryActionButton", true, false) as Button
	assert_true(travel_btn != null and not travel_btn.disabled, "Travel here button enabled")
	travel_btn.pressed.emit()
	await get_tree().process_frame
	assert_false(ms._panel.visible, "Travel here closes Place Details")
	assert_true(ms._comparison.visible, "Travel here opens comparison modal")
	assert_eq(ms._comparison.selected_id(), TurnController.FOCUS_TRAVEL + ":" + other_id, "Travel destination preselected")
	ms._comparison.cancel()
	await get_tree().process_frame

	# 4) Left-clicking current place opens Place Details with Cultivate here primary action.
	ms._on_place_clicked(here_id)
	await get_tree().process_frame
	assert_true(ms._panel.visible and ms._panel.mode() == "place")
	var cult_btn := ms._panel.find_child("PrimaryActionButton", true, false) as Button
	assert_true(cult_btn != null and cult_btn.text.contains("Cultivate"), "here place shows Cultivate here primary action: %s" % (cult_btn.text if cult_btn != null else "null"))
	cult_btn.pressed.emit()
	await get_tree().process_frame
	assert_true(ms._comparison.visible, "Cultivate here opens cultivate comparison modal")
	ms._comparison.cancel()

	# Clean teardown with 0 leaked orphans.
	ms._close_full()
	ms._win.close_panel()
	ms._places.close_panel()
	ms._panel.close_panel()
	ms._menu.close_menu()
	ms._fight.close_screen()
	for _i in 3:
		await get_tree().process_frame
	ms.queue_free()
	for _i in 8:
		await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0,
		"zero orphan nodes leaked after MapScreen place details test (before=%d, after=%d)" % [orphans_before, orphans_after])


static func _assert_zero_builtin_tooltips(root: Node) -> String:
	for n in root.find_children("*", "", true, false):
		if n is Control and (n as Control).tooltip_text != "":
			return "%s has tooltip_text='%s'" % [n.name, (n as Control).tooltip_text]
	return ""


func test_geomantic_plate_standard_and_compact_no_overflow_and_zero_raw_shares_dump() -> void:
	var p := _make_panel()
	var payload := {
		"id": "p_van_hac",
		"continent_id": 11,
		"name": "Vạn Hác Viện",
		"name_han": "萬壑院",
		"gloss": "Ten-Thousand-Ravine Academy",
		"kind": "minor_seat",
		"biome": "temperate_forest",
		"tile": [215, 149],
		"temp_c": 14.2,
		"rain_mm": 980,
		"density": 1.45,
		"density_breakdown": {
			"base": 1.45,
			"total": 1.65,
			"lines": ["layer 3 +0.20"],
			"cap": INF,
			"cap_lift": 0.0,
		},
		"land_match": 1.18,
		"land_match_lines": ["Land = 1.00", "Elements of the ground (Formula A) +0.18 -> 1.18"],
		"danger": 2,
		"shares_map": {"moc": 23.54, "hoa": 7.16, "tho": 11.49, "kim": 47.85, "thuy": 9.97},
		"variants_map": {},
		"player_elements": PackedStringArray(["kim", "moc"]),
		"layer3_items": [{"name": "Tùng Phong Cổ Mạch", "dD": 0.20, "push": {"kim": 15}}],
		"site_data": {"resource": "malachite_ore", "grade": "rich", "reserve": 74.0, "reserve_max": 100.0, "last_output": 18},
		"great_project": {"name": "Tụ Linh Đại Trận", "stage": 2, "max_stage": 4},
		"route_seasons": 1.5,
		"route_hops": 2,
		"teleport_fee": 120,
		"links": [{"label": "View Province: Vạn Hác", "kind": "province", "id": "42"}],
	}

	for cfg in [[false, Vector2(560, 868)], [true, Vector2(390, 520)]]:
		var is_compact: bool = bool(cfg[0])
		var sz: Vector2 = cfg[1] as Vector2
		p.compact = is_compact
		p.size = sz
		p.open_place_details(payload)
		await get_tree().process_frame

		var stats_card := p.find_child("StatsCard", true, false) as PanelContainer
		var body_host := p.find_child("BodyHost", true, false) as VBoxContainer
		assert_true(stats_card != null and body_host != null, "StatsCard and BodyHost exist (compact=%s)" % str(is_compact))
		assert_true(p.find_child("LandKpiBlock", true, false) != null, "Tier 1 LandKpiBlock rendered")
		assert_true(p.find_child("KpiDensityCard", true, false) != null)
		assert_true(p.find_child("DensityGauge", true, false) != null)
		assert_true(p.find_child("KpiMatchCard", true, false) != null)
		assert_true(p.find_child("ResonanceGauge", true, false) != null)
		assert_true(p.find_child("DangerPipMeter", true, false) != null)
		if is_compact:
			assert_true(p.find_child("KpiTerrainStrip", true, false) != null, "compact uses full-width KpiTerrainStrip")
		else:
			assert_true(p.find_child("KpiTerrainCard", true, false) != null, "standard uses 3-up KpiTerrainCard")
		assert_true(p.find_child("QiSpectrumCard", true, false) != null, "Tier 2 QiSpectrumCard rendered")
		assert_true(p.find_child("ElementSpectrumBar", true, false) != null)
		assert_true(p.find_child("ElementLegendGrid", true, false) != null)
		for eid in ["moc", "hoa", "tho", "kim", "thuy"]:
			assert_true(p.find_child("ElementChip_" + eid, true, false) != null, "ElementChip_%s rendered" % eid)
		assert_true(p.find_child("VariantQiSection", true, false) == null, "VariantQiSection hidden when variants_map empty")
		assert_true(p.find_child("LandFeaturesBlock", true, false) != null, "Tier 3 LandFeaturesBlock rendered")
		assert_true(p.find_child("Layer3Card_0", true, false) != null)
		assert_true(p.find_child("ResourceSiteCard", true, false) != null)
		assert_true(p.find_child("RoutePill", true, false) != null)
		assert_true(p.find_child("TeleportFeePill", true, false) != null)
		assert_true(p.find_child("GreatProjectPill", true, false) != null)
		assert_true(p.find_child("PlaceLinks", true, false) != null)

		var txt: String = p.body_text()
		assert_false(txt.contains("shares Mộc"), "zero raw shares dump in body_text: %s" % txt)
		assert_false(txt.contains("land density 1."), "zero raw land density string dump")
		assert_true(txt.contains("1.65") and txt.contains("+0.20"), "effective density & delta readable in body_text")
		assert_true(txt.contains("×1.18"), "qi match multiplier readable in body_text")
		assert_true(txt.contains("48%"), "dominant share percentage readable in body_text")

		var bad_tip: String = _assert_zero_builtin_tooltips(p)
		assert_eq(bad_tip, "", "ADR-0005 zero built-in tooltip_text across all descendants: %s" % bad_tip)

		# No horizontal overflow at either 1280x720 compact or 1920x1080 standard.
		var stats_min_x: float = stats_card.get_combined_minimum_size().x
		assert_true(
			stats_min_x <= body_host.size.x + 1.0,
			"StatsCard min width %.1f fits BodyHost %.1f (compact=%s)" % [stats_min_x, body_host.size.x, str(is_compact)]
		)
		assert_true(
			p.get_combined_minimum_size().x <= sz.x + 1.0,
			"TextPanel min width %.1f fits %.1f (compact=%s)" % [p.get_combined_minimum_size().x, sz.x, str(is_compact)]
		)


func test_geomantic_plate_variant_vu_lau_hover_tooltip_cb_locale_and_zero_orphans() -> void:
	await get_tree().process_frame
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	var loc_inst := Loc.new({"enabled_locales": ["en", "vi", "zh_CN"], "default_fallback_locale": "en"}, TranslationDomain.new())
	loc_inst.set_locale("en")
	var p := TextPanel.new()
	p.loc = loc_inst
	add_child(p)
	p.size = Vector2(560, 868)

	var vu_lau := {
		"id": "p_vu_lau",
		"continent_id": 7,
		"name": "Vũ Lâu",
		"gloss": "the Rain Tower",
		"kind": "sect_hall",
		"biome": "volcano",
		"tile": [253, 249],
		"density": 2.224,
		"land_match": 0.89,
		"danger": 4,
		"shares_map": {"moc": 3.73, "hoa": 53.25, "tho": 17.48, "kim": 15.37, "thuy": 10.17},
		"variants_map": {"bang": 6.11},
		"player_elements": PackedStringArray(["hoa", "bang"]),
		"colourblind": false,
	}
	p.open_place_details(vu_lau)
	await get_tree().process_frame

	assert_true(p.find_child("VariantQiSection", true, false) != null, "VariantQiSection shown for Vũ Lâu")
	var bang_badge := p.find_child("VariantBadge_bang", true, false) as PanelContainer
	assert_true(bang_badge != null, "VariantBadge_bang rendered")
	assert_true(_all_visible_text(bang_badge).contains("+6.1"), "VariantBadge_bang formats +6.1")
	var txt_en: String = p.body_text()
	assert_true(txt_en.contains("Apex Vein"), "high density shows Apex Vein tier: %s" % txt_en)
	assert_true(txt_en.contains("Dissonant"), "low match shows Dissonant band: %s" % txt_en)
	assert_true(txt_en.contains("Deadly"), "danger 4 shows Deadly tier: %s" % txt_en)
	assert_true(txt_en.contains("Volcano"), "biome localized in EN")

	# Dynamic Callable tooltip on ElementSpectrumBar (segment hover vs keyboard Q/F2 Vector2.INF).
	var bar := p.find_child("ElementSpectrumBar", true, false) as Control
	assert_true(bar != null and bar.has_meta(TooltipLayer.META), "ElementSpectrumBar has TooltipLayer metadata")
	var tip_cb: Variant = bar.get_meta(TooltipLayer.META)
	assert_true(tip_cb is Callable, "ElementSpectrumBar tooltip is a dynamic Callable")
	var kb_tip: Dictionary = (tip_cb as Callable).call(Vector2.INF)
	assert_true(str(kb_tip.get("id", "")).begins_with("place_qi_bar:"), "keyboard open returns full spectrum summary")
	# Fire occupies ~3.7%..57% of the bar -> x = 30% of width hits Fire ("hoa").
	var fire_pos := Vector2(bar.size.x * 0.30, bar.size.y * 0.5)
	var hover_tip: Dictionary = (tip_cb as Callable).call(fire_pos)
	assert_true(str(hover_tip.get("id", "")).ends_with(":hoa"), "hovering Fire segment resolves hoa tip: %s" % str(hover_tip))
	assert_true(str(hover_tip.get("fact", "")).contains("53.3") or str(hover_tip.get("fact", "")).contains("53.2"))

	# Colourblind toggle updates bar & danger meter in place without built-in tooltips.
	p.set_colourblind(true)
	await get_tree().process_frame
	var cb_bar := p.find_child("ElementSpectrumBar", true, false)
	var cb_meter := p.find_child("DangerPipMeter", true, false)
	assert_true(cb_bar != null and bool(cb_bar.get("colourblind")), "colourblind propagated to ElementSpectrumBar")
	assert_true(cb_meter != null and bool(cb_meter.get("colourblind")), "colourblind propagated to DangerPipMeter")
	assert_eq(_assert_zero_builtin_tooltips(p), "", "zero built-in tooltips after CB toggle")

	# Live locale switch EN -> VI -> zh_CN updates headings, tiers, biomes, and chips with zero [MISSING:.
	loc_inst.set_locale("vi")
	p.refresh_locale()
	await get_tree().process_frame
	var txt_vi: String = p.body_text()
	assert_true(txt_vi.contains("Long Mạch"), "VI density tier updated: %s" % txt_vi)
	assert_true(txt_vi.contains("Khắc Chế"), "VI match band updated")
	assert_true(txt_vi.contains("Chí Tử"), "VI danger tier updated")
	assert_true(txt_vi.contains("Núi Lửa"), "VI biome updated")
	assert_false(txt_vi.contains("[MISSING:"), "zero missing l10n markers in VI")

	loc_inst.set_locale("zh_CN")
	p.refresh_locale()
	await get_tree().process_frame
	var txt_zh: String = p.body_text()
	assert_true(txt_zh.contains("龙脉"), "zh_CN density tier updated: %s" % txt_zh)
	assert_true(txt_zh.contains("相冲"), "zh_CN match band updated")
	assert_true(txt_zh.contains("绝险"), "zh_CN danger tier updated")
	assert_true(txt_zh.contains("火山"), "zh_CN biome updated")
	assert_false(txt_zh.contains("[MISSING:"), "zero missing l10n markers in zh_CN")

	# Clean teardown with 0 leaked orphan nodes.
	p.close_panel()
	p.queue_free()
	for _i in 6:
		await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(
		orphans_after - orphans_before,
		0,
		"zero orphan nodes leaked after Geomantic Plate lifecycle (before=%d, after=%d)" % [orphans_before, orphans_after]
	)



