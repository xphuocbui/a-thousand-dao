class_name DaoDoScreen
extends GameWindow
## The Đạo Đồ full screen (design/ux/dao-do-view.md), laid out like Path of Exile's passive tree (user 2026-11-24): the
## tree fills the screen ([DaoDoCanvas]: painted node icons, gold allocated paths); a slim bar on top in groups (the
## points, with the next point source in their tooltip; search; Apply / Reset; the view) and a minimap in the corner
## ([DaoDoMinimap]); hovering a mark shows a PoE-style card beside the pointer (its
## name in its class colour, then its stats one per line, a capability or Effect, and what reaching it costs). Clicking
## a mark plans its route (the pale path); clicking a planned mark takes it and everything after it back out of the plan.
## Apply runs only when the points cover the whole plan (rule 3: nothing is spent partway) and after a confirm
## ("permanent: never refunded"). The plan is this screen's state for the session (not saved).
##
## [member node_reader] (set by the map screen) is func(node_id, pending) -> Dictionary, GameQuery.dao_do_node.

## The leave prompt was answered: [param go] true to go back to the map (keep or discard), false to stay.
signal leave_decided(go: bool)

## Reads one node: func(node_id: int, pending: Array) -> Dictionary.
var node_reader: Callable = func(_id: int, _p: Array) -> Dictionary: return {}
var _minimap := DaoDoMinimap.new()   # the corner overview (weak-point review 2026-11-24 #11)
## The static map (DaoDoTree), set once by the map screen.
var tree: DaoDoTree = null
## ui_windows.json dao_do (families, colours, open_scale, icons).
var cfg: Dictionary = {}

const CLASS_COLOURS := {"notable": Color("#E9C46A"), "keystone": Color("#FF8A5C"), "start": Color("#F4F1EA"),
	"small": Color("#E8D9B5"), "road": Color("#C9B997")}
const STAT_COLOUR := Color("#E8C678")      # warm antique gold for stat bonuses on dark rosewood (~11.4:1)
const AFFINITY_COLOUR := Color("#7EC8A4")  # muted jade for element affinity, purity scale and capabilities (~9.5:1)
const HINT_COLOUR := Color("#D7C29E")      # warm parchment/brass for subtle action hints (~10.5:1)
const NOTE_COLOUR := Color("#C9B99A")
const TOOLBAR_CONTROL_H := 34.0
const TOOLBAR_GROUP_H := 44.0
const TOOLBAR_GAP := 8
const ACTIVE_START_BG := Color("#342116")
const ACTIVE_START_BORDER := Illustrated.BRASS
const LAND_LABELS := {
	"kim": "Metal (Kim)", "moc": "Wood (Mộc)", "thuy": "Water (Thủy)", "hoa": "Fire (Hỏa)", "tho": "Earth (Thổ)",
	"bang": "Ice (Băng)", "loi": "Thunder (Lôi)", "phong": "Wind (Phong)", "quang": "Light (Quang)", "am": "Darkness (Ám)",
	"chaos": "Chaos", "hub": "Central Hub"
}

var _canvas := DaoDoCanvas.new()
var _card := PanelContainer.new()
var _card_box := VBoxContainer.new()
var _search := LineEdit.new()
var _count := Label.new()
var _apply := Button.new()
var _reset := Button.new()
var _counters := Label.new()
var _plan: Array = []          # pending node ids, in the order they will open
var _sel: int = -1
var _card_id: int = -2
var _matches: Array = []
var _match_at: int = -1
var _armed: String = ""        # "apply", "leave", "start:<key>"
var _set_up: bool = false
var _names: Dictionary = {}    # node id -> folded name + stat words, for search


func kind() -> String:
	return "dao_do"


func window_title(_v: Dictionary) -> String:
	return tr("Đạo Đồ")


func full_width() -> bool:
	return true


## The plan (pending node ids), for tests and the leave prompt.
func plan() -> Array:
	return _plan.duplicate()


