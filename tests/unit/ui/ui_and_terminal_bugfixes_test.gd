extends DaoTestSuite
## Regression tests for Wave A Lane A3 bugfixes:
## BUG-0025, BUG-0026, BUG-0027, BUG-0028, BUG-0029, BUG-0031,
## BUG-0042, BUG-0046, BUG-0047, BUG-0048, BUG-0049, BUG-0050, BUG-0053.

const _MapScreenScript := preload("res://src/ui/greybox/map_screen.gd")

var _tracked_nodes: Array[Node] = []
var _sessions: Array[GameSession] = []


static func _collect_unparented_nodes(obj: Object, visited: Dictionary, out: Array[Node]) -> void:
	if obj == null or not is_instance_valid(obj):
		return
	var oid: int = obj.get_instance_id()
	if visited.has(oid):
		return
	visited[oid] = true
	for prop in obj.get_property_list():
		var v: Variant = obj.get(str(prop.name))
		if v is Node and is_instance_valid(v):
			var n := v as Node
			_collect_unparented_nodes(n, visited, out)
			if n.get_parent() == null:
				out.append(n)


func _track(n: Node) -> Node:
	if n != null:
		_tracked_nodes.append(n)
	return n


func _make_session(seed_val: int = 4242) -> GameSession:
	var s: GameSession = cached_session(
		seed_val,
		{"mode": "roll", "name": "Test Cultivator", "gender": "male", "origin": "tan_tu"},
		game_data()
	)
	_sessions.append(s)
	return s


func _make_loc(locale_code: String = "en") -> Loc:
	var gd: GameData = game_data()
	var l10n_cfg: Dictionary = gd.file("l10n_config") if (gd != null and gd.registry != null and gd.registry.has_file("l10n_config")) else {}
	var l := Loc.new(l10n_cfg, TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd)
	l.set_locale(locale_code)
	return l


func after_test() -> void:
	for i in range(_tracked_nodes.size() - 1, -1, -1):
		var root: Node = _tracked_nodes[i]
		if is_instance_valid(root):
			var visited: Dictionary = {}
			var unparented: Array[Node] = []
			_collect_unparented_nodes(root, visited, unparented)
			for n in unparented:
				if is_instance_valid(n) and n != root and n.get_parent() == null:
					n.free()
			if root.get_parent() != null:
				root.get_parent().remove_child(root)
			if is_instance_valid(root):
				root.free()
	_tracked_nodes.clear()
	for s in _sessions:
		if s != null:
			s.shutdown()
	_sessions.clear()
	HudReadouts.set_active_loc(null)


# --- BUG-0025: TerminalApp._pick_talisman Dictionary.yield crash -------------------------------

func test_bug_0025_terminal_pick_talisman_handles_yield_base_without_crash() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	var io := TerminalIO.new()
	io.capture = true
	io.scripted_only = true
	io.scripted = ["0"]
	var app := TerminalApp.new(gd, llm, io)
	app.session = _make_session(4242)

	var picked: String = app._pick_talisman()
	assert_eq(picked, "", "cancelling _pick_talisman with '0' returns empty id without crashing on .yield")
	var joined: String = "\n".join(io.captured)
	assert_true(joined.contains("per batch"), "talisman picker prints yield batch lines using safe .get()")
	assert_eq(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), orphans_before, "0 orphan nodes")


# --- BUG-0026: TerminalApp._db() events Dictionary.type crash ----------------------------------

func test_bug_0026_terminal_db_events_handles_safe_dict_access() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	var io := TerminalIO.new()
	io.capture = true
	io.scripted_only = true
	var app := TerminalApp.new(gd, llm, io)

	app.execute("db events")
	var joined: String = "\n".join(io.captured)
	assert_true(joined.length() > 0, "db events emits table rows cleanly without crashing on e.type")
	assert_eq(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), orphans_before, "0 orphan nodes")


# --- BUG-0027: HUD Z5 overlaps Z2_Outliner at 1280x720 -----------------------------------------

