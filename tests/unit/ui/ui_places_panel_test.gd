extends DaoTestSuite
## PlacesPanel (Rosewood & Brass place browser): zero unresolved route ellipsis strings, quick filter chips
## (All / Seats / Towns / Markets / Natural), diacritic-insensitive search filtering, high-contrast region headers,
## auto-selection on open and filter, compact 720p layout mode, live route updates via set_seasons, and
## travel / details / market / people signals.


static func _sample_rows() -> Array:
	return [
		{
			"id": "p_seat",
			"name": "Bình Thủy Môn",
			"region": "Cô Vụ Đảo",
			"kind": "minor_seat",
			"danger": 1,
			"match": 0.98,
			"holder": "Bình Thủy Môn",
			"people": -1,
			"actions": ["sect", "work"],
			"here": false,
			"seasons": -1.0,
			"seasons_known": false,
			"fee": -1,
		},
		{
			"id": "p_town",
			"name": "Hải Yến Trấn",
			"region": "Cô Vụ Đảo",
			"kind": "town",
			"danger": 1,
			"match": 0.96,
			"holder": "Lạc Hà Tông",
			"people": -1,
			"actions": ["work"],
			"here": false,
			"seasons": -1.0,
			"seasons_known": false,
			"fee": -1,
		},
		{
			"id": "p_here",
			"name": "Tùng Hạ Thị",
			"region": "Tùng Đào",
			"kind": "market",
			"danger": 0,
			"match": 1.02,
			"holder": "Tùng Đào Cung",
			"people": 4,
			"actions": ["market", "people"],
			"here": true,
			"seasons": 0.0,
			"seasons_known": true,
			"fee": -1,
		},
		{
			"id": "p_peak",
			"name": "Thanh Phong Đỉnh",
			"region": "Tùng Đào",
			"kind": "peak",
			"danger": 4,
			"match": 1.15,
			"holder": "",
			"people": -1,
			"actions": ["explore"],
			"has_event": true,
			"here": false,
			"seasons": -1.0,
			"seasons_known": false,
			"fee": -1,
		},
		{
			"id": "p_city_mkt",
			"name": "Triều Âm Thành",
			"region": "Cô Vụ Đảo",
			"kind": "city",
			"danger": 2,
			"match": 0.97,
			"holder": "Lạc Hà Tông",
			"people": -1,
			"actions": ["market", "work"],
			"here": false,
			"seasons": -1.0,
			"seasons_known": false,
			"fee": 50,
		},
	]


func _panel(rows: Array = _sample_rows(), here_actions: Array = ["market", "people"], locked: bool = false, clues: Array = []) -> PlacesPanel:
	var p: PlacesPanel = auto_free(PlacesPanel.new())
	add_child(p)
	p.open_panel("Tùng Hạ Thị", here_actions, locked, rows, clues, null)
	return p


static func _all_label_texts(node: Node) -> Array:
	var out: Array = []
	for l in node.find_children("*", "Label", true, false):
		out.append((l as Label).text)
	return out


func test_zero_unresolved_route_ellipsis_strings_on_open_and_after_route_update() -> void:
	var p := _panel()
	var list_box: Node = p.find_child("PlaceList", true, false)
	var all_text: String = "\n".join(_all_label_texts(list_box))
	assert_false(all_text.contains("· … ·"), "must never render · … · placeholder: " + all_text)
	assert_false(all_text.contains("· ... ·"), "must never render · ... · placeholder: " + all_text)
	assert_false(all_text.contains("…"), "must omit unknown route ellipsis cleanly: " + all_text)
	assert_false(all_text.contains("..."), "must omit ASCII ellipsis route placeholders: " + all_text)
	var route_lbl: Label = p.find_child("RouteLabel", true, false) as Label
	assert_false(route_lbl.text.contains("…"))

	# Compute route with seasons + hops on p_seat and verify clean display.
	p._find("p_seat")["hops"] = 3
	p.set_seasons("p_seat", 1.5)
	var seat_row: Control = p.row_of("p_seat")
	var seat_sub: Label = seat_row.find_child("PlaceSub", true, false) as Label
	assert_true(seat_sub.text.contains("1.5 seasons (3 hops)"), seat_sub.text)
	assert_true(seat_sub.text.contains("Held by Bình Thủy Môn"), seat_sub.text)
	assert_false(seat_sub.text.contains("…"))

	# Compute unreachable route (-1) on p_town and verify clean "No route" display.
	p.set_seasons("p_town", -1.0)
	var town_sub: Label = p.row_of("p_town").find_child("PlaceSub", true, false) as Label
	assert_true(town_sub.text.contains("No route"), town_sub.text)
	assert_eq(p.pending_ids(), ["p_peak", "p_city_mkt"])


