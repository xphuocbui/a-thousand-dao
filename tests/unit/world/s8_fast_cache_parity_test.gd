extends DaoTestSuite
## Regression tests for Wave 1 Remediation Lane W1-FIX-A:
## 1. Opus P1-1: Intra-season CastLife scenario chaining via world flags and market shocks.
## 2. Opus/Neon P1-2: Mortal-play attitude ripple outside `player.met_list` parity in `S8FastCache.event_prepare_met_att`.
## 3. Opus P2-1: Cold-cache reload incremental parity in `S8FastCache.tie_hook_pass_prepare`.
## 4. Neon P2-1: Mutable dicts bypass `S8FastCache.cast_life_compiled` cache while frozen dicts hit cache.
## 5. Neon P2-3: `WorldPruningIndex` self-registers its evictor on all cache paths and prunes dead WeakRefs.

const _AuctionEvalCache := preload("res://src/gameplay/economy/auction_eval_cache.gd")
const _AuctionFastHelpers := preload("res://src/gameplay/economy/auction_fast_helpers.gd")
const _CastLife := preload("res://src/gameplay/world/cast_life_engine.gd")
const _PruningFast := preload("res://src/gameplay/world/world_pruning_fast.gd")
const _PruningIndex := preload("res://src/gameplay/world/world_pruning_index.gd")
const _S8FastCache := preload("res://src/gameplay/world/s8_fast_cache.gd")


func _make_cast_life_fixture(seed_str: String) -> Dictionary:
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "seed": seed_str})
	var r_id: String = db.add("regions", {"name": "Bắc Vực", "continent_id": 1, "places": []})
	var pl_id: String = db.add("places", {
		"name": "Băng Tâm Các",
		"continent_id": 42,
		"region_id": r_id,
		"kind": "sect_hq",
		"density": 2.0,
		"hidden": false,
	})
	var s_id: String = db.add("sects", {
		"name": "Băng Tâm Các",
		"key": "bang_tam",
		"kind": "great",
		"status": "active",
		"specialty": "kiem_tu",
		"hq_place_id": pl_id,
		"treasury": 10000.0,
		"attitude": {},
		"relation": {},
		"wars": [],
		"members": [],
	})
	db.put(WorldEconomy.TABLE, {
		"id": WorldEconomy.market_id(s_id),
		"sect_id": s_id,
		"classes": {"herb_1": {"kind": "herb", "p": 1.0}},
		"event_shocks": [],
	})
	var p_a: String = db.add("people", {
		"name": "Bạch Ngưng Lộ",
		"cast_key": "ck_alpha",
		"alive": true,
		"gender": "female",
		"age": 24.0,
		"realm_index": 2,
		"stage": 1,
		"sect_id": s_id,
		"sect_rank": "noi_mon",
		"location_id": pl_id,
		"home_id": pl_id,
		"attitude": 0,
		"thien_phu": {"khi_van": 80},
		"npc_traits": {"personality": ["calm"], "gained": [], "path": [], "health": [], "coping": {}},
	})
	var p_b: String = db.add("people", {
		"name": "Tô Vân Thanh",
		"cast_key": "ck_beta",
		"alive": true,
		"gender": "male",
		"age": 26.0,
		"realm_index": 2,
		"stage": 2,
		"sect_id": s_id,
		"sect_rank": "noi_mon",
		"location_id": pl_id,
		"home_id": pl_id,
		"attitude": 0,
		"thien_phu": {"khi_van": 78},
		"npc_traits": {"personality": ["diligent"], "gained": [], "path": [], "health": [], "coping": {}},
	})
	return {"db": db, "s_id": s_id, "p_a": p_a, "p_b": p_b}


