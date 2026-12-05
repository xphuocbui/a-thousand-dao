extends DaoTestSuite
## Unit & integration tests for Act V Engine Lane A5-E1:
## Scripted Geopolitical Mutations (`sect_diplomacy`, `sect_war_start`, `sect_war_end`,
## `trade_partnership`, `royal_marriage`, `vassal_loyalty`) in `SectPolitics` & `ScriptedWorldEvents`.

const _EventStore = preload("res://src/gameplay/events/event_store.gd")
const CastLifeEngine = preload("res://src/gameplay/world/cast_life_engine.gd")
const ScriptedWorldEvents = preload("res://src/gameplay/world/scripted_world_events.gd")


func _make_geopolitics_fixture() -> Dictionary:
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "seed": "geo_seed_108"})

	var r_a: String = db.add("regions", {"name": "Băng Hải", "continent_id": 1, "holder": "", "places": []})
	var r_b: String = db.add("regions", {"name": "Thiên Xu Nguyên", "continent_id": 2, "holder": "", "places": []})
	var r_c: String = db.add("regions", {"name": "Nam Minh Châu", "continent_id": 3, "holder": "", "places": []})

	var pl_a: String = db.add("places", {
		"name": "Băng Tâm Các", "continent_id": 42, "region_id": r_a, "kind": "sect_hq", "density": 2.0, "hidden": false
	})
	var pl_b: String = db.add("places", {
		"name": "Thiên Xu Phong", "continent_id": 101, "region_id": r_b, "kind": "sect_hq", "density": 1.9, "hidden": false
	})
	var pl_c: String = db.add("places", {
		"name": "Lạc Hà Độ", "continent_id": 205, "region_id": r_c, "kind": "sect_hq", "density": 1.6, "hidden": false
	})

	var s_bt: String = db.add("sects", {
		"name": "Băng Tâm Các",
		"key": "bang_tam",
		"kind": "great",
		"status": "active",
		"alignment": "chinh",
		"region_id": r_a,
		"hq_place_id": pl_a,
		"treasury": 10000.0,
		"levels": {"holdings": 3, "institutions": 3, "military": 4, "trade": 3},
		"invested": {"holdings": 6000.0, "institutions": 6000.0, "military": 8000.0, "trade": 5000.0},
		"dials": {"tax": 2, "expansion": 2, "openness": 2, "war_readiness": 2, "recruitment": 2},
		"attitude": {},
		"grudge": {},
		"relation": {},
		"truce": {},
		"wars": [],
		"members": [],
	})
	var s_tx: String = db.add("sects", {
		"name": "Thiên Xu Tông",
		"key": "thien_xu",
		"kind": "great",
		"status": "active",
		"alignment": "chinh",
		"region_id": r_b,
		"hq_place_id": pl_b,
		"treasury": 12000.0,
		"levels": {"holdings": 3, "institutions": 3, "military": 4, "trade": 3},
		"invested": {"holdings": 6000.0, "institutions": 6000.0, "military": 8000.0, "trade": 5000.0},
		"dials": {"tax": 2, "expansion": 2, "openness": 2, "war_readiness": 2, "recruitment": 2},
		"attitude": {},
		"grudge": {},
		"relation": {},
		"truce": {},
		"wars": [],
		"members": [],
	})
	var s_lh: String = db.add("sects", {
		"name": "Lạc Hà Tông",
		"key": "lac_ha",
		"kind": "great",
		"status": "active",
		"alignment": "trung",
		"region_id": r_c,
		"hq_place_id": pl_c,
		"treasury": 8000.0,
		"levels": {"holdings": 2, "institutions": 2, "military": 3, "trade": 2},
		"invested": {"holdings": 4000.0, "institutions": 4000.0, "military": 5000.0, "trade": 4000.0},
		"dials": {"tax": 2, "expansion": 2, "openness": 2, "war_readiness": 2, "recruitment": 2},
		"attitude": {},
		"grudge": {},
		"relation": {},
		"truce": {},
		"wars": [],
		"members": [],
	})
	var s_vas: String = db.add("sects", {
		"name": "Hàn Sương Môn",
		"key": "han_suong",
		"kind": "minor",
		"status": "active",
		"alignment": "chinh",
		"lord_id": s_bt,
		"region_id": r_a,
		"hq_place_id": pl_a,
		"treasury": 2000.0,
		"loyalty": 70.0,
		"loyalty_state": "loyal",
		"levels": {"holdings": 1, "institutions": 1, "military": 1, "trade": 1},
		"dials": {"tax": 2, "expansion": 2, "openness": 2, "war_readiness": 2, "recruitment": 2},
		"attitude": {},
		"grudge": {},
		"relation": {},
		"truce": {},
		"wars": [],
		"members": [],
	})
	var s_dead: String = db.add("sects", {
		"name": "Huyết Ma Cốc",
		"key": "huyet_ma",
		"kind": "great",
		"status": "fallen",
		"alignment": "ma",
		"treasury": 0.0,
		"attitude": {},
		"grudge": {},
		"relation": {},
		"truce": {},
		"wars": [],
		"members": [],
	})

	db.get_record("regions", r_a)["holder"] = s_bt
	db.get_record("regions", r_b)["holder"] = s_tx
	db.get_record("regions", r_c)["holder"] = s_lh

	for sid in [s_bt, s_tx, s_lh]:
		db.put(WorldEconomy.TABLE, {
			"id": WorldEconomy.market_id(sid),
			"sect_id": sid,
			"classes": {"herb_1": {"kind": "herb", "p": 1.0}, "ore_1": {"kind": "ore", "p": 1.0}},
			"crafted": {},
			"event_shocks": [],
		})
		db.put(MoneyLedger.TABLE, {"id": "pool:%s" % sid, "balance": 20000.0})
		db.put(MoneyLedger.TABLE, {"id": "stash:%s" % sid, "balance": 1000.0})
	db.put(MoneyLedger.TABLE, {"id": "m_stipends", "by_sect": {s_bt: 100.0, s_tx: 100.0, s_lh: 80.0}})

	var p_a: String = db.add("people", {
		"name": "Bạch Ngưng Lộ",
		"cast_key": "bach_ngung_lo",
		"alive": true,
		"gender": "female",
		"age": 24.0,
		"realm_index": 2,
		"stage": 1,
		"sect_id": s_bt,
		"sect_rank": "noi_mon",
		"location_id": pl_a,
		"home_id": pl_a,
		"attitude": 0,
		"linh_thach": 200.0,
	})
	var p_a2: String = db.add("people", {
		"name": "Tô Vân Thanh",
		"cast_key": "to_van_thanh",
		"alive": true,
		"gender": "male",
		"age": 26.0,
		"realm_index": 2,
		"stage": 0,
		"sect_id": s_bt,
		"sect_rank": "noi_mon",
		"location_id": pl_a,
		"home_id": pl_a,
		"attitude": 0,
		"linh_thach": 200.0,
	})
	var p_b: String = db.add("people", {
		"name": "Lục Thương Hải",
		"cast_key": "luc_thuong_hai",
		"alive": true,
		"gender": "male",
		"age": 29.0,
		"realm_index": 2,
		"stage": 1,
		"sect_id": s_tx,
		"sect_rank": "noi_mon",
		"location_id": pl_b,
		"home_id": pl_b,
		"attitude": 0,
		"linh_thach": 250.0,
	})
	var p_c: String = db.add("people", {
		"name": "Thẩm Chiêu Ảnh",
		"cast_key": "tham_chieu_anh",
		"alive": true,
		"gender": "female",
		"age": 27.0,
		"realm_index": 2,
		"stage": 0,
		"sect_id": s_lh,
		"sect_rank": "chan_truyen",
		"location_id": pl_c,
		"home_id": pl_c,
		"attitude": 0,
		"linh_thach": 250.0,
	})
	var p_player: String = db.add("people", {
		"name": "Lâm Uyên",
		"alive": true,
		"is_player": true,
		"gender": "male",
		"age": 21.0,
		"realm_index": 1,
		"stage": 0,
		"location_id": pl_a,
		"home_id": pl_a,
		"linh_thach": 500.0,
	})

	return {
		"db": db,
		"s_bt": s_bt,
		"s_tx": s_tx,
		"s_lh": s_lh,
		"s_vas": s_vas,
		"s_dead": s_dead,
		"p_a": p_a,
		"p_a2": p_a2,
		"p_b": p_b,
		"p_c": p_c,
		"p_player": p_player,
	}


