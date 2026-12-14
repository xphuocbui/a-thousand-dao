extends DaoTestSuite
## WindowHost (src/ui/windows/window_host.gd; interaction-patterns.md Side panel with history): browser-like history,
## forward entries dropped on a new open, the reader decides what can open, and actions are forwarded with the kind.


class FakeWindow extends GameWindow:
	var _k: String
	func _init(k: String) -> void:
		super._init()
		_k = k
	func kind() -> String:
		return _k
	func window_title(v: Dictionary) -> String:
		return "T:" + str(v.get("who", ""))
	func _build() -> void:
		section("a", "A")
		line(str(view.get("who", "")))
		section("b", "B")


func _host() -> WindowHost:
	var h: WindowHost = auto_free(WindowHost.new())
	h.register(FakeWindow.new("one"))
	h.register(FakeWindow.new("two"))
	h.reader = func(k: String, sub: String) -> Dictionary: return {} if sub == "missing" else {"who": k + "/" + sub}
	add_child(h)
	return h


func test_back_and_forward_step_through_the_history() -> void:
	var h := _host()
	h.open("one", "x")
	h.open("two", "y")
	assert_eq(h.current_kind(), "two")
	h.back()
	assert_eq(h.current_kind(), "one", "back to the first window")
	assert_eq(h._title.text, "T:one/x", "the title follows the history step")
	h.forward()
	assert_eq(h.current_kind(), "two", "forward again")


func test_opening_after_going_back_drops_the_forward_entries() -> void:
	var h := _host()
	h.open("one", "a")
	h.open("two", "b")
	h.open("one", "c")
	h.back()
	h.back()
	h.open("two", "d")
	var hist: Dictionary = h.history()
	assert_eq(hist.entries.size(), 2, "a, then d: b and c were forward entries")
	assert_eq(str(hist.entries[1].subject), "d")
	assert_true(h._fwd.disabled, "nothing forward")


func test_the_history_keeps_only_history_max_entries() -> void:
	var h := _host()
	h.history_max = 3
	for i in 5:
		h.open("one" if i % 2 == 0 else "two", str(i))
	assert_eq(h.history().entries.size(), 3)
	assert_eq(str(h.history().entries[0].subject), "2", "the oldest fell off")


func test_a_window_the_reader_cannot_read_does_not_open() -> void:
	var h := _host()
	assert_false(h.open("one", "missing"), "an empty view opens nothing")
	assert_false(h.visible)
	var asked: Array = []
	h.unknown_requested.connect(func(k: String, _s: String, _x: String): asked.append(k))
	assert_false(h.open("nope"), "an unknown kind")
	assert_eq(asked, ["nope"], "an unknown kind is handed to the map screen")


func test_actions_come_out_with_the_window_kind() -> void:
	var h := _host()
	h.open("one", "x")
	var got: Array = []
	h.action_requested.connect(func(k: String, a: String, args: Array): got.append([k, a, args]))
	h.current().action_requested.emit("set_slot", ["main", 0, "k", false])
	assert_eq(got, [["one", "set_slot", ["main", 0, "k", false]]])


func test_reopening_the_same_window_updates_its_entry_instead_of_adding_one() -> void:
	var h := _host()
	h.open("one", "x")
	h.open("one", "x", "b")
	assert_eq(h.history().entries.size(), 1)
	assert_eq(str(h.history().entries[0].section), "b")


func test_a_wide_line_in_a_window_body_does_not_widen_the_window() -> void:
	var w: GameWindow = auto_free(GameWindow.new())
	add_child(w)
	var wide := Label.new()
	wide.text = "x"
	wide.custom_minimum_size = Vector2(3000, 0)   # an unwrapped badge or name, as in the --crowded Relationships page
	w.body.add_child(wide)
	assert_true(w.get_combined_minimum_size().x < 3000.0, "the body is clipped at the window's share, not grown past it")


