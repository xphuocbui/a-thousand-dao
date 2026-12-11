extends DaoTestSuite
## Stage 3A Polish verification (`MP-33` Map Label & Citadel Polish, `MP-34` Fight Boot Anchor & Combat HUD Contrast):
## - Far-zoom Great Sect realm titles (notably THIÊN XU TÔNG) clear all 7 Great Sect citadel footprints with 0 overlap,
##   while staying 100% world-locked (0 rebuilds / 0 tile drift on pan).
## - Tundra (BĂNG TÂM CÁC) and default terrain realm label styles enforce crisp outline & halo contrast without
##   breaking MODE_DEV precedence.
## - FightScreen instantiates and enters tree cleanly with equal top-left anchors on pre-ready sized children
##   (`_a11y_live_region`, `_ward_ring_a`, `_ward_ring_b`), guarded `_root_vbox` clamping, and zero 1280x720 overflow.
## - FightStatBar achieves >= 4.5:1 WCAG AA contrast across Health, Soul (normal + CB), Qi, Body, and Ward fills,
##   and snaps trailing damage lag immediately under reduced_motion.
## - Floating damage numbers enforce bright luminance over painted arenas and clear the portrait rim; HUD STATUS
##   chips keep medium names ("Bind The Flame", "Assay None Crit") untruncated with crisp dark text outlines.


func _map_view(reduced: bool = true) -> MapView:
	var gd := game_data()
	var cfg: Dictionary = gd.file("ui_hud").get("greybox", {}).duplicate(true)
	cfg["far_layer"] = ""
	cfg["near_layer"] = ""
	cfg["place_sprites"] = ""
	cfg["near_hi"] = ""
	cfg["terrain_shader"] = {}
	var v := MapView.new()
	v.size = Vector2(1920, 1080)
	v.setup(ContinentGrid.from_continent(gd), cfg, 4.0)
	v.set_accessibility(reduced, false)
	auto_free(v)
	return v


func _all_continent_regions() -> Dictionary:
	var gd := game_data()
	var cont: Dictionary = gd.file("world_continent")
	var sect_names: Dictionary = {
		"lac_ha": "Lạc Hà Tông",
		"thien_xu": "Thiên Xu Tông",
		"tung_dao": "Tùng Đào Cung",
		"bang_tam": "Băng Tâm Các",
		"thuy_vi": "Thúy Vi Tông",
		"thinh_vu": "Thính Vũ Lâu",
		"phuong_minh": "Phượng Minh Cung",
	}
	var regions: Array = []
	var region_holder: Dictionary = {}
	for r in Array(cont.get("regions", [])):
		var hk: String = str(r.get("holder", ""))
		var gid: int = int(r.get("id", 0))
		region_holder[gid] = hk
		regions.append({
			"name": str(r.get("name", "")),
			"centre": r.get("centre_tile", [0, 0]),
			"grid_id": gid,
			"holder_key": hk,
			"holder_name": str(sect_names.get(hk, hk)),
		})
	var seats: Array = []
	for p in Array(cont.get("places", [])):
		if str(p.get("kind", "")) == "great_seat":
			var tl: Array = Array(p.get("tile", [0, 0]))
			seats.append({
				"id": "seat_%d" % int(p.get("id", 0)),
				"name": str(p.get("name", "")),
				"tile": Vector2i(int(tl[0]), int(tl[1])),
				"kind": "great_seat",
				"rec": {"continent_id": int(p.get("id", 0))},
			})
	return {"regions": regions, "region_holder": region_holder, "seats": seats}


