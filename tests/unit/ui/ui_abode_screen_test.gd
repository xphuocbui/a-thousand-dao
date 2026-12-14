extends DaoTestSuite
## AbodeScreen and FullScreenHost (design/ux/abode-screen.md): works' states in words (dormant; no level cap),
## the clamp lines, confirms before every build or raise, the element chooser for a share work, Sleep / Wake swaps,
## away is read-only, the no-home view's rent confirm warns that the old home is left, Esc order, the back request.


func _screen(v: Dictionary = AbodeScreen.sample_view(), locked: bool = false) -> AbodeScreen:
	var w: AbodeScreen = auto_free(AbodeScreen.new())
	add_child(w)
	w.show_view(v, "", locked)
	return w


static func _find(root: Node, name: String) -> Node:
	return root.find_child(name, true, false)


static func _texts(n: Node) -> String:
	var out: PackedStringArray = []
	for l in n.find_children("*", "Label", true, false):
		out.append((l as Label).text)
	return "\n".join(out)


func test_work_states_are_in_words_and_the_clamps_show() -> void:
	var w := _screen()
	var t: String = _texts(w.body)
	assert_true(t.contains("Dưỡng động phủ  ·  level 3  ·"), "a work has no highest level (max 0): just its level")
	assert_true(t.contains("level 5 / 5"), "an array keeps its Trận Pháp cap")
	assert_false(t.contains("ceiling"), "no grade ceiling any more (works scale without a cap, 2026-11-24)")
	assert_true(t.contains("dormant: gives nothing"), "the dormant spring")
	assert_true(t.contains("clamped at 0.75"), "the clamp line")
	assert_true(w.section_keys() == ["home", "works", "clamps", "build"], str(w.section_keys()))


func test_raising_a_work_arms_first_and_runs_on_confirm() -> void:
	var w := _screen()
	var got: Array = []
	w.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	(_find(w, "Raise_focus_array") as Button).pressed.emit()
	assert_eq(got, [], "armed")
	assert_eq(w.armed(), "build_work")
	(_find(w, "Confirm") as Button).pressed.emit()
	assert_eq(got, [["build_work", ["focus_array", "hoa"]]], "the work's own element is kept")


func test_the_next_grade_needs_a_higher_realm_and_says_so() -> void:
	var w := _screen()
	var b: Button = _find(w, "RaiseGrade")
	assert_true(b.disabled and b.accessibility_name.contains("needs a higher realm"))


func test_waking_a_dormant_work_swaps_with_the_latest_active_one() -> void:
	var w := _screen()
	var got: Array = []
	w.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	(_find(w, "Wake_private_spring") as Button).pressed.emit()
	assert_eq(got, [["abode_sleep", ["focus_array", "private_spring"]]], "bare work ids (CaveAbode.sleep)")


func test_a_share_work_in_the_catalogue_asks_for_its_element() -> void:
	var v := AbodeScreen.sample_view()
	v["catalogue"] = [{"id": "private_spring", "name": "Linh tuyền", "stat": "share", "per_level": 2.0, "gain": "+2 share", "next_cost": {"lt": 300, "materials": 1, "seasons": 1},
		"upkeep": 0, "kind": "permanent", "max": 0, "free_level": 3, "surcharge": 1.0, "ok": true, "reason": "", "share": true}]
	var w := _screen(v)
	var got: Array = []
	w.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	(_find(w, "Build_private_spring") as Button).pressed.emit()
	(_find(w, "Element_moc") as Button).pressed.emit()
	(_find(w, "Confirm") as Button).pressed.emit()
	assert_eq(got, [["build_work", ["private_spring", "moc"]]])


func test_away_from_home_everything_is_read_only() -> void:
	var v := AbodeScreen.sample_view()
	v["here"] = false
	v["at"] = "Chợ Đông"
	var w := _screen(v)
	var b: Button = _find(w, "Raise_focus_array")
	assert_true(b.disabled and b.accessibility_name.contains("away"))
	assert_true(_texts(w.header).contains("You are away (at Chợ Đông)"))


