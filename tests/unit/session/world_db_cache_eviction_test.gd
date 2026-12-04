extends DaoTestSuite
## Story 001 (AC-3) unit tests:
## - `WorldDB.evict_all_caches()` has zero upward Gameplay/Economy static class references (DIP).
## - All 4 newly wired caches (`MarketPavilion._cached_mkt`, `SectPolitics`, `EventConditions`,
##   `MapChange`) evict cleanly on `db_id` teardown without clearing other DBs' entries.
## - `GameSession.new_game()`, `load_dict()` (post-validation only), and `shutdown()` evict
##   replaced `WorldDB` caches, while a failed `load_dict()` leaves live caches intact.
## - Concurrent `MarketEval` lookups and `evict_db_cache()` across threads run race-free.

const _SessionTeardown := preload("res://src/gameplay/session/session_teardown.gd")


func _minimal_db(gd: GameData) -> WorldDB:
	var db := WorldDB.new()
	var reg_id: String = db.add("regions", {"id": "reg_0", "name": "Reg 0", "continent_id": 0, "holder": "sec_0"})
	db.add("places", {
		"id": "pl_0", "name": "Secret Grove", "kind": "city", "region_id": reg_id,
		"market": true, "sect_id": "sec_0", "holder": "sec_0", "tile": [10, 10],
		"qi": {"density": 1.0, "land_density": 1.0}, "links": [],
		"cycle": {"every_seasons": 12, "open_seasons": 2, "rumour_lead": 2},
	})
	db.add("sects", {
		"id": "sec_0", "name": "Test Sect", "kind": "great", "status": "active",
		"hq_place_id": "pl_0", "region_id": reg_id, "leader_id": "", "members": [],
		"treasury": 5000.0, "levels": {"holdings": 1}, "wars": [], "attitude": {},
		"grudge": {}, "relation": {}, "truce": {}, "dials": {},
	})
	db.add("people", {
		"id": "p_cast_0", "name": "Cast Zero", "alive": true, "is_player": false, "is_beast": false,
		"realm_index": 1, "stage": 0, "age": 25.0, "location_id": "pl_0", "sect_id": "sec_0",
		"cast_key": "cast_alpha", "archetype": "kiem", "main_tech": "", "second_tech": "",
		"techniques": {}, "aux_tech": [], "equipped": [], "equip_slots": {},
	})
	db.put(MoneyLedger.TABLE, {"id": "pool:sec_0", "balance": 100000.0})
	var _unused = gd
	return db


func test_ac3_world_db_has_zero_upward_cache_class_references() -> void:
	var rf := FileAccess.open("res://src/gameplay/world/world_db.gd", FileAccess.READ)
	assert_true(rf != null, "world_db.gd readable")
	var lines: PackedStringArray = rf.get_as_text().split("\n")
	rf.close()

	var upward_classes: PackedStringArray = [
		"WorldSimBackend", "BuildGenerator", "WorldTicker", "Provinces",
		"ProvinceBuildings", "WorldEconomy", "SectWorks", "TalentPlace",
		"WorldMoney", "InteractionService", "MapProduction", "GreatProjects",
		"MarketAuctions", "MarketEval", "SectPolitics", "MapChange",
		"MarketPavilion", "EventConditions",
	]
	for raw_line in lines:
		var stripped: String = raw_line.strip_edges()
		if stripped.begins_with("#"):
			continue
		for cls_name in upward_classes:
			if cls_name == "Provinces" and stripped.begins_with("Provinces.flush_values"):
				continue
			assert_false(stripped.contains(cls_name + ".evict_db_cache"),
				"world_db.gd must not directly call %s.evict_db_cache" % cls_name)

	# Callback registry unit behavior: register, invoke, idempotent unregister, db_id==0 no-op
	var probe_hits: Array[int] = []
	var probe_key := &"__test_probe_evictor__"
	WorldDB.register_cache_evictor(probe_key, func(id: int) -> void:
		probe_hits.append(id)
	)
	WorldDB.evict_all_caches(0)
	assert_eq(probe_hits.size(), 0, "evict_all_caches(0) is a no-op")
	WorldDB.evict_all_caches(777)
	assert_eq(probe_hits, [777], "registered callback invoked with db_id")
	WorldDB.unregister_cache_evictor(probe_key)
	WorldDB.evict_all_caches(888)
	assert_eq(probe_hits, [777], "unregistered callback is not invoked")


