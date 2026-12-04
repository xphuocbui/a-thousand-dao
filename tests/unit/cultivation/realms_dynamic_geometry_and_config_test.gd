extends DaoTestSuite
## Story 011 Acceptance Criteria verification (TR-realms-001, TR-config-001, TR-sim-001, TR-sim-002):
## - AC-1: Synthetic 6-realm (+ 5-stage) and 6-seasons/year fixtures across Ladder, DaoWay, TalentPlace,
##         MapChange, WorldEconomy, CraftEconomy, Talismans, Loc, DialogueVoice, and edge guards.
## - AC-2: Externalized config overrides in dao.json, crafting_refining.json, economy.json, and
##         world_generation.json; CombatConstants.load_file() removed; avoid_budget required; MapChange conquest.
## - AC-3: Zero-draw RngUtils.chance() boundaries across CultivationRules, ProgressionEdges, ItemFactory,
##         and LinhCan.


static func _clone_gd(overrides: Dictionary) -> GameData:
	var base := TestFixtures.game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	for k in overrides:
		files_copy[k] = overrides[k]
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	return gd


static func _six_realm_gd(seasons_per_year: int = 4) -> GameData:
	var base := TestFixtures.game_data()
	var cr: Dictionary = base.file("cultivation_realms").duplicate(true)
	var realms: Array = Array(cr["realms"])
	var r5: Dictionary = (realms[4] as Dictionary).duplicate(true)
	r5["id"] = "dai_thua"
	r5["name"] = "Đại Thừa"
	r5["name_en"] = "Mahayana"
	r5["stage_names"] = ["Sơ kỳ", "Trung kỳ", "Hậu kỳ", "Đỉnh phong", "Đại viên mãn"]
	r5["levels"] = [111, 130]
	r5["climb_total"] = 9500000
	r5["stage_curve_groups"] = ["ht", "ht", "ht", "ht", "ht"]
	r5["lifespan"] = 5000
	r5["base_rate"] = 1000
	r5["power_base"] = 5000000
	r5["than_thuc_mult"] = 200
	r5["khi_huyet_mult"] = 300
	r5["linh_luc_base"] = 1200000
	realms.append(r5)
	cr["realms"] = realms

	var cult: Dictionary = cr.get("cultivation", {}) as Dictionary
	cult["seasons_per_year"] = seasons_per_year
	cr["cultivation"] = cult

	var ladder: Dictionary = cr.get("ladder", {}) as Dictionary
	ladder["level_cap"] = 130
	var gbb: Array = Array(ladder.get("great_breakthrough_bonus", []))
	gbb.append(150)
	ladder["great_breakthrough_bonus"] = gbb
	var sbb: Array = Array(ladder.get("small_breakthrough_bonus", []))
	sbb.append([50, 50, 50, 50])
	ladder["small_breakthrough_bonus"] = sbb
	cr["ladder"] = ladder

	var ce: Dictionary = base.file("combat_engine").duplicate(true)
	var kd: Dictionary = ce["K"] as Dictionary
	var rdef: Array = Array(kd["realm_def"])
	rdef.append(float(rdef[rdef.size() - 1]) * 1.4)
	kd["realm_def"] = rdef
	var bal3: Array = Array(kd.get("body_as_l3_pts", []))
	if not bal3.is_empty():
		bal3.append(bal3[bal3.size() - 1])
		kd["body_as_l3_pts"] = bal3
	for kname in ["U", "SUPP", "BLOCK_UNIT"]:
		var arr: Array = Array(ce[kname])
		arr.append(float(arr[arr.size() - 1]) * 2.0)
		ce[kname] = arr

	var ec: Dictionary = base.file("economy").duplicate(true)
	var dem: Dictionary = ec.get("demand", {}) as Dictionary
	var bsk: Array = Array(dem.get("basket", []))
	if not bsk.is_empty():
		bsk.append(float(bsk[bsk.size() - 1]))
		dem["basket"] = bsk

	return _clone_gd({"cultivation_realms": cr, "combat_engine": ce, "economy": ec})


# --- AC-1: Dynamic 6-realm + 6-seasons/year geometry ----------------------------------------