func test_cast_life_intra_season_world_flag_and_market_shock_chaining() -> void:
	var gd := game_data()
	var seed_str := "wave1_chain_seed_7"
	var year := 5
	var season := 1
	var rot: int = RngUtils.keyed_index("cl_sc_rot:%s:%d:%d" % [seed_str, year, season], 2)

	# Part A: Scenario A sets world flag `flag_chain_f` -> Scenario B requires `flag_chain_f` in same season.
	var fx1: Dictionary = _make_cast_life_fixture(seed_str)
	var db1: WorldDB = fx1["db"] as WorldDB
	var sc_set_flag := {
		"id": "sc_set_flag",
		"max_fires": 1,
		"year_min": 1,
		"actors": [{"cast_keys": ["ck_alpha"]}],
		"outcomes": [{
			"id": "ok",
			"weight": 1.0,
			"set_world_flags": ["flag_chain_f"],
			"headline_vi": "{a} khai mở cơ duyên",
			"headline_en": "{a} unlocks a hidden seal",
		}],
	}
	var sc_req_flag := {
		"id": "sc_req_flag",
		"max_fires": 1,
		"year_min": 1,
		"requires_flags": ["flag_chain_f"],
		"actors": [{"cast_keys": ["ck_beta"]}],
		"outcomes": [{
			"id": "ok",
			"weight": 1.0,
			"headline_vi": "{a} ứng triệu hành động",
			"headline_en": "{a} responds to the unlocked seal",
		}],
	}
	var sc_arr_flag: Array = [null, null]
	sc_arr_flag[rot] = sc_set_flag
	sc_arr_flag[1 - rot] = sc_req_flag
	var doc_flag := {
		"featured_cast": ["ck_alpha", "ck_beta"],
		"max_scenarios_per_season": 4,
		"scenarios": sc_arr_flag,
	}
	var news1: Array = []
	var rng1 := RandomNumberGenerator.new()
	rng1.seed = 101
	var ids1: Array = _CastLife.tick_season(db1, gd, rng1, year, season, news1, null, null, "", doc_flag)
	var hist1: Dictionary = _CastLife.state(db1).get("scenario_history", {}) as Dictionary
	assert_eq(ids1.size(), 2, "both flag-chained scenarios fire in the same season")
	assert_eq(int(Dictionary(hist1.get("sc_set_flag", {})).get("fires", 0)), 1, "flag producer scenario fired")
	assert_eq(int(Dictionary(hist1.get("sc_req_flag", {})).get("fires", 0)), 1, "flag consumer scenario fired same season")

	# No-op speedup sanity: when ONLY the flag consumer exists and flag is unset, nothing fires.
	var fx_noop: Dictionary = _make_cast_life_fixture(seed_str)
	var db_noop: WorldDB = fx_noop["db"] as WorldDB
	var doc_noop := {
		"featured_cast": ["ck_alpha", "ck_beta"],
		"max_scenarios_per_season": 4,
		"scenarios": [sc_req_flag],
	}
	var rng_noop := RandomNumberGenerator.new()
	rng_noop.seed = 102
	var ids_noop: Array = _CastLife.tick_season(db_noop, gd, rng_noop, year, season, [], null, null, "", doc_noop)
	assert_true(ids_noop.is_empty(), "unsatisfied scenario alone returns early with zero fires")

	# Part B: Scenario A creates a market shock -> Scenario B requires market shock in same season.
	var fx2: Dictionary = _make_cast_life_fixture(seed_str)
	var db2: WorldDB = fx2["db"] as WorldDB
	var sc_make_shock := {
		"id": "sc_make_shock",
		"max_fires": 1,
		"year_min": 1,
		"actors": [{"cast_keys": ["ck_alpha"]}],
		"outcomes": [{
			"id": "ok",
			"weight": 1.0,
			"market_shock": [{"actor_idx": 0, "good_kind": "herb", "delta": 0.25, "duration_seasons": 4}],
			"headline_vi": "{a} thu mua linh thảo quy mô lớn",
			"headline_en": "{a} buys out regional spirit herbs",
		}],
	}
	var sc_req_shock := {
		"id": "sc_req_shock",
		"max_fires": 1,
		"year_min": 1,
		"requires_market_shock": true,
		"actors": [{"cast_keys": ["ck_beta"]}],
		"outcomes": [{
			"id": "ok",
			"weight": 1.0,
			"headline_vi": "{a} nhân biến động phường thị xuất thủ",
			"headline_en": "{a} capitalizes on the market shock",
		}],
	}
	var sc_arr_shock: Array = [null, null]
	sc_arr_shock[rot] = sc_make_shock
	sc_arr_shock[1 - rot] = sc_req_shock
	var doc_shock := {
		"featured_cast": ["ck_alpha", "ck_beta"],
		"max_scenarios_per_season": 4,
		"scenarios": sc_arr_shock,
	}
	var news2: Array = []
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 103
	var ids2: Array = _CastLife.tick_season(db2, gd, rng2, year, season, news2, null, null, "", doc_shock)
	var hist2: Dictionary = _CastLife.state(db2).get("scenario_history", {}) as Dictionary
	assert_eq(ids2.size(), 2, "both market-shock-chained scenarios fire in the same season")
	assert_eq(int(Dictionary(hist2.get("sc_make_shock", {})).get("fires", 0)), 1, "shock producer scenario fired")
	assert_eq(int(Dictionary(hist2.get("sc_req_shock", {})).get("fires", 0)), 1, "shock consumer scenario fired same season")

	_CastLife.evict_db_cache(db1.get_instance_id())
	_CastLife.evict_db_cache(db_noop.get_instance_id())
	_CastLife.evict_db_cache(db2.get_instance_id())


func test_event_prepare_met_att_mortal_attitude_ripple_matches_reload() -> void:
	var db := WorldDB.new()
	var pl_id: String = db.add("people", {
		"name": "Player",
		"alive": true,
		"is_player": true,
		"met_list": [],
	})
	var c_pids: Array[String] = []
	var o_pids: Array[String] = []
	for i in 270:
		var is_cast: bool = i < 10
		var pid: String = db.add("people", {
			"name": "NPC_%d" % i,
			"alive": true,
			"is_player": false,
			"is_beast": false,
			"cast_key": ("cast_%d" % i) if is_cast else "",
			"attitude": 0,
			"met_player": false,
		})
		if is_cast:
			c_pids.append(pid)
		else:
			o_pids.append(pid)
	c_pids.sort()
	o_pids.sort()

	var ppl_tbl: Dictionary = db.table_view("people")
	var total_ppl: int = ppl_tbl.size()
	assert_true(total_ppl > 256, "fixture exceeds 256-person fast-path threshold")

	# Warm up S8FastCache so ma_st.synced == true and ma_st.dirty == false.
	var warm_c: Array[String] = c_pids.duplicate()
	var warm_o: Array[String] = o_pids.duplicate()
	var prep_warm: Array = _S8FastCache.event_prepare_met_att(
		db, ppl_tbl, warm_c, warm_o, true, total_ppl, pl_id, [], {}
	)
	assert_true((prep_warm[0] as Array).is_empty(), "initially no NPC has attitude or met_player")

	# Apply an off-list mortal attitude ripple (NOT in player.met_list, dirty flag untouched).
	var ripple_pid: String = o_pids[42]
	var ripple_rec: Dictionary = db.peek_record("people", ripple_pid)
	ripple_rec["attitude"] = 25

	# Continuous (warm cache) run.
	var cont_c: Array[String] = c_pids.duplicate()
	var cont_o: Array[String] = o_pids.duplicate()
	var prep_cont: Array = _S8FastCache.event_prepare_met_att(
		db, ppl_tbl, cont_c, cont_o, true, total_ppl, pl_id, [], {}
	)
	var cont_met_ids: Array[String] = []
	for rec_v in prep_cont[0] as Array:
		cont_met_ids.append(str((rec_v as Dictionary).get("id", "")))
	var cont_extra: Array[String] = prep_cont[1] as Array[String]
	var cont_other: Array[String] = prep_cont[2] as Array[String]

	# Save/reload (cold cache) run.
	var db_reload := WorldDB.from_dict(db.to_dict())
	var reload_tbl: Dictionary = db_reload.table_view("people")
	var rel_c: Array[String] = c_pids.duplicate()
	var rel_o: Array[String] = o_pids.duplicate()
	var prep_rel: Array = _S8FastCache.event_prepare_met_att(
		db_reload, reload_tbl, rel_c, rel_o, true, reload_tbl.size(), pl_id, [], {}
	)
	var rel_met_ids: Array[String] = []
	for rec_v in prep_rel[0] as Array:
		rel_met_ids.append(str((rec_v as Dictionary).get("id", "")))
	var rel_extra: Array[String] = prep_rel[1] as Array[String]
	var rel_other: Array[String] = prep_rel[2] as Array[String]

	assert_true(cont_met_ids.has(ripple_pid), "continuous mortal run includes off-met_list attitude-rippled NPC")
	assert_true(rel_met_ids.has(ripple_pid), "reloaded mortal run includes off-met_list attitude-rippled NPC")
	assert_eq(cont_met_ids, rel_met_ids, "met_att_recs identical between continuous and save/reload")
	assert_eq(cont_extra, rel_extra, "extra_must identical between continuous and save/reload")
	assert_eq(cont_other, rel_other, "other_pool identical between continuous and save/reload")

	_S8FastCache.evict_db_cache(db.get_instance_id())
	_S8FastCache.evict_db_cache(db_reload.get_instance_id())


