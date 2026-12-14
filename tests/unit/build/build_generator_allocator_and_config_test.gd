extends DaoTestSuite
## Phase B1 tests for BuildGenerator Đạo Đồ allocator fixes, npc: false & Cap #16/#17 guards,
## safety caps/budgets, externalized world_generation.json:npc_builds knobs, and c.traits retirement
## (design/gdd/npc-builds.md AC-NB-08, AC-NB-09, AC-NB-13, AC-NB-14).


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


# --- AC-2 / AC-NB-08: Chaos focus, purity_mult, scales invalidation, lazy unparking ----------------------------------

func test_chaos_focus_matches_area_chaos_and_applies_node_scale_ac_nb_08() -> void:
	var gd := _gd_with_nb({"tree_score_jitter": 0.0})
	var mini := DaoDoTree.new()
	mini._read({
		"baseline": "v5",
		"starts": {"hon_don": 1},
		"nodes": [
			{"id": 1, "x": 0.0, "y": 0.0, "kind": "start", "name": "Chaos Start", "area": "exact"},
			{"id": 2, "x": 1.0, "y": 0.0, "kind": "notable", "name": "Chaos Crown", "area": "chaos", "gate": "chaos"},
			{"id": 3, "x": -1.0, "y": 0.0, "kind": "notable", "name": "Plain Notable", "area": "exact"},
		],
		"edges": [[1, 2], [1, 3]],
	})
	var c := Character.new()
	c.realm_index = 2
	c.linh_can.variants = {"hon_don": 80.0}
	c.tree_nodes = [1]
	c.tree_points = 1

	var gen := BuildGenerator.new(gd, mini, WorldDB.new())
	var s_chaos: float = gen.score_tree_node(c, 2, [DaoDoTree.CHAOS])
	var s_plain: float = gen.score_tree_node(c, 3, [DaoDoTree.CHAOS])
	# notable(4.0) * tree_focus_weight(2.0) * node_scale(0.5 + 80/100 = 1.30) = 10.4
	assert_near(s_chaos, 10.4, 1e-6, "Chaos notable gets both focus_weight=2.0 and node_scale=1.30")
	assert_near(s_plain, 4.0, 1e-6, "non-focus exact notable scores 4.0")

	gen.allocate(c, rng(101), [DaoDoTree.CHAOS], {}, 0.0)
	assert_true(c.tree_nodes.has(2), "Chaos focus opens Chaos notable #2 over non-focus notable #3")
	assert_false(c.tree_nodes.has(3), "non-focus notable #3 not picked")


func test_purity_mult_scores_metal_vs_fire_notables_ac_nb_08() -> void:
	var gd := _gd_with_nb({"tree_score_jitter": 0.0})
	var mini := DaoDoTree.new()
	mini._read({
		"baseline": "v5",
		"starts": {"kim": 1},
		"nodes": [
			{"id": 1, "x": 0.0, "y": 0.0, "kind": "start", "name": "Kim Start", "area": "exact"},
			{"id": 2, "x": 1.0, "y": 0.0, "kind": "notable", "name": "Metal Notable", "area": "el:kim"},
			{"id": 3, "x": -1.0, "y": 0.0, "kind": "notable", "name": "Fire Notable", "area": "el:hoa"},
		],
		"edges": [[1, 2], [1, 3]],
	})
	var c := Character.new()
	c.realm_index = 2
	c.linh_can.elements = {"kim": 70.0}
	c.tree_nodes = [1]
	c.tree_points = 1

	var gen := BuildGenerator.new(gd, mini, WorldDB.new())
	# Metal: 4.0 * 2.0 * (0.5 + 0.70) = 9.6; Fire (unowned, 0 purity): 4.0 * 1.0 * 0.25 = 1.0
	assert_near(gen.score_tree_node(c, 2, ["kim"]), 9.6, 1e-6, "Metal notable pre-jitter score == 9.6")
	assert_near(gen.score_tree_node(c, 3, ["kim"]), 1.0, 1e-6, "Fire notable pre-jitter score == 1.0")

	gen.allocate(c, rng(202), ["kim"], {}, 0.0)
	assert_true(c.tree_nodes.has(2), "allocator picks Metal notable (9.6)")
	assert_false(c.tree_nodes.has(3), "allocator skips off-root Fire notable (1.0)")


