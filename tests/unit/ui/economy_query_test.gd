extends DaoTestSuite
## Lane 1C unit tests: Trade Goods & World Economy GameQuery Data Contract.
## Verifies backwards-compatible enrichment of GameQuery.provinces() / GameQuery.province()
## and pure read-only deep-copy snapshots of GameQuery.economy_view() (ADR-0006, ADR-0012).

static var _cached_gd: GameData = null


static func _small_gd() -> GameData:
	if _cached_gd != null:
		return _cached_gd
	var base: GameData = GameData.load_from("res://assets/data")
	var files_copy: Dictionary = base.registry.files().duplicate()
	var wg: Dictionary = base.file("world_generation").duplicate(true)
	var cast: int = 0
	for n in Dictionary(base.file("world_history").get("living_cast_by_realm", {})).values():
		cast += int(n)
	wg["people"]["world_cultivators"] = cast + 20
	wg["people"]["world_cultivators_min"] = 0
	files_copy["world_generation"] = wg
	var rk: Dictionary = base.file("combat_rankings").duplicate(true)
	rk["enabled"] = false
	files_copy["combat_rankings"] = rk
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	_cached_gd = gd
	return _cached_gd


func _session(seed_val: int = 6103) -> GameSession:
	return TestFixtures.cached_session(
		seed_val,
		{"mode": "roll", "name": "Kinh Tế Thử", "gender": "male", "origin": "tan_tu"},
		_small_gd()
	)


static func _state_json(s: GameSession) -> String:
	return JSON.stringify(s.to_dict(), "", false, true)


func test_provinces_enriches_main_good_item_and_icon_preserving_legacy_keys() -> void:
	var s := _session()
	var before: String = _state_json(s)
	var rng_before: int = s.rng.state

	var provs: Array = GameQuery.provinces(s)
	assert_true(provs.size() > 270, "all world provinces returned")
	assert_eq(_state_json(s), before, "provinces() is strictly read-only")
	assert_eq(s.rng.state, rng_before, "provinces() does not draw from RNG")

	var saw_named_item: int = 0
	for p_v in provs:
		var p: Dictionary = p_v as Dictionary
		var st: Dictionary = Dictionary(p.get("stats", {}))
		# Legacy keys preserved
		for legacy_k in ["population", "capacity", "development", "main_good", "secondary_goods", "slots"]:
			assert_true(st.has(legacy_k), "province %s preserves legacy stats.%s" % [str(p.get("id", "")), legacy_k])
		# New keys present with exact types
		assert_true(st.has("main_good_item") and st["main_good_item"] is String)
		assert_true(st.has("main_good_item_name") and st["main_good_item_name"] is String)
		assert_true(st.has("main_good_icon") and st["main_good_icon"] is String)
		var item_id: String = str(st["main_good_item"])
		var item_name: String = str(st["main_good_item_name"])
		var icon_path: String = str(st["main_good_icon"])
		if item_id != "":
			saw_named_item += 1
			assert_eq(icon_path, "res://assets/icons/trade_goods/%s.png" % item_id, "named good icon path matches canonical convention")
			assert_true(item_name != "", "named good has display name for %s" % item_id)
		elif st.get("main_good", null) != null and str(st["main_good"]) != "":
			assert_eq(icon_path, "res://assets/icons/trade_goods/class_%s.png" % str(st["main_good"]), "fallback uses class icon")
		else:
			assert_eq(icon_path, "", "empty good uses empty icon path")
	assert_true(saw_named_item > 100, "live world provinces populate named main_good_item (%d found)" % saw_named_item)

	# Deterministic tie-breaking by good_id ascending
	var live1: Dictionary = s.db.get_record(Provinces.TABLE, Provinces.rid(1))
	assert_false(live1.is_empty())
	live1["production_value"] = {"tinh_thiet": 250.0, "han_ngoc": 250.0, "xich_dong": 120.0}
	var pv1: Dictionary = GameQuery.province(s, 1)
	assert_eq(str(pv1.stats.main_good_item), "han_ngoc", "tie broken deterministically by id ascending (han_ngoc < tinh_thiet)")
	assert_eq(str(pv1.stats.main_good_item_name), str(s.gd.material("han_ngoc").get("name", "")))
	assert_eq(str(pv1.stats.main_good_icon), "res://assets/icons/trade_goods/han_ngoc.png")
	s.shutdown()


