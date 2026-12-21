extends DaoTestSuite
## Wave C — Lane C1 (Combat Autopsy, Foreseen War Room & Live Combat Readability UI) tests:
## (a) 2-Tab Post-Fight Autopsy Scorecard rendering & Missed-Cast Jump seek callback
## (b) Foreseen War Room intel secrecy (hidden/secret boss leaks ZERO ID/stats), Ambush gating,
##     and Foreseen Companion/Swarm/Formation Preset signal emissions
## (c) Native `LK_RHYTHM` Composed/Pressing playback sync on FightScreen & FighterCardView,
##     Slot-Hold reason badges (`OOM` / `Guard` / `Silenced` / `Soul Lock`), and Act-Transition Ribbons
## (d) Auto-Pace toggle (`2.5x` quiet cruise -> `1.0x` smooth ease on major casts / act transitions)
## (e) Zero raw emojis & clean 1920x1080 / 1280x720 layout hygiene


static func _row(
	kind: String,
	t_ms: int,
	side: String,
	art: String = "",
	values: Array = [],
	other: String = "",
	hit_kind: String = ""
) -> Dictionary:
	return {
		"kind": kind,
		"t_ms": t_ms,
		"side": side,
		"other": other,
		"art": art,
		"hit_kind": hit_kind,
		"values": values,
	}


func _make_screen(vp: Vector2 = Vector2(1920, 1080)) -> FightScreen:
	var gd: GameData = game_data()
	var hud: Dictionary = gd.file("ui_hud")
	var built: Dictionary = RosewoodTheme.build(hud.get("theme", {}))
	var fs: FightScreen = auto_free(FightScreen.new())
	fs.set_anchors_preset(Control.PRESET_TOP_LEFT)
	fs.apply_theme(built.theme, "", "")
	fs.configure(hud.get("fight_screen", {}), gd)
	fs.size = vp
	add_child(fs)
	return fs


func _collect_visible_text(root: Node) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Control and not (n as Control).visible:
			continue
		if n is Label:
			parts.append((n as Label).text)
		elif n is RichTextLabel:
			parts.append((n as RichTextLabel).text)
		elif n is Button:
			parts.append((n as Button).text)
		for ch in n.get_children():
			stack.append(ch)
	return "\n".join(parts)


func _autopsy_fight(dry_at_ms: int = 4200) -> Dictionary:
	return {
		"winner": "B",
		"ending": "knockout",
		"seconds": 9.0,
		"t_ms": 9000,
		"a": {
			"name": "Thanh Vân",
			"realm": "Kết Đan · Sơ Kỳ",
			"roots": "Kim · Hỏa",
			"arts": [
				{"id": "crimson-slash", "name": "Crimson Slash", "cd": 2.5, "cost": 25.0, "pool": "qi", "element": "fire", "dtype": "fire"},
				{"id": "jade-needle", "name": "Jade Needle", "cd": 3.0, "cost": 30.0, "pool": "qi", "element": "metal", "dtype": "phys"},
				{"id": "soul-chime", "name": "Soul Chime", "cd": 4.0, "cost": 35.0, "pool": "qi", "element": "soul", "dtype": "soul"},
			],
			"wards": [],
			"shields": [{"size": 180.0, "body": false}],
			"companions": [],
			"effect_info": {},
		},
		"b": {
			"name": "Huyền Cốt Đạo Nhân",
			"realm": "Kết Đan · Hậu Kỳ",
			"roots": "Thổ · Ám",
			"arts": [
				{"id": "bone-lance", "name": "Bone Lance", "cd": 3.0, "cost": 20.0, "pool": "qi", "element": "dark", "dtype": "phys"},
			],
			"wards": [],
			"shields": [],
			"companions": [],
			"effect_info": {},
		},
		"a_end": {
			"health": 0.0,
			"health_max": 600.0,
			"linh_luc": 0.0,
			"linh_luc_base": 200.0,
			"ward_paid": 48.0,
			"fatigue": 75.0,
			"dry_at_ms": dry_at_ms,
		},
		"art_miss_summary": {
			"A": {
				"jade-needle": {
					"first_t_ms": 3400,
					"first_reason": "guard",
					"by_reason": {"guard": 2},
				},
				"crimson-slash": {
					"first_t_ms": 4600,
					"first_reason": "oom",
					"by_reason": {"oom": 3},
				},
				"soul-chime": {
					"first_t_ms": 5200,
					"first_reason": "soul_locked",
					"by_reason": {"soul_locked": 1},
				},
			},
			"B": {},
		},
		"autopsy_summary": {
			"dry_at_ms": dry_at_ms,
			"went_dry": dry_at_ms >= 0,
			"total_fatigue_damage": 75.0,
			"evade_count": 3,
			"evade_rolled_count": 2,
			"evade_decoy_count": 1,
			"evade_untargetable_count": 0,
			"foe_evade_count": 1,
			"ward_qi_absorbed": 160.0,
			"ward_paid": 48.0,
			"a": {
				"dry_at_ms": dry_at_ms,
				"went_dry": dry_at_ms >= 0,
				"total_fatigue_damage": 75.0,
				"evade_count": 3,
				"evade_rolled_count": 2,
				"evade_decoy_count": 1,
				"ward_paid": 48.0,
				"ward_drain": 12.0,
			},
			"b": {
				"dry_at_ms": -1,
				"went_dry": false,
				"evade_count": 1,
			},
		},
		"rows": [
			_row("pulse", 0, "A", "", [600.0, 200.0]),
			_row("pulse", 0, "B", "", [650.0, 220.0]),
			_row("art", 1000, "A", "crimson-slash", [25.0, 600.0, 175.0]),
			_row("hit", 1000, "A", "crimson-slash", [140.0, 120.0, 530.0, 220.0, 600.0, 175.0]),
			_row("art", 2000, "A", "jade-needle", [30.0, 600.0, 145.0]),
			_row("hit", 2000, "A", "jade-needle", [95.0, 80.0, 450.0, 220.0, 600.0, 145.0]),
			_row("art", 2500, "B", "bone-lance", [20.0, 450.0, 200.0]),
			_row("hit", 2500, "B", "bone-lance", [210.0, 190.0, 410.0, 145.0, 450.0, 200.0]),
			_row("ward_break", 3000, "A", "basic-ward", []),
			_row("miss", 3400, "A", "jade-needle", [1.0], "", "guard"),
			_row("pulse", 4200, "A", "", [410.0, 5.0]),
			_row("miss", 4600, "A", "crimson-slash", [1.0], "", "oom"),
			_row("miss", 5200, "A", "soul-chime", [1.0], "", "soul_locked"),
			_row("fatigue", 6000, "A", "", [35.0, 375.0, 35.0]),
			_row("fatigue", 7000, "A", "", [40.0, 335.0, 75.0]),
			_row("hit", 8500, "B", "bone-lance", [350.0, 335.0, 0.0, 5.0, 450.0, 180.0]),
			_row("down", 9000, "A", "", []),
		],
	}


