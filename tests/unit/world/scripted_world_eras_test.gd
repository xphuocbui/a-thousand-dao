extends DaoTestSuite
## Unit & integration tests for Act V Engine Lane A5-E2:
## Macro World-Era Mutations (`region_qi_shift`, `great_project_start`,
## `technique_dissemination`) in `GreatProjectsSim` & `ScriptedWorldEvents`.

const GreatProjectsSim = preload("res://src/gameplay/world/great_projects_sim.gd")
const ScriptedWorldEvents = preload("res://src/gameplay/world/scripted_world_events.gd")


func _pick_multilayer_tech_id(gd: GameData) -> String:
	var fallback: String = ""
	for raw_t in gd.cong_phap_file().get("templates", []):
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t as Dictionary
		var tid: String = str(t.get("id", ""))
		if tid == "":
			continue
		if fallback == "":
			fallback = tid
		if int(t.get("layers", 1)) >= 4:
			return tid
	return fallback


func _make_eras_fixture() -> Dictionary:
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "seed": "era_seed_2026"})

	var r_north: String = db.add("regions", {"name": "Băng Hải", "continent_id": 1, "holder": "", "places": []})
	var r_south: String = db.add("regions", {"name": "Nam Minh Châu", "continent_id": 2, "holder": "", "places": []})

	var s_bt: String = db.add("sects", {
		"name": "Băng Tâm Các",
		"key": "bang_tam",
		"kind": "great",
		"status": "active",
		"state": "thriving",
		"alignment": "chinh",
		"region_id": r_north,
		"treasury": 500000.0,
		"cash_costs": 0.0,
		"kind_due": 0.0,
		"levels": {"holdings": 6, "institutions": 8, "military": 6, "trade": 6},
		"dials": {"tax": 2, "expansion": 2, "openness": 2, "war_readiness": 2, "recruitment": 2},
		"attitude": {},
		"grudge": {},
		"relation": {},
		"truce": {},
		"wars": [],
		"members": [],
	})
	var s_nm: String = db.add("sects", {
		"name": "Nam Minh Tông",
		"key": "nam_minh",
		"kind": "great",
		"status": "active",
		"state": "thriving",
		"alignment": "trung",
		"region_id": r_south,
		"treasury": 300000.0,
		"cash_costs": 0.0,
		"kind_due": 0.0,
		"levels": {"holdings": 4, "institutions": 6, "military": 4, "trade": 4},
		"dials": {"tax": 2, "expansion": 2, "openness": 2, "war_readiness": 2, "recruitment": 2},
		"attitude": {},
		"grudge": {},
		"relation": {},
		"truce": {},
		"wars": [],
		"members": [],
	})
	var s_fallen: String = db.add("sects", {
		"name": "Tàn Hồn Điện",
		"key": "tan_hon",
		"kind": "great",
		"status": "fallen",
		"state": "collapsing",
		"alignment": "ma",
		"treasury": 0.0,
		"wars": [],
		"members": [],
	})

	db.get_record("regions", r_north)["holder"] = s_bt
	db.get_record("regions", r_south)["holder"] = s_nm

	var v_n1: String = "v101"
	var v_n2: String = "v102"
	var v_s1: String = "v201"

	var pl_n1: String = db.add("places", {
		"name": "Băng Tâm Sơn",
		"continent_id": 1001,
		"region_id": r_north,
		"province_id": v_n1,
		"kind": "great_seat",
		"sect_id": s_bt,
		"holder": s_bt,
		"market": true,
		"density": 1.80,
		"qi": {"shares": {"kim": 20.0, "moc": 20.0, "thuy": 20.0, "hoa": 20.0, "tho": 20.0}},
		"tile": [10, 10],
	})
	var pl_n2: String = db.add("places", {
		"name": "Hàn Sương Thành",
		"continent_id": 1002,
		"region_id": r_north,
		"province_id": v_n2,
		"kind": "city",
		"sect_id": "",
		"holder": s_bt,
		"market": true,
		"density": 1.50,
		"qi": {"shares": {"kim": 20.0, "moc": 20.0, "thuy": 20.0, "hoa": 20.0, "tho": 20.0}},
		"tile": [12, 10],
	})
	var pl_n3: String = db.add("places", {
		"name": "Băng Kính Cốc",
		"continent_id": 1003,
		"region_id": r_north,
		"province_id": v_n1,
		"kind": "minor_seat",
		"sect_id": "",
		"holder": s_bt,
		"market": false,
		"density": 1.50,
		"qi": {"shares": {"kim": 20.0, "moc": 20.0, "thuy": 20.0, "hoa": 20.0, "tho": 20.0}},
		"tile": [11, 11],
	})
	var pl_n4: String = db.add("places", {
		"name": "Tuyết Khê Thôn",
		"continent_id": 1004,
		"region_id": r_north,
		"province_id": v_n2,
		"kind": "village",
		"sect_id": "",
		"holder": s_bt,
		"market": false,
		"density": 0.90,
		"qi": {"shares": {"kim": 20.0, "moc": 20.0, "thuy": 20.0, "hoa": 20.0, "tho": 20.0}},
		"tile": [13, 10],
	})
	var pl_s1: String = db.add("places", {
		"name": "Nam Minh Đỉnh",
		"continent_id": 2001,
		"region_id": r_south,
		"province_id": v_s1,
		"kind": "great_seat",
		"sect_id": s_nm,
		"holder": s_nm,
		"market": true,
		"density": 1.60,
		"qi": {"shares": {"kim": 20.0, "moc": 20.0, "thuy": 20.0, "hoa": 20.0, "tho": 20.0}},
		"tile": [40, 40],
	})
	var pl_s2: String = db.add("places", {
		"name": "Xích Diễm Trấn",
		"continent_id": 2002,
		"region_id": r_south,
		"province_id": v_s1,
		"kind": "town",
		"sect_id": "",
		"holder": s_nm,
		"market": false,
		"density": 1.20,
		"qi": {"shares": {"kim": 20.0, "moc": 20.0, "thuy": 20.0, "hoa": 20.0, "tho": 20.0}},
		"tile": [42, 40],
	})
	var pl_v99: String = db.add("places", {
		"name": "Huyền Sa Trại",
		"continent_id": 3001,
		"region_id": Provinces.rid(99),
		"province_id": Provinces.rid(99),
		"kind": "town",
		"sect_id": "",
		"holder": "",
		"market": false,
		"density": 1.10,
		"qi": {"shares": {"kim": 20.0, "moc": 20.0, "thuy": 20.0, "hoa": 20.0, "tho": 20.0}},
		"tile": [60, 60],
	})

	db.get_record("regions", r_north)["places"] = [pl_n1, pl_n2, pl_n3, pl_n4]
	db.get_record("regions", r_south)["places"] = [pl_s1, pl_s2]
	db.get_record("sects", s_bt)["hq_place_id"] = pl_n1
	db.get_record("sects", s_nm)["hq_place_id"] = pl_s1

	db.put("provinces", {
		"id": v_n1, "name": "Băng Tâm Phủ", "region_id": r_north, "kind": "settlement",
		"seat_kind": "great_seat", "seat_place": pl_n1, "places": [pl_n1, pl_n3],
		"neighbours": [], "buildings": [], "slots": 6,
		"river_tiles": 4, "coast": true, "land": {"grassland": 1.0}, "elev_max": 1200.0,
	})
	db.put("provinces", {
		"id": v_n2, "name": "Hàn Sương Phủ", "region_id": r_north, "kind": "settlement",
		"seat_kind": "city", "seat_place": pl_n2, "places": [pl_n2, pl_n4],
		"neighbours": [], "buildings": [], "slots": 4,
		"river_tiles": 2, "coast": false, "land": {"grassland": 1.0}, "elev_max": 600.0,
	})
	db.put("provinces", {
		"id": v_s1, "name": "Nam Minh Phủ", "region_id": r_south, "kind": "settlement",
		"seat_kind": "great_seat", "seat_place": pl_s1, "places": [pl_s1, pl_s2],
		"neighbours": [], "buildings": [], "slots": 6,
		"river_tiles": 1, "coast": false, "land": {"high_mountain": 1.0}, "elev_max": 2200.0,
	})

	for sid in [s_bt, s_nm]:
		db.put(WorldEconomy.TABLE, {
			"id": WorldEconomy.market_id(sid),
			"sect_id": sid,
			"regions": [r_north if sid == s_bt else r_south],
			"classes": {"herb_1": {"kind": "herb", "p": 1.0}},
			"crafted": {},
			"event_shocks": [],
		})
		db.put(MoneyLedger.TABLE, {"id": "pool:%s" % sid, "balance": 20000.0})
		db.put(MoneyLedger.TABLE, {"id": "stash:%s" % sid, "balance": 1000.0})
	db.put(MoneyLedger.TABLE, {"id": "m_stipends", "by_sect": {}})

	var p_inv: String = db.add("people", {
		"name": "Bạch Ngưng Lộ",
		"cast_key": "bach_ngung_lo",
		"alive": true,
		"gender": "female",
		"age": 36.0,
		"realm_index": 3,
		"stage": 1,
		"sect_id": s_bt,
		"sect_rank": "truong_lao",
		"location_id": pl_n1,
		"home_id": pl_n1,
		"linh_thach": 500.0,
		"techniques": {},
	})
	var p_d1: String = db.add("people", {
		"name": "Đệ Tử Giáp",
		"alive": true,
		"realm_index": 3,
		"stage": 0,
		"sect_id": s_bt,
		"location_id": pl_n1,
		"linh_thach": 100.0,
		"techniques": {},
	})
	var p_d2: String = db.add("people", {
		"name": "Đệ Tử Ất",
		"alive": true,
		"realm_index": 2,
		"stage": 2,
		"sect_id": s_bt,
		"location_id": pl_n1,
		"linh_thach": 100.0,
		"techniques": {},
	})
	var p_d3: String = db.add("people", {
		"name": "Đệ Tử Bính",
		"alive": true,
		"realm_index": 2,
		"stage": 0,
		"sect_id": s_bt,
		"location_id": pl_n1,
		"linh_thach": 100.0,
		"techniques": {},
	})
	var p_d4: String = db.add("people", {
		"name": "Đệ Tử Đinh",
		"alive": true,
		"realm_index": 1,
		"stage": 0,
		"sect_id": s_bt,
		"location_id": pl_n1,
		"linh_thach": 100.0,
		"techniques": {},
	})
	var p_d5: String = db.add("people", {
		"name": "Đệ Tử Mậu",
		"alive": true,
		"realm_index": 0,
		"stage": 0,
		"sect_id": s_bt,
		"location_id": pl_n1,
		"linh_thach": 100.0,
		"techniques": {},
	})
	var p_dead: String = db.add("people", {
		"name": "Cố Nhân",
		"alive": false,
		"realm_index": 4,
		"stage": 0,
		"sect_id": s_bt,
		"location_id": pl_n1,
		"linh_thach": 0.0,
		"techniques": {},
	})
	var p_beast: String = db.add("people", {
		"name": "Hàn Băng Giao",
		"alive": true,
		"is_beast": true,
		"realm_index": 4,
		"stage": 0,
		"sect_id": s_bt,
		"location_id": pl_n1,
		"linh_thach": 0.0,
		"techniques": {},
	})
	var p_rival: String = db.add("people", {
		"name": "Nam Minh Trưởng Lão",
		"alive": true,
		"realm_index": 4,
		"stage": 0,
		"sect_id": s_nm,
		"location_id": pl_s1,
		"linh_thach": 100.0,
		"techniques": {},
	})

	var player := Character.new()
	player.id = "p_player"
	player.name = "Lâm Uyên"
	player.alive = true
	player.is_player = true
	player.realm_index = 4
	player.sect_id = s_bt
	player.sect_rank = "noi_mon"
	player.linh_thach = 50000
	player.location_id = pl_n1
	player.home_id = pl_n1
	db.put("people", player.to_dict())

	return {
		"db": db,
		"player": player,
		"r_north": r_north,
		"r_south": r_south,
		"s_bt": s_bt,
		"s_nm": s_nm,
		"s_fallen": s_fallen,
		"pl_n1": pl_n1,
		"pl_n2": pl_n2,
		"pl_n3": pl_n3,
		"pl_n4": pl_n4,
		"pl_s1": pl_s1,
		"pl_s2": pl_s2,
		"pl_v99": pl_v99,
		"p_inv": p_inv,
		"p_d1": p_d1,
		"p_d2": p_d2,
		"p_d3": p_d3,
		"p_d4": p_d4,
		"p_d5": p_d5,
		"p_dead": p_dead,
		"p_beast": p_beast,
		"p_rival": p_rival,
	}


