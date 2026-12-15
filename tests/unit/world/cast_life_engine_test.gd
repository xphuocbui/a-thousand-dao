extends DaoTestSuite
## Unit & parity tests for Act IV Engine Lane A4-E1 (`CastLifeEngine`):
## 1. Autonomous dungeon expedition scenarios (weighted outcomes, ties, interpolation, cooldown/max_fires, 0 RNG draws).
## 2. Live `SectPolitics` war deployment scenarios (peace gate, active war detection, `war_side: same` & `enemy`).
## 3. Organic relationship milestones (`min_friend:60` + `not_pinned:ket_nghia` -> `ket_nghia`).
## 4. Authored 3-stage NPC courtship arcs (`Spark -> Trial -> Vow dao_lu`, spacing, 2/season default cap).
## 5. Hard player-agency guardrail (`attitude >= 35`, `dao_lu`, explicit & auto-derived protected romance flags).
## 6. World-state sect-war branching inside courtship (`"peace"` vs `requires_sect_war: true` parting branch).
## 7. Timed & pool-refill cast arrivals (`BuildGenerator` canonical spawn, ties, flags, MoneyLedger Formula H `|gap| == 0`).
## 8. Save/load persistence of `world:w_cast_life` and deterministic parity across reloads.
## 9. Graceful no-op fallback when `cast_life_events` is absent from `GameData`.

const _EventStore = preload("res://src/gameplay/events/event_store.gd")
const CastLifeEngine = preload("res://src/gameplay/world/cast_life_engine.gd")
const ScriptedWorldEvents = preload("res://src/gameplay/world/scripted_world_events.gd")


func _make_world_fixture() -> Dictionary:
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "seed": "cast_life_seed_42"})
	var r_north: String = db.add("regions", {"name": "Băng Hải", "continent_id": 1, "places": []})
	var r_south: String = db.add("regions", {"name": "Nam Minh", "continent_id": 2, "places": []})

	var pl_bt: String = db.add("places", {
		"name": "Băng Tâm Các",
		"continent_id": 42,
		"region_id": r_north,
		"kind": "sect_hq",
		"density": 2.0,
		"hidden": false,
	})
	var pl_tx: String = db.add("places", {
		"name": "Thiên Xu Phong",
		"continent_id": 101,
		"region_id": r_north,
		"kind": "sect_hq",
		"density": 1.8,
		"hidden": false,
	})
	var pl_south: String = db.add("places", {
		"name": "Nam Minh Thành",
		"continent_id": 301,
		"region_id": r_south,
		"kind": "city",
		"density": 1.4,
		"hidden": false,
	})

	var s_bt: String = db.add("sects", {
		"name": "Băng Tâm Các",
		"key": "bang_tam",
		"kind": "great",
		"status": "active",
		"specialty": "kiem_tu",
		"hq_place_id": pl_bt,
		"treasury": 10000.0,
		"attitude": {},
		"relation": {},
		"wars": [],
		"members": [],
	})
	var s_tx: String = db.add("sects", {
		"name": "Thiên Xu Tông",
		"key": "thien_xu",
		"kind": "great",
		"status": "active",
		"specialty": "tran_phap",
		"hq_place_id": pl_tx,
		"treasury": 12000.0,
		"attitude": {},
		"relation": {},
		"wars": [],
		"members": [],
	})

	db.put(WorldEconomy.TABLE, {
		"id": WorldEconomy.market_id(s_bt),
		"sect_id": s_bt,
		"classes": {"herb_1": {"kind": "herb", "p": 1.0}},
		"event_shocks": [],
	})
	db.put(MoneyLedger.TABLE, {"id": "pool:%s" % s_bt, "balance": 20000.0})
	db.put(MoneyLedger.TABLE, {"id": "stash:%s" % s_bt, "balance": 1000.0})

	var p_a: String = db.add("people", {
		"name": "Bạch Ngưng Lộ",
		"cast_key": "bach_ngung_lo",
		"alive": true,
		"gender": "female",
		"age": 24.0,
		"realm_index": 1,
		"stage": 2,
		"sect_id": s_bt,
		"sect_rank": "noi_mon",
		"location_id": pl_bt,
		"home_id": pl_bt,
		"attitude": 0,
		"linh_thach": 250.0,
		"thien_phu": {"tu_chat": 85, "ngo_tinh": 80, "co_duyen": 75, "khi_van": 82, "dao_tam": 84},
		"npc_traits": {"personality": ["calm"], "gained": [], "path": [], "health": [], "coping": {}},
	})
	var p_b: String = db.add("people", {
		"name": "Tô Vân Thanh",
		"cast_key": "to_van_thanh",
		"alive": true,
		"gender": "male",
		"age": 26.0,
		"realm_index": 1,
		"stage": 3,
		"sect_id": s_bt,
		"sect_rank": "noi_mon",
		"location_id": pl_bt,
		"home_id": pl_bt,
		"attitude": 0,
		"linh_thach": 300.0,
		"thien_phu": {"tu_chat": 80, "ngo_tinh": 78, "co_duyen": 72, "khi_van": 76, "dao_tam": 80},
		"npc_traits": {"personality": ["diligent"], "gained": [], "path": [], "health": [], "coping": {}},
	})
	var p_c: String = db.add("people", {
		"name": "Thẩm Chiêu Ảnh",
		"cast_key": "tham_chieu_anh",
		"alive": true,
		"gender": "female",
		"age": 29.0,
		"realm_index": 2,
		"stage": 1,
		"sect_id": s_tx,
		"sect_rank": "chan_truyen",
		"location_id": pl_tx,
		"home_id": pl_tx,
		"attitude": 0,
		"linh_thach": 400.0,
		"thien_phu": {"tu_chat": 88, "ngo_tinh": 84, "co_duyen": 80, "khi_van": 85, "dao_tam": 86},
		"npc_traits": {"personality": ["calm"], "gained": [], "path": [], "health": [], "coping": {}},
	})
	var p_d: String = db.add("people", {
		"name": "Lục Thương Hải",
		"cast_key": "luc_thuong_hai",
		"alive": true,
		"gender": "male",
		"age": 31.0,
		"realm_index": 2,
		"stage": 0,
		"sect_id": s_tx,
		"sect_rank": "noi_mon",
		"location_id": pl_south,
		"home_id": pl_south,
		"attitude": 0,
		"linh_thach": 150.0,
		"thien_phu": {"tu_chat": 75, "ngo_tinh": 74, "co_duyen": 70, "khi_van": 70, "dao_tam": 78},
		"npc_traits": {"personality": ["brave"], "gained": [], "path": [], "health": [], "coping": {}},
	})
	var p_player: String = db.add("people", {
		"name": "Lâm Uyên",
		"alive": true,
		"is_player": true,
		"gender": "male",
		"age": 20.0,
		"realm_index": 1,
		"stage": 0,
		"location_id": pl_bt,
		"met_list": [],
	})

	var rec_bt: Dictionary = db.get_record("sects", s_bt)
	rec_bt["members"] = [p_a, p_b]
	db.put("sects", rec_bt)
	var rec_tx: Dictionary = db.get_record("sects", s_tx)
	rec_tx["members"] = [p_c, p_d]
	db.put("sects", rec_tx)

	return {
		"db": db,
		"r_north": r_north,
		"r_south": r_south,
		"pl_bt": pl_bt,
		"pl_tx": pl_tx,
		"pl_south": pl_south,
		"s_bt": s_bt,
		"s_tx": s_tx,
		"p_a": p_a,
		"p_b": p_b,
		"p_c": p_c,
		"p_d": p_d,
		"p_player": p_player,
	}


func _declare_war(db: WorldDB, sid_a: String, sid_b: String) -> void:
	var sa: Dictionary = db.get_record("sects", sid_a)
	var sb: Dictionary = db.get_record("sects", sid_b)
	sa["relation"] = {sid_b: "war"}
	sb["relation"] = {sid_a: "war"}
	sa["wars"] = [sid_b]
	sb["wars"] = [sid_a]
	db.put("sects", sa)
	db.put("sects", sb)
	db.put("world", {
		"id": SectPolitics.WARS,
		"wars": [{"id": "war1", "a": sid_a, "d": sid_b, "ws": 0, "seasons": 1}],
		"next": 2,
	})


func _first_gained_trait(gd: GameData) -> String:
	for tr in gd.file(NpcTraits.FILE).get("gained", []):
		if tr is Dictionary and str((tr as Dictionary).get("id", "")) != "":
			return str((tr as Dictionary)["id"])
	return ""


func _first_artifact_base(gd: GameData) -> String:
	if not gd.artifact_base("kiem").is_empty():
		return "kiem"
	for b in gd.artifacts_file().get("bases", []):
		if b is Dictionary and str((b as Dictionary).get("id", "")) != "":
			return str((b as Dictionary)["id"])
	return ""


# --- 1. Autonomous Dungeon Expedition Scenario ----------------------------------------------------

func test_expedition_scenario_outcomes_ties_interpolation_cooldown_max_fires_zero_rng() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_world_fixture()
	var db: WorldDB = fx.db as WorldDB
	var gained_tid: String = _first_gained_trait(gd)
	var base_id: String = _first_artifact_base(gd)

	var doc: Dictionary = {
		"featured_cast": ["bach_ngung_lo", "to_van_thanh"],
		"max_scenarios_per_season": 2,
		"scenarios": [
			{
				"id": "cl_exp_starfall_crypt",
				"category": "expedition",
				"year_min": 1205,
				"year_max": 1350,
				"cooldown_seasons": 4,
				"max_fires": 2,
				"same_region": true,
				"actors": [
					{"role": "leader", "cast_keys": [], "sects": [], "realm_min": 1, "realm_max": 4, "tie_to_first": ""},
					{"role": "partner", "cast_keys": [], "sects": [], "realm_min": 1, "realm_max": 4, "tie_to_first": "any"},
				],
				"outcomes": [
					{
						"id": "triumph",
						"weight": 50,
						"min_avg_realm": 1,
						"ties_add": [{"a_idx": 0, "b_idx": 1, "kind": "friend", "delta": 22}],
						"grant_traits": [{"actor_idx": 0, "trait": gained_tid}],
						"grant_gear": [{"actor_idx": 0, "base": base_id, "grade": 1, "element": "bang", "name_vi": "Tinh Vẫn Hàn Kiếm", "name_en": "Starfall Frost Blade"}],
						"set_world_flags": ["cl_exp_starfall_triumph"],
						"headline_vi": "{a} cùng {b} phá giải cổ mộ tại {place}.",
						"headline_en": "{a} and {b} cleared the ancient crypt near {place}.",
						"text_vi": "{a} ({sect_a}) và {b} đồng hành thám hiểm cổ mộ gần {place}, đại hoạch toàn thắng.",
						"text_en": "{a} of {sect_a} and {b} ventured into the crypt near {place} and returned triumphant.",
					},
					{
						"id": "narrow_escape",
						"weight": 30,
						"min_avg_realm": 1,
						"ties_add": [{"a_idx": 0, "b_idx": 1, "kind": "friend", "delta": 14}],
						"set_world_flags": ["cl_exp_starfall_escape"],
						"headline_vi": "{a} cùng {b} hiểm cảnh đào thoát tại {place}.",
						"headline_en": "{a} and {b} narrowly escaped the crypt near {place}.",
						"text_vi": "{a} cùng {b} chạm phải cấm chế cổ xưa tại {place} nhưng kịp yểm trợ nhau rút lui.",
						"text_en": "{a} and {b} triggered an ancient restriction near {place} and escaped together.",
					},
					{
						"id": "dispute",
						"weight": 20,
						"min_avg_realm": 1,
						"ties_add": [{"a_idx": 0, "b_idx": 1, "kind": "rival", "delta": 18}],
						"set_world_flags": ["cl_exp_starfall_dispute"],
						"headline_vi": "{a} và {b} tranh đoạt cơ duyên tại {place}.",
						"headline_en": "{a} and {b} clashed over spoils near {place}.",
						"text_vi": "{a} cùng {b} bất đồng khi phân chia bảo vật tại {place}.",
						"text_en": "{a} and {b} fell into dispute over relics recovered near {place}.",
					},
				],
			},
		],
	}

	var test_rng := rng(101)
	var state_before: int = test_rng.state
	var news: Array = []

	# Before year_min: must not fire.
	var early: Array = CastLifeEngine.tick_season(db, gd, test_rng, 1204, 3, news, null, null, str(fx.p_player), doc)
	assert_eq(early.size(), 0)
	assert_eq(test_rng.state, state_before, "0 session.rng draws")

	# Fire #1 at year 1205, season 0.
	var f1: Array = CastLifeEngine.tick_season(db, gd, test_rng, 1205, 0, news, null, null, str(fx.p_player), doc)
	assert_eq(f1.size(), 1)
	assert_eq(news.size(), 1)
	assert_eq(test_rng.state, state_before, "0 session.rng draws after expedition fire")

	var ev1: Dictionary = db.get_record("events", str(f1[0]))
	var d1: Dictionary = ev1.get("data", {}) as Dictionary
	assert_true(bool(d1.get("scripted", false)))
	assert_true(bool(d1.get("cast_life", false)))
	assert_eq(str(d1.get("category", "")), "expedition")
	var out_id: String = str(d1.get("outcome_id", ""))
	assert_true(out_id in ["triumph", "narrow_escape", "dispute"], "outcome must be one of the 3 defined outcomes")
	assert_eq(str(d1.get("headline_vi", "")).find("{"), -1, "no uninterpolated tokens in VI headline")
	assert_eq(str(d1.get("headline_en", "")).find("{"), -1, "no uninterpolated tokens in EN headline")
	assert_true(str(d1.get("headline_vi", "")).contains("Bạch Ngưng Lộ"), "actor name interpolated in VI")
	assert_true(str(d1.get("headline_en", "")).contains("Tô Vân Thanh"), "partner name interpolated in EN")
	assert_true(str(d1.get("headline_vi", "")).contains("Băng Tâm Các"), "place interpolated in VI")

	# Real Ties mutation occurred between the two cast members.
	var tie_rec: Dictionary = db.tie_between(str(fx.p_a), str(fx.p_b))
	assert_false(tie_rec.is_empty(), "expedition must write a real Ties record")

	# Cooldown check: 2 seasons later (< 4) must NOT fire.
	var during_cd: Array = CastLifeEngine.tick_season(db, gd, test_rng, 1205, 2, news, null, null, str(fx.p_player), doc)
	assert_eq(during_cd.size(), 0, "cooldown_seasons blocks early re-fire")

	# Fire #2 after cooldown (4 seasons later -> 1206, season 0).
	var f2: Array = CastLifeEngine.tick_season(db, gd, test_rng, 1206, 0, news, null, null, str(fx.p_player), doc)
	assert_eq(f2.size(), 1, "re-fires cleanly once cooldown elapses")

	# Max fires check (max_fires == 2): 10 years later must NOT fire again.
	var f3: Array = CastLifeEngine.tick_season(db, gd, test_rng, 1216, 0, news, null, null, str(fx.p_player), doc)
	assert_eq(f3.size(), 0, "max_fires caps total fires")
	assert_eq(test_rng.state, state_before, "0 session.rng draws across all ticks")


