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

## Reduced motion flag propagated from PlayerSettings.
var reduced_motion: bool = false

var _armed: String = ""  # "promote", "join", "leave", "desert": the confirm row shown
var _g: VBoxContainer = null  # the wood ground of this build
var _into: Control = null  # the inset the builders write into
var _last_sect_id: String = ""
var _last_rank_idx: int = -1
var _roster_search_text: String = ""
var _roster_sort: String = "realm"  # "realm", "rank", "attitude"
var _roster_search: LineEdit = null
var _roster_grid: GridContainer = null
var _roster_data: Array = []


func _exit_tree() -> void:
	NonCombatVfxFx.cleanup_vfx_in(self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and (not visible or (is_inside_tree() and not is_visible_in_tree())):
		NonCombatVfxFx.cleanup_vfx_in(self)


## True when Reduced Motion is active via settings or OS accessibility preference.
func is_reduced_motion() -> bool:
	return _UI.is_reduced_motion(reduced_motion)


## Fires the cinnabar-and-gold ceremonial seal burst when the player earns a Sect Rank-Up.
func play_sect_rank_up_vfx() -> Control:
	return NonCombatVfxFx.play_sect_rank_up_burst(self, is_reduced_motion())


static func _extract_rank_index(v: Dictionary) -> int:
	var ladder: Array = Array(v.get("ladder", []))
	for i in ladder.size():
		if ladder[i] is Dictionary and bool((ladder[i] as Dictionary).get("current", false)):
			return i
	var you_d: Dictionary = Dictionary(v.get("you", {}))
	if you_d.has("rank_index"):
		return int(you_d.get("rank_index", -1))
	return -1


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event is InputEventKey and event.is_pressed() and not event.is_echo():
		var ke := event as InputEventKey
		if ke.ctrl_pressed and ke.physical_keycode == KEY_F:
			if _roster_search != null and is_instance_valid(_roster_search):
				_roster_search.grab_focus()
				_roster_search.select_all()
				get_viewport().set_input_as_handled()
				return
	super._unhandled_input(event)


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
	return (
		_t("ui.map.sect")
		+ ((": " + str(sc.get("name", ""))) if not sc.is_empty() and str(sc.get("name", "")) != "" else "")
	)


## The armed confirm ("" when none), for tests.
func armed() -> String:
	return _armed


## Clears any armed confirmation and resets base window state when switching sessions.
func reset_session() -> void:
	NonCombatVfxFx.cleanup_vfx_in(self)
	_armed = ""
	_last_sect_id = ""
	_last_rank_idx = -1
	_roster_search_text = ""
	_roster_sort = "realm"
	_roster_data.clear()
	_roster_search = null
	_roster_grid = null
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
		NonCombatVfxFx.cleanup_vfx_in(self)
	var is_gone: bool = bool(v.get("gone", false))
	var mode_s: String = str(v.get("mode", "loose"))
	var cur_ridx: int = _extract_rank_index(v) if (not is_gone and mode_s == "member") else -1
	var promoted: bool = (
		not is_gone
		and mode_s == "member"
		and new_id != ""
		and new_id == _last_sect_id
		and _last_rank_idx >= 0
		and cur_ridx > _last_rank_idx
	)
	if not is_gone:
		if mode_s == "member" and new_id != "":
			_last_sect_id = new_id
			_last_rank_idx = cur_ridx
		else:
			_last_sect_id = ""
			_last_rank_idx = -1
	super.show_view(v, section, is_locked)
	if promoted:
		play_sect_rank_up_vfx()


func _sec(key: String, title: String, icon_id: String = "") -> void:
	_into = section_in(_g, key, title, true, icon_id)
	if compact:
		_into.add_theme_constant_override("separation", 2)
		if _into.get_parent() is PanelContainer:
			var sb := Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 6.0, 2)
			sb.content_margin_top = 4.0
			sb.content_margin_bottom = 4.0
			(_into.get_parent() as PanelContainer).add_theme_stylebox_override("panel", sb)


static func _set_btn_icon(b: Button, sym_id: String, px: int = 15, sep: int = 5) -> void:
	if b == null or sym_id == "":
		return
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t == null:
		return
	b.icon = t
	b.add_theme_constant_override(&"icon_max_width", px)
	b.add_theme_constant_override(&"h_separation", sep)


static func _path_icon_id(alignment_name: String) -> String:
	var f: String = TextNorm.fold(alignment_name.strip_edges())
	if f.contains("ma") or f.contains("demonic") or f.contains("trung") or f.contains("neutral"):
		return "sym_karma"
	return "win_dao_do"


static func _craft_icon_id(specialty: String, specialty_name: String) -> String:
	var f: String = TextNorm.fold((specialty + " " + specialty_name).strip_edges())
	if f.contains("formation") or f.contains("tran"):
		return "sym_formation"
	if f.contains("alchemy") or f.contains("dan"):
		return "sym_alchemy"
	if f.contains("forge") or f.contains("refin") or f.contains("khi"):
		return "sym_forge"
	if f.contains("talisman") or f.contains("phu"):
		return "sym_talisman"
	if f.contains("beast") or f.contains("ngu thu") or f.contains("thu"):
		return "win_beasts"
	return "bubble_work"


static func _realm_index_from_dict(d: Dictionary) -> int:
	if d.has("realm_index"):
		return clampi(int(d.get("realm_index", 0)), 0, 4)
	var rid: String = UiSymbols.realm_id_from_text(str(d.get("realm_label", "")))
	if rid != "":
		return UiSymbols.REALM_IDS.find(rid)
	return -1


