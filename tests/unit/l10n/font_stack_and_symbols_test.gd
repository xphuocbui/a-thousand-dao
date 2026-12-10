extends DaoTestSuite
## Unit tests for Story m3-l10n-003 (AC-1, AC-2, AC-3):
## - Bundled OFL CJK serif subset (<= 4.0 MB) and OFL geometric symbol subset (< 50 KB) + OFL licenses.
## - RosewoodTheme.build() wiring of literata_italic_vf.ttf, [cjk_fallback, symbol_fallback] across all 5 faces,
##   and Cormorant Garamond heading line_spacing / spacing_top headroom (1.35 <= H_diacritic_ratio <= 1.55).
## - Zero uncovered tie_kinds placeholders, dark-tile tie icons, zero banned OS emojis/U+FE0F in src/ui/,
##   and G_tofu == 0 across all 5,785 name_han entries, live CJK marks, and 100% of src/ui/ non-ASCII literals.
## - ui_hud.json:resource_box_width_compact == 112 and worst-case Z1 Compact Graded width within 52 px budget.

const VI_LOWER := "aàáảãạăằắẳẵặâầấẩẫậeèéẻẽẹêềếểễệiìíỉĩịoòóỏõọôồốổỗộơờớởỡợuùúủũụưừứửữựyỳýỷỹỵđ"
const DIACRITIC_UPPER := "ẦẤẨẪẬẰẮẲẴẶỀẾỂỄỆỒỐỔỖỘỜỚỞỠỢỪỨỬỮỰ"
const LIVE_CJK_MARKS := "宗金木水火土冰雷風光暗混"
const MAX_CJK_BYTES := 4 * 1024 * 1024   # 4,194,304 bytes (4.0 MiB)
const MAX_SYM_BYTES := 50 * 1024         # 51,200 bytes (50 KiB)

const BANNED_UI_CODEPOINTS := [
	0x1F512,   # lock
	0x1F513,   # unlocked
	0x1F6AB,   # prohibited
	0x1F4B0,   # money bag
	0x1F4CD,   # pin
	0x2757,    # heavy exclamation
	0x26A0,    # warning sign
	0x2694,    # crossed swords
	0x29D6,    # white hourglass
	0x262F,    # yin yang
	0x2605,    # black star
	0xFE0F,    # variation selector-16
]

const BANNED_TIE_PLACEHOLDER_CPS := [
	0x5BB6,    # 家
	0x270E,    # ✎
	0x1F376,   # 🍶
	0x26AD,    # ⚭
	0x1F6B6,   # 🚶
	0x263A,    # ☺
	0x2694,    # ⚔
	0x270B,    # ✋
	0x2601,    # ☁
	0x1F5E1,   # 🗡
]


static func _read_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed as Dictionary if parsed is Dictionary else {}


static func _file_len(path: String) -> int:
	if not FileAccess.file_exists(path):
		return -1
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return -1
	var n: int = f.get_length()
	f.close()
	return n


static func _base_has_char(font: Font, cp: int) -> bool:
	if font == null:
		return false
	if font is FontVariation and (font as FontVariation).base_font != null:
		return (font as FontVariation).base_font.has_char(cp)
	return font.has_char(cp)


static func _stack_has_char(font: Font, cp: int) -> bool:
	if font == null:
		return false
	if _base_has_char(font, cp) or font.has_char(cp):
		return true
	if font is FontVariation:
		for fb in (font as FontVariation).fallbacks:
			if fb != null and fb.has_char(cp):
				return true
	return false


static func _strip_gd_comment(line: String) -> String:
	var in_s: bool = false
	var q: String = ""
	var esc: bool = false
	for i in line.length():
		var ch: String = line.substr(i, 1)
		if esc:
			esc = false
			continue
		if ch == "\\" and in_s:
			esc = true
			continue
		if in_s:
			if ch == q:
				in_s = false
		else:
			if ch == "\"" or ch == "'":
				in_s = true
				q = ch
			elif ch == "#":
				return line.substr(0, i)
	return line


static func _walk_gd(dir_path: String, out_files: PackedStringArray) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for fn in dir.get_files():
		if fn.ends_with(".gd"):
			out_files.append(dir_path.path_join(fn))
	for sub in dir.get_directories():
		if not sub.begins_with("."):
			_walk_gd(dir_path.path_join(sub), out_files)


