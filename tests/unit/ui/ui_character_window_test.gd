extends DaoTestSuite
## CharacterWindow (design/ux/character-sheet.md): built from a GameQuery.character-shaped view, eleven sections in order,
## a Change button per slot with an inline chooser that requests set_slot, a confirm-in-place breakthrough, look-only.


static func _view(at_bottleneck: bool = false) -> Dictionary:
	var v := {
		"id": "p1", "name": "Lâm Phong", "alive": true, "realm_label": "Luyện Khí Sơ kỳ", "level": 3, "layer": 3,
		"sect": "", "rank": "", "age": 18.0, "lifespan": 120.0, "power": 640, "provisional": true,
		"cultivation": {"tu_vi": 50.0, "requirement": 100.0, "rate": 12.0, "seasons_to_next": 5, "held": false, "top": false, "bottleneck": {}},
		"roots": {"tier": "Song linh căn", "speed": 1.2, "elements": [
			{"id": "hoa", "name": "Hỏa", "purity": 62.0, "grade": "Trung phẩm", "role": "attack"},
			{"id": "moc", "name": "Mộc", "purity": 0.0, "grade": "", "role": "growth"}], "variants": []},
		"talents": [{"id": "can_cot", "name": "Căn cốt", "value": 54.0, "grade": "Trung", "bonus": 2}],
		"vitals": [{"key": "health", "label": "Health (khí huyết)", "value": 80.0, "max": 100.0}],
		"combat": [{"key": "block", "label": "Block", "value": 0.12}],
		"slots": [{"slot": "main", "index": 0, "tech": {"key": "t_main", "name": "Liệt Hỏa Quyết", "kind": "main", "layer": 2, "layers": 9, "mastery": 3.0, "next_cost": 10.0, "gated": false, "usable": true}},
			{"slot": "aux", "index": 0, "tech": {}}, {"slot": "aux", "index": 1, "tech": {}}],
		"known": [{"key": "t_main", "name": "Liệt Hỏa Quyết", "kind": "main", "layer": 2, "layers": 9, "usable": true, "slotted": true},
			{"key": "t_main2", "name": "Thanh Mộc Quyết", "kind": "main", "layer": 1, "layers": 9, "usable": true, "slotted": false},
			{"key": "t_art", "name": "Hỏa Cầu Thuật", "kind": "art", "layer": 1, "layers": 5, "usable": true, "slotted": false}],
		"speed_label": "fire = x1.00", "gear": [], "crafts": [], "dao_do": {"open": 4, "unspent": 1},
		"fate": {"origin": "Tán tu", "background": "", "birth_mode": "thien_dinh", "perks": []},
		"breakdowns": {"rate": {"total": 12.0, "lines": ["rate = 12"]}, "lifespan": {"total": 120.0, "lines": ["lifespan = 120"]}},
	}
	if at_bottleneck:
		v.cultivation.bottleneck = {"tu_vi": 500.0, "bar_cost": 500.0, "full": true, "condition": "", "condition_met": true,
			"pill": "Trúc Cơ Đan", "pill_quality": 2, "talisman": "none", "chance": 0.62, "backlash": 8.0, "bare_attempts": 0, "bare_cap": 3}
	return v


func _window(v: Dictionary, locked: bool = false) -> CharacterWindow:
	var w: CharacterWindow = auto_free(CharacterWindow.new())
	add_child(w)
	w.show_view(v, "", locked)
	return w


static func _find(root: Node, name: String) -> Node:
	return root.find_child(name, true, false)


func test_the_tabs_hold_the_twelve_sections_in_order() -> void:
	var v0 := _view()
	v0["formations"] = _formations()   # the player's sheet carries the formation editor (Combat tab)
	var w := _window(v0)
	var all: Array = []
	for t in CharacterWindow.TABS:
		if str(t[0]) == "interact":
			continue   # only another person's sheet has it
		w.open_tab(str(t[0]))
		assert_eq(w.section_keys(), Array(t[2]), "tab %s" % t[0])
		all += Array(t[2])
	assert_eq(all.size(), 13, "the eleven of character-sheet.md, the traits row and the formation editor (2026-11-24)")
	for k in CharacterWindow.SECTIONS:
		assert_true(all.has(k), "%s is on a tab" % k)


static func _other() -> Dictionary:
	var v := _view()
	v["id"] = "p9"
	v["name"] = "Hàn Mặc"
	v["is_player"] = false
	v["person"] = {"met": true, "attitude": 40, "band": "friendly", "place": "Tùng Hạ Thị", "place_id": "l2", "here": true,
		"home": "Tùng Hạ Thị", "archetype": "Kiếm tu", "is_beast": false,
		"ties": [{"partner_id": "p3", "partner": "Lâm Dã Hạc", "kinds": ["friend"], "portrait": {}}], "history": ["Year 1199: travelled."],
		"verbs": {
			"interactions_used": 0, "interactions_max": 2, "season_time_used": 0.0, "season_time_left": 1.0, "focus_yield_pct": 100,
			"player_stones": 120, "npc_stones": 80, "open_loans": [], "flags": [],
			"groups": [
				{"id": "social", "label": "Social", "verbs": [
					{"id": "greet", "name": "Greet", "name_vi": "Hàn huyên", "group": "social", "trait_hook": "", "source_trait": "", "source_trait_name": "", "side": "",
						"time": 0.0, "cooldown_left": 0, "greyed": false, "grey_reason": "", "disabled": false, "disabled_reason": "",
						"will_accept": true, "always_accept": true, "score": 40.0, "score_parts": [{"label": "Attitude (+40)", "value": 40.0}],
						"confirm": false, "param_kind": "", "f7_warning": "", "threat_chance": -1.0, "loan_max": 0, "wager_max": 0, "options": []},
				]},
				{"id": "favour", "label": "Favours", "verbs": [
					{"id": "trade", "name": "Trade", "name_vi": "Giao dịch", "group": "favour", "trait_hook": "", "source_trait": "", "source_trait_name": "", "side": "",
						"time": 0.0, "cooldown_left": 0, "greyed": false, "grey_reason": "", "disabled": false, "disabled_reason": "",
						"will_accept": true, "always_accept": false, "score": 50.0, "score_parts": [{"label": "Base ask", "value": 10.0}, {"label": "Attitude (+40)", "value": 40.0}],
						"confirm": false, "param_kind": "trade", "f7_warning": "", "threat_chance": -1.0, "loan_max": 0, "wager_max": 0, "options": []},
				]},
			],
		}}
	return v


func test_another_person_opens_on_the_interact_tab_with_their_verbs() -> void:
	var w := _window(_other())
	assert_eq(w.tab(), "interact")
	assert_true(w.shows_other())
	assert_eq(w.window_title(w.view), "Hàn Mặc")
	assert_false((_find(w, "Verb_greet") as Button).disabled, "Greet runs: they are here")
	assert_true(_find(w, "Verb_trade") is Button, "Trade is a live verb button")
	assert_true(_find(w, "PlannedVerbs") == null, "no temporary Coming later stub remains")
	assert_true(_find(w, "Pin") is Button and _find(w, "PracticeFight") is Button)


func test_another_person_s_sheet_is_look_only() -> void:
	var w := _window(_other())
	w.open_tab("overview")
	assert_true((_find(w, "Change_main_0") as Button).disabled, "no slot changes for someone else")


func test_the_interact_tab_requests_the_map_screen_s_actions() -> void:
	var w := _window(_other())
	var got: Array = []
	w.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	(_find(w, "Verb_greet") as Button).pressed.emit()
	(_find(w, "Pin") as Button).pressed.emit()
	(_find(w, "PracticeFight") as Button).pressed.emit()
	assert_eq(got, [["person_verb", ["p9", "greet"]], ["person_pin", ["p9", true]], ["person_fight", ["p9"]]])


func test_the_player_s_sheet_has_no_interact_tab() -> void:
	var w := _window(_view())
	assert_true(_find(w, "Tab_interact") == null)
	assert_true(_find(w, "Tab_overview") is Button)


func test_a_jump_to_a_section_on_another_tab_opens_that_tab() -> void:
	var w := _window(_view())
	assert_eq(w.tab(), "overview")
	w.jump_to("fate")
	assert_eq(w.tab(), "fate")
	assert_true(w.section_keys().has("fate"))


func test_every_slot_has_a_change_button() -> void:
	var w := _window(_view())
	for name in ["Change_main_0", "Change_aux_0", "Change_aux_1"]:
		assert_true(_find(w, name) is Button, name)


