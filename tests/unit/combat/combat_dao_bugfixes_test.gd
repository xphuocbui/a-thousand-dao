extends DaoTestSuite
## Regression tests for Combat, Dao, Cultivation, Tribulation, Build, and combat_effects.json bugfixes
## (BUG-0008, BUG-0019, BUG-0020, BUG-0021, BUG-0022, BUG-0023, BUG-0024, BUG-0035, BUG-0036, BUG-0037,
## BUG-0038, BUG-0045, BUG-0052).


func test_bug_0008_a_thin_stream_flows_far_cost_red_share() -> void:
	var gd := game_data()
	var effects_d: Dictionary = gd.file("combat_effects").get("effects", {})
	var eff: Dictionary = Dictionary(effects_d.get("A Thin Stream Flows Far", {}))
	assert_false(eff.is_empty(), "A Thin Stream Flows Far present in combat_effects.json")
	var recs: Array = Array(eff.get("records", []))
	assert_eq(recs.size(), 1, "one record on A Thin Stream Flows Far")
	var mod_d: Dictionary = Dictionary(Dictionary(Array(recs[0].get("do", []))[0]).get("mod", {}))
	assert_near(float(mod_d.get("cost_red", 0.0)), 0.2, 1e-9, "cost_red is normalized share 0.2")
	var k := CombatConstants.from_game_data(gd)
	var ec := EffectCompiler.new(k)
	var compiled: EffectDef = ec.compile(recs[0] as Dictionary, "combat_effects", {})
	assert_true(compiled != null and ec.errors.is_empty(), "A Thin Stream Flows Far compiles cleanly: %s" % "; ".join(ec.errors))


func test_bug_0019_prep_choices_array_and_ky_go_clamp() -> void:
	var gd := game_data()
	var bfc := BuildFileCompiler.new(gd)
	var bf := {
		"name": "bug_0019_arr",
		"realm": 2,
		"layers": [1.0, 0.0, 0.0, 0.0, 0.0],
		"arts": [{"lib": "a-branch-in-spring"}],
		"prep_choices": {
			"_situation": "foreseen",
			"kiep_trials": ["half_qi", "seventy_hp"],
			"thien_dao_rule": ["no_refusal"],
			"ky_go_sacrifice": -1,
		},
	}
	var res: Dictionary = bfc.compile(bf)
	assert_true(bfc.errors.is_empty(), "Array prep_choices compile cleanly: %s" % "; ".join(bfc.errors))
	var eff_by_id: Dictionary = {}
	for ef in Array(res.get("effects", [])):
		if ef is Dictionary:
			eff_by_id[str((ef as Dictionary).get("id", ""))] = ef
	assert_true(eff_by_id.has("prep:kiep_trials"), "Array kiep_trials grants prep:kiep_trials passive")
	var kiep_eff: Dictionary = Dictionary(eff_by_id["prep:kiep_trials"])
	var kiep_mod: Dictionary = Dictionary(Dictionary(Array(kiep_eff.get("do", []))[0]).get("mod", {}))
	assert_near(float(kiep_mod.get("L2", 0.0)), 16.0, 1e-9, "2 trials grant +16 L2")
	assert_true(eff_by_id.has("prep:thien_dao_rule:no_refusal"), "Array thien_dao_rule grants no_refusal passive")
	var life: Dictionary = Dictionary(res.get("life", {}))
	assert_near(float(life.get("prep.kiep_trials", -1.0)), 2.0, 1e-9, "prep.kiep_trials populated from Array")
	assert_near(float(life.get("prep.kiep_trials.count", -1.0)), 2.0, 1e-9, "prep.kiep_trials.count == 2")
	assert_near(float(life.get("prep.thien_dao_rule", -1.0)), 1.0, 1e-9, "prep.thien_dao_rule populated from Array")
	assert_near(float(life.get("prep.ky_go_sacrifice", -99.0)), -1.0, 1e-9, "ky_go_sacrifice preserves -1")

	var bf_sac5: Dictionary = bf.duplicate(true)
	bf_sac5.prep_choices["ky_go_sacrifice"] = 5
	var res5: Dictionary = bfc.compile(bf_sac5)
	assert_near(float(Dictionary(res5.get("life", {})).get("prep.ky_go_sacrifice", -99.0)), 5.0, 1e-9, "ky_go_sacrifice preserves 5")

	var bf_sac_bounds: Dictionary = bf.duplicate(true)
	bf_sac_bounds.prep_choices["ky_go_sacrifice"] = 20
	var res20: Dictionary = bfc.compile(bf_sac_bounds)
	assert_near(float(Dictionary(res20.get("life", {})).get("prep.ky_go_sacrifice", -99.0)), 15.0, 1e-9, "ky_go_sacrifice clamps >15 to 15")
	bf_sac_bounds.prep_choices["ky_go_sacrifice"] = -5
	var res_neg5: Dictionary = bfc.compile(bf_sac_bounds)
	assert_near(float(Dictionary(res_neg5.get("life", {})).get("prep.ky_go_sacrifice", -99.0)), -1.0, 1e-9, "ky_go_sacrifice clamps <-1 to -1")

	# Legacy String/int inputs remain supported
	var bf_legacy := {
		"name": "bug_0019_leg",
		"realm": 2,
		"layers": [1.0, 0.0, 0.0, 0.0, 0.0],
		"arts": [{"lib": "a-branch-in-spring"}],
		"prep_choices": {
			"_situation": "foreseen",
			"kiep_trials": 3,
			"thien_dao_rule": "no_refusal",
		},
	}
	var res_leg: Dictionary = bfc.compile(bf_legacy)
	assert_true(bfc.errors.is_empty(), "legacy String/int prep_choices still compile")
	assert_near(float(Dictionary(res_leg.get("life", {})).get("prep.kiep_trials", 0.0)), 3.0, 1e-9)
	assert_true(Array(res_leg.get("effects", [])).any(func(e): return e is Dictionary and str((e as Dictionary).get("id", "")) == "prep:thien_dao_rule:no_refusal"))


