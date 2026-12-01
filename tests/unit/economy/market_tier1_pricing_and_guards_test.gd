extends DaoTestSuite
## Unit & integration tests for M1 Market Economy Story 003 (m1-mk-003):
## Tier-1 F1 pricing, 100,000-case anti-arbitrage property test, #30 haggle clamp, raw/khoang immunity,
## live sect standing, crafted slippage + missing "artifact1" guard, buy_bulk / sell_bulk, AC-TG-26 shortfall cap,
## 3-branch Phù Bảo collector resale, uniform outbound/Natal guards, Embargo/Closed + member control,
## cargo cap, raw pre-draw cap, forbidden sect manual, MoneyLedger.transfer target guard, _guard_mutating,
## and post-merge _codex_note_item.
## Spec: design/gdd/market.md (Rules 3, 6-8, Formulas F1-F2, F4, AC-MK-03, AC-MK-04, AC-MK-07a/b, AC-MK-08a/b/c, AC-MK-09a/b, AC-MK-10b).

const ALL_7_KINDS: Array[String] = [
	"village",
	"town",
	"sect_hall",
	"minor_seat",
	"market",
	"city",
	"great_seat",
]


func _make_small_gd() -> GameData:
	var reg := DataRegistry.new()
	reg.load_dir("res://assets/data")
	var wg: Dictionary = reg.get_file("world_generation").duplicate(true)
	wg["people"]["world_cultivators"] = 20
	wg["people"]["world_cultivators_min"] = 0
	reg.set_file("world_generation", wg)
	var cr: Dictionary = reg.get_file("combat_rankings").duplicate(true)
	cr["enabled"] = false
	reg.set_file("combat_rankings", cr)
	var gd := GameData.new()
	gd.setup(reg)
	gd.freeze()
	return gd


## Builds a minimal, deterministic single-market continent fixture with exact controlled parameters
## (p_loc = 1.0, sf = 1.0, city place, known pool balance & crafted/raw demands).
func _city_fixture(pool_balance: float = 100000.0, openness: int = 2) -> Dictionary:
	var gd := game_data()
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	db.put("sects", {
		"id": "s_great",
		"name": "Thiên Thương Tông",
		"kind": "great",
		"status": "active",
		"treasury": 50000.0,
		"dials": {"openness": openness},
	})
	db.put("regions", {
		"id": "r1",
		"name": "Thương Châu",
		"holder": "s_great",
		"places": ["pl_city"],
		"price_index": {
			"ore1": 1.0,
			"herb1": 1.0,
			"pill2": 1.0,
			"talisman4": 1.0,
			"artifact2": 1.0,
		},
	})
	db.put("places", {
		"id": "pl_city",
		"name": "Thương Thành",
		"kind": "city",
		"market": true,
		"region_id": "r1",
		"holder": "s_great",
		"tile": [10, 10],
	})
	db.put(WorldEconomy.TABLE, {
		"id": "mk:s_great",
		"sect_id": "s_great",
		"hub_place_id": "pl_city",
		"primary_market_place_id": "pl_city",
		"hub_tile": [10, 10],
		"season": 1,
		"classes": {
			"ore1": {"kind": "ore", "p": 1.0, "pool": {"tinh_thiet": 3000.0}},
			"herb1": {"kind": "herb", "p": 1.0, "pool": {"ngung_khi_thao": 2000.0}},
		},
		"crafted": {
			"pill2": {"kind": "pill", "tier": 2, "p": 1.0, "d": 600.0, "d_min": 150.0, "s": 600.0},
			"talisman4": {"kind": "talisman", "tier": 4, "p": 1.0, "d": 2000.0, "d_min": 500.0, "s": 2000.0},
			"artifact5": {"kind": "artifact", "tier": 5, "p": 1.0, "d": 1e9, "d_min": 5000.0, "s": 1e9},
		},
		"regions": {
			"r1": {
				"d": 0.0,
				"p_loc": {"ore1": 1.0, "herb1": 1.0, "pill2": 1.0, "talisman4": 1.0, "artifact2": 1.0},
				"d_r": {"ore1": 200.0, "herb1": 500.0},
			},
		},
		"player": {},
	})
	db.put(MoneyLedger.TABLE, {"id": "pool:s_great", "balance": pool_balance})
	var c := TestFixtures.character({"kim": 50}, 50, 1, 0)
	c.id = "p_pl"
	c.location_id = "pl_city"
	c.linh_thach = 50000
	db.put("people", c.to_dict())
	var mkt := Market.new(gd, db, items)
	var sh := StatSheet.new()
	return {"gd": gd, "db": db, "items": items, "c": c, "mkt": mkt, "sheet": sh}


func _give(db: WorldDB, owner_id: String, item: Dictionary) -> String:
	item["owner_id"] = owner_id
	return db.add("items", item)


# --- AC-1: F1 100,000-Case Anti-Arbitrage Property Test, #30 Haggle Clamp, Raw/Khoang Immunity, Live st ---

