class_name OutlinerPanel
extends VBoxContainer
## The outliner (design/ux/outliner.md; hud.md element 6) in Z2 under the window buttons: pinned people with where they
## are now, the home and the sect seat with the travel time, what is ongoing. Built from [method GameQuery.outliner];
## it never reads the session itself. Collapsible (the player setting outliner_open).

## Open that person's window.
## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
var loc: Loc = null

func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()

func _t(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	var l: Loc = _loc()
	return l.t(key, params, ctx) if l != null else key

func _t_dyn(raw: String) -> String:
	return HudReadouts.t_dyn(raw, _loc())

signal person_requested(id: String)
## Open that place's details.
signal place_requested(id: String)
## Open the abode screen.
signal abode_requested
## Open the waiting event or mercy decision.
signal event_requested
## Open the Quests window focused on quest [param id].
signal quest_requested(id: String)
## Open the Quests window Stories tab focused on story [param id].
signal story_requested(id: String)
## Open the Companions window focused on companion [param id] ([param kind] is "beast" or "colony").
signal companion_requested(kind: String, id: String)
## Unpin that person or companion.
signal unpin_requested(id: String)
## The header was toggled.
signal toggled(open: bool)

var _head := Button.new()
var _rows := VBoxContainer.new()
var _open: bool = true
var _last_view: Dictionary = {}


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
	_head.text = _t("ui.outliner.outliner") + (" ▾" if on else " ▸")
	_head.accessibility_name = _t("ui.outliner.outliner_expanded") if on else _t("ui.outliner.outliner_collapsed")


## Refreshes header chrome and cached rows in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	set_open(_open)
	if not _last_view.is_empty():
		show_view(_last_view)


## True while expanded.
func is_open() -> bool:
	return _open


## Rebuilds the rows from [param v] (a GameQuery.outliner copy).
func show_view(v: Dictionary) -> void:
	_last_view = v.duplicate(true)
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	var people: Array = Array(v.get("people", []))
	var any: bool = false
	var sections: int = 0
	var ev: Dictionary = v.get("event", {})
	var mercy: Dictionary = Dictionary(v.get("mercy", {}))
	if not ev.is_empty() or not mercy.is_empty():
		_heading(_t("ui.outliner.ongoing"))
		if not ev.is_empty():
			var b := _small_button("! " + _t("ui.outliner.event_waiting", {"p0": str(ev.title)}))
			b.name = "EventWaiting"
			TooltipLayer.set_tip(b, {"title": _t("ui.outliner.event_waiting_2"), "summary": str(ev.title)})
			b.pressed.connect(func(): event_requested.emit())
			_rows.add_child(b)
		if not mercy.is_empty():
			var mb := _small_button("! " + _t("ui.outliner.mercy", {"p0": str(mercy.get("title", _t("ui.outliner.duel")))}))
			mb.name = "MercyWaiting"
			TooltipLayer.set_tip(mb, {"title": _t("ui.outliner.inh_oat_sinh_tu_mercy"), "summary": _t("ui.outliner.click_to_choose_spare_or_kill")})
			mb.pressed.connect(func(): event_requested.emit())
			_rows.add_child(mb)
		any = true
		sections += 1
	var quests: Array = Array(v.get("quests", []))
	if not quests.is_empty():
		if sections > 0:
			_divider()
		_heading(_t("ui.outliner.quests"))
		for q in quests:
			if q is Dictionary:
				_quest_row(q as Dictionary)
		any = true
		sections += 1
	var stories: Array = Array(v.get("stories", []))
	if not stories.is_empty():
		if sections > 0:
			_divider()
		_heading(_t("ui.outliner.stories"))
		for st in stories:
			if st is Dictionary:
				_story_row(st as Dictionary)
		any = true
		sections += 1
	if not people.is_empty():
		if sections > 0:
			_divider()
		_heading(_t("ui.outliner.people"))
		for p in people:
			_person_row(p)
		any = true
		sections += 1
	var companions: Array = Array(v.get("companions", []))
	if not companions.is_empty():
		if sections > 0:
			_divider()
		_heading(_t("ui.fight.companions"))
		for c in companions:
			if c is Dictionary:
				_companion_row(c as Dictionary)
		any = true
		sections += 1
	var home: Dictionary = v.get("home", {})
	var seat: Dictionary = v.get("seat", {})
	if not home.is_empty() or not seat.is_empty():
		if sections > 0:
			_divider()
		_heading(_t("ui.outliner.places"))
		if not home.is_empty():
			_place_row(_t("ui.outliner.home") + ": " + str(home.name), home, true)
		if not seat.is_empty():
			_place_row(_t("ui.outliner.seat") + ": " + str(seat.name), seat, false)
		sections += 1
	if not any:
		if sections > 0:
			_divider()
		# one line (weak-point review 2026-11-24 #7); how to pin is in its tooltip
		var l := _small_label(_t("ui.outliner.nothing_pinned_yet"))
		l.name = "Empty"
		l.add_theme_font_size_override("font_size", 11)
		l.add_theme_color_override("font_color", Color(0.74, 0.66, 0.54, 0.78))
		l.mouse_filter = Control.MOUSE_FILTER_STOP
		TooltipLayer.set_tip(l, {"title": _t("ui.outliner.outliner"), "summary": _t("ui.outliner.pin_a_person_or_a_place_the_pin_button_on_it")})
		_rows.add_child(l)


## The number of companion rows (for tests).
func companion_rows() -> int:
	return _rows.get_children().filter(func(c): return str(c.name).begins_with("Companion_")).size()


## The number of person rows (for tests).
func person_rows() -> int:
	return _rows.get_children().filter(func(c): return str(c.name).begins_with("Pin_")).size()


## The number of quest rows (for tests).
func quest_rows() -> int:
	return _rows.get_children().filter(func(c): return str(c.name).begins_with("Quest_")).size()


## The number of story rows (for tests).
func story_rows() -> int:
	return _rows.get_children().filter(func(c): return str(c.name).begins_with("Story_")).size()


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


func _companion_row(c: Dictionary) -> void:
	var ckind: String = str(c.get("kind", "beast"))
	var cid: String = str(c.get("id", ""))
	var pin_id: String = str(c.get("pin_id", cid if ckind == "beast" else (OutlinerPins.COLONY_PREFIX + cid)))
	var cname: String = str(c.get("name", cid))
	var badge_s: String = str(c.get("badge", c.get("status", "")))
	var sub_s: String = str(c.get("summary", ""))
	var warn: bool = bool(c.get("warn", false))
	var card := VBoxContainer.new()
	card.name = "Companion_" + cid
	card.add_theme_constant_override("separation", 1)
	var top := HBoxContainer.new()
	top.name = "TopLine"
	top.add_theme_constant_override("separation", 4)
	var tip_data := {
		"title": cname,
		"fact": badge_s,
		"summary": sub_s if sub_s != "" else _t("ui.outliner.click_to_open_in_companions_b"),
	}
	var name_btn := _small_button(("[!] " if warn else "") + cname)
	name_btn.name = "NameButton"
	name_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_btn.custom_minimum_size = Vector2(72, 18)
	name_btn.pressed.connect(func(): companion_requested.emit(ckind, cid))
	name_btn.accessibility_name = "%s, %s%s" % [cname, badge_s, (", " + sub_s) if sub_s != "" else ""]
	TooltipLayer.set_tip(name_btn, tip_data)
	top.add_child(name_btn)
	if badge_s != "":
		var pill := _pill(badge_s, warn, Color("#F6DC8A") if warn else Color("#8FD49E"))
		pill.name = "CompanionBadge"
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
	x.accessibility_name = _t("ui.outliner.unpin", {"p0": cname})
	TooltipLayer.set_tip(x, _t("ui.outliner.unpin_delete"))
	x.pressed.connect(func(): unpin_requested.emit(pin_id))
	top.add_child(x)
	name_btn.gui_input.connect(func(e: InputEvent):
		if e is InputEventKey and e.is_pressed() and (e as InputEventKey).physical_keycode == KEY_DELETE:
			unpin_requested.emit(pin_id))
	card.add_child(top)
	if sub_s != "":
		var sub_wrap := MarginContainer.new()
		sub_wrap.add_theme_constant_override("margin_left", 4)
		sub_wrap.add_theme_constant_override("margin_bottom", 2)
		var sub := Label.new()
		sub.name = "CompanionSummary"
		sub.text = sub_s
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sub.add_theme_font_size_override("font_size", 11)
		sub.add_theme_color_override("font_color", Color("#E87A5D") if warn else Color("#B9A88A"))
		sub.mouse_filter = Control.MOUSE_FILTER_STOP
		sub.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		TooltipLayer.set_tip(sub, tip_data)
		sub.gui_input.connect(func(e: InputEvent):
			if e is InputEventMouseButton and e.pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				companion_requested.emit(ckind, cid))
		sub_wrap.add_child(sub)
		card.add_child(sub_wrap)
	_rows.add_child(card)


func _person_row(p: Dictionary) -> void:
	var card := VBoxContainer.new()
	card.name = "Pin_" + str(p.id)
	card.add_theme_constant_override("separation", 1)
	var top := HBoxContainer.new()
	top.name = "TopLine"
	top.add_theme_constant_override("separation", 4)
	var alive: bool = bool(p.alive)
	var where: String = _t("ui.outliner.died") if not alive else (_t("ui.outliner.travelling") if bool(p.get("travelling", false)) else str(p.place))
	var pid: String = str(p.id)
	var tip_data: Dictionary = {"title": str(p.name), "fact": str(p.get("realm", "")), "summary": "%s · %s %+d" % [where, _t_dyn(str(p.band)), int(p.attitude)]}
	var name_btn := _small_button(str(p.name))
	name_btn.name = "NameButton"
	name_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_btn.custom_minimum_size = Vector2(72, 18)
	name_btn.pressed.connect(func(): person_requested.emit(pid))
	name_btn.accessibility_name = "%s, %s%s" % [str(p.name), where, ("" if not alive else ", " + _t_dyn(str(p.band)))]
	TooltipLayer.set_tip(name_btn, tip_data)
	top.add_child(name_btn)
	if alive and str(p.get("band", "")) != "":
		var band_str: String = str(p.band)
		var pill := _pill(_t_dyn(band_str), false, _band_color(band_str))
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
	x.accessibility_name = _t("ui.outliner.unpin", {"p0": str(p.name)})
	TooltipLayer.set_tip(x, _t("ui.outliner.unpin_delete"))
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
	sub.text = where if alive else ("† " + _t("ui.outliner.died"))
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
	var when: String = _t("ui.map.here") if is_here else (_t("ui.outliner.seasons", {"p0": ("%.1f" % float(r.seasons))}) if float(r.seasons) >= 0.0 else _t("ui.outliner.no_route"))
	row.add_child(_pill(when, is_here))
	_rows.add_child(row)
	b.accessibility_name = "%s, %s" % [text, when]


func _quest_row(q: Dictionary) -> void:
	var qid: String = str(q.get("id", ""))
	var qname: String = str(q.get("name", qid))
	var warn: bool = bool(q.get("tight_deadline_warn", q.get("warn", false)))
	var stage_n: int = int(q.get("stage", 1))
	var stage_cnt: int = maxi(1, int(q.get("stage_count", 1)))
	var left: int = int(q.get("seasons_left", 0))
	var place_nm: String = str(q.get("target_place", ""))
	var stage_txt: String = str(q.get("stage_text", ""))
	if stage_txt == "":
		stage_txt = "%d/%d %s%s" % [stage_n, stage_cnt, str(q.get("current_kind", "")), (" · " + place_nm) if place_nm != "" else ""]

	var col := VBoxContainer.new()
	col.name = "Quest_" + qid
	var b := _small_button(("%s%s" % ["[!] " if warn else "", qname]))
	b.pressed.connect(func(): quest_requested.emit(qid))
	col.add_child(b)
	var sub := _small_label("  %s · %d mùa" % [stage_txt, left])
	if warn:
		sub.add_theme_color_override("font_color", Color("#E87A5D"))
	col.add_child(sub)
	b.accessibility_name = "%s, %s, %d mùa%s" % [qname, stage_txt, left, (", gấp hạn" if warn else "")]
	TooltipLayer.set_tip(b, {
		"title": qname,
		"fact": "%s · %d mùa còn lại" % [stage_txt, left],
		"summary": _t("ui.outliner.gap_han_nhan_e_mo_so_uy_thac") if warn else _t("ui.outliner.nhan_e_mo_so_uy_thac"),
	})
	_rows.add_child(col)


func _story_row(st: Dictionary) -> void:
	var sid: String = str(st.get("id", ""))
	var sname: String = str(st.get("name", sid))
	var stage_lbl: String = str(st.get("stage_label", st.get("stage", "")))
	var budget_left: int = int(st.get("budget_left", 0))

	var col := VBoxContainer.new()
	col.name = "Story_" + sid
	var b := _small_button("✦ " + sname)
	b.pressed.connect(func(): story_requested.emit(sid))
	col.add_child(b)
	var sub := _small_label("  %s" % stage_lbl)
	col.add_child(sub)
	b.accessibility_name = "%s, %s" % [sname, stage_lbl]
	TooltipLayer.set_tip(b, {
		"title": sname,
		"fact": stage_lbl,
		"summary": _t("ui.outliner.ngan_sach_chuoi_con_lt_nhan_e_xem_trong_muc", {"p0": budget_left}),
	})
	_rows.add_child(col)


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
