extends DaoTestSuite
## Tests for per-biome tile art pool (PortraitPicker), pure read-only GameQuery.tile_land_details + regions holder_id,
## MapView right-click context signal, Rosewood & Brass MapContextMenu (clamping, selection, Esc/outside dismiss,
## zero built-in tooltip_text, zero orphans), and Tile Details rendering in TextPanel (16:9 hero painting, lightbox,
## hidden empty footer, populated PlaceLandPlate).

const _MapContextMenu := preload("res://src/ui/windows/map_context_menu.gd")

const ALL_BIOMES: Array[String] = [
	"temperate_forest",
	"bamboo_forest",
	"jungle",
	"grassland",
	"steppe",
	"desert",
	"salt_flats",
	"badlands",
	"swamp",
	"mangrove",
	"highland",
	"high_mountain",
	"karst",
	"volcano",
	"tundra",
	"glacier",
	"miasma",
	"lake",
	"sea",
]


func _light_map_cfg(gd: GameData) -> Dictionary:
	var cfg: Dictionary = gd.file("ui_hud").get("greybox", {}).duplicate(true)
	for k in ["far_layer", "near_layer", "place_sprites", "near_hi"]:
		cfg[k] = ""
	cfg["terrain_shader"] = {}
	cfg["alive"] = {}
	return cfg


func _make_minimal_session(gd: GameData, grid: ContinentGrid, tx: int, ty: int) -> GameSession:
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s: GameSession = track_session(GameSession.new(gd, llm))
	s.db = WorldDB.new()
	var reg_cid: int = grid.region(tx, ty)
	var sect_id: String = "sec_test_great"
	s.db.put(
		"sects",
		{
			"id": sect_id,
			"key": "test_great",
			"name": "Thanh Vân Tông",
			"kind": "great",
		}
	)
	var reg_id: String = "reg_test_1"
	s.db.put(
		"regions",
		{
			"id": reg_id,
			"name": "Lãnh Nguyệt Lâm",
			"name_han": "冷月林",
			"continent_id": reg_cid,
			"centre_tile": [tx, ty],
			"holder": sect_id,
		}
	)
	var place_id: String = "pl_test_1"
	s.db.put(
		"places",
		{
			"id": place_id,
			"name": "Tùng Hạ Thị",
			"kind": "market",
			"tile": [tx, ty],
			"region_id": reg_id,
			"holder": sect_id,
			"hidden": false,
		}
	)
	var c := Character.new()
	c.id = "p_test"
	c.name = "Vô Danh"
	c.location_id = place_id
	c.linh_can = LinhCan.new()
	c.linh_can.elements = {"moc": 45.0, "thuy": 55.0}
	c.linh_can.variants = {}
	s.player = c
	s.knowledge = MapKnowledge.new()
	s.knowledge.places[place_id] = true
	return s


