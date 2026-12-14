extends DaoTestSuite
## Fast synthetic-WorldDB unit tests for live-lot English auction bidding (`auction_pass`,
## mid-lot `auction_leave`) and `_settle_lot` below-reserve cash-clamp reversion to unsold.

const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")


func _make_minimal_market_world(
	holder_sect_id: String = "s_hold", market_sect_id: String = "s_hold", is_great_seat: bool = true
) -> Dictionary:
	var db := WorldDB.new()
	_MarketAuctions.clear_caches()
	db.put("regions", {"id": "r1", "name": "Reg 1", "holder": market_sect_id, "places": ["l_gs"], "price_index": {}})
	db.put("places", {
		"id": "l_gs",
		"name": "Great Seat" if is_great_seat else "Trade City",
		"kind": "great_seat" if is_great_seat else "city",
		"market": true,
		"region_id": "r1",
		"holder": holder_sect_id,
		"sect_id": holder_sect_id,
		"density": 2.0,
		"tile": [10, 10],
	})
	if holder_sect_id != "":
		db.put("sects", {
			"id": holder_sect_id,
			"name": "Holding Sect",
			"kind": "great",
			"status": "active",
			"state": "steady",
			"treasury": 200000.0,
			"cash_costs": 1000.0,
			"hq_place_id": "l_gs",
			"dials": {"openness": 3, "tax": 2},
			"levels": {"holdings": 2, "trade": 2, "military": 2},
			"members": [],
			"regions": ["r1"],
		})
	if market_sect_id != "" and market_sect_id != holder_sect_id:
		db.put("sects", {
			"id": market_sect_id,
			"name": "Market Sect",
			"kind": "great",
			"status": "active",
			"state": "steady",
			"treasury": 200000.0,
			"cash_costs": 1000.0,
			"hq_place_id": "l_gs",
			"dials": {"openness": 3, "tax": 2},
			"levels": {"holdings": 2, "trade": 2, "military": 2},
			"members": [],
			"regions": ["r1"],
		})
	if market_sect_id != "":
		var mid: String = WorldEconomy.market_id(market_sect_id)
		db.put(WorldEconomy.TABLE, {
			"id": mid,
			"sect_id": market_sect_id,
			"hub_place_id": "l_gs",
			"primary_market_place_id": "l_gs",
			"regions": {"r1": {"acc": 1.0}},
			"classes": {},
			"crafted": {},
			"pool_start_of_season": 100000.0,
			"turnover_player": 0.0,
			"player": {},
		})
		db.put(MoneyLedger.TABLE, {"id": "pool:" + market_sect_id, "balance": 100000.0})
		db.put(MoneyLedger.TABLE, {"id": "stash:" + market_sect_id, "balance": 5000.0})
	db.put(MoneyLedger.TABLE, {"id": "m_stipends", "by_sect": {}})
	return {"db": db, "place_id": "l_gs", "region_id": "r1"}


func _make_player(db: WorldDB, purse: int = 5000) -> Character:
	var pl := Character.new()
	pl.id = "p_pl"
	pl.name = "Bidder"
	pl.is_player = true
	pl.realm_index = 2
	pl.location_id = "l_gs"
	pl.linh_thach = purse
	db.put("people", {
		"id": "p_pl",
		"name": "Bidder",
		"alive": true,
		"is_player": true,
		"location_id": "l_gs",
		"realm_index": 2,
		"linh_thach": purse,
	})
	return pl


func _make_sword_npc(
	gd: GameData, db: WorldDB, npc_id: String, purse: float, sect_id: String = ""
) -> Dictionary:
	var c := TestFixtures.character({"kim": 85}, 65, 2, 1)
	c.id = npc_id
	c.name = "NPC_" + npc_id
	c.is_player = false
	c.archetype = "kiem_tu"
	c.location_id = "l_gs"
	c.sect_id = sect_id
	c.linh_thach = int(purse)
	var items := ItemFactory.new(gd)
	var cp_rng := RandomNumberGenerator.new()
	cp_rng.seed = RngUtils.stable_hash("mk_live_lot_cp:" + npc_id)
	var main_m: Dictionary = items.cong_phap(cp_rng, 2, ["kim"], "", {"kind": "main"})
	CongPhap.learn(c, main_m)
	c.main_tech = str(main_m.tech_id)
	var rec: Dictionary = c.to_dict()
	rec["linh_thach"] = purse
	rec["npc_traits"] = {"gained": [], "innate": []}
	rec["pill_uses"] = {}
	db.put("people", rec)
	return db.get_record("people", npc_id)


