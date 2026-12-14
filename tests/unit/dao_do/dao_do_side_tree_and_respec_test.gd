extends DaoTestSuite
## Wave A — Lane A2 Buildcraft Core verification:
## 1. SideTree Active-Loadout Gate & Ownership-Loss Refund (`Council P0-3`, `Q5E`)
## 2. Respec Ergonomics (`Council P1-3`): DaoDoMastery.unallocate_mastery, DaoDoTree.respec_subtree, DaoWay.unallocate_way_node
## 3. Dedicated Respec Pill `tay_mach_dan` (`Opus GP-06`, `Q5A`) & `tay_tuy_dan` exclusion
## 4. Đạo Đồ `pending` Notables (`Council P0-4`): 0 pending remaining; all 11 emit live StatSheet modifiers
## 5. Dynamic 301-Way Affinity (`Council P1-5` + `Codex GP10`) + optional `focus_category` attunement hook


func _make_tech_def(tid: String, elem: String, tkind: String = "main") -> Dictionary:
	return {
		"tech_id": tid,
		"name": "Test %s" % tid,
		"tier": 2,
		"tech_kind": tkind,
		"names": [elem],
		"layers": 12,
		"bonuses": [],
		"abilities": [],
		"origin": "authored",
	}


# --- 1. SideTree Active-Loadout Gate & Ownership-Loss Refund (`Council P0-3`, `Q5E`) ---

func test_side_tree_active_loadout_gate_and_rank_preservation_player_and_npc() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	for is_player_case in [true, false]:
		var c := TestFixtures.character({"kim": 65.0}, 55, 1, 0)
		c.is_player = is_player_case
		c.tree_points = 12
		c.id = db.add("people", c.to_dict())

		c.techniques["dia_kim"] = {"def": _make_tech_def("dia_kim", "kim"), "layer": 1, "mastery": 0.0, "seal_seasons": 0}
		c.main_tech = "dia_kim"
		var tech_tid: String = SideTree.TREE_PREFIX_TECH + "dia_kim"

		var sword_id: String = db.add("items", {
			"kind": "artifact", "named": "blade-rain-calling-sword", "name": "Hoán Vũ Kiếm",
			"base": "phi_kiem", "family": "blade", "element": "kim", "grade": 3, "owner_id": c.id,
			"affixes": [], "modifiers": [],
		})
		c.equipped = [sword_id]
		var item_tid: String = SideTree.TREE_PREFIX_ITEM + sword_id

		assert_true(bool(SideTree.apply_allocations(c, gd, db, tech_tid, ["root", "edge_1"]).get("ok", false)))
		assert_true(bool(SideTree.apply_allocations(c, gd, db, item_tid, ["root", "keen_1"]).get("ok", false)))
		assert_eq(c.tree_points, 8, "4 points spent total")

		# Active loadout: BOTH technique and item side trees emit modifiers
		assert_true(SideTree.is_tree_active(c, gd, db, tech_tid), "Slotted technique tree is active")
		assert_true(SideTree.is_tree_active(c, gd, db, item_tid), "Equipped controlled item tree is active")
		assert_false(SideTree.collect_mods(c, gd, db, SideTree.KIND_TECHNIQUE).is_empty(), "Slotted tech emits mods")
		assert_false(SideTree.collect_mods(c, gd, db, SideTree.KIND_ITEM).is_empty(), "Equipped controlled item emits mods")

		# Temporary unslot & unequip: modifiers drop to 0, but ranks & tree_points stay preserved (NO refund!)
		c.main_tech = ""
		c.equipped = []
		assert_false(SideTree.is_tree_active(c, gd, db, tech_tid), "Unslotted technique tree is inactive")
		assert_false(SideTree.is_tree_active(c, gd, db, item_tid), "Unequipped item tree is inactive")
		assert_true(SideTree.collect_mods(c, gd, db, SideTree.KIND_TECHNIQUE).is_empty(), "Unslotted tech emits 0 mods")
		assert_true(SideTree.collect_mods(c, gd, db, SideTree.KIND_ITEM).is_empty(), "Unequipped item emits 0 mods")
		assert_eq(SideTree.points_spent_in(c, tech_tid), 2, "Unslotting preserves technique side_tree_ranks")
		assert_eq(SideTree.points_spent_in(c, item_tid), 2, "Unequipping preserves item side_tree_ranks")
		assert_eq(c.tree_points, 8, "Temporary unequip/unslot does NOT refund points")

		# trees_for reports accurate active=false & non-empty inactive_reason
		var td_tech: Dictionary = SideTree.tree_for(c, gd, db, tech_tid)
		var td_item: Dictionary = SideTree.tree_for(c, gd, db, item_tid)
		assert_false(bool(td_tech.get("active", true)), "trees_for marks unslotted tech inactive")
		assert_true(str(td_tech.get("inactive_reason", "")) != "", "unslotted tech includes inactive_reason")
		assert_false(bool(td_item.get("active", true)), "trees_for marks unequipped item inactive")
		assert_true(str(td_item.get("inactive_reason", "")) != "", "unequipped item includes inactive_reason")

		# Re-slotting & re-equipping immediately restores modifiers!
		c.main_tech = "dia_kim"
		c.equipped = [sword_id]
		assert_false(SideTree.collect_mods(c, gd, db, SideTree.KIND_TECHNIQUE).is_empty(), "Re-slotted tech restores mods")
		assert_false(SideTree.collect_mods(c, gd, db, SideTree.KIND_ITEM).is_empty(), "Re-equipped item restores mods")


func test_side_tree_item_overflow_beyond_control_capacity_gated() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	# Realm 0 character with low than_hon -> extra_slots limited; push a vessel into overflow
	var c := TestFixtures.character({"kim": 60.0}, 10, 0, 0)
	c.tree_points = 10
	c.id = db.add("people", c.to_dict())

	var vessel_ids: Array[String] = []
	for i in 5:
		var vid: String = db.add("items", {
			"kind": "artifact", "name": "Vessel %d" % i, "base": "ho_lo", "element": "kim",
			"grade": 2, "owner_id": c.id, "side_tree_template": "item_vessel",
			"affixes": [], "modifiers": [],
		})
		vessel_ids.append(vid)
	c.equipped = vessel_ids.duplicate()

	var sh_base: StatSheet = StatSheet.build(c, gd, db, null)
	var ctrl: Dictionary = CombatPower.controlled(c, gd, db, sh_base)
	var overflow: Array = Array(ctrl.get("overflow", []))
	assert_false(overflow.is_empty(), "At least one equipped extra vessel sits in overflow at R0")
	var over_id: String = str(overflow[0])
	var over_tid: String = SideTree.TREE_PREFIX_ITEM + over_id
	assert_true(bool(SideTree.apply_allocations(c, gd, db, over_tid, ["root"]).get("ok", false)))

	assert_false(SideTree.is_tree_active(c, gd, db, over_tid, sh_base), "Overflow item side tree is inactive")
	assert_true(SideTree.collect_mods(c, gd, db, SideTree.KIND_ITEM, sh_base).is_empty(), "Overflow item emits 0 side-tree mods")
	assert_eq(SideTree.points_spent_in(c, over_tid), 1, "Overflow item keeps its ranks preserved")


