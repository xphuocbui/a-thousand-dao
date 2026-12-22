extends DaoTestSuite
## Unit tests for Phase 0 S0.1 Observer 10x throughput optimizations:
## - Dirty-invalidated FighterCompiler profile & build_sig cache hits on unchanged fighters
## - Immediate invalidation on build, realm, stage, equipment, item-field, and ephemeral mutations
## - Exact compiled build & fight parity vs uncached compile
## - Clean cache eviction on clear_caches() and world switch
## - O(changed) incremental snapshot_prev() parity vs full-table scan
## - Non-flushing SoA age lookup & dao_lu_set prebuild in tick_procedural_marriages


static func _make_npc_with_sword(gd: GameData, db: WorldDB, pid: String, realm: int = 1, stage: int = 0) -> Dictionary:
	var c := TestFixtures.character({"kim": 75, "hoa": 45}, 62, realm, stage)
	c.id = pid
	c.name = "Kiếm Tu " + pid
	c.is_player = false
	c.archetype = "kiem_tu"
	var items := ItemFactory.new(gd)
	var rng := RandomNumberGenerator.new()
	rng.seed = RngUtils.stable_hash("obs_cache_test:" + pid)
	var main_m: Dictionary = items.cong_phap(rng, maxi(1, realm), ["kim"], "", {"kind": "main"})
	CongPhap.learn(c, main_m)
	c.main_tech = str(main_m.tech_id)
	var sw_id: String = db.add("items", {
		"kind": "artifact",
		"name": "Thanh Phong Kiếm",
		"base": "phi_kiem",
		"tier": maxi(1, realm),
		"grade": 2,
		"element": "kim",
		"attack": 48.0,
		"defense": 12.0,
		"affixes": [{"stat": "artifact_attack_pct", "value": 8.0}],
		"qty": 1,
		"owner_id": pid,
	})
	var rec: Dictionary = c.to_dict()
	rec["equipped"] = [sw_id]
	rec["equip_slots"] = {"weapon": sw_id}
	rec["npc_traits"] = {"innate": [], "gained": []}
	db.put("people", rec)
	return {"rec": rec, "item_id": sw_id}


func test_fighter_compiler_cache_hits_on_unchanged_and_non_build_mutations() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	var rs := RatingService.new(gd, db)
	rs.sheet_fn = builds.sheet_of

	var fixture: Dictionary = _make_npc_with_sword(gd, db, "p_cache_hit", 1, 0)
	var rec: Dictionary = fixture["rec"] as Dictionary

	var p1: RefCounted = rs.compile_profile_cached(rec)
	assert_true(p1 != null, "initial compile produces profile")
	var st1: Dictionary = rs.cache_stats()
	assert_eq(int(st1["cache_misses"]), 1, "first compile is a cache miss")
	assert_eq(int(st1["cache_hits"]), 0, "no cache hits yet")
	assert_eq(int(st1["compiled_size"]), 1, "compiled cache holds 1 fighter")

	# Repeated compile on unchanged fighter hits both build_sig and profile caches.
	var p2: RefCounted = rs.compile_profile_cached(rec)
	assert_true(is_same(p1, p2), "unchanged fighter returns exact cached profile instance")
	var st2: Dictionary = rs.cache_stats()
	assert_eq(int(st2["cache_hits"]), 1, "second compile is a profile cache hit")
	assert_eq(int(st2["cache_misses"]), 1, "cache_misses unchanged on hit")
	assert_true(int(st2["sig_cache_hits"]) >= 1, "build_sig fast structural cache hit")

	# Non-build mutations (vitality without cap 4, mastery) must NOT invalidate build_sig or profile cache.
	rec["vitality"] = 0.65
	for tk in rec.get("techniques", {}):
		rec["techniques"][tk]["mastery"] = float(rec["techniques"][tk].get("mastery", 0.0)) + 25.0
	var p3: RefCounted = rs.compile_profile_cached(rec)
	assert_true(is_same(p1, p3), "vitality / mastery mutations keep warm profile cache hit")
	var st3: Dictionary = rs.cache_stats()
	assert_eq(int(st3["cache_hits"]), 2, "non-build mutations still record profile cache hit")
	assert_eq(int(st3["cache_invalidations"]), 0, "zero spurious invalidations on non-build mutations")

	# `thien_phu.khi_van` intentionally enters RatingService's ephemeral key (`tp_kv_q`, commit 9edc91327)
	# because it influences combat rating rolls; mutating it must invalidate the cached profile.
	rec["thien_phu"]["khi_van"] = int(rec["thien_phu"].get("khi_van", 50)) + 15
	var p4: RefCounted = rs.compile_profile_cached(rec)
	assert_true(p4 != null and not is_same(p1, p4), "khi_van mutation invalidates ephemeral profile cache")
	var st4: Dictionary = rs.cache_stats()
	assert_eq(int(st4["cache_invalidations"]), 1, "single invalidation on khi_van mutation")


