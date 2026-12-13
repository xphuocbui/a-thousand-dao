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
const _VI_QUEST_TPL_PATH := "res://assets/data/l10n/vi/quest_templates.json"
const _EVENT_L10N_DOMAINS := ["events_stories", "events_templates", "events_hooks", "events_cultivation"]

static var _vi_quest_tpl_cache: Dictionary = {}
static var _vi_quest_tpl_loaded: bool = false
static var _vi_event_by_id: Dictionary = {}
static var _vi_event_exact: Dictionary = {}
static var _vi_event_param: Array[Dictionary] = []
static var _vi_event_loaded: bool = false
static var _qid_tpl_re: RegEx = null

var _head := Button.new()
var _head_mark := Label.new()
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
	var head_ic: Texture2D = UiSymbols.tex("win_news")
	if head_ic != null:
		_head.icon = head_ic
	_head_mark.name = "CollapseMark"
	_head_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_head_mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_head_mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_head_mark.add_theme_font_size_override(&"font_size", 13)
	_head_mark.add_theme_color_override(&"font_color", Color("#D8B66E"))
	_head_mark.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	_head_mark.offset_left = -20.0
	_head_mark.offset_right = -6.0
	_head_mark.offset_top = -9.0
	_head_mark.offset_bottom = 9.0
	_head.add_child(_head_mark)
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
	_head.add_theme_constant_override(&"icon_max_width", 12 if _narrow else 16)
	_head.add_theme_constant_override(&"h_separation", 4 if _narrow else 6)


func _on_head() -> void:
	set_open(not _open)
	toggled.emit(_open)


