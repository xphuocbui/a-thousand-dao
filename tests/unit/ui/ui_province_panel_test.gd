extends DaoTestSuite
## The province window (design/ux/province-panel.md, draft; in the window host since 2026-11-24) and the map's province lookup (Provinces rule 1's tile
## index): the panel shows one record's name, holder, four numbers and five sections; open land under the cursor resolves to
## its province. Fixture records are built here, not read from the shipped data.


func _settlement() -> Dictionary:
	return {"id": 7, "key": "prov_test", "region": 3, "kind": "settlement", "seat_kind": "town", "seat_place": null,
		"name": "Thử Trấn", "name_han": "試鎮", "gloss": "Trial Town", "lore": "A town of trials.",
		"tiles": 90, "centre": [10, 10], "land": {"grassland": 0.7, "temperate_forest": 0.3}, "river_tiles": 4,
		"road_tiles": 6, "coast": false, "elev_mean": 120.0, "elev_max": 300.0,
		"places": [{"id": 5, "name": "Cổ Tự", "name_han": "古寺", "kind": "ruin", "new": false},
			{"slot": "prov_test_mine_1", "name": "Thiết Khoáng", "name_han": "鐵礦", "kind": "mine", "new": true, "proposal": false}],
		"stats": {"population": 4.0, "capacity": 4.8, "production": {"herb1": 300.0, "ore1": 120.0},
			"own_output": {"herb1": 250.0, "ore1": 120.0}, "main_good": "herb1", "secondary_goods": ["ore1"],
			"buildings": [{"kind": "road", "name": "Road", "level": 1}, {"kind": "granary", "name": "Granary", "level": 2}],
			"slots": 3, "infrastructure": 640, "infra_old": 0, "usage": 420, "access": 1.0, "development": 7}}


func _window(v: Dictionary) -> ProvinceWindow:
	var w := ProvinceWindow.new()
	add_child(w)
	auto_free(w)
	w.show_view(v, "", false)
	return w


func _view(extra: Dictionary = {}) -> Dictionary:
	var v := _settlement()
	v["region_name"] = "Thử Vực"
	v["holder_name"] = "Thử Tông"
	v["place_ids"] = {"5": "l5"}
	v["art_order"] = [-1]   # no painting
	v.merge(extra, true)
	return v


func test_the_window_shows_the_name_holder_and_four_numbers() -> void:
	# Arrange / Act
	var w := _window(_view())
	# Assert
	assert_eq(w.kind(), "provinces", "its kind in the host")
	assert_eq(w.window_title(w.view), "Thử Trấn", "the province's name is the title")
	var texts: Array = w.header.find_children("*", "Label", true, false).map(func(c): return (c as Label).text)
	assert_true(texts.any(func(t): return str(t).contains("試鎮")), "the Chinese name in the header banner cartouche")
	assert_true(texts.any(func(t): return str(t).contains("Thử Tông")), "the holder in the banner subtitle")
	var strip: GridContainer = w.header.find_child("StatStrip", true, false) as GridContainer
	assert_true(strip != null, "Illustrated stat tile strip exists")
	assert_eq(strip.get_child_count(), 4, "population, development, access, main good")
	var tabs: HBoxContainer = w.header.find_child("SectionTabs", true, false) as HBoxContainer
	assert_true(tabs != null and tabs.get_child_count() == 5, "five sticky section jump tabs on one line")


func test_each_section_shows_its_part_of_the_record() -> void:
	var w := _window(_view())
	assert_eq(w.section_keys(), ["overview", "places", "economy", "works", "modifiers"], "five sections, jump targets")
	assert_true(w.section_text("overview").contains("A town of trials."), "Overview: the lore")
	assert_true(w.section_text("places").contains("Thiết Khoáng"), "Places: every place")
	assert_true(w.section_text("places").contains("NEW"), "Places: new place shows NEW badge")
	assert_true(w.section_text("economy").contains("50 from the wilds"), "Economy: the gathered share is its own line")
	assert_true(w.section_text("works").contains("2 / 3"), "Works: buildings standing of slots")
	assert_true(w.works_wing().find_child("EmptySlotTile_0", true, false) != null, "and the open empty '+' slot tile")
	assert_true(w.section_text("modifiers").contains("No modifiers"), "Modifiers: says so when there are none")


func test_a_known_place_link_opens_its_place_panel() -> void:
	var w := _window(_view())
	var seen: Array = []
	w.open_requested.connect(func(k, sub, _sec): seen.append([k, sub]))
	w._on_link("5")
	w._on_link("99")   # not known: no link
	assert_eq(seen, [["place", "l5"]], "the session id of the known place")


func test_a_wilderness_province_shows_what_it_passes_on_and_no_population() -> void:
	var v := _view()
	v.kind = "wilderness"
	v.stats.access = null
	v.passes_to = [{"province": "prov_a", "share": 0.75}, {"province": "prov_b", "share": 0.25}]
	var w := _window(v)
	assert_true(w.section_text("economy").contains("prov_a  75 %"), "its output's share to each gatherer")
	var pop_tile: PanelContainer = w.header.find_child("Stat_population", true, false) as PanelContainer
	assert_eq((pop_tile.find_child("TileValue", true, false) as Label).text, "—", "no population in the wilderness")


