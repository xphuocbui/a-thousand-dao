extends DaoTestSuite
## Story 002 (d1-great-projects): Great Projects simulation core, Shared Construction Pool,
## Formula H economy conservation, priority-4 upkeep, orthogonal state machine, F5 access gates,
## F6 setbacks/repair, conquest survival, Phase-2 own ground, and 4 GameSession facade actions.
## Covers AC-GP-04..08, AC-GP-13..19, AC-GP-26, AC-GP-27, TR-session-001, and TR-sim-002.

const _TMP_ROOT := "user://tmp_d1_gp_002_test"

var _tmp_dirs: Array[String] = []
var _seq: int = 0


func after_test() -> void:
	for dir_path in _tmp_dirs:
		_rm_tree(dir_path)
	_tmp_dirs.clear()


func _make_tmp_dir(tag: String) -> String:
	_seq += 1
	var p: String = ProjectSettings.globalize_path("%s_%d_%d_%d_%s" % [
		_TMP_ROOT, OS.get_process_id(), get_instance_id(), _seq, tag
	])
	DirAccess.make_dir_recursive_absolute(p)
	_tmp_dirs.append(p)
	return p


static func _rm_tree(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	for sub in DirAccess.get_directories_at(dir_path):
		_rm_tree(dir_path.path_join(sub))
	for name in DirAccess.get_files_at(dir_path):
		DirAccess.remove_absolute(dir_path.path_join(name))
	DirAccess.remove_absolute(dir_path)


func _make_small_gd() -> GameData:
	var base := game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	var wg: Dictionary = base.file("world_generation").duplicate(true)
	var cast: int = 0
	for n in Dictionary(base.file("world_history").get("living_cast_by_realm", {})).values():
		cast += int(n)
	wg["people"]["world_cultivators"] = cast + 20
	wg["people"]["world_cultivators_min"] = 0
	files_copy["world_generation"] = wg
	var rk: Dictionary = base.file("combat_rankings").duplicate(true)
	rk["enabled"] = false
	files_copy["combat_rankings"] = rk
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	gd.freeze()
	return gd


func _make_synth_world() -> Dictionary:
	var gd := game_data()
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "seed": "20261202"})
	# Seed a minimal market so MoneyLedger.player_pay operates in continent (conserved) mode.
	db.put(WorldEconomy.TABLE, {"id": "mk_s1", "sect_id": "s1", "regions": ["r1"]})
	db.put("regions", {"id": "r1", "name": "Đông Vực", "holder": "s1", "places": ["l1", "l2", "l3"]})
	db.put("regions", {"id": "r2", "name": "Tây Vực", "holder": "s2", "places": ["l4"]})
	db.put("sects", {
		"id": "s1", "key": "test_great", "name": "Thiên Xu Tông", "kind": "great",
		"status": "active", "state": "thriving", "treasury": 500000.0,
		"levels": {"holdings": 8, "institutions": 8, "military": 8, "trade": 8},
		"dials": {"openness": 2, "tax": 2, "expansion": 2, "war_readiness": 2, "recruitment": 2},
		"wars": [], "relation": {}, "hq_place_id": "l1", "leader_id": "p_head",
	})
	db.put("sects", {
		"id": "s2", "key": "test_rival", "name": "Lạc Hà Môn", "kind": "great",
		"status": "active", "state": "thriving", "treasury": 200000.0,
		"levels": {"holdings": 6, "institutions": 6, "military": 6, "trade": 6},
		"dials": {"openness": 2, "tax": 2, "expansion": 2, "war_readiness": 2, "recruitment": 2},
		"wars": [], "relation": {}, "hq_place_id": "l4", "leader_id": "p_head2",
	})
	db.put("sects", {
		"id": "s_minor", "key": "test_minor", "name": "Nam Phố Đường", "kind": "minor",
		"lord_id": "s1", "status": "active", "state": "steady", "treasury": 50000.0,
		"levels": {"holdings": 4, "institutions": 6, "military": 4, "trade": 4},
		"dials": {"openness": 2, "tax": 2, "expansion": 2, "war_readiness": 2, "recruitment": 2},
		"wars": [], "relation": {}, "hq_place_id": "l2", "leader_id": "p_mhead",
	})
	db.put("provinces", {
		"id": "v1", "name": "Đông Thành", "region_id": "r1", "kind": "settlement",
		"seat_kind": "great_seat", "seat_place": "l1", "places": ["l1", "l3"],
		"neighbours": [{"province": "v2", "border": 4}], "buildings": [], "slots": 6,
		"river_tiles": 5, "coast": true, "land": {"grassland": 1.0}, "elev_max": 200.0,
	})
	db.put("provinces", {
		"id": "v_minor", "name": "Nam Phố", "region_id": "r1", "kind": "settlement",
		"seat_kind": "minor_seat", "seat_place": "l2", "places": ["l2"],
		"neighbours": [], "buildings": [], "slots": 4,
		"river_tiles": 2, "coast": false, "land": {"temperate_forest": 1.0}, "elev_max": 300.0,
	})
	db.put("provinces", {
		"id": "v2", "name": "Tây Đô", "region_id": "r2", "kind": "settlement",
		"seat_kind": "great_seat", "seat_place": "l4", "places": ["l4"],
		"neighbours": [{"province": "v1", "border": 4}], "buildings": [], "slots": 6,
		"river_tiles": 0, "coast": false, "land": {"high_mountain": 1.0}, "elev_max": 2400.0,
	})
	db.put("places", {
		"id": "l1", "continent_id": 1001, "province_id": "v1", "region_id": "r1",
		"name": "Thiên Xu Sơn", "kind": "great_seat", "sect_id": "s1", "holder": "s1",
		"market": true, "density": 1.4, "biome": "highland", "elevation_km": 1.5,
		"port": false, "coast": false, "river": true, "tile": [10, 10],
	})
	db.put("places", {
		"id": "l2", "continent_id": 1002, "province_id": "v_minor", "region_id": "r1",
		"name": "Nam Phố Cốc", "kind": "minor_seat", "sect_id": "s_minor", "holder": "s_minor",
		"market": false, "density": 1.2, "biome": "temperate forest", "elevation_km": 0.4,
		"port": false, "coast": false, "river": true, "tile": [15, 10],
	})
	db.put("places", {
		"id": "l3", "continent_id": 1003, "province_id": "v1", "region_id": "r1",
		"name": "Linh Khê Thôn", "kind": "village", "sect_id": "", "holder": "s1",
		"market": false, "density": 0.8, "biome": "grassland", "elevation_km": 0.1,
		"port": false, "coast": false, "river": true, "tile": [11, 10],
	})
	db.put("places", {
		"id": "l4", "continent_id": 1004, "province_id": "v2", "region_id": "r2",
		"name": "Lạc Hà Phong", "kind": "peak", "sect_id": "", "holder": "s2",
		"market": false, "density": 1.1, "biome": "high mountain", "elevation_km": 2.4,
		"port": false, "coast": false, "river": false, "tile": [30, 30],
	})
	var c := Character.new()
	c.id = "p_player"
	c.name = "Hàn Lập"
	c.alive = true
	c.is_player = true
	c.realm_index = 2
	c.linh_thach = 200000
	c.location_id = "l1"
	c.home_id = "l1"
	c.linh_can = LinhCan.new()
	c.linh_can.elements = {"tho": 75.0, "kim": 50.0}
	db.put("people", c.to_dict())
	return {"gd": gd, "db": db, "player": c}


# --- AC-1: F1/F2/F6 Exact Arithmetic & Float64 Overflow Pre-Clamp -------------------------

