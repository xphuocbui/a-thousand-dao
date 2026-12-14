extends DaoTestSuite
## MapView's zoom and political map (design/ux/hud.md, Map zoom and the political map): the momentum zoom, gliding
## jumps, the transition band's weights, reduced motion, and the political bake. The view is driven frame by frame
## through _process with a fixed 1/60 s step, so no timing depends on the machine.

const DT := 1.0 / 60.0

static var _proto_snap: Dictionary = {}


static func _ensure_proto_snap() -> Dictionary:
	if not _proto_snap.is_empty():
		return _proto_snap
	var gd: GameData = TestFixtures.game_data()
	var cfg: Dictionary = gd.file("ui_hud").get("greybox", {}).duplicate(true)
	cfg["far_layer"] = ""   # the zoom and political rules do not need the painted layers
	cfg["near_layer"] = ""
	cfg["place_sprites"] = ""
	cfg["near_hi"] = ""
	cfg["terrain_shader"] = {}   # the zoom and political rules do not need the terrain shader either
	cfg["alive"] = {}
	var grid: ContinentGrid = ContinentGrid.from_continent(gd)
	var proto := MapView.new()
	proto.size = Vector2(1920, 1080)
	proto.setup(grid, cfg, 4.0)
	_proto_snap = {
		"grid": grid,
		"place_radius": proto._place_radius,
		"region_factor": proto._region_factor,
		"zcfg": proto._zcfg,
		"rank_scale": proto._rank_scale,
		"rank_alpha": proto._rank_alpha,
		"grid_size": proto._grid_size,
		"regn": proto._regn,
		"texture": proto._texture,
		"place_art_on_map": proto._place_art_on_map,
		"symbols": proto._symbols,
		"symbol_px": proto._symbol_px,
		"symbol_grow": proto._symbol_grow,
		"places_dir": proto._places_dir,
		"prov_lines": proto._prov_lines,
		"prov_region": proto._prov_region,
		"prov_names": proto._prov_names,
		"prov_name_by_id": proto._prov_name_by_id,
		"prov_kind_by_id": proto._prov_kind_by_id,
		"prov_at": proto._prov_at,
		"prov_ids": proto._prov_ids,
		"prov_bounds": proto._prov_bounds,
		"backdrop_far": proto._backdrop_far,
		"backdrop_near": proto._backdrop_near,
	}
	proto.free()
	return _proto_snap


func _view(reduced: bool = false, vp_size: Vector2 = Vector2(1920, 1080), register_auto_free: bool = true) -> MapView:
	var snap: Dictionary = _ensure_proto_snap()
	var v := MapView.new()
	v.size = vp_size
	v._place_radius = float(snap["place_radius"])
	v._region_factor = float(snap["region_factor"])
	v._zcfg = snap["zcfg"] as Dictionary
	v._rank_scale = snap["rank_scale"] as Array
	v._rank_alpha = snap["rank_alpha"] as Array
	v._grid = snap["grid"] as ContinentGrid
	v._grid_size = snap["grid_size"] as Vector2i
	v._center = Vector2(v._grid_size) * 0.5
	v._regn = snap["regn"] as PackedInt32Array
	v._texture = snap["texture"] as ImageTexture
	v._place_art_on_map = bool(snap["place_art_on_map"])
	v._symbols = (snap["symbols"] as Dictionary).duplicate()
	v._symbol_px = (snap["symbol_px"] as Dictionary).duplicate()
	v._symbol_grow = float(snap["symbol_grow"])
	v._places_dir = str(snap["places_dir"])
	v._prov_lines = snap["prov_lines"] as Array
	v._prov_region = snap["prov_region"] as Dictionary
	v._prov_names = snap["prov_names"] as Array
	v._prov_name_by_id = snap["prov_name_by_id"] as Dictionary
	v._prov_kind_by_id = snap["prov_kind_by_id"] as Dictionary
	v._prov_at = snap["prov_at"] as Dictionary
	v._provinces_data_ver = 1
	v._prov_ids = snap["prov_ids"] as PackedByteArray
	v._prov_bounds = snap["prov_bounds"] as Dictionary
	v._backdrop_far = snap["backdrop_far"] as Color
	v._backdrop_near = snap["backdrop_near"] as Color
	v.mouse_filter = Control.MOUSE_FILTER_STOP
	v._px = 0.0
	v._places_ver = 1
	v._bubbles_ver = 1
	v._gp_ver = 1
	v._relayout()
	v.set_accessibility(reduced, false)
	if register_auto_free:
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

	var v := _view(true, Vector2(1280, 720), false)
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


