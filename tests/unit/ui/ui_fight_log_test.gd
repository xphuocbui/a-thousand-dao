extends DaoTestSuite
## FightLog (design/ux/interaction-patterns.md "Log list"; design/ux/fight-screen.md "Fight log"): Summary entries join
## an art's firing with its same-instant hits, fold repeats within the gap and sum what they dealt; filters by side
## and kind; Full has one entry per pulse with damage by type and the readings after; the result line states
## recorded facts about the losing side.


static func _row(kind: String, t_ms: int, side: String, art: String = "", values: Array = [], other: String = "") -> Dictionary:
	return {"kind": kind, "t_ms": t_ms, "side": side, "other": other, "art": art, "hit_kind": "", "values": values}


func _fight() -> Dictionary:
	return {"winner": "B", "ending": "knockout", "seconds": 4.0,
		"a": {"arts": [{"id": "cut", "cd": 2.0, "cost": 10.0, "pool": "qi", "element": "", "dtype": "phys"}]},
		"b": {"arts": [{"id": "stone", "cd": 4.0, "cost": 20.0, "pool": "qi", "element": "earth", "dtype": "phys"}]},
		"rows": [
			_row("pulse", 0, "A", "", [100.0, 50.0]),
			_row("pulse", 0, "B", "", [200.0, 80.0]),
			_row("art", 0, "A", "cut", [10.0, 100.0, 40.0]),
			_row("hit", 0, "A", "cut", [30.0, 25.0, 175.0, 80.0, 100.0, 40.0]),
			_row("tick", 400, "A", "burn", [8.0, 8.0, 167.0, 80.0], "B"),
			_row("pulse", 1000, "A", "", [100.0, 8.0]),
			_row("pulse", 1000, "B", "", [167.0, 80.0]),
			_row("art", 1000, "B", "stone", [20.0, 167.0, 60.0]),
			_row("hit", 1000, "B", "stone", [70.0, 60.0, 40.0, 8.0, 167.0, 60.0]),
			_row("tick", 1400, "A", "burn", [8.0, 6.0, 161.0, 60.0], "B"),
			_row("tick", 2400, "A", "burn", [8.0, 7.0, 154.0, 60.0], "B"),
			_row("pulse", 2000, "A", "", [40.0, 5.0]),
			_row("hit", 3000, "B", "", [45.0, 40.0, 0.0, 5.0, 154.0, 60.0]),
			_row("tick", 6000, "A", "burn", [8.0, 8.0, 146.0, 60.0], "B"),
			_row("down", 3000, "A", "", []),
		]}


func _opts() -> Dictionary:
	return FightLog.default_options({"fold_gap_ms": 1500})


func test_summary_joins_an_art_with_its_same_instant_hit() -> void:
	var f: Dictionary = _fight()
	var lines: Array = FightLog.summary(f.rows, _opts())
	var cut: Dictionary = lines.filter(func(e): return e.kind == "art" and e.art == "cut")[0]
	assert_eq(cut.hits, 1, "the hit at the art's instant joins the art")
	assert_eq(cut.total, 25.0, "and its dealt amount (not the amount before defence) is the art's total")
	assert_true(lines.all(func(e): return e.kind != "pulse"), "pulse rows are never entries on their own")
	assert_eq(lines.filter(func(e): return e.kind == "hit").size(), 1, "only the basic attack stays a separate hit")


func test_summary_folds_repeats_within_the_gap_and_their_total_equals_the_rows() -> void:
	var f: Dictionary = _fight()
	var lines: Array = FightLog.summary(f.rows, _opts())
	var burns: Array = lines.filter(func(e): return e.kind == "tick")
	assert_eq(burns.size(), 2, "three burns 1 s apart fold; the one 3.6 s later starts a new entry")
	assert_eq(burns[0].count, 3, "the folded entry counts its repeats")
	var sum: float = 0.0
	for i in burns[0].rows:
		sum += FightLog.dealt(f.rows[i])
	assert_eq(burns[0].total, sum, "a folded total equals the sum of its expanded rows")
	assert_eq(burns[0].total, 21.0, "8 + 6 + 7 dealt")
	assert_eq(burns[0].t_last, 2400, "the folded entry sits at its latest repeat")


func test_summary_is_the_same_whether_scrubbed_or_played_to_a_time() -> void:
	var f: Dictionary = _fight()
	var upto: Array = f.rows.filter(func(r): return int(r.t_ms) <= 1400)
	var a: Array = FightLog.summary(upto, _opts())
	var b: Array = FightLog.summary(upto.duplicate(true), _opts())
	assert_eq(a.map(func(e): return [e.id, e.count, e.total]), b.map(func(e): return [e.id, e.count, e.total]),
		"the log is a pure function of the rows up to the time")
	assert_eq(a.filter(func(e): return e.kind == "tick")[0].count, 2, "by 1.4 s two burns have folded")


func test_filters_by_side_and_by_kind() -> void:
	var f: Dictionary = _fight()
	var o: Dictionary = _opts()
	o.sides.B = false
	assert_true(FightLog.summary(f.rows, o).all(func(e): return e.side == "A"), "the foe's lines are hidden")
	var o2: Dictionary = _opts()
	o2.groups.damage = false
	var lines: Array = FightLog.summary(f.rows, o2)
	assert_true(lines.all(func(e): return e.kind != "tick" and e.kind != "hit"), "damage lines are hidden")
	assert_true(lines.any(func(e): return e.kind == "art"), "a fired art stays while arts are shown")


func test_full_has_one_entry_per_pulse_with_damage_by_type_and_readings_after() -> void:
	var f: Dictionary = _fight()
	var type_of := func(r): return FightLog.type_label(r, {"A": f.a.arts, "B": f.b.arts})
	var lines: Array = FightLog.full(f.rows, _opts(), type_of)
	assert_eq(lines.size(), 3, "pulses at 0, 1 and 2 s (side A's pulse rows are the boundaries)")
	assert_eq(lines[0].sides.A.dealt, {"phys": 25.0, "burn": 8.0}, "first pulse: the cut (phys) and a burn tick")
	assert_eq(lines[1].sides.B.dealt, {"earth": 60.0}, "the stone art's element labels its damage")
	assert_eq(lines[1].sides.A.hp, 40.0, "the side's health after the pulse")
	assert_eq(lines[1].sides.A.qi, 8.0, "and its linh lực")
	assert_eq(lines[0].sides.A.arts, {"cut": 1}, "arts fired in the pulse")


func test_result_states_recorded_facts_about_the_losing_side() -> void:
	var f: Dictionary = _fight()
	var type_of := func(r): return FightLog.type_label(r, {"A": f.a.arts, "B": f.b.arts})
	var res: Dictionary = FightLog.result(f, type_of)
	assert_eq(res.subject, "A", "the reasons are about the side that lost")
	assert_eq(res.reasons.size(), 3, "at most three reasons")
	assert_eq(res.reasons[0].key, "qi_low", "linh lực sat below the cheapest art's cost")
	assert_near(float(res.reasons[0].share), 5000.0 / 6000.0, 1e-9, "from 1.0 s to the last row at 6.0 s")
	assert_eq(res.reasons[1].key, "taken_share", "then the largest share of damage taken")
	assert_eq(res.reasons[1].label, "earth", "60 of 100 taken was Earth")
	assert_eq(res.reasons[1].share, 0.6, "a 60 % share")
	assert_eq(res.reasons[2].key, "dealt_taken", "the stone art is the whole Earth share, so it is not repeated")


func test_result_names_the_top_source_when_it_is_not_the_whole_type_share() -> void:
	var f: Dictionary = _fight()
	f.rows.append(_row("hit", 3500, "B", "", [30.0, 30.0, 0.0, 5.0, 154.0, 60.0]))   # basic: phys 70 > earth 60
	f.b.arts.append({"id": "pebble", "cd": 2.0, "cost": 5.0, "pool": "qi", "element": "", "dtype": "phys"})
	f.rows.append(_row("hit", 3600, "B", "pebble", [20.0, 20.0, 0.0, 5.0, 154.0, 60.0]))
	var type_of := func(r): return FightLog.type_label(r, {"A": f.a.arts, "B": f.b.arts})
	var res: Dictionary = FightLog.result(f, type_of, 4)
	assert_eq(res.reasons[1].label, "phys", "basic 70 and pebble 20 make phys the largest type (90 of 150)")
	assert_eq(res.reasons[2], {"key": "top_source", "side": "B", "art": "", "share": 70.0 / 150.0},
		"the basic attacks (70) are only part of the phys share, so they are named")


func test_rows_in_time_order_keep_the_record_order_within_an_instant() -> void:
	var rows: Array = [_row("pulse", 2000, "A"), _row("art", 1000, "A", "x"), _row("hit", 1000, "A", "x"), _row("pulse", 0, "A")]
	var ordered: Array = FightLog.in_time_order(rows)
	assert_eq(ordered.map(func(r): return r.kind), ["pulse", "art", "hit", "pulse"], "by time, the art before its hit")
	assert_eq(ordered.map(func(r): return r.t_ms), [0, 1000, 1000, 2000], "times ascending")


func test_reflect_return_soul_and_qi_tick_rows_are_credited_to_their_actor() -> void:
	# As the engine writes them (fight.gd, effect_runner.gd): REFLECT and RETURN are dealt by the row's side to its foe,
	# with the foe's readings; SOUL removes the foe's health; QI_TICK drains the foe's linh lực (no damage dealt).
	var rows: Array = [
		_row("pulse", 0, "A", "", [100.0, 50.0]),
		_row("pulse", 0, "B", "", [100.0, 50.0]),
		_row("reflect", 100, "A", "", [10.0, 9.0, 91.0, 50.0]),
		_row("return", 200, "A", "", [5.0, 4.0, 87.0, 50.0]),
		_row("soul", 300, "A", "mind_spike", [6.0, 2.0, 81.0, 48.0]),
		_row("qi_tick", 400, "A", "leech", [3.0, 81.0, 45.0]),
	]
	var f := {"winner": "A", "ending": "knockout", "seconds": 1.0, "rows": rows, "a": {"arts": []}, "b": {"arts": []}}
	var type_of := func(r): return FightLog.type_label(r, {})
	var res: Dictionary = FightLog.result(f, type_of, 5)
	assert_eq(res.subject, "B", "B lost")
	var dt: Dictionary = res.reasons.filter(func(x): return x.key == "dealt_taken")[0]
	assert_eq(dt.taken, 19.0, "B took the reflect (9), the return (4) and the Soul hit (6); a linh lực drain is not damage")
	assert_eq(res.reasons.filter(func(x): return x.key == "taken_share")[0].label, "reflect", "reflect is the largest share")
	var pb := FightPlayback.from_fight(f)
	var st: Dictionary = pb.state_at(400.0)
	assert_eq(st.sides.B.hp, 81.0, "every reading lands on B")
	assert_eq(st.sides.B.qi, 45.0, "the drain's reading is B's linh lực")
	assert_eq(st.sides.A.hp, 100.0, "A's health is untouched")
	assert_eq(FightLog.type_label(rows[4], {}), "soul", "a Soul hit is labelled Soul")


func test_humanize_id_converts_kebab_snake_and_trigger_tokens() -> void:
	assert_eq(FightLog.humanize_id("seed-sow"), "Seed Sow")
	assert_eq(FightLog.humanize_id("seed-bank"), "Seed Bank")
	assert_eq(FightLog.humanize_id("tithe-wound"), "Tithe Wound")
	assert_eq(FightLog.humanize_id("whet-temper-count"), "Whet Temper Count")
	assert_eq(FightLog.humanize_id("sheathed-bank"), "Sheathed Bank")
	assert_eq(FightLog.humanize_id("eff:seed-sow"), "Seed Sow")
	assert_eq(FightLog.humanize_id("trigger"), "Triggered Effect")
	assert_eq(FightLog.humanize_id("Seed of Spring (Xuân Chủng)"), "Seed of Spring (Xuân Chủng)", "authored display names stay intact")


