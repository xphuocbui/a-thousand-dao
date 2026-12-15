extends DaoTestSuite
## Unit tests for NpcTravelCostMatrix (EPIC-NA-01 Story 3.0; ADR-0017 Decision 5.3;
## design/gdd/npc-agency-and-arcs.md #51 Formula C; design/gdd/travel-map.md Formula D).


const Matrix := preload("res://src/gameplay/world/npc_travel_cost_matrix.gd")


func after_test() -> void:
	Matrix.clear_cache()
	super.after_test()


func _make_custom_gd(map_version_override: String = "", road_speed_override: float = -1.0) -> GameData:
	var gd_base := game_data()
	var reg := DataRegistry.new()
	var cont: Dictionary = (gd_base.file(Matrix.CONTINENT_FILE) as Dictionary).duplicate(true)
	var travel: Dictionary = (gd_base.file(Matrix.TRAVEL_RULES_FILE) as Dictionary).duplicate(true)
	if map_version_override != "":
		cont["map_version"] = map_version_override
	if road_speed_override > 0.0:
		(travel["speed"] as Dictionary)["road"] = road_speed_override
	reg.set_file(Matrix.CONTINENT_FILE, cont)
	reg.set_file(Matrix.TRAVEL_RULES_FILE, travel)
	var gd := GameData.new()
	gd.setup(reg)
	return gd


func test_compact_hybrid_counts_and_memory_footprint() -> void:
	Matrix.clear_cache()
	var gd := game_data()
	var m: Matrix = Matrix.get_or_build(gd)
	var st: Dictionary = m.stats()

	print(
		"NpcTravelCostMatrix stats: place_count=%d hub_count=%d feeder_count=%d matrix_bytes=%d feeder_bytes=%d total_bytes=%d build_ms=%.2f"
		% [
			int(st.place_count),
			int(st.hub_count),
			int(st.feeder_count),
			int(st.matrix_bytes),
			int(st.feeder_bytes),
			int(st.total_bytes),
			float(st.build_ms),
		]
	)

	assert_eq(int(st.place_count), 1494, "all 1,494 named continent places indexed")
	assert_eq(int(st.hub_count), 654, "all 654 on-network hub places indexed")
	assert_eq(int(st.feeder_count), 840, "all 840 off-network feeder places indexed")
	assert_eq(int(st.hub_count) + int(st.feeder_count), int(st.place_count), "hubs + feeders == places")
	assert_eq(m.hub_cost_matrix.size(), 654 * 654, "hub_cost_matrix is H x H PackedFloat32Array")
	assert_eq(m.hub_next_hop.size(), 654 * 654, "hub_next_hop is H x H PackedInt32Array")
	assert_eq(int(st.matrix_bytes), 654 * 654 * 4 * 2, "matrix_bytes == 2 x 654^2 x 4 B (~3.26 MiB)")
	assert_true(int(st.feeder_bytes) < 32 * 1024, "feeder arrays stay under 32 KiB (%d B)" % int(st.feeder_bytes))
	assert_eq(int(st.flight_matrix_bytes), 0, "0 B matrix RAM for flight mode_band 1..4")
	assert_eq(int(st.total_bytes), m.memory_bytes(), "stats.total_bytes matches memory_bytes()")
	assert_true(
		int(st.total_bytes) <= 4 * 1024 * 1024,
		"compact hybrid footprint <= 4.0 MiB (actual: %d B)" % int(st.total_bytes)
	)
	assert_true(m.build_time_ms() >= 0.0, "build_time_ms is non-negative")
	assert_true(str(st.cache_key).begins_with(str(gd.file("world_continent").get("map_version", ""))), "cache key starts with map_version")