func test_choosing_a_technique_in_the_chooser_requests_set_slot_with_its_key() -> void:
	var w := _window(_view())
	var got: Array = []
	w.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	(_find(w, "Change_aux_0") as Button).pressed.emit()
	assert_eq(w.chooser_open(), {"slot": "aux", "index": 0})
	var chooser: Node = _find(w, "Chooser")
	assert_true(chooser != null, "the chooser is open under the slot")
	var picked: Button = null
	for b in chooser.get_children():
		if b is Button and str((b as Button).text).contains("Hỏa Cầu Thuật"):
			picked = b
		assert_false(b is Button and str((b as Button).text).contains("Thanh Mộc Quyết"), "a main method is not offered for an art slot")
	assert_true(picked != null and not picked.disabled, "the art is offered")
	picked.pressed.emit()
	assert_eq(got, [["set_slot", ["aux", 0, "t_art", false]]])
	assert_true(w.chooser_open().is_empty(), "the chooser closes on a pick")


func test_esc_closes_the_chooser_first() -> void:
	var w := _window(_view())
	(_find(w, "Change_main_0") as Button).pressed.emit()
	assert_true(w.cancel_inline(), "an open chooser is cancelled")
	assert_true(w.chooser_open().is_empty())
	assert_false(w.cancel_inline(), "nothing left to cancel: the window closes next")


func test_the_breakthrough_arms_first_and_runs_only_on_confirm() -> void:
	var w := _window(_view(true))
	var got: Array = []
	w.action_requested.connect(func(a: String, args: Array): got.append(a))
	(_find(w, "AttemptBreakthrough") as Button).pressed.emit()
	assert_true(w.armed(), "the first press arms")
	assert_eq(got, [], "nothing runs on the first press")
	var ask_named: bool = false
	for l in w.find_children("*", "Label", true, false):
		if str((l as Label).text).contains("62 % success") and str((l as Label).text).contains("8 % qi deviation"):
			ask_named = true
	assert_true(ask_named, "the armed row names the chance and the risk")
	(_find(w, "CancelBreakthrough") as Button).pressed.emit()
	assert_false(w.armed(), "Cancel disarms")
	assert_eq(got, [], "Cancel runs nothing")
	(_find(w, "AttemptBreakthrough") as Button).pressed.emit()
	(_find(w, "ConfirmBreakthrough") as Button).pressed.emit()
	assert_eq(got, ["breakthrough"], "Confirm runs it")


func test_no_bottleneck_block_before_great_perfection() -> void:
	var w := _window(_view(false))
	assert_true(_find(w, "Bottleneck") == null)


func test_look_only_disables_change_and_attempt() -> void:
	var w := _window(_view(true), true)
	assert_true((_find(w, "Change_main_0") as Button).disabled, "Change locked")
	assert_true((_find(w, "AttemptBreakthrough") as Button).disabled, "Attempt locked")
	assert_true(str((_find(w, "Change_main_0") as Button).accessibility_name).contains("locked"), "the reason is in the accessible name")


func test_the_reply_strip_shows_at_most_three_lines() -> void:
	var w := _window(_view())
	w.show_reply(["a", "b", "c", "d"])
	assert_eq(w.reply_text(), "a\nb\nc")


func test_the_compact_layout_folds_the_standing_line_into_the_name() -> void:
	var w: CharacterWindow = auto_free(CharacterWindow.new())
	w.compact = true
	add_child(w)
	w.show_view(_view(), "", false)
	assert_eq(w.header.get_child_count(), 2, "one line (name and numbers) and the tab row (the standing line sits in the Cultivation inset)")


func test_the_tabs_step_and_wrap_with_the_player_skipping_interact() -> void:
	var w := _window(_view())
	w.step_tab(1)
	assert_eq(w.tab(), "combat")
	w.step_tab(-1)
	w.step_tab(-1)
	assert_eq(w.tab(), "fate", "wraps back past Overview; the player's sheet has no Interact tab")


func test_block_is_points_and_evade_a_share_in_the_combat_groups() -> void:
	var v := _view()
	v["combat"] = [{"key": "block", "label": "Block", "value": 3.91}, {"key": "evade", "label": "Evade", "value": 0.12},
		{"key": "resist:fire", "label": "Resistance: fire", "value": 14.0}]
	var w := _window(v)
	w.open_tab("combat")
	assert_false(str((_find(w, "Stat_block") as PanelContainer).accessibility_name).contains("%"), "block is points, not a share")
	assert_true(str((_find(w, "Stat_evade") as PanelContainer).accessibility_name).contains("12 %"))
	assert_true(_find(w, "Stat_resist_fire") != null, "typed resistances get their own group")


static func _formations() -> Dictionary:
	var nodes: Array = [{"n": 1, "polarity": "+", "words": "+12% art speed", "pos": [0, 0], "open": true, "unlock": 1, "art": "a1", "art_name": "Quick Cut", "icon": "", "slot": 0},
		{"n": 2, "polarity": "+", "words": "+10% damage", "pos": [1, 0], "open": true, "unlock": 1, "art": "", "art_name": "", "icon": "", "slot": -1},
		{"n": 3, "polarity": "-", "words": "+12% art cost", "pos": [2, 0], "open": false, "unlock": 2, "art": "", "art_name": "", "icon": "", "slot": -1}]
	var cur := {"id": "fx", "name": "Fixture Line", "name_vi": "Thử Trận", "grade": 0, "level": 1, "level_eff": 1, "max_level": 2, "strength": 1.0,
		"nodes": nodes, "links": [{"kind": "feed", "a": 2, "b": 1, "seconds": 0.8, "bend": 0.3, "open": true, "unlock": 1}], "figure": [],
		"open_nodes": 2, "total_nodes": 3, "reserve_share": 0.02, "idea": "", "taught_by": ""}
	return {"slots": 3, "set": "fx", "lay": true, "current": cur, "fuel": 1, "stones": 30, "reserved": 0.02, "reserve_cap": 0.9,
		"shares": {"laid": 1.0, "carried": 0.7, "blind": 0.5}, "event_waiting": false,
		"known": [{"id": "", "name": "Plain Row", "name_vi": "", "set": false, "can": true, "reason": "", "view": {"nodes": []}},
			{"id": "fx", "name": "Fixture Line", "name_vi": "Thử Trận", "set": true, "can": true, "reason": "", "view": cur},
			{"id": "big", "name": "Too Big", "name_vi": "", "set": false, "can": false, "reason": "5 nodes but 3 art slots", "view": cur}],
		"pool": [{"id": "a1", "name": "Quick Cut", "icon": "", "tags": [], "node": 1}, {"id": "a2", "name": "Heavy Palm", "icon": "", "tags": [], "node": 0}]}


func test_the_formation_editor_places_an_art_in_the_chosen_node() -> void:
	var v := _view()
	v["formations"] = _formations()
	var w := _window(v)
	w.open_tab("combat")
	var got: Array = []
	w.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	assert_true((_find(w, "Art_a2") as Button).disabled, "no node selected: an art cannot be placed yet")
	(_find(w, "Board") as FormationBoard).node_button(2).pressed.emit()
	(_find(w, "Art_a2") as Button).pressed.emit()
	assert_eq(got, [["place_diagram_art", [2, "a2"]]], "node 2, then the art")
	assert_true((_find(w, "Formation_big") as Button).disabled, "a formation that cannot be set is greyed")
	(_find(w, "Formation_plain") as Button).pressed.emit()
	assert_eq(got[1], ["set_diagram", [""]], "the Plain Row sets the default line")


func test_the_formation_editor_is_look_only_while_an_event_waits() -> void:
	var v := _view()
	var f := _formations()
	f["event_waiting"] = true
	v["formations"] = f
	var w := _window(v)
	w.open_tab("combat")
	assert_true((_find(w, "Formation_plain") as Button).disabled)
	assert_true((_find(w, "LayToggle") as Button).disabled)


# --- Stage 10C: C3 talent grade display (Character Stats rule 5 / AC-NT-39) & traits_view v2 -------------------------

func _mini_session(c: Character) -> GameSession:
	var gd := game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s: GameSession = track_session(GameSession.new(gd, llm, TestFixtures.tree()))
	s.ratings_background = false
	s.db = WorldDB.new()
	s.db.add("places", {"id": "loc_1", "name": "Test Vale", "kind": "village", "region_id": "", "qi": {"density": 1.0}})
	c.id = "p_test"
	c.location_id = "loc_1"
	s.player = c
	s.db.add("people", c.to_dict())
	return s


static func _talent_row(v: Dictionary, tid: String) -> Dictionary:
	for t in Array(v.get("talents", [])):
		if str(t.get("id", "")) == tid:
			return t
	return {}


