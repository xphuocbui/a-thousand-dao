extends DaoTestSuite
## Unit tests for NpcTravelResolver and NpcColocationResolver
## (EPIC-NA-01 Story 3.2; ADR-0017 Decision 5.3; design/gdd/npc-agency-and-arcs.md #51 Formulas C, H, I).


const Matrix := preload("res://src/gameplay/world/npc_travel_cost_matrix.gd")
const TravelResolver := preload("res://src/gameplay/world/npc_travel_resolver.gd")
const ColocResolver := preload("res://src/gameplay/world/npc_colocation_resolver.gd")


func after_test() -> void:
	TravelResolver.evict_db_cache(-1)
	Matrix.clear_cache()
	super.after_test()


func _make_synthetic_gd(cont: Dictionary) -> GameData:
	var reg := DataRegistry.new()
	var travel_rules: Dictionary = {
		"speed": {
			"road": 54.0,
			"sea": 90.0,
			"wilderness": 18.0,
			"flight": {
				"truc_co": 135.0,
				"ket_dan": 200.0,
				"nguyen_anh": 290.0,
				"hoa_than": 400.0,
			},
		},
		"travel_speed_floor": 0.25,
	}
	reg.set_file(Matrix.CONTINENT_FILE, cont)
	reg.set_file(Matrix.TRAVEL_RULES_FILE, travel_rules)
	var gd := GameData.new()
	gd.setup(reg)
	return gd


func _make_linear_topology_gd() -> GameData:
	# 5 connected road hubs (each edge cost = 54.0 -> exactly 1.0 season on foot),
	# plus 1 far road hub (edge cost = 702.0 -> 13.0 seasons > 12 max),
	# plus 2 disconnected hubs on a separate island component,
	# plus flight corridor hubs spaced 200 tiles apart (600 tiles total -> 3.0 seasons at realm 2 v_fly=200).
	var cont := {
		"map_version": "unit_travel_resolver_linear_v1",
		"places": [
			{"id": 1, "tile": [0, 0]},
			{"id": 2, "tile": [54, 0]},
			{"id": 3, "tile": [108, 0]},
			{"id": 4, "tile": [162, 0]},
			{"id": 5, "tile": [216, 0]},
			{"id": 6, "tile": [918, 0]},
			{"id": 7, "tile": [2000, 2000]},
			{"id": 8, "tile": [2054, 2000]},
			{"id": 9, "tile": [0, 200]},
			{"id": 10, "tile": [0, 400]},
			{"id": 11, "tile": [0, 600]},
		],
		"routes": [
			{"a": 1, "b": 2, "kind": "road", "tiles": 54.0, "cost": 54.0},
			{"a": 2, "b": 3, "kind": "road", "tiles": 54.0, "cost": 54.0},
			{"a": 3, "b": 4, "kind": "road", "tiles": 54.0, "cost": 54.0},
			{"a": 4, "b": 5, "kind": "road", "tiles": 54.0, "cost": 54.0},
			{"a": 5, "b": 6, "kind": "road", "tiles": 702.0, "cost": 702.0},
			{"a": 7, "b": 8, "kind": "road", "tiles": 54.0, "cost": 54.0},
		],
	}
	return _make_synthetic_gd(cont)


func _make_topology_db(n_places: int = 11) -> WorldDB:
	var db := WorldDB.new()
	for i in range(1, n_places + 1):
		db.add("places", {"id": "l%d" % i, "continent_id": i, "name": "Place %d" % i})
	return db


func _add_npc(
	db: WorldDB,
	pid: String,
	loc: String,
	realm_index: int = 0,
	extra: Dictionary = {}
) -> Dictionary:
	var rec := {
		"id": pid,
		"name": "NPC %s" % pid,
		"alive": true,
		"is_beast": false,
		"is_player": false,
		"location_id": loc,
		"realm_index": realm_index,
		"stage": 0,
		"age": 30.0,
		"power": 100.0,
		"linh_thach": 50.0,
	}
	for k in extra:
		rec[k] = extra[k]
	db.add("people", rec)
	return db.peek_record("people", pid)


# --- 1. Formula C Countdown & Proportional Waypoint Stepping (Ground & Flight) --------------------


