extends DaoTestSuite
## Phase 0 S0.2 Property & Unit Test Suite:
##   1. MoneyLedger.transfer_above_floor() conservation & floor invariance (randomized property test)
##   2. WorldMoney.season() persisted `pool_reserve_floor` + WorldEconomy._flows() 3.02x import floor (0 dips, >= 2.0s)
##   3. All 4 out-of-tick `pool:` debit sites (EventResolver, QuestService, Market shop_sell/fence, MarketPavilion pawn)
##      enforcing `pool_balance >= pool_reserve_floor`, stash overflow, QuestService no-mint truncation, and |gap| < 1e-5
##   4. Formula B2 `HT >= 5` asymptotic NPC breakthrough dampener (exact multipliers n=4..8, player exemption,
##      `w_storyteller_rules.bypass_caps`, and bit-identical Native <-> GDScript S2 parity).

const _WorldTickerS2 := preload("res://src/gameplay/world/world_ticker_s2.gd")
const _WorldSimBackend := preload("res://src/gameplay/world/world_sim_backend.gd")
const _MarketPavilion := preload("res://src/gameplay/economy/market_pavilion.gd")


func after_test() -> void:
	_WorldSimBackend.force_gdscript = false
	super()


func _make_market_fixture(pool_bal: float, stash_bal: float, floor_bal: float) -> Dictionary:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "year": 1205, "season": 0, "seed": "42"})
	db.put("sects", {
		"id": "s1",
		"name": "Thanh Vân Tông",
		"kind": "great",
		"status": "active",
		"treasury": 0.0,
		"levels": {"trade": 2, "military": 1, "holdings": 1, "institutions": 1},
		"dials": {"openness": 2, "tax": 2},
		"wars": [],
	})
	db.put("regions", {
		"id": "r1",
		"name": "Đông Vực",
		"holder": "s1",
		"places": ["pl1"],
		"centre_tile": [10, 10],
		"price_index": {},
	})
	db.put("places", {
		"id": "pl1",
		"name": "Thanh Vân Thành",
		"type": "thanh",
		"kind": "city",
		"region_id": "r1",
		"sect_id": "s1",
		"market": true,
		"bounties": true,
		"density": 1.2,
		"danger": 1,
		"links": [],
	})
	var mid: String = WorldEconomy.market_id("s1")
	db.put(WorldEconomy.TABLE, {
		"id": mid,
		"sect_id": "s1",
		"regions": {"r1": {"d": 0.0, "p_loc": {}, "d_r": {}}},
		"hub_tile": [10, 10],
		"primary_market_place_id": "pl1",
		"pool_start_of_season": pool_bal,
		"pool_reserve_floor": floor_bal,
		"last_comm_paid": floor_bal / 2.02 if floor_bal > 0.0 else 0.0,
		"classes": {},
		"crafted": {},
		"player": {},
	})
	db.put("people", {
		"id": "p_npc",
		"name": "Trần Tán Tu",
		"alive": true,
		"is_player": false,
		"is_beast": false,
		"realm_index": 0,
		"stage": 0,
		"location_id": "pl1",
		"sect_id": "",
		"linh_thach": 0.0,
	})
	var player := TestFixtures.character({"kim": 50})
	player.id = "p_player"
	player.location_id = "pl1"
	player.linh_thach = 100
	var money := MoneyLedger.new(db, player)
	if pool_bal > 0.0:
		money.mint("pool:s1", pool_bal, "mine")
	if stash_bal > 0.0:
		money.mint("stash:s1", stash_bal, "mine")
	money.open_season()
	return {"gd": gd, "db": db, "player": player, "money": money, "mid": mid}