func test_renting_warns_that_the_current_home_is_left() -> void:
	var w := _screen({"has_home": false, "here": false, "home_place": {"id": "", "name": ""}, "rent": [{"grade": 1, "rent": 5, "price": 80, "realm_ok": true, "realm_need": "", "slots": 2}],
		"claim": {}, "catalogue": [], "works": []})
	var buttons: Array = w.body.find_children("*", "Button", true, false).filter(func(b): return (b as Button).text == "Rent")
	(buttons[0] as Button).pressed.emit()
	assert_true(_texts(w.body).contains("your current home is left"))


func test_esc_disarms_first_and_the_host_then_asks_to_go_back() -> void:
	var host: FullScreenHost = auto_free(FullScreenHost.new())
	add_child(host)
	host.register(AbodeScreen.new())
	host.open_view("abode", AbodeScreen.sample_view())
	var back: Array = []
	host.back_requested.connect(func(): back.append(true))
	(_find(host, "Raise_focus_array") as Button).pressed.emit()
	assert_true(host.escape(), "handled")
	assert_eq(back, [], "the first Esc disarms")
	host.escape()
	assert_eq(back, [true], "the second goes back")


static func _rel_lum(c: Color) -> float:
	var lin := func(x: float) -> float: return x / 12.92 if x <= 0.03928 else pow((x + 0.055) / 1.055, 2.4)
	return 0.2126 * lin.call(c.r) + 0.7152 * lin.call(c.g) + 0.0722 * lin.call(c.b)


static func _contrast(a: Color, b: Color) -> float:
	var l1: float = _rel_lum(a)
	var l2: float = _rel_lum(b)
	return (maxf(l1, l2) + 0.05) / (minf(l1, l2) + 0.05)


func test_upkeep_tile_is_single_line_and_disabled_buttons_have_legible_contrast() -> void:
	var w := _screen()
	var tile: Control = _find(w, "UpkeepTile") as Control
	assert_true(tile != null, "UpkeepTile present")
	var val: Label = tile.find_child("TileValue", true, false) as Label
	assert_eq(val.text, "40 / season", "upkeep formatted cleanly on 1 line")
	assert_true(tile.find_child("TileNote", true, false) == null, "no wrapping bottom note on Upkeep tile")
	for bname in ["RaiseGrade", "Leave"]:
		var b: Button = _find(w, bname) as Button
		assert_true(b != null and b.disabled, "%s is disabled" % bname)
		var fg: Color = b.get_theme_color(&"font_disabled_color")
		var sb: StyleBoxFlat = b.get_theme_stylebox(&"disabled") as StyleBoxFlat
		assert_true(sb != null, "%s has recessed disabled stylebox" % bname)
		assert_true(_contrast(fg, sb.bg_color) >= 3.5, "%s disabled contrast >= 3.5:1 (got %.2f)" % [bname, _contrast(fg, sb.bg_color)])