func test_ac1_f1_100k_anti_arbitrage_property_and_10k_haggle_clamp() -> void:
	var gd := game_data()
	var cfg: Dictionary = gd.file(WorldEconomy.FILE)
	var kinds_all: Array[String] = ["village", "town", "sect_hall", "minor_seat", "market", "city", "great_seat", ""]
	var r := rng(20261201)

	var floor_breaches: int = 0
	var ceil_breaches: int = 0
	var arb_breaches: int = 0
	var strict_breaches: int = 0
	var b_pct_raises_sell: int = 0

	# 100,000 independent buy/sell states across all 7 settlement kinds + off-continent
	for _i in 100000:
		var v: float = float(r.randi_range(1, 50000))
		var p_loc: float = r.randf_range(0.5, 4.0)
		var sf: float = r.randf_range(0.5, 1.5)
		var k_buy: String = kinds_all[r.randi() % kinds_all.size()]
		var k_sell: String = kinds_all[r.randi() % kinds_all.size()]
		var mi_buy: float = r.randf_range(0.0, 300.0)
		var mi_sell: float = r.randf_range(0.0, 300.0)
		var st_buy: float = 0.0 if k_buy == "" else r.randf_range(-100.0, 100.0)
		var st_sell: float = 0.0 if k_sell == "" else r.randf_range(-100.0, 100.0)
		var b_pct: float = r.randf_range(-1000.0, 500.0)
		var s_pct: float = r.randf_range(-500.0, 1000.0)

		var f_buy: float = EconomyRules.buy_mod_factor(cfg, mi_buy, st_buy, b_pct)
		var f_sell: float = EconomyRules.sell_mod_factor(cfg, mi_sell, st_sell, s_pct)
		if f_buy < 0.56 - 1e-9:
			floor_breaches += 1
		if f_sell > 1.32 + 1e-9:
			ceil_breaches += 1

		var p_buy: int = EconomyRules.buy_price(cfg, v, p_loc, false, k_buy, mi_buy, st_buy, sf, b_pct)
		var p_sell: int = EconomyRules.sell_price(cfg, v, p_loc, false, k_sell, mi_sell, st_sell, sf, 0.0, 1.0, s_pct)
		if p_sell > p_buy:
			arb_breaches += 1
		if p_buy >= 2 and p_sell >= p_buy:
			strict_breaches += 1

	assert_eq(floor_breaches, 0, "0 / 100,000 breaches of f_buy_mod >= 0.56")
	assert_eq(ceil_breaches, 0, "0 / 100,000 breaches of f_sell_mod <= 1.32")
	assert_eq(arb_breaches, 0, "0 / 100,000 breaches of P_sell <= P_buy")
	assert_eq(strict_breaches, 0, "0 / 100,000 breaches of P_sell < P_buy when P_buy >= 2")

	# Edge case: raising b_pct > 0 (self-debuff +500) never raises P_sell
	for v_i in [1, 5, 10, 100, 1000, 50000]:
		var s_base: int = EconomyRules.sell_price(cfg, float(v_i), 1.0, false, "city", 100.0, 50.0, 1.0, 0.0, 1.0, 0.0)
		var b_debuff: int = EconomyRules.buy_price(cfg, float(v_i), 1.0, false, "city", 100.0, 50.0, 1.0, 500.0)
		assert_true(b_debuff > s_base or v_i == 1, "b_pct=+500 raises buy price without raising sell price")
		var s_after: int = EconomyRules.sell_price(cfg, float(v_i), 1.0, false, "city", 100.0, 50.0, 1.0, 0.0, 1.0, 0.0)
		if s_after > s_base:
			b_pct_raises_sell += 1
	assert_eq(b_pct_raises_sell, 0, "b_pct=+500 never raises P_sell")

	# Edge case: V = 1..10 single-rounding drift == 0 against buy_price_raw / sell_price_raw
	for v_small in range(1, 11):
		var raw_b: float = EconomyRules.buy_price_raw(cfg, float(v_small), 1.13, false, "town", 85.0, 40.0, 1.05, -25.0)
		var raw_s: float = EconomyRules.sell_price_raw(cfg, float(v_small), 1.13, false, "town", 85.0, 40.0, 1.05, 0.0, 1.0, 30.0)
		assert_eq(EconomyRules.buy_price(cfg, float(v_small), 1.13, false, "town", 85.0, 40.0, 1.05, -25.0),
			maxi(1, ceili(raw_b - 1e-6)), "V=%d single-round buy exact" % v_small)
		assert_eq(EconomyRules.sell_price(cfg, float(v_small), 1.13, false, "town", 85.0, 40.0, 1.05, 0.0, 1.0, 30.0),
			maxi(1, floori(raw_s + 1e-6)), "V=%d single-round sell exact" % v_small)

	# 10,000-case #30 haggle_prices clamp strictly inside [0.84x, 0.792x]
	var haggle_breaches: int = 0
	for _j in 10000:
		var v: float = float(r.randi_range(1, 50000))
		var p_loc: float = r.randf_range(0.5, 4.0)
		var sf: float = r.randf_range(0.5, 1.5)
		var pk: String = kinds_all[r.randi() % kinds_all.size()]
		var mi: float = r.randf_range(0.0, 300.0)
		var st: float = 0.0 if pk == "" else r.randf_range(-100.0, 100.0)
		var b_pct: float = r.randf_range(-1000.0, 500.0)
		var s_pct: float = r.randf_range(-500.0, 1000.0)
		var base_b: int = EconomyRules.buy_price(cfg, v, p_loc, false, pk, mi, st, sf, b_pct)
		var base_s: int = EconomyRules.sell_price(cfg, v, p_loc, false, pk, mi, st, sf, 0.0, 1.0, s_pct)
		var b_floor: int = EconomyRules.buy_price_floor_universal(cfg, v, p_loc, pk, sf)
		var s_ceil: int = EconomyRules.sell_price_ceil_universal(cfg, v, p_loc, pk, sf, 0.0, 1.0)
		var hp: Dictionary = InteractionRules.haggle_prices(gd, base_b, base_s, true, b_floor, s_ceil, false)
		var hb: int = int(hp.buy)
		var hs: int = int(hp.sell)
		if hb < b_floor or hs > s_ceil or hs >= hb:
			haggle_breaches += 1
	assert_eq(haggle_breaches, 0, "0 / 10,000 #30 haggle bound breaches across [0.84x, 0.792x]")

	# Verify exact GDD F1 worked example (V=1000, mi_luc=100, st=50, b_pct=-30, s_pct=+35 -> buy 918, sell 792)
	assert_eq(EconomyRules.buy_price(cfg, 1000.0, 1.0, false, "city", 100.0, 50.0, 1.0, -30.0), 918, "GDD F1 worked example buy=918")
	assert_eq(EconomyRules.sell_price(cfg, 1000.0, 1.0, false, "city", 100.0, 50.0, 1.0, 0.0, 1.0, 35.0), 792, "GDD F1 worked example sell=792")


func test_ac1_raw_khoang_immunity_off_continent_charm_clamp_breakdown_and_live_st() -> void:
	var f := _city_fixture(100000.0, 2)
	var gd: GameData = f.gd
	var db: WorldDB = f.db
	var items: ItemFactory = f.items
	var c: Character = f.c
	var mkt: Market = f.mkt

	# 1. Raw goods immune to charm, standing, and F1 buy_price_pct / sell_price_pct
	var raw_mat: Dictionary = items.material("tinh_thiet", 1)
	var sh_lo := StatSheet.new()
	var sh_hi := StatSheet.new()
	sh_hi.add_mod("test", "mi_luc", 50.0, StatSheet.KIND_ITEM)
	sh_hi.add_mod("test", "buy_price_pct", -500.0, StatSheet.KIND_ITEM)
	sh_hi.add_mod("test", "sell_price_pct", 500.0, StatSheet.KIND_ITEM)
	var sm := SectMembers.new(gd, db)
	sm.record("s_great", c.id)["standing"] = -50.0
	var raw_b_lo: int = mkt.buy_price(c, sh_lo, raw_mat, "pl_city")
	var raw_s_lo: int = mkt.sell_price(c, sh_lo, raw_mat, "pl_city")
	sm.record("s_great", c.id)["standing"] = 80.0
	var raw_b_hi: int = mkt.buy_price(c, sh_hi, raw_mat, "pl_city")
	var raw_s_hi: int = mkt.sell_price(c, sh_hi, raw_mat, "pl_city")
	assert_eq(raw_b_lo, raw_b_hi, "on-continent raw buy ignores charm, standing, and buy_price_pct")
	assert_eq(raw_s_lo, raw_s_hi, "on-continent raw sell ignores charm, standing, and sell_price_pct")

	# 2. linh_thach_khoang fixed 9 buy / 7 sell EVERYWHERE (on-continent, off-continent, extreme mods, haggle)
	var khoang: Dictionary = items.material("linh_thach_khoang", 1)
	assert_eq(mkt.buy_price(c, sh_hi, khoang, "pl_city"), 9, "khoang on-continent buy == 9")
	assert_eq(mkt.sell_price(c, sh_hi, khoang, "pl_city"), 7, "khoang on-continent sell == 7")
	var kh_hag: Dictionary = mkt.npc_trade_prices(c, sh_hi, khoang, "pl_city", true)
	assert_true(bool(kh_hag.exempt), "khoang exempt from #30 haggle")
	assert_eq(int(kh_hag.buy), 9, "khoang haggled buy stays 9")
	assert_eq(int(kh_hag.sell), 7, "khoang haggled sell stays 7")
	var raw_hag: Dictionary = mkt.npc_trade_prices(c, sh_hi, raw_mat, "pl_city", true)
	assert_true(bool(raw_hag.exempt), "on-continent raw good exempt from #30 haggle")
	assert_eq(int(raw_hag.buy), raw_b_hi, "on-continent raw haggled buy unchanged")
	assert_eq(int(raw_hag.sell), raw_s_hi, "on-continent raw haggled sell unchanged")

	# Off-continent: khoang 9/7 + mi_luc=300 clamps ch = +0.20 + Breakdown prints saturation label
	var off_db := WorldDB.new()
	off_db.put("places", {"id": "off_p", "name": "Off", "market": true})
	var off_mkt := Market.new(gd, off_db, items)
	var c_hi := TestFixtures.character({"kim": 50}, 100, 1, 0)
	c_hi.id = "p_off_hi"
	c_hi.thien_phu["mi_luc"] = 300
	var sh_300 := StatSheet.new()
	sh_300.add_mod("test", "sell_price_pct", 100.0, StatSheet.KIND_ITEM)
	var c_100 := TestFixtures.character({"kim": 50}, 100, 1, 0)
	c_100.id = "p_off_100"
	assert_eq(off_mkt.buy_price(c_hi, sh_300, khoang, "off_p"), 9, "khoang off-continent buy == 9")
	assert_eq(off_mkt.sell_price(c_hi, sh_300, khoang, "off_p"), 7, "khoang off-continent sell == 7")
	var test_art := {"kind": "artifact", "name": "Test Sword", "base": "phi_kiem", "tier": 1, "grade": 1, "value": 1000, "qty": 1}
	assert_eq(off_mkt.buy_price(c_hi, sh_300, test_art, "off_p"), off_mkt.buy_price(c_100, sh_300, test_art, "off_p"),
		"off-continent mi_luc=300 clamps ch to +0.20 (matches mi_luc=100)")
	assert_eq(off_mkt.sell_price(c_hi, sh_300, test_art, "off_p"), 792,
		"off-continent saturated sell caps at 0.792x (792 for V=1000)")
	var bd_sat: Breakdown = off_mkt.sell_price_breakdown(c_hi, sh_300, test_art, "off_p")
	assert_eq(int(bd_sat.total), 792, "Breakdown total matches sell_price exactly")
	var has_cap_label: bool = false
	for st_row in bd_sat.steps:
		if str(st_row.get("label", "")) == "Capped at 0.792× max retail ratio":
			has_cap_label = true
			break
	assert_true(has_cap_label, "Breakdown prints 'Capped at 0.792× max retail ratio' when f_sell_ceil binds")

	# 3. Live st = -50 vs st = +50 at Open public market: st = -50 SUCCEEDS with higher buy & lower sell
	var fin_item := {"kind": "diagram_manual", "diagram_id": "test_d", "name": "Trận Đồ", "grade": 1, "value": 1000, "qty": 1}
	var sh_base := StatSheet.new()
	sm.record("s_great", c.id)["standing"] = -50.0
	var b_neg: int = mkt.buy_price(c, sh_base, fin_item, "pl_city")
	var s_neg: int = mkt.sell_price(c, sh_base, fin_item, "pl_city")
	var shelf_id: String = _give(db, Market.owner_of("pl_city"), fin_item.duplicate(true))
	var r_buy_neg: Dictionary = mkt.buy(c, sh_base, "pl_city", shelf_id)
	assert_true(bool(r_buy_neg.ok), "st = -50 public market buy SUCCEEDS (not refused like sect stock)")
	var own_id: String = str(r_buy_neg.item_id)
	var r_sell_neg: Dictionary = mkt.sell(c, sh_base, "pl_city", own_id)
	assert_true(bool(r_sell_neg.ok), "st = -50 public market sell SUCCEEDS")

	sm.record("s_great", c.id)["standing"] = 50.0
	var b_pos: int = mkt.buy_price(c, sh_base, fin_item, "pl_city")
	var s_pos: int = mkt.sell_price(c, sh_base, fin_item, "pl_city")
	assert_true(b_neg > b_pos, "st=-50 buy (%d) > st=+50 buy (%d)" % [b_neg, b_pos])
	assert_true(s_neg < s_pos, "st=-50 sell (%d) < st=+50 sell (%d)" % [s_neg, s_pos])