func test_ac1_six_realm_ladder_and_dao_way_lut_preserve_realm_five() -> void:
	var gd6 := _six_realm_gd(6)
	assert_eq(gd6.realms().size(), 6, "6-realm fixture has 6 realms")
	assert_eq(Ladder.realm_of_level(gd6, 120), 5, "level 120 maps to realm index 5 without clamping to 4")
	assert_eq(Ladder.clamp_level(gd6, 140), 130, "level cap honors 130")
	assert_eq(MapChange.abs_season(2, 3, gd6), 15, "seasons_per_year=6 -> year 2 season 3 == 15")
	assert_eq(MapChange.abs_season(2, 3, game_data()), 11, "default seasons_per_year=4 -> year 2 season 3 == 11")

	var cat := {"ladder_ready": false}
	var pts: PackedInt32Array = DaoWay._ensure_ladder_lut(cat, gd6)
	assert_eq(pts.size(), 131, "DaoWay LUT covers level 0..130")
	assert_eq(int(pts[120]), Ladder.points_total(gd6, 120), "DaoWay LUT level 120 matches Ladder.points_total")
	assert_eq(int(pts[130]), Ladder.points_total(gd6, 130), "DaoWay LUT level 130 matches Ladder.points_total")
	var sf: Array = cat.get("stage_first_by_realm", [])
	assert_eq(sf.size(), 6, "DaoWay stage_first_by_realm has 6 realm rows")
	assert_eq((sf[5] as PackedInt32Array).size(), 5, "realm 5 stage row holds 5 stages")
	assert_eq(int((sf[5] as PackedInt32Array)[0]), Ladder.stage_first_level(gd6, 5, 0), "realm 5 early start matches Ladder")

	var default_cat := {"ladder_ready": false}
	var default_pts: PackedInt32Array = DaoWay._ensure_ladder_lut(default_cat, game_data())
	assert_eq(default_pts.size(), 111, "default DaoWay LUT size is 111 (0..110)")
	for lv in [1, 10, 11, 40, 41, 80, 100, 110]:
		assert_eq(int(default_pts[lv]), Ladder.points_total(game_data(), lv), "default LUT lv %d matches Ladder" % lv)


func test_ac1_six_realm_world_economy_talismans_loc_and_voice() -> void:
	var gd6 := _six_realm_gd(6)
	var db := WorldDB.new()
	db.put("regions", {"id": "reg_test", "name": "Test Reg"})
	db.put("places", {"id": "pl_test", "region_id": "reg_test", "name": "Peak", "kind": "city"})
	db.put("sects", {"id": "sec_test", "hq_place_id": "pl_test", "levels": {"trade": 1, "military": 1}})
	db.put("markets", {"id": "mk:sec_test", "sect_id": "sec_test", "regions": {"reg_test": {}}})
	db.put("people", {
		"id": "npc_r5",
		"name": "Lão Tổ",
		"alive": true,
		"is_beast": false,
		"location_id": "pl_test",
		"realm_index": 5,
		"stage": 4,
		"linh_can": {"elements": {"kim": 60.0}, "variants": {}, "road": {}, "rolled": []},
	})

	var ctx: Dictionary = TalentPlace.season_ctx(gd6, db, {})
	assert_eq(int(ctx.get("r_count", 0)), 6, "TalentPlace season_ctx tracks 6 realms")
	assert_true(int(ctx.get("stage_stride", 0)) >= 5, "TalentPlace stage_stride >= 5 for 5-stage realm")

	var heads: Dictionary = WorldEconomy._heads(db, gd6)
	var reg_heads: Array = heads.get("reg_test", [])
	assert_eq(reg_heads.size(), 6, "WorldEconomy._heads allocates 6 realm buckets")
	assert_eq(int(reg_heads[5]), 1, "realm_index 5 headcount counted at slot 5 without clamping to 4")

	var m_heads: Dictionary = CraftEconomy.heads_by_market(db, heads, db.all("markets"), gd6.realms().size())
	assert_eq((m_heads.get("mk:sec_test", []) as Array).size(), 6, "CraftEconomy.heads_by_market keeps 6 buckets")
	assert_eq(int((m_heads.get("mk:sec_test", []) as Array)[5]), 1, "market bucket 5 preserves count")

	assert_eq(Talismans.resolve_tier({"tier_mode": "scaled"}, 5, gd6.realms().size() - 1), 5, "Talismans.resolve_tier preserves T5 on 6 realms")
	assert_eq(Talismans.resolve_tier({"tier_mode": "fixed", "fixed_tier": 5}, -1, gd6.realms().size() - 1), 5, "fixed_tier 5 preserved")

	var loc_runtime: Loc = TestFixtures.test_loc("en")
	loc_runtime.bind_game_data(gd6)
	var r_ids: PackedStringArray = loc_runtime._realm_ids()
	assert_eq(r_ids.size(), 6, "Loc._realm_ids() reflects 6 realms dynamically")
	assert_eq(r_ids[5], "dai_thua", "Loc._realm_ids()[5] matches 6th realm id")
	assert_eq(loc_runtime._realm_display_name(5), "Đại Thừa", "Loc._realm_display_name(5) resolves 6th realm name")

	var dv_pair: Dictionary = DialogueVoice.address_forms(
		gd6,
		db,
		{"id": "npc_r5", "realm_index": 5, "age": 30},
		{"id": "pl_1", "realm_index": 0, "age": 18},
		"neutral",
		"courteous",
		"senior",
		null,
		{"address_mode": "relational"}
	)
	assert_eq(str(dv_pair.get("self", "")), "bản tọa", "senior NPC on realm 5 uses high-realm self address")