func test_a_two_tab_autopsy_scorecard_and_missed_cast_seek_callback() -> void:
	for vp in [Vector2(1920, 1080), Vector2(1280, 720)]:
		var fs: FightScreen = _make_screen(vp)
		fs.open_fight(_autopsy_fight(4200), "Foreseen Duel")
		fs._skip()
		await get_tree().process_frame

		var res_ov: Control = fs.find_child("ResultOverlayBanner", true, false) as Control
		assert_true(res_ov != null and res_ov.visible, "Autopsy ResultOverlayBanner visible at end (%s)" % str(vp))
		assert_eq(fs.autopsy_tab(), 0, "Tab 0 (Verdict & Turning Points) active by default")

		# Verify Tab 0 metrics
		var verdict_tab: Control = res_ov.find_child("AutopsyVerdictTab", true, false) as Control
		assert_true(verdict_tab != null, "AutopsyVerdictTab exists")
		var vtxt: String = _collect_visible_text(verdict_tab)
		assert_true(vtxt.contains("4.2"), "Tab 0 displays dry_at_ms timestamp (4.2 s)")
		var ward_card: Control = verdict_tab.find_child("AutopsyMetricWardQi", true, false) as Control
		var ward_txt: String = _collect_visible_text(ward_card) if ward_card != null else ""
		assert_true(ward_txt.contains("48"), "Tab 0 Ward Qi card displays maxf(48 paid, 12 drain) = 48: %s" % ward_txt)
		assert_false(ward_txt.contains("60"), "Tab 0 Ward Qi card does NOT double-count ward_paid + ward_drain into 60: %s" % ward_txt)
		assert_true(vtxt.contains("6.0") and vtxt.contains("2"), "Tab 0 displays Fatigue onset (6.0 s) & ticks (2)")
		assert_true(vtxt.contains("3") and vtxt.contains("1"), "Tab 0 displays Evade counts (You 3 / Foe 1)")
		assert_true(vtxt.contains("Guard") and vtxt.contains("No Qi") and vtxt.contains("Soul Lock"), "Tab 0 displays localized pay()/miss reason tags")
		assert_false(vtxt.contains("[No Qi]") or vtxt.contains("[Guard]") or vtxt.contains("OOM"), "Missed-Cast rows render colored pills with zero raw [...] brackets or MMO jargon")
		assert_true(res_ov.find_child("AutopsyMissReasonPill_crimson-slash", true, false) != null, "Missed-Cast row renders colored reason pill")

		# Switch to Tab 1 (Damage, Incoming & Qi Breakdown)
		var tab1_btn: Button = res_ov.find_child("AutopsyTabBreakdownBtn", true, false) as Button
		assert_true(tab1_btn != null, "AutopsyTabBreakdownBtn exists")
		tab1_btn.pressed.emit()
		await get_tree().process_frame
		assert_eq(fs.autopsy_tab(), 1, "Clicking Tab 1 activates Damage, Incoming & Qi Breakdown")
		var bd_tab: Control = res_ov.find_child("AutopsyBreakdownTab", true, false) as Control
		assert_true(bd_tab != null, "AutopsyBreakdownTab rendered")
		assert_true(bd_tab.find_child("AutopsyBreakdownDealt", true, false) != null, "Damage Dealt breakdown section present")
		assert_true(bd_tab.find_child("AutopsyBreakdownIncoming", true, false) != null, "Incoming Damage breakdown section present")
		assert_true(bd_tab.find_child("AutopsyBreakdownQi", true, false) != null, "Qi Spent breakdown section present")
		var btxt: String = _collect_visible_text(bd_tab)
		assert_true(btxt.contains("Crimson Slash") and btxt.contains("Bone Lance") and btxt.contains("Ward"), "Tab 1 lists per-art damage, incoming, and Ward Qi")

		# Switch back to Tab 0 and click Missed-Cast Jump button to seek playback
		var tab0_btn: Button = res_ov.find_child("AutopsyTabVerdictBtn", true, false) as Button
		tab0_btn.pressed.emit()
		await get_tree().process_frame
		var jump_btn: Button = res_ov.find_child("AutopsyMissJump_crimson-slash", true, false) as Button
		assert_true(jump_btn != null, "AutopsyMissJump_crimson-slash button rendered")
		jump_btn.pressed.emit()
		await get_tree().process_frame
		assert_float(fs._t).is_equal_approx(4600.0, 1.0)
		assert_false(fs.ended(), "Seeking to missed-cast timestamp exits ended() state")

	# Verify Sustained label when dry_at_ms == -1
	var fs_sus: FightScreen = _make_screen(Vector2(1920, 1080))
	fs_sus.open_fight(_autopsy_fight(-1), "Foreseen Duel")
	fs_sus._skip()
	await get_tree().process_frame
	var qi_card: Control = fs_sus.find_child("AutopsyMetricQiDry", true, false) as Control
	assert_true(_collect_visible_text(qi_card).contains("Sustained"), "dry_at_ms == -1 displays 'Sustained'")


