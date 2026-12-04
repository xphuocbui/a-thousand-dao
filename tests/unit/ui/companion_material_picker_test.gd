extends DaoTestSuite
## Unit tests for CompanionMaterialPicker (`src/ui/windows/companion_material_picker.gd`, AC-4).

const _CompanionMaterialPicker := preload("res://src/ui/windows/companion_material_picker.gd")
const _BeastsWindow := preload("res://src/ui/windows/beasts_window.gd")


func test_modal_width_and_beast_catalyst_selection_commit() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(_CompanionMaterialPicker.modal_width_for(1280), 512)
	assert_eq(_CompanionMaterialPicker.modal_width_for(1920), 768)
	assert_eq(_CompanionMaterialPicker.modal_width_for(360), 328)

	var picker: CompanionMaterialPicker = _CompanionMaterialPicker.new()
	picker.loc = TestFixtures.test_loc("en")
	picker.layout_w = 1280.0
	add_child(picker)

	var committed_hits: Array = []
	picker.committed.connect(func(tk: String, tid: String, sel: Array): committed_hits.append([tk, tid, sel]))

	var bdata: Dictionary = _BeastsWindow.sample_material_picker_view("beast")
	picker.open_picker(bdata, {"name": "Thanh Vân Ưng", "from_label": "Luyện Khí", "to_label": "Trúc Cơ"}, null)
	assert_true(picker.visible, "open_picker makes picker visible")
	assert_true(picker.commit_button().disabled, "commit disabled with 0 selection")
	assert_eq(picker.selected_credit_value(), 0)
	assert_false(picker.has_selected_beast_catalyst())
	assert_true(picker.current_selection().is_empty())

	# Ineligible material cannot be selected
	picker.set_item_qty("m_tinhthiet", 1)
	assert_true(picker.current_selection().is_empty(), "ineligible item selection ignored")

	# Reaching target_value (240) WITHOUT a beast catalyst keeps commit disabled
	picker.set_item_qty("m_tukim", 2)   # 2 * 180 = 360 >= 240, but not a beast catalyst
	assert_eq(picker.selected_credit_value(), 360)
	assert_false(picker.has_selected_beast_catalyst())
	assert_true(picker.commit_button().disabled, "needs_beast_catalyst keeps commit disabled without catalyst")

	# Clamping & adding beast catalyst enables commit
	picker.set_item_qty("m_yeudan", 99)   # clamps to max_qty = 2
	assert_true(picker.has_selected_beast_catalyst())
	assert_eq(picker.selected_credit_value(), 360 + 2 * 140)
	assert_false(picker.commit_button().disabled, "commit enabled once value and catalyst satisfied")

	# Busy state temporarily disables commit
	picker.set_busy(true)
	assert_true(picker.commit_button().disabled, "set_busy(true) disables commit")
	picker.set_busy(false)
	assert_false(picker.commit_button().disabled, "set_busy(false) re-enables commit")

	# Commit emits payload and closes picker
	picker.commit_button().pressed.emit()
	assert_false(picker.visible, "commit closes picker")
	assert_eq(committed_hits.size(), 1)
	assert_eq(str(committed_hits[0][0]), "beast")
	assert_eq(str(committed_hits[0][1]), "b_thanhvan")
	assert_eq(Array(committed_hits[0][2]), [{"id": "m_tukim", "qty": 2}, {"id": "m_yeudan", "qty": 2}])

	remove_child(picker)
	picker.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "CompanionMaterialPicker beast test leaves 0 orphan nodes")


func test_colony_search_filter_locale_refresh_and_escape_handling() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var opener := Button.new()
	add_child(opener)

	var picker: CompanionMaterialPicker = _CompanionMaterialPicker.new()
	picker.loc = TestFixtures.test_loc("en")
	picker.layout_w = 1280.0
	add_child(picker)

	var cancelled_hits: Array[int] = [0]
	picker.cancelled.connect(func(): cancelled_hits[0] += 1)

	var cdata: Dictionary = _BeastsWindow.sample_material_picker_view("colony")
	picker.open_picker(cdata, {"name": "Phệ Kim Trùng", "current_count": 620}, opener)
	assert_eq(picker.visible_item_ids().size(), 4, "all 4 colony items visible initially")

	# Folded search filters by diacritic-folded name/element/template
	picker.set_search_query("kim linh")
	assert_eq(picker.visible_item_ids(), ["h_kimchi"], "diacritic-folded search matches Kim Linh Chi")
	picker.set_search_query("")
	assert_eq(picker.visible_item_ids().size(), 4, "clearing search restores all items")

	# Select an item and refresh_locale('vi') -> preserves selection and updates chrome without [MISSING:]
	picker.set_item_qty("m_tukim", 1)
	picker.set_search_query("tu kim")
	picker.loc = TestFixtures.test_loc("vi")
	picker.refresh_locale()
	assert_eq(picker.current_selection(), [{"id": "m_tukim", "qty": 1}], "refresh_locale preserves selection")
	assert_eq(picker.visible_item_ids(), ["m_tukim"], "refresh_locale preserves search filter")
	assert_false(picker.cancel_button().text.contains("[MISSING:"), "refresh_locale resolves vi cancel text")
	assert_false(picker.search_input().placeholder_text.contains("[MISSING:"), "refresh_locale resolves vi search placeholder")

	# Escape clears search when search has focus, then closes modal on plain escape
	picker.search_input().grab_focus()
	assert_true(picker.handle_escape(), "first escape clears search text")
	assert_eq(picker.search_input().text, "")
	assert_true(picker.visible, "picker stays open after clearing search")

	picker.cancel_button().grab_focus()
	assert_true(picker.handle_escape(), "escape on cancel button closes picker")
	assert_false(picker.visible)
	assert_eq(cancelled_hits[0], 1, "closing via escape emits cancelled")

	# Closing when already hidden is a safe no-op
	picker.close_picker(true)
	assert_eq(cancelled_hits[0], 1)

	remove_child(picker)
	picker.queue_free()
	remove_child(opener)
	opener.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "CompanionMaterialPicker colony/escape test leaves 0 orphan nodes")
