extends DaoTestSuite
## Bit-for-bit parity tests comparing the native C++17 DaoDoAllocator against the GDScript reference
## implementation in BuildGenerator.allocate(). Verifies exact equality of tree_nodes, tree_points,
## capabilities, linh_can.road, linh_can.variants, stats, alloc_timeout_count delta, post-call rng.state,
## and the next 10 rng.randf() draws.

const _NativeDaoDoAllocator = preload("res://src/gameplay/dao_do/native_dao_do_allocator.gd")
const CYCLE := ["moc", "hoa", "tho", "kim", "thuy"]
const ARCHETYPES := ["kiem_tu", "dan_su", "the_tu", "tran_su", "linh_thuc_su", "phap_tu", "tan_tu"]


func after_test() -> void:
	BuildGenerator.force_gdscript_allocator = false


func _clone_gd(overrides: Dictionary = {}) -> GameData:
	var base_gd := game_data()
	var files: Dictionary = base_gd.registry.files().duplicate()
	for stem in overrides:
		files[stem] = overrides[stem]
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files))
	return gd


func _gd_with_nb(nb_patch: Dictionary) -> GameData:
	var wg: Dictionary = game_data().world_gen().duplicate(true)
	for k in nb_patch:
		wg["npc_builds"][k] = nb_patch[k]
	return _clone_gd({"world_generation": wg})


func _clone_character(src: Character) -> Character:
	var c := Character.new()
	c.realm_index = src.realm_index
	c.stage = src.stage
	c.tree_nodes = src.tree_nodes.duplicate()
	c.tree_points = src.tree_points
	c.capabilities = src.capabilities.duplicate()
	c.linh_can.elements = src.linh_can.elements.duplicate(true)
	c.linh_can.variants = src.linh_can.variants.duplicate(true)
	c.linh_can.road = src.linh_can.road.duplicate(true)
	return c


func _assert_parity(gd: GameData, tree: DaoDoTree, template: Character, focus: Array, seed_val: int,
		label: String, budget_ms_override: float = 0.0) -> Dictionary:
	assert_true(_NativeDaoDoAllocator.is_available(), "Native DaoDoAllocator GDExtension must be loaded (%s)" % label)

	var c_gd := _clone_character(template)
	var c_nat := _clone_character(template)

	var rng_gd := RandomNumberGenerator.new()
	rng_gd.seed = seed_val
	var rng_nat := RandomNumberGenerator.new()
	rng_nat.seed = seed_val

	var stats_gd := {}
	var stats_nat := {}
	var gen := BuildGenerator.new(gd, tree, WorldDB.new())

	var t_before_gd: int = BuildGenerator.alloc_timeout_count
	BuildGenerator.force_gdscript_allocator = true
	gen.allocate(c_gd, rng_gd, focus, stats_gd, budget_ms_override)
	var t_delta_gd: int = BuildGenerator.alloc_timeout_count - t_before_gd
	BuildGenerator.alloc_timeout_count = t_before_gd

	var t_before_nat: int = BuildGenerator.alloc_timeout_count
	BuildGenerator.force_gdscript_allocator = false
	gen.allocate(c_nat, rng_nat, focus, stats_nat, budget_ms_override)
	var t_delta_nat: int = BuildGenerator.alloc_timeout_count - t_before_nat
	BuildGenerator.alloc_timeout_count = t_before_nat

	assert_eq(c_nat.tree_nodes, c_gd.tree_nodes, "%s: tree_nodes exact parity" % label)
	assert_eq(c_nat.tree_points, c_gd.tree_points, "%s: tree_points exact parity" % label)
	assert_eq(c_nat.capabilities, c_gd.capabilities, "%s: capabilities exact parity" % label)
	assert_eq(stats_nat, stats_gd, "%s: stats exact parity" % label)
	assert_eq(t_delta_nat, t_delta_gd, "%s: alloc_timeout_count delta parity" % label)

	# Road dictionary bit-for-bit equality (same keys and exact float values).
	var rk_gd: Array = c_gd.linh_can.road.keys()
	var rk_nat: Array = c_nat.linh_can.road.keys()
	rk_gd.sort()
	rk_nat.sort()
	assert_eq(rk_nat, rk_gd, "%s: linh_can.road keys exact parity" % label)
	for k in rk_gd:
		assert_eq(float(c_nat.linh_can.road[k]), float(c_gd.linh_can.road[k]),
				"%s: linh_can.road[%s] bit-identical" % [label, str(k)])

	# Variants dictionary bit-for-bit equality.
	var vk_gd: Array = c_gd.linh_can.variants.keys()
	var vk_nat: Array = c_nat.linh_can.variants.keys()
	vk_gd.sort()
	vk_nat.sort()
	assert_eq(vk_nat, vk_gd, "%s: linh_can.variants keys exact parity" % label)
	for k in vk_gd:
		assert_eq(float(c_nat.linh_can.variants[k]), float(c_gd.linh_can.variants[k]),
				"%s: linh_can.variants[%s] bit-identical" % [label, str(k)])

	# RNG state and next 10 draws bit-for-bit equality.
	assert_eq(rng_nat.state, rng_gd.state, "%s: post-call rng.state bit-identical" % label)
	for d in 10:
		assert_eq(rng_nat.randf(), rng_gd.randf(), "%s: post-call rng.randf()[%d] bit-identical" % [label, d])

	return {"gd": c_gd, "nat": c_nat, "stats": stats_nat}