func test_pan_keeps_place_labels_rigid_and_never_dodges_hud_edges() -> void:
	var gd := game_data()
	var cfg: Dictionary = gd.file("ui_hud").get("greybox", {}).duplicate(true)
	var v := _view(true)
	v.size = Vector2(1280, 720)
	v._load_symbols(cfg.get("place_symbols", {}))
	var places: Array = [
		{"id": "p_seat", "name": "Tùng Đào Cung", "tile": Vector2i(236, 124), "kind": "great_seat", "rec": {"continent_id": 2}},
		{"id": "p_here", "name": "Tùng Hạ Thị", "tile": Vector2i(230, 118), "kind": "market", "rec": {"continent_id": 46}},
		{"id": "p_minor", "name": "Tuần Tùng Đường", "tile": Vector2i(225, 125), "kind": "minor_seat", "rec": {"continent_id": 376}},
		{"id": "p_city", "name": "Đào Thanh Thành", "tile": Vector2i(245, 131), "kind": "city", "rec": {"continent_id": 33}},
		{"id": "p_north", "name": "Bắc Lĩnh Trấn", "tile": Vector2i(233, 101), "kind": "town", "rec": {}},
		{"id": "p_east", "name": "Đông Hải Thành", "tile": Vector2i(274, 121), "kind": "city", "rec": {}},
	]
	v.set_state(places, Vector2i(230, 118), "p_here", "")
	v.set_bubbles([
		{"kind": "player", "place_id": "p_here", "tile": Vector2i(230, 118), "tooltip": "Player"},
		{"kind": "abode", "place_id": "p_here", "tile": Vector2i(230, 118), "tooltip": "Abode"},
		{"kind": "market", "place_id": "p_here", "tile": Vector2i(230, 118), "tooltip": "Market"},
	])
	v.set_region_zoom(true, Vector2(236.0, 121.0))
	v.zoom_by(11.0 / v.tile_scale(), v.size * 0.5)

	var tile_by_id: Dictionary = {}
	for p in places:
		tile_by_id[str(p.id)] = p.tile

	var base_labels: Array = v.place_label_layout()
	var rb0: int = v.place_label_layout_rebuild_count()
	assert_true(base_labels.size() >= 5, "expected at least 5 visible place labels at sc=11.0 (got %d)" % base_labels.size())
	var base_offs: Dictionary = {}
	var base_slots: Dictionary = {}
	for item in base_labels:
		var pid: String = str(item.id)
		var anchor: Vector2 = v.tile_to_local(tile_by_id[pid] as Vector2i)
		base_offs[pid] = (item.box as Rect2).position - anchor
		base_slots[pid] = int(item.slot_idx)
	var base_bubble_offs: Dictionary = {}
	for b in v._layer.get_children():
		var mb: MapBubble = b as MapBubble
		if mb != null:
			base_bubble_offs["%s|%s" % [mb.place_id, mb.kind]] = mb.cluster_offset

	# Pan in several directions, including pushing p_north under the Z1 top bar and p_east into the right rail.
	var saw_north_suppressed: bool = false
	var saw_east_suppressed: bool = false
	for pan_delta in [
		Vector2(0.0, 10.0),    # pushes p_north up toward/under Z1 top bar
		Vector2(0.0, 6.0),     # pushes p_north further under Z1 top bar
		Vector2(-12.0, -16.0), # pushes p_east toward/into right rail
		Vector2(-10.0, 0.0),   # pushes p_east further into right rail
		Vector2(28.0, 4.0),    # pans back across the opposite side
	]:
		v._center += pan_delta
		v._clamp_center()
		v._relayout()
		var now_labels: Array = v.place_label_layout()
		assert_eq(v.place_label_layout_rebuild_count(), rb0,
			"pan by %s triggers 0 place-label layout rebuilds" % str(pan_delta))
		var visible_ids: Dictionary = {}
		for item in now_labels:
			var pid: String = str(item.id)
			visible_ids[pid] = true
			if base_offs.has(pid):
				var anchor: Vector2 = v.tile_to_local(tile_by_id[pid] as Vector2i)
				var off_now: Vector2 = (item.box as Rect2).position - anchor
				var off_prev: Vector2 = base_offs[pid]
				assert_true(absf(off_now.x - off_prev.x) <= 1.0 and absf(off_now.y - off_prev.y) <= 1.0,
					"label %s stays rigidly locked to its anchor on pan (delta=%s, prev=%s, now=%s)" % [pid, str(pan_delta), str(off_prev), str(off_now)])
				assert_eq(int(item.slot_idx), int(base_slots[pid]),
					"label %s never flips slot to dodge HUD/viewport edges on pan" % pid)
		if not visible_ids.has("p_north"):
			saw_north_suppressed = true
		if not visible_ids.has("p_east"):
			saw_east_suppressed = true
		for b in v._layer.get_children():
			var mb: MapBubble = b as MapBubble
			if mb != null:
				var bk: String = "%s|%s" % [mb.place_id, mb.kind]
				assert_true(mb.cluster_offset.is_equal_approx(base_bubble_offs[bk] as Vector2),
					"bubble %s cluster_offset stays invariant on pan %s" % [bk, str(pan_delta)])
	assert_true(saw_north_suppressed, "p_north was cleanly suppressed when panned into Z1 top bar")
	assert_true(saw_east_suppressed, "p_east was cleanly suppressed when panned into right rail")


func test_pan_keeps_realm_and_province_names_world_locked_with_zero_rebuilds() -> void:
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

	var v := _view(true)
	v.size = Vector2(1280, 720)
	v.set_safe_margins(16.0, 90.0, 80.0, 64.0)
	v.set_regions(regions, heading_font)
	v.set_state([
		{"id": "p_here", "name": "Tùng Hạ Thị", "tile": Vector2i(230, 118), "kind": "market", "rec": {"continent_id": 46}},
	], Vector2i(230, 118), "p_here", "")
	v.set_bubbles([
		{"kind": "player", "place_id": "p_here", "tile": Vector2i(230, 118), "tooltip": "Player"},
		{"kind": "abode", "place_id": "p_here", "tile": Vector2i(230, 118), "tooltip": "Abode"},
	])

	# 1. Far zoom (sc = 5.0, unclamped panning): realm names stay world-locked with 0 rebuilds.
	v.zoom_fit()
	v.zoom_by(5.0 / v.tile_scale(), v.size * 0.5)
	var base_realms: Array = v.realm_name_layout(heading_font)
	var rb0: int = v.name_layout_rebuild_count()
	assert_eq(base_realms.size(), 7, "all 7 Great Sect realm names planned at sc=5.0")
	var realm_snap: Dictionary = {}
	for item in base_realms:
		realm_snap[str(item.key)] = {
			"font_size": int(item.font_size),
			"lines": item.lines,
			"tile": v.local_to_tile(item.centre as Vector2),
		}
	for delta in [Vector2(45.0, 22.0), Vector2(-70.0, 25.0), Vector2(30.0, -35.0)]:
		var c_before: Vector2 = v._center
		v._center += delta
		v._clamp_center()
		v._relayout()
		assert_false(v._center.is_equal_approx(c_before), "far-zoom pan %s actually moved camera" % str(delta))
		var cur_realms: Array = v.realm_name_layout(heading_font)
		assert_eq(v.name_layout_rebuild_count(), rb0, "far-zoom pan %s triggers 0 realm layout rebuilds" % str(delta))
		assert_eq(cur_realms.size(), 7, "all 7 realm names remain planned after pan")
		for item in cur_realms:
			var k: String = str(item.key)
			var snap: Dictionary = realm_snap[k]
			assert_eq(int(item.font_size), int(snap.font_size), "realm %s font size unchanged on pan" % k)
			assert_eq(item.lines, snap.lines, "realm %s line wrapping unchanged on pan" % k)
			var tile_now: Vector2 = v.local_to_tile(item.centre as Vector2)
			assert_true(tile_now.distance_to(snap.tile as Vector2) < 0.01,
				"realm %s world anchor stays invariant on pan (drift=%.4f tiles)" % [k, tile_now.distance_to(snap.tile as Vector2)])

	# 2. Near zoom (sc = 12.0): province names stay world-locked with 0 rebuilds on pan.
	v.set_borders(true)
	v.set_region_zoom(true, Vector2(240.0, 140.0))
	v.zoom_by(12.0 / v.tile_scale(), v.size * 0.5)
	var base_provs: Array = v.province_name_layout(heading_font)
	var prb0: int = v.province_name_layout_rebuild_count()
	assert_true(base_provs.size() >= 3, "near zoom exposes visible province watermarks (got %d)" % base_provs.size())
	var prov_tiles: Dictionary = {}
	for item in base_provs:
		prov_tiles[str(item.label)] = v.local_to_tile(item.centre as Vector2)
	for delta in [Vector2(14.0, 9.0), Vector2(-12.0, 7.0), Vector2(6.0, -10.0)]:
		v._center += delta
		v._clamp_center()
		v._relayout()
		var cur_provs: Array = v.province_name_layout(heading_font)
		assert_eq(v.province_name_layout_rebuild_count(), prb0,
			"near-zoom pan %s triggers 0 province-name layout rebuilds" % str(delta))
		for item in cur_provs:
			var lbl: String = str(item.label)
			if prov_tiles.has(lbl):
				var tile_now: Vector2 = v.local_to_tile(item.centre as Vector2)
				assert_true(tile_now.distance_to(prov_tiles[lbl] as Vector2) < 0.01,
					"province %s world anchor stays invariant on pan (drift=%.4f)" % [lbl, tile_now.distance_to(prov_tiles[lbl] as Vector2)])