func test_history_buttons_use_carved_rosewood_brass_chrome_matching_close() -> void:
	var h := _host()
	h.open("one", "x")
	assert_true(h._back.disabled and h._fwd.disabled, "both history arrows start disabled on first entry")
	for btn: Button in [h._back, h._fwd, h._close]:
		assert_eq(btn.custom_minimum_size, Vector2(30, 30), "uniform square icon button chrome")
		var normal_sb := btn.get_theme_stylebox(&"normal") as StyleBoxFlat
		var dis_sb := btn.get_theme_stylebox(&"disabled") as StyleBoxFlat
		assert_true(normal_sb != null and dis_sb != null, "explicit carved rosewood/brass styleboxes set")
		assert_eq(normal_sb.bg_color, Color("#2A1A12"), "active chrome fill is carved rosewood")
		assert_eq(normal_sb.border_color, Illustrated.BRASS, "active chrome border is antique brass")
		assert_eq(dis_sb.bg_color, Color("#241710"), "disabled history arrow keeps opaque dark rosewood fill instead of faint pale box")
		assert_true(dis_sb.bg_color.a >= 0.99 and dis_sb.bg_color.get_luminance() < 0.15, "disabled chrome fill is dark opaque rosewood")
		assert_eq(dis_sb.border_color, Illustrated.SEPIA, "disabled chrome border is muted antique brass")
		var dis_fg: Color = btn.get_theme_color(&"font_disabled_color")
		assert_true(dis_fg.get_luminance() > 0.2, "disabled arrow glyph remains crisp on dark rosewood")


func test_full_screen_host_backdrop_covers_y0_behind_z1_with_zero_edge_leaks() -> void:
	var root: Control = auto_free(Control.new())
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var map_stub := ColorRect.new()
	map_stub.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(map_stub)
	var backdrop_host := Control.new()
	backdrop_host.name = "FullBackdropHost"
	backdrop_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(backdrop_host)
	var z1_stub := Control.new()
	z1_stub.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	z1_stub.offset_top = 16.0
	z1_stub.offset_bottom = 72.0
	z1_stub.offset_left = 16.0
	z1_stub.offset_right = -16.0
	root.add_child(z1_stub)
	var host := FullScreenHost.new()
	host.backdrop_parent = backdrop_host
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.offset_top = 92.0
	host.offset_left = 16.0
	host.offset_right = -16.0
	host.offset_bottom = -16.0
	root.add_child(host)
	host.register(FakeWindow.new("abode"))
	host.open_view("abode", {"who": "home"})
	var bg: ColorRect = host.backdrop()
	assert_true(bg != null and bg.visible, "opaque full-viewport backdrop exists and shows when open")
	assert_eq(bg.get_parent(), backdrop_host, "backdrop mounts into explicit injected backdrop_parent")
	assert_eq(bg.color, FullScreenHost.BACKDROP, "backdrop uses opaque #1A0F0A dark rosewood")
	assert_eq(bg.offset_top, 0.0, "backdrop covers y=0 above Z1 top bar")
	assert_eq(bg.offset_left, 0.0, "backdrop covers left edge")
	assert_eq(bg.offset_right, 0.0, "backdrop covers right edge")
	assert_eq(bg.offset_bottom, 0.0, "backdrop covers bottom edge")
	assert_true(backdrop_host.get_index() > map_stub.get_index(), "backdrop sits above the map")
	assert_true(backdrop_host.get_index() < z1_stub.get_index(), "backdrop sits behind Z1 so top bar stays on top and clickable")
	assert_eq(host.offset_top, FullScreenHost.TOP_BAR_BOTTOM, "inner content host stays cleanly below Z1")
	host.close_screen()
	assert_false(bg.visible, "closing full screen hides backdrop")


