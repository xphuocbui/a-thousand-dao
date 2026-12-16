extends DaoTestSuite
## M1 Market Economy Story 007 (m1-mk-007):
## Unified `_workshop_fuel()` Order (`W3`) & Formula H `|gap| == 0` Conservation Property Test.
##
## Covers:
## - AC-1: Deterministic `_workshop_fuel()` execution strictly after `_baskets` / `_stipends_commons_baskets`
##         and strictly before `_market_income`, iterating markets in sorted `market_id` order and burning
##         `alchemy -> artifact -> talisman` via `MoneyLedger.burn("pool:" + m.sect_id, clamped, "burn_craft")`,
##         `AC-RE-29` pool clamping (100 vs 60/50/40 -> 60/40/0, pool == 0.0), zero-pool & shuffled-market
##         edge cases, and bit-identical fused vs unfused parity.
## - AC-2: 50 fixed-seed randomized multi-season conservation property test exercising Tier-1 buy_bulk/sell_bulk,
##         Phù Bảo collector resale, Pavilion Pawn/Showcase, Direct NPC Barter, multi-lot Periodic Auctions
##         (with `auction_fee_income` reset in `_mines()`), unified `_workshop_fuel()`, player abode/craft burns,
##         NPC beast upkeep (`burn_many(..., "craft_fuel")`), sect works upkeep, and simultaneous player/NPC deaths
##         with pending auction escrow + Claim Box items under `_workshop_fuel()` pool exhaustion, verifying
##         `MoneyLedger.reconcile()` `|gap| < 1e-6`, 0 negative balances, and `m["pool_start_of_season"]` refresh.
## - AC-3: 5,000-cultivator continent benchmark verifying `_workshop_fuel()` `< 0.5 ms` mean and total `S7`
##         (`WorldEconomy.season` + `WorldMoney.season` + scheduled auction check) `<= 8.0 ms` mean, plus
##         zero-volume short-circuit with zero `MoneyLedger` writes.

const _MarketAppraisal := preload("res://src/gameplay/economy/market_appraisal.gd")
const _MarketPavilion := preload("res://src/gameplay/economy/market_pavilion.gd")
const _MarketBarter := preload("res://src/gameplay/economy/market_barter.gd")
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")


func _make_w3_fixture(pool_init: float, demands_60_50_40: bool = true) -> Dictionary:
	var gd := game_data()
	var db := WorldDB.new()
	db.put("sects", {
		"id": "s1",
		"name": "Thanh Vân Tông",
		"kind": "great",
		"status": "active",
		"state": "steady",
		"treasury": 50000.0,
		"cash_costs": 0.0,
		"hq_place_id": "pl1",
		"levels": {"holdings": 0, "trade": 0, "military": 0, "institutions": 0},
		"dials": {"tax": 2, "openness": 3},
		"regions": ["r1"],
	})
	db.put("regions", {
		"id": "r1",
		"name": "Vùng 1",
		"holder": "s1",
		"places": ["pl1"],
		"price_index": {},
		"production_value": {},
		"halls": {},
	})
	db.put("places", {
		"id": "pl1",
		"name": "Thanh Vân Thành",
		"kind": "great_seat",
		"market": true,
		"region_id": "r1",
		"holder": "s1",
		"sect_id": "s1",
		"tile": [10, 10],
	})
	# Two loose Core Formation (realm 2) cultivators with purse = reserve(1200) + basket(50) = 1250 each.
	# Starting pool is pool_init (0.0 in the ordering proof): commons missions pay 0, then _baskets collects
	# exact 2 * 50.0 = 100.0 into pool:s1 with 0 stone burn.
	for i in 2:
		db.put("people", {
			"id": "npc_%d" % i,
			"name": "Tu Sĩ %d" % i,
			"alive": true,
			"is_player": false,
			"is_beast": false,
			"realm_index": 2,
			"location_id": "pl1",
			"sect_id": "",
			"linh_thach": 1250.0,
		})
	var crafted: Dictionary = {}
	if demands_60_50_40:
		# Exact demands (60.0 / 50.0 / 40.0) scaled to live shipped rates in JSON:
		var alch_r: float = float(gd.file("items_recipes").get("alchemy", {}).get("fuel_frac", 0.05))
		var art_r: float = float(gd.file("crafting_refining").get("base_fuel_rate", 0.85))
		var tal_r: float = float(gd.file("crafting_talismans").get("ink_frac", 0.44))
		crafted = {
			"pill1": {"kind": "pill", "tier": 1, "p": 1.0, "out": 60.0 * 0.80 / maxf(alch_r, 1e-6), "ps_at": 0.80},
			"artifact2": {"kind": "artifact", "tier": 2, "p": 1.0, "out": 50.0 * 0.85 / maxf(art_r, 1e-6), "ps_at": 0.85},
			"talisman1": {"kind": "talisman", "tier": 1, "p": 1.0, "out": 40.0 * 0.80 / maxf(tal_r, 1e-6), "ps_at": 0.80},
		}
	db.put(WorldEconomy.TABLE, {
		"id": "mk:s1",
		"sect_id": "s1",
		"hub_place_id": "pl1",
		"primary_market_place_id": "pl1",
		"classes": {},
		"crafted": crafted,
		"regions": {"r1": {"d": 0.0, "acc": 1.0}},
		"fill": [1.0, 1.0, 1.0, 1.0, 1.0],
		"turnover": 0.0,
		"turnover_player": 0.0,
		"pool_start_of_season": pool_init,
	})
	db.put(MoneyLedger.TABLE, {"id": "pool:s1", "balance": pool_init})
	db.put(MoneyLedger.TABLE, {"id": "stash:s1", "balance": 0.0})
	var money := MoneyLedger.new(db)
	money.open_season()
	return {"gd": gd, "db": db, "money": money}


func _build_soa_fused_idx(db: WorldDB) -> Dictionary:
	var markets: Array = WorldEconomy._sorted_markets(db)
	var place_region: Dictionary = WorldEconomy.place_region_map(db)
	var sect_ids := PackedStringArray()
	var sid_to_idx: Dictionary = {}
	for s in db.all("sects"):
		if str(s.get("status", "")) == "active":
			sid_to_idx[str(s.id)] = sect_ids.size()
			sect_ids.append(str(s.id))
	var reg_ids := PackedStringArray()
	var rid_to_idx: Dictionary = {}
	for m in markets:
		for rid_m in m.regions:
			var r_s: String = str(rid_m)
			if not rid_to_idx.has(r_s):
				rid_to_idx[r_s] = reg_ids.size()
				reg_ids.append(r_s)
	var soa_recs: Array = []
	var soa_rl := PackedInt32Array()
	var soa_sect := PackedInt32Array()
	var soa_reg := PackedInt32Array()
	var heads_by_region: Dictionary = {}
	var nonplayer_heads: Dictionary = {}
	var sect_realm_counts: Dictionary = {}
	for p in db.living_raw():
		if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)):
			continue
		var rl: int = clampi(int(p.get("realm_index", 0)), 0, 4)
		var rid: String = str(place_region.get(str(p.get("location_id", "")), ""))
		if rid != "":
			if not heads_by_region.has(rid):
				heads_by_region[rid] = [0, 0, 0, 0, 0]
			heads_by_region[rid][rl] = int(heads_by_region[rid][rl]) + 1
		if bool(p.get("is_player", false)):
			continue
		if rid != "":
			if not nonplayer_heads.has(rid):
				nonplayer_heads[rid] = [0, 0, 0, 0, 0]
			nonplayer_heads[rid][rl] = int(nonplayer_heads[rid][rl]) + 1
		var sid: String = str(p.get("sect_id", ""))
		if sid != "":
			if not sect_realm_counts.has(sid):
				sect_realm_counts[sid] = [0, 0, 0, 0, 0]
			sect_realm_counts[sid][rl] = int(sect_realm_counts[sid][rl]) + 1
		soa_recs.append(p)
		soa_rl.append(rl)
		soa_sect.append(int(sid_to_idx.get(sid, -1)))
		soa_reg.append(int(rid_to_idx.get(rid, -1)))
	var idx: Dictionary = WorldEconomy.build_market_index(db, heads_by_region, sect_realm_counts, markets)
	idx["nonplayer_heads_by_region"] = nonplayer_heads
	idx["soa_recs"] = soa_recs
	idx["soa_rl"] = soa_rl
	idx["soa_sect"] = soa_sect
	idx["soa_reg"] = soa_reg
	idx["soa_sect_ids"] = sect_ids
	idx["soa_reg_ids"] = reg_ids
	idx["soa_sid_to_idx"] = sid_to_idx
	idx["soa_has_deaths"] = false
	idx["use_econ_soa"] = false
	return idx