# --- AC-2: buy_bulk, Iterative sell_bulk, Crafted Slippage, "artifact1" Guard, AC-TG-26 Cap, & MoneyLedger ---

func test_ac2_buy_bulk_sell_bulk_crafted_slippage_artifact1_guard_and_shortfall_cap() -> void:
	var f := _city_fixture(100000.0, 2)
	var gd: GameData = f.gd
	var db: WorldDB = f.db
	var items: ItemFactory = f.items
	var c: Character = f.c
	var mkt: Market = f.mkt
	var sh: StatSheet = f.sheet
	var money := MoneyLedger.new(db, c)

	# 1. Invalid to in MoneyLedger.transfer leaves from unchanged and gap == 0
	money.open_season()
	var pool_before_inv: float = money.balance("pool:s_great")
	var pl_before_inv: int = c.linh_thach
	assert_eq(money.transfer("pool:s_great", "npc:does_not_exist", 500.0, "bad"), 0.0, "invalid npc to returns 0")
	assert_eq(money.transfer("player", "sect:missing_sect", 500.0, "bad"), 0.0, "invalid sect to returns 0")
	assert_eq(money.transfer("player", "pool:", 500.0, "bad"), 0.0, "empty-id pool: returns 0")
	assert_eq(money.transfer("player", "bogus", 500.0, "bad"), 0.0, "unknown holder returns 0")
	assert_near(money.balance("pool:s_great"), pool_before_inv, 1e-6, "pool unchanged after invalid to")
	assert_eq(c.linh_thach, pl_before_inv, "player purse unchanged after invalid to")
	assert_near(money.season_check().gap, 0.0, 1e-6, "gap == 0 after invalid transfer targets")

	# 2. buy_bulk(5) tinh_thiet (weight 5 ea -> give rarity-1 pouch for 150 wt cap):
	#    1 MoneyLedger transfer, gap == 0, turnover_player, bought_g, origin_market, 8-key merge
	_give(db, c.id, items.storage(1))
	var shelf_tt: String = _give(db, Market.owner_of("pl_city"), items.material("tinh_thiet", 10))
	var existing_tt: Dictionary = items.material("tinh_thiet", 2)
	existing_tt["origin_market"] = "mk:s_great"
	var existing_id: String = _give(db, c.id, existing_tt)
	var unit_p: int = mkt.buy_price(c, sh, db.get_record("items", shelf_tt), "pl_city")
	var purse_pre: int = c.linh_thach
	var r_bb: Dictionary = mkt.buy_bulk(c, sh, "pl_city", shelf_tt, 5)
	assert_true(bool(r_bb.ok), "buy_bulk(5) succeeded: %s" % str(r_bb.get("message", "")))
	assert_eq(c.linh_thach, purse_pre - 5 * unit_p, "settled 5 x P_buy")
	assert_near(money.season_check().gap, 0.0, 1e-6, "buy_bulk gap == 0")
	var mk_rec: Dictionary = db.get_record(WorldEconomy.TABLE, "mk:s_great")
	assert_near(float(mk_rec.get("turnover_player", 0.0)), float(5 * unit_p), 1e-6, "turnover_player updated")
	assert_near(float(mk_rec.player.bought_g.ore1.tinh_thiet), 75.0, 1e-6, "m.player.bought_g updated by 5 x 15")
	assert_eq(str(r_bb.item_id), existing_id, "8-key add_or_merge merged into existing stack")
	assert_eq(int(db.get_record("items", existing_id).qty), 7, "merged stack qty == 2 + 5")
	assert_eq(str(db.get_record("items", existing_id).origin_market), "mk:s_great", "origin_market stamped")
	assert_eq(int(db.get_record("items", shelf_tt).qty), 5, "shelf stack reduced by 5")

	# Edge cases: k < 1 or k > stack.qty refused cleanly
	assert_false(bool(mkt.buy_bulk(c, sh, "pl_city", shelf_tt, 0).ok), "buy_bulk(0) refused")
	assert_false(bool(mkt.buy_bulk(c, sh, "pl_city", shelf_tt, 6).ok), "buy_bulk(avail+1) refused")

	# 3. sell_bulk(5) tinh_thiet (V=15, Dp=200, eps=0.4, q_sold=0) -> exact 60 LT matching 5 single sells
	var sell_tt_id: String = _give(db, c.id, items.material("tinh_thiet", 5))
	var r_sb_tt: Dictionary = mkt.sell_bulk(c, sh, "pl_city", sell_tt_id, 5)
	assert_true(bool(r_sb_tt.ok), "sell_bulk(5) tinh_thiet succeeded")
	assert_eq(int(r_sb_tt.paid), 60, "sell_bulk(5) tinh_thiet pays exact 60 LT (13+12+12+12+11)")
	assert_near(money.season_check().gap, 0.0, 1e-6, "sell_bulk gap == 0")

	# Compare against 5 sequential single sells from q_sold = 0 on fresh fixture
	var f_seq := _city_fixture(100000.0, 2)
	var seq_tt_id: String = _give(f_seq.db, f_seq.c.id, f_seq.items.material("tinh_thiet", 5))
	var seq_sum: int = 0
	for _s in 5:
		var r1: Dictionary = f_seq.mkt.sell(f_seq.c, f_seq.sheet, "pl_city", seq_tt_id)
		assert_true(bool(r1.ok), "sequential single sell ok")
		seq_sum += int(r1.paid)
	assert_eq(seq_sum, 60, "5 sequential single sells equal sell_bulk(5) == 60 LT identically")

	# 4. sell_bulk(3) hoang_long_dan (V=90, Dp_crafted=600, eps=0.7, q_sold=0) -> exact 133 LT (48+44+41)
	var f_pill := _city_fixture(100000.0, 2)
	var pill_id: String = _give(f_pill.db, f_pill.c.id, f_pill.items.pill("hoang_long_dan", 0, 3))
	assert_eq(f_pill.items.value_of(f_pill.db.get_record("items", pill_id)), 90, "hoang_long_dan q0 V == 90")
	var r_sb_pill: Dictionary = f_pill.mkt.sell_bulk(f_pill.c, f_pill.sheet, "pl_city", pill_id, 3)
	assert_true(bool(r_sb_pill.ok), "sell_bulk(3) hoang_long_dan succeeded")
	assert_eq(int(r_sb_pill.paid), 133, "sell_bulk(3) hoang_long_dan pays exact 133 LT (48+44+41)")
	assert_false(bool(f_pill.mkt.sell_bulk(f_pill.c, f_pill.sheet, "pl_city", pill_id, 0).ok), "sell_bulk(0) refused")
	var pill_id2: String = _give(f_pill.db, f_pill.c.id, f_pill.items.pill("hoang_long_dan", 0, 2))
	assert_false(bool(f_pill.mkt.sell_bulk(f_pill.c, f_pill.sheet, "pl_city", pill_id2, 3).ok), "sell_bulk(qty+1) refused")

	# 5. Missing crafted-class guard ("artifact1" absent from m.crafted -> slip = 1.0, zero crash/wipeout)
	var t0_art := {"kind": "artifact", "name": "Phàm Kiếm", "base": "phi_kiem", "tier": 0, "grade": 0, "value": 15, "qty": 1}
	assert_eq(CraftEconomy.class_of_item(gd, t0_art, 15.0), "artifact1", "T0 artifact maps to artifact1")
	assert_false(f_pill.db.get_record(WorldEconomy.TABLE, "mk:s_great").crafted.has("artifact1"), "artifact1 absent from m.crafted")
	var t0_id: String = _give(f_pill.db, f_pill.c.id, t0_art)
	var expected_t0: int = EconomyRules.sell_price(gd.file(WorldEconomy.FILE), 15.0, 1.0, false, "city", 50.0, 0.0, 1.0, 0.0, 1.0, 0.0)
	assert_eq(f_pill.mkt.sell_price(f_pill.c, f_pill.sheet, f_pill.db.get_record("items", t0_id), "pl_city"), expected_t0,
		"artifact1 missing from m.crafted uses slip = 1.0 cleanly")
	var r_t0: Dictionary = f_pill.mkt.sell(f_pill.c, f_pill.sheet, "pl_city", t0_id)
	assert_true(bool(r_t0.ok), "selling artifact1 succeeds cleanly")
	assert_eq(int(r_t0.paid), expected_t0, "artifact1 paid at full slip = 1.0")

	# 6. Early exit when unit_price == 1 on huge q_sold matches exact sum
	var f_ee := _city_fixture(100000.0, 2)
	f_ee.db.get_record(WorldEconomy.TABLE, "mk:s_great")["player"] = {"sold_at": {"pl_city": {"ore1": 1e9}}}
	var ee_id: String = _give(f_ee.db, f_ee.c.id, f_ee.items.material("tinh_thiet", 25))
	var r_ee: Dictionary = f_ee.mkt.sell_bulk(f_ee.c, f_ee.sheet, "pl_city", ee_id, 25)
	assert_true(bool(r_ee.ok), "huge q_sold sell_bulk ok")
	assert_true(bool(r_ee.get("early_exited", false)), "unit_price == 1 triggered early exit")
	assert_eq(int(r_ee.paid), 25, "early exit sum equals 25 x 1 LT exactly")

	# 7. AC-TG-26 shortfall cap: qty == 1 ordinary crafted worth 5,000 LT (sell_price=5000 at V=8334) at pool = 3,000
	var f_cap := _city_fixture(3000.0, 2)
	var cap_money := MoneyLedger.new(f_cap.db, f_cap.c)
	cap_money.open_season()
	var art_5k := {"kind": "artifact", "name": "Huyền Kiếm", "base": "phi_kiem", "tier": 2, "grade": 1, "value": 8334, "qty": 1}
	var k_5k: String = CraftEconomy.class_of_item(gd, art_5k, 8334.0)
	assert_eq(k_5k, "artifact5", "V=8334 artifact maps to artifact5")
	var art_5k_id: String = _give(f_cap.db, f_cap.c.id, art_5k)
	var sp_5k: int = f_cap.mkt.sell_price(f_cap.c, f_cap.sheet, f_cap.db.get_record("items", art_5k_id), "pl_city")
	assert_eq(sp_5k, 5000, "crafted artifact offer_raw == 5,000 LT")
	# Unconfirmed returns needs_confirm with 0 mutation
	var r_unconf: Dictionary = f_cap.mkt.sell(f_cap.c, f_cap.sheet, "pl_city", art_5k_id)
	assert_false(bool(r_unconf.ok), "shortfall without Confirm in place refuses")
	assert_true(bool(r_unconf.get("needs_confirm", false)), "returns needs_confirm: true")
	assert_eq(int(r_unconf.capped_offer), 3000, "capped_offer == 3,000")
	assert_eq(int(r_unconf.shortfall), 2000, "shortfall == 2,000")
	assert_false(f_cap.db.get_record("items", art_5k_id).is_empty(), "item kept while unconfirmed")
	# Confirmed pays 3,000 leaving pool at 0, booking FULL V (8334) to P_eff and sold_at
	var purse_pre_cap: int = f_cap.c.linh_thach
	var r_conf: Dictionary = f_cap.mkt.sell(f_cap.c, f_cap.sheet, "pl_city", art_5k_id, {"confirm_shortfall": true})
	assert_true(bool(r_conf.ok), "confirmed shortfall sale succeeds")
	assert_eq(int(r_conf.paid), 3000, "paid capped 3,000 LT")
	assert_eq(f_cap.c.linh_thach, purse_pre_cap + 3000, "purse received 3,000 LT")
	assert_near(cap_money.balance("pool:s_great"), 0.0, 1e-6, "pool at 0 (never negative)")
	assert_near(cap_money.season_check().gap, 0.0, 1e-6, "Formula H gap == 0")
	var mk_cap: Dictionary = f_cap.db.get_record(WorldEconomy.TABLE, "mk:s_great")
	assert_near(float(mk_cap.player.sell[k_5k]), 8334.0, 1e-6, "P_eff booked FULL V (8,334)")
	assert_near(float(mk_cap.player.sold_at.pl_city[k_5k]), 8334.0, 1e-6, "sold_at booked FULL V (8,334)")

	# qty == 2 crafted bulk sale refuses atomically on pool shortfall (even with confirm_shortfall: true)
	var f_b2 := _city_fixture(50.0, 2)
	var p2_id: String = _give(f_b2.db, f_b2.c.id, f_b2.items.pill("hoang_long_dan", 0, 2))
	var r_b2: Dictionary = f_b2.mkt.sell_bulk(f_b2.c, f_b2.sheet, "pl_city", p2_id, 2, {"confirm_shortfall": true})
	assert_false(bool(r_b2.ok), "qty == 2 bulk sale refuses atomically on pool shortfall")
	assert_eq(str(r_b2.reason), "pool_insufficient", "reason == pool_insufficient")
	assert_eq(int(f_b2.db.get_record("items", p2_id).qty), 2, "stack untouched on atomic refusal")


