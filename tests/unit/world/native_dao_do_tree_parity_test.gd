extends DaoTestSuite
## Comprehensive parity & microbenchmark test suite for Tier 2C Kernel 7A (`NativeDaoDoTree`):
##   1. All cast targets from `assets/data/world_history.json` (`cast_builds`) + 500 random
##      `(start_set, target, block_mask, linh_can)` queries on the real v5 tree: 100% identical paths.
##   2. Synthetic tie-break & edge cases (`is_equal_approx` float tie, lowest-ID ancestor tie-break,
##      Chaos gate blocked vs open, capability notable realm gate, already-open, unreachable,
##      negative/zero `area_scale`, sparse/large node IDs).
##   3. `add_mods_numeric()` + `held_effects()` parity over 500 diverse real NPCs from
##      `TestFixtures.cached_world(101)` plus Chaos/variant/multi-effect edge cases: 0 diff on integer grid.
##   4. Microbenchmark comparing BEFORE (`force_gdscript = true`) vs AFTER (native) for `path_to()`
##      (600 queries) and `add_mods_numeric()` (500 NPCs).

const _WorldSimBackend := preload("res://src/gameplay/world/world_sim_backend.gd")
const _ELEMENTS := ["moc", "hoa", "tho", "kim", "thuy"]
const _VARIANTS := ["bang", "phong", "loi", "quang", "am", "hon_don"]

var _gd: GameData
var _tree: DaoDoTree
var _realm_by_id: Dictionary = {}


func before() -> void:
	super()
	_WorldSimBackend.force_gdscript = false
	_gd = game_data()
	_tree = TestFixtures.tree()
	_realm_by_id.clear()
	var realms: Array = _gd.realms()
	for i in realms.size():
		_realm_by_id[str(realms[i].get("id", ""))] = i


func after_test() -> void:
	_WorldSimBackend.force_gdscript = false
	super()


func after() -> void:
	_WorldSimBackend.force_gdscript = false
	super()


func _make_char(elements: Dictionary, variants: Dictionary = {}, realm: int = 2, road: Dictionary = {}) -> Character:
	var c := Character.new()
	c.realm_index = realm
	c.linh_can.elements = elements.duplicate()
	c.linh_can.variants = variants.duplicate()
	c.linh_can.road = road.duplicate()
	c.linh_can.recompute_derived(_gd)
	return c


func _clone_gd_with_fx(fx_patch: Dictionary) -> GameData:
	var files: Dictionary = _gd.registry.files().duplicate()
	var el_f: Dictionary = _gd.elements_file().duplicate(true)
	var eff: Dictionary = Dictionary(el_f.get("element_effects", {})).duplicate(true)
	for k in fx_patch:
		eff[k] = fx_patch[k]
	el_f["element_effects"] = eff
	files["character_elements"] = el_f
	var gd_mod := GameData.new()
	gd_mod.setup(DataRegistry.from_files(files))
	return gd_mod


func test_adapter_availability_and_lazy_bake_toggle() -> void:
	assert_true(_WorldSimBackend.is_native_dao_do_tree_available(), "NativeDaoDoTree must be registered in ClassDB")

	# Verify a fresh DaoDoTree whose first call runs under force_gdscript=true still lazily bakes when restored.
	var mini := DaoDoTree.new()
	mini._read({
		"baseline": "test",
		"starts": {"hoa": 1},
		"nodes": [
			{"id": 1, "kind": "start", "area": "exact"},
			{"id": 2, "kind": "small", "area": "el:hoa", "mods": [{"stat": "attack_pct", "value": 3.0, "w": 1.0}]},
		],
		"edges": [[1, 2]],
	})
	var c := _make_char({"hoa": 60.0}, {}, 2)
	c.tree_nodes = [1]

	_WorldSimBackend.force_gdscript = true
	assert_false(_WorldSimBackend.is_native_dao_do_tree_available(), "force_gdscript disables NativeDaoDoTree")
	assert_eq(mini.path_to(c, _gd, 2), [2], "GDScript fallback works on fresh tree")
	assert_true(mini._native_tree == null, "native tree not baked while force_gdscript=true")

	_WorldSimBackend.force_gdscript = false
	assert_eq(mini.path_to(c, _gd, 2), [2], "native path works after restoring force_gdscript=false")
	assert_true(mini._native_tree != null, "native tree lazily baked once restored")