static func _walk_name_han(node: Variant, cps: Dictionary, entries: Array[int]) -> void:
	if node is Dictionary:
		var d := node as Dictionary
		for k in d:
			var v: Variant = d[k]
			if str(k) == "name_han" and v is String:
				var s: String = (v as String).strip_edges()
				if s != "":
					entries[0] += 1
					for i in s.length():
						var cp: int = s.unicode_at(i)
						if cp > 127:
							cps[cp] = true
			elif v is Dictionary or v is Array:
				_walk_name_han(v, cps, entries)
	elif node is Array:
		for item in (node as Array):
			if item is Dictionary or item is Array:
				_walk_name_han(item, cps, entries)


func test_ac1_subset_budgets_and_ofl_licenses() -> void:
	var hud: Dictionary = _read_json("res://assets/data/ui_hud.json")
	var fonts_cfg: Dictionary = Dictionary(Dictionary(hud.get("theme", {})).get("fonts", {}))
	var cjk_path: String = str(fonts_cfg.get("cjk_fallback", ""))
	var sym_path: String = str(fonts_cfg.get("symbol_fallback", ""))

	assert_str(cjk_path).is_not_empty()
	assert_true(FileAccess.file_exists(cjk_path), "CJK subset exists: " + cjk_path)
	var cjk_len: int = _file_len(cjk_path)
	assert_int(cjk_len).is_greater(0)
	assert_int(cjk_len).is_less_equal(MAX_CJK_BYTES)

	var cjk_ofl: String = cjk_path.get_base_dir().path_join("OFL.txt")
	assert_true(FileAccess.file_exists(cjk_ofl), "CJK OFL.txt shipped")
	assert_true(FileAccess.get_file_as_string(cjk_ofl).to_upper().contains("SIL OPEN FONT LICENSE"))

	assert_str(sym_path).is_not_empty()
	assert_true(FileAccess.file_exists(sym_path), "Symbol subset exists: " + sym_path)
	var sym_len: int = _file_len(sym_path)
	assert_int(sym_len).is_greater(0)
	assert_int(sym_len).is_less(MAX_SYM_BYTES)

	var sym_ofl: String = sym_path.get_base_dir().path_join("OFL.txt")
	assert_true(FileAccess.file_exists(sym_ofl), "Symbols OFL.txt shipped")
	assert_true(FileAccess.get_file_as_string(sym_ofl).to_upper().contains("SIL OPEN FONT LICENSE"))


func test_ac1_rosewood_theme_fallbacks_italics_and_line_spacing() -> void:
	var hud: Dictionary = _read_json("res://assets/data/ui_hud.json")
	var built: Dictionary = RosewoodTheme.build(Dictionary(hud.get("theme", {})))
	var errors: PackedStringArray = built.get("errors", PackedStringArray())
	assert_eq(errors.size(), 0, "RosewoodTheme.build() errors: %s" % [str(errors)])

	var t: Theme = built.get("theme") as Theme
	var fonts: Dictionary = Dictionary(built.get("fonts", {}))
	var cjk_fb: Font = fonts.get("cjk_fallback") as Font
	var sym_fb: Font = fonts.get("symbol_fallback") as Font
	assert_object(cjk_fb).is_not_null()
	assert_object(sym_fb).is_not_null()

	# All 5 faces carry [cjk_fallback, symbol_fallback] in order.
	for face_key in ["body", "strong", "italics", "bold_italics", "heading"]:
		var fv: FontVariation = fonts.get(face_key) as FontVariation
		assert_object(fv).is_not_null()
		assert_eq(fv.fallbacks.size(), 2, "face %s has 2 fallbacks" % face_key)
		assert_eq(fv.fallbacks[0], cjk_fb, "face %s fallback[0] is cjk_fallback" % face_key)
		assert_eq(fv.fallbacks[1], sym_fb, "face %s fallback[1] is symbol_fallback" % face_key)

	# RichTextLabel italics_font (400, tnum) and bold_italics_font (600, tnum) bind literata_italic_vf.ttf.
	var ts := TextServerManager.get_primary_interface()
	var wght_tag: int = ts.name_to_tag("wght")
	var tnum_tag: int = ts.name_to_tag("tnum")
	var rtl_it: FontVariation = t.get_font(&"italics_font", &"RichTextLabel") as FontVariation
	var rtl_bi: FontVariation = t.get_font(&"bold_italics_font", &"RichTextLabel") as FontVariation
	assert_object(rtl_it).is_not_null()
	assert_object(rtl_bi).is_not_null()
	assert_true(rtl_it.base_font.resource_path.ends_with("literata_italic_vf.ttf"), "italics_font uses literata_italic_vf.ttf")
	assert_true(rtl_bi.base_font.resource_path.ends_with("literata_italic_vf.ttf"), "bold_italics_font uses literata_italic_vf.ttf")
	assert_eq(int(rtl_it.variation_opentype.get(wght_tag, 0)), 400)
	assert_eq(int(rtl_bi.variation_opentype.get(wght_tag, 0)), 600)
	assert_eq(int(rtl_it.opentype_features.get(tnum_tag, 0)), 1)
	assert_eq(int(rtl_bi.opentype_features.get(tnum_tag, 0)), 1)

	# Cormorant heading spacing_top headroom + explicit line_spacing overrides on HeadingLabel/TitleLabel/WoodHeading.
	var heading: FontVariation = fonts.get("heading") as FontVariation
	assert_int(heading.spacing_top).is_greater_equal(3)
	assert_int(t.get_constant(&"line_spacing", &"HeadingLabel")).is_greater(0)
	assert_int(t.get_constant(&"line_spacing", &"TitleLabel")).is_greater(0)
	assert_int(t.get_constant(&"line_spacing", &"WoodHeading")).is_greater(0)


