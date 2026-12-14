extends DaoTestSuite
## Wave 3 Track A3 UI & Terminal tests for Heavenly Tribulation (#22): AC-TK-80..83.
## Verifies TribulationScreen (attempt confirmation, boss pool, escape-art warning, no leaked draw,
## wave headers, fight summaries, step-by-step progression, Watch Fight replay signal, survival buff
## & reward picker, failure summary, ADR-0005 custom tooltips, accessibility_name), TerminalViews
## formatting helpers, and CharacterWindow tribulation bottleneck / tribulation_tempered readouts.


static func _find(root: Node, node_name: String) -> Node:
	return root.find_child(node_name, true, false)


static func _all_label_text(root: Node) -> String:
	var parts: PackedStringArray = []
	for l in root.find_children("*", "Label", true, false):
		parts.append((l as Label).text)
	return "\n".join(parts)


static func _sample_pool() -> Array:
	return [
		{
			"id": "tk_kim_loi_ton",
			"name": "Kim Lôi Tôn (Golden Thunder Sovereign)",
			"main_kind": "body",
			"weight": 2.0,
			"boss_pool_mult": 1.15,
			"off_estimate": 420.0,
			"ehp_estimate": 8200.0,
			"off_shares": {"body": 0.65, "qi": 0.25, "soul": 0.10},
			"resist": {"phys": 25.0, "lightning": 40.0},
			"arts": ["iron-spark", "anchor-drop", "bone-turning-palm"],
			"reward_label": "Lôi Kích Mộc ×3 (Lightning-Struck Wood)",
			"provisional": true,
		},
		{
			"id": "tk_thien_hoa_kiem",
			"name": "Thiên Hỏa Kiếp (Skyfire Tribulation)",
			"main_kind": "qi",
			"weight": 2.0,
			"boss_pool_mult": 1.10,
			"off_estimate": 430.0,
			"ehp_estimate": 7800.0,
			"off_shares": {"body": 0.20, "qi": 0.65, "soul": 0.15},
			"resist": {"fire": 40.0, "lightning": 40.0},
			"arts": ["forked-light", "rolling-thunder", "cut-the-horse"],
			"reward_label": "Địa Hỏa Tinh ×4 (Earth-Fire Essence)",
			"provisional": true,
		},
		{
			"id": "tk_tam_ma_loi_anh",
			"name": "Tâm Ma Lôi Ảnh (Heart-Demon Thunder Shade)",
			"main_kind": "soul",
			"weight": 1.0,
			"boss_pool_mult": 1.05,
			"off_estimate": 400.0,
			"ehp_estimate": 7600.0,
			"off_shares": {"body": 0.22, "qi": 0.30, "soul": 0.48},
			"resist": {"soul": 30.0, "lightning": 35.0},
			"arts": ["heart-lamp-lance", "mind-thorn", "forked-light"],
			"reward_label": "Linh Căn Quả (Spirit Root Fruit)",
			"provisional": true,
		},
	]


static func _sample_preview(has_escape: bool = false) -> Dictionary:
	return {
		"enabled": true,
		"active": true,
		"step_id": "nguyen_anh_to_hoa_than",
		"from_realm": "nguyen_anh",
		"to_realm": "hoa_than",
		"wave_count": 3,
		"pool": _sample_pool(),
		"setup": {
			"realm_index": 3,
			"realm_label": "Nguyên Anh Đại viên mãn",
			"vitality": 0.95,
			"diagram_id": "ngu_hanh_tran",
			"place_id": "pl_1",
			"place_tags": ["vein"],
			"arts": ["iron-spark", "forked-light", "wind-escape"] if has_escape else ["iron-spark", "forked-light"],
			"talismans": {"loi_phu": 2},
		},
		"has_escape_art": has_escape,
		"escape_warning": "Escape arts cannot flee a Heavenly Tribulation — fleeing fails the tribulation." if has_escape else "",
	}


static func _sample_confirm_view(has_escape: bool = false) -> Dictionary:
	return {
		"mode": "confirm",
		"preview": _sample_preview(has_escape),
		"chance": 0.222,
		"backlash": 12.0,
		"pill": "Hóa Thần Đan",
		"pill_quality": 3,
		"talisman": "held",
		"confirm_bare": false,
		"use_talisman": true,
		"burn_life": false,
		# Even if a caller accidentally passes a leaked draw key, confirm mode must never show it.
		"drawn": ["SECRET_LEAKED_WAVE_1"],
	}


static func _sample_result(survived: bool = true, step_mode: bool = false) -> Dictionary:
	var waves: Array = [
		{
			"wave": 1,
			"header": "Wave 1/3 — Kim Lôi Tôn (Golden Thunder Sovereign) | Start HP 100.0% · Qi 100.0%",
			"boss_id": "tk_kim_loi_ton",
			"boss_name": "Kim Lôi Tôn (Golden Thunder Sovereign)",
			"main_kind": "body",
			"m_eff": 1.15,
			"m_capped": false,
			"start_h": 1.0,
			"start_q": 1.0,
			"fight_seed": 1111,
			"winner": "A",
			"ending": "knockout",
			"seconds": 21.5,
			"health_end": 4200.0,
			"health_max": 6400.0,
			"qi_end": 1200.0,
			"qi_max": 2600.0,
			"deciding_layer": 0,
			"log_rows": [],
			"cleared": true,
		},
		{
			"wave": 2,
			"header": "Wave 2/3 — Thiên Hỏa Kiếp (Skyfire Tribulation) | Start HP 65.6% · Qi 74.2%",
			"boss_id": "tk_thien_hoa_kiem",
			"boss_name": "Thiên Hỏa Kiếp (Skyfire Tribulation)",
			"main_kind": "qi",
			"m_eff": 1.65,
			"m_capped": false,
			"start_h": 0.65625,
			"start_q": 0.742,
			"fight_seed": 2222,
			"winner": "A" if survived else "B",
			"ending": "knockout",
			"seconds": 32.0,
			"health_end": 2100.0 if survived else 0.0,
			"health_max": 6400.0,
			"qi_end": 650.0 if survived else 120.0,
			"qi_max": 2600.0,
			"deciding_layer": 1,
			"log_rows": [],
			"cleared": survived,
		},
	]
	if survived:
		waves.append({
			"wave": 3,
			"header": "Wave 3/3 — Tâm Ma Lôi Ảnh (Heart-Demon Thunder Shade) | Start HP 32.8% · Qi 53.0%",
			"boss_id": "tk_tam_ma_loi_anh",
			"boss_name": "Tâm Ma Lôi Ảnh (Heart-Demon Thunder Shade)",
			"main_kind": "soul",
			"m_eff": 2.3625,
			"m_capped": false,
			"start_h": 0.328125,
			"start_q": 0.53,
			"fight_seed": 3333,
			"winner": "A",
			"ending": "knockout",
			"seconds": 38.4,
			"health_end": 640.0,
			"health_max": 6400.0,
			"qi_end": 410.0,
			"qi_max": 2600.0,
			"deciding_layer": 2,
			"log_rows": [],
			"cleared": true,
		})
	var buff := {
		"step_id": "nguyen_anh_to_hoa_than",
		"source": "tribulation_tempered",
		"label": "Thiên Kiếp tôi luyện (Tribulation-Tempered)",
		"mods": [
			{"stat": "attack_pct", "value": 30.0},
			{"stat": "defense_pct", "value": 30.0},
		],
	}
	var rewards: Array = [
		{"kind": "material", "template": "loi_kich_moc", "qty": 3, "rarity": 5, "label": "Lôi Kích Mộc ×3 (Lightning-Struck Wood)"},
		{"kind": "material", "template": "dia_hoa_tinh", "qty": 4, "rarity": 4, "label": "Địa Hỏa Tinh ×4 (Earth-Fire Essence)"},
		{"kind": "treasure", "template": "linh_can_qua", "qty": 1, "rarity": 5, "label": "Linh Căn Quả (Spirit Root Fruit)"},
	]
	return {
		"ok": true,
		"step_mode": step_mode,
		"tribulation_id": 900123 if survived else 900456,
		"step_id": "nguyen_anh_to_hoa_than",
		"survived": survived,
		"final_ending": "survived" if survived else "failed",
		"fail_reason": "" if survived else "knockout",
		"waves_cleared": 3 if survived else 1,
		"wave_count": 3,
		"waves": waves,
		"fatal_wave": 0 if survived else 2,
		"fatal_boss": {} if survived else {"id": "tk_thien_hoa_kiem", "name": "Thiên Hỏa Kiếp (Skyfire Tribulation)"},
		"tempered_buff": buff if survived else {},
		"reward_choices": rewards if survived else [],
		"pending_reward": {"step_id": "nguyen_anh_to_hoa_than", "choices": rewards, "buff": buff} if survived else {},
		"notes": [],
	}