func test_b_foreseen_war_room_intel_secrecy_and_signal_emissions() -> void:
	var fs: FightScreen = _make_screen(Vector2(1920, 1080))
	var emitted: Array[Dictionary] = []
	fs.fight_prep_changed.connect(func(action: String, params: Variant): emitted.append({"action": action, "params": params}))

	# 1. Hidden / Secret Boss: MUST display veiled card and leak ZERO hidden ID, name, or stats!
	fs.open_fight_prep({
		"situation": "foreseen",
		"realm_index": 3,
		"boss_secrecy_preserved": true,
		"enemy_id": "tk_secret_void_emperor_99",
		"enemy_intel": {
			"available": false,
			"hidden": true,
			"boss_secrecy_preserved": true,
			"veiled": true,
			"intel_level": "secret",
			"enemy_id": "tk_secret_void_emperor_99",
			"name": "Void Emperor LeakTest",
			"realm_label": "Đại Thừa · Đỉnh Phong",
			"offense_layers": {"body_pct": 10.0, "qi_pct": 20.0, "soul_pct": 70.0},
			"curse_tags": ["soul_shatter"],
		},
		"fight_prep": {},
		"held_prep": [],
		"held_belt_pills": [],
	})
	await get_tree().process_frame
	assert_true(fs.is_fight_prep_open(), "Foreseen secret boss opens FightPrepOverlay")
	var prep_ov: Control = fs.find_child("FightPrepOverlay", true, false) as Control
	assert_true(prep_ov.find_child("FightPrepIntelVeiled", true, false) != null, "Hidden boss renders FightPrepIntelVeiled card")
	var secret_text: String = _collect_visible_text(prep_ov)
	assert_false(secret_text.contains("tk_secret_void_emperor_99"), "Secret boss leaks ZERO enemy_id")
	assert_false(secret_text.contains("Void Emperor LeakTest"), "Secret boss leaks ZERO name")
	assert_false(secret_text.contains("Đại Thừa"), "Secret boss leaks ZERO realm")
	assert_false(secret_text.contains("soul_shatter"), "Secret boss leaks ZERO curse tags")

	# 2. Ambush: name & realm only; Formation Presets read-only/locked; no Foreseen companion overrides
	fs.open_fight_prep({
		"situation": "ambush",
		"realm_index": 2,
		"enemy_intel": {
			"available": false,
			"hidden": false,
			"veiled": true,
			"intel_level": "ambush",
			"name": "Huyết Sát Tu Sĩ",
			"realm_label": "Trúc Cơ · Hậu Kỳ",
			"offense_layers": {"body_pct": 90.0, "qi_pct": 10.0, "soul_pct": 0.0},
			"curse_tags": ["bleed"],
		},
		"companions": {
			"beasts": [{"id": "beast_01", "name": "Hỏa Hồ", "active": true, "can_toggle": true}],
			"swarms": [],
		},
		"formation_presets": [
			{"id": "", "name": "Plain Row", "is_active": true, "can_switch": false, "can_select": false, "reason": "formation_locked_in_ambush"},
			{"id": "seven_stars", "name": "Seven Stars", "level_eff": 2, "open_nodes": 5, "fuel": 30, "is_active": false, "can_switch": false, "can_select": false, "reason": "formation_locked_in_ambush"},
		],
		"fight_prep": {},
		"held_prep": [],
		"held_belt_pills": [],
	})
	await get_tree().process_frame
	assert_true(prep_ov.find_child("FightPrepIntelAmbush", true, false) != null, "Ambush renders name/realm-only intel panel")
	var amb_txt: String = _collect_visible_text(prep_ov)
	assert_true(amb_txt.contains("Huyết Sát Tu Sĩ") and amb_txt.contains("Foundation Establishment"), "Ambush shows foe name and localized EN realm")
	assert_false(amb_txt.contains("bleed"), "Ambush does not leak curse tags")
	assert_true(prep_ov.find_child("FightPrepCompanionsPanel", true, false) == null, "Companion controls are Foreseen-only")
	var amb_preset_btn: Button = prep_ov.find_child("PrepFormationPreset_seven_stars", true, false) as Button
	assert_true(amb_preset_btn != null and amb_preset_btn.disabled, "Formation presets are locked/disabled on Ambush")

	# 3. Foreseen War Room: Full intel + Companion/Swarm toggles + F6 warnings + Formation Preset selector
	emitted.clear()
	fs.open_fight_prep({
		"situation": "foreseen",
		"realm_index": 2,
		"enemy_intel": {
			"available": true,
			"hidden": false,
			"veiled": false,
			"intel_level": "foreseen",
			"enemy_id": "npc_elder_01",
			"name": "Lôi Viêm Trưởng Lão",
			"realm_index": 3,
			"realm_label": "Kết Đan · Trung Kỳ",
			"offense_layers": {"body_pct": 15.0, "qi_pct": 55.0, "soul_pct": 30.0},
			"dominant_elements": [{"id": "loi", "label": "Lightning"}, {"id": "hoa", "label": "Fire"}],
			"ward_intent": "heavy_ward",
			"ward_pts": 520.0,
			"curse_tags": ["burn", "silenced"],
		},
		"companions": {
			"beasts": [
				{
					"id": "beast_01",
					"name": "Xích Diễm Hồ",
					"realm_label": "Trúc Cơ",
					"loyal": true,
					"active": true,
					"can_toggle": true,
					"f6_loss_risk_pct": 35.0,
				}
			],
			"swarms": [
				{
					"id": "col_01",
					"name": "Phệ Kim Trùng",
					"tier": 2,
					"count": 20,
					"deploy_count": 10,
					"n_eff": 8,
					"can_deploy": true,
					"attrition_risk_pct": 25.0,
					"est_loss_on_defeat": 3,
				}
			],
			"beast_active": {"beast_01": true},
			"deploy_overrides": {"col_01": 10},
			"swarm_budget": 8,
			"swarm_raw_load": 10,
			"overload_notes": ["Swarm exceeds divine sense control cap"],
		},
		"formation_presets": [
			{"id": "", "name": "Plain Row", "is_active": true, "can_switch": true, "can_select": true},
			{"id": "seven_stars", "name": "Seven Stars", "level_eff": 3, "open_nodes": 5, "fuel": 40, "is_active": false, "can_switch": true, "can_select": true},
		],
		"fight_prep": {},
		"held_prep": [],
		"held_belt_pills": [],
	})
	await get_tree().process_frame
	assert_true(prep_ov.find_child("FightPrepIntelForeseen", true, false) != null, "Foreseen renders full Opponent Intel panel")
	var f_txt: String = _collect_visible_text(prep_ov)
	assert_true(f_txt.contains("+1 Realm"), "Foreseen shows realm delta badge")
	assert_true(f_txt.contains("Lightning") and f_txt.contains("Fire"), "Foreseen shows dominant elements")
	assert_true(f_txt.contains("Burn") and f_txt.contains("Silenced"), "Foreseen shows threats/curse tags")
	assert_true(prep_ov.find_child("IntelSustainChip", true, false) != null, "Foreseen surfaces sustain risk chip")
	assert_true(prep_ov.find_child("PrepSwarmTrimWarning", true, false) != null, "Foreseen surfaces F6 swarm trim/overload warning")
	assert_true(prep_ov.find_child("PrepBeastF6Warn_beast_01", true, false) != null, "Foreseen surfaces F6 beast injury risk warning")

	# Beast toggle emits set_fight_prep_beast_active
	var beast_btn: Button = prep_ov.find_child("PrepBeastToggle_beast_01", true, false) as Button
	assert_true(beast_btn != null and not beast_btn.disabled, "Beast toggle button is interactive on Foreseen")
	beast_btn.toggled.emit(false)
	await get_tree().process_frame
	assert_true(
		emitted.any(func(e): return e.action == "set_fight_prep_beast_active" and e.params is Dictionary and e.params.get("beast_id") == "beast_01" and e.params.get("active") == false),
		"Beast toggle emits set_fight_prep_beast_active with exact payload"
	)

	# Swarm deploy button emits set_fight_prep_colony_deploy
	var sw_inc: Button = prep_ov.find_child("PrepSwarmInc_col_01", true, false) as Button
	assert_true(sw_inc != null and not sw_inc.disabled, "Swarm increment button is interactive on Foreseen")
	sw_inc.pressed.emit()
	await get_tree().process_frame
	assert_true(
		emitted.any(func(e): return e.action == "set_fight_prep_colony_deploy" and e.params is Dictionary and e.params.get("colony_id") == "col_01" and int(e.params.get("count", -1)) == 15),
		"Swarm deploy emits set_fight_prep_colony_deploy with exact payload"
	)

	# Formation preset button emits set_diagram_preset
	var form_btn: Button = prep_ov.find_child("PrepFormationPreset_seven_stars", true, false) as Button
	assert_true(form_btn != null and not form_btn.disabled, "Formation preset button is interactive on Foreseen")
	form_btn.pressed.emit()
	await get_tree().process_frame
	assert_true(
		emitted.any(func(e): return e.action == "set_diagram_preset" and e.params is Dictionary and e.params.get("preset_id") == "seven_stars"),
		"Formation preset emits set_diagram_preset with exact preset_id payload"
	)


