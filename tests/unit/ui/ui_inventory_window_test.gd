extends DaoTestSuite
## InventoryWindow (design/ux/inventory.md): kind sections in order, equipped first, the rarity word, search that dims
## non-matches with diacritics folded, the slot chooser with a Replace confirm, eat with a confirm, the element chooser,
## look-only, the Esc order and the empty inventory.

const CFG := {"rarity_words": {"1": "Phàm", "2": "Hạ", "3": "Trung", "4": "Thượng", "5": "Cực", "6": "Thánh"},
	"inventory": {"kind_order": [["artifact", "Pháp bảo"], ["cong_phap", "Công pháp"], ["pill", "Đan dược"], ["treasure", "Bảo vật"],
		["talisman", "Phù lục"], ["herb", "Linh thảo"], ["material", "Tài liệu"]]}}


static func _view() -> Dictionary:
	return {"stones": 1240, "gear": {"base_used": 1, "base_total": 5, "extra_used": 1, "extra_limit": 1, "unslotted": 1}, "items": [
		{"id": "a1", "kind": "artifact", "name": "Hắc Thiết Giáp", "rarity": 2, "text": "armour", "fact": "ATK 0 · DEF 18", "equipped": false, "slot": "",
			"fits": ["armour", "extra"], "displaces": {}, "compare": [], "verbs": [{"id": "equip", "label": "Equip…", "reason": ""}]},
		{"id": "a2", "kind": "artifact", "name": "Thanh Phong Kiếm", "rarity": 3, "text": "sword", "fact": "ATK 42 · DEF 0", "equipped": true, "slot": "weapon",
			"verbs": [{"id": "unequip", "label": "Unequip", "reason": ""}, {"id": "nurture", "label": "Nurture", "reason": ""}]},
		{"id": "a3", "kind": "artifact", "name": "Cổ Kiếm", "rarity": 4, "text": "old sword", "fact": "ATK 50 · DEF 0", "equipped": false, "slot": "",
			"fits": ["weapon", "extra"], "displaces": {"weapon": "Thanh Phong Kiếm"},
			"compare": [{"label": "ATK", "mine": 50.0, "equipped": 42.0, "against": "Thanh Phong Kiếm"}], "verbs": [{"id": "equip", "label": "Equip…", "reason": ""}]},
		{"id": "a4", "kind": "artifact", "name": "Vòng Ngọc", "rarity": 1, "text": "ring", "fact": "ATK 0 · DEF 2", "equipped": true, "slot": "unslotted",
			"verbs": [{"id": "unequip", "label": "Unequip", "reason": ""}]},
		{"id": "p1", "kind": "pill", "name": "Tụ Khí Đan", "rarity": 1, "text": "pill", "fact": "x3 · phẩm 1", "equipped": false,
			"verbs": [{"id": "use_item", "label": "Eat", "reason": "", "confirm": true}]},
		{"id": "m1", "kind": "cong_phap", "name": "Bạch Kim Bí Điển", "rarity": 3, "text": "manual", "fact": "main · known", "known": true, "equipped": false,
			"verbs": [{"id": "learn", "label": "Read", "reason": "you already know it"}]},
		{"id": "t1", "kind": "treasure", "name": "Linh Căn Quả", "rarity": 4, "text": "fruit", "fact": "grows an element", "equipped": false,
			"verbs": [{"id": "use_item", "label": "Use", "reason": "", "confirm": true}]},
	]}


func _window(v: Dictionary = _view(), locked: bool = false) -> InventoryWindow:
	var w: InventoryWindow = auto_free(InventoryWindow.new())
	w.cfg = CFG
	add_child(w)
	w.show_view(v, "", locked)
	return w


static func _find(root: Node, name: String) -> Node:
	return root.find_child(name, true, false)


func test_kind_sections_come_in_the_fixed_order() -> void:
	var w := _window()
	assert_eq(w.section_keys(), ["artifact", "cong_phap", "pill", "treasure"])


