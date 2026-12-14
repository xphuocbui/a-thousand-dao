extends DaoTestSuite
## Wave 1 Lane W1-C (2026-12-14 Gameplay & Game Feel Polish Campaign) regression tests:
##   1. Macro Economy P_max Ceiling Cure (adaptive workshop re-weighting & macro herb fallback,
##      shortage plan_next unblock, inter-market crafted flows, special1 upkeep relief, chronic shortage events)
##   2. Crafting Margin Cure (tiered Alchemy furnace fuel 0.05..0.20, Talisman ink_frac 0.44)
##   3. Auction House Revival (0.90 house reserve, returning unsold lot discount, 10 Grand Auction venue
##      specialty categories, personal feud rival spite-bids capped at 1.45x / cash_max, Jump Bid & Proxy Max Bid)
##   4. Conserved Hắc Thị Shadow Desk (embargo-bypassing fence_item & shadow_showcase_lots/buy_shadow_lot,
##      strict MoneyLedger |gap| == 0, scandal_risk standing & thien_xu_heat)
##   5. Great Projects Sink Un-Stall (<= 1 unbuilt cap, tc1 <= 24 * budget_cap horizon guard,
##      pinned_wonder_id priority, completed-wonder Refinement un-stall)
##   6. Sect Treasury Anti-Flip Live p_loc Fix (blocks profit flips in P > 1.3 markets for both 3-arg & 4-arg callers)

const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")
const _MarketAuctionsBidding := preload("res://src/gameplay/economy/market_auctions_bidding.gd")
const _QuestGenerator := preload("res://src/gameplay/quests/quest_generator.gd")


func _make_minimal_market_env(
	place_cid: int = 42, openness: int = 3, pool_balance: float = 100000.0, is_great_seat: bool = true
) -> Dictionary:
	var db := WorldDB.new()
	_MarketAuctions.clear_caches()
	db.put("world", {"id": "w_meta", "seed": "20261214", "year": 1210, "season": 1})
	db.put("regions", {
		"id": "r1", "name": "Test Region", "holder": "s_hold",
		"places": ["pl_1"], "price_index": {}, "centre_tile": [10, 10],
	})
	db.put("places", {
		"id": "pl_1",
		"continent_id": place_cid,
		"name": "Thu Trì Thành" if place_cid == 42 else ("Vật Hoa Thị" if place_cid == 50 else "Test Seat"),
		"kind": "great_seat" if is_great_seat else "city",
		"market": true,
		"region_id": "r1",
		"holder": "s_hold",
		"sect_id": "s_hold",
		"density": 1.6,
		"tile": [10, 10],
	})
	db.put("sects", {
		"id": "s_hold",
		"key": "thinh_vu",
		"name": "Thính Vũ Lâu",
		"kind": "great",
		"status": "active",
		"state": "steady",
		"treasury": 200000.0,
		"cash_costs": 1000.0,
		"hq_place_id": "pl_1",
		"dials": {"openness": openness, "tax": 2},
		"levels": {"holdings": 4, "institutions": 4, "trade": 4, "military": 4},
		"members": [],
		"regions": ["r1"],
		"wars": [],
	})
	db.put("sects", {
		"id": "s_tx",
		"key": "thien_xu",
		"name": "Thiên Xu Tông",
		"kind": "great",
		"status": "active",
		"state": "steady",
		"treasury": 200000.0,
		"cash_costs": 1000.0,
		"hq_place_id": "pl_1",
		"dials": {"openness": 3, "tax": 2},
		"levels": {"holdings": 4, "institutions": 4, "trade": 4, "military": 4},
		"members": [],
		"regions": [],
		"wars": [],
	})
	var mid: String = WorldEconomy.market_id("s_hold")
	db.put(WorldEconomy.TABLE, {
		"id": mid,
		"sect_id": "s_hold",
		"hub_place_id": "pl_1",
		"primary_market_place_id": "pl_1",
		"hub_tile": [10, 10],
		"regions": {"r1": {"d": 0.0, "acc": 1.0, "p_loc": {}}},
		"classes": {},
		"crafted": {},
		"fill": [1.0, 1.0, 1.0, 1.0, 1.0],
		"pool_start_of_season": pool_balance,
		"turnover_player": 0.0,
		"player": {},
		"season": 1,
	})
	db.put(MoneyLedger.TABLE, {"id": "pool:s_hold", "balance": pool_balance})
	db.put(MoneyLedger.TABLE, {"id": "stash:s_hold", "balance": 5000.0})
	db.put(MoneyLedger.TABLE, {"id": "m_stipends", "by_sect": {}})
	return {"db": db, "place_id": "pl_1", "market_id": mid, "sect_id": "s_hold"}


func _make_player(db: WorldDB, purse: int = 20000, place_id: String = "pl_1") -> Character:
	var pl := Character.new()
	pl.id = "p_pl"
	pl.name = "Hàn Lập"
	pl.is_player = true
	pl.alive = true
	pl.realm_index = 2
	pl.location_id = place_id
	pl.linh_thach = purse
	db.put("people", {
		"id": "p_pl",
		"name": "Hàn Lập",
		"alive": true,
		"is_player": true,
		"location_id": place_id,
		"realm_index": 2,
		"linh_thach": purse,
	})
	return pl


