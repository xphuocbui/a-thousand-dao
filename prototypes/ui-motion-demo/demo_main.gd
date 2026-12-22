extends Control
## PROTOTYPE - NOT FOR PRODUCTION.
## UI motion review demo: LEFT = the game's current motion (values copied from src/ui), RIGHT = the suggestion.
## Every case plays at real speed, then (if it has one) again in slow motion. Recorded with Godot Movie Maker
## (see README.md). Prints "CASE <id> <first_frame> <end_frame>" so the recording can be cut per case.

const Motion := preload("res://motion.gd")
const Plot := preload("res://plot.gd")

const PANE_W := 580.0
const STAGE_SIZE := Vector2(560, 322)
const HOLD_SEC := 0.6

const C_BG := Color("#1b1510")
const C_PANE := Color("#271e17")
const C_PANE_EDGE := Color("#5a4632")
const C_STAGE := Color("#3b3128")
const C_WOOD := Color("#4a3023")
const C_WOOD_DARK := Color("#35231a")
const C_BRASS := Color("#c9a45a")
const C_BONE := Color("#efe3c8")
const C_INK := Color("#cdb894")
const C_BEFORE := Color("#e88a6f")
const C_AFTER := Color("#8fcb92")
const C_BAD := Color("#ff7a6b")
const C_GOOD := Color("#9be09e")

# Tooltip rules copied from assets/data/ui_hud.json "tooltips" and tooltip_chain.gd.
const TT_DELAY := 0.3
const TT_GRACE := 0.3
## Suggested: a tooltip opened or closed less than this long ago makes the next one open at once.
const TT_WARM := 0.5
const TT_NAMES := ["Sword Qi", "Iron Skin", "Pill Lore", "Beast Bond", "Thunder"]

const WIN_POS := Vector2(130, 46)
const WIN_SIZE := Vector2(300, 220)

var _title: Label
var _subtitle: Label
var _badge: Label
var _footer: Label
var _spec: Array = []
var _stage: Array = []
var _plot: Array = []
var _note: Array = []

var _cases: Array = []
var _ci: int = -1
var _pass: int = 0
var _t: float = 0.0
var _dur: float = 0.0
var _ctx: Dictionary = {}
var _ev_i: int = 0
var _hold: float = 0.0
var _frame: int = 0
var _case_start_frame: int = 0
var _ease_out: Callable


func _ready() -> void:
	_ease_out = func(x: float) -> float: return Motion.ease_out_strong(x)
	_build_chrome()
	_cases = [
		_case_window_close(), _case_reopen(), _case_tooltips(), _case_workbench(), _case_press(), _case_popover()
	]
	var only: String = ""
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("--case="):
			only = str(a).substr(7)
	if only != "":
		_cases = _cases.filter(func(c: Dictionary) -> bool: return str(c.id).begins_with(only))
	_next_case()


func _process(delta: float) -> void:
	_frame += 1
	if _ci < 0 or _ci >= _cases.size():
		return
	if _t >= _dur:
		_hold += delta / maxf(0.0001, Engine.time_scale)
		if _hold >= HOLD_SEC:
			var c: Dictionary = _cases[_ci]
			if _pass == 0 and float(c.slow) > 1.0:
				_pass = 1
				_start_pass()
			else:
				_next_case()
		return
	_t += delta
	var evs: Array = _ctx.events
	while _ev_i < evs.size() and float(evs[_ev_i][0]) <= _t + 0.000001:
		(evs[_ev_i][1] as Callable).call()
		_ev_i += 1
	if _ctx.has("tick"):
		(_ctx.tick as Callable).call(delta, _t)
	for i in 2:
		var s: Callable = _ctx.sample[i]
		_plot[i].add_sample(_t, s.call())
	_footer.text = "t = %.3f s animation time      Godot 4.7.1 Movie Maker, 60 fps      prototypes/ui-motion-demo (throwaway)" % _t


func _next_case() -> void:
	if _ci >= 0 and _ci < _cases.size():
		print("CASE %s %d %d" % [_cases[_ci].id, _case_start_frame, _frame])
	_ci += 1
	if _ci >= _cases.size():
		Engine.time_scale = 1.0
		print("DEMO_DONE frames=%d" % _frame)
		get_tree().quit()
		return
	_case_start_frame = _frame
	_pass = 0
	_start_pass()