func test_portrait_picker_tile_painting_covers_all_19_biomes_deterministically() -> void:
	PortraitPicker.reset()
	for biome in ALL_BIOMES:
		var ctx := {"biome": biome, "tile": [42, 77]}
		var card_a: Dictionary = PortraitPicker.select_tile_card(ctx)
		var card_b: Dictionary = PortraitPicker.select_tile_card(ctx)
		assert_false(card_a.is_empty(), "biome '%s' resolves a non-empty v2 tile card" % biome)
		assert_true(str(card_a.get("id", "")) != "", "biome '%s' card has non-empty id" % biome)
		assert_true(
			str(card_a.get("path", "")).begins_with("res://assets/art/tiles/"),
			"biome '%s' card path points into assets/art/tiles/" % biome
		)
		assert_eq(
			str(card_a.get("id", "")),
			str(card_b.get("id", "")),
			"biome '%s' card id is deterministic for same (tx, ty)" % biome
		)

		var tex: Texture2D = PortraitPicker.tile_painting(biome, 42, 77)
		assert_true(tex != null, "biome '%s' returns a non-null Texture2D" % biome)
		assert_eq(tex.get_width(), 1536, "biome '%s' painting width is 1536" % biome)
		assert_eq(tex.get_height(), 864, "biome '%s' painting height is 864" % biome)

		# Multi-art pools should vary across distinct tiles.
		# Featureless volcano intentionally narrows to volcano_basalt_slope_wild_v2 (no fake lava/hot_spring),
		# so verify multi-variant rotation on volcano via lava-featured tiles.
		var seen := {}
		for i in 24:
			var var_ctx := {"biome": biome, "tile": [10 + i * 7, 20 + i * 11]}
			if biome == "volcano":
				var_ctx["features"] = ["lava"]
			var c_var: Dictionary = PortraitPicker.select_tile_card(var_ctx)
			seen[str(c_var.get("id", ""))] = true
		assert_true(seen.size() >= 2, "biome '%s' varies across tiles (got %d unique)" % [biome, seen.size()])

	# Normalization and unknown biome fallback.
	assert_eq(
		str(PortraitPicker.select_tile_card({"biome": "  Temperate Forest ", "tile": [42, 77]}).get("id", "")),
		str(PortraitPicker.select_tile_card({"biome": "temperate_forest", "tile": [42, 77]}).get("id", "")),
		"normalizes whitespace/case/spaces"
	)
	var fallback_card: Dictionary = PortraitPicker.select_tile_card({"biome": "nonexistent_biome_xyz", "tile": [5, 9]})
	assert_false(fallback_card.is_empty(), "unknown biome selects from default v2 pool")
	assert_true(
		str(fallback_card.get("path", "")).begins_with("res://assets/art/tiles/"),
		"unknown biome default card points into assets/art/tiles/"
	)
	var fallback_tex: Texture2D = PortraitPicker.tile_painting("nonexistent_biome_xyz", 5, 9)
	assert_true(fallback_tex != null, "unknown biome uses default pool")
	assert_eq(fallback_tex.get_width(), 1536)
	assert_eq(fallback_tex.get_height(), 864)


func test_game_query_tile_land_details_and_regions_holder_id() -> void:
	var gd := game_data()
	var grid := ContinentGrid.from_continent(gd)
	assert_true(grid.errors.is_empty(), "shipped ContinentGrid loads cleanly")

	# Use Bình Thủy Môn tile (125, 247) — guaranteed in-bounds land tile inside a region.
	var tx: int = 125
	var ty: int = 247
	assert_true(grid.region(tx, ty) > 0, "target tile belongs to a continent region")
	var s := _make_minimal_session(gd, grid, tx, ty)

	# Verify regions() exposes holder_id.
	var regs: Array = GameQuery.regions(s)
	assert_eq(regs.size(), 1)
	assert_eq(str(regs[0].get("holder_id", "")), "sec_test_great", "regions() includes Great Sect holder_id")
	assert_eq(str(regs[0].get("holder_name", "")), "Thanh Vân Tông")

	# Verify tile_land_details is pure read-only and returns complete data.
	var before_rev: int = s.state_revision
	var before_db: Dictionary = s.db.to_dict()
	var d: Dictionary = GameQuery.tile_land_details(s, tx, ty, grid)
	assert_eq(s.state_revision, before_rev, "tile_land_details does not bump state_revision")
	assert_eq(s.db.to_dict(), before_db, "tile_land_details performs zero WorldDB mutations")

	assert_eq(d.get("tile", []), [tx, ty])
	assert_true(str(d.get("biome", "")) != "", "resolved normalized biome key")
	assert_true(Array(d.get("biome_mix", [])).size() >= 1, "biome_mix populated")
	assert_false(bool(d.get("is_water", true)), "land tile is not water")
	assert_true(float(d.get("density", 0.0)) > 0.0, "positive tile qi density")
	assert_true(Dictionary(d.get("shares_map", {})).size() == 5, "five base element shares")
	assert_true(float(d.get("land_match", 0.0)) > 0.0, "player land_match computed")
	assert_eq(str(d.get("region_id", "")), "reg_test_1")
	assert_eq(str(d.get("region_name", "")), "Lãnh Nguyệt Lâm")
	assert_eq(str(d.get("holder_id", "")), "sec_test_great")
	assert_eq(str(d.get("holder_name", "")), "Thanh Vân Tông")
	assert_eq(Array(d.get("known_places_here", [])).size(), 1, "finds known place on tile")
	assert_eq(str(d["known_places_here"][0]["id"]), "pl_test_1")

	# Out-of-bounds and null safety.
	assert_true(GameQuery.tile_land_details(s, -1, 0, grid).is_empty(), "negative x returns {}")
	assert_true(GameQuery.tile_land_details(s, grid.width, 0, grid).is_empty(), "x >= width returns {}")
	assert_true(GameQuery.tile_land_details(s, 0, grid.height, grid).is_empty(), "y >= height returns {}")
	assert_true(GameQuery.tile_land_details(null, tx, ty, grid).is_empty(), "null session returns {}")