func _make_sword_npc(gd: GameData, db: WorldDB, npc_id: String, purse: float, place_id: String = "pl_1") -> Dictionary:
	var c := TestFixtures.character({"kim": 85}, 65, 2, 1)
	c.id = npc_id
	c.name = "Rival_" + npc_id
	c.is_player = false
	c.archetype = "kiem_tu"
	c.location_id = place_id
	c.linh_thach = int(purse)
	var items := ItemFactory.new(gd)
	var cp_rng := RandomNumberGenerator.new()
	cp_rng.seed = RngUtils.stable_hash("r2_auc_cp:" + npc_id)
	var main_m: Dictionary = items.cong_phap(cp_rng, 2, ["kim"], "", {"kind": "main"})
	CongPhap.learn(c, main_m)
	c.main_tech = str(main_m.tech_id)
	var rec: Dictionary = c.to_dict()
	rec["linh_thach"] = purse
	rec["npc_traits"] = {"gained": [], "innate": []}
	rec["pill_uses"] = {}
	db.put("people", rec)
	return db.get_record("people", npc_id)


# --- 1. Macro Economy P_max Ceiling Cure & Chronic Shortage Events ----------------

func test_craft_economy_plan_next_unblocks_on_shortage_and_preserves_normal_freeze() -> void:
	var cfg: Dictionary = game_data().file("economy")
	# Normal cover (1.5 >= c_short 0.5) with fill < fill_tol still freezes plan (Formula F parity).
	var norm: Dictionary = CraftEconomy.plan_next(cfg, 2000.0, 2000.0, 1.30 / 1.02, 1.5, 0.5)
	assert_near(float(norm.plan), 2000.0, 1e-6, "cover >= c_short still freezes expansion below fill_tol")
	# Severe shortage (cover 0.1 < c_short 0.5) with partial local inputs (fill 0.5) expands softly.
	var short_r: Dictionary = CraftEconomy.plan_next(cfg, 2000.0, 2000.0, 2.0, 0.1, 0.5)
	assert_true(float(short_r.plan) > 2000.0, "severe shortage with positive fill unblocks workshop expansion")
	assert_true(float(short_r.plan) <= 2000.0 * float(cfg.crafted.delta_p) + 1e-6, "expansion still respects delta_p")
	# Zero local inputs (fill == 0.0) does not blindly expand.
	var zero_f: Dictionary = CraftEconomy.plan_next(cfg, 2000.0, 2000.0, 2.0, 0.1, 0.0)
	assert_near(float(zero_f.plan), 2000.0, 1e-6, "zero fill still does not expand blindly")


func test_adaptive_workshop_reweighting_prevents_specialty_herb_starvation() -> void:
	var gd := game_data()
	var env := _make_minimal_market_env()
	var db: WorldDB = env.db
	var m: Dictionary = db.get_record(WorldEconomy.TABLE, str(env.market_id))
	# Provide ONLY common herb1 (ngung_khi_thao) and herb2 (bang_tam_thao) — ZERO r4-r6 specialty herbs!
	m["crafted"] = {
		"pill5": {
			"kind": "pill", "tier": 5, "p": 2.2, "plan": 1000.0, "plan_ref": 1000.0,
			"fill": 0.5, "stock": 0.0, "s": 0.0, "d": 1000.0, "cover": 0.0, "d_min": 60.0,
		},
	}
	var pre := {
		str(env.market_id): {
			"herb1": {"ex": {"ngung_khi_thao": 1.0}, "x_pre": {"ngung_khi_thao": 50000.0}, "bought": {}, "d": 0.0},
			"herb2": {"ex": {"bang_tam_thao": 1.0}, "x_pre": {"bang_tam_thao": 50000.0}, "bought": {}, "d": 0.0},
			"herb3": {"ex": {}, "x_pre": {}, "bought": {}, "d": 0.0},
		}
	}
	CraftEconomy.draw_inputs(gd, db, pre, [m])
	var p5: Dictionary = m.crafted["pill5"]
	assert_true(float(p5.get("out", 0.0)) > 500.0, "pill5 workshop adapts via local herb pool instead of starving to 0")
	assert_true(float(p5.get("fill_now", 0.0)) > 0.5, "fill_now recovers cleanly above 0.5")


func test_crafted_flows_move_surplus_and_conserve_money_ledger() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "seed": "77", "year": 1205, "season": 0})
	for idx in [1, 2]:
		var sid: String = "s%d" % idx
		var pid: String = "pl%d" % idx
		var rid: String = "r%d" % idx
		db.put("regions", {"id": rid, "holder": sid, "places": [pid], "centre_tile": [idx * 10, 10], "price_index": {}})
		db.put("places", {"id": pid, "kind": "great_seat", "market": true, "region_id": rid, "holder": sid, "sect_id": sid, "tile": [idx * 10, 10]})
		db.put("sects", {
			"id": sid, "kind": "great", "status": "active", "treasury": 50000.0,
			"hq_place_id": pid, "dials": {"openness": 4, "tax": 2},
			"levels": {"trade": 4, "military": 4, "holdings": 4, "institutions": 4}, "wars": [], "regions": [rid],
		})
		db.put(MoneyLedger.TABLE, {"id": "pool:" + sid, "balance": 50000.0})
		db.put(WorldEconomy.TABLE, {
			"id": WorldEconomy.market_id(sid), "sect_id": sid, "hub_place_id": pid, "primary_market_place_id": pid,
			"hub_tile": [idx * 10, 10], "regions": {rid: {"d": 0.0, "p_loc": {}}},
			"classes": {},
			"crafted": {
				"pill3": {
					"kind": "pill", "tier": 3,
					"p": 0.90 if idx == 1 else 2.10,
					"stock": 4000.0 if idx == 1 else 0.0,
					"out": 2000.0 if idx == 1 else 100.0,
					"d": 500.0 if idx == 1 else 1200.0,
					"d_min": 40.0, "cover": 5.0 if idx == 1 else 0.1,
					"plan": 1000.0, "plan_ref": 1000.0, "fill": 1.0,
				}
			},
			"fill": [1.0, 1.0, 1.0, 1.0, 1.0], "player": {}, "season": 1,
		})
	db.put(WorldEconomy.TABLE, {
		"id": "mk_links",
		"links": [{"a": "mk:s1", "b": "mk:s2", "d": 15.0, "array": false, "flow_ab": 0.0, "flow_ba": 0.0}]
	})
	var money := MoneyLedger.new(db)
	money.open_season()
	WorldEconomy._flows(gd, db, money, {"mk:s1": {}, "mk:s2": {}})
	var m1_p3: Dictionary = db.get_record(WorldEconomy.TABLE, "mk:s1").crafted.pill3
	var m2_p3: Dictionary = db.get_record(WorldEconomy.TABLE, "mk:s2").crafted.pill3
	assert_true(float(m1_p3.get("exp_flow", 0.0)) > 0.0, "low-price market exports crafted pill3 surplus")
	assert_near(float(m1_p3.get("exp_flow", 0.0)), float(m2_p3.get("imp_flow", 0.0)), 1e-6, "crafted export == import")
	assert_near(float(money.season_check().gap), 0.0, 1e-6, "crafted flows conserve MoneyLedger gap == 0")