func test_bug_0019_prep_choices_array_easy_trial_cap_and_cpp_parity() -> void:
	var gd := game_data()
	var bfc := BuildFileCompiler.new(gd)
	var bf := {
		"name": "bug_0019_parity",
		"realm": 2,
		"layers": [1.0, 0.0, 0.0, 0.0, 0.0],
		"arts": [{"lib": "a-branch-in-spring"}],
		"tree_effects": ["Easy Trial"],
		"prep_choices": {
			"_situation": "foreseen",
			"kiep_trials": ["half_qi", "seventy_hp", "no_pill"],
			"thien_dao_rule": ["no_refusal", "no_escape"],
		},
		"effects": [
			{
				"id": "parity_life_probe",
				"on": "always",
				"if": [
					{"read": "own.life.prep.kiep_trials", "op": "==", "value": 2},
					{"read": "own.life.prep.thien_dao_rule", "op": "==", "value": 1},
				],
				"do": [{"mod": {"L1": 25.0}}],
			},
		],
	}
	var res: Dictionary = bfc.compile(bf)
	assert_true(bfc.errors.is_empty(), "Easy Trial + multi-item Array prep_choices compile cleanly: %s" % "; ".join(bfc.errors))
	var life: Dictionary = Dictionary(res.get("life", {}))
	assert_near(float(life.get("prep.kiep_trials", -1.0)), 2.0, 1e-9, "Easy Trial caps Array kiep_trials 3 -> 2")
	assert_near(float(life.get("prep.kiep_trials.count", -1.0)), 3.0, 1e-9, "prep.kiep_trials.count preserves raw array length 3")
	assert_near(float(life.get("prep.thien_dao_rule", -1.0)), 1.0, 1e-9, "Array thien_dao_rule with >=2 items sets prep.thien_dao_rule == 1.0")
	assert_near(float(life.get("prep.thien_dao_rule.count", -1.0)), 2.0, 1e-9, "prep.thien_dao_rule.count preserves raw array length 2")
	var eff_by_id: Dictionary = {}
	for ef in Array(res.get("effects", [])):
		if ef is Dictionary:
			eff_by_id[str((ef as Dictionary).get("id", ""))] = ef
	assert_true(eff_by_id.has("prep:kiep_trials"), "capped kiep_trials grants passive")
	var kiep_mod: Dictionary = Dictionary(Dictionary(Array(Dictionary(eff_by_id["prep:kiep_trials"]).get("do", []))[0]).get("mod", {}))
	assert_near(float(kiep_mod.get("L2", 0.0)), 16.0, 1e-9, "Easy Trial capped 2 trials grant +16 L2 (not +24)")
	assert_true(eff_by_id.has("prep:thien_dao_rule:no_refusal"), "Array thien_dao_rule grants foe_no_refusal passive")

	# Without Easy Trial, 4 kiep_trials caps at 3.
	var bf_no_easy: Dictionary = bf.duplicate(true)
	bf_no_easy["tree_effects"] = []
	bf_no_easy["prep_choices"]["kiep_trials"] = ["half_qi", "seventy_hp", "no_pill", "fourth_trial"]
	var res_no_easy: Dictionary = bfc.compile(bf_no_easy)
	assert_true(bfc.errors.is_empty(), "4-item kiep_trials compiles cleanly")
	assert_near(float(Dictionary(res_no_easy.get("life", {})).get("prep.kiep_trials", -1.0)), 3.0, 1e-9, "without Easy Trial, Array kiep_trials caps 4 -> 3")

	# Direct C++ FightBackend parity check (when native FightCore is loaded).
	if FightBackend.is_native_available():
		var core: Object = FightBackend.get_core()
		var k := CombatConstants.from_game_data(gd)
		var nk: RefCounted = NativeFightPack.pack_constants_cached(core, k)
		var opp_bf := {
			"name": "bug_0019_opp",
			"realm": 2,
			"layers": [1.0, 0.0, 0.0, 0.0, 0.0],
			"arts": [{"lib": "a-branch-in-spring"}],
		}
		var gd_errs: Array = []
		var gd_report: Array = []
		var prof_gd: FighterProfile = FighterCompiler.from_build_file(bf, gd, gd_report, gd_errs)
		assert_true(prof_gd != null and gd_errs.is_empty(), "GDScript FighterCompiler.from_build_file ok: %s" % "; ".join(gd_errs))
		var pk_gd: Dictionary = NativeFightPack.pack_profile_cached(core, nk, k, prof_gd)
		assert_true(bool(pk_gd.get("ok", false)), "pack GDScript profile ok: %s" % str(pk_gd.get("reason", "")))
		var nat_res: Dictionary = NativeFightPack.compile_build_file_strict(core, nk, gd, bf)
		assert_true(bool(nat_res.get("ok", false)), "C++ compile_build_file ok: %s" % str(nat_res.get("reason", "")))
		var opp_res: Dictionary = NativeFightPack.compile_build_file_strict(core, nk, gd, opp_bf)
		assert_true(bool(opp_res.get("ok", false)), "C++ compile opponent ok: %s" % str(opp_res.get("reason", "")))
		if bool(pk_gd.get("ok", false)) and bool(nat_res.get("ok", false)) and bool(opp_res.get("ok", false)):
			var h_gd: RefCounted = pk_gd["handle"] as RefCounted
			var h_nat: RefCounted = nat_res["handle"] as RefCounted
			var h_opp: RefCounted = opp_res["handle"] as RefCounted
			var raw_gd: Dictionary = FightBackend.run_native_handles(h_gd, h_opp, nk, 1901, Fight.Order.FIXED, {}, false)
			var raw_nat: Dictionary = FightBackend.run_native_handles(h_nat, h_opp, nk, 1901, Fight.Order.FIXED, {}, false)
			assert_eq(str(raw_nat.get("error", "")), "", "C++ fight error empty")
			assert_eq(str(raw_gd.get("error", "")), "", "GDScript-packed fight error empty")
			assert_eq(raw_nat.get("winner"), raw_gd.get("winner"), "C++ vs GDScript winner parity")
			assert_eq(raw_nat.get("ending"), raw_gd.get("ending"), "C++ vs GDScript ending parity")
			assert_eq(raw_nat.get("t_ms"), raw_gd.get("t_ms"), "C++ vs GDScript t_ms parity")
			assert_eq(raw_nat.get("a_end"), raw_gd.get("a_end"), "C++ vs GDScript a_end parity")
			assert_eq(raw_nat.get("b_end"), raw_gd.get("b_end"), "C++ vs GDScript b_end parity")
			if FightProbeAdapter.is_available():
				var p_gd: Object = ClassDB.instantiate(&"FightProbe")
				var p_nat: Object = ClassDB.instantiate(&"FightProbe")
				assert_true(bool(p_gd.call(&"create", h_gd, h_opp, nk, 1901, true, {}, false)), "FightProbe GDScript create ok")
				assert_true(bool(p_nat.call(&"create", h_nat, h_opp, nk, 1901, true, {}, false)), "FightProbe C++ create ok")
				var ec := EffectCompiler.new(k)
				var r_kiep: Dictionary = NativeFightPack._pack_read(ec._read("own.life.prep.kiep_trials", "probe", {}))
				var r_rule: Dictionary = NativeFightPack._pack_read(ec._read("own.life.prep.thien_dao_rule", "probe", {}))
				assert_near(float(p_gd.call(&"eval_read", FightProbeAdapter.SIDE_A, r_kiep, {})), 2.0, 1e-9, "GDScript probe prep.kiep_trials == 2.0")
				assert_near(float(p_nat.call(&"eval_read", FightProbeAdapter.SIDE_A, r_kiep, {})), 2.0, 1e-9, "C++ probe prep.kiep_trials == 2.0")
				assert_near(float(p_gd.call(&"eval_read", FightProbeAdapter.SIDE_A, r_rule, {})), 1.0, 1e-9, "GDScript probe prep.thien_dao_rule == 1.0")
				assert_near(float(p_nat.call(&"eval_read", FightProbeAdapter.SIDE_A, r_rule, {})), 1.0, 1e-9, "C++ probe prep.thien_dao_rule == 1.0")
				assert_near(float(p_nat.call(&"m", FightProbeAdapter.SIDE_A, "L1", {})), float(p_gd.call(&"m", FightProbeAdapter.SIDE_A, "L1", {})), 1e-9, "C++ vs GDScript L1 parity (life probe active)")
				assert_near(float(p_nat.call(&"m", FightProbeAdapter.SIDE_A, "L2", {})), float(p_gd.call(&"m", FightProbeAdapter.SIDE_A, "L2", {})), 1e-9, "C++ vs GDScript L2 parity")


