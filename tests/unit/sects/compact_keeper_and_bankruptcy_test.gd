extends DaoTestSuite
## Verification for Issue A (capacity_mult, collapsing bankruptcy track step-down, strained/collapsing war block,
## compact_keeper doctrine, compact_dues Formula H conservation, compact_enforce peacekeeping war),
## Issue B (special1 supply/demand + ceiling_streak_ex_pill5), and Issue C (T4 auction weights + hoard window guard).

const _WorldSim := preload("res://tools/balance/world_sim.gd")


func _make_sect(
	gd: GameData,
	id: String,
	levels: Dictionary,
	kind: String = "great",
	alignment: String = "trung",
	extra: Dictionary = {}
) -> Dictionary:
	var inv := {}
	for tr in SectEconomy.TRACKS:
		inv[tr] = SectEconomy.total_cost(gd, tr, float(levels.get(tr, 0)))
	var rec := {
		"id": id,
		"name": id,
		"key": id,
		"kind": kind,
		"status": "active",
		"alignment": alignment,
		"levels": levels.duplicate(),
		"invested": inv,
		"dials": {"tax": 2, "expansion": 2, "openness": 2, "war_readiness": 2, "recruitment": 2},
		"attitude": {},
		"grudge": {},
		"relation": {},
		"truce": {},
		"wars": [],
		"treasury": 50000.0,
		"state": "steady",
	}
	for k in extra:
		rec[k] = extra[k]
	return rec


func test_capacity_mult_scales_sect_economy_and_world_builder() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var normal := _make_sect(gd, "s_norm", {"holdings": 6, "institutions": 6, "military": 6, "trade": 6}, "great", "trung", {"capacity_mult": 1.0})
	var big := _make_sect(gd, "s_big", {"holdings": 6, "institutions": 6, "military": 6, "trade": 6}, "great", "trung", {"capacity_mult": 1.5})
	var tiny := _make_sect(gd, "s_tiny", {"holdings": 6, "institutions": 6, "military": 6, "trade": 6}, "great", "trung", {"capacity_mult": 0.0})
	db.put("sects", normal)
	db.put("sects", big)
	db.put("sects", tiny)

	assert_eq(SectEconomy.capacity(gd, db, normal), 400, "capacity_mult 1.0 gives base 400 at Institutions 6")
	assert_eq(SectEconomy.capacity(gd, db, big), 600, "capacity_mult 1.5 gives +50% capacity (600)")
	assert_eq(SectEconomy.capacity(gd, db, tiny), 40, "capacity_mult <= 0.0 clamps to 0.1 (40)")


func test_collapsing_sect_steps_down_highest_track_even_when_upkeep_paid() -> void:
	var gd := game_data()
	var c: Dictionary = gd.file("sects_members").economy
	var unpaid_fall: int = int(c.unpaid_seasons_to_fall)
	var trouble_s: int = int(c.trouble_seasons)

	var db := WorldDB.new()
	var collapsing := _make_sect(gd, "s_col", {"holdings": 8, "institutions": 6, "military": 5, "trade": 5}, "great", "trung", {
		"state": "collapsing",
		"treasury": 100000.0,
	})
	var thriving := _make_sect(gd, "s_thr", {"holdings": 8, "institutions": 6, "military": 5, "trade": 5}, "great", "trung", {
		"state": "thriving",
		"treasury": 100000.0,
	})
	var zero_col := _make_sect(gd, "s_zero", {"holdings": 0, "institutions": 0, "military": 0, "trade": 0}, "great", "trung", {
		"state": "collapsing",
		"treasury": 100000.0,
	})
	db.put("sects", collapsing)
	db.put("sects", thriving)
	db.put("sects", zero_col)
	var money := MoneyLedger.new(db)

	# Season 1..unpaid_fall-1: no drop yet
	for _i in range(unpaid_fall - 1):
		SectEconomy.season(gd, db, money)
		assert_eq(int(collapsing.levels.holdings), 8, "no premature drop before unpaid_seasons_to_fall")
		assert_eq(int(thriving.levels.holdings), 8, "thriving sect unaffected")

	# Season unpaid_fall: highest-invested non-zero track (holdings 8 -> 7) steps down with trouble_seasons
	SectEconomy.season(gd, db, money)
	assert_eq(int(collapsing.levels.holdings), 7, "collapsing sect steps down highest-invested track by 1 level")
	assert_eq(int(collapsing.get("track_trouble", {}).get("holdings", 0)), trouble_s, "dropped track gets trouble_seasons priority")
	assert_eq(int(collapsing.get("unpaid", -1)), 0, "unpaid counter resets after drop")
	assert_eq(int(thriving.levels.holdings), 8, "thriving sect remains completely unaffected")
	assert_eq(int(thriving.get("unpaid", 0)), 0, "thriving sect unpaid stays 0")
	assert_eq(int(zero_col.levels.holdings), 0, "all-zero collapsing sect stays cleanly at 0")


