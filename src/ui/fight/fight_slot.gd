class_name FightSlot
extends Control
## A loadout icon on the fight screen (design/ux/interaction-patterns.md, Loadout icon): an art or ward slot with its
## painted icon at full brightness, a crisp perimeter cooldown progress ring, a luminous ready dot, a flash when it
## fires, and badges (step number, gold empowered diamond, cool-slate rim + Qi shortfall plate when unaffordable).
## An empty slot draws a dashed frame. Display only.

## The slot was activated (left-clicked, or Enter/Space pressed while focused) when [member clickable] is true.
signal slot_activated

## The icon, or null for an empty slot.
var icon: Texture2D = null
## 0 = just fired, 1 = ready; below 1 a luminous perimeter progress ring sweeps clockwise around the edge.
var charge: float = 1.0
## 0..1 strength of the fire flash (1 the instant it fires).
var flash: float = 0.0
## Badges: a step number (0 none), empowered, and whether it can be paid now.
var step: int = 0
var empowered: bool = false
var affordable: bool = true
## Compact localized hold/miss reason tag (`OOM` / `Guard` / `Silenced` / `Soul Lock`), empty when firing normally.
var hold_reason: String = ""
## Accent colour for [member hold_reason] border and plate.
var hold_color: Color = Color("#D8A648")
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
## True when this slot is interactive (art slots click/Enter/Space to filter the Fight Log).
var clickable: bool = false:
	set(v):
		clickable = v
		TooltipLayer.set_clickable(self, v)
## True when this slot is currently selected as the active Fight Log art filter.
var is_selected: bool = false
## Optional side accent colour drawn as an inner rim when [member is_selected] is true.
var select_accent: Color = Color.TRANSPARENT
## True when mounted inside dark-lacquer combat plates (`#221610`) so empty recesses and brass rims match dark wood.
var dark_plate: bool = false

const DARK_PLATE_RECESS := Color("#170E0A")
const DARK_PLATE_DASH := Color("#9C7B45", 0.85)
const DARK_PLATE_EDGE := Color("#8C6B38")

const KIM_CUONG_COLOR := Color("#BFB39A")
const THAN_HANH_COLOR := Color("#B08D57")
const PB_BANNER_COLOR := Color("#D8CFC0")
const PB_CREST_COLOR := Color("#9E9689")
const PLATE_BG := Color(0.043, 0.051, 0.063, 0.90)
const PLATE_EDGE := Color("#1E2227")
const PLATE_TEXT := Color("#F4F1E8")
const COOLDOWN_GROOVE := Color("#0B0D10", 0.85)
const COOLDOWN_TRACK_NODE := Color(0.96, 0.94, 0.91, 0.18)
const COOLDOWN_TRACK_BOX := Color(0.957, 0.945, 0.910, 0.16)
const COOLDOWN_RING := Color("#F4EEDB")
const READY_DOT_FILL := Color("#F4F1E8")
const READY_DOT_EDGE := Color("#0B0D10")
const UNAFFORDABLE_RING := Color("#7A98B8", 0.95)
const QI_DROP_FILL := Color("#5C9CE6")
const QI_DROP_GLINT := Color("#D6EBFF")
const SELECTED_OUTLINE := Color("#F4E4BC")
const SELECTED_GLOW := Color("#F4E4BC", 0.34)
const SELECTED_RIM_DEFAULT := Color("#C9A25A", 0.90)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	focus_mode = Control.FOCUS_ALL
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


## Sets the slot size in pixels (square).
func set_px(px: int) -> void:
	custom_minimum_size = Vector2(px, px)