func test_filter_chips_filter_all_seats_towns_markets_and_natural() -> void:
	var p := _panel()
	assert_eq(p.active_filter(), "all")
	assert_eq(p.visible_place_ids().size(), 5)

	var seats_btn: Button = p.find_child("Filter_seats", true, false) as Button
	assert_true(seats_btn != null)
	seats_btn.pressed.emit()
	assert_eq(p.active_filter(), "seats")
	assert_eq(p.visible_place_ids(), ["p_seat"])

	var towns_btn: Button = p.find_child("Filter_towns", true, false) as Button
	towns_btn.pressed.emit()
	assert_eq(p.active_filter(), "towns")
	assert_eq(p.visible_place_ids(), ["p_town", "p_city_mkt"])

	var markets_btn: Button = p.find_child("Filter_markets", true, false) as Button
	markets_btn.pressed.emit()
	assert_eq(p.active_filter(), "markets")
	assert_eq(p.visible_place_ids(), ["p_here", "p_city_mkt"])

	var natural_btn: Button = p.find_child("Filter_natural", true, false) as Button
	natural_btn.pressed.emit()
	assert_eq(p.active_filter(), "natural")
	assert_eq(p.visible_place_ids(), ["p_peak"])
	var peak_sub: Label = p.row_of("p_peak").find_child("PlaceSub", true, false) as Label
	assert_true(peak_sub.text.contains("Event"), "event marker shown on line 2: " + peak_sub.text)

	var all_btn: Button = p.find_child("Filter_all", true, false) as Button
	all_btn.pressed.emit()
	assert_eq(p.visible_place_ids().size(), 5)


func test_search_filtering_matches_name_region_and_holder_without_diacritics() -> void:
	var p := _panel()
	var search: LineEdit = p.find_child("SearchInput", true, false) as LineEdit
	assert_true(search != null)

	search.text = "binh thuy"
	search.text_changed.emit(search.text)
	assert_eq(p.visible_place_ids(), ["p_seat"])
	assert_eq(p.selected_place_id(), "p_seat", "auto-selects first visible match when current place is filtered out")

	search.text = "tung dao"
	search.text_changed.emit(search.text)
	assert_eq(p.visible_place_ids(), ["p_here", "p_peak"])
	assert_eq(p.selected_place_id(), "p_here", "prefers current place when visible in search results")

	search.text = "lac ha tong"
	search.text_changed.emit(search.text)
	assert_eq(p.visible_place_ids(), ["p_town", "p_city_mkt"])

	search.text = "does_not_exist_xyz"
	search.text_changed.emit(search.text)
	assert_eq(p.visible_place_ids(), [])
	assert_eq(p.selected_place_id(), "")
	var travel_btn: Button = p.find_child("TravelButton", true, false) as Button
	var details_btn: Button = p.find_child("DetailsButton", true, false) as Button
	assert_true(travel_btn.disabled)
	assert_true(details_btn.disabled)
	assert_true(p.find_child("EmptyLabel", true, false) != null)


static func _wcag_luminance(c: Color) -> float:
	var lin := func(v: float) -> float:
		return v / 12.92 if v <= 0.04045 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * lin.call(c.r) + 0.7152 * lin.call(c.g) + 0.0722 * lin.call(c.b)


