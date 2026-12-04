class_name WayGraphView
extends HBoxContainer
## Dedicated `The Way` (*Đạo*) tab view inside [DaoDoScreen] (`m3-way-004`, `ADR-0016` Decision 6,
## `design/gdd/dao.md` UI Requirements & `AC-DAO-15`, `design/ux/dao-do-view.md`).
##
## Displays a left Way switcher listing strictly the character's glimpsed Ways with derived state
## badges (`Glimpsed` / `Keystoned` / `Mastered`, never listing unknown Ways), an interactive
## zoomable/pannable 2D canvas rendering the selected Way's `110-170` authored planar cluster graph
## with facet labels, shortest-route planning at `2 pts/node`, buyable frontier highlights, shortfall
## markings, intra-/cross-Way rival-capstone & duplicate-shared-minor lock indicators, a floating
## mouse-transparent `D3` Node card (`AccessibilityServer.LIVE_POLITE`, `>= 4.5:1` WCAG text contrast),
## and `TooltipLayer` capstone / marginal-gain breakdowns (zero built-in `tooltip_text`).
##
## Strictly stateless presentation control (`ADR-0006`, `ADR-0012`): holds zero `GameSession`, `WorldDB`,
## or `FileAccess` references; pending Way plans live strictly in UI-session memory here until confirmed
## Apply via [DaoDoScreen] (`action_requested("way_apply", [way_id, node_ids])`).

## Dependency-injected localization runtime (set by DaoDoScreen / MapScreen; falls back to HudReadouts.default_loc()).
var loc: Loc = null

func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()

func _t(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	var l: Loc = _loc()
	return l.t(key, params, ctx) if l != null else key

func _t_dyn(raw: String) -> String:
	return HudReadouts.t_dyn(raw, _loc())

## Emitted whenever the pending Way plan or active Way changes so DaoDoScreen refreshes D1.
signal plan_changed()
## Emitted when hovering or clicking the graph canvas so transient TooltipLayer hover tips close cleanly.
signal graph_interacted()

const BG_GROUND := Color("#080B13")
const BG_GLOW := Color("#151E32")
const BORDER_BRASS := Color("#C9A25A")
const LINK_LOCKED := Color("#544838")
const LINK_OPEN := Color("#E3B860")
const LINK_PLAN := Color("#7CC4FF")
const LINK_ROUTE := Color("#CFE6FF")
const CARD_BG := Color(0.11, 0.07, 0.05, 0.96)

const CLASS_COLOURS := {
	"start": Color("#F4F1EA"),
	"road": Color("#C9B997"),
	"small": Color("#E8D9B5"),
	"notable": Color("#E9C46A"),
	"capstone": Color("#FF8A5C"),
}
const STATE_COLOURS := {
	"glimpsed": Color("#D7C29E"),
	"keystoned": Color("#E9C46A"),
	"mastered": Color("#7EC8A4"),
}
const STAT_COLOUR := Color("#E8C678")       # warm antique gold (~11.4:1 on CARD_BG)
const AFFINITY_COLOUR := Color("#7EC8A4")   # muted jade (~9.5:1 on CARD_BG)
const HINT_COLOUR := Color("#D7C29E")       # warm parchment/brass (~10.5:1 on CARD_BG)
const NOTE_COLOUR := Color("#C9B99A")       # warm stone parchment (~9.4:1 on CARD_BG)
const WARN_COLOUR := Color("#FF8A5C")       # vermilion-coral (~8.1:1 on CARD_BG)
const RIVAL_COLOUR := Color("#E05A47")
const MINOR_DUP_COLOUR := Color("#C48CE8")
const SHORTFALL_COLOUR := Color("#E89A5A")
const FRONTIER_RING := Color("#F2E0A2")
const MATCH_COLOUR := Color("#5FD0B4")

## Optional read-only Effect rule lookup (`effect_name -> rule_text`) injected from frozen GameData.
var effect_rules: Dictionary = {}
var compact: bool = false
var reduced_motion: bool = false
var colourblind: bool = false
var locked: bool = false

var _data: Dictionary = {}
var _ways: Array = []
var _node_cost: int = 2
var _active_way_id: String = ""
var _selected_node_id: int = -1
var _hovered_node_id: int = -1
var _card_node_id: int = -2
## Pending ordered node allocations for one Way at a time (UI-session memory only).
var _plan_way_id: String = ""
var _plan: Array = []        # Array[int]
var _matches: Array = []     # Array[int]
var _match_at: int = -1
var _search_query: String = ""
var _node_map_cache: Dictionary = {}     # node_id -> node Dictionary for active Way
var _adj_cache: Dictionary = {}          # node_id -> PackedInt32Array for active Way
var _search_index: Dictionary = {}       # node_id -> folded searchable text for active Way
var _search_index_dirty: bool = false

var _switcher_panel := PanelContainer.new()
var _switcher_title := Label.new()
var _switcher_sub := Label.new()
var _switcher_list := VBoxContainer.new()
var _switcher_count := Label.new()
var _header_title := Label.new()
var _header_sub := Label.new()
var _header_state := Label.new()
var _btn_capstones := Button.new()
var _advisor_strip := PanelContainer.new()
var _advisor_label := Label.new()
var _canvas_holder := Control.new()
var _canvas: _WayCanvas = null
var _node_card := PanelContainer.new()
var _node_card_box := VBoxContainer.new()
var _empty_panel := PanelContainer.new()
var _empty_title := Label.new()
var _empty_body := Label.new()


func _init() -> void:
	name = "WayGraphView"
	add_theme_constant_override("separation", 10)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_layout()


func _build_layout() -> void:
	# Left column: Glimpsed Ways switcher (strictly glimpsed/keystoned/mastered; never unknown Ways)
	_switcher_panel.name = "WaySwitcher"
	_switcher_panel.custom_minimum_size = Vector2(256, 0)
	_switcher_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sw_sb := StyleBoxFlat.new()
	sw_sb.bg_color = Color("#1A100B")
	sw_sb.border_color = Illustrated.BRASS_DIM
	sw_sb.set_border_width_all(1)
	sw_sb.set_corner_radius_all(3)
	sw_sb.set_content_margin_all(10)
	_switcher_panel.add_theme_stylebox_override(&"panel", sw_sb)
	add_child(_switcher_panel)

	var sw_col := VBoxContainer.new()
	sw_col.add_theme_constant_override("separation", 6)
	sw_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_switcher_panel.add_child(sw_col)

	var sw_top := HBoxContainer.new()
	sw_col.add_child(sw_top)
	_switcher_title.name = "WaySwitcherTitle"
	_switcher_title.text = _t("ui.way.switcher_title")
	_switcher_title.theme_type_variation = &"WoodHeading"
	_switcher_title.add_theme_font_size_override("font_size", 16)
	_switcher_title.add_theme_color_override("font_color", Illustrated.BONE)
	_switcher_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sw_top.add_child(_switcher_title)
	_switcher_count.add_theme_font_size_override("font_size", 15)
	_switcher_count.add_theme_color_override("font_color", STAT_COLOUR)
	sw_top.add_child(_switcher_count)

	_switcher_sub.name = "WaySwitcherSub"
	_switcher_sub.text = _t("ui.way.switcher_sub")
	_switcher_sub.add_theme_font_size_override("font_size", 13)
	_switcher_sub.add_theme_color_override("font_color", NOTE_COLOUR)
	_switcher_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sw_col.add_child(_switcher_sub)

	var sw_rule := ColorRect.new()
	sw_rule.color = Color(Illustrated.BRASS_DIM, 0.55)
	sw_rule.custom_minimum_size = Vector2(0, 1)
	sw_col.add_child(sw_rule)

	var sw_scroll := ScrollContainer.new()
	sw_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sw_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sw_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sw_col.add_child(sw_scroll)

	_switcher_list.name = "WaySwitcherList"
	_switcher_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_switcher_list.add_theme_constant_override("separation", 6)
	sw_scroll.add_child(_switcher_list)

	# Right column: Way Header + optional Advisor unused-glimpse heads-up + 2D Graph Canvas + Floating D3 Node Card
	var right := VBoxContainer.new()
	right.name = "WayBoard"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	add_child(right)

	var hdr_plate := PanelContainer.new()
	hdr_plate.name = "WayHeader"
	var hdr_sb := StyleBoxFlat.new()
	hdr_sb.bg_color = Color("#1E120C")
	hdr_sb.border_color = Color(Illustrated.BRASS_DIM, 0.85)
	hdr_sb.set_border_width_all(1)
	hdr_sb.set_corner_radius_all(3)
	hdr_sb.content_margin_left = 12.0
	hdr_sb.content_margin_right = 12.0
	hdr_sb.content_margin_top = 6.0
	hdr_sb.content_margin_bottom = 6.0
	hdr_plate.add_theme_stylebox_override(&"panel", hdr_sb)
	right.add_child(hdr_plate)

	var hdr_row := HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 12)
	hdr_plate.add_child(hdr_row)
	var hdr_left := VBoxContainer.new()
	hdr_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_left.add_theme_constant_override("separation", 2)
	hdr_row.add_child(hdr_left)
	_header_title.name = "WayHeaderTitle"
	_header_title.add_theme_font_size_override("font_size", 18)
	_header_title.add_theme_color_override("font_color", Illustrated.BONE)
	hdr_left.add_child(_header_title)
	_header_sub.name = "WayHeaderSub"
	_header_sub.add_theme_font_size_override("font_size", 14)
	_header_sub.add_theme_color_override("font_color", NOTE_COLOUR)
	_header_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hdr_left.add_child(_header_sub)

	var hdr_right := HBoxContainer.new()
	hdr_right.add_theme_constant_override("separation", 10)
	hdr_right.alignment = BoxContainer.ALIGNMENT_END
	hdr_row.add_child(hdr_right)
	_header_state.name = "WayHeaderState"
	_header_state.add_theme_font_size_override("font_size", 15)
	_header_state.add_theme_color_override("font_color", STAT_COLOUR)
	_header_state.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hdr_right.add_child(_header_state)

	_btn_capstones.name = "WayCapstonesTipBtn"
	_btn_capstones.text = _t("ui.way.capstones_info")
	_btn_capstones.custom_minimum_size = Vector2(0, 32)
	_btn_capstones.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_btn_capstones.add_theme_font_size_override("font_size", 14)
	var cb_sb := Illustrated.box(Color("#2A1B12"), Illustrated.BRASS, 1, 0.0, 3)
	cb_sb.content_margin_left = 10.0
	cb_sb.content_margin_right = 10.0
	cb_sb.content_margin_top = 4.0
	cb_sb.content_margin_bottom = 4.0
	_btn_capstones.add_theme_stylebox_override(&"normal", cb_sb)
	_btn_capstones.add_theme_stylebox_override(&"hover", Illustrated.box(Color("#3C2719"), Illustrated.BRASS, 2, 6.0, 3))
	_btn_capstones.add_theme_stylebox_override(&"pressed", cb_sb)
	_btn_capstones.add_theme_color_override(&"font_color", Illustrated.BONE)
	_btn_capstones.add_theme_color_override(&"font_hover_color", Illustrated.BONE)
	TooltipLayer.set_tip(_btn_capstones, capstone_tooltip_content)
	hdr_right.add_child(_btn_capstones)

	# Advisor unused-glimpse heads-up strip (shown when realm >= glimpse_realm_min and can_glimpse; absent once used)
	_advisor_strip.name = "WayAdvisorStrip"
	var adv_sb := StyleBoxFlat.new()
	adv_sb.bg_color = Color("#241910")
	adv_sb.border_color = Color("#C9A25A", 0.85)
	adv_sb.set_border_width_all(1)
	adv_sb.set_corner_radius_all(3)
	adv_sb.content_margin_left = 10.0
	adv_sb.content_margin_right = 10.0
	adv_sb.content_margin_top = 4.0
	adv_sb.content_margin_bottom = 4.0
	_advisor_strip.add_theme_stylebox_override(&"panel", adv_sb)
	_advisor_strip.visible = false
	_advisor_label.name = "WayAdvisorLabel"
	_advisor_label.add_theme_font_size_override("font_size", 14)
	_advisor_label.add_theme_color_override("font_color", Color("#F3DFA8"))
	_advisor_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_advisor_strip.add_child(_advisor_label)
	right.add_child(_advisor_strip)

	# Canvas holder (contains interactive _WayCanvas + mouse-transparent floating D3 Node card + empty panel)
	_canvas_holder.name = "WayCanvasHolder"
	_canvas_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_canvas_holder)

	_canvas = _WayCanvas.new(self)
	_canvas.name = "WayGraphCanvas"
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas_holder.add_child(_canvas)

	# Floating mouse-transparent D3 Node Card (AccessKit LIVE_POLITE, >= 4.5:1 WCAG text contrast)
	_node_card.name = "WayNodeCard"
	_node_card.accessibility_live = AccessibilityServer.LIVE_POLITE
	var card_sb := StyleBoxFlat.new()
	card_sb.bg_color = CARD_BG
	card_sb.border_color = BORDER_BRASS
	card_sb.set_border_width_all(2)
	card_sb.set_corner_radius_all(3)
	card_sb.set_content_margin_all(10)
	_node_card.add_theme_stylebox_override(&"panel", card_sb)
	_node_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_node_card.visible = false
	_node_card_box.add_theme_constant_override("separation", 2)
	_node_card_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_node_card.add_child(_node_card_box)
	_canvas_holder.add_child(_node_card)

	# Empty-state panel when player has not glimpsed any Way yet
	_empty_panel.name = "WayEmptyPanel"
	var emp_sb := StyleBoxFlat.new()
	emp_sb.bg_color = Color("#16100C", 0.94)
	emp_sb.border_color = Illustrated.BRASS_DIM
	emp_sb.set_border_width_all(1)
	emp_sb.set_corner_radius_all(4)
	emp_sb.set_content_margin_all(18)
	_empty_panel.add_theme_stylebox_override(&"panel", emp_sb)
	_empty_panel.set_anchors_preset(Control.PRESET_CENTER)
	_empty_panel.custom_minimum_size = Vector2(520, 0)
	_empty_panel.offset_left = -260.0
	_empty_panel.offset_right = 260.0
	_empty_panel.offset_top = -90.0
	_empty_panel.offset_bottom = 90.0
	_empty_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_empty_panel.visible = false
	var emp_col := VBoxContainer.new()
	emp_col.add_theme_constant_override("separation", 8)
	_empty_panel.add_child(emp_col)
	_empty_title.name = "WayEmptyTitle"
	_empty_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_title.add_theme_font_size_override("font_size", 19)
	_empty_title.add_theme_color_override("font_color", STAT_COLOUR)
	emp_col.add_child(_empty_title)
	_empty_body.name = "WayEmptyBody"
	_empty_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty_body.add_theme_font_size_override("font_size", 15)
	_empty_body.add_theme_color_override("font_color", NOTE_COLOUR)
	emp_col.add_child(_empty_body)
	_canvas_holder.add_child(_empty_panel)