func test_zoom_slot_hysteresis_prevents_label_oscillation() -> void:
	var gd := game_data()
	var cfg: Dictionary = gd.file("ui_hud").get("greybox", {}).duplicate(true)
	var v := _view(true)
	v.size = Vector2(1920, 1080)
	v._load_symbols(cfg.get("place_symbols", {}))
	v.set_state([
		{"id": "p_seat", "name": "Tùng Đào Cung", "tile": Vector2i(236, 124), "kind": "great_seat", "rec": {"continent_id": 2}},
		{"id": "p_here", "name": "Tùng Hạ Thị", "tile": Vector2i(230, 118), "kind": "market", "rec": {"continent_id": 46}},
		{"id": "p_minor", "name": "Tuần Tùng Đường", "tile": Vector2i(225, 125), "kind": "minor_seat", "rec": {"continent_id": 376}},
		{"id": "p_city", "name": "Đào Thanh Thành", "tile": Vector2i(245, 131), "kind": "city", "rec": {"continent_id": 33}},
		{"id": "p_c1", "name": "Chung Nhũ Quật", "tile": Vector2i(232, 130), "kind": "cave", "rec": {}},
		{"id": "p_c2", "name": "Bạch Cao Động", "tile": Vector2i(241, 120), "kind": "cave", "rec": {}},
	], Vector2i(230, 118), "p_here", "")
	v.set_bubbles([
		{"kind": "player", "place_id": "p_here", "tile": Vector2i(230, 118), "tooltip": "Player"},
		{"kind": "abode", "place_id": "p_here", "tile": Vector2i(230, 118), "tooltip": "Abode"},
	])
	v.set_region_zoom(true, Vector2(234.0, 124.0))
	var transitions: Dictionary = {}  # pid -> Array[int] of distinct consecutive slot indices
	var sc: float = 8.5
	while sc <= 16.01:
		v.zoom_by(sc / v.tile_scale(), v.size * 0.5)
		var labels: Array = v.place_label_layout()
		for item in labels:
			var pid: String = str(item.id)
			var si: int = int(item.slot_idx)
			if not transitions.has(pid):
				transitions[pid] = [si]
			else:
				var hist: Array = transitions[pid]
				if int(hist[-1]) != si:
					hist.append(si)
		sc += 0.35
	assert_true(transitions.size() >= 5, "tracked slot history across smooth zoom sweep for crowded cluster")
	for pid in transitions:
		var hist: Array = transitions[pid]
		var seen: Dictionary = {}
		for si in hist:
			assert_false(seen.has(si),
				"place %s oscillated back to slot %d during smooth zoom sweep (history=%s)" % [pid, int(si), str(hist)])
			seen[si] = true


func test_hover_does_not_shift_neighbor_place_or_province_labels() -> void:
	var gd := game_data()
	var svp: SubViewport = auto_free(SubViewport.new())
	svp.size = Vector2i(1280, 720)
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(svp)

	var v := _view(true, Vector2(1280, 720), false)
	svp.add_child(v)

	var heading_path: String = str(gd.file("ui_hud").get("theme", {}).get("fonts", {}).get("heading", ""))
	var heading_font: Font = load(heading_path) as Font if heading_path != "" and ResourceLoader.exists(heading_path) else null
	v._region_font = heading_font
	v.set_all_names(false)
	v.set_borders(true)
	v.set_state([
		{"id": "p_seat", "name": "Tùng Đào Cung", "tile": Vector2i(236, 124), "kind": "great_seat", "rec": {"continent_id": 2}},
		{"id": "p_city", "name": "Đào Thanh Thành", "tile": Vector2i(245, 131), "kind": "city", "rec": {"continent_id": 33}},
		{"id": "p_market", "name": "Tùng Hạ Thị", "tile": Vector2i(230, 118), "kind": "market", "rec": {"continent_id": 46}},
		{"id": "p_village", "name": "Thanh Khê Thôn", "tile": Vector2i(234, 122), "kind": "village", "rec": {}},
	], Vector2i(230, 118), "p_market", "")
	v.set_region_zoom(true, Vector2(236.0, 124.0))
	v.zoom_by(12.0 / v.tile_scale(), v.size * 0.5)
	v.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame

	var before_labels: Array = v.place_label_layout()
	var before_boxes: Dictionary = {}
	for item in before_labels:
		before_boxes[str(item.id)] = item.box
	assert_false(before_boxes.has("p_village"), "unhovered village has no nameplate when all_names is off")
	assert_true(before_boxes.has("p_seat") and before_boxes.has("p_city") and before_boxes.has("p_market"),
		"neighboring settlements have planned nameplates before hover")
	var place_rb0: int = v.place_label_layout_rebuild_count()
	var prov_rb0: int = v.province_name_layout_rebuild_count()
	assert_true(prov_rb0 > 0, "province name layout rendered at near zoom")

	# Hover the neighboring village directly beside p_seat and redraw.
	v._hover_id = "p_village"
	v.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame

	var after_labels: Array = v.place_label_layout()
	var after_boxes: Dictionary = {}
	for item in after_labels:
		after_boxes[str(item.id)] = item.box
	assert_eq(v.place_label_layout_rebuild_count(), place_rb0,
		"hovering a neighboring village triggers 0 place-label layout rebuilds")
	assert_eq(v.province_name_layout_rebuild_count(), prov_rb0,
		"hovering a neighboring village triggers 0 province-name layout rebuilds")
	assert_true(after_boxes.has("p_village"), "hovered village receives an isolated overlay nameplate")
	for pid in before_boxes:
		assert_true(after_boxes.has(pid), "existing label %s stays visible on neighbor hover" % pid)
		assert_true((after_boxes[pid] as Rect2).is_equal_approx(before_boxes[pid] as Rect2),
			"existing label %s box is completely unchanged on neighbor hover (%s vs %s)" % [pid, str(after_boxes[pid]), str(before_boxes[pid])])

	# Clearing hover also triggers zero layout rebuilds.
	v._hover_id = ""
	v.queue_redraw()
	await get_tree().process_frame
	assert_eq(v.place_label_layout_rebuild_count(), place_rb0, "clearing hover triggers 0 place-label rebuilds")
	assert_eq(v.province_name_layout_rebuild_count(), prov_rb0, "clearing hover triggers 0 province-name rebuilds")


