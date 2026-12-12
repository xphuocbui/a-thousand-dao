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
var _narrow: bool = false
var _last_view: Dictionary = {}


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 3)
	_head.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_head.custom_minimum_size = Vector2.ZERO
	_head.autowrap_mode = TextServer.AUTOWRAP_OFF
	_head.clip_text = true
	_head.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_head.expand_icon = false
	_head.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_apply_head_density()
	var head_ic: Texture2D = UiSymbols.tex("sym_scroll")
	if head_ic != null:
		_head.icon = head_ic
	_head.pressed.connect(_on_head)
	add_child(_head)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 3)
	add_child(_rows)
	set_open(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE:
		var p: Node = get_parent()
		if p is ScrollContainer:
			(p as ScrollContainer).horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	elif what == NOTIFICATION_RESIZED:
		var narrow_now: bool = size.x > 0.0 and size.x < 130.0
		if narrow_now != _narrow:
			_narrow = narrow_now
			_apply_head_density()


func _apply_head_density() -> void:
	_head.add_theme_constant_override(&"icon_max_width", 12 if _narrow else 14)
	_head.add_theme_constant_override(&"h_separation", 3 if _narrow else 5)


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
	var start_sec := func(title: String, sym_id: String = "") -> void:
		if _rows.get_child_count() > 0:
			_divider()
		_heading(title, sym_id)
	var ev: Dictionary = v.get("event", {})
	var mercy: Dictionary = Dictionary(v.get("mercy", {}))
	if not ev.is_empty() or not mercy.is_empty():
		start_sec.call(_t("ui.outliner.ongoing"), "sym_event")
		if not ev.is_empty():
			var ev_btn := _small_button(
				_t("ui.outliner.event_waiting", {"p0": str(ev.title)}),
				"EventWaiting",
				{
					"title": _t("ui.outliner.event_waiting_2"),
					"summary": str(ev.title),
					"icon": UiSymbols.path("sym_event"),
				},
				func(): event_requested.emit(),
				"status_warn",
				14
			)
			_rows.add_child(ev_btn)
		if not mercy.is_empty():
			var mercy_btn := _small_button(
				_t("ui.outliner.mercy", {"p0": str(mercy.get("title", _t("ui.outliner.duel")))}),
				"MercyWaiting",
				{
					"title": _t("ui.outliner.inh_oat_sinh_tu_mercy"),
					"summary": _t("ui.outliner.click_to_choose_spare_or_kill"),
					"icon": UiSymbols.path("status_combat"),
				},
				func(): event_requested.emit(),
				"status_warn",
				14
			)
			_rows.add_child(mercy_btn)
		any = true
	for sec in [
		[Array(v.get("quests", [])), _t("ui.outliner.quests"), "win_quests", _quest_row],
		[Array(v.get("stories", [])), _t("ui.outliner.stories"), "sym_chronicle", _story_row],
		[Array(v.get("people", [])), _t("ui.outliner.people"), "win_relationships", _person_row],
		[Array(v.get("companions", [])), _t("ui.fight.companions"), "win_beasts", _companion_row],
	]:
		var items: Array = sec[0]
		if not items.is_empty():
			start_sec.call(str(sec[1]), str(sec[2]))
			for item in items:
				if item is Dictionary:
					(sec[3] as Callable).call(item)
			any = true
	var home: Dictionary = v.get("home", {})
	var seat: Dictionary = v.get("seat", {})
	if not home.is_empty() or not seat.is_empty():
		start_sec.call(_t("ui.outliner.places"), "win_places")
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
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var line := _W.rule(box, Color("#C9A25A", 0.38), 1.0)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _heading(text: String, sym_id: String = "") -> void:
	var row := _W.hbox(_rows, 4, "SectionHeading", true)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if sym_id != "":
		var t: Texture2D = UiSymbols.tex(sym_id)
		if t != null:
			var ic := _W.tex_rect(row, t, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "SectionIcon")
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lbl := _W.lbl(row, text.to_upper(), 11, Color("#C9A25A"), false, &"WoodRowLabel", "", true)
	_W.ctl(
		lbl,
		{
			"sfv": Control.SIZE_SHRINK_CENTER,
			"mf": Control.MOUSE_FILTER_IGNORE,
			"clip": true,
			"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS,
			"min": Vector2.ZERO,
		}
	)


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
	var l := _W.lbl(p, text, 12, Color("#F6DC8A") if accent else tint)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	return p


func _band_color(band: String) -> Color:
	if band in ["close", "friendly", "warm"]:
		return RosewoodTheme.semantic_good_wood()
	if band in ["hostile", "cold"]:
		return RosewoodTheme.semantic_bad_wood()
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
	sub_lbl_name: String = "",
	leading: Control = null,
	sub_sym_id: String = ""
) -> void:
	var card := _W.vbox(_rows, 1, card_name, true)
	var top := _W.hbox(card, 4, "TopLine", true)
	if leading != null:
		top.add_child(leading)
	var name_btn := _small_button(label_txt, "NameButton", tip_data, on_open)
	_W.ctl(name_btn, {"sfh": Control.SIZE_EXPAND_FILL, "min": Vector2(0, 20), "a11y": a11y})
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
		sub_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sub_parent: Control = sub_wrap
		if sub_sym_id != "":
			var sub_tex: Texture2D = UiSymbols.tex(sub_sym_id)
			if sub_tex != null:
				var sub_row := _W.hbox(sub_wrap, 4)
				sub_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				var sub_ic := _W.tex_rect(
					sub_row, sub_tex, Vector2(12, 12), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "SubIcon"
				)
				sub_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				sub_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
				sub_parent = sub_row
		var sub := _W.wlbl(sub_parent, sub_text, 12, sub_col, &"", sub_lbl_name, true)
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