## Refreshes static Way view chrome labels in place for the active [Loc].
func refresh_chrome_locale() -> void:
	_switcher_title.text = _t("ui.way.switcher_title")
	_switcher_sub.text = _t("ui.way.switcher_sub")
	_btn_capstones.text = _t("ui.way.capstones_info")


## Refreshes static chrome, switcher, header, and graph canvas in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	refresh_chrome_locale()
	if not _data.is_empty():
		_rebuild_switcher()
		_sync_header_and_empty()
		if _card_node_id >= 0 and _node_card.visible:
			_card_node_id = -2
			_hide_card()
		if _canvas != null:
			_canvas.queue_redraw()


## Refreshes the view from [param ways_data] (pure-peek output of [method GameQuery.dao_ways]).
func set_view(ways_data: Dictionary, is_locked: bool) -> void:
	refresh_chrome_locale()
	_data = ways_data
	locked = is_locked or bool(_data.get("event_waiting", false))
	_node_cost = maxi(1, int(_data.get("node_cost", 2)))
	_ways = Array(_data.get("ways", []))
	_switcher_panel.custom_minimum_size.x = 216.0 if compact else 264.0

	var prev_active: String = _active_way_id
	var active_found: bool = false
	for raw_w in _ways:
		if raw_w is Dictionary and str((raw_w as Dictionary).get("id", "")) == _active_way_id:
			active_found = true
			break
	if not active_found:
		_active_way_id = str((_ways[0] as Dictionary).get("id", "")) if not _ways.is_empty() else ""

	# Prune stale pending plan if its Way is no longer present or nodes were already opened
	if _plan_way_id != "" and _way_by_id(_plan_way_id).is_empty():
		_plan_way_id = ""
		_plan.clear()
	_revalidate_plan()

	var active_w: Dictionary = active_way()
	_rebuild_active_caches(active_w)
	_canvas.setup_way(active_w)
	_canvas.set_accessibility(reduced_motion or (DisplayServer.accessibility_should_reduce_animation() == 1), colourblind)
	if prev_active != _active_way_id or not _canvas.is_fitted():
		_canvas.fit()
	if _search_query != "":
		apply_search(_search_query)
	_rebuild_switcher()
	_sync_header_and_empty()
	_hide_card()
	_canvas.queue_redraw()


## Applies reduced-motion and red-green colourblind settings.
func set_accessibility(reduced_on: bool, colourblind_on: bool) -> void:
	reduced_motion = reduced_on or (DisplayServer.accessibility_should_reduce_animation() == 1)
	colourblind = colourblind_on
	if _canvas != null:
		_canvas.set_accessibility(reduced_motion, colourblind)


## Returns the currently selected Way dictionary, or `{}`.
func active_way() -> Dictionary:
	return _way_by_id(_active_way_id)


## Returns the currently active Way ID (`""` if no Way glimpsed).
func active_way_id() -> String:
	return _active_way_id


## Returns all glimpsed Ways listed in the switcher.
func glimpsed_ways() -> Array:
	return _ways.duplicate()


## Selects glimpsed Way [param way_id].
func select_way(way_id: String) -> bool:
	if _way_by_id(way_id).is_empty():
		return false
	if way_id == _active_way_id:
		return true
	_active_way_id = way_id
	_selected_node_id = -1
	_hovered_node_id = -1
	_hide_card()
	var w: Dictionary = active_way()
	_rebuild_active_caches(w)
	_canvas.setup_way(w)
	_canvas.fit()
	if _search_query != "":
		apply_search(_search_query)
	_rebuild_switcher()
	_sync_header_and_empty()
	_canvas.queue_redraw()
	plan_changed.emit()
	return true


## Returns a copy of the ordered pending node IDs for the active plan.
func plan() -> Array:
	return _plan.duplicate()


## Returns the Way ID that owns the pending plan (`""` if no plan).
func plan_way_id() -> String:
	return _plan_way_id if not _plan.is_empty() else ""


## Number of pending Way nodes queued.
func plan_node_count() -> int:
	return _plan.size()


## Total shared-pool point cost of the pending Way plan (`plan.size() * node_cost`, flat `2 pts/node`).
func plan_cost() -> int:
	return _plan.size() * _node_cost


## Cost per Way node (`2` under Locked Ruling A1).
func node_cost() -> int:
	return _node_cost


## True if any Way node is pending in UI-session memory.
func has_uncommitted() -> bool:
	return not _plan.is_empty()


## Clears the pending Way plan.
func reset_plan() -> void:
	_plan.clear()
	_plan_way_id = ""
	_hide_card()
	_rebuild_switcher()
	_sync_header_and_empty()
	if _canvas != null:
		_canvas.set_route([])
		_canvas.queue_redraw()
	plan_changed.emit()


## Clears the current keyboard/click node selection and hides the floating D3 Node card.
func clear_selection() -> bool:
	if _selected_node_id >= 0 or _node_card.visible:
		_selected_node_id = -1
		_hovered_node_id = -1
		_hide_card()
		if _canvas != null:
			_canvas.queue_redraw()
		return true
	return false


## Returns the graph canvas control (for focus, tests, and zoom/pan helpers).
func graph_canvas() -> Control:
	return _canvas


## Returns the first focusable control on this view (the graph canvas).
func first_focus() -> Control:
	return _canvas


## Zooms the active Way graph by [param factor] about [param pivot] (defaults to canvas centre).
func zoom_by(factor: float, pivot: Vector2 = Vector2.INF) -> void:
	if _canvas != null:
		_canvas.zoom_by(factor, pivot)


## Pans the active Way graph by [param delta] pixels.
func pan(delta: Vector2) -> void:
	if _canvas != null:
		_canvas.pan(delta)


## Fits the entire active Way graph inside the viewport.
func fit_graph() -> void:
	if _canvas != null:
		_canvas.fit()


## Centres the viewport on the player's open nodes in the active Way.
func centre_on_open() -> void:
	if _canvas != null:
		_canvas.centre_on_open()


## Centres the viewport on [param node_id] and opens its floating D3 Node card (useful for search & visual captures).
func focus_node(node_id: int, zoom_scale: float = -1.0, card_anchor_override: Vector2 = Vector2.INF) -> void:
	if not _node_map_cache.has(node_id) or _canvas == null:
		return
	_selected_node_id = node_id
	if zoom_scale > 0.0:
		_canvas.centre_on(node_id, zoom_scale)
	else:
		_canvas.centre_on(node_id, _canvas.scale_px())
	var at: Vector2 = card_anchor_override if card_anchor_override != Vector2.INF else _canvas.screen_pos_of(node_id)
	_card_node_id = -2
	_show_card(node_id, at)
	_canvas.queue_redraw()