func test_ac2_game_session_buy_bulk_codex_note_post_merge_id() -> void:
	var gd := _make_small_gd()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var codex := CodexStore.new()
	var sess := GameSession.new(gd, llm, TestFixtures.tree(), codex)
	sess.ratings_background = false
	sess.new_game(202612, {"mode": "roll", "name": "Mặc Thương", "gender": "male", "origin": "tan_tu"})
	sess.pending_event = {}
	sess.player.linh_thach = 50000

	var place_id: String = sess.player.location_id
	var mid: String = WorldEconomy.market_of_region(sess.db, sess.db.get_record("regions", str(sess.db.get_record("places", place_id).get("region_id", ""))))
	# 1. Existing stackable material + buy_bulk(1) merges and removes shelf item_id; GameSession.buy_bulk passes post-merge bought_id
	var own_m: Dictionary = sess.items.material("tinh_thiet", 2)
	if mid != "":
		own_m["origin_market"] = mid
	own_m["owner_id"] = sess.player.id
	var own_mid: String = sess.db.add("items", own_m)
	var shelf_m: Dictionary = sess.items.material("tinh_thiet", 1)
	shelf_m["owner_id"] = Market.owner_of(place_id)
	var shelf_mid: String = sess.db.add("items", shelf_m)
	var r_merge: Dictionary = sess.buy_bulk(shelf_mid, 1)
	assert_true(bool(r_merge.ok), "GameSession.buy_bulk succeeded: %s" % str(r_merge.get("lines", [])))
	assert_eq(str(r_merge.item_id), own_mid, "post-merge bought_id returned")
	assert_true(sess.db.get_record("items", shelf_mid).is_empty(), "old shelf_mid removed after merge")
	assert_eq(int(sess.db.get_record("items", own_mid).qty), 3, "merged into existing stack (2+1=3)")

	# 2. Buying a cong_phap notes it in Codex via post-merge bought_id
	var cp: Dictionary = sess.items.cong_phap(rng(99), 0, ["kim"])
	cp["owner_id"] = Market.owner_of(place_id)
	var cp_id: String = sess.db.add("items", cp)
	var tid: String = str(cp.get("tech_id", ""))
	var r_cp: Dictionary = sess.buy(cp_id)
	assert_true(bool(r_cp.ok), "GameSession.buy cong_phap ok")
	if tid != "":
		assert_true(codex.level_of(Codex.BOOK_TECHNIQUES, tid) >= CodexStore.LEVEL_SEEN,
			"Codex noted bought cong_phap via post-merge bought_id")
	sess.shutdown()


