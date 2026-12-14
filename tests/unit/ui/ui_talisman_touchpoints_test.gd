extends DaoTestSuite
## Unit tests for M1 Talismans Story 008 (m1-tl-008): Cross-Screen Talisman Touchpoints UI.
## Verifies AC-1 (CombatTab C1-C5 pouch/inspector, FormationBoard, Fight Prep + Safety Latch),
## AC-2 (Fight Screen tile grammars, Blind badge, pb_windup, Blood-Essence, Tribulation carry-over,
## Post-Fight Talismans Used all 8 non-fire reasons), AC-3 (Inventory Talismans inset, 16 px numeral vs
## Selected ● ● ○ pips, Open Workshop, Learn Pattern, Reserved Sealing, AC-TG-26, zero "used automatically"),
## AC-4 (Breakthrough pha_canh, Travel suc_dia/an_than + Teleport Array refusal + amber cap warnings,
## Event Card in-context toggles), plus R3 Inspect mode, Vietnamese +40% width, and ADR-0005/0006/0010.

const _HUD_CFG_PATH := "res://assets/data/ui_hud.json"
const _WIN_CFG_PATH := "res://assets/data/ui_windows.json"

var _loc: Loc = null


func before_test() -> void:
	super()
	_loc = TestFixtures.shared_loc("en")


func after_test() -> void:
	_loc = null
	super()


static func _load_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	return parsed as Dictionary if parsed is Dictionary else {}


static func _sample_combat_char_view() -> Dictionary:
	return {
		"id": "p1",
		"is_player": true,
		"alive": true,
		"name": "Lâm Phong",
		"realm_label": "Trúc Cơ",
		"level": 3,
		"layer": 2,
		"age": 42.0,
		"lifespan": 180.0,
		"power": 540,
		"provisional": false,
		"cultivation": {
			"top": false,
			"tu_vi": 400.0,
			"requirement": 400.0,
			"rate": 12.0,
			"held": true,
			"seasons_to_next": 0,
			"bottleneck": {
				"tu_vi": 400.0,
				"bar_cost": 400.0,
				"full": true,
				"condition": "",
				"condition_met": true,
				"pill": "Trúc Cơ Đan",
				"pill_quality": 2,
				"talisman": "held",
				"chance": 0.72,
				"backlash": 15.0,
				"bare_attempts": 0,
				"bare_cap": 3,
			},
		},
		"formations": {
			"known": [
				{"id": "", "name": "Plain Row", "set": false, "can": true, "level": 1, "max_level": 1, "view": {"nodes": [], "links": [], "figure": []}},
				{"id": "d1", "name": "Tam Tài Trận", "name_vi": "Tam Tài Trận", "set": true, "can": true, "level": 2, "max_level": 3, "view": {"nodes": [], "links": [], "figure": []}},
			],
			"current": {
				"id": "d1", "name": "Tam Tài Trận", "name_vi": "Tam Tài Trận",
				"level_eff": 2, "max_level": 3, "idea": "Three anchors feeding the striker.",
				"nodes": [
					{"n": 1, "polarity": "+", "words": "Anchor", "pos": [0, 0], "open": true, "unlock": 1, "art": "a1", "art_name": "Kiếm Khí", "icon": ""},
					{"n": 2, "polarity": "-", "words": "Edge", "pos": [1, 0], "open": true, "unlock": 1, "art": "", "art_name": "", "icon": ""},
				],
				"links": [{"a": 1, "b": 2, "unlock": 1, "kind": "feed", "open": true, "seconds": 1.0}],
				"figure": [],
			},
			"pool": [
				{"id": "a1", "name": "Kiếm Khí", "icon": "", "placed": 1},
			],
			"stones": 1200,
			"fuel": 100,
			"reserved": 0.2,
			"reserve_cap": 0.9,
			"shares": {"laid": 1.0, "carried": 0.7, "blind": 0.5},
			"lay": true,
		},
		"combat_numbers": [],
		"talisman_pouch": {
			"slotted_combat": [
				{"template": "kim_cuong", "name": "Kim Cương Phù", "tier": 2, "owned_qty": 5, "guard_spec": [{"read": "own.hp_share", "op": "<=", "value": 0.50}]},
			],
			"slot_cap": 2,
			"free_slots_talisman": 1,
			"fight_stock_cap": 3,
			"slotted_phu_bao": {
				"item_id": "pb_1",
				"name": "Thanh Long Kiếm Phù Bảo",
				"tier": 3,
				"charges": 2,
				"max_charges": 3,
				"blind_auto_arm": true,
				"pb_windup_s": 1.5,
				"qi_cost_share": 0.35,
				"guard_spec": [{"read": "fight.time", "op": ">=", "value": 0.0}],
			},
			"owned_combat": [
				{"template": "kim_cuong", "name": "Kim Cương Phù", "tier": 2, "owned_qty": 5, "slotted": true},
				{"template": "than_hanh", "name": "Thần Hành Phù", "tier": 2, "owned_qty": 4, "slotted": false},
			],
			"owned_phu_baos": [
				{"item_id": "pb_1", "name": "Thanh Long Kiếm Phù Bảo", "tier": 3, "charges": 2, "max_charges": 3, "slotted": true},
			],
			"held_utilities": {"pha_canh": 2, "suc_dia": 1, "an_than": 2, "than_hanh": 4},
			"breakthrough_used_this_step": false,
			"utility_toggles": {},
			"realm_index": 2,
		},
	}