func test_bug_0020_daoway_prep_choice_catalog_fallback() -> void:
	var reg := DataRegistry.new()
	var min_gd := GameData.new()
	min_gd.registry = reg
	var cat: Array = DaoWay.prep_choice_catalog(min_gd)
	var by_id := {}
	for entry in cat:
		if entry is Dictionary:
			by_id[str((entry as Dictionary).get("id", ""))] = entry
	assert_false(by_id.has("thien_dao_rewrite"), "obsolete thien_dao_rewrite removed from fallback")
	assert_true(by_id.has("thien_dao_law"), "thien_dao_law present in fallback")
	assert_true(by_id.has("hoa_paint_ground"), "hoa_paint_ground present in fallback")
	var lh: Dictionary = Dictionary(by_id.get("luan_hoi_path", {}))
	assert_eq(str(lh.get("mode", "")), "int_range", "luan_hoi_path fallback is int_range")
	assert_eq(int(lh.get("min", -1)), 0)
	assert_eq(int(lh.get("max", -1)), 5)
	var kg: Dictionary = Dictionary(by_id.get("ky_go_sacrifice", {}))
	assert_eq(str(kg.get("mode", "")), "int_range", "ky_go_sacrifice fallback is int_range")
	assert_eq(int(kg.get("min", -99)), -1)
	assert_eq(int(kg.get("max", -1)), 15)