func test_the_shipped_provinces_all_have_a_key_and_a_start_record() -> void:
	var provs: Array = game_data().file("world_provinces").get("provinces", [])
	assert_true(provs.size() > 273, "more provinces than the first cut")
	var keys := {}
	for r in provs:
		assert_false(str(r.get("key", "")) == "", "every province has a key")
		assert_false(keys.has(r.key), "keys are unique: %s" % str(r.key))
		keys[r.key] = true
		assert_true(r.has("stats") and r.stats.has("development"), "every province has its start record")


func test_the_map_finds_the_province_under_open_land() -> void:
	# Arrange: a map with the shipped tile index
	var gd := game_data()
	var cfg: Dictionary = gd.file("ui_hud").get("greybox", {}).duplicate(true)
	for k in ["far_layer", "near_layer", "place_sprites", "near_hi"]:
		cfg[k] = ""
	cfg["terrain_shader"] = {}
	cfg["alive"] = {}
	var v := MapView.new()
	v.size = Vector2(1920, 1080)
	v.setup(ContinentGrid.from_continent(gd), cfg, 4.0)
	auto_free(v)
	# Act: the province record of Bình Thủy Môn's tile (its seat province) and the one the map finds there
	var want: int = 0
	for r in gd.file("world_provinces").get("provinces", []):
		if str(r.key) == "prov_binh_thuy":
			want = int(r.id)
	var at: Vector2 = v.tile_to_local(Vector2i(125, 247))
	# Assert
	assert_true(want > 0, "the seat's province is in the data")
	assert_eq(v.province_at(at), want, "the tile index puts the seat in its own province")
	assert_eq(v.province_at(v.tile_to_local(Vector2i(0, 0))), 0, "open sea has no province")


func test_a_province_map_mode_replaces_the_political_tint_and_turns_off_again() -> void:
	# Arrange
	var gd := game_data()
	var cfg: Dictionary = gd.file("ui_hud").get("greybox", {}).duplicate(true)
	for k in ["far_layer", "near_layer", "place_sprites", "near_hi"]:
		cfg[k] = ""
	cfg["terrain_shader"] = {}
	cfg["alive"] = {}
	var v := MapView.new()
	v.size = Vector2(1920, 1080)
	v.setup(ContinentGrid.from_continent(gd), cfg, 4.0)
	auto_free(v)
	# Act / Assert
	v.set_province_colours({1: Color.RED, 2: Color.BLUE})
	assert_true(v.province_mode_on(), "colours given: the mode is on")
	v.set_province_colours({})
	assert_false(v.province_mode_on(), "an empty set turns it off")


func test_v_opens_the_province_at_the_view_centre() -> void:
	# Arrange: a map centred on Bình Thủy Môn's tile
	var gd := game_data()
	var cfg: Dictionary = gd.file("ui_hud").get("greybox", {}).duplicate(true)
	for k in ["far_layer", "near_layer", "place_sprites", "near_hi"]:
		cfg[k] = ""
	cfg["terrain_shader"] = {}
	cfg["alive"] = {}
	var v := MapView.new()
	v.size = Vector2(1920, 1080)
	v.setup(ContinentGrid.from_continent(gd), cfg, 4.0)
	auto_free(v)
	v.set_region_zoom(true, Vector2(125.5, 247.5))
	var got := [0]
	v.province_clicked.connect(func(id): got[0] = id)
	# Act
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_V
	ev.pressed = true
	v._gui_input(ev)
	# Assert
	assert_eq(got[0], v.province_at(v.size * 0.5), "V asks for the province under the view's centre")
	assert_true(got[0] > 0, "there is land there")


func test_good_classes_are_named_by_kind_and_rarity_band() -> void:
	assert_eq(ProvinceWindow.good_name("herb2"), "Herbs, rarity 3–4", "band 2 = rarity 3-4 (TradeGoods.class_of)")
	assert_eq(ProvinceWindow.good_name("special1"), "Specialties, rarity 1–2", "specialties too")
	assert_eq(ProvinceWindow.good_name("odd"), "odd", "an unknown class shows as it is")


func test_population_shows_as_people_one_unit_a_thousand_mortals() -> void:
	# user decision 2026-11-24: population as people, 1 settlement unit = 1,000 mortals (display only)
	assert_eq(ProvinceWindow.people(3.4), "3,400", "3.4 units")
	assert_eq(ProvinceWindow.people(0.04), "0", "rounded to the hundred")
	assert_eq(ProvinceWindow.people(1234.5), "1,234,500", "thousands separators")
	assert_eq(ProvinceWindow.people(2.0, 500.0), "1,000", "the scale is a knob")


func test_a_province_without_a_painting_shows_the_placeholder_not_a_stand_in() -> void:
	# .claude/rules/ui-code.md (user 2026-11-24): missing art is shown as an obvious placeholder
	var w := _window(_view())
	assert_true(w.shows_placeholder(), "no painting: the placeholder shows")
	var cid: int = -1
	for f in DirAccess.get_files_at("res://assets/art/places"):
		if f.ends_with(".webp") and str(f.get_basename()).is_valid_int():
			cid = int(f.get_basename())
			break
	assert_true(cid >= 0, "a painted place exists")
	w.show_view(_view({"art_order": [cid]}), "", false)
	assert_false(w.shows_placeholder(), "a painting: no placeholder")


