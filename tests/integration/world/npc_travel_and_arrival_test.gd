extends DaoTestSuite
## Integration tests for Story 3.2 — Multi-Season NPC Travel, Save/Reload Mid-Transit Continuity,
## Arrival `location_id` + `mark_hook_dirty` Sync, and God-Mode `relocate_npc` Travel Clearing
## (`EPIC-NA-01` Story 3.2; `ADR-0017` Decision 5.3; `design/gdd/npc-agency-and-arcs.md` #51 Formula C).

const Agency := preload("res://src/gameplay/world/npc_agency_engine.gd")
const TravelResolver := preload("res://src/gameplay/world/npc_travel_resolver.gd")
const TravelMatrix := preload("res://src/gameplay/world/npc_travel_cost_matrix.gd")


func after_test() -> void:
	Agency.evict_db_cache(-1)
	TravelMatrix.clear_cache()
	super.after_test()


func _loaded_state_hash(gd: GameData, s: GameSession) -> String:
	var snap: Dictionary = s.to_dict(true)
	var llm_n := LlmService.new(gd)
	llm_n.enabled = false
	var tmp := GameSession.new(gd, llm_n, TestFixtures.tree())
	tmp.ratings_background = false
	assert_ok(tmp.load_dict(snap), "symmetric load_dict normalization succeeds")
	tmp.db.to_dict(false)
	var h: String = WorldTicker.sim_projection_hash(tmp.db)
	tmp.shutdown()
	return h


func _new_observer_session(gd: GameData, seed_v: int) -> GameSession:
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	track_session(s)
	var pre_db: WorldDB = TestFixtures.cached_world(seed_v, gd)
	assert_ok(s.new_game_with_world(seed_v, {}, pre_db, "observer"), "observer session init succeeds")
	return s


func _find_multi_season_trip(
	gd: GameData, db: WorldDB, origin_id: String, realm_index: int, min_eta: int = 3, max_eta: int = 5
) -> Dictionary:
	var matrix: TravelMatrix = TravelMatrix.get_or_build(gd, db)
	var place_ids: Array = db.table_view("places").keys()
	place_ids.sort()
	for raw_pid in place_ids:
		var cand: String = str(raw_pid)
		if cand == "" or cand == origin_id:
			continue
		var pl: Dictionary = db.peek_record("places", cand)
		if bool(pl.get("hidden", false)):
			continue
		var eta: int = matrix.eta_seasons(origin_id, cand, realm_index, 12, 1.0)
		if eta >= min_eta and eta <= max_eta:
			return {"dest_id": cand, "eta": eta}
	return {}


func _pick_living_non_beast_npc(db: WorldDB, preferred_realm: int = 0) -> Dictionary:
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