# --- 2. Live SectPolitics War Deployment Scenario -------------------------------------------------

func test_sect_war_deployment_scenario_respects_peace_war_and_sides() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_world_fixture()
	var db: WorldDB = fx.db as WorldDB
	var ledger := MoneyLedger.new(db)
	ledger.open_season()
	var m_before: float = ledger.money_in_world()

	assert_eq(CastLifeEngine.active_sect_wars(db).size(), 0, "no wars in peace")

	var doc: Dictionary = {
		"featured_cast": ["bach_ngung_lo", "to_van_thanh", "tham_chieu_anh"],
		"max_scenarios_per_season": 2,
		"scenarios": [
			{
				"id": "cl_war_vanguard_allies",
				"category": "sect_war",
				"year_min": 1205,
				"year_max": 1350,
				"cooldown_seasons": 8,
				"max_fires": 1,
				"requires_sect_war": true,
				"actors": [
					{"role": "commander", "sects": ["bang_tam"], "realm_min": 1, "realm_max": 4},
					{"role": "ally", "war_side": "same", "realm_min": 1, "realm_max": 4},
				],
				"outcomes": [
					{
						"id": "triumph",
						"weight": 100,
						"ties_add": [{"a_idx": 0, "b_idx": 1, "kind": "friend", "delta": 25}],
						"market_shock": [{"sect": "bang_tam", "good_kind": "herb", "delta": 0.25, "duration_seasons": 4}],
						"set_world_flags": ["cl_war_allies_fired"],
						"headline_vi": "{a} cùng đồng môn {b} xuất chinh bảo vệ {sect_a}.",
						"headline_en": "{a} and sectmate {b} deployed to defend {sect_a}.",
					},
				],
			},
			{
				"id": "cl_war_frontline_clash",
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
				"outcomes": [
					{
						"id": "dispute",
						"weight": 100,
						"ties_add": [{"a_idx": 0, "b_idx": 1, "kind": "rival", "delta": 30}],
						"sect_relations": [{"a": "{sect_a}", "b": "{sect_b}", "delta": -15.0}],
						"set_world_flags": ["cl_war_clash_fired"],
						"headline_vi": "{a} giao phong với {b} của {sect_b} ngoài tiền tuyến.",
						"headline_en": "{a} clashed with {b} of {sect_b} on the frontline.",
					},
				],
			},
		],
	}

	# In peace: neither war scenario may fire.
	var peace_ids: Array = CastLifeEngine.tick_season(db, gd, rng(201), 1210, 0, [], null, null, str(fx.p_player), doc)
	assert_eq(peace_ids.size(), 0, "requires_sect_war blocks firing in peace")

	# Declare war between bang_tam and thien_xu.
	_declare_war(db, str(fx.s_bt), str(fx.s_tx))
	var wars: Array = CastLifeEngine.active_sect_wars(db)
	assert_eq(wars.size(), 1, "active_sect_wars detects live SectPolitics war")

	# Season 1: one scenario fires (busy_pids prevents double-booking the same bang_tam actors in one season).
	var w1: Array = CastLifeEngine.tick_season(db, gd, rng(201), 1210, 1, [], null, null, str(fx.p_player), doc)
	assert_eq(w1.size(), 1, "war scenario fires once war begins")
	# Season 2: the second war scenario fires cleanly.
	var w2: Array = CastLifeEngine.tick_season(db, gd, rng(201), 1210, 2, [], null, null, str(fx.p_player), doc)
	assert_eq(w2.size(), 1, "both war_side=same and war_side=enemy scenarios fire across seasons")

	assert_true(_EventStore.has_flag(db, "world", "cl_war_allies_fired", 1210 * 4 + 2))
	assert_true(_EventStore.has_flag(db, "world", "cl_war_clash_fired", 1210 * 4 + 2))

	# Verify market shock & Formula H conservation.
	var mk: Dictionary = db.get_record(WorldEconomy.TABLE, WorldEconomy.market_id(str(fx.s_bt)))
	assert_eq(Array(mk.get("event_shocks", [])).size(), 1, "war scenario market_shock recorded")
	assert_float(absf(float(ledger.season_check().gap))).is_equal_approx(0.0, 1e-9)
	assert_float(ledger.money_in_world()).is_equal_approx(m_before, 1e-9)


# --- 3. Organic Relationship Milestone (friend >= 60 -> ket_nghia) --------------------------------

func test_organic_relationship_milestone_friend_to_ket_nghia() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_world_fixture()
	var db: WorldDB = fx.db as WorldDB
	var abs_s: int = 1212 * 4 + 0

	var doc: Dictionary = {
		"featured_cast": ["bach_ngung_lo", "to_van_thanh"],
		"scenarios": [
			{
				"id": "cl_mile_sworn_siblings",
				"category": "milestone",
				"year_min": 1205,
				"year_max": 1350,
				"cooldown_seasons": 0,
				"max_fires": 5,
				"actors": [
					{"role": "a", "realm_min": 0, "realm_max": 6},
					{"role": "b", "realm_min": 0, "realm_max": 6, "tie_to_first": "min_friend:60,not_pinned:ket_nghia"},
				],
				"outcomes": [
					{
						"id": "sworn",
						"weight": 100,
						"ties_add": [{"a_idx": 0, "b_idx": 1, "kind": "ket_nghia"}],
						"set_world_flags": ["cl_mile_sworn_bnl_tvt"],
						"headline_vi": "{a} và {b} kết nghĩa kim lan tại {place}.",
						"headline_en": "{a} and {b} swore an oath of siblinghood at {place}.",
					},
				],
			},
		],
	}

	# Below threshold (friend = 40): must NOT fire.
	Ties.write_soft(gd, db, str(fx.p_a), str(fx.p_b), "friend", 40, abs_s)
	var low_ids: Array = CastLifeEngine.tick_season(db, gd, rng(301), 1212, 0, [], null, null, str(fx.p_player), doc)
	assert_eq(low_ids.size(), 0, "friend < 60 does not trigger ket_nghia milestone")
	assert_false(Ties.has_pin(db, str(fx.p_a), str(fx.p_b), "ket_nghia"))

	# Push friend to 65 (>= 60): fires and pins ket_nghia!
	Ties.write_soft(gd, db, str(fx.p_a), str(fx.p_b), "friend", 25, abs_s + 1)
	var ok_ids: Array = CastLifeEngine.tick_season(db, gd, rng(301), 1212, 1, [], null, null, str(fx.p_player), doc)
	assert_eq(ok_ids.size(), 1, "friend >= 60 triggers ket_nghia milestone")
	assert_true(Ties.has_pin(db, str(fx.p_a), str(fx.p_b), "ket_nghia"), "ket_nghia pin written to Ties")

	# Next season: not_pinned:ket_nghia blocks re-triggering for the same pair.
	var dup_ids: Array = CastLifeEngine.tick_season(db, gd, rng(301), 1212, 2, [], null, null, str(fx.p_player), doc)
	assert_eq(dup_ids.size(), 0, "not_pinned:ket_nghia prevents duplicate swearing for the same pair")


# --- 4. 3-Stage Authored NPC Courtship Arc (Spark -> Trial -> Vow dao_lu) -------------------------

func _sample_courtship_arc() -> Dictionary:
	return {
		"id": "court_01_bnl_tvt",
		"actor_a": "bach_ngung_lo",
		"actor_b": "to_van_thanh",
		"protected_romance_flags": ["custom_player_promise_bnl"],
		"stages": [
			{
				"stage": 1,
				"min_year": 1214,
				"min_seasons_since_prev": 0,
				"min_friend": 35,
				"requires_flags": [],
				"forbidden_flags": [],
				"branches": [
					{
						"branch_id": "spark_default",
						"requires_sect_war": false,
						"tie_delta": {"kind": "friend", "delta": 20},
						"set_world_flags": ["cl_court_01_spark"],
						"headline_vi": "{a} và {b} nảy sinh tình ý dưới hiên tuyết {place}.",
						"headline_en": "A quiet spark kindles between {a} and {b} at {place}.",
					},
				],
			},
			{
				"stage": 2,
				"min_year": 1215,
				"min_seasons_since_prev": 4,
				"min_friend": 50,
				"branches": [
					{
						"branch_id": "trial_peace",
						"requires_sect_war": "peace",
						"tie_delta": {"kind": "friend", "delta": 20},
						"set_world_flags": ["cl_court_01_trial"],
						"headline_vi": "{a} cùng {b} vượt qua thử thách tâm cảnh.",
						"headline_en": "{a} and {b} weathered a trial of heart together.",
					},
				],
			},
			{
				"stage": 3,
				"min_year": 1216,
				"min_seasons_since_prev": 4,
				"min_friend": 65,
				"branches": [
					{
						"branch_id": "vow_dao_lu",
						"requires_sect_war": "peace",
						"grant_dao_lu": true,
						"outcome": "dao_lu",
						"set_world_flags": ["cl_court_01_vow"],
						"headline_vi": "{a} và {b} kết thành đạo lữ trước chứng kiến của {sect_a}.",
						"headline_en": "{a} and {b} vowed as Dao Companions before {sect_a}.",
					},
				],
			},
		],
	}