func test_side_tree_refund_item_tree_and_reconcile_orphaned_idempotent() -> void:
	var gd: GameData = game_data()
	var tree: DaoDoTree = TestFixtures.tree()
	var db := WorldDB.new()
	var c := TestFixtures.character({"kim": 65.0}, 55, 1, 0)
	c.tree_points = 10
	c.id = db.add("people", c.to_dict())

	var kept_id: String = db.add("items", {
		"kind": "artifact", "name": "Kept Sword", "base": "phi_kiem", "element": "kim",
		"grade": 3, "owner_id": c.id, "affixes": [], "modifiers": [],
	})
	var sold_id: String = db.add("items", {
		"kind": "artifact", "name": "Sold Sword", "base": "phi_kiem", "element": "kim",
		"grade": 3, "owner_id": c.id, "affixes": [], "modifiers": [],
	})
	var dead_id: String = db.add("items", {
		"kind": "artifact", "name": "Broken Sword", "base": "phi_kiem", "element": "kim",
		"grade": 3, "owner_id": c.id, "affixes": [], "modifiers": [],
	})
	c.equipped = [kept_id, sold_id, dead_id]

	assert_true(bool(SideTree.apply_allocations(c, gd, db, SideTree.TREE_PREFIX_ITEM + kept_id, ["root"]).get("ok", false)))
	assert_true(bool(SideTree.apply_allocations(c, gd, db, SideTree.TREE_PREFIX_ITEM + sold_id, ["root", "keen_1"]).get("ok", false)))
	assert_true(bool(SideTree.apply_allocations(c, gd, db, SideTree.TREE_PREFIX_ITEM + dead_id, ["root", "keen_1", "keen_1"]).get("ok", false)))
	assert_eq(c.tree_points, 4, "6 shared points spent across 3 item trees (10 -> 4)")

	# Direct refund_item_tree on sold_id (called once -> +2 pts; called again -> 0 pts, strictly idempotent!)
	var r1: Dictionary = SideTree.refund_item_tree(c, sold_id)
	assert_true(bool(r1.get("removed", false)))
	assert_eq(int(r1.get("refunded_points", 0)), 2, "refund_item_tree returns exact 2 spent points")
	assert_eq(c.tree_points, 6, "tree_points restored 4 -> 6")
	assert_false(c.side_tree_ranks.has(SideTree.TREE_PREFIX_ITEM + sold_id), "sold item key erased")
	var r2: Dictionary = SideTree.refund_item_tree(c, sold_id)
	assert_false(bool(r2.get("removed", true)))
	assert_eq(int(r2.get("refunded_points", -1)), 0, "second refund_item_tree call is idempotent (0 pts)")
	assert_eq(c.tree_points, 6, "tree_points stays 6")

	# Simulate permanent loss for dead_id (destroyed) and a transferred/missing ghost key
	var dead_rec: Dictionary = db.get_record("items", dead_id)
	dead_rec["destroyed_year"] = 1210
	db.put("items", dead_rec)
	c.side_tree_ranks[SideTree.TREE_PREFIX_ITEM + "nonexistent_item_999"] = {"root": 1}
	c.tree_points -= 1  # now 5

	# reconcile_orphaned_item_trees cleans dead_id (3 pts) + nonexistent_item_999 (1 pt), keeps kept_id (1 pt)
	var rec1: Dictionary = SideTree.reconcile_orphaned_item_trees(c, db)
	assert_eq(int(rec1.get("refunded_trees", 0)), 2, "2 orphaned item trees reconciled")
	assert_eq(int(rec1.get("refunded_points", 0)), 4, "3 + 1 = 4 shared points refunded")
	assert_eq(c.tree_points, 9, "tree_points restored 5 -> 9 (10 total - 1 kept)")
	assert_true(c.side_tree_ranks.has(SideTree.TREE_PREFIX_ITEM + kept_id), "owned kept_id tree preserved")
	assert_eq(int(SideTree.shared_point_budget(c, tree, gd).points_total), 10, "shared_point_budget conserved at 10")

	# Re-running reconcile_orphaned_item_trees is strictly idempotent
	var rec2: Dictionary = SideTree.reconcile_orphaned_item_trees(c, db)
	assert_eq(int(rec2.get("refunded_trees", -1)), 0, "idempotent second reconcile removes 0 trees")
	assert_eq(int(rec2.get("refunded_points", -1)), 0, "idempotent second reconcile refunds 0 points")
	assert_eq(c.tree_points, 9, "tree_points stays 9")


# --- 2 & 3. Respec Ergonomics (`Council P1-3`) & Dedicated `tay_mach_dan` (`Opus GP-06`, `Q5A`) ---

func test_tay_mach_dan_recipe_and_respec_pill_exclusivity() -> void:
	var gd: GameData = game_data()
	assert_eq(DaoDoTree.RESPEC_PILL_ID, "tay_mach_dan", "RESPEC_PILL_ID is tay_mach_dan")
	assert_eq(DaoDoTree.RESPEC_PILL_IDS, ["tay_mach_dan"], "RESPEC_PILL_IDS excludes tay_tuy_dan")
	var rec: Dictionary = gd.recipe("tay_mach_dan")
	assert_false(rec.is_empty(), "tay_mach_dan recipe authored in items_recipes.json")
	assert_eq(str(rec.get("name", "")), "Tẩy Mạch Đan")
	assert_eq(str(Dictionary(rec.get("effect", {})).get("type", "")), "respec")
	assert_true(int(rec.get("price", 0)) >= 200 and int(rec.get("price", 0)) <= 1200, "Grade-3 accessible price")
	assert_true(int(rec.get("min_level", 0)) <= 5, "Kết Đan-accessible alchemy min_level")


