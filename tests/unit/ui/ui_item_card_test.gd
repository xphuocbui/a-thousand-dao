extends DaoTestSuite
## UI tests for PoE2-style ARPG item cards: ItemCardView, TooltipLayer item_card branch,
## InventoryWindow Selected pane + tooltips, CharacterWindow Gear row tooltips, and
## TextPanel Market good cards.


func _mini_session() -> Dictionary:
	var gd := game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s: GameSession = track_session(GameSession.new(gd, llm, TestFixtures.tree()))
	s.ratings_background = false
	s.db = WorldDB.new()
	var loc_id: String = s.db.add("places", {
		"name": "Thanh Vân Phường Thị",
		"kind": "settlement",
		"type": "town",
		"market": true,
		"region_id": "",
		"tile": [10, 10],
		"density": 1.2,
		"danger": 1,
	})
	var p := Character.new()
	p.id = "p_ui_card_hero"
	p.name = "Kiếm Khách"
	p.gender = "male"
	p.origin = "tan_tu"
	p.location_id = loc_id
	p.home_id = loc_id
	p.realm_index = 2
	p.stage = 0
	p.level = 21
	p.level_peak = 21
	p.linh_thach = 5000
	p.linh_can = LinhCan.new()
	p.linh_can.elements = {"hoa": 70.0, "kim": 65.0}
	for def in gd.thien_phu_defs():
		p.thien_phu[str(def.id)] = 60
	s.player = p
	s.db.put("people", p.to_dict())
	s._wire()
	return {"session": s, "loc_id": loc_id}


static func _all_text(root: Node) -> String:
	var parts: PackedStringArray = []
	for c in root.find_children("*", "", true, false):
		if c is Label:
			parts.append((c as Label).text)
		elif c is RichTextLabel:
			parts.append((c as RichTextLabel).get_parsed_text())
		elif c is Button:
			parts.append((c as Button).text)
	return "\n".join(parts)


func _assert_mouse_passthrough(root: Node) -> void:
	for c in root.find_children("*", "Control", true, false):
		var ctl := c as Control
		assert_true(
			ctl.mouse_filter == Control.MOUSE_FILTER_IGNORE or ctl.mouse_filter == Control.MOUSE_FILTER_PASS,
			"ItemCardView child %s must not block pointer hits (got %d)" % [ctl.name, ctl.mouse_filter]
		)
		assert_eq(ctl.tooltip_text, "", "ItemCardView child %s must not use built-in tooltip_text" % ctl.name)


func _configure_link_styles() -> void:
	var hud_cfg: Dictionary = game_data().file("ui_hud")
	LinkStyle.configure(Dictionary(hud_cfg.get("link_styles", {})))


