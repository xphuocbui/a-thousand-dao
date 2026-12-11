extends DaoTestSuite
## Unit tests for Stage 3A Theme, Windows, Ergonomics & Accessibility polish
## (`MP-20`, `MP-21`, `MP-33`, `MP-34`).

const _UI := preload("res://src/ui/windows/window_ui_helpers.gd")


func after_test() -> void:
	UiSymbols.set_colourblind(false)


func test_ui_symbols_global_colourblind_and_explicit_override() -> void:
	UiSymbols.set_colourblind(false)
	assert_false(UiSymbols.is_colourblind())
	assert_eq(UiSymbols.path("hoa"), "res://assets/icons/symbols/elem_hoa.png")
	assert_eq(UiSymbols.good_hex(true), "#14523B")
	assert_eq(UiSymbols.bad_hex(true), "#84191B")
	assert_eq(UiSymbols.path("hoa", true), "res://assets/icons/symbols/elem_hoa_cb.png")

	UiSymbols.set_colourblind(true)
	assert_true(UiSymbols.is_colourblind())
	assert_eq(UiSymbols.path("hoa"), "res://assets/icons/symbols/elem_hoa_cb.png")
	assert_eq(UiSymbols.path("elem:moc"), "res://assets/icons/symbols/elem_moc_cb.png")
	assert_eq(UiSymbols.good_hex(true), "#1B5A8C")
	assert_eq(UiSymbols.bad_hex(true), "#8F3500")
	assert_true(UiSymbols.expand("{sym:hoa} {good:+10}").contains("elem_hoa_cb.png"))
	assert_true(UiSymbols.expand("{sym:hoa} {good:+10}").contains("#1B5A8C"))
	assert_true(UiSymbols.auto_decorate_line("Health +25").contains("#1B5A8C"))

	# Explicit cb=false still overrides global CB=true
	assert_eq(UiSymbols.path("hoa", false), "res://assets/icons/symbols/elem_hoa.png")
	assert_eq(UiSymbols.good_hex(true, false), "#14523B")
	assert_eq(UiSymbols.bad_hex(true, false), "#84191B")

	# TooltipLayer & BuildPreflightStrip honor global UiSymbols.is_colourblind()
	var tips: TooltipLayer = auto_free(TooltipLayer.new())
	add_child(tips)
	assert_true(tips._is_colourblind({}), "TooltipLayer inherits global UiSymbols colourblind state")
	assert_false(tips._is_colourblind({"colourblind": false}), "TooltipLayer respects explicit per-tip override")

	var host: VBoxContainer = auto_free(VBoxContainer.new())
	add_child(host)
	var ok_cb_pill: PanelContainer = BuildPreflightStrip.make_pill(host, "Ready", "ok", "CbOkPill")
	var ok_cb_sb: StyleBoxFlat = ok_cb_pill.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(ok_cb_sb.bg_color, BuildPreflightStrip.COL_OK_BG_CB, "BuildPreflightStrip uses CB cobalt ok palette")
	UiSymbols.set_colourblind(false)
	var ok_std_pill: PanelContainer = BuildPreflightStrip.make_pill(host, "Ready", "ok", "StdOkPill")
	var ok_std_sb: StyleBoxFlat = ok_std_pill.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(ok_std_sb.bg_color, BuildPreflightStrip.COL_OK_BG, "BuildPreflightStrip uses standard jade ok palette")


func test_window_ui_helpers_focus_now_skips_focus_accessibility_without_screen_reader() -> void:
	var host: Control = auto_free(Control.new())
	add_child(host)

	var all_btn: Button = Button.new()
	all_btn.focus_mode = Control.FOCUS_ALL
	host.add_child(all_btn)

	var a11y_lbl: Label = Label.new()
	a11y_lbl.focus_mode = Control.FOCUS_ACCESSIBILITY
	host.add_child(a11y_lbl)

	var none_lbl: Label = Label.new()
	none_lbl.focus_mode = Control.FOCUS_NONE
	host.add_child(none_lbl)

	_UI.focus_now(all_btn)
	assert_true(all_btn.has_focus(), "FOCUS_ALL control grabs focus normally")

	_UI.focus_now(a11y_lbl)
	assert_false(a11y_lbl.has_focus(), "FOCUS_ACCESSIBILITY control does not grab focus when screen reader is inactive")
	assert_true(all_btn.has_focus(), "focus stays on previous FOCUS_ALL control")

	_UI.focus_now(none_lbl)
	assert_false(none_lbl.has_focus(), "FOCUS_NONE control never grabs focus")


func test_abode_plant_plan_header_is_non_focusable() -> void:
	var abode: AbodeScreen = auto_free(AbodeScreen.new())
	add_child(abode)
	abode.show_view(AbodeScreen.sample_plant_plan_view(), "", false)
	var pp_head: Control = abode._headings.get("plant_plan") as Control
	assert_object(pp_head).is_not_null()
	assert_eq(pp_head.focus_mode, Control.FOCUS_NONE, "Plant Plan section heading is FOCUS_NONE (no blue focus box)")
	var ff: Control = abode.first_focus()
	assert_true(ff != pp_head, "AbodeScreen.first_focus() never targets Plant Plan heading")


