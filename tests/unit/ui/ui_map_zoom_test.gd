extends DaoTestSuite
## MapView's zoom and political map (design/ux/hud.md, Map zoom and the political map): the momentum zoom, gliding
## jumps, the transition band's weights, reduced motion, and the political bake. The view is driven frame by frame
## through _process with a fixed 1/60 s step, so no timing depends on the machine.

const DT := 1.0 / 60.0


func _view(reduced: bool = false) -> MapView:
	var gd := game_data()
	var cfg: Dictionary = gd.file("ui_hud").get("greybox", {}).duplicate(true)
	cfg["far_layer"] = ""   # the zoom and political rules do not need the painted layers
	cfg["near_layer"] = ""
	cfg["place_sprites"] = ""
	cfg["near_hi"] = ""
	cfg["terrain_shader"] = {}   # the zoom and political rules do not need the terrain shader either
	var v := MapView.new()
	v.size = Vector2(1920, 1080)
	v.setup(ContinentGrid.from_continent(gd), cfg, 4.0)
	v.set_accessibility(reduced, false)
	auto_free(v)
	return v


func _run(v: MapView, seconds: float) -> Array:
	var trace: Array = []
	for i in int(round(seconds / DT)):
		v._process(DT)
		trace.append(v.tile_scale())
	return trace


func test_one_notch_travels_about_one_zoom_step_and_comes_to_rest() -> void:
	var v := _view()
	var z0: float = v.tile_scale()
	v.zoom_by(1.25, v.size * 0.5)
	var trace: Array = _run(v, 0.6)
	assert_near(float(trace[-1]) / z0, 1.25, 0.25 * 0.03 * 1.25 + 0.01, "one notch travels about zoom_step within 0.6 s")
	var steps: Array = []
	for i in range(1, trace.size()):
		steps.append(float(trace[i]) - float(trace[i - 1]))
	assert_true(float(steps[0]) > float(steps[steps.size() - 1]), "it decelerates: the first frame moves more than the last")


func test_a_quick_burst_of_notches_builds_speed() -> void:
	var one := _view()
	one.zoom_by(1.25, one.size * 0.5)
	var a: Array = _run(one, 0.3)
	var burst := _view()
	burst.zoom_by(1.25, burst.size * 0.5)
	_run(burst, 0.1)
	burst.zoom_by(1.25, burst.size * 0.5)
	_run(burst, 0.1)
	burst.zoom_by(1.25, burst.size * 0.5)
	var b: Array = _run(burst, 0.1)
	assert_true(float(b[-1]) > float(a[-1]) * 1.2, "three notches 0.1 s apart zoom further and faster than one (%.2f vs %.2f)" % [b[-1], a[-1]])


func test_a_glide_speeds_up_then_slows_down() -> void:
	var v := _view()
	v.set_region_zoom(true, Vector2(270, 180))
	var trace: Array = _run(v, 0.6)
	assert_near(float(trace[-1]), 12.0, 0.05, "the glide lands on region_zoom_px")
	var d: Array = []
	for i in range(1, trace.size()):
		d.append(absf(float(trace[i]) - float(trace[i - 1])))
	var peak: int = 0
	for i in d.size():
		if float(d[i]) > float(d[peak]):
			peak = i
	assert_true(peak > 2 and peak < d.size() - 3, "the speed peaks in the middle (frame %d of %d): ease in, ease out" % [peak, d.size()])


func test_reduced_motion_lands_at_once() -> void:
	var v := _view(true)
	var z0: float = v.tile_scale()
	v.zoom_by(1.25, v.size * 0.5)
	assert_near(v.tile_scale() / z0, 1.25, 0.001, "a step lands at once")
	v.zoom_fit()
	assert_near(v.tile_scale(), z0, 0.001, "a glide lands at once")
	assert_false(v.is_moving(), "nothing carries on")


func test_the_zoom_stays_between_the_fit_and_the_deepest_zoom() -> void:
	var v := _view(true)
	var fit: float = v.tile_scale()
	v.zoom_by(0.5, v.size * 0.5)
	assert_near(v.tile_scale(), fit, 0.001, "never past the fit")
	for i in 20:
		v.zoom_by(1.25, v.size * 0.5)
	assert_near(v.tile_scale(), float(v._zcfg.get("zoom_max_px", 0.0)), 0.5, "the deepest zoom is zoom_max_px")
	assert_true(v.tile_scale() >= 36.0, "the 4x near layer allows about twice the old deepest zoom (18)")


func test_the_band_weights_and_region_zoom() -> void:
	var v := _view(true)
	assert_near(v.near_weight(), 0.0, 0.001, "at the fit (3 px per tile) the paper map leads")
	v.zoom_by(8.1 / v.tile_scale(), v.size * 0.5)
	assert_near(v.near_weight(), 0.5, 0.02, "the band's middle (8.1 px per tile) weighs 0.5")
	v.zoom_by(9.6 / v.tile_scale(), v.size * 0.5)
	assert_near(v.near_weight(), 1.0, 0.001, "near_to_px: the relief alone")
	assert_true(v.is_region_zoom(), "region zoom")


func test_the_political_map_tints_each_region_by_its_holder_and_draws_bold_borders_between_holders() -> void:
	var v := _view(true)
	var regions: Array = [
		{"name": "A", "centre": [100, 100], "grid_id": 1, "holder_key": "tung_dao", "holder_name": "Tùng Đào Cung"},
		{"name": "B", "centre": [200, 100], "grid_id": 2, "holder_key": "thien_xu", "holder_name": "Thiên Xu Tông"}]
	v.set_regions(regions, null)
	var cfg: Dictionary = game_data().file("ui_hud").greybox.map_zoom
	var probe: Dictionary = v.politics_probe(1)
	var want := Color.from_string(str(cfg.sect_colours.tung_dao), Color.BLACK)
	assert_near((probe.colour as Color).r, want.r, 0.01, "region 1 takes its holder's colour")
	assert_true(int(probe.realms) == 2, "one name per great sect")
	var again: Dictionary = v.politics_probe(1)
	v.set_regions(regions, null)
	assert_eq(v.politics_probe(1).bold, again.bold, "the same holders rebake nothing new")


