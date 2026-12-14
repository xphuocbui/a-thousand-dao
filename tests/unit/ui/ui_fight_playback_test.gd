extends DaoTestSuite
## FightPlayback (design/ux/fight-screen.md, Data Requirements) + Combat Ergonomics & Weapon Choreography:
## the fight screen's picture at a playback time is rebuilt from recorded rows only, plus combat belt
## feedback, FightPrepOverlay hotkeys/cancel drain, persisted fight_speed, CentreWindow hotkeys,
## MapScreen ambience/hotkey/F9/Space controls, and weapon-aware FightVfxLayer basic choreography.

const _MapScreenScript := preload("res://src/ui/greybox/map_screen.gd")

var _orig_ts_locale: String = ""


func before_test() -> void:
	super()
	_orig_ts_locale = TranslationServer.get_locale()
	InputGuards.clear_test_ime_preedit()


func after_test() -> void:
	InputGuards.clear_test_ime_preedit()
	if _orig_ts_locale != "":
		TranslationServer.set_locale(_orig_ts_locale)
	super()


static func _make_key(keycode: Key, use_physical: bool = true) -> InputEventKey:
	var ev := InputEventKey.new()
	if use_physical:
		ev.physical_keycode = keycode
	ev.keycode = keycode
	ev.pressed = true
	ev.echo = false
	return ev


static func _make_synthetic_wav(duration_sec: float = 0.2, mix_rate: int = 8000) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	var byte_len: int = maxi(2, int(round(duration_sec * float(mix_rate))) * 2)
	var buf := PackedByteArray()
	buf.resize(byte_len)
	wav.data = buf
	return wav


func _mount_map_screen(playthrough_mode: String = KarmicRules.MODE_ONE_LIFE) -> Control:
	var gd: GameData = TestFixtures.small_game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var sess: GameSession = track_session(TestFixtures.cached_small_session(
		42,
		{
			"mode": "roll",
			"name": "Lâm Phong",
			"gender": "male",
			"origin": "tan_tu",
			"playthrough_mode": playthrough_mode,
		},
		false,
		llm
	))
	var ms: Control = auto_free(_MapScreenScript.new())
	ms._args = PackedStringArray(["--demo"])
	ms.gd = gd
	ms.session = sess
	ms._llm = llm
	add_child(ms)
	return ms


static func _row(kind: String, t_ms: int, side: String, art: String = "", values: Array = [], other: String = "") -> Dictionary:
	return {"kind": kind, "t_ms": t_ms, "side": side, "other": other, "art": art, "hit_kind": "", "values": values}


func _fight() -> Dictionary:
	return {"a": {"arts": [{"id": "cut", "cd": 2.0}]}, "b": {"arts": [{"id": "stone", "cd": 4.0}]}, "rows": [
		_row("pulse", 0, "A", "", [100.0, 50.0]),
		_row("pulse", 0, "B", "", [200.0, 80.0]),
		_row("art", 1000, "A", "cut", [10.0, 100.0, 40.0]),
		_row("hit", 1000, "A", "cut", [30.0, 25.0, 175.0, 80.0, 100.0, 40.0]),
		_row("stacks", 1000, "A", "fire", [3.0, 3000.0, 0.0], "B"),
		_row("stacks", 1000, "A", "wood", [2.0, -1.0, 1.0], "A"),
		_row("status", 1500, "A", "bleed", [2.0, 2500.0], "B"),
		_row("step", 2000, "A", "cut", [2.0]),
		_row("empower", 2500, "A", "cut", []),
		_row("cleanse", 2600, "B", "", [1.0]),
		_row("effect", 2700, "A", "twin_flames", []),
		_row("art", 3000, "A", "cut", [10.0, 100.0, 30.0]),
		_row("down", 5000, "B", "", []),
	]}


func test_bars_follow_the_latest_reading_and_keep_the_largest_as_maximum() -> void:
	var pb := FightPlayback.from_fight(_fight())
	assert_eq(pb.end_ms, 5000, "the last row's time ends the fight")
	assert_eq(pb.max_hp.B, 200.0, "the largest health seen is the bar's maximum")
	var st: Dictionary = pb.state_at(1200.0)
	assert_eq(st.sides.B.hp, 175.0, "the hit's defender health")
	assert_eq(st.sides.A.qi, 40.0, "the art's caster linh lực")
	assert_eq(st.pulses, 1, "pulses are counted once (side A's)")


func test_art_tally_charge_step_and_empower() -> void:
	var pb := FightPlayback.from_fight(_fight())
	assert_eq(pb.charge("A", "cut", 500.0), 0.5, "before its first firing: the share of the wait to it")
	assert_eq(pb.charge("A", "cut", 2000.0), 0.5, "between firings: the share of the recorded gap")
	assert_eq(pb.charge("A", "cut", 4000.0), 0.5, "after the last firing: the share of its cooldown")
	assert_eq(pb.charge("B", "stone", 100.0), 1.0, "an art that never fires reads ready")
	var st: Dictionary = pb.state_at(2800.0)
	assert_eq(st.sides.A.arts.cut.count, 1, "fired once by 2.8 s")
	assert_eq(st.sides.A.arts.cut.dmg, 25.0, "its damage so far is the dealt amount")
	assert_eq(st.sides.A.arts.cut.step, 2, "the step it reached")
	assert_true(st.sides.A.arts.cut.empowered, "empowered until it fires again")
	assert_true(not pb.state_at(3100.0).sides.A.arts.cut.empowered, "the next firing spends the empower")


