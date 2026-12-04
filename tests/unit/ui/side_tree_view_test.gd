extends DaoTestSuite
## Unit tests for SideTreeView (`src/ui/dao_do/side_tree_view.gd`, AC-4).

const _SideTreeView := preload("res://src/ui/dao_do/side_tree_view.gd")


func _make_sample_side_data(event_waiting: bool = false) -> Dictionary:
	return {
		"event_waiting": event_waiting,
		"trees": [
			{
				"tree_id": "tech:kiem_quyet",
				"kind": "technique",
				"name": "Thanh Vân Kiếm Quyết",
				"template_title": "Sword Technique Side-Tree",
				"badge": "Technique",
				"subtitle": "Active Main Slot",
				"element": "kim",
				"points_spent": 1,
				"max_points": 6,
				"nodes": [
					{
						"id": "root",
						"name": "Kiếm Tâm (Sword Heart)",
						"kind": "root",
						"rank": 1,
						"max_rank": 1,
						"x": 0.5,
						"y": 0.75,
						"parents": [],
						"desc": "Foundation sword intent.",
						"mod_lines_per_rank": ["+5% Sword Damage"],
						"mod_lines_active": ["+5% Sword Damage"],
					},
					{
						"id": "minor_1",
						"name": "Tụ Khí (Gather Qi)",
						"kind": "minor",
						"rank": 0,
						"max_rank": 2,
						"x": 0.25,
						"y": 0.45,
						"parents": ["root"],
						"desc": "Refines sword qi per rank.",
						"mod_lines_per_rank": ["+3% Attack Speed"],
						"mod_lines_active": [],
					},
					{
						"id": "keystone_1",
						"name": "Vạn Kiếm Quy Tông",
						"kind": "keystone",
						"rank": 0,
						"max_rank": 1,
						"x": 0.75,
						"y": 0.20,
						"parents": ["minor_1"],
						"desc": "Apex sword mastery.",
						"mod_lines_per_rank": ["+15% Crit Damage"],
						"mod_lines_active": [],
					},
				],
			},
			{
				"tree_id": "item:sword_1",
				"kind": "item",
				"name": "Huyền Thiết Kiếm",
				"template_title": "Artifact Side-Tree",
				"badge": "Item",
				"subtitle": "Slotted Weapon",
				"element": "moc",
				"points_spent": 0,
				"max_points": 4,
				"nodes": [
					{
						"id": "item_root",
						"name": "Thân Kiếm",
						"kind": "root",
						"rank": 0,
						"max_rank": 1,
						"x": 0.5,
						"y": 0.5,
						"parents": [],
						"desc": "Awakens artifact resonance.",
						"mod_lines_per_rank": ["+10 Ward"],
						"mod_lines_active": [],
					},
				],
			},
		],
	}


func test_construct_empty_and_bind_multi_tree_data() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var view: SideTreeView = _SideTreeView.new()
	view.loc = TestFixtures.test_loc("en")
	view.size = Vector2(960, 640)
	add_child(view)

	# Empty state before binding any trees
	view.set_view({"trees": []}, false)
	assert_eq(view.active_tree_id(), "", "empty data leaves active_tree_id empty")
	assert_true(view.active_tree().is_empty(), "empty data returns empty active_tree")
	assert_true(view._empty_label.visible, "empty state label is visible")
	assert_false(view._inspector.visible, "inspector is hidden when no tree exists")
	assert_true(view.first_focus() != null, "first_focus returns graph canvas")

	# Bind 2 trees
	var data: Dictionary = _make_sample_side_data()
	view.set_view(data, false)
	assert_eq(view.active_tree_id(), "tech:kiem_quyet", "auto-selects first tree")
	assert_false(view._empty_label.visible, "empty label hides when trees exist")
	assert_true(view._inspector.visible, "inspector shows when tree is active")
	assert_eq(view._switcher_count.text, "(2)", "switcher shows count of held trees")
	assert_true(view.inspector_text().contains("Kiếm Tâm"), "inspector renders selected node name")

	remove_child(view)
	view.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "SideTreeView frees with 0 orphan nodes")