func test_province_lines_are_hidden_at_the_fit_on_any_screen_and_full_by_1_7_times_it() -> void:
	for sz in [Vector2(1280, 720), Vector2(1920, 1080), Vector2(3840, 2160)]:
		var v := _view(true)
		v.size = sz
		v.zoom_fit()
		assert_near(v.province_line_weight(), 0.0, 0.001, "hidden at the fit at %s" % str(sz))
		v.zoom_by(1.7, v.size * 0.5)
		assert_near(v.province_line_weight(), 1.0, 0.001, "full at 1.7 x the fit at %s" % str(sz))


func test_province_lines_lie_only_between_provinces_of_one_region() -> void:
	var v := _view(true)
	var regions: Array = [{"name": "A", "centre": [100, 100], "grid_id": 1, "holder_key": "tung_dao", "holder_name": "T"}]
	v.set_regions(regions, null)
	var probe: Dictionary = v.politics_probe(1)
	assert_true(int(probe.provinces) > 0, "the provinces file gives province lines (%d)" % int(probe.provinces))
	for ln in v._prov_lines:
		var same: bool = int(v._prov_region[int(ln.a)]) == int(v._prov_region[int(ln.b)])
		assert_eq(v._lines_prov.has(ln.pts), same, "a line is a province line exactly when both sides share a region")


func test_every_file_line_lands_in_exactly_one_set() -> void:
	var v := _view(true)
	v.set_regions([{"name": "A", "centre": [100, 100], "grid_id": 1, "holder_key": "tung_dao", "holder_name": "T"}], null)
	var p: Dictionary = v.politics_probe(1)
	assert_eq(int(p.bold) + int(p.thin) + int(p.provinces), v._prov_lines.size(), "holder + region + province = the file's lines")


func test_streamed_tiles_in_view_are_the_chunks_the_view_touches() -> void:
	# Arrange: 40-tile chunks over the 540 x 360 continent (14 x 9 chunks)
	var view := Rect2(Vector2(75, 30), Vector2(10, 20))   # tiles 75..85 x 30..50
	# Act
	var got: Array = MapView.chunks_in_view(view, 40, 14, 9)
	# Assert
	assert_eq(got, [Vector2i(1, 0), Vector2i(2, 0), Vector2i(1, 1), Vector2i(2, 1)], "a view across a chunk corner needs its four chunks")
	assert_eq(MapView.chunks_in_view(Rect2(Vector2(-50, -50), Vector2(20, 20)), 40, 14, 9), [], "a view off the map needs none")
	assert_eq(MapView.chunks_in_view(Rect2(Vector2(530, 350), Vector2(30, 30)), 40, 14, 9), [Vector2i(13, 8)], "the last chunk is clamped at the map's corner")
	assert_eq(MapView.chunks_in_view(view, 40, 14, 9, 40.0).size(), 12, "a one-chunk margin adds the ring around the view")


func test_streamed_tiles_draw_only_when_zoomed_in_past_hi_from_px() -> void:
	# Arrange: a view with a (fake) tile manifest and no files, so nothing loads
	var v := _view(true)
	v._hi = {"dir": "res://nowhere", "chunk_tiles": 40, "px_per_tile": 48, "pad": 16, "cols": 14, "rows": 9}
	# Act / Assert
	assert_false(v.hi_active(), "at the fit the overview alone")
	v.zoom_by(float(v._zcfg.get("hi_from_px", 14.0)) / v.tile_scale() * 1.01, v.size * 0.5)
	assert_true(v.hi_active(), "past hi_from_px the streamed tiles draw")
	v._stream_hi()
	assert_eq(int(v.hi_probe().pending), 0, "missing files are never requested")



func test_built_places_keep_one_symbol_size_and_natural_landmarks_none() -> void:
	# Arrange: the shipped symbol config (style G, user 2026-11-23; one size at every zoom since 2026-11-24)
	var gd := game_data()
	var cfg: Dictionary = gd.file("ui_hud").get("greybox", {}).duplicate(true)
	var v := _view(true)
	v._load_symbols(cfg.get("place_symbols", {}))
	# Act
	var start: float = v.symbol_side("city")
	v.zoom_by(float(v._zcfg.get("zoom_max_px", 40.0)) / v.tile_scale(), v.size * 0.5)
	var deepest: float = v.symbol_side("city")
	# Assert
	assert_near(start, float(cfg.place_symbols.px.city), 0.01, "a city's symbol starts at its configured px")
	assert_near(deepest, float(cfg.place_symbols.px.city), 0.01, "and keeps that size at the deepest zoom (user 2026-11-24: one size)")
	assert_eq(v.symbol_side("volcano"), 0.0, "a natural landmark has no symbol: it is painted into the terrain")
	assert_eq(v.symbol_side("peak"), 0.0, "nor a peak")


func test_place_symbol_uses_bespoke_override_and_falls_back_cleanly() -> void:
	var gd := game_data()
	var cfg: Dictionary = gd.file("ui_hud").get("greybox", {}).duplicate(true)
	var v := _view(true)
	v._load_symbols(cfg.get("place_symbols", {}))
	var generic_seat: Texture2D = v._symbols.get("great_seat", null)
	assert_true(generic_seat != null, "generic great_seat symbol loads")
	for cid in [2, 5, 214, 449, 558, 874, 1110]:
		var bespoke: Texture2D = v._place_symbol({"id": "s_%d" % cid, "kind": "great_seat", "rec": {"continent_id": cid}})
		assert_true(bespoke != null, "bespoke great sect silhouette %d loads cleanly" % cid)
		assert_true(bespoke != generic_seat, "bespoke great sect %d overrides generic symbol" % cid)
	var missing: Texture2D = v._place_symbol({"id": "s_missing", "kind": "great_seat", "rec": {"continent_id": 999999}})
	assert_eq(missing, generic_seat, "missing per-place file falls back cleanly to generic kind symbol")
	var landmark: Texture2D = v._place_symbol({"id": "lm", "kind": "peak", "rec": {"continent_id": 999999}})
	assert_eq(landmark, null, "natural landmark without bespoke symbol returns null")


