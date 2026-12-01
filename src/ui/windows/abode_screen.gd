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

## Optional layout height override (<= 0 reads the viewport height); used by tests and layout callers.
var layout_h: float = 0.0
var _armed: Dictionary = {}     # {action, args, text}
var _element_for: String = ""   # the share work whose element chooser is open ("" when none)


## True when compact mode is active or the viewport height is at or below [constant COMPACT_LAYOUT_H] (e.g. 1280x720).
func is_compact_height() -> bool:
	if compact:
		return true
	var vh: float = layout_h
	if vh <= 0.0 and is_inside_tree():
		vh = get_viewport_rect().size.y
	return vh > 0.0 and vh <= COMPACT_LAYOUT_H


func kind() -> String:
	return "abode"


func window_title(v: Dictionary) -> String:
	return tr("Abode") + ((": " + str(v.home_place.name)) if bool(v.get("has_home", false)) else "")


## The armed confirm's action ("" when none), for tests.
func armed() -> String:
	return str(_armed.get("action", ""))


func cancel_inline() -> bool:
	if not _armed.is_empty():
		_armed = {}
	elif _element_for != "":
		_element_for = ""
	else:
		return false
	_rebuild()
	return true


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
		return tr("locked while an event waits")
	if bool(view.get("has_home", false)) and not bool(view.get("here", false)):
		return tr("you are away: travel home to change it")
	return ""