static func _sample_fight_dict() -> Dictionary:
	return {
		"winner": "A",
		"ending": "knockout",
		"seconds": 10.0,
		"blind": true,
		"tribulation_wave": 2,
		"tribulation_wave_count": 3,
		"a": {
			"name": "Lâm Phong",
			"realm": "Trúc Cơ",
			"roots": "Kim · Hỏa",
			"max_hp": 1200.0,
			"max_qi": 800.0,
			"arts": [],
			"wards": [],
			"talismans": [
				{"template": "kim_cuong", "name": "Kim Cương Phù", "tier": 2, "remaining": 2},
				{"template": "than_hanh", "name": "Thần Hành Phù", "tier": 2, "remaining": 3},
			],
			"phu_bao": {
				"name": "Thanh Long Kiếm Phù Bảo",
				"tier": 3,
				"owner_realm": 2,
				"gap": 1,
				"charges": 2,
				"start_charges": 3,
				"max_charges": 3,
				"armed": true,
			},
		},
		"b": {
			"name": "Hắc Sát Đạo Nhân",
			"realm": "Trúc Cơ",
			"roots": "Thổ",
			"max_hp": 1100.0,
			"max_qi": 700.0,
			"arts": [],
			"wards": [],
		},
		"rows": [
			{"t_ms": 1000, "side": "A", "other": "B", "kind": "pb_start", "art": "phu_bao", "values": [240.0, 95.0, 2500.0]},
			{"t_ms": 2000, "side": "A", "other": "B", "kind": "pb_interrupt", "art": "phu_bao", "values": [6000.0]},
			{"t_ms": 3000, "side": "A", "other": "B", "kind": "talisman", "art": "kim_cuong", "values": []},
			{"t_ms": 10000, "side": "A", "other": "B", "kind": "pulse", "art": "", "values": [1000.0, 500.0]},
		],
		"talisman_usages": [
			{"template": "kim_cuong", "name": "Kim Cương Phù", "fired": 1, "preserved": 1},
		],
		"phu_bao_charges_used": 3,
		"blood_essence_hp_paid": 95.0,
		"talisman_non_fire_reasons": {
			"A": [
				"Safety Latch SAFE",
				"Blind Auto-Arm OFF",
				"Readiness timer not elapsed",
				"Guard not met",
				"Blocked by Curse (Silence / Charmed / Sleep)",
				"Insufficient Spiritual Power / Health for Blood-Essence",
				"Interrupted during windup",
				"Stock exhausted",
			],
			"B": [],
		},
	}


