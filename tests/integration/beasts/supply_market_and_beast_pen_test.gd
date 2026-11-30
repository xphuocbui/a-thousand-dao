extends DaoTestSuite
## Integration test suite for M1 Spirit Beasts Story 002 (m1-sb-002):
## Continent-11 supply & site_split, Market primary_market_place_id visibility floor,
## Provinces._staple_cover() band-1 guard, ItemFactory/ItemRarity companion eggs & broods,
## Market Stage-1/Stage-2B companion evaluation, Sect Beast Hall (Ngự Thú Đường),
## MapWorks.build() material_resource_kinds & burn_craft conservation, CaveAbode.lines() beast_pen,
## BeastKeeper split pen reads, and S6 / Provinces.season() tick budget.
## Spec: design/gdd/spirit-beasts.md (Rules 4, 6, 8; AC-SB-12, AC-SB-16, AC-SB-24b).

var _base_world: Dictionary = {}


func before() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 7
	_base_world = WorldBuilder.new(game_data(), TestFixtures.tree()).generate(r, "7").to_dict()


func _fresh_world() -> WorldDB:
	return WorldDB.from_dict(_base_world.duplicate(true))


func _sum_dict_ints(d: Dictionary) -> int:
	var s: int = 0
	for k in d:
		s += int(d[k])
	return s


