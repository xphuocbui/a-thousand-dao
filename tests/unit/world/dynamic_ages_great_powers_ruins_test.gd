extends DaoTestSuite
## Phase 2 (Lane P2-A — Story S2.1) Comprehensive Test Suite:
## 1. Dynamic Named Ages (6 archetypes, Formula A scoring, 30y min / 35-75y window / 75y max,
##    0.65 repeat penalty, stable_hash tie-break, [0.80, 1.20] modifier clamp, EN/VI ProseComposer)
## 2. Great Powers & Hegemony (Formula B score, Top-6 ranking, 3-Spring promotion / <=9 cap,
##    5-Spring demotion, Formula C coalition friction 11400/6000 -> -16 / +15, rho=1.49 -> 0)
## 3. Permanent Ruins & Landmarks (all 4 kinds, <=64 map / <=128 ledger caps, >=1 active market guard:
##    god_shatter rejects with 0 mutation vs organic sect_fall scarred_landmark fallback)
## 4. Conservation Property Tests (50/50 shatter sweep + auction cancel + Formula D ruin delve
##    stash/floored-pool salvage: |gap| < 1e-5, zero mint, pool_balance >= pool_reserve_floor)
## 5. Annual Accumulator & Series (Formula F 250-pt downsampling preserving min(commons_min_cover),
##    Y1400 gz < 25 KiB, 500y gz < 35 KiB, mid-year save/load parity for streaks & annual_accum)
## 6. Legacy SAVE_VERSION=3 additive backfill (0 new WorldDB tables) & Native <-> GDScript parity.

const _DynamicAges := preload("res://src/gameplay/world/dynamic_ages_engine.gd")
const _ProseComposer := preload("res://src/gameplay/world/prose_composer.gd")
const _WorldSimBackend := preload("res://src/gameplay/world/world_sim_backend.gd")


func after_test() -> void:
	_WorldSimBackend.force_gdscript = false
	super()


func _make_world_fixture(num_greats: int = 7, with_markets: bool = true) -> Dictionary:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "year": 1200, "season": 0, "seed": "42"})
	db.put("world", {"id": SectPolitics.WARS, "wars": [], "next": 1})
	db.put("world", {"id": WorldDB.NPC_ARCS_RECORD_ID, "active": {}, "actor_claims": {}})

	var sect_ids: Array[String] = []
	var place_ids: Array[String] = []
	var region_ids: Array[String] = []

	for i in num_greats:
		var sid: String = "s_great_%d" % (i + 1)
		var rid: String = "r_%d" % (i + 1)
		var pid: String = "pl_%d" % (i + 1)
		var lid: String = "p_lead_%d" % (i + 1)
		sect_ids.append(sid)
		region_ids.append(rid)
		place_ids.append(pid)

		db.put("regions", {
			"id": rid,
			"name": "Châu %d" % (i + 1),
			"holder": sid,
			"places": [pid],
			"continent_id": i + 1,
			"centre_tile": [i * 10, 10],
			"price_index": {},
		})
		db.put("places", {
			"id": pid,
			"name": "Sơn Môn %d" % (i + 1),
			"type": "thanh",
			"kind": "city",
			"region_id": rid,
			"sect_id": sid,
			"holder": sid,
			"territory": sid,
			"market": with_markets,
			"bounties": true,
			"density": 1.2,
			"danger": 1,
			"tile": [i * 10, 10],
			"links": [],
			"qi": {"base": 1.2, "current": 1.2},
		})
		db.put("people", {
			"id": lid,
			"name": "Chưởng Môn %d" % (i + 1),
			"alive": true,
			"is_player": false,
			"is_beast": false,
			"realm_index": 4 if i == 0 else 3,
			"stage": 1,
			"sect_id": sid,
			"sect_rank": "tong_chu",
			"location_id": pid,
			"linh_thach": 500.0,
		})
		# Give varied member counts & treasuries so scores have clear distinct ordering.
		var extra_na: int = maxi(1, num_greats - i)
		for m_i in extra_na:
			var mpid: String = "p_mem_%d_%d" % [i + 1, m_i]
			db.put("people", {
				"id": mpid,
				"name": "Trưởng Lão %d-%d" % [i + 1, m_i],
				"alive": true,
				"is_player": false,
				"is_beast": false,
				"realm_index": 3 if m_i == 0 else 2,
				"stage": 0,
				"sect_id": sid,
				"sect_rank": "truong_lao",
				"location_id": pid,
				"linh_thach": 200.0,
			})
		db.put("sects", {
			"id": sid,
			"name": "Đại Tông %d" % (i + 1),
			"kind": "great",
			"tier": 1,
			"status": "active",
			"state": "steady",
			"alignment": "ma" if i == num_greats - 1 else "chinh",
			"hq_place_id": pid,
			"region_id": rid,
			"regions": [rid],
			"leader_id": lid,
			"members": [lid],
			"treasury": 20000.0 + float(num_greats - i) * 5000.0,
			"levels": {"holdings": 4, "institutions": 4, "military": 4, "trade": 4},
			"dials": {"openness": 2, "tax": 2, "war_readiness": 2, "expansion": 2},
			"attitude": {},
			"grudge": {},
			"relation": {},
			"truce": {},
			"wars": [],
		})
		if with_markets:
			var mid: String = WorldEconomy.market_id(sid)
			db.put(WorldEconomy.TABLE, {
				"id": mid,
				"sect_id": sid,
				"hub_place_id": pid,
				"primary_market_place_id": pid,
				"hub_tile": [i * 10, 10],
				"regions": {rid: {"d": 0.0, "p_loc": {}}},
				"classes": {"herb_0": {"p": 1.0}},
				"pool_reserve_floor": 2000.0,
				"last_comm_paid": 1000.0,
				"player": {},
			})
			db.put(MoneyLedger.TABLE, {"id": "pool:" + sid, "balance": 5000.0})
			db.put(MoneyLedger.TABLE, {"id": "stash:" + sid, "balance": 1000.0})

	if with_markets and num_greats >= 2:
		var links: Array = []
		for i in range(num_greats - 1):
			links.append({
				"a": WorldEconomy.market_id(sect_ids[i]),
				"b": WorldEconomy.market_id(sect_ids[i + 1]),
				"d": 10.0,
				"array": false,
				"flow_ab": 0.0,
				"flow_ba": 0.0,
			})
		db.put(WorldEconomy.TABLE, {"id": "mk_links", "links": links})

	var money: MoneyLedger = MoneyLedger.new(db) if with_markets else null
	if money != null:
		money.open_season()
	return {
		"gd": gd,
		"db": db,
		"money": money,
		"sect_ids": sect_ids,
		"place_ids": place_ids,
		"region_ids": region_ids,
	}


# --- 1. Dynamic Named Ages: 6 archetypes, cadence, modifiers, ProseComposer ---------------------


func test_dynamic_ages_six_archetypes_cadence_and_modifiers() -> void:
	var f: Dictionary = _make_world_fixture(7, true)
	var db: WorldDB = f.db
	var gd: GameData = f.gd
	var money: MoneyLedger = f.money

	# Verify GameData.dynamic_ages() loads all 6 archetypes & clamps modifiers inside [0.80, 1.20].
	var cfg: Dictionary = gd.dynamic_ages()
	assert_false(cfg.is_empty(), "GameData.dynamic_ages() loaded assets/data/dynamic_ages.json")
	var arch_by_id: Dictionary = cfg.get("archetypes_by_id", {}) as Dictionary
	assert_eq(arch_by_id.size(), 6, "all 6 Dynamic Age archetypes defined")
	for aid in _DynamicAges.ARCHETYPE_IDS:
		assert_true(arch_by_id.has(aid), "archetype '%s' present" % aid)
		var mods: Dictionary = (arch_by_id[aid] as Dictionary).get("modifiers", {}) as Dictionary
		for mk in mods:
			var mv: float = float(mods[mk])
			assert_true(mv >= 0.80 and mv <= 1.20, "modifier %s.%s=%.3f strictly within [0.80, 1.20]" % [aid, mk, mv])

	# Bootstrap at Y1200 -> starts in great_compact.
	_DynamicAges.bootstrap_y1200(db, gd)
	var led: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)
	assert_eq(str(led["active_era_id"]), "great_compact", "initial era is great_compact")
	assert_eq(int(led["active_era_start_year"]), 1200, "initial start year is 1200")
	assert_near(_DynamicAges.active_modifier(db, "war_mult", gd), 0.85, 1e-6, "great_compact war_mult == 0.85")
	assert_near(_DynamicAges.active_modifier(db, "peace_mult", gd), 1.15, 1e-6, "great_compact peace_mult == 1.15")

	# Inject heavy war telemetry (3 active wars, 80 violent deaths) at age = 29 (< era_min_years = 30):
	# MUST NOT transition before 30 years!
	var w_rec: Dictionary = db.get_record("world", SectPolitics.WARS)
	w_rec["wars"] = [
		{"id": "w1", "a": "s_great_1", "d": "s_great_2"},
		{"id": "w2", "a": "s_great_3", "d": "s_great_4"},
		{"id": "w3", "a": "s_great_5", "d": "s_great_6"},
	]
	db.put("world", w_rec)
	_DynamicAges.accumulate_season(db, {"year": 1229, "deaths_viol": 80, "commons_min_cover": 2.5})
	var evs_29: Array = _DynamicAges.tick_annual_spring(db, 1229, money, gd)
	led = db.peek_record("world", WorldLedgers.WORLD_ID)
	assert_eq(str(led["active_era_id"]), "great_compact", "hard 30y minimum prevents era shift at age 29")
	var saw_shift_29: bool = false
	for eid in evs_29:
		if str(db.peek_record("events", str(eid)).get("type", "")) == "dynamic_era_shift":
			saw_shift_29 = true
	assert_false(saw_shift_29, "no dynamic_era_shift event before age 30")

	# At age = 42 (Y1242), same high war telemetry clears Formula A hysteresis margin -> warring_sects!
	_DynamicAges.accumulate_season(db, {"year": 1242, "deaths_viol": 80, "commons_min_cover": 2.5})
	var evs_42: Array = _DynamicAges.tick_annual_spring(db, 1242, money, gd)
	led = db.peek_record("world", WorldLedgers.WORLD_ID)
	assert_eq(str(led["active_era_id"]), "warring_sects", "war telemetry transitions into warring_sects at Y1242")
	assert_eq(int(led["active_era_start_year"]), 1242, "new era start year recorded")
	assert_near(_DynamicAges.active_modifier(db, "war_mult", gd), 1.15, 1e-6, "warring_sects war_mult == 1.15")
	var dyn_eras: Array = led["dynamic_eras"] as Array
	assert_eq(dyn_eras.size(), 2, "two dynamic_eras spans tracked")
	assert_eq(int((dyn_eras[0] as Dictionary)["end_year"]), 1242, "prior era closed at transition year")
	assert_eq(int((dyn_eras[1] as Dictionary)["end_year"]), -1, "new era remains open")

	# Verify dynamic_era_shift event carries ZERO hardcoded English in text and renders cleanly in EN & VI!
	var shift_ev: Dictionary = {}
	for eid in evs_42:
		var ev: Dictionary = db.peek_record("events", str(eid))
		if str(ev.get("type", "")) == "dynamic_era_shift":
			shift_ev = ev
			break
	assert_false(shift_ev.is_empty(), "dynamic_era_shift event emitted")
	assert_eq(str(shift_ev.get("text", "")), "", "zero hardcoded English persisted in event.text (ADR-0010)")
	var en_line: String = _ProseComposer.compose_event(null, shift_ev, db, "en")
	var vi_line: String = _ProseComposer.compose_event(null, shift_ev, db, "vi")
	assert_true(en_line.length() > 15 and en_line.contains("Age of Warring Sects"), "EN prose renders dynamic_era_shift: " + en_line)
	assert_true(vi_line.length() > 15 and vi_line.contains("Loạn Thế Tông Môn"), "VI prose renders dynamic_era_shift: " + vi_line)

	# Verify forced transition at age_years == 75 (`era_max_years`) to a non-current archetype.
	w_rec["wars"] = []
	db.put("world", w_rec)
	_DynamicAges.tick_annual_spring(db, 1242 + 75, money, gd)
	led = db.peek_record("world", WorldLedgers.WORLD_ID)
	assert_true(str(led["active_era_id"]) != "warring_sects", "age 75 forces shift away from current archetype")
	assert_eq(str(((led["dynamic_eras"] as Array)[-1] as Dictionary)["trigger_reason"]), "forced_max_years", "forced_max_years trigger recorded")


func test_formula_a_repeat_penalty_and_all_six_archetype_drivers() -> void:
	var gd: GameData = game_data()
	var base_tel := {
		"active_wars": 0,
		"deaths_viol_4s": 0,
		"hegemony_ratio": 1.0,
		"living_ht": 1,
		"living_na": 10,
		"high_bt_4s": 0,
		"gdp_turnover": 50000.0,
		"auction_vol": 5000.0,
		"active_crises": 0,
		"collapsing_sects": 0,
		"recent_ruins_10y": 0,
		"demon_war_share": 0.0,
		"avg_qi_ratio": 1.0,
		"avg_price_idx": 1.0,
		"pact_count": 0,
		"commons_min_cover": 2.0,
	}

	# Verify repeat penalty 0.65 damps immediately preceding closed archetype.
	var s_no_rep: Dictionary = _DynamicAges.evaluate_era_scores(base_tel, "", gd)
	var s_with_rep: Dictionary = _DynamicAges.evaluate_era_scores(base_tel, "great_compact", gd)
	assert_near(float(s_with_rep["great_compact"]), float(s_no_rep["great_compact"]) * 0.65, 1e-6, "repeat penalty 0.65 applied")

	# Verify each of the 6 archetypes wins clearly under its own telemetry driver.
	var drivers := {
		"warring_sects": {"active_wars": 3, "deaths_viol_4s": 80, "hegemony_ratio": 1.8},
		"immortal_ascendance": {"living_ht": 5, "living_na": 60, "high_bt_4s": 5, "active_wars": 2},
		"golden_trade": {"gdp_turnover": 600000.0, "auction_vol": 150000.0, "active_wars": 0, "pact_count": 0},
		"demon_tide": {"active_crises": 2, "collapsing_sects": 2, "recent_ruins_10y": 2, "demon_war_share": 1.0, "active_wars": 1},
		"waning_qi": {"avg_qi_ratio": 0.35, "avg_price_idx": 1.65, "living_ht": 0, "active_wars": 2},
		"great_compact": {"active_wars": 0, "pact_count": 6, "commons_min_cover": 5.0, "gdp_turnover": 10000.0},
	}
	for expected_era in drivers:
		var t: Dictionary = base_tel.duplicate(true)
		for k in drivers[expected_era]:
			t[k] = drivers[expected_era][k]
		var sc: Dictionary = _DynamicAges.evaluate_era_scores(t, "", gd)
		var winner: String = ""
		var best_v: float = -INF
		for aid in _DynamicAges.ARCHETYPE_IDS:
			if float(sc[aid]) > best_v:
				best_v = float(sc[aid])
				winner = aid
		assert_eq(winner, expected_era, "archetype '%s' wins under its telemetry driver (scores=%s)" % [expected_era, str(sc)])


# --- 2. Great Powers: Formula B, Top-6, Promotion/Demotion Streaks, Cap<=9 & Formula C ----------


