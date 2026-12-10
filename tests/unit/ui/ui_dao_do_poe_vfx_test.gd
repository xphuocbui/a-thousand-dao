extends DaoTestSuite
## Unit tests for Non-Combat VFX Polish #8 — PoE-Style Hand-Painted Đạo Đồ Star-Node Awakening &
## 60-Halo Constellation Bloom across [DaoDoCanvas] and [WayGraphView]:
## - 60/60 `assets/data/dao_do_halos.json` paths verified in ResourceLoader + lazy viewport-culled loading;
## - Deterministic `resolve_node_halo_path()` across 11/11 Starts, 43/43 Keystones, 5/5 Border Hybrids,
##   all 19/19 Notable stat families, area fallbacks, and `""` for small/road nodes;
## - Deterministic `resolve_cluster_halo_path()` across all 19/19 Mastery groups;
## - True additive layering (`CosmicSkyBg` -> `PoeHaloLayer` ADD -> `DaoDoCanvas` -> `AwakeningBurstLayer` ADD),
##   all `MOUSE_FILTER_IGNORE`;
## - Awakening shockwave + travelling edge-pulse lifecycle, diff auto-triggering (zero spurious bursts on
##   initial load), fixed ring-buffer caps, `reduced_motion` gating, and `0` orphan nodes on teardown;
## - `WayGraphView` parity halos, awakening pulse lifecycle, `reduced_motion`, and `0` orphans.

static var _gd: GameData
static var _tree: DaoDoTree


static func _data() -> GameData:
	if _gd == null:
		_gd = TestFixtures.game_data()
		_tree = TestFixtures.tree()
	return _gd


func _make_canvas() -> DaoDoCanvas:
	_data()
	var c := DaoDoCanvas.new()
	c.families = _gd.file("ui_windows").get("dao_do", {}).get("families", {})
	c.size = Vector2(1280, 720)
	add_child(c)
	c.setup(_tree)
	return c


func test_halo_catalog_loads_60_verified_webp_paths_and_lazy_caches_on_demand() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	DaoDoCanvas.clear_halo_texture_cache()
	var c := _make_canvas()
	var cat: Dictionary = c.halo_catalog()
	assert_eq(int(cat.get("schema_version", 0)), 1, "dao_do_halos.json schema_version == 1")
	assert_eq(DaoDoCanvas.loaded_halo_texture_count(), 0, "setup(tree) does not preload all 60 halo textures upfront")

	var unique_paths: Dictionary = {}
	var pulse_path: String = str(cat.get("awakening_pulse", ""))
	assert_true(pulse_path != "", "awakening_pulse path present")
	unique_paths[pulse_path] = true
	for sec in ["by_node_id", "by_mastery_group", "by_border_area", "notable_by_stat_family", "by_area_fallback"]:
		var tbl: Dictionary = cat.get(sec, {}) as Dictionary
		assert_false(tbl.is_empty(), "section %s non-empty" % sec)
		for k in tbl:
			unique_paths[str(tbl[k])] = true

	assert_eq(unique_paths.size(), 60, "catalog references all 60/60 unique .webp halo textures")
	for p in unique_paths:
		assert_true(ResourceLoader.exists(str(p)), "ResourceLoader finds halo texture: %s" % str(p))

	# Zoomed in on one allocated Start node -> draws and lazily loads strictly a tiny subset (far < 60)
	var start_id: int = int(_tree.starts.values()[0])
	c.set_state([start_id], [], [])
	c.centre_on(start_id, 24.0)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(c.drawn_halos >= 1, "allocated Start renders its PoE painted halo (%d)" % c.drawn_halos)
	assert_true(
		DaoDoCanvas.loaded_halo_texture_count() >= 1 and DaoDoCanvas.loaded_halo_texture_count() <= 4,
		"lazy viewport-culled cache loaded only visible halo textures (%d)" % DaoDoCanvas.loaded_halo_texture_count()
	)

	remove_child(c)
	c.free()
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "DaoDoCanvas teardown leaves 0 orphans")