func _build() -> void:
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
		head.text = tr("You have no home yet.")
		_build_no_home(v)
		return
	var ab: bool = str(v.get("kind", "")) == "abode"
	head.text = "%s · %s" % [str(v.home_place.name), tr("cave abode (động phủ)") if ab else (tr("starting room") if bool(v.get("origin", false)) else tr("residence"))]
	head.visible = false   # the banner carries the name and kind
	var line1 := Label.new()
	var cost_txt: String = ""
	if ab:
		cost_txt = " · " + tr("upkeep\u00a0%s linh thạch a season") % HudReadouts.stones_text(float(v.upkeep))
	elif int(v.get("rent_paid", 0)) > 0:
		cost_txt = " · " + tr("rent\u00a0%s linh thạch a season") % HudReadouts.stones_text(float(v.rent_paid))
	line1.text = tr("Grade\u00a0%d · %d\u00a0of\u00a0%d\u00a0slots") % [int(v.grade), int(v.used), int(v.slots)] + cost_txt + \
		((" · " + tr("raising to grade\u00a0%d (next season)") % int(v.pending)) if int(v.get("pending", 0)) > 0 else "")
	line1.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	TooltipLayer.set_tip(line1, {"title": tr("Grade and slots"), "summary": tr("Each work takes one slot; the grade sets the slots and prices the levels: above its free level each level costs x2 more. A cave abode pays grade upkeep each season; three unpaid seasons drop it a grade (grade 1 never falls).")})
	header.add_child(line1)
	if int(v.get("unpaid", 0)) > 0:
		header.add_child(_warning_row(tr("Upkeep unpaid for %d season(s): the abode falls a grade if it stays unpaid.") % int(v.unpaid)))
	if bool(v.get("here", false)):
		var where := Label.new()
		where.text = tr("You are here.")
		where.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		header.add_child(where)
	else:
		var away_row := HBoxContainer.new()
		away_row.name = "AwayStatusRow"
		away_row.add_theme_constant_override("separation", 6)
		var away_msg: String = tr("You are away (at %s): changes need you here.") % str(v.get("at", ""))
		away_row.add_child(lock_badge({"title": tr("Away from home"), "summary": away_msg}))
		var where := Label.new()
		where.text = away_msg
		where.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		where.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		away_row.add_child(where)
		header.add_child(away_row)
	_build_hero(v, ab)
	var works: Array = Array(v.get("works", []))
	var build_in_right: bool = works.size() <= 1
	var two: Array = _columns(build_in_right)
	_col = two[0]
	# Home
	_sec("home", tr("Home"))
	var nx: Dictionary = v.get("next", {})
	if not ab:
		_ln(tr("A residence's grade is fixed: rent or buy a better one, or open a cave abode."))
	elif nx.is_empty():
		_ln(tr("The highest grade."))
	else:
		_ln(tr("Next grade %d: %s linh thạch, %d slots, a season's work%s.") % [int(nx.grade), HudReadouts.stones_text(float(nx.cost)), int(nx.slots),
			"" if bool(nx.realm_ok) else " (" + tr("needs a higher realm") + ")"])
		if str(_armed.get("action", "")) == "raise_abode":
			_confirm_rows()
		else:
			var why: String = _away_reason()
			if why == "" and not bool(nx.realm_ok):
				why = tr("needs a higher realm")
			if why == "" and int(v.get("pending", 0)) > 0:
				why = tr("already being raised")
			_act(tr("Raise to grade %d…") % int(nx.grade), _into, why, {"action": "raise_abode", "args": [],
				"text": tr("Raise the abode to grade %d? %s linh thạch now; it takes effect next season.") % [int(nx.grade), HudReadouts.stones_text(float(nx.cost))]}).name = "RaiseGrade"
	var dens: Dictionary = v.get("density", {})
	var dl := _rw(tr("Density at home"), num(float(dens.get("total", 0.0))) + ((" (" + tr("works add %s") % num(float(dens.works)) + ")") if float(dens.get("works", 0.0)) > 0.0 else ""),
		{"title": tr("Density at home"), "fact": num(float(dens.get("total", 0.0))), "summary": tr("The qi density you cultivate in at home; the lines are the home works' layer."), "lines": Array(dens.get("lines", []))})
	dl.name = "Density"
	var leave := Button.new()
	leave.name = "Leave"
	leave.text = tr("Leave this home")
	leave.disabled = true
	leave.accessibility_name = tr("Leave this home: not in the game yet")
	TooltipLayer.set_tip(leave, {"title": tr("Leave this home"), "summary": tr("Not in the game yet: a home is left when you open, claim or rent another (cave-abode.md rule 10).")})
	leave.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_style_disabled_button(leave)
	_into.add_child(leave)
	# Works
	_col = two[1]   # the works sit in the right column
	_sec("works", tr("Works (%d)") % works.size())
	if works.any(func(w): return bool(w.dormant)):
		_into.add_child(_warning_row(tr("A slot is short, so a work sleeps. Choose which one sleeps with Sleep / Wake (the latest built sleeps by default).")))
	if works.is_empty():
		_ln(tr("none yet: build one below"))
	for w in works:
		_work_row(w)
	# Clamps
	_col = two[0]
	_sec("clamps", tr("Clamps"))
	var clamps: Array = Array(v.get("clamps", []))
	if clamps.is_empty():
		_ln(tr("none: no cap holds a gain back"))
	for c in clamps:
		# the player reads the cap in plain language; the GDD formula it comes from goes to the tooltip
		var parsed: Dictionary = format_clamp_line(str(c))
		var cl := _ln("  " + str(parsed.text))
		if str(parsed.ref) != "":
			TooltipLayer.set_tip(cl, {"title": tr("A cap holds this gain back"), "summary": tr("From cave-abode.md %s.") % str(parsed.ref)})
	# Build a work: balances into the right column below Works when works are empty or few (<= 1)
	_col = two[1] if build_in_right else two[0]
	_sec("build", tr("Build a work"))
	var cat: Array = Array(v.get("catalogue", []))
	if cat.is_empty():
		_ln(tr("Every home work is built."))
	for c in cat:
		_catalogue_row(c)
	_col = two[0]
	if not Array(v.get("rent", [])).is_empty():
		_build_rent(v)
	if not (v.get("claim", {}) as Dictionary).is_empty():
		_build_claim(v)