func test_fight_screen_humanizes_log_uses_safe_down_contrast_and_header_state() -> void:
	var f := {"winner": "B", "ending": "knockout", "seconds": 3.7,
		"a": {"name": "Vô Danh", "realm": "Luyện Khí", "roots": "Kim", "arts": [], "effect_info": {}},
		"b": {"name": "Khâu Phục Linh", "realm": "Trúc Cơ", "roots": "Mộc", "arts": [],
			"effect_info": {"seed-sow": {"name": "seed-sow", "rule": "Sows seeds"}, "seed-bank": {"name": "seed-bank", "rule": "Stores seeds"}}},
		"rows": [
			_row("pulse", 0, "A", "", [100.0, 50.0]),
			_row("pulse", 0, "B", "", [200.0, 80.0]),
			_row("hit", 1000, "B", "trigger", [41.0, 41.0, 59.0, 50.0, 200.0, 80.0]),
			_row("effect", 1100, "B", "seed-sow", []),
			_row("bank", 1200, "B", "seed-bank", [1.0]),
			_row("down", 2000, "A", "", []),
		]}
	var fs: FightScreen = auto_free(FightScreen.new())
	add_child(fs)
	fs.open_fight(f, "Practice fight")
	assert_eq(fs._playback_state.text, "Paused", "header pill shows Paused initially")
	fs._skip()
	assert_eq(fs._playback_state.text, "Ended", "header pill shows Ended at finish")
	var all_lines: PackedStringArray = []
	for i in fs.log_view().line_ids().size():
		all_lines.append(fs.log_view().line_text(i))
	var joined: String = "\n".join(all_lines)
	assert_true(joined.contains("Seed Sow fires"), joined)
	assert_true(joined.contains("Seed Bank stores\u00a01"), joined)
	assert_true(joined.contains("a triggered effect:\u00a041"), joined)
	assert_false(joined.contains("seed-sow"), "no raw kebab-case effect ids in log")
	assert_false(joined.contains("seed-bank"), "no raw kebab-case bank ids in log")
	assert_false(joined.contains("hits with Trigger:"), "no raw Trigger label in log")
	assert_false(joined.contains("banks scale"), "no raw engine jargon")
	var down_lbl: Label = fs._cols["A"].down
	assert_eq(down_lbl.text, "DOWN")
	assert_true(down_lbl.get_theme_color("font_color") != Color("#84191B"), "DOWN must never use banned cinnabar-on-wood text")
	assert_true((fs._cols["A"].down_pill as Control).visible, "DOWN seal pill is shown")


func test_callout_specs_use_high_contrast_blocked_pill_hit_prefix_and_strip_scrim() -> void:
	var f := {"winner": "B", "ending": "knockout", "seconds": 3.7,
		"a": {"name": "Vô Danh", "realm": "Luyện Khí", "roots": "Kim", "arts": [], "effect_info": {}},
		"b": {"name": "Khâu Phục Linh", "realm": "Trúc Cơ", "roots": "Mộc", "arts": [], "effect_info": {}},
		"rows": [_row("pulse", 0, "A", "", [100.0, 50.0]), _row("pulse", 0, "B", "", [200.0, 80.0])]}
	var fs: FightScreen = auto_free(FightScreen.new())
	add_child(fs)
	fs.open_fight(f, "Practice fight")
	var blocked: Dictionary = fs._callout_spec({"target": "B", "sum": 0.0, "t": 3000.0, "big": 0.0, "row": _row("hit", 3000, "A"), "hit": true}, 1.0)
	assert_eq(str(blocked.text), "Blocked")
	assert_eq(blocked.text_color, Color("#E8D9B5"), "Blocked pill text uses warm bone #E8D9B5")
	assert_eq((blocked.bg_color as Color).to_html(false), Color("#1A0F0A").to_html(false), "Blocked pill uses #1A0F0A dark backing")
	assert_eq((blocked.border_color as Color).to_html(false), Color("#8A6D3B").to_html(false), "Blocked pill uses antique-brass #8A6D3B border")
	var hit: Dictionary = fs._callout_spec({"target": "A", "sum": 446.0, "t": 3700.0, "big": 446.0, "row": _row("hit", 3700, "B"), "hit": true}, 1.0)
	assert_eq(str(hit.text), "Hit −446", "damage callout includes Hit prefix")
	assert_eq((hit.bg_color as Color).to_html(false), Color("#1A0F0A").to_html(false), "damage callout uses #1A0F0A dark backing")
	assert_eq((hit.border_color as Color).to_html(false), Color("#E88A78").to_html(false), "damage callout uses light cinnabar #E88A78 rim on dark wood (Art Bible §4)")
	var scrims: Array = fs.find_children("StripScrim", "Panel", true, false)
	assert_eq(scrims.size(), 2, "header and playback bar each have a continuous dark rosewood scrim")
	var sb: StyleBoxFlat = (scrims[0] as Panel).get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_true(sb != null and sb.bg_color.a >= 0.85, "header scrim separates text from fret strip")
	assert_false(fs._play.has_theme_stylebox_override(&"focus"), "Play button inherits RosewoodTheme double focus ring")
	assert_false(fs._back.has_theme_stylebox_override(&"focus"), "Back button inherits RosewoodTheme double focus ring")


func test_filter_chips_fit_one_row_at_1080p_and_wrap_two_rows_at_720p() -> void:
	var gd: GameData = game_data()
	var hud: Dictionary = gd.file("ui_hud")
	var built: Dictionary = RosewoodTheme.build(hud.get("theme", {}))
	var f := {"winner": "B", "ending": "knockout", "seconds": 3.7,
		"a": {"name": "Vô Danh", "realm": "Luyện Khí", "roots": "Kim", "arts": [], "effect_info": {}},
		"b": {"name": "Khâu Phục Linh", "realm": "Trúc Cơ", "roots": "Mộc", "arts": [], "effect_info": {}},
		"rows": [_row("pulse", 0, "A", "", [100.0, 50.0]), _row("pulse", 0, "B", "", [200.0, 80.0])]}
	var fs: FightScreen = auto_free(FightScreen.new())
	fs.set_anchors_preset(Control.PRESET_TOP_LEFT)
	fs.apply_theme(built.theme, "", "")
	fs.configure(hud.get("fight_screen", {}))
	add_child(fs)
	fs.open_fight(f, "Practice fight")
	fs.set_log_open(true)
	var flow: HFlowContainer = fs.find_child("LogFilterFlow", true, false) as HFlowContainer
	assert_true(flow != null, "filter flow exists")
	assert_eq(flow.get_theme_constant("h_separation"), 3, "tighter chip horizontal gap")
	var keys := ["A", "B", "damage", "arts", "stacks", "status", "feeds", "qi"]
	for k in keys:
		var sb: StyleBoxFlat = fs.log_button(k).get_theme_stylebox(&"normal") as StyleBoxFlat
		assert_true(sb != null and sb.content_margin_left == 5 and sb.content_margin_right == 5, "chip %s has tight 5px horizontal padding" % k)
	fs.size = Vector2(1920, 1080)
	await get_tree().process_frame
	await get_tree().process_frame
	var y_1080: float = fs.log_button("A").position.y
	for k in keys:
		assert_near(fs.log_button(k).position.y, y_1080, 1.0, "chip %s fits on row 1 at 1920x1080 (y=%s vs %s)" % [k, fs.log_button(k).position.y, y_1080])
	fs.size = Vector2(1280, 720)
	await get_tree().process_frame
	await get_tree().process_frame
	var row_counts: Dictionary = {}
	for k in keys:
		var ry: int = int(round(fs.log_button(k).position.y))
		row_counts[ry] = int(row_counts.get(ry, 0)) + 1
	assert_eq(row_counts.size(), 2, "chips wrap cleanly into 2 rows at 1280x720: %s" % str(row_counts))
	for ry in row_counts:
		assert_true(int(row_counts[ry]) >= 2, "no stranded singleton chip at 1280x720: %s" % str(row_counts))


func test_effect_chip_3_tier_resolver_override_autoprobe_and_parent_art_fallback() -> void:
	var gd: GameData = game_data()
	var hud: Dictionary = gd.file("ui_hud")
	var seed_info: Dictionary = GameQuery.effect_of(gd, "seed-sow")
	assert_eq(str(seed_info.get("art_id", "")), "seed-of-spring")
	assert_eq(str(seed_info.get("art_icon", "")), "res://assets/icons/arts/art_seed_of_spring.png")
	var f := {"winner": "B", "ending": "knockout", "seconds": 3.0,
		"a": {"name": "Vô Danh", "realm": "Luyện Khí", "roots": "Kim", "arts": [], "effect_info": {}},
		"b": {"name": "Khâu Phục Linh", "realm": "Trúc Cơ", "roots": "Mộc", "arts": [],
			"effect_info": {
				"seed-sow": seed_info,
				"eff:Spirit Garden": {"name": "Spirit Garden", "rule": "Grows spirit garden", "art_icon": "res://assets/icons/arts/art_seed_of_spring.png"},
				"custom-bloom": {"name": "custom-bloom", "rule": "Probed effect", "art_icon": "res://assets/icons/arts/art_seed_of_spring.png"},
			}},
		"rows": [
			_row("pulse", 0, "A", "", [100.0, 50.0]),
			_row("pulse", 0, "B", "", [200.0, 80.0]),
			_row("effect", 500, "B", "seed-sow", []),
			_row("effect", 1000, "B", "seed-sow", []),
		]}
	var fs: FightScreen = auto_free(FightScreen.new())
	fs.configure(hud.get("fight_screen", {}))
	add_child(fs)
	fs.open_fight(f, "Practice fight")
	# Default Tier 2 patterns cover both status/effect_<slug>.png and effects/<slug>.png
	assert_true(fs._effect_icon_patterns.has("res://assets/icons/status/effect_%s.png"))
	assert_true(fs._effect_icon_patterns.has("res://assets/icons/effects/%s.png"))
	# Tier 3: Seed Sow falls back to parent art icon (art_seed_of_spring.png) and renders as 32x32 icon tile, not a wide pill
	var seed_chip: Dictionary = fs._effect_chip("B", "seed-sow", 2, null)
	assert_true(seed_chip.icon != null, "seed-sow resolves parent art_icon via Tier 3")
	assert_eq((seed_chip.icon as Texture2D).resource_path, "res://assets/icons/arts/art_seed_of_spring.png")
	fs._skip()
	var status_flow: Control = fs._cols["B"].status
	assert_eq(status_flow.get_child_count(), 1)
	var fc: FightChip = status_flow.get_child(0) as FightChip
	assert_true(fc.icon != null, "rendered FightChip for Seed Sow 2 carries painted icon")
	assert_eq(fc.count, "2")
	assert_eq(fc.custom_minimum_size, Vector2(32, 48), "iconed Seed Sow chip renders as 32x48 icon+below-count tile instead of text-only pill")
	# Tier 1: ui_hud.json fight_screen.effect_icons override beats Tier 3 art_icon
	var garden_chip: Dictionary = fs._effect_chip("B", "eff:Spirit Garden", 1, null)
	assert_true(garden_chip.icon != null)
	assert_true((garden_chip.icon as Texture2D).resource_path.ends_with("status/counter_seed.png"),
		"Tier 1 effect_icons override takes precedence over art_icon")
	# Tier 2: auto-probe effect_<slug>.png via FileAccess.file_exists fallback beats Tier 3 art_icon
	var tmp_dir: String = make_tmp_dir("w7a_effect_probe")
	var tmp_path := tmp_dir + "/effect_custom_bloom.png"
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(Color("#22B07A"))
	assert_eq(img.save_png(ProjectSettings.globalize_path(tmp_path)), OK)
	fs._effect_icon_cache.clear()
	fs._effect_icon_patterns = [tmp_dir + "/effect_%s.png", "res://assets/icons/effects/%s.png"]
	var probed_chip: Dictionary = fs._effect_chip("B", "custom-bloom", 3, null)
	assert_true(probed_chip.icon is ImageTexture, "Tier 2 auto-probe loads unimported effect_<slug>.png via FileAccess fallback")
	assert_true(fs._effect_icon_cache.size() >= 1, "resolved effect icon is cached")


func test_modal_open_check_gates_fight_screen_hotkeys() -> void:
	var f := {"winner": "B", "ending": "knockout", "seconds": 3.0,
		"a": {"name": "Vô Danh", "realm": "Luyện Khí", "roots": "Kim", "arts": [], "effect_info": {}},
		"b": {"name": "Khâu Phục Linh", "realm": "Trúc Cơ", "roots": "Mộc", "arts": [], "effect_info": {}},
		"rows": [
			_row("pulse", 0, "A", "", [100.0, 50.0]),
			_row("pulse", 0, "B", "", [200.0, 80.0]),
			_row("down", 3000, "A", "", []),
		]}
	var fs: FightScreen = auto_free(FightScreen.new())
	add_child(fs)
	fs.open_fight(f, "Practice fight")
	var modal_open: Array[bool] = [true]
	fs.modal_open_check = func() -> bool: return modal_open[0]
	var settings_calls: Array[int] = [0]
	fs.settings_requested.connect(func(): settings_calls[0] += 1)
	for code in [KEY_SPACE, KEY_S, KEY_2, KEY_PERIOD, KEY_ESCAPE]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.pressed = true
		fs._input(ev)
	assert_false(fs._playing, "Space ignored while modal is open")
	assert_eq(fs._t, 0.0, "S and . ignored while modal is open")
	assert_eq(fs._speed, 1.0, "speed hotkeys ignored while modal is open")
	assert_eq(settings_calls[0], 0, "Esc ignored while modal is open")
	assert_true(fs.visible, "FightScreen stays open while modal gates input")
	modal_open[0] = false
	var ev_space := InputEventKey.new()
	ev_space.physical_keycode = KEY_SPACE
	ev_space.pressed = true
	fs._input(ev_space)
	assert_true(fs._playing, "Space toggles playback once modal closes")
	var ev_skip := InputEventKey.new()
	ev_skip.physical_keycode = KEY_S
	ev_skip.pressed = true
	fs._input(ev_skip)
	assert_true(fs.ended(), "S skips to result once modal closes")


