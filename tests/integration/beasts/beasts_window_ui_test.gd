extends DaoTestSuite
## Integration tests for M1 Spirit Beasts Story 009 (`m1-sb-009`):
## BeastsWindow responsive B3/B6 layout, ADR-0006/ADR-0005 isolation, PlaceholderArt,
## Tab 1 Spirit Beasts & Tab 2 Insect Colonies controls, Z7 CompanionMaterialPicker,
## state pill WCAG contrast, cross-screen touchpoints (CharacterWindow, InventoryWindow,
## SectWindow, AbodeScreen, OutlinerPanel/OutlinerPins, FightScreen, EventResolver),
## and live GameQuery.beasts / companion_materials round-trip.

const _BeastsWindow := preload("res://src/ui/windows/beasts_window.gd")
const _BeastsWindowScene := preload("res://src/ui/windows/beasts_window.tscn")
const _CompanionMaterialPicker := preload("res://src/ui/windows/companion_material_picker.gd")


func _add_to_tree(n: Control) -> Control:
	add_child(n)
	return auto_free(n) as Control


func _find_button(root: Node, node_name: String) -> Button:
	return root.find_child(node_name, true, false) as Button


func _find_label_containing(root: Node, needle: String) -> Label:
	for n in root.find_children("*", "Label", true, false):
		var l := n as Label
		if l != null and l.text.contains(needle):
			return l
	return null


# --- AC-1: Isolation, Responsive Layout, PlaceholderArt, Contrast, States & Latency ---

func test_adr0006_and_adr0005_static_isolation() -> void:
	for path in [
		"res://src/ui/windows/beasts_window.gd",
		"res://src/ui/windows/companion_material_picker.gd",
	]:
		var src: String = FileAccess.get_file_as_string(path)
		assert_bool(src.length() > 0).is_true()
		var code_lines: PackedStringArray = []
		for raw_line in src.split("\n"):
			var trimmed: String = raw_line.strip_edges()
			if trimmed.begins_with("#"):
				continue
			code_lines.append(trimmed)
		var code_only: String = "\n".join(code_lines)
		assert_bool(code_only.contains("GameSession")).is_false()
		assert_bool(code_only.contains("WorldDB")).is_false()
		assert_bool(code_only.contains("tooltip_text")).is_false()
		assert_bool(code_only.contains("Breakdown.lines")).is_false()
		assert_bool(code_only.contains("Breakdown._fmt")).is_false()
		assert_bool(code_only.contains("SCROLL_MODE_DISABLED")).is_false()


func test_wide_vs_compact_layout_scroll_never_placeholder_and_latency() -> void:
	var w: _BeastsWindow = _BeastsWindowScene.instantiate() as _BeastsWindow
	assert_object(w).is_not_null()
	_add_to_tree(w)
	var v: Dictionary = _BeastsWindow.sample_view()

	# Wide (1920x1080): use_side(420, true) active + body detail, zero horizontal scrollbars, < 50 ms warm build
	w.compact = false
	w.layout_w = 1920.0
	# Warm one-time JSON + imported WebP portrait cache before measuring UI build latency
	var t_cold: int = Time.get_ticks_usec()
	w.show_view(v, "beasts", false)
	var cold_ms: float = float(Time.get_ticks_usec() - t_cold) / 1000.0
	var t0: int = Time.get_ticks_usec()
	w.show_view(v, "beasts", false)
	var build_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	if OS.has_environment("DAO_TEST_VERBOSE"):
		print("BEASTS_WINDOW_LATENCY wide_build_ms=%.2f cold_ms=%.2f (4 beasts, 4 colonies)" % [build_ms, cold_ms])
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_float(cold_ms).is_less(500.0)
		assert_float(build_ms).is_less(50.0)
	assert_int(w.scroll.horizontal_scroll_mode).is_equal(ScrollContainer.SCROLL_MODE_SHOW_NEVER)
	assert_int(w._side_scroll.horizontal_scroll_mode).is_equal(ScrollContainer.SCROLL_MODE_SHOW_NEVER)
	assert_bool(w.is_compact_layout()).is_false()
	assert_bool(w._side_scroll.visible).is_true()
	assert_object(w.find_child("WideRosterColumn", true, false)).is_not_null()
	assert_object(w.find_child("WideDetailColumn", true, false)).is_not_null()

	# Compact (1280x720): side hidden, roster folds vertically into body above detail
	w.compact = true
	w.layout_w = 1280.0
	w.show_view(v, "beasts", false)
	assert_bool(w.is_compact_layout()).is_true()
	assert_bool(w._side_scroll.visible).is_false()
	assert_object(w.find_child("CompactColumn", true, false)).is_not_null()
	assert_object(w.find_child("BeastCard_b_hanvu", true, false)).is_not_null()

	# Real family portraits load for canonical families while PlaceholderArt still covers unmapped/missing ones
	var any_placeholder: bool = false
	var any_real_art: bool = false
	for n in w.find_children("*", "TextureRect", true, false):
		var tr_n := n as TextureRect
		if tr_n != null and tr_n.texture != null:
			if PlaceholderArt.is_placeholder(tr_n.texture):
				any_placeholder = true
			else:
				any_real_art = true
	assert_bool(any_real_art).is_true()
	assert_bool(any_placeholder).is_true()


