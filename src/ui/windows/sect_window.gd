class_name SectWindow
extends GameWindow
## The sect window (design/ux/sect-window.md) in the window host. Member view: rank, contribution and standing, the
## ladder, the next rank's gate as a checklist, Promote (confirm in place), the sect's facts, other sects' standing,
## Leave on good terms or Desert (each confirm names its consequence). Loose view: the sect seated here with the join
## checklist and Join, other sects, the great sects. Built from [method GameQuery.sect]; actions through
## [signal GameWindow.action_requested] ("promote", "join_sect", "leave_sect").
## Laid out as the approved round-3 mock-up (prototypes/ui-mood/out/r3-sect-l.png, user 2026-11-24): the sect's own
## place painting as a hero banner with its name, the head's portrait beside the facts as icon tiles, the notable
## members as portrait medallions, then each section as a parchment inset on the dark wood ground.

## High-contrast jade ink for met requirement rows on parchment (Art Bible Section 4).
const JADE_INK := Color("#1F6B3A")
const SECT_FOUNDED_ICON := "res://assets/icons/ui/sect_founded.png"

var _armed: String = ""   # "promote", "join", "leave", "desert": the confirm row shown
var _g: VBoxContainer = null      # the wood ground of this build
var _into: Control = null         # the inset the builders write into


## Window kind identifier for WindowHost routing (`"sect"`).
func kind() -> String:
	return "sect"


## Refreshes localized sect headers, ranks, and actions in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	if not view.is_empty():
		var y: int = scroll.scroll_vertical
		super.show_view(view, "", locked)
		scroll.scroll_vertical = y
	else:
		super.refresh_locale()


## Localized title for the Sect window (appending the viewed sect name when non-empty).
func window_title(v: Dictionary) -> String:
	var sc: Dictionary = Dictionary(v.get("sect", {}))
	return _t("ui.map.sect") + ((": " + str(sc.get("name", ""))) if not sc.is_empty() and str(sc.get("name", "")) != "" else "")


## The armed confirm ("" when none), for tests.
func armed() -> String:
	return _armed


## Clears any armed confirmation and resets base window state when switching sessions.
func reset_session() -> void:
	_armed = ""
	super.reset_session()


## Disarms any pending inline sect confirmation if active, returning whether an inline state was cleared.
func cancel_inline() -> bool:
	if _armed == "":
		return false
	_armed = ""
	_rebuild()
	return true


## Renders the sect panel from [param v], disarming confirmation if the viewed sect changed.
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	var new_id: String = str(Dictionary(v.get("sect", {})).get("id", ""))
	var old_id: String = str(Dictionary(view.get("sect", {})).get("id", "-"))
	if new_id != old_id:
		_armed = ""
	super.show_view(v, section, is_locked)


func _sec(key: String, title: String) -> void:
	_into = section_in(_g, key, title)
	if compact:
		_into.add_theme_constant_override("separation", 2)
		if _into.get_parent() is PanelContainer:
			var sb := Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 6.0, 2)
			sb.content_margin_top = 4.0
			sb.content_margin_bottom = 4.0
			(_into.get_parent() as PanelContainer).add_theme_stylebox_override("panel", sb)


func _ln(text: String) -> Label:
	return line(text, _into)


func _rw(label: String, value: String) -> void:
	row(label, value, null, _into)


func _update_scroll_cue() -> void:
	# Styled brass scrollbars carry overflow cleanly without a bottom fade caret artifact.
	_more.visible = false


func _rebuild() -> void:
	var y: int = scroll.scroll_vertical
	super.show_view(view, "", locked)
	scroll.set_deferred("scroll_vertical", y)


