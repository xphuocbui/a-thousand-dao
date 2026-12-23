extends DaoTestSuite
## Unit suite for Story 1.3 — Observer Clock, Ratings Stride/Mirror Fast Path,
## Watchlist/Memorial Caps, Canonical 13-Key Auto-Pause Coalescing, Run-Until Cap & Recap
## (ADR-0017 Decisions 3–4, AC-OG-06, AC-OG-07, AC-OG-08, AC-OG-25).

const _TurnController := preload("res://src/ui/turn/turn_controller.gd")
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")


func _make_detached_observer_session(gd_override: GameData = null) -> GameSession:
	var gd: GameData = gd_override if gd_override != null else game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.ratings_background = false
	s.db = WorldDB.new()
	s.player = null
	s.year = 1205
	s.season = 1
	s.playthrough_status = GameSession.STATUS_OBSERVER
	var obs := {
		"id": GameSession.OBSERVER_STATE_RECORD_ID,
		"session_mode": GameSession.MODE_OBSERVER_READONLY,
		"detached_origin": "start",
		"sandbox_latched": false,
		"rating_cursor": {
			"observer_rating_anchor": s.season_index(),
			"planned_season": -1,
			"pending_season": -1,
			"applied_season": -1,
		},
		"watchlist_npcs": [],
		"watchlist_sects": [],
		"watchlist_arcs": [],
		"memorials": [],
		"spotlight_npcs": [],
		"replay_descriptors": [],
		"pinned_replays": [],
		"intervention_log": [],
		"intervention_count": 0,
		"divine_checkpoints": [],
	}
	s.db.put("world", obs)
	return s


static func _put_person(db: WorldDB, pid: String, pname: String, extra: Dictionary = {}) -> Dictionary:
	var rec := {
		"id": pid,
		"name": pname,
		"alive": true,
		"is_player": false,
		"is_beast": false,
		"realm_index": 2,
		"stage": 1,
		"age": 80.0,
		"born_year": 1125,
		"sect_id": "",
		"sect_rank": "",
		"location_id": "l_hub",
		"home_id": "l_hub",
		"attitude": 0,
	}
	rec.merge(extra, true)
	db.put("people", rec)
	return rec


static func _make_mirror_auction_fixture(gd: GameData, fire_season: int) -> Dictionary:
	var db := WorldDB.new()
	db.put("regions", {"id": "r1", "name": "Bắc Châu", "places": ["l_gs"], "price_index": {}})
	db.put("places", {
		"id": "l_gs",
		"name": "Bắc Thành",
		"kind": "great_seat",
		"market": true,
		"region_id": "r1",
		"holder": "s_hold",
		"sect_id": "s_hold",
		"density": 2.0,
		"tile": [10, 10],
	})
	db.put("sects", {
		"id": "s_hold",
		"name": "Bắc Thần Tông",
		"kind": "great",
		"status": "active",
		"state": "steady",
		"treasury": 200000.0,
		"cash_costs": 1000.0,
		"hq_place_id": "l_gs",
		"dials": {"openness": 3, "tax": 2},
		"levels": {"holdings": 2, "trade": 2, "military": 2},
		"members": ["p_bid1", "p_bid2"],
		"regions": ["r1"],
	})
	db.put(WorldEconomy.TABLE, {
		"id": WorldEconomy.market_id("s_hold"),
		"sect_id": "s_hold",
		"hub_place_id": "l_gs",
		"primary_market_place_id": "l_gs",
		"regions": {"r1": {"acc": 1.0}},
		"classes": {},
		"crafted": {},
		"pool_start_of_season": 100000.0,
		"turnover_player": 0.0,
		"player": {},
	})
	db.put(MoneyLedger.TABLE, {"id": "pool:s_hold", "balance": 100000.0})
	db.put(MoneyLedger.TABLE, {"id": "stash:s_hold", "balance": 5000.0})
	db.put(MoneyLedger.TABLE, {"id": "m_stipends", "by_sect": {}})

	var items := ItemFactory.new(gd)
	for pair in [["p_bid1", 30000.0], ["p_bid2", 28000.0]]:
		var pid: String = str(pair[0])
		var purse: float = float(pair[1])
		var c := TestFixtures.character({"kim": 85}, 65, 2, 1)
		c.id = pid
		c.name = "Kiếm Khách " + pid
		c.is_player = false
		c.archetype = "kiem_tu"
		c.location_id = "l_gs"
		c.sect_id = "s_hold"
		c.sect_rank = "truong_lao"
		c.linh_thach = int(purse)
		var cp_rng := RandomNumberGenerator.new()
		cp_rng.seed = RngUtils.stable_hash("obs_mir_cp:" + pid)
		var main_m: Dictionary = items.cong_phap(cp_rng, 2, ["kim"], "", {"kind": "main"})
		CongPhap.learn(c, main_m)
		c.main_tech = str(main_m.tech_id)
		var prec: Dictionary = c.to_dict()
		prec["linh_thach"] = purse
		prec["npc_traits"] = {"gained": [], "innate": ["collector"]}
		prec["pill_uses"] = {}
		db.put("people", prec)

	var lot_item_id: String = db.add("items", {
		"kind": "artifact",
		"name": "Kim Cương Phi Kiếm",
		"base": "phi_kiem",
		"tier": 2,
		"grade": 4,
		"element": "kim",
		"unique": true,
		"named": "",
		"attack": 115.0,
		"defense": 25.0,
		"affixes": [{"stat": "artifact_attack_pct", "value": 18.0}],
		"qty": 1,
		"owner_id": "s_hold",
	})
	var auc_id: String = "auc_obs_t2"
	db.put(_MarketAuctions.TABLE, {
		"id": auc_id,
		"place_id": "l_gs",
		"region_id": "r1",
		"holder_sect_id": "s_hold",
		"market_sect_id": "s_hold",
		"is_great_seat": true,
		"status": "announced",
		"announced_season": fire_season - 4,
		"fire_season": fire_season,
		"lots": [
			{
				"lot_id": "lot_1",
				"item_id": lot_item_id,
				"consignor_id": "",
				"reserve": 5000.0,
				"appraised": 6960.0,
				"status": "pending",
			}
		],
		"eval_cache": {},
	})
	return {"db": db, "auc_id": auc_id, "item_id": lot_item_id}


func test_formula_a_wait_bounds_and_observer_config() -> void:
	var gd: GameData = game_data()
	var obs_cfg: Dictionary = gd.observer_mode()
	var clk: Dictionary = obs_cfg.get("clock", {}) as Dictionary
	var base_ms: Dictionary = clk.get("base_interval_ms", {}) as Dictionary
	assert_eq(int(base_ms.get("1x", -1)), 1200, "1x base_interval_ms == 1200")
	assert_eq(int(base_ms.get("4x", -1)), 300, "4x base_interval_ms == 300")
	assert_eq(int(base_ms.get("10x", -1)), 0, "10x base_interval_ms == 0")
	assert_eq(int(clk.get("min_ui_frame_gap_ms", -1)), 16, "min_ui_frame_gap_ms == 16")

	var rat: Dictionary = obs_cfg.get("ratings", {}) as Dictionary
	assert_eq(int(rat.get("observer_rating_stride", -1)), 4, "observer_rating_stride == 4")
	assert_eq(int(rat.get("observer_season_fight_budget", -1)), 2400, "observer_season_fight_budget == 2400")
	assert_eq(int(rat.get("budget_min", -1)), 2000, "budget_min == 2000")
	assert_eq(int(rat.get("budget_safe_10x_max", -1)), 8000, "budget_safe_10x_max == 8000")
	assert_eq(int(rat.get("budget_max", -1)), 20000, "budget_max == 20000")

	var tc := _TurnController.new(null, TestFixtures.shared_loc("en"))
	tc.configure_observer(obs_cfg)

	# 1x: max(16, 1200 - elapsed)
	assert_eq(tc.compute_observer_wait_ms("1x", 0), 1200, "1x elapsed=0 -> 1200 ms")
	assert_eq(tc.compute_observer_wait_ms("1x", 250), 950, "1x elapsed=250 -> 950 ms")
	assert_eq(tc.compute_observer_wait_ms("1x", 1190), 16, "1x elapsed=1190 clamps to min_ui_frame_gap_ms=16")
	assert_eq(tc.compute_observer_wait_ms("1x", 2500), 16, "1x elapsed=2500 clamps to 16 ms")
	assert_eq(tc.compute_observer_wait_ms("1x", -50), 1200, "negative elapsed treated as 0")

	# 4x: max(16, 300 - elapsed)
	assert_eq(tc.compute_observer_wait_ms("4x", 0), 300, "4x elapsed=0 -> 300 ms")
	assert_eq(tc.compute_observer_wait_ms("4x", 120), 180, "4x elapsed=120 -> 180 ms")
	assert_eq(tc.compute_observer_wait_ms("4x", 290), 16, "4x elapsed=290 clamps to 16 ms")
	assert_eq(tc.compute_observer_wait_ms("4x", 600), 16, "4x elapsed=600 clamps to 16 ms")

	# 10x: max(16, 0 - elapsed) == 16 always
	assert_eq(tc.compute_observer_wait_ms("10x", 0), 16, "10x elapsed=0 -> 16 ms")
	assert_eq(tc.compute_observer_wait_ms("10x", 8), 16, "10x elapsed=8 -> 16 ms")
	assert_eq(tc.compute_observer_wait_ms("10x", 250), 16, "10x elapsed=250 -> 16 ms")

	# Static pure helper parity
	assert_eq(_TurnController.formula_a_wait_ms("4x", 100), 200, "static formula_a_wait_ms parity")
	assert_eq(_TurnController.formula_a_wait_ms("10x", 0), 16, "static formula_a_wait_ms 10x floor")