func test_ac_gp_04_05_17_formulas_and_float64_preclamp() -> void:
	var gd := game_data()
	var guard: int = GreatProjects.cost_int_guard(gd)
	assert_eq(guard, 1000000000000000, "cost_int_guard == 10^15")

	# F1: tu_linh_dai_tran (I = 8 -> free_lvl = 4), e = 1..6
	var free4: int = GreatProjects.free_level_from_institutions(8.0)
	assert_eq(free4, 4, "ceil(8/2) == 4")
	var expected_costs := [15000, 33000, 72600, 159720, 702768, 3513840]
	var expected_seas := [2, 3, 4, 5, 6, 7]
	for idx in expected_costs.size():
		var e: int = idx + 1
		assert_eq(GreatProjects.stage_cost(gd, "tu_linh_dai_tran", e, free4), expected_costs[idx], "tu_linh_dai_tran e=%d cost" % e)
		assert_eq(GreatProjects.build_seasons(gd, "tu_linh_dai_tran", e), expected_seas[idx], "tu_linh_dai_tran e=%d seasons" % e)

	# F1: linh_dien (I = 4 -> free_lvl = 2), e = 1..3
	var free2: int = GreatProjects.free_level_from_institutions(4.0)
	assert_eq(free2, 2)
	assert_eq(GreatProjects.stage_cost(gd, "linh_dien", 1, free2), 8000)
	assert_eq(GreatProjects.stage_cost(gd, "linh_dien", 2, free2), 17600)
	assert_eq(GreatProjects.stage_cost(gd, "linh_dien", 3, free2), 77440)
	assert_eq(GreatProjects.build_seasons(gd, "linh_dien", 3), 4)

	# F1 float64 overflow pre-clamp: e = 25 (R = 20, raw ~ 6.702e19 > INT64_MAX) and e = 1000 (INF)
	assert_eq(GreatProjects.stage_cost(gd, "tu_linh_dai_tran", 25, free4), guard, "e=25 pre-clamps safely to 10^15")
	assert_eq(GreatProjects.stage_cost(gd, "tu_linh_dai_tran", 1000, free4), guard, "e=1000 (INF) pre-clamps safely to 10^15")

	# F2: tu_linh_dai_tran Stage 5 R=0 -> 3,159 (1,580 cash + 1,579 kind), R=1 -> 7,551 (3,776 + 3,775)
	var up_tl5: int = GreatProjects.upkeep_season(gd, "tu_linh_dai_tran", 5, 0)
	assert_eq(up_tl5, 3159, "tu_linh_dai_tran Stage 5 upkeep == 3,159")
	var sp_tl5: Dictionary = GreatProjects.split_cash_kind(up_tl5, 0.5)
	assert_eq(int(sp_tl5.cash), 1580, "1,580 cash")
	assert_eq(int(sp_tl5.kind), 1579, "1,579 kind")
	assert_eq(int(sp_tl5.cash) + int(sp_tl5.kind), up_tl5, "cash + kind == amt")
	assert_eq(GreatProjects.upkeep_season(gd, "tu_linh_dai_tran", 5, 1), 7551, "tu_linh_dai_tran R=1 upkeep == 7,551")

	# F2: dan_lo Stage 3 -> 482 sect / 338 player ground at Tho purity 75
	var up_dl3: int = GreatProjects.upkeep_season(gd, "dan_lo", 3, 0)
	assert_eq(up_dl3, 482, "dan_lo Stage 3 sect upkeep == 482")
	var sp_dl3: Dictionary = GreatProjects.split_cash_kind(up_dl3, 0.5)
	assert_eq([int(sp_dl3.cash), int(sp_dl3.kind)], [241, 241])
	assert_eq(GreatProjects.upkeep_player_ground(gd, "dan_lo", 3, 0, 75.0), 338, "dan_lo Stage 3 player ground Tho 75 == 338")

	# F2 float64 pre-clamp at extreme R = 30
	assert_eq(GreatProjects.upkeep_season(gd, "tu_linh_dai_tran", 5, 30), guard, "upkeep_season R=30 pre-clamps to 10^15")
	assert_eq(GreatProjects.upkeep_player_ground(gd, "tu_linh_dai_tran", 5, 30, 75.0), guard, "upkeep_player_ground R=30 pre-clamps to 10^15")

	# All 6 Permanent kinds bill 0 upkeep at every stage & R
	for pk in ["linh_mach_cu", "linh_dien", "thien_the", "hai_de", "tang_kinh_cac", "tinh_that"]:
		assert_eq(GreatProjects.upkeep_season(gd, pk, GreatProjects.stage_count(gd, pk), 0), 0, "%s upkeep == 0" % pk)
		assert_eq(GreatProjects.upkeep_season(gd, pk, GreatProjects.stage_count(gd, pk), 5), 0, "%s R=5 upkeep == 0" % pk)
		assert_eq(GreatProjects.upkeep_player_ground(gd, pk, GreatProjects.stage_count(gd, pk), 5, 0.0), 0, "%s player upkeep == 0" % pk)

	# F6: conquest setback probability & tang_kinh_cac Stage 3 repair
	var ward_r0: float = 1.0 / (1.0 + 0.50 * 1.0)
	var p_set: float = GreatProjects.setback_prob(gd, "conquest", 2, ward_r0)
	assert_float(p_set).is_equal_approx(0.40 / 2.1, 1e-6)
	var free3: int = GreatProjects.free_level_from_institutions(6.0)
	assert_eq(GreatProjects.repair_cost(gd, "tang_kinh_cac", 3, free3), 36300, "tang_kinh_cac Stage 3 repair == 36,300")
	assert_eq(GreatProjects.repair_seasons(gd, "tang_kinh_cac", 3), 2, "tang_kinh_cac Stage 3 repair_seasons == 2")


# --- AC-2: gp_holder (Place 181), Shared Pool, _treasury_rule Split, Patron Latch & Standing Cap ---

func test_ac_gp_14_place_181_wilderness_unheld_holder() -> void:
	var gd := _make_small_gd()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var wb := WorldBuilder.new(gd, TestFixtures.tree())
	var db: WorldDB = wb.generate(rng, "7")
	var pid_181: String = str(wb.place_ids.get(181, ""))
	assert_true(pid_181 != "", "Place 181 exists")
	var place_181: Dictionary = db.get_record("places", pid_181)
	var prov_181: Dictionary = db.get_record("provinces", str(place_181.get("province_id", "")))
	assert_eq(str(prov_181.get("kind", "")), "wilderness", "Place 181 sits in wilderness v600")
	assert_eq(str(place_181.get("holder", "")), "", "Place 181 is unheld")
	assert_eq(GreatProjects.gp_holder(db, place_181, prov_181), "", "AC-GP-14: gp_holder returns '' (not region.holder thien_xu)")
	var c := Character.new()
	c.id = "p_visitor"
	c.realm_index = 4
	var acc: Dictionary = GreatProjects.access_check(gd, db, c, pid_181)
	assert_true(bool(acc.ok), "Wild Sanctuary Place 181 open to all cultivators")
	assert_eq(int(acc.fee), 0, "Wild Sanctuary Place 181 fee == 0")
	assert_eq(str(acc.access_tier), "unheld")