func test_data_knobs_loaded() -> void:
	var hud: Dictionary = _load_json(_HUD_CFG_PATH)
	var fs_cfg: Dictionary = hud.get("fight_screen", {}) as Dictionary
	var tiles: Dictionary = fs_cfg.get("talisman_tiles", {}) as Dictionary
	assert_str(str(tiles.get("kim_cuong_color", ""))).is_equal("#BFB39A")
	assert_str(str(tiles.get("than_hanh_color", ""))).is_equal("#B08D57")
	assert_int(int(tiles.get("badge_font_px", 0))).is_equal(11)
	assert_int(str(tiles.get("blind_badge_text", "")).length()).is_less_equal(24)
	var reasons: Array = Array(tiles.get("non_fire_reasons", []))
	assert_int(reasons.size()).is_equal(8)

	var win_cfg: Dictionary = _load_json(_WIN_CFG_PATH)
	var tal_cfg: Dictionary = win_cfg.get("talismans", {}) as Dictionary
	assert_int(Array(tal_cfg.get("guard_presets", [])).size()).is_equal(6)
	assert_str(str(tal_cfg.get("blind_auto_arm_helper", ""))).is_equal(CharacterWindow.BLIND_AUTO_ARM_HELPER)


func test_ac1_combat_tab_pouch_inspector_presets_and_trivial_guard_warning() -> void:
	var cw: CharacterWindow = auto_free(CharacterWindow.new())
	cw.loc = _loc
	add_child(cw)
	var view: Dictionary = _sample_combat_char_view()
	cw.show_view(view, "formation", false)
	await get_tree().process_frame

	assert_str(cw.tab()).is_equal("combat")
	var pouch_row: Node = cw.find_child("TalismanPouchRow", true, false)
	assert_object(pouch_row).is_not_null()
	var outside_lbl: Label = cw.find_child("OutsideFormationLabel", true, false) as Label
	assert_object(outside_lbl).is_not_null()
	assert_str(outside_lbl.text).contains("Outside Formation")

	# Compact Phù Bảo slot tile shows numeral `2/3` ONLY — NO `● ● ○` pips!
	var pb_slot_btn: Button = cw.find_child("SlottedPhuBao", true, false) as Button
	assert_object(pb_slot_btn).is_not_null()
	assert_str(pb_slot_btn.text).contains("2/3")
	assert_bool(pb_slot_btn.text.contains("●")).is_false()

	# Click-to-assign C3 card emits slot_talisman with Dictionary payload
	var captured: Array = []
	cw.action_requested.connect(func(act: String, args: Array): captured.append({"act": act, "args": args}))
	var slot_th: Button = cw.find_child("SlotTalismanBtn_than_hanh", true, false) as Button
	assert_object(slot_th).is_not_null()
	slot_th.pressed.emit()
	assert_int(captured.size()).is_equal(1)
	assert_str(str(captured[0].act)).is_equal("slot_talisman")
	assert_str(str((captured[0].args[0] as Dictionary).get("template_id", ""))).is_equal("than_hanh")

	# Expand collapsible Guard & Phù Bảo Inspector
	cw.set_guard_inspector_open(true, "phu_bao")
	await get_tree().process_frame
	var insp_panel: Node = cw.find_child("GuardInspectorPanel", true, false)
	assert_object(insp_panel).is_not_null()
	# Pips `● ● ○` + `2/3` appear inside Inspector
	var pips_node: Node = cw.find_child("InspectorPhuBaoPips", true, false)
	assert_object(pips_node).is_not_null()
	# Gap >= 1 disclosure & trivial guard amber warning
	assert_object(cw.find_child("PhuBaoRiskDisclosure", true, false)).is_not_null()
	var warn_node: Node = cw.find_child("PhuBaoGuardWarning", true, false)
	assert_object(warn_node).is_not_null()
	# Exact Blind-Fight Auto-Arm helper & default ON
	var blind_chk: CheckButton = cw.find_child("BlindAutoArmToggle", true, false) as CheckButton
	assert_object(blind_chk).is_not_null()
	assert_bool(blind_chk.button_pressed).is_true()
	var helper_lbl: Label = cw.find_child("BlindAutoArmHelper", true, false) as Label
	assert_object(helper_lbl).is_not_null()
	assert_str(helper_lbl.text).is_equal(CharacterWindow.BLIND_AUTO_ARM_HELPER)
	# All 6 presets including Low Power — Own Spiritual Power <= 50%
	for pid in ["emergency", "desperate", "low_power", "ward", "finisher", "opener"]:
		assert_object(cw.find_child("GuardPreset_" + pid, true, false)).is_not_null()
	var lp_btn: Button = cw.find_child("GuardPreset_low_power", true, false) as Button
	assert_str(lp_btn.text).contains("50%")

	# Trivial guard detector checks
	assert_bool(CharacterWindow.is_trivial_guard([])).is_true()
	assert_bool(CharacterWindow.is_trivial_guard([{"read": "fight.time", "op": ">=", "value": 0.0}])).is_true()
	assert_bool(CharacterWindow.is_trivial_guard([{"read": "own.hp_share", "op": "<=", "value": 1.0}])).is_true()
	assert_bool(CharacterWindow.is_trivial_guard([{"read": "own.hp_share", "op": "<=", "value": 0.5}])).is_false()


