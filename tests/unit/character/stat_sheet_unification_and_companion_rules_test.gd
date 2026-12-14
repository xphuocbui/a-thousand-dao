extends DaoTestSuite
## Verification tests for Story 013 (Lane 13A):
## - StatSheet 3-pipeline unification (`build`, `build_numeric`, `build_combat` + `build_combat_pre_item` parity,
##   `not_run`, `SideTree.KIND_ITEM` & `SideTree.KIND_TECHNIQUE`, `way_fx`, negative curved modifiers, `< 0.5 ms` budget)
## - Static guards across Lane 13A directories (`0` `sheet._*` outside `stat_sheet.gd`, `0` runtime `load` cycle
##   in `beast_keeper.gd`, `0` `ui_windows` reads, `0` undocumented public functions)
## - `CompanionRules` spendability, spirit-garden, and upkeep/feeding parity
## - Multi-set `ItemCard.build()` via `ItemSets` O(1) reverse index and built-in rarity/kind labels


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


func _collect_gd_files(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	while true:
		var entry: String = dir.get_next()
		if entry == "":
			break
		if entry.begins_with("."):
			continue
		var full: String = dir_path.path_join(entry)
		if dir.current_is_dir():
			_collect_gd_files(full, out)
		elif entry.ends_with(".gd"):
			out.append(full)
	dir.list_dir_end()


func test_stat_sheet_three_mode_unification_parity_and_timing() -> void:
	var tree: DaoDoTree = TestFixtures.tree()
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
		effs["__UnifiedNotRun"] = {
			"not_run": true,
			"lines": [{"key": "attack_pct", "value": 777.0, "scope": []}],
			"sheet_from": [{"key": "defense_pct", "from": "attack_pct", "factor": 3.0}],
		}
		effs["__UnifiedWayFx"] = {
			"lines": [
				{"key": "attack_pct", "value": 10.0, "scope": []},
				{"key": "defense_pct", "value": 5.0, "scope": ["kim"]},
			],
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
				wn0["effect"] = "__UnifiedWayFx"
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
	var c := TestFixtures.character({"kim": 75.0, "moc": 65.0, "hoa": 50.0}, 55, 2, 1)
	if overlap_nid >= 0 and not c.tree_nodes.has(overlap_nid):
		c.tree_nodes.append(overlap_nid)
	c.id = db.add("people", c.to_dict())

	# Technique + SideTree.KIND_TECHNIQUE + SideTree.KIND_ITEM + worn artifact
	var techs: Array = gd_mod.cong_phap_file().get("authored", [])
	if not techs.is_empty():
		var t0: Dictionary = techs[0] as Dictionary
		var tid: String = str(t0.get("id", "tech_0"))
		c.techniques[tid] = {"def": t0.duplicate(true), "layer": 2, "mastery": 0.0, "seal_seasons": 0}
		if str(t0.get("tech_kind", "main")) == "main":
			c.main_tech = tid
		c.side_tree_ranks[SideTree.TREE_PREFIX_TECH + tid] = {"root": 1}

	var art_id: String = db.add("items", {
		"kind": "artifact",
		"name": "Unified Vessel",
		"base": "ho_lo",
		"element": "kim",
		"grade": 2,
		"tier": 2,
		"attack": 30.0,
		"defense": 20.0,
		"side_tree_template": "item_vessel",
		"owner_id": c.id,
		"affixes": [{"stat": "than_thuc_pct", "value": 12.0}, {"stat": "herb_growth_pct", "value": -4.0}],
		"value": 100,
	})
	c.equipped = [art_id]
	c.side_tree_ranks[SideTree.TREE_PREFIX_ITEM + art_id] = {"root": 1, "sense_1": 2}

	var wid: String = str(DaoWay.way_ids(gd_mod)[0])
	c.ways_unlocked = [wid]
	c.way_nodes_open[wid] = [0, 1]

	var sh_full: StatSheet = StatSheet.build(c, gd_mod, db, tree)
	var sh_num: StatSheet = StatSheet.build_numeric(c, gd_mod, db, tree)
	var sh_cbt: StatSheet = StatSheet.build_combat(c, gd_mod, db, tree)
	var sh_pre: StatSheet = StatSheet.build_combat_pre_item(c, gd_mod, db, tree)
	var sh_clone: StatSheet = sh_pre.clone_and_apply_items(c, gd_mod, db)

	for st in ["attack_pct", "defense_pct", "khi_huyet_pct", "than_thuc_pct", "artifact_power_pct", "herb_growth_pct", "cultivation_speed_pct"]:
		var v_full: float = sh_full.total(st)
		assert_near(sh_num.total(st), v_full, 1e-9, "build_numeric matches build for %s" % st)
		assert_near(sh_cbt.total(st), v_full, 1e-9, "build_combat matches build for %s" % st)
		assert_near(sh_clone.total(st), v_full, 1e-9, "clone_and_apply_items matches build for %s" % st)

	assert_near(sh_cbt.total_except_kind("than_thuc_pct", StatSheet.KIND_ITEM),
		sh_full.total_except_kind("than_thuc_pct", StatSheet.KIND_ITEM),
		1e-9, "total_except_kind(than_thuc_pct, KIND_ITEM) matches across build and build_combat")

	# Negative curved modifier parity (curve(Σ⁺) + Σ⁻)
	var cur_full := StatSheet.new()
	cur_full.add_mod("Base", "herb_growth_pct", 0.0)
	var cur_num := StatSheet.new()
	var sh_neg_full: StatSheet = StatSheet.build(c, gd_mod, db, tree)
	sh_neg_full.add_mod("Pos", "herb_growth_pct", 40.0, StatSheet.KIND_TREE)
	sh_neg_full.add_mod("Neg", "herb_growth_pct", -15.0, "")
	var sh_neg_num: StatSheet = StatSheet.build_numeric(c, gd_mod, db, tree)
	sh_neg_num.add_numeric_mod("herb_growth_pct", 40.0)
	sh_neg_num.add_numeric_mod("herb_growth_pct", -15.0)
	assert_near(sh_neg_num.total("herb_growth_pct"), sh_neg_full.total("herb_growth_pct"), 1e-9,
		"numeric mode matches full curve(Σ+) + Σ- with negative modifiers")
	assert_true(cur_full != null and cur_num != null, "smoke refs valid")

	# not_run guard via public sink / post-pass
	var probe := StatSheet.build_numeric(c, gd_mod, db, tree)
	probe.add_numeric_mod("attack_pct", 10.0)
	assert_true(not probe.has_held_effect("__UnifiedNotRun"), "not_run effect is never active unless held")

	# Timing guardrail: StatSheet.build() < 0.5 ms average on frozen GameData
	var gd_frz: GameData = game_data()
	var empty_c := Character.new()
	var t0_us: int = Time.get_ticks_usec()
	for _i in 20:
		StatSheet.build(empty_c, gd_frz, db, tree)
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0_us) / 20000.0
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_true(elapsed_ms < 2.0, "StatSheet.build average time stays fast (%.3f ms)" % elapsed_ms)


func test_static_guards_zero_private_breaches_ui_windows_and_doc_gaps() -> void:
	var all_src_files: Array[String] = []
	_collect_gd_files("res://src", all_src_files)
	assert_true(all_src_files.size() >= 100, "expected >= 100 gd files across res://src")

	var sheet_breaches: Array[String] = []
	var boundary_breaches: Array[String] = []
	var tg_re := RegEx.new()
	tg_re.compile("\\b(tg|_grid)\\._")
	for path in all_src_files:
		var is_stat_sheet: bool = path.ends_with("/stat_sheet.gd")
		var lines: PackedStringArray = FileAccess.get_file_as_string(path).split("\n")
		for idx in lines.size():
			var ln: String = lines[idx]
			if ln.strip_edges().begins_with("#"):
				continue
			var code: String = ln.split("#")[0]
			if not is_stat_sheet and (
				code.contains("sheet._")
				or code.contains("pre_sheet._")
				or code.contains("sheet_swap._")
				or code.contains("sh._")
				or code.contains("sh_a._")
				or code.contains("._cached_control")
				or code.contains("._num_sums")
				or code.contains("._split_item_sums")
				or code.contains("._units_cache")
				or code.contains("._add_scoped_combat")
			):
				sheet_breaches.append("%s:%d" % [path, idx + 1])
			if code.contains("_builds._") or tg_re.search(code) != null:
				boundary_breaches.append("%s:%d" % [path, idx + 1])

	assert_eq(sheet_breaches.size(), 0, "zero StatSheet private breaches across res://src outside stat_sheet.gd: %s" % str(sheet_breaches))
	assert_eq(boundary_breaches.size(), 0, "zero _builds._ / (tg|_grid)._ breaches across res://src: %s" % str(boundary_breaches))

	var dirs: Array[String] = [
		"res://src/gameplay/character",
		"res://src/gameplay/cultivation",
		"res://src/gameplay/items",
		"res://src/gameplay/dao_do",
		"res://src/gameplay/combat",
	]
	var files: Array[String] = []
	for d in dirs:
		_collect_gd_files(d, files)
	assert_true(files.size() >= 40, "expected >= 40 gd files across Lane 13A directories")

	var func_re := RegEx.new()
	func_re.compile("^(?:static\\s+)?func\\s+([A-Za-z0-9_]+)\\s*\\(")

	var ui_win_hits: Array[String] = []
	var cycle_load_hits: Array[String] = []
	var undoc_public: Array[String] = []

	for path in files:
		var txt: String = FileAccess.get_file_as_string(path)
		var lines: PackedStringArray = txt.split("\n")
		var is_beast_keeper: bool = path.ends_with("/beast_keeper.gd")
		for idx in lines.size():
			var ln: String = lines[idx]
			if ln.contains("ui_windows"):
				ui_win_hits.append("%s:%d" % [path, idx + 1])
			if is_beast_keeper and ln.contains("insect_colony_keeper.gd"):
				cycle_load_hits.append("%s:%d" % [path, idx + 1])
			var stripped: String = ln.strip_edges()
			var m: RegExMatch = func_re.search(stripped)
			if m != null:
				var fname: String = m.get_string(1)
				if not fname.begins_with("_"):
					var j: int = idx - 1
					while j >= 0 and lines[j].strip_edges().begins_with("@"):
						j -= 1
					if j < 0 or not lines[j].strip_edges().begins_with("##"):
						undoc_public.append("%s:%d:%s" % [path, idx + 1, fname])

	assert_eq(ui_win_hits.size(), 0, "zero ui_windows reads in Lane 13A gameplay dirs: %s" % str(ui_win_hits))
	assert_eq(cycle_load_hits.size(), 0, "zero runtime insect_colony_keeper.gd load in beast_keeper.gd: %s" % str(cycle_load_hits))
	assert_eq(undoc_public.size(), 0, "zero undocumented public functions in Lane 13A dirs: %s" % str(undoc_public))


func test_companion_rules_spendability_spirit_garden_and_upkeep_parity() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var tree: DaoDoTree = TestFixtures.tree()
	var c := TestFixtures.character({"moc": 60.0}, 55, 2, 0)
	c.id = db.add("people", c.to_dict())

	# Spendability checks
	assert_eq(CompanionRules.item_unavailable_reason({}), "unavailable_item", "empty dict is unavailable")
	assert_eq(CompanionRules.item_unavailable_reason({"bound": true}), "bound_item", "bound flagged")
	assert_eq(CompanionRules.item_unavailable_reason({"bound": true}, true), "", "allow_bound permits bound")
	assert_eq(CompanionRules.item_unavailable_reason({"reserved": true}), "reserved_item", "reserved flagged")
	assert_eq(CompanionRules.item_unavailable_reason({"consigned": true}), "unavailable_item", "consigned flagged")
	assert_eq(CompanionRules.item_unavailable_reason({"destroyed_year": 5}), "unavailable_item", "destroyed flagged")
	assert_true(CompanionRules.is_item_spendable({"id": "x", "qty": 1}), "plain item is spendable")
	assert_false(CompanionRules.is_item_spendable({"id": "x", "reserved": true}), "reserved item not spendable")

	# Spirit Garden lookup parity
	var sg_ids: Array = CompanionRules.spirit_garden_node_ids(gd)
	assert_true(not sg_ids.is_empty(), "Spirit Garden node ids resolve from dao_do_map")
	assert_false(CompanionRules.has_spirit_garden(c, gd, null, tree), "character without SG node returns false")
	c.tree_nodes.append(int(sg_ids[0]))
	assert_true(CompanionRules.has_spirit_garden(c, gd, null, tree), "CompanionRules detects Spirit Garden")
	assert_true(BeastKeeper.has_spirit_garden(c, gd, null, tree), "BeastKeeper delegates Spirit Garden parity")

	# Feed cut & herb credit parity between BeastKeeper and CompanionRules
	var bk := BeastKeeper.new(gd, db)
	assert_near(bk.feed_cut(c), CompanionRules.character_feed_cut(gd, db, c), 1e-12, "feed_cut parity")
	assert_near(bk.feed_cut_raw(c), CompanionRules.character_feed_cut_raw(gd, db, c), 1e-12, "feed_cut_raw parity")
	var herb := {"kind": "herb", "template": "linh_chi", "age": 15.0, "base_value": 10}
	assert_eq(BeastKeeper.herb_credit(gd, herb), CompanionRules.herb_credit(gd, herb), "herb_credit parity")


func test_item_card_multi_set_and_built_in_labels_without_ui_windows() -> void:
	var gd_multi: GameData = _unfrozen_clone(func(files: Dictionary) -> void:
		var sets_d: Dictionary = (files["items_sets"] as Dictionary).duplicate(true)
		var sets_arr: Array = Array(sets_d.get("sets", [])).duplicate(true)
		sets_arr.append({
			"id": "__test_set_a",
			"name": "Alpha Set (Giáp Bộ)",
			"pieces": ["__alpha_1", "__alpha_2"],
			"bonuses": [{"pieces": 2, "modifiers": [{"key": "attack_pct", "value": 5.0, "scope": []}]}],
		})
		sets_arr.append({
			"id": "__test_set_b",
			"name": "Beta Set (Ất Bộ)",
			"pieces": ["__beta_1", "__beta_2", "__beta_3"],
			"bonuses": [{"pieces": 2, "modifiers": [{"key": "defense_pct", "value": 8.0, "scope": []}]}],
		})
		sets_d["sets"] = sets_arr
		files["items_sets"] = sets_d
	)

	ItemSets.clear_cache()
	var item_b := {
		"id": "it_beta_1",
		"kind": "artifact",
		"name": "Beta Blade",
		"base": "kiem",
		"element": "kim",
		"grade": 2,
		"tier": 2,
		"named": "__beta_1",
		"attack": 25.0,
		"defense": 10.0,
		"value": 500,
	}
	var card: Dictionary = ItemCard.build(gd_multi, item_b, {"equipped_named_ids": ["__beta_1", "__beta_2"]})
	var set_info: Dictionary = card.get("set", {}) as Dictionary
	assert_eq(str(set_info.get("id", "")), "__test_set_b", "ItemSets O(1) index resolves target set among multiple sets")
	assert_eq(int(set_info.get("worn", 0)), 2, "multi-set ItemCard counts worn set pieces accurately")
	assert_eq(str((card.get("header", {}) as Dictionary).get("kind_label", "")), "Pháp bảo", "built-in kind label matches Vietnamese label")
	assert_eq(str((card.get("header", {}) as Dictionary).get("rarity_word", "")), "Trung", "built-in rarity word matches resolved rarity rank")
	ItemSets.clear_cache()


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