func test_tie_hook_pass_prepare_cold_reload_incremental_parity() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var pl_id: String = db.add("places", {"name": "Peak", "kind": "city", "hidden": false})
	var pids: Array[String] = []
	for i in 16:
		pids.append(db.add("people", {
			"name": "P_%d" % i,
			"alive": true,
			"realm_index": 2 if i % 2 == 0 else 1,
			"location_id": pl_id,
		}))
	for i in 8:
		var a: String = pids[i * 2]
		var b: String = pids[i * 2 + 1]
		db.add("ties", {"a": a, "b": b, "pin": {"dao_lu": true}, "s": {}})

	# Run initial full pass so meta.inc becomes true and buckets are populated.
	TieTick.hook_pass(gd, db, 1, false)
	var meta_warm: Dictionary = db.get_record("world", "w_tie_rows")
	assert_true(bool(meta_warm.get("inc", false)), "initial hook_pass sets meta.inc = true")

	# Simulate save/reload (fresh WorldDB instance -> cold _tie_slice_by_db cache, saved meta.inc == true).
	var db_reload := WorldDB.from_dict(db.to_dict())
	var meta_cold: Dictionary = db_reload.get_record("world", "w_tie_rows")
	assert_true(bool(meta_cold.get("inc", false)), "reloaded meta preserves inc = true")

	var k := 4
	var marked: Array = [pids[0]]
	var prep_warm: Array = _S8FastCache.tie_hook_pass_prepare(db, 2, false, meta_warm, k, marked)
	var prep_cold: Array = _S8FastCache.tie_hook_pass_prepare(db_reload, 2, false, meta_cold, k, marked)
	var todo_warm: Array = (prep_warm[0] as Dictionary).keys()
	var todo_cold: Array = (prep_cold[0] as Dictionary).keys()
	todo_warm.sort()
	todo_cold.sort()

	assert_eq(todo_cold, todo_warm, "cold-reload incremental todo matches warm continuous todo")
	assert_true(todo_cold.size() < pids.size(), "cold-reload incremental pass queues only marked + 1/k slice, not full roster")

	_S8FastCache.evict_db_cache(db.get_instance_id())
	_S8FastCache.evict_db_cache(db_reload.get_instance_id())


func test_cast_life_compiled_bypasses_cache_for_mutable_dicts() -> void:
	var mut_doc := {
		"scenarios": [{
			"id": "sc_v1",
			"actors": [{"cast_keys": ["ck_a"]}],
			"outcomes": [{"id": "ok", "weight": 1.0}],
		}],
	}
	var c1: Dictionary = _S8FastCache.cast_life_compiled(mut_doc)
	assert_eq(str((c1["sc_compiled"][0] as Dictionary)["id"]), "sc_v1", "initial mutable compile matches")
	(mut_doc["scenarios"][0] as Dictionary)["id"] = "sc_v2"
	var c2: Dictionary = _S8FastCache.cast_life_compiled(mut_doc)
	assert_eq(str((c2["sc_compiled"][0] as Dictionary)["id"]), "sc_v2", "mutated dict is recompiled, not aliased stale")

	var ro_doc := {
		"scenarios": [{
			"id": "sc_frozen",
			"actors": [{"cast_keys": ["ck_a"]}],
			"outcomes": [{"id": "ok", "weight": 1.0}],
		}],
	}
	ro_doc.make_read_only()
	var cr1: Dictionary = _S8FastCache.cast_life_compiled(ro_doc)
	var cr2: Dictionary = _S8FastCache.cast_life_compiled(ro_doc)
	assert_true(is_same(cr1, cr2), "read-only doc hits S8FastCache.cast_life_compiled cache")