## Returns the text of all visible Labels in the floating D3 Node card (for tests).
func card_text() -> String:
	var out: PackedStringArray = []
	for l in _node_card_box.find_children("*", "Label", true, false):
		var t: String = (l as Label).text
		if t != "":
			out.append(t)
	return "\n".join(out)


## Returns the visible Advisor heads-up text (or empty-state body when no Ways are glimpsed).
func advisor_heads_up_text() -> String:
	if _empty_panel.visible:
		return _empty_body.text
	return _advisor_label.text if _advisor_strip.visible else ""


## Applies a diacritic-folded search query (`TextNorm.fold()`) over the active Way's nodes.
## Returns the number of matching nodes.
func apply_search(text: String) -> int:
	_search_query = text
	var q: String = TextNorm.fold(text.strip_edges())
	_matches.clear()
	if q.length() >= 2:
		_ensure_search_index()
		for raw_id in _search_index:
			if str(_search_index[raw_id]).contains(q):
				_matches.append(int(raw_id))
	_matches.sort()
	_match_at = -1
	if _canvas != null:
		_canvas.set_matches(_matches)
	return _matches.size()


## Cycles to the next search match, centres on it, selects it, and shows its D3 Node card (`LIVE_POLITE`).
func next_match() -> int:
	if _matches.is_empty():
		return -1
	_match_at = (_match_at + 1) % _matches.size()
	var nid: int = int(_matches[_match_at])
	focus_node(nid, maxf(18.0, _canvas.scale_px() if _canvas != null else 18.0))
	return nid


## Plans the shortest legal route from `open ∪ _plan` to [param node_id], or removes [param node_id]
## and everything planned after it if already in `_plan`. Returns true when `_plan` changed.
func click_node(node_id: int) -> bool:
	graph_interacted.emit()
	if node_id < 0 or not _node_map_cache.has(node_id):
		return false
	_selected_node_id = node_id
	if locked:
		_card_node_id = -2
		_show_card(node_id, _canvas.screen_pos_of(node_id))
		_canvas.queue_redraw()
		return false
	if _plan_way_id == _active_way_id:
		var idx: int = _plan.find(node_id)
		if idx >= 0:
			_plan = _plan.slice(0, idx)
			if _plan.is_empty():
				_plan_way_id = ""
			_rebuild_switcher()
			_sync_header_and_empty()
			_card_node_id = -2
			_show_card(node_id, _canvas.screen_pos_of(node_id))
			_canvas.queue_redraw()
			plan_changed.emit()
			return true
	return plan_route_to(node_id)


## Plans the shortest legal route to [param node_id] on the active Way. Returns true if nodes were added.
func plan_route_to(node_id: int) -> bool:
	if locked or _active_way_id == "" or not _node_map_cache.has(node_id):
		return false
	if _plan_way_id != "" and _plan_way_id != _active_way_id:
		_plan.clear()
		_plan_way_id = ""
	var route_info: Dictionary = compute_route(node_id)
	if not bool(route_info.get("ok", false)):
		_card_node_id = -2
		if _canvas != null:
			_show_card(node_id, _canvas.screen_pos_of(node_id))
			_canvas.queue_redraw()
		return false
	var r: Array = Array(route_info.get("route", []))
	if r.is_empty():
		return false
	_plan_way_id = _active_way_id
	for raw_n in r:
		var nid: int = int(raw_n)
		if not _plan.has(nid):
			_plan.append(nid)
	_selected_node_id = node_id
	_rebuild_switcher()
	_sync_header_and_empty()
	_card_node_id = -2
	if _canvas != null:
		_show_card(node_id, _canvas.screen_pos_of(node_id))
		_canvas.queue_redraw()
	plan_changed.emit()
	return true


## Computes the shortest legal BFS route from `open ∪ active_plan` to [param target_id] inside the active Way.
## Returns `{ok, route, cost, shortfall, reason, route_stats}`.
func compute_route(target_id: int) -> Dictionary:
	var w: Dictionary = active_way()
	if w.is_empty() or not _node_map_cache.has(target_id):
		return {"ok": false, "route": [], "cost": 0, "shortfall": 0, "reason": _t("ui.way.err.unknown_node"), "route_stats": []}
	var nd: Dictionary = _node_map_cache[target_id] as Dictionary
	if bool(nd.get("open", false)):
		return {"ok": false, "route": [], "cost": 0, "shortfall": 0, "reason": _t("ui.dao_do.allocated"), "route_stats": []}
	if _plan_way_id == _active_way_id and _plan.has(target_id):
		return {"ok": false, "route": [], "cost": 0, "shortfall": 0, "reason": _t("ui.dao_do.in_the_plan_click_to_take_it_out"), "route_stats": []}
	if bool(nd.get("rival_locked", false)):
		return {"ok": false, "route": [], "cost": 0, "shortfall": 0, "reason": str(nd.get("lock_reason", _t("ui.way.err.rival_locked"))), "route_stats": []}
	if bool(nd.get("dead_end", false)):
		return {"ok": false, "route": [], "cost": 0, "shortfall": 0, "reason": str(nd.get("lock_reason", _t("ui.way.err.shared_minor_held"))), "route_stats": []}
	var plan_rival_msg: String = _plan_rival_conflict_reason(nd)
	if plan_rival_msg != "":
		return {"ok": false, "route": [], "cost": 0, "shortfall": 0, "reason": plan_rival_msg, "route_stats": []}

	# Multi-source BFS starting from all open + currently planned nodes in this Way
	var owned: Dictionary = {}
	for raw_o in Array(w.get("open_nodes", [])):
		owned[int(raw_o)] = true
	if _plan_way_id == _active_way_id:
		for raw_p in _plan:
			owned[int(raw_p)] = true
	if owned.is_empty():
		owned[int(w.get("start_id", 0))] = true

	var parent: Dictionary = {}
	var queue: Array[int] = []
	for oid in owned:
		var o_i: int = int(oid)
		parent[o_i] = o_i
		queue.append(o_i)
	var head: int = 0
	var found: bool = false
	while head < queue.size():
		var u: int = queue[head]
		head += 1
		var nbs: PackedInt32Array = _adj_cache.get(u, PackedInt32Array())
		for v in nbs:
			if parent.has(v):
				continue
			if v != target_id:
				var vnd: Dictionary = _node_map_cache.get(v, {}) as Dictionary
				if vnd.is_empty() or bool(vnd.get("rival_locked", false)) or bool(vnd.get("dead_end", false)):
					continue
				if _plan_rival_conflict_reason(vnd) != "":
					continue
			parent[v] = u
			if v == target_id:
				found = true
				break
			queue.append(v)
		if found:
			break
	if not found:
		return {"ok": false, "route": [], "cost": 0, "shortfall": 0, "reason": _t("ui.way.err.no_legal_route"), "route_stats": []}

	var rev: Array = []
	var cur: int = target_id
	while not owned.has(cur):
		rev.append(cur)
		cur = int(parent[cur])
	rev.reverse()

	var route_cost: int = rev.size() * _node_cost
	var unspent_after_plan: int = maxi(0, int(_data.get("points", 0)) - plan_cost())
	var shortfall: int = maxi(0, route_cost - unspent_after_plan)
	return {
		"ok": true,
		"route": rev,
		"cost": route_cost,
		"shortfall": shortfall,
		"reason": "",
		"route_stats": _summarize_nodes(rev),
	}


## Moves keyboard/gamepad selection spatially in [param dir] to the nearest neighbour node.
func step_selection(dir: Vector2) -> void:
	var w: Dictionary = active_way()
	if w.is_empty() or _canvas == null:
		return
	var from_id: int = _selected_node_id if _selected_node_id >= 0 else int(w.get("start_id", 0))
	if not _node_map_cache.has(from_id):
		return
	var from_nd: Dictionary = _node_map_cache[from_id] as Dictionary
	# Note: screen Y is inverted from world Y (+y up), so flip dir.y when comparing world coords
	var world_dir := Vector2(dir.x, -dir.y).normalized()
	var p0 := Vector2(float(from_nd.get("x", 0.0)), float(from_nd.get("y", 0.0)))
	var best: int = -1
	var best_score: float = -INF
	var nbs: PackedInt32Array = _adj_cache.get(from_id, PackedInt32Array())
	for nb in nbs:
		var nd: Dictionary = _node_map_cache.get(nb, {}) as Dictionary
		if nd.is_empty():
			continue
		var d := Vector2(float(nd.get("x", 0.0)), float(nd.get("y", 0.0))) - p0
		if d.length_squared() < 1e-6:
			continue
		var align: float = d.normalized().dot(world_dir)
		if align > 0.2 and align > best_score:
			best_score = align
			best = nb
	if best >= 0:
		focus_node(best)


## Returns aggregated net stat / Effect lines for the current pending Way plan (for D1 Points & Apply tooltips).
func pending_plan_stat_lines() -> Array:
	if _plan.is_empty() or _plan_way_id == "":
		return []
	if _plan_way_id == _active_way_id:
		return _summarize_nodes(_plan)
	var w: Dictionary = _way_by_id(_plan_way_id)
	if w.is_empty():
		return []
	var nmap: Dictionary = {}
	for nv in Array(w.get("nodes", [])):
		if nv is Dictionary:
			nmap[int((nv as Dictionary).get("id", -1))] = nv
	return _summarize_nodes_with_map(_plan, nmap)


## Builds rich `TooltipLayer` content summarizing all capstones, `closes` costs, rivals, and rules
## of the currently active Way (`ADR-0005`, `AC-DAO-15`).
func capstone_tooltip_content(_at: Vector2 = Vector2.INF) -> Dictionary:
	var w: Dictionary = active_way()
	if w.is_empty():
		return {
			"id": "way_capstones_empty",
			"title": _t("ui.way.capstones_title"),
			"summary": _t("ui.way.empty_short"),
		}
	var wname: String = str(w.get("name", _active_way_id))
	var wtitle: String = str(w.get("title", ""))
	var state_lbl: String = _state_label(str(w.get("state", "glimpsed")))
	var lines: Array = []
	var cap_count: int = 0
	for raw_n in Array(w.get("nodes", [])):
		if not (raw_n is Dictionary):
			continue
		var nd: Dictionary = raw_n as Dictionary
		if str(nd.get("kind", "")) != "capstone":
			continue
		cap_count += 1
		var cname: String = str(nd.get("name", "#%d" % int(nd.get("id", -1))))
		var closes: String = str(nd.get("closes", ""))
		var status_tag: String = ""
		if bool(nd.get("open", false)):
			status_tag = " [" + _t("ui.dao_do.allocated") + "]"
		elif bool(nd.get("rival_locked", false)):
			status_tag = " [" + _t("ui.way.rival_locked_tag") + "]"
		var rivals: Array = Array(nd.get("rivals", []))
		var riv_part: String = ""
		if not rivals.is_empty():
			var rnames: PackedStringArray = PackedStringArray(rivals.map(func(x): return _format_rival_ref_short(str(x))))
			riv_part = " · %s: %s" % [_t("ui.way.rivals_label"), ", ".join(rnames)]
		var detail: String = ("%s: %s" % [_t("ui.way.closes_label"), closes]) if closes != "" else ""
		lines.append("• %s%s — %s%s" % [cname, status_tag, detail, riv_part])
	return {
		"id": "way_capstones:" + _active_way_id,
		"title": "%s — %s" % [wname, _t("ui.way.capstones_title")],
		"fact": "%s · %s · %d %s" % [wtitle, state_lbl, cap_count, _t("ui.way.capstones_word")],
		"summary": "",
		"lines": lines,
	}