func test_rating_stride_budget_mirror_only_threads_and_prev_guard() -> void:
	var gd: GameData = TestFixtures.small_game_data(true, 120, 60)
	var expected_obs_threads: int = maxi(1, OS.get_processor_count() - 2)
	var season_key: int = 4802
	var fx: Dictionary = _make_mirror_auction_fixture(gd, season_key + 2)
	var db: WorldDB = fx["db"] as WorldDB
	var auc_id: String = str(fx["auc_id"])

	var svc := RatingService.new(gd, db)
	svc.worldgen(777, null, null, "")

	# 1. Mortal play plan_season leaves SeasonBatch.batch_threads == 0.
	var mortal_p := TestFixtures.character({"kim": 80}, 60, 1, 0)
	mortal_p.id = "p_mortal_probe"
	mortal_p.location_id = "l_gs"
	db.put("people", mortal_p.to_dict())
	var m_sheet := StatSheet.build_combat(mortal_p, gd, db, TestFixtures.tree())
	var mortal_batch: SeasonBatch = svc.plan_season(777, season_key, 1200, 2, mortal_p, m_sheet, 120, false)
	assert_eq(mortal_batch.batch_threads, 0, "mortal play leaves SeasonBatch.batch_threads == 0")

	# 2. Observer Mode plan_season caps batch_threads == maxi(1, OS.get_processor_count() - 2).
	var obs_batch: SeasonBatch = svc.plan_season(777, season_key, 1200, 2, null, null, 6000, true)
	assert_eq(obs_batch.batch_threads, expected_obs_threads, "observer plan_season sets batch_threads = max(1, cpus - 2)")
	assert_eq(obs_batch.budget, 6000, "observer plan_season respects observer_season_fight_budget = 6000")

	# 3. plan_mirror_only_batch() returns null when no T-2 auction exists for season_key + 2.
	var none_batch: SeasonBatch = svc.plan_mirror_only_batch(777, season_key + 1)
	assert_true(none_batch == null, "plan_mirror_only_batch returns null when no T-2 auction exists")

	# 4. Add a brand-new living NPC right before plan_mirror_only_batch() to prove refresh() & _kd_slice() are skipped.
	_put_person(db, "p_new_unrated", "Hàn Tân Nhân", {"location_id": "l_gs", "realm_index": 2})
	assert_false(db.has_record(RatingService.TABLE, "p_new_unrated"), "new NPC not in ratings before mirror-only plan")

	# Record distinct prev / prev_realm deltas on an existing rated fighter to verify snapshot_prev() guard.
	var rated_id: String = "p_bid1"
	var rrec: Dictionary = db.get_record(RatingService.TABLE, rated_id)
	assert_false(rrec.is_empty(), "p_bid1 exists in ratings table")
	rrec["base"] = 1450.0
	rrec["offset"] = 25.0
	rrec["realm"] = 2
	rrec["prev"] = 1234.5
	rrec["prev_realm"] = 1
	db.put(RatingService.TABLE, rrec)
	var ver_before_mirror: int = svc.table_version

	var mir_batch: SeasonBatch = svc.plan_mirror_only_batch(777, season_key)
	assert_true(mir_batch != null, "plan_mirror_only_batch returns batch when T-2 auction exists")
	assert_eq(mir_batch.budget, 0, "mirror-only batch budget == 0")
	assert_eq(mir_batch.panel_budget, 0, "mirror-only batch panel_budget == 0")
	assert_true(mir_batch.panels.is_empty(), "mirror-only batch skips panels")
	assert_true(mir_batch.pairs.is_empty(), "mirror-only batch skips pairs (_kd_slice)")
	assert_false(mir_batch.mirrors.is_empty(), "mirror-only batch plans T-2 auction mirrors")
	assert_eq(
		mir_batch.batch_threads,
		expected_obs_threads,
		"plan_mirror_only_batch sets batch_threads = max(1, cpus - 2)"
	)
	assert_false(
		db.has_record(RatingService.TABLE, "p_new_unrated"),
		"plan_mirror_only_batch strictly skips refresh() (new NPC still absent from ratings)"
	)

	# Run & apply mirror-only batch: eval_cache populates while prev / prev_realm deltas stay intact!
	mir_batch.run(false)
	svc.apply_batch(mir_batch)

	var auc_after: Dictionary = db.get_record(_MarketAuctions.TABLE, auc_id)
	var eval_cache: Dictionary = auc_after.get("eval_cache", {}) as Dictionary
	assert_false(eval_cache.is_empty(), "mirror-only batch apply_batch populates auction eval_cache")

	var rrec_after: Dictionary = db.get_record(RatingService.TABLE, rated_id)
	assert_near(float(rrec_after.get("prev", 0.0)), 1234.5, 0.001, "apply_batch snapshot_prev guard preserves prev on mirror-only batch")
	assert_eq(int(rrec_after.get("prev_realm", -1)), 1, "apply_batch snapshot_prev guard preserves prev_realm on mirror-only batch")
	assert_eq(svc.table_version, ver_before_mirror, "mirror-only apply_batch does not bump table_version")

	# 5. Non-empty panels/pairs batch DOES invoke snapshot_prev() and bump table_version.
	var full_batch: SeasonBatch = svc.plan_season(777, season_key + 4, 1201, 2, null, null, 60, true)
	assert_true(
		not full_batch.panels.is_empty() or not full_batch.pairs.is_empty(),
		"full stride batch plans panels or pairs"
	)
	assert_true(
		db.has_record(RatingService.TABLE, "p_new_unrated"),
		"full plan_season calls refresh() and registers new NPC"
	)
	full_batch.run(false)
	svc.apply_batch(full_batch)
	var rrec_full: Dictionary = db.get_record(RatingService.TABLE, rated_id)
	assert_true(
		absf(float(rrec_full.get("prev", 0.0)) - 1234.5) > 1.0,
		"non-empty full batch executes snapshot_prev() and updates prev"
	)
	assert_eq(int(rrec_full.get("prev_realm", -1)), 2, "non-empty full batch updates prev_realm")
	assert_true(svc.table_version > ver_before_mirror, "full batch bumps table_version")

	# 6. stride <= 0 is safely clamped to 1 inside GameSession._start_ratings().
	var gd_bad_stride: GameData = TestFixtures.mutable_game_data(
		{"observer_mode": {"ratings": {"observer_rating_stride": 0, "observer_season_fight_budget": 120, "budget_min": 60}}},
		gd
	)
	var s_stride := _make_detached_observer_session(gd_bad_stride)
	s_stride.db = db.duplicate_deep() if db.has_method(&"duplicate_deep") else db
	s_stride.ratings = RatingService.new(gd_bad_stride, s_stride.db)
	s_stride.ratings.worldgen(777, null, null, "")
	var obs_st: Dictionary = s_stride._ensure_observer_state()
	(obs_st["rating_cursor"] as Dictionary)["observer_rating_anchor"] = s_stride.season_index()
	s_stride.db.put("world", obs_st)
	s_stride._start_ratings()
	assert_true(s_stride._rating_batch != null, "stride <= 0 clamps to 1 without modulo-by-zero crash")
	s_stride._finish_ratings(false)


func test_watchlist_caps_32_8_16_and_memorials_64_fifo_eviction() -> void:
	var s: GameSession = _make_detached_observer_session()
	var db: WorldDB = s.db

	# Seed 70 NPCs, 10 Sects.
	for i in range(70):
		_put_person(db, "p_w_%d" % i, "Tu Sĩ %d" % i)
	for i in range(10):
		db.put("sects", {"id": "s_w_%d" % i, "name": "Tông Môn %d" % i, "status": "active"})

	# 1. Watchlist NPC cap = 32.
	for i in range(32):
		var res: Dictionary = s.observer_set_watch("npc", "p_w_%d" % i, true, 2)
		assert_ok(res, "watch NPC %d succeeds" % i)
		assert_true(bool(db.peek_record("people", "p_w_%d" % i).get("observer_watched", false)), "observer_watched set on NPC %d" % i)

	var over_npc: Dictionary = s.observer_set_watch("npc", "p_w_32", true, 2)
	assert_err(over_npc, "33rd watched NPC rejected at cap 32")
	assert_false(bool(db.peek_record("people", "p_w_32").get("observer_watched", false)), "rejected 33rd NPC not marked observer_watched")

	# Updating star level on an already-watched NPC succeeds without hitting cap.
	var upd_star: Dictionary = s.observer_set_watch("npc", "p_w_0", true, 1)
	assert_ok(upd_star, "updating star level of watched NPC succeeds at cap 32")
	assert_eq(Array(s.observer_state().get("watchlist_npcs", [])).size(), 32)

	# Unwatching clears observer_watched and frees a slot.
	assert_ok(s.observer_set_watch("npc", "p_w_0", false), "unwatch p_w_0")
	assert_false(bool(db.peek_record("people", "p_w_0").get("observer_watched", false)), "unwatch clears observer_watched")
	assert_ok(s.observer_set_watch("npc", "p_w_32", true, 2), "32nd slot now available for p_w_32")

	# 2. Watchlist Sect cap = 8.
	for i in range(8):
		assert_ok(s.observer_set_watch("sect", "s_w_%d" % i, true), "watch sect %d" % i)
	assert_err(s.observer_set_watch("sect", "s_w_8", true), "9th watched sect rejected at cap 8")
	assert_eq(Array(s.observer_state().get("watchlist_sects", [])).size(), 8)

	# 3. Watchlist Arc cap = 16.
	for i in range(16):
		assert_ok(s.observer_set_watch("arc", "arc_%d" % i, true), "watch arc %d" % i)
	assert_err(s.observer_set_watch("arc", "arc_16", true), "17th watched arc rejected at cap 16")
	assert_eq(Array(s.observer_state().get("watchlist_arcs", [])).size(), 16)

	# 4. Separate Memorials cap = 64 FIFO retaining observer_watched and releasing on eviction.
	# Migrate 64 NPCs (p_w_0..p_w_63) into memorials (note p_w_1..p_w_31 were in watchlist_npcs and get freed!).
	for i in range(64):
		var pid: String = "p_w_%d" % i
		var rec: Dictionary = db.get_record("people", pid)
		rec["alive"] = false
		rec["death_year"] = 1205
		rec["death_cause"] = "tribulation"
		db.put("people", rec)
		assert_ok(s.observer_set_watch("memorial", pid, true), "add memorial %d" % i)
		assert_true(bool(db.peek_record("people", pid).get("observer_watched", false)), "memorial %d retains observer_watched" % i)

	var st64: Dictionary = s.observer_state()
	assert_eq(Array(st64.get("memorials", [])).size(), 64, "memorials holds 64 entries")
	# All previously watched p_w_1..p_w_32 were in p_w_0..p_w_63 and migrated out of active 32 watchlist.
	assert_eq(Array(st64.get("watchlist_npcs", [])).size(), 0, "migrated NPCs removed from active 32 watchlist")
	# Verify freed active watchlist immediately accepts a fresh living NPC without affecting memorials.
	assert_ok(s.observer_set_watch("npc", "p_w_65", true, 2), "freed active watchlist accepts fresh NPC")
	assert_eq(Array(s.observer_state().get("watchlist_npcs", [])).size(), 1)

	# 65th memorial evicts oldest (p_w_0) FIFO and clears p_w_0's observer_watched flag!
	var rec64: Dictionary = db.get_record("people", "p_w_64")
	rec64["alive"] = false
	rec64["death_year"] = 1206
	db.put("people", rec64)
	assert_ok(s.observer_set_watch("memorial", "p_w_64", true), "add 65th memorial triggers FIFO eviction")

	var st65: Dictionary = s.observer_state()
	var mems: Array = Array(st65.get("memorials", []))
	assert_eq(mems.size(), 64, "memorials capped strictly at 64")
	assert_eq(str((mems[0] as Dictionary).get("pid", "")), "p_w_1", "FIFO evicted oldest memorial p_w_0")
	assert_eq(str((mems[63] as Dictionary).get("pid", "")), "p_w_64", "newest memorial p_w_64 appended at tail")
	assert_false(
		bool(db.peek_record("people", "p_w_0").get("observer_watched", false)),
		"FIFO-64 eviction releases observer_watched on p_w_0"
	)
	assert_true(
		bool(db.peek_record("people", "p_w_1").get("observer_watched", false)),
		"non-evicted memorial p_w_1 retains observer_watched"
	)
	assert_true(
		bool(db.peek_record("people", "p_w_64").get("observer_watched", false)),
		"newest memorial p_w_64 retains observer_watched"
	)