func test_map_view_right_click_emits_context_and_ignores_right_drag() -> void:
	var gd := game_data()
	var grid := ContinentGrid.from_continent(gd)
	var v: MapView = auto_free(MapView.new())
	v.size = Vector2(1920, 1080)
	add_child(v)
	v.setup(grid, _light_map_cfg(gd), 4.0)
	assert_eq(v.continent_grid(), grid, "continent_grid() exposes bound grid")

	var target_tile := Vector2i(125, 247)
	v.set_state(
		[{"id": "pl_seat", "name": "Bình Thủy Môn", "tile": target_tile, "kind": "great_seat"}],
		target_tile,
		"pl_seat",
		""
	)

	var events: Array = []
	v.map_context_requested.connect(func(pos: Vector2, info: Dictionary): events.append([pos, info]))

	var click_pos: Vector2 = v.tile_to_local(target_tile)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_RIGHT
	down.pressed = true
	down.position = click_pos
	v._gui_input(down)

	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_RIGHT
	up.pressed = false
	up.position = click_pos + Vector2(0.5, -0.5)
	v._gui_input(up)

	assert_eq(events.size(), 1, "right-click release emits map_context_requested once")
	var info: Dictionary = events[0][1]
	assert_true(bool(info.get("in_bounds", false)))
	assert_eq(info.get("tile", Vector2i(-1, -1)), target_tile)
	assert_eq(str(info.get("place_id", "")), "pl_seat")
	assert_eq(str(info.get("place_name", "")), "Bình Thủy Môn")
	assert_true(int(info.get("province_id", 0)) > 0, "province resolved regardless of zoom")
	assert_true(int(info.get("region_grid_id", 0)) > 0, "region resolved regardless of zoom")

	# Right-click drag beyond DRAG_THRESHOLD must NOT emit.
	var drag_down := InputEventMouseButton.new()
	drag_down.button_index = MOUSE_BUTTON_RIGHT
	drag_down.pressed = true
	drag_down.position = click_pos
	v._gui_input(drag_down)

	var drag_up := InputEventMouseButton.new()
	drag_up.button_index = MOUSE_BUTTON_RIGHT
	drag_up.pressed = false
	drag_up.position = click_pos + Vector2(MapView.DRAG_THRESHOLD + 24.0, 0.0)
	v._gui_input(drag_up)

	assert_eq(events.size(), 1, "right-click drag does not emit map_context_requested")


