class_name FightLogView
extends ScrollContainer
## The fight log's list (design/ux/interaction-patterns.md "Log list"): 2-column scannable rows (muted tabular
## timestamp, thin 2 px side-colour accent stripe, and wrapping rich text), one Tab stop for the whole list, Up / Down
## move the selected line, Enter or a click activates it. The selected line is kept by its id across rebuilds, so lines
## arriving during playback never move the selection. Display only: lines come from [FightLog] through [FightScreen].

## The player activated (clicked, or pressed Enter on) the line with [param id].
signal line_activated(id: String)

const _W := preload("res://src/ui/windows/window_ui_helpers.gd")

const TIME_COLOR := Color("#6A5C4A")
const RESULT_BG := Color("#E3D5B7", 0.72)
const RESULT_BORDER := Color("#B08D57", 0.45)
const RESULT_ACCENT := Color("#84191B")

var _box: VBoxContainer = null
var _rows: Array[Dictionary] = []
var _ids: PackedStringArray = []
var _texts: PackedStringArray = []
var _bgs: Array = []
var _is_result: Array[bool] = []
var _sel_id: String = ""
var _font_px: int = 14
var _sel_color := Color(1, 1, 1, 0.12)
var _ring_color := Color(0.95, 0.8, 0.45)


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_box = _W.vbox(self, 3, "", true)
	_box.draw.connect(_draw_selection)
	focus_entered.connect(_on_focus_changed)
	focus_exited.connect(_on_focus_changed)


func _on_focus_changed() -> void:
	queue_redraw()
	_box.queue_redraw()


func _draw() -> void:
	if has_focus() and _ids.find(_sel_id) < 0:
		draw_rect(
			Rect2(Vector2(1.0, 1.0), Vector2(maxf(2.0, size.x - 2.0), maxf(2.0, size.y - 2.0))), _ring_color, false, 2.0
		)


## Sets the list's look from ui_hud.json fight_screen "log" (font_px, sel_color, ring_color).
func configure(cfg: Dictionary) -> void:
	_font_px = int(cfg.get("font_px", 14))
	_sel_color = Color.from_string(str(cfg.get("sel_color", "#FFFFFF1F")), _sel_color)
	_ring_color = Color.from_string(str(cfg.get("ring_color", "#F2CC73")), _ring_color)
	var time_px: int = maxi(11, _font_px - 2)
	for row_d in _rows:
		(row_d.time_lbl as Label).add_theme_font_size_override("font_size", time_px)
		var rtl: RichTextLabel = row_d.rtl as RichTextLabel
		rtl.add_theme_font_size_override("normal_font_size", _font_px)
		rtl.add_theme_font_size_override("bold_font_size", _font_px)