func test_scales_invalidation_and_lazy_chaos_unparking_ac_nb_08() -> void:
	var gd := _gd_with_nb({"tree_score_jitter": 0.0})
	var mini := DaoDoTree.new()
	mini._read({
		"baseline": "v5",
		"starts": {"hoa": 1},
		"nodes": [
			{"id": 1, "x": 0.0, "y": 0.0, "kind": "start", "name": "Fire Start", "area": "exact"},
			{"id": 2, "x": 1.0, "y": 0.0, "kind": "notable", "name": "Gated Chaos Notable", "area": "chaos", "gate": "chaos"},
			{"id": 3, "x": 0.0, "y": 1.0, "kind": "road", "name": "Fire Gate Road", "area": "exact", "grants": {"hoa": 1}},
			{"id": 4, "x": 0.0, "y": 2.0, "kind": "notable", "name": "Exact Decoy Notable", "area": "exact"},
		],
		"edges": [[1, 2], [1, 3], [3, 4]],
	})
	# Five elements with hoa == 30 (at gate threshold; gate_open requires strictly > 30)
	var c := Character.new()
	c.realm_index = 2
	c.linh_can.elements = {"hoa": 30.0, "kim": 50.0, "moc": 50.0, "thuy": 50.0, "tho": 50.0}
	assert_false(mini.gate_open(c.linh_can, gd), "Chaos gate starts closed at hoa == 30")
	c.tree_nodes = [1]
	c.tree_points = 2

	# With focus = ["hon_don"]:
	# Step 1: node 2 is parked (ID only, never pre-scored at 0.25); node 3 (road) opens, lifting hoa > 30 -> gate flips true!
	# Step 2: scales clears and node 2 unparks lazily at gate-open node_scale >= 0.80 -> score >= 4*2*0.80 = 6.4 > decoy node 4 (4.0).
	# (If node 2 had kept stale gated 0.25 scale, it would have scored 4*2*0.25 = 2.0 and LOST to decoy node 4!)
	var gen := BuildGenerator.new(gd, mini, WorldDB.new())
	gen.allocate(c, rng(303), [DaoDoTree.CHAOS], {}, 0.0)
	assert_true(mini.gate_open(c.linh_can, gd), "road grant flipped Chaos gate open")
	assert_true(mini.node_scale(2, c.linh_can, gd) >= 0.80, "live gate-open node_scale >= 0.80")
	assert_true(c.tree_nodes.has(3), "Fire road opened first")
	assert_true(c.tree_nodes.has(2), "lazily unparked Chaos notable beats exact decoy (4.0)")
	assert_false(c.tree_nodes.has(4), "exact decoy notable not opened before unparked Chaos notable")


# --- AC-3 / AC-NB-09 & AC-NB-14: npc: false guard, Cap #16/#17 exclusivity, safety caps & perf -----------------------