func test_ac1_one_realm_and_empty_slots_by_realm_edge_guards() -> void:
	var base := game_data()
	var cr1: Dictionary = base.file("cultivation_realms").duplicate(true)
	cr1["realms"] = [(Array(cr1["realms"])[0] as Dictionary).duplicate(true)]
	(cr1["ladder"] as Dictionary)["level_cap"] = 10
	var cl_empty: Dictionary = base.file("combat_library").duplicate(true)
	(cl_empty["constants"] as Dictionary)["slots_by_realm"] = []
	var gd1 := _clone_gd({"cultivation_realms": cr1, "combat_library": cl_empty})

	assert_eq(gd1.realms().size(), 1, "1-realm fixture loaded")
	assert_eq(Ladder.realm_of_level(gd1, 10), 0, "1-realm ladder resolves realm 0")
	var bfc := BuildFileCompiler.new(gd1)
	assert_eq(bfc._max_art_slots({}, -1), 0, "empty slots_by_realm + negative realm returns 0 safely without crashing")


# --- AC-2: Externalized config overrides & retired CombatConstants.load_file() --------------

func test_ac2_externalized_configs_and_retired_load_file() -> void:
	var has_load_file: bool = false
	for m in (CombatConstants as Script).get_script_method_list():
		if str(m.get("name", "")) == "load_file":
			has_load_file = true
			break
	assert_false(has_load_file, "deprecated CombatConstants.load_file() is removed")

	# Missing K.avoid_budget triggers clean CombatConstants validation error.
	var base := game_data()
	var bad_ce: Dictionary = base.file("combat_engine").duplicate(true)
	(bad_ce["K"] as Dictionary).erase("avoid_budget")
	var bad_gd := _clone_gd({"combat_engine": bad_ce})
	var bad_k: CombatConstants = CombatConstants.from_game_data(bad_gd)
	assert_false(bad_k.errors.is_empty(), "missing avoid_budget records validation error")
	assert_true("\n".join(bad_k.errors).contains("avoid_budget"), "validation error names avoid_budget")

	# Refinery externalized master attributes override commission_success_chance cleanly.
	var ref_cfg: Dictionary = base.file("crafting_refining").duplicate(true)
	ref_cfg["master_comprehension"] = 95.0
	ref_cfg["master_kim_purity"] = 90.0
	ref_cfg["master_hoa_purity"] = 90.0
	var ref_gd := _clone_gd({"crafting_refining": ref_cfg})
	var ref_db := WorldDB.new()
	var r_default := Refinery.new(base, ref_db, ItemFactory.new(base))
	var r_override := Refinery.new(ref_gd, ref_db, ItemFactory.new(ref_gd))
	var bd_def: Breakdown = r_default.commission_success_chance(2, 3, 1.0)
	var bd_ovr: Breakdown = r_override.commission_success_chance(2, 3, 1.0)
	assert_true(bd_ovr.total > bd_def.total, "Refinery master attributes come from crafting_refining.json")

	# Economy auction settled_retention_seasons controls WorldTicker._prune_old_auctions().
	var ec_ovr: Dictionary = base.file("economy").duplicate(true)
	(ec_ovr["auction"] as Dictionary)["settled_retention_seasons"] = 3
	var auc_gd := _clone_gd({"economy": ec_ovr})
	var auc_db_def := WorldDB.new()
	auc_db_def.put("auctions", {"id": "auc_1", "status": "settled", "settled_season": 6, "place_id": "pl_1", "lots": []})
	var auc_db_ovr := WorldDB.new()
	auc_db_ovr.put("auctions", {"id": "auc_1", "status": "settled", "settled_season": 6, "place_id": "pl_1", "lots": []})
	var t_def := WorldTicker.new(base, auc_db_def, BuildGenerator.new(base, TestFixtures.tree(), auc_db_def))
	var t_ovr := WorldTicker.new(auc_gd, auc_db_ovr, BuildGenerator.new(auc_gd, TestFixtures.tree(), auc_db_ovr))
	assert_eq(t_def._prune_old_auctions(10), 0, "default retention 8 keeps settled auction at season 6 when now=10")
	assert_eq(t_ovr._prune_old_auctions(10), 1, "retention override 3 prunes settled auction at season 6 when now=10")

	# MapChange canonical conquest code + legacy tolerance + externalized scar bounds.
	assert_true(MapChange.is_conquest_cause(MapChange.CAUSE_CONQUEST), "canonical conquest code recognized")
	assert_true(MapChange.is_conquest_cause("chiến thắng"), "legacy Vietnamese conquest string tolerated")
	assert_false(MapChange.is_conquest_cause("treaty"), "non-conquest cause rejected")

	var wg_scar: Dictionary = base.file("world_generation").duplicate(true)
	wg_scar["scar"] = {"density_min": 0.55, "density_max": 1.8, "site_scar_max": 1.25, "default_scar_c": 0.40}
	var scar_gd := _clone_gd({"world_generation": wg_scar})
	var scar_db := WorldDB.new()
	scar_db.put("places", {"id": "pl_s", "name": "Scarred", "density": 1.0, "qi": {"shares": {"kim": 100.0}}, "site": {"scar": 1.0}})
	assert_true(MapChange.scar(scar_db, "pl_s", -5.0, {}, 10, 0, MapChange.CAUSE_CONQUEST, scar_gd), "MapChange.scar succeeds")
	assert_near(float(scar_db.get_record("places", "pl_s").get("density", 0.0)), 0.55, 1e-6, "MapChange.scar density_min read from world_generation.json")

	# DaoWay fallback R8 prep catalog loads from dao.json when combat_engine is absent.
	var empty_gd := GameData.new()
	empty_gd.setup(DataRegistry.new())
	var prep_cat: Array = DaoWay.prep_choice_catalog(empty_gd)
	assert_false(prep_cat.is_empty(), "DaoWay.prep_choice_catalog loads externalized dao.json fallback without inline table")


