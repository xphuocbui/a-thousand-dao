extends DaoTestSuite
## Unit tests for Story m1-mk-009 AC-1 (market.md Rule 2, Formula F5, AC-MK-10a, AC-UX-MK-07):
## - Lossless F5 decompose_lt across all 13 AC-MK-10a vectors in VI & EN (Full Graded, Z1 Compact Graded exact
##   integer tenths, Full Plain, Z1 Plain, 0 guard)
## - ui_windows.json registration (spirit_stone_format, widths.market/barter, kind_order) & PlayerSettings instance API
## - ui_hud.json resource_box_width_compact == 112 & ResourceBox compact 60/52 px budget with direct 32x32 socket
## - GameWindow.lock_badge() 16 px font size & TooltipLayer CanvasLayer elevation above OptionButton popups
## - Structured Breakdown.to_dict().steps formatting via HudReadouts.format_breakdown_steps()

const _WIN_CFG := "res://assets/data/ui_windows.json"
const _HUD_CFG := "res://assets/data/ui_hud.json"


static func _load_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	return parsed as Dictionary if parsed is Dictionary else {}


func before_test() -> void:
	HudReadouts.set_active_loc(TestFixtures.test_loc("en"))


func after_test() -> void:
	HudReadouts.set_active_loc(null)


func test_ac_mk_10a_decompose_lt_all_13_vectors_vi_and_en() -> void:
	# Exact 13 test vectors from AC-MK-10a:
	# [val, vi_full_graded, en_full_graded, vi_z1_graded, en_z1_graded]
	var vectors: Array = [
		[0, "0 Hạ", "0 Lower", "0H", "0L"],
		[67, "67 Hạ", "67 Lower", "67H", "67L"],
		[-125, "-1 Trung 25 Hạ", "-1 Mid 25 Lower", "-1,2Tr", "-1.2M"],
		[456, "4 Trung 56 Hạ", "4 Mid 56 Lower", "4,5Tr", "4.5M"],
		[4567, "45 Trung 67 Hạ", "45 Mid 67 Lower", "45Tr", "45M"],
		[9999, "99 Trung 99 Hạ", "99 Mid 99 Lower", "99Tr", "99M"],
		[99999, "9 Thượng 99 Trung 99 Hạ", "9 High 99 Mid 99 Lower", "9,9Th", "9.9H"],
		[234567, "23 Thượng 45 Trung 67 Hạ", "23 High 45 Mid 67 Lower", "23Th", "23H"],
		[999999, "99 Thượng 99 Trung 99 Hạ", "99 High 99 Mid 99 Lower", "99Th", "99H"],
		[1000050, "1 Cực 50 Hạ", "1 Supreme 50 Lower", "1C", "1S"],
		[1234567, "1 Cực 23 Thượng 45 Trung 67 Hạ", "1 Supreme 23 High 45 Mid 67 Lower", "1,2C", "1.2S"],
		[999999999, "999 Cực 99 Thượng 99 Trung 99 Hạ", "999 Supreme 99 High 99 Mid 99 Lower", "999C", "999S"],
		[1000000000, "1000 Cực", "1000 Supreme", "1kC", "1kS"],
	]
	for row in vectors:
		var val: int = int(row[0])
		var parts: Dictionary = HudReadouts.decompose_lt_parts(float(val), val < 0)
		var recon: int = 1000000 * int(parts.cuc) + 10000 * int(parts.thuong) + 100 * int(parts.trung) + int(parts.ha)
		assert_eq(recon, absi(val), "lossless 4-tuple reconstruction for %d" % val)

		var vi_full: String = HudReadouts.decompose_lt(float(val), "graded", false, false, "vi")
		var en_full: String = HudReadouts.decompose_lt(float(val), "graded", false, false, "en")
		assert_eq(vi_full, str(row[1]), "VI Full Graded for %d" % val)
		assert_eq(en_full, str(row[2]), "EN Full Graded for %d" % val)
		assert_true(vi_full != "" and en_full != "", "never empty string for %d" % val)

		var is_signed: bool = val < 0
		var vi_z1: String = HudReadouts.decompose_lt(float(val), "graded", is_signed, true, "vi")
		var en_z1: String = HudReadouts.decompose_lt(float(val), "graded", is_signed, true, "en")
		assert_eq(vi_z1, str(row[3]), "VI Z1 Compact Graded for %d" % val)
		assert_eq(en_z1, str(row[4]), "EN Z1 Compact Graded for %d" % val)
		if val >= 0:
			assert_true(vi_z1.length() <= 5, "VI Z1 Compact Graded <= 5 chars (%s)" % vi_z1)
			assert_true(en_z1.length() <= 4, "EN Z1 Compact Graded <= 4 chars (%s)" % en_z1)

	# Plain mode zero guard & locale grouping
	assert_eq(HudReadouts.decompose_lt(0.0, "plain", false, false, "vi", true), "0 linh thạch")
	assert_eq(HudReadouts.decompose_lt(0.0, "plain", false, false, "en", true), "0 Spirit Stones")
	assert_eq(HudReadouts.decompose_lt(0.0, "plain", false, true, "vi"), "0")
	assert_eq(HudReadouts.decompose_lt(124500.0, "plain", false, false, "vi", true), "124.500 linh thạch")
	assert_eq(HudReadouts.decompose_lt(124500.0, "plain", false, false, "en", true), "124,500 Spirit Stones")
	assert_eq(HudReadouts.decompose_lt(125.0, "graded", true, false, "en"), "+1 Mid 25 Lower")

	# Tooltip helper always prints BOTH exact integer and full 4-tier breakdown
	var tip_str: String = HudReadouts.format_stones_tooltip(1234567.0, "vi")
	assert_true(tip_str.contains("1.234.567 linh thạch"), "tooltip shows exact VI grouped integer")
	assert_true(tip_str.contains("1 Cực 23 Thượng 45 Trung 67 Hạ"), "tooltip shows full 4-tier breakdown")