func test_parity_all_realms_budgets_and_archetypes() -> void:
	var gd := game_data()
	var tree := TestFixtures.tree()
	var budgets := [1, 18, 50, 120, 150, 300, 566]
	var focuses: Array = []
	for aid in ARCHETYPES:
		focuses.append({"label": aid, "focus": gd.archetype(aid).get("tree_focus", []).duplicate()})
	focuses.append({"label": "empty_focus", "focus": []})
	focuses.append({"label": "chaos_focus", "focus": [DaoDoTree.CHAOS]})

	var case_idx: int = 0
	for r in range(5):
		for bi in budgets.size():
			var pts: int = budgets[bi]
			var f_entry: Dictionary = focuses[(r * budgets.size() + bi) % focuses.size()]
			var c := Character.new()
			c.realm_index = r
			var n_el: int = 1 + (case_idx % 5)
			for k in n_el:
				c.linh_can.elements[CYCLE[(case_idx + k) % 5]] = float(25 + ((case_idx * 17 + k * 23) % 75))
			var sid: int = tree.npc_start(c.linh_can, gd)
			c.tree_nodes = [sid]
			c.tree_points = pts
			_assert_parity(gd, tree, c, f_entry.focus, 1000 + case_idx,
					"r=%d pts=%d focus=%s" % [r, pts, f_entry.label])
			case_idx += 1

	# Ensure every archetype + empty + chaos focus is explicitly tested at high budget (300 pts, realm 4).
	for i in focuses.size():
		var f_entry: Dictionary = focuses[i]
		var c := Character.new()
		c.realm_index = 4
		c.linh_can.elements = {"moc": 65.0, "hoa": 72.0, "tho": 58.0, "kim": 81.0, "thuy": 49.0}
		c.tree_nodes = [tree.npc_start(c.linh_can, gd)]
		c.tree_points = 300
		_assert_parity(gd, tree, c, f_entry.focus, 2000 + i, "full_focus_%s" % f_entry.label)