func _screen(v: Dictionary, locked: bool = false) -> TribulationScreen:
	var s: TribulationScreen = auto_free(TribulationScreen.new())
	add_child(s)
	s.show_view(v, "", locked)
	return s


func test_ac_tk_80_tribulation_screen_confirm_shows_odds_warning_pool_setup_and_no_draw() -> void:
	var sc: TribulationScreen = _screen(_sample_confirm_view(false))
	assert_eq(sc.kind(), "tribulation")
	assert_eq(sc.active_mode(), TribulationScreen.MODE_CONFIRM)
	assert_true(_find(sc, "TribulationWarningBanner") != null, "high-stakes warning banner shown")
	assert_true(_find(sc, "OddsSummary") != null, "odds summary inset shown")
	assert_true(_find(sc, "SetupSummary") != null, "player setup summary inset shown")
	assert_true(_find(sc, "BossPool") != null, "boss pool inset shown")
	assert_true(_find(sc, "DrawHiddenNote") != null, "explicitly notes draw is hidden")
	assert_true(_find(sc, "EscapeArtWarning") == null, "escape-art warning hidden when no escape art is slotted")

	var txt: String = _all_label_text(sc)
	assert_true(txt.contains("22.2 %"), "shows pill roll chance")
	assert_true(txt.contains("3 consecutive boss waves"), "shows wave_count")
	assert_true(txt.contains("Purple-Gold Thunder Sovereign") or txt.contains("Kim Lôi Tôn"), "pool boss 1 shown")
	assert_true(txt.contains("Skyfire Furnace Tribulation") or txt.contains("Thiên Hỏa"), "pool boss 2 shown")
	assert_true(txt.contains("Heart-Demon Mirror Shade") or txt.contains("Tâm Ma"), "pool boss 3 shown")
	assert_true(txt.contains("Weight 2.0 (40%)"), "shows boss draw weight and share")
	assert_true(txt.contains("ngu_hanh_tran"), "shows player setup formation")
	assert_true(txt.contains("vein, tribulation"), "shows ground tags including tribulation")
	assert_false(txt.contains("SECRET_LEAKED_WAVE_1"), "never shows any pre-rolled draw (AC-TK-80)")

	var got: Array = []
	sc.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	var cancelled: Array = []
	sc.confirm_cancelled.connect(func(): cancelled.append(true))
	(_find(sc, "ConfirmAttempt") as Button).pressed.emit()
	(_find(sc, "BackOut") as Button).pressed.emit()
	assert_eq(got, [["breakthrough", [false, true, false]]], "Confirm Attempt emits breakthrough action")
	assert_eq(cancelled.size(), 1, "Back out emits confirm_cancelled")


func test_ac_tk_81_tribulation_screen_escape_art_warning_only_when_slotted() -> void:
	var sc: TribulationScreen = _screen(_sample_confirm_view(true))
	var warn: Node = _find(sc, "EscapeArtWarning")
	assert_true(warn != null, "escape-art warning shown when escape art is slotted (AC-TK-81)")
	var lbl: Label = _find(sc, "EscapeArtWarningLabel") as Label
	assert_true(lbl != null and lbl.text.contains("Escape arts cannot flee"), "warning explains fleeing fails tribulation")


func test_ac_tk_82_tribulation_screen_wave_headers_summary_step_mode_and_watch_fight_signal() -> void:
	# Step-by-step progression reveals wave 1 first, then wave 2, wave 3, then final outcome.
	var sc: TribulationScreen = _screen(_sample_result(true, true))
	assert_eq(sc.active_mode(), TribulationScreen.MODE_RESULT)
	assert_eq(sc.revealed_count(), 1, "step_mode starts with wave 1 revealed")
	assert_false(sc.showing_final(), "final outcome held until waves revealed")
	assert_true(_find(sc, "WaveHeader_1") != null)
	assert_true(_find(sc, "WaveHeader_2") == null, "wave 2 not revealed yet")
	assert_true(_find(sc, "NextWave") is Button)

	var h1: Label = _find(sc, "WaveHeader_1") as Label
	assert_eq(h1.text, "Wave 1 / 3 — Purple-Gold Thunder Sovereign | Start HP 100% · Qi 100%")
	var s1: Label = _find(sc, "WaveSummary_1") as Label
	assert_true(s1.text.contains("Knockout") and s1.text.contains("21.5 s") and s1.text.contains("Body (Physical)"),
		"wave 1 summary names ending, time, HP/Qi, and deciding layer: %s" % s1.text)

	# Watch Fight signal emits wave index and fight replay payload for FightScreen
	var watched: Array = []
	sc.watch_fight_requested.connect(func(idx: int, data: Dictionary): watched.append([idx, data]))
	(_find(sc, "WatchFight_1") as Button).pressed.emit()
	assert_eq(watched.size(), 1, "WatchFight_1 emits watch_fight_requested")
	assert_eq(int(watched[0][0]), 0, "wave_index is 0-based")
	var payload: Dictionary = watched[0][1]
	assert_eq(str(payload.boss_id), "tk_kim_loi_ton")
	assert_eq(int(payload.fight_seed), 1111)
	assert_eq(int(payload.deciding_layer), 0)

	# Advance waves -> reveal wave 2, wave 3, then final result
	(_find(sc, "NextWave") as Button).pressed.emit()
	assert_eq(sc.revealed_count(), 2)
	var h2: Label = _find(sc, "WaveHeader_2") as Label
	assert_true(h2 != null and h2.text.begins_with("Wave 2 / 3 — Skyfire Furnace Tribulation") and h2.text.contains("Start HP 65.6%") and h2.text.contains("Qi 74.2%"),
		"wave 2 header matches AC-TK-82: %s" % (h2.text if h2 != null else "null"))
	(_find(sc, "NextWave") as Button).pressed.emit()
	assert_eq(sc.revealed_count(), 3)
	assert_true(_find(sc, "ShowResult") is Button, "ShowResult offered after last wave")
	(_find(sc, "ShowResult") as Button).pressed.emit()
	assert_true(sc.showing_final(), "final result revealed")
	assert_true(_find(sc, "TemperedBuffPanel") != null)