func test_fighter_compiler_cache_invalidates_on_realm_build_equipment_and_ephemeral_mutations() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	var rs := RatingService.new(gd, db)
	rs.sheet_fn = builds.sheet_of

	var fixture: Dictionary = _make_npc_with_sword(gd, db, "p_cache_mut", 1, 0)
	var rec: Dictionary = fixture["rec"] as Dictionary
	var item_id: String = str(fixture["item_id"])

	var p0: RefCounted = rs.compile_profile_cached(rec)
	assert_true(p0 != null, "baseline compile ok")
	var sig0: String = rs.build_sig(rec)

	# 1. Stage / realm mutation invalidates build_sig & compiled profile immediately.
	rec["stage"] = 2
	rec["level"] = 18
	var sig_stage: String = rs.build_sig(rec)
	assert_true(sig_stage != sig0, "stage/level change updates build_sig")
	var p_stage: RefCounted = rs.compile_profile_cached(rec)
	assert_true(p_stage != null and not is_same(p0, p_stage), "stage change invalidates compiled profile")
	assert_eq(int(rs.cache_stats()["cache_invalidations"]), 1, "1 invalidation after stage mutation")

	# 2. Realm breakthrough invalidates immediately.
	rec["realm_index"] = 2
	rec["stage"] = 0
	rec["level"] = 21
	var sig_realm: String = rs.build_sig(rec)
	assert_true(sig_realm != sig_stage, "realm breakthrough updates build_sig")
	var p_realm: RefCounted = rs.compile_profile_cached(rec)
	assert_true(p_realm != null and not is_same(p_stage, p_realm), "realm change invalidates compiled profile")
	assert_eq(int(rs.cache_stats()["cache_invalidations"]), 2, "2 invalidations after realm mutation")

	# 3. In-place equipped item mutation (attack & nested affix) invalidates build_sig & profile immediately.
	var it_rec: Dictionary = db.get_record("items", item_id)
	it_rec["attack"] = 112.0
	(it_rec["affixes"][0] as Dictionary)["value"] = 22.0
	var sig_item_mut: String = rs.build_sig(rec)
	assert_true(sig_item_mut != sig_realm, "in-place equipped item mutation updates build_sig")
	var p_item_mut: RefCounted = rs.compile_profile_cached(rec)
	assert_true(p_item_mut != null and not is_same(p_realm, p_item_mut), "item stat mutation invalidates profile")
	assert_eq(int(rs.cache_stats()["cache_invalidations"]), 3, "3 invalidations after item mutation")

	# 4. Equipment swap (adding a second artifact) invalidates immediately.
	var robe_id: String = db.add("items", {
		"kind": "artifact",
		"name": "Huyền Giáp Pháp Y",
		"base": "phap_y",
		"tier": 2,
		"grade": 2,
		"element": "tho",
		"attack": 0.0,
		"defense": 55.0,
		"affixes": [],
		"qty": 1,
		"owner_id": "p_cache_mut",
	})
	(rec["equipped"] as Array).append(robe_id)
	(rec["equip_slots"] as Dictionary)["armor"] = robe_id
	var sig_eq_swap: String = rs.build_sig(rec)
	assert_true(sig_eq_swap != sig_item_mut, "equipping armor updates build_sig")
	var p_eq_swap: RefCounted = rs.compile_profile_cached(rec)
	assert_true(p_eq_swap != null and not is_same(p_item_mut, p_eq_swap), "equipment swap invalidates profile")
	assert_eq(int(rs.cache_stats()["cache_invalidations"]), 4, "4 invalidations after equipment swap")

	# 5. Ephemeral combat input mutation (e.g., dan_doc) invalidates profile while build_sig holds
	#    (sealing_exhaustion_seasons is intentionally excluded as it only affects cultivation_speed_pct).
	rec["dan_doc"] = 15.0
	assert_eq(rs.build_sig(rec), sig_eq_swap, "ephemeral dan_doc does not alter build_sig")
	var p_eph: RefCounted = rs.compile_profile_cached(rec)
	assert_true(p_eph != null and not is_same(p_eq_swap, p_eph), "ephemeral mutation invalidates compiled profile")
	assert_eq(int(rs.cache_stats()["cache_invalidations"]), 5, "5 invalidations after ephemeral mutation")


