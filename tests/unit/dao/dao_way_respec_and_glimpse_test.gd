extends DaoTestSuite
## Stage 1 Polish verification (`MP-04`, `MP-07`, `MP-15` starter cadence, `MP-16`, `MP-17`, `MP-31` Side-Tree):
## - MP-04: Zero dead prose-only purchasable Dao Way nodes across all 301 Ways (`ky_craft` 3/3 capstones live).
## - MP-07: KD->NA / NA->HT breakthrough edge bonuses lifted in `character_edges.json` (NPC rules untouched) & `tong_mon` Huyền-tier starter.
## - MP-16: `allow_reallocate == true` with `burn_respec` fee routing, BFS connectivity-safe leaf-respec on `DaoDoTree` & `SideTree`,
##          and 5-offer affinity-slotted Dao Way glimpses + 1x reroll.
## - MP-17 + MP-15: `part_authored` masterwork pool unlocked on Grade-3+ artifacts, 3 orphan Công Pháp wired in `sects_teaching.json`,
##                  0 Tier-0 starter Công Pháp with 0 Layer-1 arts or >= 5s minimum Layer-1 CD, and B8 Staff (`con`) combat arts.
## - MP-31: Dedicated 1-2 pt free Technique Mastery allowance on `SideTree` at technique layers 3 / 6.


func test_mp04_zero_dead_dao_way_nodes_and_ky_craft_capstones_live() -> void:
	var gd: GameData = game_data()
	var dead: Array = DaoWay.audit_dead_nodes(gd)
	assert_true(dead.is_empty(), "MP-04: 0 dead purchasable Dao Way nodes across 301 Ways (got %d: %s)" % [dead.size(), str(dead.slice(0, 5))])

	var errs: PackedStringArray = DaoWay.validate_catalog(gd)
	assert_true(errs.is_empty(), "MP-04: DaoWay.validate_catalog() passes with 0 errors (got %s)" % str(errs.slice(0, 5)))

	# Verify ky_craft's 3 capstones grant real StatSheet bonuses at runtime
	var c := TestFixtures.character({"kim": 65.0, "hoa": 55.0}, 55, 2, 0)
	var ky_nodes: Array = DaoWay.way_nodes(gd, "ky_craft")
	var cap_ids: Array = []
	for raw_n in ky_nodes:
		if raw_n is Dictionary and str((raw_n as Dictionary).get("kind", "")) == "capstone":
			cap_ids.append(int((raw_n as Dictionary).get("id", -1)))
	assert_eq(cap_ids.size(), 3, "ky_craft has 3 capstones")
	c.way_nodes_open["ky_craft"] = [0] + cap_ids
	var sh := StatSheet.new()
	DaoWay.add_mods_to_sheet(c, gd, sh)
	assert_true(sh.total("artifact_power_pct") >= 20.0, "ky_craft Everything Carried Is Self-Made grants artifact_power_pct")
	assert_true(sh.total("refine_grade_chance") >= 20.0, "ky_craft Heaven's Craftsmanship grants refine_grade_chance")
	assert_true(sh.total("talisman_power_pct") >= 20.0, "ky_craft Hands Stained with Ink grants talisman_power_pct")


func test_mp07_kd_na_player_edges_and_tong_mon_origin() -> void:
	var gd: GameData = game_data()
	var edges: Dictionary = gd.file("character_edges")
	var by_gate: Array = Array(edges.get("player", {}).get("breakthrough_bonus_by_gate", []))
	assert_eq(by_gate.size(), 4, "4 breakthrough edge gates configured")
	assert_true(float(by_gate[2]) >= 15.0, "KD->NA player edge bonus raised (>= 15pp, got %s)" % str(by_gate[2]))
	assert_true(float(by_gate[3]) >= 12.0, "NA->HT player edge bonus raised (>= 12pp, got %s)" % str(by_gate[3]))

	# Standing guardrail: NPC nguyen_anh.pill_chance stays untouched at 0.02
	var na_realm: Dictionary = gd.realm(3)
	assert_true(is_equal_approx(float(na_realm.entry_requirement.pill_chance), 0.02),
		"NPC baseline nguyen_anh.pill_chance remains 0.02 (difficulty-targets.md)")

	# tong_mon gets huyen (Tier 1) starter công pháp; tan_tu weak start stays hoang (Tier 0)
	var tm: Dictionary = gd.origin("tong_mon")
	var tt: Dictionary = gd.origin("tan_tu")
	assert_eq(str(tm.get("cong_phap_tier", "")), "huyen", "tong_mon origin grants Huyền-tier starter công pháp")
	assert_eq(str(tt.get("cong_phap_tier", "")), "hoang", "tan_tu origin keeps Hoàng-tier weak start")