func test_chronic_shortage_streak_logs_shortage_event_with_cooldown() -> void:
	var gd := game_data()
	var env := _make_minimal_market_env()
	var db: WorldDB = env.db
	var m: Dictionary = db.get_record(WorldEconomy.TABLE, str(env.market_id))
	var cfg: Dictionary = gd.file(WorldEconomy.FILE)
	m["crafted"] = {
		"pill4": {"kind": "pill", "tier": 4, "p": float(cfg.classes.p_max.pill), "d": 500.0, "cover": 0.1}
	}
	var count_shortages := func() -> int:
		var n: int = 0
		for ev in db.all("events"):
			if str(ev.get("type", "")) == "shortage":
				n += 1
		return n
	for step_s in range(1, 5):
		m["season"] = step_s
		WorldEconomy._track_chronic_shortages(gd, db, cfg, [m])
	assert_eq(count_shortages.call(), 1, "4 consecutive ceiling seasons emit 1 shortage event")
	var evs: Array = db.all("events").filter(func(e): return str(e.get("type", "")) == "shortage")
	assert_eq(_QuestGenerator.classify_fact_kind(evs[0]), "shortage", "shortage event matches quest_generator fact_kinds")
	# Next season inside cooldown does not spam another event.
	m["season"] = 5
	WorldEconomy._track_chronic_shortages(gd, db, cfg, [m])
	assert_eq(count_shortages.call(), 1, "cooldown prevents duplicate shortage event spam")


# --- 2. Crafting Margin Cure (Tiered Alchemy Fuel & Talisman ink_frac 0.44) ------

func test_tiered_alchemy_fuel_and_talisman_ink_frac() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var alch := Alchemy.new(gd, db, ItemFactory.new(gd))
	assert_near(Alchemy.fuel_frac_for_recipe(gd, gd.recipe("tu_khi_dan")), 0.05, 1e-9, "T0 pill1 fuel_frac == 0.05")
	assert_near(Alchemy.fuel_frac_for_recipe(gd, gd.recipe("hoang_long_dan")), 0.05, 1e-9, "T1 pill2 fuel_frac == 0.05")
	assert_near(Alchemy.fuel_frac_for_recipe(gd, gd.recipe("ngoc_tuy_dan")), 0.10, 1e-9, "T2 pill3 fuel_frac == 0.10")
	assert_near(Alchemy.fuel_frac_for_recipe(gd, gd.recipe("thanh_lo_nguyen_dan")), 0.15, 1e-9, "T3 pill4 fuel_frac == 0.15")
	assert_near(Alchemy.fuel_frac_for_recipe(gd, gd.recipe("thai_thanh_hoa_dan")), 0.20, 1e-9, "T4 pill5 fuel_frac == 0.20")
	assert_eq(alch.fuel(gd.recipe("thai_thanh_hoa_dan")), 4400, "T4 thai_thanh_hoa_dan burns 20% = 4,400 LT fuel")
	assert_eq(alch.fuel(gd.recipe("hoa_than_dan")), 0, "breakthrough pill still burns 0 fuel")
	var ct: Dictionary = gd.file("crafting_talismans")
	assert_near(float(ct.ink_frac), 0.44, 1e-9, "crafting_talismans.ink_frac trimmed to 0.44")


# --- 3. Auction House Revival: Reserve 0.90, Venue Specialties, Feud Spite-Bid, Jump/Proxy ---

func test_auction_reserve_returning_discount_and_grand_venue_specialties() -> void:
	var gd := game_data()
	assert_near(float(_MarketAuctions.config(gd).get("house_reserve_mult", 0.0)), 0.90, 1e-9, "house_reserve_mult == 0.90")
	assert_eq(_MarketAuctions.house_reserve_of(gd, 1000), 900, "house reserve is 0.90x")
	assert_eq(_MarketAuctions.returning_lot_reserve_of(gd, 1000, 1), 800, "returning unsold lot reserve is 0.80x")

	var venues: Array = Array(gd.file(WorldEconomy.FILE).get("grand_auctions", {}).get("venues", []))
	assert_eq(venues.size(), 10, "all 10 Grand Auction venues authored in economy.json")
	for v_v in venues:
		var v: Dictionary = v_v as Dictionary
		var synth_place := {"id": "pl_v", "continent_id": int(v.place_id), "name": str(v.place_name)}
		var specs: Array[String] = _MarketAuctions.venue_specialty_categories(gd, synth_place)
		assert_false(specs.is_empty(), "Grand Venue %s resolves non-empty specialty_categories" % str(v.place_name))

	# Verify Vật Hoa Thị (place_id 50) heavily favors its specialties (artifact/storage/treasure/beast_egg).
	var vh_place := {"id": "pl_50", "continent_id": 50, "name": "Vật Hoa Thị"}
	var arng := RandomNumberGenerator.new()
	arng.seed = 424242
	var spec_hits: int = 0
	var vh_specs: Array[String] = _MarketAuctions.venue_specialty_categories(gd, vh_place)
	for _i in 100:
		var cat: String = _MarketAuctions.pick_house_category_for_place(gd, arng, vh_place)
		if vh_specs.has(cat):
			spec_hits += 1
	assert_true(spec_hits >= 70, "Vật Hoa Thị heavily favors its signature categories (%d/100)" % spec_hits)