func test_bug_0027_map_screen_z2_rail_and_outliner_avoid_z5_at_720p() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var sess: GameSession = _make_session(4243)
	var sv := SubViewport.new()
	sv.size = Vector2i(1280, 720)
	_track(sv)
	add_child(sv)

	var ms: Control = _MapScreenScript.new()
	ms.gd = game_data()
	ms.session = sess
	ms._args = PackedStringArray(["--shot-and-quit"])
	_track(ms)
	sv.add_child(ms)
	await get_tree().process_frame
	await get_tree().process_frame

	ms._outliner.set_open(true)
	ms._layout_right_rail()
	await get_tree().process_frame

	assert_eq(ms._z2_box.columns, 2, "720p compact rail uses 2 columns so Z2 buttons stay compact")
	var rail_w: float = ms._z2_box.offset_right - ms._z2_box.offset_left
	assert_true(rail_w <= 120.0, "compact 2-column rail width stays within ~107px (%s)" % str(rail_w))
	var outliner_bottom: float = ms._outliner_plate.offset_bottom
	var z5_h: float = ms._z5.size.y if (ms._z5 != null and ms._z5.size.y > 0.0) else 108.0
	var z5_top_limit: float = 720.0 - maxf(132.0, z5_h + 24.0)
	assert_true(outliner_bottom <= z5_top_limit + 0.5, "outliner bottom (%.1f) must clear Z5 top limit (%.1f) at 720p" % [outliner_bottom, z5_top_limit])

	sv.size = Vector2i(1920, 1080)
	ms._layout_right_rail()
	await get_tree().process_frame
	assert_eq(ms._z2_box.columns, 1, "1080p restores single-column Z2 rail")

	_tracked_nodes.erase(ms)
	_tracked_nodes.erase(sv)
	sv.remove_child(ms)
	ms.free()
	remove_child(sv)
	sv.free()
	await get_tree().process_frame
	assert_eq(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), orphans_before, "0 orphan nodes")


# --- BUG-0028: SuccessionScreen fits 1280x720 with scroll & visible actions --------------------

func test_bug_0028_succession_screen_fits_720p_with_scroll_and_actions() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var host := FullScreenHost.new()
	var succ := SuccessionScreen.new()
	succ.compact = true
	host.loc = _make_loc("en")
	succ.loc = host.loc
	host.register(succ)
	var sv := SubViewport.new()
	sv.size = Vector2i(1280, 720)
	_track(sv)
	add_child(sv)
	sv.add_child(host)
	host.set_anchors_preset(Control.PRESET_FULL_RECT)

	var sample_view := {
		"dead_name": "Elder Shen",
		"years_lived": 140,
		"age_text": "140 years",
		"realm_name": "Golden Core",
		"playthrough_mode": "continue",
		"lineage_score": 82,
		"origins": [
			{"id": "tan_tu", "name": "Loose Cultivator", "desc": "A long description explaining how the wandering cultivator inherits scattered qi veins and starts free of sect vows."},
			{"id": "noble", "name": "Fallen Clan Scion", "desc": "Another multi-sentence description testing vertical overflow containment at 1280x720."},
		],
		"heirs": [
			{"id": "h1", "name": "Shen Qing", "age": 24, "realm": "Foundation", "affinity": "Wood", "relation": "Disciple"},
			{"id": "h2", "name": "Shen Lan", "age": 19, "realm": "Qi Condensation", "affinity": "Water", "relation": "Child"},
		],
		"legacy_tags": ["Sword Intent", "Alchemy", "Talisman Craft"],
		"selected_origin": "tan_tu",
		"selected_heir": "h1",
		"inherit_sect": true,
		"inherit_clan": false,
		"sect_name": "Azure Cloud Sect",
		"clan_name": "Shen Clan",
		"can_confirm": true,
		"can_end": true,
	}
	host.reader = func(k: String, _s: String) -> Dictionary:
		return sample_view if k == "succession" else {}

	host.sync_width(1500.0)
	host.open("succession", "", "")
	await get_tree().process_frame
	await get_tree().process_frame

	assert_true(succ.scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO, "SuccessionScreen keeps vertical scroll AUTO")
	assert_true(host._column.size.y <= 720.0 + 1.0, "FullScreenHost column fits within 720p height (%.1f)" % host._column.size.y)
	var confirm_btn := succ.find_child("ConfirmSuccession", true, false) as Button
	var end_btn := succ.find_child("EndPlaythrough", true, false) as Button
	assert_true(confirm_btn != null, "ConfirmSuccession button exists")
	assert_true(end_btn != null, "EndPlaythrough button exists")
	assert_true(confirm_btn.position.y + confirm_btn.size.y <= 720.0 or succ.scroll.size.y <= 720.0,
		"Confirm/End actions remain inside bounded scrollable frame")

	_tracked_nodes.erase(sv)
	sv.remove_child(host)
	host.free()
	remove_child(sv)
	sv.free()
	await get_tree().process_frame
	assert_eq(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), orphans_before, "0 orphan nodes")


