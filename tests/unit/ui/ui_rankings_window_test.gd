extends DaoTestSuite
## RankingsWindow (design/ux/rankings.md): the top rows, gap rows, the rows around the player, the player's marked row,
## search across hidden rows, the Realm column on the Vấn Đỉnh Bảng, tabs that open another realm, the off state.

const CFG := {"rankings": {"top_rows": 3, "around": 1}}
const REALMS := ["Luyện Khí", "Trúc Cơ", "Kết Đan", "Nguyên Anh", "Hóa Thần"]


static func _view(n: int = 12, me: int = 8, which: String = "1") -> Dictionary:
	var rows: Array = []
	for i in n:
		rows.append({"rank": i + 1, "id": "p%d" % i, "name": "Người %d" % i if i + 1 != me else "Lâm Phong", "sect": "", "stage": "Trúc Cơ Sơ kỳ",
			"realm": "Trúc Cơ", "rating": 2000.0 - i, "base": 2000.0 - i, "offset": 0.0, "power": 5000 - i * 10, "state": "rated", "n": 3,
			"age": 30.0, "you": i + 1 == me})
	return {"on": true, "which": which, "title": "Trúc Cơ", "total": n, "player_rank": me, "player_realm": 1, "rows": rows,
		"last_batch": {"panels": 4, "queued": 5, "panel_fights": 40, "pair_fights": 12}}


func _window(v: Dictionary = _view()) -> RankingsWindow:
	var w: RankingsWindow = auto_free(RankingsWindow.new())
	w.cfg = CFG
	w.realm_names = REALMS
	add_child(w)
	w.show_view(v, "", false)
	return w


static func _find(root: Node, name: String) -> Node:
	return root.find_child(name, true, false)


func test_top_rows_a_gap_the_rows_around_the_player_and_a_tail_gap() -> void:
	var w := _window()
	for r in [1, 2, 3, 7, 8, 9]:
		assert_true(w.row_of_rank(r) != null, "rank %d shown" % r)
	for r in [4, 6, 10]:
		assert_true(w.row_of_rank(r) == null, "rank %d in a gap" % r)
	assert_true(_find(w, "Gap_4-6") is Button and _find(w, "Gap_10-12") is Button, "the gaps are focusable rows")


func test_the_player_s_row_is_marked_in_words() -> void:
	var w := _window()
	var me: Control = w.row_of_rank(8)
	assert_true(me.accessibility_name.contains("you"), me.accessibility_name)
	assert_true(me.get_parent() is PanelContainer, "framed, not tint alone")


func test_a_gap_shows_its_rows() -> void:
	var w := _window()
	(_find(w, "Gap_4-6") as Button).pressed.emit()
	assert_true(w.row_of_rank(5) != null)


func test_search_finds_rows_hidden_in_a_gap_with_their_true_rank() -> void:
	var w := _window()
	w._search.text = "nguoi 5"
	w._on_search(w._search.text)
	assert_true(w.row_of_rank(6) != null, "Người 5 is rank 6, inside a gap")
	assert_true(w.row_of_rank(1) == null, "only matches")


func test_the_top_list_has_a_realm_column() -> void:
	var w := _window(_view(5, 0, "top"))
	var heads: Array = []
	for l in w.body.find_child("ColumnHead", true, false).get_children():
		heads.append((l as Label).text)
	assert_true(heads.has("Realm"), str(heads))


func test_a_tab_opens_that_realm_s_ranking() -> void:
	var w := _window()
	var got: Array = []
	w.open_requested.connect(func(k: String, sub: String, _s: String): got.append([k, sub]))
	(_find(w, "Tab_top") as Button).pressed.emit()
	assert_eq(got, [["rankings", "top"]])


func test_the_off_state() -> void:
	var w := _window({"on": false, "player_realm": 0})
	var found: bool = false
	for c in w.body.get_children():
		if c is Label and str((c as Label).text).contains("off"):
			found = true
	assert_true(found)


func test_provisional_rows_are_tinted_only_among_rated_ones() -> void:
	var v := _view()
	v.rows[1].state = "provisional"
	var w := _window(v)
	assert_true(w.row_of_rank(2).modulate.a < 1.0, "an estimate among rated rows is tinted")
	assert_eq(w.row_of_rank(1).modulate.a, 1.0)
	var all_prov := _view()
	for r in all_prov.rows:
		if not bool(r.you):
			r.state = "provisional"
	var w2 := _window(all_prov)
	assert_eq(w2.row_of_rank(1).modulate.a, 1.0, "a new world, all provisional: no dim table (the header says so)")


func test_the_change_cell_reads_up_down_held_new_and_none_yet() -> void:
	assert_eq(RankingsWindow.move_text({"move": 3, "has_prev": true}), "▲3")
	assert_eq(RankingsWindow.move_text({"move": -2, "has_prev": true}), "▼2")
	assert_eq(RankingsWindow.move_text({"move": 0, "has_prev": true}), "=")
	assert_eq(RankingsWindow.move_text({"move": 0, "new": true}), "new")
	assert_eq(RankingsWindow.move_text({"move": 0, "has_prev": false}), "—", "before any season's results")
	var v := _view()
	v.rows[0]["move"] = 2
	v.rows[0]["has_prev"] = true
	var w := _window(v)
	assert_true(_find(w, "ColumnHead") != null)
	assert_true(w.row_of_rank(1).accessibility_name.contains("up 2"), "the change is spoken")


func test_podium_spacing_and_framed_off_state() -> void:
	var w := _window()
	var podium: HBoxContainer = _find(w, "Podium") as HBoxContainer
	assert_true(podium != null, "podium shown at 1080p")
	assert_true(podium.get_theme_constant("separation") >= 12, "podium cards have balanced spacing")
	var p1: Control = _find(w, "Podium_1") as Control
	var p2: Control = _find(w, "Podium_2") as Control
	assert_true(p1.custom_minimum_size.y > p2.custom_minimum_size.y, "1st place card stands taller than 2nd")
	var w_off := _window({"on": false, "player_realm": 0})
	assert_true(w_off.body.find_children("*", "PanelContainer", true, false).size() >= 1, "off state shows a framed explanation card")
	assert_true(_find(w_off, "OffEmblem") != null, "off state displays centered brass emblem")
	var hint: Control = _find(w_off, "SettingsHint") as Control
	assert_true(hint != null, "off state shows new-run ratings hint")
	var hint_texts: PackedStringArray = []
	for l in hint.find_children("*", "Label", true, false):
		hint_texts.append((l as Label).text)
	var joined_hint: String = "\n".join(hint_texts)
	assert_true(joined_hint.contains("starting a new run"), joined_hint)
	assert_false(joined_hint.contains("Game Menu → Settings"), "does not point players to a non-existent Settings toggle")