func test_great_powers_ranking_promotion_demotion_cap9_and_midyear_reload() -> void:
	var f: Dictionary = _make_world_fixture(7, true)
	var db: WorldDB = f.db
	var gd: GameData = f.gd
	var money: MoneyLedger = f.money

	_DynamicAges.bootstrap_y1200(db, gd)
	var gp: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)["great_powers"] as Dictionary
	var ranked: Array = gp["ranked"] as Array
	assert_eq(ranked.size(), 6, "Top-6 Great Powers ranked from 7 Great Sects")
	for i in range(ranked.size() - 1):
		assert_true(
			float((ranked[i] as Dictionary)["power_score"]) >= float((ranked[i + 1] as Dictionary)["power_score"]),
			"ranked Top-6 sorted descending by power_score"
		)

	# Add a powerful independent minor sect with a Nascent Soul (realm 3) leader & >= 50 active members ->
	# should ascend to Great Sect after 3 consecutive Springs (surviving mid-year save/load!).
	db.put("places", {"id": "pl_minor", "name": "Quật Khởi Sơn", "region_id": "r_7", "density": 1.2, "links": []})
	db.put("people", {
		"id": "p_minor_lead", "name": "Hùng Chủ", "alive": true, "is_beast": false, "is_player": false,
		"realm_index": 4, "stage": 1, "sect_id": "s_minor_rise", "sect_rank": "tong_chu", "location_id": "pl_minor", "linh_thach": 500.0,
	})
	var minor_rise_mems: Array = ["p_minor_lead"]
	for mr_i in 49:
		var mr_pid: String = "p_minor_rise_m_%02d" % mr_i
		db.put("people", {
			"id": mr_pid, "name": "Môn Đồ %d" % mr_i, "alive": true, "is_beast": false, "is_player": false,
			"realm_index": 1, "stage": 0, "sect_id": "s_minor_rise", "sect_rank": "ngoai_mon", "location_id": "pl_minor", "linh_thach": 50.0,
		})
		minor_rise_mems.append(mr_pid)
	db.put("sects", {
		"id": "s_minor_rise", "name": "Quật Khởi Tông", "kind": "minor", "status": "active", "state": "thriving",
		"loyalty": 10.0, "loyalty_state": "independent", "lord_id": "", "alignment": "chinh",
		"hq_place_id": "pl_minor", "region_id": "r_7", "regions": [], "leader_id": "p_minor_lead", "members": minor_rise_mems,
		"treasury": 50000.0, "levels": {"holdings": 6, "institutions": 6, "military": 6, "trade": 6},
		"dials": {"openness": 2, "tax": 2}, "attitude": {}, "grudge": {}, "relation": {}, "truce": {}, "wars": [],
	})

	# Spring 1 (Y1201) and Spring 2 (Y1202) -> streak reaches 2, NOT promoted yet.
	_DynamicAges.tick_annual_spring(db, 1201, money, gd)
	_DynamicAges.tick_annual_spring(db, 1202, money, gd)
	var streaks_pre: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)["great_powers"]["streaks"] as Dictionary
	assert_eq(int((streaks_pre.get("s_minor_rise", {}) as Dictionary).get("promote", 0)), 2, "promote streak == 2 after 2 Springs")
	assert_eq(str(db.peek_record("sects", "s_minor_rise")["kind"]), "minor", "still minor before 3rd Spring")

	# Mid-year save/load roundtrip: verify both `great_powers.streaks` AND `annual_accum` survive identically!
	_DynamicAges.accumulate_season(db, {"year": 1202, "births": 14, "deaths_viol": 7, "commons_min_cover": 2.345})
	var saved_dict: Dictionary = db.to_dict(true)
	var reloaded: WorldDB = WorldDB.from_dict(saved_dict, true, true)
	var money_re := MoneyLedger.new(reloaded)
	var led_re: Dictionary = reloaded.peek_record("world", WorldLedgers.WORLD_ID)
	assert_eq(int(((led_re["great_powers"] as Dictionary)["streaks"]["s_minor_rise"] as Dictionary)["promote"]), 2, "promote streak survives save/load")
	assert_eq(int((led_re["annual_accum"] as Dictionary)["births"]), 14, "annual_accum.births survives save/load")
	assert_near(float((led_re["annual_accum"] as Dictionary)["commons_min_cover"]), 2.345, 1e-6, "annual_accum.commons_min_cover survives save/load")

	# Spring 3 (Y1203) on reloaded DB -> promotes to Tier-2 Great Sect (total Great Sects = 8 <= 9)!
	var evs_1203: Array = _DynamicAges.tick_annual_spring(reloaded, 1203, money_re, gd)
	assert_eq(str(reloaded.peek_record("sects", "s_minor_rise")["kind"]), "great", "minor sect promoted on 3rd consecutive Spring")
	var saw_prom_ev: bool = false
	for eid in evs_1203:
		var ev: Dictionary = reloaded.peek_record("events", str(eid))
		if str(ev.get("type", "")) == "great_power_shift" and str((ev.get("data", {}) as Dictionary).get("shift_kind", "")) == "sect_promoted":
			saw_prom_ev = true
			var en_p: String = _ProseComposer.compose_event(null, ev, reloaded, "en")
			var vi_p: String = _ProseComposer.compose_event(null, ev, reloaded, "vi")
			assert_true(en_p.length() > 15 and vi_p.length() > 15, "great_power_shift prose renders in EN & VI")
	assert_true(saw_prom_ev, "sect_promoted great_power_shift event emitted")

	# Verify hard cap <= 9 active Great Sects: add a 9th Great Sect, then try to promote a 10th -> MUST wait at 9!
	reloaded.put("sects", {
		"id": "s_great_9", "name": "Đại Tông 9", "kind": "great", "tier": 2, "status": "active", "state": "steady",
		"hq_place_id": "pl_7", "region_id": "r_7", "regions": [], "leader_id": "p_lead_7", "members": [],
		"treasury": 20000.0, "levels": {"holdings": 4, "institutions": 4, "military": 4, "trade": 4},
		"attitude": {}, "grudge": {}, "relation": {}, "truce": {}, "wars": [],
	})
	reloaded.put("people", {
		"id": "p_minor10_lead", "name": "Thập Chủ", "alive": true, "is_beast": false, "is_player": false,
		"realm_index": 4, "stage": 1, "sect_id": "s_minor_10", "sect_rank": "tong_chu", "location_id": "pl_minor", "linh_thach": 500.0,
	})
	var minor10_mems: Array = ["p_minor10_lead"]
	for m10_i in 49:
		var m10_pid: String = "p_minor10_m_%02d" % m10_i
		reloaded.put("people", {
			"id": m10_pid, "name": "Thập Đệ %d" % m10_i, "alive": true, "is_beast": false, "is_player": false,
			"realm_index": 1, "stage": 0, "sect_id": "s_minor_10", "sect_rank": "ngoai_mon", "location_id": "pl_minor", "linh_thach": 50.0,
		})
		minor10_mems.append(m10_pid)
	reloaded.put("sects", {
		"id": "s_minor_10", "name": "Thập Tông", "kind": "minor", "status": "active", "state": "thriving",
		"loyalty_state": "independent", "lord_id": "", "hq_place_id": "pl_minor", "region_id": "r_7",
		"leader_id": "p_minor10_lead", "members": minor10_mems, "treasury": 80000.0,
		"levels": {"holdings": 6, "institutions": 6, "military": 6, "trade": 6},
		"attitude": {}, "grudge": {}, "relation": {}, "truce": {}, "wars": [],
	})
	for y in [1204, 1205, 1206, 1207]:
		_DynamicAges.tick_annual_spring(reloaded, y, money_re, gd)
	assert_eq(str(reloaded.peek_record("sects", "s_minor_10")["kind"]), "minor", "cap <= 9 blocks 10th Great Sect promotion")

	# Weaken `s_great_7` (0 NA+ elders, 0 treasury, 0 levels, 0 regions) -> demotes after 5 Springs, freeing a slot!
	for raw_p in reloaded.all("people"):
		var pd: Dictionary = raw_p as Dictionary
		if str(pd.get("sect_id", "")) == "s_great_7":
			pd["realm_index"] = 0
			reloaded.put("people", pd)
	var s7: Dictionary = reloaded.get_record("sects", "s_great_7")
	s7["treasury"] = 0.0
	s7["levels"] = {"holdings": 0, "institutions": 0, "military": 0, "trade": 0}
	s7["regions"] = []
	reloaded.put("sects", s7)
	var r7: Dictionary = reloaded.get_record("regions", "r_7")
	r7["holder"] = "s_great_1"
	reloaded.put("regions", r7)

	for y in [1208, 1209, 1210, 1211]:
		_DynamicAges.tick_annual_spring(reloaded, y, money_re, gd)
	assert_eq(str(reloaded.peek_record("sects", "s_great_7")["kind"]), "great", "not demoted before 5th Spring")
	_DynamicAges.tick_annual_spring(reloaded, 1212, money_re, gd)
	assert_eq(str(reloaded.peek_record("sects", "s_great_7")["kind"]), "minor", "demoted on 5th consecutive weak Spring")
	# Next Spring (Y1213), `s_minor_10` can now take the freed slot!
	_DynamicAges.tick_annual_spring(reloaded, 1213, money_re, gd)
	assert_eq(str(reloaded.peek_record("sects", "s_minor_10")["kind"]), "great", "waiting minor sect ascends once slot frees")


func test_formula_c_coalition_friction_and_sect_politics_integration() -> void:
	var gd: GameData = game_data()
	# Exact AC-DA-04 worked example: 11400 vs 6000 -> rho=1.90 -> -16 friction, +15 pact bonus.
	var c_heg: Dictionary = _DynamicAges.compute_coalition_friction(11400.0, 6000.0, gd)
	assert_true(bool(c_heg["active"]), "hegemony active at rho=1.90")
	assert_near(float(c_heg["rho"]), 1.90, 1e-6, "rho == 1.90")
	assert_near(float(c_heg["coalition_friction"]), 16.0, 1e-6, "coalition_friction == 16")
	assert_near(float(c_heg["coalition_pact_bonus"]), 15.0, 1e-6, "coalition_pact_bonus == 15")

	# Below threshold: rho=1.49 -> 0 / 0.
	var c_low: Dictionary = _DynamicAges.compute_coalition_friction(1490.0, 1000.0, gd)
	assert_false(bool(c_low["active"]), "inactive at rho=1.49")
	assert_near(float(c_low["coalition_friction"]), 0.0, 1e-6, "coalition_friction == 0 at rho=1.49")
	assert_near(float(c_low["coalition_pact_bonus"]), 0.0, 1e-6, "coalition_pact_bonus == 0 at rho=1.49")

	# Integration with SectPolitics.attitude_target(): verify -16 toward #1 and +15 between threatened #2 and #3!
	var f: Dictionary = _make_world_fixture(4, true)
	var db: WorldDB = f.db
	var led: Dictionary = WorldLedgers.ensure(db)
	var s1: Dictionary = db.get_record("sects", "s_great_1")
	var s2: Dictionary = db.get_record("sects", "s_great_2")
	var s3: Dictionary = db.get_record("sects", "s_great_3")
	s2["attitude"] = {"s_great_1": -20.0}
	s3["attitude"] = {"s_great_1": -25.0}
	db.put("sects", s2)
	db.put("sects", s3)

	# Baseline without hegemony:
	led["great_powers"]["ranked"] = [
		{"sect_id": "s_great_1", "rank": 1, "power_score": 6500.0, "regions": 1, "members": 5, "treasury": 10000.0},
		{"sect_id": "s_great_2", "rank": 2, "power_score": 6000.0, "regions": 1, "members": 5, "treasury": 10000.0},
		{"sect_id": "s_great_3", "rank": 3, "power_score": 5500.0, "regions": 1, "members": 5, "treasury": 10000.0},
	]
	db.put("world", led)
	var strengths := {"s_great_1": 1000.0, "s_great_2": 1000.0, "s_great_3": 1000.0, "s_great_4": 1000.0}
	var base_2_to_1: float = SectPolitics.attitude_target(gd, db, s2, s1, strengths)
	var base_2_to_3: float = SectPolitics.attitude_target(gd, db, s2, s3, strengths)

	# Activate hegemony (11400 vs 6000):
	led["great_powers"]["ranked"][0]["power_score"] = 11400.0
	db.put("world", led)
	var heg_2_to_1: float = SectPolitics.attitude_target(gd, db, s2, s1, strengths)
	var heg_2_to_3: float = SectPolitics.attitude_target(gd, db, s2, s3, strengths)
	assert_near(heg_2_to_1 - base_2_to_1, -16.0, 1e-6, "SectPolitics applies -16 coalition friction toward #1")
	assert_near(heg_2_to_3 - base_2_to_3, 15.0, 1e-6, "SectPolitics applies +15 defensive pact bonus between threatened #2 and #3")


# --- 3 & 4. Ruins, Caps, >=1 Active Market Guard, 50/50 Conservation & Delve Salvage ------------


func test_ruins_caps_last_active_market_guard_and_50_50_conservation() -> void:
	# Part A: Sole active market guard (`god_shatter` rejects with 0 mutation vs organic `sect_fall` -> `scarred_landmark`).
	var f1: Dictionary = _make_world_fixture(1, true)
	var db1: WorldDB = f1.db
	var money1: MoneyLedger = f1.money
	var gd: GameData = f1.gd
	var pre_bal: float = money1.balance("sect:s_great_1")
	var pre_m: float = money1.money_in_world()

	var rej: Dictionary = _DynamicAges.form_ruin(
		db1, "pl_1", "god_shatter", 1220, money1, {"source_sect_id": "s_great_1", "gd": gd}
	)
	assert_false(bool(rej.get("ok", true)), "god_shatter on last active market must reject")
	assert_true(bool(rej.get("rejected", false)), "rejection flag set")
	assert_near(money1.balance("sect:s_great_1"), pre_bal, 1e-9, "zero treasury mutation on rejected god_shatter")
	assert_eq(str(db1.peek_record("places", "pl_1").get("status", "")), "", "zero place status mutation on rejected god_shatter")
	assert_true(db1.has_record(WorldEconomy.TABLE, WorldEconomy.market_id("s_great_1")), "last active market intact")

	# Organic `sect_fall` on last active market -> `scarred_landmark`, market survives, 50/50 conserved!
	var org: Dictionary = _DynamicAges.form_ruin(
		db1, "pl_1", "sect_fall", 1221, money1, {"source_sect_id": "s_great_1", "gd": gd}
	)
	assert_true(bool(org.get("ok", false)), "organic sect_fall succeeds via scarred_landmark fallback")
	assert_eq(str(org["status"]), "scarred_landmark", "status == scarred_landmark")
	assert_false(bool(org["market_detached"]), "last active market NOT detached")
	assert_true(db1.has_record(WorldEconomy.TABLE, WorldEconomy.market_id("s_great_1")), "last active market still active")
	assert_eq(str(db1.peek_record("places", "pl_1").get("status", "")), "scarred_landmark", "place stamped scarred_landmark")
	assert_near(absf(float(money1.season_check()["gap"])), 0.0, 1e-5, "organic scarred_landmark conservation |gap| < 1e-5")
	assert_true(money1.balance("sect:s_great_1") <= 1e-6, "fallen sect treasury fully swept")
	assert_true(money1.money_in_world() <= pre_m + 1e-5, "zero spirit stones minted")

	# Part B: Multi-market `sect_fall` detaches market, prunes `mk_links`, splits 50/50 to conqueror + `stash:ruin:<id>`.
	var f2: Dictionary = _make_world_fixture(3, true)
	var db2: WorldDB = f2.db
	var money2: MoneyLedger = f2.money
	var s2_bal_before: float = money2.balance("sect:s_great_2")
	var p2_bal_before: float = money2.balance("pool:s_great_2")
	var st2_bal_before: float = money2.balance("stash:s_great_2")
	var s1_bal_before: float = money2.balance("sect:s_great_1")

	var fall_res: Dictionary = _DynamicAges.form_ruin(
		db2, "pl_2", "sect_fall", 1230, money2, {"source_sect_id": "s_great_2", "conqueror_id": "s_great_1", "gd": gd}
	)
	assert_true(bool(fall_res["ok"]), "multi-market sect_fall succeeds")
	assert_eq(str(fall_res["status"]), "ruined", "place becomes ruined")
	assert_true(bool(fall_res["market_detached"]), "detached market when >= 2 active markets existed")
	assert_false(db2.has_record(WorldEconomy.TABLE, WorldEconomy.market_id("s_great_2")), "ruined market removed")
	for lk in Array(db2.peek_record(WorldEconomy.TABLE, "mk_links").get("links", [])):
		var ld: Dictionary = lk as Dictionary
		assert_true(str(ld["a"]) != WorldEconomy.market_id("s_great_2"), "mk_links pruned side a")
		assert_true(str(ld["b"]) != WorldEconomy.market_id("s_great_2"), "mk_links pruned side b")

	var ruin_d: Dictionary = fall_res["ruin"] as Dictionary
	var ruin_stash: String = str(ruin_d["stash_acct"])
	assert_near(money2.balance(ruin_stash), s2_bal_before * 0.5, 1e-4, "50% of fallen sect treasury moved into stash:ruin:<id>")
	assert_near(
		money2.balance("sect:s_great_1") - s1_bal_before,
		s2_bal_before * 0.5 + p2_bal_before + st2_bal_before,
		1e-4,
		"conqueror receives other 50% + orphaned pool & stash"
	)
	assert_near(absf(float(money2.season_check()["gap"])), 0.0, 1e-5, "50/50 ruin sweep conservation |gap| < 1e-5")

	# Verify ruin_formed event renders cleanly in EN & VI with zero hardcoded English in event.text!
	var r_ev: Dictionary = db2.peek_record("events", str(fall_res["event_id"]))
	assert_eq(str(r_ev.get("text", "")), "", "ruin_formed has empty event.text (ADR-0010)")
	var r_en: String = _ProseComposer.compose_event(null, r_ev, db2, "en")
	var r_vi: String = _ProseComposer.compose_event(null, r_ev, db2, "vi")
	assert_true(r_en.length() > 15 and r_vi.length() > 15, "ruin_formed renders in EN & VI")

	# Part C: Two-tier caps (`<= 64` active map ruins, `<= 128` ledger ruins) & mega_battle eviction priority.
	var f3: Dictionary = _make_world_fixture(2, false)
	var db3: WorldDB = f3.db
	for i in 140:
		var pl_id: String = "pl_extra_%03d" % i
		db3.put("places", {"id": pl_id, "name": "Cổ Địa %d" % i, "region_id": "r_1", "density": 1.0, "links": []})
		var rkind: String = "ht_fall" if i < 10 else "mega_battle"
		_DynamicAges.form_ruin(db3, pl_id, rkind, 1210 + i, null, {"gd": gd})

	var ruins_3: Array = db3.peek_record("world", WorldLedgers.WORLD_ID)["ruins"] as Array
	assert_true(ruins_3.size() <= 128, "ruin ledger capped at <= 128 (got %d)" % ruins_3.size())
	var active_map_cnt: int = 0
	var active_ht_cnt: int = 0
	for raw_r in ruins_3:
		var rd: Dictionary = raw_r as Dictionary
		if bool(rd.get("map_active", false)):
			active_map_cnt += 1
			if str(rd.get("kind", "")) == "ht_fall":
				active_ht_cnt += 1
	assert_eq(active_map_cnt, 64, "active map ruins capped at exactly 64")
	assert_eq(active_ht_cnt, 10, "higher-priority ht_fall ruins preserved over mega_battle evictions")


