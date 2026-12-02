extends SceneTree
## Extended typography & zero-tofu font probe (design/gdd/localization.md Rule 2, Formula F6; ADR-0010).
## Emits observations only (never PASS/FAIL verdicts) so GdUnit4 tests and CI gates can assert policy thresholds.
##
## Reports:
##   1. 146/146 Vietnamese letters across Literata upright, Literata italic, and Cormorant Garamond.
##   2. Composite RosewoodTheme fallback coverage over all non-empty name_han entries in assets/data/*.json,
##      live CJK UI marks, and all non-ASCII codepoints in src/ui/, assets/l10n/**/*.po, and assets/data/l10n/**/*.json.
##   3. OpenType tnum tabular digit widths (0-9) at 16 px and 32 px.
##   4. Stacked double-diacritic uppercase (Ầ..Ự) glyph bbox height, ascent/top clearance, and H_diacritic_ratio
##      at 14, 16, 22, and 28 px across upright, italic, and heading faces.
##   5. Bundled font subset byte sizes and ui_hud.json:resource_box_width_compact.
##
## Usage:
##   godot --headless --path . -s res://tools/asset-pipeline/ui/font_check.gd

const VI_LOWER := "aàáảãạăằắẳẵặâầấẩẫậeèéẻẽẹêềếểễệiìíỉĩịoòóỏõọôồốổỗộơờớởỡợuùúủũụưừứửữựyỳýỷỹỵđ"
const DIACRITIC_UPPER := "ẦẤẨẪẬẰẮẲẴẶỀẾỂỄỆỒỐỔỖỘỜỚỞỠỢỪỨỬỮỰ"
const LIVE_CJK_MARKS := "宗金木水火土冰雷風光暗混"
const PROBE_SIZES := [14, 16, 22, 28]
const TNUM_SIZES := [16, 32]
const HUD_JSON_PATH := "res://assets/data/ui_hud.json"
const WINDOWS_JSON_PATH := "res://assets/data/ui_windows.json"