func test_cluster_halo_requires_committed_mastery_point() -> void:
	var c := _make_canvas()
	var notable_id: int = -1
	var cid: int = -1
	for raw_id in _tree.nodes:
		var nd: Dictionary = _tree.nodes[raw_id]
		if str(nd.get("kind", "")) != "notable":
			continue
		var nid: int = int(nd["id"])
		var cand_cid: int = c.node_cluster_id(nid)
		if cand_cid >= 0 and c.mastery_sigil_group(cand_cid) != "":
			notable_id = nid
			cid = cand_cid
			break
	assert_true(notable_id >= 0 and cid >= 0, "found a notable belonging to a valid Mastery cluster")

	# 1. Allocating only the notable (no committed Mastery) draws the notable's own halo, NOT the cluster halo.
	c.set_state([notable_id], [], [])
	c.set_mastery_state([cid], {}, {}, 1)
	c.centre_on(notable_id, 24.0)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(
		c.drawn_halos,
		1,
		"allocating a notable without committed Mastery draws only the notable halo (drawn_halos == 1)"
	)

	# 2. Committing a Mastery point to that cluster draws the Cluster Halo in addition to the notable halo.
	c.set_mastery_state([cid], {str(cid): "test_mastery"}, {}, 0)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(
		c.drawn_halos,
		2,
		"committing a Mastery point to the cluster draws its Cluster Halo (drawn_halos == 2)"
	)

	# 3. _has_animated_halos() tracks _mastery_committed when no node halos are open.
	c.set_state([], [], [])
	c.set_mastery_state([cid], {}, {}, 1)
	assert_false(c._has_animated_halos(), "uncommitted cluster with no open node halos has no animated halos")
	c.set_mastery_state([cid], {str(cid): "test_mastery"}, {}, 0)
	assert_true(c._has_animated_halos(), "committed cluster keeps _has_animated_halos() true")

	remove_child(c)
	c.free()


func test_deterministic_node_and_cluster_halo_resolution_covers_all_categories() -> void:
	var c := _make_canvas()
	var cat: Dictionary = c.halo_catalog()
	var by_id: Dictionary = cat["by_node_id"] as Dictionary
	var by_border: Dictionary = cat["by_border_area"] as Dictionary
	var by_fam: Dictionary = cat["notable_by_stat_family"] as Dictionary
	var by_group: Dictionary = cat["by_mastery_group"] as Dictionary

	var start_hits: int = 0
	var keystone_hits: int = 0
	var border_hits: Dictionary = {}
	var fam_hits: Dictionary = {}
	var fallback_hits: int = 0
	var small_road_checked: int = 0

	for raw_id in _tree.nodes:
		var nd: Dictionary = _tree.nodes[raw_id]
		var kind: String = str(nd.get("kind", "small"))
		var path: String = c.resolve_node_halo_path(nd)
		if kind == "start":
			assert_eq(path, str(by_id.get(str(nd["id"]), "")), "Start #%d matches by_node_id" % int(nd["id"]))
			assert_true(path != "")
			start_hits += 1
		elif kind == "keystone":
			assert_eq(path, str(by_id.get(str(nd["id"]), "")), "Keystone #%d matches by_node_id" % int(nd["id"]))
			assert_true(path != "")
			keystone_hits += 1
		elif kind == "notable":
			assert_true(path != "", "Notable #%d resolves non-empty halo path" % int(nd["id"]))
			var area: String = str(nd.get("area", "exact"))
			if area.begins_with("border:"):
				assert_eq(path, str(by_border.get(area, "")), "Border notable #%d matches %s" % [int(nd["id"]), area])
				border_hits[area] = true
			else:
				var fam: String = c.classify_notable_stat_family(nd)
				if fam != "":
					assert_eq(path, str(by_fam.get(fam, "")), "Notable #%d matches stat family %s" % [int(nd["id"]), fam])
					fam_hits[fam] = true
				else:
					fallback_hits += 1
		else:
			assert_eq(path, "", "%s node #%d returns empty halo path" % [kind, int(nd["id"])])
			small_road_checked += 1

	assert_eq(start_hits, 11, "all 11/11 Starts covered")
	assert_eq(keystone_hits, 58, "all 58/58 Keystones covered")
	assert_eq(border_hits.size(), 5, "all 5/5 Border Hybrids covered")
	assert_eq(fam_hits.size(), 19, "all 19/19 Notable Stat Families covered")
	assert_true(fallback_hits >= 1, "notables without mods fall back cleanly to by_area_fallback")
	assert_true(small_road_checked > 5000, "small & road nodes verified clean (%d)" % small_road_checked)

	# All 19/19 Mastery groups covered via resolve_cluster_halo_path()
	var seen_groups: Dictionary = {}
	for cid in DaoDoMastery.non_keystone_clusters(_tree):
		var gid: String = c.mastery_sigil_group(cid)
		if gid == "":
			continue
		var cpath: String = c.resolve_cluster_halo_path(cid)
		assert_eq(cpath, str(by_group.get(gid, "")), "Cluster %d group %s matches by_mastery_group" % [cid, gid])
		assert_true(cpath != "")
		seen_groups[gid] = true
	assert_eq(seen_groups.size(), 19, "all 19/19 Mastery Groups covered")

	remove_child(c)
	c.free()


