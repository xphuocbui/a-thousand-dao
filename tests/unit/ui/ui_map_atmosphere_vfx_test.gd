extends DaoTestSuite
## Verification for the Hybrid Map Linh Khí Pass (Subtle Terrain Ground Cradle + Below-Label Ink-Preserving
## Undulating 512x512 Hand-Painted Silk Weaves + Sparse Independent Micro-Fireflies):
## - `TerrainView` continuous `540x360` `qi_color_map` & `qi_flow_map` generation, static caching, shader uniform
##   binding, safe 1x1 transparent fallback without continent qi, and `set_qi_essence_enabled` / `is_qi_essence_enabled`;
## - `map_essence_weave.gdshader` compilation/loading and all 13/13 raw 512x512 hand-painted weave textures;
## - Strict `MapView` depth order: `TerrainView` (idx 0, `show_behind_parent`) -> `EssenceWeaveLayer` (idx 1,
##   `show_behind_parent`, `MOUSE_FILTER_IGNORE`) -> `EssenceMoteLayer` (idx 2, `show_behind_parent`,
##   `MOUSE_FILTER_IGNORE`) -> `BorderMesh` -> `MapView._draw()` (borders, icons, nameplates)
##   -> `AliveLayer` (high-altitude clouds, world rings, smoke, ripples) -> `MapBubbles`;
## - `AliveLayer.resolve_essence_kind()` across all 10 elements (`quang`, `loi`, `bang`, `am`, `phong`, `moc`, `hoa`,
##   `thuy`, `kim`, `tho`) on both `0..100` and `0..1` scales;
## - Hybrid density hierarchy (`<1.15` barren clean parchment, `1.15–1.55` Rich, `>=1.55` Apex), spatial clustering,
##   below-label silk weave + micro-mote draw across zooms, `reduced_motion` `wave_time = 0.0` freeze, and 0 orphans;
## - Drifting continent cloud-mist wisps, pulsing world-state landmark rings, and travel/season ink ripples.

const DT := 1.0 / 60.0


func _make_alive(enabled: bool = true, reduced: bool = false) -> AliveLayer:
	var a := AliveLayer.new()
	a.size = Vector2(1280, 720)
	a.setup({"enabled": enabled}, null)
	a.set_map_view(Vector2.ZERO, 12.0, 1.0, Vector2i(540, 360))
	a.set_reduced_motion(reduced)
	return a


func _make_map_view(reduced: bool = false, with_terrain: bool = false) -> MapView:
	var gd := game_data()
	var cfg: Dictionary = gd.file("ui_hud").get("greybox", {}).duplicate(true)
	cfg["far_layer"] = ""
	cfg["near_layer"] = ""
	cfg["place_sprites"] = ""
	cfg["near_hi"] = ""
	if not with_terrain:
		cfg["terrain_shader"] = {}
	cfg["alive"] = {"enabled": true}
	var mv := MapView.new()
	mv.size = Vector2(1280, 720)
	mv.setup(ContinentGrid.from_continent(gd), cfg, 4.0)
	mv.set_accessibility(reduced, false)
	return mv


