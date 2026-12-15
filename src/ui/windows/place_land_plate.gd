extends RefCounted
## Imperial Cartographer's Geomantic Plate for Place Details (`LAND & STATS` inside [TextPanel]).
## Pure presentation module: zero gameplay state, zero WorldDB access (ADR-0006), zero built-in Godot
## `tooltip_text` (all tooltips route through [TooltipLayer], ADR-0005), full EN/VI/zh_CN localization,
## red-green colourblind palette swap, and zero horizontal overflow at both 1280×720 compact and 1920×1080 standard.

const _UI := preload("res://src/ui/windows/window_ui_helpers.gd")

const CARD_BG := Color("#E5D7B4")
const MUTED_SEPIA := Color("#5A4428")
const LACQUER_TROUGH := Color("#1E130C")
const BRASS_HAIRLINE := Color("#2A1A12")
const GOLD_GLINT := Color("#F7E3A3")
const CALLOUT_BG := Color("#EFE4C6")

const THIN_BG := Color("#D6C8A8")
const THIN_INK := Color("#5A4428")
const THIN_FILL := Color("#8B7555")

const ORD_BG := Color("#E4CE9C")
const ORD_INK := Color("#6E4514")
const ORD_FILL := Color("#B98A3A")

const RICH_BG := Color("#D3DFCE")
const RICH_BG_CB := Color("#D2E2EF")
const RICH_INK := Color("#14523B")
const RICH_INK_CB := Color("#1B5A8C")
const RICH_FILL := Color("#2A855C")
const RICH_FILL_CB := Color("#1B7EA8")

const APEX_BG := Color("#EBD5B3")
const APEX_INK := Color("#7A1030")
const APEX_FILL := Color("#C9922E")
const APEX_FILL_HI := Color("#D8B256")

const FAV_BG := Color("#DCE3D0")
const FAV_BG_CB := Color("#D7E3EC")
const FAV_INK := Color("#1E4D45")
const FAV_INK_CB := Color("#1B5A8C")
const FAV_FILL := Color("#4B8B6B")
const FAV_FILL_CB := Color("#3B86B8")

const DIS_BG := Color("#E6C5BC")
const DIS_INK := Color("#84191B")
const DIS_INK_CB := Color("#8F3500")
const DIS_FILL := Color("#B03228")
const DIS_FILL_CB := Color("#C45512")

const BASE_ELEMS := ["moc", "hoa", "tho", "kim", "thuy"]
const VARIANT_ELEMS := ["quang", "loi", "bang", "am", "phong", "hon_don"]

const BAR_COLORS := {
	"moc": Color("#2A855C"),
	"hoa": Color("#C84B24"),
	"tho": Color("#B98532"),
	"kim": Color("#96A6B8"),
	"thuy": Color("#2F70B8"),
}
const BAR_COLORS_CB := {
	"moc": Color("#0E8FA8"),
	"hoa": Color("#D96B14"),
	"tho": Color("#C99B3B"),
	"kim": Color("#B4BDC8"),
	"thuy": Color("#3B6EF5"),
}

const ICON_DENSITY := "res://assets/icons/hud/res_cultivation.png"
const ICON_MATCH := "res://assets/icons/ui/tp_khi_van.png"
const ICON_TERRAIN := "res://assets/icons/ui/win_places.png"
const ICON_ROUTE := "res://assets/icons/ui/prov_access.png"
const ICON_FEE := "res://assets/icons/hud/res_linh_thach.png"
const ICON_SITE := "res://assets/icons/ui/prov_dev.png"
const ICON_STAR := "res://assets/icons/ui/status_star.png"

const ELEM_TOKEN_MAP := {
	"moc": "moc",
	"mộc": "moc",
	"wood": "moc",
	"木": "moc",
	"hoa": "hoa",
	"hỏa": "hoa",
	"fire": "hoa",
	"火": "hoa",
	"tho": "tho",
	"thổ": "tho",
	"earth": "tho",
	"土": "tho",
	"kim": "kim",
	"metal": "kim",
	"金": "kim",
	"thuy": "thuy",
	"thủy": "thuy",
	"water": "thuy",
	"水": "thuy",
	"quang": "quang",
	"light": "quang",
	"光": "quang",
	"loi": "loi",
	"lôi": "loi",
	"lightning": "loi",
	"雷": "loi",
	"bang": "bang",
	"băng": "bang",
	"ice": "bang",
	"冰": "bang",
	"am": "am",
	"ám": "am",
	"darkness": "am",
	"暗": "am",
	"phong": "phong",
	"wind": "phong",
	"風": "phong",
	"hon_don": "hon_don",
	"hỗn độn": "hon_don",
	"chaos": "hon_don",
	"混": "hon_don",
}

const _KNOWN_BIOMES := {
	"badlands": true,
	"bamboo_forest": true,
	"coastal_forest": true,
	"desert": true,
	"glacier": true,
	"grassland": true,
	"high_mountain": true,
	"highland": true,
	"jungle": true,
	"karst": true,
	"lake": true,
	"mangrove": true,
	"miasma": true,
	"salt_flats": true,
	"sea": true,
	"steppe": true,
	"swamp": true,
	"temperate_forest": true,
	"tundra": true,
	"volcano": true,
}

# --- Custom _draw() Micro-Visualization Controls ---------------------------------------------------------------------


class DensityGauge:
	extends Control

	static var _trough_sb: StyleBoxFlat = null
	var density: float = 1.0
	var fill_color: Color = Color("#B98A3A")
	var is_apex: bool = false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

	static func _get_trough() -> StyleBoxFlat:
		if _trough_sb == null:
			_trough_sb = _UI.sb(Color("#1E130C"), Illustrated.BRASS_DIM, 1, 2)
		return _trough_sb

	func _draw() -> void:
		if size.x <= 4.0 or size.y <= 2.0:
			return
		draw_style_box(_get_trough(), Rect2(Vector2.ZERO, size))
		var inner := Rect2(1.0, 1.0, size.x - 2.0, size.y - 2.0)
		var ratio: float = clampf(density / 2.2, 0.0, 1.0)
		var fill_w: float = inner.size.x * ratio
		if fill_w > 0.5:
			var frect := Rect2(inner.position, Vector2(fill_w, inner.size.y))
			draw_rect(frect, fill_color)
			if is_apex and fill_w > 6.0:
				var hi_w: float = fill_w * 0.45
				draw_rect(Rect2(inner.position.x + fill_w - hi_w, inner.position.y, hi_w, inner.size.y), Color("#D8B256", 0.55))
			draw_rect(Rect2(inner.position, Vector2(fill_w, minf(2.0, inner.size.y * 0.45))), Color(1.0, 0.96, 0.85, 0.28))
		# 3 continent tier threshold notches: Thin/Ordinary 0.80, Rich 1.20, Apex 1.65 (over 2.2 scale).
		var tick_col := Color("#2A1A12", 0.65)
		for mark in [0.80, 1.20, 1.65]:
			var tx: float = roundf(inner.position.x + inner.size.x * (float(mark) / 2.2))
			draw_rect(Rect2(tx, inner.position.y, 1.0, inner.size.y), tick_col)
		if density > 2.2:
			draw_rect(Rect2(inner.end.x - 2.0, inner.position.y, 2.0, inner.size.y), Color("#F7E3A3"))


class ResonanceGauge:
	extends Control

	static var _trough_sb: StyleBoxFlat = null
	var match_val: float = 1.0
	var fill_color: Color = Color("#B98A3A")

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

	static func _get_trough() -> StyleBoxFlat:
		if _trough_sb == null:
			_trough_sb = _UI.sb(Color("#1E130C"), Illustrated.BRASS_DIM, 1, 2)
		return _trough_sb

	func _draw() -> void:
		if size.x <= 4.0 or size.y <= 2.0:
			return
		draw_style_box(_get_trough(), Rect2(Vector2.ZERO, size))
		var inner := Rect2(1.0, 1.0, size.x - 2.0, size.y - 2.0)
		var x_mid: float = inner.position.x + inner.size.x * (1.0 / 3.0)
		var u: float = clampf((match_val - 0.80) / 0.60, 0.0, 1.0)
		var x_val: float = inner.position.x + inner.size.x * u
		var sheen_h: float = minf(2.0, inner.size.y * 0.45)
		if absf(match_val - 1.0) <= 0.015:
			var bead := Rect2(x_mid - 2.0, inner.position.y, 4.0, inner.size.y)
			draw_rect(bead, Color("#B98A3A"))
			draw_rect(Rect2(bead.position, Vector2(bead.size.x, sheen_h)), Color(1.0, 0.96, 0.85, 0.28))
		elif x_val > x_mid:
			var frect := Rect2(x_mid, inner.position.y, x_val - x_mid, inner.size.y)
			draw_rect(frect, fill_color)
			draw_rect(Rect2(frect.position, Vector2(frect.size.x, sheen_h)), Color(1.0, 0.96, 0.85, 0.28))
		else:
			var frect := Rect2(x_val, inner.position.y, x_mid - x_val, inner.size.y)
			draw_rect(frect, fill_color)
			draw_rect(Rect2(frect.position, Vector2(frect.size.x, sheen_h)), Color(1.0, 0.96, 0.85, 0.28))
		# Neutral 1.00 brass reference tick.
		draw_rect(Rect2(roundf(x_mid) - 0.5, 0.0, 1.5, size.y), Color("#E6C882"))