func test_ac1_fight_prep_defaults_shield_ward_gate_and_blind_skip() -> void:
	var fs: FightScreen = auto_free(FightScreen.new())
	fs.loc = _loc
	add_child(fs)
	var prep_events: Array = []
	var confirmed_cnt: Array[int] = [0]
	fs.fight_prep_changed.connect(func(act: String, p: Variant): prep_events.append({"act": act, "p": p}))
	fs.fight_prep_confirmed.connect(func(): confirmed_cnt[0] += 1)

	# Blind encounter skips Fight Prep immediately
	fs.open_fight_prep({"situation": "blind"})
	assert_bool(fs.is_fight_prep_open()).is_false()
	assert_int(confirmed_cnt[0]).is_equal(1)

	# Foreseen encounter opens Fight Prep with defaults OFF and Safety Latch SAFE; huyen_thuan_phu disabled without shield ward
	fs.open_fight_prep({
		"situation": "foreseen",
		"has_slotted_shield_ward": false,
		"realm_index": 2,
		"held_prep": [
			{"template": "cuong_bao_phu", "name": "Cuồng Bạo Phù", "category": "prep_offense", "tier": 2, "qty": 2},
			{"template": "huyen_thuan_phu", "name": "Huyền Thuẫn Phù", "category": "prep_defense", "tier": 2, "qty": 1},
		],
		"slotted_phu_bao": {"name": "Thanh Long Kiếm Phù Bảo", "tier": 3, "charges": 2, "max_charges": 3},
	})
	assert_bool(fs.is_fight_prep_open()).is_true()
	var off_btn: Button = fs.find_child("OffensePrep_cuong_bao_phu", true, false) as Button
	var def_btn: Button = fs.find_child("DefensePrep_huyen_thuan_phu", true, false) as Button
	var latch_btn: Button = fs.find_child("PhuBaoSafetyLatchBtn", true, false) as Button
	assert_bool(off_btn.button_pressed).is_false()
	assert_bool(def_btn.disabled).is_true()
	assert_object(fs.find_child("HuyenThuanReason", true, false)).is_not_null()
	assert_bool(latch_btn.button_pressed).is_false()
	assert_str(latch_btn.text).contains("SAFE")

	# Flip Safety Latch to ARMED emits set_phu_bao_safety_latch(true)
	latch_btn.button_pressed = true
	await get_tree().process_frame
	assert_int(prep_events.size()).is_greater_equal(1)
	assert_str(str(prep_events[-1].act)).is_equal("set_phu_bao_safety_latch")
	assert_bool(bool(prep_events[-1].p)).is_true()