func _build() -> void:
	var v: Dictionary = view
	if bool(v.get("gone", false)):
		line(_t("ui.char.this_window_s_subject_is_gone"))
		return
	var sc: Dictionary = Dictionary(v.get("sect", {}))
	var mode: String = str(v.get("mode", "loose"))
	add_theme_constant_override("separation", 3 if compact else 6)
	header.add_theme_constant_override("separation", 2 if compact else 4)
	if sc.is_empty():   # loose overview: title + compact right-aligned status pill on one row
		var hrow := HBoxContainer.new()
		hrow.add_theme_constant_override("separation", 10)
		header.add_child(hrow)
		var top := Label.new()
		top.text = _t("ui.sect.loose_cultivator_tan_tu")
		top.theme_type_variation = &"HeadingLabel"
		top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hrow.add_child(top)
		hrow.add_child(_header_pill(_t("ui.sect.you_belong_to_no_sect_tan_tu"), ""))
	elif mode == "member":
		var you := Label.new()
		you.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if compact:
			you.add_theme_font_size_override("font_size", 13)
		var y: Dictionary = Dictionary(v.get("you", {}))
		var rname: String = str(y.get("rank_name", ""))
		var contrib: float = float(y.get("contribution", 0.0))
		var st_val: int = int(y.get("standing", 0))
		var is_hostile: bool = bool(y.get("hostile", false))
		you.text = _t("ui.sect.you_contribution_standing", {"p0": rname, "p1": HudReadouts.stones_text(contrib), "p2": st_val, "p3": ("  (" + _t("ui.sect.hostile") + ")") if is_hostile else ""})
		TooltipLayer.set_tip(you, {"title": _t("ui.sect.contribution_and_standing"), "summary": _t("ui.sect.contribution_cong_hien_is_earned_by_sect_dut", {"p0": int(Dictionary(view.get("leave_preview", {})).get("hostile_threshold", -30))})})
		header.add_child(you)
	else:
		# outsider detail view: compact right-aligned header pill so hero & notables sit higher above the fold
		var hrow := HBoxContainer.new()
		hrow.add_theme_constant_override("separation", 8)
		header.add_child(hrow)
		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hrow.add_child(sp)
		var join_d: Dictionary = Dictionary(v.get("join", {}))
		var standing_known: bool = join_d.has("standing")
		var join_standing: int = int(join_d.get("standing", 0))
		var pill_text: String = _t("ui.sect.not_of_this_sect") + ((" · " + _t("ui.auction.standing", {"p0": join_standing})) if standing_known else "")
		var pill_tip: String = _t("ui.sect.you_are_not_of_this_sect") + ((" " + _t("ui.sect.its_standing_with_you", {"p0": join_standing})) if standing_known else "")
		hrow.add_child(_header_pill(pill_text, pill_tip))
	_g = Illustrated.ground(body, 4 if compact else 6)
	if compact and _g.get_parent() is PanelContainer:
		(_g.get_parent() as PanelContainer).add_theme_stylebox_override("panel", Illustrated.recess(Illustrated.GROUND, Illustrated.SEPIA, 1, 4.0, 2))
	_into = _g
	if not sc.is_empty():
		_build_hero(sc)
	if str(sc.get("status", "active")) == "fallen":
		_sec("fallen", _t("ui.sect.fallen"))
		_ln(_t("ui.sect.fell_in_year", {"p0": int(sc.get("fell_year", 0)), "p1": str(sc.get("cause", ""))}))
	if mode == "member":
		_build_place(v)
	if not sc.is_empty():
		_build_notables(sc)
	var jn: Dictionary = v.get("join", {})
	var others: Array = Array(v.get("others", []))
	var loose_no_seat: bool = mode == "loose" and jn.is_empty()
	if mode != "member" and not jn.is_empty():
		_build_join(v)
	if not sc.is_empty():
		_build_facts(sc)
	if loose_no_seat and others.is_empty():
		# Collapse both empty SECT HERE and OTHER SECTS boxes into one slim recessed strip so Great Sects fit cleanly.
		_status_strip("LooseStatusBanner", _t("ui.sect.sect_here_none_other_sects_here_none"),
			_t("ui.sect.no_sect_has_its_seat_here_sects_recruit_only"))
	else:
		if loose_no_seat:
			_status_strip("SectHereBanner", _t("ui.sect.sect_here_none"),
				_t("ui.sect.no_sect_has_its_seat_here_sects_recruit_only_2"))
		if not others.is_empty():
			_sec("others", _t("ui.sect.other_sects"))
			for raw_o in others:
				if not (raw_o is Dictionary):
					continue
				var o: Dictionary = raw_o as Dictionary
				_link_row(str(o.get("name", "")), "sect", str(o.get("id", "")), (("  (" + _t("ui.sect.hostile") + ")") if bool(o.get("hostile", false)) else ""))
				_standing_meter(float(o.get("standing", 0.0)), _into)
		else:
			_status_strip("OtherSectsBanner", _t("ui.sect.other_sects_none"),
				_t("ui.sect.no_other_sect_has_a_standing_with_you_yet"))
	if mode == "loose":
		_sec("great", _t("ui.sect.great_sects"))
		var hint := _ln(_t("ui.sect.sects_recruit_only_at_their_seat_travel_ther"))
		hint.theme_type_variation = &"RowLabel"
		hint.add_theme_color_override("font_color", Color(Illustrated.INK, 0.8))
		var cards: GridContainer = Illustrated.grid(_into, 1 if compact else 2, 6)
		for g in Array(v.get("great", [])):
			cards.add_child(_great_card(g))
	if not Array(v.get("teaching", [])).is_empty() and not (v.get("sect", {}) as Dictionary).is_empty():
		_build_teaching(v)
	if mode == "member":
		_sec("services", _t("ui.sect.services"))
		_build_beast_hall(v, sc)
		_build_talisman_hall(v, sc)
		_ln(_t("ui.sect.other_contribution_services_residence_treasu"))
		_build_leave()
	elif not sc.is_empty() and str(sc.get("status", "active")) == "active" and (not Dictionary(v.get("beast_hall", {})).is_empty() or _has_talisman_hall(v, sc)):
		_sec("services", _t("ui.sect.services"))
		_build_beast_hall(v, sc)
		_build_talisman_hall(v, sc)
	bar_open(_t("ui.map.character"), "character")
	bar_open(_t("ui.outliner.places"), "places")
	# Pin the primary commit/action button cleanly on the far right, separated from the footer breadcrumbs on the left.
	var primary: Button = null
	if mode != "member" and not jn.is_empty():
		primary = bar_jump(_t("ui.sect.join"), "here", "" if bool(jn.get("ok", false)) else _t("ui.sect.not_now_see_the_reasons"))
	elif mode == "member":
		var nx: Dictionary = v.get("next", {}) if v.get("next") is Dictionary else {}
		if not nx.is_empty() and not bool(nx.get("top", false)):
			var eligible: bool = _can_promote(nx) and not locked
			var why: String = "" if eligible else (_t("ui.window.locked_event_waits") if locked else "; ".join(Array(nx.get("missing", []))))
			primary = bar_jump(_t("ui.sect.promote"), "place", why)
			if not eligible:
				primary.theme_type_variation = &""
				_style_subdued_promote(primary)
	if primary != null:
		var bar_spacer := Control.new()
		bar_spacer.name = "BarSpacer"
		bar_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_child(bar_spacer)
		bar.move_child(primary, bar.get_child_count() - 1)


func _header_pill(text: String, tip: String) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.name = "StatusPill"
	var sb: StyleBoxFlat = Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.8), 1, 3.0, 3)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	pill.add_theme_stylebox_override("panel", sb)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var lbl := Label.new()
	lbl.text = text
	lbl.theme_type_variation = &"RowLabel"
	lbl.add_theme_color_override("font_color", Illustrated.INK)
	pill.add_child(lbl)
	if tip != "":
		TooltipLayer.set_tip(pill, {"title": _t("ui.sect.standing"), "summary": tip})
	return pill


func _status_strip(node_name: String, text: String, tip: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.name = node_name
	var sb: StyleBoxFlat = Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.72), 1, 4.0, 2)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	p.add_theme_stylebox_override("panel", sb)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var l := Label.new()
	l.text = text
	l.theme_type_variation = &"RowLabel"
	l.add_theme_color_override("font_color", Color(Illustrated.INK, 0.85))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(l)
	TooltipLayer.set_tip(p, {"title": text, "summary": tip})
	_g.add_child(p)
	return p