class DangerPipMeter:
	extends Control

	var danger: int = 1
	var pip_size: float = 10.0
	var pip_gap: float = 4.0
	var colourblind: bool = false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func configure(d: int, is_compact: bool, cb: bool) -> void:
		danger = clampi(d, 0, 5)
		pip_size = 9.0 if is_compact else 10.0
		pip_gap = 3.0 if is_compact else 4.0
		colourblind = cb
		custom_minimum_size = Vector2(5.0 * pip_size + 4.0 * pip_gap + 2.0, pip_size + 4.0)
		queue_redraw()

	func _draw() -> void:
		var filled_col: Color
		if danger <= 1:
			filled_col = Color("#3B6E8C") if colourblind else Color("#5D7A4C")
		elif danger == 2:
			filled_col = Color("#B97A24")
		elif danger == 3:
			filled_col = Color("#C84B24")
		else:
			filled_col = Color("#B54500") if colourblind else Color("#A81E20")
		var unfilled_col := Color("#CBB88F")
		var unfilled_rim := Color(Illustrated.SEPIA, 0.55)
		var filled_rim := Color("#5E1214") if danger >= 4 else Color("#3B2514", 0.65)
		var cy: float = size.y * 0.5
		var r: float = pip_size * 0.45
		for i in 5:
			var cx: float = 1.0 + pip_size * 0.5 + float(i) * (pip_size + pip_gap)
			var pts := PackedVector2Array([
				Vector2(cx, cy - r),
				Vector2(cx + r, cy),
				Vector2(cx, cy + r),
				Vector2(cx - r, cy),
			])
			var closed := PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]])
			if i < danger:
				draw_colored_polygon(pts, filled_col)
				draw_polyline(closed, filled_rim, 1.0, true)
				if danger >= 4:
					draw_rect(Rect2(cx - 1.0, cy - 1.0, 2.0, 2.0), Color("#F6C88C"))
			else:
				draw_colored_polygon(pts, unfilled_col)
				draw_polyline(closed, unfilled_rim, 1.0, true)


class ElementSpectrumBar:
	extends Control

	static var _frame_sb: StyleBoxFlat = null
	static var _frame_hi_sb: StyleBoxFlat = null

	var shares: Dictionary = {}
	var colourblind: bool = false
	var _hovered_elem: String = ""
	var _focused: bool = false
	var _seg_rects: Array = []

	func _init() -> void:
		focus_mode = Control.FOCUS_ALL
		mouse_filter = Control.MOUSE_FILTER_STOP
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gui_input.connect(_on_gui_input)
		mouse_exited.connect(_on_mouse_exited)
		focus_entered.connect(func():
			_focused = true
			queue_redraw()
		)
		focus_exited.connect(func():
			_focused = false
			queue_redraw()
		)

	static func _get_frame_sb(hi: bool) -> StyleBoxFlat:
		if _frame_sb == null:
			_frame_sb = _UI.sb(Color("#1E130C"), Illustrated.BRASS, 1, 4)
		if _frame_hi_sb == null:
			_frame_hi_sb = _UI.sb(Color("#1E130C"), Color("#E6C882"), 2, 4)
		return _frame_hi_sb if hi else _frame_sb

	func _compute_segments(inner: Rect2) -> Array:
		var out: Array = []
		if inner.size.x <= 2.0:
			return out
		var active: Array = []
		var total: float = 0.0
		for elem_id in ["moc", "hoa", "tho", "kim", "thuy"]:
			var v: float = maxf(0.0, float(shares.get(elem_id, 0.0)))
			if v > 0.0:
				active.append({"id": elem_id, "share": v})
				total += v
		if active.is_empty() or total <= 0.0:
			return out
		var widths: Array = []
		var min_w: float = minf(3.0, inner.size.x / float(active.size()))
		var sum_w: float = 0.0
		var max_idx: int = 0
		var max_share: float = -1.0
		for i in active.size():
			var sh: float = float(active[i]["share"])
			var w: float = maxf(min_w, inner.size.x * (sh / total))
			widths.append(w)
			sum_w += w
			if sh > max_share:
				max_share = sh
				max_idx = i
		# Absorb any min-sliver / rounding remainder into the largest segment so right edge meets flush.
		var diff: float = inner.size.x - sum_w
		widths[max_idx] = maxf(min_w, float(widths[max_idx]) + diff)
		var cursor: float = inner.position.x
		for i in active.size():
			var w: float = float(widths[i])
			if i == active.size() - 1:
				w = maxf(0.0, inner.end.x - cursor)
			out.append({
				"id": str(active[i]["id"]),
				"share": float(active[i]["share"]),
				"rect": Rect2(cursor, inner.position.y, w, inner.size.y),
			})
			cursor += w
		return out

	func element_at(local_pos: Vector2) -> String:
		if not local_pos.is_finite():
			return ""
		var segs: Array = _seg_rects
		if segs.is_empty():
			var eff_w: float = size.x if size.x > 8.0 else maxf(200.0, custom_minimum_size.x)
			var eff_h: float = size.y if size.y > 4.0 else maxf(14.0, custom_minimum_size.y)
			segs = _compute_segments(Rect2(2.0, 2.0, eff_w - 4.0, eff_h - 4.0))
		for seg in segs:
			var r: Rect2 = seg["rect"] as Rect2
			if local_pos.x >= r.position.x and local_pos.x <= r.end.x:
				return str(seg["id"])
		return ""

	func _on_gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseMotion:
			var hit: String = element_at((ev as InputEventMouseMotion).position)
			if hit != _hovered_elem:
				_hovered_elem = hit
				queue_redraw()

	func _on_mouse_exited() -> void:
		if _hovered_elem != "":
			_hovered_elem = ""
			queue_redraw()

	func _draw() -> void:
		if size.x <= 6.0 or size.y <= 4.0:
			return
		var hi: bool = _focused or _hovered_elem != ""
		draw_style_box(_get_frame_sb(hi), Rect2(Vector2.ZERO, size))
		var inner := Rect2(2.0, 2.0, size.x - 4.0, size.y - 4.0)
		_seg_rects = _compute_segments(inner)
		if _seg_rects.is_empty():
			return
		var pal: Dictionary = (
			{
				"moc": Color("#0E8FA8"),
				"hoa": Color("#D96B14"),
				"tho": Color("#C99B3B"),
				"kim": Color("#B4BDC8"),
				"thuy": Color("#3B6EF5"),
			}
			if colourblind
			else {
				"moc": Color("#2A855C"),
				"hoa": Color("#C84B24"),
				"tho": Color("#B98532"),
				"kim": Color("#96A6B8"),
				"thuy": Color("#2F70B8"),
			}
		)
		for seg in _seg_rects:
			var eid: String = str(seg["id"])
			var rect: Rect2 = seg["rect"] as Rect2
			var col: Color = pal.get(eid, Illustrated.BRASS) as Color
			if eid == _hovered_elem:
				col = col.lightened(0.14)
			draw_rect(rect, col)
		# Top luminous silk sheen (35% height) & bottom grounding lacquer shade (22% height).
		draw_rect(Rect2(inner.position, Vector2(inner.size.x, inner.size.y * 0.35)), Color(1.0, 0.97, 0.88, 0.24))
		var shade_h: float = inner.size.y * 0.22
		draw_rect(Rect2(inner.position.x, inner.end.y - shade_h, inner.size.x, shade_h), Color(0.07, 0.04, 0.02, 0.24))
		# Crisp 1.5 px vertical dark-brass hairlines between adjacent segments.
		for i in range(1, _seg_rects.size()):
			var x_edge: float = (_seg_rects[i]["rect"] as Rect2).position.x
			draw_rect(Rect2(roundf(x_edge) - 0.75, inner.position.y, 1.5, inner.size.y), Color("#2A1A12"))
		# Top inner antique-brass bevel highlight.
		draw_rect(Rect2(inner.position, Vector2(inner.size.x, 1.0)), Color("#E6C882", 0.28))
		# Hovered segment top/bottom brass highlight.
		if _hovered_elem != "":
			for seg in _seg_rects:
				if str(seg["id"]) == _hovered_elem:
					var hr: Rect2 = seg["rect"] as Rect2
					draw_rect(Rect2(hr.position.x, hr.position.y, hr.size.x, 1.0), Color("#E6C882", 0.55))
					draw_rect(Rect2(hr.position.x, hr.end.y - 1.0, hr.size.x, 1.0), Color("#E6C882", 0.55))
					break


# --- Localization & Normalization Helpers ----------------------------------------------------------------------------


static func _tr(loc: Loc, key: String, fallback: String, params: Dictionary = {}) -> String:
	var l: Loc = loc if loc != null else HudReadouts.default_loc()
	if l != null and l.has_key(key):
		return l.t(key, params)
	var out: String = fallback
	for k in params:
		out = out.replace("{" + str(k) + "}", str(params[k]))
	return out


## Returns the localized display name for [param raw_biome] using the `ui.text_panel.biome.*` keys.
static func biome_label(loc: Loc, raw_biome: String) -> String:
	return _biome_label(loc, raw_biome)


static func _biome_label(loc: Loc, raw_biome: String) -> String:
	var slug: String = raw_biome.strip_edges().to_lower().replace(" ", "_")
	if slug == "":
		return ""
	if _KNOWN_BIOMES.has(slug):
		var pretty_fb: String = _title_case(slug.replace("_", " "))
		return _tr(loc, "ui.text_panel.biome." + slug, pretty_fb)
	return _title_case(slug.replace("_", " "))


static func _title_case(s: String) -> String:
	var words: PackedStringArray = s.strip_edges().split(" ", false)
	var out: PackedStringArray = []
	for w in words:
		if w.length() > 0:
			out.append(w.substr(0, 1).to_upper() + w.substr(1))
	return " ".join(out)


static func _parse_elem_token(raw: String) -> String:
	var k: String = raw.strip_edges().to_lower()
	if ELEM_TOKEN_MAP.has(k):
		return str(ELEM_TOKEN_MAP[k])
	return ""


static func _parse_shares_string(raw: String, shares_out: Dictionary, variants_out: Dictionary) -> void:
	if raw.strip_edges() == "":
		return
	var cleaned: String = raw.replace("·", ",").replace(";", ",").replace("variants ", "")
	for chunk in cleaned.split(","):
		var s: String = chunk.strip_edges()
		if s == "":
			continue
		var parts: PackedStringArray = s.split(" ", false)
		if parts.size() < 2:
			continue
		var num_s: String = parts[parts.size() - 1].trim_suffix("%").trim_prefix("+")
		if not num_s.is_valid_float():
			continue
		var name_s: String = " ".join(parts.slice(0, parts.size() - 1))
		var eid: String = _parse_elem_token(name_s)
		if eid == "":
			continue
		var val: float = float(num_s)
		if BASE_ELEMS.has(eid):
			shares_out[eid] = val
		elif val > 0.0:
			variants_out[eid] = val


