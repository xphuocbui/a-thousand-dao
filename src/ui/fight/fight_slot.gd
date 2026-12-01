class_name FightSlot
extends Control
## A loadout icon on the fight screen (design/ux/interaction-patterns.md, Loadout icon): an art or ward slot with its
## painted icon, a cooldown fill that sweeps up as it charges, a flash when it fires, and badges (step number,
## gold empowered diamond, a dim veil when it cannot be paid). An empty slot draws a dashed frame. Display only.

## The icon, or null for an empty slot.
var icon: Texture2D = null
## 0 = just fired (dark), 1 = ready (clear); below 1 a dark veil covers the uncharged share from the top.
var charge: float = 1.0
## 0..1 strength of the fire flash (1 the instant it fires).
var flash: float = 0.0
## Badges: a step number (0 none), empowered, and whether it can be paid now.
var step: int = 0
var empowered: bool = false
var affordable: bool = true
## The frame style: "art" round-cornered, "ward" chamfered double frame (art bible 7.3), "empty" dashed.
var frame: String = "art"
## A small text badge at the bottom (uses left, or a count).
var badge: String = ""
## Talisman visual grammar: "", "talisman", "kim_cuong", "than_hanh", "phu_bao" (talisman-screen.md §8 / fight-screen.md).
var talisman_kind: String = ""
## Optional elemental rim tint for combat talismans.
var element_hue: Color = Color.TRANSPARENT
## True when a Phù Bảo is SAFE/unarmed or has 0 charges left; dims slot to dashed "empty".
var unarmed: bool = false
var exhausted: bool = false
## Explicit 11 px tabular numeral badge (`×3` or `2/3`) on #0B0D10 plate (NO `● ● ○` pips on 32–50 px tiles).
var corner_numeral: String = ""

const KIM_CUONG_COLOR := Color("#BFB39A")
const THAN_HANH_COLOR := Color("#B08D57")
const PB_BANNER_COLOR := Color("#D8CFC0")
const PB_CREST_COLOR := Color("#9E9689")
const PLATE_BG := Color(0.043, 0.051, 0.063, 0.90)
const PLATE_EDGE := Color("#1E2227")
const PLATE_TEXT := Color("#F4F1E8")


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	focus_mode = Control.FOCUS_ALL
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