## True when every promotion gate requirement for [param nx] is satisfied and the next rank is reachable.
static func _can_promote(nx: Dictionary) -> bool:
	if nx.is_empty() or bool(nx.get("top", false)) or not bool(nx.get("reachable", false)):
		return false
	var gate: Array = Array(nx.get("gate", []))
	if gate.is_empty():
		return Array(nx.get("missing", [])).is_empty()
	for g in gate:
		if not bool(g.get("met", false)):
			return false
	return true


## Subdued outline wood style for the Promote jump button while promotion requirements are not yet met.
static func _style_subdued_promote(b: Button) -> void:
	var norm := StyleBoxFlat.new()
	norm.bg_color = Color(0.24, 0.16, 0.11, 0.12)
	norm.border_color = Color(Illustrated.SEPIA, 0.80)
	norm.set_border_width_all(1)
	norm.set_corner_radius_all(3)
	norm.content_margin_left = 10.0
	norm.content_margin_right = 10.0
	norm.content_margin_top = 4.0
	norm.content_margin_bottom = 4.0
	var hov := norm.duplicate() as StyleBoxFlat
	hov.bg_color = Color(0.24, 0.16, 0.11, 0.22)
	hov.border_color = Illustrated.BRASS_DIM
	var prs := norm.duplicate() as StyleBoxFlat
	prs.bg_color = Color(0.24, 0.16, 0.11, 0.30)
	prs.border_color = Illustrated.GILT
	b.add_theme_stylebox_override(&"normal", norm)
	b.add_theme_stylebox_override(&"hover", hov)
	b.add_theme_stylebox_override(&"pressed", prs)
	b.add_theme_stylebox_override(&"hover_pressed", prs)
	b.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	b.add_theme_color_override(&"font_color", Color("#5A4428"))
	b.add_theme_color_override(&"font_hover_color", Illustrated.INK)
	b.add_theme_color_override(&"font_focus_color", Illustrated.INK)
	b.add_theme_color_override(&"font_pressed_color", Illustrated.INK)


func _build_place(v: Dictionary) -> void:
	_sec("place", _t("ui.sect.your_place"))
	var ladder: Array = Array(v.get("ladder", []))
	var ladder_row := HFlowContainer.new()
	ladder_row.name = "LadderRow"
	ladder_row.add_theme_constant_override("h_separation", 4 if compact else 6)
	ladder_row.add_theme_constant_override("v_separation", 2 if compact else 4)
	_into.add_child(ladder_row)
	var lad_lbl := Label.new()
	lad_lbl.text = _t("ui.sect.ladder")
	lad_lbl.theme_type_variation = &"RowLabel"
	lad_lbl.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.85))
	if compact:
		lad_lbl.add_theme_font_size_override(&"font_size", 13)
	lad_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ladder_row.add_child(lad_lbl)
	for i in ladder.size():
		if i > 0:
			var sep := Label.new()
			sep.text = "·"
			sep.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.6))
			if compact:
				sep.add_theme_font_size_override(&"font_size", 13)
			sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ladder_row.add_child(sep)
		var r: Dictionary = ladder[i]
		if bool(r.current):
			var pill := PanelContainer.new()
			pill.name = "CurrentRankPill"
			var psb := Illustrated.recess(Color("#EFE2BE"), Illustrated.BRASS, 1, 2.0, 3)
			psb.content_margin_left = 5.0 if compact else 6.0
			psb.content_margin_right = 5.0 if compact else 6.0
			psb.content_margin_top = 1.0
			psb.content_margin_bottom = 1.0
			pill.add_theme_stylebox_override(&"panel", psb)
			pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var cur := Label.new()
			cur.name = "CurrentRankLabel"
			cur.text = "▶ " + str(r.name)
			cur.theme_type_variation = &"RowLabel"
			cur.add_theme_color_override(&"font_color", Illustrated.INK)
			cur.add_theme_font_size_override(&"font_size", 13 if compact else 15)
			pill.add_child(cur)
			ladder_row.add_child(pill)
		else:
			var rl := Label.new()
			rl.text = str(r.name)
			rl.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.75))
			if compact:
				rl.add_theme_font_size_override(&"font_size", 13)
			rl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ladder_row.add_child(rl)
	var nx: Dictionary = v.get("next", {})
	if bool(nx.get("top", false)):
		_ln(_t("ui.sect.you_hold_the_highest_rank"))
		return
	var nxt_l := _ln(_t("ui.sect.next", {"p0": str(nx.get("rank_name", ""))}))
	if compact:
		nxt_l.add_theme_font_size_override(&"font_size", 13)
	if not bool(nx.get("reachable", false)):
		for m in Array(nx.get("missing", [])):
			var ml := _ln("   ✗ " + str(m))
			ml.add_theme_color_override(&"font_color", Illustrated.CINNABAR)
			if compact:
				ml.add_theme_font_size_override(&"font_size", 13)
		var trial_l := _ln("   " + _t("ui.sect.the_head_s_trial_is_not_in_the_game_yet"))
		if compact:
			trial_l.add_theme_font_size_override(&"font_size", 13)
		return
	var all_met: bool = true
	var gate_list: Array = Array(nx.get("gate", []))
	for gi in gate_list.size():
		var g: Dictionary = gate_list[gi]
		var is_met: bool = bool(g.met)
		all_met = all_met and is_met
		var gate_lbl: String = _t_dyn(str(g.label))
		var gate_status: String = _t("ui.sect.gate_met") if is_met else _t("ui.sect.gate_not_met")
		var l := _ln(_t("ui.sect.gate_row", {
			"mark": "✓" if is_met else "✗",
			"label": gate_lbl,
			"have": str(g.have),
			"need": str(g.need),
			"status": gate_status,
		}))
		l.name = "GateRow_%d" % gi
		l.add_theme_color_override(&"font_color", JADE_INK if is_met else Illustrated.CINNABAR)
		if compact:
			l.add_theme_font_size_override(&"font_size", 13)
		l.accessibility_name = _t("ui.sect.gate_row_a11y", {
			"label": gate_lbl,
			"have": str(g.have),
			"need": str(g.need),
			"status": gate_status,
		})
	var mission_l := _ln(_t("ui.sect.missions_are_a_season_focus_choose_mission_i"))
	if compact:
		mission_l.add_theme_font_size_override(&"font_size", 12)
	var row := HBoxContainer.new()
	_into.add_child(row)
	if _armed == "promote" and not locked:
		_confirm_row(_t("ui.sect.promote_to_spends_contribution", {"p0": str(nx.rank_name), "p1": HudReadouts.stones_text(float(nx.cost))}), "promote", [])
	else:
		var b := _arm_button(_t("ui.sect.promote"), "promote", row, "" if all_met else "; ".join(Array(nx.get("missing", []))))
		b.name = "Promote"
		if all_met and not locked:
			b.theme_type_variation = &"CommitButton"