func test_effect_slug_handles_apostrophes_and_all_mapped_effect_icons_exist() -> void:
	assert_eq(FightScreen._effect_slug("The Empty Mountain's Answer"), "the_empty_mountain_s_answer")
	assert_eq(FightScreen._effect_slug("eff:The Empty Mountain's Answer"), "the_empty_mountain_s_answer")
	assert_eq(FightScreen._effect_slug("Grave-Silk Shroud"), "grave_silk_shroud")
	assert_eq(FightScreen._effect_slug("  --Foo''s  Bar! "), "foo_s_bar")
	var gd: GameData = game_data()
	var eff_icons: Dictionary = gd.file("ui_hud").get("fight_screen", {}).get("effect_icons", {})
	assert_eq(str(eff_icons.get("The Empty Mountain's Answer", "")), "status/effect_the_empty_mountain_s_answer.png")
	for k in eff_icons:
		if str(k).begins_with("_"):
			continue
		var rel: String = str(eff_icons[k])
		var full: String = "res://assets/icons/" + rel
		assert_true(ResourceLoader.exists(full) or FileAccess.file_exists(full), "effect icon exists for %s -> %s" % [k, rel])


func test_nbsp_wrapping_guards_and_no_raw_emojis_in_fight_screen_and_linh_can() -> void:
	var gd: GameData = game_data()
	var lc := LinhCan.new()
	lc.elements = {"hoa": 40.0, "moc": 25.0}
	for def in gd.variant_defs():
		if str(def.get("origin", "")) == "innate":
			lc.variants[str(def.id)] = 55.0
			break
	var desc: String = lc.describe(gd)
	assert_true(desc.contains("\u00a040"), "LinhCan.describe binds element label and purity with NBSP: %s" % desc)
	assert_true(desc.contains("\u00a025"), "LinhCan.describe binds second element and purity with NBSP: %s" % desc)
	if lc.n_eff(gd) != lc.base_count():
		assert_true(desc.contains("(counts as\u00a0%d)" % lc.n_eff(gd)), "counts as binds number with NBSP: %s" % desc)
	var f := {"winner": "A", "ending": "knockout", "seconds": 3.0,
		"a": {"name": "Vô Danh", "realm": "Luyện Khí", "roots": desc,
			"arts": [{"id": "cut", "name": "Cleaving Cut", "cd": 2.0, "cost": 10.0, "pool": "qi", "element": "metal", "dtype": "phys"}],
			"effect_info": {}},
		"b": {"name": "Khâu Phục Linh", "realm": "Trúc Cơ", "roots": "Mộc\u00a050", "arts": [], "effect_info": {}},
		"rows": [
			_row("pulse", 0, "A", "", [100.0, 50.0]),
			_row("pulse", 0, "B", "", [300.0, 80.0]),
			_row("empower", 500, "A", "cut", []),
			_row("art", 1000, "A", "cut", [10.0, 100.0, 40.0]),
			_row("hit", 1000, "A", "cut", [216.0, 216.0, 84.0, 80.0, 100.0, 40.0]),
			_row("down", 2000, "B", "", []),
		]}
	var fs: FightScreen = auto_free(FightScreen.new())
	fs.configure(gd.file("ui_hud").get("fight_screen", {}))
	add_child(fs)
	fs.open_fight(f, "Practice fight")
	assert_false(fs._clock.text.contains("⏱"), "clock removes raw stopwatch emoji")
	assert_true(fs._clock.text.contains("\u00a0s"), "clock binds unit with NBSP: %s" % fs._clock.text)
	fs._seek(600.0)
	var art_tip: Dictionary = fs._art_tip("A", 0)
	var tip_joined: String = "\n".join(PackedStringArray(art_tip.lines))
	assert_true(tip_joined.contains("Empowered for its next firing"), tip_joined)
	assert_false(tip_joined.contains("⚡"), "art tooltip removes raw lightning emoji")
	fs._skip()
	var lines: PackedStringArray = []
	for i in fs.log_view().line_ids().size():
		lines.append(fs.log_view().line_text(i))
	var joined: String = "\n".join(lines)
	assert_true(joined.contains("◆ empowered"), "empower log line uses crisp diamond symbol: %s" % joined)
	assert_false(joined.contains("⚡"), "log has no raw lightning emoji")
	assert_true(joined.contains("Cleaving Cut:\u00a0216"), "art summary line binds trailing damage with NBSP: %s" % joined)
	var src: String = FileAccess.get_file_as_string("res://src/ui/fight/fight_screen.gd")
	assert_false(src.contains("⏱"), "fight_screen.gd contains no stopwatch emoji")
	assert_false(src.contains("⚡"), "fight_screen.gd contains no lightning emoji")


func test_colourblind_mode_and_linh_luc_bar_contrast_on_fight_screen() -> void:
	var gd: GameData = game_data()
	var fcfg: Dictionary = gd.file("ui_hud").get("fight_screen", {})
	assert_eq(str(fcfg.get("bar_colors", {}).get("qi", "")), "#1F5498", "ui_hud.json qi fill uses deep rich azure #1F5498")
	var f := {"winner": "B", "ending": "knockout", "seconds": 2.0,
		"a": {"name": "Vô Danh", "realm": "Luyện Khí", "roots": "Kim", "arts": [], "shields": [{"size": 50.0, "body": false}],
			"diagram": {"name": "Long Serpent Line", "name_vi": "Trường Xà Trận", "idea": "Line", "share": 1.0,
				"nodes": [
					{"n": 1, "polarity": "+", "words": "benefit", "pos": [0.0, 0.0], "open": true, "unlock": 1, "icon": ""},
					{"n": 2, "polarity": "-", "words": "drawback", "pos": [1.0, 0.0], "open": true, "unlock": 1, "icon": ""},
				], "links": [], "figure": []},
			"effect_info": {}},
		"b": {"name": "Khâu Phục Linh", "realm": "Trúc Cơ", "roots": "Mộc", "arts": [], "effect_info": {}},
		"rows": [
			_row("pulse", 0, "A", "", [100.0, 340.0]),
			_row("pulse", 0, "B", "", [200.0, 80.0]),
			_row("stacks", 500, "A", "wood", [2.0, 3000.0, 1.0], "A"),
			_row("stacks", 500, "B", "fire", [3.0, 3000.0, 0.0], "A"),
		]}
	var fs: FightScreen = auto_free(FightScreen.new())
	fs.configure(fcfg)
	add_child(fs)
	fs.open_fight(f, "Practice fight")
	fs._seek(600.0)
	var qi_bar: FightStatBar = fs._cols["A"].qi
	assert_eq(qi_bar.fill.to_html(false), Color("#1F5498").to_html(false), "Linh lực bar uses #1F5498 azure fill")
	assert_true(fs._cols["A"].get("board") is FormationBoard, "side A has a FormationBoard")
	assert_true(fs._cols["A"].get("board_cb_overlay") is Control, "side A has a FormationCbOverlay child")
	assert_eq(fs._formation_polarity_color("+"), FormationBoard.POL["+"], "default + node uses standard FormationBoard green")
	fs.set_colourblind(true)
	assert_true(fs.is_colourblind())
	assert_eq((fs._cols["A"].hp as FightStatBar).fill, FightScreen.CB_DEBUFF, "CB health bar switches to Okabe-Ito vermilion")
	assert_eq((fs._cols["A"].ward as FightStatBar).fill, FightScreen.CB_WARD, "CB ward bar uses sky-blue")
	assert_eq(fs._formation_polarity_color("+"), FightScreen.CB_BUFF, "CB + formation node shifts to Okabe-Ito sky-blue #2B7BBA")
	assert_eq(fs._formation_polarity_color("-"), FightScreen.CB_DEBUFF, "CB - formation node shifts to Okabe-Ito vermilion #D55E00")
	await get_tree().process_frame
	assert_eq((fs._cols["A"].buffs_title as Label).text, "BUFFS ↑", "CB buffs band adds explicit ↑ marker")
	assert_eq((fs._cols["A"].debuffs_title as Label).text, "DEBUFFS ↓", "CB debuffs band adds explicit ↓ marker")
	var bsb: StyleBoxFlat = (fs._cols["A"].buffs_rim as PanelContainer).get_theme_stylebox(&"panel") as StyleBoxFlat
	var dsb: StyleBoxFlat = (fs._cols["A"].debuffs_rim as PanelContainer).get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_eq(bsb.border_color, FightScreen.CB_BUFF, "CB buffs band border uses #2B7BBA sky-blue")
	assert_eq(dsb.border_color, FightScreen.CB_DEBUFF, "CB debuffs band border uses #D55E00 vermilion")
	var hit_cb: Dictionary = fs._callout_spec({"target": "A", "sum": 120.0, "t": 600.0, "big": 120.0, "row": _row("hit", 600, "B"), "hit": true}, 1.0)
	var blk_cb: Dictionary = fs._callout_spec({"target": "B", "sum": 0.0, "t": 600.0, "big": 0.0, "row": _row("hit", 600, "A"), "hit": true}, 1.0)
	assert_eq((hit_cb.border_color as Color).to_html(false), FightScreen.CB_DEBUFF.to_html(false))
	assert_eq((blk_cb.border_color as Color).to_html(false), FightScreen.CB_BUFF.to_html(false))
	fs.set_colourblind(false)
	assert_false(fs.is_colourblind())
	assert_eq(fs._formation_polarity_color("+"), FormationBoard.POL["+"], "disabling CB restores standard + formation node colour")
	assert_eq((fs._cols["A"].buffs_title as Label).text, "BUFFS", "disabling CB restores standard BUFFS header")
	assert_eq((fs._cols["A"].debuffs_title as Label).text, "DEBUFFS", "disabling CB restores standard DEBUFFS header")


func test_formation_diagram_toggle_switches_between_compact_diagram_and_box_section() -> void:
	var gd: GameData = game_data()
	var fcfg: Dictionary = gd.file("ui_hud").get("fight_screen", {})
	var f := {"winner": "B", "ending": "knockout", "seconds": 3.0,
		"a": {"name": "Vô Danh", "realm": "Luyện Khí", "roots": "Kim",
			"arts": [{"id": "cut", "name": "Cleaving Cut", "cd": 2.0, "cost": 10.0, "pool": "qi", "element": "metal", "dtype": "phys"}],
			"diagram": {"name": "Long Serpent Line", "name_vi": "Trường Xà Trận", "idea": "Line", "share": 1.0,
				"nodes": [{"n": 1, "polarity": "+", "words": "benefit", "pos": [0.0, 0.0], "open": true, "unlock": 1, "slot": 0, "icon": ""}],
				"links": [], "figure": []},
			"effect_info": {}},
		"b": {"name": "Khâu Phục Linh", "realm": "Trúc Cơ", "roots": "Mộc", "arts": [], "effect_info": {}},
		"rows": [
			_row("pulse", 0, "A", "", [100.0, 340.0]),
			_row("pulse", 0, "B", "", [200.0, 80.0]),
			_row("down", 2000, "B", "", []),
		]}
	var fs: FightScreen = auto_free(FightScreen.new())
	fs.configure(fcfg)
	fs.set_anchors_preset(Control.PRESET_TOP_LEFT)
	fs.size = Vector2(1920, 1080)
	add_child(fs)
	fs.open_fight(f, "Practice fight")
	fs._seek(600.0)
	assert_true(fs.is_showing_formation_diagram(), "diagram view enabled by default")
	var board: FormationBoard = fs._cols["A"].get("board") as FormationBoard
	assert_true(board != null, "generous FormationBoard shown by default")
	assert_true(board.node_px >= 28.0, "generous node radius >= 28 px at 1080p (got %.1f)" % board.node_px)
	assert_eq(board.size_flags_vertical, Control.SIZE_EXPAND_FILL, "FormationBoard expands vertically to command column center")
	assert_true(board.custom_minimum_size.y <= 160.0, "diagram board min height stays <= 160 px (got %.1f)" % board.custom_minimum_size.y)
	assert_eq((fs.art_slots("A")[0] as FightSlot).frame, "node", "art slot renders on circular node in diagram mode")
	var emitted: Array = []
	fs.formation_diagram_toggled.connect(func(shown: bool): emitted.append(shown))
	fs.diagram_toggle_button().set_pressed(false)
	assert_eq(emitted, [false], "header toggle emits formation_diagram_toggled(false)")
	assert_false(fs.is_showing_formation_diagram(), "diagram view toggled off")
	assert_near(fs._t, 600.0, 0.01, "toggling diagram off preserves playback time")
	assert_true(fs._cols["A"].get("board") == null, "FormationBoard removed in classic boxes mode")
	var sec_a: PanelContainer = fs._cols["A"].get("arts_section") as PanelContainer
	assert_true(sec_a != null and sec_a.name == "CombatArtsSection", "classic mode builds CombatArtsSection band")
	assert_eq(fs.art_slots("A").size(), 1, "side A keeps 1 art slot")
	var box_slot: FightSlot = fs.art_slots("A")[0] as FightSlot
	assert_eq(box_slot.frame, "art", "classic mode renders square 'art' FightSlot")
	assert_eq(box_slot.custom_minimum_size, Vector2(48, 48), "classic mode slot uses configured 48x48 box size")
	fs.set_show_formation_diagram(true)
	assert_true(fs.is_showing_formation_diagram(), "programmatic toggle restores diagram mode")
	assert_near(fs._t, 600.0, 0.01, "toggling diagram back on preserves playback time")
	assert_true(fs._cols["A"].get("board") is FormationBoard, "restoring diagram mode rebuilds FormationBoard")
	assert_eq((fs.art_slots("A")[0] as FightSlot).frame, "node", "restored slot uses circular node frame again")


