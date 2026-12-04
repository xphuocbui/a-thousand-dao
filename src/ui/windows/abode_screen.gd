class_name AbodeScreen
extends GameWindow
## The abode screen (design/ux/abode-screen.md; cave-abode.md UI Requirements): the home's grade, slots, upkeep or rent,
## the next grade and Raise, each work's level, effective level, gain and state with Raise / Sleep / Wake, the clamp
## lines, the home-work catalogue with Build; with no home, residences to rent here and a claimable abode. Shown in a
## [FullScreenHost] (it replaces the map; Z1 stays). Built from [method GameQuery.abode]; commands through
## [signal GameWindow.action_requested] (raise_abode, build_work, formation_build, abode_sleep, take_residence,
## claim_abode).

const ELEMENTS := [["kim", "Kim 金"], ["moc", "Mộc 木"], ["thuy", "Thủy 水"], ["hoa", "Hỏa 火"], ["tho", "Thổ 土"]]
const DISABLED_BTN_BG := Color("#CFC09A")
const DISABLED_BTN_BORDER := Color("#7A5C38")
const DISABLED_BTN_TEXT := Color("#4A3A2A")   # >= 5.9:1 muted sepia ink on recessed parchment (never faint tan-on-tan)
const COMPACT_LAYOUT_H := 760.0
const HERO_HEIGHT_FULL := 180.0
const HERO_HEIGHT_COMPACT := 92.0

## Emitted when the user presses [Retry] on a `{ok: false}` Monument query error banner.
signal monument_retry_requested()

## Optional layout height override (<= 0 reads the viewport height); used by tests and layout callers.
var layout_h: float = 0.0
## Optional pure-peek callback `(plot_index: int, herb_or_item_id: String) -> Dictionary` wired by MapScreen
## to `Advisor.evaluate_manual_sow()` (ADR-0006: zero session coupling inside AbodeScreen).
var manual_sow_evaluator: Callable = Callable()
## Optional retry callback invoked when pressing [Retry] on a failed Monument query.
var monument_retry_callback: Callable = Callable()
var _armed: Dictionary = {}     # {action, args, text, key, return_key}
var _element_for: String = ""   # the share work whose element chooser is open ("" when none)
var _monument_picker_open: bool = true   # Inline chooser visibility for Unlocked Empty Monument slot
var _monument_pledge_open: bool = true   # Inline pledge stepper visibility for Active Funding Monument
var _monument_pledge_amount: int = 0
var _manual_sow_result: Dictionary = {}  # latest evaluate_manual_sow() result for interactive pre-sow check
var _manual_sow_plot: int = 0
var _manual_sow_target: String = ""
var _jump_buttons: Dictionary = {}       # section key -> Button in A1b SectionJumpBar
var _trigger_btns: Dictionary = {}       # return_key -> Control


## True when compact mode is active or the viewport height is at or below [constant COMPACT_LAYOUT_H] (e.g. 1280x720).
func is_compact_height() -> bool:
	if compact:
		return true
	var vh: float = layout_h
	if vh <= 0.0 and is_inside_tree():
		vh = get_viewport_rect().size.y
	return vh > 0.0 and vh <= COMPACT_LAYOUT_H


## Window kind identifier for FullScreenHost routing (`"abode"`).
func kind() -> String:
	return "abode"


## Refreshes localized abode headers, works, and monument labels in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	if not view.is_empty():
		var y: int = scroll.scroll_vertical
		super.refresh_locale()
		scroll.scroll_vertical = y
	else:
		super.refresh_locale()


## Localized title for the Cave Abode screen (appending the home place name when claimed).
func window_title(v: Dictionary) -> String:
	return _t("ui.abode.abode") + ((": " + str(v.home_place.name)) if bool(v.get("has_home", false)) else "")


## The armed confirm's action ("" when none), for tests.
func armed() -> String:
	return str(_armed.get("action", ""))


## Runs the AbodeScreen EscRouter unwind stack (UX R5):
## 1. Focused pledge SpinBox / active IME blur (InputGuards.is_text_input_active).
## 2. Top TooltipLayer level (when [param tooltip_layer] is supplied).
## 4a. Disarm armed Confirm in place (leaving open Inline chooser/stepper expanded).
## 4b. Collapse open Inline chooser (element chooser, Monument picker, or pledge stepper).
## 5. Return false so FullScreenHost emits back_requested.
func handle_escape(tooltip_layer: TooltipLayer = null) -> bool:
	var vp: Viewport = get_viewport()
	if InputGuards.is_text_input_active(vp):
		return InputGuards.cancel_text_input(vp)
	if tooltip_layer != null and tooltip_layer.is_open():
		tooltip_layer.close_top()
		return true
	return cancel_inline()


## Disarms any open confirmation in place without collapsing inline choosers or steppers.
func cancel_inline() -> bool:
	# 4a: Disarm armed Confirm in place WITHOUT collapsing an open Inline chooser / stepper.
	if not _armed.is_empty():
		var ret_key: String = str(_armed.get("return_key", ""))
		_armed = {}
		_rebuild()
		_focus_trigger(ret_key)
		return true
	# 4b: Collapse open Inline chooser (element chooser, pledge stepper, or eligible Monument picker).
	if _element_for != "":
		_element_for = ""
		_rebuild()
		return true
	if _monument_pledge_open and _has_funding_monument():
		_monument_pledge_open = false
		_rebuild()
		_focus_trigger("monument_pledge_toggle")
		return true
	if _monument_picker_open and _has_unlocked_empty_monument():
		_monument_picker_open = false
		_rebuild()
		_focus_trigger("monument_picker_toggle")
		return true
	return false


func _focus_trigger(ret_key: String) -> void:
	if ret_key == "" or not _trigger_btns.has(ret_key):
		return
	var c: Control = _trigger_btns[ret_key] as Control
	if is_instance_valid(c):
		focus_later(c)


func _has_funding_monument() -> bool:
	var gp: Dictionary = Dictionary(view.get("great_project", {}))
	var rec_v: Variant = gp.get("record", null)
	if not (rec_v is Dictionary):
		return false
	var rec: Dictionary = rec_v as Dictionary
	return str(rec.get("work_phase", "")) == "funding" and int(rec.get("rem_lt", 0)) > 0


func _has_unlocked_empty_monument() -> bool:
	var gp: Dictionary = Dictionary(view.get("great_project", {}))
	if not bool(gp.get("ok", false)) or not bool(gp.get("unlocked", false)):
		return false
	var rec_v: Variant = gp.get("record", null)
	var has_rec: bool = (rec_v is Dictionary) and not (rec_v as Dictionary).is_empty() and (str((rec_v as Dictionary).get("kind", "")) != "" or str((rec_v as Dictionary).get("work_phase", "idle")) != "idle")
	return not has_rec and not Array(gp.get("candidate_kinds", [])).is_empty()


## Clears cross-session abode confirm, chooser, pledge, and manual-sow state on Load / New Game.
func reset_session() -> void:
	_armed.clear()
	_element_for = ""
	_monument_picker_open = true
	_monument_pledge_open = true
	_monument_pledge_amount = 0
	_manual_sow_result.clear()
	_manual_sow_plot = 0
	_manual_sow_target = ""
	_jump_buttons.clear()
	_trigger_btns.clear()
	_g = null
	_into = null
	_col = null
	super.reset_session()


## Highlights the matching section jump button and scrolls to [param key].
func jump_to(key: String) -> void:
	for k in _jump_buttons:
		var b: Button = _jump_buttons[k] as Button
		if is_instance_valid(b):
			b.button_pressed = str(k) == key
	super.jump_to(key)


var _g: VBoxContainer = null       # the wood ground of this build
var _into: Control = null          # the inset the builders write into


func _sec(key: String, title: String) -> void:
	_into = section_in(_col if _col != null else _g, key, title)
	if _into.get_parent() is Control:
		(_into.get_parent() as Control).name = "Section_" + key
	if is_compact_height():
		_into.add_theme_constant_override("separation", 3)
		if _into.get_parent() is PanelContainer:
			var sb := Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 7.0, 2)
			sb.content_margin_top = 5.0
			sb.content_margin_bottom = 5.0
			(_into.get_parent() as PanelContainer).add_theme_stylebox_override("panel", sb)


var _col: VBoxContainer = null     # the column the sections go into (two columns when wide)


## Two columns on a full screen (weak-point review 2026-11-24: "a narrow column hiding the whole map"): your home and
## clamps on the left; works on the right. When works are empty or few (<= 1, e.g. a starting room), Build a work moves
## under Works in the right column so both columns balance vertically and all Build cards stay unclipped at 1080p.
func column_width() -> int:
	return 900 if compact else 1440


func _columns(build_in_right: bool = false) -> Array:
	if compact:
		return [_g, _g]
	var compact_h: bool = is_compact_height()
	var cols := HBoxContainer.new()
	cols.name = "Columns"
	cols.add_theme_constant_override("separation", 10 if compact_h else 12)
	_g.add_child(cols)
	var out: Array = []
	for i in 2:
		var c := VBoxContainer.new()
		c.name = "LeftCol" if i == 0 else "RightCol"
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_stretch_ratio = (1.0 if i == 0 else 1.15) if build_in_right else (1.15 if i == 0 else 1.0)
		c.add_theme_constant_override("separation", 6 if compact_h else 8)
		cols.add_child(c)
		out.append(c)
	return out


func _ln(text: String) -> Label:
	return line(text, _into if _into != null else body)


func _rw(label: String, value: String, tip: Variant = null) -> HBoxContainer:
	return row(label, value, tip, _into)


func _rebuild() -> void:
	var y: int = scroll.scroll_vertical
	super.show_view(view, "", locked)
	scroll.set_deferred("scroll_vertical", y)


func _away_reason() -> String:
	if locked:
		return _t("ui.window.locked_event_waits")
	if bool(view.get("has_home", false)) and not bool(view.get("here", false)):
		return _t("ui.abode.you_are_away_travel_home_to_change_it")
	return ""


func _build() -> void:
	_jump_buttons.clear()
	_trigger_btns.clear()
	var v: Dictionary = view
	var compact_h: bool = is_compact_height()
	add_theme_constant_override("separation", 3 if compact_h else 6)
	header.add_theme_constant_override("separation", 2 if compact_h else 4)
	var head := Label.new()
	head.theme_type_variation = &"HeadingLabel"
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.add_child(head)
	_g = Illustrated.ground(body, 5 if compact_h else 8)
	if compact_h and _g.get_parent() is PanelContainer:
		var gsb := Illustrated.recess(Illustrated.GROUND, Illustrated.SEPIA, 1, 6.0, 2)
		gsb.content_margin_top = 4.0
		gsb.content_margin_bottom = 4.0
		(_g.get_parent() as PanelContainer).add_theme_stylebox_override("panel", gsb)
	_into = _g
	_col = null
	if not bool(v.get("has_home", false)):
		head.text = _t("ui.abode.you_have_no_home_yet")
		_build_no_home(v)
		return
	var ab: bool = str(v.get("kind", "")) == "abode"
	head.text = "%s · %s" % [str(v.home_place.name), _t("ui.abode.cave_abode_ong_phu") if ab else (_t("ui.abode.starting_room") if bool(v.get("origin", false)) else _t("ui.abode.residence"))]
	head.visible = false   # the banner carries the name and kind
	var line1 := Label.new()
	var cost_txt: String = ""
	if ab:
		cost_txt = " · " + _t("ui.abode.upkeep_linh_thach_a_season", {"p0": HudReadouts.stones_text(float(v.upkeep))})
	elif int(v.get("rent_paid", 0)) > 0:
		cost_txt = " · " + _t("ui.abode.rent_linh_thach_a_season", {"p0": HudReadouts.stones_text(float(v.rent_paid))})
	line1.text = _t("ui.abode.grade_of_slots", {"p0": int(v.grade), "p1": int(v.used), "p2": int(v.slots)}) + cost_txt + \
		((" · " + _t("ui.abode.raising_to_grade_next_season", {"p0": int(v.pending)})) if int(v.get("pending", 0)) > 0 else "")
	line1.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	TooltipLayer.set_tip(line1, {"title": _t("ui.abode.grade_and_slots"), "summary": _t("ui.abode.each_work_takes_one_slot_the_grade_sets_the")})
	header.add_child(line1)
	if int(v.get("unpaid", 0)) > 0:
		var u_msg: String = _t("ui.abode.upkeep_unpaid_for_season_s_upkept_works_may", {"p0": int(v.unpaid)}) if int(v.get("grade", 1)) <= 1 \
			else _t("ui.abode.upkeep_unpaid_for_season_s_the_abode_falls_a", {"p0": int(v.unpaid)})
		header.add_child(_warning_row(u_msg))
	if bool(v.get("here", false)):
		var where := Label.new()
		where.text = _t("ui.abode.you_are_here")
		where.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		header.add_child(where)
	else:
		var away_row := HBoxContainer.new()
		away_row.name = "AwayStatusRow"
		away_row.add_theme_constant_override("separation", 6)
		var away_msg: String = _t("ui.abode.you_are_away_at_changes_need_you_here", {"p0": str(v.get("at", ""))})
		away_row.add_child(lock_badge({"title": _t("ui.abode.away_from_home"), "summary": away_msg}, _loc()))
		var where := Label.new()
		where.text = away_msg
		where.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		where.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		away_row.add_child(where)
		header.add_child(away_row)
	var has_gp_section: bool = v.has("great_project")
	_build_hero(v, ab, has_gp_section)
	var works: Array = Array(v.get("works", []))
	var pp: Dictionary = Dictionary(v.get("plant_plan", {}))
	var has_pp: bool = not pp.is_empty() and (bool(pp.get("has_recipe", false)) or str(pp.get("recipe_id", "")) != "" or int(pp.get("n_plots", 0)) > 0)
	var build_in_right: bool = works.size() <= 1 and not has_pp and not has_gp_section
	var two: Array = _columns(build_in_right)
	_col = two[0]
	if has_pp:
		_build_plant_plan(v, pp)
	# Home
	_sec("home", _t("ui.outliner.home"))
	var nx: Dictionary = v.get("next", {})
	if not ab:
		_ln(_t("ui.abode.a_residence_s_grade_is_fixed_rent_or_buy_a_b"))
	elif nx.is_empty():
		_ln(_t("ui.abode.the_highest_grade"))
	else:
		_ln(_t("ui.abode.next_grade_d_s_linh_thach_d_slots_a_season_s", {"p0": int(nx.grade), "p1": HudReadouts.stones_text(float(nx.cost)), "p2": int(nx.slots), "p3": "" if bool(nx.realm_ok) else " (" + _t("ui.abode.needs_a_higher_realm") + ")"}))
		if str(_armed.get("action", "")) == "raise_abode":
			_confirm_rows()
		else:
			var why: String = _away_reason()
			if why == "" and not bool(nx.realm_ok):
				why = _t("ui.abode.needs_a_higher_realm")
			if why == "" and int(v.get("pending", 0)) > 0:
				why = _t("ui.abode.already_being_raised")
			_act(_t("ui.abode.raise_to_grade", {"p0": int(nx.grade)}), _into, why, {"action": "raise_abode", "args": [],
				"text": _t("ui.abode.raise_the_abode_to_grade_linh_thach_now_it_t", {"p0": int(nx.grade), "p1": HudReadouts.stones_text(float(nx.cost))})}).name = "RaiseGrade"
	var dens: Dictionary = v.get("density", {})
	var dl := _rw(_t("ui.abode.density_at_home"), num(float(dens.get("total", 0.0))) + ((" (" + _t("ui.abode.works_add", {"p0": num(float(dens.works))})+ ")") if float(dens.get("works", 0.0)) > 0.0 else ""),
		{"title": _t("ui.abode.density_at_home"), "fact": num(float(dens.get("total", 0.0))), "summary": _t("ui.abode.the_qi_density_you_cultivate_in_at_home_the"), "lines": Array(dens.get("lines", []))})
	dl.name = "Density"
	var leave := Button.new()
	leave.name = "Leave"
	leave.text = _t("ui.abode.leave_this_home")
	leave.disabled = true
	leave.accessibility_name = _t("ui.abode.leave_this_home_not_in_the_game_yet")
	TooltipLayer.set_tip(leave, {"title": _t("ui.abode.leave_this_home"), "summary": _t("ui.abode.not_in_the_game_yet_a_home_is_left_when_you")})
	leave.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_style_disabled_button(leave)
	_into.add_child(leave)
	# Works
	_col = two[1]   # the works sit in the right column
	_sec("works", _t("ui.abode.works", {"p0": works.size()}))
	if works.any(func(w): return bool(w.dormant)):
		_into.add_child(_warning_row(_t("ui.abode.a_slot_is_short_so_a_work_sleeps_choose_whic")))
	if works.is_empty():
		_ln(_t("ui.abode.none_yet_build_one_below"))
	for w in works:
		_work_row(w)
	# Clamps
	_col = two[0]
	_sec("clamps", _t("ui.abode.clamps"))
	var clamps: Array = Array(v.get("clamps", []))
	if clamps.is_empty():
		_ln(_t("ui.abode.none_no_cap_holds_a_gain_back"))
	for c in clamps:
		# the player reads the cap in plain language; the GDD formula it comes from goes to the tooltip
		var parsed: Dictionary = format_clamp_line(str(c))
		var cl := _ln("  " + str(parsed.text))
		if str(parsed.ref) != "":
			TooltipLayer.set_tip(cl, {"title": _t("ui.abode.a_cap_holds_this_gain_back"), "summary": _t("ui.abode.from_cave_abode_md", {"p0": str(parsed.ref)})})
	# Build a work: balances into the right column below Works when works are empty or few (<= 1)
	_col = two[1] if build_in_right else two[0]
	_sec("build", _t("ui.abode.build_a_work"))
	var cat: Array = Array(v.get("catalogue", []))
	if cat.is_empty():
		_ln(_t("ui.abode.every_home_work_is_built"))
	for c in cat:
		_catalogue_row(c)
	_col = two[0]
	if not Array(v.get("rent", [])).is_empty():
		_build_rent(v)
	if not (v.get("claim", {}) as Dictionary).is_empty():
		_build_claim(v)
	# Phase-2 Own-Ground Monument (Right column below Works; stacks to 1 col in compact <= 1500 px)
	if has_gp_section:
		_col = two[1]
		var gp_raw: Variant = v.get("great_project", {})
		_build_monument(v, gp_raw as Dictionary if gp_raw is Dictionary else {"ok": false, "error": "invalid_payload"})