func test_equipped_pieces_come_first_and_rows_carry_the_rarity_word() -> void:
	var w := _window()
	var order: Array = []
	for c in w.body.find_children("Item_a*", "Button", true, false):   # the rows sit in each kind's inset
		if c is Button and str(c.name).begins_with("Item_a"):
			order.append(str(c.name).trim_prefix("Item_"))
	assert_eq(order.slice(0, 2), ["a2", "a4"], "equipped first (the unslotted ring is equipped too)")
	assert_true(w.row_of("a3").accessibility_name.contains("Thượng"), "the rarity word, not colour alone (the tile shows the name; the word is in its name and tooltip)")
	assert_true(w.row_of("a4").accessibility_name.contains("unslotted"), "unslotted in words")


func test_search_dims_the_rest_and_folds_diacritics() -> void:
	var w := _window()
	w._search.text = "thanh phong"
	w._on_search(w._search.text)
	assert_eq(w.row_of("a2").modulate.a, 1.0, "the match stays full")
	assert_true(w.row_of("p1").modulate.a < 1.0, "a non-match is dimmed, not removed")
	assert_true(w._count.text.contains("1 of"), "the match count")


func test_a_kind_chip_hides_that_kind() -> void:
	var w := _window()
	w._on_chip(false, "pill")
	assert_false(w.section_keys().has("pill"))
	assert_true(w.row_of("p1") == null)


func test_a_free_slot_equips_at_once() -> void:
	var w := _window()
	var got: Array = []
	w.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	w.row_of("a1").pressed.emit()
	(_find(w, "Verb_equip") as Button).pressed.emit()
	assert_true(_find(w, "SlotChooser") != null, "the slot chooser opens")
	assert_true(_find(w, "Slot_weapon") == null, "only fitting slots")
	(_find(w, "Slot_armour") as Button).pressed.emit()
	assert_eq(got, [["equip", ["a1", "armour"]]])


func test_an_occupied_slot_asks_to_replace_first() -> void:
	var w := _window()
	var got: Array = []
	w.action_requested.connect(func(a: String, args: Array): got.append(a))
	w.row_of("a3").pressed.emit()
	(_find(w, "Verb_equip") as Button).pressed.emit()
	(_find(w, "Slot_weapon") as Button).pressed.emit()
	assert_eq(got, [], "armed, not equipped")
	(_find(w, "Confirm") as Button).pressed.emit()
	assert_eq(got, ["equip"])


func test_eating_a_pill_arms_first_and_cancel_emits_nothing() -> void:
	var w := _window()
	var got: Array = []
	w.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	w.row_of("p1").pressed.emit()
	(_find(w, "Verb_use_item") as Button).pressed.emit()
	(_find(w, "Cancel") as Button).pressed.emit()
	assert_eq(got, [])
	(_find(w, "Verb_use_item") as Button).pressed.emit()
	(_find(w, "Confirm") as Button).pressed.emit()
	assert_eq(got, [["use_item", ["p1", ""]]])


func test_a_treasure_that_asks_for_an_element_opens_the_element_chooser() -> void:
	var w := _window()
	var got: Array = []
	w.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	w.ask_element("t1", ["hoa", "thuy"], ["Choose…", "Hỏa: x1.2", "Thủy: x1.1"])
	assert_true(str((_find(w, "Element_hoa") as Button).text).contains("Hỏa: x1.2"), "the preview line after the header")
	(_find(w, "Element_thuy") as Button).pressed.emit()
	assert_eq(got, [["use_item", ["t1", "thuy"]]])


func test_read_is_greyed_for_a_known_manual_and_unequip_runs_at_once() -> void:
	var w := _window()
	w.row_of("m1").pressed.emit()
	assert_true((_find(w, "Verb_learn") as Button).disabled, "already known")
	var got: Array = []
	w.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	w.row_of("a2").pressed.emit()
	(_find(w, "Verb_unequip") as Button).pressed.emit()
	assert_eq(got, [["unequip", ["a2"]]])
	assert_true(_find(w, "Verb_nurture") != null, "nurture on an equipped piece")


func test_look_only_disables_every_verb() -> void:
	var w := _window(_view(), true)
	w.row_of("p1").pressed.emit()
	var b: Button = _find(w, "Verb_use_item")
	assert_true(b.disabled and b.accessibility_name.contains("locked"))


