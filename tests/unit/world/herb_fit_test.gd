extends DaoTestSuite
## Herb fit (design/gdd/travel-map.md rule 18, Formula G): the GDD's three examples, the labels, and a place without
## land qi growing as before.


func _place(t: float, r: float, shares: Dictionary, density: float = 1.1) -> Dictionary:
	# invert world_map.json climate_index for a wanted index
	var ci: Dictionary = game_data().file("world_map").climate_index
	var t_c: float = float(ci.t_c[0]) + t / 100.0 * (float(ci.t_c[1]) - float(ci.t_c[0]))
	var r_mm: float = float(ci.r_mm[0]) + r / 100.0 * (float(ci.r_mm[1]) - float(ci.r_mm[0]))
	return {"temp_c": t_c, "rain_mm": r_mm, "density": density, "qi": {"shares": shares, "variants": {}}}


func test_hoa_linh_chi_on_a_volcano_is_excellent() -> void:
	var gd := game_data()
	var f: Dictionary = HerbFit.fit(gd, gd.herb("hoa_linh_chi"), _place(80.0, 40.0, {"moc": 0.0, "hoa": 60.0, "tho": 30.0, "kim": 10.0, "thuy": 0.0}))
	assert_near(float(f.fit), 1.0, 0.0001, "every factor 1")
	assert_eq(str(f.label), "excellent", "excellent")
	assert_near(float(f.growth), 1.2, 0.0001, "growth x1.2")


func test_hoa_linh_chi_on_a_glacier_cannot_be_planted() -> void:
	var gd := game_data()
	var f: Dictionary = HerbFit.fit(gd, gd.herb("hoa_linh_chi"), _place(5.0, 50.0, {"moc": 5.0, "hoa": 0.0, "tho": 15.0, "kim": 15.0, "thuy": 65.0}))
	assert_false(bool(f.plantable), "unplantable")
	assert_eq(str(f.label), "unplantable", "says so")
	assert_true(f.lines.any(func(x): return str(x).begins_with("temperature 5")), "and says why")


func test_thanh_tam_lien_in_a_temperate_forest_is_good() -> void:
	var gd := game_data()
	var herb: Dictionary = gd.herb("thanh_tam_lien").duplicate()
	herb["rain_ideal"] = 70
	herb["rain_tol"] = 15   # the GDD's example band
	var f: Dictionary = HerbFit.fit(gd, herb, _place(55.0, 50.0, {"moc": 50.0, "hoa": 5.0, "tho": 10.0, "kim": 5.0, "thuy": 30.0}))
	var fc: Dictionary = gd.file("items_herbs").fit
	var f_e: float = float(fc.elem_floor) + (1.0 - float(fc.elem_floor)) * minf(1.0, 30.0 / float(fc.elem_full_share))
	assert_near(float(f.fit), f_e * (1.0 - 5.0 / 30.0), 0.001, "f_e (0.825 at the GDD's s_full 40) x f_R 0.833")
	assert_near(float(f.growth), 1.2 * float(f.fit), 0.0001, "growth g_max x fit")


func test_ground_without_qi_grows_as_before() -> void:
	var gd := game_data()
	var f: Dictionary = HerbFit.fit(gd, gd.herb("hoa_linh_chi"), {"density": 1.0})
	assert_eq(float(f.growth), 1.0, "x1 in an old generated world")
	assert_true(bool(f.plantable), "and plantable")


func test_a_field_grows_at_its_fit_on_continent_ground() -> void:
	var s := track_session(TestFixtures.cached_small_session(4242, {"mode": "roll", "name": "Nông", "gender": "male", "origin": "gia_toc"}))
	var gd := s.gd
	var home: Dictionary = s.db.get_record("places", s.player.home_id)
	var planted: Dictionary = s.field.planted(s.player)
	if planted.is_empty():
		s.player.linh_thach += 1000
		for h in s.field.seed_catalog(s.player.realm_index):
			if bool(HerbFit.fit(gd, h, home).plantable):
				var pr: Dictionary = s.field.plant_seed(s.player, s.sheet(), str(h.id))
				if bool(pr.get("ok", false)):
					break
		planted = s.field.planted(s.player)
	assert_false(planted.is_empty(), "field has a planted herb on continent ground")
	var item: Dictionary = planted.values()[0]
	var before: float = float(item.age)
	var mult: float = s.field.grow(s.player, s.sheet(), 4)
	var fit: Dictionary = HerbFit.fit(gd, gd.herb(str(item.template)), home)
	assert_near(float(item.age) - before, mult * float(fit.growth), 0.0001, "a year x the field multiplier x g_max x fit")


func test_a_planted_herb_below_the_floor_keeps_growing_slowly_ac_tm_74() -> void:
	var gd := game_data()
	var f: Dictionary = HerbFit.fit(gd, gd.herb("hoa_linh_chi"), _place(5.0, 50.0, {"moc": 5.0, "hoa": 0.0, "tho": 15.0, "kim": 15.0, "thuy": 65.0}))
	assert_false(bool(f.plantable), "cannot be planted there")
	assert_near(float(f.growth), 1.2 * float(f.fit), 0.0001, "but one in the ground grows at g_max x fit, nothing destroyed")


func test_exploring_a_wild_herb_ground_gathers_its_herbs_aged_by_formula_k() -> void:
	var s := track_session(TestFixtures.cached_small_session(4242, {"mode": "roll", "gender": "male", "origin": "tan_tu"}))
	var gd := s.gd
	s.player.name = "Hái"
	s.sync_player()
	s.pending_event = {}
	var ground: Array = s.db.all("places").filter(func(p): return not Array(p.get("herb_grounds", [])).is_empty())
	assert_false(ground.is_empty(), "the continent has wild herb grounds")
	for g in ground[0].herb_grounds:
		assert_true(float(g.fit) >= 0.6, "a ground fits its herb at 0.6 or more")
	var gd_gather := TestFixtures.clone_game_data(["map_resources"], gd)
	gd_gather.file("map_resources")["herb_ground"]["gather_chance"] = 1.0
	s.player.location_id = str(ground[0].id)
	var before: int = s.db.items_of(s.player.id).filter(func(i): return str(i.kind) == "herb").size()
	s.gd = gd_gather
	var r: Dictionary = s.explore()
	s.gd = gd
	assert_true(r.ok, "explored: %s" % str(r.lines))
	var herbs: Array = s.db.items_of(s.player.id).filter(func(i): return str(i.kind) == "herb")
	assert_true(herbs.size() > before, "herbs gathered")
	for h in herbs.slice(before):
		var mature: float = float(gd.herb(str(h.template)).mature_years)
		var steps: float = log(float(h.age) / mature) / log(2.0)
		assert_near(steps, round(steps), 0.0001, "age is mature_years x 2^j (%s at %.1f)" % [h.template, float(h.age)])
