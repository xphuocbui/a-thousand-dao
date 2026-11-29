class_name OutlinerPanel
extends VBoxContainer
## The outliner (design/ux/outliner.md; hud.md element 6) in Z2 under the window buttons: pinned people with where they
## are now, the home and the sect seat with the travel time, what is ongoing. Built from [method GameQuery.outliner];
## it never reads the session itself. Collapsible (the player setting outliner_open).

## Open that person's window.
signal person_requested(id: String)
## Open that place's details.
signal place_requested(id: String)
## Open the abode screen.
signal abode_requested
## Open the waiting event.
signal event_requested
## Unpin that person.
signal unpin_requested(id: String)
## The header was toggled.
signal toggled(open: bool)

var _head := Button.new()
var _rows := VBoxContainer.new()
var _open: bool = true


func _init() -> void:
	add_theme_constant_override("separation", 3)
	_head.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_head.pressed.connect(_on_head)
	add_child(_head)
	_rows.add_theme_constant_override("separation", 3)
	add_child(_rows)
	set_open(true)


func _on_head() -> void:
	set_open(not _open)
	toggled.emit(_open)


## Expands or collapses the rows.
func set_open(on: bool) -> void:
	_open = on
	_rows.visible = on
	_head.text = tr("Outliner") + (" ▾" if on else " ▸")
	_head.accessibility_name = tr("Outliner, expanded") if on else tr("Outliner, collapsed")


## True while expanded.
func is_open() -> bool:
	return _open


## Rebuilds the rows from [param v] (a GameQuery.outliner copy).
func show_view(v: Dictionary) -> void:
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	var people: Array = Array(v.get("people", []))
	var any: bool = false
	var sections: int = 0
	if not people.is_empty():
		_heading(tr("People"))
		for p in people:
			_person_row(p)
		any = true
		sections += 1
	var home: Dictionary = v.get("home", {})
	var seat: Dictionary = v.get("seat", {})
	if not home.is_empty() or not seat.is_empty():
		if sections > 0:
			_divider()
		_heading(tr("Places"))
		if not home.is_empty():
			_place_row(tr("Home") + ": " + str(home.name), home, true)
		if not seat.is_empty():
			_place_row(tr("Seat") + ": " + str(seat.name), seat, false)
		sections += 1
	var ev: Dictionary = v.get("event", {})
	if not ev.is_empty():
		if sections > 0:
			_divider()
		_heading(tr("Ongoing"))
		var b := _small_button("! " + tr("Event waiting: %s") % str(ev.title))
		b.pressed.connect(func(): event_requested.emit())
		_rows.add_child(b)
		any = true
		sections += 1
	if not any:
		if sections > 0:
			_divider()
		# one line (weak-point review 2026-11-24 #7); how to pin is in its tooltip (quests are not in the game yet)
		var l := _small_label(tr("Nothing pinned yet"))
		l.name = "Empty"
		l.add_theme_font_size_override("font_size", 11)
		l.add_theme_color_override("font_color", Color(0.74, 0.66, 0.54, 0.78))
		l.mouse_filter = Control.MOUSE_FILTER_STOP
		TooltipLayer.set_tip(l, {"title": tr("Outliner"), "summary": tr("Pin a person or a place (the Pin button on its window) to follow it here.")})
		_rows.add_child(l)


## The number of person rows (for tests).
func person_rows() -> int:
	return _rows.get_children().filter(func(c): return str(c.name).begins_with("Pin_")).size()


func _divider() -> void:
	var box := MarginContainer.new()
	box.name = "SectionDivider"
	box.add_theme_constant_override("margin_top", 2)
	box.add_theme_constant_override("margin_bottom", 2)
	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(0, 1)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.color = Color("#C9A25A", 0.38)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(line)
	_rows.add_child(box)


func _heading(text: String) -> void:
	var h := Label.new()
	h.text = text.to_upper()
	h.theme_type_variation = &"WoodRowLabel"
	h.add_theme_font_size_override("font_size", 11)
	h.add_theme_color_override("font_color", Color("#C9A25A"))
	_rows.add_child(h)


func _pill(text: String, accent: bool = false, tint: Color = Color("#D8C6A0")) -> PanelContainer:
	var p := PanelContainer.new()
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var st := StyleBoxFlat.new()
	st.bg_color = Color("#342414") if accent else Color("#1C120B")
	st.border_color = Color("#C9A25A") if accent else Color("#6E5432")
	st.set_border_width_all(1)
	st.set_corner_radius_all(3)
	st.content_margin_left = 4
	st.content_margin_right = 4
	st.content_margin_top = 0
	st.content_margin_bottom = 1
	p.add_theme_stylebox_override(&"panel", st)
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.add_theme_font_size_override("font_size", 10)
	l.add_theme_color_override("font_color", Color("#F6DC8A") if accent else tint)
	p.add_child(l)
	return p


func _band_color(band: String) -> Color:
	match band:
		"close", "friendly", "warm":
			return Color("#8FD49E")
		"hostile", "cold":
			return Color("#E8907E")
	return Color("#C6B698")