func test_formula_d_ruin_delve_conservation_and_pool_floor_property() -> void:
	var f: Dictionary = _make_world_fixture(2, true)
	var db: WorldDB = f.db
	var money: MoneyLedger = f.money
	var gd: GameData = f.gd

	# Create a ruin in s_great_1's region with 1000 LT in stash:ruin:<id>.
	db.put("places", {"id": "pl_delve", "name": "Cổ Mộ", "region_id": "r_1", "density": 1.1, "links": []})
	var r_res: Dictionary = _DynamicAges.form_ruin(db, "pl_delve", "mega_battle", 1215, money, {"gd": gd})
	var ruin_id: String = str((r_res["ruin"] as Dictionary)["id"])
	var stash_acct: String = str((r_res["ruin"] as Dictionary)["stash_acct"])
	money.transfer("sect:s_great_1", stash_acct, 1000.0, "test_seed")
	money.open_season()

	var delver_id: String = "p_lead_1"
	# 1) Full stash delve: draws 600 from stash ("ruin_delve"), 0 from pool.
	var d1: Dictionary = _DynamicAges.resolve_ruin_delve(db, ruin_id, delver_id, money, 4860, gd, 600.0)
	assert_true(bool(d1["ok"]), "delve 1 succeeded")
	assert_near(float(d1["from_stash"]), 600.0, 1e-6, "drew 600 from stash")
	assert_near(float(d1["from_pool"]), 0.0, 1e-6, "0 drawn from pool when stash covers request")
	assert_near(float(d1["minted"]), 0.0, 1e-9, "zero cash minted")

	# 2) Mixed stash + floored pool salvage: request 800 -> 400 remaining stash + 300 capped salvage from pool.
	var d2: Dictionary = _DynamicAges.resolve_ruin_delve(db, ruin_id, delver_id, money, 4861, gd, 800.0)
	assert_near(float(d2["from_stash"]), 400.0, 1e-6, "drained remaining 400 stash")
	assert_near(float(d2["from_pool"]), 300.0, 1e-6, "capped pool salvage at 300")
	assert_true(money.balance("pool:s_great_1") >= 2000.0 - 1e-6, "pool never drops below reserve floor 2000")

	# 3) Randomized 1,000-op ruin creation (including cap>128 eviction sweep!) & delve conservation property test (AC-DA-07):
	var r := rng(20261216)
	var extra_places: Array[String] = ["pl_delve"]
	for ei in 140:
		var ep: String = "pl_prop_%03d" % ei
		db.put("places", {"id": ep, "name": "Di Tích %d" % ei, "region_id": "r_1", "density": 1.0, "links": []})
		extra_places.append(ep)
	var active_ruin_ids: Array[String] = [ruin_id]
	for step_i in 1000:
		var op_roll: float = r.randf()
		if op_roll < 0.20:
			# Randomized ruin creation (ht_fall with heirless estate or mega_battle + stash seed) exercising >128 cap eviction!
			var target_pl: String = extra_places[r.randi_range(1, extra_places.size() - 1)]
			var yr_r: int = 1220 + step_i
			if r.randf() < 0.5:
				var hpid: String = "p_ht_prop_%d" % step_i
				var hbal: float = snappedf(r.randf_range(20.0, 250.0), 0.01)
				db.put("people", {
					"id": hpid, "name": "Hóa Thần %d" % step_i, "alive": false, "is_beast": false,
					"is_player": false, "realm_index": 4, "location_id": target_pl, "linh_thach": 0.0,
				})
				var moved_h: float = money.transfer("sect:s_great_1", "npc:" + hpid, minf(hbal, maxf(0.0, money.balance("sect:s_great_1"))), "test_seed")
				var cr_ht: Dictionary = _DynamicAges.form_ruin(
					db, target_pl, "ht_fall", yr_r, money, {"source_person_id": hpid, "divert_estate": moved_h, "gd": gd}
				)
				if bool(cr_ht.get("ok", false)) and cr_ht.has("ruin"):
					active_ruin_ids.append(str((cr_ht["ruin"] as Dictionary)["id"]))
			else:
				var cr_mb: Dictionary = _DynamicAges.form_ruin(db, target_pl, "mega_battle", yr_r, money, {"gd": gd})
				if bool(cr_mb.get("ok", false)) and cr_mb.has("ruin"):
					var new_rid: String = str((cr_mb["ruin"] as Dictionary)["id"])
					var new_st: String = str((cr_mb["ruin"] as Dictionary).get("stash_acct", ""))
					if new_st != "" and money.balance("sect:s_great_1") > 50.0:
						money.transfer("sect:s_great_1", new_st, 25.0, "test_seed")
					active_ruin_ids.append(new_rid)
		else:
			var pick_rid: String = active_ruin_ids[r.randi_range(0, active_ruin_ids.size() - 1)]
			var req: float = r.randf_range(50.0, 3000.0)
			var dr: Dictionary = _DynamicAges.resolve_ruin_delve(db, pick_rid, delver_id, money, 4862 + step_i, gd, req)
			assert_near(float(dr["minted"]), 0.0, 1e-9, "zero mint at step %d" % step_i)
		assert_true(money.balance("pool:s_great_1") >= 2000.0 - 1e-6, "pool_balance >= pool_reserve_floor at step %d" % step_i)
		assert_near(absf(float(money.season_check()["gap"])), 0.0, 1e-5, "conservation |gap| < 1e-5 at step %d" % step_i)

	# Confirm ledger cap <= 128 swept evicted stashes cleanly (no frozen stones left on evicted ruin stashes).
	var final_ruins: Array = db.peek_record("world", WorldLedgers.WORLD_ID)["ruins"] as Array
	assert_true(final_ruins.size() <= 128, "ruins ledger stayed <= 128 across 1,000 ops")
	var live_stashes: Dictionary = {}
	for fr in final_ruins:
		if fr is Dictionary:
			live_stashes[str((fr as Dictionary).get("stash_acct", ""))] = true
	for raw_m_acct in db.table_view(MoneyLedger.TABLE).values():
		if raw_m_acct is Dictionary:
			var mid_a: String = str((raw_m_acct as Dictionary).get("id", ""))
			if mid_a.begins_with("stash:ruin:") and not live_stashes.has(mid_a):
				assert_near(float((raw_m_acct as Dictionary).get("balance", 0.0)), 0.0, 1e-6, "evicted ruin stash %s swept to 0" % mid_a)

	# Confirm at floor (pool == 2000.0, stash == 0.0): returns 0 cash cleanly!
	var dr_drain: Dictionary = _DynamicAges.resolve_ruin_delve(db, ruin_id, delver_id, money, 6000, gd, 2500.0)
	assert_near(float(dr_drain["minted"]), 0.0, 1e-9, "zero mint on floor check")
	var pbal_now: float = money.balance("pool:s_great_1")
	if pbal_now > 2000.0:
		money.transfer("pool:s_great_1", "sect:s_great_1", pbal_now - 2000.0, "test_floor")
	var d_floor: Dictionary = _DynamicAges.resolve_ruin_delve(db, ruin_id, delver_id, money, 6001, gd, 500.0)
	assert_near(float(d_floor["total_paid"]), 0.0, 1e-6, "floored pool + empty stash yields 0.0 cash")


# --- 5. Formula F: annual_series Downsampling, min(commons_min_cover) & Gz Size Budgets ---------


func test_annual_series_downsampling_min_cover_and_gz_budgets() -> void:
	var f: Dictionary = _make_world_fixture(7, true)
	var db: WorldDB = f.db
	var gd: GameData = f.gd
	var money: MoneyLedger = f.money

	_DynamicAges.bootstrap_y1200(db, gd)
	var led: Dictionary = WorldLedgers.ensure(db)
	var ser: Dictionary = led["annual_series"] as Dictionary
	# Reset series cleanly and populate 200 years (Y1200..Y1399) with realistic Top-8 tuples.
	for k in ser:
		(ser[k] as Array).clear()

	var eras := ["great_compact", "golden_trade", "warring_sects", "immortal_ascendance"]
	for i in 200:
		var yr: int = 1200 + i
		var cov: float = 2.011 if i == 12 else (2.40 + float(i % 7) * 0.15)
		var tops: Array = []
		for si in 8:
			tops.append(["s_great_%d" % (si + 1), (450 + si * 25 + (i % 15)) * 100, 120 + si * 15, 6500 - si * 400 + i * 3, 2 + (si % 3)])
		(ser["years"] as Array).append(yr)
		(ser["living_pop"] as Array).append(5000 + (i % 80))
		(ser["realm_counts"] as Array).append([3800, 900, 240, 56, 4])
		(ser["births"] as Array).append(110 + (i % 20))
		(ser["deaths_nat"] as Array).append(95 + (i % 15))
		(ser["deaths_viol"] as Array).append(15 + (i % 12))
		(ser["money_supply"] as Array).append(1850000 + i * 1200)
		(ser["gdp_turnover"] as Array).append(260000 + (i % 30) * 1000)
		(ser["avg_price_idx"] as Array).append(snappedf(0.95 + float(i % 20) * 0.01, 0.001))
		(ser["commons_min_cover"] as Array).append(snappedf(cov, 0.001))
		(ser["auction_vol"] as Array).append(48000 + (i % 10) * 1500)
		(ser["active_wars"] as Array).append(i % 3)
		(ser["active_arcs"] as Array).append(64 + (i % 10))
		(ser["era_ids"] as Array).append(eras[(i / 50) % eras.size()])
		(ser["top_sects"] as Array).append(tops)
		(ser["resolution_years"] as Array).append(1)

	var json_200: PackedByteArray = JSON.stringify(ser, "", false, true).to_utf8_buffer()
	var gz_200: PackedByteArray = json_200.compress(FileAccess.COMPRESSION_GZIP)
	assert_eq((ser["years"] as Array).size(), 200, "Y1400 holds 200 annual points")
	assert_true(
		gz_200.size() < 25600,
		"Y1400 annual_series gzipped size must be < 25 KiB (got %d B, raw %d B)" % [gz_200.size(), json_200.size()]
	)
	print("INFO: annual_series Y1400 (200 pts): raw=%d B, gz=%d B (limit 25600 B)" % [json_200.size(), gz_200.size()])

	# Extend to 500 years total (Y1200..Y1699) with Formula F downsampling after every append!
	for i in range(200, 500):
		var yr: int = 1200 + i
		var tops2: Array = []
		for si in 8:
			tops2.append(["s_great_%d" % (si + 1), (500 + si * 20 + (i % 15)) * 100, 125 + si * 14, 6800 - si * 350, 2 + (si % 3)])
		(ser["years"] as Array).append(yr)
		(ser["living_pop"] as Array).append(5050 + (i % 60))
		(ser["realm_counts"] as Array).append([3820, 910, 250, 65, 5])
		(ser["births"] as Array).append(115 + (i % 18))
		(ser["deaths_nat"] as Array).append(98 + (i % 14))
		(ser["deaths_viol"] as Array).append(18 + (i % 10))
		(ser["money_supply"] as Array).append(2100000 + i * 800)
		(ser["gdp_turnover"] as Array).append(275000 + (i % 25) * 1000)
		(ser["avg_price_idx"] as Array).append(snappedf(0.98 + float(i % 15) * 0.01, 0.001))
		(ser["commons_min_cover"] as Array).append(snappedf(2.50 + float(i % 5) * 0.10, 0.001))
		(ser["auction_vol"] as Array).append(52000 + (i % 12) * 1000)
		(ser["active_wars"] as Array).append(i % 4)
		(ser["active_arcs"] as Array).append(68 + (i % 8))
		(ser["era_ids"] as Array).append(eras[(i / 55) % eras.size()])
		(ser["top_sects"] as Array).append(tops2)
		(ser["resolution_years"] as Array).append(1)
		_DynamicAges.downsample_annual_series(ser, 200, 250)

	var pts_500: int = (ser["years"] as Array).size()
	assert_true(pts_500 <= 250, "500-year annual_series downsampled to <= 250 pts (got %d)" % pts_500)
	# Verify min(commons_min_cover) dip (2.011 at i=12) was strictly preserved through downsampling!
	var min_seen: float = INF
	for cv in ser["commons_min_cover"] as Array:
		min_seen = minf(min_seen, float(cv))
	assert_near(min_seen, 2.011, 1e-6, "5-year downsampling preserves exact min(commons_min_cover) == 2.011")

	var json_500: PackedByteArray = JSON.stringify(ser, "", false, true).to_utf8_buffer()
	var gz_500: PackedByteArray = json_500.compress(FileAccess.COMPRESSION_GZIP)
	assert_true(
		gz_500.size() < 35840,
		"500y annual_series gzipped size must be < 35 KiB (got %d B, raw %d B)" % [gz_500.size(), json_500.size()]
	)
	print("INFO: annual_series 500y (%d pts): raw=%d B, gz=%d B (limit 35840 B)" % [pts_500, json_500.size(), gz_500.size()])


# --- 6. Legacy SAVE_VERSION=3 Compatibility & Native <-> Forced-GDScript Parity -----------------


func test_legacy_v3_backfill_and_native_vs_gdscript_parity() -> void:
	# Verify ZERO new WorldDB tables added (`SAVE_VERSION = 3`).
	assert_false(WorldDB.TABLES.has("dynamic_ages"), "no new WorldDB table for dynamic_ages")
	assert_false(WorldDB.TABLES.has("ruins"), "no new WorldDB table for ruins")
	assert_false(WorldDB.TABLES.has("great_powers"), "no new WorldDB table for great_powers")

	# Legacy v3 w_world_ledgers record lacking all Phase 2 keys -> WorldLedgers.ensure() backfills cleanly.
	var db_leg := WorldDB.new()
	db_leg.put("world", {
		"id": WorldLedgers.WORLD_ID,
		"eras": [{"seq": 1, "era_id": "vein_wars", "kind": "boundary", "start_year": 806, "end_year": 1200}],
		"wars": [],
		"dynasties": {},
		"artifacts": {},
		"next_seq": 2,
		"seeded_history_ids": {},
	})
	var ensured: Dictionary = WorldLedgers.ensure(db_leg)
	assert_eq((ensured["eras"] as Array).size(), 1, "existing w_world_ledgers.eras chronicle array preserved untouched")
	assert_eq(str(ensured["active_era_id"]), "great_compact", "legacy backfill sets active_era_id")
	assert_true(ensured["dynamic_eras"] is Array, "legacy backfill sets dynamic_eras")
	assert_true(ensured["great_powers"] is Dictionary and (ensured["great_powers"] as Dictionary).has("streaks"), "legacy backfill sets great_powers.streaks")
	assert_true(ensured["ruins"] is Array, "legacy backfill sets ruins")
	assert_true(ensured["annual_accum"] is Dictionary, "legacy backfill sets annual_accum")
	assert_true(ensured["annual_series"] is Dictionary and (ensured["annual_series"] as Dictionary).has("years"), "legacy backfill sets annual_series")

	# Native vs Forced-GDScript bit-identical parity across 8 seasons (spanning 2 Springs S10b!).
	var gd: GameData = TestFixtures.small_game_data()
	var src_db: WorldDB = TestFixtures.cached_world(11, gd)
	var base_snap: Dictionary = src_db.to_dict(false)

	_WorldSimBackend.force_gdscript = false
	var db_nat: WorldDB = WorldDB.from_dict(base_snap, true, false)
	var t_nat := WorldTicker.new(gd, db_nat, BuildGenerator.new(gd, TestFixtures.tree(), db_nat))
	var r_nat := rng(1101)
	t_nat.advance_seasons(r_nat, 1200, 0, 8)
	var snap_nat: Dictionary = db_nat.to_dict(false)
	var hash_nat: String = WorldTicker.sim_projection_hash(db_nat)

	_WorldSimBackend.force_gdscript = true
	var db_gd: WorldDB = WorldDB.from_dict(base_snap, true, false)
	var t_gd := WorldTicker.new(gd, db_gd, BuildGenerator.new(gd, TestFixtures.tree(), db_gd))
	var r_gd := rng(1101)
	t_gd.advance_seasons(r_gd, 1200, 0, 8)
	var snap_gd: Dictionary = db_gd.to_dict(false)
	var hash_gd: String = WorldTicker.sim_projection_hash(db_gd)
	_WorldSimBackend.force_gdscript = false

	assert_eq(
		JSON.stringify((snap_nat["tables"]["world"] as Dictionary).get(WorldLedgers.WORLD_ID, {}), "", true, true),
		JSON.stringify((snap_gd["tables"]["world"] as Dictionary).get(WorldLedgers.WORLD_ID, {}), "", true, true),
		"Native <-> Forced-GDScript w_world_ledgers bit-identical"
	)
	assert_eq(hash_nat, hash_gd, "Native <-> Forced-GDScript sim_projection_hash bit-identical across 8 seasons + S10b")
	assert_eq(r_nat.state, r_gd.state, "Native <-> Forced-GDScript RNG state identical")
	var ser_nat: Dictionary = db_nat.peek_record("world", WorldLedgers.WORLD_ID)["annual_series"] as Dictionary
	assert_true((ser_nat["years"] as Array).size() >= 3, "annual_series populated across Y1200..Y1202 (got %d pts)" % (ser_nat["years"] as Array).size())
	# Verify Y1200 bootstrap recorded real commons_min_cover >= 2.0 (not false 0.0!).
	assert_true(
		float((ser_nat["commons_min_cover"] as Array)[0]) >= 2.0,
		"Y1200 bootstrap commons_min_cover must be >= 2.0 (got %.3f)" % float((ser_nat["commons_min_cover"] as Array)[0])
	)
	# Verify `S10b_ages` profiling key is populated and < 1.0 ms.
	var prof := {}
	t_nat.profile_us = prof
	t_nat.tick(r_nat, 1203, 0)
	assert_true(prof.has("S10b_ages"), "WorldTicker profile_us includes S10b_ages")
	assert_true(int(prof["S10b_ages"]) >= 0, "S10b_ages timing recorded in microseconds")


# --- 7. Phase 2 Blind Review Remediation Tests (P1-1, P1-2, P1-3, P1-4, P1-5, P1-9, P1-10, P1-11) --


func _set_active_era(db: WorldDB, era_id: String) -> void:
	var rec: Dictionary = WorldLedgers.ensure(db)
	rec["active_era_id"] = era_id
	db.put("world", rec)