func test_mastery_unallocate_unblocks_dao_do_branch_respec() -> void:
	var gd: GameData = game_data()
	var tree: DaoDoTree = TestFixtures.tree()
	var db := WorldDB.new()
	var c := TestFixtures.character({"hoa": 75.0}, 60, 2, 0)
	c.linh_thach = 50000
	c.tree_points = 50
	c.id = db.add("people", c.to_dict())
	var start_id: int = tree.start_of_character(c)
	c.tree_nodes = [start_id]

	# Route to a nearby non-keystone notable cluster
	var target_notable: int = -1
	var target_cid: int = -1
	var target_gid: String = ""
	var dists: Dictionary = tree.distances(c, gd)
	var best_d: int = 999
	for raw_nid in dists:
		var nid: int = int(raw_nid)
		var d_val: int = int(dists[raw_nid])
		if d_val <= 0 or d_val >= best_d:
			continue
		var nd: Dictionary = tree.node(nid)
		if str(nd.get("kind", "")) == "notable" and nd.has("cluster") and nd["cluster"] != null:
			var cid: int = int(nd["cluster"])
			var gid: String = DaoDoMastery.cluster_group(tree, cid)
			if gid != "" and not DaoDoMastery.group_options(gd, gid).is_empty():
				best_d = d_val
				target_notable = nid
				target_cid = cid
				target_gid = gid
	assert_true(target_notable >= 0 and target_cid >= 0, "Found reachable notable cluster")
	var route: Array = tree.path_to(c, gd, target_notable)
	for nid in route:
		tree.open_node(c, int(nid), gd)

	var opt_id: String = str((DaoDoMastery.group_options(gd, target_gid)[0] as Dictionary).get("id", ""))
	assert_true(bool(DaoDoMastery.apply_masteries(c, gd, tree, {target_cid: opt_id}, db).get("ok", false)))
	assert_eq(DaoDoMastery.points_spent(c), 1)

	# Leaf notable is initially blocked by would_orphan_mastery
	var blocked: Dictionary = tree.can_unallocate_node(c, target_notable, gd)
	assert_false(bool(blocked.get("ok", true)))
	assert_eq(str(blocked.get("reason_code", "")), "would_orphan_mastery")

	# Unallocate mastery by group_id -> returns +1 Mastery Point and unblocks the notable!
	var fee_m: int = DaoDoMastery.reallocate_cost_lt(c, gd)
	var un_m: Dictionary = DaoDoMastery.unallocate_mastery(c, target_gid, gd, db)
	assert_true(bool(un_m.get("ok", false)), "unallocate_mastery by group_id succeeds: %s" % str(un_m))
	assert_eq(int(un_m.get("cluster_id", -1)), target_cid)
	assert_eq(int(un_m.get("cost_lt", -1)), fee_m)
	assert_eq(DaoDoMastery.points_spent(c), 0, "Mastery Point returned cleanly")
	assert_true(bool(tree.can_unallocate_node(c, target_notable, gd).get("ok", false)), "Notable unblocked after mastery unallocated")

	# Re-allocate mastery and test respec_subtree auto-unallocating orphaned mastery + realm-capped fee / pill!
	assert_true(bool(DaoDoMastery.apply_masteries(c, gd, tree, {target_cid: opt_id}, db).get("ok", false)))
	var branch_root: int = int(route[0])
	# Refuses when unallocate_orphaned_masteries == false
	var prev_strict: Dictionary = tree.preview_respec_subtree(c, branch_root, gd, false)
	assert_false(bool(prev_strict.get("ok", true)), "preview_respec_subtree refuses when unallocate_orphaned_masteries=false")
	assert_eq(str(prev_strict.get("reason_code", "")), "would_orphan_mastery")

	# Succeeds with scaled tay_mach_dan pills (1 for 1-4 marks, 2 for 5-8, 3 for 9+) for the branch + orphaned mastery!
	var pills_needed: int = DaoDoTree.subtree_respec_pill_cost(route.size())
	var pill_id: String = db.add("items", {
		"kind": "pill", "template": "tay_mach_dan", "name": "Tẩy Mạch Đan", "quality": 1, "qty": pills_needed, "owner_id": c.id
	})
	var lt_before: int = c.linh_thach
	var pts_before: int = c.tree_points
	var sub_res: Dictionary = tree.respec_subtree(c, branch_root, gd, db, true, true)
	assert_true(bool(sub_res.get("ok", false)), "respec_subtree succeeds with tay_mach_dan: %s" % str(sub_res))
	assert_eq(int(sub_res.get("refunded_points", 0)), route.size(), "All branch nodes refunded")
	assert_eq(int(sub_res.get("pills_used", 0)), pills_needed, "Consumed exact scaled pill count")
	assert_eq(c.tree_points, pts_before + route.size(), "tree_points refunded exactly")
	assert_eq(c.tree_nodes, [start_id], "Only start_id remains open")
	assert_eq(DaoDoMastery.points_spent(c), 0, "Orphaned mastery automatically unallocated")
	assert_eq(Array(sub_res.get("unallocated_masteries", [])).size(), 1, "Reported 1 auto-unallocated mastery")
	assert_eq(c.linh_thach, lt_before, "Pill respec costs 0 LT")
	assert_false(db.has_record("items", pill_id), "Consumed all %d tay_mach_dan for subtree" % pills_needed)

	# Verify smooth concave LT fee: linear up to knee (10), strictly increasing past knee with bulk discount (Opus P2-4)
	var unit_lt: int = DaoDoTree.respec_cost_lt(c, gd)
	assert_eq(DaoDoTree.subtree_respec_cost_lt(c, 3, gd), 3 * unit_lt, "3 nodes = 3x unit LT")
	var c10: int = DaoDoTree.subtree_respec_cost_lt(c, 10, gd)
	var c11: int = DaoDoTree.subtree_respec_cost_lt(c, 11, gd)
	var c12: int = DaoDoTree.subtree_respec_cost_lt(c, 12, gd)
	var c25: int = DaoDoTree.subtree_respec_cost_lt(c, 25, gd)
	var c40: int = DaoDoTree.subtree_respec_cost_lt(c, 40, gd)
	assert_eq(c10, 10 * unit_lt, "10 nodes = 10x unit LT at knee")
	assert_true(c11 > c10 and c11 < 11 * unit_lt, "11 nodes grows smoothly above knee with bulk savings (%d)" % c11)
	assert_true(c12 > c11 and (c12 - c11) <= (c11 - c10), "concave diminishing marginal LT cost past knee")
	assert_true(c25 > c12 and c25 < 25 * unit_lt, "25 nodes > 12 nodes and strictly below linear 25x (%d)" % c25)
	assert_true(c40 > c25 and c40 < 40 * unit_lt, "40 nodes > 25 nodes with generous concave bulk discount (%d)" % c40)


