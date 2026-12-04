extends DaoTestSuite
## Unit coverage for ItemSets (reverse-index lookup, set threshold activation on StatSheet,
## multi-set stacking, mutable GameData cache invalidation, and thread-safe cache lookup).


func _unfrozen_clone() -> GameData:
	var base: GameData = game_data()
	var files: Dictionary = {}
	for k in base.registry.files().keys():
		files[str(k)] = base.registry.files()[k]
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files))
	return gd


func _add_named_piece(db: WorldDB, owner_id: String, named_id: String, base_id: String = "nhan") -> String:
	return db.add("items", {
		"kind": "artifact",
		"named": named_id,
		"name": named_id,
		"base": base_id,
		"element": "",
		"attack": 0.0,
		"defense": 0.0,
		"affixes": [],
		"modifiers": [],
		"owner_id": owner_id,
		"value": 100,
	})


func test_reverse_index_lookup_and_null_guards() -> void:
	var gd: GameData = game_data()
	assert_eq(ItemSets.set_of(gd, "bt-jade-vessel"), "bt-regalia", "set_of resolves piece to set")
	assert_eq(ItemSets.set_of(gd, "unknown-piece-id"), "", "unknown piece returns empty string")
	assert_eq(ItemSets.set_of(null, "bt-jade-vessel"), "", "null GameData returns empty string")
	assert_eq(ItemSets.set_of(gd, ""), "", "empty piece returns empty string")

	var def: Dictionary = ItemSets.set_def(gd, "bt-black-and-white")
	assert_false(def.is_empty(), "known set_def returns non-empty Dictionary")
	assert_eq(ItemSets.set_def(gd, "unknown-set-id"), {}, "unknown set_def returns {}")
	assert_eq(ItemSets.set_def(null, "bt-black-and-white"), {}, "null GameData set_def returns {}")

	var pieces: Array = ItemSets.pieces_of(gd, "bt-regalia")
	assert_eq(pieces, ["bt-jade-vessel", "bt-pavilion-frost-seal", "bt-clear-heart-mirror"], "pieces_of returns set pieces")
	pieces.append("mutated-outside")
	assert_eq(ItemSets.pieces_of(gd, "bt-regalia").size(), 3, "pieces_of returns a shallow copy")


func test_threshold_activation_and_duplicate_or_overflow_exclusion() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var c := TestFixtures.character({"hoa": 50.0}, 60, 2, 0)
	c.id = db.add("people", c.to_dict())

	# 1 piece of bt-black-and-white (requires 2) -> 0 bonus
	var p1: String = _add_named_piece(db, c.id, "bt-ice-knot-needle", "phi_kiem")
	c.equipped = [p1]
	var sh1 := StatSheet.build(c, gd, db, null)
	assert_near(sh1.total("than_thuc_pct"), 0.0, 1e-6, "1 piece of 2-piece set grants 0 set bonus")

	# Duplicate copy of the SAME piece -> still only 1 distinct piece -> 0 bonus
	var p1_dup: String = _add_named_piece(db, c.id, "bt-ice-knot-needle", "nhan")
	c.equipped = [p1, p1_dup]
	var sh_dup := StatSheet.build(c, gd, db, null)
	assert_near(sh_dup.total("than_thuc_pct"), 0.0, 1e-6, "duplicate same-template pieces do not count as 2 distinct pieces")

	# 2 distinct pieces -> activates 2-piece bonus (than_thuc_pct +2)
	var p2: String = _add_named_piece(db, c.id, "bt-black-backed-mirror", "giap")
	c.equipped = [p1, p2]
	var sh2 := StatSheet.build(c, gd, db, null)
	assert_near(sh2.total("than_thuc_pct"), 2.0, 1e-6, "2 distinct pieces activate bt-black-and-white than_thuc_pct +2")
	var sh2_num := StatSheet.build_numeric(c, gd, db, null)
	assert_near(sh2_num.total("than_thuc_pct"), 2.0, 1e-6, "build_numeric matches full StatSheet for 2-piece set")

	# Overflow piece past controlled slots must not activate the set
	var c_low := TestFixtures.character({"hoa": 50.0}, 1, 0, 0)
	c_low.id = db.add("people", c_low.to_dict())
	var filler_w1: String = _add_named_piece(db, c_low.id, "bt-glazed-frost-sword", "phi_kiem")
	var filler_w2: String = _add_named_piece(db, c_low.id, "bt-fisher-sword", "phi_kiem")
	var extra_a: String = _add_named_piece(db, c_low.id, "bt-ice-knot-needle", "phi_kiem")
	var extra_b: String = _add_named_piece(db, c_low.id, "bt-black-backed-mirror", "phi_kiem")
	c_low.equipped = [filler_w1, filler_w2, extra_a, extra_b]
	var assign_ov: Dictionary = EquipSlots.assign(c_low, gd, db, StatSheet.new())
	assert_true((assign_ov.unslotted as Array).has(extra_b), "extra_b is in unslotted overflow")
	var sh_ov := StatSheet.build(c_low, gd, db, null)
	assert_near(sh_ov.total("than_thuc_pct"), 0.0, 1e-6, "overflow piece beyond controlled slots does not activate set")