func test_transfer_above_floor_random_property() -> void:
	var f: Dictionary = _make_market_fixture(5000.0, 1000.0, 2000.0)
	var db: WorldDB = f.db
	var money: MoneyLedger = f.money
	var r := rng(20261216)

	# Edge cases: non-finite / negative amounts and floors.
	assert_eq(money.transfer_above_floor("pool:s1", "player", -50.0, 2000.0, "test"), 0.0, "negative amount rejected")
	assert_eq(money.transfer_above_floor("pool:s1", "player", NAN, 2000.0, "test"), 0.0, "NaN amount rejected")
	assert_eq(money.transfer_above_floor("pool:s1", "player", INF, 2000.0, "test"), 0.0, "INF amount rejected")
	assert_near(money.balance("pool:s1"), 5000.0, 1e-9, "pool untouched on invalid amounts")

	# Randomized 200-op property sweep across floors below, equal to, and above balance.
	for season_i in 10:
		money.open_season()
		for step_i in 25:
			var pre_pool: float = money.balance("pool:s1")
			var mode: int = r.randi() % 4
			var floor_v: float
			match mode:
				0:
					floor_v = pre_pool * r.randf_range(0.2, 0.95)
				1:
					floor_v = pre_pool
				2:
					floor_v = pre_pool + r.randf_range(1.0, 1500.0)
				_:
					floor_v = r.randf_range(0.0, 4000.0)
			var req_amt: float = r.randf_range(0.5, 2500.0)
			var dst: String = MoneyLedger.PLAYER if (r.randi() % 2 == 0) else "npc:p_npc"
			var moved: float = money.transfer_above_floor("pool:s1", dst, req_amt, floor_v, "prop_test")
			var post_pool: float = money.balance("pool:s1")
			if pre_pool >= floor_v:
				assert_true(
					post_pool >= floor_v - 1e-6,
					"s%d.%d: pool %.4f dipped below floor %.4f (pre=%.4f req=%.4f moved=%.4f)"
					% [season_i, step_i, post_pool, floor_v, pre_pool, req_amt, moved]
				)
			else:
				assert_near(moved, 0.0, 1e-9, "s%d.%d: zero moved when already below floor" % [season_i, step_i])
				assert_near(post_pool, pre_pool, 1e-9, "s%d.%d: balance unchanged when below floor" % [season_i, step_i])
			if r.randi() % 4 == 0:
				money.mint("pool:s1", r.randf_range(50.0, 800.0), "mine")
		var chk: Dictionary = money.season_check()
		assert_true(absf(float(chk.gap)) < 1e-5, "s%d: |gap| < 1e-5 (got %s)" % [season_i, str(chk.gap)])


func test_world_money_floor_and_flows_302x_preserve_2s_cover_property() -> void:
	var gd: GameData = game_data()
	var base_db: WorldDB = cached_world(101)
	var db: WorldDB = WorldDB.from_dict(base_db.to_dict(false), true, true)
	var money := MoneyLedger.new(db)
	var cfg_m: Dictionary = gd.file(WorldEconomy.FILE).money
	var band: Array = cfg_m.pool_band
	var mid_band: float = (float(band[0]) + float(band[1])) * 0.5
	var m_base: float = float(cfg_m.mission_base)
	var m_scale: Array = cfg_m.mission_scale
	var r := rng(991216)

	var min_cover: float = INF
	var dips: int = 0
	var max_gap: float = 0.0

	for step_i in 12:
		money.open_season()
		var markets: Array = WorldEconomy._sorted_markets(db)

		# Inject randomized price distortions across markets to force heavy inter-market import flows.
		for m in markets:
			var cls_d: Dictionary = m.get("classes", {}) as Dictionary
			for cid in cls_d:
				var c: Dictionary = cls_d[cid] as Dictionary
				c["p"] = clampf(float(c.get("p", 1.0)) * r.randf_range(0.65, 1.55), 0.5, 2.5)

		# Compute exact soak pre-tick mission_est denominator before WorldEconomy.season() runs.
		var reg_to_msid := {}
		var want_by_msid := {}
		var pool_pre := {}
		for m in markets:
			var msid: String = str(m.sect_id)
			pool_pre[msid] = money.balance("pool:" + msid)
			want_by_msid[msid] = 0.0
			for rid in m.regions:
				reg_to_msid[str(rid)] = msid
		var pr_map: Dictionary = WorldEconomy.place_region_map(db)
		for p in db.living_raw():
			if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
				continue
			var msid_v: Variant = reg_to_msid.get(str(pr_map.get(str(p.get("location_id", "")), "")))
			if msid_v != null:
				var rl: int = clampi(int(p.get("realm_index", 0)), 0, m_scale.size() - 1)
				want_by_msid[str(msid_v)] = float(want_by_msid[str(msid_v)]) + m_base * float(m_scale[rl])
		var mission_est := {}
		for msid in pool_pre:
			mission_est[msid] = minf(float(pool_pre[msid]) / mid_band, float(want_by_msid.get(msid, 0.0)))

		WorldEconomy.season(gd, db, money)

		# After _flows(), every market that started >= 3.02x comm_est must stay >= 3.02x comm_est.
		for m in markets:
			var msid: String = str(m.sect_id)
			var est_m: float = float(mission_est.get(msid, 0.0))
			var last_paid: float = float(m.get("last_comm_paid", 0.0))
			var flow_floor: float = 3.02 * maxf(est_m, last_paid)
			if float(pool_pre[msid]) >= flow_floor:
				assert_true(
					money.balance("pool:" + msid) >= flow_floor - 1e-4,
					"s%d %s: post-flows pool %.2f < 3.02x floor %.2f"
					% [step_i, msid, money.balance("pool:" + msid), flow_floor]
				)

		WorldMoney.season(gd, db, money, 1201 + int(step_i / 4), step_i % 4)

		var sc: Dictionary = money.season_check()
		max_gap = maxf(max_gap, absf(float(sc.gap)))
		assert_true(absf(float(sc.gap)) < 1e-5, "s%d: |gap| < 1e-5 (got %s)" % [step_i, str(sc.gap)])

		for m in markets:
			var msid: String = str(m.sect_id)
			assert_true(m.has("pool_reserve_floor"), "s%d %s: pool_reserve_floor persisted" % [step_i, msid])
			assert_true(float(m["pool_reserve_floor"]) >= 0.0, "s%d %s: non-negative floor" % [step_i, msid])
			var est_m: float = float(mission_est.get(msid, 0.0))
			if est_m > 1e-6:
				var cov: float = money.balance("pool:" + msid) / est_m
				min_cover = minf(min_cover, cov)
				if cov < 2.0 - 1e-6:
					dips += 1

	assert_eq(dips, 0, "0 pool dips below 2.0s across 12 shocked seasons (min_cover=%.3f)" % min_cover)
	assert_true(min_cover >= 2.0 - 1e-6, "pool_min_seasons_cover %.3f >= 2.0s" % min_cover)
	assert_true(max_gap < 1e-5, "max |gap| %.8f < 1e-5" % max_gap)