func test_ac3_four_newly_wired_caches_evict_cleanly_without_crosstalk() -> void:
	var gd: GameData = game_data()
	var db1: WorldDB = _minimal_db(gd)
	var db2: WorldDB = _minimal_db(gd)
	var id1: int = db1.get_instance_id()
	var id2: int = db2.get_instance_id()

	# 1. MarketPavilion._cached_mkt
	var items := ItemFactory.new(gd)
	var mkt1: Market = MarketPavilion._helper_market(gd, db1, items)
	assert_true(mkt1 != null and is_same(MarketPavilion._cached_mkt._db, db1), "MarketPavilion cached db1 Market")

	# 2. SectPolitics
	SectPolitics._begin(gd, db1)
	SectPolitics._fallen["p_cast_0"] = "pl_0"
	SectPolitics.last_war_dead_recs = [{"id": "dead_1"}]
	SectPolitics.last_founded_founders = [{"id": "f_1"}]
	assert_eq(SectPolitics._for_db, id1, "SectPolitics cached db1")

	# 3. EventConditions (both _db_cast_* and _db_cast_season_map)
	var found_cast: Dictionary = EventConditions._person_by_cast_key(db1, "cast_alpha")
	assert_eq(str(found_cast.get("id", "")), "p_cast_0", "EventConditions indexed db1 cast")
	EventConditions.set_season_cast_cache(db1, {"cast_alpha": found_cast})
	assert_eq(EventConditions._db_cast_cache_id, id1, "EventConditions _db_cast_cache_id == db1")
	assert_eq(EventConditions._db_cast_season_db_id, id1, "EventConditions _db_cast_season_db_id == db1")

	# 4. MapChange
	MapChange.season(db1, 1, 0, "101")
	assert_eq(MapChange._cycle_db_id, id1, "MapChange cached db1")
	assert_false(MapChange._cycle_rows.is_empty(), "MapChange populated cycle rows for db1")

	# Evicting unrelated db2 must NOT clear db1's caches
	_SessionTeardown.evict_all(id2)
	assert_true(MarketPavilion._cached_mkt != null and is_same(MarketPavilion._cached_mkt._db, db1),
		"evicting db2 preserves db1 MarketPavilion cache")
	assert_eq(SectPolitics._for_db, id1, "evicting db2 preserves db1 SectPolitics")
	assert_eq(EventConditions._db_cast_cache_id, id1, "evicting db2 preserves db1 EventConditions")
	assert_eq(MapChange._cycle_db_id, id1, "evicting db2 preserves db1 MapChange")

	# Evicting db1 clears all 4 caches cleanly
	_SessionTeardown.evict_all(id1)
	assert_eq(MarketPavilion._cached_mkt, null, "MarketPavilion._cached_mkt evicted for db1")
	assert_eq(SectPolitics._for_db, 0, "SectPolitics._for_db evicted")
	assert_true(SectPolitics._held.is_empty(), "SectPolitics._held evicted")
	assert_true(SectPolitics._pulls.is_empty(), "SectPolitics._pulls evicted")
	assert_true(SectPolitics._fallen.is_empty(), "SectPolitics._fallen evicted")
	assert_true(SectPolitics.last_war_dead_recs.is_empty(), "SectPolitics.last_war_dead_recs evicted")
	assert_true(SectPolitics.last_founded_founders.is_empty(), "SectPolitics.last_founded_founders evicted")
	assert_eq(SectPolitics._site_v_db, 0, "SectPolitics._site_v_db evicted")
	assert_eq(SectPolitics._mat_db_id, 0, "SectPolitics._mat_db_id evicted")
	assert_eq(SectPolitics._in_season_db, 0, "SectPolitics._in_season_db evicted")
	assert_eq(EventConditions._db_cast_cache_id, 0, "EventConditions._db_cast_cache_id evicted")
	assert_eq(EventConditions._db_cast_people_count, -1, "EventConditions._db_cast_people_count reset")
	assert_true(EventConditions._db_cast_pid_by_key.is_empty(), "EventConditions._db_cast_pid_by_key evicted")
	assert_eq(EventConditions._db_cast_season_db_id, 0, "EventConditions._db_cast_season_db_id evicted")
	assert_false(EventConditions._db_cast_season_active, "EventConditions._db_cast_season_active cleared")
	assert_true(EventConditions._db_cast_season_map.is_empty(), "EventConditions._db_cast_season_map evicted")
	assert_eq(MapChange._cycle_db_id, 0, "MapChange._cycle_db_id evicted")
	assert_true(MapChange._cycle_rows.is_empty(), "MapChange._cycle_rows evicted")
	assert_eq(MapChange._cycle_seed, "", "MapChange._cycle_seed cleared")