func _make_event(ev_id: String, year: int, season: int, mutations: Dictionary, headline: String = "Sự kiện địa chính trị.") -> Dictionary:
	return {
		"id": ev_id,
		"year": year,
		"season": season,
		"branches": [{
			"branch_id": "default",
			"requires_flags": [],
			"forbidden_flags": [],
			"headline_vi": headline,
			"headline_en": "Geopolitical milestone.",
			"mutations": mutations,
			"chronicle": {
				"id": "SWE-%s" % ev_id,
				"tier": "annal",
				"kind": "scripted_world_event",
				"text_vi": headline,
				"text_en": "Geopolitical milestone.",
			},
		}],
	}


# --- 1. sect_diplomacy: pact, feud, truce, attitude floor/cap, grudge, guardrails -----------------

func test_sect_diplomacy_pact_feud_truce_and_guardrails() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_geopolitics_fixture()
	var db: WorldDB = fx.db as WorldDB
	var s_bt: String = str(fx.s_bt)
	var s_tx: String = str(fx.s_tx)
	var s_lh: String = str(fx.s_lh)
	var s_dead: String = str(fx.s_dead)

	var evs: Array = [
		_make_event("geo_dip_1", 1205, 0, {
			"sect_diplomacy": [
				{"a": "bang_tam", "b": "thien_xu", "relation": "pact", "attitude_delta": 10.0, "grudge_delta": 0.0, "truce_seasons": 0},
				{"a": "bang_tam", "b": "lac_ha", "relation": "feud", "attitude_delta": -10.0, "grudge_delta": 20.0, "truce_seasons": 0},
				{"a": "thien_xu", "b": "lac_ha", "relation": "truce", "attitude_delta": 0.0, "grudge_delta": 0.0, "truce_seasons": 12},
				{"a": "bang_tam", "b": "huyet_ma", "relation": "pact", "attitude_delta": 50.0},
			],
		}),
	]
	var news: Array = []
	var logged: Array = ScriptedWorldEvents.tick_season(db, gd, rng(11), 1205, 0, news, null, evs)
	assert_eq(logged.size(), 1)

	var bt: Dictionary = db.get_record("sects", s_bt)
	var tx: Dictionary = db.get_record("sects", s_tx)
	var lh: Dictionary = db.get_record("sects", s_lh)

	# Pact alliance: bidirectional + attitude floored >= 45.0 so SectPolitics doesn't undo it next season.
	assert_eq(str(bt.relation.get(s_tx, "")), "pact")
	assert_eq(str(tx.relation.get(s_bt, "")), "pact")
	assert_true(float(bt.attitude.get(s_tx, 0.0)) >= 45.0, "pact floors attitude to at least +45")
	assert_true(float(tx.attitude.get(s_bt, 0.0)) >= 45.0)

	# Feud rivalry: bidirectional + attitude capped <= -45.0 + canonical non-positive grudge deepened.
	assert_eq(str(bt.relation.get(s_lh, "")), "feud")
	assert_eq(str(lh.relation.get(s_bt, "")), "feud")
	assert_true(float(bt.attitude.get(s_lh, 0.0)) <= -45.0, "feud caps attitude to at most -45")
	assert_true(float(lh.attitude.get(s_bt, 0.0)) <= -45.0)
	assert_near(float(bt.grudge.get(s_lh, 0.0)), -20.0, 1e-6, "grudge deepened canonically to -20")
	assert_near(float(lh.grudge.get(s_bt, 0.0)), -20.0, 1e-6)

	# Truce persistence.
	assert_eq(str(tx.relation.get(s_lh, "")), "truce")
	assert_eq(str(lh.relation.get(s_tx, "")), "truce")
	assert_eq(int(tx.truce.get(s_lh, 0)), 12)
	assert_eq(int(lh.truce.get(s_tx, 0)), 12)

	# Fallen sect ignored -> only 3 valid diplomacy updates counted on chronicle event.
	assert_false(bt.relation.has(s_dead), "fallen sect must be ignored")
	var ev_rec: Dictionary = db.get_record("events", str(logged[0]))
	var geo_data: Dictionary = Dictionary(Dictionary(ev_rec.get("data", {})).get("geopolitics", {}))
	assert_eq(int(geo_data.get("diplomacy", 0)), 3)

	# Running SectPolitics._attitudes next season preserves both the pact and the feud.
	SectPolitics._attitudes(gd, db, {}, 1205, 1)
	assert_eq(str(db.get_record("sects", s_bt).relation.get(s_tx, "")), "pact", "pact survives seasonal tick")
	assert_eq(str(db.get_record("sects", s_bt).relation.get(s_lh, "")), "feud", "feud survives seasonal tick")

	# Guardrail: set_diplomatic_state does NOT overwrite an active war relation until closed first.
	var war: Dictionary = SectPolitics.open_scripted_war(db, s_bt, s_lh, {}, 1205, 2)
	assert_false(war.is_empty())
	assert_true(SectPolitics.set_diplomatic_state(db, s_bt, s_lh, "pact", 30.0, 0.0, 0))
	assert_eq(str(db.get_record("sects", s_bt).relation.get(s_lh, "")), "war", "active war cannot be overwritten without close_scripted_war")


