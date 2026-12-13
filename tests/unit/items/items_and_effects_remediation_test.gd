extends DaoTestSuite
## Regression & remediation tests for Story 004 (ItemCard, ItemFactory, ItemSets,
## EquipSlots, PillEffects, TreasureEffects).


func _unfrozen_clone() -> GameData:
	var base: GameData = game_data()
	var files: Dictionary = {}
	for k in base.registry.files().keys():
		files[str(k)] = base.registry.files()[k]
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files))
	return gd


# --- ItemCard._root_matches() & 5 new item kinds + is_phu_bao ------------------

func test_item_card_root_matches_rejects_road_only_and_renders_new_kinds() -> void:
	var gd: GameData = game_data()
	var factory := ItemFactory.new(gd)

	# Road-only Metal purity (0 owned Metal root) must NOT match
	var lc_road := LinhCan.new()
	lc_road.elements = {"hoa": 60.0}
	lc_road.road = {"kim": 40.0}
	assert_false(ItemCard._root_matches(lc_road, "kim"), "LinhCan road-only Metal must not match")
	assert_true(ItemCard._root_matches(lc_road, "hoa"), "LinhCan owned Fire matches")

	var dict_road := {"elements": {"hoa": 60.0}, "variants": {}, "road": {"kim": 40.0}}
	assert_false(ItemCard._root_matches(dict_road, "kim"), "Dictionary road-only Metal must not match")
	assert_true(ItemCard._root_matches(dict_road, "hoa"), "Dictionary owned Fire matches")

	# 5 new kinds + is_phu_bao render dedicated properties
	var bp_item := {"kind": "artifact_blueprint", "name": "Test Blueprint", "template": "bt-jade-vessel", "grade": 2, "value": 500}
	var bp_card: Dictionary = ItemCard.build(gd, bp_item, {"known": true})
	assert_true((bp_card["properties"] as Array).any(func(p): return str(p.label) == "Blueprint Grade"), "artifact_blueprint renders Blueprint Grade")
	assert_true((bp_card["flags"] as Array).any(func(f): return str(f.label) == "Known"), "known artifact_blueprint gets Known flag")

	var pat_item := {"kind": "talisman_pattern", "name": "Test Pattern", "template_id": "kim_cuong", "tier_hint": 2, "is_phu_bao_pattern": false, "value": 300}
	var pat_card: Dictionary = ItemCard.build(gd, pat_item, {"known": true})
	assert_true((pat_card["properties"] as Array).any(func(p): return str(p.label) == "Pattern Tier"), "talisman_pattern renders Pattern Tier")
	assert_true((pat_card["flags"] as Array).any(func(f): return str(f.label) == "Known"), "known talisman_pattern gets Known flag")

	var st_item: Dictionary = factory.storage(2)
	var st_card: Dictionary = ItemCard.build(gd, st_item)
	assert_true((st_card["properties"] as Array).any(func(p): return str(p.label) == "Capacity"), "storage renders Capacity")

	var egg_item: Dictionary = factory.beast_egg("crane_raptor", 1)
	var egg_card: Dictionary = ItemCard.build(gd, egg_item)
	assert_true((egg_card["properties"] as Array).any(func(p): return str(p.label) == "Hatch Realm"), "beast_egg renders Hatch Realm")

	var brood_item: Dictionary = factory.insect_brood("thiet_khai", 0)
	var brood_card: Dictionary = ItemCard.build(gd, brood_item)
	assert_true((brood_card["properties"] as Array).any(func(p): return str(p.label) == "Starting Swarm"), "insect_brood renders Starting Swarm")

	var pb_item: Dictionary = factory.phu_bao(2, "hoa_cau", "hoa", 10)
	var pb_card: Dictionary = ItemCard.build(gd, pb_item)
	assert_true((pb_card["properties"] as Array).any(func(p): return str(p.label) == "Charges"), "is_phu_bao renders Charges")
	assert_true((pb_card["properties"] as Array).any(func(p): return str(p.label) == "Sealed Art"), "is_phu_bao renders Sealed Art")