func test_mp16_mastery_reallocate_and_burn_respec_fee() -> void:
	var gd: GameData = game_data()
	var tree: DaoDoTree = TestFixtures.tree()
	assert_true(DaoDoMastery.allow_reallocate(gd), "MP-16: dao_do_masteries.json has allow_reallocate == true")

	var db := WorldDB.new()
	var c := TestFixtures.character({"kim": 70.0}, 60, 1, 0)
	c.linh_thach = 1500
	c.id = db.add("people", c.to_dict())

	# Find one non-keystone cluster with at least 2 options in its Mastery group
	var picked_cid: int = -1
	var opt_a: String = ""
	var opt_b: String = ""
	for raw_nid in tree.nodes:
		var nd: Dictionary = tree.nodes[raw_nid] as Dictionary
		if str(nd.get("kind", "")) != "notable" or not nd.has("cluster") or nd["cluster"] == null:
			continue
		var cid: int = int(nd["cluster"])
		var gid: String = DaoDoMastery.cluster_group(tree, cid)
		if gid == "":
			continue
		var opts: Array = DaoDoMastery.group_options(gd, gid)
		if opts.size() >= 2:
			picked_cid = cid
			opt_a = str((opts[0] as Dictionary).get("id", ""))
			opt_b = str((opts[1] as Dictionary).get("id", ""))
			if not c.tree_nodes.has(int(raw_nid)):
				c.tree_nodes.append(int(raw_nid))
			break
	assert_true(picked_cid >= 0 and opt_a != "" and opt_b != "", "Found valid Mastery cluster for reallocation test")

	# Initial allocation costs 0 LT
	var r1: Dictionary = DaoDoMastery.apply_masteries(c, gd, tree, {picked_cid: opt_a}, db)
	assert_true(bool(r1.get("ok", false)), "Initial mastery allocation succeeds: %s" % str(r1))
	assert_eq(int(r1.get("reallocate_fee_lt", -1)), 0, "Initial pick charges 0 respec fee")
	assert_eq(c.linh_thach, 1500, "Initial pick leaves linh_thach untouched")

	# Reallocating same cluster to opt_b succeeds and charges reallocate_cost_lt_by_realm[1] == 500 LT
	var expected_fee: int = DaoDoMastery.reallocate_cost_lt(c, gd)
	assert_true(expected_fee > 0, "Realm 1 mastery reallocate fee > 0")
	var r2: Dictionary = DaoDoMastery.apply_masteries(c, gd, tree, {picked_cid: opt_b}, db)
	assert_true(bool(r2.get("ok", false)), "Mastery reallocation succeeds: %s" % str(r2))
	assert_eq(int(r2.get("reallocate_fee_lt", 0)), expected_fee, "Reallocation reports exact fee")
	assert_eq(c.linh_thach, 1500 - expected_fee, "Reallocation deducts exact fee from linh_thach")
	assert_eq(str(c.dao_do_masteries.get(str(picked_cid), "")), opt_b, "Cluster mastery updated to opt_b")