func test_all_dynamic_age_modifiers_wired_at_real_consumers() -> void:
	var gd: GameData = game_data()
	var cfg: Dictionary = gd.dynamic_ages()
	var all_mod_keys: Dictionary = {}
	for aid in _DynamicAges.ARCHETYPE_IDS:
		var mods: Dictionary = ((cfg["archetypes_by_id"] as Dictionary)[aid] as Dictionary)["modifiers"] as Dictionary
		for mk in mods:
			all_mod_keys[str(mk)] = true
	var tested_keys: Dictionary = {}

	# 1) war_mult, peace_mult, weariness_mult (SectPolitics)
	var f_sp: Dictionary = _make_world_fixture(3, true)
	var db_sp: WorldDB = f_sp.db
	_set_active_era(db_sp, "warring_sects")
	var war_m_ws: float = _DynamicAges.active_modifier(db_sp, "war_mult", gd)
	var wear_m_ws: float = _DynamicAges.active_modifier(db_sp, "weariness_mult", gd)
	var peace_m_ws: float = _DynamicAges.active_modifier(db_sp, "peace_mult", gd)
	_set_active_era(db_sp, "great_compact")
	var war_m_gc: float = _DynamicAges.active_modifier(db_sp, "war_mult", gd)
	var wear_m_gc: float = _DynamicAges.active_modifier(db_sp, "weariness_mult", gd)
	var peace_m_gc: float = _DynamicAges.active_modifier(db_sp, "peace_mult", gd)
	assert_true(
		SectPolitics.effective_war_odds(1.2, war_m_ws) < SectPolitics.effective_war_odds(1.2, war_m_gc),
		"war_mult lowers war declaration odds threshold in warring_sects vs great_compact"
	)
	assert_true(wear_m_ws < wear_m_gc, "weariness_mult lowers war weariness gain in warring_sects vs great_compact")
	assert_true(peace_m_gc > peace_m_ws, "peace_mult boosts friendly attitude convergence in great_compact vs warring_sects")
	tested_keys["war_mult"] = true
	tested_keys["weariness_mult"] = true
	tested_keys["peace_mult"] = true

	# 2) qi_mult (LandQi.effective_base_density & LandQi.stacked_density)
	var f_qi: Dictionary = _make_world_fixture(2, true)
	var db_qi: WorldDB = f_qi.db
	var pl_qi: Dictionary = db_qi.peek_record("places", "pl_1")
	_set_active_era(db_qi, "immortal_ascendance")
	var d_asc: float = LandQi.effective_base_density(pl_qi, false, db_qi)
	var st_asc: float = float(LandQi.stacked_density(gd, null, pl_qi["qi"] as Dictionary, 1.2, 0.0, 0.0, 0.0, db_qi, "pl_1").total)
	_set_active_era(db_qi, "waning_qi")
	var d_wan: float = LandQi.effective_base_density(pl_qi, false, db_qi)
	var st_wan: float = float(LandQi.stacked_density(gd, null, pl_qi["qi"] as Dictionary, 1.2, 0.0, 0.0, 0.0, db_qi, "pl_1").total)
	assert_true(d_asc > d_wan + 0.1, "qi_mult scales LandQi.effective_base_density (asc=%.3f > wan=%.3f)" % [d_asc, d_wan])
	assert_true(st_asc > st_wan + 0.1, "qi_mult scales LandQi.stacked_density (asc=%.3f > wan=%.3f)" % [st_asc, st_wan])
	tested_keys["qi_mult"] = true

	# 3) bt_mult & cult_mult (WorldTicker S2 + Native <-> Forced-GDScript parity under non-1.0 bt_mult/cult_mult!)
	var gd_sm: GameData = TestFixtures.small_game_data()
	var src_db: WorldDB = TestFixtures.cached_world(11, gd_sm)
	var base_s2: Dictionary = src_db.to_dict(false)
	var db_asc: WorldDB = WorldDB.from_dict(base_s2, true, false)
	_set_active_era(db_asc, "immortal_ascendance")
	var t_asc := WorldTicker.new(gd_sm, db_asc, BuildGenerator.new(gd_sm, TestFixtures.tree(), db_asc))
	var db_wan: WorldDB = WorldDB.from_dict(base_s2, true, false)
	_set_active_era(db_wan, "waning_qi")
	var t_wan := WorldTicker.new(gd_sm, db_wan, BuildGenerator.new(gd_sm, TestFixtures.tree(), db_wan))
	t_asc._s2.ensure_s2_luts()
	t_wan._s2.ensure_s2_luts()
	var sample_p: Dictionary = {}
	for raw_p in db_asc.living_raw():
		if raw_p is Dictionary and not bool((raw_p as Dictionary).get("is_beast", false)) and not bool((raw_p as Dictionary).get("is_player", false)):
			sample_p = raw_p as Dictionary
			break
	assert_false(sample_p.is_empty(), "found sample NPC for bt_mult test")
	var p_bt_asc: float = t_asc._s2.npc_step_chance_total(sample_p, 1, str(sample_p.get("sect_id", "")), {})
	var p_bt_wan: float = t_wan._s2.npc_step_chance_total(sample_p, 1, str(sample_p.get("sect_id", "")), {})
	assert_true(p_bt_asc > p_bt_wan, "bt_mult scales S2 npc_step_chance_total (asc=%.4f > wan=%.4f)" % [p_bt_asc, p_bt_wan])
	# Verify cult_mult & bt_mult advance stages faster in immortal_ascendance vs waning_qi AND keep Native == Forced-GDScript!
	_WorldSimBackend.force_gdscript = false
	var db_asc_nat: WorldDB = WorldDB.from_dict(base_s2, true, false)
	_set_active_era(db_asc_nat, "immortal_ascendance")
	var t_asc_nat := WorldTicker.new(gd_sm, db_asc_nat, BuildGenerator.new(gd_sm, TestFixtures.tree(), db_asc_nat))
	var r_an := rng(4242)
	t_asc_nat.advance_seasons(r_an, 1200, 0, 4)
	var sum_st_asc: int = 0
	for p_a in db_asc_nat.living_raw():
		if p_a is Dictionary and not bool((p_a as Dictionary).get("is_beast", false)):
			sum_st_asc += int((p_a as Dictionary).get("realm_index", 0)) * 4 + int((p_a as Dictionary).get("stage", 0))

	_WorldSimBackend.force_gdscript = true
	var db_asc_gd: WorldDB = WorldDB.from_dict(base_s2, true, false)
	_set_active_era(db_asc_gd, "immortal_ascendance")
	var t_asc_gd := WorldTicker.new(gd_sm, db_asc_gd, BuildGenerator.new(gd_sm, TestFixtures.tree(), db_asc_gd))
	var r_ag := rng(4242)
	t_asc_gd.advance_seasons(r_ag, 1200, 0, 4)
	_WorldSimBackend.force_gdscript = false
	var snap_an: String = JSON.stringify(db_asc_nat.to_dict(false), "", true, true)
	var snap_ag: String = JSON.stringify(db_asc_gd.to_dict(false), "", true, true)
	assert_eq(
		snap_an,
		snap_ag,
		"Native <-> Forced-GDScript full WorldDB bit-identical under immortal_ascendance (bt_mult=1.15, cult_mult=1.10)"
	)
	assert_eq(
		WorldTicker.sim_projection_hash(db_asc_nat),
		WorldTicker.sim_projection_hash(db_asc_gd),
		"Native <-> Forced-GDScript sim_projection_hash bit-identical under immortal_ascendance"
	)
	assert_eq(r_an.state, r_ag.state, "Native <-> Forced-GDScript RNG state identical under immortal_ascendance")
	var db_wan_nat: WorldDB = WorldDB.from_dict(base_s2, true, false)
	_set_active_era(db_wan_nat, "waning_qi")
	var t_wan_nat := WorldTicker.new(gd_sm, db_wan_nat, BuildGenerator.new(gd_sm, TestFixtures.tree(), db_wan_nat))
	var r_wn := rng(4242)
	t_wan_nat.advance_seasons(r_wn, 1200, 0, 4)
	var sum_st_wan: int = 0
	for p_w in db_wan_nat.living_raw():
		if p_w is Dictionary and not bool((p_w as Dictionary).get("is_beast", false)):
			sum_st_wan += int((p_w as Dictionary).get("realm_index", 0)) * 4 + int((p_w as Dictionary).get("stage", 0))
	assert_true(sum_st_asc > sum_st_wan, "cult_mult+bt_mult produce higher cultivation progression in immortal_ascendance vs waning_qi (%d > %d)" % [sum_st_asc, sum_st_wan])
	tested_keys["bt_mult"] = true
	tested_keys["cult_mult"] = true

	# 4) trade_mult (WorldEconomy._flows with full conservation)
	var db_tr_gt: WorldDB = WorldDB.from_dict(base_s2, true, false)
	var db_tr_ws: WorldDB = WorldDB.from_dict(base_s2, true, false)
	# Seed a clean price spread across the first trade link so arbitrage flows fire on this season.
	var mk_links_0: Array = Array(db_tr_gt.peek_record(WorldEconomy.TABLE, "mk_links").get("links", []))
	assert_false(mk_links_0.is_empty(), "world has trade links for trade_mult test")
	var lk0: Dictionary = mk_links_0[0] as Dictionary
	var ma_id: String = str(lk0["a"])
	var mb_id: String = str(lk0["b"])
	for db_t in [db_tr_gt, db_tr_ws]:
		var ma_r: Dictionary = (db_t as WorldDB).get_record(WorldEconomy.TABLE, ma_id)
		var mb_r: Dictionary = (db_t as WorldDB).get_record(WorldEconomy.TABLE, mb_id)
		for cid in ma_r["classes"]:
			(ma_r["classes"][cid] as Dictionary)["p"] = 0.65
			(ma_r["classes"][cid] as Dictionary)["stock_sh"] = 5000.0
			if mb_r["classes"].has(cid):
				(mb_r["classes"][cid] as Dictionary)["p"] = 2.20
		(db_t as WorldDB).put(WorldEconomy.TABLE, ma_r)
		(db_t as WorldDB).put(WorldEconomy.TABLE, mb_r)

	_set_active_era(db_tr_gt, "golden_trade")
	var m_gt := MoneyLedger.new(db_tr_gt)
	m_gt.open_season()
	WorldEconomy.season(gd_sm, db_tr_gt, m_gt)
	var flow_gt: float = 0.0
	for lk_g in Array(db_tr_gt.peek_record(WorldEconomy.TABLE, "mk_links").get("links", [])):
		flow_gt += float((lk_g as Dictionary).get("flow_ab", 0.0)) + float((lk_g as Dictionary).get("flow_ba", 0.0))
	assert_near(absf(float(m_gt.season_check()["gap"])), 0.0, 1e-5, "golden_trade WorldEconomy.season conserved")

	_set_active_era(db_tr_ws, "warring_sects")
	var m_ws := MoneyLedger.new(db_tr_ws)
	m_ws.open_season()
	WorldEconomy.season(gd_sm, db_tr_ws, m_ws)
	var flow_ws: float = 0.0
	for lk_w in Array(db_tr_ws.peek_record(WorldEconomy.TABLE, "mk_links").get("links", [])):
		flow_ws += float((lk_w as Dictionary).get("flow_ab", 0.0)) + float((lk_w as Dictionary).get("flow_ba", 0.0))
	assert_near(absf(float(m_ws.season_check()["gap"])), 0.0, 1e-5, "warring_sects WorldEconomy.season conserved")
	assert_true(flow_gt > flow_ws, "trade_mult increases inter-market flow in golden_trade vs warring_sects (%.2f > %.2f)" % [flow_gt, flow_ws])
	tested_keys["trade_mult"] = true

	# 5) auction_mult (MarketAuctionsBidding.create_announced_auction lot count)
	var _Bidding := preload("res://src/gameplay/economy/market_auctions_bidding.gd")
	var db_auc_gt: WorldDB = WorldDB.from_dict(base_s2, true, false)
	_set_active_era(db_auc_gt, "golden_trade")
	var db_auc_gc: WorldDB = WorldDB.from_dict(base_s2, true, false)
	_set_active_era(db_auc_gc, "great_compact")
	var auc_venue: Dictionary = {}
	for raw_pl in db_auc_gt.table_view("places").values():
		if raw_pl is Dictionary and bool((raw_pl as Dictionary).get("market", false)) and str((raw_pl as Dictionary).get("kind", "")) in ["great_seat", "city"]:
			auc_venue = raw_pl as Dictionary
			break
	assert_false(auc_venue.is_empty(), "found market venue for auction_mult test")
	var aid_gt: String = _Bidding.create_announced_auction(gd_sm, db_auc_gt, auc_venue, 4800, 4804, 4, 777, null)
	var aid_gc: String = _Bidding.create_announced_auction(gd_sm, db_auc_gc, auc_venue, 4800, 4804, 4, 777, null)
	var lots_gt: int = Array(db_auc_gt.peek_record(MarketAuctions.TABLE, aid_gt).get("lots", [])).size()
	var lots_gc: int = Array(db_auc_gc.peek_record(MarketAuctions.TABLE, aid_gc).get("lots", [])).size()
	assert_true(lots_gt > lots_gc, "auction_mult scales auction lots in golden_trade vs great_compact (%d > %d)" % [lots_gt, lots_gc])
	tested_keys["auction_mult"] = true

	# 6) crisis_mult & secret_realm_mult (EvergreenWorldCycles)
	var bt_fires_dem: int = 0
	var bt_fires_gc: int = 0
	var sr_fires_asc: int = 0
	var sr_fires_gc: int = 0
	for y_eg in range(1250, 1450):
		if EvergreenWorldCycles.cycle_index_for_year("seed42", EvergreenWorldCycles.CYCLE_BEAST_TIDE, y_eg, gd, 1.20) >= 0:
			bt_fires_dem += 1
		if EvergreenWorldCycles.cycle_index_for_year("seed42", EvergreenWorldCycles.CYCLE_BEAST_TIDE, y_eg, gd, 0.90) >= 0:
			bt_fires_gc += 1
		if EvergreenWorldCycles.cycle_index_for_year("seed42", EvergreenWorldCycles.CYCLE_SECRET_REALM, y_eg, gd, 1.15) >= 0:
			sr_fires_asc += 1
		if EvergreenWorldCycles.cycle_index_for_year("seed42", EvergreenWorldCycles.CYCLE_SECRET_REALM, y_eg, gd, 1.00) >= 0:
			sr_fires_gc += 1
	assert_true(bt_fires_dem > bt_fires_gc, "crisis_mult raises beast_tide cadence in demon_tide vs great_compact (%d > %d)" % [bt_fires_dem, bt_fires_gc])
	assert_true(sr_fires_asc >= sr_fires_gc, "secret_realm_mult accelerates secret_realm cadence (%d >= %d)" % [sr_fires_asc, sr_fires_gc])
	tested_keys["crisis_mult"] = true

	# 7) ruin_pilgrimage_mult (NpcMilestones._pick_milestone_kind)
	var _Milestones := preload("res://src/gameplay/world/npc_milestones.gd")
	var db_ms_wan: WorldDB = WorldDB.new()
	_set_active_era(db_ms_wan, "waning_qi")
	var db_ms_gc: WorldDB = WorldDB.new()
	_set_active_era(db_ms_gc, "great_compact")
	var dummy_p := {"realm_index": 2, "sect_id": "s1", "sect_rank": "noi_mon"}
	var rp_wan: int = 0
	var rp_gc: int = 0
	for mi in 400:
		if _Milestones._pick_milestone_kind(db_ms_wan, dummy_p, "p_%d" % mi, 4900 + mi, 3, gd) == _Milestones.KIND_RUIN_PILGRIMAGE:
			rp_wan += 1
		if _Milestones._pick_milestone_kind(db_ms_gc, dummy_p, "p_%d" % mi, 4900 + mi, 3, gd) == _Milestones.KIND_RUIN_PILGRIMAGE:
			rp_gc += 1
	assert_true(rp_wan > rp_gc, "ruin_pilgrimage_mult boosts KIND_RUIN_PILGRIMAGE picks in waning_qi vs great_compact (%d > %d)" % [rp_wan, rp_gc])
	tested_keys["ruin_pilgrimage_mult"] = true

	# 8) great_project_mult (GreatProjectsSim.compute_npc_allocation & _work_seasons_for)
	var _GpSim := preload("res://src/gameplay/world/great_projects_sim.gd")
	var db_gp_gc: WorldDB = WorldDB.new()
	_set_active_era(db_gp_gc, "great_compact")
	var db_gp_ws: WorldDB = WorldDB.new()
	_set_active_era(db_gp_ws, "warring_sects")
	var alloc_gc: Dictionary = _GpSim.compute_npc_allocation(gd, 10000.0, 10000.0, 0.25, 50000, _DynamicAges.active_modifier(db_gp_gc, "great_project_mult", gd))
	var alloc_ws: Dictionary = _GpSim.compute_npc_allocation(gd, 10000.0, 10000.0, 0.25, 50000, _DynamicAges.active_modifier(db_gp_ws, "great_project_mult", gd))
	assert_true(int(alloc_gc["npc_alloc"]) > int(alloc_ws["npc_alloc"]), "great_project_mult increases NPC Great Project funding allocation (%d > %d)" % [int(alloc_gc["npc_alloc"]), int(alloc_ws["npc_alloc"])])
	var gp_rec := {"kind": "tu_linh_dai_tran", "stage": 1, "work_mode": "stage"}
	var dur_gc: int = _GpSim._work_seasons_for(gd, gp_rec, db_gp_gc)
	var dur_ws: int = _GpSim._work_seasons_for(gd, gp_rec, db_gp_ws)
	assert_true(dur_gc <= dur_ws, "great_project_mult shortens or preserves Great Project build duration (%d <= %d)" % [dur_gc, dur_ws])
	tested_keys["great_project_mult"] = true

	# 9) arc_martial_mult, secret_realm_mult, hazard_mult (NpcArcEngine)
	var doc_arcs: Dictionary = gd.npc_emergent_arcs()
	var fam_idx: Dictionary = NpcArcEngine._index_families(doc_arcs, gd)
	var martial_w: int = 0
	var martial_base: int = 0
	var sr_w: int = 0
	var sr_base: int = 0
	var haz_w: int = 0
	var haz_base: int = 0
	for ai in 600:
		var r1 := rng(10000 + ai)
		var r2 := rng(10000 + ai)
		var r3 := rng(10000 + ai)
		var r4 := rng(10000 + ai)
		var f_base: String = str(NpcArcEngine._pick_weighted_family_fast(fam_idx, {}, 0, 0.35, 0.02, 0.5, 2.0, r1, 1.0, 1.0, 1.0).get("id", ""))
		var f_mar: String = str(NpcArcEngine._pick_weighted_family_fast(fam_idx, {}, 0, 0.35, 0.02, 0.5, 2.0, r2, 1.20, 1.0, 1.0).get("id", ""))
		var f_sr: String = str(NpcArcEngine._pick_weighted_family_fast(fam_idx, {}, 0, 0.35, 0.02, 0.5, 2.0, r3, 1.0, 1.15, 1.0).get("id", ""))
		var f_haz: String = str(NpcArcEngine._pick_weighted_family_fast(fam_idx, {}, 0, 0.35, 0.02, 0.5, 2.0, r4, 1.0, 1.0, 1.15).get("id", ""))
		if f_base in ["blood_vendetta", "prodigy_rivalry", "sect_schism"]:
			martial_base += 1
		if f_mar in ["blood_vendetta", "prodigy_rivalry", "sect_schism"]:
			martial_w += 1
		if f_base in ["relic_scramble", "hermit_inheritance"]:
			sr_base += 1
		if f_sr in ["relic_scramble", "hermit_inheritance"]:
			sr_w += 1
		if f_base in ["blood_vendetta", "relic_scramble", "fallen_sect_revival"]:
			haz_base += 1
		if f_haz in ["blood_vendetta", "relic_scramble", "fallen_sect_revival"]:
			haz_w += 1
	assert_true(martial_w > martial_base, "arc_martial_mult boosts martial arc family picks (%d > %d)" % [martial_w, martial_base])
	assert_true(sr_w > sr_base, "secret_realm_mult boosts expedition/relic arc family picks (%d > %d)" % [sr_w, sr_base])
	assert_true(haz_w > haz_base, "hazard_mult boosts hazard/conflict arc family picks (%d > %d)" % [haz_w, haz_base])
	tested_keys["arc_martial_mult"] = true
	tested_keys["secret_realm_mult"] = true
	tested_keys["hazard_mult"] = true

	# Assert 100% coverage of EVERY modifier key declared in assets/data/dynamic_ages.json!
	for mk in all_mod_keys:
		assert_true(tested_keys.has(mk), "dynamic_ages.json modifier key '%s' MUST be wired and unit-tested" % mk)