func _build_join(v: Dictionary) -> void:
	var j: Dictionary = Dictionary(v.get("join", {}))
	var sc_d: Dictionary = Dictionary(v.get("sect", {}))
	_sec("here", _t("ui.sect.sect_here") if bool(j.get("here", false)) else _t("ui.sect.joining"))
	_ln(_t("ui.sect.its_standing_with_you", {"p0": int(j.get("standing", 0))}))
	for r in Array(j.get("reasons", [])):
		_ln("   ✗ " + str(r))
	if bool(j.get("ok", false)):
		_ln("   ✓ " + _t("ui.sect.it_would_take_you_as_an_outer_disciple"))
	var row := HBoxContainer.new()
	_into.add_child(row)
	if _armed == "join" and not locked:
		_confirm_row(_t("ui.sect.join_as_an_outer_disciple_a_sect_asks_duties", {"p0": str(sc_d.get("name", ""))}), "join_sect", [str(sc_d.get("id", ""))])
	else:
		var b := _arm_button(_t("ui.sect.join"), "join", row, "" if bool(j.get("ok", false)) else _t("ui.sect.not_now_see_the_reasons_above"))
		b.name = "Join"


# The banner: the seat's painting (the place catalogue, assets/art/places) with the sect's name on a dark cartouche.
func _build_hero(sc: Dictionary) -> void:
	var art: Texture2D = PortraitPicker.place_painting(int(sc.get("seat_art", -1)))
	var hero: PanelContainer = Illustrated.framed(art, Vector2(0, 92 if compact else 172), str(sc.get("name", "")))
	hero.name = "Hero"
	_g.add_child(hero)
	var plate := PanelContainer.new()
	var plate_sb: StyleBoxFlat = Illustrated.box(Color(0.06, 0.09, 0.07, 0.86), Illustrated.BRASS, 2, 8.0, 2)
	if compact:
		plate_sb.content_margin_left = 8.0
		plate_sb.content_margin_right = 8.0
		plate_sb.content_margin_top = 3.0
		plate_sb.content_margin_bottom = 3.0
	plate.add_theme_stylebox_override("panel", plate_sb)
	plate.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	plate.size_flags_vertical = Control.SIZE_SHRINK_END
	var pc := VBoxContainer.new()
	pc.add_theme_constant_override("separation", 0)
	plate.add_child(pc)
	var nm := Label.new()
	nm.text = str(sc.get("name", "")) + ((" " + str(sc.name_han)) if str(sc.get("name_han", "")) != "" else "")
	nm.theme_type_variation = &"TitleLabel"
	nm.add_theme_color_override("font_color", Illustrated.BONE)
	if compact:
		nm.add_theme_font_size_override("font_size", 18)
	pc.add_child(nm)
	if str(sc.get("gloss", "")) != "":
		var gl := Label.new()
		gl.text = str(sc.gloss)
		gl.theme_type_variation = &"WoodLabel"
		if compact:
			gl.add_theme_font_size_override("font_size", 12)
		pc.add_child(gl)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 10 if compact else 14)
	pad.add_theme_constant_override("margin_bottom", 6 if compact else 10)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(plate)
	hero.add_child(pad)
	# the head's portrait beside the facts, then the notable members
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6 if compact else 8)
	_g.add_child(row)
	var head: Dictionary = sc.get("head", {})
	if str(head.get("id", "")) != "":
		var hp: PanelContainer = Illustrated.framed(PortraitPicker.texture_for(head.get("portrait", {})), Vector2(106, 126) if compact else Vector2(144, 174), "?")
		hp.name = "HeadPortrait"
		hp.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		TooltipLayer.set_tip(hp, {"title": str(head.name), "fact": _t("ui.sect.head_of_the_sect") + " · " + str(head.get("realm_label", ""))})
		row.add_child(hp)
	var fc: VBoxContainer = Illustrated.inset(row, "")
	fc.add_theme_constant_override("separation", 2 if compact else 3)
	if compact and fc.get_parent() is PanelContainer:
		var fsb := Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 6.0, 2)
		fsb.content_margin_top = 4.0
		fsb.content_margin_bottom = 4.0
		(fc.get_parent() as PanelContainer).add_theme_stylebox_override("panel", fsb)
	var kind_l := Label.new()
	kind_l.text = _t("ui.sect.great_sect") if str(sc.kind) == "great" else _t("ui.sect.minor_sect")
	kind_l.theme_type_variation = &"HeadingLabel"
	if compact:
		kind_l.add_theme_font_size_override("font_size", 15)
	kind_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fc.add_child(kind_l)
	_into = fc
	if str(head.get("name", "")) != "":
		_link_row(_t("ui.sect.head") + ": " + str(head.name), "person", str(head.id), str(head.get("realm_label", "")))
	if str(sc.seat.get("name", "")) != "":
		_link_row(_t("ui.outliner.seat") + ": " + str(sc.seat.name), "place", str(sc.seat.id), str(sc.get("region", "")))
	var tiles: GridContainer = Illustrated.grid(fc, 4, 4 if compact else 6)
	tiles.name = "FactTiles"
	# what a player choosing a sect needs first: its path and craft, then its size and wealth (weak-point review)
	var path_v: String = str(sc.get("alignment_name", "")) if str(sc.get("alignment_name", "")) != "" else "—"
	var craft_v: String = str(sc.get("specialty_name", "")) if str(sc.get("specialty_name", "")) != "" else "—"
	var members_v: String = "%d" % int(sc.get("members", 0))
	var founded_note: String = _t("ui.sect.founded_yr", {"p0": int(sc.get("founded_year", 0))})
	var treasury_v: String = HudReadouts.stones_text(float(sc.get("treasury", 0)))
	var members_ic: Texture2D = Illustrated.tex("res://assets/icons/ui/sect_members.png")
	var founded_ic: Texture2D = load(SECT_FOUNDED_ICON) if ResourceLoader.exists(SECT_FOUNDED_ICON) else null
	var treasury_ic: Texture2D = Illustrated.tex("res://assets/icons/hud/res_linh_thach.png")
	var path_t: PanelContainer = _compact_fact_tile(null, _t("ui.sect.path"), path_v, "") if compact else Illustrated.tile(null, _t("ui.sect.path"), path_v, "", 0.0)
	TooltipLayer.set_tip(path_t, {"title": _t("ui.sect.path"), "summary": _t("ui.sect.righteous_chinh_ao_demonic_ma_ao_or_neutral")})
	tiles.add_child(path_t)
	tiles.add_child(_compact_fact_tile(null, _t("ui.sect.craft"), craft_v, "") if compact else Illustrated.tile(null, _t("ui.sect.craft"), craft_v, "", 0.0))
	var members_t: PanelContainer = _compact_fact_tile(members_ic, _t("ui.sect.members"), members_v, founded_note) if compact else Illustrated.tile(members_ic, _t("ui.sect.members"), members_v, founded_note, 0.0)
	_attach_founded_icon(members_t, founded_ic, 12.0 if compact else 16.0)
	tiles.add_child(members_t)
	tiles.add_child(_compact_fact_tile(treasury_ic, _t("ui.sect.treasury"), treasury_v, "") if compact else Illustrated.tile(treasury_ic, _t("ui.sect.treasury"), treasury_v, "", 0.0))
	var regions: Array = Array(sc.get("regions", []))
	var holds_l := Label.new()   # the regions held, as a line under the tiles (the tiles carry path, craft, size, wealth)
	holds_l.text = _t("ui.sect.holds", {"p0": (", ".join(regions) if not regions.is_empty() else _t("ui.sect.no_region"))})
	holds_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if compact:
		holds_l.add_theme_font_size_override("font_size", 12)
	fc.add_child(holds_l)
	if str(sc.get("lore", "")) != "":   # the seat's look from the place catalogue, as in the mock-up's lore card
		var lore := Label.new()
		lore.name = "Lore"
		lore.text = str(sc.lore)
		lore.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lore.add_theme_color_override("font_color", Color(Illustrated.INK, 0.85))
		if compact:
			lore.add_theme_font_size_override("font_size", 12)
		fc.add_child(lore)
	_into = _g