func test_format_talent_grade_and_character_c3_cases_ac_nt_39() -> void:
	var gd := game_data()
	# Direct helper checks
	assert_eq(GameQuery.format_talent_grade("Thượng", "Trung", [{"name": "Genius", "value": 20.0}]),
		"Thượng (base Trung, Genius +20)")
	assert_eq(GameQuery.format_talent_grade("Trung", "Trung", []), "Trung")
	assert_eq(GameQuery.format_talent_grade("Thiên", "Thiên", [{"name": "Genius", "value": 20.0}]), "Thiên")
	assert_eq(GameQuery.format_talent_grade("Hạ", "Hạ", [{"name": "Dull-witted", "value": -20.0}]), "Hạ")
	assert_eq(GameQuery.format_talent_grade("Thượng", "Trung", []), "Thượng (base Trung)")

	# 1) base 45 + quick_minded 3 -> eff 65, "Thượng (base Trung, Genius +20)"
	var c1 := TestFixtures.character({"hoa": 60}, 45, 0)
	c1.npc_traits = {"talent": [{"id": "quick_minded", "tier": 3}]}
	var v1: Dictionary = GameQuery.character(_mini_session(c1))
	var t1: Dictionary = _talent_row(v1, "ngo_tinh")
	assert_near(float(t1.value), 65.0, 1e-6)
	assert_eq(int(t1.base), 45)
	assert_eq(str(t1.grade), "Thượng")
	assert_eq(str(t1.base_grade), "Trung")
	assert_eq(str(t1.grade_display), "Thượng (base Trung, Genius +20)")
	assert_eq(int(t1.bonus), 20)

	# 2) base 45 + 0 -> eff 45, "Trung"
	var c2 := TestFixtures.character({"hoa": 60}, 45, 0)
	var v2: Dictionary = GameQuery.character(_mini_session(c2))
	var t2: Dictionary = _talent_row(v2, "ngo_tinh")
	assert_near(float(t2.value), 45.0, 1e-6)
	assert_eq(str(t2.grade_display), "Trung")

	# 3) base 100 + 30 (quick_minded 3 + non-trait flat +10) -> eff 130, "Thiên"
	var c3 := TestFixtures.character({"hoa": 60}, 100, 0)
	c3.npc_traits = {"talent": [{"id": "quick_minded", "tier": 3}]}
	c3.tie_rows = [{"stat": "ngo_tinh", "value": 10.0, "source": "Test flat", "with": "m1"}]
	var v3: Dictionary = GameQuery.character(_mini_session(c3))
	var t3: Dictionary = _talent_row(v3, "ngo_tinh")
	assert_near(float(t3.value), 130.0, 1e-6)
	assert_eq(str(t3.grade_display), "Thiên")

	# 4) base 10 + slow_witted 3 -> eff 1, "Hạ"
	var c4 := TestFixtures.character({"hoa": 60}, 10, 0)
	c4.npc_traits = {"talent": [{"id": "slow_witted", "tier": 3}]}
	var v4: Dictionary = GameQuery.character(_mini_session(c4))
	var t4: Dictionary = _talent_row(v4, "ngo_tinh")
	assert_near(float(t4.value), 1.0, 1e-6)
	assert_eq(str(t4.grade_display), "Hạ")

	# 5) gear/tree/non-trait-only shift (55 + 10 -> 65, no talent tier) -> "Thượng (base Trung)"
	var c5 := TestFixtures.character({"hoa": 60}, 55, 0)
	c5.tie_rows = [{"stat": "ngo_tinh", "value": 10.0, "source": "Test flat", "with": "m1"}]
	var v5: Dictionary = GameQuery.character(_mini_session(c5))
	var t5: Dictionary = _talent_row(v5, "ngo_tinh")
	assert_near(float(t5.value), 65.0, 1e-6)
	assert_eq(str(t5.grade_display), "Thượng (base Trung)")
	assert_true(Array(t5.talent_tiers).is_empty())
	assert_true(gd.grade_name(65.0) == "Thượng")


func test_character_window_displays_c3_grade_text_on_talent_tile() -> void:
	var c := TestFixtures.character({"hoa": 60}, 45, 0)
	c.npc_traits = {"talent": [{"id": "quick_minded", "tier": 3}]}
	var v: Dictionary = GameQuery.character(_mini_session(c))
	var w := _window(v)
	var tile: PanelContainer = _find(w, "Talent_ngo_tinh") as PanelContainer
	assert_true(tile != null, "Talent_ngo_tinh tile exists")
	assert_eq(str(tile.accessibility_name), "Ngộ tính 65, Thượng (base Trung, Genius +20)")
	var found_note: bool = false
	for l in tile.find_children("*", "Label", true, false):
		if str((l as Label).text) == "Thượng (base Trung, Genius +20)":
			found_note = true
			assert_eq((l as Label).autowrap_mode, TextServer.AUTOWRAP_WORD_SMART, "C3 note wraps cleanly")
	assert_true(found_note, "Talent_ngo_tinh displays C3 grade_display text")


func test_traits_view_renders_all_ten_kinds_and_scoped_lines() -> void:
	var gd := game_data()
	var nt := {
		"personality": ["brave"],
		"calling": "strategist",
		"upbringing": "sect_raised",
		"talent": [{"id": "quick_minded", "tier": 3}],
		"path": ["sword_heart"],
		"lifestyle": "tea_master",
		"health": ["old_wound"],
		"coping": {"id": "drowns_in_wine", "refreshes": 3, "hardened": true},
		"fate": ["spirit_eyed"],
		"gained": [{"id": "scarred", "expires": 120, "target": ""}],
	}
	var rows: Array = GameQuery.traits_view(gd, nt)
	var groups: Array = rows.map(func(r): return str(r.group))
	assert_eq(groups, ["personality", "calling", "upbringing", "talent", "path", "lifestyle", "health", "coping", "fate", "gained"],
		"all 10 kinds in canonical order")
	var by_group := {}
	for r in rows:
		by_group[str(r.group)] = r
	# Talent uses tier name & tier_names_vi, and formats both talent add and tier rows
	assert_eq(str(by_group.talent.name), "Genius")
	assert_eq(str(by_group.talent.name_vi), "thiên tài")
	var t_lines: String = " | ".join(Array(by_group.talent.lines))
	assert_true(t_lines.contains("+20") and t_lines.contains("Ngộ tính"), "talent flat add formatted: %s" % t_lines)
	assert_true(t_lines.contains("+6%") and t_lines.contains("tu luyện"), "talent tier row formatted: %s" % t_lines)
	# Path scoped row appends [sword]
	var p_lines: String = " | ".join(Array(by_group.path.lines))
	assert_true(p_lines.contains("[sword]"), "scoped row shows [sword]: %s" % p_lines)
	# Hardened coping appends " (hardened)"
	assert_eq(str(by_group.coping.name), "Drowns in wine (hardened)")
	# Upbringing, lifestyle, health, gained dict entries resolve to catalogue names and stat lines
	assert_eq(str(by_group.upbringing.name), "Sect-raised")
	assert_eq(str(by_group.lifestyle.name), "Tea master")
	assert_eq(str(by_group.health.name), "Old wound")
	assert_eq(str(by_group.gained.name), "Scarred")
	assert_true(Array(by_group.gained.lines).size() > 0, "gained dict resolves rows")
	# Each row preserves the shape Illustrated.trait_chip expects (and builds a chip cleanly)
	for r in rows:
		for k in ["group", "id", "name", "name_vi", "icon", "lines", "leans"]:
			assert_true((r as Dictionary).has(k), "trait row has %s" % k)
		var chip: PanelContainer = auto_free(Illustrated.trait_chip(r))
		assert_true(chip != null)


# --- UI Art & Polish Pass: TIES contrast, top-cropped portraits, Vitals/Variant roots, 720p compact, Formations ---

