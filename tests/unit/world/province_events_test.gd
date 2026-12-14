extends DaoTestSuite
## Provinces Stage 7: province modifiers (rule 12, F4), shocks (blight, raid, beast tide) and the province states
## (States table). Event tests use their own GameData copy with the chance raised, so they touch no shared data.

var _db: WorldDB


func before() -> void:
	super()
	_db = cached_world(4242)


func _gd_with(event: String, chance: float) -> GameData:
	var base := game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	var prov: Dictionary = base.file(Provinces.FILE).duplicate(true)
	for k in prov.events.kinds:
		prov.events.kinds[k]["chance"] = chance if str(k) == event else 0.0
	prov.events["log"] = false
	files_copy[Provinces.FILE] = prov
	var rk: Dictionary = base.file("combat_rankings").duplicate(true)
	rk["enabled"] = false
	files_copy["combat_rankings"] = rk
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	return gd


func test_modifiers_multiply_production_by_kind_f4_example() -> void:
	var v := {"modifiers": [{"stat": "production", "scope": "herb", "kind": "inc", "value": -0.7, "seasons": 4}]}
	assert_near(Provinces.mult_of(v, "production", "herb"), 0.3, 1e-9, "a blight: inc -0.7 on herbs")
	assert_near(Provinces.mult_of(v, "production", "ore"), 1.0, 1e-9, "ore untouched")
	assert_near((400.0 + 150.0 + 120.0) * Provinces.mult_of(v, "production", "herb"), 201.0, 1e-9, "F4's example: 201 during the blight")
	v.modifiers.append({"stat": "production", "scope": "", "kind": "more", "value": 0.5, "seasons": -1})
	assert_near(Provinces.mult_of(v, "production", "herb"), 0.45, 1e-9, "a more on all kinds multiplies: 0.3 x 1.5")


func test_a_blight_strikes_and_cuts_herbs_then_expires() -> void:
	var gd := _gd_with("blight", 1.0)
	var v: Dictionary = _db.all(Provinces.TABLE).filter(func(x): return str(x.kind) == "settlement")[0]
	var keep: Array = Array(v.modifiers).duplicate(true)
	var others: Array = _db.all(Provinces.TABLE).filter(func(x): return x != v)
	var saved_mods := {}
	for x in others:
		saved_mods[str(x.id)] = Array(x.modifiers).duplicate(true)
	Provinces.events(gd, _db, 1201, 0)
	assert_true(Provinces.has_event(v, "blight"), "struck by a blight at chance 1")
	assert_true(Provinces.states(gd, _db, v).has("struck"), "the province shows Struck")
	assert_near(Provinces.mult_of(v, "production", "herb"), 0.3, 1e-9, "herbs at 30 %")
	var gd_off := _gd_with("blight", 0.0)
	for i in 4:
		Provinces.events(gd_off, _db, 1201, i + 1)
	assert_false(Provinces.has_event(v, "blight"), "gone after its 4 seasons")
	v["modifiers"] = keep
	for x in others:
		x["modifiers"] = saved_mods[str(x.id)]


func test_warding_walls_soften_a_raid() -> void:
	var gd := _gd_with("raid", 1.0)
	var v: Dictionary = _db.all(Provinces.TABLE).filter(func(x): return str(x.kind) == "settlement")[0]
	var keep := {"m": Array(v.modifiers).duplicate(true), "b": Array(v.buildings).duplicate(true)}
	v["modifiers"] = []
	v["buildings"] = Array(v.buildings).filter(func(b): return str(b.kind) != "warding_wall")
	Provinces.events(gd, _db, 1201, 0)
	var bare: float = Provinces.mult_of(v, "production", "ore")
	v["modifiers"] = []
	v.buildings.append(ProvinceBuildings.make(v, "warding_wall", 5))
	Provinces.events(gd, _db, 1201, 0)
	var walled: float = Provinces.mult_of(v, "production", "ore")
	v["modifiers"] = keep.m
	v["buildings"] = keep.b
	assert_near(bare, 0.7, 1e-9, "a raid: -30 % on every kind")
	assert_near(walled, 1.0 - 0.3 / 2.0, 1e-9, "walls 5: -30 % / (1 + 0.2 x 5)")


