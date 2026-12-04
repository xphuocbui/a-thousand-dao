class_name FormationBoard
extends Control
## A combat formation (trận đồ) drawn as a glowing array on a dark lacquered board (design/ux/diagram-editor.md C2,
## design/ux/fight-screen.md; the user's picks 2026-11-24, mock-ups r5-tab-a and r5-fight-b2): the formation's figure in
## gold strokes, curved links (feeds as light-blue arrows with their seconds, adjacency as plain strokes), and one round
## node per formation node holding its art's painted icon, with a + / − / ? badge; a node or link closed at the
## current level is dashed and marked "L<n>". Built from a [method GameQuery.diagram_view]; display only: clicks are
## signals, the owner asks the session.
##
## Nodes are child buttons ([method node_button]) so focus, keyboard and tooltips work; the fight screen may put its
## own slot widgets on them ([method node_rect]).

## A node was pressed (1-based index).
## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
var loc: Loc = null

func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()

func _tr(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	var l: Loc = _loc()
	return l.t(key, params, ctx) if l != null else key

func _t_dyn(raw: String) -> String:
	return HudReadouts.t_dyn(raw, _loc())

signal node_pressed(n: int)

const GOLD := Color(0.87, 0.70, 0.40)
const BRONZE := Color("#B08D57")
const PB_BANNER := Color("#D8CFC0")
const PB_CREST := Color("#9E9689")
const PLATE_BG := Color(0.043, 0.051, 0.063, 0.90)
const PLATE_EDGE := Color("#1E2227")
const PLATE_TEXT := Color("#F4F1E8")
const FEED := Color(0.47, 0.80, 1.0)
const ADJ := Color(0.67, 0.59, 0.47)
const BOARD := Color("#140E0B")
const BEZEL_OPEN := Color("#9A7A42")
const BEZEL_CLOSED := Color("#73685D")
const COLLAR_OBSIDIAN := Color("#0B0D10")
const FEED_PLATE_BG := Color("#17110D")
const PIP_INK := Color("#0B0D10")
const PIP_CLOSED_BG := Color("#9A9288")
const FOCUS_RING_OUTER := Color("#E8D9B5")
const FOCUS_RING_INNER := Color("#140E0B")
const SELECT_HALO_GLOW := Color("#E3B860")
const SELECT_HALO_RING := Color("#F4E4BC")
const _ATTACH_HOVER_META := &"_fb_hover_handlers"
const POL := {"+": Color(0.43, 0.75, 0.41), "-": Color(0.86, 0.37, 0.33), "?": Color(0.45, 0.67, 0.92)}
static var _vignette_tex: GradientTexture2D = null

## The view drawn ({} draws an empty board).
var view: Dictionary = {}
## The node radius in px at scale 1 (the board shrinks it to fit).
var node_px: float = 22.0
## Dim the whole drawing (a carried formation on the fight screen).
var dim: float = 1.0
## The selected node (1-based, 0 none): its ring glows.
var selected: int = 0
## Draw seconds on feeds and "L<n>" on closed parts.
var labels: bool = true
## Draw the art icons in the nodes (off when the fight screen lays its own slot widgets over them).
var draw_icons: bool = true
## A thumbnail (the collection's medallions): no node buttons, no labels, nodes as small dots, no board fill.
var thumb: bool = false
## Optional preset badge drawn at the top-left corner of the board (e.g. "Foreseen · Laid 100%" or "Ambush · Carried 70%").
var preset_badge_text: String = ""

var _buttons: Array = []
var _font: Font = null
var _attached: Dictionary = {}   # node (1-based) -> a Control laid over it (the fight screen's live art slot)
var _label_rects: Array[Rect2] = []   # feed label boxes from the last draw (for collision checks)
var _hovered_node: int = 0            # 1-based board node currently mouse-hovered (0 none)
var _external_hover_node: int = 0     # 1-based node hovered externally (e.g. an art card in YOUR ARTS; 0 none)
var _pip_overlay := Control.new()   # top-most overlay so polarity pips, lock labels & focus rings draw above attached slots


## The bounding rectangles of feed labels placed during the last draw.
func feed_label_rects() -> Array[Rect2]:
	return _label_rects.duplicate()


## Sets an externally hovered node (1-based; 0 clears), e.g. when hovering an art card in YOUR ARTS,
## so its connected feed timing pills and links illuminate on the board.
func set_hovered_node(n: int) -> void:
	var next: int = maxi(0, n)
	if next == _external_hover_node:
		return
	_external_hover_node = next
	queue_redraw()
	_pip_overlay.queue_redraw()


## The 1-based node whose connected feed timing pills should currently be shown (0 at rest).
func active_feed_node() -> int:
	if _hovered_node > 0:
		return _hovered_node
	if _external_hover_node > 0:
		return _external_hover_node
	var nodes_arr: Array = Array(view.get("nodes", []))
	for i in _buttons.size():
		var btn: Button = _buttons[i] as Button
		if btn != null and is_instance_valid(btn) and btn.has_focus():
			if i < nodes_arr.size() and nodes_arr[i] is Dictionary:
				return int((nodes_arr[i] as Dictionary).get("n", i + 1))
			return i + 1
	for k in _attached:
		var att: Control = _attached[k] as Control
		if att != null and is_instance_valid(att) and att.has_focus():
			return int(k)
	if selected > 0:
		return selected
	return 0


## Draws [param tex] clipped cleanly inside a circle at [param center] with radius [param radius].
static func draw_circle_icon(ci: CanvasItem, tex: Texture2D, center: Vector2, radius: float, modulate: Color = Color.WHITE, segments: int = 36) -> void:
	if tex == null or radius <= 0.0:
		return
	var n: int = maxi(8, segments)
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	pts.resize(n)
	uvs.resize(n)
	cols.resize(n)
	for i in n:
		var a: float = TAU * float(i) / float(n)
		var dir := Vector2(cos(a), sin(a))
		pts[i] = center + dir * radius
		uvs[i] = Vector2(0.5, 0.5) + dir * 0.5
		cols[i] = modulate
	ci.draw_polygon(pts, cols, uvs, tex)


## Lays [param c] over node [param n] (it becomes this board's child and follows its layout).
func attach(n: int, c: Control) -> void:
	if c.get_parent() != self:
		add_child(c)
	_attached[n] = c
	_wire_attached_hover(n, c)
	var btn: Button = node_button(n)
	if btn != null and c.focus_mode != Control.FOCUS_NONE:
		btn.focus_mode = Control.FOCUS_NONE
	_raise_pip_overlay()
	_layout()
	queue_redraw()
	_pip_overlay.queue_redraw()


func _wire_attached_hover(n: int, c: Control) -> void:
	if c.has_meta(_ATTACH_HOVER_META):
		var old_h: Dictionary = c.get_meta(_ATTACH_HOVER_META) as Dictionary
		if old_h.has("enter") and c.mouse_entered.is_connected(old_h["enter"]):
			c.mouse_entered.disconnect(old_h["enter"])
		if old_h.has("exit") and c.mouse_exited.is_connected(old_h["exit"]):
			c.mouse_exited.disconnect(old_h["exit"])
		if old_h.has("focus") and c.focus_entered.is_connected(old_h["focus"]):
			c.focus_entered.disconnect(old_h["focus"])
		if old_h.has("focus") and c.focus_exited.is_connected(old_h["focus"]):
			c.focus_exited.disconnect(old_h["focus"])
	var on_enter := func():
		_hovered_node = n
		queue_redraw()
		_pip_overlay.queue_redraw()
	var on_exit := func():
		if _hovered_node == n:
			_hovered_node = 0
			queue_redraw()
			_pip_overlay.queue_redraw()
	var on_focus := func():
		queue_redraw()
		_pip_overlay.queue_redraw()
	c.mouse_entered.connect(on_enter)
	c.mouse_exited.connect(on_exit)
	c.focus_entered.connect(on_focus)
	c.focus_exited.connect(on_focus)
	c.set_meta(_ATTACH_HOVER_META, {"enter": on_enter, "exit": on_exit, "focus": on_focus})


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_PASS
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	custom_minimum_size = Vector2(180, 120)
	_pip_overlay.name = "PipOverlay"
	_pip_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pip_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pip_overlay.draw.connect(_draw_pip_overlay)
	add_child(_pip_overlay)


func _raise_pip_overlay() -> void:
	if _pip_overlay.get_parent() == self:
		move_child(_pip_overlay, get_child_count() - 1)


## Shows [param v] (a diagram view).
func show_view(v: Dictionary) -> void:
	view = v
	var nodes_arr: Array = Array(v.get("nodes", []))
	if _hovered_node > nodes_arr.size():
		_hovered_node = 0
	if _external_hover_node > nodes_arr.size():
		_external_hover_node = 0
	for b in _buttons:
		b.queue_free()
	_buttons.clear()
	for nd in (nodes_arr if not thumb else []):
		var b := Button.new()
		b.name = "Node_%d" % int(nd.n)
		b.flat = true
		var n: int = int(nd.n)
		var att: Control = _attached.get(n, null) as Control
		b.focus_mode = Control.FOCUS_NONE if (att != null and att.focus_mode != Control.FOCUS_NONE) else Control.FOCUS_ALL
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		b.accessibility_name = _node_words(nd)
		var is_open: bool = bool(nd.get("open", true))
		b.pressed.connect(func():
			if is_open:
				node_pressed.emit(n))
		b.mouse_entered.connect(func():
			_hovered_node = n
			queue_redraw()
			_pip_overlay.queue_redraw())
		b.mouse_exited.connect(func():
			if _hovered_node == n:
				_hovered_node = 0
				queue_redraw()
				_pip_overlay.queue_redraw())
		b.focus_entered.connect(func():
			queue_redraw()
			_pip_overlay.queue_redraw())
		b.focus_exited.connect(func():
			queue_redraw()
			_pip_overlay.queue_redraw())
		var empty := StyleBoxEmpty.new()
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			b.add_theme_stylebox_override(st, empty)
		var node_state_note: String = ""
		if bool(nd.get("unarmed", false)):
			node_state_note = "  ·  " + _tr("ui.formation.unarmed_dimmed")
		elif bool(nd.get("exhausted", false)):
			node_state_note = "  ·  " + _tr("ui.formation.exhausted")
		TooltipLayer.set_tip(b, {"title": _tr("ui.formation.node", {"p0": n})+ ("  ·  " + str(nd.art_name) if str(nd.get("art_name", "")) != "" else ""),
			"fact": {"+": _tr("ui.formation.benefit"), "-": _tr("ui.formation.drawback"), "?": _tr("ui.formation.condition")}.get(str(nd.polarity), _tr("ui.formation.talisman") if (bool(nd.get("is_talisman", false)) or bool(nd.get("is_phu_bao", false))) else ""),
			"summary": str(nd.words) + node_state_note + ("" if bool(nd.open) else "  ·  " + _tr("ui.formation.opens_at_level", {"p0": int(nd.unlock)}))})
		add_child(b)
		_buttons.append(b)
	_raise_pip_overlay()
	_layout()
	queue_redraw()
	_pip_overlay.queue_redraw()


## The button of node [param n] (1-based; null when none), for tests and the fight screen.
func node_button(n: int) -> Button:
	return _buttons[n - 1] if n >= 1 and n <= _buttons.size() else null


## Node [param n]'s rect in this control (the fight screen lays its slot widget over it).
func node_rect(n: int) -> Rect2:
	var b: Button = node_button(n)
	return Rect2(b.position, b.size) if b != null else Rect2()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()
		queue_redraw()
		_pip_overlay.queue_redraw()


# --- the board's own transform: the view's positions (and figure) fitted into this control ---------------------
var _sc: float = 1.0
var _off := Vector2.ZERO
var _r: float = 22.0


func _fit() -> void:
	var pts: Array = []
	for nd in Array(view.get("nodes", [])):
		pts.append(Vector2(float(nd.pos[0]), float(nd.pos[1])))
	for f in Array(view.get("figure", [])):
		for p in _figure_extent(f):
			pts.append(p)
	if pts.is_empty():
		_sc = 1.0
		_off = size * 0.5
		return
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in pts:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	var span := Vector2(maxf(hi.x - lo.x, 0.8), maxf(hi.y - lo.y, 0.8))
	var pad: float = node_px * 1.85 if not thumb else 6.0
	var pad_y: float = maxf(node_px * 1.45, node_px + 10.0) if not thumb else 6.0
	# a flat shape (a row, a line) is fitted by its width only: its height must not shrink it to nothing
	var sy: float = (size.y - pad_y * 2.0) / span.y if hi.y - lo.y > 0.05 else INF
	_sc = minf((size.x - pad * 2.0) / span.x, sy)
	if not thumb:
		_sc = minf(_sc, node_px * 4.8)
	_sc = maxf(_sc, 1.0)
	_r = clampf(minf(node_px, _sc * (0.38 if not thumb else 0.32)), 11.0 if not thumb else 2.0, node_px)
	_off = size * 0.5 - (lo + hi) * 0.5 * _sc


func _figure_extent(f: Dictionary) -> Array:
	var out: Array = []
	for key in ["c", "from", "to"]:
		if f.has(key):
			out.append(Vector2(float(f[key][0]), float(f[key][1])))
	for p in Array(f.get("points", [])):
		out.append(Vector2(float(p[0]), float(p[1])))
	var r: float = float(f.get("r", f.get("r1", f.get("size", 0.0) * 0.5 if f.has("size") else (f.get("len", 0.0) * 0.5 if f.has("len") else 0.0))))
	if f.has("c") and r > 0.0:
		var c := Vector2(float(f.c[0]), float(f.c[1]))
		out.append_array([c - Vector2(r, r), c + Vector2(r, r)])
	return out


func _t(p: Variant) -> Vector2:
	return Vector2(float(p[0]), float(p[1])) * _sc + _off


func _layout() -> void:
	_fit()
	var nodes: Array = view.get("nodes", [])
	var hit_d: float = maxf(32.0, _r * 2.0)
	for i in _buttons.size():
		var c: Vector2 = _t(nodes[i].pos)
		_buttons[i].position = c - Vector2(hit_d * 0.5, hit_d * 0.5)
		_buttons[i].size = Vector2(hit_d, hit_d)
	for n in _attached:
		if int(n) >= 1 and int(n) <= nodes.size():
			var c2: Vector2 = _t(nodes[int(n) - 1].pos)
			(_attached[n] as Control).position = c2 - Vector2(_r, _r)
			(_attached[n] as Control).size = Vector2(_r, _r) * 2.0


static func _board_vignette() -> GradientTexture2D:
	if _vignette_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(0.24, 0.16, 0.09, 0.38))
		g.set_color(1, Color(0.02, 0.01, 0.01, 0.52))
		g.add_point(0.52, Color(0.11, 0.07, 0.04, 0.10))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.width = 128
		gt.height = 128
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.05, 1.05)
		_vignette_tex = gt
	return _vignette_tex


