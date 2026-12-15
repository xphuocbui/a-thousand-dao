extends DaoTestSuite
## Integration tests for Story 3.2 — Bounded Co-Location Encounters, Resident Target Intersection,
## Strictly World-Derived Priority (`active_arc > tier_0 > blood_feud/war_enemy > canonical`),
## `observer_watched` Non-Perturbation, O(1) `world_fight` + Pre-Settlement Replay Capture, and
## `MoneyLedger |gap| < 1e-5` Conservation (`EPIC-NA-01` Story 3.2; `ADR-0017` Decision 4 & 5.3).

const Agency := preload("res://src/gameplay/world/npc_agency_engine.gd")
const ColocResolver := preload("res://src/gameplay/world/npc_colocation_resolver.gd")
const TravelMatrix := preload("res://src/gameplay/world/npc_travel_cost_matrix.gd")


func after_test() -> void:
	Agency.evict_db_cache(-1)
	TravelMatrix.clear_cache()
	super.after_test()


func _add_npc(
	db: WorldDB, pid: String, loc: String, realm_index: int = 0, extra: Dictionary = {}
) -> Dictionary:
	var rec := {
		"id": pid,
		"name": "Cultivator %s" % pid,
		"alive": true,
		"is_beast": false,
		"is_player": false,
		"location_id": loc,
		"realm_index": realm_index,
		"stage": 0,
		"age": 32.0,
		"power": 150.0,
		"linh_thach": 200.0,
		"thien_phu": {"khi_van": 50},
		"linh_can": {"elements": {"kim": 60}, "variants": {}},
	}
	for k in extra:
		rec[k] = extra[k]
	db.add("people", rec)
	return db.peek_record("people", pid)


func _build_25_agent_convergence_fixture(gd: GameData, watch_ordinary: bool) -> Dictionary:
	var db := WorldDB.new()
	db.add("places", {"id": "l_hub", "continent_id": 1, "name": "Grand Auction Hub", "density": 2.0, "market": true})
	db.put("world", {"id": "w_meta", "seed": "63210"})
	db.ensure_npc_arcs()

	var arrivals: Array = []

	# 1. Priority 1: Active-arc pair (2 arriving cultivators in an active arc).
	_add_npc(db, "p_arc_01", "l_hub", 1, {"agent": {"tier": 0, "sticky_tier": 0, "arc_id": "arc_001"}})
	_add_npc(db, "p_arc_02", "l_hub", 1, {"agent": {"tier": 0, "sticky_tier": 0, "arc_id": "arc_001"}})
	arrivals.append({"pid": "p_arc_01", "origin_id": "l_other", "dest_id": "l_hub", "goal_id": "explore_secret_realm", "hook_kind": "relic_contest", "dest_ref_id": ""})
	arrivals.append({"pid": "p_arc_02", "origin_id": "l_other", "dest_id": "l_hub", "goal_id": "explore_secret_realm", "hook_kind": "relic_contest", "dest_ref_id": ""})

	# 2. Priority 2: Tier-0 spotlight pair (2 arriving Hóa Thần elders, no arc).
	_add_npc(db, "p_t0_01", "l_hub", 4, {"agent": {"tier": 0, "sticky_tier": 0}})
	_add_npc(db, "p_t0_02", "l_hub", 4, {"agent": {"tier": 0, "sticky_tier": 0}})
	arrivals.append({"pid": "p_t0_01", "origin_id": "l_other", "dest_id": "l_hub", "goal_id": "explore_secret_realm", "hook_kind": "relic_contest", "dest_ref_id": ""})
	arrivals.append({"pid": "p_t0_02", "origin_id": "l_other", "dest_id": "l_hub", "goal_id": "explore_secret_realm", "hook_kind": "relic_contest", "dest_ref_id": ""})

	# 3. Priority 3: Blood-feud hunter arriving to confront a STATIONARY RESIDENT target at home!
	_add_npc(db, "p_feud_hunter", "l_hub", 1)
	_add_npc(db, "p_feud_resident", "l_hub", 1) # NOT in arrivals -> stationary resident!
	db.add("ties", {
		"id": "t_blood_feud_1",
		"a": "p_feud_hunter",
		"b": "p_feud_resident",
		"feud": {"p_feud_hunter": {"generation": 1}},
	})
	arrivals.append({
		"pid": "p_feud_hunter",
		"origin_id": "l_other",
		"dest_id": "l_hub",
		"goal_id": "hunt_rival",
		"hook_kind": "blood_feud",
		"dest_ref_id": "p_feud_resident",
	})

	# 4. 20 ordinary Tier-2 arriving cultivators (making 25 arrivals + 1 stationary resident = 26 occupants).
	# Toggle observer_watched on several ordinary cultivators in the watched variant to prove zero perturbation!
	for i in range(20):
		var opid: String = "p_ord_%02d" % i
		_add_npc(db, opid, "l_hub", 0)
		if watch_ordinary and i < 8:
			db.set_person_flag_raw(opid, "observer_watched", true)
		arrivals.append({
			"pid": opid,
			"origin_id": "l_other",
			"dest_id": "l_hub",
			"goal_id": "explore_secret_realm",
			"hook_kind": "relic_contest",
			"dest_ref_id": "",
		})

	# Configure deterministic 100% trigger chance so all top-3 priority pairs commit cleanly.
	var cfg: Dictionary = gd.npc_agency().duplicate(true)
	cfg["coloc_prob_min"] = 1.0
	cfg["coloc_prob_max"] = 1.0
	cfg["max_coloc_shortlist"] = 16
	cfg["max_coloc_encounters_per_place"] = 3
	return {"db": db, "arrivals": arrivals, "cfg": cfg}