func test_path_to_parity_all_cast_targets_and_500_random_queries() -> void:
	assert_true(_WorldSimBackend.is_native_dao_do_tree_available(), "NativeDaoDoTree must be available")

	var wh: Dictionary = _gd.file("world_history")
	var cast_builds: Dictionary = wh.get("cast_builds", {})
	var people_realm: Dictionary = {}
	for p in wh.get("people", []):
		if p is Dictionary:
			var pd: Dictionary = p as Dictionary
			people_realm[str(pd.get("key", ""))] = int(_realm_by_id.get(str(pd.get("realm", "")), 2))

	# Part A: All cast targets in assets/data/world_history.json (sequential open-set progression).
	var cast_targets_checked: int = 0
	var cast_nonempty: int = 0
	var cast_mismatches: int = 0
	for raw_key in cast_builds:
		var key: String = str(raw_key)
		var spec: Dictionary = cast_builds[raw_key] as Dictionary
		var tb: Dictionary = spec.get("tree", {})
		var targets: Array = Array(tb.get("targets", []))
		if targets.is_empty():
			continue
		var root_d: Dictionary = spec.get("root", {})
		var r_idx: int = int(people_realm.get(key, 2))
		var c := _make_char(
			Dictionary(root_d.get("elements", {})),
			Dictionary(root_d.get("variants", {})),
			r_idx
		)
		var start_id_str: String = str(tb.get("start", ""))
		var start_nid: int = int(_tree.starts.get(start_id_str, -1)) if start_id_str != "" else _tree.npc_start(c.linh_can, _gd)
		if start_nid < 0:
			start_nid = _tree.npc_start(c.linh_can, _gd)
		c.tree_nodes = [start_nid] if start_nid >= 0 else []
		c.tree_points = 10000

		for raw_tid in targets:
			var tid: int = int(raw_tid)
			_WorldSimBackend.force_gdscript = true
			var p_gd: Array = _tree.path_to(c, _gd, tid)
			_WorldSimBackend.force_gdscript = false
			var p_nat: Array = _tree.path_to(c, _gd, tid)
			cast_targets_checked += 1
			if not p_gd.is_empty():
				cast_nonempty += 1
			if p_nat != p_gd:
				cast_mismatches += 1
				assert_eq(p_nat, p_gd, "cast %s target #%d path mismatch" % [key, tid])
				if cast_mismatches >= 5:
					break
			for step_id in p_nat:
				_tree.open_node(c, int(step_id), _gd)
		if cast_mismatches >= 5:
			break

	assert_eq(cast_mismatches, 0, "0 mismatches across all %d cast targets" % cast_targets_checked)
	assert_true(cast_targets_checked >= 2000, "checked all cast_builds targets (got %d)" % cast_targets_checked)
	assert_true(cast_nonempty > 0, "cast targets produced non-empty paths (got %d)" % cast_nonempty)

	# Part B: 500 deterministic random (start_set, target, block_mask, linh_can) queries on the real v5 tree.
	var all_ids: PackedInt32Array = _tree._idx_to_id
	var n_nodes: int = all_ids.size()
	var start_ids: Array = _tree.starts.values()
	var r := RandomNumberGenerator.new()
	r.seed = 20260701

	var rand_mismatches: int = 0
	var rand_nonempty: int = 0
	for qi in 500:
		var elems: Dictionary = {}
		var vars: Dictionary = {}
		var road: Dictionary = {}
		var profile: int = qi % 5
		if profile == 0:
			# 5-element root, half gate-open (> 30) and half gate-closed (<= 30).
			var min_p: float = 35.0 if (qi % 10 == 0) else 15.0
			for e in _ELEMENTS:
				elems[e] = r.randf_range(min_p, 95.0)
		elif profile == 1:
			# Chaos variant root (always gate-open).
			for e in _ELEMENTS:
				elems[e] = r.randf_range(20.0, 80.0)
			vars["hon_don"] = r.randf_range(20.0, 95.0)
		elif profile == 2:
			# Variant + 1-2 base elements + road purity.
			elems[_ELEMENTS[r.randi() % _ELEMENTS.size()]] = r.randf_range(10.0, 95.0)
			var vid: String = _VARIANTS[r.randi() % (_VARIANTS.size() - 1)]
			vars[vid] = r.randf_range(10.0, 95.0)
			road[_ELEMENTS[r.randi() % _ELEMENTS.size()]] = r.randf_range(0.0, 20.0)
		else:
			# 1..3 base elements with optional road purity.
			var k_el: int = 1 + (r.randi() % 3)
			for _j in k_el:
				elems[_ELEMENTS[r.randi() % _ELEMENTS.size()]] = r.randf_range(5.0, 100.0)
			if r.randi() % 2 == 0:
				road[_ELEMENTS[r.randi() % _ELEMENTS.size()]] = r.randf_range(1.0, 15.0)

		var realm: int = r.randi() % 5
		var c := _make_char(elems, vars, realm, road)

		# Build a connected open_nodes cluster of size 1..50 from a random start.
		var cur: int = int(start_ids[r.randi() % start_ids.size()])
		var open_set: Dictionary = {cur: true}
		var open_list: Array = [cur]
		var walk_steps: int = r.randi() % 50
		for _w in walk_steps:
			var from_id: int = int(open_list[r.randi() % open_list.size()])
			var nbs: Array = _tree.neighbors(from_id)
			if not nbs.is_empty():
				var nxt: int = int(nbs[r.randi() % nbs.size()])
				if not open_set.has(nxt):
					open_set[nxt] = true
					open_list.append(nxt)
		c.tree_nodes = open_list

		var target_id: int
		if qi % 25 == 0:
			target_id = int(open_list[r.randi() % open_list.size()]) # already-open
		elif qi % 25 == 1:
			target_id = -77 if (qi % 2 == 0) else 999999 # invalid ID
		else:
			target_id = all_ids[r.randi() % n_nodes]

		_WorldSimBackend.force_gdscript = true
		var p_gd: Array = _tree.path_to(c, _gd, target_id)
		_WorldSimBackend.force_gdscript = false
		var p_nat: Array = _tree.path_to(c, _gd, target_id)

		if not p_gd.is_empty():
			rand_nonempty += 1
		if p_nat != p_gd:
			rand_mismatches += 1
			assert_eq(p_nat, p_gd, "random query #%d (realm=%d, target=%d) path mismatch" % [qi, realm, target_id])
			if rand_mismatches >= 5:
				break

	assert_eq(rand_mismatches, 0, "0 mismatches across 500 random v5 queries")
	assert_true(rand_nonempty > 300, "most random queries produced non-empty paths (got %d)" % rand_nonempty)
	if OS.has_environment("DAO_TEST_VERBOSE"):
		print("[NativeDaoDoTree Parity] cast_targets=%d (nonempty=%d), random=500 (nonempty=%d): 0 mismatches" % [
			cast_targets_checked, cast_nonempty, rand_nonempty
		])


