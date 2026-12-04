extends DaoTestSuite
## Story m1-tl-007 automated verification suite (AC-1..AC-4):
## - AC-1: 6 pure-peek GameQuery methods (byte-identical to_dict() & rng.state, deep-copy isolation),
##   8 GameSession Action hooks ({ok, lines, events: Array[Dictionary]} + Look-only lock),
##   TurnController.choose_draw_talisman & can_do("draw_talisman") (< 50% focus refusal, zero mutation).
## - AC-2: TalismanScreen 3-tab flows, Smart Default vs click-to-assign [Pick Manually…],
##   8 R2–R4 Sourcing Hints drawer, amber ⚠ banners, focusable locked Tab 3 below Core Formation,
##   Z7 Confirm Seal modal (sole CommitButton, before -> after, 7 stop triggers).
## - AC-3 & AC-4: 6-step EscRouter unwind, AccessKit LIVE_POLITE/LIVE_ASSERTIVE, Reduced Motion
##   tri-state (strict == 1), TextNorm.fold("hoa cau") -> "Hỏa Cầu Phù", PlaceholderArt,
##   +40% Vietnamese string wrapping, and latency budgets (< 200 ms open, <= 50 ms preview).

const _TalismanScreen := preload("res://src/ui/windows/talisman_screen.gd")

static var _small_gd: GameData = null
var _pat_id: String = ""
var _pb_id: String = ""


static func _gd_fast() -> GameData:
	if _small_gd != null:
		return _small_gd
	var base := game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	var wg: Dictionary = base.file("world_generation").duplicate(true)
	var cast: int = 0
	for n in Dictionary(base.file("world_history").get("living_cast_by_realm", {})).values():
		cast += int(n)
	wg["people"]["world_cultivators"] = cast + 20
	wg["people"]["world_cultivators_min"] = 0
	files_copy["world_generation"] = wg
	var rk: Dictionary = base.file("combat_rankings").duplicate(true)
	rk["enabled"] = false
	files_copy["combat_rankings"] = rk
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	_small_gd = gd
	return gd


func _make_session(seed_val: int = 7071) -> GameSession:
	var gd: GameData = _gd_fast()
	var s := TestFixtures.cached_session(7071, {
		"mode": "roll", "name": "Lâm Phù", "gender": "male", "origin": "tan_tu",
		"playthrough_mode": "one_life",
	}, gd)
	s.seed_value = seed_val
	s.rng.seed = seed_val
	s.pending_event = {}
	s.pending_mercy = {}
	s.pending_perk_offer = []
	s.player.linh_thach = 15000
	s.player.skills["phu_luc"] = {"level": 5, "xp": 0.0}
	s.player.realm_index = 2
	var items := ItemFactory.new(gd)
	# Seed R1-R4 materials & herbs + forbidden ore
	var m_yd: Dictionary = items.material("yeu_dan", 10)
	m_yd["owner_id"] = s.player.id
	m_yd["origin_market"] = "mkt_north"
	s.db.add("items", m_yd)
	var m_xd: Dictionary = items.material("xich_dong", 10)
	m_xd["owner_id"] = s.player.id
	m_xd["origin_market"] = "mkt_south"
	s.db.add("items", m_xd)
	var m_dht: Dictionary = items.material("dia_hoa_tinh", 20)
	m_dht["owner_id"] = s.player.id
	s.db.add("items", m_dht)
	var m_ore: Dictionary = items.material("linh_thach_khoang", 5)
	m_ore["owner_id"] = s.player.id
	s.db.add("items", m_ore)
	# Seed an owned talisman pattern item in bag
	var pat: Dictionary = items.talisman_pattern("suc_dia", 1)
	pat["owner_id"] = s.player.id
	_pat_id = s.db.add("items", pat)
	# Seed a known direct-hit art + excluded ward art for Phù Bảo whitelist testing
	s.player.techniques["test_fire_tech"] = {
		"layer": 3,
		"def": {
			"name": "Blazing Lotus Scripture",
			"abilities": [
				{
					"id": "test_crimson_bolt",
					"name": "Crimson Lotus Bolt",
					"kind": "attack",
					"c_art": 3.2,
					"element": "hoa",
					"tags": ["fire", "hit"],
					"unlock_layer": 1,
				},
				{
					"id": "test_jade_ward",
					"name": "Jade Aegis Ward",
					"kind": "ward",
					"is_ward": true,
					"tags": ["ward"],
					"unlock_layer": 1,
				},
			],
		},
	}
	if not s.player.known_talisman_patterns.has("phu_bao_t2"):
		s.player.known_talisman_patterns.append("phu_bao_t2")
	# Seed a combat talisman & Phù Bảo for pouch/action testing
	var hc: Dictionary = items.talisman("hoa_cau", 6, 1)
	hc["owner_id"] = s.player.id
	s.db.add("items", hc)
	var pb := {
		"kind": "talisman",
		"template": "phu_bao",
		"name": "Crimson Lotus Talisman Treasure",
		"owner_id": s.player.id,
		"is_phu_bao": true,
		"tier": 2,
		"charges": 3,
		"max_charges": 3,
		"sealed_art_id": "test_crimson_bolt",
		"sealed_element": "hoa",
		"sealed_l4_pts": 15,
		"qty": 1,
	}
	_pb_id = s.db.add("items", pb)
	s.sync_player()
	return s