func test_fight_slot_full_brightness_no_dark_veils_and_linear_filter() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/ui/fight/fight_slot.gd")
	assert_false(src.contains("Color(0, 0, 0, 0.62)"), "box mode must not draw 62% black cooldown veil over art")
	assert_false(src.contains("Color(0.05, 0.05, 0.1, 0.55)"), "box mode must not draw 55% dark unaffordable veil over art")
	assert_false(src.contains("Color(0.05, 0.05, 0.1, 0.5)"), "node mode must not draw 50% dark unaffordable veil over art")
	assert_false(src.contains("0.5 * (1.0 - clampf(charge"), "node mode must not draw black cooldown veil circle over art")
	var slot: FightSlot = auto_free(FightSlot.new())
	assert_eq(slot.texture_filter, CanvasItem.TEXTURE_FILTER_LINEAR, "FightSlot uses crisp TEXTURE_FILTER_LINEAR sampling")
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color("#E6A040"))
	slot.icon = ImageTexture.create_from_image(img)
	slot.set_px(56)
	add_child(slot)
	for frm in ["node", "art"]:
		slot.frame = frm
		for st_cfg in [[0.45, true], [1.0, true], [0.7, false], [1.0, false]]:
			slot.charge = float(st_cfg[0])
			slot.affordable = bool(st_cfg[1])
			slot.queue_redraw()
			await get_tree().process_frame
	assert_true(is_instance_valid(slot) and not slot.is_queued_for_deletion(), "FightSlot stays valid after drawing all states")
	assert_eq(slot.frame, "art", "FightSlot retains final frame mode")
	assert_false(slot.affordable, "FightSlot retains final affordability state")


func test_fight_screen_compact_lower_trays_and_empty_none_labels_outside_flow() -> void:
	var gd: GameData = game_data()
	var fcfg: Dictionary = gd.file("ui_hud").get("fight_screen", {})
	var f := {"winner": "A", "ending": "knockout", "seconds": 3.0,
		"a": {"name": "Vô Danh", "realm": "Luyện Khí", "roots": "Kim",
			"arts": [{"id": "cut", "name": "Cleaving Cut", "cd": 2.0, "cost": 10.0, "pool": "qi", "element": "metal", "dtype": "phys"}],
			"diagram": {"name": "Long Serpent Line", "name_vi": "Trường Xà Trận", "idea": "Line", "share": 1.0,
				"nodes": [{"n": 1, "polarity": "+", "words": "benefit", "pos": [0.0, 0.0], "open": true, "unlock": 1, "slot": 0, "icon": ""}],
				"links": [], "figure": []},
			"effect_info": {}},
		"b": {"name": "Khâu Phục Linh", "realm": "Trúc Cơ", "roots": "Mộc", "arts": [], "effect_info": {}},
		"rows": [
			_row("pulse", 0, "A", "", [100.0, 50.0]),
			_row("pulse", 0, "B", "", [200.0, 80.0]),
			_row("stacks", 500, "A", "wood", [2.0, 3000.0, 1.0], "A"),
		]}
	var fs: FightScreen = auto_free(FightScreen.new())
	fs.configure(fcfg)
	fs.set_anchors_preset(Control.PRESET_TOP_LEFT)
	fs.size = Vector2(1920, 1080)
	add_child(fs)
	fs.open_fight(f, "Practice fight")
	var col_a: Dictionary = fs._cols["A"]
	assert_eq((col_a.board as Control).size_flags_vertical, Control.SIZE_EXPAND_FILL, "FormationBoard expands vertically")
	for pair_key in ["pair1", "pair2", "pair3"]:
		var pair_c: Control = col_a[pair_key] as Control
		assert_true(pair_c != null, "%s exists" % pair_key)
		assert_eq(pair_c.size_flags_vertical, Control.SIZE_FILL, "%s stays compact (no SIZE_EXPAND_FILL)" % pair_key)
	for tray_key in ["buffs", "debuffs", "status"]:
		var flow: Control = col_a[tray_key] as Control
		assert_eq(flow.get_child_count(), 0, "empty %s HFlowContainer has 0 children" % tray_key)
		var empty_lbl: Label = flow.get_meta(&"empty_lbl", null) as Label
		assert_true(empty_lbl != null and empty_lbl.visible, "empty %s shows muted 'none' label outside flow" % tray_key)
		assert_true(empty_lbl.get_parent() != flow, "'none' label is NOT a child of HFlowContainer")
	fs._seek(600.0)
	assert_eq((col_a.buffs as Control).get_child_count(), 1, "buffs flow populates when stack arrives")
	assert_false(((col_a.buffs as Control).get_meta(&"empty_lbl") as Label).visible, "'none' hides once buffs appear")


func test_fight_log_view_two_column_rich_text_preserves_plain_line_text() -> void:
	var lv: FightLogView = auto_free(FightLogView.new())
	add_child(lv)
	lv.set_lines([
		{
			"id": "result",
			"text": "Knockout at 3.7 s: you won.",
			"color": Color("#84191B"),
			"time": "",
			"bbcode": "[b][color=#7A1618]Knockout at 3.7 s: you won.[/color][/b]",
			"side_accent": Color("#84191B"),
			"is_result": true,
		},
		{
			"id": "s:1",
			"text": "▸   1.0  Vô Danh ◈ Cleaving Cut:\u00a0216",
			"color": Color("#284177"),
			"time": "1.0",
			"bbcode": "[color=#7A6B58]▸ [/color][color=#284177]Vô Danh[/color] ◈ [b][color=#1E1710]Cleaving Cut[/color][/b]:\u00a0[b][color=#8C2318]216[/color][/b]",
			"side_accent": Color("#284177"),
		},
		{
			"id": "legacy",
			"text": "Plain legacy line",
			"color": Color("#2B2118"),
		},
	])
	await get_tree().process_frame
	assert_eq(lv.line_ids(), PackedStringArray(["result", "s:1", "legacy"]))
	assert_eq(lv.line_text(0), "Knockout at 3.7 s: you won.", "result plain line_text preserved")
	assert_eq(lv.line_text(1), "▸   1.0  Vô Danh ◈ Cleaving Cut:\u00a0216", "rich entry plain line_text preserved")
	assert_eq(lv.line_text(2), "Plain legacy line", "legacy plain dict still works")
	var r1: Dictionary = lv._rows[1]
	assert_eq((r1.time_lbl as Label).text, "1.0", "left column displays tabular timestamp")
	assert_true((r1.bar as ColorRect).visible and (r1.bar as ColorRect).color == Color("#284177"), "2 px side accent stripe matches Side A")
	assert_true((r1.rtl as RichTextLabel).bbcode_enabled, "right column renders rich BBCode")
	var r0: Dictionary = lv._rows[0]
	assert_false((r0.time_lbl as Label).visible, "result callout hides timestamp column")
	assert_true((r0.bar as ColorRect).visible and (r0.bar as ColorRect).custom_minimum_size.x == 3.0, "result callout uses 3 px crimson accent bar")


func test_p0_p1_ux_polish_regressions_pip_zorder_focus_targets_zero_shift_down_and_speeds() -> void:
	var gd: GameData = game_data()
	var hud: Dictionary = gd.file("ui_hud")
	var built: Dictionary = RosewoodTheme.build(hud.get("theme", {}))
	var comps: Array = []
	for ci in 5:
		comps.append({"id": "c_%d" % ci, "name": "Beast %d" % ci, "kind": "beast", "dtype": "phys", "interval": 2.0, "dmg": 10.0})
	var f := {"winner": "B", "ending": "knockout", "seconds": 3.0,
		"a": {"name": "Vô Danh", "realm": "Luyện Khí", "roots": "Kim", "companions": comps,
			"arts": [{"id": "cut", "name": "Cleaving Cut", "cd": 2.0, "cost": 10.0, "pool": "qi", "element": "metal", "dtype": "phys"}],
			"diagram": {"name": "Long Serpent Line", "name_vi": "Trường Xà Trận", "idea": "Line", "share": 1.0,
				"nodes": [
					{"n": 1, "polarity": "+", "words": "empty benefit", "pos": [0.0, 0.0], "open": true, "unlock": 1, "icon": ""},
					{"n": 2, "polarity": "+", "words": "occupied benefit", "pos": [1.0, 0.0], "open": true, "unlock": 1, "slot": 0, "icon": ""},
					{"n": 3, "polarity": "-", "words": "locked", "pos": [2.0, 0.0], "open": false, "unlock": 2, "icon": ""},
				], "links": [], "figure": []},
			"effect_info": {}},
		"b": {"name": "Khâu Phục Linh", "realm": "Trúc Cơ", "roots": "Mộc", "arts": [], "companions": comps, "effect_info": {}},
		"rows": [
			_row("pulse", 0, "A", "", [100.0, 50.0]),
			_row("pulse", 0, "B", "", [200.0, 80.0]),
			_row("down", 2000, "A", "", []),
		]}
	var fs: FightScreen = auto_free(FightScreen.new())
	fs.set_anchors_preset(Control.PRESET_TOP_LEFT)
	fs.apply_theme(built.theme, "", "")
	fs.configure(hud.get("fight_screen", {}))
	fs.size = Vector2(1920, 1080)
	add_child(fs)
	fs.open_fight(f, "Practice fight")
	await get_tree().process_frame
	await get_tree().process_frame

	# P0-1: FormationBoard _pip_overlay & FormationCbOverlay stay strictly above attached FightSlot; dark rosewood ink #120A07
	var board: FormationBoard = fs._cols["A"].board as FormationBoard
	var slot_a: FightSlot = fs.art_slots("A")[0] as FightSlot
	var cb_ov: Control = fs._cols["A"].board_cb_overlay as Control
	assert_eq(FormationBoard.PIP_INK, Color("#120A07"), "polarity pip glyph uses dark rosewood #120A07 ink")
	assert_true(board._pip_overlay.get_index() > slot_a.get_index(), "PipOverlay renders strictly above attached FightSlot")
	assert_true(cb_ov.get_index() > slot_a.get_index(), "FormationCbOverlay renders strictly above attached FightSlot")

	# P0-3: Focus rings preserved & duplicate Tab stop removed on occupied formation node
	assert_false(fs.diagram_toggle_button().has_theme_stylebox_override(&"focus"), "DiagramToggle inherits RosewoodTheme double focus ring")
	assert_eq(board.node_button(2).focus_mode, Control.FOCUS_NONE, "occupied node button drops Tab focus so FightSlot is single Tab stop")
	assert_eq(board.node_button(1).focus_mode, Control.FOCUS_ALL, "empty node button remains keyboard focusable")
	fs.open_fight_prep({
		"situation": "foreseen", "has_slotted_shield_ward": true, "realm_index": 2, "held_prep": [],
		"slotted_phu_bao": {"name": "Seal", "tier": 2, "charges": 2, "max_charges": 3},
	})
	var latch_btn: Button = fs.find_child("PhuBaoSafetyLatchBtn", true, false) as Button
	assert_true(latch_btn != null and not latch_btn.has_theme_stylebox_override(&"focus"), "PhuBaoSafetyLatchBtn inherits RosewoodTheme double focus ring")
	fs.close_fight_prep()
	fs.log_view().grab_focus()
	assert_eq(fs.log_view().selected_id(), "", "unselected log view can receive keyboard focus")
	fs.log_view().queue_redraw()

	# P0-4: >= 32 px hit targets on interactive controls and fallback FightChip
	assert_true(fs.diagram_toggle_button().custom_minimum_size.y >= 32.0, "DiagramToggle height >= 32 px")
	for k in ["summary", "full", "A", "B", "damage", "arts", "stacks", "status", "feeds", "qi"]:
		assert_true(fs.log_button(k).custom_minimum_size.y >= 32.0, "log button %s height >= 32 px" % k)
	var ov_chip: Control = fs.companion_overflow_chip("A")
	assert_true(ov_chip != null and ov_chip.custom_minimum_size.x >= 32.0 and ov_chip.custom_minimum_size.y >= 32.0, "CompanionOverflow >= 32x32 px")
	var fb_chip: FightChip = auto_free(FightChip.new())
	fb_chip.short = "PB Windup"
	fb_chip.count = "1.2s"
	fb_chip.polarity = "debuff"
	fb_chip.colourblind = true
	fb_chip.fit_size(32)
	assert_true(fb_chip.custom_minimum_size.y >= 32.0, "fallback FightChip pill height >= 32 px")

	# P1-1: Zero vertical shift when DOWN pill appears at fight end
	var y_before: float = (fs._cols["A"].pair1 as Control).global_position.y
	fs._skip()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true((fs._cols["A"].down_pill as Control).visible, "DOWN pill is visible at fight end")
	assert_near((fs._cols["A"].pair1 as Control).global_position.y, y_before, 0.5, "Left TrayPair1 shifts 0 px when DOWN appears")
	assert_near((fs._cols["A"].pair1 as Control).global_position.y, (fs._cols["B"].pair1 as Control).global_position.y, 0.5, "Left and Right TrayPair1 remain aligned at fight end")

	# P1-6: ClassicModeSpacer sits above LowerTrays in Diagram: Off mode
	fs.set_show_formation_diagram(false)
	await get_tree().process_frame
	var col_box: VBoxContainer = fs._cols["A"].box as VBoxContainer
	var spacer: Control = col_box.find_child("ClassicModeSpacer", false, false) as Control
	var lower: Control = col_box.find_child("LowerTrays", false, false) as Control
	assert_true(spacer != null and lower != null and spacer.get_index() < lower.get_index(), "ClassicModeSpacer sits above LowerTrays in Diagram: Off")

	# P2-1: Speed buttons track active pressed state on click and hotkeys (0.5x, 1x default, 2x, 4x)
	assert_true(fs._speed_buttons[1].button_pressed, "1x speed active by default")
	assert_false(fs._speed_buttons[0].button_pressed, "0.5x speed inactive initially")
	assert_false(fs._speed_buttons[2].button_pressed, "2x speed inactive initially")
	var ev1 := InputEventKey.new()
	ev1.physical_keycode = KEY_1
	ev1.pressed = true
	fs._input(ev1)
	assert_true(fs._speed_buttons[0].button_pressed and not fs._speed_buttons[1].button_pressed, "KEY_1 highlights 0.5x speed button")
	var ev3 := InputEventKey.new()
	ev3.physical_keycode = KEY_3
	ev3.pressed = true
	fs._input(ev3)
	assert_true(fs._speed_buttons[2].button_pressed and not fs._speed_buttons[0].button_pressed, "KEY_3 highlights 2x speed button")