func test_esc_closes_the_chooser_then_the_row_then_lets_the_window_close() -> void:
	var w := _window()
	w.row_of("a1").pressed.emit()
	(_find(w, "Verb_equip") as Button).pressed.emit()
	assert_true(w.cancel_inline(), "the chooser")
	assert_true(_find(w, "SlotChooser") == null)
	assert_true(w.cancel_inline(), "the expanded row")
	assert_eq(w.expanded(), "")
	assert_false(w.cancel_inline(), "nothing left: the window closes")


func test_an_empty_inventory_says_so() -> void:
	var w := _window({"stones": 0, "gear": {}, "items": []})
	var found: bool = false
	for c in w.body.find_children("*", "Label", true, false):
		if c is Label and (c as Label).text == "You carry nothing yet.":
			found = true
	assert_true(found)


func test_the_read_and_build_of_two_hundred_items_is_quick() -> void:
	var v := _view()
	var many: Array = []
	for i in 200:
		var it: Dictionary = (v.items[i % v.items.size()] as Dictionary).duplicate(true)
		it["id"] = "x%d" % i
		many.append(it)
	v["items"] = many
	var t0: int = Time.get_ticks_usec()
	var w := _window(v)
	var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	assert_eq(w.body.find_children("Item_*", "Button", true, false).size(), 200, "all rows built")
	assert_true(ms < 250.0, "built in %.0f ms (spec 50 ms for read + build; the headless debug build is slower)" % ms)


func test_the_equipped_panel_shows_every_slot_and_the_selected_item_opens_in_its_panel() -> void:
	var v := _view()
	v["slots"] = [{"slot": "weapon", "size": 1, "items": [{"id": "a2", "name": "Thanh Phong Kiếm", "icon": "", "rarity": 3}]},
		{"slot": "ring", "size": 2, "items": []}]
	var w := _window(v)
	assert_true(_find(w, "Socket_weapon_0") is Button, "the weapon slot holds its piece")
	assert_true(_find(w, "Equipped") != null and _find(w, "Selected") != null)
	w.row_of("p1").pressed.emit()
	var sel: Node = _find(w, "Selected")
	assert_true(sel.find_child("Verbs", true, false) != null, "the chosen item's verbs sit in the Selected panel")


func test_compact_720p_keeps_grid_and_equipped_visible_side_by_side() -> void:
	var w: InventoryWindow = auto_free(InventoryWindow.new())
	w.cfg = CFG
	w.compact = true
	add_child(w)
	w.show_view(_view(), "", false)
	w.row_of("a2").pressed.emit()
	assert_true(w._side_scroll.visible, "compact 720p keeps side pane open so Selected never hides the item grid")
	assert_true(w.side.is_ancestor_of(_find(w, "Selected")), "Selected sits in the side pane, not above the grid")
	assert_true(w.side.is_ancestor_of(_find(w, "Equipped")), "Equipped sits in the side pane")
	assert_true(w.body.is_ancestor_of(w.row_of("a2")), "item grid tiles remain directly in the scrolling body")
	# Compact 720p tiles: ~44px icon + 2-line 12px wrapped name with vertical expansion
	var tile: Button = w.row_of("a2")
	var ic: TextureRect = tile.find_child("ItemIcon", true, false) as TextureRect
	var nm: Label = tile.find_child("ItemName", true, false) as Label
	assert_true(ic != null and ic.custom_minimum_size.x <= 44.0, "compact tile uses ~44px icon")
	assert_true(nm != null and nm.max_lines_visible == 2 and nm.get_theme_font_size("font_size") == 12,
		"compact tile uses 2-line 12px wrapped item name")
	assert_eq(nm.size_flags_vertical, Control.SIZE_EXPAND_FILL, "tile name expands vertically so 2 lines never collapse to 1-line ellipsis")
	# Compact Selected places action buttons directly below stats (above flavor text)
	var sel: VBoxContainer = _find(w, "Selected") as VBoxContainer
	var verbs: Control = sel.find_child("Verbs", true, false) as Control
	var flavor: Control = sel.find_child("FlavorText", true, false) as Control
	assert_true(verbs != null and flavor != null, "Selected has both Verbs and FlavorText")
	assert_true(verbs.get_index() < flavor.get_index(), "compact Selected places action buttons above flavor text so they stay above the fold")