## Marks this slot as selected (or cleared) for Fight Log art filtering and redraws.
func set_selected(on: bool) -> void:
	if is_selected == on:
		return
	is_selected = on
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not clickable:
		return
	if (
		event is InputEventMouseButton
		and event.pressed
		and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
	):
		grab_focus()
		slot_activated.emit()
		accept_event()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var kc: Key = (event as InputEventKey).keycode
		var pkc: Key = (event as InputEventKey).physical_keycode
		if (
			kc == KEY_ENTER
			or kc == KEY_KP_ENTER
			or kc == KEY_SPACE
			or pkc == KEY_ENTER
			or pkc == KEY_KP_ENTER
			or pkc == KEY_SPACE
		):
			slot_activated.emit()
			accept_event()
			return
	if event.is_action_pressed("ui_accept"):
		slot_activated.emit()
		accept_event()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	if frame == "node":  # on a formation node (the fight screen's B2 board): round, the cooldown as a ring sweeping round
		_draw_node()
		return
	if frame == "empty" or unarmed or exhausted or (icon == null and talisman_kind == ""):  # an empty / unarmed / exhausted slot: dark recess with dashed line (art bible 7.12)
		var recess_c: Color = DARK_PLATE_RECESS if dark_plate else _col(&"recess", Color(0.1, 0.11, 0.13))
		draw_rect(r, recess_c)
		# pressed in: a shadow along the top and left inner edges, a light along the bottom and right
		draw_line(r.position + Vector2(0, 1), Vector2(r.end.x, r.position.y + 1), Color(0, 0, 0, 0.38 if dark_plate else 0.28), 2.0)
		draw_line(r.position + Vector2(1, 0), Vector2(r.position.x + 1, r.end.y), Color(0, 0, 0, 0.38 if dark_plate else 0.28), 2.0)
		draw_line(Vector2(r.position.x, r.end.y - 0.5), r.end - Vector2(0, 0.5), Color(0.79, 0.64, 0.35, 0.22) if dark_plate else Color(1, 1, 1, 0.22), 1.5)
		draw_line(Vector2(r.end.x - 0.5, r.position.y), r.end - Vector2(0.5, 0), Color(0.79, 0.64, 0.35, 0.22) if dark_plate else Color(1, 1, 1, 0.22), 1.5)
		var dash_c: Color = _empty_dash_color(recess_c)
		_dashed(r.grow(-3), dash_c)
		if (unarmed or exhausted) and talisman_kind == "phu_bao":
			_draw_phu_bao_interior(r.grow(-3), 0.32)
		var dim_num: String = corner_numeral if corner_numeral != "" else badge
		if (unarmed or exhausted) and dim_num != "":
			_draw_corner_numeral(get_theme_default_font(), dim_num, 0.65)
		if has_focus():
			_ring(r)
		return
	draw_rect(Rect2(r.position + Vector2(1, 1), r.size), Color(0, 0, 0, 0.45))  # the 1 px warm-ink contact shadow (7.1)
	if icon != null:
		draw_texture_rect(icon, r.grow(-2), false)
	else:
		draw_rect(r.grow(-2), Color("#171310"))
	if talisman_kind == "phu_bao":
		# Strictly interior-only monochrome hanging imperial-seal banner + embossed crest (0-alpha outside inner rect; ZERO cinnabar).
		_draw_phu_bao_interior(r.grow(-2), 1.0)
	var edge: Color = DARK_PLATE_EDGE if dark_plate else _col(&"edge", Color(0.55, 0.56, 0.62))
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
	if charge < 1.0:
		var prog_r := r.grow(-1.5)
		draw_rect(prog_r, COOLDOWN_GROOVE, false, 4.5)
		draw_rect(prog_r, COOLDOWN_TRACK_BOX, false, 2.5)
		_draw_rect_progress(prog_r, clampf(charge, 0.0, 1.0), COOLDOWN_RING, 2.8)
	elif affordable and frame != "ward" and talisman_kind == "" and corner_numeral == "" and badge == "":
		_draw_ready_dot(Vector2(size.x - 6.0, size.y - 6.0))
	if not affordable:
		draw_rect(r.grow(-0.5), UNAFFORDABLE_RING, false, 2.5)
	elif hold_reason != "":
		draw_rect(r.grow(-0.5), Color(hold_color, 0.90), false, 2.0)
	if flash > 0.0:
		draw_rect(r.grow(1), Color(1.0, 0.95, 0.7, flash), false, 3.0)
		draw_rect(r.grow(-2), Color(1.0, 0.95, 0.7, flash * 0.35))
	if is_selected:
		var rim_c: Color = select_accent if select_accent.a > 0.05 else SELECTED_RIM_DEFAULT
		draw_rect(r.grow(2.5), SELECTED_GLOW, false, 4.0)
		draw_rect(r.grow(1.0), SELECTED_OUTLINE, false, 2.5)
		draw_rect(r.grow(-1.0), rim_c, false, 1.5)
	if has_focus():
		_ring(r)
	var font: Font = get_theme_default_font()
	if step > 0:
		_badge(font, Vector2(3, 3), str(step), Color(0.2, 0.45, 0.9))
	if empowered:
		_empowered_badge(Vector2(size.x - 17, 3))
	if hold_reason != "":
		_draw_hold_reason_badge(font, hold_reason, hold_color)
	elif not affordable:
		_draw_qi_shortfall_badge(Vector2(2.0, size.y - 16.0))
	if corner_numeral != "":
		_draw_corner_numeral(font, corner_numeral, 1.0)
	elif badge != "":
		if talisman_kind != "":
			_draw_corner_numeral(font, badge, 1.0)
		else:
			_badge(
				font,
				Vector2(size.x - 6 - font.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x, size.y - 18),
				badge,
				Color(0.15, 0.15, 0.18)
			)