func test_ac1_game_query_six_pure_peeks_are_immutable_and_deep_copied() -> void:
	var s: GameSession = _make_session(7001)
	s.player.sealing_exhaustion_seasons = 3
	s.sync_player()

	var before_json: String = JSON.stringify(s.to_dict())
	var before_rng: int = s.rng.state

	var root: Dictionary = GameQuery.talismans(s)
	var pv: Dictionary = GameQuery.talisman_preview(s, {"template_id": "hoa_cau", "tier": 1})
	var spv: Dictionary = GameQuery.phu_bao_seal_preview(s, {"tier": 2, "art_id": "test_crimson_bolt"})
	var sj: Variant = GameQuery.sealing_job(s)
	var hints: Array = GameQuery.talisman_material_hints(s)
	var pouch: Dictionary = GameQuery.talisman_pouch(s)
	var rate_bd: Dictionary = GameQuery.breakdown(s, "rate")

	assert_str(JSON.stringify(s.to_dict())).is_equal(before_json)
	assert_int(s.rng.state).is_equal(before_rng)

	# Verify content & deep-copy isolation
	assert_bool(root.is_empty()).is_false()
	assert_int(Array(root.get("templates", [])).size()).is_equal(12)
	assert_bool(bool(pv.get("ok", false))).is_true()
	assert_bool(Dictionary(pv.get("success_breakdown", {})).has("steps")).is_true()
	assert_bool(bool(spv.get("unlocked", false))).is_true()
	assert_int(Array(spv.get("whitelisted_arts", [])).size()).is_greater_equal(1)
	assert_int(Array(spv.get("excluded_arts", [])).size()).is_greater_equal(1)
	assert_int(Array(spv.get("gap_risk_table", [])).size()).is_equal(3)
	assert_int(Array(spv.get("stop_triggers", [])).size()).is_equal(7)
	assert_that(sj).is_null()
	assert_int(hints.size()).is_equal(8)
	var hint_ids: Array = []
	for h in hints:
		hint_ids.append(str((h as Dictionary).get("id", "")))
	for req_id in ["yeu_dan", "han_ngoc", "xich_dong", "linh_moc_tam", "huyen_hoang_thach", "dia_hoa_tinh", "loi_kich_moc", "tu_kim_sa"]:
		assert_bool(hint_ids.has(req_id)).is_true()
	assert_int(int(pouch.get("fight_stock_cap", 0))).is_greater_equal(3)

	# Verify Z1 rate breakdown surfaces Sealing Exhaustion countdown
	var rate_joined: String = "\n".join(PackedStringArray(Array(rate_bd.get("lines", []))))
	assert_bool(rate_joined.find("Sealing Exhaustion (3 seasons left)") != -1).is_true()

	# Mutate returned copies and verify subsequent read is unaffected
	root["stones"] = -999
	hints.clear()
	var root2: Dictionary = GameQuery.talismans(s)
	var hints2: Array = GameQuery.talisman_material_hints(s)
	assert_int(int(root2.get("stones", 0))).is_equal(15000)
	assert_int(hints2.size()).is_equal(8)