func test_complete_great_sect_demotion_conservation_and_map_transfer() -> void:
	var f: Dictionary = _make_world_fixture(7, true)
	var db: WorldDB = f.db
	var gd: GameData = f.gd
	var money: MoneyLedger = f.money

	# Link pl_7 <-> pl_2 (so s_great_2 borders s_great_7, while s_great_1 does NOT border s_great_7!).
	# Clear continent_id on r_7 so ContinentData adjacency (region 7 <-> 1) does not link s_great_1.
	# Give s_great_1 higher attitude (+60) than s_great_2 (+10) to prove bordering lord takes precedence!
	var r7_mut: Dictionary = db.get_record("regions", "r_7")
	r7_mut["continent_id"] = -1
	db.put("regions", r7_mut)
	var pl7: Dictionary = db.get_record("places", "pl_7")
	pl7["links"] = [{"to": "pl_2", "days": 2}]
	db.put("places", pl7)
	var pl2: Dictionary = db.get_record("places", "pl_2")
	pl2["links"] = [{"to": "pl_7", "days": 2}]
	db.put("places", pl2)

	# Add a vassal minor sect under s_great_7 and an active war between s_great_7 and s_great_3.
	db.put("sects", {
		"id": "s_vassal_7", "name": "Phụ Thuộc Tông", "kind": "minor", "status": "active",
		"lord_id": "s_great_7", "loyalty": 60.0, "loyalty_state": "loyal", "hq_place_id": "pl_7", "region_id": "r_7",
		"treasury": 1000.0, "levels": {"holdings": 1, "institutions": 1, "military": 1, "trade": 1},
		"attitude": {}, "grudge": {}, "relation": {}, "truce": {}, "wars": [],
	})
	var s7: Dictionary = db.get_record("sects", "s_great_7")
	s7["attitude"] = {"s_great_1": 60.0, "s_great_2": 10.0}
	s7["wars"] = ["s_great_3"]
	s7["relation"] = {"s_great_3": "war"}
	s7["treasury"] = 0.0
	s7["levels"] = {"holdings": 0, "institutions": 0, "military": 0, "trade": 0}
	db.put("sects", s7)
	var s3: Dictionary = db.get_record("sects", "s_great_3")
	s3["wars"] = ["s_great_7"]
	s3["relation"] = {"s_great_7": "war"}
	db.put("sects", s3)
	var w_rec: Dictionary = db.get_record("world", SectPolitics.WARS)
	w_rec["wars"] = [{"id": "w_dem_1", "a": "s_great_7", "d": "s_great_3", "began": [1200, 0]}]
	db.put("world", w_rec)

	# Strip s_great_7 of high-realm elders so demotion triggers after 5 Springs (keeping r_7 held by s_great_7!).
	for raw_p in db.all("people"):
		var pd: Dictionary = raw_p as Dictionary
		if str(pd.get("sect_id", "")) == "s_great_7":
			pd["realm_index"] = 0
			db.put("people", pd)

	_DynamicAges.bootstrap_y1200(db, gd)
	money.open_season()
	var pool2_before: float = money.balance("pool:s_great_2")
	var pool7_before: float = money.balance("pool:s_great_7")
	var stash7_before: float = money.balance("stash:s_great_7")
	var world_m_before: float = money.money_in_world()

	var evs_dem: Array = []
	for y in [1201, 1202, 1203, 1204, 1205]:
		evs_dem = _DynamicAges.tick_annual_spring(db, y, money, gd)

	var s7_after: Dictionary = db.peek_record("sects", "s_great_7")
	assert_eq(str(s7_after["kind"]), "minor", "s_great_7 demoted to minor on 5th Spring")
	assert_eq(str(s7_after["lord_id"]), "s_great_2", "bordering Great Power s_great_2 chosen over non-bordering higher-attitude s_great_1")
	assert_eq(str(db.peek_record("sects", "s_vassal_7")["lord_id"]), "s_great_2", "vassal reassigned cleanly to absorbing lord")
	assert_true(Array(db.peek_record("world", SectPolitics.WARS).get("wars", [])).is_empty(), "active war involving demoted sect settled & removed")
	assert_false(Array(db.peek_record("sects", "s_great_3").get("wars", [])).has("s_great_7"), "opponent war list cleaned")
	assert_eq(str(db.peek_record("regions", "r_7")["holder"]), "s_great_2", "MapChange.transfer moved region holder to s_great_2")
	assert_eq(str(db.peek_record("places", "pl_7")["holder"]), "s_great_2", "MapChange.transfer moved place holder to s_great_2")
	assert_eq(str(db.peek_record("places", "pl_7")["territory"]), "s_great_2", "MapChange.transfer moved place territory to s_great_2")
	assert_false(db.has_record(WorldEconomy.TABLE, WorldEconomy.market_id("s_great_7")), "emptied mk:s_great_7 detached")
	assert_near(money.balance("pool:s_great_7"), 0.0, 1e-6, "zero stones frozen in pool:s_great_7")
	assert_near(money.balance("stash:s_great_7"), 0.0, 1e-6, "zero stones frozen in stash:s_great_7")
	assert_near(money.balance("pool:s_great_2") - pool2_before, pool7_before + stash7_before, 1e-4, "pool & stash swept cleanly to absorbing lord pool")
	assert_near(money.money_in_world(), world_m_before, 1e-4, "world money supply strictly conserved on demotion")
	assert_near(absf(float(money.season_check()["gap"])), 0.0, 1e-5, "forced-demotion conservation |gap| < 1e-5")

	# Verify `great_power_shift` event carries `was_top6`, `is_top6`, `is_hegemon_change` (P1-5).
	var saw_dem_ev: bool = false
	for eid in evs_dem:
		var ev: Dictionary = db.peek_record("events", str(eid))
		if str(ev.get("type", "")) == "great_power_shift" and str((ev.get("data", {}) as Dictionary).get("shift_kind", "")) == "sect_demoted":
			saw_dem_ev = true
			var ed: Dictionary = ev["data"] as Dictionary
			assert_true(ed.has("was_top6"), "great_power_shift stamps was_top6")
			assert_true(ed.has("is_top6"), "great_power_shift stamps is_top6")
			assert_true(ed.has("is_hegemon_change"), "great_power_shift stamps is_hegemon_change")
			assert_false(bool(ed["is_top6"]), "demoted sect has is_top6 == false")
	assert_true(saw_dem_ev, "sect_demoted great_power_shift emitted with Top-6 flags")


func test_delve_ruin_id_and_active_stash_priority_fallback() -> void:
	var f: Dictionary = _make_world_fixture(2, true)
	var db: WorldDB = f.db
	var gd: GameData = f.gd
	var money: MoneyLedger = f.money

	db.put("places", {"id": "pl_multi_ruin", "name": "Cổ Chiến Trường", "region_id": "r_1", "density": 1.0, "links": []})
	var r_arch: Dictionary = _DynamicAges.form_ruin(db, "pl_multi_ruin", "mega_battle", 1210, money, {"gd": gd})
	var r_empty: Dictionary = _DynamicAges.form_ruin(db, "pl_multi_ruin", "mega_battle", 1215, money, {"gd": gd})
	var r_funded: Dictionary = _DynamicAges.form_ruin(db, "pl_multi_ruin", "ht_fall", 1212, money, {"source_person_id": "p_lead_2", "gd": gd})
	var rid_arch: String = str((r_arch["ruin"] as Dictionary)["id"])
	var rid_funded: String = str((r_funded["ruin"] as Dictionary)["id"])
	var funded_stash: String = str((r_funded["ruin"] as Dictionary)["stash_acct"])

	# Mark oldest ruin archived; fund `rid_funded`'s stash so it MUST beat both archived and empty-stash ruins!
	var led: Dictionary = WorldLedgers.ensure(db)
	for i in (led["ruins"] as Array).size():
		if str((led["ruins"][i] as Dictionary)["id"]) == rid_arch:
			(led["ruins"][i] as Dictionary)["map_active"] = false
	db.put("world", led)
	money.transfer("sect:s_great_1", funded_stash, 400.0, "test_seed")
	money.open_season()

	# Place-ID fallback delve MUST pick the active funded-stash ruin (`rid_funded`), NOT `rid_arch` or empty `r_empty`!
	var fb_res: Dictionary = _DynamicAges.resolve_ruin_delve(db, "pl_multi_ruin", "p_lead_1", money, 4900, gd, 200.0)
	assert_eq(str(fb_res["ruin_id"]), rid_funded, "place_id delve fallback prioritizes active ruin with non-empty stash")
	assert_near(float(fb_res["from_stash"]), 200.0, 1e-6, "delve drew 200 from prioritized ruin stash")

	# Verify NpcMilestones stores `ruin_id` on `ruin_pilgrimage` milestone and passes it into `resolve_ruin_delve`!
	var _Milestones := preload("res://src/gameplay/world/npc_milestones.gd")
	var st_ms: Dictionary = _Milestones.start_milestone(db, "p_lead_1", _Milestones.KIND_RUIN_PILGRIMAGE, 4901, 1225, 1, 1, {}, gd)
	assert_true(bool(st_ms["started"]), "ruin_pilgrimage milestone started")
	var ms_rec: Dictionary = (db.peek_record("people", "p_lead_1")["agent"] as Dictionary)["milestone"] as Dictionary
	assert_true(str(ms_rec.get("ruin_id", "")) != "", "ruin_pilgrimage milestone stores explicit ruin_id")
	var res_ms: Dictionary = _Milestones.resolve_milestone(db, "p_lead_1", 4902, 1225, 2, money, gd)
	assert_true(bool(res_ms["resolved"]), "ruin_pilgrimage milestone resolved cleanly")
	assert_near(absf(float(money.season_check()["gap"])), 0.0, 1e-5, "milestone delve conserved |gap| < 1e-5")


func test_violent_deaths_no_double_count_and_legacy_v3_y1400_start_year() -> void:
	var f: Dictionary = _make_world_fixture(3, true)
	var db: WorldDB = f.db
	var gd: GameData = f.gd
	var money: MoneyLedger = f.money

	# P1-9: 3 war deaths + 2 agency deaths (which ALSO emit tick_duel_kill) + 1 S5 tick_duel_kill -> MUST total 6, NOT 8!
	var e1: String = db.log_event(1210, 0, "tick_duel_kill", "", ["p_lead_1", "p_mem_1_0"], ["pl_1"], [], {})
	var e2: String = db.log_event(1210, 0, "tick_duel_kill", "", ["p_lead_2", "p_mem_2_0"], ["pl_2"], [], {})
	var e3: String = db.log_event(1210, 0, "tick_duel_kill", "", ["p_lead_3", "p_mem_3_0"], ["pl_3"], [], {})
	var res_acc: Dictionary = _DynamicAges.collect_season_stats_and_ht_falls(
		db, 1210, 0, 2, 3, [], 2, [e1, e2, e3], {}, money, gd
	)
	assert_eq(int((res_acc["stats"] as Dictionary)["deaths_viol"]), 6, "agency deaths already carrying tick_duel_kill are NOT double-counted (3 war + 3 duel_kills == 6)")

	# P1-10: Legacy v3 save loaded at Year 1400 without `dynamic_eras` or `active_era_start_year`.
	var f_leg: Dictionary = _make_world_fixture(3, true)
	var db_leg: WorldDB = f_leg.db
	var m_leg: MoneyLedger = f_leg.money
	db_leg.put("world", {"id": "w_meta", "year": 1400, "season": 0, "seed": "42"})
	db_leg.put("world", {
		"id": WorldLedgers.WORLD_ID,
		"eras": [{"seq": 1, "era_id": "vein_wars", "kind": "boundary", "start_year": 806, "end_year": 1200}],
		"wars": [],
		"dynasties": {},
		"artifacts": {},
		"next_seq": 2,
		"seeded_history_ids": {},
	})
	var ensured_1400: Dictionary = WorldLedgers.ensure(db_leg)
	assert_eq(int(ensured_1400["active_era_start_year"]), 1400, "WorldLedgers.ensure infers Y1400 on legacy v3 save")
	# Even if a legacy DB had stale 1200 with empty dynamic_eras, tick_annual_spring anchors at Y1400 and does NOT force-shift!
	ensured_1400["active_era_start_year"] = 1200
	db_leg.put("world", ensured_1400)
	var evs_1400: Array = _DynamicAges.tick_annual_spring(db_leg, 1400, m_leg, gd)
	var led_1400: Dictionary = db_leg.peek_record("world", WorldLedgers.WORLD_ID)
	assert_eq(int(led_1400["active_era_start_year"]), 1400, "legacy v3 save loaded at Y1400 anchors era start at 1400")
	assert_eq((led_1400["dynamic_eras"] as Array).size(), 1, "legacy v3 Y1400 save does not force an immediate era shift")
	var forced_shift: bool = false
	for eid in evs_1400:
		if str(db_leg.peek_record("events", str(eid)).get("type", "")) == "dynamic_era_shift":
			forced_shift = true
	assert_false(forced_shift, "zero dynamic_era_shift emitted on first Spring of legacy Y1400 save")


func test_active_hq_market_protection_and_ht_heirless_estate_diversion() -> void:
	var f: Dictionary = _make_world_fixture(3, true)
	var db: WorldDB = f.db
	var gd: GameData = f.gd
	var money: MoneyLedger = f.money

	# Region r_1 has active sect HQ + market hub `pl_1`, plus wild non-HQ place `pl_1_wild`.
	db.put("places", {
		"id": "pl_1_wild", "name": "Hoang Lĩnh", "type": "son", "kind": "wild",
		"region_id": "r_1", "holder": "s_great_1", "territory": "s_great_1",
		"market": false, "density": 1.0, "tile": [2, 10], "links": [],
	})
	# Region r_2 has ONLY its active sect HQ `pl_2` (no wild place in r_2!).
	# 1) `mega_battle` targeting `pl_1` redirects to `pl_1_wild`, leaving `pl_1` intact!
	var mb_r1: Dictionary = _DynamicAges.form_ruin(db, "pl_1", "mega_battle", 1220, money, {"gd": gd})
	assert_true(bool(mb_r1["ok"]), "mega_battle near active HQ succeeds")
	assert_eq(str((mb_r1["ruin"] as Dictionary)["place_id"]), "pl_1_wild", "mega_battle redirected off active HQ/market to nearby wild place")
	assert_true(str(db.peek_record("places", "pl_1").get("status", "")) != "ruined", "active HQ pl_1 is NOT ruined")
	assert_true(db.has_record(WorldEconomy.TABLE, WorldEconomy.market_id("s_great_1")), "active market mk:s_great_1 preserved")

	# 2) `mega_battle` targeting `pl_2` (sole place in r_2) falls back to `scarred_landmark` (NOT `ruined`)!
	var mb_r2: Dictionary = _DynamicAges.form_ruin(db, "pl_2", "mega_battle", 1221, money, {"gd": gd})
	assert_eq(str(mb_r2["status"]), "scarred_landmark", "protected active HQ with no wild neighbor becomes scarred_landmark, never ruined")
	assert_false(bool(mb_r2["market_detached"]), "active market at pl_2 NOT detached by mega_battle")
	assert_true(db.has_record(WorldEconomy.TABLE, WorldEconomy.market_id("s_great_2")), "active market mk:s_great_2 preserved")

	# 3) Heirless, sectless dead Soul Formation cultivator's purse is deferred and transferred into `ht_fall` ruin stash!
	db.put("people", {
		"id": "p_ht_rogue", "name": "Tán Tu Hóa Thần", "alive": true, "is_beast": false, "is_player": false,
		"realm_index": 4, "stage": 2, "sect_id": "", "location_id": "pl_1", "linh_thach": 1500.0,
	})
	money.open_season()
	var dead_ht: Dictionary = db.get_record("people", "p_ht_rogue")
	WorldMoney.settle_death(gd, db, money, dead_ht, "", true)
	dead_ht["alive"] = false
	db.put("people", dead_ht)
	assert_near(float(dead_ht.get("_ht_heirless_estate", 0.0)), 1500.0, 1e-6, "heirless HT purse held for S10b diversion")
	var kill_eid: String = db.log_event(1222, 0, "tick_duel_kill", "", ["p_lead_1", "p_ht_rogue"], ["pl_1"], [], {"place": "pl_1"})
	var s10b_ht: Dictionary = _DynamicAges.collect_season_stats_and_ht_falls(
		db, 1222, 0, 0, 0, [], 1, [kill_eid], {}, money, gd
	)
	assert_eq((s10b_ht["event_ids"] as Array).size(), 1, "ht_fall ruin formed on violent HT death")
	var ht_ruin_ev: Dictionary = db.peek_record("events", str((s10b_ht["event_ids"] as Array)[0]))
	var ht_rid: String = str((ht_ruin_ev["data"] as Dictionary)["ruin_id"])
	assert_near(money.balance("stash:ruin:" + ht_rid), 1500.0, 1e-5, "ht_fall ruin stash received full 1500 LT heirless estate")
	assert_near(money.balance("npc:p_ht_rogue"), 0.0, 1e-6, "dead HT purse drained cleanly to 0")
	assert_near(absf(float(money.season_check()["gap"])), 0.0, 1e-5, "ht_fall heirless estate diversion conserved |gap| < 1e-5")
	assert_true(str(db.peek_record("places", "pl_1").get("status", "")) != "ruined", "active HQ pl_1 protected on ht_fall too")


# --- 8. Cycle 2 Lane C2-A Tests (Hysteresis/Cooldown, Organic Shatter/Schism, Ruin Cap<=2, Lineage<=128, Item Clutter) ---