func test_full_screen_host_right_context_badge_and_back_visibility() -> void:
	var host: FullScreenHost = auto_free(FullScreenHost.new())
	add_child(host)
	var abode: AbodeScreen = AbodeScreen.new()
	host.register(abode)
	var v: Dictionary = AbodeScreen.sample_view()
	host.open_view("abode", v)
	var res_pill: Control = host.find_child("HeaderResourcesPill", true, false) as Control
	var ctx_lbl: Label = host.find_child("ContextLabel", true, false) as Label
	assert_object(res_pill).is_not_null()
	assert_object(ctx_lbl).is_not_null()
	assert_true(res_pill.visible, "FullScreenTopBar right context pill is populated and visible")
	assert_true(ctx_lbl.text.strip_edges() != "", "Context label displays concise screen metric")

	assert_true(host.is_back_visible(), "Back button visible by default")
	host.set_back_visible(false)
	assert_false(host.is_back_visible(), "set_back_visible(false) hides Back button for post-death Succession")
	host.close_screen()
	assert_true(host.is_back_visible(), "close_screen() restores Back button visibility")
	host.open_view("abode", v)
	host.set_back_visible(false)
	host.open_view("abode", v)
	assert_true(host.is_back_visible(), "open_view() resets Back button visibility before screen-specific hiding")
	host.set_back_visible(false)
	host.reset_session()
	assert_true(host.is_back_visible(), "reset_session() restores Back button visibility")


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


func test_places_panel_sort_modes() -> void:
	var panel: PlacesPanel = auto_free(PlacesPanel.new())
	panel.compact = true
	add_child(panel)
	var rows: Array = [
		{"id": "p_here", "name": "Home Village", "region": "South", "kind": "village", "danger": 1, "match": 1.0, "development": 10, "here": true, "seasons": 0.0, "seasons_known": true, "holder": "", "actions": []},
		{"id": "p_far_qi", "name": "Azure Peak", "region": "North", "kind": "peak", "danger": 4, "match": 3.5, "development": 5, "here": false, "seasons": 4.0, "seasons_known": true, "holder": "", "actions": []},
		{"id": "p_city", "name": "Golden Seat", "region": "East", "kind": "great_seat", "danger": 2, "match": 2.1, "development": 95, "here": false, "seasons": 2.0, "seasons_known": true, "holder": "", "actions": []},
		{"id": "p_safe", "name": "Calm Hamlet", "region": "North", "kind": "town", "danger": 0, "match": 1.2, "development": 40, "here": false, "seasons": 1.0, "seasons_known": true, "holder": "", "actions": []},
	]
	panel.open_panel("Home Village", [], false, rows, [], null)
	assert_object(panel.find_child("PlacesSortOption", true, false)).is_not_null()
	assert_eq(panel.sort_mode(), "default")
	assert_eq(panel.visible_place_ids()[0], "p_here", "default mode pins current region and here first")

	panel.set_sort_mode("distance")
	assert_eq(panel.visible_place_ids(), ["p_here", "p_safe", "p_city", "p_far_qi"])

	panel.set_sort_mode("qi")
	assert_eq(panel.visible_place_ids(), ["p_far_qi", "p_city", "p_safe", "p_here"])

	panel.set_sort_mode("development")
	assert_eq(panel.visible_place_ids(), ["p_city", "p_safe", "p_here", "p_far_qi"])

	panel.set_sort_mode("danger")
	assert_eq(panel.visible_place_ids(), ["p_safe", "p_here", "p_city", "p_far_qi"])

	# Async route arrival in distance mode re-sorts deferred while preserving selection
	panel.set_sort_mode("distance")
	panel.select_place("p_far_qi")
	panel.set_seasons("p_far_qi", 0.5)
	await get_tree().process_frame
	assert_eq(panel.visible_place_ids(), ["p_here", "p_far_qi", "p_safe", "p_city"], "set_seasons re-sorts Distance mode")
	assert_eq(panel.selected_place_id(), "p_far_qi", "deferred distance re-sort preserves selection")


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
	assert_true(CharacterWindow.PORTRAIT_H_COMPACT <= 100.0, "compact portrait tightened for 720p above-the-fold fit")
	for tid in ["khi_van", "ngo_tinh", "can_cot", "than_hon", "dao_tam", "mi_luc"]:
		var tile: Control = win.find_child("Talent_" + tid, true, false) as Control
		assert_object(tile).is_not_null()
		assert_true(tile.custom_minimum_size.y <= 40.0, "compact Thiên Phú tile %s fits <= 40 px min height" % tid)