func test_map_context_menu_options_clamping_selection_and_dismiss() -> void:
	var menu = auto_free(_MapContextMenu.new())
	add_child(menu)

	var selected: Array = []
	var dismiss_count: Array = [0]
	menu.option_selected.connect(func(act: String, pl: Dictionary): selected.append([act, pl]))
	menu.dismissed.connect(func(): dismiss_count[0] = int(dismiss_count[0]) + 1)

	var items: Array = [
		{"id": "place", "label": "Bình Thủy Môn", "tag": "Place", "payload": {"place_id": "pl_1"}},
		{"id": "country", "label": "Thủy Vị Tông", "tag": "Country", "payload": {"sect_id": "sec_1"}},
		{"id": "province", "label": "Bình Thủy Tỉnh", "tag": "Province", "payload": {"province_id": 42}},
		{"id": "tile", "label": "Temperate Forest (125, 247)", "tag": "Tile · Qi 1.38", "payload": {"tile": [125, 247]}},
	]
	var vp := Vector2(1280.0, 720.0)
	# Open near bottom-right corner — must flip/clamp inside viewport.
	menu.open_at(Vector2(1265.0, 705.0), "Bình Thủy Môn", "Tuyết Hỏa Giác · (125, 247)", items, vp)

	assert_true(menu.is_open())
	assert_eq(menu.option_buttons().size(), 4, "renders Place / Country / Province / Tile rows")
	var r: Rect2 = menu.card_rect()
	assert_true(r.position.x >= _MapContextMenu.EDGE_MARGIN, "clamped left >= edge margin")
	assert_true(r.position.y >= _MapContextMenu.EDGE_MARGIN, "clamped top >= edge margin")
	assert_true(r.end.x <= vp.x - _MapContextMenu.EDGE_MARGIN + 0.5, "clamped right inside viewport")
	assert_true(r.end.y <= vp.y - _MapContextMenu.EDGE_MARGIN + 0.5, "clamped bottom inside viewport")

	# Zero built-in Godot tooltip_text anywhere inside MapContextMenu (ADR-0005).
	for child in menu.find_children("*", "Control", true, false):
		assert_eq((child as Control).tooltip_text, "", "zero built-in tooltip_text on %s" % child.name)

	# Selecting Province option closes menu and emits option_selected.
	menu.option_buttons()[2].pressed.emit()
	assert_false(menu.is_open(), "option click closes menu")
	assert_eq(selected.size(), 1)
	assert_eq(str(selected[0][0]), "province")
	assert_eq(int((selected[0][1] as Dictionary).get("province_id", 0)), 42)
	assert_eq(int(dismiss_count[0]), 1)

	# Re-open and dismiss with Esc key.
	menu.open_at(Vector2(200.0, 200.0), "Tile", "(125, 247)", items, vp)
	assert_true(menu.is_open())
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	menu._input(esc)
	assert_false(menu.is_open(), "Esc closes context menu")
	assert_eq(int(dismiss_count[0]), 2)

	# Re-open and dismiss by clicking outside on backdrop.
	menu.open_at(Vector2(200.0, 200.0), "Tile", "(125, 247)", items, vp)
	assert_true(menu.is_open())
	var bg_click := InputEventMouseButton.new()
	bg_click.button_index = MOUSE_BUTTON_LEFT
	bg_click.pressed = true
	bg_click.position = Vector2(20.0, 20.0)
	menu._on_backdrop_gui_input(bg_click)
	assert_false(menu.is_open(), "left-click outside closes context menu")
	assert_eq(int(dismiss_count[0]), 3)


func test_tile_details_renders_hero_painting_lightbox_and_geomantic_plate() -> void:
	var gd := game_data()
	var grid := ContinentGrid.from_continent(gd)
	var tx: int = 125
	var ty: int = 247
	var s := _make_minimal_session(gd, grid, tx, ty)
	var td: Dictionary = GameQuery.tile_land_details(s, tx, ty, grid)
	var art: Texture2D = PortraitPicker.tile_painting(str(td.get("biome", "temperate_forest")), tx, ty)
	assert_true(art != null, "tile painting resolves")

	var panel: TextPanel = auto_free(TextPanel.new())
	add_child(panel)
	panel.open_place_details(
		{
			"name": "Temperate Forest (%d, %d)" % [tx, ty],
			"kind": "water_tile" if bool(td.get("is_water", false)) else "wilderness_tile",
			"province_id": 12,
			"province_name": "Bình Thủy Tỉnh",
			"region": str(td.get("region_name", "")),
			"region_id": str(td.get("region_id", "")),
			"holder": str(td.get("holder_name", "")),
			"holder_id": str(td.get("holder_id", "")),
			"look": "68%% Temperate Forest · 32%% Highland\nElevation: %d m" % int(td.get("elevation_m", 0)),
			"lore": "Features: Spirit Vein",
			"biome": str(td.get("biome", "")),
			"tile": [tx, ty],
			"density": float(td.get("density", 1.0)),
			"land_match": float(td.get("land_match", 1.0)),
			"danger": int(td.get("danger", 1)),
			"temp_c": float(td.get("temp_c", 15.0)),
			"rain_mm": int(td.get("rain_mm", 900)),
			"shares_map": Dictionary(td.get("shares_map", {})),
			"variants_map": Dictionary(td.get("variants_map", {})),
			"density_breakdown": Dictionary(td.get("density_breakdown", {})),
			"land_match_lines": Array(td.get("land_match_lines", [])),
			"player_elements": PackedStringArray(td.get("player_elements", PackedStringArray())),
			"colourblind": false,
			"links": [{"label": "View Province: Bình Thủy Tỉnh", "kind": "province", "id": "12"}],
		},
		null,
		art
	)

	assert_true(panel.visible)
	var banner: Control = panel.find_child("PlaceBanner", true, false) as Control
	assert_true(banner != null, "16:9 hero banner renders for tile")
	var art_rect: TextureRect = banner.find_child("Art", true, false) as TextureRect
	assert_true(art_rect != null and art_rect.texture != null, "hero banner displays non-null biome painting")
	assert_true(panel.find_child("KpiDensityCard", true, false) != null, "Geomantic Plate Density KPI renders")
	assert_true(panel.find_child("KpiMatchCard", true, false) != null, "Geomantic Plate Resonance KPI renders")
	assert_true(panel.find_child("QiSpectrumCard", true, false) != null, "Geomantic Plate Qi Spectrum renders")
	assert_true(panel.find_child("PrimaryActionButton", true, false) == null, "no primary action button on pure tile")

	# Lightbox opens and closes cleanly with zero orphans.
	panel.open_lightbox()
	assert_true(panel.is_lightbox_open(), "lightbox opens for tile painting")
	panel.close_lightbox()
	assert_false(panel.is_lightbox_open(), "lightbox closes cleanly")
	panel.close_panel()
	assert_false(panel.visible)