func test_bug_0021_typical_kit_backfills_without_dropping_slotted_talisman() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var c := TestFixtures.character({"kim": 60}, 50, 0)
	c.id = "p_tal_keep"
	var items_f := ItemFactory.new(gd)
	var tal: Dictionary = items_f.talisman("hoa_cau", 2)
	tal["owner_id"] = c.id
	db.add("items", tal)
	c.slotted_talismans = [{"template": "hoa_cau", "tier": 0, "guard_spec": [], "free_slot": false}]
	var sh := StatSheet.build_combat(c, gd, db, TestFixtures.tree())
	var report: Array = []
	var bf: Dictionary = FighterCompiler.character_build_file(c, gd, db, sh, report)
	var arts: Array = Array(bf.get("arts", []))
	assert_eq(arts.size(), 3, "1 slotted ordinary talisman + 2 typical-kit backfill arts fill realm 0's 3 slots")
	var found_tal: bool = arts.any(func(a): return a is Dictionary and bool((a as Dictionary).get("is_talisman", false)) and str((a as Dictionary).get("talisman_template", "")) == "hoa_cau")
	assert_true(found_tal, "slotted ordinary talisman hoa_cau preserved in d.arts")
	var bfc := BuildFileCompiler.new(gd)
	var compiled: Dictionary = bfc.compile(bf)
	assert_false(compiled.is_empty(), "compiled build with slotted talisman + typical backfill succeeds: %s" % "; ".join(bfc.errors))