func test_ties_links_use_dark_high_contrast_colors_on_parchment() -> void:
	var gd := game_data()
	LinkStyle.configure(gd.file("ui_hud").get("link_styles", {}))
	var v := _other()
	v.person.ties = [
		{"partner_id": "p_e", "partner": "Hạng Dạ Bội", "kinds": ["enmity"], "portrait": {}},
		{"partner_id": "p_f", "partner": "Lâm Dã Hạc", "kinds": ["friend"], "portrait": {}},
		{"partner_id": "p_r", "partner": "Cố Lăng Sương", "kinds": ["rival"], "portrait": {}},
	]
	var w := _window(v)
	var e_link: LinkButton = _find(w, "TieLink_p_e") as LinkButton
	var f_link: LinkButton = _find(w, "TieLink_p_f") as LinkButton
	var r_link: LinkButton = _find(w, "TieLink_p_r") as LinkButton
	assert_true(e_link != null and f_link != null and r_link != null, "all tie links exist")
	assert_eq(e_link.get_theme_color(&"font_color"), Color("#8E1B2A"), "enmity uses dark hostile crimson on parchment")
	assert_eq(f_link.get_theme_color(&"font_color"), Color("#1F6B3A"), "friend uses deep jade on parchment")
	assert_eq(r_link.get_theme_color(&"font_color"), Color("#2B2118"), "rival/neutral uses iron-gall ink on parchment")
	for lb in [e_link, f_link, r_link]:
		var col: Color = (lb as LinkButton).get_theme_color(&"font_color")
		assert_true(col.get_luminance() < 0.40, "dark ink/semantic link on light parchment (never pale white): %s" % col.to_html())
	assert_true(e_link.get_theme_color(&"font_color").srgb_to_linear().get_luminance() < 0.12, "hostile crimson has >= 4.5:1 WCAG contrast on parchment")
	assert_true(r_link.get_theme_color(&"font_color").srgb_to_linear().get_luminance() < 0.05, "neutral iron-gall ink has >= 9:1 WCAG contrast on parchment")


func test_portrait_frame_top_crops_tall_portraits_from_y_zero() -> void:
	var tall_img := Image.create(400, 600, false, Image.FORMAT_RGB8)
	var tall_tex := ImageTexture.create_from_image(tall_img)
	var frame: PanelContainer = auto_free(Illustrated.portrait_frame(tall_tex, Vector2(204, 204)))
	var art: TextureRect = frame.find_child("Art", true, false) as TextureRect
	assert_true(art != null, "portrait frame has Art TextureRect")
	assert_true(art.texture is AtlasTexture, "tall portrait in shorter frame uses top-cropped AtlasTexture")
	var at := art.texture as AtlasTexture
	assert_eq(at.region.position.y, 0.0, "crop is anchored at top (y = 0) so heads are never cut off")
	assert_near(at.region.size.x, 400.0, 0.5)
	assert_near(at.region.size.y, 400.0, 0.5, "square inner frame crops to 400x400 upper region")
	# Landscape art should not be vertically top-cropped into an AtlasTexture when top_crop is false
	var wide_tex := ImageTexture.create_from_image(Image.create(600, 300, false, Image.FORMAT_RGB8))
	var wide_frame: PanelContainer = auto_free(Illustrated.framed(wide_tex, Vector2(304, 154)))
	var wide_art: TextureRect = wide_frame.find_child("Art", true, false) as TextureRect
	assert_eq(wide_art.texture, wide_tex, "landscape painting keeps original texture")


func test_vitals_short_labels_large_numbers_and_variant_root_row() -> void:
	var v := _view()
	v["vitals"] = [
		{"key": "health", "label": "Health (khí huyết)", "value": 56407.0, "max": 56407.0},
		{"key": "dan_doc", "label": "Pill toxicity (đan độc)", "value": 12.0, "note": "pills −12 %"},
		{"key": "backlash", "label": "Heart demon (tâm ma)", "value": 5.0, "note": "backlash 8 %"},
	]
	v.roots["variants"] = [{"id": "bang", "name": "Ice [Băng]", "purity": 19.1, "origin": "transmutation", "lines": ["+19.1% cold damage"]}]
	v.breakdowns["health"] = {"total": 56407.0, "lines": ["base = 56407"]}
	var w := _window(v)
	var hp_tile: PanelContainer = _find(w, "Vital_health") as PanelContainer
	assert_true(hp_tile != null)
	assert_eq((hp_tile.find_child("TileLabel", true, false) as Label).text, "Health", "concise tile label")
	assert_eq((hp_tile.find_child("TileValue", true, false) as Label).text, "56,407 / 56,407", "large vital fits cleanly without ellipsis")
	assert_eq((hp_tile.find_child("TileValue", true, false) as Label).text_overrun_behavior, TextServer.OVERRUN_NO_TRIMMING)
	var hp_tip: Dictionary = hp_tile.get_meta(TooltipLayer.META, {})
	assert_eq(str(hp_tip.get("title", "")), "Health (khí huyết)", "full Hán-Việt label preserved in tooltip")
	assert_eq(((_find(w, "Vital_dan_doc") as Node).find_child("TileLabel", true, false) as Label).text, "Pill Toxicity")
	assert_eq(((_find(w, "Vital_backlash") as Node).find_child("TileLabel", true, false) as Label).text, "Heart demon")
	var vcard: PanelContainer = _find(w, "Variant_bang") as PanelContainer
	assert_true(vcard != null, "variant spirit root gets its own dedicated full-width card")
	assert_eq(vcard.size_flags_horizontal, Control.SIZE_EXPAND_FILL)
	assert_true(str(vcard.accessibility_name).contains("Ice [Băng]") and str(vcard.accessibility_name).contains("transmutation"))


func test_compact_720p_layout_scales_portrait_and_keeps_roots_and_vitals_side_by_side() -> void:
	var w: CharacterWindow = auto_free(CharacterWindow.new())
	w.compact = true
	add_child(w)
	w.show_view(_view(), "", false)
	var left: Control = _find(w, "LeftColumn") as Control
	var portrait: Control = _find(w, "Portrait") as Control
	var mid: Node = _find(w, "RootsAndVitals")
	var empty_traits: Node = _find(w, "EmptyTraitsRow")
	var can_cot_lbl: Label = (_find(w, "Talent_can_cot") as Node).find_child("TileLabel", true, false) as Label
	assert_true(left != null and left.custom_minimum_size.x <= 180.0, "compact portrait column scales down cleanly")
	assert_true(portrait != null and portrait.custom_minimum_size.y <= 120.0, "compact portrait shrinks so Thiên phú & Vitals fit above the fold")
	assert_true(mid is HBoxContainer, "compact layout keeps Linh căn and Vitals side by side above the fold")
	assert_true(empty_traits is HBoxContainer, "empty TRAITS collapses into a slim 1-line compact row at 720p")
	assert_true(can_cot_lbl != null and can_cot_lbl.text == "Căn cốt" and can_cot_lbl.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING,
		"Căn cốt label never truncates to Căn cố at 720p")


func test_header_omits_redundant_duplicate_character_name() -> void:
	for v in [_view(), _other()]:
		var w := _window(v)
		var meta: Node = _find(w, "HeaderMeta")
		assert_true(meta != null, "HeaderMeta row exists")
		for l in meta.find_children("*", "Label", true, false):
			assert_false((l as Label).text.contains(str(v.name)), "header meta omits duplicate character name: %s" % (l as Label).text)


func test_tiered_talent_medallions_render_roman_numeral_micro_badges() -> void:
	var gd := game_data()
	var nt := {
		"personality": ["brave"],
		"upbringing": "sect_raised",
		"talent": [{"id": "steady_heart", "tier": 3}, {"id": "keen_soul", "tier": 2}, {"id": "quick_minded", "tier": 1}],
	}
	var trait_rows: Array = GameQuery.traits_view(gd, nt)
	# Verify on NPC Interact tab
	var npc_v := _other()
	npc_v["traits"] = trait_rows
	var w_npc := _window(npc_v)
	var expected := {"steady_heart": "III", "keen_soul": "II", "quick_minded": "I"}
	for tid in expected:
		var chip: PanelContainer = _find(w_npc, "TraitChip_" + tid) as PanelContainer
		assert_true(chip != null, "NPC trait chip exists: %s" % tid)
		var badge: PanelContainer = chip.find_child("TierBadge", true, false) as PanelContainer
		var lbl: Label = chip.find_child("TierLabel", true, false) as Label
		assert_true(badge != null and lbl != null, "tiered talent has micro-badge: %s" % tid)
		assert_eq(lbl.text, str(expected[tid]), "Roman numeral matches tier for %s" % tid)
		var sb: StyleBoxFlat = badge.get_theme_stylebox(&"panel") as StyleBoxFlat
		assert_true(sb != null and sb.bg_color.r < 0.08 and sb.bg_color.g < 0.08 and sb.bg_color.b < 0.09,
			"TierBadge uses Art Bible s7.6 near-black #0B0D10 plate")
	# Untiered traits must NOT get a TierBadge
	var brave_chip: PanelContainer = _find(w_npc, "TraitChip_brave") as PanelContainer
	assert_true(brave_chip != null and brave_chip.find_child("TierBadge", true, false) == null, "personality trait has no tier badge")
	# Also verify on Player Overview tab
	var pv := _view()
	pv["traits"] = trait_rows
	var w_p := _window(pv)
	var p_badge: Label = (_find(w_p, "TraitChip_steady_heart") as Node).find_child("TierLabel", true, false) as Label
	assert_true(p_badge != null and p_badge.text == "III", "player Overview traits row also shows Roman tier pips")