func test_off_state_editorial_hint_and_compact_720p_sizing() -> void:
	var w_off := _window({"on": false, "player_realm": 0})
	var hint: PanelContainer = _find(w_off, "SettingsHint") as PanelContainer
	var hsb: StyleBoxFlat = hint.get_theme_stylebox("panel") as StyleBoxFlat
	assert_true(hsb != null and hsb.border_width_left >= 2 and hsb.border_width_top == 0 and hsb.border_width_right == 0 and hsb.border_width_bottom == 0,
		"SettingsHint uses a left-ruled editorial callout rather than a 4-sided button outline")
	var margin_1080: MarginContainer = _find(w_off, "OffCardMargin") as MarginContainer
	var medal_1080: Control = (_find(w_off, "OffEmblem") as Control).get_child(0) as Control
	assert_eq(margin_1080.get_theme_constant("margin_left"), 44)
	assert_eq(medal_1080.custom_minimum_size, Vector2(72.0, 72.0))
	var w_720: RankingsWindow = auto_free(RankingsWindow.new())
	w_720.cfg = CFG
	w_720.realm_names = REALMS
	w_720.compact = true
	add_child(w_720)
	w_720.show_view({"on": false, "player_realm": 0}, "", false)
	var margin_720: MarginContainer = _find(w_720, "OffCardMargin") as MarginContainer
	var medal_720: Control = (_find(w_720, "OffEmblem") as Control).get_child(0) as Control
	assert_true(margin_720.get_theme_constant("margin_left") < margin_1080.get_theme_constant("margin_left"), "compact 720p uses tighter side margins")
	assert_eq(medal_720.custom_minimum_size, Vector2(56.0, 56.0), "compact 720p scales down off-state emblem")


func test_active_ranking_column_alignment_compact_sizing_and_player_frame() -> void:
	var w := _window()
	var head: HBoxContainer = _find(w, "ColumnHead") as HBoxContainer
	var row1: HBoxContainer = w.row_of_rank(1) as HBoxContainer
	assert_eq(head.get_theme_constant("separation"), 8)
	assert_eq(row1.get_theme_constant("separation"), 8)
	assert_eq((head.get_child(1) as Control).custom_minimum_size.x, 36.0, "medallion header aligns with 36px medallion")
	var me_frame: PanelContainer = w.row_of_rank(8).get_parent() as PanelContainer
	assert_true(me_frame.theme_type_variation != &"BoardPanel", "player row uses clean brass highlight frame instead of heavy window BoardPanel")
	var fsb: StyleBoxFlat = me_frame.get_theme_stylebox("panel") as StyleBoxFlat
	assert_true(fsb != null and fsb.border_color == Illustrated.BRASS and fsb.expand_margin_left > 0.0,
		"player row brass frame expands outward to preserve column alignment")
	var w_720: RankingsWindow = auto_free(RankingsWindow.new())
	w_720.cfg = CFG
	w_720.realm_names = REALMS
	w_720.compact = true
	add_child(w_720)
	w_720.show_view(_view(), "", false)
	assert_true(_find(w_720, "Podium") == null, "podium omitted in compact 720p")
	assert_true(_find(w_720, "RealmPick") is OptionButton, "compact 720p folds realm tabs into dropdown")
	var head_720: HBoxContainer = _find(w_720, "ColumnHead") as HBoxContainer
	var row1_720: HBoxContainer = w_720.row_of_rank(1) as HBoxContainer
	assert_eq(head_720.get_theme_constant("separation"), 6)
	assert_eq(row1_720.get_theme_constant("separation"), 6)
	assert_eq((head_720.get_child(1) as Control).custom_minimum_size.x, 30.0, "compact medallion column uses 30px")
	var jump_720: Button = _find(w_720, "JumpToMe") as Button
	assert_eq(w_720._search.custom_minimum_size.y, jump_720.custom_minimum_size.y, "search and JumpToMe share height in compact mode")


