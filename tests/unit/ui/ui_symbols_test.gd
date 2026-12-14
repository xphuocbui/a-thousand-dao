extends DaoTestSuite
## Unit tests for Wave 0A: UiSymbols registry & BBCode expansion, RosewoodTheme 64x64 element icons & ornament
## styleboxes, safe WindowUiHelpers RichTextLabel/pill/banner/filigree builders, and ui_windows.json asset wiring.

const _UI := preload("res://src/ui/windows/window_ui_helpers.gd")


func after_test() -> void:
	UiSymbols.set_colourblind(false)
	super()


func test_all_registry_paths_exist_on_disk() -> void:
	var syms: Dictionary = UiSymbols.all_symbol_paths()
	assert_int(syms.size()).is_greater_equal(130)
	for k in syms:
		var p: String = str(syms[k])
		assert_true(ResourceLoader.exists(p), "symbols[%s] exists on disk: %s" % [str(k), p])

	var cbs: Dictionary = UiSymbols.all_cb_paths()
	assert_int(cbs.size()).is_greater_equal(24)
	for k in cbs:
		var p: String = str(cbs[k])
		assert_true(ResourceLoader.exists(p), "cb_variants[%s] exists on disk: %s" % [str(k), p])

	var orns: Dictionary = UiSymbols.all_ornaments()
	assert_int(orns.size()).is_equal(6)
	for k in orns:
		var entry: Dictionary = Dictionary(orns[k])
		for scale_k in ["1x", "2x"]:
			var p: String = str(entry.get(scale_k, ""))
			assert_true(ResourceLoader.exists(p), "ornaments[%s][%s] exists on disk: %s" % [str(k), scale_k, p])


func test_tex_dynamic_prefixes_and_colourblind_variants() -> void:
	var lt1: Texture2D = UiSymbols.tex("linh_thach")
	var lt2: Texture2D = UiSymbols.tex("lt")
	assert_object(lt1).is_not_null()
	assert_eq(lt1, lt2, "aliases share the same cached Texture2D")
	assert_eq(UiSymbols.path("no_such_symbol_xyz"), "", "missing symbol returns empty path")
	assert_object(UiSymbols.tex("no_such_symbol_xyz")).is_null()

	assert_eq(UiSymbols.path("hoa", false), "res://assets/icons/symbols/elem_hoa.png")
	assert_eq(UiSymbols.path("hoa", true), "res://assets/icons/symbols/elem_hoa_cb.png")
	assert_eq(UiSymbols.path("elem:moc", true), "res://assets/icons/symbols/elem_moc_cb.png")
	assert_eq(UiSymbols.path("sym_positive_up", false), "res://assets/icons/symbols/sym_positive_up.png")
	assert_eq(UiSymbols.path("sym_positive_up", true), "res://assets/icons/symbols/sym_positive_up_cb.png")
	assert_eq(UiSymbols.path("negative_down", true), "res://assets/icons/symbols/sym_negative_down_cb.png")

	for dyn_id in [
		"elem:kim",
		"realm:0",
		"realm:4",
		"trait:alchemist",
		"building:alchemy_hall",
		"status:bleed",
		"buff:fire",
		"debuff:wood",
		"ward:common_ward",
		"good:anh_tam_lien",
		"item:artifact_an",
		"art:seed-of-spring",
		"tech:red-sun-scripture",
		"insect:bich_doc",
		"place_kind:market",
		"gp:alchemy_hall",
	]:
		var dp: String = UiSymbols.path(dyn_id)
		assert_true(dp != "" and ResourceLoader.exists(dp), "dynamic prefix resolves: %s -> %s" % [dyn_id, dp])

	assert_eq(UiSymbols.path("trait:nonexistent_trait_xyz"), "")
	assert_object(UiSymbols.ornament_tex("divider_brass_filigree", true)).is_not_null()
	assert_object(UiSymbols.ornament_tex("divider_brass_filigree", false)).is_not_null()
	assert_object(UiSymbols.ornament_tex("nonexistent_ornament")).is_null()