func test_ac2_fight_screen_tiles_blind_windup_blood_essence_and_8_reasons() -> void:
	var fs: FightScreen = auto_free(FightScreen.new())
	fs.loc = _loc
	add_child(fs)
	fs.configure(_load_json(_HUD_CFG_PATH).get("fight_screen", {}))
	fs.open_fight(_sample_fight_dict(), "Blind")
	await get_tree().process_frame

	# Compact <= 24-char Blind header badge
	var bb_lbl: Label = fs.find_child("BlindBadgeLabel", true, false) as Label
	assert_object(bb_lbl).is_not_null()
	assert_str(bb_lbl.text).is_equal("Blind · Prep OFF")
	assert_int(bb_lbl.text.length()).is_less_equal(24)

	# Combat tile visual grammars + 11 px corner numeral (NO ● ● ○ pips)
	var tslots: Dictionary = fs.talisman_slots("A")
	assert_bool(tslots.has("kim_cuong")).is_true()
	assert_bool(tslots.has("than_hanh")).is_true()
	assert_str((tslots["kim_cuong"] as FightSlot).talisman_kind).is_equal("kim_cuong")
	assert_str((tslots["than_hanh"] as FightSlot).talisman_kind).is_equal("than_hanh")
	var pb_slot: FightSlot = fs.phu_bao_slot("A")
	assert_object(pb_slot).is_not_null()
	assert_str(pb_slot.talisman_kind).is_equal("phu_bao")
	assert_str(pb_slot.corner_numeral).is_equal("3/3")
	assert_bool(pb_slot.corner_numeral.contains("●")).is_false()

	# Mid-windup at t = 1500 ms shows STATUS-row pb_windup progress bar chip
	fs._seek(1500.0)
	await get_tree().process_frame
	var found_wu: bool = false
	for ch in fs.chips("A", "status"):
		if ch is FightChip and str(ch.get_meta("key", "")) == "pb_windup:A":
			found_wu = true
			assert_float((ch as FightChip).progress).is_greater(0.0)
	assert_bool(found_wu).is_true()

	# Skip to end: Post-Fight "Talismans Used" shows fired slip, preserved count (no raw p_keep leak), burn-to-ash, Blood-Essence, and all 8 non-fire reasons
	fs._skip()
	await get_tree().process_frame
	var lines: Array[String] = fs.talismans_used_lines()
	var joined: String = "\n".join(lines)
	assert_str(joined).contains("preserved")
	assert_str(joined).not_contains("p_keep")
	assert_str(joined).contains("burned to ash")
	assert_str(joined).contains("Blood-Essence paid")
	for reason_txt in FightScreen.NON_FIRE_REASON_LABELS.values():
		assert_str(joined).contains(str(reason_txt))

	# Gamepad R3 Inspect Mode toggle
	fs.toggle_inspect_mode()
	assert_bool(fs.is_inspect_mode()).is_true()
	fs.toggle_inspect_mode()
	assert_bool(fs.is_inspect_mode()).is_false()


func test_ac2_tribulation_carry_over_stock_and_pb_charges() -> void:
	var ts: TribulationScreen = auto_free(TribulationScreen.new())
	ts.loc = _loc
	add_child(ts)
	var res_view := {
		"mode": "result",
		"tribulation_id": 7,
		"wave_count": 3,
		"waves_cleared": 3,
		"survived": true,
		"waves": [
			{
				"wave": 1, "boss_id": "b1", "boss_name": "Lôi Viêm Yêu Vương", "cleared": true,
				"ending": "knockout", "seconds": 14.0, "start_h": 1.0, "start_q": 1.0,
				"health_end": 800.0, "health_max": 1000.0, "qi_end": 500.0, "qi_max": 800.0,
				"run_pb_charges": 2, "max_pb_charges": 3, "run_remaining": {"kim_cuong": 1},
			},
		],
	}
	ts.show_view(res_view, "", false)
	await get_tree().process_frame
	var wtal: Label = ts.find_child("WaveTalismans_1", true, false) as Label
	assert_object(wtal).is_not_null()
	assert_str(wtal.text).contains("2/3")
	assert_str(wtal.text).contains("kim_cuong ×1")


