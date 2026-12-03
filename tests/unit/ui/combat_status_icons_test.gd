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
	if _gd == null:
		_gd = GameData.load_from("res://assets/data")
	return _gd


func _make_fight_screen() -> FightScreen:
	var fs: FightScreen = auto_free(FightScreen.new())
	var fcfg: Dictionary = _data().file("ui_hud").get("fight_screen", {})
	fs.configure(fcfg)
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
	var s := GameSession.new(gd, llm, TestFixtures.tree())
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
