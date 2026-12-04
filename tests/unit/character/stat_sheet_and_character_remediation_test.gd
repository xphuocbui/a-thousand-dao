extends DaoTestSuite
## Regression & remediation tests for Story 004 (Character, BeastKeeper, InsectColonyKeeper,
## StatSheet 3-way parity & numeric curves, LinhCan, Character serialization, NpcTraits safety,
## and multi-file cache invalidation on unfrozen GameData).


func _unfrozen_clone(mutator: Callable = Callable()) -> GameData:
	var base: GameData = game_data()
	var files: Dictionary = {}
	for k in base.registry.files().keys():
		files[str(k)] = base.registry.files()[k]
	if mutator.is_valid():
		mutator.call(files)
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files))
	return gd


# --- BeastKeeper.npc_season() empty beasts_opt + colony upkeep ----------------

func test_beast_keeper_npc_season_maintains_colonies_with_empty_beasts_opt() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var money := MoneyLedger.new(db)
	var npc_id: String = db.add("people", {
		"name": "Trùng Sư",
		"alive": true,
		"is_player": false,
		"is_beast": false,
		"realm_index": 2,
		"linh_thach": 50000,
		"insect_colonies": [
			{"species_id": "thiet_khai", "tier": 1, "count": 50, "mode": "maintain"},
		],
	})
	var burned_empty: float = BeastKeeper.npc_season(gd, db, money, [])
	assert_true(burned_empty > 0.0, "npc_season burns colony upkeep even when beasts_opt == []")

	var db2 := WorldDB.new()
	var money2 := MoneyLedger.new(db2)
	db2.add("people", {
		"id": npc_id,
		"name": "Trùng Sư",
		"alive": true,
		"is_player": false,
		"is_beast": false,
		"realm_index": 2,
		"linh_thach": 50000,
		"insect_colonies": [
			{"species_id": "thiet_khai", "tier": 1, "count": 50, "mode": "maintain"},
		],
	})
	var burned_null: float = BeastKeeper.npc_season(gd, db2, money2, null)
	assert_near(burned_empty, burned_null, 1e-6, "beasts_opt = [] matches beasts_opt = null when 0 NPC beasts exist")