func test_formation_and_art_cards_expand_and_wrap_without_truncation() -> void:
	var v := _view()
	v["formations"] = _formations()
	var w := _window(v)
	w.open_tab("combat")
	var f_card: Button = _find(w, "Formation_fx") as Button
	var a_card: Button = _find(w, "Art_a1") as Button
	var f_name: Label = f_card.find_child("FormationName", true, false) as Label
	var a_name: Label = a_card.find_child("ArtName", true, false) as Label
	var lay_btn: Button = _find(w, "LayToggle") as Button
	assert_eq(f_name.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART, "formation names wrap instead of ellipsizing")
	assert_eq(a_name.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART, "art names wrap instead of ellipsizing")
	assert_eq((f_name.get_parent() as Control).size_flags_horizontal, Control.SIZE_EXPAND_FILL, "formation text column expands to fill card")
	assert_eq((a_name.get_parent() as Control).size_flags_horizontal, Control.SIZE_EXPAND_FILL, "art text column expands to fill card")
	assert_true(a_card.custom_minimum_size.y >= 72.0, "art card gives enough vertical room so 'in node 1' clears bottom border")
	assert_true(lay_btn != null and lay_btn.size_flags_vertical == Control.SIZE_EXPAND_FILL and lay_btn.custom_minimum_size.y >= 56.0,
		"Lay when foreseen toggle matches full height of the 4-tile Prices strip")


func test_active_tab_shows_antique_brass_border_and_lit_wood_fill() -> void:
	var w := _window(_view())
	var ov: Button = _find(w, "Tab_overview") as Button
	var ft: Button = _find(w, "Tab_fate") as Button
	assert_true(ov != null and ft != null, "section tabs exist")
	assert_true(ov.button_pressed and not ft.button_pressed, "Overview starts active")
	var prs: StyleBoxFlat = ov.get_theme_stylebox(&"pressed") as StyleBoxFlat
	var norm: StyleBoxFlat = ov.get_theme_stylebox(&"normal") as StyleBoxFlat
	assert_true(prs != null and norm != null, "explicit active and inactive tab styleboxes set")
	assert_eq(prs.border_color, Color("#C9A25A"), "active tab uses antique-brass #C9A25A highlight border")
	assert_eq(prs.border_width_left, 2, "active tab border is crisp 2 px")
	assert_eq(prs.bg_color, Color("#422819"), "active tab uses lit wood fill")
	assert_eq(norm.border_width_left, 1, "inactive tab border stays 1 px")
	w.open_tab("fate")
	assert_true((_find(w, "Tab_fate") as Button).button_pressed, "opening Fate & life activates its tab")
	assert_false((_find(w, "Tab_overview") as Button).button_pressed, "Overview deactivates")


func test_open_cong_phap_chooser_highlights_target_slot_card_with_brass_rim() -> void:
	var w := _window(_view())
	(_find(w, "Change_aux_0") as Button).pressed.emit()
	var active_card: PanelContainer = _find(w, "SlotCard_aux_0") as PanelContainer
	var other_card: PanelContainer = _find(w, "SlotCard_main_0") as PanelContainer
	var active_btn: Button = _find(w, "Change_aux_0") as Button
	assert_true(active_card != null and other_card != null, "slot cards exist")
	var act_sb: StyleBoxFlat = active_card.get_theme_stylebox(&"panel") as StyleBoxFlat
	var oth_sb: StyleBoxFlat = other_card.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_eq(act_sb.border_color, Color("#C9A25A"), "target slot card gets antique-brass border")
	assert_eq(act_sb.border_width_left, 2, "target slot card border is 2 px")
	assert_true(act_sb.bg_color.get_luminance() > oth_sb.bg_color.get_luminance(), "target slot card has subtle warm highlight")
	assert_eq(oth_sb.border_width_left, 1, "non-target slot card keeps 1 px border")
	var btn_sb: StyleBoxFlat = active_btn.get_theme_stylebox(&"normal") as StyleBoxFlat
	assert_true(btn_sb != null and btn_sb.border_color == Color("#C9A25A") and btn_sb.border_width_left == 2,
		"active slot Change button matches 2 px brass highlight")
	assert_true(w.cancel_inline(), "Esc closes chooser")
	var reset_sb: StyleBoxFlat = (_find(w, "SlotCard_aux_0") as PanelContainer).get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_eq(reset_sb.border_width_left, 1, "closing chooser clears slot card highlight")


func test_fate_lifespan_breakdown_renders_aligned_label_and_value_columns() -> void:
	var p_total: Dictionary = CharacterWindow.parse_breakdown_line("Thọ nguyên = 120")
	assert_eq(p_total, {"label": "Thọ nguyên", "value": "120", "is_step": false})
	var p_base: Dictionary = CharacterWindow.parse_breakdown_line("    Luyện Khí lifespan                 = 120")
	assert_eq(p_base, {"label": "Luyện Khí lifespan", "value": "120", "is_step": true})
	var p_add: Dictionary = CharacterWindow.parse_breakdown_line("    Longevity pill                     +20  -> 140")
	assert_eq(p_add, {"label": "Longevity pill", "value": "+20 → 140", "is_step": true})
	var p_mul: Dictionary = CharacterWindow.parse_breakdown_line("    Trait (+10.0%)                     x1.1  -> 154")
	assert_eq(p_mul, {"label": "Trait (+10.0%)", "value": "×1.1 → 154", "is_step": true})

	var v := _view()
	v.breakdowns["lifespan"] = {
		"total": 140.0,
		"lines": [
			"Thọ nguyên = 140",
			"    Luyện Khí lifespan                 = 120",
			"    Longevity pill                     +20  -> 140",
		],
	}
	var w := _window(v)
	w.open_tab("fate")
	var bd_col: Node = _find(w, "LifespanBreakdown")
	assert_true(bd_col != null and bd_col.get_child_count() == 3, "each breakdown line is its own aligned row")
	var r0: HBoxContainer = _find(w, "LifespanBreakdownRow_0") as HBoxContainer
	var r1: HBoxContainer = _find(w, "LifespanBreakdownRow_1") as HBoxContainer
	var r2: HBoxContainer = _find(w, "LifespanBreakdownRow_2") as HBoxContainer
	assert_eq((r0.find_child("BreakdownLabel", true, false) as Label).text, "Thọ nguyên")
	assert_eq((r0.find_child("BreakdownValue", true, false) as Label).text, "140")
	assert_eq((r1.find_child("BreakdownLabel", true, false) as Label).text, "Luyện Khí lifespan")
	assert_eq((r1.find_child("BreakdownValue", true, false) as Label).text, "120")
	assert_eq((r2.find_child("BreakdownLabel", true, false) as Label).text, "Longevity pill")
	assert_eq((r2.find_child("BreakdownValue", true, false) as Label).text, "+20 → 140")
	for r in [r0, r1, r2]:
		var val_lbl: Label = (r as Node).find_child("BreakdownValue", true, false) as Label
		assert_eq(val_lbl.horizontal_alignment, HORIZONTAL_ALIGNMENT_RIGHT, "breakdown values align cleanly in right column")


func test_tab_of_maps_both_gear_and_equipment_to_equipment_tab() -> void:
	assert_true(CharacterWindow.SECTIONS.has("gear"), "gear remains canonical section id")
	assert_eq(CharacterWindow.tab_of("gear"), "equipment")
	assert_eq(CharacterWindow.tab_of("equipment"), "equipment")
	assert_eq(CharacterWindow.tab_of("Equipment"), "equipment")
	assert_eq(CharacterWindow.tab_of("GEAR"), "equipment")
	assert_eq(CharacterWindow.tab_of("dao_do"), "equipment")
	assert_eq(CharacterWindow.tab_of("overview"), "overview")
	assert_eq(CharacterWindow.tab_of("unknown"), "")
	var w_eq: CharacterWindow = auto_free(CharacterWindow.new())
	add_child(w_eq)
	w_eq.show_view(_view(), "equipment", false)
	assert_eq(w_eq.tab(), "equipment", "--open-window=character:equipment opens Equipment tab")
	assert_true(w_eq.section_keys().has("gear"), "Equipment tab renders gear section")
	assert_true((_find(w_eq, "Tab_equipment") as Button).button_pressed, "Equipment tab toggle is active")
	var w_gear: CharacterWindow = auto_free(CharacterWindow.new())
	add_child(w_gear)
	w_gear.show_view(_view(), "gear", false)
	assert_eq(w_gear.tab(), "equipment", "--open-window=character:gear also opens Equipment tab")
	var w_jump := _window(_view())
	assert_eq(w_jump.tab(), "overview")
	w_jump.jump_to("equipment")
	assert_eq(w_jump.tab(), "equipment", "jump_to('equipment') switches to Equipment tab")


