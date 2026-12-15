extends DaoTestSuite
## Mandatory Phase 3 Council Regression & Native <-> GDScript Parity Suite
## (`AC-NA-14`, `#76 P1-1`, `#75 P0-1`, `#75 P1-1..3`, `CL-P0-1`, `CL-P1-1`, `#77 P1-2`, `#76 P2-1`, `#79 P1-1`).
##
## Covers:
## 1. 12-Season Native vs `WorldSimBackend.force_gdscript = true` bit-identical parity (`AC-NA-14`).
## 2. `NpcTravelCostMatrix` Native vs GDScript parity on hub, feeder, and flight queries.
## 3. `start_travel(commit_db=true)` mid-transit redirect Native vs GDScript parity (`#75 P1-3`).
## 4. C++17 agency cache eviction (`> 18` cycles) & invalid cancellation slot bounds safety (`#75 P0-1`, `#75 P1-2`).
## 5. Stale-trip move protection across `db.put("people", rec)` and `db.move_person()` (`CL-P0-1`).
## 6. Active travelers excluded from origin co-location encounters (`CL-P1-1`).
## 7. Formula D `talisman_bonus (+0.25)` mitigation + consumption in the talisman-saved band (`#77 P1-2`).
## 8. `NpcWorldPull` Y1200–1249 early pull (`goal.kind == "region"` wars, auctions, relics, SRs, high-Qi, markets)
##    + `evict_db_cache()` / `invalidate_geo_bundle_cache()` Qi invalidation (`#76 P2-1`).
## 9. S11 `"evicted"` `tie_end` non-truthy `"news"` + `WorldTickerPruning.prune_old_events()` cleanup (`#79 P1-1`).
## 10. 40-Season Full-World Seed 11 (`ratings=off`) Native vs Forced-GDScript bit-identical `sim_projection_hash`
##     at S0, S20, S40 + zero table diffs across `people`, `places`, `provinces`, `markets`, `ties`, `events`, `w_npc_arcs`.

const _Agency := preload("res://src/gameplay/world/npc_agency_engine.gd")
const _TravelMatrix := preload("res://src/gameplay/world/npc_travel_cost_matrix.gd")
const _TravelResolver := preload("res://src/gameplay/world/npc_travel_resolver.gd")
const _ColocResolver := preload("res://src/gameplay/world/npc_colocation_resolver.gd")
const _WorldPull := preload("res://src/gameplay/world/npc_world_pull.gd")
const _Pruning := preload("res://src/gameplay/world/world_ticker_pruning.gd")


func after_test() -> void:
	WorldSimBackend.force_gdscript = false
	WorldSimBackend.evict_agency_cache(-1)
	_Agency.evict_db_cache(-1)
	_TravelResolver.evict_db_cache(-1)
	_WorldPull.evict_db_cache(-1)
	_TravelMatrix.clear_cache()
	super.after_test()


func _new_observer_session(gd: GameData, seed_v: int) -> GameSession:
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	track_session(s)
	var pre_db: WorldDB = TestFixtures.cached_world(seed_v, gd)
	assert_ok(s.new_game_with_world(seed_v, {}, pre_db, "observer"), "observer session init succeeds")
	return s


func _find_multi_season_dests(
	gd: GameData, db: WorldDB, origin_id: String, realm_index: int, min_eta: int = 3, max_eta: int = 6
) -> Array[String]:
	var mat: _TravelMatrix = _TravelMatrix.get_or_build(gd, db)
	var place_ids: Array = db.table_view("places").keys()
	place_ids.sort()
	var out: Array[String] = []
	for raw_pl in place_ids:
		var cand: String = str(raw_pl)
		if cand == "" or cand == origin_id:
			continue
		var pl: Dictionary = db.peek_record("places", cand)
		if bool(pl.get("hidden", false)):
			continue
		var eta: int = mat.eta_seasons(origin_id, cand, realm_index, 12, 1.0)
		if eta >= min_eta and eta <= max_eta:
			out.append(cand)
			if out.size() >= 2:
				return out
	return out


func _pick_living_human(db: WorldDB, preferred_realm: int = 0) -> Dictionary:
	var pids: Array = db.table_view("people").keys()
	pids.sort()
	var fallback: Dictionary = {}
	for raw_pid in pids:
		var p: Dictionary = db.table_view("people")[raw_pid] as Dictionary
		if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
			continue
		if str(p.get("location_id", "")) == "":
			continue
		if int(p.get("realm_index", 0)) == preferred_realm:
			return p
		if fallback.is_empty():
			fallback = p
	return fallback


# ---------------------------------------------------------------------------
# 1. NpcTravelCostMatrix Native vs GDScript Parity
# ---------------------------------------------------------------------------


func test_travel_cost_matrix_native_vs_gdscript_parity() -> void:
	WorldSimBackend.force_gdscript = false
	assert_true(WorldSimBackend.is_native_available(), "native world_core required for matrix parity")
	var gd: GameData = TestFixtures.small_game_data()

	_TravelMatrix.clear_cache()
	var mat_nat: _TravelMatrix = _TravelMatrix.get_or_build(gd)
	var st_nat: Dictionary = mat_nat.stats()
	assert_true(mat_nat.place_ids.size() > 0, "native travel cost matrix built places")
	assert_true(mat_nat.hub_to_place.size() > 0, "native travel cost matrix built hubs")

	_TravelMatrix.clear_cache()
	WorldSimBackend.force_gdscript = true
	var mat_gd: _TravelMatrix = _TravelMatrix.get_or_build(gd)
	WorldSimBackend.force_gdscript = false
	var st_gd: Dictionary = mat_gd.stats()

	assert_eq(mat_nat.place_ids.size(), mat_gd.place_ids.size(), "identical place count")
	assert_eq(mat_nat.hub_to_place.size(), mat_gd.hub_to_place.size(), "identical hub count")
	assert_eq(int(st_nat.get("feeder_count", -1)), int(st_gd.get("feeder_count", -2)), "identical feeder count")
	assert_eq(mat_nat.hub_cost_matrix.size(), mat_gd.hub_cost_matrix.size(), "identical hub_cost_matrix size")
	assert_eq(mat_nat.hub_next_hop.size(), mat_gd.hub_next_hop.size(), "identical hub_next_hop size")
	assert_eq(mat_nat.feeder_hub_idx, mat_gd.feeder_hub_idx, "exact identical feeder_hub_idx")

	# Collect deterministic sample hubs and feeders across the continent.
	var sample_hubs: Array[String] = []
	var sample_feeders: Array[String] = []
	var n_pl: int = mat_nat.place_ids.size()
	var stride: int = maxi(1, int(n_pl / 48))
	for idx in range(0, n_pl, stride):
		var pid: String = mat_nat.place_ids[idx]
		if mat_nat.is_hub[idx] == 1:
			if sample_hubs.size() < 12:
				sample_hubs.append(pid)
		else:
			if sample_feeders.size() < 12:
				sample_feeders.append(pid)
		assert_true(
			is_equal_approx(mat_nat.feeder_cost[idx], mat_gd.feeder_cost[idx]),
			"feeder_cost parity at place idx %d" % idx
		)
	assert_true(sample_hubs.size() >= 4, "sampled multiple hubs")
	assert_true(sample_feeders.size() >= 4, "sampled multiple feeders")

	# Verify exact hub_cost_matrix & hub_next_hop parity on sampled hub pairs + eta/step parity across hubs & feeders.
	var h_count: int = mat_nat.hub_to_place.size()
	for a_id in sample_hubs:
		var ai: int = mat_nat.place_index(a_id)
		var ah: int = mat_nat.place_to_hub[ai]
		for b_id in sample_hubs:
			var bi: int = mat_nat.place_index(b_id)
			var bh: int = mat_nat.place_to_hub[bi]
			var flat_i: int = ah * h_count + bh
			assert_eq(
				mat_nat.hub_next_hop[flat_i],
				mat_gd.hub_next_hop[flat_i],
				"exact hub_next_hop parity for (%s -> %s)" % [a_id, b_id]
			)
			assert_true(
				is_equal_approx(mat_nat.hub_cost_matrix[flat_i], mat_gd.hub_cost_matrix[flat_i]),
				"hub_cost_matrix parity for (%s -> %s)" % [a_id, b_id]
			)
			for realm_i in [0, 2, 4]:
				assert_eq(
					mat_nat.eta_seasons(a_id, b_id, realm_i, 12, 1.0),
					mat_gd.eta_seasons(a_id, b_id, realm_i, 12, 1.0),
					"hub eta parity (%s -> %s, r=%d)" % [a_id, b_id, realm_i]
				)

	for f_id in sample_feeders:
		for t_id in [sample_hubs[0], sample_hubs[1], sample_feeders[0]]:
			for realm_i in [0, 1, 3]:
				assert_eq(
					mat_nat.eta_seasons(f_id, t_id, realm_i, 12, 1.0),
					mat_gd.eta_seasons(f_id, t_id, realm_i, 12, 1.0),
					"feeder eta parity (%s -> %s, r=%d)" % [f_id, t_id, realm_i]
				)
				assert_eq(
					mat_nat.step_place_id(f_id, t_id, realm_i, 1, 2),
					mat_gd.step_place_id(f_id, t_id, realm_i, 1, 2),
					"feeder step_place_id parity (%s -> %s, r=%d)" % [f_id, t_id, realm_i]
				)