func test_region_headers_use_high_contrast_ink_over_recessed_band() -> void:
	var p := _panel()
	var headers: Array = p.find_children("RegionHeader_*", "PanelContainer", true, false)
	assert_eq(headers.size(), 2, "two regions: Tùng Đào (pinned first) and Cô Vụ Đảo")

	var first_hdr: PanelContainer = headers[0] as PanelContainer
	assert_eq(str(first_hdr.get_meta("region_name", "")), "Tùng Đào", "current region pinned first at the top")
	var second_hdr: PanelContainer = headers[1] as PanelContainer
	assert_eq(str(second_hdr.get_meta("region_name", "")), "Cô Vụ Đảo")
	var title_lbl: Label = first_hdr.find_child("RegionTitle", true, false) as Label
	assert_eq(title_lbl.text, "Tùng Đào")
	var fg: Color = title_lbl.get_theme_color("font_color")
	assert_eq(fg, Illustrated.INK, "region header ink must be #2B2118")
	var sb: StyleBoxFlat = first_hdr.get_theme_stylebox("panel") as StyleBoxFlat
	assert_true(sb != null)
	# Verify WCAG AAA contrast between dark ink (#2B2118) and recessed parchment/brass band (>= 7.0:1).
	var l_bg: float = _wcag_luminance(sb.bg_color)
	var l_fg: float = _wcag_luminance(fg)
	var contrast: float = (maxf(l_bg, l_fg) + 0.05) / (minf(l_bg, l_fg) + 0.05)
	assert_true(contrast >= 7.0, "expected WCAG AAA contrast >= 7.0, got %.2f" % contrast)


func test_auto_selects_current_place_on_open_and_first_visible_when_filtered() -> void:
	var p := _panel()
	var travel_btn: Button = p.find_child("TravelButton", true, false) as Button
	var details_btn: Button = p.find_child("DetailsButton", true, false) as Button
	assert_eq(p.selected_place_id(), "p_here", "auto-selects player's current location on open")
	assert_eq(travel_btn.theme_type_variation, &"CommitButton", "Travel here is promoted to CommitButton")
	assert_true(travel_btn.disabled, "Travel here disabled when current location is selected")
	assert_false(details_btn.disabled, "Details works immediately on open")

	# Verify Here pill & Qi/Danger tags on current row.
	var here_row: PanelContainer = p.row_of("p_here") as PanelContainer
	assert_true(here_row.find_child("HerePill", true, false) != null)
	assert_true(here_row.find_child("QiTag", true, false) != null)
	assert_true(here_row.find_child("DangerTag", true, false) != null)
	var selected_sb: StyleBoxFlat = here_row.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(selected_sb.border_color, PlacesPanel.ROW_SELECTED_RIM, "selected row carries antique-brass rim")

	# Filtering to Seats hides current location -> auto-selects first visible seat so Travel & Details work immediately.
	p.set_filter("seats")
	assert_eq(p.selected_place_id(), "p_seat")
	assert_false(travel_btn.disabled, "Travel here immediately enabled on non-here auto-selected place")
	assert_false(details_btn.disabled)

	# Opening with no here row auto-selects the first visible row.
	var no_here_rows: Array = _sample_rows().filter(func(r): return not bool(r.here))
	var p2 := _panel(no_here_rows)
	assert_eq(p2.selected_place_id(), "p_seat")


func test_compact_720p_mode_tightens_spacing_and_preserves_state() -> void:
	var p := _panel()
	assert_false(p.compact)
	var outer: VBoxContainer = p.find_child("PlacesRoot", true, false) as VBoxContainer
	var list_box: VBoxContainer = p.find_child("PlaceList", true, false) as VBoxContainer
	var normal_outer_sep: int = outer.get_theme_constant("separation")
	var normal_list_sep: int = list_box.get_theme_constant("separation")

	p.select_place("p_city_mkt")
	p.compact = true
	assert_true(p.compact)
	assert_true(outer.get_theme_constant("separation") < normal_outer_sep, "compact mode tightens outer separation")
	assert_true(list_box.get_theme_constant("separation") < normal_list_sep, "compact mode tightens card separation")
	assert_eq(p.selected_place_id(), "p_city_mkt", "compact toggle preserves current selection")
	assert_eq(p.visible_place_ids().size(), 5)