func test_item_card_view_rolled_grade0_common_art_ward_and_no_affix_note() -> void:
	_configure_link_styles()
	var gd := game_data()
	var items := ItemFactory.new(gd)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42

	var sword: Dictionary = items.artifact(rng, 0, 0, "none", "phi_kiem")
	var card: Dictionary = ItemCard.build(gd, sword, {
		"icon": GameQuery.item_icon(sword),
		"art_icon_fn": Callable(GameQuery, "art_icon"),
		"value": 1240,
	})
	var root: VBoxContainer = auto_free(VBoxContainer.new())
	add_child(root)
	var hdr: PanelContainer = ItemCardView.build_header(card, 392.0)
	root.add_child(hdr)
	ItemCardView.populate_body(root, card, 380.0)
	var footer: Control = ItemCardView.build_footer(card, 392.0)
	assert_true(footer != null, "BG3 footer bar built")
	root.add_child(footer)

	var title: Label = hdr.find_child("TooltipTitle", true, false) as Label
	assert_true(title != null and title.text == str(sword.name), "TooltipTitle matches sword name")
	var sub: Label = hdr.find_child("ItemCardSubtitle", true, false) as Label
	assert_true(sub != null and sub.text.contains("Phi Kiếm"), "subtitle contains base name: %s" % (sub.text if sub != null else ""))
	var icon_frame: PanelContainer = hdr.find_child("ItemCardIconFrame", true, false) as PanelContainer
	var icon_rect: TextureRect = hdr.find_child("ItemCardIcon", true, false) as TextureRect
	assert_true(icon_frame != null and icon_rect != null and icon_rect.texture != null, "BG3 header renders painted item artwork frame")
	assert_false(PlaceholderArt.is_placeholder(icon_rect.texture), "painted phi_kiem icon loads real texture, not placeholder")
	var hero_stats: Node = hdr.find_child("ItemCardHeroStats", true, false)
	assert_true(hero_stats != null and _all_text(hero_stats).contains("ATK"), "BG3 header renders big ATK hero stat callout")
	# No duplicate Attack:/Fits:/Value: lines in PropertiesSection
	var prop_sec: Node = root.find_child("PropertiesSection", true, false)
	if prop_sec != null:
		var ptxt: String = _all_text(prop_sec)
		assert_false(ptxt.contains("Attack:"), "Attack not duplicated in secondary PropertiesSection")
		assert_false(ptxt.contains("Fits:"), "Fits not duplicated in secondary PropertiesSection")
		assert_false(ptxt.contains("Value:"), "Value not duplicated in secondary PropertiesSection")
	var ftr_txt: String = _all_text(footer)
	assert_true(ftr_txt.contains("Weapon") and ftr_txt.contains("1,240 Spirit Stones"), "BG3 footer displays slot fit and comma-formatted stones: %s" % ftr_txt)
	var txt: String = _all_text(root)
	assert_true(txt.contains("GRANTS"), "grants heading shown")
	assert_true(txt.contains("COMMON ART"), "common art pill shown for rolled grade 0 sword")
	assert_true(txt.contains("No affixes"), "no-affix note shown for grade 0 artifact")
	assert_true(root.find_child("ModifiersSection", true, false) == null, "no modifiers section when 0 affixes")
	_assert_mouse_passthrough(root)

	# Rolled Grade 0 armour gets COMMON WARD + DEF hero stat without duplicating Defense: in body
	var armour: Dictionary = items.artifact(rng, 0, 0, "none", "giap")
	var acard: Dictionary = ItemCard.build(gd, armour)
	var aroot: VBoxContainer = auto_free(VBoxContainer.new())
	add_child(aroot)
	var ahdr: PanelContainer = ItemCardView.build_header(acard, 392.0)
	aroot.add_child(ahdr)
	ItemCardView.populate_body(aroot, acard, 380.0)
	var ahero: Node = ahdr.find_child("ItemCardHeroStats", true, false)
	assert_true(ahero != null and _all_text(ahero).contains("DEF"), "BG3 armour header renders DEF hero stat")
	var aprop_sec: Node = aroot.find_child("PropertiesSection", true, false)
	assert_true(aprop_sec == null or not _all_text(aprop_sec).contains("Defense:"), "Defense not duplicated in secondary properties")
	assert_true(_all_text(aroot).contains("COMMON WARD"), "common ward pill shown for rolled grade 0 armour")