func test_mine_has_no_map_silhouette_symbol_and_no_default_nameplate() -> void:
	var gd := game_data()
	var cfg: Dictionary = gd.file("ui_hud").get("greybox", {}).duplicate(true)
	var v := _view(true)
	v.size = Vector2(1920, 1080)
	v._load_symbols(cfg.get("place_symbols", {}))

	var mine := {"id": "p_mine", "name": "Huyền Thiết Quặng", "tile": Vector2i(236, 124), "kind": "mine", "rec": {}}
	var city := {"id": "p_city", "name": "Đào Thanh Thành", "tile": Vector2i(250, 130), "kind": "city", "rec": {}}

	assert_eq(v.symbol_side("mine"), 0.0, "mine kind has no map silhouette symbol configured")
	assert_eq(v._place_symbol(mine), null, "mine resolves to null silhouette texture")

	v.set_all_names(false)
	v.set_state([mine, city], Vector2i(250, 130), "p_city", "")
	v.set_region_zoom(true, Vector2(240.0, 126.0))
	v.zoom_by(12.0 / v.tile_scale(), v.size * 0.5)

	var ids_default: Array = v.place_label_layout().map(func(item): return str(item.id))
	assert_false(ids_default.has("p_mine"), "mine gets no default nameplate at sc=12.0 when Names toggle is off")
	assert_true(ids_default.has("p_city"), "city keeps its default nameplate")

	# Turning Names toggle ON reveals the mine's nameplate.
	v.set_all_names(true)
	var ids_all: Array = v.place_label_layout().map(func(item): return str(item.id))
	assert_true(ids_all.has("p_mine"), "mine receives nameplate when Names toggle is on")

	# With Names toggle OFF, being active destination or player's current place still gives the mine a nameplate.
	v.set_all_names(false)
	v.set_state([mine, city], Vector2i(250, 130), "p_city", "p_mine")
	var ids_dest: Array = v.place_label_layout().map(func(item): return str(item.id))
	assert_true(ids_dest.has("p_mine"), "mine receives nameplate when it is the active travel destination")

	v.set_state([mine, city], Vector2i(236, 124), "p_mine", "")
	var ids_here: Array = v.place_label_layout().map(func(item): return str(item.id))
	assert_true(ids_here.has("p_mine"), "mine receives nameplate when it is the player's current place")


func test_travel_route_active_when_destination_differs_from_player() -> void:
	var gd := game_data()
	var svp: SubViewport = auto_free(SubViewport.new())
	svp.size = Vector2i(1280, 720)
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(svp)

	var v := _view(true, Vector2(1280, 720), false)
	svp.add_child(v)

	var places: Array = [
		{"id": "p_here", "name": "Tùng Hạ Thị", "tile": Vector2i(230, 118), "kind": "market", "rec": {}},
		{"id": "p_dest", "name": "Đào Thanh Thành", "tile": Vector2i(260, 140), "kind": "city", "rec": {}},
	]

	v.set_state(places, Vector2i(230, 118), "p_here", "")
	assert_false(v.has_active_travel_route(), "no travel route when destination_id is empty")

	v.set_state(places, Vector2i(230, 118), "p_here", "p_here")
	assert_false(v.has_active_travel_route(), "no travel route when destination equals player_place")

	v.set_state(places, Vector2i(230, 118), "p_here", "p_dest")
	assert_true(v.has_active_travel_route(), "travel route active when destination points to a distinct known place")

	v.set_region_zoom(true, Vector2(245.0, 129.0))
	v.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(v.draw_usec >= 0, "_draw_map() with active travel route renders cleanly in SubViewport")