func _init() -> void:
	var hud_cfg: Dictionary = _read_json_dict(HUD_JSON_PATH)
	var theme_cfg: Dictionary = Dictionary(hud_cfg.get("theme", {}))
	var built: Dictionary = RosewoodTheme.build(theme_cfg)
	var theme: Theme = built.get("theme") as Theme
	var fonts: Dictionary = Dictionary(built.get("fonts", {}))
	var errors: PackedStringArray = built.get("errors", PackedStringArray())

	var body_font: Font = fonts.get("body") as Font
	var strong_font: Font = fonts.get("strong") as Font
	var italic_font: Font = fonts.get("italics") as Font
	var bold_italic_font: Font = fonts.get("bold_italics") as Font
	var heading_font: Font = fonts.get("heading") as Font
	var fonts_cfg: Dictionary = Dictionary(theme_cfg.get("fonts", {}))

	var cjk_path: String = str(fonts_cfg.get("cjk_fallback", ""))
	var sym_path: String = str(fonts_cfg.get("symbol_fallback", ""))
	var cjk_bytes: int = _file_size_bytes(cjk_path)
	var sym_bytes: int = _file_size_bytes(sym_path)
	var compact_w: int = int(hud_cfg.get("resource_box_width_compact", 0))

	print("THEME_BUILD errors=%d resource_box_width_compact=%d cjk_bytes=%d symbol_bytes=%d" % [
		errors.size(), compact_w, cjk_bytes, sym_bytes
	])
	for err in errors:
		print("THEME_ERROR ", err)

	# 1. Vietnamese 146/146 letter check across upright, italic, and heading faces.
	var vi_letters: String = VI_LOWER + VI_LOWER.to_upper()
	var missing_vi: Dictionary = {}
	var face_specs := [
		["literata_upright", body_font],
		["literata_italic", italic_font],
		["cormorant_heading", heading_font],
	]
	for spec in face_specs:
		var fname: String = str(spec[0])
		var f: Font = spec[1] as Font
		var miss: PackedStringArray = []
		for i in vi_letters.length():
			var ch: String = vi_letters.substr(i, 1)
			if not _base_has_char(f, ch.unicode_at(0)):
				miss.append(ch)
		missing_vi[fname] = Array(miss)
		print("VI_LETTERS face=%s checked=%d missing=%d chars=%s" % [
			fname, vi_letters.length(), miss.size(), "".join(miss)
		])

	# 2. Tabular figures (tnum) 0-9 width equality at 16 px and 32 px.
	var tnum_rows: Array = []
	var tnum_max_delta_px: float = 0.0
	for spec in [["body", body_font], ["strong", strong_font], ["italics", italic_font], ["bold_italics", bold_italic_font]]:
		var fname: String = str(spec[0])
		var f: Font = spec[1] as Font
		for px in TNUM_SIZES:
			var widths: Array = []
			var min_w: float = 1e9
			var max_w: float = 0.0
			for d in "0123456789":
				var w: float = f.get_string_size(d, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x if f != null else 0.0
				widths.append(snappedf(w, 0.001))
				min_w = minf(min_w, w)
				max_w = maxf(max_w, w)
			var delta: float = snappedf(max_w - min_w, 0.0001)
			tnum_max_delta_px = maxf(tnum_max_delta_px, delta)
			tnum_rows.append({"face": fname, "px": px, "delta_px": delta, "widths": widths})
			print("TNUM face=%s px=%d delta_px=%.4f widths=%s" % [fname, px, delta, str(widths)])

	# 3. name_han + live CJK UI marks coverage against body & heading composite stacks.
	var name_han_info: Dictionary = _collect_name_han_codepoints("res://assets/data")
	var cjk_cps: Dictionary = Dictionary(name_han_info.get("codepoints", {}))
	for i in LIVE_CJK_MARKS.length():
		var cp: int = LIVE_CJK_MARKS.unicode_at(i)
		cjk_cps[cp] = true

	var missing_cjk: Array = []
	for cp_v in cjk_cps.keys():
		var cp: int = int(cp_v)
		if not _stack_has_char(body_font, cp) or not _stack_has_char(heading_font, cp):
			missing_cjk.append(_fmt_cp(cp))
	missing_cjk.sort()
	print("CJK_COVERAGE name_han_entries=%d distinct_cjk=%d missing=%d sample=%s" % [
		int(name_han_info.get("entries", 0)),
		cjk_cps.size(),
		missing_cjk.size(),
		",".join(PackedStringArray(missing_cjk.slice(0, 12))),
	])

	# 4. Non-ASCII codepoints in src/ui/, ui_windows.json:tie_kinds, assets/l10n/**/*.po, assets/data/l10n/**/*.json.
	var ui_cps: Dictionary = _collect_gd_non_ascii("res://src/ui")
	var tie_cps: Dictionary = _collect_tie_kind_non_ascii(WINDOWS_JSON_PATH)
	for cp_v in tie_cps.keys():
		ui_cps[int(cp_v)] = true
	var missing_ui: Array = []
	for cp_v in ui_cps.keys():
		var cp: int = int(cp_v)
		if not _stack_has_char(body_font, cp) or not _stack_has_char(italic_font, cp) or not _stack_has_char(heading_font, cp):
			missing_ui.append(_fmt_cp(cp))
	missing_ui.sort()
	print("UI_COVERAGE distinct_non_ascii=%d missing=%d sample=%s" % [
		ui_cps.size(), missing_ui.size(), ",".join(PackedStringArray(missing_ui.slice(0, 12)))
	])

	var l10n_cps: Dictionary = {}
	_collect_text_tree_non_ascii("res://assets/l10n", ".po", l10n_cps)
	_collect_text_tree_non_ascii("res://assets/data/l10n", ".json", l10n_cps)
	var missing_l10n: Array = []
	for cp_v in l10n_cps.keys():
		var cp: int = int(cp_v)
		if not _stack_has_char(body_font, cp) or not _stack_has_char(heading_font, cp):
			missing_l10n.append(_fmt_cp(cp))
	missing_l10n.sort()
	print("L10N_COVERAGE distinct_non_ascii=%d missing=%d sample=%s" % [
		l10n_cps.size(), missing_l10n.size(), ",".join(PackedStringArray(missing_l10n.slice(0, 12)))
	])

	# 5. Stacked double-diacritic uppercase (Ầ..Ự) bbox & two-sided H_diacritic_ratio at 14/16/22/28 px.
	var ts := TextServerManager.get_primary_interface()
	var diacritic_rows: Array = []
	var label_ls: int = theme.get_constant(&"line_spacing", &"Label") if theme != null else 0
	var row_ls: int = theme.get_constant(&"line_spacing", &"RowLabel") if theme != null else 0
	var head_ls: int = theme.get_constant(&"line_spacing", &"HeadingLabel") if theme != null else 0
	var title_ls: int = theme.get_constant(&"line_spacing", &"TitleLabel") if theme != null else 0
	for spec in [
		["body", body_font, "literata"],
		["italics", italic_font, "literata"],
		["heading", heading_font, "cormorant"],
	]:
		var fname: String = str(spec[0])
		var f: Font = spec[1] as Font
		var family: String = str(spec[2])
		var rids: Array[RID] = f.get_rids() if f != null else []
		var rid: RID = rids[0] if not rids.is_empty() else RID()
		for px in PROBE_SIZES:
			var font_h: float = f.get_height(px) if f != null else 0.0
			var asc: float = f.get_ascent(px) if f != null else 0.0
			var desc: float = f.get_descent(px) if f != null else 0.0
			var ls: int = 0
			if family == "literata":
				ls = row_ls if px == 14 else label_ls
			else:
				if px == 22:
					ls = head_ls
				elif px == 28:
					ls = title_ls
			var eff_h: float = font_h + float(ls)
			var ratio: float = snappedf(eff_h / float(px), 0.0001)
			var single_ratio: float = snappedf(font_h / float(px), 0.0001)
			var max_bbox_h: float = 0.0
			var max_top: float = 0.0
			var max_bot: float = 0.0
			if rid.is_valid():
				for i in DIACRITIC_UPPER.length():
					var cp: int = DIACRITIC_UPPER.unicode_at(i)
					var gi: int = ts.font_get_glyph_index(rid, px, cp, 0)
					var gsz: Vector2 = ts.font_get_glyph_size(rid, Vector2i(px, 0), gi)
					var goff: Vector2 = ts.font_get_glyph_offset(rid, Vector2i(px, 0), gi)
					max_bbox_h = maxf(max_bbox_h, gsz.y)
					max_top = maxf(max_top, -goff.y)
					max_bot = maxf(max_bot, gsz.y + goff.y)
			var row := {
				"face": fname,
				"px": px,
				"font_height_px": snappedf(font_h, 0.01),
				"line_spacing_px": ls,
				"effective_line_height": snappedf(eff_h, 0.01),
				"single_line_ratio": single_ratio,
				"h_diacritic_ratio": ratio,
				"ascent_px": snappedf(asc, 0.01),
				"descent_px": snappedf(desc, 0.01),
				"rendered_glyph_bbox_h": snappedf(max_bbox_h, 0.01),
				"max_top_px": snappedf(max_top, 0.01),
				"max_bot_px": snappedf(max_bot, 0.01),
			}
			diacritic_rows.append(row)
			print("DIACRITIC face=%s px=%d font_h=%.1f ls=%d eff_h=%.1f ratio=%.4f bbox_h=%.1f asc=%.1f max_top=%.1f" % [
				fname, px, font_h, ls, eff_h, ratio, max_bbox_h, asc, max_top
			])

	var g_tofu_set: Dictionary = {}
	for item in missing_cjk:
		g_tofu_set[item] = true
	for item in missing_ui:
		g_tofu_set[item] = true
	for item in missing_l10n:
		g_tofu_set[item] = true

	var summary := {
		"theme_errors": Array(errors),
		"resource_box_width_compact": compact_w,
		"cjk_bytes": cjk_bytes,
		"symbol_bytes": sym_bytes,
		"vi_letters_checked": vi_letters.length(),
		"missing_vi": missing_vi,
		"name_han_entries": int(name_han_info.get("entries", 0)),
		"distinct_cjk": cjk_cps.size(),
		"missing_cjk": missing_cjk,
		"distinct_ui_non_ascii": ui_cps.size(),
		"missing_ui": missing_ui,
		"distinct_l10n_non_ascii": l10n_cps.size(),
		"missing_l10n": missing_l10n,
		"g_tofu": g_tofu_set.size(),
		"tnum_max_delta_px": snappedf(tnum_max_delta_px, 0.0001),
		"tnum_rows": tnum_rows,
		"diacritic_rows": diacritic_rows,
	}
	print("JSON_OBSERVATIONS: ", JSON.stringify(summary))
	quit()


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


static func _fmt_cp(cp: int) -> String:
	return "U+%04X(%s)" % [cp, String.chr(cp)]


static func _file_size_bytes(res_path: String) -> int:
	if res_path == "" or not FileAccess.file_exists(res_path):
		return -1
	var f := FileAccess.open(res_path, FileAccess.READ)
	if f == null:
		return -1
	var n: int = f.get_length()
	f.close()
	return n


static func _read_json_dict(res_path: String) -> Dictionary:
	if not FileAccess.file_exists(res_path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(res_path))
	return parsed as Dictionary if parsed is Dictionary else {}


static func _collect_name_han_codepoints(dir_path: String) -> Dictionary:
	var cps: Dictionary = {}
	var entries: Array[int] = [0]
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return {"entries": 0, "codepoints": cps}
	for fn in dir.get_files():
		if not fn.ends_with(".json"):
			continue
		var full: String = dir_path.path_join(fn)
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(full))
		if parsed != null:
			_walk_name_han(parsed, cps, entries)
	return {"entries": entries[0], "codepoints": cps}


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