## True while a plan is pending (hud.md: a full screen with uncommitted edits asks before leaving).
func has_uncommitted() -> bool:
	return not _plan.is_empty()


## Clears the plan (Reset, or Discard on leaving).
func reset_plan() -> void:
	_plan.clear()
	_refresh_state()
	_build_bar()


## The canvas (for tests and the shot arguments).
func canvas() -> DaoDoCanvas:
	return _canvas


## The hover card's text (for tests): every Label in it.
func card_text() -> String:
	var out: PackedStringArray = []
	for l in _card_box.find_children("*", "Label", true, false):
		out.append((l as Label).text)
	return "\n".join(out)


func first_focus() -> Control:
	return _canvas


func cancel_inline() -> bool:
	if _armed != "":
		_armed = ""
		_build_bar()
		return true
	if _sel >= 0:
		_sel = -1
		_canvas.select(-1)
		return true
	return false


func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	view = v
	locked = is_locked or bool(v.get("event_waiting", false))
	if not _set_up:
		_set_up_layout()
	var open: Array = Array(v.get("open", []))
	_plan = _plan.filter(func(n): return not open.has(int(n)))   # marks opened meanwhile drop out of the plan
	_refresh_state()
	_build_bar()
	_hide_card()
	if section == "":
		_canvas.centre_on_set(open, float(cfg.get("open_scale", 18.0)))


func _set_up_layout() -> void:
	_set_up = true
	# the canvas fills the body instead of the scrolling column: the whole body area (scroll and side pane) is hidden
	# and the canvas takes its place (scroll alone is nested in that area since the side pane, 2026-11-24)
	body_area().visible = false
	var holder := Control.new()   # the canvas with the hover card floating over it
	holder.name = "CanvasHolder"
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(holder)
	move_child(holder, body_area().get_index())
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.colours = cfg.get("colours", {})
	_canvas.families = cfg.get("families", {})
	holder.add_child(_canvas)
	# the Rosewood-and-Brass hover card: dark rosewood plate with brass border; ignores mouse so it never blocks the tree
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.07, 0.05, 0.96)
	sb.border_color = Color("#C9A25A")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(10)
	_card.add_theme_stylebox_override("panel", sb)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.visible = false
	_card_box.add_theme_constant_override("separation", 2)
	_card_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(_card_box)
	holder.add_child(_card)
	# the minimap in the bottom-right corner (weak-point review 2026-11-24 #11); ui_windows.json dao_do.minimap_px
	_minimap.name = "Minimap"
	_minimap.canvas = _canvas
	var mpx: float = float(cfg.get("minimap_px", 220))
	_minimap.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_minimap.offset_left = -mpx - 16
	_minimap.offset_top = -mpx - 16
	_minimap.offset_right = -16
	_minimap.offset_bottom = -16
	holder.add_child(_minimap)
	if tree != null:
		_canvas.setup(tree)
		_canvas.load_icons(str(cfg.get("icons", "res://assets/icons/dao_do/game/icons.json")))
		for id in tree.nodes:
			var nd: Dictionary = tree.nodes[id]
			var words: String = str(nd.get("name", ""))
			for m in Array(nd.get("mods", [])):
				words += " " + str(m.get("stat", "")).replace("_", " ")
			_names[int(id)] = TextNorm.fold(words)
	_canvas.hovered.connect(_on_hover)
	_canvas.selected.connect(_on_click)
	_canvas.gui_input.connect(_canvas_keys)
	_search.placeholder_text = tr("Search (Ctrl+F)")
	_search.accessibility_name = tr("Search the Đạo Đồ")
	_search.custom_minimum_size = Vector2(220, TOOLBAR_CONTROL_H)
	_search.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var search_sb := StyleBoxFlat.new()
	search_sb.bg_color = Color("#150D09")
	search_sb.border_color = Illustrated.BRASS_DIM
	search_sb.set_border_width_all(1)
	search_sb.set_corner_radius_all(3)
	search_sb.content_margin_left = 10.0
	search_sb.content_margin_right = 10.0
	search_sb.content_margin_top = 5.0
	search_sb.content_margin_bottom = 5.0
	_search.add_theme_stylebox_override(&"normal", search_sb)
	_search.add_theme_stylebox_override(&"read_only", search_sb)
	_search.add_theme_color_override(&"font_color", Illustrated.BONE)
	_search.add_theme_color_override(&"font_placeholder_color", Color(Illustrated.BRASS, 0.78))
	_search.add_theme_color_override(&"caret_color", Illustrated.BONE)
	TooltipLayer.set_tip(_search, tr("Search marks by name or stat (Ctrl+F; Enter: next match)"))
	_search.text_changed.connect(_on_search)
	_search.text_submitted.connect(_on_search_enter)