func _make_event(
	ev_id: String, year: int, season: int, mutations: Dictionary, headline: String = "Kỷ nguyên thiên địa biến đổi."
) -> Dictionary:
	return {
		"id": ev_id,
		"year": year,
		"season": season,
		"branches": [{
			"branch_id": "default",
			"requires_flags": [],
			"forbidden_flags": [],
			"headline_vi": headline,
			"headline_en": "Macro world-era milestone.",
			"mutations": mutations,
			"chronicle": {
				"id": "SWE-%s" % ev_id,
				"tier": "annal",
				"kind": "scripted_world_event",
				"text_vi": headline,
				"text_en": "Macro world-era milestone.",
			},
		}],
	}


# --- 1. region_qi_shift: Golden Age positive revival, clamping, deterministic priority ------------

func test_region_qi_shift_golden_age_positive_clamp_and_priority() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_eras_fixture()
	var db: WorldDB = fx.db as WorldDB

	var evs: Array = [
		_make_event("era_golden_age", 1205, 0, {
			"region_qi_shift": [{
				"region_id": 1,
				"d_density": 0.45, # Must clamp safely to +0.20
				"push": {"thuy": 12.0},
				"max_places": 3,
				"cause": "thien_dia_khoi_phuc",
			}],
		}),
	]
	var test_rng := rng(101)
	var rng_before: int = test_rng.state
	var logged: Array = ScriptedWorldEvents.tick_season(db, gd, test_rng, 1205, 0, [], null, evs)
	assert_eq(logged.size(), 1)
	assert_eq(test_rng.state, rng_before, "region_qi_shift consumes 0 session.rng draws")

	# Top 3 in region 1: pl_n1 (1.80), pl_n3 (1.50 minor_seat > city), pl_n2 (1.50 city); pl_n4 (0.90) excluded!
	assert_near(float(db.get_record("places", str(fx.pl_n1)).density), 2.00, 1e-5, "pl_n1 boosted by clamped +0.20")
	assert_near(float(db.get_record("places", str(fx.pl_n3)).density), 1.70, 1e-5, "pl_n3 boosted by clamped +0.20")
	assert_near(float(db.get_record("places", str(fx.pl_n2)).density), 1.70, 1e-5, "pl_n2 boosted by clamped +0.20")
	assert_near(float(db.get_record("places", str(fx.pl_n4)).density), 0.90, 1e-5, "4th lower-density place untouched")
	assert_near(float(db.get_record("places", str(fx.pl_s1)).density), 1.60, 1e-5, "other region untouched")

	# Verify element push renormalized on scarred places and scar cause logged.
	var n1_rec: Dictionary = db.get_record("places", str(fx.pl_n1))
	assert_true(float(n1_rec.qi.shares.thuy) > 25.0, "thuy share pushed upward by Golden Age")
	assert_eq(Array(n1_rec.get("scars", [])).size(), 1)
	assert_eq(str((n1_rec.scars[0] as Dictionary).cause), "thien_dia_khoi_phuc")

	var era_data: Dictionary = Dictionary(
		Dictionary(db.get_record("events", str(logged[0])).get("data", {})).get("world_eras", {})
	)
	assert_eq(int(era_data.get("qi_shifted_places", 0)), 3)


