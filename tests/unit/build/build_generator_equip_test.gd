extends DaoTestSuite
## BuildGenerator: generated NPCs use the same rules as the player.


func _gen() -> Dictionary:
	var gd := game_data()
	var db := WorldDB.new()
	return {"gd": gd, "db": db, "gen": BuildGenerator.new(gd, TestFixtures.tree(), db)}


func test_npcs_can_wield_artifacts_of_their_own_realm() -> void:
	# Regression: artifact thần thức cost scaled with the x100 power tier while thần thức
	# scaled x10, so Kết Đan and higher NPCs could not equip any of their own items.
	var t := _gen()
	var r := rng(5)
	for realm in [0, 1, 2, 3]:
		var equipped_any := 0
		for k in 10:
			var pid: String = t.gen.create_person(r, {"realm_index": realm, "archetype": "kiem_tu"})
			if not t.db.get_record("people", pid).equipped.is_empty():
				equipped_any += 1
		assert_true(equipped_any >= 7, "realm %d: only %d/10 NPCs could equip an artifact" % [realm, equipped_any])


func test_tree_points_spent_match_realm() -> void:
	var t := _gen()
	var pid: String = t.gen.create_person(rng(9), {"realm_index": 1, "stage": 2, "archetype": "dan_su"})
	var c := Character.from_dict(t.db.get_record("people", pid))
	var expected: int = t.gen.tree_points_for(1, 2)
	assert_eq(c.tree_nodes.size() - 1 + c.tree_points, expected, "allocated + unspent = earned")


func test_higher_realm_is_much_stronger() -> void:
	var t := _gen()
	var r := rng(11)
	var low := Character.from_dict(t.db.get_record("people", t.gen.create_person(r, {"realm_index": 1, "stage": 3})))
	var high := Character.from_dict(t.db.get_record("people", t.gen.create_person(r, {"realm_index": 2, "stage": 0})))
	assert_true(t.gen.power_of(high) > t.gen.power_of(low) * 2.5, "Kết Đan sơ >> Trúc Cơ đại viên mãn")


func test_npcs_slot_auxiliary_techniques_per_realm_ac_cp_42() -> void:
	# Cultivation Techniques rule 6 and AC-CP-42: at most 1 main and 2 auxiliaries, all usable, no duplicates;
	# generation fills world_generation.json npc_builds.aux_techniques_by_realm of them (1 at Qi Refining, then 2)
	var t := _gen()
	var r := rng(17)
	var want: Array = t.gd.world_gen().npc_builds.aux_techniques_by_realm
	for realm in [0, 1, 2, 3, 4]:
		for k in 8:
			var arch: String = "the_tu" if k % 4 == 0 else "kiem_tu"
			var c := Character.from_dict(t.db.get_record("people", t.gen.create_person(r, {"realm_index": realm, "archetype": arch})))
			var aux: Array = Array(c.aux_tech).filter(func(x): return str(x) != "")
			assert_eq(aux.size(), int(want[realm]), "realm %d: %d auxiliaries" % [realm, int(want[realm])])
			var keys: Array = [c.main_tech] + aux
			for key in keys:
				assert_true(CongPhap.usable(c, c.techniques[key].def), "realm %d: %s usable (%s, names %s, root %s, main %s)" % [realm, key, c.techniques[key].def.tech_kind, str(c.techniques[key].def.names), str(c.linh_can.elements.keys()) + str(c.linh_can.variants.keys()), str(key == c.main_tech)])
			var seen := {}
			for key in keys:
				assert_false(seen.has(key), "no duplicates")
				seen[key] = true
			for key in aux:
				var kind: String = str(c.techniques[key].def.tech_kind)
				assert_eq(kind, "body" if c.archetype == "the_tu" else "secret", "realm %d: %s aux kind" % [realm, c.archetype])


func test_starting_ages_spread_evenly_to_the_full_lifespan() -> void:
	# World Generation's a (user decision 2026-11-21): uniform(age_min, lifespan), the spread a mature world settles
	# into; with the old 0.85 of lifespan nobody started in the last tenth of life
	var f := _gen()
	var r := rng(5)
	var lifespan: float = float(f.gd.realm(0).lifespan)
	var lo: float = float(f.gd.world_gen().people.age_min_by_realm[0])
	var old_tenth: int = 0
	var past: int = 0
	for i in 80:
		var p: Dictionary = f.db.get_record("people", f.gen.create_person(r, {"realm_index": 0}))
		if float(p.age) >= lo + 0.9 * (lifespan - lo):
			old_tenth += 1
		if float(p.age) > lifespan or float(p.age) < lo:
			past += 1
	assert_true(old_tenth >= 3, "about a tenth start in the last tenth of life (%d of 80)" % old_tenth)
	assert_eq(past, 0, "none outside [age_min, lifespan]")