func test_stage_column_fits_full_vietnamese_stage_on_one_line_at_1080p_and_720p() -> void:
	var base_font: Font = load("res://assets/fonts/literata/literata_vf.ttf") as Font
	var body_font: Font = RosewoodTheme.variation(base_font, 400, true)
	var loc_vi: Loc = TestFixtures.test_loc("vi", game_data())
	var stage_text: String = "Luyện Khí Đại viên mãn"
	var needed_w: float = body_font.get_string_size(stage_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var v := _view()
	v.rows[0].stage = stage_text
	var w_1080: RankingsWindow = auto_free(RankingsWindow.new())
	w_1080.cfg = CFG
	w_1080.realm_names = REALMS
	w_1080.loc = loc_vi
	add_child(w_1080)
	w_1080.show_view(v, "", false)
	var head_1080: HBoxContainer = _find(w_1080, "ColumnHead") as HBoxContainer
	var stage_head_1080: Label = head_1080.get_child(4) as Label
	var stage_cell_1080: Label = w_1080.row_of_rank(1).get_child(4) as Label
	assert_eq(stage_head_1080.text, "Giai đoạn")
	assert_eq(stage_cell_1080.text, stage_text)
	assert_true(stage_head_1080.custom_minimum_size.x >= needed_w,
		"1080p Stage width (%.1f) fits '%s' (%.1f px) on one line" % [stage_head_1080.custom_minimum_size.x, stage_text, needed_w])
	assert_eq(stage_cell_1080.custom_minimum_size.x, stage_head_1080.custom_minimum_size.x, "1080p Stage cell matches header")
	var w_720: RankingsWindow = auto_free(RankingsWindow.new())
	w_720.cfg = CFG
	w_720.realm_names = REALMS
	w_720.loc = loc_vi
	w_720.compact = true
	add_child(w_720)
	w_720.show_view(v, "", false)
	var head_720: HBoxContainer = _find(w_720, "ColumnHead") as HBoxContainer
	var stage_head_720: Label = head_720.get_child(3) as Label
	var stage_cell_720: Label = w_720.row_of_rank(1).get_child(3) as Label
	assert_eq(stage_head_720.text, "Giai đoạn")
	assert_eq(stage_cell_720.text, stage_text)
	assert_true(stage_head_720.custom_minimum_size.x >= needed_w,
		"720p Stage width (%.1f) fits '%s' (%.1f px) on one line" % [stage_head_720.custom_minimum_size.x, stage_text, needed_w])
	assert_eq(stage_cell_720.custom_minimum_size.x, stage_head_720.custom_minimum_size.x, "720p Stage cell matches header")


func test_selected_realm_tab_has_2px_antique_brass_highlight_border() -> void:
	var w := _window(_view(12, 8, "1"))
	var active_tab: Button = _find(w, "Tab_1") as Button
	var idle_tab: Button = _find(w, "Tab_0") as Button
	assert_true(active_tab != null and active_tab.button_pressed, "selected realm tab is pressed")
	assert_true(idle_tab != null and not idle_tab.button_pressed, "unselected realm tab is unpressed")
	for st in [&"normal", &"pressed"]:
		var sb: StyleBoxFlat = active_tab.get_theme_stylebox(st) as StyleBoxFlat
		assert_true(sb != null and sb.border_color == Illustrated.BRASS and sb.border_width_left == 2 and sb.border_width_top == 2 and sb.border_width_right == 2 and sb.border_width_bottom == 2,
			"selected realm tab '%s' stylebox has 2px antique-brass (#C9A25A) border" % str(st))
	var idle_sb: StyleBoxFlat = idle_tab.get_theme_stylebox(&"normal") as StyleBoxFlat
	assert_true(idle_sb != null and idle_sb.border_width_left == 1 and idle_sb.border_color != Illustrated.BRASS,
		"unselected realm tab keeps subtle 1px muted brass border")
	var w_top := _window(_view(5, 0, "top"))
	var top_sb: StyleBoxFlat = (_find(w_top, "Tab_top") as Button).get_theme_stylebox(&"pressed") as StyleBoxFlat
	assert_true(top_sb != null and top_sb.border_color == Illustrated.BRASS and top_sb.border_width_left == 2,
		"Vấn Đỉnh Bảng tab highlights with 2px antique-brass border when selected")


func test_sect_column_fits_phuong_minh_cung_on_one_line_at_1080p() -> void:
	var base_font: Font = load("res://assets/fonts/literata/literata_vf.ttf") as Font
	var body_font: Font = RosewoodTheme.variation(base_font, 400, true)
	var sect_text: String = "Phượng Minh Cung"
	var needed_w: float = body_font.get_string_size(sect_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var v := _view()
	v.rows[0].sect = sect_text
	var w_1080 := _window(v)
	var head_1080: HBoxContainer = _find(w_1080, "ColumnHead") as HBoxContainer
	var sect_head: Label = head_1080.get_child(3) as Label
	var sect_cell: Label = w_1080.row_of_rank(1).get_child(3) as Label
	assert_eq(sect_head.text, "Sect")
	assert_eq(sect_cell.text, sect_text)
	assert_true(sect_head.custom_minimum_size.x >= needed_w,
		"1080p Sect width (%.1f) fits '%s' (%.1f px) on one line" % [sect_head.custom_minimum_size.x, sect_text, needed_w])
	assert_eq(sect_cell.custom_minimum_size.x, sect_head.custom_minimum_size.x, "1080p Sect cell matches header")
	var cw: Dictionary = w_1080._col_widths()
	var fixed_top: int = int(cw.rank) + int(cw.medal) + int(cw.sect) + int(cw.realm) + int(cw.stage) + int(cw.power) + int(cw.change) + int(cw.fights) + int(cw.sep) * 8
	assert_true(1110 - fixed_top >= 240, "even Vấn Đỉnh Bảng leaves >= 240px for Name (remaining %d px)" % (1110 - fixed_top))


static func _header_text(hdr_node: Control) -> String:
	var lines: PackedStringArray = []
	for l in hdr_node.find_children("*", "Label", true, false):
		lines.append((l as Label).text)
	for rt in hdr_node.find_children("*", "RichTextLabel", true, false):
		lines.append((rt as RichTextLabel).get_parsed_text())
	return "\n".join(lines)


func test_wrapped_numeric_headers_bind_with_nbsp_and_option_popups_are_bounded() -> void:
	var w := _window()
	var hdr: String = _header_text(w.header)
	assert_true(hdr.contains("power\u00a0"), "Rankings header binds power + number with NBSP: %s" % hdr)
	assert_true(hdr.contains("4\u00a0of\u00a05"), "Rankings batch header binds panel counts with NBSP: %s" % hdr)
	assert_true(hdr.contains("52\u00a0fights"), "Rankings batch header binds fight count with NBSP: %s" % hdr)

	var w_720: RankingsWindow = auto_free(RankingsWindow.new())
	w_720.cfg = CFG
	w_720.realm_names = REALMS
	w_720.compact = true
	add_child(w_720)
	w_720.show_view(_view(), "", false)
	var realm_pick: OptionButton = _find(w_720, "RealmPick") as OptionButton
	assert_true(realm_pick != null, "compact Rankings has RealmPick OptionButton")
	assert_eq(realm_pick.get_popup().max_size, Vector2i(360, 320), "RealmPick popup enforces Vector2i(360, 320) max_size")

	var ab: AbodeScreen = auto_free(AbodeScreen.new())
	add_child(ab)
	var av: Dictionary = AbodeScreen.sample_view()
	av["pending"] = 4
	ab.show_view(av, "", false)
	var ab_txt: String = _header_text(ab.header)
	assert_true(ab_txt.contains("Grade\u00a03"), "Abode header binds Grade + number with NBSP: %s" % ab_txt)
	assert_true(ab_txt.contains("3\u00a0of\u00a03\u00a0slots"), "Abode header binds slots with NBSP: %s" % ab_txt)
	assert_true(ab_txt.contains("upkeep\u00a040"), "Abode header binds upkeep with NBSP: %s" % ab_txt)
	assert_true(ab_txt.contains("grade\u00a04"), "Abode header binds pending grade with NBSP: %s" % ab_txt)

	var rw: RelationshipsWindow = auto_free(RelationshipsWindow.new())
	add_child(rw)
	rw.show_view({"held": 0, "cap": 16, "soft_used": 0, "soft_limit": 10, "room": 10, "ties": [], "met": []}, "", false)
	var sort_opt: OptionButton = _find(rw, "Sort") as OptionButton
	assert_true(sort_opt != null, "RelationshipsWindow has Sort OptionButton")
	assert_eq(sort_opt.get_popup().max_size, Vector2i(360, 320), "Relationships Sort popup enforces Vector2i(360, 320) max_size")


func test_live_rankings_rows_and_window_medallions_have_zero_placeholders() -> void:
	var gd_on: GameData = TestFixtures.small_game_data(true, 240, 120)
	var s: GameSession = track_session(TestFixtures.cached_session(
		5151,
		{"mode": "roll", "name": "Đọc Thử", "gender": "male", "origin": "tan_tu"},
		gd_on
	))
	var which_list: Array = []
	for i in s.gd.realms().size():
		which_list.append(str(i))
	which_list.append("top")
	var total_rows_checked: int = 0
	var missing_portraits: Array[String] = []
	for w_key in which_list:
		var v: Dictionary = GameQuery.rankings(s, w_key)
		assert_true(bool(v.get("on", false)), "ratings enabled for board '%s'" % w_key)
		var rows: Array = Array(v.get("rows", []))
		for raw_r in rows:
			if not (raw_r is Dictionary):
				continue
			var r: Dictionary = raw_r as Dictionary
			total_rows_checked += 1
			var pdict: Dictionary = Dictionary(r.get("portrait", {}))
			if pdict.is_empty() or PortraitPicker.texture_for(pdict) == null:
				missing_portraits.append("%s:%s(%s)" % [w_key, str(r.get("id", "")), str(r.get("name", ""))])
	assert_true(total_rows_checked > 0, "checked live rankings rows across realms + top")
	assert_eq(missing_portraits, [], "every live GameQuery.rankings() row resolves a painted portrait (%d missing)" % missing_portraits.size())

	var realm_v: Dictionary = GameQuery.rankings(s, str(s.player.realm_index))
	for is_cmp in [false, true]:
		var w: RankingsWindow = auto_free(RankingsWindow.new())
		w.cfg = CFG
		w.realm_names = s.gd.realms().map(func(r): return str(r.get("name", "")))
		w.compact = is_cmp
		add_child(w)
		w.show_view(realm_v, "", false)
		var ph_hits: Array[String] = []
		var medal_cnt: int = 0
		for node in w.body.find_children("*", "TextureRect", true, false):
			var tr := node as TextureRect
			medal_cnt += 1
			if bool(tr.get_meta("placeholder", false)):
				ph_hits.append(tr.name + ":meta")
			var tip: Variant = tr.get_meta(TooltipLayer.META, "")
			if str(tip).contains("PLACEHOLDER"):
				ph_hits.append(tr.name + ":" + str(tip))
		assert_true(medal_cnt >= 3, "RankingsWindow rendered portrait medallions (compact=%s, count=%d)" % [str(is_cmp), medal_cnt])
		assert_eq(ph_hits, [], "RankingsWindow has 0 PLACEHOLDER portrait medallions (compact=%s)" % str(is_cmp))
		var live_podium_frames: Array[Node] = w.body.find_children("PodiumPortraitFrame", "PanelContainer", true, false)
		var live_row_frames: Array[Node] = w.body.find_children("RowPortraitFrame", "PanelContainer", true, false)
		var live_row_medals: Array[Node] = w.body.find_children("RowPortraitMedallion", "TextureRect", true, false)
		assert_eq(live_row_frames.size(), 0, "table rows use circular medallions instead of 6-node RowPortraitFrame (compact=%s)" % str(is_cmp))
		assert_true(live_row_medals.size() >= 1, "live RankingsWindow renders RowPortraitMedallion controls (compact=%s)" % str(is_cmp))
		for pf_node in live_podium_frames:
			assert_eq(int(pf_node.get_meta("realm_frame_index", -1)), s.player.realm_index,
				"live PodiumPortraitFrame realm_frame_index matches player's realm board (compact=%s)" % str(is_cmp))
		for med_node in live_row_medals:
			assert_eq(int(med_node.get_meta("realm_ring_index", -1)), s.player.realm_index,
				"live RowPortraitMedallion realm_ring_index matches player's realm board (compact=%s)" % str(is_cmp))
	s.shutdown()


func test_podium_and_row_portrait_frames_match_cultivator_realm() -> void:
	var top_rows: Array = [
		{"rank": 1, "id": "t1", "name": "Thái Thanh", "sect": "Côn Lôn", "stage": "Hóa Thần Hậu kỳ",
			"realm": "Hóa Thần", "realm_index": 4, "rating": 5200.0, "base": 5200.0, "offset": 0.0,
			"power": 9800, "state": "rated", "n": 9, "age": 480.0, "you": false},
		{"rank": 2, "id": "t2", "name": "Hàn Lập", "sect": "Lạc Vân Tông", "stage": "Nguyên Anh Đỉnh phong",
			"realm": "Nguyên Anh", "realm_index": 3, "rating": 4850.0, "base": 4850.0, "offset": 0.0,
			"power": 8400, "state": "rated", "n": 7, "age": 260.0, "you": false},
		{"rank": 3, "id": "t3", "name": "Nam Cung", "sect": "Yểm Nguyệt Tông", "stage": "Hóa Thần Sơ kỳ",
			"realm": "Hóa Thần", "realm_index": 4, "rating": 4700.0, "base": 4700.0, "offset": 0.0,
			"power": 8100, "state": "rated", "n": 6, "age": 410.0, "you": false},
		{"rank": 4, "id": "t4", "name": "Lâm Phong", "sect": "", "stage": "Nguyên Anh Sơ kỳ",
			"realm": "Nguyên Anh", "realm_index": 3, "rating": 4100.0, "base": 4100.0, "offset": 0.0,
			"power": 7200, "state": "rated", "n": 5, "age": 180.0, "you": true},
	]
	var top_v: Dictionary = {
		"on": true, "which": "top", "title": "Vấn Đỉnh Bảng", "total": 4, "player_rank": 4, "player_realm": 3,
		"rows": top_rows, "last_batch": {"panels": 2, "queued": 2, "panel_fights": 12, "pair_fights": 4}
	}
	var expected_realms: Array[int] = [4, 3, 4, 3]
	for is_cmp in [false, true]:
		var w: RankingsWindow = auto_free(RankingsWindow.new())
		w.cfg = CFG
		w.realm_names = REALMS
		w.compact = is_cmp
		add_child(w)
		w.show_view(top_v, "", false)
		var card_prefix: String = "TopThreeCard_" if is_cmp else "Podium_"
		var exp_pod_px: float = 44.0 if is_cmp else 52.0
		var exp_pod_sz := Vector2(exp_pod_px, roundf(exp_pod_px * 1.22))
		var exp_row_px: float = 30.0 if is_cmp else 36.0
		var exp_row_sz := Vector2(exp_row_px, exp_row_px)
		for i in 3:
			var card: Control = _find(w, "%s%d" % [card_prefix, i + 1]) as Control
			assert_true(card != null, "podium card %d exists (compact=%s)" % [i + 1, str(is_cmp)])
			assert_eq(card.focus_mode, Control.FOCUS_ALL, "podium card %d is keyboard-focusable (compact=%s)" % [i + 1, str(is_cmp)])
			var pf: PanelContainer = card.find_child("PodiumPortraitFrame", true, false) as PanelContainer
			assert_true(pf != null, "podium card %d has PodiumPortraitFrame (compact=%s)" % [i + 1, str(is_cmp)])
			assert_eq(pf.custom_minimum_size, exp_pod_sz, "PodiumPortraitFrame matches 3:4 size (compact=%s)" % str(is_cmp))
			assert_eq(int(pf.get_meta("realm_frame_index", -1)), expected_realms[i],
				"PodiumPortraitFrame #%d realm_frame_index matches cultivator realm (compact=%s)" % [i + 1, str(is_cmp)])
			var ov: TextureRect = pf.get_node_or_null("PortraitHeroFrameOverlay") as TextureRect
			assert_true(ov != null and ov.visible, "PodiumPortraitFrame #%d attaches visible realm overlay" % (i + 1))
		for i in 4:
			var row_ctl: Control = w.row_of_rank(i + 1)
			assert_true(row_ctl != null, "row %d shown (compact=%s)" % [i + 1, str(is_cmp)])
			var med: TextureRect = row_ctl.get_child(1) as TextureRect
			assert_true(med != null and med.name == "RowPortraitMedallion",
				"row %d child 1 is RowPortraitMedallion (compact=%s)" % [i + 1, str(is_cmp)])
			assert_eq(med.custom_minimum_size, exp_row_sz, "RowPortraitMedallion matches square medal size (compact=%s)" % str(is_cmp))
			assert_eq(int(med.get_meta("realm_ring_index", -1)), expected_realms[i],
				"RowPortraitMedallion #%d realm_ring_index matches cultivator realm (compact=%s)" % [i + 1, str(is_cmp)])
			assert_eq(row_ctl.find_children("RowPortraitFrame", "PanelContainer", true, false).size(), 0,
				"row %d does not nest 6-node RowPortraitFrame (compact=%s)" % [i + 1, str(is_cmp)])

	var fallback_rows: Array = []
	for i in 3:
		fallback_rows.append({
			"rank": i + 1, "id": "f%d" % i, "name": "Tán Tu %d" % i, "sect": "", "stage": "Sơ kỳ",
			"realm": "", "rating": 3000.0 - i, "base": 3000.0 - i, "offset": 0.0,
			"power": 6000 - i * 10, "state": "rated", "n": 3, "age": 90.0, "you": i == 0
		})
	var fallback_w := _window({
		"on": true, "which": "2", "title": "Kết Đan", "total": 3, "player_rank": 1, "player_realm": 2,
		"rows": fallback_rows, "last_batch": {"panels": 1, "queued": 1, "panel_fights": 6, "pair_fights": 2}
	})
	var fb_pf: PanelContainer = (_find(fallback_w, "Podium_1") as Control).find_child("PodiumPortraitFrame", true, false) as PanelContainer
	var fb_med: TextureRect = fallback_w.row_of_rank(1).get_child(1) as TextureRect
	assert_eq(int(fb_pf.get_meta("realm_frame_index", -1)), 2, "PodiumPortraitFrame falls back to view.which realm index")
	assert_eq(int(fb_med.get_meta("realm_ring_index", -1)), 2, "RowPortraitMedallion falls back to view.which realm index")


func test_compact_top_720p_no_realm_col_stale_power_podium_dedupe_jump_and_pagination() -> void:
	var rows: Array = []
	for i in 75:
		var rk: int = i + 1
		var is_ht: bool = (rk % 2 == 1)
		var is_me: bool = (rk == 55)
		var rname: String = (
			"Thái Thanh Đạo Tổ Trường Sinh Chân Quân" if rk == 1 else
			("Nam Cung Uyển Đạo Quân Băng Tuyết Tiên Tử" if rk == 2 else
			("Hàn Lập Đạo Hữu Thanh Trúc Phong Vân" if rk == 3 else
			("Lâm Phong Đạo Nhân" if is_me else "Đạo Tu Sĩ Thứ %d" % rk)))
		)
		var pwr: float = (
			15300000.0 if rk == 1 else
			(11900000.0 if rk == 2 else
			(331000.0 if rk == 3 else (42500.0 if is_me else float(250000 - rk * 1000))))
		)
		rows.append({
			"rank": rk,
			"id": "me_55" if is_me else "top_%d" % rk,
			"name": rname,
			"sect": "Côn Lôn Tiên Tông" if is_ht else "Lạc Vân Tông",
			"stage": "Hóa Thần Trung kỳ" if is_ht else "Nguyên Anh Đại viên mãn",
			"realm": "Hóa Thần" if is_ht else "Nguyên Anh",
			"realm_index": 4 if is_ht else 3,
			"rating": 6000.0 - float(rk) * 10.0,
			"base": 5900.0 - float(rk) * 10.0,
			"offset": 100.0,
			"power": pwr,
			"state": "stale" if rk == 2 else "rated",
			"move": 3 if rk == 1 else (-1 if rk == 3 else 0),
			"has_prev": rk != 2,
			"new": rk == 2,
			"n": 12 if rk == 1 else 6,
			"age": 420.0 if is_ht else 210.0,
			"you": is_me,
		})
	var top_v: Dictionary = {
		"on": true,
		"which": "top",
		"title": "Vấn Đỉnh Bảng",
		"total": 75,
		"player_rank": 55,
		"player_realm": 4,
		"rows": rows,
		"last_batch": {"panels": 6, "queued": 8, "panel_fights": 48, "pair_fights": 16},
	}
	var w: RankingsWindow = auto_free(RankingsWindow.new())
	w.cfg = CFG
	w.realm_names = REALMS
	w.compact = true
	add_child(w)
	w.show_view(top_v, "", false)

	# (a) Compact Vấn Đỉnh Bảng drops redundant Realm text column while keeping Change and Fights visible.
	var head: HBoxContainer = _find(w, "ColumnHead") as HBoxContainer
	var heads: Array[String] = []
	for ch in head.get_children():
		heads.append((ch as Label).text)
	assert_false(heads.has("Realm"), "compact Vấn Đỉnh Bảng drops redundant Realm column: %s" % str(heads))
	assert_true(heads.has("Stage") and heads.has("Power") and heads.has("Change") and heads.has("Fights"),
		"compact Vấn Đỉnh Bảng keeps Stage, Power, Change, Fights: %s" % str(heads))
	assert_eq(head.get_child_count(), 7)

	# (b) Single-line clipping, compact power formatting, stale ink + tooltip/a11y fidelity, and Stage realm crest.
	var r1: HBoxContainer = w.row_of_rank(1) as HBoxContainer
	var r2: HBoxContainer = w.row_of_rank(2) as HBoxContainer
	var r3: HBoxContainer = w.row_of_rank(3) as HBoxContainer
	assert_eq(r1.get_child_count(), 7)
	var name_btn1: Button = r1.get_child(2) as Button
	assert_true(name_btn1 != null and name_btn1.clip_text and name_btn1.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS,
		"Name cell clips with ellipsis to prevent row drift")
	for col_i in [3, 4, 5, 6]:
		var cell_lbl: Label = r1.get_child(col_i) as Label
		assert_true(cell_lbl != null and cell_lbl.visible, "column %d label exists and stays visible" % col_i)
		assert_true(cell_lbl.clip_text and cell_lbl.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS,
			"compact column %d clips cleanly" % col_i)
		assert_eq(cell_lbl.autowrap_mode, TextServer.AUTOWRAP_OFF, "compact column %d never multi-line wraps" % col_i)
	var stage_lbl1: Label = r1.get_child(3) as Label
	assert_true(stage_lbl1.find_children("*", "TextureRect", true, false).size() >= 1,
		"compact Vấn Đỉnh Bảng embeds 16px realm crest directly in Stage cell")
	var pwr1: Label = r1.get_child(4) as Label
	var pwr2: Label = r2.get_child(4) as Label
	var pwr3: Label = r3.get_child(4) as Label
	assert_eq(pwr1.text, "15.3M", "compact 8-digit power formats as 15.3M")
	assert_eq(pwr2.text, "11.9M", "compact stale power omits wide ' (stale)' suffix")
	assert_eq(pwr2.get_theme_color(&"font_color"), RankingsWindow.STALE_INK, "compact stale power uses muted umber ink")
	assert_eq(pwr3.text, "331k", "compact 6-digit power formats as 331k")
	assert_true(r2.accessibility_name.contains("11,900,000") and r2.accessibility_name.contains("stale"),
		"row accessibility_name retains full power and stale wording: %s" % r2.accessibility_name)
	var r1_tip: Dictionary = Dictionary(r1.get_meta(TooltipLayer.META, {}))
	var r2_tip: Dictionary = Dictionary(r2.get_meta(TooltipLayer.META, {}))
	assert_true(str(r1_tip.get("fact", "")).contains("Deity Transformation · Mid"),
		"row tooltip fact text includes full stage string: %s" % str(r1_tip))
	assert_true(str(r2_tip.get("fact", "")).contains("11,900,000") and str(r2_tip.get("fact", "")).contains("stale") and str(r2_tip.get("fact", "")).contains("Nascent Soul · Peak"),
		"row tooltip retains full stage, full power and stale wording: %s" % str(r2_tip))
	# Table rows expose a single keyboard focus stop (row FOCUS_ALL, inner NameLink FOCUS_NONE)
	for chk_row in [r1, r2, r3]:
		assert_eq((chk_row as Control).focus_mode, Control.FOCUS_ALL, "table row is focusable")
		var nl_chk: Button = (chk_row as Control).find_child("NameLink", true, false) as Button
		assert_true(nl_chk != null and nl_chk.focus_mode == Control.FOCUS_NONE,
			"inner NameLink uses FOCUS_NONE so each row is a single focus stop")
	var cw: Dictionary = w._col_widths()
	var fixed_compact: int = int(cw.rank) + int(cw.medal) + int(cw.stage) + int(cw.power) + int(cw.change) + int(cw.fights) + int(cw.sep) * 6
	assert_true(fixed_compact <= 520, "compact fixed columns (%d px) leave ample width for Name inside 720p inset" % fixed_compact)

	# (c) Podium subtitle deduplicates 'Hóa Thần · Hóa Thần' and keeps initial scroll at y = 0.
	var p1: Control = _find(w, "TopThreeCard_1") as Control
	assert_true(p1 != null and p1.focus_mode == Control.FOCUS_ALL, "compact podium card exists and is focusable")
	var p1_labels: PackedStringArray = []
	for l in p1.find_children("*", "Label", true, false):
		p1_labels.append((l as Label).text)
	var p1_joined: String = "\n".join(p1_labels)
	assert_false(p1_joined.contains("Deity Transformation · Deity Transformation"), "podium subtitle does not duplicate realm prefix: %s" % p1_joined)
	assert_true(p1_joined.contains("Deity Transformation · Mid"), "podium subtitle retains stage text: %s" % p1_joined)
	assert_eq(w.first_focus(), w._search, "initial focus targets sticky search so podium stays scrolled at top")
	assert_eq(w.scroll.scroll_vertical, 0, "initial open keeps scroll at y = 0 even when player is rank 55")

	# (d) Jump to me clears an active non-matching search filter and focuses the player row.
	w._search.text = "zzz_nobody_matches"
	w._on_search(w._search.text)
	assert_true(w.row_of_rank(55) == null, "player row hidden while non-matching search filter is active")
	(_find(w, "JumpToMe") as Button).pressed.emit()
	assert_eq(w._search.text, "", "Jump to me clears blocking search filter")
	assert_true(w.row_of_rank(55) != null, "Jump to me restores player row")
	assert_true(w.row_of_rank(55).has_focus(), "Jump to me focuses restored player row")

	# (e) Self-name link emits open_requested('person', pid, '') instead of being dead.
	var opened: Array = []
	w.open_requested.connect(func(k: String, sub: String, sect: String): opened.append([k, sub, sect]))
	var self_link: Button = w.row_of_rank(55).find_child("NameLink", true, false) as Button
	assert_true(self_link != null, "player row has NameLink button")
	self_link.pressed.emit()
	assert_eq(opened, [["person", "me_55", ""]], "player self-name link opens Character sheet")

	# (f) Search pagination appends rows incrementally without destroying earlier rows, queues focus on first newly
	# revealed row, preserves single-focus-stop semantics, and hides Show more once all matches are shown.
	w._search.text = "dao"
	w._on_search(w._search.text)
	assert_true(w._count.text.contains("75"), "search match header preserves total count (75): %s" % w._count.text)
	assert_eq(w._rows_by_rank.size(), RankingsWindow.SEARCH_PAGE_SIZE, "search renders first 60 matches synchronously")
	var show_more: Button = _find(w, "SearchShowMore") as Button
	assert_true(show_more != null and show_more.focus_mode == Control.FOCUS_ALL, "Show more button rendered and focusable")
	var into_before: Control = w._into
	var first_row_before: Control = w.row_of_rank(1)
	var last_p1_before: Control = w.row_of_rank(RankingsWindow.SEARCH_PAGE_SIZE)
	assert_true(first_row_before != null and last_p1_before != null, "page-1 boundary rows exist before Show more")
	var first_row_id: int = first_row_before.get_instance_id()
	var last_p1_id: int = last_p1_before.get_instance_id()
	show_more.pressed.emit()
	await get_tree().process_frame
	assert_eq(w._rows_by_rank.size(), 75, "clicking Show more loads remaining matches")
	assert_true(_find(w, "SearchShowMore") == null, "Show more button hides once all matches are shown")
	assert_eq(w._into, into_before, "Show more appends into the existing rows container without rebuilding it")
	assert_true(is_instance_valid(first_row_before) and first_row_before.is_inside_tree(),
		"earlier rank-1 row node stays valid & in-tree across incremental pagination")
	assert_eq(w.row_of_rank(1).get_instance_id(), first_row_id, "rank-1 row instance is preserved (not recreated)")
	assert_true(is_instance_valid(last_p1_before) and last_p1_before.is_inside_tree(),
		"earlier page-1 tail row stays valid & in-tree across incremental pagination")
	assert_eq(w.row_of_rank(RankingsWindow.SEARCH_PAGE_SIZE).get_instance_id(), last_p1_id,
		"page-1 tail row instance is preserved (not recreated)")
	var first_new: Control = w.row_of_rank(RankingsWindow.SEARCH_PAGE_SIZE + 1)
	assert_true(first_new != null and first_new.is_inside_tree(), "first newly revealed row (rank 61) appended")
	assert_eq(first_new.focus_mode, Control.FOCUS_ALL, "newly revealed row has FOCUS_ALL")
	var first_new_link: Button = first_new.find_child("NameLink", true, false) as Button
	assert_true(first_new_link != null and first_new_link.focus_mode == Control.FOCUS_NONE,
		"newly revealed row NameLink has FOCUS_NONE (single focus stop)")
	assert_true(first_new.has_focus(), "clicking Show more queues focus on the first newly revealed row")
	var first_new_tip: Dictionary = Dictionary(first_new.get_meta(TooltipLayer.META, {}))
	assert_true(str(first_new_tip.get("fact", "")).contains("Deity Transformation · Mid"),
		"newly revealed row tooltip fact includes full stage string: %s" % str(first_new_tip))


func test_intermediate_desktop_widths_drop_realm_col_and_preserve_name_budget() -> void:
	var top_v := _view(12, 8, "top")
	top_v["title"] = "Vấn Đỉnh Bảng"
	for raw_r in Array(top_v.rows):
		var r: Dictionary = raw_r as Dictionary
		r["sect"] = "Phượng Minh Cung"
		r["stage"] = "Nguyên Anh Hậu kỳ"
		r["realm"] = "Nguyên Anh"
		r["realm_index"] = 3

	for vp_w in [1500.0, 1536.0, 1600.0]:
		var stage: Control = auto_free(Control.new())
		stage.size = Vector2(vp_w, 864.0)
		add_child(stage)
		var host := WindowHost.new()
		host.reduced_motion = true
		host.widths = {"rankings": 0.62}
		host.anchor_left = 0.0
		host.anchor_top = 0.0
		host.anchor_bottom = 1.0
		host.offset_left = 16.0
		host.offset_right = 0.0
		host.offset_top = 74.0
		host.offset_bottom = -68.0
		var hsb := StyleBoxFlat.new()
		hsb.content_margin_left = 18.0
		hsb.content_margin_right = 18.0
		host.add_theme_stylebox_override(&"panel", hsb)
		stage.add_child(host)
		var w := RankingsWindow.new()
		w.cfg = {"rankings": {"top_rows": 3, "around": 1}, "compact_width": 1500}
		w.realm_names = REALMS
		w.compact = false
		host.register(w)
		host.reader = func(_k: String, _s: String) -> Dictionary: return top_v
		host.open("rankings", "top")
		await get_tree().process_frame
		await get_tree().process_frame
		assert_false(
			w._use_separate_realm_col(),
			"Vấn Đỉnh Bảng at width %.0f drops separate Realm column (avail=%.1f)" % [vp_w, w._available_table_width()]
		)
		var head: HBoxContainer = _find(w, "ColumnHead") as HBoxContainer
		var heads: Array[String] = []
		for ch in head.get_children():
			heads.append((ch as Label).text)
		assert_false(heads.has("Realm"), "width %.0f omits separate Realm column header: %s" % [vp_w, str(heads)])
		assert_eq(head.get_child_count(), 8, "width %.0f renders 8-column intermediate desktop layout" % vp_w)
		assert_eq(heads[-1], "Fights", "width %.0f keeps Fights as last column" % vp_w)
		var cw: Dictionary = w._col_widths()
		var fixed_w: float = float(
			int(cw.rank) + int(cw.medal) + int(cw.sect) + int(cw.stage)
			+ int(cw.power) + int(cw.change) + int(cw.fights) + int(cw.sep) * 7
		)
		var usable_name_w: float = w._available_table_width() - fixed_w
		assert_true(
			usable_name_w >= 180.0,
			"width %.0f leaves >= 180 px usable Name width (got %.1f px)" % [vp_w, usable_name_w]
		)
		var row1: HBoxContainer = w.row_of_rank(1) as HBoxContainer
		assert_true(row1 != null and row1.get_child_count() == 8, "width %.0f row 1 has 8 columns" % vp_w)
		var fights_lbl: Label = row1.get_child(row1.get_child_count() - 1) as Label
		assert_true(fights_lbl != null and fights_lbl.visible, "width %.0f Fights cell is visible" % vp_w)
		assert_true(
			fights_lbl.get_global_rect().end.x <= host.get_global_rect().end.x + 2.0,
			"width %.0f Fights cell clears WindowHost right edge" % vp_w
		)

	# Full 1920 desktop width (_available_table_width() >= 1048) renders the full 9-column layout.
	var stage_1920: Control = auto_free(Control.new())
	stage_1920.size = Vector2(1920.0, 1080.0)
	add_child(stage_1920)
	var host_1920 := WindowHost.new()
	host_1920.reduced_motion = true
	host_1920.widths = {"rankings": 0.62}
	host_1920.anchor_left = 0.0
	host_1920.anchor_top = 0.0
	host_1920.anchor_bottom = 1.0
	host_1920.offset_left = 16.0
	host_1920.offset_right = 0.0
	host_1920.offset_top = 74.0
	host_1920.offset_bottom = -68.0
	var hsb_1920 := StyleBoxFlat.new()
	hsb_1920.content_margin_left = 18.0
	hsb_1920.content_margin_right = 18.0
	host_1920.add_theme_stylebox_override(&"panel", hsb_1920)
	stage_1920.add_child(host_1920)
	var w_1920 := RankingsWindow.new()
	w_1920.cfg = {"rankings": {"top_rows": 3, "around": 1}, "compact_width": 1500}
	w_1920.realm_names = REALMS
	w_1920.compact = false
	host_1920.register(w_1920)
	host_1920.reader = func(_k: String, _s: String) -> Dictionary: return top_v
	host_1920.open("rankings", "top")
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(
		w_1920._available_table_width() >= RankingsWindow.SEPARATE_REALM_MIN_TABLE_W,
		"1920 width yields >= %.0f px available table width (got %.1f)" % [RankingsWindow.SEPARATE_REALM_MIN_TABLE_W, w_1920._available_table_width()]
	)
	assert_true(w_1920._use_separate_realm_col(), "1920 width keeps separate Realm column")
	var head_1920: HBoxContainer = _find(w_1920, "ColumnHead") as HBoxContainer
	var heads_1920: Array[String] = []
	for ch in head_1920.get_children():
		heads_1920.append((ch as Label).text)
	assert_true(heads_1920.has("Realm"), "1920 width includes Realm header: %s" % str(heads_1920))
	assert_eq(head_1920.get_child_count(), 9, "1920 width renders full 9-column Vấn Đỉnh Bảng")
	assert_eq(heads_1920[-1], "Fights", "1920 width keeps Fights as last column")


func test_keyboard_follow_focus_and_pagination_reveal_new_rows() -> void:
	var stage: Control = auto_free(Control.new())
	stage.size = Vector2(960.0, 420.0)
	add_child(stage)
	var w := RankingsWindow.new()
	w.cfg = CFG
	w.realm_names = REALMS
	w.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.add_child(w)
	w.show_view(_view(75, 72, "1"), "", false)
	await get_tree().process_frame
	await get_tree().process_frame

	assert_true(w.scroll.follow_focus, "RankingsWindow enables scroll.follow_focus for keyboard traversal")

	# Expand Gap_4-70 (67 rows > GAP_PAGE_SIZE=60): first click reveals 4..63, second _open_gap reveals 64..70.
	var gap_btn: Button = _find(w, "Gap_4-70") as Button
	assert_true(gap_btn != null, "Gap_4-70 button exists")
	gap_btn.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	var gap_first: Control = w.row_of_rank(4)
	assert_true(gap_first != null and gap_first.has_focus(), "first _open_gap focuses newly revealed rank 4")

	# Scroll back to top, then expand the remaining tail of Gap_4-70 and verify _focus_and_reveal scrolls rank 64 into view.
	w.scroll.scroll_vertical = 0
	await get_tree().process_frame
	w._open_gap("4-70")
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	var gap_tail_new: Control = w.row_of_rank(64)
	assert_true(gap_tail_new != null and gap_tail_new.has_focus(), "_open_gap tail focuses newly revealed rank 64")
	assert_true(w.scroll.scroll_vertical > 0, "_focus_and_reveal scrolls rank 64 into view")
	var sc_r: Rect2 = w.scroll.get_global_rect()
	var gn_r: Rect2 = gap_tail_new.get_global_rect()
	assert_true(
		gn_r.position.y >= sc_r.position.y - 2.0 and gn_r.end.y <= sc_r.end.y + 2.0,
		"revealed gap row %s lies inside scroll viewport %s" % [str(gn_r), str(sc_r)]
	)

	# SearchShowMore: 74 matches ("nguoi"), first 60 shown, clicking SearchShowMore focuses & reveals rank 61.
	w._search.text = "nguoi"
	w._on_search(w._search.text)
	await get_tree().process_frame
	w.scroll.scroll_vertical = 0
	await get_tree().process_frame
	var show_more: Button = _find(w, "SearchShowMore") as Button
	assert_true(show_more != null, "SearchShowMore button exists for 74 matches")
	show_more.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	var search_new: Control = w.row_of_rank(RankingsWindow.SEARCH_PAGE_SIZE + 1)
	assert_true(search_new != null and search_new.has_focus(), "SearchShowMore focuses newly revealed row")
	assert_true(w.scroll.scroll_vertical > 0, "SearchShowMore scrolls newly revealed row into view")
	var sn_r: Rect2 = search_new.get_global_rect()
	assert_true(
		sn_r.position.y >= sc_r.position.y - 2.0 and sn_r.end.y <= sc_r.end.y + 2.0,
		"revealed search row %s lies inside scroll viewport %s" % [str(sn_r), str(sc_r)]
	)