# A slot on a formation node: painted art at 100% full brightness inside the ring, a crisp ivory-gold perimeter
# progress ring while charging, a luminous ready dot at 45 deg when ready & affordable, cool-slate outer ring + Qi
# shortfall indicator when unaffordable, a bright flash ring when it fires, and full talisman / Phù Bảo / unarmed /
# exhausted / corner_numeral grammar parity with box mode.
func _draw_node() -> void:
	var c: Vector2 = size * 0.5
	var rad: float = minf(size.x, size.y) * 0.5
	var art_r: float = maxf(1.0, rad - 1.5)
	var font: Font = get_theme_default_font()
	if unarmed or exhausted:
		draw_circle(c, art_r, Color(0.08, 0.06, 0.05, 0.90))
		if icon != null:
			FormationBoard.draw_circle_icon(self, icon, c, art_r, Color(1.0, 1.0, 1.0, 0.35))
		if talisman_kind == "phu_bao":
			_draw_phu_bao_node_interior(c, art_r, 0.35)
		var dash_col: Color = (
			Color(PB_CREST_COLOR, 0.65)
			if talisman_kind == "phu_bao"
			else (
				Color(KIM_CUONG_COLOR, 0.55)
				if talisman_kind == "kim_cuong"
				else (Color(THAN_HANH_COLOR, 0.55) if talisman_kind != "" else Color(0.6, 0.56, 0.5, 0.75))
			)
		)
		for k in 12:
			draw_arc(c, rad - 1.0, TAU * k / 12.0, TAU * (k + 0.55) / 12.0, 4, dash_col, 2.0, true)
		var dim_num: String = corner_numeral if corner_numeral != "" else badge
		if dim_num != "":
			_draw_corner_numeral(font, dim_num, 0.65)
		if has_focus():
			draw_arc(c, rad + 3.0, 0.0, TAU, 40, Color(0.95, 0.9, 0.75), 2.0, true)
		return
	if icon != null:
		FormationBoard.draw_circle_icon(self, icon, c, art_r)
	elif talisman_kind != "":
		draw_circle(c, art_r, Color("#171310"))
	if talisman_kind == "phu_bao":
		# Strictly interior-only monochrome hanging imperial-seal banner + embossed crest (zero cinnabar, zero protrusion).
		_draw_phu_bao_node_interior(c, art_r, 1.0)
		draw_arc(c, maxf(1.0, art_r - 0.5), 0.0, TAU, 40, PB_CREST_COLOR, 1.5, true)
	elif talisman_kind == "kim_cuong":
		draw_arc(c, rad - 1.0, 0.0, TAU, 44, KIM_CUONG_COLOR, 2.0, true)
		draw_arc(c, maxf(1.0, rad - 3.5), 0.0, TAU, 44, KIM_CUONG_COLOR.darkened(0.28), 1.5, true)
		if step <= 0:
			_stacked_bar_badge(Vector2(2.0, 2.0))
	elif talisman_kind == "than_hanh":
		draw_arc(c, rad - 1.0, 0.0, TAU, 44, THAN_HANH_COLOR, 2.0, true)
		if step <= 0:
			_utility_diamond_mark(Vector2(2.0, 2.0))
	elif talisman_kind == "talisman":
		draw_arc(c, rad - 1.0, 0.0, TAU, 44, THAN_HANH_COLOR, 2.0, true)
		if element_hue.a > 0.05:
			draw_arc(c, maxf(1.0, rad - 3.2), 0.0, TAU, 44, Color(element_hue, 0.85), 1.5, true)
	if charge < 1.0:
		draw_arc(c, rad - 1.5, 0.0, TAU, 48, COOLDOWN_GROOVE, 4.5, true)
		draw_arc(c, rad - 1.5, 0.0, TAU, 48, COOLDOWN_TRACK_NODE, 2.5, true)
		var frac: float = clampf(charge, 0.0, 1.0)
		if frac > 0.001:
			draw_arc(c, rad - 1.5, -PI * 0.5, -PI * 0.5 + TAU * frac, 48, COOLDOWN_RING, 3.0, true)
	elif affordable and not empowered and talisman_kind == "" and corner_numeral == "":
		var dot_pos: Vector2 = c + Vector2(cos(PI * 0.25), sin(PI * 0.25)) * (rad - 2.0)
		_draw_ready_dot(dot_pos)
	if not affordable:
		draw_arc(c, rad - 0.5, 0.0, TAU, 48, UNAFFORDABLE_RING, 2.5, true)
	elif hold_reason != "":
		draw_arc(c, rad - 0.5, 0.0, TAU, 48, Color(hold_color, 0.90), 2.0, true)
	if flash > 0.0:
		draw_arc(c, rad + 1.5, 0.0, TAU, 40, Color(1.0, 0.95, 0.7, flash), 3.0, true)
		draw_circle(c, art_r, Color(1.0, 0.95, 0.7, flash * 0.3))
	if is_selected:
		var rim_c: Color = select_accent if select_accent.a > 0.05 else SELECTED_RIM_DEFAULT
		draw_arc(c, rad + 2.2, 0.0, TAU, 48, SELECTED_GLOW, 4.0, true)
		draw_arc(c, rad + 0.8, 0.0, TAU, 48, SELECTED_OUTLINE, 2.5, true)
		draw_arc(c, maxf(1.0, rad - 1.5), 0.0, TAU, 48, rim_c, 1.5, true)
	if has_focus():
		draw_arc(c, rad + 3.0, 0.0, TAU, 40, Color(0.95, 0.9, 0.75), 2.0, true)
	if step > 0:
		_badge(font, Vector2(0, 0), str(step), Color(0.2, 0.45, 0.9))
	if hold_reason != "":
		_draw_hold_reason_badge(font, hold_reason, hold_color)
	elif not affordable:
		_draw_qi_shortfall_badge(Vector2(0.0, size.y - 14.0))
	if empowered:
		_empowered_badge(Vector2(size.x - 15.0, size.y - 15.0))
	var num_txt: String = corner_numeral if corner_numeral != "" else (badge if talisman_kind != "" else "")
	if num_txt != "":
		_draw_corner_numeral(font, num_txt, 1.0)


