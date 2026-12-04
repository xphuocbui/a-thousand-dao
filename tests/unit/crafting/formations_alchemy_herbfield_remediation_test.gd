extends DaoTestSuite
## Story 005 AC-2 & AC-3: Formations uncapped L6-L10 stats & unknown ID guards,
## Alchemy.add_pills() full 8-key stack_key + provenance merge guard, and HerbField
## basic-herb realm exemption & grow() caching.


func test_formations_add_mods_uncapped_l6_to_l10_and_dormant_guard() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	db.put("places", {
		"id": "home_1",
		"name": "Cave",
		"region_id": "r1",
		"qi": {"abode": {"owner": "c_f", "grade": 5, "state": "open", "order": ["f:tu_linh"], "dormant": []}},
	})
	var c := TestFixtures.character({"tho": 50}, 50, 2, 0)
	c.id = "c_f"
	c.home_id = "home_1"
	c.location_id = "home_1"
	c.skills["tran_phap"] = {"level": 9, "xp": 0.0}
	c.formations = {"tu_linh": 8}

	var f := Formations.new(gd, db)
	assert_eq(f._billed_level(c, "tu_linh"), 8, "billed level is uncapped L8")

	var sheet := StatSheet.build(c, gd, db, null)
	var tu_linh_def: Dictionary = f.def("tu_linh")
	var power: float = 1.0 + sheet.total("formation_power_pct") / 100.0
	var expected_density: float = float(tu_linh_def.per_level) * 8.0 * power
	assert_near(sheet.total("home_array_density"), expected_density, 1e-6, "L8 standing array grants full 8x density matching _billed_level")
	var srcs: Array = sheet.sources("home_array_density").map(func(m): return str(m.source))
	assert_true(srcs.any(func(x): return x.contains("level 8")), "StatSheet source reports level 8: %s" % str(srcs))

	# Dormant array counts for 0 in both _billed_level and add_mods
	db.get_record("places", "home_1").qi.abode["dormant"] = ["f:tu_linh"]
	assert_eq(f._billed_level(c, "tu_linh"), 0, "dormant L8 bills 0")
	var sheet_dormant := StatSheet.build(c, gd, db, null)
	assert_near(sheet_dormant.total("home_array_density"), 0.0, 1e-6, "dormant L8 grants 0 density")


func test_formations_unknown_formation_id_guards() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var f := Formations.new(gd, db)

	var cost: Dictionary = f.build_cost("nonexistent_array", 1)
	assert_eq(int(cost.get("lt", -1)), 0, "unknown build_cost lt == 0")
	assert_eq(int(cost.get("materials", -1)), 0, "unknown build_cost materials == 0")
	assert_eq(int(cost.get("rarity", -1)), 0, "unknown build_cost rarity == 0")

	var c := TestFixtures.character({"tho": 20}, 50, 1, 0)
	c.id = "c_unk"
	c.linh_thach = 0
	c.formations = {"nonexistent_array": 2, "thanh_moc": 2}
	var lines: Array = f.pay_upkeep(c)
	assert_eq(f.level(c, "thanh_moc"), 1, "known formation dropped 1 level cleanly")
	assert_eq(f.level(c, "nonexistent_array"), 2, "unknown formation skipped safely without crashing")
	assert_false(lines.is_empty(), "upkeep reported")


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