func test_province_returns_named_production_goods_own_goods_by_class_and_links() -> void:
	var s := _session()
	var settle_id: int = -1
	var wild_id: int = -1
	Provinces.flush_values(s.db)
	for v in s.db.all(Provinces.TABLE):
		var vid: String = str(v.get("id", ""))
		if not vid.begins_with("v"):
			continue
		var n: int = int(vid.substr(1))
		if settle_id < 0 and str(v.get("kind", "")) == "settlement" and Dictionary(v.get("production_value", {})).size() >= 3:
			settle_id = n
		if wild_id < 0 and str(v.get("kind", "")) != "settlement" and not Dictionary(v.get("own_value", {})).is_empty():
			wild_id = n
		if settle_id > 0 and wild_id > 0:
			break
	assert_true(settle_id > 0, "found live settlement province with multiple goods")
	assert_true(wild_id > 0, "found live wilderness province with own_value")

	var pv: Dictionary = GameQuery.province(s, settle_id)
	assert_false(pv.is_empty())
	# Deep-link fields
	assert_true(str(pv.get("region_id", "")) != "", "province includes region_id")
	assert_true(str(pv.get("market_id", "")).begins_with("mk:"), "province includes market_id")
	# Legacy fields still intact
	for k in ["region_name", "holder_name", "lord_name", "place_ids", "art_order", "stats", "orders"]:
		assert_true(pv.has(k), "province preserves legacy key %s" % k)
	var st: Dictionary = pv.stats
	assert_true(bool(st.get("live", false)))
	assert_true(st.has("production") and st.has("own_output") and st.has("main_good") and st.has("secondary_goods"))

	# Named production_goods breakdown
	var pgoods: Array = Array(st.get("production_goods", []))
	assert_true(pgoods.size() >= 3, "settlement province has >= 3 production_goods")
	assert_eq(str(pgoods[0].id), str(st.main_good_item), "production_goods[0] matches main_good_item")
	for i in pgoods.size():
		var g: Dictionary = pgoods[i] as Dictionary
		for req_k in ["id", "name", "good_class", "kind", "element", "rarity", "value", "own_value", "from_wilds", "unit_value", "units_est", "is_specialty", "icon", "class_icon"]:
			assert_true(g.has(req_k), "production_goods[%d] has key %s" % [i, req_k])
		assert_true(["herb", "ore", "beast", "special"].has(str(g.kind)), "valid kind: %s" % str(g.kind))
		assert_eq(str(g.icon), "res://assets/icons/trade_goods/%s.png" % str(g.id))
		assert_eq(str(g.class_icon), "res://assets/icons/trade_goods/class_%s.png" % str(g.good_class))
		assert_true(float(g.value) > 0.0)
		assert_true(float(g.from_wilds) >= 0.0, "from_wilds never negative")
		assert_near(float(g.units_est), float(g.value) / maxf(1.0, float(g.unit_value)), 0.05)
		if i > 0:
			var prev: Dictionary = pgoods[i - 1] as Dictionary
			assert_true(float(prev.value) > float(g.value) - 1e-6 or (absf(float(prev.value) - float(g.value)) <= 1e-6 and str(prev.id) < str(g.id)),
				"production_goods sorted descending by value, tie-broken by id")

	# own_goods
	var ogoods: Array = Array(st.get("own_goods", []))
	for og_v in ogoods:
		var og: Dictionary = og_v as Dictionary
		assert_near(float(og.from_wilds), 0.0, 1e-6, "own_goods has from_wilds == 0")
		assert_near(float(og.own_value), float(og.value), 1e-6)

	# goods_by_class grouping consistency
	var by_cls: Dictionary = Dictionary(st.get("goods_by_class", {}))
	var grouped_count: int = 0
	for cid in by_cls:
		for row_v in Array(by_cls[cid]):
			var row: Dictionary = row_v as Dictionary
			assert_eq(str(row.good_class), str(cid), "goods_by_class bucket matches good_class")
			grouped_count += 1
	assert_eq(grouped_count, pgoods.size(), "goods_by_class partitions all production_goods")

	# secondary_good_items excludes main_good_item and caps at 3
	var sec_items: Array = Array(st.get("secondary_good_items", []))
	assert_true(sec_items.size() >= 1 and sec_items.size() <= 3, "secondary_good_items lists top 2-3 excluding main")
	for si_v in sec_items:
		var si: Dictionary = si_v as Dictionary
		assert_true(str(si.id) != str(st.main_good_item), "secondary_good_items excludes main_good_item")
		for sk in ["id", "name", "good_class", "value", "icon", "is_specialty"]:
			assert_true(si.has(sk), "secondary_good_items entry has %s" % sk)

	# Wilderness province falls back cleanly to own_value
	var wpv: Dictionary = GameQuery.province(s, wild_id)
	assert_false(wpv.is_empty())
	assert_true(str(wpv.stats.main_good_item) != "", "wilderness province populates main_good_item from own_value")
	assert_true(Array(wpv.stats.production_goods).size() > 0, "wilderness province exposes own_value in production_goods")
	assert_true(Array(wpv.stats.own_goods).size() > 0, "wilderness province exposes own_goods")
	s.shutdown()


