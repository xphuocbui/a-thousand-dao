extends DaoTestSuite
## Story 013 verification for UI decomposition, `DaoDoScreen` PREDELETE, `MapScreen`
## lifecycle boundaries, and 100% `##` public doc-comment coverage across `src/ui/**`.

const _MapScreenScript := preload("res://src/ui/greybox/map_screen.gd")
const _SaveCoordScript := preload("res://src/ui/greybox/map_save_coordinator.gd")
const _WindowRouterScript := preload("res://src/ui/greybox/map_window_router.gd")
const _ShotHarnessScript := preload("res://src/ui/greybox/map_shot_harness.gd")


static func _collect_gd_files(dir: String, out: Array[String]) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_collect_gd_files(dir.path_join(d), out)


func test_all_ui_scripts_have_100_percent_public_doc_comments() -> void:
	var files: Array[String] = []
	_collect_gd_files("res://src/ui", files)
	assert_true(files.size() >= 60, "expected >= 60 GDScript files under res://src/ui (%d)" % files.size())

	var fn_re := RegEx.new()
	fn_re.compile("^(?:static\\s+)?func\\s+([A-Za-z0-9_]+)\\s*\\(")

	var missing: Array[String] = []
	for path in files:
		var lines: PackedStringArray = FileAccess.get_file_as_string(path).split("\n")
		for i in lines.size():
			var m: RegExMatch = fn_re.search(lines[i])
			if m == null:
				continue
			var fn_name: String = m.get_string(1)
			if fn_name.begins_with("_"):
				continue
			var j: int = i - 1
			while j >= 0 and lines[j].lstrip(" \t").begins_with("@"):
				j -= 1
			if j < 0 or not lines[j].lstrip(" \t").begins_with("##"):
				missing.append("%s:%d %s" % [path, i + 1, fn_name])

	assert_true(missing.is_empty(), "undocumented public functions in src/ui:\n" + "\n".join(missing))


func test_map_screen_and_greybox_have_zero_dao_do_screen_private_accesses() -> void:
	var greybox_files: Array[String] = []
	_collect_gd_files("res://src/ui/greybox", greybox_files)
	assert_true(greybox_files.size() >= 4, "expected MapScreen + 3 extracted helpers under src/ui/greybox")

	var hits: Array[String] = []
	for path in greybox_files:
		var lines: PackedStringArray = FileAccess.get_file_as_string(path).split("\n")
		for i in lines.size():
			var raw: String = lines[i]
			if raw.strip_edges().begins_with("#"):
				continue
			var code: String = raw.split("#")[0]
			if code.contains("_dao_do_screen._"):
				hits.append("%s:%d" % [path, i + 1])

	assert_true(hits.is_empty(), "src/ui/greybox must not access private _dao_do_screen._* fields:\n" + "\n".join(hits))
	assert_true(_SaveCoordScript != null, "MapSaveCoordinator loads cleanly")
	assert_true(_WindowRouterScript != null, "MapWindowRouter loads cleanly")
	assert_true(_ShotHarnessScript != null, "MapShotHarness loads cleanly")


func test_dao_do_screen_predelete_frees_with_zero_orphans_before_and_after_tree_entry() -> void:
	HudReadouts.set_active_loc(TestFixtures.test_loc("en"))
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	# 1. Freed before ever entering the scene tree
	var dds_pre := DaoDoScreen.new()
	assert_true(dds_pre.points_counter_control() != null, "DaoDoScreen exposes points_counter_control()")
	dds_pre.free()

	var orphans_after_pre: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after_pre - orphans_before, 0, "DaoDoScreen freed before entering scene tree leaves 0 orphans")

	# 2. Entered scene tree, built on TAB_DAO_DO, removed & freed synchronously -> 0 orphans
	var dds_post := DaoDoScreen.new()
	add_child(dds_post)
	dds_post.show_view({"points": 3, "open": [], "frontier": []}, DaoDoScreen.TAB_DAO_DO, false)
	remove_child(dds_post)
	dds_post.free()

	var orphans_after_post: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after_post - orphans_before, 0, "DaoDoScreen freed synchronously after entering scene tree leaves 0 orphans")

	# 3. Switched to TAB_SIDE_TREES (detaching search/count/mastery_badge & queue_free-ing old header), then freed -> 0 orphans
	var dds_tab := DaoDoScreen.new()
	add_child(dds_tab)
	dds_tab.show_view({"points": 3, "open": [], "frontier": []}, DaoDoScreen.TAB_DAO_DO, false)
	dds_tab.switch_tab(DaoDoScreen.TAB_SIDE_TREES, true)
	remove_child(dds_tab)
	dds_tab.free()
	await get_tree().process_frame

	var orphans_after_tab: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after_tab - orphans_before, 0, "DaoDoScreen freed after tab switch (detached keepers) leaves 0 orphans")
	HudReadouts.set_active_loc(null)


func test_map_screen_wm_close_followed_by_predelete_guards_double_shutdown_and_zero_orphans() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var ms: Control = _MapScreenScript.new()
	ms._session_shut_down = false
	ms.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_false(ms._session_shut_down, "without a session, _session_shut_down stays false")

	# With an active session, WM_CLOSE_REQUEST shuts down once and sets _session_shut_down = true;
	# subsequent PREDELETE must not call session.shutdown() a second time.
	var ms_src: String = FileAccess.get_file_as_string("res://src/ui/greybox/map_screen.gd")
	var close_idx: int = ms_src.find("elif what == NOTIFICATION_PREDELETE or what == NOTIFICATION_WM_CLOSE_REQUEST:")
	assert_true(close_idx > 0, "MapScreen handles NOTIFICATION_PREDELETE and NOTIFICATION_WM_CLOSE_REQUEST")
	var close_slice: String = ms_src.substr(close_idx, 600)
	assert_true(close_slice.contains("if session != null and not _session_shut_down:"), "MapScreen guards session shutdown with _session_shut_down")
	assert_true(close_slice.contains("_session_shut_down = true"), "MapScreen latches _session_shut_down before calling session.shutdown()")

	ms.free()
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "MapScreen PREDELETE frees all unparented nodes with 0 orphans")


func test_map_screen_preserves_static_save_facade_signatures() -> void:
	var parsed: Dictionary = _MapScreenScript.parse_frontend_block({
		"outliner_pins": ["p1"],
		"focus_baselines": {"cultivate": 5.0},
		"once_per_bottleneck": true,
		"once_per_lifespan": false,
	})
	assert_true(bool(parsed.get("has_pins", false)), "MapScreen.parse_frontend_block delegates cleanly")
	assert_eq(Array(parsed.get("outliner_pins", [])).size(), 1)
	assert_true(bool(parsed.get("once_per_bottleneck", false)))
	assert_eq(_MapScreenScript.disambiguate_slot("My Save", PackedStringArray(["my_save"])), "my_save_2",
		"MapScreen.disambiguate_slot preserves facade behavior")