func test_stacks_expire_and_cleanse_removes_the_oldest_first() -> void:
	var pb := FightPlayback.from_fight(_fight())
	var st: Dictionary = pb.state_at(2000.0)
	assert_eq(st.sides.B.debuff_totals.fire.n, 3.0, "three fire debuff stacks on B")
	assert_eq(st.sides.A.buff_totals.wood.n, 2.0, "a buff lands on its target (A on itself)")
	assert_eq(st.sides.A.buff_totals.wood.until, -1.0, "no expiry")
	assert_eq(pb.state_at(2700.0).sides.B.debuff_totals.fire.n, 2.0, "the cleanse removed one")
	assert_true(not pb.state_at(3100.0).sides.B.debuff_totals.has("fire"), "expired at 3.0 s")


func test_statuses_effects_and_down() -> void:
	var pb := FightPlayback.from_fight(_fight())
	assert_eq(pb.state_at(2000.0).sides.B.statuses.bleed.stacks, 2.0, "bleed on B")
	assert_true(not pb.state_at(2600.0).sides.B.statuses.has("bleed"), "gone after its expiry")
	assert_eq(pb.state_at(2800.0).sides.A.effects.twin_flames, 1, "a fired Effect is counted")
	assert_true(pb.state_at(5000.0).sides.B.down, "down at the end")
	assert_true(not pb.state_at(4999.0).sides.B.down, "not before")


func test_recent_rows_drive_floating_numbers() -> void:
	var pb := FightPlayback.from_fight(_fight())
	var recent: Array = pb.state_at(1500.0, 900.0).recent
	assert_true(recent.any(func(r): return str(r.kind) == "hit"), "a hit 0.5 s ago is recent")
	assert_true(pb.state_at(2500.0, 900.0).recent.all(func(r): return str(r.kind) != "hit"), "1.5 s later it is gone")


func test_uniconed_fight_chip_sizes_as_readable_pill() -> void:
	var chip: FightChip = auto_free(FightChip.new())
	chip.short = "Seed Sow"
	chip.count = "2"
	chip.icon = null
	chip.fit_size(32)
	assert_true(chip.custom_minimum_size.x >= 64.0, "un-iconed chip expands into a horizontal pill instead of a 32x32 square")
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	chip.icon = ImageTexture.create_from_image(img)
	chip.fit_size(32)
	assert_eq(chip.custom_minimum_size, Vector2(32, 48), "iconed chip with count reserves 16px count band below the 32x32 icon")
	chip.count = ""
	chip.fit_size(32)
	assert_eq(chip.custom_minimum_size, Vector2(32, 32), "iconed chip without count stays a 32x32 square")


func test_formation_board_feed_labels_stay_within_bounds_and_separate_at_720p() -> void:
	var fb: FormationBoard = auto_free(FormationBoard.new())
	fb.node_px = 22.0
	fb.size = Vector2(360, 104)
	add_child(fb)
	fb.show_view({
		"nodes": [
			{"n": 1, "polarity": "+", "words": "a", "pos": [-1.5, -0.2], "open": true, "unlock": 1, "icon": ""},
			{"n": 2, "polarity": "+", "words": "b", "pos": [-0.5, 0.3], "open": true, "unlock": 1, "icon": ""},
			{"n": 3, "polarity": "+", "words": "c", "pos": [0.5, -0.3], "open": false, "unlock": 2, "icon": ""},
			{"n": 4, "polarity": "-", "words": "d", "pos": [1.5, 0.2], "open": false, "unlock": 3, "icon": ""},
		],
		"links": [
			{"a": 1, "b": 2, "kind": "feed", "seconds": 0.8, "open": true, "unlock": 1, "bend": 0.0},
			{"a": 2, "b": 3, "kind": "feed", "seconds": 0.8, "open": false, "unlock": 2, "bend": 0.0},
			{"a": 3, "b": 4, "kind": "feed", "seconds": 0.8, "open": false, "unlock": 3, "bend": 0.0},
		],
		"figure": [],
	})
	fb.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(fb.active_feed_node(), 0, "no active feed node at rest")
	assert_true(fb.feed_label_rects().is_empty(), "zero feed number boxes drawn at rest")

	# Hovering node 2 reveals ONLY the 2 links connected to node 2 (1->2 and 2->3), not 3->4
	fb.set_hovered_node(2)
	fb.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(fb.active_feed_node(), 2, "active_feed_node reports hovered node 2")
	var rects: Array[Rect2] = fb.feed_label_rects()
	assert_eq(rects.size(), 2, "only the 2 feed labels connected to node 2 are placed (got %d)" % rects.size())
	var bounds := Rect2(Vector2.ZERO, fb.size)
	for i in rects.size():
		assert_true(bounds.encloses(rects[i]), "label %d stays inside board bounds: %s" % [i, str(rects[i])])
		for j in range(i + 1, rects.size()):
			assert_false(rects[i].intersects(rects[j]), "feed labels %d and %d must not overlap" % [i, j])

	# Clearing hover hides feed pills again
	fb.set_hovered_node(0)
	fb.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(fb.feed_label_rects().is_empty(), "clearing hover returns feed pills to empty")

	# Hovering an attached FightSlot activates its node and shows only its connected feed pill (1->2)
	var slot: FightSlot = auto_free(FightSlot.new())
	slot.frame = "node"
	fb.attach(1, slot)
	slot.mouse_entered.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(fb.active_feed_node(), 1, "hovering attached FightSlot activates node 1")
	assert_eq(fb.feed_label_rects().size(), 1, "only node 1's single connected feed pill (1->2) renders")
	slot.mouse_exited.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(fb.active_feed_node(), 0, "leaving attached FightSlot clears active feed node")
	assert_true(fb.feed_label_rects().is_empty(), "leaving attached FightSlot hides feed pills")