func _build() -> void:
	pass   # the bar is built by _build_bar; the canvas lives outside the body


func _build_bar() -> void:
	for keep in [_search, _count, _counters, _apply, _reset]:   # kept across rebuilds: out of the old rows first
		if keep.get_parent() != null:
			keep.get_parent().remove_child(keep)
	for c in header.get_children():
		header.remove_child(c)
		c.queue_free()
	var v: Dictionary = view
	var cost: int = _plan.size()
	var pts: int = int(v.get("points", 0))
	# One balanced carved header strip housing Points (left), Search + Plan (centre) and View (right) with consistent
	# vertical alignment; falls back to wrapping below 1100 px.
	var strip := PanelContainer.new()
	strip.name = "ToolbarStrip"
	var strip_sb := StyleBoxFlat.new()
	strip_sb.bg_color = Color("#1E120C")
	strip_sb.border_color = Color(Illustrated.BRASS_DIM, 0.75)
	strip_sb.set_border_width_all(1)
	strip_sb.set_corner_radius_all(3)
	strip_sb.content_margin_left = 12.0
	strip_sb.content_margin_right = 12.0
	strip_sb.content_margin_top = 6.0
	strip_sb.content_margin_bottom = 6.0
	strip.add_theme_stylebox_override(&"panel", strip_sb)
	header.add_child(strip)
	var strip_col := VBoxContainer.new()
	strip_col.add_theme_constant_override("separation", 6)
	strip.add_child(strip_col)
	var vw: float = get_viewport_rect().size.x
	var use_flow: bool = vw > 0.0 and vw < 1100.0
	var row: Container = HFlowContainer.new() if use_flow else HBoxContainer.new()
	row.name = "ToolbarRow"
	if use_flow:
		(row as HFlowContainer).add_theme_constant_override("h_separation", 10)
		(row as HFlowContainer).add_theme_constant_override("v_separation", 6)
	else:
		(row as HBoxContainer).add_theme_constant_override("separation", 10)
	strip_col.add_child(row)
	var group := func(gname: String) -> HBoxContainer:
		var plate := PanelContainer.new()
		plate.name = "Group_" + gname
		var gsb := Illustrated.recess(Color("#2A1A12"), Color(Illustrated.BRASS_DIM, 0.65), 1, 0.0, 3)
		gsb.content_margin_left = 10.0
		gsb.content_margin_right = 10.0
		gsb.content_margin_top = 4.0
		gsb.content_margin_bottom = 4.0
		plate.add_theme_stylebox_override(&"panel", gsb)
		plate.size_flags_vertical = Control.SIZE_FILL
		plate.custom_minimum_size = Vector2(0, TOOLBAR_GROUP_H)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", TOOLBAR_GAP)
		h.alignment = BoxContainer.ALIGNMENT_CENTER
		h.size_flags_vertical = Control.SIZE_EXPAND_FILL
		plate.add_child(h)
		row.add_child(plate)
		return h
	var add_spacer := func() -> void:
		if not use_flow:
			var sp := Control.new()
			sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(sp)
	var g_pts: HBoxContainer = group.call("points")
	_counters.text = tr("%s unspent") % points_text(pts) + (("  ·  " + tr("plan %d (%s)") % [cost, tr("covered") if cost <= pts else tr("%d short") % (cost - pts)]) if cost > 0 else "")
	_counters.theme_type_variation = &"WoodHeading"
	_counters.add_theme_font_size_override("font_size", 18)
	_counters.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_counters.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_counters.mouse_filter = Control.MOUSE_FILTER_STOP
	# where the next point comes from lives in the points' tooltip, not a loose line in the bar
	TooltipLayer.set_tip(_counters, {"title": tr("Đạo Đồ points"), "summary": (tr("Next:") + " " + str(v.next_points)) if str(v.get("next_points", "")) != "" else tr("Points you can spend opening marks.")})
	g_pts.add_child(_counters)
	add_spacer.call()
	var g_find: HBoxContainer = group.call("search")
	g_find.add_child(_search)
	_count.theme_type_variation = &"WoodLabel"
	_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_count.visible = _count.text != ""
	g_find.add_child(_count)
	var g_plan: HBoxContainer = group.call("plan")
	_apply.text = tr("Apply (%d)") % cost
	var why: String = ""
	if locked:
		why = tr("locked while an event waits")
	elif cost == 0:
		why = tr("click marks to plan a route first")
	elif cost > pts:
		why = tr("the plan costs %s; you have %d (rule 3: nothing is spent partway)") % [points_text(cost), pts]
	_apply.disabled = why != ""
	_apply.theme_type_variation = &"CommitButton"
	_apply.custom_minimum_size = Vector2(0, TOOLBAR_CONTROL_H)
	_apply.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_apply.accessibility_name = _apply.text + ((": " + why) if why != "" else "")
	TooltipLayer.set_tip(_apply, {"title": tr("Apply the plan"), "summary": why if why != "" else tr("Opens the planned marks in order. Permanent: the Đạo Đồ is never refunded.")})
	if not _apply.pressed.is_connected(_arm_apply):
		_apply.pressed.connect(_arm_apply)
	g_plan.add_child(_apply)
	_reset.text = tr("Reset")
	_reset.disabled = cost == 0
	_reset.custom_minimum_size = Vector2(0, TOOLBAR_CONTROL_H)
	_reset.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if not _reset.pressed.is_connected(reset_plan):
		_reset.pressed.connect(reset_plan)
	g_plan.add_child(_reset)
	add_spacer.call()
	var g_view: HBoxContainer = group.call("view")
	for zb in [["−", func(): _canvas.zoom_by(1.0 / 1.4)], ["+", func(): _canvas.zoom_by(1.4)], [tr("Whole tree"), func(): _canvas.fit()],
			[tr("My marks"), func(): _canvas.centre_on_set(Array(view.get("open", [])), float(cfg.get("open_scale", 18.0)))]]:
		var b := Button.new()
		b.text = str(zb[0])
		b.custom_minimum_size = Vector2(TOOLBAR_CONTROL_H, TOOLBAR_CONTROL_H) if str(zb[0]).length() <= 1 else Vector2(0, TOOLBAR_CONTROL_H)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.pressed.connect(zb[1])
		g_view.add_child(b)
	if _armed == "apply":
		_confirm_row(tr("Open %d %s for %s? Permanent: the Đạo Đồ is never refunded.") % [cost, tr("mark") if cost == 1 else tr("marks"), points_text(cost)],
			[[tr("Confirm"), "ConfirmApply", _apply_plan], [tr("Cancel"), "CancelApply", cancel_inline]], strip_col)
	elif _armed == "leave":
		_confirm_row(tr("You have a plan of %d %s. Keep it for next time, discard it, or stay?") % [cost, tr("mark") if cost == 1 else tr("marks")],
			[[tr("Keep the plan"), "Leave_keep", _leave_choice.bind("keep")], [tr("Discard"), "Leave_discard", _leave_choice.bind("discard")],
			[tr("Stay"), "Leave_stay", _leave_choice.bind("stay")]], strip_col)
	var starts: Array = Array(v.get("starts", []))
	if bool(v.get("can_change_start", false)) and starts.size() > 1:
		var rule := ColorRect.new()
		rule.color = Color(Illustrated.BRASS_DIM, 0.35)
		rule.custom_minimum_size = Vector2(0, 1)
		strip_col.add_child(rule)
		var sr := HBoxContainer.new()
		sr.name = "StartRow"
		sr.add_theme_constant_override("separation", TOOLBAR_GAP)
		sr.alignment = BoxContainer.ALIGNMENT_BEGIN
		strip_col.add_child(sr)
		var sl := Label.new()
		sl.text = tr("Start (until your first mark):")
		sl.theme_type_variation = &"WoodLabel"
		sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sr.add_child(sl)
		for st in starts:
			var is_current: bool = bool(st.get("current", false))
			var key: String = str(st.key)
			var b3 := Button.new()
			b3.name = "Start_" + key
			b3.text = str(st.name) + (" ✓" if is_current else "")
			b3.disabled = is_current or locked
			b3.custom_minimum_size = Vector2(0, TOOLBAR_CONTROL_H)
			b3.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			if is_current:
				b3.set_meta(&"active_start", true)
				b3.accessibility_name = str(st.name) + ", " + tr("selected")
			if _armed == "start:" + key:
				b3.text = tr("Confirm: start at %s") % str(st.name)
				b3.pressed.connect(_choose_start.bind(key))
			else:
				b3.pressed.connect(_arm.bind("start:" + key))
			sr.add_child(b3)
	_wood_disabled()


