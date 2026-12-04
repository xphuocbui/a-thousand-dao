extends DaoTestSuite
## Unit tests for Thiên Xu Tông accepted_variants ("quang", "am") admission, stocking,
## procedural BuildGenerator selection, and 4-technique Quang/Ám/Eclipse progression ladder.


func _root(elements: Dictionary, variants: Dictionary = {}, road: Dictionary = {}) -> LinhCan:
	var lc := LinhCan.new()
	for k in elements.keys():
		lc.elements[str(k)] = float(elements[k])
	for k in variants.keys():
		lc.variants[str(k)] = float(variants[k])
	for k in road.keys():
		lc.road[str(k)] = float(road[k])
	return lc


func _thien_xu_sect(hq_id: String = "l_tx") -> Dictionary:
	return {
		"id": "s1",
		"key": "thien_xu",
		"name": "Thiên Xu Tông",
		"kind": "great",
		"status": "active",
		"hq_place_id": hq_id,
		"region_id": "r1",
		"members": [],
		"leans": ["kim", "tho"],
		"lineage_elements": ["kim", "tho"],
		"accepted_variants": ["quang", "am"],
	}


func test_quang_and_am_admitted_across_all_ranks_and_sect_members_can_join() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var sm := SectMembers.new(gd, db)
	db.put("places", {"id": "l_tx", "name": "Thiên Xu Tông", "kind": "great_seat", "market": true, "region_id": "r1", "sect_id": "s1"})
	var sect := _thien_xu_sect("l_tx")
	db.put("sects", sect)

	assert_eq(SectAdmission.accepted_variants_of(gd, sect), ["quang", "am"], "accepted_variants_of returns normalized [quang, am]")
	assert_eq(SectAdmission.base_elements_of(gd, sect), ["kim", "tho"], "base lineage [kim, tho] preserved")

	# Pure Quang cultivator (0 kim, 0 tho) passes outer, core, head, and SectMembers.can_join
	var pure_quang := _root({"hoa": 80}, {"quang": 60})
	assert_true(SectAdmission.admits_outer(gd, sect, pure_quang), "pure Quang passes outer")
	assert_true(SectAdmission.admits_core(gd, sect, pure_quang), "pure Quang passes core")
	assert_true(SectAdmission.admits_head(gd, sect, pure_quang), "pure Quang (60 >= 50) passes head")

	# Pure Am cultivator (0 kim, 0 tho) passes outer, core, head, and SectMembers.can_join
	var pure_am := _root({"thuy": 80}, {"am": 55})
	assert_true(SectAdmission.admits_outer(gd, sect, pure_am), "pure Am passes outer")
	assert_true(SectAdmission.admits_core(gd, sect, pure_am), "pure Am passes core")
	assert_true(SectAdmission.admits_head(gd, sect, pure_am), "pure Am (55 >= 50) passes head")

	# Low-purity Quang passes outer & core (>= 1.0) but fails head (< 50)
	var low_quang := _root({"hoa": 60}, {"quang": 25})
	assert_true(SectAdmission.admits_outer(gd, sect, low_quang), "Quang 25 passes outer")
	assert_true(SectAdmission.admits_core(gd, sect, low_quang), "Quang 25 passes core")
	assert_false(SectAdmission.admits_head(gd, sect, low_quang), "Quang 25 fails head (< 50)")

	# Unowned road purity alone never passes
	var road_only := _root({"moc": 70}, {}, {"quang": 80, "am": 80})
	assert_false(SectAdmission.admits_outer(gd, sect, road_only), "unowned road Quang/Am fails outer")
	assert_false(SectAdmission.admits_core(gd, sect, road_only), "unowned road Quang/Am fails core")

	# SectMembers.can_join succeeds for pure Quang and pure Am players at Thiên Xu seat
	var c_quang := TestFixtures.character({"hoa": 80}, 50, 0, 0)
	c_quang.id = "p_quang"
	c_quang.location_id = "l_tx"
	c_quang.linh_can.variants["quang"] = 60.0
	var join_q := sm.can_join(c_quang, sect)
	assert_true(bool(join_q.ok), "pure Quang player can join Thiên Xu: %s" % str(join_q.reasons))

	var c_am := TestFixtures.character({"thuy": 80}, 50, 0, 0)
	c_am.id = "p_am"
	c_am.location_id = "l_tx"
	c_am.linh_can.variants["am"] = 55.0
	var join_a := sm.can_join(c_am, sect)
	assert_true(bool(join_a.ok), "pure Am player can join Thiên Xu: %s" % str(join_a.reasons))

	# Unrelated Wood/Water root refused with clear reason naming Light and Darkness
	var c_wood := TestFixtures.character({"moc": 75}, 50, 0, 0)
	c_wood.id = "p_wood"
	c_wood.location_id = "l_tx"
	var join_w := sm.can_join(c_wood, sect)
	assert_false(bool(join_w.ok), "pure Wood player refused by Thiên Xu")
	var reason_outer: String = SectAdmission.refusal_reason(gd, sect, c_wood.linh_can, "ngoai_mon")
	assert_true(reason_outer.contains("Light") and reason_outer.contains("Darkness"),
		"outer refusal mentions Light and Darkness: %s" % reason_outer)
	var reason_core: String = SectAdmission.refusal_reason(gd, sect, c_wood.linh_can, "noi_mon")
	assert_true(reason_core.contains("Light") and reason_core.contains("Darkness"),
		"core refusal mentions Light and Darkness: %s" % reason_core)