func test_out_of_tick_debits_respect_pool_floor_and_no_quest_mint() -> void:
	var r := rng(20261217)

	# 1. EventResolver player + NPC pool: debits (overflow to stash:, truncate cleanly, |gap| == 0).
	for trial in 20:
		var floor_v: float = r.randf_range(500.0, 2500.0)
		var pool_v: float = floor_v + r.randf_range(-100.0, 300.0)
		if pool_v < 0.0:
			pool_v = 0.0
		var stash_v: float = r.randf_range(0.0, 400.0)
		var f: Dictionary = _make_market_fixture(pool_v, stash_v, floor_v)
		var gd: GameData = f.gd
		var db: WorldDB = f.db
		var pl: Character = f.player
		var money: MoneyLedger = f.money
		var resolver := EventResolver.new(gd, db, null, null)
		var req_pl: int = int(r.randi_range(50, 1200))
		var ev := {"id": "ev_t", "source": "test"}
		var rctx := {"paid": 0, "had_zero_grant": false}
		resolver._apply(
			pl,
			StatSheet.new(),
			r,
			ev,
			{"type": "linh_thach", "amount": req_pl, "source": "commons"},
			[],
			rctx
		)
		var post_pool_pl: float = money.balance("pool:s1")
		if pool_v >= floor_v:
			assert_true(post_pool_pl >= floor_v - 1e-6, "EventResolver player debit respected pool floor")
		else:
			assert_near(post_pool_pl, pool_v, 1e-6, "EventResolver player debit left below-floor pool intact")
		var chk1: Dictionary = money.season_check()
		assert_true(absf(float(chk1.gap)) < 1e-5, "EventResolver player debit |gap| < 1e-5")
		assert_near(float(chk1.minted), 0.0, 1e-9, "EventResolver player debit minted 0")

		# NPC event debit from pool:
		var pre_pool_npc: float = money.balance("pool:s1")
		var npc_rec: Dictionary = db.get_record("people", "p_npc")
		resolver._apply_npc_effect(
			npc_rec,
			ev,
			{"type": "linh_thach", "amount": r.randf_range(50.0, 800.0), "source": "commons"},
			r,
			1205 * 4,
			{},
			pl.id,
			[],
			[]
		)
		var post_pool_npc: float = money.balance("pool:s1")
		if pre_pool_npc >= floor_v:
			assert_true(post_pool_npc >= floor_v - 1e-6, "EventResolver NPC debit respected pool floor")
		else:
			assert_near(post_pool_npc, pre_pool_npc, 1e-6, "EventResolver NPC debit left below-floor pool intact")
		var chk2: Dictionary = money.season_check()
		assert_true(absf(float(chk2.gap)) < 1e-5, "EventResolver NPC debit |gap| < 1e-5")

	# 2. QuestService: pool above floor -> stash -> truncate (NO silent mint fallback when on-continent).
	for trial in 20:
		var floor_v: float = 2000.0
		var pool_v: float = floor_v + float(r.randi_range(0, 150))
		var stash_v: float = float(r.randi_range(0, 120))
		var f: Dictionary = _make_market_fixture(pool_v, stash_v, floor_v)
		var gd: GameData = f.gd
		var db: WorldDB = f.db
		var pl: Character = f.player
		var money: MoneyLedger = f.money
		var qs := QuestService.new(gd, db)
		var req_q: int = 600
		var q_std := {
			"id": "q_std_%d" % trial,
			"offer_kind": "person",
			"offerer_id": "p_npc",
			"offerer_sect_id": "s1",
			"place_id": "pl1",
		}
		var paid_std: int = qs._pay_player_cash(pl, q_std, req_q, "quest_reward", false)
		var expected_max: int = int(floorf(maxf(0.0, pool_v - floor_v))) + int(floorf(stash_v))
		assert_eq(paid_std, mini(req_q, expected_max), "QuestService standard payout capped to pool surplus + stash")
		assert_true(money.balance("pool:s1") >= floor_v - 1e-6, "QuestService standard payout respected pool floor")
		var chk_q: Dictionary = money.season_check()
		assert_near(float(chk_q.minted), 0.0, 1e-9, "QuestService standard payout removed silent mint fallback")
		assert_true(absf(float(chk_q.gap)) < 1e-5, "QuestService standard payout |gap| < 1e-5")

		# Orphaned board quest path (:2064)
		var f2: Dictionary = _make_market_fixture(floor_v + 40.0, 30.0, floor_v)
		var qs2 := QuestService.new(f2.gd, f2.db)
		var q_orb := {
			"id": "q_orb_%d" % trial,
			"offer_kind": "board",
			"orphaned": true,
			"place_id": "pl1",
		}
		var paid_orb: int = qs2._pay_player_cash(f2.player, q_orb, 500, "quest_reward", true)
		assert_eq(paid_orb, 70, "QuestService orphaned board drew 40 from pool surplus + 30 from stash")
		assert_true((f2.money as MoneyLedger).balance("pool:s1") >= floor_v - 1e-6, "Orphaned board respected pool floor")
		var chk_orb: Dictionary = (f2.money as MoneyLedger).season_check()
		assert_near(float(chk_orb.minted), 0.0, 1e-9, "Orphaned board minted 0")
		assert_true(absf(float(chk_orb.gap)) < 1e-5, "Orphaned board |gap| < 1e-5")

	# 3. Market._book_trade (shop_sell), Market._fence_pool_cap_status / fence_item, and MarketPavilion pawn_item.
	var f_mkt: Dictionary = _make_market_fixture(2100.0, 500.0, 2000.0)
	var db_m: WorldDB = f_mkt.db
	var pl_m: Character = f_mkt.player
	var mon_m: MoneyLedger = f_mkt.money
	var mkt := Market.new(f_mkt.gd, db_m, ItemFactory.new(f_mkt.gd))
	var moved_sell: int = mkt._book_trade(
		pl_m, {"market": f_mkt.mid, "region": "r1", "place": "pl1", "k": "", "good": "", "raw": false}, 500.0, 500, false
	)
	assert_eq(moved_sell, 100, "Market shop_sell capped strictly at pool surplus (2100 - 2000 = 100)")
	assert_near(mon_m.balance("pool:s1"), 2000.0, 1e-6, "Market shop_sell never dipped below pool_reserve_floor")
	assert_true(absf(float(mon_m.season_check().gap)) < 1e-5, "Market shop_sell |gap| < 1e-5")

	# Black market fence cap status reflects pool_reserve_floor.
	var f_bm: Dictionary = _make_market_fixture(2080.0, 0.0, 2000.0)
	var mkt_bm := Market.new(f_bm.gd, f_bm.db, ItemFactory.new(f_bm.gd))
	var cap_st: Dictionary = mkt_bm._fence_pool_cap_status("pool:s1", 2080, {"fence_pool_cap_frac": 0.25})
	assert_eq(int(cap_st.avail), 80, "Black market fence avail respects pool_reserve_floor (2080 - 2000 = 80)")

	# Pavilion pawn_quote & pawn_item respect pool_reserve_floor.
	var f_pav: Dictionary = _make_market_fixture(2060.0, 0.0, 2000.0)
	var db_p: WorldDB = f_pav.db
	var pl_p: Character = f_pav.player
	var mon_p: MoneyLedger = f_pav.money
	var it_fac := ItemFactory.new(f_pav.gd)
	var art_item: Dictionary = {
		"id": "it_pav_1",
		"name": "Thanh Phong Kiếm",
		"kind": "artifact",
		"tier": 2,
		"rarity": 3,
		"value": 1000,
		"owner_id": pl_p.id,
	}
	db_p.put("items", art_item)
	var pq: Dictionary = _MarketPavilion.pawn_quote(f_pav.gd, db_p, pl_p, "pl1", "it_pav_1", null, it_fac)
	assert_true(bool(pq.ok), "Pavilion pawn quote succeeds with surplus above floor")
	assert_eq(int(pq.pool_avail), 60, "Pavilion pawn_quote pool_avail = 2060 - 2000 = 60")
	assert_true(int(pq.capped_offer) <= 60, "Pavilion pawn_quote capped_offer <= 60")
	var pres: Dictionary = _MarketPavilion.pawn_item(
		f_pav.gd, db_p, pl_p, "pl1", "it_pav_1", 1205, {"confirm_shortfall": true, "confirm_unique": true}, 0
	)
	assert_true(bool(pres.ok), "Pavilion pawn_item executes cleanly")
	assert_true(int(pres.paid) <= 60, "Pavilion pawn_item paid <= 60")
	assert_true(mon_p.balance("pool:s1") >= 2000.0 - 1e-6, "Pavilion pawn_item respected pool_reserve_floor")
	assert_true(absf(float(mon_p.season_check().gap)) < 1e-5, "Pavilion pawn_item |gap| < 1e-5")