func test_three_stage_authored_courtship_arc_spark_trial_vow_dao_lu() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_world_fixture()
	var db: WorldDB = fx.db as WorldDB

	# Seed a second and third eligible arc to verify the 2 courtship advances/season default continent cap (AC-NA-07).
	db.add("people", {
		"name": "Hàn Truy Phong",
		"cast_key": "han_truy_phong",
		"alive": true,
		"gender": "male",
		"age": 25.0,
		"realm_index": 1,
		"stage": 1,
		"sect_id": str(fx.s_bt),
		"sect_rank": "noi_mon",
		"location_id": str(fx.pl_bt),
		"home_id": str(fx.pl_bt),
		"attitude": 0,
	})
	db.add("people", {
		"name": "Chương Vũ Cầm",
		"cast_key": "chuong_vu_cam",
		"alive": true,
		"gender": "female",
		"age": 24.0,
		"realm_index": 1,
		"stage": 1,
		"sect_id": str(fx.s_tx),
		"sect_rank": "noi_mon",
		"location_id": str(fx.pl_tx),
		"home_id": str(fx.pl_tx),
		"attitude": 0,
	})
	var arc2: Dictionary = {
		"id": "court_02_tca_lth",
		"actor_a": "tham_chieu_anh",
		"actor_b": "luc_thuong_hai",
		"stages": [{
			"stage": 1,
			"min_year": 1214,
			"min_friend": 0,
			"branches": [{
				"branch_id": "spark_2",
				"set_world_flags": ["cl_court_02_spark"],
				"headline_vi": "{a} gặp gỡ {b}.",
				"headline_en": "{a} met {b}.",
			}],
		}],
	}
	var arc3: Dictionary = {
		"id": "court_03_htp_cvc",
		"actor_a": "han_truy_phong",
		"actor_b": "chuong_vu_cam",
		"stages": [{
			"stage": 1,
			"min_year": 1214,
			"min_friend": 0,
			"branches": [{
				"branch_id": "spark_3",
				"set_world_flags": ["cl_court_03_spark_cap"],
				"headline_vi": "{a} cùng {b} tương phùng.",
				"headline_en": "{a} and {b} crossed paths.",
			}],
		}],
	}
	var doc: Dictionary = {"courtship_arcs": [_sample_courtship_arc(), arc2, arc3]}

	# Seed initial friend = 40 at 1214 s0.
	Ties.write_soft(gd, db, str(fx.p_a), str(fx.p_b), "friend", 40, 1214 * 4 + 0)

	# Stage 1 fires in 1214 s0 for arc1 & arc2 (default continent cap = 2 holds arc3 back until next season!).
	var s1_ids: Array = CastLifeEngine.tick_season(db, gd, rng(401), 1214, 0, [], null, null, str(fx.p_player), doc)
	assert_eq(s1_ids.size(), 2, "at most 2 courtship stage advances per season")
	assert_true(_EventStore.has_flag(db, "world", "cl_court_01_spark", 1214 * 4 + 0))
	assert_true(_EventStore.has_flag(db, "world", "cl_court_02_spark", 1214 * 4 + 0))
	assert_false(_EventStore.has_flag(db, "world", "cl_court_03_spark_cap", 1214 * 4 + 0), "third arc waits for next season due to 2/season cap")
	assert_eq(int(CastLifeEngine.state(db).courtships["court_01_bnl_tvt"].stage), 1)

	# Too early for arc1 Stage 2 (1214 s2 -> only 2 seasons elapsed, min_year=1215), so arc3 takes this season's slot.
	var s1b_ids: Array = CastLifeEngine.tick_season(db, gd, rng(401), 1214, 2, [], null, null, str(fx.p_player), doc)
	assert_eq(s1b_ids.size(), 1)
	assert_true(_EventStore.has_flag(db, "world", "cl_court_03_spark_cap", 1214 * 4 + 2))
	assert_eq(int(CastLifeEngine.state(db).courtships["court_01_bnl_tvt"].stage), 1, "min_seasons_since_prev & min_year prevent premature Stage 2")

	# Stage 2 fires in 1215 s0 (4 seasons since Stage 1, friend >= 50).
	var s2_ids: Array = CastLifeEngine.tick_season(db, gd, rng(401), 1215, 0, [], null, null, str(fx.p_player), doc)
	assert_eq(s2_ids.size(), 1)
	assert_true(_EventStore.has_flag(db, "world", "cl_court_01_trial", 1215 * 4 + 0))
	assert_eq(int(CastLifeEngine.state(db).courtships["court_01_bnl_tvt"].stage), 2)

	# Stage 3 fires in 1216 s0 (4 seasons since Stage 2, friend >= 65) -> grants dao_lu pin!
	var s3_ids: Array = CastLifeEngine.tick_season(db, gd, rng(401), 1216, 0, [], null, null, str(fx.p_player), doc)
	assert_eq(s3_ids.size(), 1)
	assert_true(_EventStore.has_flag(db, "world", "cl_court_01_vow", 1216 * 4 + 0))
	assert_true(Ties.has_pin(db, str(fx.p_a), str(fx.p_b), "dao_lu"), "Stage 3 grants dao_lu pin")
	assert_eq(str(CastLifeEngine.state(db).courtships["court_01_bnl_tvt"].outcome), "dao_lu")

	# Closed arc never advances again.
	var s4_ids: Array = CastLifeEngine.tick_season(db, gd, rng(401), 1217, 0, [], null, null, str(fx.p_player), doc)
	assert_eq(s4_ids.size(), 0)


# --- 5. Hard Player-Agency Guardrail --------------------------------------------------------------

func test_hard_player_agency_guardrail_blocks_all_courtship_stages() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_world_fixture()
	var db: WorldDB = fx.db as WorldDB
	var pid_pl: String = str(fx.p_player)
	var pid_a: String = str(fx.p_a)
	var pid_b: String = str(fx.p_b)
	var doc: Dictionary = {"courtship_arcs": [_sample_courtship_arc()]}
	var abs_s: int = 1214 * 4

	Ties.write_soft(gd, db, pid_a, pid_b, "friend", 50, abs_s)

	# Case A: attitude >= 35 blocks Stage 1.
	var pa: Dictionary = db.get_record("people", pid_a)
	pa["attitude"] = 35
	db.put("people", pa)
	assert_true(CastLifeEngine.is_player_courting(db, gd, pid_a, pid_pl, ["custom_player_promise_bnl"], abs_s))
	assert_eq(CastLifeEngine.tick_season(db, gd, rng(501), 1214, 0, [], null, null, pid_pl, doc).size(), 0, "attitude >= 35 blocks Stage 1")

	# Lower attitude below 35 -> Stage 1 is now unblocked and advances.
	pa["attitude"] = 20
	db.put("people", pa)
	assert_false(CastLifeEngine.is_player_courting(db, gd, pid_a, pid_pl, ["custom_player_promise_bnl"], abs_s))
	assert_eq(CastLifeEngine.tick_season(db, gd, rng(501), 1214, 0, [], null, null, pid_pl, doc).size(), 1, "attitude < 35 allows Stage 1")

	# Case B: protected_romance_flags (player scope) blocks Stage 2!
	_EventStore.set_flag(db, pid_pl, "custom_player_promise_bnl", -1, true)
	assert_true(CastLifeEngine.is_player_courting(db, gd, pid_a, pid_pl, ["custom_player_promise_bnl"], 1215 * 4))
	assert_eq(CastLifeEngine.tick_season(db, gd, rng(501), 1215, 0, [], null, null, pid_pl, doc).size(), 0, "protected romance flag blocks Stage 2")
	_EventStore.clear_flag(db, pid_pl, "custom_player_promise_bnl")

	# Case C: auto-derived flag (`ov_her_<ck>_bonded` on world scope) blocks Stage 2!
	_EventStore.set_flag(db, "world", "ov_her_bach_ngung_lo_bonded", -1, true)
	assert_true(CastLifeEngine.is_player_courting(db, gd, pid_a, pid_pl, [], 1215 * 4))
	assert_eq(CastLifeEngine.tick_season(db, gd, rng(501), 1215, 0, [], null, null, pid_pl, doc).size(), 0, "auto-derived ov_her_<ck>_bonded blocks Stage 2")
	_EventStore.clear_flag(db, "world", "ov_her_bach_ngung_lo_bonded")

	# Advance Stage 2 cleanly.
	assert_eq(CastLifeEngine.tick_season(db, gd, rng(501), 1215, 0, [], null, null, pid_pl, doc).size(), 1)

	# Case D: player dao_lu pin blocks Stage 3!
	Ties.add_pinned(gd, db, pid_pl, pid_a, "dao_lu", 1216 * 4, true)
	assert_true(CastLifeEngine.is_player_courting(db, gd, pid_a, pid_pl, [], 1216 * 4))
	assert_eq(CastLifeEngine.tick_season(db, gd, rng(501), 1216, 0, [], null, null, pid_pl, doc).size(), 0, "player dao_lu blocks Stage 3")
	assert_false(Ties.has_pin(db, pid_a, pid_b, "dao_lu"), "NPC dao_lu must NEVER override player bond")


# --- 6. World-State War Branching inside Courtship ------------------------------------------------

func test_courtship_war_state_branching_parted_on_sect_war() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_world_fixture()
	var db: WorldDB = fx.db as WorldDB
	var pid_a: String = str(fx.p_a) # bang_tam
	var pid_c: String = str(fx.p_c) # thien_xu

	var war_arc: Dictionary = {
		"id": "court_cross_sect",
		"actor_a": "bach_ngung_lo",
		"actor_b": "tham_chieu_anh",
		"stages": [
			{
				"stage": 1,
				"min_year": 1214,
				"min_friend": 30,
				"branches": [
					{
						"branch_id": "peace_spark",
						"requires_sect_war": "peace",
						"tie_delta": {"kind": "friend", "delta": 20},
						"set_world_flags": ["cl_cross_spark"],
						"headline_vi": "{a} và {b} kết giao vượt qua ranh giới tông môn.",
						"headline_en": "{a} and {b} bonded across sect lines.",
					},
				],
			},
			{
				"stage": 2,
				"min_year": 1215,
				"min_seasons_since_prev": 4,
				"branches": [
					{
						"branch_id": "war_parting",
						"requires_sect_war": true,
						"outcome": "parted",
						"tie_delta": {"kind": "rival", "delta": 25},
						"set_world_flags": ["cl_cross_war_parted"],
						"headline_vi": "Chiến hỏa giữa {sect_a} và {sect_b} chia cắt {a} cùng {b}.",
						"headline_en": "War between {sect_a} and {sect_b} tore {a} and {b} apart.",
					},
					{
						"branch_id": "peace_continue",
						"requires_sect_war": "peace",
						"tie_delta": {"kind": "friend", "delta": 15},
						"set_world_flags": ["cl_cross_peace_s2"],
						"headline_vi": "{a} cùng {b} tiếp tục đồng hành.",
						"headline_en": "{a} and {b} continued side by side.",
					},
				],
			},
		],
	}
	var doc: Dictionary = {"courtship_arcs": [war_arc]}

	# Stage 1 in peace.
	Ties.write_soft(gd, db, pid_a, pid_c, "friend", 35, 1214 * 4)
	var s1: Array = CastLifeEngine.tick_season(db, gd, rng(601), 1214, 0, [], null, null, str(fx.p_player), doc)
	assert_eq(s1.size(), 1)
	assert_true(_EventStore.has_flag(db, "world", "cl_cross_spark", 1214 * 4))

	# Sects go to war before Stage 2!
	_declare_war(db, str(fx.s_bt), str(fx.s_tx))

	var s2: Array = CastLifeEngine.tick_season(db, gd, rng(601), 1215, 0, [], null, null, str(fx.p_player), doc)
	assert_eq(s2.size(), 1)
	assert_true(_EventStore.has_flag(db, "world", "cl_cross_war_parted", 1215 * 4), "war branch selected when sects are at war")
	assert_false(_EventStore.has_flag(db, "world", "cl_cross_peace_s2", 1215 * 4))
	assert_eq(str(CastLifeEngine.state(db).courtships["court_cross_sect"].outcome), "parted")
	var tie_rec: Dictionary = db.tie_between(pid_a, pid_c)
	assert_eq(str(Dictionary(tie_rec.get("soft", {})).get("kind", "")), "rival", "parting branch replaces friend with rival via deed")