func _make_person_avatar(p: Dictionary, alive: bool) -> Control:
	var ptex: Texture2D = null
	var raw_port: Variant = p.get("portrait", null)
	if raw_port is Texture2D:
		ptex = raw_port as Texture2D
	elif raw_port is Dictionary and not (raw_port as Dictionary).is_empty():
		ptex = PortraitPicker.texture_for(raw_port as Dictionary)
	if ptex != null:
		var med: Control = Illustrated.medallion(ptex, 20.0, not alive, _loc())
		med.name = "PersonAvatar"
		med.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return med
	var fallback_tex: Texture2D = UiSymbols.tex("win_character")
	if fallback_tex == null:
		return null
	var sock := _W.panel(
		null,
		_W.sb(Color("#1A100A", 0.92), Illustrated.BRASS_DIM if alive else Illustrated.SEPIA, 1, 10, 1.0, 1.0),
		"PersonAvatar"
	)
	sock.custom_minimum_size = Vector2(20, 20)
	sock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not alive:
		sock.modulate = Color(0.75, 0.70, 0.65, 0.78)
	var tr := _W.tex_rect(sock, fallback_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "AvatarIcon")
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return sock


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
		pill = _pill(badge_s, warn, Color("#F6DC8A") if warn else RosewoodTheme.semantic_good_wood())
		pill.name = "CompanionBadge"
	var lead_sym: String = "status_warn" if warn else ("sym_insect" if ckind == "colony" else "sym_beast")
	var lead_tex: Texture2D = UiSymbols.tex(lead_sym)
	var leading: Control = null
	if lead_tex != null:
		var lead_px: float = 14.0
		var ic := _W.tex_rect(
			null, lead_tex, Vector2(lead_px, lead_px), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "CompanionIcon"
		)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		leading = ic
	_add_pin_card(
		"Companion_" + cid,
		cname,
		"%s, %s%s" % [cname, badge_s, (", " + sub_s) if sub_s != "" else ""],
		{
			"title": cname,
			"fact": badge_s,
			"summary": sub_s if sub_s != "" else _t("ui.outliner.click_to_open_in_companions_b"),
			"icon": UiSymbols.path("sym_insect" if ckind == "colony" else "win_beasts"),
		},
		cname,
		pin_id,
		func(): companion_requested.emit(ckind, cid),
		pill,
		sub_s,
		RosewoodTheme.semantic_bad_wood() if warn else Color("#B9A88A"),
		"",
		"CompanionSummary",
		leading
	)