func test_the_placeholder_is_obvious() -> void:
	var c: Control = PlaceholderArt.make(Vector2(0, 100), "No painting yet")
	auto_free(c)
	assert_true(bool(c.get_meta("placeholder", false)), "marked as a placeholder")
	var tip: String = str(c.get_meta(TooltipLayer.META, ""))
	assert_true(tip.contains("PLACEHOLDER") and tip.contains("No painting yet"), tip)
	var tex: Texture2D = PlaceholderArt.texture()
	assert_true(PlaceholderArt.is_placeholder(tex), "the shared texture")
	var im: Image = tex.get_image()
	assert_eq(im.get_pixel(0, 0), PlaceholderArt.MAGENTA, "magenta stripes")


func test_new_places_show_by_kind_and_zoom() -> void:
	# anti-measles progressive LOD (MapView._place_hidden_at): great_seat always shows; villages wait for near zoom
	# (villages_from_px = 10.5); v2 wild landmarks wait for v2_places_from_px (14.0); authored landmarks show from 8.0
	var v := MapView.new()
	auto_free(v)
	var mk := func(kind: String, v2: bool) -> Dictionary:
		var rec := {"continent_id": 300}
		if v2:
			rec["v2_slot"] = "s"
		return {"id": "x", "kind": kind, "rec": rec}
	assert_false(v._v2_hidden_at(mk.call("great_seat", false), 3.0), "a great sect seat always shows far out")
	assert_false(v._v2_hidden_at(mk.call("minor_seat", true), 3.0), "a minor seat shows once past fit threshold")
	assert_true(v._v2_hidden_at(mk.call("village", true), 3.0), "a new village waits for near zoom")
	assert_true(v._v2_hidden_at(mk.call("village", true), 8.0), "villages stay hidden at 8 px (anti-measles)")
	assert_false(v._v2_hidden_at(mk.call("village", true), 11.0), "and show from 10.5 px")
	assert_true(v._v2_hidden_at(mk.call("peak", true), 10.0), "a new peak waits for close zoom")
	assert_false(v._v2_hidden_at(mk.call("peak", true), 14.0), "and shows from 14 px")
	assert_true(v._v2_hidden_at(mk.call("village", false), 3.0), "an authored village hides at continent zoom")
	assert_false(v._v2_hidden_at(mk.call("village", false), 11.0), "an authored village shows at near zoom")


func test_label_overlap_checks_only_nearby_boxes() -> void:
	# the label grid (the map's framerate, 2026-11-24): an overlap is found, a far box is not, and boxes across a cell
	# line are seen from both cells
	var taken := {}
	MapView._take_box(taken, Rect2(90, 10, 40, 14))   # spans the 96 px cell line
	assert_true(MapView._box_taken(taken, Rect2(120, 12, 30, 10)), "an overlap in the next cell is found")
	assert_true(MapView._box_taken(taken, Rect2(60, 12, 40, 10)), "and in the first cell")
	assert_false(MapView._box_taken(taken, Rect2(400, 12, 30, 10)), "a far box is free")


func test_village_names_follow_the_names_toggle() -> void:
	var v := MapView.new()
	auto_free(v)
	assert_false(v._all_names, "off by default: a village is named on hover")
	v.set_all_names(true)
	assert_true(v._all_names, "the Names toggle shows every village's name")


func test_the_border_mesh_is_built_once_and_moved_with_the_view() -> void:
	# the map's framerate (2026-11-24): the province and region lines are one static mesh; a view change only moves it
	var m := BorderMesh.new()
	auto_free(m)
	m.build([PackedVector2Array([Vector2(0, 0), Vector2(3, 0), Vector2(3, 4)])], [PackedVector2Array([Vector2(1, 1), Vector2(2, 1)])])
	assert_true(m.mesh != null, "a mesh")
	assert_eq(m.mesh.surface_get_array_len(0), 12, "4 vertices a segment, 3 segments")
	m.set_view(Vector2(-50, -20), 12.0, 0.5, 1.0)
	assert_eq(m.position, Vector2(-50, -20), "placed at the map's origin")
	assert_eq(m.scale, Vector2(12, 12), "scaled to px per tile")
	assert_true(m.show_behind_parent, "under the map's places and names")