## Places the sect_founded icon cleanly beside the TileNote label inside [param tile].
static func _attach_founded_icon(tile: PanelContainer, icon: Texture2D, icon_px: float) -> void:
	if icon == null or tile == null:
		return
	var nl: Label = tile.find_child("TileNote", true, false) as Label
	if nl == null or nl.get_parent() == null:
		return
	var parent: Node = nl.get_parent()
	var idx: int = nl.get_index()
	parent.remove_child(nl)
	var row := HBoxContainer.new()
	row.name = "FoundedNoteRow"
	row.add_theme_constant_override("separation", 3 if icon_px <= 12.0 else 4)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ic := TextureRect.new()
	ic.name = "FoundedIcon"
	ic.texture = icon
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ic.custom_minimum_size = Vector2(icon_px, icon_px)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ic)
	nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(nl)
	parent.add_child(row)
	parent.move_child(row, idx)


## Compact fact tile for the 4-across strip in 720p mode so all 4 sect facts stay unclipped above YOUR PLACE.
static func _compact_fact_tile(icon: Texture2D, label_s: String, value_s: String, note_s: String = "") -> PanelContainer:
	var tile := PanelContainer.new()
	var sb := Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.72), 1, 4.0, 2)
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	tile.add_theme_stylebox_override("panel", sb)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.focus_mode = Control.FOCUS_ALL
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	tile.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 3)
	col.add_child(head)
	if icon != null:
		var ic := TextureRect.new()
		ic.name = "TileIcon"
		ic.texture = icon
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		ic.custom_minimum_size = Vector2(14, 14)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(ic)
	var ll := Label.new()
	ll.name = "TileLabel"
	ll.text = label_s
	ll.theme_type_variation = &"RowLabel"
	ll.add_theme_font_size_override("font_size", 11)
	ll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ll.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(ll)
	var vl := Label.new()
	vl.name = "TileValue"
	vl.text = value_s
	vl.theme_type_variation = &"HeadingLabel"
	vl.add_theme_font_size_override("font_size", 12 if value_s.length() >= 11 else 13)
	vl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(vl)
	if note_s != "":
		var nl := Label.new()
		nl.name = "TileNote"
		nl.text = note_s
		nl.theme_type_variation = &"RowLabel"
		nl.add_theme_font_size_override("font_size", 10)
		nl.add_theme_color_override("font_color", Color(Illustrated.INK, 0.72))
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		col.add_child(nl)
	tile.accessibility_name = "%s %s%s" % [label_s, value_s, (" " + note_s) if note_s != "" else ""]
	return tile


# The notable members as portrait medallions (in the member view after "Your place", so Promote stays near the top at
# 1280x720: round-2 review, decided 2026-11-24).
func _build_notables(sc: Dictionary) -> void:
	var notables: Array = Array(sc.get("notables", []))
	if not notables.is_empty():
		var nc: VBoxContainer = section_in(_g, "members", _t("ui.sect.notable_members"))
		nc.add_theme_constant_override("separation", 4)
		var ng: GridContainer = Illustrated.grid(nc, 1 if compact else 2, 6)
		for m in notables:
			var mr := HBoxContainer.new()
			mr.add_theme_constant_override("separation", 8)
			mr.add_child(Illustrated.medallion(PortraitPicker.texture_for(m.get("portrait", {})), 44.0 if compact else 48.0))
			var mc := VBoxContainer.new()
			mc.add_theme_constant_override("separation", 0)
			mc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			mr.add_child(mc)
			var l := LinkButton.new()
			l.text = str(m.name)
			LinkStyle.apply(l, "person", "neutral", "paper")
			var pid: String = str(m.id)
			l.pressed.connect(func(): open_requested.emit("person", pid, ""))
			mc.add_child(l)
			var rk := Label.new()
			rk.text = " · ".join([str(m.get("rank", "")), str(m.get("realm_label", ""))].filter(func(x): return str(x) != ""))
			rk.theme_type_variation = &"RowLabel"
			mc.add_child(rk)
			ng.add_child(mr)
	_into = _g