func test_strained_and_collapsing_sects_cannot_declare_offensive_wars() -> void:
	var gd := game_data()
	var regions: Array = gd.file(ContinentData.DATA_FILE).get("regions", [])
	var r0: Dictionary = regions[0]
	var r1: int = int(r0.neighbours[0].region)

	var db := WorldDB.new()
	var a := _make_sect(gd, "s_a", {"military": 6}, "great", "chinh", {
		"dials": {"tax": 2, "expansion": 3, "openness": 2, "war_readiness": 4, "recruitment": 2},
		"relation": {"s_b": "feud"},
		"state": "strained",
	})
	var b := _make_sect(gd, "s_b", {"military": 6}, "great", "ma", {
		"relation": {"s_a": "feud"},
		"state": "steady",
	})
	db.put("sects", a)
	db.put("sects", b)
	db.put("regions", {"id": "r_a", "continent_id": int(r0.id), "holder": "s_a", "name": "R_A"})
	db.put("regions", {"id": "r_b", "continent_id": r1, "holder": "s_b", "name": "R_B"})
	db.put("places", {"id": "pl_b", "region_id": "r_b", "holder": "s_b", "name": "Site_B",
		"site": {"base_output": 1000.0, "last_output": 1000.0, "resource": "linh_thach"}})
	db.put("world", {"id": SectPolitics.WARS, "wars": [], "next": 1})
	SectPolitics._begin(gd, db)

	var st := {"s_a": 30000.0, "s_b": 10000.0}
	var news_str := SectPolitics._declare_wars(gd, db, st, 1200, 0)
	assert_true(news_str.is_empty(), "strained sect cannot declare offensive war")

	a["state"] = "collapsing"
	var news_col := SectPolitics._declare_wars(gd, db, st, 1200, 1)
	assert_true(news_col.is_empty(), "collapsing sect cannot declare offensive war")

	a["state"] = "steady"
	var news_ok := SectPolitics._declare_wars(gd, db, st, 1200, 2)
	assert_false(news_ok.is_empty(), "steady sect declares offensive war normally")
	assert_true(float(a.get("compact_breach", 0.0)) > 0.0, "declaring conquest war on weaker great sect records compact_breach")