func test_no_raw_warning_emoji_and_clean_tile_wrapping() -> void:
	var w := _window()
	for lbl in w.find_children("*", "Label", true, false):
		assert_false((lbl as Label).text.contains("⚠"), "no raw OS warning emoji: %s" % (lbl as Label).text)
	assert_true(_find(w, "UnslottedBadge") != null, "themed unslotted warning badge shown")
	var nm: Label = w.row_of("a2").find_child("ItemName", true, false) as Label
	assert_true(nm != null and nm.max_lines_visible >= 2, "item tile wraps cleanly over multiple lines")
	assert_eq(nm.get_theme_font_size("font_size"), 14, "tile name uses 14 px floor to avoid premature ellipsis")
	assert_eq(nm.size_flags_vertical, Control.SIZE_EXPAND_FILL, "tile name fills available vertical space")


func test_1080p_long_artifact_titles_step_down_font_size_for_clean_wrapping() -> void:
	var w := _window(InventoryWindow.sample_view(true))
	var tortoise_tile: Button = w.row_of("c1")
	var phoenix_tile: Button = w.row_of("c0")
	var tortoise_nm: Label = tortoise_tile.find_child("ItemName", true, false) as Label
	var phoenix_nm: Label = phoenix_tile.find_child("ItemName", true, false) as Label
	assert_eq(phoenix_tile.custom_minimum_size, Vector2(142, 120), "1080p tile height fits 4 rows cleanly in viewport")
	assert_true(tortoise_nm != null and tortoise_nm.get_theme_font_size("font_size") == 13 and tortoise_nm.max_lines_visible == 2,
		"long title (~41 chars) steps down to 13px clamped to 2 lines")
	assert_true(phoenix_nm != null and phoenix_nm.get_theme_font_size("font_size") == 12 and phoenix_nm.max_lines_visible == 2,
		"ultra-long title (~63 chars) steps down to 12px clamped to 2 lines so ellipsis triggers cleanly")
	assert_eq(phoenix_nm.text_overrun_behavior, TextServer.OVERRUN_TRIM_ELLIPSIS, "long item name uses clean ellipsis trim")
	assert_true(phoenix_nm.clip_text, "long item name enables clip_text so text never bleeds past card edge")


func test_active_category_chip_has_2px_antique_brass_highlight_border() -> void:
	var w := _window()
	var chip_all: Button = _find(w, "Chip_all") as Button
	var chip_art: Button = _find(w, "Chip_artifact") as Button
	var chip_pill: Button = _find(w, "Chip_pill") as Button
	assert_true(chip_all != null and chip_art != null and chip_pill != null, "category chips present")
	var all_sb: StyleBoxFlat = chip_all.get_theme_stylebox(&"normal") as StyleBoxFlat
	assert_true(all_sb != null and all_sb.border_color == Illustrated.BRASS and all_sb.border_width_left == 2 and all_sb.border_width_top == 2 and all_sb.border_width_right == 2 and all_sb.border_width_bottom == 2,
		"All chip carries crisp 2px antique-brass (#C9A25A) highlight border when all categories are shown")
	var art_idle_sb: StyleBoxFlat = chip_art.get_theme_stylebox(&"pressed") as StyleBoxFlat
	assert_true(art_idle_sb != null and art_idle_sb.border_width_left == 1 and art_idle_sb.border_color != Illustrated.BRASS,
		"individual category chips stay secondary while All is the active tab")
	# Filtering to a subset moves the 2px antique-brass highlight onto active category chips and off All.
	w._on_chip(false, "pill")
	var all_off_sb: StyleBoxFlat = (_find(w, "Chip_all") as Button).get_theme_stylebox(&"normal") as StyleBoxFlat
	var art_on_sb: StyleBoxFlat = (_find(w, "Chip_artifact") as Button).get_theme_stylebox(&"pressed") as StyleBoxFlat
	var pill_off_btn: Button = _find(w, "Chip_pill") as Button
	var pill_off_sb: StyleBoxFlat = pill_off_btn.get_theme_stylebox(&"normal") as StyleBoxFlat
	assert_true(all_off_sb != null and all_off_sb.border_width_left == 1 and all_off_sb.border_color != Illustrated.BRASS,
		"All drops active highlight when a category filter is narrowed")
	assert_true(art_on_sb != null and art_on_sb.border_color == Illustrated.BRASS and art_on_sb.border_width_left == 2,
		"shown category chip carries 2px antique-brass (#C9A25A) border when filtering")
	assert_true(pill_off_sb != null and pill_off_sb.border_width_left == 1 and pill_off_btn.modulate.a < 1.0,
		"hidden category chip stays muted with 1px dim border")
	# Restoring All returns the 2px antique-brass border to Chip_all.
	(_find(w, "Chip_all") as Button).pressed.emit()
	var all_back_sb: StyleBoxFlat = (_find(w, "Chip_all") as Button).get_theme_stylebox(&"normal") as StyleBoxFlat
	assert_true(all_back_sb != null and all_back_sb.border_color == Illustrated.BRASS and all_back_sb.border_width_left == 2,
		"clicking All restores 2px antique-brass highlight to All")