func test_state_pills_wcag_contrast() -> void:
	var bone := Color("#E8D9B5")
	var paper := Color("#E2D3B1")
	for bg in [
		_BeastsWindow.PILL_CINNABAR,
		_BeastsWindow.PILL_JADE,
		_BeastsWindow.PILL_LAPIS,
		_BeastsWindow.PILL_GILT,
		_BeastsWindow.PILL_WOOD,
	]:
		assert_float(RosewoodTheme.contrast_ratio(bone, bg)).is_greater_equal(4.5)
		assert_float(RosewoodTheme.contrast_ratio(bg, paper)).is_greater_equal(3.0)


func test_busy_refusal_empty_and_read_only_states() -> void:
	var w: _BeastsWindow = _add_to_tree(_BeastsWindow.new()) as _BeastsWindow
	w.layout_w = 1920.0
	w.show_view(_BeastsWindow.sample_view(), "beasts", false)

	# Busy state shows "The world turns…" after 300 ms with LIVE_POLITE
	w.set_busy(true, 100)
	assert_bool(w.shows_busy_notice()).is_false()
	w.set_busy(true, 350)
	assert_bool(w.shows_busy_notice()).is_true()
	var busy_lbl: Label = w.find_child("BusyLabel", true, false) as Label
	assert_object(busy_lbl).is_not_null()
	assert_str(busy_lbl.text).contains("The world turns")
	assert_int(busy_lbl.accessibility_live).is_equal(AccessibilityServer.LIVE_POLITE)
	w.set_busy(false)
	assert_bool(w.shows_busy_notice()).is_false()

	# RefusalNote uses LIVE_ASSERTIVE
	w.show_refusal("Not enough linh thạch.")
	var ref_lbl: Label = w.find_child("RefusalLabel", true, false) as Label
	assert_object(ref_lbl).is_not_null()
	assert_str(ref_lbl.text).contains("Not enough linh thạch.")
	assert_int(ref_lbl.accessibility_live).is_equal(AccessibilityServer.LIVE_ASSERTIVE)

	# Empty state renders clean guidance
	var empty_v: Dictionary = _BeastsWindow.sample_view()
	empty_v["beasts"] = []
	empty_v["colonies"] = []
	w.show_view(empty_v, "beasts", false)
	assert_object(w.find_child("EmptyBeastsNotice", true, false)).is_not_null()

	# Succession / Ended read-only states disable all mutation controls
	for pt in ["succession", "ended"]:
		var ro_v: Dictionary = _BeastsWindow.sample_view()
		ro_v["guard"]["playthrough_status"] = pt
		ro_v["guard"]["life_over"] = (pt == "ended")
		w.show_view(ro_v, "beasts", false)
		var tog: Button = _find_button(w, "BeastActiveToggle_b_hanvu")
		assert_object(tog).is_not_null()
		assert_bool(tog.disabled).is_true()
		var adv: Button = _find_button(w, "AdvanceBeastBtn")
		assert_object(adv).is_not_null()
		assert_bool(adv.disabled).is_true()

	# Low focus (< 50%): timed actions disabled, instant toggle remains enabled
	var lf_v: Dictionary = _BeastsWindow.sample_view()
	lf_v["guard"]["focus_low"] = true
	lf_v["guard"]["focus_yield_share"] = 0.25
	w.show_view(lf_v, "beasts", false)
	w.select_companion("beast", "b_thanhvan")
	assert_bool(_find_button(w, "BeastActiveToggle_b_thanhvan").disabled).is_false()
	assert_bool(_find_button(w, "AdvanceBeastBtn").disabled).is_true()


# --- AC-2: Tab 1 Beasts, Tab 2 Insect Colonies & Z7 Material Picker ---