func test_dao_way_within_way_node_respec_and_permanent_way_slot() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var c := TestFixtures.character({"hoa": 75.0}, 60, 2, 0)
	c.linh_thach = 50000
	c.tree_points = 20
	c.id = db.add("people", c.to_dict())

	var wid: String = "hoa"
	var w: Dictionary = DaoWay.way(gd, wid)
	var start_id: int = int(w.get("start_id", 0))
	c.ways_unlocked = [wid]
	c.way_nodes_open[wid] = [start_id]

	# Find a 2-step chain start -> n1 -> n2 (non-triangular)
	var n1: int = -1
	var n2: int = -1
	for nb1 in DaoWay.neighbors(gd, wid, start_id):
		if int(nb1) == start_id:
			continue
		for nb2 in DaoWay.neighbors(gd, wid, int(nb1)):
			if int(nb2) != start_id and not Array(DaoWay.neighbors(gd, wid, start_id)).has(int(nb2)):
				n1 = int(nb1)
				n2 = int(nb2)
				break
		if n2 >= 0:
			break
	assert_true(n1 >= 0 and n2 >= 0, "Found 2-step Way chain start -> n1 -> n2")
	var app: Dictionary = DaoWay.apply_allocations(c, gd, db, wid, [n1, n2])
	assert_true(bool(app.get("ok", false)))
	assert_eq(c.tree_points, 16, "2 Way nodes cost 4 pts (20 -> 16)")

	# Start node cannot be unallocated (Way slot is permanent)
	var chk_root: Dictionary = DaoWay.can_unallocate_way_node(c, wid, start_id, gd)
	assert_false(bool(chk_root.get("ok", true)))
	assert_eq(str(chk_root.get("reason_code", "")), "root_node")

	# Bridge node n1 blocked by connectivity check
	var chk_bridge: Dictionary = DaoWay.can_unallocate_way_node(c, wid, n1, gd)
	assert_false(bool(chk_bridge.get("ok", true)))
	assert_eq(str(chk_bridge.get("reason_code", "")), "would_disconnect")

	# Leaf node n2 unallocates at 2x Đạo Đồ LT cost and refunds +2 pts
	var expected_way_fee: int = DaoDoTree.respec_cost_lt(c, gd) * 2
	assert_eq(DaoWay.respec_cost_lt(c, gd), expected_way_fee, "Way node respec costs 2x Đạo Đồ node fee")
	var un_n2: Dictionary = DaoWay.unallocate_way_node(c, wid, n2, gd, db, false)
	assert_true(bool(un_n2.get("ok", false)), "Way leaf n2 unallocated: %s" % str(un_n2))
	assert_eq(int(un_n2.get("cost_lt", 0)), expected_way_fee)
	assert_eq(int(un_n2.get("refunded_points", 0)), 2)
	assert_eq(c.tree_points, 18, "tree_points refunded 16 -> 18")
	assert_eq(c.linh_thach, 50000 - expected_way_fee)

	# Unallocate n1 with tay_mach_dan pill -> Way slot stays permanently unlocked in c.ways_unlocked!
	var pill_id: String = db.add("items", {
		"kind": "pill", "template": "tay_mach_dan", "name": "Tẩy Mạch Đan", "quality": 1, "qty": 1, "owner_id": c.id
	})
	var un_n1: Dictionary = DaoWay.unallocate_way_node(c, wid, n1, gd, db, true)
	assert_true(bool(un_n1.get("ok", false)), "Way leaf n1 unallocated with tay_mach_dan")
	assert_true(bool(un_n1.get("paid_with_pill", false)))
	assert_eq(c.tree_points, 20, "All 4 pts refunded")
	assert_false(db.has_record("items", pill_id), "tay_mach_dan consumed")
	assert_true(c.ways_unlocked.has(wid), "Chosen Way slot stays permanent even when 0 non-start nodes remain")
	assert_eq(c.way_nodes_open[wid], [start_id], "Start node stays open")

	# Avatar 5th Way guard: cannot unallocate The Avatar Walks after binding a 5th Dao
	var av_wid: String = DaoWay.AVATAR_WAY_ID
	var av_cap_id: int = -1
	for raw_n in DaoWay.way_nodes(gd, av_wid):
		var nd: Dictionary = raw_n as Dictionary
		if str(nd.get("effect", "")) == DaoWay.AVATAR_CAPSTONE_EFFECT:
			av_cap_id = int(nd.get("id", -1))
			break
	assert_true(av_cap_id >= 0, "Found The Avatar Walks capstone")
	var av_path: PackedInt32Array = DaoWay.shortest_path(gd, av_wid, 0, av_cap_id)
	c.ways_unlocked = [av_wid, "hoa", "kiem", "dan", "tieu_dao"]
	c.avatar_way_id = "tieu_dao"
	c.way_nodes_open[av_wid] = Array(av_path)
	var chk_av: Dictionary = DaoWay.can_unallocate_way_node(c, av_wid, av_cap_id, gd)
	assert_false(bool(chk_av.get("ok", true)), "Cannot unallocate The Avatar Walks when 5th Dao is bound")
	assert_eq(str(chk_av.get("reason_code", "")), "avatar_fifth_way_bound")


# --- 4. Đạo Đồ `pending` Notables (`Council P0-4`) ---

func test_dao_do_map_zero_pending_notables_and_all_11_live() -> void:
	var gd: GameData = game_data()
	var tree: DaoDoTree = TestFixtures.tree()
	var labels: Dictionary = Dictionary(gd.file("character_stat_labels").get("labels", {}))

	# 0 pending entries remain across all 8,066 nodes
	var pending_ids: Array = []
	for raw_n in Array(gd.file("dao_do_map").get("nodes", [])):
		var nd: Dictionary = raw_n as Dictionary
		if nd.has("pending") and not Array(nd["pending"]).is_empty():
			pending_ids.append(int(nd["id"]))
	assert_eq(pending_ids, [], "0 pending notables remain in dao_do_map.json")

	# Verify all 11 previously-pending notables emit their expected live StatSheet stat
	var expected_stats := {
		2302: "dan_doc_resist_pct",
		2349: "dan_doc_resist_pct",
		3105: "formation_power_pct",
		3258: "ward_efficiency_pct",
		4427: "refine_grade_chance",
		4463: "refine_grade_chance",
		4843: "talisman_power_pct",
		4996: "cultivation_speed_pct",
		5189: "talisman_power_pct",
		6585: "taming_chance",
		6607: "taming_chance",
	}
	for nid in expected_stats:
		var want_stat: String = str(expected_stats[nid])
		assert_true(labels.has(want_stat), "Stat '%s' exists in character_stat_labels.json" % want_stat)
		var c := TestFixtures.character({"moc": 60.0, "hoa": 60.0, "tho": 60.0, "kim": 60.0, "thuy": 60.0}, 55, 2, 0)
		c.tree_nodes = [nid]
		var sh: StatSheet = StatSheet.build(c, gd, null, tree)
		assert_true(sh.total(want_stat) > 0.0, "Notable #%d emits positive live %s (got %.3f)" % [nid, want_stat, sh.total(want_stat)])


# --- 5. Dynamic 301-Way Affinity (`Council P1-5` + `Codex GP10`) ---

