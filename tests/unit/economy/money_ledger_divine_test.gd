extends DaoTestSuite
## Story 2.0 AC-OG-10: MoneyLedger `"divine"` mint/burn clamps (0..1,000,000), fractional 0.75 drain,
## non-finite & negative rejection, zero no-op, MoneyLedger.PLAYER routing via ephemeral
## `MoneyLedger.new(s.db, s.player)`, delta conservation `|gap_w| < 1e-5` inside intervention windows
## (with pre-existing season books, pre-tick worlds, and marketless worlds), after save/reload, and
## across 20 follow-up ticks with unrelated burns & player transfers.


func _make_market_db(include_market: bool = true) -> Dictionary:
	var db := WorldDB.new()
	var s1: String = db.add("sects", {"name": "Thanh Vân Tông", "kind": "great", "status": "active", "treasury": 25000.0})
	var p1: String = db.add("people", {"name": "Đệ Tử Giáp", "alive": true, "is_player": false, "linh_thach": 100.75})
	var p2: String = db.add("people", {"name": "Đệ Tử Ất", "alive": true, "is_player": false, "linh_thach": 2000000.0})
	var p3: String = db.add("people", {"name": "Đệ Tử Bính", "alive": true, "is_player": false, "linh_thach": 0.75})
	if include_market:
		db.put(WorldEconomy.TABLE, {"id": "mk_1", "sect_id": s1, "region_id": "r1"})
	var pl := Character.new()
	pl.id = "pl_1"
	pl.name = "Hàn Lập"
	pl.is_player = true
	pl.alive = true
	pl.linh_thach = 500
	db.put("people", {"id": pl.id, "name": pl.name, "alive": true, "is_player": true, "linh_thach": 0.0})
	return {"db": db, "s1": s1, "p1": p1, "p2": p2, "p3": p3, "player": pl}