func test_compact_keeper_doctrine_caps_expansion_blocks_conquest_and_calms_drift() -> void:
	var gd := game_data()
	var ck_cfg: Dictionary = gd.file("sects_members").politics.compact_keeper
	var regions: Array = gd.file(ContinentData.DATA_FILE).get("regions", [])
	var r0: Dictionary = regions[0]
	var r1: int = int(r0.neighbours[0].region)

	var db := WorldDB.new()
	var keeper := _make_sect(gd, "s_ck", {"military": 8}, "great", "trung", {
		"doctrine": "compact_keeper",
		"state": "thriving",
		"dials": {"tax": 2, "expansion": 2, "openness": 2, "war_readiness": 4, "recruitment": 2},
		"relation": {"s_o": "feud"},
		"attitude": {"s_o": 0.0},
	})
	var other := _make_sect(gd, "s_o", {"military": 4}, "great", "ma", {
		"state": "steady",
		"relation": {"s_ck": "feud"},
		"attitude": {"s_ck": 0.0},
	})
	db.put("sects", keeper)
	db.put("sects", other)
	db.put("regions", {"id": "r_a", "continent_id": int(r0.id), "holder": "s_ck", "name": "R_A"})
	db.put("regions", {"id": "r_b", "continent_id": r1, "holder": "s_o", "name": "R_B"})
	db.put("places", {"id": "pl_b", "region_id": "r_b", "holder": "s_o", "name": "Site_B",
		"site": {"base_output": 5000.0, "last_output": 5000.0, "resource": "linh_thach"}})
	db.put("world", {"id": SectPolitics.WARS, "wars": [], "next": 1})
	SectPolitics._begin(gd, db)

	# 1. Thriving compact_keeper next to weaker rival stays at expansion <= expansion_max
	SectPolitics._set_dials(gd, db, {"s_ck": 40000.0, "s_o": 5000.0})
	assert_true(int(keeper.dials.expansion) <= int(ck_cfg.expansion_max), "compact_keeper expansion capped at <= expansion_max")

	# 2. Never declares normal conquest feud war
	var news := SectPolitics._declare_wars(gd, db, {"s_ck": 40000.0, "s_o": 5000.0}, 1200, 0)
	assert_true(news.is_empty(), "compact_keeper never declares normal land-grab feud war")
	assert_true(Array(db.get_record("world", SectPolitics.WARS).wars).is_empty(), "no conquest war started")

	# 3. Hostile attitude drift slowed by peacekeeper_hostile_mult (parity across native & GDScript)
	keeper.grudge["s_o"] = -80.0
	var prev_force: bool = WorldSimBackend.force_gdscript
	WorldSimBackend.force_gdscript = false
	keeper.attitude["s_o"] = 0.0
	SectPolitics._attitudes(gd, db, {"s_ck": 40000.0, "s_o": 5000.0}, 1200, 1)
	var att_native: float = float(keeper.attitude["s_o"])

	WorldSimBackend.force_gdscript = true
	keeper.attitude["s_o"] = 0.0
	SectPolitics._attitudes(gd, db, {"s_ck": 40000.0, "s_o": 5000.0}, 1200, 1)
	var att_gd: float = float(keeper.attitude["s_o"])
	WorldSimBackend.force_gdscript = prev_force

	assert_near(att_native, att_gd, 1e-9, "compact_keeper hostile drift matches bit-for-bit across native and GDScript")
	# Compare against non-keeper with identical grudge: keeper drifts more calmly (less negative)
	var normal_s := _make_sect(gd, "s_ck", {"military": 8}, "great", "trung", {
		"attitude": {"s_o": 0.0}, "grudge": {"s_o": -80.0}, "relation": {"s_o": "peace"},
	})
	var db_n := WorldDB.new()
	db_n.put("sects", normal_s)
	db_n.put("sects", _make_sect(gd, "s_o", {"military": 4}, "great", "ma", {"attitude": {"s_ck": 0.0}}))
	SectPolitics._begin(gd, db_n)
	SectPolitics._attitudes(gd, db_n, {"s_ck": 40000.0, "s_o": 5000.0}, 1200, 1)
	var att_norm: float = float(db_n.get_record("sects", "s_ck").attitude["s_o"])
	assert_true(absf(att_gd) <= absf(att_norm), "peacekeeper_hostile_mult yields calmer negative drift")