func test_economy_view_returns_36_goods_consistent_totals_markets_and_classes() -> void:
	var s := _session()
	var ev: Dictionary = GameQuery.economy_view(s)

	# Top-level contract
	for k in ["season", "year", "player_market_id", "player_region_id", "player_region_name", "summary", "goods", "markets", "classes"]:
		assert_true(ev.has(k), "economy_view has top-level key %s" % k)
	assert_eq(int(ev.season), s.season)
	assert_eq(int(ev.year), s.year)
	assert_true(str(ev.player_market_id).begins_with("mk:"), "player_market_id resolved")
	assert_true(str(ev.player_region_id) != "", "player_region_id resolved")
	assert_true(str(ev.player_region_name) != "", "player_region_name resolved")

	var summary: Dictionary = ev.summary
	var goods: Array = Array(ev.goods)
	var markets: Array = Array(ev.markets)
	var classes: Array = Array(ev.classes)

	assert_eq(int(summary.total_goods), 36, "all 36 catalogued raw trade goods counted")
	assert_eq(goods.size(), 36, "goods array contains all 36 catalogued goods (11 herbs + 25 materials)")
	assert_true(int(summary.active_goods) > 0 and int(summary.active_goods) <= 36, "active_goods in (0, 36]")
	assert_eq(int(summary.market_count), markets.size(), "summary.market_count matches markets.size()")
	assert_true(markets.size() >= 7, "all great sect markets present")
	assert_eq(int(summary.active_links), WorldEconomy.links(s.gd, s.db).size(), "active_links matches WorldEconomy.links()")
	assert_true(float(summary.world_output_lt) > 0.0, "world_output_lt > 0")
	assert_true(float(summary.world_stock_lt) > 0.0, "world_stock_lt > 0")

	# Verify goods sorting (herb -> ore -> beast -> special, rarity asc, id asc), schema, and totals
	var kind_rank := {"herb": 0, "ore": 1, "beast": 2, "special": 3}
	var goods_out_sum: float = 0.0
	var goods_stk_sum: float = 0.0
	var spec_n: int = 0
	var seen_goods := {}
	var any_top_provs: bool = false
	var any_market_prices: bool = false
	for i in goods.size():
		var g: Dictionary = goods[i] as Dictionary
		var gid: String = str(g.id)
		assert_false(seen_goods.has(gid), "unique good id: %s" % gid)
		seen_goods[gid] = true
		for gk in ["id", "name", "kind", "good_class", "element", "rarity", "unit_value", "weight", "icon", "class_icon",
				"is_specialty", "producing_regions", "world_output", "world_stock", "avg_price_mult", "local_price_mult",
				"local_scarcity", "local_stock", "local_unit_price", "min_market", "max_market", "top_provinces",
				"market_prices", "used_in_crafts"]:
			assert_true(g.has(gk), "good %s has key %s" % [gid, gk])
		assert_eq(str(g.icon), "res://assets/icons/trade_goods/%s.png" % gid)
		assert_eq(str(g.class_icon), "res://assets/icons/trade_goods/class_%s.png" % str(g.good_class))
		assert_true(float(g.unit_value) >= 1.0)
		assert_true(float(g.weight) >= 1.0)
		assert_true(Array(g.used_in_crafts).size() >= 1, "good %s has crafting uses" % gid)
		if bool(g.is_specialty):
			spec_n += 1
		goods_out_sum += float(g.world_output)
		goods_stk_sum += float(g.world_stock)
		if i > 0:
			var prev: Dictionary = goods[i - 1] as Dictionary
			var pk: int = int(kind_rank[str(prev.kind)])
			var ck: int = int(kind_rank[str(g.kind)])
			assert_true(pk < ck or (pk == ck and (int(prev.rarity) < int(g.rarity) or (int(prev.rarity) == int(g.rarity) and str(prev.id) < gid))),
				"goods sorted by kind, rarity, id at index %d (%s vs %s)" % [i, str(prev.id), gid])
		# Top provinces sorted desc & capped at 6
		var tp: Array = Array(g.top_provinces)
		assert_true(tp.size() <= 6, "top_provinces capped at 6")
		if not tp.is_empty():
			any_top_provs = true
		for ti in tp.size():
			var pr: Dictionary = tp[ti] as Dictionary
			for pk_r in ["province_id", "name", "region_name", "holder_name", "value", "is_main_good"]:
				assert_true(pr.has(pk_r), "top_provinces entry has %s" % pk_r)
			assert_true(int(pr.province_id) > 0)
			if ti > 0:
				assert_true(float((tp[ti - 1] as Dictionary).value) >= float(pr.value) - 1e-6)
		# Market prices sorted asc & consistent with min/max market
		var mp: Array = Array(g.market_prices)
		if not mp.is_empty():
			any_market_prices = true
			var lo: Dictionary = g.min_market
			var hi: Dictionary = g.max_market
			assert_eq(str(lo.market_id), str((mp[0] as Dictionary).market_id))
			assert_eq(str(hi.market_id), str((mp[mp.size() - 1] as Dictionary).market_id))
			assert_true(float(lo.unit_price) <= float(hi.unit_price) + 1e-6)
			for mi in mp.size():
				var row: Dictionary = mp[mi] as Dictionary
				for mk_k in ["market_id", "region_id", "region_name", "holder_name", "price_mult", "scarcity", "unit_price", "stock", "supply"]:
					assert_true(row.has(mk_k), "market_prices entry has %s" % mk_k)
				if mi > 0:
					assert_true(float((mp[mi - 1] as Dictionary).unit_price) <= float(row.unit_price) + 1e-6)
	assert_true(any_top_provs, "at least one good has top_provinces")
	assert_true(any_market_prices, "at least one good has market_prices")
	assert_eq(int(summary.specialty_count), spec_n, "summary.specialty_count matches goods specialties")
	assert_near(goods_out_sum, float(summary.world_output_lt), 5.0, "sum(goods.world_output) == summary.world_output_lt")
	assert_near(goods_stk_sum, float(summary.world_stock_lt), 5.0, "sum(goods.world_stock) == summary.world_stock_lt")

	# Verify markets sorting, player marker, specialties, top_goods, links, and totals
	var m_out_sum: float = 0.0
	var m_stk_sum: float = 0.0
	var player_here_count: int = 0
	var any_m_specs: bool = false
	for mi in markets.size():
		var m: Dictionary = markets[mi] as Dictionary
		for mk in ["market_id", "region_id", "region_name", "holder_name", "is_player_here", "avg_price_mult",
				"total_output", "total_stock", "province_count", "avg_access", "specialties", "top_goods",
				"class_prices", "links"]:
			assert_true(m.has(mk), "market %s has key %s" % [str(m.get("market_id", "")), mk])
		if bool(m.is_player_here):
			player_here_count += 1
			assert_eq(str(m.market_id), str(ev.player_market_id))
		m_out_sum += float(m.total_output)
		m_stk_sum += float(m.total_stock)
		assert_true(int(m.province_count) > 0, "each market covers provinces")
		assert_true(float(m.avg_access) > 0.0 and float(m.avg_access) <= 1.001)
		assert_true(Array(m.top_goods).size() <= 5 and Array(m.top_goods).size() > 0)
		if not Array(m.specialties).is_empty():
			any_m_specs = true
			for sp_v in Array(m.specialties):
				var sp: Dictionary = sp_v as Dictionary
				for spk in ["id", "name", "icon", "good_class"]:
					assert_true(sp.has(spk))
		if mi > 0:
			assert_true(float((markets[mi - 1] as Dictionary).total_output) >= float(m.total_output) - 1e-6,
				"markets sorted descending by total_output")
		for ln_v in Array(m.links):
			var ln: Dictionary = ln_v as Dictionary
			for lk in ["other_market_id", "other_region_name", "flow_lt", "direction"]:
				assert_true(ln.has(lk), "market link has %s" % lk)
			assert_true(["export", "import", "balanced"].has(str(ln.direction)))
	assert_eq(player_here_count, 1, "exactly one market marked is_player_here")
	assert_true(any_m_specs or spec_n == 0, "specialties mapped onto owning markets")
	assert_near(m_out_sum, float(summary.world_output_lt), 5.0, "sum(markets.total_output) == summary.world_output_lt")
	assert_near(m_stk_sum, float(summary.world_stock_lt), 5.0, "sum(markets.total_stock) == summary.world_stock_lt")

	# Verify all 9 raw classes
	assert_eq(classes.size(), 9, "all 9 raw good classes present (herb1..3, ore1..2, beast1..2, special1..2)")
	var c_out_sum: float = 0.0
	var c_stk_sum: float = 0.0
	var c_ids: Array = []
	for c_v in classes:
		var c: Dictionary = c_v as Dictionary
		c_ids.append(str(c.id))
		for ck in ["id", "kind", "rarity_band", "icon", "world_output", "world_stock", "avg_price_mult", "local_price_mult"]:
			assert_true(c.has(ck), "class %s has key %s" % [str(c.id), ck])
		assert_eq(str(c.icon), "res://assets/icons/trade_goods/class_%s.png" % str(c.id))
		c_out_sum += float(c.world_output)
		c_stk_sum += float(c.world_stock)
	for want_c in ["herb1", "herb2", "herb3", "ore1", "ore2", "beast1", "beast2", "special1", "special2"]:
		assert_true(c_ids.has(want_c), "classes includes %s" % want_c)
	assert_near(c_out_sum, float(summary.world_output_lt), 5.0, "sum(classes.world_output) == summary.world_output_lt")
	assert_near(c_stk_sum, float(summary.world_stock_lt), 5.0, "sum(classes.world_stock) == summary.world_stock_lt")
	s.shutdown()