func test_c_native_lk_rhythm_sync_slot_hold_badges_and_act_ribbons() -> void:
	var fs: FightScreen = _make_screen(Vector2(1920, 1080))
	var f: Dictionary = {
		"winner": "A",
		"ending": "knockout",
		"seconds": 10.0,
		"a": {
			"name": "Lâm Thanh",
			"realm": "Trúc Cơ",
			"roots": "Mộc",
			"arts": [
				{"id": "calm-blade", "name": "Calm Blade", "cd": 2.0, "cost": 20.0, "pool": "qi", "element": "wood", "dtype": "phys"},
				{"id": "sealed-bell", "name": "Sealed Bell", "cd": 3.0, "cost": 15.0, "pool": "qi", "element": "metal", "dtype": "phys"},
			],
			"wards": [],
			"shields": [],
			"companions": [],
			"effect_info": {},
		},
		"b": {
			"name": "Xích Hổ",
			"realm": "Trúc Cơ",
			"roots": "Hỏa",
			"arts": [{"id": "flame-claw", "name": "Flame Claw", "cd": 2.0, "cost": 15.0, "pool": "qi", "element": "fire", "dtype": "fire"}],
			"wards": [],
			"shields": [],
			"companions": [],
			"effect_info": {},
		},
		"autopsy_summary": {"dry_at_ms": 5000, "a": {"dry_at_ms": 5000}, "b": {"dry_at_ms": -1}},
		"rows": [
			_row("pulse", 0, "A", "", [500.0, 100.0]),
			_row("pulse", 0, "B", "", [500.0, 100.0]),
			# At t=2600ms Side A has NOT acted for >2s, yet native LK_RHYTHM says neutral until t=3000ms!
			_row("rhythm", 3000, "A", "composed", [2.0, 0.0]),
			_row("miss", 3200, "A", "sealed-bell", [1.0], "", "silenced"),
			_row("rhythm", 4000, "A", "pressing", [1.0, 2.0]),
			_row("ward_break", 4500, "B", "fire-ward", []),
			_row("pulse", 5000, "A", "", [420.0, 0.0]),
			_row("rhythm", 5500, "A", "neutral", [0.0, 1.0]),
			_row("fatigue", 7000, "A", "", [25.0, 395.0, 25.0]),
			_row("down", 10000, "B", "", []),
		],
	}
	fs.open_fight(f, "Foreseen Duel")

	# 1. At t=2600ms (>2.0s unacted): because native LK_RHYTHM rows exist, Side A MUST remain neutral (NO guessed timer!)
	fs.seek_to_ms(2600.0)
	await get_tree().process_frame
	var modes_2600: Dictionary = Dictionary(fs.hud_telegraph_state("A").get("modes", {}))
	assert_true(bool(modes_2600.get("rhythm_native", false)), "Playback detects native LK_RHYTHM rows")
	assert_eq(str(modes_2600.get("rhythm_state", "")), "neutral", "At 2.6s before LK_RHYTHM, fighter stays neutral (never guessed Composed)")
	assert_false(bool(modes_2600.get("composed", true)), "Composed is false before engine LK_RHYTHM timestamp")

	# 2. At t=3300ms: LK_RHYTHM transitioned to Composed at 3000ms + sealed-bell held by Silenced at 3200ms
	fs.seek_to_ms(3300.0)
	await get_tree().process_frame
	var modes_3300: Dictionary = Dictionary(fs.hud_telegraph_state("A").get("modes", {}))
	assert_eq(str(modes_3300.get("rhythm_state", "")), "composed", "LK_RHYTHM drives Composed at 3.3s")
	assert_true(bool(modes_3300.get("composed", false)), "Composed flag active at 3.3s")
	var card_comp: Dictionary = fs._sheet_tip("A", fs._fight.a).get("fighter_card", {})
	var hdr_comp: PanelContainer = auto_free(FighterCardView.build_header(card_comp, 420.0))
	assert_true(hdr_comp.find_child("FighterRhythmCrest", true, false) != null, "FighterCardView header displays COMPOSED crest")
	var slots_a: Array = fs.art_slots("A")
	assert_eq((slots_a[1] as FightSlot).hold_reason, "Silenced", "FightSlot displays Silenced hold badge from LK_MISS")

	# 3. At t=4200ms: LK_RHYTHM transitioned to Pressing at 4000ms
	fs.seek_to_ms(4200.0)
	await get_tree().process_frame
	var modes_4200: Dictionary = Dictionary(fs.hud_telegraph_state("A").get("modes", {}))
	assert_eq(str(modes_4200.get("rhythm_state", "")), "pressing", "LK_RHYTHM drives Pressing at 4.2s")
	assert_true(bool(modes_4200.get("pressing", false)), "Pressing flag active at 4.2s")
	var card_press: Dictionary = fs._sheet_tip("A", fs._fight.a).get("fighter_card", {})
	var body_press: VBoxContainer = auto_free(VBoxContainer.new())
	add_child(body_press)
	FighterCardView.populate_body(body_press, card_press, 420.0)
	assert_true(body_press.find_child("TelegraphPillPressing", true, false) != null, "FighterCardView renders TelegraphPillPressing on native LK_RHYTHM pressing")
	var strip_a: Control = fs.telegraph_strip("A")
	assert_true(strip_a.find_child("RhythmCrestPillA", false, false) != null, "TelegraphStripA renders RhythmCrestPillA on Pressing")

	# 4. Act-Transition Ribbons on Ward Broken (4500ms), Qi Exhausted (5000ms), and Fatigue Onset (7000ms)
	fs.seek_to_ms(4600.0)
	await get_tree().process_frame
	assert_eq(str(fs.active_act_ribbon().get("kind", "")), "ward_broken", "Ward Broken Act-Transition Ribbon appears at 4.6s")
	fs.seek_to_ms(5100.0)
	await get_tree().process_frame
	assert_eq(str(fs.active_act_ribbon().get("kind", "")), "qi_exhausted", "Qi Exhausted Act-Transition Ribbon appears at 5.1s")
	assert_eq((slots_a[0] as FightSlot).hold_reason, "No Qi", "FightSlot shows No Qi hold badge when Qi drops to 0")
	fs.seek_to_ms(7100.0)
	await get_tree().process_frame
	assert_eq(str(fs.active_act_ribbon().get("kind", "")), "fatigue_onset", "Fatigue Onset Act-Transition Ribbon appears at 7.1s")