func test_compact_dues_transfers_conserve_money_under_formula_h() -> void:
	var gd := game_data()
	var rate: float = float(gd.file("sects_members").politics.compact_keeper.compact_dues_rate)
	var db := WorldDB.new()
	var keeper := _make_sect(gd, "s_ck", {"holdings": 8}, "great", "trung", {
		"doctrine": "compact_keeper", "treasury": 10000.0, "gross_income": 5000.0,
	})
	var peaceful := _make_sect(gd, "s_ok", {"holdings": 6}, "great", "chinh", {
		"treasury": 20000.0, "gross_income": 10000.0, "state": "steady", "relation": {"s_ck": "peace"},
	})
	var tight := _make_sect(gd, "s_tight", {"holdings": 6}, "great", "chinh", {
		"treasury": 1150.0, "gross_income": 10000.0, "state": "steady", "relation": {"s_ck": "peace"},
	})
	var hostile := _make_sect(gd, "s_feud", {"holdings": 6}, "great", "ma", {
		"treasury": 20000.0, "gross_income": 10000.0, "state": "steady", "relation": {"s_ck": "feud"},
	})
	var collapsing := _make_sect(gd, "s_col", {"holdings": 6}, "great", "trung", {
		"treasury": 20000.0, "gross_income": 10000.0, "state": "collapsing", "relation": {"s_ck": "peace"},
	})
	for s in [keeper, peaceful, tight, hostile, collapsing]:
		db.put("sects", s)
	db.put(MoneyLedger.TABLE, {"id": "m_stipends", "by_sect": {
		"s_ck": 1000.0, "s_ok": 1000.0, "s_tight": 1000.0, "s_feud": 1000.0, "s_col": 1000.0,
	}})

	var money := MoneyLedger.new(db)
	money.open_season()
	var m_before: float = money.money_in_world()

	var moved: float = WorldMoney.compact_dues(gd, db, money)
	var want_ok: float = rate * 10000.0
	var want_tight: float = 150.0   # treasury 1150 - stipend reserve 1000 = 150 cap
	assert_near(moved, want_ok + want_tight, 1e-6, "only peaceful non-collapsing sects pay, capped above stipend reserve")
	assert_near(float(peaceful.treasury), 20000.0 - want_ok, 1e-6, "peaceful sect paid rate * gross")
	assert_near(float(tight.treasury), 1000.0, 1e-6, "tight sect never drained below stipend reserve")
	assert_near(float(hostile.treasury), 20000.0, 1e-6, "feud sect paid 0 dues")
	assert_near(float(collapsing.treasury), 20000.0, 1e-6, "collapsing sect paid 0 dues")
	assert_near(float(keeper.treasury), 10000.0 + moved, 1e-6, "keeper received all dues")
	assert_near(money.money_in_world(), m_before, 1e-9, "total money M strictly unchanged")
	assert_near(float(money.season_check().gap), 0.0, 1e-9, "Formula H conservation |gap| == 0")