func test_economy_view_and_province_are_strictly_read_only_deep_copies() -> void:
	var s := _session()
	var before: String = _state_json(s)
	var rng_before: int = s.rng.state

	var pv: Dictionary = GameQuery.province(s, 1)
	var ev: Dictionary = GameQuery.economy_view(s)
	assert_eq(_state_json(s), before, "province() and economy_view() leave world state bit-identical")
	assert_eq(s.rng.state, rng_before, "province() and economy_view() leave session RNG untouched")

	# Aggressively mutate returned snapshots
	pv["region_name"] = "MUTATED"
	pv["market_id"] = "MUTATED"
	if not Array(pv.stats.production_goods).is_empty():
		(pv.stats.production_goods[0] as Dictionary)["name"] = "MUTATED"
	ev["player_region_name"] = "MUTATED"
	ev.summary["world_output_lt"] = -99999.0
	(ev.goods[0] as Dictionary)["name"] = "MUTATED"
	if not Array(ev.markets).is_empty():
		(ev.markets[0] as Dictionary)["holder_name"] = "MUTATED"
		Dictionary((ev.markets[0] as Dictionary).class_prices)["herb1"] = -99.0

	assert_eq(_state_json(s), before, "mutating returned snapshots never mutates WorldDB")
	var ev2: Dictionary = GameQuery.economy_view(s)
	assert_true(str((ev2.goods[0] as Dictionary).name) != "MUTATED", "fresh economy_view unaffected by caller mutations")
	assert_true(float(ev2.summary.world_output_lt) > 0.0)
	s.shutdown()