func test_anti_measles_lod_visibility_at_continent_mid_and_near_zoom() -> void:
	var v := _view(true)
	v.set_state([], Vector2i(100, 100), "p_here", "p_dest")
	var fit: float = v.tile_scale()
	var great := {"id": "p_great", "kind": "great_seat", "rec": {}}
	var here := {"id": "p_here", "kind": "village", "rec": {}}
	var dest := {"id": "p_dest", "kind": "mine", "rec": {}}
	var minor := {"id": "p_minor", "kind": "minor_seat", "rec": {}}
	var city := {"id": "p_city", "kind": "city", "rec": {}}
	var hall := {"id": "p_hall", "kind": "sect_hall", "rec": {}}
	var town := {"id": "p_town", "kind": "town", "rec": {}}
	var market := {"id": "p_market", "kind": "market", "rec": {}}
	var village := {"id": "p_vil", "kind": "village", "rec": {}}
	var mine := {"id": "p_mine", "kind": "mine", "rec": {}}
	var ruin := {"id": "p_ruin", "kind": "ruin", "rec": {}}
	var v2_ruin := {"id": "p_v2r", "kind": "ruin", "rec": {"v2_slot": 1}}

	# Continent fit: only great_seat, player place, and destination show (zero measles clutter).
	assert_false(v._place_hidden_at(great, fit), "great_seat visible at continent fit")
	assert_false(v._place_hidden_at(here, fit), "player's current place visible at continent fit")
	assert_false(v._place_hidden_at(dest, fit), "destination visible at continent fit")
	for hidden_far in [minor, city, hall, town, market, village, mine, ruin, v2_ruin]:
		assert_true(v._place_hidden_at(hidden_far, fit), "%s hidden at continent fit (anti-measles)" % hidden_far.kind)

	# Early mid zoom (fit * 1.4): minor_seat, sect_hall, city appear; villages/mines/landmarks stay hidden.
	var mid1: float = fit * 1.4
	assert_false(v._place_hidden_at(minor, mid1), "minor_seat revealed at mid zoom")
	assert_false(v._place_hidden_at(city, mid1), "city revealed at mid zoom")
	assert_false(v._place_hidden_at(hall, mid1), "sect_hall revealed at mid zoom")
	assert_true(v._place_hidden_at(village, mid1), "village still hidden at early mid zoom")
	assert_true(v._place_hidden_at(ruin, mid1), "landmark still hidden at early mid zoom")

	# Late mid zoom (fit * 1.75): towns & markets join before relief.
	var mid2: float = fit * 1.75
	assert_false(v._place_hidden_at(town, mid2), "town revealed at late mid zoom")
	assert_false(v._place_hidden_at(market, mid2), "market revealed at late mid zoom")
	assert_true(v._place_hidden_at(village, mid2), "village still hidden before close relief zoom")

	# Near relief zoom (12 px): mines, landmarks, and villages are all revealed; v2 landmarks wait until 14 px.
	assert_false(v._place_hidden_at(mine, 12.0), "mine revealed at near zoom")
	assert_false(v._place_hidden_at(ruin, 12.0), "authored landmark revealed at near zoom")
	assert_false(v._place_hidden_at(village, 12.0), "village revealed at near zoom")
	assert_true(v._place_hidden_at(v2_ruin, 12.0), "v2 landmark waits for v2_places_from_px")
	assert_false(v._place_hidden_at(v2_ruin, 15.0), "v2 landmark revealed past v2_places_from_px")


func test_province_outline_closes_loops_for_inland_and_coastal_provinces() -> void:
	var v := _view(true)
	assert_false(v._prov_ids.is_empty(), "province tile index loaded")
	var inland_id: int = 0
	var coastal_id: int = 0
	for pid in v._prov_bounds:
		var box: Rect2i = v._prov_bounds[pid]
		var touches_sea: bool = false
		for y in range(box.position.y, box.end.y):
			for x in range(box.position.x, box.end.x):
				if v._prov_id_at(x, y) != int(pid):
					continue
				if v._prov_id_at(x - 1, y) == 0 or v._prov_id_at(x + 1, y) == 0 or v._prov_id_at(x, y - 1) == 0 or v._prov_id_at(x, y + 1) == 0:
					touches_sea = true
					break
			if touches_sea:
				break
		if touches_sea and coastal_id == 0:
			coastal_id = int(pid)
		elif not touches_sea and inland_id == 0:
			inland_id = int(pid)
		if inland_id > 0 and coastal_id > 0:
			break
	assert_true(inland_id > 0 and coastal_id > 0, "continent has both inland (%d) and coastal (%d) provinces" % [inland_id, coastal_id])
	for pair in [["inland", inland_id], ["coastal", coastal_id]]:
		var outlines: Array = v._province_outline(int(pair[1]))
		assert_false(outlines.is_empty(), "%s province %d builds outline polylines" % [pair[0], int(pair[1])])
		var has_closed: bool = false
		for pl in outlines:
			var pts: PackedVector2Array = pl
			assert_true(pts.size() >= 4, "%s province polyline is smoothed (%d pts)" % [pair[0], pts.size()])
			if pts[0].distance_to(pts[pts.size() - 1]) < 0.01:
				has_closed = true
		assert_true(has_closed, "%s province %d has a closed perimeter loop" % [pair[0], int(pair[1])])
		assert_eq(v._province_outline(int(pair[1])), outlines, "outline is cached on repeat lookup")


class _StubWindow extends GameWindow:
	var _k: String
	func _init(k: String) -> void:
		super._init()
		_k = k
	func kind() -> String:
		return _k
	func window_title(v: Dictionary) -> String:
		return str(v.get("title", _k))
	func _build() -> void:
		line(str(view.get("title", "")))


func test_selected_province_syncs_with_window_host_shown_and_closed() -> void:
	var v := _view(true)
	var host: WindowHost = auto_free(WindowHost.new())
	host.register(_StubWindow.new("provinces"))
	host.register(_StubWindow.new("character"))
	host.reader = func(k: String, sub: String) -> Dictionary: return {"title": k + ":" + sub, "id": int(sub) if sub != "" else 42}
	add_child(host)
	host.shown.connect(func(k: String, sub: String):
		if k == "provinces":
			v.set_selected_province(int(sub) if sub != "" else 42)
		else:
			v.set_selected_province(0))
	host.closed.connect(func(): v.set_selected_province(0))
	assert_eq(v.selected_province(), 0, "starts with no province selected")
	host.open("provinces", "155")
	assert_eq(v.selected_province(), 155, "opening province 155 selects it on the map")
	host.open("character", "")
	assert_eq(v.selected_province(), 0, "switching to character clears selected province")
	host.back()
	assert_eq(v.selected_province(), 155, "navigating back to province 155 restores selection")
	host.close_panel()
	assert_eq(v.selected_province(), 0, "closing window host clears selected province")