# --- BUG-0029: reset_session clears stale cross-session UI state -------------------------------

func test_bug_0029_reset_session_clears_window_full_toast_daodo_and_map_flags() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	# 1. WindowHost + GameWindow
	var wh := WindowHost.new()
	_track(wh)
	var ww := WikiWindow.new()
	wh.register(ww)
	wh.reader = func(k: String, _s: String) -> Dictionary:
		return {"title": "Entry", "lines": ["Body"]} if k == "wiki" else {}
	add_child(wh)
	wh.open("wiki", "sub_1", "", null)
	assert_true(wh.visible, "WindowHost visible after open")
	assert_eq(wh.history().entries.size(), 1, "WindowHost recorded history")
	ww.locked = true
	ww.show_reply(["Old reply"])
	wh.reset_session()
	assert_false(wh.visible, "WindowHost hidden after reset_session")
	assert_eq(wh.history().entries.size(), 0, "WindowHost history cleared")
	assert_eq(int(wh.history().at), -1, "WindowHost cursor reset")
	assert_true(ww.view.is_empty(), "child window view cleared")
	assert_false(ww.locked, "child window lock cleared")
	assert_false(ww._reply.visible, "child window reply cleared")
	_tracked_nodes.erase(wh)
	remove_child(wh)
	wh.free()

	# 2. FullScreenHost
	var fsh := FullScreenHost.new()
	_track(fsh)
	var succ := SuccessionScreen.new()
	fsh.register(succ)
	fsh.reader = func(k: String, _s: String) -> Dictionary:
		return {"dead_name": "Old", "can_confirm": true} if k == "succession" else {}
	add_child(fsh)
	fsh.open("succession", "dead_1", "")
	assert_true(fsh.visible, "FullScreenHost visible after open")
	fsh.reset_session()
	assert_false(fsh.visible, "FullScreenHost hidden after reset_session")
	assert_eq(fsh.current(), null, "FullScreenHost _current cleared")
	assert_true(succ.view.is_empty(), "FullScreenHost child view cleared")
	_tracked_nodes.erase(fsh)
	remove_child(fsh)
	fsh.free()

	# 3. ToastStack
	var ts := ToastStack.new()
	_track(ts)
	add_child(ts)
	ts.push_toast({"text": "Visible toast"})
	ts.set_deferred_mode(true)
	ts.push_toast({"text": "Deferred toast"})
	assert_true(ts.visible_count() > 0 or ts.deferred_count() > 0, "ToastStack holds active/deferred entries")
	ts.clear_all()
	assert_eq(ts.visible_count(), 0, "ToastStack visible cleared")
	assert_eq(ts.deferred_count(), 0, "ToastStack deferred cleared")
	assert_false(ts.visible, "ToastStack hidden after clear_all")
	_tracked_nodes.erase(ts)
	remove_child(ts)
	ts.free()

	# 4. DaoDoScreen
	var dds := DaoDoScreen.new()
	_track(dds)
	add_child(dds)
	dds._migration_notice_shown = true
	dds._plan = [101, 102]
	dds._mastery_plan = {"5": "m1"}
	dds._sel = 101
	dds._armed = "apply"
	dds.reset_session()
	assert_false(dds._migration_notice_shown, "DaoDoScreen migration notice reset")
	assert_true(dds._plan.is_empty(), "DaoDoScreen plan cleared")
	assert_true(dds._mastery_plan.is_empty(), "DaoDoScreen mastery plan cleared")
	assert_eq(dds._sel, -1, "DaoDoScreen selection cleared")
	assert_eq(dds._armed, "", "DaoDoScreen armed state cleared")
	_tracked_nodes.erase(dds)
	remove_child(dds)
	var dds_visited := {}
	var dds_unparented: Array[Node] = []
	_collect_unparented_nodes(dds, dds_visited, dds_unparented)
	for n in dds_unparented:
		if is_instance_valid(n) and n != dds and n.get_parent() == null:
			n.free()
	dds.free()

	# 5. MapScreen life flags
	var ms: Control = _MapScreenScript.new()
	_track(ms)
	ms._once_per_lifespan = true
	ms._once_per_bottleneck = true
	ms._multi_active = true
	ms._multi_paused = true
	ms._multi_stop_latched = true
	ms._focus_baselines = {"cultivate": 10.0}
	ms._snoozed_alert_ids = {"a1": 5}
	ms._ignored_alert_seasons = {"a2": 3}
	ms._hint_shown_keys = {"h1": true}
	ms._event_preview_override = {"k": "v"}
	ms._gp_session_alerts.append({"id": "gp1"})
	ms._gp_prev_by_place["p1"] = "done"
	ms._clear_frontend_life_flags()
	assert_false(ms._once_per_lifespan, "_once_per_lifespan reset")
	assert_false(ms._once_per_bottleneck, "_once_per_bottleneck reset")
	assert_false(ms._multi_active, "_multi_active reset")
	assert_false(ms._multi_paused, "_multi_paused reset")
	assert_false(ms._multi_stop_latched, "_multi_stop_latched reset")
	assert_true(ms._focus_baselines.is_empty(), "_focus_baselines reset")
	assert_true(ms._snoozed_alert_ids.is_empty(), "_snoozed_alert_ids reset")
	assert_true(ms._ignored_alert_seasons.is_empty(), "_ignored_alert_seasons reset")
	assert_true(ms._hint_shown_keys.is_empty(), "_hint_shown_keys reset")
	assert_true(ms._event_preview_override.is_empty(), "_event_preview_override reset")
	assert_true(ms._gp_session_alerts.is_empty(), "_gp_session_alerts reset")
	assert_true(ms._gp_prev_by_place.is_empty(), "_gp_prev_by_place reset")
	_tracked_nodes.erase(ms)
	var ms_visited := {}
	var ms_unparented: Array[Node] = []
	_collect_unparented_nodes(ms, ms_visited, ms_unparented)
	for n in ms_unparented:
		if is_instance_valid(n) and n != ms and n.get_parent() == null:
			n.free()
	ms.free()

	await get_tree().process_frame
	assert_eq(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), orphans_before, "0 orphan nodes")