func test_ward_icon_mapping_direct_match_and_model_fallback() -> void:
	var gd: GameData = game_data()
	var fcfg: Dictionary = gd.file("ui_hud").get("fight_screen", {})
	var ward_icons: Dictionary = fcfg.get("ward_icons", {})
	assert_true(ward_icons.size() >= 40, "ward_icons maps all authored ward ids")
	var used_files: Dictionary = {}
	for wid in ward_icons:
		if str(wid).begins_with("_"):
			continue
		var rel: String = str(ward_icons[wid])
		var full: String = "res://assets/icons/" + rel
		assert_true(ResourceLoader.exists(full) or FileAccess.file_exists(full), "ward icon exists for %s -> %s" % [wid, rel])
		used_files[rel] = true
	for expected in [
		"wards/ward_black_tortoise_shell.png", "wards/ward_clear_heart_ward.png", "wards/ward_common_ward.png",
		"wards/ward_fire_shunning_veil.png", "wards/ward_flame_quelling_aura.png", "wards/ward_golden_bell.png",
		"wards/ward_golden_light_shield.png", "wards/ward_iron_shirt.png", "wards/ward_mountain_screen.png",
		"wards/ward_qi_scattering_robe.png", "wards/ward_resist.png", "wards/ward_shield.png",
		"wards/ward_soul_guarding_lamp.png", "wards/ward_still_lake_aura.png", "wards/ward_surging_tide.png",
		"wards/ward_thousand_layer_cloud.png",
	]:
		assert_true(used_files.has(expected), "painted ward icon is reachable via ward_icons: %s" % expected)
	var fs: FightScreen = auto_free(FightScreen.new())
	fs.configure(fcfg)
	add_child(fs)
	var mapped: Texture2D = fs._ward_icon({"id": "blade-tortoise-edge-shell", "model": "drain"})
	assert_true(mapped != null and mapped.resource_path.ends_with("wards/ward_black_tortoise_shell.png"))
	var direct: Texture2D = fs._ward_icon({"id": "golden-bell", "model": "drain"})
	assert_true(direct != null and direct.resource_path.ends_with("wards/ward_golden_bell.png"))
	var shield_fb: Texture2D = fs._ward_icon({"id": "unknown-ward-xyz", "model": "shield"})
	assert_true(shield_fb != null and shield_fb.resource_path.ends_with("wards/ward_shield.png"))
	var resist_fb: Texture2D = fs._ward_icon({"id": "unknown-ward-xyz", "model": "resist"})
	assert_true(resist_fb != null and resist_fb.resource_path.ends_with("wards/ward_resist.png"))
	var default_fb: Texture2D = fs._ward_icon({"id": "unknown-ward-xyz", "model": "cast"})
	assert_true(default_fb != null and default_fb.resource_path.ends_with("wards/ward_default.png"))


func test_fight_slot_replaces_raw_emoji_with_empowered_diamond() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/ui/fight/fight_slot.gd")
	assert_false(src.contains("⚡"), "FightSlot must not contain raw lightning emoji")
	var slot: FightSlot = auto_free(FightSlot.new())
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color("#C9A25A"))
	slot.icon = ImageTexture.create_from_image(img)
	slot.set_px(48)
	slot.empowered = true
	add_child(slot)
	slot.frame = "art"
	slot.queue_redraw()
	await get_tree().process_frame
	slot.frame = "node"
	slot.queue_redraw()
	await get_tree().process_frame
	assert_true(slot.empowered, "empowered FightSlot draws both art and node frames cleanly")


func test_formation_board_circle_icon_and_compact_default_radius() -> void:
	var fb: FormationBoard = auto_free(FormationBoard.new())
	assert_true(fb.node_px <= 24.0, "default FormationBoard node_px is compact (%.1f <= 24)" % fb.node_px)
	assert_true(fb.custom_minimum_size.y <= 130.0, "default FormationBoard min height is compact")
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color("#C9A25A"))
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	var canvas_probe: Control = auto_free(Control.new())
	canvas_probe.draw.connect(func(): FormationBoard.draw_circle_icon(canvas_probe, tex, Vector2(16, 16), 14.0))
	add_child(canvas_probe)
	fb.size = Vector2(280, 128)
	add_child(fb)
	fb.show_view({
		"nodes": [{"n": 1, "polarity": "+", "words": "a", "pos": [0.0, 0.0], "open": true, "unlock": 1, "icon": "res://assets/icons/arts/art_seed_of_spring.png"}],
		"links": [],
		"figure": [],
	})
	var slot: FightSlot = auto_free(FightSlot.new())
	slot.icon = tex
	slot.frame = "node"
	slot.set_px(36)
	add_child(slot)
	canvas_probe.queue_redraw()
	fb.queue_redraw()
	slot.queue_redraw()
	await get_tree().process_frame
	assert_true(fb.node_rect(1).size.x > 0.0 and fb.node_rect(1).size.x <= 48.0, "rendered node rect diameter is compact (<= 48 px)")