func test_double_click_glides_zoom_to_region_view_without_click_signal() -> void:
	var v := _view(true)
	var places: Array = [
		{"id": "p_city", "name": "Đào Thanh Thành", "tile": Vector2i(270, 180), "kind": "city", "rec": {}},
	]
	v.set_state(places, Vector2i(270, 180), "p_city", "")
	v.zoom_fit()
	var fit_px: float = v.tile_scale()
	var reg_px: float = float(v._zcfg.get("region_zoom_px", 12.0))
	assert_true(fit_px < reg_px * 0.95, "starts at continent fit below region_zoom_px")

	var click_pos: Vector2 = v.tile_to_local(Vector2i(270, 180))
	var place_clicks: Array[String] = []
	var prov_clicks: Array[int] = []
	var nav_starts: Array[int] = []
	v.place_clicked.connect(func(pid: String): place_clicks.append(pid))
	v.province_clicked.connect(func(pid: int): prov_clicks.append(pid))
	v.navigation_started.connect(func(): nav_starts.append(1))

	var dbl_dn := InputEventMouseButton.new()
	dbl_dn.button_index = MOUSE_BUTTON_LEFT
	dbl_dn.pressed = true
	dbl_dn.double_click = true
	dbl_dn.position = click_pos
	v._gui_input(dbl_dn)

	var dbl_up := InputEventMouseButton.new()
	dbl_up.button_index = MOUSE_BUTTON_LEFT
	dbl_up.pressed = false
	dbl_up.position = click_pos
	v._gui_input(dbl_up)

	assert_near(v.tile_scale(), reg_px, 0.05, "double-click at continent fit zooms directly to region_zoom_px under reduced motion")
	assert_eq(place_clicks.size(), 0, "double-click release does not fire place_clicked")
	assert_eq(prov_clicks.size(), 0, "double-click release does not fire province_clicked")
	assert_eq(nav_starts.size(), 1, "double-click emits navigation_started once")

	# Second double-click at region zoom zooms deeper (~1.45x) without firing click signals.
	var dbl_dn2 := InputEventMouseButton.new()
	dbl_dn2.button_index = MOUSE_BUTTON_LEFT
	dbl_dn2.pressed = true
	dbl_dn2.double_click = true
	dbl_dn2.position = v.size * 0.5
	v._gui_input(dbl_dn2)

	var dbl_up2 := InputEventMouseButton.new()
	dbl_up2.button_index = MOUSE_BUTTON_LEFT
	dbl_up2.pressed = false
	dbl_up2.position = v.size * 0.5
	v._gui_input(dbl_up2)

	assert_near(v.tile_scale(), minf(v._max_px(), reg_px * 1.45), 0.1, "double-click past region zoom steps in by 1.45x")
	assert_eq(place_clicks.size(), 0, "second double-click release does not fire place_clicked")
	assert_eq(prov_clicks.size(), 0, "second double-click release does not fire province_clicked")


func test_clicking_or_hovering_place_nameplate_hits_place() -> void:
	var gd := game_data()
	var cfg: Dictionary = gd.file("ui_hud").get("greybox", {}).duplicate(true)
	var v := _view(true)
	v.size = Vector2(1920, 1080)
	v._load_symbols(cfg.get("place_symbols", {}))
	var places: Array = [
		{
			"id": "p_city",
			"name": "Khai Dương Thành",
			"tile": Vector2i(245, 131),
			"kind": "city",
			"rec": {
				"continent_id": 33,
				"region_name": "Thiên Tuyền Nguyên",
				"holder_name": "Thiên Xu Tông",
				"qi": {"density": 1.45},
			},
		},
	]
	v.set_state(places, Vector2i(245, 131), "p_city", "")
	v.set_region_zoom(true, Vector2(245.5, 131.5))
	v.zoom_by(12.0 / v.tile_scale(), v.size * 0.5)

	var labels: Array = v.place_label_layout()
	var box := Rect2()
	for item in labels:
		if str(item.id) == "p_city":
			box = item.box as Rect2
			break
	assert_true(box.size.x > 0.0 and box.size.y > 0.0, "p_city has a planned visible nameplate at sc=12.0")

	var hit_pt: Vector2 = box.get_center()
	assert_eq(str(v._place_at(hit_pt).get("id", "")), "p_city", "_place_at hits p_city on its visible nameplate")
	assert_eq(str(v.context_info_at(hit_pt).get("place_id", "")), "p_city", "right-click context_info_at resolves p_city on its nameplate")

	# Hovering the nameplate updates hover state, pointing-hand cursor, and rich tooltip.
	var mm := InputEventMouseMotion.new()
	mm.position = hit_pt
	v._gui_input(mm)
	assert_eq(v._hover_id, "p_city", "hovering nameplate sets _hover_id to p_city")
	assert_eq(v.mouse_default_cursor_shape, Control.CURSOR_POINTING_HAND, "hovering nameplate sets pointing-hand cursor")
	var tip_meta: Variant = v.get_meta(TooltipLayer.META, "")
	assert_true(tip_meta is Dictionary and str((tip_meta as Dictionary).get("title", "")) == "Khai Dương Thành",
		"hovering nameplate assigns rich place tooltip")

	# Left-clicking the nameplate emits place_clicked and does not fall through to province_clicked.
	var place_clicks: Array[String] = []
	var prov_clicks: Array[int] = []
	v.place_clicked.connect(func(pid: String): place_clicks.append(pid))
	v.province_clicked.connect(func(pid: int): prov_clicks.append(pid))

	var dn := InputEventMouseButton.new()
	dn.button_index = MOUSE_BUTTON_LEFT
	dn.pressed = true
	dn.position = hit_pt
	v._gui_input(dn)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = hit_pt
	v._gui_input(up)

	assert_eq(place_clicks, ["p_city"], "left-clicking nameplate emits place_clicked for p_city")
	assert_eq(prov_clicks.size(), 0, "left-clicking nameplate does not fall through to province_clicked")


