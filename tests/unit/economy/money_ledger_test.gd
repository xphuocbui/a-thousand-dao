extends DaoTestSuite
## The money ledger (design/gdd/regional-economy-trade.md rule 5, Formula H, AC-RE-07): linh thạch moves between named
## holders, mines make it and sinks destroy it, and a season's change of M is minted − burned − player_net.


func _fixture() -> Dictionary:
	var db := WorldDB.new()
	db.put("sects", {"id": "s1", "kind": "great", "status": "active", "treasury": 5000.0})
	db.put("sects", {"id": "s2", "kind": "minor", "status": "active", "treasury": 800.0})
	db.put("people", {"id": "p1", "alive": true, "linh_thach": 120.0})
	db.put("people", {"id": "p2", "alive": true, "linh_thach": 0.0})
	var player := TestFixtures.character({"kim": 50})
	player.linh_thach = 300
	return {"db": db, "player": player, "money": MoneyLedger.new(db, player)}


func test_a_transfer_moves_only_what_the_payer_holds() -> void:
	var f := _fixture()
	var money: MoneyLedger = f.money
	assert_eq(money.transfer("npc:p1", "sect:s2", 500.0, "tribute"), 120.0, "p1 holds only 120")
	assert_eq(money.balance("npc:p1"), 0.0, "p1 is empty")
	assert_eq(money.balance("sect:s2"), 920.0, "s2 got the 120")


func test_the_player_moves_whole_stones_and_counts_as_player_net() -> void:
	var f := _fixture()
	var money: MoneyLedger = f.money
	money.open_season()
	assert_eq(money.transfer("sect:s1", "player", 10.7, "stipend"), 10.0, "whole stones to the player")
	assert_eq(f.player.linh_thach, 310, "the purse is a whole number")
	money.burn("player", 4.0, "refine_fuel")
	var chk: Dictionary = money.season_check()
	assert_eq(chk.player_net, 6.0, "10 in, 4 burned from the player's own purse")
	assert_near(chk.gap, 0.0, 1e-6, "M fell by the 10 the player took; the player's burn is outside M")


func test_a_pool_is_created_on_first_use_and_counts_in_m() -> void:
	var f := _fixture()
	var money: MoneyLedger = f.money
	var before: float = money.money_in_world()
	money.mint("pool:s1", 1000.0, "mine")
	assert_eq(money.balance("pool:s1"), 1000.0, "the commons pool holds the mine's share")
	assert_eq(money.money_in_world(), before + 1000.0, "pools are in M")


func test_random_flows_conserve_money_every_season() -> void:
	# property test: any sequence of transfers, mints and burns among the holders keeps ΔM = minted − burned −
	# player_net, and no balance goes below zero
	var f := _fixture()
	var money: MoneyLedger = f.money
	var holders := ["sect:s1", "sect:s2", "npc:p1", "npc:p2", "pool:s1", "stash:s1", "player"]
	var r := rng(20261120)
	for season in 40:
		money.open_season()
		for k in 60:
			var a: String = holders[r.randi() % holders.size()]
			var b: String = holders[r.randi() % holders.size()]
			var n: float = r.randf_range(0.0, 900.0)
			match r.randi() % 4:
				0:
					money.mint(a, n, "mine")
				1:
					money.burn(a, n, "works")
				_:
					money.transfer(a, b, n, "trade")
		var chk: Dictionary = money.season_check()
		assert_near(chk.gap, 0.0, 1e-6, "season %d: ΔM = minted − burned − player_net" % season)
		for h in holders:
			assert_true(money.balance(h) >= 0.0, "season %d: %s never below zero" % [season, h])