func test_auto_pause_13_key_priority_coalescing_and_overflow() -> void:
	var s: GameSession = _make_detached_observer_session()
	var db: WorldDB = s.db

	_put_person(db, "p_dead_w", "Lý Tử Nạn", {"alive": false, "realm_index": 2})
	_put_person(db, "p_duel_w", "Trần Kiếm", {"alive": true, "realm_index": 2})
	_put_person(db, "p_bt_w", "Vương Đột Phá", {"alive": true, "realm_index": 2})
	_put_person(db, "p_bond_w", "Tô Đạo Lữ", {"alive": true, "realm_index": 2})
	_put_person(db, "p_ht", "Hóa Thần Tổ Sư", {"alive": true, "realm_index": 4})
	db.put("sects", {"id": "s_watch", "name": "Thanh Vân Tông", "status": "active"})

	assert_ok(s.observer_set_watch("npc", "p_dead_w", true, 2))
	assert_ok(s.observer_set_watch("npc", "p_duel_w", true, 2))
	assert_ok(s.observer_set_watch("npc", "p_bt_w", true, 2))
	assert_ok(s.observer_set_watch("npc", "p_bond_w", true, 2))
	assert_ok(s.observer_set_watch("sect", "s_watch", true))
	assert_ok(s.observer_set_watch("arc", "arc_watch", true))

	# Feed all 12 event-driven trigger keys in reverse priority order (+ duplicate id to test dedup) + Run-Until Row 13.
	var evs: Array = [
		{"id": "ev_12", "type": "era_dao_congress", "text": "Era Congress", "people": [], "data": {"era_index": 0}},
		{"id": "ev_11", "type": "artifact_forged", "text": "Relic Forged", "people": [], "data": {}},
		{"id": "ev_10", "type": "arc_stage_advance", "text": "Arc Stage 2", "people": [], "data": {"arc_id": "arc_watch"}},
		{"id": "ev_09", "type": "tie_formed", "text": "Dao Lu Bond", "people": ["p_bond_w"], "data": {"tie_kind": "dao_lu"}},
		{"id": "ev_08", "type": "tick_breakthrough", "text": "Watched Breakthrough", "people": ["p_bt_w"], "data": {"realm_index": 2}},
		{"id": "ev_07", "type": "arc_climax", "text": "Arc Climax", "people": [], "data": {"arc_id": "arc_watch"}},
		{"id": "ev_06", "type": "evergreen_beast_tide", "text": "Beast Tide", "people": [], "data": {}},
		{"id": "ev_05", "type": "sect_succession", "text": "Sect Succession", "people": [], "data": {"sect_id": "s_watch"}},
		{"id": "ev_04", "type": "sect_war", "text": "Sect War", "people": [], "data": {"attacker_id": "s_watch"}},
		{"id": "ev_03", "type": "tick_breakthrough", "text": "Hoa Than Ascension", "people": ["p_ht"], "data": {"realm_index": 4}},
		{"id": "ev_02", "type": "tick_duel", "text": "Watched Duel", "people": ["p_duel_w"], "data": {}},
		{"id": "ev_01", "type": "tick_death", "text": "Watched Death", "people": ["p_dead_w"], "data": {}},
		# Duplicate event_id should be deduplicated.
		{"id": "ev_01", "type": "tick_death", "text": "Watched Death Duplicate", "people": ["p_dead_w"], "data": {}},
	]
	var ap: Dictionary = s._collect_observer_auto_pause(
		evs,
		{"preset": "everything"},
		{"kind": "year_n", "target_year": 1205, "seasons_elapsed": 1},
		s.season_index()
	)
	assert_true(bool(ap.get("pause_triggered", false)), "auto-pause triggered")
	var banner: Dictionary = ap.get("pause_banner", {}) as Dictionary
	assert_eq(str(banner.get("kind", "")), "observer_auto_pause")
	assert_eq(int(banner.get("total_matches", 0)), 13, "all 13 canonical keys matched (duplicate deduplicated)")

	var rows: Array = Array(banner.get("rows", []))
	assert_eq(rows.size(), 8, "max_banner_rows == 8")
	var expected_top8_keys := [
		"watched_npc_death",
		"watched_npc_duel",
		"world_realm_ascension_hoa_than_plus",
		"watched_sect_war_or_treaty",
		"watched_sect_succession_or_rebellion",
		"world_catastrophe_or_cycle",
		"watched_npc_arc_climax",
		"watched_npc_realm_breakthrough",
	]
	for i in range(8):
		var r: Dictionary = rows[i] as Dictionary
		assert_eq(str(r.get("trigger_key", "")), expected_top8_keys[i], "banner row %d has priority %d key" % [i, i + 1])
		assert_eq(int(r.get("priority", -1)), i + 1, "banner row %d priority == %d" % [i, i + 1])

	assert_eq(int(banner.get("overflow_count", -1)), 5, "overflow_count == 5 (priorities 9..13)")
	var ov_ids: Array = Array(banner.get("overflow_ids", []))
	var ov_titles: Array = Array(banner.get("overflow_titles", []))
	assert_eq(ov_ids.size(), 5, "overflow_ids retains all 5 overflow event IDs")
	assert_eq(ov_titles.size(), 5, "overflow_titles retains all 5 overflow titles")
	assert_eq(str(ov_ids[0]), "ev_09", "first overflow item is priority 9 (ev_09)")
	assert_eq(str(ov_ids[3]), "ev_12", "fourth overflow item is priority 12 (ev_12)")
	assert_true(str(ov_ids[4]).begins_with("run_until:"), "fifth overflow item is priority 13 (run_until)")