func _snapshot_all_holders(db: WorldDB) -> Dictionary:
	var snap: Dictionary = {}
	for s in db.all("sects"):
		snap["sect:" + str(s.id)] = float(s.get("treasury", 0.0))
	for p in db.all("people"):
		snap["npc:" + str(p.id)] = float(p.get("linh_thach", 0.0))
	for r in db.all(MoneyLedger.TABLE):
		if str(r.id) != MoneyLedger.BOOKS and r.has("balance"):
			snap[str(r.id)] = float(r.balance)
	return snap


func _assert_all_non_negative(db: WorldDB, player: Character, ctx: String) -> void:
	for s in db.all("sects"):
		assert_true(float(s.get("treasury", 0.0)) >= 0.0, "%s: sect %s treasury >= 0" % [ctx, str(s.id)])
	for p in db.living_raw():
		if bool(p.get("alive", false)) and not bool(p.get("is_player", false)):
			assert_true(float(p.get("linh_thach", 0.0)) >= 0.0, "%s: npc %s purse >= 0" % [ctx, str(p.id)])
	for r in db.all(MoneyLedger.TABLE):
		if r.has("balance"):
			assert_true(float(r.balance) >= 0.0, "%s: money %s >= 0" % [ctx, str(r.id)])
	if player != null:
		assert_true(player.linh_thach >= 0, "%s: player purse >= 0" % ctx)


# ==============================================================================
# AC-1: Unified `_workshop_fuel()` Order (`W3`), `AC-RE-29` Clamping, & Parity
# ==============================================================================

func test_ac1_unified_workshop_fuel_order_clamping_and_fused_unfused_parity() -> void:
	# Start pool at 0.0 -> _baskets raises pool:s1 to EXACT 100.0 -> _workshop_fuel burns
	# alchemy 60.0 -> artifact 40.0 -> talisman 0.0 -> pool == 0.0 -> _market_income receives 0.0.
	var f_unfused := _make_w3_fixture(0.0, true)
	var f_fused := _make_w3_fixture(0.0, true)
	var f_soa := _make_w3_fixture(0.0, true)

	var out_u: Dictionary = WorldMoney.season(f_unfused.gd, f_unfused.db, f_unfused.money, 1200, 0)

	var idx_f: Dictionary = WorldMoney._index(f_fused.db)
	idx_f["markets"] = WorldEconomy._sorted_markets(f_fused.db)
	idx_f["fused_only"] = true
	var out_f: Dictionary = WorldMoney.season(f_fused.gd, f_fused.db, f_fused.money, 1200, 0, idx_f)

	var idx_s: Dictionary = _build_soa_fused_idx(f_soa.db)
	var out_s: Dictionary = WorldMoney.season(f_soa.gd, f_soa.db, f_soa.money, 1200, 0, idx_s)

	for label_pair in [["unfused", f_unfused, out_u], ["fused", f_fused, out_f], ["fused_soa", f_soa, out_s]]:
		var lbl: String = label_pair[0]
		var fx: Dictionary = label_pair[1]
		var out: Dictionary = label_pair[2]
		var db: WorldDB = fx.db
		var money: MoneyLedger = fx.money
		var wf: Dictionary = out.get("workshop_fuel", {})
		assert_near(float(out.get("baskets", 0.0)), 100.0, 1e-12, "%s: _baskets collected exact 100.0 into pool:s1" % lbl)
		assert_near(float(wf.get("alchemy", -1.0)), 60.0, 1e-12, "%s: alchemy burned exact 60.0 first" % lbl)
		assert_near(float(wf.get("artifact", -1.0)), 40.0, 1e-12, "%s: artifact clamped to remaining 40.0 second" % lbl)
		assert_near(float(wf.get("talisman", -1.0)), 0.0, 1e-12, "%s: talisman starved to 0.0 third" % lbl)
		assert_near(float(wf.get("total", -1.0)), 100.0, 1e-12, "%s: total workshop fuel == 100.0" % lbl)
		assert_near(float(out.get("talisman_npc_ink", -1.0)), 0.0, 1e-12, "%s: talisman_npc_ink alias matches wf.talisman" % lbl)
		assert_near(float(out.get("market_income", -1.0)), 0.0, 1e-12, "%s: _workshop_fuel drained pool strictly BEFORE _market_income" % lbl)
		assert_eq(money.balance("pool:s1"), 0.0, "%s: pool:s1 clamped at exact 0.0 (never < 0)" % lbl)
		assert_near(float(money.books().burned.get("burn_craft", 0.0)), 100.0, 1e-12, "%s: booked exact 100.0 under burn_craft" % lbl)
		assert_eq(float(db.get_record(WorldEconomy.TABLE, "mk:s1").get("pool_start_of_season", -1.0)), 0.0, "%s: pool_start_of_season refreshed to 0.0" % lbl)
		assert_true(absf(float(money.reconcile().gap)) < 1e-6, "%s: Formula H |gap| < 1e-6" % lbl)
		_assert_all_non_negative(db, null, lbl)

	# Bit-identical parity across unfused, fused, and fused SoA paths (0 ULP diff!)
	var snap_u: Dictionary = _snapshot_all_holders(f_unfused.db)
	var snap_f: Dictionary = _snapshot_all_holders(f_fused.db)
	var snap_s: Dictionary = _snapshot_all_holders(f_soa.db)
	assert_eq(snap_f, snap_u, "fused and unfused holder balances are bit-identical")
	assert_eq(snap_s, snap_u, "fused SoA and unfused holder balances are bit-identical")
	assert_eq(out_f["workshop_fuel"], out_u["workshop_fuel"], "fused and unfused out['workshop_fuel'] are bit-identical")
	assert_eq(out_s["workshop_fuel"], out_u["workshop_fuel"], "fused SoA and unfused out['workshop_fuel'] are bit-identical")

	# Richer multi-market fused vs unfused bit-identical parity check:
	# active stipends, commons missions, non-unit regional price_index, stone burns, & unclamped + clamped craft fuel!
	var gd := game_data()
	var d_u := WorldDB.new()
	var d_f := WorldDB.new()
	for target_db in [d_u, d_f]:
		for si in 2:
			var sid: String = "s%d" % (si + 1)
			var rid: String = "r%d" % (si + 1)
			var pid: String = "pl%d" % (si + 1)
			target_db.put("sects", {
				"id": sid, "name": sid, "kind": "great", "status": "active", "state": "steady",
				"treasury": 80000.0, "cash_costs": 0.0, "hq_place_id": pid,
				"levels": {"holdings": 1, "trade": 1, "military": 1, "institutions": 0},
				"dials": {"tax": 2, "openness": 3}, "regions": [rid],
			})
			target_db.put("regions", {
				"id": rid, "name": rid, "holder": sid, "places": [pid],
				"price_index": {"herb": 1.13, "ore": 0.91, "beast": 1.07, "special": 1.21, "pill": 0.96},
				"production_value": {"ngung_khi_thao": 400.0},
				"halls": {"alchemy_hall": si + 1},
			})
			target_db.put("places", {
				"id": pid, "name": pid, "kind": "great_seat", "market": true,
				"region_id": rid, "holder": sid, "sect_id": sid, "tile": [10 + si * 5, 10],
			})
			target_db.put(WorldEconomy.TABLE, {
				"id": "mk:" + sid, "sect_id": sid, "hub_place_id": pid, "primary_market_place_id": pid,
				"classes": {"herb1": {"kind": "herb", "p": 1.13, "stock": 100.0, "pool": {}}},
				"crafted": {
					"pill1": {"kind": "pill", "tier": 1, "p": 1.0, "out": 1200.0},
					"artifact2": {"kind": "artifact", "tier": 2, "p": 1.0, "out": 140.0},
					"talisman1": {"kind": "talisman", "tier": 1, "p": 1.0, "out": 180.0},
				},
				"regions": {rid: {"d": 0.0, "acc": 1.0}},
				"fill": [1.0, 1.0, 1.0, 1.0, 1.0],
				"turnover": 0.0, "turnover_player": 0.0, "pool_start_of_season": 550.0 if si == 0 else 150.0,
			})
			target_db.put(MoneyLedger.TABLE, {"id": "pool:" + sid, "balance": 550.0 if si == 0 else 150.0})
			target_db.put(MoneyLedger.TABLE, {"id": "stash:" + sid, "balance": 100.0})
			for ni in 6:
				target_db.put("people", {
					"id": "p_%s_%d" % [sid, ni], "name": "NPC", "alive": true,
					"is_player": false, "is_beast": false,
					"realm_index": ni % 3,
					"location_id": pid,
					"sect_id": sid if ni % 2 == 0 else "",
					"linh_thach": float(400 + ni * 350),
				})
	var m_u := MoneyLedger.new(d_u)
	var m_f := MoneyLedger.new(d_f)
	m_u.open_season()
	m_f.open_season()
	var res_u2: Dictionary = WorldMoney.season(gd, d_u, m_u, 1201, 1)
	var idx_f2: Dictionary = WorldMoney._index(d_f)
	idx_f2["markets"] = WorldEconomy._sorted_markets(d_f)
	idx_f2["fused_only"] = true
	var res_f2: Dictionary = WorldMoney.season(gd, d_f, m_f, 1201, 1, idx_f2)

	assert_eq(_snapshot_all_holders(d_f), _snapshot_all_holders(d_u), "multi-market fused vs unfused holder balances bit-identical")
	assert_eq(res_f2["workshop_fuel"], res_u2["workshop_fuel"], "multi-market fused vs unfused workshop_fuel bit-identical")
	assert_true(float(res_u2["workshop_fuel"]["alchemy"]) > 0.0, "alchemy burned > 0")
	assert_true(float(res_u2["workshop_fuel"]["artifact"]) > 0.0, "artifact burned > 0")
	assert_true(float(res_u2["workshop_fuel"]["talisman"]) > 0.0, "talisman burned > 0")
	assert_true(absf(float(m_u.reconcile().gap)) < 1e-6, "multi-market unfused |gap| < 1e-6")
	assert_true(absf(float(m_f.reconcile().gap)) < 1e-6, "multi-market fused |gap| < 1e-6")