# The bar sits on the full screen's dark wood, but the screen takes the parchment theme: its disabled buttons get the
# wood look (an opaque dim plaque with muted bone text), or their ink-on-parchment disabled text would vanish.
# The active Start option keeps a bright antique-brass accent border and full bone text so it reads as selected.
func _wood_disabled() -> void:
	for b in header.find_children("*", "Button", true, false):
		var btn := b as Button
		if bool(btn.get_meta(&"active_start", false)):
			var active_sb := Illustrated.box(ACTIVE_START_BG, ACTIVE_START_BORDER, 2, 0.0, 3)
			active_sb.content_margin_left = 10.0
			active_sb.content_margin_right = 10.0
			active_sb.content_margin_top = 4.0
			active_sb.content_margin_bottom = 4.0
			btn.add_theme_stylebox_override(&"disabled", active_sb)
			btn.add_theme_color_override(&"font_disabled_color", Illustrated.BONE)
		else:
			btn.add_theme_color_override(&"font_disabled_color", Color(Illustrated.BONE, 0.68))
			btn.add_theme_stylebox_override(&"disabled", Illustrated.box(Color("#241810"), Illustrated.BRASS_DIM, 1, 6.0, 3))


func _confirm_row(text: String, buttons: Array, parent: Control = null) -> void:
	var into: Control = parent if parent != null else header
	var r := HFlowContainer.new()
	r.add_theme_constant_override("h_separation", TOOLBAR_GAP)
	r.add_theme_constant_override("v_separation", 4)
	into.add_child(r)
	var ask := Label.new()
	ask.text = text
	ask.theme_type_variation = &"WoodLabel"
	ask.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ask.accessibility_name = text
	r.add_child(ask)
	var last: Button = null
	for b in buttons:
		var btn := Button.new()
		btn.text = str(b[0])
		btn.name = str(b[1])
		btn.custom_minimum_size = Vector2(0, TOOLBAR_CONTROL_H)
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		btn.pressed.connect(b[2])
		r.add_child(btn)
		last = btn
	if last != null:
		focus_later(last)