# ---------------------------------------------------------------------------
# 3. start_travel(commit_db=true) Mid-Transit Redirect Native Parity (#75 P1-3)
# ---------------------------------------------------------------------------


func test_start_travel_mid_transit_redirect_native_vs_gdscript_parity() -> void:
	WorldSimBackend.force_gdscript = false
	assert_true(WorldSimBackend.is_native_available(), "native world_core required for redirect parity")

	var gd: GameData = TestFixtures.small_game_data(false, 40, 20, 20)
	const SEED_V := 74013
	var s_nat: GameSession = _new_observer_session(gd, SEED_V)
	var s_gd: GameSession = _new_observer_session(gd, SEED_V)

	var actor: Dictionary = _pick_living_human(s_nat.db, 0)
	assert_false(actor.is_empty(), "found living cultivator")
	var pid: String = str(actor["id"])
	var orig_id: String = str(actor["location_id"])
	var ridx: int = int(actor.get("realm_index", 0))
	var dests: Array[String] = _find_multi_season_dests(gd, s_nat.db, orig_id, ridx, 3, 6)
	if dests.size() < 2:
		dests = _find_multi_season_dests(gd, s_nat.db, orig_id, ridx, 2, 10)
	assert_true(dests.size() >= 2, "found two distinct multi-season destinations from %s" % orig_id)
	var dest_a: String = dests[0]
	var dest_b: String = dests[1]

	# Stabilize actor age and start both worlds heading to dest_a.
	for sess in [s_nat, s_gd]:
		var db_x: WorldDB = (sess as GameSession).db
		var rec: Dictionary = db_x.get_record("people", pid)
		rec["age"] = 25.0
		db_x.put("people", rec)
		assert_ok(
			_TravelResolver.start_travel(db_x, gd, pid, dest_a, "wander_for_fate", "", "", 1.0, 12, null, true),
			"initial trip to dest_a starts cleanly"
		)

	# Tick 1 season on Native, redirect mid-transit to dest_b with commit_db=true, tick 2 more seasons.
	WorldSimBackend.force_gdscript = false
	_Agency.tick_season(s_nat.db, gd, 1200 * 4 + 0, SEED_V)
	var redir_nat: Dictionary = _TravelResolver.start_travel(
		s_nat.db, gd, pid, dest_b, "seek_treasure", "", "", 1.0, 12, null, true
	)
	assert_ok(redir_nat, "native mid-transit redirect to dest_b succeeds")
	_Agency.tick_season(s_nat.db, gd, 1200 * 4 + 1, SEED_V)
	_Agency.tick_season(s_nat.db, gd, 1200 * 4 + 2, SEED_V)

	# Repeat identically on GDScript oracle path.
	_Agency.evict_db_cache(-1)
	_TravelMatrix.clear_cache()
	WorldSimBackend.force_gdscript = true
	_Agency.tick_season(s_gd.db, gd, 1200 * 4 + 0, SEED_V)
	var redir_gd: Dictionary = _TravelResolver.start_travel(
		s_gd.db, gd, pid, dest_b, "seek_treasure", "", "", 1.0, 12, null, true
	)
	assert_ok(redir_gd, "gdscript mid-transit redirect to dest_b succeeds")
	_Agency.tick_season(s_gd.db, gd, 1200 * 4 + 1, SEED_V)
	_Agency.tick_season(s_gd.db, gd, 1200 * 4 + 2, SEED_V)
	WorldSimBackend.force_gdscript = false

	var rec_nat: Dictionary = s_nat.db.peek_record("people", pid)
	var rec_gd: Dictionary = s_gd.db.peek_record("people", pid)
	assert_eq(str(rec_nat.get("location_id", "")), str(rec_gd.get("location_id", "")), "identical location_id after redirect")
	var tr_nat: Dictionary = Dictionary(Dictionary(rec_nat.get("agent", {})).get("travel", {}))
	var tr_gd: Dictionary = Dictionary(Dictionary(rec_gd.get("agent", {})).get("travel", {}))
	assert_eq(tr_nat, tr_gd, "Native & GDScript step identically toward redirected destination dest_b")
	if not tr_nat.is_empty():
		assert_eq(str(tr_nat.get("dest_id", "")), dest_b, "active travel targets new destination dest_b")
	else:
		assert_eq(str(rec_nat.get("location_id", "")), dest_b, "arrived at new destination dest_b")
	assert_eq(
		WorldTicker.sim_projection_hash(s_nat.db),
		WorldTicker.sim_projection_hash(s_gd.db),
		"#75 P1-3: bit-identical sim_projection_hash after mid-transit start_travel redirect"
	)


# ---------------------------------------------------------------------------
# 4. C++17 Bounds & Cache Eviction Safety (#75 P0-1, #75 P1-2)
# ---------------------------------------------------------------------------


