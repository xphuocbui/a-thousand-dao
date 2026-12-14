extends DaoTestSuite
## Unit tests for QuestGenerator's incremental per-WorldDB source-fact event index:
## verifies 100% deterministic equivalence against a naive full-table `_db.all("events")` scan
## across board/person/sect offers, hidden/secret/spent/cooldown filters, incremental appends,
## `WorldDB.prune_events`, custom/out-of-order IDs, cache eviction, and fast late-life scaling
## with 20,000+ historical events.

const _QuestGenerator := preload("res://src/gameplay/quests/quest_generator.gd")
const _QuestValidator := preload("res://src/gameplay/quests/quest_validator.gd")
const _QuestBoard := preload("res://src/gameplay/quests/quest_board.gd")


func _make_fixture() -> Dictionary:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var pl1: String = db.add("places", {
		"name": "Thanh Vân Thành", "kind": "city", "type": "thanh", "region_id": "r1",
		"bounties": true, "density": 1.0, "links": []
	})
	var pl2: String = db.add("places", {
		"name": "Hàn Phong Cốc", "kind": "gorge", "type": "coc", "region_id": "r1",
		"bounties": false, "density": 1.2, "links": []
	})
	var pl3: String = db.add("places", {
		"name": "Bạch Thạch Trấn", "kind": "town", "type": "tran", "region_id": "r1",
		"bounties": true, "density": 0.9, "links": []
	})
	db.get_record("places", pl1)["links"] = [{"to": pl2, "seasons": 1.0}, {"to": pl3, "seasons": 1.0}]
	db.get_record("places", pl2)["links"] = [{"to": pl1, "seasons": 1.0}]
	db.get_record("places", pl3)["links"] = [{"to": pl1, "seasons": 1.0}]

	var player := TestFixtures.character({"hoa": 60.0}, 50, 0, 0)
	player.name = "Lâm Thanh"
	player.is_player = true
	player.location_id = pl1
	var pid: String = db.add("people", player.to_dict())
	player.id = pid

	var sect_id: String = db.add("sects", {
		"name": "Thanh Vân Tông", "status": "active", "hq_place_id": pl1,
		"leader_id": "", "members": [], "treasury": 50000
	})
	db.get_record("places", pl1)["holder"] = sect_id

	var head_id: String = _add_npc(db, "Vân Tông Chủ", pl1, sect_id, "tong_chu", 2, 0)
	db.get_record("sects", sect_id)["leader_id"] = head_id
	var master_id: String = _add_npc(db, "Trần Trưởng Lão", pl1, sect_id, "truong_lao", 1, 0)
	var offerer_id: String = _add_npc(db, "Lý Chấp Sự", pl1, sect_id, "noi_mon", 0, 0, master_id)
	var disciple_id: String = _add_npc(db, "Tiểu Minh", pl1, sect_id, "ngoai_mon", 0, 0, offerer_id)
	db.get_record("sects", sect_id)["members"] = [head_id, master_id, offerer_id, disciple_id]

	var outsider_id: String = _add_npc(db, "Tán Tu Giáp", pl2, "", "", 0, 0)
	var sheet := StatSheet.build(player, gd, db, TestFixtures.tree())
	return {
		"gd": gd, "db": db, "player": player, "sheet": sheet,
		"pl1": pl1, "pl2": pl2, "pl3": pl3,
		"sect_id": sect_id, "head_id": head_id, "master_id": master_id,
		"offerer_id": offerer_id, "disciple_id": disciple_id, "outsider_id": outsider_id,
	}


func _add_npc(
	db: WorldDB,
	npc_name: String,
	place_id: String,
	sect_id: String,
	sect_rank: String,
	realm_idx: int,
	attitude: int,
	master_id: String = ""
) -> String:
	var c := TestFixtures.character({"moc": 50.0}, 50, realm_idx, 0)
	c.name = npc_name
	c.location_id = place_id
	c.sect_id = sect_id
	c.sect_rank = sect_rank
	c.attitude = attitude
	c.master_id = master_id
	c.alive = true
	var d: Dictionary = c.to_dict()
	d["npc_traits"] = {"calling": "wanderer"}
	return db.add("people", d)