func test_ac1_and_ac3_vietnamese_146_tnum_and_diacritic_ratios() -> void:
	var hud: Dictionary = _read_json("res://assets/data/ui_hud.json")
	var built: Dictionary = RosewoodTheme.build(Dictionary(hud.get("theme", {})))
	var t: Theme = built.get("theme") as Theme
	var fonts: Dictionary = Dictionary(built.get("fonts", {}))

	# 1. 146/146 Vietnamese letters across upright, italic, and heading base fonts.
	var vi_all: String = VI_LOWER + VI_LOWER.to_upper()
	assert_eq(vi_all.length(), 146)
	for face_key in ["body", "italics", "heading"]:
		var f: Font = fonts.get(face_key) as Font
		var missing: PackedStringArray = []
		for i in vi_all.length():
			var ch: String = vi_all.substr(i, 1)
			if not _base_has_char(f, ch.unicode_at(0)):
				missing.append(ch)
		assert_eq(missing.size(), 0, "%s missing VI letters: %s" % [face_key, "".join(missing)])

	# 2. Tabular figures (tnum) 0-9 equal width (<= 0.05 px) at 16 px and 32 px.
	for face_key in ["body", "strong", "italics", "bold_italics"]:
		var f: Font = fonts.get(face_key) as Font
		for px in [16, 32]:
			var min_w: float = 1e9
			var max_w: float = 0.0
			for d in "0123456789":
				var w: float = f.get_string_size(d, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
				min_w = minf(min_w, w)
				max_w = maxf(max_w, w)
			assert_float(max_w - min_w).is_less_equal(0.05)

	# 3. Stacked double-diacritic uppercase (Ầ..Ự) invariant across 14/16/22/28 px.
	var ts := TextServerManager.get_primary_interface()
	var label_ls: int = t.get_constant(&"line_spacing", &"Label")
	var row_ls: int = t.get_constant(&"line_spacing", &"RowLabel")
	var head_ls: int = t.get_constant(&"line_spacing", &"HeadingLabel")
	var title_ls: int = t.get_constant(&"line_spacing", &"TitleLabel")

	for spec in [["body", "literata"], ["italics", "literata"], ["heading", "cormorant"]]:
		var face_key: String = str(spec[0])
		var family: String = str(spec[1])
		var f: Font = fonts.get(face_key) as Font
		var rid: RID = f.get_rids()[0]
		for px in [14, 16, 22, 28]:
			var font_h: float = f.get_height(px)
			var asc: float = f.get_ascent(px)
			var ls: int = (row_ls if px == 14 else label_ls) if family == "literata" else (head_ls if px == 22 else (title_ls if px == 28 else 0))
			var eff_h: float = font_h + float(ls)
			var ratio: float = eff_h / float(px)
			var max_bbox_h: float = 0.0
			var max_top: float = 0.0
			for i in DIACRITIC_UPPER.length():
				var cp: int = DIACRITIC_UPPER.unicode_at(i)
				var gi: int = ts.font_get_glyph_index(rid, px, cp, 0)
				var gsz: Vector2 = ts.font_get_glyph_size(rid, Vector2i(px, 0), gi)
				var goff: Vector2 = ts.font_get_glyph_offset(rid, Vector2i(px, 0), gi)
				max_bbox_h = maxf(max_bbox_h, gsz.y)
				max_top = maxf(max_top, -goff.y)
			assert_true(max_bbox_h <= eff_h, "%s@%d bbox %.1f > eff_h %.1f" % [face_key, px, max_bbox_h, eff_h])
			assert_true(ratio >= 1.35 and ratio <= 1.55, "%s@%d H_diacritic_ratio=%.4f outside [1.35, 1.55]" % [face_key, px, ratio])
			if family == "cormorant":
				assert_true(asc >= max_top, "Cormorant@%d ascent %.1f < max_top %.1f (diacritic clip)" % [px, asc, max_top])


func test_ac2_tie_kinds_dark_tile_icons_and_zero_placeholders() -> void:
	var uw: Dictionary = _read_json("res://assets/data/ui_windows.json")
	var tk: Dictionary = Dictionary(uw.get("tie_kinds", {}))
	var expected_kinds := ["kin", "master", "disciple", "ket_nghia", "dao_lu", "companion", "friend", "rival", "debt", "enmity", "feud"]
	for k in expected_kinds:
		assert_true(tk.has(k), "tie_kinds has " + k)
		var row: Array = Array(tk[k])
		assert_eq(row.size(), 3, "tie_kinds[%s] has [icon, vi, en]" % k)
		var icon_p: String = str(row[0])
		assert_true(icon_p.begins_with("res://assets/icons/ui/tie_"), "tie_kinds[%s] uses 128px dark-tile icon path: %s" % [k, icon_p])
		assert_true(ResourceLoader.exists(icon_p), "tie icon exists: " + icon_p)
		var tex: Texture2D = load(icon_p) as Texture2D
		assert_object(tex).is_not_null()
		for part in row:
			var s: String = str(part)
			for i in s.length():
				assert_false(BANNED_TIE_PLACEHOLDER_CPS.has(s.unicode_at(i)), "tie_kinds[%s] contains banned placeholder" % k)
		assert_eq(RelationshipsWindow.kind_icon(k, tk), icon_p)

	# WikiData tie lookup returns clean title (no raw glyph) and icon path.
	var gd: GameData = GameData.load_from()
	var entry: Dictionary = WikiData.view(gd, "tie:feud")
	assert_eq(str(entry.get("title", "")), "Huyết thù")
	assert_eq(str(entry.get("icon", "")), "res://assets/icons/ui/tie_feud.png")


func test_ac2_zero_banned_emojis_and_zero_tofu_across_src_ui_and_name_han() -> void:
	var hud: Dictionary = _read_json("res://assets/data/ui_hud.json")
	var built: Dictionary = RosewoodTheme.build(Dictionary(hud.get("theme", {})))
	var fonts: Dictionary = Dictionary(built.get("fonts", {}))
	var body_f: Font = fonts.get("body") as Font
	var italic_f: Font = fonts.get("italics") as Font
	var head_f: Font = fonts.get("heading") as Font

	# 1. Scan all src/ui/**/*.gd code lines for banned emojis/pictograms & uncovered non-ASCII glyphs.
	var gd_files: PackedStringArray = []
	_walk_gd("res://src/ui", gd_files)
	assert_int(gd_files.size()).is_greater(20)
	var banned_hits: PackedStringArray = []
	var missing_ui: PackedStringArray = []
	var seen_ui_cps: Dictionary = {}
	for fp in gd_files:
		var lines: PackedStringArray = FileAccess.get_file_as_string(fp).split("\n")
		for idx in lines.size():
			var code: String = _strip_gd_comment(lines[idx])
			for i in code.length():
				var cp: int = code.unicode_at(i)
				if cp <= 127:
					continue
				if BANNED_UI_CODEPOINTS.has(cp):
					banned_hits.append("%s:%d U+%04X" % [fp, idx + 1, cp])
				if not seen_ui_cps.has(cp):
					seen_ui_cps[cp] = true
					if not _stack_has_char(body_f, cp) or not _stack_has_char(italic_f, cp) or not _stack_has_char(head_f, cp):
						missing_ui.append("U+%04X(%s) @ %s:%d" % [cp, String.chr(cp), fp, idx + 1])

	assert_eq(banned_hits.size(), 0, "Banned OS emojis/U+FE0F in src/ui/: %s" % [str(banned_hits.slice(0, 10))])
	assert_eq(missing_ui.size(), 0, "Uncovered src/ui/ glyphs (G_tofu > 0): %s" % [str(missing_ui.slice(0, 10))])

	# 2. Live CJK UI marks + all 5,785 non-empty name_han entries in assets/data/*.json have 0 missing glyphs.
	var cjk_cps: Dictionary = {}
	for i in LIVE_CJK_MARKS.length():
		cjk_cps[LIVE_CJK_MARKS.unicode_at(i)] = true
	var entries: Array[int] = [0]
	var dir := DirAccess.open("res://assets/data")
	assert_object(dir).is_not_null()
	for fn in dir.get_files():
		if not fn.ends_with(".json"):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data".path_join(fn)))
		if parsed != null:
			_walk_name_han(parsed, cjk_cps, entries)
	assert_int(entries[0]).is_greater_equal(5785)
	var missing_cjk: PackedStringArray = []
	for cp_v in cjk_cps.keys():
		var cp: int = int(cp_v)
		if not _stack_has_char(body_f, cp) or not _stack_has_char(head_f, cp):
			missing_cjk.append("U+%04X(%s)" % [cp, String.chr(cp)])
	assert_eq(missing_cjk.size(), 0, "Missing CJK/name_han glyphs: %s" % [str(missing_cjk.slice(0, 10))])

	# 3. TextPanel.sanitize_text still strips raw emoji inputs cleanly.
	var dirty: String = String.chr(0x26A0) + String.chr(0xFE0F) + " Storm " + String.chr(0x1F512) + " Closed"
	var clean: String = TextPanel.sanitize_text(dirty)
	assert_eq(clean, "[Warning] Storm [Locked] Closed")


func test_ac3_compact_resource_box_112_sync_and_worst_case_fit() -> void:
	var hud: Dictionary = _read_json("res://assets/data/ui_hud.json")
	assert_eq(int(hud.get("resource_box_width_compact", 0)), 112)
	var built: Dictionary = RosewoodTheme.build(Dictionary(hud.get("theme", {})))
	var body_f: Font = Dictionary(built.get("fonts", {})).get("body") as Font

	# Budget = 112 - (2*4 pad + 32 socket + 2*4 gap + 12 delta mark) = 52 px.
	var l10n_cfg: Dictionary = _read_json("res://assets/data/l10n_config.json")
	var loc_vi := Loc.new(l10n_cfg, TranslationDomain.new())
	loc_vi.set_locale("vi")
	var loc_en := Loc.new(l10n_cfg, TranslationDomain.new())
	loc_en.set_locale("en")

	var vi_99k: String = loc_vi.fmt.decompose_lt(99999.0, "graded_z1")
	var vi_999m: String = loc_vi.fmt.decompose_lt(999999999.0, "graded_z1")
	var en_99k: String = loc_en.fmt.decompose_lt(99999.0, "graded_z1")
	var en_999m: String = loc_en.fmt.decompose_lt(999999999.0, "graded_z1")
	assert_eq(vi_99k, "9,9Th")
	assert_eq(vi_999m, "999C")
	assert_eq(en_99k, "9.9H")
	assert_eq(en_999m, "999S")

	# Confirm worst-case strings fit strictly inside the 52 px compact text budget (>= 10 px clear for EN/VI).
	for sample in [vi_99k, vi_999m]:
		var w_vi: float = body_f.get_string_size(sample, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		assert_true(w_vi <= 52.0, "VI compact '%s' width %.1f px exceeds 52 px budget" % [sample, w_vi])
	for sample in [en_99k, en_999m]:
		var w_en: float = body_f.get_string_size(sample, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		assert_true(w_en <= 44.0, "EN compact '%s' width %.1f px exceeds budget" % [sample, w_en])