func test_synthetic_tie_breaks_and_edge_cases() -> void:
	assert_true(_WorldSimBackend.is_native_dao_do_tree_available(), "NativeDaoDoTree must be available")

	# 1. Exact `is_equal_approx` float tie (CMP_EPSILON = 1e-5) vs non-tie:
	# Node 30 has w = 10.0 + 1e-7 (within is_equal_approx of 10.0 -> lower ID 20 must win).
	# Node 40 has w = 10.0 + 5e-4 (outside is_equal_approx -> higher value 40 must win).
	var approx_tree := DaoDoTree.new()
	approx_tree._read({
		"baseline": "test",
		"starts": {"hoa": 1},
		"nodes": [
			{"id": 1, "kind": "start", "area": "exact"},
			{"id": 30, "kind": "small", "area": "exact", "mods": [{"stat": "attack_pct", "value": 1.0, "w": 10.0000001}]},
			{"id": 20, "kind": "small", "area": "exact", "mods": [{"stat": "attack_pct", "value": 1.0, "w": 10.0}]},
			{"id": 99, "kind": "notable", "area": "exact", "mods": [{"stat": "attack_pct", "value": 1.0, "w": 1.0}]},
		],
		"edges": [[1, 30], [1, 20], [30, 99], [20, 99]],
	})
	var c_base := _make_char({"hoa": 60.0}, {}, 2)
	c_base.tree_nodes = [1]
	_WorldSimBackend.force_gdscript = true
	var gd_tie: Array = approx_tree.path_to(c_base, _gd, 99)
	_WorldSimBackend.force_gdscript = false
	var nat_tie: Array = approx_tree.path_to(c_base, _gd, 99)
	assert_eq(nat_tie, [20, 99], "within is_equal_approx -> lower ID 20 wins")
	assert_eq(nat_tie, gd_tie, "is_equal_approx tie matches GDScript")

	var non_tie_tree := DaoDoTree.new()
	non_tie_tree._read({
		"baseline": "test",
		"starts": {"hoa": 1},
		"nodes": [
			{"id": 1, "kind": "start", "area": "exact"},
			{"id": 30, "kind": "small", "area": "exact", "mods": [{"stat": "attack_pct", "value": 1.0, "w": 10.0005}]},
			{"id": 20, "kind": "small", "area": "exact", "mods": [{"stat": "attack_pct", "value": 1.0, "w": 10.0}]},
			{"id": 99, "kind": "notable", "area": "exact", "mods": [{"stat": "attack_pct", "value": 1.0, "w": 1.0}]},
		],
		"edges": [[1, 30], [1, 20], [30, 99], [20, 99]],
	})
	_WorldSimBackend.force_gdscript = true
	var gd_nt: Array = non_tie_tree.path_to(c_base, _gd, 99)
	_WorldSimBackend.force_gdscript = false
	var nat_nt: Array = non_tie_tree.path_to(c_base, _gd, 99)
	assert_eq(nat_nt, [30, 99], "outside is_equal_approx -> higher weight 30 wins")
	assert_eq(nat_nt, gd_nt, "outside is_equal_approx matches GDScript")

	# 2. Lowest-ID ancestor tie-break: path [10, 50, 99] must beat [20, 5, 99] even though 5 < 50.
	var anc_tree := DaoDoTree.new()
	anc_tree._read({
		"baseline": "test",
		"starts": {"hoa": 1},
		"nodes": [
			{"id": 1, "kind": "start", "area": "exact"},
			{"id": 20, "kind": "small", "area": "exact", "mods": [{"stat": "attack_pct", "value": 1.0, "w": 2.0}]},
			{"id": 10, "kind": "small", "area": "exact", "mods": [{"stat": "attack_pct", "value": 1.0, "w": 2.0}]},
			{"id": 5, "kind": "small", "area": "exact", "mods": [{"stat": "attack_pct", "value": 1.0, "w": 2.0}]},
			{"id": 50, "kind": "small", "area": "exact", "mods": [{"stat": "attack_pct", "value": 1.0, "w": 2.0}]},
			{"id": 99, "kind": "notable", "area": "exact", "mods": [{"stat": "attack_pct", "value": 1.0, "w": 1.0}]},
		],
		"edges": [[1, 20], [20, 5], [5, 99], [1, 10], [10, 50], [50, 99]],
	})
	_WorldSimBackend.force_gdscript = true
	var gd_anc: Array = anc_tree.path_to(c_base, _gd, 99)
	_WorldSimBackend.force_gdscript = false
	var nat_anc: Array = anc_tree.path_to(c_base, _gd, 99)
	assert_eq(nat_anc, [10, 50, 99], "lowest-ID earliest ancestor (10 < 20) wins despite 50 > 5")
	assert_eq(nat_anc, gd_anc, "lowest-ID ancestor tie-break matches GDScript")

	# 3. Chaos gate blocked vs open + capability realm gate + unreachable + already-open.
	var gate_tree := DaoDoTree.new()
	gate_tree._read({
		"baseline": "test",
		"starts": {"hoa": 1},
		"nodes": [
			{"id": 1, "kind": "start", "area": "exact"},
			{"id": 2, "kind": "small", "area": "chaos", "gate": "chaos", "mods": [{"stat": "attack_pct", "value": 2.0, "w": 1.0}]},
			{"id": 3, "kind": "notable", "area": "exact", "mods": [{"stat": "attack_pct", "value": 2.0, "w": 1.0}]},
			{"id": 4, "kind": "small", "area": "exact", "mods": [{"stat": "attack_pct", "value": 2.0, "w": 1.0}]},
			{"id": 5, "kind": "small", "area": "exact", "mods": [{"stat": "attack_pct", "value": 2.0, "w": 1.0}]},
			{"id": 6, "kind": "notable", "area": "exact", "cap": 2, "mods": [{"stat": "than_thuc_pct", "value": 5.0, "w": 1.0}]},
			{"id": 7, "kind": "small", "area": "exact", "mods": [{"stat": "attack_pct", "value": 1.0, "w": 1.0}]}, # disconnected
		],
		"edges": [[1, 2], [2, 3], [1, 4], [4, 5], [5, 3], [1, 6]],
	})
	var c_closed := _make_char({"hoa": 60.0}, {}, 1)
	c_closed.tree_nodes = [1]
	var c_open_5 := _make_char({"moc": 50.0, "hoa": 50.0, "tho": 50.0, "kim": 50.0, "thuy": 50.0}, {}, 2)
	c_open_5.tree_nodes = [1]
	var c_open_chaos := _make_char({"hoa": 40.0}, {"hon_don": 70.0}, 2)
	c_open_chaos.tree_nodes = [1]

	for case_pair in [
		[c_closed, 3, [4, 5, 3], "gate closed detours around Chaos node 2"],
		[c_closed, 2, [], "gate closed blocks gated target 2"],
		[c_closed, 6, [], "low realm blocks cap notable 6"],
		[c_closed, 1, [], "already-open target returns []"],
		[c_closed, 7, [], "disconnected unreachable target returns []"],
		[c_closed, 999, [], "non-existent target returns []"],
		[c_open_5, 3, [2, 3], "5-element gate open takes shortcut via node 2"],
		[c_open_5, 6, [6], "Core Formation opens cap notable 6"],
		[c_open_chaos, 3, [2, 3], "Chaos root gate open takes shortcut via node 2"],
	]:
		var ch: Character = case_pair[0]
		var tgt: int = int(case_pair[1])
		var expected: Array = case_pair[2]
		var msg: String = str(case_pair[3])
		_WorldSimBackend.force_gdscript = true
		var p_gd: Array = gate_tree.path_to(ch, _gd, tgt)
		_WorldSimBackend.force_gdscript = false
		var p_nat: Array = gate_tree.path_to(ch, _gd, tgt)
		assert_eq(p_nat, expected, msg)
		assert_eq(p_nat, p_gd, "%s (parity)" % msg)

	# Empty open_nodes -> [].
	var c_empty := _make_char({"hoa": 60.0}, {}, 2)
	c_empty.tree_nodes = []
	_WorldSimBackend.force_gdscript = true
	var p_gd_e: Array = gate_tree.path_to(c_empty, _gd, 3)
	_WorldSimBackend.force_gdscript = false
	var p_nat_e: Array = gate_tree.path_to(c_empty, _gd, 3)
	assert_eq(p_nat_e, [], "empty open_nodes returns []")
	assert_eq(p_nat_e, p_gd_e, "empty open_nodes parity")

	# 4. Negative and zero area_scale parity:
	# Path A goes through node 10 (el:kim, w=5.0); Path B goes through node 20 (el:kim, w=1.0).
	# With absent_element_tree_scale = 0.0 -> both values are 0.0, so lower ID 10 wins!
	# With absent_element_tree_scale = -0.5 -> node 10 has value -2.5, node 20 has value -0.5, so 20 wins!
	var scale_tree := DaoDoTree.new()
	scale_tree._read({
		"baseline": "test",
		"starts": {"hoa": 1},
		"nodes": [
			{"id": 1, "kind": "start", "area": "exact"},
			{"id": 10, "kind": "small", "area": "el:kim", "mods": [{"stat": "attack_pct", "value": 5.0, "w": 5.0}]},
			{"id": 20, "kind": "small", "area": "el:kim", "mods": [{"stat": "attack_pct", "value": 1.0, "w": 1.0}]},
			{"id": 30, "kind": "notable", "area": "exact", "mods": [{"stat": "attack_pct", "value": 1.0, "w": 1.0}]},
		],
		"edges": [[1, 10], [10, 30], [1, 20], [20, 30]],
	})
	var c_hoa := _make_char({"hoa": 60.0}, {}, 2)
	c_hoa.tree_nodes = [1]

	var gd_zero := _clone_gd_with_fx({"absent_element_tree_scale": 0.0})
	_WorldSimBackend.force_gdscript = true
	var gd_z: Array = scale_tree.path_to(c_hoa, gd_zero, 30)
	_WorldSimBackend.force_gdscript = false
	var nat_z: Array = scale_tree.path_to(c_hoa, gd_zero, 30)
	assert_eq(nat_z, [10, 30], "zero area_scale ties at 0 -> lower ID 10 wins")
	assert_eq(nat_z, gd_z, "zero area_scale parity")

	var gd_neg := _clone_gd_with_fx({"absent_element_tree_scale": -0.5})
	_WorldSimBackend.force_gdscript = true
	var gd_n: Array = scale_tree.path_to(c_hoa, gd_neg, 30)
	_WorldSimBackend.force_gdscript = false
	var nat_n: Array = scale_tree.path_to(c_hoa, gd_neg, 30)
	assert_eq(nat_n, [20, 30], "negative area_scale picks less-negative node 20 (-0.5 > -2.5)")
	assert_eq(nat_n, gd_n, "negative area_scale parity")

	# 5. Non-dense node IDs (> 65536 and negative) exercising hash-map ID lookup path in C++ & GDScript.
	var sparse_tree := DaoDoTree.new()
	sparse_tree._read({
		"baseline": "test",
		"starts": {"hoa": 100001},
		"nodes": [
			{"id": 100001, "kind": "start", "area": "exact"},
			{"id": 100002, "kind": "small", "area": "el:hoa", "mods": [{"stat": "attack_pct", "value": 4.5, "w": 2.0}]},
			{"id": -5, "kind": "notable", "area": "el:hoa", "effect": "Spirit Garden", "mods": [{"stat": "defense_pct", "value": 3.0, "w": 3.0}]},
		],
		"edges": [[100001, 100002], [100002, -5]],
	})
	var c_sp := _make_char({"hoa": 75.0}, {}, 2)
	c_sp.tree_nodes = [100001]
	_WorldSimBackend.force_gdscript = true
	var gd_sp: Array = sparse_tree.path_to(c_sp, _gd, -5)
	_WorldSimBackend.force_gdscript = false
	var nat_sp: Array = sparse_tree.path_to(c_sp, _gd, -5)
	assert_eq(nat_sp, [100002, -5], "sparse/negative IDs route correctly")
	assert_eq(nat_sp, gd_sp, "sparse/negative IDs parity")

	c_sp.tree_nodes = [100001, 100002, -5]
	var sh_sp_gd := StatSheet.new()
	sh_sp_gd._gd = _gd
	sh_sp_gd._numeric = true
	var sh_sp_nat := StatSheet.new()
	sh_sp_nat._gd = _gd
	sh_sp_nat._numeric = true
	_WorldSimBackend.force_gdscript = true
	sparse_tree.add_mods_numeric(c_sp, _gd, sh_sp_gd)
	var fx_sp_gd: Array = sparse_tree.held_effects(c_sp)
	_WorldSimBackend.force_gdscript = false
	sparse_tree.add_mods_numeric(c_sp, _gd, sh_sp_nat)
	var fx_sp_nat: Array = sparse_tree.held_effects(c_sp)
	assert_eq(sh_sp_nat._num_sums, sh_sp_gd._num_sums, "sparse/negative IDs add_mods_numeric 0 diff")
	assert_eq(fx_sp_nat, ["Spirit Garden"], "sparse/negative IDs held_effects")
	assert_eq(fx_sp_nat, fx_sp_gd, "sparse/negative IDs held_effects parity")