## Sets the slot size in pixels (square).
func set_px(px: int) -> void:
	custom_minimum_size = Vector2(px, px)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	if frame == "node":   # on a formation node (the fight screen's B2 board): round, the cooldown as a ring sweeping round
		_draw_node()
		return
	if frame == "empty" or unarmed or exhausted or (icon == null and talisman_kind == ""):   # an empty / unarmed / exhausted slot: dark recess with dashed line (art bible 7.12)
		draw_rect(r, _col(&"recess", Color(0.1, 0.11, 0.13)))
		# pressed in: a shadow along the top and left inner edges, a light along the bottom and right
		draw_line(r.position + Vector2(0, 1), Vector2(r.end.x, r.position.y + 1), Color(0, 0, 0, 0.28), 2.0)
		draw_line(r.position + Vector2(1, 0), Vector2(r.position.x + 1, r.end.y), Color(0, 0, 0, 0.28), 2.0)
		draw_line(Vector2(r.position.x, r.end.y - 0.5), r.end - Vector2(0, 0.5), Color(1, 1, 1, 0.22), 1.5)
		draw_line(Vector2(r.end.x - 0.5, r.position.y), r.end - Vector2(0.5, 0), Color(1, 1, 1, 0.22), 1.5)
		var dash_c: Color = PB_CREST_COLOR.darkened(0.25) if talisman_kind == "phu_bao" else _col(&"dash", Color(0.4, 0.4, 0.46))
		_dashed(r.grow(-3), dash_c)
		if (unarmed or exhausted) and talisman_kind == "phu_bao":
			_draw_phu_bao_interior(r.grow(-3), 0.32)
		var dim_num: String = corner_numeral if corner_numeral != "" else badge
		if (unarmed or exhausted) and dim_num != "":
			_draw_corner_numeral(get_theme_default_font(), dim_num, 0.65)
		if has_focus():
			_ring(r)
		return
	draw_rect(Rect2(r.position + Vector2(1, 1), r.size), Color(0, 0, 0, 0.45))   # the 1 px warm-ink contact shadow (7.1)
	if icon != null:
		draw_texture_rect(icon, r.grow(-2), false)
	else:
		draw_rect(r.grow(-2), Color("#171310"))
	if talisman_kind == "phu_bao":
		# Strictly interior-only monochrome hanging imperial-seal banner + embossed crest (0-alpha outside inner rect; ZERO cinnabar).
		_draw_phu_bao_interior(r.grow(-2), 1.0)
	if charge < 1.0:
		var h: float = (size.y - 4.0) * (1.0 - clampf(charge, 0.0, 1.0))
		draw_rect(Rect2(Vector2(2, 2), Vector2(size.x - 4, h)), Color(0, 0, 0, 0.62))
		draw_line(Vector2(2, 2 + h), Vector2(size.x - 2, 2 + h), Color(1, 1, 1, 0.55), 1.5)
	if not affordable:
		draw_rect(r.grow(-2), Color(0.05, 0.05, 0.1, 0.55))
	var edge: Color = _col(&"edge", Color(0.55, 0.56, 0.62))
	if talisman_kind == "kim_cuong":
		_chamfer(r, KIM_CUONG_COLOR)
		_chamfer(r.grow(-3), KIM_CUONG_COLOR.darkened(0.28))
		_stacked_bar_badge(Vector2(3.0, 3.0))
	elif talisman_kind == "than_hanh":
		draw_rect(r, THAN_HANH_COLOR, false, 2.0)
		_utility_diamond_mark(Vector2(3.0, 3.0))
	elif talisman_kind == "phu_bao":
		# Interior-only monochrome rim; zero protrusion outside tile bounds.
		draw_rect(r.grow(-1), PB_CREST_COLOR, false, 1.5)
	elif talisman_kind == "talisman":
		draw_rect(r, THAN_HANH_COLOR, false, 2.0)
		if element_hue.a > 0.05:
			draw_rect(r.grow(-2.5), Color(element_hue, 0.85), false, 1.5)
	elif frame == "ward":
		_chamfer(r, edge)
		_chamfer(r.grow(-3), edge.darkened(0.3))
	else:
		draw_rect(r, edge, false, 1.5)
	if flash > 0.0:
		draw_rect(r.grow(1), Color(1.0, 0.95, 0.7, flash), false, 3.0)
		draw_rect(r.grow(-2), Color(1.0, 0.95, 0.7, flash * 0.35))
	if has_focus():
		_ring(r)
	var font: Font = get_theme_default_font()
	if step > 0:
		_badge(font, Vector2(3, 3), str(step), Color(0.2, 0.45, 0.9))
	if empowered:
		_empowered_badge(Vector2(size.x - 17, 3))
	if corner_numeral != "":
		_draw_corner_numeral(font, corner_numeral, 1.0)
	elif badge != "":
		if talisman_kind != "":
			_draw_corner_numeral(font, badge, 1.0)
		else:
			_badge(font, Vector2(size.x - 6 - font.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x, size.y - 18), badge, Color(0.15, 0.15, 0.18))