# --- 2. region_qi_shift: Great Drought negative clamp + string & Provinces.rid matching -----------

func test_region_qi_shift_great_drought_negative_clamp_and_rid_variants() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_eras_fixture()
	var db: WorldDB = fx.db as WorldDB

	var evs: Array = [
		_make_event("era_great_drought", 1206, 2, {
			"region_qi_shift": [
				{
					"region_id": str(fx.r_south),
					"d_density": -0.40, # Must clamp safely to -0.15
					"push": {"hoa": 15.0},
					"max_places": 5,
					"cause": "dai_han",
				},
				{
					"region_id": 99, # Matches pl_v99 stored with Provinces.rid(99) == "v99"
					"d_density": -0.10,
					"push": {"tho": 10.0},
					"max_places": 2,
					"cause": "sa_hoa",
				},
			],
		}),
	]
	var logged: Array = ScriptedWorldEvents.tick_season(db, gd, rng(102), 1206, 2, [], null, evs)
	assert_eq(logged.size(), 1)

	assert_near(float(db.get_record("places", str(fx.pl_s1)).density), 1.45, 1e-5, "pl_s1 dropped by clamped -0.15")
	assert_near(float(db.get_record("places", str(fx.pl_s2)).density), 1.05, 1e-5, "pl_s2 dropped by clamped -0.15")
	assert_true(float(db.get_record("places", str(fx.pl_s1)).qi.shares.hoa) > 28.0, "hoa share shifted upward")
	assert_near(float(db.get_record("places", str(fx.pl_v99)).density), 1.00, 1e-5, "Provinces.rid(99) place shifted")
	assert_true(float(db.get_record("places", str(fx.pl_v99)).qi.shares.tho) > 25.0)
	assert_near(float(db.get_record("places", str(fx.pl_n1)).density), 1.80, 1e-5, "north region untouched")

	var era_data: Dictionary = Dictionary(
		Dictionary(db.get_record("events", str(logged[0])).get("data", {})).get("world_eras", {})
	)
	assert_eq(int(era_data.get("qi_shifted_places", 0)), 3)