func test_add_mods_numeric_and_held_effects_parity_500_real_npcs() -> void:
	assert_true(_WorldSimBackend.is_native_dao_do_tree_available(), "NativeDaoDoTree must be available")

	var db: WorldDB = TestFixtures.cached_world(101, _gd)
	var people: Array = db.all("people")
	var npcs: Array = []
	for p in people:
		if not bool(p.get("alive", true)) or bool(p.get("is_player", false)):
			continue
		npcs.append(Character.from_dict(p))
		if npcs.size() >= 500:
			break
	assert_eq(npcs.size(), 500, "loaded 500 real living NPCs from cached_world(101)")

	# Also append synthetic Chaos-gate-open, Chaos-gate-closed, variant, and multi-effect NPCs to guarantee full branch coverage.
	var chaos_node_ids: Array = []
	var effect_node_ids: Array = []
	for nid in _tree.nodes:
		var nd: Dictionary = _tree.nodes[nid]
		if int(nd.get("area_kind", DaoDoTree.AREA_EXACT)) == DaoDoTree.AREA_CHAOS and nd.has("mods") and chaos_node_ids.size() < 25:
			chaos_node_ids.append(int(nid))
		if _tree._effect_nodes.has(int(nid)) and effect_node_ids.size() < 6:
			effect_node_ids.append(int(nid))
	assert_true(chaos_node_ids.size() >= 10, "found real Chaos-area nodes with mods")
	assert_true(effect_node_ids.size() >= 4, "found real Effect nodes")

	var c_chaos_open := _make_char({"moc": 55.0, "hoa": 45.0, "tho": 65.0, "kim": 75.0, "thuy": 40.0}, {}, 4)
	c_chaos_open.tree_nodes = chaos_node_ids + [effect_node_ids[3], effect_node_ids[0], effect_node_ids[2], effect_node_ids[0]] # unsorted + duplicate
	var c_chaos_closed := _make_char({"moc": 25.0, "hoa": 45.0, "tho": 65.0, "kim": 75.0, "thuy": 40.0}, {}, 2)
	c_chaos_closed.tree_nodes = chaos_node_ids + [effect_node_ids[1]]
	var c_hon_don := _make_char({"moc": 50.0, "hoa": 50.0, "tho": 50.0, "kim": 50.0, "thuy": 50.0}, {"hon_don": 82.0}, 4)
	c_hon_don.tree_nodes = chaos_node_ids + effect_node_ids
	var c_variants := _make_char({"thuy": 72.0, "kim": 68.0, "hoa": 54.0}, {"bang": 85.0, "loi": 77.0, "phong": 61.0}, 3, {"hoa": 6.0, "bang": 4.0})
	var var_node_ids: Array = []
	for nid in _tree.nodes:
		var ak: int = int(_tree.nodes[nid].get("area_kind", DaoDoTree.AREA_EXACT))
		if (ak == DaoDoTree.AREA_VARIANT or ak == DaoDoTree.AREA_BORDER) and _tree.nodes[nid].has("mods") and var_node_ids.size() < 40:
			var_node_ids.append(int(nid))
	c_variants.tree_nodes = var_node_ids + [-123, 999999] # includes invalid IDs

	var all_chars: Array = npcs + [c_chaos_open, c_chaos_closed, c_hon_don, c_variants]
	var units_map: Dictionary = StatSheet._gd_meta_for(_gd).units as Dictionary
	var stat_keys_checked: int = 0
	var effects_nonempty: int = 0
	var stat_mismatches: int = 0
	var fx_mismatches: int = 0

	for idx in all_chars.size():
		var c: Character = all_chars[idx]
		var sh_gd := StatSheet.new()
		sh_gd._gd = _gd
		sh_gd._numeric = true
		sh_gd._units_cache = units_map

		var sh_nat := StatSheet.new()
		sh_nat._gd = _gd
		sh_nat._numeric = true
		sh_nat._units_cache = units_map

		_WorldSimBackend.force_gdscript = true
		_tree.add_mods_numeric(c, _gd, sh_gd)
		var fx_gd: Array = _tree.held_effects(c)

		_WorldSimBackend.force_gdscript = false
		_tree.add_mods_numeric(c, _gd, sh_nat)
		var fx_nat: Array = _tree.held_effects(c)

		if not fx_gd.is_empty():
			effects_nonempty += 1

		var keys_gd: Array = sh_gd._num_sums.keys()
		var keys_nat: Array = sh_nat._num_sums.keys()
		keys_gd.sort()
		keys_nat.sort()
		if keys_nat != keys_gd:
			stat_mismatches += 1
			assert_eq(keys_nat, keys_gd, "NPC #%d stat keys mismatch" % idx)
		else:
			for k in keys_gd:
				stat_keys_checked += 1
				var v_gd: int = int(sh_gd._num_sums[k])
				var v_nat: int = int(sh_nat._num_sums[k])
				if v_nat != v_gd:
					stat_mismatches += 1
					assert_eq(v_nat, v_gd, "NPC #%d stat %s int grid mismatch" % [idx, str(k)])
					break

		if fx_nat != fx_gd:
			fx_mismatches += 1
			assert_eq(fx_nat, fx_gd, "NPC #%d held_effects mismatch" % idx)

		# Also verify full StatSheet.build_numeric parity on the first 60 NPCs + all 4 synthetic edge chars.
		if idx < 60 or idx >= 500:
			_WorldSimBackend.force_gdscript = true
			var full_gd: StatSheet = StatSheet.build_numeric(c, _gd, db, _tree)
			_WorldSimBackend.force_gdscript = false
			var full_nat: StatSheet = StatSheet.build_numeric(c, _gd, db, _tree)
			assert_eq(full_nat._num_sums, full_gd._num_sums, "NPC #%d StatSheet.build_numeric _num_sums exact 0 diff" % idx)
			assert_eq(full_nat._held_effects, full_gd._held_effects, "NPC #%d StatSheet.build_numeric _held_effects exact parity" % idx)

	assert_eq(stat_mismatches, 0, "0 integer-grid stat mismatches across %d characters (%d stat keys)" % [all_chars.size(), stat_keys_checked])
	assert_eq(fx_mismatches, 0, "0 held_effects mismatches across %d characters" % all_chars.size())
	assert_true(stat_keys_checked > 3000, "checked thousands of stat keys (got %d)" % stat_keys_checked)
	assert_true(effects_nonempty > 0, "verified non-empty held_effects (got %d chars)" % effects_nonempty)
	if OS.has_environment("DAO_TEST_VERBOSE"):
		print("[NativeDaoDoTree Mods Parity] chars=%d, stat_keys_checked=%d, chars_with_effects=%d: 0 diffs" % [
			all_chars.size(), stat_keys_checked, effects_nonempty
		])