func test_auction_feud_spite_bid_jump_bid_and_proxy_max_bid_conserve_ledger() -> void:
	var gd := game_data()
	var env := _make_minimal_market_env(50, 3, 100000.0, true)
	var db: WorldDB = env.db
	var pl: Character = _make_player(db, 10000, "pl_1")
	_make_sword_npc(gd, db, "p_feud", 20000.0, "pl_1")
	# Give p_feud a blood feud tie against the player.
	var pair: Array = ["p_feud", pl.id]
	pair.sort()
	db.put("ties", {
		"id": "%s|%s" % [pair[0], pair[1]],
		"a": pair[0], "b": pair[1],
		"pin": {}, "soft": {}, "debt": {}, "favour": "",
		"feud": {"p_feud": {"since": 10, "reason": "slain_kin"}},
	})
	assert_true(_MarketAuctionsBidding.npc_has_feud_with(db, "p_feud", pl.id), "feud tie detected")

	var aid: String = db.add(_MarketAuctions.TABLE, {
		"place_id": "pl_1", "place_name": "Vật Hoa Thị", "place_kind": "great_seat",
		"is_great_seat": true, "region_id": "r1", "market_sect_id": "s_hold", "holder_sect_id": "s_hold",
		"status": "open", "announce_season": 96, "fire_season": 100, "lots": [], "eval_cache": {}, "resolved_lots": [],
	})
	var auc: Dictionary = db.get_record(_MarketAuctions.TABLE, aid)
	var auc_owner: String = _MarketAuctions.auction_owner(aid)
	var sw_id: String = db.add("items", {
		"kind": "artifact", "name": "Xích Diễm Kiếm", "base": "phi_kiem", "tier": 2, "grade": 3,
		"element": "kim", "unique": true, "attack": 80.0, "defense": 15.0, "qty": 1, "owner_id": auc_owner,
	})
	auc["lots"] = [{
		"lot_id": "lot_1", "item_id": sw_id, "consignor_id": "", "consignor_sect_id": "",
		"v_appraised": 1000, "reserve": 900, "listing_fee": 0, "reserved_listing_fee": 0, "status": "pending",
	}]
	var ent: Dictionary = _MarketAuctions.auction_enter(gd, db, pl, aid, 100)
	assert_true(bool(ent.ok), "entered open auction")
	var ls: Dictionary = auc["live_state"]
	# Force rival normal wtp_eff to 1000 (< jump bid), so only spite-bid (up to 1450) can respond!
	var found_feud: bool = false
	for b_v in Array(ls.bidders):
		if str((b_v as Dictionary).get("npc_id", "")) == "p_feud":
			(b_v as Dictionary)["wtp_eff"] = 1000
			(b_v as Dictionary)["cash_max"] = 5000
			found_feud = true
	assert_true(found_feud, "feud rival is seated in bidders list")

	var money := MoneyLedger.new(db, pl)
	money.open_season()
	# Player opens with +30% Jump Bid (ceil(900 * 1.30) = 1170), above rival's normal 1000 WTP.
	var jres: Dictionary = _MarketAuctions.auction_jump_bid(gd, db, money, pl, aid, 0.30, 100)
	assert_true(bool(jres.ok) and bool(jres.jump_bid), "jump bid succeeded")
	assert_eq(int(jres.jump_amount), 1170, "+30% jump bid from 900 reserve == 1170")
	assert_false(bool(jres.lot_settled), "feud rival counter-bid keeps lot open")
	assert_true(bool(jres.spite_bid), "rival stretch past 1000 WTP tagged spite_bid == true")
	assert_eq(str(jres.leader_id), "p_feud", "feud rival holds lead on spite bid")
	assert_true(int(jres.current_bid) <= 1450, "spite bid respects 1.45x hard cap (1450)")

	# Proxy Max Bid at 1300 gets outbid by feud rival (up to 1450), pausing cleanly!
	var p_low: Dictionary = _MarketAuctions.auction_proxy_bid(gd, db, money, pl, aid, 1300, 100)
	assert_true(bool(p_low.ok) and bool(p_low.proxy_outbid), "proxy max 1300 pauses when rival pushes past")
	assert_true(bool(p_low.spite_bid_triggered), "proxy reports spite_bid_triggered")

	# Proxy Max Bid at 1600 pushes past rival's 1450 hard cap and wins the lot!
	var p_win: Dictionary = _MarketAuctions.auction_proxy_bid(gd, db, money, pl, aid, 1600, 100)
	assert_true(bool(p_win.ok) and bool(p_win.lot_settled), "proxy max 1600 wins lot past 1450 spite cap")
	assert_eq(str(p_win.settlement.winner_id), pl.id, "player won lot")
	assert_true(int(p_win.settlement.hammer) <= 1600, "hammer <= proxy max")
	assert_near(float(money.season_check().gap), 0.0, 1e-6, "MoneyLedger gap == 0 after jump/spite/proxy auction")


# --- 4. Conserved Hắc Thị Shadow Desk Backend ------------------------------------