func _start_pass() -> void:
	var c: Dictionary = _cases[_ci]
	var slow: float = float(c.slow)
	Engine.time_scale = 1.0 if _pass == 0 else 1.0 / slow
	_title.text = c.title
	_subtitle.text = c.subtitle
	_badge.text = "REAL SPEED" if _pass == 0 else "SLOW-MO %d×" % int(slow)
	_badge.add_theme_color_override("font_color", C_BONE if _pass == 0 else C_BRASS)
	_spec[0].text = c.spec_l
	_spec[1].text = c.spec_r
	for i in 2:
		for ch in (_stage[i] as Control).get_children():
			ch.queue_free()
		_plot[i].reset(float(c.duration), c.plot_label, c.get("colors", []))
		_note[i].text = ""
	_t = 0.0
	_ev_i = 0
	_hold = 0.0
	_dur = float(c.duration)
	_ctx = (c.build as Callable).call(_stage[0], _stage[1])
	var evs: Array = _ctx.events
	evs.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))


# ---------------------------------------------------------------- chrome

func _build_chrome() -> void:
	var bg := ColorRect.new()
	bg.color = C_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_title = _label(self, "", Vector2(40, 12), 26, C_BONE)
	_subtitle = _label(self, "", Vector2(40, 50), 15, C_INK, 1020.0)
	_badge = _label(self, "", Vector2(1060, 16), 20, C_BONE, 180.0)
	_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for i in 2:
		var x: float = 40.0 + i * (PANE_W + 40.0)
		var pane := Panel.new()
		pane.position = Vector2(x, 106)
		pane.size = Vector2(PANE_W, 566)
		pane.add_theme_stylebox_override("panel", _style(C_PANE, C_PANE_EDGE, 1, 6, false))
		add_child(pane)
		_label(self, "BEFORE  ·  current game code" if i == 0 else "SUGGESTED", Vector2(x + 14, 112), 19,
			C_BEFORE if i == 0 else C_AFTER)
		_spec.append(_label(self, "", Vector2(x + 14, 139), 13, C_INK))
		var stage_bg := ColorRect.new()
		stage_bg.color = C_STAGE
		stage_bg.position = Vector2(x + 10, 162)
		stage_bg.size = STAGE_SIZE
		add_child(stage_bg)
		var stage := Control.new()
		stage.position = Vector2(x + 10, 162)
		stage.size = STAGE_SIZE
		stage.clip_contents = true
		add_child(stage)
		_stage.append(stage)
		_note.append(_label(self, "", Vector2(x + 14, 490), 14, C_INK))
		var plot: Control = Plot.new()
		plot.position = Vector2(x + 10, 514)
		plot.size = Vector2(STAGE_SIZE.x, 148)
		add_child(plot)
		_plot.append(plot)
	_footer = _label(self, "", Vector2(40, 684), 13, Color(C_INK, 0.7))


func _style(bg: Color, border: Color, bw: int = 2, radius: int = 4, shadow: bool = true) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	if shadow:
		sb.shadow_color = Color(0, 0, 0, 0.45)
		sb.shadow_size = 8
		sb.shadow_offset = Vector2(0, 3)
	return sb