func test_unslotted_warning_uses_singular_and_plural_grammar() -> void:
	# Singular (1 unslotted piece)
	var v1 := _view()
	v1.gear["unslotted"] = 1
	var w1 := _window(v1)
	var warn1: Label = _find(w1, "UnslottedWarning") as Label
	assert_true(warn1 != null, "unslotted warning label rendered for count 1")
	assert_eq(warn1.text, "1 equipped piece unslotted: it adds nothing until a slot is free.",
		"singular unslotted grammar uses piece / it adds")
	assert_false(warn1.text.contains("piece(s)"), "no piece(s) placeholder")

	# Plural (2 unslotted pieces)
	var v2 := _view()
	v2.gear["unslotted"] = 2
	var w2 := _window(v2)
	var warn2: Label = _find(w2, "UnslottedWarning") as Label
	assert_true(warn2 != null, "unslotted warning label rendered for count 2")
	assert_eq(warn2.text, "2 equipped pieces unslotted: they add nothing until a slot is free.",
		"plural unslotted grammar uses pieces / they add")
	assert_false(warn2.text.contains("piece(s)"), "no piece(s) placeholder")


func _grid_item_ids(win: InventoryWindow, section_key: String) -> Array[String]:
	var grid: Control = win.find_child("Grid_" + section_key, true, false) as Control
	var out: Array[String] = []
	if grid == null:
		return out
	for child in grid.get_children():
		var nm: String = str(child.name)
		if nm.begins_with("Item_"):
			out.append(nm.trim_prefix("Item_"))
	return out