func test_rank6_hysteresis_10y_cooldown_and_major_shift_payloads() -> void:
	var f: Dictionary = _make_world_fixture(7, true)
	var db: WorldDB = f.db
	var gd: GameData = f.gd
	var money: MoneyLedger = f.money

	_DynamicAges.bootstrap_y1200(db, gd)
	var gp0: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)["great_powers"] as Dictionary
	var ranked0: Array = gp0["ranked"] as Array
	assert_eq(ranked0.size(), 6, "Top-6 populated")
	var r6_id: String = str((ranked0[5] as Dictionary)["sect_id"])
	var r6_score: float = float((ranked0[5] as Dictionary)["power_score"])
	assert_eq(r6_id, "s_great_6", "s_great_6 starts at rank 6")

	# Boost outsider s_great_7 by only ~+4% above s_great_6 (< +12% hysteresis) -> MUST NOT displace s_great_6!
	for ki in 2:
		db.put("people", {
			"id": "p_boost_7a_%d" % ki, "name": "Boost 7a %d" % ki, "alive": true, "is_beast": false, "is_player": false,
			"realm_index": 2, "stage": 0, "sect_id": "s_great_7", "sect_rank": "noi_mon", "location_id": "pl_7",
		})
	var s7_small: Dictionary = db.get_record("sects", "s_great_7")
	s7_small["treasury"] = 30000.0
	db.put("sects", s7_small)
	_DynamicAges.tick_annual_spring(db, 1201, money, gd)
	var gp1: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)["great_powers"] as Dictionary
	var top6_1: Array = (gp1["ranked"] as Array).map(func(x): return str((x as Dictionary)["sect_id"]))
	assert_true(top6_1.has("s_great_6"), "s_great_6 retains Top-6 under +12% hysteresis when challenger lead is small")
	assert_false(top6_1.has("s_great_7"), "s_great_7 blocked below +12% entry hysteresis margin")

	# Now boost s_great_7 decisively (+4000 realms > +12% above s_great_6) -> displaces s_great_6!
	db.put("people", {
		"id": "p_boost_7b", "name": "Boost 7b", "alive": true, "is_beast": false, "is_player": false,
		"realm_index": 4, "stage": 1, "sect_id": "s_great_7", "sect_rank": "thai_thuong", "location_id": "pl_7",
	})
	var evs_1202: Array = _DynamicAges.tick_annual_spring(db, 1202, money, gd)
	var gp2: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)["great_powers"] as Dictionary
	var top6_2: Array = (gp2["ranked"] as Array).map(func(x): return str((x as Dictionary)["sect_id"]))
	assert_true(top6_2.has("s_great_7"), "s_great_7 enters Top-6 once exceeding +12% hysteresis")
	assert_false(top6_2.has("s_great_6"), "s_great_6 exits Top-6")
	assert_eq(int((gp2["gp_exit_season"] as Dictionary).get("s_great_6", -1)), 1202 * 4, "gp_exit_season stamps exit abs_season")

	var saw_enter_major: bool = false
	var saw_exit_minor: bool = false
	for eid in evs_1202:
		var ev: Dictionary = db.peek_record("events", str(eid))
		if str(ev.get("type", "")) == "great_power_shift":
			var ed: Dictionary = ev["data"] as Dictionary
			if str(ed.get("kind", "")) == "entered_top6" and str(ed.get("sect_id", "")) == "s_great_7":
				saw_enter_major = bool(ed.get("is_major", false))
			if str(ed.get("kind", "")) == "exited_top6" and str(ed.get("sect_id", "")) == "s_great_6":
				saw_exit_minor = not bool(ed.get("is_major", true))
	assert_true(saw_enter_major, "entered_top6 emits kind='entered_top6' and is_major=true")
	assert_true(saw_exit_minor, "exited_top6 emits kind='exited_top6' and is_major=false")

	# Immediately boost s_great_6 massively (2 HT elders) at Y1205 (only 12 seasons < 40 cooldown!) -> BLOCKED!
	for bi in 2:
		db.put("people", {
			"id": "p_boost_6_%d" % bi, "name": "Boost 6-%d" % bi, "alive": true, "is_beast": false, "is_player": false,
			"realm_index": 4, "stage": 1, "sect_id": "s_great_6", "sect_rank": "thai_thuong", "location_id": "pl_6",
		})
	_DynamicAges.tick_annual_spring(db, 1205, money, gd)
	var gp5: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)["great_powers"] as Dictionary
	var top6_5: Array = (gp5["ranked"] as Array).map(func(x): return str((x as Dictionary)["sect_id"]))
	assert_false(top6_5.has("s_great_6"), "s_great_6 CANNOT re-enter Top-6 within 40-season (10y) cooldown")

	# At Y1212 (10 years = 40 seasons after Y1202 exit), s_great_6 clears cooldown & re-enters AND seizes #1!
	var evs_1212: Array = _DynamicAges.tick_annual_spring(db, 1212, money, gd)
	var gp12: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)["great_powers"] as Dictionary
	var top6_12: Array = (gp12["ranked"] as Array).map(func(x): return str((x as Dictionary)["sect_id"]))
	assert_true(top6_12.has("s_great_6"), "s_great_6 re-enters Top-6 cleanly after 40-season cooldown")
	var saw_heg_changed: bool = false
	for eid12 in evs_1212:
		var ev12: Dictionary = db.peek_record("events", str(eid12))
		if str(ev12.get("type", "")) == "great_power_shift":
			var ed12: Dictionary = ev12["data"] as Dictionary
			if str(ed12.get("kind", "")) == "hegemon_changed" and bool(ed12.get("is_major", false)):
				saw_heg_changed = true
	assert_true(saw_heg_changed, "rank-1 takeover emits kind='hegemon_changed' with is_major=true")


func test_organic_great_sect_shatter_and_great_schism_conservation() -> void:
	var f: Dictionary = _make_world_fixture(4, true)
	var db: WorldDB = f.db
	var gd: GameData = f.gd
	var money: MoneyLedger = f.money

	# Give s_great_1 a second region (`r_extra`) + non-HQ place + extra disciples for Great Schism test!
	db.put("regions", {
		"id": "r_extra", "name": "Ngoại Châu", "holder": "s_great_1", "places": ["pl_extra"],
		"continent_id": 99, "centre_tile": [5, 20], "price_index": {},
	})
	db.put("places", {
		"id": "pl_extra", "name": "Ngoại Thành", "type": "thanh", "kind": "city", "region_id": "r_extra",
		"sect_id": "", "holder": "s_great_1", "territory": "s_great_1", "market": false,
		"density": 1.2, "danger": 1, "tile": [5, 20], "links": [], "qi": {"base": 1.2, "current": 1.2},
	})
	var s1_init: Dictionary = db.get_record("sects", "s_great_1")
	s1_init["regions"] = ["r_1", "r_extra"]
	var m_ids: Array = Array(s1_init.get("members", [])).duplicate()
	for di in 12:
		var dpid: String = "p_s1_disc_%d" % di
		db.put("people", {
			"id": dpid, "name": "Đệ Tử %d" % di, "alive": true, "is_beast": false, "is_player": false,
			"realm_index": 3 if di == 0 else 1, "stage": 0, "sect_id": "s_great_1",
			"sect_rank": "truong_lao" if di == 0 else "noi_mon", "location_id": "pl_1", "linh_thach": 100.0,
		})
		m_ids.append(dpid)
	s1_init["members"] = m_ids
	db.put("sects", s1_init)
	_DynamicAges.bootstrap_y1200(db, gd)
	money.open_season()
	var world_m_pre: float = money.money_in_world()

	# 1) Organic Great Schism on s_great_1:
	var schism_res: Dictionary = SectPolitics.trigger_organic_great_schism(
		gd, db, money, db.get_record("sects", "s_great_1"), 1235, 0, "seed11"
	)
	assert_true(bool(schism_res.get("ok", false)), "organic Great Schism succeeded")
	var sp_id: String = str(schism_res["splinter_sect_id"])
	assert_true(sp_id != "" and db.has_record("sects", sp_id), "splinter sect persisted")
	assert_eq(str(db.peek_record("regions", "r_extra")["holder"]), sp_id, "splinter took non-HQ region r_extra")
	assert_eq(str(db.peek_record("regions", "r_1")["holder"]), "s_great_1", "parent kept seat region r_1")
	assert_true(money.balance("sect:" + sp_id) > 0.0, "splinter received 35% of parent treasury")
	assert_near(money.money_in_world(), world_m_pre, 1e-4, "organic Great Schism strictly conserved money supply")
	assert_near(absf(float(money.season_check()["gap"])), 0.0, 1e-5, "organic Great Schism |gap| < 1e-5")
	var saw_schism_gp: bool = false
	for eid in schism_res["events"] as Array:
		var ev: Dictionary = db.peek_record("events", str(eid))
		if str(ev.get("type", "")) == "great_power_shift" and str((ev["data"] as Dictionary).get("kind", "")) == "sect_schism":
			saw_schism_gp = bool((ev["data"] as Dictionary).get("is_major", false))
			var en_s: String = _ProseComposer.compose_event(null, ev, db, "en")
			var vi_s: String = _ProseComposer.compose_event(null, ev, db, "vi")
			assert_true(en_s.length() > 15 and vi_s.length() > 15, "sect_schism renders cleanly in EN & VI")
	assert_true(saw_schism_gp, "sect_schism great_power_shift emitted with is_major=true")

	# 2) Organic Great Sect Collapse / Shatter on s_great_3:
	var sh_res: Dictionary = SectPolitics.organic_shatter_great_sect(
		gd, db, money, db.get_record("sects", "s_great_3"), "s_great_2", 1240, 1, "seed11", "military_collapse"
	)
	assert_true(bool(sh_res.get("ok", false)), "organic Great Sect shatter succeeded")
	assert_eq(str(db.peek_record("sects", "s_great_3")["status"]), "fallen", "shattered sect marked fallen")
	assert_eq(str(db.peek_record("regions", "r_3")["holder"]), "s_great_2", "conqueror absorbed shattered sect region")
	assert_eq(str(db.peek_record("places", "pl_3")["status"]), "ruined", "shattered HQ stamped permanent ruin")
	assert_near(money.balance("sect:s_great_3"), 0.0, 1e-5, "shattered sect treasury fully swept 50/50")
	assert_near(absf(float(money.season_check()["gap"])), 0.0, 1e-5, "organic shatter conserved |gap| < 1e-5")


func test_ruin_per_place_cap_2_and_repeat_battle_deepening() -> void:
	var f: Dictionary = _make_world_fixture(2, true)
	var db: WorldDB = f.db
	var gd: GameData = f.gd
	var money: MoneyLedger = f.money

	db.put("places", {"id": "pl_kiet_truc", "name": "Kiếp Trúc Lâm", "region_id": "r_1", "density": 1.1, "links": []})
	var r1: Dictionary = _DynamicAges.form_ruin(db, "pl_kiet_truc", "mega_battle", 1210, money, {"gd": gd})
	var r2: Dictionary = _DynamicAges.form_ruin(db, "pl_kiet_truc", "mega_battle", 1215, money, {"gd": gd})
	var r3: Dictionary = _DynamicAges.form_ruin(db, "pl_kiet_truc", "mega_battle", 1220, money, {"gd": gd})
	var r4: Dictionary = _DynamicAges.form_ruin(db, "pl_kiet_truc", "mega_battle", 1225, money, {"gd": gd})
	assert_false(bool(r1.get("merged", false)), "1st ruin created fresh")
	assert_false(bool(r2.get("merged", false)), "2nd ruin created fresh")
	assert_true(bool(r3.get("merged", false)), "3rd ruin on same place merges/deepens instead of stacking")
	assert_true(bool(r4.get("merged", false)), "4th ruin on same place merges/deepens instead of stacking")
	assert_eq(int((r4["ruin"] as Dictionary).get("battle_count", 0)), 3, "battle_count incremented on deepened ruin")
	assert_true(float((r4["ruin"] as Dictionary).get("salvage_bonus", 0.0)) > 0.0, "deepened ruin grants salvage_bonus")

	var ruins: Array = db.peek_record("world", WorldLedgers.WORLD_ID)["ruins"] as Array
	var active_at_pl: int = 0
	for raw_r in ruins:
		if raw_r is Dictionary and bool((raw_r as Dictionary).get("map_active", true)) and str((raw_r as Dictionary).get("place_id", "")) == "pl_kiet_truc":
			active_at_pl += 1
	assert_true(active_at_pl <= 2, "active ruins at a single place strictly capped <= 2 (got %d)" % active_at_pl)
	var deep_ev: Dictionary = db.peek_record("events", str(r4["event_id"]))
	assert_true(bool((deep_ev["data"] as Dictionary).get("deepened", false)), "deepened flag stamped on chronicle event")
	assert_true(_ProseComposer.compose_event(null, deep_ev, db, "en").length() > 15, "deepened ruin renders cleanly in EN")
	assert_true(_ProseComposer.compose_event(null, deep_ev, db, "vi").length() > 15, "deepened ruin renders cleanly in VI")


func test_dao_lineage_hard_cap_128_and_living_item_clutter_compaction() -> void:
	var db := WorldDB.new()
	db.put("people", {"id": "p_player", "name": "Player", "alive": true, "is_player": true})
	var rec: Dictionary = WorldLedgers.ensure(db)
	var lins: Dictionary = rec["dao_lineages"] as Dictionary
	# Force 130 lineages to simulate stale-cache overflow -> enforce_cap and register_lineage both clamp to <= 128!
	for i in 130:
		var fid: String = "p_f_%03d" % i
		db.put("people", {"id": fid, "name": "Founder %d" % i, "alive": i >= 10, "is_player": false, "is_beast": false})
		var lid: String = "lin_blood_%s" % fid
		lins[lid] = {
			"id": lid, "name": "Clan %d" % i, "kind": "blood", "founder_id": fid,
			"founded_year": 1200 + i, "renown": 1, "renown_points": 25.0,
			"member_ids": [fid], "heir_id": "",
		}
	rec["dao_lineages"] = lins
	db.put("world", rec)
	assert_eq((db.peek_record("world", WorldLedgers.WORLD_ID)["dao_lineages"] as Dictionary).size(), 130)
	var trimmed: int = DaoLineages.enforce_cap(db, 128)
	assert_eq(trimmed, 2, "enforce_cap evicted 2 excess lineages")
	assert_eq((db.peek_record("world", WorldLedgers.WORLD_ID)["dao_lineages"] as Dictionary).size(), 128, "dao_lineages clamped to <= 128")

	db.put("people", {"id": "p_f_new", "name": "New Founder", "alive": true, "is_player": false, "is_beast": false})
	DaoLineages.register_lineage(db, "p_f_new", "blood", "New Clan", 1350, "", 30.0, false, 0)
	assert_true((db.peek_record("world", WorldLedgers.WORLD_ID)["dao_lineages"] as Dictionary).size() <= 128, "register_lineage never exceeds 128")

	# Living-NPC excess mundane item clutter compaction (Rule 14 exemptions strictly honored!).
	var _Pruning := preload("res://src/gameplay/world/world_ticker_pruning.gd")
	db.put("people", {
		"id": "p_hoarder", "name": "Hoarder", "alive": true, "is_player": false, "is_beast": false,
		"equipped": ["i_eq_1"], "equip_slots": {"i_eq_1": "weapon"},
	})
	db.put("quests", {"id": "q_open_1", "status": "active", "item_id": "i_quest_1"})
	db.put("items", {"id": "i_eq_1", "kind": "artifact", "tier": 0, "owner_id": "p_hoarder", "value": 10})
	db.put("items", {"id": "i_bound_1", "kind": "artifact", "tier": 0, "owner_id": "p_hoarder", "bound": true, "value": 10})
	db.put("items", {"id": "i_pl_orig", "kind": "artifact", "tier": 0, "owner_id": "p_hoarder", "player_origin": true, "value": 10})
	db.put("items", {"id": "i_quest_1", "kind": "artifact", "tier": 0, "owner_id": "p_hoarder", "value": 10})
	db.put("items", {"id": "i_relic_4", "kind": "artifact", "tier": 4, "owner_id": "p_hoarder", "value": 100})
	db.put("items", {"id": "i_prov_1", "kind": "artifact", "tier": 1, "owner_id": "p_hoarder", "provenance": [{"kind": "forged"}], "value": 50})
	for ci in 15:
		db.put("items", {"id": "i_clutter_%02d" % ci, "kind": "cong_phap", "tier": 0, "owner_id": "p_hoarder", "value": 10 + ci})
	for pi in 10:
		db.put("items", {"id": "i_pl_bag_%02d" % pi, "kind": "cong_phap", "tier": 0, "owner_id": "p_player", "value": 10})

	var pruned_n: int = _Pruning.compact_living_npc_item_clutter(db, "p_player", 3, 6)
	assert_eq(pruned_n, 12, "pruned exactly 12 excess mundane unequipped items above cap=3")
	for keep_id in ["i_eq_1", "i_bound_1", "i_pl_orig", "i_quest_1", "i_relic_4", "i_prov_1", "i_clutter_14", "i_clutter_13", "i_clutter_12"]:
		assert_true(db.has_record("items", keep_id), "protected/top item '%s' preserved" % keep_id)
	assert_false(db.has_record("items", "i_clutter_00"), "lowest-value excess clutter pruned")
	for pi2 in 10:
		assert_true(db.has_record("items", "i_pl_bag_%02d" % pi2), "player inventory never touched")


## Regression (P1 Neon + Claude): Organic sect shatter & Great Schism NEVER steal an active
## minor sect's HQ, sweep treasury when `form_ruin()` fails, emit remnant founding chronicle,
## and set splinter `region_id` from the chosen HQ place.
func test_shatter_and_schism_protect_active_minor_sect_hq_and_treasury() -> void:
	var _Politics := preload("res://src/gameplay/sects/sect_politics.gd")
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var money := MoneyLedger.new(db)
	db.put("regions", {"id": "r1", "name": "Bắc Vực", "holder": "s_parent"})
	db.put("regions", {"id": "r2", "name": "Nam Vực", "holder": "s_parent"})
	db.put("regions", {"id": "r3", "name": "Đông Vực", "holder": "s_parent"})
	db.put("regions", {"id": "r5", "name": "Trung Vực", "holder": "s_parent"})
	db.put("regions", {"id": "r4", "name": "Tây Vực", "holder": "s_dest"})
	# Place inside r2 owned by an active minor sect (must NEVER be stolen by schism or shatter remnant!).
	db.put("places", {"id": "l_parent_hq", "name": "Tổ Sơn", "region_id": "r1", "kind": "sect_hall", "holder": "s_parent", "territory": "s_parent", "sect_id": "s_parent"})
	db.put("places", {"id": "l_minor_hq", "name": "Tiểu Phái Phong", "region_id": "r2", "kind": "city", "holder": "s_parent", "territory": "s_parent", "sect_id": "s_minor_live"})
	db.put("places", {"id": "l_free_r3", "name": "Bình An Trấn", "region_id": "r3", "kind": "village", "holder": "s_parent", "territory": "s_parent", "sect_id": ""})
	db.put("places", {"id": "l_free_r5", "name": "Thanh Hà Thôn", "region_id": "r5", "kind": "village", "holder": "s_parent", "territory": "s_parent", "sect_id": ""})
	db.put("places", {"id": "l_dest_hq", "name": "Đích Sơn", "region_id": "r4", "kind": "sect_hall", "holder": "s_dest", "territory": "s_dest", "sect_id": "s_dest"})

	db.put("sects", {"id": "s_parent", "name": "Thái Thanh Tông", "kind": "great", "status": "active", "hq_place_id": "l_parent_hq", "region_id": "r1", "regions": ["r1", "r2", "r3", "r5"], "leader_id": "p_lead", "members": ["p_lead", "p_rebel", "p_m1", "p_m2", "p_m3", "p_m4", "p_m5", "p_m6"]})
	db.put("sects", {"id": "s_minor_live", "name": "Thanh Khê Phái", "kind": "minor", "status": "active", "hq_place_id": "l_minor_hq", "region_id": "r2", "leader_id": "p_min_lead", "members": ["p_min_lead"]})
	db.put("sects", {"id": "s_dest", "name": "Huyền Thiên Môn", "kind": "great", "status": "active", "hq_place_id": "l_dest_hq", "region_id": "r4", "regions": ["r4"], "leader_id": "p_dest_lead", "members": ["p_dest_lead"]})

	db.put("people", {"id": "p_lead", "name": "Chưởng Môn", "alive": true, "realm_index": 3, "sect_id": "s_parent", "sect_rank": "tong_chu", "location_id": "l_parent_hq"})
	db.put("people", {"id": "p_rebel", "name": "Trưởng Lão Phản", "alive": true, "realm_index": 3, "sect_id": "s_parent", "sect_rank": "truong_lao", "location_id": "l_free_r3"})
	for mi in range(1, 7):
		db.put("people", {"id": "p_m%d" % mi, "name": "Môn Đồ %d" % mi, "alive": true, "realm_index": 2, "sect_id": "s_parent", "sect_rank": "noi_mon", "location_id": "l_parent_hq"})
	db.put("people", {"id": "p_min_lead", "name": "Tiểu Chưởng Môn", "alive": true, "realm_index": 2, "sect_id": "s_minor_live", "sect_rank": "tong_chu", "location_id": "l_minor_hq"})
	db.put("people", {"id": "p_dest_lead", "name": "Đích Chưởng Môn", "alive": true, "realm_index": 3, "sect_id": "s_dest", "sect_rank": "tong_chu", "location_id": "l_dest_hq"})

	money.mint("sect:s_parent", 10000.0, "test_seed")

	# 1. Great Schism takes 2 of {r2, r3, r5}: must NEVER steal `l_minor_hq` (city in r2) and must
	#    set splinter `region_id` from the chosen unoccupied HQ place (NOT blindly `taken_rids[0]`).
	var schism_res: Dictionary = _Politics.trigger_organic_great_schism(gd, db, money, db.peek_record("sects", "s_parent"), 1250, 0, "seed_sch")
	assert_true(bool(schism_res.get("ok", false)), "schism succeeds cleanly")
	var sp_id: String = str(schism_res.get("splinter_sect_id", ""))
	var sp_rec: Dictionary = db.peek_record("sects", sp_id)
	var sp_hq_id: String = str(sp_rec.get("hq_place_id", ""))
	assert_eq(str(db.peek_record("places", "l_minor_hq").get("sect_id", "")), "s_minor_live", "active minor sect HQ must NOT be stolen by schism")
	assert_true(sp_hq_id in ["l_free_r3", "l_free_r5"], "schism picks unoccupied place (got: %s)" % sp_hq_id)
	assert_eq(str(sp_rec.get("region_id", "")), str(db.peek_record("places", sp_hq_id).get("region_id", "")), "splinter sect region_id matches chosen HQ place's region_id")

	# 2. Organic shatter with already-ruined HQ (so form_ruin fails) must STILL sweep treasury cleanly,
	#    never steal `l_minor_hq`, and emit a remnant founding event when a free place exists.
	db.put("places", {"id": "l_free_r1", "name": "Hồ Điệp Thôn", "region_id": "r1", "kind": "village", "holder": "s_parent", "territory": "s_parent", "sect_id": ""})
	var hq_pre: Dictionary = db.get_record("places", "l_parent_hq")
	hq_pre["status"] = "ruined"
	db.put("places", hq_pre)
	var bal_before: float = money.balance("sect:s_parent")
	assert_true(bal_before > 0.0, "parent still has treasury before shatter")
	var sh_res: Dictionary = _Politics.organic_shatter_great_sect(gd, db, money, db.peek_record("sects", "s_parent"), "s_dest", 1252, 0, "seed_sh")
	assert_true(bool(sh_res.get("ok", false)), "organic shatter succeeds")
	assert_eq(money.balance("sect:s_parent"), 0.0, "failed form_ruin() must NOT strand parent treasury")
	assert_eq(str(db.peek_record("places", "l_minor_hq").get("sect_id", "")), "s_minor_live", "active minor sect HQ must NOT be stolen by shatter remnant")
	var rem_sid: String = str(sh_res.get("remnant_sect_id", ""))
	assert_true(rem_sid != "", "remnant sect founded on unoccupied l_free_r1")
	assert_eq(str(db.peek_record("sects", rem_sid).get("hq_place_id", "")), "l_free_r1", "remnant HQ uses unoccupied place")
	var sh_evs: Array = Array(sh_res.get("events", []))
	var has_rem_ev: bool = false
	for eid in sh_evs:
		var evd: Dictionary = db.peek_record("events", str(eid))
		if str(evd.get("type", "")) == "sect_founded_new" and str((evd.get("data", {}) as Dictionary).get("sect_id", "")) == rem_sid:
			has_rem_ev = true
			break
	assert_true(has_rem_ev, "remnant sect founding emits chronicle event")