func test_starting_abode_balances_build_a_work_in_right_column_with_all_build_cards_unclipped() -> void:
	var start_v := {
		"has_home": true, "here": true,
		"home_place": {"id": "pl_start", "name": "Tùng Hạ Thị", "art": 0}, "at": "Tùng Hạ Thị",
		"event_waiting": false, "kind": "residence", "grade": 1, "slots": 2, "used": 0,
		"upkeep": 0, "rent_paid": 0, "origin": true, "pending": 0, "unpaid": 0, "next": {},
		"works": [], "clamps": [],
		"density": {"total": 1.45, "lines": ["density = 1.45"]},
		"catalogue": [
			{"id": "tended_abode", "name": "Dưỡng động phủ", "stat": "density", "gain": "+0.02 linh khí density",
				"next_cost": {"lt": 300, "materials": 1, "seasons": 1}, "upkeep": 0, "max": 0, "free_level": 3, "ok": true, "reason": "", "share": false},
			{"id": "private_spring", "name": "Linh tuyền", "stat": "share", "gain": "+2 share",
				"next_cost": {"lt": 300, "materials": 1, "seasons": 1}, "upkeep": 0, "max": 0, "free_level": 3, "ok": true, "reason": "", "share": true},
			{"id": "focus_array", "name": "Tụ nguyên trận", "stat": "share", "gain": "+4 share",
				"next_cost": {"lt": 200, "materials": 1, "seasons": 1}, "upkeep": 3, "max": 0, "free_level": 3, "ok": true, "reason": "", "share": true},
		],
		"rent": [], "claim": {}
	}
	var w := _screen(start_v)
	var left_col: Control = _find(w, "LeftCol") as Control
	var right_col: Control = _find(w, "RightCol") as Control
	var sec_home: Control = _find(w, "Section_home") as Control
	var sec_clamps: Control = _find(w, "Section_clamps") as Control
	var sec_works: Control = _find(w, "Section_works") as Control
	var sec_build: Control = _find(w, "Section_build") as Control
	assert_true(left_col != null and right_col != null, "two columns created at 1080p")
	assert_true(left_col.is_ancestor_of(sec_home) and left_col.is_ancestor_of(sec_clamps), "Home and Clamps sit in LeftCol")
	assert_true(right_col.is_ancestor_of(sec_works) and right_col.is_ancestor_of(sec_build),
		"starting abode moves Build a work into RightCol directly below Works (0) to balance columns")
	assert_true(sec_works.get_index() < sec_build.get_index(), "Build a work sits directly below Works (0)")
	for cid in ["tended_abode", "private_spring", "focus_array"]:
		var card: PanelContainer = _find(w, "CatCard_" + cid) as PanelContainer
		assert_true(card != null, "catalogue item %s rendered as recessed parchment card" % cid)
		var csb: StyleBoxFlat = card.get_theme_stylebox("panel") as StyleBoxFlat
		assert_true(csb != null and csb.bg_color == Illustrated.PAPER_TILE and csb.border_color == Illustrated.BRASS_DIM,
			"card %s uses recessed parchment palette" % cid)
		var btn: Button = _find(w, "Build_" + cid) as Button
		assert_true(btn != null and right_col.is_ancestor_of(btn), "Build_%s button sits in RightCol" % cid)
	var body_txt: String = _texts(w.body)
	assert_true(body_txt.contains("1 material, 1 season"), "clean singular formatting for cost counts")
	assert_false(body_txt.contains("material(s)") or body_txt.contains("season(s)"), "no template (s) suffix")
	# Lay out at 1080p FullScreenHost column dimensions (1440 x 920) and verify all 3 Build buttons sit unclipped inside scroll.
	w.size = Vector2(1440.0, 920.0)
	await get_tree().process_frame
	await get_tree().process_frame
	var scroll_bottom: float = w.scroll.get_global_rect().end.y
	for cid in ["tended_abode", "private_spring", "focus_array"]:
		var btn: Button = _find(w, "Build_" + cid) as Button
		assert_true(btn.get_global_rect().end.y <= scroll_bottom,
			"Build_%s fits unclipped at 1080p (btn_end=%.1f <= scroll_end=%.1f)" % [cid, btn.get_global_rect().end.y, scroll_bottom])
	# When many works exist (>= 2), Build a work remains in LeftCol to balance against the long Works list.
	var busy_w := _screen(AbodeScreen.sample_view())
	assert_true((_find(busy_w, "LeftCol") as Control).is_ancestor_of(_find(busy_w, "Section_build")),
		"with 4 works in RightCol, Build a work stays in LeftCol")