func test_layer_stack_order_additive_materials_and_mouse_filter_ignore() -> void:
	var c := _make_canvas()
	var sky: Control = c.find_child("CosmicSkyBg", false, false) as Control
	var halo: Control = c.find_child("PoeHaloLayer", false, false) as Control
	var burst: Control = c.find_child("AwakeningBurstLayer", false, false) as Control
	assert_true(sky != null and halo != null and burst != null, "all 3 VFX child layers mounted")
	assert_true(sky.show_behind_parent, "CosmicSkyBg draws behind parent")
	assert_true(halo.show_behind_parent, "PoeHaloLayer draws behind parent icons")
	assert_false(burst.show_behind_parent, "AwakeningBurstLayer draws above parent icons")
	assert_true(sky.get_index() < halo.get_index(), "CosmicSkyBg draws before PoeHaloLayer")
	for layer in [sky, halo, burst]:
		assert_eq(layer.mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s ignores mouse input" % layer.name)
		assert_eq(layer.tooltip_text, "", "%s has no built-in tooltip_text" % layer.name)
	assert_true(
		halo.material is CanvasItemMaterial and (halo.material as CanvasItemMaterial).blend_mode == CanvasItemMaterial.BLEND_MODE_ADD,
		"PoeHaloLayer uses BLEND_MODE_ADD"
	)
	assert_true(
		burst.material is CanvasItemMaterial and (burst.material as CanvasItemMaterial).blend_mode == CanvasItemMaterial.BLEND_MODE_ADD,
		"AwakeningBurstLayer uses BLEND_MODE_ADD"
	)
	remove_child(c)
	c.free()


func test_awakening_burst_edge_pulse_lifecycle_auto_trigger_reduced_motion_and_zero_orphans() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var c := _make_canvas()
	var start_id: int = int(_tree.starts.values()[0])
	var nbrs: Array = _tree.neighbors(start_id)
	assert_false(nbrs.is_empty(), "Start node has at least one neighbor")
	var nb_id: int = int(nbrs[0])

	# 1. Initial set_state & set_mastery_state seed cleanly without spurious bursts
	c.set_state([start_id], [nb_id], [])
	c.set_mastery_state([], {}, {}, 2)
	assert_eq(c.active_burst_count(), 0, "initial set_state fires 0 spurious bursts")
	assert_eq(c.active_edge_pulse_count(), 0, "initial set_state fires 0 spurious edge pulses")

	# 2. Newly allocated node auto-triggers awakening shockwave + incoming molten-gold edge pulse
	c.set_state([start_id, nb_id], [], [])
	assert_eq(c.active_burst_count(), 1, "newly allocated node triggers 1 awakening burst")
	assert_true(c.active_edge_pulse_count() >= 1, "newly lit edge triggers incoming molten-gold comet pulse")
	assert_true(c.is_processing(), "active burst keeps _process running")

	# 3. Newly committed Cluster Mastery auto-triggers grand mastery awakening burst
	var cid: int = int(DaoDoMastery.non_keystone_clusters(_tree)[0])
	c.set_mastery_state([cid], {str(cid): "test_mastery"}, {}, 1)
	assert_eq(c.active_burst_count(), 2, "newly claimed Mastery adds grand awakening burst")

	# 4. Ring-buffer caps hold under rapid burst spam (<= 16 bursts, <= 32 edge pulses)
	for _i in 24:
		c.trigger_node_awakening(nb_id)
	assert_true(c.active_burst_count() <= DaoDoCanvas.MAX_BURSTS, "burst ring buffer capped <= %d" % DaoDoCanvas.MAX_BURSTS)
	assert_true(c.active_edge_pulse_count() <= DaoDoCanvas.MAX_EDGE_PULSES, "edge pulse buffer capped <= %d" % DaoDoCanvas.MAX_EDGE_PULSES)

	# 5. Advancing _process auto-expires all bursts and edge pulses
	c._process(1.2)
	assert_eq(c.active_burst_count(), 0, "bursts auto-expire after duration")
	assert_eq(c.active_edge_pulse_count(), 0, "edge pulses auto-expire after duration")

	# 6. Reduced-motion mode: collapses awakening to calm static glow with 0 edge pulses & stops processing
	c.set_accessibility(true, false)
	assert_false(c.is_processing(), "reduced_motion stops continuous halo animation when no bursts active")
	c.trigger_node_awakening(nb_id)
	assert_eq(c.active_burst_count(), 1, "reduced_motion still shows subtle static glow")
	assert_eq(c.active_edge_pulse_count(), 0, "reduced_motion suppresses travelling edge streaks")
	c._process(0.40)
	assert_eq(c.active_burst_count(), 0, "reduced_motion glow expires cleanly")
	assert_false(c.is_processing(), "reduced_motion stops _process once static glow expires")

	# 7. reset_vfx_state re-arms seed guard so save reload fires 0 spurious bursts
	c.set_accessibility(false, false)
	c.reset_vfx_state()
	c.set_state([start_id, nb_id], [], [])
	assert_eq(c.active_burst_count(), 0, "post-reset load fires 0 spurious bursts")

	remove_child(c)
	c.free()
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "awakening VFX lifecycle leaves 0 orphans")