func test_parity_roots_variants_and_border_lands() -> void:
	var gd := game_data()
	var tree := TestFixtures.tree()

	var cases: Array = [
		{"name": "single_kim", "el": {"kim": 85.0}, "var": {}, "focus": ["kim"]},
		{"name": "dual_hoa_kim_loi", "el": {"hoa": 60.0, "kim": 70.0}, "var": {"loi": 65.0}, "focus": ["loi", "hoa"]},
		{"name": "dual_tho_thuy_am", "el": {"tho": 55.0, "thuy": 75.0}, "var": {"am": 51.0}, "focus": ["am"]},
		{"name": "single_hoa_quang", "el": {"hoa": 80.0}, "var": {"quang": 64.0}, "focus": ["quang", "hoa"]},
		{"name": "single_thuy_bang", "el": {"thuy": 72.0}, "var": {"bang": 72.0}, "focus": ["bang", "thuy"]},
		{"name": "innate_phong_with_parents", "el": {"thuy": 50.0, "moc": 50.0}, "var": {"phong": 45.0}, "focus": ["phong", "moc"]},
		{"name": "innate_phong_without_parents", "el": {"hoa": 70.0}, "var": {"phong": 68.0}, "focus": ["phong"]},
		{"name": "innate_huyet", "el": {"tho": 65.0, "hoa": 50.0}, "var": {"huyet": 77.0}, "focus": ["huyet", "tho"]},
		{"name": "innate_hu_khong", "el": {"kim": 62.0}, "var": {"hu_khong": 90.0}, "focus": ["hu_khong"]},
		{"name": "five_el_with_hon_don", "el": {"moc": 45.0, "hoa": 55.0, "tho": 65.0, "kim": 75.0, "thuy": 85.0},
			"var": {"hon_don": 63.0}, "focus": [DaoDoTree.CHAOS]},
		{"name": "five_el_gate_open_no_hon_don", "el": {"moc": 35.0, "hoa": 45.0, "tho": 55.0, "kim": 65.0, "thuy": 75.0},
			"var": {}, "focus": [DaoDoTree.CHAOS, "moc"]},
		{"name": "triple_border_focus", "el": {"moc": 70.0, "hoa": 70.0, "tho": 70.0}, "var": {}, "focus": ["moc", "hoa"]},
	]

	for i in cases.size():
		var cs: Dictionary = cases[i]
		var c := Character.new()
		c.realm_index = 4
		c.linh_can.elements = cs["el"].duplicate()
		c.linh_can.variants = cs["var"].duplicate()
		c.linh_can.recompute_derived(gd)
		c.tree_nodes = [tree.npc_start(c.linh_can, gd)]
		c.tree_points = 250
		_assert_parity(gd, tree, c, cs["focus"], 3000 + i, cs["name"])


func test_parity_chaos_gate_flip_mid_allocation_and_parked_unparking() -> void:
	var gd_j0 := _gd_with_nb({"tree_score_jitter": 0.0})
	var mini := DaoDoTree.new()
	mini._read({
		"baseline": "v5",
		"starts": {"hoa": 1},
		"nodes": [
			{"id": 1, "x": 0.0, "y": 0.0, "kind": "start", "name": "Fire Start", "area": "exact"},
			{"id": 2, "x": 1.0, "y": 0.0, "kind": "notable", "name": "Gated Chaos Notable", "area": "chaos", "gate": "chaos"},
			{"id": 3, "x": 0.0, "y": 1.0, "kind": "road", "name": "Fire Gate Road", "area": "exact", "grants": {"hoa": 1}},
			{"id": 4, "x": 0.0, "y": 2.0, "kind": "notable", "name": "Exact Decoy Notable", "area": "exact"},
			{"id": 5, "x": 2.0, "y": 0.0, "kind": "notable", "name": "Gated Chaos Cap16", "area": "chaos", "gate": "chaos", "cap": 16},
			{"id": 6, "x": 2.0, "y": 1.0, "kind": "notable", "name": "Gated Chaos Cap17", "area": "chaos", "gate": "chaos", "cap": 17},
		],
		"edges": [[1, 2], [1, 3], [3, 4], [1, 5], [1, 6]],
	})

	var c := Character.new()
	c.realm_index = 3
	c.linh_can.elements = {"hoa": 30.0, "kim": 50.0, "moc": 50.0, "thuy": 50.0, "tho": 50.0}
	c.tree_nodes = [1]
	c.tree_points = 5

	var res := _assert_parity(gd_j0, mini, c, [DaoDoTree.CHAOS], 4001, "chaos_gate_flip_mini")
	assert_true(mini.gate_open(res.nat.linh_can, gd_j0), "Chaos gate flipped open")
	assert_true(res.nat.tree_nodes.has(2), "Parked Chaos notable unparked and opened")
	assert_eq((1 if res.nat.has_capability(16) else 0) + (1 if res.nat.has_capability(17) else 0), 1,
			"Unparked Cap #16/#17 exclusivity preserved")

	# Also test Chaos gate flip on the real v5 map with hoa == 30.0 (starts closed, road lifts > 30 mid-run).
	var tree := TestFixtures.tree()
	var c_v5 := Character.new()
	c_v5.realm_index = 4
	c_v5.linh_can.elements = {"hoa": 30.0, "kim": 55.0, "moc": 55.0, "thuy": 55.0, "tho": 55.0}
	c_v5.tree_nodes = [int(tree.starts["hoa"])]
	c_v5.tree_points = 300
	var res_v5 := _assert_parity(game_data(), tree, c_v5, [DaoDoTree.CHAOS, "hoa"], 4002, "chaos_gate_flip_v5")
	assert_true(tree.gate_open(res_v5.nat.linh_can, game_data()), "v5 Chaos gate flipped open mid-allocation")