func test_compact_viewport_height_shrinks_hero_banner_and_tightens_margins() -> void:
	var full_w: AbodeScreen = auto_free(AbodeScreen.new())
	full_w.layout_h = 1080.0
	add_child(full_w)
	full_w.show_view(AbodeScreen.sample_view(), "", false)
	var compact_w: AbodeScreen = auto_free(AbodeScreen.new())
	compact_w.layout_h = 720.0
	add_child(compact_w)
	compact_w.show_view(AbodeScreen.sample_view(), "", false)
	assert_false(full_w.is_compact_height(), "1080p uses full height layout")
	assert_true(compact_w.is_compact_height(), "720p (<= 760) triggers compact height layout")
	var full_hero: Control = _find(full_w, "Hero") as Control
	var compact_hero: Control = _find(compact_w, "Hero") as Control
	assert_eq(full_hero.custom_minimum_size.y, AbodeScreen.HERO_HEIGHT_FULL, "full layout keeps 180px hero banner")
	assert_true(compact_hero.custom_minimum_size.y >= 84.0 and compact_hero.custom_minimum_size.y <= 96.0,
		"compact 720p shrinks hero banner into ~88-96px band (got %.1f)" % compact_hero.custom_minimum_size.y)
	assert_true(_find(compact_w, "LeftCol") != null and _find(compact_w, "RightCol") != null,
		"720p full-screen Abode keeps balanced two-column layout")
	var tiles: GridContainer = _find(compact_w, "StatTiles") as GridContainer
	assert_true(tiles != null and tiles.columns == 4, "720p keeps 4-across stat tiles")
	var full_sec_sb: StyleBoxFlat = (_find(full_w, "Section_works") as PanelContainer).get_theme_stylebox("panel") as StyleBoxFlat
	var compact_sec_sb: StyleBoxFlat = (_find(compact_w, "Section_works") as PanelContainer).get_theme_stylebox("panel") as StyleBoxFlat
	assert_true(compact_sec_sb.content_margin_top < full_sec_sb.content_margin_top,
		"compact height tightens section vertical padding")
	compact_w.size = Vector2(1200.0, 580.0)
	await get_tree().process_frame
	await get_tree().process_frame
	var scroll_bottom: float = compact_w.scroll.get_global_rect().end.y
	var work2: Control = _find(compact_w, "Work_tu_linh") as Control
	assert_true(work2 != null and work2.get_global_rect().position.y < scroll_bottom - 20.0,
		"second work card sits cleanly above the fold at 720p (top=%.1f < scroll=%.1f)" % [work2.get_global_rect().position.y, scroll_bottom])


static func _all_texts_rich(root: Node) -> String:
	var out := PackedStringArray()
	if root is Label and (root as Label).text != "":
		out.append((root as Label).text)
	elif root is RichTextLabel and (root as RichTextLabel).get_parsed_text() != "":
		out.append((root as RichTextLabel).get_parsed_text())
	for l in root.find_children("*", "Label", true, false):
		var t: String = (l as Label).text
		if t != "":
			out.append(t)
	for r in root.find_children("*", "RichTextLabel", true, false):
		var rt: String = (r as RichTextLabel).get_parsed_text()
		if rt != "":
			out.append(rt)
	return "\n".join(out)


static func _assert_no_builtin_tooltips(suite: DaoTestSuite, root: Node, label: String) -> void:
	var stack: Array = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Control:
			suite.assert_eq(
				(cur as Control).tooltip_text,
				"",
				"%s: %s must have empty tooltip_text (use TooltipLayer)" % [label, cur.name]
			)
		for ch in cur.get_children():
			stack.append(ch)


func _sample_abode_with_field(free_plots: int, stones: int, can_work: bool = true) -> Dictionary:
	var v: Dictionary = AbodeScreen.sample_view()
	var plots: Array = []
	for i in 3:
		var occ: bool = i < (3 - free_plots)
		plots.append(
			{
				"index": i,
				"occupied": occ,
				"frozen": false,
				"template": "ngung_khi_thao" if occ else "",
				"name": "Ngưng Khí Thảo" if occ else "",
				"age": 0.5 if occ else 0.0,
				"mature_years": 2.0 if occ else 0.0,
				"ripe": false,
				"fit": 1.2 if occ else 0.0,
				"fit_label": "good" if occ else "",
				"growth_per_year": 1.2 if occ else 0.0,
				"elements": ["moc"] if occ else [],
			}
		)
	v["field_plots"] = {
		"plot_count": 3,
		"occupied_count": 3 - free_plots,
		"free_plots": free_plots,
		"ripe_count": 0,
		"growth_mult": 1.25,
		"can_work_here": can_work,
		"linh_thach": stones,
		"plots": plots,
		"seed_catalog": [
			{
				"id": "ngung_khi_thao",
				"name": "Ngưng Khí Thảo",
				"rarity": 1,
				"seed_price": 10,
				"mature_years": 2.0,
				"elements": ["moc"],
				"fit": 1.2,
				"fit_label": "good",
				"plantable": true,
				"affordable": stones >= 10,
				"can_plant": can_work and free_plots > 0 and stones >= 10,
				"reason": "",
			},
			{
				"id": "hoa_linh_thao",
				"name": "Hỏa Linh Thảo",
				"rarity": 1,
				"seed_price": 25,
				"mature_years": 3.0,
				"elements": ["hoa"],
				"fit": 0.9,
				"fit_label": "normal",
				"plantable": true,
				"affordable": stones >= 25,
				"can_plant": can_work and free_plots > 0 and stones >= 25,
				"reason": "",
			},
		],
		"bag_herbs": [],
	}
	return v