func test_static_cache_hit_and_invalidation_on_map_version_or_travel_rules() -> void:
	Matrix.clear_cache()
	var gd := game_data()
	var m1: Matrix = Matrix.get_or_build(gd)

	var t0: int = Time.get_ticks_usec()
	var m2: Matrix = Matrix.get_or_build(gd)
	var hit_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	assert_eq(m1, m2, "cache hit returns exact same NpcTravelCostMatrix instance")
	assert_true(hit_ms < 1.0, "cache hit runs in < 1 ms (actual: %.4f ms)" % hit_ms)

	# Changing map_version yields a different cache key and new instance.
	var gd_v2 := _make_custom_gd("test_map_version_v2")
	var k1: String = Matrix.compute_cache_key(gd)
	var k2: String = Matrix.compute_cache_key(gd_v2)
	assert_true(k1 != k2, "different map_version produces distinct cache key")
	var m_v2: Matrix = Matrix.get_or_build(gd_v2)
	assert_true(m1 != m_v2, "different map_version does not alias original cached matrix")

	# Changing travel_rules (e.g. speed.road) invalidates cache key and changes road cost.
	var gd_fast_road := _make_custom_gd("", 108.0)
	var k3: String = Matrix.compute_cache_key(gd_fast_road)
	assert_true(k1 != k3, "different travel_rules produces distinct cache key")
	var m_fast: Matrix = Matrix.get_or_build(gd_fast_road)
	assert_true(m1 != m_fast, "different travel_rules builds distinct matrix")

	# Find a pure road route (kind == "road") and confirm doubling speed.road halves its cost.
	var cd := ContinentData.from_game_data(gd)
	var road_rt: Dictionary = {}
	for rt in cd.routes:
		if str(rt.kind) == "road":
			road_rt = rt
			break
	assert_false(road_rt.is_empty(), "shipped continent has road routes")
	var id_a: String = m1.place_id_for_continent_id(int(road_rt.a))
	var id_b: String = m1.place_id_for_continent_id(int(road_rt.b))
	var c_base: float = m1.cost_seasons(id_a, id_b, 0, INF)
	var c_fast: float = m_fast.cost_seasons(id_a, id_b, 0, INF)
	assert_near(c_fast, c_base * 0.5, 1e-4, "doubling travel_rules.speed.road halves road route cost")


func test_world_db_crosswalk_canonical_and_custom_place_ids() -> void:
	Matrix.clear_cache()
	var gd := game_data()
	var m_null: Matrix = Matrix.get_or_build(gd, null)

	# Build a lightweight canonical WorldDB matching WorldBuilder's sorted continent_id insertion.
	var db_canon := WorldDB.new()
	var cd := ContinentData.from_game_data(gd)
	var cids: Array = cd.places.keys()
	cids.sort()
	for cid in cids:
		db_canon.add("places", {"continent_id": int(cid), "name": str(cd.places[cid].name)})
	var m_canon: Matrix = Matrix.get_or_build(gd, db_canon)
	assert_eq(m_null, m_canon, "canonical WorldDB reuses exact cached NpcTravelCostMatrix instance")

	# Build a custom-ID WorldDB mapping continent_ids to custom string IDs.
	var db_custom := WorldDB.new()
	db_custom.add("places", {"id": "l_alpha", "continent_id": 1, "name": "Alpha"})
	db_custom.add("places", {"id": "l_beta", "continent_id": 45, "name": "Beta"})
	var m_custom: Matrix = Matrix.get_or_build(gd, db_custom)
	assert_true(m_custom.has_place("l_alpha"), "custom place_id registered")
	assert_eq(m_custom.continent_id_for_place_id("l_alpha"), 1, "reverse crosswalk l_alpha -> 1")
	assert_eq(m_custom.place_id_for_continent_id(45), "l_beta", "forward crosswalk 45 -> l_beta")
	assert_near(
		m_custom.cost_seasons("l_alpha", "l_beta", 0),
		m_null.cost_seasons(m_null.place_id_for_continent_id(1), m_null.place_id_for_continent_id(45), 0),
		1e-5,
		"custom crosswalk shares exact precomputed costs"
	)