func test_character_gear_includes_icon_and_equipment_tab_displays_icon_tiles() -> void:
	var c := TestFixtures.character({"hoa": 60}, 45, 0)
	var s := _mini_session(c)
	s.items = ItemFactory.new(game_data())
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var sword: Dictionary = s.items.artifact(rng, 0, 1, "kim", "phi_kiem")
	sword["id"] = "it_sw_1"
	sword["name"] = "Thanh Phong Kiếm"
	sword["owner_id"] = c.id
	s.db.add("items", sword)
	c.equipped.append("it_sw_1")
	var v: Dictionary = GameQuery.character(s)
	assert_eq(Array(v.gear).size(), 1)
	var gear_icon: String = str(v.gear[0].get("icon", ""))
	assert_true(gear_icon.ends_with("artifact_phi_kiem.png"), "GameQuery.character attaches item.icon to gear rows: %s" % gear_icon)
	var w := _window(v)
	w.open_tab("equipment")
	var g_icon: PanelContainer = _find(w, "GearIcon") as PanelContainer
	assert_true(g_icon != null, "Equipment tab renders compact GearIcon tile beside equipped gear row")
	assert_eq(g_icon.custom_minimum_size, Vector2(24, 24))
	var g_tex: TextureRect = g_icon.find_child("Icon", true, false) as TextureRect
	assert_true(g_tex != null and g_tex.texture != null, "GearIcon carries painted artifact texture")
	var found_name: bool = false
	for l in g_icon.get_parent().find_children("*", "Label", true, false):
		if str((l as Label).text) == "Thanh Phong Kiếm":
			found_name = true
	assert_true(found_name, "equipped gear row preserves item name text")


func test_known_unslotted_cong_phap_rows_display_24px_tech_icon_tiles() -> void:
	var v := _view()
	v.known[1]["icon"] = "res://assets/icons/techniques/tech_main_moc_low.png"
	v.known[2]["icon"] = ""
	var w := _window(v)
	var icons: Array = w.find_children("KnownTechIcon", "PanelContainer", true, false)
	assert_eq(icons.size(), 1, "only non-empty known unslotted tech.icon renders a compact tile")
	var tile: PanelContainer = icons[0] as PanelContainer
	assert_eq(tile.custom_minimum_size, Vector2(24, 24), "known unslotted technique icon tile is 24x24")
	var tr_node: TextureRect = tile.find_child("Icon", true, false) as TextureRect
	assert_true(tr_node != null and tr_node.texture != null, "KnownTechIcon carries painted technique texture")


func test_125_scale_mid_layout_h_reduces_portrait_height_above_fold() -> void:
	var w_full: CharacterWindow = auto_free(CharacterWindow.new())
	w_full.layout_h = 1080.0
	add_child(w_full)
	w_full.show_view(_view(), "", false)
	var p_full: Control = _find(w_full, "Portrait") as Control
	assert_eq(p_full.custom_minimum_size.y, CharacterWindow.PORTRAIT_H_FULL, "full 1080p layout keeps PORTRAIT_H_FULL portrait")

	var w_125: CharacterWindow = auto_free(CharacterWindow.new())
	w_125.layout_h = 864.0   # 1920x1080 at --ui-scale=125 -> 1536x864
	add_child(w_125)
	w_125.show_view(_view(), "", false)
	var p_125: Control = _find(w_125, "Portrait") as Control
	assert_eq(p_125.custom_minimum_size.y, CharacterWindow.PORTRAIT_H_MID, "non-compact layout_h < 920 shrinks portrait to PORTRAIT_H_MID")

	var w_compact: CharacterWindow = auto_free(CharacterWindow.new())
	w_compact.compact = true
	w_compact.layout_h = 720.0
	add_child(w_compact)
	w_compact.show_view(_view(), "", false)
	var p_compact: Control = _find(w_compact, "Portrait") as Control
	assert_eq(p_compact.custom_minimum_size.y, CharacterWindow.PORTRAIT_H_COMPACT, "compact 720p layout keeps PORTRAIT_H_COMPACT (118 px) portrait")
	var compact_aspect: float = p_compact.custom_minimum_size.x / maxf(1.0, p_compact.custom_minimum_size.y)
	assert_near(compact_aspect, 0.78, 0.04, "compact portrait preserves 3:4 aspect ratio (w/h = %.3f)" % compact_aspect)


func test_lifespan_warning_uses_themed_badge_without_raw_emoji_and_inventory_drops_sword_emoji() -> void:
	var v := _view()
	v["age"] = 115.0
	v["lifespan"] = 120.0
	var w := _window(v)
	for lbl in w.find_children("*", "Label", true, false):
		assert_false((lbl as Label).text.contains("⌛"), "CharacterWindow has no raw hourglass emoji: %s" % (lbl as Label).text)
	var badge: PanelContainer = _find(w, "LifespanWarnBadge") as PanelContainer
	assert_true(badge != null and w.header.is_ancestor_of(badge), "low lifespan displays themed warning badge in header")
	var blbl: Label = _find(badge, "LifespanWarnLabel") as Label
	assert_true(blbl != null and blbl.text.contains("low"), "warning badge reads [!] low")
	var sb: StyleBoxFlat = badge.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_true(sb != null and sb.bg_color == Illustrated.CINNABAR and sb.border_color == Illustrated.BRASS,
		"warning badge uses themed cinnabar-and-brass palette")

	var inv: InventoryWindow = auto_free(InventoryWindow.new())
	add_child(inv)
	inv.show_view({"stones": 100, "gear": {"base_used": 0, "base_total": 5, "extra_used": 0, "extra_limit": 0, "unslotted": 0},
		"slots": [{"slot": "weapon", "size": 1, "items": []}], "items": []}, "", false)
	for lbl in inv.find_children("*", "Label", true, false):
		var t: String = (lbl as Label).text
		assert_false(t.contains("⚔"), "InventoryWindow has no raw sword emoji: %s" % t)
	var etch: TextureRect = _find(inv, "SocketEtch") as TextureRect
	assert_true(etch != null and etch.texture != null, "empty weapon socket renders clean etched TextureRect icon")


func test_125_scale_vitals_row_3_fits_above_fold_and_caches_fallback_icons() -> void:
	var v := _view()
	v["vitals"] = [
		{"key": "health", "label": "Health (khí huyết)", "value": 420.0, "max": 420.0},
		{"key": "linh_luc", "label": "Linh lực", "value": 360.0, "max": 360.0},
		{"key": "than_thuc", "label": "Thần thức", "value": 120.0},
		{"key": "vitality", "label": "Vitality", "value": 100.0},
		{"key": "dan_doc", "label": "Pill toxicity (đan độc)", "value": 12.0, "note": "pills −12 %"},
		{"key": "backlash", "label": "Heart demon (tâm ma)", "value": 5.0, "note": "backlash 8 %"},
	]
	var gd := GameData.load_from("res://assets/data")
	var built: Dictionary = RosewoodTheme.build(gd.file("ui_hud").get("theme", {}), {}, "paper")
	var w: CharacterWindow = auto_free(CharacterWindow.new())
	w.theme = built.theme
	w.layout_h = 864.0   # 1920x1080 @ 125% -> 1536x864
	w.size = Vector2(940.0, 720.0)
	add_child(w)
	w.show_view(v, "", false)
	await get_tree().process_frame
	await get_tree().process_frame
	var scroll_bottom: float = w.scroll.get_global_rect().end.y
	for vkey in ["Vital_dan_doc", "Vital_backlash"]:
		var tile: Control = _find(w, vkey) as Control
		assert_true(tile != null, "%s exists" % vkey)
		assert_true(tile.get_global_rect().end.y <= scroll_bottom + 0.5,
			"%s bottom (%.1f) sits cleanly above 125%% fold (scroll=%.1f)" % [vkey, tile.get_global_rect().end.y, scroll_bottom])

	var probe := "res://assets/icons/nonexistent_cache_probe.png"
	CharacterWindow._icon_fallback_cache.erase(probe)
	assert_true(CharacterWindow._load_icon_tex(probe) == null, "missing fallback icon returns null cleanly")
	assert_true(CharacterWindow._icon_fallback_cache.has(probe), "missing icon lookup is recorded in static fallback cache")
	CharacterWindow._icon_fallback_cache.erase(probe)