func test_beast_and_insect_keepers_reject_consigned_and_destroyed_items() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var c := TestFixtures.character({"kim": 60.0}, 55, 2, 0)
	c.linh_thach = 50000
	c.id = db.add("people", c.to_dict())
	var sheet := StatSheet.build(c, gd, db, TestFixtures.tree())
	var factory := ItemFactory.new(gd)
	var bk := BeastKeeper.new(gd, db)
	var ik := InsectColonyKeeper.new(gd, db)

	var egg_consigned: Dictionary = factory.beast_egg("crane_raptor", 1, {"owner_id": c.id})
	egg_consigned["consigned"] = true
	var egg_c_id: String = db.add("items", egg_consigned)
	assert_false(bool(bk.hatch_beast(c, sheet, egg_c_id).get("ok", true)), "consigned egg rejected")

	var egg_dead: Dictionary = factory.beast_egg("crane_raptor", 1, {"owner_id": c.id})
	egg_dead["destroyed_year"] = 5
	var egg_d_id: String = db.add("items", egg_dead)
	assert_false(bool(bk.hatch_beast(c, sheet, egg_d_id).get("ok", true)), "destroyed egg rejected")

	var brood_consigned: Dictionary = factory.insect_brood("thiet_khai", 0, {"owner_id": c.id})
	brood_consigned["consigned"] = true
	var brood_c_id: String = db.add("items", brood_consigned)
	assert_false(bool(ik.hatch_insect(c, brood_c_id).get("ok", true)), "consigned brood rejected")

	var brood_dead: Dictionary = factory.insect_brood("thiet_khai", 0, {"owner_id": c.id})
	brood_dead["destroyed_year"] = 0
	var brood_d_id: String = db.add("items", brood_dead)
	assert_false(bool(ik.hatch_insect(c, brood_d_id).get("ok", true)), "destroyed_year=0 brood rejected")

	# Beast advancement & insect devouring evolution / auto-feed reject consigned & destroyed materials
	var b_id: String = db.add("people", {
		"name": "Hạc", "alive": true, "is_beast": true, "owner_id": c.id,
		"realm_index": 0, "stage": 3, "level": 10, "loyalty": 90,
		"family_id": "crane_raptor", "tags": ["crane"], "element": "kim",
		"linh_can": {"elements": {"kim": 60.0}, "variants": {}, "road": {}},
	})
	c.beasts.append(b_id)
	var mat_con: Dictionary = factory.material("tinh_thiet", 2)
	mat_con["owner_id"] = c.id
	mat_con["consigned"] = true
	var mat_c_id: String = db.add("items", mat_con)
	var adv_res: Dictionary = bk.advance_beast(c, sheet, b_id, [{"id": mat_c_id, "qty": 1}])
	assert_false(bool(adv_res.get("ok", true)), "advance_beast rejects consigned material")
	assert_eq(str(adv_res.get("reason", "")), "unavailable_item", "advance_beast failure reason is unavailable_item")

	c.insect_colonies = [{"id": "col_0", "species_id": "thiet_khai", "tier": 0, "count": 150, "hunger_seasons": 2, "mode": "breed"}]
	var mat_dead: Dictionary = factory.material("tinh_thiet", 2)
	mat_dead["owner_id"] = c.id
	mat_dead["destroyed_year"] = 12
	var mat_d_id: String = db.add("items", mat_dead)
	var ev_res: Dictionary = ik.evolve_swarm(c, sheet, "col_0", [{"id": mat_d_id, "qty": 1}])
	assert_false(bool(ev_res.get("ok", true)), "evolve_swarm rejects destroyed material")
	assert_eq(str(ev_res.get("reason", "")), "unavailable_item", "evolve_swarm failure reason is unavailable_item")
	var feed_plan: Dictionary = ik.plan_auto_feed(c, c.insect_colonies[0])
	assert_true((feed_plan.get("picks", []) as Array).is_empty(), "plan_auto_feed skips consigned/destroyed materials")
	assert_true((feed_plan.get("skipped_protected", []) as Array).has(mat_c_id), "plan_auto_feed marks consigned material as protected")
	assert_true((feed_plan.get("skipped_protected", []) as Array).has(mat_d_id), "plan_auto_feed marks destroyed material as protected")


# --- StatSheet 3-way parity: not_run sheet_from, SideTree.KIND_ITEM, way_fx dedup, numeric curves ---