func test_tab1_spirit_beasts_controls_and_confirmations() -> void:
	var w: _BeastsWindow = _add_to_tree(_BeastsWindow.new()) as _BeastsWindow
	w.layout_w = 1920.0
	var v: Dictionary = _BeastsWindow.sample_view()
	v["capacity"]["has_cap17"] = true
	w.show_view(v, "beasts", false)

	var actions: Array = []
	var pickers: Array = []
	var natals: Array = []
	w.action_requested.connect(func(a: String, args: Array): actions.append([a, args]))
	w.material_picker_requested.connect(func(tk: String, tid: String): pickers.append([tk, tid]))
	w.natal_decision_requested.connect(func(spec: Dictionary): natals.append(spec))

	# Cap #17 banner rendered
	assert_object(w.find_child("ModeConstraintBanner", true, false)).is_not_null()
	assert_object(_find_label_containing(w, "Beast Soul Union")).is_not_null()

	# Active toggle emits toggle_beast_active
	_find_button(w, "BeastActiveToggle_b_hanvu").pressed.emit()
	assert_int(actions.size()).is_equal(1)
	assert_str(str(actions[0][0])).is_equal("toggle_beast_active")
	assert_array(actions[0][1]).is_equal(["b_hanvu", false])

	# Healthy high-loyalty Natal beast has Tend disabled; Natal unbind opens Z7 decision spec
	assert_bool(_find_button(w, "TendBeastBtn").disabled).is_true()
	_find_button(w, "NatalUnbindReleaseBtn").pressed.emit()
	assert_int(natals.size()).is_equal(1)
	assert_str(str(natals[0].get("kind", ""))).is_equal("natal_unbind_release")

	# Build standalone Z7 Natal Decision modal and verify options
	var modal_actions: Array = []
	var modal: PanelContainer = _add_to_tree(_BeastsWindow.build_natal_decision_modal(
		natals[0],
		func(a: String, args: Array): modal_actions.append([a, args]),
		func(): pass
	)) as PanelContainer
	assert_object(modal.find_child("NatalModalCancel", true, false)).is_not_null()
	var peaceful_btn: Button = _find_button(modal, "NatalModalPeacefulBtn")
	assert_object(peaceful_btn).is_not_null()
	peaceful_btn.pressed.emit()
	assert_int(modal_actions.size()).is_equal(1)
	assert_str(str(modal_actions[0][0])).is_equal("unbind_natal_beast")

	# Select Peak Stage 3 non-Natal beast (b_thanhvan): Advance opens material picker
	w.select_companion("beast", "b_thanhvan")
	var adv_btn: Button = _find_button(w, "AdvanceBeastBtn")
	assert_object(adv_btn).is_not_null()
	assert_bool(adv_btn.disabled).is_false()
	adv_btn.pressed.emit()
	assert_int(pickers.size()).is_equal(1)
	assert_array(pickers[0]).is_equal(["beast", "b_thanhvan"])

	# Select injured non-authored wolf (b_batphe): Tend enabled, Rename LineEdit context_menu_enabled == false, Release inline confirm
	w.select_companion("beast", "b_batphe")
	var tend_wolf: Button = _find_button(w, "TendBeastBtn")
	assert_object(tend_wolf).is_not_null()
	assert_bool(tend_wolf.disabled).is_false()
	tend_wolf.pressed.emit()
	var confirm_tend: Button = _find_button(w, "InlineConfirmCommit")
	assert_object(confirm_tend).is_not_null()
	confirm_tend.pressed.emit()
	assert_str(str(actions[-1][0])).is_equal("tend_beast")
	assert_array(actions[-1][1]).is_equal(["b_batphe"])

	var edit_btn: Button = _find_button(w, "EditNicknameBtn")
	assert_object(edit_btn).is_not_null()
	edit_btn.pressed.emit()
	var rename_edit: LineEdit = w.find_child("NicknameLineEdit", true, false) as LineEdit
	assert_object(rename_edit).is_not_null()
	assert_bool(rename_edit.context_menu_enabled).is_false()
	rename_edit.text = "  U Lang Vương 01234567890123456789  "
	_find_button(w, "SaveNicknameBtn").pressed.emit()
	assert_str(str(actions[-1][0])).is_equal("rename_beast")
	assert_int(str(actions[-1][1][1]).length()).is_less_equal(24)

	# Release inline confirm
	_find_button(w, "ReleaseBeastBtn").pressed.emit()
	var confirm_rel: Button = _find_button(w, "InlineConfirmCommit")
	assert_object(confirm_rel).is_not_null()
	confirm_rel.pressed.emit()
	assert_str(str(actions[-1][0])).is_equal("release_beast")
	assert_array(actions[-1][1]).is_equal(["b_batphe", false])