func test_the_built_world_starts_with_purses_pools_and_open_books() -> void:
	var gd := game_data()
	var db: WorldDB = cached_world(7)
	var cfg: Dictionary = gd.file("economy").money
	var money := MoneyLedger.new(db)
	var people: Array = db.find("people", func(p): return p.alive and not p.get("is_beast", false))
	for p in people:
		var res: float = float(cfg.reserve_by_realm[int(p.realm_index)])
		var purse: float = float(p.get("linh_thach", -1.0))
		assert_true(purse >= res * float(cfg.purse_start[0]) - 0.01 and purse <= res * float(cfg.purse_start[1]) + 0.01,
			"%s's purse %.2f is within its reserve band" % [p.id, purse])
	var greats: Array = db.find("sects", func(s): return str(s.get("kind", "")) == "great" and str(s.get("status", "")) == "active")
	assert_eq(greats.size(), 7, "seven markets")
	for s in greats:
		assert_eq(money.balance("pool:%s" % s.id), float(cfg.pool_start), "%s's commons pool" % s.id)
	assert_near(money.season_check().gap, 0.0, 1e-6, "the books open at M_0")
	assert_true(money.money_in_world() > 0.0, "M_0 > 0")


func test_player_pay_negative_and_non_finite_never_mints_stones_on_or_off_continent() -> void:
	# Off-continent (no markets in WorldEconomy.TABLE): negative/NaN/INF must return 0 and never credit player.
	var f_off := _fixture()
	var db_off: WorldDB = f_off.db
	var pl_off: Character = f_off.player
	pl_off.linh_thach = 100
	for bad_amt in [-50.0, -0.5, 0.0, NAN, INF, -INF]:
		assert_eq(MoneyLedger.player_pay(db_off, pl_off, "", bad_amt, "fee"), 0, "off-continent sink rejects %s" % str(bad_amt))
		assert_eq(MoneyLedger.player_pay(db_off, pl_off, "sect:s1", bad_amt, "tax"), 0, "off-continent transfer rejects %s" % str(bad_amt))
		assert_eq(pl_off.linh_thach, 100, "off-continent player purse unchanged for %s" % str(bad_amt))

	# On-continent (markets present): negative/NaN/INF must return 0, never credit player, and keep gap == 0.
	var f_on := _fixture()
	var db_on: WorldDB = f_on.db
	var pl_on: Character = f_on.player
	var money_on: MoneyLedger = f_on.money
	db_on.put(WorldEconomy.TABLE, {"id": WorldEconomy.market_id("s1"), "sect_id": "s1"})
	pl_on.linh_thach = 100
	money_on.open_season()
	for bad_amt in [-50.0, -1.0, 0.0, NAN, INF, -INF]:
		assert_eq(MoneyLedger.player_pay(db_on, pl_on, "sect:s1", bad_amt, "tax"), 0, "on-continent transfer rejects %s" % str(bad_amt))
		assert_eq(MoneyLedger.player_pay(db_on, pl_on, "", bad_amt, "sink"), 0, "on-continent sink rejects %s" % str(bad_amt))
		assert_eq(pl_on.linh_thach, 100, "on-continent player purse unchanged for %s" % str(bad_amt))
		assert_near(money_on.balance("sect:s1"), 5000.0, 1e-6, "sect:s1 treasury unchanged for %s" % str(bad_amt))
	var chk: Dictionary = money_on.season_check()
	assert_false(is_nan(float(chk.gap)), "conservation gap is finite")
	assert_near(float(chk.gap), 0.0, 1e-6, "on-continent gap stays 0 after adversarial player_pay")