func test_auto_pause_row1_deceased_actor_filter_and_liveness_sweep() -> void:
	# (a) Row 1 watched_npc_death deceased-actor filter on tick_duel_kill.
	var s: GameSession = _make_detached_observer_session()
	var db: WorldDB = s.db

	_put_person(db, "p_hero", "Lâm Kiếm Tiên", {"alive": true, "realm_index": 3})
	_put_person(db, "p_foe", "Hắc Đạo Tặc", {"alive": false, "realm_index": 2, "death_year": 1205})
	_put_person(db, "p_victim", "Tô Đệ Tử", {"alive": false, "realm_index": 2, "death_year": 1205})
	_put_person(db, "p_killer", "Ma Đầu", {"alive": true, "realm_index": 3})
	_put_person(db, "p_star1_dead", "Lưu Nhất Tinh", {"alive": false, "realm_index": 1, "death_year": 1205})

	assert_ok(s.observer_set_watch("npc", "p_hero", true, 2))
	assert_ok(s.observer_set_watch("npc", "p_victim", true, 2))
	assert_ok(s.observer_set_watch("npc", "p_star1_dead", true, 1))

	# Case 1: ★★ watched NPC WINS a fatal tick_duel_kill (refs.a == watched, refs.b == dead unwatched loser).
	# MUST NEVER fire Row 1 watched_npc_death; MUST match Row 2 watched_npc_duel only.
	var win_duel_ev := {
		"id": "ev_win_kill",
		"type": "tick_duel_kill",
		"text": "Lâm Kiếm Tiên chém chết Hắc Đạo Tặc.",
		"people": ["p_hero", "p_foe"],
		"data": {"refs": {"a": "p_hero", "b": "p_foe", "place": "l_hub"}},
	}
	var ap_win: Dictionary = s._collect_observer_auto_pause([win_duel_ev], {"preset": "story"}, {}, s.season_index())
	assert_true(bool(ap_win.get("pause_triggered", false)), "fatal duel won by watched NPC pauses via Row 2")
	var win_rows: Array = Array((ap_win.get("pause_banner", {}) as Dictionary).get("rows", []))
	# Note: p_victim (dead in watchlist_npcs) is also in watchlist so isolate by testing p_hero alone first!
	var hero_match_keys: Array = []
	for r_v in win_rows:
		var r: Dictionary = r_v as Dictionary
		if str(r.get("event_id", "")) == "ev_win_kill":
			hero_match_keys.append(str(r.get("trigger_key", "")))
	assert_eq(hero_match_keys, ["watched_npc_duel"], "★★ watched winner on tick_duel_kill matches Row 2 watched_npc_duel ONLY, never Row 1 watched_npc_death")

	# Verify ★ (star_level 1) dead NPC migrated to memorials WITHOUT emitting watched_npc_death pause.
	var star1_pause_found: bool = false
	for r_v in win_rows:
		var r: Dictionary = r_v as Dictionary
		if str(r.get("person_id", "")) == "p_star1_dead":
			star1_pause_found = true
	assert_false(star1_pause_found, "★ (star_level 1) watched NPC death does not trigger auto-pause")

	# Case 2: ★★ watched NPC LOSES a fatal tick_duel_kill (refs.b == watched, alive == false) -> fires Priority-1 watched_npc_death!
	var s2: GameSession = _make_detached_observer_session()
	_put_person(s2.db, "p_victim2", "Tô Đệ Tử", {"alive": false, "realm_index": 2, "death_year": 1205})
	_put_person(s2.db, "p_killer2", "Ma Đầu", {"alive": true, "realm_index": 3})
	assert_ok(s2.observer_set_watch("npc", "p_victim2", true, 2))
	var lose_duel_ev := {
		"id": "ev_lose_kill",
		"type": "tick_duel_kill",
		"text": "Ma Đầu giết Tô Đệ Tử.",
		"people": ["p_killer2", "p_victim2"],
		"data": {"refs": {"a": "p_killer2", "b": "p_victim2", "place": "l_hub"}},
	}
	var ap_lose: Dictionary = s2._collect_observer_auto_pause([lose_duel_ev], {"preset": "story"}, {}, s2.season_index())
	assert_true(bool(ap_lose.get("pause_triggered", false)), "watched NPC losing fatal duel triggers pause")
	var lose_rows: Array = Array((ap_lose.get("pause_banner", {}) as Dictionary).get("rows", []))
	assert_eq(lose_rows.size(), 1, "single deduplicated Priority-1 row (no double-emit from liveness sweep)")
	assert_eq(str((lose_rows[0] as Dictionary).get("trigger_key", "")), "watched_npc_death", "loser triggers Priority-1 watched_npc_death")
	assert_eq(int((lose_rows[0] as Dictionary).get("priority", -1)), 1)
	assert_eq(str((lose_rows[0] as Dictionary).get("person_id", "")), "p_victim2")

	# (b) Post-tick <= 32 watchlist_npcs liveness sweep inside real observer_step() after silent db.mark_dead(pid).
	var gd_small: GameData = TestFixtures.small_game_data(false)
	var pre_db: WorldDB = TestFixtures.cached_small_world(9101, false)
	var llm := LlmService.new(gd_small)
	llm.enabled = false
	var s_live := GameSession.new(gd_small, llm, TestFixtures.tree())
	track_session(s_live)
	s_live.ratings_background = false
	assert_ok(s_live.new_game_with_world(9101, {}, pre_db, "observer"), "start small observer world")

	# Pick a living non-player NPC and watch at ★★.
	var target_pid: String = ""
	for p_rec in s_live.db.all("people"):
		if p_rec is Dictionary and bool((p_rec as Dictionary).get("alive", false)) and not bool((p_rec as Dictionary).get("is_beast", false)):
			target_pid = str((p_rec as Dictionary).get("id", ""))
			if target_pid != "":
				break
	assert_true(target_pid != "", "found living NPC to watch for silent war death sweep")
	assert_ok(s_live.observer_set_watch("npc", target_pid, true, 2), "watch target_pid at ★★")

	# Simulate silent SectPolitics._war_losses() death (sect_politics.gd:2586-2589):
	# sets alive=false + db.mark_dead(pid) + death_cause/death_year with NO per-NPC event.
	var t_rec: Dictionary = s_live.db.get_record("people", target_pid)
	t_rec["alive"] = false
	t_rec["death_cause"] = "war_losses"
	t_rec["death_year"] = s_live.year
	s_live.db.put("people", t_rec)
	s_live.db.mark_dead(target_pid)
	assert_false(bool(s_live.db.peek_record("people", target_pid).get("alive", true)), "target_pid marked dead silently")

	var step_res: Dictionary = s_live.observer_step("step", {"preset": "quiet"}, {})
	assert_ok(step_res, "observer_step runs liveness sweep cleanly")
	var abs_after: int = int(step_res.get("abs_season", -1))
	assert_true(bool(step_res.get("pause_triggered", false)), "silent death liveness sweep triggers auto-pause")

	# Verify migration from watchlist_npcs -> memorials while retaining observer_watched == true.
	var wl_after: Array = Array((step_res.get("watchlist", {}) as Dictionary).get("npcs", []))
	var still_in_wl: bool = false
	for e in wl_after:
		if e is Dictionary and str((e as Dictionary).get("pid", "")) == target_pid:
			still_in_wl = true
	assert_false(still_in_wl, "dead NPC migrated OUT of active watchlist_npcs")

	var mem_after: Array = Array(step_res.get("memorials", []))
	var in_mem: bool = false
	for m in mem_after:
		if m is Dictionary and str((m as Dictionary).get("pid", "")) == target_pid:
			in_mem = true
	assert_true(in_mem, "dead NPC migrated INTO memorials")
	assert_true(
		bool(s_live.db.peek_record("people", target_pid).get("observer_watched", false)),
		"memorialized war casualty retains observer_watched == true for S11 protection"
	)

	var sweep_rows: Array = Array((step_res.get("pause_banner", {}) as Dictionary).get("rows", []))
	var expected_key: String = "war_death:%s:%d" % [target_pid, abs_after]
	var found_sweep: Dictionary = {}
	for r_v in sweep_rows:
		var r: Dictionary = r_v as Dictionary
		if str(r.get("event_id", "")) == expected_key:
			found_sweep = r
			break
	assert_false(found_sweep.is_empty(), "Priority-1 synthetic row keyed 'war_death:<pid>:<abs_season>' emitted")
	assert_eq(str(found_sweep.get("trigger_key", "")), "watched_npc_death")
	assert_eq(int(found_sweep.get("priority", -1)), 1)
	assert_eq(str(found_sweep.get("death_cause", "")), "war_losses")
	assert_true(bool(found_sweep.get("synthetic", false)), "sweep row marked synthetic == true")


func test_auto_pause_rows_3_and_8_canonical_realm_index_extractor() -> void:
	var s: GameSession = _make_detached_observer_session()
	var db: WorldDB = s.db
	var demo := preload("res://src/gameplay/world/world_ticker_demographics.gd").new(game_data(), db, null)

	_put_person(db, "p_unwatched_ht", "Cổ Tổ Hóa Thần", {"alive": true, "realm_index": 4})
	_put_person(db, "p_watched_tc", "Đệ Tử Trúc Cơ", {"alive": true, "realm_index": 1})
	_put_person(db, "p_watched_lk", "Đệ Tử Luyện Khí", {"alive": true, "realm_index": 0})
	_put_person(db, "p_scripted_ht", "Thiên Kiêu Hóa Thần", {"alive": true, "realm_index": 4})
	_put_person(db, "p_scripted_kd", "Thiên Kiêu Kết Đan", {"alive": true, "realm_index": 2})

	assert_ok(s.observer_set_watch("npc", "p_watched_tc", true, 2))
	assert_ok(s.observer_set_watch("npc", "p_watched_lk", true, 2))
	assert_ok(s.observer_set_watch("npc", "p_scripted_kd", true, 2))

	# 1. Real WorldTicker tick_breakthrough at realm_index == 4 (unwatched) -> Row 3 world_realm_ascension_hoa_than_plus.
	var eid_ht: String = demo.log_event(
		1205, 1, "tick_breakthrough", {"tick_breakthrough": "{a} đột phá {realm}."},
		{"a": "p_unwatched_ht", "realm": "Hóa Thần", "realm_index": 4}
	)
	var ev_ht: Dictionary = db.get_record("events", eid_ht)
	var ap_ht: Dictionary = s._collect_observer_auto_pause([ev_ht], {"preset": "story"}, {}, s.season_index())
	assert_true(bool(ap_ht.get("pause_triggered", false)), "real tick_breakthrough realm_index=4 triggers pause")
	var rows_ht: Array = Array((ap_ht.get("pause_banner", {}) as Dictionary).get("rows", []))
	assert_eq(str((rows_ht[0] as Dictionary).get("trigger_key", "")), "world_realm_ascension_hoa_than_plus")
	assert_eq(int((rows_ht[0] as Dictionary).get("priority", -1)), 3)

	# 2. Real WorldTicker tick_breakthrough at realm_index == 1 (★★ watched) -> Row 8 watched_npc_realm_breakthrough (NOT Row 3).
	var eid_tc: String = demo.log_event(
		1205, 1, "tick_breakthrough", {"tick_breakthrough": "{a} đột phá {realm}."},
		{"a": "p_watched_tc", "realm": "Trúc Cơ", "realm_index": 1}
	)
	var ev_tc: Dictionary = db.get_record("events", eid_tc)
	var ap_tc: Dictionary = s._collect_observer_auto_pause([ev_tc], {"preset": "story"}, {}, s.season_index())
	assert_true(bool(ap_tc.get("pause_triggered", false)), "real tick_breakthrough realm_index=1 for ★★ watched triggers pause")
	var rows_tc: Array = Array((ap_tc.get("pause_banner", {}) as Dictionary).get("rows", []))
	assert_eq(str((rows_tc[0] as Dictionary).get("trigger_key", "")), "watched_npc_realm_breakthrough")
	assert_eq(int((rows_tc[0] as Dictionary).get("priority", -1)), 8)

	# 3. tick_breakthrough at realm_index == 0 -> triggers neither Row 3 nor Row 8.
	var eid_lk: String = demo.log_event(
		1205, 1, "tick_breakthrough", {"tick_breakthrough": "{a} đột phá {realm}."},
		{"a": "p_watched_lk", "realm": "Luyện Khí", "realm_index": 0}
	)
	var ev_lk: Dictionary = db.get_record("events", eid_lk)
	var ap_lk: Dictionary = s._collect_observer_auto_pause([ev_lk], {"preset": "story"}, {}, s.season_index())
	assert_false(bool(ap_lk.get("pause_triggered", true)), "tick_breakthrough realm_index=0 does not trigger Row 3 or Row 8")

	# 4. ScriptedWorldEvents "breakthrough" lacking numeric realm_index falls back to db.peek_record("people", ev.people[0]).
	var ev_scr_ht := {
		"id": "ev_scr_ht",
		"type": "breakthrough",
		"text": "Thiên Kiêu Hóa Thần cảm ngộ thiên đạo.",
		"people": ["p_scripted_ht"],
		"data": {"scripted": true},
	}
	var ap_scr_ht: Dictionary = s._collect_observer_auto_pause([ev_scr_ht], {"preset": "story"}, {}, s.season_index())
	assert_true(bool(ap_scr_ht.get("pause_triggered", false)), "ScriptedWorldEvents breakthrough fallback hits Row 3 for realm_index=4")
	var rows_scr_ht: Array = Array((ap_scr_ht.get("pause_banner", {}) as Dictionary).get("rows", []))
	assert_eq(str((rows_scr_ht[0] as Dictionary).get("trigger_key", "")), "world_realm_ascension_hoa_than_plus")

	var ev_scr_kd := {
		"id": "ev_scr_kd",
		"type": "breakthrough",
		"text": "Thiên Kiêu Kết Đan ngưng đan thành công.",
		"people": ["p_scripted_kd"],
		"data": {"scripted": true},
	}
	var ap_scr_kd: Dictionary = s._collect_observer_auto_pause([ev_scr_kd], {"preset": "story"}, {}, s.season_index())
	assert_true(bool(ap_scr_kd.get("pause_triggered", false)), "ScriptedWorldEvents breakthrough fallback hits Row 8 for watched realm_index=2")
	var rows_scr_kd: Array = Array((ap_scr_kd.get("pause_banner", {}) as Dictionary).get("rows", []))
	assert_eq(str((rows_scr_kd[0] as Dictionary).get("trigger_key", "")), "watched_npc_realm_breakthrough")