func _make_sword_item(db: WorldDB, owner_id: String, label: String = "Kim Cương Phi Kiếm") -> Dictionary:
	var it: Dictionary = {
		"kind": "artifact",
		"name": label,
		"base": "phi_kiem",
		"tier": 2,
		"grade": 4,
		"element": "kim",
		"unique": true,
		"named": "",
		"attack": 95.0,
		"defense": 20.0,
		"affixes": [{"stat": "artifact_attack_pct", "value": 15.0}],
		"qty": 1,
		"owner_id": owner_id,
	}
	var iid: String = db.add("items", it)
	return db.get_record("items", iid)


func _make_open_auction(db: WorldDB) -> Dictionary:
	var aid: String = db.add(_MarketAuctions.TABLE, {
		"place_id": "l_gs",
		"place_name": "Great Seat",
		"place_kind": "great_seat",
		"is_great_seat": true,
		"region_id": "r1",
		"market_sect_id": "s_hold",
		"holder_sect_id": "s_hold",
		"status": "open",
		"announce_season": 96,
		"fire_season": 100,
		"lots": [],
		"eval_cache": {},
		"resolved_lots": [],
	})
	return db.get_record(_MarketAuctions.TABLE, aid)


func test_auction_pass_settles_rival_lead_at_exact_price_and_advances_lot() -> void:
	var gd := game_data()
	var env := _make_minimal_market_world("s_hold", "s_hold", true)
	var db: WorldDB = env.db
	var pl := _make_player(db, 5000)
	_make_sword_npc(gd, db, "p_rival", 50000.0)
	var auc: Dictionary = _make_open_auction(db)
	var aid: String = str(auc.id)
	var auc_owner: String = _MarketAuctions.auction_owner(aid)
	var sw1: Dictionary = _make_sword_item(db, auc_owner, "Phi Kiếm Nhất")
	var sw2: Dictionary = _make_sword_item(db, auc_owner, "Phi Kiếm Nhị")
	auc["lots"] = [
		{
			"lot_id": "lot_1",
			"item_id": str(sw1.id),
			"consignor_id": "",
			"consignor_sect_id": "",
			"v_appraised": 1000,
			"reserve": 1000,
			"listing_fee": 0,
			"reserved_listing_fee": 0,
			"status": "pending",
		},
		{
			"lot_id": "lot_2",
			"item_id": str(sw2.id),
			"consignor_id": "",
			"consignor_sect_id": "",
			"v_appraised": 500,
			"reserve": 500,
			"listing_fee": 0,
			"reserved_listing_fee": 0,
			"status": "pending",
		},
	]
	auc["eval_cache"] = {
		"p_rival|%s" % str(sw1.id): {"g_eval": 0.80, "n_mirror": 6},
		"p_rival|%s" % str(sw2.id): {"g_eval": 0.70, "n_mirror": 6},
	}

	var ent: Dictionary = _MarketAuctions.auction_enter(gd, db, pl, aid, 100)
	assert_true(bool(ent.ok), "auction_enter succeeded")
	var ls: Dictionary = auc["live_state"]
	assert_eq((ls["bidders"] as Array).size(), 1, "rival entered Lot 0 finalists")
	(ls["bidders"][0] as Dictionary)["wtp_eff"] = 1200

	var pl_before: int = pl.linh_thach
	var rival_before: float = float(db.get_record("people", "p_rival").linh_thach)
	var pool_before: float = float(db.get_record(MoneyLedger.TABLE, "pool:s_hold").balance)
	var money := MoneyLedger.new(db, pl)
	money.open_season()

	var expected_price: int = 1000 + _MarketAuctions.bid_step(gd, 1000)
	var bid_r: Dictionary = _MarketAuctions.auction_bid(gd, db, money, pl, aid, 1000, 100)
	assert_true(bool(bid_r.ok) and not bool(bid_r.lot_settled), "player opened at reserve and rival raised")
	assert_eq(str(ls.leader_id), "p_rival", "rival holds lead after counter-raise")
	assert_eq(int(ls.current_bid), expected_price, "rival counter-raise == reserve + bid_step")

	var pass_r: Dictionary = _MarketAuctions.auction_pass(gd, db, money, pl, aid, 100)
	assert_true(bool(pass_r.ok) and bool(pass_r.lot_settled), "auction_pass settled Lot 0")
	var set0: Dictionary = pass_r.settlement
	assert_eq(str(set0.status), "sold", "Lot 0 settled as sold")
	assert_eq(str(set0.winner_id), "p_rival", "rival won Lot 0")
	assert_eq(int(set0.hammer), expected_price, "rival won at exact counter-raise price")
	assert_eq(str(db.get_record("items", str(sw1.id)).owner_id), "p_rival", "sw1 delivered to rival")
	assert_eq(int(auc["live_state"].lot_idx), 1, "lot_idx advanced to 1")
	assert_eq(str(auc.status), "open", "auction remains open for Lot 1")
	assert_eq(pl.linh_thach, pl_before, "player spent 0 after passing")
	assert_near(rival_before - float(db.get_record("people", "p_rival").linh_thach), float(expected_price), 1e-6, "rival purse delta == exact hammer")
	assert_near(float(db.get_record(MoneyLedger.TABLE, "pool:s_hold").balance) - pool_before, float(expected_price), 1e-6, "house pool delta == exact hammer")
	assert_near(float(money.season_check().gap), 0.0, 1e-6, "MoneyLedger gap == 0")


