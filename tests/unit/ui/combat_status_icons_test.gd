extends DaoTestSuite
## Combat element buff/debuff icons, restored original status icons, borderless/arrow-free FightChip with
## below-icon count plate, and GameQuery.practice_fight slotted_combat / slotted_phu_bao population.

static var _gd: GameData

const ORIGINAL_STATUS_IDS := [
	"bleed", "corpse_rot", "exposed", "heavy_breath", "leaking_ward",
	"qi_disruption", "sealed_meridian", "silence", "slackened_soul",
	"slowed_time", "stagnation", "sundered", "withering",
]

const REMOVED_CUTOUT_STATUS_IDS := [
	"off_guard", "bound", "charmed", "drunk", "sleep", "eroded", "weighed",
	"heat_haze", "blinded", "veiled", "fogged", "drowned", "rift", "pressed",
	"paralytic", "sealed_qi", "afraid", "possessed", "hooked", "ghost_fire", "snared",
]


static func _data() -> GameData:
	return TestFixtures.game_data()


func _make_fight_screen() -> FightScreen:
	var fs: FightScreen = auto_free(FightScreen.new())
	fs.set_anchors_preset(Control.PRESET_TOP_LEFT)
	var fcfg: Dictionary = _data().file("ui_hud").get("fight_screen", {})
	fs.configure(fcfg)
	fs.size = Vector2(1920, 1080)
	add_child(fs)
	return fs


static func _assert_transparent_texture(suite: DaoTestSuite, tex: Texture2D, label: String) -> void:
	suite.assert_true(tex != null, "%s: texture must not be null" % label)
	if tex == null:
		return
	var img: Image = tex.get_image()
	suite.assert_true(img != null and not img.is_empty(), "%s: underlying Image must not be empty" % label)
	if img == null or img.is_empty():
		return
	if img.is_compressed():
		img.decompress()
	var w: int = img.get_width()
	var h: int = img.get_height()
	suite.assert_true(w > 0 and h > 0, "%s: image has positive dimensions (%dx%d)" % [label, w, h])
	var corners := [
		img.get_pixel(0, 0).a,
		img.get_pixel(w - 1, 0).a,
		img.get_pixel(0, h - 1).a,
		img.get_pixel(w - 1, h - 1).a,
	]
	for idx in corners.size():
		suite.assert_true(is_zero_approx(float(corners[idx])),
			"%s: corner %d alpha must be 0.0 (got %.3f)" % [label, idx, float(corners[idx])])
	var has_zero_alpha: bool = false
	for y in h:
		for x in w:
			if is_zero_approx(img.get_pixel(x, y).a):
				has_zero_alpha = true
				break
		if has_zero_alpha:
			break
	suite.assert_true(has_zero_alpha, "%s: must contain at least one fully transparent pixel (alpha == 0)" % label)


func test_all_16_element_buff_and_debuff_icons_are_transparent() -> void:
	var ce: Dictionary = _data().file("combat_engine")
	var buffs: Dictionary = ce.get("BUFF", {})
	var debuffs: Dictionary = ce.get("DEBUFF", {})
	assert_eq(buffs.size(), 8, "combat_engine.json BUFF has 8 elements")
	assert_eq(debuffs.size(), 8, "combat_engine.json DEBUFF has 8 elements")

	var fs: FightScreen = _make_fight_screen()
	for el in buffs:
		var chip: Dictionary = fs._stack_chip("A", str(el), {"n": 3.0, "until": 5000.0}, true)
		assert_eq(str(chip.get("polarity", "")), "buff", "BUFF %s has buff polarity" % str(el))
		_assert_transparent_texture(self, chip.get("icon") as Texture2D, "BUFF:%s" % str(el))

	for el in debuffs:
		var chip: Dictionary = fs._stack_chip("B", str(el), {"n": 2.0, "until": 5000.0}, false)
		assert_eq(str(chip.get("polarity", "")), "debuff", "DEBUFF %s has debuff polarity" % str(el))
		_assert_transparent_texture(self, chip.get("icon") as Texture2D, "DEBUFF:%s" % str(el))