func _build_ht_test_world(gd: GameData, n_living_ht: int, n_na_candidates: int, bypass_caps: bool, include_player_na: bool) -> Dictionary:
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "year": 1220, "season": 0, "seed": "777"})
	if bypass_caps:
		db.put("world", {"id": "w_storyteller_rules", "bypass_caps": true})
	var rid: String = db.add("regions", {"name": "Trung Vực", "places": []})
	var pid: String = db.add("places", {
		"name": "Thiên Đạo Thành",
		"type": "thanh",
		"kind": "city",
		"region_id": rid,
		"density": 1.2,
		"danger": 1,
		"market": true,
		"bounties": false,
		"links": [],
		"sect_id": "",
	})
	db.get_record("regions", rid).places.append(pid)

	var max_st_na: int = gd.stage_count(3) - 1
	var lv_na: int = Ladder.stage_first_level(gd, 3, max_st_na)
	var lv_ht: int = Ladder.stage_first_level(gd, 4, 0)

	if include_player_na:
		db.put("people", {
			"id": "p_player",
			"name": "Player NA",
			"alive": true,
			"is_player": true,
			"is_beast": false,
			"realm_index": 3,
			"stage": max_st_na,
			"level": lv_na,
			"age": 300.0,
			"location_id": pid,
			"sect_id": "",
			"bt_fate": {"realm": 3, "ok": true},
			"linh_can": {"elements": {"kim": 80}},
		})

	for i in n_living_ht:
		db.put("people", {
			"id": "p_ht_%03d" % i,
			"name": "HT Elder %d" % i,
			"alive": true,
			"is_player": false,
			"is_beast": false,
			"realm_index": 4,
			"stage": 0,
			"level": lv_ht,
			"age": 500.0,
			"location_id": pid,
			"sect_id": "",
			"linh_can": {"elements": {"kim": 80}},
		})

	for j in n_na_candidates:
		db.put("people", {
			"id": "p_na_%03d" % j,
			"name": "NA Peak %d" % j,
			"alive": true,
			"is_player": false,
			"is_beast": false,
			"realm_index": 3,
			"stage": max_st_na,
			"level": lv_na,
			"age": 250.0,
			"location_id": pid,
			"sect_id": "",
			"bt_fate": {"realm": 3, "ok": true},
			"linh_can": {"elements": {"kim": 80}},
		})

	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	var ticker := WorldTicker.new(gd, db, builds)
	return {"db": db, "ticker": ticker}