func test_events_are_the_same_for_the_same_seed_and_season() -> void:
	var gd := _gd_with("blight", 0.3)
	var snap := func() -> Array:
		return _db.all(Provinces.TABLE).filter(func(x): return Provinces.has_event(x, "blight")).map(func(x): return str(x.id))
	var keep := {}
	for x in _db.all(Provinces.TABLE):
		keep[str(x.id)] = Array(x.modifiers).duplicate(true)
		x["modifiers"] = []
	Provinces.events(gd, _db, 1210, 2)
	var first: Array = snap.call()
	for x in _db.all(Provinces.TABLE):
		x["modifiers"] = []
	Provinces.events(gd, _db, 1210, 2)
	assert_eq(snap.call(), first, "the same provinces struck again")
	assert_true(first.size() > 50 and first.size() < 400, "about 30 %% of 705 struck (%d)" % first.size())
	for x in _db.all(Provinces.TABLE):
		x["modifiers"] = keep[str(x.id)]


func test_states_name_under_connected_and_normal() -> void:
	var gd := game_data()
	var v: Dictionary = Dictionary(_db.all(Provinces.TABLE).filter(func(x): return str(x.kind) == "settlement")[0]).duplicate(true)
	v["modifiers"] = []
	v["access"] = 0.5
	var st: Array = Provinces.states(gd, _db, v)
	assert_true(st.has("under_connected"), "access 0.5 < 0.7: Under-connected")
	v["access"] = 1.0
	var st2: Array = Provinces.states(gd, _db, v)
	assert_true(st2.has("normal") or st2.has("war_touched"), "otherwise Normal (or War-touched): %s" % str(st2))


func _make_two_province_db(seed_s: String = "synth_prov_seed") -> WorldDB:
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "seed": seed_s})
	db.put("sects", {"id": "s1", "name": "S1", "kind": "great", "status": "active", "wars": []})
	db.put("sects", {"id": "s2", "name": "S2", "kind": "great", "status": "active", "wars": []})
	db.put("regions", {"id": "r1", "name": "R1", "holder": "s1", "places": ["pl1"]})
	db.put("regions", {"id": "r2", "name": "R2", "holder": "s2", "places": ["pl2"]})
	db.put("places", {
		"id": "pl1", "continent_id": 1, "name": "P1", "kind": "city",
		"region_id": "r1", "province_id": "v1", "holder": "s1", "density": 1.0,
		"local": {"pop": 50.0, "pop0": 50.0, "ore": "", "herbs": [], "s_top": 0.0},
	})
	db.put("places", {
		"id": "pl2", "continent_id": 2, "name": "P2", "kind": "town",
		"region_id": "r2", "province_id": "v2", "holder": "s2", "density": 1.0,
		"local": {"pop": 40.0, "ore": "", "herbs": [], "s_top": 0.0},
	})
	db.put(Provinces.TABLE, {
		"id": "v1", "name": "V1", "kind": "settlement", "region_id": "r1",
		"seat_place": "pl1", "seat_kind": "city", "places": ["pl1"],
		"buildings": [], "modifiers": [], "population": 100.0, "p0": 100.0,
		"road_tiles": 2, "river_tiles": 1,
	})
	db.put(Provinces.TABLE, {
		"id": "v2", "name": "V2", "kind": "settlement", "region_id": "r2",
		"seat_place": "pl2", "seat_kind": "town", "places": ["pl2"],
		"buildings": [], "modifiers": [], "population": 100.0, "p0": 100.0,
		"road_tiles": 1, "river_tiles": 0,
	})
	db.put(WorldEconomy.TABLE, {
		"id": WorldEconomy.market_id("s1"), "sect_id": "s1",
		"classes": {"herb1": {"cover": 1.0}, "beast1": {"cover": 1.0}},
	})
	db.put(WorldEconomy.TABLE, {
		"id": WorldEconomy.market_id("s2"), "sect_id": "s2",
		"classes": {"herb1": {"cover": 1.0}, "beast1": {"cover": 1.0}},
	})
	return db