func test_native_bounds_and_cache_eviction_safety() -> void:
	WorldSimBackend.force_gdscript = false
	assert_true(WorldSimBackend.is_native_available(), "native world_core required for bounds & cache test")
	assert_true(WorldSimBackend.has_agency_cached_kernels(), "cached C++ agency kernels available")

	var gd: GameData = TestFixtures.small_game_data(false, 40, 20, 20)
	var mat: _TravelMatrix = _TravelMatrix.get_or_build(gd)
	var mat_key: String = mat.cache_key()

	# 4a. Exercise 20 (> 18, exceeding the 16-entry FIFO cache cap) agency_sync_state + evict_agency_cache cycles.
	var created_ids: Array[int] = []
	var empty_str := PackedStringArray()
	var empty_i32 := PackedInt32Array()
	var empty_u8 := PackedByteArray()
	var dummy_p := {"id": "p_cache_0", "alive": true, "is_beast": false, "is_player": false, "location_id": "l1", "realm_index": 1}
	for i in 20:
		var synth_db_id: int = 9000001 + i
		created_ids.append(synth_db_id)
		var sync_res: Dictionary = WorldSimBackend.agency_sync_state({
			"db_id": synth_db_id,
			"n_slots": 1,
			"n_ambs": 9,
			"slot_recs": [dummy_p],
			"slot_ids": PackedStringArray(["p_cache_0"]),
			"person_slot": {"p_cache_0": 0},
			"dirty_slots": PackedInt32Array([-1, 0, 999999]),
			"agent_only_dirty_slots": PackedInt32Array([-5, 123456]),
			"has_s2_base": false,
			"full_rebuild": true,
			"s2_place_ids": empty_str,
			"s2_sect_ids": empty_str,
			"ties_tbl": {},
			"dirty_tie_rids": empty_str,
			"removed_tie_rids": empty_str,
			"full_ties_rebuild": true,
			"amb_ids": PackedStringArray(["seek_breakthrough", "hunt_rival", "explore_secret_realm", "seek_treasure", "serve_sect", "trade_or_auction", "seek_master_or_dao_lu", "flee_danger", "wander_for_fate"]),
			"trait_keys": empty_str,
			"phase_prefix_hash": 12345,
			"obs_watch_slots": empty_i32,
			"met_slots": empty_i32,
			"active_arc_slots": empty_i32,
			"s2_flags": empty_u8,
		})
		assert_false(sync_res.is_empty(), "agency_sync_state succeeded on cycle %d" % i)
		# Leave first 18 resident to force FIFO eviction past cap 16, then explicitly evict every id cleanly.
		if i >= 18:
			WorldSimBackend.evict_agency_cache(synth_db_id)

	for cid in created_ids:
		WorldSimBackend.evict_agency_cache(cid)
	WorldSimBackend.evict_agency_cache(-1)

	# 4b. Invalid / out-of-range cancellation slots (`tr_removed_slots`) on a live synced world (#75 P0-1).
	var s_live: GameSession = _new_observer_session(gd, 74014)
	var actor: Dictionary = _pick_living_human(s_live.db, 0)
	assert_false(actor.is_empty())
	var pid: String = str(actor["id"])
	var orig_id: String = str(actor["location_id"])
	var dests: Array[String] = _find_multi_season_dests(gd, s_live.db, orig_id, int(actor.get("realm_index", 0)), 3, 8)
	assert_false(dests.is_empty(), "found multi-season dest for bounds test")
	assert_ok(_TravelResolver.start_travel(s_live.db, gd, pid, dests[0], "wander_for_fate", "", "", 1.0, 12, null, true))
	# Prime cached native state via 1 live tick, then pass out-of-range cancellation slots safely.
	s_live.ticker.tick(s_live.rng, 1200, 0)
	var step_res: Dictionary = WorldSimBackend.agency_step_travelers_cached({
		"db_id": s_live.db.get_instance_id(),
		"cache_key": mat_key,
		"abs_season": 1200 * 4 + 1,
		"slot_recs": s_live.db.slot_records_view(),
		"slot_ids": s_live.db.slot_ids_view(),
		"traveling_idx": _TravelResolver.traveling_index_view(s_live.db),
		"hook_dirty": s_live.db.hook_dirty_view(),
		"person_slot": s_live.db.person_slots_view(),
		"mat_p2i": mat._place_id_to_idx,
		"mat_place_ids": mat.place_ids,
		"s2_place_ids": s_live.db.s2_place_idx_to_id_view(),
		"places_tbl": s_live.db.table_view("places"),
		"items_tbl": s_live.db.table_view("items"),
		"tr_dirty": false,
		"tr_removed_slots": PackedInt32Array([-1, -99999, 999999, 2147483647]),
		"has_places": true,
		"has_hidden_places": false,
		"has_sr_snap": false,
		"has_auc_snap": false,
		"has_war_places": false,
		"hidden_place_mask": empty_u8,
		"sr_place_mask": empty_u8,
		"auc_place_mask": empty_u8,
		"war_place_mask": empty_u8,
		"auc_open_ref_set": {},
		"sr_ref_set": {},
		"war_ref_set": {},
		"relic_id_set": {},
		"build_arrival_dicts": true,
	})
	assert_false(step_res.is_empty(), "agency_step_travelers_cached handles out-of-range tr_removed_slots safely")
	assert_true(int(step_res.get("stepped", -1)) >= 0, "valid stepped count returned after invalid cancel slots")
	WorldSimBackend.evict_agency_cache(s_live.db.get_instance_id())


# ---------------------------------------------------------------------------
# 5. Stale-Trip Move Protection (CL-P0-1)
# ---------------------------------------------------------------------------