# The banner: the home place's own painting (the place catalogue) with its name, then the grade, slots, upkeep and
# density as icon tiles (the illustrated windows, user 2026-11-24), plus the A1b Section Jump bar when Monument is active.
func _build_hero(v: Dictionary, ab: bool, has_gp_section: bool = false) -> void:
	var compact_h: bool = is_compact_height()
	var hp: Dictionary = v.get("home_place", {})
	var hero_h: float = HERO_HEIGHT_COMPACT if compact_h else HERO_HEIGHT_FULL
	var hero: PanelContainer = Illustrated.framed(PortraitPicker.place_painting(int(hp.get("art", -1))), Vector2(0, hero_h), str(hp.get("name", "")))
	hero.name = "Hero"
	hero.focus_mode = Control.FOCUS_NONE
	hero.accessibility_name = ""
	_g.add_child(hero)
	var plate := PanelContainer.new()
	var plate_sb: StyleBoxFlat = Illustrated.box(Color(0.06, 0.05, 0.04, 0.86), Illustrated.BRASS, 2, 10.0, 2)
	if compact_h:
		plate_sb.content_margin_left = 8.0
		plate_sb.content_margin_right = 8.0
		plate_sb.content_margin_top = 4.0
		plate_sb.content_margin_bottom = 4.0
	plate.add_theme_stylebox_override("panel", plate_sb)
	plate.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	plate.size_flags_vertical = Control.SIZE_SHRINK_END
	var nm := Label.new()
	nm.text = str(hp.get("name", "")) + "  ·  " + (_t("ui.abode.cave_abode_ong_phu") if ab else (_t("ui.abode.starting_room") if bool(v.get("origin", false)) else _t("ui.abode.residence")))
	nm.theme_type_variation = &"TitleLabel"
	nm.add_theme_color_override("font_color", Illustrated.BONE)
	if compact_h:
		nm.add_theme_font_size_override("font_size", 18)
	plate.add_child(nm)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 12 if compact_h else 18)
	pad.add_theme_constant_override("margin_bottom", 8 if compact_h else 14)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(plate)
	hero.add_child(pad)
	var tiles: GridContainer = Illustrated.grid(_g, 2 if compact else 4, 6 if compact_h else 8)
	tiles.name = "StatTiles"
	var grade_tile: PanelContainer = Illustrated.tile(Illustrated.tex("res://assets/icons/hud/res_sect.png"), _t("ui.abode.grade"), "%d" % int(v.get("grade", 1)), "", 0.0)
	grade_tile.name = "GradeTile"
	grade_tile.accessibility_name = "%s %d" % [_t("ui.abode.grade"), int(v.get("grade", 1))]
	TooltipLayer.set_tip(grade_tile, {"title": _t("ui.abode.grade"), "fact": "%d" % int(v.get("grade", 1)), "summary": _t("ui.abode.each_work_takes_one_slot_the_grade_sets_the")})
	tiles.add_child(grade_tile)
	var slots_tile: PanelContainer = Illustrated.tile(null, _t("ui.abode.slots"), "%d / %d" % [int(v.get("used", 0)), int(v.get("slots", 0))], "", 0.0)
	slots_tile.name = "SlotsTile"
	slots_tile.accessibility_name = "%s %d / %d" % [_t("ui.abode.slots"), int(v.get("used", 0)), int(v.get("slots", 0))]
	TooltipLayer.set_tip(slots_tile, {"title": _t("ui.abode.slots"), "fact": "%d / %d" % [int(v.get("used", 0)), int(v.get("slots", 0))], "summary": _t("ui.abode.each_work_takes_one_slot_the_grade_sets_the")})
	tiles.add_child(slots_tile)
	var cost: String = HudReadouts.stones_text(float(v.get("upkeep", 0))) if ab else HudReadouts.stones_text(float(v.get("rent_paid", 0)))
	var upkeep_tile: PanelContainer = Illustrated.tile(Illustrated.tex("res://assets/icons/hud/res_linh_thach.png"), _t("ui.abode.upkeep") if ab else _t("ui.abode.rent"), "%s / %s" % [cost, _t("ui.abode.season_2")], "", 0.0)
	upkeep_tile.name = "UpkeepTile"
	upkeep_tile.accessibility_name = "%s %s / %s" % [_t("ui.abode.upkeep") if ab else _t("ui.abode.rent"), cost, _t("ui.abode.season_2")]
	TooltipLayer.set_tip(upkeep_tile, {"title": _t("ui.abode.upkeep") if ab else _t("ui.abode.rent"), "fact": "%s / %s" % [cost, _t("ui.abode.season_2")], "summary": _t("ui.abode.grade_and_slots")})
	tiles.add_child(upkeep_tile)
	var dens_val_s: String = num(float(v.get("density", {}).get("total", 0.0)), _loc())
	var dens_tile: PanelContainer = Illustrated.tile(Illustrated.tex("res://assets/icons/hud/res_cultivation.png"), _t("ui.abode.density"), dens_val_s, "", 0.0)
	dens_tile.name = "DensityTile"
	dens_tile.accessibility_name = "%s %s" % [_t("ui.abode.density"), dens_val_s]
	var dens_d: Dictionary = Dictionary(v.get("density", {}))
	if dens_d.has("breakdown_steps") or dens_d.has("steps"):
		var dens_bd := {"total": float(dens_d.get("total", 0.0)), "steps": Array(dens_d.get("breakdown_steps", dens_d.get("steps", [])))}
		TooltipLayer.set_tip(dens_tile, structured_breakdown_tip(_t("ui.abode.density_at_home"), dens_bd, _t("ui.abode.the_qi_density_you_cultivate_in_at_home_the"), _loc()))
	else:
		TooltipLayer.set_tip(dens_tile, {"title": _t("ui.abode.density_at_home"), "fact": dens_val_s, "summary": _t("ui.abode.the_qi_density_you_cultivate_in_at_home_the"), "lines": Array(dens_d.get("lines", []))})
	tiles.add_child(dens_tile)
	if compact_h:
		for t in tiles.get_children():
			var tp := t as PanelContainer
			if tp != null:
				var tsb := Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.72), 1, 6.0, 2)
				tsb.content_margin_top = 3.0
				tsb.content_margin_bottom = 3.0
				tp.add_theme_stylebox_override("panel", tsb)
				var ic: TextureRect = tp.find_child("TileIcon", true, false) as TextureRect
				if ic != null:
					ic.custom_minimum_size = Vector2(26, 26)
	# A1b Section Jump Bar (wrapping HFlowContainer, >= 32 px height, includes Monument tab)
	if has_gp_section:
		var jbar := HFlowContainer.new()
		jbar.name = "SectionJumpBar"
		jbar.add_theme_constant_override("h_separation", 6)
		jbar.add_theme_constant_override("v_separation", 4)
		_g.add_child(jbar)
		var works_count: int = Array(v.get("works", [])).size()
		var jumps: Array = [
			["home", _t("ui.outliner.home")],
			["clamps", _t("ui.abode.clamps")],
			["build", _t("ui.abode.build_a_work")],
			["works", _t("ui.abode.works", {"p0": works_count})],
			["monument", _t("ui.abode.monument.tab_label")],
		]
		for ji in jumps.size():
			var pair: Array = jumps[ji]
			var jk: String = str(pair[0])
			var jlbl: String = str(pair[1])
			var jb := Button.new()
			jb.name = "Jump_" + jk
			jb.text = jlbl
			jb.toggle_mode = true
			jb.button_pressed = ji == 0
			jb.custom_minimum_size = Vector2(0, 32)
			jb.add_theme_font_size_override(&"font_size", 13 if compact_h else 14)
			jb.accessibility_name = _t("ui.province.jump_to", {"p0": jlbl})
			jb.pressed.connect(jump_to.bind(jk))
			jbar.add_child(jb)
			_jump_buttons[jk] = jb


## Themed brass-and-cinnabar warning row replacing raw OS warning emoji.
static func _warning_row(msg: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var pill := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Illustrated.CINNABAR
	sb.border_color = Illustrated.BRASS
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	pill.add_theme_stylebox_override(&"panel", sb)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var badge := Label.new()
	badge.text = "[!]"
	badge.add_theme_color_override("font_color", Illustrated.BONE)
	badge.add_theme_font_size_override("font_size", 13)
	pill.add_child(badge)
	row.add_child(pill)
	var lbl := Label.new()
	lbl.text = msg
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)
	return row


## Turns internal clamp strings ("Layer 1 upkept density +0.85 clamped at 0.75 (Formula B)") into readable player text
## plus an optional tooltip formula reference: {text, ref}.
static func format_clamp_line(raw: String) -> Dictionary:
	var txt: String = raw.strip_edges()
	var ref: String = ""
	var at: int = txt.rfind(" (Formula ")
	if at >= 0 and txt.ends_with(")"):
		ref = txt.substr(at + 2, txt.length() - at - 3)
		txt = txt.substr(0, at).strip_edges()
	var rx := RegEx.new()
	rx.compile("^Layer\\s+\\d+\\s+upkept\\s+density\\s+([+\\-]?[0-9.]+)\\s+clamped\\s+at\\s+([0-9.]+)$")
	var m := rx.search(txt)
	if m != null:
		return {"text": "Home array density: %s total (clamped at %s max)" % [m.get_string(1), m.get_string(2)], "ref": ref}
	txt = txt.replace("Layer 1 upkept density", "Home array density")
	txt = txt.replace("home_array_density", "home array density")
	return {"text": txt, "ref": ref}