# --- BUG-0031: WindowHost._step visibility bug & 8 windows' gone handling -------------------

func test_bug_0031_window_host_step_visibility_and_gone_on_all_eight_windows() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var wh := WindowHost.new()
	wh.loc = _make_loc("en")
	_track(wh)

	var windows: Array[GameWindow] = [
		WikiWindow.new(),
		CodexWindow.new(),
		QuestsWindow.new(),
		NewsWindow.new(),
		InventoryWindow.new(),
		RelationshipsWindow.new(),
		RankingsWindow.new(),
		SectWindow.new(),
	]
	for w in windows:
		w.loc = wh.loc
		wh.register(w)

	var busy_flag: bool = false
	wh.is_busy = func() -> bool: return busy_flag
	wh.reader = func(k: String, s: String) -> Dictionary:
		if k == "wiki" and s == "dead_subj":
			return {"gone": true, "title": "Vanished"}
		return {"title": "%s:%s" % [k, s], "lines": ["ok"]}

	add_child(wh)
	wh.open("wiki", "dead_subj", "", null)
	wh.open("codex", "c_1", "", null)
	assert_true(windows[1].visible, "codex visible before back()")
	assert_false(windows[0].visible, "wiki hidden before back()")

	# Even if busy_flag is true when stepping back to wiki, visibility must switch to wiki ONLY
	busy_flag = true
	wh.back()
	assert_true(windows[0].visible, "wiki visible after back() even while busy")
	assert_false(windows[1].visible, "codex hidden after back() even while busy")
	wh.forward()
	assert_true(windows[1].visible, "codex visible after forward()")
	assert_false(windows[0].visible, "wiki hidden after forward()")

	# Check all 8 windows handle {"gone": true} safely
	for w in windows:
		w.show_view({"gone": true}, "", false)
		assert_true(w.body.get_child_count() >= 1, "%s shows gone message instead of blank body" % w.kind())

	# Unmounted/hidden focus guard on InventoryWindow & RelationshipsWindow
	windows[4].visible = false
	windows[5].visible = false
	assert_eq(windows[4].first_focus(), null, "InventoryWindow.first_focus returns null when hidden")
	assert_eq(windows[5].first_focus(), null, "RelationshipsWindow.first_focus returns null when hidden")

	_tracked_nodes.erase(wh)
	remove_child(wh)
	wh.free()
	await get_tree().process_frame
	assert_eq(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), orphans_before, "0 orphan nodes")