func test_black_market_shadow_desk_bypasses_embargo_conserves_money_and_rolls_scandal() -> void:
	var gd := game_data()
	# Thu Trì Thành (place_id 42 = Dạ Vũ Hắc Thị) under FULL SECT EMBARGO (openness = 0)!
	var env := _make_minimal_market_env(42, 0, 50000.0, false)
	var db: WorldDB = env.db
	var pl: Character = _make_player(db, 30000, "pl_1")
	var items := ItemFactory.new(gd)
	var mkt := Market.new(gd, db, items)

	# Normal public market is blocked by embargo, but Hắc Thị Shadow Desk stays open!
	assert_false(bool(mkt.market_access_check("pl_1", "").ok), "public market is embargoed")
	assert_true(bool(mkt.black_market_access_check("pl_1").ok), "Hắc Thị Shadow Desk bypasses embargo")

	# 1) Shadow Showcase Lots: 2-3 contraband-tagged lots at markup_mult (1.40x for Dạ Vũ Hắc Thị).
	var lots: Array = mkt.shadow_showcase_lots("pl_1", 1210, 1, 999)
	assert_true(lots.size() >= 2 and lots.size() <= 3, "2-3 shadow showcase lots generated")
	var hub_tags: Array = ["demonic_pill", "rare_venom", "soul_slip", "unrecorded_manual"]
	for l_v in lots:
		var l: Dictionary = l_v as Dictionary
		assert_true(hub_tags.has(str(l.contraband_tag)), "lot carries authored hub contraband tag")
		assert_near(float(l.markup_mult), 1.4, 1e-6, "Dạ Vũ Hắc Thị markup_mult == 1.4")

	var money := MoneyLedger.new(db, pl)
	money.open_season()
	var pool_before: float = money.balance("pool:s_hold")
	var buy_r: Dictionary = mkt.buy_shadow_lot(
		pl, "pl_1", str((lots[0] as Dictionary).lot_id), 1210, 1, {"scandal_roll_override": 0.99, "game_seed": 999}
	)
	assert_true(bool(buy_r.ok), "buy_shadow_lot succeeded under embargo: %s" % str(buy_r.get("message", "")))
	assert_false(bool(buy_r.scandal.busted), "clean roll 0.99 avoids scandal")
	assert_near(money.balance("pool:s_hold") - pool_before, float(buy_r.paid), 1e-6, "payment enters local pool")
	assert_near(float(money.season_check().gap), 0.0, 1e-6, "buy_shadow_lot conserves MoneyLedger gap == 0")

	# 2) Fence forbidden / provenance-capped gear at 0.75x with forced scandal bust (roll 0.01 < 0.20).
	var hot_id: String = db.add("items", {
		"kind": "artifact", "name": "Huyết Sát Đao", "base": "dao", "tier": 2, "grade": 2,
		"element": "hoa", "attack": 60.0, "defense": 10.0, "qty": 1, "owner_id": pl.id,
		"shelf_origin": true, "sect_owner_id": "s_tx",
	})
	var pool_mid: float = money.balance("pool:s_hold")
	var fence_r: Dictionary = mkt.fence_item(pl, "pl_1", hot_id, {"scandal_roll_override": 0.01, "year": 1210, "season": 1})
	assert_true(bool(fence_r.ok), "fence_item succeeded: %s" % str(fence_r.get("message", "")))
	assert_near(float(fence_r.fence_buyback_mult), 0.75, 1e-6, "Dạ Vũ Hắc Thị fence_buyback_mult == 0.75")
	assert_near(pool_mid - money.balance("pool:s_hold"), float(fence_r.paid), 1e-6, "fence paid from pool (zero minting)")
	assert_true(bool(fence_r.scandal.busted), "roll 0.01 < 0.20 triggers scandal bust")
	assert_true(int(fence_r.scandal.thien_xu_heat) >= 1, "scandal bust raises thien_xu_heat")
	assert_true(float(fence_r.scandal.standing_delta) < 0.0, "scandal bust penalizes sovereign sect standing")
	assert_near(float(money.season_check().gap), 0.0, 1e-6, "fence_item conserves MoneyLedger gap == 0")

	# Non-hub settlement refuses shadow desk cleanly.
	db.put("places", {"id": "pl_norm", "continent_id": 9999, "name": "Plain Town", "kind": "town", "market": true, "region_id": "r1"})
	assert_eq(str(mkt.black_market_access_check("pl_norm").reason), "not_black_market", "non-hub refuses shadow desk")


# --- 5. Great Projects Sink Un-Stall ----------------------------------------------

