extends DaoTestSuite
## Unit & live combat tests for compile-time `art_tag_grant` across BuildFileCompiler,
## FighterProfileLoader, NativeFightPack, and C++17 fight_core (`build_compiler.hpp` / `effect_runner.hpp`).

const TEST_EFF_NAME := "Test Gale-Edge Sword Heart"
const LIVE_EFF_NAME := "Gale-Edge Sword Heart"
const SA := FightProbeAdapter.SIDE_A
const SB := FightProbeAdapter.SIDE_B


func after_test() -> void:
	FightBackend.reset_for_tests()
	BuildFileCompiler.clear_cache()


func _gd_with_art_tag_grant() -> GameData:
	var base: GameData = game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	var patched_eff: Dictionary = base.file("combat_effects").duplicate(true)
	if not (patched_eff.get("effects") is Dictionary):
		patched_eff["effects"] = {}
	(patched_eff["effects"] as Dictionary)[TEST_EFF_NAME] = {
		"art_tag_grant": [
			{
				"if_tag": "metal",
				"add_tags": ["wind", "phong"],
				"also_element": "wind",
			}
		],
	}
	files_copy["combat_effects"] = patched_eff
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	return gd


static func _base_metal_build(extra: Dictionary = {}) -> Dictionary:
	var bf := {
		"name": "gale_edge_tester",
		"realm": 1,
		"layers": [0, 0, 0, 0, 0],
		"n_body": 1.0,
		"n_qi": 2.0,
		"arts": [
			{"lib": "quick-draw-cut"},
			{"lib": "through-the-mountain"},
			{"lib": "ask"},
		],
	}
	for k in extra:
		bf[k] = extra[k]
	return bf


static func _target_dummy_build() -> Dictionary:
	return {
		"name": "dummy_target",
		"realm": 1,
		"layers": [0, 0, 0, 0, 0],
		"n_body": 2.5,
		"n_qi": 1.0,
		"ward": {"model": "drain", "ws_base": 0.0, "payload": 0.0, "block": 0.0},
		"arts": [
			{"id": "poke", "c_art": 0.25, "cost_share": 0.02, "cooldown": 4.0, "element": "earth", "kind": "phys"},
		],
	}