func test_d_auto_pace_toggle_cruises_quiet_intervals_and_eases_on_major_casts() -> void:
	var fs: FightScreen = _make_screen(Vector2(1920, 1080))
	var f: Dictionary = {
		"winner": "A",
		"ending": "knockout",
		"seconds": 12.0,
		"a": {
			"name": "A", "realm": "Luyện Khí", "roots": "Kim",
			"arts": [{"id": "cut", "name": "Cut", "cd": 6.0, "cost": 10.0, "pool": "qi", "element": "metal", "dtype": "phys"}],
			"wards": [], "shields": [], "companions": [], "effect_info": {},
		},
		"b": {
			"name": "B", "realm": "Luyện Khí", "roots": "Thổ",
			"arts": [], "wards": [], "shields": [], "companions": [], "effect_info": {},
		},
		"rows": [
			_row("pulse", 0, "A", "", [300.0, 100.0]),
			_row("pulse", 0, "B", "", [300.0, 100.0]),
			_row("art", 6000, "A", "cut", [10.0, 300.0, 90.0]),
			_row("hit", 6000, "A", "cut", [100.0, 100.0, 200.0, 100.0, 300.0, 90.0]),
			_row("down", 12000, "B", "", []),
		],
	}
	fs.open_fight(f, "Spar")
	var ap_btn: Button = fs.auto_pace_button()
	assert_true(ap_btn != null, "AutoPaceBtn exists in PlaybackStrip")
	assert_true(fs.is_auto_pace(), "Auto-Pace defaults ON")

	# Pure pace curve check: quiet interval at 2500ms -> 2.5x; major cast at 6000ms -> 1.0x
	assert_float(fs._pb.recommended_pace(2500.0)).is_equal_approx(2.5, 0.01)
	assert_float(fs._pb.recommended_pace(6000.0)).is_equal_approx(1.0, 0.01)
	var ramp_sp: float = fs._pb.recommended_pace(5450.0)
	assert_true(ramp_sp > 1.0 and ramp_sp < 2.5, "Auto-Pace eases smoothly between 2.5x and 1.0x approaching a cast (got %.2f)" % ramp_sp)

	# Toggle Auto-Pace OFF then ON via button and verify _process advances at ~2.5x during quiet interval
	ap_btn.toggled.emit(false)
	assert_false(fs.is_auto_pace(), "Toggling AutoPaceBtn disables Auto-Pace")
	ap_btn.toggled.emit(true)
	assert_true(fs.is_auto_pace(), "Toggling AutoPaceBtn re-enables Auto-Pace")
	fs.seek_to_ms(2000.0)
	fs._playing = true
	fs._process(0.3)
	assert_float(fs.effective_playback_speed()).is_equal_approx(2.5, 0.05)
	assert_true(fs._t > 2600.0, "Auto-Pace advances faster (~2.5x) during quiet interval (t=%.1f)" % fs._t)

	# Seeking onto the major cast at 6000ms eases effective speed to 1.0x
	fs.seek_to_ms(6000.0)
	fs._playing = true
	fs._process(0.3)
	assert_float(fs.effective_playback_speed()).is_equal_approx(1.0, 0.05)

	# Choosing a manual fixed speed cleanly disables Auto-Pace
	fs.set_speed(2.0, true)
	assert_false(fs.is_auto_pace(), "Manual speed selection disables Auto-Pace")
	assert_float(fs.effective_playback_speed()).is_equal_approx(2.0, 0.01)


func test_e_zero_raw_emojis_in_lane_c1_files() -> void:
	var re_emoji := RegEx.new()
	re_emoji.compile("[\\x{1F300}-\\x{1FAFF}\\x{26A0}\\x{2705}\\x{274C}\\x{2B50}]")
	for rel in [
		"res://src/ui/fight/fight_screen.gd",
		"res://src/ui/fight/fight_playback.gd",
		"res://src/ui/fight/fight_hud_telegraphs.gd",
		"res://src/ui/fight/fight_slot.gd",
		"res://src/ui/fight/fight_log.gd",
		"res://src/ui/fight/fight_log_view.gd",
		"res://src/ui/fight/fighter_card_view.gd",
	]:
		var src: String = FileAccess.get_file_as_string(rel)
		var hit: RegExMatch = re_emoji.search(src)
		assert_true(hit == null, "Zero raw Unicode emojis in %s" % rel)