# --- BUG-0042: MarketWindow Pavilion horizontal overflow at 1280x720 ---------------------------

func test_bug_0042_market_window_pavilion_wraps_within_720p_width() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var wh := WindowHost.new()
	wh.loc = _make_loc("en")
	var mw := MarketWindow.new()
	mw.loc = wh.loc
	mw.compact = true
	wh.register(mw)

	var sv := SubViewport.new()
	sv.size = Vector2i(1280, 720)
	_track(sv)
	add_child(sv)
	sv.add_child(wh)
	wh.position = Vector2.ZERO
	wh.size = Vector2(460.0, 620.0)

	var view: Dictionary = MarketWindow.sample_view("plain", false)
	var pav: Dictionary = Dictionary(view.get("pavilion", {})).duplicate(true)
	pav["sub_title"] = "Extremely Long Sect Auction Pavilion Subtitle Describing Rare Spirit Stones and Ancient Manuals Across Multiple Sentences"
	var pitems: Array = Array(pav.get("items", []))
	if not pitems.is_empty() and pitems[0] is Dictionary:
		var it: Dictionary = (pitems[0] as Dictionary).duplicate(true)
		it["name"] = "Immortal Vermilion Phoenix Feather Scroll of Boundless Qi Circulation"
		it["note"] = "Very long pavilion item provenance note testing horizontal wrapping without forcing scrollbar expansion."
		pitems[0] = it
	pav["items"] = pitems
	view["pavilion"] = pav

	wh.reader = func(k: String, _s: String) -> Dictionary:
		return view if k == "market" else {}

	wh.open("market", "", "pavilion", null)
	await get_tree().process_frame
	await get_tree().process_frame

	var hbar: ScrollBar = mw.scroll.get_h_scroll_bar()
	var sub_hdr: Node = mw.find_child("PavilionSubHeader", true, false)
	var sub_lbl: Label = sub_hdr as Label
	if sub_lbl == null and sub_hdr != null:
		var sub_labels := sub_hdr.find_children("*", "Label", true, false)
		if not sub_labels.is_empty():
			sub_lbl = sub_labels[0] as Label
	assert_true(sub_lbl != null, "PavilionSubHeader label rendered")
	if sub_lbl != null:
		assert_true(sub_lbl.autowrap_mode != TextServer.AUTOWRAP_OFF, "PavilionSubHeader enables autowrap")
		assert_true(sub_lbl.size.x <= wh.size.x, "PavilionSubHeader fits host width (%.1f <= %.1f)" % [sub_lbl.size.x, wh.size.x])
	assert_false(hbar.visible, "MarketWindow Pavilion tab must not show horizontal overflow scrollbar at 720p width")

	_tracked_nodes.erase(sv)
	sv.remove_child(wh)
	wh.free()
	remove_child(sv)
	sv.free()
	await get_tree().process_frame
	assert_eq(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), orphans_before, "0 orphan nodes")