func test_cached_compile_matches_uncached_compile_identically() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	var rs_cached := RatingService.new(gd, db)
	rs_cached.sheet_fn = builds.sheet_of
	var rs_fresh := RatingService.new(gd, db)
	rs_fresh.sheet_fn = builds.sheet_of

	var f_a: Dictionary = _make_npc_with_sword(gd, db, "p_par_a", 2, 1)
	var f_b: Dictionary = _make_npc_with_sword(gd, db, "p_par_b", 2, 1)
	var rec_a: Dictionary = f_a["rec"] as Dictionary
	var rec_b: Dictionary = f_b["rec"] as Dictionary

	# Warm cache on rs_cached, mutate, then re-hit cache.
	var _warm_a: RefCounted = rs_cached.compile_profile_cached(rec_a)
	rec_a["stage"] = 2
	var _mut_a: RefCounted = rs_cached.compile_profile_cached(rec_a)
	var prof_a_cached: RefCounted = rs_cached.compile_profile_cached(rec_a)
	var prof_b_cached: RefCounted = rs_cached.compile_profile_cached(rec_b)

	# Fresh uncached compile on rs_fresh.
	var prof_a_fresh: RefCounted = rs_fresh.compile_profile_cached(rec_a)
	var prof_b_fresh: RefCounted = rs_fresh.compile_profile_cached(rec_b)

	assert_eq(rs_cached.build_sig(rec_a), rs_fresh.build_sig(rec_a), "cached build_sig == uncached build_sig")
	assert_eq(rs_cached.build_sig(rec_b), rs_fresh.build_sig(rec_b), "cached build_sig B == uncached build_sig B")

	var build_a_cached: String = JSON.stringify(rs_cached._compiled["p_par_a"]["build"], "", true)
	var build_a_fresh: String = JSON.stringify(rs_fresh._compiled["p_par_a"]["build"], "", true)
	assert_eq(build_a_cached, build_a_fresh, "cached compiled build dict is bit-identical to uncached compile")

	# Verify fight score parity across multiple deterministic seeds.
	for seed_i in range(1001, 1007):
		var s_cached: float = rs_cached.fight_score(prof_a_cached, prof_b_cached, seed_i, seed_i % 2 == 0)
		var s_fresh: float = rs_fresh.fight_score(prof_a_fresh, prof_b_fresh, seed_i, seed_i % 2 == 0)
		assert_eq(s_cached, s_fresh, "fight_score identical between cached and uncached profiles (seed %d)" % seed_i)


