extends DaoTestSuite
## Wave 1 Lane W1-B (Gameplay & Game Feel Polish R2) regression suite:
##   1. T1-02a: Shield Ward qi_base scaling, tal_ward until_w expiry & C++ ward_raise recast
##   2. T1-02b: Death Refusal ("refused"), Last-Act ("window") & Failed Escape ("failed") truth
##   3. T1-02c: Crit VFX/hit-stop propagation, Evade VFX/SFX, Fatigue floats, Live Talisman counters & recurring LK_MISS
##   4. T1-02d: Autopsy Side-B fatigue fix, mixed hold reasons, loadout_edit_requested signal, scrub markers & Sustain/Mitigation bars
##   5. T1-02e: Auto-Pace defaults/persistence, KEY_A hotkey, max(quiet,_speed), hit-stop effective_speed gate & T3/4 filtering
##   6. T2-02:  War Room 2-col scroll-preserving layout + FormationBoard "Automatic" policy, guard layers & expanded presets
##   7. T1-03:  All 8 Lv 110 tk_asc_* Ascension Boss Celestial/Void-Gold VFX + SFX fallbacks


static func _row(
	kind: String,
	t_ms: int,
	side: String,
	art: String = "",
	values: Array = [],
	other: String = "",
	hit_kind: String = "",
	extra: Dictionary = {}
) -> Dictionary:
	var d := {
		"kind": kind,
		"t_ms": t_ms,
		"side": side,
		"other": other,
		"art": art,
		"hit_kind": hit_kind,
		"values": values,
	}
	for k in extra:
		d[k] = extra[k]
	return d


func _make_screen(vp: Vector2 = Vector2(1920, 1080)) -> FightScreen:
	var gd: GameData = game_data()
	var hud: Dictionary = gd.file("ui_hud")
	var built: Dictionary = RosewoodTheme.build(hud.get("theme", {}))
	var fs: FightScreen = auto_free(FightScreen.new())
	fs.set_anchors_preset(Control.PRESET_TOP_LEFT)
	fs.apply_theme(built.theme, "", "")
	fs.configure(hud.get("fight_screen", {}), gd)
	fs.loc = TestFixtures.test_loc("en")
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


# ==============================================================================
# 1. T1-02a: Shield Ward qi_base scaling, tal_ward expiry & C++ ward_raise recast
# ==============================================================================


