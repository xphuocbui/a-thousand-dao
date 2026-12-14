extends DaoTestSuite
## Verification for the Flowing Silk-Ribbon Qi Essence Pass (Subtle Terrain Ground Cradle + Below-Label Ink-Preserving
## Batched Curved Silk Ribbons + Sparse Independent Micro-Fireflies):
## - `TerrainView` continuous `540x360` `qi_color_map` & `qi_flow_map` generation, static caching, shader uniform
##   binding, safe 1x1 transparent fallback without continent qi, and `set_qi_essence_enabled` / `is_qi_essence_enabled`;
## - `map_essence_weave.gdshader` compilation/loading, 100% seamless tileable `map_qi_filament_tile.webp` (512x256),
##   and retention of all 13/13 legacy `map_b_*.webp` textures on disk;
## - Strict `MapView` depth order: `TerrainView` (idx 0, `show_behind_parent`) -> `EssenceWeaveLayer` (idx 1,
##   `show_behind_parent`, `MOUSE_FILTER_IGNORE`, batched `ArrayMesh`) -> `EssenceMoteLayer` (idx 2,
##   `show_behind_parent`, `MOUSE_FILTER_IGNORE`) -> `BorderMesh` -> `MapView._draw()` (borders, icons, nameplates)
##   -> `AliveLayer` (high-altitude clouds, world rings, smoke, ripples) -> `MapBubbles`;
## - `AliveLayer.resolve_essence_kind()` across all 10 elements (`quang`, `loi`, `bang`, `am`, `phong`, `moc`, `hoa`,
##   `thuy`, `kim`, `tho`) on both `0..100` and `0..1` scales;
## - Density hierarchy (`<1.15` barren clean parchment, `1.15–1.55` Rich, `>=1.55` Apex), spatial clustering,
##   below-label curved silk-ribbon + micro-mote draw across zooms, `reduced_motion` `wave_time = 0.0` freeze, and 0 orphans;
## - Drifting continent cloud-mist wisps, pulsing world-state landmark rings, and travel/season ink ripples.

const DT := 1.0 / 60.0


func _make_alive(enabled: bool = true, reduced: bool = false) -> AliveLayer:
	var a := AliveLayer.new()
	a.size = Vector2(1280, 720)
	a.setup({"enabled": enabled}, null)
	a.set_map_view(Vector2.ZERO, 18.0, 1.0, Vector2i(540, 360))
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
	assert_true(FileAccess.file_exists("res://assets/map/terrain/meta.json"), "shipped terrain meta.json must exist")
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
	assert_true(FileAccess.file_exists("res://assets/map/terrain/meta.json"), "shipped terrain meta.json must exist")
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
	assert_true(weaves.weave_material().get_shader_parameter("filament_tex") != null, "EssenceWeaveLayer binds seamless filament_tex")
	assert_eq(
		weaves.weave_material().get_shader_parameter("element_lut"),
		AliveLayer.essence_element_lut_texture(),
		"EssenceWeaveLayer binds 10-element dual-gradient element_lut"
	)
	assert_true(weaves.ribbon_mesh() != null, "EssenceWeaveLayer pre-allocates single batched ArrayMesh")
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