static func _gate_stat_icon_id(label: String, need_val: String) -> String:
	var f: String = TextNorm.fold(label.strip_edges())
	if f.contains("realm") or f.contains("canh gioi"):
		var rid: String = UiSymbols.realm_id_from_text(need_val)
		return rid if rid != "" else "cult"
	if f.contains("contribution") or f.contains("cong hien"):
		return "sect"
	if f.contains("standing") or f.contains("danh vong"):
		return "renown"
	if f.contains("linh thach") or f.contains("stone") or f == "lt":
		return "lt"
	return ""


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
	if sc.is_empty():  # loose overview: title + compact right-aligned status pill on one row
		var hrow := _UI.hbox(header, 10)
		var top := _UI.wlbl(hrow, _t("ui.sect.loose_cultivator_tan_tu"), 0, null, &"HeadingLabel", "", true)
		hrow.add_child(_header_pill(_t("ui.sect.you_belong_to_no_sect_tan_tu"), ""))
	elif mode == "member":
		var y: Dictionary = Dictionary(v.get("you", {}))
		var rname: String = str(y.get("rank_name", "")).replace("{", "").replace("}", "")
		var contrib: float = float(y.get("contribution", 0.0))
		var st_val: int = int(y.get("standing", 0))
		var is_hostile: bool = bool(y.get("hostile", false))
		var st_tok: String = (
			"{good:%d}" % st_val
			if st_val > 0
			else ("{bad:%d}" % st_val if st_val < 0 else str(st_val))
		)
		var you_spec: String = _t(
			"ui.sect.you_contribution_standing",
			{
				"p0": "{sym:sym_sect_rank} {b:%s}" % rname,
				"p1": "{sym:sect} {gold:%s}" % HudReadouts.stones_text(contrib),
				"p2": "{sym:renown} %s" % st_tok,
				"p3": ("  ({bad:%s})" % _t("ui.sect.hostile")) if is_hostile else ""
			}
		)
		var you_rtl: RichTextLabel = _UI.sym_rtxt(
			header, you_spec, 13 if compact else 15, true, true, "MemberSummary", true
		)
		_UI.ctl(
			you_rtl,
			{
				"mf": Control.MOUSE_FILTER_STOP,
				"fm": Control.FOCUS_ALL,
				"tip":
				{
					"title": _t("ui.sect.contribution_and_standing"),
					"summary":
					_t(
						"ui.sect.contribution_cong_hien_is_earned_by_sect_dut",
						{"p0": int(Dictionary(view.get("leave_preview", {})).get("hostile_threshold", -30))}
					)
				}
			}
		)
	else:
		# outsider detail view: compact right-aligned header pill so hero & notables sit higher above the fold
		var hrow := _UI.hbox(header, 8)
		var sp := Control.new()
		_UI.ctl(sp, {"sfh": Control.SIZE_EXPAND_FILL, "mf": Control.MOUSE_FILTER_IGNORE})
		hrow.add_child(sp)
		var join_d: Dictionary = Dictionary(v.get("join", {}))
		var standing_known: bool = join_d.has("standing")
		var join_standing: int = int(join_d.get("standing", 0))
		var pill_text: String = (
			_t("ui.sect.not_of_this_sect")
			+ ((" · " + _t("ui.auction.standing", {"p0": join_standing})) if standing_known else "")
		)
		var pill_tip: String = (
			_t("ui.sect.you_are_not_of_this_sect")
			+ ((" " + _t("ui.sect.its_standing_with_you", {"p0": join_standing})) if standing_known else "")
		)
		hrow.add_child(_header_pill(pill_text, pill_tip))
	_g = Illustrated.ground(body, 4 if compact else 6)
	if compact and _g.get_parent() is PanelContainer:
		(_g.get_parent() as PanelContainer).add_theme_stylebox_override(
			"panel", Illustrated.recess(Illustrated.GROUND, Illustrated.SEPIA, 1, 4.0, 2)
		)
	_into = _g
	if not sc.is_empty():
		_build_hero(sc)
	if str(sc.get("status", "active")) == "fallen":
		_sec("fallen", _t("ui.sect.fallen"), "status_warn")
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
		_build_diplomacy(v, sc)
	if loose_no_seat and others.is_empty():
		# Collapse both empty SECT HERE and OTHER SECTS boxes into one slim recessed strip so Great Sects fit cleanly.
		_status_strip(
			"LooseStatusBanner",
			_t("ui.sect.sect_here_none_other_sects_here_none"),
			_t("ui.sect.no_sect_has_its_seat_here_sects_recruit_only")
		)
	else:
		if loose_no_seat:
			_status_strip(
				"SectHereBanner",
				_t("ui.sect.sect_here_none"),
				_t("ui.sect.no_sect_has_its_seat_here_sects_recruit_only_2")
			)
		if not others.is_empty():
			_sec("others", _t("ui.sect.other_sects"), "win_sect")
			for raw_o in others:
				if not (raw_o is Dictionary):
					continue
				var o: Dictionary = raw_o as Dictionary
				_link_row(
					str(o.get("name", "")),
					"sect",
					str(o.get("id", "")),
					("  (" + _t("ui.sect.hostile") + ")") if bool(o.get("hostile", false)) else "",
					-1,
					"win_sect"
				)
				_standing_meter(float(o.get("standing", 0.0)), _into)
		else:
			_status_strip(
				"OtherSectsBanner",
				_t("ui.sect.other_sects_none"),
				_t("ui.sect.no_other_sect_has_a_standing_with_you_yet")
			)
	if mode == "loose":
		_sec("great", _t("ui.sect.great_sects"), "win_sect")
		var hint := _ln(_t("ui.sect.sects_recruit_only_at_their_seat_travel_ther"))
		hint.theme_type_variation = &"RowLabel"
		hint.add_theme_color_override("font_color", Color(Illustrated.INK, 0.8))
		var cards: GridContainer = Illustrated.grid(_into, 1 if compact else 2, 6)
		for g in Array(v.get("great", [])):
			cards.add_child(_great_card(g))
	if not Array(v.get("teaching", [])).is_empty() and not (v.get("sect", {}) as Dictionary).is_empty():
		_build_teaching(v)
	if mode == "member":
		_sec("services", _t("ui.sect.services"), "bubble_sect")
		_build_beast_hall(v, sc)
		_build_talisman_hall(v, sc)
		_ln(_t("ui.sect.other_contribution_services_residence_treasu"))
		_build_leave()
	elif (
		not sc.is_empty()
		and str(sc.get("status", "active")) == "active"
		and (not Dictionary(v.get("beast_hall", {})).is_empty() or _has_talisman_hall(v, sc))
	):
		_sec("services", _t("ui.sect.services"), "bubble_sect")
		_build_beast_hall(v, sc)
		_build_talisman_hall(v, sc)
	_set_btn_icon(bar_open(_t("ui.map.character"), "character"), "win_character", 15)
	_set_btn_icon(bar_open(_t("ui.outliner.places"), "places"), "win_places", 15)
	# Pin the primary commit/action button cleanly on the far right, separated from the footer breadcrumbs on the left.
	var primary: Button = null
	if mode != "member" and not jn.is_empty():
		primary = bar_jump(
			_t("ui.sect.join"), "here", "" if bool(jn.get("ok", false)) else _t("ui.sect.not_now_see_the_reasons")
		)
		_set_btn_icon(primary, "win_sect", 15)
	elif mode == "member":
		var nx: Dictionary = v.get("next", {}) if v.get("next") is Dictionary else {}
		if not nx.is_empty() and not bool(nx.get("top", false)):
			var eligible: bool = _can_promote(nx) and not locked
			var why: String = (
				""
				if eligible
				else (_t("ui.window.locked_event_waits") if locked else "; ".join(Array(nx.get("missing", []))))
			)
			primary = bar_jump(_t("ui.sect.promote"), "place", why)
			_set_btn_icon(primary, "sym_sect_rank", 15)
			if not eligible:
				primary.theme_type_variation = &""
				_style_subdued_promote(primary)
	if primary != null:
		var bar_spacer := Control.new()
		bar_spacer.name = "BarSpacer"
		_UI.ctl(bar_spacer, {"sfh": Control.SIZE_EXPAND_FILL, "mf": Control.MOUSE_FILTER_IGNORE})
		bar.add_child(bar_spacer)
		bar.move_child(primary, bar.get_child_count() - 1)


func _header_pill(text: String, tip: String) -> PanelContainer:
	var pill := _UI.panel(null, null, "StatusPill")
	var sb: StyleBoxFlat = Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.8), 1, 3.0, 3)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	_UI.ctl(pill, {"sb": sb, "sfv": Control.SIZE_SHRINK_CENTER})
	var prow := _UI.hbox(pill, 5)
	var stex: Texture2D = UiSymbols.tex("win_sect")
	if stex != null:
		var sic: TextureRect = _UI.tex_rect(prow, stex, Vector2(14, 14))
		sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.lbl(prow, text, 0, Illustrated.INK, false, &"RowLabel")
	if tip != "":
		TooltipLayer.set_tip(pill, {"title": _t("ui.sect.standing"), "summary": tip})
	return pill


func _status_strip(node_name: String, text: String, tip: String) -> PanelContainer:
	var p := _UI.panel(_g, null, node_name)
	var sb: StyleBoxFlat = Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.72), 1, 4.0, 2)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	_UI.ctl(p, {"sb": sb, "sfh": Control.SIZE_EXPAND_FILL})
	_UI.wlbl(p, text, 0, Color(Illustrated.INK, 0.85), &"RowLabel")
	TooltipLayer.set_tip(p, {"title": text, "summary": tip})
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
	var norm := _UI.sb(Color(0.24, 0.16, 0.11, 0.12), Color(Illustrated.SEPIA, 0.80), 1, 3, 10.0, 4.0)
	var hov := _UI.sb_dup(norm, Color(0.24, 0.16, 0.11, 0.22), Illustrated.BRASS_DIM)
	var prs := _UI.sb_dup(norm, Color(0.24, 0.16, 0.11, 0.30), Illustrated.GILT)
	_UI.apply_btn_styles(
		b,
		norm,
		hov,
		prs,
		null,
		true,
		{"c": Color("#5A4428"), "h": Illustrated.INK, "f": Illustrated.INK, "p": Illustrated.INK}
	)