func test_far_zoom_sect_titles_clear_great_seat_citadels_including_thien_xu_tong() -> void:
	var gd := game_data()
	var world: Dictionary = _all_continent_regions()
	var regions: Array = world.regions
	var region_holder: Dictionary = world.region_holder
	var seats: Array = world.seats
	assert_eq(seats.size(), 7, "world_continent defines all 7 Great Sect seats")

	var places: Array = seats.duplicate()
	places.append({
		"id": "p_here",
		"name": "Tùng Hạ Thị",
		"tile": Vector2i(230, 118),
		"kind": "market",
		"rec": {"continent_id": 46},
	})
	var heading_path: String = str(gd.file("ui_hud").get("theme", {}).get("fonts", {}).get("heading", ""))
	var heading_font: Font = load(heading_path) as Font if heading_path != "" and ResourceLoader.exists(heading_path) else null

	for case_cfg in [
		[Vector2(1920, 1080), 16.0, 90.0, 244.0, 64.0],
		[Vector2(1280, 720), 16.0, 90.0, 80.0, 64.0],
	]:
		var sz: Vector2 = case_cfg[0]
		var v := _map_view(true)
		v.size = sz
		v.set_safe_margins(float(case_cfg[1]), float(case_cfg[2]), float(case_cfg[3]), float(case_cfg[4]))
		v.set_regions(regions, heading_font)
		v.set_state(places, Vector2i(230, 118), "p_here", "")
		v.set_bubbles([
			{"kind": "player", "place_id": "p_here", "tile": Vector2i(230, 118), "tooltip": "Player"},
			{"kind": "abode", "place_id": "p_here", "tile": Vector2i(230, 118), "tooltip": "Abode"},
		])
		v.zoom_fit()

		var planned: Array = v.realm_name_layout(heading_font)
		assert_eq(planned.size(), 7, "all 7/7 Great Sect realm titles planned with citadels at %s" % str(sz))
		var seat_rects: Array[Rect2] = v.great_seat_screen_rects()
		assert_eq(seat_rects.size(), 7, "great_seat_screen_rects returns all 7 citadel footprints at %s" % str(sz))

		var by_key: Dictionary = {}
		for item in planned:
			by_key[str(item.key)] = item
			var rbox: Rect2 = item.box as Rect2
			for sr in seat_rects:
				assert_false(
					rbox.intersects(sr),
					"realm title %s (%s) clears Great Sect citadel rect (%s) at %s" % [str(item.key), str(rbox), str(sr), str(sz)]
				)

		# Verify THIÊN XU TÔNG specifically stays inside its own landmass and avoids pairwise title overlaps.
		assert_true(by_key.has("thien_xu"), "THIÊN XU TÔNG planned at %s" % str(sz))
		var tx_item: Dictionary = by_key["thien_xu"]
		var tx_tile: Vector2 = v.local_to_tile(tx_item.centre as Vector2)
		var tx_gid: int = v.tile_region_at(int(floor(tx_tile.x)), int(floor(tx_tile.y)))
		assert_eq(
			str(region_holder.get(tx_gid, "")),
			"thien_xu",
			"nudged THIÊN XU TÔNG centre stays inside thien_xu landmass at %s" % str(sz)
		)
		for i in planned.size():
			for j in range(i + 1, planned.size()):
				assert_false(
					(planned[i].box as Rect2).intersects(planned[j].box as Rect2),
					"realms %s and %s do not overlap at %s" % [str(planned[i].key), str(planned[j].key), str(sz)]
				)


func test_far_zoom_citadel_avoidance_is_pan_invariant_with_zero_rebuilds() -> void:
	var gd := game_data()
	var world: Dictionary = _all_continent_regions()
	var heading_path: String = str(gd.file("ui_hud").get("theme", {}).get("fonts", {}).get("heading", ""))
	var heading_font: Font = load(heading_path) as Font if heading_path != "" and ResourceLoader.exists(heading_path) else null

	var v := _map_view(true)
	v.size = Vector2(1280, 720)
	v.set_safe_margins(16.0, 90.0, 80.0, 64.0)
	v.set_regions(world.regions, heading_font)
	v.set_state(world.seats, Vector2i(281, 182), "", "")
	v.zoom_fit()
	v.zoom_by(5.0 / v.tile_scale(), v.size * 0.5)

	var base_realms: Array = v.realm_name_layout(heading_font)
	var rb0: int = v.name_layout_rebuild_count()
	assert_eq(base_realms.size(), 7, "all 7 realms planned at sc=5.0 with citadels")
	var base_tiles: Dictionary = {}
	for item in base_realms:
		base_tiles[str(item.key)] = v.local_to_tile(item.centre as Vector2)

	for delta in [Vector2(40.0, 18.0), Vector2(-55.0, 22.0), Vector2(25.0, -30.0)]:
		v._center += delta
		v._clamp_center()
		v._relayout()
		var cur_realms: Array = v.realm_name_layout(heading_font)
		assert_eq(v.name_layout_rebuild_count(), rb0, "pan %s triggers 0 realm layout rebuilds" % str(delta))
		for item in cur_realms:
			var k: String = str(item.key)
			var tile_now: Vector2 = v.local_to_tile(item.centre as Vector2)
			assert_true(
				tile_now.distance_to(base_tiles[k] as Vector2) < 0.01,
				"realm %s stays world-locked on pan (drift=%.4f tiles)" % [k, tile_now.distance_to(base_tiles[k] as Vector2)]
			)