func test_way_graph_view_poe_halos_awakening_pulse_reduced_motion_and_zero_orphans() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var wgv := WayGraphView.new()
	wgv.size = Vector2(1200, 720)
	add_child(wgv)

	var way_v := {
		"points": 10,
		"node_cost": 2,
		"realm": 1,
		"glimpse_realm_min": 1,
		"can_glimpse": false,
		"ways": [
			{
				"id": "kiem",
				"name": "Kiếm Đạo",
				"title": "Way of the Sword",
				"gloss": "Edge & Clarity",
				"summary": "Sword cultivation",
				"state": "glimpsed",
				"accent": "#C8D6E5",
				"start_id": 0,
				"open_nodes": [0],
				"points_spent": 0,
				"facets": [{"id": "edge", "name": "Phong", "gloss": "Sharpness"}],
				"nodes": [
					{"id": 0, "x": 0.0, "y": 0.0, "kind": "start", "facet": "root", "name": "Start", "open": true},
					{"id": 1, "x": 3.0, "y": 0.0, "kind": "notable", "facet": "edge", "name": "Sharp Edge", "open": false},
					{"id": 2, "x": 6.0, "y": 0.0, "kind": "capstone", "facet": "edge", "name": "One Sword", "open": false},
				],
				"edges": [[0, 1], [1, 2]],
			}
		],
	}

	# Initial set_view seeds without spurious bursts
	wgv.set_view(way_v, false)
	await get_tree().process_frame
	assert_eq(wgv.active_awakening_count(), 0, "initial Way set_view fires 0 spurious bursts")

	# Verify Way canvas additive layers & MOUSE_FILTER_IGNORE
	var wcan: Control = wgv.graph_canvas()
	var wsky: Control = wcan.find_child("WaySkyBg", false, false) as Control
	var whalo: Control = wcan.find_child("WayHaloLayer", false, false) as Control
	var wburst: Control = wcan.find_child("WayBurstLayer", false, false) as Control
	assert_true(wsky != null and whalo != null and wburst != null, "WayGraphView mounts 3 VFX layers")
	for wl in [wsky, whalo, wburst]:
		assert_eq(wl.mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s ignores mouse" % wl.name)
	assert_true(int(wcan.get("drawn_halos")) >= 1, "allocated Way start draws celestial halo")

	# Allocating node #1 & #2 in updated set_view auto-triggers bursts + travelling edge pulses
	var way_v2: Dictionary = way_v.duplicate(true)
	way_v2["ways"][0]["open_nodes"] = [0, 1, 2]
	way_v2["ways"][0]["nodes"][1]["open"] = true
	way_v2["ways"][0]["nodes"][2]["open"] = true
	wgv.set_view(way_v2, false)
	assert_eq(wgv.active_awakening_count(), 2, "newly allocated Way notable & capstone trigger 2 bursts")
	assert_true(wgv.active_edge_pulse_count() >= 1, "newly lit Way edges trigger molten-gold pulses")

	# Advance _process to expire cleanly
	wcan._process(1.2)
	assert_eq(wgv.active_awakening_count(), 0, "Way bursts auto-expire")
	assert_eq(wgv.active_edge_pulse_count(), 0, "Way edge pulses auto-expire")

	# Reduced motion disables travelling edge streaks and stops processing once glow expires
	wgv.set_accessibility(true, false)
	assert_false(wcan.is_processing(), "WayGraphView reduced_motion stops continuous animation")
	wgv.trigger_way_node_awakening(2)
	assert_eq(wgv.active_awakening_count(), 1, "reduced_motion Way awakening shows static glow")
	assert_eq(wgv.active_edge_pulse_count(), 0, "reduced_motion Way awakening suppresses edge streaks")
	wcan._process(0.40)
	assert_eq(wgv.active_awakening_count(), 0)
	assert_false(wcan.is_processing(), "WayGraphView reduced_motion stops _process after static glow expires")

	wgv.reset_vfx_state()
	remove_child(wgv)
	wgv.free()
	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "WayGraphView PoE VFX leaves 0 orphans on teardown")