# --- 3. great_project_start: canonical record schema + occupied/max/busy/stage-upgrade guards -----

func test_great_project_start_canonical_schema_and_safety_guards() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_eras_fixture()
	var db: WorldDB = fx.db as WorldDB
	var s_bt: String = str(fx.s_bt)
	var pl_n1: String = str(fx.pl_n1)
	var pl_n2: String = str(fx.pl_n2)
	var pl_n3: String = str(fx.pl_n3)
	var pl_s1: String = str(fx.pl_s1)

	# Pre-seed pl_s1 with an existing completed max-stage tinh_that (N_k == 2) to verify max-stage guard.
	db.put(GreatProjects.TABLE, GreatProjects.make_record(pl_s1, 2001, "v201", "tinh_that", 2, {
		"standing_state": GreatProjects.STANDING_INTACT,
		"work_phase": GreatProjects.PHASE_IDLE,
		"work_mode": GreatProjects.MODE_NONE,
		"founder_sect_id": str(fx.s_nm),
	}))

	# Pre-seed pl_n2 with an existing intact Stage 1 dan_lo (idle) to verify upgrading to Stage 2.
	db.put(GreatProjects.TABLE, GreatProjects.make_record(pl_n2, 1002, "v102", "dan_lo", 1, {
		"standing_state": GreatProjects.STANDING_INTACT,
		"work_phase": GreatProjects.PHASE_IDLE,
		"work_mode": GreatProjects.MODE_NONE,
		"founder_sect_id": s_bt,
	}))

	var evs: Array = [
		_make_event("era_gp_start_1", 1207, 0, {
			"great_project_start": [
				{"sect": "bang_tam", "place": 1001, "kind": "tu_linh_dai_tran", "cause": "tu_linh_ke_hoach"},
				{"sect": "bang_tam", "place": 1002, "kind": "dan_lo", "cause": "thang_cap_dan_lo"},
				{"sect": "nam_minh", "place": 2001, "kind": "tinh_that", "cause": "already_max"},
				{"sect": "bang_tam", "place": 1003, "kind": "linh_dien", "cause": "same_province_busy"},
			],
		}),
	]
	var logged: Array = ScriptedWorldEvents.tick_season(db, gd, rng(103), 1207, 0, [], null, evs)
	assert_eq(logged.size(), 1)

	# 1) pl_n1 opened Stage 1 funding with exact canonical schema and zero minted spirit stones.
	var rec_n1: Dictionary = GreatProjects.place_record(db, pl_n1)
	assert_false(rec_n1.is_empty(), "Stage 1 Great Project record created")
	assert_eq(str(rec_n1.kind), "tu_linh_dai_tran")
	assert_eq(int(rec_n1.stage), 0)
	assert_eq(str(rec_n1.standing_state), GreatProjects.STANDING_UNBUILT)
	assert_eq(str(rec_n1.work_phase), GreatProjects.PHASE_FUNDING)
	assert_eq(str(rec_n1.work_mode), GreatProjects.MODE_STAGE)
	assert_eq(int(rec_n1.pool_lt), 0, "ZERO spirit stones minted")
	assert_eq(int(rec_n1.target_cost), GreatProjects.stage_cost(gd, "tu_linh_dai_tran", 1, 4))
	assert_eq(str(rec_n1.founder_sect_id), s_bt)
	assert_eq(str(rec_n1.province_id), "v101")

	# 2) pl_n2 opened Stage 2 funding while keeping Stage 1 intact.
	var rec_n2: Dictionary = GreatProjects.place_record(db, pl_n2)
	assert_eq(str(rec_n2.kind), "dan_lo")
	assert_eq(int(rec_n2.stage), 1)
	assert_eq(str(rec_n2.standing_state), GreatProjects.STANDING_INTACT)
	assert_eq(str(rec_n2.work_phase), GreatProjects.PHASE_FUNDING)
	assert_eq(str(rec_n2.work_mode), GreatProjects.MODE_STAGE)
	assert_eq(int(rec_n2.pool_lt), 0)
	assert_eq(int(rec_n2.target_cost), GreatProjects.stage_cost(gd, "dan_lo", 2, 4))

	# 3) Max-stage pl_s1 and same-province busy pl_n3 cleanly skipped!
	assert_eq(str(GreatProjects.place_record(db, pl_s1).work_phase), GreatProjects.PHASE_IDLE)
	assert_true(GreatProjects.place_record(db, pl_n3).is_empty(), "province concurrency guard blocked pl_n3 in v101")

	# Direct helper safety guard checks.
	var r_busy: Dictionary = GreatProjectsSim.open_scripted_project(gd, db, s_bt, pl_n1, "tu_linh_dai_tran", 1207, 1)
	assert_false(bool(r_busy.ok))
	assert_eq(str(r_busy.reason), "occupied_or_max")

	var r_diff: Dictionary = GreatProjectsSim.open_scripted_project(gd, db, s_bt, pl_n2, "linh_dien", 1207, 1)
	assert_false(bool(r_diff.ok))
	assert_eq(str(r_diff.reason), "occupied_or_max")

	var r_max: Dictionary = GreatProjectsSim.open_scripted_project(gd, db, str(fx.s_nm), pl_s1, "tinh_that", 1207, 1)
	assert_false(bool(r_max.ok))
	assert_eq(str(r_max.reason), "occupied_or_max")

	var r_badk: Dictionary = GreatProjectsSim.open_scripted_project(gd, db, s_bt, pl_n3, "nonexistent_kind", 1207, 1)
	assert_false(bool(r_badk.ok))
	assert_eq(str(r_badk.reason), "unknown_kind")

	var r_fallen: Dictionary = GreatProjectsSim.open_scripted_project(gd, db, str(fx.s_fallen), pl_n3, "linh_dien", 1207, 1)
	assert_false(bool(r_fallen.ok))
	assert_eq(str(r_fallen.reason), "sect_inactive")

	var era_data: Dictionary = Dictionary(
		Dictionary(db.get_record("events", str(logged[0])).get("data", {})).get("world_eras", {})
	)
	assert_eq(int(era_data.get("projects_started", 0)), 2)