func test_works_show_building_states_and_the_fund_list_stage_8() -> void:
	var st: Dictionary = _settlement().stats
	st["buildings"] = [{"kind": "road", "name": "Road", "level": 1, "target": 2, "state": "building"},
		{"kind": "granary", "name": "Granary", "level": 7, "target": 7, "state": "ruined"}]
	var w := _window(_view({"stats": st, "orders": [{"kind": "road", "name": "Road", "level": 2, "cost": 1200, "repair": false, "affordable": true},
		{"kind": "granary", "name": "Granary", "level": 7, "cost": 90000, "repair": true, "affordable": false}]}))
	var wing: Control = w.works_wing()
	var grid: GridContainer = wing.find_child("BuildingsGrid", true, false) as GridContainer
	assert_true(grid != null and grid.columns == 4, "EU4 4-column illustrated BuildingsGrid rendered")
	var tile0: PanelContainer = wing.find_child("BuildingTile_0", true, false) as PanelContainer
	var tile1: PanelContainer = wing.find_child("BuildingTile_1", true, false) as PanelContainer
	assert_true(tile0 != null and tile1 != null, "Built tiles rendered in 4-column grid")
	var tip0: Dictionary = Dictionary(tile0.get_meta(TooltipLayer.META, {}))
	var tip1: Dictionary = Dictionary(tile1.get_meta(TooltipLayer.META, {}))
	assert_true(str(tip0.get("summary", "")).contains("building to level 2"), "building tile tooltip shows target")
	assert_true(str(tip1.get("summary", "")).contains("ruined: needs a repair"), "ruined tile tooltip says so")
	assert_true("\n".join(Array(tip1.get("lines", []))).contains("+2"), "levels past five show a count in tooltip")
	assert_eq((tile0.find_child("BuildingStateGlyph", true, false).get_child(0) as Label).text, "1s", "building tile shows <X>s badge")
	assert_eq((tile1.find_child("BuildingStateGlyph", true, false).get_child(0) as Label).text, "✗", "ruined tile shows ✗ badge")
	assert_eq((tile1.find_child("BuildingLevelBadge", true, false).get_child(0) as Label).text, "Lv 7", "tile shows Lv 7 corner badge")
	# Clicking a built tile opens the inline selected building action strip
	(tile1.find_child("BuildingTileBtn_1", true, false) as Button).pressed.emit()
	assert_true(wing.find_child("BuildingActionStrip", true, false) != null, "Clicking built tile opens inline BuildingActionStrip")
	var t: String = w.section_text("works")
	assert_true(t.contains("ruined: needs a repair"), "selected building strip displays ruined badge")
	assert_true(t.contains("+2"), "selected building strip shows +2 level pips")
	assert_true(t.contains("Fund for your sect") and t.contains("Fund") and t.contains("1200 linh thạch"), "the fund list")
	assert_true(t.contains("too costly") and t.contains("repair level 7"), "an order the player cannot pay, and a repair")


func test_fund_asks_for_the_action_and_modifiers_show_states_stage_8() -> void:
	var st: Dictionary = _settlement().stats
	st["states"] = ["struck", "under_connected"]
	st["modifiers"] = [{"text": "production of herb -70 % (3 seasons)", "source": "Blight (dịch hại)", "event": "blight"}]
	var w := _window(_view({"stats": st}))
	var got: Array = []
	w.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	w._on_link("fund:road")
	assert_eq(got, [["fund_building", ["v7", "road"]]], "Fund asks the session for fund_building (the window changes nothing)")
	var m: String = w.section_text("modifiers")
	assert_true(m.contains("Struck") and m.contains("Under-connected"), "the states: %s" % m)
	assert_true(m.contains("Blight (dịch hại)"), "each modifier with its source")


func test_illustrated_province_uses_painted_stat_icons_gloss_separator_and_fund_buttons() -> void:
	var st: Dictionary = _settlement().stats
	var v := _view({
		"places": [{"id": 5, "name": "Tùng Chi Thôn", "name_han": "松脂村", "kind": "village", "new": true,
			"gloss": "Pine Resin Village", "lore": "Stands among tall pines."}],
		"stats": st,
		"orders": [
			{"kind": "road", "name": "Road", "level": 2, "cost": 1200, "repair": false, "affordable": true},
			{"kind": "granary", "name": "Granary", "level": 3, "cost": 90000, "repair": true, "affordable": false},
		],
	})
	var w := _window(v)
	# Painted stat icons loaded on the Illustrated tiles
	for k in ["population", "development", "access"]:
		var tile: PanelContainer = w.header.find_child("Stat_" + k, true, false) as PanelContainer
		var ic: TextureRect = tile.find_child("TileIcon", true, false) as TextureRect
		assert_true(ic != null and ic.texture != null, "painted medallion icon loaded for %s" % k)
	# Illustrated dark wood ground wraps the 5 parchment section insets
	assert_true(w.body.get_child_count() == 1 and w.body.get_child(0) is PanelContainer, "Illustrated.ground wraps body")
	# Place gloss separated from lore with em-dash and NEW badge shown
	var places_txt: String = w.section_text("places")
	assert_true(places_txt.contains("Pine Resin Village — Stands among tall pines."), "gloss separated from lore: %s" % places_txt)
	assert_true(places_txt.contains("NEW"), "new place badge rendered")
	# Fund order visual cards with action buttons inside the EU4 Works Wing
	w.set_works_wing_open(true)
	var wing: Control = w.works_wing()
	var got: Array = []
	w.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	var fund_ok: Button = wing.find_child("Fund_road", true, false) as Button
	var fund_no: Button = wing.find_child("Fund_granary", true, false) as Button
	assert_true(fund_ok != null and not fund_ok.disabled, "affordable order has live Fund button")
	assert_true(fund_no != null and fund_no.disabled, "unaffordable order button is disabled")
	fund_ok.pressed.emit()
	# Cancel-first Confirm in place (province-panel.md OQ #2): first click arms confirm, does not emit yet
	assert_eq(w.armed(), "fund_building", "Fund button arms Cancel-first Confirm in place")
	assert_eq(got, [], "action_requested not emitted until Confirm is pressed")
	var confirm_box: PanelContainer = wing.find_child("ConfirmInPlace", true, false) as PanelContainer
	assert_true(confirm_box != null, "ConfirmInPlace panel rendered")
	var cancel_btn: Button = confirm_box.find_child("Cancel", true, false) as Button
	var confirm_btn: Button = confirm_box.find_child("Confirm", true, false) as Button
	assert_true(cancel_btn != null and confirm_btn != null, "Cancel and Confirm buttons rendered")
	assert_true(cancel_btn.get_index() < confirm_btn.get_index(), "Cancel precedes Confirm (Cancel-first)")
	await get_tree().process_frame
	assert_eq(w.get_viewport().gui_get_focus_owner(), cancel_btn, "Cancel receives initial focus")
	confirm_btn.pressed.emit()
	assert_eq(got, [["fund_building", ["v7", "road"]]])


