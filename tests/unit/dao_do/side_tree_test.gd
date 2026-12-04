extends DaoTestSuite
## Isolated unit coverage for SideTree: shared_point_budget invariant, node unlock/rank-cap/no-refund
## invariants, atomic rollback on invalid plans, and KIND_ITEM / KIND_TECHNIQUE modifier collection.


func _make_char_with_tech_and_item(db: WorldDB, points: int = 10) -> Dictionary:
	var c := TestFixtures.character({"kim": 65.0}, 55, 1, 0)
	c.tree_points = points
	c.id = db.add("people", c.to_dict())

	var tech_key: String = "dia_kim"
	c.techniques[tech_key] = {
		"def": {
			"tech_id": tech_key,
			"name": "Canh Kim Quyết",
			"tier": 2,
			"tech_kind": "main",
			"names": ["kim"],
			"layers": 12,
			"bonuses": [],
			"abilities": [],
			"origin": "authored",
		},
		"layer": 1,
		"mastery": 0.0,
		"seal_seasons": 0,
	}
	c.main_tech = tech_key

	var item_id: String = db.add("items", {
		"kind": "artifact",
		"named": "blade-rain-calling-sword",
		"name": "Hoán Vũ Kiếm",
		"base": "phi_kiem",
		"family": "blade",
		"element": "kim",
		"grade": 3,
		"owner_id": c.id,
		"affixes": [],
		"modifiers": [],
	})
	c.equipped = [item_id]
	return {
		"c": c,
		"tech_tree_id": SideTree.TREE_PREFIX_TECH + tech_key,
		"item_tree_id": SideTree.TREE_PREFIX_ITEM + item_id,
		"item_id": item_id,
	}


func test_shared_point_budget_accounts_for_main_side_and_way_points() -> void:
	var gd: GameData = game_data()
	var tree: DaoDoTree = TestFixtures.tree()
	var db := WorldDB.new()

	assert_eq(SideTree.shared_point_budget(null, tree, gd), {
		"points_total": 0, "open_dao_marks": 0, "side_tree_points_spent": 0, "way_points_spent": 0, "unspent": 0
	}, "null character returns zeroed budget")

	var fx: Dictionary = _make_char_with_tech_and_item(db, 12)
	var c: Character = fx.c
	var b0: Dictionary = SideTree.shared_point_budget(c, tree, gd)
	assert_eq(int(b0.unspent), 12, "initial unspent equals c.tree_points")
	assert_eq(int(b0.open_dao_marks), 0, "start node alone counts 0 open_dao_marks")
	assert_eq(int(b0.side_tree_points_spent), 0, "no side tree points spent initially")
	assert_eq(int(b0.points_total), 12, "points_total == unspent + spent")

	# Spend 2 points on a side tree and add 1 extra main-tree dao mark
	var r_app: Dictionary = SideTree.apply_allocations(c, gd, db, fx.tech_tree_id, ["root", "edge_1"])
	assert_true(bool(r_app.get("ok", false)), "allocating root -> edge_1 succeeds")
	c.tree_nodes.append(999999)
	c.tree_points -= 1
	var b1: Dictionary = SideTree.shared_point_budget(c, tree, gd)
	assert_eq(int(b1.open_dao_marks), 1, "extra main-tree node counts as 1 open_dao_mark")
	assert_eq(int(b1.side_tree_points_spent), 2, "side_tree_points_spent tracks 2 spent points")
	assert_eq(int(b1.unspent), 9, "unspent decremented from 12 to 9")
	assert_eq(int(b1.points_total), int(b1.unspent) + int(b1.open_dao_marks) + int(b1.side_tree_points_spent) + int(b1.way_points_spent),
		"shared_point_budget conservation invariant holds")