func test_mp16_bfs_leaf_respec_connectivity_safety_dao_do_and_side_tree() -> void:
	var gd: GameData = game_data()
	var tree: DaoDoTree = TestFixtures.tree()
	var db := WorldDB.new()
	var c := TestFixtures.character({"kim": 70.0}, 60, 0, 0)
	c.linh_thach = 200
	c.tree_points = 5
	var start_id: int = tree.start_of_character(c)
	c.tree_nodes = [start_id]
	c.id = db.add("people", c.to_dict())

	# Build a 2-step chain: start_id -> n1 -> n2 (where n2 is not adjacent to start_id)
	var n1: int = -1
	var n2: int = -1
	for raw_nb1 in tree.neighbors(start_id):
		var cand1: int = int(raw_nb1)
		if cand1 == start_id:
			continue
		for raw_nb2 in tree.neighbors(cand1):
			var cand2: int = int(raw_nb2)
			if cand2 != start_id and not tree.neighbors(start_id).has(cand2):
				n1 = cand1
				n2 = cand2
				break
		if n2 >= 0:
			break
	assert_true(n1 >= 0 and n2 >= 0, "Found non-triangular 2-step chain start -> n1 -> n2")
	c.tree_nodes.append(n1)
	c.tree_nodes.append(n2)
	c.tree_points -= 2

	# Root cannot be unallocated
	var root_chk: Dictionary = tree.can_unallocate_node(c, start_id, gd)
	assert_false(bool(root_chk.get("ok", true)), "Root Dao Source cannot be unallocated")
	assert_eq(str(root_chk.get("reason_code", "")), "root_node")

	# Bridge node n1 CANNOT be unallocated while n2 depends on it (BFS connectivity guard!)
	var bridge_chk: Dictionary = tree.can_unallocate_node(c, n1, gd)
	assert_false(bool(bridge_chk.get("ok", true)), "Bridge node n1 refused by BFS connectivity check")
	assert_eq(str(bridge_chk.get("reason_code", "")), "would_disconnect")

	# Leaf node n2 CAN be unallocated safely, refunding +1 point & deducting realm-0 fee (20 LT)
	var leaf_res: Dictionary = tree.unallocate_node(c, n2, gd, db)
	assert_true(bool(leaf_res.get("ok", false)), "Leaf node n2 unallocated cleanly: %s" % str(leaf_res))
	assert_false(c.tree_nodes.has(n2), "n2 removed from c.tree_nodes")
	assert_eq(c.tree_points, 4, "tree_points refunded 3 -> 4")
	assert_eq(c.linh_thach, 200 - DaoDoTree.respec_cost_lt(c, gd), "Linh thạch fee deducted")

	# Now n1 IS a leaf and can be unallocated too
	var n1_res: Dictionary = tree.unallocate_node(c, n1, gd, db)
	assert_true(bool(n1_res.get("ok", false)), "n1 becomes unallocatable after leaf n2 is removed")
	assert_eq(c.tree_points, 5, "tree_points refunded 4 -> 5")

	# SideTree BFS leaf-respec connectivity check
	c.techniques["dia_kim"] = {
		"def": {"tech_id": "dia_kim", "name": "Canh Kim Quyết", "tier": 2, "tech_kind": "main", "names": ["kim"], "layers": 12, "bonuses": [], "abilities": [], "origin": "authored"},
		"layer": 1, "mastery": 0.0, "seal_seasons": 0,
	}
	c.main_tech = "dia_kim"
	var st_tid: String = SideTree.TREE_PREFIX_TECH + "dia_kim"
	assert_true(bool(SideTree.apply_allocations(c, gd, db, st_tid, ["root", "edge_1"]).get("ok", false)), "Allocate root -> edge_1 on SideTree")
	var st_root_chk: Dictionary = SideTree.can_unallocate_step(c, gd, db, st_tid, "root")
	assert_false(bool(st_root_chk.get("ok", true)), "SideTree root refused while child edge_1 is allocated")
	assert_eq(str(st_root_chk.get("reason_code", "")), "would_disconnect")
	var st_leaf_res: Dictionary = SideTree.unallocate_node(c, gd, db, st_tid, "edge_1")
	assert_true(bool(st_leaf_res.get("ok", false)), "SideTree leaf edge_1 unallocates cleanly")


func test_mp16_five_offer_affinity_slotted_glimpses_and_reroll() -> void:
	var gd: GameData = game_data()
	assert_eq(DaoWay.offer_size(gd), 5, "MP-16: dao_offer_size upgraded 3 -> 5")

	var c := TestFixtures.character({"hoa": 75.0}, 60, 1, 0)
	c.id = "player_aff_test"
	c.sect_id = "phuong_minh"
	c.techniques["dia_hoa"] = {
		"def": {
			"tech_id": "dia_hoa", "name": "Hỏa Quyết", "tier": 2, "tech_kind": "main",
			"names": ["hoa"], "layers": 12, "bonuses": [],
			"abilities": [{"ability_id": "feed-the-fire", "unlock_layer": 1}],
			"origin": "authored",
		},
		"layer": 3, "mastery": 0.0, "seal_seasons": 0,
	}
	c.main_tech = "dia_hoa"

	var offer1: Array = DaoWay.roll_glimpse_offer(c, gd, "seed_mp16")
	var offer2: Array = DaoWay.roll_glimpse_offer(c, gd, "seed_mp16")
	assert_eq(offer1.size(), 5, "Standard glimpse offers 5 Ways")
	assert_eq(offer1, offer2, "Affinity-slotted glimpse is strictly deterministic")

	# All 5 offers distinct, and first 2 slots come from Fire build-affinity pool
	var uniq: Dictionary = {}
	for w in offer1:
		uniq[str(w)] = true
	assert_eq(uniq.size(), 5, "All 5 offered Ways are distinct")
	var aff_pool: Array = DaoWay.affinity_ways(c, gd, DaoWay.eligible_ways(c, gd))
	assert_true(aff_pool.has(str(offer1[0])) and aff_pool.has(str(offer1[1])),
		"First 2 glimpse slots come from build-affinity pool (%s)" % str(offer1))

	# 1x reroll produces 5 distinct fresh Ways disjoint from offer1
	var reroll: Array = DaoWay.reroll_glimpse_offer(c, gd, "seed_mp16", "1", offer1, 0, 1)
	assert_eq(reroll.size(), 5, "Reroll produces 5 Ways")
	for w in reroll:
		assert_false(offer1.has(w), "Reroll excludes previously offered Way %s" % str(w))