func test_item_card_view_rolled_grade3_cobalt_modifiers_ranges_and_compare_deltas() -> void:
	_configure_link_styles()
	var gd := game_data()
	var items := ItemFactory.new(gd)
	var rng := RandomNumberGenerator.new()
	rng.seed = 101

	var weak: Dictionary = items.artifact(rng, 0, 0, "none", "phi_kiem")
	var strong: Dictionary = items.artifact(rng, 1, 3, "hoa", "phi_kiem")
	var lc := LinhCan.new()
	lc.elements = {"hoa": 65.0}
	var card: Dictionary = ItemCard.build(gd, strong, {
		"linh_can": lc,
		"compare_against": weak,
		"compare_slot": "weapon",
		"value": items.value_of(strong),
	})

	var root: VBoxContainer = auto_free(VBoxContainer.new())
	add_child(root)
	root.add_child(ItemCardView.build_header(card, 360.0))
	ItemCardView.populate_body(root, card, 348.0)

	var txt: String = _all_text(root)
	assert_true(txt.contains("vs Equipped (Weapon):"), "comparison header names equipped slot")
	assert_true(txt.contains("▲ +"), "positive comparison delta shows ▲ +")
	assert_true(txt.contains("AFFIXES"), "rolled-only modifiers use AFFIXES micro-heading")
	assert_true(txt.contains("[") and txt.contains("]"), "affix roll range [min–max] rendered")
	assert_true(txt.contains("+15% root match"), "root match detail rendered in properties")

	# Verify cobalt-sapphire colour (#1B3F7B) on modifier lines
	var mod_sec: Node = root.find_child("ModifiersSection", true, false)
	assert_true(mod_sec != null, "ModifiersSection present")
	var found_cobalt: bool = false
	for ch in mod_sec.find_children("ModifierLine*", "", true, false):
		if ch is RichTextLabel and (ch as RichTextLabel).text.contains("#1B3F7B"):
			found_cobalt = true
		elif ch is Label and (ch as Label).get_theme_color(&"font_color") == ItemCardView.MOD_COBALT:
			found_cobalt = true
	assert_true(found_cobalt, "modifiers use cobalt-sapphire ink (#1B3F7B) on parchment")

	# Negative delta renders ▼ -
	var weak_card: Dictionary = ItemCard.build(gd, weak, {
		"compare_against": strong,
		"compare_slot": "weapon",
	})
	var wroot: VBoxContainer = auto_free(VBoxContainer.new())
	add_child(wroot)
	ItemCardView.populate_body(wroot, weak_card, 348.0)
	assert_true(_all_text(wroot).contains("▼ -"), "negative comparison delta shows ▼ -")


func test_item_card_view_named_artifacts_scoped_mods_unique_effects_and_reserve_arts() -> void:
	_configure_link_styles()
	var gd := game_data()
	var items := ItemFactory.new(gd)

	# Named sword with scoped modifiers + authored art (with painted art icon)
	var rain: Dictionary = items.named_artifact("blade-rain-calling-sword", 1)
	var rcard: Dictionary = ItemCard.build(gd, rain, {
		"icon": GameQuery.item_icon(rain),
		"art_icon_fn": Callable(GameQuery, "art_icon"),
	})
	var rroot: VBoxContainer = auto_free(VBoxContainer.new())
	add_child(rroot)
	rroot.add_child(ItemCardView.build_header(rcard, 392.0))
	ItemCardView.populate_body(rroot, rcard, 380.0)
	var grant_card: Node = rroot.find_child("ItemCardGrant_blade-sword-rain", true, false)
	assert_true(grant_card != null, "granted art card uses ItemCardGrant_<id> name")
	var grant_ic: TextureRect = rroot.find_child("GrantArtIcon", true, false) as TextureRect
	assert_true(grant_ic != null and grant_ic.texture != null, "BG3 granted art card renders 28x28 framed GrantArtIcon")
	var rtxt: String = _all_text(rroot)
	assert_true(rtxt.contains("MODIFIERS"), "named modifiers use MODIFIERS heading")
	assert_true(rtxt.contains("(Sword)"), "scoped Sword modifier rendered")
	assert_true(rtxt.contains("ART") and not rtxt.contains("COMMON ART"), "authored art pill renders ART")
	assert_true(rtxt.contains("CD 3.0s"), "authored art cooldown metadata rendered")

	# Unique ring with Unique Effect (rule + Trade-off) + Reserve Aura (0 ATK / 0 DEF -> Jewellery focus)
	var ring: Dictionary = items.named_artifact("blade-unbroken-edge-ring", 2)
	var ucard: Dictionary = ItemCard.build(gd, ring, {"icon": GameQuery.item_icon(ring)})
	var uroot: VBoxContainer = auto_free(VBoxContainer.new())
	add_child(uroot)
	var uhdr: PanelContainer = ItemCardView.build_header(ucard, 392.0)
	uroot.add_child(uhdr)
	ItemCardView.populate_body(uroot, ucard, 380.0)
	assert_true(uhdr.find_child("ItemCardHeaderInner", true, false) != null, "Unique header uses gold double-trim inner frame")
	var ring_hero: Node = uhdr.find_child("ItemCardHeroStats", true, false)
	assert_true(ring_hero != null and _all_text(ring_hero).contains("Jewellery · Modifier Focus"),
		"0 ATK / 0 DEF ring shows Jewellery · Modifier Focus in header")
	var utxt: String = _all_text(uroot)
	assert_true(utxt.contains("UNIQUE"), "UNIQUE flag pill rendered")
	assert_true(utxt.contains("RESERVE AURA"), "RESERVE AURA badge rendered")
	assert_true(utxt.contains("Reserves 15% Qi"), "reserve cost meta rendered")
	assert_true(utxt.contains("UNIQUE EFFECTS"), "UNIQUE EFFECTS heading rendered")
	assert_true(utxt.contains("Lingering Afterimage"), "effect name rendered")
	assert_true(utxt.contains("Trade-off:"), "effect trade-off rendered")
	_assert_mouse_passthrough(uroot)