func test_ac1_continent11_supply_primary_hub_shelf_and_staple_cover_guard() -> void:
	var gd := game_data()

	# 1. MapProduction.kind_split() unit conservation across beast, special, and ore site_split sites
	var sp_lava: Dictionary = MapProduction.kind_split(gd, "special", "dia_hoa_tinh", 1000)
	assert_eq(_sum_dict_ints(sp_lava), 1000, "dia_hoa_tinh site_split preserves exact sum")
	assert_true(int(sp_lava.get("thien_hoa_tinh", 0)) > 0, "thien_hoa_tinh receives positive split from lava_vent")

	var sp_spring: Dictionary = MapProduction.kind_split(gd, "special", "linh_tuyen_thuy", 1000)
	assert_eq(_sum_dict_ints(sp_spring), 1000, "linh_tuyen_thuy site_split preserves exact sum")
	assert_true(int(sp_spring.get("huyen_bang_tinh", 0)) > 0, "huyen_bang_tinh receives positive split from hot_spring")

	var sp_earth: Dictionary = MapProduction.kind_split(gd, "ore", "huyen_hoang_thach", 1000)
	assert_eq(_sum_dict_ints(sp_earth), 1000, "huyen_hoang_thach site_split preserves exact sum")
	assert_true(int(sp_earth.get("hau_tho_tinh", 0)) > 0, "hau_tho_tinh receives positive split from Earth mine")

	var sp_beast: Dictionary = MapProduction.kind_split(gd, "beast", "yeu_cot", 1000)
	assert_eq(_sum_dict_ints(sp_beast), 1000, "beast kind_split preserves exact sum")
	assert_true(int(sp_beast.get("yeu_dan_kim", 0)) > 0, "yeu_dan_kim receives positive split from beast_lair")
	assert_true(int(sp_beast.get("yeu_hon_tinh", 0)) > 0, "yeu_hon_tinh receives positive split from beast_lair")

	# 2. Live Continent-11 Season-0 production & Market.restock_raw() primary_market_place_id floor (AC-SB-24b)
	# WorldBuilder.generate() runs Season-0 MapProduction.season(), Provinces.season(), and WorldEconomy.build();
	# verify all 5 new R3-R4 materials have strictly positive Season-0 Continent-11 production, then tick 1 season
	# of WorldEconomy.season() (first playable season) and verify pool[g] >= unit_value shelves >= 1 on primary hub.
	var db := _fresh_world()

	var new_mats: Array[String] = [
		"yeu_dan_kim",
		"yeu_hon_tinh",
		"huyen_bang_tinh",
		"thien_hoa_tinh",
		"hau_tho_tinh",
	]
	assert_near(TradeGoods.unit_value(gd, "yeu_hon_tinh"), 180.0, 1e-9, "yeu_hon_tinh unit_value == 180")

	var prod_totals := {}
	for reg in db.all("regions"):
		var pv: Dictionary = reg.get("production_value", {})
		for mat_id in new_mats:
			prod_totals[mat_id] = float(prod_totals.get(mat_id, 0.0)) + float(pv.get(mat_id, 0.0))
	for mat_id in new_mats:
		assert_true(float(prod_totals.get(mat_id, 0.0)) > 0.0,
			"Season-0 Continent-11 production > 0 for %s (got %.2f)" % [mat_id, float(prod_totals.get(mat_id, 0.0))])

	# Advance 1 live economy season so unshelved R3-R4 starting pools accumulate Season-1 S_own
	MapProduction.season(gd, db, false, true)
	Provinces.season(gd, db)
	WorldEconomy.season(gd, db)

	var items := ItemFactory.new(gd)
	var mkt := Market.new(gd, db, items)
	var barred: Array = Market.breakthrough_main_herbs(gd)
	assert_eq(barred.size(), 4, "4 breakthrough main herbs identified")

	var markets: Array = db.find(WorldEconomy.TABLE, func(x): return str(x.id).begins_with("mk:"))
	assert_true(markets.size() >= 7, "Continent-11 has all great-sect markets")

	var max_pool := {}
	var shelved_new := {}
	var pool_qualified := {}
	for m in markets:
		var primary_id: String = Market.resolve_primary_market_place(gd, db, m)
		assert_true(primary_id != "", "market %s resolved a primary_market_place_id" % str(m.id))
		assert_eq(str(m.get("primary_market_place_id", "")), primary_id, "primary_market_place_id persisted on market")
		var primary_place: Dictionary = db.get_record("places", primary_id)
		assert_true(bool(primary_place.get("market", false)), "primary_market_place_id %s has market == true" % primary_id)

		# Inject breakthrough main herbs into pool to prove strict pre-floor filtering (non-vacuous!)
		for bh in barred:
			var bcid: String = WorldEconomy.class_of(gd, str(bh))
			if m.classes.has(bcid):
				m.classes[bcid].pool[str(bh)] = TradeGoods.unit_value(gd, str(bh)) * 500.0

		# Record which new materials qualify (pool[g] >= unit_value) on this market
		for mat_id in new_mats:
			var cid: String = WorldEconomy.class_of(gd, mat_id)
			var pv_m: float = float(m.classes.get(cid, {}).get("pool", {}).get(mat_id, 0.0))
			max_pool[mat_id] = maxf(float(max_pool.get(mat_id, 0.0)), pv_m)
			if pv_m >= TradeGoods.unit_value(gd, mat_id):
				pool_qualified[mat_id] = true

		# Force fresh raw restock on primary_market_place_id
		primary_place.erase("shelf_season")
		mkt.restock_raw(primary_id)
		for it in mkt.stock(primary_id):
			var tpl: String = str(it.get("template", ""))
			assert_false(barred.has(tpl), "breakthrough main herb %s must never appear on shelf at %s" % [tpl, primary_id])
			if str(it.get("kind", "")) == "material" and new_mats.has(tpl) and int(it.get("qty", 0)) >= 1:
				shelved_new[tpl] = int(shelved_new.get(tpl, 0)) + int(it.get("qty", 0))

	print("Season-1 max pool across Continent-11 markets: ", max_pool)
	for mat_id in new_mats:
		assert_true(pool_qualified.has(mat_id), "at least one Continent-11 market has pool[%s] >= unit_value (max=%.2f)" % [mat_id, float(max_pool.get(mat_id, 0.0))])
		assert_true(int(shelved_new.get(mat_id, 0)) >= 1,
			"primary_market_place_id shelves >= 1 unit of %s (got %d)" % [mat_id, int(shelved_new.get(mat_id, 0))])

	# 3. Edge case: deterministic tie-breaking (highest w_place -> Euclidean distance -> place_id asc)
	#    AND pool[g] == unit_value - 0.01 omitted even on primary_market_place_id
	var sdb := WorldDB.new()
	sdb.put("sects", {"id": "s_tie", "name": "Tie Sect", "kind": "great", "status": "active", "hq_place_id": "pl_seat"})
	sdb.put("regions", {"id": "r_tie", "holder": "s_tie", "places": ["pl_seat", "pl_b", "pl_a", "pl_far", "pl_town"]})
	sdb.put("places", {"id": "pl_seat", "kind": "great_seat", "market": false, "region_id": "r_tie", "tile": [10, 10]})
	sdb.put("places", {"id": "pl_town", "kind": "town", "market": true, "region_id": "r_tie", "tile": [10, 11]})
	sdb.put("places", {"id": "pl_far", "kind": "city", "market": true, "region_id": "r_tie", "tile": [20, 10]})
	sdb.put("places", {"id": "pl_b", "kind": "city", "market": true, "region_id": "r_tie", "tile": [13, 14]})
	sdb.put("places", {"id": "pl_a", "kind": "city", "market": true, "region_id": "r_tie", "tile": [13, 14]})
	sdb.put(WorldEconomy.TABLE, {
		"id": "mk:s_tie",
		"sect_id": "s_tie",
		"hub_place_id": "pl_seat",
		"hub_tile": [10, 10],
		"season": 1,
		"regions": {"r_tie": {"p_loc": {"beast2": 1.0, "herb1": 1.0}, "d_r": {}}},
		"classes": {
			"beast2": {"kind": "beast", "p": 1.0, "pool": {"yeu_hon_tinh": 179.99, "yeu_dan_kim": 160.0}},
			"herb1": {"kind": "herb", "p": 1.0, "pool": {"ngung_khi_thao": 100.0}},
		},
		"player": {},
	})
	var sm_rec: Dictionary = sdb.get_record(WorldEconomy.TABLE, "mk:s_tie")
	assert_eq(Market.resolve_primary_market_place(gd, sdb, sm_rec), "pl_a",
		"selects city (w=8 > town w=4), closer dist 5 < 10, then place_id 'pl_a' < 'pl_b'")
	var smkt := Market.new(gd, sdb, items)
	smkt.restock_raw("pl_a")
	var stock_a: Array = smkt.stock("pl_a")
	var has_dan_kim: bool = false
	var has_hon_tinh: bool = false
	for it in stock_a:
		if str(it.get("template", "")) == "yeu_dan_kim":
			has_dan_kim = true
		if str(it.get("template", "")) == "yeu_hon_tinh":
			has_hon_tinh = true
	assert_true(has_dan_kim, "pool == unit_value (160) floors to >= 1 unit on primary_market_place_id")
	assert_false(has_hon_tinh, "pool == unit_value - 0.01 (179.99 < 180) is omitted even on primary_market_place_id")

	# 4. Provinces._staple_cover() & Provinces.yearly() band-1 guard (AC-SB-24b)
	var pdb := WorldDB.new()
	pdb.put("sects", {"id": "s1", "kind": "great", "status": "active", "wars": []})
	pdb.put("regions", {"id": "r1", "holder": "s1", "places": []})
	pdb.put(WorldEconomy.TABLE, {
		"id": "mk:s1",
		"sect_id": "s1",
		"classes": {
			"herb1": {"cover": 1.5},
			"herb2": {"cover": 0.0},
			"herb3": {"cover": 0.0},
			"beast1": {"cover": 1.5},
			"beast2": {"cover": 0.0},
			"ore1": {"cover": 0.0},
		},
	})
	var pv_test := {
		"id": "v1",
		"kind": "settlement",
		"seat_kind": "town",
		"region_id": "r1",
		"population": 10.0,
		"p0": 10.0,
		"capacity": 12.0,
		"places": [],
		"buildings": [],
		"modifiers": [],
	}
	pdb.put(Provinces.TABLE, pv_test)
	assert_near(Provinces._staple_cover(pdb, pv_test), 1.5, 1e-9,
		"_staple_cover averages strictly herb1 and beast1 (beast2=0.0 never lowers cover)")
	Provinces.yearly(gd, pdb)
	assert_true(float(pv_test.population) > 10.0,
		"Provinces.yearly() grows population when herb1/beast1 cover is 1.5 even with beast2=0.0 (no false famine)")