func test_25_agent_convergence_resident_intersection_cap3_priority_and_watch_invariance() -> void:
	var gd: GameData = TestFixtures.game_data()

	var fx_plain: Dictionary = _build_25_agent_convergence_fixture(gd, false)
	var fx_watch: Dictionary = _build_25_agent_convergence_fixture(gd, true)
	var db_plain: WorldDB = fx_plain["db"] as WorldDB
	var db_watch: WorldDB = fx_watch["db"] as WorldDB

	var res_plain: Dictionary = ColocResolver.resolve_season(
		db_plain, gd, 4804, 63210, fx_plain["arrivals"] as Array, null, null, fx_plain["cfg"] as Dictionary
	)
	var res_watch: Dictionary = ColocResolver.resolve_season(
		db_watch, gd, 4804, 63210, fx_watch["arrivals"] as Array, null, null, fx_watch["cfg"] as Dictionary
	)

	# 1. Capped at exact 3 disjoint encounters; shortlist work bounded <= 16.
	assert_eq(int(res_plain["encounters"]), 3, "25-agent convergence capped at exact 3 encounters")
	assert_true(int(res_plain["pairs_evaluated"]) <= 16, "pairs_evaluated bounded by max_coloc_shortlist=16")
	assert_eq(res_watch["encounters"], res_plain["encounters"], "observer_watched never changes encounter count")
	assert_eq(res_watch["duels"], res_plain["duels"], "observer_watched never changes duel count")
	assert_eq(res_watch["deaths"], res_plain["deaths"], "observer_watched never changes death count")

	# 2. Extract committed encounter pairs from logged events in exact emission order.
	var pairs_plain: Array[String] = []
	var seen_actors: Dictionary = {}
	for raw_eid in res_plain["event_ids"] as Array:
		var ev: Dictionary = db_plain.peek_record("events", str(raw_eid))
		var ev_type: String = str(ev.get("type", ""))
		if ev_type == "npc_agency_death":
			continue
		var d: Dictionary = ev.get("data", {}) as Dictionary
		var a: String = str(d.get("a", ""))
		var b: String = str(d.get("b", ""))
		if a == "" or b == "":
			continue
		assert_false(seen_actors.has(a), "disjoint actor guarantee: %s appears in at most 1 encounter" % a)
		assert_false(seen_actors.has(b), "disjoint actor guarantee: %s appears in at most 1 encounter" % b)
		seen_actors[a] = true
		seen_actors[b] = true
		pairs_plain.append("%s|%s" % [a, b])

	assert_eq(pairs_plain.size(), 3, "exactly 3 distinct encounter events committed")
	# Exact priority order: (1) active_arc pair, (2) tier_0 pair, (3) blood_feud hunter x stationary resident!
	assert_eq(pairs_plain[0], "p_arc_01|p_arc_02", "priority 1: active_arc pair resolves first")
	assert_eq(pairs_plain[1], "p_t0_01|p_t0_02", "priority 2: tier_0 spotlight pair resolves second")
	assert_eq(
		pairs_plain[2],
		"p_feud_hunter|p_feud_resident",
		"priority 3: arriving blood_feud hunter intersects stationary resident third"
	)

	# 3. Bit-identical sim_projection_hash regardless of observer_watched on ordinary Tier-2 agents!
	assert_eq(
		WorldTicker.sim_projection_hash(db_watch),
		WorldTicker.sim_projection_hash(db_plain),
		"co-location shortlist & outcomes are 100%% independent of observer_watched"
	)