func test_ac_gp_06_treasury_rule_single_burn_split_and_cash_pinched() -> void:
	var w := _make_synth_world()
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var money := MoneyLedger.new(db)
	# Seed Stage 2 tu_linh_dai_tran at l1 funding Stage 3 (target_cost = 72,600)
	var rec: Dictionary = GreatProjects.make_record("l1", 1001, "v1", "tu_linh_dai_tran", 2, {
		"standing_state": GreatProjects.STANDING_INTACT,
		"work_phase": GreatProjects.PHASE_FUNDING,
		"work_mode": GreatProjects.MODE_STAGE,
		"target_cost": 72600,
		"pool_lt": 0,
	})
	db.put(GreatProjects.TABLE, rec)

	# 1) Direct F3 formula verification: full cash vs cash-pinched (AC-GP-06 exact numbers)
	var full_c: Dictionary = GreatProjects.compute_npc_allocation(gd, 10444.5, 5222.25, 0.5, 72600)
	assert_eq(int(full_c.npc_alloc), 2611, "full cash npc_alloc == 2,611")
	assert_eq(int(full_c.gp_cash), 1306, "full cash gp_cash == 1,306")
	assert_eq(int(full_c.gp_kind), 1305, "full cash gp_kind == 1,305")
	assert_eq(int(full_c.gp_cash) + int(full_c.gp_kind), int(full_c.npc_alloc))

	var pinch_c: Dictionary = GreatProjects.compute_npc_allocation(gd, 10444.5, 1000.0, 0.5, 72600)
	assert_float(float(pinch_c.funded_track)).is_equal_approx(2000.0, 1e-6)
	assert_eq(int(pinch_c.npc_alloc), 500, "cash-pinched npc_alloc == 500")
	assert_eq(int(pinch_c.gp_cash), 250, "cash-pinched gp_cash == 250")
	assert_eq(int(pinch_c.gp_kind), 250, "cash-pinched gp_kind == 250")

	# 2) Full WorldMoney._treasury_rule integration: exact single-burn split, Formula H |gap| == 0, S6 1-season lag
	var s1: Dictionary = db.get_record("sects", "s1")
	var inv_frac: float = float(gd.file(WorldEconomy.FILE).money.inv_frac)
	s1["treasury"] = 20889.0 / inv_frac   # 0 stipends/cash_costs -> exact inv_v = 20,889 -> t.track = 10,444.5!
	s1["cash_costs"] = 0.0
	s1["kind_due"] = 0.0
	db.put(MoneyLedger.TABLE, {"id": "m_stipends", "by_sect": {}})
	# Keep s2 and s_minor at 0 treasury so only s1 invests.
	db.get_record("sects", "s2")["treasury"] = 0.0
	db.get_record("sects", "s_minor")["treasury"] = 0.0
	money.open_season()
	var tr_before: float = float(s1.treasury)
	WorldMoney._treasury_rule(gd, db, money, {"by_sect": {}}, 1200, 0)
	var books: Dictionary = money.books()
	var chk: Dictionary = money.season_check()
	assert_float(absf(float(chk.gap))).is_less_equal(1e-6)
	var b_gp: float = float(Dictionary(books.burned).get("burn_great_project", 0.0))
	var b_wk: float = float(Dictionary(books.burned).get("works", 0.0))
	assert_float(b_gp).is_equal_approx(1306.0, 1e-6)
	assert_float(b_wk).is_equal_approx(5222.25 - 1306.0, 1e-6)
	assert_float(tr_before - float(s1.treasury)).is_equal_approx(5222.25, 1e-6)
	# 1-season lag (ADR-0008 D4): pending_npc_alloc == 2611 now; pool_lt rises by 2611 when S6 runs!
	var rec_after_tr: Dictionary = GreatProjects.place_record(db, "l1")
	assert_eq(int(rec_after_tr.get("pending_npc_alloc", 0)), 2611, "queued npc_alloc == 2,611")
	assert_eq(int(rec_after_tr.get("pool_lt", 0)), 0, "1-season lag before S6")
	GreatProjects.season_step(gd, db, 1200, 1)
	assert_eq(int(GreatProjects.place_record(db, "l1").get("pool_lt", 0)), 2611, "S6 advances pool_lt by 2,611")
	assert_false(GreatProjects.place_record(db, "l1").has("pending_npc_alloc"), "pending_npc_alloc consumed cleanly")


func test_ac_gp_07_08_player_pledge_cp_standing_cap_save_reload_and_patron_latch() -> void:
	var gd := _make_small_gd()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var sess := GameSession.new(gd, llm, TestFixtures.tree())
	sess.ratings_background = false
	sess.new_game(7, {"mode": "roll", "name": "Hàn Thử", "gender": "male", "origin": "tan_tu"})
	sess.pending_event = {}

	# Grab Year-0 tu_linh_dai_tran at cid 39 (held by lac_ha) and open Stage 5 funding (target_cost = 72,600 for test parity)
	var recs: Array = GreatProjects.sorted_records(sess.db)
	var rec39: Dictionary = recs[5]   # cid 39
	var pid39: String = str(rec39["place_id"])
	var place39: Dictionary = sess.db.get_record("places", pid39)
	var prov39: Dictionary = sess.db.get_record("provinces", str(place39.province_id))
	var holder39: String = GreatProjects.gp_holder(sess.db, place39, prov39, rec39)
	assert_true(holder39 != "", "cid 39 has active sect holder")
	rec39["work_phase"] = GreatProjects.PHASE_FUNDING
	rec39["work_mode"] = GreatProjects.MODE_STAGE
	rec39["target_cost"] = 72600
	rec39["pool_lt"] = 0
	rec39["player_pledged_stage"] = 0
	sess.db.put(GreatProjects.TABLE, rec39)

	# 1) Refusal bounds: < 100 when rem_lt >= 100 and > rem_lt spend 0 LT
	sess.player.linh_thach = 100000
	var r_low: Dictionary = sess.pledge_great_project(pid39, 50)
	assert_false(bool(r_low.ok))
	assert_eq(str(r_low.reason), "below_min_pledge")
	assert_eq(sess.player.linh_thach, 100000, "zero spend on below_min_pledge")
	var r_high: Dictionary = sess.pledge_great_project(pid39, 80000)
	assert_false(bool(r_high.ok))
	assert_eq(str(r_high.reason), "exceeds_remaining")
	assert_eq(sess.player.linh_thach, 100000, "zero spend on exceeds_remaining")

	# 2) Non-member pledge of 10,000 LT at St = 20 -> cp_gain = 0, st_gain = +8.0 (St = 28.0), Patron latched
	var sm := SectMembers.new(gd, sess.db)
	sm.record(holder39, sess.player.id)["standing"] = 20.0
	sess.player.sect_id = ""
	var r_nm: Dictionary = sess.pledge_great_project(pid39, 10000)
	assert_true(bool(r_nm.ok), "non-member pledge succeeds: %s" % str(r_nm))
	assert_eq(int(r_nm.cp_gain), 0, "non-member cp_gain == 0")
	assert_float(float(r_nm.st_gain)).is_equal_approx(8.0, 1e-6)
	assert_float(sm.standing(holder39, sess.player.id)).is_equal_approx(28.0, 1e-6)
	assert_true(bool(r_nm.is_patron), "10,000 LT latches Patron")
	assert_eq(int(sess.player.gp_st_raw_used.get(holder39, 0)), 10, "gp_st_raw_used == 10")

	# Save/reload mid-season: gp_st_raw_used == 10 persists and blocks additional standing gain that season!
	var tmp_dir: String = _make_tmp_dir("st_cap")
	var store := SaveStore.new(tmp_dir)
	assert_eq(store.write("cap_slot", sess.to_dict()), OK)
	var llm2 := LlmService.new(gd)
	llm2.enabled = false
	var sess2 := GameSession.new(gd, llm2, TestFixtures.tree())
	sess2.ratings_background = false
	assert_true(bool(sess2.load_dict(store.read("cap_slot")).ok))
	assert_eq(int(sess2.player.gp_st_raw_used.get(holder39, 0)), 10, "standing cap persists across reload")
	# Become member of holder39 and pledge another 10,000 LT -> cp_gain = 5,000, st_gain = 0 (capped this season!)
	sess2.player.sect_id = holder39
	var r_mem: Dictionary = sess2.pledge_great_project(pid39, 10000)
	assert_true(bool(r_mem.ok))
	assert_eq(int(r_mem.cp_gain), 5000, "member cp_gain == 5,000")
	assert_float(float(r_mem.st_gain)).is_equal_approx(0.0, 1e-6)
	assert_eq(SectMembers.new(gd, sess2.db).contribution(holder39, sess2.player.id), 5000)

	# 3) AC-GP-08: 25% stage-share Patron latch (< 10,000 LT), < 100 LT rem_lt = 50 close, & post-completion latch survival
	var w := _make_synth_world()
	var wdb: WorldDB = w.db
	var wp: Character = w.player
	var ld_rec: Dictionary = GreatProjects.make_record("l3", 1003, "v1", "linh_dien", 0, {
		"standing_state": GreatProjects.STANDING_UNBUILT,
		"work_phase": GreatProjects.PHASE_FUNDING,
		"work_mode": GreatProjects.MODE_STAGE,
		"target_cost": 8000,
		"pool_lt": 0,
	})
	wdb.put(GreatProjects.TABLE, ld_rec)
	var p1: Dictionary = GreatProjects.pledge_player(w.gd, wdb, wp, "l3", 2000, 100, 1200, 0)
	assert_true(bool(p1.ok))
	assert_true(bool(p1.is_patron), "2,000 LT (25% of 8,000) latches Patron even though < 10,000 LT")
	assert_true(bool(GreatProjects.place_record(wdb, "l3")["patron_ids"].get(wp.id, false)))
	# Advance pool to 7,950 (rem_lt = 50 < 100) and close with 50 LT
	GreatProjects.place_record(wdb, "l3")["pool_lt"] = 7950
	var p2: Dictionary = GreatProjects.pledge_player(w.gd, wdb, wp, "l3", 50, 100, 1200, 0)
	assert_true(bool(p2.ok), "rem_lt = 50 < 100 closes cleanly")
	assert_true(bool(p2.started_building))
	var ld_b: Dictionary = GreatProjects.place_record(wdb, "l3")
	assert_eq(str(ld_b.work_phase), GreatProjects.PHASE_BUILDING)
	assert_eq(int(ld_b.seasons_left), 2, "linh_dien Stage 1 build_seasons == 2")
	# Tick 2 S6 seasons -> Stage 1 finishes, player_pledged_stage resets to 0, patron_ids remains latched!
	GreatProjects.season_step(w.gd, wdb, 1200, 1)
	assert_eq(int(GreatProjects.place_record(wdb, "l3").stage), 0)
	GreatProjects.season_step(w.gd, wdb, 1200, 2)
	var ld_done: Dictionary = GreatProjects.place_record(wdb, "l3")
	assert_eq(int(ld_done.stage), 1, "Stage 1 complete")
	assert_eq(str(ld_done.standing_state), GreatProjects.STANDING_INTACT)
	assert_eq(str(ld_done.work_phase), GreatProjects.PHASE_IDLE)
	assert_eq(int(ld_done.player_pledged_stage), 0, "player_pledged_stage cleared on completion")
	assert_true(bool(ld_done["patron_ids"].get(wp.id, false)), "AC-GP-08: latched patron_ids survives completion permanently!")