func test_dynamic_301_way_affinity_build_signals_and_focus_category_hook() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	# Build A: Companion/Swarm + Beast Tamer with Water root (no companion tag in manual; live loyal beast + deployed swarm drive Slot 1!)
	var c := TestFixtures.character({"thuy": 75.0}, 60, 2, 0)
	c.id = "dyn_aff_beast_tamer"
	var beast_id: String = db.add("people", {
		"name": "Azure Wolf",
		"is_beast": true,
		"alive": true,
		"owner_id": c.id,
		"active_in_combat": true,
		"loyalty": 85,
		"realm_index": 1,
	})
	c.beasts = [beast_id]
	c.insect_colonies = [{"id": "colony_1", "species": "blood_bee", "mode": "maintain", "count": 40, "deploy_count": 20}]
	c.techniques["dia_thuy"] = {
		"def": _make_tech_def("dia_thuy", "thuy"),
		"layer": 4, "mastery": 0.0, "seal_seasons": 0,
	}
	c.main_tech = "dia_thuy"

	var elig: Array = DaoWay.eligible_ways(c, gd)
	var ranked: Array = DaoWay.ranked_dynamic_affinity_ways(c, gd, elig, db)
	assert_false(ranked.is_empty(), "Dynamic affinity ranks eligible Ways across all 301 Ways")

	# Top ranked dynamic Ways for a beast/swarm build MUST be in category "companion"
	var top5_cats: Array = []
	for wid in ranked.slice(0, 5):
		top5_cats.append(str(DaoWay.way(gd, str(wid)).get("category", "")))
	assert_true(top5_cats.has("companion"), "Beast/Swarm live signals surface 'companion' category Ways in top 5: %s" % str(ranked.slice(0, 5)))

	# Standard 5-offer glimpse: Slot 1 = dynamic live build (companion!), Slot 2 = root/manual (Water!)
	var offer_a: Array = DaoWay.roll_glimpse_offer(c, gd, "seed_dyn_301", 0, [], "", "", db)
	var offer_b: Array = DaoWay.roll_glimpse_offer(c, gd, "seed_dyn_301", 0, [], "", "", db)
	assert_eq(offer_a.size(), 5, "Dynamic affinity glimpse preserves 5-choice base")
	assert_eq(offer_a, offer_b, "Dynamic affinity glimpse is strictly deterministic")
	var slot1_cat: String = str(DaoWay.way(gd, str(offer_a[0])).get("category", ""))
	assert_eq(slot1_cat, "companion", "Slot 1 draws from dynamic live companion build (got %s: %s)" % [str(offer_a[0]), slot1_cat])
	var root_pool: Array = DaoWay.root_manual_affinity_ways(c, gd, elig)
	assert_true(root_pool.has(str(offer_a[1])), "Slot 2 continues representing spiritual roots & slotted manual potential (%s)" % str(offer_a[1]))

	# Optional focus_category / Sect-Stele attunement hook biases dynamic scoring toward target category
	var c_neutral := TestFixtures.character({"kim": 65.0}, 55, 2, 0)
	c_neutral.id = "dyn_aff_focus_test"
	var score_no_focus: float = DaoWay.score_way_affinity(c_neutral, gd, "hon_phach", db, "")
	var score_with_focus: float = DaoWay.score_way_affinity(c_neutral, gd, "hon_phach", db, "soul")
	assert_near(score_with_focus - score_no_focus, DaoWay.DEFAULT_FOCUS_CATEGORY_WEIGHT, 1e-6,
		"focus_category='soul' adds exact attunement weight to 'soul'-category Ways")

	var focused_offer: Array = DaoWay.roll_glimpse_offer(c_neutral, gd, "seed_focus", 0, [], "", "", db, "soul")
	assert_eq(focused_offer.size(), 5, "Focused offer still returns 5 distinct Ways")
	assert_eq(str(DaoWay.way(gd, str(focused_offer[0])).get("category", "")), "soul",
		"focus_category='soul' biases Slot 1 toward soul-category Ways (got %s)" % str(focused_offer[0]))

	# Reroll with focus_category produces 5 fresh disjoint Ways
	var reroll: Array = DaoWay.reroll_glimpse_offer(c, gd, "seed_dyn_301", "2", offer_a, 0, 1, db, "")
	assert_eq(reroll.size(), 5)
	for w in reroll:
		assert_false(offer_a.has(w), "Reroll excludes previous offer %s" % str(w))


# --- 6. Post-Wave A Tri-Review Regressions (`WA-P0-01`, `WA-P1-04`, `WA-P1-13`, `Codex #13/#22`, `Opus P3-06`) ---