func test_bug_0022_swap_variant_preserves_track_c_hooks() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var tree := TestFixtures.tree()
	var c := TestFixtures.character({"hoa": 60}, 50, 2)
	c.id = "p_swap_track_c"
	c.prep_choice_presets = {"ky_go_sacrifice": 1}
	c.si_chosen_tag = "hoa"
	c.stored_jade_art = "a-branch-in-spring"
	var items_f := ItemFactory.new(gd)
	var wep: Dictionary = items_f.artifact(rng(42), 2, 1, "hoa", "phi_kiem")
	wep["owner_id"] = c.id
	var wep_id: String = db.add("items", wep)
	var npc_dict: Dictionary = c.to_dict()
	db.add("people", npc_dict)
	var baseline: Dictionary = FighterCompiler.build_swap_baseline(npc_dict, gd, db, tree, {"include_diagram": true})
	var build_a: Dictionary = Dictionary(baseline.get("build_a", {}))
	assert_true(build_a.has("prep_choices"), "build_a preserves prep_choices")
	assert_eq(str(build_a.get("chosen_tag", "")), "hoa", "build_a preserves si_chosen_tag")
	assert_true(Array(build_a.get("arts", [])).any(func(a): return a is Dictionary and str((a as Dictionary).get("id", "")) == "jade:a-branch-in-spring"), "build_a preserves stored_jade_art")
	var build_b: Dictionary = FighterCompiler.character_build_file_with_item_swap(baseline, wep_id, "weapon", "")
	assert_true(build_b.has("prep_choices"), "build_b preserves prep_choices across _shallow_clone_for_swap")
	assert_eq(str(build_b.get("chosen_tag", "")), "hoa", "build_b preserves si_chosen_tag across _shallow_clone_for_swap")
	assert_true(Array(build_b.get("arts", [])).any(func(a): return a is Dictionary and str((a as Dictionary).get("id", "")) == "jade:a-branch-in-spring"), "build_b preserves stored_jade_art")