func test_adversarial_negative_nan_inf_inputs_preserve_conservation() -> void:
	var f := _fixture()
	var db: WorldDB = f.db
	var pl: Character = f.player
	var money: MoneyLedger = f.money
	db.put(WorldEconomy.TABLE, {"id": WorldEconomy.market_id("s1"), "sect_id": "s1"})
	money.open_season()
	var m_before: float = money.money_in_world()
	var p_before: int = pl.linh_thach

	var f_off := _fixture()
	var db_off: WorldDB = f_off.db
	var pl_off: Character = f_off.player
	var p_off_before: int = pl_off.linh_thach

	for bad_amt in [-100.0, -0.01, 0.0, NAN, INF, -INF]:
		assert_eq(MoneyLedger.player_take(db, pl, "sect:s1", bad_amt, "reward"), 0, "on-continent player_take rejects %s" % str(bad_amt))
		assert_eq(MoneyLedger.player_take(db_off, pl_off, "", bad_amt, "loot"), 0, "off-continent player_take rejects %s" % str(bad_amt))
		assert_eq(money.mint("sect:s1", bad_amt, "mine"), 0.0, "mint(sect) rejects %s" % str(bad_amt))
		assert_eq(money.mint("player", bad_amt, "mine"), 0.0, "mint(player) rejects %s" % str(bad_amt))
		assert_eq(money.burn("sect:s1", bad_amt, "sink"), 0.0, "burn(sect) rejects %s" % str(bad_amt))
		assert_eq(money.burn("player", bad_amt, "sink"), 0.0, "burn(player) rejects %s" % str(bad_amt))
		assert_eq(money.transfer("sect:s1", "sect:s2", bad_amt, "trade"), 0.0, "transfer(sect->sect) rejects %s" % str(bad_amt))
		assert_eq(money.transfer("sect:s1", "player", bad_amt, "trade"), 0.0, "transfer(sect->player) rejects %s" % str(bad_amt))
		assert_eq(money.pay_out("sect:s1", [["sect:s2", bad_amt]], "stipend"), 0.0, "pay_out rejects %s" % str(bad_amt))
		assert_eq(money.collect_in([["sect:s2", bad_amt]], "sect:s1", "tax"), 0.0, "collect_in rejects %s" % str(bad_amt))
		assert_eq(money.burn_many([["sect:s2", bad_amt]], "upkeep"), 0.0, "burn_many rejects %s" % str(bad_amt))

	assert_true(is_finite(money.money_in_world()), "money_in_world stays finite")
	assert_near(money.money_in_world(), m_before, 1e-6, "money_in_world unchanged after adversarial inputs")
	assert_eq(pl.linh_thach, p_before, "on-continent player purse unchanged")
	assert_eq(pl_off.linh_thach, p_off_before, "off-continent player purse unchanged")
	var chk: Dictionary = money.season_check()
	assert_true(is_finite(float(chk.gap)), "season_check.gap is finite")
	assert_near(float(chk.gap), 0.0, 1e-6, "ΔM == minted - burned - player_net remains exact")


func test_collect_in_ignores_self_slot_without_inflating_moved_or_balance() -> void:
	var f := _fixture()
	var money: MoneyLedger = f.money
	money.open_season()

	var moved: float = money.collect_in([["sect:s1", 500.0], ["npc:p1", 50.0]], "sect:s1", "tax")
	assert_near(moved, 50.0, 1e-6, "self-slot ignored; moved counts only npc:p1")
	assert_near(money.balance("sect:s1"), 5050.0, 1e-6, "sect:s1 receives only 50 without self-inflation")
	assert_near(money.balance("npc:p1"), 70.0, 1e-6, "npc:p1 debited 50")
	assert_near(float(money.books().get("moved", {}).get("tax", 0.0)), 50.0, 1e-6, "books.moved.tax records 50")
	assert_near(float(money.season_check().gap), 0.0, 1e-6, "collect_in self-slot preserves conservation")


func test_over_burn_clamps_to_available_balance_without_negative_balances() -> void:
	var f := _fixture()
	var pl: Character = f.player
	var money: MoneyLedger = f.money
	money.open_season()

	assert_near(money.burn("sect:s2", 9999.0, "collapse"), 800.0, 1e-6, "sect over-burn clamps to 800")
	assert_eq(money.balance("sect:s2"), 0.0, "sect:s2 clamped at 0.0")
	assert_near(money.burn("player", 999.0, "fine"), 300.0, 1e-6, "player over-burn clamps to 300")
	assert_eq(pl.linh_thach, 0, "player purse clamped at 0")
	assert_near(money.burn_many([["npc:p1", 500.0], ["sect:s2", 100.0]], "decay"), 120.0, 1e-6, "burn_many clamps to available balances")
	assert_eq(money.balance("npc:p1"), 0.0, "npc:p1 clamped at 0.0")
	assert_near(float(money.season_check().gap), 0.0, 1e-6, "over-burn preserves Formula H conservation")