# --- 4. great_project_start: live sect allocation + player pledge + Formula H |gap| == 0 ----------

func test_great_project_start_organic_sect_allocation_player_pledge_and_formula_h() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_eras_fixture()
	var db: WorldDB = fx.db as WorldDB
	var player: Character = fx.player as Character
	var s_bt: String = str(fx.s_bt)
	var pl_n1: String = str(fx.pl_n1)

	# Keep rival sect at 0 treasury and tune s_bt treasury so 1 season allocates part (not all) of Stage 1.
	db.get_record("sects", s_bt)["treasury"] = 80000.0
	db.get_record("sects", str(fx.s_nm))["treasury"] = 0.0
	var money := MoneyLedger.new(db)
	money.open_season()
	var total_before: float = money.money_in_world()

	# 1) Fire scripted great_project_start -> 0 stones minted, Formula H gap == 0.
	var evs: Array = [
		_make_event("era_gp_econ", 1208, 0, {
			"great_project_start": [{"sect": "bang_tam", "place": 1001, "kind": "tu_linh_dai_tran"}],
		}),
	]
	var logged: Array = ScriptedWorldEvents.tick_season(db, gd, rng(104), 1208, 0, [], null, evs)
	assert_eq(logged.size(), 1)
	assert_near(money.season_check().gap, 0.0, 1e-6, "Formula H |gap| == 0 right after scripted project start")
	assert_near(money.money_in_world(), total_before, 1e-6, "zero spirit stones created")

	# 2) Organic sect treasury allocation picks up the scripted project cleanly!
	WorldMoney._treasury_rule(gd, db, money, {"by_sect": {}}, 1208, 0)
	assert_near(money.season_check().gap, 0.0, 1e-6, "Formula H |gap| == 0 after WorldMoney._treasury_rule")
	var rec_after_alloc: Dictionary = GreatProjects.place_record(db, pl_n1)
	var npc_queued: int = int(rec_after_alloc.get("pending_npc_alloc", 0))
	assert_true(npc_queued > 0, "holding sect organically allocated pending_npc_alloc > 0 to scripted project")
	assert_true(npc_queued < int(rec_after_alloc.target_cost), "partial seasonal allocation leaves room for player pledge")

	# 3) S6 season_step advances pool_lt by npc_queued!
	GreatProjects.season_step(gd, db, 1208, 1)
	var rec_after_s6: Dictionary = GreatProjects.place_record(db, pl_n1)
	assert_eq(int(rec_after_s6.get("pool_lt", 0)), npc_queued, "season_step applied sect allocation into pool_lt")
	assert_eq(str(rec_after_s6.work_phase), GreatProjects.PHASE_FUNDING, "project still open for funding")

	# 4) Player pledge works seamlessly on the scripted project and conserves Formula H!
	money.open_season()
	var rem_lt: int = int(rec_after_s6.target_cost) - int(rec_after_s6.pool_lt)
	var pledge_amt: int = mini(2000, rem_lt)
	assert_true(pledge_amt >= 100)
	var lt_before: int = player.linh_thach
	var p_res: Dictionary = GreatProjects.pledge_player(gd, db, player, pl_n1, pledge_amt, 1208 * 4 + 1, 1208, 1)
	assert_true(bool(p_res.ok), "player pledge succeeds on scripted project: %s" % str(p_res))
	assert_eq(player.linh_thach, lt_before - pledge_amt)
	assert_eq(int(GreatProjects.place_record(db, pl_n1).pool_lt), npc_queued + pledge_amt)
	assert_near(money.season_check().gap, 0.0, 1e-6, "Formula H |gap| == 0 after player pledge")