func _label(parent: Node, text: String, pos: Vector2, font_size: int, color: Color, width: float = 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	if width > 0.0:
		l.custom_minimum_size = Vector2(width, 0)
		l.size = Vector2(width, 0)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l


func _make_window(parent: Control, pos: Vector2, sz: Vector2, title: String) -> Panel:
	var p := Panel.new()
	p.position = pos
	p.size = sz
	p.add_theme_stylebox_override("panel", _style(C_WOOD, C_BRASS))
	parent.add_child(p)
	var bar := ColorRect.new()
	bar.color = C_WOOD_DARK
	bar.position = Vector2(2, 2)
	bar.size = Vector2(sz.x - 4, 34)
	p.add_child(bar)
	_label(p, title, Vector2(12, 7), 17, C_BONE)
	_label(p, "X", Vector2(sz.x - 26, 7), 17, C_BRASS)
	var widths: Array = [0.85, 0.6, 0.75, 0.5, 0.68, 0.4]
	for i in widths.size():
		var r := ColorRect.new()
		r.color = Color(C_INK, 0.35)
		r.position = Vector2(14, 52 + i * 26)
		r.size = Vector2((sz.x - 28) * float(widths[i]), 10)
		if 52 + i * 26 + 10 < sz.y - 8:
			p.add_child(r)
		else:
			r.free()
	return p


func _make_cursor(parent: Control) -> Node2D:
	var root := Node2D.new()
	root.z_index = 20
	var pts := PackedVector2Array([
		Vector2(0, 0), Vector2(0, 22), Vector2(6, 17), Vector2(10, 26), Vector2(14, 24), Vector2(10, 15), Vector2(17, 15)
	])
	var poly := Polygon2D.new()
	poly.polygon = pts
	poly.color = Color.WHITE
	root.add_child(poly)
	var line := Line2D.new()
	var closed := pts.duplicate()
	closed.append(pts[0])
	line.points = closed
	line.width = 1.5
	line.default_color = Color(0.08, 0.06, 0.05)
	root.add_child(line)
	parent.add_child(root)
	return root


func _alpha_of(c: CanvasItem) -> Array:
	return [c.modulate.a if c.visible else 0.0]


# ---------------------------------------------------------------- tween helpers

func _kill(c: Object) -> void:
	if c.has_meta(&"tw"):
		var tw: Variant = c.get_meta(&"tw")
		if tw is Tween and (tw as Tween).is_valid():
			(tw as Tween).kill()
		c.remove_meta(&"tw")


func _track(c: Object, tw: Tween) -> Tween:
	c.set_meta(&"tw", tw)
	return tw


func _hide(w: CanvasItem) -> void:
	w.visible = false
	w.modulate.a = 1.0
	w.set_meta(&"exiting", false)


## BEFORE: copy of WindowUiHelpers.play_entrance_fade (0.14 s, TRANS_CUBIC EASE_OUT, -8 px settle).
func _cur_open(w: Control) -> void:
	_kill(w)
	w.set_meta(&"exiting", false)
	w.visible = true
	w.modulate.a = 0.0
	w.offset_transform_enabled = true
	w.offset_transform_position = Vector2(-8, 0)
	var tw: Tween = _track(w, w.create_tween())
	tw.set_parallel(true)
	tw.tween_property(w, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(w, "offset_transform_position", Vector2.ZERO, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(
		Tween.EASE_OUT
	)


## BEFORE: copy of WindowHost.close_panel exit (0.10 s, TRANS_CUBIC EASE_IN).
func _cur_close(w: Control) -> void:
	_kill(w)
	w.set_meta(&"exiting", true)
	var tw: Tween = _track(w, w.create_tween())
	tw.tween_property(w, "modulate:a", 0.0, 0.10).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_callback(_hide.bind(w))


## SUGGESTED: same exit, strong ease-out curve.
func _new_close(w: Control) -> void:
	_kill(w)
	w.set_meta(&"exiting", true)
	var tw: Tween = _track(w, w.create_tween())
	tw.tween_property(w, "modulate:a", 0.0, Motion.EXIT_SEC).set_custom_interpolator(_ease_out)
	tw.tween_callback(_hide.bind(w))


## BEFORE: copy of WindowHost.open() while the exit fade runs: _stop_exit_fade() snaps alpha to 1,
## then was_visible is false so play_entrance_fade restarts from alpha 0 and -8 px.
func _cur_reopen(w: Control) -> void:
	var was_visible: bool = w.visible and not bool(w.get_meta(&"exiting", false))
	_kill(w)
	w.set_meta(&"exiting", false)
	w.modulate.a = 1.0
	w.visible = true
	if not was_visible:
		_cur_open(w)
	else:
		w.modulate.a = 1.0
		w.offset_transform_position = Vector2.ZERO


## SUGGESTED: retarget from the current alpha and offset instead of restarting.
func _new_reopen(w: Control) -> void:
	var exiting: bool = bool(w.get_meta(&"exiting", false))
	if w.visible and not exiting:
		return
	_kill(w)
	w.set_meta(&"exiting", false)
	if not w.visible:
		w.modulate.a = 0.0
		w.offset_transform_enabled = true
		w.offset_transform_position = Vector2(-Motion.SETTLE_PX, 0)
		w.visible = true
	var tw: Tween = _track(w, w.create_tween())
	tw.set_parallel(true)
	tw.tween_property(w, "modulate:a", 1.0, Motion.ENTER_SEC).set_custom_interpolator(_ease_out)
	tw.tween_property(w, "offset_transform_position", Vector2.ZERO, Motion.ENTER_SEC).set_custom_interpolator(
		_ease_out
	)


## BEFORE: copy of TalismanScreen._play_enter_motion (0.12 s, default TRANS_LINEAR, no settle).
func _linear_enter(w: Control) -> void:
	_kill(w)
	w.visible = true
	w.modulate.a = 0.0
	var tw: Tween = _track(w, w.create_tween())
	tw.tween_property(w, "modulate:a", 1.0, 0.12)


## SUGGESTED: shared token: 0.14 s strong ease-out with an 8 px rise.
func _new_enter(w: Control) -> void:
	_kill(w)
	w.visible = true
	w.modulate.a = 0.0
	w.offset_transform_enabled = true
	w.offset_transform_position = Vector2(0, Motion.SETTLE_PX)
	var tw: Tween = _track(w, w.create_tween())
	tw.set_parallel(true)
	tw.tween_property(w, "modulate:a", 1.0, Motion.ENTER_SEC).set_custom_interpolator(_ease_out)
	tw.tween_property(w, "offset_transform_position", Vector2.ZERO, Motion.ENTER_SEC).set_custom_interpolator(
		_ease_out
	)


# ---------------------------------------------------------------- case 1: window close easing

func _case_window_close() -> Dictionary:
	return {
		"id": "01-window-close-easing",
		"title": "1 · Window close: ease-in vs strong ease-out",
		"subtitle": "window_host.gd:516 and full_screen_host.gd:743 close with a Cubic EASE_IN fade (0.10 s): the window hangs, then vanishes. Rule: never ease-in on UI, enter and exit use ease-out (emil-design-eng; AUDIT section 2).",
		"spec_l": "close: modulate:a   TRANS_CUBIC + EASE_IN   0.10 s",
		"spec_r": "close: modulate:a   bezier(0.23, 1, 0.32, 1)   0.10 s",
		"plot_label": "window alpha",
		"duration": 1.3,
		"slow": 4.0,
		"build": _build_window_close,
	}


func _build_window_close(sl: Control, sr: Control) -> Dictionary:
	var wl: Panel = _make_window(sl, WIN_POS, WIN_SIZE, "Thanh Van Peak")
	var wr: Panel = _make_window(sr, WIN_POS, WIN_SIZE, "Thanh Van Peak")
	wl.visible = false
	wr.visible = false
	return {
		"events": [
			[0.10, _cur_open.bind(wl)], [0.10, _cur_open.bind(wr)],
			[0.75, _cur_close.bind(wl)], [0.75, _new_close.bind(wr)],
		],
		"sample": [_alpha_of.bind(wl), _alpha_of.bind(wr)],
	}


# ---------------------------------------------------------------- case 2: reopen while closing

func _case_reopen() -> Dictionary:
	return {
		"id": "02-reopen-while-closing",
		"title": "2 · Reopen while closing: restart vs retarget",
		"subtitle": "window_host.gd:371-403: open() during the exit fade snaps alpha to 1, then play_entrance_fade starts again from alpha 0 and -8 px, so the window blinks. Rule: interrupted motion continues from where it is (interrupt-ui; AUDIT section 4).",
		"spec_l": "reopen: kill exit, a = 1, then entrance from a = 0 and x - 8",
		"spec_r": "reopen: tween a and offset from their current values",
		"plot_label": "window alpha  (close, reopen 50 ms later, then a fast double toggle)",
		"duration": 2.1,
		"slow": 4.0,
		"build": _build_reopen,
	}


func _build_reopen(sl: Control, sr: Control) -> Dictionary:
	var wl: Panel = _make_window(sl, WIN_POS, WIN_SIZE, "Thanh Van Peak")
	var wr: Panel = _make_window(sr, WIN_POS, WIN_SIZE, "Thanh Van Peak")
	wl.visible = false
	wr.visible = false
	var ev: Array = [[0.10, _cur_open.bind(wl)], [0.10, _cur_open.bind(wr)]]
	# Both sides close the same (current) way so only the reopen differs.
	for t in [0.70, 1.35, 1.62]:
		ev.append([t, _cur_close.bind(wl)])
		ev.append([t, _cur_close.bind(wr)])
	for t in [0.75, 1.40, 1.67]:
		ev.append([t, _cur_reopen.bind(wl)])
		ev.append([t, _new_reopen.bind(wr)])
	return {"events": ev, "sample": [_alpha_of.bind(wl), _alpha_of.bind(wr)]}


# ---------------------------------------------------------------- case 3: tooltip scan

func _case_tooltips() -> Dictionary:
	return {
		"id": "03-tooltip-scan",
		"title": "3 · Scanning tooltips: 0.3 s delay every time vs warm tooltips",
		"subtitle": "tooltip_chain.gd:113-118: every new source waits tooltip_delay (0.3 s). Skimming a row at ~0.25 s per item shows the first tooltip over the wrong item, then nothing. Rule: once one tooltip is open, the next open with no delay (emil-design-eng).",
		"spec_l": "delay 0.3 s on every source, close grace 0.3 s (ui_hud.json)",
		"spec_r": "delay 0 while a tooltip is open or closed < 0.5 s ago",
		"plot_label": "gold = tooltip shown (item 1-5)      grey = item under the pointer",
		"duration": 2.4,
		"slow": 1.0,
		"build": _build_tooltips,
	}


func _build_tooltips(sl: Control, sr: Control) -> Dictionary:
	var data: Dictionary = {"cards": [], "icons": [], "cursors": [], "states": []}
	var ring_off := _style(C_WOOD, C_PANE_EDGE, 2, 28, false)
	var ring_on := _style(C_WOOD, C_BONE, 3, 28, false)
	data.ring_off = ring_off
	data.ring_on = ring_on
	for i in 2:
		var stage: Control = sl if i == 0 else sr
		var icons: Array = []
		for k in TT_NAMES.size():
			var ic := Panel.new()
			ic.position = Vector2(50 + k * 100, 196)
			ic.size = Vector2(56, 56)
			ic.add_theme_stylebox_override("panel", ring_off)
			stage.add_child(ic)
			var glyph := _label(ic, str(k + 1), Vector2(0, 12), 22, C_BRASS, 56.0)
			glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			var name_l := _label(stage, TT_NAMES[k], Vector2(30 + k * 100, 258), 12, C_INK, 96.0)
			name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			icons.append(ic)
		var card := Panel.new()
		card.size = Vector2(216, 104)
		card.add_theme_stylebox_override("panel", _style(Color("#2b1d15"), C_BRASS, 2, 4))
		card.visible = false
		stage.add_child(card)
		var ct := _label(card, "", Vector2(12, 8), 16, C_BONE)
		card.set_meta(&"title", ct)
		for r in 3:
			var bar := ColorRect.new()
			bar.color = Color(C_INK, 0.35)
			bar.position = Vector2(12, 40 + r * 20)
			bar.size = Vector2([170.0, 120.0, 150.0][r], 8)
			card.add_child(bar)
		data.cards.append(card)
		data.icons.append(icons)
		data.cursors.append(_make_cursor(stage))
		data.states.append({"shown": -1, "cand": -1, "cand_t": 0.0, "off": 0.0, "last_close": -99.0, "warm": i == 1})
	return {
		"events": [],
		"tick": _tick_tooltips.bind(data),
		"sample": [_tt_sample.bind(data, 0), _tt_sample.bind(data, 1)],
	}


func _tt_cursor_pos(t: float) -> Vector2:
	var way: Array = [
		[0.0, Vector2(-30, 300)], [0.10, _tt_icon_center(0)], [0.65, _tt_icon_center(1)],
		[0.90, _tt_icon_center(2)], [1.15, _tt_icon_center(3)], [1.40, _tt_icon_center(4)],
		[1.65, Vector2(470, 300)],
	]
	var idx: int = 0
	for i in way.size():
		if float(way[i][0]) <= t:
			idx = i
	if idx == 0:
		return way[0][1]
	var from: Vector2 = way[idx - 1][1]
	var to: Vector2 = way[idx][1]
	var k: float = clampf((t - float(way[idx][0])) / 0.06, 0.0, 1.0)
	return from.lerp(to, Motion.ease_in_out_strong(k))


func _tt_icon_center(k: int) -> Vector2:
	return Vector2(78 + k * 100, 224) + Vector2(2, 4)


func _tick_tooltips(delta: float, t: float, data: Dictionary) -> void:
	var p: Vector2 = _tt_cursor_pos(t)
	var hover: int = -1
	for k in TT_NAMES.size():
		if p.distance_to(Vector2(78 + k * 100, 224)) <= 30.0:
			hover = k
	for i in 2:
		(data.cursors[i] as Node2D).position = p
		var st: Dictionary = data.states[i]
		st.hover = hover
		_tt_step(st, delta, t, hover)
		var sh: int = int(st.shown)
		var card: Panel = data.cards[i]
		card.visible = sh >= 0
		if sh >= 0:
			card.position = Vector2(clampf(78 + sh * 100 - 108, 6, STAGE_SIZE.x - 222), 76)
			(card.get_meta(&"title") as Label).text = "%d · %s" % [sh + 1, TT_NAMES[sh]]
		var icons: Array = data.icons[i]
		for k in icons.size():
			(icons[k] as Panel).add_theme_stylebox_override("panel", data.ring_on if k == hover else data.ring_off)
		var note: Label = _note[i]
		var ptr: String = TT_NAMES[hover] if hover >= 0 else "-"
		var tip: String = TT_NAMES[sh] if sh >= 0 else "none"
		note.text = "pointer on: %s      tooltip shows: %s" % [ptr, tip]
		var col: Color = C_INK
		if sh >= 0 and sh != hover:
			col = C_BAD
		elif sh >= 0 and sh == hover:
			col = C_GOOD
		elif hover >= 0:
			col = C_BAD
		note.add_theme_color_override("font_color", col)


## One frame of tooltip_chain.gd's root-level rules (close grace first, then the open delay).
func _tt_step(st: Dictionary, dt: float, now: float, hover: int) -> void:
	var shown: int = int(st.shown)
	if shown >= 0:
		if hover == shown:
			st.off = 0.0
		else:
			st.off = float(st.off) + dt
			if float(st.off) >= TT_GRACE - 0.0001:
				st.shown = -1
				st.last_close = now
				shown = -1
	var cid: int = hover if (hover >= 0 and hover != shown) else -1
	if cid < 0:
		st.cand = -1
		st.cand_t = 0.0
		return
	if cid != int(st.cand):
		st.cand = cid
		st.cand_t = 0.0
	st.cand_t = float(st.cand_t) + dt
	var d: float = TT_DELAY
	if bool(st.warm) and (shown >= 0 or now - float(st.last_close) <= TT_WARM):
		d = 0.0
	if float(st.cand_t) >= d - 0.0001:
		st.shown = cid
		st.cand = -1
		st.cand_t = 0.0
		st.off = 0.0


func _tt_sample(data: Dictionary, i: int) -> Array:
	var st: Dictionary = data.states[i]
	var sh: int = int(st.shown)
	var hv: int = int(st.get("hover", -1))
	return [(sh + 1) / 5.0 if sh >= 0 else 0.0, (hv + 1) / 5.0 - 0.02 if hv >= 0 else -0.02]


# ---------------------------------------------------------------- case 4: workbench entrance

func _case_workbench() -> Dictionary:
	return {
		"id": "04-workbench-entrance",
		"title": "4 · Workbench entrance: linear vs one shared ease-out",
		"subtitle": "talisman_screen.gd:3361 fades in with the default TRANS_LINEAR; refining_window.gd:598 uses SINE, windows use CUBIC: three curves for one job. Rule: entrances ease out, from one shared token (AUDIT sections 2 and 7).",
		"spec_l": "enter: modulate:a   TRANS_LINEAR (default)   0.12 s",
		"spec_r": "enter: a + 8 px rise   bezier(0.23, 1, 0.32, 1)   0.14 s",
		"plot_label": "workbench alpha",
		"duration": 1.5,
		"slow": 4.0,
		"build": _build_workbench,
	}


func _build_workbench(sl: Control, sr: Control) -> Dictionary:
	var bl: Panel = _make_window(sl, Vector2(60, 34), Vector2(440, 250), "Talisman Workbench")
	var br: Panel = _make_window(sr, Vector2(60, 34), Vector2(440, 250), "Talisman Workbench")
	bl.visible = false
	br.visible = false
	return {
		"events": [
			[0.10, _linear_enter.bind(bl)], [0.10, _new_enter.bind(br)],
			[0.75, _hide.bind(bl)], [0.75, _hide.bind(br)],
			[0.85, _linear_enter.bind(bl)], [0.85, _new_enter.bind(br)],
		],
		"sample": [_alpha_of.bind(bl), _alpha_of.bind(br)],
	}


# ---------------------------------------------------------------- case 5: button press

func _case_press() -> Dictionary:
	return {
		"id": "05-button-press",
		"title": "5 · Button press: colour only vs colour + 0.97 scale",
		"subtitle": "rosewood_theme.gd:251: the pressed state only darkens the stylebox. Rule: pressables give 0.97 scale feedback, 100-160 ms ease-out (AUDIT section 3). Godot 4.7 offset_transform_scale survives containers. Pointer presses only; hotkeys stay instant.",
		"spec_l": "pressed: stylebox x (0.78, 0.74, 0.70), no motion",
		"spec_r": "+ offset_transform_scale 0.97: press 0.10 s, release 0.16 s",
		"plot_label": "gold = button scale (top line = 1.0)      grey = pressed",
		"duration": 2.3,
		"slow": 3.0,
		"build": _build_press,
	}


func _build_press(sl: Control, sr: Control) -> Dictionary:
	var normal := _style(Color("#6b4a2e"), C_BRASS, 2, 6)
	var pressed := _style(Color("#6b4a2e") * Color(0.78, 0.74, 0.70, 1.0), C_BRASS * Color(0.78, 0.74, 0.70, 1.0), 2, 6)
	pressed.shadow_size = 3
	var btns: Array = []
	for i in 2:
		var stage: Control = sl if i == 0 else sr
		var b := Panel.new()
		b.position = Vector2(170, 120)
		b.size = Vector2(220, 64)
		b.add_theme_stylebox_override("panel", normal)
		b.offset_transform_enabled = true
		b.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
		b.set_meta(&"normal", normal)
		b.set_meta(&"pressed", pressed)
		b.set_meta(&"down", false)
		stage.add_child(b)
		var l := _label(b, "End Turn", Vector2(0, 17), 22, C_BONE, 220.0)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var cur := _make_cursor(stage)
		cur.position = Vector2(300, 160)
		btns.append(b)
	var ev: Array = []
	for pr in [[0.30, 0.42], [0.85, 1.30], [1.65, 1.72], [1.82, 1.89]]:
		ev.append([pr[0], _press.bind(btns[0], false)])
		ev.append([pr[0], _press.bind(btns[1], true)])
		ev.append([pr[1], _release.bind(btns[0], false)])
		ev.append([pr[1], _release.bind(btns[1], true)])
	return {"events": ev, "sample": [_press_sample.bind(btns[0]), _press_sample.bind(btns[1])]}


func _press(b: Panel, animate: bool) -> void:
	b.set_meta(&"down", true)
	b.add_theme_stylebox_override("panel", b.get_meta(&"pressed"))
	if animate:
		_kill(b)
		var tw: Tween = _track(b, b.create_tween())
		tw.tween_property(b, "offset_transform_scale", Vector2.ONE * Motion.PRESS_SCALE, Motion.PRESS_SEC).set_custom_interpolator(_ease_out)


func _release(b: Panel, animate: bool) -> void:
	b.set_meta(&"down", false)
	b.add_theme_stylebox_override("panel", b.get_meta(&"normal"))
	if animate:
		_kill(b)
		var tw: Tween = _track(b, b.create_tween())
		tw.tween_property(b, "offset_transform_scale", Vector2.ONE, Motion.RELEASE_SEC).set_custom_interpolator(_ease_out)


func _press_sample(b: Panel) -> Array:
	var s: float = b.offset_transform_scale.x
	return [(s - 0.94) / 0.06, 0.12 if bool(b.get_meta(&"down")) else 0.0]


# ---------------------------------------------------------------- case 6: popover

func _case_popover() -> Dictionary:
	return {
		"id": "06-popover-origin",
		"title": "6 · Popover: instant pop vs grow from its trigger",
		"subtitle": "observer_watchlist_popover.gd (a PopupPanel) appears and disappears in one frame. Rule: popovers fade in from scale 0.96 at their trigger in 125-200 ms; centred modals keep a centre origin (AUDIT section 3).",
		"spec_l": "PopupPanel visible on / off, no motion",
		"spec_r": "open: scale 0.96 to 1 + alpha, 0.15 s, pivot at the trigger; close: alpha 0.10 s",
		"plot_label": "gold = popover alpha      grey = popover scale (0.96 to 1)",
		"duration": 2.4,
		"slow": 4.0,
		"build": _build_popover,
	}


func _build_popover(sl: Control, sr: Control) -> Dictionary:
	var pops: Array = []
	for i in 2:
		var stage: Control = sl if i == 0 else sr
		var trig := Panel.new()
		trig.position = Vector2(40, 24)
		trig.size = Vector2(160, 38)
		trig.add_theme_stylebox_override("panel", _style(Color("#6b4a2e"), C_BRASS, 2, 4))
		stage.add_child(trig)
		_label(trig, "Watchlist  v", Vector2(14, 7), 17, C_BONE)
		var pop := _make_window(stage, Vector2(40, 68), Vector2(280, 230), "Watched cultivators")
		pop.visible = false
		pop.offset_transform_enabled = true
		pop.offset_transform_pivot_ratio = Vector2(0.2, 0.0)
		var cur := _make_cursor(stage)
		cur.position = Vector2(150, 46)
		pops.append(pop)
	var ev: Array = []
	for t in [0.25, 1.35]:
		ev.append([t, _pop_show_instant.bind(pops[0])])
		ev.append([t, _pop_open.bind(pops[1])])
	for t in [1.0, 2.0]:
		ev.append([t, _hide.bind(pops[0])])
		ev.append([t, _pop_close.bind(pops[1])])
	return {"events": ev, "sample": [_pop_sample.bind(pops[0]), _pop_sample.bind(pops[1])]}


func _pop_show_instant(p: Control) -> void:
	p.visible = true
	p.modulate.a = 1.0


func _pop_open(p: Control) -> void:
	_kill(p)
	p.visible = true
	p.modulate.a = 0.0
	p.offset_transform_scale = Vector2.ONE * Motion.POPOVER_FROM_SCALE
	var tw: Tween = _track(p, p.create_tween())
	tw.set_parallel(true)
	tw.tween_property(p, "modulate:a", 1.0, Motion.POPOVER_SEC).set_custom_interpolator(_ease_out)
	tw.tween_property(p, "offset_transform_scale", Vector2.ONE, Motion.POPOVER_SEC).set_custom_interpolator(_ease_out)


func _pop_close(p: Control) -> void:
	_kill(p)
	var tw: Tween = _track(p, p.create_tween())
	tw.tween_property(p, "modulate:a", 0.0, Motion.EXIT_SEC).set_custom_interpolator(_ease_out)
	tw.tween_callback(_pop_reset.bind(p))


func _pop_reset(p: Control) -> void:
	_hide(p)
	p.offset_transform_scale = Vector2.ONE


func _pop_sample(p: Control) -> Array:
	var a: float = p.modulate.a if p.visible else 0.0
	var s: float = p.offset_transform_scale.x if p.visible else Motion.POPOVER_FROM_SCALE
	return [a, (s - Motion.POPOVER_FROM_SCALE) / (1.0 - Motion.POPOVER_FROM_SCALE)]