func test_terrain_view_builds_qi_maps_binds_uniforms_and_toggles_cleanly() -> void:
	if not FileAccess.file_exists("res://assets/map/terrain/meta.json"):
		return
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var gd := game_data()
	var grid: ContinentGrid = ContinentGrid.from_continent(gd)
	assert_true(grid.has_qi(), "continent grid carries qi layers")

	var maps_a: Dictionary = TerrainView.build_qi_textures(grid)
	var maps_b: Dictionary = TerrainView.build_qi_textures(grid)
	assert_true(maps_a.has("color") and maps_a.has("flow"), "build_qi_textures returns color and flow textures")
	assert_eq(maps_a["color"], maps_b["color"], "qi_color_map is statically cached across calls")
	assert_eq(maps_a["flow"], maps_b["flow"], "qi_flow_map is statically cached across calls")

	var col_tex: ImageTexture = maps_a["color"] as ImageTexture
	var flow_tex: ImageTexture = maps_a["flow"] as ImageTexture
	var col_img: Image = col_tex.get_image()
	var flow_img: Image = flow_tex.get_image()
	assert_eq(col_img.get_width(), grid.width, "qi_color_map width matches continent grid (540)")
	assert_eq(col_img.get_height(), grid.height, "qi_color_map height matches continent grid (360)")
	assert_eq(flow_img.get_width(), grid.width, "qi_flow_map width matches continent grid (540)")
	assert_eq(flow_img.get_height(), grid.height, "qi_flow_map height matches continent grid (360)")
	assert_eq(col_img.get_pixel(0, 0).a, 0.0, "deep ocean corner has zero essence alpha")

	# Verify Thiên Xu Tông apex Dragon Vein tile (281, 182) has strong luminous essence alpha and vivid color.
	var apex_px: Color = col_img.get_pixel(281, 182)
	assert_true(apex_px.a > 0.70, "apex Dragon Vein at (281, 182) has strong qi alpha (got %.3f)" % apex_px.a)
	assert_true(maxf(apex_px.r, maxf(apex_px.g, apex_px.b)) > 0.50, "apex Dragon Vein has luminous RGB palette")

	var tv := TerrainView.new()
	tv.size = Vector2(320, 240)
	add_child(tv)
	assert_true(tv.load_data("res://assets/map/terrain", {"painted_land": true}), "TerrainView loads terrain data cleanly")
	assert_false(tv.has_qi_maps(), "bare TerrainView starts with safe dummy textures until load_qi_maps")
	var mat := tv.material as ShaderMaterial
	assert_true(mat != null and mat.get_shader_parameter("qi_color_map") != null, "fallback dummy qi_color_map bound")
	assert_true(mat.get_shader_parameter("qi_flow_map") != null, "fallback dummy qi_flow_map bound")

	assert_true(tv.load_qi_maps(grid), "load_qi_maps binds continuous qi textures")
	assert_true(tv.has_qi_maps(), "has_qi_maps reports true after load_qi_maps")
	assert_eq(mat.get_shader_parameter("qi_color_map"), col_tex, "qi_color_map shader uniform bound")
	assert_eq(mat.get_shader_parameter("qi_flow_map"), flow_tex, "qi_flow_map shader uniform bound")
	assert_true(tv.is_qi_essence_enabled(), "qi essence enabled by default")
	assert_near(float(mat.get_shader_parameter("qi_essence_strength")), 1.0, 1e-4)

	tv.set_qi_essence_enabled(false)
	assert_false(tv.is_qi_essence_enabled(), "set_qi_essence_enabled(false) disables GPU Linh Khí")
	assert_near(float(mat.get_shader_parameter("qi_essence_strength")), 0.0, 1e-4)
	tv.set_qi_essence_enabled(true)
	assert_true(tv.is_qi_essence_enabled(), "set_qi_essence_enabled(true) re-enables GPU Linh Khí")
	assert_near(float(mat.get_shader_parameter("qi_essence_strength")), 1.0, 1e-4)

	remove_child(tv)
	tv.free()
	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "TerrainView qi map verification leaves 0 orphan nodes")