func test_item_card_view_set_artifact_checklist_active_and_inactive_bonuses() -> void:
	_configure_link_styles()
	var gd := game_data()
	var items := ItemFactory.new(gd)
	var vessel: Dictionary = items.named_artifact("bt-jade-vessel", 2)
	var card: Dictionary = ItemCard.build(gd, vessel, {
		"equipped_named_ids": ["bt-jade-vessel", "bt-pavilion-frost-seal"],
	})

	var root: VBoxContainer = auto_free(VBoxContainer.new())
	add_child(root)
	root.add_child(ItemCardView.build_header(card, 360.0))
	ItemCardView.populate_body(root, card, 348.0)

	var set_hdr: Label = root.find_child("SetHeader", true, false) as Label
	assert_true(set_hdr != null and set_hdr.text.contains("(2/3)"), "set header displays (2/3): %s" % (set_hdr.text if set_hdr != null else ""))
	var txt: String = _all_text(root)
	assert_true(txt.contains("SET ITEM"), "SET ITEM flag pill shown")
	assert_true(txt.contains("✓ "), "worn pieces marked with ✓")
	assert_true(txt.contains("○ "), "unworn piece marked with ○")
	assert_true(txt.contains("(2 pieces):"), "2-piece set bonus shown")
	assert_true(txt.contains("(3 pieces):"), "3-piece full-set bonus shown")
	assert_true(txt.contains("The Keeper's Stillness"), "full-set effect name shown")
	assert_true(txt.contains("quarter of your health"), "full-set effect rule shown")