func test_stale_trip_move_protection_across_put_and_move_person() -> void:
	var gd: GameData = TestFixtures.small_game_data(false, 40, 20, 20)
	var db: WorldDB = TestFixtures.cached_world(74015, gd)

	var pids: Array[String] = []
	for raw_p in db.all("people"):
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if bool(p.get("alive", false)) and not bool(p.get("is_beast", false)) and not bool(p.get("is_player", false)):
			var loc_s: String = str(p.get("location_id", ""))
			if loc_s != "":
				pids.append(str(p["id"]))
				if pids.size() >= 2:
					break
	assert_eq(pids.size(), 2, "found 2 living NPCs")
	var pid_put: String = pids[0]
	var pid_move: String = pids[1]

	var orig_id: String = str(db.peek_record("people", pid_put)["location_id"])
	var ridx: int = 0
	var dests: Array[String] = _find_multi_season_dests(gd, db, orig_id, ridx, 2, 5)
	assert_true(dests.size() >= 2, "found dest and external move target")
	var dest_id: String = dests[0]
	var new_loc: String = dests[1]

	# Put both NPCs at orig_id and launch active trips to dest_id.
	for pid in [pid_put, pid_move]:
		var r: Dictionary = db.get_record("people", pid)
		r["location_id"] = orig_id
		r["realm_index"] = ridx
		db.put("people", r)
		var st: Dictionary = _TravelResolver.start_travel(db, gd, pid, dest_id, "wander_for_fate", "", "", 1.0, 12, null, true)
		assert_ok(st, "active travel started for %s" % pid)

	var eta_max: int = maxi(
		int((db.peek_record("people", pid_put)["agent"]["travel"] as Dictionary)["eta_seasons"]),
		int((db.peek_record("people", pid_move)["agent"]["travel"] as Dictionary)["eta_seasons"])
	)
	assert_true(eta_max >= 2, "initial eta >= 2")

	# Path A: external move via db.put("people", rec).
	var rec_put: Dictionary = db.get_record("people", pid_put)
	rec_put["location_id"] = new_loc
	db.put("people", rec_put)

	# Path B: external move via db.move_person(pid, new_loc).
	assert_true(db.move_person(pid_move, new_loc), "db.move_person returns true")

	var active_after: PackedStringArray = _TravelResolver.active_traveler_ids(db)
	assert_false(active_after.has(pid_put), "CL-P0-1: db.put move clears active traveler index")
	assert_false(active_after.has(pid_move), "CL-P0-1: db.move_person clears active traveler index")

	# Advance eta + 2 seasons: neither NPC may ever teleport back to dest_id!
	var snap: Dictionary = _WorldPull.build_snapshot(db, gd, 1200 * 4)
	for step_i in (eta_max + 2):
		_TravelResolver.step_season(db, gd, 1200 * 4 + step_i + 1, snap)

	assert_eq(str(db.peek_record("people", pid_put)["location_id"]), new_loc, "CL-P0-1: db.put NPC stays at new_loc")
	assert_eq(str(db.peek_record("people", pid_move)["location_id"]), new_loc, "CL-P0-1: move_person NPC stays at new_loc")


# ---------------------------------------------------------------------------
# 6. Active Travelers Excluded from Co-Location (CL-P1-1)
# ---------------------------------------------------------------------------


func test_active_travelers_excluded_from_origin_colocation() -> void:
	var gd: GameData = TestFixtures.small_game_data()
	var db := WorldDB.new()
	db.add("places", {"id": "l1", "continent_id": 1, "name": "Origin Town"})
	db.add("places", {"id": "l2", "continent_id": 2, "name": "Distant Peak"})
	db.add("people", {
		"id": "p_trav",
		"name": "Traveling Rival",
		"alive": true,
		"is_beast": false,
		"is_player": false,
		"location_id": "l1",
		"realm_index": 3,
		"stage": 2,
		"age": 40.0,
		"power": 500.0,
		"agent": {
			"state": "TRAVELING",
			"tier": 0,
			"sticky_tier": 0,
			"travel": {
				"origin_id": "l1",
				"dest_id": "l2",
				"route_step_id": "l1",
				"eta_seasons": 3,
				"total_seasons": 3,
				"goal_id": "hunt_rival",
				"hook_kind": "blood_feud",
			},
		},
	})
	db.add("people", {
		"id": "p_stay",
		"name": "Stationary Rival",
		"alive": true,
		"is_beast": false,
		"is_player": false,
		"location_id": "l1",
		"realm_index": 3,
		"stage": 2,
		"age": 42.0,
		"power": 500.0,
		"agent": {"state": "IDLE_CULTIVATING", "tier": 0, "sticky_tier": 0},
	})
	# Seed an active blood feud between p_trav and p_stay at origin l1.
	db.add(Ties.TABLE, {
		"id": "t_feud_cl",
		"a": "p_stay",
		"b": "p_trav",
		"pin": {},
		"feud": {"p_stay": {"s": 100, "set": 4800}, "p_trav": {"s": 100, "set": 4800}},
		"soft": {},
		"debt": {},
		"favour": "",
		"outside_cap": "",
	})
	_TravelResolver.register_traveler(db, "p_trav")

	var coloc_cfg := {
		"colocation": {
			"duel_base_chance": 1.0,
			"blood_feud_duel_chance": 1.0,
			"hotspot_chance": 1.0,
			"max_encounters_per_place": 4,
		},
	}
	# Run both GDScript oracle and default path while p_trav is mid-route.
	for force_flag in [false, true]:
		WorldSimBackend.force_gdscript = force_flag
		var res_trav: Dictionary = _ColocResolver.resolve_season(
			db, gd, 1200 * 4 + 1, 9001, [], null, null, coloc_cfg
		)
		assert_eq(
			int(res_trav.get("encounters", -1)),
			0,
			"CL-P1-1 (force_gdscript=%s): traveling NPC has 0 co-location encounters at origin" % str(force_flag)
		)
		assert_eq(
			int(res_trav.get("pairs_evaluated", -1)),
			0,
			"CL-P1-1 (force_gdscript=%s): traveling NPC excluded from origin pair scans" % str(force_flag)
		)
	WorldSimBackend.force_gdscript = false

	# Control check: once travel is cleared, the stationary blood-feud pair evaluates at l1.
	assert_true(_TravelResolver.clear_travel(db, "p_trav"), "cleared active travel on p_trav")
	var res_stay: Dictionary = _ColocResolver.resolve_season(
		db, gd, 1200 * 4 + 2, 9001, [], null, null, coloc_cfg
	)
	assert_true(
		int(res_stay.get("pairs_evaluated", 0)) >= 1,
		"control check: once stationary, blood-feud pair is evaluated at l1"
	)


# ---------------------------------------------------------------------------
# 7. Formula D talisman_bonus (+0.25) + Consumption (#77 P1-2)
# ---------------------------------------------------------------------------


