extends DaoTestSuite
## Fast unit suite covering pure-peek continental ledgers (ADR-0006):
## - `GameQuery.net_arbitrage_view()` (progressive slippage, closed borders, pool cash cap,
##   breakthrough-herb & `linh_thach_khoang` exclusions, `wallet_blocked`/`cargo_blocked`
##   routing to `hypothetical_routes`, deterministic ordering, zero state/RNG mutation)
## - `GameQuery.continental_auctions_view()` (arrival rounding with `season_time_used`,
##   watched flag resolution, status filtering, sorting, `can_consign`/`can_attend`, purity)
## - `GameQuery.great_wonders_ledger()` (hidden-unknown filtering, funding progress,
##   own-ground vs patron count, zero state/RNG mutation)


static func _make_city_place(pid: String, pname: String, rid: String, sect_id: String, links: Array) -> Dictionary:
	return {
		"id": pid,
		"name": pname,
		"type": "thanh",
		"kind": "city",
		"region_id": rid,
		"density": 1.0,
		"danger": 1,
		"market": true,
		"bounties": true,
		"links": links,
		"sect_id": sect_id,
		"holder": sect_id,
	}


func test_net_arbitrage_view_slippage_closed_borders_pool_cap_and_hypothetical_split() -> void:
	var gd: GameData = game_data()
	var econ_cfg: Dictionary = gd.file(WorldEconomy.FILE)
	var uval_map: Dictionary = TradeGoods.unit_value_map(gd)
	var cls_ore: String = WorldEconomy.class_of(gd, "tinh_thiet")
	var cls_beast: String = WorldEconomy.class_of(gd, "yeu_dan")
	var bt_herbs: Array = Market.breakthrough_main_herbs(gd)
	assert_true(not bt_herbs.is_empty(), "catalogue exposes breakthrough main herbs")
	var bt_herb: String = str(bt_herbs[0])
	var cls_bt: String = WorldEconomy.class_of(gd, bt_herb)
	var u_ore: float = float(uval_map.get("tinh_thiet", 15.0))
	var u_beast: float = float(uval_map.get("yeu_dan", 40.0))
	var u_bt: float = float(uval_map.get(bt_herb, 20.0))

	var db := WorldDB.new()
	Ties.set_now(db, 1200 * 4)

	# 4 great sects: cheap, rich, closed (openness = 0), broke (tiny pool cash).
	db.put("sects", {"id": "s_cheap", "name": "Liêm Giá Tông", "kind": "great", "status": "active", "dials": {"openness": 4}})
	db.put("sects", {"id": "s_rich", "name": "Phú Thịnh Tông", "kind": "great", "status": "active", "dials": {"openness": 4}})
	db.put("sects", {"id": "s_closed", "name": "Bế Quan Tông", "kind": "great", "status": "active", "dials": {"openness": 0}})
	db.put("sects", {"id": "s_broke", "name": "Kiệt Quỹ Tông", "kind": "great", "status": "active", "dials": {"openness": 4}})

	# 4 regions with explicit local price_index maps.
	db.put("regions", {
		"id": "r_cheap", "name": "Liêm Vực", "holder": "s_cheap", "places": ["p_cheap"],
		"price_index": {cls_ore: 0.7, cls_beast: 0.6, cls_bt: 0.5},
	})
	db.put("regions", {
		"id": "r_rich", "name": "Phú Vực", "holder": "s_rich", "places": ["p_rich"],
		"price_index": {cls_ore: 1.6, cls_beast: 1.8, cls_bt: 2.0},
	})
	db.put("regions", {
		"id": "r_closed", "name": "Bế Vực", "holder": "s_closed", "places": ["p_closed"],
		"price_index": {cls_ore: 2.5, cls_beast: 2.5, cls_bt: 2.5},
	})
	db.put("regions", {
		"id": "r_broke", "name": "Kiệt Vực", "holder": "s_broke", "places": ["p_broke"],
		"price_index": {cls_ore: 1.6, cls_beast: 1.8, cls_bt: 2.0},
	})

	# Link-only synthetic places (no tile grid dependency, exact travel seasons).
	db.put("places", _make_city_place("p_cheap", "Liêm Thành", "r_cheap", "s_cheap", [
		{"to": "p_rich", "seasons": 1.0},
		{"to": "p_closed", "seasons": 0.5},
		{"to": "p_broke", "seasons": 1.0},
	]))
	db.put("places", _make_city_place("p_rich", "Phú Thành", "r_rich", "s_rich", [
		{"to": "p_cheap", "seasons": 1.0},
	]))
	db.put("places", _make_city_place("p_closed", "Bế Thành", "r_closed", "s_closed", [
		{"to": "p_cheap", "seasons": 0.5},
	]))
	db.put("places", _make_city_place("p_broke", "Kiệt Thành", "r_broke", "s_broke", [
		{"to": "p_cheap", "seasons": 1.0},
	]))

	var mid_cheap: String = WorldEconomy.market_id("s_cheap")
	var mid_rich: String = WorldEconomy.market_id("s_rich")
	var mid_closed: String = WorldEconomy.market_id("s_closed")
	var mid_broke: String = WorldEconomy.market_id("s_broke")

	# m_cheap stocks tinh_thiet (10 units), yeu_dan (10 units), plus forbidden linh_thach_khoang & bt_herb.
	var cheap_classes := {
		cls_ore: {
			"p": 0.7, "d_tot": 200.0,
			"pool": {"tinh_thiet": u_ore * 10.0, "linh_thach_khoang": 200.0},
		},
		cls_beast: {"p": 0.6, "d_tot": 200.0, "pool": {"yeu_dan": u_beast * 10.0}},
	}
	if cls_bt == cls_ore or cls_bt == cls_beast:
		(cheap_classes[cls_bt]["pool"] as Dictionary)[bt_herb] = u_bt * 10.0
	else:
		cheap_classes[cls_bt] = {"p": 0.5, "d_tot": 200.0, "pool": {bt_herb: u_bt * 10.0}}

	db.put(WorldEconomy.TABLE, {
		"id": mid_cheap,
		"sect_id": "s_cheap",
		"hub_place_id": "p_cheap",
		"primary_market_place_id": "p_cheap",
		"pool": 10000.0,
		"regions": {"r_cheap": {"d_r": {cls_ore: 200.0, cls_beast: 200.0, cls_bt: 200.0}}},
		"classes": cheap_classes,
	})
	# m_rich has low ore demand (d_r = 25.0) so progressive slippage terminates tinh_thiet early.
	db.put(WorldEconomy.TABLE, {
		"id": mid_rich,
		"sect_id": "s_rich",
		"hub_place_id": "p_rich",
		"primary_market_place_id": "p_rich",
		"pool": 10000.0,
		"regions": {"r_rich": {"d_r": {cls_ore: 25.0, cls_beast: 200.0, cls_bt: 200.0}}},
		"classes": {
			cls_ore: {"p": 1.6, "d_tot": 25.0, "pool": {}},
			cls_beast: {"p": 1.8, "d_tot": 200.0, "pool": {}},
			cls_bt: {"p": 2.0, "d_tot": 200.0, "pool": {}},
		},
	})
	# m_closed has openness=0 (border_closed=true) despite extreme prices & cash.
	db.put(WorldEconomy.TABLE, {
		"id": mid_closed,
		"sect_id": "s_closed",
		"hub_place_id": "p_closed",
		"primary_market_place_id": "p_closed",
		"pool": 50000.0,
		"regions": {"r_closed": {"d_r": {cls_ore: 500.0, cls_beast: 500.0, cls_bt: 500.0}}},
		"classes": {
			cls_ore: {"p": 2.5, "d_tot": 500.0, "pool": {}},
			cls_beast: {"p": 2.5, "d_tot": 500.0, "pool": {}},
			cls_bt: {"p": 2.5, "d_tot": 500.0, "pool": {}},
		},
	})
	# m_broke has large demand (minimal slippage) but tiny pool cash via MoneyLedger.
	db.put(WorldEconomy.TABLE, {
		"id": mid_broke,
		"sect_id": "s_broke",
		"hub_place_id": "p_broke",
		"primary_market_place_id": "p_broke",
		"pool": 50000.0,
		"regions": {"r_broke": {"d_r": {cls_ore: 500.0, cls_beast: 500.0, cls_bt: 500.0}}},
		"classes": {
			cls_ore: {"p": 1.6, "d_tot": 500.0, "pool": {}},
			cls_beast: {"p": 1.8, "d_tot": 500.0, "pool": {}},
			cls_bt: {"p": 2.0, "d_tot": 500.0, "pool": {}},
		},
	})

	var s: GameSession = TestFixtures.minimal_session(7101, db, gd)
	s.player.location_id = "p_cheap"
	s.player.home_id = "p_cheap"
	# Join s_closed so p_closed passes market_access_check and exercises the border_closed guard directly.
	s.player.sect_id = "s_closed"
	s.player.linh_thach = 10000
	s.sync_player()

	# Compute exact expected slippage & unit prices from EconomyRules for tinh_thiet: m_cheap -> m_rich and m_broke.
	var sh: StatSheet = s.sheet()
	var mi_luc: float = sh.effective("mi_luc", s.player)
	var b_pct: float = sh.total("buy_price_pct")
	var s_pct: float = sh.total("sell_price_pct")
	var tar_4: float = EconomyRules.tariff(econ_cfg, 4)
	var exp_ore_buy: int = EconomyRules.buy_price(econ_cfg, u_ore, 0.7, true, "city", mi_luc, 0.0, 1.0, b_pct, -1.0)
	var ore_kind: String = WorldEconomy.kind_of_class(cls_ore)

	var exp_rich_qty: int = 0
	var exp_rich_rev: int = 0
	var exp_rich_slip_1: float = EconomyRules.slip(econ_cfg, ore_kind, 0.0, u_ore, 25.0)
	var exp_rich_slip_last: float = exp_rich_slip_1
	var max_ore_cargo: int = int(floor(float(Market.cargo_capacity(gd, db, s.player.id)) / float(maxi(1, Market.item_weight_unit(gd, {"kind": "material", "template": "tinh_thiet"})))))
	for u_idx in mini(10, max_ore_cargo):
		var sl_u: float = EconomyRules.slip(econ_cfg, ore_kind, float(u_idx) * u_ore, u_ore, 25.0)
		var su: int = EconomyRules.sell_price(econ_cfg, u_ore, 1.6, true, "city", mi_luc, 0.0, 1.0, tar_4, sl_u, s_pct)
		if su <= exp_ore_buy:
			break
		exp_rich_rev += su
		exp_rich_qty += 1
		exp_rich_slip_last = sl_u
	assert_true(exp_rich_qty >= 1 and exp_rich_qty < mini(10, max_ore_cargo), "m_rich slippage stops tinh_thiet strictly before cargo/shelf cap")

	# Size pool:s_broke to afford exactly 2 units of tinh_thiet (less than 3rd unit).
	var broke_rev_2: int = 0
	for u_idx in 2:
		var sl_b: float = EconomyRules.slip(econ_cfg, ore_kind, float(u_idx) * u_ore, u_ore, 500.0)
		broke_rev_2 += EconomyRules.sell_price(econ_cfg, u_ore, 1.6, true, "city", mi_luc, 0.0, 1.0, tar_4, sl_b, s_pct)
	var sl_b3: float = EconomyRules.slip(econ_cfg, ore_kind, 2.0 * u_ore, u_ore, 500.0)
	var broke_sell_3: int = EconomyRules.sell_price(econ_cfg, u_ore, 1.6, true, "city", mi_luc, 0.0, 1.0, tar_4, sl_b3, s_pct)
	assert_true(broke_sell_3 > exp_ore_buy, "3rd unit at m_broke is still profitable absent pool cap")
	db.put(MoneyLedger.TABLE, {"id": "pool:s_broke", "balance": float(broke_rev_2) + 1.0})

	var before_digest: String = TestFixtures.state_digest(s)
	var before_rng: int = s.rng.state
	var view: Dictionary = GameQuery.net_arbitrage_view(s)
	assert_eq(TestFixtures.state_digest(s), before_digest, "net_arbitrage_view leaves state bit-identical")
	assert_eq(s.rng.state, before_rng, "net_arbitrage_view consumes 0 RNG draws")
	assert_true(bool(view.get("ok", false)), "net_arbitrage_view returns ok=true")
	assert_true(int(view.get("profitable_count", 0)) >= 2, "at least 2 profitable routes found")
	assert_eq(int(view.get("hypothetical_count", 0)), 0, "no hypothetical routes when wallet and cargo are funded")

	var routes: Array = Array(view.get("routes", []))
	var found_rich_ore: Dictionary = {}
	var found_broke_ore: Dictionary = {}
	for i in routes.size():
		var r: Dictionary = routes[i] as Dictionary
		var gid: String = str(r.get("good_id", ""))
		assert_true(gid != "linh_thach_khoang", "linh_thach_khoang excluded from routes")
		assert_true(gid != bt_herb, "breakthrough main herb excluded from routes")
		assert_true(str(r.get("dest_market_id", "")) != mid_closed, "border_closed market excluded as destination")
		if i > 0:
			var prev: Dictionary = routes[i - 1] as Dictionary
			assert_true(
				float(prev.net_profit_per_season) > float(r.net_profit_per_season) - 1e-6,
				"routes sorted descending by net_profit_per_season"
			)
		if gid == "tinh_thiet" and str(r.dest_market_id) == mid_rich:
			found_rich_ore = r
		if gid == "tinh_thiet" and str(r.dest_market_id) == mid_broke:
			found_broke_ore = r

	assert_false(found_rich_ore.is_empty(), "tinh_thiet m_cheap -> m_rich route present")
	assert_eq(int(found_rich_ore.unit_buy), exp_ore_buy, "exact EconomyRules.buy_price match")
	assert_eq(int(found_rich_ore.executable_units), exp_rich_qty, "exact progressive slippage unit count")
	assert_eq(int(found_rich_ore.batch_revenue), exp_rich_rev, "exact progressive slippage revenue")
	assert_eq(int(found_rich_ore.realized_net_profit), exp_rich_rev - exp_rich_qty * exp_ore_buy, "exact net profit")
	assert_near(float(found_rich_ore.slip_first), snappedf(exp_rich_slip_1, 0.0001), 1e-4, "exact slip_first")
	assert_near(float(found_rich_ore.slip_last), snappedf(exp_rich_slip_last, 0.0001), 1e-4, "exact slip_last")
	assert_true(bool(found_rich_ore.executable), "funded route is executable")

	assert_false(found_broke_ore.is_empty(), "tinh_thiet m_cheap -> m_broke route present")
	assert_eq(int(found_broke_ore.executable_units), 2, "dest_pool cap stops m_broke at exact 2 units")
	assert_eq(int(found_broke_ore.hypothetical_units), 2, "dest_pool cap bounds hypothetical_units too")
	assert_eq(int(found_broke_ore.batch_revenue), broke_rev_2, "exact 2-unit revenue under dest_pool cap")

	# Wallet-blocked split: 0 stones routes all profitable spreads to hypothetical_routes.
	s.player.linh_thach = 0
	s.sync_player()
	var d_wallet: String = TestFixtures.state_digest(s)
	var r_wallet: int = s.rng.state
	var v_wallet: Dictionary = GameQuery.net_arbitrage_view(s)
	assert_eq(TestFixtures.state_digest(s), d_wallet, "wallet_blocked query leaves state bit-identical")
	assert_eq(s.rng.state, r_wallet, "wallet_blocked query draws 0 RNG")
	assert_eq(int(v_wallet.profitable_count), 0, "wallet_blocked routes excluded from profitable_count")
	assert_true(Array(v_wallet.routes).is_empty(), "routes empty when wallet_blocked")
	assert_true(int(v_wallet.hypothetical_count) >= 2, "wallet_blocked routes surfaced in hypothetical_routes")
	for raw_h in Array(v_wallet.hypothetical_routes):
		var hr: Dictionary = raw_h as Dictionary
		assert_false(bool(hr.executable), "hypothetical row executable == false")
		assert_eq(int(hr.executable_units), 0, "hypothetical row executable_units == 0")
		assert_eq(int(hr.realized_net_profit), 0, "hypothetical row realized_net_profit == 0")
		assert_true(bool(hr.wallet_blocked), "wallet_blocked == true")
		assert_false(bool(hr.cargo_blocked), "cargo_blocked == false")
		assert_true(int(hr.hypothetical_units) > 0 and int(hr.hypothetical_net_profit) > 0, "hypothetical stats remain populated")
		assert_true(str(hr.good_id) != "linh_thach_khoang" and str(hr.good_id) != bt_herb, "excluded goods stay absent in hypothetical_routes")

	# Cargo-blocked split: fill carry weight to cargo_capacity while wallet is rich.
	s.player.linh_thach = 10000
	var cap_w: int = Market.cargo_capacity(gd, db, s.player.id)
	var ballast := s.items.material("tinh_thiet", ceili(float(cap_w) / 5.0))
	ballast["owner_id"] = s.player.id
	db.add("items", ballast)
	s.sync_player()
	var d_cargo: String = TestFixtures.state_digest(s)
	var r_cargo: int = s.rng.state
	var v_cargo: Dictionary = GameQuery.net_arbitrage_view(s)
	assert_eq(TestFixtures.state_digest(s), d_cargo, "cargo_blocked query leaves state bit-identical")
	assert_eq(s.rng.state, r_cargo, "cargo_blocked query draws 0 RNG")
	assert_eq(int(v_cargo.free_cargo), 0, "free_cargo == 0 when overloaded")
	assert_eq(int(v_cargo.profitable_count), 0, "cargo_blocked routes excluded from profitable_count")
	assert_true(Array(v_cargo.routes).is_empty(), "routes empty when cargo_blocked")
	assert_true(int(v_cargo.hypothetical_count) >= 2, "cargo_blocked routes surfaced in hypothetical_routes")
	for raw_hc in Array(v_cargo.hypothetical_routes):
		var hrc: Dictionary = raw_hc as Dictionary
		assert_true(bool(hrc.cargo_blocked), "cargo_blocked == true")
		assert_false(bool(hrc.wallet_blocked), "wallet_blocked == false")
		assert_eq(int(hrc.executable_units), 0, "cargo_blocked executable_units == 0")
	s.shutdown()