func test_safe_margins_keep_bang_tam_below_top_bar_and_east_coast_clear_of_rail() -> void:
	# 1080p full rail (right=244) and 720p compact icon rail (right=80)
	for case_cfg in [[Vector2(1920, 1080), 16.0, 90.0, 244.0, 64.0], [Vector2(1280, 720), 16.0, 90.0, 80.0, 64.0]]:
		var sz: Vector2 = case_cfg[0]
		var l: float = float(case_cfg[1])
		var t: float = float(case_cfg[2])
		var r: float = float(case_cfg[3])
		var b: float = float(case_cfg[4])
		var v := _view(true)
		v.size = sz
		v.set_safe_margins(l, t, r, b)
		v.zoom_fit()
		var bang_tam: Vector2 = v.tile_to_local(Vector2i(400, 24))
		var seat_top_y: float = bang_tam.y - 32.0 * 0.90
		assert_true(seat_top_y >= t - 1.0,
			"Băng Tâm Các top (%.1f) clears top bar margin %.1f at %s" % [seat_top_y, t, str(sz)])
		var east_edge_x: float = v.tile_to_local(Vector2i(539, 180)).x
		assert_true(east_edge_x <= sz.x - r + 1.0,
			"eastern continent edge (%.1f) clears right rail %.1f at %s" % [east_edge_x, sz.x - r, str(sz)])


func test_mid_zoom_hides_area_bubbles_and_keeps_player_and_abode() -> void:
	var v := _view(true)
	v.set_state([
		{"id": "p_here", "name": "Tùng Hạ Thị", "tile": Vector2i(200, 120), "kind": "market", "rec": {}},
		{"id": "p_seat", "name": "Tùng Đào Cung", "tile": Vector2i(206, 126), "kind": "great_seat", "rec": {}},
	], Vector2i(200, 120), "p_here", "")
	v.set_bubbles([
		{"kind": "player", "place_id": "p_here", "tile": Vector2i(200, 120), "tooltip": "Player"},
		{"kind": "abode", "place_id": "p_here", "tile": Vector2i(200, 120), "tooltip": "Abode"},
		{"kind": "market", "place_id": "p_here", "tile": Vector2i(200, 120), "tooltip": "Market"},
		{"kind": "sect", "place_id": "p_seat", "tile": Vector2i(206, 126), "tooltip": "Sect"},
	])
	# Mid zoom (8.5 px): area bubbles hidden, player + abode remain visible.
	v.set_region_zoom(true, Vector2(200, 120))
	v.zoom_by(8.5 / v.tile_scale(), v.size * 0.5)
	var mid_kinds: Array = v.visible_bubbles().map(func(mb): return str(mb.kind))
	assert_true(mid_kinds.has("player") and mid_kinds.has("abode"), "player & abode stay visible at mid zoom")
	assert_false(mid_kinds.has("market") or mid_kinds.has("sect"), "area action medallions hidden at mid zoom (8.5 px)")
	# Near zoom (16 px): area bubbles revealed cleanly.
	v.zoom_by(16.0 / v.tile_scale(), v.size * 0.5)
	var near_kinds: Array = v.visible_bubbles().map(func(mb): return str(mb.kind))
	assert_true(near_kinds.has("market") and near_kinds.has("sect"), "area action medallions show at near zoom (16 px)")


func test_sub_region_names_hidden_at_far_zoom_and_visible_from_5px() -> void:
	var v := _view(true)
	assert_false(v.sub_region_names_visible(), "sub-region labels hidden at far continent fit")
	v.zoom_by(4.8 / v.tile_scale(), v.size * 0.5)
	assert_false(v.sub_region_names_visible(), "sub-region labels stay hidden below 5.0 px")
	v.zoom_by(5.2 / v.tile_scale(), v.size * 0.5)
	assert_true(v.sub_region_names_visible(), "sub-region labels appear at >= 5.0 px")


func test_realm_anchors_land_on_continental_interior_never_over_sea() -> void:
	var v := _view(true)
	var gd := game_data()
	var cont: Dictionary = gd.file("world_continent")
	var regions: Array = []
	for r in Array(cont.get("regions", [])):
		regions.append({
			"name": str(r.get("name", "")),
			"centre": r.get("centre_tile", [0, 0]),
			"grid_id": int(r.get("id", 0)),
			"holder_key": str(r.get("holder", "")),
			"holder_name": str(r.get("holder", "")),
		})
	v.set_regions(regions, null)
	var region_holder: Dictionary = {}
	for r in regions:
		region_holder[int(r.grid_id)] = str(r.holder_key)
	var checked: int = 0
	for hk in ["lac_ha", "thien_xu", "tung_dao", "bang_tam", "thuy_vi", "thinh_vu", "phuong_minh"]:
		var anc: Vector2 = v.realm_anchor(hk)
		assert_true(anc.x >= 0.0, "Great Sect %s has a baked realm anchor" % hk)
		checked += 1
		var gid: int = v.tile_region_at(int(anc.x), int(anc.y))
		assert_true(gid > 0, "realm %s anchor (%.1f, %.1f) sits on land, never sea" % [hk, anc.x, anc.y])
		assert_eq(str(region_holder.get(gid, "")), hk, "realm %s anchor sits inside its own territory" % hk)
	assert_eq(checked, 7, "verified all 7 Great Sect realm anchors")


func test_colourblind_palette_rebakes_immediately_with_clear_separation() -> void:
	var v := _view(true)
	var regions: Array = [
		{"name": "A", "centre": [100, 100], "grid_id": 1, "holder_key": "tung_dao", "holder_name": "Tùng Đào Cung"},
		{"name": "B", "centre": [200, 100], "grid_id": 2, "holder_key": "thuy_vi", "holder_name": "Thúy Vi Tông"},
	]
	v.set_regions(regions, null)
	var normal_c1: Color = v.politics_probe(1).colour
	var normal_c2: Color = v.politics_probe(2).colour
	v.set_accessibility(true, true)
	var cb_c1: Color = v.politics_probe(1).colour
	var cb_c2: Color = v.politics_probe(2).colour
	assert_false(cb_c1.is_equal_approx(normal_c1), "cb mode shifts tung_dao wash immediately")
	assert_false(cb_c2.is_equal_approx(normal_c2), "cb mode shifts thuy_vi wash immediately")
	assert_true(absf(cb_c1.b - cb_c2.b) > 0.4, "adjacent tung_dao and thuy_vi separate strongly along blue-yellow axis in cb mode")