# --- AC-3: 3-Branch Phù Bảo Collector Resale & Uniform Outbound / Natal Guards ---

func test_ac3_phu_bao_3_branch_collector_resale() -> void:
	var gd := game_data()
	var items := ItemFactory.new(gd)

	# Build canonical 2/3-charge Phù Bảo with value_of == 4,200 (v_q0 = 6,300 -> 6300 * 2/3 = 4,200)
	var mk_pb := func(charges: int = 2) -> Dictionary:
		var pb: Dictionary = items.phu_bao(2, "art_test", "kim", 3, "maker_1")
		pb["v_q0"] = 6300
		pb["charges"] = charges
		pb["max_charges"] = 3
		pb["bound"] = false
		return pb

	assert_eq(items.value_of(mk_pb.call(2)), 4200, "2/3-charge Phù Bảo value_of == 4,200")

	# Branch 1: Off-continent -> pays exact 2,520
	var off_db := WorldDB.new()
	off_db.put("places", {"id": "off_mkt", "name": "Off Market", "market": true})
	var c1 := TestFixtures.character({"kim": 50})
	c1.id = "p_b1"
	c1.location_id = "off_mkt"
	c1.linh_thach = 100
	var off_mkt := Market.new(gd, off_db, items)
	var pb1_id: String = _give(off_db, c1.id, mk_pb.call(2))
	var r_b1: Dictionary = off_mkt.sell_phu_bao_collector(c1, "off_mkt", pb1_id)
	assert_true(bool(r_b1.ok), "Branch 1 off-continent succeeded")
	assert_eq(int(r_b1.branch), 1, "Branch 1")
	assert_eq(int(r_b1.paid), 2520, "Branch 1 pays exact 2,520")
	assert_eq(c1.linh_thach, 2620, "purse += 2,520")
	assert_true(off_db.get_record("items", pb1_id).is_empty(), "Phù Bảo removed after sale")

	# Branch 2: On-continent marketless (sect_id == "") -> refused, 0 LT, item kept
	var f2 := _city_fixture(5000.0, 2)
	f2.db.put("regions", {"id": "r_wild", "name": "Wild", "holder": "", "places": ["pl_wild"]})
	f2.db.put("places", {"id": "pl_wild", "name": "Wild Outpost", "kind": "village", "market": true, "region_id": "r_wild"})
	var pb2_id: String = _give(f2.db, f2.c.id, mk_pb.call(2))
	var purse_b2: int = f2.c.linh_thach
	var r_b2: Dictionary = f2.mkt.sell_phu_bao_collector(f2.c, "pl_wild", pb2_id)
	assert_false(bool(r_b2.ok), "Branch 2 on-continent marketless refused")
	assert_eq(int(r_b2.branch), 2, "Branch 2")
	assert_eq(int(r_b2.paid), 0, "Branch 2 pays 0")
	assert_eq(f2.c.linh_thach, purse_b2, "purse unchanged")
	assert_false(f2.db.get_record("items", pb2_id).is_empty(), "Phù Bảo kept on Branch 2 refusal")

	# Branch 3a: On-continent market, Dp_talisman4 = 2,000, q_sold = 0, pool = 2,000 -> caps at 2,000 with Confirm in place
	var f3 := _city_fixture(2000.0, 2)
	var m3: Dictionary = f3.db.get_record(WorldEconomy.TABLE, "mk:s_great")
	var money3 := MoneyLedger.new(f3.db, f3.c)
	money3.open_season()
	var pb3_id: String = _give(f3.db, f3.c.id, mk_pb.call(2))
	var q3: Dictionary = f3.mkt.phu_bao_collector_quote(f3.c, f3.db.get_record("items", pb3_id), "pl_city")
	assert_eq(int(q3.offer_raw), 2520, "Branch 3a preview offer_raw == 2,520")
	assert_eq(int(q3.capped_offer), 2000, "Branch 3a AC-TG-26 preview capped_offer == 2,000")
	assert_true(bool(q3.is_capped), "Branch 3a preview flagged is_capped")
	var r_b3_unconf: Dictionary = f3.mkt.sell_phu_bao_collector(f3.c, "pl_city", pb3_id)
	assert_false(bool(r_b3_unconf.ok), "Branch 3a requires Confirm in place")
	assert_true(bool(r_b3_unconf.get("needs_confirm", false)), "needs_confirm == true")
	var r_b3_conf: Dictionary = f3.mkt.sell_phu_bao_collector(f3.c, "pl_city", pb3_id, {"confirm_shortfall": true})
	assert_true(bool(r_b3_conf.ok), "Branch 3a confirmed succeeds")
	assert_eq(int(r_b3_conf.paid), 2000, "Branch 3a pays capped 2,000")
	assert_near(money3.season_check().gap, 0.0, 1e-6, "Branch 3a gap == 0")
	assert_eq(float(m3.get("player", {}).get("sold_at", {}).get("pl_city", {}).get("talisman4", 0.0)), 0.0,
		"Branch 3a causes 0 mutation to talisman4 q_sold")
	assert_eq(float(m3.get("player", {}).get("sell", {}).get("talisman4", 0.0)), 0.0,
		"Branch 3a causes 0 mutation to talisman4 sell_pl")
	assert_near(float(m3.crafted.talisman4.s), 2000.0, 1e-6, "Branch 3a causes 0 mutation to talisman4 S")

	# Branch 3b: q_sold = 1,000, pool = 5,000 -> slip_read_only(1000, 0, 2000) = 0.7529 -> pays exact 1,897
	var f3b := _city_fixture(5000.0, 2)
	var m3b: Dictionary = f3b.db.get_record(WorldEconomy.TABLE, "mk:s_great")
	m3b["player"] = {"sold_at": {"pl_city": {"talisman4": 1000.0}}}
	var pb3b_id: String = _give(f3b.db, f3b.c.id, mk_pb.call(2))
	var r_b3b: Dictionary = f3b.mkt.sell_phu_bao_collector(f3b.c, "pl_city", pb3b_id)
	assert_true(bool(r_b3b.ok), "Branch 3b uncapped succeeds without confirm")
	assert_eq(int(r_b3b.paid), 1897, "Branch 3b pays exact 1,897 LT")
	assert_near(float(m3b.player.sold_at.pl_city.talisman4), 1000.0, 1e-6, "Branch 3b leaves q_sold untouched at 1,000")
	assert_eq(float(m3b.player.get("sell", {}).get("talisman4", 0.0)), 0.0, "Branch 3b leaves sell_pl untouched")

	# Edge cases: missing "talisman4" falls back to slip_eff = 1.0; floor(pool) < 1 refuses; charges == 0 refused
	m3b.crafted.erase("talisman4")
	var pb_fb_id: String = _give(f3b.db, f3b.c.id, mk_pb.call(2))
	var r_fb: Dictionary = f3b.mkt.sell_phu_bao_collector(f3b.c, "pl_city", pb_fb_id)
	assert_true(bool(r_fb.ok), "missing talisman4 falls back cleanly")
	assert_near(float(r_fb.slip_eff), 1.0, 1e-9, "missing talisman4 fallback slip_eff == 1.0")
	assert_eq(int(r_fb.paid), 2520, "missing talisman4 pays full 2,520")

	var f_low := _city_fixture(0.9, 2)
	var pb_low_id: String = _give(f_low.db, f_low.c.id, mk_pb.call(2))
	var r_low: Dictionary = f_low.mkt.sell_phu_bao_collector(f_low.c, "pl_city", pb_low_id)
	assert_false(bool(r_low.ok), "floor(pool_balance) < 1 refuses cleanly")
	assert_eq(str(r_low.reason), "pool_empty", "reason == pool_empty")
	assert_false(f_low.db.get_record("items", pb_low_id).is_empty(), "Phù Bảo kept when pool < 1")

	var pb_spent_id: String = _give(f3b.db, f3b.c.id, mk_pb.call(0))
	assert_false(bool(f3b.mkt.sell_phu_bao_collector(f3b.c, "pl_city", pb_spent_id).ok), "charges == 0 Phù Bảo refused")
	assert_false(bool(f3b.mkt.sell(f3b.c, f3b.sheet, "pl_city", pb_spent_id).ok), "charges == 0 Phù Bảo refused in sell()")