func _load_v2_catalog_manifest() -> Dictionary:
	var raw_text: String = FileAccess.get_file_as_string("res://tools/asset-pipeline/tiles/tile_art_catalog.json")
	assert_true(raw_text != "", "tile_art_catalog.json loads from disk")
	var parsed: Variant = JSON.parse_string(raw_text)
	assert_true(parsed is Dictionary, "tile_art_catalog.json parses as Dictionary")
	var cat: Dictionary = parsed as Dictionary
	var manifest_tiles: Array = []
	var biomes_index: Dictionary = {}
	for raw_card in Array(cat.get("tiles", [])):
		if raw_card is Dictionary:
			var card: Dictionary = raw_card as Dictionary
			var cid: String = str(card.get("id", ""))
			var biome: String = str(card.get("biome", ""))
			manifest_tiles.append(
				{
					"id": cid,
					"path": "res://assets/art/tiles/%s.webp" % cid,
					"family": str(card.get("family", "")),
					"biome": biome,
					"climate": Array(card.get("climate", [])).duplicate(),
					"elevation": Array(card.get("elevation", [])).duplicate(),
					"geography": Array(card.get("geography", [])).duplicate(),
					"dev_tier": Array(card.get("dev_tier", [])).duplicate(),
					"features": Array(card.get("features", [])).duplicate(),
					"good_hint": str(card.get("good_hint", "")),
				}
			)
			if not biomes_index.has(biome):
				biomes_index[biome] = []
			(biomes_index[biome] as Array).append(cid)
	return {
		"schema_version": 2,
		"default": Array(biomes_index.get("temperate_forest", [])).duplicate(),
		"biomes": biomes_index,
		"tiles": manifest_tiles,
	}