func test_world_pruning_index_registers_evictor_and_prunes_dead_weakrefs() -> void:
	# Reset evictor registration flag to prove each cache path self-registers.
	var db_ev := WorldDB.new()
	db_ev.add("places", {"name": "Wilds", "kind": "wild", "hidden": false})
	db_ev.add("people", {"name": "Beast", "alive": true, "is_beast": true})
	db_ev.log_event(1, 0, "npc_agency", "test", [], [], [], {})
	var ev_id: int = db_ev.get_instance_id()

	assert_eq(_PruningIndex.count_living_wild_beasts(db_ev), 1, "wild beast count populated")
	var wp: Dictionary = _PruningIndex.cached_wild_places(db_ev, ["wild"], ["wild"])
	assert_eq((wp["places"] as Array).size(), 1, "wild places cache populated")
	_PruningIndex.sync_event_index(db_ev, db_ev.table_view("events"), 1, "")
	assert_true(_PruningIndex._wild_beast_idx_by_db.has(ev_id), "wild beast cache entry present")
	assert_true(_PruningIndex._wild_places_by_db.has(ev_id), "wild places cache entry present")
	assert_true(_PruningIndex._event_idx_by_db.has(ev_id), "event index cache entry present")

	WorldDB.evict_all_caches(ev_id)
	assert_false(_PruningIndex._wild_beast_idx_by_db.has(ev_id), "WorldDB.evict_all_caches clears wild beast cache")
	assert_false(_PruningIndex._wild_places_by_db.has(ev_id), "WorldDB.evict_all_caches clears wild places cache")
	assert_false(_PruningIndex._event_idx_by_db.has(ev_id), "WorldDB.evict_all_caches clears event index cache")

	# Populate 20 short-lived DBs without explicit eviction; dead WeakRefs must prune at cap >= 16.
	for _i in 20:
		var tmp_db := WorldDB.new()
		tmp_db.add("places", {"name": "Forest", "kind": "wild", "hidden": false})
		tmp_db.add("people", {"name": "Wolf", "alive": true, "is_beast": true})
		tmp_db.log_event(1, 0, "npc_agency", "e", [], [], [], {})
		_PruningIndex.count_living_wild_beasts(tmp_db)
		_PruningIndex.cached_wild_places(tmp_db, ["wild"], ["wild"])
		_PruningIndex.sync_event_index(tmp_db, tmp_db.table_view("events"), 1, "")

	assert_true(_PruningIndex._wild_beast_idx_by_db.size() <= 16, "wild beast map stays bounded <= 16")
	assert_true(_PruningIndex._wild_places_by_db.size() <= 16, "wild places map stays bounded <= 16")
	assert_true(_PruningIndex._event_idx_by_db.size() <= 16, "event index map stays bounded <= 16")


func test_world_db_remove_same_count_readd_invalidates_s2_and_agency_caches() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var r1: String = db.add("regions", {"name": "R1", "continent_id": 1, "places": []})
	var r2: String = db.add("regions", {"name": "R2", "continent_id": 1, "places": []})
	var p1: String = db.add("places", {"name": "P1", "continent_id": 1, "region_id": r1, "kind": "city", "density": 1.0, "hidden": false})
	var p2: String = db.add("places", {"name": "P2", "continent_id": 2, "region_id": r2, "kind": "city", "density": 1.0, "hidden": false})
	var s1: String = db.add("sects", {"name": "S1", "key": "s1", "kind": "minor", "status": "active", "hq_place_id": p1})
	var s2: String = db.add("sects", {"name": "S2", "key": "s2", "kind": "minor", "status": "active", "hq_place_id": p2})
	db.add("people", {"name": "Elder", "alive": true, "realm_index": 2, "stage": 1, "sect_id": s1, "location_id": p1, "home_id": p1})

	var empty_ambs := {"ids": [] as Array[String], "ttl_seasons": PackedInt32Array(), "trait_weights": []}
	db.ensure_people_soa({"gd": gd})
	db.ensure_agency_soa(gd, empty_ambs, {}, {}, "w3_test")
	assert_true(db.s2_sid_to_idx_view().has(s1), "initial s1 present in _s2_ctx_sid_to_idx")
	assert_true(db.s2_place_to_idx_view().has(p1), "initial p1 present in _s2_ctx_place_to_idx")
	assert_true(db.s2_reg_to_idx_view().has(r1), "initial r1 present in _s2_ctx_reg_to_idx")
	assert_eq(int(db._ag_geo_lex_counts[0]), 2, "agency place lex count initialized to 2")
	assert_eq(int(db._ag_geo_lex_counts[1]), 2, "agency sect lex count initialized to 2")

	# 1. Remove + same-count re-add on "sects"
	var ep_s: int = db._ag_epoch
	db.remove("sects", s1)
	var s3: String = db.add("sects", {"name": "S3", "key": "s3", "kind": "minor", "status": "active", "hq_place_id": p2})
	assert_true(db._ag_epoch > ep_s, "sects remove bumps _ag_epoch")
	assert_eq(int(db._ag_geo_lex_counts[1]), -1, "sects remove resets _ag_geo_lex_counts[1]")
	assert_eq(int(db._s2_last_counts[1]), -1, "sects remove resets _s2_last_counts[1]")
	assert_eq(db._s2_geo_sig, "", "sects remove clears _s2_geo_sig")
	db.ensure_people_soa({"gd": gd})
	db.ensure_agency_soa(gd, empty_ambs, {}, {}, "w3_test")
	assert_false(db.s2_sid_to_idx_view().has(s1), "removed sect s1 evicted from _s2_ctx_sid_to_idx after same-count re-add")
	assert_true(db.s2_sid_to_idx_view().has(s3), "replacement sect s3 indexed in _s2_ctx_sid_to_idx")
	assert_eq(db.s2_sid_to_idx_view().size(), 2, "sect index size matches same-count table")
	assert_eq(int(db._ag_geo_lex_counts[1]), 2, "agency sect lex cache rebuilt after same-count re-add")
	assert_true(db.s2_sid_to_idx_view().has(s2), "untouched sect s2 retained")

	# 2. Remove + same-count re-add on "places"
	var ep_p: int = db._ag_epoch
	db.remove("places", p1)
	var p3: String = db.add("places", {"name": "P3", "continent_id": 3, "region_id": r2, "kind": "city", "density": 1.0, "hidden": false})
	assert_true(db._ag_epoch > ep_p, "places remove bumps _ag_epoch")
	assert_eq(int(db._ag_geo_lex_counts[0]), -1, "places remove resets _ag_geo_lex_counts[0]")
	assert_eq(int(db._s2_last_counts[0]), -1, "places remove resets _s2_last_counts[0]")
	assert_eq(db._s2_geo_sig, "", "places remove clears _s2_geo_sig")
	db.ensure_people_soa({"gd": gd})
	db.ensure_agency_soa(gd, empty_ambs, {}, {}, "w3_test")
	assert_false(db.s2_place_to_idx_view().has(p1), "removed place p1 evicted from _s2_ctx_place_to_idx after same-count re-add")
	assert_true(db.s2_place_to_idx_view().has(p3), "replacement place p3 indexed in _s2_ctx_place_to_idx")
	assert_eq(db.s2_place_to_idx_view().size(), 2, "place index size matches same-count table")
	assert_eq(int(db._ag_geo_lex_counts[0]), 2, "agency place lex cache rebuilt after same-count re-add")
	assert_true(db._ag_place_idx_to_id.has(p3) and not db._ag_place_idx_to_id.has(p1), "agency _ag_place_idx_to_id replaced p1 with p3")

	# 3. Remove + same-count re-add on "regions"
	var ep_r: int = db._ag_epoch
	db.remove("regions", r1)
	var r3: String = db.add("regions", {"name": "R3", "continent_id": 1, "places": []})
	assert_true(db._ag_epoch > ep_r, "regions remove bumps _ag_epoch")
	assert_eq(int(db._s2_last_counts[2]), -1, "regions remove resets _s2_last_counts[2]")
	assert_eq(db._s2_geo_sig, "", "regions remove clears _s2_geo_sig")
	db.ensure_people_soa({"gd": gd})
	assert_false(db.s2_reg_to_idx_view().has(r1), "removed region r1 evicted from _s2_ctx_reg_to_idx after same-count re-add")
	assert_true(db.s2_reg_to_idx_view().has(r3), "replacement region r3 indexed in _s2_ctx_reg_to_idx")
	assert_eq(db.s2_reg_to_idx_view().size(), 2, "region index size matches same-count table")

	WorldDB.evict_all_caches(db.get_instance_id())