func test_ac1_edge_cases_zero_pool_shuffled_markets_zero_volume_and_missing_craft_config() -> void:
	var gd := game_data()

	# Edge 1: Pool balance 0.0 burns 0.0 across all three crafts with zero ledger writes
	var f0 := _make_w3_fixture(0.0, true)
	var db0: WorldDB = f0.db
	var money0: MoneyLedger = f0.money
	var m0: Dictionary = db0.get_record(WorldEconomy.TABLE, "mk:s1")
	var wf0: Dictionary = WorldMoney._workshop_fuel(gd, db0, money0, [m0])
	assert_eq(float(wf0["alchemy"]), 0.0, "zero pool: alchemy == 0.0")
	assert_eq(float(wf0["artifact"]), 0.0, "zero pool: artifact == 0.0")
	assert_eq(float(wf0["talisman"]), 0.0, "zero pool: talisman == 0.0")
	assert_eq(float(wf0["total"]), 0.0, "zero pool: total == 0.0")
	assert_false(money0.books().burned.has("burn_craft"), "zero pool: zero burn_craft write")
	assert_eq(money0.balance("pool:s1"), 0.0, "zero pool stays 0.0")

	# Edge 2: Shuffled input markets array still iterates in deterministic sorted market_id order.
	# Prove order directly by pointing mk:s_a (alchemy 60) and mk:s_b (artifact 80) to shared pool:s_shared = 100.0:
	# sorted order mk:s_a -> mk:s_b MUST burn alchemy 60.0 then artifact 40.0 even when passed [mk:s_b, mk:s_a]!
	var db_shuf := WorldDB.new()
	db_shuf.put("regions", {"id": "r_sh", "halls": {}})
	db_shuf.put(MoneyLedger.TABLE, {"id": "pool:s_shared", "balance": 100.0})
	var m_a := {
		"id": "mk:s_a", "sect_id": "s_shared", "regions": {"r_sh": {"acc": 1.0}},
		"crafted": {"pill1": {"kind": "pill", "out": 960.0, "ps_at": 0.80}},
	}
	var m_b := {
		"id": "mk:s_b", "sect_id": "s_shared", "regions": {"r_sh": {"acc": 1.0}},
		"crafted": {"artifact2": {"kind": "artifact", "out": 80.0, "ps_at": 0.85}},
	}
	var money_shuf := MoneyLedger.new(db_shuf)
	money_shuf.open_season()
	var wf_shuf: Dictionary = WorldMoney._workshop_fuel(gd, db_shuf, money_shuf, [m_b, m_a])
	assert_near(float(wf_shuf["alchemy"]), 60.0, 1e-12, "shuffled markets still execute mk:s_a (alchemy 60) before mk:s_b")
	assert_near(float(wf_shuf["artifact"]), 40.0, 1e-12, "shuffled markets then clamp mk:s_b (artifact 40)")
	assert_near(float(wf_shuf["talisman"]), 0.0, 1e-12, "shuffled markets talisman == 0.0")
	assert_eq(money_shuf.balance("pool:s_shared"), 0.0, "shared pool clamped to 0.0")
	assert_true(absf(float(money_shuf.reconcile().gap)) < 1e-6, "shuffled markets |gap| < 1e-6")

	# Edge 3: Zero crafted volume short-circuits with ZERO MoneyLedger writes (pool record not even touched/created)
	var db_zv := WorldDB.new()
	db_zv.put(WorldEconomy.TABLE, {
		"id": "mk:s_zero", "sect_id": "s_zero", "regions": {},
		"crafted": {
			"pill1": {"kind": "pill", "out": 0.0},
			"artifact2": {"kind": "artifact", "out": 0.0},
			"talisman1": {"kind": "talisman", "out": 0.0},
		},
	})
	var money_zv := MoneyLedger.new(db_zv)
	money_zv.open_season()
	var wf_zv: Dictionary = WorldMoney._workshop_fuel(gd, db_zv, money_zv)
	assert_eq(float(wf_zv["total"]), 0.0, "zero-volume market burns 0.0")
	assert_false(db_zv.has_record(MoneyLedger.TABLE, "pool:s_zero"), "zero-volume short-circuit performs zero MoneyLedger writes")
	assert_true(money_zv.books().burned.is_empty(), "zero-volume leaves burned books untouched")

	# Edge 4: Missing upstream craft files guard cleanly with 0.0 defaults
	var stripped_files: Dictionary = gd.registry.files().duplicate()
	stripped_files.erase("crafting_refining")
	stripped_files.erase("crafting_talismans")
	var gd_strip := GameData.new()
	gd_strip.setup(DataRegistry.from_files(stripped_files))
	var f_st := _make_w3_fixture(500.0, true)
	var wf_st: Dictionary = WorldMoney._workshop_fuel(gd_strip, f_st.db, f_st.money)
	assert_near(float(wf_st["alchemy"]), 60.0, 1e-12, "missing refining/talisman files: alchemy still burns 60.0")
	assert_eq(float(wf_st["artifact"]), 0.0, "missing crafting_refining defaults cleanly to 0.0")
	assert_eq(float(wf_st["talisman"]), 0.0, "missing crafting_talismans defaults cleanly to 0.0")
	assert_true(absf(float(f_st.money.reconcile().gap)) < 1e-6, "missing craft config |gap| < 1e-6")


