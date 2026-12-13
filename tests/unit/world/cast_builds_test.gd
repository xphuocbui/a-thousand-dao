extends DaoTestSuite
## The fixed cast's hand-authored builds (design/gdd/world-generation.md Core Rule 6): a build is loaded exactly as
## written (root, talents, techniques and layers, gear, the Đạo Đồ start and its targets, skills) and the same every
## game.


func _target_in(area: String) -> int:
	for n in game_data().file("dao_do_map").nodes:
		if str(n.get("kind", "")) == "notable" and str(n.get("area", "")) == area:
			return int(n.id)
	return -1


func _build() -> Dictionary:
	return {"root": {"elements": {"kim": 88.0, "tho": 52.0}}, "thien_phu": {"ngo_tinh": 77, "can_cot": 61, "than_hon": 70, "khi_van": 55, "dao_tam": 80, "mi_luc": 58},
		"archetype": "tran_su", "stage": 1, "main": {"tech": "dia_kim", "layer": 7}, "aux": [],
		"gear": [{"base": "phi_kiem", "grade": 3, "element": "kim"}], "tree": {"start": "kim", "targets": [_target_in("el:kim")]},
		"skills": {"tran_phap": 5}}


func _make(db: WorldDB) -> Character:
	var gd := game_data()
	var p := {"key": "probe_head", "name": "Thử Tông Chủ", "sex": "M", "born": 900, "realm": "ket_dan"}
	var pid: String = db.add("people", {"name": "placeholder"})
	return CastBuilds.make(gd, TestFixtures.tree(), db, ItemFactory.new(gd), BuildGenerator.new(gd, TestFixtures.tree(), db), p, _build(), pid, "", "tong_chu", "", 1200)


func test_a_build_is_loaded_as_written() -> void:
	var db := WorldDB.new()
	var c := _make(db)
	assert_eq(c.linh_can.elements, {"kim": 88.0, "tho": 52.0}, "the authored root")
	assert_eq(int(c.thien_phu.dao_tam), 80, "the authored talents")
	assert_eq(c.archetype, "tran_su", "the archetype")
	assert_eq(int(c.age), 300, "age from the birth year")
	assert_true(c.techniques.has(c.main_tech) and int(c.techniques[c.main_tech].layer) == 7, "the main method at layer 7")
	assert_eq(c.equipped.size(), 1, "the gear piece equipped")
	var target: int = _target_in("el:kim")
	assert_true(c.tree_nodes.has(target), "the route to the authored target is open")
	assert_eq(int(c.tree_points), 0, "every point spent")
	assert_eq(c.skill_level("tran_phap"), 5, "the craft skill")
	var rec: Dictionary = db.get_record("people", c.id)
	assert_eq(str(rec.created_by), "cast", "stored as a cast member")


func test_the_same_build_comes_out_the_same_every_game() -> void:
	var a := _make(WorldDB.new())
	var b := _make(WorldDB.new())
	assert_eq(a.tree_nodes, b.tree_nodes, "the same Đạo Đồ")
	assert_eq(a.linh_can.to_dict(), b.linh_can.to_dict(), "the same root")


func test_cast_tree_runs_before_gear_equip_ac_nb_05() -> void:
	# AC-NB-05: Core Formation cast carrying base + extra_slots_by_realm[2] + 1 pieces with Cap #2 slots all cleanly.
	var base_gd := game_data()
	var files: Dictionary = base_gd.registry.files().duplicate()
	var art_cfg: Dictionary = base_gd.artifacts_file().duplicate(true)
	var extra_cf: int = int(art_cfg.equip.extra_slots_by_realm[2])
	art_cfg["equip"]["artifact_slot_sense_step"] = 999.0   # isolate tree/Cap #2 +1 slot from sense step
	files["items_artifacts"] = art_cfg
	var gd_mod := GameData.new()
	gd_mod.setup(DataRegistry.from_files(files))

	var mini_tree := DaoDoTree.new()
	mini_tree._read({
		"baseline": "v5",
		"starts": {"kim": 1},
		"nodes": [
			{"id": 1, "x": 0.0, "y": 0.0, "kind": "start", "name": "Kim Start", "area": "exact"},
			{"id": 2, "x": 1.0, "y": 0.0, "kind": "notable", "name": "Divided Sense", "area": "el:kim", "cap": 2},
		],
		"edges": [[1, 2]],
	})
	var want_count: int = 1 + extra_cf + 1   # 1 weapon base + extra_slots_by_realm[2] + 1 from Cap #2
	var gear: Array = []
	for i in want_count:
		gear.append({"base": "phi_kiem", "grade": 2, "element": "kim"})
	var b := {
		"root": {"elements": {"kim": 80.0}},
		"thien_phu": {"ngo_tinh": 60, "can_cot": 60, "than_hon": 60, "khi_van": 50, "dao_tam": 60, "mi_luc": 50},
		"archetype": "kiem_tu",
		"stage": 1,
		"main": {"tech": "dia_kim", "layer": 7},
		"aux": [],
		"gear": gear,
		"tree": {"start": "kim", "targets": [2]},
		"skills": {},
	}
	var p := {"key": "probe_cf_slots", "name": "Thử Kết Đan", "sex": "M", "born": 950, "realm": "ket_dan"}
	var db := WorldDB.new()
	var pid: String = db.add("people", {"name": "placeholder"})
	var builds := BuildGenerator.new(gd_mod, mini_tree, db)
	var c: Character = CastBuilds.make(gd_mod, mini_tree, db, ItemFactory.new(gd_mod), builds, p, b, pid, "", "truong_lao", "", 1200, "101")
	assert_true(c.has_capability(2), "Cap #2 opened before gear equip")
	assert_eq(c.equipped.size(), want_count, "all %d weapons equipped (1 base + %d realm extra + 1 Cap #2)" % [want_count, extra_cf])
	var assigned: Dictionary = EquipSlots.assign(c, gd_mod, db, StatSheet.build(c, gd_mod, db, mini_tree))
	assert_true(assigned.unslotted.is_empty(), "zero unslotted gear on authored CF cast")