## Shows [param lines] ([{id, text, color, bg?, time?, bbcode?, side_accent?, is_result?, indent?, icon_id?, icon?, colourblind?}]),
## top to bottom, reusing existing row widgets.
func set_lines(lines: Array) -> void:
	var time_px: int = maxi(11, _font_px - 2)
	while _rows.size() < lines.size():
		var idx: int = _rows.size()
		var wrap := _W.margin(_box, 2, 4, 2, 2)
		_W.ctl(wrap, {"sfh": Control.SIZE_EXPAND_FILL, "mf": Control.MOUSE_FILTER_PASS})
		var row := _W.hbox(wrap, 6, "", true)
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		var time_lbl := _W.lbl(row, "", time_px, TIME_COLOR, false, &"", "TimeCol")
		var t_pad := StyleBoxEmpty.new()
		t_pad.content_margin_top = 2
		time_lbl.add_theme_stylebox_override(&"normal", t_pad)
		_W.ctl(
			time_lbl,
			{
				"min": Vector2(36, 0),
				"halign": HORIZONTAL_ALIGNMENT_RIGHT,
				"valign": VERTICAL_ALIGNMENT_TOP,
				"sfv": Control.SIZE_SHRINK_BEGIN,
				"mf": Control.MOUSE_FILTER_PASS
			}
		)
		var bar := ColorRect.new()
		bar.name = "SideAccent"
		_W.ctl(bar, {"min": Vector2(2, 0), "sfv": Control.SIZE_EXPAND_FILL, "mf": Control.MOUSE_FILTER_PASS})
		row.add_child(bar)
		var icon_wrap := _W.margin(row, 0, 0, 2, 0)
		icon_wrap.name = "EventIconWrap"
		icon_wrap.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		icon_wrap.mouse_filter = Control.MOUSE_FILTER_PASS
		icon_wrap.visible = false
		var icon_rect := TextureRect.new()
		icon_rect.name = "EventIcon"
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		icon_rect.custom_minimum_size = Vector2(14, 14)
		icon_rect.mouse_filter = Control.MOUSE_FILTER_PASS
		icon_wrap.add_child(icon_rect)
		var rtl := _W.rtl(row, "", null, _font_px, "LineText", true)
		rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rtl.mouse_filter = Control.MOUSE_FILTER_PASS
		rtl.selection_enabled = false
		rtl.add_theme_font_size_override("bold_font_size", _font_px)
		for ctrl in [wrap, row, time_lbl, bar, icon_wrap, icon_rect, rtl]:
			(ctrl as Control).gui_input.connect(func(e: InputEvent): _on_row_input(idx, ctrl as Control, e))
		_rows.append(
			{"wrap": wrap, "row": row, "time_lbl": time_lbl, "bar": bar, "icon_wrap": icon_wrap, "icon_rect": icon_rect, "rtl": rtl}
		)
	_ids.resize(lines.size())
	_texts.resize(lines.size())
	_bgs.resize(lines.size())
	_is_result.resize(lines.size())
	for i in _rows.size():
		var rd: Dictionary = _rows[i]
		var wrap: MarginContainer = rd.wrap as MarginContainer
		wrap.visible = i < lines.size()
		if not wrap.visible:
			continue
		var x: Dictionary = lines[i]
		var plain: String = str(x.get("text", ""))
		var is_res: bool = bool(x.get("is_result", false))
		var time_str: String = str(x.get("time", ""))
		var bb: String = str(x.get("bbcode", ""))
		var accent: Variant = x.get("side_accent", null)
		for side_m in [
			["margin_left", 16 if bool(x.get("indent", false)) else (4 if is_res else 2)],
			["margin_right", 6 if is_res else 4],
			["margin_top", 5 if is_res else 2],
			["margin_bottom", 5 if is_res else 2]
		]:
			wrap.add_theme_constant_override(side_m[0], side_m[1])
		var time_lbl: Label = rd.time_lbl as Label
		time_lbl.visible = time_str != "" and not is_res
		time_lbl.text = time_str if time_lbl.visible else ""
		var bar: ColorRect = rd.bar as ColorRect
		bar.visible = is_res or (accent is Color and (accent as Color).a > 0.01)
		if bar.visible:
			bar.custom_minimum_size = Vector2(3 if is_res else 2, 0)
			bar.color = accent as Color if accent is Color else RESULT_ACCENT
		var icon_wrap: MarginContainer = rd.icon_wrap as MarginContainer
		var icon_rect: TextureRect = rd.icon_rect as TextureRect
		var ev_tex: Texture2D = x.get("icon", null) as Texture2D
		if ev_tex == null:
			var icon_id: String = str(x.get("icon_id", "")).strip_edges()
			if icon_id != "":
				ev_tex = UiSymbols.tex(icon_id, bool(x.get("colourblind", false)))
		icon_rect.texture = ev_tex
		icon_wrap.visible = ev_tex != null
		var rtl: RichTextLabel = rd.rtl as RichTextLabel
		rtl.add_theme_color_override("default_color", x.get("color", Color("#2B2118")))
		rtl.bbcode_enabled = bb != ""
		rtl.text = bb if bb != "" else plain
		_ids[i] = str(x.get("id", ""))
		_texts[i] = plain
		_bgs[i] = x.get("bg", null)
		_is_result[i] = is_res
	if _sel_id != "" and not _ids.has(_sel_id):
		_sel_id = ""
	queue_redraw()
	_box.queue_redraw()


## The id of the selected line ("" when none).
func selected_id() -> String:
	return _sel_id


## The ids of the shown lines, top to bottom (for the demo checks).
func line_ids() -> PackedStringArray:
	return _ids


## The plain text of the shown line [param i].
func line_text(i: int) -> String:
	return _texts[i] if i >= 0 and i < _texts.size() else ""


## Selects the line with [param id] and scrolls it into view.
func select_id(id: String) -> void:
	_sel_id = id if _ids.has(id) else ""
	var i: int = _ids.find(_sel_id)
	if i >= 0 and i < _rows.size():
		ensure_control_visible.call_deferred(_rows[i].wrap as Control)
	queue_redraw()
	_box.queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if _ids.is_empty():
		return
	var i: int = _ids.find(_sel_id)
	if event.is_action_pressed("ui_down", true):
		select_id(_ids[mini(i + 1, _ids.size() - 1)])
	elif event.is_action_pressed("ui_up", true):
		select_id(_ids[maxi(i - 1, 0)])
	elif event.is_action_pressed("ui_accept") and i >= 0:
		line_activated.emit(_sel_id)
	else:
		return
	accept_event()


func _on_row_input(i: int, src: Control, event: InputEvent) -> void:
	if (
		event is InputEventMouseButton
		and event.pressed
		and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
		and i < _ids.size()
	):
		grab_focus()
		select_id(_ids[i])
		line_activated.emit(_ids[i])
		src.accept_event()


func _draw_selection() -> void:
	var n: int = mini(_rows.size(), _ids.size())
	for j in n:
		var wrap: Control = _rows[j].wrap as Control
		if not wrap.visible:
			continue
		var rj: Rect2 = wrap.get_rect()
		if _is_result[j]:
			_box.draw_rect(rj, RESULT_BG)
			_box.draw_rect(rj, RESULT_BORDER, false, 1.0)
		elif _bgs[j] is Color:
			_box.draw_rect(rj.grow(1.0), _bgs[j] as Color)
	var i: int = _ids.find(_sel_id)
	if i < 0 or i >= _rows.size():
		return
	var r: Rect2 = (_rows[i].wrap as Control).get_rect().grow(1.0)
	_box.draw_rect(r, _sel_color)
	if has_focus():
		_box.draw_rect(r, _ring_color, false, 2.0)