# ==============================================================================
# AC-2: Formula H `|gap| == 0` 50-Seed Multi-System Conservation Property Test
# ==============================================================================

func _make_ac2_world(gd: GameData, r: RandomNumberGenerator) -> Dictionary:
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	var s1_treasury: float = float(r.randi_range(60000, 180000))
	var s2_treasury: float = float(r.randi_range(40000, 120000))
	# Keep mk:s1 funded above its 2.02s pool_reserve_floor (Rule 22) after s0 flows so s1 Pawn exercises cleanly on all 50 seeds.
	var pool1_init: float = float(r.randi_range(16000, 35000))
	var pool2_init: float = float(r.randi_range(80, 1500))   # deliberately tight on many seeds for _workshop_fuel clamping!

	db.put("sects", {
		"id": "s1", "name": "Thái Thanh Tông", "kind": "great", "status": "active", "state": "steady",
		"treasury": s1_treasury, "cash_costs": 200.0, "hq_place_id": "pl1",
		"levels": {"holdings": 2, "trade": 2, "military": 2, "institutions": 1},
		"dials": {"tax": 2, "openness": 3}, "regions": ["r1"], "members": [],
	})
	db.put("sects", {
		"id": "s2", "name": "Huyền Kiếm Môn", "kind": "great", "status": "active", "state": "steady",
		"treasury": s2_treasury, "cash_costs": 200.0, "hq_place_id": "pl2",
		"levels": {"holdings": 1, "trade": 2, "military": 1, "institutions": 1},
		"dials": {"tax": 2, "openness": 3}, "regions": ["r2"], "members": [],
	})
	db.put("regions", {
		"id": "r1", "name": "Đông Châu", "holder": "s1", "places": ["pl1"],
		"price_index": {"herb": 1.0, "ore": 1.0, "beast": 1.0, "special": 1.0, "pill": 1.0},
		"production_value": {"ngung_khi_thao": 600.0, "tinh_thiet": 400.0},
		"halls": {},
	})
	db.put("regions", {
		"id": "r2", "name": "Tây Châu", "holder": "s2", "places": ["pl2"],
		"price_index": {"herb": 1.05, "ore": 0.95, "beast": 1.0, "special": 1.0, "pill": 1.0},
		"production_value": {"ngung_khi_thao": 300.0, "tinh_thiet": 250.0},
		"halls": {},
	})
	db.put("places", {
		"id": "pl1", "name": "Thái Thanh Thành", "kind": "great_seat", "market": true,
		"region_id": "r1", "holder": "s1", "sect_id": "s1", "density": 2.0, "tile": [10, 10],
		"site": {"kind": "linh_thach", "resource": "linh_thach", "last_output": float(r.randi_range(600, 2400))},
		"qi": {},
	})
	db.put("places", {
		"id": "pl2", "name": "Huyền Kiếm Thành", "kind": "city", "market": true,
		"region_id": "r2", "holder": "s2", "sect_id": "s2", "density": 1.5, "tile": [25, 10],
		"site": {"kind": "linh_thach", "resource": "linh_thach", "last_output": float(r.randi_range(200, 900))},
		"qi": {},
	})
	# Add a province with a building so SectWorks.upkeep exercises real works upkeep burns inside WorldMoney.season()
	db.put(Provinces.TABLE, {
		"id": "pv1", "kind": "settlement", "region_id": "r1", "holder": "s1",
		"places": ["pl1"],
		"buildings": [{"kind": "alchemy_hall", "level": 2, "state": "active", "payer": "s1"}],
	})

	for mi_cfg in [["s1", "pl1", "r1", pool1_init], ["s2", "pl2", "r2", pool2_init]]:
		var sid: String = mi_cfg[0]
		var pid: String = mi_cfg[1]
		var rid: String = mi_cfg[2]
		var pbal: float = float(mi_cfg[3])
		db.put(WorldEconomy.TABLE, {
			"id": "mk:" + sid, "sect_id": sid, "hub_place_id": pid, "primary_market_place_id": pid,
			"classes": {
				"herb1": {"kind": "herb", "p": 1.0, "stock": 5000.0, "stock_sh": 5000.0, "pool": {"ngung_khi_thao": 5000.0}, "d": 1000.0, "d_min": 50.0},
				"ore1": {"kind": "ore", "p": 1.0, "stock": 5000.0, "stock_sh": 5000.0, "pool": {"tinh_thiet": 5000.0}, "d": 1000.0, "d_min": 50.0},
			},
			"crafted": {
				"pill1": {"kind": "pill", "tier": 1, "p": 1.0, "out": float(r.randi_range(400, 1600)), "d": 1000.0, "d_min": 20.0},
				"artifact2": {"kind": "artifact", "tier": 2, "p": 1.0, "out": float(r.randi_range(60, 260)), "d": 500.0, "d_min": 20.0},
				"talisman1": {"kind": "talisman", "tier": 1, "p": 1.0, "out": float(r.randi_range(80, 320)), "d": 500.0, "d_min": 20.0},
			},
			"regions": {rid: {"d": 0.0, "acc": 1.0, "d_r": {"herb1": 1000.0, "ore1": 1000.0}}},
			"fill": [1.0, 1.0, 1.0, 1.0, 1.0],
			"turnover": 0.0, "turnover_player": 0.0, "player": {},
			"pool_start_of_season": pbal,
		})
		db.put(MoneyLedger.TABLE, {"id": "pool:" + sid, "balance": pbal})
		db.put(MoneyLedger.TABLE, {"id": "stash:" + sid, "balance": 2000.0})
	db.put(MoneyLedger.TABLE, {"id": "m_stipends", "by_sect": {}})

	# Player character at pl1 (with large storage so cargo cap never blocks random test trades)
	var player := TestFixtures.character({"kim": 75, "hoa": 60, "tho": 55}, 65, 2, 1)
	player.id = "p_player"
	player.name = "Lâm Thanh"
	player.is_player = true
	player.location_id = "pl1"
	player.home_id = "pl1"
	player.sect_id = ""
	player.linh_thach = r.randi_range(12000, 35000)
	db.put("people", {
		"id": "p_player", "name": "Lâm Thanh", "alive": true, "is_player": true, "is_beast": false,
		"realm_index": 2, "location_id": "pl1", "sect_id": "", "linh_thach": player.linh_thach,
	})
	var bag: Dictionary = items.storage(4)
	bag["owner_id"] = "p_player"
	db.add("items", bag)

	# 6 NPCs across pl1 & pl2 (including barter partner, auction bidders, beast-upkeep payers, & death candidates)
	var npc_ids: Array[String] = []
	for ni in 6:
		var nid: String = "npc_%d" % ni
		var nsid: String = "s1" if ni < 2 else ("s2" if ni < 4 else "")
		var npid: String = "pl1" if ni < 4 else "pl2"
		var nrank: String = "truong_lao" if (nsid != "" and ni % 2 == 0) else ""
		var npurse: float = float(r.randi_range(2500, 22000))
		db.put("people", {
			"id": nid, "name": "NPC_%d" % ni, "alive": true, "is_player": false, "is_beast": false,
			"realm_index": 2 if ni < 4 else 1, "location_id": npid,
			"sect_id": nsid, "sect_rank": nrank, "linh_thach": npurse,
			"equipped": [], "equip_slots": {}, "npc_traits": {"innate": [], "gained": []},
			"attitude": 45,
		})
		# Give NPC 0 a barterable Tier-2 storage ring (rarity >= 3 is non-fungible Tier-2)
		if ni == 0:
			var n_ring: Dictionary = items.storage(3)
			n_ring["owner_id"] = nid
			db.add("items", n_ring)
		npc_ids.append(nid)
		# Give player acquaintance tie with NPC 0 for direct barter
		if ni == 0:
			db.put("ties", {"id": "tie_p_n0", "a": "p_player", "b": nid, "attitude": 45, "met": true})

	# Stock pl1 shop shelf for Tier-1 buy_bulk
	var shop_herb: Dictionary = items.herb("ngung_khi_thao", 10.0)
	shop_herb["qty"] = 20
	shop_herb["owner_id"] = Market.owner_of("pl1")
	shop_herb["origin_market"] = "mk:s1"
	var shop_herb_id: String = db.add("items", shop_herb)

	# Stock pl1 Pavilion Showcase item for buy_showcase
	var sc_item: Dictionary = items.storage(3)
	sc_item["owner_id"] = _MarketPavilion.showcase_owner("pl1")
	sc_item["showcase_expires_year"] = 1210
	var sc_item_id: String = db.add("items", sc_item)

	return {
		"db": db,
		"player": player,
		"items": items,
		"npc_ids": npc_ids,
		"shop_herb_id": shop_herb_id,
		"sc_item_id": sc_item_id,
	}