func test_tooltip_layer_renders_item_card_with_lock_badge_and_720p_height_cap() -> void:
	_configure_link_styles()
	var gd := game_data()
	var items := ItemFactory.new(gd)
	var vessel: Dictionary = items.named_artifact("bt-jade-vessel", 2)
	var card: Dictionary = ItemCard.build(gd, vessel, {
		"equipped_named_ids": ["bt-jade-vessel", "bt-pavilion-frost-seal"],
		"icon": GameQuery.item_icon(vessel),
		"art_icon_fn": Callable(GameQuery, "art_icon"),
		"value": 2400,
	})
	# Pad extra notes so the card is guaranteed taller than 720p usable height.
	var tall_card: Dictionary = card.duplicate(true)
	for i in 22:
		(tall_card["notes"] as Array).append("Archive annotation %d: spiritual resonance recorded across inner-court trials." % (i + 1))

	var layer: TooltipLayer = auto_free(TooltipLayer.new())
	layer.set_anchors_preset(Control.PRESET_TOP_LEFT)
	layer.size = Vector2(1280, 720)
	add_child(layer)
	var src: Control = auto_free(Control.new())
	src.position = Vector2(40, 120)
	src.size = Vector2(100, 40)
	add_child(src)
	layer._root_source = src
	layer.chain.open_keyboard("it_set_1", {
		"id": "it_set_1",
		"title": str(vessel.name),
		"item_card": tall_card,
	})
	layer._sync()
	var sync_view: Control = layer.view(0)
	assert_true(sync_view != null, "item card tooltip view built synchronously")
	var max_usable_h: float = 720.0 - TooltipLayer.TOP_BAR_SAFE_Y - 16.0
	assert_true(sync_view.size.y <= max_usable_h + 1.0,
		"synchronous item card height (%.1f) capped <= 720p usable height (%.1f)" % [sync_view.size.y, max_usable_h])
	await get_tree().process_frame
	layer._place_all()

	var view: Control = layer.view(0)
	assert_true(view != null, "item card tooltip view built")
	assert_true(view.size.x >= 416.0, "BG3 item card tooltip width >= 416px (got %.1f)" % view.size.x)
	var title: Label = view.find_child("TooltipTitle", true, false) as Label
	assert_true(title != null and title.text == str(vessel.name), "TooltipTitle preserved inside item card header")
	var badge: PanelContainer = view.find_child("LockBadge", true, false) as PanelContainer
	assert_true(badge != null and badge.visible, "LockBadge visible on keyboard-locked item card tooltip")
	var tip_icon_frame: PanelContainer = view.find_child("ItemCardIconFrame", true, false) as PanelContainer
	var tip_icon: TextureRect = view.find_child("ItemCardIcon", true, false) as TextureRect
	assert_true(tip_icon_frame != null and tip_icon != null and tip_icon.texture != null,
		"TooltipLayer hover card displays BG3 ItemCardIconFrame + ItemCardIcon")
	var tip_hero: Node = view.find_child("ItemCardHeroStats", true, false)
	assert_true(tip_hero != null, "TooltipLayer hover card displays BG3 ItemCardHeroStats inside header")
	var scroll: ScrollContainer = view.find_child("BodyScroll", true, false) as ScrollContainer
	var body_box: Control = view.find_child("BodyContent", true, false) as Control
	var tip_footer: Control = view.find_child("ItemCardFooter", true, false) as Control
	assert_true(scroll != null and body_box != null, "BodyScroll and BodyContent preserved")
	assert_true(tip_footer != null and tip_footer.visible, "BG3 ItemCardFooter renders and stays visible at 720p")
	assert_false(scroll.is_ancestor_of(tip_footer), "ItemCardFooter sits pinned outside BodyScroll")
	assert_true(tip_footer.get_index() > scroll.get_index(), "ItemCardFooter sits below BodyScroll")
	assert_eq(scroll.vertical_scroll_mode, ScrollContainer.SCROLL_MODE_AUTO, "overflowing item card enables vertical scroll at 720p")
	assert_true(view.size.y <= max_usable_h + 1.0,
		"tall item card height (%.1f) capped <= 720p usable height (%.1f)" % [view.size.y, max_usable_h])
	assert_true(view.global_position.y >= TooltipLayer.TOP_BAR_SAFE_Y, "clears Z1 top bar")
	assert_true(view.global_position.y + view.size.y <= 720.0 - 16.0 + 1.0, "stays inside 720p bottom margin")
	assert_true(tip_footer.global_position.y + tip_footer.size.y <= 720.0 - 16.0 + 1.0, "pinned BG3 footer stays visible on 720p screen")
	layer.close_top()
	assert_false(layer.is_open(), "Esc / close_top closes item card tooltip cleanly")

	# Live item with missing painted art ("") shows PlaceholderArt inside ItemCardIconFrame (missing-art rule)
	var missing_card: Dictionary = ItemCard.build(gd, vessel, {"icon": ""})
	layer.chain.open_keyboard("it_missing_art", {
		"id": "it_missing_art",
		"title": str(vessel.name),
		"item_card": missing_card,
	})
	layer._sync()
	var mv: Control = layer.view(0)
	var m_icon: TextureRect = mv.find_child("ItemCardIcon", true, false) as TextureRect
	assert_true(m_icon != null and PlaceholderArt.is_placeholder(m_icon.texture),
		"missing item icon path falls back to obvious PlaceholderArt inside BG3 frame")
	layer.close_top()