## Builds rich `TooltipLayer` content for a single Way node (capstone, Effect, rivals, curved marginal gains).
func node_tooltip_content(node_id: int) -> Dictionary:
	var nd: Dictionary = _node_map_cache.get(node_id, {}) as Dictionary
	if nd.is_empty():
		return {}
	var title: String = str(nd.get("name", "#%d" % node_id))
	var kind_lbl: String = _kind_label(str(nd.get("kind", "small")), str(nd.get("effect_tier", "")))
	var facet_lbl: String = _facet_label(str(nd.get("facet", "")))
	var lines: Array = []
	for ml in Array(nd.get("mod_lines", [])):
		lines.append(str(ml))
	for mg in Array(nd.get("marginal_gains", [])):
		if mg is Dictionary:
			var mline: String = _format_marginal_line(mg as Dictionary)
			if mline != "":
				lines.append(mline)
	var eff: String = str(nd.get("effect", ""))
	if eff != "":
		var rule_txt: String = str(effect_rules.get(eff, ""))
		lines.append("%s: %s" % [_t("ui.dao_do.effect"), eff])
		if rule_txt != "":
			lines.append(rule_txt)
	var closes: String = str(nd.get("closes", ""))
	if closes != "":
		lines.append(_t("ui.dao_do.price", {"p0": closes}))
	if bool(nd.get("rival_locked", false)):
		lines.append("✗ " + str(nd.get("lock_reason", "")))
	elif bool(nd.get("shared_minor_duplicate", false)):
		lines.append(str(nd.get("lock_reason", _t("ui.way.shared_minor_suppressed"))))
	return {
		"id": "way_node:%s:%d" % [_active_way_id, node_id],
		"title": title,
		"fact": "%s · %s · %d pts" % [kind_lbl, facet_lbl, int(nd.get("cost", _node_cost))],
		"summary": str(nd.get("advisor_text", "")),
		"lines": lines,
	}


# --- Internal Helpers -----------------------------------------------------------------------------

func _way_by_id(wid: String) -> Dictionary:
	for raw_w in _ways:
		if raw_w is Dictionary and str((raw_w as Dictionary).get("id", "")) == wid:
			return raw_w as Dictionary
	return {}


func _rebuild_active_caches(w: Dictionary) -> void:
	_node_map_cache.clear()
	_adj_cache.clear()
	_search_index.clear()
	_search_index_dirty = true
	if w.is_empty():
		return
	for raw_n in Array(w.get("nodes", [])):
		if not (raw_n is Dictionary):
			continue
		var nd: Dictionary = raw_n as Dictionary
		var nid: int = int(nd.get("id", -1))
		_node_map_cache[nid] = nd
		_adj_cache[nid] = PackedInt32Array()
	for raw_e in Array(w.get("edges", [])):
		if not (raw_e is Array) or (raw_e as Array).size() != 2:
			continue
		var u: int = int((raw_e as Array)[0])
		var v: int = int((raw_e as Array)[1])
		if _adj_cache.has(u):
			var au: PackedInt32Array = _adj_cache[u] as PackedInt32Array
			if not au.has(v):
				au.append(v)
				_adj_cache[u] = au
		if _adj_cache.has(v):
			var av: PackedInt32Array = _adj_cache[v] as PackedInt32Array
			if not av.has(u):
				av.append(u)
				_adj_cache[v] = av


func _ensure_search_index() -> void:
	if not _search_index_dirty:
		return
	_search_index_dirty = false
	_search_index.clear()
	var w: Dictionary = active_way()
	if w.is_empty():
		return
	var facet_names: Dictionary = {}
	for raw_f in Array(w.get("facets", [])):
		if raw_f is Dictionary:
			var fd: Dictionary = raw_f as Dictionary
			facet_names[str(fd.get("id", ""))] = "%s %s" % [str(fd.get("name", "")), str(fd.get("gloss", ""))]
	for raw_n in Array(w.get("nodes", [])):
		if not (raw_n is Dictionary):
			continue
		var nd: Dictionary = raw_n as Dictionary
		var nid: int = int(nd.get("id", -1))
		var words := PackedStringArray([
			str(nd.get("name", "")),
			str(nd.get("kind", "")),
			str(facet_names.get(str(nd.get("facet", "")), "")),
			str(nd.get("effect", "")),
			str(nd.get("closes", "")),
			str(effect_rules.get(str(nd.get("effect", "")), "")),
		])
		for ml in Array(nd.get("mod_lines", [])):
			words.append(str(ml))
		for raw_m in Array(nd.get("mods", [])):
			if raw_m is Dictionary:
				words.append(str((raw_m as Dictionary).get("stat", "")).replace("_", " "))
		_search_index[nid] = TextNorm.fold(" ".join(words))


func _revalidate_plan() -> void:
	if _plan.is_empty() or _plan_way_id == "":
		return
	var w: Dictionary = _way_by_id(_plan_way_id)
	if w.is_empty():
		_plan.clear()
		_plan_way_id = ""
		return
	var open_set: Dictionary = {}
	for raw_o in Array(w.get("open_nodes", [])):
		open_set[int(raw_o)] = true
	var nmap: Dictionary = {}
	var adj: Dictionary = {}
	for raw_n in Array(w.get("nodes", [])):
		if raw_n is Dictionary:
			var nid: int = int((raw_n as Dictionary).get("id", -1))
			nmap[nid] = raw_n
			adj[nid] = PackedInt32Array()
	for raw_e in Array(w.get("edges", [])):
		if raw_e is Array and (raw_e as Array).size() == 2:
			var u: int = int((raw_e as Array)[0])
			var v: int = int((raw_e as Array)[1])
			if adj.has(u):
				var au: PackedInt32Array = adj[u] as PackedInt32Array
				au.append(v)
				adj[u] = au
			if adj.has(v):
				var av: PackedInt32Array = adj[v] as PackedInt32Array
				av.append(u)
				adj[v] = av
	var kept: Array = []
	for raw_p in _plan:
		var nid: int = int(raw_p)
		if open_set.has(nid) or not nmap.has(nid):
			continue
		var nd: Dictionary = nmap[nid] as Dictionary
		if bool(nd.get("rival_locked", false)) or bool(nd.get("dead_end", false)):
			continue
		var has_nb: bool = false
		for nb in (adj.get(nid, PackedInt32Array()) as PackedInt32Array):
			if open_set.has(nb):
				has_nb = true
				break
		if not has_nb:
			continue
		open_set[nid] = true
		kept.append(nid)
	_plan = kept
	if _plan.is_empty():
		_plan_way_id = ""


func _plan_rival_conflict_reason(nd: Dictionary) -> String:
	if _plan_way_id != _active_way_id or _plan.is_empty() or str(nd.get("kind", "")) != "capstone":
		return ""
	var my_ref: String = "%s:%d" % [_active_way_id, int(nd.get("id", -1))]
	var my_rivals: Array = Array(nd.get("rivals", []))
	for raw_pid in _plan:
		var pid: int = int(raw_pid)
		var pnd: Dictionary = _node_map_cache.get(pid, {}) as Dictionary
		if pnd.is_empty() or str(pnd.get("kind", "")) != "capstone":
			continue
		var pref: String = "%s:%d" % [_active_way_id, pid]
		var privals: Array = Array(pnd.get("rivals", []))
		if my_rivals.has(pref) or privals.has(my_ref):
			return _t("ui.way.err.rival_in_plan", {"name": str(pnd.get("name", pref))})
	return ""


func _summarize_nodes(node_ids: Array) -> Array:
	return _summarize_nodes_with_map(node_ids, _node_map_cache)


func _summarize_nodes_with_map(node_ids: Array, nmap: Dictionary) -> Array:
	var lines: Array = []
	var stat_counts: Dictionary = {}
	var order: Array[String] = []
	for raw_id in node_ids:
		var nd: Dictionary = nmap.get(int(raw_id), {}) as Dictionary
		if nd.is_empty():
			continue
		var eff: String = str(nd.get("effect", ""))
		if eff != "":
			var kind_s: String = _t("ui.way.kind.capstone") if str(nd.get("kind", "")) == "capstone" else _t("ui.dao_do.effect")
			var entry: String = "%s: %s" % [kind_s, str(nd.get("name", eff))]
			if not lines.has(entry):
				lines.append(entry)
		for raw_ml in Array(nd.get("mod_lines", [])):
			var ml: String = str(raw_ml)
			if not stat_counts.has(ml):
				stat_counts[ml] = 0
				order.append(ml)
			stat_counts[ml] = int(stat_counts[ml]) + 1
	for ml in order:
		var cnt: int = int(stat_counts[ml])
		lines.append(("%s (×%d)" % [ml, cnt]) if cnt > 1 else ml)
	return lines