# --- 7. Timed & Pool-Refill Cast Arrivals + MoneyLedger Formula H ---------------------------------

func test_timed_and_pool_refill_cast_arrivals_canonical_spawn_and_formula_h() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_world_fixture()
	var db: WorldDB = fx.db as WorldDB
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	var ledger := MoneyLedger.new(db)
	ledger.open_season()
	var m_before: float = ledger.money_in_world()

	var way_ids: PackedStringArray = DaoWay.way_ids(gd)
	var live_way: String = "bang" if way_ids.has("bang") else (way_ids[0] if not way_ids.is_empty() else "")

	var doc: Dictionary = {
		"featured_cast": ["bach_ngung_lo", "to_van_thanh"], # only 1 unattached female featured cast!
		"timed_arrivals": [
			{
				"cast_key": "han_tuyet_nghi",
				"name": "Hàn Tuyết Nghi",
				"name_en": "Han Xueyi",
				"gender": "female",
				"romanceable": true,
				"born_offset_years": -18,
				"realm": "truc_co",
				"stage": 1,
				"sect": "bang_tam",
				"rank": "noi_mon",
				"home": 42,
				"thien_phu": {"tu_chat": 84, "ngo_tinh": 80, "co_duyen": 76, "khi_van": 78, "dao_tam": 82},
				"personality": ["calm", "diligent"],
				"canonical_dao": live_way,
				"dao_facet": "tuyet_kiem",
				"bio_vi": "Đệ tử nội môn Băng Tâm Các mới hạ sơn.",
				"bio_en": "An inner-gate prodigy of Frost Heart Pavilion newly descended.",
				"trigger": {
					"year_min": 1216,
					"year_max": 1350,
					"season": -1,
					"requires_flags": ["arc_glacier_tide_1213"],
					"forbidden_flags": [],
					"or_pool_refill_below": 0,
				},
				"ties_add": [{"other": "bach_ngung_lo", "kind": "friend", "delta": 35}],
				"set_world_flags": ["cl_arrived_han_tuyet_nghi"],
				"headline_vi": "{a} xuất sơn nhập thế tại {place}.",
				"headline_en": "{a} descended from {place} into the martial world.",
				"text_vi": "{a} của {sect_a} chính thức rời sơn môn hành tẩu giang hồ.",
				"text_en": "{a} of {sect_a} stepped out into the cultivation world.",
			},
			{
				"cast_key": "diep_thanh_lan",
				"name": "Diệp Thanh Lan",
				"name_en": "Ye Qinglan",
				"gender": "female",
				"romanceable": true,
				"born_offset_years": -19,
				"realm": "luyen_khi",
				"stage": 2,
				"sect": "thien_xu",
				"rank": "ngoai_mon",
				"home": 101,
				"thien_phu": {"tu_chat": 78, "ngo_tinh": 76, "co_duyen": 74, "khi_van": 75, "dao_tam": 79},
				"personality": ["calm"],
				"trigger": {
					"year_min": 1220,
					"year_max": 1350,
					"season": -1,
					"requires_flags": ["never_set_flag"],
					"forbidden_flags": [],
					"or_pool_refill_below": 4,
				},
				"set_world_flags": ["cl_arrived_diep_thanh_lan"],
				"headline_vi": "{a} gia nhập {sect_a}.",
				"headline_en": "{a} joined {sect_a}.",
			},
		],
	}

	var test_rng := rng(701)
	var rng_state_before: int = test_rng.state

	# Year 1214:
	# - han_tuyet_nghi: year < 1216 and flag missing -> does NOT spawn.
	# - diep_thanh_lan: pool_refill threshold = 4, currently 1 unattached female, year 1214 >= max(1208, 1220-6)=1214 -> SPAWNS early via pool_refill!
	var a1: Array = CastLifeEngine.tick_season(db, gd, test_rng, 1214, 0, [], builds, null, str(fx.p_player), doc)
	assert_eq(a1.size(), 1, "pool_refill triggers early arrival when unattached female pool < threshold")
	assert_true(_EventStore.has_flag(db, "world", "cl_arrived_diep_thanh_lan", 1214 * 4))
	assert_false(_EventStore.has_flag(db, "world", "cl_arrived_han_tuyet_nghi", 1214 * 4))

	# Now set required flag and advance to year 1216 -> han_tuyet_nghi spawns via normal trigger!
	_EventStore.set_flag(db, "world", "arc_glacier_tide_1213", -1, true)
	var a2: Array = CastLifeEngine.tick_season(db, gd, test_rng, 1216, 1, [], builds, null, str(fx.p_player), doc)
	assert_eq(a2.size(), 1, "normal year + flag trigger spawns han_tuyet_nghi")
	assert_eq(test_rng.state, rng_state_before, "0 session.rng draws during canonical cast arrival spawn")

	var st: Dictionary = CastLifeEngine.state(db)
	assert_true(st.arrivals.has("han_tuyet_nghi"))
	assert_true(Array(st.arrived_featured).has("han_tuyet_nghi"))
	assert_true(Array(st.arrived_featured).has("diep_thanh_lan"))

	var pid_new: String = str(st.arrivals["han_tuyet_nghi"].person_id)
	var rec: Dictionary = db.get_record("people", pid_new)
	assert_false(rec.is_empty())
	assert_eq(str(rec.get("cast_key", "")), "han_tuyet_nghi")
	assert_eq(str(rec.get("name", "")), "Hàn Tuyết Nghi")
	assert_eq(str(rec.get("gender", "")), "female")
	assert_true(bool(rec.get("alive", false)))
	assert_true(bool(rec.get("authored_arrival", false)))
	assert_eq(int(rec.get("realm_index", -1)), gd.realm_index("truc_co"))
	assert_eq(int(rec.get("stage", -1)), 1)
	assert_eq(str(rec.get("sect_id", "")), str(fx.s_bt))
	assert_eq(str(rec.get("home_id", "")), str(fx.pl_bt))
	assert_eq(str(rec.get("location_id", "")), str(fx.pl_bt))
	assert_float(float(rec.get("age", 0.0))).is_equal_approx(18.0, 1e-6)
	assert_float(float(rec.get("linh_thach", -1.0))).is_equal_approx(0.0, 1e-9)
	assert_float(float(rec.get("money", -1.0))).is_equal_approx(0.0, 1e-9)
	assert_true(float(rec.get("power", 0.0)) > 0.0, "BuildGenerator computed real combat power > 0")
	assert_false(Dictionary(rec.get("techniques", {})).is_empty(), "BuildGenerator generated real techniques")
	if live_way != "":
		assert_true(Array(rec.get("ways_unlocked", [])).has(live_way), "canonical Dao unlocked")
	assert_true(Array(db.get_record("sects", str(fx.s_bt)).get("members", [])).has(pid_new), "sect members updated")

	# Arrival ties_add created real friend tie with bach_ngung_lo.
	var t_rec: Dictionary = db.tie_between(pid_new, str(fx.p_a))
	assert_false(t_rec.is_empty(), "arrival ties_add created tie")
	assert_eq(str(Dictionary(t_rec.get("soft", {})).get("kind", "")), "friend")

	# Strict MoneyLedger Formula H conservation: ZERO money creation!
	assert_float(absf(float(ledger.season_check().gap))).is_equal_approx(0.0, 1e-9)
	assert_float(ledger.money_in_world()).is_equal_approx(m_before, 1e-9)

	# Idempotency: ticking again never duplicates arrivals.
	var a3: Array = CastLifeEngine.tick_season(db, gd, test_rng, 1216, 2, [], builds, null, str(fx.p_player), doc)
	assert_eq(a3.size(), 0, "already-arrived cast never spawns twice")


# --- 8. Save/Load Persistence & Determinism Across Reloads ----------------------------------------

func test_save_load_persistence_and_determinism_across_reloads() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_world_fixture()
	var db: WorldDB = fx.db as WorldDB

	var doc: Dictionary = {
		"featured_cast": ["bach_ngung_lo", "to_van_thanh", "tham_chieu_anh", "luc_thuong_hai"],
		"timed_arrivals": [
			{
				"cast_key": "ly_tu_yen",
				"name": "Lý Tử Yên",
				"gender": "female",
				"born_offset_years": -20,
				"realm": "luyen_khi",
				"stage": 1,
				"sect": "bang_tam",
				"rank": "ngoai_mon",
				"home": 42,
				"trigger": {"year_min": 1214, "year_max": 1350, "season": -1},
				"headline_vi": "{a} xuất hiện tại {place}.",
				"headline_en": "{a} appeared at {place}.",
			},
		],
		"courtship_arcs": [_sample_courtship_arc()],
		"scenarios": [
			{
				"id": "cl_save_load_exp",
				"category": "expedition",
				"year_min": 1214,
				"year_max": 1350,
				"cooldown_seasons": 4,
				"max_fires": 3,
				"actors": [
					{"role": "a", "realm_min": 1, "realm_max": 4},
					{"role": "b", "realm_min": 1, "realm_max": 4},
				],
				"outcomes": [
					{
						"id": "triumph",
						"weight": 60,
						"ties_add": [{"a_idx": 0, "b_idx": 1, "kind": "friend", "delta": 15}],
						"headline_vi": "{a} và {b} thắng lợi.",
						"headline_en": "{a} and {b} prevailed.",
					},
					{
						"id": "narrow_escape",
						"weight": 40,
						"ties_add": [{"a_idx": 0, "b_idx": 1, "kind": "friend", "delta": 10}],
						"headline_vi": "{a} và {b} thoát hiểm.",
						"headline_en": "{a} and {b} escaped.",
					},
				],
			},
		],
	}

	Ties.write_soft(gd, db, str(fx.p_a), str(fx.p_b), "friend", 40, 1214 * 4)
	var first_ids: Array = CastLifeEngine.tick_season(db, gd, rng(801), 1214, 0, [], null, null, str(fx.p_player), doc)
	assert_eq(first_ids.size(), 3, "arrival + courtship stage 1 + expedition scenario all fired")

	var snap: Dictionary = db.to_dict()
	var reloaded: WorldDB = WorldDB.from_dict(snap)
	assert_eq(CastLifeEngine.state(reloaded), CastLifeEngine.state(db), "w_cast_life persists identically across save/load")

	# Advance both original and reloaded DB to 1215 s0 -> must produce identical events & state!
	var next_orig: Array = CastLifeEngine.tick_season(db, gd, rng(999), 1215, 0, [], null, null, str(fx.p_player), doc)
	var next_reld: Array = CastLifeEngine.tick_season(reloaded, gd, rng(123), 1215, 0, [], null, null, str(fx.p_player), doc)
	assert_eq(next_orig.size(), next_reld.size())
	assert_eq(next_orig.size(), 2, "courtship stage 2 + expedition fire #2 run on both")
	assert_eq(CastLifeEngine.state(reloaded), CastLifeEngine.state(db), "post-reload state stays bit-identical")
	for i in next_orig.size():
		var eo: Dictionary = db.get_record("events", str(next_orig[i]))
		var er: Dictionary = reloaded.get_record("events", str(next_reld[i]))
		assert_eq(str(eo.get("text", "")), str(er.get("text", "")), "logged narrative text matches identically across reload")


# --- 9. Graceful Fallback When cast_life_events Absent --------------------------------------------

func test_graceful_noop_when_cast_life_data_absent() -> void:
	var base_gd: GameData = game_data()
	var files_copy: Dictionary = base_gd.registry.files().duplicate()
	files_copy.erase("cast_life_events")
	var isolated_gd := GameData.new()
	isolated_gd.setup(DataRegistry.from_files(files_copy))
	assert_eq(isolated_gd.cast_life_events(), {}, "cast_life_events() gracefully returns {} when file absent")

	var db := WorldDB.new()
	var news: Array = []
	var ids: Array = CastLifeEngine.tick_season(db, isolated_gd, rng(901), 1210, 0, news)
	assert_true(ids.is_empty())
	assert_true(news.is_empty())
	assert_false(db.has_record("world", CastLifeEngine.WORLD_STATE_ID), "no-op does not write world state record")