func test_art_tag_grant_compile_tags_and_extra_elements_with_live_check() -> void:
	var gd: GameData = _gd_with_art_tag_grant()
	var bf: Dictionary = _base_metal_build({"tech_effects": [TEST_EFF_NAME]})
	# Also add a custom element-only metal art (no "metal" tag) to verify if_tag matches art.element too.
	(bf["arts"] as Array).append({
		"id": "elem_only_metal",
		"c_art": 1.2,
		"cost_share": 0.02,
		"cooldown": 2.0,
		"element": "metal",
		"kind": "phys",
		"tags": ["sword"],
	})

	var bfc := BuildFileCompiler.new(gd)
	var rec: Dictionary = bfc.compile(bf)
	assert_true(bfc.errors.is_empty(), "BuildFileCompiler errors: %s" % "; ".join(bfc.errors))
	assert_eq((rec.arts as Array).size(), 4, "all 4 arts compiled")

	var by_name: Dictionary = {}
	for raw_a in rec.arts as Array:
		var ad: Dictionary = raw_a as Dictionary
		by_name[str(ad.name)] = ad

	for metal_id in ["quick-draw-cut", "through-the-mountain", "elem_only_metal"]:
		var ma: Dictionary = by_name[metal_id] as Dictionary
		var mtags: Array = Array(ma.get("tags", []))
		assert_true("wind" in mtags, "%s gains 'wind' tag" % metal_id)
		assert_true("phong" in mtags, "%s gains 'phong' tag" % metal_id)
		assert_eq(str(ma.get("element", "")), "metal", "%s keeps primary element 'metal'" % metal_id)
		assert_eq(str(ma.get("dtype", "")), "phys", "%s keeps physical dtype" % metal_id)
		var mextra: Array = Array(ma.get("extra_elements", []))
		assert_true("wind" in mextra, "%s records extra_element 'wind'" % metal_id)

	var ask_art: Dictionary = by_name["ask"] as Dictionary
	var ask_tags: Array = Array(ask_art.get("tags", []))
	assert_false("wind" in ask_tags, "non-metal art 'ask' does NOT gain 'wind' tag")
	assert_false("phong" in ask_tags, "non-metal art 'ask' does NOT gain 'phong' tag")
	assert_false(ask_art.has("extra_elements"), "non-metal art 'ask' has no extra_elements")

	# Verify FighterCompiler.from_build_file -> ArtDef & ArtDef.ctx parity
	var fc_rep: Array = []
	var fc_errs: Array = []
	var prof: FighterProfile = FighterCompiler.from_build_file(bf, gd, fc_rep, fc_errs)
	assert_true(prof != null and fc_errs.is_empty(), "FighterCompiler.from_build_file clean: %s" % "; ".join(fc_errs))
	var prof_qdc: ArtDef = prof.arts[0]
	assert_eq(String(prof_qdc.element), "metal")
	assert_true(&"wind" in prof_qdc.tags and &"phong" in prof_qdc.tags, "ArtDef.tags carries granted tags")
	assert_true(&"wind" in prof_qdc.extra_elements, "ArtDef.extra_elements carries 'wind'")
	assert_true("wind" in Array(prof_qdc.ctx.get("extra_elements", [])), "ArtDef.ctx carries extra_elements")
	var prof_ask: ArtDef = prof.arts[2]
	assert_false(&"wind" in prof_ask.tags, "ArtDef 'ask' has no 'wind' tag")
	assert_true(prof_ask.extra_elements.is_empty(), "ArtDef 'ask' has empty extra_elements")

	# Verify native C++ compile_build_file accepts the exact same build cleanly
	var c_errs: Array = []
	var np: RefCounted = FightBackend.compile_build_file(gd, bf, c_errs)
	assert_true(np != null and c_errs.is_empty(), "FightBackend.compile_build_file clean: %s" % "; ".join(c_errs))

	# If live "Gale-Edge Sword Heart" is present in assets/data/combat_effects.json, verify it too.
	var live_gd: GameData = game_data()
	var live_effs: Dictionary = live_gd.file("combat_effects").get("effects", {})
	if live_effs.has(LIVE_EFF_NAME):
		var live_bf: Dictionary = _base_metal_build({"tech_effects": [LIVE_EFF_NAME]})
		var live_bfc := BuildFileCompiler.new(live_gd)
		var live_rec: Dictionary = live_bfc.compile(live_bf)
		assert_true(live_bfc.errors.is_empty(), "Live %s compiles cleanly: %s" % [LIVE_EFF_NAME, "; ".join(live_bfc.errors)])
		var live_qdc: Dictionary = (live_rec.arts as Array)[0] as Dictionary
		assert_true("wind" in Array(live_qdc.get("tags", [])), "Live %s grants 'wind' to quick-draw-cut" % LIVE_EFF_NAME)
		assert_true("wind" in Array(live_qdc.get("extra_elements", [])), "Live %s grants extra_element 'wind'" % LIVE_EFF_NAME)
		var live_cerrs: Array = []
		var live_np: RefCounted = FightBackend.compile_build_file(live_gd, live_bf, live_cerrs)
		assert_true(live_np != null and live_cerrs.is_empty(), "Live %s compiles in C++: %s" % [LIVE_EFF_NAME, "; ".join(live_cerrs)])