func test_mp17_mp15_starters_orphan_arts_cong_phap_and_b8_staff() -> void:
	var gd: GameData = game_data()
	var cl: Dictionary = gd.file("combat_library")
	var arts: Dictionary = Dictionary(cl.get("arts", {}))

	# B8 Staff (con) combat arts present and tagged "staff"
	for aid in ["staff-sweep-arc", "staff-ridge-parry", "staff-earth-pin", "staff-sky-breaker"]:
		assert_true(arts.has(aid), "B8 Staff art '%s' exists in combat_library.json" % aid)
		assert_true(Array((arts[aid] as Dictionary).get("tags", [])).has("staff"), "'%s' carries 'staff' tag" % aid)

	# Zero Tier-0 starter Công Pháp have 0 Layer-1 arts or min Layer-1 CD >= 5.0s
	var cp: Dictionary = gd.cong_phap_file()
	for raw_t in Array(cp.get("templates", [])):
		var t: Dictionary = raw_t as Dictionary
		if int(t.get("tier", -1)) != 0:
			continue
		var l1_cds: Array = []
		for raw_ab in Array(t.get("abilities", [])):
			var ab: Dictionary = raw_ab as Dictionary
			if int(ab.get("unlock_layer", 99)) <= 1:
				var aid: String = str(ab.get("ability_id", ""))
				assert_true(arts.has(aid), "Tier-0 %s Layer-1 art %s exists" % [str(t.id), aid])
				l1_cds.append(float((arts[aid] as Dictionary).get("cooldown", 99.0)))
		assert_false(l1_cds.is_empty(), "Tier-0 starter %s has >= 1 Layer-1 art" % str(t.id))
		l1_cds.sort()
		assert_true(float(l1_cds[0]) < 5.0, "Tier-0 starter %s fastest Layer-1 CD < 5.0s (got %.1fs)" % [str(t.id), float(l1_cds[0])])

	# 3 orphan Công Pháp obtainable via both ItemFactory.sect_cong_phap_manuals() and ItemFactory.cong_phap()
	var factory := ItemFactory.new(gd)
	var bt_manuals: Array = factory.sect_cong_phap_manuals("bang_tam", "noi_mon")
	var py_manuals: Array = factory.sect_cong_phap_manuals("phat_y", "ngoai_mon")
	var tx_manuals: Array = factory.sect_cong_phap_manuals("thien_xu", "noi_mon")
	assert_true(bt_manuals.any(func(m): return str((m as Dictionary).get("tech_id", "")) == "north-wind-cold-light-sword"),
		"bang_tam noi_mon obtains north-wind-cold-light-sword via sect_cong_phap_manuals")
	assert_true(py_manuals.any(func(m): return str((m as Dictionary).get("tech_id", "")) == "khoi_minh_quang_quyet"),
		"phat_y ngoai_mon obtains khoi_minh_quang_quyet via sect_cong_phap_manuals")
	assert_true(tx_manuals.any(func(m): return str((m as Dictionary).get("tech_id", "")) == "formless-ruin-canon"),
		"thien_xu noi_mon obtains formless-ruin-canon via sect_cong_phap_manuals")
	var rng_cp := RandomNumberGenerator.new()
	rng_cp.seed = 1337
	var m_quang: Dictionary = factory.cong_phap(rng_cp, 0, ["quang"])
	var m_chaos: Dictionary = factory.cong_phap(rng_cp, 1, ["hon_don"])
	assert_eq(str(m_quang.get("tech_id", "")), "khoi_minh_quang_quyet", "Tier-0 quang roll returns khoi_minh_quang_quyet")
	assert_eq(str(m_chaos.get("tech_id", "")), "formless-ruin-canon", "Tier-1 hon_don roll returns formless-ruin-canon")

	# P1 #2 guard: am_anh_bi_thuat stays at 0 active arts so tu_nhat_minh preserves apex Clarity
	for raw_t2 in Array(cp.get("templates", [])):
		var t2: Dictionary = raw_t2 as Dictionary
		if str(t2.get("id", "")) == "am_anh_bi_thuat":
			assert_true(Array(t2.get("abilities", [])).is_empty(), "am_anh_bi_thuat stays at 0 active arts")

	# ItemFactory unlocks part_authored pool for Grade-3+ masterwork crafts (including Staff)
	assert_true(factory.part_authored_pool().size() >= 450, "ItemFactory caches full part_authored art pool")
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var mw_staff: Dictionary = factory.artifact(rng, 2, 3, "tho", "con")
	assert_true(Array(mw_staff.get("arts", [])).size() == 1, "Grade-3 masterwork Staff rolls a part_authored art")
	var rolled_id: String = str(mw_staff["arts"][0])
	assert_true(Array((arts[rolled_id] as Dictionary).get("tags", [])).has("staff"), "Masterwork Staff art '%s' is staff-tagged" % rolled_id)