func _work_row(w: Dictionary) -> void:
	var compact_h: bool = is_compact_height()
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Illustrated.box(Color("#D9C9A3"), Illustrated.BRASS_DIM, 1, 5.0 if compact_h else 8.0, 2))
	_into.add_child(card)
	var box := VBoxContainer.new()
	box.name = "Work_" + str(w.id)
	box.add_theme_constant_override("separation", 2 if compact_h else 4)
	card.add_child(box)
	var state: String = _t("ui.abode.dormant_gives_nothing") if bool(w.dormant) else ""
	var gain_str: String = str(w.gain)
	var parts: PackedStringArray = [str(w.name), (_t("ui.abode.level", {"p0": int(w.level)}) if int(w.max) == 0 else _t("ui.abode.level_2", {"p0": int(w.level), "p1": int(w.max)}))]
	if gain_str != "":
		parts.append(gain_str)
	elif state == "":
		parts.append(_t("ui.abode.nothing"))
	if state != "":
		parts.append(state)
	if int(w.get("upkeep", 0)) > 0:
		parts.append(_t("ui.abode.upkeep_2", {"p0": int(w.upkeep)}))
	var l := Label.new()
	l.text = "  ·  ".join(parts)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.accessibility_name = l.text.strip_edges()
	box.add_child(l)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 6)
	box.add_child(row2)
	var why: String = _away_reason()
	if int(w.max) == 0 or int(w.level) < int(w.max):   # max 0: no highest level (works scale without a cap, 2026-11-24)
		var nc: Dictionary = w.get("next_cost", {})
		var action: String = "build_work" if str(w.kind) == "work" else "formation_build"
		var args: Array = [str(w.id), str(w.get("element", ""))] if str(w.kind) == "work" else [str(w.id)]
		var cost_text: String = _cost_summary(nc) if not nc.is_empty() else _t("ui.abode.its_array_cost")
		if str(_armed.get("key", "")) == "raise:" + str(w.id):
			_confirm_rows(box)
		else:
			_act(_t("ui.abode.raise_to_level", {"p0": (int(w.level) + 1)}), row2, why, {"action": action, "args": args, "key": "raise:" + str(w.id),
				"text": _t("ui.abode.raise_to_level_2", {"p0": str(w.name), "p1": int(w.level) + 1, "p2": cost_text})}).name = "Raise_" + str(w.id)
	var sleep := Button.new()
	sleep.name = ("Wake_" if bool(w.dormant) else "Sleep_") + str(w.id)
	sleep.text = _t("ui.abode.wake") if bool(w.dormant) else _t("ui.abode.sleep")
	var any_dormant: bool = Array(view.get("works", [])).any(func(x): return bool(x.dormant))
	var swhy: String = why if why != "" else ("" if any_dormant else _t("ui.abode.only_while_a_slot_is_short_rule_9"))
	sleep.disabled = swhy != ""
	sleep.accessibility_name = sleep.text + " " + str(w.name) + ((": " + swhy) if swhy != "" else "")
	if swhy != "":
		TooltipLayer.set_tip(sleep, {"title": sleep.text, "summary": swhy})
	var key: String = str(w.key)
	if bool(w.dormant):
		# waking this one puts the latest built active one to sleep (CaveAbode.sleep: a swap)
		var active: Array = Array(view.get("works", [])).filter(func(x): return not bool(x.dormant))
		var to_sleep: String = str(active[-1].id) if not active.is_empty() else ""
		var wake_id: String = str(w.id)
		sleep.pressed.connect(func(): action_requested.emit("abode_sleep", [to_sleep, wake_id]))
	else:
		var sleep_id: String = str(w.id)
		sleep.pressed.connect(func(): action_requested.emit("abode_sleep", [sleep_id, ""]))
	_style_disabled_button(sleep)
	row2.add_child(sleep)
	if str(w.get("id", "")) == "earth_fire_furnace":
		var open_wb := Button.new()
		open_wb.name = "OpenWorkbench_earth_fire_furnace"
		open_wb.text = _t("ui.abode.open_workbench")
		open_wb.theme_type_variation = &"TextButton"
		open_wb.accessibility_name = _t("ui.abode.open_artifact_refining_workbench_from_earth")
		TooltipLayer.set_tip(open_wb, {
			"title": _t("ui.abode.artifact_refining_workbench"),
			"summary": _t("ui.abode.open_artifact_refining_tab_1_with_this_earth"),
		})
		open_wb.pressed.connect(func(): open_requested.emit("refining", "tab:0|return:abode", ""))
		row2.add_child(open_wb)
	elif str(w.get("id", "")) == "beast_pen":
		var bp_status := Label.new()
		bp_status.name = "BeastPenStatus"
		bp_status.text = _t("ui.abode.dormant_no_pen_bonus") if bool(w.get("dormant", false)) else _t("ui.abode.active_1_colony_slot_dormancy_protection")
		bp_status.theme_type_variation = &"RowLabel"
		bp_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		TooltipLayer.set_tip(bp_status, {
			"title": _t("ui.abode.spirit_beast_pen_linh_thu_vien"),
			"summary": _t("ui.abode.active_beast_pen_grants_1_insect_colony_slot"),
		})
		row2.add_child(bp_status)
		var open_beasts := Button.new()
		open_beasts.name = "OpenBeasts_beast_pen"
		open_beasts.text = _t("ui.abode.open_beasts")
		open_beasts.theme_type_variation = &"TextButton"
		open_beasts.accessibility_name = _t("ui.abode.open_companions_window_from_spirit_beast_pen")
		TooltipLayer.set_tip(open_beasts, {
			"title": _t("ui.abode.companions_linh_thu_linh_trung"),
			"summary": _t("ui.abode.open_the_companions_window_b_to_manage_spiri"),
		})
		open_beasts.pressed.connect(func(): open_requested.emit("beasts", "", ""))
		row2.add_child(open_beasts)
	elif str(w.get("id", "")) == "talisman_altar":
		var open_ts := Button.new()
		open_ts.name = "OpenTalismanWorkshop_talisman_altar"
		open_ts.text = _t("ui.abode.open_talisman_workshop")
		open_ts.theme_type_variation = &"TextButton"
		open_ts.accessibility_name = _t("ui.abode.open_talisman_workshop_from_spirit_brush_alt")
		TooltipLayer.set_tip(open_ts, {
			"title": _t("ui.abode.talisman_workshop"),
			"summary": _t("ui.abode.open_the_talisman_workshop_tab_1_using_this"),
		})
		open_ts.pressed.connect(func(): open_requested.emit("talismans", "tab:0|return:abode", ""))
		row2.add_child(open_ts)
	# Layer-1 Tụ Linh Trận yearly upkeep reduction hook at a completed Tụ Linh Đại Trận (AC-AB-GP-05 / UX R7)
	var gp_cut_v: Variant = w.get("gp_upkeep_cut", null)
	if gp_cut_v is Dictionary and not (gp_cut_v as Dictionary).is_empty():
		_build_tu_linh_gp_cut(w, gp_cut_v as Dictionary, box)


## Formats a work cost dictionary with clean singular/plural counts.
static func _cost_summary(nc: Dictionary, loc_override: Loc = null) -> String:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var mats: int = int(nc.get("materials", 0))
	var seas: int = int(nc.get("seasons", 0))
	var stones_s: String = l.fmt.decompose_lt(float(nc.get("lt", 0)), "plain")
	var mat_s: String = l.tn("ui.abode.material", "ui.abode.materials", mats, {"n": mats})
	var sea_s: String = l.tn("ui.abode.season", "ui.abode.seasons", seas, {"n": seas})
	return l.t("ui.abode.cost_summary", {"stones": stones_s, "materials": mat_s, "seasons": sea_s})


func _catalogue_row(c: Dictionary) -> void:
	var compact_h: bool = is_compact_height()
	var card := PanelContainer.new()
	card.name = "CatCard_" + str(c.id)
	card.add_theme_stylebox_override("panel", Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 5.0 if compact_h else 7.0, 2))
	_into.add_child(card)
	var box := VBoxContainer.new()
	box.name = "Cat_" + str(c.id)
	box.add_theme_constant_override("separation", 2 if compact_h else 4)
	card.add_child(box)
	var nc: Dictionary = c.get("next_cost", {})
	var l := Label.new()
	l.text = "%s  ·  %s %s  ·  %s  ·  %s" % [str(c.name), str(c.gain), _t("ui.abode.per_level"),
		_cost_summary(nc),
		(_t("ui.abode.max", {"p0": int(c.max)}) if int(c.get("max", 0)) > 0 else _t("ui.abode.free_level_here_each_level_above_costs_x2_mo", {"p0": int(c.get("free_level", 0))}))] + ((" · " + _t("ui.abode.upkeep_2", {"p0": int(c.upkeep)})) if int(c.get("upkeep", 0)) > 0 else "")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(l)
	var why: String = _away_reason()
	if why == "" and not bool(c.get("ok", true)):
		why = str(c.reason)
	if _element_for == str(c.id):
		var ch := HFlowContainer.new()
		ch.name = "ElementChooser"
		box.add_child(ch)
		for e in ELEMENTS:
			var b := Button.new()
			b.name = "Element_" + str(e[0])
			b.text = str(e[1])
			b.pressed.connect(_arm.bind({"action": "build_work", "args": [str(c.id), str(e[0])], "key": "build:" + str(c.id),
				"text": _t("ui.abode.build_pushing_linh_thach", {"p0": str(c.name), "p1": str(e[1]), "p2": HudReadouts.stones_text(float(nc.get("lt", 0)))})}))
			ch.add_child(b)
		focus_later(ch.get_child(0))
	elif str(_armed.get("key", "")) == "build:" + str(c.id):
		_confirm_rows(box)
	else:
		var row2 := HBoxContainer.new()
		box.add_child(row2)
		var mats: int = int(nc.get("materials", 0))
		var m_word: String = _t("ui.abode.material_2") if mats == 1 else _t("ui.abode.materials")
		var b := _act(_t("ui.abode.build"), row2, why, {"action": "build_work", "args": [str(c.id), ""], "key": "build:" + str(c.id),
			"text": _t("ui.abode.build_linh_thach", {"p0": str(c.name), "p1": HudReadouts.stones_text(float(nc.get("lt", 0))), "p2": mats, "p3": m_word})})
		b.name = "Build_" + str(c.id)
		if bool(c.get("share", false)) and why == "":
			# a share work asks for its element first (cave-abode.md UI Requirements: the work picker)
			for cn in b.pressed.get_connections():
				b.pressed.disconnect(cn.callable)
			b.pressed.connect(_open_elements.bind(str(c.id)))


func _build_no_home(v: Dictionary) -> void:
	_build_rent(v)
	_sec("open", _t("ui.abode.open_a_cave_abode"))
	_ln(_t("ui.abode.a_cave_abode_is_opened_on_a_wilderness_tile"))
	_build_claim(v)


func _build_rent(v: Dictionary) -> void:
	_sec("rent", _t("ui.abode.rent_here"))
	var rent: Array = Array(v.get("rent", []))
	if rent.is_empty():
		_ln(_t("ui.abode.no_residences_here_they_are_let_in_settlemen"))
	for r in rent:
		var box := HBoxContainer.new()
		_into.add_child(box)
		var l := Label.new()
		l.text = "  " + _t("ui.abode.grade_slots_rent_a_season_buy", {"p0": int(r.grade), "p1": int(r.slots), "p2": HudReadouts.stones_text(float(r.rent)), "p3": HudReadouts.stones_text(float(r.price))}) + \
			("" if bool(r.realm_ok) else "  (" + _t("ui.abode.needs", {"p0": str(r.realm_need)})+ ")")
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(l)
		var why: String = "" if bool(r.realm_ok) else _t("ui.abode.needs", {"p0": str(r.realm_need)})
		if locked:
			why = _t("ui.window.locked_event_waits")
		var key: String = "rent:%d" % int(r.grade)
		if str(_armed.get("key", "")).begins_with(key):
			_confirm_rows()
		else:
			var move_extra: String = (" " + _t("ui.abode.monument.move_warning")) if _has_standing_own_monument(v) else ""
			_act(_t("ui.abode.rent"), box, why, {"action": "take_residence", "args": [int(r.grade), false], "key": key + ":r",
				"text": _t("ui.abode.rent_a_grade_residence_here_for_linh_thach_a", {"p0": int(r.grade), "p1": HudReadouts.stones_text(float(r.rent))}) + move_extra})
			_act(_t("ui.abode.buy"), box, why, {"action": "take_residence", "args": [int(r.grade), true], "key": key + ":b",
				"text": _t("ui.abode.buy_a_grade_residence_here_for_linh_thach_it", {"p0": int(r.grade), "p1": HudReadouts.stones_text(float(r.price))}) + move_extra})



func _build_claim(v: Dictionary) -> void:
	var cl: Dictionary = v.get("claim", {})
	if not cl.is_empty():
		_sec("claim", _t("ui.abode.claim"))
		_ln(_t("ui.abode.a_abode_here_grade_back_at_grade_fee_linh_th", {"p0": _t("ui.abode.ruined") if str(cl.state) == "ruin" else _t("ui.abode.left"), "p1": int(cl.grade), "p2": int(cl.after), "p3": HudReadouts.stones_text(float(cl.fee))}))
		var kept: Array = Array(cl.get("works", []))
		_ln(_t("ui.abode.works_kept", {"p0": (", ".join(kept.map(func(k): return "%s %d%s" % [str(k.name), int(k.level), (" (" + _t("ui.abode.upkept_if_not_faded") + ")") if bool(k.upkept) else ""])) if not kept.is_empty() else _t("ui.fight.none"))}))
		if str(_armed.get("action", "")) == "claim_abode":
			_confirm_rows()
		else:
			var move_extra: String = (" " + _t("ui.abode.monument.move_warning")) if _has_standing_own_monument(v) else ""
			_act(_t("ui.abode.claim_2"), _into, _t("ui.window.locked_event_waits") if locked else "", {"action": "claim_abode", "args": [],
				"text": _t("ui.abode.claim_it_for_linh_thach_and_a_season_it_beco", {"p0": HudReadouts.stones_text(float(cl.fee))}) + move_extra}).name = "Claim"


## A button that arms [param confirm] ({action, args, text, key}); disabled with [param why].
func _act(text: String, parent: Control, why: String, confirm: Dictionary) -> Button:
	var b := Button.new()
	var is_locked_state: bool = why != "" and (locked or why.begins_with(_t("ui.abode.you_are_away")))
	b.text = text + ((" — " + why) if why != "" and not locked else "")
	b.disabled = why != ""
	b.accessibility_name = text + ((": " + why) if why != "" else "")
	var tip: Variant = {"title": text, "summary": why} if why != "" else null
	if tip != null:
		TooltipLayer.set_tip(b, tip)
	b.pressed.connect(_arm.bind(confirm))
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN   # buttons keep their own width in the column
	_style_disabled_button(b)
	if is_locked_state:
		var wrap := HBoxContainer.new()
		wrap.name = "LockedActionRow"
		wrap.add_theme_constant_override(&"separation", 6)
		wrap.add_child(b)
		var badge: PanelContainer = lock_badge(tip, _loc())
		wrap.add_child(badge)
		b.set_meta(&"lock_badge", badge)
		parent.add_child(wrap)
	else:
		parent.add_child(b)
	return b


## Styles disabled buttons inside parchment cards with legible muted sepia ink (>= 5.9:1) on a recessed parchment box.
static func _style_disabled_button(b: Button) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = DISABLED_BTN_BG
	sb.border_color = DISABLED_BTN_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	b.add_theme_stylebox_override(&"disabled", sb)
	b.add_theme_color_override(&"font_disabled_color", DISABLED_BTN_TEXT)


func _arm(confirm: Dictionary) -> void:
	_armed = confirm
	if not bool(confirm.get("keep_chooser", false)):
		_element_for = ""
	_rebuild()


func _confirm_rows(parent: Control = null) -> void:
	var p: Control = parent if parent != null else _into
	var ask := line(("  " if parent == null else "") + str(_armed.text), p)
	ask.accessibility_name = str(_armed.text) + " " + _t("ui.abode.confirm_or_cancel")
	ask.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	var r := HFlowContainer.new()
	r.add_theme_constant_override("h_separation", 8)
	r.add_theme_constant_override("v_separation", 4)
	p.add_child(r)
	# Cancel-first safety (UX B1 / AC-AB-GP-03): Cancel on left receives strict initial focus.
	var cancel := Button.new()
	cancel.name = "Cancel"
	cancel.text = "● " + _t("ui.dao_do.cancel")
	cancel.custom_minimum_size = Vector2(80, 32)
	cancel.pressed.connect(cancel_inline)
	r.add_child(cancel)
	var ok := Button.new()
	ok.name = "Confirm"
	ok.text = str(_armed.get("confirm_label", _t("ui.dao_do.confirm")))
	ok.theme_type_variation = &"CommitButton"
	ok.custom_minimum_size = Vector2(96, 32)
	ok.pressed.connect(_confirm)
	r.add_child(ok)
	focus_later(cancel)


func _confirm() -> void:
	var a: Dictionary = _armed
	_armed = {}
	_rebuild()
	action_requested.emit(str(a.action), Array(a.args))


