extends DaoTestSuite
## Unit & Integration tests for Milestone 2 Progression Edges Story 006 (`m2-pe-006`):
## - AC-1: Character Sheet *Fate & life* tab Pillar 2 visibility (QR/FE/CF/NS protagonist gate bonus +
##   co_duyen_left / co_duyen_limit; hidden at DT r=4, NPC sheets, and edge==false) & itemized
##   KIND_PERK Breakthrough Preview tooltips from structured `Breakdown.to_dict().steps` via `TooltipLayer.set_tip()`.
## - AC-2: Interactive Birth & Succession Destiny Perk picker (3 Fated / 8 Self-made / 3 + perk_extra Continue),
##   GameMenu & SuccessionScreen `defer_perk_pick: true`, SuccessionScreen `unheld_perks` clamping,
##   reload-safe resume banner with zero reroll, TurnController `"Choose Destiny Perk"` gate, and
##   off-thread `BackgroundCall` `commit_perk()` execution.
## - AC-3: Keyboard/gamepad grid navigation & focus trapping, `EscRouter.pick()` unwind, Godot 4.7.1
##   `AccessibilityServer.LIVE_POLITE` / `LIVE_ASSERTIVE`, `FEATURE_IME`-guarded text input checks,
##   Reduced Motion `offset_transform_enabled` guard, zero built-in tooltips, and 720p/1080p layout bounds.
##
## Spec: design/gdd/progression-edges.md (#11 Rules 4, 8c-d, PE-B01..PE-B03, AC-PE-08, AC-PE-10a, AC-PE-10b)
## & design/ux/birth-creation.md.

static var _gd_small: GameData
var _sessions: Array[GameSession] = []


func before_test() -> void:
	HudReadouts.set_active_loc(TestFixtures.test_loc("en"))
	_sessions = []


func after_test() -> void:
	HudReadouts.set_active_loc(null)
	for s in _sessions:
		if s != null:
			s.shutdown()
	_sessions = []


static func _small_gd() -> GameData:
	if _gd_small == null:
		var base: GameData = TestFixtures.game_data()
		var files_copy: Dictionary = base.registry.files().duplicate()
		var wg: Dictionary = base.world_gen().duplicate(true)
		wg["people"]["world_cultivators"] = 60
		wg["people"]["world_cultivators_min"] = 0
		files_copy["world_generation"] = wg
		var rk: Dictionary = base.file("combat_rankings").duplicate(true)
		rk["enabled"] = false
		files_copy["combat_rankings"] = rk
		_gd_small = GameData.new()
		_gd_small.setup(DataRegistry.from_files(files_copy))
	return _gd_small


func _make_session() -> GameSession:
	var gd: GameData = _small_gd()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	s.tribulation_enabled = false
	_sessions.append(s)
	return s


func _cached_small_session(seed_val: int, spec: Dictionary) -> GameSession:
	var s: GameSession = TestFixtures.cached_session(seed_val, spec, _small_gd())
	s.tribulation_enabled = false
	_sessions.append(s)
	return s


static func _find(root: Node, node_name: String) -> Node:
	return root.find_child(node_name, true, false)


static func _assert_no_builtin_tooltips_in(suite: Object, root: Node, ctx: String) -> void:
	if root is Control:
		suite.assert_eq((root as Control).tooltip_text, "", "%s (%s) must have empty built-in tooltip_text" % [ctx, root.name])
	for ch in root.get_children():
		_assert_no_builtin_tooltips_in(suite, ch, ctx)


static func _row_texts(row_ctl: Node) -> String:
	var parts: PackedStringArray = PackedStringArray()
	if row_ctl == null:
		return ""
	for l in row_ctl.find_children("*", "Label", true, false):
		parts.append((l as Label).text)
	return " ".join(parts)