## Expands or collapses the rows.
func set_open(on: bool) -> void:
	_open = on
	_rows.visible = on
	_head.text = _t("ui.outliner.outliner")
	_head_mark.text = "−" if on else "+"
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
		start_sec.call(_t("ui.outliner.ongoing"), "ornament:seal_vermilion")
		if not ev.is_empty():
			var ev_title: String = _resolve_event_title(ev)
			var ev_btn := _small_button(
				_t("ui.outliner.event_waiting", {"p0": ev_title}),
				"EventWaiting",
				{
					"title": _t("ui.outliner.event_waiting_2"),
					"summary": ev_title,
					"icon": _sym_path("ornament:seal_vermilion"),
				},
				func(): event_requested.emit(),
				"ornament:seal_vermilion",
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
					"icon": _sym_path("badge_combat_jian"),
				},
				func(): event_requested.emit(),
				"badge_combat_jian",
				14
			)
			_rows.add_child(mercy_btn)
		any = true
	for sec in [
		[Array(v.get("quests", [])), _t("ui.outliner.quests"), "win_quests", _quest_row],
		[Array(v.get("stories", [])), _t("ui.outliner.stories"), "win_news", _story_row],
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
	var strip := _W.panel(
		_rows,
		_W.sb(Color("#1A100A", 0.72), Color("#C9A25A", 0.36), 1, 3, 5.0, 2.0),
		"SectionHeading"
	)
	strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := _W.hbox(strip, 5, "SectionHeadingRow", true)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if sym_id != "":
		var t: Texture2D = _sym_tex(sym_id)
		if t != null:
			var ic := _W.tex_rect(row, t, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "SectionIcon")
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lbl := _W.lbl(row, text.to_upper(), 11, Color("#DFB968"), false, &"WoodRowLabel", "", true)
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


func _pill(text: String, accent: bool = false, tint: Color = Color("#E4D2AD"), is_here_pill: bool = false) -> PanelContainer:
	var bg: Color = Color("#1B110B")
	var bd: Color = Color("#8A6C3C")
	var fg: Color = tint
	if is_here_pill:
		bg = Color("#193828")
		bd = Color("#DFB864")
		fg = Color("#F8E5A6")
	elif accent:
		bg = Color("#3F2713")
		bd = Color("#E0A84F")
		fg = Color("#FFF0C2")
	var st := _W.sb(bg, bd, 1, 4, 6.0 if is_here_pill else 5.0, 1.0)
	st.content_margin_bottom = 1.0
	var p := _W.panel(null, st)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := _W.lbl(p, text, 11, fg)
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
		var med: Control = Illustrated.medallion(ptex, 22.0, not alive, _loc())
		med.name = "PersonAvatar"
		med.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return med
	var fallback_tex: Texture2D = UiSymbols.tex("win_character")
	if fallback_tex == null:
		return null
	var sock := _W.panel(
		null,
		_W.sb(Color("#1A100A", 0.94), Illustrated.BRASS if alive else Illustrated.SEPIA, 1, 11, 2.0, 2.0),
		"PersonAvatar"
	)
	sock.custom_minimum_size = Vector2(22, 22)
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
	var lead_sym: String = "ornament:seal_vermilion" if warn else "win_beasts"
	var lead_tex: Texture2D = _sym_tex(lead_sym)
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
			"icon": _sym_path("win_beasts"),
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
	row.add_child(_pill(when, is_here, Color("#E4D2AD"), is_here))


func _quest_row(q: Dictionary) -> void:
	var qid: String = str(q.get("id", ""))
	var qname: String = _resolve_quest_title(q)
	var warn: bool = bool(q.get("tight_deadline_warn", q.get("warn", false)))
	var left: int = int(q.get("seasons_left", 0))
	var seasons_str: String = _seasons_text(left)
	var place_nm: String = str(q.get("target_place", ""))
	var st_cur: int = maxi(1, int(q.get("stage", 1)))
	var st_tot: int = maxi(1, int(q.get("stage_count", 1)))
	var stage_txt: String = str(q.get("stage_text", ""))
	if stage_txt == "":
		var kind_lbl: String = _stage_kind_label(str(q.get("current_kind", "")))
		var stage_head: String = ("%d/%d %s" % [st_cur, st_tot, kind_lbl]).strip_edges()
		stage_txt = "%s%s" % [stage_head, (" · " + place_nm) if place_nm != "" else ""]
	var col := _W.vbox(_rows, 2, "Quest_" + qid, true)
	var top := _W.hbox(col, 4, "QuestTopRow", true)
	if warn:
		var wtex: Texture2D = _sym_tex("ornament:seal_vermilion")
		if wtex != null:
			var wic := _W.tex_rect(
				top, wtex, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "UrgentIcon"
			)
			wic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			wic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var urgent_summary: String = _t("ui.outliner.gap_han_nhan_e_mo_so_uy_thac")
	var b := _small_button(
		qname,
		"",
		{
			"title": qname,
			"fact": "%s · %s" % [stage_txt, seasons_str],
			"summary": urgent_summary if warn else _t("ui.outliner.nhan_e_mo_so_uy_thac"),
			"icon": _sym_path("ornament:seal_vermilion" if warn else "win_quests"),
		},
		func(): quest_requested.emit(qid)
	)
	_W.ctl(b, {"sfh": Control.SIZE_EXPAND_FILL, "min": Vector2(0, 20)})
	b.accessibility_name = "%s, %s, %s%s" % [qname, stage_txt, seasons_str, (", " + urgent_summary) if warn else ""]
	top.add_child(b)
	var sub := _small_label("  %s · %s" % [stage_txt, seasons_str])
	sub.add_theme_color_override(
		"font_color", RosewoodTheme.semantic_bad_wood() if warn else Color("#C4B395")
	)
	col.add_child(sub)
	if st_tot > 1:
		var bar_wrap := _W.margin(col, 4, 2, 1, 3, false, "QuestProgressWrap")
		bar_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if st_tot <= 6:
			var pips := _W.hbox(bar_wrap, 3, "QuestStagePips", true)
			pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var lit_col: Color = RosewoodTheme.semantic_bad_bar() if warn else Color("#DFB454")
			var done_col: Color = RosewoodTheme.semantic_bad_bar().darkened(0.18) if warn else Color("#A98137")
			var cur_idx: int = clampi(st_cur - 1, 0, st_tot - 1)
			for pi in st_tot:
				var seg := PanelContainer.new()
				seg.name = "StagePip_%d" % pi
				seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				seg.custom_minimum_size = Vector2(0.0, 4.0)
				seg.mouse_filter = Control.MOUSE_FILTER_IGNORE
				var fill_c: Color = Color("#180F0A", 0.94)
				var rim_c: Color = Color("#5C4628", 0.72)
				if pi < cur_idx:
					fill_c = done_col
					rim_c = Color("#C9A25A", 0.75)
				elif pi == cur_idx:
					fill_c = lit_col
					rim_c = Color("#F7DF94", 0.92) if not warn else Color("#F59A92", 0.92)
				seg.add_theme_stylebox_override(&"panel", _W.sb(fill_c, rim_c, 1, 2, 0.0, 0.0))
				pips.add_child(seg)
		else:
			var pb := ProgressBar.new()
			pb.name = "QuestProgress"
			pb.show_percentage = false
			pb.min_value = 0.0
			pb.max_value = float(st_tot)
			pb.value = float(clampi(st_cur, 0, st_tot))
			pb.custom_minimum_size = Vector2(0.0, 4.0)
			pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pb.add_theme_stylebox_override(&"background", _W.sb(Color("#1A100A", 0.94), Color("#6A512E", 0.75), 1, 2))
			pb.add_theme_stylebox_override(
				&"fill", _W.sb(RosewoodTheme.semantic_bad_bar() if warn else Color("#DFB454"), Color.TRANSPARENT, 0, 2)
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
			"icon": _sym_path("win_news"),
		},
		func(): story_requested.emit(sid),
		"win_news",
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
		var t: Texture2D = _sym_tex(sym_id)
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


static func _sym_tex(sym_id: String) -> Texture2D:
	if sym_id.begins_with("ornament:"):
		return UiSymbols.ornament_tex(sym_id.substr(9))
	return UiSymbols.tex(sym_id)


static func _sym_path(sym_id: String) -> String:
	if sym_id.begins_with("ornament:"):
		return UiSymbols.ornament_path(sym_id.substr(9))
	return UiSymbols.path(sym_id)


func _seasons_text(count: int) -> String:
	var l: Loc = _loc()
	if l != null:
		return l.tn("ui.abode.season", "ui.abode.seasons", count, {"n": count})
	return ("%d season" if count == 1 else "%d seasons") % count


func _t_if_has(key: String, fallback: String) -> String:
	var l: Loc = _loc()
	if l != null and l.has_key(key):
		return l.t(key)
	return fallback


func _stage_kind_label(kind: String) -> String:
	var k: String = kind.strip_edges().to_lower()
	if k.is_empty():
		return ""
	var l: Loc = _loc()
	var stage_key: String = "ui.quests.stage." + k
	if l != null and l.has_key(stage_key):
		return l.t(stage_key)
	match k:
		"event":
			return _t_if_has("ui.places.event", "Event")
		"craft":
			return _t_if_has("ui.sect.craft", "Craft")
		"mission":
			return _t_if_has("ui.dyn.mission", "Mission")
		"reach":
			return _t_if_has("ui.abode.breakthrough_tag", "Breakthrough")
		"deliver":
			return "Turn In"
		"visit":
			return "Visit"
		"defeat":
			return "Defeat"
	return k.capitalize()


static func _load_vi_l10n_records(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return {}
	return Dictionary((parsed as Dictionary).get("records", parsed))


static func _ensure_vi_quest_tpl_cache() -> void:
	if _vi_quest_tpl_loaded:
		return
	_vi_quest_tpl_loaded = true
	if _qid_tpl_re == null:
		_qid_tpl_re = RegEx.new()
		_qid_tpl_re.compile("^q_(qt_[A-Za-z0-9_]+)_\\d+_\\d+$")
	var recs: Dictionary = _load_vi_l10n_records(_VI_QUEST_TPL_PATH)
	for k in recs:
		var rec: Variant = recs[k]
		if rec is Dictionary:
			var nm: String = str((rec as Dictionary).get("name", "")).strip_edges()
			if not nm.is_empty():
				_vi_quest_tpl_cache[str(k)] = nm


static func _ensure_vi_event_title_cache() -> void:
	if _vi_event_loaded:
		return
	_vi_event_loaded = true
	for dom in _EVENT_L10N_DOMAINS:
		var recs: Dictionary = _load_vi_l10n_records("res://assets/data/l10n/vi/%s.json" % dom)
		for k in recs:
			var rec: Variant = recs[k]
			if not (rec is Dictionary):
				continue
			var ttl: String = str((rec as Dictionary).get("title", "")).strip_edges()
			if ttl.is_empty():
				continue
			var rec_id: String = str(k)
			var entry := {"domain": dom, "id": rec_id, "title": ttl}
			if not _vi_event_by_id.has(rec_id):
				_vi_event_by_id[rec_id] = entry
			if ttl.contains("{"):
				_vi_event_param.append(entry)
			elif not _vi_event_exact.has(ttl):
				_vi_event_exact[ttl] = entry


static func _extract_template_tokens(tpl: String, concrete: String) -> Dictionary:
	if tpl.is_empty() or concrete.is_empty():
		return {"ok": false, "subs": {}}
	if not tpl.contains("{"):
		return {"ok": tpl == concrete, "subs": {}}
	var literals: Array[String] = []
	var tokens: Array[String] = []
	var cursor: int = 0
	while cursor < tpl.length():
		var lb: int = tpl.find("{", cursor)
		if lb < 0:
			literals.append(tpl.substr(cursor))
			break
		var rb: int = tpl.find("}", lb + 1)
		if rb < 0:
			literals.append(tpl.substr(cursor))
			break
		literals.append(tpl.substr(cursor, lb - cursor))
		tokens.append(tpl.substr(lb + 1, rb - lb - 1))
		cursor = rb + 1
	if literals.size() == tokens.size():
		literals.append("")
	if tokens.is_empty():
		return {"ok": tpl == concrete, "subs": {}}
	var pos: int = 0
	var lead: String = literals[0]
	if not lead.is_empty():
		if not concrete.begins_with(lead):
			return {"ok": false, "subs": {}}
		pos = lead.length()
	var subs: Dictionary = {}
	for i in tokens.size():
		var tok: String = tokens[i]
		var next_lit: String = literals[i + 1]
		if i == tokens.size() - 1:
			if next_lit.is_empty():
				var val: String = concrete.substr(pos).strip_edges()
				if val.is_empty():
					return {"ok": false, "subs": {}}
				subs[tok] = val
				pos = concrete.length()
			else:
				if not concrete.ends_with(next_lit) or concrete.length() - next_lit.length() <= pos:
					return {"ok": false, "subs": {}}
				subs[tok] = concrete.substr(pos, concrete.length() - next_lit.length() - pos).strip_edges()
				pos = concrete.length()
		else:
			var hit: int = concrete.find(next_lit, pos) if not next_lit.is_empty() else -1
			if hit <= pos:
				return {"ok": false, "subs": {}}
			subs[tok] = concrete.substr(pos, hit - pos).strip_edges()
			pos = hit + next_lit.length()
	return {"ok": pos == concrete.length(), "subs": subs}


func _resolve_quest_title(q: Dictionary) -> String:
	var qid: String = str(q.get("id", ""))
	var raw_name: String = str(q.get("name", qid))
	var l: Loc = _loc()
	if l == null or raw_name.is_empty():
		return raw_name
	_ensure_vi_quest_tpl_cache()
	var tid: String = str(q.get("template_id", "")).strip_edges()
	var extracted_subs: Dictionary = {}
	if tid.is_empty() and _qid_tpl_re != null:
		var m: RegExMatch = _qid_tpl_re.search(qid)
		if m != null:
			tid = m.get_string(1)
	if not tid.is_empty() and _vi_quest_tpl_cache.has(tid):
		var ex: Dictionary = _extract_template_tokens(str(_vi_quest_tpl_cache[tid]), raw_name)
		if bool(ex.get("ok", false)):
			extracted_subs = Dictionary(ex.get("subs", {}))
	elif tid.is_empty():
		for cand_tid in _vi_quest_tpl_cache:
			var ex_c: Dictionary = _extract_template_tokens(str(_vi_quest_tpl_cache[cand_tid]), raw_name)
			if bool(ex_c.get("ok", false)):
				tid = str(cand_tid)
				extracted_subs = Dictionary(ex_c.get("subs", {}))
				break
	if tid.is_empty():
		return raw_name
	var tpl_loc: String = l.resolve_data("quest_templates", tid, "name", {"name": raw_name}, "vi")
	if tpl_loc.is_empty() or tpl_loc.begins_with("[MISSING:"):
		return raw_name
	if not tpl_loc.contains("{"):
		return tpl_loc
	var subs: Dictionary = {}
	var t_place: String = str(q.get("target_place", "")).strip_edges()
	var p_name: String = str(q.get("place_name", "")).strip_edges()
	var off_name: String = str(q.get("offerer_name", "")).strip_edges()
	var adv_name: String = str(q.get("adversary_name", "")).strip_edges()
	var sect_name: String = str(q.get("sect_name", "")).strip_edges()
	if not t_place.is_empty():
		subs["place"] = t_place
		subs["target_place"] = t_place
	if not p_name.is_empty():
		subs["place"] = p_name
	if not off_name.is_empty():
		subs["offerer"] = off_name
	if not adv_name.is_empty():
		subs["adversary"] = adv_name
	if not sect_name.is_empty():
		subs["sect"] = sect_name
	for k in extracted_subs:
		var ev_str: String = str(extracted_subs[k]).strip_edges()
		if not ev_str.is_empty():
			subs[str(k)] = ev_str
	var rendered: String = l.substitute_tokens(tpl_loc, subs)
	if rendered.is_empty() or rendered.contains("{"):
		return raw_name
	return rendered


func _resolve_event_title(ev: Dictionary) -> String:
	var raw_title: String = str(ev.get("title", ""))
	var l: Loc = _loc()
	var ev_id: String = str(ev.get("template_id", ev.get("id", ""))).strip_edges()
	if l == null or (raw_title.is_empty() and ev_id.is_empty()):
		return raw_title
	_ensure_vi_event_title_cache()
	var dom: String = ""
	var rec_id: String = ev_id
	var extracted_subs: Dictionary = {}
	if not ev_id.is_empty() and _vi_event_by_id.has(ev_id):
		var by_id: Dictionary = _vi_event_by_id[ev_id]
		dom = str(by_id.get("domain", ""))
		var ex_id: Dictionary = _extract_template_tokens(str(by_id.get("title", "")), raw_title)
		if bool(ex_id.get("ok", false)):
			extracted_subs = Dictionary(ex_id.get("subs", {}))
	elif ev_id.is_empty() and not raw_title.is_empty():
		if _vi_event_exact.has(raw_title):
			var ex_hit: Dictionary = _vi_event_exact[raw_title]
			dom = str(ex_hit.get("domain", ""))
			rec_id = str(ex_hit.get("id", ""))
		else:
			for cand in _vi_event_param:
				var ex_p: Dictionary = _extract_template_tokens(str(cand.get("title", "")), raw_title)
				if bool(ex_p.get("ok", false)):
					dom = str(cand.get("domain", ""))
					rec_id = str(cand.get("id", ""))
					extracted_subs = Dictionary(ex_p.get("subs", {}))
					break
	if rec_id.is_empty():
		return raw_title
	var tpl_loc: String = ""
	var domains_to_try: Array = [dom] if not dom.is_empty() else []
	if domains_to_try.is_empty():
		for d in _EVENT_L10N_DOMAINS:
			domains_to_try.append(str(d))
	for d in domains_to_try:
		var cand_loc: String = l.resolve_data(d, rec_id, "title", {"title": raw_title}, "vi")
		if not cand_loc.is_empty() and not cand_loc.begins_with("[MISSING:"):
			tpl_loc = cand_loc
			break
	if tpl_loc.is_empty():
		return raw_title
	if not tpl_loc.contains("{"):
		return tpl_loc
	var subs: Dictionary = {}
	var raw_params: Variant = ev.get("params", null)
	if raw_params is Dictionary:
		for pk in (raw_params as Dictionary):
			var pv: String = str((raw_params as Dictionary)[pk]).strip_edges()
			if not pv.is_empty():
				subs[str(pk)] = pv
	for k in extracted_subs:
		var val: String = str(extracted_subs[k]).strip_edges()
		if not val.is_empty():
			subs[str(k)] = val
	var rendered: String = l.substitute_tokens(tpl_loc, subs)
	if rendered.is_empty() or rendered.contains("{"):
		return raw_title
	return rendered
