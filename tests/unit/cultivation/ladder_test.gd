extends DaoTestSuite
## Unit coverage for Ladder (level_cost boundaries m <= 1 and climb_growth == 1.0,
## out-of-range realm/stage indices, points_total, stage_first_level, bar_cost, stage_total_cost).


func _unfrozen_clone() -> GameData:
	var base: GameData = game_data()
	var files: Dictionary = {}
	for k in base.registry.files().keys():
		files[str(k)] = base.registry.files()[k]
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files))
	return gd


func test_level_cost_boundaries_m_le_1_and_linear_growth() -> void:
	var gd: GameData = _unfrozen_clone()
	var cr: Dictionary = (gd.file("cultivation_realms") as Dictionary).duplicate(true)
	cr["realms"] = [
		{"id": "single", "name": "Single", "levels": [1, 1], "climb_total": 120.0, "climb_growth": 3.0, "bottleneck_bar": 50.0},
		{"id": "pair", "name": "Pair", "levels": [2, 3], "climb_total": 240.0, "climb_growth": 5.0, "bottleneck_bar": 100.0},
		{"id": "linear", "name": "Linear", "levels": [4, 7], "climb_total": 300.0, "climb_growth": 1.0, "bottleneck_bar": 200.0},
		{"id": "zero_growth", "name": "ZeroGrowth", "levels": [8, 10], "climb_total": 100.0, "climb_growth": 0.0, "bottleneck_bar": null},
	]
	cr["ladder"] = {
		"level_cap": 10,
		"stage_power_step": 0.15,
		"pts_birth": 3,
		"great_breakthrough_bonus": [2, 4, 6],
		"small_breakthrough_bonus": [[0, 0, 1], [1, 1, 2], [2, 2, 3]],
	}
	gd.registry.set_file("cultivation_realms", cr)
	gd.setup(gd.registry)

	assert_near(Ladder.level_cost(gd, 1), 120.0, 1e-6, "m == 0 returns base_cost without div-by-zero")
	assert_near(Ladder.level_cost(gd, 2), 240.0, 1e-6, "m == 1 returns base_cost without div-by-zero")
	assert_near(Ladder.level_cost(gd, 4), 100.0, 1e-6, "climb_growth == 1.0 splits evenly (300 / 3 = 100)")
	assert_near(Ladder.level_cost(gd, 5), 100.0, 1e-6, "climb_growth == 1.0 level 5 == 100")
	assert_near(Ladder.level_cost(gd, 6), 100.0, 1e-6, "climb_growth == 1.0 level 6 == 100")
	assert_near(Ladder.level_cost(gd, 8), 50.0, 1e-6, "climb_growth <= 0.0 falls back to linear (100 / 2 = 50)")
	assert_near(Ladder.level_cost(null, 1), 0.0, 1e-6, "null GameData level_cost returns 0.0")