func test_ac3_inventory_talismans_inset_cards_pips_workshop_pattern_and_reserved() -> void:
	var iw: InventoryWindow = auto_free(InventoryWindow.new())
	iw.loc = _loc
	iw.cfg = _load_json(_WIN_CFG_PATH)
	add_child(iw)
	var base := InventoryWindow.sample_view(false)
	var items: Array = Array(base.get("items", []))
	items.append({
		"id": "pb_1", "kind": "talisman", "template": "phu_bao", "name": "Thanh Long Kiếm Phù Bảo",
		"rarity": 5, "qty": 1, "is_phu_bao": true, "charges": 2, "max_charges": 3, "base_value": 1500,
		"equipped": false, "slot": "", "known": false, "fact": "used automatically",
		"fits": [], "displaces": {}, "compare": [], "verbs": [], "icon": "res://assets/icons/items/talisman_pha_canh.png",
	})
	items.append({
		"id": "pat_new", "kind": "talisman_pattern", "template": "kim_cuong", "name": "Kim Cương Phù Pattern",
		"rarity": 3, "qty": 1, "equipped": false, "slot": "", "known": false, "fact": "Pattern",
		"fits": [], "displaces": {}, "compare": [], "verbs": [], "icon": "res://assets/icons/items/talisman_pha_canh.png",
	})
	items.append({
		"id": "pat_dup", "kind": "talisman_pattern", "template": "pha_canh", "name": "Phá Cảnh Phù Pattern",
		"rarity": 3, "qty": 1, "equipped": false, "slot": "", "known": true, "fact": "Pattern",
		"fits": [], "displaces": {}, "compare": [], "verbs": [], "icon": "res://assets/icons/items/talisman_pha_canh.png",
	})
	items.append({
		"id": "mat_seal", "kind": "material", "name": "Lôi Kích Mộc", "rarity": 4, "qty": 1,
		"equipped": false, "slot": "", "known": false, "fact": "Wood",
		"fits": [], "displaces": {}, "compare": [], "verbs": [], "icon": "res://assets/icons/items/material_tinh_thiet.png",
	})
	base["items"] = items
	var enriched: Dictionary = InventoryWindow.enrich_from_talismans(
		base,
		{"templates": [], "known_patterns": ["pha_canh"], "sealing_job": {"active": true, "reserved_material_ids": ["mat_seal"]}},
		{"slotted_phu_bao": {"item_id": "pb_1"}}
	)
	iw.show_view(enriched, "", false)
	await get_tree().process_frame

	# Open Workshop button present in Talismans inset
	assert_object(iw.find_child("OpenWorkshopBtn", true, false)).is_not_null()

	# Talisman card dimensions = 116x132, 64 px icon, 16 px numeral `2/3` ONLY (NO ● ● ○ pips on card!)
	var pb_card: Button = iw.row_of("pb_1")
	assert_object(pb_card).is_not_null()
	assert_vector(pb_card.custom_minimum_size).is_equal(Vector2(116, 132))
	var pb_num_box: Node = pb_card.find_child("PhuBaoCardNumeral", true, false)
	assert_object(pb_num_box).is_not_null()
	var pb_num_lbl: Label = pb_num_box.get_child(0) as Label
	assert_str(pb_num_lbl.text).is_equal("2/3")
	assert_int(pb_num_lbl.get_theme_font_size("font_size")).is_equal(16)
	assert_bool(pb_num_lbl.text.contains("●")).is_false()

	# Reserved (Sealing) badge on reserved material
	var mat_card: Button = iw.row_of("mat_seal")
	assert_object(mat_card.find_child("ReservedSealingBadge", true, false)).is_not_null()

	# Select Phù Bảo -> Selected pane shows ● ● ○ pips, AC-TG-26 capped-offer preview, role badge, Open Workshop, and ZERO "used automatically"
	iw._toggle_row("pb_1")
	await get_tree().process_frame
	assert_object(iw.find_child("SelectedPhuBaoPips", true, false)).is_not_null()
	assert_object(iw.find_child("PhuBaoCappedOfferNote", true, false)).is_not_null()
	var role_badge: Node = iw.find_child("TalismanRoleBadge", true, false)
	assert_object(role_badge).is_not_null()
	for lbl in iw.find_children("*", "Label", true, false):
		assert_bool((lbl as Label).text.to_lower().contains("used automatically")).is_false()

	# Select unknown pattern -> 0-season Learn Pattern enabled; duplicate known pattern disabled as Known
	iw._toggle_row("pat_new")
	await get_tree().process_frame
	var lp_new: Button = iw.find_child("Verb_learn_talisman_pattern", true, false) as Button
	assert_object(lp_new).is_not_null()
	assert_bool(lp_new.disabled).is_false()

	iw._toggle_row("pat_dup")
	await get_tree().process_frame
	var lp_dup: Button = iw.find_child("Verb_learn_talisman_pattern", true, false) as Button
	assert_object(lp_dup).is_not_null()
	assert_bool(lp_dup.disabled).is_true()