func test_f_wave_c5_hit_breakdown_hold_reasons_ward_depletion_and_prep_guards() -> void:
	# 1. classify_hold_reason supports sealed_qi and pool_empty
	var h_sealed: Dictionary = FightHudTelegraphs.classify_hold_reason("sealed_qi", TestFixtures.test_loc("en"), false)
	assert_eq(str(h_sealed.get("code", "")), "sealed_qi")
	assert_eq(str(h_sealed.get("tag", "")), "Sealed Qi")
	var h_pool: Dictionary = FightHudTelegraphs.classify_hold_reason("pool_empty", TestFixtures.test_loc("en"), false)
	assert_eq(str(h_pool.get("code", "")), "pool_empty")
	assert_eq(str(h_pool.get("tag", "")), "Pool Empty")

	# 2. ward_qi_spent never 2x double-counts when ward_paid == ward_drain, and falls back to ward_drain when ward_paid == 0
	var f_dup: Dictionary = _autopsy_fight(4200)
	(f_dup["autopsy_summary"]["a"] as Dictionary)["ward_paid"] = 48.0
	(f_dup["autopsy_summary"]["a"] as Dictionary)["ward_drain"] = 48.0
	var bd_dup: Dictionary = FightPlayback.compute_autopsy_breakdowns(f_dup, TestFixtures.test_loc("en"))
	var ward_amt_dup: float = 0.0
	for qrow in Array(bd_dup.get("qi_spent", [])):
		if str((qrow as Dictionary).get("id", "")) == "__ward__":
			ward_amt_dup = float((qrow as Dictionary).get("amount", 0.0))
	assert_float(ward_amt_dup).is_equal_approx(48.0, 0.01)

	var f_dr_only: Dictionary = _autopsy_fight(4200)
	(f_dr_only["a_end"] as Dictionary)["ward_paid"] = 0.0
	(f_dr_only["autopsy_summary"] as Dictionary)["ward_paid"] = 0.0
	(f_dr_only["autopsy_summary"]["a"] as Dictionary)["ward_paid"] = 0.0
	(f_dr_only["autopsy_summary"]["a"] as Dictionary)["ward_drain"] = 18.0
	var bd_dr: Dictionary = FightPlayback.compute_autopsy_breakdowns(f_dr_only, TestFixtures.test_loc("en"))
	var ward_amt_dr: float = 0.0
	for qrow in Array(bd_dr.get("qi_spent", [])):
		if str((qrow as Dictionary).get("id", "")) == "__ward__":
			ward_amt_dr = float((qrow as Dictionary).get("amount", 0.0))
	assert_float(ward_amt_dr).is_equal_approx(18.0, 0.01)

	# 3. derive_act_transitions derives ward_broken from shield depletion even without explicit ward_break row
	var f_dep := {
		"a": {"name": "A", "shields": [{"size": 100.0, "body": false}], "wards": [], "arts": []},
		"b": {"name": "B", "shields": [], "wards": [], "arts": []},
		"rows": [
			{"kind": "hit", "t_ms": 1500, "side": "B", "other": "A", "art": "strike", "values": [120.0, 60.0], "ward_sh": 60.0},
			{"kind": "hit", "t_ms": 2800, "side": "B", "other": "A", "art": "strike", "values": [120.0, 80.0], "ward_sh": 40.0},
		],
	}
	var trs: Array[Dictionary] = FightHudTelegraphs.derive_act_transitions(f_dep, Array(f_dep["rows"]))
	var wb_hits: Array = trs.filter(func(e): return str(e.get("kind", "")) == "ward_broken" and str(e.get("side", "")) == "A")
	assert_eq(wb_hits.size(), 1, "shield depletion derives ward_broken transition")
	assert_float(float((wb_hits[0] as Dictionary).get("t_ms", 0.0))).is_equal_approx(2800.0, 1.0)
	var pb_dep: FightPlayback = FightPlayback.from_fight(f_dep)
	assert_float(pb_dep.recommended_pace(2800.0)).is_equal_approx(1.0, 0.01)

	# 4. HitBreakdown reads body_sh and ward_drain (in addition to body/drain)
	var fs: FightScreen = _make_screen(Vector2(1920, 1080))
	fs.loc = TestFixtures.test_loc("en")
	fs.open_fight(_autopsy_fight(4200), "Foreseen Duel")
	fs.open_hit_breakdown({
		"kind": "hit",
		"t_ms": 1000,
		"side": "B",
		"other": "A",
		"art": "bone-lance",
		"values": [200.0, 90.0, 510.0, 180.0, 650.0, 200.0],
		"ward_sh": 40.0,
		"body_sh": 35.0,
		"ward_drain": 22.0,
	})
	var bd_txt: String = _collect_visible_text(fs.hit_breakdown_panel())
	assert_true(bd_txt.contains("35"), "HitBreakdown displays body_sh (35): %s" % bd_txt)
	assert_true(bd_txt.contains("22"), "HitBreakdown displays ward_drain (22): %s" % bd_txt)

	# 5. Prep controls disable while odds busy, locked colony disables +/Max, and Plain Row localizes in VI
	var fs_vi: FightScreen = _make_screen(Vector2(1920, 1080))
	fs_vi.loc = TestFixtures.test_loc("vi")
	fs_vi.open_fight_prep({
		"situation": "foreseen",
		"companions": {
			"beasts": [{"id": "b1", "name": "Hỏa Hồ", "active": true, "can_toggle": true, "loyal": true}],
			"swarms": [{"id": "c1", "name": "Phệ Kim Trùng", "count": 10, "deploy_count": 2, "can_deploy": true, "deploy_locked_reason_key": "ui.fight.prep_swarm_deploy_locked"}],
		},
		"formation_presets": [
			{"id": "", "name": "Plain Row", "is_active": true, "can_switch": true, "can_select": true},
			{"id": "seven_stars", "name": "Seven Stars", "is_active": false, "can_switch": true, "can_select": true},
		],
		"fight_prep": {},
		"held_prep": [],
		"held_belt_pills": [],
	})
	await get_tree().process_frame
	var plain_btn: Button = fs_vi.find_child("PrepFormationPreset_plain", true, false) as Button
	assert_true(plain_btn != null and not plain_btn.text.contains("Plain Row"), "Plain Row localized in VI locale: %s" % (plain_btn.text if plain_btn != null else ""))
	var inc_locked: Button = fs_vi.find_child("PrepSwarmInc_c1", true, false) as Button
	var max_locked: Button = fs_vi.find_child("PrepSwarmMax_c1", true, false) as Button
	assert_true(inc_locked != null and inc_locked.disabled, "Locked colony disables + button")
	assert_true(max_locked != null and max_locked.disabled, "Locked colony disables Max button")

	fs_vi.set_fight_prep_odds({}, true)
	await get_tree().process_frame
	var form_busy: Button = fs_vi.find_child("PrepFormationPreset_seven_stars", true, false) as Button
	var beast_busy: Button = fs_vi.find_child("PrepBeastToggle_b1", true, false) as Button
	var dec_busy: Button = fs_vi.find_child("PrepSwarmDec_c1", true, false) as Button
	assert_true(form_busy != null and form_busy.disabled, "Formation button disabled while odds busy")
	assert_true(beast_busy != null and beast_busy.disabled, "Beast button disabled while odds busy")
	assert_true(dec_busy != null and dec_busy.disabled, "Swarm controls disabled while odds busy")


