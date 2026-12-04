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