func test_mp31_side_tree_free_technique_mastery_allowance() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var c := TestFixtures.character({"kim": 65.0}, 55, 1, 0)
	c.tree_points = 0
	c.id = db.add("people", c.to_dict())
	var tid: String = SideTree.TREE_PREFIX_TECH + "dia_kim"
	c.techniques["dia_kim"] = {
		"def": {"tech_id": "dia_kim", "name": "Canh Kim Quyết", "tier": 2, "tech_kind": "main", "names": ["kim"], "layers": 12, "bonuses": [], "abilities": [], "origin": "authored"},
		"layer": 1, "mastery": 0.0, "seal_seasons": 0,
	}
	c.main_tech = "dia_kim"

	# Layer 1 -> 0 free points (backward compatible with base tests)
	assert_eq(SideTree.free_allowance_for_tree(c, gd, tid), 0, "Layer 1 grants 0 free mastery points")
	# Layer 3 -> 1 free point
	c.techniques["dia_kim"]["layer"] = 3
	assert_eq(SideTree.free_allowance_for_tree(c, gd, tid), 1, "Layer 3 grants 1 free mastery point")
	# Layer 6 -> 2 free points
	c.techniques["dia_kim"]["layer"] = 6
	assert_eq(SideTree.free_allowance_for_tree(c, gd, tid), 2, "Layer 6 grants 2 free mastery points")

	# Can allocate 2 ranks on SideTree with 0 shared tree_points!
	var res: Dictionary = SideTree.apply_allocations(c, gd, db, tid, ["root", "edge_1"])
	assert_true(bool(res.get("ok", false)), "2 free Technique Mastery points allocate with 0 shared tree_points: %s" % str(res))
	assert_eq(int(res.get("spent", -1)), 0, "0 shared tree_points deducted")
	assert_eq(int(res.get("free_spent", 0)), 2, "2 free mastery points consumed")
	assert_eq(c.tree_points, 0, "c.tree_points remains 0")
	assert_eq(SideTree.shared_points_spent_in(c, gd, tid), 0, "shared_points_spent_in == 0")

	# Unallocating free-funded node returns free allowance WITHOUT inflating c.tree_points
	var un_free: Dictionary = SideTree.unallocate_node(c, gd, db, tid, "edge_1")
	assert_true(bool(un_free.get("ok", false)), "Free-funded leaf unallocates cleanly")
	assert_false(bool(un_free.get("refunded_shared", true)), "Free-funded leaf does not refund shared tree_points")
	assert_eq(c.tree_points, 0, "c.tree_points stays 0 (no infinite point exploit)")
	assert_eq(SideTree.free_remaining_in(c, gd, tid), 1, "Free mastery allowance returned (1 remaining)")