func test_travel_details_double_click_enter_and_here_action_signals() -> void:
	var p := _panel()
	var selected_events: Array = []
	var travel_events: Array = []
	var details_events: Array = []
	var action_events: Array = []
	var closed_count: Array = [0]

	p.place_selected.connect(func(id: String): selected_events.append(id))
	p.travel_requested.connect(func(id: String): travel_events.append(id))
	p.details_requested.connect(func(id: String): details_events.append(id))
	p.action_requested.connect(func(k: String): action_events.append(k))
	p.closed.connect(func(): closed_count[0] += 1)

	# select_place emits place_selected and enables Travel here.
	p.select_place("p_city_mkt")
	assert_eq(selected_events, ["p_city_mkt"])
	var travel_btn: Button = p.find_child("TravelButton", true, false) as Button
	var details_btn: Button = p.find_child("DetailsButton", true, false) as Button
	travel_btn.pressed.emit()
	details_btn.pressed.emit()
	assert_eq(travel_events, ["p_city_mkt"])
	assert_eq(details_events, ["p_city_mkt"])

	# Double-click on a row selects it and emits details_requested.
	var dbl := InputEventMouseButton.new()
	dbl.button_index = MOUSE_BUTTON_LEFT
	dbl.pressed = true
	dbl.double_click = true
	p._on_row_gui_input(dbl, "p_seat")
	assert_eq(p.selected_place_id(), "p_seat")
	assert_eq(details_events, ["p_city_mkt", "p_seat"])

	# Enter key on a focused row emits details_requested.
	var enter_ev := InputEventKey.new()
	enter_ev.keycode = KEY_ENTER
	enter_ev.pressed = true
	p._on_row_gui_input(enter_ev, "p_seat")
	assert_eq(details_events, ["p_city_mkt", "p_seat", "p_seat"])

	# Down arrow moves to next visible place and emits place_selected.
	var down_ev := InputEventKey.new()
	down_ev.keycode = KEY_DOWN
	down_ev.pressed = true
	p._on_row_gui_input(down_ev, "p_seat")
	assert_eq(p.selected_place_id(), "p_town")

	# Free actions at current location (Market and People here).
	var mkt_btn: Button = p.find_child("HereAction_market", true, false) as Button
	var ppl_btn: Button = p.find_child("HereAction_people", true, false) as Button
	assert_true(mkt_btn != null)
	assert_true(ppl_btn != null)
	mkt_btn.pressed.emit()
	ppl_btn.pressed.emit()
	assert_eq(action_events, ["market", "people"])
	assert_eq(p.here_name(), "Tùng Hạ Thị")

	# Close emits closed once and hides panel.
	p.close_panel()
	assert_false(p.visible)
	assert_eq(closed_count[0], 1)


func test_locked_here_actions_and_route_card_with_teleport_fee() -> void:
	var p := _panel(_sample_rows(), ["market", "sect", "people"], true, ["Eastern woods: faint qi trace"])
	var mkt_btn: Button = p.find_child("HereAction_market", true, false) as Button
	assert_true(mkt_btn != null)
	assert_true(mkt_btn.text.contains("[Locked]"), mkt_btn.text)
	assert_false(mkt_btn.text.contains("🔒"), "no raw OS lock emoji")
	var clues_card: PanelContainer = p.find_child("CluesCard", true, false) as PanelContainer
	assert_true(clues_card.visible)

	# Selecting a place with unknown route hides RouteCard instead of showing ellipsis.
	p.select_place("p_city_mkt")
	var route_card: PanelContainer = p.find_child("RouteCard", true, false) as PanelContainer
	assert_false(route_card.visible, "RouteCard stays hidden while route is unknown")

	# Once seasons arrive, RouteCard shows clean route + teleport fee.
	p.set_seasons("p_city_mkt", 2.0)
	assert_true(route_card.visible)
	var route_lbl: Label = p.find_child("RouteLabel", true, false) as Label
	assert_true(route_lbl.text.contains("2.0 seasons") and route_lbl.text.contains("50 linh thạch"), route_lbl.text)
	assert_false(route_lbl.text.contains("…"))