func test_tab2_insect_colonies_controls_and_overload() -> void:
	var w: _BeastsWindow = _add_to_tree(_BeastsWindow.new()) as _BeastsWindow
	w.layout_w = 1920.0
	var v: Dictionary = _BeastsWindow.sample_view()
	w.show_view(v, "insects", false)

	var actions: Array = []
	var pickers: Array = []
	w.action_requested.connect(func(a: String, args: Array): actions.append([a, args]))
	w.material_picker_requested.connect(func(tk: String, tid: String): pickers.append([tk, tid]))

	# Overload banner rendered (520 / 459 load in sample_view)
	assert_object(w.find_child("OverloadBanner", true, false)).is_not_null()
	assert_object(_find_label_containing(w, "OVERLOAD")).is_not_null()

	# All 4 sample insect colonies render real species icons (zero PlaceholderArt fallback)
	var colony_icons_checked: int = 0
	for n in w.find_children("*", "TextureRect", true, false):
		var tr_i := n as TextureRect
		if tr_i != null and tr_i.texture != null:
			assert_bool(PlaceholderArt.is_placeholder(tr_i.texture)).is_false()
			colony_icons_checked += 1
	assert_int(colony_icons_checked).is_greater_equal(5)

	# Reorder buttons: col_1 at index 0 has Up disabled, Down enabled -> emits reorder_colony(+1)
	assert_bool(_find_button(w, "ColonyUp_col_1").disabled).is_true()
	var dn_btn: Button = _find_button(w, "ColonyDown_col_1")
	assert_bool(dn_btn.disabled).is_false()
	dn_btn.pressed.emit()
	assert_str(str(actions[-1][0])).is_equal("reorder_colony")
	assert_array(actions[-1][1]).is_equal(["col_1", 1])

	# Deploy preset button emits set_colony_deploy
	var p_all: Button = _find_button(w, "Preset_All_col_1")
	assert_object(p_all).is_not_null()
	p_all.pressed.emit()
	assert_str(str(actions[-1][0])).is_equal("set_colony_deploy")
	assert_array(actions[-1][1]).is_equal(["col_1", 620])

	# Evolve button opens Z7 material picker for colony
	_find_button(w, "EvolveSwarmBtn").pressed.emit()
	assert_int(pickers.size()).is_equal(1)
	assert_array(pickers[0]).is_equal(["colony", "col_1"])

	# Stone substitute checkbox emits set_colony_stone_substitute
	var sub_cb: BaseButton = w.find_child("StoneSubCheck_col_1", true, false) as BaseButton
	assert_object(sub_cb).is_not_null()
	sub_cb.button_pressed = true
	assert_str(str(actions[-1][0])).is_equal("set_colony_stone_substitute")

	# Cull inline chooser -> Next -> InlineConfirmCommit -> emits cull_colony
	_find_button(w, "CullColonyBtn").pressed.emit()
	var cull_next: Button = _find_button(w, "CullNextBtn")
	assert_object(cull_next).is_not_null()
	cull_next.pressed.emit()
	var cull_ok: Button = _find_button(w, "InlineConfirmCommit")
	assert_object(cull_ok).is_not_null()
	cull_ok.pressed.emit()
	assert_str(str(actions[-1][0])).is_equal("cull_colony")

	# Switch to col_3 (dormant, dormant_seasons 3 / 8): shows dormant counter
	w.select_companion("colony", "col_3")
	assert_object(_find_label_containing(w, "3 / 8")).is_not_null()

	# Switch to col_4 (heirloom_locked): shows Heirloom Dormant and disables wake & evolve
	w.select_companion("colony", "col_4")
	assert_object(w.find_child("HeirloomLockedNotice", true, false)).is_not_null()
	assert_bool(_find_button(w, "ModeBtn_maintain").disabled).is_true()
	assert_bool(_find_button(w, "EvolveSwarmBtn").disabled).is_true()

	# Colony with count == 1 disables Cull button
	var single_v: Dictionary = _BeastsWindow.sample_view()
	single_v["colonies"][0]["count"] = 1
	w.show_view(single_v, "insects", false)
	w.select_companion("colony", "col_1")
	assert_bool(_find_button(w, "CullColonyBtn").disabled).is_true()


