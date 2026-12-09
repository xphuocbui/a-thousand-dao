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

const _W := preload("res://src/ui/windows/window_ui_helpers.gd")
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
	_W.clear(_rows)
	var any: bool = false
	var start_sec := func(title: String) -> void:
		if _rows.get_child_count() > 0:
			_divider()
		_heading(title)
	var ev: Dictionary = v.get("event", {})
	var mercy: Dictionary = Dictionary(v.get("mercy", {}))
	if not ev.is_empty() or not mercy.is_empty():
		start_sec.call(_t("ui.outliner.ongoing"))
		if not ev.is_empty():
			_rows.add_child(
				_small_button(
					"! " + _t("ui.outliner.event_waiting", {"p0": str(ev.title)}),
					"EventWaiting",
					{"title": _t("ui.outliner.event_waiting_2"), "summary": str(ev.title)},
					func(): event_requested.emit()
				)
			)
		if not mercy.is_empty():
			_rows.add_child(
				_small_button(
					"! " + _t("ui.outliner.mercy", {"p0": str(mercy.get("title", _t("ui.outliner.duel")))}),
					"MercyWaiting",
					{
						"title": _t("ui.outliner.inh_oat_sinh_tu_mercy"),
						"summary": _t("ui.outliner.click_to_choose_spare_or_kill")
					},
					func(): event_requested.emit()
				)
			)
		any = true
	for sec in [
		[Array(v.get("quests", [])), _t("ui.outliner.quests"), _quest_row],
		[Array(v.get("stories", [])), _t("ui.outliner.stories"), _story_row],
		[Array(v.get("people", [])), _t("ui.outliner.people"), _person_row],
		[Array(v.get("companions", [])), _t("ui.fight.companions"), _companion_row],
	]:
		var items: Array = sec[0]
		if not items.is_empty():
			start_sec.call(str(sec[1]))
			for item in items:
				if item is Dictionary:
					(sec[2] as Callable).call(item)
			any = true
	var home: Dictionary = v.get("home", {})
	var seat: Dictionary = v.get("seat", {})
	if not home.is_empty() or not seat.is_empty():
		start_sec.call(_t("ui.outliner.places"))
		if not home.is_empty():
			_place_row(_t("ui.outliner.home") + ": " + str(home.name), home, true)
		if not seat.is_empty():
			_place_row(_t("ui.outliner.seat") + ": " + str(seat.name), seat, false)
	if not any:
		if _rows.get_child_count() > 0:
			_divider()
		var l := _small_label(_t("ui.outliner.nothing_pinned_yet"))
		l.name = "Empty"
		_W.ctl(
			l,
			{
				"fs": 11,
				"fc": Color(0.74, 0.66, 0.54, 0.78),
				"mf": Control.MOUSE_FILTER_STOP,
				"tip":
				{
					"title": _t("ui.outliner.outliner"),
					"summary": _t("ui.outliner.pin_a_person_or_a_place_the_pin_button_on_it")
				}
			}
		)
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
	var box := _W.margin(_rows, 0, 0, 2, 2, false, "SectionDivider")
	var line := _W.rule(box, Color("#C9A25A", 0.38), 1.0)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _heading(text: String) -> void:
	_W.lbl(_rows, text.to_upper(), 11, Color("#C9A25A"), false, &"WoodRowLabel")


func _pill(text: String, accent: bool = false, tint: Color = Color("#D8C6A0")) -> PanelContainer:
	var st := _W.sb(
		Color("#342414") if accent else Color("#1C120B"),
		Color("#C9A25A") if accent else Color("#6E5432"),
		1,
		3,
		4.0,
		0.0
	)
	st.content_margin_bottom = 1.0
	var p := _W.panel(null, st)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := _W.lbl(p, text, 10, Color("#F6DC8A") if accent else tint)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	return p


func _band_color(band: String) -> Color:
	if band in ["close", "friendly", "warm"]:
		return Color("#8FD49E")
	if band in ["hostile", "cold"]:
		return Color("#E8907E")
	return Color("#C6B698")