func _draw() -> void:
	if _font == null:
		_font = get_theme_default_font()
	if not thumb:
		var board_r := Rect2(Vector2.ZERO, size)
		draw_rect(board_r, BOARD)
		draw_texture_rect(_board_vignette(), board_r, false)
		draw_rect(board_r.grow(-0.5), Color(GOLD, 0.45 * dim), false, 1.0)
	_label_rects.clear()
	if view.is_empty():
		return
	if thumb:
		_draw_thumb()
		return
	var a: float = dim
	for f in Array(view.get("figure", [])):
		for ln in _figure_lines(f):
			if ln.size() >= 2:
				draw_polyline(ln, Color(GOLD, 0.16 * a), 7.0, true)
				draw_polyline(ln, Color(GOLD, 0.78 * a), 1.6, true)
		if str(f.shape) == "stars":
			var rnd := RandomNumberGenerator.new()
			rnd.seed = 7
			var c := Vector2(float(f.c[0]), float(f.c[1]))
			for i in int(f.n):
				var ang: float = rnd.randf_range(0.0, TAU)
				var rr: float = float(f.r) * sqrt(rnd.randf_range(0.05, 1.0))
				draw_circle(_t([c.x + rr * cos(ang), c.y + rr * sin(ang)]), 1.6, Color(0.94, 0.88, 0.7, 0.85 * a))
	var active_n: int = active_feed_node()
	var hover_n: int = _hovered_node if _hovered_node > 0 else _external_hover_node
	var nodes: Array = view.get("nodes", [])
	var pending_labels: Array = []
	for l in Array(view.get("links", [])):
		var la: int = int(l.get("a", l.get("from", 0)))
		var lb: int = int(l.get("b", l.get("to", 0)))
		if la < 1 or la > nodes.size() or lb < 1 or lb > nodes.size():
			continue
		var pa: Vector2 = _t(nodes[la - 1].pos)
		var pb: Vector2 = _t(nodes[lb - 1].pos)
		var pts: PackedVector2Array = _bez(pa, pb, float(l.get("bend", 0.0)))
		var cut := PackedVector2Array()
		for p in pts:
			if p.distance_to(pa) > _r + 3.0 and p.distance_to(pb) > _r + 7.0:
				cut.append(p)
		if cut.size() < 2:
			continue
		var open: bool = bool(l.get("open", true))
		var is_feed: bool = str(l.kind) == "feed"
		var connected: bool = active_n > 0 and (la == active_n or lb == active_n)
		var col: Color = FEED if is_feed else ADJ
		var stroke_w: float = 2.4 if open else 2.0
		var arrow_w: float = 2.4
		if active_n > 0:
			if connected:
				col.a = (1.0 if open else 0.78) * a
				stroke_w += 0.6
				arrow_w += 0.6
			else:
				col.a = (0.95 if open else 0.45) * 0.38 * a
		else:
			col.a = (0.95 if open else 0.45) * a
		if is_feed and open:
			var glow_a: float = (0.28 if connected else 0.18 * 0.38) if active_n > 0 else 0.18
			draw_polyline(cut, Color(FEED, glow_a * a), 7.5 if connected else 7.0, true)
		elif is_feed and connected:
			draw_polyline(cut, Color(FEED, 0.14 * a), 5.5, true)
		if open:
			draw_polyline(cut, col, stroke_w, true)
		else:
			_dashed(cut, col, stroke_w)
		if is_feed:
			var e: Vector2 = cut[cut.size() - 1]
			var d: Vector2 = (e - cut[cut.size() - 2]).normalized()
			for da in [2.6, -2.6]:
				draw_line(e, e + d.rotated(da) * (10.5 if connected else 10.0), col, arrow_w, true)
			if labels and connected:
				pending_labels.append({
					"cut": cut,
					"pa": pa,
					"pb": pb,
					"seconds": float(l.seconds),
					"unlock": int(l.unlock),
					"open": open,
				})
	var node_circles: Array = []   # [center, padded_radius] for feed-label collision avoidance
	for nd in nodes:
		var c: Vector2 = _t(nd.pos)
		var collar: float = clampf(_r * 0.15, 2.5, 4.0)
		node_circles.append([c, _r + collar + 3.0])
		var open: bool = bool(nd.open)
		var is_pb: bool = bool(nd.get("is_phu_bao", false))
		var is_tal: bool = is_pb or bool(nd.get("is_talisman", false))
		var tal_empty: bool = is_tal and (bool(nd.get("unarmed", false)) or bool(nd.get("exhausted", false)))
		var pol: Color = BRONZE if is_tal else POL.get(str(nd.polarity), GOLD)
		var bezel_col: Color = Color(BRONZE.r, BRONZE.g, BRONZE.b, (0.35 if tal_empty else 0.85) * a) if is_tal else (Color(BEZEL_OPEN, a) if open else Color(BEZEL_CLOSED, 0.90 * a))
		if int(nd.n) == selected:
			draw_arc(c, _r + collar + 3.5, 0.0, TAU, 48, Color(SELECT_HALO_GLOW, 0.45 * a), 6.0, true)
		elif int(nd.n) == hover_n:
			draw_arc(c, _r + collar + 3.2, 0.0, TAU, 48, Color(FEED, 0.32 * a), 5.5, true)
		draw_circle(c, _r + collar, Color(COLLAR_OBSIDIAN, a))
		draw_arc(c, _r + collar, 0.0, TAU, 44, bezel_col, 1.8, true)
		draw_circle(c, _r, Color(0.08, 0.06, 0.05, a) if tal_empty else Color(COLLAR_OBSIDIAN, a))
		if int(nd.n) == selected:
			draw_arc(c, _r + collar + 1.4, 0.0, TAU, 48, Color(BOARD, a), 1.5, true)
			draw_arc(c, _r + collar + 3.0, 0.0, TAU, 48, Color(SELECT_HALO_RING, a), 3.0, true)
			for k_tick in 4:
				var ang_t: float = PI * 0.5 * float(k_tick)
				var dir_t := Vector2(cos(ang_t), sin(ang_t))
				draw_line(c + dir_t * (_r + collar + 1.5), c + dir_t * (_r + collar + 5.5), Color(SELECT_HALO_RING, a), 2.2, true)
		elif int(nd.n) == hover_n:
			draw_arc(c, _r + collar + 1.8, 0.0, TAU, 48, Color(0.84, 0.95, 1.0, 0.85 * a), 2.0, true)
		var tex: Texture2D = Illustrated.tex(str(nd.get("icon", ""))) if str(nd.get("icon", "")) != "" else null
		if open and draw_icons:
			if tex != null:
				draw_circle_icon(self, tex, c, maxf(1.0, _r - 1.5), Color(1, 1, 1, (0.35 if tal_empty else 1.0) * a))
			elif is_pb:
				# Interior-only monochrome imperial-seal banner + embossed crest (zero border protrusion, zero cinnabar)
				var bw: float = maxf(8.0, _r * 0.88)
				var bh: float = maxf(10.0, _r * 1.15)
				var br := Rect2(c - Vector2(bw * 0.5, bh * 0.5), Vector2(bw, bh))
				var pb_a: float = (0.38 if tal_empty else 0.92) * a
				draw_rect(br, Color(PB_BANNER.r, PB_BANNER.g, PB_BANNER.b, pb_a))
				draw_rect(br.grow(-2.0), Color(PB_CREST.r, PB_CREST.g, PB_CREST.b, pb_a), false, 1.5)
				draw_circle(c, maxf(2.5, _r * 0.24), Color(PB_CREST.r, PB_CREST.g, PB_CREST.b, pb_a))
		if open and not tal_empty:
			draw_arc(c, _r, 0.0, TAU, 40, Color(pol, a), 2.6 if _r < 24.0 else 3.0, true)
		else:
			var dash_col: Color = Color(BRONZE.r, BRONZE.g, BRONZE.b, 0.48 * a) if tal_empty else Color(0.6, 0.56, 0.5, a)
			for k in 12:
				draw_arc(c, _r, TAU * k / 12.0, TAU * (k + 0.55) / 12.0, 4, dash_col, 2.2, true)
		var badge_txt: String = str(nd.get("badge", ""))
		if badge_txt != "" and open and draw_icons:
			var bfs: int = 11
			var bts: Vector2 = _font.get_string_size(badge_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, bfs)
			var bpw: float = minf(_r * 1.45, bts.x + 5.0)
			var bph: float = 14.0
			var bpr := Rect2(Vector2(c.x + _r - bpw, c.y + _r - bph), Vector2(bpw, bph))
			draw_rect(bpr, Color(PLATE_BG.r, PLATE_BG.g, PLATE_BG.b, PLATE_BG.a * a))
			draw_rect(bpr, Color(PLATE_EDGE.r, PLATE_EDGE.g, PLATE_EDGE.b, a), false, 1.0)
			var bty: float = bpr.position.y + (bph + _font.get_ascent(bfs) - _font.get_descent(bfs)) * 0.5
			draw_string(_font, Vector2(bpr.position.x + 2.5, bty), badge_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, bfs, Color(PLATE_TEXT.r, PLATE_TEXT.g, PLATE_TEXT.b, (0.60 if tal_empty else 1.0) * a))
		if str(nd.polarity) != "":   # a plain slot (the Plain Row) has no polarity badge; pip draws on _pip_overlay
			var pip_r: float = clampf(_r * 0.34, 6.5, 8.5)
			var bp: Vector2 = c + Vector2(_r * 0.74, -_r * 0.74)
			node_circles.append([bp, pip_r + 3.0])
	_draw_feed_labels(pending_labels, node_circles, nodes, a)