func test_great_projects_horizon_guard_unbuilt_cap_and_pinned_wonder_refinement() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "seed": "20261214", "year": 1210, "season": 0})
	db.put("regions", {"id": "r1", "holder": "s_poor", "places": ["pl_p1"]})
	db.put("provinces", {
		"id": "v_p1", "region_id": "r1", "kind": "settlement", "seat_kind": "minor_seat",
		"seat_place": "pl_p1", "places": ["pl_p1"], "river_tiles": 2, "coast": false,
		"land": {"grassland": 1.0}, "elev_max": 200.0,
	})
	db.put("places", {
		"id": "pl_p1", "continent_id": 2001, "province_id": "v_p1", "region_id": "r1",
		"name": "Broke Seat", "kind": "minor_seat", "sect_id": "s_poor", "holder": "s_poor",
		"density": 1.2, "biome": "grassland", "river": true,
	})
	db.put("sects", {
		"id": "s_poor", "name": "Poor Sect", "kind": "minor", "status": "active", "state": "steady",
		"treasury": 50000.0, "levels": {"holdings": 2, "institutions": 2, "military": 2, "trade": 2},
		"wars": [], "hq_place_id": "pl_p1",
	})
	# Tiny budget_cap (t_track=400 -> budget_cap=100; 24 * 100 = 2,400 < Stage 1 cost 8,000+): horizon guard blocks founding!
	# Note arg order: (gd, db, sect, t_track, burned, goods_frac, reserve_v, tr_before, year, season_i).
	var alloc_poor: Dictionary = GreatProjects.plan_sect_allocation(
		gd, db, db.get_record("sects", "s_poor"), 400.0, 200.0, 0.5, 1000.0, 50000.0, 1210, 0
	)
	assert_eq(int(alloc_poor.npc_alloc), 0, "horizon guard blocks broke sect from founding impossible Stage-1 hole")
	assert_eq(db.count(GreatProjects.TABLE), 0, "zero unbuilt holes founded by broke minor sect")

	# Rich Great Sect with completed Stage-3 dan_lo AND a second empty place: pinned_wonder_id channels straight into Refinement!
	db.put("regions", {"id": "r2", "holder": "s_rich", "places": ["pl_r1", "pl_r2"]})
	db.put("provinces", {
		"id": "v_r1", "region_id": "r2", "kind": "settlement", "seat_kind": "great_seat",
		"seat_place": "pl_r1", "places": ["pl_r1", "pl_r2"], "river_tiles": 5, "coast": false,
		"land": {"grassland": 1.0}, "elev_max": 300.0,
	})
	db.put("places", {
		"id": "pl_r1", "continent_id": 2002, "province_id": "v_r1", "region_id": "r2",
		"name": "Grand Seat", "kind": "great_seat", "sect_id": "s_rich", "holder": "s_rich",
		"density": 1.6, "biome": "highland", "river": true,
	})
	db.put("places", {
		"id": "pl_r2", "continent_id": 2003, "province_id": "v_r1", "region_id": "r2",
		"name": "Side Town", "kind": "city", "sect_id": "s_rich", "holder": "s_rich",
		"density": 1.2, "biome": "grassland", "river": true,
	})
	db.put("sects", {
		"id": "s_rich", "name": "Grand Sect", "kind": "great", "status": "active", "state": "thriving",
		"treasury": 500000.0, "levels": {"holdings": 10, "institutions": 10, "military": 10, "trade": 10},
		"wars": [], "hq_place_id": "pl_r1", "pinned_wonder_id": "pl_r1",
	})
	var n_dan_lo: int = GreatProjects.stage_count(gd, "dan_lo")
	db.put(GreatProjects.TABLE, GreatProjects.make_record("pl_r1", 2002, "v_r1", "dan_lo", n_dan_lo, {
		"standing_state": GreatProjects.STANDING_INTACT,
		"work_phase": GreatProjects.PHASE_IDLE,
		"refinement": 0,
	}))
	var alloc_rich: Dictionary = GreatProjects.plan_sect_allocation(
		gd, db, db.get_record("sects", "s_rich"), 100000.0, 50000.0, 0.5, 10000.0, 500000.0, 1210, 0
	)
	assert_eq(str(alloc_rich.place_id), "pl_r1", "pinned_wonder_id channels allocation into pl_r1")
	assert_true(int(alloc_rich.npc_alloc) > 0, "rich sect allocates toward Refinement")
	assert_eq(str(GreatProjects.place_record(db, "pl_r1").get("work_mode", "")), GreatProjects.MODE_REFINEMENT, "opened MODE_REFINEMENT on completed wonder")


# --- 6. Sect Treasury Anti-Flip Live p_loc Fix ------------------------------------

func test_sect_treasury_anti_flip_uses_live_p_loc() -> void:
	var gd := game_data()
	var env := _make_minimal_market_env(50, 3, 100000.0, true)
	var db: WorldDB = env.db
	var sect: Dictionary = db.get_record("sects", "s_hold")
	var reg: Dictionary = db.get_record("regions", "r1")
	# Simulate a high-price regional spike (P = 2.2x across pills/herbs/ores).
	var hot_pi := {
		"pill": 2.2, "pill1": 2.2, "pill2": 2.2, "pill3": 2.2, "pill4": 2.2, "pill5": 2.2,
		"herb": 2.0, "herb1": 2.0, "herb2": 2.0, "herb3": 2.0,
		"ore": 2.0, "ore1": 2.0, "ore2": 2.0, "beast": 2.0, "beast1": 2.0, "beast2": 2.0,
		"special": 2.0, "special1": 2.0, "special2": 2.0,
	}
	reg["price_index"] = hot_pi
	sect["local_price_index"] = hot_pi.duplicate()

	var econ_cfg: Dictionary = gd.file(WorldEconomy.FILE)
	var factory := ItemFactory.new(gd)
	# Test both 4-arg (db passed) AND 3-arg (legacy callers reading sect.local_price_index) parity!
	for stock in [
		SectEconomy.treasury_stock_for(sect, 12, gd, db),
		SectEconomy.treasury_stock_for(sect, 12, gd),
	]:
		assert_true(stock.size() >= 3, "treasury stock populated")
		for entry_v in stock:
			var e: Dictionary = entry_v as Dictionary
			var it: Dictionary = e.item as Dictionary
			var qty: int = maxi(1, int(it.get("qty", 1)))
			var uval: int = maxi(1, factory.value_of(it))
			var is_raw: bool = str(it.get("kind", "")) in ["herb", "material"]
			var p_used: float = float(e.get("p_loc", 1.0))
			assert_true(p_used >= 2.0 - 1e-6, "treasury entry %s used live p_loc >= 2.0 (got %.2f)" % [str(e.name), p_used])
			var max_resell: int = (
				EconomyRules.sell_price(econ_cfg, float(uval), p_used, true, "city") * qty
				if is_raw
				else EconomyRules.sell_price_ceil_universal(econ_cfg, float(uval), p_used, "city") * qty
			)
			assert_true(
				int(e.stone_cost) >= max_resell,
				"anti-flip holds at live P=%.2f: stone_cost %d >= max_resell %d (%s)" % [p_used, int(e.stone_cost), max_resell, str(e.name)]
			)