func test_per_edge_continent_data_trip_seasons_and_feeder_parity() -> void:
	var gd := game_data()
	var m: Matrix = Matrix.get_or_build(gd)
	var cd := ContinentData.from_game_data(gd)
	var travel: Dictionary = gd.file("travel_rules")

	var lane_count: int = 0
	var exact_lane_verified: int = 0
	var exact_road_verified: int = 0
	var exact_trunk_verified: int = 0
	var exact_track_verified: int = 0

	for rt in cd.routes:
		var a_id: String = m.place_id_for_continent_id(int(rt.a))
		var b_id: String = m.place_id_for_continent_id(int(rt.b))
		var expected_edge: float = ContinentData.trip_seasons(rt, travel)
		var actual_sp: float = m.cost_seasons(a_id, b_id, 0, INF)
		assert_true(actual_sp > 0.0, "route %d-%d has positive cost" % [int(rt.a), int(rt.b)])
		assert_true(
			actual_sp <= expected_edge + 1e-4,
			"shortest path (%f) <= direct edge trip_seasons (%f) for %d-%d" % [actual_sp, expected_edge, int(rt.a), int(rt.b)]
		)
		var kind: String = str(rt.kind)
		if kind == "lane":
			lane_count += 1
		# When direct 2-node path is shortest, cost must match ContinentData.trip_seasons 1:1.
		var wps: PackedStringArray = m.build_waypoints(a_id, b_id, 0, INF)
		if wps.size() == 2:
			# Guard against the single parallel road+lane pair (37, 72) where road is shorter than lane.
			var min_parallel: float = expected_edge
			for n_rec in cd.neighbours(int(rt.a)):
				if int(n_rec.to) == int(rt.b):
					min_parallel = minf(min_parallel, ContinentData.trip_seasons(n_rec, travel))
			if absf(expected_edge - min_parallel) < 1e-6:
				assert_near(actual_sp, expected_edge, 1e-4, "direct %s edge %d-%d matches ContinentData.trip_seasons" % [kind, int(rt.a), int(rt.b)])
				if kind == "lane":
					# Explicitly verify sea speed v_sea = 90 was used (not v_road = 54).
					assert_near(actual_sp, float(rt.cost) / 90.0, 1e-4, "sea lane uses v_sea = 90")
					exact_lane_verified += 1
				elif kind == "road":
					assert_near(actual_sp, float(rt.cost) / 54.0, 1e-4, "road uses v_road = 54")
					exact_road_verified += 1
				elif kind == "trunk":
					assert_near(actual_sp, float(rt.cost) / 54.0, 1e-4, "trunk uses v_road = 54")
					exact_trunk_verified += 1
				elif kind == "track":
					assert_near(actual_sp, float(rt.cost) / 54.0, 1e-4, "track uses v_road = 54")
					exact_track_verified += 1

	assert_eq(lane_count, 36, "all 36 sea lanes present in continent data")
	assert_true(exact_lane_verified >= 30, "verified sea lane v_sea=90 parity (%d)" % exact_lane_verified)
	assert_true(exact_road_verified > 0, "verified road v_road=54 parity")
	assert_true(exact_trunk_verified > 0, "verified trunk v_road=54 parity")
	assert_true(exact_track_verified > 0, "verified track v_road=54 parity")

	# Verify off-network feeder places use nearest hub Euclidean distance / v_wild (18.0).
	var v_wild: float = float((travel.speed as Dictionary).wilderness)
	assert_near(v_wild, 18.0, 1e-9, "travel_rules v_wild == 18")
	var checked_feeders: int = 0
	for idx in m.place_ids.size():
		if m.is_hub[idx] == 1:
			assert_eq(m.place_to_hub[idx], m.feeder_hub_idx[idx], "hub feeder_hub_idx points to self")
			assert_near(m.feeder_cost[idx], 0.0, 1e-6, "hub feeder_cost is 0.0")
			continue
		assert_eq(m.place_to_hub[idx], -1, "off-network place_to_hub is -1")
		var h: int = m.feeder_hub_idx[idx]
		assert_true(h >= 0 and h < 654, "off-network feeder_hub_idx valid")
		var hp_idx: int = m.hub_to_place[h]
		var dx: float = m.place_pos_x[idx] - m.place_pos_x[hp_idx]
		var dy: float = m.place_pos_y[idx] - m.place_pos_y[hp_idx]
		var expected_feeder: float = sqrt(dx * dx + dy * dy) / v_wild
		assert_near(m.feeder_cost[idx], expected_feeder, 1e-4, "feeder_cost == euclid / v_wild")
		if checked_feeders < 10:
			var f_id: String = m.place_ids[idx]
			var h_id: String = m.place_ids[hp_idx]
			assert_near(m.cost_seasons(f_id, h_id, 0), expected_feeder, 1e-4, "feeder -> nearest hub cost matches feeder_cost")
			checked_feeders += 1
	assert_eq(checked_feeders, 10, "verified 10 off-network feeder queries")


