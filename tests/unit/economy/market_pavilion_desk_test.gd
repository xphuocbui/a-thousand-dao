extends DaoTestSuite

const _MarketAppraisal := preload("res://src/gameplay/economy/market_appraisal.gd")
const _MarketPavilion := preload("res://src/gameplay/economy/market_pavilion.gd")
## Unit & integration tests for M1 Market Economy Story 004 (m1-mk-004):
## Treasure Pavilion Desk (*Vạn Bảo Lâu*) — Turn-1 `pool_start_of_season`, `25%` seasonal Pawn cap & reset,
## outside-territory *chân truyền* `0.825x`/`0.55x` + `sects.md` F16 leak discovery, off-continent Pawn,
## `qty == 1` stack splitting, `pool_start_of_season < 1.0` refusal, *Phù Bảo* F4 delegation,
## `1.80x` Showcase buy (`MoneyLedger` conservation, `turnover_player`, cargo cap, `origin_market`/`market_bought`),
## 50-seed keyed auto-Showcase exclusions (`mkt_showcase`), FIFO regional vault forwarding,
## `T2 g <= 1` junk drop, 2-year expiry, Village vs Great-Seat `GameQuery.market_view` contrast & purity,
## Look-only `_guard_mutating()`, and `<= 1 ms` per-settlement performance budget.
##
## Spec: design/gdd/market.md (Rules 3, 7, 10 Ch. 2A, Formula F6, AC-MK-08c, AC-MK-12b, AC-MK-14).


func _make_small_gd() -> GameData:
	var base := GameData.load_from("res://assets/data")
	var files_copy: Dictionary = base.registry.files().duplicate()
	var wg: Dictionary = base.file("world_generation").duplicate(true)
	var cast: int = 0
	for n in Dictionary(base.file("world_history").get("living_cast_by_realm", {})).values():
		cast += int(n)
	wg["people"]["world_cultivators"] = cast + 20
	wg["people"]["world_cultivators_min"] = 0
	files_copy["world_generation"] = wg
	var cr: Dictionary = base.file("combat_rankings").duplicate(true)
	cr["enabled"] = false
	files_copy["combat_rankings"] = cr
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	gd.freeze()
	return gd


func _pavilion_fixture(pool_balance: float = 40000.0, pool_start: float = 40000.0, openness: int = 2) -> Dictionary:
	var gd := game_data()
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	db.put("sects", {
		"id": "s_great",
		"name": "Thiên Thương Tông",
		"kind": "great",
		"status": "active",
		"hq_place_id": "pl_seat",
		"treasury": 50000.0,
		"levels": {"military": 4, "trade": 2, "holdings": 2, "institutions": 2},
		"dials": {"openness": openness},
	})
	db.put("sects", {
		"id": "s_other",
		"name": "Thanh Vân Tông",
		"kind": "great",
		"status": "active",
		"hq_place_id": "pl_other_hq",
		"treasury": 50000.0,
		"levels": {"military": 6, "trade": 2, "holdings": 2, "institutions": 2},
		"dials": {"openness": 2},
	})
	db.put("regions", {
		"id": "r1",
		"name": "Thương Châu",
		"holder": "s_great",
		"centre_tile": [10, 10],
		"places": ["pl_seat", "pl_city", "pl_village"],
		"price_index": {
			"ore1": 1.0,
			"herb1": 1.0,
			"pill2": 1.0,
			"talisman4": 1.0,
			"artifact2": 1.0,
		},
	})
	db.put("regions", {
		"id": "r2",
		"name": "Thanh Châu",
		"holder": "s_other",
		"centre_tile": [60, 10],
		"places": ["pl_other_hq"],
		"price_index": {"ore1": 1.0},
	})
	db.put("places", {
		"id": "pl_seat",
		"name": "Thiên Thương Phong",
		"kind": "great_seat",
		"market": true,
		"region_id": "r1",
		"holder": "s_great",
		"tile": [10, 10],
	})
	db.put("places", {
		"id": "pl_city",
		"name": "Thương Thành",
		"kind": "city",
		"market": true,
		"region_id": "r1",
		"holder": "s_great",
		"tile": [15, 10],
	})
	db.put("places", {
		"id": "pl_village",
		"name": "Thương Thôn",
		"kind": "village",
		"market": true,
		"region_id": "r1",
		"holder": "s_great",
		"tile": [20, 10],
	})
	db.put("places", {
		"id": "pl_other_hq",
		"name": "Thanh Vân Phong",
		"kind": "great_seat",
		"market": true,
		"region_id": "r2",
		"holder": "s_other",
		"tile": [60, 10],
	})
	db.put(WorldEconomy.TABLE, {
		"id": "mk:s_great",
		"sect_id": "s_great",
		"hub_place_id": "pl_seat",
		"primary_market_place_id": "pl_seat",
		"hub_tile": [10, 10],
		"season": 1,
		"pool_start_of_season": pool_start,
		"classes": {
			"ore1": {"kind": "ore", "p": 1.0, "stock": 3000.0, "stock_sh": 3000.0, "pool": {"tinh_thiet": 3000.0}, "s": 500.0, "d": 500.0, "cover": 2.0, "short": 0.0, "d_scale": 1.0, "d_min": 50.0, "bs": 1.0},
			"herb1": {"kind": "herb", "p": 1.0, "stock": 2000.0, "stock_sh": 2000.0, "pool": {"ngung_khi_thao": 2000.0}, "s": 500.0, "d": 500.0, "cover": 1.5, "short": 0.0, "d_scale": 1.0, "d_min": 50.0, "bs": 1.0},
		},
		"crafted": {
			"pill2": {"kind": "pill", "tier": 2, "p": 1.0, "d": 600.0, "d_min": 150.0, "s": 600.0},
			"talisman4": {"kind": "talisman", "tier": 4, "p": 1.0, "d": 2000.0, "d_min": 500.0, "s": 2000.0},
			"artifact3": {"kind": "artifact", "tier": 3, "p": 1.0, "d": 5000.0, "d_min": 1000.0, "s": 5000.0},
		},
		"regions": {
			"r1": {
				"d": 0.0,
				"p_loc": {"ore1": 1.0, "herb1": 1.0, "pill2": 1.0, "talisman4": 1.0, "artifact3": 1.0},
				"d_r": {"ore1": 200.0, "herb1": 500.0},
			},
		},
		"fill": [1.0, 1.0, 1.0, 1.0, 1.0],
		"player": {},
	})
	db.put(WorldEconomy.TABLE, {
		"id": "mk:s_other",
		"sect_id": "s_other",
		"hub_place_id": "pl_other_hq",
		"primary_market_place_id": "pl_other_hq",
		"hub_tile": [60, 10],
		"season": 1,
		"pool_start_of_season": pool_start,
		"classes": {
			"ore1": {"kind": "ore", "p": 1.0, "stock": 3000.0, "stock_sh": 3000.0, "pool": {"tinh_thiet": 3000.0}, "s": 500.0, "d": 500.0, "cover": 2.0, "short": 0.0, "d_scale": 1.0, "d_min": 50.0, "bs": 1.0},
		},
		"regions": {
			"r2": {"d": 0.0, "p_loc": {"ore1": 1.0}, "d_r": {"ore1": 200.0}},
		},
		"fill": [1.0, 1.0, 1.0, 1.0, 1.0],
		"player": {},
	})
	db.put(MoneyLedger.TABLE, {"id": "pool:s_great", "balance": pool_balance})
	db.put(MoneyLedger.TABLE, {"id": "pool:s_other", "balance": pool_balance})
	var c := TestFixtures.character({"kim": 70}, 50, 2, 0)
	c.id = "p_pl"
	c.location_id = "pl_seat"
	c.linh_thach = 200000
	db.put("people", c.to_dict())
	var money := MoneyLedger.new(db, c)
	money.open_season()
	return {"gd": gd, "db": db, "items": items, "c": c, "money": money}


