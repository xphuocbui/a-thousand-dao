extends DaoTestSuite
## FighterCompiler (ADR-0001 decision 2): the reference fighters come from game data, written by the design tool from
## fight.py's own definitions, and fight exactly as the parity fixtures built from the same path do.


func test_every_reference_fighter_loads_at_every_realm() -> void:
	var gd := game_data()
	for kind in ["typical", "top_end", "top_end_the_tu"]:
		for r in 5:
			var errors: Array = []
			var p: FighterProfile = FighterCompiler.from_data(kind, r, gd, errors)
			assert_true(p != null and errors.is_empty(), "%s realm %d loads: %s" % [kind, r, "; ".join(errors)])
			if p != null:
				assert_eq(p.realm, r, "%s realm %d has its realm" % [kind, r])
				assert_eq(p.arts.size(), 3, "%s realm %d carries the reference kit" % [kind, r])


func test_an_unknown_reference_fighter_is_refused_by_name() -> void:
	var errors: Array = []
	assert_true(FighterCompiler.from_data("dragon", 0, game_data(), errors) == null, "refused")
	assert_true("; ".join(errors).contains("dragon"), "names it")
	var errors2: Array = []
	assert_true(FighterCompiler.from_data("typical", 7, game_data(), errors2) == null, "realm 7 refused")


func test_the_constants_come_through_game_data() -> void:
	var gd := game_data()
	var k: CombatConstants = CombatConstants.from_game_data(gd)
	var direct: CombatConstants = CombatConstants.from_dict(gd.file("combat_engine"))
	assert_true(k.errors.is_empty(), "loads through GameData")
	assert_eq(k.pulse_ms, direct.pulse_ms, "the same constants as the file read directly")
	assert_eq(k.time_limit_ms, direct.time_limit_ms, "the same constants as the file read directly")
	var cc_script: Script = CombatConstants
	var has_load_file := false
	for m in cc_script.get_script_method_list():
		if str((m as Dictionary).get("name", "")) == "load_file":
			has_load_file = true
			break
	assert_false(has_load_file, "retired load_file() static method is absent")


func test_a_data_built_typical_mirror_fights_as_its_parity_fixture() -> void:
	# The game-data typical enemy and the t6 parity fixture come from the same fight.py path, so a fight between them
	# at the same seed must be identical, row for row.
	var gd := game_data()
	var k: CombatConstants = CombatConstants.from_game_data(gd)
	var errors: Array = []
	var pa: FighterProfile = FighterCompiler.from_data("typical", 2, gd, errors)
	var pb: FighterProfile = FighterCompiler.from_data("typical", 2, gd, errors)
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/parity/expected/t6_typical_mirror_r2.json"))
	var loader := FighterProfileLoader.new(k)
	var fa: FighterProfile = loader.from_sim_build(doc.a, "a")
	var fb: FighterProfile = loader.from_sim_build(doc.b, "b")
	assert_true(errors.is_empty() and loader.errors.is_empty(), "both load")
	for s in 10:
		var r1: FightResult = Fight.new(pa, pb, k, s, Fight.Order.COIN, true).run()
		var r2: FightResult = Fight.new(fa, fb, k, s, Fight.Order.COIN, true).run()
		assert_eq(r1.t_ms, r2.t_ms, "seed %d: same end" % s)
		assert_eq(r1.log_rows.size(), r2.log_rows.size(), "seed %d: same rows" % s)


func test_apply_art_guards_and_plain_order_deterministic_reordering_and_guards() -> void:
	var gd := game_data()
	var base_build := {
		"arts": [
			{"id": "art_a", "c": 1.0, "guards": [{"read": "own.qi_share", "op": ">=", "value": 0.2}]},
			{"id": "art_tal", "is_talisman": true, "c": 1.0},
			{"id": "art_b", "c": 1.2},
			{"id": "art_c", "c": 1.5},
			{"id": "art_esc", "free_slot_kind": "escape", "c": 0.0},
		]
	}
	# Empty guards and plain_order leave build dict completely untouched.
	var untouched: Dictionary = base_build.duplicate(true)
	FighterCompiler.apply_art_guards_and_plain_order_to_build(untouched, {}, [], gd)
	assert_eq(untouched, base_build, "empty guards and plain_order leave build dict untouched")

	# Valid guards + fight.time alias + plain_order reorder only regular arts while pinning talismans and free slots.
	var d1: Dictionary = base_build.duplicate(true)
	var d2: Dictionary = base_build.duplicate(true)
	var guards := {
		"art_a": [{"read": "fight.time", "op": ">=", "value": 5.0}],
		"art_b": [
			{"read": "time", "op": ">=", "value": 1.0},
			{"read": "time", "op": "<=", "value": 10.0},
			{"read": "own.hp_share", "op": "<=", "value": 0.8},
		], # > MAX_USER_ART_GUARDS (2) -> rejected cleanly
		"art_c": [{"read": "foe.hp_share", "op": "<=", "value": 0.5}],
		"art_tal": [{"read": "time", "op": ">=", "value": 1.0}], # non-regular talisman ignored
	}
	var order := ["art_c", "art_a"]
	FighterCompiler.apply_art_guards_and_plain_order_to_build(d1, guards, order, gd)
	FighterCompiler.apply_art_guards_and_plain_order_to_build(d2, guards, order, gd)
	assert_eq(d1, d2, "apply_art_guards_and_plain_order_to_build is deterministic")

	var ids: Array = (d1["arts"] as Array).map(func(a): return str((a as Dictionary).get("id", "")))
	assert_eq(ids, ["art_c", "art_tal", "art_a", "art_b", "art_esc"], "plain_order reorders regular slots and keeps talisman/free-slot pinned")

	var art_c: Dictionary = d1["arts"][0]
	assert_true(bool(art_c.get("has_user_guard", false)), "art_c tagged with has_user_guard")
	assert_eq(Array(art_c.get("guards", [])).size(), 1, "art_c received 1 compiled guard")

	var art_tal: Dictionary = d1["arts"][1]
	assert_false(bool(art_tal.get("has_user_guard", false)), "talisman ignores user art_guards")
	assert_false(art_tal.has("guards"), "talisman gets no guards appended")

	var art_a: Dictionary = d1["arts"][2]
	assert_true(bool(art_a.get("has_user_guard", false)), "art_a tagged with has_user_guard")
	var a_guards: Array = Array(art_a.get("guards", []))
	assert_eq(a_guards.size(), 2, "art_a preserves existing mandatory guard and appends user guard")
	assert_eq(str(a_guards[0].read), "own.qi_share", "mandatory guard kept first")
	assert_eq(str(a_guards[1].read), "time", "fight.time alias normalized to time")

	var art_b: Dictionary = d1["arts"][3]
	assert_false(bool(art_b.get("has_user_guard", false)), "over-cap (>2) guard spec skipped without mutating art_b")
	assert_false(art_b.has("guards"), "invalid guard spec leaves art_b unguarded")