# --- AC-3: F5 Four-Gate Access, Auto-Pause, Priority-4 Upkeep, Decay, Setbacks, Conquest & Phase-2 ---

func test_ac_gp_13_access_gates_and_continuous_auto_pause() -> void:
	var w := _make_synth_world()
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var p: Character = w.player
	var sm := SectMembers.new(gd, db)
	var money := MoneyLedger.new(db, p)

	# Completed tang_kinh_cac at minor seat l2 (holder s_minor, overlord s1), fee_base = 25
	var tkc: Dictionary = GreatProjects.make_record("l2", 1002, "v_minor", "tang_kinh_cac", 3, {
		"standing_state": GreatProjects.STANDING_INTACT,
	})
	db.put(GreatProjects.TABLE, tkc)
	p.realm_index = 2   # Core Formation -> scale 30
	p.location_id = "l2"

	# Gate 3: Member of holder -> 0; member of overlord s1 -> 0
	p.sect_id = "s_minor"
	var a_mem: Dictionary = GreatProjects.access_check(gd, db, p, "l2")
	assert_true(bool(a_mem.ok) and int(a_mem.fee) == 0 and str(a_mem.access_tier) == "member")
	p.sect_id = "s1"
	var a_lord: Dictionary = GreatProjects.access_check(gd, db, p, "l2")
	assert_true(bool(a_lord.ok) and int(a_lord.fee) == 0 and str(a_lord.access_tier) == "member")

	# Gate 3 vs Gate 4: non-member Patron bypasses O = 0 (Closed), non-Patron refused sect_closed
	p.sect_id = ""
	db.get_record("sects", "s_minor")["dials"]["openness"] = 0
	sm.record("s_minor", p.id)["standing"] = 0.0
	var a_closed: Dictionary = GreatProjects.access_check(gd, db, p, "l2")
	assert_false(bool(a_closed.ok))
	assert_eq(str(a_closed.reason), "sect_closed")
	tkc["patron_ids"][p.id] = true
	var a_pat_closed: Dictionary = GreatProjects.access_check(gd, db, p, "l2")
	assert_true(bool(a_pat_closed.ok) and int(a_pat_closed.fee) == 0 and str(a_pat_closed.access_tier) == "patron")

	# Gate 2 overrides Gate 3 Patron: St = -30 OR at war -> hostile_or_war
	sm.record("s_minor", p.id)["standing"] = -30.0
	var a_hostile: Dictionary = GreatProjects.access_check(gd, db, p, "l2")
	assert_false(bool(a_hostile.ok))
	assert_eq(str(a_hostile.reason), "hostile_or_war")
	sm.record("s_minor", p.id)["standing"] = 50.0
	p.sect_id = "s2"
	db.get_record("sects", "s_minor")["wars"] = ["s2"]
	var a_war: Dictionary = GreatProjects.access_check(gd, db, p, "l2")
	assert_false(bool(a_war.ok))
	assert_eq(str(a_war.reason), "hostile_or_war")
	db.get_record("sects", "s_minor")["wars"] = []
	p.sect_id = ""
	tkc["patron_ids"].erase(p.id)

	# Gate 4 outsider exact numbers (Core Formation, tang_kinh_cac fee_base = 25)
	db.get_record("sects", "s_minor")["dials"]["openness"] = 2
	sm.record("s_minor", p.id)["standing"] = 0.0
	assert_eq(int(GreatProjects.access_check(gd, db, p, "l2").fee), 1125, "O=2 St=0 -> 1,125")
	sm.record("s_minor", p.id)["standing"] = 50.0
	assert_eq(int(GreatProjects.access_check(gd, db, p, "l2").fee), 563, "O=2 St=50 -> 563")
	sm.record("s_minor", p.id)["standing"] = 75.0
	assert_eq(int(GreatProjects.access_check(gd, db, p, "l2").fee), 0, "O=2 St=75 -> 0 (Honored)")
	db.get_record("sects", "s_minor")["dials"]["openness"] = 1
	sm.record("s_minor", p.id)["standing"] = -20.0
	assert_eq(int(GreatProjects.access_check(gd, db, p, "l2").fee), 1560, "O=1 St=-20 -> 1,560")

	# Boundary min & max float checks: QR Friendly O=4 tu_linh_dai_tran -> 8; DT held tinh_that O=1 St=-29.5 -> 47,655
	var tl5: Dictionary = GreatProjects.make_record("l1", 1001, "v1", "tu_linh_dai_tran", 5, {"standing_state": GreatProjects.STANDING_INTACT})
	db.put(GreatProjects.TABLE, tl5)
	db.get_record("sects", "s1")["dials"]["openness"] = 4
	sm.record("s1", p.id)["standing"] = 40.0
	p.realm_index = 0
	assert_eq(int(GreatProjects.access_check(gd, db, p, "l1").fee), 8, "QR Friendly O=4 tu_linh_dai_tran -> 8 LT")

	var tt2: Dictionary = GreatProjects.make_record("l4", 1004, "v2", "tinh_that", 2, {"standing_state": GreatProjects.STANDING_INTACT})
	db.put(GreatProjects.TABLE, tt2)
	db.get_record("sects", "s2")["dials"]["openness"] = 1
	sm.record("s2", p.id)["standing"] = -29.5
	p.realm_index = 4
	var dt_fee: int = int(GreatProjects.access_check(gd, db, p, "l4").fee)
	assert_eq(dt_fee, 47655, "DT held tinh_that O=1 St=-29.5 -> 47,655 LT")
	assert_true(dt_fee <= 47700, "strictly <= 47,700 ceiling")

	# Conserved great_project_fee transfer & zero-debt auto-pause on all 5 triggers
	p.realm_index = 2
	db.get_record("sects", "s_minor")["dials"]["openness"] = 2
	sm.record("s_minor", p.id)["standing"] = 0.0
	p.location_id = "l2"
	p.linh_thach = 5000
	money.open_season()
	var s_tr_before: float = float(db.get_record("sects", "s_minor").treasury)
	var t_on: Dictionary = GreatProjects.toggle_player_access(gd, db, p, "l2", true, 10)
	assert_true(bool(t_on.ok) and int(t_on.fee) == 1125)
	assert_eq(p.linh_thach, 3875)
	assert_float(float(db.get_record("sects", "s_minor").treasury) - s_tr_before).is_equal_approx(1125.0, 1e-6)
	assert_float(absf(float(money.season_check().gap))).is_less_equal(1e-6)

	# Trigger 1: departure auto-pauses with zero debt
	p.location_id = "l1"
	var n1: Array = GreatProjects.bill_player_access_toggles(gd, db, p, 11, false)
	assert_false(p.gp_access_toggles.has("l2"), "auto-paused on departure")
	assert_eq(p.linh_thach, 3875, "zero debt on departure")
	assert_false(n1.is_empty())

	# Trigger 2: shortfall auto-pauses with zero debt
	p.location_id = "l2"
	p.gp_access_toggles["l2"] = 11
	p.linh_thach = 100
	GreatProjects.bill_player_access_toggles(gd, db, p, 12, false)
	assert_false(p.gp_access_toggles.has("l2"), "auto-paused on shortfall")
	assert_eq(p.linh_thach, 100, "zero debt on shortfall")

	# Trigger 3: O == 0 auto-pauses
	p.linh_thach = 5000
	p.gp_access_toggles["l2"] = 12
	db.get_record("sects", "s_minor")["dials"]["openness"] = 0
	GreatProjects.bill_player_access_toggles(gd, db, p, 13, false)
	assert_false(p.gp_access_toggles.has("l2"), "auto-paused on O == 0")
	assert_eq(p.linh_thach, 5000)

	# Trigger 4: hostility auto-pauses
	db.get_record("sects", "s_minor")["dials"]["openness"] = 2
	p.gp_access_toggles["l2"] = 13
	sm.record("s_minor", p.id)["standing"] = -35.0
	GreatProjects.bill_player_access_toggles(gd, db, p, 14, false)
	assert_false(p.gp_access_toggles.has("l2"), "auto-paused on hostility")

	# Trigger 5: damaged below N_k auto-pauses
	sm.record("s_minor", p.id)["standing"] = 0.0
	p.gp_access_toggles["l2"] = 14
	tkc["standing_state"] = GreatProjects.STANDING_DAMAGED
	tkc["damaged_stage"] = 3
	GreatProjects.bill_player_access_toggles(gd, db, p, 15, false)
	assert_false(p.gp_access_toggles.has("l2"), "auto-paused on damaged below N_k")
	assert_eq(p.linh_thach, 5000, "zero debt across all auto-pause triggers")