func test_place_hover_tooltip_includes_kind_region_holder_and_qi() -> void:
	var v := _view(true)
	var p := {
		"id": "p_city",
		"name": "Khai Dương Thành",
		"tile": Vector2i(245, 131),
		"kind": "city",
		"rec": {
			"region_name": "Thiên Tuyền Nguyên",
			"holder_name": "Thiên Xu Tông",
			"qi": {"density": 1.45},
		},
	}
	var tip_v: Variant = v.place_hover_tooltip(p)
	assert_true(tip_v is Dictionary, "place with metadata produces a structured TooltipLayer Dictionary")
	var tip: Dictionary = tip_v as Dictionary
	assert_eq(str(tip.get("title", "")), "Khai Dương Thành", "tooltip title matches place name")
	var fact_str: String = str(tip.get("fact", ""))
	var kind_lbl: String = v._t("ui.province.kind.city")
	assert_true(fact_str.contains(kind_lbl), "tooltip fact includes localized city kind (%s)" % fact_str)
	assert_true(fact_str.contains("Thiên Tuyền Nguyên"), "tooltip fact includes region name (%s)" % fact_str)
	var joined_lines: String = "\n".join(PackedStringArray(Array(tip.get("lines", [])).map(func(x): return str(x))))
	assert_true(joined_lines.contains("Thiên Xu Tông"), "tooltip lines include holder sect (%s)" % joined_lines)
	assert_true(joined_lines.contains("1.45"), "tooltip lines include formatted Qi density 1.45 (%s)" % joined_lines)

	# Bare place without kind or rec metadata falls back gracefully to plain place name String.
	var bare_tip: Variant = v.place_hover_tooltip({"id": "p_bare", "name": "Vô Danh", "kind": "", "rec": {}})
	assert_true(bare_tip is String and str(bare_tip) == "Vô Danh", "bare place falls back to plain String name")

	# Province tooltip falls back to plain String when _region_info is empty, and enriches once regions are loaded.
	var sample_prov: int = 0
	var sample_reg: int = 0
	for pid in v._prov_name_by_id:
		var id_i: int = int(pid)
		var rid: int = int(v._prov_region.get(id_i, 0))
		if str(v._prov_name_by_id[pid]) != "" and rid > 0:
			sample_prov = id_i
			sample_reg = rid
			break
	assert_true(sample_prov > 0 and sample_reg > 0, "found a named province with a valid region id")
	var plain_prov_tip: Variant = v.province_hover_tooltip(sample_prov)
	assert_true(plain_prov_tip is String and str(plain_prov_tip) == str(v._prov_name_by_id[sample_prov]),
		"province tooltip falls back to plain String when _region_info is empty")
	v.set_regions([
		{"name": "Thiên Tuyền Nguyên", "centre": [240, 130], "grid_id": sample_reg, "holder_key": "thien_xu", "holder_name": "Thiên Xu Tông"},
	], null)
	var rich_prov_v: Variant = v.province_hover_tooltip(sample_prov)
	assert_true(rich_prov_v is Dictionary, "province tooltip becomes structured Dictionary when region info is loaded")
	var rich_prov: Dictionary = rich_prov_v as Dictionary
	assert_eq(str(rich_prov.get("title", "")), str(v._prov_name_by_id[sample_prov]), "province tooltip title matches province name")
	assert_eq(str(rich_prov.get("fact", "")), "Thiên Tuyền Nguyên", "province tooltip fact shows region name")
	var prov_lines: String = "\n".join(PackedStringArray(Array(rich_prov.get("lines", [])).map(func(x): return str(x))))
	assert_true(prov_lines.contains("Thiên Xu Tông"), "province tooltip lines include holder sect")

	# Verify TooltipLayer renders both structured dictionaries without error.
	var layer: TooltipLayer = auto_free(TooltipLayer.new())
	add_child(layer)
	layer.chain.open_keyboard("place_test", tip)
	layer._sync()
	assert_true(layer.view(0) != null, "TooltipLayer renders structured place tooltip card cleanly")
	layer.close_all()
	layer.chain.open_keyboard("prov_test", rich_prov)
	layer._sync()
	assert_true(layer.view(0) != null, "TooltipLayer renders structured province tooltip card cleanly")
	layer.close_all()


func test_home_key_centers_camera_on_player_tile() -> void:
	var v := _view(true)
	var player_tile := Vector2i(230, 118)
	v.set_state([
		{"id": "p_here", "name": "Tùng Hạ Thị", "tile": player_tile, "kind": "market", "rec": {}},
	], player_tile, "p_here", "")
	# Pan away from the player and zoom out to continent fit.
	v.set_region_zoom(true, Vector2(380.0, 240.0))
	v.zoom_fit()
	var reg_px: float = float(v._zcfg.get("region_zoom_px", 12.0))
	assert_true(v.tile_scale() < reg_px * 0.9, "starts below region_zoom_px before pressing Home")
	assert_false(v._center.is_equal_approx(Vector2(player_tile) + Vector2(0.5, 0.5)), "camera starts away from player tile")

	var nav_starts: Array[int] = []
	v.navigation_started.connect(func(): nav_starts.append(1))

	var home_ev := InputEventKey.new()
	home_ev.pressed = true
	home_ev.physical_keycode = KEY_HOME
	v._gui_input(home_ev)

	assert_eq(nav_starts.size(), 1, "Home key emits navigation_started")
	assert_true(v._center.is_equal_approx(Vector2(player_tile) + Vector2(0.5, 0.5)),
		"Home key snaps camera center to player tile under reduced motion")
	assert_true(v.tile_scale() >= reg_px - 0.01,
		"Home key zooms to at least region_zoom_px (%.2f >= %.2f)" % [v.tile_scale(), reg_px])


func test_near_zoom_keeps_tung_dao_and_tung_ha_thi_tightly_labelled_with_area_bubbles() -> void:
	var v := _view(true)
	var gd := game_data()
	var cfg: Dictionary = gd.file("ui_hud").get("greybox", {}).duplicate(true)
	v._load_symbols(cfg.get("place_symbols", {}))
	var places: Array = [
		{"id": "p_seat", "name": "Tùng Đào Cung", "tile": Vector2i(236, 124), "kind": "great_seat", "rec": {"continent_id": 2}},
		{"id": "p_here", "name": "Tùng Hạ Thị", "tile": Vector2i(230, 118), "kind": "market", "rec": {"continent_id": 46}},
		{"id": "p_minor", "name": "Tuần Tùng Đường", "tile": Vector2i(225, 125), "kind": "minor_seat", "rec": {"continent_id": 376}},
		{"id": "p_city", "name": "Đào Thanh Thành", "tile": Vector2i(245, 131), "kind": "city", "rec": {"continent_id": 33}},
	]
	v.set_state(places, Vector2i(230, 118), "p_here", "")
	v.set_bubbles([
		{"kind": "player", "place_id": "p_here", "tile": Vector2i(230, 118), "tooltip": "Player"},
		{"kind": "abode", "place_id": "p_here", "tile": Vector2i(230, 118), "tooltip": "Abode"},
		{"kind": "market", "place_id": "p_here", "tile": Vector2i(230, 118), "tooltip": "Market"},
		{"kind": "work", "place_id": "p_here", "tile": Vector2i(230, 118), "tooltip": "Work"},
		{"kind": "people", "place_id": "p_here", "tile": Vector2i(230, 118), "tooltip": "People"},
		{"kind": "sect", "place_id": "p_seat", "tile": Vector2i(236, 124), "tooltip": "Sect"},
		{"kind": "work", "place_id": "p_seat", "tile": Vector2i(236, 124), "tooltip": "Work"},
		{"kind": "people", "place_id": "p_seat", "tile": Vector2i(236, 124), "tooltip": "People"},
	])
	v.set_region_zoom(true, Vector2(233.0, 121.0))
	v.zoom_by(12.0 / v.tile_scale(), v.size * 0.5)
	var bubbles: Array = v.visible_bubbles()
	assert_eq(bubbles.size(), 8, "all 8 player/abode/area bubbles are visible at sc=12.0")
	var labels: Array = v.place_label_layout()
	var by_id: Dictionary = {}
	for item in labels:
		by_id[str(item.id)] = item.box
	assert_true(by_id.has("p_seat"), "Tùng Đào Cung (great_seat) stays visibly labelled at sc=12.0 with area bubbles")
	assert_true(by_id.has("p_here"), "Tùng Hạ Thị (player home) stays visibly labelled at sc=12.0 with area bubbles")
	for b in bubbles:
		var mb: MapBubble = b
		var br := Rect2(mb.position, mb.size)
		for pid in ["p_seat", "p_here"]:
			assert_false((by_id[pid] as Rect2).intersects(br),
				"place %s nameplate clears visible %s medallion at %s" % [pid, mb.kind, mb.place_id])
	for p in places:
		var pid: String = str(p.id)
		if by_id.has(pid):
			var box: Rect2 = by_id[pid]
			var anchor: Vector2 = v.tile_to_local(p.tile as Vector2i)
			var dist: float = box.get_center().distance_to(anchor)
			assert_true(dist <= 90.0,
				"place %s nameplate center stays tightly attached to its place (%.1f <= 90.0 px)" % [pid, dist])
	# Also verify built vs natural landmark typography classification and crisp 0.45 px fade ramp.
	assert_true(MapView._is_built_settlement_kind("great_seat"), "great_seat is a built settlement")
	assert_true(MapView._is_built_settlement_kind("market"), "market is a built settlement")
	assert_true(MapView._is_built_settlement_kind("village"), "village is a built settlement")
	assert_false(MapView._is_built_settlement_kind("forest"), "forest is a natural landmark")
	assert_false(MapView._is_built_settlement_kind("peak"), "peak is a natural landmark")
	assert_false(MapView._is_built_settlement_kind("hot_spring"), "hot_spring is a natural landmark")
	var v2_town := {"id": "p_v2t", "name": "Lâu Thuyền Trấn", "kind": "town", "rec": {"v2_slot": 1}}
	assert_near(v._place_fade_alpha(v2_town, 8.5), 1.0, 0.001, "v2 town revealed at 8.0 px reaches full 1.0 opacity by 8.5 px")