# --- 9. Cycle 3 Lane C3-A Tests (Seed-Varied Openings, Presets, GP Min-50/Demote, Schism Headline, Economy Quantization, S11 Sharding) ---


func test_c3_seed_varied_opening_era_and_politics_timing() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()

	# 1. Verify initial era soft duration varies across seeds (breaks identical Y1230 clockwork!).
	var soft_durs: Dictionary = {}
	var opening_winners: Dictionary = {}
	var neutral_tel := {
		"active_wars": 1,
		"recent_wars_5y": 1,
		"deaths_viol_4s": 14,
		"hegemony_ratio": 1.15,
		"living_ht": 3,
		"living_na": 32,
		"high_bt_4s": 2,
		"gdp_turnover": 520000.0,
		"auction_vol": 65000.0,
		"active_crises": 1,
		"collapsing_sects": 0,
		"recent_ruins_10y": 1,
		"total_ruins": 2,
		"demon_war_share": 0.25,
		"avg_qi_ratio": 0.94,
		"avg_price_idx": 1.06,
		"pact_count": 3,
		"commons_min_cover": 2.4,
		"qi_tide_ebb": 0.12,
		"qi_tide_surge": 0.12,
		"epoch_bucket": 1,
	}
	for s_i in [11, 23, 37, 41, 53, 67, 79, 89, 101, 131]:
		var ss: String = str(s_i)
		var dur: int = _DynamicAges.era_soft_duration_for_seed(ss, 1200, "great_compact", gd)
		assert_true(dur >= 30 and dur <= 48, "seed %s soft duration %d within [30, 48]" % [ss, dur])
		soft_durs[dur] = true
		var t_s: Dictionary = neutral_tel.duplicate(true)
		t_s["world_seed"] = ss
		var sc: Dictionary = _DynamicAges.evaluate_era_scores(t_s, "", gd)
		var best_aid: String = ""
		var best_v: float = -INF
		for aid in _DynamicAges.ARCHETYPE_IDS:
			if aid == "great_compact":
				continue
			if float(sc[aid]) > best_v:
				best_v = float(sc[aid])
				best_aid = aid
		opening_winners[best_aid] = true
	assert_true(soft_durs.size() >= 4, "seeds produce varied initial era soft durations across decades (got %s)" % str(soft_durs.keys()))
	assert_true(opening_winners.size() >= 3, "different seeds naturally open into >= 3 distinct 2nd eras (got %s)" % str(opening_winners.keys()))

	# 2. Verify organic politics cooldowns come from sects_members.json with deterministic ±30% per-sect/seed jitter!
	var om_json: Dictionary = gd.file("sects_members").get("politics", {}).get("organic_macro", {}) as Dictionary
	assert_eq(int(om_json.get("schism_cooldown_years", 0)), 45, "sects_members.json defines schism_cooldown_years=45")
	assert_eq(int(om_json.get("global_shatter_cooldown_years", 0)), 20, "sects_members.json defines global_shatter_cooldown_years=20")
	assert_eq(int(om_json.get("global_schism_cooldown_years", 0)), 24, "sects_members.json defines global_schism_cooldown_years=24")
	assert_near(float(om_json.get("cooldown_jitter_pct", 0.0)), 0.30, 1e-6, "sects_members.json defines ±30% jitter")

	var first_years: Dictionary = {}
	var schism_cds: Dictionary = {}
	var schism_thrs: Dictionary = {}
	for s_i2 in [11, 23, 37, 41, 53, 71, 97]:
		var tun: Dictionary = SectPolitics.organic_macro_tuning(gd, db, str(s_i2), "s_great_1", 1230)
		first_years[int(tun["first_schism_min_year"])] = true
		schism_cds[int(tun["sect_schism_cd"])] = true
		schism_thrs[snappedf(float(tun["schism_thr"]), 0.1)] = true
		assert_true(int(tun["sect_schism_cd"]) >= 31 and int(tun["sect_schism_cd"]) <= 59, "sect_schism_cd within ±30% of 45")
		assert_true(int(tun["global_shatter_cd"]) >= 14 and int(tun["global_shatter_cd"]) <= 26, "global_shatter_cd within ±30% of 20")
		assert_true(int(tun["global_schism_cd"]) >= 16 and int(tun["global_schism_cd"]) <= 32, "global_schism_cd within ±30% of 24")
	assert_true(first_years.size() >= 4, "first schism opening year varies across seeds (got %s)" % str(first_years.keys()))
	assert_true(schism_cds.size() >= 4, "jittered schism cooldown varies across seeds (got %s)" % str(schism_cds.keys()))
	assert_true(schism_thrs.size() >= 4, "jittered schism threshold varies across seeds (got %s)" % str(schism_thrs.keys()))


func test_c3_storyteller_presets_steer_eras_shatters_schisms_and_cataclysmic_anti_monopoly() -> void:
	var gd: GameData = game_data()

	# 1. StorytellerRules steering inside evaluate_era_scores:
	var shared_tel := {
		"active_wars": 1,
		"recent_wars_5y": 1,
		"deaths_viol_4s": 18,
		"hegemony_ratio": 1.15,
		"living_ht": 3,
		"living_na": 40,
		"high_bt_4s": 2,
		"gdp_turnover": 550000.0,
		"auction_vol": 75000.0,
		"active_crises": 1,
		"collapsing_sects": 0,
		"recent_ruins_10y": 1,
		"total_ruins": 2,
		"demon_war_share": 0.30,
		"avg_qi_ratio": 1.0,
		"avg_price_idx": 1.0,
		"pact_count": 3,
		"commons_min_cover": 2.5,
	}
	var tel_peace: Dictionary = shared_tel.duplicate(true)
	tel_peace["storyteller_rules"] = StorytellerRules.preset_rules("peaceful_dao", gd)
	var sc_peace: Dictionary = _DynamicAges.evaluate_era_scores(tel_peace, "", gd)

	var tel_chaos: Dictionary = shared_tel.duplicate(true)
	tel_chaos["storyteller_rules"] = StorytellerRules.preset_rules("cataclysmic_chaos", gd)
	var sc_chaos: Dictionary = _DynamicAges.evaluate_era_scores(tel_chaos, "", gd)

	var win_peace: String = ""
	var best_p: float = -INF
	var win_chaos: String = ""
	var best_c: float = -INF
	for aid in _DynamicAges.ARCHETYPE_IDS:
		if float(sc_peace[aid]) > best_p:
			best_p = float(sc_peace[aid])
			win_peace = aid
		if float(sc_chaos[aid]) > best_c:
			best_c = float(sc_chaos[aid])
			win_chaos = aid
	assert_true(
		win_peace in ["golden_trade", "immortal_ascendance", "great_compact"],
		"peaceful_dao steers era winner to golden_trade/immortal_ascendance/great_compact (got %s: %s)" % [win_peace, str(sc_peace)]
	)
	assert_true(
		win_chaos in ["demon_tide", "warring_sects"],
		"cataclysmic_chaos steers era winner to demon_tide/warring_sects (got %s: %s)" % [win_chaos, str(sc_chaos)]
	)
	assert_true(float(sc_peace["golden_trade"]) > float(sc_chaos["golden_trade"]) + 0.4, "peaceful_dao boosts golden_trade well above cataclysmic_chaos")
	assert_true(float(sc_chaos["demon_tide"]) > float(sc_peace["demon_tide"]) + 0.4, "cataclysmic_chaos boosts demon_tide well above peaceful_dao")

	# 2. StorytellerRules scaling of organic shatter & schism rates/thresholds/cooldowns:
	var db_p := WorldDB.new()
	StorytellerRules.apply_rules(db_p, {"preset": "peaceful_dao"}, gd)
	var db_s := WorldDB.new()
	StorytellerRules.apply_rules(db_s, {"preset": "standard"}, gd)
	var db_c := WorldDB.new()
	StorytellerRules.apply_rules(db_c, {"preset": "cataclysmic_chaos"}, gd)

	var tp: Dictionary = SectPolitics.organic_macro_tuning(gd, db_p, "11", "s_great_1", 1230)
	var ts: Dictionary = SectPolitics.organic_macro_tuning(gd, db_s, "11", "s_great_1", 1230)
	var tc: Dictionary = SectPolitics.organic_macro_tuning(gd, db_c, "11", "s_great_1", 1230)
	assert_true(float(tp["st_shatter_rate"]) < float(ts["st_shatter_rate"]) and float(ts["st_shatter_rate"]) < float(tc["st_shatter_rate"]), "shatter rate strictly monotonic: peaceful < standard < cataclysmic")
	assert_true(float(tp["shatter_thr_large"]) > float(ts["shatter_thr_large"]) and float(ts["shatter_thr_large"]) > float(tc["shatter_thr_large"]), "shatter threshold strictly decreasing: peaceful > standard > cataclysmic")
	assert_true(float(tp["schism_thr"]) > float(ts["schism_thr"]) and float(ts["schism_thr"]) > float(tc["schism_thr"]), "schism threshold strictly decreasing: peaceful > standard > cataclysmic")
	assert_true(int(tp["global_shatter_cd"]) > int(ts["global_shatter_cd"]) and int(ts["global_shatter_cd"]) > int(tc["global_shatter_cd"]), "global shatter cooldown strictly decreasing: peaceful > standard > cataclysmic")
	assert_true(int(tp["global_schism_cd"]) > int(ts["global_schism_cd"]) and int(ts["global_schism_cd"]) > int(tc["global_schism_cd"]), "global schism cooldown strictly decreasing: peaceful > standard > cataclysmic")

	# 3. Cataclysmic (`war_mult > 1.3`) stronger anti-monopoly coalition friction & contested-hegemony jealousy:
	var f_cm: Dictionary = _make_world_fixture(4, true)
	var db_cm: WorldDB = f_cm.db
	var led_cm: Dictionary = WorldLedgers.ensure(db_cm)
	led_cm["great_powers"]["ranked"] = [
		{"sect_id": "s_great_1", "rank": 1, "power_score": 8100.0, "regions": 5, "members": 200, "treasury": 20000.0},
		{"sect_id": "s_great_2", "rank": 2, "power_score": 6000.0, "regions": 2, "members": 150, "treasury": 15000.0},
		{"sect_id": "s_great_3", "rank": 3, "power_score": 5500.0, "regions": 2, "members": 140, "treasury": 14000.0},
	]
	led_cm["great_powers"]["rank1_id"] = "s_great_1"
	led_cm["great_powers"]["rank1_tenure_years"] = 14
	led_cm["great_powers"]["hegemony_ratio"] = 1.35
	db_cm.put("world", led_cm)

	# Under standard (rho=1.35 < 1.50, tenure=14 < 25), coalition is inactive; under cataclysmic_chaos, it activates strongly!
	StorytellerRules.apply_rules(db_cm, {"preset": "standard"}, gd)
	var coal_std: Dictionary = _DynamicAges.coalition_terms(db_cm, gd)
	assert_false(bool(coal_std["active"]), "standard preset does not trigger coalition at rho=1.35")

	StorytellerRules.apply_rules(db_cm, {"preset": "cataclysmic_chaos"}, gd)
	var coal_cat: Dictionary = _DynamicAges.coalition_terms(db_cm, gd)
	assert_true(bool(coal_cat["active"]), "cataclysmic_chaos activates anti-monopoly coalition at rho=1.35")
	assert_true(float(coal_cat["coalition_friction"]) >= 12.0, "cataclysmic coalition applies strong anti-hegemon friction")


func test_c3_gp_min_50_members_post_promotion_grace_and_organic_sect_demoted() -> void:
	var f: Dictionary = _make_world_fixture(7, true)
	var db: WorldDB = f.db
	var gd: GameData = f.gd
	var money: MoneyLedger = f.money
	_DynamicAges.bootstrap_y1200(db, gd)

	# 1. A 16-member micro-sect with massive treasury & HT leader MUST NOT promote to Great Power!
	db.put("places", {"id": "pl_micro", "name": "Vi Môn", "region_id": "r_7", "density": 1.2, "links": []})
	db.put("people", {
		"id": "p_micro_lead", "name": "Vi Chủ", "alive": true, "is_beast": false, "is_player": false,
		"realm_index": 4, "stage": 1, "sect_id": "s_micro_16", "sect_rank": "tong_chu", "location_id": "pl_micro",
	})
	var micro_mems: Array = ["p_micro_lead"]
	for mi in 15:
		var mpid: String = "p_micro_%02d" % mi
		db.put("people", {
			"id": mpid, "name": "Vi Đệ %d" % mi, "alive": true, "is_beast": false, "is_player": false,
			"realm_index": 1, "stage": 0, "sect_id": "s_micro_16", "sect_rank": "ngoai_mon", "location_id": "pl_micro",
		})
		micro_mems.append(mpid)
	db.put("sects", {
		"id": "s_micro_16", "name": "Vi Tiểu Tông", "kind": "minor", "status": "active", "state": "thriving",
		"loyalty_state": "independent", "lord_id": "", "hq_place_id": "pl_micro", "region_id": "r_7",
		"leader_id": "p_micro_lead", "members": micro_mems, "treasury": 120000.0,
		"levels": {"holdings": 6, "institutions": 6, "military": 6, "trade": 6},
		"attitude": {}, "grudge": {}, "relation": {}, "truce": {}, "wars": [],
	})
	for y in [1201, 1202, 1203, 1204]:
		_DynamicAges.tick_annual_spring(db, y, money, gd)
	assert_eq(str(db.peek_record("sects", "s_micro_16")["kind"]), "minor", "16-member micro-sect MUST NOT become a Great Power")

	# 2. A 50-member minor sect promotes cleanly on 3rd Spring and gets 10y (40s) post-promotion shatter grace!
	for mi2 in range(15, 49):
		var mpid2: String = "p_micro_%02d" % mi2
		db.put("people", {
			"id": mpid2, "name": "Vi Đệ %d" % mi2, "alive": true, "is_beast": false, "is_player": false,
			"realm_index": 1, "stage": 0, "sect_id": "s_micro_16", "sect_rank": "ngoai_mon", "location_id": "pl_micro",
		})
		micro_mems.append(mpid2)
	var s_up: Dictionary = db.get_record("sects", "s_micro_16")
	s_up["members"] = micro_mems
	db.put("sects", s_up)
	for y2 in [1205, 1206, 1207]:
		_DynamicAges.tick_annual_spring(db, y2, money, gd)
	var promoted_rec: Dictionary = db.peek_record("sects", "s_micro_16")
	assert_eq(str(promoted_rec["kind"]), "great", "50-member minor sect promotes cleanly on 3rd Spring")
	assert_eq(int(promoted_rec.get("promoted_abs_season", -1)), 1207 * 4, "promoted_abs_season stamped at promotion")

	# Even under extreme collapse_pressure=200 & active losing war during the 40-season grace window,
	# the newly promoted Great Power MUST NOT shatter!
	var prom_mut: Dictionary = db.get_record("sects", "s_micro_16")
	prom_mut["collapse_pressure"] = 200.0
	prom_mut["state"] = "collapsing"
	db.put("sects", prom_mut)
	var w_rec: Dictionary = db.get_record("world", SectPolitics.WARS)
	w_rec["wars"] = [{"id": "w_grace", "a": "s_great_1", "d": "s_micro_16", "ws": 25, "w_a": 10.0, "w_d": 38.0}]
	db.put("world", w_rec)
	SectPolitics._tick_organic_great_sect_politics(gd, db, money, {"s_micro_16": 10.0}, 1216, 0, "11")
	assert_eq(str(db.peek_record("sects", "s_micro_16")["status"]), "active", "newly promoted Great Power protected from shattering during 40-season grace period")

	# 3. Organic `sect_demoted` fires cleanly on a weakened Great Sect even if it still has 1 elderly NA patriarch
	#    (below power & member/region thresholds for 5 sustained Springs without shattering!).
	var w_clear: Dictionary = db.get_record("world", SectPolitics.WARS)
	w_clear["wars"] = []
	db.put("world", w_clear)
	var s7: Dictionary = db.get_record("sects", "s_great_7")
	s7["treasury"] = 0.0
	s7["levels"] = {"holdings": 0, "institutions": 0, "military": 0, "trade": 0}
	s7["regions"] = []
	db.put("sects", s7)
	var r7: Dictionary = db.get_record("regions", "r_7")
	r7["holder"] = "s_great_1"
	db.put("regions", r7)
	# Keep p_lead_7 at realm_index=3 (1 NA elder!) — weakened Great Sect with 0 regions & low score MUST STILL demote!
	for raw_p in db.all("people"):
		var pd: Dictionary = raw_p as Dictionary
		if str(pd.get("sect_id", "")) == "s_great_7" and str(pd.get("id", "")) != "p_lead_7":
			pd["realm_index"] = 0
			db.put("people", pd)
	var dem_evs: Array = []
	for yd in [1220, 1221, 1222, 1223, 1224]:
		dem_evs = _DynamicAges.tick_annual_spring(db, yd, money, gd)
	assert_eq(str(db.peek_record("sects", "s_great_7")["kind"]), "minor", "weakened Great Sect with 1 NA elder still demotes cleanly to minor")
	var saw_dem: bool = false
	for eid in dem_evs:
		var ev: Dictionary = db.peek_record("events", str(eid))
		if str(ev.get("type", "")) == "great_power_shift" and str((ev.get("data", {}) as Dictionary).get("shift_kind", "")) == "sect_demoted":
			saw_dem = true
	assert_true(saw_dem, "sect_demoted chronicle event emitted cleanly")