func test_ac_gp_16_26_priority4_upkeep_unpaid_recovery_and_decay_retargeting() -> void:
	var w := _make_synth_world()
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var money := MoneyLedger.new(db)

	# Add an ordinary upkept building in v1 (priority 1 logistics) AND an Upkept Stage-2 tu_linh_dai_tran (priority 4)
	var v1: Dictionary = db.get_record("provinces", "v1")
	var road_b: Dictionary = ProvinceBuildings.make(v1, "road", 2)
	v1["buildings"] = [road_b]
	ProvinceBuildings.invalidate_bills(db)
	var pb_up: float = ProvinceBuildings.upkeep_of(gd, db, v1, road_b)
	assert_true(pb_up > 0.0, "ordinary upkept building has > 0 upkeep")

	var gp: Dictionary = GreatProjects.make_record("l1", 1001, "v1", "tu_linh_dai_tran", 2, {
		"standing_state": GreatProjects.STANDING_INTACT,
		"work_phase": GreatProjects.PHASE_FUNDING,
		"work_mode": GreatProjects.MODE_STAGE,
		"target_cost": 72600,
		"pool_lt": 25000,
		"player_pledged_stage": 10000,
	})
	db.put(GreatProjects.TABLE, gp)
	var gp_up: int = GreatProjects.upkeep_season(gd, "tu_linh_dai_tran", 2, 0)
	var gp_cash: int = int(GreatProjects.split_cash_kind(gp_up, 0.5).cash)
	assert_true(gp_cash > 0)

	# Give s1 EXACTLY enough cash to pay ordinary building cash, but NOT the priority-4 Great Project!
	var s1: Dictionary = db.get_record("sects", "s1")
	s1["treasury"] = pb_up * 0.5 + 1.0
	db.get_record("sects", "s2")["treasury"] = 0.0
	db.get_record("sects", "s_minor")["treasury"] = 0.0
	money.open_season()
	SectWorks.upkeep(gd, db, money)
	assert_float(absf(float(money.season_check().gap))).is_less_equal(1e-6)
	ProvinceBuildings.season(gd, db, v1)
	GreatProjects.season_step(gd, db, 1200, 0)

	assert_eq(str(road_b.state), "active", "AC-GP-16: ordinary buildings (0..3) paid first and stay active")
	assert_eq(str(gp.standing_state), GreatProjects.STANDING_UNPAID, "AC-GP-16: priority-4 Great Project enters unpaid")
	assert_eq(GreatProjects.effective_stage(gp), 0, "unpaid effective_stage == 0")
	assert_eq(int(gp.unpaid_seasons), 1)
	assert_eq(int(gp.pool_lt), 25000, "AC-GP-26: pool_lt preserved while unpaid")

	# Miss 2 more seasons (total 3), then pay on Season 4 -> restores intact & resets unpaid_seasons = 0!
	for si in [1, 2]:
		s1["treasury"] = pb_up * 0.5
		SectWorks.upkeep(gd, db, money)
		GreatProjects.season_step(gd, db, 1200, si)
	assert_eq(int(gp.unpaid_seasons), 3)
	s1["treasury"] = pb_up * 0.5 + float(gp_cash) + 100.0
	SectWorks.upkeep(gd, db, money)
	GreatProjects.season_step(gd, db, 1200, 3)
	assert_eq(str(gp.standing_state), GreatProjects.STANDING_INTACT, "paying on season 3+1 restores intact")
	assert_eq(int(gp.unpaid_seasons), 0, "unpaid_seasons reset to 0")

	# Now miss 4 consecutive seasons with player_pledged_stage > 0 -> decays Stage 2 -> 1, retargets Stage 2 keeping pool_lt!
	for si in 4:
		s1["treasury"] = pb_up * 0.5
		SectWorks.upkeep(gd, db, money)
		GreatProjects.season_step(gd, db, 1201, si)
	assert_eq(int(gp.stage), 1, "AC-GP-26: 4 consecutive unpaid seasons decays Stage 2 -> 1")
	assert_eq(int(gp.unpaid_seasons), 0, "unpaid_seasons reset after decay")
	assert_eq(str(gp.work_mode), GreatProjects.MODE_STAGE)
	assert_eq(int(gp.target_cost), 33000, "retargeted to Stage 2 F1 cost (33,000 LT)")
	assert_eq(int(gp.pool_lt), 25000, "player-pledged pool_lt preserved across decay retarget")
	assert_eq(str(gp.work_phase), GreatProjects.PHASE_FUNDING)

	# Now test pure-NPC pool (player_pledged_stage == 0) decaying after 4 unpaid seasons -> cancels cleanly!
	gp["stage"] = 2
	gp["standing_state"] = GreatProjects.STANDING_INTACT
	gp["work_phase"] = GreatProjects.PHASE_FUNDING
	gp["work_mode"] = GreatProjects.MODE_STAGE
	gp["target_cost"] = 72600
	gp["pool_lt"] = 18000
	gp["player_pledged_stage"] = 0
	for si in 4:
		s1["treasury"] = pb_up * 0.5
		SectWorks.upkeep(gd, db, money)
		GreatProjects.season_step(gd, db, 1202, si)
	assert_eq(int(gp.stage), 1)
	assert_eq(str(gp.work_phase), GreatProjects.PHASE_IDLE, "AC-GP-26: pure-NPC pool cancels on decay")
	assert_eq(int(gp.pool_lt), 0, "pure-NPC pool forfeited with zero refund")