func _give(db: WorldDB, owner_id: String, item: Dictionary) -> String:
	item["owner_id"] = owner_id
	return db.add("items", item)


func _unique_t3_g4_phi_kiem(owner_id: String) -> Dictionary:
	return {
		"kind": "artifact",
		"name": "Huyền Kim Phi Kiếm",
		"base": "phi_kiem",
		"tier": 3,
		"grade": 4,
		"element": "kim",
		"unique": true,
		"named": "synthetic_unique_phi_kiem",
		"affixes": [],
		"qty": 1,
		"owner_id": owner_id,
	}


# --- AC-1: Turn-1 pool_start_of_season, 25% Pawn Cap & Reset, Outside-Territory Chân Truyền, & Off-Continent ---

func test_ac1_turn1_pool_start_25pct_cap_reset_forbidden_manuals_and_off_continent() -> void:
	# 1. Newly built continent world has pool_start_of_season > 0 on EVERY market on Turn 1
	var gd_small := _make_small_gd()
	var r_wb := RandomNumberGenerator.new()
	r_wb.seed = 7
	var world_db: WorldDB = WorldBuilder.new(gd_small, TestFixtures.tree()).generate(r_wb, "7")
	var built_markets: Array = world_db.find(WorldEconomy.TABLE, func(x): return str(x.id).begins_with("mk:"))
	assert_eq(built_markets.size(), 7, "newly built continent world has all 7 great-sect markets")
	for m_rec in built_markets:
		var ps: float = float(m_rec.get("pool_start_of_season", 0.0))
		assert_true(ps > 0.0, "Turn-1 market %s has pool_start_of_season > 0 (got %.2f)" % [str(m_rec.id), ps])
		var pool_bal: float = _MarketPavilion.peek_pool_balance(world_db, "pool:%s" % str(m_rec.sect_id))
		assert_near(ps, pool_bal, 1e-6, "Turn-1 pool_start_of_season matches pool:%s balance" % str(m_rec.sect_id))

	# 2. Great Seat with pool_start_of_season = 40,000 (cap = 10,000) + Unique T3 G4 Phi Kiem (offer_raw = 25,520)
	var f := _pavilion_fixture(40000.0, 40000.0)
	var gd: GameData = f.gd
	var db: WorldDB = f.db
	var items: ItemFactory = f.items
	var c: Character = f.c
	var money: MoneyLedger = f.money

	var sword_id: String = db.add("items", _unique_t3_g4_phi_kiem(c.id))
	var sword: Dictionary = db.get_record("items", sword_id)
	assert_eq(_MarketAppraisal.v_appraised(gd, sword), 46400, "Unique T3 G4 Phi Kiem V_appraised == 46,400")
	assert_eq(_MarketAppraisal.pawn_offer_raw(gd, sword), 25520, "Unique T3 G4 Phi Kiem pawn_offer_raw == 25,520")

	# Unconfirmed pawn must pause for Confirm in place with both unique_item & pool_shortfall warnings
	var unconf: Dictionary = _MarketPavilion.pawn_item(gd, db, c, "pl_seat", sword_id, 1200, {})
	assert_false(bool(unconf.ok), "unconfirmed capped unique pawn does not commit")
	assert_true(bool(unconf.get("needs_confirm", false)), "unconfirmed capped unique pawn requires Confirm in place")
	assert_true(Array(unconf.get("warnings", [])).has("unique_item"), "warnings include unique_item")
	assert_true(Array(unconf.get("warnings", [])).has("pool_shortfall"), "warnings include pool_shortfall")
	assert_eq(str(db.get_record("items", sword_id).owner_id), c.id, "item stays with player before confirm")

	# Snapshot commodity books before Pawn
	var m_before: Dictionary = db.get_record(WorldEconomy.TABLE, "mk:s_great")
	var classes_before: Dictionary = (m_before.classes as Dictionary).duplicate(true)
	var crafted_before: Dictionary = (m_before.crafted as Dictionary).duplicate(true)
	var lt_before: int = c.linh_thach

	# Confirmed Pawn pays capped 10,000, increments pawn_paid_season == 10,000, 0 commodity mutation, moves to showcase
	var p1: Dictionary = _MarketPavilion.pawn_item(gd, db, c, "pl_seat", sword_id, 1200, {"confirmed": true})
	assert_true(bool(p1.ok), "confirmed Turn-1 Pawn succeeded: %s" % str(p1.get("message", "")))
	assert_eq(int(p1.paid), 10000, "first Pawn pays capped 10,000 (25% of 40,000)")
	assert_true(bool(p1.capped), "first Pawn marked capped")
	assert_eq(int(p1.shortfall), 15520, "shortfall == 25,520 - 10,000")
	assert_eq(c.linh_thach, lt_before + 10000, "player purse credited exact 10,000")
	assert_near(money.season_check().gap, 0.0, 1e-6, "Formula H conservation gap == 0 after Pawn")
	assert_eq(int(m_before.player.get("pawn_paid_season", 0)), 10000, "m.player.pawn_paid_season == 10,000")
	assert_false(m_before.player.has("sell"), "Pawn never mutates m.player.sell")
	assert_false(m_before.player.has("sold_g"), "Pawn never mutates m.player.sold_g")
	assert_false(m_before.player.has("sold_at"), "Pawn never mutates m.player.sold_at")
	assert_eq(m_before.classes, classes_before, "Pawn never mutates raw commodity classes")
	assert_eq(m_before.crafted, crafted_before, "Pawn never mutates crafted commodity classes")
	assert_eq(str(p1.dest_bucket), "showcase", "pawned item enters Showcase at great_seat")
	assert_eq(str(db.get_record("items", sword_id).owner_id), "showcase:pl_seat", "item owner transferred via db.set_owner to showcase:pl_seat")

	# 3. Second Pawn same season refuses cleanly (remaining cap == 0)
	var extra_id: String = _give(db, c.id, items.storage(3))
	var p2: Dictionary = _MarketPavilion.pawn_item(gd, db, c, "pl_seat", extra_id, 1200, {"confirmed": true})
	assert_false(bool(p2.ok), "second Pawn same season refused cleanly once 25% cap reached")
	assert_eq(str(p2.reason), "pawn_cap_exhausted", "refusal reason == pawn_cap_exhausted")
	assert_eq(int(p2.paid), 0, "0 LT paid on cap refusal")
	assert_eq(str(db.get_record("items", extra_id).owner_id), c.id, "refused item kept by player")

	# 4. Advance 1 season: pawn_paid_season resets to 0 & WorldMoney.season snapshots fresh pool_start_of_season
	var world_m0: Dictionary = world_db.get_record(WorldEconomy.TABLE, str(built_markets[0].id))
	world_m0["player"] = {"pawn_paid_season": 5000}
	var w_money := MoneyLedger.new(world_db)
	w_money.open_season()
	MapProduction.season(gd_small, world_db, false)
	Provinces.season(gd_small, world_db, 1, 1200)
	WorldEconomy.season(gd_small, world_db, w_money)
	WorldMoney.season(gd_small, world_db, w_money, 1200, 1)
	assert_eq(int(world_m0.get("player", {}).get("pawn_paid_season", 0)), 0, "pawn_paid_season resets to 0 after 1 season")
	var snap_after_s1: float = float(world_m0.get("pool_start_of_season", 0.0))
	var bal_after_s1: float = _MarketPavilion.peek_pool_balance(world_db, "pool:%s" % str(world_m0.sect_id))
	assert_near(snap_after_s1, bal_after_s1, 1e-6, "WorldMoney.season updates pool_start_of_season snapshot")

	# 5. Outside-territory sect_owner_id != "" chân truyền manuals (looted 0.825x vs shelf_origin 0.55x) + F16 leak
	var f2 := _pavilion_fixture(200000.0, 200000.0)
	var db2: WorldDB = f2.db
	var c2: Character = f2.c
	var items2: ItemFactory = f2.items
	var man_loot: Dictionary = items2.cong_phap(rng(51), 2, ["kim"])
	man_loot["sect_owner_id"] = "s_other"
	var man_loot_id: String = _give(db2, c2.id, man_loot)
	var man_shelf: Dictionary = items2.cong_phap(rng(52), 2, ["kim"])
	man_shelf["sect_owner_id"] = "s_other"
	man_shelf["shelf_origin"] = true
	var man_shelf_id: String = _give(db2, c2.id, man_shelf)

	# Inside owner sect territory (pl_other_hq): refused cleanly!
	var inside_ref: Dictionary = _MarketPavilion.pawn_item(gd, db2, c2, "pl_other_hq", man_loot_id, 1200, {"confirmed": true})
	assert_false(bool(inside_ref.ok), "owner-sect forbidden manual refused inside owner territory")
	assert_eq(str(inside_ref.reason), "forbidden_sect_manual", "refusal reason == forbidden_sect_manual")

	# Outside owner territory (pl_seat): looted pays 0.825x, shelf_origin pays 0.55x; both destroyed_year = 1200 & F16 leak armed
	var v_loot: int = _MarketAppraisal.v_appraised(gd, db2.get_record("items", man_loot_id))
	var v_shelf: int = _MarketAppraisal.v_appraised(gd, db2.get_record("items", man_shelf_id))
	var exp_loot_pay: int = maxi(1, int(floor(float(v_loot) * 0.55 * 1.5)))
	var exp_shelf_pay: int = maxi(1, int(floor(float(v_shelf) * 0.55)))
	assert_true(exp_loot_pay > maxi(1, int(floor(float(v_loot) * 0.55))), "looted outside-territory manual earns 1.5x bonus")

	var res_loot: Dictionary = _MarketPavilion.pawn_item(gd, db2, c2, "pl_seat", man_loot_id, 1200, {"confirmed": true}, 1)
	assert_true(bool(res_loot.ok), "looted outside-territory forbidden manual pawn succeeded")
	assert_eq(int(res_loot.paid), exp_loot_pay, "looted outside-territory manual pays 0.825x (%d)" % exp_loot_pay)
	assert_true(bool(res_loot.leak_armed), "looted forbidden manual arms F16 leak")
	assert_eq(int(db2.get_record("items", man_loot_id).get("destroyed_year", -1)), 1200, "looted forbidden manual marks destroyed_year == 1200")
	assert_eq(str(db2.get_record("items", man_loot_id).get("owner_id", "")), "", "looted forbidden manual absent from Showcase/Vault")

	var res_shelf: Dictionary = _MarketPavilion.pawn_item(gd, db2, c2, "pl_seat", man_shelf_id, 1200, {"confirmed": true}, 1)
	assert_true(bool(res_shelf.ok), "shelf_origin outside-territory forbidden manual pawn succeeded")
	assert_eq(int(res_shelf.paid), exp_shelf_pay, "shelf_origin outside-territory manual pays standard 0.55x (%d)" % exp_shelf_pay)
	assert_true(bool(res_shelf.leak_armed), "shelf_origin forbidden manual STILL arms F16 leak")
	assert_eq(int(db2.get_record("items", man_shelf_id).get("destroyed_year", -1)), 1200, "shelf_origin forbidden manual marks destroyed_year == 1200")
	assert_eq(_MarketPavilion.showcase_items(db2, "pl_seat").size(), 0, "neither forbidden manual enters Showcase")
	assert_eq(_MarketPavilion.vault_items_fifo(db2, "pl_seat").size(), 0, "neither forbidden manual enters Vault")

	# Verify F16 leak discovery formula (dist=50, M_owner=6 -> p = 0.15 * 1.6 * 0.75 = 0.18) & -40 standing on discovery
	var leaks: Array = _MarketPavilion.active_manual_leaks(db2)
	assert_eq(leaks.size(), 2, "2 active F16 leaks armed in WorldDB")
	assert_near(_MarketPavilion.leak_discovery_chance(gd, db2, leaks[0]), 0.18, 1e-6, "sects.md F16 worked example p == 0.18 (dist=50, M=6)")
	var sm2 := SectMembers.new(gd, db2)
	var st_before: float = sm2.standing("s_other", c2.id)
	var discovered_any: bool = false
	for si in 20:
		var evs: Array = _MarketPavilion.tick_manual_leaks(gd, db2, 1200 + si / 4, si % 4, 42)
		if not evs.is_empty():
			discovered_any = true
			break
	assert_true(discovered_any, "F16 leak discovers within 20 seasons at p=0.18")
	assert_true(sm2.standing("s_other", c2.id) <= st_before - 40.0 + 1e-6, "discovered leak applies -40 standing with owner sect")

	# 6. Edge cases: qty = 3 tay_tuy_dan splits qty == 1; pool_start_of_season < 1.0 refuses cleanly; off-continent pays full offer_raw
	var pill_stack: Dictionary = items2.pill("tay_tuy_dan", 0, 3)
	var pill_id: String = _give(db2, c2.id, pill_stack)
	var p_split: Dictionary = _MarketPavilion.pawn_item(gd, db2, c2, "pl_seat", pill_id, 1200, {"confirmed": true})
	assert_true(bool(p_split.ok), "stacked permanent tay_tuy_dan pawn succeeded")
	assert_true(bool(p_split.split), "stacked tay_tuy_dan flagged split == true")
	assert_eq(int(db2.get_record("items", pill_id).qty), 2, "source tay_tuy_dan stack left at qty == 2")
	var split_id: String = str(p_split.item_id)
	assert_true(split_id != pill_id, "split unit received new item id")
	assert_eq(int(db2.get_record("items", split_id).qty), 1, "pawned unit has exact qty == 1")
	assert_eq(str(db2.get_record("items", split_id).owner_id), "showcase:pl_seat", "split unit transferred to showcase")

	# pool_start_of_season < 1.0 -> pawn_season_cap == 0 -> refused cleanly
	var f_low := _pavilion_fixture(5000.0, 0.5)
	var low_id: String = _give(f_low.db, f_low.c.id, f_low.items.storage(3))
	var pstat_low: Dictionary = _MarketPavilion.pawn_pool_status(gd, f_low.db, "pl_seat")
	assert_eq(int(pstat_low.pawn_season_cap), 0, "pool_start_of_season < 1.0 yields pawn_season_cap == 0")
	var p_low: Dictionary = _MarketPavilion.pawn_item(gd, f_low.db, f_low.c, "pl_seat", low_id, 1200, {"confirmed": true})
	assert_false(bool(p_low.ok), "pawn refused cleanly when pool_start_of_season < 1.0")
	assert_eq(str(p_low.reason), "pawn_cap_exhausted", "reason == pawn_cap_exhausted")
	assert_eq(int(p_low.paid), 0, "0 LT paid")

	# Off-continent Pawn pays full pawn_offer_raw directly to c.linh_thach
	var off_db := WorldDB.new()
	off_db.put("places", {"id": "off_city", "name": "Hải Ngoại Thành", "kind": "city", "market": true})
	var off_c := TestFixtures.character({"kim": 50}, 50, 2, 0)
	off_c.id = "p_off"
	off_c.location_id = "off_city"
	off_c.linh_thach = 100
	var off_sw_id: String = off_db.add("items", _unique_t3_g4_phi_kiem(off_c.id))
	var off_res: Dictionary = _MarketPavilion.pawn_item(gd, off_db, off_c, "off_city", off_sw_id, 1200, {"confirmed": true})
	assert_true(bool(off_res.ok), "off-continent Pawn succeeded")
	assert_eq(int(off_res.paid), 25520, "off-continent Pawn pays full pawn_offer_raw (25,520)")
	assert_eq(off_c.linh_thach, 25620, "off-continent player purse incremented directly")

	# Phù Bảo delegates to F4 collector resale (0.60x) without touching pawn_paid_season
	var pb_item: Dictionary = items2.phu_bao(2, "test_art", "kim", -1, "", {"charges": 2, "owner_id": c2.id})
	var pb_id: String = db2.add("items", pb_item)
	var m2: Dictionary = db2.get_record(WorldEconomy.TABLE, "mk:s_great")
	var paid_season_before_pb: int = int(m2.get("player", {}).get("pawn_paid_season", 0))
	var pb_res: Dictionary = _MarketPavilion.pawn_item(gd, db2, c2, "pl_seat", pb_id, 1200, {"confirmed": true})
	assert_true(bool(pb_res.ok), "Phù Bảo pawn delegates cleanly to F4 collector")
	assert_eq(int(pb_res.branch), 3, "Phù Bảo uses Branch 3 on continent")
	assert_eq(int(m2.get("player", {}).get("pawn_paid_season", 0)), paid_season_before_pb, "Phù Bảo F4 does not consume non-Phù-Bảo pawn_paid_season")

	# Unbound Natal Treasure Pawn requires confirm_natal, then clears natal_item_id with 0 heart-demon penalty
	var nat_art: Dictionary = items2.artifact(rng(81), 2, 2, "kim", "phi_kiem")
	var nat_id: String = _give(db2, c2.id, nat_art)
	c2.natal_item_id = nat_id
	c2.natal_seasons = 12
	c2.natal_paused = false
	var hd_before: float = c2.tam_ma
	var nat_unconf: Dictionary = _MarketPavilion.pawn_item(gd, db2, c2, "pl_seat", nat_id, 1200, {})
	assert_false(bool(nat_unconf.ok), "unconfirmed Natal Pawn pauses")
	assert_true(Array(nat_unconf.get("warnings", [])).has("natal_treasure"), "Natal Pawn flags natal_treasure warning")
	var nat_conf: Dictionary = _MarketPavilion.pawn_item(gd, db2, c2, "pl_seat", nat_id, 1200, {"confirm_natal": true})
	assert_true(bool(nat_conf.ok), "confirmed Natal Pawn succeeds")
	assert_eq(c2.natal_item_id, "", "Natal bond cleared voluntarily")
	assert_eq(c2.natal_seasons, 0, "natal_seasons reset to 0")
	assert_near(c2.tam_ma, hd_before, 1e-6, "0 heart-demon penalty on voluntary Natal Pawn")