func test_stat_sheet_three_way_parity_and_numeric_curves() -> void:
	var tree: DaoDoTree = TestFixtures.tree()
	# Find a tree node with an active held effect so we can verify way_fx deduplicates against _held_effects
	var overlap_nid: int = -1
	var overlap_ename: String = ""
	for nid in tree.nodes:
		var nd: Dictionary = tree.nodes[nid]
		var ef: String = str(nd.get("effect", ""))
		if ef != "" and int(nd.get("area_kind", DaoDoTree.AREA_EXACT)) == DaoDoTree.AREA_EXACT:
			overlap_nid = int(nid)
			overlap_ename = ef
			break

	var gd_mod: GameData = _unfrozen_clone(func(files: Dictionary) -> void:
		var fx_d: Dictionary = (files["combat_effects"] as Dictionary).duplicate(true)
		var effs: Dictionary = (fx_d["effects"] as Dictionary).duplicate(true)
		effs["__TestNotRunSheetFrom"] = {
			"not_run": true,
			"lines": [{"key": "attack_pct", "value": 999.0, "scope": []}],
			"sheet_from": [{"key": "defense_pct", "from": "attack_pct", "factor": 5.0}],
		}
		effs["__TestWayDup"] = {
			"lines": [{"key": "attack_pct", "value": 12.0, "scope": []}, {"key": "defense_pct", "value": 4.0, "scope": ["kim"]}],
			"sheet_from": [{"key": "khi_huyet_pct", "from": "attack_pct", "factor": 0.5}],
		}
		fx_d["effects"] = effs
		files["combat_effects"] = fx_d

		var dao_d: Dictionary = (files["dao"] as Dictionary).duplicate(true)
		var ways: Array = (dao_d["ways"] as Array).duplicate(true)
		if not ways.is_empty():
			var w0: Dictionary = DaoWay.unpack_way(ways[0] as Dictionary)
			var wnodes: Array = (w0["nodes"] as Array).duplicate(true)
			if wnodes.size() >= 2:
				var wn0: Dictionary = (wnodes[0] as Dictionary).duplicate(true)
				wn0["effect"] = "__TestWayDup"
				wnodes[0] = wn0
				if overlap_ename != "":
					var wn1: Dictionary = (wnodes[1] as Dictionary).duplicate(true)
					wn1["effect"] = overlap_ename
					wnodes[1] = wn1
			w0["nodes"] = wnodes
			w0.erase("nodes_pack")
			w0.erase("edges_pack")
			ways[0] = w0
		dao_d["ways"] = ways
		files["dao"] = dao_d
	)

	var db := WorldDB.new()
	var c := TestFixtures.character({"kim": 70.0, "hoa": 60.0}, 55, 2, 1)
	if overlap_nid >= 0 and not c.tree_nodes.has(overlap_nid):
		c.tree_nodes.append(overlap_nid)
	c.id = db.add("people", c.to_dict())

	# Equip an artifact with an item side-tree granting than_thuc_pct (sense_1) + scoped mod
	var art_id: String = db.add("items", {
		"kind": "artifact",
		"name": "Test Vessel",
		"base": "ho_lo",
		"element": "kim",
		"grade": 2,
		"tier": 2,
		"attack": 30.0,
		"defense": 20.0,
		"side_tree_template": "item_vessel",
		"owner_id": c.id,
		"affixes": [{"stat": "than_thuc_pct", "value": 15.0}],
		"value": 100,
	})
	c.equipped = [art_id]
	c.side_tree_ranks["item:" + art_id] = {"root": 1, "sense_1": 3}

	# Open Way 0 nodes 0 and 1 so way_fx has both __TestWayDup and the overlapping tree effect
	var wid: String = str(DaoWay.way_ids(gd_mod)[0])
	c.ways_unlocked = [wid]
	c.way_nodes_open[wid] = [0, 1]

	var sh_full: StatSheet = StatSheet.build(c, gd_mod, db, tree)
	var sh_num: StatSheet = StatSheet.build_numeric(c, gd_mod, db, tree)
	var sh_cbt: StatSheet = StatSheet.build_combat(c, gd_mod, db, tree)
	var sh_pre: StatSheet = StatSheet.build_combat_pre_item(c, gd_mod, db, tree)
	var sh_clone: StatSheet = sh_pre.clone_and_apply_items(c, gd_mod, db)

	for st in ["attack_pct", "defense_pct", "khi_huyet_pct", "than_thuc_pct", "artifact_power_pct"]:
		assert_near(sh_num.total(st), sh_full.total(st), 1e-9, "build_numeric matches build for %s" % st)
		assert_near(sh_cbt.total(st), sh_full.total(st), 1e-9, "build_combat matches build for %s" % st)
		assert_near(sh_clone.total(st), sh_full.total(st), 1e-9, "clone_and_apply_items matches build for %s" % st)

	assert_near(sh_cbt.total_except_kind("than_thuc_pct", StatSheet.KIND_ITEM),
		sh_full.total_except_kind("than_thuc_pct", StatSheet.KIND_ITEM),
		1e-9, "total_except_kind(than_thuc_pct, KIND_ITEM) matches across build and build_combat")

	# Direct check of _add_tree_effect_from_list skipping not_run effects
	var probe := StatSheet.new()
	probe._gd = gd_mod
	probe.add_mod("Base", "attack_pct", 10.0)
	probe._add_tree_effect_from_list(["__TestNotRunSheetFrom"])
	assert_near(probe.total("defense_pct"), 0.0, 1e-9, "_add_tree_effect_from_list skips not_run effects")

	# _numeric mode applies _curve (herb_growth_pct) while storing raw sum for breakthrough_chance
	var sh_curve_full := StatSheet.new()
	sh_curve_full._gd = gd_mod
	sh_curve_full.add_mod("Tree", "herb_growth_pct", 30.0, StatSheet.KIND_TREE)
	sh_curve_full.add_mod("Malus", "herb_growth_pct", -5.0, "")
	sh_curve_full.add_mod("TreeBT", "breakthrough_chance", 20.0, StatSheet.KIND_TREE)
	sh_curve_full.add_mod("PerkBT", "breakthrough_chance", 10.0, StatSheet.KIND_PERK)
	sh_curve_full.add_mod("WayBT", "breakthrough_chance", 4.0, StatSheet.KIND_WAY)

	var sh_curve_num := StatSheet.new()
	sh_curve_num._gd = gd_mod
	sh_curve_num._numeric = true
	sh_curve_num.add_mod("Tree", "herb_growth_pct", 30.0, StatSheet.KIND_TREE)
	sh_curve_num.add_mod("Malus", "herb_growth_pct", -5.0, "")
	sh_curve_num.add_mod("TreeBT", "breakthrough_chance", 20.0, StatSheet.KIND_TREE)
	sh_curve_num.add_mod("PerkBT", "breakthrough_chance", 10.0, StatSheet.KIND_PERK)
	sh_curve_num.add_mod("WayBT", "breakthrough_chance", 4.0, StatSheet.KIND_WAY)

	assert_near(sh_curve_num.total("herb_growth_pct"), sh_curve_full.total("herb_growth_pct"), 1e-9, "_numeric applies _curve on herb_growth_pct")
	var raw_bt: float = sh_curve_full.tree_breakthrough_raw() + sh_curve_full.other_breakthrough() + sh_curve_full.perk_breakthrough()
	assert_near(sh_curve_num.total("breakthrough_chance"), raw_bt, 1e-9, "_numeric stores raw sum for breakthrough_chance")
	assert_true(sh_curve_full.total("breakthrough_chance") < raw_bt, "full build curves tree breakthrough_chance below raw sum")