## Top-most overlay: polarity pips (+, −, ?), closed-node L<n> lock labels, and double focus rings for focused
## empty/closed nodes, rendered strictly above attached FightSlots so circular slot art never slices the pips.
func _draw_pip_overlay() -> void:
	if thumb or view.is_empty():
		return
	if _font == null:
		_font = get_theme_default_font()
	var a: float = dim
	var collar: float = clampf(_r * 0.15, 2.5, 4.0)
	for nd in Array(view.get("nodes", [])):
		var c: Vector2 = _t(nd.pos)
		var open: bool = bool(nd.open)
		var is_pb: bool = bool(nd.get("is_phu_bao", false))
		var is_tal: bool = is_pb or bool(nd.get("is_talisman", false))
		var pol: Color = BRONZE if is_tal else POL.get(str(nd.polarity), GOLD)
		var btn: Button = node_button(int(nd.n))
		if btn != null and btn.has_focus():
			_pip_overlay.draw_arc(c, _r + collar + 7.5, 0.0, TAU, 48, Color(FOCUS_RING_OUTER, a), 2.0, true)
			_pip_overlay.draw_arc(c, _r + collar + 5.8, 0.0, TAU, 48, Color(FOCUS_RING_INNER, a), 1.5, true)
		if str(nd.polarity) != "":
			var pip_r: float = clampf(_r * 0.34, 6.5, 8.5)
			var pip_fs: int = 12 if _r < 23.0 else 14
			var bp: Vector2 = c + Vector2(_r * 0.74, -_r * 0.74)
			_pip_overlay.draw_circle(bp, pip_r + 1.0, Color(COLLAR_OBSIDIAN, 0.90 * a))
			_pip_overlay.draw_circle(bp, pip_r, Color(pol, a) if open else Color(PIP_CLOSED_BG, a))
			var mark: String = {"+": "+", "-": "−", "?": "?"}.get(str(nd.polarity), "")
			if mark != "" and _font != null:
				var ms: Vector2 = _font.get_string_size(mark, HORIZONTAL_ALIGNMENT_LEFT, -1, pip_fs)
				var my: float = bp.y + (_font.get_ascent(pip_fs) - _font.get_descent(pip_fs)) * 0.5
				_pip_overlay.draw_string(_font, Vector2(bp.x - ms.x * 0.5, my), mark, HORIZONTAL_ALIGNMENT_LEFT, -1, pip_fs, Color(PIP_INK, a))
		if not open and labels and _font != null:
			var lock_fs: int = 12 if _r < 22.0 else 14
			var ltxt: String = "L%d" % int(nd.unlock)
			var ls: Vector2 = _font.get_string_size(ltxt, HORIZONTAL_ALIGNMENT_LEFT, -1, lock_fs)
			var ly: float = c.y + (_font.get_ascent(lock_fs) - _font.get_descent(lock_fs)) * 0.5
			_pip_overlay.draw_string(_font, Vector2(c.x - ls.x * 0.5, ly), ltxt, HORIZONTAL_ALIGNMENT_LEFT, -1, lock_fs, Color(0.9, 0.84, 0.66, a))
	if preset_badge_text != "" and _font != null:
		var bfs: int = 12
		var ts: Vector2 = _font.get_string_size(preset_badge_text, HORIZONTAL_ALIGNMENT_LEFT, -1, bfs)
		var rect := Rect2(Vector2(8.0, 8.0), Vector2(minf(size.x - 16.0, ts.x + 14.0), 22.0))
		_pip_overlay.draw_rect(rect, Color(PLATE_BG.r, PLATE_BG.g, PLATE_BG.b, 0.92 * a), true)
		_pip_overlay.draw_rect(rect, Color(BEZEL_OPEN.r, BEZEL_OPEN.g, BEZEL_OPEN.b, 0.90 * a), false, 1.0)
		var ty: float = rect.position.y + (rect.size.y + _font.get_ascent(bfs) - _font.get_descent(bfs)) * 0.5
		_pip_overlay.draw_string(_font, Vector2(rect.position.x + 7.0, ty), preset_badge_text, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 14.0, bfs, Color(PLATE_TEXT.r, PLATE_TEXT.g, PLATE_TEXT.b, a))