# The banner: the home place's own painting (the place catalogue) with its name, then the grade, slots, upkeep and
# density as icon tiles (the illustrated windows, user 2026-11-24).
func _build_hero(v: Dictionary, ab: bool) -> void:
	var compact_h: bool = is_compact_height()
	var hp: Dictionary = v.get("home_place", {})
	var hero_h: float = HERO_HEIGHT_COMPACT if compact_h else HERO_HEIGHT_FULL
	var hero: PanelContainer = Illustrated.framed(PortraitPicker.place_painting(int(hp.get("art", -1))), Vector2(0, hero_h), str(hp.get("name", "")))
	hero.name = "Hero"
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
	nm.text = str(hp.get("name", "")) + "  ·  " + (tr("cave abode (động phủ)") if ab else (tr("starting room") if bool(v.get("origin", false)) else tr("residence")))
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
	tiles.add_child(Illustrated.tile(Illustrated.tex("res://assets/icons/hud/res_sect.png"), tr("Grade"), "%d" % int(v.get("grade", 1)), "", 0.0))
	tiles.add_child(Illustrated.tile(null, tr("Slots"), "%d / %d" % [int(v.get("used", 0)), int(v.get("slots", 0))], "", 0.0))
	var cost: String = HudReadouts.stones_text(float(v.get("upkeep", 0))) if ab else HudReadouts.stones_text(float(v.get("rent_paid", 0)))
	var upkeep_tile: PanelContainer = Illustrated.tile(Illustrated.tex("res://assets/icons/hud/res_linh_thach.png"), tr("Upkeep") if ab else tr("Rent"), "%s / %s" % [cost, tr("season")], "", 0.0)
	upkeep_tile.name = "UpkeepTile"
	tiles.add_child(upkeep_tile)
	tiles.add_child(Illustrated.tile(Illustrated.tex("res://assets/icons/hud/res_cultivation.png"), tr("Density"), num(float(v.get("density", {}).get("total", 0.0))), "", 0.0))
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
	var state: String = tr("dormant: gives nothing") if bool(w.dormant) else ""
	var gain_str: String = str(w.gain)
	var parts: PackedStringArray = [str(w.name), (tr("level %d") % int(w.level) if int(w.max) == 0 else tr("level %d / %d") % [int(w.level), int(w.max)])]
	if gain_str != "":
		parts.append(gain_str)
	elif state == "":
		parts.append(tr("nothing"))
	if state != "":
		parts.append(state)
	if int(w.get("upkeep", 0)) > 0:
		parts.append(tr("upkeep %d") % int(w.upkeep))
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
		var cost_text: String = _cost_summary(nc) if not nc.is_empty() else tr("its array cost")
		if str(_armed.get("key", "")) == "raise:" + str(w.id):
			_confirm_rows(box)
		else:
			_act(tr("Raise to level %d…") % (int(w.level) + 1), row2, why, {"action": action, "args": args, "key": "raise:" + str(w.id),
				"text": tr("Raise %s to level %d? %s.") % [str(w.name), int(w.level) + 1, cost_text]}).name = "Raise_" + str(w.id)
	var sleep := Button.new()
	sleep.name = ("Wake_" if bool(w.dormant) else "Sleep_") + str(w.id)
	sleep.text = tr("Wake") if bool(w.dormant) else tr("Sleep")
	var any_dormant: bool = Array(view.get("works", [])).any(func(x): return bool(x.dormant))
	var swhy: String = why if why != "" else ("" if any_dormant else tr("only while a slot is short (rule 9)"))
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
		open_wb.text = tr("Open Workbench ›")
		open_wb.theme_type_variation = &"TextButton"
		open_wb.accessibility_name = tr("Open Artifact Refining workbench from Earth-Fire Furnace")
		TooltipLayer.set_tip(open_wb, {
			"title": tr("Artifact Refining Workbench"),
			"summary": tr("Open Artifact Refining (Tab 1) with this Earth-Fire Furnace context; returning comes back to Abode."),
		})
		open_wb.pressed.connect(func(): open_requested.emit("refining", "tab:0|return:abode", ""))
		row2.add_child(open_wb)
	elif str(w.get("id", "")) == "beast_pen":
		var bp_status := Label.new()
		bp_status.name = "BeastPenStatus"
		bp_status.text = tr("Dormant: no pen bonus") if bool(w.get("dormant", false)) else tr("Active: +1 colony slot & dormancy protection")
		bp_status.theme_type_variation = &"RowLabel"
		bp_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		TooltipLayer.set_tip(bp_status, {
			"title": tr("Spirit Beast Pen (Linh Thú Viên)"),
			"summary": tr("Active Beast Pen grants +1 insect colony slot and prevents dormant colony atrophy while you live here."),
		})
		row2.add_child(bp_status)
		var open_beasts := Button.new()
		open_beasts.name = "OpenBeasts_beast_pen"
		open_beasts.text = tr("Open Beasts ›")
		open_beasts.theme_type_variation = &"TextButton"
		open_beasts.accessibility_name = tr("Open Companions window from Spirit Beast Pen")
		TooltipLayer.set_tip(open_beasts, {
			"title": tr("Companions (Linh Thú & Linh Trùng)"),
			"summary": tr("Open the Companions window (B) to manage spirit beasts and insect colonies."),
		})
		open_beasts.pressed.connect(func(): open_requested.emit("beasts", "", ""))
		row2.add_child(open_beasts)
	elif str(w.get("id", "")) == "talisman_altar":
		var open_ts := Button.new()
		open_ts.name = "OpenTalismanWorkshop_talisman_altar"
		open_ts.text = tr("Open Talisman Workshop ›")
		open_ts.theme_type_variation = &"TextButton"
		open_ts.accessibility_name = tr("Open Talisman Workshop from Spirit-Brush Altar")
		TooltipLayer.set_tip(open_ts, {
			"title": tr("Talisman Workshop"),
			"summary": tr("Open the Talisman Workshop (Tab 1) using this Spirit-Brush Altar; returning comes back to Abode."),
		})
		open_ts.pressed.connect(func(): open_requested.emit("talismans", "tab:0|return:abode", ""))
		row2.add_child(open_ts)