func test_ac4_breakthrough_pha_canh_and_travel_focus_comparison() -> void:
	# Breakthrough Preview: pha_canh defaults ON on first pill attempt; locked under Look-only lock
	var cw: CharacterWindow = auto_free(CharacterWindow.new())
	cw.loc = _loc
	add_child(cw)
	var v: Dictionary = _sample_combat_char_view()
	cw.show_view(v, "cultivation", false)
	await get_tree().process_frame
	var bt_toggle: CheckButton = cw.find_child("BreakthroughTalismanToggle", true, false) as CheckButton
	assert_object(bt_toggle).is_not_null()
	assert_bool(bt_toggle.button_pressed).is_true()
	assert_bool(bt_toggle.disabled).is_false()

	# Look-only lock disables BreakthroughTalismanToggle
	cw.show_view(v, "cultivation", true)
	await get_tree().process_frame
	var bt_locked: CheckButton = cw.find_child("BreakthroughTalismanToggle", true, false) as CheckButton
	assert_bool(bt_locked.disabled).is_true()

	# Travel Focus Comparison: opt-in OFF default, Teleport Array disables suc_dia, amber cap-truncation warnings
	var fc: FocusComparison = auto_free(FocusComparison.new())
	fc.loc = _loc
	add_child(fc)
	var toggled: Array = []
	fc.utility_talisman_toggled.connect(func(tid: String, on: bool): toggled.append({"tid": tid, "on": on}))
	fc.open([
		{
			"id": "travel:long_road", "label": "Travel to Bắc Minh Thành (Đường dài +40% chuỗi tiếng Việt kiểm thử tràn khung)",
			"note": "Overland route", "enabled": true,
			"travel_talismans": {
				"held_suc_dia": 2, "held_an_than": 2, "suc_dia_on": false, "an_than_on": false,
				"is_teleport_array": false, "base_seasons": 3.0, "base_stretches": 5, "base_hazard_pct": 35.0,
			},
		},
		{
			"id": "travel:tp_city", "label": "Teleport Array", "note": "Instant", "enabled": true,
			"travel_talismans": {
				"held_suc_dia": 2, "held_an_than": 2, "suc_dia_on": false, "an_than_on": false,
				"is_teleport_array": true, "base_seasons": 0.25, "base_stretches": 1, "base_hazard_pct": 0.0,
			},
		},
	], "travel:long_road")
	await get_tree().process_frame

	var card_road: Node = fc.find_child("OptionCard_travel_long_road", true, false)
	var sd_btn: CheckButton = card_road.find_child("TravelToggle_suc_dia", true, false) as CheckButton
	var at_btn: CheckButton = card_road.find_child("TravelToggle_an_than", true, false) as CheckButton
	assert_bool(sd_btn.button_pressed).is_false()
	assert_bool(at_btn.button_pressed).is_false()
	sd_btn.button_pressed = true
	at_btn.button_pressed = true
	await get_tree().process_frame
	assert_int(toggled.size()).is_equal(2)
	assert_bool((card_road.find_child("TravelCapWarn_suc_dia", true, false) as Control).visible).is_true()
	assert_bool((card_road.find_child("TravelCapWarn_an_than", true, false) as Control).visible).is_true()
	var prev_lbl: Label = card_road.find_child("TravelTalismanPreview", true, false) as Label
	assert_str(prev_lbl.text).contains("Súc Địa Phù first")

	var card_tp: Node = fc.find_child("OptionCard_travel_tp_city", true, false)
	var tp_sd: CheckButton = card_tp.find_child("TravelToggle_suc_dia", true, false) as CheckButton
	assert_bool(tp_sd.disabled).is_true()