func test_all_seven_great_sect_realm_names_planned_at_1080p_and_720p_far_fit() -> void:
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
	for r in Array(cont.get("regions", [])):
		var hk: String = str(r.get("holder", ""))
		regions.append({
			"name": str(r.get("name", "")),
			"centre": r.get("centre_tile", [0, 0]),
			"grid_id": int(r.get("id", 0)),
			"holder_key": hk,
			"holder_name": str(sect_names.get(hk, hk)),
		})
	var heading_path: String = str(gd.file("ui_hud").get("theme", {}).get("fonts", {}).get("heading", ""))
	var heading_font: Font = load(heading_path) as Font if heading_path != "" and ResourceLoader.exists(heading_path) else null
	# Test both 1920x1080 far fit (full rail) and 1280x720 far fit (compact rail).
	for case_cfg in [[Vector2(1920, 1080), 16.0, 90.0, 244.0, 64.0], [Vector2(1280, 720), 16.0, 90.0, 80.0, 64.0]]:
		var sz: Vector2 = case_cfg[0]
		var v := _view(true)
		v.size = sz
		v.set_safe_margins(float(case_cfg[1]), float(case_cfg[2]), float(case_cfg[3]), float(case_cfg[4]))
		v.set_regions(regions, heading_font)
		v.zoom_fit()
		var planned: Array = v.realm_name_layout(heading_font)
		assert_eq(planned.size(), 7, "all 7/7 Great Sect realm names planned (0 dropped) at %s far fit (got %d)" % [str(sz), planned.size()])
		var by_key: Dictionary = {}
		for item in planned:
			var k: String = str(item.key)
			by_key[k] = item
			assert_true(int(item.font_size) >= 11, "realm %s font size %d >= 11 px at %s" % [k, int(item.font_size), str(sz)])
			assert_false((item.lines as PackedStringArray).is_empty(), "realm %s has non-empty lines at %s" % [k, str(sz)])
		for hk in sect_names:
			assert_true(by_key.has(hk), "Great Sect %s is present in planned far labels at %s" % [hk, str(sz)])
		# Zero pairwise overlaps between any two Great Sect labels.
		for i in planned.size():
			for j in range(i + 1, planned.size()):
				var bi: Rect2 = planned[i].box
				var bj: Rect2 = planned[j].box
				assert_false(bi.intersects(bj), "realm %s and %s do not overlap at %s" % [str(planned[i].key), str(planned[j].key), str(sz)])
		# THÚY VI TÔNG must stay inside its border and strictly left of TÙNG ĐÀO CUNG.
		var thuy_box: Rect2 = by_key["thuy_vi"].box
		var tung_box: Rect2 = by_key["tung_dao"].box
		var thuy_bounds: Vector2 = by_key["thuy_vi"].bounds_x
		assert_true(thuy_box.end.x <= thuy_bounds.y + 4.0, "Thúy Vi Tông stays inside its interior eastern border at %s (%.1f <= %.1f)" % [str(sz), thuy_box.end.x, thuy_bounds.y])
		assert_true(thuy_box.end.x < tung_box.position.x, "Thúy Vi Tông stays cleanly away from Tùng Đào Cung at %s" % str(sz))


func test_mid_zoom_keeps_great_seat_and_home_labelled_around_active_medallions() -> void:
	var v := _view(true)
	var gd := game_data()
	var cfg: Dictionary = gd.file("ui_hud").get("greybox", {}).duplicate(true)
	v._load_symbols(cfg.get("place_symbols", {}))
	# Exact real coordinates of Tùng Đào Cung, Tùng Hạ Thị (player + abode), Tuần Tùng Đường, and Đào Thanh Thành.
	v.set_state([
		{"id": "p_seat", "name": "Tùng Đào Cung", "tile": Vector2i(236, 124), "kind": "great_seat", "rec": {"continent_id": 2}},
		{"id": "p_here", "name": "Tùng Hạ Thị", "tile": Vector2i(230, 118), "kind": "market", "rec": {"continent_id": 46}},
		{"id": "p_minor", "name": "Tuần Tùng Đường", "tile": Vector2i(225, 125), "kind": "minor_seat", "rec": {"continent_id": 376}},
		{"id": "p_city", "name": "Đào Thanh Thành", "tile": Vector2i(245, 131), "kind": "city", "rec": {"continent_id": 33}},
	], Vector2i(230, 118), "p_here", "")
	v.set_bubbles([
		{"kind": "player", "place_id": "p_here", "tile": Vector2i(230, 118), "tooltip": "Player"},
		{"kind": "abode", "place_id": "p_here", "tile": Vector2i(230, 118), "tooltip": "Abode"},
	])
	v.set_region_zoom(true, Vector2(233, 121))
	v.zoom_by(8.5 / v.tile_scale(), v.size * 0.5)
	var labels: Array = v.place_label_layout()
	var by_id: Dictionary = {}
	for item in labels:
		by_id[str(item.id)] = item.box
	assert_true(by_id.has("p_seat"), "Tùng Đào Cung (great_seat) stays visibly labelled at 8.5 px mid zoom")
	assert_true(by_id.has("p_here"), "Tùng Hạ Thị (player home) stays visibly labelled at 8.5 px mid zoom")
	assert_true(by_id.has("p_minor"), "Tuần Tùng Đường (minor_seat) stays visibly labelled at 8.5 px mid zoom")
	# Confirm none of the planned labels overlap any active visible medallion or each other.
	for b in v.visible_bubbles():
		var mb: MapBubble = b
		var br := Rect2(mb.position, mb.size)
		for pid in by_id:
			assert_false((by_id[pid] as Rect2).intersects(br), "place %s nameplate clears active %s medallion" % [pid, mb.kind])
	var ids: Array = by_id.keys()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			assert_false((by_id[ids[i]] as Rect2).intersects(by_id[ids[j]] as Rect2), "nameplates %s and %s do not overlap" % [ids[i], ids[j]])