func test_multi_set_stacking_combines_active_sets() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	# High than_thuc & realm so all 4 pieces fit easily in controlled slots
	var c := TestFixtures.character({"thuy": 60.0}, 95, 3, 0)
	c.id = db.add("people", c.to_dict())

	# Set 1: bt-black-and-white (+2 than_thuc_pct)
	var a1: String = _add_named_piece(db, c.id, "bt-ice-knot-needle", "phi_kiem")
	var a2: String = _add_named_piece(db, c.id, "bt-black-backed-mirror", "giap")
	# Set 2: bt-regalia (2 pieces: +8 linh_luc_pct, +10 tam_ma_resist_pct) + bt-lid-keeper (2 pieces: +5 defense_pct, +5 linh_luc_pct)
	var b1: String = _add_named_piece(db, c.id, "bt-jade-vessel", "nhan")
	var b2: String = _add_named_piece(db, c.id, "bt-pavilion-frost-seal", "ngoc_boi")
	var d1: String = _add_named_piece(db, c.id, "bt-locust-shade-seal", "nhan")
	var d2: String = _add_named_piece(db, c.id, "bt-locust-lid-shield", "thuan")
	c.equipped = [a1, a2, b1, b2, d1, d2]

	var sh := StatSheet.build(c, gd, db, null)
	assert_near(sh.total("than_thuc_pct"), 2.0, 1e-6, "Set 1 contributes +2 than_thuc_pct")
	assert_near(sh.total("linh_luc_pct"), 13.0, 1e-6, "Set 2 (+8) and Set 3 (+5) stack to +13 linh_luc_pct")
	assert_near(sh.total("tam_ma_resist_pct"), 10.0, 1e-6, "Set 2 contributes +10 tam_ma_resist_pct")
	assert_near(sh.total("defense_pct"), 5.0, 1e-6, "Set 3 contributes +5 defense_pct")

	var sh_num := StatSheet.build_numeric(c, gd, db, null)
	assert_near(sh_num.total("linh_luc_pct"), 13.0, 1e-6, "numeric StatSheet also stacks multi-set linh_luc_pct")


func test_mutable_game_data_cache_invalidation_and_clear_cache() -> void:
	ItemSets.clear_cache()
	var gd: GameData = _unfrozen_clone()
	assert_eq(ItemSets.set_of(gd, "bt-jade-vessel"), "bt-regalia", "initial lookup populates mutable cache")

	# Mutate the underlying sets array length in-place
	var sets_f: Dictionary = (gd.file("items_sets") as Dictionary).duplicate(true)
	var arr: Array = (sets_f["sets"] as Array).duplicate(true)
	arr.append({"id": "__in_place_set", "name": "In Place", "pieces": ["__in_place_piece"], "bonuses": []})
	sets_f["sets"] = arr
	gd.registry.set_file("items_sets", sets_f)
	gd.setup(gd.registry)
	assert_eq(ItemSets.set_of(gd, "__in_place_piece"), "__in_place_set", "cache invalidates when items_sets file is replaced")

	# Replace with completely different file having same array length as a single-entry set
	var sets_f2 := {"schema_version": 1, "constants": {"set_bonus_min_pieces": 2}, "sets": [
		{"id": "__custom_a", "name": "A", "pieces": ["__piece_a"], "bonuses": []}
	]}
	gd.registry.set_file("items_sets", sets_f2)
	gd.setup(gd.registry)
	assert_eq(ItemSets.set_of(gd, "__piece_a"), "__custom_a", "cache tracks new file dict identity")
	assert_eq(ItemSets.set_of(gd, "bt-jade-vessel"), "", "stale pieces removed after replacement")

	ItemSets.clear_cache()
	assert_eq(ItemSets.set_of(gd, "__piece_a"), "__custom_a", "rebuilds cleanly after clear_cache()")


func test_thread_safe_concurrent_cache_lookup() -> void:
	ItemSets.clear_cache()
	var gd_mut: GameData = _unfrozen_clone()
	var results: Array = ["", "", "", ""]
	var threads: Array[Thread] = []
	for ti in 4:
		var th := Thread.new()
		threads.append(th)
		var idx: int = ti
		var target_gd: GameData = game_data() if (idx % 2 == 0) else gd_mut
		th.start(func() -> void:
			var ok_all: bool = true
			for _k in 60:
				var sid: String = ItemSets.set_of(target_gd, "bt-jade-vessel")
				var pcs: Array = ItemSets.pieces_of(target_gd, "bt-regalia")
				var def: Dictionary = ItemSets.set_def(target_gd, "bt-regalia")
				if sid != "bt-regalia" or pcs.size() != 3 or def.is_empty():
					ok_all = false
					break
			results[idx] = "ok" if ok_all else "fail"
		)
	for th in threads:
		th.wait_to_finish()
	for ti in 4:
		assert_eq(results[ti], "ok", "worker thread %d read consistent ItemSets cache" % ti)