## Formats a work cost dictionary with clean singular/plural counts.
static func _cost_summary(nc: Dictionary) -> String:
	var mats: int = int(nc.get("materials", 0))
	var seas: int = int(nc.get("seasons", 0))
	var m_word: String = TranslationServer.translate("material") if mats == 1 else TranslationServer.translate("materials")
	var s_word: String = TranslationServer.translate("season") if seas == 1 else TranslationServer.translate("seasons")
	return "%s linh thạch, %d %s, %d %s" % [HudReadouts.stones_text(float(nc.get("lt", 0))), mats, m_word, seas, s_word]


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
	l.text = "%s  ·  %s %s  ·  %s  ·  %s" % [str(c.name), str(c.gain), tr("per level"),
		_cost_summary(nc),
		(tr("max %d") % int(c.max) if int(c.get("max", 0)) > 0 else tr("free level %d here; each level above costs x2 more") % int(c.get("free_level", 0)))] + ((" · " + tr("upkeep %d") % int(c.upkeep)) if int(c.get("upkeep", 0)) > 0 else "")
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
				"text": tr("Build %s pushing %s? %s linh thạch.") % [str(c.name), str(e[1]), HudReadouts.stones_text(float(nc.get("lt", 0)))]}))
			ch.add_child(b)
		focus_later(ch.get_child(0))
	elif str(_armed.get("key", "")) == "build:" + str(c.id):
		_confirm_rows(box)
	else:
		var row2 := HBoxContainer.new()
		box.add_child(row2)
		var mats: int = int(nc.get("materials", 0))
		var m_word: String = tr("material") if mats == 1 else tr("materials")
		var b := _act(tr("Build…"), row2, why, {"action": "build_work", "args": [str(c.id), ""], "key": "build:" + str(c.id),
			"text": tr("Build %s? %s linh thạch, %d %s.") % [str(c.name), HudReadouts.stones_text(float(nc.get("lt", 0))), mats, m_word]})
		b.name = "Build_" + str(c.id)
		if bool(c.get("share", false)) and why == "":
			# a share work asks for its element first (cave-abode.md UI Requirements: the work picker)
			for cn in b.pressed.get_connections():
				b.pressed.disconnect(cn.callable)
			b.pressed.connect(_open_elements.bind(str(c.id)))


func _build_no_home(v: Dictionary) -> void:
	_build_rent(v)
	_sec("open", tr("Open a cave abode"))
	_ln(tr("A cave abode is opened on a wilderness tile: travel there and pay the opening fee (a season). Choosing the tile on the map is not in the screens yet."))
	_build_claim(v)