static func _collect_tie_kind_non_ascii(win_json_path: String) -> Dictionary:
	var cps: Dictionary = {}
	var d: Dictionary = _read_json_dict(win_json_path)
	var tk: Dictionary = Dictionary(d.get("tie_kinds", {}))
	for k in tk:
		if str(k).begins_with("_"):
			continue
		var row: Variant = tk[k]
		if row is Array:
			for part in (row as Array):
				var s: String = str(part)
				for i in s.length():
					var cp: int = s.unicode_at(i)
					if cp > 127:
						cps[cp] = true
	return cps


static func _collect_gd_non_ascii(root_dir: String) -> Dictionary:
	var cps: Dictionary = {}
	_walk_gd_files(root_dir, cps)
	return cps


static func _walk_gd_files(dir_path: String, cps: Dictionary) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for fn in dir.get_files():
		if not fn.ends_with(".gd"):
			continue
		var text: String = FileAccess.get_file_as_string(dir_path.path_join(fn))
		for raw_line in text.split("\n"):
			var code: String = _strip_gd_comment(raw_line)
			for i in code.length():
				var cp: int = code.unicode_at(i)
				if cp > 127:
					cps[cp] = true
	for sub in dir.get_directories():
		if not sub.begins_with("."):
			_walk_gd_files(dir_path.path_join(sub), cps)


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


static func _collect_text_tree_non_ascii(dir_path: String, ext: String, cps: Dictionary) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for fn in dir.get_files():
		if not fn.ends_with(ext):
			continue
		var text: String = FileAccess.get_file_as_string(dir_path.path_join(fn))
		for i in text.length():
			var cp: int = text.unicode_at(i)
			if cp > 127:
				cps[cp] = true
	for sub in dir.get_directories():
		if not sub.begins_with("."):
			_collect_text_tree_non_ascii(dir_path.path_join(sub), ext, cps)