func test_divine_mint_burn_bounds_fractional_and_rejections() -> void:
	var fx: Dictionary = _make_market_db(true)
	var db: WorldDB = fx.db
	var pl: Character = fx.player
	var p1: String = fx.p1
	var p2: String = fx.p2
	var p3: String = fx.p3
	var s1: String = fx.s1

	var ledger := MoneyLedger.new(db, pl)
	var win: Dictionary = ledger.begin_intervention_window()
	assert_true(bool(win.market_enabled), "market-enabled world opens delta window")

	# 1. Non-finite (NAN, INF, -INF), negative, and zero inputs are clean no-ops returning 0.0.
	for bad_amt in [NAN, INF, -INF, -1.0, -50000.0, 0.0]:
		assert_near(ledger.mint("npc:" + p1, bad_amt, "divine"), 0.0, 1e-12, "mint rejects bad amt %s" % str(bad_amt))
		assert_near(ledger.burn("npc:" + p1, bad_amt, "divine"), 0.0, 1e-12, "burn rejects bad amt %s" % str(bad_amt))
		assert_near(ledger.mint(MoneyLedger.PLAYER, bad_amt, "divine"), 0.0, 1e-12, "player mint rejects %s" % str(bad_amt))
		assert_near(ledger.burn(MoneyLedger.PLAYER, bad_amt, "divine"), 0.0, 1e-12, "player burn rejects %s" % str(bad_amt))
	assert_near(ledger.balance("npc:" + p1), 100.75, 1e-9, "p1 unchanged after rejected ops")
	assert_eq(pl.linh_thach, 500, "player purse unchanged after rejected ops")

	# 2. Hard per-op bounds [0..1,000,000] on divine mint & burn.
	var minted_cap: float = ledger.mint("sect:" + s1, 2500000.0, "divine")
	assert_near(minted_cap, 1000000.0, 1e-9, "divine mint clamped to 1,000,000")
	assert_near(ledger.balance("sect:" + s1), 1025000.0, 1e-9, "sect treasury reflects clamped 1,000,000 mint")

	var burned_cap: float = ledger.burn("npc:" + p2, 1750000.0, "divine")
	assert_near(burned_cap, 1000000.0, 1e-9, "divine burn clamped to 1,000,000")
	assert_near(ledger.balance("npc:" + p2), 1000000.0, 1e-9, "p2 reflects clamped 1,000,000 burn")

	# 3. Fractional 0.75 drain clamps cleanly to available balance without going negative.
	var drained_frac: float = ledger.burn("npc:" + p3, 10.0, "divine")
	assert_near(drained_frac, 0.75, 1e-9, "fractional 0.75 purse drains cleanly returning 0.75")
	assert_near(ledger.balance("npc:" + p3), 0.0, 1e-9, "p3 purse is exact 0.0 after fractional drain")

	# 4. Player routing via MoneyLedger.PLAYER (whole stones; player_net tracked; M unchanged).
	var pl_mint: float = ledger.mint(MoneyLedger.PLAYER, 1500000.0, "divine")
	assert_near(pl_mint, 1000000.0, 1e-9, "player divine mint clamped to 1,000,000")
	assert_eq(pl.linh_thach, 1000500, "player purse received 1,000,000")
	var pl_burn: float = ledger.burn(MoneyLedger.PLAYER, 250.9, "divine")
	assert_near(pl_burn, 250.0, 1e-9, "player divine burn moves whole stones only")
	assert_eq(pl.linh_thach, 1000250, "player purse decremented by 250")

	# 5. Null-player guard on MoneyLedger.PLAYER prevents ghost booking.
	var detached_ledger := MoneyLedger.new(db, null)
	assert_near(detached_ledger.mint(MoneyLedger.PLAYER, 500.0, "divine"), 0.0, 1e-12, "null player mint is no-op")
	assert_near(detached_ledger.burn(MoneyLedger.PLAYER, 500.0, "divine"), 0.0, 1e-12, "null player burn is no-op")

	var chk: Dictionary = ledger.check_intervention_window(win)
	assert_true(bool(chk.ok), "delta window conserved across bounds, fractional drain, and player ops")
	assert_true(bool(chk.market_enabled), "window reports market_enabled")
	assert_true(absf(float(chk.gap_w)) < 1e-5, "|gap_w| < 1e-5 (got %g)" % float(chk.gap_w))
	assert_true(absf(float(ledger.season_check().gap)) < 1e-5, "season_check gap < 1e-5 on pre-tick initialized world")