func test_ac2_formula_h_multi_system_50_seed_conservation_property_test() -> void:
	var gd := game_data()
	var tree := TestFixtures.tree()
	var total_seasons_checked: int = 0
	var buy_bulk_ok: int = 0
	var sell_bulk_ok: int = 0
	var phu_bao_ok: int = 0
	var pawn_ok: int = 0
	var showcase_ok: int = 0
	var barter_ok: int = 0
	var auction_ok: int = 0
	var workshop_burns: int = 0
	var abode_burns: int = 0
	var beast_upkeep_burns: int = 0
	var npc_deaths: int = 0
	var player_death_escrow_trials: int = 0

	for trial in 50:
		var seed_v: int = 20261201 + trial * 97
		var r := rng(seed_v)
		var w := _make_ac2_world(gd, r)
		var db: WorldDB = w.db
		var player: Character = w.player
		var items: ItemFactory = w.items
		var mkt := Market.new(gd, db, items)
		var money := MoneyLedger.new(db, player)
		var sheet := StatSheet.build(player, gd, db, tree)

		for s_idx in 4:
			var year: int = 1200 + s_idx / 4
			var season_i: int = s_idx % 4
			var abs_s: int = year * 4 + season_i
			money.open_season()

			# 1. Tier-1 buy_bulk + sell_bulk
			if s_idx == 0:
				var bb: Dictionary = mkt.buy_bulk(player, sheet, "pl1", str(w.shop_herb_id), r.randi_range(1, 3))
				if bool(bb.get("ok", false)):
					buy_bulk_ok += 1
				var sell_mat: Dictionary = items.material("tinh_thiet", r.randi_range(2, 5))
				sell_mat["owner_id"] = player.id
				sell_mat["origin_market"] = "mk:s1"
				var sm_id: String = db.add("items", sell_mat)
				var sb: Dictionary = mkt.sell_bulk(player, sheet, "pl1", sm_id, 2, {"confirm_shortfall": true})
				if bool(sb.get("ok", false)):
					sell_bulk_ok += 1

			# 2. Bespoke Phù Bảo collector resale
			if s_idx == 0 and trial % 2 == 0:
				var pb: Dictionary = {
					"kind": "talisman", "template": "kiem_khi", "name": "Kiếm Khí Phù Bảo",
					"is_phu_bao": true, "tier": 2, "charges": 3, "max_charges": 3,
					"value": r.randi_range(800, 2200), "qty": 1, "owner_id": player.id,
				}
				var pb_id: String = db.add("items", pb)
				var pb_res: Dictionary = mkt.sell_phu_bao_collector(player, "pl1", pb_id, {"confirm_shortfall": true})
				if bool(pb_res.get("ok", false)):
					phu_bao_ok += 1

			# 3. Pavilion Desk Pawn + Showcase Purchase
			if s_idx == 1:
				var pawn_art: Dictionary = {
					"kind": "artifact", "name": "Huyền Thiết Kiếm", "base": "phi_kiem",
					"tier": 2, "grade": 3, "element": "kim", "unique": false, "named": "",
					"attack": 50.0, "defense": 10.0, "affixes": [], "qty": 1, "owner_id": player.id,
				}
				var pa_id: String = db.add("items", pawn_art)
				var pw_res: Dictionary = _MarketPavilion.pawn_item(gd, db, player, "pl1", pa_id, year, {"confirm_all": true}, season_i)
				if bool(pw_res.get("ok", false)):
					pawn_ok += 1
				var sc_res: Dictionary = _MarketPavilion.buy_showcase(gd, db, player, "pl1", str(w.sc_item_id), true)
				if bool(sc_res.get("ok", false)):
					showcase_ok += 1

			# 4. Direct NPC Barter (with cash boot)
			if s_idx == 1 and trial % 2 == 1:
				var p_offer: Dictionary = items.storage(4)
				p_offer["owner_id"] = player.id
				var po_id: String = db.add("items", p_offer)
				var npc0_items: Array = db.items_of("npc_0")
				if not npc0_items.is_empty():
					var n_id_it: String = str(npc0_items[0].id)
					var boot_v: int = r.randi_range(20, 80)
					var br: Dictionary = _MarketBarter.commit_barter(
						gd, db, player, "npc_0", [po_id], [n_id_it], "player_to_npc", boot_v, year, season_i, seed_v, true
					)
					if bool(br.get("ok", false)):
						barter_ok += 1

			# 5. Multi-lot Periodic Auction settlement (generates auction_fee_income, reset by WorldMoney._mines()!)
			if s_idx == 2:
				var auc_id: String = db.add(_MarketAuctions.TABLE, {
					"place_id": "pl1", "place_name": "Thái Thanh Thành", "place_kind": "great_seat",
					"is_great_seat": true, "region_id": "r1", "market_sect_id": "s1", "holder_sect_id": "s1",
					"status": "announced", "announce_season": abs_s - 2, "fire_season": abs_s,
					"lots": [], "eval_cache": {}, "resolved_lots": [],
				})
				var p_lot_item: Dictionary = {
					"kind": "storage", "rarity": 3, "capacity": 1000, "value": r.randi_range(1200, 3600),
					"qty": 1, "owner_id": player.id, "name": "Đấu Giá Giới",
				}
				var pli_id: String = db.add("items", p_lot_item)
				var v_app: int = _MarketAppraisal.v_appraised(gd, db.get_record("items", pli_id))
				var c_res: Dictionary = _MarketAuctions.consign_item(gd, db, player, "pl1", auc_id, pli_id, maxi(1, int(float(v_app) * 0.7)), abs_s - 1, seed_v)
				if bool(c_res.get("ok", false)):
					var auc_rec: Dictionary = db.get_record(_MarketAuctions.TABLE, auc_id)
					auc_rec["status"] = "open"
					var lot0: Dictionary = auc_rec["lots"][0]
					var sect_rem: Dictionary = _MarketAuctions.init_sect_auction_budgets(gd, db, true)
					var npc_win_rec: Dictionary = db.get_record("people", "npc_1")
					var win_cash: int = maxi(0, int(floor(float(npc_win_rec.get("linh_thach", 0.0)) - 1200.0)))
					var hammer: int = mini(int(float(v_app) * 1.15), win_cash + int(sect_rem.get("s1", 0)))
					if hammer >= int(lot0.reserve):
						var win_d := {"npc_id": "npc_1", "cash_max": win_cash, "sect_id": "s1", "g_eval": 0.5, "fit_raw": 0.5}
						_MarketAuctions.settle_lot_direct(gd, db, money, player, auc_rec, lot0, win_d, hammer, abs_s, sect_rem, true)
						auction_ok += 1
					else:
						_MarketAuctions.settle_lot_direct(gd, db, money, player, auc_rec, lot0, {}, 0, abs_s, sect_rem, true)
						auction_ok += 1

			# 6. Player Cave Abode & Craft Home-Work Burns via MoneyLedger.player_pay(..., "", cost, cause)
			var ab_cost: int = mini(player.linh_thach, r.randi_range(20, 120))
			if ab_cost > 0:
				MoneyLedger.player_pay(db, player, "", ab_cost, "burn_abode")
				abode_burns += 1
			var cr_cost: int = mini(player.linh_thach, r.randi_range(15, 90))
			if cr_cost > 0:
				MoneyLedger.player_pay(db, player, "", cr_cost, "burn_craft")

			# 7. NPC Beast Upkeep batched via MoneyLedger.burn_many(..., "craft_fuel")
			var beast_takes: Array = []
			for nid_b in ["npc_2", "npc_3", "npc_4"]:
				if bool(db.get_record("people", nid_b).get("alive", false)):
					beast_takes.append(["npc:" + nid_b, float(r.randi_range(10, 60))])
			if not beast_takes.is_empty():
				if money.burn_many(beast_takes, "craft_fuel") > 0.0:
					beast_upkeep_burns += 1

			# 8. NPC Death settled through _MarketAuctions.on_person_death + WorldMoney.settle_death
			if s_idx == 2:
				var victim_id: String = "npc_5"
				var victim: Dictionary = db.get_record("people", victim_id)
				if bool(victim.get("alive", false)):
					_MarketAuctions.on_person_death(db, victim_id, null)
					WorldMoney.settle_death(gd, db, money, victim, "npc_4" if trial % 2 == 0 else "")
					victim["alive"] = false
					npc_deaths += 1

			# 9. AC-2 Edge Case (season 3): Simultaneous player death with pending auction escrow + Claim Box item
			#    during a season where mk:s2 suffers _workshop_fuel() pool exhaustion!
			if s_idx == 3:
				# Force mk:s2 pool tight so _workshop_fuel() exhausts pool:s2 to 0.0 during this exact season
				var p2_cur: float = money.balance("pool:s2")
				if p2_cur > 40.0:
					money.burn("pool:s2", p2_cur - 40.0, "test_tighten")
				# Create an announced auction with player consigned lot (reserved_listing_fee > 0) AND a Claim Box item
				var d_auc_id: String = db.add(_MarketAuctions.TABLE, {
					"place_id": "pl1", "place_name": "Thái Thanh Thành", "place_kind": "great_seat",
					"is_great_seat": true, "region_id": "r1", "market_sect_id": "s1", "holder_sect_id": "s1",
					"status": "announced", "announce_season": abs_s - 1, "fire_season": abs_s + 2,
					"lots": [], "eval_cache": {}, "resolved_lots": [],
				})
				var esc_item: Dictionary = items.storage(3)
				esc_item["owner_id"] = player.id
				var esc_iid: String = db.add("items", esc_item)
				var esc_res: Dictionary = _MarketAuctions.consign_item(gd, db, player, "pl1", d_auc_id, esc_iid, 1500, abs_s, seed_v + 1)
				var cb_item: Dictionary = items.storage(2)
				cb_item["owner_id"] = _MarketAuctions.claim_owner("pl1", player.id)
				db.add("items", cb_item)
				if bool(esc_res.get("ok", false)):
					# Trigger simultaneous player death: restores reserved_listing_fee onto player & sweeps Claim Box!
					var p_death_res: Dictionary = _MarketAuctions.on_person_death(db, player.id, player)
					assert_true(int(p_death_res.get("refunded_fee", 0)) > 0, "trial %d: player death restored auction deposit escrow" % trial)
					assert_true(Array(p_death_res.get("returned_consigned", [])).size() >= 1, "trial %d: player death returned consigned lot" % trial)
					assert_true(Array(p_death_res.get("swept_claim_items", [])).size() >= 1, "trial %d: player death swept Claim Box item" % trial)
					# Sync player record and settle dead player purse cleanly (player is outside M; verify books still exact)
					db.get_record("people", player.id)["linh_thach"] = player.linh_thach
					db.get_record("people", player.id)["alive"] = false
					player_death_escrow_trials += 1

			# 10. Execute WorldMoney.season() (mines + auction_fee_income reset + stipends/baskets + _workshop_fuel + market_income + sects/works + treasury + pool_start_of_season snapshot)
			var wm_out: Dictionary = WorldMoney.season(gd, db, money, year, season_i)
			var wf_d: Dictionary = wm_out.get("workshop_fuel", {})
			if float(wf_d.get("total", 0.0)) > 0.0:
				workshop_burns += 1

			# Verify Formula H reconciliation |gap| < 1e-6, zero negative balances, auction_fee_income reset, & pool_start_of_season refresh!
			var rec: Dictionary = money.reconcile()
			assert_true(absf(float(rec.gap)) < 1e-6,
				"trial %d s%d: Formula H |gap| < 1e-6 (got %.9f, minted=%.2f burned=%.2f pnet=%.2f)" % [
					trial, s_idx, float(rec.gap), float(rec.minted), float(rec.burned), float(rec.player_net)
				])
			_assert_all_non_negative(db, player, "trial %d s%d" % [trial, s_idx])
			for s_rec in db.all("sects"):
				assert_near(float(s_rec.get("auction_fee_income", 0.0)), 0.0, 1e-9,
					"trial %d s%d: sect %s auction_fee_income reset to 0.0 after WorldMoney.season" % [trial, s_idx, str(s_rec.id)])
			for m_rec in WorldEconomy._sorted_markets(db):
				var pid_m: String = "pool:%s" % str(m_rec.sect_id)
				assert_near(float(m_rec.get("pool_start_of_season", -1.0)), money.balance(pid_m), 1e-9,
					"trial %d s%d: %s pool_start_of_season refreshed to end-of-season pool" % [trial, s_idx, str(m_rec.id)])
			total_seasons_checked += 1

	assert_eq(total_seasons_checked, 200, "Checked all 200 seasons across 50 fixed-seed worlds")
	assert_eq(buy_bulk_ok, 50, "Exercised Tier-1 buy_bulk in all 50 trials")
	assert_eq(sell_bulk_ok, 50, "Exercised Tier-1 sell_bulk in all 50 trials")
	assert_true(phu_bao_ok >= 20, "Exercised Phù Bảo collector resale (%d)" % phu_bao_ok)
	assert_eq(pawn_ok, 50, "Exercised Pavilion Pawn in all 50 trials")
	assert_eq(showcase_ok, 50, "Exercised Pavilion Showcase purchase in all 50 trials")
	assert_true(barter_ok >= 20, "Exercised Direct NPC Barter (%d)" % barter_ok)
	assert_eq(auction_ok, 50, "Exercised Periodic Auction settlement in all 50 trials")
	assert_true(workshop_burns >= 150, "Exercised unified _workshop_fuel() burns (%d seasons)" % workshop_burns)
	assert_true(abode_burns >= 150, "Exercised player abode/craft burns (%d)" % abode_burns)
	assert_true(beast_upkeep_burns >= 150, "Exercised NPC beast upkeep burn_many(..., 'craft_fuel') (%d)" % beast_upkeep_burns)
	assert_eq(npc_deaths, 50, "Exercised NPC deaths in all 50 trials")
	assert_eq(player_death_escrow_trials, 50, "Exercised simultaneous player death + auction escrow + Claim Box + workshop exhaustion in all 50 trials")