func test_p2_4_5_6_node_scale_crisp_pipe_dash_key_l_chip_focus_and_node_talisman_draw() -> void:
	var gd: GameData = game_data()
	var hud: Dictionary = gd.file("ui_hud")
	var built: Dictionary = RosewoodTheme.build(hud.get("theme", {}))
	var f := {"winner": "B", "ending": "knockout", "seconds": 3.0,
		"a": {"name": "Vô Danh", "realm": "Luyện Khí", "roots": "Kim",
			"arts": [{"id": "cut", "name": "Cleaving Cut", "cd": 2.0, "cost": 10.0, "pool": "qi", "element": "metal", "dtype": "phys"}],
			"diagram": {"name": "Long Serpent Line", "name_vi": "Trường Xà Trận", "idea": "Line", "share": 1.0,
				"nodes": [{"n": 1, "polarity": "+", "words": "benefit", "pos": [0.0, 0.0], "open": true, "unlock": 1, "slot": 0, "icon": ""}],
				"links": [], "figure": []},
			"effect_info": {}},
		"b": {"name": "Khâu Phục Linh", "realm": "Trúc Cơ", "roots": "Mộc", "arts": [], "effect_info": {}},
		"rows": [
			_row("pulse", 0, "A", "", [100.0, 50.0]),
			_row("pulse", 0, "B", "", [200.0, 80.0]),
			_row("art", 500, "A", "cut", [10.0, 100.0, 40.0]),
			_row("hit", 500, "A", "cut", [30.0, 25.0, 175.0, 80.0, 100.0, 40.0]),
		]}
	var fs: FightScreen = auto_free(FightScreen.new())
	fs.set_anchors_preset(Control.PRESET_TOP_LEFT)
	fs.apply_theme(built.theme, "", "")
	fs.configure(hud.get("fight_screen", {}))
	fs.size = Vector2(1920, 1080)
	add_child(fs)
	fs.open_fight(f, "Practice fight")
	await get_tree().process_frame

	# P2-4: 1080p formation nodes >= 32.0 (34.0 target, ~68 px medallions); 720p stays at 21.0
	var board_1080: FormationBoard = fs._cols["A"].board as FormationBoard
	assert_true(board_1080 != null and board_1080.node_px >= 32.0, "1080p FormationBoard node_px >= 32.0 (got %.1f)" % (board_1080.node_px if board_1080 != null else -1.0))
	assert_near(board_1080.node_px, 34.0, 0.01, "1080p FormationBoard node_px targets 34.0")
	var fs_720: FightScreen = auto_free(FightScreen.new())
	fs_720.set_anchors_preset(Control.PRESET_TOP_LEFT)
	fs_720.configure(hud.get("fight_screen", {}))
	fs_720.size = Vector2(1280, 720)
	add_child(fs_720)
	fs_720.open_fight(f, "Practice fight")
	var board_720: FormationBoard = fs_720._cols["A"].board as FormationBoard
	assert_near(board_720.node_px, 21.0, 0.01, "720p short-screen FormationBoard node_px remains 21.0")

	# P2-6 / D2: KEY_L toggles LogDrawer; KEY_M and Shift+L toggle Summary <-> Full log mode, all gated by modal_open_check
	assert_false(fs.is_log_open(), "LogDrawer starts hidden by default")
	assert_eq(fs._log_mode, "summary", "log starts in summary mode")
	var modal_open: Array[bool] = [true]
	fs.modal_open_check = func() -> bool: return modal_open[0]
	var ev_l := InputEventKey.new()
	ev_l.physical_keycode = KEY_L
	ev_l.pressed = true
	fs._input(ev_l)
	assert_false(fs.is_log_open(), "KEY_L is ignored while modal_open_check returns true")
	var ev_m := InputEventKey.new()
	ev_m.physical_keycode = KEY_M
	ev_m.pressed = true
	fs._input(ev_m)
	assert_eq(fs._log_mode, "summary", "KEY_M is ignored while modal_open_check returns true")
	modal_open[0] = false
	fs._input(ev_l)
	assert_true(fs.is_log_open(), "KEY_L opens LogDrawer")
	fs._input(ev_m)
	assert_eq(fs._log_mode, "full", "KEY_M toggles log from summary to full")
	assert_true(fs.log_button("full").button_pressed and not fs.log_button("summary").button_pressed, "Full mode button pressed after KEY_M")
	# P2-5: Full-mode pipe uses darkened #786A56 instead of #9A8B74
	fs._skip()
	var full_entries: Array = FightLog.full(fs._state.log, fs._log_opts, fs._type_of())
	assert_true(full_entries.size() >= 1, "full mode produces pulse entries")
	var pulse_bb: String = fs._pulse_bbcode(full_entries[0], "")
	assert_true(pulse_bb.contains("[color=#786A56]│[/color]"), "Full-mode pipe uses #786A56 (got %s)" % pulse_bb)
	assert_false(pulse_bb.contains("#9A8B74"), "Full-mode pipe no longer uses low-contrast #9A8B74")
	var ev_shift_l := InputEventKey.new()
	ev_shift_l.physical_keycode = KEY_L
	ev_shift_l.shift_pressed = true
	ev_shift_l.pressed = true
	fs._input(ev_shift_l)
	assert_eq(fs._log_mode, "summary", "Shift+L toggles log back from full to summary")
	assert_true(fs.log_button("summary").button_pressed and not fs.log_button("full").button_pressed, "Summary mode button pressed after Shift+L")
	fs._input(ev_l)
	assert_false(fs.is_log_open(), "second KEY_L closes LogDrawer")

	# P2-5: Empty FightSlot dash color on light parchment strengthens to opaque #5E4316
	var empty_slot: FightSlot = auto_free(FightSlot.new())
	empty_slot.theme = built.theme
	empty_slot.frame = "empty"
	empty_slot.set_px(40)
	add_child(empty_slot)
	var paper_dash: Color = empty_slot._empty_dash_color(Color("#CDBA8E"))
	assert_eq(paper_dash.to_html(false), Color("#5E4316").to_html(false), "empty slot dash on light parchment uses #5E4316")
	assert_near(paper_dash.a, 1.0, 0.01, "empty slot dash on light parchment is solid 1.0 alpha")
	empty_slot.queue_redraw()
	await get_tree().process_frame

	# P2-6: FightChip FOCUS_ALL + focus ring draw smoke
	var chip: FightChip = auto_free(FightChip.new())
	assert_eq(chip.focus_mode, Control.FOCUS_ALL, "FightChip sets FOCUS_ALL in _init()")
	assert_true(chip.focus_entered.is_connected(chip.queue_redraw), "FightChip connects focus_entered to queue_redraw")
	assert_true(chip.focus_exited.is_connected(chip.queue_redraw), "FightChip connects focus_exited to queue_redraw")
	chip.short = "Wood"
	chip.count = "3"
	chip.polarity = "buff"
	chip.fit_size(32)
	add_child(chip)
	chip.grab_focus()
	chip.queue_redraw()
	await get_tree().process_frame
	assert_true(chip.has_focus(), "FightChip holds keyboard focus and draws focus ring cleanly")
	var img_c := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img_c.fill(Color("#5BD66B"))
	chip.icon = ImageTexture.create_from_image(img_c)
	chip.fit_size(32)
	chip.queue_redraw()
	await get_tree().process_frame

	# P2-6: FightSlot._draw_node() talisman_kind / corner_numeral / unarmed / exhausted draw smoke
	var node_slot: FightSlot = auto_free(FightSlot.new())
	node_slot.frame = "node"
	node_slot.set_px(68)
	node_slot.icon = ImageTexture.create_from_image(img_c)
	node_slot.element_hue = Color("#FF7A1A")
	add_child(node_slot)
	for tk in ["kim_cuong", "than_hanh", "phu_bao", "talisman"]:
		node_slot.talisman_kind = tk
		node_slot.unarmed = false
		node_slot.exhausted = false
		node_slot.corner_numeral = "2/3" if tk == "phu_bao" else "×2"
		node_slot.charge = 0.65
		node_slot.queue_redraw()
		await get_tree().process_frame
		node_slot.charge = 1.0
		node_slot.unarmed = true
		node_slot.queue_redraw()
		await get_tree().process_frame
		node_slot.unarmed = false
		node_slot.exhausted = true
		node_slot.queue_redraw()
		await get_tree().process_frame
	node_slot.unarmed = false
	node_slot.exhausted = false
	node_slot.icon = null
	node_slot.talisman_kind = "phu_bao"
	node_slot.corner_numeral = "3/3"
	node_slot.grab_focus()
	node_slot.queue_redraw()
	await get_tree().process_frame
	assert_true(is_instance_valid(node_slot) and not node_slot.is_queued_for_deletion(), "FightSlot stays valid after drawing talisman states")
	assert_eq(node_slot.talisman_kind, "phu_bao", "FightSlot preserves final talisman_kind")
	assert_eq(node_slot.corner_numeral, "3/3", "FightSlot preserves final corner_numeral")