func test_auction_leave_mid_lot_finishes_active_english_bidding_and_remaining_lots() -> void:
	var gd := game_data()
	var env := _make_minimal_market_world("s_hold", "s_hold", true)
	var db: WorldDB = env.db
	var pl := _make_player(db, 10000)
	_make_sword_npc(gd, db, "p_rival", 50000.0)
	_make_sword_npc(gd, db, "p_second", 50000.0)
	var auc: Dictionary = _make_open_auction(db)
	var aid: String = str(auc.id)
	var auc_owner: String = _MarketAuctions.auction_owner(aid)
	var sw1: Dictionary = _make_sword_item(db, auc_owner, "Phi Kiếm Nhất")
	var sw2: Dictionary = _make_sword_item(db, auc_owner, "Phi Kiếm Nhị")
	# Reserve 5000 sits above fodder cap (0.55 * 6960 = 3828), so g_eval == 0.0 cleanly excludes non-upgrades.
	auc["lots"] = [
		{
			"lot_id": "lot_1",
			"item_id": str(sw1.id),
			"consignor_id": "",
			"consignor_sect_id": "",
			"v_appraised": 6960,
			"reserve": 5000,
			"listing_fee": 0,
			"reserved_listing_fee": 0,
			"status": "pending",
		},
		{
			"lot_id": "lot_2",
			"item_id": str(sw2.id),
			"consignor_id": "",
			"consignor_sect_id": "",
			"v_appraised": 6960,
			"reserve": 5000,
			"listing_fee": 0,
			"reserved_listing_fee": 0,
			"status": "pending",
		},
	]
	# Pre-seed eval_cache so p_rival bids on Lot 0 only and p_second bids on Lot 1 only.
	auc["eval_cache"] = {
		"p_rival|%s" % str(sw1.id): {"g_eval": 0.80, "n_mirror": 6},
		"p_second|%s" % str(sw1.id): {"g_eval": 0.0, "n_mirror": 6},
		"p_rival|%s" % str(sw2.id): {"g_eval": 0.0, "n_mirror": 6},
		"p_second|%s" % str(sw2.id): {"g_eval": 0.85, "n_mirror": 6},
	}

	var ent: Dictionary = _MarketAuctions.auction_enter(gd, db, pl, aid, 100)
	assert_true(bool(ent.ok), "auction_enter succeeded")
	var ls: Dictionary = auc["live_state"]
	assert_eq((ls["bidders"] as Array).size(), 1, "only p_rival entered Lot 0 finalists")
	assert_eq(str((ls["bidders"][0] as Dictionary).npc_id), "p_rival", "Lot 0 finalist is p_rival")
	(ls["bidders"][0] as Dictionary)["wtp_eff"] = 6000

	var pl_before: int = pl.linh_thach
	var rival_before: float = float(db.get_record("people", "p_rival").linh_thach)
	var second_before: float = float(db.get_record("people", "p_second").linh_thach)
	var pool_before: float = float(db.get_record(MoneyLedger.TABLE, "pool:s_hold").balance)
	var money := MoneyLedger.new(db, pl)
	money.open_season()

	var expected_lot1_price: int = 5000 + _MarketAuctions.bid_step(gd, 5000)
	var bid_r: Dictionary = _MarketAuctions.auction_bid(gd, db, money, pl, aid, 5000, 100)
	assert_true(bool(bid_r.ok) and not bool(bid_r.lot_settled), "player bid triggered rival raise on Lot 0")
	assert_eq(str(ls.leader_id), "p_rival", "p_rival leads Lot 0 before player leaves")
	assert_eq(int(ls.current_bid), expected_lot1_price, "Lot 0 lead bid == reserve + bid_step")

	var lv: Dictionary = _MarketAuctions.auction_leave(gd, db, money, pl, aid, 100)
	assert_true(bool(lv.ok), "auction_leave succeeded")
	assert_eq(str(auc.status), "settled", "auction marked settled after leave")
	assert_false(bool(Dictionary(auc.get("live_state", {})).get("active", true)), "live_state deactivated")

	var settled_lots: Array = Array(lv.get("settled_lots", []))
	assert_eq(settled_lots.size(), 2, "both Lot 0 and Lot 1 settled in settled_lots")
	var s0: Dictionary = settled_lots[0]
	var s1: Dictionary = settled_lots[1]
	assert_eq(str(s0.lot_id), "lot_1", "first settled lot is lot_1")
	assert_eq(str(s0.status), "sold", "lot_1 sold")
	assert_eq(str(s0.winner_id), "p_rival", "lot_1 won by active leader p_rival")
	assert_eq(int(s0.hammer), expected_lot1_price, "lot_1 settled at exact active English price")
	assert_eq(str(s1.lot_id), "lot_2", "second settled lot is lot_2")
	assert_eq(str(s1.status), "sold", "lot_2 sold via NPC resolution")
	assert_eq(str(s1.winner_id), "p_second", "lot_2 won by p_second")
	assert_eq(int(s1.hammer), 5000, "sole NPC bidder won lot_2 at exact reserve 5000")

	assert_eq(str(db.get_record("items", str(sw1.id)).owner_id), "p_rival", "sw1 owned by p_rival")
	assert_eq(str(db.get_record("items", str(sw2.id)).owner_id), "p_second", "sw2 owned by p_second")
	assert_eq(pl.linh_thach, pl_before, "player purse unchanged on leave")
	assert_near(rival_before - float(db.get_record("people", "p_rival").linh_thach), float(expected_lot1_price), 1e-6, "p_rival paid exact lot_1 hammer")
	assert_near(second_before - float(db.get_record("people", "p_second").linh_thach), 5000.0, 1e-6, "p_second paid exact lot_2 reserve")
	assert_near(
		float(db.get_record(MoneyLedger.TABLE, "pool:s_hold").balance) - pool_before,
		float(expected_lot1_price + 5000),
		1e-6,
		"house pool gained exact sum of both lot hammers"
	)
	assert_near(float(money.season_check().gap), 0.0, 1e-6, "MoneyLedger gap == 0")