func test_ui_windows_and_hud_json_registrations_and_player_settings() -> void:
	var wcfg: Dictionary = _load_json(_WIN_CFG)
	var widths: Dictionary = Dictionary(wcfg.get("widths", {}))
	assert_near(float(widths.get("market", 0.0)), 0.62, 1e-6, "market width == 0.62")
	assert_near(float(widths.get("barter", 0.0)), 0.62, 1e-6, "barter width == 0.62")

	var sdefs: Dictionary = Dictionary(wcfg.get("settings", {}))
	assert_true(sdefs.has("spirit_stone_format"), "spirit_stone_format registered in ui_windows.json settings")
	var sf_def: Dictionary = Dictionary(sdefs.get("spirit_stone_format", {}))
	assert_eq(str(sf_def.get("default", "")), "plain")
	assert_eq(Array(sf_def.get("options", [])), ["plain", "graded"])

	# Verify beast_egg / insect_brood sit between talisman (Phù lục) and herb (Linh thảo)
	var ko: Array = Array(Dictionary(wcfg.get("inventory", {})).get("kind_order", []))
	var keys: Array = ko.map(func(p): return str(p[0]))
	var i_tal: int = keys.find("talisman")
	var i_egg: int = keys.find("beast_egg")
	var i_brood: int = keys.find("insect_brood")
	var i_herb: int = keys.find("herb")
	assert_true(i_tal >= 0 and i_tal < i_egg and i_egg < i_brood and i_brood < i_herb,
		"beast_egg and insect_brood sit between Phù lục and Linh thảo in kind_order")

	# PlayerSettings instance API persists and clamps cleanly
	var tmp_path: String = "user://test_spirit_stone_settings.cfg"
	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))
	var ps := PlayerSettings.new(sdefs, tmp_path)
	assert_eq(str(ps.value("spirit_stone_format")), "plain")
	var emitted: Array = []
	ps.changed.connect(func(k: String, v: Variant): emitted.append([k, v]))
	ps.set_value("spirit_stone_format", "graded")
	assert_eq(str(ps.value("spirit_stone_format")), "graded")
	assert_eq(emitted, [["spirit_stone_format", "graded"]])
	# Reload from disk verifies persistence
	var ps2 := PlayerSettings.new(sdefs, tmp_path)
	assert_eq(str(ps2.value("spirit_stone_format")), "graded")
	# Invalid value clamps back to default "plain"
	ps2.set_value("spirit_stone_format", "invalid_mode")
	assert_eq(str(ps2.value("spirit_stone_format")), "plain")
	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))

	# GameMenu Settings page renders Option_spirit_stone_format synced with PlayerSettings
	var menu: GameMenu = auto_free(GameMenu.new())
	add_child(menu)
	menu.settings = ps
	menu.open_menu("settings")
	var opt: OptionButton = menu.find_child("Option_spirit_stone_format", true, false) as OptionButton
	assert_true(opt != null, "GameMenu Settings exposes Option_spirit_stone_format")
	assert_eq(opt.item_count, 2)


func test_compact_resource_box_budget_lock_badge_16px_and_tooltip_canvas_layer() -> void:
	var hcfg: Dictionary = _load_json(_HUD_CFG)
	assert_eq(int(hcfg.get("resource_box_width_compact", 0)), 112, "ui_hud.json resource_box_width_compact == 112")

	var box: ResourceBox = auto_free(ResourceBox.new("Linh thạch", "◆", 112.0))
	add_child(box)
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var tex := ImageTexture.create_from_image(img)
	box.set_art(tex, tex, 32.0)
	box.set_compact(true)
	box.set_width(112.0)
	assert_near(box.text_budget_px(12.0), 52.0, 0.01, "compact ResourceBox has exact 52 px text budget (60 px chrome)")

	# GameWindow.lock_badge() raised from 12 -> 16 px
	var badge: PanelContainer = auto_free(GameWindow.lock_badge({"title": "Locked"}))
	add_child(badge)
	var lbl: Label = badge.find_child("LockLabel", true, false) as Label
	assert_true(lbl != null)
	assert_eq(lbl.get_theme_font_size(&"font_size"), 16, "GameWindow.lock_badge() renders 16 px font")

	# TooltipLayer elevated onto a high CanvasLayer above OptionButton popups
	var host: Node = auto_free(Node.new())
	add_child(host)
	var tips := TooltipLayer.new()
	var cl: CanvasLayer = TooltipLayer.host_in_canvas_layer(host, tips)
	assert_true(cl != null and tips.canvas_layer() == cl, "TooltipLayer is hosted inside CanvasLayer")
	assert_true(cl.layer >= TooltipLayer.CANVAS_LAYER and cl.layer > 1024, "CanvasLayer sits strictly above OptionButton popups")


func test_structured_breakdown_steps_formatter() -> void:
	var bd := Breakdown.new("Sell price")
	bd.base("Base value", 100.0)
	bd.mul("Retail sell ratio", 0.60)
	bd.add_pct("Presence", 10.0)
	bd.clamp_to(-INF, 50.0, "Capped at 0.792× max retail ratio", "ceil")
	var lines: Array[String] = HudReadouts.format_breakdown_steps(bd.to_dict(), "plain", true, "en")
	assert_eq(lines.size(), 4)
	assert_true(lines[0].contains("Base value: 100"))
	assert_true(lines[2].contains("+10.0%"))
	assert_true(lines[3].contains("Capped at 0.792× max retail ratio"))