func _make_unpin_btn(who: String, pin_id: String) -> Button:
	var x := _W.btn(
		null,
		"×",
		func(): unpin_requested.emit(pin_id),
		"Unpin",
		&"",
		Vector2(18, 18),
		_t("ui.outliner.unpin_delete"),
		false,
		13
	)
	_W.ctl(x, {"sfv": Control.SIZE_SHRINK_CENTER, "a11y": _t("ui.outliner.unpin", {"p0": who})})
	var x_norm := _W.sb(Color("#2B1C12", 0.90), Color("#C9A25A", 0.82), 1, 3, 2.0, 0.0)
	var x_hov := _W.sb_dup(x_norm, Color("#4A2B18"), Color("#F6DC8A"))
	_W.apply_btn_styles(
		x,
		x_norm,
		x_hov,
		x_hov,
		null,
		false,
		{"c": Color("#F3D58A"), "h": Color("#FFF8DE"), "f": Color("#FFF8DE"), "p": Color("#FFF8DE")}
	)
	x.add_theme_stylebox_override(&"focus", x_hov)
	return x


func _add_pin_card(
	card_name: String,
	label_txt: String,
	a11y: String,
	tip_data: Dictionary,
	pin_who: String,
	pin_id: String,
	on_open: Callable,
	pill: Control,
	sub_text: String,
	sub_col: Color,
	sub_wrap_name: String = "",
	sub_lbl_name: String = ""
) -> void:
	var card := _W.vbox(_rows, 1, card_name)
	var top := _W.hbox(card, 4, "TopLine")
	var name_btn := _small_button(label_txt, "NameButton", tip_data, on_open)
	_W.ctl(name_btn, {"sfh": Control.SIZE_EXPAND_FILL, "min": Vector2(72, 18), "a11y": a11y})
	name_btn.gui_input.connect(
		func(e: InputEvent):
			if e is InputEventKey and e.is_pressed() and (e as InputEventKey).physical_keycode == KEY_DELETE:
				unpin_requested.emit(pin_id)
	)
	top.add_child(name_btn)
	if pill != null:
		top.add_child(pill)
	top.add_child(_make_unpin_btn(pin_who, pin_id))
	if sub_text != "":
		var sub_wrap := _W.margin(card, 4, 0, 0, 2, false, sub_wrap_name)
		var sub := _W.wlbl(sub_wrap, sub_text, 11, sub_col, &"", sub_lbl_name, true)
		_W.ctl(
			sub,
			{"clip": false, "overrun": TextServer.OVERRUN_NO_TRIMMING, "mf": Control.MOUSE_FILTER_STOP, "tip": tip_data}
		)
		sub.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		TooltipLayer.set_clickable(sub, true)
		sub.gui_input.connect(
			func(e: InputEvent):
				if (
					e is InputEventMouseButton
					and e.pressed
					and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
				):
					on_open.call()
		)


func _companion_row(c: Dictionary) -> void:
	var ckind: String = str(c.get("kind", "beast"))
	var cid: String = str(c.get("id", ""))
	var pin_id: String = str(c.get("pin_id", cid if ckind == "beast" else (OutlinerPins.COLONY_PREFIX + cid)))
	var cname: String = str(c.get("name", cid))
	var badge_s: String = str(c.get("badge", c.get("status", "")))
	var sub_s: String = str(c.get("summary", ""))
	var warn: bool = bool(c.get("warn", false))
	var pill: PanelContainer = null
	if badge_s != "":
		pill = _pill(badge_s, warn, Color("#F6DC8A") if warn else Color("#8FD49E"))
		pill.name = "CompanionBadge"
	_add_pin_card(
		"Companion_" + cid,
		("[!] " if warn else "") + cname,
		"%s, %s%s" % [cname, badge_s, (", " + sub_s) if sub_s != "" else ""],
		{
			"title": cname,
			"fact": badge_s,
			"summary": sub_s if sub_s != "" else _t("ui.outliner.click_to_open_in_companions_b")
		},
		cname,
		pin_id,
		func(): companion_requested.emit(ckind, cid),
		pill,
		sub_s,
		Color("#E87A5D") if warn else Color("#B9A88A"),
		"",
		"CompanionSummary"
	)


func _person_row(p: Dictionary) -> void:
	var alive: bool = bool(p.alive)
	var where: String = (
		_t("ui.outliner.died")
		if not alive
		else (_t("ui.outliner.travelling") if bool(p.get("travelling", false)) else str(p.place))
	)
	var pid: String = str(p.id)
	var pill: PanelContainer = null
	if alive and str(p.get("band", "")) != "":
		var band_str: String = str(p.band)
		pill = _pill(_t_dyn(band_str), false, _band_color(band_str))
		pill.name = "AttitudePill"
	_add_pin_card(
		"Pin_" + pid,
		str(p.name),
		"%s, %s%s" % [str(p.name), where, "" if not alive else (", " + _t_dyn(str(p.band)))],
		{
			"title": str(p.name),
			"fact": str(p.get("realm", "")),
			"summary": "%s · %s %+d" % [where, _t_dyn(str(p.band)), int(p.attitude)]
		},
		str(p.name),
		pid,
		func(): person_requested.emit(pid),
		pill,
		where if alive else ("† " + _t("ui.outliner.died")),
		Color("#B9A88A") if alive else Color("#D48A78"),
		"PlaceLineWrap",
		"PlaceLine"
	)