func test_map_view_depth_order_places_terrain_and_motes_strictly_below_borders_and_labels() -> void:
	if not FileAccess.file_exists("res://assets/map/terrain/meta.json"):
		return
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var mv := _make_map_view(false, true)
	add_child(mv)

	var tv: TerrainView = mv.terrain_view()
	var weaves: AliveLayer.EssenceWeaveLayer = mv.essence_weave_layer() as AliveLayer.EssenceWeaveLayer
	var motes: AliveLayer.EssenceMoteLayer = mv.essence_mote_layer()
	var alive: AliveLayer = mv.alive_layer()
	assert_true(tv != null and tv.is_ready(), "MapView mounts ready TerrainView")
	assert_true(tv.has_qi_maps(), "MapView binds continuous qi maps to TerrainView on setup")
	assert_true(weaves != null, "MapView mounts EssenceWeaveLayer")
	assert_true(motes != null, "MapView mounts EssenceMoteLayer")
	assert_true(alive != null, "MapView mounts AliveLayer")

	# Depth order invariant: TerrainView [0] -> EssenceWeaveLayer [1] -> EssenceMoteLayer [2] -> BorderMesh [3] -> MapView._draw() -> AliveLayer (above)
	assert_true(tv.show_behind_parent, "TerrainView draws behind MapView labels/icons")
	assert_true(weaves.show_behind_parent, "EssenceWeaveLayer draws strictly behind MapView labels/icons/borders")
	assert_eq(weaves.mouse_filter, Control.MOUSE_FILTER_IGNORE, "EssenceWeaveLayer ignores mouse input")
	assert_false(weaves.is_processing(), "EssenceWeaveLayer adds zero extra _process loops")
	assert_eq(weaves.owner_alive(), alive, "EssenceWeaveLayer bound to AliveLayer")
	assert_eq(alive.weave_layer(), weaves, "AliveLayer tracks EssenceWeaveLayer")
	assert_true(weaves.weave_material() != null, "EssenceWeaveLayer attaches map_essence_weave.gdshader ShaderMaterial")
	assert_true(motes.show_behind_parent, "EssenceMoteLayer draws strictly behind MapView labels/icons/borders")
	assert_eq(motes.mouse_filter, Control.MOUSE_FILTER_IGNORE, "EssenceMoteLayer ignores mouse input")
	assert_false(motes.is_processing(), "EssenceMoteLayer adds zero extra _process loops")
	assert_eq(motes.owner_alive(), alive, "EssenceMoteLayer bound to AliveLayer")
	assert_eq(alive.mote_layer(), motes, "AliveLayer tracks EssenceMoteLayer")
	assert_eq(tv.get_index(), 0, "TerrainView sits at child index 0")
	assert_eq(weaves.get_index(), 1, "EssenceWeaveLayer sits immediately after TerrainView at index 1")
	assert_eq(motes.get_index(), 2, "EssenceMoteLayer sits immediately after EssenceWeaveLayer at index 2")
	assert_true(motes.get_index() < mv._border_mesh.get_index(), "EssenceMoteLayer draws strictly before BorderMesh")
	assert_false(alive.show_behind_parent, "AliveLayer sits above MapView for clouds, world rings, smoke, ripples")

	# MapView public qi toggle forwards cleanly to TerrainView.
	assert_true(mv.is_qi_essence_enabled(), "MapView qi essence enabled by default")
	mv.set_qi_essence_enabled(false)
	assert_false(mv.is_qi_essence_enabled())
	assert_false(tv.is_qi_essence_enabled())
	mv.set_qi_essence_enabled(true)
	assert_true(mv.is_qi_essence_enabled())
	assert_true(tv.is_qi_essence_enabled())

	remove_child(mv)
	mv.free()
	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "MapView depth-order verification leaves 0 orphan nodes")


func test_essence_tier_classification_enforces_path_a_thresholds() -> void:
	assert_eq(AliveLayer.essence_tier_for(0.30), 1, "0.30 is barren Tier 1 (0% VFX)")
	assert_eq(AliveLayer.essence_tier_for(0.95), 1, "0.95 stays clean parchment Tier 1")
	assert_eq(AliveLayer.essence_tier_for(1.149), 1, "below 1.15 stays clean parchment Tier 1")
	assert_eq(AliveLayer.essence_tier_for(1.15), 3, "1.15 enters Tier 3 Rich Spirit Land")
	assert_eq(AliveLayer.essence_tier_for(1.549), 3, "below 1.55 stays Tier 3 Rich Spirit Land")
	assert_eq(AliveLayer.essence_tier_for(1.55), 4, "1.55 enters Tier 4 Apex Dragon Vein")
	assert_eq(AliveLayer.essence_tier_for(2.26), 4, "2.26 stays Tier 4 Apex Dragon Vein")