func test_live_data_npc_false_and_cap_16_17_incompatibility_ac_nb_09() -> void:
	var gd := game_data()
	var ce_effs: Dictionary = gd.file("combat_effects").get("effects", {})
	assert_true(ce_effs.has("Seal of Full Payment"), "Seal of Full Payment exists in combat_effects.json")
	assert_false(bool(ce_effs["Seal of Full Payment"].get("npc", true)), "Seal of Full Payment stamped npc: false")
	assert_true(BuildGenerator.is_effect_npc_forbidden(gd, "Seal of Full Payment"), "plain name blocked")
	assert_true(BuildGenerator.is_effect_npc_forbidden(gd, "Seal of Full Payment (Túc Phó Ấn)"), "annotated name blocked")
	assert_false(BuildGenerator.is_effect_npc_forbidden(gd, "Frost Seal (Băng Phong)"), "normal effect allowed")

	var coin: Dictionary = gd.named_item("metal-heaven-minted-coin")
	assert_false(coin.is_empty(), "metal-heaven-minted-coin exists in items_named.json")
	assert_false(bool(coin.get("npc", true)), "host item metal-heaven-minted-coin stamped npc: false")
	assert_true(BuildGenerator.is_record_npc_forbidden(gd, coin), "host item blocked for NPCs")

	# Cap #16/#17 keep m1-sb-001 mutually_exclusive_with AND add incompatible; Cap #13 preserved
	var cap13: Dictionary = gd.capability(13)
	assert_near(float(cap13.params.get("talisman_keep_pct", 0.0)), 30.0, 1e-9, "Cap #13 talisman_keep_pct preserved")
	var cap16: Dictionary = gd.capability(16)
	var cap17: Dictionary = gd.capability(17)
	assert_eq(Array(cap16.get("incompatible", [])).map(func(x): return int(x)), [17], "Cap #16 incompatible: [17]")
	assert_eq(Array(cap17.get("incompatible", [])).map(func(x): return int(x)), [16], "Cap #17 incompatible: [16]")
	assert_eq(Array(cap16.get("mutually_exclusive_with", [])).map(func(x): return int(x)), [17], "Cap #16 mutually_exclusive_with preserved")
	assert_eq(Array(cap17.get("mutually_exclusive_with", [])).map(func(x): return int(x)), [16], "Cap #17 mutually_exclusive_with preserved")


func test_allocator_skips_npc_false_and_enforces_cap_16_17_exclusivity_ac_nb_09() -> void:
	var gd := game_data()
	var mini := DaoDoTree.new()
	mini._read({
		"baseline": "v5",
		"starts": {"moc": 1},
		"nodes": [
			{"id": 1, "x": 0.0, "y": 0.0, "kind": "start", "name": "Wood Start", "area": "exact"},
			{"id": 9001, "x": 1.0, "y": 0.0, "kind": "keystone", "name": "Seal of Full Payment",
				"area": "exact", "effect": "Seal of Full Payment (Túc Phó Ấn)"},
			{"id": 6580, "x": 0.0, "y": 1.0, "kind": "notable", "name": "Ten Thousand Beasts", "area": "el:moc", "cap": 16},
			{"id": 6542, "x": 0.0, "y": -1.0, "kind": "notable", "name": "Beast Soul Union", "area": "el:moc", "cap": 17},
			{"id": 10, "x": -1.0, "y": 0.0, "kind": "small", "name": "Legal Mark", "area": "el:moc"},
		],
		"edges": [[1, 9001], [1, 6580], [1, 6542], [1, 10]],
	})

	# 1. Live dao_do_capabilities.json (with incompatible + mutually_exclusive_with)
	var c := Character.new()
	c.realm_index = 2
	c.linh_can.elements = {"moc": 75.0}
	c.tree_nodes = [1]
	c.tree_points = 500
	var gen := BuildGenerator.new(gd, mini, WorldDB.new())
	gen.allocate(c, rng(404), ["moc"], {}, 0.0)
	assert_false(c.tree_nodes.has(9001), "npc: false Effect node permanently skipped (AC-EF-34)")
	assert_true(c.tree_nodes.has(10), "legal node opened")
	var held_rival: int = (1 if c.has_capability(16) else 0) + (1 if c.has_capability(17) else 0)
	assert_eq(held_rival, 1, "NPC opens at most one of Cap #16/#17 (AC-SB-13)")

	# 2. Defensive fallback when BOTH incompatible and mutually_exclusive_with are stripped from data
	var caps_file: Dictionary = gd.file("dao_do_capabilities").duplicate(true)
	for entry in caps_file.capabilities:
		(entry as Dictionary).erase("incompatible")
		(entry as Dictionary).erase("mutually_exclusive_with")
	var gd_stripped := _clone_gd({"dao_do_capabilities": caps_file})
	var c2 := Character.new()
	c2.realm_index = 2
	c2.linh_can.elements = {"moc": 75.0}
	c2.tree_nodes = [1]
	c2.tree_points = 500
	var gen2 := BuildGenerator.new(gd_stripped, mini, WorldDB.new())
	gen2.allocate(c2, rng(404), ["moc"], {}, 0.0)
	var held_rival_fb: int = (1 if c2.has_capability(16) else 0) + (1 if c2.has_capability(17) else 0)
	assert_eq(held_rival_fb, 1, "defensive 16 <-> 17 fallback enforces mutual exclusivity when JSON fields absent")

	# 3. CastBuilds.make also skips npc: false targets and npc: false named items
	var db := WorldDB.new()
	var pid: String = db.add("people", {"name": "Thử Cấm"})
	var cast_p := {"key": "probe_npc_false", "name": "Thử Cấm", "sex": "M", "born": 900, "realm": "ket_dan"}
	var cast_b := {
		"root": {"elements": {"moc": 75.0}},
		"thien_phu": {},
		"archetype": "tan_tu",
		"stage": 0,
		"main": {},
		"aux": [],
		"gear": [{"named": "metal-heaven-minted-coin"}],
		"tree": {"start": "moc", "targets": [9001, 6580, 6542]},
		"skills": {},
	}
	var c3: Character = CastBuilds.make(gd, mini, db, ItemFactory.new(gd), BuildGenerator.new(gd, mini, db), cast_p, cast_b, pid, "", "", "", 1200, "101")
	assert_false(c3.tree_nodes.has(9001), "CastBuilds target opening skips npc: false node")
	assert_eq((1 if c3.has_capability(16) else 0) + (1 if c3.has_capability(17) else 0), 1, "CastBuilds enforces Cap #16/#17 exclusivity")
	assert_true(c3.equipped.is_empty(), "CastBuilds skips npc: false named item metal-heaven-minted-coin")