# --- 10. court_03_glacier_cairn Real leave_sect (xuất am) & Year-1345 Guard -----------------------

func _find_authored_courtship_arc(gd: GameData, arc_id: String) -> Dictionary:
	for arc_v in Array(gd.cast_life_events().get("courtship_arcs", [])):
		if arc_v is Dictionary and str((arc_v as Dictionary).get("id", "")) == arc_id:
			return (arc_v as Dictionary).duplicate(true)
	return {}


func _find_authored_scripted_event(gd: GameData, ev_id: String) -> Dictionary:
	for ev_v in Array(gd.world_scripted_events().get("events", [])):
		if ev_v is Dictionary and str((ev_v as Dictionary).get("id", "")) == ev_id:
			return (ev_v as Dictionary).duplicate(true)
	return {}


func _make_court_03_fixture() -> Dictionary:
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "seed": "court_03_seed_77"})
	var r_north: String = db.add("regions", {"name": "Bắc Băng Nguyên", "continent_id": 1, "places": []})

	var pl_lh: String = db.add("places", {
		"name": "Lê Hoa Am",
		"continent_id": 184,
		"region_id": r_north,
		"kind": "sect_hq",
		"density": 1.6,
		"hidden": false,
	})
	var pl_tk: String = db.add("places", {
		"name": "Tầm Kiếm Đường",
		"continent_id": 185,
		"region_id": r_north,
		"kind": "sect_hq",
		"density": 1.6,
		"hidden": false,
	})

	var s_lh: String = db.add("sects", {
		"name": "Lê Hoa Am",
		"key": "le_hoa",
		"kind": "middle",
		"status": "active",
		"specialty": "kiem_tu",
		"hq_place_id": pl_lh,
		"treasury": 5000.0,
		"attitude": {},
		"relation": {},
		"wars": [],
		"members": [],
		"leader_id": "",
	})
	var s_tk: String = db.add("sects", {
		"name": "Tầm Kiếm Đường",
		"key": "tam_kiem",
		"kind": "middle",
		"status": "active",
		"specialty": "kiem_tu",
		"hq_place_id": pl_tk,
		"treasury": 5000.0,
		"attitude": {},
		"relation": {},
		"wars": [],
		"members": [],
		"leader_id": "",
	})

	var p_tlt: String = db.add("people", {
		"name": "Thái Lê Tuyết",
		"cast_key": "thai_le_tuyet",
		"alive": true,
		"gender": "female",
		"age": 120.0,
		"realm_index": 2,
		"stage": 2,
		"sect_id": s_lh,
		"sect_rank": "tong_chu",
		"marital_status": "vowed",
		"location_id": pl_lh,
		"home_id": pl_lh,
		"attitude": 0,
		"linh_thach": 400.0,
	})
	var p_vtl: String = db.add("people", {
		"name": "Văn Thanh Lê",
		"cast_key": "van_thanh_le",
		"alive": true,
		"gender": "female",
		"age": 34.0,
		"realm_index": 2,
		"stage": 0,
		"sect_id": s_lh,
		"sect_rank": "chan_truyen",
		"marital_status": "vowed",
		"location_id": pl_lh,
		"home_id": pl_lh,
		"attitude": 0,
		"linh_thach": 250.0,
	})
	var p_mtp: String = db.add("people", {
		"name": "Mạc Tam Phong",
		"cast_key": "mac_tam_phong",
		"alive": true,
		"gender": "male",
		"age": 38.0,
		"realm_index": 2,
		"stage": 1,
		"sect_id": s_tk,
		"sect_rank": "chan_truyen",
		"marital_status": "single",
		"location_id": pl_tk,
		"home_id": pl_tk,
		"attitude": 0,
		"linh_thach": 250.0,
	})
	var p_player: String = db.add("people", {
		"name": "Lâm Uyên",
		"alive": true,
		"is_player": true,
		"gender": "male",
		"age": 22.0,
		"realm_index": 1,
		"stage": 0,
		"location_id": pl_lh,
		"met_list": [],
	})

	var rec_lh: Dictionary = db.get_record("sects", s_lh)
	rec_lh["members"] = [p_tlt, p_vtl]
	rec_lh["leader_id"] = p_tlt
	db.put("sects", rec_lh)
	var rec_tk: Dictionary = db.get_record("sects", s_tk)
	rec_tk["members"] = [p_mtp]
	db.put("sects", rec_tk)

	_EventStore.set_flag(db, "world", "ov_cr_1214_pass_pact_signed", -1, true)
	return {
		"db": db,
		"pl_lh": pl_lh,
		"pl_tk": pl_tk,
		"s_lh": s_lh,
		"s_tk": s_tk,
		"p_tlt": p_tlt,
		"p_vtl": p_vtl,
		"p_mtp": p_mtp,
		"p_player": p_player,
	}


func test_court_03_stage2_all_three_branches_apply_real_leave_sect_and_clear_vow() -> void:
	var gd: GameData = game_data()
	var arc: Dictionary = _find_authored_courtship_arc(gd, "court_03_glacier_cairn")
	assert_false(arc.is_empty(), "authored court_03_glacier_cairn must exist in cast_life_events.json")
	var doc: Dictionary = {"courtship_arcs": [arc]}

	for branch_mode in ["war_crossed", "player_blessed", "peaceful_trial"]:
		var fx: Dictionary = _make_court_03_fixture()
		var db: WorldDB = fx.db as WorldDB
		var s_lh: String = str(fx.s_lh)
		var s_tk: String = str(fx.s_tk)
		var p_vtl: String = str(fx.p_vtl)
		var p_tlt: String = str(fx.p_tlt)
		var p_pl: String = str(fx.p_player)

		# Stage 1 (1218 s0): spark fires while Văn Thanh Lê is still vowed in Lê Hoa Am.
		var s1_ids: Array = CastLifeEngine.tick_season(db, gd, rng(1001), 1218, 0, [], null, null, p_pl, doc)
		assert_eq(s1_ids.size(), 1, "%s: Stage 1 fires" % branch_mode)
		assert_true(_EventStore.has_flag(db, "world", "cl_court_03_spark", 1218 * 4))
		var st1: Dictionary = Dictionary(CastLifeEngine.state(db).courtships.get("court_03_glacier_cairn", {}))
		assert_eq(str(st1.get("origin_sect_a", "")), s_lh, "%s: origin_sect_a snapshotted at Stage 1" % branch_mode)
		assert_eq(str(st1.get("origin_sect_b", "")), s_tk, "%s: origin_sect_b snapshotted at Stage 1" % branch_mode)

		if branch_mode == "war_crossed":
			_declare_war(db, s_lh, s_tk)
		elif branch_mode == "player_blessed":
			_EventStore.set_flag(db, "world", "cl_player_blessed_court_03", -1, true)

		# Stage 2 (1221 s0 = 12 seasons later): xuất am departure mutates WorldDB!
		var s2_ids: Array = CastLifeEngine.tick_season(db, gd, rng(1002), 1221, 0, [], null, null, p_pl, doc)
		assert_eq(s2_ids.size(), 1, "%s: Stage 2 fires" % branch_mode)
		var ev2: Dictionary = db.get_record("events", str(s2_ids[0]))
		var d2: Dictionary = ev2.get("data", {}) as Dictionary
		assert_eq(str(d2.get("branch_id", "")), branch_mode, "selected expected Stage 2 branch")
		assert_true(str(d2.get("headline_en", "")).contains("Lê Hoa Điện"), "%s: EN headline uses Hán-Việt Lê Hoa Điện" % branch_mode)
		assert_false(str(d2.get("headline_en", "")).contains("Pear-Blossom Hall"), "%s: Pear-Blossom Hall removed" % branch_mode)

		var vtl: Dictionary = db.get_record("people", p_vtl)
		assert_eq(str(vtl.get("sect_id", "")), "", "%s: sect_id cleared on xuất am" % branch_mode)
		assert_eq(str(vtl.get("sect_rank", "")), "", "%s: sect_rank cleared on xuất am" % branch_mode)
		assert_eq(str(vtl.get("former_sect_id", "")), s_lh, "%s: former_sect_id records le_hoa" % branch_mode)
		assert_eq(str(vtl.get("marital_status", "")), "single", "%s: vowed status cleared to single" % branch_mode)

		var lh_rec: Dictionary = db.get_record("sects", s_lh)
		var lh_members: Array = Array(lh_rec.get("members", []))
		assert_false(lh_members.has(p_vtl), "%s: removed from le_hoa members" % branch_mode)
		assert_true(lh_members.has(p_tlt), "%s: other le_hoa members remain intact" % branch_mode)

	# Verify leader_id clearing safeguard if an actor leaving a sect happens to be leader_id.
	var fx_lead: Dictionary = _make_court_03_fixture()
	var db_lead: WorldDB = fx_lead.db as WorldDB
	var s_lh_lead: String = str(fx_lead.s_lh)
	var p_vtl_lead: String = str(fx_lead.p_vtl)
	var rec_lh_lead: Dictionary = db_lead.get_record("sects", s_lh_lead)
	rec_lh_lead["leader_id"] = p_vtl_lead
	db_lead.put("sects", rec_lh_lead)
	CastLifeEngine.tick_season(db_lead, gd, rng(1003), 1218, 0, [], null, null, str(fx_lead.p_player), doc)
	CastLifeEngine.tick_season(db_lead, gd, rng(1004), 1221, 0, [], null, null, str(fx_lead.p_player), doc)
	assert_eq(str(db_lead.get_record("sects", s_lh_lead).get("leader_id", "")), "", "leader_id cleared if departing actor was leader")


func test_court_03_interrupted_after_stage2_preserves_origin_sects_and_lay_status_across_reload() -> void:
	var gd: GameData = game_data()
	var arc: Dictionary = _find_authored_courtship_arc(gd, "court_03_glacier_cairn")
	var doc: Dictionary = {"courtship_arcs": [arc]}
	var fx: Dictionary = _make_court_03_fixture()
	var db: WorldDB = fx.db as WorldDB
	var s_lh: String = str(fx.s_lh)
	var s_tk: String = str(fx.s_tk)
	var p_vtl: String = str(fx.p_vtl)
	var p_pl: String = str(fx.p_player)

	assert_eq(CastLifeEngine.tick_season(db, gd, rng(1011), 1218, 0, [], null, null, p_pl, doc).size(), 1)
	assert_eq(CastLifeEngine.tick_season(db, gd, rng(1012), 1221, 0, [], null, null, p_pl, doc).size(), 1)

	# Player interrupts arc after Stage 2 by claiming Văn Thanh Lê.
	_EventStore.set_flag(db, "world", "cl_player_claimed_van_thanh_le", -1, true)

	# Save/load round-trip.
	var reloaded: WorldDB = WorldDB.from_dict(db.to_dict())
	var st_r: Dictionary = Dictionary(CastLifeEngine.state(reloaded).courtships.get("court_03_glacier_cairn", {}))
	assert_eq(int(st_r.get("stage", 0)), 2)
	assert_eq(str(st_r.get("outcome", "")), "")
	assert_eq(str(st_r.get("origin_sect_a", "")), s_lh, "origin_sect_a survives save/load")
	assert_eq(str(st_r.get("origin_sect_b", "")), s_tk, "origin_sect_b survives save/load")

	var vtl_r: Dictionary = reloaded.get_record("people", p_vtl)
	assert_eq(str(vtl_r.get("sect_id", "")), "", "lay sect_id survives save/load")
	assert_eq(str(vtl_r.get("sect_rank", "")), "", "lay sect_rank survives save/load")
	assert_eq(str(vtl_r.get("former_sect_id", "")), s_lh, "former_sect_id survives save/load")
	assert_eq(str(vtl_r.get("marital_status", "")), "single", "cleared vow survives save/load when interrupted")

	# Stage 3 must stay blocked by player claim and never re-impose vowed status.
	assert_eq(CastLifeEngine.tick_season(reloaded, gd, rng(1013), 1224, 0, [], null, null, p_pl, doc).size(), 0)
	assert_eq(str(reloaded.get_record("people", p_vtl).get("marital_status", "")), "single")


