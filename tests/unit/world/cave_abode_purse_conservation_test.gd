extends DaoTestSuite
## Story 005 AC-1: Dirty-purse conservation across CaveAbode.npc_season(), MoneyLedger.check(),
## and WorldDB.flush_all_purses() on both native and GDScript fallback paths, plus multi-season
## WorldTicker S6 + S7 conservation verification.

const _WorldSimBackend := preload("res://src/gameplay/world/world_sim_backend.gd")


func after_test() -> void:
	_WorldSimBackend.force_gdscript = false


func _hermit(id: String, realm: int, stale_purse: float, grade: int = 2) -> Dictionary:
	return {
		"id": id,
		"name": id,
		"alive": true,
		"realm_index": realm,
		"stage": 0,
		"sect_id": "",
		"linh_thach": stale_purse,
		"abode_grade": grade,
		"abode_unpaid": 0,
		"is_player": false,
		"is_beast": false,
	}


func _mark_dirty_purse(db: WorldDB, pid: String, buffered_val: float) -> void:
	db.ensure_person_slots()
	var sl: int = int(db._person_slot[pid])
	var pbuf: PackedFloat64Array = db._purse_buf
	pbuf[sl] = buffered_val
	db._purse_buf = pbuf
	var pdirty: PackedByteArray = db._purse_dirty
	pdirty[sl] = 1
	db._purse_dirty = pdirty
	db._any_purse_dirty = true


func test_npc_season_dirty_purse_conservation_native_and_gdscript() -> void:
	var gd := game_data()
	var burned_by_mode: Array[float] = []
	var h1_after_by_mode: Array[float] = []
	var h2_after_by_mode: Array[float] = []

	for use_gdscript in [false, true]:
		_WorldSimBackend.force_gdscript = use_gdscript
		var db := WorldDB.new()
		db.put("places", {"id": "p_wild", "name": "Wild", "region_id": "r1", "density": 1.0})
		db.put("sects", {"id": "s_g", "kind": "great", "status": "active", "treasury": 1000.0})
		db.put(WorldEconomy.TABLE, {"id": "mk:s_g", "sect_id": "s_g", "regions": ["r1"], "balance": 0.0})
		db.put("people", _hermit("h1", 2, 100.0, 2))
		db.put("people", _hermit("h2", 2, 50.0, 2))
		_mark_dirty_purse(db, "h1", 7500.0)
		_mark_dirty_purse(db, "h2", 200.0)

		var money := MoneyLedger.new(db)
		money.open_season()
		var m_start: float = money.money_in_world()
		assert_near(m_start, 8700.0, 1e-6, "start M includes dirty-buffer purses (1000 + 7500 + 200)")

		var burned: float = CaveAbode.npc_season(gd, db, money, "seed_ca", 7)
		assert_true(burned > 0.0, "hermit abode upkeep/raise burned positive stones")

		db.flush_all_purses()

		var h1_post: float = float(db.get_record("people", "h1").get("linh_thach", -1.0))
		var h2_post: float = float(db.get_record("people", "h2").get("linh_thach", -1.0))
		assert_near(h1_post + h2_post, 7700.0 - burned, 1e-6, "flush_all_purses never reverts burned stones (gdscript=%s)" % str(use_gdscript))
		assert_false(db._any_purse_dirty and db._purse_dirty[int(db._person_slot["h1"])] == 1, "h1 dirty bit cleared")
		assert_false(db._any_purse_dirty and db._purse_dirty[int(db._person_slot["h2"])] == 1, "h2 dirty bit cleared")

		var chk: Dictionary = money.season_check()
		assert_near(float(chk.gap), 0.0, 1e-6, "MoneyLedger conservation gap == 0.0 (gdscript=%s)" % str(use_gdscript))

		burned_by_mode.append(burned)
		h1_after_by_mode.append(h1_post)
		h2_after_by_mode.append(h2_post)

	assert_near(burned_by_mode[0], burned_by_mode[1], 1e-9, "native and GDScript fallback burn identical amounts")
	assert_near(h1_after_by_mode[0], h1_after_by_mode[1], 1e-9, "native and GDScript fallback leave identical h1 purse")
	assert_near(h2_after_by_mode[0], h2_after_by_mode[1], 1e-9, "native and GDScript fallback leave identical h2 purse")


func test_multi_season_world_ticker_s6_s7_dirty_purse_conservation() -> void:
	var base: GameData = game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	var wg: Dictionary = base.file("world_generation").duplicate(true)
	wg["people"]["world_cultivators"] = 24
	wg["people"]["world_cultivators_min"] = 0
	files_copy["world_generation"] = wg
	var rk: Dictionary = base.file("combat_rankings").duplicate(true)
	rk["enabled"] = false
	files_copy["combat_rankings"] = rk
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))

	var r := rng(50501)
	var builder := WorldBuilder.new(gd, TestFixtures.tree())
	var db: WorldDB = builder.generate(r, "50501")
	var ticker := WorldTicker.new(gd, db, BuildGenerator.new(gd, TestFixtures.tree(), db))

	var loose_ids: Array[String] = []
	for p in db.living_raw():
		if str(p.get("sect_id", "")) == "" and not bool(p.get("is_player", false)) and not bool(p.get("is_beast", false)):
			loose_ids.append(str(p.id))
	assert_false(loose_ids.is_empty(), "precondition: generated world has loose hermits")

	var y: int = builder.current_year
	var s: int = 0
	var spy: int = maxi(1, int(gd.cultivation_rules().seasons_per_year))
	for step in 4:
		var target_id: String = ""
		for p in db.living_raw():
			if bool(p.get("alive", true)) and str(p.get("sect_id", "")) == "" and not bool(p.get("is_player", false)) and not bool(p.get("is_beast", false)):
				target_id = str(p.id)
				break
		if target_id != "":
			var cur_rec: Dictionary = db.peek_record("people", target_id)
			_mark_dirty_purse(db, target_id, float(cur_rec.get("linh_thach", 0.0)))

		ticker.tick(r, y, s)
		db.flush_all_purses()
		var chk: Dictionary = MoneyLedger.new(db).season_check()
		assert_near(float(chk.gap), 0.0, 1e-5, "season %d: S6+S7 conservation gap == 0.0" % step)
		s += 1
		if s >= spy:
			s = 0
			y += 1