func test_intervention_window_preexisting_books_and_marketless_guard() -> void:
	# 1. Pre-existing season books ("mine", "works", player transfer) stay intact across delta window.
	var fx: Dictionary = _make_market_db(true)
	var db: WorldDB = fx.db
	var pl: Character = fx.player
	var s1: String = fx.s1
	var p1: String = fx.p1

	var season_ledger := MoneyLedger.new(db, pl)
	season_ledger.open_season()
	season_ledger.mint("sect:" + s1, 4200.0, "mine")
	season_ledger.burn("npc:" + p1, 20.0, "works")
	season_ledger.transfer("sect:" + s1, MoneyLedger.PLAYER, 300.0, "mission")
	assert_true(absf(float(season_ledger.season_check().gap)) < 1e-5, "pre-window season check clean")

	# Ephemeral MoneyLedger opens window without clobbering pre-existing season books.
	var ephemeral := MoneyLedger.new(db, pl)
	var win: Dictionary = ephemeral.begin_intervention_window()
	assert_true(bool(win.market_enabled), "window enabled")
	assert_near(float(win.minted_sum), 4200.0, 1e-6, "snapshot preserves pre-existing mine faucet")
	assert_near(float(win.burned_sum), 20.0, 1e-6, "snapshot preserves pre-existing works sink")
	assert_near(float(win.player_net), 300.0, 1e-6, "snapshot preserves pre-existing player_net")

	# Apply divine mint + burn via another ephemeral ledger instance.
	MoneyLedger.new(db, pl).mint("npc:" + p1, 1234.5, "divine")
	MoneyLedger.new(db, pl).burn("npc:" + p1, 0.75, "divine")
	MoneyLedger.new(db, pl).mint(MoneyLedger.PLAYER, 77.0, "divine")

	var chk: Dictionary = ephemeral.check_intervention_window(win)
	assert_true(bool(chk.ok), "delta conservation holds atop pre-existing season books")
	assert_true(absf(float(chk.gap_w)) < 1e-5, "|gap_w| < 1e-5 (got %g)" % float(chk.gap_w))
	assert_near(float(chk.dm), 1233.75, 1e-6, "dm reflects NPC +1234.5 - 0.75 (player mint excluded from M)")
	assert_near(float(chk.d_mint), 1311.5, 1e-6, "d_mint reflects NPC + player divine mints")
	assert_near(float(chk.d_burn), 0.75, 1e-6, "d_burn reflects 0.75 fractional burn")
	assert_near(float(chk.d_pnet), 77.0, 1e-6, "d_pnet reflects player divine mint")

	var b: Dictionary = ephemeral.books()
	assert_near(float(b.minted.get("mine", 0.0)), 4200.0, 1e-6, "pre-existing mine books preserved")
	assert_near(float(b.burned.get("works", 0.0)), 20.0, 1e-6, "pre-existing works books preserved")
	assert_near(float(b.minted.get("divine", 0.0)), 1311.5, 1e-6, "divine faucet booked under minted.divine")
	assert_near(float(b.burned.get("divine", 0.0)), 0.75, 1e-6, "divine sink booked under burned.divine")
	assert_true(absf(float(ephemeral.season_check().gap)) < 1e-5, "cumulative season_check gap remains < 1e-5")

	# 2. Marketless world guard (`db.count(WorldEconomy.TABLE) == 0`).
	var ml: Dictionary = _make_market_db(false)
	var ml_ledger := MoneyLedger.new(ml.db, ml.player)
	var ml_win: Dictionary = ml_ledger.begin_intervention_window()
	assert_false(bool(ml_win.get("market_enabled", true)), "marketless world returns market_enabled=false")
	var ml_chk: Dictionary = ml_ledger.check_intervention_window(ml_win)
	assert_true(bool(ml_chk.ok), "marketless check_intervention_window returns ok=true")
	assert_false(bool(ml_chk.market_enabled), "marketless check reports market_enabled=false")
	assert_near(float(ml_chk.gap_w), 0.0, 1e-12, "marketless gap_w == 0.0")