func test_inventory_sort_modes_and_workshop_quick_jump_buttons() -> void:
	var win: InventoryWindow = auto_free(InventoryWindow.new())
	win.compact = true
	add_child(win)

	var make_it := func(
		id: String, kind: String, name: String, rarity: int, tier: int, val: int, wt: float, eq: bool = false
	) -> Dictionary:
		return {
			"id": id,
			"kind": kind,
			"name": name,
			"rarity": rarity,
			"tier": tier,
			"value": val,
			"weight": wt,
			"qty": 1,
			"equipped": eq,
			"slot": "weapon" if eq else "",
			"known": false,
			"fact": "T%d" % tier,
			"text": "",
			"fits": [],
			"displaces": {},
			"compare": [],
			"verbs": [],
			"icon": "",
		}

	var inv_view := {
		"stones": 500,
		"gear": {"base_used": 1, "base_total": 5, "extra_used": 0, "extra_limit": 2, "unslotted": 0},
		"items": [
			make_it.call("a_eq", "artifact", "Alpha Sword", 2, 1, 100, 5.0, true),
			make_it.call("a_rare", "artifact", "Beta Blade", 5, 2, 300, 8.0, false),
			make_it.call("a_tier", "artifact", "Gamma Spear", 3, 5, 200, 2.0, false),
			make_it.call("a_val", "artifact", "Delta Bell", 4, 3, 900, 12.0, false),
			make_it.call("bp_1", "artifact_blueprint", "Sword Blueprint", 2, 2, 80, 1.0),
			make_it.call("mat_1", "material", "Spirit Iron", 2, 1, 40, 2.0),
			make_it.call("herb_1", "herb", "Spirit Grass", 2, 1, 30, 1.0),
			make_it.call("tal_1", "talisman", "Flame Talisman", 2, 1, 25, 1.0),
			make_it.call("egg_1", "beast_egg", "Azure Fox Egg", 3, 2, 400, 3.0),
			make_it.call("brood_1", "insect_brood", "Jade Wasp Brood", 2, 1, 200, 2.0),
		],
	}
	win.show_view(inv_view, "", false)

	assert_object(win.find_child("InventorySortOption", true, false)).is_not_null()
	assert_eq(win.sort_mode(), "default")
	assert_eq(_grid_item_ids(win, "artifact"), ["a_eq", "a_rare", "a_val", "a_tier"])

	win.set_sort_mode("rarity")
	assert_eq(_grid_item_ids(win, "artifact"), ["a_rare", "a_val", "a_tier", "a_eq"])

	win.set_sort_mode("tier")
	assert_eq(_grid_item_ids(win, "artifact"), ["a_tier", "a_val", "a_rare", "a_eq"])

	win.set_sort_mode("value")
	assert_eq(_grid_item_ids(win, "artifact"), ["a_val", "a_rare", "a_tier", "a_eq"])

	win.set_sort_mode("weight")
	assert_eq(_grid_item_ids(win, "artifact"), ["a_tier", "a_eq", "a_rare", "a_val"])

	# Verify matching workshop quick-jump buttons emit existing navigation actions cleanly
	var opened: Array = []
	win.open_requested.connect(func(k: String, s: String, sec: String): opened.append([k, s, sec]))
	for spec in [
		["OpenRefiningBtn", "refining"],
		["OpenRefiningMatBtn", "refining"],
		["OpenAbodeBtn", "abode"],
		["OpenBeastsBtn", "beasts"],
		["OpenBeastsBroodBtn", "beasts"],
		["OpenWorkshopBtn", "talismans"],
	]:
		var btn: Button = win.find_child(str(spec[0]), true, false) as Button
		assert_object(btn).is_not_null()
		opened.clear()
		btn.pressed.emit()
		assert_eq(opened.size(), 1, "%s emits open_requested once" % str(spec[0]))
		assert_eq(str(opened[0][0]), str(spec[1]), "%s targets %s" % [str(spec[0]), str(spec[1])])


func _market_buy_order(win: MarketWindow) -> Array[String]:
	var out: Array[String] = []
	var sec: Control = win.find_child("SectionHeader_buy_pill", true, false) as Control
	var host: Node = sec.get_parent() if sec != null else win.body
	for ch in host.get_children():
		var nm: String = str(ch.name)
		if nm.begins_with("MarketRow_buy_"):
			out.append(nm.trim_prefix("MarketRow_buy_"))
	return out


func test_market_sort_modes_and_compact_chrome_budget() -> void:
	var win: MarketWindow = auto_free(MarketWindow.new())
	win.compact = true
	add_child(win)
	var v: Dictionary = MarketWindow.sample_view("plain", false)
	v["buy"] = [
		{"id": "p_hi", "kind": "pill", "name": "Expensive Pill", "rarity": 3, "tier": 2, "qty": 1, "price": 500, "markup_pct": 20, "weight_unit": 1},
		{"id": "p_deal", "kind": "pill", "name": "Bargain Pill", "rarity": 2, "tier": 1, "qty": 1, "price": 180, "markup_pct": -25, "weight_unit": 1},
		{"id": "p_tier", "kind": "pill", "name": "Apex Pill", "rarity": 4, "tier": 4, "qty": 1, "price": 320, "markup_pct": 5, "weight_unit": 1},
	]
	win.show_view(v, "buy", false)

	assert_object(win.find_child("MarketSortOption", true, false)).is_not_null()
	assert_true(win.sticky_chrome_height() <= 110.0, "compact MarketWindow sticky chrome stays <= 110 px")

	win.set_sort_mode("bargain")
	assert_eq(_market_buy_order(win), ["p_deal", "p_tier", "p_hi"])

	win.set_sort_mode("price_asc")
	assert_eq(_market_buy_order(win), ["p_deal", "p_tier", "p_hi"])

	win.set_sort_mode("price_desc")
	assert_eq(_market_buy_order(win), ["p_hi", "p_tier", "p_deal"])

	win.set_sort_mode("tier")
	assert_eq(_market_buy_order(win), ["p_tier", "p_hi", "p_deal"])