# A slot on a formation node: the icon clipped inside the ring, a dim veil while it charges, the charge as a gold arc
# sweeping clockwise from the top, a bright ring when it fires.
func _draw_node() -> void:
	var c: Vector2 = size * 0.5
	var rad: float = minf(size.x, size.y) * 0.5
	var art_r: float = maxf(1.0, rad - 1.5)
	if icon != null:
		FormationBoard.draw_circle_icon(self, icon, c, art_r)
	if charge < 1.0:
		draw_circle(c, art_r, Color(0, 0, 0, 0.5 * (1.0 - clampf(charge, 0.0, 1.0)) + 0.1))
		draw_arc(c, rad - 1.0, -PI / 2, -PI / 2 + TAU * clampf(charge, 0.0, 1.0), 40, Color(0.95, 0.8, 0.45, 0.95), 2.5, true)
	if not affordable:
		draw_circle(c, art_r, Color(0.05, 0.05, 0.1, 0.5))
	if flash > 0.0:
		draw_arc(c, rad + 1.5, 0.0, TAU, 40, Color(1.0, 0.95, 0.7, flash), 3.0, true)
		draw_circle(c, art_r, Color(1.0, 0.95, 0.7, flash * 0.3))
	if has_focus():
		draw_arc(c, rad + 3.0, 0.0, TAU, 40, Color(0.95, 0.9, 0.75), 2.0, true)
	var font: Font = get_theme_default_font()
	if step > 0:
		_badge(font, Vector2(0, 0), str(step), Color(0.2, 0.45, 0.9))
	if empowered:
		_empowered_badge(Vector2(size.x - 15.0, size.y - 15.0))


## A theme colour of FightSlot (the Rosewood theme sets them), else [param fallback].
func _col(name: StringName, fallback: Color) -> Color:
	return get_theme_color(name, &"FightSlot") if has_theme_color(name, &"FightSlot") else fallback


## The double focus ring (art bible 7.12): bone outside, ink inside.
func _ring(r: Rect2) -> void:
	draw_rect(r.grow(3), _col(&"ring_outer", Color(1, 1, 1)), false, 2.0)
	draw_rect(r.grow(1), _col(&"ring_inner", Color(0, 0, 0)), false, 1.0)


func _badge(font: Font, at: Vector2, text: String, bg: Color) -> void:
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 6.0
	draw_rect(Rect2(at, Vector2(w, 15)), bg)
	draw_string(font, at + Vector2(3, 12), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1))


## Compact geometric gold diamond pip for empowered slots (avoids OS color emoji).
func _empowered_badge(at: Vector2) -> void:
	var box := Rect2(at, Vector2(15.0, 15.0))
	draw_rect(box, Color("#B87D18"))
	draw_rect(box, Color("#1A100B"), false, 1.0)
	var c: Vector2 = box.get_center()
	var r: float = 4.5
	var diamond := PackedVector2Array([
		c + Vector2(0.0, -r),
		c + Vector2(r, 0.0),
		c + Vector2(0.0, r),
		c + Vector2(-r, 0.0),
	])
	draw_colored_polygon(diamond, Color("#FFF6D6"))


func _chamfer(r: Rect2, c: Color) -> void:
	var k: float = 6.0
	var p := PackedVector2Array([r.position + Vector2(k, 0), Vector2(r.end.x - k, r.position.y), Vector2(r.end.x, r.position.y + k),
		Vector2(r.end.x, r.end.y - k), Vector2(r.end.x - k, r.end.y), Vector2(r.position.x + k, r.end.y),
		Vector2(r.position.x, r.end.y - k), Vector2(r.position.x, r.position.y + k), r.position + Vector2(k, 0)])
	draw_polyline(p, c, 1.5)


func _dashed(r: Rect2, c: Color) -> void:
	var pts := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position]
	for i in 4:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var n: int = maxi(2, int(a.distance_to(b) / 6.0))
		for j in range(0, n, 2):
			draw_line(a.lerp(b, float(j) / n), a.lerp(b, float(j + 1) / n), c, 1.5)