func test_unreachable_first_same_place_second_and_over_12_disqualified() -> void:
	var gd := game_data()
	var m: Matrix = Matrix.get_or_build(gd)

	# 1. Unreachable / unknown places tested FIRST (even when origin == dest for an unknown ID!).
	assert_eq(m.cost_seasons("l_nonexistent", "l_nonexistent", 0), Matrix.UNREACHABLE, "unknown identical ID returns UNREACHABLE, not 0.0")
	assert_eq(m.eta_seasons("l_nonexistent", "l_nonexistent", 0), Matrix.UNREACHABLE_SEASONS, "unknown identical ETA returns -1, not 0")
	assert_eq(m.cost_seasons("l1", "l_missing", 0), Matrix.UNREACHABLE, "unknown dest returns UNREACHABLE")
	assert_eq(m.cost_seasons("l_missing", "l1", 2), Matrix.UNREACHABLE, "unknown origin in flight returns UNREACHABLE")
	assert_eq(m.build_waypoints("l1", "l_missing", 0).size(), 0, "unknown dest waypoints empty")

	# Disconnected synthetic graph: component {1,2} and component {3,4} have no route between them.
	var syn_cont: Dictionary = {
		"map_version": "syn_disconnected_v1",
		"places": [
			{"id": 1, "tile": [0, 0]},
			{"id": 2, "tile": [10, 0]},
			{"id": 3, "tile": [100, 0]},
			{"id": 4, "tile": [110, 0]},
		],
		"routes": [
			{"a": 1, "b": 2, "kind": "road", "tiles": 10.0, "cost": 54.0},
			{"a": 3, "b": 4, "kind": "lane", "tiles": 10.0, "cost": 90.0},
		],
	}
	var syn_m: Matrix = Matrix.build_from_dicts(syn_cont, gd.file("travel_rules"))
	assert_near(syn_m.cost_seasons("l1", "l2", 0), 1.0, 1e-5, "connected road pair == 1.0 season")
	assert_near(syn_m.cost_seasons("l3", "l4", 0), 1.0, 1e-5, "connected sea lane pair == 1.0 season")
	assert_eq(syn_m.cost_seasons("l1", "l3", 0), Matrix.UNREACHABLE, "disconnected hub pair returns UNREACHABLE")
	assert_eq(syn_m.eta_seasons("l1", "l3", 0), Matrix.UNREACHABLE_SEASONS, "disconnected hub pair ETA returns -1")
	assert_eq(syn_m.build_waypoints("l1", "l3", 0).size(), 0, "disconnected hub pair waypoints empty")

	# 2. Same-place 0.0 tested SECOND (both on-network hub and off-network feeder, across all realms).
	var hub_id: String = m.place_ids[m.hub_to_place[0]]
	var off_id: String = ""
	for idx in m.place_ids.size():
		if m.is_hub[idx] == 0:
			off_id = m.place_ids[idx]
			break
	assert_true(off_id != "", "found off-network place")
	for r in range(5):
		assert_eq(m.cost_seasons(hub_id, hub_id, r), 0.0, "same hub place returns 0.0 at realm %d" % r)
		assert_eq(m.eta_seasons(hub_id, hub_id, r), 0, "same hub place ETA returns 0 at realm %d" % r)
		assert_eq(m.build_waypoints(hub_id, hub_id, r), PackedStringArray([hub_id]), "same hub waypoints == [id]")
		assert_eq(m.cost_seasons(off_id, off_id, r), 0.0, "same off-network place returns 0.0 at realm %d" % r)
		assert_eq(m.eta_seasons(off_id, off_id, r), 0, "same off-network ETA returns 0 at realm %d" % r)

	# 3. Routes exceeding max_npc_travel_seasons (12) are DISQUALIFIED (never clamped/truncated).
	var far_a: String = m.place_id_for_continent_id(1329)
	var far_b: String = m.place_id_for_continent_id(1073)
	var raw_far: float = m.cost_seasons(far_a, far_b, 0, INF)
	assert_true(raw_far > 20.0, "shipped continent has cross-continent foot pair > 20 seasons (got %.2f)" % raw_far)
	assert_eq(m.cost_seasons(far_a, far_b, 0), Matrix.UNREACHABLE, "> 12 season foot route disqualified by cost_seasons")
	assert_eq(m.eta_seasons(far_a, far_b, 0), Matrix.UNREACHABLE_SEASONS, "> 12 season foot route disqualified by eta_seasons")
	assert_eq(m.build_waypoints(far_a, far_b, 0).size(), 0, "> 12 season foot route yields empty waypoints")

	# Beast Tide travel_mult (0.75x) pushing a 10-season route to 14 seasons also disqualifies cleanly.
	var syn_long: Dictionary = {
		"map_version": "syn_long_v1",
		"places": [{"id": 1, "tile": [0, 0]}, {"id": 2, "tile": [100, 0]}],
		"routes": [{"a": 1, "b": 2, "kind": "road", "tiles": 100.0, "cost": 540.0}],
	}
	var m_long: Matrix = Matrix.build_from_dicts(syn_long, gd.file("travel_rules"))
	assert_near(m_long.cost_seasons("l1", "l2", 0), 10.0, 1e-5, "540 / 54 == 10.0 seasons")
	assert_eq(m_long.eta_seasons("l1", "l2", 0, 12, 1.0), 10, "normal 10 seasons accepted")
	assert_eq(m_long.eta_seasons("l1", "l2", 0, 12, 0.75), Matrix.UNREACHABLE_SEASONS, "10 / 0.75 -> 14 > 12 disqualified")
	# Floor check: travel_mult below travel_speed_floor (0.25) clamps to 0.25 (not division by 0).
	assert_eq(m_long.eta_seasons("l1", "l2", 0, 50, 0.01), 40, "travel_mult floors at 0.25 -> 10 / 0.25 == 40")