func test_z7_material_picker_advance_and_evolve() -> void:
	# Responsive width formula
	assert_int(_CompanionMaterialPicker.modal_width_for(1280)).is_equal(512)
	assert_int(_CompanionMaterialPicker.modal_width_for(1920)).is_equal(768)
	assert_int(_CompanionMaterialPicker.modal_width_for(360)).is_equal(328)

	var picker: _CompanionMaterialPicker = _add_to_tree(_CompanionMaterialPicker.new()) as _CompanionMaterialPicker
	var committed_payloads: Array = []
	var cancelled_count: Array = [0]
	picker.committed.connect(func(tk: String, tid: String, sel: Array): committed_payloads.append([tk, tid, sel]))
	picker.cancelled.connect(func(): cancelled_count[0] = int(cancelled_count[0]) + 1)

	# Beast advancement picker (target_value 240, needs_beast_catalyst true)
	var bdata: Dictionary = _BeastsWindow.sample_material_picker_view("beast")
	picker.layout_w = 1280.0
	picker.open_picker(bdata, {"title": "Advance Realm"}, null)
	assert_bool(picker.visible).is_true()
	assert_bool(picker.search_input().context_menu_enabled).is_false()
	assert_int(picker._list_scroll.horizontal_scroll_mode).is_equal(ScrollContainer.SCROLL_MODE_SHOW_NEVER)
	assert_bool(picker.commit_button().disabled).is_true()

	# Folded search ("tu kim" finds "Tử Kim Sa")
	picker.set_search_query("tu kim")
	assert_array(picker.visible_item_ids()).contains(["m_tukim"])
	assert_bool(picker.visible_item_ids().has("m_yeudan")).is_false()
	picker.set_search_query("")

	# Select 1 beast catalyst (140 < 240 -> still disabled), then 1 ore (140 + 180 = 320 >= 240 -> enabled)
	picker.set_item_qty("m_yeudan", 1)
	assert_bool(picker.commit_button().disabled).is_true()
	picker.set_item_qty("m_tukim", 1)
	assert_bool(picker.commit_button().disabled).is_false()

	picker.commit_button().pressed.emit()
	assert_int(committed_payloads.size()).is_equal(1)
	assert_str(str(committed_payloads[0][0])).is_equal("beast")
	assert_str(str(committed_payloads[0][1])).is_equal("b_thanhvan")
	assert_int(Array(committed_payloads[0][2]).size()).is_equal(2)
	assert_bool(picker.visible).is_false()

	# Colony evolution picker: shows BOTH 0.20x and 0.60x counts + Sovereign preserved badge
	var edata: Dictionary = _BeastsWindow.sample_material_picker_view("colony")
	picker.open_picker(edata, {"title": "Devouring Evolution"}, null)
	assert_object(_find_label_containing(picker, "0.20×")).is_not_null()
	assert_object(_find_label_containing(picker, "0.60×")).is_not_null()
	assert_object(_find_label_containing(picker, "Swarm Sovereign: Already Awakened (preserved)")).is_not_null()

	# Esc closes picker
	assert_bool(picker.handle_escape()).is_true()
	assert_bool(picker.visible).is_false()
	assert_int(int(cancelled_count[0])).is_equal(1)


# --- AC-3: Cross-Screen Companion Touchpoints ---