func test_phong_scoped_attack_and_speed_boost_metal_art_in_live_combat() -> void:
	var gd: GameData = _gd_with_art_tag_grant()
	var k: CombatConstants = CombatConstants.from_game_data(gd)
	var mods := [
		{"key": "attack_pct", "value": 50.0, "scope": ["phong"]},
		{"key": "art_speed_pct", "value": 40.0, "scope": ["phong"]},
	]
	var bf_without := {
		"name": "metal_no_grant",
		"realm": 1,
		"layers": [0, 0, 0, 0, 0],
		"n_body": 2.0,
		"n_qi": 3.0,
		"modifiers": mods.duplicate(true),
		"arts": [{"lib": "quick-draw-cut"}],
	}
	var bf_with: Dictionary = bf_without.duplicate(true)
	bf_with["name"] = "metal_with_grant"
	bf_with["tech_effects"] = [TEST_EFF_NAME]
	var bf_dummy: Dictionary = _target_dummy_build()

	# Path A: Direct C++ FightBackend.compile_build_file
	var errs: Array = []
	var na_off: RefCounted = FightBackend.compile_build_file(gd, bf_without, errs)
	var na_on: RefCounted = FightBackend.compile_build_file(gd, bf_with, errs)
	var nb: RefCounted = FightBackend.compile_build_file(gd, bf_dummy, errs)
	assert_true(errs.is_empty() and na_off != null and na_on != null and nb != null,
		"C++ compile_build_file failed: %s" % "; ".join(errs))

	var res_off: FightResult = FightBackend.run(na_off, nb, k, 4242, Fight.Order.FIXED)
	var res_on: FightResult = FightBackend.run(na_on, nb, k, 4242, Fight.Order.FIXED)
	assert_true(res_off != null and res_on != null, "both native fights completed")
	assert_eq(res_on.winner, FightResult.Winner.A, "attacker with art_tag_grant wins")
	assert_true(res_on.t_ms < res_off.t_ms,
		"phong +50%% attack_pct & +40%% art_speed_pct wins faster with art_tag_grant (%d ms vs %d ms)" % [res_on.t_ms, res_off.t_ms])

	# Verify DPS (dealt / seconds) is substantially higher with art_tag_grant active
	var dps_off: float = res_off.a_end.dealt / maxf(0.001, res_off.seconds)
	var dps_on: float = res_on.a_end.dealt / maxf(0.001, res_on.seconds)
	assert_true(dps_on > dps_off * 1.4,
		"DPS with phong boost + art_tag_grant (%.2f) must exceed unboosted (%.2f) by >40%%" % [dps_on, dps_off])

	# Path B: GDScript FighterCompiler.from_build_file -> NativeFightPack parity
	var gd_errs: Array = []
	var fp_off: FighterProfile = FighterCompiler.from_build_file(bf_without, gd, [], gd_errs)
	var fp_on: FighterProfile = FighterCompiler.from_build_file(bf_with, gd, [], gd_errs)
	var fp_b: FighterProfile = FighterCompiler.from_build_file(bf_dummy, gd, [], gd_errs)
	assert_true(gd_errs.is_empty() and fp_off != null and fp_on != null and fp_b != null,
		"FighterCompiler.from_build_file failed: %s" % "; ".join(gd_errs))

	var res_fp_off: FightResult = FightBackend.run(fp_off, fp_b, k, 4242, Fight.Order.FIXED)
	var res_fp_on: FightResult = FightBackend.run(fp_on, fp_b, k, 4242, Fight.Order.FIXED)
	assert_eq(res_fp_off.t_ms, res_off.t_ms, "GDScript-pack vs C++-compile parity without art_tag_grant (t_ms)")
	assert_eq(res_fp_on.t_ms, res_on.t_ms, "GDScript-pack vs C++-compile parity with art_tag_grant (t_ms)")
	assert_near(res_fp_on.a_end.dealt, res_on.a_end.dealt, 1e-6, "GDScript-pack vs C++-compile parity with art_tag_grant (dealt)")

	# Verify primary Metal ("kim") modifiers STILL apply alongside "phong" modifiers!
	var bf_both: Dictionary = bf_with.duplicate(true)
	(bf_both["modifiers"] as Array).append({"key": "attack_pct", "value": 50.0, "scope": ["kim"]})
	var na_both: RefCounted = FightBackend.compile_build_file(gd, bf_both, errs)
	assert_true(na_both != null and errs.is_empty())
	var res_both: FightResult = FightBackend.run(na_both, nb, k, 4242, Fight.Order.FIXED)
	assert_true(res_both.t_ms < res_on.t_ms or res_both.a_end.dealt > res_on.a_end.dealt,
		"primary kim modifier still stacks on top of phong modifier when art_tag_grant is active")