func test_compact_enforce_war_takes_zero_land_imposes_truce_fine_and_keeps_military() -> void:
	var gd := game_data()
	var ck_cfg: Dictionary = gd.file("sects_members").politics.compact_keeper
	var c_pol: Dictionary = gd.file("sects_members").politics
	var db := WorldDB.new()
	var keeper := _make_sect(gd, "s_ck", {"holdings": 8, "institutions": 8, "military": 8, "trade": 8}, "great", "trung", {
		"name": "Thiên Xu Tông", "doctrine": "compact_keeper", "state": "thriving", "treasury": 50000.0,
	})
	var aggr := _make_sect(gd, "s_agg", {"holdings": 6, "institutions": 6, "military": 6, "trade": 6}, "great", "ma", {
		"name": "Huyết Sát Tông", "state": "steady", "treasury": 40000.0,
		"compact_breach": float(ck_cfg.compact_intervene_breach) + 0.5,
		"wars": ["s_vic"], "relation": {"s_vic": "war"},
	})
	var victim := _make_sect(gd, "s_vic", {"holdings": 4, "institutions": 4, "military": 4, "trade": 4}, "great", "chinh", {
		"name": "Thanh Vân Môn", "state": "steady", "treasury": 10000.0,
		"wars": ["s_agg"], "relation": {"s_agg": "war"},
	})
	for s in [keeper, aggr, victim]:
		db.put("sects", s)
	db.put("regions", {"id": "r_agg", "continent_id": 1, "holder": "s_agg", "name": "Vùng Agg"})
	db.put("places", {"id": "pl_agg", "region_id": "r_agg", "holder": "s_agg", "name": "Mỏ Agg"})
	db.put("markets", {"id": "mk_ck", "sect_id": "s_ck", "pool": 10000.0})
	db.put("markets", {"id": "mk_agg", "sect_id": "s_agg", "pool": 10000.0})
	db.put(MoneyLedger.TABLE, {"id": "m_stipends", "by_sect": {"s_ck": 0.0, "s_agg": 0.0, "s_vic": 0.0}})
	var active_conq := {
		"id": "war1", "a": "s_agg", "d": "s_vic",
		"goal": {"kind": "site", "id": "pl_vic", "name": "Mỏ Vic", "threshold": 30},
		"ws": 20, "w_a": 0.0, "w_d": 0.0, "seasons": 2, "began": [1200, 0],
	}
	db.put("world", {"id": SectPolitics.WARS, "wars": [active_conq], "next": 2})
	SectPolitics._begin(gd, db)

	# 1. Keeper declares compact_enforce war against aggressor with >= compact_intervene_odds strength
	var st := {"s_ck": 30000.0, "s_agg": 15000.0, "s_vic": 6000.0}
	var decl_news := SectPolitics._declare_wars(gd, db, st, 1200, 2)
	assert_false(decl_news.is_empty(), "compact_keeper declares compact_enforce war")
	var wars_arr: Array = db.get_record("world", SectPolitics.WARS).wars
	assert_eq(wars_arr.size(), 2, "compact_enforce war added alongside aggressor's active war")
	var enf_war: Dictionary = wars_arr[1]
	assert_eq(str(enf_war.goal.kind), "compact_enforce", "war goal kind is compact_enforce")

	# 2. Periodic military_drop_every attrition does NOT lower compact_keeper's military level
	var money := MoneyLedger.new(db)
	money.open_season()
	enf_war["seasons"] = int(c_pol.military_drop_every) - 1
	SectPolitics._resolve_wars(gd, db, money, st, 1200, 3, "ck_seed")
	assert_eq(int(keeper.levels.military), 8, "compact_keeper does not lose military level from peacekeeping attrition")
	assert_near(float(money.season_check().gap), 0.0, 1e-6, "Formula H gap stays 0 during war tick")

	# 3. Keeper wins compact_enforce war -> zero land taken, forced truce on aggressor's offensive war, fine paid, breach reset
	var m_pre_win: float = money.money_in_world()
	var agg_tr_before: float = float(aggr.treasury)
	var ck_tr_before: float = float(keeper.treasury)
	enf_war["ws"] = int(enf_war.goal.threshold)
	var win_news := SectPolitics._conclude(gd, db, money, enf_war, keeper, aggr, "won", 1201, 0)
	assert_false(win_news.is_empty(), "compact_enforce victory logs events")
	assert_eq(str(db.get_record("regions", "r_agg").holder), "s_agg", "aggressor keeps its region (zero land taken)")
	assert_eq(str(db.get_record("places", "pl_agg").holder), "s_agg", "aggressor keeps its site (zero land taken)")
	assert_eq(str(aggr.relation.get("s_vic", "")), "truce", "aggressor forced into immediate truce with victim")
	assert_false(Array(aggr.wars).has("s_vic"), "victim war removed from aggressor.wars")
	assert_false(Array(victim.wars).has("s_agg"), "aggressor removed from victim.wars")
	assert_true(Array(db.get_record("world", SectPolitics.WARS).wars).filter(func(x): return str(x.id) == "war1").is_empty(),
		"aggressor offensive conquest war removed from w_wars")
	var expected_fine: float = agg_tr_before * float(ck_cfg.compact_fine_share)
	assert_near(float(aggr.treasury), agg_tr_before - expected_fine, 1e-6, "aggressor paid compact_fine_share")
	assert_near(float(keeper.treasury), ck_tr_before + expected_fine, 1e-6, "compact_keeper received compact_fine")
	assert_near(float(aggr.get("compact_breach", -1.0)), 0.0, 1e-9, "aggressor compact_breach reset to 0")
	assert_near(money.money_in_world(), m_pre_win, 1e-9, "compact_fine conserves M exactly")
	assert_near(float(money.season_check().gap), 0.0, 1e-9, "Formula H |gap| == 0 after compact_fine")
	var win_ev: Dictionary = db.get_record("events", str(win_news[-1]))
	assert_false(str(win_ev.get("text", "")).contains("đoạt"), "compact_enforce event does not claim land seizure")