func test_resolve_essence_kind_handles_all_10_elements_and_both_scales() -> void:
	# Rare variants on 0..100 percentage scale (real world_continent.json format) override core shares at >= 8%.
	for vk in ["quang", "loi", "bang", "am", "phong"]:
		var p_pct := {
			"rec": {
				"qi": {
					"variants": {vk: 10.0},
					"shares": {"moc": 50.0, "hoa": 20.0, "thuy": 10.0, "kim": 10.0, "tho": 10.0},
				}
			}
		}
		assert_eq(AliveLayer.resolve_essence_kind(p_pct), vk, "0..100 variant >= 8%% resolves %s" % vk)

	# Rare variants on 0..1 normalized fraction scale override core shares at >= 0.08.
	for vk in ["quang", "loi", "bang", "am", "phong"]:
		var p_frac := {
			"qi": {
				"variants": {vk: 0.08},
				"shares": {"moc": 0.60, "hoa": 0.40},
			}
		}
		assert_eq(AliveLayer.resolve_essence_kind(p_frac), vk, "0..1 variant >= 0.08 resolves %s" % vk)

	# Highest variant wins when multiple rare variants are >= 8%.
	assert_eq(
		AliveLayer.resolve_essence_kind({"qi": {"variants": {"bang": 10.0, "quang": 40.0}, "shares": {"thuy": 100.0}}}),
		"quang",
		"strongest rare variant wins over weaker rare variant"
	)

	# Trace variant below 8% on 0..100 scale (e.g. 0.38%) must NOT trigger variant and falls back to highest share.
	assert_eq(
		AliveLayer.resolve_essence_kind({
			"rec": {"qi": {"variants": {"am": 0.38}, "shares": {"hoa": 48.0, "tho": 32.0, "moc": 20.0}}}
		}),
		"hoa",
		"0.38%% trace variant on 0..100 scale falls back to highest core share"
	)

	# Variant below 0.08 on 0..1 scale falls back to highest core share.
	assert_eq(
		AliveLayer.resolve_essence_kind({
			"qi": {"variants": {"loi": 0.05}, "shares": {"kim": 0.55, "tho": 0.45}}
		}),
		"kim",
		"0.05 variant on 0..1 scale falls back to highest core share"
	)

	# All 5 core elements resolve cleanly when variants are empty.
	for ck in ["moc", "hoa", "thuy", "kim", "tho"]:
		var sh := {"moc": 10.0, "hoa": 10.0, "thuy": 10.0, "kim": 10.0, "tho": 10.0}
		sh[ck] = 60.0
		assert_eq(
			AliveLayer.resolve_essence_kind({"rec": {"qi": {"variants": {}, "shares": sh}}}),
			ck,
			"highest core share resolves %s" % ck
		)

	# Missing or empty qi defaults safely to "moc".
	assert_eq(AliveLayer.resolve_essence_kind({}), "moc", "missing qi defaults to moc")
	assert_eq(AliveLayer.resolve_essence_kind({"qi": {"variants": {}, "shares": {}}}), "moc", "empty qi defaults to moc")


func test_essence_indexing_skips_below_115_clusters_cleanly_and_preserves_essence() -> void:
	var a := _make_alive(true, false)
	auto_free(a)
	assert_eq(a.mouse_filter, Control.MOUSE_FILTER_IGNORE, "AliveLayer strictly ignores mouse input")
	assert_true(a.is_essence_atmosphere_enabled(), "essence atmosphere defaults to enabled")

	var places: Array = [
		{"id": "p_barren", "tile": Vector2i(40, 40), "kind": "village", "rec": {"density": 0.62}},
		{"id": "p_ordinary", "tile": Vector2i(100, 100), "kind": "town", "rec": {"density": 1.14}},
		{
			"id": "p_rich_am",
			"tile": Vector2i(200, 140),
			"kind": "hot_spring",
			"rec": {"density": 1.44, "qi": {"variants": {"am": 25.8}, "shares": {"thuy": 60.0, "moc": 40.0}}},
		},
		# Adjacent weaker site (5.0 tiles away < CLUSTER_DIST_T3_TILES) -> clustered under Apex heartland.
		{
			"id": "p_near_apex",
			"tile": Vector2i(285, 185),
			"kind": "town",
			"rec": {"density": 1.40, "qi": {"shares": {"moc": 100.0}}},
		},
		{
			"id": "p_apex_tho",
			"tile": Vector2i(281, 182),
			"kind": "great_seat",
			"rec": {"density": 2.11, "qi": {"variants": {}, "shares": {"tho": 33.0, "kim": 29.0, "moc": 15.0}}},
		},
	]
	a.set_essence_places(places)
	assert_eq(a.essence_anchor_count(), 2, "places < 1.15 skipped and tight neighbor clustered under apex heartland")

	var anchors: Array = a.essence_anchors()
	assert_eq(str(anchors[0].id), "p_apex_tho", "highest-density Apex Dragon Vein leads sort order")
	assert_eq(int(anchors[0].tier), 4, "apex heartland classified Tier 4")
	assert_eq(str(anchors[0].essence), "tho", "apex anchor preserves resolved essence")
	assert_eq(str(anchors[1].id), "p_rich_am", "rich spirit land kept as Tier 3")
	assert_eq(int(anchors[1].tier), 3)
	assert_eq(str(anchors[1].essence), "am", "rich anchor preserves resolved rare variant essence")

	a.set_essence_atmosphere_enabled(false)
	assert_false(a.is_essence_atmosphere_enabled(), "public toggle disables essence atmosphere cleanly")
	a.set_essence_atmosphere_enabled(true)
	assert_true(a.is_essence_atmosphere_enabled(), "public toggle re-enables essence atmosphere cleanly")