func test_ac2_companion_item_schemas_rarity_stage2b_and_sect_beast_hall() -> void:
	var gd := game_data()
	var items := ItemFactory.new(gd)

	# 1. Companion item schemas, values, non-stacking, and ItemRarity.of()
	var egg_r3: Dictionary = items.beast_egg("crane_raptor", 3)
	var brood_t1: Dictionary = items.insect_brood("thiet_khai", 1)
	var egg_r1: Dictionary = items.beast_egg("crane_raptor", 1)

	assert_eq(str(egg_r3.kind), "beast_egg", "egg kind")
	assert_eq(str(egg_r3.family_id), "crane_raptor", "egg family_id")
	assert_eq(str(egg_r3.element), "phong", "egg element")
	assert_eq(int(egg_r3.realm_index), 1, "rarity 3 egg -> realm_index 1")
	assert_eq(int(egg_r3.rarity), 3, "egg rarity 3")
	assert_eq(int(egg_r3.qty), 1, "egg qty == 1")
	assert_eq(int(egg_r3.value), 2200, "rarity 3 egg value == 2200")
	assert_eq(Array(egg_r3.tags), ["companion", "beast", "crane", "bird"], "egg canonical tags")
	assert_false(bool(egg_r3.bound), "egg bound default false")
	assert_false(bool(egg_r3.reserved), "egg reserved default false")
	assert_false(ItemFactory.is_stackable(egg_r3), "beast_egg is non-stacking")
	assert_eq(ItemFactory.stack_key(egg_r3), [], "beast_egg has empty stack_key")

	assert_eq(str(brood_t1.kind), "insect_brood", "brood kind")
	assert_eq(str(brood_t1.species_id), "thiet_khai", "brood species_id")
	assert_eq(str(brood_t1.element), "kim", "brood element")
	assert_eq(int(brood_t1.tier), 1, "brood tier 1")
	assert_eq(int(brood_t1.start_count), 20, "brood default start_count == 20")
	assert_eq(int(brood_t1.qty), 1, "brood qty == 1")
	assert_eq(int(brood_t1.value), 500, "T1 brood value == 500")
	assert_eq(Array(brood_t1.tags), ["companion", "insect", "swarm", "thiet_khai"], "brood canonical tags")
	assert_false(ItemFactory.is_stackable(brood_t1), "insect_brood is non-stacking")
	assert_eq(ItemFactory.stack_key(brood_t1), [], "insect_brood has empty stack_key")

	assert_eq(items.value_of(egg_r3), 2200, "ItemFactory.value_of(egg_r3) == 2200")
	assert_eq(items.value_of(brood_t1), 500, "ItemFactory.value_of(brood_t1) == 500")
	assert_eq(items.value_of(egg_r1), 120, "ItemFactory.value_of(egg_r1) == 120")

	var expected_egg_vals := [120, 450, 2200, 12000, 45000]
	for r_i in range(1, 6):
		var e_i: Dictionary = items.beast_egg("wolf_hound", r_i)
		assert_eq(items.value_of(e_i), int(expected_egg_vals[r_i - 1]), "egg R%d value" % r_i)
		assert_eq(ItemRarity.of(gd, e_i), r_i, "ItemRarity.of(egg R%d) == %d" % [r_i, r_i])

	var expected_brood_vals := [120, 500, 2600, 15000, 60000]
	for t_i in range(0, 5):
		var b_i: Dictionary = items.insect_brood("thiet_khai", t_i)
		assert_eq(items.value_of(b_i), int(expected_brood_vals[t_i]), "brood T%d value" % t_i)
		assert_eq(ItemRarity.of(gd, b_i), t_i + 1, "ItemRarity.of(brood T%d) == %d" % [t_i, t_i + 1])

	assert_eq(ItemRarity.of(gd, egg_r3), 3, "ItemRarity.of(egg_r3) == 3")
	assert_eq(ItemRarity.of(gd, brood_t1), 2, "ItemRarity.of(brood_t1) == 2")
	assert_eq(ItemRarity.of(gd, egg_r1), 1, "ItemRarity.of(egg_r1) == 1")
	assert_true(items.describe(egg_r3).contains("2200 LT"), "describe(egg_r3) shows real value")
	assert_true(items.describe(brood_t1).contains("500 LT"), "describe(brood_t1) shows real value")

	# 2. Market Stage-1 / Stage-2B companion evaluation (AC-SB-16)
	var eval_db := WorldDB.new()
	var npc_match := {
		"id": "npc_tamer",
		"realm_index": 2,
		"thien_phu": {"than_hon": 60},
		"linh_can": {"elements": {"kim": 70.0, "moc": 60.0}, "variants": {"phong": 65.0}},
		"skills": {"ngu_thu": {"level": 2, "xp": 0.0}},
		"beasts": [],
		"insect_colonies": [],
		"capabilities": [],
	}
	var ev_egg: Dictionary = Market.evaluate_companion_offer(gd, eval_db, npc_match, egg_r3)
	assert_true(bool(ev_egg.eligible), "matching NPC eligible for R3 egg")
	assert_true(float(ev_egg.fit_raw) > 0.0, "R3 egg fit_raw > 0 (got %.3f)" % float(ev_egg.fit_raw))
	assert_true(float(ev_egg.g_eval) > 0.0, "R3 egg g_eval > 0 (got %.3f)" % float(ev_egg.g_eval))

	var ev_brood: Dictionary = Market.evaluate_companion_offer(gd, eval_db, npc_match, brood_t1)
	assert_true(bool(ev_brood.eligible), "matching NPC eligible for T1 brood")
	assert_true(float(ev_brood.fit_raw) > 0.0, "T1 brood fit_raw > 0 (got %.3f)" % float(ev_brood.fit_raw))
	assert_true(float(ev_brood.g_eval) > 0.0, "T1 brood g_eval > 0 (got %.3f)" % float(ev_brood.g_eval))

	# Negative Stage-1/2B guards: duplicate species, realm too high, ngu_thu == 0
	var npc_dup: Dictionary = npc_match.duplicate(true)
	npc_dup["insect_colonies"] = [{"id": "col_1", "species_id": "thiet_khai", "tier": 0, "count": 20}]
	var ev_dup: Dictionary = Market.evaluate_companion_offer(gd, eval_db, npc_dup, brood_t1)
	assert_false(bool(ev_dup.eligible), "duplicate species rejected in Stage-1")
	assert_near(float(ev_dup.g_eval), 0.0, 1e-9, "duplicate species g_eval == 0")

	var npc_low_realm: Dictionary = npc_match.duplicate(true)
	npc_low_realm["realm_index"] = 0
	assert_false(bool(Market.evaluate_companion_offer(gd, eval_db, npc_low_realm, egg_r3).eligible),
		"egg.realm_index > npc.realm_index rejected in Stage-1")

	var npc_no_skill: Dictionary = npc_match.duplicate(true)
	npc_no_skill["skills"] = {}
	assert_near(float(Market.evaluate_companion_offer(gd, eval_db, npc_no_skill, egg_r3).g_eval), 0.0, 1e-9,
		"ngu_thu == 0 yields Stage-2B g_eval == 0")

	# 3. Sect Beast Hall (Ngự Thú Đường) purchase & guards (AC-SB-16)
	var db := WorldDB.new()
	db.put(WorldEconomy.TABLE, {"id": "mk:s_open", "sect_id": "s_open", "season": 0, "classes": {}, "regions": {}, "player": {}})
	db.put("sects", {
		"id": "s_open",
		"name": "Thanh Phong Tông",
		"kind": "great",
		"status": "active",
		"treasury": 1000.0,
		"elements": ["phong"],
		"dials": {"openness": 2},
	})
	db.put("sects", {
		"id": "s_emb",
		"name": "Huyền Thiết Môn",
		"kind": "great",
		"status": "active",
		"treasury": 500.0,
		"elements": ["kim"],
		"dials": {"openness": 0},
	})
	var c := TestFixtures.character({"moc": 60, "kim": 60})
	c.id = "p_hall"
	c.linh_thach = 143
	var mkt := Market.new(gd, db, items)
	var sm := SectMembers.new(gd, db)
	sm.record("s_open", c.id)["standing"] = 10.0
	sm.record("s_emb", c.id)["standing"] = 15.0

	var money := MoneyLedger.new(db, c)
	money.open_season()

	# Short purse (143 < 144) -> refused with 0 deduction
	var r_short: Dictionary = mkt.buy_sect_beast_hall(c, "s_open", "beast_egg")
	assert_false(bool(r_short.ok), "short purse 143 refused")
	assert_eq(str(r_short.reason), "insufficient_stones", "short purse reason")
	assert_eq(c.linh_thach, 143, "0 stones deducted on short purse")
	assert_near(float(db.get_record("sects", "s_open").treasury), 1000.0, 1e-9, "sect treasury untouched")

	# Look-only lock -> refused with 0 stones moved
	c.linh_thach = 500
	var r_lock: Dictionary = mkt.buy_sect_beast_hall(c, "s_open", "beast_egg", {"look_only": true})
	assert_false(bool(r_lock.ok), "Look-only lock refused")
	assert_eq(str(r_lock.reason), "event_waiting", "Look-only reason")
	assert_eq(c.linh_thach, 500, "0 stones moved under Look-only lock")

	# Full cargo (30/30 wt with no storage container) -> refused with 0 stones moved
	var heavy: Dictionary = items.material("tinh_thiet", 6)   # 6 * 5 = 30 wt
	heavy["owner_id"] = c.id
	var heavy_id: String = db.add("items", heavy)
	assert_eq(Market.cargo_weight(gd, db, c.id), 30, "cargo weight == 30")
	assert_eq(Market.cargo_capacity(gd, db, c.id), 30, "base cargo capacity == 30")
	var r_cargo: Dictionary = mkt.buy_sect_beast_hall(c, "s_open", "beast_egg")
	assert_false(bool(r_cargo.ok), "full cargo refused")
	assert_eq(str(r_cargo.reason), "cargo_full", "cargo_full reason")
	assert_eq(c.linh_thach, 500, "0 stones moved when cargo full")
	db.remove("items", heavy_id)

	# Valid purchase at standing 10, purse >= 144 -> transfers exact 144 LT to sect:s_open with cause sect_beast_hall
	c.linh_thach = 144
	var r_ok: Dictionary = mkt.buy_sect_beast_hall(c, "s_open", "beast_egg")
	assert_true(bool(r_ok.ok), "valid Beast Hall purchase succeeds: %s" % str(r_ok))
	assert_eq(int(r_ok.price), 144, "exact price ceil(1.2 * 120) == 144")
	assert_eq(c.linh_thach, 0, "exact 144 LT deducted")
	assert_near(float(db.get_record("sects", "s_open").treasury), 1144.0, 1e-6, "exact 144 LT transferred to sect:s_open")
	assert_near(float(money.books().get("moved", {}).get("sect_beast_hall", 0.0)), 144.0, 1e-6, "cause == sect_beast_hall")
	assert_near(float(money.season_check().gap), 0.0, 1e-6, "Formula H conservation |gap| == 0")
	var bought: Dictionary = db.get_record("items", str(r_ok.item_id))
	assert_eq(str(bought.kind), "beast_egg", "purchased item is beast_egg")
	assert_eq(int(bought.rarity), 1, "starter egg is T0 rarity 1")
	assert_eq(int(bought.realm_index), 0, "starter egg is realm_index 0")

	# 2nd purchase from same sect in same life -> refused
	c.linh_thach = 500
	var r_dup: Dictionary = mkt.buy_sect_beast_hall(c, "s_open", "insect_brood")
	assert_false(bool(r_dup.ok), "2nd purchase from same sect refused")
	assert_eq(str(r_dup.reason), "already_claimed", "already_claimed reason")
	assert_eq(c.linh_thach, 500, "0 stones moved on 2nd purchase")

	# Embargoed sect (openness == 0): refuses non-member, permits member
	var r_emb_out: Dictionary = mkt.buy_sect_beast_hall(c, "s_emb", "insect_brood")
	assert_false(bool(r_emb_out.ok), "non-member refused at Embargoed sect")
	assert_eq(str(r_emb_out.reason), "sect_embargoed", "sect_embargoed reason")
	assert_eq(c.linh_thach, 500, "0 stones moved on Embargo refusal")

	c.sect_id = "s_emb"
	var r_emb_mem: Dictionary = mkt.buy_sect_beast_hall(c, "s_emb", "insect_brood")
	assert_true(bool(r_emb_mem.ok), "sect member permitted at Embargoed sect: %s" % str(r_emb_mem))
	assert_eq(c.linh_thach, 356, "500 - 144 == 356")
	assert_near(float(db.get_record("sects", "s_emb").treasury), 644.0, 1e-6, "exact 144 LT transferred to sect:s_emb")
	assert_near(float(money.season_check().gap), 0.0, 1e-6, "Formula H conservation holds across member purchase")