func test_continental_auctions_view_arrival_rounding_watched_and_status_filtering() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	Ties.set_now(db, 1200 * 4)
	db.put("regions", {
		"id": "r_auc",
		"name": "Đấu Giá Vực",
		"places": ["p_here", "p_exact", "p_slip", "p_unreach"],
	})
	db.put("places", _make_city_place("p_here", "Bản Thành", "r_auc", "", [
		{"to": "p_exact", "seasons": 0.4},
		{"to": "p_slip", "seasons": 0.5},
	]))
	db.put("places", _make_city_place("p_exact", "Kịp Thành", "r_auc", "", [{"to": "p_here", "seasons": 0.4}]))
	db.put("places", _make_city_place("p_slip", "Trễ Thành", "r_auc", "", [{"to": "p_here", "seasons": 0.5}]))
	db.put("places", _make_city_place("p_unreach", "Cô Đảo", "r_auc", "", []))

	var s: GameSession = TestFixtures.minimal_session(7102, db, gd)
	s.year = 1200
	s.season = 0
	s.player.location_id = "p_here"
	s.player.home_id = "p_here"
	s.season_time_used = 0.6
	s.set_meta(&"watched_auctions", ["auc_ann_reach"])
	s.sync_player()

	var s_now: int = s.season_index()
	# Open auction at current location with 2 lots to verify featured_lot sorting.
	db.put(MarketAuctions.TABLE, {
		"id": "auc_open_here",
		"place_id": "p_here",
		"status": "open",
		"announce_season": s_now - 2,
		"fire_season": s_now,
		"lots": [
			{"lot_id": "lot_lo", "item_id": "", "name": "Hạ Phẩm Bảo", "v_appraised": 120, "reserve": 100},
			{"lot_id": "lot_hi", "item_id": "", "name": "Thượng Phẩm Bảo", "v_appraised": 900, "reserve": 750},
		],
	})
	# Announced here (later fire_season = s_now + 2) -> can_consign = true, can_attend = false.
	db.put(MarketAuctions.TABLE, {
		"id": "auc_ann_here",
		"place_id": "p_here",
		"status": "announced",
		"announce_season": s_now,
		"fire_season": s_now + 2,
		"lots": [],
	})
	# Announced reachable in time: 0.6 + 0.4 = 1.0 -> ceil(1.0 - 1e-9) = 1 <= 1. Watched via session meta.
	db.put(MarketAuctions.TABLE, {
		"id": "auc_ann_reach",
		"place_id": "p_exact",
		"status": "announced",
		"announce_season": s_now,
		"fire_season": s_now + 1,
		"lots": [],
	})
	# Announced unreachable in time due to season_time_used = 0.6: 0.6 + 0.5 = 1.1 -> ceil = 2 > 1. Watched inline.
	db.put(MarketAuctions.TABLE, {
		"id": "auc_ann_late",
		"place_id": "p_slip",
		"status": "announced",
		"announce_season": s_now,
		"fire_season": s_now + 1,
		"watched": true,
		"lots": [],
	})
	# Announced at disconnected place -> travel_reachable = false, arrival_seasons = -1.
	db.put(MarketAuctions.TABLE, {
		"id": "auc_ann_unreach",
		"place_id": "p_unreach",
		"status": "announced",
		"announce_season": s_now,
		"fire_season": s_now + 1,
		"lots": [],
	})
	# Closed & cancelled auctions MUST be filtered out.
	db.put(MarketAuctions.TABLE, {
		"id": "auc_closed",
		"place_id": "p_here",
		"status": "closed",
		"announce_season": s_now - 4,
		"fire_season": s_now - 1,
		"lots": [],
	})
	db.put(MarketAuctions.TABLE, {
		"id": "auc_cancelled",
		"place_id": "p_here",
		"status": "cancelled",
		"announce_season": s_now - 1,
		"fire_season": s_now + 1,
		"lots": [],
	})

	var before_digest: String = TestFixtures.state_digest(s)
	var before_rng: int = s.rng.state
	var view: Dictionary = GameQuery.continental_auctions_view(s)
	assert_eq(TestFixtures.state_digest(s), before_digest, "continental_auctions_view leaves state bit-identical")
	assert_eq(s.rng.state, before_rng, "continental_auctions_view draws 0 RNG")

	assert_true(bool(view.get("ok", false)), "continental_auctions_view ok=true")
	assert_eq(int(view.total), 5, "closed & cancelled filtered; 5 active auctions remain")
	assert_eq(int(view.open_count), 1, "1 open auction")
	assert_eq(int(view.announced_count), 4, "4 announced auctions")

	var rows: Array = Array(view.auctions)
	var ids: Array = rows.map(func(r: Dictionary) -> String: return str(r.id))
	assert_eq(
		ids,
		["auc_open_here", "auc_ann_reach", "auc_ann_late", "auc_ann_unreach", "auc_ann_here"],
		"sorted: open first, then announced by seasons_until_open, reachable/travel_seasons, id"
	)

	var by_id: Dictionary = {}
	for r in rows:
		by_id[str((r as Dictionary).id)] = r

	var r_open: Dictionary = by_id["auc_open_here"]
	assert_true(bool(r_open.is_here) and bool(r_open.can_attend) and not bool(r_open.can_consign), "open here: can_attend=true, can_consign=false")
	assert_eq(int(r_open.arrival_seasons), 0, "open here arrival_seasons == 0")
	assert_true(bool(r_open.can_arrive_in_time), "open here can_arrive_in_time == true")
	assert_eq(Array(r_open.featured_lot_names), ["Thượng Phẩm Bảo", "Hạ Phẩm Bảo"], "featured lots sorted by v_appraised desc")

	var r_reach: Dictionary = by_id["auc_ann_reach"]
	assert_eq(int(r_reach.arrival_seasons), 1, "0.6 + 0.4 rounds to arrival_seasons == 1")
	assert_true(bool(r_reach.can_arrive_in_time), "arrival 1 <= until_open 1 -> can_arrive_in_time=true")
	assert_true(bool(r_reach.watched), "watched flag resolved from session meta")
	assert_false(bool(r_reach.can_consign) or bool(r_reach.can_attend), "remote announced cannot consign or attend")

	var r_late: Dictionary = by_id["auc_ann_late"]
	assert_eq(int(r_late.arrival_seasons), 2, "0.6 + 0.5 = 1.1 rounds up to arrival_seasons == 2")
	assert_false(bool(r_late.can_arrive_in_time), "arrival 2 > until_open 1 -> can_arrive_in_time=false")
	assert_true(bool(r_late.watched), "watched flag resolved from record inline field")

	var r_unreach: Dictionary = by_id["auc_ann_unreach"]
	assert_false(bool(r_unreach.travel_reachable), "disconnected place travel_reachable == false")
	assert_eq(int(r_unreach.arrival_seasons), -1, "unreachable arrival_seasons == -1")
	assert_false(bool(r_unreach.can_arrive_in_time), "unreachable cannot arrive in time")
	assert_false(bool(r_unreach.watched), "unwatched auction watched == false")

	var r_here_ann: Dictionary = by_id["auc_ann_here"]
	assert_true(bool(r_here_ann.can_consign) and not bool(r_here_ann.can_attend), "announced here before fire_season: can_consign=true, can_attend=false")
	s.shutdown()