# ==============================================================================
# AC-3: `S7` Simulation Budget Compliance on a 5,000-Cultivator Continent
# ==============================================================================

func test_ac3_s7_simulation_budget_5000_cultivator_continent() -> void:
	# Shallow-clone shared GameData and reload only world_generation.json for full shipped 5,000-cultivator headcount
	# (ratings stay off from TestFixtures.game_data(); never freeze a shallow clone of shared GameData).
	var base := game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	var shipped_wg: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/world_generation.json"))
	assert_true(shipped_wg is Dictionary, "shipped world_generation.json parses cleanly")
	files_copy["world_generation"] = shipped_wg
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))

	var r := rng(7)
	var tree := TestFixtures.tree()
	var db: WorldDB = WorldBuilder.new(gd, tree).generate(r, "7")

	# Add a live player record so WorldTicker.tick() exercises the real-game S7 path (ADR-0014:
	# WorldEconomy.season + WorldMoney.season + scheduled auction "open" check without headless non-player auction auto-resolve).
	var first_pl: String = str(db.all("places")[0].id)
	db.put("people", {
		"id": "p_bench_player", "name": "Lâm Bench", "alive": true, "is_player": true, "is_beast": false,
		"realm_index": 2, "location_id": first_pl, "sect_id": "", "linh_thach": 1000.0,
	})

	var living_cultivators: int = 0
	for p in db.living_raw():
		if bool(p.get("alive", false)) and not bool(p.get("is_beast", false)):
			living_cultivators += 1
	assert_true(living_cultivators >= 5000, "Continent has >= 5,000 living cultivators (got %d)" % living_cultivators)

	var ticker := WorldTicker.new(gd, db, BuildGenerator.new(gd, tree, db))
	var money := MoneyLedger.new(db)
	var prof: Dictionary = {}
	ticker.profile_us = prof

	# Warm up 2 full seasons so caches, provinces, & crafted outputs are populated
	for w_i in 2:
		ticker.tick(r, 1200, w_i)

	# Benchmark 20 seasons of S7 directly (WorldEconomy.season + WorldMoney.season on the 5,000-cultivator continent
	# with fused SoA shared_econ_idx matching WorldTicker S7) + isolated _workshop_fuel() + auction open-check.
	var n_bench: int = 20
	var s7_econ_us: int = 0
	var s7_money_us: int = 0
	var s7_auc_us: int = 0
	var wf_total_us: int = 0
	var markets: Array = WorldEconomy._sorted_markets(db)
	var builds_ref := BuildGenerator.new(gd, tree, db)
	var shared_idx: Dictionary = _build_soa_fused_idx(db)
	shared_idx["regions_synced"] = true
	shared_idx["use_econ_soa"] = true
	shared_idx["prov_econ_cache"] = Provinces.last_econ_cache(db)
	for b_i in n_bench:
		var yr: int = 1201 + b_i / 4
		var sn: int = b_i % 4
		money.open_season()
		var t_e0: int = Time.get_ticks_usec()
		WorldEconomy.season(gd, db, money, shared_idx)
		s7_econ_us += Time.get_ticks_usec() - t_e0

		var t_m0: int = Time.get_ticks_usec()
		var wm_b: Dictionary = WorldMoney.season(gd, db, money, yr, sn, shared_idx)
		s7_money_us += Time.get_ticks_usec() - t_m0

		var rec: Dictionary = money.reconcile()
		assert_true(absf(float(rec.gap)) < 1e-6, "continent bench season %d: Formula H |gap| < 1e-6 (got %.9f)" % [b_i, float(rec.gap)])
		var wf_s: Dictionary = wm_b.get("workshop_fuel", {})
		assert_true(float(wf_s.get("total", 0.0)) > 0.0, "continent bench season %d: unified _workshop_fuel burned > 0" % b_i)

		var t_a0: int = Time.get_ticks_usec()
		_MarketAuctions.tick_world_season(gd, db, money, yr, sn, 7, "p_bench_player", builds_ref)
		s7_auc_us += Time.get_ticks_usec() - t_a0

	# Benchmark isolated `_workshop_fuel()` across 20 runs on the active continent markets
	var saved_pools: Dictionary = {}
	for m in markets:
		var pid: String = "pool:%s" % str(m.sect_id)
		saved_pools[pid] = money.balance(pid)
	for b_i in n_bench:
		for pid in saved_pools:
			db.get_record(MoneyLedger.TABLE, pid)["balance"] = float(saved_pools[pid])
		var t0: int = Time.get_ticks_usec()
		var wf_b: Dictionary = WorldMoney._workshop_fuel(gd, db, money, markets)
		wf_total_us += Time.get_ticks_usec() - t0
		assert_true(float(wf_b["total"]) > 0.0, "isolated _workshop_fuel run %d burned > 0" % b_i)
	for pid in saved_pools:
		db.get_record(MoneyLedger.TABLE, pid)["balance"] = float(saved_pools[pid])

	var wf_mean_ms: float = float(wf_total_us) / float(n_bench) / 1000.0
	var s7_econ_mean_ms: float = float(s7_econ_us) / float(n_bench) / 1000.0
	var s7_money_mean_ms: float = float(s7_money_us) / float(n_bench) / 1000.0
	var s7_auc_mean_ms: float = float(s7_auc_us) / float(n_bench) / 1000.0
	var s7_core_mean_ms: float = s7_econ_mean_ms + s7_money_mean_ms
	if OS.has_environment("DAO_TEST_VERBOSE"):
		print("M1-MK-007 BENCH (living=%d, markets=%d, n=%d): _workshop_fuel mean=%.4f ms | S7 (econ+money) mean=%.3f ms (WorldEconomy=%.3f ms, WorldMoney=%.3f ms, Auctions=%.3f ms)" % [
			living_cultivators, markets.size(), n_bench, wf_mean_ms, s7_core_mean_ms, s7_econ_mean_ms, s7_money_mean_ms, s7_auc_mean_ms
		])
	assert_true(wf_mean_ms < 0.5, "AC-3: _workshop_fuel() mean < 0.5 ms (got %.4f ms)" % wf_mean_ms)
	# ADR-0014 S7 budget is <= 8.0 ms mean in headless release export; under GdUnit4 -d debug runner
	# (including parallel suite runs), allow 25.0 ms debug ceiling (matching market_auctions_lifecycle_test.gd)
	# while always strictly enforcing _workshop_fuel() < 0.5 ms.
	var s7_budget_ms: float = 25.0 if OS.is_debug_build() else 8.0
	assert_true(s7_core_mean_ms <= s7_budget_ms, "AC-3: S7 (WorldEconomy.season + WorldMoney.season) mean <= %.1f ms (got %.3f ms)" % [s7_budget_ms, s7_core_mean_ms])