func _open_elements(work_id: String) -> void:
	_element_for = work_id
	_rebuild()


## Renders the Realms (#8) Spirit Field Plant Plan & Manual-Sow Downgrade Warning panel
## (guidance-layer.md Rule 4, Formula F2, AC-GL-25). Strictly fed by deep-copied `GameQuery.plant_plan(s)` payloads.
func _build_plant_plan(v: Dictionary, pp: Dictionary) -> void:
	var rec_id: String = str(pp.get("recipe_id", ""))
	var rec_name: String = str(pp.get("recipe_name", rec_id if rec_id != "" else _t("ui.abode.breakthrough_pill")))
	_sec("plant_plan", _t("ui.abode.spirit_field_plant_plan", {"p0": rec_name}))

	var b_rem: int = int(pp.get("b_remaining", 0))
	var p_none: float = float(pp.get("p_none", 1.0))
	var y_first: float = float(pp.get("years_first", INF))
	var n_plots: int = int(pp.get("n_plots", 0))
	var zero_g: bool = bool(pp.get("zero_growth", false))
	var plus_one: int = int(pp.get("plus_one_plot_b", b_rem))
	var plus_delta: int = maxi(0, plus_one - b_rem)
	var growth_step: Dictionary = Dictionary(pp.get("growth_step", {}))
	var growth_txt: String = str(growth_step.get("text", ""))
	if growth_txt == "":
		var g_pct: float = float(pp.get("next_growth_step_pct", INF))
		if is_inf(g_pct):
			growth_txt = _t("ui.abode.attempt_time_capped_refill_time_limits_brews")
		else:
			growth_txt = _t("ui.abode.next_brew_step_herb_growth", {"p0": int(roundf(g_pct))})

	var eta_txt: String = _t("ui.abode.ready_now") if (not is_inf(y_first) and y_first <= 0.0) else (_t("ui.abode.unreachable") if is_inf(y_first) else (_t("ui.abode.y", {"p0": ("%.1f" % (y_first))})))
	var summary_row := _rw(
		_t("ui.abode.brews_before_lifespan_b_remaining"),
		"%d  ·  %s %.1f%%  ·  %s %s" % [b_rem, _t("ui.abode.no_pill_risk_p_none"), p_none * 100.0, _t("ui.abode.n_1st_ripe"), eta_txt],
		{
			"id": "abode_plant_plan_summary",
			"title": _t("ui.abode.spirit_field_plant_plan_2"),
			"fact": _t("ui.abode.b_remaining_p_none_active_plots", {"p0": b_rem, "p1": ("%.1f" % (p_none * 100.0)), "p2": n_plots}),
			"summary": _t("ui.abode.optimal_staggered_multi_plot_schedule_maximi"),
		}
	)
	summary_row.name = "PlantPlanSummaryRow"

	var hints_txt: String = (_t("ui.abode.n_1_plot_brew_s", {"p0": plus_delta})) if plus_delta > 0 else _t("ui.abode.n_1_plot_0_brews_already_capped")
	var delta_row := _rw(
		_t("ui.abode.scaling_hints"),
		"%s  ·  %s" % [hints_txt, growth_txt],
		{
			"id": "abode_plant_plan_scaling",
			"title": _t("ui.abode.plot_herb_growth_scaling"),
			"fact": hints_txt,
			"summary": growth_txt,
		}
	)
	delta_row.name = "PlantPlanScalingRow"

	if zero_g:
		var zg_w: HBoxContainer = _warning_row(_t("ui.abode.no_herb_can_ripen_at_current_growth_h_0_held"))
		zg_w.name = "PlantPlanZeroGrowthWarn"
		_into.add_child(zg_w)

	for raw_w in Array(pp.get("warnings", [])):
		var ws: String = str(raw_w).strip_edges()
		if ws != "":
			_into.add_child(_warning_row(ws))

	# Staggered plot queue preview (e.g. Plot 1: K -> K -> C | Plot 2: K -> C -> K | Plot 3: C -> K -> K)
	var queues: Array = Array(pp.get("plot_queues", []))
	var sched: Array = Array(pp.get("schedule", []))
	var q_box := VBoxContainer.new()
	q_box.name = "PlantPlanScheduleBox"
	q_box.add_theme_constant_override("separation", 3)
	_into.add_child(q_box)
	var q_hdr := Label.new()
	q_hdr.text = _t("ui.abode.staggered_plot_queue_plot_s", {"p0": maxi(n_plots, queues.size())})
	q_hdr.theme_type_variation = &"RowLabel"
	q_hdr.add_theme_font_size_override(&"font_size", 12)
	q_hdr.add_theme_color_override(&"font_color", Illustrated.GILT)
	q_box.add_child(q_hdr)
	var plot_cnt: int = maxi(queues.size(), sched.size())
	if plot_cnt == 0:
		var empty_q := Label.new()
		empty_q.text = _t("ui.abode.no_active_plots_available")
		empty_q.add_theme_color_override(&"font_color", Illustrated.INK)
		q_box.add_child(empty_q)
	else:
		for p_i in plot_cnt:
			var tokens: PackedStringArray = PackedStringArray()
			if p_i < sched.size() and sched[p_i] is Array and not (sched[p_i] as Array).is_empty():
				for raw_tk in Array(sched[p_i]):
					if raw_tk is Dictionary:
						var tk: Dictionary = raw_tk as Dictionary
						var hlabel: String = str(tk.get("name", tk.get("label", tk.get("herb", "?"))))
						var fy: float = float(tk.get("finish_years", 0.0))
						tokens.append("%s (%.0fy)" % [hlabel, fy] if fy > 0.0 else hlabel)
			elif p_i < queues.size() and queues[p_i] is Array:
				for raw_q in Array(queues[p_i]):
					tokens.append(str(raw_q))
			var p_card := PanelContainer.new()
			p_card.name = "PlantPlanPlot_%d" % p_i
			p_card.add_theme_stylebox_override(&"panel", Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.72), 1, 5.0, 2))
			var p_lbl := Label.new()
			p_lbl.text = _t("ui.abode.plot", {"p0": p_i + 1, "p1": " → ".join(tokens) if not tokens.is_empty() else _t("ui.abode.idle_holds_ripe_stock")})
			p_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			p_lbl.add_theme_font_size_override(&"font_size", 13)
			p_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
			p_card.add_child(p_lbl)
			TooltipLayer.set_tip(p_card, {
				"id": "abode_plant_plot:%d" % p_i,
				"title": _t("ui.abode.spirit_field_plot", {"p0": (p_i + 1)}),
				"summary": p_lbl.text,
			})
			q_box.add_child(p_card)

	# One-click [Apply Plan] button (Confirm in place; disabled with explicit reason tooltip when unavailable).
	var steps: Array = Array(pp.get("recommended_steps", []))
	var seed_cost: int = int(pp.get("seed_cost_lt", 0))
	var can_apply: bool = bool(pp.get("can_apply_now", bool(v.get("here", false))))
	var w2_blocked: bool = bool(pp.get("w2_blocked", false))
	var apply_why: String = ""
	if locked:
		apply_why = _t("ui.window.locked_event_waits")
	elif not can_apply:
		apply_why = _t("ui.abode.travel_home_or_unlock_portable_cave_abode_to")
	elif steps.is_empty():
		if w2_blocked:
			apply_why = str(pp.get("w2_block_reason", _t("ui.abode.seed_purchases_blocked_w2_rarity_market_gate")))
		else:
			apply_why = _t("ui.abode.all_free_plots_are_already_aligned_with_the")
	var apply_wrap := VBoxContainer.new()
	apply_wrap.name = "ApplyPlanBox"
	apply_wrap.add_theme_constant_override("separation", 4)
	_into.add_child(apply_wrap)
	if str(_armed.get("action", "")) == "apply_plant_plan":
		_confirm_rows(apply_wrap)
	else:
		var apply_label: String = _t("ui.abode.apply_plan_step_s_lt", {"p0": steps.size(), "p1": HudReadouts.stones_text(float(seed_cost))}) if not steps.is_empty() else _t("ui.abode.apply_plan")
		var apply_btn: Button = _act(apply_label, apply_wrap, apply_why, {
			"action": "apply_plant_plan",
			"args": [rec_id],
			"key": "apply_plant_plan",
			"text": _t("ui.abode.apply_plant_plan_step_s_linh_thach_in_seeds", {"p0": steps.size(), "p1": HudReadouts.stones_text(float(seed_cost))}),
		})
		apply_btn.name = "ApplyPlanBtn"
		if apply_why == "":
			apply_btn.theme_type_variation = &"CommitButton"
			TooltipLayer.set_tip(apply_btn, {
				"id": "abode_apply_plant_plan",
				"title": _t("ui.abode.apply_plant_plan"),
				"fact": _t("ui.abode.step_s_linh_thach", {"p0": steps.size(), "p1": HudReadouts.stones_text(float(seed_cost))}),
				"summary": _t("ui.abode.harvests_ripe_plan_herbs_and_plants_empty_pl"),
			})

	# Manual-Sow Downgrade Warning (non-colour-only [!] callout + optional interactive check).
	var ms_warn: Dictionary = _manual_sow_result if not _manual_sow_result.is_empty() else Dictionary(v.get("manual_sow_warning", {}))
	var sow_opts: Array = Array(v.get("manual_sow_options", []))
	if not sow_opts.is_empty() and manual_sow_evaluator.is_valid():
		var ms_row := HBoxContainer.new()
		ms_row.name = "ManualSowTestRow"
		ms_row.add_theme_constant_override("separation", 6)
		_into.add_child(ms_row)
		var ms_lbl := Label.new()
		ms_lbl.text = _t("ui.abode.manual_sow_check")
		ms_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ms_row.add_child(ms_lbl)
		var opt_btn := OptionButton.new()
		opt_btn.name = "ManualSowHerbSelect"
		for i in sow_opts.size():
			var so: Dictionary = sow_opts[i] as Dictionary
			opt_btn.add_item(str(so.get("name", so.get("id", "?"))), i)
			if str(so.get("id", "")) == _manual_sow_target:
				opt_btn.select(i)
		opt_btn.item_selected.connect(func(idx: int):
			if idx >= 0 and idx < sow_opts.size():
				_manual_sow_target = str((sow_opts[idx] as Dictionary).get("id", ""))
				_manual_sow_result = Dictionary(manual_sow_evaluator.call(_manual_sow_plot, _manual_sow_target))
				_rebuild())
		TooltipLayer.set_tip(opt_btn, {"id": "abode_manual_sow_select", "title": _t("ui.abode.preview_manual_sow"), "summary": _t("ui.abode.check_whether_manually_sowing_a_herb_on_an_o")})
		ms_row.add_child(opt_btn)
	if bool(ms_warn.get("downgrade", false)):
		var b_man: int = int(ms_warn.get("b_manual", 0))
		var b_pl: int = int(ms_warn.get("b_plan", b_rem))
		var w_txt: String = str(ms_warn.get("warning", ""))
		if w_txt == "":
			w_txt = _t("ui.abode.this_layout_brews_the_plan_brews_pill_failur", {"p0": b_man, "p1": b_pl, "p2": ("%.0f" % (p_none * 100.0))})
		var warn_card := PanelContainer.new()
		warn_card.name = "ManualSowWarningRow"
		var wsb := StyleBoxFlat.new()
		wsb.bg_color = Color("#F5E2BC")
		wsb.border_color = Illustrated.CINNABAR
		wsb.set_border_width_all(2)
		wsb.set_corner_radius_all(4)
		wsb.content_margin_left = 10.0
		wsb.content_margin_right = 10.0
		wsb.content_margin_top = 6.0
		wsb.content_margin_bottom = 6.0
		warn_card.add_theme_stylebox_override(&"panel", wsb)
		var wh := HBoxContainer.new()
		wh.add_theme_constant_override("separation", 8)
		warn_card.add_child(wh)
		var pill := PanelContainer.new()
		pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var psb := StyleBoxFlat.new()
		psb.bg_color = Illustrated.CINNABAR
		psb.border_color = Illustrated.BRASS
		psb.set_border_width_all(1)
		psb.set_corner_radius_all(3)
		psb.content_margin_left = 6.0
		psb.content_margin_right = 6.0
		psb.content_margin_top = 2.0
		psb.content_margin_bottom = 2.0
		pill.add_theme_stylebox_override(&"panel", psb)
		var badge := Label.new()
		badge.text = _t("ui.abode.downgrade")
		badge.add_theme_font_size_override(&"font_size", 12)
		badge.add_theme_color_override(&"font_color", Illustrated.BONE)
		pill.add_child(badge)
		wh.add_child(pill)
		var wl := Label.new()
		wl.name = "ManualSowWarningLabel"
		wl.text = w_txt
		wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		wl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wl.add_theme_font_size_override(&"font_size", 13)
		wl.add_theme_color_override(&"font_color", Illustrated.CINNABAR)
		wl.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
		wh.add_child(wl)
		TooltipLayer.set_tip(warn_card, {
			"id": "abode_manual_sow_downgrade",
			"title": _t("ui.abode.manual_sow_downgrade_warning"),
			"fact": _t("ui.abode.manual_brew_s_vs_plan_brew_s", {"p0": b_man, "p1": b_pl}),
			"summary": w_txt,
		})
		_into.add_child(warn_card)


## A sample Foundation Establishment Plant Plan view for screenshot evidence and tests (AC-GL-25).
## Pure display data: matches the worked F2 Foundation Establishment fixture (`B_remaining = 2`,
## staggered `K-K-C / K-C-K / C-K-K`, `+1 plot: +1 brew`, `+15% herb growth`, manual-sow downgrade).
static func sample_plant_plan_view() -> Dictionary:
	var v: Dictionary = sample_view()
	v["plant_plan"] = {
		"has_recipe": true,
		"recipe_id": "ket_dan_dan",
		"recipe_name": "Kết Đan Đan (Core Formation Pill)",
		"b_remaining": 2,
		"p_none": 0.1296,
		"years_first": 42.0,
		"n_plots": 3,
		"zero_growth": false,
		"plus_one_plot_b": 3,
		"next_growth_step_pct": 15.0,
		"growth_step": {"ok": true, "next_growth_step_pct": 15.0, "text": "Next brew step: +15% herb growth"},
		"can_apply_now": true,
		"w2_blocked": false,
		"seed_cost_lt": 90,
		"plot_queues": [
			["Kim Tủy Quả (42y)", "Kim Tủy Quả (42y)", "Companion (18y)"],
			["Kim Tủy Quả (42y)", "Companion (18y)", "Kim Tủy Quả (42y)"],
			["Companion (18y)", "Kim Tủy Quả (42y)", "Kim Tủy Quả (42y)"],
		],
		"recommended_steps": [
			{"op": "plant_seed", "plot": 0, "target_id": "kim_tuy_qua", "cost_lt": 35},
			{"op": "plant_seed", "plot": 1, "target_id": "kim_tuy_qua", "cost_lt": 35},
			{"op": "plant_seed", "plot": 2, "target_id": "hoa_linh_thao", "cost_lt": 20},
		],
		"warnings": [],
	}
	v["manual_sow_warning"] = {
		"ok": true,
		"downgrade": true,
		"b_manual": 1,
		"b_plan": 2,
		"p_none_manual": 0.36,
		"p_none_plan": 0.1296,
		"warning": "Manual sow on Plot 1 (Huyết Long Thảo, 60y): This layout brews 1; the plan brews 2 (13% pill failure risk).",
	}
	return v