# Samples a polyline at normalized arc-length fraction [param t] in [0..1], returning {pos, tang, nrm}.
static func _sample_curve(pts: PackedVector2Array, t: float, fallback_dir: Vector2) -> Dictionary:
	var n: int = pts.size()
	if n == 0:
		var fd: Vector2 = fallback_dir.normalized() if fallback_dir.length_squared() > 0.001 else Vector2.RIGHT
		return {"pos": Vector2.ZERO, "tang": fd, "nrm": Vector2(-fd.y, fd.x)}
	if n == 1:
		var fd2: Vector2 = fallback_dir.normalized() if fallback_dir.length_squared() > 0.001 else Vector2.RIGHT
		return {"pos": pts[0], "tang": fd2, "nrm": Vector2(-fd2.y, fd2.x)}
	var cum: PackedFloat32Array = PackedFloat32Array()
	cum.resize(n)
	cum[0] = 0.0
	for i in range(1, n):
		cum[i] = cum[i - 1] + pts[i - 1].distance_to(pts[i])
	var total: float = cum[n - 1]
	if total <= 0.001:
		var fd3: Vector2 = fallback_dir.normalized() if fallback_dir.length_squared() > 0.001 else Vector2.RIGHT
		return {"pos": pts[0], "tang": fd3, "nrm": Vector2(-fd3.y, fd3.x)}
	var target: float = clampf(t, 0.0, 1.0) * total
	for i in range(1, n):
		if cum[i] >= target or i == n - 1:
			var seg_len: float = maxf(0.001, cum[i] - cum[i - 1])
			var frac: float = clampf((target - cum[i - 1]) / seg_len, 0.0, 1.0)
			var pos: Vector2 = pts[i - 1].lerp(pts[i], frac)
			var tang: Vector2 = (pts[i] - pts[i - 1]).normalized()
			if tang.length_squared() < 0.01:
				tang = fallback_dir.normalized() if fallback_dir.length_squared() > 0.001 else Vector2.RIGHT
			return {"pos": pos, "tang": tang, "nrm": Vector2(-tang.y, tang.x)}
	var fd4: Vector2 = fallback_dir.normalized() if fallback_dir.length_squared() > 0.001 else Vector2.RIGHT
	return {"pos": pts[n - 1], "tang": fd4, "nrm": Vector2(-fd4.y, fd4.x)}