func test_economy_tuning_and_world_sim_reporting_guards() -> void:
	var gd := game_data()
	var bmix: Dictionary = gd.file("economy").classes.bmix
	assert_near(float(bmix.special), 0.08, 1e-9, "bmix.special tuned to 0.08")
	assert_near(float(bmix.herb), 0.44, 1e-9, "bmix.herb tuned to 0.44")
	assert_near(float(bmix.beast), 0.15, 1e-9, "bmix.beast tuned to 0.15")
	var bsum: float = 0.0
	for k in bmix:
		bsum += float(bmix[k])
	assert_near(bsum, 1.0, 1e-9, "bmix sums to exact 1.00")

	var aw: Dictionary = gd.file("economy").auction.house_category_weights
	assert_eq(int(aw.artifact), 34, "auction artifact weight tuned to 34")
	assert_eq(int(aw.storage), 21, "auction storage weight tuned to 21")
	var asum: int = 0
	for k in aw:
		asum += int(aw[k])
	assert_eq(asum, 100, "auction.house_category_weights preserves sum 100")

	assert_near(float(gd.file("map_resources").kind_value_mult.special), 0.42, 1e-9, "map_resources kind_value_mult.special calibrated to 0.42")

	# Verify ceiling_streak_ex_pill5 separates pill5 from general ceilings
	var db := WorldDB.new()
	db.put(WorldEconomy.TABLE, {
		"id": "mk:s1",
		"classes": {"special1": {"kind": "special", "p": 2.5}},
		"crafted": {"pill5": {"kind": "pill", "p": 1.8}},
	})
	var pmax := {"special": 2.5, "pill": 1.8}
	var streaks := {}
	var r1: Dictionary = _WorldSim._update_ceiling_streaks(db, pmax, streaks)
	assert_eq(int(r1.max_all), 1)
	assert_eq(int(r1.max_ex_pill5), 1)
	# Drop special1 below ceiling while pill5 stays pinned
	db.get_record(WorldEconomy.TABLE, "mk:s1").classes.special1.p = 1.2
	var r2: Dictionary = _WorldSim._update_ceiling_streaks(db, pmax, streaks)
	assert_eq(int(r2.max_all), 2, "pill5 keeps overall streak advancing")
	assert_eq(str(r2.culprit_all), "mk:s1|pill5", "overall culprit reports market|band")
	assert_eq(int(r2.max_ex_pill5), 0, "ex_pill5 clears once special1 drops below ceiling")

	# Verify _flush_hoard_window ignores draining treasuries while flagging real hoarders
	var cal_acc := {
		"w20_len": 20,
		"w20_excess": {"s_drain_net": 200000.0, "s_drain_tr": 200000.0, "s_hoard": 500000.0},
		"w20_net": {"s_drain_net": -1000.0, "s_drain_tr": 5000.0, "s_hoard": 2000.0},
		"w20_r": {"s_drain_net": 10000.0, "s_drain_tr": 10000.0, "s_hoard": 10000.0},
		"w20_n": {"s_drain_net": 20, "s_drain_tr": 20, "s_hoard": 20},
		"w20_tr_start": {"s_drain_net": 50000.0, "s_drain_tr": 50000.0, "s_hoard": 40000.0},
		"w20_tr_end": {"s_drain_net": 45000.0, "s_drain_tr": 48000.0, "s_hoard": 60000.0},
		"hoard_max_ratio": 0.0,
		"hoard_violations": 0,
		"hoard_windows_checked": 0,
	}
	_WorldSim._flush_hoard_window(gd, cal_acc)
	assert_eq(int(cal_acc.hoard_windows_checked), 3, "all 3 sect windows accounted for")
	assert_eq(int(cal_acc.hoard_violations), 1, "only accumulating hoarder flagged; draining treasuries skipped")