func test_celestial_astrolabe_sky_shader_procedural_textures_and_capability_dots() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var c := _make_canvas()

	# 1. CosmicSkyBg mounts dao_do_sky.gdshader ShaderMaterial and syncs camera & accessibility uniforms
	var sky: Control = c.find_child("CosmicSkyBg", false, false) as Control
	assert_true(sky != null, "CosmicSkyBg mounted")
	assert_true(sky.material is ShaderMaterial, "CosmicSkyBg uses ShaderMaterial")
	var sm := sky.material as ShaderMaterial
	assert_true(sm.shader != null, "CosmicSkyBg shader compiled and loaded")
	assert_eq(sm.shader.resource_path, DaoDoCanvas.SKY_SHADER_PATH, "CosmicSkyBg uses dao_do_sky.gdshader")

	var start_id: int = int(_tree.starts.values()[0])
	c.centre_on(start_id, 42.0)
	c.set_accessibility(true, true)
	await get_tree().process_frame
	var u_center: Vector2 = sm.get_shader_parameter(&"u_center") as Vector2
	var u_scale: float = float(sm.get_shader_parameter(&"u_scale"))
	var u_rm: float = float(sm.get_shader_parameter(&"u_reduced_motion"))
	var u_cb: float = float(sm.get_shader_parameter(&"u_colourblind"))
	var expected_center: Vector2 = c.view_world_rect().get_center()
	assert_true(u_center.distance_to(expected_center) < 0.01, "u_center synced to camera world center")
	assert_true(absf(u_scale - 42.0) < 0.01, "u_scale synced to 42.0 (got %.2f)" % u_scale)
	assert_eq(u_rm, 1.0, "u_reduced_motion synced to 1.0")
	assert_eq(u_cb, 1.0, "u_colourblind synced to 1.0")
	c.set_accessibility(false, false)
	assert_eq(float(sm.get_shader_parameter(&"u_reduced_motion")), 0.0, "u_reduced_motion resets to 0.0")
	assert_eq(float(sm.get_shader_parameter(&"u_colourblind")), 0.0, "u_colourblind resets to 0.0")

	# 2. Procedural soft beam & soft disc textures initialize cleanly once with smooth edge fade and 0 leaks
	var ptex: Dictionary = DaoDoCanvas.procedural_vfx_textures()
	var beam_tex: Texture2D = ptex.get("edge_beam") as Texture2D
	var disc_tex: Texture2D = ptex.get("soft_disc") as Texture2D
	assert_true(beam_tex != null and disc_tex != null, "procedural beam & disc textures created")
	assert_eq(beam_tex.get_size(), Vector2(4, 32), "edge_beam texture is 4x32")
	assert_eq(disc_tex.get_size(), Vector2(64, 64), "soft_disc texture is 64x64")
	var beam_img: Image = beam_tex.get_image()
	assert_true(beam_img.get_pixel(2, 16).a > 0.90, "beam center is luminous")
	assert_true(beam_img.get_pixel(2, 0).a < 0.15, "beam outer edge tapers smoothly")
	var disc_img: Image = disc_tex.get_image()
	assert_true(disc_img.get_pixel(32, 32).a > 0.90, "soft disc center is luminous")
	assert_eq(disc_img.get_pixel(0, 0).a, 0.0, "soft disc corners are fully transparent")

	# 3. Capability nodes resolve distinct jade-teal far-zoom dot color & refined 1.30x visual spread hierarchy
	assert_true(absf(DaoDoCanvas.VISUAL_SPREAD - 1.30) < 0.001, "VISUAL_SPREAD == 1.30")
	assert_true(absf(c.icons_from - 11.7) < 0.001, "icons_from scaled to 11.7 (got %.2f)" % c.icons_from)
	var cap_id: int = -1
	var notable_id: int = -1
	var small_id: int = -1
	var road_id: int = -1
	var keystone_id: int = -1
	for raw_id in _tree.nodes:
		var nd: Dictionary = _tree.nodes[raw_id]
		var nk: String = str(nd.get("kind", ""))
		if cap_id < 0 and int(nd.get("cap", 0)) > 0:
			cap_id = int(nd["id"])
		elif notable_id < 0 and nk == "notable" and int(nd.get("cap", 0)) == 0:
			notable_id = int(nd["id"])
		elif small_id < 0 and nk == "small" and int(nd.get("cap", 0)) == 0:
			small_id = int(nd["id"])
		elif road_id < 0 and nk == "road":
			road_id = int(nd["id"])
		elif keystone_id < 0 and nk == "keystone":
			keystone_id = int(nd["id"])
		if cap_id >= 0 and notable_id >= 0 and small_id >= 0 and road_id >= 0 and keystone_id >= 0:
			break
	assert_true(cap_id >= 0 and notable_id >= 0 and small_id >= 0 and road_id >= 0 and keystone_id >= 0, "found all node kinds")
	var cap_style: Dictionary = c.dot_style_for_node(cap_id)
	var not_style: Dictionary = c.dot_style_for_node(notable_id)
	var sml_style: Dictionary = c.dot_style_for_node(small_id)
	var rd_style: Dictionary = c.dot_style_for_node(road_id)
	var ks_style: Dictionary = c.dot_style_for_node(keystone_id)
	var st_style: Dictionary = c.dot_style_for_node(start_id)
	assert_true(bool(cap_style.get("is_capability", false)), "capability node flagged in _is_cap")
	assert_eq(cap_style.get("color") as Color, DaoDoCanvas.CAPABILITY_DOT_COLOUR, "capability dot uses jade-teal #5FD0B4")
	assert_eq(float(cap_style.get("min_px", 0.0)), 2.3, "capability dot min_px == 2.3")
	assert_eq(float(rd_style.get("min_px", 0.0)), 0.85, "road dot min_px == 0.85")
	assert_eq(float(sml_style.get("min_px", 0.0)), 1.05, "small dot min_px == 1.05")
	assert_eq(float(not_style.get("min_px", 0.0)), 2.1, "notable dot min_px == 2.1")
	assert_eq(float(ks_style.get("min_px", 0.0)), 3.2, "keystone dot min_px == 3.2")
	assert_eq(float(st_style.get("min_px", 0.0)), 3.8, "start dot min_px == 3.8")
	assert_true((cap_style.get("color") as Color) != (not_style.get("color") as Color), "capability dot color distinct from regular notable")

	# 4. Exercise whole-tree fit & watermark draw path cleanly
	c.fit()
	await get_tree().process_frame
	assert_true(c.drawn_nodes > 5000, "whole-tree fit draws all constellation dots (%d)" % c.drawn_nodes)

	remove_child(c)
	c.free()
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "Celestial Astrolabe sky & procedural textures leave 0 orphans")