func test_ground_countdown_proportional_waypoints_and_arrival_hook_dirty() -> void:
	var gd := _make_linear_topology_gd()
	var db := _make_topology_db()
	_add_npc(db, "p1", "l1", 0, {"agent": {"tier": 1, "sticky_tier": 1}})
	db.take_hook_dirty()

	var start_res: Dictionary = TravelResolver.start_travel(
		db, gd, "p1", "l5", "seek_breakthrough", "rival", ""
	)
	assert_true(bool(start_res.get("ok", false)), "4-hop ground trip starts cleanly")
	var tr: Dictionary = start_res["travel"] as Dictionary
	assert_eq(int(tr["eta_seasons"]), 4, "4 road hops at 1 season/hop -> eta = 4")
	assert_eq(int(tr["total_seasons"]), 4, "total_seasons == 4")
	assert_eq(str(tr["route_step_id"]), "l1", "initial route_step_id is origin_id")
	assert_false(tr.has("waypoints"), "compact persisted travel MUST NOT store waypoints")
	assert_eq(TravelResolver.active_traveler_ids(db), PackedStringArray(["p1"]), "p1 registered in lazy traveling index")

	# Season 1: eta 4 -> 3; path=[l1,l2,l3,l4,l5] (len 5), floor(5 * 1/4) = 1 -> l2
	var s1: Dictionary = TravelResolver.step_season(db, gd, 4801)
	assert_eq(int(s1["stepped"]), 1)
	assert_eq((s1["arrived"] as Array).size(), 0)
	assert_eq(int(s1["cancelled"]), 0)
	var p1: Dictionary = db.peek_record("people", "p1")
	assert_eq(str(p1["location_id"]), "l1", "still at origin mid-transit")
	assert_eq(int((p1["agent"]["travel"] as Dictionary)["eta_seasons"]), 3)
	assert_eq(str((p1["agent"]["travel"] as Dictionary)["route_step_id"]), "l2", "proportional waypoint step 1 -> l2")

	# Season 2: eta 3 -> 2; floor(5 * 2/4) = 2 -> l3
	var s2: Dictionary = TravelResolver.step_season(db, gd, 4802)
	assert_eq(int(s2["stepped"]), 1)
	p1 = db.peek_record("people", "p1")
	assert_eq(int((p1["agent"]["travel"] as Dictionary)["eta_seasons"]), 2)
	assert_eq(str((p1["agent"]["travel"] as Dictionary)["route_step_id"]), "l3", "proportional waypoint step 2 -> l3")

	# Season 3: eta 2 -> 1; floor(5 * 3/4) = 3 -> l4
	var s3: Dictionary = TravelResolver.step_season(db, gd, 4803)
	assert_eq(int(s3["stepped"]), 1)
	p1 = db.peek_record("people", "p1")
	assert_eq(int((p1["agent"]["travel"] as Dictionary)["eta_seasons"]), 1)
	assert_eq(str((p1["agent"]["travel"] as Dictionary)["route_step_id"]), "l4", "proportional waypoint step 3 -> l4")

	# Season 4: eta 1 -> 0 => ARRIVAL at l5!
	var s4: Dictionary = TravelResolver.step_season(db, gd, 4804)
	assert_eq(int(s4["stepped"]), 1)
	assert_eq(int(s4["cancelled"]), 0)
	var arrived: Array = s4["arrived"] as Array
	assert_eq(arrived.size(), 1, "p1 arrived on season 4")
	var arr0: Dictionary = arrived[0] as Dictionary
	assert_eq(str(arr0["pid"]), "p1")
	assert_eq(str(arr0["origin_id"]), "l1")
	assert_eq(str(arr0["dest_id"]), "l5")
	assert_eq(str(arr0["goal_id"]), "seek_breakthrough")
	assert_eq(str(arr0["hook_kind"]), "rival")

	p1 = db.peek_record("people", "p1")
	assert_eq(str(p1["location_id"]), "l5", "arrival updates location_id to dest_id")
	assert_false((p1["agent"] as Dictionary).has("travel"), "agent.travel cleared on arrival")
	assert_eq(int((p1["agent"] as Dictionary).get("last_notable_season", -1)), 4804, "Tier-1 arrival stamps last_notable_season")
	assert_eq(TravelResolver.active_traveler_ids(db).size(), 0, "p1 removed from lazy traveling index on arrival")
	var dirty_hooks: Array = db.take_hook_dirty()
	assert_true(dirty_hooks.has("p1"), "arrival calls db.mark_hook_dirty(pid)")