func test_multi_season_travel_save_reload_mid_transit_bit_identical_and_arrival_hook_dirty() -> void:
	var gd: GameData = TestFixtures.small_game_data(false, 40, 20, 20)
	const SEED_V := 63201

	# Create two identical observer sessions so we can compare an uninterrupted control run
	# against a mid-transit save/reload (`to_dict()` / `load_dict()`) run.
	var s_ctrl: GameSession = _new_observer_session(gd, SEED_V)
	var s_save: GameSession = _new_observer_session(gd, SEED_V)

	var traveler: Dictionary = _pick_living_non_beast_npc(s_ctrl.db, 0)
	assert_false(traveler.is_empty(), "found living cultivator for travel integration test")
	var pid: String = str(traveler["id"])
	var origin_id: String = str(traveler["location_id"])
	var realm_idx: int = int(traveler.get("realm_index", 0))

	var trip: Dictionary = _find_multi_season_trip(gd, s_ctrl.db, origin_id, realm_idx, 3, 5)
	if trip.is_empty():
		trip = _find_multi_season_trip(gd, s_ctrl.db, origin_id, realm_idx, 2, 8)
	assert_false(trip.is_empty(), "found reachable 3..5-season destination from %s" % origin_id)
	var dest_id: String = str(trip["dest_id"])
	var expected_eta: int = int(trip["eta"])
	assert_true(expected_eta >= 2, "trip spans multiple seasons (eta=%d)" % expected_eta)

	# Keep the traveler young & healthy so natural old-age death doesn't interrupt the 3..5-season transit.
	for sess in [s_ctrl, s_save]:
		var db_x: WorldDB = (sess as GameSession).db
		var rec: Dictionary = db_x.get_record("people", pid)
		rec["age"] = 25.0
		db_x.put("people", rec)
		var st_res: Dictionary = TravelResolver.start_travel(
			db_x, gd, pid, dest_id, "wander_for_fate", "fate", ""
		)
		assert_ok(st_res, "start_travel succeeded on %s -> %s (eta=%d)" % [origin_id, dest_id, expected_eta])

	# Advance 1 season via full WorldTicker (with S8.3 live!) -> traveler is mid-transit.
	assert_ok(s_ctrl.observer_step("1x", {"preset": "quiet"}, {}), "ctrl season 1 tick")
	assert_ok(s_save.observer_step("1x", {"preset": "quiet"}, {}), "save season 1 tick")

	var mid_rec: Dictionary = s_save.db.peek_record("people", pid)
	assert_eq(str(mid_rec["location_id"]), origin_id, "still at origin mid-transit")
	var mid_tr: Dictionary = (mid_rec["agent"] as Dictionary).get("travel", {}) as Dictionary
	assert_eq(int(mid_tr.get("eta_seasons", -1)), expected_eta - 1, "eta_seasons decremented by 1 mid-transit")
	assert_eq(str(mid_tr.get("dest_id", "")), dest_id, "dest_id preserved mid-transit")
	assert_false(mid_tr.has("waypoints"), "waypoints never persisted in save state")

	# Save mid-transit and reload into a brand-new GameSession (evicting caches first to force cold index rebuild!).
	var snap_dict: Dictionary = s_save.to_dict(true)
	Agency.evict_db_cache(-1)

	var llm_r := LlmService.new(gd)
	llm_r.enabled = false
	var s_reloaded := GameSession.new(gd, llm_r, TestFixtures.tree())
	s_reloaded.ratings_background = false
	track_session(s_reloaded)
	assert_ok(s_reloaded.load_dict(snap_dict), "mid-transit load_dict succeeds")

	var rel_mid_tr: Dictionary = (s_reloaded.db.peek_record("people", pid)["agent"] as Dictionary).get("travel", {}) as Dictionary
	assert_eq(int(rel_mid_tr.get("eta_seasons", -1)), expected_eta - 1, "reloaded eta_seasons preserved")
	assert_eq(str(rel_mid_tr.get("route_step_id", "")), str(mid_tr.get("route_step_id", "")), "reloaded route_step_id preserved")
	assert_true(
		TravelResolver.active_traveler_ids(s_reloaded.db).has(pid),
		"lazy traveler index cleanly rebuilt from loaded WorldDB"
	)

	# Finish remaining seasons up to arrival on BOTH uninterrupted control and reloaded session.
	var remaining: int = expected_eta - 1
	for step_i in range(remaining):
		# Clear hook dirty right before the final arrival season so we can verify mark_hook_dirty(pid) fires on arrival.
		if step_i == remaining - 1:
			s_reloaded.db.take_hook_dirty()
		assert_ok(s_ctrl.observer_step("1x", {"preset": "quiet"}, {}), "ctrl remaining tick %d" % step_i)
		assert_ok(s_reloaded.observer_step("1x", {"preset": "quiet"}, {}), "reloaded remaining tick %d" % step_i)

	# Verify arrival updated location_id, cleared agent.travel, and fired mark_hook_dirty(pid).
	var p_arr_rel: Dictionary = s_reloaded.db.peek_record("people", pid)
	var p_arr_ctrl: Dictionary = s_ctrl.db.peek_record("people", pid)
	assert_eq(str(p_arr_rel["location_id"]), dest_id, "reloaded traveler arrived at exact dest_id")
	assert_eq(str(p_arr_ctrl["location_id"]), dest_id, "control traveler arrived at exact dest_id")
	var ag_rel: Dictionary = p_arr_rel.get("agent", {}) as Dictionary if p_arr_rel.get("agent", null) is Dictionary else {}
	assert_false(ag_rel.has("travel"), "agent.travel cleared on arrival")
	assert_false(TravelResolver.active_traveler_ids(s_reloaded.db).has(pid), "traveler removed from active index on arrival")

	# Verify exact bit-identical sim_projection_hash between uninterrupted control and mid-transit save/reload!
	# Normalize one-time load_dict() schema defaults symmetrically (matching observer_speed_invariance_test).
	var ctrl_hash: String = _loaded_state_hash(gd, s_ctrl)
	var rel_hash: String = _loaded_state_hash(gd, s_reloaded)
	assert_eq(
		rel_hash,
		ctrl_hash,
		"mid-transit save/reload yields bit-identical WorldTicker.sim_projection_hash vs uninterrupted run"
	)

	# Also verify mark_hook_dirty fires directly on TravelResolver arrival.
	var arrival_dirty_check_trip: Dictionary = _find_multi_season_trip(gd, s_reloaded.db, dest_id, realm_idx, 1, 2)
	if not arrival_dirty_check_trip.is_empty():
		var d2: String = str(arrival_dirty_check_trip["dest_id"])
		var e2: int = int(arrival_dirty_check_trip["eta"])
		assert_ok(TravelResolver.start_travel(s_reloaded.db, gd, pid, d2, "wander_for_fate", "fate", ""))
		for k in range(e2):
			if k == e2 - 1:
				s_reloaded.db.take_hook_dirty()
			TravelResolver.step_season(s_reloaded.db, gd, s_reloaded.season_index() + k + 1)
		assert_true(s_reloaded.db.take_hook_dirty().has(pid), "arrival fires WorldDB.mark_hook_dirty(pid)")