func test_1_shield_ward_qi_base_scaling_tal_ward_expiry_and_cpp_ward_raise() -> void:
	var fs: FightScreen = _make_screen()
	var f := {
		"winner": "A",
		"ending": "knockout",
		"seconds": 10.0,
		"a": {
			"name": "A",
			"realm": "Kết Đan",
			"roots": "Kim",
			"arts": [],
			"wards": [{"id": "iron-shell", "model": "shield", "shield": 0.25}],
			"shields": [{"size": 0.25, "body": false}],
			"companions": [],
			"effect_info": {},
		},
		"b": {
			"name": "B",
			"realm": "Kết Đan",
			"roots": "Hỏa",
			"arts": [],
			"wards": [],
			"shields": [],
			"companions": [],
			"effect_info": {},
		},
		"a_end": {"linh_luc_base": 400.0},
		"rows": [
			_row("pulse", 0, "A", "", [500.0, 400.0]),
			_row("pulse", 0, "B", "", [500.0, 400.0]),
			# Hit #1 soaks 30 out of 0.25 * 400 = 100 ward shield (MUST NOT shatter on Hit #1!)
			_row("hit", 1000, "B", "strike", [60.0, 30.0, 470.0, 400.0, 500.0, 400.0], "A", "art", {"ward_sh": 30.0}),
			# Hit #2 depletes remaining 70 -> ward shatters
			_row("hit", 2000, "B", "strike", [80.0, 10.0, 460.0, 400.0, 500.0, 400.0], "A", "art", {"ward_sh": 70.0}),
			# tal_ward raised at 3000 with 80 shield expiring at until_w = 5000
			_row("tal_ward", 3000, "A", "tal:kim_cuong:t1", [80.0, 5000.0]),
			# Cast ward recast at 6500 (C++ LK_EFFECT "ward_raise")
			_row("effect", 6500, "A", "ward_raise", [100.0, 9500.0]),
			_row("down", 10000, "B", "down", []),
		],
	}
	fs.open_fight(f, "Spar")
	await get_tree().process_frame

	# After Hit #1 at 1200ms: 100 - 30 = 70 remaining, active == true!
	fs.seek_to_ms(1200.0)
	var ws_1200: Dictionary = fs._compute_ward_state("A")
	assert_true(bool(ws_1200.get("active", false)), "Shield ward scaled by qi_base stays active after Hit #1")
	assert_float(float(ws_1200.get("ward_max", 0.0))).is_equal_approx(100.0, 0.5)
	assert_float(float(ws_1200.get("ward_cur", 0.0))).is_equal_approx(70.0, 0.5)

	# After Hit #2 at 2200ms: depleted
	fs.seek_to_ms(2200.0)
	var ws_2200: Dictionary = fs._compute_ward_state("A")
	assert_false(bool(ws_2200.get("active", true)), "Shield ward breaks once full 100 HP is soaked")

	# At 4000ms: tal_ward active (until_w = 5000)
	fs.seek_to_ms(4000.0)
	var ws_4000: Dictionary = fs._compute_ward_state("A")
	assert_true(bool(ws_4000.get("active", false)), "tal_ward is active before until_w")
	assert_float(float(ws_4000.get("ward_cur", 0.0))).is_equal_approx(80.0, 0.5)

	# At 5500ms: tal_ward expired at until_w = 5000!
	fs.seek_to_ms(5500.0)
	var ws_5500: Dictionary = fs._compute_ward_state("A")
	assert_false(bool(ws_5500.get("active", true)), "tal_ward expires cleanly after until_w")

	# At 7000ms: cast ward_raise recast restores ward visually!
	fs.seek_to_ms(7000.0)
	var ws_7000: Dictionary = fs._compute_ward_state("A")
	assert_true(bool(ws_7000.get("active", false)), "ward_raise recast restores HUD ward visually")
	assert_float(float(ws_7000.get("ward_cur", 0.0))).is_equal_approx(100.0, 0.5)

	# Real C++ FightCore cast ward emits ward_raise row when log_enabled == true
	var k := CombatConstants.from_game_data(game_data())
	var pa := FighterProfile.new()
	pa.realm = 1
	pa.m = 2.0
	pa.n_body = 3.0
	pa.n_qi = 2.0
	pa.ward_pts = 200.0
	pa.drain = 1.0
	var cw := ExtraWardDef.new()
	cw.id = "test-cast-shell"
	cw.model = ExtraWardDef.Model.CAST
	cw.shield = 0.25
	cw.cost = 0.05
	cw.cooldown = 4.0
	cw.up = 2.0
	pa.wards = [cw]
	var pb := FighterProfile.new()
	pb.realm = 1
	pb.m = 2.0
	pb.n_body = 3.0
	pb.n_qi = 2.0
	pb.ward_pts = 200.0
	pb.drain = 1.0
	var r_on: FightResult = FightBackend.run(pa, pb, k, 77, Fight.Order.FIXED, {}, true)
	var r_off: FightResult = FightBackend.run(pa, pb, k, 77, Fight.Order.FIXED, {}, false)
	assert_eq(r_on.winner, r_off.winner, "ward_raise logging causes zero winner drift")
	assert_eq(r_on.t_ms, r_off.t_ms, "ward_raise logging causes zero t_ms drift")
	assert_eq(r_on.a_end.health, r_off.a_end.health, "ward_raise logging causes zero HP drift")
	var ward_raise_rows: Array = r_on.log_rows.filter(
		func(rw: FightLogRow) -> bool:
			var aid_r: String = str(rw.art_id)
			return rw.kind == FightLogRow.Kind.EFFECT and (aid_r == "ward_raise" or aid_r.begins_with("ward_raise:")) and rw.side == "A"
	)
	assert_true(ward_raise_rows.size() >= 2, "C++ cast shield ward emits ward_raise on initial cast and recast (got %d)" % ward_raise_rows.size())
	var wr0: FightLogRow = ward_raise_rows[0] as FightLogRow
	var wr1: FightLogRow = ward_raise_rows[1] as FightLogRow
	assert_true(str(wr0.art_id).begins_with("ward_raise:sh:"), "C++ cast ward_raise includes stable bar ID tag: %s" % str(wr0.art_id))
	assert_true(str(wr0.art_id) != str(wr1.art_id), "Recast cast ward emits distinct shield bar IDs (%s vs %s)" % [str(wr0.art_id), str(wr1.art_id)])
	assert_true(wr0.values.size() >= 4 and float(wr0.values[0]) > 0.0 and float(wr0.values[1]) > float(wr0.t_ms), "C++ cast ward_raise carries shield amount + expiry + bar_id + cap")

	# Codex NEW-P2-01: Stacked standing shield + cast ward + standing recharge stay layer-isolated
	# and drain in FIFO forward insertion order (standing shield at index 0 drains BEFORE cast ward at index 1,
	# matching C++ defence_path.hpp:347-388).
	var f_stack := {
		"winner": "A",
		"ending": "knockout",
		"seconds": 10.0,
		"a": {
			"name": "A",
			"realm": "Kết Đan",
			"roots": "Kim",
			"arts": [],
			"wards": [{"id": "iron-shell", "model": "shield", "shield": 100.0}],
			"shields": [{"size": 100.0, "body": false, "standing": true}],
			"companions": [],
			"effect_info": {},
		},
		"b": {
			"name": "B",
			"realm": "Kết Đan",
			"roots": "Hỏa",
			"arts": [],
			"wards": [],
			"shields": [],
			"companions": [],
			"effect_info": {},
		},
		"a_end": {"linh_luc_base": 400.0},
		"rows": [
			_row("pulse", 0, "A", "", [500.0, 400.0]),
			_row("pulse", 0, "B", "", [500.0, 400.0]),
			# Standing shield takes 60 (100 -> 40)
			_row("hit", 1000, "B", "strike", [60.0, 0.0, 500.0, 400.0, 500.0, 400.0], "A", "art", {"ward_sh": 60.0}),
			# Cast ward sh:2 raised with 80 shield expiring at 4000ms -> total = 40 + 80 = 120
			_row("effect", 2000, "A", "ward_raise:sh:2", [80.0, 4000.0, 2.0, 80.0, 1.0]),
			# Standing shield standing:1 recharges to 70 -> MUST NOT overwrite sh:2! Total = 70 + 80 = 150
			_row("effect", 2500, "A", "ward_raise:standing:1", [70.0, -1.0, 1.0, 100.0, 0.0]),
			# FIFO hit soaks 50 from standing:1 FIRST (70 -> 20), leaving sh:2 untouched at 80! Total = 100 (NO ward_broken!)
			_row("hit", 3000, "B", "strike", [50.0, 0.0, 500.0, 400.0, 500.0, 400.0], "A", "art", {"ward_sh": 50.0}),
			# After 4000ms sh:2 expires, standing:1 retains exact FIFO remainder = 20!
			# Hit at 5000ms soaks remaining 20 -> ward_broken fires at 5000ms!
			_row("hit", 5000, "B", "strike", [40.0, 20.0, 480.0, 400.0, 500.0, 400.0], "A", "art", {"ward_sh": 20.0}),
			_row("down", 10000, "B", "down", []),
		],
	}
	var fs_stack: FightScreen = _make_screen()
	fs_stack.open_fight(f_stack, "Spar")
	await get_tree().process_frame
	fs_stack.seek_to_ms(2600.0)
	var ws_2600: Dictionary = fs_stack._compute_ward_state("A")
	assert_float(float(ws_2600.get("ward_cur", 0.0))).is_equal_approx(150.0, 0.5)
	assert_eq(Array(ws_2600.get("wards", [])).size(), 2, "Standing shield and cast ward coexist as 2 distinct active layers")
	fs_stack.seek_to_ms(4200.0)
	var ws_4200: Dictionary = fs_stack._compute_ward_state("A")
	assert_true(bool(ws_4200.get("active", false)), "Standing shield stays active with FIFO remainder after cast ward sh:2 expires at 4000ms")
	assert_float(float(ws_4200.get("ward_cur", 0.0))).is_equal_approx(20.0, 0.5)
	var stack_trs: Array[Dictionary] = FightHudTelegraphs.derive_act_transitions(f_stack, f_stack.rows)
	var stack_wb: Array = stack_trs.filter(func(e): return str(e.get("kind", "")) == "ward_broken" and str(e.get("side", "")) == "A")
	assert_eq(stack_wb.size(), 1, "Shared layer tracker emits exactly 1 ward_broken transition when final layer breaks")
	assert_float(float((stack_wb[0] as Dictionary).get("t_ms", 0.0))).is_equal_approx(5000.0, 1.0)

	# Real native-produced overlapping-shield fight fixture (standing WardShieldDef + cast ExtraWardDef):
	# verifies FIFO remaining shield & break timing parity directly on C++ FightBackend output.
	var pa_ov := FighterProfile.new()
	pa_ov.realm = 1
	pa_ov.m = 2.0
	pa_ov.n_body = 3.0
	pa_ov.n_qi = 2.5
	pa_ov.ward_pts = 180.0
	pa_ov.drain = 1.0
	var sw_ov := WardShieldDef.new()
	sw_ov.size = 0.45
	sw_ov.standing = true
	pa_ov.shields = [sw_ov]
	var cw_ov := ExtraWardDef.new()
	cw_ov.id = "native-cast-shell"
	cw_ov.model = ExtraWardDef.Model.CAST
	cw_ov.shield = 0.25
	cw_ov.cost = 0.05
	cw_ov.cooldown = 4.0
	cw_ov.up = 8.0
	pa_ov.wards = [cw_ov]
	var pb_ov := FighterProfile.new()
	pb_ov.realm = 1
	pb_ov.m = 2.4
	pb_ov.n_body = 3.0
	pb_ov.n_qi = 2.5
	pb_ov.ward_pts = 160.0
	pb_ov.drain = 1.0
	var fast_atk := ArtDef.new()
	fast_atk.id = &"fast-slash"
	fast_atk.c = 0.35
	fast_atk.cost = 0.05
	fast_atk.cd = 0.8
	fast_atk.dtype = &"phys"
	pb_ov.arts = [fast_atk]
	var r_ov: FightResult = FightBackend.run(pa_ov, pb_ov, k, 91, Fight.Order.FIXED, {}, true)
	var native_rows: Array = []
	for rw_n: FightLogRow in r_ov.log_rows:
		var vals_n: Array = Array(rw_n.values)
		var rd_n := {
			"kind": FightLogRow.Kind.keys()[rw_n.kind].to_lower(),
			"t_ms": rw_n.t_ms,
			"side": rw_n.side,
			"other": rw_n.other,
			"art": str(rw_n.art_id),
			"hit_kind": str(rw_n.hit_kind),
			"values": vals_n,
		}
		if rw_n.kind == FightLogRow.Kind.HIT:
			rd_n["ward_sh"] = rw_n.ward_sh if not is_zero_approx(rw_n.ward_sh) else (float(vals_n[7]) if vals_n.size() > 7 else 0.0)
			rd_n["body_sh"] = rw_n.body_sh if not is_zero_approx(rw_n.body_sh) else (float(vals_n[8]) if vals_n.size() > 8 else 0.0)
			rd_n["ward_drain"] = rw_n.ward_drain if not is_zero_approx(rw_n.ward_drain) else (float(vals_n[9]) if vals_n.size() > 9 else 0.0)
		native_rows.append(rd_n)
	var native_f := {
		"winner": r_ov.winner,
		"ending": "knockout",
		"seconds": float(r_ov.t_ms) / 1000.0,
		"a": {
			"name": "A",
			"realm": "Kết Đan",
			"roots": "Kim",
			"arts": [],
			"wards": [{"id": cw_ov.id, "model": "cast", "shield": cw_ov.shield}],
			"shields": [{"size": sw_ov.size, "body": false, "standing": true}],
			"companions": [],
			"effect_info": {},
		},
		"b": {"name": "B", "realm": "Kết Đan", "roots": "Hỏa", "arts": [], "wards": [], "shields": [], "companions": [], "effect_info": {}},
		"a_end": {"linh_luc_base": float(r_ov.a_end.linh_luc_base)},
		"rows": native_rows,
	}
	var native_tracker: Dictionary = FightHudTelegraphs.new_ward_layer_tracker(
		native_f.a as Dictionary, float(r_ov.a_end.linh_luc_base)
	)
	var saw_overlap_fifo: bool = false
	var saw_hit_while_overlapping: bool = false
	for nr_v in native_rows:
		var nr: Dictionary = nr_v as Dictionary
		var active_before: Array = (native_tracker.get("stack", []) as Array).filter(func(l): return bool((l as Dictionary).get("active", false)))
		var standing_before: float = float((active_before[0] as Dictionary).get("cur", 0.0)) if active_before.size() >= 2 else -1.0
		var cast_before: float = float((active_before[1] as Dictionary).get("cur", 0.0)) if active_before.size() >= 2 else -1.0
		if active_before.size() >= 2:
			saw_overlap_fifo = true
		FightHudTelegraphs.ward_tracker_apply_row(native_tracker, nr, "A")
		var other_n: String = str(nr.get("other", "")).to_upper()
		var side_n: String = str(nr.get("side", "")).to_upper()
		var tgt_n: String = other_n if other_n in ["A", "B"] else ("B" if side_n == "A" else "A")
		if active_before.size() >= 2 and str(nr.get("kind", "")) == "hit" and tgt_n == "A" and float(nr.get("ward_sh", 0.0)) > 0.0:
			saw_hit_while_overlapping = true
			var standing_after: float = float((active_before[0] as Dictionary).get("cur", 0.0))
			var cast_after: float = float((active_before[1] as Dictionary).get("cur", 0.0))
			var soak_n: float = float(nr.get("ward_sh", 0.0))
			assert_true(standing_after < standing_before, "Native overlapping-shield hit drains standing layer first (FIFO)")
			if soak_n <= standing_before + 0.001:
				assert_float(cast_after).is_equal_approx(cast_before, 0.05)
	assert_true(saw_overlap_fifo, "Real native FightBackend produced overlapping standing + cast shield layers")
	assert_true(saw_hit_while_overlapping, "Real native FightBackend recorded shield-soaking hit during overlap")