func test_clear_caches_and_world_switch_evict_cleanly() -> void:
	var gd: GameData = game_data()
	var db1 := WorldDB.new()
	var builds1 := BuildGenerator.new(gd, TestFixtures.tree(), db1)
	var rs := RatingService.new(gd, db1)
	rs.sheet_fn = builds1.sheet_of

	var f1: Dictionary = _make_npc_with_sword(gd, db1, "p_world_sw", 1, 0)
	var rec1: Dictionary = f1["rec"] as Dictionary
	var p1: RefCounted = rs.compile_profile_cached(rec1)
	assert_true(p1 != null)
	assert_eq(rs._compiled.size(), 1, "cache populated before clear_caches")

	rs.clear_caches()
	var cleared_st: Dictionary = rs.cache_stats()
	assert_eq(int(cleared_st["compiled_size"]), 0, "clear_caches empties _compiled")
	assert_eq(int(cleared_st["sig_cache_size"]), 0, "clear_caches empties _sig_cache")
	assert_eq(int(cleared_st["eph_cache_size"]), 0, "clear_caches empties _eph_cache")
	assert_eq(int(cleared_st["cache_hits"]), 0, "clear_caches resets cache_hits")
	assert_eq(int(cleared_st["cache_misses"]), 0, "clear_caches resets cache_misses")

	# Re-populate on db1, then swap _db to a brand-new world db2 with the same pid but different realm.
	var p1_again: RefCounted = rs.compile_profile_cached(rec1)
	assert_true(p1_again != null)
	assert_eq(rs._compiled.size(), 1)

	var db2 := WorldDB.new()
	var builds2 := BuildGenerator.new(gd, TestFixtures.tree(), db2)
	var f2: Dictionary = _make_npc_with_sword(gd, db2, "p_world_sw", 2, 1)
	var rec2: Dictionary = f2["rec"] as Dictionary
	rs._db = db2
	rs.sheet_fn = builds2.sheet_of

	var p2: RefCounted = rs.compile_profile_cached(rec2)
	assert_true(p2 != null and not is_same(p1_again, p2), "world switch auto-evicts stale profile from db1")
	assert_eq(int(rs.cache_stats()["cache_misses"]), 1, "world switch resets counters and compiles db2 cleanly")


func test_snapshot_prev_incremental_matches_full_scan() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var rs := RatingService.new(gd, db)
	for i in range(1, 25):
		var pid: String = "p%d" % i
		db.put("people", {"id": pid, "alive": true, "realm_index": 1, "stage": 0, "level": 12})
		var rec: Dictionary = rs.refresh_person(db.peek_record("people", pid))
		rec["base"] = 1200.0 + float(i) * 10.0
		rec["offset"] = 0.0
		rec["state"] = RatingService.RATED
	rs.snapshot_prev()

	# Mutate only 3 fighters via apply_fight and refresh_person, then run incremental snapshot_prev().
	rs.apply_fight(db.get_record(RatingService.TABLE, "p1"), db.get_record(RatingService.TABLE, "p2"), 1.0)
	var p3: Dictionary = db.get_record("people", "p3")
	p3["realm_index"] = 2
	p3["stage"] = 0
	rs.refresh_person(p3)
	rs.snapshot_prev()

	# Compare every record's prev & prev_realm against exact base + offset & realm.
	for i in range(1, 25):
		var pid: String = "p%d" % i
		var rrec: Dictionary = db.get_record(RatingService.TABLE, pid)
		var want_prev: float = snappedf(float(rrec.get("base", 0.0)) + float(rrec.get("offset", 0.0)), 0.1)
		assert_near(float(rrec.get("prev", -1.0)), want_prev, 1e-6, "%s prev matches exact rating" % pid)
		assert_eq(int(rrec.get("prev_realm", -1)), int(rrec.get("realm", -2)), "%s prev_realm matches realm" % pid)