func test_court_03_stage3_war_parting_detects_origin_sect_war_after_departure() -> void:
	var gd: GameData = game_data()
	var arc: Dictionary = _find_authored_courtship_arc(gd, "court_03_glacier_cairn")
	var doc: Dictionary = {"courtship_arcs": [arc]}
	var fx: Dictionary = _make_court_03_fixture()
	var db: WorldDB = fx.db as WorldDB
	var s_lh: String = str(fx.s_lh)
	var s_tk: String = str(fx.s_tk)
	var p_vtl: String = str(fx.p_vtl)
	var p_mtp: String = str(fx.p_mtp)
	var p_pl: String = str(fx.p_player)

	assert_eq(CastLifeEngine.tick_season(db, gd, rng(1021), 1218, 0, [], null, null, p_pl, doc).size(), 1)
	assert_eq(CastLifeEngine.tick_season(db, gd, rng(1022), 1221, 0, [], null, null, p_pl, doc).size(), 1)
	assert_eq(str(db.get_record("people", p_vtl).get("sect_id", "")), "")

	# Reload after Stage 2 departure, then start a war between Lê Hoa Am and Tầm Kiếm Đường.
	var reloaded: WorldDB = WorldDB.from_dict(db.to_dict())
	_declare_war(reloaded, s_lh, s_tk)

	var s3_ids: Array = CastLifeEngine.tick_season(reloaded, gd, rng(1023), 1224, 0, [], null, null, p_pl, doc)
	assert_eq(s3_ids.size(), 1, "Stage 3 war_parting fires even after van_thanh_le left le_hoa")
	var d3: Dictionary = reloaded.get_record("events", str(s3_ids[0])).get("data", {}) as Dictionary
	assert_eq(str(d3.get("branch_id", "")), "war_parting", "origin_sect_a detects le_hoa vs tam_kiem war")
	assert_true(_EventStore.has_flag(reloaded, "world", "cl_court_03_parted", 1224 * 4))
	assert_false(Ties.has_pin(reloaded, p_vtl, p_mtp, "dao_lu"), "war_parting does not pin dao_lu")
	assert_eq(str(CastLifeEngine.state(reloaded).courtships["court_03_glacier_cairn"].outcome), "parted")

	var vtl_end: Dictionary = reloaded.get_record("people", p_vtl)
	assert_eq(str(vtl_end.get("marital_status", "")), "single", "war_parting leaves departed nun single (not vowed)")
	assert_eq(str(vtl_end.get("sect_id", "")), "")
	assert_eq(str(vtl_end.get("former_sect_id", "")), s_lh)


func test_court_03_stage3_blessed_vow_quiet_vow_and_failed_dao_lu_guard() -> void:
	var gd: GameData = game_data()
	var arc: Dictionary = _find_authored_courtship_arc(gd, "court_03_glacier_cairn")
	var doc: Dictionary = {"courtship_arcs": [arc]}

	# Case A: blessed_vow pins dao_lu, sets married, keeps sect_id == "", and applies +10 sect_relations_delta!
	var fx_b: Dictionary = _make_court_03_fixture()
	var db_b: WorldDB = fx_b.db as WorldDB
	_EventStore.set_flag(db_b, "world", "cl_player_blessed_court_03", -1, true)
	assert_eq(CastLifeEngine.tick_season(db_b, gd, rng(1031), 1218, 0, [], null, null, str(fx_b.p_player), doc).size(), 1)
	assert_eq(CastLifeEngine.tick_season(db_b, gd, rng(1032), 1221, 0, [], null, null, str(fx_b.p_player), doc).size(), 1)
	var rel_before: float = float(Dictionary(db_b.get_record("sects", str(fx_b.s_lh)).get("attitude", {})).get(str(fx_b.s_tk), 0.0))
	var b3_ids: Array = CastLifeEngine.tick_season(db_b, gd, rng(1033), 1224, 0, [], null, null, str(fx_b.p_player), doc)
	assert_eq(b3_ids.size(), 1, "blessed_vow fires at Stage 3")
	assert_eq(str(Dictionary(db_b.get_record("events", str(b3_ids[0])).get("data", {})).get("branch_id", "")), "blessed_vow")
	assert_true(Ties.has_pin(db_b, str(fx_b.p_vtl), str(fx_b.p_mtp), "dao_lu"), "blessed_vow pins dao_lu")
	assert_eq(str(db_b.get_record("people", str(fx_b.p_vtl)).get("marital_status", "")), "married")
	assert_eq(str(db_b.get_record("people", str(fx_b.p_mtp)).get("marital_status", "")), "married")
	assert_eq(str(db_b.get_record("people", str(fx_b.p_vtl)).get("sect_id", "")), "", "blessed_vow keeps van_thanh_le lay")
	assert_eq(str(db_b.get_record("people", str(fx_b.p_vtl)).get("former_sect_id", "")), str(fx_b.s_lh))
	var rel_lh_to_tk: float = float(Dictionary(db_b.get_record("sects", str(fx_b.s_lh)).get("attitude", {})).get(str(fx_b.s_tk), 0.0))
	var rel_tk_to_lh: float = float(Dictionary(db_b.get_record("sects", str(fx_b.s_tk)).get("attitude", {})).get(str(fx_b.s_lh), 0.0))
	assert_float(rel_lh_to_tk - rel_before).is_equal_approx(10.0, 1e-6)
	assert_float(rel_tk_to_lh - rel_before).is_equal_approx(10.0, 1e-6)

	# Case B: quiet_vow pins dao_lu, sets married, keeps sect_id == "".
	var fx_q: Dictionary = _make_court_03_fixture()
	var db_q: WorldDB = fx_q.db as WorldDB
	assert_eq(CastLifeEngine.tick_season(db_q, gd, rng(1034), 1218, 0, [], null, null, str(fx_q.p_player), doc).size(), 1)
	assert_eq(CastLifeEngine.tick_season(db_q, gd, rng(1035), 1221, 0, [], null, null, str(fx_q.p_player), doc).size(), 1)
	var q3_ids: Array = CastLifeEngine.tick_season(db_q, gd, rng(1036), 1224, 0, [], null, null, str(fx_q.p_player), doc)
	assert_eq(q3_ids.size(), 1, "quiet_vow fires at Stage 3")
	assert_eq(str(Dictionary(db_q.get_record("events", str(q3_ids[0])).get("data", {})).get("branch_id", "")), "quiet_vow")
	assert_true(Ties.has_pin(db_q, str(fx_q.p_vtl), str(fx_q.p_mtp), "dao_lu"), "quiet_vow pins dao_lu")
	assert_eq(str(db_q.get_record("people", str(fx_q.p_vtl)).get("marital_status", "")), "married")
	assert_eq(str(db_q.get_record("people", str(fx_q.p_mtp)).get("marital_status", "")), "married")
	assert_eq(str(db_q.get_record("people", str(fx_q.p_vtl)).get("sect_id", "")), "", "quiet_vow keeps van_thanh_le lay")
	assert_eq(str(CastLifeEngine.state(db_q).courtships["court_03_glacier_cairn"].outcome), "dao_lu")

	# Case C: if Ties.add_pinned(..., "dao_lu", ...) fails (e.g. su_do taboo), marital_status & outcome are NOT mutated!
	var fx_f: Dictionary = _make_court_03_fixture()
	var db_f: WorldDB = fx_f.db as WorldDB
	assert_eq(CastLifeEngine.tick_season(db_f, gd, rng(1037), 1218, 0, [], null, null, str(fx_f.p_player), doc).size(), 1)
	assert_eq(CastLifeEngine.tick_season(db_f, gd, rng(1038), 1221, 0, [], null, null, str(fx_f.p_player), doc).size(), 1)
	Ties.set_master(gd, db_f, str(fx_f.p_vtl), str(fx_f.p_mtp), 1222 * 4)
	var f3_ids: Array = CastLifeEngine.tick_season(db_f, gd, rng(1039), 1224, 0, [], null, null, str(fx_f.p_player), doc)
	assert_eq(f3_ids.size(), 0, "failed Ties.add_pinned aborts Stage 3 vow cleanly")
	assert_false(Ties.has_pin(db_f, str(fx_f.p_vtl), str(fx_f.p_mtp), "dao_lu"))
	assert_eq(str(db_f.get_record("people", str(fx_f.p_vtl)).get("marital_status", "")), "single", "marital_status stays single on failed dao_lu")
	assert_eq(str(db_f.get_record("people", str(fx_f.p_mtp)).get("marital_status", "")), "single")
	assert_false(_EventStore.has_flag(db_f, "world", "cl_court_03_vow", 1224 * 4))
	assert_eq(str(CastLifeEngine.state(db_f).courtships["court_03_glacier_cairn"].outcome), "", "outcome stays open on failed dao_lu")


func _make_1345_golden_tide_fixture(van_departed: bool) -> Dictionary:
	var fx: Dictionary = _make_court_03_fixture()
	var db: WorldDB = fx.db as WorldDB
	var pl_lh: String = str(fx.pl_lh)
	var s_mv: String = db.add("sects", {"name": "Mục Vân Trang", "key": "muc_van", "kind": "middle", "status": "active", "attitude": {}, "members": []})
	var s_cc: String = db.add("sects", {"name": "Cửu Cao Các", "key": "cuu_cao", "kind": "middle", "status": "active", "attitude": {}, "members": []})
	var s_st: String = db.add("sects", {"name": "Sương Tùng Cốc", "key": "suong_tung", "kind": "middle", "status": "active", "attitude": {}, "members": []})
	db.add("people", {"name": "Lục Truy Vân", "cast_key": "luc_truy_van", "alive": true, "gender": "male", "age": 60.0, "realm_index": 2, "stage": 1, "sect_id": s_mv, "sect_rank": "chan_truyen", "location_id": pl_lh, "home_id": pl_lh})
	db.add("people", {"name": "Sở Cửu Tiêu", "cast_key": "so_cuu_tieu", "alive": true, "gender": "male", "age": 58.0, "realm_index": 2, "stage": 1, "sect_id": s_cc, "sect_rank": "chan_truyen", "location_id": pl_lh, "home_id": pl_lh})
	db.add("people", {"name": "Lương Sương Tùng", "cast_key": "luong_suong_tung", "alive": true, "gender": "male", "age": 62.0, "realm_index": 2, "stage": 1, "sect_id": s_st, "sect_rank": "chan_truyen", "location_id": pl_lh, "home_id": pl_lh})
	if van_departed:
		var vtl: Dictionary = db.get_record("people", str(fx.p_vtl))
		vtl["former_sect_id"] = str(fx.s_lh)
		vtl["sect_id"] = ""
		vtl["sect_rank"] = ""
		vtl["marital_status"] = "single"
		db.put("people", vtl)
	return fx