static func _rect_hits_nodes(cand: Rect2, node_circles: Array) -> bool:
	for nc in node_circles:
		var nc_c: Vector2 = nc[0]
		var nc_r: float = float(nc[1])
		var closest := Vector2(clampf(nc_c.x, cand.position.x, cand.end.x), clampf(nc_c.y, cand.position.y, cand.end.y))
		if closest.distance_to(nc_c) < nc_r:
			return true
	return false


static func _rect_hits_pills(cand: Rect2, placed: Array[Rect2]) -> bool:
	var padded: Rect2 = cand.grow(2.0)
	for prev in placed:
		if padded.intersects(prev):
			return true
	return false


# Places each feed label along its link curve with strict zero-overlap avoidance against every node circle and
# previously placed pill. Open links claim priority spots first (biased radially outward); closed inner links try
# full then compact text and skip drawing on-canvas if no collision-free spot exists.
func _draw_feed_labels(pending: Array, node_circles: Array, nodes: Array, a: float) -> void:
	if pending.is_empty():
		return
	var fs: int = 12 if _r < 24.0 else 13
	var bounds := Rect2(Vector2(4.0, 4.0), Vector2(maxf(8.0, size.x - 8.0), maxf(8.0, size.y - 8.0)))
	var centroid := Vector2.ZERO
	if not nodes.is_empty():
		for nd in nodes:
			centroid += _t(nd.pos)
		centroid /= float(nodes.size())
	else:
		centroid = size * 0.5
	var ordered: Array = []
	for item in pending:
		if bool(item.open):
			ordered.append(item)
	for item in pending:
		if not bool(item.open):
			ordered.append(item)
	const T_CANDS: Array[float] = [0.50, 0.36, 0.64, 0.30, 0.70, 0.22, 0.78]
	for item in ordered:
		var cut: PackedVector2Array = item.cut
		var pa: Vector2 = item.pa
		var pb: Vector2 = item.pb
		var open: bool = bool(item.open)
		var cut_len: float = cut[0].distance_to(cut[cut.size() - 1])
		var tight: bool = cut_len < 64.0 or _r < 28.0
		var text_cands: Array[String] = []
		if open:
			text_cands.append("%.1fs" % float(item.seconds))
		else:
			if not tight:
				text_cands.append("%.1fs L%d" % [float(item.seconds), int(item.unlock)])
			text_cands.append("L%d" % int(item.unlock))
		var placed_ok: bool = false
		var chosen_rect := Rect2()
		var chosen_txt: String = ""
		for txt in text_cands:
			var ts: Vector2 = _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var box_sz := Vector2(ts.x + 8.0, float(fs) + 5.0)
			var best_cost: float = INF
			var best_rect := Rect2()
			var found_clean: bool = false
			for t in T_CANDS:
				var sp: Dictionary = _sample_curve(cut, t, pb - pa)
				var pos: Vector2 = sp.pos
				var nrm: Vector2 = sp.nrm
				var outward: float = 1.0 if nrm.dot(pos - centroid) >= 0.0 else -1.0
				var offs: Array = [outward * 14.0, outward * 20.0, outward * 10.0, outward * 26.0, 0.0, -outward * 14.0, -outward * 20.0, outward * 32.0, -outward * 10.0, -outward * 26.0] if open \
					else [0.0, outward * 10.0, -outward * 10.0, outward * 16.0, -outward * 16.0, outward * 22.0, -outward * 22.0]
				for raw_off in offs:
					var off: float = float(raw_off)
					var desired_c: Vector2 = pos + nrm * off
					var cand := Rect2(desired_c - box_sz * 0.5, box_sz)
					if not bounds.encloses(cand):
						var clamped_pos := Vector2(
							clampf(cand.position.x, bounds.position.x, maxf(bounds.position.x, bounds.end.x - cand.size.x)),
							clampf(cand.position.y, bounds.position.y, maxf(bounds.position.y, bounds.end.y - cand.size.y))
						)
						if clamped_pos.distance_to(cand.position) > 12.0:
							continue
						cand.position = clamped_pos
					if not bounds.encloses(cand):
						continue
					if _rect_hits_nodes(cand, node_circles):
						continue
					if _rect_hits_pills(cand, _label_rects):
						continue
					var inward_pen: float = 0.0 if (off * outward >= 0.0) else 6.0
					var cost: float = absf(t - 0.50) * 30.0 + absf(off) * 0.35 + inward_pen
					if cost < best_cost:
						best_cost = cost
						best_rect = cand
						found_clean = true
			if found_clean:
				placed_ok = true
				chosen_rect = best_rect
				chosen_txt = txt
				break
		if not placed_ok:
			continue
		_label_rects.append(chosen_rect)
		var plate_bg := Color(FEED_PLATE_BG, 0.92 * a)
		var plate_edge := Color(FEED, (0.55 if open else 0.50) * a)
		draw_rect(chosen_rect, plate_bg)
		draw_rect(chosen_rect, plate_edge, false, 1.0)
		var ty: float = chosen_rect.position.y + (chosen_rect.size.y + _font.get_ascent(fs) - _font.get_descent(fs)) * 0.5
		draw_string(_font, Vector2(chosen_rect.position.x + 4.0, ty), chosen_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			Color(0.84, 0.95, 1.0, (0.98 if open else 0.84) * a))