func test_inventory_window_with_real_game_query_cards_tooltips_and_verbs() -> void:
	_configure_link_styles()
	var env := _mini_session()
	var s: GameSession = env.session
	var c: Character = s.player

	# Equip a named set piece and put an unequipped rolled weapon in the bag.
	var vessel: Dictionary = s.items.named_artifact("bt-jade-vessel", 2)
	vessel["id"] = "it_vessel"
	vessel["owner_id"] = c.id
	s.db.add("items", vessel)
	c.equipped.append("it_vessel")

	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var bag_sword: Dictionary = s.items.artifact(rng, 1, 2, "hoa", "phi_kiem")
	bag_sword["id"] = "it_bag_sword"
	bag_sword["owner_id"] = c.id
	s.db.add("items", bag_sword)

	var inv_view: Dictionary = GameQuery.inventory(s)
	var w: InventoryWindow = auto_free(InventoryWindow.new())
	w.cfg = game_data().file("ui_windows")
	add_child(w)
	w.show_view(inv_view, "", false)

	# Bag tile carries rich item_card tooltip metadata and zero built-in tooltip_text
	var tile: Button = w.row_of("it_bag_sword")
	assert_true(tile != null, "bag sword tile built")
	assert_eq(tile.tooltip_text, "", "no built-in tooltip_text on bag tile")
	var tile_tip: Variant = tile.get_meta(TooltipLayer.META, {})
	assert_true(tile_tip is Dictionary and (tile_tip as Dictionary).has("item_card"), "bag tile tip carries item_card")

	# Equipped socket carries rich item_card tooltip metadata
	var sock: Button = w.find_child("Socket_weapon_0", true, false) as Button
	assert_true(sock != null, "equipped weapon socket built")
	assert_eq(sock.tooltip_text, "", "no built-in tooltip_text on equipped socket")
	var sock_tip: Variant = sock.get_meta(TooltipLayer.META, {})
	assert_true(sock_tip is Dictionary and (sock_tip as Dictionary).has("item_card"), "equipped socket tip carries item_card")

	# Clicking the bag tile renders the PoE2 Selected card with Compare + Verbs + Body
	var got: Array = []
	w.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	tile.pressed.emit()
	var sel: Node = w.find_child("Selected", true, false)
	assert_true(sel != null, "Selected panel present")
	assert_true(sel.find_child("ItemCardHeader", true, false) != null, "Selected renders ItemCardHeader")
	assert_true(sel.find_child("ItemCardIconFrame", true, false) != null, "Selected renders BG3 ItemCardIconFrame")
	assert_true(sel.find_child("ItemCardHeroStats", true, false) != null, "Selected renders BG3 ItemCardHeroStats")
	assert_true(sel.find_child("CompareSection", true, false) != null, "Selected renders CompareSection")
	assert_true(sel.find_child("ItemCardBody", true, false) != null, "Selected renders ItemCardBody")
	assert_true(sel.find_child("ItemCardFooter", true, false) != null, "Selected renders BG3 ItemCardFooter")
	var verbs: Node = sel.find_child("Verbs", true, false)
	assert_true(verbs != null, "Selected renders Verbs")
	(sel.find_child("Verb_equip", true, false) as Button).pressed.emit()
	assert_true(w.find_child("SlotChooser", true, false) != null, "SlotChooser opens from PoE2 Selected card")
	(w.find_child("Slot_extra", true, false) as Button).pressed.emit()
	assert_eq(got, [["equip", ["it_bag_sword", "extra"]]], "Equip verb emits cleanly from PoE2 Selected card")

	# Compact 720p mode also places Verbs above ItemCardBody so actions stay above the fold.
	var wc: InventoryWindow = auto_free(InventoryWindow.new())
	wc.cfg = game_data().file("ui_windows")
	wc.compact = true
	add_child(wc)
	wc.show_view(inv_view, "", false)
	wc.row_of("it_bag_sword").pressed.emit()
	var sel_c: VBoxContainer = wc.find_child("Selected", true, false) as VBoxContainer
	var verbs_c: Control = sel_c.find_child("Verbs", true, false) as Control
	var body_c: Control = sel_c.find_child("ItemCardBody", true, false) as Control
	assert_true(verbs_c != null and body_c != null, "compact Selected renders both Verbs and ItemCardBody")
	assert_true(verbs_c.get_index() < body_c.get_index(), "compact Selected keeps Verbs above ItemCardBody")