func test_tundra_and_terrain_realm_label_styles_boost_contrast() -> void:
	var v := _map_view(true)
	var base_st: Dictionary = v._realm_name_style(1.0, 20)
	var tundra_st: Dictionary = v._realm_name_style(1.0, 20, "bang_tam")
	assert_true((base_st.halo as Color).a >= 0.90, "default terrain halo alpha >= 0.90 for forest/terracotta contrast")
	assert_true(int(tundra_st.outline_px) >= 5, "BĂNG TÂM CÁC tundra outline >= 5 px (got %d)" % int(tundra_st.outline_px))
	assert_true((tundra_st.halo as Color).a >= 0.95, "BĂNG TÂM CÁC tundra halo alpha >= 0.95")
	assert_true((tundra_st.fill as Color).get_luminance() < 0.08, "BĂNG TÂM CÁC uses deep high-contrast espresso ink")

	v.set_province_colours({1: Color(0.96, 0.9, 0.72)}, MapView.MODE_DEV)
	var dev_st: Dictionary = v._realm_name_style(1.0, 20)
	assert_true(int(dev_st.outline_px) > int(base_st.outline_px), "MODE_DEV keeps thicker outline than default terrain")


func test_fight_screen_clean_anchors_and_zero_720p_overflow() -> void:
	var gd := game_data()
	var fs: FightScreen = auto_free(FightScreen.new())
	# Before entering the scene tree: pre-ready positioned children must use equal top-left opposite anchors.
	assert_eq(fs._a11y_live_region.anchor_left, fs._a11y_live_region.anchor_right, "FightLiveRegion has equal H anchors")
	assert_eq(fs._a11y_live_region.anchor_top, fs._a11y_live_region.anchor_bottom, "FightLiveRegion has equal V anchors")
	for wr in [fs._ward_ring_a, fs._ward_ring_b]:
		assert_eq(wr.anchor_left, wr.anchor_right, "%s has equal H anchors before _ready" % wr.name)
		assert_eq(wr.anchor_top, wr.anchor_bottom, "%s has equal V anchors before _ready" % wr.name)

	var host: Control = auto_free(Control.new())
	host.size = Vector2(1280, 720)
	add_child(host)
	fs.configure(gd.file("ui_hud").get("fight", {}), gd)
	fs.visible = true
	host.add_child(fs)
	fs.size = Vector2(1280, 720)
	await get_tree().process_frame
	await get_tree().process_frame

	assert_true(fs._root_vbox.is_node_ready(), "RootVBox enters ready cleanly")
	var hud_r: Rect2 = fs._vitals_hud_bar.get_global_rect()
	assert_true(hud_r.size.x > 100.0, "FightVitalsHudBar lays out with positive width at 720p")
	assert_true(hud_r.end.x <= 1280.5, "FightVitalsHudBar stays inside 1280 px width at 720p (got %.1f)" % hud_r.end.x)