## The leave prompt (FullScreenHost asks before going back while a plan is pending). Returns true when it showed.
func ask_leave() -> bool:
	if _plan.is_empty():
		return false
	_armed = "leave"
	_build_bar()
	return true


func _leave_choice(choice: String) -> void:
	_armed = ""
	if choice == "discard":
		reset_plan()
	_build_bar()
	leave_decided.emit(choice != "stay")


func _choose_start(key: String) -> void:
	_armed = ""
	action_requested.emit("tree_choose_start", [key])


func _arm(what: String) -> void:
	_armed = what
	_build_bar()


func _arm_apply() -> void:
	_arm("apply")


func _apply_plan() -> void:
	_armed = ""
	var ids: Array = _plan.duplicate()
	_build_bar()
	action_requested.emit("tree_apply", [ids])


## A click: plan the route to an unplanned mark; on a planned mark, take it and the marks planned after it back out.
func _on_click(id: int) -> void:
	_sel = id
	if id < 0 or locked:
		return
	var at: int = _plan.find(id)
	if at >= 0:
		_plan = _plan.slice(0, at)
		_refresh_state()
		_build_bar()
		_card_id = -2
		_show_card(id, _canvas.screen_pos_of(id))
		return
	_plan_route(id)


## Adds the route to [param id] (from the open marks or the plan's end) to the plan.
func _plan_route(id: int) -> void:
	if locked:
		return
	var nd: Dictionary = node_reader.call(id, _plan)
	if nd.is_empty() or not bool(nd.get("ok", false)):
		show_reply([str(nd.get("reason", tr("That mark cannot be planned.")))])
		return
	for n in Array(nd.get("route", [])):
		if not _plan.has(int(n)):
			_plan.append(int(n))
	_refresh_state()
	_build_bar()
	_card_id = -2
	_show_card(id, _canvas.screen_pos_of(id))