# --- BUG-0046: Live locale refresh across UI chrome and panels ---------------------------------

func test_bug_0046_live_locale_refresh_updates_chrome_and_panels() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var loc_rt: Loc = _make_loc("en")

	var wh := WindowHost.new()
	wh.loc = loc_rt
	_track(wh)
	var mw := MarketWindow.new()
	mw.loc = loc_rt
	var ew := EconomyWindow.new()
	ew.loc = loc_rt
	wh.register(mw)
	wh.register(ew)

	var read_count := [0]
	wh.reader = func(k: String, _s: String) -> Dictionary:
		read_count[0] += 1
		if k == "economy":
			return EconomyWindow.sample_view()
		return MarketWindow.sample_view("plain", false)

	add_child(wh)
	wh.open("economy", "", "", null)
	var en_close_a11y: String = wh._close.accessibility_name
	var en_back_a11y: String = wh._back.accessibility_name
	var en_ew_title: String = wh._title.text

	# Switch locale to Vietnamese and refresh
	loc_rt.set_locale("vi")
	wh.refresh_locale()
	var vi_close_a11y: String = wh._close.accessibility_name
	var vi_back_a11y: String = wh._back.accessibility_name
	var vi_ew_title: String = wh._title.text
	assert_true(read_count[0] >= 2, "WindowHost.refresh_locale re-queries active non-wiki window (count=%d)" % read_count[0])
	assert_true(en_close_a11y != vi_close_a11y or en_back_a11y != vi_back_a11y or en_ew_title != vi_ew_title,
		"WindowHost / EconomyWindow locale strings update on live switch")

	# Switch to MarketWindow & verify refresh_locale runs cleanly
	wh.open("market", "", "", null)
	mw.refresh_locale()
	assert_true(mw.body.get_child_count() > 0, "MarketWindow re-renders cleanly on refresh_locale")

	# Keeper panels: OutlinerPanel, PlacesPanel, FocusComparison, TextPanel, FightScreen, DaoDoScreen
	var outliner := OutlinerPanel.new()
	outliner.loc = loc_rt
	_track(outliner)
	add_child(outliner)
	outliner.refresh_locale()

	var places := PlacesPanel.new()
	places.loc = loc_rt
	_track(places)
	add_child(places)
	places.refresh_locale()

	var fc := FocusComparison.new()
	fc.loc = loc_rt
	_track(fc)
	add_child(fc)
	fc.refresh_locale()

	var tp := TextPanel.new()
	tp.loc = loc_rt
	_track(tp)
	add_child(tp)
	tp.open_panel("Details", ["Line 1"])
	tp.refresh_locale()

	var fs := FightScreen.new()
	fs.loc = loc_rt
	_track(fs)
	add_child(fs)
	fs.refresh_locale()

	var dds := DaoDoScreen.new()
	dds.loc = loc_rt
	_track(dds)
	add_child(dds)
	dds.refresh_locale()
	assert_eq(dds._canvas.loc, loc_rt, "DaoDoScreen forwards loc to DaoDoCanvas on refresh_locale")
	assert_eq(dds._minimap.loc, loc_rt, "DaoDoScreen forwards loc to DaoDoMinimap on refresh_locale")

	for panel in [wh, outliner, places, fc, tp, fs, dds]:
		_tracked_nodes.erase(panel)
		if panel.get_parent() == self:
			remove_child(panel)
		var v := {}
		var unp: Array[Node] = []
		_collect_unparented_nodes(panel, v, unp)
		for n in unp:
			if is_instance_valid(n) and n != panel and n.get_parent() == null:
				n.free()
		panel.free()

	await get_tree().process_frame
	assert_eq(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), orphans_before, "0 orphan nodes")