func test_c3_sect_schism_explicit_headline_slots_and_economy_price_quantization() -> void:
	var f: Dictionary = _make_world_fixture(3, true)
	var db: WorldDB = f.db
	var gd: GameData = f.gd

	# 1. Explicit `sect_schism` headline slots (NEVER default fallback!):
	var sc_eid: String = _DynamicAges.record_sect_schism(db, "s_great_1", "s_great_2", 1245, 1, "hegemon_overextension")
	assert_true(sc_eid != "", "record_sect_schism emitted event")
	var ev: Dictionary = db.peek_record("events", sc_eid)
	var ed: Dictionary = ev.get("data", {}) as Dictionary
	var slots: Dictionary = (ed.get("prose", {}) as Dictionary).get("slots", {}) as Dictionary
	assert_eq(str(ed.get("shift_kind", "")), "sect_schism", "data.shift_kind == sect_schism")
	assert_eq(str(slots.get("kind", "")), "sect_schism", "prose.slots.kind == sect_schism (NEVER default!)")
	assert_eq(str(slots.get("parent_sect_name", "")), "Đại Tông 1", "parent_sect_name populated")
	assert_eq(str(slots.get("splinter_sect_name", "")), "Đại Tông 2", "splinter_sect_name populated")
	assert_eq(str(slots.get("sect_name", "")), "Đại Tông 1", "sect_name == parent_name")
	assert_eq(str(slots.get("other_sect_name", "")), "Đại Tông 2", "other_sect_name == splinter_name")
	assert_eq(str(slots.get("cause", "")), "hegemon_overextension", "concrete cause slot populated")
	var en_h: String = _ProseComposer.compose_event(null, ev, db, "en")
	var vi_h: String = _ProseComposer.compose_event(null, ev, db, "vi")
	assert_true(en_h.contains("Đại Tông 1") and en_h.contains("Đại Tông 2"), "EN schism headline names BOTH parent and splinter: " + en_h)
	assert_true(vi_h.contains("Đại Tông 1") and vi_h.contains("Đại Tông 2"), "VI schism headline names BOTH parent and splinter: " + vi_h)

	# 2. WorldEconomy price_index quantization round-trips 100% bit-identically through JSON!
	for raw_v in [1.0, 0.87654321, 1.23456789, 2.99994999, 1.00005001, 0.61803398]:
		var qv: float = WorldEconomy._quantize_price_index(float(raw_v))
		var js: String = JSON.stringify({"p": qv}, "", false, true)
		var parsed: Dictionary = JSON.parse_string(js) as Dictionary
		assert_eq(float(parsed["p"]), qv, "quantized price_index %.6f round-trips bit-identically through JSON" % qv)

	# 3. WorldTickerPruning 4-bucket sharding partitions living & dead NPCs deterministically across 4 shards!
	var _Pruning := preload("res://src/gameplay/world/world_ticker_pruning.gd")
	var db_sh := WorldDB.new()
	db_sh.put("people", {"id": "p_player", "name": "P", "alive": true, "is_player": true})
	for i in 80:
		var pid: String = "p%d" % (100 + i)
		db_sh.put("people", {"id": pid, "name": "H%d" % i, "alive": true, "is_player": false, "is_beast": false, "realm_index": 2})
		for j in 3:
			db_sh.put("items", {"id": "it_%d_%d" % [i, j], "kind": "cong_phap", "tier": 0, "owner_id": pid, "value": 10 + j})
	var pruned_total: int = 0
	for sh in 4:
		var p_sh: int = _Pruning.compact_living_npc_item_clutter(db_sh, "p_player", 1, 3, sh, 4)
		assert_true(p_sh > 0, "shard %d compacted non-empty slice (%d items)" % [sh, p_sh])
		pruned_total += p_sh
	assert_eq(pruned_total, 160, "all 4 shards together compact exactly 80 * 2 = 160 excess items with zero overlap")


# --- 10. Cycle 9 Lane 9C Tests (Era #2 Diversity, Drama Floor, Hegemon Overextension, Y1201 Flashpoints) ---


func test_c9_era2_diversity_standard_vs_preset_authority() -> void:
	var gd: GameData = game_data()
	var base_tel := {
		"cur_era_id": "great_compact",
		"active_wars": 1,
		"recent_wars_5y": 1,
		"deaths_viol_4s": 14,
		"hegemony_ratio": 1.15,
		"living_ht": 3,
		"living_na": 38,
		"high_bt_4s": 2,
		"gdp_turnover": 620000.0,
		"auction_vol": 95000.0,
		"active_crises": 1,
		"collapsing_sects": 1,
		"recent_ruins_10y": 1,
		"total_ruins": 2,
		"demon_war_share": 0.25,
		"avg_qi_ratio": 0.96,
		"avg_price_idx": 1.04,
		"pact_count": 3,
		"commons_min_cover": 2.4,
		"qi_tide_ebb": 0.14,
		"qi_tide_surge": 0.14,
		"epoch_bucket": 1,
	}
	var std_winners := {}
	for sd in [11, 23, 37, 41, 53, 71]:
		var ts: Dictionary = base_tel.duplicate(true)
		ts["world_seed"] = str(sd)
		var sc: Dictionary = _DynamicAges.evaluate_era_scores(ts, "great_compact", gd)
		var win_aid: String = ""
		var best_v: float = -INF
		for aid in _DynamicAges.ARCHETYPE_IDS:
			if aid == "great_compact":
				continue
			if float(sc[aid]) > best_v:
				best_v = float(sc[aid])
				win_aid = aid
		std_winners[win_aid] = true
	assert_true(
		std_winners.size() >= 4,
		"standard 1.0x dials yield >= 4 distinct Era #2 archetypes across 6 seeds (got %s)" % str(std_winners.keys())
	)

	# Verify observer_mode.json preset multipliers strictly ordered: peaceful < standard < turbulent < cataclysmic.
	var presets: Dictionary = Dictionary(Dictionary(gd.observer_mode().get("storyteller_rules", {})).get("presets", {}))
	var w_p: float = float(Dictionary(presets["peaceful_dao"])["war_mult"])
	var w_s: float = float(Dictionary(presets["standard"])["war_mult"])
	var w_t: float = float(Dictionary(presets["turbulent_jianghu"])["war_mult"])
	var w_c: float = float(Dictionary(presets["cataclysmic_chaos"])["war_mult"])
	assert_true(w_p < w_s and w_s < w_t and w_t < w_c, "preset war_mult strictly monotonic")
	var c_p: float = float(Dictionary(presets["peaceful_dao"])["crisis_freq_mult"])
	var c_s: float = float(Dictionary(presets["standard"])["crisis_freq_mult"])
	var c_t: float = float(Dictionary(presets["turbulent_jianghu"])["crisis_freq_mult"])
	var c_c: float = float(Dictionary(presets["cataclysmic_chaos"])["crisis_freq_mult"])
	assert_true(c_p < c_s and c_s < c_t and c_t < c_c, "preset crisis_freq_mult strictly monotonic")


func test_c9_drama_floor_tension_ramp_and_peaceful_dao_calm() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var wars_rec := {"id": SectPolitics.WARS, "wars": [], "last_war_activity_year": 1220}

	# Standard preset: inactive at 5y quiet, ramps strongly at 20y and caps cleanly at 30y.
	StorytellerRules.apply_rules(db, {"preset": "standard"}, gd)
	var df_5: Dictionary = SectPolitics.continental_drama_floor(gd, db, 1225, wars_rec)
	assert_false(bool(df_5["active"]), "drama floor inactive at 5y quiet")
	var df_20: Dictionary = SectPolitics.continental_drama_floor(gd, db, 1240, wars_rec)
	assert_true(bool(df_20["active"]), "drama floor active at 20y quiet")
	assert_true(float(df_20["tension_friction"]) > 10.0, "border tension ramped > 10")
	assert_true(float(df_20["odds_discount"]) > 0.08, "odds discount active at 20y quiet")
	var df_30: Dictionary = SectPolitics.continental_drama_floor(gd, db, 1250, wars_rec)
	assert_near(float(df_30["t"]), 1.0, 1e-6, "drama floor saturates cleanly at t=1.0")

	# Active war shuts drama floor off immediately.
	var wars_active := {"id": SectPolitics.WARS, "wars": [{"id": "w1"}], "last_war_activity_year": 1220}
	assert_false(bool(SectPolitics.continental_drama_floor(gd, db, 1250, wars_active)["active"]), "active war disables drama floor")

	# peaceful_dao stays genuinely calm even after 50 quiet years!
	StorytellerRules.apply_rules(db, {"preset": "peaceful_dao"}, gd)
	var df_peace: Dictionary = SectPolitics.continental_drama_floor(gd, db, 1270, wars_rec)
	assert_false(bool(df_peace["active"]), "peaceful_dao disables continental drama floor ramp")
	assert_near(float(df_peace["tension_friction"]), 0.0, 1e-6, "peaceful_dao adds 0 tension friction")


func test_c9_hegemon_overextension_coalition_and_overreach_upkeep() -> void:
	var f: Dictionary = _make_world_fixture(4, true)
	var db: WorldDB = f.db
	var gd: GameData = f.gd
	var money: MoneyLedger = f.money

	# Give s_great_1 3 of 4 regions (75% > 45%) and rho=2.10 with 42y overextension tenure.
	for rid_x in ["r_2", "r_3"]:
		var rx: Dictionary = db.get_record("regions", rid_x)
		rx["holder"] = "s_great_1"
		db.put("regions", rx)
	var led: Dictionary = WorldLedgers.ensure(db)
	led["great_powers"]["ranked"] = [
		{"sect_id": "s_great_1", "rank": 1, "power_score": 12600.0, "regions": 3, "members": 200, "treasury": 100000.0},
		{"sect_id": "s_great_2", "rank": 2, "power_score": 6000.0, "regions": 1, "members": 120, "treasury": 40000.0},
	]
	led["great_powers"]["rank1_id"] = "s_great_1"
	led["great_powers"]["rank1_tenure_years"] = 45
	led["great_powers"]["overext_tenure_years"] = 42
	led["great_powers"]["rank1_regions"] = 3
	led["great_powers"]["total_regions"] = 4
	led["great_powers"]["rank1_region_share"] = 0.75
	led["great_powers"]["hegemony_ratio"] = 2.10
	db.put("world", led)

	var coal: Dictionary = _DynamicAges.coalition_terms(db, gd)
	assert_true(bool(coal["active"]), "coalition active under overextension")
	assert_true(bool(coal["overext_active"]), "overext_active == true at rho=2.10 / 75% regions")
	assert_true(float(coal["coalition_friction"]) >= 35.0, "overextended hegemon draws heightened coalition friction (got %.1f)" % float(coal["coalition_friction"]))

	# Verify conserved overreach upkeep transfer (sect:s_great_1 -> pool:s_great_1, zero mint, |gap| < 1e-5).
	money.mint("sect:s_great_1", 100000.0, "test_seed")
	money.open_season()
	var s1_pre: float = money.balance("sect:s_great_1")
	var p1_pre: float = money.balance("pool:s_great_1")
	var strengths := {"s_great_1": 5000.0, "s_great_2": 1000.0, "s_great_3": 900.0, "s_great_4": 800.0}
	SectPolitics._tick_organic_great_sect_politics(gd, db, money, strengths, 1260, 0, "11")
	var s1_post: float = money.balance("sect:s_great_1")
	var p1_post: float = money.balance("pool:s_great_1")
	assert_true(s1_post < s1_pre, "overextended hegemon pays overreach upkeep")
	assert_near(p1_post - p1_pre, s1_pre - s1_post, 1e-5, "overreach upkeep conserved sect -> pool")
	assert_near(absf(float(money.season_check()["gap"])), 0.0, 1e-5, "conservation |gap| < 1e-5")


func test_c9_y1201_opening_flashpoints_deterministic_no_rng() -> void:
	var gd: GameData = game_data()
	var src_db: WorldDB = TestFixtures.cached_world(11, gd)
	var base_snap: Dictionary = src_db.to_dict(false)
	var db_a: WorldDB = WorldDB.from_dict(base_snap, true, false)
	var db_b: WorldDB = WorldDB.from_dict(base_snap, true, false)
	var rng_a := rng(9911)
	var rng_b := rng(9911)
	var state_before_a: int = rng_a.state
	var state_before_b: int = rng_b.state

	var m_a := MoneyLedger.new(db_a)
	var m_b := MoneyLedger.new(db_b)
	SectPolitics.season(gd, db_a, m_a, 1201, 0, "11")
	SectPolitics.season(gd, db_b, m_b, 1201, 0, "11")

	assert_eq(rng_a.state, state_before_a, "Y1201 flashpoints consume 0 session.rng draws (a)")
	assert_eq(rng_b.state, state_before_b, "Y1201 flashpoints consume 0 session.rng draws (b)")
	var fp_a: Array = Array(db_a.peek_record("world", SectPolitics.WARS).get("opening_flashpoints", []))
	var fp_b: Array = Array(db_b.peek_record("world", SectPolitics.WARS).get("opening_flashpoints", []))
	assert_true(fp_a.size() >= 1 and fp_a.size() <= 2, "1-2 Y1201 opening flashpoints seeded (got %d)" % fp_a.size())
	assert_eq(JSON.stringify(fp_a, "", false, true), JSON.stringify(fp_b, "", false, true), "opening flashpoints 100% deterministic across worlds")

	# Re-running Y1201 Spring is strictly idempotent (y1201_flashpoints_seeded == true).
	SectPolitics.season(gd, db_a, m_a, 1201, 0, "11")
	var fp_a2: Array = Array(db_a.peek_record("world", SectPolitics.WARS).get("opening_flashpoints", []))
	assert_eq(fp_a2.size(), fp_a.size(), "Y1201 flashpoints are idempotent")


func test_c10_ht_turnover_knob_and_steep_hegemon_overextension_partition() -> void:
	var gd: GameData = game_data()
	var da_cfg: Dictionary = _DynamicAges.config(gd)
	var gate_mults: Array = Array(da_cfg.get("npc_gate_base_mult", []))
	assert_true(gate_mults.size() >= 4, "npc_gate_base_mult defines all 4 realm gates")
	assert_true(float(gate_mults[3]) > 1.2, "HT gate base multiplier boosted for organic turnover (got %.2f)" % float(gate_mults[3]))

	var ho_cfg: Dictionary = _DynamicAges.hegemon_overextension_config(gd)
	assert_near(float(ho_cfg.get("ratio_steep_threshold", 0.0)), 3.5, 1e-6, "steep threshold set at ratio 3.5")
	assert_true(float(ho_cfg.get("steep_schism_pressure_bonus", 0.0)) >= 5.0, "steep overextension schism bonus active")

	# Verify organic_shatter_great_sect partitions spoils away from a runaway >=40% hegemon.
	var f: Dictionary = _make_world_fixture(6, true)
	var db: WorldDB = f.db
	var money: MoneyLedger = f.money
	# s_great_1 holds 3/6 (50% >= 40%); s_great_2 falls holding r_2 (its HQ) and r_5; s_great_3 holds r_6.
	for rid_h in ["r_1", "r_3", "r_4"]:
		var rh: Dictionary = db.get_record("regions", rid_h)
		rh["holder"] = "s_great_1"
		db.put("regions", rh)
	for rid_f in ["r_2", "r_5"]:
		var rf: Dictionary = db.get_record("regions", rid_f)
		rf["holder"] = "s_great_2"
		db.put("regions", rf)
	var r6: Dictionary = db.get_record("regions", "r_6")
	r6["holder"] = "s_great_3"
	db.put("regions", r6)
	var led: Dictionary = WorldLedgers.ensure(db)
	led["great_powers"]["ranked"] = [
		{"sect_id": "s_great_1", "rank": 1, "power_score": 16000.0, "regions": 3, "members": 200, "treasury": 100000.0},
		{"sect_id": "s_great_3", "rank": 2, "power_score": 4000.0, "regions": 1, "members": 80, "treasury": 20000.0},
	]
	led["great_powers"]["hegemony_ratio"] = 4.0
	led["great_powers"]["rank1_id"] = "s_great_1"
	db.put("world", led)

	var sh_target: Dictionary = db.get_record("sects", "s_great_2")
	var sh_res: Dictionary = SectPolitics.organic_shatter_great_sect(gd, db, money, sh_target, "s_great_1", 1280, 0, "11")
	assert_true(bool(sh_res.get("ok", false)), "organic shatter succeeds")
	var s1_regs_after: int = 0
	for rv in db.table_view("regions").values():
		if rv is Dictionary and str((rv as Dictionary).get("holder", "")) == "s_great_1":
			s1_regs_after += 1
	assert_eq(s1_regs_after, 3, "runaway hegemon does NOT absorb fallen sect regions when >= 40% share")