func test_run_until_40_season_cap_and_fast_forward_recap_ranking() -> void:
	var tc := _TurnController.new(null, TestFixtures.shared_loc("en"))
	tc.configure_observer(game_data().observer_mode())

	# 1. Run-Until clamps max_seasons to 40 and halts at exactly 40 seasons.
	var paused_banners: Array = []
	tc.observer_auto_paused.connect(func(b: Dictionary) -> void: paused_banners.append(b))
	var armed_ok: bool = tc.arm_run_until({"kind": "year_n", "target_year": 9999, "max_seasons": 120}, "10x")
	assert_true(armed_ok, "arm_run_until returns true")
	assert_eq(int(tc.observer_run_until.get("max_seasons", -1)), 40, "Run-Until max_seasons clamped to 40")

	for step_i in range(1, 41):
		tc._observer_last_dispatch_speed = _TurnController.OBSERVER_SPEED_10X
		tc._on_observer_step_finished({"ok": true, "abs_season": 4800 + step_i, "pause_banner": {}}, 12)
		if step_i < 40:
			assert_true(tc.observer_running, "still running at season %d/40" % step_i)
			assert_eq(paused_banners.size(), 0, "no cap pause before season 40")
	assert_false(tc.observer_running, "Run-Until stops automatically at 40-season cap")
	assert_eq(tc.observer_speed, _TurnController.OBSERVER_SPEED_PAUSE)
	assert_eq(paused_banners.size(), 1, "exactly one cap pause banner emitted at season 40")
	var cap_b: Dictionary = paused_banners[0] as Dictionary
	assert_eq(str(cap_b.get("trigger_key", "")), "run_until_target_reached")
	assert_eq(str(cap_b.get("reason", "")), "run_until_cap_reached")
	assert_eq(int(cap_b.get("seasons_elapsed", -1)), 40)

	# Also verify GameSession._evaluate_run_until enforces the 40-season cap without off-by-one.
	var s: GameSession = _make_detached_observer_session()
	var ru_under: Dictionary = s._evaluate_run_until(
		{"kind": "year_n", "target_year": 9999, "max_seasons": 999, "seasons_elapsed": 38}, [], {}, {}, {}, []
	)
	assert_false(bool(ru_under.get("reached", true)), "38 seasons elapsed (step 39) does not hit 40-season cap")
	assert_false(bool(ru_under.get("cap_reached", true)), "cap_reached == false on step 39")
	var ru_cap: Dictionary = s._evaluate_run_until(
		{"kind": "year_n", "target_year": 9999, "max_seasons": 999, "seasons_elapsed": 39}, [], {}, {}, {}, []
	)
	assert_true(bool(ru_cap.get("reached", false)), "39 seasons elapsed (step 40) hits 40-season cap")
	assert_true(bool(ru_cap.get("cap_reached", false)), "cap_reached == true on step 40")
	assert_eq(int(ru_cap.get("seasons_elapsed", -1)), 40, "next_elapsed == 40 on step 40")
	assert_eq(
		str(ru_cap.get("reason_key", "")),
		"ui.observer.run_until_cap_reached",
		"cap pause emits ui.observer.run_until_cap_reached"
	)

	# 2. Fast-Forward Recap (>= 4 seasons at >= 4x, top-10 ranked by score desc -> priority asc -> seq asc).
	var recaps: Array = []
	tc.observer_recap_ready.connect(func(d: Dictionary) -> void: recaps.append(d))

	# Case A: 1x speed for 6 seasons -> NO recap emitted.
	tc.set_observer_speed("1x", true)
	for i in range(6):
		tc._observer_last_dispatch_speed = _TurnController.OBSERVER_SPEED_1X
		tc._on_observer_step_finished(
			{"ok": true, "abs_season": 4900 + i, "recap_delta": [{"title": "1x ev %d" % i, "score": 50.0}]}, 10
		)
	tc.pause_observer(true)
	assert_eq(recaps.size(), 0, "1x speed never emits Fast-Forward Recap")

	# Case B: 4x speed for 3 seasons (< 4) -> NO recap emitted.
	tc.set_observer_speed("4x", true)
	for i in range(3):
		tc._observer_last_dispatch_speed = _TurnController.OBSERVER_SPEED_4X
		tc._on_observer_step_finished(
			{"ok": true, "abs_season": 4910 + i, "recap_delta": [{"title": "short %d" % i, "score": 80.0}]}, 10
		)
	tc.pause_observer(true)
	assert_eq(recaps.size(), 0, "fewer than 4 seasons at 4x emits no recap")

	# Case C: 4x/10x for 5 seasons with 15 scored items -> top-10 ranked recap emitted on pause.
	tc.set_observer_speed("4x", true)
	var batch_events := [
		[{"title": "low_a", "score": 10.0, "priority": 8}, {"title": "tie_p5", "score": 70.0, "priority": 5}, {"title": "top_1", "score": 100.0, "priority": 1}],
		[{"title": "tie_p2", "score": 70.0, "priority": 2}, {"title": "mid_55", "score": 55.0, "priority": 4}, {"title": "low_b", "score": 5.0, "priority": 9}],
		[{"title": "top_2", "score": 95.0, "priority": 2}, {"title": "mid_60", "score": 60.0, "priority": 3}, {"title": "low_c", "score": 12.0, "priority": 7}],
		[{"title": "top_3", "score": 90.0, "priority": 1}, {"title": "mid_50", "score": 50.0, "priority": 6}, {"title": "low_d", "score": 15.0, "priority": 8}],
		[{"title": "mid_45", "score": 45.0, "priority": 5}, {"title": "mid_40", "score": 40.0, "priority": 6}, {"title": "low_e", "score": 1.0, "priority": 12}],
	]
	for i in range(5):
		tc._observer_last_dispatch_speed = _TurnController.OBSERVER_SPEED_4X if i < 2 else _TurnController.OBSERVER_SPEED_10X
		tc._on_observer_step_finished(
			{"ok": true, "abs_season": 4920 + i, "recap_delta": batch_events[i]}, 10
		)
	tc.pause_observer(true)
	assert_eq(recaps.size(), 1, ">= 4 seasons at >= 4x emits Fast-Forward Recap on pause")
	var digest: Dictionary = recaps[0] as Dictionary
	assert_eq(int(digest.get("seasons_elapsed", -1)), 5)
	assert_eq(int(digest.get("total_events", -1)), 15)
	var top_items: Array = Array(digest.get("items", []))
	assert_eq(top_items.size(), 10, "Fast-Forward Recap capped strictly at top-10")
	var expected_order := ["top_1", "top_2", "top_3", "tie_p2", "tie_p5", "mid_60", "mid_55", "mid_50", "mid_45", "mid_40"]
	for i in range(10):
		var it: Dictionary = top_items[i] as Dictionary
		assert_eq(str(it.get("title", "")), expected_order[i], "recap rank %d matches score/priority tie-break" % i)
		assert_false(it.has("_seq"), "internal _seq stripped from recap items")


func test_world_era_change_matches_scripted_world_eras_dict() -> void:
	# ScriptedWorldEvents writes data["world_eras"] as a Dictionary (scripted_world_events.gd:1910)
	# and QueryChronicle reads it as a Dictionary (query_chronicle.gd:1123).
	var s: GameSession = _make_detached_observer_session()
	var scripted_era_ev := {
		"id": "ev_scripted_era",
		"type": "scripted_world_shift",
		"text": "Spirit veins shifted across the continent.",
		"people": [],
		"data": {"world_eras": {"qi_shifted_places": 3, "projects_started": 0}},
	}
	var ap_era: Dictionary = s._collect_observer_auto_pause(
		[scripted_era_ev],
		{"preset": "everything"},
		{},
		s.season_index()
	)
	assert_true(
		bool(ap_era.get("pause_triggered", false)),
		"Row 12 world_era_change matches ScriptedWorldEvents data.world_eras Dictionary"
	)
	var ap_story_suppressed: Dictionary = s._collect_observer_auto_pause(
		[scripted_era_ev],
		{"preset": "story"},
		{},
		s.season_index()
	)
	assert_false(
		bool(ap_story_suppressed.get("pause_triggered", false)),
		"Story preset suppresses minor scripted_world_shift qi nudge via real_era_shifts_only"
	)
	var real_era_ev := {
		"id": "ev_real_era",
		"type": "dynamic_era_shift",
		"text": "A new dynamic era has dawned.",
		"people": [],
		"data": {"prev_era_id": "age_calm", "era_id": "age_storm"},
	}
	var ap_story_real: Dictionary = s._collect_observer_auto_pause(
		[real_era_ev],
		{"preset": "story"},
		{},
		s.season_index()
	)
	assert_true(
		bool(ap_story_real.get("pause_triggered", false)),
		"Story preset triggers on real dynamic_era_shift (prev_era_id != era_id)"
	)
	var ru_era: Dictionary = s._evaluate_run_until(
		{"kind": "next_era", "max_seasons": 40, "seasons_elapsed": 1},
		[scripted_era_ev], {}, {}, {}, []
	)
	assert_true(
		bool(ru_era.get("reached", false)),
		"Run-Until next_era matches ScriptedWorldEvents data.world_eras Dictionary"
	)