func test_auction_gs_visitors_shared_enforces_cross_region_realm_floor() -> void:
	var db := WorldDB.new()
	var r_host: String = db.add("regions", {"name": "Host", "continent_id": 1, "places": []})
	var r_other: String = db.add("regions", {"name": "Other", "continent_id": 1, "places": []})
	var pl_host: String = db.add("places", {"name": "HostHall", "region_id": r_host, "kind": "sect_hq", "hidden": false})
	var pl_other: String = db.add("places", {"name": "OtherHall", "region_id": r_other, "kind": "city", "hidden": false})
	var s_host: String = db.add("sects", {"name": "HostSect", "key": "host_s", "kind": "great", "status": "active", "hq_place_id": pl_host})
	db.put(WorldEconomy.TABLE, {
		"id": WorldEconomy.market_id(s_host),
		"sect_id": s_host,
		"regions": {r_host: true, r_other: true},
	})

	var p_local_r1_elder: String = db.add("people", {
		"name": "LocalElder", "alive": true, "realm_index": 1, "sect_rank": "truong_lao", "location_id": pl_host,
	})
	var _p_local_r1_outer: String = db.add("people", {
		"name": "LocalOuter", "alive": true, "realm_index": 1, "sect_rank": "noi_mon", "location_id": pl_host,
	})
	var _p_other_r1_outer: String = db.add("people", {
		"name": "OtherR1", "alive": true, "realm_index": 1, "sect_rank": "noi_mon", "location_id": pl_other,
	})
	var p_other_r2_outer: String = db.add("people", {
		"name": "OtherR2", "alive": true, "realm_index": 2, "sect_rank": "noi_mon", "location_id": pl_other,
	})
	var p_other_r4: String = db.add("people", {
		"name": "OtherR4", "alive": true, "realm_index": 4, "sect_rank": "noi_mon", "location_id": pl_other,
	})

	var auc := {"market_sect_id": s_host, "region_id": r_host}
	var place_reg := {pl_host: r_host, pl_other: r_other}
	var pool_ctx := {}

	var vis_r1: Array = _AuctionFastHelpers.gs_visitors_shared(db, auc, pool_ctx, place_reg, "", 1)
	var ids_r1: Array[String] = []
	for rec_v in vis_r1:
		ids_r1.append(str((rec_v as Dictionary)["id"]))
	var exp_r1: Array[String] = [p_local_r1_elder, p_other_r2_outer, p_other_r4]
	exp_r1.sort()
	assert_eq(ids_r1, exp_r1, "min_realm=1 keeps local r=1 elder and cross-region r>=2, excludes cross-region r<2")

	var vis_r2: Array = _AuctionFastHelpers.gs_visitors_shared(db, auc, pool_ctx, place_reg, "", 2)
	var ids_r2: Array[String] = []
	for rec_v in vis_r2:
		ids_r2.append(str((rec_v as Dictionary)["id"]))
	var exp_r2: Array[String] = [p_other_r2_outer, p_other_r4]
	exp_r2.sort()
	assert_eq(ids_r2, exp_r2, "min_realm=2 excludes local r=1 elder while preserving cross-region r>=2")

	var vis_ex: Array = _AuctionFastHelpers.gs_visitors_shared(db, auc, pool_ctx, place_reg, p_other_r2_outer, 1)
	var ids_ex: Array[String] = []
	for rec_v in vis_ex:
		ids_ex.append(str((rec_v as Dictionary)["id"]))
	var exp_ex: Array[String] = [p_local_r1_elder, p_other_r4]
	exp_ex.sort()
	assert_eq(ids_ex, exp_ex, "exclude_id filters out excluded visitor without polluting cached pool")

	WorldDB.evict_all_caches(db.get_instance_id())