func test_game_window_scroll_cue_overlay_is_disabled_and_free_of_dark_fade() -> void:
	var w: GameWindow = auto_free(GameWindow.new())
	add_child(w)
	for i in 40:
		w.line("Line %d" % i)
	w._update_scroll_cue()
	assert_false(w.shows_scroll_cue(), "scroll cue stays hidden now that antique-brass scrollbars carry overflow")
	var cue: TextureRect = w.find_child("ScrollCue", true, false) as TextureRect
	assert_true(cue != null and not cue.visible, "ScrollCue node remains safely hidden")
	assert_true(cue.texture == null, "dark 40px gradient texture removed")
	assert_eq(cue.get_child_count(), 0, "white down-triangle chevron removed")
	assert_eq(cue.custom_minimum_size, Vector2.ZERO, "ScrollCue reserves zero height")


func test_game_window_action_button_uses_themed_lock_badge_without_os_emoji() -> void:
	var w: GameWindow = auto_free(GameWindow.new())
	add_child(w)
	w.locked = true
	var b: Button = w.action_button("Confirm", "breakthrough", [], w.body)
	assert_true(b.disabled, "locked action button is disabled")
	assert_eq(b.text, "Confirm", "button text keeps clean label with zero raw OS lock emoji")
	assert_false(b.text.contains("🔒"), "no raw OS lock emoji")
	var badge: PanelContainer = b.get_meta(&"lock_badge") as PanelContainer
	assert_true(badge != null, "themed lock badge pill attached")
	var sb := badge.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_true(sb != null, "lock badge has rosewood/brass StyleBoxFlat")
	assert_eq(sb.bg_color, Color("#2A1A12"), "lock badge background is dark rosewood")
	assert_eq(sb.border_color, Illustrated.BRASS, "lock badge border is antique brass")
	var lbl: Label = badge.find_child("LockLabel", true, false) as Label
	assert_true(lbl != null and lbl.text == "Locked", "lock badge shows crisp themed Locked text")
	assert_eq(lbl.get_theme_color(&"font_color"), Illustrated.BONE, "lock badge text is warm bone")


func test_centre_window_summary_and_event_card_match_rosewood_and_clamp_at_720p() -> void:
	var cw: CentreWindow = auto_free(CentreWindow.new())
	add_child(cw)
	var long_lines: Array = []
	for i in 30:
		long_lines.append("Season chronicle entry %d describing sect affairs across the continent." % i)
	cw.show_summary("The season ends", long_lines)
	var divider: ColorRect = cw.find_child("HeaderDivider", true, false) as ColorRect
	assert_true(divider != null, "1px antique-brass divider below header")
	assert_eq(divider.color, Illustrated.BRASS_DIM, "header divider uses #8A6D3B antique brass")
	assert_eq(divider.custom_minimum_size.y, 1.0, "header divider is 1px")
	var cont: Button = cw.find_child("ContinueButton", true, false) as Button
	assert_true(cont != null, "Continue button exists")
	assert_eq(cont.theme_type_variation, &"CommitButton", "Continue button promoted to CommitButton styling")
	cw.fit_height(720.0)
	var scroll: ScrollContainer = cw.find_child("BodyScroll", true, false) as ScrollContainer
	assert_true(scroll != null, "body sits in a ScrollContainer for antique-brass vertical scrolling")
	assert_eq(scroll.vertical_scroll_mode, ScrollContainer.SCROLL_MODE_AUTO, "vertical scrollbar enabled when long")
	assert_true(scroll.custom_minimum_size.y <= CentreWindow.BODY_MAX_HEIGHT_720, "long summary body clamps cleanly for 720p")

	var picked: Array = []
	cw.option_chosen.connect(func(idx: int): picked.append(idx))
	var ev := {
		"title": "Mountain Ambush",
		"text": "\n".join(long_lines),
		"choices": [
			{"label": "Hold the ridge"},
			{"label": "Parley with the bandits"},
			{"label": "Invoke sect talisman"},
		],
	}
	var odds := [
		{"ok": true, "chance": 0.85, "text": "Combat 85%"},
		{"ok": true, "chance": 0.50, "text": "Sense 14 vs 14"},
		{"ok": false, "chance": -1.0, "reason": "No talisman carried"},
	]
	cw.show_event(ev, odds)
	cw.fit_height(720.0)
	assert_true(scroll.custom_minimum_size.y <= CentreWindow.BODY_MAX_HEIGHT_720, "long event body clamps cleanly for 720p")
	var btn0: Button = cw.find_child("Choice_0", true, false) as Button
	var btn2: Button = cw.find_child("Choice_2", true, false) as Button
	assert_eq(btn0.text, "1) Hold the ridge", "choice button text omits raw whitespace-padded odds")
	assert_true(btn2.disabled, "unavailable choice button is disabled")
	var badge0: PanelContainer = cw.find_child("OddsBadge_0", true, false) as PanelContainer
	var badge1: PanelContainer = cw.find_child("OddsBadge_1", true, false) as PanelContainer
	var badge2: PanelContainer = cw.find_child("OddsBadge_2", true, false) as PanelContainer
	assert_true(badge0 != null and badge1 != null and badge2 != null, "styled odds/status pills created for each choice")
	assert_eq((badge0.find_child("OddsLabel", true, false) as Label).text, "85%", "high odds pill text")
	assert_eq((badge1.find_child("OddsLabel", true, false) as Label).text, "50%", "mid odds pill text")
	assert_eq((badge2.find_child("OddsLabel", true, false) as Label).text, "Unavailable", "disabled choice pill text")
	btn0.pressed.emit()
	assert_eq(picked, [0], "pressing choice button emits option_chosen")