func test_settle_lot_direct_below_reserve_cash_clamp_reverts_to_unsold() -> void:
	var gd := game_data()
	var env := _make_minimal_market_world("s_hold", "s_hold", true)
	var db: WorldDB = env.db
	var pl := _make_player(db, 4960)
	db.put("sects", {
		"id": "s_poor",
		"name": "Bần Tông",
		"kind": "minor",
		"status": "active",
		"state": "steady",
		"treasury": 10000.0,
		"cash_costs": 100.0,
		"hq_place_id": "l_gs",
		"dials": {"openness": 3, "tax": 2},
		"levels": {"holdings": 1, "trade": 1, "military": 1},
		"members": ["p_broke"],
		"regions": ["r1"],
	})
	_make_sword_npc(gd, db, "p_consignor", 2000.0)
	_make_sword_npc(gd, db, "p_broke", 300.0, "s_poor")
	_make_sword_npc(gd, db, "p_zero", 0.0)

	var auc: Dictionary = _make_open_auction(db)
	var aid: String = str(auc.id)
	var auc_owner: String = _MarketAuctions.auction_owner(aid)
	var sw_npc: Dictionary = _make_sword_item(db, auc_owner, "Ký Gửi Kiếm")
	sw_npc["consigned_auction_id"] = aid
	var sw_pl: Dictionary = _make_sword_item(db, auc_owner, "Bản Mệnh Kiếm")
	sw_pl["consigned_auction_id"] = aid

	var lot_npc := {
		"lot_id": "lot_npc",
		"item_id": str(sw_npc.id),
		"consignor_id": "p_consignor",
		"consignor_sect_id": "",
		"v_appraised": 1500,
		"reserve": 1000,
		"listing_fee": 0,
		"reserved_listing_fee": 0,
		"status": "pending",
	}
	var lot_pl := {
		"lot_id": "lot_pl",
		"item_id": str(sw_pl.id),
		"consignor_id": pl.id,
		"consignor_sect_id": "",
		"v_appraised": 1500,
		"reserve": 1000,
		"listing_fee": 40,
		"reserved_listing_fee": 40,
		"status": "pending",
	}
	auc["lots"] = [lot_npc, lot_pl]

	var money := MoneyLedger.new(db, pl)
	money.open_season()

	# Case A: NPC winner declared bid >= reserve (1200 >= 1000), but actual purse (300) + sect budget (200) = 500 < 1000.
	var sect_budgets := {"s_poor": 200}
	var res_a: Dictionary = _MarketAuctions.settle_lot_direct(
		gd,
		db,
		money,
		pl,
		auc,
		lot_npc,
		{"npc_id": "p_broke", "cash_max": 1000, "sect_id": "s_poor"},
		1200,
		100,
		sect_budgets,
		true
	)
	assert_eq(str(res_a.status), "unsold", "clamped hammer < reserve reverts NPC lot to unsold")
	assert_eq(int(res_a.hammer), 0, "reverted lot hammer == 0")
	assert_eq(str(res_a.winner_id), "", "reverted lot has empty winner_id")
	assert_eq(res_a.legs, [0, 0, 0, 0], "reverted lot moves zero money legs")
	assert_eq(str(db.get_record("items", str(sw_npc.id)).owner_id), "p_consignor", "item returned to NPC consignor")
	assert_false(db.get_record("items", str(sw_npc.id)).has("consigned_auction_id"), "consigned flag cleared on return")
	assert_near(float(db.get_record("people", "p_broke").linh_thach), 300.0, 1e-6, "winner purse untouched")
	assert_near(float(db.get_record("sects", "s_poor").treasury), 10000.0, 1e-6, "winner sect treasury untouched")
	assert_eq(int(sect_budgets["s_poor"]), 200, "winner sect remaining budget untouched")
	assert_near(float(db.get_record("people", "p_consignor").linh_thach), 2000.0, 1e-6, "consignor purse untouched")
	assert_near(float(money.season_check().gap), 0.0, 1e-6, "MoneyLedger gap == 0 after NPC lot reversion")

	# Case B: Player-consigned lot with 0-purse NPC winner -> reverts to unsold, item returned to player, deposit/fee intact.
	var hold_before: float = float(db.get_record("sects", "s_hold").treasury)
	var res_b: Dictionary = _MarketAuctions.settle_lot_direct(
		gd,
		db,
		money,
		pl,
		auc,
		lot_pl,
		{"npc_id": "p_zero", "cash_max": 1000, "sect_id": ""},
		1000,
		100,
		{},
		true
	)
	assert_eq(str(res_b.status), "unsold", "0-cash clamped winner reverts player lot to unsold")
	assert_eq(int(res_b.hammer), 0, "reverted player lot hammer == 0")
	assert_eq(str(db.get_record("items", str(sw_pl.id)).owner_id), pl.id, "player item returned to player inventory")
	assert_eq(int(lot_pl.reserved_listing_fee), 0, "reserved_listing_fee cleared")
	assert_eq(pl.linh_thach, 4960, "player keeps original net purse (deposit restored, single unsold listing fee paid)")
	assert_near(float(db.get_record("sects", "s_hold").treasury) - hold_before, 40.0, 1e-6, "holding sect received exact unsold listing fee")
	assert_near(float(db.get_record("people", "p_zero").linh_thach), 0.0, 1e-6, "0-cash winner untouched")
	assert_near(float(money.season_check().gap), 0.0, 1e-6, "MoneyLedger gap == 0 after player lot reversion")