# --- 7. Pre-Commit Fix Lane R1 Regressions (Fence Guards, Heat, Silk Screen, Shortage L10n) ---

func test_black_market_fence_guards_pool_cap_heat_scaling_and_scandal_l10n() -> void:
	var gd := game_data()
	var env := _make_minimal_market_env(42, 0, 20000.0, false)
	var db: WorldDB = env.db
	var pl: Character = _make_player(db, 10000, "pl_1")
	var items := ItemFactory.new(gd)
	var mkt := Market.new(gd, db, items)

	# 1. Tier-1 fungible herb is rejected at Hắc Thị fence (prevents regional P arbitrage).
	var herb_id: String = db.add("items", {
		"kind": "herb", "template": "ngung_khi_thao", "name": "Ngưng Khí Thảo", "age": 10, "qty": 5, "owner_id": pl.id,
	})
	var q_herb: Dictionary = mkt.fence_quote(pl, "pl_1", herb_id)
	assert_false(bool(q_herb.ok), "fungible Tier-1 herb rejected by fence_quote")
	assert_eq(str(q_herb.reason), "fungible_item")

	# 2. Mirror validate_npc_outbound guards: quest_token, slotted Phù Bảo, destroyed_year, shelf_protected.
	var qt_id: String = db.add("items", {
		"kind": "artifact", "name": "Quest Seal", "tier": 2, "grade": 3, "quest_token": true, "owner_id": pl.id,
	})
	assert_eq(str(mkt.fence_item(pl, "pl_1", qt_id).reason), "quest_token", "quest_token blocked from fencing")
	assert_true(db.has_record("items", qt_id), "quest_token preserved in db")

	var pb_id: String = db.add("items", {
		"kind": "talisman", "name": "Slotted Phu Bao", "is_phu_bao": true, "charges": 3, "tier": 2, "owner_id": pl.id,
	})
	pl.slotted_phu_bao = {"item_id": pb_id}
	assert_eq(str(mkt.fence_item(pl, "pl_1", pb_id).reason), "slotted_phu_bao", "slotted Phù Bảo blocked from fencing")
	pl.slotted_phu_bao = {}

	var dest_id: String = db.add("items", {
		"kind": "artifact", "name": "Broken Blade", "tier": 2, "grade": 3, "destroyed_year": 1209, "owner_id": pl.id,
	})
	assert_eq(str(mkt.fence_item(pl, "pl_1", dest_id).reason), "not_owned", "destroyed_year item blocked from fencing")

	var prot_id: String = db.add("items", {
		"kind": "cong_phap", "name": "Protected Par Manual", "tier": 2, "shelf_protected": true, "owner_id": pl.id,
	})
	assert_eq(str(mkt.fence_item(pl, "pl_1", prot_id).reason), "npc_trade_banned", "shelf_protected manual blocked from fencing")

	# 3. Seasonal fence pool cap (<= 25% of pool:s_hold = 5,000 LT on 20,000 pool).
	var big_id: String = db.add("items", {
		"kind": "artifact", "name": "Thái Cổ Thần Kiếm", "base": "phi_kiem", "tier": 4, "grade": 4,
		"element": "kim", "unique": true, "attack": 220.0, "defense": 60.0, "qty": 1, "owner_id": pl.id,
	})
	var q_big: Dictionary = mkt.fence_quote(pl, "pl_1", big_id)
	assert_true(bool(q_big.ok), "high-value non-fungible artifact quotes cleanly")
	assert_eq(int(q_big.fence_season_cap), 5000, "seasonal fence cap is 25% of 20,000 pool = 5,000")
	assert_true(int(q_big.capped_offer) <= 5000, "capped_offer respects 25% seasonal pool cap")
	assert_true(bool(q_big.is_capped), "huge artifact triggers seasonal pool cap shortfall")

	var money := MoneyLedger.new(db, pl)
	money.open_season()
	var f_res: Dictionary = mkt.fence_item(pl, "pl_1", big_id, {"confirm_shortfall": true, "scandal_roll_override": 0.01, "year": 1210, "season": 1})
	assert_true(bool(f_res.ok), "confirmed capped fence executes")
	assert_eq(int(f_res.paid), 5000, "fence payout strictly capped at 25% of pool")
	assert_near(float(money.season_check().gap), 0.0, 1e-6, "capped fence preserves MoneyLedger gap == 0")

	# Subsequent fence in the same season sees 0 remaining cap.
	var hot2_id: String = db.add("items", {
		"kind": "artifact", "name": "Second Hot Blade", "base": "dao", "tier": 2, "grade": 3, "owner_id": pl.id,
	})
	var q_exhausted: Dictionary = mkt.fence_quote(pl, "pl_1", hot2_id)
	assert_false(bool(q_exhausted.ok), "second fence in same season blocked once 25% cap is exhausted")
	assert_eq(str(q_exhausted.reason), "fence_season_cap")

	# 4. Scandal chronicle event carries history.black_market_scandal text_key & text_params, and heat scales risk + decays 1/yr.
	var sc_evs: Array = db.all("events").filter(func(e): return str(e.get("type", "")) == "scandal")
	assert_false(sc_evs.is_empty(), "scandal chronicle event logged")
	var sc_data: Dictionary = Dictionary((sc_evs[0] as Dictionary).get("data", {}))
	assert_eq(str(sc_data.get("text_key", "")), "history.black_market_scandal", "scandal event carries l10n text_key")
	assert_true(sc_data.get("text_params") is Dictionary and str((sc_data.text_params as Dictionary).get("actor", "")) == pl.name, "scandal text_params populated")

	var hub: Dictionary = Market.black_market_hub_for(gd, db.peek_record("places", "pl_1"))
	# Heat is now 1 -> base 0.20 + 0.05 = 0.25.
	assert_near(mkt.effective_black_market_scandal_risk(pl, hub, 1210), 0.25, 1e-6, "heat=1 adds +0.05 to scandal_risk")
	var p_rec: Dictionary = db.get_record("people", pl.id)
	p_rec["thien_xu_heat"] = 10
	p_rec["thien_xu_heat_last_decay_year"] = 1210
	assert_near(mkt.effective_black_market_scandal_risk(pl, hub, 1210), 0.50, 1e-6, "heat risk bonus caps at +0.30 (0.20 + 0.30 = 0.50)")
	# Advance 3 years -> decays 1/yr from 10 -> 7!
	var decayed: int = Market.decay_thien_xu_heat_record(gd, p_rec, 1213)
	assert_eq(decayed, 7, "thien_xu_heat decays 1/yr over 3 years (10 -> 7)")