func test_ac_tk_83_tribulation_screen_survival_buff_and_reward_choice_signal() -> void:
	var sc: TribulationScreen = _screen(_sample_result(true, false))
	assert_true(_find(sc, "TemperedBuffPanel") != null, "tribulation_tempered buff panel shown")
	assert_true(_find(sc, "RewardPicker") != null, "reward choice picker shown")
	var txt: String = _all_label_text(sc)
	assert_true(txt.contains("tribulation_tempered") and txt.contains("60 W"), "buff source and 60 W shown")
	assert_true(
		txt.contains("+30%")
		and (txt.contains("Attack") or txt.contains("Công kích"))
		and (txt.contains("Defense") or txt.contains("Phòng ngự")),
		"buff stat mods shown"
	)
	assert_true(txt.contains("Lôi Kích Mộc") and txt.contains("Địa Hỏa Tinh") and txt.contains("Linh Căn Quả"), "all 3 reward choices shown")

	var picked: Array = []
	sc.action_requested.connect(func(a: String, args: Array): picked.append([a, args]))
	(_find(sc, "ChooseReward_1") as Button).pressed.emit()
	assert_eq(picked, [["choose_tribulation_reward", [1]]], "ChooseReward_1 emits choose_tribulation_reward with index 1")

	var cont: Array = []
	sc.continue_requested.connect(func(ok: bool): cont.append(ok))
	(_find(sc, "ContinueAfterTribulation") as Button).pressed.emit()
	assert_eq(cont, [true])


func test_tribulation_screen_failure_summary_names_fatal_wave_boss_and_layer() -> void:
	var sc: TribulationScreen = _screen(_sample_result(false, false))
	assert_true(_find(sc, "FailureSummary") != null, "failure summary rendered")
	assert_true(_find(sc, "TemperedBuffPanel") == null, "no buff panel on failure")
	assert_true(_find(sc, "RewardPicker") == null, "no reward picker on failure")
	var head: Label = _find(sc, "FailureHeadline") as Label
	var det: Label = _find(sc, "FailureDetail") as Label
	assert_true(head.text.contains("Wave 2") and (head.text.contains("Skyfire Furnace Tribulation") or head.text.contains("Thiên Hỏa")), "names fatal wave and boss")
	assert_true(det.text.contains("Qi (Elemental)") and det.text.contains("1 / 3"), "names deciding layer and waves cleared")


func test_tribulation_screen_uses_custom_tooltips_and_accessibility_names() -> void:
	for v in [_sample_confirm_view(true), _sample_result(true, false)]:
		var sc: TribulationScreen = _screen(v)
		for ctrl in sc.find_children("*", "Control", true, false):
			assert_eq((ctrl as Control).tooltip_text, "", "zero built-in tooltip_text on %s (ADR-0005)" % ctrl.name)
		for btn in sc.find_children("*", "Button", true, false):
			var b: Button = btn as Button
			assert_true(b.accessibility_name != "", "button %s has accessibility_name" % b.name)
		assert_true(sc.first_focus() != null, "first_focus returns a valid Control")


func test_ac_tk_80_81_terminal_views_preview_pool_escape_warning_and_no_draw() -> void:
	var io := TerminalIO.new()
	io.color = false
	var prev_no_esc: Dictionary = _sample_preview(false)
	prev_no_esc["drawn"] = ["LEAKED_BOSS_NEVER_PRINT"]
	var odds := {"chance": 0.222, "pill": {"name": "Hóa Thần Đan", "quality": 3}, "backlash": 12.0}
	var lines: Array = TerminalViews.tribulation_preview(prev_no_esc, io, odds)
	var joined: String = "\n".join(lines)
	assert_true(joined.contains("22.2%"), "terminal preview shows pill roll chance")
	assert_true(joined.contains("DEATH"), "terminal preview shows high-stakes warning")
	assert_true(joined.contains("Waves: 3"), "terminal preview shows wave_count")
	assert_true(joined.contains("Kim Lôi Tôn") and joined.contains("weight 2.0 (40%)"), "terminal preview lists boss pool + weights")
	assert_true(joined.contains("ngu_hanh_tran") and joined.contains("vein, tribulation"), "terminal preview lists setup + ground tags")
	assert_false(joined.contains("Escape Art"), "no escape-art warning when none slotted")
	assert_false(joined.contains("LEAKED_BOSS_NEVER_PRINT"), "never prints a pre-rolled draw")

	var lines_esc: Array = TerminalViews.tribulation_preview(_sample_preview(true), io, odds)
	var joined_esc: String = "\n".join(lines_esc)
	assert_true(joined_esc.contains("WARNING (Escape Art)") and joined_esc.contains("Escape arts cannot flee"),
		"terminal preview warns about slotted escape art (AC-TK-81)")


func test_ac_tk_82_83_terminal_views_wave_headers_survival_buff_rewards_and_failure() -> void:
	var io := TerminalIO.new()
	io.color = false
	var surv: Array = TerminalViews.tribulation_result(_sample_result(true, false), io)
	var s_txt: String = "\n".join(surv)
	assert_true(s_txt.contains("Wave 1 / 3 — Kim Lôi Tôn (Golden Thunder Sovereign) | Start HP 100% · Qi 100%"), "AC-TK-82 wave 1 header")
	assert_true(s_txt.contains("Wave 2 / 3 — Thiên Hỏa Kiếp (Skyfire Tribulation) | Start HP 65.6% · Qi 74.2%"), "AC-TK-82 wave 2 header")
	assert_true(s_txt.contains("Wave 3 / 3 — Tâm Ma Lôi Ảnh (Heart-Demon Thunder Shade) | Start HP 32.8% · Qi 53%"), "AC-TK-82 wave 3 header")
	assert_true(s_txt.contains("deciding layer: Body (Physical)") and s_txt.contains("deciding layer: Soul"), "fight summaries include deciding layer")
	assert_true(s_txt.contains("LASTING BUFF") and s_txt.contains("tribulation_tempered") and s_txt.contains("+30% attack_pct"), "AC-TK-83 buff readout")
	assert_true(s_txt.contains("1) Lôi Kích Mộc") and s_txt.contains("2) Địa Hỏa Tinh") and s_txt.contains("3) Linh Căn Quả"), "AC-TK-83 numbered rewards")

	var fail: Array = TerminalViews.tribulation_result(_sample_result(false, false), io)
	var f_txt: String = "\n".join(fail)
	assert_true(f_txt.contains("FAILED (1/3)") and f_txt.contains("Wave 2 against Thiên Hỏa Kiếp"), "failure names fatal wave and boss")
	assert_true(f_txt.contains("No lasting buff or reward granted"), "failure confirms no buff/reward")