# --- LinhCan, Character serialization & aliasing, CharacterRules ---

func test_linh_can_fmt_and_randf_one_oob_safety() -> void:
	assert_eq(LinhCan.fmt(29.999999), "30", "LinhCan.fmt rounds 29.999999 to 30")
	assert_eq(LinhCan.fmt(30.5), "30.5", "LinhCan.fmt keeps half-integer formatting")

	var gd: GameData = game_data()
	# Exact ScriptedRng flat sequence: 1 count draw, 5 swap draws with randf()==1.0, 5 normal draws, 7 variant draws
	var seq: Array = ["U", 0.99, "U", 1.0, "U", 1.0, "U", 1.0, "U", 1.0, "U", 1.0]
	for _i in 5:
		seq.append("N")
		seq.append(55.0)
	for _i in 7:
		seq.append("U")
		seq.append(0.99)
	var sr := ScriptedRng.new(seq)
	var lc: LinhCan = LinhCan.roll(gd, sr)
	assert_true(sr.done(), "LinhCan.roll draws consumed cleanly: %s" % sr.error)
	assert_eq(lc.base_count(), 5, "LinhCan.roll survives randf() == 1.0 without OOB crash")


func test_character_diagram_aliasing_coercion_and_rules_null_sheet() -> void:
	# 1. diagram setter deep-copies and isolates diagram_preset_foreseen
	var c := Character.new()
	c.is_player = true
	c.diagram = {"id": "bagua", "level": 2, "placement": ["a1"], "lay": true}
	c.diagram["level"] = 9
	c.diagram["placement"].append("a2")
	assert_eq(int(c.diagram_preset_foreseen.get("level", 0)), 2, "mutating c.diagram does not mutate diagram_preset_foreseen")
	assert_eq((c.diagram_preset_foreseen.get("placement", []) as Array).size(), 1, "deep-copied placement isolated")

	# Edge case: diagram set before is_player = true
	var c2 := Character.new()
	c2.diagram = {"id": "bagua", "level": 3, "placement": ["x1"], "lay": true}
	c2.is_player = true
	c2.diagram["level"] = 7
	assert_eq(int(c2.diagram_preset_foreseen.get("level", 0)), 3, "diagram set before is_player=true stays isolated")

	# 2. _as_int NaN/Inf and _as_bool string parsing
	var d_coercion := {"nan_i": NAN, "inf_i": INF, "b_false": "false", "b_zero": "0", "b_true": "true", "b_one": "1"}
	assert_eq(Character._as_int(d_coercion, "nan_i", 7), 7, "_as_int returns fallback on NAN")
	assert_eq(Character._as_int(d_coercion, "inf_i", 9), 9, "_as_int returns fallback on INF")
	assert_false(Character._as_bool(d_coercion, "b_false", true), "_as_bool('false') == false")
	assert_false(Character._as_bool(d_coercion, "b_zero", true), "_as_bool('0') == false")
	assert_true(Character._as_bool(d_coercion, "b_true", false), "_as_bool('true') == true")
	assert_true(Character._as_bool(d_coercion, "b_one", false), "_as_bool('1') == true")

	# 3. from_dict casts techniques[k].seal_seasons, def.tier, def.layers, and bt_fate.realm to TYPE_INT
	var rec := {
		"id": "p_json",
		"name": "JSON Test",
		"techniques": {
			"t1": {
				"layer": 2.0,
				"mastery": 10.0,
				"seal_seasons": 3.0,
				"def": {"tech_id": "t1", "name": "T1", "tier": 2.0, "layers": 12.0},
			}
		},
		"bt_fate": {"realm": 3.0, "will": true},
	}
	var loaded: Character = Character.from_dict(rec)
	assert_eq(typeof(loaded.techniques["t1"]["seal_seasons"]), TYPE_INT, "seal_seasons cast to int")
	assert_eq(typeof(loaded.techniques["t1"]["def"]["tier"]), TYPE_INT, "def.tier cast to int")
	assert_eq(typeof(loaded.techniques["t1"]["def"]["layers"]), TYPE_INT, "def.layers cast to int")
	assert_eq(typeof(loaded.bt_fate["realm"]), TYPE_INT, "bt_fate.realm cast to int")

	# 4. CharacterRules null sheet safety
	var gd: GameData = game_data()
	var dd: float = CharacterRules.add_dan_doc(loaded, gd, null, 5.0)
	var tm: float = CharacterRules.add_tam_ma(loaded, gd, null, 5.0)
	assert_near(dd, 5.0, 1e-6, "add_dan_doc handles null sheet")
	assert_near(tm, 5.0, 1e-6, "add_tam_ma handles null sheet")