func test_flight_realm2_countdown_and_corridor_waypoint_stepping() -> void:
	var gd := _make_linear_topology_gd()
	var db := _make_topology_db()
	# Ket Dan (realm 2, v_fly = 200 tiles/season): l1 (0,0) -> l11 (0,600) = 3.0 seasons, passing l9 (0,200) and l10 (0,400).
	_add_npc(db, "p_fly", "l1", 2)

	var res: Dictionary = TravelResolver.start_travel(db, gd, "p_fly", "l11", "wander_for_fate", "fate")
	assert_true(bool(res.get("ok", false)), "realm 2 flight starts cleanly")
	var tr: Dictionary = res["travel"] as Dictionary
	assert_eq(int(tr["eta_seasons"]), 3, "600 tiles / 200 tiles/season == 3 seasons")
	assert_eq(str(tr["route_step_id"]), "l1")

	var s1: Dictionary = TravelResolver.step_season(db, gd, 4810)
	assert_eq(int(s1["stepped"]), 1)
	var step1_id: String = str((db.peek_record("people", "p_fly")["agent"]["travel"] as Dictionary)["route_step_id"])
	assert_true(step1_id == "l9" or step1_id == "l10", "flight step 1 advances to intermediate flight corridor waypoint (%s)" % step1_id)

	var s2: Dictionary = TravelResolver.step_season(db, gd, 4811)
	assert_eq(int(s2["stepped"]), 1)
	var step2_id: String = str((db.peek_record("people", "p_fly")["agent"]["travel"] as Dictionary)["route_step_id"])
	assert_true(step2_id == "l10" or step2_id == "l11", "flight step 2 advances further along flight corridor (%s)" % step2_id)

	var s3: Dictionary = TravelResolver.step_season(db, gd, 4812)
	assert_eq((s3["arrived"] as Array).size(), 1)
	var p_after: Dictionary = db.peek_record("people", "p_fly")
	assert_eq(str(p_after["location_id"]), "l11", "flight arrival sets location_id = l11")
	assert_false(p_after.has("agent"), "idle Tier-2 default agent dict omitted after arrival")


# --- 2. Unreachable, Same-Place & > 12-Season Disqualification (Zero Mutation) --------------------


func test_unreachable_same_place_and_over_12_disqualified_with_zero_mutation() -> void:
	var gd := _make_linear_topology_gd()
	var db := _make_topology_db()
	_add_npc(db, "p_walk", "l1", 0)
	_add_npc(db, "p_dead", "l1", 0, {"alive": false})
	_add_npc(db, "p_beast", "l1", 0, {"is_beast": true})
	_add_npc(db, "p_player", "l1", 0, {"is_player": true})

	# Disconnected island component l1 -> l7 (foot realm 0)
	var r_iso: Dictionary = TravelResolver.start_travel(db, gd, "p_walk", "l7")
	assert_false(bool(r_iso.get("ok", true)), "disconnected ground destination disqualified")
	assert_eq(str(r_iso.get("reason", "")), "unreachable")
	assert_false(db.peek_record("people", "p_walk").has("agent"), "zero mutation on unreachable reject")

	# Same-place l1 -> l1
	var r_same: Dictionary = TravelResolver.start_travel(db, gd, "p_walk", "l1")
	assert_false(bool(r_same.get("ok", true)), "same-place travel disqualified")
	assert_eq(str(r_same.get("reason", "")), "same_place")
	assert_false(db.peek_record("people", "p_walk").has("agent"), "zero mutation on same-place reject")

	# > 12 seasons: l1 -> l6 costs 4 + 13 = 17 seasons on foot (> 12 max)
	var r_far: Dictionary = TravelResolver.start_travel(db, gd, "p_walk", "l6", "", "", "", 1.0, 12)
	assert_false(bool(r_far.get("ok", true)), "trip > 12 seasons disqualified without teleporting")
	assert_eq(str(r_far.get("reason", "")), "exceeds_max_seasons")
	assert_false(db.peek_record("people", "p_walk").has("agent"), "zero mutation on > 12 reject")

	# Dead, beast, player rejected with zero mutation
	assert_false(bool(TravelResolver.start_travel(db, gd, "p_dead", "l2").get("ok", true)))
	assert_false(bool(TravelResolver.start_travel(db, gd, "p_beast", "l2").get("ok", true)))
	assert_false(bool(TravelResolver.start_travel(db, gd, "p_player", "l2").get("ok", true)))
	assert_eq(TravelResolver.active_traveler_ids(db).size(), 0, "no disqualified NPC entered active-traveler index")


