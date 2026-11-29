extends DaoTestSuite
## RosewoodTheme (design/art/art-bible.md 7.10-7.12, 8.7): the theme is built from ui_hud.json "theme" and the cut
## kit; panels and plaques are nine-slice textures at 1x with the kit's margins halved; text defaults to ink for
## parchment; numbers use tabular figures; every state comes from one texture; a missing asset is reported and falls
## back to a flat style instead of failing silently.


static func _cfg() -> Dictionary:
	var gd := GameData.load_from("res://assets/data")
	return gd.file("ui_hud").get("theme", {})


func test_panels_and_plaques_are_kit_textures_with_halved_margins() -> void:
	var built: Dictionary = RosewoodTheme.build(_cfg())
	assert_eq(built.errors.size(), 0, "every kit texture and font loads (errors: %s)" % str(built.errors))
	var t: Theme = built.theme
	var kit: Dictionary = RosewoodTheme.load_kit("res://assets/ui/kit.json", PackedStringArray()).pieces
	var win: StyleBox = t.get_stylebox(&"panel", &"WindowPanel")
	assert_true(win is StyleBoxTexture, "the window panel is the frame texture")
	assert_eq((win as StyleBoxTexture).texture_margin_left, float(kit.frame_window.margins[0]) / 2.0, "the 1x margin is half the 2x one")
	assert_true((win as StyleBoxTexture).draw_center, "a window draws its parchment body")
	assert_true(not (t.get_stylebox(&"panel", &"BoardPanel") as StyleBoxTexture).draw_center, "a board panel is the frame only")
	assert_true(str((t.get_stylebox(&"normal", &"Button") as StyleBoxTexture).texture.resource_path).ends_with("plaque_wood_1x.png"),
		"buttons are the wood plaque at 1x")
	assert_true(str((t.get_stylebox(&"normal", &"CommitButton") as StyleBoxTexture).texture.resource_path).ends_with("plaque_cinnabar_1x.png"),
		"commit buttons are the cinnabar plaque")