# A thumbnail: the figure and links in thin gold, the nodes as dots.
func _draw_thumb() -> void:
	for f in Array(view.get("figure", [])):
		for ln in _figure_lines(f):
			if ln.size() >= 2:
				draw_polyline(ln, Color(GOLD, 0.55 * dim), 1.0, true)
	var nodes: Array = view.get("nodes", [])
	for l in Array(view.get("links", [])):
		draw_polyline(_bez(_t(nodes[int(l.a) - 1].pos), _t(nodes[int(l.b) - 1].pos), float(l.get("bend", 0.0)), 10), Color(GOLD, 0.8 * dim), 1.2, true)
	for nd in nodes:
		draw_circle(_t(nd.pos), 3.0 if bool(nd.get("open", true)) else 2.0, Color(GOLD, (1.0 if bool(nd.get("open", true)) else 0.45) * dim))


func _bez(a: Vector2, b: Vector2, bend: float, n: int = 24) -> PackedVector2Array:
	var m: Vector2 = (a + b) * 0.5
	var d: Vector2 = b - a
	var ctl: Vector2 = m + Vector2(-d.y, d.x) * bend * 0.5
	var out := PackedVector2Array()
	for i in n + 1:
		var t: float = float(i) / n
		out.append(a * (1 - t) * (1 - t) + ctl * 2.0 * (1 - t) * t + b * t * t)
	return out


func _dashed(pts: PackedVector2Array, col: Color, w: float) -> void:
	var acc: float = 0.0
	var on: bool = true
	for i in range(1, pts.size()):
		if on:
			draw_line(pts[i - 1], pts[i], col, w, true)
		acc += pts[i - 1].distance_to(pts[i])
		if acc > (7.0 if on else 6.0):
			acc = 0.0
			on = not on


func _node_words(nd: Dictionary) -> String:
	var extra: String = ""
	if bool(nd.get("unarmed", false)):
		extra = ", " + _tr("ui.formation.unarmed")
	elif bool(nd.get("exhausted", false)):
		extra = ", " + _tr("ui.formation.exhausted")
	return "%s %d, %s, %s%s%s" % [_tr("ui.formation.node_2"), int(nd.n), {"+": _tr("ui.formation.benefit"), "-": _tr("ui.formation.drawback"), "?": _tr("ui.formation.condition")}.get(str(nd.polarity), ""),
		str(nd.words), (", " + _tr("ui.formation.holds", {"p0": str(nd.art_name)})) if str(nd.get("art_name", "")) != "" else (", " + _tr("ui.formation.empty") if bool(nd.open) else ", " + _tr("ui.formation.opens_at_level", {"p0": int(nd.unlock)})), extra]


# --- the figure vocabulary (crafting_diagrams.json "figure"; the same shapes as tools/design/render_diagram_draft_v2.py)