func _refresh_state() -> void:
	_canvas.set_state(Array(view.get("open", [])), Array(view.get("frontier", [])), _plan)


func _on_hover(id: int, at: Vector2) -> void:
	if id < 0:
		_hide_card()
		return
	_show_card(id, at)


func _hide_card() -> void:
	_card.visible = false
	_card_id = -2
	_canvas.set_route([])


## The PoE-style card for node [param id] beside [param at] (canvas coordinates): the name in its class colour, the
## class and land, the stats one per line in mod blue, a capability or Effect and its rule, then the cost to reach it.
func _show_card(id: int, at: Vector2) -> void:
	if id != _card_id:
		_card_id = id
		for c in _card_box.get_children():
			_card_box.remove_child(c)
			c.queue_free()
		var nd: Dictionary = node_reader.call(id, _plan)
		if nd.is_empty():
			_card.visible = false
			return
		_canvas.set_route(Array(nd.get("route", [])))
		var k: String = str(nd.get("kind", "small"))
		var art: Texture2D = _canvas.icon_texture(id)
		if art != null:   # the node's painting at its own size: on the tree it is too small to read
			var pic := TextureRect.new()
			pic.name = "CardArt"
			pic.texture = art
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			var side: float = art.get_width()
			pic.custom_minimum_size = Vector2(side, side)
			pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_card_box.add_child(pic)
		var title: String = str(nd.get("name", ""))
		if title == "" or title == "Đạo văn":
			title = {"small": tr("Small mark (đạo văn)"), "road": tr("Road"), "notable": tr("Notable"), "keystone": tr("Keystone")}.get(k, tr("Mark"))
		_card_label(title, CLASS_COLOURS.get(k, Color("#E8D9B5")), 20 if k in ["notable", "keystone", "start"] else 17)
		_card_label("%s · %s" % [tr(k).capitalize(), _area_words(str(nd.get("area", "")))], AFFINITY_COLOUR, 16)
		_card_box.add_child(HSeparator.new())
		for st in Array(nd.get("stats", [])):
			_card_label(str(st), STAT_COLOUR, 16)
		if Array(nd.get("stats", [])).is_empty() and int(nd.get("cap", 0)) == 0 and str(nd.get("effect", "")) == "":
			_card_label(tr("No stats"), NOTE_COLOUR, 16)
		if not is_equal_approx(float(nd.get("scale", 1.0)), 1.0):
			_card_label(tr("×%.2f from your root's purity in this land") % float(nd.scale), AFFINITY_COLOUR, 16)
		if int(nd.get("cap", 0)) > 0:
			_card_label(tr("Capability: %s") % str(nd.cap_name), AFFINITY_COLOUR, 16)
			if str(nd.get("cap_desc", "")) != "":
				_card_label(str(nd.cap_desc), NOTE_COLOUR, 16)
		if str(nd.get("effect", "")) != "":
			_card_label("%s: %s" % [tr("Keystone") if k == "keystone" else tr("Effect"), str(nd.effect)], Color("#E8A878"), 16)
			if str(nd.get("effect_rule", "")) != "":
				_card_label(str(nd.effect_rule), NOTE_COLOUR, 16)
		if str(nd.get("closes", "")) != "":
			_card_label(tr("Price: %s") % str(nd.closes), Color("#FF8A5C"), 16)
		_card_box.add_child(HSeparator.new())
		if bool(nd.get("open", false)):
			_card_label(tr("Allocated"), STAT_COLOUR, 16)
		elif bool(nd.get("planned", false)):
			_card_label(tr("In the plan: click to take it out"), HINT_COLOUR, 16)
		elif not bool(nd.get("ok", false)):
			_card_label("✗ " + str(nd.get("reason", "")), Color("#FF8A5C"), 16)
		else:
			_card_label(tr("Click to plan: %s") % points_text(int(nd.cost)) + ((" " + tr("after the plan")) if not _plan.is_empty() else ""), HINT_COLOUR, 16)
			var gains: Dictionary = nd.get("gains", {})
			var now_p: Dictionary = nd.get("purity_now", {})
			for e in gains:
				_card_label("  %s %s → %s" % [str(e), LinhCan.fmt(float(now_p.get(e, 0.0))), LinhCan.fmt(float(now_p.get(e, 0.0)) + float(gains[e]))], AFFINITY_COLOUR, 16)
		_card.accessibility_name = title
		_card.reset_size()
	_card.visible = true
	var area: Vector2 = _canvas.size
	var cs: Vector2 = _card.get_combined_minimum_size()
	var pos: Vector2 = at + Vector2(22, 18)
	if pos.x + cs.x > area.x - 8:
		pos.x = at.x - cs.x - 22
	if pos.y + cs.y > area.y - 8:
		pos.y = maxf(8.0, area.y - cs.y - 8)
	_card.position = pos.max(Vector2(8, 8))