func test_edge_styles_motif_arcs_gate_crossings_and_set_gate_open_redraw_discipline() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var c := _make_canvas()

	# 1. assets/data/dao_do_edge_styles.json loads >= 1,750 colored motif edges and >= 5,500 curved arcs
	var estyles: Dictionary = c.load_edge_styles()
	assert_eq(int(estyles.get("schema_version", 0)), 1, "dao_do_edge_styles.json schema_version == 1")
	var colors_tbl: Dictionary = estyles.get("colors", {}) as Dictionary
	var arcs_tbl: Dictionary = estyles.get("arcs", {}) as Dictionary
	assert_true(colors_tbl.size() >= 1750, "edge styles catalog has >= 1750 colored motif edges (%d)" % colors_tbl.size())
	assert_true(arcs_tbl.size() >= 5500, "edge styles catalog has >= 5500 curved arcs (%d)" % arcs_tbl.size())

	# Precomputed per-edge arrays align with _edge_ids and contain the expected motifs & arcs
	var curved_count: int = 0
	var motif_count: int = 0
	for ei in c._edge_arc_pts.size():
		if c._edge_arc_pts[ei] != null:
			curved_count += 1
		if c._edge_motif_hex[ei] != "":
			motif_count += 1
	assert_true(motif_count >= 1750, "precomputed motif edges >= 1750 (%d)" % motif_count)
	assert_true(curved_count >= 5500, "precomputed curved arcs >= 5500 (%d)" % curved_count)

	# 2. Exact 18 Chaos Gate boundary-crossing edges on the v5 map
	assert_eq(c._gate_crossing_edges.size(), 18, "v5 map has exactly 18 Chaos Gate crossing edges")
	assert_eq(c.gate_crossing_edge_count(), 18, "gate_crossing_edge_count() == 18")

	# 3. set_gate_open(true/false) syncs u_gate_open on CosmicSkyBg and redraws ONLY on change
	var sky: Control = c.find_child("CosmicSkyBg", false, false) as Control
	var sm := sky.material as ShaderMaterial
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(c.is_gate_open(), "gate starts closed")
	assert_eq(float(sm.get_shader_parameter(&"u_gate_open")), 0.0, "u_gate_open starts at 0.0")

	var draws_before: int = c.draws
	c.set_gate_open(false)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(c.draws, draws_before, "set_gate_open(false) when already false does not trigger a redraw")

	c.set_gate_open(true)
	await get_tree().process_frame
	assert_true(c.is_gate_open(), "gate flips to open")
	assert_eq(float(sm.get_shader_parameter(&"u_gate_open")), 1.0, "u_gate_open updates to 1.0")
	assert_eq(c.draws, draws_before + 1, "set_gate_open(true) redraws exactly once")

	c.set_gate_open(true)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(c.draws, draws_before + 1, "repeated set_gate_open(true) does not trigger another redraw")

	c.set_gate_open(false)
	await get_tree().process_frame
	assert_false(c.is_gate_open(), "gate flips back to closed")
	assert_eq(float(sm.get_shader_parameter(&"u_gate_open")), 0.0, "u_gate_open updates back to 0.0")
	assert_eq(c.draws, draws_before + 2, "set_gate_open(false) redraws exactly once")

	remove_child(c)
	c.free()
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "edge styles & gate open test leaves 0 orphans")