func test_clean_single_row_header_hides_foe_realm_and_binds_live_fighter_dossier_tip() -> void:
	var gd: GameData = game_data()
	var hud: Dictionary = gd.file("ui_hud")
	var built: Dictionary = RosewoodTheme.build(hud.get("theme", {}))
	var f := {"winner": "B", "ending": "knockout", "seconds": 3.0,
		"a": {
			"name": "Vô Danh",
			"realm": "Luyện Khí Hậu kỳ",
			"roots": "Dual root: Kim 72, Hỏa 54",
			"roots_grade": "Dual Root",
			"roots_list": [
				{"id": "kim", "label": "Kim", "purity": 72.0, "variant": false},
				{"id": "hoa", "label": "Hỏa", "purity": 54.0, "variant": false},
			],
			"sect_name": "Thanh Vân Tông",
			"techniques": ["Thanh Vân Kiếm Quyết", "Liệt Hỏa Công"],
			"arts": [],
			"reserved": 0.2,
			"body_shield": 0.15,
			"block": 12.0,
			"evade": 0.08,
			"crit": 0.15,
			"effect_info": {},
			"sheet": {
				"ward_pts": 80.0, "ward_layer": 1.25, "drain": 4.0,
				"resist": {"fire": 18.0}, "soul_res": 5.0,
				"divine_sense": 1.15, "crit_mult": 1.75, "power": "power 142",
			},
		},
		"b": {
			"name": "Khâu Phục Linh",
			"realm": "Trúc Cơ Trung kỳ",
			"roots": "Single root: Mộc 86",
			"roots_grade": "Single Root",
			"roots_list": [{"id": "moc", "label": "Mộc", "purity": 86.0, "variant": false}],
			"sect_name": "",
			"techniques": ["Xuân Mộc Trường Sinh Quyết"],
			"arts": [],
			"effect_info": {},
			"sheet": {"ward_pts": 120.0, "ward_layer": 1.5, "drain": 6.0, "resist": {}, "soul_res": 10.0, "divine_sense": 1.4, "crit_mult": 1.7, "power": "chiến lực 310"},
		},
		"rows": [
			_row("pulse", 0, "A", "", [100.0, 50.0]),
			_row("pulse", 0, "B", "", [200.0, 80.0]),
			_row("hit", 1000, "B", "", [35.0, 35.0, 65.0, 32.0, 200.0, 80.0]),
			_row("down", 2000, "A", "", []),
		]}
	var fs: FightScreen = auto_free(FightScreen.new())
	fs.set_anchors_preset(Control.PRESET_TOP_LEFT)
	fs.apply_theme(built.theme, "", "")
	fs.configure(hud.get("fight_screen", {}))
	fs.size = Vector2(1920, 1080)
	add_child(fs)
	fs.open_fight(f, "Practice fight")
	await get_tree().process_frame

	# Top header hides _foe_realm
	assert_false(fs._foe_realm.visible, "_foe_realm is hidden in the top header strip")
	assert_eq(fs._foe_realm.text, "", "_foe_realm text is cleared")

	# Each Duel Scroll fighter frame has clean single-row PortraitWrap + FighterNameLabel only (no inline rl subtitle)
	for side in ["A", "B"]:
		var col: Dictionary = fs._cols[side]
		var unit_info: VBoxContainer = col.unit_info as VBoxContainer
		var names_box: VBoxContainer = unit_info.find_child("FighterNames", true, false) as VBoxContainer
		assert_true(names_box != null, "side %s has FighterNames container" % side)
		assert_eq(names_box.size_flags_vertical, Control.SIZE_SHRINK_CENTER, "side %s name is vertically centered beside portrait" % side)
		assert_eq(names_box.get_child_count(), 1, "side %s FighterNames has only the fighter name (no inline realm/roots label)" % side)
		var pw: Control = col.get("portrait_wrap") as Control
		assert_true(pw != null, "side %s portrait_wrap stored" % side)
		assert_eq(pw.focus_mode, Control.FOCUS_ALL, "side %s portrait_wrap is keyboard focusable (FOCUS_ALL)" % side)
		var tip_meta: Variant = pw.get_meta(TooltipLayer.META, null)
		assert_true(tip_meta is Callable, "side %s portrait_wrap carries a live Callable tooltip" % side)
		var nm_lbl: Label = col.get("name_lbl") as Label
		assert_true(nm_lbl != null and nm_lbl.get_meta(TooltipLayer.META, null) is Callable, "side %s name label also carries a live Callable tooltip" % side)

	# Live Callable reflects current HP/Qi after seeking, plus roots_list, realm, techniques, and colourblind
	fs._seek(1200.0)
	fs.set_colourblind(true)
	var pw_a: Control = fs._cols["A"].portrait_wrap as Control
	var tip_fn: Callable = pw_a.get_meta(TooltipLayer.META) as Callable
	var tip: Dictionary = tip_fn.call(Vector2.ZERO)
	assert_true(tip.has("fighter_card") and tip.fighter_card is Dictionary, "portrait tip includes fighter_card payload")
	var fc: Dictionary = tip.fighter_card
	assert_near(float(fc.hp_cur), 65.0, 0.01, "live hp_cur updates after seeking to 1.2s")
	assert_near(float(fc.hp_max), 100.0, 0.01, "hp_max matches playback maximum")
	assert_near(float(fc.qi_cur), 32.0, 0.01, "live qi_cur updates after seeking to 1.2s")
	assert_near(float(fc.qi_max), 50.0, 0.01, "qi_max matches playback maximum")
	assert_eq(str(fc.realm), "Luyện Khí Hậu kỳ", "fighter_card carries realm")
	assert_eq(Array(fc.roots_list).size(), 2, "fighter_card carries structured roots_list")
	assert_eq(Array(fc.techniques), ["Thanh Vân Kiếm Quyết", "Liệt Hỏa Công"], "fighter_card carries techniques")
	assert_true(bool(fc.colourblind), "fighter_card reflects live colourblind toggle")
	assert_eq(str(fc.sect_name), "Thanh Vân Tông", "fighter_card carries sect_name")
	# Focus ring redraw smoke on portrait_wrap
	pw_a.grab_focus()
	await get_tree().process_frame
	assert_true(pw_a.has_focus(), "PortraitWrap accepts keyboard focus cleanly")


func test_floating_damage_and_heal_numbers_ease_fade_budget_and_reduced_motion() -> void:
	var gd: GameData = game_data()
	var hud: Dictionary = gd.file("ui_hud")
	var fcfg: Dictionary = hud.get("fight_screen", {})
	assert_eq(int(fcfg.get("float_ms", 0)), 750, "ui_hud.json float_ms synced to 750")
	assert_eq(int(fcfg.get("float_rise_px", 0)), 34, "ui_hud.json float_rise_px synced to 34")
	assert_eq(int(fcfg.get("hp_lag_hold_ms", 0)), 150, "ui_hud.json hp_lag_hold_ms synced to 150")
	assert_eq(int(fcfg.get("hp_lag_drain_ms", 0)), 600, "ui_hud.json hp_lag_drain_ms synced to 600")
	assert_eq(int(fcfg.get("formation_node_px", 0)), 34, "ui_hud.json formation_node_px synced to 34")
	assert_eq(int(fcfg.get("formation_node_px_short", 0)), 21, "ui_hud.json formation_node_px_short synced to 21")
	var f := {"winner": "A", "ending": "knockout", "seconds": 4.0,
		"a": {"name": "Vô Danh", "realm": "Luyện Khí", "roots": "Hỏa",
			"arts": [{"id": "flame_cut", "name": "Flame Cut", "cd": 2.0, "cost": 10.0, "pool": "qi", "element": "fire", "dtype": "fire"}],
			"effect_info": {}},
		"b": {"name": "Khâu Phục Linh", "realm": "Trúc Cơ", "roots": "Mộc", "arts": [], "effect_info": {}},
		"rows": [
			_row("pulse", 0, "A", "", [100.0, 50.0]),
			_row("pulse", 0, "B", "", [200.0, 80.0]),
			_row("art", 1000, "A", "flame_cut", [10.0, 100.0, 40.0]),
			_row("hit", 1000, "A", "flame_cut", [60.0, 48.0, 152.0, 80.0, 100.0, 40.0]),
			{"kind": "heal_restored", "t_ms": 1000, "side": "A", "other": "", "art": "", "hit_kind": "", "values": [22.0], "amount": 22.0},
			_row("hit", 1200, "A", "flame_cut", [40.0, 30.0, 122.0, 80.0, 100.0, 40.0]),
			_row("down", 3000, "B", "", []),
		]}
	var fs: FightScreen = auto_free(FightScreen.new())
	fs.set_anchors_preset(Control.PRESET_TOP_LEFT)
	fs.configure(fcfg)
	fs.size = Vector2(1920, 1080)
	add_child(fs)
	fs.open_fight(f, "Practice fight")
	var ov: Control = fs.find_child("FloatNumOverlay", false, false) as Control
	assert_true(ov != null, "FloatNumOverlay exists inside FightScreen")
	assert_eq(ov.mouse_filter, Control.MOUSE_FILTER_IGNORE, "FloatNumOverlay ignores mouse input")
	assert_false(ov.clip_contents, "FloatNumOverlay does not clip rising numbers")

	# At t = 1000 ms (spawn instant): damage float on B and heal float on A at dy == 0, alpha == 1
	fs._seek(1000.0)
	var items_0: Array[Dictionary] = fs.compute_float_numbers()
	assert_eq(items_0.size(), 2, "spawns both damage float on B and heal float on A at t=1000")
	var dmg_0: Dictionary = items_0.filter(func(x): return not bool(x.is_heal))[0]
	var heal_0: Dictionary = items_0.filter(func(x): return bool(x.is_heal))[0]
	assert_eq(str(dmg_0.side), "B", "damage floats above struck defender B")
	assert_eq(str(dmg_0.text), "−48", "damage float shows minus amount")
	assert_near(float(dmg_0.dy), 0.0, 0.01, "at spawn dy == 0")
	assert_near(float(dmg_0.alpha), 1.0, 0.01, "at spawn alpha == 1")
	assert_true(float(dmg_0.x_frac) >= 0.25 and float(dmg_0.x_frac) <= 0.75, "deterministic x_frac inside 25%..75%")
	assert_eq(str(heal_0.side), "A", "heal floats above healed side A")
	assert_eq(str(heal_0.text), "+22", "heal float shows plus amount")
	assert_eq((heal_0.color as Color).to_html(false), Color("#5EE37B").to_html(false), "heal float uses #5EE37B")

	# Mid-rise at t = 1375 ms (p = 0.5 for t=1000 event): ease-out rise = -34 * 0.75 = -25.5 px, deterministic x_frac unchanged
	fs._seek(1375.0)
	var items_mid: Array[Dictionary] = fs.compute_float_numbers()
	var dmg_mid: Dictionary = items_mid.filter(func(x): return not bool(x.is_heal) and is_equal_approx(float(x.event_t), 1000.0))[0]
	assert_near(float(dmg_mid.dy), -34.0 * 0.75, 0.05, "mid-rise follows quadratic ease-out (-25.5 px at p=0.5)")
	assert_true(float(dmg_mid.alpha) < 1.0 and float(dmg_mid.alpha) > 0.2, "opacity fades smoothly mid-flight")
	assert_near(float(dmg_mid.x_frac), float(dmg_0.x_frac), 1e-6, "horizontal offset is deterministic across seeks")

	# Reduced motion: dy == 0.0
	fs.set_reduced_motion(true)
	var items_rm: Array[Dictionary] = fs.compute_float_numbers()
	for it in items_rm:
		assert_near(float(it.dy), 0.0, 1e-6, "reduced motion suppresses vertical rise (dy == 0)")
	fs.set_reduced_motion(false)

	# Speed >= 4x budgets 1 damage float per side per second
	fs._set_speed(4.0)
	var items_4x: Array[Dictionary] = fs.compute_float_numbers().filter(func(x): return not bool(x.is_heal) and str(x.side) == "B")
	assert_eq(items_4x.size(), 1, "at 4x speed two hits in same second budget into 1 damage float for B")
	assert_eq(str(items_4x[0].text), "−78", "budgeted 4x float sums both hits (48 + 30 = 78)")

	# Colourblind mode switches heal to Okabe-Ito sky-blue #56B4E9
	fs.set_colourblind(true)
	var heal_cb: Dictionary = fs.compute_float_numbers().filter(func(x): return bool(x.is_heal))[0]
	assert_eq((heal_cb.color as Color).to_html(false), FightScreen.CB_WARD.to_html(false), "CB heal float uses #56B4E9")

	# After float_ms (t = 2100 ms), old floats expire
	fs._seek(2100.0)
	assert_eq(fs.compute_float_numbers().size(), 0, "floats expire cleanly after float_ms")


func test_fight_stat_bar_hp_lag_hold_drain_snap_and_mirror() -> void:
	var bar: FightStatBar = auto_free(FightStatBar.new())
	bar.title = "Health"
	bar.lag_enabled = true
	bar.lag_hold_sec = 0.15
	bar.lag_drain_sec = 0.60
	bar.size = Vector2(240, 24)
	add_child(bar)

	# Initial reading snaps lag_value immediately
	bar.set_reading(100.0, 100.0)
	assert_near(bar.lag_value, 100.0, 0.01, "initial set_reading snaps lag_value")

	# Drop HP: lag_value stays held at 100 during 0.15s hold window
	bar.set_reading(60.0, 100.0)
	assert_near(bar.lag_value, 100.0, 0.01, "lag_value stays at prior level immediately after damage")
	bar.step_lag(0.10, false)
	assert_near(bar.lag_value, 100.0, 0.01, "lag_value holds steady while inside lag_hold_sec (0.10 < 0.15)")

	# Advance past hold (0.05s left) + 0.30s into 0.60s drain (p = 0.5 -> ease_out = 0.75 -> 100 - 40*0.75 = 70)
	bar.step_lag(0.35, false)
	assert_near(bar.lag_value, 70.0, 0.1, "lag_value drains with ease-out curve after hold")

	# Complete drain
	bar.step_lag(0.40, false)
	assert_near(bar.lag_value, 60.0, 0.01, "lag_value finishes draining to current HP")

	# Second hit + heal immediately snaps lag up
	bar.set_reading(30.0, 100.0)
	assert_near(bar.lag_value, 60.0, 0.01, "second drop starts lag from 60")
	bar.set_reading(80.0, 100.0)
	assert_near(bar.lag_value, 80.0, 0.01, "healing immediately snaps lag_value upward")

	# Reduced motion snaps immediately on step_lag
	bar.set_reading(40.0, 100.0)
	assert_near(bar.lag_value, 80.0, 0.01)
	bar.step_lag(0.016, true)
	assert_near(bar.lag_value, 40.0, 0.01, "reduced motion snaps lag immediately")

	# Explicit snap_lag and mirrored foe draw smoke
	bar.mirrored = true
	bar.set_reading(20.0, 100.0)
	assert_near(bar.lag_value, 40.0, 0.01)
	bar.queue_redraw()
	await get_tree().process_frame
	bar.snap_lag()
	assert_near(bar.lag_value, 20.0, 0.01, "snap_lag snaps cleanly")
	bar.queue_redraw()
	await get_tree().process_frame