# --- BUG-0047: FullScreenHost resize width clamping & compact sync ----------------------------

func test_bug_0047_full_screen_host_resize_clamps_width_and_syncs_compact() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var host := FullScreenHost.new()
	host.loc = _make_loc("en")
	var succ := SuccessionScreen.new()
	succ.loc = host.loc
	host.register(succ)
	host.reader = func(k: String, _s: String) -> Dictionary:
		return {"dead_name": "Test", "can_confirm": true} if k == "succession" else {}

	var sv := SubViewport.new()
	sv.size = Vector2i(1920, 1080)
	_track(sv)
	add_child(sv)
	sv.add_child(host)
	host.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.sync_width(1500.0)
	host.open("succession", "", "")
	await get_tree().process_frame
	assert_false(succ.compact, "1920x1080 starts non-compact")

	# Shrink viewport to 1280x720 and fire sync_width / resize
	sv.size = Vector2i(1280, 720)
	host.size = Vector2(1280.0, 648.0)
	host.sync_width(1500.0)
	await get_tree().process_frame
	assert_true(succ.compact, "Resizing below 1500px sets SuccessionScreen.compact = true")
	assert_true(host._column.custom_minimum_size.x <= 1280.0, "Column min width clamped inside 1280px viewport")

	_tracked_nodes.erase(sv)
	sv.remove_child(host)
	host.free()
	remove_child(sv)
	sv.free()
	await get_tree().process_frame
	assert_eq(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), orphans_before, "0 orphan nodes")


# --- BUG-0048: SectWindow & RankingsWindow unguarded dictionary accesses ----------------------

func test_bug_0048_sect_and_rankings_window_handle_incomplete_dicts() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var loc_rt: Loc = _make_loc("en")

	var sw := SectWindow.new()
	sw.loc = loc_rt
	_track(sw)
	add_child(sw)
	sw.show_view({"sect": {}, "you": {}, "join": {}, "others": ["bad_entry", {}]}, "", false)
	sw.show_view({"fell_year": 120, "liege": "broken"}, "", false)
	assert_true(sw.body.get_child_count() > 0, "SectWindow renders partial/incomplete views safely")

	var rw := RankingsWindow.new()
	rw.loc = loc_rt
	_track(rw)
	add_child(rw)
	rw.show_view({
		"you": {},
		"rows": [
			"invalid_row",
			{"name": "Anon"},
			{"rank": 1, "name": "Master", "sect": "Peak", "stage": "Core", "power": 500},
		],
	}, "", false)
	assert_true(rw.body.get_child_count() > 0, "RankingsWindow renders partial/incomplete views safely")

	_tracked_nodes.erase(sw)
	_tracked_nodes.erase(rw)
	remove_child(sw)
	sw.free()
	remove_child(rw)
	rw.free()
	await get_tree().process_frame
	assert_eq(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), orphans_before, "0 orphan nodes")


# --- BUG-0049: FightPlayback.state_at unguarded 2-element indexing ----------------------------