func test_g_round2_shield_scaling_prep_busy_tiers_l10n_and_log_brackets() -> void:
	# 1. Council FR2-P1-02: fractional sh.size / w.shield (<= 5.0) scales by qi_base (a_end.linh_luc_base or max pulse Qi)
	var f_frac := {
		"a": {"name": "A", "shields": [{"size": 0.25, "body": false}], "wards": [], "arts": []},
		"b": {"name": "B", "shields": [], "wards": [{"shield": 0.25}], "arts": []},
		"a_end": {"linh_luc_base": 400.0},
		"rows": [
			_row("pulse", 0, "A", "", [500.0, 400.0]),
			_row("pulse", 0, "B", "", [500.0, 400.0]),
			{"kind": "hit", "t_ms": 1000, "side": "B", "other": "A", "art": "strike", "values": [80.0, 40.0], "ward_sh": 40.0},
			{"kind": "hit", "t_ms": 2000, "side": "B", "other": "A", "art": "strike", "values": [80.0, 20.0], "ward_sh": 60.0},
			{"kind": "hit", "t_ms": 1200, "side": "A", "other": "B", "art": "strike", "values": [80.0, 40.0], "ward_sh": 40.0},
			{"kind": "hit", "t_ms": 2400, "side": "A", "other": "B", "art": "strike", "values": [80.0, 20.0], "ward_sh": 60.0},
		],
	}
	var tr_frac: Array[Dictionary] = FightHudTelegraphs.derive_act_transitions(f_frac, Array(f_frac["rows"]))
	var wb_a: Array = tr_frac.filter(func(e): return str(e.get("kind", "")) == "ward_broken" and str(e.get("side", "")) == "A")
	var wb_b: Array = tr_frac.filter(func(e): return str(e.get("kind", "")) == "ward_broken" and str(e.get("side", "")) == "B")
	assert_eq(wb_a.size(), 1, "Fractional sh.size=0.25 * 400=100 breaks on Hit #2, NOT Hit #1")
	assert_float(float((wb_a[0] as Dictionary).get("t_ms", 0.0))).is_equal_approx(2000.0, 1.0)
	assert_eq(wb_b.size(), 1, "Fractional w.shield=0.25 * pulse Qi 400=100 breaks on Hit #2, NOT Hit #1")
	assert_float(float((wb_b[0] as Dictionary).get("t_ms", 0.0))).is_equal_approx(2400.0, 1.0)

	# Pre-scaled synthetic fixture (> 5.0) is preserved as absolute HP (not multiplied by qi_base)
	var f_pre := {
		"a": {"name": "A", "shields": [{"size": 120.0, "body": false}], "wards": [], "arts": []},
		"b": {"name": "B", "shields": [], "wards": [], "arts": []},
		"a_end": {"linh_luc_base": 400.0},
		"rows": [
			{"kind": "hit", "t_ms": 1000, "side": "B", "other": "A", "art": "strike", "values": [120.0, 0.0], "ward_sh": 120.0},
		],
	}
	var tr_pre: Array[Dictionary] = FightHudTelegraphs.derive_act_transitions(f_pre, Array(f_pre["rows"]))
	var wb_pre: Array = tr_pre.filter(func(e): return str(e.get("kind", "")) == "ward_broken" and str(e.get("side", "")) == "A")
	assert_eq(wb_pre.size(), 1, "Pre-scaled size=120.0 fixture preserved without multiplying by qi_base")

	# 2. Codex R04 + R14 + R16: set_fight_prep_busy locks ALL War Room controls & Enter;
	#    two tiers of the same talisman highlight only active tier and switch in 1 click;
	#    named formation diagrams & swarm species localize via resolve_data in EN and VI.
	var fs: FightScreen = _make_screen(Vector2(1920, 1080))
	fs.loc = TestFixtures.test_loc("en")
	var emitted: Array[Dictionary] = []
	var confirmed_cnt := [0]
	fs.fight_prep_changed.connect(func(action: String, params: Variant): emitted.append({"action": action, "params": params}))
	fs.fight_prep_confirmed.connect(func(): confirmed_cnt[0] += 1)

	var prep_ctx := {
		"situation": "foreseen",
		"realm_index": 2,
		"has_slotted_shield_ward": true,
		"held_prep": [
			{"template": "cuong_bao_phu", "name": "Cuồng Bạo Phù", "category": "prep_offense", "tier": 1, "qty": 2},
			{"template": "cuong_bao_phu", "name": "Cuồng Bạo Phù", "category": "prep_offense", "tier": 2, "qty": 1},
			{"template": "huyen_thuan_phu", "name": "Huyền Thuẫn Phù", "category": "prep_defense", "tier": 2, "qty": 1},
		],
		"fight_prep": {
			"offense_prep": {"template": "cuong_bao_phu", "tier": 1},
			"phu_bao_armed": false,
		},
		"slotted_phu_bao": {"name": "Thanh Long Phù Bảo", "tier": 2, "charges": 2, "max_charges": 3},
		"combat_belt_slot_cap": 2,
		"held_belt_pills": [
			{"item_id": "p1", "recipe_id": "hoi_xuan_dan", "name": "Hồi Xuân Đan", "quality": 1, "qty": 3, "trigger": "hp_below", "threshold": 0.4, "dan_doc": 5},
		],
		"dao_prep_choices": {
			"situation": "foreseen",
			"recommended": {"src_single": "opt_a"},
			"choices": [
				{"id": "src_single", "way": "kiem", "way_name": "Kiếm", "requires_effect": "Stance", "mode": "single", "options": ["opt_a", "opt_b"], "default": "opt_a"},
				{"id": "src_range", "way": "kiem", "way_name": "Kiếm", "requires_effect": "Focus", "mode": "int_range", "min": 0, "max": 3, "default": 1},
			],
		},
		"companions": {
			"beasts": [{"id": "b1", "name": "Hỏa Hồ", "active": true, "can_toggle": true, "loyal": true}],
			"swarms": [{"id": "c1", "species_id": "thiet_khai", "name": "Thiết Khải Giáp Trùng", "count": 10, "deploy_count": 4, "can_deploy": true}],
		},
		"formation_presets": [
			{"id": "", "name": "Plain Row", "is_active": true, "can_switch": true, "can_select": true},
			{"id": "tam_tai", "name": "Three Talents", "name_vi": "Tam Tài Trận", "is_active": false, "can_switch": true, "can_select": true},
		],
	}
	fs.open_fight_prep(prep_ctx)
	await get_tree().process_frame

	# Codex R16 (EN): named diagram & swarm species resolve via loc.resolve_data
	var en_form_btn: Button = fs.find_child("PrepFormationPreset_tam_tai", true, false) as Button
	var en_sw_lbl: Label = fs.find_child("PrepSwarmLabel_c1", true, false) as Label
	assert_true(en_form_btn != null and en_form_btn.text.contains("Three Talents"), "EN formation resolves crafting_diagrams: %s" % (en_form_btn.text if en_form_btn != null else ""))
	assert_true(en_sw_lbl != null and en_sw_lbl.text.contains("Iron-Shell Beetle"), "EN swarm resolves creatures_linh_trung: %s" % (en_sw_lbl.text if en_sw_lbl != null else ""))

	# Codex R14: only T1 is highlighted; clicking T2 switches to T2 in 1 click
	var t1_btn: Button = fs.find_child("OffensePrep_cuong_bao_phu_T1", true, false) as Button
	var t2_btn: Button = fs.find_child("OffensePrep_cuong_bao_phu_T2", true, false) as Button
	assert_true(t1_btn != null and t1_btn.button_pressed, "Tier 1 offense talisman is active/highlighted")
	assert_true(t2_btn != null and not t2_btn.button_pressed, "Tier 2 offense talisman is NOT highlighted while Tier 1 active")
	emitted.clear()
	t2_btn.toggled.emit(true)
	await get_tree().process_frame
	assert_true(
		emitted.any(func(e): return e.action == "set_fight_prep_talisman" and e.params is Dictionary and int(e.params.get("tier", 0)) == 2 and bool(e.params.get("on", false))),
		"Clicking Tier 2 switches directly to tier 2 in one click"
	)
	var t1_after: Button = fs.find_child("OffensePrep_cuong_bao_phu_T1", true, false) as Button
	var t2_after: Button = fs.find_child("OffensePrep_cuong_bao_phu_T2", true, false) as Button
	assert_true(t1_after != null and not t1_after.button_pressed, "Tier 1 deselects after switching to Tier 2")
	assert_true(t2_after != null and t2_after.button_pressed, "Tier 2 highlights after 1-click switch")

	# Codex R04: set_fight_prep_busy(true) locks EVERY editable control AND blocks Begin / Enter!
	fs.set_fight_prep_busy(true)
	await get_tree().process_frame
	assert_true(fs.is_fight_prep_busy(), "is_fight_prep_busy() true after set_fight_prep_busy(true)")
	for ctrl_name in [
		"BeginFightBtn",
		"PhuBaoSafetyLatchBtn",
		"OffensePrep_cuong_bao_phu_T1",
		"OffensePrep_cuong_bao_phu_T2",
		"DefensePrep_huyen_thuan_phu",
		"BeltPill_hoi_xuan_dan",
		"BeltPillInc_hoi_xuan_dan",
		"AdvisorPrepPresetBtn",
		"DaoPrepDec_src_range",
		"DaoPrepInc_src_range",
		"DaoPrepOpt_src_single_opt_b",
		"PrepFormationPreset_tam_tai",
		"PrepBeastToggle_b1",
		"PrepSwarmZero_c1",
		"PrepSwarmDec_c1",
		"PrepSwarmInc_c1",
		"PrepSwarmMax_c1",
	]:
		var b: Button = fs.find_child(ctrl_name, true, false) as Button
		assert_true(b != null and b.disabled, "Control '%s' must be disabled while fight prep is busy" % ctrl_name)

	# Enter key must NOT confirm or close overlay while busy
	var enter_ev := InputEventKey.new()
	enter_ev.keycode = KEY_ENTER
	enter_ev.physical_keycode = KEY_ENTER
	enter_ev.pressed = true
	fs._input(enter_ev)
	assert_true(fs.is_fight_prep_open(), "Enter does NOT close FightPrepOverlay while busy")
	assert_eq(confirmed_cnt[0], 0, "Enter does NOT emit fight_prep_confirmed while busy")

	# Unlocking restores interactivity
	fs.set_fight_prep_busy(false)
	await get_tree().process_frame
	assert_false(fs.is_fight_prep_busy(), "is_fight_prep_busy() false after set_fight_prep_busy(false)")
	var begin_ok: Button = fs.find_child("BeginFightBtn", true, false) as Button
	assert_true(begin_ok != null and not begin_ok.disabled, "BeginFightBtn unlocked when idle")

	# Codex R16 (VI): named diagram & swarm species resolve to Vietnamese names
	var fs_vi: FightScreen = _make_screen(Vector2(1920, 1080))
	fs_vi.loc = TestFixtures.test_loc("vi")
	fs_vi.open_fight_prep(prep_ctx)
	await get_tree().process_frame
	var vi_form_btn: Button = fs_vi.find_child("PrepFormationPreset_tam_tai", true, false) as Button
	var vi_sw_lbl: Label = fs_vi.find_child("PrepSwarmLabel_c1", true, false) as Label
	assert_true(vi_form_btn != null and vi_form_btn.text.contains("Tam Tài Trận"), "VI formation resolves crafting_diagrams: %s" % (vi_form_btn.text if vi_form_btn != null else ""))
	assert_true(vi_sw_lbl != null and vi_sw_lbl.text.contains("Thiết Khải Giáp Trùng"), "VI swarm resolves creatures_linh_trung: %s" % (vi_sw_lbl.text if vi_sw_lbl != null else ""))

	# 3. Opus P3-5: fight log "holds" BBCode line has ZERO literal [...] brackets around hold tag
	fs.close_fight_prep()
	fs.open_fight(_autopsy_fight(4200), "Foreseen Duel")
	var miss_bb: String = fs._line_bbcode(_row("miss", 4600, "A", "crimson-slash", [1.0], "", "oom"))
	assert_true(miss_bb.contains("No Qi"), "Fight log miss line renders localized hold tag: %s" % miss_bb)
	assert_false(miss_bb.contains("[No Qi]") or miss_bb.contains("OOM"), "Fight log miss line has zero literal [...] brackets or MMO jargon: %s" % miss_bb)