func test_node_unlock_adjacency_rank_cap_atomic_reject_and_no_refund() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var fx: Dictionary = _make_char_with_tech_and_item(db, 4)
	var c: Character = fx.c
	var tid: String = fx.tech_tree_id

	# Cannot unlock child edge_1 without root
	var no_parent: Dictionary = SideTree.can_allocate_step(c, gd, db, tid, "edge_1")
	assert_false(bool(no_parent.get("ok", true)), "child node rejected before parent unlocked")

	# Batch validation is all-or-nothing: ["root", "edge_1", "edge_1", "edge_1", "edge_1"] exceeds edge_1 max_rank (3) and points (4)
	var before_ranks: Dictionary = c.side_tree_ranks.duplicate(true)
	var bad_batch: Dictionary = SideTree.apply_allocations(c, gd, db, tid, ["root", "edge_1", "edge_1", "edge_1", "edge_1"])
	assert_false(bool(bad_batch.get("ok", true)), "oversized batch fails atomically")
	assert_eq(c.tree_points, 4, "failed batch does not deduct tree_points")
	assert_eq(c.side_tree_ranks, before_ranks, "failed batch does not mutate side_tree_ranks")

	# Rank cap enforcement on a valid 1-point step into max_rank=1 root
	var ok1: Dictionary = SideTree.apply_allocations(c, gd, db, tid, ["root", "edge_1", "edge_1"])
	assert_true(bool(ok1.get("ok", false)), "root + 2 ranks of edge_1 succeed")
	assert_eq(c.tree_points, 1, "3 points deducted cleanly (4 -> 1)")
	assert_eq(SideTree.points_spent_in(c, tid), 3, "points_spent_in tracks 3")
	assert_false(bool(SideTree.can_allocate_step(c, gd, db, tid, "root").get("ok", true)), "maxed root rejects another rank")

	# Insufficient budget rejects 2-step batch atomically
	var too_poor: Dictionary = SideTree.apply_allocations(c, gd, db, tid, ["edge_1", "focus_1"])
	assert_false(bool(too_poor.get("ok", true)), "2-point plan rejected when only 1 point left")
	assert_eq(c.tree_points, 1, "tree_points stays 1 after insufficient-budget rejection")
	assert_eq(int(c.side_tree_ranks[tid].get("edge_1", 0)), 2, "ranks remain untouched (no refund or partial write)")

	# No refund / respec: trees_for never exposes negative deltas; only +1 rank increments exist
	var empty_plan: Dictionary = SideTree.apply_allocations(c, gd, db, tid, [])
	assert_false(bool(empty_plan.get("ok", true)), "empty allocation list rejected")


func test_kind_item_and_kind_technique_modifier_collection_and_filtering() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var fx: Dictionary = _make_char_with_tech_and_item(db, 10)
	var c: Character = fx.c

	var trees: Array = SideTree.trees_for(c, gd, db)
	assert_eq(trees.size(), 2, "trees_for lists both technique and item side trees")
	assert_eq(str(trees[0].kind), SideTree.KIND_TECHNIQUE, "technique trees precede item trees")
	assert_eq(str(trees[1].kind), SideTree.KIND_ITEM, "item trees follow technique trees")

	# Allocate root (attack_pct +3, cultivation_speed_pct +2) and edge_1 x2 (attack_pct +2.5 * 2 = +5) on tech
	assert_true(bool(SideTree.apply_allocations(c, gd, db, fx.tech_tree_id, ["root", "edge_1", "edge_1"]).get("ok", false)), "tech tree allocation succeeds")
	# Allocate root on item_blade
	var item_td: Dictionary = SideTree.tree_for(c, gd, db, fx.item_tree_id)
	var item_root: Dictionary = item_td.nodes[0]
	var item_root_id: String = str(item_root.id)
	assert_true(bool(SideTree.apply_allocations(c, gd, db, fx.item_tree_id, [item_root_id]).get("ok", false)), "item tree allocation succeeds")

	var all_mods: Array = SideTree.collect_mods(c, gd, db)
	var tech_mods: Array = SideTree.collect_mods(c, gd, db, SideTree.KIND_TECHNIQUE)
	var item_mods: Array = SideTree.collect_mods(c, gd, db, SideTree.KIND_ITEM)
	assert_eq(all_mods.size(), tech_mods.size() + item_mods.size(), "all_mods partitions cleanly into KIND_TECHNIQUE + KIND_ITEM")
	assert_true(tech_mods.size() >= 3 and item_mods.size() >= 1, "both kinds emit active modifiers")

	var tech_atk: float = 0.0
	for m in tech_mods:
		assert_eq(str(m.tree_kind), SideTree.KIND_TECHNIQUE, "tech_mods entries tagged KIND_TECHNIQUE")
		assert_true(str(m.source).begins_with("Side-Tree: "), "modifier source uses canonical prefix")
		if str(m.stat) == "attack_pct":
			tech_atk += float(m.value)
	assert_near(tech_atk, 8.0, 1e-6, "tech root (3.0) + edge_1 R2 (2 * 2.5 = 5.0) = 8.0 attack_pct")

	for m in item_mods:
		assert_eq(str(m.tree_kind), SideTree.KIND_ITEM, "item_mods entries tagged KIND_ITEM")

	# StatSheet integration via add_mods_to_sheet
	var sh := StatSheet.new()
	SideTree.add_mods_to_sheet(c, gd, db, sh, SideTree.KIND_TECHNIQUE)
	assert_near(sh.total("attack_pct"), 8.0, 1e-6, "add_mods_to_sheet applies filtered KIND_TECHNIQUE modifiers")

	# Destroyed item stops contributing modifiers even if ranks remain in c.side_tree_ranks
	var item_rec: Dictionary = db.get_record("items", fx.item_id)
	item_rec["destroyed_year"] = 1205
	db.put("items", item_rec)
	assert_true(SideTree.collect_mods(c, gd, db, SideTree.KIND_ITEM).is_empty(), "destroyed item emits 0 modifiers")
