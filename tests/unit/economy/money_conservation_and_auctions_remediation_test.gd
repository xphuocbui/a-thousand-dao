extends DaoTestSuite
## Story 005 AC-1 & AC-3: WorldMoney._heads_draw() dirty-purse sync, MoneyLedger.pay_out() self-transfer
## conservation, MoneyLedger batch *_npcs dirty-purse sync, and MarketAuctions ItemFactory Phù Bảo creation.

const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")


func _mark_dirty_purse(db: WorldDB, pid: String, buffered_val: float) -> void:
	db.ensure_person_slots()
	var sl: int = int(db._person_slot[pid])
	var pbuf: PackedFloat64Array = db._purse_buf
	pbuf[sl] = buffered_val
	db._purse_buf = pbuf
	var pdirty: PackedByteArray = db._purse_dirty
	pdirty[sl] = 1
	db._purse_dirty = pdirty
	db._any_purse_dirty = true


func test_world_money_heads_draw_direct_and_deferred_dirty_purse_sync() -> void:
	var gd := game_data()

	# 1. Direct _heads_draw() path (deferred_pays = null)
	var db := WorldDB.new()
	db.put("places", {"id": "l1", "name": "Peak", "region_id": "r1"})
	db.put("sects", {"id": "s1", "kind": "great", "status": "active", "treasury": 50000.0, "leader_id": "head1", "dials": {"tax": 2, "war_readiness": 2, "recruitment": 2, "openness": 2, "expansion": 2}})
	db.put("people", {"id": "head1", "name": "Head", "alive": true, "realm_index": 2, "sect_id": "s1", "sect_rank": "tong_chu", "linh_thach": 100.0})
	_mark_dirty_purse(db, "head1", 500.0)

	var money := MoneyLedger.new(db)
	money.open_season()
	var paid: float = WorldMoney._heads_draw(gd, db, money)
	assert_true(paid > 0.0, "sect head drew positive pay")
	db.flush_all_purses()

	var head_rec: Dictionary = db.get_record("people", "head1")
	assert_near(float(head_rec.get("linh_thach", 0.0)), 500.0 + paid, 1e-6, "direct _heads_draw adds paid on top of dirty-buffer balance and survives flush")
	assert_near(float(money.season_check().gap), 0.0, 1e-6, "direct _heads_draw conservation gap == 0.0")

	# 2. Deferred path (deferred_pays is Array, mirroring WorldMoney.season fused_only + L266-269)
	var db2 := WorldDB.new()
	db2.put("places", {"id": "l1", "name": "Peak", "region_id": "r1"})
	db2.put("sects", {"id": "s1", "kind": "great", "status": "active", "treasury": 50000.0, "leader_id": "head2", "dials": {"tax": 2, "war_readiness": 2, "recruitment": 2, "openness": 2, "expansion": 2}})
	db2.put("people", {"id": "head2", "name": "Head2", "alive": true, "realm_index": 2, "sect_id": "s1", "sect_rank": "tong_chu", "linh_thach": 100.0})
	_mark_dirty_purse(db2, "head2", 800.0)

	var money2 := MoneyLedger.new(db2)
	money2.open_season()
	var deferred: Array = []
	var paid2: float = WorldMoney._heads_draw(gd, db2, money2, deferred)
	assert_eq(deferred.size(), 1, "deferred pay recorded")
	for hp in deferred:
		var hr: Dictionary = hp[0]
		var hid: String = str(hr.get("id", ""))
		if hid != "":
			db2.sync_purse(hid)
			hr = db2.get_record("people", hid)
		hr["linh_thach"] = float(hr.get("linh_thach", 0.0)) + float(hp[1])
	db2.flush_all_purses()

	var head2_rec: Dictionary = db2.get_record("people", "head2")
	assert_near(float(head2_rec.get("linh_thach", 0.0)), 800.0 + paid2, 1e-6, "deferred _heads_draw retains dirty balance + paid after flush")
	assert_near(float(money2.season_check().gap), 0.0, 1e-6, "deferred _heads_draw conservation gap == 0.0")


func test_money_ledger_pay_out_self_transfer_preserves_stones() -> void:
	var db := WorldDB.new()
	db.put("sects", {"id": "s1", "kind": "great", "status": "active", "treasury": 100.0})
	db.put("people", {"id": "p1", "alive": true, "linh_thach": 10.0})
	var money := MoneyLedger.new(db)
	money.open_season()

	var moved: float = money.pay_out("sect:s1", [["sect:s1", 40.0], ["npc:p1", 30.0]], "stipend")
	assert_near(moved, 30.0, 1e-9, "self-transfer skipped; only p1 transfer counted")
	assert_near(money.balance("sect:s1"), 70.0, 1e-9, "s1 loses only the 30 paid to p1")
	assert_near(money.balance("npc:p1"), 40.0, 1e-9, "p1 receives 30")
	assert_near(float(money.season_check().gap), 0.0, 1e-9, "pay_out self-transfer destroys 0 stones")

	# Property check mixing self-transfers and multi-recipient payouts
	var r := rng(20261204)
	var holders := ["sect:s1", "npc:p1", "pool:s1"]
	for season_i in 20:
		money.open_season()
		for _k in 15:
			var from_h: String = holders[r.randi() % holders.size()]
			var pays: Array = []
			for _j in 4:
				pays.append([holders[r.randi() % holders.size()], r.randf_range(0.0, 50.0)])
			money.pay_out(from_h, pays, "prop_pay_out")
		assert_near(float(money.season_check().gap), 0.0, 1e-6, "property season %d: pay_out gap == 0.0" % season_i)