func test_all_1748_living_cast_thien_phu_traits_and_rich_family_ac_nb_06_07() -> void:
	# AC-NB-06 & AC-NB-07 across all 1,748 living cast under two distinct game seeds ("101" and "999").
	var gd := game_data()
	var tree := TestFixtures.tree()
	var wh: Dictionary = gd.file("world_history")
	var cast_builds: Dictionary = wh.get("cast_builds", {})
	var year: int = int(wh.start_year)
	var tp_keys: Array = gd.thien_phu_defs().map(func(d): return str(d.id))
	assert_eq(tp_keys.size(), 6, "6 canonical thien_phu keys")

	var living_cast: Array = []
	for p in wh.people:
		if bool(p.get("alive", false)):
			living_cast.append(p)
	assert_eq(living_cast.size(), 1851, "exactly 1,851 living cast in world_history.json")

	var db1 := WorldDB.new()
	var db2 := WorldDB.new()
	var items := ItemFactory.new(gd)
	var b1 := BuildGenerator.new(gd, tree, db1)
	var b2 := BuildGenerator.new(gd, tree, db2)
	var authored_tp_count := 0
	var tier_c_count := 0
	var rich_count := 0
	var non_rich_checked := 0
	var unauthored_perks := 0
	var empty_or_incomplete_tp := 0
	var authored_mismatch := 0
	var cross_seed_diff := 0
	var missing_step1_traits := 0

	for p in living_cast:
		var key: String = str(p.key)
		var spec: Dictionary = cast_builds.get(key, {})
		assert_false(spec.is_empty(), "living cast %s has cast_builds entry" % key)
		var pid1: String = db1.add("people", {"name": str(p.name)})
		var pid2: String = db2.add("people", {"name": str(p.name)})
		var c1: Character = CastBuilds.make(gd, tree, db1, items, b1, p, spec, pid1, "", "", "", year, "101")
		var c2: Character = CastBuilds.make(gd, tree, db2, items, b2, p, spec, pid2, "", "", "", year, "999")

		# All 6 thien_phu keys populated in [1, 100]
		for tk in tp_keys:
			if not c1.thien_phu.has(tk) or int(c1.thien_phu[tk]) < 1 or int(c1.thien_phu[tk]) > 100:
				empty_or_incomplete_tp += 1
				break
		var raw_tp: Dictionary = spec.get("thien_phu", {})
		if raw_tp.is_empty():
			tier_c_count += 1
			if c1.thien_phu != c2.thien_phu:
				cross_seed_diff += 1
		else:
			authored_tp_count += 1
			for tk in raw_tp:
				if int(c1.thien_phu.get(str(tk), -1)) != int(raw_tp[tk]):
					authored_mismatch += 1
					break

		# Authored-only perks
		if Array(spec.get("perks", [])).is_empty() and not c1.perks.is_empty():
			unauthored_perks += 1

		# Step 1 npc_traits populated directly by CastBuilds.make
		if not Dictionary(p.get("traits", {})).is_empty() and c1.npc_traits.is_empty():
			missing_step1_traits += 1

		# rich_family upbringing derivation
		var up_id: String = str(c1.npc_traits.get("upbringing", ""))
		if up_id == "clan_heir" or up_id == "mortal_noble":
			assert_eq(c1.background, "rich_family", "%s (%s) derives rich_family" % [key, up_id])
			rich_count += 1
		elif up_id == "village_born" or up_id == "servant_born":
			assert_eq(c1.background, "", "%s (%s) stays empty background" % [key, up_id])
			non_rich_checked += 1

	assert_eq(authored_tp_count, 503, "503 authored Tier-A/B thien_phu cast")
	assert_eq(tier_c_count, 1348, "1,348 Tier-C backfilled thien_phu cast")
	assert_eq(empty_or_incomplete_tp, 0, "0 living cast with empty or incomplete thien_phu")
	assert_eq(authored_mismatch, 0, "all 503 authored thien_phu match world_history.json verbatim")
	assert_eq(cross_seed_diff, 0, "all 1,348 Tier-C backfills identical between game_seed 101 and 999")
	assert_eq(unauthored_perks, 0, "0 un-authored perks rolled on cast")
	assert_eq(missing_step1_traits, 0, "c.npc_traits populated in Step 1 of CastBuilds.make")
	assert_eq(rich_count, 106, "all 106 clan_heir/mortal_noble living cast derive rich_family")
	assert_true(non_rich_checked > 0, "verified village_born/servant_born stay empty")