func test_on_demand_waypoints_ground_and_flight() -> void:
	var gd := game_data()
	var m: Matrix = Matrix.get_or_build(gd)
	var cd := ContinentData.from_game_data(gd)
	var travel: Dictionary = gd.file("travel_rules")

	# Find a multi-hop hub-to-hub pair within <= 12 seasons (3..8 seasons).
	var start_h: int = 0
	var start_p_idx: int = m.hub_to_place[start_h]
	var end_p_idx: int = -1
	for h in range(1, m.hub_to_place.size()):
		var c: float = m.hub_cost_matrix[start_h * m.hub_to_place.size() + h]
		if c >= 3.0 and c <= 8.0:
			end_p_idx = m.hub_to_place[h]
			break
	assert_true(end_p_idx >= 0, "found multi-hop hub pair within 3..8 seasons")

	var orig_id: String = m.place_ids[start_p_idx]
	var dest_id: String = m.place_ids[end_p_idx]
	var ground_wps: PackedStringArray = m.build_waypoints(orig_id, dest_id, 0)
	assert_true(ground_wps.size() >= 3, "ground path has intermediate hub waypoints (len=%d)" % ground_wps.size())
	assert_eq(ground_wps[0], orig_id, "ground waypoints start at origin_id")
	assert_eq(ground_wps[ground_wps.size() - 1], dest_id, "ground waypoints end at dest_id")

	# Verify every consecutive hop is a real continent route and edge costs sum to cost_seasons.
	var summed_cost: float = 0.0
	for k in range(ground_wps.size() - 1):
		var ca: int = m.continent_id_for_place_id(ground_wps[k])
		var cb: int = m.continent_id_for_place_id(ground_wps[k + 1])
		var best_edge: float = -1.0
		for n_rec in cd.neighbours(ca):
			if int(n_rec.to) == cb:
				var ec: float = ContinentData.trip_seasons(n_rec, travel)
				if best_edge < 0.0 or ec < best_edge:
					best_edge = ec
		assert_true(best_edge >= 0.0, "waypoint hop %d->%d is a real continent route" % [ca, cb])
		summed_cost += best_edge
	assert_near(summed_cost, m.cost_seasons(orig_id, dest_id, 0), 1e-3, "sum of ground waypoint edge costs matches cost_seasons")

	# Off-network -> off-network ground waypoints include both feeder endpoints and hub bridge.
	var off_a: String = ""
	var off_b: String = ""
	for idx in m.place_ids.size():
		if m.is_hub[idx] == 1:
			continue
		if off_a == "":
			off_a = m.place_ids[idx]
		else:
			var cand: String = m.place_ids[idx]
			var cc: float = m.cost_seasons(off_a, cand, 0)
			if cc >= 1.5 and cc <= 6.0 and m.feeder_hub_idx[m.place_index(off_a)] != m.feeder_hub_idx[idx]:
				off_b = cand
				break
	assert_true(off_b != "", "found reachable off-network pair across distinct feeder hubs")
	var off_wps: PackedStringArray = m.build_waypoints(off_a, off_b, 0)
	assert_eq(off_wps[0], off_a, "off-network path starts at origin")
	assert_eq(off_wps[1], m.place_ids[m.hub_to_place[m.feeder_hub_idx[m.place_index(off_a)]]], "2nd waypoint is origin's feeder hub")
	assert_eq(off_wps[off_wps.size() - 2], m.place_ids[m.hub_to_place[m.feeder_hub_idx[m.place_index(off_b)]]], "penultimate waypoint is dest's feeder hub")
	assert_eq(off_wps[off_wps.size() - 1], off_b, "off-network path ends at dest")

	# Flight waypoints (mode_band 1..4) sample valid, unique, monotonically ordered intermediate places.
	var fly_a: String = m.place_id_for_continent_id(1329)
	var fly_b: String = m.place_id_for_continent_id(1073)
	var fly_wps: PackedStringArray = m.build_waypoints(fly_a, fly_b, 2)
	assert_true(fly_wps.size() >= 3, "long flight samples intermediate waypoints (len=%d)" % fly_wps.size())
	assert_eq(fly_wps[0], fly_a, "flight waypoints start at origin")
	assert_eq(fly_wps[fly_wps.size() - 1], fly_b, "flight waypoints end at dest")
	var ia: int = m.place_index(fly_a)
	var ib: int = m.place_index(fly_b)
	var vx: float = m.place_pos_x[ib] - m.place_pos_x[ia]
	var vy: float = m.place_pos_y[ib] - m.place_pos_y[ia]
	var len_sq: float = vx * vx + vy * vy
	var prev_t: float = -0.1
	var seen_ids := {}
	for wp in fly_wps:
		assert_true(m.has_place(wp), "flight waypoint %s is a valid place" % wp)
		assert_false(seen_ids.has(wp), "flight waypoint %s is unique" % wp)
		seen_ids[wp] = true
		var wi: int = m.place_index(wp)
		var t: float = ((m.place_pos_x[wi] - m.place_pos_x[ia]) * vx + (m.place_pos_y[wi] - m.place_pos_y[ia]) * vy) / len_sq
		assert_true(t >= prev_t - 1e-5, "flight waypoint projection t progresses monotonically")
		prev_t = t