func test_text_panel_market_good_card_attaches_item_card_tooltip_and_rarity_tint() -> void:
	_configure_link_styles()
	var gd := game_data()
	var items := ItemFactory.new(gd)
	var rain: Dictionary = items.named_artifact("blade-rain-calling-sword", 1)
	var rcard: Dictionary = ItemCard.build(gd, rain)

	var p: TextPanel = auto_free(TextPanel.new())
	add_child(p)
	p.open_market({
		"title": "Market",
		"place_name": "Thanh Vân Phường Thị",
		"spirit_stones": 2000,
		"buy_goods": [{
			"id": "m_rain",
			"name": str(rain.name),
			"rarity": int(rcard.header.rarity),
			"qty": 1,
			"price": 850,
			"grade": str(rcard.header.grade_name),
			"detail": "ATK %d" % int(float(rain.get("attack", 0.0))),
			"card": rcard,
		}],
	})

	var gcard: PanelContainer = p.find_child("GoodCard_m_rain", true, false) as PanelContainer
	assert_true(gcard != null, "market good card rendered")
	assert_eq(gcard.tooltip_text, "", "market good card never uses built-in tooltip_text")
	var tip: Variant = gcard.get_meta(TooltipLayer.META, {})
	assert_true(tip is Dictionary and (tip as Dictionary).has("item_card"), "market good card attaches item_card tooltip metadata")
	var name_lbl: Label = gcard.find_child("GoodName", true, false) as Label
	var expected_col: Color = LinkStyle.style_of("item", str(int(rcard.header.rarity)), "paper").colour
	assert_eq(name_lbl.get_theme_color("font_color"), expected_col, "market good name tinted in paper-surface rarity colour")


func test_character_window_gear_row_attaches_item_card_tooltip_and_rarity_tint() -> void:
	_configure_link_styles()
	var env := _mini_session()
	var s: GameSession = env.session
	var c: Character = s.player

	var rain: Dictionary = s.items.named_artifact("blade-rain-calling-sword", 1)
	rain["id"] = "it_char_rain"
	rain["owner_id"] = c.id
	s.db.add("items", rain)
	c.equipped.append("it_char_rain")

	var v: Dictionary = GameQuery.character(s)
	var w: CharacterWindow = auto_free(CharacterWindow.new())
	add_child(w)
	w.show_view(v, "gear", false)

	var g_icon: PanelContainer = w.find_child("GearIcon", true, false) as PanelContainer
	assert_true(g_icon != null, "GearIcon rendered in Equipment tab")
	var row_ctl: Control = g_icon.get_parent() as Control
	assert_true(row_ctl != null, "gear row container exists")
	assert_eq(row_ctl.tooltip_text, "", "gear row never uses built-in tooltip_text")
	var tip: Variant = row_ctl.get_meta(TooltipLayer.META, {})
	assert_true(tip is Dictionary and (tip as Dictionary).has("item_card"), "gear row attaches item_card tooltip metadata")

	var expected_col: Color = LinkStyle.style_of("item", str(int(v.gear[0].rarity)), "paper").colour
	var found_tinted: bool = false
	for l in row_ctl.find_children("*", "Label", true, false):
		var lbl := l as Label
		if lbl.text == str(rain.name) and lbl.get_theme_color("font_color") == expected_col:
			found_tinted = true
	assert_true(found_tinted, "gear row item name tinted in paper-surface rarity colour")