func test_weave_shader_all_13_textures_and_10_element_specs_are_valid() -> void:
	# Verify ink-preserving + UV-undulating silk-weave shader loads cleanly.
	assert_true(ResourceLoader.exists(AliveLayer.ESSENCE_WEAVE_SHADER_PATH), "map_essence_weave.gdshader exists")
	var sh: Shader = AliveLayer._weave_shader()
	assert_true(sh != null, "map_essence_weave.gdshader loads cleanly")

	# Verify all 13/13 raw 512x512 hand-painted weave textures exist and load cleanly via direct ResourceLoader cache.
	var weave_paths: Array[String] = AliveLayer.essence_weave_textures()
	assert_eq(weave_paths.size(), 13, "expected all 13 hand-painted weave textures registered")
	for p in weave_paths:
		assert_true(ResourceLoader.exists(p), "weave texture exists: %s" % p)
		var tex: Texture2D = AliveLayer._weave_texture(p)
		assert_true(tex != null, "weave texture loads cleanly: %s" % p)
		assert_eq(AliveLayer._weave_texture(p), tex, "weave texture is statically cached: %s" % p)

	var weave_specs: Dictionary = AliveLayer.essence_weave_specs()
	assert_eq(weave_specs.size(), 10, "expected silk-weave specs for all 10 elements")
	var specs: Dictionary = AliveLayer.essence_mote_specs()
	assert_eq(specs.size(), 10, "expected independent micro-mote specs for all 10 elements")
	for el in ["quang", "moc", "hoa", "thuy", "kim", "tho", "loi", "bang", "am", "phong"]:
		assert_true(weave_specs.has(el), "weave spec defined for %s" % el)
		var wsp: Dictionary = weave_specs[el] as Dictionary
		assert_true(Array(wsp.primary).size() >= 1 and Array(wsp.secondary).size() >= 1, "primary & secondary weaves defined for %s" % el)
		assert_true(specs.has(el), "mote spec defined for %s" % el)
		var sp: Dictionary = specs[el] as Dictionary
		assert_true(float(sp.period_min) >= 3.5 and float(sp.period_max) <= 7.5, "lifecycle period within 3.5..7.5s for %s" % el)
		assert_true(float(sp.radius_min) >= 1.0 and float(sp.radius_max) <= 2.5, "subtle micro-mote radius for %s" % el)

	assert_true(ResourceLoader.exists(AliveLayer.TEX_MIST_RIBBON), "continent cloud mist ribbon texture exists")
	var cloud_tex: Texture2D = AliveLayer._vfx_texture(AliveLayer.TEX_MIST_RIBBON)
	assert_true(cloud_tex != null, "luma-keyed cloud mist texture loads cleanly")
	assert_eq(cloud_tex.get_image().get_pixel(0, 0).a, 0.0, "cloud mist corner stays 100%% transparent")