func test_world_pruning_index_sync_ledger_index_bumps_ver_on_inplace_shrink() -> void:
	var db := WorldDB.new()
	var ledgers := {
		"id": "w_world_ledgers",
		"dynasties": {
			"s1": [
				{"person_id": "p_1"},
				{"person_id": "p_2"},
			],
		},
		"artifacts": {
			"art_1": {
				"holder_id": "p_1",
				"events": [
					{"actor_id": "p_1"},
					{"actor_id": "p_3"},
				],
			},
		},
		"wars": [
			{"status": "ended", "end_year": 1, "winner_leader_id": "p_1"},
			{"status": "ended", "end_year": 2, "winner_leader_id": "p_4"},
		],
		"eras": [],
	}
	db.put("world", ledgers)

	var st0: Dictionary = _PruningIndex.sync_ledger_index(db)
	var v0: int = int(st0["ver"])
	assert_true(v0 >= 1, "initial ledger index ver initialized")
	assert_true((st0["raw_person_ids"] as Dictionary).has("p_4"), "initial ledger index captures p_4")

	# 1. Nested in-place shrink inside dynasties[s1] (top-level dict size unchanged, same ref)
	(ledgers["dynasties"]["s1"] as Array).pop_back()
	var st1: Dictionary = _PruningIndex.sync_ledger_index(db)
	var v1: int = int(st1["ver"])
	assert_true(v1 > v0, "sync_ledger_index bumps ver on in-place dynasties array shrink")

	# 2. Nested in-place shrink inside artifacts[art_1].events (top-level dict size unchanged, same ref)
	(ledgers["artifacts"]["art_1"]["events"] as Array).pop_back()
	var st2: Dictionary = _PruningIndex.sync_ledger_index(db)
	var v2: int = int(st2["ver"])
	assert_true(v2 > v1, "sync_ledger_index bumps ver on in-place artifact events array shrink")

	# 3. Top-level in-place shrink on wars array (triggers full rebuild + clears removed person id)
	(ledgers["wars"] as Array).pop_back()
	var st3: Dictionary = _PruningIndex.sync_ledger_index(db)
	var v3: int = int(st3["ver"])
	assert_true(v3 > v2, "sync_ledger_index bumps ver on top-level wars array shrink")
	assert_false((st3["raw_person_ids"] as Dictionary).has("p_4"), "top-level shrink rebuild clears removed p_4")

	WorldDB.evict_all_caches(db.get_instance_id())