## 11 px Literata tabular corner numeral on #0B0D10 plate (strictly <= 30% tile area; zero pips).
func _draw_corner_numeral(font: Font, text: String, alpha: float = 1.0) -> void:
	if font == null or text == "":
		return
	var fs: int = 11
	var ts: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var max_w: float = maxf(16.0, size.x * 0.62)
	var pw: float = minf(max_w, ts.x + 6.0)
	var ph: float = 14.0
	var pr := Rect2(Vector2(maxf(1.0, size.x - pw - 1.0), maxf(1.0, size.y - ph - 1.0)), Vector2(pw, ph))
	draw_rect(pr, Color(PLATE_BG.r, PLATE_BG.g, PLATE_BG.b, PLATE_BG.a * alpha))
	draw_rect(pr, Color(PLATE_EDGE.r, PLATE_EDGE.g, PLATE_EDGE.b, alpha), false, 1.0)
	var ty: float = pr.position.y + (ph + font.get_ascent(fs) - font.get_descent(fs)) * 0.5
	draw_string(font, Vector2(pr.position.x + 3.0, ty), text, HORIZONTAL_ALIGNMENT_LEFT, pw - 4.0, fs, Color(PLATE_TEXT, alpha))


## Stacked-bar shield badge for `kim_cuong` (`#BFB39A` Ward grammar).
func _stacked_bar_badge(at: Vector2) -> void:
	var box := Rect2(at, Vector2(13.0, 12.0))
	draw_rect(box, PLATE_BG)
	draw_rect(box, KIM_CUONG_COLOR, false, 1.0)
	for row_i in 3:
		var y: float = at.y + 3.0 + float(row_i) * 3.0
		draw_line(Vector2(at.x + 2.5, y), Vector2(at.x + 10.5, y), KIM_CUONG_COLOR, 1.5)


## Diamond utility mark for `than_hanh` (`#B08D57` bronze utility grammar).
func _utility_diamond_mark(at: Vector2) -> void:
	var box := Rect2(at, Vector2(13.0, 13.0))
	draw_rect(box, PLATE_BG)
	draw_rect(box, THAN_HANH_COLOR, false, 1.0)
	var c: Vector2 = box.get_center()
	var r: float = 3.8
	var pts := PackedVector2Array([
		c + Vector2(0.0, -r),
		c + Vector2(r, 0.0),
		c + Vector2(0.0, r),
		c + Vector2(-r, 0.0),
	])
	draw_colored_polygon(pts, THAN_HANH_COLOR)


## Strictly interior-only monochrome hanging imperial-seal banner + embossed crest for Phù Bảo (ZERO cinnabar).
func _draw_phu_bao_interior(inner: Rect2, alpha: float) -> void:
	var banner_col := Color(PB_BANNER_COLOR, 0.92 * alpha)
	var crest_col := Color(PB_CREST_COLOR, 0.90 * alpha)
	var cx: float = inner.get_center().x
	var bw: float = minf(inner.size.x * 0.42, 18.0)
	var bh: float = minf(inner.size.y * 0.74, 30.0)
	var top_y: float = inner.position.y + 2.0
	# Monochrome hanging imperial-seal banner strictly inside inner rect.
	var banner := PackedVector2Array([
		Vector2(cx - bw * 0.5, top_y),
		Vector2(cx + bw * 0.5, top_y),
		Vector2(cx + bw * 0.5, top_y + bh * 0.78),
		Vector2(cx, top_y + bh),
		Vector2(cx - bw * 0.5, top_y + bh * 0.78),
	])
	draw_colored_polygon(banner, Color(0.09, 0.08, 0.07, 0.55 * alpha))
	var outline := PackedVector2Array([banner[0], banner[1], banner[2], banner[3], banner[4], banner[0]])
	draw_polyline(outline, banner_col, 1.5)
	# Embossed seal crest in the upper banner interior.
	var crest_c := Vector2(cx, top_y + bh * 0.38)
	var cr: float = minf(bw * 0.30, 5.0)
	draw_arc(crest_c, cr, 0.0, TAU, 16, crest_col, 1.5, true)
	draw_line(crest_c + Vector2(-cr * 0.6, 0.0), crest_c + Vector2(cr * 0.6, 0.0), banner_col, 1.5)
	draw_line(crest_c + Vector2(0.0, -cr * 0.6), crest_c + Vector2(0.0, cr * 0.6), banner_col, 1.5)