func test_combat_tab_polish_board_focus_rings_linear_icons_and_4col_grids() -> void:
	var v := _view()
	v["formations"] = _formations()
	v["combat"] = [
		{"key": "ward_points", "label": "Ward points", "value": 244.0},
		{"key": "ward_layer", "label": "Ward layer", "value": 1.0},
		{"key": "block", "label": "Block", "value": 3.91},
		{"key": "evade", "label": "Evade", "value": 0.12},
	]
	var w := _window(v)
	w.open_tab("combat")

	# 1. Warm obsidian-walnut BoardFrame and generous non-compact Board.node_px >= 30.0
	var board: FormationBoard = _find(w, "Board") as FormationBoard
	var board_frame: PanelContainer = _find(w, "BoardFrame") as PanelContainer
	assert_true(board != null and board_frame != null, "Board and BoardFrame exist")
	assert_true(board.node_px >= 30.0, "non-compact Board uses generous medallion radius >= 30 px: %.1f" % board.node_px)
	var bf_sb: StyleBoxFlat = board_frame.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_true(bf_sb != null and bf_sb.bg_color == Color("#140E0B"), "BoardFrame uses warm obsidian-walnut #140E0B")

	# 2. High-contrast double focus rings (RosewoodTheme.focus_ring) on _formation_card, _art_card, and LayToggle
	var f_card: Button = _find(w, "Formation_fx") as Button
	var f_plain: Button = _find(w, "Formation_plain") as Button
	var a_card: Button = _find(w, "Art_a1") as Button
	var lay_btn: Button = _find(w, "LayToggle") as Button
	for btn in [f_card, f_plain, a_card, lay_btn]:
		var b: Button = btn as Button
		assert_true(b != null, "interactive combat tab button exists")
		var norm_sb: StyleBox = b.get_theme_stylebox(&"normal")
		var foc_sb: StyleBoxTexture = b.get_theme_stylebox(&"focus") as StyleBoxTexture
		assert_true(norm_sb != null and foc_sb != null, "%s has normal and double-ring focus styleboxes" % b.name)
		assert_false(foc_sb.draw_center, "%s double focus ring is transparent-center (never washes out button fill)" % b.name)
		assert_eq(foc_sb.get_meta(&"ring_outer"), Illustrated.BONE, "%s focus outer ring is warm bone #E8D9B5" % b.name)
		assert_eq(foc_sb.get_meta(&"ring_inner"), RosewoodTheme.FOCUS_INNER, "%s focus inner ring is dark ink #1C120C" % b.name)

	# 3. Sharp TEXTURE_FILTER_LINEAR on art icons in Arts
	var arts_col: Node = _find(w, "Arts")
	assert_true(arts_col != null, "Arts column exists")
	var art_texs: Array = arts_col.find_children("*", "TextureRect", true, false)
	assert_true(art_texs.size() >= 2, "Arts column contains art icon TextureRects")
	for tr_node in art_texs:
		assert_eq((tr_node as TextureRect).texture_filter, CanvasItem.TEXTURE_FILTER_LINEAR,
			"art icons use TEXTURE_FILTER_LINEAR for razor-sharp 128px rendering")

	# 4. 4-column Prices and Combat numbers grids at non-compact width, with LayToggle matching tile height (>= 56 px)
	var prices: GridContainer = _find(w, "Prices") as GridContainer
	assert_true(prices != null and prices.columns == 4, "Prices grid has 4 columns at non-compact width")
	assert_true(lay_btn.size_flags_vertical == Control.SIZE_EXPAND_FILL and lay_btn.custom_minimum_size.y >= 56.0,
		"LayToggle matches Prices tile height >= 56 px")
	for child in prices.get_children():
		if child is Control:
			assert_true((child as Control).custom_minimum_size.y >= 56.0, "every Prices cell has uniform min height >= 56 px")
	var combat_grid: GridContainer = _find(w, "CombatGroup_Defence") as GridContainer
	assert_true(combat_grid != null and combat_grid.columns == 4, "Combat numbers group uses 4 columns at non-compact width")


func test_combat_tab_esc_clears_selected_node_and_closed_node_cannot_be_selected() -> void:
	var v := _view()
	v["formations"] = _formations()
	var w := _window(v)
	w.open_tab("combat")
	var board: FormationBoard = _find(w, "Board") as FormationBoard
	assert_true(board != null)

	# Node 3 in _formations() is closed (open = false, unlock = 2): clicking it must NOT select it
	var closed_btn: Button = board.node_button(3)
	assert_true(closed_btn != null, "closed node button exists for tooltip/focus")
	assert_true(closed_btn.has_meta(TooltipLayer.META), "closed node keeps its unlock tooltip")
	closed_btn.pressed.emit()
	assert_true(_find(w, "NodeSelectedHint") == null, "clicking a closed L<n> node does not select it")
	assert_true((_find(w, "Art_a2") as Button).disabled, "art cards remain disabled after clicking closed node")

	# Clicking open Node 1 selects it, shows clear click-to-place/move cues, and Esc (cancel_inline) clears it
	board.node_button(1).pressed.emit()
	assert_true(_find(w, "NodeSelectedHint") != null, "clicking open node 1 selects it")
	var a2_where: Label = (_find(w, "Art_a2") as Node).find_child("ArtWhere", true, false) as Label
	assert_true(a2_where != null and a2_where.text.contains("plain slot") and a2_where.text.contains("click to place"),
		"art card shows clear place affordance while preserving plain slot substring: %s" % a2_where.text)
	var empty_btn: Button = _find(w, "EmptyNode") as Button
	assert_true(empty_btn != null, "EmptyNode button appears for occupied selected node")
	var empty_foc: StyleBoxTexture = empty_btn.get_theme_stylebox(&"focus") as StyleBoxTexture
	assert_true(empty_foc != null and not empty_foc.draw_center, "EmptyNode uses transparent double focus ring")

	assert_true(w.cancel_inline(), "Esc (cancel_inline) clears _sel_node first")
	assert_true(_find(w, "NodeSelectedHint") == null, "selection hint disappears after Esc")
	assert_true((_find(w, "Art_a2") as Button).disabled, "art cards return to disabled after Esc")
	assert_false(w.cancel_inline(), "second Esc returns false with nothing inline left")

	# Selecting occupied node 1 and pressing Delete emits place_diagram_art([1, ""]) and clears selection
	var got: Array = []
	w.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	(_find(w, "Board") as FormationBoard).node_button(1).pressed.emit()
	var del_ev := InputEventKey.new()
	del_ev.pressed = true
	del_ev.physical_keycode = KEY_DELETE
	w._unhandled_input(del_ev)
	assert_eq(got, [["place_diagram_art", [1, ""]]], "Delete empties the selected occupied node")
	assert_true(_find(w, "NodeSelectedHint") == null, "Delete clears selection after emptying")

	# Zero raw OS emojis on Combat Tab labels (including look-only and Guard Inspector trivial guard warning)
	v["talisman_pouch"] = {
		"slotted_combat": [], "slot_cap": 2, "fight_stock_cap": 3,
		"slotted_phu_bao": {"item_id": "pb1", "name": "Seal", "tier": 2, "charges": 2, "max_charges": 3, "guard_spec": []},
		"owned_combat": [], "owned_phu_baos": [], "realm_index": 0,
	}
	w.show_view(v, "formation", true)
	w.set_guard_inspector_open(true, "phu_bao")
	for lbl in w.find_children("*", "Label", true, false):
		var lt: String = (lbl as Label).text
		assert_false(lt.contains("🔒") or lt.contains("⚠"), "Combat Tab label has no raw OS emoji: %s" % lt)