## Draws a crisp luminous ready dot (3.0 px radius, ivory fill with dark 1 px outline).
func _draw_ready_dot(pos: Vector2) -> void:
	draw_circle(pos, 4.0, Color(READY_DOT_EDGE, 0.92))
	draw_circle(pos, 3.0, READY_DOT_FILL)


## Draws a clockwise perimeter progress stroke starting at top-center of [param rect].
func _draw_rect_progress(rect: Rect2, frac: float, col: Color, width: float) -> void:
	if frac <= 0.001:
		return
	var top_mid := Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y)
	var tr_pt := Vector2(rect.end.x, rect.position.y)
	var br_pt := rect.end
	var bl_pt := Vector2(rect.position.x, rect.end.y)
	var tl_pt := rect.position
	var segs: Array = [
		[top_mid, tr_pt],
		[tr_pt, br_pt],
		[br_pt, bl_pt],
		[bl_pt, tl_pt],
		[tl_pt, top_mid],
	]
	var perim: float = (rect.size.x + rect.size.y) * 2.0
	var rem: float = perim * clampf(frac, 0.0, 1.0)
	var pts := PackedVector2Array([top_mid])
	for seg in segs:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var seg_len: float = a.distance_to(b)
		if rem >= seg_len:
			pts.append(b)
			rem -= seg_len
		else:
			if rem > 0.01 and seg_len > 0.01:
				pts.append(a.lerp(b, rem / seg_len))
			break
	if pts.size() >= 2:
		draw_polyline(pts, col, width, true)