# --- AC-2: 1.80x Showcase Buy, 50-Seed Keyed Auto-Showcase Exclusions, & FIFO Regional Vault Forwarding ---

func test_ac2_showcase_buy_50_keyed_seeds_exclusions_vault_fifo_and_2yr_expiry() -> void:
	var f := _pavilion_fixture(100000.0, 100000.0)
	var gd: GameData = f.gd
	var db: WorldDB = f.db
	var items: ItemFactory = f.items
	var c: Character = f.c
	var money: MoneyLedger = f.money

	# 1. Pawn Unique T3 G4 Phi Kiem -> enters Showcase priced at ceil(1.80 * 46,400) = 83,520
	var sw_id: String = db.add("items", _unique_t3_g4_phi_kiem(c.id))
	var pr: Dictionary = _MarketPavilion.pawn_item(gd, db, c, "pl_seat", sw_id, 1200, {"confirmed": true})
	assert_true(bool(pr.ok), "pawn Unique T3 G4 Phi Kiem succeeded")
	assert_eq(str(db.get_record("items", sw_id).owner_id), "showcase:pl_seat", "Phi Kiem placed in showcase:pl_seat")
	var sc_price: int = _MarketAppraisal.showcase_buy_price(gd, db.get_record("items", sw_id))
	assert_eq(sc_price, 83520, "Showcase price == ceil(1.80 * 46,400) == 83,520")

	# Unconfirmed buy_showcase pauses cleanly
	var unconf_buy: Dictionary = _MarketPavilion.buy_showcase(gd, db, c, "pl_seat", sw_id, false)
	assert_false(bool(unconf_buy.ok), "unconfirmed buy_showcase pauses")
	assert_true(bool(unconf_buy.get("needs_confirm", false)), "unconfirmed buy_showcase sets needs_confirm")

	# Edge case: cargo_full refuses buy_showcase atomically (0 stones moved, item stays on Showcase)
	var mat_w: int = Market.item_weight_unit(gd, items.material("tinh_thiet", 1))
	var filler_qty: int = maxi(1, int(ceili(float(Market.cargo_capacity(gd, db, c.id)) / float(maxi(1, mat_w)))))
	var filler_id: String = _give(db, c.id, items.material("tinh_thiet", filler_qty))
	assert_true(Market.cargo_weight(gd, db, c.id) >= Market.cargo_capacity(gd, db, c.id), "cargo full at %d/%d" % [Market.cargo_weight(gd, db, c.id), Market.cargo_capacity(gd, db, c.id)])
	var lt_before_full: int = c.linh_thach
	var pool_before_full: float = money.balance("pool:s_great")
	var full_buy: Dictionary = _MarketPavilion.buy_showcase(gd, db, c, "pl_seat", sw_id, true)
	assert_false(bool(full_buy.ok), "buy_showcase refused when cargo full")
	assert_eq(str(full_buy.reason), "cargo_full", "reason == cargo_full")
	assert_eq(c.linh_thach, lt_before_full, "purse untouched on cargo_full")
	assert_near(money.balance("pool:s_great"), pool_before_full, 1e-6, "pool untouched on cargo_full")
	assert_eq(str(db.get_record("items", sw_id).owner_id), "showcase:pl_seat", "item stays in Showcase on cargo_full")
	db.remove("items", filler_id)

	# Confirmed buy_showcase: 100% to pool:s_great, gap == 0, turnover_player += 83,520, origin_market stamped
	var m_rec: Dictionary = db.get_record(WorldEconomy.TABLE, "mk:s_great")
	var turn_before: float = float(m_rec.get("turnover_player", 0.0))
	var pool_before_buy: float = money.balance("pool:s_great")
	var lt_before_buy: int = c.linh_thach
	var buy_res: Dictionary = _MarketPavilion.buy_showcase(gd, db, c, "pl_seat", sw_id, true)
	assert_true(bool(buy_res.ok), "confirmed buy_showcase succeeded")
	assert_eq(int(buy_res.price), 83520, "charged exact 83,520")
	assert_eq(c.linh_thach, lt_before_buy - 83520, "player debited exact 83,520")
	assert_near(money.balance("pool:s_great"), pool_before_buy + 83520.0, 1e-6, "100% routed to pool:s_great")
	assert_near(money.season_check().gap, 0.0, 1e-6, "Formula H conservation gap == 0 after buy_showcase")
	assert_near(float(m_rec.get("turnover_player", 0.0)), turn_before + 83520.0, 1e-6, "turnover_player incremented by 83,520")
	assert_eq(str(db.get_record("items", sw_id).owner_id), c.id, "item transferred back to player")
	assert_eq(str(db.get_record("items", sw_id).get("origin_market", "")), "mk:s_great", "origin_market stamped")

	# Buying a cong_phap from Showcase stamps BOTH origin_market and market_bought == true
	var cp_show: Dictionary = items.cong_phap(rng(61), 2, ["kim"])
	cp_show["owner_id"] = "showcase:pl_seat"
	var cp_show_id: String = db.add("items", cp_show)
	var cp_buy: Dictionary = _MarketPavilion.buy_showcase(gd, db, c, "pl_seat", cp_show_id, true)
	assert_true(bool(cp_buy.ok), "buying Showcase cong_phap succeeded")
	var bought_cp: Dictionary = db.get_record("items", cp_show_id)
	assert_eq(str(bought_cp.get("origin_market", "")), "mk:s_great", "cong_phap origin_market stamped")
	assert_true(bool(bought_cp.get("market_bought", false)), "cong_phap market_bought == true stamped")

	# 2. 50 keyed seeds (mkt_showcase) at city & great_seat: strict exclusions & slot bounds
	var bad_grade3: int = 0
	var bad_unique_named: int = 0
	var bad_max_uses: int = 0
	var bad_t2_junk: int = 0
	var bad_non_tier2: int = 0
	var city_total: int = 0
	var seat_total: int = 0
	var cat_seen: Dictionary = {}
	var probe_rng := rng(999)
	var rng_state_before: int = probe_rng.state

	for seed_i in range(1, 51):
		var sc_city: Array = _MarketPavilion.refresh_showcase(gd, db, "pl_city", 1200 + seed_i, seed_i, true)
		assert_true(sc_city.size() >= 0 and sc_city.size() <= 2, "city seed %d slot count %d in [0..2]" % [seed_i, sc_city.size()])
		city_total += sc_city.size()
		var sc_seat: Array = _MarketPavilion.refresh_showcase(gd, db, "pl_seat", 1200 + seed_i, seed_i, true)
		assert_true(sc_seat.size() >= 1 and sc_seat.size() <= 4, "great_seat seed %d slot count %d in [1..4]" % [seed_i, sc_seat.size()])
		seat_total += sc_seat.size()
		for it in sc_city + sc_seat:
			var kind: String = str(it.get("kind", ""))
			cat_seen[kind] = int(cat_seen.get(kind, 0)) + 1
			if kind == "artifact" and int(it.get("grade", 0)) >= 3:
				bad_grade3 += 1
			if bool(it.get("unique", false)) or str(it.get("named", "")) != "":
				bad_unique_named += 1
			if _MarketAppraisal.is_permanent_max_uses_pill(gd, it):
				bad_max_uses += 1
			if _MarketPavilion.is_t2_low_grade_junk(gd, it):
				bad_t2_junk += 1
			if not _MarketAppraisal.is_non_fungible(gd, it):
				bad_non_tier2 += 1
	assert_eq(probe_rng.state, rng_state_before, "refresh_showcase makes 0 draws from external rng")
	assert_eq(bad_grade3, 0, "0 / 50 seeds spawn grade >= 3 gear on auto-Showcase")
	assert_eq(bad_unique_named, 0, "0 / 50 seeds spawn unique/named items on auto-Showcase")
	assert_eq(bad_max_uses, 0, "0 / 50 seeds spawn max_uses pills on auto-Showcase")
	assert_eq(bad_t2_junk, 0, "0 / 50 seeds spawn T2 g <= 1 junk on auto-Showcase")
	assert_eq(bad_non_tier2, 0, "100% of auto-Showcase spawns are Tier-2 non-fungible")
	assert_true(city_total > 0 and seat_total > city_total, "great_seat spawns more Showcase curiosities than city across 50 seeds")
	assert_true(cat_seen.size() >= 5, "auto-Showcase draws across multiple weighted categories (%s)" % str(cat_seen.keys()))

	# Determinism: same (game_seed, place_id, year) produces bit-identical auto-Showcase
	var det_a: Array = _MarketPavilion.refresh_showcase(gd, db, "pl_seat", 1300, 777, true).map(func(x): return [str(x.kind), str(x.name), _MarketAppraisal.v_appraised(gd, x)])
	var det_b: Array = _MarketPavilion.refresh_showcase(gd, db, "pl_seat", 1300, 777, true).map(func(x): return [str(x.kind), str(x.name), _MarketAppraisal.v_appraised(gd, x)])
	assert_eq(det_a, det_b, "keyed mkt_showcase stream is bit-identical for same (seed, place, year)")

	# 3. Village Pawn forwards to regional primary great_seat vault; full city Showcase overflows FIFO to vault:pl_city
	var fv := _pavilion_fixture(200000.0, 200000.0)
	var dbv: WorldDB = fv.db
	var cv: Character = fv.c
	var itemsv: ItemFactory = fv.items

	# Village (0 slots) -> forwards to primary regional vault:pl_seat
	var vil_item_id: String = _give(dbv, cv.id, itemsv.storage(3))
	var pv: Dictionary = _MarketPavilion.pawn_item(gd, dbv, cv, "pl_village", vil_item_id, 1210, {"confirmed": true})
	assert_true(bool(pv.ok), "village Pawn succeeded")
	assert_eq(str(pv.dest_bucket), "vault", "village Pawn forwards to vault")
	assert_eq(str(pv.dest_place_id), "pl_seat", "village Pawn destination resolves to regional primary great_seat pl_seat")
	assert_eq(str(dbv.get_record("items", vil_item_id).owner_id), "vault:pl_seat", "village Pawn item owned by vault:pl_seat")

	# Fill city Showcase to max (2/2 slots), then pawn 2 more items -> FIFO overflow into vault:pl_city
	var c_s1: String = _give(dbv, cv.id, itemsv.storage(3))
	var c_s2: String = _give(dbv, cv.id, itemsv.storage(3))
	var c_v1: String = _give(dbv, cv.id, itemsv.storage(4))
	var c_v2: String = _give(dbv, cv.id, itemsv.storage(5))
	assert_eq(str(_MarketPavilion.pawn_item(gd, dbv, cv, "pl_city", c_s1, 1210, {"confirmed": true}).dest_bucket), "showcase", "city slot 1 -> showcase")
	assert_eq(str(_MarketPavilion.pawn_item(gd, dbv, cv, "pl_city", c_s2, 1210, {"confirmed": true}).dest_bucket), "showcase", "city slot 2 -> showcase")
	var ov1: Dictionary = _MarketPavilion.pawn_item(gd, dbv, cv, "pl_city", c_v1, 1210, {"confirmed": true})
	var ov2: Dictionary = _MarketPavilion.pawn_item(gd, dbv, cv, "pl_city", c_v2, 1210, {"confirmed": true})
	assert_eq(str(ov1.dest_bucket), "vault", "full city Showcase overflows item 1 to vault")
	assert_eq(str(ov1.dest_place_id), "pl_city", "full city Showcase overflows to vault:pl_city")
	assert_eq(str(ov2.dest_bucket), "vault", "full city Showcase overflows item 2 to vault")
	var fifo_list: Array = _MarketPavilion.vault_items_fifo(dbv, "pl_city")
	assert_eq(fifo_list.size(), 2, "vault:pl_city holds 2 overflowed items")
	assert_eq(str(fifo_list[0].id), c_v1, "FIFO order preserves first overflowed item at index 0")
	assert_eq(str(fifo_list[1].id), c_v2, "FIFO order preserves second overflowed item at index 1")

	# Edge case: rolled T2 g <= 1 junk pays 0.55x and drops cleanly without entering Showcase or vault
	var junk_art: Dictionary = itemsv.artifact(rng(71), 2, 1, "kim", "phi_kiem")
	var junk_id: String = _give(dbv, cv.id, junk_art)
	var pj: Dictionary = _MarketPavilion.pawn_item(gd, dbv, cv, "pl_seat", junk_id, 1210, {"confirmed": true})
	assert_true(bool(pj.ok), "T2 g <= 1 junk can still be pawned")
	assert_eq(str(pj.dest_bucket), "dropped_junk", "T2 g <= 1 junk dropped cleanly")
	assert_eq(str(dbv.get_record("items", junk_id).owner_id), "", "T2 g <= 1 junk does not enter Showcase or vault")
	assert_eq(int(dbv.get_record("items", junk_id).get("destroyed_year", -1)), 1210, "T2 g <= 1 junk marks destroyed_year == 1210")
	assert_eq(_MarketPavilion.showcase_items(dbv, "pl_seat").size(), 0, "junk absent from Showcase")

	# 4. 2-year expiry: persists at +1 year, expires at +2 years setting destroyed_year = year
	var exp_y1: Array = _MarketPavilion.expire_showcase_and_vault(dbv, "pl_city", 1211, gd)
	assert_eq(exp_y1.size(), 0, "items held 1 year (< 2) do not expire")
	assert_eq(_MarketPavilion.showcase_items(dbv, "pl_city").size(), 2, "Showcase items persist at +1 year")
	assert_eq(_MarketPavilion.vault_items_fifo(dbv, "pl_city").size(), 2, "vault items persist at +1 year")

	var exp_y2: Array = _MarketPavilion.expire_showcase_and_vault(dbv, "pl_city", 1212, gd)
	assert_eq(exp_y2.size(), 4, "all 4 pawned items (2 Showcase + 2 vault) expire at +2 years")
	for eid in [c_s1, c_s2, c_v1, c_v2]:
		var er: Dictionary = dbv.get_record("items", eid)
		assert_eq(int(er.get("destroyed_year", -1)), 1212, "expired item %s marks destroyed_year == 1212" % eid)
		assert_eq(str(er.get("owner_id", "")), "", "expired item %s cleared from showcase/vault owner" % eid)
	assert_eq(_MarketPavilion.showcase_items(dbv, "pl_city").size(), 0, "Showcase empty after 2-year expiry")
	assert_eq(_MarketPavilion.vault_items_fifo(dbv, "pl_city").size(), 0, "vault empty after 2-year expiry")