## A sample view for screenshot evidence and tests (AC-CA-21: a grade-3 abode with a dormant work and a clamped cap).
## It is display data only: nothing reads or changes the session.
static func sample_view() -> Dictionary:
	return {"has_home": true, "here": true, "home_place": {"id": "pl_fix", "name": "Thanh Phong Cốc", "art": 2}, "at": "Thanh Phong Cốc", "event_waiting": false,
		"kind": "abode", "grade": 3, "slots": 3, "used": 3, "upkeep": 40, "rent_paid": 0, "origin": false, "pending": 0, "unpaid": 0,
		"next": {"grade": 4, "cost": 4800, "slots": 4, "realm_ok": false},
		"works": [
			{"key": "w:tended_abode", "id": "tended_abode", "kind": "work", "name": "Dưỡng động phủ", "level": 3, "max": 0, "eff": 3, "dormant": false, "stat": "density", "share": false, "gain": "+0.06 density", "upkeep": 0, "element": "", "next_cost": {}},
			{"key": "f:tu_linh", "id": "tu_linh", "kind": "array", "name": "Tụ Linh Trận", "level": 5, "max": 5, "eff": 5, "dormant": false, "stat": "home_array_density", "share": false, "gain": "+0.60 home array density", "upkeep": 0, "element": "", "next_cost": {}},
			{"key": "w:focus_array", "id": "focus_array", "kind": "work", "name": "Tụ nguyên trận", "level": 3, "max": 0, "eff": 3, "dormant": false, "stat": "share", "share": true, "gain": "+12 share", "upkeep": 3, "element": "hoa", "next_cost": {"lt": 1250, "materials": 1, "seasons": 0}},
			{"key": "w:private_spring", "id": "private_spring", "kind": "work", "name": "Linh tuyền", "level": 2, "max": 0, "eff": 0, "dormant": true, "stat": "share", "share": true, "gain": "", "upkeep": 0, "element": "thuy", "next_cost": {"lt": 1200, "materials": 1, "seasons": 1}}],
		"clamps": ["Layer 1 upkept density +0.85 clamped at 0.75 (Formula B)"],
		"density": {"total": 1.85, "lines": ["density = 1.85", "  base 1.10", "  layer 1 +0.75 (clamped at 0.75)"]},
		"catalogue": [], "rent": [], "claim": {}}


# --- Great Projects Phase-2 Own-Ground Monument & Tụ Linh Trận Upkeep Hook (System #49) -------------------------

func _fmt_int(n: int) -> String:
	var l: Loc = _loc()
	return l.fmt.format_int(n) if l != null else str(n)


func _gp_resolve(key_or_fallback: String, fallback: String = "") -> String:
	var l: Loc = _loc()
	if key_or_fallback != "" and l != null and l.has_key(key_or_fallback):
		return l.t(key_or_fallback)
	return fallback if fallback != "" else key_or_fallback


func _gp_display_title(rec: Dictionary) -> String:
	var k: String = str(rec.get("kind", ""))
	if k == "":
		return _t("ui.province.gp.unbuilt_title")
	var en_s: String = _gp_resolve(str(rec.get("name_key", "gp.kind.%s.name" % k)), str(rec.get("name", k)))
	var han_s: String = _gp_resolve(str(rec.get("name_han_key", "gp.kind.%s.name_han" % k)), str(rec.get("name_han", "")))
	if han_s != "" and han_s != en_s:
		return "%s (%s)" % [en_s, han_s]
	return en_s


static func _has_standing_own_monument(v: Dictionary) -> bool:
	var gp_v: Variant = v.get("great_project", null)
	if not (gp_v is Dictionary):
		return false
	var rec_v: Variant = (gp_v as Dictionary).get("record", null)
	if not (rec_v is Dictionary):
		return false
	var rec: Dictionary = rec_v as Dictionary
	return int(rec.get("stage", 0)) >= 1 or int(rec.get("pool_lt", 0)) > 0


static func _gp_pill(text: String, bg: Color, fg: Color = Illustrated.BONE) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := Illustrated.recess(bg, Illustrated.BRASS_DIM, 1, 3.0, 3)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 1.0
	p.add_theme_stylebox_override(&"panel", sb)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := Label.new()
	l.text = text
	l.add_theme_color_override(&"font_color", fg)
	l.add_theme_font_size_override(&"font_size", 12)
	p.add_child(l)
	return p


static func _gp_stage_pips(stage: int, max_stages: int, eff_stage: int, standing_state: String, damaged_stage: int) -> String:
	var out: String = ""
	for i in range(1, max_stages + 1):
		if standing_state == "damaged" and i == damaged_stage:
			out += "◈"
		elif standing_state == "unpaid" and i <= stage:
			out += "◇"
		elif i <= eff_stage:
			out += "●"
		else:
			out += "○"
	return out


static func _gp_pool_bar(pool_lt: int, target_cost: int, a11y_name: String) -> Control:
	var trough := PanelContainer.new()
	trough.name = "MonumentPoolBar"
	trough.custom_minimum_size = Vector2(0, 14)
	trough.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color("#1B120C")
	tsb.border_color = Illustrated.BRASS_DIM
	tsb.set_border_width_all(1)
	tsb.set_corner_radius_all(2)
	tsb.set_content_margin_all(1.0)
	trough.add_theme_stylebox_override(&"panel", tsb)
	trough.focus_mode = Control.FOCUS_ALL
	trough.accessibility_name = a11y_name
	var pb := ProgressBar.new()
	pb.min_value = 0.0
	pb.max_value = float(maxi(1, target_cost))
	pb.value = float(clampi(pool_lt, 0, maxi(1, target_cost)))
	pb.show_percentage = false
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = Color("#1B120C")
	var fg_sb := StyleBoxFlat.new()
	fg_sb.bg_color = Color("#C9A25A") if pool_lt < target_cost else Color("#1F6E4A")
	fg_sb.set_corner_radius_all(1)
	pb.add_theme_stylebox_override(&"background", bg_sb)
	pb.add_theme_stylebox_override(&"fill", fg_sb)
	pb.accessibility_name = a11y_name
	trough.add_child(pb)
	return trough


func _gp_access_label(status: String, fee: int) -> String:
	match status:
		"free_member":
			return _t("gp.access.free_member")
		"free_patron":
			return _t("gp.access.free_patron")
		"free_unheld":
			return _t("gp.access.free_unheld")
		"free_honored":
			return _t("gp.access.free_honored")
		"outsider_fee":
			return _t("gp.access.outsider_fee", {"fee": _fmt_int(fee)})
		"refused_closed":
			return _t("gp.access.refused_closed")
		"refused_hostile":
			return _t("gp.access.refused_hostile")
	return ""


## Renders Layer-1 Tụ Linh Trận yearly upkeep cut (× 1/(1 + 0.20(1+R))) & outsider yearly pass toggle (AC-AB-GP-05).
func _build_tu_linh_gp_cut(w: Dictionary, cut: Dictionary, parent: Control) -> void:
	var mult: float = float(cut.get("multiplier", 1.0))
	var mult_s: String = _loc().fmt.format_decimal(mult, 3)
	var access_kind: String = str(cut.get("access_kind", ""))
	var access_status: String = str(cut.get("access_status", ""))
	var access_fee: int = int(cut.get("access_fee", 0))
	var tog_elig: bool = bool(cut.get("toggle_eligible", false))
	var tog_on: bool = bool(cut.get("toggle_enabled", false))
	var auto_paused: bool = bool(cut.get("auto_paused", false))
	var ap_reason: String = str(cut.get("auto_paused_reason_key", ""))
	var bd_src: Dictionary = Dictionary(cut.get("breakdown", {}))
	if bd_src.is_empty() and cut.has("breakdown_steps"):
		bd_src = {"total": mult, "steps": Array(cut.get("breakdown_steps", []))}
	var cut_text: String = _t("ui.abode.monument.array_cut_note", {"mult": mult_s})
	var acc_s: String = _gp_access_label(access_status, access_fee)
	var cut_lbl := Label.new()
	cut_lbl.name = "TuLinhGpCutNote"
	cut_lbl.text = ("%s · %s" % [cut_text, acc_s]) if acc_s != "" else cut_text
	cut_lbl.focus_mode = Control.FOCUS_ALL
	cut_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cut_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cut_lbl.add_theme_font_size_override(&"font_size", 13)
	cut_lbl.add_theme_color_override(&"font_color", Color("#14523B") if bool(cut.get("active", false)) else Color(Illustrated.INK, 0.85))
	TooltipLayer.set_tip(cut_lbl, structured_breakdown_tip(str(w.get("name", "Tụ Linh Trận")), bd_src, cut_text, _loc()))
	parent.add_child(cut_lbl)

	if access_kind == "outsider_pass" or tog_elig or tog_on:
		var home_pid: String = str(Dictionary(view.get("home_place", {})).get("id", ""))
		var akey: String = "tu_linh_access:" + home_pid
		if str(_armed.get("key", "")) == akey:
			_confirm_rows(parent)
		else:
			var trow := HBoxContainer.new()
			trow.add_theme_constant_override("separation", 6)
			parent.add_child(trow)
			var why_t: String = _away_reason()
			var tbtn := Button.new()
			tbtn.name = "TuLinhYearlyPassToggle"
			tbtn.custom_minimum_size = Vector2(0, 32)
			tbtn.add_theme_font_size_override(&"font_size", 13)
			if tog_on:
				tbtn.text = "✓ " + _t("ui.province.gp.access.disable_pass")
			elif access_fee > 0:
				tbtn.text = _t("ui.province.gp.access.enable_yearly_pass", {"fee": _fmt_int(access_fee)})
			else:
				tbtn.text = _t("ui.province.gp.access.enable_free_pass")
			var disabled_t: bool = why_t != "" or (not tog_on and not tog_elig)
			tbtn.disabled = disabled_t
			if why_t != "":
				TooltipLayer.set_tip(tbtn, {"title": tbtn.text, "summary": why_t})
			tbtn.pressed.connect(func():
				if tog_on:
					action_requested.emit("toggle_great_project_access", [home_pid, false])
				elif access_fee > 0:
					_arm({
						"key": akey,
						"action": "toggle_great_project_access",
						"args": [home_pid, true],
						"text": _t("ui.province.gp.access.confirm_pass", {"perk": _t("gp.kind.tu_linh_dai_tran.perk_name"), "fee": _fmt_int(access_fee), "holder": str(Dictionary(view.get("home_place", {})).get("name", ""))}),
						"confirm_label": _t("ui.dao_do.confirm"),
						"return_key": akey,
					})
				else:
					action_requested.emit("toggle_great_project_access", [home_pid, true]))
			_style_disabled_button(tbtn)
			_trigger_btns[akey] = tbtn
			trow.add_child(tbtn)
			if why_t != "":
				var lb: PanelContainer = lock_badge({"title": tbtn.text, "summary": why_t}, _loc())
				trow.add_child(lb)
				tbtn.set_meta(&"lock_badge", lb)
		# Inline zero-debt auto-pause disclosure always printed beneath the toggle (UX R7 / AC-AB-GP-05)
		var ap_note := Label.new()
		ap_note.name = "TuLinhAutoPauseNote"
		ap_note.text = _t("ui.abode.monument.auto_pause_note")
		ap_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ap_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ap_note.add_theme_font_size_override(&"font_size", 12)
		ap_note.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.80))
		parent.add_child(ap_note)
		if auto_paused:
			var ap_ban := Label.new()
			ap_ban.name = "TuLinhAutoPauseBanner"
			ap_ban.text = "[!] " + _t("ui.province.gp.access.auto_pause_banner", {"reason": _gp_resolve(ap_reason, ap_reason)})
			ap_ban.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ap_ban.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ap_ban.add_theme_font_size_override(&"font_size", 13)
			ap_ban.add_theme_color_override(&"font_color", Color("#6E4600"))
			ap_ban.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
			parent.add_child(ap_ban)


func _build_monument(v: Dictionary, gp: Dictionary) -> void:
	_sec("monument", _t("ui.abode.monument.section_title"))
	# Query error recovery: inline [Retry] banner while rest of AbodeScreen stays interactive (AC-AB-GP-05)
	if not bool(gp.get("ok", true)):
		var err_card := PanelContainer.new()
		err_card.name = "MonumentErrorBanner"
		err_card.add_theme_stylebox_override(&"panel", Illustrated.recess(Color("#F5E2BC"), Illustrated.CINNABAR, 1, 8.0, 3))
		_into.add_child(err_card)
		var ecol := VBoxContainer.new()
		ecol.add_theme_constant_override("separation", 6)
		err_card.add_child(ecol)
		var elbl := Label.new()
		var err_detail: String = str(gp.get("error", ""))
		elbl.text = _t("ui.abode.monument.load_error") + ((" (%s)" % err_detail) if err_detail != "" else "")
		elbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		elbl.add_theme_color_override(&"font_color", Illustrated.CINNABAR)
		elbl.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
		ecol.add_child(elbl)
		var rbtn := Button.new()
		rbtn.name = "MonumentRetryBtn"
		rbtn.text = _t("ui.common.retry")
		rbtn.custom_minimum_size = Vector2(88, 32)
		rbtn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		rbtn.pressed.connect(func():
			monument_retry_requested.emit()
			if monument_retry_callback.is_valid():
				var fresh: Variant = monument_retry_callback.call()
				if fresh is Dictionary:
					view["great_project"] = fresh
					_rebuild())
		ecol.add_child(rbtn)
		return

	# Dedicated slot disclosure (always shown across States 1-3)
	var slot_lbl := Label.new()
	slot_lbl.name = "MonumentSlotNote"
	slot_lbl.text = _t("ui.abode.monument.slot_note")
	slot_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	slot_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot_lbl.add_theme_font_size_override(&"font_size", 12 if is_compact_height() else 13)
	slot_lbl.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.85))
	_into.add_child(slot_lbl)

	var here: bool = bool(gp.get("here", v.get("here", false)))
	var away_locked: bool = bool(gp.get("away_locked", not here))
	var look_locked: bool = locked or bool(gp.get("look_only_locked", false))
	var prov_busy: bool = bool(gp.get("province_project_busy", false))
	var unlocked: bool = bool(gp.get("unlocked", false))
	var grade_drop: bool = bool(gp.get("grade_drop_parity_active", false))

	# Persistent amber Grade-Drop Parity banner (AC-AB-GP-04(b))
	if grade_drop:
		var gd_card := PanelContainer.new()
		gd_card.name = "MonumentGradeDropBanner"
		gd_card.focus_mode = Control.FOCUS_ALL
		gd_card.add_theme_stylebox_override(&"panel", Illustrated.recess(Color("#F2E4C2"), Color("#6E4600"), 1, 7.0, 3))
		_into.add_child(gd_card)
		var gdl := Label.new()
		gdl.text = "[!] " + _t("ui.abode.monument.grade_drop_banner")
		gdl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		gdl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gdl.add_theme_font_size_override(&"font_size", 13)
		gdl.add_theme_color_override(&"font_color", Color("#6E4600"))
		gd_card.add_child(gdl)
		TooltipLayer.set_tip(gd_card, {"title": _t("ui.abode.monument.section_title"), "summary": _t("ui.abode.monument.grade_drop_banner")})

	var rec_v: Variant = gp.get("record", null)
	var has_rec: bool = (rec_v is Dictionary) and not (rec_v as Dictionary).is_empty() and (str((rec_v as Dictionary).get("kind", "")) != "" or str((rec_v as Dictionary).get("work_phase", "idle")) != "idle")
	if has_rec:
		_build_monument_active(gp, rec_v as Dictionary, away_locked, look_locked, prov_busy)
	elif not unlocked:
		_build_monument_locked(v, gp)
	else:
		_build_monument_unlocked(gp, away_locked, look_locked, prov_busy)