## Tiny bottom-left Qi-shortfall plate (#0B0D10 with cool-slate border and indigo-blue droplet) — leaves art bright.
func _draw_qi_shortfall_badge(at: Vector2) -> void:
	var box := Rect2(at, Vector2(14.0, 14.0))
	draw_rect(box, Color(0.043, 0.051, 0.063, 0.94))
	draw_rect(box, UNAFFORDABLE_RING, false, 1.0)
	var cx: float = box.position.x + 7.0
	var drop := PackedVector2Array(
		[
			Vector2(cx, box.position.y + 2.2),
			Vector2(cx + 3.4, box.position.y + 7.6),
			Vector2(cx + 2.6, box.position.y + 10.6),
			Vector2(cx, box.position.y + 11.6),
			Vector2(cx - 2.6, box.position.y + 10.6),
			Vector2(cx - 3.4, box.position.y + 7.6),
		]
	)
	draw_colored_polygon(drop, QI_DROP_FILL)
	draw_circle(Vector2(cx - 1.1, box.position.y + 7.4), 1.1, QI_DROP_GLINT)


## Compact dark-lacquer hold-reason plate (`OOM` / `Guard` / `Silenced` / `Soul Lock`) clipped cleanly inside slot bounds.
func _draw_hold_reason_badge(font: Font, text: String, rim: Color) -> void:
	if font == null or text == "" or size.x <= 4.0 or size.y <= 4.0:
		return
	var compact: bool = size.x <= 38.0
	var fs: int = 9 if compact else 10
	var hpad: float = 4.0 if compact else 6.0
	var max_w: float = maxf(16.0, size.x - 2.0)
	var txt_w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var pw: float = minf(max_w, txt_w + hpad)
	var ph: float = 12.0 if compact else 13.0
	var py: float = 1.0 if (corner_numeral != "" or badge != "") else maxf(1.0, size.y - ph - 1.0)
	var px: float = clampf((size.x - pw) * 0.5, 1.0, maxf(1.0, size.x - pw - 1.0))
	var pr := Rect2(Vector2(px, py), Vector2(pw, ph))
	draw_rect(pr, Color(0.043, 0.051, 0.063, 0.94))
	draw_rect(pr, rim, false, 1.0)
	var ty: float = pr.position.y + (ph + font.get_ascent(fs) - font.get_descent(fs)) * 0.5
	draw_string(
		font,
		Vector2(pr.position.x + hpad * 0.5, ty),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		maxf(6.0, pw - hpad),
		fs,
		PLATE_TEXT
	)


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


## Compact geometric diamond pip for empowered slots or utility talismans (avoids OS color emoji).
func _draw_diamond_badge(at: Vector2, sz: float, bg: Color, edge: Color, fill: Color, r: float) -> void:
	var box := Rect2(at, Vector2(sz, sz))
	draw_rect(box, bg)
	draw_rect(box, edge, false, 1.0)
	var c: Vector2 = box.get_center()
	draw_colored_polygon(
		PackedVector2Array([c + Vector2(0.0, -r), c + Vector2(r, 0.0), c + Vector2(0.0, r), c + Vector2(-r, 0.0)]), fill
	)


func _empowered_badge(at: Vector2) -> void:
	_draw_diamond_badge(at, 15.0, Color("#B87D18"), Color("#1A100B"), Color("#FFF6D6"), 4.5)


func _chamfer(r: Rect2, c: Color) -> void:
	var k: float = 6.0
	var p := PackedVector2Array(
		[
			r.position + Vector2(k, 0),
			Vector2(r.end.x - k, r.position.y),
			Vector2(r.end.x, r.position.y + k),
			Vector2(r.end.x, r.end.y - k),
			Vector2(r.end.x - k, r.end.y),
			Vector2(r.position.x + k, r.end.y),
			Vector2(r.position.x, r.end.y - k),
			Vector2(r.position.x, r.position.y + k),
			r.position + Vector2(k, 0)
		]
	)
	draw_polyline(p, c, 1.5)


func _dashed(r: Rect2, c: Color) -> void:
	var pts := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position]
	for i in 4:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var n: int = maxi(2, int(a.distance_to(b) / 6.0))
		for j in range(0, n, 2):
			draw_line(a.lerp(b, float(j) / n), a.lerp(b, float(j + 1) / n), c, 1.5)