func test_metal_and_earth_admission_zero_regression_and_intake_scoring() -> void:
	var gd := game_data()
	var sect := _thien_xu_sect()

	# Metal cultivator with 0 quang/am still passes outer, core, and head
	var metal50 := _root({"kim": 50})
	assert_true(SectAdmission.admits_outer(gd, sect, metal50), "Metal 50 passes outer")
	assert_true(SectAdmission.admits_core(gd, sect, metal50), "Metal 50 passes core")
	assert_true(SectAdmission.admits_head(gd, sect, metal50), "Metal 50 passes head")

	var metal45 := _root({"kim": 45})
	assert_true(SectAdmission.admits_core(gd, sect, metal45), "Metal 45 passes core")
	assert_false(SectAdmission.admits_head(gd, sect, metal45), "Metal 45 fails head")

	# Earth 35 passes outer, fails core (needs Metal 45 or Light/Darkness)
	var earth35 := _root({"tho": 35})
	assert_true(SectAdmission.admits_outer(gd, sect, earth35), "Earth 35 passes outer")
	assert_false(SectAdmission.admits_core(gd, sect, earth35), "Earth 35 alone fails core")

	# Candidate score gives variant_bonus + variant purity to Quang/Am candidates
	var quang70 := _root({"hoa": 70}, {"quang": 70})
	var sc_q: float = SectAdmission.candidate_score(gd, sect, quang70, {}, false, false)
	var sc_m: float = SectAdmission.candidate_score(gd, sect, metal50, {}, false, false)
	assert_true(sc_q > sc_m, "Quang 70 candidate gets variant priority over Metal 50 (%.1f > %.1f)" % [sc_q, sc_m])

	# F21 fill_claims admits pure Quang/Am candidates into Thiên Xu
	var p_q := {"id": "p_q", "linh_can": quang70, "thien_phu": {}}
	var p_a := {"id": "p_a", "linh_can": _root({"thuy": 70}, {"am": 65}), "thien_phu": {}}
	var p_bad := {"id": "p_bad", "linh_can": _root({"moc": 80}), "thien_phu": {}}
	var res := SectAdmission.fill_claims(gd, [sect], {"s1": 2}, [p_bad, p_a, p_q])
	var admitted_ids: Array = Array(res.admitted["s1"]).map(func(x): return str(x.id))
	assert_eq(admitted_ids, ["p_q", "p_a"], "fill_claims admits Quang then Am into Thiên Xu")
	assert_eq(Array(res.loose).size(), 1, "Wood candidate stays loose")