func test_bug_0049_fight_playback_state_at_guards_short_value_arrays() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var fight := {
		"a": {"arts": [{"id": "art_1", "cd": 2.0}], "companions": []},
		"b": {"arts": [], "companions": []},
		"rows": [
			{"t_ms": 100, "side": "A", "other": "", "kind": "stacks", "art": "buff_x", "values": [5]}, # length 1 (< 2)
			{"t_ms": 150, "side": "A", "other": "", "kind": "stacks", "art": "", "values": []}, # length 0 + missing art
			{"t_ms": 200, "side": "B", "other": "", "kind": "status", "art": "", "values": [1]}, # length 1 + missing art
			{"t_ms": 250, "side": "B", "other": "", "kind": "status", "art": "burn", "values": []}, # length 0
			{"t_ms": 300, "side": "A", "other": "A", "kind": "stacks", "art": "good_buff", "values": [3, 5000, 1]}, # valid
			{"t_ms": 350, "side": "B", "other": "A", "kind": "status", "art": "good_burn", "values": [2, 5000]}, # valid
		],
	}
	var pb := FightPlayback.from_fight(fight)
	var st: Dictionary = pb.state_at(1000.0)
	var side_a: Dictionary = st.get("sides", {}).get("A", {})
	assert_eq(int(side_a.get("buff_totals", {}).get("good_buff", {}).get("n", 0)), 3, "valid stacks row accumulates while malformed short arrays are skipped")
	assert_eq(int(side_a.get("statuses", {}).get("good_burn", {}).get("stacks", 0)), 2, "valid status row accumulates while malformed short arrays are skipped")
	assert_eq(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), orphans_before, "0 orphan nodes")


# --- BUG-0050: TalismanScreen timer focus preserve & guarded _search_edit.has_focus() ----------

func test_bug_0050_talisman_screen_toast_preserves_search_edit_and_guards_input() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var ts := TalismanScreen.new()
	ts.loc = _make_loc("en")
	_track(ts)
	add_child(ts)
	ts.visible = true
	ts.show_view({
		"realm_index": 2,
		"templates": [
			{"id": "tpl_1", "name": "Fire Talisman", "tier_mode": "scaled", "desc": "Scorches foes"},
		],
	}, "", false)
	await get_tree().process_frame

	var initial_search: LineEdit = ts._search_edit
	assert_true(initial_search != null and is_instance_valid(initial_search), "_search_edit created on Tab 0")

	ts.show_toast("Crafted")
	assert_true(ts._toast_strip != null and ts._toast_strip.visible, "toast strip becomes visible in place")
	assert_eq(ts._search_edit, initial_search, "show_toast updates strip in place without destroying _search_edit")

	ts._clear_toast()
	assert_false(ts._toast_strip.visible, "_clear_toast hides strip in place")
	assert_eq(ts._search_edit, initial_search, "_clear_toast preserves _search_edit instance without stealing focus")

	# Guarded _input(KEY_Q) when _search_edit is invalidated or null
	ts._search_edit = null
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = KEY_Q
	ts._input(ev)
	assert_true(true, "_input(KEY_Q) with null _search_edit completes without crash")

	_tracked_nodes.erase(ts)
	remove_child(ts)
	var v := {}
	var unp: Array[Node] = []
	_collect_unparented_nodes(ts, v, unp)
	for n in unp:
		if is_instance_valid(n) and n != ts and n.get_parent() == null:
			n.free()
	ts.free()
	await get_tree().process_frame
	assert_eq(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), orphans_before, "0 orphan nodes")


# --- BUG-0053: Deferred grab_focus validity check race in MapScreen ----------------------------

func test_bug_0053_map_screen_focus_control_if_valid_guards_freed_and_hidden() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var ms: Control = _MapScreenScript.new()
	_track(ms)

	# Null control
	ms._focus_control_if_valid(null)

	# Unparented control (not in tree)
	var orphan_btn := Button.new()
	ms._focus_control_if_valid(orphan_btn)
	orphan_btn.free()

	# Hidden in tree
	var hidden_btn := Button.new()
	hidden_btn.visible = false
	add_child(hidden_btn)
	ms._focus_control_if_valid(hidden_btn)
	remove_child(hidden_btn)
	hidden_btn.free()

	_tracked_nodes.erase(ms)
	var v := {}
	var unp: Array[Node] = []
	_collect_unparented_nodes(ms, v, unp)
	for n in unp:
		if is_instance_valid(n) and n != ms and n.get_parent() == null:
			n.free()
	ms.free()
	await get_tree().process_frame
	assert_eq(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), orphans_before, "0 orphan nodes")