func test_ac1_eight_game_session_actions_contract_and_look_only_lock() -> void:
	var s: GameSession = _make_session(7002)

	# 1. learn_talisman_pattern (0 seasons)
	var r_pat: Dictionary = s.learn_talisman_pattern(_pat_id)
	assert_bool(bool(r_pat.get("ok", false))).is_true()
	assert_bool(r_pat.get("events", null) is Array).is_true()
	assert_int(Array(r_pat.events).size()).is_greater_equal(1)

	# 2. slot_talisman (combat + Phù Bảo)
	var r_slot: Dictionary = s.slot_talisman({"template_id": "hoa_cau", "tier": 1})
	assert_bool(bool(r_slot.get("ok", false))).is_true()
	assert_int(Array(r_slot.get("events", [])).size()).is_greater_equal(1)

	var r_pb_slot: Dictionary = s.slot_talisman({"is_phu_bao": true, "item_id": _pb_id})
	assert_bool(bool(r_pb_slot.get("ok", false))).is_true()

	# 3. set_talisman_guard
	var r_grd: Dictionary = s.set_talisman_guard({"is_phu_bao": true, "guard_spec": [{"lhs": "own_health_pct", "op": "<=", "rhs": 40}]})
	assert_bool(bool(r_grd.get("ok", false))).is_true()
	assert_int(Array(r_grd.get("events", [])).size()).is_greater_equal(1)

	# 4. set_phu_bao_blind_auto_arm
	var r_baa: Dictionary = s.set_phu_bao_blind_auto_arm(false)
	assert_bool(bool(r_baa.get("ok", false))).is_true()
	assert_int(Array(r_baa.get("events", [])).size()).is_greater_equal(1)

	# 5. set_fight_prep_talisman (clear offense slot cleanly)
	var r_fp: Dictionary = s.set_fight_prep_talisman({"slot": "offense", "clear": true})
	assert_bool(bool(r_fp.get("ok", false))).is_true()
	assert_int(Array(r_fp.get("events", [])).size()).is_greater_equal(1)

	# 6. set_phu_bao_safety_latch
	var r_sl: Dictionary = s.set_phu_bao_safety_latch(true)
	assert_bool(bool(r_sl.get("ok", false))).is_true()
	assert_bool(bool(r_sl.get("armed", false))).is_true()
	assert_int(Array(r_sl.get("events", [])).size()).is_greater_equal(1)

	# 7. toggle_utility_talisman (breakthrough context)
	var r_ut: Dictionary = s.toggle_utility_talisman({"context": "breakthrough", "template_id": "pha_canh", "on": false})
	assert_bool(bool(r_ut.get("ok", false))).is_true()
	assert_bool(r_ut.get("events", null) is Array).is_true()
	assert_int(Array(r_ut.get("events", [])).size()).is_greater_equal(1)

	# Look-only lock when pending_event is active: refuses draw_talisman, learn_talisman_pattern, slot_talisman with 0 mutation
	s.pending_event = {"id": "ev_block", "title": "Blocking Event", "choices": [{"label": "Wait"}]}
	var snap_lock: String = JSON.stringify(s.to_dict())
	var rng_lock: int = s.rng.state

	var r_lock_draw: Dictionary = s.draw_talisman({"template_id": "hoa_cau", "tier": 1})
	assert_bool(bool(r_lock_draw.get("ok", true))).is_false()
	assert_str(str(r_lock_draw.get("code", ""))).is_equal("look_only_lock")
	assert_int(Array(r_lock_draw.get("events", [1])).size()).is_equal(0)

	var r_lock_slot: Dictionary = s.slot_talisman({"template_id": "hoa_cau", "tier": 1, "unslot": true})
	assert_bool(bool(r_lock_slot.get("ok", true))).is_false()
	assert_str(str(r_lock_slot.get("code", ""))).is_equal("look_only_lock")

	assert_str(JSON.stringify(s.to_dict())).is_equal(snap_lock)
	assert_int(s.rng.state).is_equal(rng_lock)

	# Clear blocker -> 8. draw_talisman succeeds and emits talisman_drawn
	s.pending_event = {}
	var r_draw: Dictionary = s.draw_talisman({"template_id": "hoa_cau", "tier": 1})
	assert_bool(bool(r_draw.get("ok", false))).is_true()
	assert_int(int(r_draw.get("seasons_spent", 0))).is_equal(1)
	assert_int(Array(r_draw.get("events", [])).size()).is_greater_equal(1)