func _card_label(text: String, col: Color, px: int) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(280, 0)
	l.add_theme_color_override("font_color", col)
	l.add_theme_font_size_override("font_size", px)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_box.add_child(l)


## Formats a point count with proper singular/plural wording ("1 point" vs "%d points").
static func points_text(n: int) -> String:
	return "%d %s" % [n, TranslationServer.translate("point") if n == 1 else TranslationServer.translate("points")]


## Turns a raw area key ("el:kim", "var:loi", "border:kim:thuy", "chaos") into player-facing text ("Metal Land (Kim)").
static func area_label(area: String) -> String:
	var a: String = area.strip_edges()
	if a == "chaos":
		return TranslationServer.translate("Chaos Land")
	if a == "exact" or a == "":
		return TranslationServer.translate("Neutral")
	if a.begins_with("el:") or a.begins_with("var:"):
		var k: String = a.get_slice(":", 1).to_lower()
		return _land_phrase(k)
	if a.begins_with("border:"):
		var k1: String = a.get_slice(":", 1).to_lower()
		var k2: String = a.get_slice(":", 2).to_lower()
		return TranslationServer.translate("Border of %s & %s") % [_element_label(k1), _element_label(k2)]
	return _land_phrase(a.to_lower()) if LAND_LABELS.has(a.to_lower()) else a


static func _element_label(key: String) -> String:
	return str(LAND_LABELS.get(key, key.replace("_", " ").replace("-", " ").capitalize()))