func test_character_window_surfaces_tribulation_bottleneck_pool_escape_warning_and_tempered_buff() -> void:
	var v := {
		"id": "p_na", "name": "Hàn Lập", "alive": true, "is_player": true,
		"realm_label": "Nguyên Anh Đại viên mãn", "level": 100, "layer": 0,
		"sect": "", "rank": "", "age": 240.0, "lifespan": 1200.0, "power": 50000, "provisional": false,
		"cultivation": {
			"tu_vi": 10000.0, "requirement": 10000.0, "rate": 0.0, "seasons_to_next": -1, "held": true, "top": false,
			"bottleneck": {
				"tu_vi": 10000.0, "bar_cost": 10000.0, "full": true,
				"condition": "", "condition_met": true,
				"pill": "Hóa Thần Đan", "pill_quality": 2, "talisman": "held",
				"chance": 0.25, "backlash": 15.0, "bare_attempts": 0, "bare_cap": 3,
				"tribulation": _sample_preview(true),
			},
		},
		"tribulation_buffs": [{
			"step_id": "nguyen_anh_to_hoa_than",
			"source": "tribulation_tempered",
			"label": "Thiên Kiếp tôi luyện (Tribulation-Tempered)",
			"mods": [{"stat": "attack_pct", "value": 30.0}, {"stat": "defense_pct", "value": 30.0}],
		}],
		"roots": {"tier": "Song linh căn", "speed": 1.2, "elements": [{"id": "hoa", "name": "Hỏa", "purity": 80.0, "grade": "Thượng phẩm", "role": "attack"}], "variants": []},
		"talents": [{"id": "can_cot", "name": "Căn cốt", "value": 70.0, "grade": "Thượng", "bonus": 0}],
		"vitals": [{"key": "health", "label": "Health (khí huyết)", "value": 6400.0, "max": 6400.0}],
		"combat": [{"key": "block", "label": "Block", "value": 12.0}],
		"slots": [{"slot": "main", "index": 0, "tech": {}}, {"slot": "aux", "index": 0, "tech": {}}],
		"known": [], "speed_label": "fire = x1.00", "gear": [], "crafts": [],
		"dao_do": {"open": 20, "unspent": 2},
		"fate": {"origin": "Tán tu", "background": "", "birth_mode": "thien_dinh", "perks": []},
		"breakdowns": {"rate": {"total": 0.0, "lines": []}, "lifespan": {"total": 1200.0, "lines": []}},
	}
	var w: CharacterWindow = auto_free(CharacterWindow.new())
	add_child(w)
	w.show_view(v, "", false)

	assert_true(_find(w, "TribulationStatus") != null, "CharacterWindow shows TribulationStatus in bottleneck")
	assert_true(_find(w, "TribulationEscapeWarning") != null, "CharacterWindow surfaces escape-art warning")
	assert_true(_find(w, "TribulationTemperedBadge") != null, "CharacterWindow surfaces tribulation_tempered buff badge on Overview")
	assert_true(_find(w, "TribulationPoolPreview") == null, "pool preview collapsed initially")

	# Expand pool preview
	(_find(w, "ToggleTribulationPool") as Button).pressed.emit()
	assert_true(_find(w, "TribulationPoolPreview") != null, "pool preview expands on toggle")
	var pool_txt: String = _all_label_text(_find(w, "TribulationPoolPreview"))
	assert_true(pool_txt.contains("Purple-Gold Thunder Sovereign") or pool_txt.contains("Kim Lôi Tôn"), "expanded pool lists bosses")

	# Arm breakthrough -> shows tribulation armed warning while keeping standard ask line
	(_find(w, "AttemptBreakthrough") as Button).pressed.emit()
	assert_true(_find(w, "TribulationArmedWarning") != null, "armed breakthrough warns about Heavenly Tribulation")

	# Fate tab also lists the tribulation_tempered buff
	w.open_tab("fate")
	assert_true(_find(w, "FateTribulationBuff") != null, "Fate tab shows tribulation_tempered buff")
	assert_eq(w.section_keys(), ["fate", "lifespan"], "section_keys unchanged")


func test_live_game_query_preview_and_result_roundtrip_into_screen_and_terminal() -> void:
	var gd: GameData = game_data().duplicate_for_test() if game_data().has_method("duplicate_for_test") else GameData.load_from("res://assets/data")
	gd.file("tribulation_rules")["tribulation_enabled"] = true
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	s.db = WorldDB.new()
	s.year = 1400
	s.season = 0
	s.seed_value = 7777
	s.rng.seed = 7777
	var pl_id: String = s.db.add("places", {
		"name": "Lôi Sơn", "type": "mountain", "kind": "wild", "region_id": "",
		"density": 2.5, "danger": 3, "market": false, "bounties": false, "links": [], "sect_id": "",
		"qi": {"land_density": 2.5, "shares": {"hoa": 0.5, "kim": 0.5}, "variants": []},
	})
	var p := TestFixtures.character({"hoa": 80, "kim": 70}, 70, 3)
	p.name = "Lôi Tu"
	p.stage = 3
	p.level = 100
	p.tu_vi = Ladder.bar_cost(gd, 3)
	p.location_id = pl_id
	p.home_id = pl_id
	p.id = s.db.add("people", p.to_dict())
	s.player = p
	s._wire()
	s.sync_player()

	var preview: Dictionary = GameQuery.tribulation_preview(s)
	assert_true(bool(preview.get("active", false)), "GameQuery.tribulation_preview active at NS GP")
	assert_eq(int(preview.get("wave_count", 0)), 3)
	assert_eq(Array(preview.get("pool", [])).size(), 9, "full 9-boss Step 2 pool exposed")
	for pb in Array(preview.get("pool", [])):
		for ef in Array((pb as Dictionary).get("effects", [])):
			var efs: String = str(ef)
			assert_false(efs.begins_with("tk:") or efs.begins_with("tk_"), "internal FightCore effect ID must not leak into preview: %s" % efs)

	var sc: TribulationScreen = _screen(preview)
	assert_eq(sc.active_mode(), TribulationScreen.MODE_CONFIRM)
	assert_true(_find(sc, "BossCard_tk_kim_loi_ton") != null, "renders real boss pool record from GameQuery")
	assert_true(_find(sc, "BossTactical_tk_kim_loi_ton") != null, "renders visible tactical note on boss card")

	var io := TerminalIO.new()
	io.color = false
	var t_lines: Array = TerminalViews.tribulation_preview_for(s, io)
	var t_joined: String = "\n".join(t_lines)
	assert_true(t_joined.contains("Kim Lôi Tôn") or t_joined.contains("Purple-Gold Thunder Sovereign"), "TerminalViews.tribulation_preview_for formats live GameQuery preview")