func _build_monument_locked(v: Dictionary, gp: Dictionary) -> void:
	var home_kind: String = str(gp.get("home_kind", v.get("kind", "")))
	var is_sect_seat: bool = bool(gp.get("is_founded_sect_seat", false))
	# State 1A: Rented / Bought Residence or Starting Room
	if home_kind != "abode" and not is_sect_seat:
		var res_lbl := Label.new()
		res_lbl.name = "MonumentLockedResidence"
		res_lbl.text = _t("ui.abode.monument.locked_residence")
		res_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		res_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		res_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
		_into.add_child(res_lbl)
		return

	# State 1B: Pre-qualifying Cave Abode -> 2-row live checklist + [Raise Grade] jump
	var req: Dictionary = Dictionary(gp.get("req", {}))
	var g: int = int(req.get("grade", gp.get("abode_grade", v.get("grade", 1))))
	var g_min: int = int(req.get("grade_min", 4))
	var g_ok: bool = bool(req.get("grade_ok", g >= g_min))
	var dens: float = float(req.get("density", gp.get("active_density", 0.0)))
	var d_min: float = float(req.get("density_min", 1.5))
	var d_ok: bool = bool(req.get("density_ok", dens + 1e-9 >= d_min))
	var raise_ok: bool = bool(req.get("raise_grade_enabled", false))
	var raise_why_k: String = str(req.get("raise_grade_reason_key", ""))

	var chk := PanelContainer.new()
	chk.name = "MonumentChecklist"
	chk.add_theme_stylebox_override(&"panel", Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 7.0, 3))
	_into.add_child(chk)
	var ccol := VBoxContainer.new()
	ccol.add_theme_constant_override("separation", 5)
	chk.add_child(ccol)

	var row1 := HFlowContainer.new()
	row1.add_theme_constant_override("h_separation", 8)
	row1.add_theme_constant_override("v_separation", 4)
	ccol.add_child(row1)
	var r1_lbl := Label.new()
	r1_lbl.name = "MonumentReqGrade"
	r1_lbl.text = ("✓ " if g_ok else "✗ ") + _t("ui.abode.monument.req_grade", {"grade": g, "min_grade": g_min})
	r1_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r1_lbl.add_theme_color_override(&"font_color", Color("#14523B") if g_ok else Illustrated.CINNABAR)
	row1.add_child(r1_lbl)
	var rjump := Button.new()
	rjump.name = "MonumentRaiseGradeJump"
	rjump.text = _t("ui.abode.monument.raise_grade_jump")
	rjump.custom_minimum_size = Vector2(96, 32)
	rjump.disabled = (not raise_ok) and (raise_why_k != "")
	if rjump.disabled and raise_why_k != "":
		TooltipLayer.set_tip(rjump, {"title": rjump.text, "summary": _gp_resolve(raise_why_k, raise_why_k)})
	rjump.pressed.connect(func():
		jump_to("home")
		var rg: Control = find_child("RaiseGrade", true, false) as Control
		if rg != null and is_instance_valid(rg):
			focus_later(rg))
	_style_disabled_button(rjump)
	row1.add_child(rjump)

	var r2_lbl := Label.new()
	r2_lbl.name = "MonumentReqDensity"
	r2_lbl.focus_mode = Control.FOCUS_ALL
	r2_lbl.text = ("✓ " if d_ok else "✗ ") + _t("ui.abode.monument.req_density", {
		"density": _loc().fmt.format_decimal(dens, 2),
		"min_density": _loc().fmt.format_decimal(d_min, 2),
	})
	r2_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r2_lbl.add_theme_color_override(&"font_color", Color("#14523B") if d_ok else Illustrated.CINNABAR)
	TooltipLayer.set_tip(r2_lbl, {"title": _t("ui.abode.density_at_home"), "summary": _t("gp.refusal.grade_or_density_low")})
	ccol.add_child(r2_lbl)

	var r3_lbl := Label.new()
	r3_lbl.name = "MonumentReqSect"
	r3_lbl.text = _t("ui.abode.monument.req_sect", {"status": _t("ui.common.yes") if is_sect_seat else _t("ui.common.no")})
	r3_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r3_lbl.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.84))
	ccol.add_child(r3_lbl)

	var lock_note := Label.new()
	lock_note.name = "MonumentLockRefusal"
	lock_note.text = _t("gp.refusal.grade_or_density_low")
	lock_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lock_note.add_theme_font_size_override(&"font_size", 12)
	lock_note.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.78))
	ccol.add_child(lock_note)


func _build_monument_unlocked(gp: Dictionary, away_locked: bool, look_locked: bool, prov_busy: bool) -> void:
	var candidates: Array = Array(gp.get("candidate_kinds", []))
	if candidates.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.name = "MonumentEmptyTerrain"
		empty_lbl.text = _t("ui.abode.monument.empty_terrain")
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		empty_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
		_into.add_child(empty_lbl)
		return

	var toggle_btn := Button.new()
	toggle_btn.name = "MonumentPickerToggle"
	toggle_btn.text = _t("ui.abode.monument.btn_commission") + (" ▲" if _monument_picker_open else " ▾")
	toggle_btn.custom_minimum_size = Vector2(0, 32)
	toggle_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	toggle_btn.pressed.connect(func():
		_monument_picker_open = not _monument_picker_open
		if not _monument_picker_open:
			_armed = {}
		_rebuild())
	_trigger_btns["monument_picker_toggle"] = toggle_btn
	_into.add_child(toggle_btn)

	if not _monument_picker_open:
		return

	var picker := VBoxContainer.new()
	picker.name = "MonumentCandidatePicker"
	picker.add_theme_constant_override("separation", 6)
	_into.add_child(picker)

	var lock_reason_k: String = ""
	if look_locked:
		lock_reason_k = "gp.refusal.look_only_lock"
	elif away_locked:
		lock_reason_k = "gp.refusal.away"
	elif prov_busy:
		lock_reason_k = "gp.refusal.province_project_busy"

	var earth_pct: int = int(roundf(float(gp.get("tho_cut", 0.0)) * 100.0))
	for raw_c in candidates:
		if not (raw_c is Dictionary):
			continue
		var cd: Dictionary = raw_c as Dictionary
		var ck: String = str(cd.get("kind", ""))
		var cname: String = _gp_display_title(cd)
		var maint: String = str(cd.get("maintenance", "permanent"))
		var s1_cost: int = int(cd.get("stage1_cost", 0))
		var s1_seas: int = int(cd.get("stage1_seasons", 1))
		var s1_up: int = int(cd.get("stage1_upkeep", 0))
		var perk_nm: String = _gp_resolve(str(cd.get("perk_name", "")), "")
		var perk_desc: String = _gp_resolve(str(cd.get("perk_desc", "")), "")

		var ccard := PanelContainer.new()
		ccard.name = "MonumentCand_" + ck
		ccard.add_theme_stylebox_override(&"panel", Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 7.0, 3))
		picker.add_child(ccard)
		var ccol := VBoxContainer.new()
		ccol.add_theme_constant_override("separation", 4)
		ccard.add_child(ccol)

		var head_flow := HFlowContainer.new()
		head_flow.add_theme_constant_override("h_separation", 6)
		head_flow.add_theme_constant_override("v_separation", 3)
		ccol.add_child(head_flow)
		var nm_lbl := Label.new()
		nm_lbl.text = "%s · %s" % [cname, _t("ui.province.gp.stage_label", {"stage": 0, "max_stages": int(cd.get("max_stages", 2))})]
		nm_lbl.theme_type_variation = &"HeadingLabel"
		nm_lbl.add_theme_font_size_override(&"font_size", 14)
		nm_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
		head_flow.add_child(nm_lbl)
		if maint == "upkept":
			head_flow.add_child(_gp_pill("❖ " + _t("gp.maintenance.upkept"), Color("#5E4316")))
		else:
			head_flow.add_child(_gp_pill("◆ " + _t("gp.maintenance.permanent"), Color("#14523B")))

		var cost_lbl := Label.new()
		cost_lbl.focus_mode = Control.FOCUS_ALL
		cost_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var up_txt: String = _t("ui.abode.monument.upkeep_earth_line", {"upkeep": _fmt_int(s1_up), "earth_pct": earth_pct}) if maint == "upkept" else _t("ui.province.gp.upkeep_permanent")
		cost_lbl.text = "%s LT (%d) · %s" % [_fmt_int(s1_cost), s1_seas, up_txt]
		cost_lbl.add_theme_font_size_override(&"font_size", 13)
		cost_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
		TooltipLayer.set_tip(cost_lbl, structured_breakdown_tip(cname, cd.get("cost_breakdown", {}), up_txt, _loc()))
		ccol.add_child(cost_lbl)

		if perk_nm != "":
			var pk_lbl := Label.new()
			pk_lbl.focus_mode = Control.FOCUS_ALL
			pk_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			pk_lbl.text = "✦ %s — %s" % [perk_nm, perk_desc]
			pk_lbl.add_theme_font_size_override(&"font_size", 12)
			pk_lbl.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.84))
			TooltipLayer.set_tip(pk_lbl, structured_breakdown_tip(perk_nm, cd.get("perk_breakdown", {}), perk_desc, _loc()))
			ccol.add_child(pk_lbl)

		var ckey: String = "mon_commission:" + ck
		if str(_armed.get("key", "")) == ckey:
			_confirm_rows(ccol)
		else:
			var brow := HBoxContainer.new()
			brow.add_theme_constant_override("separation", 6)
			ccol.add_child(brow)
			var cbtn := Button.new()
			cbtn.name = "MonumentCommission_" + ck
			cbtn.text = _t("ui.abode.monument.btn_commission")
			cbtn.custom_minimum_size = Vector2(0, 32)
			cbtn.disabled = lock_reason_k != ""
			if lock_reason_k != "":
				var rtxt: String = _gp_resolve(lock_reason_k, lock_reason_k)
				cbtn.accessibility_name = "%s: %s" % [cbtn.text, rtxt]
				TooltipLayer.set_tip(cbtn, {"title": cbtn.text, "summary": rtxt})
			else:
				cbtn.theme_type_variation = &"CommitButton"
				TooltipLayer.set_tip(cbtn, structured_breakdown_tip(cname, cd.get("cost_breakdown", {}), "", _loc()))
			cbtn.pressed.connect(_arm.bind({
				"key": ckey,
				"action": "commission_own_great_project",
				"args": [ck],
				"text": _t("ui.province.gp.work_start.confirm_prompt", {"project": cname, "cost": _fmt_int(s1_cost), "seasons": s1_seas}),
				"confirm_label": _t("ui.dao_do.confirm"),
				"return_key": ckey,
				"keep_chooser": true,
			}))
			_style_disabled_button(cbtn)
			_trigger_btns[ckey] = cbtn
			brow.add_child(cbtn)
			if lock_reason_k != "":
				var lb: PanelContainer = lock_badge({"title": cbtn.text, "summary": _gp_resolve(lock_reason_k, lock_reason_k)}, _loc())
				brow.add_child(lb)
				cbtn.set_meta(&"lock_badge", lb)
				var rlbl := Label.new()
				rlbl.text = _gp_resolve(lock_reason_k, lock_reason_k)
				rlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				rlbl.add_theme_font_size_override(&"font_size", 12)
				rlbl.add_theme_color_override(&"font_color", Illustrated.CINNABAR)
				ccol.add_child(rlbl)


## Resolves the stage-reactive panoramic monument banner path (fallback <kind>.png) strictly via ResourceLoader.
static func monument_banner_path(kind: String, stage: int, standing_state: String = "intact") -> String:
	return ProvinceWindow.great_project_banner_path(kind, stage, standing_state)