func test_click_art_slot_filters_fight_log_and_toggles_selection_in_both_modes() -> void:
	var gd: GameData = game_data()
	var hud: Dictionary = gd.file("ui_hud")
	var f := {"winner": "A", "ending": "knockout", "seconds": 3.0,
		"a": {"name": "Vô Danh", "realm": "Luyện Khí", "roots": "Kim",
			"arts": [
				{"id": "cut", "name": "Cleaving Cut", "cd": 2.0, "cost": 10.0, "pool": "qi", "element": "metal", "dtype": "phys"},
				{"id": "spark", "name": "Cinder Spark", "cd": 2.0, "cost": 10.0, "pool": "qi", "element": "fire", "dtype": "fire"},
			],
			"diagram": {"name": "Long Serpent Line", "name_vi": "Trường Xà Trận", "idea": "Line", "share": 1.0,
				"nodes": [
					{"n": 1, "polarity": "+", "words": "a", "pos": [0.0, 0.0], "open": true, "unlock": 1, "slot": 0, "icon": ""},
					{"n": 2, "polarity": "+", "words": "b", "pos": [1.0, 0.0], "open": true, "unlock": 1, "slot": 1, "icon": ""},
				], "links": [], "figure": []},
			"effect_info": {}},
		"b": {"name": "Khâu Phục Linh", "realm": "Trúc Cơ", "roots": "Mộc",
			"arts": [{"id": "thorn", "name": "Briar Thorn", "cd": 2.0, "cost": 10.0, "pool": "qi", "element": "wood", "dtype": "phys"}],
			"effect_info": {}},
		"rows": [
			_row("pulse", 0, "A", "", [100.0, 50.0]),
			_row("pulse", 0, "B", "", [200.0, 80.0]),
			_row("art", 500, "A", "cut", [10.0, 100.0, 40.0]),
			_row("hit", 500, "A", "cut", [30.0, 25.0, 175.0, 80.0, 100.0, 40.0]),
			_row("art", 1000, "A", "spark", [10.0, 100.0, 30.0]),
			_row("hit", 1000, "A", "spark", [40.0, 35.0, 140.0, 80.0, 100.0, 30.0]),
			_row("art", 1500, "B", "thorn", [10.0, 140.0, 70.0]),
			_row("hit", 1500, "B", "thorn", [20.0, 18.0, 82.0, 30.0, 140.0, 70.0]),
			_row("down", 3000, "B", "", []),
		]}
	var fs: FightScreen = auto_free(FightScreen.new())
	fs.set_anchors_preset(Control.PRESET_TOP_LEFT)
	fs.configure(hud.get("fight_screen", {}))
	fs.size = Vector2(1920, 1080)
	add_child(fs)
	fs.open_fight(f, "Practice fight")
	fs._seek(1600.0)
	await get_tree().process_frame

	var banner: PanelContainer = fs.find_child("LogArtFilterBanner", true, false) as PanelContainer
	var banner_lbl: Label = fs.find_child("LogArtFilterLabel", true, false) as Label
	var clear_btn: Button = fs.find_child("LogArtFilterClearBtn", true, false) as Button
	assert_true(banner != null and not banner.visible, "LogArtFilterBanner hidden initially")
	assert_true(clear_btn != null and clear_btn.custom_minimum_size.y >= 32.0, "Show all button height >= 32 px")
	assert_eq(fs.log_view().line_ids().size(), 3, "unfiltered summary shows all 3 art casts")

	# Left-click first art slot in Diagram: On mode
	var slot_cut: FightSlot = fs.art_slots("A")[0] as FightSlot
	var slot_spark: FightSlot = fs.art_slots("A")[1] as FightSlot
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	slot_cut._gui_input(click)
	assert_true(slot_cut.is_selected, "clicked art slot marks is_selected")
	assert_false(slot_spark.is_selected, "other art slots remain unselected")
	assert_true(banner.visible, "LogArtFilterBanner appears when art filter active")
	assert_eq(banner_lbl.text, "Showing only Cleaving Cut", "banner names filtered art")
	assert_eq(fs.art_filter().get("art_id"), "cut")
	assert_eq(fs.log_view().line_ids().size(), 1, "log filters down to only Cleaving Cut")
	assert_true(fs.log_view().line_text(0).contains("Cleaving Cut"), "remaining row belongs to Cleaving Cut")

	# Selection survives toggling Diagram: Off and Enter clears when re-activating selected slot
	fs.set_show_formation_diagram(false)
	await get_tree().process_frame
	var classic_cut: FightSlot = fs.art_slots("A")[0] as FightSlot
	assert_true(classic_cut.is_selected, "art selection persists in Diagram: Off mode")
	var key_enter := InputEventKey.new()
	key_enter.keycode = KEY_ENTER
	key_enter.pressed = true
	classic_cut._gui_input(key_enter)
	assert_false(classic_cut.is_selected, "re-activating selected slot clears selection")
	assert_false(banner.visible, "banner hides when filter cleared")
	assert_eq(fs.log_view().line_ids().size(), 3, "all 3 log rows restored")

	# Select again via keyboard Space, then clear via Show all button
	var key_space := InputEventKey.new()
	key_space.keycode = KEY_SPACE
	key_space.pressed = true
	(fs.art_slots("A")[1] as FightSlot)._gui_input(key_space)
	assert_true(banner.visible and banner_lbl.text == "Showing only Cinder Spark", "Space activates focused art slot")
	assert_eq(fs.log_view().line_ids().size(), 1, "filtered to Cinder Spark")
	clear_btn.pressed.emit()
	assert_false(banner.visible, "Show all clears filter and hides banner")
	assert_false((fs.art_slots("A")[1] as FightSlot).is_selected, "Show all clears slot highlight")
	assert_eq(fs.log_view().line_ids().size(), 3, "Show all restores full log")


func test_styled_hit_breakdown_panel_opens_and_closes_cleanly() -> void:
	var gd: GameData = game_data()
	var hud: Dictionary = gd.file("ui_hud")
	var built: Dictionary = RosewoodTheme.build(hud.get("theme", {}))
	var f := {"winner": "A", "ending": "knockout", "seconds": 3.0,
		"a": {"name": "Vô Danh", "realm": "Luyện Khí", "roots": "Kim",
			"arts": [{"id": "cut", "name": "Cleaving Cut", "cd": 2.0, "cost": 10.0, "pool": "qi", "element": "metal", "dtype": "phys"}],
			"effect_info": {}},
		"b": {"name": "Khâu Phục Linh", "realm": "Trúc Cơ", "roots": "Mộc", "arts": [], "effect_info": {}},
		"rows": [
			_row("pulse", 0, "A", "", [100.0, 50.0]),
			_row("pulse", 0, "B", "", [200.0, 80.0]),
			_row("art", 1000, "A", "cut", [10.0, 100.0, 40.0]),
			_row("hit", 1000, "A", "cut", [80.0, 55.0, 145.0, 80.0, 100.0, 40.0]),
			_row("down", 3000, "B", "", []),
		]}
	var fs: FightScreen = auto_free(FightScreen.new())
	fs.set_anchors_preset(Control.PRESET_TOP_LEFT)
	fs.apply_theme(built.theme, "", "")
	fs.configure(hud.get("fight_screen", {}))
	fs.size = Vector2(1920, 1080)
	add_child(fs)
	fs.open_fight(f, "Practice fight")
	fs._seek(1100.0)
	await get_tree().process_frame

	assert_false(fs.is_hit_breakdown_open(), "HitBreakdownPanel hidden initially")
	var line_id: String = fs.log_view().line_ids()[0]
	fs.log_view().line_activated.emit(line_id)
	await get_tree().process_frame
	assert_true(fs.is_hit_breakdown_open(), "activating hit art log row opens HitBreakdownPanel")
	var panel: PanelContainer = fs.hit_breakdown_panel()
	assert_true(panel.visible, "HitBreakdownPanel is visible")
	var hdr: PanelContainer = panel.find_child("HitBreakdownHeader", true, false) as PanelContainer
	var body: PanelContainer = panel.find_child("HitBreakdownBody", true, false) as PanelContainer
	var title_lbl: Label = panel.find_child("HitBreakdownTitle", true, false) as Label
	var close_btn: Button = panel.find_child("HitBreakdownCloseBtn", true, false) as Button
	var total_row: HBoxContainer = panel.find_child("HitBreakdownTotalRow", true, false) as HBoxContainer
	assert_true(hdr != null and body != null, "rosewood header and parchment body built")
	var hsb: StyleBoxFlat = hdr.get_theme_stylebox(&"panel") as StyleBoxFlat
	var bsb: StyleBoxFlat = body.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_eq(hsb.bg_color.to_html(false), Color("#1E140D").to_html(false), "header uses dark rosewood #1E140D")
	assert_eq(hsb.border_color.to_html(false), Color("#C9A25A").to_html(false), "header uses antique-brass #C9A25A bottom trim")
	assert_eq(hsb.border_width_bottom, 2, "header brass bottom trim is 2 px")
	assert_eq(bsb.bg_color.to_html(false), Color("#EFE9D8").to_html(false), "body uses Xuan parchment #EFE9D8")
	assert_true(title_lbl.text.contains("Cleaving Cut") and title_lbl.text.contains("Khâu Phục Linh"), "title shows attacker art -> defender")
	assert_true(close_btn != null and close_btn.custom_minimum_size.x >= 32.0 and close_btn.custom_minimum_size.y >= 32.0, "close button is >= 32x32")
	assert_false(close_btn.has_theme_stylebox_override(&"focus"), "close button inherits RosewoodTheme double focus ring")
	assert_true(total_row != null, "bold emphasized Health lost total row exists")
	close_btn.pressed.emit()
	assert_false(fs.is_hit_breakdown_open(), "clicking Close button hides HitBreakdownPanel")
	assert_false(panel.visible)