# ==============================================================================
# Soft Pool Reserve Floor Regression (`#103 P1-1`, `#115`)
# ==============================================================================

func _make_pool_reserve_stress_fixture(pool_init: float) -> Dictionary:
	var gd := game_data()
	var db := WorldDB.new()
	db.put("sects", {
		"id": "s1",
		"name": "Thanh Vân Tông",
		"kind": "great",
		"status": "active",
		"state": "steady",
		"treasury": 50000.0,
		"cash_costs": 0.0,
		"hq_place_id": "pl1",
		"levels": {"holdings": 3, "trade": 3, "military": 1, "institutions": 0},
		"dials": {"tax": 4, "openness": 3},
		"regions": ["r1"],
	})
	db.put("regions", {
		"id": "r1",
		"name": "Đông Châu",
		"holder": "s1",
		"places": ["pl1"],
		"price_index": {"herb": 1.0, "ore": 1.0, "beast": 1.0, "special": 1.0, "pill": 1.0},
		"production_value": {"ngung_khi_thao": 12000.0, "tinh_thiet": 10000.0},
		"halls": {},
	})
	db.put("places", {
		"id": "pl1",
		"name": "Thanh Vân Thành",
		"kind": "great_seat",
		"market": true,
		"region_id": "r1",
		"holder": "s1",
		"sect_id": "s1",
		"tile": [10, 10],
	})
	# 4 loose Core Formation (realm 2) cultivators: commons mission demand = 4 * 600 = 2400 > pool_init / 4,
	# so _commons_missions pays positive cover and activates the soft pool_reserve_floor (~2.02 seasons cover).
	for i in 4:
		db.put("people", {
			"id": "npc_res_%d" % i,
			"name": "Tán Tu %d" % i,
			"alive": true,
			"is_player": false,
			"is_beast": false,
			"realm_index": 2,
			"location_id": "pl1",
			"sect_id": "",
			"linh_thach": 1300.0,
		})
	var alch_r: float = float(gd.file("items_recipes").get("alchemy", {}).get("fuel_frac", 0.05))
	var art_r: float = float(gd.file("crafting_refining").get("base_fuel_rate", 0.85))
	var tal_r: float = float(gd.file("crafting_talismans").get("ink_frac", 0.44))
	db.put(WorldEconomy.TABLE, {
		"id": "mk:s1",
		"sect_id": "s1",
		"hub_place_id": "pl1",
		"primary_market_place_id": "pl1",
		"classes": {
			"herb1": {"kind": "herb", "p": 1.2, "stock": 5000.0, "pool": {}},
			"ore1": {"kind": "ore", "p": 1.2, "stock": 5000.0, "pool": {}},
		},
		"crafted": {
			# Massive workshop_fuel demand (~4,500+ total) far exceeding pool_init!
			"pill1": {"kind": "pill", "tier": 1, "p": 1.0, "out": 1500.0 * 0.80 / maxf(alch_r, 1e-6), "ps_at": 0.80},
			"artifact2": {"kind": "artifact", "tier": 2, "p": 1.0, "out": 1500.0 * 0.85 / maxf(art_r, 1e-6), "ps_at": 0.85},
			"talisman1": {"kind": "talisman", "tier": 1, "p": 1.0, "out": 1500.0 * 0.80 / maxf(tal_r, 1e-6), "ps_at": 0.80},
		},
		"regions": {"r1": {"d": 0.0, "acc": 1.0}},
		"fill": [1.0, 1.0, 1.0, 1.0, 1.0],
		"turnover": 0.0,
		"turnover_player": 0.0,
		"pool_start_of_season": pool_init,
	})
	db.put(MoneyLedger.TABLE, {"id": "pool:s1", "balance": pool_init})
	db.put(MoneyLedger.TABLE, {"id": "stash:s1", "balance": 0.0})
	var money := MoneyLedger.new(db)
	money.open_season()
	return {"gd": gd, "db": db, "money": money}