func test_province_compact_720p_header_stays_trim_with_sticky_tabs() -> void:
	var w_full := _window(_view())
	var full_banner: Control = w_full.header.find_child("Banner", true, false) as Control
	var full_strip: GridContainer = w_full.header.find_child("StatStrip", true, false) as GridContainer
	assert_true(full_banner != null and full_banner.custom_minimum_size.y >= 208.0 and full_banner.custom_minimum_size.y <= 212.0,
		"1080p banner uses true 16:9 height (~210 px) so province paintings show uncut")
	assert_eq(full_strip.columns, 2, "1080p uses 2x2 StatStrip")

	var w: ProvinceWindow = auto_free(ProvinceWindow.new())
	w.compact = true
	add_child(w)
	w.show_view(_view(), "", false)
	var banner: Control = w.header.find_child("Banner", true, false) as Control
	var strip: GridContainer = w.header.find_child("StatStrip", true, false) as GridContainer
	var tabs: HBoxContainer = w.header.find_child("SectionTabs", true, false) as HBoxContainer
	assert_true(banner != null and banner.custom_minimum_size.y >= 153.0 and banner.custom_minimum_size.y <= 157.0,
		"compact banner uses true 16:9 height (~155 px) so province paintings show uncut at 720p")
	assert_true(strip != null and strip.columns == 4 and strip.get_child_count() == 4,
		"compact 720p collapses StatStrip into a 1-row 4-cell horizontal strip")
	for k in ["population", "development", "access", "main_good"]:
		var cell: PanelContainer = strip.find_child("Stat_" + k, true, false) as PanelContainer
		assert_true(cell != null, "compact stat cell exists: %s" % k)
		assert_true(cell.find_child("TileLabel", true, false) is Label, "compact cell label: %s" % k)
		assert_true(cell.find_child("TileValue", true, false) is Label, "compact cell value: %s" % k)
	for k in ["population", "development", "access"]:
		var ic: TextureRect = (strip.find_child("Stat_" + k, true, false) as Node).find_child("TileIcon", true, false) as TextureRect
		assert_true(ic != null and ic.texture != null, "compact stat cell keeps painted icon: %s" % k)
	assert_true(tabs != null and tabs.get_child_count() == 5, "all 5 section tabs stay on one crisp sticky row")