func test_allocator_safety_caps_and_performance_budgets_ac_nb_09_14() -> void:
	var tree := TestFixtures.tree()
	# 1. Deterministic tree_alloc_max_pops = 5 with 20 points and wall-clock disabled (0.0)
	var gd_cap := _gd_with_nb({"tree_alloc_max_pops": 5, "tree_alloc_budget_ms": 0.0})
	var c := Character.new()
	c.realm_index = 2
	c.linh_can.elements = {"hoa": 70.0}
	c.tree_nodes = [tree.npc_start(c.linh_can, gd_cap)]
	c.tree_points = 20
	var before_timeouts: int = BuildGenerator.alloc_timeout_count
	var stats := {}
	BuildGenerator.new(gd_cap, tree, WorldDB.new()).allocate(c, rng(505), ["hoa"], stats)
	assert_eq(c.tree_nodes.size(), 6, "start + 5 opened nodes before max_pops cap")
	assert_eq(c.tree_points, 15, "15 tree_points left unspent")
	assert_eq(int(stats.pops), 5, "stats.pops == 5")
	assert_true(bool(stats.budget_exceeded), "stats.budget_exceeded == true on cap")
	assert_eq(BuildGenerator.alloc_timeout_count, before_timeouts + 1, "alloc_timeout_count incremented by 1")
	# Restore global counter so perf assertions start clean
	BuildGenerator.alloc_timeout_count = before_timeouts

	# 2. Wall-clock disabled (0.0) still completes full 566-pt allocation cleanly under max_pops = 2000
	var gd := game_data()
	var gen := BuildGenerator.new(gd, tree, WorldDB.new())
	var warm := Character.new()
	warm.realm_index = 4
	warm.linh_can.elements = {"kim": 80.0, "hoa": 40.0}
	warm.tree_nodes = [tree.npc_start(warm.linh_can, gd)]
	warm.tree_points = 120
	gen.allocate(warm, rng(600), ["kim"], {}, 0.0)   # warm up caches

	# Benchmark 120-pt (<= 5 ms target, check average across 3 seeds) and 566-pt (<= 50 ms target)
	var t120_total_ms: float = 0.0
	for s_i in [601, 602, 603]:
		var c120 := Character.new()
		c120.realm_index = 2
		c120.linh_can.elements = {"kim": 75.0, "tho": 45.0}
		c120.tree_nodes = [tree.npc_start(c120.linh_can, gd)]
		c120.tree_points = 120
		var st120 := {}
		var t0: int = Time.get_ticks_usec()
		gen.allocate(c120, rng(s_i), ["kim"], st120)
		t120_total_ms += float(Time.get_ticks_usec() - t0) / 1000.0
		assert_false(bool(st120.budget_exceeded), "120-pt alloc must not time out")
		assert_eq(c120.tree_points, 0, "all 120 points spent")
	var avg_120_ms: float = t120_total_ms / 3.0
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_true(avg_120_ms <= 5.0, "120-pt allocation %.2f ms <= 5.0 ms (TR-meridian-001)" % avg_120_ms)

	var c566 := Character.new()
	c566.realm_index = 4
	c566.linh_can.elements = {"hoa": 80.0, "moc": 60.0}
	c566.tree_nodes = [tree.npc_start(c566.linh_can, gd)]
	c566.tree_points = 566
	var st566 := {}
	var t0_566: int = Time.get_ticks_usec()
	gen.allocate(c566, rng(701), ["hoa", "moc"], st566)
	var elapsed_566_ms: float = float(Time.get_ticks_usec() - t0_566) / 1000.0
	assert_false(bool(st566.budget_exceeded), "566-pt alloc must not time out")
	assert_eq(c566.tree_points, 0, "all 566 points spent")
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_true(elapsed_566_ms <= 50.0, "566-pt allocation %.2f ms <= 50.0 ms (TR-meridian-001)" % elapsed_566_ms)
	assert_eq(BuildGenerator.alloc_timeout_count, before_timeouts, "alloc_timeout_count == 0 under normal data")