func test_auction_diag_eval_cache_invalidates_on_inplace_trait_and_layer_edits() -> void:
	_AuctionEvalCache.clear_all()
	var gd := game_data()
	var db := WorldDB.new()
	var s_id: String = db.add("sects", {
		"name": "Test Sect",
		"key": "test_sect",
		"kind": "minor",
		"status": "active",
		"halls": {"main": 1},
	})
	var diag_list: Array = gd.file(Diagrams.FILE).get("diagrams", []) as Array
	assert_true(not diag_list.is_empty(), "diagrams data loaded")
	var diag_rec: Dictionary = diag_list[0] as Dictionary
	var diag_id: String = str(diag_rec.get("id", ""))
	var diag_item := {
		"kind": "diagram_manual",
		"diagram_id": diag_id,
		"grade": int(diag_rec.get("grade", 1)),
	}
	var tech_id := "test_main_tech"
	var tech_entry := {
		"id": tech_id,
		"layer": 1,
		"def": {"id": tech_id, "name": "Test Tech", "arts": [], "bonuses": []},
	}
	var npc_traits := {"personality": ["calm"], "gained": [], "path": [], "health": [], "coping": {}}
	var techniques := {tech_id: tech_entry}
	var tree_nodes := [10, 20, 30]
	var linh_can := {"elements": ["kim"], "variants": {}}
	var tie_rows := [{"stat": "atk_pct", "value": 1}]
	var interaction_buffs := [{"stat": "def_pct", "value": 1}]
	var quest_boons := [{"mods": []}]
	var tribulation_buffs := [{"mods": []}]
	var perks := ["perk_a"]
	var formations := {"f1": 1}
	var nid: String = db.add("people", {
		"name": "Diag Buyer",
		"alive": true,
		"realm_index": maxi(3, int(diag_rec.get("realm_min", 0))),
		"stage": 1,
		"level": 10,
		"is_beast": false,
		"sect_id": s_id,
		"skills": {"tran_phap": {"level": maxi(5, int(diag_rec.get("skill_min", 0)))}},
		"main_tech": tech_id,
		"second_tech": "",
		"aux_tech": [],
		"techniques": techniques,
		"equipped": [],
		"equip_slots": {},
		"tree_nodes": tree_nodes,
		"capabilities": [],
		"slotted_talismans": [],
		"known_diagrams": [],
		"linh_can": linh_can,
		"tie_rows": tie_rows,
		"interaction_buffs": interaction_buffs,
		"quest_boons": quest_boons,
		"tribulation_buffs": tribulation_buffs,
		"perks": perks,
		"formations": formations,
		"npc_traits": npc_traits,
	})
	var npc: Dictionary = db.peek_record("people", nid)
	var gid: int = gd.get_instance_id()
	var eff_tree: DaoDoTree = (
		DaoDoTree.load_map(gd)
		if (gd.registry != null and gd.registry.has_file(DaoDoTree.MAP_FILE))
		else null
	)
	var tid: int = eff_tree.get_instance_id() if eff_tree != null else 0

	# Warm AuctionEvalCache via MarketEval.eval_stage2b.
	var warm_cache_1: Dictionary = {}
	var _val1: float = MarketEval.eval_stage2b(gd, db, npc, diag_item, 0.5, null, warm_cache_1)
	var sig_before: Array = _AuctionEvalCache.diag_eval_sig(db, npc)
	var initial_hit: Variant = _AuctionEvalCache.get_mt_diag_eval(db, gid, tid, nid, sig_before)
	assert_true(initial_hit is Array, "initial eval_stage2b populates AuctionEvalCache diag_eval")

	# Verify interior tree_nodes mutation (same size & same tail) invalidates diag_eval_sig.
	tree_nodes[1] = 25
	var sig_tn: Array = _AuctionEvalCache.diag_eval_sig(db, npc)
	assert_false(_AuctionEvalCache._diag_sig_eq(sig_before, sig_tn), "interior tree_nodes edit invalidates diag_eval_sig")
	tree_nodes[1] = 20

	# Verify in-place mutation of every mutable sub-container invalidates diag_eval_sig (same refs).
	var halls_ref: Dictionary = (db.peek_record("sects", s_id)["halls"]) as Dictionary
	linh_can["elements"].append("hoa")
	assert_false(_AuctionEvalCache._diag_sig_eq(sig_before, _AuctionEvalCache.diag_eval_sig(db, npc)), "linh_can in-place edit invalidates sig")
	linh_can["elements"].pop_back()
	halls_ref["main"] = 2
	assert_false(_AuctionEvalCache._diag_sig_eq(sig_before, _AuctionEvalCache.diag_eval_sig(db, npc)), "halls in-place edit invalidates sig")
	halls_ref["main"] = 1
	tie_rows[0]["value"] = 2
	assert_false(_AuctionEvalCache._diag_sig_eq(sig_before, _AuctionEvalCache.diag_eval_sig(db, npc)), "tie_rows in-place edit invalidates sig")
	tie_rows[0]["value"] = 1
	interaction_buffs[0]["value"] = 2
	assert_false(_AuctionEvalCache._diag_sig_eq(sig_before, _AuctionEvalCache.diag_eval_sig(db, npc)), "interaction_buffs in-place edit invalidates sig")
	interaction_buffs[0]["value"] = 1
	quest_boons[0]["mods"].append("m1")
	assert_false(_AuctionEvalCache._diag_sig_eq(sig_before, _AuctionEvalCache.diag_eval_sig(db, npc)), "quest_boons in-place edit invalidates sig")
	quest_boons[0]["mods"].pop_back()
	tribulation_buffs[0]["mods"].append("m1")
	assert_false(_AuctionEvalCache._diag_sig_eq(sig_before, _AuctionEvalCache.diag_eval_sig(db, npc)), "tribulation_buffs in-place edit invalidates sig")
	tribulation_buffs[0]["mods"].pop_back()
	perks.append("perk_b")
	assert_false(_AuctionEvalCache._diag_sig_eq(sig_before, _AuctionEvalCache.diag_eval_sig(db, npc)), "perks in-place edit invalidates sig")
	perks.pop_back()
	formations["f1"] = 2
	assert_false(_AuctionEvalCache._diag_sig_eq(sig_before, _AuctionEvalCache.diag_eval_sig(db, npc)), "formations in-place edit invalidates sig")
	formations["f1"] = 1

	# In-place grant_v2("soul_wound") and slotted technique layer bump on the exact same Dict refs.
	var grant_res: String = NpcTraits.grant_v2(gd, npc, "soul_wound", 1, db)
	assert_eq(grant_res, "granted", "NpcTraits.grant_v2 grants soul_wound")
	assert_true(is_same(npc["npc_traits"], npc_traits), "npc_traits Dict ref unchanged")
	tech_entry["layer"] = 4
	assert_true(is_same(npc["techniques"], techniques), "techniques Dict ref unchanged")
	assert_true(is_same(techniques[tech_id], tech_entry), "tech entry Dict ref unchanged")

	var sig_after: Array = _AuctionEvalCache.diag_eval_sig(db, npc)
	assert_false(_AuctionEvalCache._diag_sig_eq(sig_before, sig_after), "in-place trait+layer edits invalidate diag_eval_sig")
	assert_true(sig_after[31] != sig_before[31], "npc_traits content hash changed")
	assert_true(sig_after[32] != sig_before[32], "l_sig changed after slotted tech layer bump")
	assert_true(_AuctionEvalCache.get_mt_diag_eval(db, gid, tid, nid, sig_after) == null, "warm cache misses after in-place edits")

	# Re-evaluate with warm cache (cross-season _mt_diag_by_db populated) vs cold cache (clear_all).
	var warm_cache_2: Dictionary = {}
	var warm_val: float = MarketEval.eval_stage2b(gd, db, npc, diag_item, 0.5, null, warm_cache_2)
	var warm_hit: Array = _AuctionEvalCache.get_mt_diag_eval(db, gid, tid, nid, sig_after) as Array
	assert_true(warm_hit != null, "warm re-eval repopulates cache with new sig")

	_AuctionEvalCache.clear_all()
	var cold_cache: Dictionary = {}
	var cold_val: float = MarketEval.eval_stage2b(gd, db, npc, diag_item, 0.5, null, cold_cache)
	var cold_hit: Array = _AuctionEvalCache.get_mt_diag_eval(db, gid, tid, nid, sig_after) as Array
	assert_true(cold_hit != null, "cold eval populates cache")

	assert_eq(int(warm_hit[0]), int(cold_hit[0]), "warm vs cold diag_slot_count match")
	assert_eq(warm_hit[1], cold_hit[1], "warm vs cold diag_arts match")
	assert_eq(float(warm_hit[2]), float(cold_hit[2]), "warm vs cold diag_best_known_fit match")
	assert_eq(warm_val, cold_val, "warm vs cold eval_stage2b return value match")

	_AuctionEvalCache.clear_all()
	WorldDB.evict_all_caches(db.get_instance_id())