func test_side_tree_phase7_mastery_extra_slot_and_clone_swap() -> void:
	var gd: GameData = game_data()
	var tree: DaoDoTree = TestFixtures.tree()
	var db := WorldDB.new()
	var c := TestFixtures.character({"kim": 65.0}, 10, 0, 0)
	c.tree_points = 20
	c.id = db.add("people", c.to_dict())

	# Fill base + extra slots at R0 so the last vessel sits in overflow until metal_extra_slot (+1 artifact_slots) is active.
	var vessels: Array[String] = []
	for i in 5:
		var vid: String = db.add("items", {
			"kind": "artifact", "name": "Conduit Vessel %d" % i, "base": "ho_lo", "element": "kim",
			"grade": 2, "owner_id": c.id, "side_tree_template": "item_vessel",
			"affixes": [], "modifiers": [],
		})
		vessels.append(vid)
	c.equipped = vessels.duplicate()

	var base_sh: StatSheet = StatSheet.build(c, gd, db, tree)
	var base_ctrl: Dictionary = CombatPower.controlled(c, gd, db, base_sh)
	var base_overflow: Array = Array(base_ctrl.get("overflow", []))
	assert_false(base_overflow.is_empty(), "Need at least one overflow vessel before metal_extra_slot")
	var target_vid: String = str(base_overflow[0])
	var target_tid: String = SideTree.TREE_PREFIX_ITEM + target_vid

	# Allocate ranks on the overflow vessel's Side-Tree:
	# item_vessel root grants artifact_power_pct +3.0; pool_1 grants linh_luc_pct +2.5/rank (R2 = +5.0);
	# sense_1 grants than_thuc_pct +2.5/rank (R1 = +2.5).
	assert_true(bool(SideTree.apply_allocations(c, gd, db, target_tid, ["root", "pool_1", "pool_1", "sense_1"]).get("ok", false)))
	var ll_without_mastery: float = StatSheet.build(c, gd, db, tree).total("linh_luc_pct")
	assert_false(SideTree.is_tree_active(c, gd, db, target_tid), "Overflow vessel is dormant without metal_extra_slot")

	# Find any metal_blade cluster ID and grant metal_extra_slot (+1 artifact_slots) in Phase 1!
	var metal_cid: int = -1
	for cid in DaoDoMastery.non_keystone_clusters(tree):
		if DaoDoMastery.cluster_group(tree, cid) == "metal_blade":
			metal_cid = cid
			break
	assert_true(metal_cid >= 0, "Found metal_blade cluster")
	c.dao_do_masteries[str(metal_cid)] = "metal_extra_slot"

	# (a) Ranked item sitting in mastery-granted metal_extra_slot IS active in StatSheet.build, build_numeric, build_combat, and sheet==null inspectors!
	var sh_with: StatSheet = StatSheet.build(c, gd, db, tree)
	var sh_with_num: StatSheet = StatSheet.build_numeric(c, gd, db, tree)
	var sh_with_cbt: StatSheet = StatSheet.build_combat(c, gd, db, tree)
	assert_true(SideTree.is_tree_active(c, gd, db, target_tid), "Mastery-enabled extra-slot vessel is active even when sheet==null")
	assert_true(bool(SideTree.tree_for(c, gd, db, target_tid).get("active", false)), "tree_for(sheet==null) reports active=true")
	assert_true(sh_with.total("linh_luc_pct") > ll_without_mastery + 3.5, "StatSheet.build applies Phase-7 item Side-Tree bonus")
	assert_near(sh_with_num.total("linh_luc_pct"), sh_with.total("linh_luc_pct"), 1e-4, "build_numeric matches build for Phase-7 item Side-Tree")
	assert_near(sh_with_cbt.total("linh_luc_pct"), sh_with.total("linh_luc_pct"), 1e-4, "build_combat matches build for Phase-7 item Side-Tree")
	assert_true(sh_with.total("than_thuc_pct") > base_sh.total("than_thuc_pct") + 2.0, "StatSheet.build applies Phase-7 item Side-Tree than_thuc_pct")
	# Item Side-Tree than_thuc_pct is tagged KIND_ITEM so it never feeds back into EquipSlots capacity!
	assert_near(
		sh_with.total_except_kind("than_thuc_pct", StatSheet.KIND_ITEM),
		base_sh.total_except_kind("than_thuc_pct", StatSheet.KIND_ITEM),
		1e-4,
		"Item Side-Tree than_thuc_pct is tagged KIND_ITEM and excluded from EquipSlots capacity"
	)

	# (b) Removing metal_extra_slot makes the vessel dormant without losing ranks!
	c.dao_do_masteries.clear()
	var sh_removed: StatSheet = StatSheet.build(c, gd, db, tree)
	assert_false(SideTree.is_tree_active(c, gd, db, target_tid), "Removing metal_extra_slot makes vessel dormant")
	assert_near(sh_removed.total("linh_luc_pct"), ll_without_mastery, 1e-4, "Dormant vessel drops item Side-Tree stats to 0")
	assert_eq(SideTree.points_spent_in(c, target_tid), 4, "Dormant vessel preserves allocated Side-Tree ranks")

	# (c) clone_and_apply_items recomputes item Side-Tree stats accurately on item swap!
	var c_swap := TestFixtures.character({"kim": 65.0}, 55, 1, 0)
	c_swap.tree_points = 10
	c_swap.id = db.add("people", c_swap.to_dict())
	var sword_a: String = db.add("items", {
		"kind": "artifact", "name": "Ranked Sword A", "base": "phi_kiem", "element": "kim",
		"grade": 3, "owner_id": c_swap.id, "side_tree_template": "item_blade", "affixes": [], "modifiers": [],
	})
	var sword_b: String = db.add("items", {
		"kind": "artifact", "name": "Unranked Sword B", "base": "phi_kiem", "element": "kim",
		"grade": 3, "owner_id": c_swap.id, "side_tree_template": "item_blade", "affixes": [], "modifiers": [],
	})
	c_swap.equipped = [sword_a]
	assert_true(bool(SideTree.apply_allocations(c_swap, gd, db, SideTree.TREE_PREFIX_ITEM + sword_a, ["root", "keen_1"]).get("ok", false)))
	var pre_sheet: StatSheet = StatSheet.build_combat_pre_item(c_swap, gd, db, tree)
	var clone_a: StatSheet = pre_sheet.clone_and_apply_items(c_swap, gd, db)
	c_swap.equipped = [sword_b]
	var clone_b: StatSheet = pre_sheet.clone_and_apply_items(c_swap, gd, db)
	var full_a: StatSheet = StatSheet.build(c_swap, gd, db, tree)
	c_swap.equipped = [sword_a]
	var full_ranked: StatSheet = StatSheet.build(c_swap, gd, db, tree)
	assert_near(clone_a.total("attack_pct"), full_ranked.total("attack_pct"), 1e-4, "clone_and_apply_items applies sword_a Side-Tree attack_pct")
	assert_near(clone_b.total("attack_pct"), full_a.total("attack_pct"), 1e-4, "clone_and_apply_items removes sword_a Side-Tree stats when swapped to sword_b")
	assert_true(clone_a.total("attack_pct") > clone_b.total("attack_pct") + 1.0, "Swapping away from ranked sword drops item Side-Tree attack_pct")


func test_dao_way_signal_scopes_exist_in_dao_json_and_filter_ineffective_companions_and_overflow() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var dao_data: Dictionary = gd.file("dao")
	var valid_scopes: Dictionary = {}
	var valid_tstats: Dictionary = {}
	var ways_v: Variant = dao_data.get("ways", {})
	var way_list: Array = ways_v as Array if ways_v is Array else (ways_v as Dictionary).values()
	for raw_w in way_list:
		if not (raw_w is Dictionary):
			continue
		var w: Dictionary = raw_w as Dictionary
		for st in Array(w.get("theme_stats", [])):
			var ss: String = str(st).strip_edges()
			if ss != "":
				valid_tstats[ss] = true
		var mp: String = str(w.get("mods_pack", ""))
		if mp != "":
			for ln in mp.split("\n"):
				for ent in ln.split(";"):
					var parts: PackedStringArray = ent.split(":")
					if parts.size() >= 4 and parts[3] != "":
						for sc in parts[3].split(","):
							var scs: String = sc.strip_edges()
							if scs != "":
								valid_scopes[scs] = true
		for raw_n in Array(w.get("nodes", [])):
			if raw_n is Dictionary:
				for raw_m in Array((raw_n as Dictionary).get("mods", [])):
					if raw_m is Dictionary:
						for sc in Array((raw_m as Dictionary).get("scope", [])):
							var scs: String = str(sc).strip_edges()
							if scs != "":
								valid_scopes[scs] = true

	# Data invariant: EVERY scope in _ITEM_BASE_SIGNALS and _MASTERY_GROUP_SIGNALS exists in assets/data/dao.json!
	for base_id in DaoWay._ITEM_BASE_SIGNALS:
		var sig: Array = DaoWay._ITEM_BASE_SIGNALS[base_id] as Array
		var sc: String = str(sig[0])
		assert_true(valid_scopes.has(sc), "_ITEM_BASE_SIGNALS['%s'] scope '%s' exists in dao.json" % [str(base_id), sc])
	for grp_id in DaoWay._MASTERY_GROUP_SIGNALS:
		var msig: Dictionary = DaoWay._MASTERY_GROUP_SIGNALS[grp_id] as Dictionary
		for raw_sc in Array(msig.get("scopes", [])):
			var sc: String = str(raw_sc)
			assert_true(valid_scopes.has(sc), "_MASTERY_GROUP_SIGNALS['%s'] scope '%s' exists in dao.json" % [str(grp_id), sc])
		for raw_st in Array(msig.get("stats", [])):
			var st: String = str(raw_st)
			assert_true(valid_tstats.has(st), "_MASTERY_GROUP_SIGNALS['%s'] stat '%s' exists in dao.json theme_stats" % [str(grp_id), st])

	# Dead/benched/disloyal beasts & dormant/0-deployed swarms emit 0 companion affinity!
	var c := TestFixtures.character({"thuy": 75.0}, 10, 0, 0)
	c.id = db.add("people", c.to_dict())
	var baseline_thu: float = DaoWay.score_way_affinity(c, gd, "thu", db)
	var dead_b: String = db.add("people", {"name": "Dead", "is_beast": true, "alive": false, "owner_id": c.id, "active_in_combat": true, "loyalty": 90, "realm_index": 0})
	var bench_b: String = db.add("people", {"name": "Benched", "is_beast": true, "alive": true, "owner_id": c.id, "active_in_combat": false, "loyalty": 90, "realm_index": 0})
	var disloyal_b: String = db.add("people", {"name": "Disloyal", "is_beast": true, "alive": true, "owner_id": c.id, "active_in_combat": true, "loyalty": 5, "realm_index": 0})
	c.beasts = [dead_b, bench_b, disloyal_b]
	c.insect_colonies = [
		{"id": "dormant_1", "mode": "dormant", "count": 50, "deploy_count": 20},
		{"id": "idle_1", "mode": "maintain", "count": 50, "deploy_count": 0},
	]
	assert_near(DaoWay.score_way_affinity(c, gd, "thu", db), baseline_thu, 1e-6, "Dead/benched/disloyal beasts and dormant/undeployed swarms emit 0 affinity")

	# Overflow gear beyond control capacity emits 0 item affinity!
	var filler_ids: Array = []
	for i in 4:
		filler_ids.append(db.add("items", {
			"kind": "artifact", "name": "Extra Gourd %d" % i, "base": "ho_lo", "element": "thuy",
			"grade": 2, "owner_id": c.id, "affixes": [], "modifiers": [],
		}))
	c.equipped = filler_ids.duplicate()
	var score_before_over: float = DaoWay.score_way_affinity(c, gd, "kiem", db)
	var over_fan: String = db.add("items", {
		"kind": "artifact", "name": "Overflow Mirror", "base": "kinh", "element": "hoa",
		"grade": 2, "owner_id": c.id, "affixes": [], "modifiers": [],
	})
	var score_soul_before: float = DaoWay.score_way_affinity(c, gd, "hon_phach", db)
	c.equipped = filler_ids + [over_fan]
	var sh_chk: StatSheet = StatSheet.build_numeric(c, gd, db, null)
	assert_true(Array(CombatPower.controlled(c, gd, db, sh_chk).get("overflow", [])).has(over_fan), "over_fan sits in overflow")
	assert_near(DaoWay.score_way_affinity(c, gd, "hon_phach", db), score_soul_before, 1e-6, "Overflow item contributes 0 soul-Way affinity")
	assert_near(DaoWay.score_way_affinity(c, gd, "kiem", db), score_before_over, 1e-6, "Adding overflow item does not disturb controlled affinity")