func test_pan_skips_static_cache_rebuild_spatial_node_at_and_zero_orphans() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var c := _make_canvas()
	var icons_path: String = str(_gd.file("ui_windows").get("dao_do", {}).get("icons", "res://assets/icons/dao_do/game/icons.json"))
	assert_eq(c.load_icons(icons_path), c.node_count(), "icons loaded for icon-zoom pan test")

	# 1. Far-zoom fit(): initial draw builds static caches; pan() increments draws by 1 with 0 static rebuilds
	c.fit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(c.static_rebuilds >= 1, "initial draw builds static geometry caches (%d)" % c.static_rebuilds)
	var rebuilds_fit: int = c.static_rebuilds
	var draws_fit: int = c.draws
	c.pan(Vector2(24.0, -16.0))
	await get_tree().process_frame
	assert_eq(c.draws, draws_fit + 1, "far-zoom pan() redraws once")
	assert_eq(c.static_rebuilds, rebuilds_fit, "far-zoom pan() triggers 0 static cache rebuilds")

	# 2. Icon-zoom (scale = 18.0): zoom rebuilds for new scale, then consecutive pans trigger 0 static rebuilds
	var start_id: int = int(_tree.starts.values()[0])
	c.centre_on(start_id, 18.0)
	await get_tree().process_frame
	await get_tree().process_frame
	var rebuilds_icon: int = c.static_rebuilds
	var draws_icon: int = c.draws
	assert_true(rebuilds_icon > rebuilds_fit, "zooming into icon mode updates static geometry once")
	for step in 3:
		c.pan(Vector2(12.0 * float(step + 1), -8.0))
		await get_tree().process_frame
	assert_eq(c.draws, draws_icon + 3, "3 icon-zoom pans redraw exactly 3 times")
	assert_eq(c.static_rebuilds, rebuilds_icon, "icon-zoom pan() triggers 0 static cache rebuilds")

	# 3. Spatial hash node_at() returns exact expected node IDs on Start, Notable, Keystone, and Small nodes
	var samples: Dictionary = {}
	for raw_id in _tree.nodes:
		var nd: Dictionary = _tree.nodes[raw_id]
		var nk: String = str(nd.get("kind", ""))
		if nk in ["start", "notable", "keystone", "small"] and not samples.has(nk):
			samples[nk] = int(nd["id"])
		if samples.size() == 4:
			break
	assert_eq(samples.size(), 4, "found Start, Notable, Keystone, and Small sample nodes")
	for nk in samples:
		var target_id: int = int(samples[nk])
		c.centre_on(target_id, 28.0)
		var sp: Vector2 = c.screen_pos_of(target_id)
		assert_eq(c.node_at(sp), target_id, "spatial node_at() hits exact %s node #%d at icon zoom" % [nk, target_id])
		# Also verify far-zoom dot hit testing via spatial grid
		c.fit()
		var sp_far: Vector2 = c.screen_pos_of(target_id)
		var hit_far: int = c.node_at(sp_far, 3.0)
		assert_true(hit_far >= 0, "spatial node_at() hits node at far zoom for %s #%d (got %d)" % [nk, target_id, hit_far])
	c.centre_on(start_id, 54.0)
	assert_eq(c.node_at(Vector2(-5000.0, -5000.0)), -1, "spatial node_at() returns -1 in empty void")

	remove_child(c)
	c.free()
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "static cache & spatial grid test leaves 0 orphans")