func test_act11_live_l10n_refresh_tactical_note_lore_tip_and_step1_40w_buff() -> void:
	var gd := game_data()
	var l10n_cfg: Dictionary = gd.file("l10n_config")
	var loc_iso := Loc.new(l10n_cfg, TranslationDomain.new())
	loc_iso.set_locale("en")

	var step1: Dictionary = TribulationRules.step_by_id(gd, "ket_dan_to_nguyen_anh")
	var pool1: Array = []
	for b in TribulationRules.bosses_for_step(gd, "ket_dan_to_nguyen_anh"):
		var rew: Dictionary = Dictionary(b.get("reward", {}))
		pool1.append({
			"id": str(b.id), "name": str(b.name), "lore": str(b.get("lore", "")),
			"tactical_note": str(b.get("tactical_note", "")), "main_kind": str(b.main_kind),
			"weight": float(b.weight), "boss_pool_mult": float(b.boss_pool_mult),
			"off_estimate": float(b.off_estimate), "ehp_estimate": float(b.ehp_estimate),
			"off_shares": Dictionary(b.off_shares).duplicate(true), "resist": Dictionary(b.resist).duplicate(true),
			"arts": Array(b.build.arts).map(func(a): return str(a.get("lib", ""))),
			"reward_label": str(rew.get("label", "")), "provisional": bool(b.get("provisional", false)),
		})
	var confirm_s1 := {
		"mode": "confirm", "chance": 0.31, "backlash": 5.0, "pill": "Hóa Anh Đan", "pill_quality": 2,
		"preview": {
			"enabled": true, "active": true, "step_id": "ket_dan_to_nguyen_anh",
			"step_name": str(step1.name), "step_lore": str(step1.lore), "tempered_buff_w": 40.0,
			"from_realm": "ket_dan", "to_realm": "nguyen_anh", "wave_count": 2,
			"pool": pool1, "setup": {"realm_index": 2, "realm_label": "Kết Đan Đại viên mãn", "vitality": 1.0, "arts": [], "talismans": {}},
			"has_escape_art": false, "escape_warning": "",
		},
	}

	var sc: TribulationScreen = auto_free(TribulationScreen.new())
	sc.loc = loc_iso
	add_child(sc)
	sc.show_view(confirm_s1, "", false)

	# 1. EN confirm shows Step 1 title, lore, visible tactical note, and lore inside TooltipLayer.set_tip (zero tooltip_text)
	var en_txt: String = _all_label_text(sc)
	assert_true(en_txt.contains("Minor Nascent-Soul Tribulation"), "EN Step 1 title rendered")
	assert_true(_find(sc, "StepLoreLabel") != null, "Step lore rendered in header")
	assert_true(_find(sc, "BossTactical_tk_na_canh_loi_chuy") != null, "Step 1 boss tactical note rendered on card")
	var card_en: Control = _find(sc, "BossCard_tk_na_canh_loi_chuy") as Control
	assert_true(card_en != null and card_en.tooltip_text == "", "zero built-in tooltip_text on boss card")
	var tip_en: Variant = card_en.get_meta(TooltipLayer.META) if card_en.has_meta(TooltipLayer.META) else null
	assert_true(tip_en is Dictionary and str((tip_en as Dictionary).get("summary", "")).contains("White-gold killing qi"), "boss lore rendered inside TooltipLayer.set_tip")

	# 2. Live switch to VI via refresh_locale()
	loc_iso.set_locale("vi")
	sc.refresh_locale()
	var vi_txt: String = _all_label_text(sc)
	assert_true(vi_txt.contains("Nguyên Anh Tiểu Thiên Kiếp"), "VI Step 1 title live-updated via refresh_locale()")
	assert_true(vi_txt.contains("Canh Kim Lôi Chùy"), "VI boss name live-updated")
	var card_vi: Control = _find(sc, "BossCard_tk_na_canh_loi_chuy") as Control
	var tip_vi: Variant = card_vi.get_meta(TooltipLayer.META) if card_vi.has_meta(TooltipLayer.META) else null
	assert_true(tip_vi is Dictionary and str((tip_vi as Dictionary).get("summary", "")).contains("Sát khí bạch kim"), "VI boss lore live-updated in TooltipLayer")

	# 3. Live switch to en_PSEUDO via refresh_locale()
	loc_iso.set_locale(Loc.PSEUDO_LOCALE)
	sc.refresh_locale()
	assert_true(_all_label_text(sc).contains("««"), "en_PSEUDO wraps localized strings cleanly")

	# 4. Step 1 result renders dynamic 40 W buff + localized reward label
	loc_iso.set_locale("en")
	var res_s1 := {
		"mode": "result", "tribulation_id": 88001, "step_id": "ket_dan_to_nguyen_anh",
		"tempered_buff_w": 40.0, "wave_count": 2, "waves_cleared": 2, "survived": true,
		"waves": [
			{"wave": 1, "boss_id": "tk_na_canh_loi_chuy", "boss_name": "Canh Kim Lôi Chùy", "main_kind": "body", "m_eff": 1.15, "start_h": 1.0, "start_q": 1.0, "ending": "knockout", "seconds": 14.0, "health_end": 3000.0, "health_max": 4000.0, "qi_end": 1200.0, "qi_max": 2000.0, "deciding_layer": 0, "cleared": true, "log_rows": []},
			{"wave": 2, "boss_id": "tk_na_tam_ma_dao_anh", "boss_name": "Tâm Ma Đạo Ảnh", "main_kind": "soul", "m_eff": 1.54, "start_h": 0.75, "start_q": 0.85, "ending": "knockout", "seconds": 18.0, "health_end": 1900.0, "health_max": 4000.0, "qi_end": 800.0, "qi_max": 2000.0, "deciding_layer": 2, "cleared": true, "log_rows": []},
		],
		"tempered_buff": {"step_id": "ket_dan_to_nguyen_anh", "source": "tribulation_tempered_na", "budget_w": 40.0, "label": "Minor Tribulation-Tempered", "mods": [{"stat": "attack_pct", "value": 14.0}, {"stat": "defense_pct", "value": 14.0}, {"stat": "tam_ma_resist_pct", "value": 8.0}]},
		"reward_choices": [{"boss_id": "tk_na_canh_loi_chuy", "kind": "treasure", "template": "thien_cong_dao_tinh", "qty": 1, "rarity": 4, "label": "Thiên Công Đạo Tinh"}],
		"pending_reward": {"step_id": "ket_dan_to_nguyen_anh", "choices": [{"boss_id": "tk_na_canh_loi_chuy", "kind": "treasure", "template": "thien_cong_dao_tinh", "qty": 1, "rarity": 4, "label": "Thiên Công Đạo Tinh"}]},
	}
	sc.show_view(res_s1, "", false)
	var r_en_txt: String = _all_label_text(sc)
	assert_true(r_en_txt.contains("Minor Tribulation-Tempered") and r_en_txt.contains("tribulation_tempered_na") and r_en_txt.contains("40 W"), "Step 1 result shows dynamic 40 W buff")
	assert_true(r_en_txt.contains("Heavenly-Artisan Dao Crystal"), "Step 1 reward card live-localizes via boss_id")
	for ctrl in sc.find_children("*", "Control", true, false):
		assert_eq((ctrl as Control).tooltip_text, "", "zero built-in tooltip_text on Step 1 result %s" % ctrl.name)