func test_auction_silk_screen_masks_reply_and_spite_all_in_uses_eff_limit() -> void:
	var gd := game_data()
	var env := _make_minimal_market_env(50, 3, 100000.0, true)
	var db: WorldDB = env.db
	var pl: Character = _make_player(db, 10000, "pl_1")
	_make_sword_npc(gd, db, "p_feud_s", 20000.0, "pl_1")
	var pair: Array = ["p_feud_s", pl.id]
	pair.sort()
	db.put("ties", {
		"id": "%s|%s" % [pair[0], pair[1]], "a": pair[0], "b": pair[1],
		"pin": {}, "soft": {}, "debt": {}, "favour": "",
		"feud": {"p_feud_s": {"since": 10, "reason": "slain_kin"}},
	})
	var aid: String = db.add(_MarketAuctions.TABLE, {
		"place_id": "pl_1", "place_name": "Vật Hoa Thị", "place_kind": "great_seat",
		"is_great_seat": true, "region_id": "r1", "market_sect_id": "s_hold", "holder_sect_id": "s_hold",
		"sealed_screen": true,
		"status": "open", "announce_season": 96, "fire_season": 100, "lots": [], "eval_cache": {}, "resolved_lots": [],
	})
	var auc: Dictionary = db.get_record(_MarketAuctions.TABLE, aid)
	var sw_id: String = db.add("items", {
		"kind": "artifact", "name": "Hàn Quang Kiếm", "base": "phi_kiem", "tier": 2, "grade": 3,
		"element": "kim", "unique": true, "attack": 80.0, "defense": 15.0, "qty": 1, "owner_id": _MarketAuctions.auction_owner(aid),
	})
	auc["lots"] = [{
		"lot_id": "lot_1", "item_id": sw_id, "consignor_id": "", "consignor_sect_id": "",
		"v_appraised": 1000, "reserve": 900, "listing_fee": 0, "reserved_listing_fee": 0, "status": "pending",
	}]
	var ent: Dictionary = _MarketAuctions.auction_enter(gd, db, pl, aid, 100)
	assert_true(bool(ent.ok))
	var ls: Dictionary = auc["live_state"]
	for b_v in Array(ls.bidders):
		if str((b_v as Dictionary).get("npc_id", "")) == "p_feud_s":
			(b_v as Dictionary)["wtp_eff"] = 1000
			(b_v as Dictionary)["cash_max"] = 5000
	var money := MoneyLedger.new(db, pl)
	money.open_season()
	# Player bids 1420; bid_step(1420) puts min_raise > 1450, so rival spite all-ins at exact eff_limit 1450 (< min_raise)!
	var bres: Dictionary = _MarketAuctions.auction_bid(gd, db, money, pl, aid, 1420, 100)
	assert_true(bool(bres.ok) and not bool(bres.lot_settled), "rival counter-bids with spite all-in")
	assert_true(bool(bres.spite_bid), "spite_bid flagged true")
	var msg: String = str(bres.get("message", ""))
	assert_true(msg.contains("Silk Screen #"), "sealed_screen masks rival name in reply message: %s" % msg)
	assert_false(msg.contains("Rival_p_feud_s"), "real NPC name never leaks under sealed_screen: %s" % msg)
	var log_arr: Array = Array((bres.live_state as Dictionary).get("log", []))
	var last_entry: Dictionary = log_arr[log_arr.size() - 1] as Dictionary
	assert_true(bool(last_entry.get("spite_bid", false)), "log marks spite_bid")
	assert_true(bool(last_entry.get("all_in", false)), "spite all-in below min_raise marks all_in == true via eff_limit")


func test_chronic_shortage_event_carries_l10n_key_and_readable_class_label() -> void:
	var gd := game_data()
	var env := _make_minimal_market_env()
	var db: WorldDB = env.db
	var m: Dictionary = db.get_record(WorldEconomy.TABLE, str(env.market_id))
	var cfg: Dictionary = gd.file(WorldEconomy.FILE)
	m["crafted"] = {
		"pill3": {"kind": "pill", "tier": 3, "p": float(cfg.classes.p_max.pill), "d": 500.0, "cover": 0.1}
	}
	for step_s in range(1, 5):
		m["season"] = step_s
		WorldEconomy._track_chronic_shortages(gd, db, cfg, [m])
	var evs: Array = db.all("events").filter(func(e): return str(e.get("type", "")) == "shortage")
	assert_eq(evs.size(), 1)
	var ev: Dictionary = evs[0] as Dictionary
	var ed: Dictionary = Dictionary(ev.get("data", {}))
	assert_eq(str(ed.get("text_key", "")), "history.chronic_shortage", "shortage event has history.chronic_shortage key")
	assert_eq(str(Dictionary(ed.get("text_params", {})).get("class_key", "")), "ui.economy.class.pill3")
	assert_false(str(ev.get("text", "")).contains("pill3"), "fallback text replaces raw pill3 with readable class label: %s" % str(ev.get("text", "")))