func test_formula_d_talisman_bonus_and_consumption() -> void:
	var mortality_cfg := {
		"base_fatal": {"vendetta_ambush": 0.40, "duel": 0.12},
		"realm_escape": [0.0, 0.10, 0.25, 0.40, 0.55],
		"talisman_bonus": 0.25,
		"escape_floor": -0.30,
		"escape_cap": 0.85,
		"fatal_floor": 0.02,
		"fatal_cap": 0.65,
	}
	var loser_r1 := {"realm_index": 1, "npc_traits": {}, "cast_key": ""}
	# Unclamped check: realm_esc=0.10 -> base fatal = 0.40 * (1 - 0.10) = 0.36;
	# with talisman (+0.25) -> escape_mit = 0.35 -> fatal = 0.40 * 0.65 = 0.26.
	var p_base: float = _ColocResolver._compute_fatal_chance(loser_r1, "blood_feud", 1250, mortality_cfg, 0.0)
	var p_tal: float = _ColocResolver._compute_fatal_chance(loser_r1, "blood_feud", 1250, mortality_cfg, 0.25)
	assert_true(is_equal_approx(p_base, 0.36), "base fatal chance == 0.36 (got %.4f)" % p_base)
	assert_true(is_equal_approx(p_tal, 0.26), "talisman fatal chance == 0.26 (got %.4f)" % p_tal)
	assert_true(is_equal_approx(p_base - p_tal, 0.40 * 0.25), "talisman_bonus lowers fatal chance by base_p * 0.25")

	# Clamping check: realm_index 4 (0.55) + cautious (0.15) + talisman (0.25) = 0.95 -> clamped to escape_cap 0.85.
	var loser_r4 := {"realm_index": 4, "npc_traits": {"personality": ["cautious"]}, "cast_key": ""}
	var p_clamped: float = _ColocResolver._compute_fatal_chance(loser_r4, "duel", 1250, mortality_cfg, 0.25)
	# 0.12 * (1 - 0.85) = 0.018 -> clamped up to fatal_floor 0.02.
	assert_true(is_equal_approx(p_clamped, 0.02), "clamped escape_cap & fatal_floor hold cleanly (got %.4f)" % p_clamped)

	# Live consumption check in talisman-saved band [p_tal, p_base):
	var gd: GameData = TestFixtures.small_game_data()
	var db := WorldDB.new()
	db.add("places", {"id": "l_arena", "name": "Sword Terrace"})
	db.add("people", {
		"id": "p_win",
		"name": "Victor",
		"alive": true,
		"is_beast": false,
		"is_player": false,
		"location_id": "l_arena",
		"realm_index": 4,
		"stage": 3,
		"power": 50000.0,
	})
	db.add("people", {
		"id": "p_lose",
		"name": "Escaper",
		"alive": true,
		"is_beast": false,
		"is_player": false,
		"location_id": "l_arena",
		"realm_index": 1,
		"stage": 0,
		"power": 10.0,
		"npc_traits": {},
	})
	db.add("items", {
		"id": "it_esc_tal",
		"owner_id": "p_lose",
		"kind": "talisman",
		"template": "than_hanh",
		"name": "Thần Hành Phù",
		"qty": 2,
	})

	# Find a deterministic RNG seed whose 2nd randf() (fatal_roll) lands strictly inside [p_tal, p_base).
	var saved_seed: int = -1
	for cand_seed in range(1, 500):
		var probe := RandomNumberGenerator.new()
		probe.seed = cand_seed
		var _duel_roll: float = probe.randf()
		var fatal_roll: float = probe.randf()
		if fatal_roll >= p_tal + 0.005 and fatal_roll < p_base - 0.005:
			saved_seed = cand_seed
			break
	assert_true(saved_seed > 0, "found deterministic seed in talisman-saved band [%.2f, %.2f)" % [p_tal, p_base])

	var rng1 := RandomNumberGenerator.new()
	rng1.seed = saved_seed
	var duel_out1: Dictionary = _ColocResolver._resolve_duel_encounter(
		db,
		gd,
		db.table_view("people"),
		db.table_view("places"),
		{},
		1250 * 4,
		1250,
		0,
		saved_seed,
		"l_arena",
		"p_win",
		"p_lose",
		"blood_feud",
		true,
		0.25,
		mortality_cfg,
		null,
		null,
		false,
		rng1
	)
	assert_false(bool(duel_out1.get("died", true)), "#77 P1-2: talisman saves loser in [p_tal, p_base) band")
	assert_true(bool(db.peek_record("people", "p_lose").get("alive", false)), "loser remains alive after talisman save")
	assert_eq(int(db.peek_record("items", "it_esc_tal").get("qty", -1)), 1, "talisman qty decremented 2 -> 1")

	# Second talisman-saved lethal duel consumes the final charge and removes the item record cleanly.
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = saved_seed
	var duel_out2: Dictionary = _ColocResolver._resolve_duel_encounter(
		db,
		gd,
		db.table_view("people"),
		db.table_view("places"),
		{},
		1250 * 4 + 1,
		1250,
		1,
		saved_seed,
		"l_arena",
		"p_win",
		"p_lose",
		"blood_feud",
		true,
		0.25,
		mortality_cfg,
		null,
		null,
		false,
		rng2
	)
	assert_false(bool(duel_out2.get("died", true)), "second talisman charge saves loser again")
	assert_false(db.has_record("items", "it_esc_tal"), "final talisman consumption removes depleted item record")


# ---------------------------------------------------------------------------
# 8. NpcWorldPull Y1200-1249 Early Pull & Cache Eviction (#76 P2-1)
# ---------------------------------------------------------------------------