func test_review_p1_side_tree_layer1_shared_points_preserved_and_respec_pill_fails_closed() -> void:
	var gd: GameData = game_data()
	var tree: DaoDoTree = TestFixtures.tree()
	var db := WorldDB.new()
	var c := TestFixtures.character({"kim": 65.0}, 55, 0, 0)
	c.linh_thach = 500
	c.tree_points = 10
	var start_id: int = tree.start_of_character(c)
	c.tree_nodes = [start_id]
	c.id = db.add("people", c.to_dict())
	var tid: String = SideTree.TREE_PREFIX_TECH + "dia_kim"
	c.techniques["dia_kim"] = {
		"def": {"tech_id": "dia_kim", "name": "Canh Kim Quyết", "tier": 2, "tech_kind": "main", "names": ["kim"], "layers": 12, "bonuses": [], "abilities": [], "origin": "authored"},
		"layer": 1, "mastery": 0.0, "seal_seasons": 0,
	}
	c.main_tech = "dia_kim"

	# P1 #4: Spend 2 shared pts at Layer 1 -> cultivate to Layer 6 -> shared pts NOT burned AND +2 free pts still granted!
	assert_true(bool(SideTree.apply_allocations(c, gd, db, tid, ["root", "edge_1"]).get("ok", false)))
	assert_eq(c.tree_points, 8, "2 shared points deducted at Layer 1")
	c.techniques["dia_kim"]["layer"] = 6
	assert_eq(SideTree.free_remaining_in(c, gd, tid), 2, "Reaching Layer 6 still grants 2 free points on top of Layer-1 investment")
	assert_eq(SideTree.shared_points_spent_in(c, gd, tid), 2, "Layer-1 shared investment remains 2 (never burned)")
	assert_eq(int(SideTree.shared_point_budget(c, tree, gd).points_total), 10, "shared_point_budget total stays 10")

	# P1 #5 + Opus GP-06 (Q5A): use_pill=true accepts ONLY unreserved tay_mach_dan; tay_tuy_dan (+6 purity) is rejected!
	var purity_pill_id: String = db.add("items", {
		"kind": "pill", "template": "tay_tuy_dan", "name": "Tẩy Tủy Đan", "quality": 1, "qty": 1, "owner_id": c.id
	})
	var res_pill_id: String = db.add("items", {
		"kind": "pill", "template": "tay_mach_dan", "name": "Tẩy Mạch Đan", "quality": 1, "qty": 1, "reserved": true, "owner_id": c.id
	})
	var fail_st: Dictionary = SideTree.unallocate_node(c, gd, db, tid, "edge_1", true)
	assert_false(bool(fail_st.get("ok", true)), "use_pill=true fails closed when only tay_tuy_dan or reserved tay_mach_dan exists")
	assert_eq(str(fail_st.get("reason_code", "")), "no_respec_pill")
	assert_eq(c.linh_thach, 500, "Failed pill respec never charges linh_thach")
	assert_true(db.has_record("items", purity_pill_id), "Precious tay_tuy_dan (+6 purity) is NEVER consumed for respec")
	assert_true(db.has_record("items", res_pill_id), "Reserved tay_mach_dan not consumed")

	# Unreserved tay_mach_dan succeeds, consumes 1 pill, charges 0 LT, and refunds Layer-1 shared point!
	var good_pill_id: String = db.add("items", {
		"kind": "pill", "template": "tay_mach_dan", "name": "Tẩy Mạch Đan", "quality": 1, "qty": 1, "owner_id": c.id
	})
	var ok_st: Dictionary = SideTree.unallocate_node(c, gd, db, tid, "edge_1", true)
	assert_true(bool(ok_st.get("ok", false)), "Unreserved tay_mach_dan unallocates SideTree leaf: %s" % str(ok_st))
	assert_true(bool(ok_st.get("paid_with_pill", false)), "Marked paid_with_pill == true")
	assert_eq(c.linh_thach, 500, "Pill respec charges 0 linh_thach")
	assert_eq(c.tree_points, 9, "Layer-1 shared point refunded (8 -> 9)")
	assert_false(db.has_record("items", good_pill_id), "Unreserved tay_mach_dan consumed")
	assert_true(db.has_record("items", purity_pill_id), "tay_tuy_dan remains untouched after tay_mach_dan respec")

	# Same fail-closed guard on DaoDoTree.unallocate_node(..., use_pill = true)
	var nb1: int = int(tree.neighbors(start_id)[0])
	c.tree_nodes.append(nb1)
	c.tree_points -= 1
	var fail_tree: Dictionary = tree.unallocate_node(c, nb1, gd, db, true)
	assert_false(bool(fail_tree.get("ok", true)), "DaoDoTree use_pill=true fails closed without unreserved tay_mach_dan")
	assert_eq(str(fail_tree.get("reason_code", "")), "no_respec_pill")
	assert_eq(c.linh_thach, 500, "DaoDoTree failed pill respec never charges linh_thach")