static func _base_char_view(is_player: bool, edge_on: bool, gate_bonus_pp: float, cd_left: int, cd_limit: int, perks: Array) -> Dictionary:
	return {
		"id": "p1" if is_player else "npc_7",
		"name": "Lâm Phong" if is_player else "Hàn Mặc",
		"alive": true,
		"is_player": is_player,
		"realm_label": "Luyện Khí Đại viên mãn",
		"level": 10,
		"layer": 9,
		"sect": "",
		"rank": "",
		"age": 24.0,
		"lifespan": 120.0,
		"power": 720,
		"provisional": false,
		"cultivation": {
			"tu_vi": 500.0, "requirement": 500.0, "rate": 16.0, "seasons_to_next": -1, "held": true, "top": false,
			"bottleneck": {},
		},
		"roots": {"tier": "Song linh căn", "speed": 1.2, "elements": [{"id": "hoa", "name": "Hỏa", "purity": 68.0, "grade": "Trung phẩm", "role": "attack"}], "variants": []},
		"talents": [{"id": "can_cot", "name": "Căn cốt", "value": 56.0, "grade": "Trung", "bonus": 0}],
		"vitals": [{"key": "health", "label": "Health (khí huyết)", "value": 100.0, "max": 100.0}],
		"combat": [{"key": "block", "label": "Block", "value": 0.1}],
		"slots": [{"slot": "main", "index": 0, "tech": {}}],
		"known": [],
		"speed_label": "fire = x1.00",
		"gear": [],
		"crafts": [],
		"dao_do": {"open": 2, "unspent": 0},
		"fate": {
			"origin": "Tán tu",
			"background": "",
			"birth_mode": "thien_dinh",
			"perks": perks,
			"edge_on": edge_on,
			"gate_bonus_pp": gate_bonus_pp,
			"co_duyen_left": cd_left,
			"co_duyen_limit": cd_limit,
		},
		"breakdowns": {
			"rate": {"total": 16.0, "lines": ["rate = 16"]},
			"lifespan": {"total": 120.0, "lines": ["lifespan = 120"]},
		},
	}


# ==============================================================================
# AC-1: Character Sheet Fate & life tab Pillar 2 visibility & Breakthrough Breakdown
# ==============================================================================