func test_null_and_uninitialized_sessions_handled_safely() -> void:
	# Null session
	var ev_null: Dictionary = GameQuery.economy_view(null)
	assert_eq(int(ev_null.summary.total_goods), 0)
	assert_eq(Array(ev_null.goods).size(), 0)
	assert_eq(Array(ev_null.markets).size(), 0)
	assert_eq(Array(ev_null.classes).size(), 0)
	assert_eq(GameQuery.provinces(null), [])
	assert_eq(GameQuery.province(null, 1), {})

	# Uninitialized session (GameData loaded, empty WorldDB, null player)
	var gd: GameData = _small_gd()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var empty_s := GameSession.new(gd, llm, TestFixtures.tree())
	empty_s.ratings_background = false
	empty_s.db = WorldDB.new()
	empty_s.player = null

	var ev_empty: Dictionary = GameQuery.economy_view(empty_s)
	assert_eq(int(ev_empty.summary.total_goods), 36, "all 36 catalogued goods still returned on empty WorldDB")
	assert_eq(int(ev_empty.summary.active_goods), 0)
	assert_eq(int(ev_empty.summary.market_count), 0)
	assert_eq(Array(ev_empty.goods).size(), 36)
	assert_eq(Array(ev_empty.markets).size(), 0)
	assert_eq(Array(ev_empty.classes).size(), 9)
	assert_eq(str(ev_empty.player_market_id), "")
	assert_near(float((ev_empty.goods[0] as Dictionary).local_price_mult), 1.0, 1e-6)

	var provs_empty: Array = GameQuery.provinces(empty_s)
	assert_true(provs_empty.size() > 270, "bake provinces still returned on empty WorldDB")
	assert_true(Dictionary(provs_empty[0].stats).has("main_good_icon"), "bake provinces enriched with main_good_icon")
	var pv1_empty: Dictionary = GameQuery.province(empty_s, 1)
	assert_false(pv1_empty.is_empty())
	assert_eq(str(pv1_empty.stats.main_good_item), "")
	assert_eq(Array(pv1_empty.stats.production_goods).size(), 0)
	assert_eq(str(pv1_empty.market_id), "")
	empty_s.shutdown()


func test_economy_view_reflects_season_tick_prices_and_links() -> void:
	var s := _session(6109)
	# Tick one economy season so live prices, scarcity, and link flows settle beyond initial calibration
	MapProduction.season(s.gd, s.db, false, true)
	Provinces.season(s.gd, s.db, 1, s.year, true)
	WorldEconomy.season(s.gd, s.db)

	var before: String = _state_json(s)
	var ev: Dictionary = GameQuery.economy_view(s)
	assert_eq(_state_json(s), before, "economy_view after lazy Provinces.season + WorldEconomy.season is still read-only vs to_dict()")
	assert_eq(Array(ev.goods).size(), 36)
	assert_true(float(ev.summary.world_output_lt) > 0.0)
	assert_true(float(ev.summary.world_stock_lt) > 0.0)
	# At least one good should show non-trivial scarcity or price variation across markets
	var any_varied: bool = false
	for g_v in Array(ev.goods):
		var g: Dictionary = g_v as Dictionary
		if absf(float(g.local_scarcity) - 1.0) > 1e-4 or absf(float(g.avg_price_mult) - 1.0) > 1e-4:
			any_varied = true
			break
	assert_true(any_varied, "live economy_view reflects real market price and scarcity variation after season tick")
	s.shutdown()