func test_ac3_uniform_outbound_refusals_and_natal_clear() -> void:
	var f := _city_fixture(50000.0, 2)
	var db: WorldDB = f.db
	var items: ItemFactory = f.items
	var c: Character = f.c
	var mkt: Market = f.mkt
	var sh: StatSheet = f.sheet

	# Non-market place
	db.put("places", {"id": "pl_nomkt", "name": "Wild Peak", "kind": "peak", "market": false, "region_id": "r1"})
	var norm_id: String = _give(db, c.id, items.material("tinh_thiet", 2))
	assert_false(bool(mkt.sell(c, sh, "pl_nomkt", norm_id).ok), "sell refused at place.market == false")
	assert_false(bool(mkt.sell_bulk(c, sh, "pl_nomkt", norm_id, 2).ok), "sell_bulk refused at place.market == false")

	# All refused item states
	var b_art := {"kind": "artifact", "name": "Bound Sword", "base": "phi_kiem", "tier": 1, "grade": 1, "value": 100, "bound": true, "qty": 1}
	var bound_id: String = _give(db, c.id, b_art)
	var res_art := {"kind": "artifact", "name": "Reserved Sword", "base": "phi_kiem", "tier": 1, "grade": 1, "value": 100, "reserved": true, "qty": 1}
	var res_id: String = _give(db, c.id, res_art)
	var con_art := {"kind": "artifact", "name": "Consigned Sword", "base": "phi_kiem", "tier": 1, "grade": 1, "value": 100, "consigned": true, "qty": 1}
	var con_id: String = _give(db, c.id, con_art)
	var eq_art := {"kind": "artifact", "name": "Equipped Sword", "base": "phi_kiem", "tier": 1, "grade": 1, "value": 100, "qty": 1}
	var eq_id: String = _give(db, c.id, eq_art)
	c.equipped.append(eq_id)
	var pl_herb: Dictionary = items.herb("ngung_khi_thao", 5.0)
	pl_herb["plot"] = 0
	var herb_id: String = _give(db, c.id, pl_herb)
	var spent_pb: Dictionary = items.phu_bao(2, "art_x", "kim", 3, "m")
	spent_pb["charges"] = 0
	var spent_id: String = _give(db, c.id, spent_pb)
	var beast_id: String = db.add("people", {"name": "Linh Hạc", "is_beast": true, "alive": true, "owner_id": c.id})
	c.insect_colonies.append({"id": "col_1", "species_id": "thiet_khai", "count": 20})

	var purse_before: int = c.linh_thach
	for bad_id in [bound_id, res_id, con_id, eq_id, herb_id, spent_id, beast_id, "col_1"]:
		var r1: Dictionary = mkt.sell(c, sh, "pl_city", bad_id)
		assert_false(bool(r1.ok), "sell refused for %s" % bad_id)
		var r2: Dictionary = mkt.sell_bulk(c, sh, "pl_city", bad_id, 1)
		assert_false(bool(r2.ok), "sell_bulk refused for %s" % bad_id)
	assert_eq(c.linh_thach, purse_before, "0 stones paid across all refused outbound states")

	# Unbound Natal Treasure: unconfirmed refuses, confirmed clears natal_item_id/natal_seasons/natal_paused with 0 heart demon
	var nat_art := {"kind": "artifact", "name": "Natal Blade", "base": "phi_kiem", "tier": 1, "grade": 1, "value": 200, "bound": false, "qty": 1}
	var nat_id: String = _give(db, c.id, nat_art)
	c.natal_item_id = nat_id
	c.natal_seasons = 24
	c.natal_paused = true
	c.tam_ma = 5.0
	var r_nat_hold: Dictionary = mkt.sell(c, sh, "pl_city", nat_id, {"confirm_natal": false})
	assert_false(bool(r_nat_hold.ok), "confirm_natal: false holds sale")
	assert_true(bool(r_nat_hold.get("needs_confirm", false)), "returns needs_confirm for Natal")
	assert_eq(c.natal_item_id, nat_id, "Natal bond untouched before confirm")
	var r_nat_ok: Dictionary = mkt.sell(c, sh, "pl_city", nat_id, {"confirm_natal": true})
	assert_true(bool(r_nat_ok.ok), "confirmed Natal sale succeeds")
	assert_eq(c.natal_item_id, "", "natal_item_id cleared")
	assert_eq(c.natal_seasons, 0, "natal_seasons cleared to 0")
	assert_false(c.natal_paused, "natal_paused cleared to false")
	assert_near(c.tam_ma, 5.0, 1e-6, "0 heart-demon penalty on voluntary Natal sale")


# --- AC-4: Embargo/Closed + Member Control, Cargo Cap, Raw Pre-Draw Cap, Forbidden Manual, _guard_mutating, Perf ---