func test_out_of_range_realm_stage_and_level_clamping() -> void:
	var gd: GameData = game_data()
	var cap: int = int(gd.ladder().get("level_cap", 1))
	var n_realms: int = gd.realms().size()

	assert_eq(Ladder.clamp_level(gd, -50), 1, "negative level clamps to 1")
	assert_eq(Ladder.clamp_level(gd, 0), 1, "zero level clamps to 1")
	assert_eq(Ladder.clamp_level(gd, cap + 999), cap, "over-cap level clamps to level_cap")
	assert_eq(Ladder.clamp_level(null, -3), 1, "null GameData clamp_level floors at 1")

	assert_eq(Ladder.realm_of_level(gd, -10), 0, "negative level maps to realm 0")
	assert_eq(Ladder.realm_of_level(gd, cap + 100), n_realms - 1, "over-cap level maps to final realm")
	assert_eq(Ladder.realm_of_level(null, 5), 0, "null GameData realm_of_level returns 0")

	assert_eq(Ladder.band(gd, -1), Ladder.band(gd, 0), "negative realm_idx clamps to realm 0 band")
	assert_eq(Ladder.band(gd, 999), Ladder.band(gd, n_realms - 1), "oversized realm_idx clamps to final realm band")
	assert_eq(Ladder.band(null, 0), [1, 1], "null GameData band returns [1, 1]")

	# stage_first_level handles negative and > GREAT_PERFECTION stage indices safely
	var b0: Array = Ladder.band(gd, 0)
	assert_eq(Ladder.stage_first_level(gd, 0, -2), int(b0[0]), "negative stage returns realm band lo")
	assert_eq(Ladder.stage_first_level(gd, 0, 99), int(b0[1]), "stage > 3 clamps to Great Perfection (band hi)")
	assert_eq(Ladder.stage_first_level(gd, 999, 2), Ladder.stage_first_level(gd, n_realms - 1, 2), "out-of-range realm_idx clamps to final realm in stage_first_level")

	# stage_mult is geometric (1 + stage_power_step)^stage and clamps stage to 0..GREAT_PERFECTION
	var step: float = float(gd.ladder().get("stage_power_step", 0.0))
	assert_near(Ladder.stage_mult(gd, 0), 1.0, 1e-6, "stage 0 mult is 1.0")
	assert_near(Ladder.stage_mult(gd, 1), 1.0 + step, 1e-6, "stage 1 mult is (1+step)^1")
	assert_near(Ladder.stage_mult(gd, 2), pow(1.0 + step, 2.0), 1e-6, "stage 2 mult is (1+step)^2")
	assert_near(Ladder.stage_mult(gd, 3), pow(1.0 + step, 3.0), 1e-6, "stage 3 mult is (1+step)^3")
	assert_near(Ladder.stage_mult(gd, -3), 1.0, 1e-6, "negative stage clamps to 0 (mult 1.0)")
	assert_near(Ladder.stage_mult(gd, 99), Ladder.stage_mult(gd, Ladder.GREAT_PERFECTION), 1e-6, "stage > 3 clamps to GREAT_PERFECTION")
	assert_near(Ladder.stage_mult(null, 2), 1.0, 1e-6, "null GameData stage_mult returns 1.0")

	# bar_cost & layer_of_level edge behavior
	assert_near(Ladder.bar_cost(gd, n_realms - 1), 0.0, 1e-6, "final realm has 0 bar_cost")
	assert_near(Ladder.bar_cost(gd, 999), 0.0, 1e-6, "out-of-range realm bar_cost returns 0.0")
	assert_eq(Ladder.layer_of_level(gd, 5), 5, "Qi Refining layer equals level")
	assert_eq(Ladder.layer_of_level(gd, int(Ladder.band(gd, 1)[0])), 0, "realm 1 returns layer 0")


func test_stage_first_level_stage_total_cost_and_points_total() -> void:
	var gd: GameData = game_data()
	var n_realms: int = gd.realms().size()
	for ri in n_realms:
		var b: Array = Ladder.band(gd, ri)
		var l0: int = Ladder.stage_first_level(gd, ri, 0)
		var l1: int = Ladder.stage_first_level(gd, ri, 1)
		var l2: int = Ladder.stage_first_level(gd, ri, 2)
		var l3: int = Ladder.stage_first_level(gd, ri, 3)
		assert_eq(l0, int(b[0]), "realm %d stage 0 starts at band lo" % ri)
		assert_eq(l3, int(b[1]), "realm %d Great Perfection starts at band hi" % ri)
		assert_true(l0 <= l1 and l1 <= l2 and l2 <= l3, "realm %d stage_first_level monotonic" % ri)
		assert_eq(Ladder.stage_of_level(gd, l3), Ladder.GREAT_PERFECTION, "realm %d band hi is Great Perfection" % ri)

	# stage_total_cost matches sum of level_cost across stage levels, and bar_cost at GREAT_PERFECTION
	var sum_s0: float = 0.0
	for lvl in range(Ladder.stage_first_level(gd, 1, 0), Ladder.stage_first_level(gd, 1, 1)):
		sum_s0 += Ladder.level_cost(gd, lvl)
	assert_near(Ladder.stage_total_cost(gd, 1, 0), sum_s0, 1e-6, "stage_total_cost sums stage levels")
	assert_near(Ladder.stage_total_cost(gd, 1, Ladder.GREAT_PERFECTION), Ladder.bar_cost(gd, 1), 1e-6, "stage 3 total equals bar_cost")

	# points_total is strictly increasing across levels and matches pts_birth at level 1
	assert_eq(Ladder.points_total(null, 10), 0, "null GameData points_total returns 0")
	var pts_birth: int = int(gd.ladder().get("pts_birth", 0))
	assert_eq(Ladder.points_total(gd, 1), pts_birth, "level 1 points_total equals pts_birth")
	var prev: int = Ladder.points_total(gd, 1)
	var cap: int = int(gd.ladder().get("level_cap", 1))
	for lvl in range(2, cap + 1):
		var cur: int = Ladder.points_total(gd, lvl)
		assert_true(cur > prev, "points_total strictly increases at level %d (%d -> %d)" % [lvl, prev, cur])
		prev = cur