func _build_place(v: Dictionary) -> void:
	_sec("place", _t("ui.sect.your_place"), "sym_sect_rank")
	var ladder: Array = Array(v.get("ladder", []))
	var ladder_row := _UI.hflow(_into, 4 if compact else 6, 2 if compact else 4, "LadderRow")
	var lad_lbl := _UI.lbl(null, _t("ui.sect.ladder"), 0, Color(Illustrated.INK, 0.85), false, &"RowLabel")
	if compact:
		lad_lbl.add_theme_font_size_override(&"font_size", 13)
	lad_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ladder_row.add_child(lad_lbl)
	for i in ladder.size():
		if i > 0:
			var sep := _UI.lbl(null, "·", 0, Color(Illustrated.INK, 0.6))
			if compact:
				sep.add_theme_font_size_override(&"font_size", 13)
			sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ladder_row.add_child(sep)
		var r: Dictionary = ladder[i]
		if bool(r.current):
			var pill := _UI.panel(ladder_row, null, "CurrentRankPill")
			var psb := Illustrated.recess(Color("#EFE2BE"), Illustrated.BRASS, 1, 2.0, 3)
			psb.content_margin_left = 5.0 if compact else 6.0
			psb.content_margin_right = 5.0 if compact else 6.0
			psb.content_margin_top = 1.0
			psb.content_margin_bottom = 1.0
			_UI.ctl(pill, {"sb": psb, "sfv": Control.SIZE_SHRINK_CENTER})
			var pbox := _UI.hbox(pill, 4)
			var rtex: Texture2D = UiSymbols.tex("sym_sect_rank")
			if rtex != null:
				var ric: TextureRect = _UI.tex_rect(pbox, rtex, Vector2(13 if compact else 15, 13 if compact else 15))
				ric.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				ric.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_UI.lbl(
				pbox, "▶ " + str(r.name), 13 if compact else 15, Illustrated.INK, false, &"RowLabel", "CurrentRankLabel"
			)
		else:
			var rl := _UI.lbl(null, str(r.name), 0, Color(Illustrated.INK, 0.75))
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
	var gate_ic_px: float = 13.0 if compact else 15.0
	if not bool(nx.get("reachable", false)):
		var lock_t: Texture2D = UiSymbols.tex("status_lock")
		for m in Array(nx.get("missing", [])):
			var mrow := _UI.hbox(_into, 5)
			if lock_t != null:
				var lic: TextureRect = _UI.tex_rect(mrow, lock_t, Vector2(gate_ic_px, gate_ic_px))
				lic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				lic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var ml := _UI.wlbl(mrow, "   ✗ " + str(m), 13 if compact else 0, Illustrated.CINNABAR, &"", "", true)
			ml.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var trial_l := _ln("   " + _t("ui.sect.the_head_s_trial_is_not_in_the_game_yet"))
		if compact:
			trial_l.add_theme_font_size_override(&"font_size", 13)
		return
	var all_met: bool = true
	var gate_list: Array = Array(nx.get("gate", []))
	var ok_t: Texture2D = UiSymbols.tex("sym_check_ok")
	var no_t: Texture2D = UiSymbols.tex("status_lock")
	for gi in gate_list.size():
		var g: Dictionary = gate_list[gi]
		var is_met: bool = bool(g.met)
		all_met = all_met and is_met
		var gate_lbl: String = _t_dyn(str(g.label))
		var gate_status: String = _t("ui.sect.gate_met") if is_met else _t("ui.sect.gate_not_met")
		var grow := _UI.hbox(_into, 5, "GateLine_%d" % gi)
		var st_tex: Texture2D = ok_t if is_met else no_t
		if st_tex != null:
			var sic: TextureRect = _UI.tex_rect(grow, st_tex, Vector2(gate_ic_px, gate_ic_px))
			sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			sic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var stat_id: String = _gate_stat_icon_id(str(g.label), str(g.need))
		var stat_tex: Texture2D = UiSymbols.tex(stat_id) if stat_id != "" else null
		if stat_tex != null:
			var stic: TextureRect = _UI.tex_rect(grow, stat_tex, Vector2(gate_ic_px, gate_ic_px))
			stic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			stic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var l := _UI.wlbl(
			grow,
			_t(
				"ui.sect.gate_row",
				{
					"mark": "✓" if is_met else "✗",
					"label": gate_lbl,
					"have": str(g.have),
					"need": str(g.need),
					"status": gate_status
				}
			),
			13 if compact else 0,
			RosewoodTheme.polarity_color(is_met, "paper"),
			&"",
			"GateRow_%d" % gi,
			true
		)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		l.accessibility_name = _t(
			"ui.sect.gate_row_a11y",
			{"label": gate_lbl, "have": str(g.have), "need": str(g.need), "status": gate_status}
		)
	var mission_l := _ln(_t("ui.sect.missions_are_a_season_focus_choose_mission_i"))
	if compact:
		mission_l.add_theme_font_size_override(&"font_size", 12)
	var row := _UI.hbox(_into)
	if _armed == "promote" and not locked:
		_confirm_row(
			_t(
				"ui.sect.promote_to_spends_contribution",
				{"p0": str(nx.rank_name), "p1": HudReadouts.stones_text(float(nx.cost))}
			),
			"promote",
			[],
			"sym_sect_rank"
		)
	else:
		var b := _arm_button(
			_t("ui.sect.promote"), "promote", row, "" if all_met else "; ".join(Array(nx.get("missing", [])))
		)
		b.name = "Promote"
		_set_btn_icon(b, "sym_sect_rank", 15)
		if all_met and not locked:
			b.theme_type_variation = &"CommitButton"


func _build_join(v: Dictionary) -> void:
	var j: Dictionary = Dictionary(v.get("join", {}))
	var sc_d: Dictionary = Dictionary(v.get("sect", {}))
	_sec("here", _t("ui.sect.sect_here") if bool(j.get("here", false)) else _t("ui.sect.joining"), "win_sect")
	var st_row := _UI.hbox(_into, 5)
	var ren_t: Texture2D = UiSymbols.tex("renown")
	if ren_t != null:
		var ric: TextureRect = _UI.tex_rect(st_row, ren_t, Vector2(15, 15))
		ric.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ric.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.wlbl(st_row, _t("ui.sect.its_standing_with_you", {"p0": int(j.get("standing", 0))}), 0, null, &"", "", true)
	var lock_t: Texture2D = UiSymbols.tex("status_lock")
	for r in Array(j.get("reasons", [])):
		var rrow := _UI.hbox(_into, 5)
		if lock_t != null:
			var lic: TextureRect = _UI.tex_rect(rrow, lock_t, Vector2(15, 15))
			lic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			lic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_UI.wlbl(rrow, "   ✗ " + str(r), 0, RosewoodTheme.semantic_bad_paper(), &"", "", true)
	if bool(j.get("ok", false)):
		var ok_row := _UI.hbox(_into, 5)
		var ok_t: Texture2D = UiSymbols.tex("sym_check_ok")
		if ok_t != null:
			var oic: TextureRect = _UI.tex_rect(ok_row, ok_t, Vector2(15, 15))
			oic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			oic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_UI.wlbl(ok_row, "   ✓ " + _t("ui.sect.it_would_take_you_as_an_outer_disciple"), 0, RosewoodTheme.semantic_good_paper(), &"", "", true)
	var row := _UI.hbox(_into)
	if _armed == "join" and not locked:
		_confirm_row(
			_t("ui.sect.join_as_an_outer_disciple_a_sect_asks_duties", {"p0": str(sc_d.get("name", ""))}),
			"join_sect",
			[str(sc_d.get("id", ""))],
			"win_sect"
		)
	else:
		var b := _arm_button(
			_t("ui.sect.join"),
			"join",
			row,
			"" if bool(j.get("ok", false)) else _t("ui.sect.not_now_see_the_reasons_above")
		)
		b.name = "Join"
		_set_btn_icon(b, "win_sect", 15)