## Reference implementation matching the pre-optimization `_db.all("events")` linear scan.
func _naive_choose_source_fact(
	db: WorldDB,
	offer_kind: String,
	offerer_root_id: String,
	offerer_id: String,
	place_id: String,
	season_idx: int,
	rng: RandomNumberGenerator,
	opts: Dictionary = {}
) -> Dictionary:
	var spent: Dictionary = Dictionary(opts.get("spent_facts", {}))
	var cooldowns: Dictionary = Dictionary(opts.get("fact_cooldowns", {}))
	var candidates: Array = []
	for raw_e in db.all("events"):
		if not (raw_e is Dictionary):
			continue
		var e: Dictionary = raw_e as Dictionary
		if str(e.get("type", "")) == "hidden" or bool(Dictionary(e.get("data", {})).get("secret", false)):
			continue
		var fid: String = str(e.get("id", ""))
		if fid != "" and (spent.has(fid) or season_idx < int(cooldowns.get(fid, -999999))):
			continue
		if offer_kind == "board":
			if Array(e.get("places", [])).has(place_id):
				candidates.append(e)
		else:
			if _QuestValidator.offerer_has_stake_in_fact(db, offerer_root_id, offerer_id, e):
				candidates.append(e)
	if candidates.is_empty():
		return {}
	candidates.sort_custom(func(a, b): return str(a.get("id", "")) < str(b.get("id", "")))
	return candidates[rng.randi_range(0, candidates.size() - 1)] as Dictionary


func _assert_fact_selection_matches_naive(
	gen: RefCounted,
	db: WorldDB,
	offer_kind: String,
	offerer_root_id: String,
	offerer_id: String,
	offerer_sect_id: String,
	place_id: String,
	season_idx: int,
	opts: Dictionary,
	label: String
) -> void:
	for seed_v in [101, 202, 303, 404, 505, 606, 707, 808]:
		var rng_opt: RandomNumberGenerator = _QuestGenerator.offer_rng(seed_v, "p1", season_idx, seed_v % 5)
		var rng_ref: RandomNumberGenerator = _QuestGenerator.offer_rng(seed_v, "p1", season_idx, seed_v % 5)
		var got: Dictionary = gen._choose_source_fact(
			offer_kind, offerer_root_id, offerer_id, offerer_sect_id, place_id, season_idx, rng_opt, opts
		)
		var exp: Dictionary = _naive_choose_source_fact(
			db, offer_kind, offerer_root_id, offerer_id, place_id, season_idx, rng_ref, opts
		)
		assert_eq(
			str(got.get("id", "")),
			str(exp.get("id", "")),
			"%s (kind=%s seed=%d) must pick identical event id as linear scan" % [label, offer_kind, seed_v]
		)