func test_beast_tide_ruin_chance_ruins_non_wall_spares_wall_invalidates_proj_and_enqueues_shock_and_news() -> void:
	var base := game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	var prov_cfg: Dictionary = base.file(Provinces.FILE).duplicate(true)
	for k in prov_cfg.events.kinds:
		prov_cfg.events.kinds[k]["chance"] = 0.0
	prov_cfg.events.kinds["beast_tide"]["chance"] = 1.0
	prov_cfg.events.kinds["beast_tide"]["ruin_chance"] = 1.0
	prov_cfg.events.kinds["beast_tide"]["wall_soften"] = 0.0
	prov_cfg.events["log"] = true
	files_copy[Provinces.FILE] = prov_cfg
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))

	var db := _make_two_province_db("ruin_test_seed")
	var v1: Dictionary = db.get_record(Provinces.TABLE, "v1")
	var wall_b: Dictionary = ProvinceBuildings.make(v1, "warding_wall", 3)
	var field_b: Dictionary = ProvinceBuildings.make(v1, "spirit_fields", 2)
	v1["buildings"] = [wall_b, field_b]
	db.put(Provinces.TABLE, v1)
	# Seed 1 GreatProject so GreatProjects.enqueue_shock is active on this synthetic DB.
	db.put(GreatProjects.TABLE, GreatProjects.make_record("pl1", 1, "v1", "linh_dien", 1, {"standing_state": GreatProjects.STANDING_INTACT}))
	GreatProjects._pending_shocks.erase(db.get_instance_id())
	ProvinceBuildings.proj_done_map(db)["v1"] = "cached_proj_sig"
	var bver_before: int = ProvinceBuildings.bstats_version(db)

	Provinces.events(gd, db, 1205, 0, false)

	assert_eq(str(field_b.get("state", "")), "ruined", "ruin_chance = 1.0 ruins active non-wall building")
	assert_eq(str(wall_b.get("state", "")), "active", "warding_wall is spared by ruination")
	assert_false(ProvinceBuildings.proj_done_map(db).has("v1"), "ProvinceBuildings projection cache invalidated for v1")
	assert_true(ProvinceBuildings.bstats_version(db) > bver_before, "ProvinceBuildings stats version bumped on ruin")

	var shocks: Array = Array(GreatProjects._pending_shocks.get(db.get_instance_id(), []))
	var saw_v1_shock: bool = false
	for sh in shocks:
		if sh is Dictionary and str((sh as Dictionary).get("province_id", "")) == "v1" and str((sh as Dictionary).get("cause", "")) == "beast_tide":
			saw_v1_shock = true
			break
	assert_true(saw_v1_shock, "beast_tide enqueued GreatProjects shock for v1")

	var evs: Array = db.find("events", func(e): return str(e.get("type", "")) == "province_beast_tide" and str(Dictionary(e.get("data", {})).get("province_id", "")) == "v1")
	assert_eq(evs.size(), 1, "beast_tide logged 1 news event for v1")
	var ev_data: Dictionary = Dictionary((evs[0] as Dictionary).get("data", {}))
	assert_true(bool(ev_data.get("newsworthy", false)), "province event marked newsworthy")
	assert_eq(str(ev_data.get("text_key", "")), "history.province_beast_tide")


func test_trusted_mod_flags_matches_untrusted_bit_identically_across_five_seasons() -> void:
	var base := game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	var prov_cfg: Dictionary = base.file(Provinces.FILE).duplicate(true)
	prov_cfg.events.kinds["blight"]["chance"] = 0.55
	prov_cfg.events.kinds["raid"]["chance"] = 0.45
	prov_cfg.events.kinds["beast_tide"]["chance"] = 0.35
	prov_cfg.events["log"] = false
	files_copy[Provinces.FILE] = prov_cfg
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))

	var db_trusted := _make_two_province_db("parity_seed_5s")
	var db_untrusted := _make_two_province_db("parity_seed_5s")
	for db_i in [db_trusted, db_untrusted]:
		var pv1: Dictionary = (db_i as WorldDB).get_record(Provinces.TABLE, "v1")
		pv1["modifiers"] = [
			{"stat": "production", "scope": "herb", "kind": "inc", "value": -0.7, "seasons": 3, "event": "blight", "source": "init"},
			{"stat": "production", "scope": "", "kind": "more", "value": 0.25, "seasons": -1, "event": "perm_boon", "source": "perm"},
		]
		var pv2: Dictionary = (db_i as WorldDB).get_record(Provinces.TABLE, "v2")
		pv2["modifiers"] = [
			{"stat": "production", "scope": "", "kind": "inc", "value": -0.3, "seasons": 1, "event": "raid", "source": "init"},
		]

	for step in 5:
		var yr: int = 1210 + step / 4
		var sn: int = step % 4
		Provinces.events(gd, db_trusted, yr, sn, true)
		Provinces.events(gd, db_untrusted, yr, sn, false)
		for vid in ["v1", "v2"]:
			var m_tr: Array = Array(db_trusted.get_record(Provinces.TABLE, vid).get("modifiers", []))
			var m_un: Array = Array(db_untrusted.get_record(Provinces.TABLE, vid).get("modifiers", []))
			assert_eq(m_tr, m_un, "season %d %s modifiers bit-identical between trusted_mod_flags true/false" % [step, vid])

	# Verify permanent modifier survived all 5 seasons while timed init modifier expired cleanly.
	var v1_final: Array = Array(db_trusted.get_record(Provinces.TABLE, "v1").get("modifiers", []))
	var has_perm: bool = false
	for m in v1_final:
		if str((m as Dictionary).get("event", "")) == "perm_boon":
			has_perm = true
			assert_eq(int((m as Dictionary).get("seasons", 0)), -1, "permanent modifier seasons stays -1")
	assert_true(has_perm, "permanent modifier preserved across 5 seasons")