func test_act11_vi_zero_english_leaks_in_confirm_result_and_tooltips() -> void:
	var gd := game_data()
	var l10n_cfg: Dictionary = gd.file("l10n_config")
	var loc_vi := Loc.new(l10n_cfg, TranslationDomain.new())
	loc_vi.set_locale("vi")

	var sc: TribulationScreen = auto_free(TribulationScreen.new())
	sc.loc = loc_vi
	add_child(sc)

	# 1. Confirm mode with has_escape_art: true + pill_quality + baseline_ref
	var cf: Dictionary = _sample_confirm_view(true)
	(cf["preview"] as Dictionary)["baseline_ref"] = {"off": 1500.0, "ehp": 9400.0}
	sc.show_view(cf, "", false)
	var all_vi_parts: PackedStringArray = [_all_label_text(sc)]
	for ctrl in sc.find_children("*", "Control", true, false):
		var c_ctrl: Control = ctrl as Control
		if not c_ctrl.has_meta(TooltipLayer.META):
			continue
		var tv: Variant = c_ctrl.get_meta(TooltipLayer.META)
		if tv is Dictionary:
			var td: Dictionary = tv as Dictionary
			for fk in ["title", "fact", "summary"]:
				all_vi_parts.append(str(td.get(fk, "")))
			for ln in Array(td.get("lines", [])):
				all_vi_parts.append(str(ln))
		elif tv is String:
			all_vi_parts.append(tv as String)
	var vi_cf_txt: String = "\n".join(all_vi_parts)
	assert_true(vi_cf_txt.contains("Công pháp độn tẩu không thể thoát khỏi Thiên Kiếp"), "VI escape warning localized")
	assert_true(vi_cf_txt.contains("(phẩm chất 3)"), "VI pill quality localized")
	assert_true(vi_cf_txt.contains("Thể (Vật lý)"), "VI threat label localized")
	assert_true(vi_cf_txt.contains("Vật lý +25"), "VI resistance dtype localized")
	for banned in [
		"Escape arts cannot flee",
		"Weight ",
		"Body (Physical)",
		"Qi (Elemental)",
		"(quality ",
		"Đột phá pill",
		"tung xúc xắc",
		"ngân sách",
		"tk:",
	]:
		assert_false(vi_cf_txt.contains(banned), "VI confirm mode must not leak '%s'" % banned)

	# 2. Result mode (survived) in VI
	var rs: Dictionary = _sample_result(true, false)
	(rs["tempered_buff"] as Dictionary)["budget_w"] = 60.0
	sc.show_view(rs, "", false)
	var all_rs_parts: PackedStringArray = [_all_label_text(sc)]
	for ctrl in sc.find_children("*", "Control", true, false):
		var c_ctrl2: Control = ctrl as Control
		if not c_ctrl2.has_meta(TooltipLayer.META):
			continue
		var tv2: Variant = c_ctrl2.get_meta(TooltipLayer.META)
		if tv2 is Dictionary:
			var td2: Dictionary = tv2 as Dictionary
			for fk2 in ["title", "fact", "summary"]:
				all_rs_parts.append(str(td2.get(fk2, "")))
			for ln2 in Array(td2.get("lines", [])):
				all_rs_parts.append(str(ln2))
	var vi_rs_txt: String = "\n".join(all_rs_parts)
	assert_true(vi_rs_txt.contains("Hạ gục"), "VI ending localized")
	assert_true(vi_rs_txt.contains("Thể (Vật lý)") and vi_rs_txt.contains("Khí (Ngũ hành)"), "VI deciding layers localized")
	assert_true(vi_rs_txt.contains("Công kích") and vi_rs_txt.contains("Phòng ngự"), "VI tempered buff stats localized")
	assert_true(vi_rs_txt.contains("Chí bảo") and vi_rs_txt.contains("Nguyên liệu"), "VI reward kinds localized")
	assert_true(vi_rs_txt.contains("Đợt 1 / 3"), "VI wave header localized")
	for banned_r in [
		"Knockout",
		"Body (Physical)",
		"Qi (Elemental)",
		"Treasure",
		"Material",
		"Wave 1 / 3",
		"attack_pct",
		"defense_pct",
		"ngân sách",
	]:
		assert_false(vi_rs_txt.contains(banned_r), "VI result mode must not leak '%s'" % banned_r)


func test_portrait_picker_tribulation_never_leaks_generic_human_face() -> void:
	PortraitPicker.reset()
	assert_eq(
		PortraitPicker.key_for({"tribulation": "unknown_boss_xyz"}),
		"",
		"missing tribulation boss returns empty key"
	)
	assert_eq(
		PortraitPicker.key_for({
			"tribulation": "unknown_boss_xyz",
			"sex": "m",
			"look": "prime",
			"dress": "loose",
			"tier": "low",
			"id": "p1",
		}),
		"",
		"tribulation boss never falls back to a generic human type/... face"
	)
	assert_true(PortraitPicker.tribulation_texture("") == null, "empty boss_id returns null texture")
	assert_true(PortraitPicker.tribulation_texture("unknown_boss_xyz") == null, "unknown boss_id returns null texture")

	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color("#C9A25A"))
	var fake_tex := ImageTexture.create_from_image(img)
	var img_p2 := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img_p2.fill(Color("#84191B"))
	var fake_tex_p2 := ImageTexture.create_from_image(img_p2)
	PortraitPicker._index["tribulation"] = ["tk_kim_loi_ton", "tk_kim_loi_ton__p2", "tk_thien_hoa_kiem"]
	PortraitPicker._cache["tribulation/tk_kim_loi_ton"] = fake_tex
	PortraitPicker._cache["tribulation/tk_kim_loi_ton__p2"] = fake_tex_p2
	PortraitPicker._cache["tribulation/tk_thien_hoa_kiem"] = fake_tex
	assert_eq(
		PortraitPicker.key_for({"tribulation": "tk_kim_loi_ton"}),
		"tribulation/tk_kim_loi_ton",
		"installed tribulation boss defaults to Phase 1 tribulation/<boss_id>"
	)
	assert_eq(
		PortraitPicker.key_for({"tribulation": "tk_kim_loi_ton", "phase": 1}),
		"tribulation/tk_kim_loi_ton",
		"phase 1 resolves to stormy-sky vortex tribulation/<boss_id>"
	)
	assert_eq(
		PortraitPicker.key_for({"tribulation": "tk_kim_loi_ton", "phase": 2}),
		"tribulation/tk_kim_loi_ton__p2",
		"phase 2 resolves to manifested avatar tribulation/<boss_id>__p2 when installed"
	)
	assert_eq(
		PortraitPicker.key_for({"tribulation": "tk_thien_hoa_kiem", "phase": 2}),
		"tribulation/tk_thien_hoa_kiem",
		"phase 2 gracefully falls back to base tribulation/<boss_id> when __p2 is absent"
	)
	assert_eq(
		PortraitPicker.key_for({
			"tribulation": "unknown_boss_xyz",
			"phase": 2,
			"sex": "m",
			"look": "prime",
			"dress": "loose",
			"tier": "low",
			"id": "p1",
		}),
		"",
		"phase 2 missing tribulation boss still never falls back to a generic human type/... face"
	)
	assert_eq(
		PortraitPicker.tribulation_texture("tk_kim_loi_ton", 1),
		fake_tex,
		"tribulation_texture(id, 1) returns Phase 1 stormy-sky texture"
	)
	assert_eq(
		PortraitPicker.tribulation_texture("tk_kim_loi_ton", 2),
		fake_tex_p2,
		"tribulation_texture(id, 2) returns Phase 2 manifested avatar texture"
	)
	assert_eq(
		PortraitPicker.tribulation_texture("tk_thien_hoa_kiem", 2),
		fake_tex,
		"tribulation_texture(id, 2) falls back to Phase 1 texture when __p2 is absent"
	)
	PortraitPicker.reset()