func test_abode_screen_plant_all_emits_clean_plant_actions_and_respects_affordability() -> void:
	var l: Loc = TestFixtures.shared_loc("en")
	HudReadouts.set_active_loc(l)
	var w: AbodeScreen = auto_free(AbodeScreen.new())
	w.loc = l
	add_child(w)

	# 1. With 3 empty plots and 100 LT (seed price 10), PlantAllBtn shows Plant All (3) next to HarvestAllRipeBtn
	var state := {"free": 3, "stones": 100}
	var got: Array = []
	w.action_requested.connect(
		func(action: String, args: Array):
			got.append([action, args])
			if action == "plant" and int(state["free"]) > 0:
				state["free"] = int(state["free"]) - 1
				state["stones"] = int(state["stones"]) - 10
				w.show_view(_sample_abode_with_field(int(state["free"]), int(state["stones"])), "", false)
	)
	w.show_view(_sample_abode_with_field(3, 100), "", false)

	var harv_btn: Button = _find(w, "HarvestAllRipeBtn") as Button
	var plant_all_btn: Button = _find(w, "PlantAllBtn") as Button
	assert_true(harv_btn != null and plant_all_btn != null, "PlantAllBtn renders alongside HarvestAllRipeBtn")
	assert_eq(plant_all_btn.get_parent(), harv_btn.get_parent(), "PlantAllBtn sits in SpiritFieldHeaderRow next to HarvestAllRipeBtn")
	assert_false(plant_all_btn.disabled, "PlantAllBtn enabled when empty plots and seed exist")
	assert_eq(plant_all_btn.text, l.t("ui.abode.plant_all", {"p0": 3}), "PlantAllBtn uses ui.abode.plant_all with plot count 3")

	# Pressing PlantAllBtn plants all 3 empty plots sequentially without season-skip side effects
	plant_all_btn.pressed.emit()
	for _f in 5:
		await get_tree().process_frame
	assert_eq(got.size(), 3, "PlantAllBtn emits 3 sequential plant actions")
	for ev in got:
		assert_eq(ev, ["plant", ["ngung_khi_thao"]], "each action plants selected/best seed via existing plant action")
	assert_eq(w.pending_plant_all_count(), 0, "plant-all queue drains cleanly")
	assert_true(_find(w, "PlantAllBtn") == null, "PlantAllBtn hides once no empty plots remain")

	# 2. Affordability capping: 3 empty plots with 20 LT (seed price 10) -> Plant All (2)
	var w2: AbodeScreen = auto_free(AbodeScreen.new())
	w2.loc = l
	add_child(w2)
	w2.show_view(_sample_abode_with_field(3, 20), "", false)
	var p2: Button = _find(w2, "PlantAllBtn") as Button
	assert_true(p2 != null and not p2.disabled, "PlantAllBtn enabled for affordable subset")
	assert_eq(p2.text, l.t("ui.abode.plant_all", {"p0": 2}), "PlantAllBtn caps count to affordable plots (2)")

	# 3. Failure-safe abort: if free_plots does not decrease after an emission, queue aborts immediately
	var fail_got: Array = []
	w2.action_requested.connect(
		func(action: String, args: Array):
			fail_got.append([action, args])
			w2.show_view(_sample_abode_with_field(3, 20), "", false)
	)
	p2.pressed.emit()
	for _f in 3:
		await get_tree().process_frame
	assert_eq(fail_got.size(), 1, "plant-all aborts immediately if free_plots does not decrease")
	assert_eq(w2.pending_plant_all_count(), 0, "aborted plant-all queue clears cleanly")
	_assert_no_builtin_tooltips(self, w2, "AbodeScreen")