func test_respec_hardening_pill_scaling_grants_guard_mastery_fee_and_capstone_dedup() -> void:
	var gd: GameData = game_data()
	var tree: DaoDoTree = TestFixtures.tree()
	var db := WorldDB.new()

	# Data-driven config knobs in dao_do_side_trees.json
	var st_cfg: Dictionary = SideTree.data(gd)
	assert_eq(int(st_cfg.get("respec_subtree_cap_mult", 0)), 10, "respec_subtree_cap_mult authored in dao_do_side_trees.json")
	assert_eq(int(st_cfg.get("way_respec_mult", 0)), 2, "way_respec_mult authored in dao_do_side_trees.json")
	assert_eq(DaoDoTree.subtree_respec_cap_mult(gd), 10)
	assert_eq(DaoWay.respec_cost_mult(gd), 2)

	# Scaled uncapped concave subtree pill cost: 1 for 1-4, 2 for 5-8, 3 for 9-12, growing smoothly past 12 (Opus P2-4)
	assert_eq(DaoDoTree.subtree_respec_pill_cost(0), 0)
	assert_eq(DaoDoTree.subtree_respec_pill_cost(1), 1)
	assert_eq(DaoDoTree.subtree_respec_pill_cost(4), 1)
	assert_eq(DaoDoTree.subtree_respec_pill_cost(5), 2)
	assert_eq(DaoDoTree.subtree_respec_pill_cost(8), 2)
	assert_eq(DaoDoTree.subtree_respec_pill_cost(9), 3)
	assert_eq(DaoDoTree.subtree_respec_pill_cost(10), 3)
	assert_true(
		DaoDoTree.subtree_respec_pill_cost(40) > DaoDoTree.subtree_respec_pill_cost(10),
		"40-node subtree costs strictly more pills than 10-node subtree (no hard 3-pill ceiling)"
	)
	assert_true(
		DaoDoTree.subtree_respec_pill_cost(100) > DaoDoTree.subtree_respec_pill_cost(40),
		"100-node subtree costs strictly more pills than 40-node subtree"
	)

	# Road-node gd==null guard prevents road purity duplication; orphaned mastery fee included in LT payment!
	var c := TestFixtures.character({"hoa": 75.0}, 60, 2, 0)
	c.linh_thach = 100000
	c.tree_points = 50
	c.id = db.add("people", c.to_dict())
	var start_id: int = tree.start_of_character(c)
	c.tree_nodes = [start_id]

	# Find a reachable notable cluster at distance >= 5 so pill cost is >= 2 and path includes grant-bearing road nodes!
	var target_notable: int = -1
	var target_cid: int = -1
	var target_gid: String = ""
	var route: Array = []
	var dists: Dictionary = tree.distances(c, gd)
	for raw_nid in dists:
		var nid: int = int(raw_nid)
		var d_val: int = int(dists[raw_nid])
		if d_val < 5 or d_val > 14:
			continue
		var nd: Dictionary = tree.node(nid)
		if str(nd.get("kind", "")) == "notable" and nd.has("cluster") and nd["cluster"] != null:
			var cid: int = int(nd["cluster"])
			var gid: String = DaoDoMastery.cluster_group(tree, cid)
			if gid != "" and not DaoDoMastery.group_options(gd, gid).is_empty():
				var cand_route: Array = tree.path_to(c, gd, nid)
				var has_grant: bool = false
				for rnid in cand_route:
					var rnd: Dictionary = tree.node(int(rnid))
					if rnd.has("grants") and not Dictionary(rnd.get("grants", {})).is_empty():
						has_grant = true
						break
				if has_grant:
					target_notable = nid
					target_cid = cid
					target_gid = gid
					route = cand_route
					break
	assert_true(target_notable >= 0, "Found notable cluster 5-14 steps from start with grant-bearing road")
	var road_in_route: int = -1
	for nid in route:
		tree.open_node(c, int(nid), gd)
		var rnd: Dictionary = tree.node(int(nid))
		if road_in_route < 0 and rnd.has("grants") and not Dictionary(rnd.get("grants", {})).is_empty():
			road_in_route = int(nid)
	assert_true(road_in_route >= 0, "Route passes through at least one grant-bearing road node")

	# gd==null on grant-bearing subtree MUST fail closed with missing_game_data!
	var branch_root: int = int(route[0])
	var fail_null_gd: Dictionary = tree.respec_subtree(c, branch_root, null, db, false, true)
	assert_false(bool(fail_null_gd.get("ok", true)), "respec_subtree rejects gd==null when subtree has grant-bearing nodes")
	assert_eq(str(fail_null_gd.get("reason_code", "")), "missing_game_data")

	# Allocate cluster mastery and check LT preview includes BOTH subtree node fee AND mastery reallocation fee!
	var opt_id: String = str((DaoDoMastery.group_options(gd, target_gid)[0] as Dictionary).get("id", ""))
	assert_true(bool(DaoDoMastery.apply_masteries(c, gd, tree, {target_cid: opt_id}, db).get("ok", false)))
	var prev_lt: Dictionary = tree.preview_respec_subtree(c, branch_root, gd, true)
	assert_true(bool(prev_lt.get("ok", false)))
	var want_node_lt: int = DaoDoTree.subtree_respec_cost_lt(c, route.size(), gd)
	var want_mastery_lt: int = DaoDoMastery.reallocate_cost_lt(c, gd)
	assert_eq(int(prev_lt.get("node_cost_lt", -1)), want_node_lt)
	assert_eq(int(prev_lt.get("mastery_cost_lt", -1)), want_mastery_lt)
	assert_eq(int(prev_lt.get("cost_lt", -1)), want_node_lt + want_mastery_lt, "Subtree LT fee includes orphaned mastery reallocation fee")

	# Atomic multi-pill check: with only 1 pill for a 5+ mark subtree (needs 2 pills), fails closed and consumes 0 pills!
	var pills_needed: int = DaoDoTree.subtree_respec_pill_cost(route.size())
	assert_true(pills_needed >= 2, "5-7 mark subtree requires at least 2 Tẩy Mạch Đan")
	var one_pill_id: String = db.add("items", {
		"kind": "pill", "template": "tay_mach_dan", "name": "Tẩy Mạch Đan", "quality": 0, "qty": 1, "owner_id": c.id
	})
	var fail_pills: Dictionary = tree.respec_subtree(c, branch_root, gd, db, true, true)
	assert_false(bool(fail_pills.get("ok", true)), "1 pill cannot respec a 5+ mark subtree")
	assert_eq(str(fail_pills.get("reason_code", "")), "no_respec_pill")
	assert_eq(int(db.get_record("items", one_pill_id).get("qty", 0)), 1, "Failed multi-pill respec consumes 0 pills atomically")

	# LT respec charges exact node_cost_lt + mastery_cost_lt and unallocates orphaned mastery cleanly!
	var lt_before: int = c.linh_thach
	var lt_res: Dictionary = tree.respec_subtree(c, branch_root, gd, db, false, true)
	assert_true(bool(lt_res.get("ok", false)))
	assert_eq(c.linh_thach, lt_before - (want_node_lt + want_mastery_lt), "Charged exact node + mastery LT fee")
	assert_eq(DaoDoMastery.points_spent(c), 0, "Orphaned mastery unallocated")

	# DaoWay capstone world-event dedup (`Opus P3-06`): unallocating and re-buying same capstone does NOT fire a duplicate dao_capstone event!
	var c_cap := TestFixtures.character({"hoa": 80.0}, 70, 3, 0)
	c_cap.linh_thach = 100000
	c_cap.tree_points = 80
	c_cap.id = db.add("people", c_cap.to_dict())
	var wid: String = "hoa"
	var w_start: int = int(DaoWay.way(gd, wid).get("start_id", 0))
	c_cap.ways_unlocked = [wid]
	c_cap.way_nodes_open[wid] = [w_start]
	var cap_nid: int = -1
	for raw_wn in DaoWay.way_nodes(gd, wid):
		var wnd: Dictionary = raw_wn as Dictionary
		if str(wnd.get("kind", "")) == "capstone":
			cap_nid = int(wnd.get("id", -1))
			break
	assert_true(cap_nid >= 0, "Found capstone in hoa Way")
	var cap_path: PackedInt32Array = DaoWay.shortest_path(gd, wid, w_start, cap_nid)
	var buy_ids: Array = []
	for pid in cap_path:
		if int(pid) != w_start:
			buy_ids.append(int(pid))
	var buy1: Dictionary = DaoWay.apply_allocations(c_cap, gd, db, wid, buy_ids, 1200, 1)
	assert_true(bool(buy1.get("ok", false)), "First capstone buy succeeds: %s" % str(buy1))
	assert_eq(Array(buy1.get("world_events", [])).size(), 1, "First capstone unlock logs 1 dao_capstone world event")
	var un_cap: Dictionary = DaoWay.unallocate_way_node(c_cap, wid, cap_nid, gd, db, false)
	assert_true(bool(un_cap.get("ok", false)), "Capstone leaf unallocates cleanly")
	var buy2: Dictionary = DaoWay.apply_allocations(c_cap, gd, db, wid, [cap_nid], 1200, 2)
	assert_true(bool(buy2.get("ok", false)), "Re-buying same capstone succeeds")
	assert_eq(Array(buy2.get("world_events", [])).size(), 0, "Re-buying previously unlocked capstone emits 0 duplicate dao_capstone events")