# --- AC-3: Zero-draw RngUtils.chance() boundaries -----------------------------------------

func test_ac3_zero_draw_chance_boundaries_across_subsystems() -> void:
	# 1. RngUtils.chance degenerate boundaries consume 0 draws.
	var r := RandomNumberGenerator.new()
	r.seed = 9001
	var st0: int = r.state
	for p in [-0.1, 0.0, 1.0, 1.5, NAN]:
		var _res: bool = RngUtils.chance(r, p)
		assert_eq(r.state, st0, "RngUtils.chance(%s) leaves rng.state unchanged" % str(p))

	# 2. ProgressionEdges.assign_npc_edges with 0.0 chances consumes 0 draws.
	var base := game_data()
	var pe_zero: Dictionary = base.file("character_edges").duplicate(true)
	(pe_zero["npc"] as Dictionary)["rich_family"]["chance"] = 0.0
	(pe_zero["npc"] as Dictionary)["blessing"]["chance"] = 0.0
	var gd_pe := _clone_gd({"character_edges": pe_zero})
	var c_npc := Character.new()
	var r_pe := RandomNumberGenerator.new()
	r_pe.seed = 4242
	var st_pe: int = r_pe.state
	ProgressionEdges.assign_npc_edges(c_npc, gd_pe, r_pe)
	assert_eq(r_pe.state, st_pe, "ProgressionEdges.assign_npc_edges consumes 0 draws when chances are 0.0")

	# 3. ItemFactory.artifact with element_chance == 0.0 and known grade-0 base consumes 0 draws.
	var art_zero: Dictionary = base.file("items_artifacts").duplicate(true)
	art_zero["element_chance"] = 0.0
	var gd_art := _clone_gd({"items_artifacts": art_zero})
	var fac := ItemFactory.new(gd_art)
	var r_art := RandomNumberGenerator.new()
	r_art.seed = 777
	var st_art: int = r_art.state
	var _art: Dictionary = fac.artifact(r_art, 0, 0, "", "phi_kiem")
	assert_eq(r_art.state, st_art, "ItemFactory.artifact with element_chance=0.0, fixed base & grade 0 consumes 0 draws")

	# 4. CultivationRules.resolve_attempt on failure with 0.0 backlash probability draws only the attempt roll.
	var c_bt := TestFixtures.character({"hoa": 50.0}, 50, 0, 0)
	c_bt.tam_ma = 0.0
	var sh_bt: StatSheet = StatSheet.build(c_bt, base, null, null)
	var r_bt := RandomNumberGenerator.new()
	r_bt.seed = 5150
	var ref_bt := RandomNumberGenerator.new()
	ref_bt.seed = 5150
	var _one: float = ref_bt.randf()
	var bt_out: Dictionary = CultivationRules.resolve_attempt(c_bt, base, sh_bt, r_bt, -1.0, false)
	assert_false(bool(bt_out.get("backlash", false)), "p_back=0.0 produces no backlash")
	assert_eq(r_bt.state, ref_bt.state, "failed attempt at p_back=0.0 draws 1 attempt roll + 0 backlash draws")