func test_ac4_embargo_closed_cargo_cap_raw_predraw_and_forbidden_manual() -> void:
	# 1. Embargoed (openness == 0) & Closed markets + controlling-sect member positive control
	var f := _city_fixture(50000.0, 0)   # openness == 0 (Embargoed)
	var gd: GameData = f.gd
	var db: WorldDB = f.db
	var items: ItemFactory = f.items
	var c: Character = f.c
	var mkt: Market = f.mkt
	var sh: StatSheet = f.sheet

	var shelf_item: String = _give(db, Market.owner_of("pl_city"), items.material("tinh_thiet", 3))
	var own_tagged: Dictionary = items.material("tinh_thiet", 2)
	own_tagged["origin_market"] = "mk:other_sect"
	var own_id: String = _give(db, c.id, own_tagged)
	var pb_item: Dictionary = items.phu_bao(2, "art_1", "kim", 3, "mk")
	pb_item["v_q0"] = 6300
	pb_item["charges"] = 2
	var pb_id: String = _give(db, c.id, pb_item)

	# Outsider refused under Embargoed, origin_market preserved
	var rb_emb: Dictionary = mkt.buy(c, sh, "pl_city", shelf_item)
	assert_false(bool(rb_emb.ok), "outsider buy refused under Embargo")
	assert_eq(str(rb_emb.reason), "market_embargoed", "reason == market_embargoed")
	var rs_emb: Dictionary = mkt.sell(c, sh, "pl_city", own_id)
	assert_false(bool(rs_emb.ok), "outsider sell refused under Embargo")
	assert_eq(str(rs_emb.reason), "market_embargoed", "sell reason == market_embargoed")
	assert_eq(str(db.get_record("items", own_id).origin_market), "mk:other_sect", "origin_market untouched on refusal")
	var rpb_emb: Dictionary = mkt.sell_phu_bao_collector(c, "pl_city", pb_id)
	assert_false(bool(rpb_emb.ok), "outsider Phù Bảo collector refused under Embargo")
	assert_eq(str(rpb_emb.reason), "market_embargoed", "Phù Bảo reason == market_embargoed")

	# Controlling-sect member SUCCEEDS under Embargoed (openness == 0)
	c.sect_id = "s_great"
	var rb_mem: Dictionary = mkt.buy(c, sh, "pl_city", shelf_item)
	assert_true(bool(rb_mem.ok), "controlling-sect member buy SUCCEEDS under Embargo")
	var rs_mem: Dictionary = mkt.sell(c, sh, "pl_city", own_id)
	assert_true(bool(rs_mem.ok), "controlling-sect member sell SUCCEEDS under Embargo")

	# Closed market (sect status != active) refuses EVERYONE (even member), preserving origin_market
	db.get_record("sects", "s_great")["status"] = "fallen"
	var rs_cls: Dictionary = mkt.sell(c, sh, "pl_city", own_id)
	assert_false(bool(rs_cls.ok), "Closed market refuses sell")
	assert_eq(str(rs_cls.reason), "market_closed", "reason == market_closed")
	assert_eq(str(db.get_record("items", own_id).origin_market), "mk:other_sect", "origin_market preserved on Closed refusal")

	# 2. Cargo cap (AC-TG-45): 30 base, 150/400/1000/2500/6000/15000 by highest storage rarity 1..6 (no equip!)
	var fc := _city_fixture(50000.0, 2)
	assert_eq(Market.cargo_capacity(gd, fc.db, fc.c.id), 30, "base cargo capacity == 30")
	var expected_caps := [150, 400, 1000, 2500, 6000, 15000]
	var prev_stor_id: String = ""
	for r_idx in range(1, 7):
		var st_id: String = _give(fc.db, fc.c.id, fc.items.storage(r_idx))
		assert_eq(Market.cargo_capacity(gd, fc.db, fc.c.id), int(expected_caps[r_idx - 1]),
			"rarity %d storage raises carry cap to %d without equipping" % [r_idx, int(expected_caps[r_idx - 1])])
		prev_stor_id = st_id
	# Remove all storage items -> back to 30
	for it in fc.db.items_of(fc.c.id):
		if str(it.kind) == "storage":
			fc.db.remove("items", str(it.id))
	assert_eq(Market.cargo_capacity(gd, fc.db, fc.c.id), 30, "removing storage restores base cap 30")
	# Fill to 25 wt (5 x tinh_thiet @ weight 5); buying 2 more (10 wt -> 35 > 30) refused with cargo_full;
	# adding rarity-1 pouch (150) allows buy; removing pouch keeps items & blocks further buys
	_give(fc.db, fc.c.id, fc.items.material("tinh_thiet", 5))
	assert_eq(Market.cargo_weight(gd, fc.db, fc.c.id), 25, "5 x tinh_thiet weighs 25 wt")
	var shelf_hid: String = _give(fc.db, Market.owner_of("pl_city"), fc.items.material("tinh_thiet", 10))
	var r_cf: Dictionary = fc.mkt.buy_bulk(fc.c, fc.sheet, "pl_city", shelf_hid, 2)
	assert_false(bool(r_cf.ok), "over-cargo buy refused")
	assert_eq(str(r_cf.reason), "cargo_full", "reason == cargo_full")
	var pouch_id: String = _give(fc.db, fc.c.id, fc.items.storage(1))
	assert_true(bool(fc.mkt.buy_bulk(fc.c, fc.sheet, "pl_city", shelf_hid, 5).ok), "pouch raises cap immediately -> buy succeeds")
	assert_eq(Market.cargo_weight(gd, fc.db, fc.c.id), 50, "carrying 50 wt")
	fc.db.remove("items", pouch_id)
	assert_eq(Market.cargo_weight(gd, fc.db, fc.c.id), 50, "removing storage never deletes already-carried items")
	var r_over: Dictionary = fc.mkt.buy_bulk(fc.c, fc.sheet, "pl_city", shelf_hid, 1)
	assert_false(bool(r_over.ok), "over-cap blocks further positive-weight buys")
	assert_eq(str(r_over.reason), "cargo_full", "reason == cargo_full")
	# Buying a weightless storage pouch while over-cap still succeeds
	var shelf_pouch: String = _give(fc.db, Market.owner_of("pl_city"), fc.items.storage(1))
	assert_true(bool(fc.mkt.buy(fc.c, fc.sheet, "pl_city", shelf_pouch).ok), "weightless storage purchase allowed while over-cap")

	# 3. Raw pre-draw settlement cap (AC-TG-51b) across TWO settlements sharing one market pool v_g
	var fr := _city_fixture(50000.0, 2)
	_give(fr.db, fr.c.id, fr.items.storage(1))
	fr.db.put("places", {"id": "pl_town", "name": "Thương Trấn", "kind": "town", "market": true, "region_id": "r1", "holder": "s_great"})
	# Pool holds exactly 60 value of tinh_thiet (4 units x 15 V)
	fr.db.get_record(WorldEconomy.TABLE, "mk:s_great").classes.ore1.pool["tinh_thiet"] = 60.0
	var s_city: String = _give(fr.db, Market.owner_of("pl_city"), fr.items.material("tinh_thiet", 4))
	var s_town: String = _give(fr.db, Market.owner_of("pl_town"), fr.items.material("tinh_thiet", 4))
	assert_true(bool(fr.mkt.buy_bulk(fr.c, fr.sheet, "pl_city", s_city, 3).ok), "3 units (45 <= 60) at city succeeds")
	var r_ex: Dictionary = fr.mkt.buy_bulk(fr.c, fr.sheet, "pl_town", s_town, 2)
	assert_false(bool(r_ex.ok), "2 more units at town (45 + 30 = 75 > 60) refused atomically")
	assert_eq(str(r_ex.reason), "pool_exhausted", "reason == pool_exhausted")
	assert_true(bool(fr.mkt.buy_bulk(fr.c, fr.sheet, "pl_town", s_town, 1).ok), "exact remaining 1 unit (45 + 15 = 60) succeeds")

	# 4. Sect-forbidden chân truyền manual (sect_owner_id != "") refused inside owner territory
	var forb: Dictionary = fr.items.cong_phap(rng(7), 2, ["kim"])
	forb["sect_owner_id"] = "s_great"
	var forb_id: String = _give(fr.db, fr.c.id, forb)
	var r_forb: Dictionary = fr.mkt.sell(fr.c, fr.sheet, "pl_city", forb_id)
	assert_false(bool(r_forb.ok), "owner-sect forbidden manual refused inside owner territory")
	assert_eq(str(r_forb.reason), "forbidden_sect_manual", "reason == forbidden_sect_manual")