func test_yearly_population_under_simultaneous_famine_war_and_beast_tide_clamps_floor_and_rescales_workforce() -> void:
	var gd := game_data()
	var db := _make_two_province_db("yearly_clamp_seed")
	var pop_cfg: Dictionary = Provinces.cfg(gd).get("population", {})
	var pop_floor: float = float(pop_cfg.get("pop_floor", 0.3))
	var f_war: float = float(pop_cfg.get("f_war", 0.05))

	# Province v1: simultaneous severe famine (cover = 0.0) + active war + beast_tide near floor -> clamps to pop_floor * p0.
	db.get_record("sects", "s1")["wars"] = ["s2"]
	var mk1: Dictionary = db.get_record(WorldEconomy.TABLE, WorldEconomy.market_id("s1"))
	mk1["classes"] = {"herb1": {"cover": 0.0}, "beast1": {"cover": 0.0}}
	var v1: Dictionary = db.get_record(Provinces.TABLE, "v1")
	v1["p0"] = 100.0
	v1["population"] = 35.0
	v1["modifiers"] = [{"stat": "capacity", "scope": "", "kind": "inc", "value": 0.0, "seasons": 4, "event": "beast_tide"}]

	# Province v2: fed (cover = 1.0) & at peace, but struck by beast_tide -> unsafe (no growth, loses f_war) and sets pop0.
	var v2: Dictionary = db.get_record(Provinces.TABLE, "v2")
	v2["p0"] = 100.0
	v2["population"] = 80.0
	v2["modifiers"] = [{"stat": "capacity", "scope": "", "kind": "inc", "value": 0.0, "seasons": 4, "event": "beast_tide"}]

	Provinces.yearly(gd, db)

	var expected_v1_pop: float = pop_floor * 100.0
	assert_near(float(db.get_record(Provinces.TABLE, "v1").get("population", 0.0)), expected_v1_pop, 1e-6, "v1 clamped to pop_floor * p0 under simultaneous famine + war + beast_tide")
	assert_near(float(db.get_record("places", "pl1").local.get("pop", 0.0)), snappedf(50.0 * pop_floor, 0.001), 1e-6, "pl1 local.pop rescaled by P / P0")
	assert_near(float(db.get_record("regions", "r1").get("pop_units", 0.0)), expected_v1_pop, 1e-6, "r1 pop_units synced")

	var expected_v2_pop: float = 80.0 * (1.0 - f_war)
	assert_near(float(db.get_record(Provinces.TABLE, "v2").get("population", 0.0)), expected_v2_pop, 1e-6, "v2 fed+peace+beast_tide treated as unsafe and drops by f_war")
	assert_near(float(db.get_record("places", "pl2").local.get("pop0", 0.0)), 40.0, 1e-6, "pl2 local.pop0 initialized from initial pop")
	assert_near(float(db.get_record("places", "pl2").local.get("pop", 0.0)), snappedf(40.0 * (expected_v2_pop / 100.0), 0.001), 1e-6, "pl2 local.pop rescaled cleanly")