static func _land_phrase(key: String) -> String:
	if key == "chaos":
		return TranslationServer.translate("Chaos Land")
	if key == "hub":
		return TranslationServer.translate("Central Hub")
	var label: String = _element_label(key)
	var paren: int = label.find(" (")
	if paren > 0:
		return "%s %s %s" % [label.substr(0, paren), TranslationServer.translate("Land"), label.substr(paren + 1)]
	return "%s %s" % [label, TranslationServer.translate("Land")]


func _area_words(area: String) -> String:
	return area_label(area)


func _on_search(text: String) -> void:
	var q: String = TextNorm.fold(text.strip_edges())
	_matches = []
	if q.length() >= 2:
		for id in _names:
			if str(_names[id]).contains(q):
				_matches.append(int(id))
	_matches.sort()
	_match_at = -1
	_canvas.set_matches(_matches)
	_count.text = "" if q == "" else ("%d %s" % [_matches.size(), tr("match") if _matches.size() == 1 else tr("matches")])
	_count.visible = _count.text != ""


func _on_search_enter(_t: String) -> void:
	_next_match()


func _next_match() -> void:
	if _matches.is_empty():
		return
	_match_at = (_match_at + 1) % _matches.size()
	var id: int = int(_matches[_match_at])
	_canvas.centre_on(id, 24.0)
	_sel = id
	_canvas.select(id)
	_card_id = -2
	_show_card(id, _canvas.screen_pos_of(id))


## Keys on the canvas: arrows pan, Shift+arrows move the selection to the nearest neighbour that way, + / − zoom,
## 0 fits, Home centres on the player's marks, P / Enter plans (or unplans) the selected mark.
func _canvas_keys(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.is_pressed():
		return
	var k := event as InputEventKey
	var dir := Vector2.ZERO
	match k.physical_keycode:
		KEY_LEFT:
			dir = Vector2.LEFT
		KEY_RIGHT:
			dir = Vector2.RIGHT
		KEY_UP:
			dir = Vector2.UP
		KEY_DOWN:
			dir = Vector2.DOWN
		KEY_EQUAL, KEY_KP_ADD:
			_canvas.zoom_by(1.25)
		KEY_MINUS, KEY_KP_SUBTRACT:
			_canvas.zoom_by(0.8)
		KEY_0, KEY_KP_0:
			_canvas.fit()
		KEY_HOME:
			_canvas.centre_on_set(Array(view.get("open", [])), float(cfg.get("open_scale", 18.0)))
		KEY_P, KEY_ENTER, KEY_KP_ENTER:
			if _sel >= 0:
				_on_click(_sel)
		_:
			return
	if dir != Vector2.ZERO:
		if k.shift_pressed:
			_step_selection(dir)
		else:
			_canvas.pan(-dir * 60.0)
	_canvas.accept_event()


func _step_selection(dir: Vector2) -> void:
	var from: int = _sel if _sel >= 0 else int(view.get("start", -1))
	if tree == null or from < 0:
		return
	var p0 := Vector2(float(tree.node(from).get("x", 0.0)), float(tree.node(from).get("y", 0.0)))
	var best: int = -1
	var best_score: float = -INF
	for nb in tree.neighbors(from):
		var nd: Dictionary = tree.node(int(nb))
		var d := Vector2(float(nd.get("x", 0.0)), float(nd.get("y", 0.0))) - p0
		if d.length() == 0.0:
			continue
		var score: float = d.normalized().dot(dir)
		if score > best_score:
			best_score = score
			best = int(nb)
	if best >= 0 and best_score > 0.2:
		_sel = best
		_canvas.select(best)
		_canvas.centre_on(best, _canvas.scale_px())
		_card_id = -2
		_show_card(best, _canvas.screen_pos_of(best))


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event is InputEventKey:
		var ke := event as InputEventKey
		if ke.is_pressed() and not ke.is_echo() and ke.ctrl_pressed and ke.physical_keycode == KEY_F:
			_search.grab_focus()
			get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for c in [_search, _count, _counters, _apply, _reset]:
			if is_instance_valid(c) and c.get_parent() == null:
				c.free()
