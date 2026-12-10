extends DaoTestSuite
## Unit tests for A1 Spirit Beast Per-Realm Power Scaling (`combat_rules.json:beast.power_mult_by_realm`):
## verifies per-realm lookup + realm clamping, scalar `power_mult` fallback, floor guard (`<= 0 -> sqrt(0.01) == 0.1`),
## CombatPower parity (`compute`, `compute_total`, `eval_profile`), and 0.0 drift on human builds (including beast tamers).


func _cloned_gd_with_beast_cfg(base_gd: GameData, beast_cfg: Dictionary) -> GameData:
	var files: Dictionary = base_gd.registry.files().duplicate()
	var cr: Dictionary = base_gd.combat().duplicate(true)
	cr["beast"] = beast_cfg.duplicate(true)
	files["combat_rules"] = cr
	var out := GameData.new()
	out.setup(DataRegistry.from_files(files))
	out.freeze()
	return out


func _make_beast(db: WorldDB, realm_index: int, stage: int = 0) -> Character:
	var bid: String = db.add("people", {
		"name": "Test Wild Beast R%d" % realm_index,
		"alive": true,
		"is_beast": true,
		"realm_index": realm_index,
		"stage": stage,
		"tags": ["wolf"],
		"root": {"elements": {"kim": 60.0}, "variants": {}},
		"linh_can": {"elements": {"kim": 60.0}, "variants": {}},
	})
	return Character.from_dict(db.get_record("people", bid))


func test_per_realm_lookup_and_clamping_in_fighter_compiler_and_combat_power() -> void:
	var base_gd: GameData = game_data()
	var arr: Array = Array(base_gd.combat().get("beast", {}).get("power_mult_by_realm", []))
	assert_eq(arr.size(), 5, "shipped combat_rules.json defines 5-realm beast.power_mult_by_realm")
	for i in range(1, arr.size()):
		assert_true(float(arr[i]) >= float(arr[i - 1]),
			"power_mult_by_realm is non-decreasing at index %d (%.4f >= %.4f)" % [i, float(arr[i]), float(arr[i - 1])])

	var custom_pm: Array = [0.7, 3.0, 60.0, 1000.0, 155000.0]
	var gd_custom: GameData = _cloned_gd_with_beast_cfg(base_gd, {
		"power_mult": 1.1,
		"power_mult_by_realm": custom_pm,
	})
	var gd_unit: GameData = _cloned_gd_with_beast_cfg(base_gd, {
		"power_mult": 1.0,
	})
	var db := WorldDB.new()
	var typical: Array = gd_custom.file(FighterCompiler.LIBRARY_FILE).get("typical", [])

	for r in range(5):
		assert_near(FighterCompiler.beast_power_mult(gd_custom, r), float(custom_pm[r]), 1e-9,
			"FighterCompiler.beast_power_mult resolves realm %d" % r)
		var b: Character = _make_beast(db, r, 0)
		var bf: Dictionary = FighterCompiler.character_build_file(b, gd_custom, db, null)
		var expected_m: float = sqrt(float(custom_pm[r]))
		assert_near(float(bf.stage_mult), expected_m, 1e-6, "R%d stage_mult == sqrt(power_mult_by_realm[%d])" % [r, r])
		assert_near(float(bf.n_body), float(typical[r].n_body) * expected_m, 1e-5,
			"R%d n_body == typical.n_body * sqrt(power_mult_by_realm[%d])" % [r, r])

		# CombatPower: compute(), compute_total(), and eval_profile() must all agree and scale by custom_pm[r]
		var sh: StatSheet = StatSheet.build(b, gd_custom, db, null)
		var cp_full: float = float(CombatPower.compute(b, gd_custom, db, sh).total)
		var cp_unit: float = float(CombatPower.compute(b, gd_unit, db, sh).total)
		var cp_fast: Dictionary = CombatPower.compute_total_with_profile(b, gd_custom, db, sh)
		var cp_prof: float = CombatPower.eval_profile(cp_fast.profile, r, 0, b.vitality, true, gd_custom)
		assert_near(cp_full / cp_unit, float(custom_pm[r]), 1e-5, "R%d CombatPower.compute scales by power_mult_by_realm[%d]" % [r, r])
		assert_near(float(cp_fast.total), cp_full, 1e-4, "R%d CombatPower.compute_total matches compute" % r)
		assert_near(cp_prof, cp_full, 1e-4, "R%d CombatPower.eval_profile matches compute" % r)

	# Out-of-bounds realm index clamps cleanly to [0, arr.size() - 1]
	assert_near(FighterCompiler.beast_power_mult(gd_custom, -3), float(custom_pm[0]), 1e-9, "negative realm clamps to 0")
	assert_near(FighterCompiler.beast_power_mult(gd_custom, 99), float(custom_pm[4]), 1e-9, "high realm clamps to 4")