func _count_na_breakthroughs(db: WorldDB, n_na: int) -> int:
	var c: int = 0
	for j in n_na:
		var rec: Dictionary = db.peek_record("people", "p_na_%03d" % j)
		if int(rec.get("realm_index", 0)) >= 4:
			c += 1
	return c


func test_ht_dampener_formula_b2_multipliers_player_exempt_and_native_parity() -> void:
	# 1. Exact Formula B2 multipliers at n = 0..10 and bypass_caps = true.
	assert_near(_WorldTickerS2.ht_breakthrough_dampener(0, false), 1.0, 1e-12, "n=0 -> 1.0")
	assert_near(_WorldTickerS2.ht_breakthrough_dampener(4, false), 1.0, 1e-12, "n=4 -> 1.0")
	assert_near(_WorldTickerS2.ht_breakthrough_dampener(5, false), 0.35, 1e-12, "n=5 -> 0.35")
	assert_near(_WorldTickerS2.ht_breakthrough_dampener(6, false), 0.10, 1e-12, "n=6 -> 0.10")
	assert_near(_WorldTickerS2.ht_breakthrough_dampener(7, false), 0.025, 1e-12, "n=7 -> 0.025")
	assert_near(_WorldTickerS2.ht_breakthrough_dampener(8, false), 0.01, 1e-12, "n=8 -> 0.01 floor")
	assert_near(_WorldTickerS2.ht_breakthrough_dampener(12, false), 0.01, 1e-12, "n=12 -> 0.01 floor")
	for n_bp in [5, 6, 7, 8]:
		assert_near(_WorldTickerS2.ht_breakthrough_dampener(n_bp, true), 1.0, 1e-12, "bypass_caps=true n=%d -> 1.0" % n_bp)

	# 2. Live S2 tick parity (Native vs GDScript) + dampening behavior + bypass_caps + player exemption.
	var gd_clone: GameData = TestFixtures.clone_game_data(["world_generation", "combat_rankings", "character_edges"])
	gd_clone.file("world_generation")["people"]["world_cultivators"] = 0
	gd_clone.file("world_generation")["people"]["world_cultivators_min"] = 0
	gd_clone.file("world_generation")["tick"]["event_chance_per_season"] = 0.0
	gd_clone.file("combat_rankings")["enabled"] = false
	gd_clone.file("character_edges")["npc"]["fated_breakthrough_per_season"] = 0.40
	gd_clone.setup(gd_clone.registry)
	gd_clone.freeze()

	var n_cands: int = 80
	var bt_counts := {}
	for case_cfg in [
		{"name": "ht4", "ht": 4, "bypass": false},
		{"name": "ht6", "ht": 6, "bypass": false},
		{"name": "ht6_bypass", "ht": 6, "bypass": true},
	]:
		var cname: String = str(case_cfg.name)
		var bt_by_mode := {}
		var rng_by_mode := {}
		for force_gd in [false, true]:
			_WorldSimBackend.force_gdscript = force_gd
			var w: Dictionary = _build_ht_test_world(gd_clone, int(case_cfg.ht), n_cands, bool(case_cfg.bypass), true)
			var r := rng(424242)
			(w.ticker as WorldTicker).tick(r, 1220, 1)
			bt_by_mode[force_gd] = _count_na_breakthroughs(w.db as WorldDB, n_cands)
			rng_by_mode[force_gd] = r.state
			# Player exemption: player NA record untouched by S2 regardless of living_ht.
			var pl_rec: Dictionary = (w.db as WorldDB).peek_record("people", "p_player")
			assert_eq(int(pl_rec.get("realm_index", -1)), 3, "%s (gd=%s): player NA untouched by S2" % [cname, str(force_gd)])
			assert_near(float(pl_rec.get("age", 0.0)), 300.0, 1e-9, "%s (gd=%s): player age untouched" % [cname, str(force_gd)])
		assert_eq(bt_by_mode[false], bt_by_mode[true], "%s: Native vs GDScript breakthrough count bit-identical" % cname)
		assert_eq(rng_by_mode[false], rng_by_mode[true], "%s: Native vs GDScript RNG state bit-identical" % cname)
		bt_counts[cname] = int(bt_by_mode[false])

	assert_true(
		int(bt_counts["ht6"]) < int(bt_counts["ht4"]),
		"living_ht=6 (%d) damped strongly below living_ht=4 (%d)" % [int(bt_counts["ht6"]), int(bt_counts["ht4"])]
	)
	assert_true(
		int(bt_counts["ht6"]) < int(bt_counts["ht6_bypass"]),
		"living_ht=6 (%d) damped vs bypass_caps=true (%d)" % [int(bt_counts["ht6"]), int(bt_counts["ht6_bypass"])]
	)
	assert_true(
		int(bt_counts["ht6_bypass"]) >= 20,
		"bypass_caps=true restores undamped ~40%% breakthrough rate (%d / %d)" % [int(bt_counts["ht6_bypass"]), n_cands]
	)