func _rebuild_switcher() -> void:
	for c in _switcher_list.get_children():
		_switcher_list.remove_child(c)
		c.queue_free()
	var max_w: int = maxi(DaoWay.BASE_MAX_WAYS, int(_data.get("max_ways", DaoWay.BASE_MAX_WAYS)))
	_switcher_count.text = "(%d/%d)" % [_ways.size(), max_w]
	if _ways.is_empty():
		var none := Label.new()
		none.text = _t("ui.way.no_ways_glimpsed_short")
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		none.add_theme_font_size_override("font_size", 14)
		none.add_theme_color_override("font_color", NOTE_COLOUR)
		_switcher_list.add_child(none)
		return
	for i in _ways.size():
		var w: Dictionary = _ways[i] as Dictionary
		var wid: String = str(w.get("id", ""))
		var wname: String = str(w.get("name", wid))
		var wtitle: String = str(w.get("title", ""))
		var state: String = str(w.get("state", "glimpsed"))
		var is_avatar: bool = bool(w.get("is_avatar_dao", false))
		var state_lbl: String = _state_label(state)
		var spent: int = int(w.get("points_spent", 0))
		var open_n: int = Array(w.get("open_nodes", [])).size()
		var total_n: int = Array(w.get("nodes", [])).size()
		var planned_pts: int = plan_cost() if _plan_way_id == wid else 0
		var is_sel: bool = (wid == _active_way_id)

		var btn := Button.new()
		btn.name = "WayBtn_" + wid
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.custom_minimum_size = Vector2(0, 62)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pts_s: String = "%d pts" % spent + ((" (+%d)" % planned_pts) if planned_pts > 0 else "")
		var av_tag: String = (" · " + _t("ui.way.avatar_badge")) if is_avatar else ""
		btn.text = "%s  [%s]%s\n%s · %d/%d · %s" % [wname, state_lbl, av_tag, wtitle, open_n, total_n, pts_s]
		btn.add_theme_font_size_override("font_size", 14)
		var bg_c: Color = Color("#342116") if is_sel else Color("#22150E")
		var bd_c: Color = Illustrated.BRASS if is_sel else Illustrated.BRASS_DIM
		var sb := Illustrated.box(bg_c, bd_c, 2 if is_sel else 1, 0.0, 3)
		sb.content_margin_left = 10.0
		sb.content_margin_right = 10.0
		sb.content_margin_top = 6.0
		sb.content_margin_bottom = 6.0
		btn.add_theme_stylebox_override(&"normal", sb)
		btn.add_theme_stylebox_override(&"hover", Illustrated.box(Color("#3D271A"), Illustrated.BRASS, 2 if is_sel else 1, 8.0, 3))
		btn.add_theme_stylebox_override(&"pressed", sb)
		btn.add_theme_color_override(&"font_color", STATE_COLOURS.get(state, Illustrated.BONE) if is_sel else Illustrated.BONE)
		btn.add_theme_color_override(&"font_hover_color", Illustrated.BONE)
		btn.accessibility_name = "%s, %s%s, %d of %d nodes, %s" % [wname, state_lbl, (", " + _t("ui.way.avatar_badge")) if is_avatar else "", open_n, total_n, pts_s]
		var facet_list: PackedStringArray = []
		for raw_f in Array(w.get("facets", [])):
			if raw_f is Dictionary:
				facet_list.append("%s (%s)" % [str((raw_f as Dictionary).get("name", "")), str((raw_f as Dictionary).get("gloss", ""))])
		var tip_lines: Array = [_t("ui.way.facets_prefix", {"facets": ", ".join(facet_list)})]
		if is_avatar:
			tip_lines.append(_t("ui.way.avatar_stat_notice"))
		TooltipLayer.set_tip(btn, {
			"id": "way_switch:" + wid,
			"title": "%s — %s" % [wname, wtitle],
			"fact": "%s%s · %d/%d nodes · %s" % [state_lbl, av_tag, open_n, total_n, pts_s],
			"summary": "%s — %s" % [str(w.get("gloss", "")), str(w.get("summary", ""))],
			"lines": tip_lines,
		})
		btn.pressed.connect(select_way.bind(wid))
		_switcher_list.add_child(btn)


func _sync_header_and_empty() -> void:
	var unspent: int = int(_data.get("points", 0))
	var can_glimpse: bool = bool(_data.get("can_glimpse", false))
	var is_avatar_glimpse: bool = str(_data.get("glimpse_slot_key", "")) == DaoWay.AVATAR_GLIMPSE_KEY
	var realm_i: int = int(_data.get("realm", 0))
	var realm_min: int = int(_data.get("glimpse_realm_min", 1))
	var cap_pts: int = 10 * _node_cost

	if can_glimpse and realm_i >= realm_min:
		var adv_key: String = "ui.way.advisor_avatar_glimpse" if is_avatar_glimpse else "ui.way.advisor_unused_glimpse"
		_advisor_label.text = _t(adv_key, {
			"unspent": unspent,
			"cost": _node_cost,
			"cap_pts": cap_pts,
		})
		_advisor_strip.visible = not _ways.is_empty()
	else:
		_advisor_label.text = ""
		_advisor_strip.visible = false

	var w: Dictionary = active_way()
	if w.is_empty():
		_header_title.text = _t("ui.way.no_way_glimpsed_title")
		_header_sub.text = _t("ui.way.no_way_glimpsed_sub")
		_header_state.text = ""
		_btn_capstones.visible = false
		_empty_panel.visible = true
		_empty_title.text = _t("ui.way.no_way_glimpsed_title")
		if can_glimpse and realm_i >= realm_min:
			var emp_key: String = "ui.way.advisor_avatar_glimpse" if is_avatar_glimpse else "ui.way.advisor_unused_glimpse"
			_empty_body.text = _t(emp_key, {
				"unspent": unspent,
				"cost": _node_cost,
				"cap_pts": cap_pts,
			})
		elif realm_i < realm_min:
			_empty_body.text = _t("ui.way.empty_pre_foundation", {"unspent": unspent, "cost": _node_cost, "cap_pts": cap_pts})
		else:
			_empty_body.text = _t("ui.way.empty_glimpse_spent", {"unspent": unspent})
		return

	_empty_panel.visible = false
	_btn_capstones.visible = true
	var wname: String = str(w.get("name", _active_way_id))
	var wtitle: String = str(w.get("title", ""))
	var wgloss: String = str(w.get("gloss", ""))
	var state: String = str(w.get("state", "glimpsed"))
	var is_avatar: bool = bool(w.get("is_avatar_dao", false))
	var state_lbl: String = _state_label(state)
	var spent: int = int(w.get("points_spent", 0))
	var open_n: int = Array(w.get("open_nodes", [])).size()
	var total_n: int = Array(w.get("nodes", [])).size()
	var pl_pts: int = plan_cost() if _plan_way_id == _active_way_id else 0
	_header_title.text = "%s  ·  %s" % [wname, wtitle]
	var sub_base: String = wgloss if compact else ("%s  —  %s" % [wgloss, str(w.get("summary", ""))])
	_header_sub.text = ("%s  ·  %s" % [_t("ui.way.avatar_stat_notice"), sub_base]) if is_avatar else sub_base
	var av_badge: String = ("  ·  " + _t("ui.way.avatar_badge")) if is_avatar else ""
	_header_state.text = "%s%s  ·  %d/%d  ·  %d pts%s" % [
		state_lbl, av_badge, open_n, total_n, spent, (" (+%d)" % pl_pts) if pl_pts > 0 else ""
	]
	_header_state.add_theme_color_override("font_color", STATE_COLOURS.get(state, STAT_COLOUR))


func _on_canvas_hover(node_id: int, at: Vector2) -> void:
	if node_id < 0:
		_hovered_node_id = -1
		if _selected_node_id < 0:
			_hide_card()
		else:
			_card_node_id = -2
			_show_card(_selected_node_id, _canvas.screen_pos_of(_selected_node_id))
		return
	_hovered_node_id = node_id
	graph_interacted.emit()
	_show_card(node_id, at)


func _hide_card() -> void:
	_node_card.visible = false
	_card_node_id = -2
	if _canvas != null:
		_canvas.set_route([])


func _show_card(node_id: int, at: Vector2) -> void:
	var nd: Dictionary = _node_map_cache.get(node_id, {}) as Dictionary
	if nd.is_empty():
		_hide_card()
		return
	if node_id != _card_node_id:
		_card_node_id = node_id
		for c in _node_card_box.get_children():
			_node_card_box.remove_child(c)
			c.queue_free()

		var k: String = str(nd.get("kind", "small"))
		var tier: String = str(nd.get("effect_tier", ""))
		var title: String = str(nd.get("name", "#%d" % node_id))
		var facet_lbl: String = _facet_label(str(nd.get("facet", "")))
		var kind_lbl: String = _kind_label(k, tier)
		var is_open: bool = bool(nd.get("open", false))
		var is_planned: bool = (_plan_way_id == _active_way_id and _plan.has(node_id))
		var route_info: Dictionary = {} if (is_open or is_planned) else compute_route(node_id)
		var route_ids: Array = Array(route_info.get("route", []))
		if _canvas != null:
			_canvas.set_route(route_ids)

		_add_card_label(title, CLASS_COLOURS.get(k, Illustrated.BONE), 19 if k in ["capstone", "notable", "start"] else 16)
		var sub_s: String = "%s · %s" % [kind_lbl, facet_lbl] if facet_lbl != "" else kind_lbl
		_add_card_label(sub_s, AFFINITY_COLOUR, 15)
		_node_card_box.add_child(HSeparator.new())

		var spoken := PackedStringArray([title, sub_s])
		var mod_lines: Array = Array(nd.get("mod_lines", []))
		for ml in mod_lines:
			_add_card_label(str(ml), STAT_COLOUR, 15)
			spoken.append(str(ml))

		# Advisor curved-stat marginal gains & q-extras cap warnings (AC-DAO-09, AC-DAO-15)
		for raw_mg in Array(nd.get("marginal_gains", [])):
			if raw_mg is Dictionary:
				var mg_s: String = _format_marginal_line(raw_mg as Dictionary)
				if mg_s != "":
					var mg_col: Color = WARN_COLOUR if bool((raw_mg as Dictionary).get("above_cap", false)) else AFFINITY_COLOUR
					_add_card_label(mg_s, mg_col, 14)
					spoken.append(mg_s)

		var eff: String = str(nd.get("effect", ""))
		if eff != "":
			var eff_hdr: String = "%s: %s" % [kind_lbl, eff]
			_add_card_label(eff_hdr, Color("#F0B27A"), 15)
			spoken.append(eff_hdr)
			var rule_txt: String = str(effect_rules.get(eff, ""))
			if rule_txt != "":
				_add_card_label(rule_txt, NOTE_COLOUR, 14)
				spoken.append(rule_txt)
		var closes: String = str(nd.get("closes", ""))
		if closes != "":
			var cl_s: String = _t("ui.dao_do.price", {"p0": closes})
			_add_card_label(cl_s, WARN_COLOUR, 14)
			spoken.append(cl_s)
		var rivals: Array = Array(nd.get("rivals", []))
		if not rivals.is_empty():
			var riv_names: PackedStringArray = []
			for rv in rivals:
				riv_names.append(_format_rival_ref(str(rv)))
			var rv_s: String = "%s: %s" % [_t("ui.way.rivals_label"), ", ".join(riv_names)]
			_add_card_label(rv_s, WARN_COLOUR if bool(nd.get("rival_locked", false)) else HINT_COLOUR, 14)
			spoken.append(rv_s)
		if bool(nd.get("shared_minor_duplicate", false)):
			var sm_src: String = str(nd.get("shared_minor_source_way", ""))
			var sm_s: String = str(nd.get("lock_reason", _t("ui.way.shared_minor_suppressed")))
			if sm_s == "" and sm_src != "":
				sm_s = _t("ui.way.shared_minor_from", {"way": sm_src})
			_add_card_label(sm_s, WARN_COLOUR if bool(nd.get("dead_end", false)) else MINOR_DUP_COLOUR, 14)
			spoken.append(sm_s)
		var art_v: Variant = nd.get("art", null)
		if art_v != null and str(art_v) != "":
			var art_s: String = _t("ui.way.grants_art", {"art": str(art_v)})
			_add_card_label(art_s, AFFINITY_COLOUR, 14)
			spoken.append(art_s)
		if mod_lines.is_empty() and eff == "" and (art_v == null or str(art_v) == ""):
			_add_card_label(_t("ui.way.start_node_free") if k == "start" else _t("ui.dao_do.no_stats"), NOTE_COLOUR, 14)

		# Route summary for multi-node planned routes
		if not is_open and not is_planned and bool(route_info.get("ok", false)) and route_ids.size() > 1:
			var rstats: Array = Array(route_info.get("route_stats", []))
			if not rstats.is_empty():
				_node_card_box.add_child(HSeparator.new())
				_add_card_label(_t("ui.way.route_summary", {"nodes": route_ids.size(), "pts": int(route_info.get("cost", 0))}), HINT_COLOUR, 14)
				for rs in rstats.slice(0, 4):
					_add_card_label("  " + str(rs), STAT_COLOUR, 14)

		_node_card_box.add_child(HSeparator.new())
		var status_s: String = ""
		if is_open:
			status_s = _t("ui.way.start_node_free") if k == "start" else _t("ui.dao_do.allocated")
			_add_card_label(status_s, STAT_COLOUR, 15)
		elif is_planned:
			status_s = _t("ui.dao_do.in_the_plan_click_to_take_it_out")
			_add_card_label(status_s, LINK_PLAN, 15)
		elif not bool(route_info.get("ok", false)):
			status_s = "✗ " + str(route_info.get("reason", ""))
			_add_card_label(status_s, WARN_COLOUR, 15)
		else:
			var rcost: int = int(route_info.get("cost", _node_cost))
			var rshort: int = int(route_info.get("shortfall", 0))
			if rshort > 0:
				status_s = _t("ui.way.click_to_plan_shortfall", {"pts": rcost, "short": rshort})
				_add_card_label(status_s, WARN_COLOUR, 15)
			else:
				status_s = _t("ui.way.click_to_plan_pts", {"pts": rcost, "cost": _node_cost})
				_add_card_label(status_s, HINT_COLOUR, 15)
		spoken.append(status_s)
		_node_card.accessibility_name = ". ".join(spoken)
		_node_card.reset_size()

	_node_card.visible = true
	var area: Vector2 = _canvas_holder.size
	var cs: Vector2 = _node_card.get_combined_minimum_size()
	var pos: Vector2 = at + Vector2(20.0, 16.0)
	if pos.x + cs.x > area.x - 8.0:
		pos.x = at.x - cs.x - 20.0
	if pos.y + cs.y > area.y - 8.0:
		pos.y = maxf(8.0, area.y - cs.y - 8.0)
	_node_card.position = pos.max(Vector2(8.0, 8.0))