func test_watch_dead_npc_routes_to_memorial_and_memorial_rejects_living_npc() -> void:
	var s: GameSession = _make_detached_observer_session()
	var db: WorldDB = s.db

	_put_person(db, "p_dead_route", "Cố Nhân Đạo", {"alive": false, "death_year": 1205, "death_cause": "old_age"})
	_put_person(db, "p_alive_reject", "Tân Sinh Kiếm", {"alive": true})

	# Watching an already-dead NPC via kind="npc" routes cleanly to "memorial" (never entering active watchlist_npcs).
	var r_dead: Dictionary = s.observer_set_watch("npc", "p_dead_route", true, 2)
	assert_ok(r_dead, "observer_set_watch('npc', dead_pid, true) succeeds via memorial routing")
	assert_eq(str(r_dead.get("kind", "")), "memorial", "routed result reports kind == 'memorial'")
	assert_eq(str(r_dead.get("routed_from", "")), "npc", "routed result reports routed_from == 'npc'")

	var st: Dictionary = s.observer_state()
	assert_false(s._is_in_watchlist_npcs(st, "p_dead_route"), "dead NPC never enters active watchlist_npcs")
	assert_true(s._is_in_memorials(st, "p_dead_route"), "dead NPC routed cleanly into memorials")
	assert_true(
		bool(db.peek_record("people", "p_dead_route").get("observer_watched", false)),
		"routed memorial retains observer_watched == true"
	)

	# Subsequent auto-pause sweep with no new death event MUST NOT emit a phantom watched_npc_death pause.
	var ap_phantom: Dictionary = s._collect_observer_auto_pause([], {"preset": "everything"}, {}, s.season_index())
	assert_false(
		bool(ap_phantom.get("pause_triggered", true)),
		"dead NPC routed to memorial never fires phantom death pauses"
	)

	# Attempting to add a living NPC directly to "memorial" rejects cleanly with "npc_still_alive".
	var r_alive: Dictionary = s.observer_set_watch("memorial", "p_alive_reject", true)
	assert_err(r_alive, "observer_set_watch('memorial', alive_pid, true) rejects living NPC")
	assert_eq(str(r_alive.get("reason", "")), "npc_still_alive", "rejection reason == 'npc_still_alive'")
	assert_eq(str(r_alive.get("error", "")), "npc_still_alive", "rejection error == 'npc_still_alive'")
	var st_after: Dictionary = s.observer_state()
	assert_false(s._is_in_memorials(st_after, "p_alive_reject"), "rejected living NPC not added to memorials")
	assert_false(
		bool(db.peek_record("people", "p_alive_reject").get("observer_watched", false)),
		"rejected living NPC not marked observer_watched"
	)


func test_auto_pause_joins_replay_descriptors_and_lethal_linked_events_under_spoiler_safe() -> void:
	var s: GameSession = _make_detached_observer_session()
	var db: WorldDB = s.db

	db.put("places", {"id": "l_sword_arena", "name": "Thanh Phong Kiếm Đài", "kind": "city"})
	_put_person(db, "p_duel_winner", "Lâm Phong", {"alive": true, "realm_index": 3, "location_id": "l_sword_arena"})
	_put_person(db, "p_duel_loser", "Trần Hạo", {"alive": true, "realm_index": 3, "location_id": "l_sword_arena"})
	assert_ok(s.observer_set_watch("npc", "p_duel_winner", true, 2))
	assert_ok(s.observer_set_watch("npc", "p_duel_loser", true, 2))

	# Simulate lethal duel outcome: loser died this season and replay descriptor was captured with cause_ref == eid.
	var loser_rec: Dictionary = db.get_record("people", "p_duel_loser")
	loser_rec["alive"] = false
	loser_rec["death_year"] = s.year
	loser_rec["death_season"] = s.season
	loser_rec["death_cause"] = "duel"
	db.put("people", loser_rec)

	var duel_eid: String = "ev_duel_replay_join"
	var linked_succ_eid: String = "ev_sect_succ_from_duel"
	s.record_spectator_replay({
		"replay_id": "rpl_sword_duel_01",
		"cause_ref": duel_eid,
		"a_id": "p_duel_winner",
		"b_id": "p_duel_loser",
		"place_id": "l_sword_arena",
		"winner_id": "p_duel_winner",
		"lethal": true,
		"year": s.year,
		"season": s.season,
	})

	var season_evs: Array = [
		{
			"id": duel_eid,
			"type": "tick_duel",
			"year": s.year,
			"season": s.season,
			"text": "Lâm Phong và Trần Hạo giao chiến sinh tử.",
			"people": ["p_duel_winner", "p_duel_loser"],
			"data": {},
		},
		{
			"id": linked_succ_eid,
			"type": "sect_succession",
			"year": s.year,
			"season": s.season,
			"text": "Tông môn đổi chưởng môn sau cái chết của Trần Hạo.",
			"people": ["p_duel_loser"],
			"data": {"refs": {"old_leader": "p_duel_loser"}},
		},
	]
	var abs_s: int = s.season_index()
	var ap: Dictionary = s._collect_observer_auto_pause(
		season_evs,
		{"preset": "story", "spoiler_safe_duels": true},
		{},
		abs_s,
		{"p_duel_winner": true, "p_duel_loser": true}
	)
	assert_true(bool(ap.get("pause_triggered", false)), "spoiler-safe lethal duel triggers pause")
	var banner: Dictionary = ap.get("pause_banner", {}) as Dictionary
	assert_true(bool(banner.get("spoiler_safe_duels", false)), "banner preserves spoiler_safe_duels == true")
	var rows: Array = Array(banner.get("rows", []))
	var duel_row: Dictionary = {}
	for r_v in rows:
		var r: Dictionary = r_v as Dictionary
		if str(r.get("event_id", "")) == duel_eid:
			duel_row = r
			break
	assert_false(duel_row.is_empty(), "duel row present in pause_banner.rows")
	assert_eq(str(duel_row.get("trigger_key", "")), "watched_npc_duel")
	assert_eq(int(duel_row.get("priority", -1)), 1, "spoiler_safe_duels promotes lethal watched duel to priority 1")
	assert_eq(str(duel_row.get("replay_id", "")), "rpl_sword_duel_01", "joined replay_id from replay_descriptors via cause_ref")
	assert_eq(str(duel_row.get("fighter_a_name", "")), "Lâm Phong", "populated fighter_a_name from replay join")
	assert_eq(str(duel_row.get("fighter_b_name", "")), "Trần Hạo", "populated fighter_b_name from replay join")
	assert_eq(str(duel_row.get("place_name", "")), "Thanh Phong Kiếm Đài", "populated place_name from replay join")
	assert_true(bool(duel_row.get("lethal", false)), "lethal flag populated from replay descriptor")
	var linked_ids: Array = Array(duel_row.get("linked_event_ids", []))
	assert_true(linked_ids.has(linked_succ_eid), "linked_event_ids captures same-season succession linked to loser")
	var expected_syn_death: String = "war_death:p_duel_loser:%d" % abs_s
	assert_true(linked_ids.has(expected_syn_death), "linked_event_ids captures swept death row under spoiler_safe_duels")