func test_w2_08_centre_window_number_and_enter_hotkeys() -> void:
	var cw: CentreWindow = auto_free(CentreWindow.new())
	add_child(cw)

	var picked: Array[int] = []
	var closed_cnt: Array[int] = [0]
	cw.option_chosen.connect(func(idx: int): picked.append(idx))
	cw.closed.connect(func(): closed_cnt[0] += 1)

	# Show event with 4 choices (choice #2 locked/disabled)
	var ev := {
		"title": "Mountain Pavilion",
		"text": "Four paths diverge before the misty ridge.",
		"choices": [
			{"label": "Ascend north"},
			{"label": "Locked vault", "locked": true, "lock_reason_en": "Requires Golden Core"},
			{"label": "Follow stream"},
			{"label": "Rest in pavilion"},
		],
	}
	var odds := [
		{"ok": true},
		{"ok": false, "locked": true, "reason": "Requires Golden Core"},
		{"ok": true},
		{"ok": true},
	]
	cw.show_event(ev, odds)
	await get_tree().process_frame

	# Pressing KEY_3 triggers 0-based index 2
	cw._input(_make_key(KEY_3))
	assert_eq(picked, [2], "KEY_3 triggers 3rd event choice (index 2)")

	# Pressing KEY_KP_4 triggers 0-based index 3
	cw._input(_make_key(KEY_KP_4))
	assert_eq(picked, [2, 3], "KEY_KP_4 triggers 4th event choice (index 3)")

	# Pressing KEY_2 on disabled choice does NOT emit option_chosen
	cw._input(_make_key(KEY_2))
	assert_eq(picked, [2, 3], "KEY_2 on locked/disabled choice does not trigger option_chosen")

	# Pressing KEY_1 while a LineEdit has focus is ignored
	var le: LineEdit = auto_free(LineEdit.new())
	add_child(le)
	le.grab_focus()
	await get_tree().process_frame
	cw._input(_make_key(KEY_1))
	assert_eq(picked, [2, 3], "number hotkey ignored while LineEdit has focus")
	le.release_focus()
	await get_tree().process_frame

	# Summary mode: pressing Enter triggers Continue even after clicking prose (focus on RichTextLabel)
	cw.show_summary("Season Summary", ["A quiet season passed."])
	await get_tree().process_frame
	cw._body.focus_mode = Control.FOCUS_ALL
	cw._body.grab_focus()
	await get_tree().process_frame
	cw._input(_make_key(KEY_ENTER))
	assert_eq(closed_cnt[0], 1, "KEY_ENTER closes CentreWindow summary even when prose has focus")
	assert_false(cw.visible, "CentreWindow hidden after Enter Continue")