func test_ht_dampener_shipped_config_strictly_monotone_and_native_parity() -> void:
	# Exercises the SHIPPED world_generation.json knobs (ht_damp_at_5 = 0.001, ht_damp_at_6 = 0.0002)
	# across n = 4..10 to assert strict non-increasing monotonicity (d(n+1) <= d(n)) and exact
	# Native <-> GDScript bit-identical S2 parity at n = 5, 6, 7, 8, 9, 10.
	var gd_shipped: GameData = game_data()
	var tick_cfg: Dictionary = gd_shipped.world_gen().get("tick", {}) as Dictionary
	var d5: float = float(tick_cfg.get("ht_damp_at_5", -1.0))
	var d6: float = float(tick_cfg.get("ht_damp_at_6", -1.0))
	assert_near(d5, 0.001, 1e-12, "shipped world_generation.json ht_damp_at_5 == 0.001")
	assert_near(d6, 0.0002, 1e-12, "shipped world_generation.json ht_damp_at_6 == 0.0002")

	var prev_v: float = INF
	for n in range(4, 11):
		var cur_v: float = _WorldTickerS2.ht_breakthrough_dampener(n, false, d5, d6)
		assert_true(cur_v >= 0.0 and cur_v <= 1.0, "shipped n=%d dampener in [0, 1] (got %s)" % [n, str(cur_v)])
		assert_true(
			cur_v <= prev_v + 1e-15,
			"shipped HT dampener strictly monotone: d(%d)=%.8f <= d(%d)=%.8f" % [n, cur_v, n - 1, prev_v]
		)
		prev_v = cur_v
	assert_near(_WorldTickerS2.ht_breakthrough_dampener(4, false, d5, d6), 1.0, 1e-12, "shipped n=4 -> 1.0")
	assert_near(_WorldTickerS2.ht_breakthrough_dampener(5, false, d5, d6), 0.001, 1e-12, "shipped n=5 -> 0.001")
	assert_near(_WorldTickerS2.ht_breakthrough_dampener(6, false, d5, d6), 0.0002, 1e-12, "shipped n=6 -> 0.0002")
	assert_near(_WorldTickerS2.ht_breakthrough_dampener(7, false, d5, d6), 0.00005, 1e-12, "shipped n=7 -> 0.00005")
	assert_near(_WorldTickerS2.ht_breakthrough_dampener(8, false, d5, d6), 0.00002, 1e-12, "shipped n=8 -> 0.00002 floor")
	assert_near(_WorldTickerS2.ht_breakthrough_dampener(10, false, d5, d6), 0.00002, 1e-12, "shipped n=10 -> 0.00002 floor")

	# Live S2 Native <-> GDScript bit-identical parity at n = 5, 6, 7, 8, 9, 10 using shipped knobs
	# and fated_breakthrough_per_season = 1.0 so the exact dampener threshold drives breakthroughs.
	var gd_clone: GameData = TestFixtures.clone_game_data(["world_generation", "combat_rankings", "character_edges"])
	gd_clone.file("world_generation")["people"]["world_cultivators"] = 0
	gd_clone.file("world_generation")["people"]["world_cultivators_min"] = 0
	gd_clone.file("world_generation")["tick"]["event_chance_per_season"] = 0.0
	gd_clone.file("combat_rankings")["enabled"] = false
	gd_clone.file("character_edges")["npc"]["fated_breakthrough_per_season"] = 1.0
	gd_clone.setup(gd_clone.registry)
	gd_clone.freeze()

	var n_cands: int = 200
	for n_ht in [4, 5, 6, 7, 8, 9, 10]:
		var bt_by_mode := {}
		var rng_by_mode := {}
		var hash_by_mode := {}
		for force_gd in [false, true]:
			_WorldSimBackend.force_gdscript = force_gd
			var w: Dictionary = _build_ht_test_world(gd_clone, n_ht, n_cands, false, false)
			var r := rng(880000 + n_ht)
			(w.ticker as WorldTicker).tick(r, 1220, 1)
			bt_by_mode[force_gd] = _count_na_breakthroughs(w.db as WorldDB, n_cands)
			rng_by_mode[force_gd] = r.state
			hash_by_mode[force_gd] = WorldTicker.sim_projection_hash(w.db as WorldDB)
		assert_eq(bt_by_mode[false], bt_by_mode[true], "shipped n=%d: Native == GDScript breakthrough count" % n_ht)
		assert_eq(rng_by_mode[false], rng_by_mode[true], "shipped n=%d: Native == GDScript RNG state" % n_ht)
		assert_eq(hash_by_mode[false], hash_by_mode[true], "shipped n=%d: Native == GDScript sim_projection_hash" % n_ht)
		if n_ht >= 7:
			# With fated_bt_p = 1.0 and d(7) = 0.00005 (not old 0.01!), expected breakthroughs over 200 cands is 0.01 (vs ~2.0 under old bug).
			assert_true(
				int(bt_by_mode[false]) <= 1,
				"shipped n=%d: monotone floor keeps breakthroughs suppressed (%d / %d)" % [n_ht, int(bt_by_mode[false]), n_cands]
			)