func test_observer_step_returns_pre_enriched_frame_snapshot_fields() -> void:
	var gd_small: GameData = TestFixtures.small_game_data(false)
	var pre_db: WorldDB = TestFixtures.cached_small_world(9109, false)
	var llm := LlmService.new(gd_small)
	llm.enabled = false
	var s := GameSession.new(gd_small, llm, TestFixtures.tree())
	track_session(s)
	s.ratings_background = false
	assert_ok(s.new_game_with_world(9109, {}, pre_db, "observer"), "start small observer world")

	# Watch 2 living NPCs (★★ and ★) and pin the first to spotlight.
	var picked_pids: Array[String] = []
	for p_v in s.db.living():
		if p_v is Dictionary and not bool((p_v as Dictionary).get("is_beast", false)):
			var pid: String = str((p_v as Dictionary).get("id", ""))
			if pid != "":
				picked_pids.append(pid)
				if picked_pids.size() >= 2:
					break
	assert_eq(picked_pids.size(), 2, "found 2 living NPCs to watch")
	assert_ok(s.observer_set_watch("npc", picked_pids[0], true, 2), "watch first NPC at ★★")
	assert_ok(s.observer_set_watch("npc", picked_pids[1], true, 1), "watch second NPC at ★")
	assert_ok(s.observer_set_watch("spotlight", picked_pids[0], true), "pin first NPC to spotlight")

	# Seed active war, active cycle, and announced auction markers so world_markers is non-empty and deterministic.
	var active_sects: Array = []
	for sec_v in s.db.all("sects"):
		if sec_v is Dictionary and str((sec_v as Dictionary).get("status", "active")) == "active":
			active_sects.append(sec_v as Dictionary)
			if active_sects.size() >= 2:
				break
	assert_true(active_sects.size() >= 2, "found 2 active sects for war marker fixture")
	var war_a_id: String = str((active_sects[0] as Dictionary).get("id", ""))
	var war_d_id: String = str((active_sects[1] as Dictionary).get("id", ""))
	var war_hq_place: String = str((active_sects[0] as Dictionary).get("hq_place_id", ""))
	var sample_place_id: String = war_hq_place
	if sample_place_id == "":
		for pl_v in s.db.all("places"):
			if pl_v is Dictionary and str((pl_v as Dictionary).get("id", "")) != "":
				sample_place_id = str((pl_v as Dictionary).get("id", ""))
				break
	assert_true(sample_place_id != "", "found sample place for world_markers")
	s.db.put("world", {
		"id": "w_wars",
		"next": 2,
		"wars": [{
			"id": "war1",
			"a": war_a_id,
			"d": war_d_id,
			"goal": {"kind": "vein", "place": sample_place_id},
			"ws": 0,
			"w_a": 0.0,
			"w_d": 0.0,
			"seasons": 0,
			"casualties": 0,
			"began": [s.year, s.season],
			"pair_key": "%s|%s" % [war_a_id, war_d_id],
			"war_ordinal": 1,
			"status": "active",
			"place_id": sample_place_id,
		}],
	})
	s.db.put("world", {
		"id": "w_evergreen_cycles",
		"active_cycles": [{"id": "cyc_snap_1", "place_id": sample_place_id, "expires_season": s.season_index() + 10}],
	})
	s.db.put(_MarketAuctions.TABLE, {
		"id": "auc_snap_marker",
		"place_id": sample_place_id,
		"status": "announced",
		"announced_season": s.season_index(),
		"fire_season": s.season_index() + 6,
		"lots": [],
	})

	var snap: Dictionary = s.observer_step("step", {"preset": "quiet"}, {})
	assert_ok(snap, "observer_step succeeds")

	# 1. Pre-enriched spotlight_rows & watchlist_rows
	assert_true(snap.has("spotlight_rows") and snap["spotlight_rows"] is Array, "snapshot exposes spotlight_rows Array")
	assert_true(snap.has("watchlist_rows") and snap["watchlist_rows"] is Array, "snapshot exposes watchlist_rows Array")
	var spot_rows: Array = snap["spotlight_rows"] as Array
	var wl_rows: Array = snap["watchlist_rows"] as Array
	assert_eq(spot_rows.size(), 1, "spotlight_rows matches pinned spotlight NPC")
	assert_eq(wl_rows.size(), 2, "watchlist_rows matches 2 watched NPCs")
	var sr0: Dictionary = spot_rows[0] as Dictionary
	assert_eq(str(sr0.get("pid", "")), picked_pids[0])
	assert_true(str(sr0.get("name", "")) != "", "spotlight_rows[0] pre-enriched with name")
	assert_true(str(sr0.get("realm_label", "")) != "", "spotlight_rows[0] pre-enriched with realm_label")
	assert_true(sr0.get("portrait", null) is Dictionary, "spotlight_rows[0] pre-enriched with portrait Dictionary")
	var wr1: Dictionary = wl_rows[1] as Dictionary
	assert_eq(str(wr1.get("pid", "")), picked_pids[1])
	assert_eq(int(wr1.get("star_level", -1)), 1, "watchlist_rows carries star_level")
	assert_true(str(wr1.get("name", "")) != "", "watchlist_rows[1] pre-enriched with name")
	assert_true(wr1.get("portrait", null) is Dictionary, "watchlist_rows[1] pre-enriched with portrait Dictionary")

	# 2. borders_dirty boolean on snapshot + helper semantic verification
	assert_true(snap.has("borders_dirty") and snap["borders_dirty"] is bool, "snapshot exposes borders_dirty bool")
	assert_true(
		GameSession._season_events_dirty_borders([{"type": "territory_transfer", "data": {}}]),
		"_season_events_dirty_borders returns true on territory_transfer"
	)
	assert_false(
		GameSession._season_events_dirty_borders([{"type": "tick_duel", "data": {}}]),
		"_season_events_dirty_borders returns false on non-border event"
	)

	# 3. world_markers with war_places, cycle_places, auction_places
	assert_true(snap.has("world_markers") and snap["world_markers"] is Dictionary, "snapshot exposes world_markers Dictionary")
	var wm: Dictionary = snap["world_markers"] as Dictionary
	assert_true(Array(wm.get("war_places", [])).has(sample_place_id), "world_markers.war_places includes active war place")
	assert_true(Array(wm.get("cycle_places", [])).has(sample_place_id), "world_markers.cycle_places includes active cycle place")
	assert_true(Array(wm.get("auction_places", [])).has(sample_place_id), "world_markers.auction_places includes announced auction place")

	# 4. news_unread integer count
	assert_true(snap.has("news_unread") and snap["news_unread"] is int, "snapshot exposes news_unread int")
	assert_true(int(snap["news_unread"]) >= Array(snap.get("news", [])).size(), "news_unread covers all season news IDs")