func _add_card_label(text: String, col: Color, px: int) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(268 if compact else 300, 0)
	l.add_theme_color_override("font_color", col)
	l.add_theme_font_size_override("font_size", px)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_node_card_box.add_child(l)


func _state_label(state: String) -> String:
	match state:
		"mastered":
			return _t("ui.way.state.mastered")
		"keystoned":
			return _t("ui.way.state.keystoned")
		_:
			return _t("ui.way.state.glimpsed")


func _kind_label(kind: String, tier: String) -> String:
	match kind:
		"start":
			return _t("ui.way.kind.start")
		"road":
			return _t("ui.dao_do.road")
		"small":
			return _t("ui.way.kind.small")
		"notable":
			if tier == "major":
				return _t("ui.way.kind.major_notable")
			elif tier == "minor":
				return _t("ui.way.kind.minor_notable")
			return _t("ui.dao_do.notable")
		"capstone":
			if tier == "enabler":
				return _t("ui.way.kind.enabler_capstone")
			return _t("ui.way.kind.keystone_capstone")
		_:
			return kind.capitalize()


func _facet_label(facet_id: String) -> String:
	if facet_id == "" or facet_id == "root":
		return _t("ui.way.facet.root")
	var w: Dictionary = active_way()
	for raw_f in Array(w.get("facets", [])):
		if raw_f is Dictionary and str((raw_f as Dictionary).get("id", "")) == facet_id:
			var fd: Dictionary = raw_f as Dictionary
			var fn: String = str(fd.get("name", facet_id))
			var fg: String = str(fd.get("gloss", ""))
			return "%s (%s)" % [fn, fg] if fg != "" else fn
	return facet_id.capitalize()


func _format_rival_ref(ref_s: String) -> String:
	var parts: PackedStringArray = ref_s.split(":")
	if parts.size() != 2:
		return ref_s
	var rwid: String = parts[0]
	var rnid: int = int(parts[1])
	var rw: Dictionary = _way_by_id(rwid)
	if not rw.is_empty():
		for nv in Array(rw.get("nodes", [])):
			if nv is Dictionary and int((nv as Dictionary).get("id", -1)) == rnid:
				return "%s (%s)" % [str((nv as Dictionary).get("name", ref_s)), str(rw.get("name", rwid))]
	return ref_s


func _format_rival_ref_short(ref_s: String) -> String:
	var parts: PackedStringArray = ref_s.split(":")
	if parts.size() != 2:
		return ref_s
	var rwid: String = parts[0]
	var rnid: int = int(parts[1])
	var rw: Dictionary = _way_by_id(rwid)
	if not rw.is_empty():
		for nv in Array(rw.get("nodes", [])):
			if nv is Dictionary and int((nv as Dictionary).get("id", -1)) == rnid:
				var nname: String = str((nv as Dictionary).get("name", ref_s))
				return nname if rwid == _active_way_id else ("%s (%s)" % [nname, str(rw.get("name", rwid))])
	return ref_s


func _format_marginal_line(mg: Dictionary) -> String:
	var is_curved: bool = bool(mg.get("curved", false))
	var above_cap: bool = bool(mg.get("above_cap", false))
	if not is_curved and not above_cap:
		return ""
	var l: Loc = _loc()
	var raw_stat: String = str(mg.get("stat", ""))
	var stat_k: String = raw_stat.replace("_", " ").capitalize()
	if l != null and l.fmt != null and not raw_stat.is_empty():
		var resolved: String = l.fmt.stat_name(raw_stat)
		if not resolved.is_empty() and resolved != raw_stat:
			stat_k = resolved
	var raw_v: float = float(mg.get("raw", 0.0))
	var marg_v: float = float(mg.get("marginal", 0.0))
	var raw_s: String = l.fmt.format_decimal(raw_v, 1) if (l != null and l.fmt != null) else ("%.1f" % raw_v)
	var marg_s: String = (l.fmt.format_decimal(marg_v, 1) if above_cap else l.fmt.format_decimal(marg_v, 2)) if (l != null and l.fmt != null) else (("%.1f" % marg_v) if above_cap else ("%.2f" % marg_v))
	if above_cap:
		return _t("ui.way.marginal_cap_warn", {
			"stat": stat_k,
			"marginal": marg_s,
			"raw": raw_s,
		})
	return _t("ui.way.marginal_curved", {
		"stat": stat_k,
		"marginal": marg_s,
		"raw": raw_s,
	})


# --- Interactive 2D Planar Way Graph Canvas -------------------------------------------------------