static func _parse_legacy_land_line(val_str: String, norm: Dictionary) -> void:
	# Format: "coastal forest (tile 12,34), land density 1.25, shares Mộc 25, Thủy 30, variants bang 6.1"
	var s: String = val_str.strip_edges()
	var sh_idx: int = s.find("shares ")
	if sh_idx >= 0:
		var tail: String = s.substr(sh_idx + 7).strip_edges()
		var v_idx: int = tail.find(", variants ")
		if v_idx >= 0:
			_parse_shares_string(tail.substr(0, v_idx), norm["shares_map"], norm["variants_map"])
			_parse_shares_string(tail.substr(v_idx + 11), norm["shares_map"], norm["variants_map"])
		else:
			_parse_shares_string(tail, norm["shares_map"], norm["variants_map"])
		s = s.substr(0, sh_idx).strip_edges().trim_suffix(",")
	var dens_idx: int = s.find("land density ")
	if dens_idx >= 0:
		var after_d: String = s.substr(dens_idx + 13).strip_edges()
		var num_tok: String = after_d.split(",")[0].strip_edges().split(" ")[0]
		if num_tok.is_valid_float() and not bool(norm["has_density"]):
			norm["has_density"] = true
			norm["density_base"] = float(num_tok)
			norm["density_eff"] = float(num_tok)
		s = s.substr(0, dens_idx).strip_edges().trim_suffix(",")
	var t_open: int = s.find("(tile ")
	if t_open >= 0:
		var t_close: int = s.find(")", t_open)
		if t_close > t_open:
			var coords: PackedStringArray = s.substr(t_open + 6, t_close - t_open - 6).split(",")
			if coords.size() >= 2 and coords[0].strip_edges().is_valid_int() and coords[1].strip_edges().is_valid_int():
				if (norm["tile"] as Array).is_empty():
					norm["tile"] = [int(coords[0].strip_edges()), int(coords[1].strip_edges())]
		var b_part: String = s.substr(0, t_open).strip_edges()
		if b_part != "" and str(norm["biome"]) == "":
			norm["biome"] = b_part
	elif s != "" and str(norm["biome"]) == "":
		norm["biome"] = s


static func _parse_legacy_density_for_you(val_str: String, norm: Dictionary) -> void:
	# Format: "1.38 (place 1.25, ...); land match for you: x1.090"
	var s: String = val_str.strip_edges()
	var parts: PackedStringArray = s.split(";")
	var first: String = parts[0].strip_edges()
	var eff_tok: String = first.split(" ")[0]
	if eff_tok.is_valid_float():
		norm["has_density"] = true
		norm["density_eff"] = float(eff_tok)
		var p_idx: int = first.find("place ")
		if p_idx >= 0:
			var p_tail: String = first.substr(p_idx + 6).strip_edges()
			var p_num: String = p_tail.split(",")[0].split(")")[0].strip_edges()
			if p_num.is_valid_float():
				norm["density_base"] = float(p_num)
		elif float(norm["density_base"]) <= 0.0:
			norm["density_base"] = float(eff_tok)
	if parts.size() >= 2:
		var lm_s: String = parts[1].strip_edges()
		var x_idx: int = lm_s.rfind("x")
		if x_idx >= 0:
			var lm_tok: String = lm_s.substr(x_idx + 1).strip_edges().split(" ")[0]
			if lm_tok.is_valid_float() and not bool(norm["has_match"]):
				norm["has_match"] = true
				norm["land_match"] = float(lm_tok)


static func _parse_legacy_climate(raw: String, norm: Dictionary) -> void:
	# Format: "19.5 C, 1180 mm a year" or "14.2 °C, 980 mm a year"
	if bool(norm["has_climate"]):
		return
	var s: String = raw.strip_edges()
	if s == "":
		return
	var parts: PackedStringArray = s.split(",")
	if parts.size() >= 1:
		var t_tok: String = parts[0].strip_edges().split(" ")[0]
		if t_tok.is_valid_float():
			norm["has_climate"] = true
			norm["temp_c"] = float(t_tok)
			if parts.size() >= 2:
				var r_tok: String = parts[1].strip_edges().split(" ")[0]
				if r_tok.is_valid_int():
					norm["rain_mm"] = int(r_tok)
					return
	norm["climate_raw"] = s


static func _parse_legacy_layer3(raw: String, items_out: Array) -> void:
	for chunk in raw.split(";"):
		var s: String = chunk.strip_edges()
		if s == "":
			continue
		var nm: String = s.split(",")[0].strip_edges()
		var dd: float = 0.0
		var d_idx: int = s.find("density +")
		if d_idx >= 0:
			var tok: String = s.substr(d_idx + 9).split(",")[0].strip_edges()
			if tok.is_valid_float():
				dd = float(tok)
		if nm != "":
			items_out.append({"name": nm, "dD": dd, "push": {}})


static func _parse_legacy_site(raw: String, site_out: Dictionary) -> void:
	# Format: "spirit_herb (minor), reserve 74%, last season 18 units"
	var s: String = raw.strip_edges()
	if s == "":
		return
	var first: String = s.split(",")[0].strip_edges()
	var lp: int = first.find("(")
	var rp: int = first.find(")", lp + 1) if lp >= 0 else -1
	if lp > 0 and rp > lp:
		site_out["resource"] = first.substr(0, lp).strip_edges()
		site_out["grade"] = first.substr(lp + 1, rp - lp - 1).strip_edges()
	else:
		site_out["resource"] = first
	var r_idx: int = s.find("reserve ")
	if r_idx >= 0:
		var pct_s: String = s.substr(r_idx + 8).split("%")[0].strip_edges()
		if pct_s.is_valid_float():
			site_out["reserve"] = float(pct_s)
			site_out["reserve_max"] = 100.0
	var l_idx: int = s.find("last season ")
	if l_idx >= 0:
		var out_s: String = s.substr(l_idx + 12).split(" ")[0].strip_edges()
		if out_s.is_valid_int():
			site_out["last_output"] = int(out_s)


## Normalizes both structured [method TextPanel.open_place_details] and legacy [method TextPanel.open_panel] payloads
## into one canonical dictionary for the 3-tier Geomantic Plate, preserving any non-duplicated extra stat rows.
static func normalize_place_land(place: Dictionary) -> Dictionary:
	var norm: Dictionary = {
		"place_id": str(place.get("id", "")),
		"has_density": false,
		"density_base": 0.0,
		"density_eff": 0.0,
		"qi_mult_divine": 1.0,
		"density_lines": [],
		"density_cap": INF,
		"has_match": false,
		"land_match": 0.0,
		"land_match_lines": Array(place.get("land_match_lines", [])).duplicate(),
		"has_danger": place.has("danger"),
		"danger": int(place.get("danger", 0)),
		"biome": str(place.get("biome", "")),
		"tile": Array(place.get("tile", [])).duplicate(),
		"has_climate": place.has("temp_c"),
		"temp_c": float(place.get("temp_c", 0.0)),
		"rain_mm": int(place.get("rain_mm", 0)),
		"climate_raw": "",
		"shares_map": {},
		"variants_map": {},
		"player_elements": PackedStringArray(),
		"layer3_items": [],
		"site_data": {},
		"great_project": {},
		"route_seasons": float(place.get("route_seasons", -1.0)) if place.has("route_seasons") else -1.0,
		"route_hops": int(place.get("route_hops", 0)),
		"teleport_fee": int(place.get("teleport_fee", -1)) if place.has("teleport_fee") else -1,
		"blink_ready": bool(place.get("blink_ready", false)),
		"extra_stats": [],
	}

	# Player Spirit Root elements.
	var pe_raw: Variant = place.get("player_elements", null)
	if pe_raw is PackedStringArray or pe_raw is Array:
		for el in pe_raw:
			var es: String = str(el).strip_edges().to_lower()
			if es != "" and not (norm["player_elements"] as PackedStringArray).has(es):
				(norm["player_elements"] as PackedStringArray).append(es)

	# Structured density & breakdown (ADR-0006 UI DTO boundary: preserve natural density_base vs pre-projected density).
	if place.has("density") or place.has("density_base"):
		norm["has_density"] = true
		norm["density_base"] = float(place.get("density_base", place.get("density", 1.0)))
		norm["density_eff"] = float(place.get("density", norm["density_base"]))
	if place.has("qi_mult_divine"):
		norm["qi_mult_divine"] = float(place.get("qi_mult_divine", 1.0))
	var bd_v: Variant = place.get("density_breakdown", null)
	if bd_v is Dictionary and not (bd_v as Dictionary).is_empty():
		var bd: Dictionary = bd_v as Dictionary
		norm["has_density"] = true
		if not place.has("density_base") and bd.has("base"):
			norm["density_base"] = float(bd["base"])
		if bd.has("total"):
			norm["density_eff"] = float(bd["total"])
		if bd.has("lines"):
			norm["density_lines"] = Array(bd["lines"]).duplicate()
		if bd.has("cap"):
			norm["density_cap"] = float(bd["cap"])

	# Structured land match.
	if place.has("land_match") and float(place.get("land_match", 0.0)) > 0.0:
		norm["has_match"] = true
		norm["land_match"] = float(place.get("land_match", 1.0))

	# Structured shares & variants.
	var sm_v: Variant = place.get("shares_map", null)
	if sm_v is Dictionary and not (sm_v as Dictionary).is_empty():
		for k in (sm_v as Dictionary):
			norm["shares_map"][str(k)] = float((sm_v as Dictionary)[k])
	var vm_v: Variant = place.get("variants_map", null)
	if vm_v is Dictionary and not (vm_v as Dictionary).is_empty():
		for k in (vm_v as Dictionary):
			var vv: float = float((vm_v as Dictionary)[k])
			if vv > 0.0:
				norm["variants_map"][str(k)] = vv
	if (norm["shares_map"] as Dictionary).is_empty() and str(place.get("shares", "")) != "":
		_parse_shares_string(str(place["shares"]), norm["shares_map"], norm["variants_map"])

	# Climate fallback string.
	if not bool(norm["has_climate"]) and str(place.get("climate", "")) != "":
		_parse_legacy_climate(str(place["climate"]), norm)

	# Structured Layer 3 / Site / Great Project.
	var l3_v: Variant = place.get("layer3_items", null)
	if l3_v is Array and not (l3_v as Array).is_empty():
		norm["layer3_items"] = (l3_v as Array).duplicate(true)
	elif str(place.get("layer3", "")) != "":
		_parse_legacy_layer3(str(place["layer3"]), norm["layer3_items"])

	var sd_v: Variant = place.get("site_data", null)
	if sd_v is Dictionary and not (sd_v as Dictionary).is_empty():
		norm["site_data"] = (sd_v as Dictionary).duplicate(true)
	elif str(place.get("site", "")) != "":
		_parse_legacy_site(str(place["site"]), norm["site_data"])

	var gp_v: Variant = place.get("great_project", null)
	if gp_v is Dictionary and not (gp_v as Dictionary).is_empty():
		norm["great_project"] = (gp_v as Dictionary).duplicate(true)

	# Legacy stats array / dictionary: promote known Land/Qi prefixes into structured fields and keep any other rows.
	var st_raw: Variant = place.get("stats", null)
	var rows: Array = []
	if st_raw is Array:
		for item in st_raw:
			if item is Dictionary:
				rows.append(item)
			else:
				rows.append({"label": "", "value": str(item), "tone": "ink"})
	elif st_raw is Dictionary:
		for k in (st_raw as Dictionary).keys():
			rows.append({"label": str(k), "value": str(st_raw[k]), "tone": "ink"})
	for row in rows:
		var lbl: String = str(row.get("label", "")).strip_edges()
		var lbl_low: String = lbl.to_lower()
		var val_s: String = str(row.get("value", "")).strip_edges()
		if lbl_low == "land":
			_parse_legacy_land_line(val_s, norm)
		elif lbl_low == "climate":
			_parse_legacy_climate(val_s, norm)
		elif lbl_low == "density for you":
			_parse_legacy_density_for_you(val_s, norm)
		elif lbl_low == "layer 3":
			if (norm["layer3_items"] as Array).is_empty():
				_parse_legacy_layer3(val_s, norm["layer3_items"])
		elif lbl_low == "site" or lbl_low == "resource site":
			if (norm["site_data"] as Dictionary).is_empty():
				_parse_legacy_site(val_s, norm["site_data"])
		elif lbl_low == "element shares":
			if (norm["shares_map"] as Dictionary).is_empty():
				_parse_shares_string(val_s, norm["shares_map"], norm["variants_map"])
		elif lbl_low == "danger":
			if not bool(norm["has_danger"]) and val_s.split(" ")[0].is_valid_int():
				norm["has_danger"] = true
				norm["danger"] = int(val_s.split(" ")[0])
		elif val_s != "":
			(norm["extra_stats"] as Array).append(row)

	return norm