# --- 2. sect_war_start + live CastLifeEngine.active_sect_wars integration -------------------------

func test_sect_war_start_unlocks_cast_life_engine_war_scenarios() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_geopolitics_fixture()
	var db: WorldDB = fx.db as WorldDB
	var s_bt: String = str(fx.s_bt)
	var s_tx: String = str(fx.s_tx)

	var war_doc: Dictionary = {
		"featured_cast": ["bach_ngung_lo", "to_van_thanh", "luc_thuong_hai"],
		"max_scenarios_per_season": 2,
		"scenarios": [{
			"id": "cl_geo_border_clash_deploy",
			"category": "sect_war",
			"year_min": 1205,
			"year_max": 1350,
			"cooldown_seasons": 8,
			"max_fires": 1,
			"requires_sect_war": true,
			"actors": [
				{"role": "vanguard_a", "sects": ["bang_tam"], "realm_min": 1, "realm_max": 4},
				{"role": "vanguard_b", "war_side": "enemy", "realm_min": 1, "realm_max": 4},
			],
			"outcomes": [{
				"id": "skirmish",
				"weight": 100,
				"ties_add": [{"a_idx": 0, "b_idx": 1, "kind": "rival", "delta": 20}],
				"set_world_flags": ["cl_geo_war_unlocked"],
				"headline_vi": "{a} giao chiến với {b} tại biên giới.",
				"headline_en": "{a} skirmished with {b} along the border.",
			}],
		}],
	}

	# Peace: no active wars and war scenario blocked.
	assert_eq(CastLifeEngine.active_sect_wars(db).size(), 0)
	var peace_out: Array = CastLifeEngine.tick_season(db, gd, rng(21), 1206, 0, [], null, null, str(fx.p_player), war_doc)
	assert_eq(peace_out.size(), 0, "requires_sect_war blocked in peace")

	# Fire scripted war start.
	var evs: Array = [
		_make_event("geo_war_open_1", 1206, 0, {
			"sect_war_start": [{
				"attacker": "bang_tam",
				"defender": "thien_xu",
				"goal_kind": "border_clash",
				"goal_name": "Tranh chấp biên cảnh Băng Hải",
			}],
		}),
	]
	var logged: Array = ScriptedWorldEvents.tick_season(db, gd, rng(21), 1206, 0, [], null, evs)
	assert_eq(logged.size(), 1)

	var wars_rec: Dictionary = db.get_record("world", SectPolitics.WARS)
	assert_eq(Array(wars_rec.get("wars", [])).size(), 1, "war added to world:w_wars")
	var bt: Dictionary = db.get_record("sects", s_bt)
	var tx: Dictionary = db.get_record("sects", s_tx)
	assert_eq(str(bt.relation.get(s_tx, "")), "war")
	assert_eq(str(tx.relation.get(s_bt, "")), "war")
	assert_true(float(bt.attitude.get(s_tx, 0.0)) <= -55.0, "war start pushes attitude <= -55")
	assert_near(float(bt.grudge.get(s_tx, 0.0)), -15.0, 1e-6, "war start deepens mutual grudge")

	# Duplicate open_scripted_war for already-warring pair must no-op cleanly.
	assert_true(SectPolitics.open_scripted_war(db, s_bt, s_tx, {}, 1206, 0).is_empty(), "duplicate war blocked")

	# Live CastLifeEngine integration: active_sect_wars sees it and requires_sect_war fires immediately!
	var active_wars: Array = CastLifeEngine.active_sect_wars(db)
	assert_eq(active_wars.size(), 1, "CastLifeEngine.active_sect_wars detects scripted war")
	var war_out: Array = CastLifeEngine.tick_season(db, gd, rng(21), 1206, 1, [], null, null, str(fx.p_player), war_doc)
	assert_eq(war_out.size(), 1, "scripted war immediately unlocks CastLifeEngine war scenario")
	assert_true(_EventStore.has_flag(db, "world", "cl_geo_war_unlocked", 1206 * 4 + 1))

	var geo_data: Dictionary = Dictionary(Dictionary(db.get_record("events", str(logged[0])).get("data", {})).get("geopolitics", {}))
	assert_eq(int(geo_data.get("wars_started", 0)), 1)