func test_fight_stat_bar_wcag_contrast_and_reduced_motion_lag_snap() -> void:
	var cases := [
		["Health", Color("#C04040"), 9.0],
		["Soul", FightHudTelegraphs.COL_INDIGO_SOUL, 9.0],
		["SoulCB", FightHudTelegraphs.COL_INDIGO_SOUL_CB, 9.0],
		["Qi", Color("#1F5498"), 4.5],
		["Body", Color("#735022"), 9.0],
		["Ward", Color("#7AB8D8"), 7.0],
	]
	for spec in cases:
		var bar: FightStatBar = auto_free(FightStatBar.new())
		bar.title = str(spec[0])
		bar.fill = spec[1] as Color
		bar.set_reading(650.0, 1000.0)
		assert_true(bar.text_outline_size >= 3, "%s bar has crisp dark text outline >= 3 px" % str(spec[0]))
		var cr: float = bar.text_contrast_ratio()
		assert_true(
			cr >= float(spec[2]),
			"%s bar text contrast ratio %.2f:1 >= %.1f:1" % [str(spec[0]), cr, float(spec[2])]
		)

	# Reduced motion: trailing HP damage lag snaps immediately to value without animated drain.
	var hp_rm: FightStatBar = auto_free(FightStatBar.new())
	hp_rm.lag_enabled = true
	hp_rm.set_reading(1000.0, 1000.0)
	hp_rm.set_reading(420.0, 1000.0)
	assert_near(hp_rm.lag_value, 1000.0, 0.01, "lag captures previous HP before stepping")
	hp_rm.step_lag(0.016, true)
	assert_near(hp_rm.lag_value, 420.0, 0.01, "reduced_motion snaps lag_value immediately to current HP")

	# Normal motion: lag holds briefly before easing down.
	var hp_anim: FightStatBar = auto_free(FightStatBar.new())
	hp_anim.lag_enabled = true
	hp_anim.lag_hold_sec = 0.15
	hp_anim.set_reading(1000.0, 1000.0)
	hp_anim.set_reading(420.0, 1000.0)
	hp_anim.step_lag(0.05, false)
	assert_true(hp_anim.lag_value > 999.0, "normal motion holds trailing lag during hold window")
	hp_anim.step_lag(1.0, false)
	assert_near(hp_anim.lag_value, 420.0, 0.05, "normal motion finishes draining lag_value to current HP")


func test_fight_floating_numbers_and_hud_status_chips_readability() -> void:
	var gd := game_data()
	var host: Control = auto_free(Control.new())
	host.size = Vector2(1920, 1080)
	add_child(host)
	var fs: FightScreen = auto_free(FightScreen.new())
	var fcfg: Dictionary = gd.file("ui_hud").get("fight", {}).duplicate(true)
	fcfg["dtype_colors"] = {"wood": "#3A4A28", "phys": "#4D463E", "soul": "#6E5CC8"}
	fs.configure(fcfg, gd)
	host.add_child(fs)
	fs.size = Vector2(1920, 1080)
	await get_tree().process_frame

	# 1. Dim dtype colors are lifted to bright luminance >= 0.36 for dark painted duel arenas.
	for dt in ["wood", "phys", "soul"]:
		var fc: Color = fs._float_color(dt, false)
		var lum: float = FightStatBar.relative_luminance(fc)
		assert_true(lum >= 0.36, "floating %s color luminance %.3f >= 0.36 over painted arenas" % [dt, lum])

	# 2. HUD status chips keep 14-15 char names ("Bind The Flame", "Assay None Crit") untruncated with crisp outline.
	var chip_flow: HFlowContainer = auto_free(HFlowContainer.new())
	host.add_child(chip_flow)
	fs._set_hud_status_chips(chip_flow, [
		{"key": "s1", "short": "Bind The Flame", "count": "1", "polarity": "debuff", "icon": null},
		{"key": "s2", "short": "Assay None Crit", "count": "1", "polarity": "neutral", "icon": null},
	])
	assert_eq(chip_flow.get_child_count(), 2, "two HUD status chips created")
	var lbl0: Label = chip_flow.get_child(0).get_meta(&"lbl", null) as Label
	var lbl1: Label = chip_flow.get_child(1).get_meta(&"lbl", null) as Label
	assert_eq(lbl0.text, "Bind The Flame 1", "Bind The Flame renders untruncated on desktop HUD chip")
	assert_eq(lbl1.text, "Assay None Crit 1", "Assay None Crit renders untruncated on desktop HUD chip")
	assert_true(lbl0.get_theme_constant(&"outline_size") >= 2, "HUD status chip label has crisp dark outline >= 2 px")