# --- TreasureEffects non-mutating preview, stacked qty, OOB, spendability -----

func test_treasure_effects_non_mutating_preview_stacked_qty_and_oob() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var c := TestFixtures.character({"hoa": 60.0}, 55, 0, 1)
	c.id = db.add("people", c.to_dict())
	var lc_ref: LinhCan = c.linh_can
	var lc_before: Dictionary = c.linh_can.to_dict()

	var preview: Array = TreasureEffects.preview_lines(c, gd, ["kim", "moc"], "it_1")
	assert_true(preview.size() >= 3, "preview_lines produces preview text")
	assert_true(is_same(c.linh_can, lc_ref), "preview_lines does not replace c.linh_can")
	assert_eq(c.linh_can.to_dict(), lc_before, "preview_lines does not mutate c.linh_can")

	# Stacked treasure decrements qty instead of deleting whole stack
	var tr_id: String = db.add("items", {
		"kind": "treasure", "template": "linh_can_qua", "name": "Linh Căn Quả",
		"owner_id": c.id, "qty": 3, "value": 4000,
	})
	var r1: Dictionary = TreasureEffects.use(c, gd, db, rng(7), tr_id, "kim")
	assert_true(bool(r1.get("ok", false)), "stacked treasure use succeeds")
	var rec_after: Dictionary = db.get_record("items", tr_id)
	assert_false(rec_after.is_empty(), "stacked treasure remains in WorldDB")
	assert_eq(int(rec_after.get("qty", 0)), 2, "stacked treasure qty decremented 3 -> 2")

	# Single qty removes record
	rec_after["qty"] = 1
	db.put("items", rec_after)
	var r2: Dictionary = TreasureEffects.use(c, gd, db, rng(7), tr_id, "moc")
	assert_true(bool(r2.get("ok", false)), "single-qty treasure use succeeds")
	assert_true(db.get_record("items", tr_id).is_empty(), "single-qty treasure removed")

	# Spendability guards on reserved / consigned / destroyed_year
	for bad_key in ["reserved", "consigned", "destroyed_year"]:
		var bad_tr := {"kind": "treasure", "template": "linh_can_qua", "name": "Bad", "owner_id": c.id, "qty": 1}
		bad_tr[bad_key] = true if bad_key != "destroyed_year" else 5
		var bad_id: String = db.add("items", bad_tr)
		assert_false(bool(TreasureEffects.use(c, gd, db, rng(7), bad_id, "thuy").get("ok", true)), "TreasureEffects rejects %s" % bad_key)

	# randf() == 1.0 OOB clamp in apply_fruit
	var c_oob := TestFixtures.character({"hoa": 60.0}, 55, 0, 0)
	var sr := ScriptedRng.new(["U", 1.0, "U", 1.0, "U", 0.99, "U", 0.99, "U", 0.99, "U", 0.99, "U", 0.99, "U", 0.99])
	var rf: Dictionary = TreasureEffects.apply_fruit(c_oob, gd, sr, {"purity": [20, 35]})
	assert_true(bool(rf.get("ok", false)), "apply_fruit survives randf() == 1.0 without OOB crash")


# --- PillEffects spendability, unknown recipe & realm_scale == -1 guard -------