func test_far_zoom_realm_labels_clear_active_player_and_abode_medallions() -> void:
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
	var heading_path: String = str(gd.file("ui_hud").get("theme", {}).get("fonts", {}).get("heading", ""))
	var heading_font: Font = load(heading_path) as Font if heading_path != "" and ResourceLoader.exists(heading_path) else null
	# Both 1920x1080 far fit (full rail) and 1280x720 far fit (compact rail) with active player & abode medallions at Tùng Hạ Thị.
	for case_cfg in [[Vector2(1920, 1080), 16.0, 90.0, 244.0, 64.0], [Vector2(1280, 720), 16.0, 90.0, 80.0, 64.0]]:
		var sz: Vector2 = case_cfg[0]
		var v := _view(true)
		v.size = sz
		v.set_safe_margins(float(case_cfg[1]), float(case_cfg[2]), float(case_cfg[3]), float(case_cfg[4]))
		v.set_regions(regions, heading_font)
		v.set_state([
			{"id": "p_here", "name": "Tùng Hạ Thị", "tile": Vector2i(230, 118), "kind": "market", "rec": {"continent_id": 46}},
			{"id": "p_seat", "name": "Tùng Đào Cung", "tile": Vector2i(236, 124), "kind": "great_seat", "rec": {"continent_id": 2}},
		], Vector2i(230, 118), "p_here", "")
		v.set_bubbles([
			{"kind": "player", "place_id": "p_here", "tile": Vector2i(230, 118), "tooltip": "Player"},
			{"kind": "abode", "place_id": "p_here", "tile": Vector2i(230, 118), "tooltip": "Abode"},
		])
		v.zoom_fit()
		var medallions: Array = v.visible_bubbles()
		assert_eq(medallions.size(), 2, "player and abode medallions are active at %s far zoom" % str(sz))
		var planned: Array = v.realm_name_layout(heading_font)
		assert_eq(planned.size(), 7, "all 7/7 Great Sect realm names remain planned with active medallions at %s" % str(sz))
		var by_key: Dictionary = {}
		for item in planned:
			by_key[str(item.key)] = item
		assert_true(by_key.has("tung_dao"), "TÙNG ĐÀO CUNG is planned at %s" % str(sz))
		var tung_item: Dictionary = by_key["tung_dao"]
		var tung_box: Rect2 = tung_item.box
		for b in medallions:
			var mb: MapBubble = b
			var mr := Rect2(mb.position, mb.size)
			assert_false(tung_box.intersects(mr), "TÙNG ĐÀO CUNG realm label rect %s clears %s medallion %s at %s" % [str(tung_box), mb.kind, str(mr), str(sz)])
		for item in planned:
			var rbox: Rect2 = item.box
			for b in medallions:
				var mb: MapBubble = b
				var mr := Rect2(mb.position, mb.size)
				assert_false(rbox.intersects(mr), "realm %s label clears active %s medallion at %s" % [str(item.key), mb.kind, str(sz)])
		# TÙNG ĐÀO CUNG remains inside its own landmass and HUD safe rect, and zero pairwise realm overlaps exist.
		var tung_tile: Vector2 = v.local_to_tile(tung_item.centre)
		var tung_gid: int = v.tile_region_at(int(floor(tung_tile.x)), int(floor(tung_tile.y)))
		assert_eq(str(region_holder.get(tung_gid, "")), "tung_dao", "nudged TÙNG ĐÀO CUNG centre stays on tung_dao landmass at %s" % str(sz))
		assert_true(v._safe_rect().encloses(tung_box.grow(-3.0)), "nudged TÙNG ĐÀO CUNG label stays inside HUD safe rect at %s" % str(sz))
		for i in planned.size():
			for j in range(i + 1, planned.size()):
				assert_false((planned[i].box as Rect2).intersects(planned[j].box as Rect2), "realms %s and %s do not overlap at %s" % [str(planned[i].key), str(planned[j].key), str(sz)])


func test_mid_zoom_neighboring_nameplates_keep_clearance_pad() -> void:
	var v := _view(true)
	v.set_state([
		{"id": "p_a", "name": "Chung Nhũ Quật", "tile": Vector2i(210, 140), "kind": "cave", "rec": {}},
		{"id": "p_b", "name": "Bạch Cao Động", "tile": Vector2i(221, 140), "kind": "cave", "rec": {}},
	], Vector2i(230, 118), "", "")
	v.set_region_zoom(true, Vector2(215, 140))
	v.zoom_by(8.5 / v.tile_scale(), v.size * 0.5)
	var labels: Array = v.place_label_layout()
	assert_eq(labels.size(), 2, "both neighboring mid-zoom landmarks receive nameplates")
	var box_a: Rect2 = labels[0].box
	var box_b: Rect2 = labels[1].box
	assert_false(box_a.grow(4.5).intersects(box_b), "neighboring mid-zoom nameplates keep >= 4.5 px edge clearance (%s vs %s)" % [str(box_a), str(box_b)])


func test_load_symbols_records_px_unconditionally_for_bespoke_only_place_kinds() -> void:
	var v := _view(true)
	v._load_symbols({
		"dir": "res://assets/map/symbols",
		"places_dir": "res://assets/map/symbols/places",
		"grow": 1.3,
		"px": {"great_seat": 64, "bespoke_only_kind": 72},
	})
	assert_near(float(v._symbol_px.get("bespoke_only_kind", 0.0)), 72.0, 0.01,
		"_symbol_px records configured size even when no generic fallback sheet exists")
	assert_eq(v.symbol_side("bespoke_only_kind"), 0.0,
		"symbol_side remains 0 when a kind has no generic fallback sheet")
	# continent_id 2 has an installed bespoke PNG (assets/map/symbols/places/2.png): must use 72.0, never 48.0 default.
	var bespoke_place := {"id": "p_bespoke", "kind": "bespoke_only_kind", "rec": {"continent_id": 2}}
	assert_near(v._place_symbol_side(bespoke_place), 72.0, 0.01,
		"bespoke-only place kind uses configured _symbol_px instead of defaulting to 48.0")
	var missing_place := {"id": "p_missing", "kind": "bespoke_only_kind", "rec": {"continent_id": 999999}}
	assert_eq(v._place_symbol_side(missing_place), 0.0,
		"bespoke-only kind with no per-place file returns 0.0")