func test_v2_tile_selector_covers_all_19_biomes_and_sibling_cohesion() -> void:
	var v2: Dictionary = _load_v2_catalog_manifest()
	assert_eq(Array(v2.get("tiles", [])).size(), 113, "real catalog contains all 113 cards")

	# 1. Every single one of the 19 biomes resolves a valid matching card.
	for biome in ALL_BIOMES:
		var card: Dictionary = PortraitPicker.select_tile_card(
			{
				"biome": biome,
				"tx": 42,
				"ty": 77,
				"climate_band": "mild",
				"elevation_band": "mid",
				"dev_tier": "wild",
				"has_road": false,
				"has_river": false,
				"is_coastal": biome == "sea" or biome == "mangrove",
				"features": [],
				"good_hint": "",
			},
			v2
		)
		assert_false(card.is_empty(), "v2 biome '%s' resolves a card" % biome)
		assert_eq(str(card.get("biome", "")), biome, "v2 biome '%s' returns exact biome match" % biome)
		assert_true(str(card.get("path", "")).begins_with("res://assets/art/tiles/"), "v2 path points to assets/art/tiles/")
		assert_true(str(card.get("family", "")) != "", "v2 card has non-empty family")

	# Unknown biome uses default fallback cleanly.
	var fallback_card: Dictionary = PortraitPicker.select_tile_card(
		{"biome": "nonexistent_biome_xyz", "tx": 5, "ty": 9, "climate_band": "mild", "dev_tier": "wild"},
		v2
	)
	assert_false(fallback_card.is_empty(), "unknown biome falls back cleanly in v2")

	# 2. Cold wild temperate_forest selects ONLY temperate_forest_cold_wild siblings, deterministically & with variety.
	var seen_ids: Dictionary = {}
	for i in 48:
		var tx: int = 10 + i * 3
		var ty: int = 20 + i * 5
		var ctx: Dictionary = {
			"biome": "temperate_forest",
			"tx": tx,
			"ty": ty,
			"temp_c": 1.0,
			"climate_band": "cold",
			"elevation_band": "mid",
			"dev_tier": "wild",
			"has_road": false,
			"has_river": false,
			"is_coastal": false,
			"features": [],
			"good_hint": "",
		}
		var a: Dictionary = PortraitPicker.select_tile_card(ctx, v2)
		var b: Dictionary = PortraitPicker.select_tile_card(ctx, v2)
		assert_eq(str(a.get("id", "")), str(b.get("id", "")), "v2 selection is deterministic per (tx, ty)")
		assert_eq(
			str(a.get("family", "")),
			"temperate_forest_cold_wild",
			"cold wild temperate_forest never gets warm/rural/settled/coastal/river/ore card (got %s)" % str(a.get("id", ""))
		)
		assert_false(Array(a.get("geography", [])).has("road"), "wild tile never gets road card")
		assert_false(Array(a.get("geography", [])).has("coastal"), "inland tile never gets coastal card")
		assert_false(Array(a.get("geography", [])).has("river"), "dry tile never gets river card")
		seen_ids[str(a.get("id", ""))] = true

	assert_eq(
		seen_ids.size(),
		3,
		"cold wild temperate_forest visits all 3 sibling variants (_v1, _v2, _v3) across coordinates"
	)
	assert_true(seen_ids.has("temperate_forest_cold_wild_v1"))
	assert_true(seen_ids.has("temperate_forest_cold_wild_v2"))
	assert_true(seen_ids.has("temperate_forest_cold_wild_v3"))