func test_microbench_path_to_and_add_mods_numeric() -> void:
	assert_true(_WorldSimBackend.is_native_dao_do_tree_available(), "NativeDaoDoTree must be available")

	# Prepare 600 realistic path_to queries from world_history cast_builds.
	var wh: Dictionary = _gd.file("world_history")
	var cast_builds: Dictionary = wh.get("cast_builds", {})
	var queries: Array = [] # [Character, target_id]
	for raw_key in cast_builds:
		var spec: Dictionary = cast_builds[raw_key] as Dictionary
		var tb: Dictionary = spec.get("tree", {})
		var targets: Array = Array(tb.get("targets", []))
		if targets.is_empty():
			continue
		var root_d: Dictionary = spec.get("root", {})
		var c := _make_char(Dictionary(root_d.get("elements", {})), Dictionary(root_d.get("variants", {})), 3)
		var start_id_str: String = str(tb.get("start", ""))
		var start_nid: int = int(_tree.starts.get(start_id_str, -1)) if start_id_str != "" else _tree.npc_start(c.linh_can, _gd)
		if start_nid < 0:
			start_nid = _tree.npc_start(c.linh_can, _gd)
		if start_nid < 0:
			continue
		c.tree_nodes = [start_nid]
		for raw_tid in targets:
			queries.append([c, int(raw_tid)])
			if queries.size() >= 600:
				break
		if queries.size() >= 600:
			break
	assert_eq(queries.size(), 600, "prepared 600 path_to benchmark queries")

	# Warmup both paths (including lazy native bake).
	_WorldSimBackend.force_gdscript = true
	for i in 10:
		_tree.path_to(queries[i][0], _gd, int(queries[i][1]))
	_WorldSimBackend.force_gdscript = false
	for i in 10:
		_tree.path_to(queries[i][0], _gd, int(queries[i][1]))

	# BEFORE: GDScript path_to (600 queries).
	_WorldSimBackend.force_gdscript = true
	var t0: int = Time.get_ticks_usec()
	var gd_total_len: int = 0
	for q in queries:
		gd_total_len += _tree.path_to(q[0], _gd, int(q[1])).size()
	var path_gd_us: int = Time.get_ticks_usec() - t0

	# AFTER: Native path_to (600 queries).
	_WorldSimBackend.force_gdscript = false
	t0 = Time.get_ticks_usec()
	var nat_total_len: int = 0
	for q in queries:
		nat_total_len += _tree.path_to(q[0], _gd, int(q[1])).size()
	var path_nat_us: int = Time.get_ticks_usec() - t0

	assert_eq(nat_total_len, gd_total_len, "bench path_to total path length parity")

	# Prepare 500 real NPCs for add_mods_numeric benchmark.
	var db: WorldDB = TestFixtures.cached_world(101, _gd)
	var npcs: Array = []
	for p in db.all("people"):
		if not bool(p.get("alive", true)) or bool(p.get("is_player", false)):
			continue
		npcs.append(Character.from_dict(p))
		if npcs.size() >= 500:
			break
	assert_eq(npcs.size(), 500, "prepared 500 NPCs for add_mods_numeric benchmark")

	var units_map: Dictionary = StatSheet._gd_meta_for(_gd).units as Dictionary
	var sheets_gd: Array = []
	var sheets_nat: Array = []
	for _i in 500:
		var sg := StatSheet.new()
		sg._gd = _gd
		sg._numeric = true
		sg._units_cache = units_map
		sheets_gd.append(sg)
		var sn := StatSheet.new()
		sn._gd = _gd
		sn._numeric = true
		sn._units_cache = units_map
		sheets_nat.append(sn)

	# Warmup both paths.
	_WorldSimBackend.force_gdscript = false
	var warm_s := StatSheet.new()
	warm_s._gd = _gd
	warm_s._numeric = true
	warm_s._units_cache = units_map
	_tree.add_mods_numeric(npcs[0], _gd, warm_s)

	# BEFORE: GDScript add_mods_numeric (500 NPCs).
	_WorldSimBackend.force_gdscript = true
	t0 = Time.get_ticks_usec()
	for i in 500:
		_tree.add_mods_numeric(npcs[i], _gd, sheets_gd[i])
	var mods_gd_us: int = Time.get_ticks_usec() - t0

	# AFTER: Native add_mods_numeric (500 NPCs).
	_WorldSimBackend.force_gdscript = false
	t0 = Time.get_ticks_usec()
	for i in 500:
		_tree.add_mods_numeric(npcs[i], _gd, sheets_nat[i])
	var mods_nat_us: int = Time.get_ticks_usec() - t0

	assert_eq((sheets_nat[0] as StatSheet)._num_sums, (sheets_gd[0] as StatSheet)._num_sums, "bench add_mods_numeric parity sample")

	var path_gd_mean: float = float(path_gd_us) / 600.0
	var path_nat_mean: float = float(path_nat_us) / 600.0
	var path_speedup: float = path_gd_mean / maxf(path_nat_mean, 0.001)
	var mods_gd_mean: float = float(mods_gd_us) / 500.0
	var mods_nat_mean: float = float(mods_nat_us) / 500.0
	var mods_speedup: float = mods_gd_mean / maxf(mods_nat_mean, 0.001)

	if OS.has_environment("DAO_TEST_VERBOSE"):
		print("[NativeDaoDoTree Bench] path_to (600 queries): BEFORE=%.2f us/call (%d us), AFTER=%.2f us/call (%d us), speedup=%.2fx" % [
			path_gd_mean, path_gd_us, path_nat_mean, path_nat_us, path_speedup
		])
		print("[NativeDaoDoTree Bench] add_mods_numeric (500 NPCs): BEFORE=%.2f us/NPC (%d us), AFTER=%.2f us/NPC (%d us), speedup=%.2fx" % [
			mods_gd_mean, mods_gd_us, mods_nat_mean, mods_nat_us, mods_speedup
		])