func test_flight_speeds_monotonically_faster_across_realms_1_to_4() -> void:
	var gd := game_data()
	var m: Matrix = Matrix.get_or_build(gd)
	var flight_cfg: Dictionary = (gd.file("travel_rules").speed as Dictionary).flight

	assert_eq(m.flight_speed_for_realm(0), 0.0, "realm 0 (Luyen Khi) does not fly")
	assert_near(m.flight_speed_for_realm(1), float(flight_cfg.truc_co), 1e-5, "realm 1 speed == truc_co (135)")
	assert_near(m.flight_speed_for_realm(2), float(flight_cfg.ket_dan), 1e-5, "realm 2 speed == ket_dan (200)")
	assert_near(m.flight_speed_for_realm(3), float(flight_cfg.nguyen_anh), 1e-5, "realm 3 speed == nguyen_anh (290)")
	assert_near(m.flight_speed_for_realm(4), float(flight_cfg.hoa_than), 1e-5, "realm 4 speed == hoa_than (400)")

	var a: String = m.place_id_for_continent_id(1329)
	var b: String = m.place_id_for_continent_id(1073)
	var ia: int = m.place_index(a)
	var ib: int = m.place_index(b)
	var dist: float = sqrt(
		pow(m.place_pos_x[ib] - m.place_pos_x[ia], 2.0) + pow(m.place_pos_y[ib] - m.place_pos_y[ia], 2.0)
	)
	assert_true(dist > 100.0, "cross-continent flight pair spans > 100 tiles (%.2f)" % dist)

	var c1: float = m.cost_seasons(a, b, 1)
	var c2: float = m.cost_seasons(a, b, 2)
	var c3: float = m.cost_seasons(a, b, 3)
	var c4: float = m.cost_seasons(a, b, 4)

	assert_near(c1, dist / 135.0, 1e-4, "realm 1 flight == dist / 135")
	assert_near(c2, dist / 200.0, 1e-4, "realm 2 flight == dist / 200")
	assert_near(c3, dist / 290.0, 1e-4, "realm 3 flight == dist / 290")
	assert_near(c4, dist / 400.0, 1e-4, "realm 4 flight == dist / 400")
	assert_true(c1 > c2 and c2 > c3 and c3 > c4 and c4 > 0.0, "flight cost strictly decreases across realms 1..4")

	var e1: int = m.eta_seasons(a, b, 1)
	var e2: int = m.eta_seasons(a, b, 2)
	var e3: int = m.eta_seasons(a, b, 3)
	var e4: int = m.eta_seasons(a, b, 4)
	assert_true(e1 >= e2 and e2 >= e3 and e3 >= e4 and e4 >= 1, "flight ETA monotonically non-increasing across realms 1..4")

	# Clamping of out-of-range realm indices: negative -> band 0, > 4 -> band 4.
	assert_eq(m.cost_seasons(a, b, -1), m.cost_seasons(a, b, 0), "negative realm clamps to mode_band 0")
	assert_near(m.cost_seasons(a, b, 9), c4, 1e-5, "realm > 4 clamps to mode_band 4")
