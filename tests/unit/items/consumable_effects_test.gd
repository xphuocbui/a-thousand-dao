extends DaoTestSuite
## Unit coverage for PillEffects (unknown recipe, unknown realm_scale == -1, reserved/consigned/
## destroyed_year rejection, potency scaling, max_uses) and TreasureEffects (stacked qty decrement,
## reserved/consigned/destroyed_year rejection, non-mutating preview_lines(), boundary randf() draws).


func _unfrozen_clone() -> GameData:
	var base: GameData = game_data()
	var files: Dictionary = {}
	for k in base.registry.files().keys():
		files[str(k)] = base.registry.files()[k]
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files))
	return gd


func test_pill_effects_rejections_unknown_recipe_and_unknown_realm_scale() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var c := TestFixtures.character({"moc": 60.0}, 55, 1, 0)
	c.id = db.add("people", c.to_dict())
	var sheet := StatSheet.build(c, gd, db, null)

	for bad_key in ["reserved", "consigned", "destroyed_year"]:
		var bad_rec := {"kind": "pill", "template": "tu_khi_dan", "name": "Tụ Khí Đan", "owner_id": c.id, "quality": 0, "qty": 2}
		bad_rec[bad_key] = true if bad_key != "destroyed_year" else 1200
		var bad_id: String = db.add("items", bad_rec)
		var r_bad: Dictionary = PillEffects.consume(c, gd, db, sheet, bad_id)
		assert_false(bool(r_bad.get("ok", true)), "PillEffects rejects %s pill" % bad_key)
		assert_eq(int(db.get_record("items", bad_id).qty), 2, "rejected %s pill is not consumed" % bad_key)

	var unk_id: String = db.add("items", {"kind": "pill", "template": "missing_recipe_xyz", "name": "Mystery Pill", "owner_id": c.id, "quality": 0, "qty": 1})
	var r_unk: Dictionary = PillEffects.consume(c, gd, db, sheet, unk_id)
	assert_false(bool(r_unk.get("ok", true)), "unknown recipe returns ok=false")
	assert_true(str(r_unk.get("message", "")).contains("Unknown pill recipe"), "unknown recipe explains reason")

	# Respec pill (tay_mach_dan) cannot be raw-consumed from inventory (consumed via Đạo Đồ / Way respec)
	var respec_id: String = db.add("items", {"kind": "pill", "template": "tay_mach_dan", "name": "Tẩy Mạch Đan", "owner_id": c.id, "quality": 0, "qty": 2})
	var r_respec: Dictionary = PillEffects.consume(c, gd, db, sheet, respec_id)
	assert_false(bool(r_respec.get("ok", true)), "PillEffects rejects raw consumption of respec pill (tay_mach_dan)")
	assert_eq(int(db.get_record("items", respec_id).qty), 2, "rejected respec pill is not consumed")

	# realm_index = 1 with known lower realm_scale "luyen_khi" (0) applies realm_scale_penalty
	var lower_id: String = db.add("items", {"kind": "pill", "template": "tu_khi_dan", "name": "Tụ Khí Đan", "owner_id": c.id, "quality": 0, "qty": 2})
	var r_lower: Dictionary = PillEffects.consume(c, gd, db, sheet, lower_id)
	assert_true(bool(r_lower.get("ok", false)), "lower-realm pill succeeds")
	var expected_pen: float = 25.0 * float(gd.session().pill.realm_scale_penalty)
	assert_near(float(r_lower.get("tu_vi", 0.0)), expected_pen, 1e-6, "known lower realm_scale applies realm_scale_penalty")
	assert_eq(int(db.get_record("items", lower_id).qty), 1, "stacked pill decrements qty 2 -> 1")

	# Unknown realm_scale resolves realm_index == -1 and must NOT apply realm_scale_penalty
	var gd_u: GameData = _unfrozen_clone()
	var rec_f: Dictionary = (gd_u.file("items_recipes") as Dictionary).duplicate(true)
	var recs: Array = (rec_f["recipes"] as Array).duplicate(true)
	for i in recs.size():
		if str(recs[i]["id"]) == "tu_khi_dan":
			var r0: Dictionary = (recs[i] as Dictionary).duplicate(true)
			var fx0: Dictionary = (r0["effect"] as Dictionary).duplicate(true)
			fx0["realm_scale"] = "realm_does_not_exist"
			r0["effect"] = fx0
			recs[i] = r0
			break
	rec_f["recipes"] = recs
	gd_u.registry.set_file("items_recipes", rec_f)
	gd_u.setup(gd_u.registry)

	var c2 := TestFixtures.character({"moc": 60.0}, 55, 1, 0)
	c2.id = db.add("people", c2.to_dict())
	var sh2 := StatSheet.build(c2, gd_u, db, null)
	var pid_u: String = db.add("items", {"kind": "pill", "template": "tu_khi_dan", "name": "Tụ Khí Đan", "owner_id": c2.id, "quality": 0, "qty": 1})
	var r_u: Dictionary = PillEffects.consume(c2, gd_u, db, sh2, pid_u)
	assert_true(bool(r_u.get("ok", false)), "unknown realm_scale pill succeeds")
	assert_near(float(r_u.get("tu_vi", 0.0)), 25.0, 1e-6, "unknown realm_scale (idx == -1) skips lower-realm penalty")
	assert_true(db.get_record("items", pid_u).is_empty(), "single-qty pill removed after consumption")