func test_wind_tag_triggered_effect_fires_only_with_art_tag_grant() -> void:
	var gd: GameData = _gd_with_art_tag_grant()
	var k: CombatConstants = CombatConstants.from_game_data(gd)
	var wind_trigger_fx := [
		{
			"id": "wind_art_fired_trigger",
			"on": "art_fired",
			"filter": {"tags": ["wind"]},
			"do": [
				{"counter": {"id": "wind_casts", "add": 1}},
				{"gain_qi": {"share": 0.05}},
			],
		}
	]
	var bf_without := {
		"name": "trigger_no_grant",
		"realm": 1,
		"layers": [0, 0, 0, 0, 0],
		"n_body": 2.0,
		"n_qi": 2.0,
		"counters": [{"id": "wind_casts"}],
		"effects": wind_trigger_fx.duplicate(true),
		"arts": [{"lib": "quick-draw-cut"}],
	}
	var bf_with: Dictionary = bf_without.duplicate(true)
	bf_with["name"] = "trigger_with_grant"
	bf_with["tech_effects"] = [TEST_EFF_NAME]
	var bf_dummy: Dictionary = _target_dummy_build()

	# Verify via FightBackend.run with log enabled (works in both debug and release builds)
	var errs: Array = []
	var na_off: RefCounted = FightBackend.compile_build_file(gd, bf_without, errs)
	var na_on: RefCounted = FightBackend.compile_build_file(gd, bf_with, errs)
	var nb: RefCounted = FightBackend.compile_build_file(gd, bf_dummy, errs)
	assert_true(errs.is_empty() and na_off != null and na_on != null and nb != null)

	var r_off: FightResult = FightBackend.run(na_off, nb, k, 777, Fight.Order.FIXED, {}, true)
	var r_on: FightResult = FightBackend.run(na_on, nb, k, 777, Fight.Order.FIXED, {}, true)
	assert_true(r_off != null and r_on != null)
	assert_true(r_off.a_end.fired[0] > 0 and r_on.a_end.fired[0] > 0, "quick-draw-cut fired in both fights")

	var count_trigger_logs := func(rows: Array[FightLogRow]) -> int:
		var n := 0
		for row: FightLogRow in rows:
			if row.kind == FightLogRow.Kind.EFFECT and row.art_id == &"wind_art_fired_trigger":
				n += 1
		return n

	assert_eq(count_trigger_logs.call(r_off.log_rows), 0,
		"tags:['wind'] art_fired effect must NOT fire on quick-draw-cut without art_tag_grant")
	assert_eq(count_trigger_logs.call(r_on.log_rows), r_on.a_end.fired[0],
		"tags:['wind'] art_fired effect must fire on every quick-draw-cut cast with art_tag_grant")

	# Verify via FightProbe (debug build) on BOTH FighterCompiler.from_build_file and compile_build_file paths
	if FightProbeAdapter.is_available():
		var fp_off: FighterProfile = FighterCompiler.from_build_file(bf_without, gd)
		var fp_on: FighterProfile = FighterCompiler.from_build_file(bf_with, gd)
		var fp_b: FighterProfile = FighterCompiler.from_build_file(bf_dummy, gd)

		var p_off := FightProbeAdapter.create(fp_off, fp_b, k, 777, Fight.Order.FIXED, {}, false)
		p_off.set_t(2000)
		p_off.set_art_ready(SA, 0, 2000)
		p_off.set_basic_ready(SA, 99999)
		p_off.act(SA)
		assert_near(p_off.get_counter(SA, "wind_casts"), 0.0, 1e-9,
			"FightProbe (FighterCompiler path): wind_casts == 0 without art_tag_grant")

		var p_on := FightProbeAdapter.create(fp_on, fp_b, k, 777, Fight.Order.FIXED, {}, false)
		p_on.set_t(2000)
		p_on.set_art_ready(SA, 0, 2000)
		p_on.set_basic_ready(SA, 99999)
		p_on.act(SA)
		assert_near(p_on.get_counter(SA, "wind_casts"), 1.0, 1e-9,
			"FightProbe (FighterCompiler path): wind_casts == 1 with art_tag_grant")

		# Verify FightProbe.matches() directly on ArtDef.ctx with extra_elements
		assert_true(p_on.matches({"element": "wind"}, fp_on.arts[0].ctx),
			"FightProbe.matches recognizes extra_elements:['wind'] on Metal art ctx")
		assert_true(p_on.matches({"element": "metal"}, fp_on.arts[0].ctx),
			"FightProbe.matches preserves primary element:'metal' on Metal art ctx")
		assert_false(p_off.matches({"element": "wind"}, fp_off.arts[0].ctx),
			"FightProbe.matches does NOT match element:'wind' without art_tag_grant")