# ==============================================================================
# 2. T1-02b: Death Refusal ("refused"), Last-Act ("window") & Failed Escape ("failed")
# ==============================================================================


func test_2_death_refusal_last_act_window_and_escape_failed_truth() -> void:
	var fs: FightScreen = _make_screen()
	var f := {
		"winner": "B",
		"ending": "knockout",
		"seconds": 8.0,
		"a": {"name": "Hero", "realm": "Kết Đan", "roots": "Mộc", "arts": [], "wards": [], "shields": [], "companions": [], "effect_info": {}},
		"b": {"name": "Rival", "realm": "Kết Đan", "roots": "Kim", "arts": [], "wards": [], "shields": [], "companions": [], "effect_info": {}},
		"rows": [
			_row("pulse", 0, "A", "", [400.0, 200.0]),
			_row("pulse", 0, "B", "", [400.0, 200.0]),
			# Failed escape at 1500ms
			_row("escape", 1500, "A", "failed", []),
			# Lethal hit drops A to 0 HP at 3000ms, immediately followed by LK_DOWN "refused"
			_row("hit", 3000, "B", "strike", [450.0, 400.0, 0.0, 200.0, 400.0, 200.0]),
			_row("down", 3000, "A", "refused", []),
			# Second lethal drop enters Last Stand window at 5000ms
			_row("hit", 5000, "B", "strike", [50.0, 50.0, 0.0, 180.0, 400.0, 180.0]),
			_row("down", 5000, "A", "window", []),
			# Genuine defeat at 7000ms
			_row("down", 7000, "A", "down", []),
		],
	}
	fs.open_fight(f, "Spar")
	await get_tree().process_frame

	# Failed escape callout & log line (must NOT say ESCAPED)
	fs.seek_to_ms(1400.0)
	fs._t = 1600.0
	fs._render()
	fs._dispatch_forward_vfx_sfx(1400.0, 1600.0)
	var esc_fail_callouts: Array = fs._state_callouts.filter(func(c): return str(c.get("label", "")).to_upper().contains("BLOCKED"))
	assert_true(esc_fail_callouts.size() >= 1, "Failed escape emits contrasting ESCAPE BLOCKED callout")
	var fail_log_line: String = fs._line(_row("escape", 1500, "A", "failed", []))
	assert_true(fail_log_line.contains("fails to escape"), "Failed escape log line distinguishes failure: %s" % fail_log_line)

	# Death refusal at 3200ms: MUST NOT mark fighter dead!
	fs.seek_to_ms(2900.0)
	fs._t = 3200.0
	fs._render()
	fs._dispatch_forward_vfx_sfx(2900.0, 3200.0)
	var st_3200: Dictionary = fs._state.sides["A"]
	assert_false(bool(st_3200.get("down", true)), "LK_DOWN 'refused' NEVER sets down=true")
	assert_true(bool(st_3200.get("refuse_down_spent", false)), "LK_DOWN 'refused' marks refuse_down_spent")
	assert_true(float(st_3200.get("hp", 0.0)) >= 1.0, "LK_DOWN 'refused' restores non-zero HP")
	assert_false(fs._is_side_defeated("A", st_3200), "Fighter is NOT defeated after Death Refusal")
	var ref_callouts: Array = fs._state_callouts.filter(func(c): return str(c.get("label", "")).to_upper().contains("REFUSED"))
	assert_true(ref_callouts.size() >= 1, "Death refusal emits DEATH REFUSED callout")
	assert_true(fs._line_bbcode(_row("down", 3000, "A", "refused", [])).contains("refuses defeat"), "Death refusal log line says refuses defeat")

	# Last-Act window at 5200ms: distinct LAST STAND state, NOT defeated!
	fs.seek_to_ms(5200.0)
	var st_5200: Dictionary = fs._state.sides["A"]
	assert_false(bool(st_5200.get("down", true)), "LK_DOWN 'window' keeps down=false")
	assert_true(bool(st_5200.get("last_act_window", false)), "LK_DOWN 'window' activates last_act_window")
	assert_false(fs._is_side_defeated("A", st_5200), "Fighter is NOT defeated while Last Stand window is active")
	assert_true(str((fs._cols["A"].down as Label).text).to_upper().contains("LAST STAND"), "HUD displays LAST STAND label during window")

	# Genuine defeat at 7200ms
	fs.seek_to_ms(7200.0)
	var st_7200: Dictionary = fs._state.sides["A"]
	assert_true(bool(st_7200.get("down", false)), "LK_DOWN 'down' marks genuine defeat")
	assert_true(fs._is_side_defeated("A", st_7200), "_is_side_defeated returns true on genuine 'down'")