func test_bug_0023_second_tech_ignored_when_main_entry_empty() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var tree := TestFixtures.tree()
	var c := TestFixtures.character({"kim": 60}, 50, 1)
	c.id = "p_sec_tech_empty_main"
	var tid: String = "test_second_tech"
	c.techniques[tid] = {
		"def": {
			"tech_id": tid,
			"name": "Second Method",
			"tier": 0,
			"tech_kind": "main",
			"names": ["kim"],
			"layers": 6,
			"bonuses": [],
			"abilities": [{"ability_id": "a-branch-in-spring", "unlock_layer": 1}],
			"effects": ["Grave-Silk Shroud"],
			"seal_clusters": [],
			"origin": "test",
		},
		"layer": 1,
		"mastery": 0.0,
		"seal_seasons": 0,
	}
	c.main_tech = ""
	c.second_tech = tid
	assert_true(CongPhap.slotted(c).is_empty(), "CongPhap.slotted excludes second_tech when main_entry is empty")
	var sh := StatSheet.build_combat(c, gd, db, tree)
	var bf: Dictionary = FighterCompiler.character_build_file(c, gd, db, sh)
	assert_false(Dictionary(bf.get("tech_layers", {})).has(tid), "FighterCompiler.character_build_file omits inert second_tech")
	var npc_d: Dictionary = c.to_dict()
	var base: Dictionary = FighterCompiler.build_swap_baseline(npc_d, gd, db, tree)
	assert_false(Dictionary(base.get("tech_layers", {})).has(tid), "FighterCompiler.build_swap_baseline omits inert second_tech")
	assert_true(BuildGenerator.art_tags_of(c, gd, db, sh).is_empty(), "BuildGenerator.art_tags_of omits inert second_tech")
	assert_near(BuildGenerator.estimate_reserved_share(c, gd, db, sh, tree), 0.0, 1e-9, "BuildGenerator.estimate_reserved_share omits inert second_tech")


func test_bug_0024_tribulation_runner_prep_pill_override_and_feeds_remap() -> void:
	var gd := game_data()
	var a0 := ArtDef.new()
	a0.id = &"legacy_tal"
	a0.tags = [&"talisman"]
	var a1 := ArtDef.new()
	a1.id = &"art_src"
	var a2 := ArtDef.new()
	a2.id = &"art_dst"
	var prof := FighterProfile.new()
	prof.id = "player"
	prof.realm = 4
	prof.n_body = 100.0
	prof.n_qi = 100.0
	prof.arts = [a0, a1, a2]
	prof.feeds = [[1, 2], [0, 1]]
	prof.pill = {"id": "old_pill", "restore_hp": 10.0}

	var observed_pills: Array = []
	var observed_feeds: Array = []
	var observed_arts_count: Array = []
	var fight_stub := func(req: FightRequest) -> FightResult:
		var p_wave: FighterProfile = req.a
		observed_pills.append(str(p_wave.pill.get("id", "")))
		observed_feeds.append(p_wave.feeds.duplicate(true))
		observed_arts_count.append(p_wave.arts.size())
		var fr := FightResult.new()
		fr.winner = FightResult.Winner.A
		fr.ending = FightResult.Ending.KNOCKOUT
		return fr

	var step: Dictionary = TribulationRules.step_for(gd, 3)
	var bosses: Array = TribulationRules.bosses_for_step(gd, str(step.get("id", "")))
	var params := {
		"world_seed": 77,
		"char_id": "p_trib",
		"abs_season": 10,
		"step": step,
		"pool": bosses,
		"player_profile": prof,
		"prep": {
			"pill": {"id": "new_pill", "restore_hp": 50.0},
			"consumable_stock": {"legacy_tal": 0},
		},
		"log_enabled": false,
	}
	var run_res: Dictionary = TribulationRunner.run(params, gd, fight_stub)
	assert_true(bool(run_res.get("ok", false)), "TribulationRunner.run succeeds")
	assert_false(observed_pills.is_empty(), "stub observed wave 0")
	assert_eq(str(observed_pills[0]), "new_pill", "prep.pill overrides non-empty base.pill")
	assert_eq(int(observed_arts_count[0]), 2, "depleted legacy talisman pruned")
	assert_eq(observed_feeds[0], [[0, 1]], "feeds remapped after pruning slot 0 and dropped [0, 1]")


func test_bug_0035_effect_compiler_accepts_not_art_id() -> void:
	var gd := game_data()
	var k := CombatConstants.from_game_data(gd)
	var ec := EffectCompiler.new(k)
	var rec := {
		"id": "probe:not_art_id",
		"on": "always",
		"do": [{"mod": {"dmg_more": 0.2, "not_art_id": "a-branch-in-spring"}}],
	}
	var ed: EffectDef = ec.compile(rec, "probe[0]", {})
	assert_true(ed != null and ec.errors.is_empty(), "EffectCompiler accepts not_art_id: %s" % "; ".join(ec.errors))