func test_god_mode_relocate_npc_clears_active_travel_and_prevents_snapback() -> void:
	var gd: GameData = TestFixtures.small_game_data(false, 40, 20, 20)
	var s: GameSession = _new_observer_session(gd, 63202)
	assert_ok(s.enable_sandbox_mode(), "enable sandbox mode")

	var traveler: Dictionary = _pick_living_non_beast_npc(s.db, 0)
	var pid: String = str(traveler["id"])
	var origin_id: String = str(traveler["location_id"])
	var realm_idx: int = int(traveler.get("realm_index", 0))
	var trip: Dictionary = _find_multi_season_trip(gd, s.db, origin_id, realm_idx, 2, 6)
	assert_false(trip.is_empty(), "found multi-season trip for relocate test")
	var dest_id: String = str(trip["dest_id"])

	# Pick a third distinct place for God-Mode relocation.
	var relocate_place: String = ""
	for raw_pl in s.db.table_view("places"):
		var plid: String = str(raw_pl)
		if plid != origin_id and plid != dest_id and not bool((s.db.table_view("places")[plid] as Dictionary).get("hidden", false)):
			relocate_place = plid
			break
	assert_true(relocate_place != "", "found distinct third place for God-Mode relocation")

	var rec_y: Dictionary = s.db.get_record("people", pid)
	rec_y["age"] = 25.0
	s.db.put("people", rec_y)

	assert_ok(TravelResolver.start_travel(s.db, gd, pid, dest_id, "wander_for_fate", "fate", ""), "NPC starts multi-season travel")
	assert_true(TravelResolver.active_traveler_ids(s.db).has(pid), "NPC in active_traveler_ids before God-Mode relocate")

	var rel_res: Dictionary = s.god_mode_op("relocate_npc", {"target_id": pid, "place_id": relocate_place})
	assert_ok(rel_res, "God-Mode relocate_npc succeeds")
	assert_eq(str(s.db.peek_record("people", pid)["location_id"]), relocate_place, "NPC moved to relocate_place")
	var ag_after: Variant = s.db.peek_record("people", pid).get("agent", null)
	assert_false(ag_after is Dictionary and (ag_after as Dictionary).has("travel"), "agent.travel cleared by relocate_npc")
	assert_false(
		TravelResolver.active_traveler_ids(s.db).has(pid),
		"NpcTravelResolver lazy index cleared by relocate_npc"
	)

	# Step travel directly: NPC MUST NOT snap back toward old dest_id!
	var step_res: Dictionary = TravelResolver.step_season(s.db, gd, s.season_index() + 1)
	assert_eq(str(s.db.peek_record("people", pid)["location_id"]), relocate_place, "NPC does not snap back after relocate_npc")
	for raw_arr in step_res["arrived"] as Array:
		assert_true(str((raw_arr as Dictionary).get("pid", "")) != pid, "relocated NPC does not arrive at stale dest_id")