# The banner: the seat's painting (the place catalogue, assets/art/places) with the sect's name on a dark cartouche.
func _build_hero(sc: Dictionary) -> void:
	var art: Texture2D = PortraitPicker.place_painting(int(sc.get("seat_art", -1)))
	var hero: PanelContainer = Illustrated.framed(
		art, Vector2(0, 92 if compact else 172), str(sc.get("name", "")), false, _loc(), true, true
	)
	hero.name = "Hero"
	_g.add_child(hero)
	var plate := PanelContainer.new()
	var plate_sb: StyleBoxFlat = Illustrated.box(Color(0.06, 0.09, 0.07, 0.86), Illustrated.BRASS, 2, 8.0, 2)
	if compact:
		plate_sb.content_margin_left = 8.0
		plate_sb.content_margin_right = 8.0
		plate_sb.content_margin_top = 3.0
		plate_sb.content_margin_bottom = 3.0
	_UI.ctl(plate, {"sb": plate_sb, "sfh": Control.SIZE_SHRINK_BEGIN, "sfv": Control.SIZE_SHRINK_END})
	var pc := _UI.vbox(plate, 0)
	var nm := _UI.lbl(
		null,
		str(sc.get("name", "")) + ((" " + str(sc.name_han)) if str(sc.get("name_han", "")) != "" else ""),
		0,
		Illustrated.BONE,
		false,
		&"TitleLabel"
	)
	if compact:
		nm.add_theme_font_size_override("font_size", 18)
	pc.add_child(nm)
	if str(sc.get("gloss", "")) != "":
		var gl := _UI.lbl(null, str(sc.gloss), 0, null, false, &"WoodLabel")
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
	var row := _UI.hbox(_g, 6 if compact else 8)
	var head: Dictionary = sc.get("head", {})
	if str(head.get("id", "")) != "":
		var hp: PanelContainer = Illustrated.framed(
			PortraitPicker.texture_for(head.get("portrait", {})),
			Vector2(106, 126) if compact else Vector2(144, 174),
			"?"
		)
		hp.name = "HeadPortrait"
		_UI.ctl(
			hp,
			{
				"sfv": Control.SIZE_SHRINK_BEGIN,
				"tip":
				{
					"title": str(head.name),
					"fact": _t("ui.sect.head_of_the_sect") + " · " + str(head.get("realm_label", ""))
				}
			}
		)
		row.add_child(hp)
	var fc: VBoxContainer = Illustrated.inset(row, "")
	fc.add_theme_constant_override("separation", 2 if compact else 3)
	if compact and fc.get_parent() is PanelContainer:
		var fsb := Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 6.0, 2)
		fsb.content_margin_top = 4.0
		fsb.content_margin_bottom = 4.0
		(fc.get_parent() as PanelContainer).add_theme_stylebox_override("panel", fsb)
	var kind_l := _UI.lbl(
		null,
		_t("ui.sect.great_sect") if str(sc.kind) == "great" else _t("ui.sect.minor_sect"),
		0,
		null,
		false,
		&"HeadingLabel"
	)
	if compact:
		kind_l.add_theme_font_size_override("font_size", 15)
	kind_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fc.add_child(kind_l)
	_into = fc
	if str(head.get("name", "")) != "":
		_link_row(
			_t("ui.sect.head") + ": " + str(head.name),
			"person",
			str(head.id),
			str(head.get("realm_label", "")),
			_realm_index_from_dict(head)
		)
	if str(sc.seat.get("name", "")) != "":
		_link_row(
			_t("ui.outliner.seat") + ": " + str(sc.seat.name),
			"place",
			str(sc.seat.id),
			str(sc.get("region", "")),
			-1,
			"win_places"
		)
	var tiles: GridContainer = Illustrated.grid(fc, 4, 4 if compact else 6)
	tiles.name = "FactTiles"
	# what a player choosing a sect needs first: its path and craft, then its size and wealth (weak-point review)
	var path_v: String = str(sc.get("alignment_name", "")) if str(sc.get("alignment_name", "")) != "" else "—"
	var craft_v: String = str(sc.get("specialty_name", "")) if str(sc.get("specialty_name", "")) != "" else "—"
	var members_v: String = "%d" % int(sc.get("members", 0))
	var founded_note: String = _t("ui.sect.founded_yr", {"p0": int(sc.get("founded_year", 0))})
	var treasury_v: String = HudReadouts.stones_text(float(sc.get("treasury", 0)))
	var path_ic: Texture2D = UiSymbols.tex(_path_icon_id(path_v))
	var craft_ic: Texture2D = UiSymbols.tex(_craft_icon_id(str(sc.get("specialty", "")), craft_v))
	var members_ic: Texture2D = Illustrated.tex("res://assets/icons/ui/sect_members.png")
	var founded_ic: Texture2D = load(SECT_FOUNDED_ICON) if ResourceLoader.exists(SECT_FOUNDED_ICON) else null
	var treasury_ic: Texture2D = Illustrated.tex("res://assets/icons/hud/res_linh_thach.png")
	var path_t: PanelContainer = (
		_compact_fact_tile(path_ic, _t("ui.sect.path"), path_v, "")
		if compact
		else Illustrated.tile(path_ic, _t("ui.sect.path"), path_v, "", 0.0)
	)
	TooltipLayer.set_tip(
		path_t, {"title": _t("ui.sect.path"), "summary": _t("ui.sect.righteous_chinh_ao_demonic_ma_ao_or_neutral")}
	)
	tiles.add_child(path_t)
	tiles.add_child(
		(
			_compact_fact_tile(craft_ic, _t("ui.sect.craft"), craft_v, "")
			if compact
			else Illustrated.tile(craft_ic, _t("ui.sect.craft"), craft_v, "", 0.0)
		)
	)
	var members_t: PanelContainer = (
		_compact_fact_tile(members_ic, _t("ui.sect.members"), members_v, founded_note)
		if compact
		else Illustrated.tile(members_ic, _t("ui.sect.members"), members_v, founded_note, 0.0)
	)
	_attach_founded_icon(members_t, founded_ic, 12.0 if compact else 16.0)
	tiles.add_child(members_t)
	tiles.add_child(
		(
			_compact_fact_tile(treasury_ic, _t("ui.sect.treasury"), treasury_v, "")
			if compact
			else Illustrated.tile(treasury_ic, _t("ui.sect.treasury"), treasury_v, "", 0.0)
		)
	)
	var regions: Array = Array(sc.get("regions", []))
	var holds_l := _UI.wlbl(
		null, _t("ui.sect.holds", {"p0": ", ".join(regions) if not regions.is_empty() else _t("ui.sect.no_region")})
	)
	if compact:
		holds_l.add_theme_font_size_override("font_size", 12)
	fc.add_child(holds_l)
	if str(sc.get("lore", "")) != "":  # the seat's look from the place catalogue, as in the mock-up's lore card
		var lore := _UI.wlbl(null, "", 0, Color(Illustrated.INK, 0.85), &"", "Lore")
		lore.text = str(sc.lore)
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
	var row := _UI.hbox(parent, 3 if icon_px <= 12.0 else 4, "FoundedNoteRow", true)
	var ic := _UI.tex_rect(
		row, icon, Vector2(icon_px, icon_px), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "FoundedIcon"
	)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_UI.ctl(nl, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_SHRINK_CENTER})
	row.add_child(nl)
	parent.move_child(row, idx)


## Compact fact tile for the 4-across strip in 720p mode so all 4 sect facts stay unclipped above YOUR PLACE.
static func _compact_fact_tile(
	icon: Texture2D, label_s: String, value_s: String, note_s: String = ""
) -> PanelContainer:
	var tile := PanelContainer.new()
	var sb := Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.72), 1, 4.0, 2)
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	_UI.ctl(tile, {"sb": sb, "sfh": Control.SIZE_EXPAND_FILL, "fm": Control.FOCUS_ALL})
	var col := _UI.vbox(tile, 1)
	var head := _UI.hbox(col, 3)
	if icon != null:
		var ic := _UI.tex_rect(head, icon, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "TileIcon")
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var ll := _UI.lbl(head, label_s, 12, null, false, &"RowLabel", "TileLabel", true)
	ll.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var vl := _UI.lbl(
		col, value_s, 12 if value_s.length() >= 11 else 13, null, false, &"HeadingLabel", "TileValue", true
	)
	vl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if note_s != "":
		var nl := _UI.lbl(col, note_s, 12, Color(Illustrated.INK, 0.72), false, &"RowLabel", "TileNote", true)
		nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tile.accessibility_name = "%s %s%s" % [label_s, value_s, (" " + note_s) if note_s != "" else ""]
	return tile


# The notable members as portrait medallions (in the member view after "Your place", so Promote stays near the top at
# 1280x720: round-2 review, decided 2026-11-24).
func _build_notables(sc: Dictionary) -> void:
	_roster_search = null
	_roster_grid = null
	var notables: Array = Array(sc.get("notables", []))
	_roster_data = notables
	if not notables.is_empty():
		var nc: VBoxContainer = section_in(_g, "members", _t("ui.sect.notable_members"), true, "sect_members")
		nc.add_theme_constant_override("separation", 4)
		var ctrl_row := _UI.hbox(nc, 6, "SectRosterControls")
		var s_ed := LineEdit.new()
		s_ed.name = "SectRosterSearch"
		s_ed.placeholder_text = _t("ui.sect.search_roster")
		s_ed.text = _roster_search_text
		s_ed.clear_button_enabled = true
		s_ed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s_ed.custom_minimum_size = Vector2(140, 28)
		s_ed.text_changed.connect(
			func(txt: String):
				_roster_search_text = txt
				_populate_roster_grid()
		)
		ctrl_row.add_child(s_ed)
		_roster_search = s_ed
		var sort_opt := OptionButton.new()
		sort_opt.name = "SectRosterSort"
		sort_opt.custom_minimum_size = Vector2(110, 28)
		var sort_keys: Array[String] = ["realm", "rank", "attitude"]
		var sort_lbls: Array[String] = [
			_t("ui.sect.sort_realm"), _t("ui.sect.sort_rank"), _t("ui.sect.sort_attitude")
		]
		for si in sort_keys.size():
			sort_opt.add_item(sort_lbls[si], si)
			if sort_keys[si] == _roster_sort:
				sort_opt.select(si)
		sort_opt.item_selected.connect(
			func(idx: int):
				if idx >= 0 and idx < sort_keys.size():
					_roster_sort = sort_keys[idx]
					_populate_roster_grid()
		)
		ctrl_row.add_child(sort_opt)
		var ng: GridContainer = Illustrated.grid(nc, 1 if compact else 2, 6)
		ng.name = "SectRosterGrid"
		_roster_grid = ng
		_populate_roster_grid()
	_into = _g