# ==============================================================================
# 3. T1-02c: Crit VFX/Hit-Stop, Evade VFX/SFX, Fatigue Floats, Talismans & Recurring LK_MISS
# ==============================================================================


func test_3_crit_vfx_evade_fatigue_floats_talisman_counters_and_recurring_miss() -> void:
	var fs: FightScreen = _make_screen()
	fs.set_auto_pace(false, false)
	fs.set_speed(1.0, false)
	var f := {
		"winner": "A",
		"ending": "knockout",
		"seconds": 10.0,
		"a": {
			"name": "A",
			"realm": "Kết Đan",
			"roots": "Hỏa",
			"arts": [
				{"id": "flame-slash", "name": "Flame Slash", "cd": 2.0, "cost": 15.0, "pool": "qi", "element": "fire", "dtype": "fire"},
			],
			"slotted_combat": [
				{"template": "hoa_cau_phu", "id": "hoa_cau_phu", "name": "Fireball Talisman", "remaining": 3, "qty": 3},
				{"template": "kim_cuong", "id": "kim_cuong", "name": "Vajra Talisman", "remaining": 2, "qty": 2},
			],
			"wards": [],
			"shields": [],
			"companions": [],
			"effect_info": {},
		},
		"b": {
			"name": "B",
			"realm": "Kết Đan",
			"roots": "Thổ",
			"arts": [],
			"wards": [],
			"shields": [],
			"companions": [],
			"effect_info": {},
		},
		"rows": [
			_row("pulse", 0, "A", "", [500.0, 200.0]),
			_row("pulse", 0, "B", "", [500.0, 200.0]),
			# Crit art cast at 1000ms
			_row("art", 1000, "A", "flame-slash", [15.0, 500.0, 185.0]),
			_row("hit", 1000, "A", "flame-slash", [140.0, 120.0, 380.0, 200.0, 500.0, 185.0], "B", "art", {"is_crit": true}),
			# Evade & Decoy rows
			_row("evade", 2000, "B", "flame-slash", [], "", "evade"),
			_row("evade", 2500, "A", "basic", [], "", "decoy"),
			# Real talisman casts (art "tal:<tmpl>:t1" + paired tal_ward + art at same instant -> must count once!)
			_row("art", 3000, "A", "tal:hoa_cau_phu:t1", [0.0, 500.0, 185.0]),
			_row("tal_ward", 3500, "A", "tal:kim_cuong:t1", [80.0, 9500.0]),
			_row("art", 3500, "A", "tal:kim_cuong:t1", [0.0, 500.0, 185.0]),
			# Basic attack crit at 4000ms
			_row("hit", 4000, "A", "", [50.0, 50.0, 330.0, 200.0, 500.0, 185.0], "B", "basic", {"is_crit": true}),
			# Fatigue tick on Side A at 6000ms and Side B at 6000ms
			_row("fatigue", 6000, "A", "", [42.0, 458.0, 42.0]),
			_row("fatigue", 6000, "B", "", [38.0, 292.0, 38.0]),
			_row("down", 10000, "B", "down", []),
		],
	}
	fs.open_fight(f, "Spar")
	await get_tree().process_frame

	# 1. Crit art hit-stop fires on impact arrival and float carries "!"
	fs.seek_to_ms(900.0)
	fs._t = 1100.0
	fs._render()
	fs._dispatch_forward_vfx_sfx(900.0, 1100.0)
	assert_true(fs._vfx_layer._pending_impacts.size() >= 1, "Art crit queues impact-synced VFX payload")
	var art_imp_delay: float = float((fs._vfx_layer._pending_impacts[-1] as Dictionary).get("delay_sec", 0.0))
	fs._vfx_layer.step_visuals(art_imp_delay + 0.005)
	assert_true(fs._vfx_layer.current_hit_stop_remaining() > 0.0, "Art crit propagates is_crit and triggers FightVfxLayer hit-stop")
	var crit_floats: Array[Dictionary] = fs.compute_float_numbers().filter(func(x): return bool(x.get("is_crit", false)))
	assert_true(crit_floats.size() >= 1, "Crit hit emits crit floating number")
	assert_true(str(crit_floats[0].get("text", "")).ends_with("!"), "Crit floating number carries colourblind-safe '!' marker")

	# 2. Evade & Decoy dispatch distinct callouts
	fs.seek_to_ms(1900.0)
	fs._t = 2600.0
	fs._render()
	fs._dispatch_forward_vfx_sfx(1900.0, 2600.0)
	var ev_labels: Array = fs._state_callouts.map(func(c): return str(c.get("label", "")))
	assert_true(ev_labels.has("EVADE"), "Rolled evade dispatches EVADE callout: %s" % str(ev_labels))
	assert_true(ev_labels.has("DECOY"), "Decoy evade dispatches DECOY callout: %s" % str(ev_labels))

	# 3. Live talisman counters decrement for real "tal:..." rows & never double-count paired tal_ward+art
	fs.seek_to_ms(3600.0)
	var tslots: Dictionary = Dictionary(fs._cols["A"].get("talisman_slots", {}))
	assert_eq((tslots["hoa_cau_phu"] as FightSlot).corner_numeral, "×2", "hoa_cau_phu decrements 3 -> 2 on kind=='art' tal:hoa_cau_phu:t1")
	assert_eq((tslots["kim_cuong"] as FightSlot).corner_numeral, "×1", "kim_cuong decrements 2 -> 1 without double-counting paired tal_ward+art")

	# 4. Basic attack crit triggers impact-synced hit-stop
	fs._vfx_layer._hit_stop_remaining = 0.0
	fs._vfx_layer._pending_impacts.clear()
	fs.seek_to_ms(3900.0)
	fs._t = 4100.0
	fs._render()
	fs._dispatch_forward_vfx_sfx(3900.0, 4100.0)
	assert_true(fs._vfx_layer._pending_impacts.size() >= 1, "Basic attack crit queues impact-synced VFX payload")
	var basic_imp: Dictionary = fs._vfx_layer._pending_impacts[-1] as Dictionary
	assert_true(float(basic_imp.get("hit_stop_sec", 0.0)) > 0.0, "Basic attack crit schedules non-zero hit_stop_sec")
	fs._vfx_layer.step_visuals(float(basic_imp.get("delay_sec", 0.0)) + 0.005)
	assert_true(fs._vfx_layer.current_hit_stop_remaining() > 0.0, "Basic attack crit triggers FightVfxLayer hit-stop")

	# 5. Fatigue emits floating damage numbers targeted to BOTH sides individually
	fs.seek_to_ms(6100.0)
	var fat_floats: Array[Dictionary] = fs.compute_float_numbers().filter(func(x): return str(x.get("dtype", "")) == "fatigue")
	assert_eq(fat_floats.size(), 2, "Fatigue ticks emit floating damage numbers for each affected side")
	var fat_sides: Array = fat_floats.map(func(x): return str(x.get("side", "")))
	assert_true(fat_sides.has("A") and fat_sides.has("B"), "Fatigue floats target both A and B individually")

	# 6. C++ recurring LK_MISS emits on active -> held transitions after an art casts (bounded <= 6)
	var k := CombatConstants.from_game_data(game_data())
	var pa := FighterProfile.new()
	pa.realm = 0
	pa.m = 2.0
	pa.n_body = 4.0
	pa.n_qi = 1.0
	pa.ward_pts = 100.0
	pa.drain = 0.0
	pa.regen_bonus = 0.2
	var spender := ArtDef.new()
	spender.id = &"cyclic-spend"
	spender.c = 0.5
	spender.cost = 0.75
	spender.cd = 1.0
	spender.dtype = &"phys"
	pa.arts = [spender]
	var pb := FighterProfile.new()
	pb.realm = 0
	pb.m = 0.5
	pb.n_body = 6.0
	pb.n_qi = 1.0
	pb.ward_pts = 100.0
	pb.drain = 0.0
	var r_on: FightResult = FightBackend.run(pa, pb, k, 91, Fight.Order.FIXED, {}, true)
	var r_off: FightResult = FightBackend.run(pa, pb, k, 91, Fight.Order.FIXED, {}, false)
	assert_eq(r_on.winner, r_off.winner, "Recurring LK_MISS causes zero winner drift")
	assert_eq(r_on.t_ms, r_off.t_ms, "Recurring LK_MISS causes zero t_ms drift")
	assert_eq(r_on.a_end.health, r_off.a_end.health, "Recurring LK_MISS causes zero HP drift")
	var miss_rows: Array = r_on.log_rows.filter(
		func(rw: FightLogRow) -> bool:
			return rw.kind == FightLogRow.Kind.MISS and rw.side == "A" and str(rw.art_id) == "cyclic-spend"
	)
	assert_true(miss_rows.size() >= 2, "Recurring LK_MISS re-emits after cast resets hold state (got %d)" % miss_rows.size())
	assert_true(miss_rows.size() <= 6, "Recurring LK_MISS stays bounded <= 6 per art (got %d)" % miss_rows.size())