# --- 5. technique_dissemination: inventor + sorted sect disciples + guardrails + zero RNG ---------

func test_technique_dissemination_inventor_disciples_sorting_and_guardrails() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_eras_fixture()
	var db: WorldDB = fx.db as WorldDB
	var tech_id: String = _pick_multilayer_tech_id(gd)
	assert_true(tech_id != "", "valid multi-layer tech template exists in GameData")

	# Pre-grant tech_id to p_d2 so p_d2 is skipped as an existing holder!
	var d2_rec: Dictionary = db.get_record("people", str(fx.p_d2))
	d2_rec["techniques"] = {tech_id: {"def": {"tech_id": tech_id}, "layer": 1, "mastery": 0.0, "seal_seasons": 0}}
	db.put("people", d2_rec)

	var test_rng := rng(105)
	var rng_before: int = test_rng.state
	var evs: Array = [
		_make_event("era_tech_dissem", 1209, 1, {
			"technique_dissemination": [
				{
					"inventor": "bach_ngung_lo",
					"sect": "bang_tam",
					"tech_id": tech_id,
					"layer": 3,
					"recipients": 3,
				},
				{
					"inventor": "bach_ngung_lo",
					"sect": "bang_tam",
					"tech_id": "nonexistent_fake_tech_xyz",
					"layer": 2,
					"recipients": 4,
				},
			],
		}),
	]
	var logged: Array = ScriptedWorldEvents.tick_season(db, gd, test_rng, 1209, 1, [], null, evs)
	assert_eq(logged.size(), 1)
	assert_eq(test_rng.state, rng_before, "technique_dissemination consumes 0 session.rng draws")

	# Inventor gets layer 3.
	var inv_techs: Dictionary = Dictionary(db.get_record("people", str(fx.p_inv)).get("techniques", {}))
	assert_true(inv_techs.has(tech_id), "inventor received technique")
	assert_eq(int((inv_techs[tech_id] as Dictionary).layer), 3, "inventor received full layer 3")

	# Top 3 eligible living non-player, non-beast bang_tam disciples who did NOT hold tech_id:
	# p_d1 (realm 3), p_d3 (realm 2; p_d2 skipped as pre-holder), p_d4 (realm 1).
	# p_d5 (realm 0), p_dead, p_beast, p_player, p_rival must NOT receive it!
	for rpid in [str(fx.p_d1), str(fx.p_d3), str(fx.p_d4)]:
		var tmap: Dictionary = Dictionary(db.get_record("people", rpid).get("techniques", {}))
		assert_true(tmap.has(tech_id), "eligible disciple %s received disseminated tech" % rpid)
		assert_eq(int((tmap[tech_id] as Dictionary).layer), 2, "disciple %s received layer max(1, 3-1)==2" % rpid)

	# Pre-holder untouched at layer 1.
	assert_eq(
		int((Dictionary(db.get_record("people", str(fx.p_d2)).get("techniques", {}))[tech_id] as Dictionary).layer),
		1,
		"existing holder skipped and kept at layer 1"
	)

	# Excluded records never touched.
	for excl_pid in [str(fx.p_d5), str(fx.p_dead), str(fx.p_beast), "p_player", str(fx.p_rival)]:
		var tmap: Dictionary = Dictionary(db.get_record("people", excl_pid).get("techniques", {}))
		assert_false(tmap.has(tech_id), "excluded record %s must not receive disseminated tech" % excl_pid)

	var era_data: Dictionary = Dictionary(
		Dictionary(db.get_record("events", str(logged[0])).get("data", {})).get("world_eras", {})
	)
	assert_eq(int(era_data.get("tech_disseminations", 0)), 1)
	assert_eq(int(era_data.get("tech_recipients", 0)), 3)