func test_auto_pause_all_5_emergent_arc_event_types_and_run_until_next_arc_climax() -> void:
	# Verifies ALL 5 canonical emergent arc Auto-Pause event types wired in GameSession
	# (`arc_stage_advance` [seed + stage advance], `arc_duel`, `arc_climax`, `arc_resolved`,
	# `arc_fallback_resolved`) PLUS `Run Until: next_arc_climax` stopping cleanly on an
	# `arc_climax` beat (and ignoring non-climax arc beats).
	var s: GameSession = _make_detached_observer_session()
	var db: WorldDB = s.db

	db.put("places", {"id": "l_arc_summit", "name": "Kiếm Đỉnh Phong", "kind": "mountain"})
	_put_person(db, "p_arc_hero", "Lâm Kiếm Tâm", {"alive": true, "realm_index": 3, "location_id": "l_arc_summit"})
	_put_person(db, "p_arc_rival", "Tần Huyết Ảnh", {"alive": true, "realm_index": 3, "location_id": "l_arc_summit"})
	_put_person(db, "p_arc_unwatched", "Vô Danh Khách", {"alive": true, "realm_index": 2, "location_id": "l_arc_summit"})

	assert_ok(s.observer_set_watch("npc", "p_arc_hero", true, 2), "watch p_arc_hero at ★★")
	assert_ok(s.observer_set_watch("arc", "arc_bv_01", true, 2), "watch arc_bv_01")
	var abs_s: int = s.season_index()

	# 1. `arc_stage_advance` (emitted on Stage 1 seed and Stage 2/3 stage progression):
	#    - Ignored under `story` preset (watched_arc_stage_advance == false).
	#    - Triggers Priority 10 `watched_arc_stage_advance` under `everything` preset when arc is watched.
	#    - Ignored for unwatched arc even under `everything` preset.
	var ev_seed_stage := {
		"id": "ev_arc_s1_seed",
		"type": "arc_stage_advance",
		"year": s.year,
		"season": s.season,
		"text": "At Kiếm Đỉnh Phong, Lâm Kiếm Tâm and Tần Huyết Ảnh ignited a blood vendetta (Stage 1).",
		"people": ["p_arc_hero", "p_arc_rival"],
		"places": ["l_arc_summit"],
		"data": {"arc_id": "arc_bv_01", "family": "blood_vendetta", "stage": 1, "arc_title": "Huyết Thù Kiếm Đỉnh"},
	}
	var ap_s1_story: Dictionary = s._collect_observer_auto_pause([ev_seed_stage], {"preset": "story"}, {}, abs_s)
	assert_false(
		bool(ap_s1_story.get("pause_triggered", true)),
		"arc_stage_advance does not pause under story preset (watched_arc_stage_advance == false)"
	)
	var ap_s1_all: Dictionary = s._collect_observer_auto_pause([ev_seed_stage], {"preset": "everything"}, {}, abs_s)
	assert_true(bool(ap_s1_all.get("pause_triggered", false)), "arc_stage_advance pauses watched arc under everything preset")
	var s1_rows: Array = Array((ap_s1_all.get("pause_banner", {}) as Dictionary).get("rows", []))
	assert_eq(s1_rows.size(), 1)
	assert_eq(str((s1_rows[0] as Dictionary).get("trigger_key", "")), "watched_arc_stage_advance")
	assert_eq(int((s1_rows[0] as Dictionary).get("priority", -1)), 10)
	assert_eq(str((s1_rows[0] as Dictionary).get("arc_id", "")), "arc_bv_01")

	var ev_unwatched_stage := {
		"id": "ev_arc_s2_unwatched",
		"type": "arc_stage_advance",
		"year": s.year,
		"season": s.season,
		"text": "Unwatched drama advanced to Stage 2.",
		"people": ["p_arc_unwatched"],
		"data": {"arc_id": "arc_unwatched_99", "stage": 2},
	}
	var ap_unw_stage: Dictionary = s._collect_observer_auto_pause([ev_unwatched_stage], {"preset": "everything"}, {}, abs_s)
	assert_false(
		bool(ap_unw_stage.get("pause_triggered", true)),
		"unwatched arc_stage_advance never triggers watched_arc_stage_advance"
	)

	# 2. `arc_duel` (Stage 3 confrontation beat):
	#    - Non-lethal arc_duel involving ★★ watched NPC -> Priority 2 `watched_npc_duel`.
	var ev_arc_duel := {
		"id": "ev_arc_s3_duel",
		"type": "arc_duel",
		"year": s.year,
		"season": s.season,
		"text": "At Kiếm Đỉnh Phong, Lâm Kiếm Tâm and Tần Huyết Ảnh crossed blades.",
		"people": ["p_arc_hero", "p_arc_rival"],
		"places": ["l_arc_summit"],
		"data": {
			"arc_id": "arc_bv_01",
			"stage": 3,
			"has_duel": true,
			"lethal": false,
			"a": "p_arc_hero",
			"b": "p_arc_rival",
			"winner_id": "p_arc_hero",
			"loser_id": "p_arc_rival",
		},
	}
	var ap_duel: Dictionary = s._collect_observer_auto_pause([ev_arc_duel], {"preset": "story"}, {}, abs_s)
	assert_true(bool(ap_duel.get("pause_triggered", false)), "arc_duel involving ★★ watched NPC triggers auto-pause")
	var duel_rows: Array = Array((ap_duel.get("pause_banner", {}) as Dictionary).get("rows", []))
	assert_eq(duel_rows.size(), 1)
	assert_eq(str((duel_rows[0] as Dictionary).get("trigger_key", "")), "watched_npc_duel")
	assert_eq(int((duel_rows[0] as Dictionary).get("priority", -1)), 2)
	assert_eq(str((duel_rows[0] as Dictionary).get("type", "")), "arc_duel")

	# 3. `arc_climax` (Stage 4 climax beat):
	#    - Non-duel climax on watched arc -> Priority 7 `watched_npc_arc_climax`.
	#    - Climax with `has_duel: true` involving ★★ watched NPC -> Priority 2 `watched_npc_duel`.
	var ev_arc_climax_story := {
		"id": "ev_arc_s4_climax_story",
		"type": "arc_climax",
		"year": s.year,
		"season": s.season,
		"text": "The oath of Kiếm Đỉnh reached its fateful climax.",
		"people": ["p_arc_unwatched"],
		"places": ["l_arc_summit"],
		"data": {"arc_id": "arc_bv_01", "stage": 4, "arc_title": "Huyết Thù Kiếm Đỉnh"},
	}
	var ap_climax_story: Dictionary = s._collect_observer_auto_pause([ev_arc_climax_story], {"preset": "story"}, {}, abs_s)
	assert_true(bool(ap_climax_story.get("pause_triggered", false)), "non-duel arc_climax pauses watched arc")
	var clx_rows: Array = Array((ap_climax_story.get("pause_banner", {}) as Dictionary).get("rows", []))
	assert_eq(clx_rows.size(), 1)
	assert_eq(str((clx_rows[0] as Dictionary).get("trigger_key", "")), "watched_npc_arc_climax")
	assert_eq(int((clx_rows[0] as Dictionary).get("priority", -1)), 7)
	assert_eq(str((clx_rows[0] as Dictionary).get("arc_id", "")), "arc_bv_01")

	var ev_arc_climax_duel := {
		"id": "ev_arc_s4_climax_duel",
		"type": "arc_climax",
		"year": s.year,
		"season": s.season,
		"text": "Lâm Kiếm Tâm and Tần Huyết Ảnh fought their climactic duel.",
		"people": ["p_arc_hero", "p_arc_rival"],
		"places": ["l_arc_summit"],
		"data": {
			"arc_id": "arc_bv_01",
			"stage": 4,
			"has_duel": true,
			"lethal": false,
			"a": "p_arc_hero",
			"b": "p_arc_rival",
			"winner_id": "p_arc_hero",
		},
	}
	var ap_climax_duel: Dictionary = s._collect_observer_auto_pause([ev_arc_climax_duel], {"preset": "story"}, {}, abs_s)
	assert_true(bool(ap_climax_duel.get("pause_triggered", false)), "duel arc_climax pauses ★★ watched NPC")
	var clxd_rows: Array = Array((ap_climax_duel.get("pause_banner", {}) as Dictionary).get("rows", []))
	assert_eq(clxd_rows.size(), 1)
	assert_eq(str((clxd_rows[0] as Dictionary).get("trigger_key", "")), "watched_npc_duel")
	assert_eq(int((clxd_rows[0] as Dictionary).get("priority", -1)), 2)

	# 4. `arc_resolved` (drama completion beat):
	#    - Matches Priority 7 `watched_npc_arc_climax` via watched arc AND via ★★ watched NPC on unwatched arc.
	var ev_arc_resolved := {
		"id": "ev_arc_resolved_01",
		"type": "arc_resolved",
		"year": s.year,
		"season": s.season,
		"text": "The long vendetta of Lâm Kiếm Tâm was laid to rest.",
		"people": ["p_arc_hero", "p_arc_rival"],
		"data": {"arc_id": "arc_other_unwatched", "arc_title": "Huyết Thù Giải Kết"},
	}
	var ap_resolved: Dictionary = s._collect_observer_auto_pause([ev_arc_resolved], {"preset": "story"}, {}, abs_s)
	assert_true(bool(ap_resolved.get("pause_triggered", false)), "arc_resolved pauses for ★★ watched participant")
	var res_rows: Array = Array((ap_resolved.get("pause_banner", {}) as Dictionary).get("rows", []))
	assert_eq(res_rows.size(), 1)
	assert_eq(str((res_rows[0] as Dictionary).get("trigger_key", "")), "watched_npc_arc_climax")
	assert_eq(int((res_rows[0] as Dictionary).get("priority", -1)), 7)
	assert_eq(str((res_rows[0] as Dictionary).get("person_id", "")), "p_arc_hero")

	# 5. `arc_fallback_resolved` (fallback closure beat — e.g. actor_died / timeout / actor_possessed):
	#    - Matches Priority 7 `watched_npc_arc_climax` via watched arc and via `survivor` / `people` ★★ NPC.
	var ev_arc_fallback := {
		"id": "ev_arc_fallback_01",
		"type": "arc_fallback_resolved",
		"year": s.year,
		"season": s.season,
		"text": "Long seasons wore down the drama at Kiếm Đỉnh Phong.",
		"people": ["p_arc_unwatched"],
		"places": ["l_arc_summit"],
		"data": {
			"arc_id": "arc_bv_01",
			"fallback_reason": "timeout",
			"survivor": "p_arc_unwatched",
			"arc_title": "Huyết Thù Kiếm Đỉnh",
		},
	}
	var ap_fallback: Dictionary = s._collect_observer_auto_pause([ev_arc_fallback], {"preset": "story"}, {}, abs_s)
	assert_true(bool(ap_fallback.get("pause_triggered", false)), "arc_fallback_resolved pauses watched arc")
	var fb_rows: Array = Array((ap_fallback.get("pause_banner", {}) as Dictionary).get("rows", []))
	assert_eq(fb_rows.size(), 1)
	assert_eq(str((fb_rows[0] as Dictionary).get("trigger_key", "")), "watched_npc_arc_climax")
	assert_eq(int((fb_rows[0] as Dictionary).get("priority", -1)), 7)
	assert_eq(str((fb_rows[0] as Dictionary).get("arc_id", "")), "arc_bv_01")

	# 6. `Run Until: next_arc_climax`:
	#    - Does NOT stop on `arc_stage_advance` or `arc_duel`.
	#    - Stops cleanly on `arc_climax` (and `arc_resolved` / `arc_fallback_resolved`) even for an unwatched arc,
	#      emitting `reason_key == "ui.observer.run_until_arc_climax_reached"` and halting TurnController cleanly.
	var ru_spec := {"kind": "next_arc_climax", "max_seasons": 40, "seasons_elapsed": 1}
	var ru_stage: Dictionary = s._evaluate_run_until(ru_spec, [ev_seed_stage, ev_arc_duel], {}, {}, {}, [])
	assert_false(
		bool(ru_stage.get("reached", true)),
		"Run Until next_arc_climax ignores non-climax arc_stage_advance and arc_duel beats"
	)

	var ev_unwatched_climax := {
		"id": "ev_unwatched_climax_01",
		"type": "arc_climax",
		"year": s.year,
		"season": s.season,
		"text": "An unwatched drama across the sea reached its climax.",
		"people": ["p_arc_unwatched"],
		"data": {"arc_id": "arc_far_away_77", "stage": 4},
	}
	var ru_climax: Dictionary = s._evaluate_run_until(ru_spec, [ev_unwatched_climax], {}, {}, {}, [])
	assert_true(bool(ru_climax.get("reached", false)), "Run Until next_arc_climax reaches target on arc_climax beat")
	assert_false(bool(ru_climax.get("cap_reached", true)), "Run Until next_arc_climax did not hit 40-season cap")
	assert_eq(
		str(ru_climax.get("reason_key", "")),
		"ui.observer.run_until_arc_climax_reached",
		"Run Until next_arc_climax emits ui.observer.run_until_arc_climax_reached"
	)

	# Verify end-to-end `_collect_observer_auto_pause` + `TurnController` clean stop on unwatched `arc_climax`
	# under `quiet` preset (where `watched_npc_arc_climax == false` but `run_until_target_reached == true`).
	var ap_ru: Dictionary = s._collect_observer_auto_pause([ev_unwatched_climax], {"preset": "quiet"}, ru_spec, abs_s)
	assert_true(bool(ap_ru.get("pause_triggered", false)), "Run Until next_arc_climax triggers auto-pause banner")
	assert_true(bool(ap_ru.get("run_until_reached", false)), "run_until_reached == true")
	var ap_ru_banner: Dictionary = ap_ru.get("pause_banner", {}) as Dictionary
	var ap_ru_rows: Array = Array(ap_ru_banner.get("rows", []))
	assert_eq(ap_ru_rows.size(), 1, "single Run-Until Row 13 emitted under quiet preset")
	assert_eq(str((ap_ru_rows[0] as Dictionary).get("trigger_key", "")), "run_until_target_reached")
	assert_eq(int((ap_ru_rows[0] as Dictionary).get("priority", -1)), 13)
	assert_eq(str((ap_ru_rows[0] as Dictionary).get("reason_key", "")), "ui.observer.run_until_arc_climax_reached")

	var tc := _TurnController.new(null, TestFixtures.shared_loc("en"))
	tc.configure_observer(game_data().observer_mode())
	var paused_banners: Array = []
	tc.observer_auto_paused.connect(func(b: Dictionary) -> void: paused_banners.append(b))
	assert_true(tc.arm_run_until({"kind": "next_arc_climax"}, "4x"), "TurnController armed Run Until next_arc_climax")
	assert_true(tc.observer_running, "TurnController running while waiting for arc_climax")
	tc._observer_last_dispatch_speed = _TurnController.OBSERVER_SPEED_4X
	tc._on_observer_step_finished({"ok": true, "abs_season": abs_s + 1, "pause_banner": {}}, 12)
	assert_true(tc.observer_running, "TurnController keeps running on season without arc_climax")
	tc._observer_last_dispatch_speed = _TurnController.OBSERVER_SPEED_4X
	tc._on_observer_step_finished({"ok": true, "abs_season": abs_s + 2, "pause_banner": ap_ru_banner}, 12)
	assert_false(tc.observer_running, "TurnController halts cleanly when arc_climax pause_banner arrives")
	assert_eq(tc.observer_speed, _TurnController.OBSERVER_SPEED_PAUSE, "TurnController transitions to PAUSE")
	assert_eq(paused_banners.size(), 1, "observer_auto_paused emitted once on arc_climax stop")
	assert_true(tc.observer_run_until.is_empty(), "TurnController disarms Run Until after stopping on arc_climax")