func test_karmic_rules_heir_dto_and_succession_screen_build_identity() -> void:
	var gd: GameData = game_data()
	var l: Loc = TestFixtures.shared_loc("en", gd)
	HudReadouts.set_active_loc(l)

	var db := WorldDB.new()
	var dead_id: String = db.add("people", {"name": "Lâm Sư Tổ", "alive": false, "realm_index": 3})
	var heir_id: String = db.add(
		"people",
		{
			"name": "Lâm Thanh Nhi",
			"alive": true,
			"realm_index": 1,
			"stage": 2,
			"parent_id": dead_id,
			"age": 24.0,
			"linh_can": {
				"elements": {"kim": 82.0, "hoa": 64.0},
				"variants": {"loi": 73.0},
				"road": {},
				"rolled": ["loi"],
				"declined": [],
			},
			"thien_phu": {
				"ngo_tinh": 88,
				"can_cot": 74,
				"than_hon": 69,
				"khi_van": 52,
				"dao_tam": 61,
				"mi_luc": 45,
			},
			"traits": ["calm_mind"],
			"npc_traits": {"personality": ["diligent"], "calling": "sword_seeker", "fate": []},
			"perks": ["dao_cot"],
		}
	)

	var cands: Array = KarmicRules.heir_candidates(gd, db, dead_id, "", 5)
	assert_eq(cands.size(), 1, "KarmicRules returns the living heir")
	var dto: Dictionary = cands[0] as Dictionary

	# Verify structured linh_can DTO
	assert_true(dto.has("linh_can") and dto["linh_can"] is Dictionary, "heir DTO exposes structured linh_can")
	var lc_dto: Dictionary = dto["linh_can"] as Dictionary
	var lc_elems: Dictionary = Dictionary(lc_dto.get("elements", {}))
	var lc_vars: Dictionary = Dictionary(lc_dto.get("variants", {}))
	assert_true(is_equal_approx(float(lc_elems.get("kim", 0.0)), 82.0), "heir DTO preserves kim purity 82")
	assert_true(is_equal_approx(float(lc_elems.get("hoa", 0.0)), 64.0), "heir DTO preserves hoa purity 64")
	assert_true(is_equal_approx(float(lc_vars.get("loi", 0.0)), 73.0), "heir DTO preserves loi variant purity 73")
	assert_true(str(lc_dto.get("grade", "")) != "", "heir DTO includes spiritual root grade/tier")
	assert_eq(int(lc_dto.get("base_count", 0)), 2, "heir DTO exposes base_count")
	assert_eq(str(lc_dto.get("strongest", "")), "kim", "heir DTO exposes strongest element")

	# Verify structured thien_phu & top_talents DTO
	assert_true(dto.has("thien_phu") and dto["thien_phu"] is Dictionary, "heir DTO exposes thien_phu")
	var tp_dto: Dictionary = dto["thien_phu"] as Dictionary
	assert_eq(int(tp_dto.get("ngo_tinh", 0)), 88, "heir DTO preserves ngo_tinh")
	assert_eq(int(tp_dto.get("can_cot", 0)), 74, "heir DTO preserves can_cot")
	assert_eq(int(tp_dto.get("mi_luc", 0)), 45, "heir DTO preserves all 6 talents")
	var top_t: Array = Array(dto.get("top_talents", []))
	assert_eq(top_t.size(), 3, "heir DTO includes top 3 sorted talents")
	assert_eq(str((top_t[0] as Dictionary).get("id", "")), "ngo_tinh", "top talent #1 is ngo_tinh (88)")

	# Verify traits & perks preserved + npc_traits merged + perk_labels populated
	var traits_arr: Array = Array(dto.get("traits", []))
	assert_true(traits_arr.has("calm_mind"), "explicit trait preserved")
	assert_true(traits_arr.has("diligent"), "npc_traits personality merged into heir DTO")
	assert_true(Array(dto.get("perks", [])).has("dao_cot"), "perks array preserved")
	assert_eq(str(Dictionary(dto.get("perk_labels", {})).get("dao_cot", "")), "Đạo Cốt Thiên Sinh")

	# Render on SuccessionScreen and verify all 3 build-identity rows appear cleanly
	var ss: SuccessionScreen = auto_free(SuccessionScreen.new())
	ss.loc = l
	ss.size = Vector2(1280, 720)
	add_child(ss)
	ss.show_view(
		{
			"status": KarmicRules.STATUS_SUCCESSION,
			"epitaph": "Lâm Sư Tổ passed at age 220.",
			"karma": 5,
			"karma_earned": 3,
			"karma_carried": 2,
			"birth_mode": "thien_dinh",
			"dead_name": "Lâm Sư Tổ",
			"dead_realm": "Nguyên Anh",
			"total_perks": 8,
			"unheld_perks": 7,
			"perk_extra_max": 3,
			"lineage_cost": 3,
			"heirs": [dto],
			"rebirth": {"origins": [], "lineage_sect": {}, "lineage_clan": {}},
		},
		"",
		false
	)

	var card: Control = _find(ss, "HeirCard_" + heir_id) as Control
	assert_true(card != null, "HeirCard rendered")
	var lc_row: Control = _find(ss, "HeirLinhCanRow_" + heir_id) as Control
	assert_true(lc_row != null, "HeirLinhCanRow rendered on heir card")
	assert_true(_find(ss, "HeirRootGrade_" + heir_id) != null, "HeirRootGrade badge rendered")
	var lc_txt: String = _all_texts_rich(lc_row)
	assert_true(lc_txt.contains("82") and lc_txt.contains("64") and lc_txt.contains("73"), "Linh Can purities rendered")

	var tp_node: Control = _find(ss, "HeirTalents_" + heir_id) as Control
	assert_true(tp_node != null, "HeirTalents rendered on heir card")
	var tp_txt: String = _all_texts_rich(tp_node)
	assert_true(tp_txt.contains("88") and tp_txt.contains("74") and tp_txt.contains("69"), "top 3 talents rendered")

	var tr_row: Control = _find(ss, "HeirTraitsPerks_" + heir_id) as Control
	assert_true(tr_row != null, "HeirTraitsPerks row rendered on heir card")
	var tr_txt: String = _all_texts_rich(tr_row)
	assert_true(tr_txt.contains("Đạo Cốt Thiên Sinh"), "heir perk name rendered on heir card")
	assert_true(tr_txt.contains(l.t("ui.succession.traits_perks")), "Traits & Perks heading uses shared key")
	_assert_no_builtin_tooltips(self, ss, "SuccessionScreen")