func test_bug_0036_build_file_compiler_realm_bounds_and_empty_art_slots() -> void:
	var gd := game_data()
	var bfc := BuildFileCompiler.new(gd)
	for bad_r in [-1, 5]:
		var bad_bf := {
			"name": "bad_realm",
			"realm": bad_r,
			"layers": [0.0, 0.0, 0.0, 0.0, 0.0],
			"arts": [],
			"tree_effects": ["Open Sky"],
		}
		var bad_res: Dictionary = bfc.compile(bad_bf)
		assert_true(bad_res.is_empty(), "out-of-bounds realm %d rejected" % bad_r)
		assert_false(bfc.errors.is_empty(), "out-of-bounds realm %d records validation error" % bad_r)
	var d_cnt := {
		"realm": 0,
		"arts": [
			{"lib": "a-branch-in-spring"},
			{"lib": "a-branch-in-spring", "talisman_free_slot": true},
			{"lib": "a-branch-in-spring", "free_slot_kind": "escape", "tags": ["escape"]},
		],
	}
	var cnts: Dictionary = bfc.build_counts(d_cnt)
	assert_eq(int(cnts.get("empty_art_slots", -1)), 2, "free-slot arts do not consume empty_art_slots")


func test_bug_0037_no_ward_reserved_and_ward_eff_floor() -> void:
	var gd := game_data()
	var bfc := BuildFileCompiler.new(gd)
	var bf_nw := {
		"name": "no_ward_res",
		"realm": 2,
		"layers": [1.0, 0.0, 0.0, 0.0, 0.0],
		"arts": [{"lib": "a-branch-in-spring"}],
		"ward": {"we": 0.0},
		"wards": [{
			"id": "test_ward",
			"own_slot": true,
			"fields": {"model": "reserved", "payload": {"phys": 10.0}, "reserve": 0.30},
		}],
		"reserved": 0.80,
		"no_ward": true,
	}
	var res_nw: Dictionary = bfc.compile(bf_nw)
	assert_true(bfc.errors.is_empty(), "no_ward build compiles: %s" % "; ".join(bfc.errors))
	assert_near(float(res_nw.get("reserved", -1.0)), 0.80, 1e-6, "no_ward clamps d.reserved without post-cap _xres subtraction")

	var bf_low_we := {
		"name": "low_we",
		"realm": 2,
		"layers": [1.0, 0.0, 0.0, 0.0, 0.0],
		"arts": [{"lib": "a-branch-in-spring"}],
		"ward": {"ws_base": -150.0, "we": -100.0},
		"wards": [{
			"id": "extra_drain",
			"own_slot": true,
			"fields": {"model": "drain", "payload": {"phys": 10.0}, "drain_base": 1.0, "cost": 0.05},
		}],
	}
	var res_low: Dictionary = bfc.compile(bf_low_we)
	assert_true(bfc.errors.is_empty(), "low ward efficiency compiles: %s" % "; ".join(bfc.errors))
	assert_true(is_finite(float(res_low.get("drain", NAN))) and float(res_low.get("drain", 0.0)) > 0.0, "main ward drain finite > 0 at we=-100")
	var xw: Array = Array(res_low.get("wards", []))
	assert_eq(xw.size(), 1)
	assert_true(is_finite(float(xw[0].get("drain", NAN))) and float(xw[0].get("drain", 0.0)) > 0.0, "extra ward drain finite > 0 at we=-100")
	assert_true(is_finite(float(xw[0].get("cost", NAN))) and float(xw[0].get("cost", 0.0)) > 0.0, "extra ward cost finite > 0 at we=-100")