## Returns true if the normalized land dictionary has any Tier 1, Tier 2, Tier 3, or extra stat content to show.
static func has_any_content(norm: Dictionary) -> bool:
	return (
		bool(norm.get("has_density", false))
		or bool(norm.get("has_match", false))
		or bool(norm.get("has_danger", false))
		or str(norm.get("biome", "")) != ""
		or bool(norm.get("has_climate", false))
		or str(norm.get("climate_raw", "")) != ""
		or not (norm.get("shares_map", {}) as Dictionary).is_empty()
		or not (norm.get("variants_map", {}) as Dictionary).is_empty()
		or not (norm.get("layer3_items", []) as Array).is_empty()
		or not (norm.get("site_data", {}) as Dictionary).is_empty()
		or not (norm.get("great_project", {}) as Dictionary).is_empty()
		or float(norm.get("route_seasons", -1.0)) >= 0.0
		or int(norm.get("teleport_fee", -1)) >= 0
		or bool(norm.get("blink_ready", false))
		or not (norm.get("extra_stats", []) as Array).is_empty()
	)


# --- Public 3-Tier Builder -------------------------------------------------------------------------------------------


## Appends Tiers 1–3 of the Imperial Cartographer's Geomantic Plate directly into [param st_col] (inside `StatsCard`).
static func build(st_col: VBoxContainer, norm: Dictionary, loc: Loc, colourblind: bool, c: bool) -> void:
	_build_tier1_kpis(st_col, norm, loc, colourblind, c)
	_build_tier2_spectrum(st_col, norm, loc, colourblind, c)
	_build_tier3_features(st_col, norm, loc, colourblind, c)


# --- Tier 1: KPI Strip (Spirit Density | Qi Match | Terrain & Danger) ------------------------------------------------


static func _density_tier(d: float, loc: Loc, cb: bool) -> Dictionary:
	if d < 0.80:
		return {
			"label": _tr(loc, "ui.text_panel.density_tier.thin", "Thin"),
			"bg": THIN_BG,
			"ink": THIN_INK,
			"fill": THIN_FILL,
			"apex": false,
		}
	if d < 1.20:
		return {
			"label": _tr(loc, "ui.text_panel.density_tier.ordinary", "Ordinary"),
			"bg": ORD_BG,
			"ink": ORD_INK,
			"fill": ORD_FILL,
			"apex": false,
		}
	if d < 1.65:
		return {
			"label": _tr(loc, "ui.text_panel.density_tier.rich", "Rich Vein"),
			"bg": RICH_BG_CB if cb else RICH_BG,
			"ink": RICH_INK_CB if cb else RICH_INK,
			"fill": RICH_FILL_CB if cb else RICH_FILL,
			"apex": false,
		}
	return {
		"label": _tr(loc, "ui.text_panel.density_tier.apex", "Apex Vein"),
		"bg": APEX_BG,
		"ink": APEX_INK,
		"fill": APEX_FILL,
		"apex": true,
	}


static func _match_band(m: float, loc: Loc, cb: bool) -> Dictionary:
	var md: float = snappedf(m, 0.01)
	if md >= 1.15:
		return {
			"label": _tr(loc, "ui.text_panel.match_band.resonant", "Resonant"),
			"bg": RICH_BG_CB if cb else RICH_BG,
			"ink": RICH_INK_CB if cb else RICH_INK,
			"fill": RICH_FILL_CB if cb else RICH_FILL,
		}
	if md >= 1.03:
		return {
			"label": _tr(loc, "ui.text_panel.match_band.favorable", "Favorable"),
			"bg": FAV_BG_CB if cb else FAV_BG,
			"ink": FAV_INK_CB if cb else FAV_INK,
			"fill": FAV_FILL_CB if cb else FAV_FILL,
		}
	if md >= 0.95:
		return {
			"label": _tr(loc, "ui.text_panel.match_band.balanced", "Balanced"),
			"bg": ORD_BG,
			"ink": ORD_INK,
			"fill": ORD_FILL,
		}
	return {
		"label": _tr(loc, "ui.text_panel.match_band.dissonant", "Dissonant"),
		"bg": DIS_BG,
		"ink": DIS_INK_CB if cb else DIS_INK,
		"fill": DIS_FILL_CB if cb else DIS_FILL,
	}


static func _danger_meta(d: int, loc: Loc, cb: bool) -> Dictionary:
	var dc: int = clampi(d, 0, 5)
	if dc <= 1:
		return {
			"label": _tr(loc, "ui.text_panel.danger_tier.calm", "Calm"),
			"ink": Color("#1B5A8C") if cb else Color("#1E4D45"),
		}
	if dc == 2:
		return {
			"label": _tr(loc, "ui.text_panel.danger_tier.watchful", "Watchful"),
			"ink": ORD_INK,
		}
	if dc == 3:
		return {
			"label": _tr(loc, "ui.text_panel.danger_tier.perilous", "Perilous"),
			"ink": Color("#8F3500") if cb else Color("#9C3315"),
		}
	if dc == 4:
		return {
			"label": _tr(loc, "ui.text_panel.danger_tier.deadly", "Deadly"),
			"ink": DIS_INK_CB if cb else DIS_INK,
		}
	return {
		"label": _tr(loc, "ui.text_panel.danger_tier.abyssal", "Abyssal"),
		"ink": DIS_INK_CB if cb else APEX_INK,
	}


static func _make_kpi_card(node_name: String, c: bool) -> Array:
	var pad: float = 5.0 if c else 6.0
	var card := _UI.panel(null, Illustrated.recess(CARD_BG, Color(Illustrated.SEPIA, 0.72), 1, pad, 3), node_name, true)
	card.custom_minimum_size = Vector2(0, 0)
	card.focus_mode = Control.FOCUS_ALL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var col := _UI.vbox(card, 3 if c else 4, "", true)
	return [card, col]


static func _add_kpi_header(col: VBoxContainer, icon_path: String, title_txt: String, c: bool) -> void:
	var hdr := _UI.hbox(col, 4, "", true)
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex: Texture2D = Illustrated.tex(icon_path)
	if tex != null:
		var ic := _UI.tex_rect(hdr, tex, Vector2(14, 14) if c else Vector2(16, 16))
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lbl := _UI.lbl(hdr, title_txt.to_upper(), 10 if c else 11, Illustrated.GILT, false, &"RowLabel")
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lbl.clip_text = true
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE


static func _make_micro_pill(node_name: String, text: String, bg: Color, edge: Color, fg: Color, c: bool) -> PanelContainer:
	var p := _UI.pill(text, bg, edge, fg, 10 if c else 11, 5.0 if c else 6.0, 1.0 if c else 2.0, &"", node_name)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for ch in p.get_children():
		if ch is Control:
			(ch as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


static func _build_tier1_kpis(parent: VBoxContainer, norm: Dictionary, loc: Loc, cb: bool, c: bool) -> void:
	var has_density: bool = bool(norm.get("has_density", false))
	var has_match: bool = bool(norm.get("has_match", false))
	var has_terrain: bool = (
		bool(norm.get("has_danger", false))
		or str(norm.get("biome", "")) != ""
		or bool(norm.get("has_climate", false))
		or str(norm.get("climate_raw", "")) != ""
	)
	if not has_density and not has_match and not has_terrain:
		return

	var block := _UI.vbox(parent, 5 if c else 6, "LandKpiBlock", true)
	var dens_card: PanelContainer = _build_density_card(norm, loc, cb, c) if has_density else null
	var match_card: PanelContainer = _build_match_card(norm, loc, cb, c) if has_match else null

	if c:
		# Compact 2+1 layout: Density + Match side by side, Terrain & Danger full-width strip underneath.
		var top_cards: Array = []
		if dens_card != null:
			top_cards.append(dens_card)
		if match_card != null:
			top_cards.append(match_card)
		if not top_cards.is_empty():
			var grid := _UI.grid(block, top_cards.size(), 5, 5, "LandKpiTopGrid", true)
			for kc in top_cards:
				grid.add_child(kc)
		if has_terrain:
			block.add_child(_build_terrain_strip_compact(norm, loc, cb))
	else:
		# Standard 3-up (or N-up if fewer than 3 KPI cards exist).
		var cards: Array = []
		if dens_card != null:
			cards.append(dens_card)
		if match_card != null:
			cards.append(match_card)
		if has_terrain:
			cards.append(_build_terrain_card_standard(norm, loc, cb))
		var grid := _UI.grid(block, cards.size(), 6, 6, "LandKpiGrid", true)
		for kc in cards:
			grid.add_child(kc)


static func _build_density_card(norm: Dictionary, loc: Loc, cb: bool, c: bool) -> PanelContainer:
	var eff: float = float(norm.get("density_eff", norm.get("density_base", 1.0)))
	var base: float = float(norm.get("density_base", eff))
	var delta: float = eff - base
	var tier: Dictionary = _density_tier(eff, loc, cb)
	var pair: Array = _make_kpi_card("KpiDensityCard", c)
	var card: PanelContainer = pair[0]
	var col: VBoxContainer = pair[1]

	var title_txt: String = _tr(loc, "ui.text_panel.spirit_density", "Spirit Density")
	_add_kpi_header(col, ICON_DENSITY, title_txt, c)

	var val_row := _UI.hbox(col, 4, "DensityValueRow", true)
	val_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var num_box := _UI.hbox(val_row, 3, "", false)
	num_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	num_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var num_lbl := _UI.lbl(num_box, "%.2f" % eff, 18 if c else 21, Illustrated.INK, false, &"HeadingLabel", "DensityValue")
	num_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	num_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if delta > 0.005:
		var d_lbl := _UI.lbl(
			num_box,
			"+%.2f" % delta,
			10 if c else 11,
			RICH_INK_CB if cb else RICH_INK,
			false,
			&"RowLabel",
			"DensityDelta"
		)
		d_lbl.size_flags_vertical = Control.SIZE_SHRINK_END
		d_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pill := _make_micro_pill(
		"DensityTierPill",
		str(tier["label"]),
		tier["bg"] as Color,
		Color(tier["ink"] as Color, 0.45),
		tier["ink"] as Color,
		c
	)
	val_row.add_child(pill)

	var d_sp := Control.new()
	d_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	d_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(d_sp)

	var gauge := DensityGauge.new()
	gauge.name = "DensityGauge"
	gauge.density = eff
	gauge.fill_color = tier["fill"] as Color
	gauge.is_apex = bool(tier["apex"])
	gauge.custom_minimum_size = Vector2(0, 6.0 if c else 7.0)
	gauge.accessibility_name = "%s %.2f, %s" % [title_txt, eff, str(tier["label"])]
	col.add_child(gauge)

	var tip_lines: Array = [
		_tr(loc, "ui.text_panel.density_base_line", "Base land density: {p0}", {"p0": "%.2f" % base}),
	]
	if absf(delta) > 0.005:
		tip_lines.append(_tr(loc, "ui.text_panel.density_effective_line", "Effective for you: {p0}", {"p0": "%.2f" % eff}))
	for ln in Array(norm.get("density_lines", [])):
		var s: String = str(ln).strip_edges()
		if s != "":
			tip_lines.append(s)
	var pid: String = str(norm.get("place_id", ""))
	card.accessibility_name = "%s %.2f (%s)" % [title_txt, eff, str(tier["label"])]
	TooltipLayer.set_tip(
		card,
		{
			"id": "place_density:" + pid,
			"title": title_txt,
			"fact": "%.2f · %s" % [eff, str(tier["label"])],
			"summary": _tr(
				loc,
				"ui.text_panel.density_tip_summary",
				"Cultivation speed scales directly with local Spirit Density."
			),
			"lines": tip_lines,
			"wiki": "linh_khi",
		}
	)
	return card


static func _build_match_card(norm: Dictionary, loc: Loc, cb: bool, c: bool) -> PanelContainer:
	var lm: float = float(norm.get("land_match", 1.0))
	var band: Dictionary = _match_band(lm, loc, cb)
	var pair: Array = _make_kpi_card("KpiMatchCard", c)
	var card: PanelContainer = pair[0]
	var col: VBoxContainer = pair[1]

	var hdr_txt: String = _tr(loc, "ui.text_panel.qi_match", "Qi Match")
	_add_kpi_header(col, ICON_MATCH, hdr_txt, c)

	var val_row := _UI.hbox(col, 4, "MatchValueRow", true)
	val_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var num_lbl := _UI.lbl(
		val_row,
		"×%.2f" % lm,
		18 if c else 21,
		band["ink"] as Color,
		false,
		&"HeadingLabel",
		"MatchValue"
	)
	num_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	num_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	num_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pill := _make_micro_pill(
		"MatchBandPill",
		str(band["label"]),
		band["bg"] as Color,
		Color(band["ink"] as Color, 0.45),
		band["ink"] as Color,
		c
	)
	val_row.add_child(pill)

	var m_sp := Control.new()
	m_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	m_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(m_sp)

	var gauge := ResonanceGauge.new()
	gauge.name = "ResonanceGauge"
	gauge.match_val = lm
	gauge.fill_color = band["fill"] as Color
	gauge.custom_minimum_size = Vector2(0, 6.0 if c else 7.0)
	gauge.accessibility_name = "%s ×%.2f, %s" % [hdr_txt, lm, str(band["label"])]
	col.add_child(gauge)

	var res_title: String = _tr(loc, "ui.text_panel.qi_resonance", "Qi Resonance")
	var pid: String = str(norm.get("place_id", ""))
	card.accessibility_name = "%s ×%.2f (%s)" % [res_title, lm, str(band["label"])]
	TooltipLayer.set_tip(
		card,
		{
			"id": "place_match:" + pid,
			"title": res_title,
			"fact": "×%.3f (%s)" % [lm, str(band["label"])],
			"summary": _tr(
				loc,
				"ui.text_panel.match_tip_summary",
				"How well this place's Five-Element and rare variant qi align with your Spirit Root."
			),
			"lines": Array(norm.get("land_match_lines", [])),
			"wiki": "linh_can",
		}
	)
	return card


static func _format_coords(tile: Array) -> String:
	if tile.size() >= 2:
		return "(%d, %d)" % [int(tile[0]), int(tile[1])]
	return ""


static func _format_climate(norm: Dictionary) -> String:
	if bool(norm.get("has_climate", false)):
		return "%.1f °C · %d mm" % [float(norm.get("temp_c", 0.0)), int(norm.get("rain_mm", 0))]
	return str(norm.get("climate_raw", ""))


static func _build_terrain_tooltip(card: Control, norm: Dictionary, loc: Loc, biome_s: String, coords_s: String, climate_s: String, d_meta: Dictionary) -> void:
	var has_danger: bool = bool(norm.get("has_danger", false))
	var d_val: int = int(norm.get("danger", 0))
	var lines: Array = []
	if biome_s != "":
		lines.append(biome_s + ((" " + coords_s) if coords_s != "" else ""))
	if climate_s != "":
		lines.append(climate_s)
	if has_danger:
		lines.append(
			_tr(
				loc,
				"ui.text_panel.danger_of_5",
				"Danger {p0} / 5 · {p1}",
				{"p0": d_val, "p1": str(d_meta["label"])}
			)
		)
	var title_txt: String = _tr(loc, "ui.text_panel.terrain_danger", "Terrain & Danger")
	var fact_bits: PackedStringArray = []
	if biome_s != "":
		fact_bits.append(biome_s)
	if has_danger:
		fact_bits.append(str(d_meta["label"]))
	card.accessibility_name = "%s: %s" % [title_txt, ", ".join(PackedStringArray(lines))]
	TooltipLayer.set_tip(
		card,
		{
			"id": "place_terrain:" + str(norm.get("place_id", "")),
			"title": title_txt,
			"fact": " · ".join(fact_bits),
			"summary": _tr(
				loc,
				"ui.text_panel.terrain_tip_summary",
				"Local terrain, climate, and encounter danger rating (1–5)."
			),
			"lines": lines,
		}
	)


static func _build_terrain_card_standard(norm: Dictionary, loc: Loc, cb: bool) -> PanelContainer:
	var pair: Array = _make_kpi_card("KpiTerrainCard", false)
	var card: PanelContainer = pair[0]
	var col: VBoxContainer = pair[1]

	_add_kpi_header(col, ICON_TERRAIN, _tr(loc, "ui.text_panel.terrain_danger", "Terrain & Danger"), false)

	var biome_s: String = _biome_label(loc, str(norm.get("biome", "")))
	var coords_s: String = _format_coords(Array(norm.get("tile", [])))
	var climate_s: String = _format_climate(norm)
	var has_danger: bool = bool(norm.get("has_danger", false))
	var d_val: int = int(norm.get("danger", 0))
	var d_meta: Dictionary = _danger_meta(d_val, loc, cb)

	if biome_s != "" or coords_s != "":
		var b_row := _UI.hbox(col, 4, "BiomeRow", true)
		b_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var b_lbl := _UI.lbl(
			b_row,
			biome_s if biome_s != "" else _tr(loc, "ui.text_panel.land", "Land"),
			13,
			Illustrated.INK,
			false,
			&"RowLabel",
			"BiomeLabel"
		)
		b_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b_lbl.clip_text = true
		b_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if coords_s != "":
			var c_lbl := _UI.lbl(b_row, coords_s, 10, MUTED_SEPIA, false, &"", "CoordsLabel")
			c_lbl.size_flags_horizontal = Control.SIZE_SHRINK_END
			c_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			c_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if climate_s != "":
		var cl_lbl := _UI.lbl(col, climate_s, 11, MUTED_SEPIA, false, &"", "ClimateLabel")
		cl_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cl_lbl.clip_text = true
		cl_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		cl_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if has_danger:
		var d_row := _UI.hbox(col, 5, "DangerRow", true)
		d_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var meter := DangerPipMeter.new()
		meter.name = "DangerPipMeter"
		meter.configure(d_val, false, cb)
		meter.accessibility_name = _tr(
			loc,
			"ui.text_panel.danger_of_5",
			"Danger {p0} / 5 · {p1}",
			{"p0": d_val, "p1": str(d_meta["label"])}
		)
		d_row.add_child(meter)
		var dw := _UI.lbl(d_row, str(d_meta["label"]), 11, d_meta["ink"] as Color, false, &"RowLabel", "DangerWordLabel")
		dw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dw.clip_text = true
		dw.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		dw.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_build_terrain_tooltip(card, norm, loc, biome_s, coords_s, climate_s, d_meta)
	return card


static func _build_terrain_strip_compact(norm: Dictionary, loc: Loc, cb: bool) -> PanelContainer:
	var pair: Array = _make_kpi_card("KpiTerrainStrip", true)
	var card: PanelContainer = pair[0]
	var col: VBoxContainer = pair[1]

	var biome_s: String = _biome_label(loc, str(norm.get("biome", "")))
	var coords_s: String = _format_coords(Array(norm.get("tile", [])))
	var climate_s: String = _format_climate(norm)
	var has_danger: bool = bool(norm.get("has_danger", false))
	var d_val: int = int(norm.get("danger", 0))
	var d_meta: Dictionary = _danger_meta(d_val, loc, cb)

	var row := _UI.hbox(col, 8, "TerrainStripRow", true)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var left := _UI.vbox(row, 2, "TerrainLeft", true)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top_l := _UI.hbox(left, 5, "", true)
	top_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex: Texture2D = Illustrated.tex(ICON_TERRAIN)
	if tex != null:
		var ic := _UI.tex_rect(top_l, tex, Vector2(14, 14))
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var b_lbl := _UI.lbl(
		top_l,
		biome_s if biome_s != "" else _tr(loc, "ui.text_panel.terrain_danger", "Terrain & Danger"),
		13,
		Illustrated.INK,
		false,
		&"RowLabel",
		"BiomeLabel"
	)
	b_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_lbl.clip_text = true
	b_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if coords_s != "":
		var c_lbl := _UI.lbl(top_l, coords_s, 10, MUTED_SEPIA, false, &"", "CoordsLabel")
		c_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		c_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if climate_s != "":
		var cl_lbl := _UI.lbl(left, climate_s, 10, MUTED_SEPIA, false, &"", "ClimateLabel")
		cl_lbl.clip_text = true
		cl_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		cl_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if has_danger:
		var vdiv := ColorRect.new()
		vdiv.color = Color(Illustrated.SEPIA, 0.35)
		vdiv.custom_minimum_size = Vector2(1, 0)
		vdiv.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vdiv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(vdiv)
		var right := _UI.vbox(row, 1, "TerrainDangerRight", false)
		right.size_flags_horizontal = Control.SIZE_SHRINK_END
		right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		right.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var meter := DangerPipMeter.new()
		meter.name = "DangerPipMeter"
		meter.configure(d_val, true, cb)
		meter.size_flags_horizontal = Control.SIZE_SHRINK_END
		meter.accessibility_name = _tr(
			loc,
			"ui.text_panel.danger_of_5",
			"Danger {p0} / 5 · {p1}",
			{"p0": d_val, "p1": str(d_meta["label"])}
		)
		right.add_child(meter)
		var dw := _UI.lbl(right, str(d_meta["label"]), 11, d_meta["ink"] as Color, false, &"RowLabel", "DangerWordLabel")
		dw.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		dw.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_build_terrain_tooltip(card, norm, loc, biome_s, coords_s, climate_s, d_meta)
	return card


# --- Tier 2: Five-Element Qi Spectrum & Rare Variant Lacquer Badges --------------------------------------------------


static func _make_emblem_mount(elem_id: String, icon_sz: int, cb: bool) -> PanelContainer:
	var meta: Dictionary = RosewoodTheme.element_meta(elem_id, cb)
	var mount := _UI.panel(null, _UI.sb(RosewoodTheme.ELEMENT_CHIP_BG, meta["color"] as Color, 1, 2, 1.0, 1.0), "ElementEmblem")
	mount.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mount.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tr := _UI.tex_rect(
		mount,
		RosewoodTheme.element_icon_texture(elem_id, cb),
		Vector2(icon_sz, icon_sz),
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
		"ElementIcon"
	)
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return mount


static func _build_tier2_spectrum(parent: VBoxContainer, norm: Dictionary, loc: Loc, cb: bool, c: bool) -> void:
	var shares_map: Dictionary = Dictionary(norm.get("shares_map", {}))
	var variants_map: Dictionary = Dictionary(norm.get("variants_map", {}))
	var active_variants: Array = []
	for vk in VARIANT_ELEMS:
		if variants_map.has(vk) and float(variants_map[vk]) > 0.05:
			active_variants.append({"id": vk, "val": float(variants_map[vk])})
	for vk in variants_map.keys():
		var ks: String = str(vk)
		if not VARIANT_ELEMS.has(ks) and float(variants_map[vk]) > 0.05:
			active_variants.append({"id": ks, "val": float(variants_map[vk])})
	active_variants.sort_custom(func(a, b): return float(a["val"]) > float(b["val"]))

	var has_shares: bool = false
	var dom_id: String = ""
	var dom_share: float = -1.0
	for eid in BASE_ELEMS:
		var sv: float = maxf(0.0, float(shares_map.get(eid, 0.0)))
		if sv > 0.0:
			has_shares = true
		if sv > dom_share:
			dom_share = sv
			dom_id = eid

	if not has_shares and active_variants.is_empty():
		return

	var player_elems: PackedStringArray = PackedStringArray(norm.get("player_elements", PackedStringArray()))
	var card := _UI.panel(
		parent,
		Illustrated.recess(CARD_BG, Color(Illustrated.SEPIA, 0.72), 1, 6.0 if c else 8.0, 3),
		"QiSpectrumCard",
		true
	)
	var col := _UI.vbox(card, 5 if c else 6, "", true)

	if has_shares:
		# 2A) Header row + Dominant Element Callout Pill.
		var hdr := _UI.hbox(col, 6, "QiSpectrumHeader", true)
		var title_txt: String = _tr(loc, "ui.text_panel.five_element_qi", "Five-Element Qi")
		var h_lbl := _UI.lbl(hdr, title_txt.to_upper(), 10 if c else 11, Illustrated.GILT, false, &"RowLabel")
		h_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h_lbl.clip_text = true
		h_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

		var is_dominant: bool = dom_id != "" and dom_share >= 26.0
		var dom_pill := _UI.panel(
			hdr,
			_UI.sb(CALLOUT_BG, Illustrated.BRASS, 1, 3, 5.0 if c else 6.0, 1.0 if c else 2.0),
			"DominantQiPill"
		)
		dom_pill.size_flags_horizontal = Control.SIZE_SHRINK_END
		dom_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var dom_row := _UI.hbox(dom_pill, 4)
		if is_dominant:
			var d_meta: Dictionary = RosewoodTheme.element_meta(dom_id, cb, loc)
			dom_row.add_child(_make_emblem_mount(dom_id, 12 if c else 14, cb))
			var dom_txt: String = _tr(
				loc,
				"ui.text_panel.dominant_fmt",
				"{p0}-dominant · {p1}%",
				{"p0": str(d_meta["label"]), "p1": int(round(dom_share))}
			)
			_UI.lbl(dom_row, dom_txt, 10 if c else 11, Illustrated.GILT, false, &"RowLabel", "DominantQiLabel")
		else:
			_UI.lbl(
				dom_row,
				_tr(loc, "ui.text_panel.balanced_qi", "Balanced Qi"),
				10 if c else 11,
				MUTED_SEPIA,
				false,
				&"RowLabel",
				"DominantQiLabel"
			)

		# 2B) Custom _draw() Proportional ElementSpectrumBar.
		var bar := ElementSpectrumBar.new()
		bar.name = "ElementSpectrumBar"
		bar.shares = shares_map.duplicate()
		bar.colourblind = cb
		bar.custom_minimum_size = Vector2(0, 14.0 if c else 18.0)
		var a11y_parts: PackedStringArray = []
		var summary_lines: Array = []
		for eid in BASE_ELEMS:
			var m: Dictionary = RosewoodTheme.element_meta(eid, cb, loc)
			var pct_f: float = float(shares_map.get(eid, 0.0))
			var pct_i: int = int(round(pct_f))
			a11y_parts.append("%s %d%%" % [str(m["label"]), pct_i])
			var line_s: String = "%s (%s): %.1f%%" % [str(m["label"]), str(m["glyph"]), pct_f]
			if player_elems.has(eid):
				line_s += " ◆"
			summary_lines.append(line_s)
		bar.accessibility_name = "%s: %s" % [title_txt, ", ".join(a11y_parts)]
		var pid: String = str(norm.get("place_id", ""))
		TooltipLayer.set_tip(
			bar,
			func(local_pos: Vector2) -> Dictionary:
				var hit_id: String = bar.element_at(local_pos)
				if hit_id != "":
					var hm: Dictionary = RosewoodTheme.element_meta(hit_id, cb, loc)
					var hv: float = float(shares_map.get(hit_id, 0.0))
					var notes: Array = []
					if hit_id == dom_id and dom_share >= 26.0:
						notes.append(_tr(loc, "ui.text_panel.dominant_element_note", "Dominant element of this land"))
					if player_elems.has(hit_id):
						notes.append(_tr(loc, "ui.text_panel.matches_spirit_root", "Matches your Spirit Root"))
					for sl in summary_lines:
						notes.append(sl)
					return {
						"id": "place_qi_seg:%s:%s" % [pid, hit_id],
						"title": "%s (%s)" % [str(hm["label"]), str(hm["glyph"])],
						"fact": "%.1f%%" % hv,
						"summary": _tr(
							loc,
							"ui.text_panel.spectrum_tip_summary",
							"The five base elements sum to 100% of this place's ambient qi."
						),
						"lines": notes,
						"wiki": "linh_khi",
					}
				return {
					"id": "place_qi_bar:" + pid,
					"title": title_txt,
					"fact": ", ".join(a11y_parts),
					"summary": _tr(
						loc,
						"ui.text_panel.spectrum_tip_summary",
						"The five base elements sum to 100% of this place's ambient qi."
					),
					"lines": summary_lines,
					"wiki": "linh_khi",
				}
		)
		col.add_child(bar)

		# 2C) Five-Element Legend Chips (5-col Grid at standard; HFlowContainer at compact).
		var legend_host: Control
		if c:
			legend_host = _UI.hflow(col, 4, 4, "ElementLegendGrid")
		else:
			legend_host = _UI.grid(col, 5, 4, 4, "ElementLegendGrid", true)
		legend_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		for eid in BASE_ELEMS:
			var pct_f: float = maxf(0.0, float(shares_map.get(eid, 0.0)))
			var pct_i: int = int(round(pct_f))
			var meta: Dictionary = RosewoodTheme.element_meta(eid, cb, loc)
			var is_dom_chip: bool = is_dominant and eid == dom_id
			var is_match: bool = player_elems.has(eid)

			var chip_sb: StyleBoxFlat
			if is_dom_chip:
				chip_sb = Illustrated.recess(Color("#EDE2C2"), Illustrated.BRASS, 2, 3.0 if c else 4.0, 3)
			else:
				chip_sb = Illustrated.recess(Color("#DFD0A9"), Color(Illustrated.SEPIA, 0.55), 1, 3.0 if c else 4.0, 3)
				if is_match:
					chip_sb.border_width_left = 2
					chip_sb.border_color = RICH_INK_CB if cb else RICH_INK

			var chip := _UI.panel(legend_host, chip_sb, "ElementChip_" + eid, not c)
			chip.custom_minimum_size = Vector2(0, 0)
			chip.focus_mode = Control.FOCUS_ALL
			chip.mouse_filter = Control.MOUSE_FILTER_STOP
			if pct_i == 0:
				chip.modulate.a = 0.55

			var crow := _UI.hbox(chip, 4, "", not c)
			crow.mouse_filter = Control.MOUSE_FILTER_IGNORE
			crow.add_child(_make_emblem_mount(eid, 14 if c else 16, cb))

			var match_mark: String = " ◆" if is_match else ""
			if c:
				var clbl := _UI.lbl(
					crow,
					"%s %d%%%s" % [str(meta["label"]), pct_i, match_mark],
					11,
					Illustrated.GILT if is_dom_chip else Illustrated.INK,
					false,
					&"RowLabel" if is_dom_chip else &"",
					"ChipText"
				)
				clbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				clbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			else:
				var cv := _UI.vbox(crow, 0, "", true)
				cv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
				var nl := _UI.lbl(cv, str(meta["label"]), 11, MUTED_SEPIA, false, &"", "ChipName")
				nl.clip_text = true
				nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				var pl := _UI.lbl(
					cv,
					"%d%%%s" % [pct_i, match_mark],
					13,
					Illustrated.GILT if is_dom_chip else Illustrated.INK,
					false,
					&"RowLabel",
					"ChipPct"
				)
				pl.clip_text = true
				pl.mouse_filter = Control.MOUSE_FILTER_IGNORE

			var chip_lines: Array = []
			if is_dom_chip:
				chip_lines.append(_tr(loc, "ui.text_panel.dominant_element_note", "Dominant element of this land"))
			if is_match:
				chip_lines.append(_tr(loc, "ui.text_panel.matches_spirit_root", "Matches your Spirit Root"))
			chip.accessibility_name = "%s (%s) %d%%" % [str(meta["label"]), str(meta["glyph"]), pct_i]
			TooltipLayer.set_tip(
				chip,
				{
					"id": "place_elem:%s:%s" % [pid, eid],
					"title": "%s (%s)" % [str(meta["label"]), str(meta["glyph"])],
					"fact": "%.1f%%" % pct_f,
					"summary": _tr(
						loc,
						"ui.text_panel.spectrum_tip_summary",
						"The five base elements sum to 100% of this place's ambient qi."
					),
					"lines": chip_lines,
					"wiki": "linh_can",
				}
			)

	# 2D) Rare Variant Qi Lacquer Jewel Badges (only when variants > 0.05).
	if not active_variants.is_empty():
		var v_sec := _UI.vbox(col, 4 if c else 5, "VariantQiSection", true)
		if has_shares:
			var rule := ColorRect.new()
			rule.color = Color(Illustrated.SEPIA, 0.35)
			rule.custom_minimum_size = Vector2(0, 1)
			v_sec.add_child(rule)
		var v_flow := _UI.hflow(v_sec, 5, 4, "VariantQiFlow")
		var pref := _UI.lbl(
			v_flow,
			_tr(loc, "ui.text_panel.rare_qi", "Rare Qi").to_upper(),
			10 if c else 11,
			Illustrated.GILT,
			false,
			&"RowLabel",
			"VariantPrefixLabel"
		)
		pref.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var pid: String = str(norm.get("place_id", ""))
		for vitem in active_variants:
			var vid: String = str(vitem["id"])
			var vval: float = float(vitem["val"])
			var vmeta: Dictionary = RosewoodTheme.element_meta(vid, cb, loc)
			var vcol: Color = vmeta["color"] as Color
			var vsb := _UI.sb(
				RosewoodTheme.ELEMENT_CHIP_BG,
				vcol,
				2 if vval >= 20.0 else 1,
				4,
				5.0,
				2.0
			)
			var badge := _UI.panel(v_flow, vsb, "VariantBadge_" + vid)
			badge.focus_mode = Control.FOCUS_ALL
			badge.mouse_filter = Control.MOUSE_FILTER_STOP
			badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var brow := _UI.hbox(badge, 4)
			brow.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var ic := _UI.tex_rect(
				brow,
				RosewoodTheme.element_icon_texture(vid, cb),
				Vector2(15, 15) if c else Vector2(16, 16),
				TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
				"VariantIcon"
			)
			ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var vname := _UI.lbl(
				brow,
				str(vmeta["label"]),
				11 if c else 12,
				RosewoodTheme.ELEMENT_CORE_WHITE,
				false,
				&"",
				"VariantName"
			)
			vname.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			vname.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var vnum := _UI.lbl(
				brow,
				"+%.1f" % vval,
				11 if c else 12,
				vcol.lightened(0.25),
				false,
				&"RowLabel",
				"VariantValue"
			)
			vnum.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			vnum.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var v_lines: Array = []
			if player_elems.has(vid):
				v_lines.append(_tr(loc, "ui.text_panel.matches_spirit_root", "Matches your Spirit Root"))
			badge.accessibility_name = "%s (%s) +%.1f" % [str(vmeta["label"]), str(vmeta["glyph"]), vval]
			TooltipLayer.set_tip(
				badge,
				{
					"id": "place_variant:%s:%s" % [pid, vid],
					"title": "%s (%s)" % [str(vmeta["label"]), str(vmeta["glyph"])],
					"fact": "+%.1f" % vval,
					"summary": _tr(
						loc,
						"ui.text_panel.variant_tip_summary",
						"Rare variant qi is additive outside the 100% Five-Element base and empowers matching variant Spirit Roots and arts."
					),
					"lines": v_lines,
					"wiki": "linh_can",
				}
			)


# --- Tier 3: Blessed Lands (Layer 3), Resource Site & Travel / Access Pills -----------------------------------------


static func _build_tier3_features(parent: VBoxContainer, norm: Dictionary, loc: Loc, cb: bool, c: bool) -> void:
	var l3_items: Array = Array(norm.get("layer3_items", []))
	var site_data: Dictionary = Dictionary(norm.get("site_data", {}))
	var gp_data: Dictionary = Dictionary(norm.get("great_project", {}))
	var route_seasons: float = float(norm.get("route_seasons", -1.0))
	var route_hops: int = int(norm.get("route_hops", 0))
	var teleport_fee: int = int(norm.get("teleport_fee", -1))
	var blink_ready: bool = bool(norm.get("blink_ready", false))

	var has_access_pills: bool = route_seasons >= 0.0 or teleport_fee >= 0 or blink_ready or not gp_data.is_empty()
	if l3_items.is_empty() and site_data.is_empty() and not has_access_pills:
		return

	var block := _UI.vbox(parent, 4 if c else 5, "LandFeaturesBlock", true)
	var pid: String = str(norm.get("place_id", ""))
	var jade_ink: Color = RICH_INK_CB if cb else RICH_INK
	var jade_bg: Color = RICH_BG_CB if cb else RICH_BG

	# 3A) Active Layer 3 / Blessed Land cards.
	for i in l3_items.size():
		if not (l3_items[i] is Dictionary):
			continue
		var it: Dictionary = l3_items[i] as Dictionary
		var l3_name: String = str(it.get("name", "")).strip_edges()
		if l3_name == "":
			continue
		var dd: float = float(it.get("dD", 0.0))
		var push_d: Dictionary = Dictionary(it.get("push", {}))
		var sb := Illustrated.recess(FAV_BG_CB if cb else FAV_BG, Color(jade_ink, 0.55), 1, 5.0 if c else 6.0, 3)
		sb.border_width_left = 3
		var card := _UI.panel(block, sb, "Layer3Card_%d" % i, true)
		card.focus_mode = Control.FOCUS_ALL
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		var row := _UI.hflow(card, 5, 3)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var star_tex: Texture2D = Illustrated.tex(ICON_STAR)
		if star_tex != null:
			var ic := _UI.tex_rect(row, star_tex, Vector2(14, 14))
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var nl := _UI.lbl(row, l3_name, 12 if c else 13, Illustrated.INK, false, &"RowLabel", "Layer3Name")
		nl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if dd > 0.0:
			row.add_child(
				_make_micro_pill(
					"Layer3DensityPill",
					_tr(loc, "ui.text_panel.density_bonus_pill", "+{p0} Density", {"p0": "%.2f" % dd}),
					jade_bg,
					Color(jade_ink, 0.45),
					jade_ink,
					c
				)
			)
		var push_lines: Array = []
		for pk in push_d:
			var pv: float = float(push_d[pk])
			if pv <= 0.0:
				continue
			var pm: Dictionary = RosewoodTheme.element_meta(str(pk), cb, loc)
			var pchip := _UI.panel(row, _UI.sb(Color("#EDE2C2"), Illustrated.SEPIA, 1, 3, 4.0, 1.0))
			pchip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var prow := _UI.hbox(pchip, 3)
			prow.mouse_filter = Control.MOUSE_FILTER_IGNORE
			prow.add_child(_make_emblem_mount(str(pk), 11, cb))
			var plbl := _UI.lbl(prow, "%s +%d" % [str(pm["label"]), int(round(pv))], 10, Illustrated.INK)
			plbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			push_lines.append("%s +%d" % [str(pm["label"]), int(round(pv))])
		card.accessibility_name = "%s (+%.2f)" % [l3_name, dd]
		TooltipLayer.set_tip(
			card,
			{
				"id": "place_l3:%s:%d" % [pid, i],
				"title": l3_name,
				"fact": ("+%.2f" % dd) if dd > 0.0 else "",
				"summary": _tr(
					loc,
					"ui.text_panel.layer3_tip_summary",
					"Active Blessed Land or natural spiritual anomaly lifting this place's vein."
				),
				"lines": push_lines,
				"wiki": "linh_khi",
			}
		)

	# 3B) Resource Site Card.
	if not site_data.is_empty():
		var res_raw: String = str(site_data.get("resource", "")).strip_edges()
		if res_raw != "":
			var res_name: String = HudReadouts.t_dyn(_title_case(res_raw.replace("_", " ")), loc)
			var grade_raw: String = str(site_data.get("grade", "")).strip_edges()
			var grade_s: String = HudReadouts.t_dyn(_title_case(grade_raw.replace("_", " ")), loc) if grade_raw != "" else ""
			var res_cur: float = float(site_data.get("reserve", 0.0))
			var res_max: float = maxf(1.0, float(site_data.get("reserve_max", 100.0)))
			var ratio: float = clampf(res_cur / res_max, 0.0, 1.0)
			var pct_i: int = int(round(ratio * 100.0))
			var last_out: int = int(site_data.get("last_output", 0))

			var card := _UI.panel(
				block,
				Illustrated.recess(CARD_BG, Illustrated.BRASS_DIM, 1, 5.0 if c else 6.0, 3),
				"ResourceSiteCard",
				true
			)
			card.focus_mode = Control.FOCUS_ALL
			card.mouse_filter = Control.MOUSE_FILTER_STOP
			var scol := _UI.vbox(card, 3, "", true)
			scol.mouse_filter = Control.MOUSE_FILTER_IGNORE

			var top := _UI.hbox(scol, 5, "SiteHeaderRow", true)
			top.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var stex: Texture2D = Illustrated.tex(ICON_SITE)
			if stex != null:
				var ic := _UI.tex_rect(top, stex, Vector2(15, 15) if c else Vector2(16, 16))
				ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var rl := _UI.lbl(top, res_name, 12 if c else 13, Illustrated.INK, false, &"RowLabel", "SiteResourceName")
			rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rl.clip_text = true
			rl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			rl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if grade_s != "":
				top.add_child(_make_micro_pill("SiteGradePill", grade_s, ORD_BG, Color(ORD_INK, 0.45), ORD_INK, c))
			if site_data.has("last_output"):
				var ol := _UI.lbl(
					top,
					_tr(loc, "ui.text_panel.last_season_output", "Last: {p0}/season", {"p0": last_out}),
					10 if c else 11,
					MUTED_SEPIA,
					false,
					&"",
					"SiteLastOutput"
				)
				ol.size_flags_horizontal = Control.SIZE_SHRINK_END
				ol.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				ol.mouse_filter = Control.MOUSE_FILTER_IGNORE

			var bot := _UI.hbox(scol, 6, "SiteReserveRow", true)
			bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var r_lbl := _UI.lbl(bot, _tr(loc, "ui.text_panel.reserve", "Reserve"), 10, Illustrated.GILT, false, &"RowLabel")
			r_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			r_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var bar := Illustrated.gauge(ratio, ORD_FILL, 6.0)
			bar.name = "SiteReserveGauge"
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bot.add_child(bar)
			var p_lbl := _UI.lbl(bot, "%d%%" % pct_i, 11, Illustrated.INK, false, &"", "SiteReservePct")
			p_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			p_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

			card.accessibility_name = "%s (%s), %s %d%%" % [res_name, grade_s, _tr(loc, "ui.text_panel.reserve", "Reserve"), pct_i]
			TooltipLayer.set_tip(
				card,
				{
					"id": "place_site:" + pid,
					"title": res_name + ((" · " + grade_s) if grade_s != "" else ""),
					"fact": "%s %d%%" % [_tr(loc, "ui.text_panel.reserve", "Reserve"), pct_i],
					"summary": _tr(
						loc,
						"ui.text_panel.site_tip_summary",
						"Active resource extraction site supplying regional production."
					),
					"lines": (
						[_tr(loc, "ui.text_panel.last_season_output", "Last: {p0}/season", {"p0": last_out})]
						if site_data.has("last_output")
						else []
					),
				}
			)

	# 3C) Travel, Teleport Fee & Great Project Pill Strip.
	if has_access_pills:
		var flow := _UI.hflow(block, 5 if c else 6, 4, "AccessPillsFlow")
		if route_seasons >= 0.0:
			var r_txt: String = _tr(loc, "ui.outliner.seasons", "{p0} seasons", {"p0": "%.1f" % route_seasons})
			if route_hops > 0:
				r_txt += " (%d %s)" % [route_hops, _tr(loc, "ui.places.hops", "hops")]
			var rpill := _make_icon_pill("RoutePill", ICON_ROUTE, r_txt, Illustrated.PAPER_TILE, Illustrated.SEPIA, Illustrated.INK, c)
			TooltipLayer.set_tip(
				rpill,
				{
					"id": "place_route:" + pid,
					"title": r_txt,
					"summary": _tr(
						loc,
						"ui.text_panel.route_tip_summary",
						"Estimated overland travel time from your current location."
					),
				}
			)
			flow.add_child(rpill)

		if teleport_fee >= 0:
			var f_txt: String = _tr(
				loc,
				"ui.text_panel.teleport_fee_pill",
				"Teleport {p0}",
				{"p0": HudReadouts.stones_text(float(teleport_fee))}
			)
			var fpill := _make_icon_pill("TeleportFeePill", ICON_FEE, f_txt, ORD_BG, Color(ORD_INK, 0.50), ORD_INK, c)
			TooltipLayer.set_tip(
				fpill,
				{
					"id": "place_fee:" + pid,
					"title": f_txt,
					"summary": _tr(
						loc,
						"ui.text_panel.teleport_tip_summary",
						"Spirit stone fee to use a teleport array to reach this place."
					),
					"wiki": "linh_thach",
				}
			)
			flow.add_child(fpill)

		if blink_ready:
			var b_txt: String = _tr(loc, "ui.text_panel.blink_ready_pill", "Blink (1/yr)")
			var bpill := _make_icon_pill("BlinkReadyPill", ICON_ROUTE, b_txt, APEX_BG, Illustrated.BRASS, Illustrated.GILT, c)
			TooltipLayer.set_tip(
				bpill,
				{
					"id": "place_blink:" + pid,
					"title": b_txt,
					"summary": _tr(
						loc,
						"ui.text_panel.blink_tip_summary",
						"Instant yearly teleport to any visited place via Blink Mark (Capability #21)."
					),
				}
			)
			flow.add_child(bpill)

		if not gp_data.is_empty():
			var gp_key: String = str(gp_data.get("name_key", ""))
			var gp_name: String = _tr(loc, gp_key, str(gp_data.get("name", ""))) if gp_key != "" else str(gp_data.get("name", ""))
			if gp_name != "":
				var stg: int = int(gp_data.get("stage", 0))
				var max_stg: int = int(gp_data.get("max_stage", gp_data.get("max_stages", 0)))
				var gp_txt: String = gp_name
				if max_stg > 0:
					gp_txt += " · " + _tr(loc, "ui.text_panel.stage_of", "Stage {p0}/{p1}", {"p0": stg, "p1": max_stg})
				var gpill := _make_icon_pill("GreatProjectPill", ICON_STAR, gp_txt, APEX_BG, Illustrated.BRASS, Illustrated.GILT, c)
				TooltipLayer.set_tip(
					gpill,
					{
						"id": "place_gp:" + pid,
						"title": gp_name,
						"fact": _tr(loc, "ui.text_panel.stage_of", "Stage {p0}/{p1}", {"p0": stg, "p1": max_stg}) if max_stg > 0 else "",
						"summary": _tr(
							loc,
							"ui.text_panel.gp_tip_summary",
							"Active Great Project monument standing at this place."
						),
					}
				)
				flow.add_child(gpill)


static func _make_icon_pill(
	node_name: String, icon_path: String, text: String, bg: Color, edge: Color, fg: Color, c: bool
) -> PanelContainer:
	var pill := _UI.panel(null, _UI.sb(bg, edge, 1, 3, 5.0 if c else 7.0, 2.0), node_name)
	pill.focus_mode = Control.FOCUS_ALL
	pill.mouse_filter = Control.MOUSE_FILTER_STOP
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var row := _UI.hbox(pill, 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex: Texture2D = Illustrated.tex(icon_path)
	if tex != null:
		var ic := _UI.tex_rect(row, tex, Vector2(13, 13) if c else Vector2(14, 14))
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lbl := _UI.lbl(row, text, 11 if c else 12, fg)
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.accessibility_name = text
	return pill