func test_abode_plant_plan_header_is_non_focusable() -> void:
	var abode: AbodeScreen = auto_free(AbodeScreen.new())
	add_child(abode)
	abode.show_view(AbodeScreen.sample_plant_plan_view(), "", false)
	var pp_head: Control = abode._headings.get("plant_plan") as Control
	assert_object(pp_head).is_not_null()
	assert_eq(pp_head.focus_mode, Control.FOCUS_NONE, "Plant Plan section heading is FOCUS_NONE (no blue focus box)")
	var ff: Control = abode.first_focus()
	assert_true(ff != pp_head, "AbodeScreen.first_focus() never targets Plant Plan heading")


func test_full_screen_host_right_context_badge_and_back_visibility() -> void:
	var host: FullScreenHost = auto_free(FullScreenHost.new())
	add_child(host)
	var abode: AbodeScreen = AbodeScreen.new()
	host.register(abode)
	var v: Dictionary = AbodeScreen.sample_view()
	host.open_view("abode", v)
	var res_pill: Control = host.find_child("HeaderResourcesPill", true, false) as Control
	var ctx_lbl: Label = host.find_child("ContextLabel", true, false) as Label
	assert_object(res_pill).is_not_null()
	assert_object(ctx_lbl).is_not_null()
	assert_true(res_pill.visible, "FullScreenTopBar right context pill is populated and visible")
	assert_true(ctx_lbl.text.strip_edges() != "", "Context label displays concise screen metric")

	assert_true(host.is_back_visible(), "Back button visible by default")
	host.set_back_visible(false)
	assert_false(host.is_back_visible(), "set_back_visible(false) hides Back button for post-death Succession")
	host.close_screen()
	assert_true(host.is_back_visible(), "close_screen() restores Back button visibility")
	host.open_view("abode", v)
	host.set_back_visible(false)
	host.open_view("abode", v)
	assert_true(host.is_back_visible(), "open_view() resets Back button visibility before screen-specific hiding")
	host.set_back_visible(false)
	host.reset_session()
	assert_true(host.is_back_visible(), "reset_session() restores Back button visibility")