func test_centre_window_summary_replaces_cli_tree_start_hint_with_dao_do_guidance() -> void:
	var cw: CentreWindow = auto_free(CentreWindow.new())
	add_child(cw)
	var lines := [
		"Welcome to Thiên Nguyên.",
		"Đạo Đồ start: Kim Khởi (#1). Before opening a Dao mark you may move it: 'tree start <wood|water>'.",
		"The Đạo Đồ was redrawn: your open Dao marks came back as 3 unspent points. Đạo Đồ start: Hỏa Khởi (#2). Before opening a Dao mark you may move it: 'tree start <earth>'.",
	]
	cw.show_summary("Welcome", lines)
	var body: RichTextLabel = cw.find_child("BodyText", true, false) as RichTextLabel
	assert_true(body != null, "CentreWindow BodyText exists")
	assert_false(body.text.to_lower().contains("tree start"),
		"CLI command 'tree start' must never appear in CentreWindow summary: %s" % body.text)
	assert_true(body.text.contains("Đạo Đồ (D)"),
		"CentreWindow summary provides player-facing Đạo Đồ (D) guidance: %s" % body.text)
	assert_true(body.text.contains("Before opening your first Dao mark, you may switch starting element inside Đạo Đồ (D)."),
		"Exact Rosewood guidance sentence rendered: %s" % body.text)
	assert_true(body.text.contains("Đạo Đồ start: Kim Khởi (#1)."),
		"Existing start node identity prefix is preserved: %s" % body.text)