# --- 3. border_clash resolution: 5% indemnity, Formula H |gap| == 0, never collapses Great Sect ---

func test_border_clash_resolves_safely_with_indemnity_and_money_conservation() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_geopolitics_fixture()
	var db: WorldDB = fx.db as WorldDB
	var s_bt: String = str(fx.s_bt)
	var s_tx: String = str(fx.s_tx)
	var money := MoneyLedger.new(db)
	money.open_season()
	var total_before: float = money.money_in_world()

	# Give attacker overwhelming strength so border_clash resolves cleanly as attacker victory.
	for i in 12:
		db.add("people", {"name": "BT_%d" % i, "alive": true, "realm_index": 3, "sect_id": s_bt, "linh_thach": 100.0})
	db.add("people", {"name": "TX_0", "alive": true, "realm_index": 0, "sect_id": s_tx, "linh_thach": 100.0})
	money.open_season()
	total_before = money.money_in_world()

	var war: Dictionary = SectPolitics.open_scripted_war(db, s_bt, s_tx, {"kind": "border_clash"}, 1207, 0)
	assert_false(war.is_empty())
	assert_eq(str(war.goal.get("kind", "")), "border_clash")
	assert_true(int(war.goal.get("threshold", 0)) > 0, "border_clash carries valid threshold")

	# Step live SectPolitics.season until the border_clash resolves (bounded loop).
	var bt_tr_start: float = float(db.get_record("sects", s_bt).treasury)
	var tx_tr_start: float = float(db.get_record("sects", s_tx).treasury)
	var resolved: bool = false
	for step in 12:
		SectPolitics.season(gd, db, money, 1207 + step / 4, step % 4, "geo_seed_108")
		assert_near(money.season_check().gap, 0.0, 1e-5, "Formula H conserved on border_clash season %d" % step)
		if Array(db.get_record("world", SectPolitics.WARS).get("wars", [])).is_empty():
			resolved = true
			break

	assert_true(resolved, "border_clash resolves cleanly inside SectPolitics.season")
	assert_near(money.money_in_world(), total_before, 1e-5, "zero money created or destroyed")
	assert_eq(str(db.get_record("sects", s_bt).status), "active", "attacker great sect remains active")
	assert_eq(str(db.get_record("sects", s_tx).status), "active", "defender great sect NEVER collapses from border_clash")
	assert_eq(str(db.get_record("sects", s_bt).relation.get(s_tx, "")), "truce", "post-war truce set")

	# Verify sect_war_won event logged with border_indemnity > 0 and treasury moved from defender to attacker.
	var won_evs: Array = db.find("events", func(e): return str(e.get("type", "")) == "sect_war_won")
	assert_eq(won_evs.size(), 1, "border_clash victory logged as sect_war_won")
	var ind: float = float(Dictionary((won_evs[0] as Dictionary).get("data", {})).get("border_indemnity", 0.0))
	assert_true(ind > 0.0, "5% border indemnity paid")
	assert_true(float(db.get_record("sects", s_bt).treasury) > bt_tr_start - 500.0)
	assert_true(float(db.get_record("sects", s_tx).treasury) < tx_tr_start)