# --- NpcTraits update_waning natal sync & concurrent roll safety ---

func test_npc_traits_update_waning_syncs_natal_on_eviction_and_thread_safety() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var npc := TestFixtures.character({"hoa": 70.0}, 55, 2, 0)
	npc.is_player = false
	npc.id = "npc_wane_natal"
	npc.npc_traits = {"health": ["blind", "old_wound"]}
	var art_id: String = db.add("items", {
		"kind": "artifact", "name": "Extra Ring", "base": "nhan", "element": "hoa",
		"grade": 2, "tier": 2, "attack": 10.0, "defense": 10.0, "owner_id": npc.id, "value": 100,
	})
	npc.equipped = [art_id]
	npc.equip_slots = {art_id: EquipSlots.EXTRA}
	npc.natal_item_id = art_id
	npc.natal_paused = false
	var p_rec: Dictionary = npc.to_dict()
	db.put("people", p_rec)

	# Evicting hs[0] ("blind", +6% than_thuc_pct) calls _maybe_sync_natal cleanly
	var changed: bool = NpcTraits.update_waning(gd, p_rec, 95.0, 100.0, db, 10)
	assert_true(changed, "update_waning adds waning_years and evicts hs[0]")
	assert_false((p_rec["npc_traits"]["health"] as Array).has("blind"), "hs[0] evicted")
	assert_true((p_rec["npc_traits"]["health"] as Array).has("waning_years"), "waning_years appended")

	# Concurrent threads exercising _ensure_hash_constants + upbringing_cache
	var threads: Array = []
	for ti in 4:
		var th := Thread.new()
		var idx: int = ti
		th.start(func() -> int:
			var count_ok: int = 0
			for si in 12:
				var rolled: Dictionary = NpcTraits.roll(gd, "%d:t_%d_%d" % [idx * 100 + si, idx, si], "tan_tu", false, [], {}, {"birthplace_kind": "wild", "family_kind": "cultivating"})
				if rolled.has("upbringing"):
					count_ok += 1
			return count_ok
		)
		threads.append(th)
	for th in threads:
		var res: int = (th as Thread).wait_to_finish()
		assert_eq(res, 12, "concurrent NpcTraits.roll completed all iterations")