# --- 3. Mid-Transit Destination Invalidation Cleanup ----------------------------------------------


func test_mid_transit_invalidation_clears_travel_for_target_death_cycle_auction_and_war() -> void:
	var gd := _make_linear_topology_gd()
	var db := _make_topology_db()
	_add_npc(db, "p_hunter", "l1", 0)
	_add_npc(db, "p_target", "l4", 0)
	_add_npc(db, "p_delver", "l1", 0)
	_add_npc(db, "p_bidder", "l1", 0)
	_add_npc(db, "p_soldier", "l1", 0)

	# Seed active auction & war records
	db.add("auctions", {"id": "auc_live", "place_id": "l4", "status": "open", "fire_season": 4810})
	db.add("world", {"id": SectPolitics.WARS, "wars": [{"id": "war_1", "a": "s1", "d": "s2"}]})

	var snap_open := {
		"abs_season": 4801,
		"secret_realms": [{"place_id": "l4", "cycle_id": "cyc_sr_1", "cycle_type": "secret_realm"}],
		"_sr_place_set": {"l4": true},
		"auction_venues": [{"place_id": "l4", "auction_id": "auc_live", "status": "open"}],
		"_auction_place_set": {"l4": true},
		"war_fronts": {"s1": ["l4"]},
		"_war_place_set": {"l4": true},
	}

	assert_true(bool(TravelResolver.start_travel(db, gd, "p_hunter", "l4", "hunt_rival", "vendetta", "p_target").get("ok", false)))
	assert_true(bool(TravelResolver.start_travel(db, gd, "p_delver", "l4", "explore_secret_realm", "secret_realm", "cyc_sr_1").get("ok", false)))
	assert_true(bool(TravelResolver.start_travel(db, gd, "p_bidder", "l4", "trade_or_auction", "auction", "auc_live").get("ok", false)))
	assert_true(bool(TravelResolver.start_travel(db, gd, "p_soldier", "l4", "serve_sect", "war", "war_1").get("ok", false)))

	# Season 1: all 4 destinations are still valid -> all 4 step cleanly (eta 3 -> 2).
	var s1: Dictionary = TravelResolver.step_season(db, gd, 4801, snap_open)
	assert_eq(int(s1["stepped"]), 4, "all 4 travelers step while destinations remain valid")
	assert_eq(int(s1["cancelled"]), 0)

	# Invalidate all 4 mid-transit destinations!
	var tgt: Dictionary = db.get_record("people", "p_target")
	tgt["alive"] = false
	db.put("people", tgt)
	var auc: Dictionary = db.get_record("auctions", "auc_live")
	auc["status"] = "settled"
	db.put("auctions", auc)
	db.put("world", {"id": SectPolitics.WARS, "wars": []})

	var snap_closed := {
		"abs_season": 4802,
		"secret_realms": [],
		"_sr_place_set": {},
		"auction_venues": [],
		"_auction_place_set": {},
		"war_fronts": {},
		"_war_place_set": {},
	}

	var s2: Dictionary = TravelResolver.step_season(db, gd, 4802, snap_closed)
	assert_eq(int(s2["stepped"]), 0, "no invalidated traveler advances")
	assert_eq(int(s2["cancelled"]), 4, "all 4 invalidated travelers cancelled cleanly")
	assert_eq((s2["arrived"] as Array).size(), 0)
	for pid in ["p_hunter", "p_delver", "p_bidder", "p_soldier"]:
		var rec: Dictionary = db.peek_record("people", pid)
		assert_eq(str(rec["location_id"]), "l1", "%s stays at origin after invalidation" % pid)
		var ag: Dictionary = rec.get("agent", {}) as Dictionary
		assert_false(ag.has("travel"), "%s agent.travel cleared" % pid)
	assert_eq(TravelResolver.active_traveler_ids(db).size(), 0, "all invalidated travelers removed from index")