func test_combat_tab_five_phases_feed_pills_have_zero_overlap_at_1080p_and_720p() -> void:
	# Construct Five Phases geometry (5 outer open links + 5 inner closed L4 star links)
	var nodes: Array = []
	for i in 5:
		var ang: float = deg_to_rad(-90.0 + 72.0 * float(i))
		nodes.append({"n": i + 1, "polarity": "+", "words": "+10%", "pos": [cos(ang), sin(ang)], "open": true, "unlock": 1, "icon": ""})
	var links: Array = []
	for i in 5:
		links.append({"kind": "feed", "a": i + 1, "b": ((i + 1) % 5) + 1, "seconds": 1.6, "bend": 0.12, "open": true, "unlock": 1})
		links.append({"kind": "feed", "a": i + 1, "b": ((i + 2) % 5) + 1, "seconds": 1.0, "bend": 0.0, "open": false, "unlock": 4})
	var diagram := {"nodes": nodes, "links": links, "figure": [{"shape": "circle", "c": [0, 0], "r": 1.0}]}

	for spec in [[Vector2(620, 320), 34.0, "1080p"], [Vector2(700, 220), 21.0, "720p"]]:
		var fb: FormationBoard = auto_free(FormationBoard.new())
		fb.size = spec[0]
		fb.node_px = float(spec[1])
		add_child(fb)
		fb.show_view(diagram)
		fb.queue_redraw()
		await get_tree().process_frame
		await get_tree().process_frame
		assert_eq(fb.active_feed_node(), 0, "%s active_feed_node is 0 at rest" % spec[2])
		assert_true(fb.feed_label_rects().is_empty(), "%s hides all feed number boxes at rest (got %d)" % [spec[2], fb.feed_label_rects().size()])

		# Hovering Node 1 reveals ONLY Node 1's 4 connected links (2 outer 1.6s + 2 inner L4), not all 10
		fb.set_hovered_node(1)
		fb.queue_redraw()
		await get_tree().process_frame
		await get_tree().process_frame
		assert_eq(fb.active_feed_node(), 1, "%s active_feed_node tracks hovered node 1" % spec[2])
		var rects: Array[Rect2] = fb.feed_label_rects()
		assert_eq(rects.size(), 4, "%s shows only node 1's 4 connected feed pills (got %d)" % [spec[2], rects.size()])
		var bounds := Rect2(Vector2.ZERO, fb.size)
		for i in rects.size():
			assert_true(bounds.encloses(rects[i]), "%s pill %d stays inside board bounds" % [spec[2], i])
			for j in range(i + 1, rects.size()):
				assert_false(rects[i].intersects(rects[j]), "%s feed pills %d and %d must not overlap" % [spec[2], i, j])
			for n_idx in range(1, 6):
				var nr: Rect2 = fb.node_rect(n_idx)
				var nc: Vector2 = nr.get_center()
				var visual_r: float = minf(fb.node_px, nr.size.x * 0.5)
				var closest := Vector2(clampf(nc.x, rects[i].position.x, rects[i].end.x), clampf(nc.y, rects[i].position.y, rects[i].end.y))
				assert_true(closest.distance_to(nc) >= visual_r, "%s pill %d must not overlap node %d circle" % [spec[2], i, n_idx])

		# Clearing hover hides all feed number boxes again
		fb.set_hovered_node(0)
		fb.queue_redraw()
		await get_tree().process_frame
		await get_tree().process_frame
		assert_eq(fb.active_feed_node(), 0, "%s active_feed_node returns to 0 after hover clears" % spec[2])
		assert_true(fb.feed_label_rects().is_empty(), "%s hides feed pills again once hover clears" % spec[2])

	# Hovering a placed art card in YOUR ARTS highlights its formation node on the Combat Tab board
	var v: Dictionary = _view()
	v["formations"] = _formations()
	var w := _window(v)
	w.open_tab("combat")
	var cboard: FormationBoard = _find(w, "Board") as FormationBoard
	var art1: Button = _find(w, "Art_a1") as Button
	assert_true(cboard != null and art1 != null)
	assert_eq(cboard.active_feed_node(), 0, "Combat Tab board starts at rest with no active feed node")
	art1.mouse_entered.emit()
	assert_eq(cboard.active_feed_node(), 1, "hovering placed Art_a1 illuminates node 1 on board")
	art1.mouse_exited.emit()
	assert_eq(cboard.active_feed_node(), 0, "leaving placed Art_a1 clears board hover")


func test_suffix_leader_title_displays_in_character_window_subtitle() -> void:
	var v: Dictionary = _other()
	v["name"] = "Thái Lê Tuyết"
	v["sect"] = "Lê Hoa Am"
	v["rank"] = "sect head (tông chủ)"
	var w := _window(v)
	var labels_en: PackedStringArray = []
	for lbl in w.body.find_children("*", "Label", true, false):
		labels_en.append((lbl as Label).text)
	var joined_en: String = "\n".join(labels_en)
	assert_true(
		joined_en.contains("Lê Hoa Am, Abbess (Am Chủ)"),
		"EN/bilingual subtitle resolves suffix title 'Abbess (Am Chủ)': %s" % joined_en
	)
	assert_false(joined_en.contains("sect head (tông chủ)"), "generic 'sect head (tông chủ)' replaced")

	var gd: GameData = game_data()
	var loc_vi := Loc.new(gd.file("l10n_config"), TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd)
	loc_vi.set_locale("vi")
	w.loc = loc_vi
	w.show_view(v, "", false)
	var labels_vi: PackedStringArray = []
	for lbl in w.body.find_children("*", "Label", true, false):
		labels_vi.append((lbl as Label).text)
	var joined_vi: String = "\n".join(labels_vi)
	assert_true(
		joined_vi.contains("Lê Hoa Am, Am Chủ"),
		"VI subtitle resolves suffix title 'Am Chủ': %s" % joined_vi
	)


func test_compact_talent_note_uses_signed_direction_arrows_for_penalty_bonus_and_zero() -> void:
	# Codex P2-13: negative penalty crossing a grade boundary must render '↓' (NEVER '↑')
	var neg_drop: String = CharacterWindow._compact_talent_note({
		"id": "ngo_tinh", "name": "Ngộ tính", "base": 62.0, "value": 56.0,
		"base_grade": "Thượng", "grade": "Trung", "bonus": -6,
	})
	assert_eq(neg_drop, "Trung ↓", "negative penalty crossing grade boundary shows downward arrow")
	assert_false(neg_drop.contains("↑"), "negative penalty never shows upward arrow")

	# Positive bonus (crossing grade boundary and within same grade) renders '↑'
	assert_eq(
		CharacterWindow._compact_talent_note({
			"id": "can_cot", "name": "Căn cốt", "base": 55.0, "value": 65.0,
			"base_grade": "Trung", "grade": "Thượng", "bonus": 10,
		}),
		"Thượng ↑",
		"positive bonus crossing grade boundary shows upward arrow"
	)
	assert_eq(
		CharacterWindow._compact_talent_note({
			"id": "khi_van", "name": "Khí vận", "base": 45.0, "value": 49.0,
			"base_grade": "Trung", "grade": "Trung", "bonus": 4,
		}),
		"Trung ↑",
		"positive bonus within same grade shows upward arrow"
	)

	# Zero bonus with unchanged grade renders plain grade without arrow
	var zero_plain: String = CharacterWindow._compact_talent_note({
		"id": "dao_tam", "name": "Đạo tâm", "base": 50.0, "value": 50.0,
		"base_grade": "Trung", "grade": "Trung", "bonus": 0,
	})
	assert_eq(zero_plain, "Trung", "zero bonus renders plain grade without arrow")
	assert_false(zero_plain.contains("↑") or zero_plain.contains("↓"), "zero bonus has no arrow glyph")

	# Numeric fallback when bonus omitted (value < base -> '↓'; rank drop with bonus == 0 -> '↓')
	assert_eq(
		CharacterWindow._compact_talent_note({"base": 62.0, "value": 56.0, "base_grade": "Thượng", "grade": "Trung", "bonus": 0}),
		"Trung ↓",
		"value < base falls back to downward arrow"
	)
	assert_eq(
		CharacterWindow._compact_talent_note({"base_grade": "Thượng", "grade": "Trung", "bonus": 0}),
		"Trung ↓",
		"grade rank drop without numeric delta falls back to downward arrow"
	)

	# Live compact tile rendering reflects signed arrows accurately
	var v: Dictionary = _view()
	v["talents"] = [
		{"id": "ngo_tinh", "name": "Ngộ tính", "base": 62.0, "value": 56.0, "base_grade": "Thượng", "grade": "Trung", "bonus": -6},
		{"id": "can_cot", "name": "Căn cốt", "base": 55.0, "value": 65.0, "base_grade": "Trung", "grade": "Thượng", "bonus": 10},
		{"id": "dao_tam", "name": "Đạo tâm", "base": 50.0, "value": 50.0, "base_grade": "Trung", "grade": "Trung", "bonus": 0},
	]
	var w: CharacterWindow = auto_free(CharacterWindow.new())
	w.compact = true
	add_child(w)
	w.show_view(v, "", false)
	var neg_lbl: Label = (_find(w, "Talent_ngo_tinh") as Node).find_child("TileNote", true, false) as Label
	var pos_lbl: Label = (_find(w, "Talent_can_cot") as Node).find_child("TileNote", true, false) as Label
	var zero_lbl: Label = (_find(w, "Talent_dao_tam") as Node).find_child("TileNote", true, false) as Label
	assert_eq(neg_lbl.text, "Trung ↓", "live compact tile shows 'Trung ↓' for penalty")
	assert_eq(pos_lbl.text, "Thượng ↑", "live compact tile shows 'Thượng ↑' for positive bonus")
	assert_eq(zero_lbl.text, "Trung", "live compact tile shows plain 'Trung' for zero bonus")