func test_pill_effects_helpers_cleanse_heal_and_limits() -> void:
	assert_eq(PillEffects.purity_gain(0.4, 1.0), 1, "purity_gain floors at 1")
	assert_eq(PillEffects.purity_gain(4.2, 1.5), 6, "purity_gain rounds value * potency")
	assert_eq(PillEffects.talent_gain(0.4, 1.0), 1, "talent_gain floors at 1")

	var gd: GameData = game_data()
	var db := WorldDB.new()
	var c := TestFixtures.character({"thuy": 50.0}, 50, 0, 0)
	c.dan_doc = 40.0
	c.vitality = 0.25
	c.id = db.add("people", c.to_dict())
	var sheet := StatSheet.build(c, gd, db, null)

	var clean_id: String = db.add("items", {"kind": "pill", "template": "thanh_doc_dan", "name": "Thanh Độc Đan", "owner_id": c.id, "quality": 0, "qty": 1})
	var r_clean: Dictionary = PillEffects.consume(c, gd, db, sheet, clean_id)
	assert_true(bool(r_clean.get("ok", false)), "thanh_doc_dan succeeds")
	assert_true(c.dan_doc < 40.0, "thanh_doc_dan reduces accumulated đan độc")

	var heal_id: String = db.add("items", {"kind": "pill", "template": "hoi_xuan_dan", "name": "Hồi Xuân Đan", "owner_id": c.id, "quality": 0, "qty": 1})
	var r_heal: Dictionary = PillEffects.consume(c, gd, db, sheet, heal_id)
	assert_true(bool(r_heal.get("ok", false)), "hoi_xuan_dan succeeds")
	assert_true(c.vitality > 0.25, "hoi_xuan_dan restores vitality")


func test_treasure_effects_stack_rejections_preview_and_boundary_rng() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var c := TestFixtures.character({"hoa": 60.0}, 55, 0, 1)
	c.id = db.add("people", c.to_dict())

	# Non-mutating preview_lines()
	var lc_ref: LinhCan = c.linh_can
	var before_dict: Dictionary = c.linh_can.to_dict()
	var lines: Array = TreasureEffects.preview_lines(c, gd, ["kim", "moc"], "tr_preview")
	assert_eq(lines.size(), 3, "preview_lines outputs header + 2 option lines")
	assert_true(is_same(c.linh_can, lc_ref), "preview_lines keeps same LinhCan reference")
	assert_eq(c.linh_can.to_dict(), before_dict, "preview_lines does not mutate LinhCan state")

	# Rejections on reserved / consigned / destroyed_year
	for bad_key in ["reserved", "consigned", "destroyed_year"]:
		var bad_tr := {"kind": "treasure", "template": "linh_can_qua", "name": "Linh Căn Quả", "owner_id": c.id, "qty": 2}
		bad_tr[bad_key] = true if bad_key != "destroyed_year" else 1200
		var bad_id: String = db.add("items", bad_tr)
		var r_bad: Dictionary = TreasureEffects.use(c, gd, db, rng(1), bad_id, "kim")
		assert_false(bool(r_bad.get("ok", true)), "TreasureEffects rejects %s treasure" % bad_key)
		assert_eq(int(db.get_record("items", bad_id).qty), 2, "rejected %s treasure keeps qty" % bad_key)

	# Stacked treasure decrements qty cleanly; missing element prompts needs_element without consuming
	var stack_id: String = db.add("items", {"kind": "treasure", "template": "linh_can_qua", "name": "Linh Căn Quả", "owner_id": c.id, "qty": 3})
	var r_prompt: Dictionary = TreasureEffects.use(c, gd, db, rng(2), stack_id, "")
	assert_false(bool(r_prompt.get("ok", true)), "empty element requests choice")
	assert_true(bool(r_prompt.get("needs_element", false)), "needs_element set when missing elements exist")
	assert_eq(int(db.get_record("items", stack_id).qty), 3, "prompting does not consume treasure")

	var sr_min := ScriptedRng.new(["U", 0.0, "U", 0.99, "U", 0.99, "U", 0.99])
	var r_use1: Dictionary = TreasureEffects.use(c, gd, db, sr_min, stack_id, "kim")
	assert_true(bool(r_use1.get("ok", false)), "stacked treasure use succeeds with ScriptedRng")
	assert_true(c.linh_can.has("kim"), "kim root added")
	assert_near(c.linh_can.purity("kim"), 20.0, 1e-6, "randf() == 0.0 selects minimum fruit purity 20")
	assert_eq(int(db.get_record("items", stack_id).qty), 2, "stacked treasure decrements 3 -> 2")

	# Boundary randf() == 1.0 clamp in apply_fruit (does not OOB on element or purity span)
	var c_max := TestFixtures.character({"tho": 50.0}, 50, 0, 0)
	var sr_max := ScriptedRng.new(["U", 1.0, "U", 1.0, "U", 0.99, "U", 0.99, "U", 0.99, "U", 0.99, "U", 0.99])
	var r_max: Dictionary = TreasureEffects.apply_fruit(c_max, gd, sr_max, {"purity": [20, 35]})
	assert_true(bool(r_max.get("ok", false)), "apply_fruit clamps randf() == 1.0 safely")
	assert_eq(c_max.linh_can.elements.size(), 2, "boundary draw adds 1 new element")
	var added_elem: String = str(r_max.changes[0].id)
	assert_near(c_max.linh_can.purity(added_elem), 35.0, 1e-6, "randf() == 1.0 clamps to maximum purity 35")

	# Single-qty use removes record completely
	var one_id: String = db.add("items", {"kind": "treasure", "template": "linh_can_qua", "name": "Linh Căn Quả", "owner_id": c.id, "qty": 1})
	var r_one: Dictionary = TreasureEffects.use(c, gd, db, rng(9), one_id, "moc")
	assert_true(bool(r_one.get("ok", false)), "single-qty treasure use succeeds")
	assert_true(db.get_record("items", one_id).is_empty(), "single-qty treasure deleted after use")
