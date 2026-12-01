class_name FightChip
extends Control
## A status chip on the fight screen (design/ux/interaction-patterns.md, Status chip; art bible 7.4, 7.6):
## - When [member icon] is set: icon tile with polarity halo (round green buff / dashed red debuff), ↑/↓ pip, and a
##   crisp near-black count backing plate (#0B0D10 at 90 %, 1 px #1E2227 border, #F4F1E8 tabular numerals, >= 11 px).
## - When [member icon] is null: a compact horizontal pill badge with subtle elemental/semantic tint, readable label,
##   and a separate recessed count badge on the right (never cramming raw text into a 32x32 square). Display only.

const PLATE_BG := Color(0.043, 0.051, 0.063, 0.90)   # #0B0D10 at 90% (art bible 7.6)
const PLATE_EDGE := Color("#1E2227")
const PLATE_TEXT := Color("#F4F1E8")
const BUFF_COL := Color("#5BD66B")
const DEBUFF_COL := Color("#E5384F")

## The painted icon, or null.
var icon: Texture2D = null
## The number shown (stacks, pulses left, firings).
var count: String = ""
## "buff", "debuff" or "neutral".
var polarity: String = "neutral"
## Shown when there is no icon.
var short: String = ""
## Subtle border/background tint for fallback pills when there is no icon.
var tint: Color = Color("#C9A25A")
## Optional 0..1 progress fill (used for STATUS-row Phù Bảo `pb_windup` channel bar; < 0 disables).
var progress: float = -1.0
var progress_color: Color = Color("#C9A25A")

var _base_px: int = 32


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	custom_minimum_size = Vector2(32, 32)


## Sizes the chip: square [param base_px] when an icon is present, or a compact horizontal pill when un-iconed.
func fit_size(base_px: int = 32) -> void:
	_base_px = base_px
	if icon != null:
		custom_minimum_size = Vector2(base_px, base_px)
		return
	var font: Font = get_theme_default_font()
	var label_txt: String = _pill_label()
	var label_w: float = font.get_string_size(label_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x if font != null else float(label_txt.length() * 7)
	var count_w: float = 0.0
	if count != "":
		count_w = (font.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x if font != null else float(count.length() * 7)) + 14.0
	var pip_w: float = 12.0 if polarity in ["buff", "debuff"] else 0.0
	var total_w: float = clampf(14.0 + pip_w + label_w + count_w, float(base_px) * 2.0, 152.0)
	custom_minimum_size = Vector2(total_w, maxf(26.0, float(base_px) - 4.0))


func _pill_label() -> String:
	var s: String = short.strip_edges()
	if s.length() > 16:
		return s.left(15).strip_edges() + "…"
	return s


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var font: Font = get_theme_default_font()
	if icon != null:
		draw_texture_rect(icon, r, false)
		match polarity:
			"buff":
				draw_arc(size * 0.5, size.x * 0.5 - 1.0, 0.0, TAU, 32, Color(BUFF_COL, 0.92), 1.5, true)
				_pip(font, "↑", BUFF_COL)
			"debuff":
				for i in 12:   # dashed: the debuff halo's shape differs from the buff's (accessibility: never colour alone)
					var a0: float = TAU * i / 12.0
					draw_arc(size * 0.5, size.x * 0.5 - 1.0, a0, a0 + TAU / 24.0, 4, Color(DEBUFF_COL, 0.95), 2.0, true)
				_pip(font, "↓", DEBUFF_COL)
		if count != "":
			_draw_count_plate(font, Vector2(size.x - 1.0, size.y - 1.0))
	else:
		_draw_fallback_pill(font, r)


func _draw_fallback_pill(font: Font, r: Rect2) -> void:
	var edge: Color = BUFF_COL if polarity == "buff" else (DEBUFF_COL if polarity == "debuff" else tint)
	var bg: Color = Color("#1B130E").lerp(edge, 0.16)
	bg.a = 0.96
	var pill := StyleBoxFlat.new()
	pill.bg_color = bg
	pill.border_color = Color(edge, 0.85)
	pill.set_border_width_all(1)
	pill.set_corner_radius_all(4)
	draw_style_box(pill, r)
	var x: float = 6.0
	var cy: float = (size.y + font.get_ascent(12) - font.get_descent(12)) * 0.5
	if polarity == "buff":
		draw_string(font, Vector2(x, cy), "↑", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, BUFF_COL)
		x += 11.0
	elif polarity == "debuff":
		draw_string(font, Vector2(x, cy), "↓", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, DEBUFF_COL)
		x += 11.0
	var right_reserve: float = 6.0
	if count != "":
		var cw: float = font.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var pw: float = cw + 8.0
		var ph: float = minf(size.y - 4.0, 17.0)
		var pr := Rect2(Vector2(size.x - pw - 3.0, (size.y - ph) * 0.5), Vector2(pw, ph))
		draw_rect(pr, PLATE_BG)
		draw_rect(pr, PLATE_EDGE, false, 1.0)
		var ty: float = pr.position.y + (ph + font.get_ascent(12) - font.get_descent(12)) * 0.5
		draw_string(font, Vector2(pr.position.x + 4.0, ty), count, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, PLATE_TEXT)
		right_reserve = pw + 8.0
	var avail_w: float = maxf(10.0, size.x - x - right_reserve)
	draw_string(font, Vector2(x, cy), _pill_label(), HORIZONTAL_ALIGNMENT_LEFT, avail_w, 12, PLATE_TEXT)
	if progress >= 0.0:
		var track := Rect2(Vector2(3.0, size.y - 4.0), Vector2(maxf(4.0, size.x - 6.0), 3.0))
		draw_rect(track, Color(0.04, 0.05, 0.06, 0.85))
		var fill_w: float = track.size.x * clampf(progress, 0.0, 1.0)
		if fill_w > 0.5:
			draw_rect(Rect2(track.position, Vector2(fill_w, track.size.y)), progress_color)


func _draw_count_plate(font: Font, anchor_br: Vector2) -> void:
	var fs: int = 12
	var ts: Vector2 = font.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var pw: float = ts.x + 6.0
	var ph: float = 15.0
	var pr := Rect2(Vector2(maxf(0.0, anchor_br.x - pw), maxf(0.0, anchor_br.y - ph)), Vector2(pw, ph))
	draw_rect(pr, PLATE_BG)
	draw_rect(pr, PLATE_EDGE, false, 1.0)
	var ty: float = pr.position.y + (ph + font.get_ascent(fs) - font.get_descent(fs)) * 0.5
	draw_string(font, Vector2(pr.position.x + 3.0, ty), count, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, PLATE_TEXT)


func _pip(font: Font, glyph: String, c: Color) -> void:
	var pr := Rect2(Vector2(0, 0), Vector2(12, 14))
	draw_rect(pr, PLATE_BG)
	draw_rect(pr, PLATE_EDGE, false, 1.0)
	draw_string(font, Vector2(2, 11), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, c)