func test_tribulation_two_phase_portraits_in_tribulation_screen_and_fight_screen() -> void:
	PortraitPicker.reset()
	PortraitPicker._load_index()
	var img_p1 := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img_p1.fill(Color("#2B4C7E"))
	var tex_p1 := ImageTexture.create_from_image(img_p1)
	var img_p2 := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img_p2.fill(Color("#B83227"))
	var tex_p2 := ImageTexture.create_from_image(img_p2)
	PortraitPicker._index["tribulation"] = [
		"tk_kim_loi_ton",
		"tk_kim_loi_ton__p2",
		"tk_thien_hoa_kiem",
		"tk_thien_hoa_kiem__p2",
	]
	PortraitPicker._cache["tribulation/tk_kim_loi_ton"] = tex_p1
	PortraitPicker._cache["tribulation/tk_kim_loi_ton__p2"] = tex_p2
	PortraitPicker._cache["tribulation/tk_thien_hoa_kiem"] = tex_p1
	PortraitPicker._cache["tribulation/tk_thien_hoa_kiem__p2"] = tex_p2

	# 1. TribulationScreen Confirm mode always uses Phase 1 (stormy-sky vortex).
	var sc_cf: TribulationScreen = _screen(_sample_confirm_view(false))
	var bp1: TextureRect = _find(sc_cf, "BossPortrait_tk_kim_loi_ton") as TextureRect
	assert_true(bp1 != null and bp1.texture == tex_p1, "Confirm boss pool card uses Phase 1 vortex texture")

	# 2. TribulationScreen Wave Result (survived / boss defeated) uses Phase 2 (manifested avatar).
	var sc_surv: TribulationScreen = _screen(_sample_result(true, false))
	var wp1: TextureRect = _find(sc_surv, "WaveBossPortrait_1") as TextureRect
	var wp2: TextureRect = _find(sc_surv, "WaveBossPortrait_2") as TextureRect
	assert_true(wp1 != null and wp1.texture == tex_p2, "Defeated Wave 1 boss card uses Phase 2 avatar texture")
	assert_true(wp2 != null and wp2.texture == tex_p2, "Defeated Wave 2 boss card uses Phase 2 avatar texture")

	# 3. TribulationScreen Failure result respects boss manifestation threshold (<= 50% HP) & fallback.
	var fail_unmanifested: Dictionary = _sample_result(false, false)
	((fail_unmanifested["waves"] as Array)[1] as Dictionary)["b_end_h"] = 0.72
	var sc_fail_p1: TribulationScreen = _screen(fail_unmanifested)
	var wp2_p1: TextureRect = _find(sc_fail_p1, "WaveBossPortrait_2") as TextureRect
	var fp_p1: TextureRect = _find(sc_fail_p1, "FatalBossPortrait") as TextureRect
	assert_true(wp2_p1 != null and wp2_p1.texture == tex_p1, "Lost wave with boss > 50% HP keeps Phase 1 vortex")
	assert_true(fp_p1 != null and fp_p1.texture == tex_p1, "Fatal banner uses Phase 1 when boss stayed > 50% HP")

	var fail_manifested: Dictionary = _sample_result(false, false)
	((fail_manifested["waves"] as Array)[1] as Dictionary)["b_end_h"] = 0.35
	var sc_fail_p2: TribulationScreen = _screen(fail_manifested)
	var wp2_p2: TextureRect = _find(sc_fail_p2, "WaveBossPortrait_2") as TextureRect
	var fp_p2: TextureRect = _find(sc_fail_p2, "FatalBossPortrait") as TextureRect
	assert_true(wp2_p2 != null and wp2_p2.texture == tex_p2, "Lost wave with boss <= 50% HP shows Phase 2 avatar")
	assert_true(fp_p2 != null and fp_p2.texture == tex_p2, "Fatal banner shows Phase 2 when boss manifested <= 50% HP")

	var fail_no_hp: Dictionary = _sample_result(false, false)
	var sc_fail_fb: TribulationScreen = _screen(fail_no_hp)
	var wp2_fb: TextureRect = _find(sc_fail_fb, "WaveBossPortrait_2") as TextureRect
	var fp_fb: TextureRect = _find(sc_fail_fb, "FatalBossPortrait") as TextureRect
	assert_true(wp2_fb != null and wp2_fb.texture == tex_p1, "Lost wave without boss HP data defaults to Phase 1")
	assert_true(fp_fb != null and fp_fb.texture == tex_p2, "Fatal banner falls back to Phase 2 when boss HP unavailable")

	# 4. FightScreen transitions Side B Phase 1 (100% HP) -> Phase 2 (<= 50% HP) and reverts cleanly on scrub back.
	var fs: FightScreen = auto_free(FightScreen.new())
	add_child(fs)
	var replay := {
		"ok": true,
		"winner": "A",
		"ending": "knockout",
		"seconds": 3.0,
		"a": {"name": "Hàn Lập", "realm": "Nguyên Anh", "arts": [], "sheet": {}},
		"b": {
			"name": "Kim Lôi Tôn",
			"realm": "Heavenly Tribulation",
			"portrait": {"tribulation": "tk_kim_loi_ton", "phase": 1},
			"arts": [],
			"sheet": {},
		},
		"rows": [
			{"kind": "pulse", "t_ms": 0, "side": "A", "other": "", "art": "", "hit_kind": "", "values": [1000.0, 500.0]},
			{"kind": "pulse", "t_ms": 0, "side": "B", "other": "", "art": "", "hit_kind": "", "values": [1000.0, 500.0]},
			{"kind": "hit", "t_ms": 1000, "side": "A", "other": "B", "art": "", "hit_kind": "basic", "values": [400.0, 400.0, 600.0, 500.0, 1000.0, 500.0]},
			{"kind": "hit", "t_ms": 2000, "side": "A", "other": "B", "art": "", "hit_kind": "basic", "values": [150.0, 150.0, 450.0, 500.0, 1000.0, 500.0]},
			{"kind": "hit", "t_ms": 3000, "side": "A", "other": "B", "art": "", "hit_kind": "basic", "values": [450.0, 450.0, 0.0, 500.0, 1000.0, 500.0]},
		],
	}
	fs.open_fight(replay, "Heavenly Tribulation")
	assert_eq(fs.side_portrait_phase("B"), 1, "FightScreen starts Side B in Phase 1 at 100% HP")
	assert_eq(fs.side_portrait_texture("B"), tex_p1, "FightScreen renders Phase 1 vortex at 100% HP")

	fs._seek(1000.0)
	assert_eq(fs.side_portrait_phase("B"), 1, "Side B stays Phase 1 at 60% HP")
	assert_eq(fs.side_portrait_texture("B"), tex_p1, "Side B keeps Phase 1 texture at 60% HP")

	fs._seek(2000.0)
	assert_eq(fs.side_portrait_phase("B"), 2, "Side B manifests Phase 2 at 45% HP (<= 50%)")
	assert_eq(fs.side_portrait_texture("B"), tex_p2, "Side B swaps to Phase 2 avatar texture at 45% HP")
	var tip_p2: Dictionary = fs._sheet_tip("B", replay.b)
	assert_eq(int(Dictionary(Dictionary(tip_p2.get("fighter_card", {})).get("portrait", {})).get("phase", 0)), 2, "Hover dossier reflects Phase 2")
	var wrap_b: Control = (fs._cols["B"] as Dictionary).portrait_wrap as Control
	assert_eq(wrap_b.get_child(0), (fs._cols["B"] as Dictionary).portrait, "Manifested medallion stays at z-index 0 behind overlays")

	fs._seek(1000.0)
	assert_eq(fs.side_portrait_phase("B"), 1, "Scrubbing back above 50% HP cleanly restores Phase 1")
	assert_eq(fs.side_portrait_texture("B"), tex_p1, "Scrubbing back restores Phase 1 vortex texture")
	var tip_p1: Dictionary = fs._sheet_tip("B", replay.b)
	assert_eq(int(Dictionary(Dictionary(tip_p1.get("fighter_card", {})).get("portrait", {})).get("phase", 0)), 1, "Hover dossier reverts to Phase 1")

	# Live playback crossing <= 50% HP triggers manifestation cleanly inside scene tree.
	fs._playing = true
	fs._process(1.0)
	assert_eq(fs.side_portrait_phase("B"), 2, "Live playback crossing <= 50% HP manifests Phase 2")
	assert_eq(fs.side_portrait_texture("B"), tex_p2, "Live playback swaps to Phase 2 avatar texture")
	PortraitPicker.reset()