func test_states_come_from_one_texture_and_text_is_ink_with_tabular_digits() -> void:
	var t: Theme = RosewoodTheme.build(_cfg()).theme
	var normal: StyleBoxTexture = t.get_stylebox(&"normal", &"Button")
	var hover: StyleBoxTexture = t.get_stylebox(&"hover", &"Button")
	var pressed: StyleBoxTexture = t.get_stylebox(&"pressed", &"Button")
	assert_eq(hover.texture, normal.texture, "hover reuses the plaque")
	assert_true(hover.modulate_color.r > 1.0, "hover brightens it")
	assert_true(pressed.modulate_color.r < 1.0 and pressed.content_margin_top > normal.content_margin_top, "pressed is darker and 1 px lower")
	assert_eq(t.get_color(&"font_color", &"Label"), Color("#2B2118"), "text defaults to ink, for parchment")
	assert_eq(t.get_color(&"font_color", &"WoodLabel"), Color("#E8D9B5"), "bone on wood")
	var f: FontVariation = t.default_font
	var tnum: int = TextServerManager.get_primary_interface().name_to_tag("tnum")
	assert_eq(int(f.opentype_features.get(tnum, 0)), 1, "the default font uses tabular figures")
	var w1: float = f.get_string_size("1", HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x
	var w8: float = f.get_string_size("8", HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x
	assert_eq(w1, w8, "so a 1 and an 8 are the same width")


func test_a_missing_kit_is_reported_and_falls_back_to_flat_styles() -> void:
	var cfg: Dictionary = _cfg().duplicate(true)
	cfg["kit"] = "res://assets/ui/no_such_kit.json"
	cfg["paper_texture"] = "res://assets/ui/textures/no_such.png"
	var built: Dictionary = RosewoodTheme.build(cfg)
	assert_true(Array(built.errors).any(func(e): return str(e).contains("no_such_kit.json")), "the missing manifest is named")
	assert_true(Array(built.errors).any(func(e): return str(e).contains("no_such.png")), "so is the missing texture")
	assert_true(built.theme.get_stylebox(&"panel", &"WindowPanel") is StyleBoxFlat, "the window falls back to a flat panel")
	assert_true(built.theme.get_stylebox(&"normal", &"Button") is StyleBoxFlat, "and the plaque to a flat button")


func test_scrollbars_have_visible_brass_thumbs_and_tracks_on_paper_and_wood() -> void:
	for surface in ["paper", "wood"]:
		var t: Theme = RosewoodTheme.build(_cfg(), {}, surface).theme
		var v_scroll: StyleBoxFlat = t.get_stylebox(&"scroll", &"VScrollBar") as StyleBoxFlat
		var v_grab: StyleBoxFlat = t.get_stylebox(&"grabber", &"VScrollBar") as StyleBoxFlat
		var v_hi: StyleBoxFlat = t.get_stylebox(&"grabber_highlight", &"VScrollBar") as StyleBoxFlat
		var h_scroll: StyleBoxFlat = t.get_stylebox(&"scroll", &"HScrollBar") as StyleBoxFlat
		assert_true(v_scroll != null and v_grab != null and v_hi != null and h_scroll != null, "%s scrollbar styleboxes built" % surface)
		assert_true(v_scroll.content_margin_left + v_scroll.content_margin_right >= 8.0, "%s VScrollBar track is 8+ px wide" % surface)
		assert_true(v_grab.content_margin_left + v_grab.content_margin_right >= 8.0, "%s VScrollBar thumb is 8+ px wide" % surface)
		assert_true(h_scroll.content_margin_top + h_scroll.content_margin_bottom >= 8.0, "%s HScrollBar track is 8+ px tall" % surface)
		assert_eq(v_grab.bg_color, Color("#9E7C40"), "%s thumb uses antique brass" % surface)
		assert_eq(v_hi.bg_color, Color("#C9A25A"), "%s hover thumb brightens to brass" % surface)


func test_link_buttons_default_to_high_contrast_cinnabar_on_parchment_and_light_cinnabar_on_wood() -> void:
	var paper_t: Theme = RosewoodTheme.build(_cfg(), {}, "paper").theme
	var wood_t: Theme = RosewoodTheme.build(_cfg(), {}, "wood").theme
	assert_eq(paper_t.get_color(&"font_color", &"LinkButton"), Color("#84191B"), "paper links default to dark cinnabar")
	assert_true(paper_t.get_color(&"font_color", &"LinkButton").get_luminance() < 0.2, "high contrast against parchment")
	assert_eq(wood_t.get_color(&"font_color", &"LinkButton"), Color("#E88A78"), "wood links default to light cinnabar")


static func _srgb_luminance(col: Color) -> float:
	var lin := func(ch: float) -> float: return ch / 12.92 if ch <= 0.03928 else pow((ch + 0.055) / 1.055, 2.4)
	return 0.2126 * lin.call(col.r) + 0.7152 * lin.call(col.g) + 0.0722 * lin.call(col.b)


static func _contrast_ratio(a: Color, b: Color) -> float:
	var la: float = _srgb_luminance(a)
	var lb: float = _srgb_luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


func test_focus_ring_uses_art_bible_double_ring_bone_outer_ink_inner() -> void:
	for surface in ["paper", "wood"]:
		var t: Theme = RosewoodTheme.build(_cfg(), {}, surface).theme
		for type in [&"Button", &"CommitButton", &"TextButton", &"LinkButton", &"LineEdit", &"ItemList", &"Tree"]:
			var sb: StyleBoxTexture = t.get_stylebox(&"focus", type) as StyleBoxTexture
			assert_true(sb != null and sb.texture != null, "%s %s focus uses 9-slice StyleBoxTexture" % [surface, str(type)])
			var img: Image = sb.texture.get_image()
			var outer_px: Color = img.get_pixel(8, 0)
			var inner_px: Color = img.get_pixel(8, 2)
			var center_px: Color = img.get_pixel(8, 8)
			assert_eq(outer_px, Color("#E8D9B5"), "%s %s outer focus ring is warm bone, never pure white" % [surface, str(type)])
			assert_eq(inner_px, Color("#1C120C"), "%s %s inner focus ring is dark ink #1C120C" % [surface, str(type)])
			assert_near(center_px.a, 0.0, 0.01, "%s %s focus ring center is transparent" % [surface, str(type)])


func test_disabled_button_text_on_parchment_meets_contrast_floor_and_illustrated_hairlines() -> void:
	var paper_t: Theme = RosewoodTheme.build(_cfg(), {}, "paper").theme
	var off_sb: StyleBoxFlat = paper_t.get_stylebox(&"disabled", &"Button") as StyleBoxFlat
	assert_true(off_sb != null, "disabled paper button uses recessed StyleBoxFlat")
	var fg: Color = paper_t.get_color(&"font_disabled_color", &"Button")
	var ratio: float = _contrast_ratio(fg, off_sb.bg_color)
	assert_true(ratio >= 3.5, "disabled parchment button contrast %.2f >= 3.5:1" % ratio)
	# Illustrated ground & insets use recessed parchment #D9C9A3 with 1px sepia hairline, preserving all tile child names
	var host: Control = auto_free(Control.new())
	add_child(host)
	var g: VBoxContainer = Illustrated.ground(host)
	var ground_sb: StyleBoxFlat = (g.get_parent() as PanelContainer).get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(ground_sb.bg_color, Color("#D9C9A3"), "Illustrated.ground uses subtly recessed parchment")
	assert_eq(ground_sb.border_width_left, 1, "Illustrated.ground uses crisp 1px hairline border")
	assert_eq(ground_sb.border_color, Color("#7A5C38"), "Illustrated.ground uses muted antique-brass/sepia hairline")
	var tile: PanelContainer = Illustrated.tile(PlaceholderArt.texture(), "Upkeep", "40", "per season")
	g.add_child(tile)
	assert_true(tile.find_child("TileIcon", true, false) != null, "TileIcon name preserved")
	assert_true(tile.find_child("TileLabel", true, false) != null, "TileLabel name preserved")
	assert_true(tile.find_child("TileValue", true, false) != null, "TileValue name preserved")
	assert_true(tile.find_child("TileNote", true, false) != null, "TileNote name preserved")


func test_popup_menu_radio_and_check_icons_are_high_contrast_on_rosewood() -> void:
	for surface in ["paper", "wood"]:
		var t: Theme = RosewoodTheme.build(_cfg(), {}, surface).theme
		var pop: StyleBoxFlat = t.get_stylebox(&"panel", &"PopupMenu") as StyleBoxFlat
		assert_true(pop != null, "%s PopupMenu has StyleBoxFlat panel" % surface)
		var bg := Color(pop.bg_color.r, pop.bg_color.g, pop.bg_color.b, 1.0)

		for icon_name in [&"radio_unchecked", &"radio_checked", &"unchecked", &"checked"]:
			assert_true(t.has_icon(icon_name, &"PopupMenu"), "%s PopupMenu defines %s icon" % [surface, str(icon_name)])
			var tex: Texture2D = t.get_icon(icon_name, &"PopupMenu")
			assert_true(tex != null and tex.get_image() != null, "%s PopupMenu %s has valid image" % [surface, str(icon_name)])

		var radio_off_px: Color = t.get_icon(&"radio_unchecked", &"PopupMenu").get_image().get_pixel(7, 2)
		assert_eq(radio_off_px, RosewoodTheme.POPUP_ICON_UNCHECKED, "%s radio_unchecked uses warm antique-brass/bone #9C8356" % surface)
		assert_true(_contrast_ratio(radio_off_px, bg) >= 4.5,
			"%s radio_unchecked contrast %.2f >= 4.5:1 against rosewood" % [surface, _contrast_ratio(radio_off_px, bg)])

		var radio_on_img: Image = t.get_icon(&"radio_checked", &"PopupMenu").get_image()
		var radio_on_ring: Color = radio_on_img.get_pixel(7, 2)
		var radio_on_dot: Color = radio_on_img.get_pixel(7, 7)
		assert_eq(radio_on_ring, RosewoodTheme.POPUP_ICON_CHECKED_RING, "%s radio_checked ring uses antique-brass #C9A25A" % surface)
		assert_eq(radio_on_dot, RosewoodTheme.POPUP_ICON_CHECKED_MARK, "%s radio_checked center uses warm bone #E8D9B5" % surface)
		assert_true(_contrast_ratio(radio_on_ring, bg) >= 4.5, "%s radio_checked ring contrast >= 4.5:1" % surface)
		assert_true(_contrast_ratio(radio_on_dot, bg) >= 4.5, "%s radio_checked dot contrast >= 4.5:1" % surface)

		var check_off_px: Color = t.get_icon(&"unchecked", &"PopupMenu").get_image().get_pixel(7, 2)
		assert_eq(check_off_px, RosewoodTheme.POPUP_ICON_UNCHECKED, "%s unchecked uses warm antique-brass/bone #9C8356" % surface)
		assert_true(_contrast_ratio(check_off_px, bg) >= 4.5,
			"%s unchecked contrast %.2f >= 4.5:1 against rosewood" % [surface, _contrast_ratio(check_off_px, bg)])

		var check_on_img: Image = t.get_icon(&"checked", &"PopupMenu").get_image()
		var check_on_edge: Color = check_on_img.get_pixel(7, 2)
		var check_on_mark: Color = check_on_img.get_pixel(6, 10)
		assert_eq(check_on_edge, RosewoodTheme.POPUP_ICON_CHECKED_RING, "%s checked border uses antique-brass #C9A25A" % surface)
		assert_eq(check_on_mark, RosewoodTheme.POPUP_ICON_CHECKED_MARK, "%s checked mark uses warm bone #E8D9B5" % surface)
		assert_true(_contrast_ratio(check_on_mark, bg) >= 4.5, "%s checked mark contrast >= 4.5:1" % surface)