func test_npc_world_pull_y1200_1249_early_pull_and_cache_eviction() -> void:
	var gd: GameData = TestFixtures.small_game_data()
	var db := WorldDB.new()
	db.add("world", {"id": "w_meta", "seed": "76021"})
	db.add("places", {"id": "l_home", "region_id": "reg_home", "kind": "city", "density": 1.0, "danger": 1})
	db.add("places", {"id": "l_front_1", "region_id": "reg_frontier", "kind": "city", "density": 1.2, "danger": 1})
	db.add("places", {"id": "l_front_2", "region_id": "reg_frontier", "kind": "town", "density": 1.1, "danger": 1})
	db.add("places", {"id": "l_auc", "region_id": "reg_home", "kind": "city", "density": 1.0, "danger": 1, "market": true})
	db.add("places", {"id": "l_sr", "region_id": "reg_home", "kind": "secret_realm", "name": "Huyền Minh Bí Cảnh", "density": 2.0, "danger": 3})
	db.add("places", {"id": "l_peak", "region_id": "reg_home", "kind": "mountain", "density": 6.0, "danger": 2})
	db.add("places", {"id": "l_hq_a", "region_id": "reg_home", "kind": "great_seat", "density": 2.5, "danger": 1})
	db.add("places", {"id": "l_hq_b", "region_id": "reg_frontier", "kind": "great_seat", "density": 2.5, "danger": 1})

	db.add("sects", {"id": "s_a", "name": "Thanh Vân Tông", "hq_place_id": "l_hq_a", "status": "active"})
	db.add("sects", {"id": "s_b", "name": "Hắc Sát Môn", "hq_place_id": "l_hq_b", "status": "active"})
	db.add("world", {
		"id": SectPolitics.WARS,
		"wars": [
			{
				"id": "war_reg_1",
				"a": "s_a",
				"d": "s_b",
				"goal": {"kind": "region", "id": "reg_frontier"},
			}
		],
	})
	db.add(MarketAuctions.TABLE, {
		"id": "auc_early_1",
		"place_id": "l_auc",
		"region_id": "reg_home",
		"status": "open",
		"fire_season": 1205 * 4,
	})
	db.add(WorldEconomy.TABLE, {"id": "mkt_1", "primary_place_id": "l_auc"})
	db.add("items", {
		"id": "it_relic_1",
		"name": "Cổ Kiếm Chí Bảo",
		"kind": "weapon",
		"unique": true,
		"grade": 4,
		"rarity": "legendary",
		"owner_id": "",
		"place_id": "l_peak",
	})

	var actor := {
		"id": "p_pull_1",
		"alive": true,
		"location_id": "l_home",
		"sect_id": "s_a",
		"realm_index": 3,
		"linh_thach": 800.0,
	}

	# Year 1205 (strictly within Y1200–1249 early-era window).
	var snap: Dictionary = _WorldPull.build_snapshot(db, gd, 1205 * 4)
	assert_false(Array(snap.get("auction_venues", [])).is_empty(), "Y1205 live auctions indexed")
	assert_false(Array(snap.get("unclaimed_relics", [])).is_empty(), "Y1205 unclaimed relics indexed")
	assert_false(Array(snap.get("secret_realms", [])).is_empty(), "Y1205 open secret realms indexed")
	assert_false(Array(snap.get("high_qi_places", [])).is_empty(), "Y1205 high-Qi peaks indexed")
	assert_false(Array(snap.get("market_places", [])).is_empty(), "Y1205 markets indexed")

	var war_fronts: Dictionary = snap.get("war_fronts", {}) as Dictionary
	var s_a_fronts: Array = Array(war_fronts.get("s_a", []))
	assert_true(s_a_fronts.has("l_front_1"), "#76 P2-1: goal.kind == 'region' populates frontier place l_front_1")
	assert_true(s_a_fronts.has("l_front_2"), "#76 P2-1: goal.kind == 'region' populates frontier place l_front_2")

	for goal_id in [
		_WorldPull.GOAL_TRADE_OR_AUCTION,
		_WorldPull.GOAL_SERVE_SECT,
		_WorldPull.ALIAS_CAMPAIGN_WAR_FRONT,
		_WorldPull.GOAL_SEEK_TREASURE,
		_WorldPull.ALIAS_HUNT_LOST_RELIC,
		_WorldPull.GOAL_EXPLORE_SECRET_REALM,
		_WorldPull.GOAL_SEEK_BREAKTHROUGH,
		_WorldPull.GOAL_WANDER_FOR_FATE,
	]:
		var sc_val: float = _WorldPull.score_pull(actor, goal_id, snap)
		assert_true(sc_val > 0.0, "Y1205 early pull > 0.0 for goal '%s' (got %.3f)" % [goal_id, sc_val])

	var rogue_actor := {
		"id": "p_pull_rogue",
		"alive": true,
		"location_id": "l_home",
		"sect_id": "",
		"realm_index": 2,
		"linh_thach": 400.0,
	}
	assert_true(
		_WorldPull.score_pull(rogue_actor, _WorldPull.ALIAS_MIGRATE_FOR_QI, snap) > 0.0,
		"Y1205 early pull > 0.0 for rogue migrate_for_qi toward high-Qi peaks"
	)

	# Verify evict_db_cache() and WorldSimBackend.invalidate_geo_bundle_cache(db) refresh cached Qi!
	var qi_before: float = float(Dictionary(snap.get("_place_qi", {})).get("l_peak", 0.0))
	assert_true(is_equal_approx(qi_before, 6.0), "initial cached l_peak Qi == 6.0")

	# Direct in-place Qi shift (simulating LandQi mutation without changing places count/version).
	var peak_ref: Dictionary = db.table_view("places")["l_peak"] as Dictionary
	peak_ref["density"] = 9.5
	_WorldPull.evict_db_cache(db.get_instance_id())
	var snap_after_evict: Dictionary = _WorldPull.build_snapshot(db, gd, 1205 * 4 + 1)
	assert_true(
		is_equal_approx(float(Dictionary(snap_after_evict.get("_place_qi", {})).get("l_peak", 0.0)), 9.5),
		"NpcWorldPull.evict_db_cache() refreshes cached place Qi cleanly"
	)

	peak_ref["density"] = 12.0
	WorldSimBackend.invalidate_geo_bundle_cache(db)
	var snap_after_geo_inv: Dictionary = _WorldPull.build_snapshot(db, gd, 1205 * 4 + 2)
	assert_true(
		is_equal_approx(float(Dictionary(snap_after_geo_inv.get("_place_qi", {})).get("l_peak", 0.0)), 12.0),
		"WorldSimBackend.invalidate_geo_bundle_cache(db) invalidates cached place Qi cleanly"
	)


# ---------------------------------------------------------------------------
# 9. S11 "evicted" tie_end Pruning (#79 P1-1)
# ---------------------------------------------------------------------------


func test_s11_evicted_tie_end_pruning() -> void:
	var gd: GameData = TestFixtures.small_game_data()
	var db := WorldDB.new()
	db.add("people", {"id": "p_a", "name": "Alpha", "alive": true, "location_id": "l1"})
	db.add("people", {"id": "p_b", "name": "Beta", "alive": true, "location_id": "l1"})
	var tie_rec := {
		"id": "t_evict_1",
		"a": "p_a",
		"b": "p_b",
		"pin": {},
		"feud": {},
		"soft": {"kind": "friend", "s": 10, "set": 1200 * 4},
		"debt": {},
		"favour": "",
		"outside_cap": "",
	}
	db.add(Ties.TABLE, tie_rec)

	Ties.end_record(gd, db, tie_rec, "evicted", 1200 * 4)
	assert_false(db.has_record(Ties.TABLE, "t_evict_1"), "evicted tie removed from ties table")

	var tie_end_id: String = ""
	for raw_ev in db.all("events"):
		if raw_ev is Dictionary and str((raw_ev as Dictionary).get("type", "")) == "tie_end":
			var ev: Dictionary = raw_ev as Dictionary
			var d: Dictionary = ev.get("data", {}) as Dictionary
			assert_eq(str(d.get("reason", "")), "evicted", "tie_end logs reason == 'evicted'")
			assert_eq(str(d.get("news", "NON_EMPTY")), "", "#79 P1-1: evicted tie_end sets empty/non-truthy 'news'")
			tie_end_id = str(ev.get("id", ""))
	assert_true(tie_end_id != "", "evicted tie_end event logged")

	# Also add a legacy evicted tie_end whose data.news is the string "evicted" (pre-fix saves).
	var legacy_id: String = db.log_event(
		1200,
		1,
		"tie_end",
		"",
		["p_a", "p_b"],
		[],
		[],
		{"reason": "evicted", "news": "evicted"}
	)
	assert_true(db.has_record("events", legacy_id), "legacy evicted tie_end seeded")

	var pruned: int = _Pruning.prune_old_events(db, 1240, "", 10, {}, [], {}, {}, 10)
	assert_true(pruned >= 2, "#79 P1-1: prune_old_events pruned both expired evicted tie_end events (pruned=%d)" % pruned)
	assert_false(db.has_record("events", tie_end_id), "new evicted tie_end pruned after retention window")
	assert_false(db.has_record("events", legacy_id), "legacy 'news':'evicted' tie_end pruned after retention window")


# ---------------------------------------------------------------------------
# 9. 12-Season Native vs GDScript Bit-Identical Parity (AC-NA-14)
# ---------------------------------------------------------------------------


static func _is_map_prod_cache_key(path: String, ks: String) -> bool:
	# Pre-existing documented Tier 2A MapProduction native lazy_pv cache omissions
	# (`world_core_s2_parity_test.gd:81-91`): `local.last_herbs`, `herb_site.by_good`,
	# and `site.settle_w` / `herb_site.settle_w`.
	if ks == "last_herbs" and path.ends_with(".local"):
		return true
	if ks == "by_good" and path.ends_with(".herb_site"):
		return true
	if ks == "settle_w" and (path.ends_with(".site") or path.ends_with(".herb_site")):
		return true
	return false