func test_character_inventory_sect_abode_touchpoints() -> void:
	# 1) CharacterWindow: C5 [Companions] button on player sheet + ManageInCompanions on owned beast
	var cw: CharacterWindow = _add_to_tree(CharacterWindow.new()) as CharacterWindow
	var opened: Array = []
	cw.open_requested.connect(func(k: String, s: String, sec: String): opened.append([k, s, sec]))
	cw.show_view({
		"id": "p_me", "name": "Hàn Lập", "is_player": true, "alive": true, "realm_label": "Trúc Cơ I",
		"tu_vi": 50.0, "tu_vi_req": 100.0, "age": 24.0, "lifespan": 200.0,
		"roots": {"tier": "Tam Linh Căn", "speed": 1.0, "elements": []},
		"vitals": [], "talents": [], "traits": [], "cong_phap": [],
	}, "combat", false)
	var comp_btn: Button = null
	for b in cw.bar.get_children():
		if b is Button and (b as Button).text.contains("Companions"):
			comp_btn = b as Button
			break
	assert_object(comp_btn).is_not_null()
	comp_btn.pressed.emit()
	assert_array(opened[-1]).is_equal(["beasts", "", ""])

	cw.show_view({
		"id": "b_owned", "name": "Thanh Phong Ưng", "is_player": false, "alive": true, "realm_label": "Trúc Cơ I",
		"person": {"is_beast": true, "owned_by_player": true, "here": true, "place": "Động Phủ", "ties": [], "history": []},
	}, "interact", false)
	var manage_btn: Button = _find_button(cw, "ManageInCompanions")
	assert_object(manage_btn).is_not_null()
	manage_btn.pressed.emit()
	assert_array(opened[-1]).is_equal(["beasts", "b_owned", "beasts"])

	# 2) InventoryWindow: enrich_from_beasts + Hatch confirm (Spends 1 season, dynamic start_count, Cap #17)
	var inv_raw := {
		"stones": 500, "gear": {"base_used": 0, "base_total": 5, "extra_used": 0, "extra_limit": 1, "unslotted": 0}, "slots": [],
		"items": [
			{"id": "egg_1", "kind": "beast_egg", "name": "Thanh Phong Ưng Trứng", "rarity": 2, "qty": 1, "equipped": false, "verbs": [], "species_id": "wind_falcon"},
			{"id": "br_1", "kind": "insect_brood", "name": "Phệ Kim Trùng Noãn", "rarity": 2, "qty": 1, "equipped": false, "verbs": [], "species_id": "gold_eater", "start_count": 35},
		],
	}
	var bv_inv: Dictionary = _BeastsWindow.sample_view()
	bv_inv["capacity"]["has_cap17"] = true
	bv_inv["capacity"]["colony_used"] = 1
	bv_inv["capacity"]["colony_total"] = 4
	var inv_enr: Dictionary = InventoryWindow.enrich_from_beasts(inv_raw, bv_inv)
	var iw: InventoryWindow = _add_to_tree(InventoryWindow.new()) as InventoryWindow
	iw.show_view(inv_enr, "", false)
	iw.call("_toggle_row", "br_1")
	var hatch_btn: Button = _find_button(iw, "Verb_hatch_insect")
	assert_object(hatch_btn).is_not_null()
	hatch_btn.pressed.emit()
	assert_object(_find_label_containing(iw, "Spends 1 season")).is_not_null()
	assert_object(_find_label_containing(iw, "35 insects")).is_not_null()
	assert_object(_find_label_containing(iw, "Beast Soul Union")).is_not_null()

	# 3) SectWindow: Sect Beast Hall offers + confirm-in-place
	var sw: SectWindow = _add_to_tree(SectWindow.new()) as SectWindow
	var sect_actions: Array = []
	sw.action_requested.connect(func(a: String, args: Array): sect_actions.append([a, args]))
	sw.show_view({
		"mode": "member",
		"sect": {"id": "sc_1", "name": "Ngự Linh Tông", "kind": "great", "status": "active", "seat": {}, "head": {}, "liege": {}, "regions": [], "notables": []},
		"you": {"rank_name": "Nội Môn", "contribution": 200, "standing": 25, "hostile": false},
		"ladder": [], "next": {"top": true}, "leave_preview": {"standing_now": 25, "desert_standing": -10, "desert_hostile": false},
		"beast_hall": {"min_standing": 10, "standing": 25, "bought": false, "price_lt": 144, "stones": 500},
	}, "services", false)
	var buy_egg: Button = _find_button(sw, "BuyBeastHall_beast_egg")
	assert_object(buy_egg).is_not_null()
	buy_egg.pressed.emit()
	var conf_buy: Button = _find_button(sw, "Confirm")
	assert_object(conf_buy).is_not_null()
	conf_buy.pressed.emit()
	assert_int(sect_actions.size()).is_equal(1)
	assert_str(str(sect_actions[0][0])).is_equal("buy_sect_starter_companion")
	assert_array(sect_actions[0][1]).is_equal(["sc_1", "beast_egg"])

	# 4) AbodeScreen: beast_pen status + Open Beasts › button (and preserves earth_fire_furnace)
	var ab: AbodeScreen = _add_to_tree(AbodeScreen.new()) as AbodeScreen
	var ab_opens: Array = []
	ab.open_requested.connect(func(k: String, s: String, sec: String): ab_opens.append([k, s, sec]))
	var ab_v: Dictionary = AbodeScreen.sample_view()
	ab_v["works"].append({"key": "w:earth_fire_furnace", "id": "earth_fire_furnace", "kind": "work", "name": "Địa Hỏa Lô", "level": 1, "max": 3, "eff": 1, "dormant": false, "gain": "+1 furnace", "upkeep": 0, "next_cost": {}})
	ab_v["works"].append({"key": "w:beast_pen", "id": "beast_pen", "kind": "work", "name": "Linh Thú Viên", "level": 1, "max": 3, "eff": 1, "dormant": false, "gain": "+1 colony slot", "upkeep": 0, "next_cost": {}})
	ab.show_view(ab_v, "", false)
	assert_object(_find_button(ab, "OpenWorkbench_earth_fire_furnace")).is_not_null()
	var ob: Button = _find_button(ab, "OpenBeasts_beast_pen")
	assert_object(ob).is_not_null()
	ob.pressed.emit()
	assert_array(ab_opens[-1]).is_equal(["beasts", "", ""])


