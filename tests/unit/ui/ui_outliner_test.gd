extends DaoTestSuite
## OutlinerPanel and OutlinerPins (design/ux/outliner.md): pinned people with their place and band, "died", the empty
## line, places with "here" or the travel time, collapse, pins per world kept in memory or in the file, the pin limit.


var _test_loc: Loc = null


func before_test() -> void:
	_test_loc = TestFixtures.test_loc("en")
	HudReadouts.set_active_loc(_test_loc)


func after_test() -> void:
	HudReadouts.set_active_loc(null)
	_test_loc = null


func _panel(v: Dictionary) -> OutlinerPanel:
	var o: OutlinerPanel = auto_free(OutlinerPanel.new())
	o.loc = _test_loc
	add_child(o)
	o.show_view(v)
	return o


static func _texts(n: Node) -> String:
	var out: PackedStringArray = []
	for l in n.find_children("*", "Label", true, false):
		out.append((l as Label).text)
	for b in n.find_children("*", "Button", true, false):
		out.append((b as Button).text)
	return "\n".join(out)


func test_a_pinned_person_shows_where_they_are_and_the_band() -> void:
	var o := _panel({"people": [{"id": "p1", "name": "Trần Vân", "alive": true, "place": "Thanh Vân", "travelling": false, "attitude": 18, "band": "warm", "realm": "Trúc Cơ"}],
		"home": {}, "seat": {}, "event": {}})
	assert_eq(o.person_rows(), 1)
	var t: String = _texts(o)
	assert_true(t.contains("Trần Vân") and t.contains("Thanh Vân") and t.to_lower().contains("warm"), "person card shows name, place, and band pill: %s" % t)
	var pin_card: Node = o.find_child("Pin_p1", true, false)
	assert_true(pin_card is VBoxContainer, "person entry is a compact 2-line vertical card")
	var top_line: Node = pin_card.find_child("TopLine", true, false)
	assert_true(top_line is HBoxContainer, "Line 1 groups name, attitude pill, and unpin button horizontally")
	var name_btn := pin_card.find_child("NameButton", true, false) as Button
	assert_true(name_btn != null, "Line 1 has NameButton")
	assert_eq(name_btn.text, "Trần Vân", "Line 1 shows person name cleanly without inline place concatenation")
	assert_eq(name_btn.autowrap_mode, TextServer.AUTOWRAP_OFF, "Line 1 name button stays single-line")
	var place_lbl := pin_card.find_child("PlaceLine", true, false) as Label
	assert_true(place_lbl != null, "Line 2 has dedicated PlaceLine label")
	assert_eq(place_lbl.text, "Thanh Vân", "Line 2 shows full place name")
	assert_false(place_lbl.clip_text, "Line 2 place name never clips/truncates")
	assert_eq(place_lbl.text_overrun_behavior, TextServer.OVERRUN_NO_TRIMMING, "Line 2 place name never trims with ellipsis")
	var unpin := pin_card.find_child("Unpin", true, false) as Button
	assert_true(unpin != null, "Line 1 has Unpin button")
	assert_true(unpin.get_theme_color("font_color").get_luminance() > 0.65, "Unpin × uses bright high-contrast brass")


func test_long_pinned_person_and_home_keep_place_untruncated_and_home_single_line() -> void:
	var o := _panel({
		"people": [{"id": "p1", "name": "Khâu Phục Linh", "alive": true, "place": "Tùng Hạ Thị", "travelling": false, "attitude": 0, "band": "neutral", "realm": "Luyện Khí"}],
		"home": {"id": "h", "name": "Tùng Hạ Thị", "here": true, "seasons": 0.0},
		"seat": {},
		"event": {},
	})
	var pin_card: Node = o.find_child("Pin_p1", true, false)
	var name_btn := pin_card.find_child("NameButton", true, false) as Button
	var place_lbl := pin_card.find_child("PlaceLine", true, false) as Label
	assert_eq(name_btn.text, "Khâu Phục Linh", "Line 1 keeps full person name")
	assert_eq(place_lbl.text, "Tùng Hạ Thị", "Line 2 keeps full Tùng Hạ Thị place name without 2-char truncation")
	assert_false(place_lbl.clip_text, "Tùng Hạ Thị never clips")
	var clicked: Array = []
	o.person_requested.connect(func(id: String): clicked.append(id))
	name_btn.pressed.emit()
	assert_eq(clicked, ["p1"], "clicking person name emits person_requested")
	# Home row stays crisp on 1 horizontal line with 'here' pill.
	var home_btn: Button = null
	for b in o.find_children("*", "Button", true, false):
		if (b as Button).text == "Home: Tùng Hạ Thị":
			home_btn = b as Button
			break
	assert_true(home_btn != null, "Home: Tùng Hạ Thị button present")
	assert_true(home_btn.get_parent() is HBoxContainer, "Home row stays on a single horizontal line with its pill")