func test_cast_partial_thien_phu_explicit_background_peak_fate_and_unknown_tech() -> void:
	var gd := game_data()
	var tree := TestFixtures.tree()
	var items := ItemFactory.new(gd)
	var b := _build()
	b["thien_phu"] = {"ngo_tinh": 93, "dao_tam": 88}   # partial: 2 authored, 4 missing
	b["stage"] = 3   # peak stage triggers cast_fate roll
	b["main"] = {"tech": "nonexistent_tech_xyz_001", "layer": 3}

	var p := {
		"key": "probe_partial_peak",
		"name": "Thử Đỉnh Phong",
		"sex": "F",
		"born": 1000,
		"realm": "truc_co",
		"traits": {"upbringing": "clan_heir", "personality": ["calm"]},
	}
	var prev_unknown: Array = CastBuilds.unknown_ids.duplicate()
	CastBuilds.unknown_ids.clear()

	var db1 := WorldDB.new()
	var db2 := WorldDB.new()
	var pid1: String = db1.add("people", {"name": p.name})
	var pid2: String = db2.add("people", {"name": p.name})
	var c1: Character = CastBuilds.make(gd, tree, db1, items, BuildGenerator.new(gd, tree, db1), p, b, pid1, "", "", "", 1200, "101")
	var c2: Character = CastBuilds.make(gd, tree, db2, items, BuildGenerator.new(gd, tree, db2), p, b, pid2, "", "", "", 1200, "999")

	# Partial thien_phu preserves authored keys and deterministically fills missing 4
	assert_eq(int(c1.thien_phu["ngo_tinh"]), 93, "authored ngo_tinh preserved")
	assert_eq(int(c1.thien_phu["dao_tam"]), 88, "authored dao_tam preserved")
	assert_eq(c1.thien_phu.size(), 6, "all 6 keys filled")
	assert_eq(c1.thien_phu, c2.thien_phu, "partial backfill identical across seeds")

	# Peak-stage bt_fate rolled on <seed>:cast_fate:<key> without mutating build_sig
	assert_eq(int(c1.bt_fate.get("realm", -1)), 1, "peak-stage cast rolled bt_fate.realm == 1")
	assert_true(c1.bt_fate.has("ok"), "bt_fate carries ok flag")
	assert_eq(int(c2.bt_fate.get("realm", -1)), 1, "seed 999 peak-stage cast rolled bt_fate")
	var rs1 := RatingService.new(gd, db1)
	var rs2 := RatingService.new(gd, db2)
	assert_eq(rs1.build_sig(db1.get_record("people", pid1)), rs2.build_sig(db2.get_record("people", pid2)),
		"peak-stage cast_fate does not mutate build_sig across game seeds")

	# Unknown tech_id logged to CastBuilds.unknown_ids without silent substitution
	assert_true(CastBuilds.unknown_ids.has("nonexistent_tech_xyz_001"), "unknown tech_id appended to unknown_ids")
	assert_eq(c1.main_tech, "", "no silent substitution for unknown tech_id")
	CastBuilds.unknown_ids = prev_unknown

	# Explicit b.background overrides rich_family_upbringings
	var b_override := _build()
	b_override["background"] = ""
	var db3 := WorldDB.new()
	var pid3: String = db3.add("people", {"name": p.name})
	var c3: Character = CastBuilds.make(gd, tree, db3, items, BuildGenerator.new(gd, tree, db3), p, b_override, pid3, "", "", "", 1200, "101")
	assert_eq(c3.background, "", "explicit authored background overrides rich_family_upbringings")


func test_cast_leftover_focus_dedup_and_empty_start_fallback_ac_nb_08() -> void:
	var gd := game_data()
	var c := Character.new()
	c.archetype = "tran_su"   # tree_focus: ["tho", "kim"]
	c.linh_can.elements = {"kim": 85.0, "tho": 50.0}
	assert_eq(CastBuilds.leftover_focus(gd, c, "kim"), ["kim", "tho"], "deduplicated [start_id] + archetype.tree_focus")
	assert_eq(CastBuilds.leftover_focus(gd, c, "hoa"), ["hoa", "tho", "kim"], "distinct start_id prepended to archetype.tree_focus")
	assert_eq(CastBuilds.leftover_focus(gd, c, ""), ["kim"], "empty start_id falls back cleanly to [strongest_element()]")