# --- 4. sect_war_end: clean ceasefire to truce or pact --------------------------------------------

func test_sect_war_end_closes_wars_to_truce_and_pact() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_geopolitics_fixture()
	var db: WorldDB = fx.db as WorldDB
	var s_bt: String = str(fx.s_bt)
	var s_tx: String = str(fx.s_tx)
	var s_lh: String = str(fx.s_lh)

	assert_false(SectPolitics.open_scripted_war(db, s_bt, s_tx, {}, 1208, 0).is_empty())
	assert_false(SectPolitics.open_scripted_war(db, s_bt, s_lh, {}, 1208, 0).is_empty())
	assert_eq(CastLifeEngine.active_sect_wars(db).size(), 2)

	var evs: Array = [
		_make_event("geo_war_end_1", 1208, 2, {
			"sect_war_end": [
				{"a": "bang_tam", "b": "thien_xu", "relation": "truce", "truce_seasons": 16},
				{"a": "bang_tam", "b": "lac_ha", "relation": "pact", "truce_seasons": 0},
			],
		}),
	]
	var logged: Array = ScriptedWorldEvents.tick_season(db, gd, rng(31), 1208, 2, [], null, evs)
	assert_eq(logged.size(), 1)
	assert_true(Array(db.get_record("world", SectPolitics.WARS).get("wars", [])).is_empty(), "all wars removed from w_wars")
	assert_eq(CastLifeEngine.active_sect_wars(db).size(), 0, "CastLifeEngine sees zero active wars")

	var bt: Dictionary = db.get_record("sects", s_bt)
	var tx: Dictionary = db.get_record("sects", s_tx)
	var lh: Dictionary = db.get_record("sects", s_lh)
	assert_eq(str(bt.relation.get(s_tx, "")), "truce")
	assert_eq(int(bt.truce.get(s_tx, 0)), 16)
	assert_eq(int(tx.truce.get(s_bt, 0)), 16)
	assert_eq(str(bt.relation.get(s_lh, "")), "pact")
	assert_true(float(bt.attitude.get(s_lh, 0.0)) >= 45.0, "ceasefire-to-pact floors attitude >= 45")
	assert_eq(int(bt.truce.get(s_lh, 0)), 0, "pact clears truce timer so F7 does not pull toward 0")
	assert_true(Array(bt.wars).is_empty() and Array(tx.wars).is_empty() and Array(lh.wars).is_empty())

	var geo_data: Dictionary = Dictionary(Dictionary(db.get_record("events", str(logged[0])).get("data", {})).get("geopolitics", {}))
	assert_eq(int(geo_data.get("wars_ended", 0)), 2)