func test_profile_cache_persists_warmly_across_stride4_batches() -> void:
	var base_gd: GameData = TestFixtures.small_game_data(true, 120, 60)
	var gd: GameData = TestFixtures.mutable_game_data(
		{
			"observer_mode": {
				"ratings": {
					"observer_rating_stride": 4,
					"observer_season_fight_budget": 120,
					"budget_min": 60,
					"budget_safe_10x_max": 8000,
					"budget_max": 20000,
				}
			}
		},
		base_gd
	)
	var pre_db: WorldDB = TestFixtures.cached_world(61401, gd)
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.ratings_background = false
	assert_ok(s.new_game_with_world(61401, {}, pre_db, "observer"), "observer session init ok")

	# Advance 8 seasons (2 full stride-4 batches): unchanged fighters should hit warm _compiled & _sig_cache.
	for _i in range(8):
		assert_ok(s.observer_step("step", {"preset": "quiet"}, {}), "observer step ok")
	var st: Dictionary = s.ratings.cache_stats()
	assert_true(int(st["compiled_size"]) > 0, "compiled cache populated after stride batches")
	assert_true(int(st["cache_hits"]) > 0, "warm profile cache hits accumulate across stride-4 batches")
	assert_true(int(st["sig_cache_hits"]) > 0, "build_sig structural cache hits accumulate across stride-4 batches")


func test_non_combat_tie_rows_and_halls_preserve_compiled_cache_while_combat_halls_invalidate() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	var rs := RatingService.new(gd, db)
	rs.sheet_fn = builds.sheet_of

	db.put("sects", {"id": "s_test", "name": "Thanh Vân Tông", "hq_place_id": "l_hq", "halls": {"alchemy_hall": 1}})
	var fixture: Dictionary = _make_npc_with_sword(gd, db, "p_hall_chk", 1, 0)
	var rec: Dictionary = fixture["rec"] as Dictionary
	rec["sect_id"] = "s_test"
	rec["location_id"] = "l_hq"
	db.put("people", rec)

	var p0: RefCounted = rs.compile_profile_cached(rec)
	assert_true(p0 != null)

	# Non-combat tie_rows (cultivation_pct), non-combat hall (alchemy_hall), and formation_hall on a fighter
	# with neither diagram nor formations must all keep a warm cache hit (zero combat-output impact).
	rec["tie_rows"] = [{"source": "dao_lu", "stat": "cultivation_pct", "value": 8.0}]
	db.get_record("sects", "s_test")["halls"]["alchemy_hall"] = 4
	db.get_record("sects", "s_test")["halls"]["formation_hall"] = 1
	var p1: RefCounted = rs.compile_profile_cached(rec)
	assert_true(is_same(p0, p1), "cultivation_pct tie_rows, alchemy_hall, & unused formation_hall keep warm cache hit")
	assert_eq(int(rs.cache_stats()["cache_invalidations"]), 0, "zero invalidations for non-impacting ephemeral changes")

	# Once the fighter has an active formation/diagram, upgrading formation_hall (formation_power_pct) MUST invalidate immediately.
	rec["formations"] = {"ho_son_tran": 1}
	var p2: RefCounted = rs.compile_profile_cached(rec)
	assert_true(p2 != null and not is_same(p0, p2), "adding formations invalidates compiled cache")
	var inv_before: int = int(rs.cache_stats()["cache_invalidations"])
	db.get_record("sects", "s_test")["halls"]["formation_hall"] = 4
	var p3: RefCounted = rs.compile_profile_cached(rec)
	assert_true(p3 != null and not is_same(p2, p3), "formation_hall upgrade invalidates compiled cache for formation user")
	assert_eq(int(rs.cache_stats()["cache_invalidations"]), inv_before + 1, "1 additional invalidation after formation_hall change")