func test_tribulation_screen_boss_portraits_render_cleanly_with_and_without_textures() -> void:
	# 1. Without installed tribulation textures: medallions are cleanly omitted (no placeholder stripes).
	PortraitPicker.reset()
	PortraitPicker._load_index()
	PortraitPicker._index["tribulation"] = []
	for is_compact in [false, true]:
		for v in [_sample_confirm_view(false), _sample_result(true, false), _sample_result(false, false)]:
			var sc: TribulationScreen = auto_free(TribulationScreen.new())
			sc.compact = is_compact
			add_child(sc)
			sc.show_view(v, "", false)
			assert_true(_find(sc, "BossPortrait_tk_kim_loi_ton") == null, "omits pool portrait when texture is null")
			assert_true(_find(sc, "WaveBossPortrait_1") == null, "omits wave portrait when texture is null")
			assert_true(_find(sc, "FatalBossPortrait") == null, "omits fatal portrait when texture is null")
			for ctrl in sc.find_children("*", "Control", true, false):
				assert_eq((ctrl as Control).tooltip_text, "", "zero built-in tooltip_text on %s" % ctrl.name)
			sc.queue_free()

	# 2. With installed tribulation textures for 2 of 3 bosses: medallions render at expected sizes and omit missing ones.
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color("#84191B"))
	var fake_tex := ImageTexture.create_from_image(img)
	PortraitPicker._index["tribulation"] = ["tk_kim_loi_ton", "tk_thien_hoa_kiem"]
	PortraitPicker._cache["tribulation/tk_kim_loi_ton"] = fake_tex
	PortraitPicker._cache["tribulation/tk_thien_hoa_kiem"] = fake_tex

	for is_compact in [false, true]:
		var sc_cf: TribulationScreen = auto_free(TribulationScreen.new())
		sc_cf.compact = is_compact
		add_child(sc_cf)
		sc_cf.show_view(_sample_confirm_view(false), "", false)
		var bp1: Control = _find(sc_cf, "BossPortrait_tk_kim_loi_ton") as Control
		var bp2: Control = _find(sc_cf, "BossPortrait_tk_thien_hoa_kiem") as Control
		assert_true(bp1 is TextureRect and bp2 is TextureRect, "confirm pool boss portraits rendered when textures exist")
		var exp_pool_sz: float = 50.0 if is_compact else 56.0
		assert_eq(bp1.custom_minimum_size, Vector2(exp_pool_sz, exp_pool_sz))
		assert_true(_find(sc_cf, "BossPortrait_tk_tam_ma_loi_anh") == null, "boss without texture cleanly omits medallion")
		for ctrl in sc_cf.find_children("*", "Control", true, false):
			assert_eq((ctrl as Control).tooltip_text, "", "zero built-in tooltip_text in confirm mode")
		sc_cf.queue_free()

		var sc_surv: TribulationScreen = auto_free(TribulationScreen.new())
		sc_surv.compact = is_compact
		add_child(sc_surv)
		sc_surv.show_view(_sample_result(true, false), "", false)
		var wp1: Control = _find(sc_surv, "WaveBossPortrait_1") as Control
		var wp2: Control = _find(sc_surv, "WaveBossPortrait_2") as Control
		assert_true(wp1 is TextureRect and wp2 is TextureRect, "wave boss portraits rendered when textures exist")
		var exp_wave_sz: float = 56.0 if is_compact else 64.0
		assert_eq(wp1.custom_minimum_size, Vector2(exp_wave_sz, exp_wave_sz))
		assert_true(_find(sc_surv, "WaveBossPortrait_3") == null, "wave 3 boss without texture cleanly omits medallion")
		for ctrl in sc_surv.find_children("*", "Control", true, false):
			assert_eq((ctrl as Control).tooltip_text, "", "zero built-in tooltip_text in survived result mode")
		sc_surv.queue_free()

		var sc_fail: TribulationScreen = auto_free(TribulationScreen.new())
		sc_fail.compact = is_compact
		add_child(sc_fail)
		sc_fail.show_view(_sample_result(false, false), "", false)
		var fp: Control = _find(sc_fail, "FatalBossPortrait") as Control
		assert_true(fp is TextureRect, "fatal boss portrait rendered in failure summary when texture exists")
		assert_eq(fp.custom_minimum_size, Vector2(exp_wave_sz, exp_wave_sz))
		for ctrl in sc_fail.find_children("*", "Control", true, false):
			assert_eq((ctrl as Control).tooltip_text, "", "zero built-in tooltip_text in failure result mode")
		sc_fail.queue_free()

	PortraitPicker.reset()