func test_original_13_status_icons_restored_and_21_cutouts_removed() -> void:
	var fs: FightScreen = _make_fight_screen()
	for sid in ORIGINAL_STATUS_IDS:
		var rel := "res://assets/icons/status/status_%s.png" % sid
		assert_true(FileAccess.file_exists(rel), "original status_%s.png exists" % sid)
		var chip: Dictionary = fs._status_chip(sid, {"stacks": 2.0, "until": 4000.0})
		var tex: Texture2D = chip.get("icon") as Texture2D
		assert_true(tex != null, "original status %s resolves non-null texture" % sid)
		if tex != null:
			var img: Image = tex.get_image()
			if img.is_compressed():
				img.decompress()
			assert_true(img.get_pixel(0, 0).a > 0.9,
				"restored original status_%s.png keeps opaque painted background (corner alpha=%.2f)" % [sid, img.get_pixel(0, 0).a])

	for sid in REMOVED_CUTOUT_STATUS_IDS:
		var rel := "res://assets/icons/status/status_%s.png" % sid
		assert_false(FileAccess.file_exists(rel), "extra cutout status_%s.png must not exist" % sid)
		var chip: Dictionary = fs._status_chip(sid, {"stacks": 1.0, "until": 4000.0})
		assert_true(chip.get("icon") == null, "status %s falls back cleanly to pill when no original icon exists" % sid)


func test_dark_element_stack_chips_and_element_color() -> void:
	var fcfg: Dictionary = _data().file("ui_hud").get("fight_screen", {})
	var el_colors: Dictionary = fcfg.get("element_colors", {})
	assert_eq(str(el_colors.get("dark", "")), "#9B59E0", "ui_hud.json fight_screen.element_colors defines dark")

	var fs: FightScreen = _make_fight_screen()
	var b_chip: Dictionary = fs._stack_chip("A", "dark", {"n": 4.0, "until": 6000.0}, true)
	assert_eq(b_chip.get("icon"), fs._icon("status/buff_dark.png"), "dark buff chip uses buff_dark.png")
	_assert_transparent_texture(self, b_chip.get("icon") as Texture2D, "buff_dark")

	var d_chip: Dictionary = fs._stack_chip("A", "dark", {"n": 3.0, "until": 6000.0}, false)
	assert_eq(d_chip.get("icon"), fs._icon("status/debuff_dark.png"), "dark debuff chip uses debuff_dark.png")
	_assert_transparent_texture(self, d_chip.get("icon") as Texture2D, "debuff_dark")

	assert_eq(fs._effect_tint("dark_veil", "Dark Shadow"), Color("#9B59E0"), "_effect_tint maps dark effects to #9B59E0")


func test_fight_chip_layout_sizes_and_places_count_below_icon() -> void:
	var chip: FightChip = auto_free(FightChip.new())
	var fs: FightScreen = _make_fight_screen()
	chip.icon = fs._icon("status/buff_fire.png")
	chip.polarity = "buff"
	chip.count = "5"
	chip.fit_size(32)
	chip.size = chip.custom_minimum_size
	add_child(chip)

	assert_eq(chip.custom_minimum_size, Vector2(32, 48), "iconed FightChip with count sizes to (base_px, base_px + 16)")
	var icon_r: Rect2 = chip._icon_rect(Rect2(Vector2.ZERO, chip.size))
	var plate_r: Rect2 = chip._count_plate_rect(chip.get_theme_default_font())
	assert_eq(icon_r, Rect2(Vector2.ZERO, Vector2(32, 32)), "icon occupies unobstructed top 32x32 with zero inset")
	assert_true(plate_r.position.y >= 32.0, "count plate sits strictly below base_px (zero overlap with icon)")
	assert_false(icon_r.intersects(plate_r), "icon rect and count plate rect do not overlap")
	assert_true(plate_r.end.y <= 48.0, "count plate stays within 48px chip height")
	chip.queue_redraw()
	await get_tree().process_frame

	chip.count = ""
	chip.fit_size(32)
	assert_eq(chip.custom_minimum_size, Vector2(32, 32), "iconed FightChip without count sizes to (base_px, base_px)")
	chip.queue_redraw()
	await get_tree().process_frame


