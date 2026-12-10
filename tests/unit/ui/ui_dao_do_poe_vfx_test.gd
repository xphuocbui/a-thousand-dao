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