func test_w2_05_and_w2_08_fight_screen_combat_belt_prep_enter_and_speed_persistence() -> void:
	var gd: GameData = TestFixtures.small_game_data()
	var tmp_dir: String = ProjectSettings.globalize_path(make_tmp_dir("fight_speed"))
	var cfg_path: String = tmp_dir.path_join("settings.cfg")
	var wdefs: Dictionary = gd.file("ui_windows").get("settings", {}) as Dictionary
	assert_true(wdefs.has("fight_speed"), "ui_windows.json defines fight_speed setting")

	var ps := PlayerSettings.new(wdefs, cfg_path)
	assert_near(float(ps.value("fight_speed")), 1.0, 0.001, "fight_speed defaults to 1.0")

	var fs: FightScreen = auto_free(FightScreen.new())
	add_child(fs)
	fs.configure(gd.file("ui_hud").get("fight_screen", {}) as Dictionary, gd)
	fs.set_settings(ps)
	assert_near(fs.speed(), 1.0, 0.001, "FightScreen starts at persisted 1.0x speed")

	# Changing speed persists to PlayerSettings & survives reload into a fresh FightScreen
	fs.set_speed(2.0)
	assert_near(float(ps.value("fight_speed")), 2.0, 0.001, "FightScreen speed change persists to PlayerSettings")

	var ps_reloaded := PlayerSettings.new(wdefs, cfg_path)
	var fs2: FightScreen = auto_free(FightScreen.new())
	add_child(fs2)
	fs2.configure(gd.file("ui_hud").get("fight_screen", {}) as Dictionary, gd)
	fs2.set_settings(ps_reloaded)
	assert_near(fs2.speed(), 2.0, 0.001, "fresh FightScreen restores persisted 2.0x speed from PlayerSettings")

	# FightPrepOverlay Enter confirms Begin Fight cleanly
	var confirmed_cnt: Array[int] = [0]
	fs.fight_prep_confirmed.connect(func(): confirmed_cnt[0] += 1)
	fs.open_fight_prep({"situation": "foreseen", "fight_prep": {}, "held_prep": [], "held_belt_pills": []})
	assert_true(fs.is_fight_prep_open(), "FightPrepOverlay is open")
	fs._input(_make_key(KEY_ENTER))
	assert_false(fs.is_fight_prep_open(), "KEY_ENTER closes FightPrepOverlay")
	assert_eq(confirmed_cnt[0], 1, "KEY_ENTER emits fight_prep_confirmed")

	# Combat Belt Pill `_effect_info` resolves recipe name (never raw "combat_belt:<rid>")
	# and forward playback emits floating callout + elixir shimmer VFX
	var dummy_fight := {
		"ok": true,
		"winner": "A",
		"ending": "knockout",
		"seconds": 2.0,
		"a": {
			"name": "Player",
			"realm": "Luyện Khí",
			"max_hp": 100.0,
			"max_qi": 100.0,
			"arts": [],
			"wards": [],
			"shields": [],
			"effect_info": {},
		},
		"b": {
			"name": "Foe",
			"realm": "Luyện Khí",
			"max_hp": 100.0,
			"max_qi": 100.0,
			"arts": [],
			"wards": [],
			"shields": [],
			"effect_info": {},
		},
		"rows": [
			{
				"kind": "effect",
				"t_ms": 500,
				"side": "A",
				"other": "",
				"art": "combat_belt:hoi_xuan_dan",
				"hit_kind": "",
				"values": [],
			},
			{
				"kind": "end",
				"t_ms": 2000,
				"side": "A",
				"other": "",
				"art": "",
				"hit_kind": "",
				"values": [],
			},
		],
	}
	fs.open_fight(dummy_fight, "Foreseen", false)
	var einfo: Dictionary = fs._effect_info("A", "combat_belt:hoi_xuan_dan")
	var ename: String = str(einfo.get("name", ""))
	assert_false(ename.begins_with("combat_belt:"), "combat_belt effect name strips raw 'combat_belt:' prefix (%s)" % ename)
	assert_true(ename.strip_edges() != "", "combat_belt effect name resolves cleanly (%s)" % ename)

	fs._dispatch_forward_vfx_sfx(0.0, 600.0)
	var saw_belt_callout: bool = false
	for sc in fs._state_callouts:
		if sc is Dictionary and str((sc as Dictionary).get("label", "")).contains(ename):
			saw_belt_callout = true
			break
	assert_true(saw_belt_callout, "combat_belt effect triggers floating elixir callout containing '%s'" % ename)

	# EventResolver localized belt pill outcome: zero mixed EN/VI "đan độc" and zero double "++" in EN locale,
	# plus VI locale and dan_doc == 0.0 coverage (TW-06). Sync &"game_ui" domain override alongside
	# TranslationServer so bucket-order state left by earlier MapScreen tests cannot leak across suites.
	var ui_dom: TranslationDomain = TranslationServer.get_or_add_domain(&"game_ui")
	var prev_dom_ov: String = ui_dom.get_locale_override() if ui_dom != null else ""
	var prev_ts_loc: String = TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	if ui_dom != null:
		ui_dom.set_locale_override("en")
	var en_outcome: String = EventResolver.format_belt_pill_outcome("Hồi Xuân Đan", 3.5)
	assert_false(en_outcome.contains("đan độc"), "EN belt pill outcome does not leak Vietnamese 'đan độc': %s" % en_outcome)
	assert_false(en_outcome.contains("++"), "EN belt pill outcome does not double '+' sign: %s" % en_outcome)
	assert_true(en_outcome.contains("Hồi Xuân Đan") and en_outcome.contains("+3.5"), "EN belt pill outcome formats pill & toxicity: %s" % en_outcome)
	var en_zero: String = EventResolver.format_belt_pill_outcome("Hồi Xuân Đan", 0.0)
	assert_true(en_zero.contains("Hồi Xuân Đan"), "EN zero-toxicity belt pill outcome includes pill name: %s" % en_zero)
	assert_false(
		en_zero.contains("+") or en_zero.contains("toxicity") or en_zero.contains("đan độc"),
		"EN zero-toxicity belt pill outcome omits toxicity clause: %s" % en_zero
	)

	TranslationServer.set_locale("vi")
	if ui_dom != null:
		ui_dom.set_locale_override("vi")
	var vi_outcome: String = EventResolver.format_belt_pill_outcome("Hồi Xuân Đan", 3.5)
	assert_true(
		vi_outcome.contains("Hồi Xuân Đan") and vi_outcome.contains("+3.5") and vi_outcome.contains("đan độc"),
		"VI belt pill outcome formats pill & đan độc: %s" % vi_outcome
	)
	assert_false(
		vi_outcome.contains("++") or vi_outcome.contains("pill toxicity"),
		"VI belt pill outcome has no double '+' or EN leak: %s" % vi_outcome
	)
	var vi_zero: String = EventResolver.format_belt_pill_outcome("Hồi Xuân Đan", 0.0)
	assert_true(
		vi_zero.contains("Hồi Xuân Đan") and vi_zero.contains("đan đai"),
		"VI zero-toxicity belt pill outcome includes pill name: %s" % vi_zero
	)
	assert_false(
		vi_zero.contains("+") or vi_zero.contains("đan độc") or vi_zero.contains("toxicity"),
		"VI zero-toxicity belt pill outcome omits toxicity clause: %s" % vi_zero
	)
	TranslationServer.set_locale(prev_ts_loc if prev_ts_loc != "" else "en")
	if ui_dom != null:
		ui_dom.set_locale_override(prev_dom_ov)