func test_weave_shader_seamless_filament_tile_legacy_textures_and_10_element_specs_are_valid() -> void:
	# Verify ink-preserving + flowing silk-ribbon shader loads cleanly.
	assert_true(ResourceLoader.exists(AliveLayer.ESSENCE_WEAVE_SHADER_PATH), "map_essence_weave.gdshader exists")
	var sh: Shader = AliveLayer._weave_shader()
	assert_true(sh != null, "map_essence_weave.gdshader loads cleanly")

	# Verify 100% seamless tileable RGB silk-filament texture exists, loads, caches statically, and wraps seamlessly in X.
	assert_true(
		FileAccess.file_exists(ProjectSettings.globalize_path(AliveLayer.TEX_QI_FILAMENT_TILE)),
		"map_qi_filament_tile.webp exists on disk"
	)
	var ftex: Texture2D = AliveLayer.essence_filament_texture()
	assert_true(ftex != null, "seamless silk-filament tile loads cleanly")
	assert_eq(AliveLayer.essence_filament_texture(), ftex, "seamless silk-filament tile is statically cached")
	assert_eq(ftex.get_width(), 512, "filament tile width is 512")
	assert_eq(ftex.get_height(), 256, "filament tile height is 256")
	var fimg: Image = ftex.get_image()
	assert_true(fimg != null and not fimg.is_empty(), "filament tile exposes readable Image data")
	if fimg.is_compressed():
		fimg.decompress()
	var seam_err: float = 0.0
	for y in range(0, fimg.get_height(), 8):
		var c0: Color = fimg.get_pixel(0, y)
		var c1: Color = fimg.get_pixel(fimg.get_width() - 1, y)
		seam_err += absf(c0.r - c1.r) + absf(c0.g - c1.g) + absf(c0.b - c1.b)
	var avg_seam_err: float = seam_err / float((fimg.get_height() / 8) * 3)
	assert_true(avg_seam_err < 0.03, "filament tile X seam error stays near zero (got %.4f)" % avg_seam_err)

	# Verify all 13/13 legacy hand-painted weave textures remain untouched on disk.
	var weave_paths: Array[String] = AliveLayer.essence_weave_textures()
	assert_eq(weave_paths.size(), 13, "expected all 13 legacy hand-painted weave textures retained")
	for p in weave_paths:
		assert_true(ResourceLoader.exists(p), "legacy weave texture retained: %s" % p)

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

	# Hue regression guards: every element palette must stay strictly true to its elemental hue (never cross-shifted).
	var kim_t: Color = (weave_specs["kim"] as Dictionary).tint as Color
	var kim_m: Color = (specs["kim"] as Dictionary).glow as Color
	assert_true(kim_t.b > kim_t.g and kim_t.g > kim_t.r, "kim weave tint stays cool silver-azure (b > g > r)")
	assert_true(kim_m.b > kim_m.g and kim_m.g >= kim_m.r, "kim mote glow stays cool silver-azure (b > g >= r)")

	var tho_t: Color = (weave_specs["tho"] as Dictionary).tint as Color
	var tho_a: Color = (weave_specs["tho"] as Dictionary).accent as Color
	var tho_m: Color = (specs["tho"] as Dictionary).glow as Color
	assert_true(tho_t.r > tho_t.g and tho_t.g > tho_t.b, "tho weave tint stays warm earthy amber (r > g > b)")
	assert_true(tho_a.r > tho_a.g and tho_a.g > tho_a.b, "tho weave accent stays warm earthy ochre with zero green shift")
	assert_true(tho_m.r > tho_m.g and tho_m.g > tho_m.b, "tho mote glow stays warm amber (r > g > b)")

	var hoa_t: Color = (weave_specs["hoa"] as Dictionary).tint as Color
	assert_true(hoa_t.r > hoa_t.g and hoa_t.g > hoa_t.b and (hoa_t.r - hoa_t.b) > 0.6, "hoa weave tint stays fiery red-orange")
	var moc_t: Color = (weave_specs["moc"] as Dictionary).tint as Color
	assert_true(moc_t.g > moc_t.r and moc_t.g > moc_t.b, "moc weave tint stays emerald jade")
	var thuy_t: Color = (weave_specs["thuy"] as Dictionary).tint as Color
	assert_true(thuy_t.b >= thuy_t.g and thuy_t.g > thuy_t.r, "thuy weave tint stays aqua-cyan")
	var quang_t: Color = (weave_specs["quang"] as Dictionary).tint as Color
	assert_true(quang_t.r >= quang_t.g and quang_t.g > quang_t.b, "quang weave tint stays radiant gold")
	var loi_t: Color = (weave_specs["loi"] as Dictionary).tint as Color
	assert_true(loi_t.b > loi_t.r and loi_t.r > loi_t.g, "loi weave tint stays thunder violet")
	var bang_t: Color = (weave_specs["bang"] as Dictionary).tint as Color
	assert_true(bang_t.b > bang_t.g and bang_t.g > bang_t.r, "bang weave tint stays icy glacier-blue")
	var am_t: Color = (weave_specs["am"] as Dictionary).tint as Color
	assert_true(am_t.b > am_t.r and am_t.r > am_t.g, "am weave tint stays shadow violet")
	var phong_t: Color = (weave_specs["phong"] as Dictionary).tint as Color
	assert_true(phong_t.g > phong_t.b and phong_t.b > phong_t.r, "phong weave tint stays wind turquoise")

	assert_true(ResourceLoader.exists(AliveLayer.TEX_MIST_RIBBON), "continent cloud mist ribbon texture exists")
	var cloud_tex: Texture2D = AliveLayer._vfx_texture(AliveLayer.TEX_MIST_RIBBON)
	assert_true(cloud_tex != null, "luma-keyed cloud mist texture loads cleanly")
	assert_eq(cloud_tex.get_image().get_pixel(0, 0).a, 0.0, "cloud mist corner stays 100%% transparent")

	# Verify 10-element 64x20 radiant dual-gradient LUT builds cleanly, caches statically, and grades
	# vivid luminous aura (Stop 0, never muddy dark) -> saturated glow -> incandescent near-white core (Stop 3).
	var lut_a: ImageTexture = AliveLayer.essence_element_lut_texture()
	var lut_b: ImageTexture = AliveLayer.essence_element_lut_texture()
	assert_true(lut_a != null, "essence_element_lut_texture builds cleanly")
	assert_eq(lut_a, lut_b, "essence_element_lut_texture is statically cached")
	assert_eq(lut_a.get_width(), 64, "element LUT width is 64")
	assert_eq(lut_a.get_height(), 20, "element LUT height is 20 (10 elements x 2 primary/harmonic rows)")
	var lut_img: Image = lut_a.get_image()
	assert_true(lut_img != null and not lut_img.is_empty(), "element LUT exposes readable Image data")
	for el_i in AliveLayer.ELEMENT_ORDER.size():
		var el_name: String = AliveLayer.ELEMENT_ORDER[el_i]
		for band in 2:
			var row_y: int = el_i * 2 + band
			var c_edge: Color = lut_img.get_pixel(0, row_y)
			var c_mid: Color = lut_img.get_pixel(24, row_y)
			var c_bright: Color = lut_img.get_pixel(63, row_y)
			var l_edge: float = c_edge.get_luminance()
			var l_mid: float = c_mid.get_luminance()
			var l_bright: float = c_bright.get_luminance()
			assert_true(
				l_edge < l_mid and l_mid < l_bright,
				"%s row %d grades monotonically luminous aura (%.3f) -> saturated glow (%.3f) -> incandescent core (%.3f)" % [el_name, band, l_edge, l_mid, l_bright]
			)
			assert_true(
				l_edge >= 0.25 and c_edge.s >= 0.45,
				"%s row %d Stop 0 stays vividly luminous & saturated (luma=%.3f, sat=%.3f, never muddy dark)" % [el_name, band, l_edge, c_edge.s]
			)
			assert_true(
				l_bright >= 0.94 and (l_bright - l_edge) >= 0.15,
				"%s row %d climbs cleanly into incandescent core (%.3f -> %.3f)" % [el_name, band, l_edge, l_bright]
			)
		# Primary and harmonic midtones should differ distinctly for braided dual-hue elements (e.g. moc, loi, kim, thuy).
		var p_mid: Color = lut_img.get_pixel(24, el_i * 2)
		var h_mid: Color = lut_img.get_pixel(24, el_i * 2 + 1)
		assert_true(
			absf(p_mid.r - h_mid.r) + absf(p_mid.g - h_mid.g) + absf(p_mid.b - h_mid.b) > 0.08,
			"%s primary and harmonic gradient rows carry distinct hues" % el_name
		)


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

	# Drive AliveLayer + below-label EssenceWeaveLayer & EssenceMoteLayer across far zoom (disabled), near zoom (cached),
	# zoom-out transition (single clear + zero churn), and reduced_motion freeze.
	var alive: AliveLayer = mv.alive_layer()
	var weaves: AliveLayer.EssenceWeaveLayer = mv.essence_weave_layer() as AliveLayer.EssenceWeaveLayer
	var motes: AliveLayer.EssenceMoteLayer = mv.essence_mote_layer()
	assert_true(alive != null and weaves != null and motes != null, "MapView mounts AliveLayer, EssenceWeaveLayer, and EssenceMoteLayer")
	assert_eq(alive.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(weaves.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(motes.mouse_filter, Control.MOUSE_FILTER_IGNORE)

	# 1. Below ESSENCE_MIN_PX_PER_TILE (far overview sc = 5.5 AND standard region zoom sc = 12.0): disabled cleanly with 0 ribbons, 0 motes & 0 redraw churn.
	alive.set_map_view(Vector2.ZERO, 5.5, 0.0, Vector2i(540, 360))
	await get_tree().process_frame
	assert_false(alive.is_essence_visible_at_zoom(), "sc = 5.5 is below ESSENCE_MIN_PX_PER_TILE")
	assert_eq(weaves.last_ribbon_count(), 0, "far zoom (sc = 5.5) emits 0 curved silk ribbons")
	assert_eq(weaves.ribbon_mesh().get_surface_count(), 0, "far zoom emits 0 ArrayMesh surfaces (skips draw_mesh & backbuffer copy)")
	assert_eq(motes.last_mote_count(), 0, "far zoom (sc = 5.5) emits 0 micro-motes")

	mv.set_region_zoom(true, Vector2(180, 138))
	mv._process(1.0)
	assert_true(mv.tile_scale() >= 10.0 and mv.tile_scale() < AliveLayer.ESSENCE_MIN_PX_PER_TILE, "standard region zoom stays below ESSENCE_MIN_PX_PER_TILE (got %.2f)" % mv.tile_scale())
	alive.set_map_view(Vector2(640.0 - 180.0 * 12.0, 360.0 - 138.0 * 12.0), 12.0, 0.0, Vector2i(540, 360))
	await get_tree().process_frame
	assert_false(alive.is_essence_visible_at_zoom(), "sc = 12.0 (standard region zoom) is below ESSENCE_MIN_PX_PER_TILE")
	assert_eq(weaves.last_ribbon_count(), 0, "region zoom (sc = 12.0) emits 0 curved silk ribbons")
	assert_eq(weaves.ribbon_mesh().get_surface_count(), 0, "region zoom (sc = 12.0) emits 0 ArrayMesh surfaces")
	assert_eq(motes.last_mote_count(), 0, "region zoom (sc = 12.0) emits 0 micro-motes")

	var far_weave_draws_0: int = weaves.draw_count()
	var far_mote_draws_0: int = motes.draw_count()
	var far_wave_t_0: float = weaves.wave_time()
	for i in 5:
		alive.set_map_view(Vector2(-float(i) * 18.0, -float(i) * 9.0), 12.0, 0.0, Vector2i(540, 360))
		alive._process(DT)
		await get_tree().process_frame
	assert_eq(weaves.draw_count(), far_weave_draws_0, "panning + _process below ESSENCE_MIN_PX_PER_TILE causes 0 weave redraws")
	assert_eq(motes.draw_count(), far_mote_draws_0, "panning + _process below ESSENCE_MIN_PX_PER_TILE causes 0 mote redraws")
	assert_near(weaves.wave_time(), far_wave_t_0, 1e-5, "_process below ESSENCE_MIN_PX_PER_TILE emits 0 wave_time updates")

	# 2. Near/high-detail zoom (sc = 18.0 >= ESSENCE_FADE_FULL_PX_PER_TILE): ribbons & motes render cleanly, cached stationary paths stay hot across panning frames.
	alive.set_map_view(Vector2(640.0 - 180.0 * 18.0, 360.0 - 138.0 * 18.0), 18.0, 1.0, Vector2i(540, 360))
	assert_true(alive.is_essence_visible_at_zoom(), "near zoom (sc = 18.0) enables qi ribbons & motes cleanly")
	alive.set_clock(2.15)
	assert_near(weaves.wave_time(), 2.15, 1e-4, "EssenceWeaveLayer syncs wave_time from AliveLayer clock at near zoom")
	alive._process(0.25)
	assert_near(weaves.wave_time(), 2.40, 1e-4, "EssenceWeaveLayer advances wave_time with AliveLayer._process at near zoom")
	await get_tree().process_frame
	var near_ribbons: int = weaves.last_ribbon_count()
	assert_true(near_ribbons > 0, "batched curved silk ribbons draw at near zoom (got %d)" % near_ribbons)
	assert_true(near_ribbons <= AliveLayer.MAX_TOTAL_RIBBONS, "total ribbons obey MAX_TOTAL_RIBBONS hard cap")
	assert_eq(weaves.ribbon_mesh().get_surface_count(), 1, "near-zoom curved ribbons stay batched in 1 ArrayMesh surface")
	assert_true(motes.last_mote_count() > 0, "micro-motes draw at near zoom")
	var builds_after_warm: int = alive.stream_cache_rebuilds()
	assert_true(builds_after_warm > 0, "initial near-zoom frame populates stationary stream cache")

	# Pan & step 4 short frames (~66 ms): cached stationary paths are reused instead of re-traced every frame.
	for i in 4:
		alive.set_map_view(alive._map_origin + Vector2(6.0, -4.0), alive._px_per_tile, 1.0, Vector2i(540, 360))
		alive._process(DT)
		await get_tree().process_frame
	var builds_delta: int = alive.stream_cache_rebuilds() - builds_after_warm
	assert_true(
		builds_delta <= 8,
		"stationary stream cache avoids per-frame re-tracing during pan (rebuilds over 4 frames = %d, warm = %d)" % [builds_delta, builds_after_warm]
	)
	assert_true(weaves.last_ribbon_count() > 0, "ribbons remain drawn during near-zoom pan")

	# 3. Reduced motion freezes wave_time at 0.0 and stops _process while keeping calm static ribbons drawn.
	mv.set_accessibility(true, false)
	assert_false(alive.is_running(), "reduced_motion stops alive clock")
	assert_false(alive.is_processing(), "reduced_motion incurs 0 _process ticks")
	assert_false(weaves.is_processing(), "below-label weave layer incurs 0 _process ticks")
	assert_false(motes.is_processing(), "below-label mote layer incurs 0 _process ticks")
	assert_near(weaves.wave_time(), 0.0, 1e-4, "reduced_motion freezes EssenceWeaveLayer wave_time at 0.0")
	await get_tree().process_frame
	assert_true(weaves.last_ribbon_count() > 0, "calm static curved silk ribbons remain drawn under reduced_motion")

	# 4. Zooming back out below ESSENCE_MIN_PX_PER_TILE (sc = 12.0) fires exactly 1 clear redraw, then 0 redraw churn.
	mv.set_accessibility(false, false)
	var draws_before_zoomout: int = weaves.draw_count()
	alive.set_map_view(Vector2.ZERO, 12.0, 0.0, Vector2i(540, 360))
	await get_tree().process_frame
	assert_eq(weaves.draw_count(), draws_before_zoomout + 1, "crossing below ESSENCE_MIN_PX_PER_TILE triggers 1 clear redraw")
	assert_eq(weaves.last_ribbon_count(), 0, "ribbons cleared cleanly on zoom-out")
	assert_eq(weaves.ribbon_mesh().get_surface_count(), 0, "ArrayMesh surfaces cleared cleanly on zoom-out")
	assert_eq(motes.last_mote_count(), 0, "micro-motes cleared cleanly on zoom-out")
	var cleared_weave_draws: int = weaves.draw_count()
	for i in 4:
		alive._process(DT)
		await get_tree().process_frame
	assert_eq(weaves.draw_count(), cleared_weave_draws, "0 redraw churn after zoom-out clear")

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


func test_qi_gradient_field_and_fallback_anchor_potential_flow_uphill() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	# 1. Synthetic monotonic ramp field: density rises strictly eastward (+X) and slightly southward (+Y).
	var a_syn := _make_alive(true, false)
	var syn_w: int = 32
	var syn_h: int = 32
	var syn_den := PackedFloat32Array()
	syn_den.resize(syn_w * syn_h)
	for y in syn_h:
		for x in syn_w:
			syn_den[y * syn_w + x] = 0.40 + float(x) * 0.04 + float(y) * 0.015
	a_syn.set_qi_field(syn_w, syn_h, syn_den)
	assert_true(a_syn.has_qi_field(), "AliveLayer binds custom smoothed qi density field")
	var g_syn: Vector2 = a_syn.sample_qi_gradient(Vector2(12.5, 14.5))
	assert_true(g_syn.x > 0.03 and g_syn.y > 0.01, "synthetic gradient points strictly uphill (+X, +Y); got %s" % str(g_syn))
	var path_syn: Array[Vector2] = a_syn.trace_uphill_qi_path(
		Vector2(8.5, 12.5), Vector2(20.5, 16.5), Vector2(0.0, -1.0), 6.0, 1.0, 0.5, 0.4, 0.3, 0.5
	)
	assert_eq(path_syn.size(), 4, "uphill streamline returns cubic Bezier [p0, p1, p2, p3]")
	assert_true(
		a_syn.sample_qi_density(path_syn[3]) > a_syn.sample_qi_density(path_syn[0]) + 0.10,
		"synthetic streamline climbs strictly uphill from lower qi to higher qi"
	)
	a_syn.free()

	# 2. Fallback anchor-density potential (no ContinentGrid bound): flows uphill into stronger Dragon Vein.
	var a_fb := _make_alive(true, false)
	assert_false(a_fb.has_qi_field(), "standalone AliveLayer starts without ContinentGrid field")
	a_fb.set_essence_places([
		{"id": "p_t3", "tile": Vector2i(100, 100), "kind": "town", "rec": {"density": 1.30, "qi": {"shares": {"moc": 100.0}}}},
		{"id": "p_t4", "tile": Vector2i(116, 100), "kind": "great_seat", "rec": {"density": 2.15, "qi": {"shares": {"tho": 100.0}}}},
	])
	# West of T3: gradient points east toward higher qi.
	var g_west: Vector2 = a_fb.sample_qi_gradient(Vector2(92.5, 100.5))
	assert_true(g_west.x > 0.02, "fallback gradient west of T3 points east uphill (got %s)" % str(g_west))
	# Midpoint between weaker T3 (100,100) and stronger T4 (116,100): gradient points east toward stronger T4 Dragon Vein.
	var g_mid: Vector2 = a_fb.sample_qi_gradient(Vector2(108.5, 100.5))
	assert_true(g_mid.x > 0.01, "fallback gradient between T3 and stronger T4 points toward T4 Dragon Vein (got %s)" % str(g_mid))
	var path_fb: Array[Vector2] = a_fb.trace_uphill_qi_path(
		Vector2(91.5, 102.5), Vector2(100.5, 100.5), Vector2(0.0, -1.0), 6.0, 1.0, 0.5, 0.5, 0.3, 0.5
	)
	assert_true(
		a_fb.sample_qi_density(path_fb[3]) >= a_fb.sample_qi_density(path_fb[0]),
		"fallback streamline climbs uphill toward higher-qi anchor"
	)
	# Right on T4 summit (`|grad| -> 0`): produces a valid non-degenerate coiling swirl without crashing.
	var path_peak: Array[Vector2] = a_fb.trace_uphill_qi_path(
		Vector2(116.5, 100.5), Vector2(116.5, 100.5), Vector2(0.5, -0.86), 5.0, 1.0, 0.5, 0.5, 0.7, 0.5
	)
	assert_true(path_peak[0].distance_to(path_peak[3]) > 0.4, "summit stream coils gracefully with non-zero span")
	a_fb.free()

	# 3. Real ContinentGrid cached qi density field wired via MapView: climbs uphill into Thiên Xu Tông Dragon Vein.
	var gd := game_data()
	var grid: ContinentGrid = ContinentGrid.from_continent(gd)
	if grid.has_qi():
		var qf: Dictionary = TerrainView.build_qi_density_field(grid)
		assert_false(qf.is_empty(), "TerrainView.build_qi_density_field builds cached smooth continent field")
		assert_eq(int(qf["width"]), grid.width)
		assert_eq(int(qf["height"]), grid.height)
		var den_arr: PackedFloat32Array = qf["density_field"] as PackedFloat32Array
		assert_eq(den_arr.size(), grid.width * grid.height)

		var mv := _make_map_view(false, false)
		add_child(mv)
		var alive: AliveLayer = mv.alive_layer()
		assert_true(alive != null and alive.has_qi_field(), "MapView wires smoothed ContinentGrid qi field into AliveLayer")
		var peak_tile := Vector2(281.5, 182.5)
		var peak_den: float = alive.sample_qi_density(peak_tile)
		# Sample lower-qi plains/foothills to the east of Thiên Xu Tông's mountain spine; density must rise uphill.
		var foothill_tile := Vector2(292.5, 182.5)
		var foothill_den: float = alive.sample_qi_density(foothill_tile)
		assert_true(peak_den > foothill_den + 0.15, "Thiên Xu Tông spine (%.3f) has higher qi than eastern foothills (%.3f)" % [peak_den, foothill_den])
		var g_real: Vector2 = alive.sample_qi_gradient(foothill_tile)
		assert_true(g_real.length() > 0.005, "real continent qi field has non-trivial smooth foothill gradient")
		var step_up_den: float = alive.sample_qi_density(foothill_tile + g_real.normalized() * 2.0)
		assert_true(step_up_den > foothill_den, "stepping along real continent qi gradient strictly increases qi density")
		var path_real: Array[Vector2] = alive.trace_uphill_qi_path(
			foothill_tile, peak_tile, Vector2(0.5, -0.86), 7.2, 1.0, 0.5, 0.45, 0.35, 0.5
		)
		assert_true(
			alive.sample_qi_density(path_real[3]) >= alive.sample_qi_density(path_real[0]),
			"real continent streamline climbs uphill from lower-qi foothills toward higher-qi spine"
		)
		remove_child(mv)
		mv.free()

	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "qi gradient verification leaves 0 orphan nodes")