func test_money_ledger_batch_npc_helpers_sync_dirty_purses() -> void:
	var db := WorldDB.new()
	db.put("sects", {"id": "s1", "kind": "great", "status": "active", "treasury": 1000.0})
	var p1 := {"id": "p1", "alive": true, "linh_thach": 10.0}
	var p2 := {"id": "p2", "alive": true, "linh_thach": 20.0}
	db.put("people", p1)
	db.put("people", p2)

	var money := MoneyLedger.new(db)

	# 1. pay_out_npcs with dirty purses
	_mark_dirty_purse(db, "p1", 200.0)
	_mark_dirty_purse(db, "p2", 300.0)
	money.open_season()
	var paid: float = money.pay_out_npcs("sect:s1", [p1, p2], PackedFloat64Array([25.0, 50.0]), "mission")
	assert_near(paid, 75.0, 1e-9, "pay_out_npcs paid 75")
	db.flush_all_purses()
	assert_near(float(p1.linh_thach), 225.0, 1e-9, "p1 reflects dirty buffer + 25 after flush")
	assert_near(float(p2.linh_thach), 350.0, 1e-9, "p2 reflects dirty buffer + 50 after flush")
	assert_near(float(money.season_check().gap), 0.0, 1e-6, "pay_out_npcs dirty-purse gap == 0.0")

	# 2. collect_in_npcs with dirty purses
	_mark_dirty_purse(db, "p1", 500.0)
	_mark_dirty_purse(db, "p2", 40.0)
	money.open_season()
	var collected: float = money.collect_in_npcs([p1, p2], PackedFloat64Array([100.0, 100.0]), "sect:s1", "tax")
	assert_near(collected, 140.0, 1e-9, "collect_in_npcs collected 100 from p1 + 40 from p2 dirty buffer")
	db.flush_all_purses()
	assert_near(float(p1.linh_thach), 400.0, 1e-9, "p1 retains 400 after flush")
	assert_near(float(p2.linh_thach), 0.0, 1e-9, "p2 drained cleanly to 0 after flush")
	assert_near(float(money.season_check().gap), 0.0, 1e-6, "collect_in_npcs dirty-purse gap == 0.0")

	# 3. burn_many_npcs with dirty purses
	_mark_dirty_purse(db, "p1", 150.0)
	_mark_dirty_purse(db, "p2", 60.0)
	money.open_season()
	var burned: float = money.burn_many_npcs([p1, p2], PackedFloat64Array([50.0, 100.0]), "abode")
	assert_near(burned, 110.0, 1e-9, "burn_many_npcs burned 50 + 60 from dirty buffers")
	db.flush_all_purses()
	assert_near(float(p1.linh_thach), 100.0, 1e-9, "p1 retains 100 after flush")
	assert_near(float(p2.linh_thach), 0.0, 1e-9, "p2 retains 0 after flush")
	assert_near(float(money.season_check().gap), 0.0, 1e-6, "burn_many_npcs dirty-purse gap == 0.0")


func test_market_auctions_phu_bao_lot_uses_item_factory_canonical_fields() -> void:
	var base: GameData = game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	var econ_copy: Dictionary = base.file("economy").duplicate(true)
	var auc_copy: Dictionary = econ_copy["auction"]
	auc_copy["house_category_weights"] = {"phu_bao": 1.0}
	files_copy["economy"] = econ_copy
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))

	var items := ItemFactory.new(gd)
	var house_pools: Dictionary = _MarketAuctions._house_pool_for(gd, items)
	var pb_cfg: Dictionary = gd.file("crafting_talismans").get("phu_bao", {})
	var expected_l4: int = int(pb_cfg.get("default_loot_l4_pts", 15))
	var r := rng(778899)

	var seen_t2 := false
	var seen_t3 := false
	for _i in 24:
		var is_gs: bool = (_i >= 4)
		var pb: Dictionary = _MarketAuctions._spawn_house_lot_item(gd, items, r, is_gs, house_pools)
		assert_eq(str(pb.get("kind", "")), "talisman", "kind is talisman")
		assert_true(bool(pb.get("is_phu_bao", false)), "is_phu_bao flag set")
		assert_true(pb.has("v_q0") and int(pb.get("v_q0", 0)) > 0, "canonical v_q0 populated")
		assert_true(pb.has("sealed_l4_pts"), "canonical sealed_l4_pts populated")
		assert_eq(int(pb.get("sealed_l4_pts", -1)), expected_l4, "sealed_l4_pts matches crafting_talismans.json")
		assert_true(pb.has("blind_auto_arm") and bool(pb.get("blind_auto_arm", false)), "canonical blind_auto_arm == true")
		assert_true(pb.has("default_guard") and str(pb.get("default_guard", "")) != "", "canonical default_guard populated")
		assert_true(pb.has("bound") and not bool(pb.get("bound", true)), "canonical bound == false")
		assert_true(pb.has("quality") and int(pb.get("quality", -1)) == 0, "canonical quality == 0")
		assert_true(pb.has("origin_market") and str(pb.get("origin_market", "x")) == "", "canonical origin_market present")
		assert_eq(int(pb.get("value", 0)), items.phu_bao_value(pb), "value matches ItemFactory.phu_bao_value()")
		assert_eq(int(pb.get("value", 0)), int(pb.get("v_q0", 0)), "full-charge value equals v_q0")
		var t: int = int(pb.get("tier", 0))
		if t == 2:
			seen_t2 = true
			assert_eq(int(pb.get("value", 0)), 6300, "T2 value from crafting_talismans.json (60 * 35 * 3 = 6300, not 1800)")
		elif t == 3:
			seen_t3 = true
			assert_eq(int(pb.get("value", 0)), 36000, "T3 value from crafting_talismans.json (60 * 200 * 3 = 36000, not 9000)")
	assert_true(seen_t2 and seen_t3, "both T2 and T3 Phù Bảo lots exercised")