func test_ac_gp_17_27_18_setbacks_double_setback_and_conquest_survival() -> void:
	var w := _make_synth_world()
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var money := MoneyLedger.new(db)

	# AC-GP-17: wall_lvl = 2 + intact completed ho_thanh_dai_tran R=0 in v_minor -> p_setback == 0.1905
	var vm: Dictionary = db.get_record("provinces", "v_minor")
	vm["buildings"] = [ProvinceBuildings.make(vm, "warding_wall", 2)]
	var ward_gp: Dictionary = GreatProjects.make_record("l_ward", 1099, "v_minor", "ho_thanh_dai_tran", 4, {
		"standing_state": GreatProjects.STANDING_INTACT,
	})
	db.put("places", {"id": "l_ward", "continent_id": 1099, "province_id": "v_minor", "region_id": "r1", "kind": "city"})
	db.put(GreatProjects.TABLE, ward_gp)

	var tkc: Dictionary = GreatProjects.make_record("l2", 1002, "v_minor", "tang_kinh_cac", 3, {
		"standing_state": GreatProjects.STANDING_INTACT,
	})
	db.put(GreatProjects.TABLE, tkc)

	# Injected roll 0.190 < 0.1905 hits Permanent Stage 3 -> damaged_stage = 3, effective = 2
	assert_true(GreatProjects.roll_setback(gd, db, tkc, "conquest", 1200, 0, 0.190))
	assert_eq(str(tkc.standing_state), GreatProjects.STANDING_DAMAGED)
	assert_eq(int(tkc.damaged_stage), 3)
	assert_eq(GreatProjects.effective_stage(tkc), 2)
	var fl_m: int = GreatProjects.free_level_for(gd, db, db.get_record("places", "l2"), vm, tkc)
	assert_eq(GreatProjects.repair_cost(gd, "tang_kinh_cac", 3, fl_m), 36300)
	assert_eq(GreatProjects.repair_seasons(gd, "tang_kinh_cac", 3), 2)

	# AC-GP-27 (a): Double setback on Stage-3 damaged with player-pledged repair pool -> stage 2, damaged_stage 2, retargets Stage 2 repair!
	tkc["work_phase"] = GreatProjects.PHASE_FUNDING
	tkc["work_mode"] = GreatProjects.MODE_REPAIR
	tkc["target_cost"] = 36300
	tkc["pool_lt"] = 10000
	tkc["player_pledged_stage"] = 5000
	GreatProjects.apply_setback(gd, db, tkc, "beast_tide", 1200, 1)
	assert_eq(int(tkc.stage), 2, "double setback drops stage 3 -> 2")
	assert_eq(int(tkc.damaged_stage), 2, "damaged_stage shifts to 2")
	assert_eq(GreatProjects.effective_stage(tkc), 1, "effective_stage == 1")
	assert_eq(str(tkc.work_mode), GreatProjects.MODE_REPAIR)
	assert_eq(int(tkc.target_cost), GreatProjects.repair_cost(gd, "tang_kinh_cac", 2, fl_m), "retargeted to Stage 2 repair cost")
	assert_eq(int(tkc.pool_lt), 10000, "player-pledged repair pool survives")

	# AC-GP-27 (b): Double setback with pure-NPC repair pool -> cancels pool cleanly
	tkc["stage"] = 3
	tkc["damaged_stage"] = 3
	tkc["standing_state"] = GreatProjects.STANDING_DAMAGED
	tkc["work_phase"] = GreatProjects.PHASE_FUNDING
	tkc["work_mode"] = GreatProjects.MODE_REPAIR
	tkc["target_cost"] = 36300
	tkc["pool_lt"] = 12000
	tkc["player_pledged_stage"] = 0
	GreatProjects.apply_setback(gd, db, tkc, "beast_tide", 1200, 2)
	assert_eq(int(tkc.stage), 2)
	assert_eq(str(tkc.work_phase), GreatProjects.PHASE_IDLE, "pure-NPC repair pool cancels")
	assert_eq(int(tkc.pool_lt), 0)

	# AC-GP-27 (c): Stage-1 damaged struck by second setback -> collapses cleanly to unbuilt
	tkc["stage"] = 1
	tkc["damaged_stage"] = 1
	tkc["standing_state"] = GreatProjects.STANDING_DAMAGED
	GreatProjects.apply_setback(gd, db, tkc, "conquest", 1200, 3)
	assert_eq(str(tkc.standing_state), GreatProjects.STANDING_UNBUILT)
	assert_eq(int(tkc.stage), 0)
	assert_eq(int(tkc.damaged_stage), 0)

	# AC-GP-18: Conquest pool survival (player_pledged_stage > 0 survives; == 0 forfeits with zero refund)
	var gp_p: Dictionary = GreatProjects.make_record("l1", 1001, "v1", "tu_linh_dai_tran", 2, {
		"standing_state": GreatProjects.STANDING_INTACT,
		"work_phase": GreatProjects.PHASE_FUNDING,
		"work_mode": GreatProjects.MODE_STAGE,
		"target_cost": 72600,
		"pool_lt": 20000,
		"player_pledged_stage": 5000,
		"patron_ids": {"p_player": true},
	})
	var gp_npc: Dictionary = GreatProjects.make_record("l3", 1003, "v1", "linh_dien", 1, {
		"standing_state": GreatProjects.STANDING_INTACT,
		"work_phase": GreatProjects.PHASE_FUNDING,
		"work_mode": GreatProjects.MODE_STAGE,
		"target_cost": 17600,
		"pool_lt": 20000,
		"player_pledged_stage": 0,
	})
	db.put(GreatProjects.TABLE, gp_p)
	db.put(GreatProjects.TABLE, gp_npc)
	money.open_season()
	MapChange.transfer(db, "r1", "s2", 1201, 0, "chiến thắng")
	assert_float(absf(float(money.season_check().gap))).is_less_equal(1e-6)
	assert_eq(int(gp_p.pool_lt), 20000, "AC-GP-18: player-pledged pool survives conquest intact")
	assert_eq(str(gp_p.work_phase), GreatProjects.PHASE_FUNDING)
	assert_true(bool(gp_p["patron_ids"].get("p_player", false)), "latched patron_ids stays with the land")
	assert_eq(str(gp_npc.work_phase), GreatProjects.PHASE_IDLE, "AC-GP-18: pure-NPC pool cancels on conquest")
	assert_eq(int(gp_npc.pool_lt), 0, "pure-NPC pool forfeited with zero refunded minting")
	assert_eq(int(gp_npc.stage), 1, "completed prior stages stay intact")