func test_close_button_has_accessibility_name_and_rosewood_checkbutton_off_contrast() -> void:
	var h := _host()
	assert_eq(h._close.accessibility_name, "Close", "WindowHost close button exposes Close accessibility_name")
	assert_eq(h._back.accessibility_name, "Back", "WindowHost back button exposes Back accessibility_name")
	assert_eq(h._fwd.accessibility_name, "Forward", "WindowHost forward button exposes Forward accessibility_name")

	var gd := GameData.load_from("res://assets/data")
	var t: Theme = RosewoodTheme.build(gd.file("ui_hud").get("theme", {}), {}, "paper").theme
	var cb_norm: StyleBoxFlat = t.get_stylebox(&"normal", &"CheckButton") as StyleBoxFlat
	assert_true(cb_norm != null, "CheckButton has explicit Rosewood StyleBoxFlat normal style")
	assert_eq(cb_norm.border_color, RosewoodTheme.CHECK_OFF_BORDER, "CheckButton off border uses crisp antique brass")
	assert_true(t.has_icon(&"unchecked", &"CheckButton") and t.has_icon(&"checked", &"CheckButton"),
		"CheckButton defines custom unchecked and checked pill switch icons")
	var off_img: Image = t.get_icon(&"unchecked", &"CheckButton").get_image()
	var on_img: Image = t.get_icon(&"checked", &"CheckButton").get_image()
	var off_knob: Color = off_img.get_pixel(10, 9)
	var off_track: Color = off_img.get_pixel(28, 9)
	var off_border: Color = off_img.get_pixel(19, 1)
	assert_eq(off_knob, RosewoodTheme.CHECK_OFF_KNOB, "unchecked pill has distinct warm-bone left knob")
	assert_eq(off_track, RosewoodTheme.CHECK_OFF_TRACK, "unchecked pill has dark recessed right track")
	assert_eq(off_border, RosewoodTheme.CHECK_OFF_BORDER, "unchecked pill has crisp antique-brass rim")
	assert_true(off_knob.get_luminance() - off_track.get_luminance() > 0.5,
		"unchecked left bone knob has strong contrast against dark track")
	assert_eq(on_img.get_pixel(28, 9), RosewoodTheme.CHECK_ON_KNOB, "checked pill moves ivory knob to the right")


func test_idle_back_on_vanished_subject_shows_gone_fallback_without_stale_view() -> void:
	var h := _host()
	var missing: Dictionary = {}
	h.reader = func(k: String, sub: String) -> Dictionary:
		return {} if missing.has(k + "/" + sub) else {"who": k + "/" + sub}
	assert_true(h.open("one", "a"), "open first subject")
	assert_true(h.open("two", "b"), "open second subject")
	missing["one/a"] = true

	h.back()
	assert_eq(h.history().at, 0, "history index steps back to vanished entry")
	assert_eq(h.current_kind(), "one", "current kind follows vanished entry")
	assert_true(h.window("one").visible, "target window becomes visible for gone fallback")
	assert_false(h.window("two").visible, "previous window hides cleanly")
	assert_eq(h.window("one").view, {"gone": true}, "vanished subject renders gone fallback instead of stale data")
	assert_true(h.window("one").locked, "gone fallback locks window actions")
	assert_eq(h._title.text, "T:", "header title reflects gone fallback instead of stale subject")
	assert_true(h._back.disabled and not h._fwd.disabled, "history arrow state stays accurate at index 0")


func test_idle_forward_on_vanished_subject_shows_gone_fallback_without_stale_view() -> void:
	var h := _host()
	var missing: Dictionary = {}
	h.reader = func(k: String, sub: String) -> Dictionary:
		return {} if missing.has(k + "/" + sub) else {"who": k + "/" + sub}
	assert_true(h.open("one", "a"), "open first subject")
	assert_true(h.open("two", "b"), "open second subject")
	h.back()
	assert_eq(h.history().at, 0)
	missing["two/b"] = true

	h.forward()
	assert_eq(h.history().at, 1, "history index steps forward to vanished entry")
	assert_eq(h.current_kind(), "two", "current kind follows vanished forward entry")
	assert_true(h.window("two").visible, "forward window becomes visible for gone fallback")
	assert_false(h.window("one").visible, "previous window hides cleanly")
	assert_eq(h.window("two").view, {"gone": true}, "vanished forward subject renders gone fallback instead of stale data")
	assert_true(h.window("two").locked, "gone fallback locks window actions")
	assert_eq(h._title.text, "T:", "header title reflects gone fallback on forward")
	assert_true(not h._back.disabled and h._fwd.disabled, "history arrow state stays accurate at final index")