func test_hairline_divider_separates_people_and_places() -> void:
	var o := _panel({
		"people": [{"id": "p1", "name": "Khâu Phục Linh", "alive": true, "place": "Tùng Hạ Thị", "travelling": false, "attitude": 0, "band": "neutral", "realm": "Luyện Khí"}],
		"home": {"id": "h", "name": "Tùng Hạ Thị", "here": true, "seasons": 0.0},
		"seat": {},
		"event": {},
	})
	assert_true(o.find_child("SectionDivider", true, false) != null, "hairline divider inserted between PEOPLE and PLACES")


func test_a_dead_pin_says_died() -> void:
	var o := _panel({"people": [{"id": "p2", "name": "Hắc Sát", "alive": false, "place": "", "attitude": 0, "band": "neutral"}], "home": {}, "seat": {}, "event": {}})
	assert_true(_texts(o).contains("† died"))


func test_with_nothing_to_show_the_empty_line_shows() -> void:
	var o := _panel({"people": [], "home": {}, "seat": {}, "event": {}})
	assert_true(_texts(o).contains("Nothing pinned yet"), "a one-line empty state")


func test_places_show_here_or_the_travel_time() -> void:
	var o := _panel({"people": [], "home": {"id": "h", "name": "Tùng Hạ Thị", "here": true, "seasons": 0.0}, "seat": {"id": "s", "name": "Thanh Vân Sơn", "here": false, "seasons": 2.0}, "event": {}})
	var t: String = _texts(o)
	assert_true(t.contains("Home: Tùng Hạ Thị") and t.contains("here") and t.contains("2.0 seasons"), t)


func test_unpin_and_collapse() -> void:
	var o := _panel({"people": [{"id": "p1", "name": "A", "alive": true, "place": "X", "attitude": 0, "band": "neutral"}], "home": {}, "seat": {}, "event": {}})
	var got: Array = []
	o.unpin_requested.connect(func(id: String): got.append(id))
	(o.find_child("Unpin", true, false) as Button).pressed.emit()
	assert_eq(got, ["p1"])
	o.set_open(false)
	assert_false(o.is_open())


func test_pins_are_per_world_and_capped() -> void:
	var pins := OutlinerPins.new("", 2)
	assert_true(pins.pin("7:p0", "a") and pins.pin("7:p0", "b"))
	assert_false(pins.pin("7:p0", "c"), "the limit")
	assert_eq(pins.pins("8:p0"), [], "another world has its own list")
	pins.unpin("7:p0", "a")
	assert_eq(pins.pins("7:p0"), ["b"])


func test_a_save_carries_the_pins_and_a_load_restores_them_adr_0007() -> void:
	var p := OutlinerPins.new("", 3)
	p.pin("w:1", "a")
	p.pin("w:1", "b")
	var block: Dictionary = p.to_save("w:1")
	assert_eq(block, {"outliner_pins": ["a", "b"]})
	p.unpin("w:1", "a")
	p.pin("w:1", "c")
	assert_true(p.from_save("w:1", JSON.parse_string(JSON.stringify(block))), "the block survives the JSON round trip")
	assert_eq(p.pins("w:1"), ["a", "b"], "the pins as they were saved, not as they are now")
	assert_false(p.from_save("w:1", null), "an older save without the block")
	assert_eq(p.pins("w:1"), ["a", "b"], "leaves the pins as they are")
	p.from_save("w:1", {"outliner_pins": ["x", "y", "z", "q", "x"]})
	assert_eq(p.pins("w:1"), ["x", "y", "z"], "capped and without repeats")


func test_pins_persist_in_their_file() -> void:
	var path := "user://test_pins_%d.cfg" % Time.get_ticks_usec()
	OutlinerPins.new(path).pin("7:p0", "a")
	assert_eq(OutlinerPins.new(path).pins("7:p0"), ["a"])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
