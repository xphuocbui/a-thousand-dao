class_name FightChip
extends Control
## A status chip on the fight screen (design/ux/interaction-patterns.md, Status chip; art bible 7.4, 7.6):
## - When [member icon] is set: unobstructed icon tile (no circular border ring, no ↑/↓ arrow pip) at the top
##   (`base_px x base_px`), with the count/stack numeral seated directly below the icon on a compact near-black
##   backing plate (#0B0D10 at 90 %, 1 px #1E2227 border, #F4F1E8 12 px tabular numerals; zero overlap with icon).
## - When [member icon] is null: a compact horizontal pill badge with subtle elemental/semantic tint, readable label,
##   and a separate recessed count badge on the right (never cramming raw text into a 32x32 square). Display only.

const COUNT_BAND_H := 16
const PLATE_BG := Color(0.043, 0.051, 0.063, 0.90)   # #0B0D10 at 90% (art bible 7.6)
const PLATE_EDGE := Color("#6E5432")
const PLATE_TEXT := Color("#F4F1E8")
const BUFF_COL := Color("#5BD66B")
const DEBUFF_COL := Color("#E5384F")
const CB_BUFF_COL := Color("#2B7BBA")
const CB_DEBUFF_COL := Color("#D55E00")
const FOCUS_RING_OUTER := Color("#E8D9B5")
const FOCUS_RING_INNER := Color("#1C120C")
const ICON_SHADOW_COL := Color(0.06, 0.04, 0.02, 0.42)
const FALLBACK_ICON_PX := 14.0
const ICON_SHADOW_OFFSETS: Array[Vector2] = [
	Vector2(-1.0, 0.0),
	Vector2(1.0, 0.0),
	Vector2(0.0, -1.0),
	Vector2(0.0, 1.0),
]

## The painted icon, or null.
var icon: Texture2D = null
## Optional [UiSymbols] ID rendered inside the fallback pill when [member icon] is null (e.g. `"status_shield"`, `"status_warn"`, `"badge_combat_jian"`, `"ward:default"`).
var fallback_icon_id: String = ""
## The number shown (stacks, pulses left, firings).
var count: String = ""
## "buff", "debuff" or "neutral".
var polarity: String = "neutral"
## Shown when there is no icon.
var short: String = ""
## Subtle border/background tint for fallback pills when there is no icon.
var tint: Color = Color("#C9A25A")
## True uses Okabe-Ito sky-blue / vermilion accents instead of green / red.
var colourblind: bool = false
## Optional 0..1 progress fill (used for STATUS-row Phù Bảo `pb_windup` channel bar; < 0 disables).
var progress: float = -1.0
var progress_color: Color = Color("#C9A25A")

var _base_px: int = 32


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	focus_mode = Control.FOCUS_ALL
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	custom_minimum_size = Vector2(32, 32)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