func test_outliner_companion_pins_and_cap() -> void:
	var pins := OutlinerPins.new("", 12)
	assert_str(OutlinerPins.colony_pin_id("c_1")).is_equal("colony:c_1")
	assert_bool(OutlinerPins.is_colony_pin("colony:c_1")).is_true()
	assert_str(OutlinerPins.strip_colony_pin("colony:c_1")).is_equal("c_1")
	for i in 12:
		assert_bool(pins.pin("1:p1", "p_%d" % i)).is_true()
	assert_bool(pins.pin("1:p1", OutlinerPins.colony_pin_id("c_overflow"))).is_false()

	var op: OutlinerPanel = _add_to_tree(OutlinerPanel.new()) as OutlinerPanel
	var clicked: Array = []
	var unpinned: Array = []
	op.companion_requested.connect(func(k: String, id: String): clicked.append([k, id]))
	op.unpin_requested.connect(func(pid: String): unpinned.append(pid))
	op.show_view({
		"companions": [
			{"kind": "beast", "id": "b_1", "pin_id": "b_1", "name": "Thanh Phong Ưng", "badge": "Active", "summary": "Trúc Cơ I · Loyalty 88", "warn": false},
			{"kind": "colony", "id": "c_1", "pin_id": "colony:c_1", "name": "Phệ Kim Trùng", "badge": "×160", "summary": "Active · Deploy 160", "warn": true},
		],
	})
	assert_int(op.companion_rows()).is_equal(2)
	var c_node: Node = op.find_child("Companion_c_1", true, false)
	assert_object(c_node).is_not_null()
	(c_node.find_child("NameButton", true, false) as Button).pressed.emit()
	assert_array(clicked[-1]).is_equal(["colony", "c_1"])
	(c_node.find_child("Unpin", true, false) as Button).pressed.emit()
	assert_str(str(unpinned[-1])).is_equal("colony:c_1")


func test_fight_screen_companions_strip_filter_and_overload() -> void:
	var fs: FightScreen = _add_to_tree(FightScreen.new()) as FightScreen
	fs.configure({})

	var base_side := {
		"name": "Hàn Lập", "realm": "Trúc Cơ I", "roots": "Mộc", "hp": 500.0, "qi": 300.0,
		"arts": [], "wards": [], "shields": [], "sheet": {}, "companions": [], "overload_notes": [],
	}
	var foe_side := base_side.duplicate(true)
	foe_side["name"] = "Địch Nhân"
	var fight_empty := {"a": base_side.duplicate(true), "b": foe_side.duplicate(true), "rows": [], "winner": "A", "ending": "down", "seconds": 1.0}
	fs.open_fight(fight_empty, "Foreseen")
	assert_bool(fs.companion_strip("A").visible).is_false()
	assert_bool(fs.companion_strip("B").visible).is_false()
	assert_object(fs.log_button("companions")).is_not_null()

	# 5 companions -> 4 tiles + "+1" overflow chip, plus UI-only Swarm Overload header row
	var comps: Array = []
	for i in 5:
		comps.append({"id": "cmp_%d" % i, "name": "Linh Thú %d" % (i + 1), "kind": "beast", "dtype": "phys", "interval": 2.0, "dmg": 45.0})
	var side_a_full := base_side.duplicate(true)
	side_a_full["companions"] = comps
	side_a_full["overload_notes"] = ["Swarm Overload: 230/180 deployed (efficiency ×0.78)"]
	var fight_full := {
		"a": side_a_full,
		"b": foe_side.duplicate(true),
		"rows": [
			{"t_ms": 1000, "kind": "hit", "side": "A", "other": "B", "art": "cmp_0", "hit_kind": "companion", "values": [50.0, 40.0, 460.0]},
		],
		"winner": "A", "ending": "down", "seconds": 2.0,
	}
	fs.open_fight(fight_full, "Foreseen")
	assert_bool(fs.companion_strip("A").visible).is_true()
	assert_int(fs.companion_tiles("A").size()).is_equal(4)
	assert_object(fs.companion_overflow_chip("A")).is_not_null()

	# Overload header row present at t=0 and filtered by "companions" chip
	var ids_on: PackedStringArray = fs.log_view().line_ids()
	assert_bool(ids_on.has("ov:0")).is_true()
	fs.set_log_filter("companions", false)
	var ids_off: PackedStringArray = fs.log_view().line_ids()
	assert_bool(ids_off.has("ov:0")).is_false()
	fs.set_log_filter("companions", true)

	# Flash rate limiter: <= 3 flashes/s, and 0 under Reduced Motion
	fs.set_reduced_motion(false)
	var accepted: int = 0
	for _i in 6:
		if fs._try_consume_flash_slot(5000):
			accepted += 1
	assert_int(accepted).is_equal(3)
	fs.set_reduced_motion(true)
	assert_bool(fs._try_consume_flash_slot(7000)).is_false()


