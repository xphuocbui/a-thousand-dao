extends DaoTestSuite
## Unit coverage for CombatPower.duel() across equal powers, element advantage (via CombatPower.compute),
## realm gaps, khí vận modifiers, win-chance clamping, and edge inputs (zero/negative power, boundary rolls).


func test_duel_equal_powers_and_khi_van_difference() -> void:
	var gd: GameData = game_data()
	var d_eq: Dictionary = CombatPower.duel(1000.0, 1000.0, 50.0, 50.0, gd, rng(1))
	assert_near(float(d_eq.chance), 0.5, 1e-6, "equal power & equal khí vận yields 0.50 win chance")
	assert_eq(bool(d_eq.win), float(d_eq.roll) < float(d_eq.chance), "win matches roll < chance")

	# Khí vận bonus: +10 points * 0.001 = +0.01
	var kv_step: float = float(gd.combat().duel.khi_van_per_point)
	var d_kv: Dictionary = CombatPower.duel(1000.0, 1000.0, 80.0, 30.0, gd, rng(1))
	assert_near(float(d_kv.chance), 0.5 + 50.0 * kv_step, 1e-6, "khí vận advantage adds 50 * khi_van_per_point")

	# Same seed produces identical roll and deterministic outcome
	var d_kv_repeat: Dictionary = CombatPower.duel(1000.0, 1000.0, 80.0, 30.0, gd, rng(1))
	assert_near(float(d_kv_repeat.roll), float(d_kv.roll), 1e-9, "duel roll is deterministic for a fixed RNG seed")
	assert_eq(bool(d_kv_repeat.win), bool(d_kv.win), "duel win is deterministic")


func test_duel_reflects_element_advantage_and_realm_gap() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()

	# Element advantage: Fire cultivator wielding Fire artifact vs non-matching Water artifact
	var c_fire := TestFixtures.character({"hoa": 60.0}, 50, 1, 0)
	c_fire.id = db.add("people", c_fire.to_dict())
	var fire_sword: String = db.add("items", {
		"kind": "artifact", "name": "Fire Blade", "base": "phi_kiem", "element": "hoa",
		"attack": 100.0, "defense": 20.0, "affixes": [], "modifiers": [], "owner_id": c_fire.id,
	})
	var water_sword: String = db.add("items", {
		"kind": "artifact", "name": "Water Blade", "base": "phi_kiem", "element": "thuy",
		"attack": 100.0, "defense": 20.0, "affixes": [], "modifiers": [], "owner_id": c_fire.id,
	})
	c_fire.equipped = [fire_sword]
	var p_match: float = float(CombatPower.compute(c_fire, gd, db, StatSheet.build(c_fire, gd, db, null)).total)
	c_fire.equipped = [water_sword]
	var p_mismatch: float = float(CombatPower.compute(c_fire, gd, db, StatSheet.build(c_fire, gd, db, null)).total)
	assert_true(p_match > p_mismatch, "matching element artifact boosts combat power (%f > %f)" % [p_match, p_mismatch])

	var d_elem: Dictionary = CombatPower.duel(p_match, p_mismatch, 50.0, 50.0, gd, rng(42))
	assert_true(float(d_elem.chance) > 0.5, "element-matched build has >50%% duel win chance vs mismatched twin")

	# Realm gap: Realm 0 vs Realm 3
	var c_low := TestFixtures.character({"kim": 50.0}, 50, 0, 0)
	var c_high := TestFixtures.character({"kim": 50.0}, 50, 3, 2)
	var p_low: float = float(CombatPower.compute(c_low, gd, db, StatSheet.build(c_low, gd, db, null)).total)
	var p_high: float = float(CombatPower.compute(c_high, gd, db, StatSheet.build(c_high, gd, db, null)).total)
	assert_true(p_high > p_low * 10.0, "realm 3 power far exceeds realm 0 power")

	var duel_cfg: Dictionary = gd.combat().duel
	var min_c: float = float(duel_cfg.min_win_chance)
	var max_c: float = float(duel_cfg.max_win_chance)
	var d_uphill: Dictionary = CombatPower.duel(p_low, p_high, 50.0, 50.0, gd, rng(7))
	assert_near(float(d_uphill.chance), min_c, 1e-6, "huge realm disadvantage clamps at min_win_chance")
	var d_downhill: Dictionary = CombatPower.duel(p_high, p_low, 50.0, 50.0, gd, rng(7))
	assert_near(float(d_downhill.chance), max_c, 1e-6, "huge realm advantage clamps at max_win_chance")


func test_duel_edge_inputs_zero_negative_power_and_extreme_khi_van() -> void:
	var gd: GameData = game_data()
	var duel_cfg: Dictionary = gd.combat().duel
	var min_c: float = float(duel_cfg.min_win_chance)
	var max_c: float = float(duel_cfg.max_win_chance)

	# Zero or negative powers clamp to 1.0 internally -> equal ratio (0.5) without NaN or div-by-zero
	var d_zero: Dictionary = CombatPower.duel(0.0, 0.0, 50.0, 50.0, gd, rng(3))
	assert_false(is_nan(float(d_zero.chance)), "zero powers never yield NaN")
	assert_near(float(d_zero.chance), 0.5, 1e-6, "both 0.0 powers clamp to 1.0 -> 0.50 chance")

	var d_neg: Dictionary = CombatPower.duel(-500.0, -10.0, 50.0, 50.0, gd, rng(3))
	assert_near(float(d_neg.chance), 0.5, 1e-6, "negative powers both clamp to 1.0 -> 0.50 chance")

	# Extreme khí vận difference clamps strictly inside [min_win_chance, max_win_chance]
	var d_kv_hi: Dictionary = CombatPower.duel(100.0, 100.0, 2000.0, 0.0, gd, rng(4))
	assert_near(float(d_kv_hi.chance), max_c, 1e-6, "extreme positive khí vận clamps to max_win_chance")
	var d_kv_lo: Dictionary = CombatPower.duel(100.0, 100.0, 0.0, 2000.0, gd, rng(4))
	assert_near(float(d_kv_lo.chance), min_c, 1e-6, "extreme negative khí vận clamps to min_win_chance")