# --- 6. Combined world_eras telemetry, Formula H conservation, & save/load idempotency ------------

func test_combined_world_eras_telemetry_formula_h_and_save_load_idempotency() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_eras_fixture()
	var db: WorldDB = fx.db as WorldDB
	var tech_id: String = _pick_multilayer_tech_id(gd)
	assert_true(tech_id != "")

	var money := MoneyLedger.new(db)
	money.open_season()
	var total_before: float = money.money_in_world()

	var test_rng := rng(106)
	var rng_before: int = test_rng.state
	var evs: Array = [
		_make_event("era_combined_golden", 1210, 0, {
			"place_scar": [{"place": 2002, "d_density": 0.05, "push": {"kim": 5.0}, "cause": "linh_khi_tu"}],
			"sect_diplomacy": [{"a": "bang_tam", "b": "nam_minh", "relation": "pact", "attitude_delta": 20.0}],
			"region_qi_shift": [{"region_id": 1, "d_density": 0.12, "push": {"thuy": 10.0}, "max_places": 2, "cause": "thai_binh_thinh_the"}],
			"great_project_start": [{"sect": "bang_tam", "place": 1001, "kind": "tu_linh_dai_tran"}],
			"technique_dissemination": [{"inventor": "bach_ngung_lo", "sect": "bang_tam", "tech_id": tech_id, "layer": 2, "recipients": 2}],
		}),
	]
	var logged: Array = ScriptedWorldEvents.tick_season(db, gd, test_rng, 1210, 0, [], null, evs)
	assert_eq(logged.size(), 1)
	assert_eq(test_rng.state, rng_before, "combined era event consumes 0 session.rng draws")
	assert_near(money.season_check().gap, 0.0, 1e-6, "Formula H strictly conserved")
	assert_near(money.money_in_world(), total_before, 1e-6)

	var ev_data: Dictionary = Dictionary(db.get_record("events", str(logged[0])).get("data", {}))
	var ripples: Dictionary = Dictionary(ev_data.get("ripples", {}))
	var geo: Dictionary = Dictionary(ev_data.get("geopolitics", {}))
	var eras: Dictionary = Dictionary(ev_data.get("world_eras", {}))
	assert_eq(int(ripples.get("scarred_places", 0)), 1, "data['ripples'] preserved alongside world_eras")
	assert_eq(int(geo.get("diplomacy", 0)), 1, "data['geopolitics'] preserved alongside world_eras")
	assert_eq(int(eras.get("qi_shifted_places", 0)), 2)
	assert_eq(int(eras.get("projects_started", 0)), 1)
	assert_eq(int(eras.get("tech_disseminations", 0)), 1)
	assert_eq(int(eras.get("tech_recipients", 0)), 2)

	# Save/load round-trip via WorldDB serialization.
	var loaded: WorldDB = WorldDB.from_dict(db.to_dict(), true)
	assert_true(ScriptedWorldEvents.is_event_fired(loaded, "era_combined_golden"))
	assert_near(float(loaded.get_record("places", str(fx.pl_n1)).density), 1.92, 1e-5)
	var loaded_gp: Dictionary = GreatProjects.place_record(loaded, str(fx.pl_n1))
	assert_eq(str(loaded_gp.kind), "tu_linh_dai_tran")
	assert_eq(str(loaded_gp.work_phase), GreatProjects.PHASE_FUNDING)
	assert_eq(int(loaded_gp.pool_lt), 0)
	assert_true(Dictionary(loaded.get_record("people", str(fx.p_inv)).get("techniques", {})).has(tech_id))
	assert_true(Dictionary(loaded.get_record("people", str(fx.p_d1)).get("techniques", {})).has(tech_id))
	assert_true(Dictionary(loaded.get_record("people", str(fx.p_d2)).get("techniques", {})).has(tech_id))

	# Re-ticking after reload is strictly idempotent (no double-fire, no double-scar, 0 RNG draws).
	var re_logged: Array = ScriptedWorldEvents.tick_season(loaded, gd, test_rng, 1210, 0, [], null, evs)
	assert_eq(re_logged.size(), 0, "fired era event never double-fires after save/load")
	assert_eq(test_rng.state, rng_before)
	assert_near(float(loaded.get_record("places", str(fx.pl_n1)).density), 1.92, 1e-5, "density unchanged on re-tick")