func _populate_roster_grid() -> void:
	if _roster_grid == null or not is_instance_valid(_roster_grid):
		return
	for ch in _roster_grid.get_children():
		_roster_grid.remove_child(ch)
		ch.queue_free()
	var q: String = TextNorm.fold(_roster_search_text.strip_edges())
	var items: Array = []
	for raw_m in _roster_data:
		if not (raw_m is Dictionary):
			continue
		var m: Dictionary = raw_m as Dictionary
		if q != "":
			var hay: String = TextNorm.fold(
				"%s %s %s" % [str(m.get("name", "")), str(m.get("rank", "")), str(m.get("realm_label", ""))]
			)
			if not hay.contains(q):
				continue
		items.append(m)
	items.sort_custom(
		func(a: Variant, b: Variant) -> bool:
			var da: Dictionary = a as Dictionary
			var db: Dictionary = b as Dictionary
			match _roster_sort:
				"rank":
					var ra: int = int(da.get("rank_index", da.get("rank_order", 0)))
					var rb: int = int(db.get("rank_index", db.get("rank_order", 0)))
					if ra != rb:
						return ra > rb
					var rla: String = TextNorm.fold(str(da.get("rank", "")))
					var rlb: String = TextNorm.fold(str(db.get("rank", "")))
					if rla != rlb:
						return rla < rlb
				"attitude":
					var aa: int = int(da.get("attitude", 0))
					var ab: int = int(db.get("attitude", 0))
					if aa != ab:
						return aa > ab
				_:
					var ma: int = _realm_index_from_dict(da)
					var mb: int = _realm_index_from_dict(db)
					if ma != mb:
						return ma > mb
			return TextNorm.fold(str(da.get("name", ""))) < TextNorm.fold(str(db.get("name", "")))
	)
	for m in items:
		var mr := _UI.hbox(null, 8)
		mr.add_child(
			Illustrated.medallion(PortraitPicker.texture_for(m.get("portrait", {})), 44.0 if compact else 48.0)
		)
		var mc := _UI.vbox(mr, 0)
		mc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var l := _UI.link(null, str(m.name))
		LinkStyle.apply(l, "person", "neutral", "paper")
		var pid: String = str(m.id)
		l.pressed.connect(func(): open_requested.emit("person", pid, ""))
		mc.add_child(l)
		var sub_row := _UI.hbox(mc, 4)
		var m_ridx: int = _realm_index_from_dict(m)
		if m_ridx >= 0:
			var m_crest: Texture2D = UiSymbols.realm_tex(m_ridx)
			if m_crest != null:
				var mic: TextureRect = _UI.tex_rect(sub_row, m_crest, Vector2(16, 16))
				mic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				mic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_UI.lbl(
			sub_row,
			" · ".join(
				[str(m.get("rank", "")), str(m.get("realm_label", ""))].filter(func(x): return str(x) != "")
			),
			0,
			null,
			false,
			&"RowLabel"
		)
		_roster_grid.add_child(mr)


func _build_facts(sc: Dictionary) -> void:
	_sec("facts", _t("ui.sect.the_sect"), "sym_scroll")
	var levels: Dictionary = sc.get("levels", {})
	if not levels.is_empty():
		var parts: Array = []
		for k in levels:
			parts.append("%s %s" % [str(k), str(levels[k])])
		_rw(_t("ui.sect.levels"), ", ".join(parts))
	var regions: Array = Array(sc.get("regions", []))
	_rw(
		_t("ui.sect.holds_2"),
		(
			(_t("ui.sect.regions", {"p0": regions.size()}) + ", ".join(regions))
			if not regions.is_empty()
			else _t("ui.sect.no_region")
		)
	)
	var liege_d: Dictionary = Dictionary(sc.get("liege", {}))
	if str(liege_d.get("name", "")) != "":
		_link_row(_t("ui.sect.liege") + ": " + str(liege_d.get("name", "")), "sect", str(liege_d.get("id", "")), "")


func _diplomacy_goal_label(gkind: String, gname: String, opp_name: String) -> String:
	match gkind:
		"compact_enforce":
			return _t("ui.sect.diplomacy_goal_compact")
		"border_clash":
			return _t("ui.sect.diplomacy_goal_border")
		"rebellion":
			return _t("ui.sect.diplomacy_goal_rebellion")
		_:
			var clean_g: String = gname.strip_edges()
			return clean_g if (clean_g != "" and clean_g != opp_name) else ""


func _build_diplomacy(v: Dictionary, sc: Dictionary) -> void:
	var dip: Dictionary = Dictionary(v.get("diplomacy", sc.get("diplomacy", {})))
	var wars: Array = Array(dip.get("wars", []))
	var allies: Array = Array(dip.get("allies", []))
	var truces: Array = Array(dip.get("truces", []))
	var rivals: Array = Array(dip.get("rivals", []))
	var actions: Array = Array(dip.get("actions", [])) if str(v.get("mode", "")) == "member" else []
	_sec("diplomacy", _t("ui.sect.diplomacy"), "status_warn" if not wars.is_empty() else "win_sect")
	if wars.is_empty() and allies.is_empty() and truces.is_empty() and rivals.is_empty():
		var peace_lbl: Label = _ln(_t("ui.sect.diplomacy_at_peace"))
		peace_lbl.name = "DiplomacyAtPeace"
		peace_lbl.add_theme_color_override("font_color", Color(Illustrated.INK, 0.78))
		if not actions.is_empty():
			_build_diplomacy_actions(actions)
		return
	var sub_fs: int = 12 if compact else 13
	if not wars.is_empty():
		var whdr := _UI.hbox(_into, 6)
		var war_col: Color = RosewoodTheme.semantic_bad_paper()
		var wlbl: Label = _UI.lbl(whdr, _t("ui.sect.diplomacy_wars"), sub_fs, war_col, false, &"HeadingLabel")
		wlbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var wbadge := _UI.icon_pill(
			whdr,
			"status_warn",
			_t("ui.sect.diplomacy_badge_at_war", {"count": wars.size()}),
			Color("#3A1512"),
			war_col,
			Illustrated.BONE,
			12 if compact else 13,
			13 if compact else 14,
			"AtWarBadge"
		)
		wbadge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for raw_w in wars:
			if not (raw_w is Dictionary):
				continue
			var w: Dictionary = raw_w as Dictionary
			var opp_id: String = str(w.get("opponent_id", ""))
			var opp_name: String = str(w.get("opponent_name", opp_id))
			var role_txt: String = (
				_t("ui.sect.diplomacy_war_attacker")
				if str(w.get("role", "attacker")) == "attacker"
				else _t("ui.sect.diplomacy_war_defender")
			)
			var goal_txt: String = _diplomacy_goal_label(
				str(w.get("goal_kind", "")), str(w.get("goal_name", "")), opp_name
			)
			var ws_str: String = "%+d" % int(w.get("warscore", 0))
			var thr_i: int = maxi(1, int(w.get("threshold", 30)))
			var yr_i: int = int(w.get("began_year", 0))
			var rest: String = (
				_t(
					"ui.sect.diplomacy_war_row_goal",
					{"role": role_txt, "goal": goal_txt, "score": ws_str, "threshold": thr_i, "year": yr_i}
				)
				if goal_txt != ""
				else _t(
					"ui.sect.diplomacy_war_row",
					{"role": role_txt, "score": ws_str, "threshold": thr_i, "year": yr_i}
				)
			)
			_link_row(opp_name, "sect", opp_id, rest, -1, "status_warn")
	if not allies.is_empty():
		_UI.lbl(_into, _t("ui.sect.diplomacy_allies"), sub_fs, RosewoodTheme.semantic_good_paper(), false, &"HeadingLabel")
		for raw_a in allies:
			if not (raw_a is Dictionary):
				continue
			var a: Dictionary = raw_a as Dictionary
			var att_s: String = "%+d" % int(a.get("attitude", 0))
			_link_row(
				str(a.get("name", a.get("id", ""))),
				"sect",
				str(a.get("id", "")),
				_t("ui.sect.diplomacy_attitude", {"att": att_s}),
				-1,
				"sym_check_ok"
			)
	if not truces.is_empty():
		_UI.lbl(_into, _t("ui.sect.diplomacy_truces"), sub_fs, Color(Illustrated.INK, 0.85), false, &"HeadingLabel")
		for raw_tr in truces:
			if not (raw_tr is Dictionary):
				continue
			var tr: Dictionary = raw_tr as Dictionary
			var sl: int = maxi(0, int(tr.get("seasons_left", 0)))
			var yl: int = int(tr.get("years_left", 0))
			var tr_rest: String = (
				_t("ui.sect.diplomacy_truce_years", {"years": yl, "seasons": sl})
				if (sl >= 4 and yl > 0)
				else _t("ui.sect.diplomacy_truce_seasons", {"seasons": sl})
			)
			_link_row(
				str(tr.get("name", tr.get("id", ""))),
				"sect",
				str(tr.get("id", "")),
				tr_rest,
				-1,
				"sym_scroll"
			)
	if not rivals.is_empty():
		_UI.lbl(_into, _t("ui.sect.diplomacy_rivals"), sub_fs, Color("#7A331C"), false, &"HeadingLabel")
		for raw_r in rivals:
			if not (raw_r is Dictionary):
				continue
			var rv: Dictionary = raw_r as Dictionary
			var att_s: String = "%+d" % int(rv.get("attitude", 0))
			_link_row(
				str(rv.get("name", rv.get("id", ""))),
				"sect",
				str(rv.get("id", "")),
				_t("ui.sect.diplomacy_attitude", {"att": att_s}),
				-1,
				"sym_karma"
			)
	if not actions.is_empty():
		_build_diplomacy_actions(actions)