func test_bug_0038_cultivation_rules_top_realm_guard() -> void:
	var gd := game_data()
	var top_r: int = gd.realms().size() - 1
	var c := TestFixtures.character({"kim": 60}, 50, top_r)
	c.has_insight = false
	var cond: Dictionary = CultivationRules.breakthrough_condition(c, gd, 0.0)
	assert_eq(cond, {"met": true, "text": ""}, "top realm breakthrough_condition returns met=true")
	var br: Breakdown = CultivationRules.breakthrough_chance(c, gd, StatSheet.new(), -1)
	assert_near(br.total, 1.0, 1e-9, "top realm breakthrough_chance returns 1.0")


func test_bug_0045_build_generator_equip_build_respects_single_artifact() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var tree := TestFixtures.tree()
	var c := TestFixtures.character({"kim": 60}, 50, 4)
	c.id = "p_single_art_gen"
	c.techniques["single_art_tech"] = {
		"def": {
			"tech_id": "single_art_tech",
			"name": "Lone Blade",
			"tier": 0,
			"tech_kind": "main",
			"names": ["kim"],
			"layers": 6,
			"bonuses": [{"stat": "single_artifact", "value": 1.0}],
			"abilities": [],
			"seal_clusters": [],
			"origin": "test",
		},
		"layer": 6,
		"mastery": 0.0,
		"seal_seasons": 0,
	}
	c.main_tech = "single_art_tech"
	var gen := BuildGenerator.new(gd, tree, db)
	gen._equip_build(c, rng(101), "kiem_tu")
	var extra_count: int = 0
	for eid in c.equipped:
		if str(c.equip_slots.get(str(eid), "")) == EquipSlots.EXTRA:
			extra_count += 1
	assert_true(extra_count <= 1, "BuildGenerator._equip_build equips at most 1 EXTRA artifact under single_artifact (got %d)" % extra_count)


func test_bug_0052_cong_phap_one_layer_and_missing_element_harmony() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var c := TestFixtures.character({"kim": 60}, 50, 0)
	c.id = "p_one_layer"
	var tid: String = "one_layer_tech"
	c.techniques[tid] = {
		"def": {
			"tech_id": tid,
			"name": "Single Layer Method",
			"tier": 0,
			"tech_kind": "main",
			"names": ["kim"],
			"layers": 1,
			"bonuses": [{"stat": "attack_pct", "value": 10.0}],
			"abilities": [],
			"seal_clusters": [],
			"origin": "test",
		},
		"layer": 1,
		"mastery": 0.0,
		"seal_seasons": 0,
	}
	c.main_tech = tid
	var tp: float = CongPhap.tech_power_for_main(gd, c.techniques[tid], 50.0)
	assert_true(is_finite(tp), "tech_power_for_main finite for 1-layer technique")
	var blines: Array = CongPhap.bonus_lines(c, gd, 50.0, 50.0)
	assert_eq(blines.size(), 1)
	assert_true(is_finite(float(blines[0].value)), "bonus_lines value finite for 1-layer technique")
	var sh := StatSheet.build_combat(c, gd, db, null)
	assert_true(is_finite(sh.total("attack_pct")) and sh.total("attack_pct") > 0.0, "StatSheet.build_combat finite for 1-layer technique")
	var cp_tot: float = CombatPower.compute_total(c, gd, db, sh)
	assert_true(is_finite(cp_tot) and cp_tot > 0.0, "CombatPower.compute_total finite for 1-layer technique")
	var cp_prof: Dictionary = CombatPower.compute_total_with_profile(c, gd, db, sh)
	assert_true(is_finite(float(cp_prof.get("total", NAN))), "CombatPower.compute_total_with_profile finite for 1-layer technique")

	var cfg: Dictionary = CongPhap._cfg(gd)
	var neutral_val: float = float(gd.cong_phap_file().harmony.neutral)
	assert_near(CongPhap.harmony(gd, ["missing_el"], ["kim"]), neutral_val, 1e-9, "CongPhap.harmony returns neutral for missing element")
	assert_near(CongPhap._harmony_fast(cfg, ["missing_el"], ["kim"]), neutral_val, 1e-9, "CongPhap._harmony_fast returns neutral for missing element")