static func _find_first_parity_diff(
	a: Variant,
	b: Variant,
	path: String,
	float_tol: float = 0.0,
	allow_map_prod_norm: bool = false
) -> String:
	if a is Dictionary and b is Dictionary:
		var da: Dictionary = a as Dictionary
		var db_d: Dictionary = b as Dictionary
		for k in da:
			var ks: String = str(k)
			if allow_map_prod_norm and _is_map_prod_cache_key(path, ks):
				continue
			if not db_d.has(k):
				return "%s: missing key '%s' in gdscript (nat_sz=%d gd_sz=%d)" % [path, ks, da.size(), db_d.size()]
			var sub_path: String = "%s.%s" % [path, ks]
			var sub_tol: float = float_tol
			if allow_map_prod_norm and ks == "production_total" and path.begins_with("tables.provinces."):
				sub_tol = maxf(sub_tol, 1e-9)
			var sub: String = _find_first_parity_diff(da[k], db_d[k], sub_path, sub_tol, allow_map_prod_norm)
			if sub != "":
				return sub
		for k in db_d:
			var ks: String = str(k)
			if allow_map_prod_norm and _is_map_prod_cache_key(path, ks):
				continue
			if not da.has(k):
				return "%s: extra key '%s' in gdscript (nat_sz=%d gd_sz=%d)" % [path, ks, da.size(), db_d.size()]
		return ""
	if a is Array and b is Array:
		var aa: Array = a as Array
		var ab: Array = b as Array
		if aa.size() != ab.size():
			return "%s: array size %d vs %d" % [path, aa.size(), ab.size()]
		for i in aa.size():
			var sub: String = _find_first_parity_diff(aa[i], ab[i], "%s[%d]" % [path, i], float_tol, allow_map_prod_norm)
			if sub != "":
				return sub
		return ""
	if (a is int or a is float) and (b is int or b is float):
		if float_tol > 0.0:
			var fa: float = float(a)
			var fb: float = float(b)
			if absf(fa - fb) > float_tol:
				return "%s: numeric diff %.12f vs %.12f (delta=%s)" % [path, fa, fb, str(absf(fa - fb))]
			return ""
		if a != b:
			return "%s: exact numeric diff <%s> vs <%s>" % [path, str(a), str(b)]
		return ""
	if a != b:
		return "%s: value diff <%s> vs <%s>" % [path, str(a), str(b)]
	return ""


func test_12_season_native_vs_gdscript_bit_identical_parity() -> void:
	WorldSimBackend.force_gdscript = false
	assert_true(
		WorldSimBackend.is_native_available(),
		"native world_core GDExtension must be loaded for AC-NA-14 parity verification"
	)

	var gd: GameData = TestFixtures.small_game_data(false, 40, 20, 20)
	const SEED_V := 74011

	# Part 1: 12-season direct NpcAgencyEngine.tick_season() Native vs GDScript bit-identical hash.
	# Directly exercises visited_cycle_ids index >= 64 (e.g. unclaimed_relics index 271 on p25 step 9).
	var s_ag_nat: GameSession = _new_observer_session(gd, SEED_V)
	var s_ag_gd: GameSession = _new_observer_session(gd, SEED_V)
	assert_eq(
		WorldTicker.sim_projection_hash(s_ag_nat.db),
		WorldTicker.sim_projection_hash(s_ag_gd.db),
		"precondition: direct agency worlds start bit-identical before 12-season run"
	)

	WorldSimBackend.force_gdscript = false
	for step_i in 12:
		_Agency.tick_season(s_ag_nat.db, gd, 1200 * 4 + step_i, SEED_V)

	WorldSimBackend.evict_agency_cache(-1)
	_Agency.evict_db_cache(-1)
	_TravelMatrix.clear_cache()
	WorldSimBackend.force_gdscript = true
	assert_false(WorldSimBackend.is_native_available(), "force_gdscript = true disables native backend")
	for step_i in 12:
		_Agency.tick_season(s_ag_gd.db, gd, 1200 * 4 + step_i, SEED_V)
	WorldSimBackend.force_gdscript = false

	assert_eq(
		s_ag_nat.db.living().size(),
		s_ag_gd.db.living().size(),
		"AC-NA-14 (direct agency): identical living count after 12 seasons"
	)
	assert_eq(
		s_ag_nat.db.count(Ties.TABLE),
		s_ag_gd.db.count(Ties.TABLE),
		"AC-NA-14 (direct agency): identical ties count after 12 seasons"
	)
	assert_eq(
		s_ag_nat.db.count("events"),
		s_ag_gd.db.count("events"),
		"AC-NA-14 (direct agency): identical events count after 12 seasons"
	)
	assert_eq(
		WorldTicker.sim_projection_hash(s_ag_nat.db),
		WorldTicker.sim_projection_hash(s_ag_gd.db),
		"AC-NA-14 (direct agency): exact bit-identical WorldTicker.sim_projection_hash after 12 seasons"
	)

	# Part 2: 12-season full WorldTicker.tick() Native vs GDScript parity.
	WorldSimBackend.evict_agency_cache(-1)
	_Agency.evict_db_cache(-1)
	_TravelMatrix.clear_cache()
	var s_nat: GameSession = _new_observer_session(gd, SEED_V)
	var s_gd: GameSession = _new_observer_session(gd, SEED_V)
	assert_eq(
		WorldTicker.sim_projection_hash(s_nat.db),
		WorldTicker.sim_projection_hash(s_gd.db),
		"precondition: full ticker worlds start bit-identical before 12-season run"
	)

	WorldSimBackend.force_gdscript = false
	for step_i in 12:
		@warning_ignore("integer_division")
		var yr: int = 1200 + int(step_i / 4)
		var sea: int = step_i % 4
		s_nat.ticker.tick(s_nat.rng, yr, sea)

	WorldSimBackend.evict_agency_cache(-1)
	_Agency.evict_db_cache(-1)
	_TravelMatrix.clear_cache()
	WorldSimBackend.force_gdscript = true
	assert_false(WorldSimBackend.is_native_available(), "force_gdscript = true disables native backend")
	for step_i in 12:
		@warning_ignore("integer_division")
		var yr: int = 1200 + int(step_i / 4)
		var sea: int = step_i % 4
		s_gd.ticker.tick(s_gd.rng, yr, sea)
	WorldSimBackend.force_gdscript = false

	assert_eq(
		s_nat.db.living_count(),
		s_gd.db.living_count(),
		"AC-NA-14 (full tick): identical living_count after 12 seasons"
	)
	assert_eq(
		s_nat.db.count(Ties.TABLE),
		s_gd.db.count(Ties.TABLE),
		"AC-NA-14 (full tick): identical ties count after 12 seasons"
	)
	assert_eq(
		s_nat.db.count("events"),
		s_gd.db.count("events"),
		"AC-NA-14 (full tick): identical events count after 12 seasons"
	)

	# Flush deferred SoA/econ/province caches identically before comparing tables.
	var snap_nat: Dictionary = s_nat.db.to_dict(false)
	var snap_gd: Dictionary = s_gd.db.to_dict(false)
	var tbls_nat: Dictionary = snap_nat["tables"] as Dictionary
	var tbls_gd: Dictionary = snap_gd["tables"] as Dictionary

	assert_eq(
		_find_first_parity_diff(tbls_nat["people"], tbls_gd["people"], "tables.people", 0.0, false),
		"",
		"AC-NA-14 (full tick): 100% identical people table (living/dead, agent, location_id, alive)"
	)
	assert_eq(
		_find_first_parity_diff(tbls_nat[Ties.TABLE], tbls_gd[Ties.TABLE], "tables.ties", 0.0, false),
		"",
		"AC-NA-14 (full tick): 100% identical ties table"
	)
	assert_eq(
		_find_first_parity_diff(tbls_nat["events"], tbls_gd["events"], "tables.events", 0.0, false),
		"",
		"AC-NA-14 (full tick): 100% identical events table"
	)
	assert_eq(
		_find_first_parity_diff(
			(tbls_nat["world"] as Dictionary).get("w_npc_arcs", {}),
			(tbls_gd["world"] as Dictionary).get("w_npc_arcs", {}),
			"tables.world.w_npc_arcs",
			0.0,
			false
		),
		"",
		"AC-NA-14 (full tick): 100% identical world.w_npc_arcs"
	)
	assert_eq(
		_find_first_parity_diff(tbls_nat, tbls_gd, "tables", 1e-9, true),
		"",
		"AC-NA-14 (full tick): full WorldDB parity (normalizing only MapProduction settle_w/cache & 1e-9 float ULP)"
	)