func test_formation_board_talisman_and_phu_bao_node_grammars() -> void:
	var fb: FormationBoard = auto_free(FormationBoard.new())
	fb.loc = _loc
	fb.custom_minimum_size = Vector2(360, 220)
	add_child(fb)
	fb.show_view({
		"nodes": [
			{"n": 1, "polarity": "+", "words": "Talisman", "pos": [0, 0], "open": true, "unlock": 1, "is_talisman": true, "art_name": "Kim Cương Phù", "corner_numeral": "×2", "icon": ""},
			{"n": 2, "polarity": "", "words": "Phù Bảo", "pos": [1, 0], "open": true, "unlock": 1, "is_phu_bao": true, "art_name": "Thanh Long Kiếm Phù Bảo", "corner_numeral": "2/3", "armed": true, "icon": ""},
			{"n": 3, "polarity": "", "words": "Phù Bảo SAFE", "pos": [2, 0], "open": true, "unlock": 1, "is_phu_bao": true, "art_name": "Băng Tâm Phù Bảo", "corner_numeral": "0/3", "unarmed": true, "exhausted": true, "icon": ""},
		],
		"links": [],
		"figure": [],
	})
	await get_tree().process_frame
	assert_bool(fb.node_rect(1).size.x > 0.0).is_true()
	assert_bool(fb.node_rect(2).size.x > 0.0).is_true()
	assert_bool(fb.node_rect(3).size.x > 0.0).is_true()


func test_format_guard_spec_null_safe_without_loc() -> void:
	var prev_loc: Loc = HudReadouts.active_loc()
	HudReadouts.set_active_loc(null)
	assert_object(HudReadouts.default_loc()).is_null()

	var empty_s: String = CharacterWindow.format_guard_spec([], "AND", null)
	assert_str(empty_s).is_equal("ui.char.guard.none")

	var and_spec: Array = [
		{"read": "own.hp_share", "op": "<=", "value": 0.50},
		{"read": "own_health_pct", "op": "<=", "value": 45.0},
		{"read": "own.qi_share", "op": "<=", "value": 0.40},
		{"read": "own_qi_pct", "op": "<=", "value": 35.0},
		{"read": "foe.hp_share", "op": "<=", "value": 0.30},
		{"read": "foe_health_pct", "op": "<=", "value": 25.0},
		{"read": "fight.time", "op": ">=", "value": 6.0},
		{"read": "own.cleansable", "op": ">=", "value": 2.0},
		{"read": "custom.metric", "op": ">", "value": 1.5},
	]
	var and_s: String = CharacterWindow.format_guard_spec(and_spec, "AND", null)
	assert_str(and_s).contains("50%")
	assert_str(and_s).contains("45%")
	assert_str(and_s).contains("40%")
	assert_str(and_s).contains("35%")
	assert_str(and_s).contains("30%")
	assert_str(and_s).contains("25%")
	assert_str(and_s).contains("6")
	assert_str(and_s).contains("custom.metric > 1.50")
	assert_str(and_s).contains("ui.char.guard.comb_and")

	var or_s: String = CharacterWindow.format_guard_spec([
		{"read": "own.hp_share", "op": "<=", "value": 0.30},
		{"read": "own.qi_share", "op": "<=", "value": 0.20},
	], "OR", null)
	assert_str(or_s).contains("30%")
	assert_str(or_s).contains("20%")
	assert_str(or_s).contains("ui.char.guard.comb_or")
	HudReadouts.set_active_loc(prev_loc)