# --- 4. God-Mode Relocation Seam (`clear_travel`) & Cache Eviction --------------------------------


func test_clear_travel_god_mode_relocation_prevents_snapback_and_preserves_agent_fields() -> void:
	var gd := _make_linear_topology_gd()
	var db := _make_topology_db()
	_add_npc(db, "p_reloc", "l1", 0, {"agent": {"tier": 0, "sticky_tier": 0, "ambitions": ["seek_breakthrough"]}})

	var res: Dictionary = TravelResolver.start_travel(db, gd, "p_reloc", "l5", "seek_breakthrough", "rival")
	assert_true(bool(res.get("ok", false)))
	assert_eq(TravelResolver.active_traveler_ids(db), PackedStringArray(["p_reloc"]))

	# Simulate God-Mode relocation to l3 + clear_travel()
	db.sync_purse("p_reloc")
	var rec: Dictionary = db.get_record("people", "p_reloc")
	rec["location_id"] = "l3"
	db.put("people", rec)
	var cleared: bool = TravelResolver.clear_travel(db, "p_reloc")
	assert_true(cleared, "clear_travel returns true when travel existed")
	assert_false(TravelResolver.clear_travel(db, "p_reloc"), "second clear_travel is idempotent false")
	assert_eq(TravelResolver.active_traveler_ids(db).size(), 0, "removed from active-traveler index")

	var after_clear: Dictionary = db.peek_record("people", "p_reloc")
	assert_true(after_clear.has("agent"), "Tier-0 agent fields preserved")
	var ag: Dictionary = after_clear["agent"] as Dictionary
	assert_false(ag.has("travel"), "agent.travel removed")
	assert_eq(int(ag.get("tier", -1)), 0, "tier field preserved")
	assert_eq(str(ag.get("state", "")), TravelResolver.STATE_IDLE, "state returned to IDLE_CULTIVATING")

	# Advance 5 seasons: NPC MUST NOT snap back to l5!
	for step_i in 5:
		var st: Dictionary = TravelResolver.step_season(db, gd, 4820 + step_i)
		assert_eq(int(st["stepped"]), 0)
		assert_eq((st["arrived"] as Array).size(), 0)
	assert_eq(str(db.peek_record("people", "p_reloc")["location_id"]), "l3", "relocated NPC stays at l3 without snapback")


func test_evict_db_cache_clears_and_lazily_rebootstraps_cleanly() -> void:
	var gd := _make_linear_topology_gd()
	var db := _make_topology_db()
	_add_npc(db, "p_a", "l1", 0)
	_add_npc(db, "p_b", "l2", 0)

	assert_true(bool(TravelResolver.start_travel(db, gd, "p_a", "l4").get("ok", false)))
	assert_true(bool(TravelResolver.start_travel(db, gd, "p_b", "l5").get("ok", false)))
	assert_eq(TravelResolver.active_traveler_ids(db), PackedStringArray(["p_a", "p_b"]))

	var db_id: int = db.get_instance_id()
	TravelResolver.evict_db_cache(db_id)
	assert_false(TravelResolver._traveling_ids_by_db.has(db_id), "evict_db_cache(db_id) removes db entry")

	# Next query lazily re-bootstraps from WorldDB table_view without losing travelers!
	assert_eq(TravelResolver.active_traveler_ids(db), PackedStringArray(["p_a", "p_b"]), "lazy re-bootstrap recovers travelers")
	assert_true(TravelResolver._traveling_ids_by_db.has(db_id))

	TravelResolver.evict_db_cache(-1)
	assert_true(TravelResolver._traveling_ids_by_db.is_empty(), "evict_db_cache(-1) clears all cached dbs with zero leaks")