func _build_monument_stage_medallions(rec: Dictionary, parent: Control) -> HBoxContainer:
	var kind_s: String = str(rec.get("kind", ""))
	var stage: int = int(rec.get("stage", 0))
	var max_stages: int = int(rec.get("max_stages", 0))
	var eff_stage: int = int(rec.get("effective_stage", 0))
	var refinement: int = int(rec.get("refinement", 0))
	var ss: String = str(rec.get("standing_state", "unbuilt"))
	var damaged_s: int = int(rec.get("damaged_stage", 0))
	var wp: String = str(rec.get("work_phase", "idle"))
	var wm: String = str(rec.get("work_mode", ""))
	var compact_h: bool = is_compact_height()
	var perk_nm: String = _gp_resolve(str(rec.get("perk_name", "gp.kind.%s.perk_name" % kind_s)), kind_s) if kind_s != "" else ""
	var perk_desc: String = _gp_resolve(str(rec.get("perk_desc", "gp.kind.%s.perk_desc" % kind_s)), "") if kind_s != "" else ""
	var lever_lines: Array[String] = []
	for raw_lv in Array(rec.get("lever_breakdowns", [])):
		if raw_lv is Dictionary:
			var lvd: Dictionary = raw_lv as Dictionary
			var lnm: String = _gp_resolve(str(lvd.get("label_key", "")), str(lvd.get("label", "")))
			var lval: String = str(lvd.get("value_text", ""))
			if lnm != "":
				lever_lines.append(("%s: %s" % [lnm, lval]) if lval != "" else lnm)

	var row := HBoxContainer.new()
	row.name = "MonumentStageMedallions"
	row.add_theme_constant_override("separation", 4 if compact_h else 5)
	parent.add_child(row)
	var diam: int = 24 if compact_h else 28
	for si in range(1, max_stages + 1):
		var med := PanelContainer.new()
		med.name = "MonumentStageMedallion_%d" % si
		med.custom_minimum_size = Vector2(diam, diam)
		med.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		med.focus_mode = Control.FOCUS_ALL
		med.mouse_filter = Control.MOUSE_FILTER_STOP
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(diam / 2)
		sb.set_content_margin_all(0.0)
		var fg_c: Color = Color("#C4B38B")
		var status_s: String = _t("gp.state.unbuilt")
		if ss == "damaged" and si == damaged_s:
			sb.bg_color = Color("#4D1515")
			sb.border_color = Color("#E05347")
			sb.set_border_width_all(2)
			fg_c = Illustrated.BONE
			status_s = _t("gp.state.damaged")
		elif wp in ["funding", "building"] and wm == "stage" and si == stage + 1:
			sb.bg_color = Color("#16325C")
			sb.border_color = Color("#74B8F5")
			sb.set_border_width_all(2)
			fg_c = Color("#EBF5FF")
			status_s = _t("gp.work." + wp)
		elif si <= eff_stage:
			sb.bg_color = Color("#5E4316")
			sb.border_color = Color("#F0CF78")
			sb.set_border_width_all(2)
			fg_c = Color("#FFF4D2")
			status_s = _t("gp.state.intact")
		elif ss == "unpaid" and si <= stage:
			sb.bg_color = Color("#312418")
			sb.border_color = Illustrated.BRASS_DIM
			sb.set_border_width_all(2)
			fg_c = Color("#C9B48C")
			status_s = _t("gp.state.unpaid")
		else:
			sb.bg_color = Color("#1A120D")
			sb.border_color = Color("#5E4930")
			sb.set_border_width_all(1)
			fg_c = Color("#9B8667")
		med.add_theme_stylebox_override(&"panel", sb)
		var num_l := Label.new()
		num_l.text = str(si)
		num_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		num_l.add_theme_font_size_override(&"font_size", 11 if compact_h else 12)
		num_l.add_theme_color_override(&"font_color", fg_c)
		num_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		med.add_child(num_l)
		var sk: String = "gp.kind.%s.stage.%d" % [kind_s, si]
		var st_title: String = _gp_resolve(sk, _t("ui.province.gp.stage_label", {"stage": si, "max_stages": max_stages}))
		var tip_lines: Array[String] = lever_lines.duplicate()
		if si == max_stages and perk_nm != "":
			tip_lines.append("✦ %s — %s" % [perk_nm, perk_desc])
		med.accessibility_name = "%s (%s)" % [st_title, status_s]
		TooltipLayer.set_tip(med, {
			"title": "%d. %s" % [si, st_title],
			"fact": status_s,
			"summary": perk_desc if si == max_stages else "",
			"lines": tip_lines,
		})
		row.add_child(med)
	if refinement >= 1:
		var seal := PanelContainer.new()
		seal.name = "MonumentRefinementSeal"
		seal.custom_minimum_size = Vector2(diam + 4, diam)
		seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		seal.focus_mode = Control.FOCUS_ALL
		seal.mouse_filter = Control.MOUSE_FILTER_STOP
		var rsb := StyleBoxFlat.new()
		rsb.bg_color = Color("#6E4B12")
		rsb.border_color = Color("#F5D67B")
		rsb.set_border_width_all(2)
		rsb.set_corner_radius_all(diam / 2)
		rsb.content_margin_left = 5.0
		rsb.content_margin_right = 5.0
		seal.add_theme_stylebox_override(&"panel", rsb)
		var rl := Label.new()
		rl.text = "+%d" % refinement
		rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		rl.add_theme_font_size_override(&"font_size", 11 if compact_h else 12)
		rl.add_theme_color_override(&"font_color", Color("#FFF8DF"))
		rl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		seal.add_child(rl)
		TooltipLayer.set_tip(seal, {
			"title": "%s +%d" % [_t("gp.work.refinement"), refinement],
			"fact": "+%d" % refinement,
			"lines": lever_lines,
		})
		row.add_child(seal)
	return row


func _build_monument_active(gp: Dictionary, rec: Dictionary, away_locked: bool, look_locked: bool, prov_busy: bool) -> void:
	var pid: String = str(rec.get("place_id", ""))
	var kind_s: String = str(rec.get("kind", ""))
	var maint: String = str(rec.get("maintenance", "permanent"))
	var stage: int = int(rec.get("stage", 0))
	var max_stages: int = int(rec.get("max_stages", 0))
	var refinement: int = int(rec.get("refinement", 0))
	var eff_stage: int = int(rec.get("effective_stage", 0))
	var ss: String = str(rec.get("standing_state", "unbuilt"))
	var unpaid_s: int = int(rec.get("unpaid_seasons", 0))
	var ruin_s: int = int(rec.get("ruin_seasons", 4))
	var damaged_s: int = int(rec.get("damaged_stage", 0))
	var wp: String = str(rec.get("work_phase", "idle"))
	var wm: String = str(rec.get("work_mode", ""))
	var seas_left: int = int(rec.get("seasons_left", 0))
	var title_s: String = _gp_display_title(rec)
	var is_sect_seat: bool = bool(gp.get("is_founded_sect_seat", false))
	var holder_lbl_txt: String = _t("ui.abode.monument.holder_sect_seat", {"sect": str(rec.get("holder_name", ""))}) if is_sect_seat else _t("ui.abode.monument.holder_own_ground")
	var earth_pct: int = int(roundf(float(gp.get("tho_cut", 0.0)) * 100.0))
	var compact_h: bool = is_compact_height()

	var card := PanelContainer.new()
	card.name = "MonumentActiveCard"
	card.add_theme_stylebox_override(&"panel", Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 7.0, 3))
	_into.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 5)
	card.add_child(col)

	# Carved 3-band Monument Banner: Title & pills ABOVE art -> 100% unobstructed pure artwork -> Stage medallions BELOW art.
	var banner := PanelContainer.new()
	banner.name = "MonumentBanner"
	banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var b_edge: Color = Illustrated.CINNABAR if ss == "damaged" else (Illustrated.BRASS_DIM if ss == "unpaid" else Illustrated.BRASS)
	banner.add_theme_stylebox_override(&"panel", Illustrated.box(Color("#1A110B"), b_edge, 2, 0.0, 3))
	col.add_child(banner)

	var banner_col := VBoxContainer.new()
	banner_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	banner_col.add_theme_constant_override("separation", 0)
	banner.add_child(banner_col)

	# Band 1 (Top Header Bar, ABOVE art): Monument Title + Maintenance Pill + Holder label.
	var top_bar := PanelContainer.new()
	top_bar.name = "MonumentBannerHeader"
	top_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color("#261710")
	tsb.border_color = Color(b_edge, 0.85)
	tsb.border_width_bottom = 1
	tsb.content_margin_left = 8.0
	tsb.content_margin_right = 8.0
	tsb.content_margin_top = 4.0 if compact_h else 5.0
	tsb.content_margin_bottom = 4.0 if compact_h else 5.0
	top_bar.add_theme_stylebox_override(&"panel", tsb)
	banner_col.add_child(top_bar)

	var hflow := HFlowContainer.new()
	hflow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hflow.add_theme_constant_override("h_separation", 6)
	hflow.add_theme_constant_override("v_separation", 3)
	top_bar.add_child(hflow)
	var tlbl := Label.new()
	tlbl.name = "MonumentTitle"
	tlbl.text = title_s
	tlbl.theme_type_variation = &"HeadingLabel"
	tlbl.add_theme_font_size_override(&"font_size", 14 if compact_h else 15)
	tlbl.add_theme_color_override(&"font_color", Color("#F6EAD0"))
	hflow.add_child(tlbl)
	if maint == "upkept":
		hflow.add_child(_gp_pill("❖ " + _t("gp.maintenance.upkept"), Color("#5E4316")))
	else:
		hflow.add_child(_gp_pill("◆ " + _t("gp.maintenance.permanent"), Color("#14523B")))
	var hlbl := Label.new()
	hlbl.text = holder_lbl_txt
	hlbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hlbl.add_theme_font_size_override(&"font_size", 12)
	hlbl.add_theme_color_override(&"font_color", Color(Illustrated.BONE, 0.85))
	hflow.add_child(hlbl)

	# Band 2 (Middle Pure Artwork — 100% unobstructed panoramic painting, ZERO overlaid text/boxes/medallions!)
	var art_box := Control.new()
	art_box.name = "MonumentBannerArtBox"
	art_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	art_box.custom_minimum_size = Vector2(0, 136 if compact_h else 144)
	art_box.clip_contents = true
	banner_col.add_child(art_box)

	var art_rect := TextureRect.new()
	art_rect.name = "MonumentBannerArt"
	art_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	art_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art_rect.texture = ProvinceWindow.great_project_banner_texture(kind_s, stage, ss)
	if ss == "unpaid":
		art_rect.modulate = Color(0.76, 0.68, 0.54, 1.0)
	elif ss == "damaged":
		art_rect.modulate = Color(0.76, 0.58, 0.56, 1.0)
	art_box.add_child(art_rect)

	if ss == "damaged":
		var dmg_tint := ColorRect.new()
		dmg_tint.name = "MonumentDamagedVignette"
		dmg_tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		dmg_tint.color = Color(0.38, 0.09, 0.08, 0.16)
		dmg_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art_box.add_child(dmg_tint)

	# Band 3 (Bottom Control Bar, DIRECTLY BELOW art): Circular stage medallions (1..N_k + +{R} golden seal).
	if max_stages > 0:
		var bot_bar := PanelContainer.new()
		bot_bar.name = "MonumentBannerControls"
		bot_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var bsb := StyleBoxFlat.new()
		bsb.bg_color = Color("#24160F")
		bsb.border_color = Color(b_edge, 0.85)
		bsb.border_width_top = 1
		bsb.content_margin_left = 8.0
		bsb.content_margin_right = 8.0
		bsb.content_margin_top = 4.0 if compact_h else 5.0
		bsb.content_margin_bottom = 4.0 if compact_h else 5.0
		bot_bar.add_theme_stylebox_override(&"panel", bsb)
		banner_col.add_child(bot_bar)
		_build_monument_stage_medallions(rec, bot_bar)

	# Stage Pips + +{R} + Orthogonal Pills
	var srow := HFlowContainer.new()
	srow.name = "MonumentStateRow"
	srow.focus_mode = Control.FOCUS_ALL
	srow.add_theme_constant_override("h_separation", 6)
	srow.add_theme_constant_override("v_separation", 3)
	col.add_child(srow)
	match ss:
		"unbuilt":
			srow.add_child(_gp_pill("○ " + _t("gp.state.unbuilt"), Color("#2A1A12")))
		"intact":
			srow.add_child(_gp_pill("✓ " + _t("gp.state.intact"), Color("#14523B")))
		"unpaid":
			var ubg: Color = Illustrated.CINNABAR if unpaid_s >= maxi(1, ruin_s - 1) else Color("#5E4316")
			srow.add_child(_gp_pill("[!] %s (%d/%d)" % [_t("gp.state.unpaid"), unpaid_s, ruin_s], ubg))
		"damaged":
			srow.add_child(_gp_pill("✗ %s (%d)" % [_t("gp.state.damaged"), damaged_s], Illustrated.CINNABAR))
	if wp == "funding":
		var wtxt: String = "◆ %s: %s" % [_t("gp.work.funding"), _t("gp.work." + (wm if wm != "" else "stage"))]
		srow.add_child(_gp_pill(wtxt, Color("#1F4580")))
	elif wp == "building":
		var paused_u: bool = bool(rec.get("work_paused_unpaid", false)) or ss == "unpaid"
		var btxt: String = ("[!] %s (%s, %d)" % [_t("gp.work.building"), _t("gp.state.unpaid"), seas_left]) if paused_u else ("▸ %s (%d)" % [_t("gp.work.building"), seas_left])
		srow.add_child(_gp_pill(btxt, Color("#5E4316") if paused_u else Color("#14523B")))
	else:
		srow.add_child(_gp_pill("— " + _t("gp.work.idle"), Color("#2A1A12")))

	if max_stages > 0:
		var pips_lbl := Label.new()
		pips_lbl.name = "MonumentStagePips"
		pips_lbl.text = "%s  %s" % [_t("ui.province.gp.stage_label", {"stage": stage, "max_stages": max_stages}), _gp_stage_pips(stage, max_stages, eff_stage, ss, damaged_s)]
		pips_lbl.add_theme_font_size_override(&"font_size", 13)
		pips_lbl.add_theme_color_override(&"font_color", Illustrated.GILT)
		srow.add_child(pips_lbl)
		if refinement >= 1:
			srow.add_child(_gp_pill("+%d" % refinement, Color("#2A1A12")))

	# Unpaid Upkept warning banner
	if ss == "unpaid":
		var ucard := PanelContainer.new()
		ucard.name = "MonumentUnpaidBanner"
		ucard.add_theme_stylebox_override(&"panel", Illustrated.recess(Color("#F5E2BC"), Illustrated.CINNABAR, 1, 6.0, 3))
		col.add_child(ucard)
		var ulbl := Label.new()
		ulbl.text = "[!] " + _t("ui.abode.monument.unpaid_banner", {"unpaid": unpaid_s, "ruin": ruin_s})
		ulbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ulbl.add_theme_font_size_override(&"font_size", 12)
		ulbl.add_theme_color_override(&"font_color", Illustrated.CINNABAR)
		ulbl.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
		ucard.add_child(ulbl)

	# Levers & Signature Perk (Breakdown.to_dict().steps)
	for raw_lv in Array(rec.get("lever_breakdowns", [])):
		if not (raw_lv is Dictionary):
			continue
		var lvd: Dictionary = raw_lv as Dictionary
		var lnm: String = _gp_resolve(str(lvd.get("label_key", "")), str(lvd.get("label", "")))
		var lval: String = str(lvd.get("value_text", ""))
		var ll := Label.new()
		ll.focus_mode = Control.FOCUS_ALL
		ll.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ll.text = ("%s: %s" % [lnm, lval]) if lval != "" else lnm
		ll.add_theme_font_size_override(&"font_size", 13)
		ll.add_theme_color_override(&"font_color", Illustrated.INK)
		TooltipLayer.set_tip(ll, structured_breakdown_tip(lnm, lvd.get("breakdown", lvd), "", _loc()))
		col.add_child(ll)

	if kind_s != "":
		var pnm: String = _gp_resolve(str(rec.get("perk_name", "gp.kind.%s.perk_name" % kind_s)), kind_s)
		var pdesc: String = _gp_resolve(str(rec.get("perk_desc", "gp.kind.%s.perk_desc" % kind_s)), "")
		var pl := Label.new()
		pl.name = "MonumentPerkLine"
		pl.focus_mode = Control.FOCUS_ALL
		pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		pl.add_theme_font_size_override(&"font_size", 13)
		if bool(rec.get("perk_unlocked", false)):
			pl.text = "✦ %s — %s" % [pnm, pdesc]
			pl.add_theme_color_override(&"font_color", Color("#14523B"))
		else:
			pl.text = "◈ " + _t("ui.province.gp.perk_locked", {"max_stages": max_stages, "perk_name": pnm})
			pl.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.82))
		TooltipLayer.set_tip(pl, structured_breakdown_tip(pnm, rec.get("perk_breakdown", {}), pdesc, _loc()))
		col.add_child(pl)

		# Earth-discounted F2 seasonal upkeep line
		var upl := Label.new()
		upl.name = "MonumentUpkeepLine"
		upl.focus_mode = Control.FOCUS_ALL
		upl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		upl.add_theme_font_size_override(&"font_size", 13)
		upl.add_theme_color_override(&"font_color", Illustrated.INK)
		if maint == "upkept":
			var up_tot: int = int(rec.get("upkeep_season", 0))
			upl.text = _t("ui.abode.monument.upkeep_earth_line", {"upkeep": _fmt_int(up_tot), "earth_pct": earth_pct})
			TooltipLayer.set_tip(upl, structured_breakdown_tip(_t("gp.maintenance.upkept"), rec.get("upkeep_breakdown", {}), upl.text, _loc()))
		else:
			upl.text = _t("ui.province.gp.upkeep_permanent")
			TooltipLayer.set_tip(upl, {"title": _t("gp.maintenance.permanent"), "summary": _t("ui.province.gp.upkeep_permanent")})
		col.add_child(upl)

	# Work Phase Body: Funding Pool Stepper / Building Countdown / Idle Next Work Order
	if wp == "funding":
		_build_monument_pledge_stepper(rec, col, away_locked, look_locked)
	elif wp == "building":
		var bl := Label.new()
		bl.name = "MonumentBuildCountdown"
		bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bl.add_theme_font_size_override(&"font_size", 13)
		bl.add_theme_color_override(&"font_color", Color("#6E4600") if ss == "unpaid" else Color("#14523B"))
		bl.text = "%s (%d) · %s" % [_t("gp.work.building"), seas_left, _t("ui.province.gp.lag_note")]
		col.add_child(bl)
	else:
		_build_monument_next_work(rec, col, away_locked, look_locked, prov_busy)


