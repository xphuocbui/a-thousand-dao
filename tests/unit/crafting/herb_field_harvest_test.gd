extends DaoTestSuite
## HerbField and the session harvest action.


func _session() -> GameSession:
	var s := cached_session(31337, {"mode": "roll", "name": "Nông Phu", "gender": "male", "origin": "tan_tu"})
	for item in s.field.planted(s.player).values():
		s.db.remove("items", item.id)
	return s


func _plant(s: GameSession, herb_id: String, age: float, plot: int) -> Dictionary:
	var h: Dictionary = s.items.herb(herb_id, age)
	h["owner_id"] = s.player.id
	h["plot"] = plot
	s.db.add("items", h)
	return h


func test_harvest_all_leaves_immature_herbs() -> void:
	# Regression: "harvest all" pulled a young Hoàng Tinh Sâm the player was aging for a Trúc Cơ Đan.
	var s := _session()
	var young := _plant(s, "hoang_tinh_sam", 1.3, 0)
	var ripe := _plant(s, "ngung_khi_thao", 2.0, 1)
	s.harvest(-1)
	assert_eq(int(young.plot), 0, "young herb still planted")
	assert_eq(int(ripe.plot), -1, "mature herb harvested")


func test_harvest_named_plot_forces_young_herb() -> void:
	var s := _session()
	var young := _plant(s, "hoang_tinh_sam", 1.3, 0)
	s.harvest(0)
	assert_eq(int(young.plot), -1, "explicit plot harvest is allowed")


func test_growth_scales_with_moc_purity() -> void:
	var s := _session()
	s.db.get_record("places", s.player.home_id)["qi"] = {}   # plain ground: the Mộc multiplier alone (Formula G off)
	var h := _plant(s, "ngung_khi_thao", 0.0, 0)
	s.player.linh_can.elements = {"moc": 100}
	s.player.perks.clear()
	var mult: float = s.field.grow(s.player, s.sheet(), 4)
	var expected: float = 1.0 + float(s.gd.element_effects().herb_growth_pct_per_purity)
	assert_near(mult, expected, 0.001, "Mộc 100 multiplier")
	assert_near(float(h.age), expected, 0.001, "one year x multiplier")


func test_plant_seed_requires_being_home() -> void:
	var s := _session()
	s.player.location_id = "elsewhere"
	var r: Dictionary = s.field.plant_seed(s.player, s.sheet(), "ngung_khi_thao")
	assert_false(r.ok, "not at home")


func test_alchemy_add_pills_enforces_full_stack_key_and_provenance() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	var alch := Alchemy.new(gd, db, items)
	var c := TestFixtures.character({"hoa": 50}, 50, 1, 0)
	c.id = "c_alch"

	var base_specs: Array[Dictionary] = [
		{"reserved": true},
		{"bound": true},
		{"origin_market": "mk:s1"},
		{"crafted_season": 1},
		{"shelf_origin": true},
		{"auction_bought_s": 2},
	]
	var protected_ids: Array[String] = []
	for spec in base_specs:
		var p: Dictionary = items.pill("tu_khi_dan", 0, 1)
		p["owner_id"] = c.id
		for k in spec:
			p[k] = spec[k]
		protected_ids.append(db.add("items", p))

	var fresh_id: String = alch.add_pills(c, "tu_khi_dan", 0, 2)
	assert_false(protected_ids.has(fresh_id), "newly brewed pill creates a new stack instead of merging into reserved/bound/provenance stacks")
	for pid in protected_ids:
		assert_eq(int(db.get_record("items", pid).get("qty", 0)), 1, "protected stack %s stayed at qty 1" % pid)
	assert_eq(int(db.get_record("items", fresh_id).get("qty", 0)), 2, "new stack starts at qty 2")

	var merged_id: String = alch.add_pills(c, "tu_khi_dan", 0, 3)
	assert_eq(merged_id, fresh_id, "second plain add_pills merges when all 8 stack keys & provenance match")
	assert_eq(int(db.get_record("items", fresh_id).get("qty", 0)), 5, "merged stack qty == 5")


func test_herb_field_basic_herb_seed_exemption_and_grow_cache() -> void:
	var base: GameData = game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	var herbs_copy: Dictionary = base.file("items_herbs").duplicate(true)
	var basic_id: String = ""
	for h in Array(herbs_copy.get("herbs", [])):
		if h is Dictionary and ItemFactory.is_basic_herb(h):
			basic_id = str(h.id)
			# Elevate rarity above realm-0 cap to verify ItemFactory.is_basic_herb(t) exemption directly
			h["rarity"] = 5
			break
	assert_true(basic_id != "", "precondition: at least one basic herb exists")
	files_copy["items_herbs"] = herbs_copy
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))

	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	var field := HerbField.new(gd, db, items)

	assert_true(field.is_seed_allowed_at_realm(basic_id, 0), "basic herb is allowed at Realm 0 even when rarity > max_r")
	assert_false(field.is_seed_allowed_at_realm("nonexistent_herb", 0), "unknown herb returns false")
	for r_idx in 5:
		var cat: Array = field.seed_catalog(r_idx)
		for h in gd.herbs():
			assert_eq(field.is_seed_allowed_at_realm(str(h.id), r_idx), cat.has(h), "is_seed_allowed_at_realm matches seed_catalog at realm %d for %s" % [r_idx, str(h.id)])

	# Verify grow() ages all non-frozen planted plots with hoisted planted(c)
	var c := TestFixtures.character({"moc": 60}, 50, 0, 0)
	c.id = "c_herb"
	c.home_id = db.add("places", {"id": "p_home", "name": "Home", "region_id": "r1", "qi": {}})
	c.location_id = c.home_id
	var sheet := StatSheet.build(c, gd, db, null)
	var h0: Dictionary = items.herb("ngung_khi_thao", 0.0)
	h0["owner_id"] = c.id
	h0["plot"] = 0
	var h1: Dictionary = items.herb("ngung_khi_thao", 1.0)
	h1["owner_id"] = c.id
	h1["plot"] = 1
	var h_frozen: Dictionary = items.herb("ngung_khi_thao", 2.0)
	h_frozen["owner_id"] = c.id
	h_frozen["plot"] = field.plot_count(c, sheet) + 2
	db.add("items", h0)
	db.add("items", h1)
	db.add("items", h_frozen)

	var mult: float = field.grow(c, sheet, 4)
	assert_true(mult > 0.0, "positive growth multiplier")
	assert_near(float(h0.age), mult, 1e-6, "plot 0 aged by 1 year x mult")
	assert_near(float(h1.age), 1.0 + mult, 1e-6, "plot 1 aged by 1 year x mult")
	assert_near(float(h_frozen.age), 2.0, 1e-6, "frozen plot did not age")