func test_current_region_and_here_pinned_first_with_folded_sort_and_zero_scroll_on_open() -> void:
	# Many rows across regions with Vietnamese diacritics (including Đ) so the list overflows vertically.
	var rows: Array = [
		{"id": "p_t1", "name": "Thiên Nhai Trấn", "region": "Thiên Tuyền", "kind": "town", "danger": 1, "match": 1.0, "holder": "Thiên Xu Tông", "people": -1, "actions": ["work"], "here": false, "seasons": -1.0, "seasons_known": false, "fee": -1},
		{"id": "p_dq", "name": "Đạo Quang Thành", "region": "Đạo Quang", "kind": "city", "danger": 2, "match": 1.05, "holder": "Đạo Quang Môn", "people": -1, "actions": ["market"], "here": false, "seasons": -1.0, "seasons_known": false, "fee": -1},
		{"id": "p_dh", "name": "Đậu Khấu Thôn", "region": "Đan Huyệt Châu", "kind": "village", "danger": 1, "match": 1.06, "holder": "Phượng Minh Cung", "people": -1, "actions": [], "here": false, "seasons": -1.0, "seasons_known": false, "fee": -1},
		{"id": "p_dh_a", "name": "Đan Thạch Khoáng", "region": "Đan Huyệt Châu", "kind": "mine", "danger": 2, "match": 1.10, "holder": "Phượng Minh Cung", "people": -1, "actions": ["explore"], "here": false, "seasons": -1.0, "seasons_known": false, "fee": -1},
		{"id": "p_cv", "name": "Bình Thủy Môn", "region": "Cô Vụ Đảo", "kind": "minor_seat", "danger": 1, "match": 0.98, "holder": "Bình Thủy Môn", "people": -1, "actions": ["sect"], "here": false, "seasons": -1.0, "seasons_known": false, "fee": -1},
		{"id": "p_td_a", "name": "An Bình Thôn", "region": "Tùng Đào", "kind": "village", "danger": 1, "match": 0.95, "holder": "Tùng Đào Cung", "people": -1, "actions": [], "here": false, "seasons": -1.0, "seasons_known": false, "fee": -1},
		{"id": "p_here", "name": "Tùng Hạ Thị", "region": "Tùng Đào", "kind": "market", "danger": 0, "match": 1.02, "holder": "Tùng Đào Cung", "people": 4, "actions": ["market", "people"], "here": true, "seasons": 0.0, "seasons_known": true, "fee": -1},
		{"id": "p_td_z", "name": "Thanh Phong Đỉnh", "region": "Tùng Đào", "kind": "peak", "danger": 4, "match": 1.15, "holder": "", "people": -1, "actions": ["explore"], "here": false, "seasons": -1.0, "seasons_known": false, "fee": -1},
	]
	for i in range(25):
		rows.append({
			"id": "p_extra_%02d" % i,
			"name": "Thôn %02d" % i,
			"region": "Thiên Tuyền",
			"kind": "village",
			"danger": 1,
			"match": 1.0,
			"holder": "Thiên Xu Tông",
			"people": -1,
			"actions": [],
			"here": false,
			"seasons": -1.0,
			"seasons_known": false,
			"fee": -1,
		})

	var p: PlacesPanel = auto_free(PlacesPanel.new())
	p.position = Vector2.ZERO
	p.size = Vector2(420, 480)
	add_child(p)
	p.open_panel("Tùng Hạ Thị", ["market", "people"], false, rows, [], null)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame

	# 1. Current region pinned first, remaining regions sorted by WorldDB.fold() (Đ between C and T, not after Z).
	var headers: Array = p.find_children("RegionHeader_*", "PanelContainer", true, false)
	var header_names: Array = headers.map(func(h): return str((h as Node).get_meta("region_name", "")))
	assert_eq(header_names, ["Tùng Đào", "Cô Vụ Đảo", "Đan Huyệt Châu", "Đạo Quang", "Thiên Tuyền"],
		"current region pinned first, other regions in WorldDB.fold() alphabetical order")

	# 2. Player's [Here] place pinned first within its region (ahead of An Bình Thôn & Thanh Phong Đỉnh),
	#    and within Đan Huyệt Châu, folded Vietnamese places sort alphabetically (Đan Thạch Khoáng before Đậu Khấu Thôn).
	var vis_ids: Array = p.visible_place_ids()
	assert_eq(vis_ids[0], "p_here", "[Here] card pinned first inside current region")
	assert_eq(vis_ids[1], "p_td_a", "remaining places in current region sorted alphabetically")
	assert_eq(vis_ids[2], "p_td_z")
	assert_true(vis_ids.find("p_dh_a") < vis_ids.find("p_dh"), "Đan Thạch Khoáng sorts before Đậu Khấu Thôn")

	# 3. ScrollContainer sits cleanly at scroll_vertical == 0 with top region header and [Here] card visible!
	var scroll: ScrollContainer = p.find_child("PlaceScroll", true, false) as ScrollContainer
	assert_true(scroll != null)
	assert_eq(scroll.scroll_vertical, 0, "PlacesPanel must open at scroll_vertical == 0, never scrolled to bottom")
	var top_hdr: Control = headers[0] as Control
	var here_card: Control = p.row_of("p_here")
	assert_true(here_card != null and here_card.visible)
	assert_true(here_card.find_child("HerePill", true, false) != null, "[Here] pill present on top card")
	assert_true(top_hdr.position.y >= 0.0 and top_hdr.position.y < scroll.size.y,
		"top region header sits visibly at top of scroll viewport")
	assert_true(here_card.position.y >= top_hdr.position.y and here_card.position.y + here_card.size.y <= scroll.size.y,
		"[Here] card sits completely visible at the top of PlacesPanel on open")

	# 4. Scrolling down and then switching filter resets scroll_vertical cleanly back to 0.
	scroll.scroll_vertical = 400
	p.set_filter("towns")
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(scroll.scroll_vertical, 0, "filter change resets scroll_vertical cleanly to 0")