func test_compact_720p_stat_labels_never_truncate_and_tabs_1_to_4_are_crisp() -> void:
	var st: Dictionary = _settlement().stats
	st["buildings"] = [
		{"kind": "road", "name": "Road", "level": 1, "target": 2, "state": "building"},
		{"kind": "granary", "name": "Granary", "level": 7, "target": 7, "state": "ruined"},
	]
	st["states"] = ["struck", "under_connected"]
	st["modifiers"] = [{"text": "production of herb -70 % (3 seasons)", "source": "Blight (dịch hại)", "event": "blight"}]
	var v: Dictionary = _view({
		"stats": st,
		"orders": [
			{"kind": "road", "name": "Road", "level": 2, "cost": 1200, "repair": false, "affordable": true},
			{"kind": "granary", "name": "Granary", "level": 7, "cost": 90000, "repair": true, "affordable": false},
		],
	})
	var w: ProvinceWindow = auto_free(ProvinceWindow.new())
	w.compact = true
	w.position = Vector2.ZERO
	w.size = Vector2(406, 560)
	add_child(w)
	w.show_view(v, "", false)
	await get_tree().process_frame
	await get_tree().process_frame

	# Every compact StatStrip label must fit inside its rendered label width at 720p compact width (0 truncation).
	var strip: GridContainer = w.header.find_child("StatStrip", true, false) as GridContainer
	assert_true(strip != null and strip.columns == 4)
	for k in ["population", "development", "access", "main_good"]:
		var cell: PanelContainer = strip.find_child("Stat_" + k, true, false) as PanelContainer
		var ll: Label = cell.find_child("TileLabel", true, false) as Label
		assert_true(ll != null and ll.text != "")
		assert_false(ll.text.ends_with("...") or ll.text.ends_with("…"), "label text must not contain ellipsis: %s" % ll.text)
		var font: Font = ll.get_theme_font("font")
		var fs: int = ll.get_theme_font_size("font_size")
		var needed_w: float = font.get_string_size(ll.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		assert_true(needed_w <= ll.size.x + 1.0,
			"compact stat label '%s' (%s) truncated at 720p: needs %.1f px, available %.1f px" % [ll.text, k, needed_w, ll.size.x])

	# Development keeps full "Development" in tooltip and accessibility_name while using a compact label.
	var dev_cell: PanelContainer = strip.find_child("Stat_development", true, false) as PanelContainer
	var dev_tip: Dictionary = Dictionary(dev_cell.get_meta(TooltipLayer.META, {}))
	assert_eq(str(dev_tip.get("title", "")), "Development", "tooltip keeps full Development title")
	assert_true(dev_cell.accessibility_name.contains("Development"), "accessibility_name keeps full Development label")

	# Tabs 1-4 (Places, Economy, Works Wing, Modifiers) build structured compact content cleanly.
	assert_true(w.section_text("places").contains("Cổ Tự") and w.section_text("places").contains("NEW"))
	assert_true(w.section_text("economy").contains("Production a season") and w.section_text("economy").contains("50 from the wilds")
		and w.section_text("economy").contains("Market access"))
	assert_true(w.section_text("works").contains("Fund") and w.works_wing().find_child("BuildingsGrid", true, false) != null)
	assert_true(w.section_text("modifiers").contains("Struck") and w.section_text("modifiers").contains("Blight (dịch hại)"))


func test_active_section_tab_shows_antique_brass_border_and_lit_wood_fill() -> void:
	var w := _window(_view())
	var ov: Button = w.header.find_child("Tab_overview", true, false) as Button
	var wk: Button = w.header.find_child("Tab_works", true, false) as Button
	assert_true(ov != null and wk != null, "section tabs exist")
	assert_true(ov.button_pressed and not wk.button_pressed, "Overview starts active")
	var prs: StyleBoxFlat = ov.get_theme_stylebox(&"pressed") as StyleBoxFlat
	var norm: StyleBoxFlat = ov.get_theme_stylebox(&"normal") as StyleBoxFlat
	assert_true(prs != null and norm != null, "explicit active and inactive styleboxes set")
	assert_eq(prs.border_color, Color("#C9A25A"), "active tab uses antique-brass #C9A25A highlight border")
	assert_eq(prs.border_width_left, 2, "active tab border is crisp 2 px")
	assert_eq(prs.bg_color, Color("#422819"), "active tab uses lit wood fill")
	assert_eq(norm.border_width_left, 1, "inactive tab border stays 1 px")
	w.jump_to("works")
	assert_true(wk.button_pressed and not ov.button_pressed, "jumping to Works highlights Tab_works")
	assert_true(w.is_works_wing_open(), "jumping to Works opens the EU4 side-by-side Works Wing")


func test_works_groups_identical_buildings_and_shows_over_cap_badge() -> void:
	# Normal (under cap): no over-cap badge, singletons have no multiplier badge
	var w_ok := _window(_view())
	assert_true(w_ok.works_wing().find_child("OverCapBadge", true, false) == null, "no over-cap badge when within slot cap")
	assert_true(w_ok.works_wing().find_child("CountBadge", true, false) == null, "no multiplier badge for single buildings")

	# Over cap with repeated identical buildings
	var st: Dictionary = _settlement().stats
	st["slots"] = 4
	st["buildings"] = [
		{"kind": "road", "name": "Road", "level": 4, "state": "active"},
		{"kind": "road", "name": "Road", "level": 4, "state": "active"},
		{"kind": "road", "name": "Road", "level": 4, "state": "active"},
		{"kind": "spirit_garden", "name": "Spirit Garden", "level": 1, "state": "active"},
		{"kind": "spirit_garden", "name": "Spirit Garden", "level": 1, "state": "active"},
		{"kind": "road", "name": "Road", "level": 1, "target": 2, "state": "building"},
	]
	var grouped: Array = ProvinceWindow.group_buildings(st["buildings"])
	assert_eq(grouped.size(), 3, "6 buildings collapse into 3 distinct grouped rows")
	assert_eq(int(grouped[0]["count"]), 3, "3 identical Road lv 4 grouped together")
	assert_eq(int(grouped[1]["count"]), 2, "2 identical Spirit Garden lv 1 grouped together")
	assert_eq(int(grouped[2]["count"]), 1, "Road lv 1 under construction stays its own row")

	var w := _window(_view({"stats": st}))
	var wing: Control = w.works_wing()
	var over_badge: PanelContainer = wing.find_child("OverCapBadge", true, false) as PanelContainer
	assert_true(over_badge != null, "over-cap badge shown when buildings exceed slot cap")
	var tile0: PanelContainer = wing.find_child("BuildingTile_0", true, false) as PanelContainer
	var tile1: PanelContainer = wing.find_child("BuildingTile_1", true, false) as PanelContainer
	var tile2: PanelContainer = wing.find_child("BuildingTile_2", true, false) as PanelContainer
	assert_true(tile0 != null and tile1 != null and tile2 != null, "3 grouped building tiles built")
	assert_true(wing.find_child("BuildingTile_3", true, false) == null, "duplicates do not emit extra tiles")
	assert_eq(((tile0.find_child("CountBadge", true, false) as Node).get_child(0) as Label).text, "×3")
	assert_eq(((tile1.find_child("CountBadge", true, false) as Node).get_child(0) as Label).text, "×2")
	assert_true(tile2.find_child("CountBadge", true, false) == null, "singleton tile omits count badge")
	var txt: String = w.section_text("works")
	assert_true(txt.contains("6 / 4") and txt.contains("over cap"), "header reports count and over cap: %s" % txt)
	var tip1: Dictionary = Dictionary(tile1.get_meta(TooltipLayer.META, {}))
	assert_true(str(tip1.get("title", "")).contains("Spirit Garden") and str(tip1.get("title", "")).contains("×2"), "tile tooltip reports grouped name")
	var tip2: Dictionary = Dictionary(tile2.get_meta(TooltipLayer.META, {}))
	assert_true(str(tip2.get("summary", "")).contains("building to level 2"), "non-active building state preserved")


func test_eu4_works_wing_icons_picker_locked_slots_and_province_values_grid() -> void:
	# Verify all 21 province building icons load cleanly via ResourceLoader (zero FileAccess)
	var all_21: Array[String] = [
		"mine_works", "hunting_lodge", "spirit_fields", "vein_dressing",
		"road", "caravan_post", "landing", "storehouse", "market_hall",
		"granary", "warding_wall", "gathering_array", "spirit_grove", "qi_channel",
		"alchemy_hall", "artifact_forge", "talisman_hall", "formation_hall",
		"scripture_pavilion", "meditation_chamber", "recruitment_hall",
	]
	for k in all_21:
		assert_true(ProvinceWindow.building_icon_texture(k) != null, "Building icon loads cleanly for %s" % k)

	var st: Dictionary = _settlement().stats
	st["slots"] = 4
	st["buildings"] = [
		{"kind": "road", "name": "Road", "level": 4, "state": "active"},
		{"kind": "market_hall", "name": "Market hall", "level": 3, "state": "active"},
		{"kind": "gathering_array", "name": "Gathering array", "level": 2, "state": "unpaid"},
	]
	var v: Dictionary = _view({
		"stats": st,
		"land_qi": {"kim": 10.0, "moc": 25.0, "thuy": 15.0, "hoa": 20.0, "tho": 30.0},
		"orders": [
			{"kind": "granary", "name": "Granary", "level": 1, "cost": 1000, "repair": false, "affordable": true},
		],
	})
	var w := _window(v)
	w.set_works_wing_open(true)
	var wing: Control = w.works_wing()
	# Open '+' slot toggles Visual Build Picker
	var empty_btn: Button = wing.find_child("EmptySlotBtn_0", true, false) as Button
	assert_true(empty_btn != null, "Empty '+' slot button present")
	empty_btn.pressed.emit()
	assert_true(wing.find_child("VisualBuildPicker", true, false) != null, "Clicking empty '+' slot opens VisualBuildPicker")
	assert_true(w.has_open_drawer(), "VisualBuildPicker counts as open inline drawer for EscRouter")
	# Locked future slots render themed status_lock.png (zero raw OS emoji)
	var lock_tile: PanelContainer = wing.find_child("LockedSlotTile_0", true, false) as PanelContainer
	assert_true(lock_tile != null, "Locked future slots pad the 4-column grid to 8 cells")
	var lock_ic: TextureRect = lock_tile.find_child("LockedSlotIcon", true, false) as TextureRect
	assert_true(lock_ic != null and lock_ic.texture != null, "Locked slot uses themed status_lock.png icon")
	# Bottom 2x3 Province Values stat grid has all 6 tiles with icons & tooltips
	var pv_grid: GridContainer = wing.find_child("ProvinceValuesGrid", true, false) as GridContainer
	assert_true(pv_grid != null and pv_grid.columns == 3 and pv_grid.get_child_count() == 6, "2x3 Province Values grid has 6 tiles")
	for pv_k in ["slots", "upkeep", "infra", "access", "qi", "dev"]:
		var pv_tile: PanelContainer = pv_grid.find_child("PvTile_" + pv_k, true, false) as PanelContainer
		assert_true(pv_tile != null, "Province Values tile exists: %s" % pv_k)
		var pv_ic: TextureRect = pv_tile.find_child("TileIcon", true, false) as TextureRect
		assert_true(pv_ic != null and pv_ic.texture != null, "Province Values tile %s has icon" % pv_k)
		assert_true(pv_tile.has_meta(TooltipLayer.META), "Province Values tile %s has TooltipLayer breakdown" % pv_k)
	assert_true((pv_grid.find_child("PvTile_qi", true, false).find_child("TileValue", true, false) as Label).text.contains("Thổ 30%"), "Spirit-Qi tile displays dominant land_qi")


func test_undiscovered_places_render_muted_with_badge_tooltip_and_locale_refresh() -> void:
	var gd := game_data()
	var loc := Loc.new(gd.file("l10n_config"), TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, "", gd)
	loc.set_locale("en")
	var v: Dictionary = _view({
		"name": "Tô Du",
		"name_han": "酥油",
		"places": [
			{
				"id": 589,
				"name": "Thanh Kim Khoáng",
				"name_han": "青金礦",
				"kind": "mine",
				"new": false,
				"gloss": "Lapis Mine",
				"lore": "Lapis lazuli was once dug here."
			},
			{
				"id": 590,
				"name": "Lão Mã Bảo",
				"name_han": "老馬堡",
				"kind": "ruin",
				"new": false,
				"gloss": "Old Horse Fort",
				"lore": "The Pivot bred remounts for its riders here."
			},
		],
		"place_ids": {"589": "p_589"},
	})
	var w: ProvinceWindow = auto_free(ProvinceWindow.new())
	w.loc = loc
	add_child(w)
	w.show_view(v, "", false)

	var seen: Array = []
	w.open_requested.connect(func(k: String, sub: String, sec: String): seen.append([k, sub, sec]))

	# Known place (589): crisp clickable cinnabar link with hover TooltipLayer tip
	var known_link: LinkButton = w.body.find_child("PlaceLink_589", true, false) as LinkButton
	assert_true(known_link != null, "known place renders clickable PlaceLink_589")
	assert_eq(known_link.get_theme_color(&"font_color"), Illustrated.CINNABAR, "known place link uses cinnabar ink")
	assert_eq(known_link.tooltip_text, "", "known place link never uses built-in tooltip_text")
	assert_true(known_link.has_meta(TooltipLayer.META), "known place link carries TooltipLayer hover tip")
	known_link.pressed.emit()
	assert_eq(seen, [["place", "p_589", ""]], "clicking known place emits open_requested(place, sid, '')")

	# Undiscovered place (590 — Lão Mã Bảo): muted sepia, Undiscovered badge, no link, non-empty TooltipLayer tip
	assert_true(w.body.find_child("PlaceLink_590", true, false) == null, "undiscovered place has no clickable PlaceLink")
	w._on_link("590")
	assert_eq(seen.size(), 1, "undiscovered place never emits open_requested")

	var undisc_card: PanelContainer = w.body.find_child("PlaceCard_590", true, false) as PanelContainer
	assert_true(undisc_card != null, "undiscovered place card rendered")
	var undisc_name: Label = undisc_card.find_child("PlaceName_590", true, false) as Label
	assert_true(undisc_name != null, "undiscovered place renders non-clickable Label")
	assert_false(undisc_name.get_theme_color(&"font_color") == Illustrated.CINNABAR, "undiscovered name is not cinnabar")
	assert_false(undisc_name.get_theme_color(&"font_color") == Illustrated.INK, "undiscovered name is muted sepia, not body ink")

	var badge: PanelContainer = undisc_card.find_child("UndiscoveredBadge_590", true, false) as PanelContainer
	assert_true(badge != null, "undiscovered place renders Undiscovered badge pill")
	var badge_lbl: Label = badge.get_child(0) as Label
	assert_eq(badge_lbl.text, "Undiscovered", "badge text in English")
	var badge_sb: StyleBoxFlat = badge.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_eq(badge_sb.bg_color, Color("#D6C8A8"), "Undiscovered badge uses #D6C8A8 parchment-mute bg")
	assert_eq(badge_sb.border_color, Illustrated.SEPIA, "Undiscovered badge uses 1px sepia border")
	assert_eq(badge_lbl.get_theme_color(&"font_color"), Color("#5A4428"), "Undiscovered badge uses #5A4428 ink")

	# TooltipLayer metadata attached, zero built-in tooltip_text anywhere under places section
	assert_true(undisc_card.has_meta(TooltipLayer.META), "undiscovered place card carries TooltipLayer tip")
	var tip_en: Dictionary = Dictionary(undisc_card.get_meta(TooltipLayer.META, {}))
	assert_true(str(tip_en.get("fact", "")).contains("Undiscovered"), "tooltip fact includes Undiscovered")
	assert_true(str(tip_en.get("summary", "")).length() > 20, "tooltip summary explains how to locate the place")
	for c in undisc_card.find_children("*", "Control", true, false):
		assert_eq((c as Control).tooltip_text, "", "zero built-in tooltip_text on undiscovered place child")
	assert_eq(undisc_card.tooltip_text, "", "zero built-in tooltip_text on undiscovered place card")

	# Static section_lines(v, "places") stays consistent with [Undiscovered] tag
	var static_txt: String = "\n".join(ProvinceWindow.section_lines(v, "places", loc))
	assert_true(static_txt.contains("[url=589]"), "section_lines keeps clickable [url] for known place")
	assert_false(static_txt.contains("[url=590]"), "section_lines has no [url] for undiscovered place")
	assert_true(static_txt.contains("[Undiscovered]"), "section_lines appends [Undiscovered] tag for unknown place")

	# Live locale switching updates badge and tooltip cleanly across vi and zh_CN
	loc.set_locale("vi")
	w.refresh_locale()
	var card_vi: PanelContainer = w.body.find_child("PlaceCard_590", true, false) as PanelContainer
	var badge_vi: PanelContainer = card_vi.find_child("UndiscoveredBadge_590", true, false) as PanelContainer
	assert_eq((badge_vi.get_child(0) as Label).text, "Chưa khám phá", "refresh_locale updates badge to Vietnamese")
	var tip_vi: Dictionary = Dictionary(card_vi.get_meta(TooltipLayer.META, {}))
	assert_false(str(tip_vi.get("summary", "")).contains("[MISSING:"), "Vietnamese tooltip resolves cleanly")
	assert_true(str(tip_vi.get("fact", "")).contains("Chưa khám phá"), "Vietnamese tooltip fact updated")

	loc.set_locale("zh_CN")
	w.refresh_locale()
	var card_zh: PanelContainer = w.body.find_child("PlaceCard_590", true, false) as PanelContainer
	var badge_zh: PanelContainer = card_zh.find_child("UndiscoveredBadge_590", true, false) as PanelContainer
	assert_eq((badge_zh.get_child(0) as Label).text, "未探明", "refresh_locale updates badge to Chinese")
	var tip_zh: Dictionary = Dictionary(card_zh.get_meta(TooltipLayer.META, {}))
	assert_false(str(tip_zh.get("summary", "")).contains("[MISSING:"), "Chinese tooltip resolves cleanly")
	assert_true(str(tip_zh.get("fact", "")).contains("未探明"), "Chinese tooltip fact updated")

	# Resetting/rebuilding leaves 0 orphans (GdUnit4 tracks orphans automatically too)
	w.reset_session()
	assert_eq(w.body.get_child_count(), 0, "reset_session clears body cleanly")