func test_great_wonders_ledger_hidden_filtering_funding_progress_and_patron_count() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	Ties.set_now(db, 1200 * 4)

	db.put("sects", {"id": "s_patron", "name": "Huyền Lam Tông", "kind": "great", "status": "active"})
	db.put("regions", {
		"id": "r_gp",
		"name": "Kỳ Quan Vực",
		"holder": "s_patron",
		"places": ["p_home", "p_fund", "p_hidden"],
	})
	db.put(Provinces.TABLE, {
		"id": "pr_gp_1",
		"region_id": "r_gp",
		"kind": "settled",
	})
	db.put("places", {
		"id": "p_home",
		"name": "Động Phủ Của Ta",
		"kind": "wild_site",
		"region_id": "r_gp",
		"continent_id": 101,
		"sect_id": "",
		"hidden": false,
		"links": [{"to": "p_fund", "seasons": 1.5}],
	})
	db.put("places", {
		"id": "p_fund",
		"name": "Huyền Lam Thành",
		"kind": "city",
		"region_id": "r_gp",
		"province_id": "pr_gp_1",
		"continent_id": 102,
		"sect_id": "s_patron",
		"holder": "s_patron",
		"hidden": false,
		"links": [{"to": "p_home", "seasons": 1.5}],
	})
	db.put("places", {
		"id": "p_hidden",
		"name": "Bí Mật Cổ Đàn",
		"kind": "secret_realm",
		"region_id": "r_gp",
		"continent_id": 103,
		"sect_id": "",
		"hidden": true,
		"links": [],
	})

	var s: GameSession = TestFixtures.minimal_session(7103, db, gd)
	s.player.location_id = "p_home"
	s.player.home_id = "p_home"
	s.knowledge = MapKnowledge.new()
	s.knowledge.places["p_home"] = true
	s.knowledge.places["p_fund"] = true
	# Deliberately leave p_hidden unknown in s.knowledge.places.
	s.sync_player()

	var pid_player: String = s.player.id
	var max_st_tl: int = GreatProjects.stage_count(gd, "tu_linh_dai_tran")

	# 1. Completed own-ground GP (hkind == "player"): must NOT increment patron_count even if patron_ids contains player.
	db.put(GreatProjects.TABLE, {
		"id": "p_home",
		"place_id": "p_home",
		"continent_id": 101,
		"kind": "tu_linh_dai_tran",
		"owner_player_id": pid_player,
		"stage": max_st_tl,
		"refinement": 0,
		"standing_state": GreatProjects.STANDING_INTACT,
		"work_phase": GreatProjects.PHASE_IDLE,
		"work_mode": GreatProjects.MODE_NONE,
		"patron_ids": {pid_player: true},
		"pledges_total": {},
	})
	# 2. Funding-in-progress sect GP with player pledge (7500 / 20000 = 37.5%).
	db.put(GreatProjects.TABLE, {
		"id": "p_fund",
		"place_id": "p_fund",
		"province_id": "pr_gp_1",
		"continent_id": 102,
		"kind": "linh_mach_cu",
		"stage": 1,
		"refinement": 0,
		"standing_state": GreatProjects.STANDING_INTACT,
		"work_phase": GreatProjects.PHASE_FUNDING,
		"work_mode": GreatProjects.MODE_STAGE,
		"pool_lt": 7500,
		"target_cost": 20000,
		"patron_ids": {pid_player: true},
		"pledges_total": {pid_player: 5000},
	})
	# 3. Hidden-unknown GP: must NEVER leak while place is hidden and unknown.
	db.put(GreatProjects.TABLE, {
		"id": "p_hidden",
		"place_id": "p_hidden",
		"continent_id": 103,
		"kind": "thien_the",
		"stage": 3,
		"refinement": 0,
		"standing_state": GreatProjects.STANDING_INTACT,
		"work_phase": GreatProjects.PHASE_IDLE,
		"work_mode": GreatProjects.MODE_NONE,
		"patron_ids": {pid_player: true},
	})

	var before_digest: String = TestFixtures.state_digest(s)
	var before_rng: int = s.rng.state
	var ledger: Dictionary = GameQuery.great_wonders_ledger(s)
	assert_eq(TestFixtures.state_digest(s), before_digest, "great_wonders_ledger leaves state bit-identical")
	assert_eq(s.rng.state, before_rng, "great_wonders_ledger draws 0 RNG")

	assert_true(bool(ledger.get("ok", false)), "great_wonders_ledger ok=true")
	assert_eq(int(ledger.total), 2, "hidden unknown wonder excluded from total")
	assert_eq(int(ledger.completed_count), 1, "1 completed wonder (p_home)")
	assert_eq(int(ledger.active_work_count), 1, "1 funding-in-progress wonder (p_fund)")
	assert_eq(int(ledger.patron_count), 1, "patron_count excludes own-ground GP and hidden GP")

	var by_pid: Dictionary = {}
	for w in Array(ledger.wonders):
		var wd: Dictionary = w as Dictionary
		assert_true(str(wd.place_id) != "p_hidden", "hidden unknown place never leaks")
		by_pid[str(wd.place_id)] = wd

	var w_home: Dictionary = by_pid["p_home"]
	assert_eq(str(w_home.holder_kind), "player", "own-ground GP resolves holder_kind == 'player'")
	assert_false(bool(w_home.is_patron), "own-ground GP is_patron == false")
	assert_near(float(w_home.progress_pct), 100.0, 1e-6, "completed GP progress_pct == 100.0")
	assert_true(bool(w_home.is_here), "p_home is_here == true")
	assert_near(float(w_home.travel_seasons), 0.0, 1e-6, "p_home travel_seasons == 0.0")

	var w_fund: Dictionary = by_pid["p_fund"]
	assert_eq(str(w_fund.holder_kind), "sect", "sect GP resolves holder_kind == 'sect'")
	assert_eq(str(w_fund.holder_name), "Huyền Lam Tông", "sect GP holder_name resolved")
	assert_true(bool(w_fund.is_patron), "funding GP is_patron == true")
	assert_eq(int(w_fund.player_pledged_total), 5000, "exact player_pledged_total")
	assert_near(float(w_fund.progress_pct), 37.5, 1e-4, "funding progress_pct == 7500/20000*100 == 37.5")
	assert_near(float(w_fund.travel_seasons), 1.5, 1e-2, "travel_seasons resolves via link route")

	# Once discovered in knowledge, the hidden GP appears cleanly without breaking counts.
	s.knowledge.places["p_hidden"] = true
	var ledger_after: Dictionary = GameQuery.great_wonders_ledger(s)
	assert_eq(int(ledger_after.total), 3, "discovered hidden wonder now visible")
	assert_eq(int(ledger_after.patron_count), 2, "discovered patron wonder now counted")
	s.shutdown()