func test_place_labels_suppress_hud_zones_and_viewport_edge_overflow() -> void:
	var v := _view(true)
	v.size = Vector2(1280, 720)
	v.set_region_zoom(true, Vector2(200.5, 120.5))
	v.zoom_by(12.0 / v.tile_scale(), v.size * 0.5)
	var places: Array = [
		{"id": "p_center", "name": "Thanh Hà Thành", "tile": Vector2i(200, 120), "kind": "city", "rec": {}},
		{"id": "p_z1", "name": "Bắc Quan Trấn", "tile": Vector2i(200, 91), "kind": "city", "rec": {}},
		{"id": "p_z5", "name": "Nam Môn Thị", "tile": Vector2i(242, 146), "kind": "city", "rec": {}},
		{"id": "p_z3", "name": "Tây Giác Trấn", "tile": Vector2i(150, 146), "kind": "city", "rec": {}},
		{"id": "p_edge", "name": "Hải Biên Phủ", "tile": Vector2i(144, 120), "kind": "city", "rec": {}},
	]
	v.set_state(places, Vector2i(200, 120), "", "")
	var labels: Array = v.place_label_layout()
	var ids: Array = labels.map(func(item): return str(item.id))
	assert_true(ids.has("p_center"), "clear central place receives a nameplate")
	assert_false(ids.has("p_z1"), "place under Z1 top bar (y < 78) has nameplate suppressed")
	assert_false(ids.has("p_z5"), "place under Z5 bottom-right turn panel has nameplate suppressed")
	assert_false(ids.has("p_z3"), "place under Z3 bottom-left portrait has nameplate suppressed")
	assert_false(ids.has("p_edge"), "place outside 8 px viewport margin has nameplate suppressed")
	var vp_safe := Rect2(Vector2(MapView.LABEL_EDGE_MARGIN, MapView.LABEL_EDGE_MARGIN),
		v.size - Vector2(MapView.LABEL_EDGE_MARGIN * 2.0, MapView.LABEL_EDGE_MARGIN * 2.0))
	var exclusions: Array[Rect2] = v._label_exclusion_rects()
	for item in labels:
		var box: Rect2 = item.box
		assert_true(vp_safe.encloses(box), "nameplate %s stays inside 8 px viewport margin" % str(item.id))
		for ex in exclusions:
			assert_false(ex.intersects(box), "nameplate %s clears HUD exclusion %s" % [str(item.id), str(ex)])

	# Injected blocked HUD rect covering the center suppresses the label instead of overlapping HUD chrome.
	var cover := Rect2(440.0, 220.0, 420.0, 280.0)
	v.set_blocked_rects([Rect2(0.0, 0.0, 1280.0, 78.0), cover])
	var blocked_labels: Array = v.place_label_layout()
	assert_false(blocked_labels.any(func(item): return str(item.id) == "p_center"),
		"place trapped inside injected blocked HUD rect has nameplate suppressed")


func test_dev_mode_strengthens_realm_name_halo_and_goods_cb_uses_okabe_ito_palette() -> void:
	var std_pal: Dictionary = MapView.goods_palette(false)
	var cb_pal: Dictionary = MapView.goods_palette(true)
	for k in ["herb", "ore", "beast", "special"]:
		assert_true(std_pal.has(k) and cb_pal.has(k), "goods palette contains %s" % k)
		assert_false((std_pal[k] as Color).is_equal_approx(cb_pal[k] as Color),
			"colourblind goods palette shifts %s colour" % k)
	assert_eq(cb_pal["herb"], Color("#009E73"), "CB herbs uses Okabe-Ito bluish green")
	assert_eq(cb_pal["ore"], Color("#0072B2"), "CB ore uses Okabe-Ito blue")
	assert_eq(cb_pal["beast"], Color("#E69F00"), "CB beasts uses Okabe-Ito orange")
	assert_eq(cb_pal["special"], Color("#CC79A7"), "CB specialties uses Okabe-Ito reddish purple")

	var v := _view(true)
	var base_st: Dictionary = v._realm_name_style(1.0, 20)
	v.set_province_colours({1: Color(0.96, 0.9, 0.72)}, MapView.MODE_DEV)
	assert_eq(v.province_mode(), MapView.MODE_DEV, "Development mode recorded on MapView")
	var dev_st: Dictionary = v._realm_name_style(1.0, 20)
	assert_true(int(dev_st.outline_px) > int(base_st.outline_px) and int(dev_st.outline_px) >= 5,
		"Development mode strengthens realm-name outline thickness (%d > %d)" % [int(dev_st.outline_px), int(base_st.outline_px)])
	assert_true((dev_st.halo as Color).get_luminance() < 0.1 and (dev_st.halo as Color).a >= 0.9,
		"Development mode uses dark high-alpha ink halo outline for pale cream tiles")
	assert_true((dev_st.fill as Color).get_luminance() > 0.75,
		"Development mode uses bright warm bone fill inside the dark ink halo")
	v.set_province_colours({})
	assert_eq(v.province_mode(), MapView.MODE_TERRAIN, "clearing province colours restores terrain mode")


func test_map_view_small_jitter_emits_province_click_and_large_drag_pans_without_click() -> void:
	var v := _view(true)
	assert_true(bool(v.get_meta(TooltipLayer.CLICKABLE_META, false)), "MapView registers itself as TooltipLayer clickable")
	assert_near(MapView.DRAG_THRESHOLD, 10.0, 0.01, "MapView.DRAG_THRESHOLD raised to 10 px")
	assert_false(v._prov_at.is_empty(), "province inner anchors loaded")

	# Pick a land province well inside the continent and zoom into near view so province_at() hits cleanly.
	var target_prov: int = 0
	var target_tile := Vector2.ZERO
	for pid in v._prov_at:
		var pt: Vector2 = v._prov_at[pid]
		if pt.x > 60.0 and pt.x < 480.0 and pt.y > 60.0 and pt.y < 300.0:
			target_prov = int(pid)
			target_tile = pt
			break
	assert_true(target_prov > 0, "found interior land province %d" % target_prov)
	v.set_region_zoom(true, target_tile)
	v.zoom_by(14.0 / v.tile_scale(), v.size * 0.5)
	var click_pos: Vector2 = v.tile_to_local(Vector2i(int(target_tile.x), int(target_tile.y)))
	assert_eq(v.province_at(click_pos), target_prov, "click anchor resolves to target province %d" % target_prov)

	var clicked_provs: Array[int] = []
	var nav_starts: Array[int] = []
	v.province_clicked.connect(func(pid: int): clicked_provs.append(pid))
	v.navigation_started.connect(func(): nav_starts.append(1))

	# 1. Small 7 px hand jitter (< DRAG_THRESHOLD 10 px) during left-click still emits province_clicked and does not pan.
	var center_before: Vector2 = v._center
	var dn1 := InputEventMouseButton.new()
	dn1.button_index = MOUSE_BUTTON_LEFT
	dn1.pressed = true
	dn1.position = click_pos
	v._gui_input(dn1)
	var jitter := InputEventMouseMotion.new()
	jitter.position = click_pos + Vector2(7.0, 0.0)
	jitter.button_mask = MOUSE_BUTTON_MASK_LEFT
	v._gui_input(jitter)
	var up1 := InputEventMouseButton.new()
	up1.button_index = MOUSE_BUTTON_LEFT
	up1.pressed = false
	up1.position = click_pos + Vector2(7.0, 0.0)
	v._gui_input(up1)

	assert_eq(clicked_provs, [target_prov], "7 px jitter click still emits province_clicked")
	assert_true(v._center.is_equal_approx(center_before), "7 px jitter does not pan the map")
	assert_eq(nav_starts.size(), 0, "7 px jitter does not emit navigation_started")

	# 2. Real drag (24 px > DRAG_THRESHOLD 10 px) pans the map and does NOT emit province_clicked.
	var dn2 := InputEventMouseButton.new()
	dn2.button_index = MOUSE_BUTTON_LEFT
	dn2.pressed = true
	dn2.position = click_pos
	v._gui_input(dn2)
	var drag := InputEventMouseMotion.new()
	drag.position = click_pos + Vector2(24.0, 0.0)
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	v._gui_input(drag)
	var up2 := InputEventMouseButton.new()
	up2.button_index = MOUSE_BUTTON_LEFT
	up2.pressed = false
	up2.position = click_pos + Vector2(24.0, 0.0)
	v._gui_input(up2)

	assert_eq(clicked_provs, [target_prov], "24 px drag does NOT emit province_clicked")
	assert_false(v._center.is_equal_approx(center_before), "24 px drag pans the map center")
	assert_eq(nav_starts.size(), 1, "24 px drag emits navigation_started once")