func _build_facts(sc: Dictionary) -> void:
	_sec("facts", _t("ui.sect.the_sect"))
	var levels: Dictionary = sc.get("levels", {})
	if not levels.is_empty():
		var parts: Array = []
		for k in levels:
			parts.append("%s %s" % [str(k), str(levels[k])])
		_rw(_t("ui.sect.levels"), ", ".join(parts))
	var regions: Array = Array(sc.get("regions", []))
	_rw(_t("ui.sect.holds_2"), (_t("ui.sect.regions", {"p0": regions.size()})+ ", ".join(regions)) if not regions.is_empty() else _t("ui.sect.no_region"))
	var liege_d: Dictionary = Dictionary(sc.get("liege", {}))
	if str(liege_d.get("name", "")) != "":
		_link_row(_t("ui.sect.liege") + ": " + str(liege_d.get("name", "")), "sect", str(liege_d.get("id", "")), "")


func _build_beast_hall(v: Dictionary, sc: Dictionary) -> void:
	var bh: Dictionary = Dictionary(v.get("beast_hall", {}))
	var sect_id: String = str(sc.get("id", ""))
	if sect_id == "":
		return
	var min_standing: int = int(bh.get("min_standing", 10))
	var standing: int = int(bh.get("standing", v.get("you", {}).get("standing", v.get("join", {}).get("standing", 0))))
	var already_bought: bool = bool(bh.get("bought", false))
	var stones: float = float(bh.get("stones", -1.0))
	var offers: Array = Array(bh.get("offers", []))
	if offers.is_empty():
		var price_lt: int = int(bh.get("price_lt", 144))
		offers = [
			{"kind": "beast_egg", "name": _t("ui.map.starter_spirit_beast_egg_t0"), "price_lt": price_lt, "summary": _t("ui.map.tier_0_spirit_beast_egg_hatch_in_inventory_1")},
			{"kind": "insect_brood", "name": _t("ui.map.starter_spirit_insect_brood_t0"), "price_lt": price_lt, "summary": _t("ui.map.tier_0_spirit_insect_brood_hatch_in_inventor")},
		]
	var wrap := PanelContainer.new()
	wrap.name = "SectBeastHall"
	wrap.add_theme_stylebox_override("panel", Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 6.0, 2))
	_into.add_child(wrap)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	wrap.add_child(col)
	var hdr := Label.new()
	hdr.text = _t("ui.sect.sect_beast_hall_ngu_thu_uong_0_seasons_1_sta")
	hdr.theme_type_variation = &"HeadingLabel"
	if compact:
		hdr.add_theme_font_size_override("font_size", 14)
	hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(hdr)
	if already_bought:
		var done_l := Label.new()
		done_l.name = "BeastHallUsed"
		done_l.text = "✓ " + _t("ui.sect.already_claimed_this_sect_s_starter_companio")
		done_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(done_l)
		return
	for raw_o in offers:
		if not (raw_o is Dictionary):
			continue
		var o: Dictionary = raw_o as Dictionary
		var okind: String = str(o.get("kind", "beast_egg"))
		var oname: String = str(o.get("name", okind))
		var oprice: int = int(o.get("price_lt", 144))
		var arm_key: String = "beast_hall:" + okind
		var why: String = ""
		if standing < min_standing:
			why = _t("ui.sect.needs_standing_have", {"p0": min_standing, "p1": standing})
		elif stones >= 0.0 and stones < float(oprice):
			why = _t("ui.sect.needs_linh_thach", {"p0": HudReadouts.stones_text(float(oprice))})
		elif bool(o.get("disabled", false)):
			why = str(o.get("reason", _t("ui.centre.unavailable")))
		var orow := HBoxContainer.new()
		orow.name = "BeastHallOffer_" + okind
		orow.add_theme_constant_override("separation", 8)
		col.add_child(orow)
		var olbl := Label.new()
		olbl.text = "%s · %s linh thạch (0 seasons)" % [oname, HudReadouts.stones_text(float(oprice))]
		olbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		olbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if str(o.get("summary", "")) != "":
			TooltipLayer.set_tip(olbl, {"title": oname, "fact": "%s LT · 0 seasons" % HudReadouts.stones_text(float(oprice)), "summary": str(o.get("summary", ""))})
		orow.add_child(olbl)
		if _armed == arm_key and not locked:
			var cbox := VBoxContainer.new()
			cbox.name = "ConfirmBeastHall_" + okind
			col.add_child(cbox)
			var cask := Label.new()
			cask.text = _t("ui.sect.buy_from_for_linh_thach_0_seasons_limit_1_pe", {"p0": oname, "p1": str(sc.get("name", "")), "p2": HudReadouts.stones_text(float(oprice))})
			cask.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cbox.add_child(cask)
			var cr := HBoxContainer.new()
			cr.add_theme_constant_override("separation", 6)
			cbox.add_child(cr)
			var ok_b := Button.new()
			ok_b.name = "Confirm"
			ok_b.text = _t("ui.sect.buy_lt", {"p0": HudReadouts.stones_text(float(oprice))})
			ok_b.theme_type_variation = &"CommitButton"
			ok_b.pressed.connect(_confirm.bind("buy_sect_starter_companion", [sect_id, okind]))
			cr.add_child(ok_b)
			var ca_b := Button.new()
			ca_b.name = "Cancel"
			ca_b.text = _t("ui.dao_do.cancel")
			ca_b.pressed.connect(cancel_inline)
			cr.add_child(ca_b)
			focus_later(ca_b)
		else:
			var buy_b := _arm_button(_t("ui.sect.buy"), arm_key, orow, why)
			buy_b.name = "BuyBeastHall_" + okind


func _has_talisman_hall(v: Dictionary, sc: Dictionary) -> bool:
	var halls: Dictionary = Dictionary(sc.get("halls", {}))
	if int(halls.get("talisman_hall", 0)) > 0:
		return true
	return bool(Dictionary(v.get("talisman_hall", {})).get("present", false))