# ==============================================================================
# 4. T1-02d & P2-1: Side-B Fatigue Fix, Mixed Hold Reasons, Loadout Signal, Scrub Markers & Sustain Bars
# ==============================================================================


func test_4_autopsy_side_b_fatigue_mixed_reasons_loadout_signal_markers_and_sustain() -> void:
	var fs: FightScreen = _make_screen()
	var edit_arts: Array[String] = []
	fs.loadout_edit_requested.connect(func(aid: String): edit_arts.append(aid))

	var f := {
		"winner": "A",
		"ending": "knockout",
		"seconds": 10.0,
		"t_ms": 10000,
		"a": {
			"name": "Player",
			"realm": "Kết Đan",
			"roots": "Kim",
			"arts": [
				{"id": "crimson-slash", "name": "Crimson Slash", "cd": 2.5, "cost": 25.0, "pool": "qi", "element": "fire", "dtype": "fire"},
			],
			"wards": [],
			"shields": [{"size": 150.0, "body": false}],
			"companions": [],
			"effect_info": {},
		},
		"b": {
			"name": "Foe",
			"realm": "Kết Đan",
			"roots": "Thổ",
			"arts": [
				{"id": "stone-palm", "name": "Stone Palm", "cd": 3.0, "cost": 20.0, "pool": "qi", "element": "earth", "dtype": "phys"},
			],
			"wards": [],
			"shields": [],
			"companions": [],
			"effect_info": {},
		},
		"a_end": {"linh_luc_base": 200.0, "dry_at_ms": 4000, "ward_paid": 30.0, "healed": 95.0, "fatigue": 40.0},
		"art_miss_summary": {
			"A": {
				"crimson-slash": {
					"first_t_ms": 2000,
					"first_reason": "guard",
					"by_reason": {"guard": 2, "oom": 5},
				},
			},
			"B": {},
		},
		"autopsy_summary": {"dry_at_ms": 4000, "a": {"dry_at_ms": 4000, "ward_paid": 30.0}},
		"rows": [
			_row("pulse", 0, "A", "", [500.0, 200.0]),
			_row("pulse", 0, "B", "", [500.0, 200.0]),
			_row("hit", 1500, "B", "stone-palm", [180.0, 90.0, 410.0, 200.0, 500.0, 180.0], "A", "art", {"ward_sh": 60.0, "body_sh": 30.0}),
			_row("ward_break", 2500, "A", "basic-ward", []),
			_row("effect", 3200, "A", "combat_belt:hoi_xuan_dan", []),
			_row("fatigue", 6000, "A", "", [40.0, 370.0, 40.0]),
			# Side B takes 300 fatigue damage — MUST NEVER appear in Side A's Incoming Damage!
			_row("fatigue", 6000, "B", "", [300.0, 200.0, 300.0]),
			_row("down", 10000, "B", "down", []),
		],
	}

	# 1. Breakdown: Side B's 300 fatigue is NOT in A's incoming; A's incoming is 90 (stone-palm) + 40 (A fatigue) = 130!
	var bd: Dictionary = FightPlayback.compute_autopsy_breakdowns(f, TestFixtures.test_loc("en"))
	assert_float(float(bd.totals.incoming)).is_equal_approx(130.0, 0.5)
	var sustain_rows: Array = Array(bd.get("mitigation_sustain", []))
	assert_true(sustain_rows.size() >= 3, "Mitigation & Sustain aggregates Ward Absorbed, Body Shield, and Healed")
	assert_float(float(bd.totals.mitigation_sustain)).is_equal_approx(185.0, 0.5)  # 60 + 30 + 95

	# 2. Mixed hold reasons: dominant is "oom" (5), NOT first_reason "guard" (2)
	var missed: Array[Dictionary] = FightPlayback.collect_missed_casts(f, "A")
	assert_eq(missed.size(), 1)
	assert_eq(str(missed[0].get("dominant_reason", "")), "oom")
	assert_eq(int(missed[0].get("dominant_count", 0)), 5)
	assert_eq(int(missed[0].get("reason_count", 0)), 2)

	fs.open_fight(f, "Foreseen Duel")
	fs._skip()
	await get_tree().process_frame

	# 3. Missed-Cast row shows dominant pill ("No Qi ×5") + mixed badge ("+1") + Edit button emitting signal
	var res_ov: Control = fs.find_child("ResultOverlayBanner", true, false) as Control
	var rsn_lbl: Label = res_ov.find_child("AutopsyMissReasonLbl_crimson-slash", true, false) as Label
	assert_true(rsn_lbl != null and rsn_lbl.text.contains("No Qi") and rsn_lbl.text.contains("5"), "Dominant hold reason & its own count displayed: %s" % (rsn_lbl.text if rsn_lbl != null else ""))
	var mix_badge: Control = res_ov.find_child("AutopsyMissMixedBadge_crimson-slash", true, false) as Control
	assert_true(mix_badge != null, "Mixed-reasons badge rendered when >1 hold reason occurred")
	var edit_btn: Button = res_ov.find_child("AutopsyMissEdit_crimson-slash", true, false) as Button
	assert_true(edit_btn != null, "AutopsyMissEdit_crimson-slash action button rendered")
	edit_btn.pressed.emit()
	assert_eq(edit_arts, ["crimson-slash"], "Clicking AutopsyMissEdit emits loadout_edit_requested(art_id)")

	# 4. Tab 1 renders Sustain & Mitigation bar group
	var tab1_btn: Button = res_ov.find_child("AutopsyTabBreakdownBtn", true, false) as Button
	tab1_btn.pressed.emit()
	await get_tree().process_frame
	var sus_box: Control = res_ov.find_child("AutopsyBreakdownSustain", true, false) as Control
	assert_true(sus_box != null, "AutopsyBreakdownSustain bar group rendered in Tab 1")
	var sus_txt: String = _collect_visible_text(sus_box)
	assert_true(sus_txt.contains("Ward Absorbed") and sus_txt.contains("Health Restored"), "Sustain/Mitigation bars show Ward Absorbed and Health Restored")

	# 5. Scrub turning-point markers cover Ward Break, Belt Pill, Qi Dry, Fatigue, and First Missed Cast
	var markers: Array[Dictionary] = fs.turning_point_markers()
	var mkinds: Array = markers.map(func(m): return str(m.get("kind", "")))
	assert_true(mkinds.has("ward_broken"), "Scrub markers include ward_broken")
	assert_true(mkinds.has("qi_exhausted"), "Scrub markers include qi_exhausted")
	assert_true(mkinds.has("fatigue_onset"), "Scrub markers include fatigue_onset")
	assert_true(mkinds.has("combat_belt"), "Scrub markers include combat_belt")
	assert_true(mkinds.has("first_missed_art"), "Scrub markers include first_missed_art")
	assert_true(fs.scrub_turning_points_bar() != null, "ScrubTurningPointsBar control exists")