func test_s83_coloc_native_elo_offload_parity_when_ratings_on() -> void:
	# Verifies S8.3 NpcAgencyEngine + agency_resolve_coloc_chunk stays on the native path when ratings=on
	# and matches forced GDScript bit-for-bit across 6 seasons.
	var gd: GameData = game_data()
	var base_db: WorldDB = cached_world(101)
	var snap: Dictionary = base_db.to_dict(false)

	var digests := {}
	var ev_counts := {}
	var duel_counts := {}
	for force_gd in [false, true]:
		_WorldSimBackend.force_gdscript = force_gd
		_WorldSimBackend.clear_caches()
		var db: WorldDB = WorldDB.from_dict(snap, true, true)
		var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
		var ratings := RatingService.new(gd, db)
		ratings.sheet_fn = builds.sheet_of
		var ticker := WorldTicker.new(gd, db, builds)
		ticker.ratings = ratings
		var r := rng(10101)
		var tot_duels: int = 0
		var tot_evs: int = 0
		for si in 6:
			var yr: int = 1201 + int(si / 4)
			var sea: int = si % 4
			var abs_s: int = yr * 4 + sea
			var td: Dictionary = NpcAgencyEngine.tick_season(
				db, gd, abs_s, 101, {"year": yr, "season": sea, "ticker": ticker, "ratings": ratings}
			)
			tot_duels += int(td.get("duels", 0))
			tot_evs += int(Array(td.get("event_ids", [])).size())
		duel_counts[force_gd] = tot_duels
		ev_counts[force_gd] = tot_evs
		digests[force_gd] = WorldTicker.sim_projection_hash(db)

	assert_eq(duel_counts[false], duel_counts[true], "S8.3 ratings=on duel count Native == GDScript")
	assert_eq(ev_counts[false], ev_counts[true], "S8.3 ratings=on event count Native == GDScript")
	assert_eq(digests[false], digests[true], "S8.3 ratings=on sim_projection_hash Native == GDScript bit-identical")