func _person_row(p: Dictionary) -> void:
	var alive: bool = bool(p.alive)
	var where: String = (
		_t("ui.outliner.died")
		if not alive
		else (_t("ui.outliner.travelling") if bool(p.get("travelling", false)) else str(p.place))
	)
	var pid: String = str(p.id)
	var band_str: String = str(p.get("band", ""))
	var pill: PanelContainer = null
	if alive and band_str != "":
		pill = _pill(_t_dyn(band_str), false, _band_color(band_str))
		pill.name = "AttitudePill"
	var loc_tint: Color = Color("#D48A78")
	if alive:
		loc_tint = Color("#B9A88A").lerp(_band_color(band_str), 0.35) if band_str != "" else Color("#B9A88A")
	_add_pin_card(
		"Pin_" + pid,
		str(p.name),
		"%s, %s%s" % [str(p.name), where, "" if not alive else (", " + _t_dyn(band_str))],
		{
			"title": str(p.name),
			"fact": str(p.get("realm", "")),
			"summary": "%s · %s %+d" % [where, _t_dyn(band_str), int(p.attitude)],
			"icon": UiSymbols.path("win_relationships"),
		},
		str(p.name),
		pid,
		func(): person_requested.emit(pid),
		pill,
		where if alive else ("† " + _t("ui.outliner.died")),
		loc_tint,
		"PlaceLineWrap",
		"PlaceLine",
		_make_person_avatar(p, alive),
		"win_places" if alive else ""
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
	var row := _W.hbox(_rows, 4, "", true)
	var sym_id: String = "win_abode" if is_home else "win_sect"
	var b := _small_button(
		text,
		"",
		null,
		(func(): abode_requested.emit()) if is_home else (func(): place_requested.emit(id)),
		sym_id,
		14
	)
	_W.ctl(b, {"sfh": Control.SIZE_EXPAND_FILL, "min": Vector2(0, 20), "a11y": "%s, %s" % [text, when]})
	row.add_child(b)
	row.add_child(_pill(when, is_here))


func _quest_row(q: Dictionary) -> void:
	var qid: String = str(q.get("id", ""))
	var qname: String = str(q.get("name", qid))
	var warn: bool = bool(q.get("tight_deadline_warn", q.get("warn", false)))
	var left: int = int(q.get("seasons_left", 0))
	var place_nm: String = str(q.get("target_place", ""))
	var st_cur: int = maxi(1, int(q.get("stage", 1)))
	var st_tot: int = maxi(1, int(q.get("stage_count", 1)))
	var stage_txt: String = str(q.get("stage_text", ""))
	if stage_txt == "":
		stage_txt = (
			"%d/%d %s%s"
			% [
				st_cur,
				st_tot,
				str(q.get("current_kind", "")),
				(" · " + place_nm) if place_nm != "" else ""
			]
		)
	var col := _W.vbox(_rows, 2, "Quest_" + qid, true)
	var top := _W.hbox(col, 4, "QuestTopRow", true)
	if warn:
		var wtex: Texture2D = UiSymbols.tex("status_warn")
		if wtex != null:
			var wic := _W.tex_rect(
				top, wtex, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "UrgentIcon"
			)
			wic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			wic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var b := _small_button(
		qname,
		"",
		{
			"title": qname,
			"fact": "%s · %d mùa còn lại" % [stage_txt, left],
			"summary": _t("ui.outliner.gap_han_nhan_e_mo_so_uy_thac" if warn else "ui.outliner.nhan_e_mo_so_uy_thac"),
			"icon": UiSymbols.path("status_warn" if warn else "win_quests"),
		},
		func(): quest_requested.emit(qid)
	)
	_W.ctl(b, {"sfh": Control.SIZE_EXPAND_FILL, "min": Vector2(0, 20)})
	b.accessibility_name = "%s, %s, %d mùa%s" % [qname, stage_txt, left, ", gấp hạn" if warn else ""]
	top.add_child(b)
	var sub := _small_label("  %s · %d mùa" % [stage_txt, left])
	if warn:
		sub.add_theme_color_override("font_color", RosewoodTheme.semantic_bad_wood())
	col.add_child(sub)
	if st_tot > 1:
		var bar_wrap := _W.margin(col, 4, 2, 1, 2, false, "QuestProgressWrap")
		bar_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pb := ProgressBar.new()
		pb.name = "QuestProgress"
		pb.show_percentage = false
		pb.min_value = 0.0
		pb.max_value = float(st_tot)
		pb.value = float(clampi(st_cur, 0, st_tot))
		pb.custom_minimum_size = Vector2(0.0, 3.0)
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pb.add_theme_stylebox_override(&"background", _W.sb(Color("#1A100A", 0.92), Color.TRANSPARENT, 0, 1))
		pb.add_theme_stylebox_override(
			&"fill", _W.sb(RosewoodTheme.semantic_bad_bar() if warn else Color("#D4A84E"), Color.TRANSPARENT, 0, 1)
		)
		bar_wrap.add_child(pb)


func _story_row(st: Dictionary) -> void:
	var sid: String = str(st.get("id", ""))
	var sname: String = str(st.get("name", sid))
	var stage_lbl: String = str(st.get("stage_label", st.get("stage", "")))
	var col := _W.vbox(_rows, -1, "Story_" + sid, true)
	var b := _small_button(
		sname,
		"",
		{
			"title": sname,
			"fact": stage_lbl,
			"summary":
			_t("ui.outliner.ngan_sach_chuoi_con_lt_nhan_e_xem_trong_muc", {"p0": int(st.get("budget_left", 0))}),
			"icon": UiSymbols.path("sym_chronicle"),
		},
		func(): story_requested.emit(sid),
		"sym_chronicle",
		14
	)
	b.accessibility_name = "%s, %s" % [sname, stage_lbl]
	col.add_child(b)
	col.add_child(_small_label("  %s" % stage_lbl))


func _small_button(
	text: String,
	node_name: String = "",
	tip: Variant = null,
	on_pressed: Callable = Callable(),
	sym_id: String = "",
	icon_px: int = 14
) -> Button:
	var b := _W.btn(null, text, on_pressed, node_name, &"", Vector2(0, 20), tip, false, 12)
	b.flat = true
	b.autowrap_mode = TextServer.AUTOWRAP_OFF
	_W.ctl(
		b,
		{
			"sfh": Control.SIZE_EXPAND_FILL,
			"align": HORIZONTAL_ALIGNMENT_LEFT,
			"clip": true,
			"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS,
		}
	)
	b.add_theme_color_override("font_color", Color("#E8D9B5"))
	b.add_theme_color_override("font_hover_color", Color("#FFF4D4"))
	if sym_id != "":
		var t: Texture2D = UiSymbols.tex(sym_id)
		if t != null:
			b.icon = t
			b.expand_icon = false
			b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			b.add_theme_constant_override(&"icon_max_width", icon_px)
			b.add_theme_constant_override(&"h_separation", 4)
	return b


func _small_label(text: String) -> Label:
	var l := _W.lbl(null, text, 12, null, false, &"WoodLabel", "", true)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	_W.ctl(
		l,
		{
			"sfh": Control.SIZE_EXPAND_FILL,
			"clip": true,
			"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS,
			"min": Vector2.ZERO,
		}
	)
	return l