func test_render_column_keeps_statuses_in_status_and_sizes_chips_for_count_below() -> void:
	var fs: FightScreen = _make_fight_screen()
	var fight := {
		"a": {"name": "You", "arts": [{"id": "cut", "cd": 2.0}]},
		"b": {"name": "Foe", "arts": [{"id": "stone", "cd": 3.0}]},
		"rows": [
			{"kind": "pulse", "t_ms": 0, "side": "A", "other": "", "art": "", "hit_kind": "", "values": [100.0, 50.0]},
			{"kind": "pulse", "t_ms": 0, "side": "B", "other": "", "art": "", "hit_kind": "", "values": [100.0, 50.0]},
			{"kind": "stacks", "t_ms": 500, "side": "A", "other": "A", "art": "dark", "hit_kind": "", "values": [2.0, 5000.0, 1.0]},
			{"kind": "stacks", "t_ms": 500, "side": "A", "other": "B", "art": "dark", "hit_kind": "", "values": [3.0, 5000.0, 0.0]},
			{"kind": "status", "t_ms": 500, "side": "A", "other": "A", "art": "veiled", "hit_kind": "", "values": [1.0, 5000.0]},
			{"kind": "status", "t_ms": 500, "side": "A", "other": "B", "art": "bleed", "hit_kind": "", "values": [4.0, 5000.0]},
			{"kind": "down", "t_ms": 6000, "side": "B", "other": "", "art": "", "hit_kind": "", "values": []},
		],
	}
	fs.open_fight(fight, "Practice")
	fs._seek(1000.0)

	var a_buffs: Control = fs._cols["A"].buffs
	var a_status: Control = fs._cols["A"].status
	var b_debuffs: Control = fs._cols["B"].debuffs
	var b_status: Control = fs._cols["B"].status

	assert_eq(a_buffs.get_child_count(), 1, "A BUFFS row contains only element buffs (not statuses)")
	var a_dark: FightChip = a_buffs.get_child(0) as FightChip
	assert_eq(a_dark.custom_minimum_size, Vector2(32, 48), "iconed buff chip with count sizes to 32x48")

	var found_veiled_in_status: bool = false
	for child in a_status.get_children():
		if str(child.get_meta("key", "")) == "s:veiled":
			found_veiled_in_status = true
	assert_true(found_veiled_in_status, "veiled renders in STATUS row as before")

	assert_eq(b_debuffs.get_child_count(), 1, "B DEBUFFS row holds dark debuff")
	assert_eq((b_debuffs.get_child(0) as FightChip).custom_minimum_size, Vector2(32, 48), "debuff chip sizes to 32x48")

	var found_bleed_in_status: bool = false
	for child in b_status.get_children():
		var chip := child as FightChip
		if str(chip.get_meta("key", "")) == "s:bleed":
			found_bleed_in_status = true
			assert_true(chip.icon != null, "bleed uses restored original icon")
			assert_eq(chip.custom_minimum_size, Vector2(32, 48), "iconed status chip sizes to 32x48")
	assert_true(found_bleed_in_status, "bleed renders in STATUS row")