func test_ac1_fate_tab_protagonist_visibility_across_realms_npc_and_edge_off() -> void:
	# (a) QR (r = 0) protagonist holding dao_cot -> shows perk, +18 pp gate bonus, and 3 / 3 cơ duyên.
	var v_qr: Dictionary = _base_char_view(true, true, 18.0, 3, 3, [
		{"id": "dao_cot", "name": "Đạo Cốt Thiên Sinh", "text": "Born with Dao bones: every breakthrough comes easier."},
	])
	var w_qr: CharacterWindow = auto_free(CharacterWindow.new())
	add_child(w_qr)
	w_qr.show_view(v_qr, "fate", false)
	assert_eq(w_qr.tab(), "fate", "opened on Fate & life tab")
	var perk_row: Node = _find(w_qr, "FatePerkRow_dao_cot")
	var gb_row: Node = _find(w_qr, "FateGateBonusRow")
	var cd_row: Node = _find(w_qr, "FateCoDuyenRow")
	assert_true(perk_row != null, "QR protagonist renders Destiny Perk row")
	assert_true(_row_texts(perk_row).contains("Đạo Cốt Thiên Sinh"), "Destiny Perk name displayed")
	assert_true(gb_row != null, "QR protagonist renders FateGateBonusRow")
	assert_true(_row_texts(gb_row).contains("+18 pp"), "QR protagonist displays +18 pp gate bonus")
	assert_true(cd_row != null, "QR protagonist renders FateCoDuyenRow")
	assert_true(_row_texts(cd_row).contains("3 / 3"), "QR protagonist displays 3 / 3 cơ duyên remaining")
	assert_true(gb_row.has_meta(TooltipLayer.META), "FateGateBonusRow registers TooltipLayer tip")
	assert_true(cd_row.has_meta(TooltipLayer.META), "FateCoDuyenRow registers TooltipLayer tip")
	_assert_no_builtin_tooltips_in(self, w_qr, "CharacterWindow QR Fate tab")

	# Verify FE (+9 pp, 3/3), CF (+2 pp, 2/2), NS (+4 pp, 1/2)
	for case_d in [
		{"pp": 9.0, "left": 3, "lim": 3, "want_pp": "+9 pp", "want_cd": "3 / 3"},
		{"pp": 2.0, "left": 2, "lim": 2, "want_pp": "+2 pp", "want_cd": "2 / 2"},
		{"pp": 4.0, "left": 1, "lim": 2, "want_pp": "+4 pp", "want_cd": "1 / 2"},
	]:
		var vc: Dictionary = _base_char_view(true, true, float(case_d.pp), int(case_d.left), int(case_d.lim), [])
		w_qr.show_view(vc, "fate", false)
		assert_true(_row_texts(_find(w_qr, "FateGateBonusRow")).contains(str(case_d.want_pp)), "displays %s" % str(case_d.want_pp))
		assert_true(_row_texts(_find(w_qr, "FateCoDuyenRow")).contains(str(case_d.want_cd)), "displays %s" % str(case_d.want_cd))

	# (b) DT (r = 4) protagonist: gate_bonus_pp == 0, co_duyen_limit == 0 -> both rows hidden/omitted.
	var v_dt: Dictionary = _base_char_view(true, true, 0.0, 0, 0, [
		{"id": "dao_cot", "name": "Đạo Cốt Thiên Sinh", "text": "Born with Dao bones."},
	])
	var w_dt: CharacterWindow = auto_free(CharacterWindow.new())
	add_child(w_dt)
	w_dt.show_view(v_dt, "fate", false)
	assert_true(_find(w_dt, "FatePerkRow_dao_cot") != null, "DT protagonist still shows owned Destiny Perk")
	assert_true(_find(w_dt, "FateGateBonusRow") == null, "DT protagonist hides gate bonus at r=4")
	assert_true(_find(w_dt, "FateCoDuyenRow") == null, "DT protagonist hides co_duyen_left at r=4")

	# (c1) NPC sheet (is_player == false): all protagonist lines hidden even if fields were populated.
	var v_npc: Dictionary = _base_char_view(false, false, 18.0, 3, 3, [
		{"id": "tho_nguyen", "name": "Thọ Nguyên Dư Dả", "text": "Long-lived bloodline."},
	])
	v_npc["person"] = {"met": true, "attitude": 10, "band": "neutral", "place": "City", "place_id": "p1", "here": true, "home": "City", "archetype": "", "is_beast": false, "ties": [], "history": []}
	var w_npc: CharacterWindow = auto_free(CharacterWindow.new())
	add_child(w_npc)
	w_npc.show_view(v_npc, "fate", false)
	assert_true(_find(w_npc, "FateGateBonusRow") == null, "NPC sheet hides FateGateBonusRow")
	assert_true(_find(w_npc, "FateCoDuyenRow") == null, "NPC sheet hides FateCoDuyenRow")

	# (c2) edge == false player run: all protagonist lines hidden.
	var v_off: Dictionary = _base_char_view(true, false, 0.0, 0, 0, [])
	var w_off: CharacterWindow = auto_free(CharacterWindow.new())
	add_child(w_off)
	w_off.show_view(v_off, "fate", false)
	assert_true(_find(w_off, "FateGateBonusRow") == null, "edge == false hides FateGateBonusRow")
	assert_true(_find(w_off, "FateCoDuyenRow") == null, "edge == false hides FateCoDuyenRow")