func test_world_builder_copies_accepted_variants_seat_market_and_four_technique_ladder() -> void:
	var gd := game_data()
	var db: WorldDB = TestFixtures.cached_world(7)
	var tx_list: Array = db.find("sects", func(s): return str(s.get("key", "")) == "thien_xu")
	assert_eq(tx_list.size(), 1, "Thiên Xu Tông exists in continent world")
	var tx: Dictionary = tx_list[0]
	assert_eq(SectAdmission.accepted_variants_of(gd, tx), ["quang", "am"], "WorldBuilder copied accepted_variants [quang, am] onto Thiên Xu")

	# Seat market stocks T0-T1 common manuals for quang and am alongside base leans
	var hq_id: String = str(tx.hq_place_id)
	var items := ItemFactory.new(gd)
	var mkt := Market.new(gd, db, items)
	var shelf_els: Array = mkt.sect_seat_manual_elements(tx)
	assert_true(shelf_els.has("kim") and shelf_els.has("tho") and shelf_els.has("quang") and shelf_els.has("am"),
		"sect_seat_manual_elements includes kim, tho, quang, am: %s" % str(shelf_els))
	db.get_record("places", hq_id).erase("stock_year")
	var r := rng(20261204)
	mkt.ensure_stock(r, hq_id, 1205, 0, null, 777)
	var saw_quang := false
	var saw_am := false
	for it in mkt.stock(hq_id):
		if str(it.get("kind", "")) == "cong_phap" and str(it.get("origin", "")) == "generated":
			var ns: Array = Array(it.get("names", []))
			if ns.has("quang"):
				saw_quang = true
			if ns.has("am"):
				saw_am = true
			assert_true(int(it.get("tier", 99)) <= 1, "seat common manual tier <= 1")
	assert_true(saw_quang, "Thiên Xu seat market stocks a T0-T1 Quang manual")
	assert_true(saw_am, "Thiên Xu seat market stocks a T0-T1 Am manual")

	# New 4-technique Quang/Am/Eclipse ladder loads cleanly with all signature arts present in combat_library
	var ladder_specs := {
		"khoi_minh_quang_quyet": {"tier": 0, "names": ["quang"]},
		"tinh_quang_xu_kinh": {"tier": 1, "names": ["quang"]},
		"u_xu_anh_kinh": {"tier": 1, "names": ["am"]},
		"nhat_nguyet_phan_hanh_kinh": {"tier": 2, "names": ["quang", "am"]},
		"nhat_thuc_huyen_quang_kinh": {"tier": 3, "names": ["quang", "am"]},
	}
	var by_id := {}
	for t in gd.cong_phap_file().get("templates", []):
		by_id[str(t.id)] = t
	var cl_arts: Dictionary = gd.file("combat_library").get("arts", {})
	for tid in ladder_specs:
		assert_true(by_id.has(tid), "technique template %s exists in items_cong_phap.json" % tid)
		var tpl: Dictionary = by_id[tid]
		assert_eq(int(tpl.tier), int(ladder_specs[tid].tier), "%s tier matches" % tid)
		assert_eq(Array(tpl.names), Array(ladder_specs[tid].names), "%s names match" % tid)
		assert_true(Array(tpl.abilities).size() >= 2, "%s carries >= 2 signature arts" % tid)
		for ab in tpl.abilities:
			assert_true(cl_arts.has(str(ab.ability_id)), "art %s exported to combat_library.json" % str(ab.ability_id))

	# BuildGenerator picks appropriate Quang/Am ladder templates for procedural Thiên Xu members
	var c0 := TestFixtures.character({"hoa": 70}, 50, 0, 0)
	c0.linh_can.variants["quang"] = 60.0
	assert_eq(BuildGenerator.pick_accepted_variant_template(gd, c0, tx, 0, "main"), "khoi_minh_quang_quyet",
		"T0 Quang disciple picks khoi_minh_quang_quyet")
	assert_eq(BuildGenerator.pick_accepted_variant_template(gd, c0, tx, 1, "main"), "tinh_quang_xu_kinh",
		"T1 Quang disciple picks tinh_quang_xu_kinh")

	var c1 := TestFixtures.character({"thuy": 70}, 50, 1, 0)
	c1.linh_can.variants["am"] = 60.0
	assert_eq(BuildGenerator.pick_accepted_variant_template(gd, c1, tx, 1, "main"), "u_xu_anh_kinh",
		"T1 Am disciple picks u_xu_anh_kinh")

	var c2 := TestFixtures.character({"hoa": 80, "tho": 80, "thuy": 80}, 60, 2, 0)
	c2.linh_can.variants["quang"] = 70.0
	c2.linh_can.variants["am"] = 70.0
	assert_eq(BuildGenerator.pick_accepted_variant_template(gd, c2, tx, 2, "main"), "nhat_nguyet_phan_hanh_kinh",
		"T2 Quang+Am disciple picks nhat_nguyet_phan_hanh_kinh")
	assert_eq(BuildGenerator.pick_accepted_variant_template(gd, c2, tx, 3, "main"), "nhat_thuc_huyen_quang_kinh",
		"T3 Quang+Am elder picks nhat_thuc_huyen_quang_kinh")