func test_v2_tile_selector_dev_tier_geography_and_feature_guards() -> void:
	var v2: Dictionary = _load_v2_catalog_manifest()

	# High-development settled warm grassland with road selects from grassland_warm_settled (never wild).
	var settled_grass: Dictionary = PortraitPicker.select_tile_card(
		{
			"biome": "grassland",
			"tx": 125,
			"ty": 247,
			"temp_c": 20.0,
			"climate_band": "warm",
			"elevation_band": "low",
			"dev_tier": "settled",
			"has_road": true,
			"has_river": false,
			"is_coastal": false,
			"features": [],
			"good_hint": "",
		},
		v2
	)
	assert_eq(
		str(settled_grass.get("family", "")),
		"grassland_warm_settled",
		"warm settled grassland selects grassland_warm_settled"
	)

	# Rural grassland without road selects grassland_rural_pasture (not settled-only, not wild).
	var rural_grass: Dictionary = PortraitPicker.select_tile_card(
		{
			"biome": "grassland",
			"tx": 130,
			"ty": 240,
			"climate_band": "mild",
			"elevation_band": "low",
			"dev_tier": "rural",
			"has_road": false,
			"has_river": false,
			"is_coastal": false,
			"features": [],
			"good_hint": "",
		},
		v2
	)
	assert_eq(
		str(rural_grass.get("family", "")),
		"grassland_rural_pasture",
		"rural grassland without road selects grassland_rural_pasture"
	)

	# River temperate_forest prefers temperate_forest_river_valley.
	var river_forest: Dictionary = PortraitPicker.select_tile_card(
		{
			"biome": "temperate_forest",
			"tx": 200,
			"ty": 110,
			"climate_band": "mild",
			"elevation_band": "low",
			"dev_tier": "wild",
			"has_road": false,
			"has_river": true,
			"is_coastal": false,
			"features": ["river"],
			"good_hint": "",
		},
		v2
	)
	assert_eq(
		str(river_forest.get("family", "")),
		"temperate_forest_river_valley",
		"river temperate_forest prefers river valley family"
	)

	# Inland non-river temperate_forest never gets river or coastal cards.
	var inland_forest: Dictionary = PortraitPicker.select_tile_card(
		{
			"biome": "temperate_forest",
			"tx": 200,
			"ty": 110,
			"climate_band": "mild",
			"elevation_band": "low",
			"dev_tier": "wild",
			"has_road": false,
			"has_river": false,
			"is_coastal": false,
			"features": [],
			"good_hint": "",
		},
		v2
	)
	assert_eq(str(inland_forest.get("family", "")), "temperate_forest_mild_wild")
	assert_false(Array(inland_forest.get("geography", [])).has("river"))
	assert_false(Array(inland_forest.get("geography", [])).has("coastal"))

	# Coastal wild temperate_forest selects coastal headland.
	var coastal_forest: Dictionary = PortraitPicker.select_tile_card(
		{
			"biome": "temperate_forest",
			"tx": 88,
			"ty": 99,
			"climate_band": "mild",
			"elevation_band": "low",
			"dev_tier": "wild",
			"has_road": false,
			"has_river": false,
			"is_coastal": true,
			"features": [],
			"good_hint": "",
		},
		v2
	)
	assert_eq(str(coastal_forest.get("family", "")), "temperate_forest_coastal_headland")

	# Volcano feature matching: lava vs no lava (never fake lava).
	var lava_volcano: Dictionary = PortraitPicker.select_tile_card(
		{
			"biome": "volcano",
			"tx": 108,
			"ty": 81,
			"climate_band": "mild",
			"elevation_band": "high",
			"dev_tier": "wild",
			"has_road": false,
			"has_river": false,
			"is_coastal": false,
			"features": ["lava"],
			"good_hint": "",
		},
		v2
	)
	assert_eq(str(lava_volcano.get("family", "")), "volcano_lava_wild", "volcano with lava gets volcano_lava_wild")

	var calm_volcano: Dictionary = PortraitPicker.select_tile_card(
		{
			"biome": "volcano",
			"tx": 108,
			"ty": 81,
			"climate_band": "mild",
			"elevation_band": "high",
			"dev_tier": "wild",
			"has_road": false,
			"has_river": false,
			"is_coastal": false,
			"features": [],
			"good_hint": "",
		},
		v2
	)
	assert_eq(
		str(calm_volcano.get("family", "")),
		"volcano_basalt_slope_wild",
		"volcano without lava gets basalt slope (no fake lava)"
	)
	assert_false(Array(calm_volcano.get("features", [])).has("lava"), "calm volcano card has no lava feature")