func test_realm_term_and_window_icon_helpers() -> void:
	assert_eq(UiSymbols.realm_id(-1), "realm_luyen_khi")
	assert_eq(UiSymbols.realm_id(0), "realm_luyen_khi")
	assert_eq(UiSymbols.realm_id(1), "realm_truc_co")
	assert_eq(UiSymbols.realm_id(2), "realm_ket_dan")
	assert_eq(UiSymbols.realm_id(3), "realm_nguyen_anh")
	assert_eq(UiSymbols.realm_id(4), "realm_hoa_than")
	assert_eq(UiSymbols.realm_id(99), "realm_hoa_than")
	for ri in 5:
		assert_object(UiSymbols.realm_tex(ri)).is_not_null()

	assert_eq(UiSymbols.realm_id_from_text("Luyện Khí Tầng 3"), "realm_luyen_khi")
	assert_eq(UiSymbols.realm_id_from_text("Qi Refining"), "realm_luyen_khi")
	assert_eq(UiSymbols.realm_id_from_text("Trúc Cơ Sơ Kỳ"), "realm_truc_co")
	assert_eq(UiSymbols.realm_id_from_text("Foundation Establishment"), "realm_truc_co")
	assert_eq(UiSymbols.realm_id_from_text("Kết Đan"), "realm_ket_dan")
	assert_eq(UiSymbols.realm_id_from_text("Core Formation"), "realm_ket_dan")
	assert_eq(UiSymbols.realm_id_from_text("Nguyên Anh"), "realm_nguyen_anh")
	assert_eq(UiSymbols.realm_id_from_text("Nascent Soul"), "realm_nguyen_anh")
	assert_eq(UiSymbols.realm_id_from_text("Hóa Thần"), "realm_hoa_than")
	assert_eq(UiSymbols.realm_id_from_text("Deity Transformation"), "realm_hoa_than")
	assert_eq(UiSymbols.realm_id_from_text("Unknown Stage"), "")

	for tk in ["linh_thach", "linh_khi", "dong_phu", "tu_vi", "dot_pha", "binh_canh", "canh_gioi", "luyen_khi", "tho_nguyen", "mua", "linh_can"]:
		var sid: String = UiSymbols.term_icon_id(tk)
		assert_true(sid != "" and UiSymbols.tex(sid) != null, "term_icon_id(%s) -> %s loads" % [tk, sid])
	assert_eq(UiSymbols.term_icon_id("unknown_entity_42", "sect"), "win_sect")
	assert_eq(UiSymbols.term_icon_id("unknown_entity_42", "place"), "win_places")

	for wk in [
		"character", "inventory", "relationships", "sect", "province", "provinces", "economy",
		"quests", "rankings", "news", "places", "dao_do", "abode", "codex", "beasts", "wiki",
		"market", "barter", "refining", "talismans", "auction", "tribulation", "succession", "person"
	]:
		var wid: String = UiSymbols.window_icon_id(wk)
		assert_true(wid != "" and UiSymbols.tex(wid) != null, "window_icon_id(%s) -> %s loads" % [wk, wid])


func test_bb_escape_expand_and_stat_bb() -> void:
	assert_eq(UiSymbols.icon_px(10), 14)
	assert_eq(UiSymbols.icon_px(16), 18)
	assert_eq(UiSymbols.icon_px(30), 28)
	assert_eq(UiSymbols.escape_bbcode("[url=x]hi[/url]"), "[lb]url=x]hi[lb]/url]")

	var lt_bb: String = UiSymbols.bb("linh_thach", 18)
	assert_eq(lt_bb, "[img width=18 height=18 valign=center]res://assets/icons/hud/res_linh_thach.png[/img]")
	assert_eq(UiSymbols.bb("missing_symbol_id", 18), "")

	var ex_paper: String = UiSymbols.expand("{sym:linh_thach} {good:+50} [raw]", 16, true, false)
	assert_true(ex_paper.contains("res://assets/icons/hud/res_linh_thach.png"), "colon token expanded")
	assert_true(ex_paper.contains("[color=#14523B]+50[/color]"), "paper good colour applied")
	assert_true(ex_paper.contains("[lb]raw]"), "raw brackets escaped before expansion")

	var ex_wood_cb: String = UiSymbols.expand("{sym_hp} {good:+10} {bad:-5} {gold:100} {b:Bold}", 15, false, true)
	assert_true(ex_wood_cb.contains("res://assets/icons/symbols/sym_hp.png"), "underscore sym token expanded")
	assert_true(ex_wood_cb.contains("[color=#5EC2F5]+10[/color]"), "wood CB good colour applied")
	assert_true(ex_wood_cb.contains("[color=#FF9E44]-5[/color]"), "wood CB bad colour applied")
	assert_true(ex_wood_cb.contains("[color=#C9A25A]100[/color]"), "wood gilt/brass colour applied")
	assert_true(ex_wood_cb.contains("[b]Bold[/b]"), "bold tag expanded")

	var sb_txt: String = UiSymbols.stat_bb("sym_atk", "+15 [buff]", 15, UiSymbols.good_hex(true, false))
	assert_true(sb_txt.contains("sym_atk.png") and sb_txt.contains("[color=#14523B]+15 [lb]buff][/color]"))