func test_swe_cr_1345_golden_tide_does_not_promote_departed_van_thanh_le_to_elder() -> void:
	var gd: GameData = game_data()
	var ev_1345: Dictionary = _find_authored_scripted_event(gd, "swe_cr_1345_continental_golden_tide")
	assert_false(ev_1345.is_empty(), "authored swe_cr_1345_continental_golden_tide must exist")

	# Cases 1 & 2: departed via cl_court_03_trial or cl_court_03_vow -> never takes harmonized_tide or gains truong_lao!
	for dep_flag in ["cl_court_03_trial", "cl_court_03_vow"]:
		var fx: Dictionary = _make_1345_golden_tide_fixture(true)
		var db: WorldDB = fx.db as WorldDB
		_EventStore.set_flag(db, "world", "ov_cr_1345_golden_tide_harmony", -1, true)
		_EventStore.set_flag(db, "world", dep_flag, -1, true)

		var fired: Array = ScriptedWorldEvents.tick_season(db, gd, rng(1041), 1345, 1, [], null, [ev_1345])
		assert_eq(fired.size(), 1, "%s: fallback branch still fires cleanly" % dep_flag)
		assert_false(_EventStore.has_flag(db, "world", "ov_cr_1345_nascent_awakening", 1345 * 4 + 1), "%s: harmonized_tide blocked" % dep_flag)
		assert_true(_EventStore.has_flag(db, "world", "ov_cr_1345_tide_endured", 1345 * 4 + 1), "%s: default fallback reached" % dep_flag)
		var vtl: Dictionary = db.get_record("people", str(fx.p_vtl))
		assert_eq(str(vtl.get("sect_id", "")), "", "%s: remains lay cultivator" % dep_flag)
		assert_eq(str(vtl.get("sect_rank", "")), "", "%s: never promoted to le_hoa truong_lao" % dep_flag)

	# Case 3 (control): still in Lê Hoa Am with harmony flag and no court_03 departure -> harmonized_tide promotes to truong_lao.
	var fx_c: Dictionary = _make_1345_golden_tide_fixture(false)
	var db_c: WorldDB = fx_c.db as WorldDB
	_EventStore.set_flag(db_c, "world", "ov_cr_1345_golden_tide_harmony", -1, true)
	var fired_c: Array = ScriptedWorldEvents.tick_season(db_c, gd, rng(1042), 1345, 1, [], null, [ev_1345])
	assert_eq(fired_c.size(), 1, "control: harmonized_tide fires when Văn Thanh Lê stayed in Lê Hoa Am")
	assert_true(_EventStore.has_flag(db_c, "world", "ov_cr_1345_nascent_awakening", 1345 * 4 + 1))
	assert_eq(str(db_c.get_record("people", str(fx_c.p_vtl)).get("sect_rank", "")), "truong_lao")


func _make_compact_marriage_market_fixture() -> Dictionary:
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "seed": "compact_cl_seed_42"})
	var s_open: String = db.add("sects", {
		"name": "Thanh Vân Tông",
		"key": "thanh_van",
		"kind": "great",
		"status": "active",
		"marriage_policy": "open",
		"members": [],
	})
	var s_cel: String = db.add("sects", {
		"name": "Tịnh Tâm Am",
		"key": "tinh_tam",
		"kind": "great",
		"status": "active",
		"marriage_policy": "celibate_strict",
		"members": [],
	})
	var mk_id: String = WorldEconomy.market_id(s_open)
	db.put(WorldEconomy.TABLE, {
		"id": mk_id,
		"sect_id": s_open,
		"classes": {
			"herb1": {"kind": "herb", "p": 1.5},
			"ore1": {"kind": "ore", "p": 1.0},
		},
		"crafted": {
			"pill1": {"kind": "pill", "p": 1.5},
			"art1": {"kind": "artifact", "p": 1.0},
		},
		"event_shocks": [],
	})
	var p1: String = db.add("people", {"name": "NPC1", "alive": true, "age": 24.0, "sect_id": s_open, "sect_rank": "noi_mon", "marital_status": "single"})
	var p2: String = db.add("people", {"name": "NPC2", "alive": true, "age": 25.0, "sect_id": s_open, "sect_rank": "noi_mon", "marital_status": "single"})
	var p3: String = db.add("people", {"name": "NPC3", "alive": true, "age": 27.0, "sect_id": s_open, "sect_rank": "noi_mon", "marital_status": "single"})
	var p4: String = db.add("people", {"name": "NPC4", "alive": true, "age": 28.0, "sect_id": s_cel, "sect_rank": "noi_mon", "marital_status": "single"})
	return {"db": db, "s_open": s_open, "s_cel": s_cel, "mk_id": mk_id, "p1": p1, "p2": p2, "p3": p3, "p4": p4}


func test_can_pair_marry_enforces_every_veto_reason_and_allow_vow_break() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_compact_marriage_market_fixture()
	var db: WorldDB = fx.db as WorldDB
	var p1: String = str(fx.p1)
	var p2: String = str(fx.p2)
	var p3: String = str(fx.p3)
	var p4: String = str(fx.p4)
	var s_cel: String = str(fx.s_cel)

	# Baseline eligible pair
	var ok_res: Dictionary = CastLifeEngine.can_pair_marry(db, p1, p2)
	assert_true(bool(ok_res.ok), "clean adult unrelated pair can marry")
	assert_eq(str(ok_res.reason), "")

	# 1. invalid_pair (null db, empty id, self-pair)
	assert_eq(str(CastLifeEngine.can_pair_marry(null, p1, p2).reason), "invalid_pair")
	assert_eq(str(CastLifeEngine.can_pair_marry(db, "", p2).reason), "invalid_pair")
	assert_eq(str(CastLifeEngine.can_pair_marry(db, p1, p1).reason), "invalid_pair")

	# 2. not_alive (missing record and dead NPC)
	assert_eq(str(CastLifeEngine.can_pair_marry(db, p1, "p_nonexistent").reason), "not_alive")
	db.get_record("people", p2)["alive"] = false
	assert_eq(str(CastLifeEngine.can_pair_marry(db, p1, p2).reason), "not_alive")
	db.get_record("people", p2)["alive"] = true

	# 3. underage
	db.get_record("people", p2)["age"] = InteractionRules.ROMANCE_MIN_AGE - 1.0
	assert_eq(str(CastLifeEngine.can_pair_marry(db, p1, p2).reason), "underage")
	db.get_record("people", p2)["age"] = 25.0

	# 4. kin
	db.get_record("people", p2)["parent_id"] = p1
	assert_eq(str(CastLifeEngine.can_pair_marry(db, p1, p2).reason), "kin")
	db.get_record("people", p2)["parent_id"] = ""

	# 5. su_do
	db.get_record("people", p2)["master_id"] = p1
	assert_eq(str(CastLifeEngine.can_pair_marry(db, p1, p2).reason), "su_do")
	db.get_record("people", p2)["master_id"] = ""

	# 6. has_living_spouse
	Ties.add_pinned(gd, db, p1, p3, "dao_lu", 1200 * 4, true)
	assert_eq(str(CastLifeEngine.can_pair_marry(db, p1, p2).reason), "has_living_spouse")
	# Once p3 is no longer alive, has_living_spouse clears (leaving only marital_status="married"
	# until widow transition runs and updates p1 to widowed_open).
	db.get_record("people", p3)["alive"] = false
	assert_eq(
		str(CastLifeEngine.can_pair_marry(db, p1, p2).reason),
		"already_married",
		"deceased dao_lu clears has_living_spouse gate before widow transition"
	)
	Families.apply_widow_transition(gd, db, db.get_record("people", p3))
	assert_true(bool(CastLifeEngine.can_pair_marry(db, p1, p2).ok), "deceased dao_lu + widow transition clears marriage block")
	db.get_record("people", p1)["marital_status"] = "single"

	# 7. already_married (blocks even when allow_vow_break = true)
	db.get_record("people", p2)["marital_status"] = "married"
	assert_eq(str(CastLifeEngine.can_pair_marry(db, p1, p2, false).reason), "already_married")
	assert_eq(str(CastLifeEngine.can_pair_marry(db, p1, p2, true).reason), "already_married")
	db.get_record("people", p2)["marital_status"] = "single"

	# 8. vowed_status:* (vowed, vowed_widow, solitary) + allow_vow_break = true override
	for vs in InteractionRules.DUAL_CULT_MARITAL_BLOCKS:
		var vs_s: String = str(vs)
		db.get_record("people", p2)["marital_status"] = vs_s
		var v_blk: Dictionary = CastLifeEngine.can_pair_marry(db, p1, p2, false)
		assert_false(bool(v_blk.ok), "vowed_status:%s blocks by default" % vs_s)
		assert_eq(str(v_blk.reason), "vowed_status:" + vs_s)
		var v_ovr: Dictionary = CastLifeEngine.can_pair_marry(db, p1, p2, true)
		assert_true(bool(v_ovr.ok), "allow_vow_break = true overrides vowed_status:%s" % vs_s)
	db.get_record("people", p2)["marital_status"] = "single"

	# 9. celibate_strict + allow_vow_break = true override
	var cs_blk: Dictionary = CastLifeEngine.can_pair_marry(db, p1, p4, false)
	assert_false(bool(cs_blk.ok), "celibate_strict blocks by default")
	assert_eq(str(cs_blk.reason), "celibate_strict")
	assert_true(bool(CastLifeEngine.can_pair_marry(db, p1, p4, true).ok), "allow_vow_break = true overrides celibate_strict")

	# 10. celibate_elders (non-elder allowed; sect_rank & authored_rank elder blocked unless allow_vow_break = true)
	db.get_record("sects", s_cel)["marriage_policy"] = "celibate_elders"
	assert_true(bool(CastLifeEngine.can_pair_marry(db, p1, p4, false).ok), "non-elder in celibate_elders sect may marry")
	db.get_record("people", p4)["sect_rank"] = "truong_lao"
	assert_eq(str(CastLifeEngine.can_pair_marry(db, p1, p4, false).reason), "celibate_elders")
	assert_true(bool(CastLifeEngine.can_pair_marry(db, p1, p4, true).ok), "allow_vow_break = true overrides celibate_elders sect_rank")
	db.get_record("people", p4)["sect_rank"] = "noi_mon"
	db.get_record("people", p4)["authored_rank"] = "khach_khanh"
	assert_eq(str(CastLifeEngine.can_pair_marry(db, p1, p4, false).reason), "celibate_elders")
	assert_true(bool(CastLifeEngine.can_pair_marry(db, p1, p4, true).ok), "allow_vow_break = true overrides celibate_elders authored_rank")


func test_apply_market_shocks_clamps_delta_duration_and_prices_across_classes_and_crafted() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_compact_marriage_market_fixture()
	var db: WorldDB = fx.db as WorldDB
	var s_open: String = str(fx.s_open)
	var s_cel: String = str(fx.s_cel)
	var mk_id: String = str(fx.mk_id)
	var eco_classes: Dictionary = Dictionary(gd.file(WorldEconomy.FILE).get("classes", {}))
	var p_min_map: Dictionary = Dictionary(eco_classes.get("p_min", {}))
	var p_max_map: Dictionary = Dictionary(eco_classes.get("p_max", {}))
	var abs_s: int = 1210 * 4 + 2

	var sect_by_key := {"thanh_van": s_open, "tinh_tam": s_cel}
	var picked := [{"sect_id": s_open}, {"sect_id": s_cel}]
	var entries: Array = [
		# Extreme positive delta + duration on classes.herb1 (kind "herb")
		{"sect": "thanh_van", "good_kind": "herb", "delta": 99.0, "duration_seasons": 999},
		# Extreme negative delta + duration on classes.ore1 (kind "ore")
		{"actor_idx": 0, "good_kind": "ore", "delta": -99.0, "duration_seasons": -5},
		# Extreme positive delta + duration on crafted.pill1 (kind "pill")
		{"sect": "{sect_a}", "good_kind": "pill", "delta": 50.0, "duration_seasons": 100},
		# Extreme negative delta + duration on crafted.art1 (kind "artifact")
		{"sect": "thanh_van", "good_kind": "artifact", "delta": -10.0, "duration_seasons": 0},
		# Missing market for s_cel -> ignored cleanly
		{"sect": "tinh_tam", "good_kind": "herb", "delta": 0.5, "duration_seasons": 4},
	]

	var applied: int = CastLifeEngine._apply_market_shocks(db, gd, sect_by_key, picked, entries, abs_s)
	assert_eq(applied, 4, "4 valid market shocks applied and missing-market entry skipped")

	var mk: Dictionary = db.get_record(WorldEconomy.TABLE, mk_id)
	var p_herb: float = float(mk.classes.herb1.p)
	var p_ore: float = float(mk.classes.ore1.p)
	var p_pill: float = float(mk.crafted.pill1.p)
	var p_art: float = float(mk.crafted.art1.p)

	assert_near(p_herb, float(p_max_map.get("herb", 3.0)), 1e-6, "classes herb1 clamped to p_max[herb]")
	assert_near(p_ore, float(p_min_map.get("ore", 0.5)), 1e-6, "classes ore1 clamped to p_min[ore]")
	assert_near(p_pill, float(p_max_map.get("pill", 3.0)), 1e-6, "crafted pill1 clamped to p_max[pill]")
	assert_near(p_art, float(p_min_map.get("artifact", 0.5)), 1e-6, "crafted art1 clamped to p_min[artifact]")

	assert_true(p_herb >= float(p_min_map.get("herb", 0.5)) and p_herb <= float(p_max_map.get("herb", 3.0)))
	assert_true(p_ore >= float(p_min_map.get("ore", 0.5)) and p_ore <= float(p_max_map.get("ore", 3.0)))
	assert_true(p_pill >= float(p_min_map.get("pill", 0.5)) and p_pill <= float(p_max_map.get("pill", 3.0)))
	assert_true(p_art >= float(p_min_map.get("artifact", 0.5)) and p_art <= float(p_max_map.get("artifact", 3.0)))

	var shocks: Array = Array(mk.get("event_shocks", []))
	assert_eq(shocks.size(), 4, "4 clamped event_shocks appended")
	assert_near(float((shocks[0] as Dictionary).delta), 1.0, 1e-6, "extreme positive delta clamped to +1.0")
	assert_eq(int((shocks[0] as Dictionary).expires_season), abs_s + 24, "extreme positive duration clamped to 24")
	assert_near(float((shocks[1] as Dictionary).delta), -0.6, 1e-6, "extreme negative delta clamped to -0.6")
	assert_eq(int((shocks[1] as Dictionary).expires_season), abs_s + 1, "negative duration clamped to 1")
	assert_near(float((shocks[2] as Dictionary).delta), 1.0, 1e-6, "crafted positive delta clamped to +1.0")
	assert_eq(int((shocks[2] as Dictionary).expires_season), abs_s + 24, "crafted positive duration clamped to 24")
	assert_near(float((shocks[3] as Dictionary).delta), -0.6, 1e-6, "crafted negative delta clamped to -0.6")
	assert_eq(int((shocks[3] as Dictionary).expires_season), abs_s + 1, "zero duration clamped to 1")