func test_market_auctions_formula_f8_keyed_index_schedule_and_uniform_spread() -> void:
	# Exact keyed_index("auc_sched:%s" % place_id, m) parity and next_fire_season consistency.
	for m in [1, 8, 16]:
		for i in 32:
			var pid: String = "venue_%02d" % i
			var phase: int = RngUtils.keyed_index("auc_sched:%s" % pid, m)
			assert_true(phase >= 0 and phase < m, "keyed_index phase in [0, m)")
			var hits: int = 0
			var first_fire: int = -1
			for offset in m:
				var s_abs: int = 4800 + offset
				var expected: bool = posmod(s_abs + phase, m) == 0
				var actual: bool = _MarketAuctions.is_scheduled_season(pid, s_abs, m)
				assert_eq(actual, expected, "is_scheduled_season matches keyed_index for %s mod %d at %d" % [pid, m, s_abs])
				if actual:
					hits += 1
					if first_fire == -1:
						first_fire = s_abs
			assert_eq(hits, 1, "venue %s fires once per %d-season cycle" % [pid, m])
			assert_eq(_MarketAuctions.next_fire_season(pid, 4800, m), first_fire, "next_fire_season from cycle start")
			assert_eq(_MarketAuctions.next_fire_season(pid, first_fire, m), first_fire, "next_fire_season on fire season returns self")
			assert_eq(_MarketAuctions.next_fire_season(pid, first_fire + 1, m), first_fire + m, "next_fire_season after fire returns next cycle")

	# Uniform mod-16 spread across 256 synthetic venues: all 16 residues covered without power-of-two bias.
	var counts: Array[int] = []
	counts.resize(16)
	counts.fill(0)
	for i in 256:
		var pid: String = "place_syn_%d" % i
		var nf: int = _MarketAuctions.next_fire_season(pid, 0, 16)
		counts[nf % 16] += 1
	var min_c: int = 256
	var max_c: int = 0
	for r_i in 16:
		min_c = mini(min_c, counts[r_i])
		max_c = maxi(max_c, counts[r_i])
		assert_true(counts[r_i] > 0, "residue %d covered across 256 venues (got %d)" % [r_i, counts[r_i]])
	assert_true(min_c >= 6 and max_c <= 30, "mod-16 phase spread stays reasonably uniform (min=%d, max=%d)" % [min_c, max_c])

	# Verify _Pool.place_cache_venue_hashes / tick_world_season honors keyed_index phase.
	var gd: GameData = game_data()
	var db := WorldDB.new()
	db.put("sects", {"id": "s_hold", "kind": "great", "status": "active", "treasury": 10000.0})
	db.put("regions", {"id": "r1", "name": "R1", "places": ["p_test_a"], "price_index": {}})
	db.put("places", {"id": "p_test_a", "name": "Test City", "kind": "city", "market": true, "region_id": "r1", "holder": "s_hold"})
	db.put(WorldEconomy.TABLE, {"id": WorldEconomy.market_id("s_hold"), "sect_id": "s_hold", "regions": {"r1": {}}, "classes": {}, "crafted": {}, "player": {}})
	_MarketAuctions.clear_caches()
	var target_fire: int = _MarketAuctions.next_fire_season("p_test_a", 404, 16)
	var announce_s_abs: int = target_fire - 4
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var ann_year: int = announce_s_abs / spy
	var ann_season: int = announce_s_abs % spy
	_MarketAuctions.tick_world_season(gd, db, null, ann_year, ann_season, 12345, "")
	assert_eq(db.count(_MarketAuctions.TABLE), 1, "tick_world_season announces p_test_a at target_fire - 4 matching keyed_index")
	_MarketAuctions.clear_caches()