func test_indexed_source_fact_matches_linear_scan_across_all_edge_cases() -> void:
	var w: Dictionary = _make_fixture()
	var db: WorldDB = w.db
	var gen := _QuestGenerator.new(w.gd, db)

	# 1. Mixed initial events: board place (with duplicate place id), direct person, ties (master/disciple/head),
	#    sect array, data stake keys, hidden, secret, and unrelated events.
	var e_board_1: String = db.log_event(100, 0, "trade", "Thương đội gặp nạn", [w.outsider_id], [w.pl1, w.pl1], [])
	var e_board_2: String = db.log_event(100, 1, "shortage", "Thiếu linh dược", [], [w.pl1, w.pl3], [])
	var e_hidden: String = db.log_event(100, 1, "hidden", "Ẩn sự", [w.offerer_id], [w.pl1], [])
	var e_secret: String = db.log_event(100, 1, "trade", "Mật sự", [w.offerer_id], [w.pl1], [], {"secret": true})
	var e_master: String = db.log_event(100, 2, "duel", "Sư phụ giao đấu", [w.master_id], [w.pl2], [])
	var e_disciple: String = db.log_event(100, 2, "debt", "Đệ tử mắc nợ", [w.disciple_id], [w.pl2], [])
	var e_head: String = db.log_event(100, 2, "war", "Tông chủ khai chiến", [w.head_id], [w.pl2], [])
	var e_sect_field: String = db.add("events", {
		"year": 100, "season": 3, "type": "war", "text": "Tông môn tranh chấp",
		"people": [], "places": [w.pl2], "sects": [w.sect_id], "items": [], "data": {}
	})
	var e_data_key: String = db.log_event(
		100, 3, "grudge", "Kẻ thù gây sự", [w.outsider_id], [w.pl2], [], {"victim_id": w.offerer_id}
	)
	var e_unrelated: String = db.log_event(100, 3, "trade", "Chuyện nơi xa", [w.outsider_id], [w.pl2], [])

	# Ensure lexicographic sort differs from insertion order (e10 < e2).
	for i in range(6):
		db.log_event(101, i % 4, "trade", "Lặt vặt %d" % i, [w.offerer_id], [w.pl1], [])

	var opts_none: Dictionary = {}
	_assert_fact_selection_matches_naive(gen, db, "board", w.head_id, "", w.sect_id, w.pl1, 20, opts_none, "initial")
	_assert_fact_selection_matches_naive(gen, db, "person", w.offerer_id, w.offerer_id, w.sect_id, w.pl1, 20, opts_none, "initial")
	_assert_fact_selection_matches_naive(gen, db, "sect", w.head_id, w.sect_id, w.sect_id, w.pl1, 20, opts_none, "initial")

	# Verify hidden/secret/unrelated never leak in.
	var opts_filter := {
		"spent_facts": {e_board_1: true, e_master: true},
		"fact_cooldowns": {e_board_2: 25, e_disciple: 25, e_head: 10},
	}
	_assert_fact_selection_matches_naive(gen, db, "board", w.head_id, "", w.sect_id, w.pl1, 20, opts_filter, "spent+cooldown")
	_assert_fact_selection_matches_naive(gen, db, "person", w.offerer_id, w.offerer_id, w.sect_id, w.pl1, 20, opts_filter, "spent+cooldown")

	# 2. Incremental canonical append (exercises fast delta_next path without full rebuild).
	var e_new_1: String = db.log_event(102, 0, "shortage", "Mỏ cạn", [w.offerer_id], [w.pl1], [])
	var e_new_2: String = db.log_event(102, 1, "trade", "Linh thuyền tới", [], [w.pl1], [])
	_assert_fact_selection_matches_naive(gen, db, "board", w.head_id, "", w.sect_id, w.pl1, 25, opts_none, "after_incremental_append")
	_assert_fact_selection_matches_naive(gen, db, "person", w.offerer_id, w.offerer_id, w.sect_id, w.pl1, 25, opts_none, "after_incremental_append")

	# 3. Pruning old events (exercises tombstone compaction path without full rebuild).
	var pruned: int = db.prune_events([e_board_1, e_master, e_sect_field, e_data_key, e_hidden, e_secret, e_unrelated])
	assert_eq(pruned, 7, "prune_events should delete all 7 target events")
	_assert_fact_selection_matches_naive(gen, db, "board", w.head_id, "", w.sect_id, w.pl1, 26, opts_none, "after_prune")
	_assert_fact_selection_matches_naive(gen, db, "person", w.offerer_id, w.offerer_id, w.sect_id, w.pl1, 26, opts_none, "after_prune")

	# 4. Simultaneous prune + canonical append in one step.
	db.prune_events([e_new_1])
	db.log_event(103, 0, "duel", "Tỷ thí mới", [w.disciple_id], [w.pl1], [])
	_assert_fact_selection_matches_naive(gen, db, "board", w.head_id, "", w.sect_id, w.pl1, 27, opts_none, "after_prune_and_append")
	_assert_fact_selection_matches_naive(gen, db, "person", w.offerer_id, w.offerer_id, w.sect_id, w.pl1, 27, opts_none, "after_prune_and_append")

	# 5. Custom non-canonical event ID + out-of-order canonical ID (exercises safe fallback rebuild).
	db.add("events", {
		"id": "custom_fact_alpha", "year": 104, "season": 0, "type": "trade", "text": "Sự kiện tuỳ biến",
		"people": [w.offerer_id], "places": [w.pl1], "items": [], "data": {}
	})
	db.add("events", {
		"id": "e1000", "year": 104, "season": 1, "type": "shortage", "text": "Sự kiện nhảy số",
		"people": [w.offerer_id], "places": [w.pl1], "items": [], "data": {}
	})
	db.add("events", {
		"id": "e500", "year": 104, "season": 1, "type": "trade", "text": "Sự kiện ngược thứ tự",
		"people": [w.offerer_id], "places": [w.pl1], "items": [], "data": {}
	})
	_assert_fact_selection_matches_naive(gen, db, "board", w.head_id, "", w.sect_id, w.pl1, 28, opts_none, "custom_and_ooo_ids")
	_assert_fact_selection_matches_naive(gen, db, "person", w.offerer_id, w.offerer_id, w.sect_id, w.pl1, 28, opts_none, "custom_and_ooo_ids")

	# 6. Cache eviction via WorldDB.evict_all_caches cleanly rebuilds on next use.
	var db_id: int = db.get_instance_id()
	WorldDB.evict_all_caches(db_id)
	assert_bool(_QuestGenerator._ev_cache_by_db.has(db_id)).is_false()
	_assert_fact_selection_matches_naive(gen, db, "board", w.head_id, "", w.sect_id, w.pl1, 29, opts_none, "after_evict")
	assert_bool(_QuestGenerator._ev_cache_by_db.has(db_id)).is_true()
	_QuestGenerator.evict_db_cache(db_id)
	assert_bool(_QuestGenerator._ev_cache_by_db.has(db_id)).is_false()

	# Suppress unused variable warnings for ids kept for readability.
	assert_str(e_new_2).is_not_empty()