func _diplomacy_reason_text(reason: String, rparams: Dictionary) -> String:
	match reason:
		"rank_required":
			return _t("ui.sect.diplomacy.reason_rank", {"rank": str(rparams.get("rank", ""))})
		"cooldown":
			return _t("ui.sect.diplomacy.reason_cooldown", {"seasons": int(rparams.get("seasons", 0))})
		"insufficient_contribution":
			return _t(
				"ui.sect.diplomacy.reason_contrib",
				{"need": int(rparams.get("need", 0)), "have": int(rparams.get("have", 0))}
			)
		"insufficient_stones":
			return _t(
				"ui.sect.diplomacy.reason_stones",
				{
					"need": HudReadouts.stones_text(float(rparams.get("need", 0))),
					"have": HudReadouts.stones_text(float(rparams.get("have", 0))),
				}
			)
		"truce_rejected_score":
			return _t("ui.sect.diplomacy.reason_truce_score", {"score": "%+d" % int(rparams.get("warscore", 0))})
		"hostile_standing":
			return _t("ui.sect.diplomacy.reason_hostile")
		_:
			return _t("ui.centre.unavailable")


func _build_diplomacy_actions(actions: Array) -> void:
	var box := _UI.panel_vbox(
		_into,
		Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 5.0 if compact else 6.0, 2),
		4 if compact else 6,
		"SectDiplomacyActions"
	)
	var hdr_row := _UI.hbox(box, 5)
	var htex: Texture2D = UiSymbols.tex("sym_scroll")
	if htex != null:
		var hic: TextureRect = _UI.tex_rect(hdr_row, htex, Vector2(14 if compact else 16, 14 if compact else 16))
		hic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.wlbl(
		hdr_row,
		_t("ui.sect.diplomacy.actions_heading"),
		13 if compact else 14,
		Illustrated.INK,
		&"HeadingLabel",
		"",
		true
	)
	var body_fs: int = 12 if compact else 13
	for raw_act in actions:
		if not (raw_act is Dictionary):
			continue
		var act: Dictionary = raw_act as Dictionary
		var aid: String = str(act.get("id", ""))
		var tid: String = str(act.get("target_sect_id", ""))
		var tname: String = str(act.get("target_sect_name", tid))
		var extra: Dictionary = Dictionary(act.get("extra", {}))
		var contrib_cost: int = int(act.get("contribution_cost", 0))
		var stone_cost: int = int(act.get("stone_cost", 0))
		var stones_s: String = HudReadouts.stones_text(float(stone_cost))
		var act_ok: bool = bool(act.get("ok", false))
		var why: String = (
			"" if act_ok else _diplomacy_reason_text(str(act.get("reason", "")), Dictionary(act.get("reason_params", {})))
		)
		var icon_id: String = "sym_scroll"
		var title_s: String = ""
		var desc_s: String = ""
		var btn_s: String = ""
		var confirm_s: String = ""
		match aid:
			"rally_war_banner":
				icon_id = "status_warn"
				title_s = _t("ui.sect.diplomacy.action_rally", {"sect": tname})
				desc_s = _t(
					"ui.sect.diplomacy.desc_rally",
					{
						"shift": int(extra.get("warscore_shift", 6)),
						"contrib": int(extra.get("contribution_gain", 120)),
						"stones": stones_s,
					}
				)
				btn_s = _t("ui.sect.diplomacy.btn_rally")
				confirm_s = _t(
					"ui.sect.diplomacy.confirm_rally",
					{
						"sect": tname,
						"stones": stones_s,
						"shift": int(extra.get("warscore_shift", 6)),
						"contrib": int(extra.get("contribution_gain", 120)),
					}
				)
			"propose_truce":
				icon_id = "sym_scroll"
				title_s = _t("ui.sect.diplomacy.action_truce", {"sect": tname})
				desc_s = _t(
					"ui.sect.diplomacy.desc_truce",
					{
						"seasons": int(extra.get("truce_seasons", 15)),
						"contrib": contrib_cost,
						"stones": stones_s,
					}
				)
				btn_s = _t("ui.sect.diplomacy.btn_truce")
				confirm_s = _t(
					"ui.sect.diplomacy.confirm_truce",
					{
						"sect": tname,
						"seasons": int(extra.get("truce_seasons", 15)),
						"contrib": contrib_cost,
						"stones": stones_s,
					}
				)
			"send_pact_envoy":
				icon_id = "sym_check_ok"
				title_s = _t("ui.sect.diplomacy.action_envoy", {"sect": tname})
				desc_s = _t(
					"ui.sect.diplomacy.desc_envoy",
					{
						"gain": int(extra.get("attitude_gain", 12)),
						"att": "%+d" % int(extra.get("attitude", 0)),
						"line": int(extra.get("pact_line", 40)),
						"contrib": contrib_cost,
						"stones": stones_s,
					}
				)
				btn_s = _t("ui.sect.diplomacy.btn_envoy")
				confirm_s = _t(
					"ui.sect.diplomacy.confirm_envoy",
					{
						"sect": tname,
						"contrib": contrib_cost,
						"stones": stones_s,
						"gain": int(extra.get("attitude_gain", 12)),
					}
				)
			_:
				continue
		var arm_key: String = "diplo:%s:%s" % [aid, tid]
		var card := _UI.vbox(box, 2, "DiploCard_%s_%s" % [aid, tid])
		var trow := _UI.hbox(card, 5)
		var itex: Texture2D = UiSymbols.tex(icon_id)
		if itex != null:
			var ic: TextureRect = _UI.tex_rect(trow, itex, Vector2(14 if compact else 15, 14 if compact else 15))
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_UI.wlbl(trow, title_s, body_fs, Illustrated.INK, &"RowLabel", "", true)
		_UI.wlbl(card, desc_s, 11 if compact else 12, Color(Illustrated.INK, 0.8), &"", "", true)
		if _armed == arm_key and not locked:
			var cbox := _UI.vbox(card, 3, "ConfirmDiplo_%s_%s" % [aid, tid])
			_UI.wlbl(cbox, confirm_s, body_fs, Illustrated.INK, &"", "", true)
			var crow := _UI.hbox(cbox, 6)
			var ok_b := _UI.btn(
				crow,
				_t("ui.dao_do.confirm"),
				_confirm.bind("sect_diplomacy_action", [{"action": aid, "target_sect_id": tid}]),
				"ConfirmDiploBtn_%s_%s" % [aid, tid],
				&"CommitButton"
			)
			_set_btn_icon(ok_b, icon_id, 14)
			var ca_b := _UI.btn(crow, _t("ui.dao_do.cancel"), cancel_inline, "CancelDiploBtn_%s_%s" % [aid, tid])
			focus_later(ca_b)
		else:
			var brow := _UI.hbox(card, 6)
			var act_b := _arm_button(btn_s, arm_key, brow, why)
			act_b.name = "DiploAction_%s_%s" % [aid, tid]
			act_b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			_set_btn_icon(act_b, icon_id, 14)
			if act_ok and not locked:
				act_b.theme_type_variation = &"CommitButton"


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
			{
				"kind": "beast_egg",
				"name": _t("ui.map.starter_spirit_beast_egg_t0"),
				"price_lt": price_lt,
				"summary": _t("ui.map.tier_0_spirit_beast_egg_hatch_in_inventory_1")
			},
			{
				"kind": "insect_brood",
				"name": _t("ui.map.starter_spirit_insect_brood_t0"),
				"price_lt": price_lt,
				"summary": _t("ui.map.tier_0_spirit_insect_brood_hatch_in_inventor")
			},
		]
	var col := _UI.panel_vbox(
		_into, Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 6.0, 2), 4, "SectBeastHall"
	)
	var hdr_row := _UI.hbox(col, 6)
	var bh_tex: Texture2D = UiSymbols.tex("win_beasts")
	if bh_tex != null:
		var bh_ic: TextureRect = _UI.tex_rect(hdr_row, bh_tex, Vector2(18, 18))
		bh_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bh_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hdr := _UI.lbl(
		hdr_row, _t("ui.sect.sect_beast_hall_ngu_thu_uong_0_seasons_1_sta"), 14 if compact else 0, null, true, &"HeadingLabel", "", true
	)
	hdr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if already_bought:
		var done_row := _UI.hbox(col, 5)
		var ok_t: Texture2D = UiSymbols.tex("sym_check_ok")
		if ok_t != null:
			var oic: TextureRect = _UI.tex_rect(done_row, ok_t, Vector2(15, 15))
			oic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			oic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_UI.wlbl(done_row, "✓ " + _t("ui.sect.already_claimed_this_sect_s_starter_companio"), 0, RosewoodTheme.semantic_good_paper(), &"", "BeastHallUsed", true)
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
		var orow := _UI.hbox(col, 6, "BeastHallOffer_" + okind)
		var otex: Texture2D = UiSymbols.tex("sym_insect" if okind == "insect_brood" else "win_beasts")
		if otex != null:
			var oic: TextureRect = _UI.tex_rect(orow, otex, Vector2(16, 16))
			oic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			oic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var offer_raw: String = "%s · %s linh thạch (0 seasons)" % [oname, HudReadouts.stones_text(float(oprice))]
		var olbl: RichTextLabel = _UI.rtxt(
			orow, UiSymbols.auto_decorate_line(offer_raw, 14, true), 14, Illustrated.INK, true, "", true
		)
		olbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if str(o.get("summary", "")) != "":
			olbl.mouse_filter = Control.MOUSE_FILTER_STOP
			TooltipLayer.set_tip(
				olbl,
				{
					"title": oname,
					"fact": "%s LT · 0 seasons" % HudReadouts.stones_text(float(oprice)),
					"summary": str(o.get("summary", ""))
				}
			)
		if _armed == arm_key and not locked:
			var cbox := _UI.vbox(col, -1, "ConfirmBeastHall_" + okind)
			_UI.wlbl(
				cbox,
				_t(
					"ui.sect.buy_from_for_linh_thach_0_seasons_limit_1_pe",
					{"p0": oname, "p1": str(sc.get("name", "")), "p2": HudReadouts.stones_text(float(oprice))}
				)
			)
			var cr := _UI.hbox(cbox, 6)
			var conf_b := _UI.btn(
				cr,
				_t("ui.sect.buy_lt", {"p0": HudReadouts.stones_text(float(oprice))}),
				_confirm.bind("buy_sect_starter_companion", [sect_id, okind]),
				"Confirm",
				&"CommitButton"
			)
			_set_btn_icon(conf_b, "lt", 14)
			var ca_b := _UI.btn(cr, _t("ui.dao_do.cancel"), cancel_inline, "Cancel")
			focus_later(ca_b)
		else:
			var buy_b := _arm_button(_t("ui.sect.buy"), arm_key, orow, why)
			buy_b.name = "BuyBeastHall_" + okind
			_set_btn_icon(buy_b, "lt", 14)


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
	var wrap := _UI.vbox(_into, 4, "SectTalismanHall")
	var trow := _UI.hbox(wrap, 6)
	var ttex: Texture2D = UiSymbols.tex("sym_talisman")
	if ttex != null:
		var tic: TextureRect = _UI.tex_rect(trow, ttex, Vector2(16, 16))
		tic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t_raw: String = _t("ui.sect.sect_talisman_hall_level_draw_success_at_sec", {"p0": hall_lv, "p1": hall_lv * 3})
	_UI.rtxt(trow, UiSymbols.auto_decorate_line(t_raw, 14, true), 14, Illustrated.INK, true, "", true)
	var open_ts := _UI.btn(
		wrap,
		_t("ui.abode.open_talisman_workshop"),
		func(): open_requested.emit("talismans", "tab:0|return:map", ""),
		"OpenTalismanWorkshop_sect_hall",
		&"TextButton",
		Vector2.ZERO,
		{
			"title": _t("ui.abode.talisman_workshop"),
			"summary": _t("ui.sect.open_the_talisman_workshop_tab_1_using_this")
		}
	)
	_set_btn_icon(open_ts, "sym_talisman", 15)
	_UI.ctl(
		open_ts, {"sfh": Control.SIZE_SHRINK_BEGIN, "a11y": _t("ui.sect.open_talisman_workshop_from_sect_talisman_ha")}
	)