func _arcpts(c: Vector2, r: float, a0: float, a1: float, step: float = 4.0, ry: float = -1.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	var a: float = a0
	var yr: float = r if ry < 0.0 else ry
	while a <= a1 + 0.01:
		out.append(_t([c.x + r * cos(deg_to_rad(a)), c.y + yr * sin(deg_to_rad(a))]))
		a += step
	return out


func _seg(a: Array, b: Array) -> PackedVector2Array:
	return PackedVector2Array([_t(a), _t(b)])


func _figure_lines(f: Dictionary) -> Array:
	var L: Array = []
	var c := Vector2(float(f.get("c", [0, 0])[0]), float(f.get("c", [0, 0])[1]))
	match str(f.shape):
		"circle":
			L.append(_arcpts(c, float(f.r), 0, 360))
		"arc":
			L.append(_arcpts(c, float(f.r), float(f.a0), float(f.a1)))
		"poly", "chevron":
			var pts := PackedVector2Array()
			for p in Array(f.points):
				pts.append(_t(p))
			if bool(f.get("closed", false)) and pts.size() > 0:
				pts.append(pts[0])
			L.append(pts)
		"wave":
			var a := Vector2(float(f.from[0]), float(f.from[1]))
			var b := Vector2(float(f.to[0]), float(f.to[1]))
			var u: Vector2 = (b - a).normalized()
			var nrm := Vector2(-u.y, u.x)
			var pts2 := PackedVector2Array()
			for i in 81:
				var t: float = i / 80.0
				var p: Vector2 = a + (b - a) * t + nrm * float(f.amp) * sin(t * float(f.waves) * TAU)
				pts2.append(_t([p.x, p.y]))
			L.append(pts2)
		"spiral":
			var pts3 := PackedVector2Array()
			for i in 161:
				var t: float = i / 160.0
				var r: float = float(f.r0) + (float(f.r1) - float(f.r0)) * t
				pts3.append(_t([c.x + r * cos(t * float(f.turns) * TAU), c.y + r * sin(t * float(f.turns) * TAU)]))
			L.append(pts3)
		"taiji":
			var r: float = float(f.r)
			L.append(_arcpts(c, r, 0, 360))
			var s := PackedVector2Array()
			for k in range(90, -91, -4):
				s.append(_t([c.x + r / 2 * cos(deg_to_rad(k)), c.y - r / 2 + r / 2 * sin(deg_to_rad(k))]))
			for k in range(270, 89, -4):
				s.append(_t([c.x + r / 2 * cos(deg_to_rad(k)), c.y + r / 2 + r / 2 * sin(deg_to_rad(k))]))
			L.append(s)
		"star":
			var n: int = int(f.n)
			var pts4 := PackedVector2Array()
			for i in n + 1:
				var ang: float = deg_to_rad(-90.0 + 360.0 * ((i * int(f.step)) % n) / n)
				pts4.append(_t([c.x + float(f.r) * cos(ang), c.y + float(f.r) * sin(ang)]))
			L.append(pts4)
		"rays":
			var a0: float = deg_to_rad(float(f.get("a0", 0)))
			var a1: float = deg_to_rad(float(f.get("a1", 360)))
			var full: bool = float(f.get("a1", 360)) - float(f.get("a0", 0)) >= 360.0
			for i in int(f.n):
				var ang: float = a0 + (a1 - a0) * i / (float(f.n) if full else maxf(float(f.n) - 1.0, 1.0))
				L.append(_seg([c.x + float(f.r0) * cos(ang), c.y + float(f.r0) * sin(ang)], [c.x + float(f.r1) * cos(ang), c.y + float(f.r1) * sin(ang)]))
		"trigrams":
			for i in 8:
				var ang: float = -PI / 2 + TAU * i / 8.0
				var px: float = c.x + float(f.r) * cos(ang)
				var py: float = c.y + float(f.r) * sin(ang)
				var tx: float = -sin(ang)
				var ty: float = cos(ang)
				for row in 3:
					var off: float = (row - 1) * 0.07
					var bx: float = px + cos(ang) * off
					var by: float = py + sin(ang) * off
					if (i >> row) & 1:
						for sg in [-1.0, 1.0]:
							L.append(_seg([bx + tx * 0.04 * sg, by + ty * 0.04 * sg], [bx + tx * 0.14 * sg, by + ty * 0.14 * sg]))
					else:
						L.append(_seg([bx - tx * 0.14, by - ty * 0.14], [bx + tx * 0.14, by + ty * 0.14]))
		"petals":
			var n2: int = int(f.n)
			for i in n2:
				var ang: float = -PI / 2 + TAU * i / n2
				var pts5 := PackedVector2Array()
				for k in range(0, 361, 6):
					var tt: float = deg_to_rad(k % 181 if k <= 180 else 360 - k)
					var side: float = float(f.w) * sin(tt) * (1.0 - absf(cos(tt))) * 0.9 * (1.0 if k <= 180 else -1.0)
					var q := Vector2(float(f.r) * sin(tt), side).rotated(ang)
					pts5.append(_t([c.x + q.x, c.y + q.y]))
				L.append(pts5)
		"wheel":
			L.append(_arcpts(c, float(f.r), 0, 360))
			L.append(_arcpts(c, float(f.r) * 0.25, 0, 360, 10))
			for i in int(f.n):
				var ang: float = TAU * i / float(f.n)
				L.append(_seg([c.x + float(f.r) * 0.25 * cos(ang), c.y + float(f.r) * 0.25 * sin(ang)], [c.x + float(f.r) * cos(ang), c.y + float(f.r) * sin(ang)]))
		"sword":
			var a := Vector2(float(f.from[0]), float(f.from[1]))
			var b := Vector2(float(f.to[0]), float(f.to[1]))
			var u: Vector2 = (b - a).normalized()
			var nn := Vector2(-u.y, u.x)
			var w: float = float(f.w)
			var hilt: Vector2 = a + (b - a) * 0.18
			for seg in [[hilt + nn * w, b - u * w * 2 + nn * w * 0.6], [b - u * w * 2 + nn * w * 0.6, b], [b, b - u * w * 2 - nn * w * 0.6],
					[b - u * w * 2 - nn * w * 0.6, hilt - nn * w], [hilt + nn * w * 2.6, hilt - nn * w * 2.6], [a, hilt]]:
				L.append(_seg([seg[0].x, seg[0].y], [seg[1].x, seg[1].y]))
		"branch":
			var a := Vector2(float(f.from[0]), float(f.from[1]))
			var b := Vector2(float(f.to[0]), float(f.to[1]))
			var stem := PackedVector2Array()
			var raw: Array = []
			for i in 41:
				var t: float = i / 40.0
				var p := Vector2(a.x + (b.x - a.x) * t + 0.15 * sin(t * 6.0), a.y + (b.y - a.y) * t)
				raw.append(p)
				stem.append(_t([p.x, p.y]))
			L.append(stem)
			for k in int(f.leaves):
				var q: Vector2 = raw[int((k + 1) * 40 / (int(f.leaves) + 1))]
				var sg: float = 1.0 if k % 2 else -1.0
				L.append(PackedVector2Array([_t([q.x, q.y]), _t([q.x + sg * 0.45, q.y - 0.15]), _t([q.x + sg * 0.2, q.y - 0.3]), _t([q.x, q.y])]))
		"zigzag":
			var a := Vector2(float(f.from[0]), float(f.from[1]))
			var b := Vector2(float(f.to[0]), float(f.to[1]))
			var nn2 := Vector2(-(b - a).normalized().y, (b - a).normalized().x)
			var pts6 := PackedVector2Array()
			for i in int(f.n) + 1:
				var k: float = 0.0 if i == 0 or i == int(f.n) else (1.0 if i % 2 else -1.0)
				var p: Vector2 = a + (b - a) * (float(i) / float(f.n)) + nn2 * float(f.amp) * k
				pts6.append(_t([p.x, p.y]))
			L.append(pts6)
		"mountains":
			var a := Vector2(float(f.from[0]), float(f.from[1]))
			var b := Vector2(float(f.to[0]), float(f.to[1]))
			var pts7 := PackedVector2Array()
			for i in int(f.n):
				var x0: float = a.x + (b.x - a.x) * i / float(f.n)
				var x1: float = a.x + (b.x - a.x) * (i + 1) / float(f.n)
				pts7.append(_t([x0, a.y]))
				pts7.append(_t([(x0 + x1) / 2, a.y - float(f.h) * (0.8 + 0.2 * (i % 2))]))
			pts7.append(_t([b.x, b.y]))
			L.append(pts7)
			L.append(_seg([a.x, a.y], [b.x, b.y]))
		"gates":
			for k in 4:
				var ang: float = PI / 2 * k
				var g := Vector2(c.x + float(f.r) * cos(ang), c.y + float(f.r) * sin(ang))
				var tv := Vector2(-sin(ang), cos(ang))
				var o := Vector2(cos(ang), sin(ang)) * 0.25
				L.append(PackedVector2Array([_t([g.x + tv.x * 0.28 + o.x, g.y + tv.y * 0.28 + o.y]), _t([g.x + tv.x * 0.28, g.y + tv.y * 0.28]),
					_t([g.x - tv.x * 0.28, g.y - tv.y * 0.28]), _t([g.x - tv.x * 0.28 + o.x, g.y - tv.y * 0.28 + o.y])]))
		"strings":
			var a := Vector2(float(f.from[0]), float(f.from[1]))
			var b := Vector2(float(f.to[0]), float(f.to[1]))
			for i in int(f.n):
				if bool(f.get("horizontal", false)):
					L.append(_seg([a.x, a.y + float(f.gap) * i], [b.x, b.y + float(f.gap) * i]))
				else:
					L.append(_seg([a.x + float(f.gap) * i, a.y], [b.x + float(f.gap) * i, b.y]))
		"flame":
			for sc2 in [1.0, 0.6]:
				var pts8 := PackedVector2Array()
				for k in range(-180, 181, 8):
					var tt: float = deg_to_rad(k)
					var r: float = float(f.r) * sc2
					pts8.append(_t([c.x + r * sin(tt) * (0.6 + 0.4 * cos(tt)), c.y - r * 1.4 * (0.5 - 0.5 * cos(tt)) + r * 0.5]))
				L.append(pts8)
		"crystal":
			for i in 6:
				var ang: float = TAU * i / 6.0 - PI / 2
				var e := Vector2(c.x + float(f.r) * cos(ang), c.y + float(f.r) * sin(ang))
				L.append(_seg([c.x, c.y], [e.x, e.y]))
				for fr in [0.45, 0.7]:
					var m := Vector2(c.x + float(f.r) * fr * cos(ang), c.y + float(f.r) * fr * sin(ang))
					for da in [0.5, -0.5]:
						L.append(_seg([m.x, m.y], [m.x + 0.25 * float(f.r) * cos(ang + da), m.y + 0.25 * float(f.r) * sin(ang + da)]))
		"net":
			for k in range(1, int(f.rings) + 1):
				L.append(_arcpts(c, float(f.r) * k / float(f.rings), 0, 360, 5))
			for i in int(f.spokes):
				var ang: float = TAU * i / float(f.spokes)
				L.append(_seg([c.x, c.y], [c.x + float(f.r) * cos(ang), c.y + float(f.r) * sin(ang)]))
		"cloud":
			for e in [[-0.5, 0.1, 0.45], [0.0, -0.2, 0.55], [0.5, 0.1, 0.45]]:
				var pts9 := PackedVector2Array()
				for k in range(0, 541, 10):
					var rr: float = float(e[2]) * float(f.r) * (1.0 - k / 900.0)
					pts9.append(_t([c.x + float(e[0]) * float(f.r) + rr * cos(deg_to_rad(k)), c.y + float(e[1]) * float(f.r) + rr * sin(deg_to_rad(k))]))
				L.append(pts9)
		"bell":
			var r: float = float(f.r)
			var prof := [[-0.25, -1.0], [-0.35, -0.6], [-0.45, 0.2], [-0.75, 0.75], [0.75, 0.75], [0.45, 0.2], [0.35, -0.6], [0.25, -1.0], [-0.25, -1.0]]
			var pts10 := PackedVector2Array()
			for q in prof:
				pts10.append(_t([c.x + q[0] * r, c.y + q[1] * r]))
			L.append(pts10)
			L.append(_seg([c.x - 0.6 * r, c.y + 0.5 * r], [c.x + 0.6 * r, c.y + 0.5 * r]))
			L.append(_arcpts(Vector2(c.x, c.y - 1.12 * r), 0.12 * r, 0, 360, 20))
		"crescent":
			var r: float = float(f.r)
			var pts11 := _arcpts(c, r, 60, 300, 5)
			var a2: float = 285.0
			while a2 >= 75.0:
				pts11.append(_t([c.x + 0.45 * r + r * 0.8 * cos(deg_to_rad(a2)), c.y + r * 0.8 * sin(deg_to_rad(a2))]))
				a2 -= 5.0
			L.append(pts11)
		"grid":
			var h: float = float(f.size) / 2.0
			for i in int(f.n) + 1:
				var v: float = -h + float(f.size) * i / float(f.n)
				L.append(_seg([c.x + v, c.y - h], [c.x + v, c.y + h]))
				L.append(_seg([c.x - h, c.y + v], [c.x + h, c.y + v]))
		"band":
			var a := Vector2(float(f.from[0]), float(f.from[1]))
			var b := Vector2(float(f.to[0]), float(f.to[1]))
			for off in [-float(f.w) / 2.0, float(f.w) / 2.0]:
				var pts12 := PackedVector2Array()
				for i in 41:
					var t: float = i / 40.0
					pts12.append(_t([a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t + float(f.sag) * 4.0 * t * (1.0 - t) + off]))
				L.append(pts12)
		"vajra":
			var ln: float = float(f.len)
			L.append(_seg([c.x, c.y - 0.15], [c.x, c.y + 0.15]))
			for sg in [-1.0, 1.0]:
				for dx in [-0.35, 0.0, 0.35]:
					L.append(PackedVector2Array([_t([c.x + dx * 0.4, c.y + sg * 0.2]), _t([c.x + dx, c.y + sg * ln * 0.3]), _t([c.x, c.y + sg * ln / 2.0])]))
			L.append(_arcpts(c, 0.25, 0, 360, 15))
		"lanterns":
			var a := Vector2(float(f.from[0]), float(f.from[1]))
			var b := Vector2(float(f.to[0]), float(f.to[1]))
			var pts13 := PackedVector2Array()
			for i in 31:
				var t: float = i / 30.0
				pts13.append(_t([a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t + 0.25 * sin(t * PI)]))
			L.append(pts13)
			for i in int(f.n):
				var t: float = (i + 0.5) / float(f.n)
				var x: float = a.x + (b.x - a.x) * t
				var y: float = a.y + (b.y - a.y) * t + 0.25 * sin(t * PI)
				L.append(_seg([x, y], [x, y + 0.15]))
				L.append(_arcpts(Vector2(x, y + 0.3), 0.12, 0, 360, 20, 0.16))
		"drill":
			var a := Vector2(float(f.from[0]), float(f.from[1]))
			var b := Vector2(float(f.to[0]), float(f.to[1]))
			var w: float = float(f.w)
			L.append(PackedVector2Array([_t([a.x, a.y - w / 2]), _t([b.x, b.y]), _t([a.x, a.y + w / 2]), _t([a.x, a.y - w / 2])]))
			var pts14 := PackedVector2Array()
			for i in 81:
				var t: float = i / 80.0
				pts14.append(_t([a.x + (b.x - a.x) * t, a.y + (w / 2) * (1 - t) * sin(t * float(f.turns) * TAU)]))
			L.append(pts14)
		"wings":
			for sg in [-1.0, 1.0]:
				for k in 3:
					var fr: float = [1.0, 0.75, 0.5][k]
					var pts15 := PackedVector2Array()
					for i in 25:
						var t: float = i / 24.0
						pts15.append(_t([c.x + sg * float(f.r) * fr * t, c.y - float(f.r) * 0.5 * fr * sin(t * PI) + 0.1 * k]))
					L.append(pts15)
		"cauldron":
			var r: float = float(f.r)
			L.append(_arcpts(c, r, 0, 180, 5, r * 0.75))
			L.append(_seg([c.x - r * 1.05, c.y], [c.x + r * 1.05, c.y]))
			for dx in [-0.6, 0.0, 0.6]:
				L.append(_seg([c.x + dx * r, c.y + r * 0.65], [c.x + dx * r * 1.15, c.y + r * 1.15]))
			for sg in [-1.0, 1.0]:
				L.append(PackedVector2Array([_t([c.x + sg * r * 0.6, c.y]), _t([c.x + sg * r * 0.65, c.y - 0.35 * r]), _t([c.x + sg * r * 0.4, c.y - 0.35 * r])]))
		"swirl":
			for k in int(f.arms):
				var ph: float = TAU * k / float(f.arms)
				var pts16 := PackedVector2Array()
				for i in 61:
					var t: float = i / 60.0
					pts16.append(_t([c.x + float(f.r) * t * cos(ph + t * 4.0), c.y + float(f.r) * t * sin(ph + t * 4.0)]))
				L.append(pts16)
	return L