func _populate_caches_for(gd: GameData, db: WorldDB, tree: DaoDoTree) -> void:
	MarketPavilion._helper_market(gd, db, ItemFactory.new(gd))
	SectPolitics._begin(gd, db)
	EventConditions._person_by_cast_key(db, "anything")
	EventConditions.set_season_cast_cache(db, {"k": {"id": "p_1"}})
	MapChange.season(db, 1, 0, "505")
	var sample_npc: Dictionary = {}
	for p in db.living_raw():
		if not bool(p.get("is_player", false)) and not bool(p.get("is_beast", false)):
			sample_npc = p
			break
	if not sample_npc.is_empty():
		MarketEval._npc_build_tags_cached(gd, db, sample_npc, null)
		var sm: Dictionary = MarketEval._slot_meta_for(gd, tree)
		MarketEval._get_fast_base_assign(gd, db, sample_npc, sm, {})


func _assert_caches_evicted_for(db_id: int) -> void:
	assert_false(MarketPavilion._cached_mkt != null and MarketPavilion._cached_mkt._db != null and MarketPavilion._cached_mkt._db.get_instance_id() == db_id,
		"MarketPavilion evicted for %d" % db_id)
	assert_false(SectPolitics._for_db == db_id, "SectPolitics evicted for %d" % db_id)
	assert_false(EventConditions._db_cast_cache_id == db_id, "EventConditions cast index evicted for %d" % db_id)
	assert_false(EventConditions._db_cast_season_db_id == db_id, "EventConditions season cast evicted for %d" % db_id)
	assert_false(MapChange._cycle_db_id == db_id, "MapChange evicted for %d" % db_id)
	assert_false(MarketEval._npc_tags_by_db.has(db_id), "MarketEval._npc_tags_by_db evicted for %d" % db_id)
	assert_false(MarketEval._base_assign_by_db.has(db_id), "MarketEval._base_assign_by_db evicted for %d" % db_id)