func _build_monument_pledge_stepper(rec: Dictionary, parent: Control, away_locked: bool, look_locked: bool) -> void:
	var pid: String = str(rec.get("place_id", ""))
	var t_cost: int = int(rec.get("target_cost", 0))
	var p_lt: int = int(rec.get("pool_lt", 0))
	var rem_lt: int = int(rec.get("rem_lt", maxi(0, t_cost - p_lt)))
	var pct: int = int(floor(float(p_lt) * 100.0 / float(maxi(1, t_cost))))
	var pool_txt: String = _t("ui.abode.monument.pool_label", {"pool": _fmt_int(p_lt), "target": _fmt_int(t_cost), "pct": pct})
	parent.add_child(_gp_pool_bar(p_lt, t_cost, pool_txt))
	var pl := Label.new()
	pl.name = "MonumentPoolLabel"
	pl.text = pool_txt
	pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pl.add_theme_font_size_override(&"font_size", 13)
	pl.add_theme_color_override(&"font_color", Illustrated.INK)
	parent.add_child(pl)

	if rem_lt <= 0:
		return

	var base_min: int = maxi(1, int(rec.get("min_pledge", 100)))
	var min_allowed: int = mini(rem_lt, base_min)
	var player_lt: int = int(rec.get("player_linh_thach", 0))
	var max_allowed: int = mini(rem_lt, player_lt)
	var lock_reason_k: String = ""
	if look_locked:
		lock_reason_k = "gp.refusal.look_only_lock"
	elif away_locked:
		lock_reason_k = "gp.refusal.away"
	var can_pledge: bool = lock_reason_k == "" and bool(rec.get("can_pledge", true)) and max_allowed >= min_allowed

	var tog_btn := Button.new()
	tog_btn.name = "MonumentPledgeToggle"
	tog_btn.text = _t("ui.province.gp.pledge.btn") + (" ▲" if _monument_pledge_open else " ▾")
	tog_btn.custom_minimum_size = Vector2(96, 32)
	tog_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tog_btn.pressed.connect(func():
		_monument_pledge_open = not _monument_pledge_open
		if not _monument_pledge_open:
			_armed = {}
		_rebuild())
	_trigger_btns["monument_pledge_toggle"] = tog_btn
	parent.add_child(tog_btn)

	if not _monument_pledge_open:
		return

	var stepper := PanelContainer.new()
	stepper.name = "MonumentPledgeStepper"
	stepper.add_theme_stylebox_override(&"panel", Illustrated.recess(Color("#EDE1BE"), Illustrated.BRASS, 1, 7.0, 3))
	parent.add_child(stepper)
	var scol := VBoxContainer.new()
	scol.add_theme_constant_override("separation", 5)
	stepper.add_child(scol)

	var eff_max: int = maxi(min_allowed, max_allowed)
	var cur_amt: int = clampi(_monument_pledge_amount if _monument_pledge_amount > 0 else min_allowed, min_allowed, eff_max)
	_monument_pledge_amount = cur_amt

	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 4)
	scol.add_child(srow)
	var minus_b := Button.new()
	minus_b.name = "MonumentPledgeMinus"
	minus_b.text = "−"
	minus_b.custom_minimum_size = Vector2(32, 32)
	minus_b.disabled = not can_pledge
	srow.add_child(minus_b)
	var spin := SpinBox.new()
	spin.name = "MonumentPledgeSpin"
	spin.min_value = float(min_allowed)
	spin.max_value = float(eff_max)
	spin.step = 1.0
	spin.rounded = true
	spin.value = float(cur_amt)
	spin.editable = can_pledge
	spin.custom_minimum_size = Vector2(100, 32)
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sle: LineEdit = spin.get_line_edit()
	if sle != null:
		sle.context_menu_enabled = false
		sle.add_theme_color_override(&"font_color", Illustrated.INK)
		sle.add_theme_color_override(&"font_uneditable_color", DISABLED_BTN_TEXT)
	srow.add_child(spin)
	var plus_b := Button.new()
	plus_b.name = "MonumentPledgePlus"
	plus_b.text = "+"
	plus_b.custom_minimum_size = Vector2(32, 32)
	plus_b.disabled = not can_pledge
	srow.add_child(plus_b)

	# Wrapping preset chips: [Min] [+1,000] [+10,000] [Fill Pool]
	var presets := HFlowContainer.new()
	presets.name = "MonumentPledgePresets"
	presets.add_theme_constant_override("h_separation", 4)
	presets.add_theme_constant_override("v_separation", 4)
	scol.add_child(presets)
	var b_min := Button.new()
	b_min.name = "MonumentPresetMin"
	b_min.text = _t("ui.province.gp.pledge.preset_min")
	b_min.custom_minimum_size = Vector2(44, 32)
	b_min.disabled = not can_pledge
	b_min.pressed.connect(func(): spin.value = float(min_allowed))
	presets.add_child(b_min)

	var b_1k := Button.new()
	b_1k.name = "MonumentPreset1k"
	b_1k.text = "+" + _fmt_int(1000)
	b_1k.custom_minimum_size = Vector2(60, 32)
	b_1k.disabled = not can_pledge
	b_1k.pressed.connect(func(): spin.value = float(clampi(int(round(spin.value)) + 1000, min_allowed, max_allowed)))
	presets.add_child(b_1k)

	var b_10k := Button.new()
	b_10k.name = "MonumentPreset10k"
	b_10k.text = "+" + _fmt_int(10000)
	b_10k.custom_minimum_size = Vector2(68, 32)
	b_10k.disabled = not can_pledge
	b_10k.pressed.connect(func(): spin.value = float(clampi(int(round(spin.value)) + 10000, min_allowed, max_allowed)))
	presets.add_child(b_10k)

	var b_fill := Button.new()
	b_fill.name = "MonumentPresetFill"
	b_fill.text = _t("ui.province.gp.pledge.preset_finish")
	b_fill.custom_minimum_size = Vector2(72, 32)
	b_fill.disabled = (not can_pledge) or (player_lt < rem_lt)
	b_fill.pressed.connect(func(): spin.value = float(rem_lt))
	presets.add_child(b_fill)

	var preview_lbl := Label.new()
	preview_lbl.name = "MonumentPledgePreview"
	preview_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview_lbl.add_theme_font_size_override(&"font_size", 13)
	preview_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
	preview_lbl.accessibility_live = AccessibilityServer.LIVE_POLITE
	scol.add_child(preview_lbl)

	var pkey: String = "mon_pledge:" + pid
	var arm_btn: Button = null
	if str(_armed.get("key", "")) == pkey:
		_confirm_rows(scol)
	else:
		var prow := HBoxContainer.new()
		prow.add_theme_constant_override("separation", 6)
		scol.add_child(prow)
		arm_btn = Button.new()
		arm_btn.name = "MonumentPledgeArm"
		arm_btn.custom_minimum_size = Vector2(0, 32)
		arm_btn.disabled = not can_pledge
		if can_pledge:
			arm_btn.theme_type_variation = &"CommitButton"
		var eff_ref: String = lock_reason_k if lock_reason_k != "" else ("gp.refusal.insufficient_stones" if not can_pledge else "")
		if eff_ref != "":
			var rtxt: String = _gp_resolve(eff_ref, eff_ref)
			arm_btn.accessibility_name = "%s: %s" % [_t("ui.province.gp.pledge.btn"), rtxt]
			TooltipLayer.set_tip(arm_btn, {"title": _t("ui.province.gp.pledge.btn"), "summary": rtxt})
		var title_s: String = _gp_display_title(rec)
		arm_btn.pressed.connect(func():
			var amt_now: int = clampi(int(round(spin.value)), min_allowed, max_allowed)
			_monument_pledge_amount = amt_now
			_arm({
				"key": pkey,
				"action": "pledge_great_project",
				"args": [pid, amt_now],
				"text": _t("ui.province.gp.pledge.confirm_prompt", {"amount": _fmt_int(amt_now), "project": title_s}),
				"confirm_label": _t("ui.province.gp.pledge.confirm_btn"),
				"return_key": pkey,
				"keep_chooser": true,
			}))
		_style_disabled_button(arm_btn)
		_trigger_btns[pkey] = arm_btn
		prow.add_child(arm_btn)
		if lock_reason_k != "":
			var lb: PanelContainer = lock_badge({"title": _t("ui.province.gp.pledge.btn"), "summary": _gp_resolve(lock_reason_k, lock_reason_k)}, _loc())
			prow.add_child(lb)
			arm_btn.set_meta(&"lock_badge", lb)
		if eff_ref != "":
			var rlbl := Label.new()
			rlbl.name = "MonumentPledgeRefusal"
			rlbl.text = _gp_resolve(eff_ref, eff_ref)
			rlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			rlbl.add_theme_font_size_override(&"font_size", 12)
			rlbl.add_theme_color_override(&"font_color", Illustrated.CINNABAR)
			scol.add_child(rlbl)

	var update_preview := func(raw_val: float) -> void:
		var amt: int = clampi(int(round(raw_val)), min_allowed, eff_max)
		_monument_pledge_amount = amt
		preview_lbl.text = _t("ui.abode.monument.pledge_burn_note", {"amount": _fmt_int(amt), "remaining": _fmt_int(maxi(0, rem_lt - amt))})
		if arm_btn != null and is_instance_valid(arm_btn):
			arm_btn.text = _t("ui.abode.monument.btn_pledge", {"amount": _fmt_int(amt)})

	update_preview.call(float(cur_amt))
	spin.value_changed.connect(update_preview)
	minus_b.pressed.connect(func():
		var delta: int = 1000 if Input.is_key_pressed(KEY_SHIFT) else 100
		spin.value = float(clampi(int(round(spin.value)) - delta, min_allowed, max_allowed)))
	plus_b.pressed.connect(func():
		var delta: int = 1000 if Input.is_key_pressed(KEY_SHIFT) else 100
		spin.value = float(clampi(int(round(spin.value)) + delta, min_allowed, max_allowed)))


func _build_monument_next_work(rec: Dictionary, parent: Control, away_locked: bool, look_locked: bool, prov_busy: bool) -> void:
	var nw_v: Variant = rec.get("next_work", null)
	if not (nw_v is Dictionary) or (nw_v as Dictionary).is_empty():
		var modes: Array = Array(rec.get("start_work_modes", []))
		if not modes.is_empty() and modes[0] is Dictionary:
			nw_v = modes[0]
		else:
			return
	var nw: Dictionary = nw_v as Dictionary
	var pid: String = str(rec.get("place_id", ""))
	var rec_kind: String = str(rec.get("kind", ""))
	var wmode: String = str(nw.get("work_mode", "stage"))
	var tcost: int = int(nw.get("target_cost", 0))
	var tseas: int = int(nw.get("seasons", 1))
	var tstep: int = int(nw.get("target_step", 1))
	var btn_txt: String = ""
	if wmode == "repair":
		btn_txt = _t("ui.abode.monument.btn_repair")
	elif wmode == "refinement":
		btn_txt = _t("ui.abode.monument.btn_refine", {"refinement": tstep})
	else:
		btn_txt = _t("ui.abode.monument.btn_next_stage")

	var lock_reason_k: String = ""
	if look_locked:
		lock_reason_k = "gp.refusal.look_only_lock"
	elif away_locked:
		lock_reason_k = "gp.refusal.away"
	elif prov_busy:
		lock_reason_k = "gp.refusal.province_project_busy"
	elif not bool(nw.get("ok", true)):
		lock_reason_k = str(nw.get("reason_key", ""))

	var wkey: String = "mon_work:%s:%s" % [pid, wmode]
	if str(_armed.get("key", "")) == wkey:
		_confirm_rows(parent)
		return

	var wrow := HBoxContainer.new()
	wrow.add_theme_constant_override("separation", 6)
	parent.add_child(wrow)
	var wbtn := Button.new()
	wbtn.name = "MonumentNextWorkBtn"
	wbtn.text = btn_txt
	wbtn.custom_minimum_size = Vector2(0, 32)
	wbtn.disabled = lock_reason_k != ""
	if lock_reason_k == "":
		wbtn.theme_type_variation = &"CommitButton"
	var tip_sum: String = _gp_resolve(lock_reason_k, lock_reason_k) if lock_reason_k != "" else "%s LT (%d)" % [_fmt_int(tcost), tseas]
	TooltipLayer.set_tip(wbtn, structured_breakdown_tip(btn_txt, nw.get("cost_breakdown", {}), tip_sum, _loc()))
	# Canonical 3-arg start_great_project_work(place_id, work_mode, record.kind) (UX B1)
	wbtn.pressed.connect(_arm.bind({
		"key": wkey,
		"action": "start_great_project_work",
		"args": [pid, wmode, rec_kind],
		"text": _t("ui.province.gp.work_start.confirm_prompt", {"project": _gp_display_title(rec), "cost": _fmt_int(tcost), "seasons": tseas}),
		"confirm_label": _t("ui.dao_do.confirm"),
		"return_key": wkey,
	}))
	_style_disabled_button(wbtn)
	_trigger_btns[wkey] = wbtn
	wrow.add_child(wbtn)
	if lock_reason_k != "":
		var lb: PanelContainer = lock_badge({"title": btn_txt, "summary": _gp_resolve(lock_reason_k, lock_reason_k)}, _loc())
		wrow.add_child(lb)
		wbtn.set_meta(&"lock_badge", lb)
		var rlbl := Label.new()
		rlbl.name = "MonumentWorkRefusal"
		rlbl.text = _gp_resolve(lock_reason_k, lock_reason_k)
		rlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rlbl.add_theme_font_size_override(&"font_size", 12)
		rlbl.add_theme_color_override(&"font_color", Illustrated.CINNABAR)
		parent.add_child(rlbl)