func test_unit_frame_places_bars_beside_portrait_symmetrically_at_1080p_and_720p() -> void:
	var gd: GameData = game_data()
	var hud: Dictionary = gd.file("ui_hud")
	var built: Dictionary = RosewoodTheme.build(hud.get("theme", {}))
	var f := {"winner": "B", "ending": "knockout", "seconds": 3.0,
		"a": {
			"name": "Vô Danh", "realm": "Luyện Khí", "roots": "Kim", "arts": [], "effect_info": {},
			"body_shield": 0.0, "shields": [],
		},
		"b": {
			"name": "Doãn Ngọc Hành", "realm": "Kết Đan", "roots": "Thổ", "arts": [], "effect_info": {},
			"body_shield": 0.2, "shields": [{"size": 450.0, "body": false}],
		},
		"rows": [
			_row("pulse", 0, "A", "", [358.0, 91.0]),
			_row("pulse", 0, "B", "", [59179.0, 8894.0]),
			_row("hit", 1000, "B", "", [335.0, 335.0, 23.0, 0.0, 59179.0, 8650.0]),
			_row("hit", 1000, "A", "", [12.0, 0.0, 59179.0, 8650.0, 23.0, 0.0]),
		]}
	for vp_cfg in [[Vector2(1920, 1080), Vector2(200, 250), 22.0, 16.0, 16.0, 18.0, 14.0, 300.0], [Vector2(1280, 720), Vector2(145, 180), 18.0, 14.0, 14.0, 15.0, 12.0, 300.0]]:
		var vp: Vector2 = vp_cfg[0]
		var exp_psz: Vector2 = vp_cfg[1]
		var exp_hp_h: float = float(vp_cfg[2])
		var exp_sh_h: float = float(vp_cfg[3])
		var exp_qi_h: float = float(vp_cfg[4])
		var min_hp_h: float = float(vp_cfg[5])
		var min_qi_h: float = float(vp_cfg[6])
		var exp_min_hp_w: float = float(vp_cfg[7])
		var fs: FightScreen = auto_free(FightScreen.new())
		fs.set_anchors_preset(Control.PRESET_TOP_LEFT)
		fs.apply_theme(built.theme, "", "")
		fs.configure(hud.get("fight_screen", {}))
		fs.size = vp
		add_child(fs)
		fs.open_fight(f, "Practice fight")
		fs._seek(1200.0)
		await get_tree().process_frame
		await get_tree().process_frame

		var hud_bar: Control = fs.vitals_hud_bar()
		var duel_scroll: Control = fs.find_child("DuelScrollPanel", true, false) as Control
		assert_true(hud_bar != null and is_instance_valid(hud_bar) and hud_bar.visible,
			"FightVitalsHudBar exists and is visible at %s" % str(vp))
		assert_true(duel_scroll != null and is_instance_valid(duel_scroll),
			"DuelScrollPanel exists at %s" % str(vp))
		assert_true(hud_bar.global_position.y + hud_bar.size.y <= duel_scroll.global_position.y + 4.0,
			"FightVitalsHudBar sits strictly above DuelScrollPanel at %s" % str(vp))

		var col_a: Dictionary = fs._cols["A"]
		var col_b: Dictionary = fs._cols["B"]
		var scrim_a: Control = col_a.unit_scrim as Control
		var scrim_b: Control = col_b.unit_scrim as Control
		var pw_a: Control = col_a.portrait_wrap as Control
		var pw_b: Control = col_b.portrait_wrap as Control
		var hp_a: FightStatBar = col_a.hp as FightStatBar
		var qi_a: FightStatBar = col_a.qi as FightStatBar
		var hp_b: FightStatBar = col_b.hp as FightStatBar
		var qi_b: FightStatBar = col_b.qi as FightStatBar
		var sh_row_a: Control = col_a.shield_row as Control
		var sh_row_b: Control = col_b.shield_row as Control
		var lane_a: Control = col_a.callout_lane as Control
		var lane_b: Control = col_b.callout_lane as Control

		assert_true(scrim_a != null and scrim_b != null, "Both UnitInfoScrim panels exist at %s" % str(vp))
		assert_near(pw_a.size.x, exp_psz.x, 1.0, "Side A portrait width == %.0f at %s" % [exp_psz.x, str(vp)])
		assert_near(pw_a.size.y, exp_psz.y, 1.0, "Side A portrait height == %.0f at %s" % [exp_psz.y, str(vp)])
		assert_near(pw_b.size.x, exp_psz.x, 1.0, "Side B portrait width == %.0f at %s" % [exp_psz.x, str(vp)])
		assert_near(pw_b.size.y, exp_psz.y, 1.0, "Side B portrait height == %.0f at %s" % [exp_psz.y, str(vp)])
		assert_near(hp_a.custom_minimum_size.y, exp_hp_h, 0.5, "Health bar custom height at %s" % str(vp))
		assert_near(qi_a.custom_minimum_size.y, exp_qi_h, 0.5, "Linh lực bar custom height at %s" % str(vp))
		assert_true(hp_a.size.y >= min_hp_h and hp_b.size.y >= min_hp_h,
			"Health bars maintain legible height >= %.0f px at %s (got %.1f / %.1f)" % [min_hp_h, str(vp), hp_a.size.y, hp_b.size.y])
		assert_true(qi_a.size.y >= min_qi_h and qi_b.size.y >= min_qi_h,
			"Linh lực bars maintain legible height >= %.0f px at %s (got %.1f / %.1f)" % [min_qi_h, str(vp), qi_a.size.y, qi_b.size.y])
		assert_near((col_b.body as Control).custom_minimum_size.y, exp_sh_h, 0.5, "Body shield height at %s" % str(vp))
		assert_near((col_b.ward as Control).custom_minimum_size.y, exp_sh_h, 0.5, "Ward shield height at %s" % str(vp))

		# Top Vitals HUD contract: UnitInfoScrim A (left) and B (right) sit strictly ABOVE DuelScrollPanel / portraits
		assert_true(scrim_a.global_position.y + scrim_a.size.y <= pw_a.global_position.y + 4.0,
			"Side A UnitInfoScrim sits strictly above PortraitWrap A at %s" % str(vp))
		assert_true(scrim_b.global_position.y + scrim_b.size.y <= pw_b.global_position.y + 4.0,
			"Side B UnitInfoScrim sits strictly above PortraitWrap B at %s" % str(vp))
		assert_near(scrim_a.global_position.y, scrim_b.global_position.y, 2.0,
			"Side A and B UnitInfoScrim share matching Y coordinate at %s" % str(vp))
		assert_near(scrim_a.size.y, scrim_b.size.y, 2.0,
			"Side A and B UnitInfoScrim share matching height at %s" % str(vp))
		assert_true(scrim_a.global_position.x + scrim_a.size.x * 0.5 < vp.x * 0.5,
			"Side A UnitInfoScrim sits on the left half at %s" % str(vp))
		assert_true(scrim_b.global_position.x + scrim_b.size.x * 0.5 > vp.x * 0.5,
			"Side B UnitInfoScrim sits on the right half at %s" % str(vp))
		assert_false(scrim_a.get_global_rect().intersects(scrim_b.get_global_rect()),
			"UnitInfoScrim A and B have zero overlap at %s" % str(vp))
		assert_false(scrim_a.get_global_rect().intersects(pw_a.get_global_rect()),
			"UnitInfoScrim A and PortraitWrap A have zero overlap at %s" % str(vp))
		assert_false(scrim_b.get_global_rect().intersects(pw_b.get_global_rect()),
			"UnitInfoScrim B and PortraitWrap B have zero overlap at %s" % str(vp))

		# ShieldBarsRow collapses completely when both shields absent (Side A), shows both side-by-side on Side B
		assert_false(sh_row_a.visible, "Side A hides ShieldBarsRow when both shields absent at %s" % str(vp))
		assert_true(sh_row_b.visible, "Side B shows ShieldBarsRow when shields present at %s" % str(vp))
		assert_true((col_b.body as Control).visible and (col_b.ward as Control).visible, "Side B displays both Body and Ward bars")
		assert_near((col_b.body as Control).global_position.y, (col_b.ward as Control).global_position.y, 1.0,
			"Side B Body and Ward bars sit side-by-side on the same row at %s" % str(vp))

		# CalloutLane lives on the Name row beside FighterNameLabel (mirrored on Side B)
		assert_true(lane_a != null and lane_a.name == "CalloutLane", "Side A preserves CalloutLane node & dict key")
		assert_true(lane_b != null and lane_b.name == "CalloutLane", "Side B preserves CalloutLane node & dict key")
		assert_near(lane_a.global_position.y, (col_a.name_lbl as Control).global_position.y, 6.0, "Side A CalloutLane shares Name row")
		assert_near(lane_b.global_position.y, (col_b.name_lbl as Control).global_position.y, 6.0, "Side B CalloutLane shares Name row")
		assert_true(hp_a.size.x >= exp_min_hp_w and hp_b.size.x >= exp_min_hp_w,
			"Health bars retain generous width >= %.0f px at %s (got %.1f / %.1f)" % [exp_min_hp_w, str(vp), hp_a.size.x, hp_b.size.x])
		assert_eq(qi_a.fill.to_html(false), Color("#1F5498").to_html(false), "Linh lực fill remains #1F5498")


func test_bodyshield_bar_contrast_meets_wcag_aa() -> void:
	var fs: FightScreen = auto_free(FightScreen.new())
	var fcfg: Dictionary = game_data().file("ui_hud").get("fight", {})
	fs.configure(fcfg)
	add_child(fs)
	var f := {
		"a": {"name": "Hero", "hp": 1000.0, "qi": 500.0, "body_shield": 0.25, "shields": [], "arts": [], "wards": []},
		"b": {"name": "Foe", "hp": 1000.0, "qi": 500.0, "body_shield": 0.30, "shields": [], "arts": [], "wards": []},
		"rows": [],
		"winner": "A",
		"ending": "down",
		"seconds": 1.0,
	}
	fs.open_fight(f, "Practice fight")
	var body_a: FightStatBar = fs._cols["A"].body as FightStatBar
	assert_true(body_a != null and body_a.visible, "Side A Bodyshield bar visible")
	assert_true(body_a.text_outline_size >= 3, "FightStatBar uses >= 3 px dark text outline")
	var ink: Color = body_a.get_theme_color(&"text")
	var ratio: float = FightStatBar.contrast_ratio(ink, body_a.fill)
	assert_true(ratio >= 4.5, "Bodyshield text vs fill meets WCAG AA >= 4.5:1 (got %.2f:1, fill=#%s)" % [ratio, body_a.fill.to_html(false)])


static func _log_entries(ids: Array[String]) -> Array:
	var out: Array = []
	for id in ids:
		out.append({"id": id, "text": "Line %s" % id, "color": Color("#2B2118")})
	return out


func _standalone_log_view(ids: Array[String]) -> FightLogView:
	var lv: FightLogView = FightLogView.new()
	mount_control(lv)
	lv.set_lines(_log_entries(ids))
	return lv


static func _action_ev(action_name: String) -> InputEventAction:
	var ev := InputEventAction.new()
	ev.action = action_name
	ev.pressed = true
	return ev


static func _left_click_ev() -> InputEventMouseButton:
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.pressed = true
	return mb


func test_fight_log_view_filtering_out_selected_id_blocks_stale_enter_activation() -> void:
	var lv: FightLogView = _standalone_log_view(["A", "B", "C"])
	var activated: Array[String] = []
	lv.line_activated.connect(func(id: String): activated.append(id))

	lv.select_id("B")
	assert_eq(lv.selected_id(), "B", "B selected before filter replacement")
	lv.set_lines(_log_entries(["C", "A"]))
	assert_eq(lv.line_ids(), PackedStringArray(["C", "A"]), "filtered line ids updated")
	assert_eq(lv.selected_id(), "", "removed id B clears selection cleanly")

	lv._gui_input(_action_ev("ui_accept"))
	assert_eq(activated, [], "Enter after selected id B disappears never activates stale id B")


func test_fight_log_view_up_and_down_recover_valid_selection_after_filter_removal() -> void:
	var lv: FightLogView = _standalone_log_view(["A", "B", "C"])
	var activated: Array[String] = []
	lv.line_activated.connect(func(id: String): activated.append(id))

	lv.select_id("B")
	lv.set_lines(_log_entries(["C", "A"]))
	assert_eq(lv.selected_id(), "", "selection cleared when B removed")

	lv._gui_input(_action_ev("ui_down"))
	assert_eq(lv.selected_id(), "C", "Down from cleared selection lands on first visible line C")
	lv._gui_input(_action_ev("ui_down"))
	assert_eq(lv.selected_id(), "A", "Down advances to second visible line A")
	lv._gui_input(_action_ev("ui_down"))
	assert_eq(lv.selected_id(), "A", "Down clamps cleanly at last line A")
	lv._gui_input(_action_ev("ui_up"))
	assert_eq(lv.selected_id(), "C", "Up steps back to C")
	lv._gui_input(_action_ev("ui_accept"))
	assert_eq(activated, ["C"], "Enter activates current valid selection C once")

	# Up immediately from a freshly cleared selection also recovers cleanly onto index 0.
	lv.select_id("missing")
	assert_eq(lv.selected_id(), "", "selecting unknown id clears selection")
	lv._gui_input(_action_ev("ui_up"))
	assert_eq(lv.selected_id(), "C", "Up from cleared selection lands cleanly on C")


func test_fight_log_view_reorder_preserves_selection_by_id_and_updates_navigation_index() -> void:
	var lv: FightLogView = _standalone_log_view(["A", "B", "C"])
	var activated: Array[String] = []
	lv.line_activated.connect(func(id: String): activated.append(id))

	lv.set_lines(_log_entries(["C", "A"]))
	lv.select_id("C")
	assert_eq(lv.selected_id(), "C")

	# Reorder C from index 0 to index 1: selection sticks to C and Up now reaches A.
	lv.set_lines(_log_entries(["A", "C"]))
	assert_eq(lv.selected_id(), "C", "selection follows id C across reorder")
	lv._gui_input(_action_ev("ui_accept"))
	assert_eq(activated, ["C"], "Enter activates preserved id C")
	lv._gui_input(_action_ev("ui_up"))
	assert_eq(lv.selected_id(), "A", "Up from reordered index 1 moves to index 0 (A)")
	lv._gui_input(_action_ev("ui_accept"))
	assert_eq(activated, ["C", "A"], "Enter activates newly selected id A")

	# Empty list clears selection and ignores keys safely.
	lv.set_lines([])
	assert_eq(lv.selected_id(), "", "empty line set clears selection")
	lv._gui_input(_action_ev("ui_down"))
	lv._gui_input(_action_ev("ui_up"))
	lv._gui_input(_action_ev("ui_accept"))
	assert_eq(activated, ["C", "A"], "empty list emits no activations")


func test_fight_log_view_clicking_reused_row_activates_exact_current_id_once() -> void:
	var lv: FightLogView = _standalone_log_view(["A", "B", "C"])
	var activated: Array[String] = []
	lv.line_activated.connect(func(id: String): activated.append(id))

	lv.select_id("B")
	# Row 0 reused for C, Row 1 (previously B) reused for A, Row 2 hidden.
	lv.set_lines(_log_entries(["C", "A"]))
	(lv._rows[1].rtl as Control).gui_input.emit(_left_click_ev())
	assert_eq(lv.selected_id(), "A", "clicking reused row 1 selects current id A (not stale B)")
	assert_eq(activated, ["A"], "clicking reused row 1 activates exact current id A once")

	# Reorder again so Row 1 now holds C; clicking Row 1 emits C once.
	lv.set_lines(_log_entries(["A", "C"]))
	(lv._rows[1].wrap as Control).gui_input.emit(_left_click_ev())
	assert_eq(lv.selected_id(), "C", "clicking reused row 1 after reorder selects C")
	assert_eq(activated, ["A", "C"], "clicking reused row 1 after reorder activates C once")


func test_fight_log_view_hidden_stale_row_slot_ignores_clicks_after_shrinking() -> void:
	var lv: FightLogView = _standalone_log_view(["A", "B", "C"])
	var activated: Array[String] = []
	lv.line_activated.connect(func(id: String): activated.append(id))

	lv.select_id("B")
	lv.set_lines(_log_entries(["C", "A"]))
	assert_false((lv._rows[2].wrap as Control).visible, "shrinking hides excess row widget at index 2")
	(lv._rows[2].rtl as Control).gui_input.emit(_left_click_ev())
	(lv._rows[2].wrap as Control).gui_input.emit(_left_click_ev())
	assert_eq(activated, [], "clicking hidden stale row index 2 emits zero activations")
	assert_eq(lv.selected_id(), "", "clicking hidden stale row index 2 leaves selection empty")