# --- 5. NpcColocationResolver Core Contracts (Resident Intersection, Cap=3, Priority, Replay) -----


func test_colocation_resident_intersection_disjoint_cap_and_world_priority() -> void:
	var gd := game_data()
	var db := _make_topology_db(3)
	# Seed 10 converging agents at l1:
	# - p01 & p02: active arc leads (highest priority)
	# - p03 & p04: Tier-0 spotlights (second priority)
	# - p05 & p06: blood feud pair (third priority; p06 is stationary resident!)
	# - p07..p10: Tier-2 rivals with observer_watched = true on p09 & p10 (MUST NOT outrank arc/t0/feud!)
	_add_npc(db, "p01", "l1", 1, {"agent": {"tier": 1, "arc_id": "arc_1"}})
	_add_npc(db, "p02", "l1", 1, {"agent": {"tier": 1, "arc_id": "arc_1"}})
	_add_npc(db, "p03", "l1", 3, {"agent": {"tier": 0}})
	_add_npc(db, "p04", "l1", 3, {"agent": {"tier": 0}})
	_add_npc(db, "p05", "l1", 1)
	_add_npc(db, "p06", "l1", 1) # stationary resident target
	_add_npc(db, "p07", "l1", 0)
	_add_npc(db, "p08", "l1", 0)
	_add_npc(db, "p09", "l1", 0, {"observer_watched": true})
	_add_npc(db, "p10", "l1", 0, {"observer_watched": true})
	Ties.set_feud(gd, db, "p05", "p06", 4800, {"cause": {"kind": "unit_test"}})

	var arrivals: Array = [
		{"pid": "p01", "origin_id": "l2", "dest_id": "l1", "goal_id": "hunt_rival", "hook_kind": "rival"},
		{"pid": "p02", "origin_id": "l2", "dest_id": "l1", "goal_id": "hunt_rival", "hook_kind": "rival"},
		{"pid": "p03", "origin_id": "l2", "dest_id": "l1", "goal_id": "hunt_rival", "hook_kind": "rival"},
		{"pid": "p04", "origin_id": "l2", "dest_id": "l1", "goal_id": "hunt_rival", "hook_kind": "rival"},
		{"pid": "p05", "origin_id": "l2", "dest_id": "l1", "goal_id": "hunt_rival", "hook_kind": "vendetta", "dest_ref_id": "p06"},
		{"pid": "p07", "origin_id": "l2", "dest_id": "l1", "goal_id": "hunt_rival", "hook_kind": "rival"},
		{"pid": "p08", "origin_id": "l2", "dest_id": "l1", "goal_id": "hunt_rival", "hook_kind": "rival"},
		{"pid": "p09", "origin_id": "l2", "dest_id": "l1", "goal_id": "hunt_rival", "hook_kind": "rival"},
		{"pid": "p10", "origin_id": "l2", "dest_id": "l1", "goal_id": "hunt_rival", "hook_kind": "rival"},
	]

	# Force trigger prob = 1.0 and spar = 1.0 so we deterministically verify exact top-3 disjoint priority order.
	var test_cfg := {
		"max_coloc_shortlist": 16,
		"max_coloc_encounters_per_place": 3,
		"coloc_prob_min": 1.0,
		"coloc_prob_max": 1.0,
		"coloc_outcome_weights_by_hook": {
			"blood_feud": {"lethal": 0.0, "spar": 1.0, "bond": 0.0, "trade": 0.0},
			"rival": {"lethal": 0.0, "spar": 1.0, "bond": 0.0, "trade": 0.0},
		},
	}

	var res: Dictionary = ColocResolver.resolve_season(db, gd, 4805, 42, arrivals, null, null, test_cfg)
	assert_eq(int(res["encounters"]), 3, "capped strictly at max_coloc_encounters_per_place = 3")
	assert_eq(int(res["duels"]), 3)
	assert_eq(int(res["deaths"]), 0)
	var eids: Array = res["event_ids"] as Array
	assert_eq(eids.size(), 3)

	# Verify exact disjoint actor participation and that watched Tier-2 (p09, p10) did NOT jump queue.
	var seen_actors: Dictionary = {}
	for raw_eid in eids:
		var ev: Dictionary = db.peek_record("events", str(raw_eid))
		assert_eq(str(ev["type"]), "coloc_duel")
		var ppl: Array = ev["people"] as Array
		assert_eq(ppl.size(), 2)
		for pid in ppl:
			assert_false(seen_actors.has(str(pid)), "actor %s only appears in 1 encounter per season" % str(pid))
			seen_actors[str(pid)] = true
	assert_true(seen_actors.has("p01"), "active arc lead p01 prioritized")
	assert_true(seen_actors.has("p02"), "active arc lead p02 prioritized")
	assert_true(seen_actors.has("p03"), "Tier-0 p03 prioritized")
	assert_true(seen_actors.has("p04"), "Tier-0 p04 prioritized")
	assert_true(seen_actors.has("p05"), "blood feud arriving hunter p05 prioritized")
	assert_true(seen_actors.has("p06"), "blood feud stationary resident target p06 intersected")
	assert_false(seen_actors.has("p09"), "observer_watched Tier-2 p09 never perturbs priority")
	assert_false(seen_actors.has("p10"), "observer_watched Tier-2 p10 never perturbs priority")
	assert_true((TieTick.queued(db) as Array).size() >= 3, "duels queue rivalry/enmity ties for S8b")