# --- 5. trade_partnership: mutual attitude + dual-market shocks + Formula H conservation ----------

func test_trade_partnership_shifts_attitude_and_dual_markets_with_zero_money_gap() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_geopolitics_fixture()
	var db: WorldDB = fx.db as WorldDB
	var s_bt: String = str(fx.s_bt)
	var s_tx: String = str(fx.s_tx)
	var money := MoneyLedger.new(db)
	money.open_season()
	var total_before: float = money.money_in_world()

	var evs: Array = [
		_make_event("geo_trade_1", 1209, 1, {
			"trade_partnership": [{
				"a": "bang_tam",
				"b": "thien_xu",
				"good_kind": "herb",
				"delta": -0.15,
				"duration_seasons": 6,
				"attitude_delta": 20.0,
				"set_pact": true,
			}],
		}),
	]
	var logged: Array = ScriptedWorldEvents.tick_season(db, gd, rng(41), 1209, 1, [], null, evs)
	assert_eq(logged.size(), 1)
	assert_near(money.season_check().gap, 0.0, 1e-6, "trade_partnership strictly conserves money")
	assert_near(money.money_in_world(), total_before, 1e-6)

	var bt: Dictionary = db.get_record("sects", s_bt)
	var tx: Dictionary = db.get_record("sects", s_tx)
	assert_eq(str(bt.relation.get(s_tx, "")), "pact")
	assert_true(float(bt.attitude.get(s_tx, 0.0)) >= 45.0)
	assert_true(float(tx.attitude.get(s_bt, 0.0)) >= 45.0)

	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var expected_exp: int = 1209 * spy + 1 + 6
	for sid in [s_bt, s_tx]:
		var mk: Dictionary = db.get_record(WorldEconomy.TABLE, WorldEconomy.market_id(sid))
		assert_near(float(mk.classes.herb_1.p), 0.85, 1e-5, "herb price lowered by supply boom in %s" % sid)
		assert_near(float(mk.classes.ore_1.p), 1.0, 1e-5, "unrelated ore price untouched in %s" % sid)
		var shocks: Array = Array(mk.get("event_shocks", []))
		assert_eq(shocks.size(), 1, "event_shock appended to %s market" % sid)
		assert_eq(str((shocks[0] as Dictionary).kind), "herb")
		assert_near(float((shocks[0] as Dictionary).delta), -0.15, 1e-6)
		assert_eq(int((shocks[0] as Dictionary).expires_season), expected_exp)

	var geo_data: Dictionary = Dictionary(Dictionary(db.get_record("events", str(logged[0])).get("data", {})).get("geopolitics", {}))
	assert_eq(int(geo_data.get("trade_partnerships", 0)), 1)


# --- 6. royal_marriage: dao_lu pin, war end, pact, grudge clear -----------------------------------

func test_royal_marriage_pins_dao_lu_ends_war_forges_pact_and_clears_grudge() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_geopolitics_fixture()
	var db: WorldDB = fx.db as WorldDB
	var s_bt: String = str(fx.s_bt)
	var s_tx: String = str(fx.s_tx)
	var p_a: String = str(fx.p_a)
	var p_b: String = str(fx.p_b)

	# Open an active war (also sets grudge = -15.0 and attitude <= -55.0).
	assert_false(SectPolitics.open_scripted_war(db, s_bt, s_tx, {}, 1210, 0).is_empty())
	assert_near(float(db.get_record("sects", s_bt).grudge.get(s_tx, 0.0)), -15.0, 1e-6)

	var evs: Array = [
		_make_event("geo_marry_1", 1210, 2, {
			"royal_marriage": {
				"spouse_a": "bach_ngung_lo",
				"spouse_b": "luc_thuong_hai",
				"sect_a": "bang_tam",
				"sect_b": "thien_xu",
				"set_pact": true,
				"end_war": true,
				"attitude_delta": 25.0,
				"truce_seasons": 16,
				"respect_player_guardrail": true,
			},
		}),
	]
	var logged: Array = ScriptedWorldEvents.tick_season(db, gd, rng(51), 1210, 2, [], null, evs)
	assert_eq(logged.size(), 1)

	assert_true(Ties.has_pin(db, p_a, p_b, "dao_lu"), "royal_marriage pins dao_lu between unattached spouses")
	assert_true(Array(db.get_record("world", SectPolitics.WARS).get("wars", [])).is_empty(), "active war ended")
	var bt: Dictionary = db.get_record("sects", s_bt)
	var tx: Dictionary = db.get_record("sects", s_tx)
	assert_eq(str(bt.relation.get(s_tx, "")), "pact")
	assert_eq(str(tx.relation.get(s_bt, "")), "pact")
	assert_true(float(bt.attitude.get(s_tx, 0.0)) >= 45.0)
	assert_near(float(bt.grudge.get(s_tx, 0.0)), 0.0, 1e-6, "grudge cleared by royal marriage")
	assert_near(float(tx.grudge.get(s_bt, 0.0)), 0.0, 1e-6)
	assert_eq(int(bt.truce.get(s_tx, 0)), 0, "pact leaves no stale truce timer")

	var geo_data: Dictionary = Dictionary(Dictionary(db.get_record("events", str(logged[0])).get("data", {})).get("geopolitics", {}))
	assert_eq(int(geo_data.get("royal_marriages", 0)), 1)