class _WayCanvas extends Control:
	var _owner_view: WayGraphView = null
	var _ids := PackedInt32Array()
	var _pos := PackedVector2Array()
	var _kind: Array = []
	var _tier: Array = []
	var _index: Dictionary = {}
	var _edges := PackedVector2Array()
	var _edge_ids := PackedInt32Array()
	var _facet_anchors: Array = []       # [{label, pos: Vector2, col: Color}]
	var _accent := Color("#C8D6E5")
	var _bounds := Rect2(-18.0, -18.0, 36.0, 36.0)
	var _centre := Vector2.ZERO
	var _scale: float = 16.0
	var _fitted: bool = false
	var _matches: Dictionary = {}
	var _route: Dictionary = {}
	var _hover: int = -1
	var _drag_from := Vector2.INF
	var _dragging: bool = false
	var _pulse: float = 0.0
	var reduced_motion: bool = false
	var colourblind: bool = false
	## Diagnostics for automated tests (redraw-on-change & culling/performance verification).
	var draws: int = 0
	var drawn_nodes: int = 0
	var last_draw_ms: float = 0.0

	func _init(owner_view: WayGraphView) -> void:
		_owner_view = owner_view
		clip_contents = true
		focus_mode = Control.FOCUS_ALL
		mouse_filter = Control.MOUSE_FILTER_STOP
		accessibility_name = _owner_view._t("ui.way.canvas_a11y") if _owner_view != null else ""

	func _ready() -> void:
		set_process(false)

	func is_fitted() -> bool:
		return _fitted

	func scale_px() -> float:
		return _scale

	func set_accessibility(reduced_on: bool, colourblind_on: bool) -> void:
		var changed: bool = (reduced_motion != reduced_on) or (colourblind != colourblind_on)
		reduced_motion = reduced_on
		colourblind = colourblind_on
		set_process(not _matches.is_empty() and not _is_reduced_motion())
		if changed:
			queue_redraw()

	func _is_reduced_motion() -> bool:
		return reduced_motion or (DisplayServer.accessibility_should_reduce_animation() == 1)

	func setup_way(w: Dictionary) -> void:
		_ids.clear()
		_pos.clear()
		_kind.clear()
		_tier.clear()
		_index.clear()
		_edges.clear()
		_edge_ids.clear()
		_facet_anchors.clear()
		_hover = -1
		_route.clear()
		if w.is_empty():
			_bounds = Rect2(-10.0, -10.0, 20.0, 20.0)
			_accent = Color("#C8D6E5")
			queue_redraw()
			return
		_accent = Color.from_string(str(w.get("accent", "#C8D6E5")), Color("#C8D6E5"))
		var min_x: float = INF
		var max_x: float = -INF
		var min_y: float = INF
		var max_y: float = -INF
		var facet_pts: Dictionary = {}   # facet_id -> Array[Vector2]
		for raw_n in Array(w.get("nodes", [])):
			if not (raw_n is Dictionary):
				continue
			var nd: Dictionary = raw_n as Dictionary
			var nid: int = int(nd.get("id", -1))
			var x: float = float(nd.get("x", 0.0))
			var y: float = float(nd.get("y", 0.0))
			var p := Vector2(x, y)
			_index[nid] = _ids.size()
			_ids.append(nid)
			_pos.append(p)
			_kind.append(str(nd.get("kind", "small")))
			_tier.append(str(nd.get("effect_tier", "")))
			min_x = minf(min_x, x)
			max_x = maxf(max_x, x)
			min_y = minf(min_y, y)
			max_y = maxf(max_y, y)
			var fid: String = str(nd.get("facet", ""))
			if fid != "" and fid != "root":
				if not facet_pts.has(fid):
					facet_pts[fid] = []
				(facet_pts[fid] as Array).append(p)

		if min_x < max_x and min_y < max_y:
			_bounds = Rect2(Vector2(min_x, min_y), Vector2(max_x - min_x, max_y - min_y))
		else:
			_bounds = Rect2(-12.0, -12.0, 24.0, 24.0)

		var graph_center: Vector2 = _bounds.get_center()
		for raw_f in Array(w.get("facets", [])):
			if not (raw_f is Dictionary):
				continue
			var fd: Dictionary = raw_f as Dictionary
			var fid: String = str(fd.get("id", ""))
			var pts: Array = Array(facet_pts.get(fid, []))
			if pts.is_empty():
				continue
			var sum_p := Vector2.ZERO
			var farthest: Vector2 = pts[0] as Vector2
			var far_d: float = -1.0
			for pv in pts:
				var v: Vector2 = pv as Vector2
				sum_p += v
				var d: float = v.distance_to(graph_center)
				if d > far_d:
					far_d = d
					farthest = v
			var centroid: Vector2 = sum_p / float(pts.size())
			var out_dir: Vector2 = (farthest - graph_center)
			out_dir = out_dir.normalized() if out_dir.length() > 0.01 else Vector2(0.0, 1.0)
			# Anchor facet label cleanly near the outer edge of its sector, nudged outward so nodes stay unobstructed
			var anchor: Vector2 = centroid.lerp(farthest, 0.72) + out_dir * 2.1
			var fn: String = str(fd.get("name", fid))
			var fg: String = str(fd.get("gloss", ""))
			_facet_anchors.append({
				"label": "%s · %s" % [fn, fg] if fg != "" else fn,
				"pos": anchor,
			})

		for raw_e in Array(w.get("edges", [])):
			if not (raw_e is Array) or (raw_e as Array).size() != 2:
				continue
			var u: int = int((raw_e as Array)[0])
			var v: int = int((raw_e as Array)[1])
			if not _index.has(u) or not _index.has(v):
				continue
			_edges.append(_pos[int(_index[u])])
			_edges.append(_pos[int(_index[v])])
			_edge_ids.append(u)
			_edge_ids.append(v)
		queue_redraw()

	func set_matches(ids: Array) -> void:
		_matches.clear()
		for raw_id in ids:
			_matches[int(raw_id)] = true
		set_process(not _matches.is_empty() and not _is_reduced_motion())
		queue_redraw()

	func set_route(ids: Array) -> void:
		_route.clear()
		for raw_id in ids:
			_route[int(raw_id)] = true
		queue_redraw()

	func to_screen(world_p: Vector2) -> Vector2:
		# Flip Y so authored +Y-up layouts (Kiếm upward fan, Hỏa flame, Lôi downward bolts) display upright
		return Vector2(
			(world_p.x - _centre.x) * _scale + size.x * 0.5,
			(_centre.y - world_p.y) * _scale + size.y * 0.5
		)

	func to_world(screen_p: Vector2) -> Vector2:
		return Vector2(
			(screen_p.x - size.x * 0.5) / _scale + _centre.x,
			_centre.y - (screen_p.y - size.y * 0.5) / _scale
		)

	func screen_pos_of(node_id: int) -> Vector2:
		if not _index.has(node_id):
			return size * 0.5
		return to_screen(_pos[int(_index[node_id])])

	func fit() -> void:
		if size.x <= 10.0 or size.y <= 10.0:
			_fitted = false
			return
		var pad_bounds: Rect2 = _bounds.grow(3.2)
		_centre = pad_bounds.get_center()
		var sx: float = (size.x - 36.0) / maxf(1.0, pad_bounds.size.x)
		var sy: float = (size.y - 36.0) / maxf(1.0, pad_bounds.size.y)
		_scale = clampf(minf(sx, sy), 5.0, 48.0)
		_fitted = true
		queue_redraw()

	func centre_on(node_id: int, target_scale: float = -1.0) -> void:
		if not _index.has(node_id):
			return
		_centre = _pos[int(_index[node_id])]
		if target_scale > 0.0:
			_scale = clampf(target_scale, 5.0, 56.0)
		_fitted = true
		queue_redraw()

	func centre_on_open() -> void:
		if _owner_view == null:
			return
		var w: Dictionary = _owner_view.active_way()
		var open_arr: Array = Array(w.get("open_nodes", []))
		if open_arr.is_empty():
			fit()
			return
		var sum_p := Vector2.ZERO
		var cnt: int = 0
		for raw_id in open_arr:
			var nid: int = int(raw_id)
			if _index.has(nid):
				sum_p += _pos[int(_index[nid])]
				cnt += 1
		if cnt > 0:
			_centre = sum_p / float(cnt)
			_scale = clampf(maxf(_scale, 18.0), 14.0, 36.0)
			_fitted = true
			queue_redraw()

	func zoom_by(factor: float, pivot: Vector2 = Vector2.INF) -> void:
		var p: Vector2 = pivot if pivot != Vector2.INF else (size * 0.5)
		var before: Vector2 = to_world(p)
		_scale = clampf(_scale * factor, 5.0, 56.0)
		var after: Vector2 = to_world(p)
		_centre += before - after
		_fitted = true
		queue_redraw()

	func pan(delta: Vector2) -> void:
		_centre += Vector2(-delta.x / _scale, delta.y / _scale)
		_fitted = true
		queue_redraw()

	func node_at(screen_p: Vector2) -> int:
		var best: int = -1
		var best_d: float = INF
		for i in _ids.size():
			var sp: Vector2 = to_screen(_pos[i])
			var r: float = _node_radius_px(str(_kind[i])) + 7.0
			var d: float = sp.distance_to(screen_p)
			if d <= r and d < best_d:
				best_d = d
				best = _ids[i]
		return best

	func _node_radius_px(kind: String) -> float:
		var base_u: float = 0.42
		match kind:
			"start":
				base_u = 0.85
			"capstone":
				base_u = 0.82
			"notable":
				base_u = 0.62
			"road":
				base_u = 0.36
			_:
				base_u = 0.44
		return clampf(base_u * _scale, 4.5, 24.0)

	func _process(delta: float) -> void:
		if _matches.is_empty() or _is_reduced_motion():
			set_process(false)
			return
		_pulse = fmod(_pulse + delta, 1.0)
		queue_redraw()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED and not _fitted and size.x > 10.0 and size.y > 10.0:
			fit()
		elif what == NOTIFICATION_MOUSE_EXIT and _owner_view != null:
			if _hover != -1:
				_hover = -1
				queue_redraw()
			_owner_view._on_canvas_hover(-1, Vector2.ZERO)

	func _draw() -> void:
		var t0_usec: int = Time.get_ticks_usec()
		draws += 1
		drawn_nodes = 0
		draw_rect(Rect2(Vector2.ZERO, size), WayGraphView.BG_GROUND)
		var accent_c: Color = _accent
		if colourblind and accent_c.g > accent_c.r + 0.12 and accent_c.g > accent_c.b + 0.12:
			accent_c = Color("#56B4E9")
		var glow_c: Vector2 = to_screen(_bounds.get_center())
		var glow_r: float = maxf(size.x, size.y) * 0.48
		for k in 5:
			draw_circle(glow_c, glow_r * (1.0 - float(k) * 0.17), Color(WayGraphView.BG_GLOW.lerp(accent_c, 0.12), 0.10))
		draw_rect(Rect2(Vector2.ONE, size - Vector2(2, 2)), Color("#8A6D3B", 0.75), false, 2.0)
		if _owner_view == null or _ids.is_empty():
			last_draw_ms = float(Time.get_ticks_usec() - t0_usec) / 1000.0
			return

		var w: Dictionary = _owner_view.active_way()
		var open_set: Dictionary = {}
		for raw_o in Array(w.get("open_nodes", [])):
			open_set[int(raw_o)] = true
		var plan_set: Dictionary = {}
		if _owner_view._plan_way_id == _owner_view._active_way_id:
			for raw_p in _owner_view._plan:
				plan_set[int(raw_p)] = true
		var owned_eff: Dictionary = open_set.duplicate()
		for pid in plan_set:
			owned_eff[pid] = true

		# World-space frustum rect (remember Y is flipped)
		var tl_w: Vector2 = to_world(Vector2.ZERO)
		var br_w: Vector2 = to_world(size)
		var view_w := Rect2(
			Vector2(minf(tl_w.x, br_w.x), minf(tl_w.y, br_w.y)),
			Vector2(absf(br_w.x - tl_w.x), absf(br_w.y - tl_w.y))
		).grow(3.0)

		# 1. Batched planar edges (widened >= 2.0 px for Godot 4.7 non-feathered lines)
		var base_lines := PackedVector2Array()
		var gold_lines := PackedVector2Array()
		var plan_lines := PackedVector2Array()
		var route_lines := PackedVector2Array()
		for i in range(0, _edges.size(), 2):
			var wa: Vector2 = _edges[i]
			var wb: Vector2 = _edges[i + 1]
			if not (view_w.has_point(wa) or view_w.has_point(wb)):
				continue
			var ia: int = _edge_ids[i]
			var ib: int = _edge_ids[i + 1]
			var sa: Vector2 = to_screen(wa)
			var sb: Vector2 = to_screen(wb)
			var oa: bool = open_set.has(ia)
			var ob: bool = open_set.has(ib)
			if oa and ob:
				gold_lines.append(sa)
				gold_lines.append(sb)
			elif (plan_set.has(ia) or oa) and (plan_set.has(ib) or ob):
				plan_lines.append(sa)
				plan_lines.append(sb)
			elif (_route.has(ia) or _route.has(ib)) and (_route.has(ia) or owned_eff.has(ia)) and (_route.has(ib) or owned_eff.has(ib)):
				route_lines.append(sa)
				route_lines.append(sb)
			else:
				base_lines.append(sa)
				base_lines.append(sb)

		if not base_lines.is_empty():
			draw_multiline(base_lines, WayGraphView.LINK_LOCKED, maxf(2.0, _scale * 0.13))
		if not route_lines.is_empty():
			draw_multiline(route_lines, WayGraphView.LINK_ROUTE, maxf(2.6, _scale * 0.20))
		if not plan_lines.is_empty():
			draw_multiline(plan_lines, Color(WayGraphView.LINK_PLAN, 0.35), maxf(5.0, _scale * 0.36))
			draw_multiline(plan_lines, WayGraphView.LINK_PLAN, maxf(2.8, _scale * 0.22))
		if not gold_lines.is_empty():
			draw_multiline(gold_lines, Color(WayGraphView.LINK_OPEN, 0.32), maxf(5.2, _scale * 0.40))
			draw_multiline(gold_lines, WayGraphView.LINK_OPEN, maxf(2.6, _scale * 0.22))

		# 2. Nodes with shape-coded classes, frontier highlights, shortfall & rival/shared-minor markers
		var unspent_left: int = maxi(0, int(_owner_view._data.get("points", 0)) - _owner_view.plan_cost())
		var node_c: int = _owner_view._node_cost
		var font: Font = get_theme_default_font()

		for i in _ids.size():
			var wp: Vector2 = _pos[i]
			if not view_w.has_point(wp):
				continue
			drawn_nodes += 1
			var nid: int = _ids[i]
			var k: String = str(_kind[i])
			var tier: String = str(_tier[i])
			var nd: Dictionary = _owner_view._node_map_cache.get(nid, {}) as Dictionary
			var sp: Vector2 = to_screen(wp)
			var r: float = _node_radius_px(k)

			var is_open: bool = open_set.has(nid)
			var is_planned: bool = plan_set.has(nid)
			var is_route: bool = _route.has(nid)
			var is_rival_locked: bool = bool(nd.get("rival_locked", false)) or (_owner_view._plan_rival_conflict_reason(nd) != "")
			var is_dead_end: bool = bool(nd.get("dead_end", false))
			var is_sm_dup: bool = bool(nd.get("shared_minor_duplicate", false))
			var is_adj: bool = false
			if not is_open and not is_planned:
				for nb in (_owner_view._adj_cache.get(nid, PackedInt32Array()) as PackedInt32Array):
					if owned_eff.has(nb):
						is_adj = true
						break
			var is_buyable: bool = is_adj and (not is_rival_locked) and (not is_dead_end) and (unspent_left >= node_c)
			var is_shortfall: bool = is_adj and (not is_rival_locked) and (not is_dead_end) and (unspent_left < node_c)

			var fill_c: Color = Color("#1B1511")
			var rim_c: Color = Color("#8D7A5E")
			if k == "capstone":
				fill_c = Color("#2C1712")
				rim_c = WayGraphView.CLASS_COLOURS["capstone"]
			elif k == "notable":
				fill_c = Color("#261D12")
				rim_c = WayGraphView.AFFINITY_COLOUR if tier == "minor" else WayGraphView.CLASS_COLOURS["notable"]
			elif k == "start":
				fill_c = Color("#2B2219").lerp(accent_c, 0.35)
				rim_c = WayGraphView.CLASS_COLOURS["start"]

			if is_open:
				fill_c = Color("#3A2A15").lerp(accent_c, 0.22)
				rim_c = WayGraphView.LINK_OPEN
				draw_circle(sp, r + 4.5, Color(WayGraphView.LINK_OPEN, 0.22))
			elif is_planned:
				fill_c = Color("#1B2D40")
				rim_c = WayGraphView.LINK_PLAN
				draw_circle(sp, r + 4.5, Color(WayGraphView.LINK_PLAN, 0.24))
			elif is_route:
				fill_c = Color("#1E2C3A")
				rim_c = WayGraphView.LINK_ROUTE
			elif is_rival_locked:
				fill_c = Color("#221010")
				rim_c = WayGraphView.RIVAL_COLOUR
			elif is_dead_end:
				fill_c = Color("#1F1526")
				rim_c = WayGraphView.MINOR_DUP_COLOUR
			elif is_buyable:
				fill_c = fill_c.lightened(0.14)
				rim_c = WayGraphView.FRONTIER_RING
			elif is_shortfall:
				rim_c = WayGraphView.SHORTFALL_COLOUR

			_draw_node_shape(sp, r, k, fill_c, rim_c)

			# Outer indicator rings
			if is_buyable:
				draw_arc(sp, r + 3.2, 0.0, TAU, 24, Color(WayGraphView.FRONTIER_RING, 0.85), 2.0)
			elif is_shortfall:
				draw_arc(sp, r + 3.2, 0.0, TAU, 24, Color(WayGraphView.SHORTFALL_COLOUR, 0.85), 2.0)
				if font != null and _scale >= 12.0:
					var sf_txt: String = "-%d" % (node_c - unspent_left)
					draw_string(font, sp + Vector2(r + 3.0, -r * 0.3), sf_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, WayGraphView.SHORTFALL_COLOUR)

			if is_rival_locked:
				var xr: float = r * 0.55
				draw_line(sp + Vector2(-xr, -xr), sp + Vector2(xr, xr), WayGraphView.RIVAL_COLOUR, 2.2)
				draw_line(sp + Vector2(xr, -xr), sp + Vector2(-xr, xr), WayGraphView.RIVAL_COLOUR, 2.2)
			elif is_sm_dup and not is_open:
				draw_arc(sp, r + 2.5, 0.0, TAU, 20, WayGraphView.MINOR_DUP_COLOUR, 1.8)

			if _matches.has(nid):
				var ma: float = 1.0 if _is_reduced_motion() else (0.35 + 0.65 * absf(sin(_pulse * PI)))
				draw_arc(sp, r + 5.5, 0.0, TAU, 28, Color(WayGraphView.MATCH_COLOUR, ma), 2.4)

			if nid == _owner_view._selected_node_id or nid == _hover:
				var sel_a: float = 0.95 if nid == _owner_view._selected_node_id else 0.68
				draw_arc(sp, r + 4.5, 0.0, TAU, 28, Color(1.0, 1.0, 1.0, sel_a), 2.4)

		# 3. Facet sector labels (drawn last over edges/nodes with dark pill backdrop for >= 4.5:1 legibility)
		if font != null:
			var flbl_sz: int = 12 if _owner_view.compact else 13
			for fa in _facet_anchors:
				var fad: Dictionary = fa as Dictionary
				var fsp: Vector2 = to_screen(fad["pos"] as Vector2)
				var ftxt: String = str(fad["label"])
				var tsz: Vector2 = font.get_string_size(ftxt, HORIZONTAL_ALIGNMENT_LEFT, -1, flbl_sz)
				var pw: float = tsz.x + 14.0
				var ph: float = tsz.y + 6.0
				var rx: float = clampf(fsp.x - pw * 0.5, 8.0, maxf(8.0, size.x - pw - 8.0))
				var ry: float = clampf(fsp.y - ph * 0.5, 8.0, maxf(8.0, size.y - ph - 8.0))
				var rect := Rect2(rx, ry, pw, ph)
				draw_rect(rect, Color(0.08, 0.05, 0.04, 0.88))
				draw_rect(rect, Color(WayGraphView.BORDER_BRASS, 0.65), false, 1.0)
				draw_string(font, Vector2(rx + 7.0, ry + ph - 5.0), ftxt, HORIZONTAL_ALIGNMENT_LEFT, -1, flbl_sz, Color("#EFE2C4"))

		last_draw_ms = float(Time.get_ticks_usec() - t0_usec) / 1000.0

	func _draw_node_shape(sp: Vector2, r: float, kind: String, fill_c: Color, rim_c: Color) -> void:
		if kind == "start":
			var pts := PackedVector2Array([sp + Vector2(0, -r), sp + Vector2(r, 0), sp + Vector2(0, r), sp + Vector2(-r, 0)])
			draw_colored_polygon(pts, fill_c)
			pts.append(pts[0])
			draw_polyline(pts, rim_c, 2.6)
		elif kind == "capstone":
			var star := PackedVector2Array()
			for si in 16:
				var ang: float = float(si) * TAU / 16.0 - PI * 0.5
				var rad: float = r if (si % 2 == 0) else r * 0.76
				star.append(sp + Vector2(cos(ang), sin(ang)) * rad)
			draw_colored_polygon(star, fill_c)
			star.append(star[0])
			draw_polyline(star, rim_c, 2.6)
		elif kind == "notable":
			var oct := PackedVector2Array()
			for oi in 8:
				var ang: float = float(oi) * TAU / 8.0 + PI / 8.0
				oct.append(sp + Vector2(cos(ang), sin(ang)) * r)
			draw_colored_polygon(oct, fill_c)
			oct.append(oct[0])
			draw_polyline(oct, rim_c, 2.2)
		else:
			draw_circle(sp, r, fill_c)
			draw_arc(sp, r, 0.0, TAU, 20, rim_c, 2.0)

	func _gui_input(event: InputEvent) -> void:
		if _owner_view == null:
			return
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
				zoom_by(1.2, mb.position)
				accept_event()
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
				zoom_by(1.0 / 1.2, mb.position)
				accept_event()
			elif mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_drag_from = mb.position
					_dragging = false
				else:
					if not _dragging:
						var hit: int = node_at(mb.position)
						if hit >= 0:
							_owner_view.click_node(hit)
					_drag_from = Vector2.INF
				grab_focus()
				accept_event()
		elif event is InputEventMouseMotion:
			var mm := event as InputEventMouseMotion
			if _drag_from != Vector2.INF and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
				if _dragging or mm.position.distance_to(_drag_from) > 4.0:
					_dragging = true
					pan(mm.relative)
					_owner_view._on_canvas_hover(-1, mm.position)
			else:
				var h: int = node_at(mm.position)
				if h != _hover:
					_hover = h
					queue_redraw()
				_owner_view._on_canvas_hover(h, mm.position)
		elif event is InputEventKey and event.is_pressed():
			var ke := event as InputEventKey
			if DaoDoScreen.is_ime_active():
				return
			var dir := Vector2.ZERO
			match ke.physical_keycode:
				KEY_LEFT:
					dir = Vector2.LEFT
				KEY_RIGHT:
					dir = Vector2.RIGHT
				KEY_UP:
					dir = Vector2.UP
				KEY_DOWN:
					dir = Vector2.DOWN
				KEY_EQUAL, KEY_KP_ADD:
					zoom_by(1.25)
				KEY_MINUS, KEY_KP_SUBTRACT:
					zoom_by(0.8)
				KEY_0, KEY_KP_0:
					fit()
				KEY_HOME:
					centre_on_open()
				KEY_P, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
					if _owner_view._selected_node_id >= 0:
						_owner_view.click_node(_owner_view._selected_node_id)
				_:
					return
			if dir != Vector2.ZERO:
				if ke.shift_pressed:
					_owner_view.step_selection(dir)
				else:
					pan(-dir * 60.0)
			accept_event()