func test_parity_jitter_zero_fifo_ties_jitter_50_max_pops_and_preopened() -> void:
	var tree := TestFixtures.tree()

	# 1. tree_score_jitter = 0.0 (heavy FIFO ties) across 566 points.
	var gd_j0 := _gd_with_nb({"tree_score_jitter": 0.0})
	var c0 := Character.new()
	c0.realm_index = 4
	c0.linh_can.elements = {"kim": 70.0, "hoa": 70.0}
	c0.tree_nodes = [int(tree.starts["kim"])]
	c0.tree_points = 566
	_assert_parity(gd_j0, tree, c0, ["kim"], 5001, "jitter_0_fifo_566")

	# 2. tree_score_jitter = 50.0 across 300 points.
	var gd_j50 := _gd_with_nb({"tree_score_jitter": 50.0})
	var c50 := _clone_character(c0)
	c50.tree_points = 300
	_assert_parity(gd_j50, tree, c50, ["kim"], 5002, "jitter_50_300")

	# 3. tree_alloc_max_pops = 5 (deterministic budget_exceeded) and 0 (unlimited).
	var gd_p5 := _gd_with_nb({"tree_alloc_max_pops": 5, "tree_alloc_budget_ms": 0.0})
	var cp5 := Character.new()
	cp5.realm_index = 2
	cp5.linh_can.elements = {"hoa": 70.0}
	cp5.tree_nodes = [int(tree.starts["hoa"])]
	cp5.tree_points = 20
	var rp5 := _assert_parity(gd_p5, tree, cp5, ["hoa"], 5003, "max_pops_5", NAN)
	assert_true(bool(rp5.stats.budget_exceeded), "max_pops=5 sets budget_exceeded")
	assert_eq(int(rp5.stats.pops), 5, "max_pops=5 stops at 5 pops")

	var gd_p0 := _gd_with_nb({"tree_alloc_max_pops": 0, "tree_alloc_budget_ms": 0.0})
	var cp0 := _clone_character(cp5)
	cp0.tree_points = 120
	var rp0 := _assert_parity(gd_p0, tree, cp0, ["hoa"], 5004, "max_pops_0_unlimited", NAN)
	assert_false(bool(rp0.stats.budget_exceeded), "max_pops=0 does not cap")

	# 4. Pre-opened multi-node tree_nodes + pre-existing road purity + 0 tree_points (RNG advance on see()).
	var c_multi := Character.new()
	c_multi.realm_index = 3
	c_multi.linh_can.elements = {"moc": 60.0, "thuy": 50.0}
	c_multi.linh_can.variants = {"phong": 55.0}
	c_multi.linh_can.road = {"moc": 2.5, "hoa": 1.0}
	var s_moc: int = int(tree.starts["moc"])
	var nbs: Array = tree.neighbors(s_moc)
	c_multi.tree_nodes = [s_moc, int(nbs[0]), int(tree.starts["thuy"])]
	c_multi.tree_points = 80
	_assert_parity(game_data(), tree, c_multi, ["moc", "thuy"], 5005, "preopened_multi_and_road")

	var c_zero := _clone_character(c_multi)
	c_zero.tree_points = 0
	_assert_parity(game_data(), tree, c_zero, ["moc"], 5006, "zero_tree_points_rng_parity")