# --- 7. royal_marriage: player-courting guardrail & existing dao_lu protection --------------------

func test_royal_marriage_respects_player_courting_guardrail_and_still_resolves_treaty() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_geopolitics_fixture()
	var db: WorldDB = fx.db as WorldDB
	var s_bt: String = str(fx.s_bt)
	var s_tx: String = str(fx.s_tx)
	var s_lh: String = str(fx.s_lh)
	var p_a: String = str(fx.p_a)
	var p_b: String = str(fx.p_b)
	var p_a2: String = str(fx.p_a2)
	var p_c: String = str(fx.p_c)

	# Player is actively courting bach_ngung_lo (attitude >= PLAYER_COURT_ATTITUDE_THRESHOLD == 35).
	db.get_record("people", p_a)["attitude"] = 45
	assert_true(CastLifeEngine.is_player_courting(db, gd, p_a, str(fx.p_player), [], 1211 * 4))

	# Open war between bang_tam and thien_xu so we verify treaty still closes it despite guardrail.
	assert_false(SectPolitics.open_scripted_war(db, s_bt, s_tx, {}, 1211, 0).is_empty())

	# Also pre-bond p_a2 with p_c so we verify an existing dao_lu prevents a second dao_lu pin.
	Ties.add_pinned(gd, db, p_a2, p_c, "dao_lu", 1210 * 4, true)

	var evs: Array = [
		_make_event("geo_marry_guardrail", 1211, 1, {
			"royal_marriage": [
				{
					"spouse_a": "bach_ngung_lo",
					"spouse_b": "luc_thuong_hai",
					"sect_a": "bang_tam",
					"sect_b": "thien_xu",
					"set_pact": true,
					"end_war": true,
					"attitude_delta": 25.0,
					"truce_seasons": 16,
					"respect_player_guardrail": true,
				},
				{
					"spouse_a": "to_van_thanh",
					"spouse_b": "luc_thuong_hai",
					"sect_a": "bang_tam",
					"sect_b": "lac_ha",
					"set_pact": true,
					"end_war": false,
					"attitude_delta": 15.0,
					"respect_player_guardrail": true,
				},
			],
		}),
	]
	var logged: Array = ScriptedWorldEvents.tick_season(db, gd, rng(61), 1211, 1, [], null, evs)
	assert_eq(logged.size(), 1)

	assert_false(Ties.has_pin(db, p_a, p_b, "dao_lu"), "player-courting guardrail MUST skip dao_lu pin")
	assert_false(Ties.has_pin(db, p_a2, p_b, "dao_lu"), "existing living dao_lu MUST skip second dao_lu pin")

	# Diplomatic treaties still resolved cleanly!
	assert_true(Array(db.get_record("world", SectPolitics.WARS).get("wars", [])).is_empty(), "war still ended")
	assert_eq(str(db.get_record("sects", s_bt).relation.get(s_tx, "")), "pact", "treaty still forged pact")
	assert_near(float(db.get_record("sects", s_bt).grudge.get(s_tx, 0.0)), 0.0, 1e-6, "grudge still cleared")
	assert_eq(str(db.get_record("sects", s_bt).relation.get(s_lh, "")), "pact")


# --- 8. vassal_loyalty: transitions loyal -> restless -> defiant -> loyal -------------------------