func test_art_tag_grant_runs_before_only_tag_and_respects_max_ctx_tags() -> void:
	var base: GameData = game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	var patched_eff: Dictionary = base.file("combat_effects").duplicate(true)
	if not (patched_eff.get("effects") is Dictionary):
		patched_eff["effects"] = {}
	var effs: Dictionary = patched_eff["effects"] as Dictionary
	effs[TEST_EFF_NAME] = {
		"art_tag_grant": [
			{
				"if_tag": "metal",
				"add_tags": ["wind", "phong"],
				"also_element": "wind",
			}
		],
	}
	effs["Test Wind Only"] = {"only_tag": "wind"}
	effs["Test Many Tags"] = {
		"art_tag_grant": [
			{
				"if_tag": "metal",
				"add_tags": [
					"t01", "t02", "t03", "t04", "t05", "t06", "t07", "t08",
					"t09", "t10", "t11", "t12", "t13", "t14", "t15", "t16", "t17",
				],
			}
		],
	}
	files_copy["combat_effects"] = patched_eff
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))

	# Metal arts gain "wind" BEFORE only_tag:"wind" runs, so quick-draw-cut survives and ask is filtered out.
	var bf := _base_metal_build({
		"tech_effects": [TEST_EFF_NAME],
		"tree_effects": ["Test Wind Only"],
	})
	var bfc := BuildFileCompiler.new(gd)
	var rec: Dictionary = bfc.compile(bf)
	assert_true(bfc.errors.is_empty(), "only_tag + art_tag_grant compiles cleanly: %s" % "; ".join(bfc.errors))
	assert_eq((rec.arts as Array).size(), 2, "only the 2 Metal arts granted 'wind' survive only_tag:'wind'")
	var kept_ids: Array = []
	for raw_a in rec.arts as Array:
		kept_ids.append(str((raw_a as Dictionary).name))
	assert_true("quick-draw-cut" in kept_ids and "through-the-mountain" in kept_ids)
	assert_false("ask" in kept_ids)

	# Verify C++ compile_build_file matches GDScript (same 2 surviving arts in live fight)
	var k: CombatConstants = CombatConstants.from_game_data(gd)
	var c_errs: Array = []
	var na_cpp: RefCounted = FightBackend.compile_build_file(gd, bf, c_errs)
	var nb_cpp: RefCounted = FightBackend.compile_build_file(gd, _target_dummy_build(), c_errs)
	assert_true(na_cpp != null and nb_cpp != null and c_errs.is_empty(), "C++ compile clean: %s" % "; ".join(c_errs))
	var fp_gd: FighterProfile = FighterCompiler.from_build_file(bf, gd)
	var fp_b: FighterProfile = FighterCompiler.from_build_file(_target_dummy_build(), gd)
	var r_cpp: FightResult = FightBackend.run(na_cpp, nb_cpp, k, 909, Fight.Order.FIXED)
	var r_gd: FightResult = FightBackend.run(fp_gd, fp_b, k, 909, Fight.Order.FIXED)
	assert_eq(r_cpp.a_end.fired.size(), 2, "C++ kept exactly 2 arts after art_tag_grant -> only_tag")
	assert_eq(r_cpp.t_ms, r_gd.t_ms, "C++ and GDScript parity on art_tag_grant -> only_tag fight")

	# Verify MAX_CTX_TAGS (16) cap is respected cleanly in both compilers
	var bf_cap := {
		"name": "cap_test",
		"realm": 1,
		"layers": [0, 0, 0, 0, 0],
		"tech_effects": ["Test Many Tags"],
		"arts": [{"lib": "quick-draw-cut"}],
	}
	var rec_cap: Dictionary = bfc.compile(bf_cap)
	assert_true(bfc.errors.is_empty())
	assert_eq(Array((rec_cap.arts as Array)[0].get("tags", [])).size(), BuildFileCompiler.MAX_CTX_TAGS,
		"art.tags capped at MAX_CTX_TAGS (16)")
	var cap_errs: Array = []
	var np_cap: RefCounted = FightBackend.compile_build_file(gd, bf_cap, cap_errs)
	assert_true(np_cap != null and cap_errs.is_empty(), "C++ handles MAX_CTX_TAGS cap cleanly")