func test_ac1_breakthrough_preview_tooltip_renders_itemized_kind_perk_steps() -> void:
	var gd: GameData = _small_gd()
	var c := Character.new()
	c.id = "p_bt"
	c.name = "Lâm Phong"
	c.realm_index = 0
	c.stage = Ladder.GREAT_PERFECTION
	c.level = int(Ladder.band(gd, 0)[1])
	c.has_edge = true
	c.linh_can = LinhCan.new()
	c.linh_can.elements = {"hoa": 70.0}
	ProgressionEdges.apply_birth(c, gd, "dao_cot")
	var sh: StatSheet = StatSheet.build(c, gd, null, null)
	var bd: Breakdown = CultivationRules.breakthrough_chance(c, gd, sh, 2, true)
	var bd_dict: Dictionary = bd.to_dict()
	assert_true(bd_dict.has("steps") and not Array(bd_dict.steps).is_empty(), "Breakdown.to_dict() carries structured steps")

	var v: Dictionary = _base_char_view(true, true, 18.0, 3, 3, [
		{"id": "dao_cot", "name": "Đạo Cốt Thiên Sinh", "text": "Born with Dao bones."},
	])
	v["cultivation"]["bottleneck"] = {
		"tu_vi": 500.0, "bar_cost": 500.0, "full": true, "condition": "", "condition_met": true,
		"pill": "Trúc Cơ Đan", "pill_quality": 2, "talisman": "held", "chance": bd.total, "backlash": 5.0,
		"bare_attempts": 0, "bare_cap": 3,
	}
	v["breakdowns"]["breakthrough"] = bd_dict

	var w: CharacterWindow = auto_free(CharacterWindow.new())
	add_child(w)
	w.show_view(v, "cultivation", false)
	var bt_row: Control = _find(w, "BreakthroughAttemptRow") as Control
	assert_true(bt_row != null, "BreakthroughAttemptRow exists in Bottleneck block")
	assert_true(bt_row.has_meta(TooltipLayer.META), "BreakthroughAttemptRow uses TooltipLayer.set_tip()")
	var tip: Dictionary = Dictionary(bt_row.get_meta(TooltipLayer.META))
	var tip_joined: String = "\n".join(Array(tip.get("lines", [])).map(func(x): return str(x)))
	assert_true(tip_joined.contains("Thiên mệnh: Đạo Cốt Thiên Sinh"), "tooltip renders itemized perk KIND_PERK line")
	assert_true(tip_joined.contains("Thiên mệnh: nhân vật chính"), "tooltip renders itemized protagonist KIND_PERK line")
	assert_true(tip_joined.contains("Phá Cảnh Phù"), "tooltip renders Phá Cảnh Phù line")
	assert_true(tip_joined.contains("+12.0 pp"), "dao_cot renders +12.0 pp from structured step")
	assert_true(tip_joined.contains("+18.0 pp"), "protagonist gate bonus renders +18.0 pp from structured step")
	assert_true(tip_joined.contains("+5.0 pp"), "Phá Cảnh Phù renders +5.0 pp from structured step")
	_assert_no_builtin_tooltips_in(self, w, "CharacterWindow Bottleneck Breakthrough Preview")


# ==============================================================================
# AC-2: GameMenu defer_perk_pick, SuccessionScreen clamping, Picker counts, Reload-Safe Resume
# ==============================================================================