# --- AC-3: Village vs Great-Seat Structural Contrast, GameSession/GameQuery Purity, & <= 1 ms Budget ---

func test_ac3_village_vs_great_seat_contrast_game_session_and_perf_budget() -> void:
	var gd := _make_small_gd()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var sess := GameSession.new(gd, llm, TestFixtures.tree())
	sess.ratings_background = false
	sess.new_game(20261201, {
		"mode": "roll", "name": "Bảo Giám", "gender": "male", "origin": "tan_tu",
		"playthrough_mode": "one_life",
	})
	sess.pending_event = {}
	# Promote player to Core Formation (realm_index = 2) with plenty of stones
	sess.player.realm_index = 2
	sess.player.stage = 0
	sess.player.linh_thach = 500000
	sess.sync_player()

	# Locate a village market and a great_seat market in the built continent
	var village_id: String = ""
	var great_seat_id: String = ""
	for p in sess.db.all("places"):
		if not bool(p.get("market", false)):
			continue
		var pk: String = str(p.get("kind", ""))
		if pk == "village" and village_id == "":
			village_id = str(p.id)
		elif pk == "great_seat" and great_seat_id == "":
			great_seat_id = str(p.id)
		if village_id != "" and great_seat_id != "":
			break
	assert_true(village_id != "", "found village market in built continent")
	assert_true(great_seat_id != "", "found great_seat market in built continent")

	# Stock both settlements deterministically via the session helper
	sess.player.location_id = village_id
	sess.sync_player()
	sess._ensure_market_and_pavilion(village_id)
	sess.player.location_id = great_seat_id
	sess.sync_player()
	sess._ensure_market_and_pavilion(great_seat_id)

	# Pure-peek bit-identity check for GameQuery.market_view on BOTH settlements
	var snap_before: String = JSON.stringify(sess.to_dict(), "", false, true)
	var rng_state_before: int = sess.rng.state

	var v_view: Dictionary = GameQuery.market_view(sess, village_id)
	var gs_view: Dictionary = GameQuery.market_view(sess, great_seat_id)

	assert_eq(sess.rng.state, rng_state_before, "GameQuery.market_view consumes 0 draws from session.rng")
	assert_eq(JSON.stringify(sess.to_dict(), "", false, true), snap_before, "GameQuery.market_view leaves session.to_dict() bit-identical")

	# Deep-copy check: mutating returned view must not alter WorldDB
	if not Array(gs_view.pavilion.showcase).is_empty():
		var first_sc: Dictionary = gs_view.pavilion.showcase[0]
		var orig_name: String = str(sess.db.get_record("items", str(first_sc.id)).name)
		first_sc["item"]["name"] = "MUTATED_BY_CALLER"
		assert_eq(str(sess.db.get_record("items", str(first_sc.id)).name), orig_name, "GameQuery.market_view returns deep copies")

	# Village structural assertions (AC-MK-14)
	assert_eq(int(v_view.max_tier_consumable), 1, "village max_tier_consumable == 1")
	assert_eq(int(v_view.pavilion.showcase_slot_max), 0, "village has 0 Showcase slot max")
	assert_eq(Array(v_view.pavilion.showcase).size(), 0, "village exposes 0 Showcase items")
	var v_non_raw: int = 0
	var v_forbidden_kinds: int = 0
	for row in Array(v_view.buy):
		if bool(row.is_raw):
			continue
		v_non_raw += 1
		if str(row.kind) in ["artifact_blueprint", "diagram_manual", "talisman_pattern", "storage", "beast_egg", "insect_brood"]:
			v_forbidden_kinds += 1
	assert_true(v_non_raw <= 4, "village exposes <= 4 Tier-1 non-raw items (got %d)" % v_non_raw)
	assert_eq(v_forbidden_kinds, 0, "village exposes 0 blueprints/diagrams/patterns/pouches/eggs/broods")

	# Great-Seat structural assertions (AC-MK-14)
	assert_eq(int(gs_view.max_tier_consumable), 4, "great_seat max_tier_consumable == 4")
	var gs_sc: Array = Array(gs_view.pavilion.showcase)
	assert_true(gs_sc.size() >= 1 and gs_sc.size() <= 4, "great_seat exposes 1-4 Showcase items (got %d)" % gs_sc.size())
	for sc_row in gs_sc:
		var expected_p: int = _MarketAppraisal.showcase_buy_price(gd, sc_row.item)
		assert_eq(int(sc_row.price), expected_p, "Showcase row priced at exact 1.80x V_appraised")
		assert_true(sc_row.breakdown is Dictionary and Array(sc_row.breakdown.get("steps", [])).size() >= 2, "Showcase row carries Breakdown.to_dict()")
	var gs_has_t2_plus: bool = false
	for row in Array(gs_view.buy):
		if str(row.kind) in ["pill", "talisman"] and int(row.tier) >= 2:
			gs_has_t2_plus = true
			break
	assert_true(gs_has_t2_plus, "great_seat exposes >= 1 consumable with tier >= 2 on pinned seed")

	# Across 10 yearly refreshes at great_seat, consumables reach T4
	var reached_t4: bool = false
	for yr_off in range(1, 11):
		sess.market.ensure_stock(sess.rng, great_seat_id, sess.year + yr_off, sess.player.realm_index, sess.player.linh_can, sess.seed_value)
		var v_yr: Dictionary = GameQuery.market_view(sess, great_seat_id)
		for row in Array(v_yr.buy):
			if str(row.kind) in ["pill", "talisman"] and int(row.tier) >= 4:
				reached_t4 = true
				break
		if reached_t4:
			break
	assert_true(reached_t4, "great_seat consumables reach T4 across 10 seeded yearly refreshes")

	# GameSession Look-only lock (_guard_mutating) + live session pawn_item & buy_showcase commits
	var p_item_id: String = _give(sess.db, sess.player.id, sess.items.storage(3))
	var sc_target_id: String = str(gs_sc[0].id)
	sess.pending_event = {"id": "ev_block", "title": "Blocking Modal"}
	var locked_pawn: Dictionary = sess.run(func(): return sess.pawn_item(p_item_id, {"confirmed": true}))
	assert_false(bool(locked_pawn.ok), "pawn_item blocked during pending_event")
	assert_eq(str(locked_pawn.get("reason", "")), "event_waiting", "pawn_item Look-only reason == event_waiting")
	var locked_buy: Dictionary = sess.run(func(): return sess.buy_showcase(sc_target_id, true))
	assert_false(bool(locked_buy.ok), "buy_showcase blocked during pending_event")
	assert_eq(str(locked_buy.get("reason", "")), "event_waiting", "buy_showcase Look-only reason == event_waiting")
	sess.pending_event = {}

	var ok_pawn: Dictionary = sess.run(func(): return sess.pawn_item(p_item_id, {"confirmed": true}))
	assert_true(bool(ok_pawn.ok), "GameSession.pawn_item succeeds when no event waiting: %s" % str(ok_pawn.get("lines", [])))
	var ok_buy: Dictionary = sess.run(func(): return sess.buy_showcase(sc_target_id, true))
	assert_true(bool(ok_buy.ok), "GameSession.buy_showcase succeeds when no event waiting: %s" % str(ok_buy.get("lines", [])))

	# Performance budget: yearly Showcase curation + Pavilion commits <= 1.0 ms per settlement
	# Prime static pools first (cold build happens once per GameData lifetime)
	_MarketPavilion.refresh_showcase(gd, sess.db, great_seat_id, sess.year + 20, sess.seed_value, true)
	var n_bench: int = 20
	var t0: int = Time.get_ticks_usec()
	for bi in n_bench:
		_MarketPavilion.refresh_showcase(gd, sess.db, great_seat_id, sess.year + 30 + bi, sess.seed_value + bi, true)
	var cur_avg_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0 / float(n_bench)
	assert_true(cur_avg_ms <= 1.0, "Pavilion Showcase curation avg %.4f ms <= 1.0 ms" % cur_avg_ms)

	var pf := _pavilion_fixture(500000.0, 500000.0)
	var bench_ids: Array[String] = []
	for bi in n_bench:
		bench_ids.append(_give(pf.db, pf.c.id, pf.items.storage(3)))
	var t1: int = Time.get_ticks_usec()
	for bid in bench_ids:
		_MarketPavilion.pawn_item(gd, pf.db, pf.c, "pl_seat", bid, 1200, {"confirmed": true})
	var pawn_avg_ms: float = float(Time.get_ticks_usec() - t1) / 1000.0 / float(n_bench)
	assert_true(pawn_avg_ms <= 1.0, "Pavilion pawn_item commit avg %.4f ms <= 1.0 ms" % pawn_avg_ms)

	var buy_ids: Array[String] = []
	for bi in n_bench:
		var st_sc: Dictionary = pf.items.storage(3)
		st_sc["owner_id"] = "showcase:pl_seat"
		buy_ids.append(pf.db.add("items", st_sc))
	var t2: int = Time.get_ticks_usec()
	for sid in buy_ids:
		_MarketPavilion.buy_showcase(gd, pf.db, pf.c, "pl_seat", sid, true)
	var buy_avg_ms: float = float(Time.get_ticks_usec() - t2) / 1000.0 / float(n_bench)
	assert_true(buy_avg_ms <= 1.0, "Pavilion buy_showcase commit avg %.4f ms <= 1.0 ms" % buy_avg_ms)

	sess.shutdown()