# ==============================================================================
# 5. T1-02e: Auto-Pace Defaults, Persistence, KEY_A, Hit-Stop Speed Gate & Tier-3/4 Filtering
# ==============================================================================


func test_5_auto_pace_defaults_persistence_hotkey_hitstop_gate_and_tier_filtering() -> void:
	var gd: GameData = game_data()
	var win_cfg: Dictionary = gd.file("ui_windows")
	assert_true(bool(Dictionary(Dictionary(win_cfg.get("settings", {})).get("fight_auto_pace", {})).get("default", false)), "ui_windows.json fight_auto_pace defaults to true")
	var hud_cfg: Dictionary = gd.file("ui_hud")
	var ap_cfg: Dictionary = Dictionary(Dictionary(hud_cfg.get("fight_screen", {})).get("auto_pace", {}))
	assert_float(float(ap_cfg.get("quiet_speed", 0.0))).is_equal_approx(2.5, 0.01)
	assert_float(float(ap_cfg.get("action_speed", 0.0))).is_equal_approx(1.0, 0.01)

	var fs: FightScreen = _make_screen()
	var f := {
		"winner": "A",
		"ending": "knockout",
		"seconds": 12.0,
		"a": {
			"name": "A", "realm": "Kết Đan", "roots": "Kim",
			"arts": [
				{"id": "t1-jab", "name": "Jab", "cd": 2.0, "tier": 1, "cost": 5.0, "pool": "qi"},
				{"id": "t3-ult", "name": "Heaven Splitter", "cd": 8.0, "tier": 3, "cost": 40.0, "pool": "qi"},
			],
			"wards": [], "shields": [], "companions": [], "effect_info": {},
		},
		"b": {"name": "B", "realm": "Kết Đan", "roots": "Thổ", "arts": [], "wards": [], "shields": [], "companions": [], "effect_info": {}},
		"rows": [
			_row("pulse", 0, "A", "", [400.0, 200.0]),
			_row("pulse", 0, "B", "", [400.0, 200.0]),
			# Routine Tier-1 art at 2000ms -> MUST NOT slow down Auto-Pace!
			_row("art", 2000, "A", "t1-jab", [5.0, 400.0, 195.0]),
			_row("hit", 2000, "A", "t1-jab", [20.0, 20.0, 380.0, 200.0, 400.0, 195.0]),
			# Light basic-attack crit at 4000ms (15 / 400 = 3.75% < 8%) -> MUST NOT yo-yo Auto-Pace! (Swarm P2-6)
			_row("hit", 4000, "A", "", [15.0, 15.0, 365.0, 200.0, 400.0, 195.0], "B", "basic", {"is_crit": true}),
			# Tier-3 art at 6000ms -> MUST ease to 1.0x!
			_row("art", 6000, "A", "t3-ult", [40.0, 400.0, 155.0]),
			_row("hit", 6000, "A", "t3-ult", [120.0, 120.0, 245.0, 200.0, 400.0, 155.0]),
			# Heavy basic crit at 9000ms (50 / 400 = 12.5% >= 8%) -> MUST ease to 1.0x!
			_row("hit", 9000, "A", "", [50.0, 50.0, 195.0, 200.0, 400.0, 155.0], "B", "basic", {"is_crit": true}),
			# Art crit at 10500ms (even light 10 dmg art crit) -> MUST ease to 1.0x!
			_row("hit", 10500, "A", "t1-jab", [10.0, 10.0, 185.0, 200.0, 400.0, 150.0], "B", "art", {"is_crit": true}),
			_row("down", 12000, "B", "down", []),
		],
	}
	fs.open_fight(f, "Spar")
	await get_tree().process_frame

	# Defaults ON, Tier-1 & light basic crit stay at quiet 2.5x; Tier-3, heavy crit & art crit ease to 1.0x
	assert_true(fs.is_auto_pace(), "FightScreen Auto-Pace defaults ON")
	assert_float(fs._recommended_auto_pace_at(2000.0)).is_equal_approx(2.5, 0.01)
	assert_float(fs._recommended_auto_pace_at(4000.0)).is_equal_approx(2.5, 0.01)
	assert_float(fs._recommended_auto_pace_at(6000.0)).is_equal_approx(1.0, 0.01)
	assert_float(fs._recommended_auto_pace_at(9000.0)).is_equal_approx(1.0, 0.01)
	assert_float(fs._recommended_auto_pace_at(10500.0)).is_equal_approx(1.0, 0.01)

	# With manual _speed = 4.0 and Auto-Pace ON: quiet cruises at max(2.5, 4.0) = 4.0x,
	# and when Auto-Pace eases to 1.0x at 6000ms, hit_stop_dilated_delta() DOES dilate (NOT blocked by stale _speed=4.0!)
	fs.set_speed(4.0, false)
	fs.set_auto_pace(true, false)
	assert_float(fs._recommended_auto_pace_at(2000.0)).is_equal_approx(4.0, 0.01)
	fs.seek_to_ms(6000.0)
	fs.set_auto_pace(true, false)
	assert_float(fs.effective_playback_speed()).is_equal_approx(1.0, 0.05)
	fs._vfx_layer._hit_stop_remaining = 0.05
	var dilated: float = fs.hit_stop_dilated_delta(0.05)
	assert_true(dilated < 0.02, "hit_stop_dilated_delta gates on effective_playback_speed() (got %.4f)" % dilated)

	# Persistence via PlayerSettings
	var ps := PlayerSettings.new(win_cfg.get("settings", {}))
	fs.set_settings(ps)
	assert_true(fs.is_auto_pace(), "set_settings loads default fight_auto_pace=true")
	fs.set_auto_pace(false, true)
	assert_false(bool(ps.value("fight_auto_pace")), "set_auto_pace(false) persists to PlayerSettings")
	fs.set_auto_pace(true, true)
	assert_true(bool(ps.value("fight_auto_pace")), "set_auto_pace(true) persists to PlayerSettings")

	# Hotkey A toggles Auto-Pace during playback
	var kev := InputEventKey.new()
	kev.keycode = KEY_A
	kev.physical_keycode = KEY_A
	kev.pressed = true
	fs._input(kev)
	assert_false(fs.is_auto_pace(), "KEY_A toggles Auto-Pace OFF")
	fs._input(kev)
	assert_true(fs.is_auto_pace(), "KEY_A toggles Auto-Pace back ON")


# ==============================================================================
# 6. T2-02: War Room 2-Col Scroll-Preserving Layout + FormationBoard "Automatic" & Expanded Guards
# ==============================================================================