func test_a_person_starting_at_a_gate_has_rolled_its_fate() -> void:
	# World Generation fate0 (user decision 2026-11-21): someone created at the last stage of Qi Refining starts with
	# that realm's fate rolled, fated with chance 0.005; someone below the gate has not rolled
	var f := _gen()
	var r := rng(9)
	var rolled: int = 0
	var fated: int = 0
	for i in 60:
		var p: Dictionary = f.db.get_record("people", f.gen.create_person(r, {"realm_index": 0, "stage": 3}))
		if int(p.get("bt_fate", {}).get("realm", -1)) == 0:
			rolled += 1
			fated += 1 if bool(p.bt_fate.ok) else 0
	assert_eq(rolled, 60, "every one at the gate has rolled")
	assert_true(fated <= 2, "a mature gate's share is fated (%d of 60)" % fated)
	var low: Dictionary = f.db.get_record("people", f.gen.create_person(r, {"realm_index": 0, "stage": 1}))
	assert_true(Dictionary(low.get("bt_fate", {})).is_empty(), "below the gate: not rolled")


func test_pipeline_runs_tree_before_equip_for_procedural_cf_ac_nb_05() -> void:
	# AC-NB-05: _allocate_tree runs strictly before _equip_build so tree artifact_slots & Cap #2 are live in StatSheet/EquipSlots.
	var base_gd := game_data()
	var files: Dictionary = base_gd.registry.files().duplicate()
	var wg: Dictionary = base_gd.world_gen().duplicate(true)
	wg["npc_builds"]["artifacts_base"] = 6
	wg["npc_builds"]["artifacts_per_realm"] = 0
	wg["npc_builds"]["artifacts_max"] = 6
	files["world_generation"] = wg
	var art_cfg: Dictionary = base_gd.artifacts_file().duplicate(true)
	art_cfg["equip"]["extra_slots_by_realm"] = [0, 0, 0, 0, 0]
	art_cfg["equip"]["artifact_slot_sense_step"] = 999.0   # 0 sense-derived extra slots pre-tree
	files["items_artifacts"] = art_cfg
	var gd_mod := GameData.new()
	gd_mod.setup(DataRegistry.from_files(files))

	# Minimal deterministic tree: kim start -> +4 artifact_slots notable -> Cap #2 (+1 extra slot) notable.
	var mini_tree := DaoDoTree.new()
	mini_tree._read({
		"baseline": "v5",
		"starts": {"kim": 1},
		"nodes": [
			{"id": 1, "x": 0.0, "y": 0.0, "kind": "start", "name": "Kim Start", "area": "exact"},
			{"id": 2, "x": 1.0, "y": 0.0, "kind": "notable", "name": "Sense Vault", "area": "el:kim",
				"mods": [{"stat": "artifact_slots", "value": 4, "w": 8.0}]},
			{"id": 3, "x": 2.0, "y": 0.0, "kind": "notable", "name": "Divided Sense", "area": "el:kim", "cap": 2},
		],
		"edges": [[1, 2], [2, 3]],
	})
	var db := WorldDB.new()
	var gen := BuildGenerator.new(gd_mod, mini_tree, db)
	var lc := LinhCan.new()
	lc.elements = {"kim": 80.0}
	var pid: String = gen.create_person(rng(23), {
		"realm_index": 2,
		"stage": 0,
		"archetype": "kiem_tu",
		"linh_can": lc,
	})
	var c := Character.from_dict(db.get_record("people", pid))
	assert_true(c.tree_nodes.has(2) and c.tree_nodes.has(3), "Đạo Đồ opened both +4 artifact_slots and Cap #2")
	assert_true(c.has_capability(2), "Cap #2 granted before gear equipping")
	# Without tree-before-equip, extra_limit would be 0 and only 1 weapon base slot would fill.
	# With tree-before-equip: 1 weapon base + 4 (artifact_slots) + 1 (Cap #2) = 6 equipped, 0 unslotted.
	assert_eq(c.equipped.size(), 6, "all 6 kiem_tu weapons equipped via live tree extra slots")
	var assigned: Dictionary = EquipSlots.assign(c, gd_mod, db, StatSheet.build(c, gd_mod, db, mini_tree))
	assert_true(assigned.unslotted.is_empty(), "zero unslotted gear when tree runs before equip")