func test_large_event_history_20k_stays_fast_and_deterministic() -> void:
	var w: Dictionary = _make_fixture()
	var db: WorldDB = w.db
	var gen := _QuestGenerator.new(w.gd, db)
	var board := _QuestBoard.new(w.gd, db)

	# Populate 20,000 historical background events (simulating a multi-century late-life world)
	# plus 15 local events at pl1.
	for i in range(20000):
		db.log_event(100 + int(i / 40), i % 4, "breakthrough", "Tu sĩ đột phá #%d" % i, [w.outsider_id], [w.pl2], [])
	for j in range(15):
		db.log_event(600 + j, j % 4, "trade", "Thị trấn cần hàng #%d" % j, [w.offerer_id], [w.pl1], [])

	assert_int(db.count("events")).is_equal(20015)

	# Warm the index once.
	var warm_q: Array = board.refresh_place(w.pl1, w.player, w.sheet, 101, 2400)
	assert_int(warm_q.size()).is_greater(0)

	# Measure 40 seasonal board refreshes with incremental event growth (10 bg + 1 local event per season).
	var t0: int = Time.get_ticks_usec()
	for s_off in range(1, 41):
		for bg in range(10):
			db.log_event(620 + s_off, s_off % 4, "breakthrough", "Đột phá mới %d_%d" % [s_off, bg], [w.outsider_id], [w.pl2], [])
		db.log_event(620 + s_off, s_off % 4, "trade", "Nhu cầu mới %d" % s_off, [w.offerer_id], [w.pl1], [])
		var qs: Array = board.refresh_place(w.pl1, w.player, w.sheet, 101, 2400 + s_off)
		assert_int(qs.size()).is_greater(0)
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0

	# Verify exact equivalence against naive linear scan after all 20,455 events.
	_assert_fact_selection_matches_naive(gen, db, "board", w.head_id, "", w.sect_id, w.pl1, 2441, {}, "after_20k")
	_assert_fact_selection_matches_naive(gen, db, "person", w.offerer_id, w.offerer_id, w.sect_id, w.pl1, 2441, {}, "after_20k")

	# 40 seasonal board refreshes over 20k+ events should stay well under 2,500 ms total
	# (previously O(N_events) linear scans took ~100+ ms per single refresh).
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_float(elapsed_ms).is_less(2500.0)
	_QuestGenerator.evict_db_cache(db.get_instance_id())