func test_ac2_game_menu_and_succession_screen_defer_perk_pick_and_unheld_clamping() -> void:
	# (a) GameMenu New Game emits defer_perk_pick: true for both Fated and Self-made.
	var gm: GameMenu = auto_free(GameMenu.new())
	gm.settings = PlayerSettings.new({"ui_scale": {"default": 100, "options": [100]}}, "")
	add_child(gm)
	gm.open_menu("new_game")
	var specs: Array = []
	gm.new_game_requested.connect(func(sp: Dictionary): specs.append(sp))
	(_find(gm, "StartNewGame") as Button).pressed.emit()
	assert_eq(specs.size(), 1, "Fated New Game spec emitted")
	assert_true(bool(specs[0].get("defer_perk_pick", false)), "GameMenu emits defer_perk_pick: true in Fated mode")
	assert_eq(str(specs[0].get("birth_mode", "")), "thien_dinh", "Fated birth_mode preserved")

	(_find(gm, "NewBirth_tu_dinh") as Button).pressed.emit()
	(_find(gm, "StartNewGame") as Button).pressed.emit()
	assert_eq(specs.size(), 2, "Self-made New Game spec emitted")
	assert_true(bool(specs[1].get("defer_perk_pick", false)), "GameMenu emits defer_perk_pick: true in Self-made mode")
	assert_eq(str(specs[1].get("birth_mode", "")), "tu_dinh", "Self-made birth_mode preserved")

	# (b) SuccessionScreen reads unheld_perks (7 for heir holding dao_cot), clamps max_perk_extra, emits defer_perk_pick: true.
	var ss: SuccessionScreen = auto_free(SuccessionScreen.new())
	add_child(ss)
	var heir_calls: Array = []
	var rebirth_calls: Array = []
	ss.heir_chosen.connect(func(hid: String, opts: Dictionary): heir_calls.append([hid, opts]))
	ss.rebirth_chosen.connect(func(opts: Dictionary): rebirth_calls.append(opts))
	var sv := {
		"status": KarmicRules.STATUS_SUCCESSION,
		"mode": KarmicRules.MODE_CONTINUE,
		"epitaph": "Test epitaph.",
		"karma": 5,
		"karma_earned": 5,
		"birth_mode": "thien_dinh",
		"total_perks": 8,
		"unheld_perks": 8,
		"perk_extra_max": 3,
		"heirs": [
			{
				"id": "h_blessed", "name": "Blessed Heir", "relation": "disciple", "realm_index": 0,
				"realm_label": "Luyện Khí Tầng 5", "age": 20.0, "sect_name": "Sect", "place_name": "City",
				"cost": 0, "affordable": true, "greyed": false,
				"perks": ["dao_cot"], "unheld_perks": 7, "notable_ties": [],
			},
			{
				"id": "h_tight", "name": "Tight Pool Heir", "relation": "disciple", "realm_index": 0,
				"realm_label": "Luyện Khí Tầng 5", "age": 20.0, "sect_name": "Sect", "place_name": "City",
				"cost": 0, "affordable": true, "greyed": false,
				"perks": ["dao_cot", "dan_tam", "tho_nguyen", "co_ngoc_tan_hon"], "unheld_perks": 4, "notable_ties": [],
			},
		],
		"lineage": {"sect_id": "", "sect_alive": false, "clan_available": false, "cost": 3, "affordable": true},
		"origins": [{"id": "tan_tu", "name": "Tán tu", "desc": "Loose cultivator."}],
	}
	ss.show_view(sv, "", false)
	assert_true(ss.select_heir("h_blessed"), "selected blessed heir")
	assert_eq(ss.current_unheld_perks(), 7, "PE-B03: heir holding 1 perk reports unheld_perks == 7")
	assert_eq(ss.max_perk_extra(), 3, "min(3, 5, 7 - 3) == 3")
	ss.set_perk_extra(2)
	assert_true(ss.confirm_selection(), "confirm heir emits")
	assert_eq(heir_calls.size(), 1)
	assert_true(bool(heir_calls[0][1].get("defer_perk_pick", false)), "succeed_heir opts include defer_perk_pick: true")
	assert_eq(int(heir_calls[0][1].get("perk_extra", -1)), 2, "succeed_heir opts preserve perk_extra == 2")

	assert_true(ss.select_heir("h_tight"), "selected 4-unheld heir")
	assert_eq(ss.current_unheld_perks(), 4, "heir holding 4 perks reports unheld_perks == 4")
	assert_eq(ss.max_perk_extra(), 1, "max_perk_extra clamped strictly against unheld - 3 (4 - 3 = 1)")

	assert_true(ss.select_rebirth_origin("tan_tu"), "selected rebirth origin")
	assert_eq(ss.current_unheld_perks(), 8, "rebirth reads root unheld_perks == 8")
	assert_true(ss.confirm_selection(), "confirm rebirth emits")
	assert_eq(rebirth_calls.size(), 1)
	assert_true(bool(rebirth_calls[0].get("defer_perk_pick", false)), "succeed_rebirth opts include defer_perk_pick: true")