func test_watched_coloc_duel_o1_world_fight_pre_settlement_replay_and_money_ledger_conservation() -> void:
	var gd: GameData = TestFixtures.small_game_data(false, 40, 20, 20)
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	track_session(s)
	var pre_db: WorldDB = TestFixtures.cached_world(63220, gd)
	assert_ok(s.new_game_with_world(63220, {}, pre_db, "observer"), "observer session init succeeds")

	# Pick two living non-beast cultivators and place them at the same market hub with a blood feud.
	var picked: Array[Dictionary] = []
	var pids: Array = s.db.table_view("people").keys()
	pids.sort()
	for raw_pid in pids:
		var p: Dictionary = s.db.table_view("people")[raw_pid] as Dictionary
		if bool(p.get("alive", false)) and not bool(p.get("is_beast", false)) and not bool(p.get("is_player", false)):
			picked.append(p)
			if picked.size() == 2:
				break
	assert_eq(picked.size(), 2, "found 2 living cultivators in world")
	var pid_a: String = str(picked[0]["id"])
	var pid_b: String = str(picked[1]["id"])
	var src_place_id: String = str(picked[0]["location_id"])
	var src_place: Dictionary = s.db.peek_record("places", src_place_id)
	var place_id: String = "l_coloc_duel_arena"
	s.db.put("places", {
		"id": place_id,
		"name": "Lôi Đài Co-Location",
		"region_id": str(src_place.get("region_id", "")),
		"holder": str(src_place.get("holder", src_place.get("sect_id", ""))),
		"sect_id": str(src_place.get("sect_id", "")),
		"density": 1.0,
		"danger": 1,
	})

	# Co-locate them, give pid_a high power & watch pid_a so a lethal duel triggers pre-settlement replay capture
	# AND full WorldTicker.npc_death() purse/item settlement.
	var pa_mut: Dictionary = s.db.get_record("people", pid_a)
	var pb_mut: Dictionary = s.db.get_record("people", pid_b)
	pa_mut["location_id"] = place_id
	pb_mut["location_id"] = place_id
	pa_mut["power"] = 5000.0
	pb_mut["power"] = 50.0
	pb_mut["linh_thach"] = 750.0
	pb_mut["realm_index"] = 0
	s.db.put("people", pa_mut)
	s.db.put("people", pb_mut)

	# Give pb a real item so we prove build_b snapshot was captured BEFORE npc_death strips gear.
	var blade_id: String = s.db.add("items", {
		"kind": "artifact",
		"name": "Thanh Phong Kiếm",
		"base": "phi_kiem",
		"tier": 0,
		"grade": 2,
		"element": "kim",
		"attack": 32.0,
		"defense": 6.0,
		"qty": 1,
		"owner_id": pid_b,
	})
	assert_true(blade_id != "", "seeded artifact on loser before duel")

	# Watch pid_a via non-perturbing observer API.
	assert_ok(s.observer_set_watch("npc", pid_a, true, 2), "watch pid_a")
	s.db.add("ties", {
		"id": "t_test_lethal_feud",
		"a": pid_a if pid_a < pid_b else pid_b,
		"b": pid_b if pid_a < pid_b else pid_a,
		"feud": {pid_a: {"generation": 1}},
	})

	# Force 100% trigger, 100% lethal outcome, and high fatal rate so npc_death() executes through MoneyLedger.
	var cfg: Dictionary = gd.npc_agency().duplicate(true)
	cfg["coloc_prob_min"] = 1.0
	cfg["coloc_prob_max"] = 1.0
	cfg["coloc_outcome_weights_by_hook"] = {
		"blood_feud": {"lethal": 1.0, "spar": 0.0, "bond": 0.0, "trade": 0.0}
	}
	var mort: Dictionary = (cfg["mortality"] as Dictionary).duplicate(true)
	mort["base_fatal"] = {"duel": 1.0, "vendetta_ambush": 1.0, "secret_realm_trap": 1.0, "war_front": 1.0, "extreme_execution": 1.0}
	mort["fatal_floor"] = 1.0
	mort["fatal_cap"] = 1.0
	cfg["mortality"] = mort

	var ledger := MoneyLedger.new(s.db, null)
	ledger.open_season()

	var arrivals := [{
		"pid": pid_a,
		"origin_id": place_id,
		"dest_id": place_id,
		"goal_id": "hunt_rival",
		"hook_kind": "blood_feud",
		"dest_ref_id": pid_b,
	}]
	var rng_state_before: int = s.rng.state
	var coloc_res: Dictionary = ColocResolver.resolve_season(
		s.db, gd, s.season_index(), s.seed_value, arrivals, s.ticker, s.ratings, cfg
	)
	assert_eq(s.rng.state, rng_state_before, "coloc resolver consumes ZERO session.rng draws")
	assert_true(int(coloc_res["duels"]) >= 1, "resolved >= 1 O(1) coloc duel")
	assert_true(int(coloc_res["deaths"]) >= 1, "lethal coloc duel settled death via WorldTicker.npc_death()")
	assert_false(bool(s.db.peek_record("people", pid_b).get("alive", true)), "weaker blood-feud opponent pid_b died cleanly")

	# Check MoneyLedger conservation |gap| < 1e-5 after lethal settlement!
	var gap: float = absf(float(ledger.season_check().get("gap", 999.0)))
	assert_true(gap < 1e-5, "MoneyLedger conservation |gap| < 1e-5 after lethal coloc duel (got %.8f)" % gap)

	# Verify valid pre-settlement `"reenactment"` replay descriptor was logged in w_observer_state.replay_descriptors.
	var obs: Dictionary = s.observer_state()
	var replays: Array = Array(obs.get("replay_descriptors", []))
	assert_true(replays.size() >= 1, "watched coloc duel captured a pre-settlement replay descriptor")
	var last_rep: Dictionary = replays[replays.size() - 1] as Dictionary
	assert_eq(str(last_rep.get("replay_kind", "")), "reenactment", "O(1) world duel captures reenactment replay")
	assert_eq(str(last_rep.get("situation", "")), "coloc", "replay situation == 'coloc'")
	assert_true(bool(last_rep.get("lethal", false)), "replay marks lethal == true")
	assert_false((last_rep.get("build_a", {}) as Dictionary).is_empty(), "pre-settlement build_a snapshot populated")
	assert_false((last_rep.get("build_b", {}) as Dictionary).is_empty(), "pre-settlement build_b snapshot populated")
	assert_true(str(last_rep.get("cause_ref", "")) != "", "replay records cause_ref linking to coloc_duel event")