func _build_leave() -> void:
	_sec("leave", _t("ui.sect.leaving"), "status_warn")
	var lp: Dictionary = view.get("leave_preview", {})
	_ln(_t("ui.sect.either_way_you_leave_your_rank_your_standing"))
	if _armed == "leave" and not locked:
		_confirm_row(
			_t("ui.sect.leave_on_good_terms_you_lose_your_rank_the_s", {"p0": int(lp.get("standing_now", 0))}),
			"leave_sect",
			[false],
			"status_warn"
		)
	elif _armed == "desert" and not locked:
		_confirm_row(
			_t(
				"ui.sect.desert_the_sect_s_standing_with_you_falls_fr",
				{
					"p0": int(lp.get("standing_now", 0)),
					"p1": int(lp.get("desert_standing", 0)),
					"p2":
					(
						(" " + _t("ui.sect.and_it_will_treat_you_as_hostile"))
						if bool(lp.get("desert_hostile", false))
						else ""
					)
				}
			),
			"leave_sect",
			[true],
			"status_warn"
		)
	else:
		var row := _UI.hbox(_into)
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
		var wrap := _UI.hbox(parent, 6, "LockedActionRow")
		wrap.add_child(b)
		var badge: PanelContainer = lock_badge(tip)
		wrap.add_child(badge)
		b.set_meta(&"lock_badge", badge)
	else:
		parent.add_child(b)
	return b


func _arm(what: String) -> void:
	_armed = what
	_rebuild()


func _confirm_row(text: String, action: String, args: Array, icon_id: String = "") -> void:
	var arow := _UI.hbox(_into, 6)
	if icon_id != "":
		var itex: Texture2D = UiSymbols.tex(icon_id)
		if itex != null:
			var ic: TextureRect = _UI.tex_rect(arow, itex, Vector2(16, 16))
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ask := _UI.wlbl(arow, "  " + text, 0, null, &"", "", true)
	ask.accessibility_name = text + " " + _t("ui.abode.confirm_or_cancel")
	var row := _UI.hbox(_into)
	_UI.btn(row, _t("ui.dao_do.confirm"), _confirm.bind(action, args), "Confirm", &"CommitButton")
	var cancel := _UI.btn(row, "", cancel_inline, "Cancel")
	cancel.text = _t("ui.dao_do.cancel")
	focus_later(cancel)


func _confirm(action: String, args: Array) -> void:
	_armed = ""
	action_requested.emit(action, args)