func test_practice_fight_populates_slotted_combat_and_slotted_phu_bao() -> void:
	var gd: GameData = _data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s: GameSession = track_session(GameSession.new(gd, llm, TestFixtures.tree()))
	s.ratings_background = false
	s.db = WorldDB.new()
	var loc_id: String = s.db.add("places", {
		"name": "Thanh Vân Cốc", "kind": "settlement", "type": "town",
		"region_id": "", "tile": [12, 18], "density": 1.25, "danger": 1,
		"temp_c": 21.5, "rain_mm": 1200,
		"qi": {"part_biome": "temperate_forest", "land_density": 1.25, "shares": {"hoa": 40.0, "moc": 30.0, "tho": 30.0}, "variants": {}},
	})
	var p := Character.new()
	p.id = "p_hero"
	p.name = "Lâm Thử"
	p.gender = "male"
	p.origin = "tan_tu"
	p.location_id = loc_id
	p.home_id = loc_id
	p.realm_index = 1
	p.stage = 0
	p.level = 1
	p.level_peak = 1
	p.linh_can = LinhCan.new()
	p.linh_can.elements = {"hoa": 60.0, "moc": 45.0}
	for def in gd.thien_phu_defs():
		p.thien_phu[str(def.id)] = 55
	var start_id: int = s.tree.start_of_character(p)
	if start_id >= 0:
		p.tree_nodes = [start_id]
	p.slotted_talismans = [
		{"template": "kim_cuong", "tier": 1, "guard_spec": []},
		{"template": "hoa_cau", "tier": 1, "guard_spec": []},
	]
	p.slotted_phu_bao = {"item_id": "it_test_pb", "guard_spec": [], "blind_auto_arm": true}
	s.player = p
	s.db.put("people", p.to_dict())

	var foe := Character.new()
	foe.id = "p_foe"
	foe.name = "Hắc Y Nhân"
	foe.gender = "male"
	foe.origin = "tan_tu"
	foe.location_id = loc_id
	foe.home_id = loc_id
	foe.realm_index = 1
	foe.stage = 0
	foe.level = 1
	foe.linh_can = LinhCan.new()
	foe.linh_can.elements = {"kim": 55.0}
	for def in gd.thien_phu_defs():
		foe.thien_phu[str(def.id)] = 50
	var foe_rec: Dictionary = foe.to_dict()
	foe_rec["is_player"] = false
	foe_rec["met_player"] = true
	foe_rec["archetype"] = "tan_tu"
	s.db.put("people", foe_rec)

	# Give the player Kim Cương (ward talisman), Hỏa Cầu (combat item talisman), and a Phù Bảo item.
	s.db.put("items", {
		"id": "it_test_kc", "owner_id": p.id, "kind": "talisman",
		"template": "kim_cuong", "tier": 1, "qty": 5, "is_phu_bao": false,
	})
	s.db.put("items", {
		"id": "it_test_hc", "owner_id": p.id, "kind": "talisman",
		"template": "hoa_cau", "tier": 1, "qty": 2, "is_phu_bao": false,
	})
	s.db.put("items", {
		"id": "it_test_pb", "owner_id": p.id, "kind": "talisman",
		"is_phu_bao": true, "name": "Thanh Long Kiếm Phù Bảo",
		"tier": 2, "charges": 2, "max_charges": 3,
		"sealed_art_id": "cut", "sealed_element": "metal", "blind_auto_arm": true,
	})
	s._wire()

	var res: Dictionary = GameQuery.practice_fight(s, foe.id, {"phu_bao_armed": true})
	assert_true(bool(res.get("ok", false)), "practice_fight succeeds")
	var side_a: Dictionary = res.get("a", {})
	var sc: Array = Array(side_a.get("slotted_combat", []))
	assert_eq(sc.size(), 2, "side_a.slotted_combat carries both slotted combat talismans")
	var by_tpl := {}
	for entry in sc:
		by_tpl[str(entry.get("template", ""))] = entry
	assert_true(by_tpl.has("kim_cuong"), "slotted_combat includes kim_cuong")
	assert_true(by_tpl.has("hoa_cau"), "slotted_combat includes hoa_cau")
	assert_eq(int(by_tpl["kim_cuong"].get("remaining", 0)), 3, "kim_cuong remaining capped by fight_stock_cap (3)")
	assert_eq(int(by_tpl["hoa_cau"].get("remaining", 0)), 2, "hoa_cau remaining equals owned qty (2)")

	var spb: Dictionary = side_a.get("slotted_phu_bao", {})
	assert_eq(str(spb.get("item_id", "")), "it_test_pb", "side_a.slotted_phu_bao carries item_id")
	assert_eq(str(spb.get("name", "")), "Thanh Long Kiếm Phù Bảo", "side_a.slotted_phu_bao carries name")
	assert_eq(int(spb.get("charges", 0)), 2, "side_a.slotted_phu_bao carries live charges")
	assert_eq(int(spb.get("max_charges", 0)), 3, "side_a.slotted_phu_bao carries max_charges")
	assert_true(bool(spb.get("armed", false)), "side_a.slotted_phu_bao reflects fight_prep phu_bao_armed")

	# Verify FightScreen actually renders Kim Cương in WARDS and Hỏa Cầu + Phù Bảo in ITEMS.
	var fs: FightScreen = _make_fight_screen()
	fs.open_fight(res, "Practice")
	assert_true(fs._cols["A"].talisman_slots.has("kim_cuong"), "FightScreen builds kim_cuong slot in WARDS")
	assert_true(fs._cols["A"].talisman_slots.has("hoa_cau"), "FightScreen builds hoa_cau slot in ITEMS")
	assert_true(fs._cols["A"].phu_bao_slot != null, "FightScreen builds phu_bao slot in ITEMS")
	s.shutdown()