func test_scalar_fallback_when_array_absent_or_empty() -> void:
	var base_gd: GameData = game_data()
	var gd_absent: GameData = _cloned_gd_with_beast_cfg(base_gd, {"power_mult": 2.25})
	var gd_empty: GameData = _cloned_gd_with_beast_cfg(base_gd, {"power_mult": 2.25, "power_mult_by_realm": []})
	var gd_default: GameData = _cloned_gd_with_beast_cfg(base_gd, {})
	var db := WorldDB.new()
	var b: Character = _make_beast(db, 2, 0)

	for gd_case in [gd_absent, gd_empty]:
		assert_near(FighterCompiler.beast_power_mult(gd_case, 2), 2.25, 1e-9, "fallback resolves scalar power_mult=2.25")
		var bf: Dictionary = FighterCompiler.character_build_file(b, gd_case, db, null)
		assert_near(float(bf.stage_mult), 1.5, 1e-6, "fallback stage_mult == sqrt(2.25) == 1.5")
		var sh: StatSheet = StatSheet.build(b, gd_case, db, null)
		var cp_full: float = float(CombatPower.compute(b, gd_case, db, sh).total)
		var cp_fast: float = CombatPower.compute_total(b, gd_case, db, sh)
		assert_near(cp_fast, cp_full, 1e-4, "fallback CombatPower fast path matches compute()")

	assert_near(FighterCompiler.beast_power_mult(gd_default, 2), 1.1, 1e-9, "missing both keys defaults to 1.1")


func test_floor_guard_negative_and_zero_power_mult() -> void:
	var base_gd: GameData = game_data()
	var db := WorldDB.new()
	var typical: Array = base_gd.file(FighterCompiler.LIBRARY_FILE).get("typical", [])
	var b: Character = _make_beast(db, 2, 0)

	var gd_arr_neg: GameData = _cloned_gd_with_beast_cfg(base_gd, {
		"power_mult": 1.1,
		"power_mult_by_realm": [1.0, 1.0, -4.0, 0.0, 1.0],
	})
	var bf_neg: Dictionary = FighterCompiler.character_build_file(b, gd_arr_neg, db, null)
	assert_near(float(bf_neg.stage_mult), 0.1, 1e-6, "negative array entry floors at sqrt(0.01) == 0.1")
	assert_near(float(bf_neg.n_body), float(typical[2].n_body) * 0.1, 1e-5, "n_body uses floored 0.1")

	var b_r3: Character = _make_beast(db, 3, 0)
	var bf_zero: Dictionary = FighterCompiler.character_build_file(b_r3, gd_arr_neg, db, null)
	assert_near(float(bf_zero.stage_mult), 0.1, 1e-6, "zero array entry floors at sqrt(0.01) == 0.1")

	# CombatPower also floors at 0.01 (never negative or zero)
	var sh: StatSheet = StatSheet.build(b, gd_arr_neg, db, null)
	var cp_neg: float = float(CombatPower.compute(b, gd_arr_neg, db, sh).total)
	var cp_fast_neg: float = CombatPower.compute_total(b, gd_arr_neg, db, sh)
	assert_true(cp_neg > 0.0, "CombatPower remains positive under negative power_mult_by_realm")
	assert_near(cp_fast_neg, cp_neg, 1e-4, "CombatPower fast path matches compute() under floor guard")


func test_human_with_companion_beast_unaffected_by_power_mult_by_realm() -> void:
	var base_gd: GameData = game_data()
	var gd_low: GameData = _cloned_gd_with_beast_cfg(base_gd, {
		"power_mult": 1.1,
		"power_mult_by_realm": [1.1, 1.1, 1.1, 1.1, 1.1],
	})
	var gd_high: GameData = _cloned_gd_with_beast_cfg(base_gd, {
		"power_mult": 1.1,
		"power_mult_by_realm": [0.7, 3.0, 60.0, 1000.0, 155000.0],
	})
	var db := WorldDB.new()
	var owner := TestFixtures.character({"kim": 60.0}, 55, 2, 1)
	owner.id = db.add("people", owner.to_dict())
	var comp_id: String = db.add("people", {
		"name": "Companion Wolf",
		"alive": true,
		"is_beast": true,
		"owner_id": owner.id,
		"realm_index": 2,
		"stage": 0,
		"loyalty": 90,
		"active_in_combat": true,
		"tags": ["wolf", "companion"],
		"combat": {"strikes": "kim", "power_share": 0.35},
		"root": {"elements": {"kim": 60.0}, "variants": {}},
	})
	owner.beasts = [comp_id]
	db.put("people", owner.to_dict())

	var sh_low: StatSheet = StatSheet.build(owner, gd_low, db, null)
	var sh_high: StatSheet = StatSheet.build(owner, gd_high, db, null)
	assert_near(
		CombatPower.compute_total(owner, gd_low, db, sh_low),
		CombatPower.compute_total(owner, gd_high, db, sh_high),
		1e-9,
		"human CombatPower (with active companion beast) is 100% invariant to beast.power_mult_by_realm"
	)
	var bf_low: Dictionary = FighterCompiler.character_build_file(owner, gd_low, db, sh_low)
	var bf_high: Dictionary = FighterCompiler.character_build_file(owner, gd_high, db, sh_high)
	assert_eq(JSON.stringify(bf_low), JSON.stringify(bf_high),
		"human FighterCompiler build file (with active companion beast) is bit-identical across power_mult_by_realm changes")