func test_places_panel_sort_modes() -> void:
	var panel: PlacesPanel = auto_free(PlacesPanel.new())
	panel.compact = true
	add_child(panel)
	var rows: Array = [
		{"id": "p_here", "name": "Home Village", "region": "South", "kind": "village", "danger": 1, "match": 1.0, "development": 10, "here": true, "seasons": 0.0, "seasons_known": true, "holder": "", "actions": []},
		{"id": "p_far_qi", "name": "Azure Peak", "region": "North", "kind": "peak", "danger": 4, "match": 3.5, "development": 5, "here": false, "seasons": 4.0, "seasons_known": true, "holder": "", "actions": []},
		{"id": "p_city", "name": "Golden Seat", "region": "East", "kind": "great_seat", "danger": 2, "match": 2.1, "development": 95, "here": false, "seasons": 2.0, "seasons_known": true, "holder": "", "actions": []},
		{"id": "p_safe", "name": "Calm Hamlet", "region": "North", "kind": "town", "danger": 0, "match": 1.2, "development": 40, "here": false, "seasons": 1.0, "seasons_known": true, "holder": "", "actions": []},
	]
	panel.open_panel("Home Village", [], false, rows, [], null)
	assert_object(panel.find_child("PlacesSortOption", true, false)).is_not_null()
	assert_eq(panel.sort_mode(), "default")
	assert_eq(panel.visible_place_ids()[0], "p_here", "default mode pins current region and here first")

	panel.set_sort_mode("distance")
	assert_eq(panel.visible_place_ids(), ["p_here", "p_safe", "p_city", "p_far_qi"])

	panel.set_sort_mode("qi")
	assert_eq(panel.visible_place_ids(), ["p_far_qi", "p_city", "p_safe", "p_here"])

	panel.set_sort_mode("development")
	assert_eq(panel.visible_place_ids(), ["p_city", "p_safe", "p_here", "p_far_qi"])

	panel.set_sort_mode("danger")
	assert_eq(panel.visible_place_ids(), ["p_safe", "p_here", "p_city", "p_far_qi"])

	# Async route arrival in distance mode re-sorts deferred while preserving selection
	panel.set_sort_mode("distance")
	panel.select_place("p_far_qi")
	panel.set_seasons("p_far_qi", 0.5)
	await get_tree().process_frame
	assert_eq(panel.visible_place_ids(), ["p_here", "p_far_qi", "p_safe", "p_city"], "set_seasons re-sorts Distance mode")
	assert_eq(panel.selected_place_id(), "p_far_qi", "deferred distance re-sort preserves selection")