func test_ac1_turn_controller_choose_draw_talisman_and_focus_yield_refusal() -> void:
	var s: GameSession = _make_session(7003)
	var tc := TurnController.new(s)

	var before_json: String = JSON.stringify(s.to_dict())
	var before_rng: int = s.rng.state

	# Choosing focus never mutates GameSession
	assert_bool(tc.choose_draw_talisman({"template_id": "hoa_cau", "tier": 1, "label": "Hỏa Cầu Phù (T1)"})).is_true()
	assert_str(tc.focus).is_equal(TurnController.FOCUS_DRAW_TALISMAN)
	assert_str(JSON.stringify(s.to_dict())).is_equal(before_json)
	assert_int(s.rng.state).is_equal(before_rng)

	# Below 50% season focus remaining refuses draw_talisman cleanly
	s.season_time_used = 0.60
	var chk_low: Dictionary = tc.can_do(TurnController.FOCUS_DRAW_TALISMAN)
	assert_bool(bool(chk_low.get("ok", true))).is_false()
	assert_str(str(chk_low.get("code", ""))).is_equal("focus_low")
	assert_bool(tc.choose_draw_talisman({"template_id": "hoa_cau", "tier": 1})).is_false()


func test_ac2_ac3_ac4_talisman_screen_tabs_warnings_modal_esc_accessibility_and_latency() -> void:
	var s: GameSession = _make_session(7004)
	var screen = auto_free(_TalismanScreen.new())
	add_child(screen)
	screen.layout_w = 1280.0
	screen.preview_reader = func(req: Dictionary) -> Dictionary:
		return GameQuery.talisman_preview(s, req)
	screen.seal_preview_reader = func(req: Dictionary) -> Dictionary:
		return GameQuery.phu_bao_seal_preview(s, req)

	# 1. Locked Tab 3 below Core Formation is focusable & selectable
	s.player.realm_index = 1
	s.sync_player()
	screen.show_view(GameQuery.talismans(s), "tab:0|return:map", false)
	assert_float(screen.last_open_latency_ms()).is_less(200.0)
	assert_float(screen.last_preview_latency_ms()).is_less_equal(50.0)
	var tab3_btn: Button = screen.find_child("TabBtn2", true, false) as Button
	assert_that(tab3_btn).is_not_null()
	assert_bool(tab3_btn.disabled).is_false()
	screen.select_tab(_TalismanScreen.TAB_SEAL)
	assert_that(screen.find_child("LockedSealChecklistCard", true, false)).is_not_null()

	# 2. Tab 1: TextNorm.fold search ("hoa cau" -> Hỏa Cầu Phù), loaded talisman icon TextureRect, manual picker, 8 hints, focus_selected zero mutation
	s.player.realm_index = 2
	s.sync_player()
	screen.show_view(GameQuery.talismans(s), "tab:0|return:abode", false)
	var search_box: LineEdit = screen.find_child("SearchEdit", true, false) as LineEdit
	assert_that(search_box).is_not_null()
	search_box.text = "hoa cau"
	search_box.text_changed.emit("hoa cau")
	assert_that(screen.find_child("TemplateCard_hoa_cau", true, false)).is_not_null()
	assert_that(screen.find_child("TemplateCard_kim_cuong", true, false)).is_null()
	search_box.text = ""
	search_box.text_changed.emit("")

	# Verify real loaded TextureRect icon on TemplateCard_hoa_cau (no PlaceholderLabel) + fallback for missing icon
	var tpl_card: Node = screen.find_child("TemplateCard_hoa_cau", true, false)
	assert_that(tpl_card).is_not_null()
	assert_that(tpl_card.find_child("PlaceholderLabel", true, false)).is_null()
	var icon_rects: Array[Node] = tpl_card.find_children("*", "TextureRect", true, false)
	var loaded_icon_rect: TextureRect = null
	for n in icon_rects:
		var tr: TextureRect = n as TextureRect
		if tr != null and tr.texture != null and tr.texture != PlaceholderArt.texture():
			loaded_icon_rect = tr
			break
	assert_that(loaded_icon_rect).is_not_null()
	var fallback_tile: Control = screen._build_item_tile("", "Missing Talisman", 1)
	assert_that(fallback_tile.find_child("PlaceholderLabel", true, false)).is_not_null()
	fallback_tile.free()

	# Toggle [Pick Manually…] & Sourcing Hints drawer (8 R2-R4 materials)
	screen.toggle_manual_picker(true)
	assert_that(screen.find_child("ManualPickerDrawer", true, false)).is_not_null()
	screen.toggle_sourcing_hints(true)
	for req_id in ["yeu_dan", "han_ngoc", "xich_dong", "linh_moc_tam", "huyen_hoang_thach", "dia_hoa_tinh", "loi_kich_moc", "tu_kim_sa"]:
		assert_that(screen.find_child("HintRow_%s" % req_id, true, false)).is_not_null()

	# Verify zero CommitButton outside Z7 Confirm Seal modal
	for btn in screen.find_children("*", "Button", true, false):
		assert_str(str((btn as Button).theme_type_variation)).is_not_equal("CommitButton")

	# Verify Set Season Focus emits focus_selected with zero session mutation
	var emitted: Array = []
	screen.focus_selected.connect(func(fk: String, p: Dictionary): emitted.append([fk, p]))
	var snap_ui: String = JSON.stringify(s.to_dict())
	var primary_btn: Button = screen.find_child("PrimaryActionBtn", true, false) as Button
	assert_that(primary_btn).is_not_null()
	primary_btn.pressed.emit()
	assert_int(emitted.size()).is_equal(1)
	assert_str(str(emitted[0][0])).is_equal("draw_talisman")
	assert_str(JSON.stringify(s.to_dict())).is_equal(snap_ui)

	# 3. Tab 3 Z7 Confirm Seal modal is the sole CommitButton
	screen.toggle_manual_picker(false)
	screen.toggle_sourcing_hints(false)
	screen.select_tab(_TalismanScreen.TAB_SEAL)
	assert_bool(screen.open_confirm_seal_modal()).is_true()
	var commit_btns: Array = []
	for btn in screen.find_children("*", "Button", true, false):
		if str((btn as Button).theme_type_variation) == "CommitButton":
			commit_btns.append(btn)
	assert_int(commit_btns.size()).is_equal(1)
	assert_str((commit_btns[0] as Button).name).is_equal("ConfirmSealCommitBtn")

	# 4. 6-step EscRouter unwind order
	var backed: Array = []
	screen.back_requested.connect(func(ret: String): backed.append(ret))
	screen.cancel_sealing_armed = true
	screen.manual_picker_open = true
	screen.sourcing_hints_open = true
	# Step 3: modal closes first
	assert_bool(screen.handle_escape(null)).is_true()
	assert_bool(screen.confirm_seal_open).is_false()
	# Step 4: armed cancel disarms
	assert_bool(screen.handle_escape(null)).is_true()
	assert_bool(screen.cancel_sealing_armed).is_false()
	# Step 5a & 5b: drawers collapse
	assert_bool(screen.handle_escape(null)).is_true()
	assert_bool(screen.manual_picker_open).is_false()
	assert_bool(screen.handle_escape(null)).is_true()
	assert_bool(screen.sourcing_hints_open).is_false()
	# Step 6: exits to caller ("abode")
	assert_bool(screen.handle_escape(null)).is_true()
	assert_int(backed.size()).is_equal(1)
	assert_str(str(backed[0])).is_equal("abode")

	# 5. AccessKit live modes (Godot 4.7.1 AccessibilityServer.LIVE_*) & Reduced Motion tri-state
	var polite_l: Label = screen.find_child("AccessKitPolite", true, false) as Label
	var assertive_l: Label = screen.find_child("AccessKitAssertive", true, false) as Label
	assert_int(polite_l.accessibility_live).is_equal(AccessibilityServer.LIVE_POLITE)
	assert_int(assertive_l.accessibility_live).is_equal(AccessibilityServer.LIVE_ASSERTIVE)

	screen.reduced_motion = false
	screen.os_reduce_animation_probe = func() -> int: return -1   # unsupported must NOT be truthy
	assert_bool(screen.is_reduced_motion()).is_false()
	assert_float(screen.motion_duration(0.12)).is_greater(0.0)
	screen.os_reduce_animation_probe = func() -> int: return 1
	assert_bool(screen.is_reduced_motion()).is_true()
	assert_float(screen.motion_duration(0.12)).is_equal(0.0)

	# 6. Synthetic +40% string overflow + Vietnamese diacritics stress check
	var long_fx: Dictionary = _TalismanScreen.sample_view("default")
	(long_fx["templates"][0] as Dictionary)["name"] = "Hỏa Cầu Phù Siêu Cấp Nghịch Thiên Phá Trận Chân Truyền (Mở Rộng +40%)"
	(long_fx["templates"][0] as Dictionary)["desc"] = "Một lá phù chú hỏa hệ cực mạnh được khắc họa bằng linh mực thượng phẩm với độ dài văn bản tăng thêm bốn mươi phần trăm để kiểm tra xuống dòng tự động và dấu tiếng Việt."
	screen.preview_reader = Callable()
	screen.seal_preview_reader = Callable()
	screen.show_view(long_fx, "tab:0|return:map", false)
	assert_that(screen.find_child("TemplateCard_hoa_cau", true, false)).is_not_null()