# --- AC-4 / AC-NB-13: Config externalization & legacy c.traits retirement --------------------------------------------

func test_externalized_npc_builds_knobs_present_and_alter_output_ac_nb_13() -> void:
	var nb: Dictionary = game_data().world_gen().npc_builds
	assert_eq(int(nb.tech_layers_per_realm), 3, "tech_layers_per_realm default")
	assert_eq(int(nb.cong_phap_tier_max), 3, "cong_phap_tier_max default")
	assert_eq(int(nb.artifact_grade_cap_base), 1, "artifact_grade_cap_base default")
	assert_eq(int(nb.artifact_grade_cap_max), 4, "artifact_grade_cap_max default")
	assert_near(float(nb.tree_score_jitter), 0.5, 1e-9, "tree_score_jitter default")
	assert_eq(int(nb.skill_level_jitter_max), 1, "skill_level_jitter_max default")
	assert_eq(int(nb.skill_level_min), 1, "skill_level_min default")
	assert_eq(int(nb.skill_level_max), 9, "skill_level_max default")
	assert_eq(int(nb.aux_retry_attempts), 3, "aux_retry_attempts default")
	assert_eq(Array(nb.rich_family_upbringings), ["clan_heir", "mortal_noble"], "rich_family_upbringings default")
	assert_near(float(nb.tree_alloc_budget_ms), 50.0, 1e-9, "tree_alloc_budget_ms default")
	assert_eq(int(nb.tree_alloc_max_pops), 2000, "tree_alloc_max_pops default")

	var tree := TestFixtures.tree()
	# 1. tech_layers_per_realm: 1 vs 3 at Core Formation (r = 2)
	var gd_l1 := _gd_with_nb({"tech_layers_per_realm": 1})
	var db_l1 := WorldDB.new()
	var pid_l1: String = BuildGenerator.new(gd_l1, tree, db_l1).create_person(rng(801), {"realm_index": 2, "archetype": "kiem_tu"})
	var c_l1 := Character.from_dict(db_l1.get_record("people", pid_l1))
	assert_true(int(c_l1.techniques[c_l1.main_tech].layer) <= 3, "tech_layers_per_realm=1 caps CF layer at <= 3")

	var gd_l3 := _gd_with_nb({"tech_layers_per_realm": 3})
	var db_l3 := WorldDB.new()
	var pid_l3: String = BuildGenerator.new(gd_l3, tree, db_l3).create_person(rng(801), {"realm_index": 2, "archetype": "kiem_tu"})
	var c_l3 := Character.from_dict(db_l3.get_record("people", pid_l3))
	assert_true(int(c_l3.techniques[c_l3.main_tech].layer) > int(c_l1.techniques[c_l1.main_tech].layer),
		"tech_layers_per_realm=3 yields higher layer than 1")

	# 2. cong_phap_tier_max = 0 clamps Deity Transformation (r = 4) main technique to tier 0 (Hoàng)
	var gd_t0 := _gd_with_nb({"cong_phap_tier_max": 0})
	var db_t0 := WorldDB.new()
	var pid_t0: String = BuildGenerator.new(gd_t0, tree, db_t0).create_person(rng(802), {"realm_index": 4, "archetype": "kiem_tu"})
	var c_t0 := Character.from_dict(db_t0.get_record("people", pid_t0))
	assert_eq(int(c_t0.techniques[c_t0.main_tech].def.tier), 0,
		"cong_phap_tier_max=0 clamps DT main technique to tier 0")

	# 3. artifact_grade_cap_base & artifact_grade_cap_max
	var gd_g0 := _gd_with_nb({"artifact_grade_cap_base": 0, "artifact_grade_cap_max": 0})
	var db_g0 := WorldDB.new()
	var gen_g0 := BuildGenerator.new(gd_g0, tree, db_g0)
	for k in 5:
		var pid: String = gen_g0.create_person(rng(810 + k), {"realm_index": 3, "archetype": "kiem_tu"})
		for iid in db_g0.get_record("people", pid).equipped:
			assert_eq(int(db_g0.get_record("items", iid).grade), 0, "artifact_grade_cap_max=0 forces grade 0")

	var gd_g4 := _gd_with_nb({"artifact_grade_cap_base": 4, "artifact_grade_cap_max": 4})
	var db_g4 := WorldDB.new()
	var gen_g4 := BuildGenerator.new(gd_g4, tree, db_g4)
	var saw_high_grade := false
	for k in 10:
		var pid: String = gen_g4.create_person(rng(820 + k), {"realm_index": 0, "archetype": "kiem_tu"})
		for iid in db_g4.get_record("people", pid).equipped:
			if int(db_g4.get_record("items", iid).grade) > 1:
				saw_high_grade = true
	assert_true(saw_high_grade, "artifact_grade_cap_base=4 allows grade > 1 even at QR")

	# 4. tree_score_jitter = 0.0 vs 50.0 changes chosen tree_nodes
	var gd_j0 := _gd_with_nb({"tree_score_jitter": 0.0})
	var gd_j50 := _gd_with_nb({"tree_score_jitter": 50.0})
	var cj0 := Character.new()
	cj0.realm_index = 2
	cj0.linh_can.elements = {"hoa": 70.0}
	cj0.tree_nodes = [tree.npc_start(cj0.linh_can, gd_j0)]
	cj0.tree_points = 40
	var cj50 := Character.from_dict(cj0.to_dict())
	BuildGenerator.new(gd_j0, tree, WorldDB.new()).allocate(cj0, rng(830), ["hoa"], {}, 0.0)
	BuildGenerator.new(gd_j50, tree, WorldDB.new()).allocate(cj50, rng(830), ["hoa"], {}, 0.0)
	assert_true(cj0.tree_nodes != cj50.tree_nodes, "tree_score_jitter override visibly alters allocated tree_nodes")

	# 5. skill_level_jitter_max, skill_level_min, skill_level_max
	var gd_smin := _gd_with_nb({"skill_level_jitter_max": 0, "skill_level_min": 4, "skill_level_max": 4})
	var db_smin := WorldDB.new()
	var pid_smin: String = BuildGenerator.new(gd_smin, tree, db_smin).create_person(rng(840), {"realm_index": 0, "archetype": "dan_su", "linh_can": {"elements": {"hoa": 80.0}}})
	assert_eq(Character.from_dict(db_smin.get_record("people", pid_smin)).skill_level("dan_dao"), 4,
		"skill_level_min/max=4 clamps QR dan_su skill to 4")

	var gd_smax := _gd_with_nb({"skill_level_jitter_max": 0, "skill_level_min": 1, "skill_level_max": 2})
	var db_smax := WorldDB.new()
	var pid_smax: String = BuildGenerator.new(gd_smax, tree, db_smax).create_person(rng(841), {"realm_index": 2, "archetype": "dan_su", "linh_can": {"elements": {"hoa": 80.0}}})
	assert_eq(Character.from_dict(db_smax.get_record("people", pid_smax)).skill_level("dan_dao"), 2,
		"skill_level_max=2 clamps CF dan_su skill to 2")

	# 6. aux_retry_attempts = 0 runs cleanly without hardcoded override
	var gd_aux0 := _gd_with_nb({"aux_retry_attempts": 0})
	var db_aux0 := WorldDB.new()
	var pid_aux0: String = BuildGenerator.new(gd_aux0, tree, db_aux0).create_person(rng(842), {"realm_index": 1, "archetype": "kiem_tu"})
	var c_aux0 := Character.from_dict(db_aux0.get_record("people", pid_aux0))
	assert_eq(Array(c_aux0.aux_tech).filter(func(x): return str(x) != "").size(), 2, "aux_retry_attempts=0 still fills aux slots cleanly")