func test_plan_add_remove_prune_spatial_selection_and_signals() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var view: SideTreeView = _SideTreeView.new()
	view.loc = TestFixtures.test_loc("en")
	view.size = Vector2(960, 640)
	add_child(view)

	var plan_changes: Array[int] = [0]
	var graph_hits: Array[int] = [0]
	view.plan_changed.connect(func(): plan_changes[0] += 1)
	view.graph_interacted.connect(func(): graph_hits[0] += 1)

	view.set_view(_make_sample_side_data(), false)

	# Cannot plan keystone before adjacent parent minor_1 has rank >= 1
	assert_false(view.plan_add_rank("keystone_1"), "disconnected keystone refused")
	assert_false(view.has_uncommitted(), "failed plan leaves has_uncommitted false")

	# Plan minor_1 twice (max_rank = 2), then keystone_1
	assert_true(view.plan_add_rank("minor_1"), "adjacent minor_1 rank 1 planned")
	assert_true(view.plan_add_rank("minor_1"), "minor_1 rank 2 planned")
	assert_false(view.plan_add_rank("minor_1"), "minor_1 capped at max_rank 2")
	assert_true(view.plan_add_rank("keystone_1"), "keystone_1 unlocked after minor_1 planned")
	assert_eq(view.plan(), ["minor_1", "minor_1", "keystone_1"], "ordered plan matches allocations")
	assert_eq(view.plan_tree_id(), "tech:kiem_quyet")
	assert_true(view.has_uncommitted())
	assert_true(plan_changes[0] >= 3, "plan_changed emitted on additions")
	assert_false(view.pending_plan_stat_lines().is_empty(), "pending_plan_stat_lines summarizes planned stats")

	# Removing one rank of minor_1 keeps rank 1 -> keystone_1 stays valid
	assert_true(view.plan_remove_rank("minor_1"), "removes second rank of minor_1")
	assert_eq(view.plan(), ["minor_1", "keystone_1"])

	# Removing last rank of minor_1 prunes dependent keystone_1
	assert_true(view.plan_remove_rank("minor_1"), "removes last rank of minor_1")
	assert_true(view.plan().is_empty(), "dependent keystone_1 pruned by _revalidate_plan")
	assert_eq(view.plan_tree_id(), "", "plan_tree_id cleared when plan empties")

	# Spatial step_selection and graph hover/click callbacks
	view._selected_node_id = "root"
	view.step_selection(Vector2.UP)
	assert_true(view._selected_node_id != "root", "step_selection(UP) moves to upper node")
	view._on_graph_hover("keystone_1")
	assert_true(graph_hits[0] >= 1, "hover emits graph_interacted")
	assert_true(view.inspector_text().contains("Vạn Kiếm Quy Tông"), "hover updates inspector to hovered node")
	view._on_graph_hover("")

	# Switch tree and reset_plan
	view.select_tree("item:sword_1")
	assert_eq(view.active_tree_id(), "item:sword_1")
	assert_true(view.plan_add_rank("item_root"), "can plan on second tree")
	view.reset_plan()
	assert_false(view.has_uncommitted(), "reset_plan clears uncommitted allocations")

	# Locked mode refuses new rank allocations
	view.set_view(_make_sample_side_data(true), false)
	assert_true(view.locked, "event_waiting sets locked = true")
	assert_false(view.plan_add_rank("root"), "locked view refuses plan_add_rank")
	assert_true(view._btn_add_rank.disabled, "Add Rank button disabled while locked")

	remove_child(view)
	view.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "SideTreeView interaction test leaves 0 orphan nodes")


func test_accessibility_and_localization_switch() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var view: SideTreeView = _SideTreeView.new()
	view.loc = TestFixtures.test_loc("vi")
	add_child(view)

	view.set_accessibility(true, true)
	assert_true(view.reduced_motion, "reduced_motion flag applied")
	assert_true(view.colourblind, "colourblind flag applied")
	assert_eq(view._element_colour("moc"), SideTreeView.ELEMENT_COLOURS_CB["moc"], "colourblind uses Okabe-Ito Wood colour")

	view.set_view(_make_sample_side_data(), false)
	var insp_vi: String = view.inspector_text()
	assert_false(insp_vi.contains("[MISSING:"), "Vietnamese Loc resolves SideTreeView strings without [MISSING:]")

	view.loc = TestFixtures.test_loc("en")
	view.set_view(_make_sample_side_data(), true)
	var insp_en: String = view.inspector_text()
	assert_false(insp_en.contains("[MISSING:"), "English Loc resolves SideTreeView strings without [MISSING:]")

	remove_child(view)
	view.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "SideTreeView localization test leaves 0 orphan nodes")