func test_auto_decorate_line_icons_and_deltas() -> void:
	var explicit: String = UiSymbols.auto_decorate_line("{sym:lt} {good:+25}", 14, true, false)
	assert_true(explicit.contains("res_linh_thach.png") and explicit.contains("[color=#14523B]+25[/color]"))

	var en_line: String = UiSymbols.auto_decorate_line("Spirit Stone +120", 14, true, false)
	assert_true(en_line.begins_with("[img "), "prepends matching Spirit Stone icon")
	assert_true(en_line.contains("res_linh_thach.png"), "uses linh_thach icon")
	assert_true(en_line.contains("[color=#14523B]+120[/color]"), "colours positive delta jade on paper")

	var vi_line: String = UiSymbols.auto_decorate_line("Đan Độc +5, Khí Huyết -20", 14, true, true)
	assert_true(vi_line.contains("sym_dan_doc.png") or vi_line.contains("sym_hp.png"), "matches Vietnamese stat keyword")
	assert_true(vi_line.contains("[color=#1B5A8C]+5[/color]"), "CB paper positive hex")
	assert_true(vi_line.contains("[color=#8F3500]-20[/color]"), "CB paper negative hex")

	var mult_line: String = UiSymbols.auto_decorate_line("Cultivation ×1.25 (▲12%)", 14, false, false)
	assert_true(mult_line.contains("res_cultivation.png"))
	assert_true(mult_line.contains("[color=#6BE87D]×1.25[/color]"))
	assert_true(mult_line.contains("[color=#6BE87D]▲12%[/color]"))

	var id_line: String = UiSymbols.auto_decorate_line("Ref N-lang-03: -15% [tag]", 14, true, false)
	assert_true(id_line.contains("N-lang-03"), "hyphen inside identifier is not split by delta colour")
	assert_true(id_line.contains("[color=#84191B]-15%[/color]"))
	assert_true(id_line.contains("[lb]tag]"), "escapes brackets in auto_decorate_line")