func test_ac_gp_19_phase2_own_ground_grade_drop_parity_and_session_locks() -> void:
	var gd := _make_small_gd()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var sess := GameSession.new(gd, llm, TestFixtures.tree())
	sess.ratings_background = false
	sess.new_game(7, {"mode": "roll", "name": "Động Chủ", "gender": "male", "origin": "tan_tu"})
	sess.pending_event = {}

	# Create a synthetic sacred peak place owned by player as self-built Cave Abode
	var peak_id: String = "l_phase2_peak"
	sess.db.put("provinces", {
		"id": "v_p2", "name": "Thanh Phong", "region_id": "", "kind": "wilderness",
		"places": [peak_id], "neighbours": [], "buildings": [], "slots": 1,
		"river_tiles": 0, "coast": false, "land": {"high_mountain": 1.0}, "elev_max": 2800.0,
	})
	sess.db.put("places", {
		"id": peak_id, "continent_id": 9901, "province_id": "v_p2", "region_id": "",
		"name": "Bạch Vân Phong", "kind": "peak", "sect_id": "", "holder": "",
		"density": 1.6, "elevation_km": 2.6, "biome": "high mountain", "famous": true,
		"tile": [25, 25],
		"qi": {
			"land_density": 1.6, "shares": {"tho": 50.0, "kim": 50.0}, "variants": {},
			"abode": {"owner": sess.player.id, "grade": 3, "unpaid": 0, "pending": 0, "state": "open", "order": [], "dormant": []},
		},
	})
	sess.player.home_id = peak_id
	sess.player.location_id = peak_id
	sess.player.linh_thach = 100000
	sess.sync_player()

	# 1) Look-only lock blocks all 4 actions when pending_event is active
	sess.pending_event = {"id": "ev_lock", "title": "Blocker"}
	assert_eq(str(sess.commission_own_great_project("tinh_that").reason), "event_waiting")
	assert_eq(str(sess.pledge_great_project(peak_id, 1000).reason), "event_waiting")
	assert_eq(str(sess.start_great_project_work(peak_id, "stage", "tinh_that").reason), "event_waiting")
	assert_eq(str(sess.toggle_great_project_access(peak_id, true).reason), "event_waiting")
	sess.pending_event = {}

	# 2) Grade-3 abode (< 4) without founded sect is refused with abode_requirements_not_met
	var r_g3: Dictionary = sess.commission_own_great_project("tinh_that")
	assert_false(bool(r_g3.ok))
	assert_eq(str(r_g3.reason), "abode_requirements_not_met")

	# 3) Grade-4 abode with density < 1.5 is refused
	var peak_p: Dictionary = sess.db.get_record("places", peak_id)
	peak_p.qi.abode["grade"] = 4
	peak_p["density"] = 1.2
	var r_dlow: Dictionary = sess.commission_own_great_project("tinh_that")
	assert_false(bool(r_dlow.ok))
	assert_eq(str(r_dlow.reason), "abode_requirements_not_met")

	# 4) Away lock blocks commissioning when location_id != home_id
	peak_p["density"] = 1.6
	sess.player.location_id = "l_other"
	var r_away: Dictionary = sess.commission_own_great_project("tinh_that")
	assert_false(bool(r_away.ok))
	assert_eq(str(r_away.reason), "away")

	# 5) Grade-4 + density >= 1.5 at home succeeds: gp_holder == "player:" + id, free_lvl = 6, cost = 10,000 LT
	sess.player.location_id = peak_id
	var r_ok: Dictionary = sess.commission_own_great_project("tinh_that")
	assert_true(bool(r_ok.ok), "Phase-2 commission succeeds: %s" % str(r_ok))
	assert_eq(str(r_ok.holder_id), "player:" + sess.player.id)
	assert_eq(int(r_ok.free_level), 6, "free_lvl = 4 + 2 = 6")
	assert_eq(int(r_ok.target_cost), 10000, "tinh_that Stage 1 cost == 10,000 LT")

	# Verify chronicle event emitted with text_key & holder_kind == "player"
	var evs: Array = sess.db.all("events")
	var found_ev: Dictionary = {}
	for ev in evs:
		if str(ev.get("type", "")) == "great_project_founded" and str(ev.get("data", {}).get("place_id", "")) == peak_id:
			found_ev = ev
			break
	assert_false(found_ev.is_empty(), "great_project_founded chronicle event logged")
	assert_eq(str(found_ev.get("text_key", "")), "history.great_project_founded")
	assert_eq(str(found_ev.get("text_params", {}).get("holder_kind", "")), "player")

	# Pledge full 10,000 LT and finish Stage 1 over 2 S6 ticks
	var pl_res: Dictionary = sess.pledge_great_project(peak_id, 10000)
	assert_true(bool(pl_res.ok) and bool(pl_res.started_building))
	assert_eq(sess.player.linh_thach, 90000)
	GreatProjects.season_step(gd, sess.db, sess.year, 0)
	GreatProjects.season_step(gd, sess.db, sess.year, 1)
	var rec_s1: Dictionary = GreatProjects.place_record(sess.db, peak_id)
	assert_eq(int(rec_s1.stage), 1)
	assert_eq(str(rec_s1.standing_state), GreatProjects.STANDING_INTACT)

	# 6) Rule 12 Grade-Drop Parity: abode fades Grade 4 -> 3 while Stage-1 monument stands
	peak_p.qi.abode["grade"] = 3
	assert_eq(str(rec_s1.standing_state), GreatProjects.STANDING_INTACT, "standing monument stays intact")
	assert_eq(GreatProjects.effective_stage(rec_s1), 1, "full effects retained")
	# Stage 2 via canonical 3-arg start_great_project_work prices off lowered free_lvl = 3 + 2 = 5!
	var r_s2: Dictionary = sess.start_great_project_work(peak_id, "stage", "tinh_that")
	assert_true(bool(r_s2.ok), "existing monument can start Stage 2 after grade drop: %s" % str(r_s2))
	assert_eq(int(r_s2.free_level), 5, "free_lvl lowered to 3 + 2 = 5")
	assert_eq(int(r_s2.target_cost), 22000, "Stage 2 cost at free_lvl 5 == 22,000 LT")
	# Commissioning a NEW Stage-1 monument while at Grade 3 is still blocked!
	var peak2: String = "l_phase2_peak2"
	sess.db.put("places", {
		"id": peak2, "continent_id": 9902, "province_id": "v_p2", "region_id": "",
		"name": "Hàn Sơn Phong", "kind": "peak", "sect_id": "", "holder": "",
		"density": 1.6, "elevation_km": 2.6, "biome": "high mountain", "famous": true,
		"tile": [26, 25],
		"qi": {"land_density": 1.6, "shares": {"tho": 50.0}, "variants": {},
			"abode": {"owner": sess.player.id, "grade": 3, "unpaid": 0, "pending": 0, "state": "open", "order": [], "dormant": []}},
	})
	sess.player.home_id = peak2
	sess.player.location_id = peak2
	assert_eq(str(sess.commission_own_great_project("tinh_that").reason), "abode_requirements_not_met")