func test_ac3_cave_abode_beast_pen_map_works_split_reads_and_dormancy() -> void:
	var gd := game_data()
	var items := ItemFactory.new(gd)

	# 1. On-continent Cave Abode with MapWorks.build() material_resource_kinds & burn_craft conservation
	var db := WorldDB.new()
	db.put(WorldEconomy.TABLE, {"id": "mk:s1", "sect_id": "s1", "season": 0, "classes": {}, "regions": {}, "player": {}})
	var c := TestFixtures.character({"moc": 50})
	c.id = "p_pen"
	c.home_id = "pl_home"
	c.location_id = "pl_home"
	c.linh_thach = 10000

	var home := {
		"id": "pl_home",
		"name": "Thanh Mộc Động Phủ",
		"kind": "abode",
		"owner_id": c.id,
		"qi": {
			"shares": {"moc": 50.0, "tho": 20.0},
			"land_density": 1.2,
			"layer1": {c.id: {}},
			"abode": {
				"owner": c.id,
				"grade": 3,
				"unpaid": 0,
				"pending": 0,
				"state": "open",
				"order": [],
				"dormant": [],
			},
		},
	}
	db.put("places", home)
	db.put("places", {"id": "pl_away", "name": "Bắc Thành", "kind": "city", "qi": {"shares": {}, "land_density": 1.0}})

	var money := MoneyLedger.new(db, c)
	money.open_season()

	# Reject linh_thach_khoang, bound, reserved, low-rarity R1 beast (yeu_cot), and wrong-element R2 ore (han_ngoc)
	for bad_spec in [
		{"tpl": "linh_thach_khoang", "qty": 5, "bound": false, "reserved": false},
		{"tpl": "yeu_dan", "qty": 5, "bound": true, "reserved": false},
		{"tpl": "linh_moc_tam", "qty": 5, "bound": false, "reserved": true},
		{"tpl": "yeu_cot", "qty": 5, "bound": false, "reserved": false},
		{"tpl": "han_ngoc", "qty": 5, "bound": false, "reserved": false},
	]:
		var bi: Dictionary = items.material(str(bad_spec.tpl), int(bad_spec.qty))
		bi["bound"] = bool(bad_spec.bound)
		bi["reserved"] = bool(bad_spec.reserved)
		bi["owner_id"] = c.id
		db.add("items", bi)
	var r_bad: Dictionary = MapWorks.build(gd, db, c, home, "beast_pen")
	assert_false(bool(r_bad.ok), "beast_pen rejects linh_thach_khoang, bound, reserved, R1 beast, and non-moc ore")
	assert_eq(c.linh_thach, 10000, "0 stones spent on invalid materials")

	# Accept R2 resource_kind == "beast" (yeu_dan) for Level 1 and R3 element == "moc" (linh_moc_tam) for Levels 2-3
	var m_beast: Dictionary = items.material("yeu_dan", 1)
	m_beast["owner_id"] = c.id
	db.add("items", m_beast)
	var m_moc: Dictionary = items.material("linh_moc_tam", 5)
	m_moc["owner_id"] = c.id
	db.add("items", m_moc)

	var expected_burn: int = 0
	for target_lv in [1, 2, 3]:
		var c_cost: int = int(MapWorks.cost(gd, "beast_pen", target_lv).lt)
		var r_lv: Dictionary = MapWorks.build(gd, db, c, home, "beast_pen")
		assert_true(bool(r_lv.ok), "beast_pen built to level %d: %s" % [target_lv, str(r_lv.lines)])
		expected_burn += c_cost
	assert_eq(int(home.qi.layer1[c.id]["beast_pen"].level), 3, "beast_pen reached level 3")
	assert_eq(c.linh_thach, 10000 - expected_burn, "exact build/raise cost deducted")
	assert_near(float(money.books().get("burned", {}).get("burn_craft", 0.0)), float(expected_burn), 1e-6,
		"build/raise stones routed via MoneyLedger burn_craft")
	assert_near(float(money.season_check().gap), 0.0, 1e-6, "build/raise Formula H |gap| == 0")

	# Upkeep also routes via MoneyLedger burn_craft (tho purity == 0 -> 4 * 3 = 12 LT)
	var up_lines: Array = MapWorks.upkeep(gd, db, c)
	assert_true(up_lines.is_empty(), "upkeep paid with no fade")
	expected_burn += 12
	assert_eq(c.linh_thach, 10000 - expected_burn, "exact upkeep 12 LT deducted")
	assert_near(float(money.books().get("burned", {}).get("burn_craft", 0.0)), float(expected_burn), 1e-6,
		"upkeep stones routed via MoneyLedger burn_craft")
	assert_near(float(money.season_check().gap), 0.0, 1e-6, "upkeep Formula H |gap| == 0")

	# 2. CaveAbode.lines() prints beast_pen stat summary (not "nothing")
	var abode_text: String = "\n".join(PackedStringArray(CaveAbode.lines(gd, home.qi, c)))
	assert_true(abode_text.contains("beast_pen"), "lines include beast_pen id")
	assert_true(abode_text.contains("+36% beast growth"), "lines include L3 beast growth (+36%)")
	assert_true(abode_text.contains("+24% insect breeding"), "lines include L3 insect breeding (+24%)")
	assert_true(abode_text.contains("+12 taming"), "lines include L3 taming/adv/evolve (+12)")
	assert_true(abode_text.contains("+9% feed-discount"), "lines include L3 feed-discount share (+9%)")
	assert_true(abode_text.contains("+1 colony slot"), "lines include +1 colony slot")
	assert_true(abode_text.contains("dormancy"), "lines include dormancy protection")
	assert_false(abode_text.contains("level 3: nothing"), "beast_pen never prints 'nothing' while active")

	# 3. Split reads: at home, away from home (even with Cap #14), dormant, left, empty home_rec
	assert_eq(BeastKeeper.pen_eff_here(gd, db, c), 3, "at home active L3 -> pen_eff_here == 3")
	assert_true(BeastKeeper.has_active_pen(gd, db, c), "at home active L3 -> has_active_pen == true")
	assert_eq(BeastKeeper.colony_slots_pen_bonus(gd, db, c), 1, "at home -> +1 colony slot")
	assert_true(BeastKeeper.dormancy_decay_protected(gd, db, c), "at home -> dormancy protected")

	# Away from home (with Capability #14 Portable Cave Abode!)
	c.location_id = "pl_away"
	c.capabilities = [14]
	assert_eq(BeastKeeper.pen_eff_here(gd, db, c), 0, "away from home (even with Cap #14) -> pen_eff_here == 0")
	assert_true(BeastKeeper.has_active_pen(gd, db, c), "away from home -> has_active_pen stays true")
	assert_eq(BeastKeeper.colony_slots_pen_bonus(gd, db, c), 1, "away from home -> keeps +1 colony slot")
	assert_true(BeastKeeper.dormancy_decay_protected(gd, db, c), "away from home -> keeps 0 dormancy decay past 8 seasons")

	# Dormant pen -> (0, false)
	c.location_id = "pl_home"
	home.qi.abode["dormant"] = [BeastKeeper.PEN_KEY]
	assert_eq(BeastKeeper.pen_eff_here(gd, db, c), 0, "dormant pen -> pen_eff_here == 0")
	assert_false(BeastKeeper.has_active_pen(gd, db, c), "dormant pen -> has_active_pen == false")
	assert_eq(BeastKeeper.colony_slots_pen_bonus(gd, db, c), 0, "dormant pen -> 0 colony slot bonus")
	assert_false(BeastKeeper.dormancy_decay_protected(gd, db, c), "dormant pen -> dormancy decay resumes")
	home.qi.abode["dormant"] = []

	# Left pen -> (0, false)
	home.qi.layer1[c.id]["beast_pen"]["left"] = true
	assert_eq(BeastKeeper.pen_eff_here(gd, db, c), 0, "left pen -> pen_eff_here == 0")
	assert_false(BeastKeeper.has_active_pen(gd, db, c), "left pen -> has_active_pen == false")
	home.qi.layer1[c.id]["beast_pen"].erase("left")

	# Empty home_rec -> BeastKeeper returns (0, false) while CaveAbode.eff_level() retains legacy fallback!
	home.qi.abode["state"] = "left"
	assert_true(CaveAbode.home_rec(home.qi, c.id).is_empty(), "home_rec is empty when abode state == left")
	assert_eq(BeastKeeper.pen_eff_here(gd, db, c), 0, "empty home_rec -> pen_eff_here == 0")
	assert_false(BeastKeeper.has_active_pen(gd, db, c), "empty home_rec -> has_active_pen == false")
	assert_eq(CaveAbode.eff_level(gd, home.qi, c.id, BeastKeeper.PEN_KEY, 3, 0), 3,
		"CaveAbode.eff_level() retains legacy empty-record fallback (returns 3)")

	# 4. Edge case: Off-continent MapWorks.build() deducts c.linh_thach directly without error
	var off_db := WorldDB.new()
	var c_off := TestFixtures.character({"moc": 50})
	c_off.id = "p_off"
	c_off.home_id = "pl_off"
	c_off.location_id = "pl_off"
	c_off.linh_thach = 1000
	var off_place := {
		"id": "pl_off",
		"name": "Off-Continent Abode",
		"kind": "abode",
		"owner_id": c_off.id,
		"qi": {
			"shares": {"moc": 40.0},
			"land_density": 1.0,
			"layer1": {c_off.id: {}},
			"abode": {"owner": c_off.id, "grade": 1, "unpaid": 0, "pending": 0, "state": "open", "order": [], "dormant": []},
		},
	}
	off_db.put("places", off_place)
	var m_off: Dictionary = items.material("yeu_dan", 1)
	m_off["owner_id"] = c_off.id
	off_db.add("items", m_off)
	var r_off: Dictionary = MapWorks.build(gd, off_db, c_off, off_place, "beast_pen")
	assert_true(bool(r_off.ok), "off-continent beast_pen build succeeds: %s" % str(r_off.lines))
	assert_eq(c_off.linh_thach, 1000 - 250, "off-continent build deducts 250 LT directly")