## 10–11 px Literata tabular corner numeral on #0B0D10 plate (strictly legible down to 32 px slots; zero pips).
func _draw_corner_numeral(font: Font, text: String, alpha: float = 1.0) -> void:
	if font == null or text == "":
		return
	var compact: bool = size.x <= 34.0
	var fs: int = 10 if compact else 11
	var hpad: float = 4.0 if compact else 6.0
	var max_pw: float = maxf(16.0, size.x - 2.0) if compact else maxf(16.0, size.x * 0.68)
	var pw: float = minf(max_pw, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + hpad)
	var ph: float = 13.0 if compact else 14.0
	var pr := Rect2(Vector2(maxf(1.0, size.x - pw - 1.0), maxf(1.0, size.y - ph - 1.0)), Vector2(pw, ph))
	draw_rect(pr, Color(PLATE_BG.r, PLATE_BG.g, PLATE_BG.b, PLATE_BG.a * alpha))
	draw_rect(pr, Color(PLATE_EDGE.r, PLATE_EDGE.g, PLATE_EDGE.b, alpha), false, 1.0)
	var ty: float = pr.position.y + (ph + font.get_ascent(fs) - font.get_descent(fs)) * 0.5
	draw_string(
		font,
		Vector2(pr.position.x + hpad * 0.5, ty),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		pw - hpad * 0.5,
		fs,
		Color(PLATE_TEXT, alpha)
	)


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
	_draw_diamond_badge(at, 13.0, PLATE_BG, THAN_HANH_COLOR, THAN_HANH_COLOR, 3.8)


func _draw_phu_bao_banner(
	cx: float, top_y: float, bw: float, bh: float, fill_a: float, alpha: float, max_cr: float, aa: bool
) -> void:
	var banner_col := Color(PB_BANNER_COLOR, 0.92 * alpha)
	var crest_col := Color(PB_CREST_COLOR, 0.90 * alpha)
	var banner := PackedVector2Array(
		[
			Vector2(cx - bw * 0.5, top_y),
			Vector2(cx + bw * 0.5, top_y),
			Vector2(cx + bw * 0.5, top_y + bh * 0.78),
			Vector2(cx, top_y + bh),
			Vector2(cx - bw * 0.5, top_y + bh * 0.78),
		]
	)
	draw_colored_polygon(banner, Color(0.09, 0.08, 0.07, fill_a * alpha))
	draw_polyline(
		PackedVector2Array([banner[0], banner[1], banner[2], banner[3], banner[4], banner[0]]), banner_col, 1.5, aa
	)
	var crest_c := Vector2(cx, top_y + bh * 0.38)
	var cr: float = minf(bw * 0.30, max_cr)
	draw_arc(crest_c, cr, 0.0, TAU, 16, crest_col, 1.5, true)
	draw_line(crest_c + Vector2(-cr * 0.6, 0.0), crest_c + Vector2(cr * 0.6, 0.0), banner_col, 1.5)
	draw_line(crest_c + Vector2(0.0, -cr * 0.6), crest_c + Vector2(0.0, cr * 0.6), banner_col, 1.5)


## Strictly interior-only monochrome hanging imperial-seal banner + embossed crest for Phù Bảo (ZERO cinnabar).
func _draw_phu_bao_interior(inner: Rect2, alpha: float) -> void:
	_draw_phu_bao_banner(
		inner.get_center().x,
		inner.position.y + 2.0,
		minf(inner.size.x * 0.42, 18.0),
		minf(inner.size.y * 0.74, 30.0),
		0.55,
		alpha,
		5.0,
		false
	)


## Returns crisp opaque gilt (#5E4316, >= 4.5:1) for empty-slot dashes on light parchment while keeping dark-wood
## theme dashes and monochrome Phù Bảo dashes intact.
func _empty_dash_color(recess_c: Color) -> Color:
	if talisman_kind == "phu_bao":
		return PB_CREST_COLOR.darkened(0.25)
	if dark_plate and recess_c.get_luminance() <= 0.35:
		return DARK_PLATE_DASH
	var dash_c: Color = _col(&"dash", Color(0.4, 0.4, 0.46))
	if recess_c.get_luminance() > 0.35:
		return Color("#5E4316") if dash_c.a < 0.95 else Color(dash_c.r, dash_c.g, dash_c.b, 1.0)
	return dash_c


## Strictly interior-only monochrome hanging imperial-seal banner + embossed crest inside a circular node
## (zero cinnabar, zero protrusion outside radius [param r]).
func _draw_phu_bao_node_interior(c: Vector2, r: float, alpha: float) -> void:
	var inner_r: float = maxf(4.0, r - 2.0)
	var bh: float = minf(inner_r * 1.24, 34.0)
	_draw_phu_bao_banner(c.x, c.y - bh * 0.5, minf(inner_r * 0.84, 22.0), bh, 0.60, alpha, 5.5, true)