# --- Multi-file is_same cache invalidation on unfrozen GameData ---

func test_character_module_multi_file_cache_invalidation() -> void:
	var gd: GameData = _unfrozen_clone()

	# 1. StatSheet: mutate secondary character_elements (pair_bonus) and combat_effects
	var c := TestFixtures.character({"kim": 60.0, "thuy": 60.0}, 50, 0, 0)
	var sh_before: StatSheet = StatSheet.build_numeric(c, gd, null, null)
	var attr_copy: Dictionary = (gd.attributes() as Dictionary).duplicate(true)
	attr_copy["linh_can"]["pair_bonus_pct"] = 25.0
	gd.registry.set_file("character_attributes", attr_copy)
	gd.setup(gd.registry)
	var sh_after: StatSheet = StatSheet.build_numeric(c, gd, null, null)
	assert_true(sh_after.total("cultivation_speed_pct") > sh_before.total("cultivation_speed_pct"), "StatSheet cache invalidates on secondary character_attributes change")

	# 2. NpcTraits: mutate secondary world_generation wild_kinds
	NpcTraits.catalogue(gd)
	var wg_copy: Dictionary = (gd.world_gen() as Dictionary).duplicate(true)
	wg_copy["continent"]["wild_kinds"] = ["custom_wild_test"]
	gd.registry.set_file("world_generation", wg_copy)
	gd.setup(gd.registry)
	var cat_after: Dictionary = NpcTraits.catalogue(gd)
	assert_true((cat_after["wild_kinds_set"] as Dictionary).has("custom_wild_test"), "NpcTraits cache invalidates on secondary world_generation change")

	# 3. LinhCan: mutate world_provinces
	LinhCan._province_land_cache(gd)
	var wp_copy: Dictionary = (gd.file("world_provinces") as Dictionary).duplicate(true)
	wp_copy["land_element_means"] = {"kim": 123.0, "moc": 100.0, "thuy": 100.0, "hoa": 100.0, "tho": 100.0}
	gd.registry.set_file("world_provinces", wp_copy)
	gd.setup(gd.registry)
	var lc_land: Dictionary = LinhCan._province_land_cache(gd)
	assert_near(float(lc_land["means"]["kim"]), 123.0, 1e-6, "LinhCan _land_cache invalidates on world_provinces replacement")

	# 4. BeastKeeper: mutate dao_do_map and economy
	BeastKeeper._spirit_garden_node_ids(gd)
	BeastKeeper._npc_upkeep_cfg(gd)
	var dm_copy: Dictionary = (gd.file("dao_do_map") as Dictionary).duplicate(true)
	dm_copy["nodes"] = [{"id": 99999, "effect": BeastKeeper.SPIRIT_GARDEN_EFFECT}]
	gd.registry.set_file("dao_do_map", dm_copy)
	var econ_copy: Dictionary = (gd.file("economy") as Dictionary).duplicate(true)
	econ_copy["money"]["reserve_by_realm"] = [77, 160, 1200, 8000, 60000]
	gd.registry.set_file("economy", econ_copy)
	gd.setup(gd.registry)
	assert_eq(BeastKeeper._spirit_garden_node_ids(gd), [99999], "BeastKeeper _spirit_garden_nodes_cache invalidates on dao_do_map replacement")
	assert_near(float(BeastKeeper._npc_upkeep_cfg(gd)["res_vals"][0]), 77.0, 1e-6, "BeastKeeper _npc_upkeep_cfg invalidates on secondary economy replacement")
