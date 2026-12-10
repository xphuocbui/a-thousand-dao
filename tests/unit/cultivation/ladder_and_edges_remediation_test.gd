extends DaoTestSuite
## Regression & remediation tests for Story 004 (Ladder, ProgressionEdges, CongPhap multi-file cache).


func _unfrozen_clone() -> GameData:
	var base: GameData = game_data()
	var files: Dictionary = {}
	for k in base.registry.files().keys():
		files[str(k)] = base.registry.files()[k]
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files))
	return gd


func test_ladder_edge_cases_m_le_1_and_climb_growth_one() -> void:
	var gd: GameData = _unfrozen_clone()
	var cr: Dictionary = (gd.file("cultivation_realms") as Dictionary).duplicate(true)
	cr["realms"] = [
		{"id": "single", "name": "Single", "levels": [1, 1], "climb_total": 100.0, "climb_growth": 2.0},
		{"id": "two", "name": "Two", "levels": [2, 3], "climb_total": 200.0, "climb_growth": 1.0},
		{"id": "linear", "name": "Linear", "levels": [4, 7], "climb_total": 300.0, "climb_growth": 1.0},
	]
	cr["ladder"] = {"level_cap": 7, "stage_power_step": 0.1, "pts_birth": 2, "great_breakthrough_bonus": [], "small_breakthrough_bonus": []}
	gd.registry.set_file("cultivation_realms", cr)
	gd.setup(gd.registry)

	assert_near(Ladder.level_cost(gd, 1), 100.0, 1e-6, "m == 0 returns base climb_total without div-by-zero")
	assert_near(Ladder.level_cost(gd, 2), 200.0, 1e-6, "m == 1 returns base climb_total without div-by-zero")
	assert_near(Ladder.level_cost(gd, 4), 100.0, 1e-6, "climb_growth == 1.0 uses linear spacing (300 / 3 = 100)")
	assert_false(is_nan(Ladder.level_cost(gd, 5)), "linear level_cost never produces NaN")
	assert_eq(Ladder.points_total(gd, 7), 8, "points_total handles empty great/small bonus arrays safely")
	assert_near(Ladder.stage_mult(gd, 2), 1.21, 1e-9, "geometric stage_mult at stage 2 with step=0.1 is 1.1^2 = 1.21")
	assert_near(Ladder.stage_mult(gd, 3), 1.331, 1e-9, "geometric stage_mult at stage 3 with step=0.1 is 1.1^3 = 1.331")


func test_progression_edges_empty_perks_and_steps() -> void:
	var gd: GameData = _unfrozen_clone()
	var ce: Dictionary = (gd.file("character_edges") as Dictionary).duplicate(true)
	ce["perks"] = []
	var npc_d: Dictionary = (ce["npc"] as Dictionary).duplicate(true)
	npc_d["gate_steps"] = []
	npc_d["blessing"] = {"chance": 1.0, "weight": 0.25}
	ce["npc"] = npc_d
	gd.registry.set_file("character_edges", ce)
	gd.setup(gd.registry)

	var c := TestFixtures.character({"kim": 60.0}, 50, 0, 0)
	ProgressionEdges.assign_npc_edges(c, gd, rng(1))
	assert_true(c.perks.is_empty(), "assign_npc_edges handles empty perks cleanly")

	var b: Breakdown = ProgressionEdges.npc_step_chance(c.to_dict(), gd)
	assert_near(b.total, 0.0, 1e-6, "npc_step_chance handles empty gate_steps cleanly")


func test_cong_phap_multi_file_cache_invalidation() -> void:
	var gd: GameData = _unfrozen_clone()
	var _c0: Dictionary = CongPhap._cfg(gd)
	var el_copy: Dictionary = (gd.elements_file() as Dictionary).duplicate(true)
	el_copy["cycle"] = ["hoa", "tho", "kim", "thuy", "moc"]
	gd.registry.set_file("character_elements", el_copy)
	gd.setup(gd.registry)
	var c1: Dictionary = CongPhap._cfg(gd)
	var hidx: Dictionary = c1["harmony_idx"] as Dictionary
	assert_eq(Array(hidx["hoa"]), [0], "CongPhap cache invalidates on secondary character_elements replacement")