func test_event_resolver_companion_drops_and_opt_in_tame() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var pl_id: String = db.add("places", {"name": "Sơn Cốc", "kind": "wild", "density": 1.0, "danger": 1, "tile": [5, 5]})
	var p := Character.new()
	p.id = "p_hero"
	p.name = "Lâm Thanh"
	p.realm_index = 1
	p.location_id = pl_id
	db.put("people", p.to_dict())

	var beast_id: String = db.add("people", {
		"name": "Dã Linh Hầu", "is_beast": true, "alive": true, "owner_id": "", "realm_index": 0,
		"location_id": pl_id, "family_id": "wind_falcon", "element": "moc", "loyalty": 60,
	})

	var res := EventResolver.new(gd, db, BuildGenerator.new(gd, TestFixtures.tree(), db), ItemFactory.new(gd))
	var sheet := StatSheet.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242

	# Pure-peek tame offer does not mutate ownership
	var offer: Dictionary = res.build_tame_offer(p, sheet, beast_id)
	assert_bool(bool(offer.get("eligible", false))).is_true()
	assert_bool(Dictionary(offer.get("chance_breakdown", {})).has("total")).is_true()

	# Skipping opt-in tame draws 0 RNG and leaves beast wild
	var skip_res: Dictionary = res.resolve_tame_decision(p, sheet, rng, beast_id, false)
	assert_bool(bool(skip_res.get("ok", false))).is_true()
	assert_bool(bool(skip_res.get("skipped", false))).is_true()
	assert_int(int(skip_res.get("draws", -1))).is_equal(0)
	assert_str(str(db.get_record("people", beast_id).get("owner_id", ""))).is_equal("")

	# beast_egg & insect_brood event effects grant real items cleanly
	var ev := {
		"id": "ev_drop_test", "title": "Ổ Linh Thú",
		"choices": [{
			"label": "Collect",
			"always": [],
			"check": {"type": "none"},
			"success": {
				"text": "Found companion items.",
				"effects": [
					{"type": "beast_egg", "rarity": 1},
					{"type": "insect_brood", "tier": 0},
				],
			},
			"failure": {"text": "", "effects": []},
		}],
	}
	var out: Dictionary = res.resolve(p, sheet, rng, ev, 0)
	assert_bool(bool(out.get("success", false))).is_true()
	assert_int(Array(out.get("items", [])).size()).is_equal(2)


func test_live_session_beasts_window_and_picker_roundtrip() -> void:
	var s: GameSession = track_session(cached_small_session(77, {"name": "Hàn Lập", "gender": "male", "origin": "tan_tu"}))
	var bv: Dictionary = GameQuery.beasts(s)
	assert_bool(bv.is_empty()).is_false()
	assert_bool(bv.has("beasts")).is_true()
	assert_bool(bv.has("colonies")).is_true()
	assert_bool(bv.has("capacity")).is_true()

	var w: _BeastsWindow = _add_to_tree(_BeastsWindow.new()) as _BeastsWindow
	w.show_view(bv, "beasts", false)
	assert_str(w.window_title(bv)).contains("Companions")

	var pm: Dictionary = GameQuery.companion_materials(s, "beast", "")
	var picker: _CompanionMaterialPicker = _add_to_tree(_CompanionMaterialPicker.new()) as _CompanionMaterialPicker
	picker.open_picker(pm, {}, null)
	assert_bool(picker.visible).is_true()
	picker.close_picker()
	assert_bool(picker.visible).is_false()
	s.shutdown()


func test_beasts_summary_vitality_tile_header_does_not_truncate() -> void:
	var loc_en := Loc.new({"enabled_locales": ["vi", "en"], "default_fallback_locale": "en"}, TranslationDomain.new())
	loc_en.set_locale("en")
	var v: Dictionary = _BeastsWindow.sample_view()
	for width in [1280.0, 1600.0, 1920.0]:
		var w: _BeastsWindow = _add_to_tree(_BeastsWindow.new()) as _BeastsWindow
		w.loc = loc_en
		w.layout_w = width
		w.size = Vector2(width * 0.62, 720.0 if width <= 1280.0 else 900.0)
		w.show_view(v, "beasts", false)
		var tile: PanelContainer = w.find_child("TileVitality", true, false) as PanelContainer
		assert_object(tile).is_not_null()
		var lbl: Label = tile.find_child("TileLabel", true, false) as Label
		assert_object(lbl).is_not_null()
		assert_str(lbl.text).is_equal("Vitality")
		assert_int(lbl.text_overrun_behavior).is_equal(TextServer.OVERRUN_NO_TRIMMING)
		assert_int(lbl.autowrap_mode).is_equal(TextServer.AUTOWRAP_WORD_SMART)
		assert_bool(lbl.clip_text).is_false()
		w.queue_free()