func test_map_view_with_tooltip_layer_opens_two_provinces_on_first_click_each() -> void:
	var svp: SubViewport = auto_free(SubViewport.new())
	svp.size = Vector2i(1280, 720)
	svp.handle_input_locally = true
	svp.gui_disable_input = false
	add_child(svp)
	svp.notification(Viewport.NOTIFICATION_VP_MOUSE_ENTER)

	var gd := game_data()
	var cfg: Dictionary = gd.file("ui_hud").get("greybox", {}).duplicate(true)
	cfg["far_layer"] = ""
	cfg["near_layer"] = ""
	cfg["place_sprites"] = ""
	cfg["near_hi"] = ""
	cfg["terrain_shader"] = {}
	var v := MapView.new()
	v.size = Vector2(1280, 720)
	v.setup(ContinentGrid.from_continent(gd), cfg, 4.0)
	v.set_accessibility(true, false)
	svp.add_child(v)

	var layer := TooltipLayer.new()
	layer.chain.configure({
		"tooltip_delay": 0.3,
		"tooltip_lock_delay": 1.0,
		"tooltip_close_grace": 0.3,
		"tooltip_lock": ["timer", "middle", "click"],
	})
	svp.add_child(layer)

	# Zoom near the middle of the continent and pick two distinct visible named provinces on screen.
	var anchor_tile := Vector2(240, 160)
	for pid in v._prov_at:
		var pt: Vector2 = v._prov_at[pid]
		if str(v._prov_name_by_id.get(int(pid), "")) != "" and pt.x > 140.0 and pt.x < 400.0 and pt.y > 100.0 and pt.y < 260.0:
			anchor_tile = pt
			break
	v.set_region_zoom(true, anchor_tile)
	v.zoom_by(12.0 / v.tile_scale(), v.size * 0.5)
	await get_tree().process_frame

	var prov_a: int = 0
	var pos_a := Vector2.ZERO
	var prov_b: int = 0
	var pos_b := Vector2.ZERO
	var safe_rect := Rect2(Vector2(80, 80), v.size - Vector2(160, 160))
	for pid in v._prov_at:
		var id_i: int = int(pid)
		if str(v._prov_name_by_id.get(id_i, "")) == "":
			continue
		var pt: Vector2 = v._prov_at[pid]
		var lp: Vector2 = v.tile_to_local(Vector2i(int(pt.x), int(pt.y)))
		if not safe_rect.has_point(lp) or v.province_at(lp) != id_i:
			continue
		if prov_a == 0:
			prov_a = id_i
			pos_a = lp
		elif id_i != prov_a and lp.distance_to(pos_a) > 40.0:
			prov_b = id_i
			pos_b = lp
			break
	assert_true(prov_a > 0 and prov_b > 0, "found two distinct visible named provinces (%d, %d)" % [prov_a, prov_b])

	var clicked: Array[int] = []
	v.province_clicked.connect(func(pid: int): clicked.append(pid))

	# Hover province A until its hover tooltip opens, then left-click province A.
	var mm_a := InputEventMouseMotion.new()
	mm_a.position = pos_a
	mm_a.global_position = pos_a
	svp.push_input(mm_a)
	await get_tree().process_frame
	layer._process(0.35)
	assert_true(layer.is_open() and not layer.chain.is_locked(), "province A hover tooltip opens unlocked")

	var dn_a := InputEventMouseButton.new()
	dn_a.button_index = MOUSE_BUTTON_LEFT
	dn_a.pressed = true
	dn_a.position = pos_a
	dn_a.global_position = pos_a
	svp.push_input(dn_a)
	var up_a := InputEventMouseButton.new()
	up_a.button_index = MOUSE_BUTTON_LEFT
	up_a.pressed = false
	up_a.position = pos_a
	up_a.global_position = pos_a
	svp.push_input(up_a)
	await get_tree().process_frame

	assert_eq(clicked, [prov_a], "province A opens on first click with hover tooltip open")
	assert_false(layer.is_open(), "province A click closes unlocked tooltip without locking it")

	# Hover province B until its hover tooltip opens, then left-click province B once.
	var mm_b := InputEventMouseMotion.new()
	mm_b.position = pos_b
	mm_b.global_position = pos_b
	svp.push_input(mm_b)
	await get_tree().process_frame
	layer._process(0.35)
	assert_true(layer.is_open() and not layer.chain.is_locked(), "province B hover tooltip opens unlocked")

	var dn_b := InputEventMouseButton.new()
	dn_b.button_index = MOUSE_BUTTON_LEFT
	dn_b.pressed = true
	dn_b.position = pos_b
	dn_b.global_position = pos_b
	svp.push_input(dn_b)
	var up_b := InputEventMouseButton.new()
	up_b.button_index = MOUSE_BUTTON_LEFT
	up_b.pressed = false
	up_b.position = pos_b
	up_b.global_position = pos_b
	svp.push_input(up_b)
	await get_tree().process_frame

	assert_eq(clicked, [prov_a, prov_b], "province B opens on the very first click (no swallowed click)")
	assert_false(layer.is_open(), "province B tooltip closed cleanly after click")