# --- AC-4: 200-Season Randomized Formula H Conservation Property Test (AC-GP-15) ----------

func test_ac_gp_15_200_season_randomized_formula_h_conservation_property() -> void:
	var w := _make_synth_world()
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var p: Character = w.player
	var money := MoneyLedger.new(db, p)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261202

	# Set up 3 Great Projects across s1, s_minor, and s2 (both Upkept and Permanent)
	var rec1: Dictionary = GreatProjects.make_record("l1", 1001, "v1", "tu_linh_dai_tran", 2, {
		"standing_state": GreatProjects.STANDING_INTACT,
		"work_phase": GreatProjects.PHASE_FUNDING,
		"work_mode": GreatProjects.MODE_STAGE,
		"target_cost": 72600,
	})
	var rec2: Dictionary = GreatProjects.make_record("l2", 1002, "v_minor", "tang_kinh_cac", 3, {
		"standing_state": GreatProjects.STANDING_INTACT,
	})
	var rec3: Dictionary = GreatProjects.make_record("l3", 1003, "v1", "dan_lo", 1, {
		"standing_state": GreatProjects.STANDING_INTACT,
	})
	db.put(GreatProjects.TABLE, rec1)
	db.put(GreatProjects.TABLE, rec2)
	db.put(GreatProjects.TABLE, rec3)
	db.put(MoneyLedger.TABLE, {"id": "m_stipends", "by_sect": {}})

	var v1: Dictionary = db.get_record("provinces", "v1")
	v1["buildings"] = [ProvinceBuildings.make(v1, "road", 2)]
	ProvinceBuildings.invalidate_bills(db)

	var total_pledges: int = 0
	var total_fees: int = 0
	var total_conquests: int = 0
	var total_npc_allocs: int = 0

	for season_n in range(200):
		var yr: int = 1200 + (season_n / 4)
		var si: int = season_n % 4
		money.open_season()

		# 1) Mint random mine income into sects (keeps economy alive, sometimes cash-pinched!)
		for sid in ["s1", "s2", "s_minor"]:
			var mint_amt: float = float(rng.randi_range(0, 25000)) if rng.randf() < 0.7 else float(rng.randi_range(0, 600))
			if mint_amt > 0.0:
				money.mint("sect:" + sid, mint_amt, "mine")

		# 2) Top up player purse occasionally (outside M via direct purse grant — wait: must stay outside M!)
		if p.linh_thach < 20000:
			p.linh_thach += 50000

		# 3) Run priority-4 SectWorks.upkeep (both solvent & cash-short seasons)
		for s in db.all("sects"):
			s["cash_costs"] = 0.0
		SectWorks.upkeep(gd, db, money)

		# 4) Run WorldMoney._treasury_rule (both full-cash and pinched-cash seasons)
		var pre_gp_burn: float = float(Dictionary(money.books().burned).get("burn_great_project", 0.0))
		WorldMoney._treasury_rule(gd, db, money, {"by_sect": {}}, yr, si)
		var post_gp_burn: float = float(Dictionary(money.books().burned).get("burn_great_project", 0.0))
		if post_gp_burn > pre_gp_burn:
			total_npc_allocs += 1

		# 5) Random player pledge into l1 if currently funding
		var cur_l1: Dictionary = GreatProjects.place_record(db, "l1")
		if str(cur_l1.get("work_phase", "")) == GreatProjects.PHASE_FUNDING and rng.randf() < 0.45:
			var rem: int = maxi(0, int(cur_l1.target_cost) - int(cur_l1.pool_lt))
			if rem > 0:
				var min_p: int = mini(rem, 100)
				var amt: int = rng.randi_range(min_p, mini(rem, 5000))
				var pr: Dictionary = GreatProjects.pledge_player(gd, db, p, "l1", amt, season_n, yr, si)
				if bool(pr.ok):
					total_pledges += 1

		# 6) Random outsider great_project_fee transfer at l2 (tang_kinh_cac)
		if rng.randf() < 0.5:
			p.location_id = "l2"
			p.sect_id = ""
			var acc: Dictionary = GreatProjects.access_check(gd, db, p, "l2")
			if bool(acc.ok) and int(acc.fee) > 0 and p.linh_thach >= int(acc.fee):
				MoneyLedger.player_pay(db, p, "sect:" + str(acc.holder_id), int(acc.fee), "great_project_fee")
				total_fees += 1

		# 7) Random war conquest toggling r1 holder between s1 and s2 (forfeiting NPC-only pools cleanly)
		if rng.randf() < 0.10:
			var reg1: Dictionary = db.get_record("regions", "r1")
			var new_h: String = "s2" if str(reg1.holder) == "s1" else "s1"
			MapChange.transfer(db, "r1", new_h, yr, si, "chiến thắng")
			total_conquests += 1

		# 8) Sparse S6 tick
		GreatProjects.season_step(gd, db, yr, si)

		# Re-open l1 stage/refinement occasionally when idle so pool activity spans all 200 seasons
		cur_l1 = GreatProjects.place_record(db, "l1")
		if str(cur_l1.get("work_phase", "")) == GreatProjects.PHASE_IDLE and str(cur_l1.get("standing_state", "")) == GreatProjects.STANDING_INTACT and not GreatProjects.has_active_work_in_province(db, "v1"):
			var stg1: int = int(cur_l1.stage)
			var n1: int = GreatProjects.stage_count(gd, "tu_linh_dai_tran")
			cur_l1["work_phase"] = GreatProjects.PHASE_FUNDING
			cur_l1["work_mode"] = GreatProjects.MODE_STAGE if stg1 < n1 else GreatProjects.MODE_REFINEMENT
			var e_nxt: int = (stg1 + 1) if stg1 < n1 else (n1 + int(cur_l1.refinement) + 1)
			cur_l1["target_cost"] = GreatProjects.stage_cost(gd, "tu_linh_dai_tran", e_nxt, 4)
			cur_l1["pool_lt"] = 0
			cur_l1["player_pledged_stage"] = 0

		# STRICT Formula H conservation invariant: |gap| == 0 on EVERY season (200/200)!
		var chk: Dictionary = money.season_check()
		assert_float(absf(float(chk.gap))).is_less_equal(1e-6)
		for s in db.all("sects"):
			assert_true(float(s.get("treasury", 0.0)) >= -1e-9, "season %d: sect %s treasury non-negative" % [season_n, str(s.id)])

	assert_true(total_pledges > 10, "exercised player pledges (%d)" % total_pledges)
	assert_true(total_fees > 10, "exercised outsider fees (%d)" % total_fees)
	assert_true(total_conquests > 3, "exercised conquests (%d)" % total_conquests)
	assert_true(total_npc_allocs > 10, "exercised NPC allocations (%d)" % total_npc_allocs)