func test_game_query_tile_land_details_populates_art_context_and_v1_fallback() -> void:
	var gd := game_data()
	var grid := ContinentGrid.from_continent(gd)
	var v2: Dictionary = _load_v2_catalog_manifest()

	# Province 2 (Bình Thủy): development=8, coast=true, main_good="herb1"; tile (125, 247) is low coastal land.
	var tx: int = 125
	var ty: int = 247
	var s := _make_minimal_session(gd, grid, tx, ty)
	var before_rev: int = s.state_revision
	var before_db: Dictionary = s.db.to_dict()

	var td: Dictionary = GameQuery.tile_land_details(s, tx, ty, grid, 2)
	assert_eq(s.state_revision, before_rev, "province-enriched tile_land_details does not bump state_revision")
	assert_eq(s.db.to_dict(), before_db, "province-enriched tile_land_details performs zero WorldDB mutations")

	assert_eq(int(td.get("province_id", 0)), 2)
	assert_eq(int(td.get("province_development", 0)), 8)
	assert_true(bool(td.get("province_coast", false)))
	assert_eq(str(td.get("province_main_good", "")), "herb1")
	assert_eq(str(td.get("dev_tier", "")), "settled")
	assert_eq(str(td.get("good_hint", "")), "herb")
	assert_true(bool(td.get("is_coastal", false)))
	assert_true(["cold", "mild", "warm"].has(str(td.get("climate_band", ""))))
	assert_true(["low", "mid", "high"].has(str(td.get("elevation_band", ""))))

	var art_ctx: Dictionary = Dictionary(td.get("art_context", {}))
	assert_false(art_ctx.is_empty(), "art_context sub-dictionary populated")
	assert_eq(str(art_ctx.get("biome", "")), str(td.get("biome", "")))
	assert_eq(str(art_ctx.get("climate_band", "")), str(td.get("climate_band", "")))
	assert_eq(str(art_ctx.get("elevation_band", "")), str(td.get("elevation_band", "")))
	assert_eq(str(art_ctx.get("dev_tier", "")), "settled")
	assert_eq(str(art_ctx.get("good_hint", "")), "herb")
	assert_eq(bool(art_ctx.get("is_coastal", false)), bool(td.get("is_coastal", false)))
	assert_eq(bool(art_ctx.get("has_river", false)), bool(td.get("has_river", false)))
	assert_eq(bool(art_ctx.get("has_road", false)), bool(td.get("has_road", false)))

	# art_context works directly with both live v2 disk manifest and explicit v1 manifest override fallback.
	var picked_v2: Dictionary = PortraitPicker.select_tile_card(art_ctx, v2)
	assert_eq(str(picked_v2.get("biome", "")), str(td.get("biome", "")))
	PortraitPicker.clear_tile_art_cache()
	var live_card: Dictionary = PortraitPicker.select_tile_card(art_ctx)
	assert_false(live_card.is_empty(), "live v2 disk manifest resolves a card from select_tile_card")
	assert_eq(str(live_card.get("biome", "")), str(td.get("biome", "")))
	assert_true(str(live_card.get("path", "")).begins_with("res://assets/art/tiles/"))
	var live_tex: Texture2D = PortraitPicker.tile_painting_for(art_ctx)
	assert_true(live_tex != null, "tile_painting_for loads live v2 texture from disk")
	assert_eq(live_tex.get_width(), 1536)
	assert_eq(live_tex.get_height(), 864)

	var v1_manifest: Dictionary = {
		"schema_version": 1,
		"default": [1],
		"biomes": {str(td.get("biome", "")): [1]},
	}
	assert_true(
		PortraitPicker.select_tile_card(art_ctx, v1_manifest).is_empty(),
		"v1 manifest override returns {} from select_tile_card"
	)
	var v1_tex: Texture2D = PortraitPicker.tile_painting_for(art_ctx, v1_manifest)
	assert_true(v1_tex != null, "tile_painting_for falls back cleanly when given a v1 manifest override")

	# Sea tile: dev_tier stays "wild" even if a province_id is passed, and v2 selects a sea card.
	var sea_x: int = -1
	var sea_y: int = -1
	for sy in range(0, grid.height, 8):
		for sx in range(0, grid.width, 8):
			if grid.main_biome(sx, sy) == ContinentGrid.SEA_ID:
				sea_x = sx
				sea_y = sy
				break
		if sea_x >= 0:
			break
	assert_true(sea_x >= 0, "found a sea tile on ContinentGrid")
	var sea_td: Dictionary = GameQuery.tile_land_details(s, sea_x, sea_y, grid, 2)
	assert_true(bool(sea_td.get("is_water", false)))
	assert_eq(str(sea_td.get("biome", "")), "sea")
	assert_eq(str(sea_td.get("dev_tier", "")), "wild", "water tile keeps dev_tier == wild")
	var sea_ctx: Dictionary = Dictionary(sea_td.get("art_context", {}))
	assert_eq(str(sea_ctx.get("dev_tier", "")), "wild")
	assert_eq(str(sea_ctx.get("biome", "")), "sea")
	var sea_card: Dictionary = PortraitPicker.select_tile_card(sea_ctx, v2)
	assert_eq(str(sea_card.get("biome", "")), "sea", "sea art_context selects a sea v2 card")