func test_character_window_compact_720p_thien_phu_tightening() -> void:
	var win: CharacterWindow = auto_free(CharacterWindow.new())
	win.compact = true
	add_child(win)
	var v := {
		"id": "p1",
		"name": "Lâm Phong",
		"alive": true,
		"is_player": true,
		"age": 20,
		"lifespan": 120,
		"realm_index": 0,
		"realm_label": "Luyện Khí Tầng 1",
		"level": 1,
		"layer": 1,
		"sect": "",
		"rank": "",
		"power": 100,
		"cultivation": {
			"tu_vi": 50.0,
			"requirement": 100.0,
			"rate": 12.0,
			"seasons_to_next": 5,
			"held": false,
			"top": false,
			"bottleneck": {},
		},
		"talents": [
			{"id": "khi_van", "name": "Khí vận", "value": 60, "grade": "Trung"},
			{"id": "ngo_tinh", "name": "Ngộ tính", "value": 72, "grade": "Thượng"},
			{"id": "can_cot", "name": "Căn cốt", "value": 55, "grade": "Trung"},
			{"id": "than_hon", "name": "Thần hồn", "value": 64, "grade": "Trung"},
			{"id": "dao_tam", "name": "Đạo tâm", "value": 70, "grade": "Thượng"},
			{"id": "mi_luc", "name": "Mị lực", "value": 58, "grade": "Trung"},
		],
		"roots": {"tier": "Tam Linh Căn", "speed": 1.0, "elements": [], "variants": []},
		"vitals": [],
		"traits": [],
		"slots": [],
		"known": [],
		"cong_phap": [],
	}
	win.show_view(v, "", false)
	assert_true(CharacterWindow.PORTRAIT_H_COMPACT <= 120.0, "compact portrait tightened for 720p above-the-fold fit")
	for tid in ["khi_van", "ngo_tinh", "can_cot", "than_hon", "dao_tam", "mi_luc"]:
		var tile: Control = win.find_child("Talent_" + tid, true, false) as Control
		assert_object(tile).is_not_null()
		assert_true(tile.custom_minimum_size.y <= 40.0, "compact Thiên Phú tile %s fits <= 40 px min height" % tid)


func _arm_pill_p1(w: InventoryWindow) -> Button:
	w.row_of("p1").pressed.emit()
	(_find(w, "Verb_use_item") as Button).pressed.emit()
	var confirm_btn: Button = _find(w, "Confirm") as Button
	assert_true(confirm_btn != null, "Confirm button appears after arming use_item on p1")
	assert_false(w._armed.is_empty(), "armed state populated for p1")
	return confirm_btn


func test_inline_confirm_clears_when_category_chip_hides_armed_item() -> void:
	var w := _window()
	var got: Array = []
	w.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	var stale_confirm: Button = _arm_pill_p1(w)

	w._on_chip(false, "pill")
	assert_true(w._armed.is_empty(), "hiding pill category clears armed inline confirm")
	assert_true(_find(w, "Confirm") == null, "Confirm button removed once p1 is filtered out by chip")
	assert_true(w.row_of("p1") == null, "p1 tile hidden by pill chip")
	if is_instance_valid(stale_confirm):
		stale_confirm.pressed.emit()
	assert_eq(got, [], "stale Confirm button emits zero actions for hidden p1")

	# Deliberate confirmation on a still-visible item emits its exact item ID.
	w.row_of("t1").pressed.emit()
	(_find(w, "Verb_use_item") as Button).pressed.emit()
	(_find(w, "Confirm") as Button).pressed.emit()
	assert_eq(got, [["use_item", ["t1", ""]]], "confirming visible t1 emits exact expected item ID")