func test_ac2_picker_modes_reload_safe_resume_and_background_commit_perk() -> void:
	var gd: GameData = _small_gd()
	var picker: PerkPickerOverlay = auto_free(PerkPickerOverlay.new())
	add_child(picker)

	# 1. Fated birth (3 cards) & Self-made birth (8 cards) from real GameSession + GameQuery
	var s_fated: GameSession = _cached_small_session(777, {
		"mode": "roll", "name": "Lâm Thiên", "gender": "male", "origin": "tan_tu",
		"edge": true, "birth_mode": "thien_dinh", "defer_perk_pick": true,
	})
	assert_true(s_fated.player != null and str(s_fated.pending_blocker().get("kind", "")) == "perk_pick", "deferred fated birth succeeds")
	var tc := TurnController.new(s_fated)
	assert_eq(tc.button_label(), "Choose Destiny Perk", "TurnController shows Choose Destiny Perk")
	assert_false(bool(tc.gate().ok), "TurnController blocks End Turn during pending pick")
	assert_eq(str(tc.gate().blocker), "perk_pick", "blocker kind is perk_pick")

	var sv_f: Dictionary = GameQuery.succession_view(s_fated)
	var offer_before_save: Array = Array(sv_f.get("pending_perk_offer", [])).duplicate(true)
	assert_eq(offer_before_save.size(), 3, "Fated offer has 3 perks")

	# Save and reload into a fresh session -> exact same persisted offer, zero reroll!
	var saved_dict: Dictionary = s_fated.to_dict()
	var s_reloaded: GameSession = _make_session()
	var load_res: Dictionary = s_reloaded.load_dict(saved_dict)
	assert_true(bool(load_res.ok), "save with pending_perk_offer reloads cleanly")
	var blk: Dictionary = s_reloaded.pending_blocker()
	assert_eq(str(blk.get("kind", "")), "perk_pick", "reloaded session preserves perk_pick blocker")
	var sv_reload: Dictionary = GameQuery.succession_view(s_reloaded)
	var offer_after_reload: Array = Array(sv_reload.get("pending_perk_offer", []))
	assert_eq(offer_after_reload, offer_before_save, "reload preserves exact pending_perk_offer with zero reroll")

	var cv_reload: Dictionary = GameQuery.character(s_reloaded, "")
	var pview: Dictionary = PerkPickerOverlay.build_offer_view(gd, offer_after_reload, str(blk.get("title", "birth")), "thien_dinh", true, {
		"name": str(cv_reload.get("name", "")),
		"realm_label": str(cv_reload.get("realm_label", "")),
		"origin": str(Dictionary(cv_reload.get("fate", {})).get("origin", "")),
		"held_perks": Array(Dictionary(cv_reload.get("fate", {})).get("perks", [])),
	})
	picker.open_picker(pview)
	assert_eq(picker.card_count(), 3, "Fated picker renders 3 cards")
	assert_true(picker.is_resumed(), "reload-safe resume banner is visible")
	assert_true((_find(picker, "ResumeBannerLabel") as Label).text.contains("preserved without rerolling"), "resume banner explains zero-reroll preservation")

	# Select card 2 (index 1), confirm, and dispatch commit_perk off-thread via BackgroundCall!
	var chosen_id: String = str(offer_after_reload[1])
	var confirmed_ids: Array = []
	picker.perk_confirmed.connect(func(pid: String): confirmed_ids.append(pid))
	assert_true(picker.select_perk(chosen_id), "selects card 2")
	assert_true(picker.confirm_selection(), "confirm emits perk_confirmed")
	assert_eq(confirmed_ids, [chosen_id], "exact card 2 perk_id emitted")

	var job := BackgroundCall.new()
	job.start(func() -> Dictionary: return s_reloaded.run(s_reloaded.commit_perk.bind(chosen_id)))
	while not job.is_done():
		await get_tree().process_frame
	var commit_out: Dictionary = Dictionary(job.finish())
	assert_true(bool(commit_out.get("ok", false)), "off-thread BackgroundCall commit_perk succeeds")
	assert_eq(str(commit_out.get("perk_id", "")), chosen_id, "committed exact chosen perk")
	assert_true(commit_out.has("newly_earned_achievements"), "commit_perk returns newly_earned_achievements array")
	assert_eq(str(s_reloaded.pending_blocker().get("kind", "")), "none", "perk_pick blocker cleared after commit")
	var tc_after := TurnController.new(s_reloaded)
	assert_true(bool(tc_after.gate().ok), "End Turn unlocked after commit_perk")
	var cv_after: Dictionary = GameQuery.character(s_reloaded, "")
	var owned_ids: Array = Array(Dictionary(cv_after.get("fate", {})).get("perks", [])).map(func(p): return str(p.id))
	assert_eq(owned_ids, [chosen_id], "Character Sheet Fate tab now lists committed card 2 perk")

	# 2. Self-made birth renders all 8 cards in 4 columns.
	var s_self: GameSession = _cached_small_session(888, {
		"mode": "custom", "name": "Lâm Tự", "gender": "male", "origin": "tan_tu",
		"edge": true, "birth_mode": "tu_dinh", "defer_perk_pick": true,
	})
	assert_true(s_self.player != null and str(s_self.pending_blocker().get("kind", "")) == "perk_pick", "deferred self-made birth succeeds")
	var sm_offer: Array = Array(GameQuery.succession_view(s_self).get("pending_perk_offer", []))
	assert_eq(sm_offer.size(), 8, "Self-made offers all 8 perks")
	picker.open_picker(PerkPickerOverlay.build_offer_view(gd, sm_offer, "birth", "tu_dinh", false))
	assert_eq(picker.card_count(), 8, "Self-made picker renders all 8 cards")
	assert_false(picker.is_resumed(), "fresh birth hides resume banner")

	# 3. Continue Succession heir (3 + perk_extra unheld cards, held perk shown in header).
	var heir_view: Dictionary = PerkPickerOverlay.sample_view("succession_heir", gd)
	picker.open_picker(heir_view)
	assert_eq(picker.card_count(), 5, "Continue heir with perk_extra=2 renders 5 unheld cards")
	assert_false(picker.offered_perk_ids().has("dao_cot"), "already-held dao_cot excluded from Continue offer")
	var held_lbl: Label = _find(picker, "HeldPerksNote") as Label
	assert_true(held_lbl != null and held_lbl.visible and held_lbl.text.contains("Đạo Cốt Thiên Sinh"), "held heir perk surfaced in header")