func _person_row(p: Dictionary) -> void:
	var card := VBoxContainer.new()
	card.name = "Pin_" + str(p.id)
	card.add_theme_constant_override("separation", 1)
	var top := HBoxContainer.new()
	top.name = "TopLine"
	top.add_theme_constant_override("separation", 4)
	var alive: bool = bool(p.alive)
	var where: String = tr("died") if not alive else (tr("travelling") if bool(p.get("travelling", false)) else str(p.place))
	var pid: String = str(p.id)
	var tip_data: Dictionary = {"title": str(p.name), "fact": str(p.get("realm", "")), "summary": "%s · %s %+d" % [where, tr(str(p.band)), int(p.attitude)]}
	var name_btn := _small_button(str(p.name))
	name_btn.name = "NameButton"
	name_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_btn.custom_minimum_size = Vector2(72, 18)
	name_btn.pressed.connect(func(): person_requested.emit(pid))
	name_btn.accessibility_name = "%s, %s%s" % [str(p.name), where, ("" if not alive else ", " + tr(str(p.band)))]
	TooltipLayer.set_tip(name_btn, tip_data)
	top.add_child(name_btn)
	if alive and str(p.get("band", "")) != "":
		var band_str: String = str(p.band)
		var pill := _pill(tr(band_str), false, _band_color(band_str))
		pill.name = "AttitudePill"
		top.add_child(pill)
	var x := Button.new()
	x.name = "Unpin"
	x.text = "×"
	x.custom_minimum_size = Vector2(18, 18)
	x.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var x_norm := StyleBoxFlat.new()
	x_norm.bg_color = Color("#2B1C12", 0.90)
	x_norm.border_color = Color("#C9A25A", 0.82)
	x_norm.set_border_width_all(1)
	x_norm.set_corner_radius_all(3)
	x_norm.content_margin_left = 2
	x_norm.content_margin_right = 2
	x_norm.content_margin_top = 0
	x_norm.content_margin_bottom = 0
	var x_hov := x_norm.duplicate() as StyleBoxFlat
	x_hov.bg_color = Color("#4A2B18")
	x_hov.border_color = Color("#F6DC8A")
	x.add_theme_stylebox_override(&"normal", x_norm)
	x.add_theme_stylebox_override(&"hover", x_hov)
	x.add_theme_stylebox_override(&"focus", x_hov)
	x.add_theme_stylebox_override(&"pressed", x_hov)
	x.add_theme_font_size_override("font_size", 13)
	x.add_theme_color_override("font_color", Color("#F3D58A"))
	x.add_theme_color_override("font_hover_color", Color("#FFF8DE"))
	x.add_theme_color_override("font_focus_color", Color("#FFF8DE"))
	x.add_theme_color_override("font_pressed_color", Color("#FFF8DE"))
	x.accessibility_name = tr("Unpin %s") % str(p.name)
	TooltipLayer.set_tip(x, tr("Unpin (Delete)"))
	x.pressed.connect(func(): unpin_requested.emit(pid))
	top.add_child(x)
	name_btn.gui_input.connect(func(e: InputEvent):
		if e is InputEventKey and e.is_pressed() and (e as InputEventKey).physical_keycode == KEY_DELETE:
			unpin_requested.emit(pid))
	card.add_child(top)
	var sub_wrap := MarginContainer.new()
	sub_wrap.name = "PlaceLineWrap"
	sub_wrap.add_theme_constant_override("margin_left", 4)
	sub_wrap.add_theme_constant_override("margin_top", 0)
	sub_wrap.add_theme_constant_override("margin_bottom", 2)
	var sub := Label.new()
	sub.name = "PlaceLine"
	sub.text = where if alive else ("† " + tr("died"))
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.clip_text = false
	sub.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub.add_theme_font_size_override("font_size", 11)
	sub.add_theme_color_override("font_color", Color("#B9A88A") if alive else Color("#D48A78"))
	sub.mouse_filter = Control.MOUSE_FILTER_STOP
	sub.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	TooltipLayer.set_tip(sub, tip_data)
	sub.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			person_requested.emit(pid))
	sub_wrap.add_child(sub)
	card.add_child(sub_wrap)
	_rows.add_child(card)


func _place_row(text: String, r: Dictionary, is_home: bool) -> void:
	var b := _small_button(text)
	var id: String = str(r.id)
	if is_home:
		b.pressed.connect(func(): abode_requested.emit())
	else:
		b.pressed.connect(func(): place_requested.emit(id))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(96, 20)
	row.add_child(b)
	var is_here: bool = bool(r.here)
	var when: String = tr("here") if is_here else (tr("%s seasons") % ("%.1f" % float(r.seasons)) if float(r.seasons) >= 0.0 else tr("no route"))
	row.add_child(_pill(when, is_here))
	_rows.add_child(row)
	b.accessibility_name = "%s, %s" % [text, when]


func _small_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_OFF
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_color_override("font_color", Color("#E8D9B5"))
	b.add_theme_color_override("font_hover_color", Color("#FFF4D4"))
	b.custom_minimum_size = Vector2(96, 20)
	return b


func _small_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = &"WoodLabel"
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.add_theme_font_size_override("font_size", 12)
	l.custom_minimum_size = Vector2(96, 0)
	return l