func test_inline_confirm_clears_when_search_hides_armed_item() -> void:
	var w := _window()
	var got: Array = []
	w.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	var stale_confirm: Button = _arm_pill_p1(w)

	w._search.text = "thanh phong"
	w._on_search(w._search.text)
	assert_true(w._armed.is_empty(), "search dimming p1 clears armed inline confirm")
	assert_true(_find(w, "Confirm") == null, "Confirm button removed when search excludes p1")
	assert_true(w.row_of("p1").modulate.a < 1.0, "p1 remains dimmed by non-matching search")
	assert_eq(w.row_of("a2").modulate.a, 1.0, "matching item a2 stays full opacity")
	if is_instance_valid(stale_confirm):
		stale_confirm.pressed.emit()
	assert_eq(got, [], "stale Confirm emits zero actions after search hides p1")

	# Clearing search and deliberately confirming still-expanded p1 emits exact expected ID.
	w._search.text = ""
	w._on_search("")
	assert_eq(w.expanded(), "p1", "p1 remains selected after clearing search")
	(_find(w, "Verb_use_item") as Button).pressed.emit()
	(_find(w, "Confirm") as Button).pressed.emit()
	assert_eq(got, [["use_item", ["p1", ""]]], "deliberate confirm on visible p1 emits p1")


func test_inline_confirm_clears_on_sort_reorder_and_rearm_emits_exact_id() -> void:
	var w := _window()
	var got: Array = []
	w.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	var stale_confirm: Button = _arm_pill_p1(w)

	w.set_sort_mode("rarity")
	assert_eq(w.sort_mode(), "rarity", "sort mode updated to rarity")
	assert_true(w._armed.is_empty(), "sort reorder clears armed inline confirm")
	assert_true(_find(w, "Confirm") == null, "Confirm button removed after sort reorder")
	if is_instance_valid(stale_confirm):
		stale_confirm.pressed.emit()
	assert_eq(got, [], "stale Confirm emits zero actions after sort reorder")

	# Deliberate re-arm and confirm on still-visible p1 emits exact ID.
	(_find(w, "Verb_use_item") as Button).pressed.emit()
	(_find(w, "Confirm") as Button).pressed.emit()
	assert_eq(got, [["use_item", ["p1", ""]]], "re-armed confirm on visible p1 emits p1")


func test_inline_confirm_clears_on_locale_refresh_without_stale_emission() -> void:
	var w := _window()
	var got: Array = []
	w.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	var stale_confirm: Button = _arm_pill_p1(w)

	w.loc = TestFixtures.test_loc("vi", game_data())
	w.refresh_locale()
	assert_true(w._armed.is_empty(), "refresh_locale clears armed inline confirm")
	assert_true(_find(w, "Confirm") == null, "Confirm button removed across locale refresh")
	if is_instance_valid(stale_confirm):
		stale_confirm.pressed.emit()
	assert_eq(got, [], "stale Confirm emits zero actions after refresh_locale")

	# Deliberate re-arm after locale refresh emits exact item ID.
	(_find(w, "Verb_use_item") as Button).pressed.emit()
	(_find(w, "Confirm") as Button).pressed.emit()
	assert_eq(got, [["use_item", ["p1", ""]]], "deliberate confirm after locale refresh emits p1")


func test_inline_confirm_clears_when_view_replaced_without_armed_item() -> void:
	var w := _window()
	var got: Array = []
	w.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	var stale_confirm: Button = _arm_pill_p1(w)

	var v_without_p1: Dictionary = _view()
	v_without_p1["items"] = Array(v_without_p1["items"]).filter(func(it): return str(it.id) != "p1")
	w.show_view(v_without_p1, "", false)
	assert_true(w._armed.is_empty(), "replacing view without p1 clears armed inline confirm")
	assert_true(_find(w, "Confirm") == null, "Confirm button absent after p1 removed from view")
	assert_true(w.row_of("p1") == null, "p1 tile absent in replacement view")
	assert_eq(w.expanded(), "", "stale expanded id p1 clears cleanly when removed from view")
	if is_instance_valid(stale_confirm):
		stale_confirm.pressed.emit()
	assert_eq(got, [], "stale Confirm emits zero actions for removed p1")

	# Deliberate confirmation on still-present item t1 emits t1.
	w.row_of("t1").pressed.emit()
	(_find(w, "Verb_use_item") as Button).pressed.emit()
	(_find(w, "Confirm") as Button).pressed.emit()
	assert_eq(got, [["use_item", ["t1", ""]]], "deliberate confirm on remaining item t1 emits t1")