# --- 11. Story 4.1 (AC-NA-07 / AC-NA-08): 4/2 Caps & Shared w_npc_arcs.actor_claims Coordination ---

func test_raised_default_caps_and_shared_actor_claims_coordination() -> void:
	var gd: GameData = game_data()
	assert_eq(CastLifeEngine.DEFAULT_MAX_SCENARIOS_PER_SEASON, 4, "default scenario cap raised to 4")
	assert_eq(CastLifeEngine.DEFAULT_MAX_COURTSHIPS_PER_SEASON, 2, "default courtship cap raised to 2")
	var live_doc: Dictionary = gd.cast_life_events()
	assert_eq(int(live_doc.get("max_scenarios_per_season", -1)), 4, "cast_life_events.json max_scenarios_per_season == 4")
	assert_eq(int(live_doc.get("max_courtships_per_season", -1)), 2, "cast_life_events.json max_courtships_per_season == 2")

	var fx: Dictionary = _make_world_fixture()
	var db: WorldDB = fx.db as WorldDB
	var pid_pl: String = str(fx.p_player)
	var pid_a: String = str(fx.p_a)
	var pid_b: String = str(fx.p_b)
	var pid_c: String = str(fx.p_c)
	var pid_d: String = str(fx.p_d)

	# Add 3 extra cast members so 5 solo scenarios can fire concurrently under the raised default cap of 4.
	var extra_keys: Array = ["cast_cap_e", "cast_cap_f", "cast_cap_g"]
	var extra_pids: Array = []
	for ek in extra_keys:
		extra_pids.append(db.add("people", {
			"name": "NPC_" + str(ek),
			"cast_key": str(ek),
			"alive": true,
			"gender": "male",
			"age": 25.0,
			"realm_index": 1,
			"stage": 1,
			"sect_id": str(fx.s_bt),
			"sect_rank": "noi_mon",
			"location_id": str(fx.pl_bt),
			"home_id": str(fx.pl_bt),
			"attitude": 0,
		}))

	var solo_scenarios: Array = []
	for i in range(5):
		solo_scenarios.append({
			"id": "cl_cap_solo_%d" % i,
			"category": "expedition",
			"year_min": 1210,
			"year_max": 1350,
			"cooldown_seasons": 4,
			"max_fires": 1,
			"actors": [{"role": "a", "realm_min": 1, "realm_max": 4}],
			"outcomes": [{
				"id": "ok",
				"weight": 100,
				"headline_vi": "{a} du lịch %d." % i,
				"headline_en": "{a} ventured %d." % i,
			}],
		})
	var cap_doc: Dictionary = {
		"featured_cast": ["bach_ngung_lo", "to_van_thanh", "tham_chieu_anh", "luc_thuong_hai", "cast_cap_e", "cast_cap_f", "cast_cap_g"],
		"scenarios": solo_scenarios,
	}

	var abs_1210_0: int = 1210 * 4 + 0
	var test_rng := rng(1101)
	var rng_before: int = test_rng.state
	var fired_s0: Array = CastLifeEngine.tick_season(db, gd, test_rng, 1210, 0, [], null, null, pid_pl, cap_doc)
	assert_eq(fired_s0.size(), 4, "default cap allows 4 scenarios in one season (5th waits)")
	assert_eq(test_rng.state, rng_before, "0 session.rng draws during scenario claims")

	# Every fired scenario participant holds a same-season cast_life claim that expires on abs_season + 1.
	var arcs_rec: Dictionary = db.npc_arcs()
	var claims_d: Dictionary = Dictionary(arcs_rec.get("actor_claims", {}))
	var scen_claim_count: int = 0
	for c_pid in claims_d.keys():
		var c_entry: Dictionary = claims_d[c_pid] as Dictionary
		assert_eq(str(c_entry.get("owner", "")), "cast_life")
		assert_true(str(c_entry.get("ref_id", "")).begins_with("scenario:cl_cap_solo_"))
		assert_eq(int(c_entry.get("until_season", -1)), abs_1210_0, "scenario claim lasts strictly for abs_season")
		assert_true(WorldTicker.is_actor_claimed(db, str(c_pid), abs_1210_0), "actor claimed in firing season")
		assert_false(WorldTicker.is_actor_claimed(db, str(c_pid), abs_1210_0 + 1), "scenario claim expires next season")
		assert_false(
			WorldTicker.try_claim_actors(db, [str(c_pid)], "arc", "arc_conflict_1", abs_1210_0 + 4, abs_1210_0),
			"arc engine cannot double-claim actor in same season as scenario"
		)
		scen_claim_count += 1
	assert_eq(scen_claim_count, 4, "4 distinct actors hold same-season scenario claims")

	# Next season: 5th scenario fires cleanly.
	var fired_s1: Array = CastLifeEngine.tick_season(db, gd, test_rng, 1210, 1, [], null, null, pid_pl, cap_doc)
	assert_eq(fired_s1.size(), 1, "remaining 5th scenario fires on next season")

	# Pre-existing `arc` claim blocks BOTH courtship advancement AND scenario firing on that actor.
	var fx2: Dictionary = _make_world_fixture()
	var db2: WorldDB = fx2.db as WorldDB
	var p2_a: String = str(fx2.p_a)
	var p2_b: String = str(fx2.p_b)
	var p2_pl: String = str(fx2.p_player)
	var abs_1214_0: int = 1214 * 4 + 0
	Ties.write_soft(gd, db2, p2_a, p2_b, "friend", 45, abs_1214_0)
	assert_true(WorldTicker.try_claim_actors(db2, [p2_a], "arc", "arc_forbidden_99", abs_1214_0 + 2, abs_1214_0))

	var pair_doc: Dictionary = {
		"featured_cast": ["bach_ngung_lo", "to_van_thanh"],
		"courtship_arcs": [_sample_courtship_arc()],
		"scenarios": [{
			"id": "cl_pair_blocked_by_arc",
			"category": "expedition",
			"year_min": 1214,
			"year_max": 1350,
			"cooldown_seasons": 4,
			"max_fires": 2,
			"actors": [
				{"role": "a", "realm_min": 1, "realm_max": 4},
				{"role": "b", "realm_min": 1, "realm_max": 4},
			],
			"outcomes": [{
				"id": "ok",
				"weight": 100,
				"headline_vi": "{a} cùng {b} đồng hành.",
				"headline_en": "{a} and {b} traveled together.",
			}],
		}],
	}
	var blocked_ids: Array = CastLifeEngine.tick_season(db2, gd, rng(1102), 1214, 0, [], null, null, p2_pl, pair_doc)
	assert_eq(blocked_ids.size(), 0, "active arc claim blocks both courtship and scenario on claimed actor")

	# Once arc releases its claim, courtship Stage 1 advances and claims [p2_a, p2_b], blocking the scenario from colliding!
	assert_eq(WorldTicker.release_actor_claims(db2, "arc", "arc_forbidden_99"), 1)
	var stage1_ids: Array = CastLifeEngine.tick_season(db2, gd, rng(1102), 1214, 0, [], null, null, p2_pl, pair_doc)
	assert_eq(stage1_ids.size(), 1, "courtship Stage 1 fires and claims pair, preventing same-season scenario collision")
	assert_true(WorldTicker.is_actor_claimed(db2, p2_a, abs_1214_0), "courtship Stage 1 claims actor A")
	assert_true(WorldTicker.is_actor_claimed(db2, p2_b, abs_1214_0), "courtship Stage 1 claims actor B")
	assert_false(
		WorldTicker.is_actor_claimed(db2, p2_a, abs_1214_0, "cast_life", "courtship:court_01_bnl_tvt"),
		"claim owner/ref matches cast_life courtship:court_01_bnl_tvt"
	)
	assert_false(
		WorldTicker.try_claim_actors(db2, [p2_a, p2_b], "arc", "arc_forbidden_100", abs_1214_0 + 8, abs_1214_0),
		"multi-season courtship claim blocks NpcArcEngine from stealing pair into conflicting forbidden_bond"
	)

	# Player courting takes precedence mid-courtship -> releases courtship claim immediately (AC-NA-08).
	_EventStore.set_flag(db2, p2_pl, "custom_player_promise_bnl", -1, true)
	var yielded_ids: Array = CastLifeEngine.tick_season(db2, gd, rng(1102), 1214, 1, [], null, null, p2_pl, {"courtship_arcs": [_sample_courtship_arc()]})
	assert_eq(yielded_ids.size(), 0, "player courting blocks courtship progression")
	assert_false(WorldTicker.is_actor_claimed(db2, p2_a, abs_1214_0 + 1), "player courting releases actor A courtship claim")
	assert_false(WorldTicker.is_actor_claimed(db2, p2_b, abs_1214_0 + 1), "player courting releases actor B courtship claim")
	_EventStore.clear_flag(db2, p2_pl, "custom_player_promise_bnl")

	# Stage 2 re-claims pair; Stage 3 terminal vow (dao_lu) releases claims immediately upon completion.
	var court_only: Dictionary = {"courtship_arcs": [_sample_courtship_arc()]}
	assert_eq(CastLifeEngine.tick_season(db2, gd, rng(1102), 1215, 0, [], null, null, p2_pl, court_only).size(), 1, "Stage 2 advances")
	assert_true(WorldTicker.is_actor_claimed(db2, p2_a, 1215 * 4), "Stage 2 refreshes claim on actor A")
	assert_true(WorldTicker.is_actor_claimed(db2, p2_b, 1215 * 4), "Stage 2 refreshes claim on actor B")
	assert_eq(CastLifeEngine.tick_season(db2, gd, rng(1102), 1216, 0, [], null, null, p2_pl, court_only).size(), 1, "Stage 3 completes")
	assert_false(WorldTicker.is_actor_claimed(db2, p2_a, 1216 * 4), "terminal courtship releases actor A claim immediately")
	assert_false(WorldTicker.is_actor_claimed(db2, p2_b, 1216 * 4), "terminal courtship releases actor B claim immediately")
	# Unused locals guard check (pid_a..pid_d, extra_pids referenced cleanly).
	assert_true(pid_a != "" and pid_b != "" and pid_c != "" and pid_d != "" and extra_pids.size() == 3)