func test_all_10_element_below_label_motes_draw_across_zooms_and_reduced_motion_with_zero_orphans() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var mv := _make_map_view(false)
	add_child(mv)

	var all_elements: Array = ["quang", "moc", "hoa", "thuy", "kim", "tho", "loi", "bang", "am", "phong"]
	var places: Array = [
		{"id": "p_low", "name": "Barren", "tile": Vector2i(30, 30), "kind": "village", "rec": {"density": 0.55}},
		{"id": "p_ord", "name": "Ordinary", "tile": Vector2i(60, 30), "kind": "town", "rec": {"density": 1.14}},
	]
	for i in all_elements.size():
		var el: String = str(all_elements[i])
		var qi: Dictionary = (
			{"variants": {el: 28.0}, "shares": {"moc": 100.0}}
			if el in AliveLayer.VARIANT_ESSENCES
			else {"variants": {}, "shares": {el: 60.0, "moc": 40.0}}
		)
		var col_x: int = 120 + (i % 5) * 30
		var row_y: int = 120 + (i / 5) * 35
		places.append({
			"id": "p_%s" % el,
			"name": el,
			"tile": Vector2i(col_x, row_y),
			"kind": "great_seat" if i < 5 else "peak",
			"rec": {"density": 1.85 if i % 2 == 0 else 1.38, "qi": qi},
		})

	mv.set_state(places, Vector2i(180, 140), "p_quang", "")
	assert_eq(mv.essence_anchor_count(), 10, "all 10 well-spaced element anchors indexed while <1.15 places skipped")
	assert_true(mv.is_essence_atmosphere_enabled(), "MapView essence atmosphere enabled by default")
	mv.set_essence_atmosphere_enabled(false)
	assert_false(mv.is_essence_atmosphere_enabled())
	mv.set_essence_atmosphere_enabled(true)

	# Drive AliveLayer + below-label EssenceWeaveLayer & EssenceMoteLayer across far overview, near zoom, and reduced_motion freeze.
	var alive: AliveLayer = mv.alive_layer()
	var weaves: AliveLayer.EssenceWeaveLayer = mv.essence_weave_layer() as AliveLayer.EssenceWeaveLayer
	var motes: AliveLayer.EssenceMoteLayer = mv.essence_mote_layer()
	assert_true(alive != null and weaves != null and motes != null, "MapView mounts AliveLayer, EssenceWeaveLayer, and EssenceMoteLayer")
	assert_eq(alive.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(weaves.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(motes.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	alive.set_clock(2.15)
	assert_near(weaves.wave_time(), 2.15, 1e-4, "EssenceWeaveLayer syncs wave_time from AliveLayer clock")
	alive._process(0.25)
	assert_near(weaves.wave_time(), 2.40, 1e-4, "EssenceWeaveLayer advances wave_time with AliveLayer._process")
	await get_tree().process_frame
	mv.set_region_zoom(true, Vector2(180, 138))
	alive._process(0.35)
	await get_tree().process_frame
	mv.set_accessibility(true, false)
	assert_false(alive.is_running(), "reduced_motion stops alive clock")
	assert_false(alive.is_processing(), "reduced_motion incurs 0 _process ticks")
	assert_false(weaves.is_processing(), "below-label weave layer incurs 0 _process ticks")
	assert_false(motes.is_processing(), "below-label mote layer incurs 0 _process ticks")
	assert_near(weaves.wave_time(), 0.0, 1e-4, "reduced_motion freezes EssenceWeaveLayer wave_time at 0.0")
	await get_tree().process_frame

	remove_child(mv)
	mv.free()
	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "MapView + below-label micro-motes teardown leaves 0 orphan nodes")


func test_continent_cloud_wisps_drift_and_freeze_cleanly_under_reduced_motion() -> void:
	var a := _make_alive(true, false)
	auto_free(a)
	var cnt: int = a.cloud_wisp_count()
	assert_true(cnt >= 6 and cnt <= 10, "expected 6..10 continent cloud-mist wisps (got %d)" % cnt)

	var p0: Vector2 = a.cloud_wisp_tile_pos(0)
	for i in 120:
		a._process(DT)
	var p1: Vector2 = a.cloud_wisp_tile_pos(0)
	assert_true(p1.distance_to(p0) > 1.0, "cloud wisps drift continuously over 2 seconds")
	assert_true(p1.x > p0.x, "cloud wisps drift eastward across the continent scroll")

	# Reduced motion freezes the clock at 0, disables _process(), and restores deterministic stationary positions.
	a.set_reduced_motion(true)
	assert_false(a.is_running(), "reduced_motion stops alive motion")
	assert_false(a.is_processing(), "reduced_motion incurs 0 per-frame _process work")
	assert_near(a.clock(), 0.0, 0.0001, "reduced_motion freezes clock at 0")
	var p_rm: Vector2 = a.cloud_wisp_tile_pos(0)
	assert_true(p_rm.is_equal_approx(p0), "reduced_motion freezes wisp positions cleanly")


func test_world_state_landmark_rings_cover_great_projects_sect_wars_and_calamities() -> void:
	var mv := _make_map_view(false)
	add_child(mv)
	mv.set_state(
		[
			{"id": "p_gp_build", "name": "Build Site", "tile": Vector2i(140, 120), "kind": "city", "rec": {"density": 1.2}},
			{"id": "p_gp_idle", "name": "Idle Site", "tile": Vector2i(190, 120), "kind": "city", "rec": {"density": 1.2}},
		],
		Vector2i(140, 120),
		"p_gp_build",
		""
	)
	mv.set_great_projects([
		{
			"place_id": "p_gp_build",
			"kind": "tu_linh_dai_tran",
			"stage": 1,
			"max_stages": 3,
			"standing_state": "intact",
			"work_phase": "building",
			"seasons_left": 2,
			"tile": [140, 120],
		},
		{
			"place_id": "p_gp_idle",
			"kind": "linh_dien",
			"stage": 2,
			"max_stages": 2,
			"standing_state": "intact",
			"work_phase": "idle",
			"seasons_left": 0,
			"tile": [190, 120],
		},
	])
	mv.set_world_state_markers([
		{"kind": "sect_war", "tile": Vector2(260.5, 170.5), "id": "war_1", "intensity": 1.1},
		{"kind": "calamity", "tile": Vector2(310.5, 210.5), "id": "cal_1", "intensity": 1.0},
	])
	assert_eq(mv.world_state_marker_count("great_project"), 1, "only active/in-progress Great Project gets golden ring")
	assert_eq(mv.world_state_marker_count("sect_war"), 1, "active Sect War flashpoint gets crimson war-drum ring")
	assert_eq(mv.world_state_marker_count("calamity"), 1, "active Calamity/Tribulation site gets violet-indigo ring")
	assert_eq(mv.world_state_marker_count(), 3, "all three world-state marker kinds merged cleanly")

	mv.alive_layer()._process(0.4)
	await get_tree().process_frame
	mv.set_accessibility(true, false)
	await get_tree().process_frame
	assert_eq(mv.world_state_marker_count(), 3, "static indicator rings preserved under reduced_motion")

	remove_child(mv)
	mv.free()


func test_travel_and_season_ink_ripples_progress_expire_and_leave_zero_orphans() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var a := _make_alive(true, false)
	add_child(a)

	assert_eq(a.active_ripple_count(), 0, "starts with 0 active ripples")
	a.trigger_travel_ripple(Vector2(180.5, 130.5))
	a.trigger_season_ripple(Vector2(210.5, 160.5))
	assert_eq(a.active_ripple_count(), 2, "travel and season ripples spawned in ring buffer")

	for i in 25:
		a._process(DT)
	await get_tree().process_frame
	assert_eq(a.active_ripple_count(), 2, "ripples remain active at ~0.42 s")

	for i in 40:
		a._process(DT)
	assert_eq(a.active_ripple_count(), 0, "both ripples auto-expire cleanly after ~1.08 s")

	for k in 12:
		a.trigger_travel_ripple(Vector2(50.0 + float(k) * 10.0, 80.0))
	assert_eq(a.active_ripple_count(), AliveLayer.RIPPLE_CAPACITY, "fixed ring buffer caps at RIPPLE_CAPACITY")

	a.set_reduced_motion(true)
	assert_eq(a.active_ripple_count(), 0, "reduced_motion clears active ripples")
	a.trigger_travel_ripple(Vector2(100.0, 100.0))
	a.trigger_season_ripple(Vector2(100.0, 100.0))
	assert_eq(a.active_ripple_count(), 0, "reduced_motion skips spawning new animated ripples")

	remove_child(a)
	a.free()
	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "ripple lifecycle leaves 0 orphan nodes")