func test_world_pruning_fast_unpins_inplace_death_year_and_attitude_edits() -> void:
	var db := WorldDB.new()
	var pid_dy: String = db.add("people", {
		"name": "MissingDeathYear",
		"alive": false,
		"compacted": false,
		"is_player": false,
		"attitude": 0,
	})
	var pid_att: String = db.add("people", {
		"name": "AttitudePinned",
		"alive": false,
		"compacted": false,
		"is_player": false,
		"death_year": 1,
		"attitude": 20,
		"observer_watched": false,
	})
	var rec_dy: Dictionary = db.peek_record("people", pid_dy)
	var rec_att: Dictionary = db.peek_record("people", pid_att)

	var dead_idx_by_db: Dictionary = {}
	var event_idx_by_db: Dictionary = {}
	var dead_uncompacted := {pid_dy: true, pid_att: true}
	var ledger_st := {"ver": 1, "shrunk": false, "raw_person_ids": {}}

	# Initial sync: pid_dy pinned in dy_missing.
	var res0: Dictionary = _PruningFast.sync_dead_index_pinned(
		db, dead_idx_by_db, event_idx_by_db, dead_uncompacted, 10, 2, 5, "", ledger_st, {}
	)
	var st: Dictionary = res0["st"] as Dictionary
	var dy_miss: Dictionary = st["dy_missing"] as Dictionary
	var att_obs: Dictionary = st["att_obs"] as Dictionary
	assert_true(dy_miss.has(pid_dy), "pid_dy initially pinned in dy_missing")
	# Simulate caller pinning pid_att into att_obs on the same Dict ref.
	att_obs[pid_att] = rec_att
	assert_true(att_obs.has(pid_att), "pid_att pinned in att_obs")

	# No mutation yet -> neither unpinned.
	var res1: Dictionary = _PruningFast.sync_dead_index_pinned(
		db, dead_idx_by_db, event_idx_by_db, dead_uncompacted, 10, 2, 5, "", ledger_st, {}
	)
	var due1: Array = res1["due"] as Array
	assert_false(due1.has(pid_dy), "unchanged pid_dy stays pinned")
	assert_false(due1.has(pid_att), "unchanged pid_att stays pinned")

	# Mutate both in place on the exact same Dict refs.
	rec_dy["death_year"] = 5
	rec_att["attitude"] = 0
	assert_true(is_same(db.peek_record("people", pid_dy), rec_dy), "pid_dy Dict ref unchanged")
	assert_true(is_same(db.peek_record("people", pid_att), rec_att), "pid_att Dict ref unchanged")

	var res2: Dictionary = _PruningFast.sync_dead_index_pinned(
		db, dead_idx_by_db, event_idx_by_db, dead_uncompacted, 10, 2, 5, "", ledger_st, {}
	)
	var due2: Array = res2["due"] as Array
	assert_false(dy_miss.has(pid_dy), "in-place death_year edit unpins pid_dy from dy_missing")
	assert_true(due2.has(pid_dy), "in-place death_year edit queues pid_dy in due")
	assert_false(att_obs.has(pid_att), "in-place attitude=0 edit unpins pid_att from att_obs")
	assert_true(due2.has(pid_att), "in-place attitude=0 edit queues pid_att in due")

	# Also verify died_year unpins dy_missing and observer_watched keeps att_obs pinned.
	var pid_dy2: String = db.add("people", {
		"name": "MissingDiedYear",
		"alive": false,
		"compacted": false,
		"is_player": false,
		"attitude": 0,
	})
	var rec_dy2: Dictionary = db.peek_record("people", pid_dy2)
	dead_uncompacted[pid_dy2] = true
	var res3: Dictionary = _PruningFast.sync_dead_index_pinned(
		db, dead_idx_by_db, event_idx_by_db, dead_uncompacted, 10, 2, 5, "", ledger_st, {}
	)
	assert_true(dy_miss.has(pid_dy2), "pid_dy2 pinned in dy_missing")
	rec_dy2["died_year"] = 6
	att_obs[pid_att] = rec_att
	rec_att["observer_watched"] = true
	var res4: Dictionary = _PruningFast.sync_dead_index_pinned(
		db, dead_idx_by_db, event_idx_by_db, dead_uncompacted, 10, 2, 5, "", ledger_st, {}
	)
	var due4: Array = res4["due"] as Array
	assert_false(dy_miss.has(pid_dy2), "in-place died_year edit unpins pid_dy2")
	assert_true(due4.has(pid_dy2), "in-place died_year edit queues pid_dy2")
	assert_true(att_obs.has(pid_att), "observer_watched keeps att_obs pinned even when attitude == 0")
	assert_false(due4.has(pid_att), "observer_watched prevents unpinning pid_att")

	# Verify lost_perm_exempt_map prunes removed item IDs.
	var kept_iid: String = db.add("items", {"kind": "pill", "name": "Kept"})
	var gone_iid: String = db.add("items", {"kind": "pill", "name": "Gone"})
	var ex_map: Dictionary = _PruningFast.lost_perm_exempt_map(db)
	ex_map[kept_iid] = db.peek_record("items", kept_iid)
	ex_map[gone_iid] = db.peek_record("items", gone_iid)
	db.remove("items", gone_iid)
	var ex_map_after: Dictionary = _PruningFast.lost_perm_exempt_map(db)
	assert_true(ex_map_after.has(kept_iid), "existing item stays in lost_perm_exempt_map")
	assert_false(ex_map_after.has(gone_iid), "removed item erased from lost_perm_exempt_map")

	WorldDB.evict_all_caches(db.get_instance_id())