# --- 7. Exact determinism across two independent runs ---------------------------------------------

func test_macro_era_mutations_deterministic_across_independent_runs() -> void:
	var gd: GameData = game_data()
	var tech_id: String = _pick_multilayer_tech_id(gd)
	assert_true(tech_id != "")

	var snapshots: Array = []
	for run_i in 2:
		var fx: Dictionary = _make_eras_fixture()
		var db: WorldDB = fx.db as WorldDB
		var evs: Array = [
			_make_event("era_det_check", 1212, 2, {
				"region_qi_shift": [{"region_id": 1, "d_density": 0.15, "push": {"thuy": 8.0}, "max_places": 3}],
				"great_project_start": [{"sect": "bang_tam", "place": 1001, "kind": "tang_kinh_cac"}],
				"technique_dissemination": [{"inventor": "bach_ngung_lo", "sect": "bang_tam", "tech_id": tech_id, "layer": 3, "recipients": 3}],
			}),
		]
		var logged: Array = ScriptedWorldEvents.tick_season(db, gd, rng(777 + run_i), 1212, 2, [], null, evs)
		assert_eq(logged.size(), 1)
		var recip_ids: Array = []
		for pid_cand in [str(fx.p_d1), str(fx.p_d2), str(fx.p_d3), str(fx.p_d4), str(fx.p_d5)]:
			if Dictionary(db.get_record("people", pid_cand).get("techniques", {})).has(tech_id):
				recip_ids.append(pid_cand)
		snapshots.append({
			"densities": [
				float(db.get_record("places", str(fx.pl_n1)).density),
				float(db.get_record("places", str(fx.pl_n2)).density),
				float(db.get_record("places", str(fx.pl_n3)).density),
				float(db.get_record("places", str(fx.pl_n4)).density),
			],
			"gp": GreatProjects.place_record(db, str(fx.pl_n1)).duplicate(true),
			"recips": recip_ids,
		})

	assert_eq(snapshots[0].densities, snapshots[1].densities, "region_qi_shift densities identical across runs")
	assert_eq(snapshots[0].gp, snapshots[1].gp, "great_project_start record identical across runs")
	assert_eq(snapshots[0].recips, snapshots[1].recips, "technique_dissemination recipients identical across runs")