func _build_rent(v: Dictionary) -> void:
	_sec("rent", tr("Rent here"))
	var rent: Array = Array(v.get("rent", []))
	if rent.is_empty():
		_ln(tr("No residences here: they are let in settlements and sect grounds."))
	for r in rent:
		var box := HBoxContainer.new()
		_into.add_child(box)
		var l := Label.new()
		l.text = "  " + tr("Grade %d · %d slots · rent %s a season · buy %s") % [int(r.grade), int(r.slots), HudReadouts.stones_text(float(r.rent)), HudReadouts.stones_text(float(r.price))] + \
			("" if bool(r.realm_ok) else "  (" + tr("needs %s") % str(r.realm_need) + ")")
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(l)
		var why: String = "" if bool(r.realm_ok) else tr("needs %s") % str(r.realm_need)
		if locked:
			why = tr("locked while an event waits")
		var key: String = "rent:%d" % int(r.grade)
		if str(_armed.get("key", "")).begins_with(key):
			_confirm_rows()
		else:
			_act(tr("Rent"), box, why, {"action": "take_residence", "args": [int(r.grade), false], "key": key + ":r",
				"text": tr("Rent a grade %d residence here for %s linh thạch a season? It becomes your home; your current home is left.") % [int(r.grade), HudReadouts.stones_text(float(r.rent))]})
			_act(tr("Buy"), box, why, {"action": "take_residence", "args": [int(r.grade), true], "key": key + ":b",
				"text": tr("Buy a grade %d residence here for %s linh thạch? It becomes your home; your current home is left.") % [int(r.grade), HudReadouts.stones_text(float(r.price))]})



func _build_claim(v: Dictionary) -> void:
	var cl: Dictionary = v.get("claim", {})
	if not cl.is_empty():
		_sec("claim", tr("Claim"))
		_ln(tr("A %s abode here: grade %d, back at grade %d; fee %s linh thạch.") % [tr("ruined") if str(cl.state) == "ruin" else tr("left"), int(cl.grade), int(cl.after), HudReadouts.stones_text(float(cl.fee))])
		var kept: Array = Array(cl.get("works", []))
		_ln(tr("Works kept: %s") % (", ".join(kept.map(func(k): return "%s %d%s" % [str(k.name), int(k.level), (" (" + tr("upkept: if not faded") + ")") if bool(k.upkept) else ""])) if not kept.is_empty() else tr("none")))
		if str(_armed.get("action", "")) == "claim_abode":
			_confirm_rows()
		else:
			_act(tr("Claim…"), _into, tr("locked while an event waits") if locked else "", {"action": "claim_abode", "args": [],
				"text": tr("Claim it for %s linh thạch and a season? It becomes your home.") % HudReadouts.stones_text(float(cl.fee))}).name = "Claim"


## A button that arms [param confirm] ({action, args, text, key}); disabled with [param why].
func _act(text: String, parent: Control, why: String, confirm: Dictionary) -> Button:
	var b := Button.new()
	var is_locked_state: bool = why != "" and (locked or why.begins_with(tr("you are away")))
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
		var badge: PanelContainer = lock_badge(tip)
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
	_element_for = ""
	_rebuild()


func _confirm_rows(parent: Control = null) -> void:
	var p: Control = parent if parent != null else _into
	var ask := line(("  " if parent == null else "") + str(_armed.text), p)
	ask.accessibility_name = str(_armed.text) + " " + tr("Confirm or Cancel")
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 6)
	p.add_child(r)
	var ok := Button.new()
	ok.name = "Confirm"
	ok.text = tr("Confirm")
	ok.theme_type_variation = &"CommitButton"
	ok.pressed.connect(_confirm)
	r.add_child(ok)
	var cancel := Button.new()
	cancel.name = "Cancel"
	cancel.text = tr("Cancel")
	cancel.pressed.connect(cancel_inline)
	r.add_child(cancel)
	focus_later(cancel)


func _confirm() -> void:
	var a: Dictionary = _armed
	_armed = {}
	action_requested.emit(str(a.action), Array(a.args))


func _open_elements(work_id: String) -> void:
	_element_for = work_id
	_rebuild()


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