func test_divine_conservation_across_save_reload_and_20_follow_up_ticks() -> void:
	var gd := game_data()
	var s := TestFixtures.cached_session(20261215, {
		"mode": "roll",
		"name": "Hàn Thiên",
		"gender": "male",
		"origin": "tan_tu",
		"ratings": false,
	}, gd)
	assert_true(s.db.count(WorldEconomy.TABLE) > 0, "live session has markets enabled")

	# Pick one living non-player NPC and one active sect.
	var target_npc: String = ""
	for raw_p in s.db.living_raw():
		if raw_p is Dictionary and not bool((raw_p as Dictionary).get("is_player", false)) and not bool((raw_p as Dictionary).get("is_beast", false)):
			target_npc = str((raw_p as Dictionary).get("id", ""))
			break
	var target_sect: String = ""
	for raw_s in s.db.all("sects"):
		if raw_s is Dictionary and str((raw_s as Dictionary).get("status", "active")) == "active":
			target_sect = str((raw_s as Dictionary).get("id", ""))
			break
	assert_true(target_npc != "" and target_sect != "", "found live NPC and sect targets")

	# 1. Pre-tick intervention window on fresh Y1200 session via ephemeral MoneyLedger.new(s.db, s.player).
	var l0 := MoneyLedger.new(s.db, s.player)
	var w0: Dictionary = l0.begin_intervention_window()
	assert_true(bool(w0.market_enabled), "live session window enabled")
	l0.mint("npc:" + target_npc, 2500.75, "divine")
	l0.burn("npc:" + target_npc, 0.75, "divine")
	l0.mint("sect:" + target_sect, 10000.0, "divine")
	l0.mint(MoneyLedger.PLAYER, 500.0, "divine")
	l0.burn(MoneyLedger.PLAYER, 125.0, "divine")
	var c0: Dictionary = l0.check_intervention_window(w0)
	assert_true(bool(c0.ok) and absf(float(c0.gap_w)) < 1e-5, "pre-tick live window |gap_w| < 1e-5 (got %g)" % float(c0.gap_w))

	# 2. Save & reload round-trip preserves exact conservation.
	var snap: Dictionary = s.to_dict()
	var s2 := GameSession.new(gd, null, TestFixtures.tree())
	var load_res: Dictionary = s2.load_dict(snap)
	assert_true(bool(load_res.get("ok", false)), "reloaded session cleanly: %s" % str(load_res))
	var l_post := MoneyLedger.new(s2.db, s2.player)
	assert_true(absf(float(l_post.season_check().gap)) < 1e-5, "reloaded season_check |gap| < 1e-5")

	var w_post: Dictionary = l_post.begin_intervention_window()
	l_post.mint("npc:" + target_npc, 750.0, "divine")
	l_post.mint(MoneyLedger.PLAYER, 200.0, "divine")
	var c_post: Dictionary = l_post.check_intervention_window(w_post)
	assert_true(bool(c_post.ok) and absf(float(c_post.gap_w)) < 1e-5, "post-reload window |gap_w| < 1e-5 (got %g)" % float(c_post.gap_w))

	# 3. 20 follow-up ticks mixing divine mints/drains, fractional 0.75 drains, unrelated burns, and player transfers.
	for i in 20:
		# Advance one world tick via WorldTicker (keeps player alive/clean regardless of mortal events).
		s2.season += 1
		if s2.season >= 4:
			s2.season = 0
			s2.year += 1
		s2.ticker.tick(s2.rng, s2.year, s2.season)
		var tick_chk: Dictionary = MoneyLedger.new(s2.db, s2.player).season_check()
		assert_true(
			absf(float(tick_chk.gap)) < 1e-5,
			"tick %d: post-tick season_check |gap| < 1e-5 (got %g)" % [i, float(tick_chk.gap)]
		)

		# Intervene between ticks inside a delta conservation window.
		var live_npc: String = target_npc
		if not bool(s2.db.peek_record("people", live_npc).get("alive", false)):
			for raw_p in s2.db.living_raw():
				if raw_p is Dictionary and not bool((raw_p as Dictionary).get("is_player", false)) and not bool((raw_p as Dictionary).get("is_beast", false)):
					live_npc = str((raw_p as Dictionary).get("id", ""))
					break
		var li := MoneyLedger.new(s2.db, s2.player)
		var wi: Dictionary = li.begin_intervention_window()
		li.mint("npc:" + live_npc, 100.75, "divine")
		li.burn("npc:" + live_npc, 0.75, "divine")
		li.burn("sect:" + target_sect, 50.0, "works")
		if (i % 2) == 0:
			li.transfer("sect:" + target_sect, MoneyLedger.PLAYER, 25.0, "mission")
			li.mint(MoneyLedger.PLAYER, 40.0, "divine")
		else:
			li.transfer(MoneyLedger.PLAYER, "sect:" + target_sect, 15.0, "fee")
			li.burn(MoneyLedger.PLAYER, 10.0, "divine")
		var ci: Dictionary = li.check_intervention_window(wi)
		assert_true(
			bool(ci.ok) and absf(float(ci.gap_w)) < 1e-5,
			"tick %d: between-tick window |gap_w| < 1e-5 (got %g)" % [i, float(ci.gap_w)]
		)
		var after_chk: Dictionary = li.season_check()
		assert_true(
			absf(float(after_chk.gap)) < 1e-5,
			"tick %d: cumulative season_check |gap| < 1e-5 (got %g)" % [i, float(after_chk.gap)]
		)
	s2.shutdown()