func test_colocation_watched_duel_captures_reenactment_replay_without_perturbing_outcome() -> void:
	var gd := game_data()
	var db_unwatched := _make_topology_db(2)
	var db_watched := _make_topology_db(2)
	for db in [db_unwatched, db_watched]:
		_add_npc(db, "p_a", "l1", 1, {"power": 50.0})
		_add_npc(db, "p_b", "l1", 1, {"power": 500.0})
	db_watched.set_person_flag_raw("p_a", "observer_watched", true)

	var arrivals := [{"pid": "p_a", "origin_id": "l2", "dest_id": "l1", "goal_id": "hunt_rival", "hook_kind": "vendetta", "dest_ref_id": "p_b"}]
	var cfg := {
		"coloc_prob_min": 1.0,
		"coloc_prob_max": 1.0,
		"coloc_outcome_weights_by_hook": {
			"blood_feud": {"lethal": 0.0, "spar": 1.0, "bond": 0.0, "trade": 0.0},
		},
	}

	var r_u: Dictionary = ColocResolver.resolve_season(db_unwatched, gd, 4810, 77, arrivals, null, null, cfg)
	var r_w: Dictionary = ColocResolver.resolve_season(db_watched, gd, 4810, 77, arrivals, null, null, cfg)
	assert_eq(int(r_u["duels"]), 1)
	assert_eq(int(r_w["duels"]), 1)

	var ev_u: Dictionary = db_unwatched.peek_record("events", str((r_u["event_ids"] as Array)[0]))
	var ev_w: Dictionary = db_watched.peek_record("events", str((r_w["event_ids"] as Array)[0]))
	assert_eq(str(ev_u["data"]["winner"]), str(ev_w["data"]["winner"]), "watched flag never perturbs duel winner")
	assert_near(float(ev_u["data"]["roll"]), float(ev_w["data"]["roll"]), 1e-9, "watched flag never perturbs RNG roll")

	# Watched duel captured pre-settlement reenactment replay; unwatched did not.
	var obs_u: Dictionary = db_unwatched.peek_record("world", "w_observer_state")
	var obs_w: Dictionary = db_watched.peek_record("world", "w_observer_state")
	assert_true(obs_u.is_empty(), "unwatched duel creates no replay descriptor")
	assert_false(obs_w.is_empty(), "watched duel creates w_observer_state replay descriptor")
	var reps: Array = obs_w.get("replay_descriptors", []) as Array
	assert_eq(reps.size(), 1)
	var rep0: Dictionary = reps[0] as Dictionary
	assert_eq(str(rep0["replay_kind"]), "reenactment")
	assert_eq(str(rep0["situation"]), "coloc")
	assert_eq(str(rep0["winner_id"]), str(ev_w["data"]["winner"]))