func test_fight_chip_wide_3_digit_width_centering_colourblind_and_null_font_guard() -> void:
	var fs: FightScreen = _make_fight_screen()
	var chip: FightChip = auto_free(FightChip.new())
	chip.icon = fs._icon("status/buff_metal.png")
	chip.polarity = "buff"
	chip.count = "999"
	chip.fit_size(26)
	chip.size = chip.custom_minimum_size
	add_child(chip)

	var font: Font = chip.get_theme_default_font()
	var ts_x: float = font.get_string_size("999", HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x if font != null else 21.0
	assert_near(chip.custom_minimum_size.x, maxf(26.0, ts_x + 10.0), 0.5, "3-digit count widens FightChip width when wider than base_px")
	assert_true(chip.custom_minimum_size.x > 26.0, "3-digit count at 26px base expands beyond 26px")
	var ir: Rect2 = chip._icon_rect(Rect2(Vector2.ZERO, chip.size))
	assert_eq(ir.size, Vector2(26.0, 26.0), "icon stays base_px x base_px")
	assert_near(ir.position.x, (chip.size.x - 26.0) * 0.5, 0.5, "icon centers horizontally at top of widened chip")
	assert_eq(ir.position.y, 0.0, "icon sits flush at y=0")
	var pr: Rect2 = chip._count_plate_rect(font)
	assert_true(pr.position.x >= 0.0 and pr.end.x <= chip.size.x + 0.5, "count plate fits inside widened chip")

	# Colourblind mode prefixes ↑ / ↓ inside count plate without altering standard mode
	assert_eq(chip._display_count(), "999", "standard mode keeps bare numeral")
	chip.colourblind = true
	assert_eq(chip._display_count(), "↑999", "colourblind buff prefixes ↑ inside count plate")
	chip.polarity = "debuff"
	assert_eq(chip._display_count(), "↓999", "colourblind debuff prefixes ↓ inside count plate")
	chip.fit_size(32)
	chip.size = chip.custom_minimum_size
	chip.queue_redraw()
	await get_tree().process_frame

	# Null-font guard on fallback pill: must not crash
	var pill: FightChip = auto_free(FightChip.new())
	pill.icon = null
	pill.short = "GuardTest"
	pill.count = "12"
	pill.fit_size(32)
	pill.size = pill.custom_minimum_size
	add_child(pill)
	pill._draw_fallback_pill(null, Rect2(Vector2.ZERO, pill.size))
	assert_true(is_instance_valid(pill) and not pill.is_queued_for_deletion(), "_draw_fallback_pill guards font == null cleanly")
	assert_eq(pill.short, "GuardTest", "_draw_fallback_pill leaves chip label state intact")


func test_fight_screen_mechanical_tooltips_accessibility_name_and_key_numbers_contrast() -> void:
	var fs: FightScreen = _make_fight_screen()
	var ce: Dictionary = _data().file("combat_engine")

	# Verify exact mechanical rule summaries for representative buffs, debuffs, and statuses
	var fire_buff: Dictionary = fs._stack_chip("A", "fire", {"n": 3.0, "until": 5000.0}, true)
	var fb_tip: Dictionary = fire_buff["tip"]
	assert_true(str(fb_tip.get("summary", "")).contains("+1.2% damage per stack"), "Fire buff tooltip cites +1.2% damage per stack")
	assert_true("\n".join(Array(fb_tip.get("lines", []))).contains("+3.6% damage"), "Fire buff tooltip shows live total for x3 stacks")

	var fire_debuff: Dictionary = fs._stack_chip("B", "fire", {"n": 2.0, "until": 5000.0}, false)
	assert_true(str(fire_debuff["tip"].get("summary", "")).contains("Fire tick damage each pulse"), "Fire debuff tooltip cites Fire tick damage")

	var bleed_chip: Dictionary = fs._status_chip("bleed", {"stacks": 2.0, "until": 4000.0})
	assert_true(str(bleed_chip["tip"].get("summary", "")).contains("Physical tick damage each pulse"), "Bleed tooltip cites Physical tick damage each pulse")

	var sundered_chip: Dictionary = fs._status_chip("sundered", {"stacks": 2.0, "until": 4000.0})
	assert_true(str(sundered_chip["tip"].get("summary", "")).contains("-150 resistance per stack"), "Sundered tooltip cites -150 resistance per stack")

	var silence_chip: Dictionary = fs._status_chip("silence", {"stacks": 1.0, "until": 3000.0})
	assert_true(str(silence_chip["tip"].get("summary", "")).contains("Blocks arts"), "Silence tooltip cites Blocks arts")

	# Every buff, debuff, and status in combat_engine.json produces a real rule (not generic boilerplate)
	var generic_stack: String = fs._tr("ui.fight.element_stacks_each_stack_strengthens_its_ho")
	var generic_status: String = fs._tr("ui.fight.a_status_on_this_side_status_catalogue")
	for el in ce.get("BUFF", {}):
		var s: String = str(fs._stack_chip("A", str(el), {"n": 1.0, "until": 5000.0}, true)["tip"].get("summary", ""))
		assert_true(s != "" and s != generic_stack, "BUFF %s has non-generic rule summary (got: %s)" % [str(el), s])
	for el in ce.get("DEBUFF", {}):
		var s: String = str(fs._stack_chip("B", str(el), {"n": 1.0, "until": 5000.0}, false)["tip"].get("summary", ""))
		assert_true(s != "" and s != generic_stack, "DEBUFF %s has non-generic rule summary (got: %s)" % [str(el), s])
	for sid in ce.get("STATUS", {}):
		var s: String = str(fs._status_chip(str(sid), {"stacks": 1.0, "until": 4000.0})["tip"].get("summary", ""))
		assert_true(s != "" and s != generic_status, "STATUS %s has non-generic rule summary (got: %s)" % [str(sid), s])

	# Screen-reader accessibility_name on chips & KeyNumbers warm antique-gold contrast on dark plates
	var fight := {
		"a": {"name": "You", "arts": [{"id": "cut", "cd": 2.0}]},
		"b": {"name": "Foe", "arts": [{"id": "stone", "cd": 3.0}]},
		"rows": [
			{"kind": "pulse", "t_ms": 0, "side": "A", "other": "", "art": "", "hit_kind": "", "values": [100.0, 50.0]},
			{"kind": "pulse", "t_ms": 0, "side": "B", "other": "", "art": "", "hit_kind": "", "values": [100.0, 50.0]},
			{"kind": "stacks", "t_ms": 500, "side": "A", "other": "A", "art": "fire", "hit_kind": "", "values": [3.0, 5000.0, 1.0]},
			{"kind": "status", "t_ms": 500, "side": "A", "other": "B", "art": "bleed", "hit_kind": "", "values": [4.0, 5000.0]},
		],
	}
	fs.open_fight(fight, "Practice")
	fs._seek(1000.0)
	var a_fire: FightChip = fs._cols["A"].buffs.get_child(0) as FightChip
	assert_eq(a_fire.accessibility_name, "Fire (buff, 3)", "FightChip sets screen-reader accessibility_name")
	var b_bleed: FightChip = fs._cols["B"].status.get_child(0) as FightChip
	assert_eq(b_bleed.accessibility_name, "Bleed (debuff, 4)", "Status FightChip sets screen-reader accessibility_name")

	var key_nums: HBoxContainer = fs.find_child("KeyNumbers", true, false) as HBoxContainer
	assert_true(key_nums != null, "KeyNumbers container exists")
	var checked_labels: int = 0
	for tile in key_nums.get_children():
		for lbl in tile.find_children("*", "Label", true, false):
			var l := lbl as Label
			if l.theme_type_variation == &"RowLabel":
				assert_eq(l.get_theme_color("font_color"), Color("#C9A25A"), "KeyNumbers label %s uses warm antique-gold (#C9A25A)" % l.text)
				checked_labels += 1
	assert_eq(checked_labels, 4, "all 4 KeyNumbers labels verified with warm antique-gold (#C9A25A)")


func test_short_screen_1280x720_chip_trays_keep_titles_above_and_scale_to_26px() -> void:
	var fs: FightScreen = auto_free(FightScreen.new())
	fs.set_anchors_preset(Control.PRESET_TOP_LEFT)
	fs.configure(_data().file("ui_hud").get("fight_screen", {}))
	fs.size = Vector2(1280, 720)
	add_child(fs)
	var fight := {
		"a": {"name": "You", "arts": [{"id": "cut", "cd": 2.0}]},
		"b": {"name": "Foe", "arts": [{"id": "stone", "cd": 3.0}]},
		"rows": [
			{"kind": "pulse", "t_ms": 0, "side": "A", "other": "", "art": "", "hit_kind": "", "values": [100.0, 50.0]},
			{"kind": "pulse", "t_ms": 0, "side": "B", "other": "", "art": "", "hit_kind": "", "values": [100.0, 50.0]},
			{"kind": "stacks", "t_ms": 500, "side": "A", "other": "A", "art": "fire", "hit_kind": "", "values": [2.0, 5000.0, 1.0]},
			{"kind": "stacks", "t_ms": 500, "side": "A", "other": "A", "art": "water", "hit_kind": "", "values": [2.0, 5000.0, 1.0]},
			{"kind": "stacks", "t_ms": 500, "side": "A", "other": "A", "art": "earth", "hit_kind": "", "values": [2.0, 5000.0, 1.0]},
			{"kind": "stacks", "t_ms": 500, "side": "A", "other": "A", "art": "metal", "hit_kind": "", "values": [2.0, 5000.0, 1.0]},
			{"kind": "stacks", "t_ms": 500, "side": "A", "other": "A", "art": "wind", "hit_kind": "", "values": [2.0, 5000.0, 1.0]},
		],
	}
	fs.open_fight(fight, "Practice")
	fs._seek(1000.0)
	await get_tree().process_frame
	await get_tree().process_frame

	var col_a: Dictionary = fs._cols["A"]
	for pair_k in [["buffs", "buffs_title"], ["debuffs", "debuffs_title"], ["status", "status_title"]]:
		var flow: HFlowContainer = col_a[pair_k[0]] as HFlowContainer
		var t_lbl: Label = col_a[pair_k[1]] as Label
		var title_host: Node = t_lbl.get_parent()
		var title_above_in_vbox: bool = (
			title_host is VBoxContainer
			or (title_host is HBoxContainer and title_host.get_parent() is VBoxContainer)
		)
		assert_true(title_above_in_vbox, "1280x720 %s keeps title ABOVE flow in VBoxContainer" % pair_k[0])
		assert_eq(t_lbl.get_theme_font_size("font_size"), 11, "1280x720 %s title uses compact 11px font" % pair_k[0])
		assert_eq(flow.get_theme_constant("h_separation"), 4, "1280x720 %s flow h_separation is 4" % pair_k[0])
		assert_eq(flow.get_theme_constant("v_separation"), 4, "1280x720 %s flow v_separation is 4" % pair_k[0])
		assert_near(flow.custom_minimum_size.y, float(26 + FightChip.COUNT_BAND_H), 0.5,
			"1280x720 %s flow pre-reserves 26 + COUNT_BAND_H (42px) height even when empty" % pair_k[0])

	var buffs_flow: HFlowContainer = col_a["buffs"] as HFlowContainer
	assert_eq(buffs_flow.get_child_count(), 5, "5 element buffs rendered")
	var first_y: float = (buffs_flow.get_child(0) as Control).position.y
	for ch in buffs_flow.get_children():
		var fc := ch as FightChip
		assert_eq(fc.custom_minimum_size, Vector2(26, 42), "1280x720 iconed chip scales to 26x42")
		assert_near(fc.position.y, first_y, 1.0, "all 5 chips fit cleanly on 1 row at 1280x720")