func _place_row(text: String, r: Dictionary, is_home: bool) -> void:
	var id: String = str(r.id)
	var is_here: bool = bool(r.here)
	var when: String = (
		_t("ui.map.here")
		if is_here
		else (
			_t("ui.outliner.seasons", {"p0": "%.1f" % float(r.seasons)})
			if float(r.seasons) >= 0.0
			else _t("ui.outliner.no_route")
		)
	)
	var row := _W.hbox(_rows, 4)
	var b := _small_button(
		text, "", null, (func(): abode_requested.emit()) if is_home else (func(): place_requested.emit(id))
	)
	_W.ctl(b, {"sfh": Control.SIZE_EXPAND_FILL, "min": Vector2(96, 20), "a11y": "%s, %s" % [text, when]})
	row.add_child(b)
	row.add_child(_pill(when, is_here))


func _quest_row(q: Dictionary) -> void:
	var qid: String = str(q.get("id", ""))
	var qname: String = str(q.get("name", qid))
	var warn: bool = bool(q.get("tight_deadline_warn", q.get("warn", false)))
	var left: int = int(q.get("seasons_left", 0))
	var place_nm: String = str(q.get("target_place", ""))
	var stage_txt: String = str(q.get("stage_text", ""))
	if stage_txt == "":
		stage_txt = (
			"%d/%d %s%s"
			% [
				int(q.get("stage", 1)),
				maxi(1, int(q.get("stage_count", 1))),
				str(q.get("current_kind", "")),
				(" · " + place_nm) if place_nm != "" else ""
			]
		)
	var col := _W.vbox(_rows, -1, "Quest_" + qid)
	var b := _small_button(
		("[!] " if warn else "") + qname,
		"",
		{
			"title": qname,
			"fact": "%s · %d mùa còn lại" % [stage_txt, left],
			"summary": _t("ui.outliner.gap_han_nhan_e_mo_so_uy_thac" if warn else "ui.outliner.nhan_e_mo_so_uy_thac")
		},
		func(): quest_requested.emit(qid)
	)
	b.accessibility_name = "%s, %s, %d mùa%s" % [qname, stage_txt, left, ", gấp hạn" if warn else ""]
	col.add_child(b)
	var sub := _small_label("  %s · %d mùa" % [stage_txt, left])
	if warn:
		sub.add_theme_color_override("font_color", Color("#E87A5D"))
	col.add_child(sub)


func _story_row(st: Dictionary) -> void:
	var sid: String = str(st.get("id", ""))
	var sname: String = str(st.get("name", sid))
	var stage_lbl: String = str(st.get("stage_label", st.get("stage", "")))
	var col := _W.vbox(_rows, -1, "Story_" + sid)
	var b := _small_button(
		"✦ " + sname,
		"",
		{
			"title": sname,
			"fact": stage_lbl,
			"summary":
			_t("ui.outliner.ngan_sach_chuoi_con_lt_nhan_e_xem_trong_muc", {"p0": int(st.get("budget_left", 0))})
		},
		func(): story_requested.emit(sid)
	)
	b.accessibility_name = "%s, %s" % [sname, stage_lbl]
	col.add_child(b)
	col.add_child(_small_label("  %s" % stage_lbl))


func _small_button(
	text: String, node_name: String = "", tip: Variant = null, on_pressed: Callable = Callable()
) -> Button:
	var b := _W.btn(null, text, on_pressed, node_name, &"", Vector2(96, 20), tip, false, 12)
	b.flat = true
	b.autowrap_mode = TextServer.AUTOWRAP_OFF
	_W.ctl(b, {"align": HORIZONTAL_ALIGNMENT_LEFT, "clip": true, "overrun": TextServer.OVERRUN_TRIM_ELLIPSIS})
	b.add_theme_color_override("font_color", Color("#E8D9B5"))
	b.add_theme_color_override("font_hover_color", Color("#FFF4D4"))
	return b


func _small_label(text: String) -> Label:
	var l := _W.lbl(null, text, 12, null, false, &"WoodLabel")
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	_W.ctl(l, {"clip": true, "overrun": TextServer.OVERRUN_TRIM_ELLIPSIS, "min": Vector2(96, 0)})
	return l