func test_near_zoom_live_seed7_four_place_cluster_keeps_all_four_labelled_and_clear_of_bubbles() -> void:
	var v := _view(true)
	var gd := game_data()
	var cfg: Dictionary = gd.file("ui_hud").get("greybox", {}).duplicate(true)
	v._load_symbols(cfg.get("place_symbols", {}))
	var places: Array = [
		{"id": "p_seat", "name": "Tùng Đào Cung", "tile": Vector2i(236, 124), "kind": "great_seat", "rec": {"continent_id": 2}},
		{"id": "p_here", "name": "Tùng Hạ Thị", "tile": Vector2i(230, 118), "kind": "market", "rec": {"continent_id": 46}},
		{"id": "p_minor", "name": "Tuần Tùng Đường", "tile": Vector2i(225, 125), "kind": "minor_seat", "rec": {"continent_id": 376}},
		{"id": "p_city", "name": "Đào Thanh Thành", "tile": Vector2i(245, 131), "kind": "city", "rec": {"continent_id": 33}},
	]
	v.set_state(places, Vector2i(230, 118), "p_here", "")
	# Exact live seed-7 density: active area bubbles on ALL FOUR nearby places at sc = 12.0.
	v.set_bubbles([
		{"kind": "player", "place_id": "p_here", "tile": Vector2i(230, 118), "tooltip": "Player"},
		{"kind": "abode", "place_id": "p_here", "tile": Vector2i(230, 118), "tooltip": "Abode"},
		{"kind": "market", "place_id": "p_here", "tile": Vector2i(230, 118), "tooltip": "Market"},
		{"kind": "people", "place_id": "p_here", "tile": Vector2i(230, 118), "tooltip": "People"},
		{"kind": "work", "place_id": "p_here", "tile": Vector2i(230, 118), "tooltip": "Work"},
		{"kind": "sect", "place_id": "p_seat", "tile": Vector2i(236, 124), "tooltip": "Sect"},
		{"kind": "people", "place_id": "p_seat", "tile": Vector2i(236, 124), "tooltip": "People"},
		{"kind": "work", "place_id": "p_seat", "tile": Vector2i(236, 124), "tooltip": "Work"},
		{"kind": "sect", "place_id": "p_minor", "tile": Vector2i(225, 125), "tooltip": "Sect"},
		{"kind": "people", "place_id": "p_minor", "tile": Vector2i(225, 125), "tooltip": "People"},
		{"kind": "market", "place_id": "p_city", "tile": Vector2i(245, 131), "tooltip": "Market"},
		{"kind": "people", "place_id": "p_city", "tile": Vector2i(245, 131), "tooltip": "People"},
		{"kind": "work", "place_id": "p_city", "tile": Vector2i(245, 131), "tooltip": "Work"},
	])
	v.set_region_zoom(true, Vector2(234.0, 124.0))
	v.zoom_by(12.0 / v.tile_scale(), v.size * 0.5)
	var bubbles: Array = v.visible_bubbles()
	assert_eq(bubbles.size(), 13, "all 13 bubbles across all 4 places are visible at sc=12.0")
	var labels: Array = v.place_label_layout()
	var by_id: Dictionary = {}
	var slot_by_id: Dictionary = {}
	for item in labels:
		by_id[str(item.id)] = item.box
		slot_by_id[str(item.id)] = int(item.slot_idx)
	for p in places:
		var pid: String = str(p.id)
		assert_true(by_id.has(pid), "%s (%s) stays visibly labelled at sc=12.0 under full 4-place bubble density" % [str(p.name), pid])
	assert_eq(int(slot_by_id.get("p_seat", -1)), 0, "Tùng Đào Cung (great_seat) wins immediately on canonical slot 0 (below)")
	assert_true(int(slot_by_id.get("p_here", -1)) in [0, 4, 5],
		"Tùng Hạ Thị (player home) stays directly below its marker (slot %d in [0, 4, 5])" % int(slot_by_id.get("p_here", -1)))
	for b in bubbles:
		var mb: MapBubble = b
		var br := Rect2(mb.position, mb.size)
		for p in places:
			var pid: String = str(p.id)
			assert_false((by_id[pid] as Rect2).intersects(br),
				"place %s nameplate clears visible %s medallion at %s" % [pid, mb.kind, mb.place_id])
	for i in places.size():
		for j in range(i + 1, places.size()):
			var id_a: String = str(places[i].id)
			var id_b: String = str(places[j].id)
			assert_false((by_id[id_a] as Rect2).intersects(by_id[id_b] as Rect2),
				"nameplates %s and %s do not overlap" % [id_a, id_b])
	for p in places:
		var pid: String = str(p.id)
		var box: Rect2 = by_id[pid]
		var anchor: Vector2 = v.tile_to_local(p.tile as Vector2i)
		var dist: float = box.get_center().distance_to(anchor)
		assert_true(dist <= 90.0,
			"place %s nameplate center stays tightly attached to its place (%.1f <= 90.0 px)" % [pid, dist])