func test_parity_cap_16_17_data_and_fallback_npc_false_and_noncontiguous_ids() -> void:
	var gd := game_data()
	var mini := DaoDoTree.new()
	# Non-contiguous, high (>65535), and negative IDs to exercise hash-map raw_to_dense fallback!
	mini._read({
		"baseline": "v5",
		"starts": {"moc": -5},
		"nodes": [
			{"id": -5, "x": 0.0, "y": 0.0, "kind": "start", "name": "Wood Start", "area": "exact"},
			{"id": 90001, "x": 1.0, "y": 0.0, "kind": "keystone", "name": "Seal of Full Payment",
				"area": "exact", "effect": "Seal of Full Payment (Túc Phó Ấn)"},
			{"id": 100016, "x": 0.0, "y": 1.0, "kind": "notable", "name": "Ten Thousand Beasts", "area": "el:moc", "cap": 16},
			{"id": 100017, "x": 0.0, "y": -1.0, "kind": "notable", "name": "Beast Soul Union", "area": "el:moc", "cap": 17},
			{"id": 200000, "x": -1.0, "y": 0.0, "kind": "custom_kind", "name": "Custom Mark", "area": "border:moc:thuy"},
			{"id": 200001, "x": -2.0, "y": 0.0, "kind": "road", "name": "Wood Road", "area": "exact", "grants": {"moc": 1.0, "thuy": 0.5}},
		],
		"edges": [[-5, 90001], [-5, 100016], [-5, 100017], [-5, 200000], [200000, 200001]],
	})

	var c := Character.new()
	c.realm_index = 2
	c.linh_can.elements = {"moc": 75.0}
	c.tree_nodes = [-5]
	c.tree_points = 10
	var r1 := _assert_parity(gd, mini, c, ["moc"], 6001, "cap16_17_data_high_ids")
	assert_false(r1.nat.tree_nodes.has(90001), "npc: false effect skipped")
	assert_eq((1 if r1.nat.has_capability(16) else 0) + (1 if r1.nat.has_capability(17) else 0), 1,
			"Cap #16/#17 mutual exclusion (data-driven)")

	# Stripped JSON fallback (no incompatible / mutually_exclusive_with fields).
	var caps_file: Dictionary = gd.file("dao_do_capabilities").duplicate(true)
	for entry in caps_file.capabilities:
		(entry as Dictionary).erase("incompatible")
		(entry as Dictionary).erase("mutually_exclusive_with")
	var gd_stripped := _clone_gd({"dao_do_capabilities": caps_file})
	var r2 := _assert_parity(gd_stripped, mini, c, ["moc"], 6002, "cap16_17_fallback_stripped")
	assert_eq((1 if r2.nat.has_capability(16) else 0) + (1 if r2.nat.has_capability(17) else 0), 1,
			"Cap #16/#17 mutual exclusion (defensive fallback)")

	# Verify set_file() on an existing GameData invalidates cached NativeDaoDoConfig.
	var gd_mut := _clone_gd()
	var old_eff: Dictionary = gd_mut.file("combat_effects")
	var patched_eff: Dictionary = old_eff.duplicate(true)
	patched_eff["effects"]["Seal of Full Payment"]["npc"] = true
	var c_before := _clone_character(c)
	var r_before := _assert_parity(gd_mut, mini, c_before, ["moc"], 6003, "set_file_before")
	assert_false(r_before.nat.tree_nodes.has(90001), "before set_file: npc:false blocked")

	gd_mut.registry.set_file("combat_effects", patched_eff)
	var c_after := _clone_character(c)
	var r_after := _assert_parity(gd_mut, mini, c_after, ["moc"], 6003, "set_file_after")
	assert_true(r_after.nat.tree_nodes.has(90001), "after set_file: config cache invalidated and node allowed")
