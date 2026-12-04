extends DaoTestSuite
## Unit coverage for MaterialBag (_is_spendable across bound/reserved/consigned/destroyed_year,
## cheapest-first ordering, partial stack consumption, multi-stack splits, and zero/insufficient bounds).


func _add_mat(db: WorldDB, owner_id: String, tpl: String, qty: int, extras: Dictionary = {}) -> String:
	var rec := {
		"kind": "material",
		"template": tpl,
		"name": tpl,
		"owner_id": owner_id,
		"qty": qty,
	}
	for k in extras:
		rec[k] = extras[k]
	return db.add("items", rec)


func test_is_spendable_filters_reserved_consigned_destroyed_kind_and_rarity() -> void:
	var gd: GameData = game_data()
	# tinh_thiet: rarity 1, base_value 15; han_ngoc: rarity 2, base_value 35
	var normal_mat := {"kind": "material", "template": "tinh_thiet", "qty": 2}
	assert_true(MaterialBag._is_spendable(normal_mat, gd, 1), "normal rarity-1 material is spendable at rarity >= 1")
	assert_false(MaterialBag._is_spendable(normal_mat, gd, 2), "rarity-1 material is rejected when rarity >= 2 required")

	var bound_mat := {"kind": "material", "template": "tinh_thiet", "qty": 2, "bound": true}
	assert_true(MaterialBag._is_spendable(bound_mat, gd, 1), "bound material remains spendable by its owner")

	var reserved_mat := {"kind": "material", "template": "han_ngoc", "qty": 2, "reserved": true}
	assert_false(MaterialBag._is_spendable(reserved_mat, gd, 1), "reserved material is not spendable")

	var consigned_mat := {"kind": "material", "template": "han_ngoc", "qty": 2, "consigned": true}
	assert_false(MaterialBag._is_spendable(consigned_mat, gd, 1), "consigned material is not spendable")

	var destroyed_mat := {"kind": "material", "template": "han_ngoc", "qty": 2, "destroyed_year": 1205}
	assert_false(MaterialBag._is_spendable(destroyed_mat, gd, 1), "destroyed material is not spendable")

	var wrong_kind := {"kind": "herb", "template": "tinh_thiet", "qty": 2}
	assert_false(MaterialBag._is_spendable(wrong_kind, gd, 1), "non-material item kind is rejected")

	var unknown_tpl := {"kind": "material", "template": "nonexistent_mat", "qty": 2}
	assert_false(MaterialBag._is_spendable(unknown_tpl, gd, 1), "unknown material template has rarity 0 and fails rarity >= 1")


func test_count_and_spend_respect_spendability_and_bound_stacks() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var c := TestFixtures.character({"kim": 50.0})
	c.id = db.add("people", c.to_dict())

	var ok_id: String = _add_mat(db, c.id, "han_ngoc", 3, {"bound": true})
	var res_id: String = _add_mat(db, c.id, "han_ngoc", 4, {"reserved": true})
	var con_id: String = _add_mat(db, c.id, "han_ngoc", 5, {"consigned": true})
	var dst_id: String = _add_mat(db, c.id, "han_ngoc", 6, {"destroyed_year": 1200})

	assert_eq(MaterialBag.count(c, gd, db, 2), 3, "count excludes reserved, consigned, and destroyed stacks while keeping bound")
	var spent: int = MaterialBag.spend(c, gd, db, 2, 10)
	assert_eq(spent, 3, "spend only consumes the 3 spendable units")
	assert_true(db.get_record("items", ok_id).is_empty(), "fully consumed spendable stack is removed")
	assert_eq(int(db.get_record("items", res_id).qty), 4, "reserved stack untouched")
	assert_eq(int(db.get_record("items", con_id).qty), 5, "consigned stack untouched")
	assert_eq(int(db.get_record("items", dst_id).qty), 6, "destroyed stack untouched")


func test_partial_stack_consumption_and_cheapest_first_split() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var c := TestFixtures.character({"hoa": 50.0})
	c.id = db.add("people", c.to_dict())

	# base_value: linh_thach_khoang = 8 (rarity 1), tinh_thiet = 15 (rarity 1), xich_dong = 30 (rarity 2), han_ngoc = 35 (rarity 2)
	var pricey_id: String = _add_mat(db, c.id, "han_ngoc", 5)
	var mid_id: String = _add_mat(db, c.id, "xich_dong", 3)
	var cheap_id: String = _add_mat(db, c.id, "linh_thach_khoang", 2)

	assert_eq(MaterialBag.count(c, gd, db, 1), 10, "all 10 units count at rarity >= 1")
	assert_eq(MaterialBag.count(c, gd, db, 2), 8, "only rarity >= 2 units count at rarity 2")

	# Spend 4 at rarity >= 1 -> consumes all 2 of linh_thach_khoang (8) + 2 of xich_dong (30), leaving 1 in xich_dong
	var s1: int = MaterialBag.spend(c, gd, db, 1, 4)
	assert_eq(s1, 4, "partial multi-stack spend returns 4")
	assert_true(db.get_record("items", cheap_id).is_empty(), "cheapest stack (2) fully consumed and removed")
	assert_eq(int(db.get_record("items", mid_id).qty), 1, "second cheapest stack split cleanly 3 -> 1")
	assert_eq(int(db.get_record("items", pricey_id).qty), 5, "most expensive stack untouched")

	# Spend 3 at rarity >= 2 -> consumes remaining 1 of xich_dong + 2 of han_ngoc, leaving 3 in han_ngoc
	var s2: int = MaterialBag.spend(c, gd, db, 2, 3)
	assert_eq(s2, 3, "second split spend returns 3")
	assert_true(db.get_record("items", mid_id).is_empty(), "exhausted split stack removed")
	assert_eq(int(db.get_record("items", pricey_id).qty), 3, "han_ngoc partially consumed 5 -> 3")

	# Edge bounds: qty <= 0 or null args
	assert_eq(MaterialBag.spend(c, gd, db, 1, 0), 0, "qty 0 spends nothing")
	assert_eq(MaterialBag.spend(c, gd, db, 1, -2), 0, "negative qty spends nothing")
	assert_eq(MaterialBag.count(null, gd, db, 1), 0, "null character count returns 0")
	assert_eq(MaterialBag.spend(null, gd, db, 1, 2), 0, "null character spend returns 0")