func _build_talisman_hall(v: Dictionary, sc: Dictionary) -> void:
	if not _has_talisman_hall(v, sc):
		return
	var halls: Dictionary = Dictionary(sc.get("halls", {}))
	var hall_lv: int = maxi(1, int(halls.get("talisman_hall", Dictionary(v.get("talisman_hall", {})).get("level", 1))))
	var wrap := VBoxContainer.new()
	wrap.name = "SectTalismanHall"
	wrap.add_theme_constant_override("separation", 4)
	_into.add_child(wrap)
	var hdr := Label.new()
	hdr.text = _t("ui.sect.sect_talisman_hall_level_draw_success_at_sec", {"p0": hall_lv, "p1": hall_lv * 3})
	hdr.theme_type_variation = &"RowLabel"
	hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	wrap.add_child(hdr)
	var open_ts := Button.new()
	open_ts.name = "OpenTalismanWorkshop_sect_hall"
	open_ts.text = _t("ui.abode.open_talisman_workshop")
	open_ts.theme_type_variation = &"TextButton"
	open_ts.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	open_ts.accessibility_name = _t("ui.sect.open_talisman_workshop_from_sect_talisman_ha")
	TooltipLayer.set_tip(open_ts, {
		"title": _t("ui.abode.talisman_workshop"),
		"summary": _t("ui.sect.open_the_talisman_workshop_tab_1_using_this"),
	})
	open_ts.pressed.connect(func(): open_requested.emit("talismans", "tab:0|return:map", ""))
	wrap.add_child(open_ts)


func _build_leave() -> void:
	_sec("leave", _t("ui.sect.leaving"))
	var lp: Dictionary = view.get("leave_preview", {})
	_ln(_t("ui.sect.either_way_you_leave_your_rank_your_standing"))
	if _armed == "leave" and not locked:
		_confirm_row(_t("ui.sect.leave_on_good_terms_you_lose_your_rank_the_s", {"p0": int(lp.get("standing_now", 0))}), "leave_sect", [false])
	elif _armed == "desert" and not locked:
		_confirm_row(_t("ui.sect.desert_the_sect_s_standing_with_you_falls_fr", {"p0": int(lp.get("standing_now", 0)), "p1": int(lp.get("desert_standing", 0)), "p2": (" " + _t("ui.sect.and_it_will_treat_you_as_hostile")) if bool(lp.get("desert_hostile", false)) else ""}), "leave_sect", [true])
	else:
		var row := HBoxContainer.new()
		_into.add_child(row)
		_arm_button(_t("ui.sect.leave_on_good_terms"), "leave", row, "").name = "Leave"
		_arm_button(_t("ui.sect.desert"), "desert", row, "").name = "Desert"


func _arm_button(text: String, what: String, parent: Control, reason: String) -> Button:
	var b := Button.new()
	var why: String = reason
	if locked:
		why = _t("ui.window.locked_event_waits")
	b.text = text + ((" — " + why) if why != "" and not locked else "")
	b.disabled = why != ""
	b.accessibility_name = text + ((": " + why) if why != "" else "")
	var tip: Variant = {"title": text, "summary": why} if why != "" else null
	if tip != null:
		TooltipLayer.set_tip(b, tip)
	b.pressed.connect(_arm.bind(what))
	if locked:
		var wrap := HBoxContainer.new()
		wrap.name = "LockedActionRow"
		wrap.add_theme_constant_override(&"separation", 6)
		wrap.add_child(b)
		var badge: PanelContainer = lock_badge(tip)
		wrap.add_child(badge)
		b.set_meta(&"lock_badge", badge)
		parent.add_child(wrap)
	else:
		parent.add_child(b)
	return b


func _arm(what: String) -> void:
	_armed = what
	_rebuild()


func _confirm_row(text: String, action: String, args: Array) -> void:
	var ask := _ln("  " + text)
	ask.accessibility_name = text + " " + _t("ui.abode.confirm_or_cancel")
	var row := HBoxContainer.new()
	_into.add_child(row)
	var ok := Button.new()
	ok.name = "Confirm"
	ok.text = _t("ui.dao_do.confirm")
	ok.theme_type_variation = &"CommitButton"
	ok.pressed.connect(_confirm.bind(action, args))
	row.add_child(ok)
	var cancel := Button.new()
	cancel.name = "Cancel"
	cancel.text = _t("ui.dao_do.cancel")
	cancel.pressed.connect(cancel_inline)
	row.add_child(cancel)
	focus_later(cancel)


func _confirm(action: String, args: Array) -> void:
	_armed = ""
	action_requested.emit(action, args)


# A great sect's card on the loose view: horizontal split card (framed seat painting on the left, name, path/craft/size,
# seat/region, and Visit button on the right) so all 7 Great Sects fit cleanly at 1080p and full cards sit above the fold
# at 720p without slicing through hero art.
func _great_card(g: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "Great_" + str(g.id)
	card.add_theme_stylebox_override("panel", Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 6.0, 2))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 10)
	card.add_child(hrow)
	var art_size := Vector2(140, 86) if compact else Vector2(156, 100)
	var art: PanelContainer = Illustrated.framed(PortraitPicker.place_painting(int(g.get("seat_art", -1))), art_size, str(g.get("seat", "")))
	art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hrow.add_child(art)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hrow.add_child(col)
	var nm := LinkButton.new()
	nm.text = str(g.name) + ((" " + str(g.name_han)) if str(g.get("name_han", "")) != "" else "")
	LinkStyle.apply(nm, "person", "neutral", "paper")
	nm.add_theme_font_size_override("font_size", 18)
	var gid: String = str(g.id)
	nm.pressed.connect(func(): open_requested.emit("sect", gid, ""))
	col.add_child(nm)
	var facts := Label.new()
	facts.text = " · ".join([str(g.get("alignment", "")), str(g.get("specialty_name", "")), _t("ui.sect.members_2", {"p0": int(g.get("members", 0))})].filter(func(x): return str(x) != "" and str(x) != _t("ui.sect.members_2", {"p0": 0})))
	facts.theme_type_variation = &"RowLabel"
	facts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(facts)
	var where := Label.new()
	where.text = " · ".join([_t("ui.sect.seat", {"p0": str(g.seat)}) if str(g.get("seat", "")) != "" else "", str(g.get("region", ""))].filter(func(x): return str(x) != ""))
	where.theme_type_variation = &"RowLabel"
	where.add_theme_color_override("font_color", Color(Illustrated.INK, 0.85))
	where.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(where)
	var b := Button.new()
	b.name = "Visit_" + gid
	if bool(g.get("here", false)):
		b.text = _t("ui.sect.you_are_at_its_seat")
		b.disabled = true
		TooltipLayer.set_tip(b, {"title": _t("ui.sect.visit_the_seat"), "summary": _t("ui.sect.you_are_here_open_the_sect_to_ask_to_join")})
	else:
		b.text = _t("ui.sect.visit_the_seat_2")
		var seat_id: String = str(g.get("seat_id", ""))
		b.disabled = locked or seat_id == ""
		TooltipLayer.set_tip(b, {"title": _t("ui.sect.visit_the_seat"), "summary": _t("ui.window.locked_event_waits") if locked else _t("ui.sect.choose_travel_to_as_this_season_s_focus", {"p0": str(g.seat)})})
		b.pressed.connect(func(): action_requested.emit("travel_place", [seat_id]))
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(b)
	return card