func test_6_war_room_two_col_scroll_preservation_and_formation_board_policy() -> void:
	# 1. War Room 2-col at desktop width (>= 960) and stacked below 960
	var fs_desk: FightScreen = _make_screen(Vector2(1280, 400))
	var prep_ctx := {
		"situation": "foreseen",
		"realm_index": 2,
		"has_slotted_shield_ward": true,
		"held_prep": [
			{"template": "cuong_bao_phu", "name": "Fury Talisman", "category": "prep_offense", "tier": 1, "qty": 2},
			{"template": "kim_cuong_phu", "name": "Vajra Talisman", "category": "prep_defense", "tier": 1, "qty": 2},
			{"template": "thanh_tam_phu", "name": "Clear Heart Talisman", "category": "prep_utility", "tier": 1, "qty": 2},
			{"template": "tu_linh_phu", "name": "Qi Gathering Talisman", "category": "prep_qi", "tier": 1, "qty": 2},
		],
		"held_belt_pills": [
			{"item_id": "p1", "recipe_id": "hoi_xuan_dan", "name": "Rejuvenation Pill", "quality": 1, "qty": 2, "trigger": "hp_below", "threshold": 0.4},
			{"item_id": "p2", "recipe_id": "tu_khi_dan", "name": "Qi Restore Pill", "quality": 1, "qty": 2, "trigger": "qi_below", "threshold": 0.35},
		],
		"formation_presets": [
			{"id": "", "name": "Plain Row", "is_active": true, "can_switch": true, "can_select": true},
			{"id": "f_guard", "name": "Iron Bastion", "is_active": false, "can_switch": true, "can_select": true},
		],
		"fight_prep": {},
	}
	fs_desk.open_fight_prep(prep_ctx)
	await get_tree().process_frame
	assert_true(fs_desk.find_child("FightPrepLeftCol", true, false) != null, "Desktop (>=960px) War Room builds FightPrepLeftCol")
	assert_true(fs_desk.find_child("FightPrepRightCol", true, false) != null, "Desktop (>=960px) War Room builds FightPrepRightCol")

	# Preserve scroll_vertical across rebuilds
	var sc_before: ScrollContainer = fs_desk.find_child("FightPrepScroll", true, false) as ScrollContainer
	sc_before.scroll_vertical = 42
	assert_eq(sc_before.scroll_vertical, 42, "War Room scroll container accepts scroll offset when overflowing")
	fs_desk._rebuild_fight_prep_overlay()
	assert_eq(fs_desk._prep_saved_scroll_v, 42, "War Room captures prev scroll_vertical before rebuild")
	await get_tree().process_frame
	var sc_after: ScrollContainer = fs_desk.find_child("FightPrepScroll", true, false) as ScrollContainer
	assert_eq(sc_after.scroll_vertical, 42, "War Room restores scroll_vertical after rebuild")

	# Narrow viewport (< 960px) stacks vertically without 2-col split
	var fs_narrow: FightScreen = _make_screen(Vector2(800, 600))
	fs_narrow.open_fight_prep(prep_ctx)
	await get_tree().process_frame
	assert_true(fs_narrow.find_child("FightPrepLeftCol", true, false) == null, "Narrow (<960px) War Room stacks cleanly in single column")

	# 2. FormationBoard: "Automatic" default label, expanded qi_ge_25 / qi_ge_65, and clear guard layers
	var loc_en := TestFixtures.test_loc("en")
	var def_g: Dictionary = FormationBoard.guard_preset_by_id("always")
	assert_eq(str(def_g.get("key", "")), "ui.formation.guard.automatic")
	assert_eq(str(def_g.get("fallback", "")), "Automatic")
	var q25: Dictionary = FormationBoard.guard_preset_by_id("qi_ge_25")
	assert_eq(str(q25.get("id", "")), "qi_ge_25")
	assert_eq(FormationBoard.guard_preset_for_spec([{"read": "own.qi_share", "op": ">=", "value": 0.25}]), "qi_ge_25")
	var q65: Dictionary = FormationBoard.guard_preset_by_id("qi_ge_65")
	assert_eq(str(q65.get("id", "")), "qi_ge_65")
	assert_eq(FormationBoard.guard_preset_for_spec([{"read": "own.qi_share", "op": ">=", "value": 0.65}]), "qi_ge_65")

	var art_row: HBoxContainer = auto_free(
		FormationBoard.build_art_controls_row(
			{"id": "sword-cut", "has_innate_guard": true, "diagram_guard": "HP <= 80%"},
			0,
			2,
			true,
			true,
			loc_en
		)
	)
	var opt: OptionButton = art_row.find_child("ArtGuardSelect_sword-cut", true, false) as OptionButton
	assert_true(opt != null and opt.get_item_text(0) == "Automatic", "Default guard option reads 'Automatic'")
	var badge: Label = art_row.find_child("ArtGuardLayerBadge_sword-cut", true, false) as Label
	assert_true(badge != null and badge.text.contains("Auto") and badge.text.contains("Innate") and badge.text.contains("Gate"), "Guard layer badge surfaces Auto / Innate / Gate layers: %s" % (badge.text if badge != null else ""))
	var user_layers: Dictionary = FormationBoard.describe_guard_layers(
		{"id": "sword-cut", "has_innate_guard": true}, "qi_ge_25", loc_en
	)
	assert_eq(str(user_layers.get("active_layer", "")), "user")
	assert_true(str(user_layers.get("summary", "")).contains("Ward Reserve"), "User guard summary explains Ward Reserve override")


# ==============================================================================
# 7. T1-03: All 8 Lv 110 tk_asc_* Ascension Boss Celestial/Void-Gold VFX + SFX Fallbacks
# ==============================================================================


func test_7_all_eight_ascension_bosses_have_celestial_vfx_and_sfx_fallbacks() -> void:
	var gd: GameData = game_data()
	var tb_doc: Dictionary = gd.file("tribulation_bosses")
	var asc_ids: Array[String] = []
	for raw_b in Array(tb_doc.get("bosses", [])):
		if raw_b is Dictionary:
			var bid: String = str((raw_b as Dictionary).get("id", ""))
			if bid.begins_with("tk_asc_"):
				asc_ids.append(bid)
	assert_eq(asc_ids.size(), 8, "tribulation_bosses.json defines all 8 Lv 110 tk_asc_* bosses")

	var fs: FightScreen = _make_screen()
	var vfx: FightVfxLayer = fs._vfx_layer
	var seen_primaries: Dictionary = {}
	for bid in asc_ids:
		var theme: Dictionary = vfx.tribulation_boss_theme(bid)
		assert_false(theme.is_empty(), "%s resolves non-empty tribulation_boss_theme" % bid)
		var fb: String = str(theme.get("flipbook", ""))
		assert_true(fb.begins_with("res://assets/vfx/flipbooks/trib_") and FileAccess.file_exists(fb), "%s maps to existing high-tier flipbook: %s" % [bid, fb])
		var sfx_id: String = fs._tribulation_sfx_boss_id(bid)
		assert_true(sfx_id != "" and sfx_id != bid, "%s maps to existing high-tier boss SFX cue: %s" % [bid, sfx_id])
		var pri_hex: String = (theme.get("primary", Color.BLACK) as Color).to_html(false)
		seen_primaries[pri_hex] = true
	assert_eq(seen_primaries.size(), 8, "All 8 Ascension bosses have distinct Celestial/Void-Gold primary palettes")


# ==============================================================================
# 8. Lane R3: Pure-Arena War Room, Pending-Edits Guard, Fresh Scroll Reset & Auto-Pace No-Churn
# ==============================================================================