func test_w2_06_w2_08_w2_15_w2_17_map_screen_ambience_enter_ironman_f9_and_space_stepper() -> void:
	var ms: Control = _mount_map_screen(KarmicRules.MODE_ONE_LIFE)
	await get_tree().process_frame

	# Inject synthetic ambience streams so AudioCueRouter.set_ambience() transitions deterministically in headless tests
	var amb_cfg: Dictionary = {
		"ambience": {
			"fade_sec": 0.0,
			"rotate_sec": 0.0,
			"pools": {
				"map_default": {"files": ["res://__w2_test_amb_map.wav"]},
				"market_auction": {"files": ["res://__w2_test_amb_market.wav"]},
				"abode_sanctum": {"files": ["res://__w2_test_amb_abode.wav"]},
				"winter_peaks": {"files": ["res://__w2_test_amb_winter.wav"]},
			},
		},
	}
	var cat := AudioCatalog.new(amb_cfg)
	var wav: AudioStreamWAV = _make_synthetic_wav()
	for p in [
		"res://__w2_test_amb_map.wav",
		"res://__w2_test_amb_market.wav",
		"res://__w2_test_amb_abode.wav",
		"res://__w2_test_amb_winter.wav",
	]:
		cat._stream_cache[p] = wav
	cat._ambience_files["map_default"] = PackedStringArray(["res://__w2_test_amb_map.wav"])
	cat._ambience_files["market_auction"] = PackedStringArray(["res://__w2_test_amb_market.wav"])
	cat._ambience_files["abode_sanctum"] = PackedStringArray(["res://__w2_test_amb_abode.wav"])
	cat._ambience_files["winter_peaks"] = PackedStringArray(["res://__w2_test_amb_winter.wav"])
	ms._audio.cues.setup(cat, amb_cfg)
	ms._sync_music_context()

	# W2-06: _open_window("market") -> market_auction ambience; closing restores non-market ambience
	ms._open_window("market")
	assert_eq(ms._audio.cues.active_ambience_pool(), "market_auction", "_open_window('market') activates market_auction ambience")
	ms._win.close_panel()
	assert_true(ms._audio.cues.active_ambience_pool() != "market_auction", "closing MarketWindow clears market_auction ambience")

	# W2-06 + FP-46: _open_full("abode") & _open_full("refining") both route to abode_sanctum; closing restores map ambience
	ms._open_full("abode")
	assert_eq(ms._audio.cues.active_ambience_pool(), "abode_sanctum", "_open_full('abode') activates abode_sanctum ambience")
	ms._open_full("refining")
	assert_eq(ms._audio.cues.active_ambience_pool(), "abode_sanctum", "FP-46: Refining workshop routes to abode_sanctum ambience")
	ms._close_full()
	assert_true(ms._audio.cues.active_ambience_pool() != "abode_sanctum", "closing full-screen workshop clears abode_sanctum ambience")

	# W2-08: MapScreen clear-map check allows Enter even when focus sits on a non-modal HUD button,
	# and blocks when a Z6 window is open
	ms._borders_button.grab_focus()
	await get_tree().process_frame
	assert_true(ms._is_map_clear_for_hotkeys(), "clear map reports ready for Enter even with focus on HUD button")
	ms._open_window("character")
	assert_false(ms._is_map_clear_for_hotkeys(), "open Z6 window blocks map Enter/Space/F5/F9 hotkeys")
	ms._win.close_panel()

	# W2-15: F9 Quick-Load strictly blocked in One Life (Ironman) mode
	assert_false(ms.can_quickload_mode(KarmicRules.MODE_ONE_LIFE), "One Life mode disallows F9 quickload")
	assert_true(ms.can_quickload_mode(KarmicRules.MODE_CONTINUE), "Continue mode allows F9 quickload")
	assert_false(ms._try_quickload(), "_try_quickload() refuses on active One Life session")
	assert_false(ms._job.is_running(), "Ironman F9 block starts no load job")

	# W2-17 / TW-06: Space toggles pause/resume on active MP-03 multi-season auto-stepping,
	# and [Stop (Esc)] stays clickable while Space-paused (_multi_user_paused = true)
	ms._multi_active = true
	ms._multi_paused = false
	ms._multi_user_paused = false
	ms._multi_stop_latched = false
	ms._multi_auto_countdown = 0.15
	ms._refresh_multi_strip()
	assert_false(ms._multi_stop_btn.disabled, "[Stop (Esc)] enabled while multi-season auto-stepper is running")
	ms._unhandled_key_input(_make_key(KEY_SPACE))
	assert_true(ms._multi_user_paused, "Space pauses active multi-season auto-stepper")
	assert_true(ms._multi_auto_countdown < 0.0, "pausing clears auto-step countdown")
	assert_false(ms._multi_stop_btn.disabled, "TW-06: [Stop (Esc)] stays enabled while Space-paused (_multi_user_paused=true)")
	ms._multi_paused = true
	ms._refresh_multi_strip()
	assert_true(ms._multi_stop_btn.disabled, "[Stop (Esc)] disabled when engine-paused (_multi_paused=true)")
	ms._multi_paused = false
	ms._multi_stop_latched = true
	ms._refresh_multi_strip()
	assert_true(ms._multi_stop_btn.disabled, "[Stop (Esc)] disabled when stop is already latched")
	ms._multi_stop_latched = false
	ms._refresh_multi_strip()
	assert_false(ms._multi_stop_btn.disabled, "[Stop (Esc)] re-enabled while only Space-paused")
	ms._unhandled_key_input(_make_key(KEY_SPACE))
	assert_false(ms._multi_user_paused, "second Space resumes paused multi-season auto-stepper")
	if ms._job.is_running():
		ms._job.finish()
	ms._multi_active = false
	ms._multi_auto_countdown = -1.0