# A great sect's card on the loose view: horizontal split card (framed seat painting on the left, name, path/craft/size,
# seat/region, and Visit button on the right) so all 7 Great Sects fit cleanly at 1080p and full cards sit above the fold
# at 720p without slicing through hero art.
func _great_card(g: Dictionary) -> PanelContainer:
	var card := _UI.panel(
		null, Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 6.0, 2), "Great_" + str(g.id), true
	)
	var hrow := _UI.hbox(card, 10)
	var art_size := Vector2(140, 86) if compact else Vector2(156, 100)
	var art: PanelContainer = Illustrated.framed(
		PortraitPicker.place_painting(int(g.get("seat_art", -1))), art_size, str(g.get("seat", ""))
	)
	art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hrow.add_child(art)
	var col := _UI.vbox(hrow, 2, "", true)
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var nm := _UI.link(null, str(g.name) + ((" " + str(g.name_han)) if str(g.get("name_han", "")) != "" else ""))
	LinkStyle.apply(nm, "person", "neutral", "paper")
	nm.add_theme_font_size_override("font_size", 18)
	var gid: String = str(g.id)
	nm.pressed.connect(func(): open_requested.emit("sect", gid, ""))
	col.add_child(nm)
	_UI.wlbl(
		col,
		" · ".join(
			[str(g.get("alignment", "")), str(g.get("specialty_name", "")), _t("ui.sect.members_2", {"p0": int(g.get("members", 0))})].filter(
				func(x): return str(x) != "" and str(x) != _t("ui.sect.members_2", {"p0": 0})
			)
		),
		0,
		null,
		&"RowLabel"
	)
	_UI.wlbl(
		col,
		" · ".join(
			[_t("ui.sect.seat", {"p0": str(g.seat)}) if str(g.get("seat", "")) != "" else "", str(g.get("region", ""))].filter(
				func(x): return str(x) != ""
			)
		),
		0,
		Color(Illustrated.INK, 0.85),
		&"RowLabel"
	)
	var b := _UI.btn(null, "", Callable(), "Visit_" + gid)
	if bool(g.get("here", false)):
		b.text = _t("ui.sect.you_are_at_its_seat")
		b.disabled = true
		_set_btn_icon(b, "win_places", 14)
		TooltipLayer.set_tip(
			b,
			{"title": _t("ui.sect.visit_the_seat"), "summary": _t("ui.sect.you_are_here_open_the_sect_to_ask_to_join")}
		)
	else:
		b.text = _t("ui.sect.visit_the_seat_2")
		_set_btn_icon(b, "sym_travel", 14)
		var seat_id: String = str(g.get("seat_id", ""))
		b.disabled = locked or seat_id == ""
		TooltipLayer.set_tip(
			b,
			{
				"title": _t("ui.sect.visit_the_seat"),
				"summary":
				(
					_t("ui.window.locked_event_waits")
					if locked
					else _t("ui.sect.choose_travel_to_as_this_season_s_focus", {"p0": str(g.seat)})
				)
			}
		)
		b.pressed.connect(func(): action_requested.emit("travel_place", [seat_id]))
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(b)
	return card


# Standing (−100 to 100) as a meter under its row: the bar from the centre, red below 0, green above, the number in it.
func _standing_meter(st: float, parent: Control) -> void:
	var r := _UI.hbox(null, 6)
	var neg: ProgressBar = Illustrated.gauge(clampf(-st / 100.0, 0.0, 1.0), RosewoodTheme.semantic_bad_bar(), 10.0)
	neg.fill_mode = ProgressBar.FILL_END_TO_BEGIN
	neg.custom_minimum_size = Vector2(90, 10)
	var pos: ProgressBar = Illustrated.gauge(clampf(st / 100.0, 0.0, 1.0), RosewoodTheme.semantic_good_bar(), 10.0)
	pos.custom_minimum_size = Vector2(90, 10)
	for g in [neg, pos]:
		g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(g)
	_UI.lbl(r, _t("ui.sect.standing_2", {"p0": "%+d" % (int(st))}), 0, null, false, &"RowLabel")
	r.accessibility_name = _t("ui.sect.standing_of_100_to_100", {"p0": int(st)})
	parent.add_child(r)


# The sect's formation teaching (Formations rule 8; sects_teaching.json): each formation as its shape, name, grade,
# the rank it needs and its contribution, and Learn (armed: the confirm names the price).
func _build_teaching(v: Dictionary) -> void:
	_sec("teaching", _t("ui.sect.formations_taught_tran_o"), "sym_formation")
	_ln(_t("ui.sect.learned_formations_appear_in_your_combat_tab"))
	var grid: GridContainer = Illustrated.grid(_into, 1 if compact else 2, 8)
	grid.name = "Teaching"
	for t in Array(v.teaching):
		var card := _UI.panel(
			null, Illustrated.box(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 6.0, 2), "Teach_" + str(t.id), true
		)
		var row := _UI.hbox(card, 8)
		var th := FormationBoard.new()
		th.thumb = true
		th.custom_minimum_size = Vector2(64, 64)
		th.dim = 1.0 if bool(t.ok) or bool(t.known) else 0.55
		th.show_view(t.view)
		var thb := _UI.panel(row, Illustrated.box(Color("#1B120C"), Illustrated.BRASS_DIM, 1, 2.0, 3))
		thb.add_child(th)
		var col := _UI.vbox(row, -1, "", true)
		_UI.wlbl(col, "%s · %s" % [str(t.name), str(t.name_vi)])
		var req_raw: String = _t(
			"ui.sect.grade_and_above_contribution", {"p0": int(t.grade), "p1": str(t.rank_name), "p2": int(t.cost)}
		)
		_UI.rtxt(col, UiSymbols.auto_decorate_line(req_raw, 14, true), 14, Illustrated.INK, true, "", true)
		var tid: String = str(t.id)
		if bool(t.known):
			var krow := _UI.hbox(col, 4)
			var ok_t: Texture2D = UiSymbols.tex("sym_check_ok")
			if ok_t != null:
				var kic: TextureRect = _UI.tex_rect(krow, ok_t, Vector2(14, 14))
				kic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				kic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_UI.lbl(krow, "✓ " + _t("ui.char.known"), 0, RosewoodTheme.semantic_good_paper())
		elif _armed == "teach:" + tid and not locked:
			var rr := _UI.hbox(col)
			var ok := _UI.btn(
				rr,
				_t("ui.sect.learn_for_contribution", {"p0": int(t.cost)}),
				Callable(),
				"ConfirmLearn",
				&"CommitButton"
			)
			_set_btn_icon(ok, "sect", 14)
			ok.pressed.connect(
				func():
					_armed = ""
					action_requested.emit("learn_sect_diagram", [tid])
			)
			var no := _UI.btn(rr, _t("ui.dao_do.cancel"))
			no.pressed.connect(
				func():
					_armed = ""
					show_view(view, "teaching", locked)
			)
		else:
			var b := _UI.btn(
				col,
				_t("ui.sect.learn"),
				Callable(),
				"Learn_" + tid,
				&"",
				Vector2.ZERO,
				{
					"title": str(t.name),
					"fact": str(t.reason) if not bool(t.ok) else _t("ui.sect.contribution", {"p0": int(t.cost)}),
					"summary": str(t.idea)
				},
				locked or not bool(t.ok)
			)
			_set_btn_icon(b, "sym_formation", 14)
			b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			b.pressed.connect(
				func():
					_armed = "teach:" + tid
					show_view(view, "teaching", locked)
			)
		TooltipLayer.set_tip(card, {"title": "%s · %s" % [str(t.name), str(t.name_vi)], "summary": str(t.idea)})
		grid.add_child(card)


func _link_row(
	text: String, target: String, id: String, rest: String, realm_index: int = -1, lead_icon_id: String = ""
) -> void:
	var r := _UI.hbox(_into, 5)
	if lead_icon_id != "":
		var ltex: Texture2D = UiSymbols.tex(lead_icon_id)
		if ltex != null:
			var lic: TextureRect = _UI.tex_rect(r, ltex, Vector2(14 if compact else 15, 14 if compact else 15))
			lic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			lic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _UI.link(null, text)
	# on parchment a sect link uses the ink person style (the sect style's own colours are for the map, art bible 7.14)
	LinkStyle.apply(l, "person", "neutral", "paper")  # ink links on parchment (the place style is for the map)
	if compact:
		l.add_theme_font_size_override("font_size", 13)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.pressed.connect(func(): open_requested.emit(target, id, ""))
	r.add_child(l)
	if realm_index >= 0 and rest != "":
		var crest: Control = Illustrated.realm_crest(realm_index, 20.0 if compact else 28.0, true)
		crest.name = "HeadRealmCrest"
		r.add_child(crest)
	if rest != "":
		var x := _UI.lbl(null, (" " if realm_index >= 0 else "  ") + rest)
		if compact:
			x.add_theme_font_size_override("font_size", 13)
		x.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		x.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		x.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(x)