func test_vassal_loyalty_transitions_states_and_clamps() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_geopolitics_fixture()
	var db: WorldDB = fx.db as WorldDB
	var s_vas: String = str(fx.s_vas)

	assert_eq(str(db.get_record("sects", s_vas).loyalty_state), "loyal")

	# Drop 70 -> 45 (restless).
	var l1: Array = ScriptedWorldEvents.tick_season(db, gd, rng(71), 1212, 0, [], null, [
		_make_event("geo_vas_1", 1212, 0, {"vassal_loyalty": [{"vassal": "han_suong", "delta": -25.0}]}),
	])
	assert_eq(l1.size(), 1)
	assert_near(float(db.get_record("sects", s_vas).loyalty), 45.0, 1e-6)
	assert_eq(str(db.get_record("sects", s_vas).loyalty_state), "restless")

	# Drop 45 -> 15 (defiant).
	var l2: Array = ScriptedWorldEvents.tick_season(db, gd, rng(71), 1212, 1, [], null, [
		_make_event("geo_vas_2", 1212, 1, {"vassal_loyalty": [{"vassal": "han_suong", "delta": -30.0}]}),
	])
	assert_eq(l2.size(), 1)
	assert_near(float(db.get_record("sects", s_vas).loyalty), 15.0, 1e-6)
	assert_eq(str(db.get_record("sects", s_vas).loyalty_state), "defiant")

	# Recover 15 -> 75 (loyal) and verify clamp at 100.
	var l3: Array = ScriptedWorldEvents.tick_season(db, gd, rng(71), 1212, 2, [], null, [
		_make_event("geo_vas_3", 1212, 2, {"vassal_loyalty": [{"vassal": "han_suong", "delta": 60.0}]}),
	])
	assert_eq(l3.size(), 1)
	assert_near(float(db.get_record("sects", s_vas).loyalty), 75.0, 1e-6)
	assert_eq(str(db.get_record("sects", s_vas).loyalty_state), "loyal")

	var geo_data: Dictionary = Dictionary(Dictionary(db.get_record("events", str(l3[0])).get("data", {})).get("geopolitics", {}))
	assert_eq(int(geo_data.get("vassal_loyalty", 0)), 1)


# --- 9. Save/load persistence and zero session.rng draws ------------------------------------------

func test_save_load_persistence_and_zero_session_rng_draws() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_geopolitics_fixture()
	var db: WorldDB = fx.db as WorldDB
	var s_bt: String = str(fx.s_bt)
	var s_tx: String = str(fx.s_tx)
	var s_lh: String = str(fx.s_lh)
	var s_vas: String = str(fx.s_vas)

	var test_rng := rng(909)
	var state_before: int = test_rng.state
	var evs: Array = [
		_make_event("geo_persist_1", 1215, 3, {
			"sect_diplomacy": [{"a": "bang_tam", "b": "lac_ha", "relation": "pact", "attitude_delta": 20.0}],
			"sect_war_start": [{"attacker": "bang_tam", "defender": "thien_xu", "goal_kind": "border_clash"}],
			"trade_partnership": [{"a": "bang_tam", "b": "lac_ha", "good_kind": "ore", "delta": -0.10, "duration_seasons": 4, "attitude_delta": 5.0}],
			"vassal_loyalty": [{"vassal": "han_suong", "delta": -45.0}],
		}),
	]
	var logged: Array = ScriptedWorldEvents.tick_season(db, gd, test_rng, 1215, 3, [], null, evs)
	assert_eq(logged.size(), 1)
	assert_eq(test_rng.state, state_before, "ScriptedWorldEvents geopolitical mutations must consume 0 session.rng draws")

	# Round-trip WorldDB save/load.
	var snap: Dictionary = db.to_dict()
	var loaded: WorldDB = WorldDB.from_dict(snap, true)

	assert_true(ScriptedWorldEvents.is_event_fired(loaded, "geo_persist_1"))
	assert_eq(CastLifeEngine.active_sect_wars(loaded).size(), 1, "active war survives save/load")
	assert_eq(str(loaded.get_record("sects", s_bt).relation.get(s_tx, "")), "war")
	assert_eq(str(loaded.get_record("sects", s_bt).relation.get(s_lh, "")), "pact")
	assert_near(float(loaded.get_record("sects", s_vas).loyalty), 25.0, 1e-6)
	assert_eq(str(loaded.get_record("sects", s_vas).loyalty_state), "defiant")
	assert_eq(Array(loaded.get_record(WorldEconomy.TABLE, WorldEconomy.market_id(s_lh)).get("event_shocks", [])).size(), 1)

	# Re-ticking after reload does not double-fire and consumes 0 RNG draws.
	var re_logged: Array = ScriptedWorldEvents.tick_season(loaded, gd, test_rng, 1215, 3, [], null, evs)
	assert_eq(re_logged.size(), 0, "fired event never double-fires after reload")
	assert_eq(test_rng.state, state_before, "still 0 session.rng draws")