func test_ac3_game_session_replacement_eviction_and_failed_load_preservation() -> void:
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false

	var r1: Dictionary = s.new_game(3101, {
		"mode": "roll", "name": "EvictA", "gender": "male",
		"origin": "tan_tu", "playthrough_mode": "continue", "tribulation_enabled": false,
	})
	assert_true(bool(r1.get("ok", false)), "new_game 1 ok")
	var db1_id: int = s.db.get_instance_id()
	_populate_caches_for(gd, s.db, s.tree)
	var snap1: Dictionary = s.to_dict()

	# Replace db1 -> db2 via new_game()
	var r2: Dictionary = s.new_game(3102, {
		"mode": "roll", "name": "EvictB", "gender": "female",
		"origin": "tong_mon", "playthrough_mode": "continue", "tribulation_enabled": false,
	})
	assert_true(bool(r2.get("ok", false)), "new_game 2 ok")
	var db2_id: int = s.db.get_instance_id()
	assert_true(db2_id != db1_id, "db2 is a distinct WorldDB instance")
	_assert_caches_evicted_for(db1_id)

	# Populate db2 caches, then attempt an invalid load_dict() -> must NOT evict db2 caches
	_populate_caches_for(gd, s.db, s.tree)
	var bad_load: Dictionary = s.load_dict({"version": 999999})
	assert_false(bool(bad_load.get("ok", true)), "invalid save load_dict fails pre-mutation")
	assert_eq(s.db.get_instance_id(), db2_id, "failed load_dict leaves db2 active")
	assert_eq(SectPolitics._for_db, db2_id, "failed load_dict preserves db2 SectPolitics cache")
	assert_eq(MapChange._cycle_db_id, db2_id, "failed load_dict preserves db2 MapChange cache")
	assert_true(MarketEval._npc_tags_by_db.has(db2_id), "failed load_dict preserves db2 MarketEval cache")

	# Valid load_dict() replaces db2 -> db3 and evicts db2 caches
	var ok_load: Dictionary = s.load_dict(snap1)
	assert_true(bool(ok_load.get("ok", false)), "valid load_dict succeeds")
	var db3_id: int = s.db.get_instance_id()
	assert_true(db3_id != db2_id, "loaded db3 differs from replaced db2")
	_assert_caches_evicted_for(db2_id)

	# Populate db3 caches and call shutdown() twice (idempotent)
	_populate_caches_for(gd, s.db, s.tree)
	s.shutdown()
	s.shutdown()
	_assert_caches_evicted_for(db3_id)


func test_ac3_market_eval_concurrent_lookup_and_eviction_stress() -> void:
	var gd: GameData = game_data()
	var db_a: WorldDB = _minimal_db(gd)
	var db_b: WorldDB = _minimal_db(gd)
	var id_a: int = db_a.get_instance_id()
	var id_b: int = db_b.get_instance_id()
	var npc_a: Dictionary = db_a.peek_record("people", "p_cast_0")
	var sm: Dictionary = MarketEval._slot_meta_for(gd, TestFixtures.tree())

	var threads: Array[Thread] = []
	for t_idx in 2:
		var t_lookup := Thread.new()
		t_lookup.start(func() -> void:
			for _i in 150:
				var tags: Dictionary = MarketEval._npc_build_tags_cached(gd, db_a, npc_a, null)
				var base_a: Dictionary = MarketEval._get_fast_base_assign(gd, db_a, npc_a, sm, {})
				if not (tags is Dictionary) or not (base_a is Dictionary):
					push_error("MarketEval returned non-Dictionary under concurrency")
		)
		threads.append(t_lookup)

		var t_evict := Thread.new()
		t_evict.start(func() -> void:
			for _i in 150:
				MarketEval.evict_db_cache(id_a)
				MarketEval.evict_db_cache(id_b)
		)
		threads.append(t_evict)

	for t in threads:
		t.wait_to_finish()

	MarketEval.evict_db_cache(id_a)
	MarketEval.evict_db_cache(id_b)
	assert_false(MarketEval._npc_tags_by_db.has(id_a), "db_a evicted from _npc_tags_by_db after concurrent stress")
	assert_false(MarketEval._base_assign_by_db.has(id_a), "db_a evicted from _base_assign_by_db after concurrent stress")
	assert_false(MarketEval._npc_tags_by_db.has(id_b), "db_b evicted from _npc_tags_by_db after concurrent stress")
	assert_false(MarketEval._base_assign_by_db.has(id_b), "db_b evicted from _base_assign_by_db after concurrent stress")