func test_ac4_s6_and_provinces_season_budget_guard() -> void:
	var gd := game_data()
	var db := _fresh_world()
	assert_eq(db.count(Provinces.TABLE), 705, "full Continent-11 fixture has 705 provinces")
	assert_true(db.count("places") >= 1400, "full Continent-11 fixture has 1,400+ places (%d)" % db.count("places"))

	# Warm up 1 season so per-WorldDB caches initialize
	MapProduction.season(gd, db, false, true, null, true)
	Provinces.season(gd, db, 1, 1, true)

	var ticks: int = 10
	var prov_total_usec: int = 0
	var s6_total_usec: int = 0
	var money := MoneyLedger.new(db)
	money.open_season()
	for i in ticks:
		var t_s6_0: int = Time.get_ticks_usec()
		MapProduction.season(gd, db, false, true, null, true)
		var t_p0: int = Time.get_ticks_usec()
		Provinces.season(gd, db, (i + 1) % 4, 2 + i / 4, true)
		var t_p1: int = Time.get_ticks_usec()
		CaveAbode.npc_season(gd, db, money, "7", 10 + i)
		var t_s6_1: int = Time.get_ticks_usec()
		prov_total_usec += t_p1 - t_p0
		s6_total_usec += t_s6_1 - t_s6_0

	var prov_mean_ms: float = float(prov_total_usec) / float(ticks) / 1000.0
	var s6_mean_ms: float = float(s6_total_usec) / float(ticks) / 1000.0
	print("Story 002 AC-4 benchmark: Provinces.season() mean = %.3f ms, S6 (MapProduction+Provinces+CaveAbode) mean = %.3f ms" % [prov_mean_ms, s6_mean_ms])
	assert_true(prov_mean_ms <= 5.0, "Provinces.season() mean %.3f ms <= 5.0 ms budget" % prov_mean_ms)
	assert_true(s6_mean_ms <= 20.0, "S6 mean %.3f ms <= 20.0 ms budget" % s6_mean_ms)

	# Edge case: verify zero linear all("people") scans exist in map_production.gd or provinces.gd
	for path in ["res://src/gameplay/world/map_production.gd", "res://src/gameplay/world/provinces.gd"]:
		var txt: String = FileAccess.get_file_as_string(path)
		assert_false(txt.contains("all(\"people\")"), "%s must not contain linear all(\"people\") scan" % path)