# ---------------------------------------------------------------------------
# 10. 40-Season Full-World Seed 11 Bit-Identical Hash Parity (Native vs GDScript)
# ---------------------------------------------------------------------------


func _full_world_game_data_ratings_off() -> GameData:
	var gd: GameData = GameData.load_from(GameData.DEFAULT_DIR)
	assert_true(gd.registry.errors.is_empty(), "full GameData loads without errors")
	if gd.registry.has_file("combat_rankings"):
		gd.file("combat_rankings")["enabled"] = false
	gd.setup(gd.registry)
	gd.freeze()
	return gd


func _new_observer_session_from_snap(gd: GameData, seed_v: int, base_snap: Dictionary) -> GameSession:
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	track_session(s)
	var pre_db: WorldDB = WorldDB.from_dict(base_snap, true, false)
	assert_ok(s.new_game_with_world(seed_v, {}, pre_db, "observer"), "full-world observer session init succeeds")
	return s


func _clear_all_agency_caches() -> void:
	WorldSimBackend.evict_agency_cache(-1)
	_Agency.evict_db_cache(-1)
	_TravelResolver.evict_db_cache(-1)
	_WorldPull.evict_db_cache(-1)
	_TravelMatrix.clear_cache()


func test_40_season_full_world_seed11_bit_identical_parity() -> void:
	WorldSimBackend.force_gdscript = false
	assert_true(
		WorldSimBackend.is_native_available(),
		"native world_core GDExtension must be loaded for 40-season full-world parity verification"
	)

	const SEED_V := 11
	const SEASONS := 40
	var gd: GameData = _full_world_game_data_ratings_off()
	var wg_rng := RandomNumberGenerator.new()
	wg_rng.seed = SEED_V
	var wb := WorldBuilder.new(gd, TestFixtures.tree())
	var base_db: WorldDB = wb.generate(wg_rng, str(SEED_V))
	assert_true(wb.errors.is_empty(), "WorldBuilder full world Seed 11 generates with 0 errors")
	assert_true(base_db.living_count() >= 5000, "full world Seed 11 has >= 5,000 living cultivators")
	var base_snap: Dictionary = base_db.to_dict(false)

	var s_nat: GameSession = _new_observer_session_from_snap(gd, SEED_V, base_snap)
	var s_gd: GameSession = _new_observer_session_from_snap(gd, SEED_V, base_snap)

	s_nat.db.to_dict(false)
	s_gd.db.to_dict(false)
	var hash_nat_s0: String = WorldTicker.sim_projection_hash(s_nat.db)
	var hash_gd_s0: String = WorldTicker.sim_projection_hash(s_gd.db)
	assert_eq(hash_nat_s0, hash_gd_s0, "Seed 11 full world S0: exact bit-identical sim_projection_hash")

	# Native 40-season run (ratings=off).
	_clear_all_agency_caches()
	WorldSimBackend.force_gdscript = false
	var hash_nat_s20: String = ""
	for step_i in SEASONS:
		@warning_ignore("integer_division")
		var yr: int = 1200 + int(step_i / 4)
		var sea: int = step_i % 4
		s_nat.ticker.tick(s_nat.rng, yr, sea)
		if step_i == 19:
			s_nat.db.to_dict(false)
			hash_nat_s20 = WorldTicker.sim_projection_hash(s_nat.db)
	var snap_nat: Dictionary = s_nat.db.to_dict(false)
	var hash_nat_s40: String = WorldTicker.sim_projection_hash(s_nat.db)

	# Forced-GDScript 40-season run (ratings=off).
	_clear_all_agency_caches()
	WorldSimBackend.force_gdscript = true
	assert_false(WorldSimBackend.is_native_available(), "force_gdscript = true disables native backend")
	var hash_gd_s20: String = ""
	for step_i in SEASONS:
		@warning_ignore("integer_division")
		var yr: int = 1200 + int(step_i / 4)
		var sea: int = step_i % 4
		s_gd.ticker.tick(s_gd.rng, yr, sea)
		if step_i == 19:
			s_gd.db.to_dict(false)
			hash_gd_s20 = WorldTicker.sim_projection_hash(s_gd.db)
	var snap_gd: Dictionary = s_gd.db.to_dict(false)
	var hash_gd_s40: String = WorldTicker.sim_projection_hash(s_gd.db)
	WorldSimBackend.force_gdscript = false

	print("[Seed11 40s parity] S0=%s | S20=%s | S40_nat=%s | S40_gd=%s" % [hash_nat_s0, hash_nat_s20, hash_nat_s40, hash_gd_s40])

	assert_eq(hash_nat_s20, hash_gd_s20, "Seed 11 full world S20: exact bit-identical sim_projection_hash")
	assert_eq(hash_nat_s40, hash_gd_s40, "Seed 11 full world S40: exact bit-identical sim_projection_hash")

	# Verify 0 table diffs across core simulation tables (deferred SoA/econ caches flushed above).
	var tbls_nat: Dictionary = snap_nat["tables"] as Dictionary
	var tbls_gd: Dictionary = snap_gd["tables"] as Dictionary

	for tbl_name in ["people", "places", "provinces", "markets", Ties.TABLE, "events"]:
		assert_eq(
			_find_first_parity_diff(tbls_nat[tbl_name], tbls_gd[tbl_name], "tables.%s" % tbl_name, 0.0, false),
			"",
			"Seed 11 full world S40: 0 table diffs in %s" % tbl_name
		)
	assert_eq(
		_find_first_parity_diff(
			(tbls_nat["world"] as Dictionary).get("w_npc_arcs", {}),
			(tbls_gd["world"] as Dictionary).get("w_npc_arcs", {}),
			"tables.world.w_npc_arcs",
			0.0,
			false
		),
		"",
		"Seed 11 full world S40: 0 table diffs in world.w_npc_arcs"
	)