func test_ac4_guard_mutating_look_only_exec_trade_and_perf_budget() -> void:
	var gd := _make_small_gd()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var sess := GameSession.new(gd, llm, TestFixtures.tree())
	sess.ratings_background = false
	sess.new_game(202613, {"mode": "roll", "name": "Cấm Vệ", "gender": "male", "origin": "tan_tu"})
	sess.pending_event = {}
	sess.player.linh_thach = 50000

	var place_id: String = sess.player.location_id
	var shelf_id: String = _give(sess.db, Market.owner_of(place_id), sess.items.material("tinh_thiet", 3))
	var own_id: String = _give(sess.db, sess.player.id, sess.items.material("tinh_thiet", 3))
	var pb_d: Dictionary = sess.items.phu_bao(2, "art_p", "kim", 3, "mk")
	pb_d["v_q0"] = 6300
	pb_d["charges"] = 2
	var pb_id: String = _give(sess.db, sess.player.id, pb_d)

	# Co-located friendly NPC with a spare finished item & spare raw item & linh_thach_khoang
	var npc_d := {
		"name": "Thương Hữu",
		"alive": true,
		"realm_index": 1,
		"location_id": place_id,
		"attitude": 40,
		"met_player": true,
		"linh_thach": 50000.0,
		"equipped": [],
		"npc_traits": {},
	}
	var npc_id: String = sess.db.add("people", npc_d)
	var npc_art := {"kind": "artifact", "name": "NPC Blade", "base": "phi_kiem", "tier": 1, "grade": 1, "value": 500, "origin_market": "mk:orig_x", "qty": 1}
	var npc_art_id: String = _give(sess.db, npc_id, npc_art)
	var npc_khoang_id: String = _give(sess.db, npc_id, sess.items.material("linh_thach_khoang", 2))

	# 1. Pending blocking event blocks ALL mutating market & interact Trade commits with reason == "event_waiting" in 0 seasons, 0 mutation
	var season_before: int = sess.season_index()
	var purse_before: int = sess.player.linh_thach
	sess.pending_event = {"title": "Blocking Trial", "choices": []}
	for res in [
		sess.buy(shelf_id),
		sess.buy_bulk(shelf_id, 2),
		sess.sell(own_id),
		sess.sell_bulk(own_id, 2),
		sess.sell_phu_bao_collector(pb_id),
		sess.interact(npc_id, "trade", {"trade_action": "buy", "item_id": npc_art_id}),
		sess.interact(npc_id, "trade", {"trade_action": "sell", "item_id": own_id}),
	]:
		assert_false(bool(res.ok), "blocked during pending_event")
		assert_eq(str(res.get("reason", "")), "event_waiting", "reason == event_waiting")
	assert_eq(sess.season_index(), season_before, "0 seasons elapsed under Look-only block")
	assert_eq(sess.player.linh_thach, purse_before, "0 purse mutation under Look-only block")

	# Read-only trade browse remains open during pending_event
	var r_browse: Dictionary = sess.interact(npc_id, "trade", {"trade_action": "browse"})
	assert_true(bool(r_browse.ok), "read-only trade browse stays open during pending_event")

	# 2. Pending mercy also blocks ALL mutating market & interact Trade commits with reason == "event_waiting"
	sess.pending_event = {}
	sess.pending_mercy = {"title": "Mercy Choice"}
	for res_m in [
		sess.buy(shelf_id),
		sess.buy_bulk(shelf_id, 2),
		sess.sell(own_id),
		sess.sell_bulk(own_id, 2),
		sess.sell_phu_bao_collector(pb_id),
		sess.interact(npc_id, "trade", {"trade_action": "buy", "item_id": npc_art_id}),
		sess.interact(npc_id, "trade", {"trade_action": "sell", "item_id": own_id}),
	]:
		assert_false(bool(res_m.ok), "blocked during pending_mercy")
		assert_eq(str(res_m.get("reason", "")), "event_waiting", "reason == event_waiting under mercy")
	sess.pending_mercy = {}

	# 3. Live _exec_trade with haggled == true: preserves origin_market, exempts khoang, enforces cargo_full & Embargo non-block
	var npc_rec: Dictionary = sess.db.get_record("people", npc_id)
	npc_rec["interact_meta"] = {"haggle_until": sess.season_index() + 4}
	# Embargo the place's market -> private #30 Trade still succeeds!
	var pl_rec: Dictionary = sess.db.get_record("places", place_id)
	var mid_here: String = WorldEconomy.market_of_region(sess.db, sess.db.get_record("regions", str(pl_rec.get("region_id", ""))))
	if mid_here != "":
		var m_sect_id: String = str(sess.db.get_record(WorldEconomy.TABLE, mid_here).get("sect_id", ""))
		if m_sect_id != "":
			var ms_rec: Dictionary = sess.db.get_record("sects", m_sect_id)
			if not ms_rec.has("dials"):
				ms_rec["dials"] = {}
			ms_rec["dials"]["openness"] = 0
	var r_tr_kh: Dictionary = sess.interact(npc_id, "trade", {"trade_action": "buy", "item_id": npc_khoang_id})
	assert_true(bool(r_tr_kh.ok) and bool(r_tr_kh.accepted), "private #30 trade succeeds even when market Embargoed")
	assert_eq(int(r_tr_kh.price), 9, "haggled _exec_trade keeps linh_thach_khoang fixed at 9")
	npc_rec["interact_meta"] = {"haggle_until": sess.season_index() + 4}
	var r_tr_art: Dictionary = sess.interact(npc_id, "trade", {"trade_action": "buy", "item_id": npc_art_id})
	assert_true(bool(r_tr_art.ok) and bool(r_tr_art.accepted), "haggled _exec_trade artifact buy ok")
	assert_eq(str(sess.db.get_record("items", str(r_tr_art.item_id)).get("origin_market", "")), "mk:orig_x",
		"_exec_trade preserves origin_market verbatim")

	# _exec_trade refuses reserved & spent Phù Bảo & cargo_full
	var res_it := {"kind": "artifact", "name": "Res", "base": "phi_kiem", "tier": 1, "grade": 1, "value": 100, "reserved": true, "qty": 1}
	var res_it_id: String = _give(sess.db, sess.player.id, res_it)
	npc_rec["interact_meta"] = {"haggle_until": sess.season_index() + 4}
	var r_tr_res: Dictionary = sess.interact(npc_id, "trade", {"trade_action": "sell", "item_id": res_it_id})
	assert_false(bool(r_tr_res.ok), "_exec_trade refuses reserved item")
	assert_eq(str(r_tr_res.get("code", "")), "reserved_item", "reserved_item code in _exec_trade")

	# 4. Performance guardrails: StatSheet.build() < 0.5 ms and bulk commit <= 1 ms
	var t_sh0: int = Time.get_ticks_usec()
	for _k in 50:
		var _sh := StatSheet.build(sess.player, sess.gd, sess.db, sess.tree)
	var avg_sh_ms: float = float(Time.get_ticks_usec() - t_sh0) / 50000.0
	assert_true(avg_sh_ms < 0.5, "StatSheet.build() avg %.3f ms < 0.5 ms" % avg_sh_ms)

	var fp := _city_fixture(100000.0, 2)
	_give(fp.db, fp.c.id, fp.items.storage(1))
	var bulk_s_id: String = _give(fp.db, Market.owner_of("pl_city"), fp.items.material("tinh_thiet", 20))
	var t_bk0: int = Time.get_ticks_usec()
	var r_perf_buy: Dictionary = fp.mkt.buy_bulk(fp.c, fp.sheet, "pl_city", bulk_s_id, 20)
	var buy_ms: float = float(Time.get_ticks_usec() - t_bk0) / 1000.0
	assert_true(bool(r_perf_buy.ok), "perf buy_bulk ok")
	assert_true(buy_ms <= 1.0, "buy_bulk(20) commit %.3f ms <= 1.0 ms" % buy_ms)

	var t_sk0: int = Time.get_ticks_usec()
	var r_perf_sell: Dictionary = fp.mkt.sell_bulk(fp.c, fp.sheet, "pl_city", str(r_perf_buy.item_id), 20)
	var sell_ms: float = float(Time.get_ticks_usec() - t_sk0) / 1000.0
	assert_true(bool(r_perf_sell.ok), "perf sell_bulk ok")
	assert_true(sell_ms <= 1.0, "sell_bulk(20) commit %.3f ms <= 1.0 ms" % sell_ms)

	sess.shutdown()