func test_8_lane_r3_pure_arena_pending_edits_scroll_reset_and_auto_pace_no_churn() -> void:
	var fs: FightScreen = _make_screen(Vector2(1280, 400))
	var base_ctx := {
		"situation": "foreseen",
		"realm_index": 2,
		"has_slotted_shield_ward": true,
		"enemy_intel": {"available": true, "name": "Azure Swordsman", "realm_label": "Kết Đan", "realm_index": 2},
		"odds_preview": {"mode": "trial_fights", "p_hat": 0.62, "n": 24},
		"held_prep": [
			{"template": "cuong_bao_phu", "name": "Fury Talisman", "category": "prep_offense", "tier": 1, "qty": 2},
			{"template": "kim_cuong_phu", "name": "Vajra Talisman", "category": "prep_defense", "tier": 1, "qty": 2},
		],
		"slotted_phu_bao": {"name": "Thunder Bell", "charges": 2, "max_charges": 3, "tier": 2},
		"held_belt_pills": [
			{"item_id": "p1", "recipe_id": "hoi_xuan_dan", "name": "Rejuvenation Pill", "quality": 1, "qty": 2, "trigger": "hp_below", "threshold": 0.4},
		],
		"dao_prep_choices": {
			"choices": [{"id": "stance_pick", "way_name": "Sword", "requires_effect": "Opening", "mode": "single", "options": ["edge", "guard"], "default": "edge"}],
		},
		"formation_presets": [
			{"id": "", "name": "Plain Row", "is_active": true, "can_switch": true, "can_select": true},
			{"id": "f_guard", "name": "Iron Bastion", "is_active": false, "can_switch": true, "can_select": true},
		],
		"companions": {
			"beasts": [{"id": "b_fox", "name": "Flame Fox", "active": true, "can_toggle": true, "loyal": true}],
			"swarms": [],
		},
		"fight_prep": {},
	}

	# 1. Swarm P2-5: Fresh open_fight_prep resets scroll to 0 after a previous scrolled fight
	fs.open_fight_prep(base_ctx)
	await get_tree().process_frame
	var sc1: ScrollContainer = fs.find_child("FightPrepScroll", true, false) as ScrollContainer
	sc1.scroll_vertical = 45
	fs.close_fight_prep()
	fs.open_fight_prep(base_ctx)
	await get_tree().process_frame
	var sc2: ScrollContainer = fs.find_child("FightPrepScroll", true, false) as ScrollContainer
	assert_eq(sc2.scroll_vertical, 0, "Brand-new open_fight_prep resets stale scroll_vertical from prior fight")

	# 2. Codex NEW-P1-01: set_prep_pending_edits disables BeginFightBtn & Enter and flags odds recalculating
	var confirmed_cnt: Array[int] = [0]
	fs.fight_prep_confirmed.connect(func(): confirmed_cnt[0] += 1)
	fs.set_prep_pending_edits(true)
	assert_true(fs.is_prep_pending_edits(), "is_prep_pending_edits reflects pending queue state")
	var begin_btn: Button = fs.find_child("BeginFightBtn", true, false) as Button
	assert_true(begin_btn != null and begin_btn.disabled, "BeginFightBtn disabled while prep edits are pending")
	var odds_lbl: Label = fs.find_child("FightPrepOddsLabel", true, false) as Label
	assert_true(odds_lbl != null and odds_lbl.text.to_lower().contains("recalculat"), "Odds badge marks stale/recalculating while prep edits are pending: %s" % (odds_lbl.text if odds_lbl != null else ""))
	var enter_ev := InputEventKey.new()
	enter_ev.keycode = KEY_ENTER
	enter_ev.physical_keycode = KEY_ENTER
	enter_ev.pressed = true
	fs._input(enter_ev)
	assert_eq(confirmed_cnt[0], 0, "KEY_ENTER blocked while prep edits are pending")
	fs.set_prep_pending_edits(false)
	assert_false(fs.is_prep_pending_edits())
	var begin_btn2: Button = fs.find_child("BeginFightBtn", true, false) as Button
	assert_false(begin_btn2.disabled, "BeginFightBtn re-enabled once pending prep edits drain")

	# 3. Swarm P0-7: pure_arena collapses/hides consumables under Pure-Duel Arena Rules banner while keeping Scouting, Presets & Companions live
	var pure_ctx: Dictionary = base_ctx.duplicate(true)
	pure_ctx["pure_arena"] = true
	fs.close_fight_prep()
	fs.open_fight_prep(pure_ctx)
	await get_tree().process_frame
	assert_true(fs.is_fight_prep_pure_arena(), "pure_arena flag detected by FightScreen")
	assert_true(fs.find_child("FightPrepPureArenaBanner", true, false) != null, "Pure-Duel Arena Rules banner rendered")
	assert_true(fs.find_child("OffensePrepRow", true, false) == null, "OffensePrepRow hidden in pure_arena")
	assert_true(fs.find_child("DefensePrepRow", true, false) == null, "DefensePrepRow hidden in pure_arena")
	assert_true(fs.find_child("PhuBaoSafetyLatchBtn", true, false) == null, "PhuBaoSafetyLatchBtn hidden in pure_arena")
	assert_true(fs.find_child("CombatBeltPillRow", true, false) == null, "CombatBeltPillRow hidden in pure_arena")
	assert_true(fs.find_child("DaoPrepSection", true, false) == null, "DaoPrepSection hidden in pure_arena")
	assert_true(fs.find_child("FightPrepIntelPanel", true, false) != null, "Opponent Scouting remains live in pure_arena")
	assert_true(fs.find_child("FightPrepFormationPanel", true, false) != null, "Formation Diagram Preset swap remains live in pure_arena")
	assert_true(fs.find_child("FightPrepCompanionsPanel", true, false) != null, "Companions remain live in pure_arena")

	# 4. Swarm P1-14: _process() does not allocate new StyleBoxFlat on _auto_pace_btn, and button has fixed min width
	var f_ap := {
		"winner": "A", "ending": "knockout", "seconds": 6.0,
		"a": {"name": "A", "realm": "Kết Đan", "roots": "Kim", "arts": [], "wards": [], "shields": [], "companions": [], "effect_info": {}},
		"b": {"name": "B", "realm": "Kết Đan", "roots": "Hỏa", "arts": [], "wards": [], "shields": [], "companions": [], "effect_info": {}},
		"rows": [_row("pulse", 0, "A", "", [400.0, 200.0]), _row("pulse", 0, "B", "", [400.0, 200.0]), _row("down", 6000, "B", "down", [])],
	}
	fs.open_fight(f_ap, "Spar", true)
	fs.set_auto_pace(true, false)
	var ap_btn: Button = fs.auto_pace_button()
	assert_true(ap_btn.custom_minimum_size.x >= 160.0, "Auto-Pace button uses fixed minimum width to prevent scrub jitter")
	var sb_before: StyleBox = ap_btn.get_theme_stylebox("normal")
	fs._process(0.016)
	fs._process(0.016)
	var sb_after: StyleBox = ap_btn.get_theme_stylebox("normal")
	assert_eq(sb_before, sb_after, "_process() never reallocates StyleBoxFlat on Auto-Pace button")

	# 5. Codex R5-P2-01: FighterCompiler suppresses Dao prep_choices & persistent preset fallback in pure_arena / exclude_dao_prep
	var gd_c: GameData = game_data()
	var c_arena := Character.new()
	c_arena.id = "p_arena_test"
	c_arena.realm_index = 2
	c_arena.prep_choice_presets = {"stance_pick": "edge"}
	var d_normal: Dictionary = {}
	FighterCompiler._compile_track_c_hooks(c_arena, gd_c, null, d_normal, [], [], {}, {"situation": "foreseen"}, false)
	assert_true(d_normal.has("prep_choices"), "Normal fight inherits persistent prep_choice_presets")
	var d_pure: Dictionary = {"prep_choices": {"stance_pick": "edge"}}
	FighterCompiler._compile_track_c_hooks(c_arena, gd_c, null, d_pure, [], [], {}, {"pure_arena": true, "prep_choices": {"stance_pick": "guard"}}, false)
	assert_false(d_pure.has("prep_choices"), "pure_arena suppresses both explicit prep_choices and persistent preset fallback")
	var d_excl: Dictionary = {"prep_choices": {"stance_pick": "edge"}}
	FighterCompiler._compile_track_c_hooks(c_arena, gd_c, null, d_excl, [], [], {}, {"exclude_dao_prep": true}, false)
	assert_false(d_excl.has("prep_choices"), "exclude_dao_prep suppresses Dao prep_choices")