func test_legacy_traits_retired_and_readers_use_npc_traits_ac_nb_13() -> void:
	var gd := game_data()
	var tree := TestFixtures.tree()
	var db := WorldDB.new()
	var place_id: String = db.add("places", {"name": "Thử Thành", "type": "thanh", "danger": 1, "region_id": ""})
	var gen := BuildGenerator.new(gd, tree, db)
	var pid: String = gen.create_person(rng(901), {"realm_index": 1, "archetype": "kiem_tu", "location_id": place_id})
	var rec: Dictionary = db.get_record("people", pid)

	# Newly generated NPCs leave legacy c.traits == [] while populating c.npc_traits
	assert_eq(Array(rec.get("traits", [])), [], "legacy c.traits is empty on newly generated NPCs")
	assert_false(Dictionary(rec.get("npc_traits", {})).is_empty(), "c.npc_traits populated")
	var held_ids: Array = NpcTraits.held(rec)
	assert_false(held_ids.is_empty(), "NpcTraits.held() returns traits for new NPC")

	# EventContext reads npc_traits via NpcTraits.catalogue (not world_names.json:traits)
	var player := Character.new()
	player.id = db.add("people", {"name": "Người Chơi", "alive": true, "is_player": true, "location_id": place_id, "realm_index": 0, "stage": 0})
	player.name = "Người Chơi"
	player.is_player = true
	player.location_id = place_id
	player.thien_phu = {"ngo_tinh": 50, "can_cot": 50, "than_hon": 50, "khi_van": 50, "dao_tam": 50, "mi_luc": 50}
	var ctx: Dictionary = EventContext.build(player, gd, db, StatSheet.build(player, gd, db, tree), 1200, 0, "vi")
	assert_eq(ctx.npcs_here.size(), 1, "NPC present in EventContext.npcs_here")
	var expected_names: Array = EventContext.trait_names(held_ids, gd)
	assert_eq(ctx.npcs_here[0].traits, expected_names, "EventContext._person_summary resolves traits from npc_traits")
	assert_eq(EventContext.trait_names(["brave", "calm"], gd), ["dũng mãnh", "trầm tĩnh"], "EventContext.trait_names reads traits.json")

	# TerminalViews._trait_name reads traits.json via NpcTraits.catalogue
	var dummy_session := track_session(GameSession.new(gd, null, tree))
	assert_eq(TerminalViews._trait_name(dummy_session, "brave"), "dũng mãnh", "TerminalViews._trait_name resolves traits.json id")
	assert_eq(TerminalViews._trait_name(dummy_session, "unknown_legacy_id"), "unknown_legacy_id", "unknown id falls back safely")

	# Edge case: legacy save record with non-empty c.traits loads without crashing
	var legacy := Character.from_dict({"id": "p_legacy", "name": "Cố Nhân", "traits": ["old_trait_1", "old_trait_2"], "npc_traits": {}})
	assert_eq(legacy.traits, ["old_trait_1", "old_trait_2"], "legacy save c.traits loads structurally intact")
	assert_eq(NpcTraits.held(legacy.to_dict()), [], "NpcTraits.held safely returns [] on legacy record without npc_traits")