func test_pill_effects_spendability_and_unknown_guards() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var c := TestFixtures.character({"moc": 60.0}, 55, 1, 0)
	c.id = db.add("people", c.to_dict())
	var sheet := StatSheet.build(c, gd, db, null)

	for bad_key in ["reserved", "consigned", "destroyed_year"]:
		var bad_p := {"kind": "pill", "template": "tu_khi_dan", "name": "Bad Pill", "owner_id": c.id, "quality": 0, "qty": 1}
		bad_p[bad_key] = true if bad_key != "destroyed_year" else 0
		var bad_id: String = db.add("items", bad_p)
		assert_false(bool(PillEffects.consume(c, gd, db, sheet, bad_id).get("ok", true)), "PillEffects rejects %s" % bad_key)

	var unk_id: String = db.add("items", {"kind": "pill", "template": "nonexistent_recipe_id", "name": "Unknown", "owner_id": c.id, "quality": 0, "qty": 1})
	assert_false(bool(PillEffects.consume(c, gd, db, sheet, unk_id).get("ok", true)), "PillEffects rejects unknown recipe")

	# Unknown realm_scale must NOT apply realm_scale_penalty
	var gd_u: GameData = _unfrozen_clone()
	var rec_f: Dictionary = (gd_u.file("items_recipes") as Dictionary).duplicate(true)
	var recs: Array = (rec_f["recipes"] as Array).duplicate(true)
	for i in recs.size():
		if str(recs[i]["id"]) == "tu_khi_dan":
			var r0: Dictionary = (recs[i] as Dictionary).duplicate(true)
			var fx0: Dictionary = (r0["effect"] as Dictionary).duplicate(true)
			fx0["realm_scale"] = "unknown_realm_xyz"
			r0["effect"] = fx0
			recs[i] = r0
			break
	rec_f["recipes"] = recs
	gd_u.registry.set_file("items_recipes", rec_f)
	gd_u.setup(gd_u.registry)

	var pid: String = db.add("items", {"kind": "pill", "template": "tu_khi_dan", "name": "Tụ Khí Đan", "owner_id": c.id, "quality": 0, "qty": 1})
	var res: Dictionary = PillEffects.consume(c, gd_u, db, sheet, pid)
	assert_true(bool(res.get("ok", false)), "unknown realm_scale pill succeeds")
	assert_near(float(res.get("tu_vi", 0.0)), 25.0, 1e-6, "unknown realm_scale does not apply lower-realm penalty")


# --- ItemFactory div-by-zero & null pick guards + multi-file cache invalidation ---