func test_window_ui_helpers_rtxt_sym_rtxt_pills_banner_and_filigree() -> void:
	var host: VBoxContainer = auto_free(VBoxContainer.new())
	add_child(host)

	var r_wrap: RichTextLabel = _UI.rtxt(host, "[b]Hello[/b]", 15, Illustrated.INK, true, "WrapRtxt", false, "Hello")
	assert_true(r_wrap.bbcode_enabled)
	assert_true(r_wrap.fit_content)
	assert_false(r_wrap.scroll_active)
	assert_false(r_wrap.selection_enabled)
	assert_eq(r_wrap.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(r_wrap.tooltip_text, "", "never sets built-in tooltip_text")
	assert_eq(r_wrap.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART)
	assert_eq(r_wrap.size_flags_horizontal, Control.SIZE_EXPAND_FILL)
	assert_eq(r_wrap.accessibility_name, "Hello")

	var r_chip: RichTextLabel = _UI.rtxt(host, "120", 14, null, false, "ChipRtxt", false)
	assert_eq(r_chip.autowrap_mode, TextServer.AUTOWRAP_OFF)
	assert_eq(r_chip.size_flags_horizontal, Control.SIZE_SHRINK_BEGIN)
	assert_eq(r_chip.tooltip_text, "")

	var s_paper: RichTextLabel = _UI.sym_rtxt(host, "{sym:lt} {good:+40}", 15, true, true, "SymPaper")
	assert_eq(s_paper.theme_type_variation, &"PaperRichText")
	assert_true(s_paper.text.contains("res_linh_thach.png"))
	assert_eq(s_paper.tooltip_text, "")

	var s_wood: RichTextLabel = _UI.sym_rtxt(host, "{sym_qi} {bad:-8}", 15, false, false, "SymWood")
	assert_eq(s_wood.theme_type_variation, &"WoodRichText")
	assert_true(s_wood.text.contains("sym_qi.png"))

	var pill: PanelContainer = _UI.icon_pill(host, "lt", "500", _UI.ROSEWOOD_BG, Illustrated.BRASS, Illustrated.BONE, 14, 16, "StonePill")
	assert_eq(pill.name, "StonePill")
	assert_eq(pill.accessibility_name, "500")

	var wb: PanelContainer = _UI.warn_banner(host, "Low lifespan {sym:life}", 14, "TestWarnBanner", false, false)
	assert_eq(wb.name, "TestWarnBanner")
	assert_false(str(wb.get_children()).contains("[!]"))

	var fr: Control = _UI.filigree_rule(host, 10.0, "TestFiligree")
	assert_eq(fr.name, "TestFiligree")
	assert_true(fr.custom_minimum_size.y >= 10.0, "filigree rule never collapses to zero height")
	assert_eq(fr.size_flags_horizontal, Control.SIZE_EXPAND_FILL)


func test_rosewood_theme_64px_elements_ornament_styleboxes_and_richtext_variations() -> void:
	var hoa_std: Texture2D = RosewoodTheme.element_icon_texture("hoa", false)
	var hoa_cb: Texture2D = RosewoodTheme.element_icon_texture("hoa", true)
	assert_object(hoa_std).is_not_null()
	assert_object(hoa_cb).is_not_null()
	assert_true(hoa_std.resource_path.ends_with("elem_hoa.png"), "loads crisp 64x64 elem_hoa.png")
	assert_true(hoa_cb.resource_path.ends_with("elem_hoa_cb.png"), "loads crisp 64x64 elem_hoa_cb.png")
	assert_eq(hoa_std.get_width(), 64)
	assert_eq(hoa_cb.get_width(), 64)

	var fallback_tex: Texture2D = RosewoodTheme.element_icon_texture("unmapped_custom_elem", false)
	assert_object(fallback_tex).is_not_null()
	assert_eq(fallback_tex.get_width(), 20, "unmapped element falls back cleanly to 20x20 procedural icon")

	var hdr_sb: StyleBox = RosewoodTheme.header_ribbon_stylebox()
	assert_true(hdr_sb is StyleBoxTexture, "header_ribbon_stylebox uses kit 9-slice texture")
	var rar_sb: StyleBox = RosewoodTheme.rarity_ribbon_stylebox(4, false)
	assert_true(rar_sb is StyleBoxTexture, "rarity_ribbon_stylebox uses kit 9-slice texture")

	var gd: GameData = game_data()
	var built: Dictionary = RosewoodTheme.build(gd.file("ui_hud").get("theme", {}))
	assert_eq(built.errors.size(), 0)
	var t: Theme = built.theme
	assert_eq(t.get_color(&"default_color", &"PaperRichText"), Color("#2B2118"))
	assert_eq(t.get_color(&"default_color", &"WoodRichText"), Color("#E8D9B5"))


func test_ui_windows_json_asset_wiring_is_complete_and_valid() -> void:
	var gd: GameData = game_data()
	var uw: Dictionary = gd.file("ui_windows")

	var btn_list: Array = Array(Dictionary(uw.get("window_buttons", {})).get("list", []))
	assert_int(btn_list.size()).is_greater_equal(12)
	for entry in btn_list:
		var d: Dictionary = entry as Dictionary
		var ip: String = str(d.get("icon", ""))
		assert_true(ip != "" and ResourceLoader.exists(ip), "window_button[%s] icon exists: %s" % [str(d.get("kind", "")), ip])

	var ties: Dictionary = Dictionary(uw.get("tie_kinds", {}))
	for tk in ties:
		if str(tk).begins_with("_"):
			continue
		var ip: String = str(Array(ties[tk])[0])
		assert_true(ip.begins_with("res://assets/icons/ui/tie_") and ResourceLoader.exists(ip), "tie_kinds[%s] uses 128px ui/tie_*.png: %s" % [str(tk), ip])

	var illus: Dictionary = Dictionary(uw.get("illustrated", {}))
	var vitals: Dictionary = Dictionary(illus.get("vital_icons", {}))
	for vk in ["health", "linh_luc", "than_thuc", "vitality", "dan_doc", "heart_demon"]:
		var full: String = "res://assets/icons/" + str(vitals.get(vk, ""))
		assert_true(ResourceLoader.exists(full), "vital_icons[%s] exists: %s" % [vk, full])

	var elems: Dictionary = Dictionary(illus.get("element_icons", {}))
	for ek in RosewoodTheme.ELEMENT_ORDER:
		var full: String = "res://assets/icons/" + str(elems.get(ek, ""))
		assert_true(ResourceLoader.exists(full), "element_icons[%s] exists: %s" % [ek, full])


func test_ui_symbols_global_colourblind_and_explicit_override() -> void:
	UiSymbols.set_colourblind(false)
	assert_false(UiSymbols.is_colourblind())
	assert_eq(UiSymbols.path("hoa"), "res://assets/icons/symbols/elem_hoa.png")
	assert_eq(UiSymbols.good_hex(true), "#14523B")
	assert_eq(UiSymbols.bad_hex(true), "#84191B")
	assert_eq(UiSymbols.path("hoa", true), "res://assets/icons/symbols/elem_hoa_cb.png")

	UiSymbols.set_colourblind(true)
	assert_true(UiSymbols.is_colourblind())
	assert_eq(UiSymbols.path("hoa"), "res://assets/icons/symbols/elem_hoa_cb.png")
	assert_eq(UiSymbols.path("elem:moc"), "res://assets/icons/symbols/elem_moc_cb.png")
	assert_eq(UiSymbols.good_hex(true), "#1B5A8C")
	assert_eq(UiSymbols.bad_hex(true), "#8F3500")
	assert_true(UiSymbols.expand("{sym:hoa} {good:+10}").contains("elem_hoa_cb.png"))
	assert_true(UiSymbols.expand("{sym:hoa} {good:+10}").contains("#1B5A8C"))
	assert_true(UiSymbols.auto_decorate_line("Health +25").contains("#1B5A8C"))

	# Explicit cb=false still overrides global CB=true
	assert_eq(UiSymbols.path("hoa", false), "res://assets/icons/symbols/elem_hoa.png")
	assert_eq(UiSymbols.good_hex(true, false), "#14523B")
	assert_eq(UiSymbols.bad_hex(true, false), "#84191B")

	# TooltipLayer & BuildPreflightStrip honor global UiSymbols.is_colourblind()
	var tips: TooltipLayer = auto_free(TooltipLayer.new())
	add_child(tips)
	assert_true(tips._is_colourblind({}), "TooltipLayer inherits global UiSymbols colourblind state")
	assert_false(tips._is_colourblind({"colourblind": false}), "TooltipLayer respects explicit per-tip override")

	var host: VBoxContainer = auto_free(VBoxContainer.new())
	add_child(host)
	var ok_cb_pill: PanelContainer = BuildPreflightStrip.make_pill(host, "Ready", "ok", "CbOkPill")
	var ok_cb_sb: StyleBoxFlat = ok_cb_pill.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(ok_cb_sb.bg_color, BuildPreflightStrip.COL_OK_BG_CB, "BuildPreflightStrip uses CB cobalt ok palette")
	UiSymbols.set_colourblind(false)
	var ok_std_pill: PanelContainer = BuildPreflightStrip.make_pill(host, "Ready", "ok", "StdOkPill")
	var ok_std_sb: StyleBoxFlat = ok_std_pill.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(ok_std_sb.bg_color, BuildPreflightStrip.COL_OK_BG, "BuildPreflightStrip uses standard jade ok palette")


func test_window_ui_helpers_focus_now_skips_focus_accessibility_without_screen_reader() -> void:
	var host: Control = auto_free(Control.new())
	add_child(host)

	var all_btn: Button = Button.new()
	all_btn.focus_mode = Control.FOCUS_ALL
	host.add_child(all_btn)

	var a11y_lbl: Label = Label.new()
	a11y_lbl.focus_mode = Control.FOCUS_ACCESSIBILITY
	host.add_child(a11y_lbl)

	var none_lbl: Label = Label.new()
	none_lbl.focus_mode = Control.FOCUS_NONE
	host.add_child(none_lbl)

	_UI.focus_now(all_btn)
	assert_true(all_btn.has_focus(), "FOCUS_ALL control grabs focus normally")

	_UI.focus_now(a11y_lbl)
	assert_false(a11y_lbl.has_focus(), "FOCUS_ACCESSIBILITY control does not grab focus when screen reader is inactive")
	assert_true(all_btn.has_focus(), "focus stays on previous FOCUS_ALL control")

	_UI.focus_now(none_lbl)
	assert_false(none_lbl.has_focus(), "FOCUS_NONE control never grabs focus")