func test_great_seat_nameplate_not_blocked_by_nearby_unlabeled_village_or_landmark() -> void:
	var v := _view(true)
	var gd := game_data()
	var cfg: Dictionary = gd.file("ui_hud").get("greybox", {}).duplicate(true)
	v._load_symbols(cfg.get("place_symbols", {}))
	var places: Array = [
		{"id": "p_seat", "name": "Tùng Đào Cung", "tile": Vector2i(236, 124), "kind": "great_seat", "rec": {"continent_id": 2}},
		{"id": "p_here", "name": "Tùng Hạ Thị", "tile": Vector2i(230, 118), "kind": "market", "rec": {"continent_id": 46}},
		{"id": "p_north", "name": "Bắc Đỉnh Quán", "tile": Vector2i(236, 118), "kind": "sect_hall", "rec": {}},
		{"id": "p_west", "name": "Tây Lâm Trấn", "tile": Vector2i(231, 123), "kind": "town", "rec": {}},
		{"id": "p_east", "name": "Đông Khê Thị", "tile": Vector2i(241, 123), "kind": "market", "rec": {}},
		{"id": "p_vil", "name": "Đào Hoa Thôn", "tile": Vector2i(237, 126), "kind": "village", "rec": {}},
		{"id": "p_spring", "name": "Thính Đào Nhãn", "tile": Vector2i(235, 126), "kind": "hot_spring", "rec": {}},
	]
	v.set_state(places, Vector2i(230, 118), "p_here", "")
	v.set_bubbles([
		{"kind": "player", "place_id": "p_here", "tile": Vector2i(230, 118), "tooltip": "Player"},
		{"kind": "abode", "place_id": "p_here", "tile": Vector2i(230, 118), "tooltip": "Abode"},
		{"kind": "market", "place_id": "p_here", "tile": Vector2i(230, 118), "tooltip": "Market"},
		{"kind": "sect", "place_id": "p_seat", "tile": Vector2i(236, 124), "tooltip": "Sect"},
		{"kind": "people", "place_id": "p_seat", "tile": Vector2i(236, 124), "tooltip": "People"},
		{"kind": "work", "place_id": "p_seat", "tile": Vector2i(236, 124), "tooltip": "Work"},
		{"kind": "sect", "place_id": "p_north", "tile": Vector2i(236, 118), "tooltip": "Sect"},
		{"kind": "market", "place_id": "p_west", "tile": Vector2i(231, 123), "tooltip": "Market"},
		{"kind": "market", "place_id": "p_east", "tile": Vector2i(241, 123), "tooltip": "Market"},
	])
	v.set_region_zoom(true, Vector2(236.0, 124.0))
	v.zoom_by(12.0 / v.tile_scale(), v.size * 0.5)
	var bubbles: Array = v.visible_bubbles()
	assert_eq(bubbles.size(), 9, "all 9 bubbles are visible around Tùng Đào Cung and neighbors at sc=12.0")
	var labels: Array = v.place_label_layout()
	var by_id: Dictionary = {}
	var slot_by_id: Dictionary = {}
	for item in labels:
		by_id[str(item.id)] = item.box
		slot_by_id[str(item.id)] = int(item.slot_idx)
	assert_true(by_id.has("p_seat"),
		"Tùng Đào Cung (great_seat) stays visibly labelled despite unlabeled village & hot_spring directly below it")
	assert_false(by_id.has("p_vil"), "nearby village stays unlabeled by default")
	var seat_box: Rect2 = by_id["p_seat"]
	var seat_anchor: Vector2 = v.tile_to_local(Vector2i(236, 124))
	assert_eq(int(slot_by_id.get("p_seat", -1)), 0,
		"Tùng Đào Cung falls back onto canonical slot 0 directly below its palace")
	assert_true(seat_box.position.y > seat_anchor.y,
		"Tùng Đào Cung nameplate (y=%.1f) sits directly below its palace anchor (y=%.1f)" % [seat_box.position.y, seat_anchor.y])
	for b in bubbles:
		var mb: MapBubble = b
		var br := Rect2(mb.position, mb.size)
		assert_false(seat_box.intersects(br),
			"Tùng Đào Cung nameplate clears visible %s medallion at %s" % [mb.kind, mb.place_id])
	for i in labels.size():
		for j in range(i + 1, labels.size()):
			assert_false((labels[i].box as Rect2).intersects(labels[j].box as Rect2),
				"nameplates %s and %s do not overlap" % [str(labels[i].id), str(labels[j].id)])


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
		var v := _view(true)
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

	var v := _view(true)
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
	var v := _view(true)
	var base_st: Dictionary = v._realm_name_style(1.0, 20)
	var tundra_st: Dictionary = v._realm_name_style(1.0, 20, "bang_tam")
	assert_true((base_st.halo as Color).a >= 0.90, "default terrain halo alpha >= 0.90 for forest/terracotta contrast")
	assert_true(int(tundra_st.outline_px) >= 5, "BĂNG TÂM CÁC tundra outline >= 5 px (got %d)" % int(tundra_st.outline_px))
	assert_true((tundra_st.halo as Color).a >= 0.95, "BĂNG TÂM CÁC tundra halo alpha >= 0.95")
	assert_true((tundra_st.fill as Color).get_luminance() < 0.08, "BĂNG TÂM CÁC uses deep high-contrast espresso ink")

	v.set_province_colours({1: Color(0.96, 0.9, 0.72)}, MapView.MODE_DEV)
	var dev_st: Dictionary = v._realm_name_style(1.0, 20)
	assert_true(int(dev_st.outline_px) > int(base_st.outline_px), "MODE_DEV keeps thicker outline than default terrain")