# ==============================================================================
# AC-3: Accessibility, Keyboard/Gamepad Focus, EscRouter, IME Guard, & Dual-Res Geometry
# ==============================================================================

func test_ac3_accessibility_keyboard_esc_router_and_dual_resolution_bounds() -> void:
	var gd: GameData = _small_gd()
	var built: Dictionary = RosewoodTheme.build(gd.file("ui_hud").get("theme", {}), {}, "paper")
	var stage: CenterContainer = auto_free(CenterContainer.new())
	stage.position = Vector2.ZERO
	stage.size = Vector2(1280, 720)
	add_child(stage)

	var picker := PerkPickerOverlay.new()
	picker.theme = built.theme
	picker.theme_type_variation = &"WindowPanel"
	stage.add_child(picker)

	# 1. Verify AccessKit live regions use Godot 4.7.1 AccessibilityServer.AccessibilityLiveMode.
	var status_l: Label = _find(picker, "PickerStatus") as Label
	var err_l: Label = _find(picker, "PickerError") as Label
	var res_l: Label = _find(picker, "ResumeBannerLabel") as Label
	assert_eq(status_l.accessibility_live, AccessibilityServer.LIVE_POLITE, "status uses AccessibilityServer.LIVE_POLITE")
	assert_eq(res_l.accessibility_live, AccessibilityServer.LIVE_POLITE, "resume banner uses AccessibilityServer.LIVE_POLITE")
	assert_eq(err_l.accessibility_live, AccessibilityServer.LIVE_ASSERTIVE, "error line uses AccessibilityServer.LIVE_ASSERTIVE")

	# 2. Verify FEATURE_IME-guarded text-input check.
	var le: LineEdit = auto_free(LineEdit.new())
	var btn: Button = auto_free(Button.new())
	assert_true(PerkPickerOverlay.is_text_input_active(le), "LineEdit detected as text input")
	assert_false(PerkPickerOverlay.is_text_input_active(btn), "Button not treated as text input (IME guarded)")

	# 3. Verify EscRouter unwind: tooltip first, then modal (Game Menu).
	assert_eq(EscRouter.pick({"modal_open": false, "focus": "tooltip", "tooltip_open": true}), "tooltip", "Esc closes open tooltip first")
	assert_eq(EscRouter.pick({"modal_open": true, "focus": "", "tooltip_open": false}), "modal", "Esc with no tooltip routes to modal (Game Menu)")

	# 4. Verify focus trap, grid arrows, Reduced Motion offset_transform guard, and zero built-in tooltips.
	picker.reduced_motion = true
	picker.open_picker(PerkPickerOverlay.sample_view("birth_fated", gd))
	var c0: Control = _find(picker, "PerkCard_dao_cot") as Control
	var c1: Control = _find(picker, "PerkCard_bat_diet_dao_tam") as Control
	var c2: Control = _find(picker, "PerkCard_thien_do_ky_duyen") as Control
	var menu_btn: Button = _find(picker, "OpenGameMenuButton") as Button
	var confirm_btn: Button = _find(picker, "ConfirmPerkButton") as Button
	assert_true(c0 != null and c1 != null and c2 != null, "all 3 Fated cards exist")
	assert_eq(c0.get_node_or_null(c0.focus_next), c1, "Tab moves card 0 -> card 1")
	assert_eq(c2.get_node_or_null(c2.focus_next), menu_btn, "Tab moves last card -> Menu button")
	assert_eq(confirm_btn.get_node_or_null(confirm_btn.focus_next), c0, "Tab wraps Confirm -> card 0")
	assert_eq(c0.get_node_or_null(c0.focus_previous), confirm_btn, "Shift+Tab wraps card 0 -> Confirm")
	assert_eq(c0.get_node_or_null(c0.focus_neighbor_right), c1, "Right arrow moves card 0 -> card 1")
	assert_eq(c1.get_node_or_null(c1.focus_neighbor_left), c0, "Left arrow moves card 1 -> card 0")
	assert_true(c0.has_meta(TooltipLayer.META), "perk card registers TooltipLayer.set_tip()")
	_assert_no_builtin_tooltips_in(self, picker, "PerkPickerOverlay Fated")

	# Reduced motion disables offset_transform lift on hover.
	c0.mouse_entered.emit()
	assert_false(c0.offset_transform_enabled, "Reduced Motion keeps offset_transform_enabled == false")
	picker.reduced_motion = false
	c0.mouse_entered.emit()
	assert_true(c0.offset_transform_enabled or DisplayServer.accessibility_should_reduce_animation() == 1,
		"Hover enables container-safe offset_transform when Reduced Motion is off")
	c0.mouse_exited.emit()
	assert_false(c0.offset_transform_enabled, "Hover exit resets offset_transform_enabled")

	# 5. Dual-resolution safe corridor & zero horizontal scrollbars across 3, 5, and 8 cards.
	var scroll_ctl: ScrollContainer = _find(picker, "CardScroll") as ScrollContainer
	assert_eq(scroll_ctl.horizontal_scroll_mode, ScrollContainer.SCROLL_MODE_SHOW_NEVER, "zero horizontal scrollbar policy")

	for variant in ["birth_fated", "succession_heir", "birth_self_made"]:
		var pv: Dictionary = PerkPickerOverlay.sample_view(variant, gd)
		if variant == "succession_heir":
			pv["resumed"] = true
		picker.open_picker(pv)
		for sz in [Vector2(1280, 720), Vector2(1920, 1080)]:
			stage.size = sz
			picker.layout_w = sz.x
			picker.layout_h = sz.y
			picker.fit_viewport(sz.x, sz.y)
			for _f in 3:
				await get_tree().process_frame
			assert_true(picker.size.x <= sz.x - 40.0, "%s width (%.1f) fits inside %.0fx%.0f" % [variant, picker.size.x, sz.x, sz.y])
			assert_true(picker.size.y <= sz.y - 110.0, "%s height (%.1f) fits safe corridor at %.0fx%.0f" % [variant, picker.size.y, sz.x, sz.y])
			_assert_no_builtin_tooltips_in(self, picker, "PerkPickerOverlay %s %.0fx%.0f" % [variant, sz.x, sz.y])
