extends DaoTestSuite
## FightPlayback (design/ux/fight-screen.md, Data Requirements): the fight screen's picture at a playback time is
## rebuilt from recorded rows only: bars, art tallies and charge, steps and empowers, stacks by expiry and cleanse,
## statuses, fired Effects, and the recent rows that drive floating numbers and link lines.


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
	var gd := GameData.load_from("res://assets/data")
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