func test_tw_05_and_tw_06_centre_modal_guard_and_quest_spar_prep_routing() -> void:
	var ms: Control = _mount_map_screen(KarmicRules.MODE_CONTINUE)
	await get_tree().process_frame

	# TW-05: CentreWindow.modal_open_check blocks hotkeys when Z7 modals, debug console, or tooltips are open
	assert_true(ms._centre.modal_open_check.is_valid(), "CentreWindow.modal_open_check is wired")
	assert_false(bool(ms._centre.modal_open_check.call()), "modal_open_check false on clear map")
	ms._z7_modal_holder.visible = true
	assert_true(bool(ms._centre.modal_open_check.call()), "TW-05: modal_open_check true when _z7_modal_holder visible")
	ms._z7_modal_holder.visible = false
	ms._perk_picker.visible = true
	assert_true(bool(ms._centre.modal_open_check.call()), "TW-05: modal_open_check true when _perk_picker visible")
	ms._perk_picker.visible = false
	ms._way_glimpse_modal.visible = true
	assert_true(bool(ms._centre.modal_open_check.call()), "TW-05: modal_open_check true when _way_glimpse_modal visible")
	ms._way_glimpse_modal.visible = false
	ms._mat_picker.visible = true
	assert_true(bool(ms._centre.modal_open_check.call()), "TW-05: modal_open_check true when _mat_picker visible")
	ms._mat_picker.visible = false

	# Locate a live non-player, non-beast NPC for Spar & Quest defeat-stage FightPrepOverlay routing
	var target_npc_id: String = ""
	for raw_p in ms.session.db.all("people"):
		if not (raw_p is Dictionary):
			continue
		var pd: Dictionary = raw_p as Dictionary
		var pid: String = str(pd.get("id", ""))
		if pid != "" and pid != ms.session.player.id and bool(pd.get("alive", true)) and not bool(pd.get("is_beast", false)):
			target_npc_id = pid
			break
	assert_true(target_npc_id != "", "world has a live NPC for Spar & Quest FightPrepOverlay routing")

	# TW-06 (Spar): _on_verb(npc, "spar") stages _pending_prep_action & opens FightPrepOverlay; Cancel restores CharacterWindow
	ms._on_verb(target_npc_id, "spar", {})
	assert_true(ms._fight.is_fight_prep_open(), "Spar routes through FightPrepOverlay")
	assert_true(ms._fight.visible, "FightScreen visible during Spar FightPrepOverlay")
	assert_eq(str(ms._pending_prep_action.get("kind", "")), "verb", "Spar populates _pending_prep_action kind='verb'")
	assert_eq(str(ms._pending_prep_action.get("person_id", "")), target_npc_id, "Spar preserves target person_id")
	assert_eq(str(ms._pending_prep_action.get("verb_id", "")), "spar", "Spar preserves verb_id='spar'")
	ms._fight._input(_make_key(KEY_ESCAPE))
	while ms._job.is_running() or ms._job_kind != "" or not ms._pending_fight_prep_cancel.is_empty():
		await get_tree().process_frame
	assert_false(ms._fight.is_fight_prep_open(), "Esc cancels Spar FightPrepOverlay")
	assert_false(ms._fight.visible, "FightScreen hidden after Spar Cancel")
	assert_true(ms._pending_prep_action.is_empty(), "Spar Cancel clears _pending_prep_action")
	assert_true(ms._win.visible, "Spar Cancel restores CharacterWindow")
	assert_eq(ms._win.current_kind(), "character", "Spar Cancel restores 'character' window kind")
	assert_eq(ms._person_shown(), target_npc_id, "Spar Cancel restores target NPC sheet")
	ms._win.close_panel()

	# TW-06 (Quest defeat stage): _on_window_action("quests", "quest_start_stage", [qid]) routes through FightPrepOverlay;
	# Cancel clears _pending_prep_action & restores QuestsWindow
	var qid: String = "q_test_w2_prep_defeat"
	ms.session.quests.put_quest(
		{
			"id": qid,
			"player_id": ms.session.player.id,
			"name": "Test Bandit Ambush",
			"tier": "minor",
			"offer_kind": "person",
			"state": "active",
			"stage": 1,
			"place_id": ms.session.player.location_id,
			"deadline_season": ms.session.season_index() + 4,
			"stages": [
				{
					"kind": "defeat",
					"place_id": ms.session.player.location_id,
					"target_id": target_npc_id,
					"situation": "foreseen",
				},
			],
		}
	)
	ms._on_window_action("quests", "quest_start_stage", [qid])
	assert_true(ms._fight.is_fight_prep_open(), "Quest defeat stage routes through FightPrepOverlay")
	assert_true(ms._fight.visible, "FightScreen visible during Quest FightPrepOverlay")
	assert_eq(
		str(ms._pending_prep_action.get("kind", "")),
		"quest_start_stage",
		"Quest defeat stage populates _pending_prep_action kind='quest_start_stage'"
	)
	assert_eq(Array(ms._pending_prep_action.get("args", [])), [qid], "Quest defeat stage preserves quest_id args")
	ms._fight._input(_make_key(KEY_ESCAPE))
	while ms._job.is_running() or ms._job_kind != "" or not ms._pending_fight_prep_cancel.is_empty():
		await get_tree().process_frame
	assert_false(ms._fight.is_fight_prep_open(), "Esc cancels Quest FightPrepOverlay")
	assert_false(ms._fight.visible, "FightScreen hidden after Quest Cancel")
	assert_true(ms._pending_prep_action.is_empty(), "Quest Cancel clears _pending_prep_action")
	assert_true(ms._win.visible, "Quest Cancel restores QuestsWindow")
	assert_eq(ms._win.current_kind(), "quests", "Quest Cancel restores 'quests' window kind")
	ms._win.close_panel()