func test_item_factory_guards_and_multi_file_cache_invalidation() -> void:
	# b.max == b.min & null pick guards on stripped GameData
	var gd_m: GameData = _unfrozen_clone()
	var cp_f: Dictionary = (gd_m.cong_phap_file() as Dictionary).duplicate(true)
	cp_f["bonus_pool"] = [{"stat": "attack_pct", "min": 5.0, "max": 5.0, "authored_only": false}]
	gd_m.registry.set_file("items_cong_phap", cp_f)
	gd_m.setup(gd_m.registry)
	var fac := ItemFactory.new(gd_m)
	var cp_item: Dictionary = fac.cong_phap(rng(42), 0, ["kim"])
	assert_false(cp_item.is_empty(), "cong_phap handles b.max == b.min")
	assert_false(is_nan(float(cp_item.get("value", 0))), "cong_phap value is not NaN when b.max == b.min")

	# Empty pools return {} / fallback cleanly without crashing
	var gd_empty: GameData = _unfrozen_clone()
	gd_empty.registry.set_file("items_herbs", {"herbs": [], "equivalent": {"s": 0.1, "x_k": 3, "d": 0.45}})
	gd_empty.registry.set_file("items_materials", {"materials": []})
	var art_empty: Dictionary = (gd_empty.artifacts_file() as Dictionary).duplicate(true)
	art_empty["bases"] = []
	art_empty["grades"] = []
	gd_empty.registry.set_file("items_artifacts", art_empty)
	gd_empty.setup(gd_empty.registry)
	var fac_e := ItemFactory.new(gd_empty)
	assert_eq(fac_e.random_herb(rng(1), 1, [1.0, 2.0]), {}, "random_herb returns {} on empty pool")
	assert_eq(fac_e.random_material(rng(1), 1), {}, "random_material returns {} on empty pool")
	assert_eq(fac_e.artifact(rng(1), 0, 0), {}, "artifact returns {} on empty bases")
	assert_eq(fac_e.roll_grade(rng(1), 3), 3, "roll_grade returns clamped fallback on empty grades")

	# Multi-file is_same invalidation for ItemFactory, ItemSets, EquipSlots
	var gd_c: GameData = _unfrozen_clone()
	var fac_c := ItemFactory.new(gd_c)
	var _c0: Dictionary = fac_c._caches()
	var cl_copy: Dictionary = (gd_c.file("combat_library") as Dictionary).duplicate(true)
	cl_copy["arts"] = {}
	gd_c.registry.set_file("combat_library", cl_copy)
	gd_c.setup(gd_c.registry)
	assert_true((fac_c._caches()["common_by_elem"] as Dictionary).is_empty(), "ItemFactory cache invalidates on combat_library replacement")

	var sets_copy: Dictionary = (gd_c.file("items_sets") as Dictionary).duplicate(true)
	sets_copy["sets"] = [{"id": "__remed_set", "name": "Remed Set", "pieces": ["__remed_piece"], "bonuses": []}]
	gd_c.registry.set_file("items_sets", sets_copy)
	gd_c.setup(gd_c.registry)
	assert_eq(ItemSets.set_of(gd_c, "__remed_piece"), "__remed_set", "ItemSets cache invalidates on items_sets replacement")

	var cap_copy: Dictionary = (gd_c.file("dao_do_capabilities") as Dictionary).duplicate(true)
	var caps_arr: Array = (cap_copy["capabilities"] as Array).duplicate(true)
	for i in caps_arr.size():
		if int(caps_arr[i].get("id", -1)) == 2:
			var cd: Dictionary = (caps_arr[i] as Dictionary).duplicate(true)
			var p2: Dictionary = (cd["params"] as Dictionary).duplicate(true)
			p2["slots"] = 99
			cd["params"] = p2
			caps_arr[i] = cd
	cap_copy["capabilities"] = caps_arr
	gd_c.registry.set_file("dao_do_capabilities", cap_copy)
	gd_c.setup(gd_c.registry)
	assert_eq(int(EquipSlots._cfg(gd_c)["cap2_slots"]), 99, "EquipSlots cache invalidates on secondary dao_do_capabilities replacement")


func test_exclude_roles_blocks_nguyen_to_on_rings_and_necklaces() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var fac := ItemFactory.new(gd)
	var ref := Refinery.new(gd, db, fac)

	for jewel_base in ["nhan", "ngoc_boi"]:
		var wmap: Dictionary = ref.compute_affix_weights(jewel_base, "hoa", [], 1)
		assert_near(float(wmap.get("nguyen_to", -1.0)), 0.0, 1e-9, "Refinery sets nguyen_to weight to 0.0 on %s" % jewel_base)
		var r_w := rng(701)
		for _i in 20:
			var rolled: Array = fac.roll_weighted_affixes(r_w, jewel_base, "hoa", 4, {"nguyen_to": 999.0})
			for raw_af in rolled:
				assert_true(str((raw_af as Dictionary).get("id", "")) != "nguyen_to", "weighted roll never yields nguyen_to on %s" % jewel_base)
		var r_u := rng(702)
		for _j in 40:
			var art: Dictionary = fac.artifact(r_u, 2, 4, "hoa", jewel_base)
			for raw_af in Array(art.get("affixes", [])):
				assert_true(str((raw_af as Dictionary).get("id", "")) != "nguyen_to", "unweighted roll never yields nguyen_to on %s" % jewel_base)

	var weapon_w: Dictionary = ref.compute_affix_weights("phi_kiem", "hoa", [], 1)
	assert_true(float(weapon_w.get("nguyen_to", 0.0)) > 0.0, "Refinery allows nguyen_to on elemental weapon phi_kiem")