func test_wiki_and_vi_l10n_respec_alignment() -> void:
	var respec_guide: Dictionary = {}
	for raw_g in WikiData.SUPPLEMENTAL_GUIDES:
		if str((raw_g as Dictionary).get("id", "")) == "dao_do_respec":
			respec_guide = raw_g as Dictionary
	var respec_term: Dictionary = {}
	for raw_t in WikiData.SUPPLEMENTAL_TERMS:
		if str((raw_t as Dictionary).get("id", "")) == "tay_mach":
			respec_term = raw_t as Dictionary
	assert_false(respec_guide.is_empty(), "dao_do_respec wiki guide present")
	assert_false(respec_term.is_empty(), "tay_mach wiki term present")
	assert_true(str(respec_guide.get("summary", "")).contains("Tẩy Mạch Đan"), "Wiki respec summary points to Tẩy Mạch Đan")
	assert_true(str(respec_guide.get("body", "")).contains("Tẩy Mạch Đan"), "Wiki respec body points to Tẩy Mạch Đan")
	assert_true(str(respec_term.get("body", "")).contains("Tẩy Mạch Đan"), "Wiki tay_mach term points to Tẩy Mạch Đan")
	assert_false(str(respec_term.get("body", "")).contains("Tẩy Tủy Đan"), "Wiki tay_mach term does not direct players to Tẩy Tủy Đan")

	var vi_txt: String = FileAccess.get_file_as_string("res://assets/data/l10n/vi/items_recipes.json")
	var vi_parsed: Variant = JSON.parse_string(vi_txt)
	assert_true(vi_parsed is Dictionary, "VI items_recipes.json parses cleanly")
	var vi_desc: String = str(Dictionary(Dictionary((vi_parsed as Dictionary).get("records", {})).get("tay_mach_dan", {})).get("desc", ""))
	assert_true(vi_desc.contains("Đại Đạo"), "VI tay_mach_dan desc uses canonical 'Đại Đạo'")
	assert_false(vi_desc.contains("Đạo Lộ"), "VI tay_mach_dan desc does not use non-canonical 'Đạo Lộ'")