func test_pool_reserve_floor_prevents_drain_to_zero_under_heavy_fuel_and_goods_sold() -> void:
	var f_unfused := _make_pool_reserve_stress_fixture(2000.0)
	var f_fused := _make_pool_reserve_stress_fixture(2000.0)
	var gd: GameData = f_unfused.gd
	var reserve_mult: float = maxf(
		0.0,
		float((gd.file("economy").get("money", {}) as Dictionary).get(
			"pool_reserve_seasons", WorldMoney._DEFAULT_POOL_RESERVE_SEASONS
		))
	)
	assert_true(reserve_mult > 0.0, "pool_reserve_seasons is positive (%.2f)" % reserve_mult)

	for season_i in 3:
		(f_unfused.money as MoneyLedger).open_season()
		(f_fused.money as MoneyLedger).open_season()

		var out_u: Dictionary = WorldMoney.season(gd, f_unfused.db, f_unfused.money, 1200, season_i)
		var idx_f: Dictionary = WorldMoney._index(f_fused.db)
		idx_f["markets"] = WorldEconomy._sorted_markets(f_fused.db)
		idx_f["fused_only"] = true
		var out_f: Dictionary = WorldMoney.season(gd, f_fused.db, f_fused.money, 1200, season_i, idx_f)

		for pair in [["unfused", f_unfused, out_u], ["fused", f_fused, out_f]]:
			var lbl: String = pair[0]
			var fx: Dictionary = pair[1]
			var out: Dictionary = pair[2]
			var money: MoneyLedger = fx.money
			var comm_paid: float = float(out.get("commons_missions", 0.0))
			var pool_end: float = money.balance("pool:s1")
			var expected_floor: float = reserve_mult * comm_paid

			assert_true(comm_paid > 0.0, "%s s%d: commons_missions paid positive cover (got %.3f)" % [lbl, season_i, comm_paid])
			assert_true(
				pool_end > 0.0,
				"%s s%d: soft pool_reserve_floor prevents pool:s1 from draining to 0.000 (got %.3f)" % [lbl, season_i, pool_end]
			)
			assert_true(
				pool_end >= expected_floor - 1e-6,
				"%s s%d: pool:s1 (%.3f) stays at or above reserve floor %.3f (%.2fx commons_missions)"
				% [lbl, season_i, pool_end, expected_floor, reserve_mult]
			)
			var gap: float = absf(float(money.reconcile().gap))
			assert_true(gap < 1e-6, "%s s%d: MoneyLedger |gap| < 1e-6 (got %.9f)" % [lbl, season_i, gap])
			_assert_all_non_negative(fx.db, null, "%s s%d" % [lbl, season_i])

		# Unfused and fused paths must remain bit-identical under pool reserve clamping.
		assert_eq(
			_snapshot_all_holders(f_fused.db),
			_snapshot_all_holders(f_unfused.db),
			"s%d: fused and unfused balances bit-identical under pool_reserve_floor clamping" % season_i
		)
		assert_eq(
			out_f["workshop_fuel"],
			out_u["workshop_fuel"],
			"s%d: fused and unfused workshop_fuel bit-identical under pool_reserve_floor clamping" % season_i
		)
		assert_near(
			float(out_f.get("market_income", 0.0)),
			float(out_u.get("market_income", 0.0)),
			1e-12,
			"s%d: fused and unfused market_income match under pool_reserve_floor clamping" % season_i
		)