## Sizes the chip: `(max(base_px, ts_x + 10), base_px + 16)` when an icon and count are present,
## `(base_px, base_px)` for a count-less icon, or a compact horizontal pill when un-iconed.
func fit_size(base_px: int = 32) -> void:
	_base_px = base_px
	var font: Font = get_theme_default_font()
	if icon != null:
		if count != "":
			var txt: String = _display_count()
			var ts_x: float = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x if font != null else float(txt.length() * 7)
			custom_minimum_size = Vector2(maxf(float(base_px), ts_x + 10.0), float(base_px + COUNT_BAND_H))
		else:
			custom_minimum_size = Vector2(float(base_px), float(base_px))
		return
	var label_txt: String = _pill_label()
	var label_w: float = font.get_string_size(label_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x if font != null else float(label_txt.length() * 7)
	var icon_lead: float = (FALLBACK_ICON_PX + 5.0) if _fallback_badge_tex() != null else 0.0
	var count_w: float = 0.0
	if count != "":
		var ctxt: String = _display_count()
		count_w = (font.get_string_size(ctxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x if font != null else float(ctxt.length() * 7)) + 14.0
	var total_w: float = clampf(14.0 + icon_lead + label_w + count_w, float(base_px) * 2.0, 152.0)
	custom_minimum_size = Vector2(total_w, maxf(32.0, float(base_px)))


func _fallback_badge_tex() -> Texture2D:
	if fallback_icon_id != "":
		var explicit_tex: Texture2D = UiSymbols.tex(fallback_icon_id, colourblind)
		if explicit_tex != null:
			return explicit_tex
	var low: String = short.strip_edges().to_lower()
	if (
		low.contains("ward")
		or low.contains("shield")
		or low.contains("guard")
		or low.contains("barrier")
		or low.contains("shell")
		or low.contains("veil")
		or low.contains("wall")
	):
		var sh_tex: Texture2D = UiSymbols.tex("status_shield", colourblind)
		return sh_tex if sh_tex != null else UiSymbols.tex("ward:default", colourblind)
	if (
		low.contains("windup")
		or low.contains("sword")
		or low.contains("blade")
		or low.contains("strike")
		or low.contains("cut")
		or low.contains("empower")
	):
		return UiSymbols.tex("badge_combat_jian", colourblind)
	if polarity == "debuff":
		return UiSymbols.tex("status_warn", colourblind)
	if polarity == "buff":
		return UiSymbols.tex("status_shield", colourblind)
	return UiSymbols.tex("badge_star_dao", colourblind)


func _display_count() -> String:
	if count == "":
		return ""
	if colourblind:
		if polarity == "buff":
			return "↑" + count
		if polarity == "debuff":
			return "↓" + count
	return count


func _polarity_accent_color() -> Color:
	if polarity == "buff":
		return CB_BUFF_COL if colourblind else BUFF_COL
	if polarity == "debuff":
		return CB_DEBUFF_COL if colourblind else DEBUFF_COL
	return Color(0.0, 0.0, 0.0, 0.0)


func _pill_label() -> String:
	var s: String = short.strip_edges()
	if s.length() > 16:
		return s.left(15).strip_edges() + "…"
	return s


## Returns the unobstructed top destination rect for [member icon] (`_base_px x _base_px`, centered horizontally).
func _icon_rect(r: Rect2) -> Rect2:
	var side: float = minf(float(_base_px), minf(r.size.x, r.size.y))
	return Rect2(Vector2((r.size.x - side) * 0.5, 0.0), Vector2(side, side))


## Returns the destination rect for the below-icon count backing plate (y = `_base_px + 1`, height 15, centered).
func _count_plate_rect(font: Font) -> Rect2:
	var fs: int = 12
	var txt: String = _display_count()
	var ts_x: float = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x if font != null else float(txt.length() * 7)
	var chip_w: float = size.x if size.x > 0.0 else (custom_minimum_size.x if custom_minimum_size.x > 0.0 else float(_base_px))
	var pw: float = clampf(ts_x + 8.0, 18.0, chip_w)
	var ph: float = 15.0
	var px: float = (chip_w - pw) * 0.5
	var py: float = float(_base_px) + 1.0
	return Rect2(Vector2(px, py), Vector2(pw, ph))


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var font: Font = get_theme_default_font()
	if icon != null:
		# Soft 1 px 4-way dark silhouette shadow for pale-icon contrast on light parchment (no box, no ring, no arrows).
		var ir: Rect2 = _icon_rect(r)
		for off in ICON_SHADOW_OFFSETS:
			draw_texture_rect(icon, Rect2(ir.position + off, ir.size), false, ICON_SHADOW_COL)
		draw_texture_rect(icon, ir, false)
		if count != "":
			_draw_count_plate_below(font)
	else:
		_draw_fallback_pill(font, r)
	if has_focus():
		_draw_focus_ring(r)


## Draws a crisp inset double focus ring (Art Bible §7.12: bone #E8D9B5 2 px outer + ink #1C120C 1 px inner).
func _draw_focus_ring(r: Rect2) -> void:
	draw_rect(r, FOCUS_RING_OUTER, false, 2.0)
	draw_rect(r.grow(-1.5), FOCUS_RING_INNER, false, 1.0)


func _draw_fallback_pill(font: Font, r: Rect2) -> void:
	var buff_c: Color = CB_BUFF_COL if colourblind else BUFF_COL
	var debuff_c: Color = CB_DEBUFF_COL if colourblind else DEBUFF_COL
	var edge: Color = buff_c if polarity == "buff" else (debuff_c if polarity == "debuff" else tint)
	var bg: Color = Color("#1B120C").lerp(edge, 0.14)
	bg.a = 0.96
	var pill := StyleBoxFlat.new()
	pill.bg_color = bg
	pill.border_color = Color(edge, 0.92 if colourblind else 0.85)
	pill.set_border_width_all(2 if colourblind and polarity in ["buff", "debuff"] else 1)
	pill.set_corner_radius_all(4)
	draw_style_box(pill, r)
	if r.size.x > 6.0 and r.size.y > 4.0:
		draw_line(Vector2(r.position.x + 2.0, r.position.y + 1.5), Vector2(r.end.x - 2.0, r.position.y + 1.5), Color(1.0, 0.94, 0.80, 0.14), 1.0)
	var x: float = 6.0
	var badge_tex: Texture2D = _fallback_badge_tex()
	if badge_tex != null and size.x >= FALLBACK_ICON_PX + 12.0:
		var by: float = (size.y - FALLBACK_ICON_PX) * 0.5
		var br := Rect2(Vector2(5.0, by), Vector2(FALLBACK_ICON_PX, FALLBACK_ICON_PX))
		draw_texture_rect(badge_tex, br, false)
		x = br.end.x + 4.0
	if font == null:
		return
	var cy: float = (size.y + font.get_ascent(12) - font.get_descent(12)) * 0.5
	var right_reserve: float = 6.0
	if count != "":
		var ctxt: String = _display_count()
		var cw: float = font.get_string_size(ctxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var pw: float = cw + 8.0
		var ph: float = minf(size.y - 4.0, 17.0)
		var pr := Rect2(Vector2(size.x - pw - 3.0, (size.y - ph) * 0.5), Vector2(pw, ph))
		draw_rect(pr, PLATE_BG)
		draw_rect(pr, PLATE_EDGE, false, 1.0)
		var ty: float = pr.position.y + (ph + font.get_ascent(12) - font.get_descent(12)) * 0.5
		draw_string(font, Vector2(pr.position.x + 4.0, ty), ctxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, PLATE_TEXT)
		right_reserve = pw + 8.0
	var avail_w: float = maxf(10.0, size.x - x - right_reserve)
	draw_string(font, Vector2(x, cy), _pill_label(), HORIZONTAL_ALIGNMENT_LEFT, avail_w, 12, PLATE_TEXT)
	if progress >= 0.0:
		var track := Rect2(Vector2(3.0, size.y - 4.0), Vector2(maxf(4.0, size.x - 6.0), 3.0))
		draw_rect(track, Color(0.04, 0.05, 0.06, 0.85))
		var fill_w: float = track.size.x * clampf(progress, 0.0, 1.0)
		if fill_w > 0.5:
			draw_rect(Rect2(track.position, Vector2(fill_w, track.size.y)), progress_color)


func _draw_count_plate_below(font: Font) -> void:
	var fs: int = 12
	var pr: Rect2 = _count_plate_rect(font)
	draw_rect(pr, PLATE_BG)
	draw_rect(pr, PLATE_EDGE, false, 1.0)
	if polarity == "buff" or polarity == "debuff":
		draw_rect(Rect2(pr.position, Vector2(pr.size.x, 2.0)), _polarity_accent_color())
	if font == null:
		return
	var txt: String = _display_count()
	var ts: Vector2 = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var tx: float = pr.position.x + (pr.size.x - ts.x) * 0.5
	var ty: float = pr.position.y + 1.0 + (pr.size.y - 1.0 + font.get_ascent(fs) - font.get_descent(fs)) * 0.5
	draw_string(font, Vector2(tx, ty), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, PLATE_TEXT)