# Standing (−100 to 100) as a meter under its row: the bar from the centre, red below 0, green above, the number in it.
func _standing_meter(st: float, parent: Control) -> void:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 6)
	var neg: ProgressBar = Illustrated.gauge(clampf(-st / 100.0, 0.0, 1.0), Color("#8E1B2A"), 10.0)
	neg.fill_mode = ProgressBar.FILL_END_TO_BEGIN
	neg.custom_minimum_size = Vector2(90, 10)
	var pos: ProgressBar = Illustrated.gauge(clampf(st / 100.0, 0.0, 1.0), Color("#1F6B3A"), 10.0)
	pos.custom_minimum_size = Vector2(90, 10)
	for g in [neg, pos]:
		g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(g)
	var n := Label.new()
	n.text = _t("ui.sect.standing_2", {"p0": ("%+d" % (int(st)))})
	n.theme_type_variation = &"RowLabel"
	r.add_child(n)
	r.accessibility_name = _t("ui.sect.standing_of_100_to_100", {"p0": int(st)})
	parent.add_child(r)


# The sect's formation teaching (Formations rule 8; sects_teaching.json): each formation as its shape, name, grade,
# the rank it needs and its contribution, and Learn (armed: the confirm names the price).
func _build_teaching(v: Dictionary) -> void:
	_sec("teaching", _t("ui.sect.formations_taught_tran_o"))
	_ln(_t("ui.sect.learned_formations_appear_in_your_combat_tab"))
	var grid: GridContainer = Illustrated.grid(_into, 1 if compact else 2, 8)
	grid.name = "Teaching"
	for t in Array(v.teaching):
		var card := PanelContainer.new()
		card.name = "Teach_" + str(t.id)
		card.add_theme_stylebox_override("panel", Illustrated.box(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 6.0, 2))
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)
		var th := FormationBoard.new()
		th.thumb = true
		th.custom_minimum_size = Vector2(64, 64)
		th.dim = 1.0 if bool(t.ok) or bool(t.known) else 0.55
		th.show_view(t.view)
		var thb := PanelContainer.new()
		thb.add_theme_stylebox_override("panel", Illustrated.box(Color("#1B120C"), Illustrated.BRASS_DIM, 1, 2.0, 3))
		thb.add_child(th)
		row.add_child(thb)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		var nm := Label.new()
		nm.text = "%s · %s" % [str(t.name), str(t.name_vi)]
		nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(nm)
		var sub := Label.new()
		sub.text = _t("ui.sect.grade_and_above_contribution", {"p0": int(t.grade), "p1": str(t.rank_name), "p2": int(t.cost)})
		sub.theme_type_variation = &"RowLabel"
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(sub)
		var tid: String = str(t.id)
		if bool(t.known):
			var k := Label.new()
			k.text = "✓ " + _t("ui.char.known")
			col.add_child(k)
		elif _armed == "teach:" + tid and not locked:
			var rr := HBoxContainer.new()
			col.add_child(rr)
			var ok := Button.new()
			ok.name = "ConfirmLearn"
			ok.text = _t("ui.sect.learn_for_contribution", {"p0": int(t.cost)})
			ok.theme_type_variation = &"CommitButton"
			ok.pressed.connect(func():
				_armed = ""
				action_requested.emit("learn_sect_diagram", [tid]))
			rr.add_child(ok)
			var no := Button.new()
			no.text = _t("ui.dao_do.cancel")
			no.pressed.connect(func():
				_armed = ""
				show_view(view, "teaching", locked))
			rr.add_child(no)
		else:
			var b := Button.new()
			b.name = "Learn_" + tid
			b.text = _t("ui.sect.learn")
			b.disabled = locked or not bool(t.ok)
			b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			TooltipLayer.set_tip(b, {"title": str(t.name), "fact": str(t.reason) if not bool(t.ok) else _t("ui.sect.contribution", {"p0": int(t.cost)}), "summary": str(t.idea)})
			b.pressed.connect(func():
				_armed = "teach:" + tid
				show_view(view, "teaching", locked))
			col.add_child(b)
		TooltipLayer.set_tip(card, {"title": "%s · %s" % [str(t.name), str(t.name_vi)], "summary": str(t.idea)})
		grid.add_child(card)


func _link_row(text: String, target: String, id: String, rest: String) -> void:
	var r := HBoxContainer.new()
	_into.add_child(r)
	var l := LinkButton.new()
	l.text = text
	# on parchment a sect link uses the ink person style (the sect style's own colours are for the map, art bible 7.14)
	LinkStyle.apply(l, "person", "neutral", "paper")   # ink links on parchment (the place style is for the map)
	if compact:
		l.add_theme_font_size_override("font_size", 13)
	l.pressed.connect(func(): open_requested.emit(target, id, ""))
	r.add_child(l)
	if rest != "":
		var x := Label.new()
		x.text = "  " + rest
		if compact:
			x.add_theme_font_size_override("font_size", 13)
		x.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		x.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(x)