func test_busy_back_and_forward_preserve_matching_cache_and_never_show_stale_sibling_subject() -> void:
	# Same window kind, two different subjects: busy Back must NOT leave sibling "one/b" visible while history points to "one/a".
	var h_same := _host()
	var busy_flag: Array[bool] = [false]
	h_same.is_busy = func() -> bool: return busy_flag[0]
	h_same.reader = func(k: String, sub: String) -> Dictionary:
		return {} if busy_flag[0] else {"who": k + "/" + sub}
	assert_true(h_same.open("one", "a"), "open one/a")
	assert_true(h_same.open("one", "b"), "open one/b in same window kind")
	busy_flag[0] = true

	h_same.back()
	assert_eq(h_same.history().at, 0, "busy Back updates history index to one/a")
	assert_eq(h_same.current_kind(), "one", "busy Back keeps kind one")
	assert_true(h_same.window("one").visible, "window one remains visible")
	assert_eq(h_same.window("one").view, {"gone": true}, "stale sibling subject one/b is cleared when history points to one/a")
	assert_eq(h_same._title.text, "T:", "title does not stay stuck on stale sibling T:one/b")
	assert_true(h_same._back.disabled and not h_same._fwd.disabled, "arrows match index 0")

	# Distinct window kinds whose cached views match each history entry: busy Back/Forward preserves matching cache.
	var h_diff := _host()
	var busy_diff: Array[bool] = [false]
	h_diff.is_busy = func() -> bool: return busy_diff[0]
	h_diff.reader = func(k: String, sub: String) -> Dictionary:
		return {} if busy_diff[0] else {"who": k + "/" + sub}
	assert_true(h_diff.open("one", "x"), "open one/x")
	assert_true(h_diff.open("two", "y"), "open two/y")
	busy_diff[0] = true

	h_diff.back()
	assert_eq(h_diff.history().at, 0, "busy Back steps to index 0")
	assert_true(h_diff.window("one").visible and not h_diff.window("two").visible, "visibility switches to matching cached window one")
	assert_eq(h_diff.window("one").view, {"who": "one/x"}, "matching cached view one/x is preserved while busy")
	assert_eq(h_diff._title.text, "T:one/x", "title matches preserved cached view one/x")

	h_diff.forward()
	assert_eq(h_diff.history().at, 1, "busy Forward steps back to index 1")
	assert_true(h_diff.window("two").visible and not h_diff.window("one").visible, "visibility switches to matching cached window two")
	assert_eq(h_diff.window("two").view, {"who": "two/y"}, "matching cached view two/y is preserved while busy")
	assert_eq(h_diff._title.text, "T:two/y", "title matches preserved cached view two/y")


func test_refresh_on_vanished_subject_shows_gone_when_idle_and_keeps_cache_when_busy() -> void:
	var h := _host()
	var busy_flag: Array[bool] = [false]
	var missing: Dictionary = {}
	h.is_busy = func() -> bool: return busy_flag[0]
	h.reader = func(k: String, sub: String) -> Dictionary:
		return {} if (busy_flag[0] or missing.has(k + "/" + sub)) else {"who": k + "/" + sub}
	assert_true(h.open("one", "a"), "open first subject")
	assert_true(h.open("two", "b"), "open second subject")
	missing["two/b"] = true

	# Busy refresh preserves current cached view without clobbering it mid-job.
	busy_flag[0] = true
	h.refresh()
	assert_eq(h.window("two").view, {"who": "two/b"}, "busy refresh keeps current cached view intact")
	assert_eq(h._title.text, "T:two/b", "busy refresh keeps current title")
	assert_eq(h.history().at, 1, "history index unchanged during busy refresh")

	# Idle refresh on vanished subject replaces stale view with gone fallback cleanly.
	busy_flag[0] = false
	h.refresh()
	assert_eq(h.history().at, 1, "history index remains on current entry after idle refresh")
	assert_eq(h.current_kind(), "two", "current kind remains two")
	assert_true(h.window("two").visible and not h.window("one").visible, "window visibility stays accurate")
	assert_eq(h.window("two").view, {"gone": true}, "idle refresh replaces vanished subject with gone fallback")
	assert_true(h.window("two").locked, "idle refresh gone fallback locks window")
	assert_eq(h._title.text, "T:", "header title updates to gone fallback after idle refresh")