func _make_vfx_stage_anchors() -> Dictionary:
	var root: Control = auto_free(Control.new())
	root.size = Vector2(1280, 420)
	add_child(root)
	var make_ctl := func(n: String, pos: Vector2, sz: Vector2) -> Control:
		var c := Control.new()
		c.name = n
		c.position = pos
		c.size = sz
		root.add_child(c)
		return c
	return {
		"vfx_stage": make_ctl.call("VfxStage", Vector2.ZERO, Vector2(1280, 420)),
		"domain_backdrop": make_ctl.call("DomainBackdropLayer", Vector2.ZERO, Vector2(1280, 420)),
		"portrait_a": make_ctl.call("PortraitAnchorA", Vector2(40, 80), Vector2(200, 250)),
		"portrait_b": make_ctl.call("PortraitAnchorB", Vector2(1040, 80), Vector2(200, 250)),
		"ward_ring_a": make_ctl.call("WardRingAnchorA", Vector2(16, 56), Vector2(248, 298)),
		"ward_ring_b": make_ctl.call("WardRingAnchorB", Vector2(1016, 56), Vector2(248, 298)),
		"sidekick_a": make_ctl.call("SidekickAnchorA", Vector2(240, 260), Vector2(64, 64)),
		"sidekick_b": make_ctl.call("SidekickAnchorB", Vector2(976, 260), Vector2(64, 64)),
		"ribbon_layer": make_ctl.call("CalligraphyRibbonLayer", Vector2.ZERO, Vector2(1280, 72)),
		"cutin_layer": make_ctl.call("Tier3CutInLayer", Vector2.ZERO, Vector2(1280, 420)),
		"link_overlay": make_ctl.call("LinkOverlay", Vector2.ZERO, Vector2(1280, 420)),
		"float_overlay": make_ctl.call("FloatNumOverlay", Vector2.ZERO, Vector2(1280, 420)),
	}


func test_w2_18_staff_vfx_archetypes_and_weapon_aware_basic_choreography() -> void:
	var gd: GameData = TestFixtures.small_game_data()
	var vfx_doc: Dictionary = gd.file("vfx_recipes") as Dictionary
	var arts: Dictionary = vfx_doc.get("arts", {}) as Dictionary

	var sky_arch: String = str(Dictionary(arts.get("staff-sky-breaker", {})).get("archetype", ""))
	var parry_arch: String = str(Dictionary(arts.get("staff-ridge-parry", {})).get("archetype", ""))
	assert_true(sky_arch != "giant_descending_blade", "staff-sky-breaker no longer uses giant_descending_blade")
	assert_true(parry_arch != "palm_imprint_slam", "staff-ridge-parry no longer uses palm_imprint_slam")
	assert_true(FightVfxLayer.ARCHETYPES.has(sky_arch), "staff-sky-breaker archetype '%s' is canonical" % sky_arch)
	assert_true(FightVfxLayer.ARCHETYPES.has(parry_arch), "staff-ridge-parry archetype '%s' is canonical" % parry_arch)

	# Weapon-aware FightVfxLayer basic-attack choreography
	var anchors: Dictionary = _make_vfx_stage_anchors()
	var layer: FightVfxLayer = auto_free(FightVfxLayer.new())
	add_child(layer)
	layer.configure(anchors, vfx_doc)

	var res_staff: Dictionary = layer.play_art("basic_attack", "A", "B", {"tier": 0, "weapon_class": "staff"})
	assert_eq(str(res_staff.get("basic_choreography", "")), "staff", "staff weapon_class selects staff thrust/sweep choreography")
	assert_true(int(res_staff.get("beats_scheduled", 0)) >= 2, "staff basic attack schedules VFX beats")

	var res_spear: Dictionary = layer.play_art("basic_attack", "A", "B", {"tier": 0, "weapon_tags": ["polearm", "spear"]})
	assert_eq(str(res_spear.get("basic_choreography", "")), "staff", "polearm/spear tags select staff choreography")

	var res_sword: Dictionary = layer.play_art("basic_attack", "A", "B", {"tier": 0, "weapon_class": "sword"})
	assert_eq(str(res_sword.get("basic_choreography", "")), "sword", "sword weapon_class selects sword slash choreography")

	var res_palm: Dictionary = layer.play_art("basic_attack", "A", "B", {"tier": 0, "weapon_class": "unarmed"})
	assert_eq(str(res_palm.get("basic_choreography", "")), "palm", "unarmed weapon_class selects palm strike choreography")

	# Unspecified falls back cleanly to 3-beat cycle (sword -> saber -> palm)
	layer._basic_choreo_step["B"] = 0
	var fb0: Dictionary = layer.play_art("basic_attack", "B", "A", {"tier": 0})
	var fb1: Dictionary = layer.play_art("basic_attack", "B", "A", {"tier": 0})
	var fb2: Dictionary = layer.play_art("basic_attack", "B", "A", {"tier": 0})
	assert_eq(
		[
			str(fb0.get("basic_choreography", "")),
			str(fb1.get("basic_choreography", "")),
			str(fb2.get("basic_choreography", "")),
		],
		["sword", "saber", "palm"],
		"unspecified basic attacks fall back to choreo_idx % 3 cycle"
	)
	layer.clear_transient()
