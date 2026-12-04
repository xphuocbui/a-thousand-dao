class_name PlacesPanel
extends PanelContainer
## The Places panel (design/ux/hud.md, Places panel): every place the player knows as a searchable, filterable
## Rosewood & Brass browser grouped by region, the keyboard and screen-reader path to the custom-drawn map. Selecting
## a row centres the map on it and shows its route as text; "Travel here" opens the focus comparison; Enter, double-
## click, or Details opens the place's details. The current place's free actions sit in the top card. Display only:
## every action is a request through a signal.

## The player selected [param place_id] (the screen centres the map on it).
## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
var loc: Loc = null

func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()

func _t(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	var l: Loc = _loc()
	return l.t(key, params, ctx) if l != null else key

func _t_dyn(raw: String) -> String:
	return HudReadouts.t_dyn(raw, _loc())

signal place_selected(place_id: String)
## "Travel here" on [param place_id].
signal travel_requested(place_id: String)
## Details (or Enter / double-click) on [param place_id].
signal details_requested(place_id: String)
## A free action button at the current place: [param kind] is a map bubble kind ("market", "sect", "people").
signal action_requested(kind: String)
## Jump directly to the place's Great Project (ProvinceWindow P3 Works, or AbodeScreen Monument when player-owned).
signal great_project_requested(place_id: String, gp: Dictionary)
## The panel was closed.
signal closed

## Quick filter chips below the search bar: [key, display label].
const FILTER_CHIPS := [
	["all", "All"],
	["seats", "Seats"],
	["towns", "Towns"],
	["markets", "Markets"],
	["natural", "Natural"],
]

const SEAT_KINDS := ["great_seat", "minor_seat", "sect_hall"]
const TOWN_KINDS := ["city", "town", "village"]
const NATURAL_KINDS := [
	"peak", "spirit_vein", "hot_spring", "lake", "forest", "beast_lair",
	"gorge", "volcano", "lava_vent", "lightning_wood", "island", "mine", "ruin",
]
const KIND_LABELS := {
	"great_seat": "Great seat",
	"minor_seat": "Minor seat",
	"sect_hall": "Sect hall",
	"city": "City",
	"town": "Town",
	"village": "Village",
	"market": "Market",
	"mine": "Mine",
	"ruin": "Ruin",
	"peak": "Peak",
	"spirit_vein": "Spirit vein",
	"hot_spring": "Hot spring",
	"lake": "Lake",
	"forest": "Forest",
	"beast_lair": "Beast lair",
	"gorge": "Gorge",
	"volcano": "Volcano",
	"lava_vent": "Lava vent",
	"lightning_wood": "Lightning wood",
	"island": "Island",
}

const REGION_BAND_BG := Color("#D4C299")
const WELL_BG := Color("#D4C39B")
const ROW_BG := Color("#E5D7B4")
const ROW_HOVER_BG := Color("#ECE0C2")
const ROW_SELECTED_BG := Color("#EFE2BE")
const ROW_SELECTED_RIM := Color("#B58938")
const QI_PILL_BG := Color("#D3DFCE")
const QI_PILL_INK := Color("#1E4D45")
const DANGER_LOW_BG := Color("#D9C9A3")
const DANGER_MID_BG := Color("#E4CE9C")
const DANGER_MID_INK := Color("#6E4514")
const DANGER_HIGH_BG := Color("#E6C5BC")
const DANGER_HIGH_INK := Color("#84191B")

var _compact: bool = false
var _compact_explicit: bool = false
var _last_effective_compact: bool = false

## True in compact layouts (e.g. 1280×720): tightens padding, card spacing, and chip margins so rows never crowd.
## When left unset, automatically adapts to narrow panel widths (< 500 px) while keeping [member compact] false by default.
var compact: bool:
	get:
		return _compact
	set(value):
		_compact_explicit = true
		if _compact != value:
			_compact = value
			_apply_compact()
			if not _rows.is_empty():
				_fill()

var _outer := VBoxContainer.new()
var _title := Label.new()
var _count := Label.new()
var _close := Button.new()
var _here_card := PanelContainer.new()
var _here_col := VBoxContainer.new()
var _here := Label.new()
var _actions := HFlowContainer.new()
var _clues_box := PanelContainer.new()
var _clues := Label.new()
var _search := LineEdit.new()
var _filter_row := HFlowContainer.new()
var _chip_buttons: Dictionary = {}   # filter_key -> Button
var _list_well := PanelContainer.new()
var _scroll := ScrollContainer.new()
var _list_box := VBoxContainer.new()
var _route_box := PanelContainer.new()
var _route := Label.new()
var _travel := Button.new()
var _details := Button.new()
var _open_market := Button.new()

var _rows: Array = []           # [{id, name, region, kind, danger, match, holder, ...}]
var _by_id: Dictionary = {}     # place_id -> row Dictionary
var _shown: Array = []          # visible place_ids in display order (no empty region placeholders)
var _row_nodes: Dictionary = {} # place_id -> {card: PanelContainer, sub: Label, hovered: bool}
var _active_filter: String = "all"
var _selected_id: String = ""
var _opener: Control = null
var _here_name: String = ""
var _here_actions: Array = []
var _here_locked: bool = false
var _clue_lines: Array = []
var _scroll_reset_token: int = 0


func _init() -> void:
	visible = false
	_outer.name = "PlacesRoot"
	_outer.add_theme_constant_override("separation", 6)
	add_child(_outer)

	var head := HBoxContainer.new()
	head.name = "HeaderRow"
	head.add_theme_constant_override("separation", 6)
	_outer.add_child(head)
	_title.name = "TitleLabel"
	_title.text = _t("ui.outliner.places")
	_title.theme_type_variation = &"HeadingLabel"
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	_count.name = "CountLabel"
	_count.theme_type_variation = &"RowLabel"
	_count.add_theme_color_override("font_color", Color(Illustrated.INK, 0.78))
	_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_count.accessibility_live = AccessibilityServer.LIVE_POLITE
	head.add_child(_count)
	_close.name = "CloseButton"
	_close.text = "×"
	_close.accessibility_name = _t("ui.focus.close")
	TooltipLayer.set_tip(_close, _t("ui.focus.close_esc"))
	_style_chrome_button(_close)
	_close.pressed.connect(close_panel)
	head.add_child(_close)

	var head_rule := ColorRect.new()
	head_rule.color = Color(Illustrated.BRASS_DIM, 0.55)
	head_rule.custom_minimum_size = Vector2(0, 1)
	_outer.add_child(head_rule)

	_here_card.name = "HereCard"
	_here_card.add_theme_stylebox_override("panel", Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.78), 1, 6.0, 3))
	_outer.add_child(_here_card)
	_here_col.add_theme_constant_override("separation", 4)
	_here_card.add_child(_here_col)
	_here.name = "HereLabel"
	_here.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_here.theme_type_variation = &"RowLabel"
	_here.add_theme_color_override("font_color", Illustrated.INK)
	_here_col.add_child(_here)
	_actions.name = "HereActions"
	_actions.add_theme_constant_override("h_separation", 6)
	_actions.add_theme_constant_override("v_separation", 4)
	_here_col.add_child(_actions)

	_clues_box.name = "CluesCard"
	_clues_box.add_theme_stylebox_override("panel", Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.65), 1, 5.0, 2))
	_clues_box.visible = false
	_clues.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_clues.theme_type_variation = &"RowLabel"
	_clues.add_theme_color_override("font_color", Illustrated.INK)
	_clues_box.add_child(_clues)
	_outer.add_child(_clues_box)

	_search.name = "SearchInput"
	_search.placeholder_text = _t("ui.places.search_places_ctrl_f")
	_search.accessibility_name = _t("ui.places.search_places")
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_t: String): _fill(true))
	_outer.add_child(_search)

	_filter_row.name = "FilterChips"
	_filter_row.add_theme_constant_override("h_separation", 4)
	_filter_row.add_theme_constant_override("v_separation", 4)
	_outer.add_child(_filter_row)
	for spec in FILTER_CHIPS:
		var key: String = str(spec[0])
		var chip := Button.new()
		chip.name = "Filter_" + key
		chip.text = _t_dyn(str(spec[1]))
		chip.toggle_mode = true
		chip.button_pressed = key == _active_filter
		chip.accessibility_name = _t("ui.places.filter", {"p0": _t_dyn(str(spec[1]))})
		chip.pressed.connect(_on_filter_chip.bind(key))
		_filter_row.add_child(chip)
		_chip_buttons[key] = chip
	_style_filter_chips()

	_list_well.name = "ListWell"
	_list_well.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list_well.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_well.custom_minimum_size = Vector2(0, 120)
	_list_well.add_theme_stylebox_override("panel", Illustrated.recess(WELL_BG, Color(Illustrated.SEPIA, 0.72), 1, 4.0, 3))
	_outer.add_child(_list_well)

	_scroll.name = "PlaceScroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.follow_focus = false
	_list_well.add_child(_scroll)

	_list_box.name = "PlaceList"
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 4)
	_scroll.add_child(_list_box)

	_route_box.name = "RouteCard"
	_route_box.add_theme_stylebox_override("panel", Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.72), 1, 5.0, 3))
	_route_box.visible = false
	_route.name = "RouteLabel"
	_route.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_route.theme_type_variation = &"RowLabel"
	_route.add_theme_color_override("font_color", Illustrated.INK)
	_route_box.add_child(_route)
	_outer.add_child(_route_box)

	var buttons := HBoxContainer.new()
	buttons.name = "FooterActions"
	buttons.add_theme_constant_override("separation", 8)
	_outer.add_child(buttons)
	_travel.name = "TravelButton"
	_travel.text = _t("ui.map.travel_here")
	_travel.theme_type_variation = &"CommitButton"
	_travel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_travel.disabled = true
	_travel.pressed.connect(func():
		if _selected_id != "" and not _travel.disabled:
			travel_requested.emit(_selected_id))
	buttons.add_child(_travel)
	_details.name = "DetailsButton"
	_details.text = _t("ui.places.details_enter")
	_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details.disabled = true
	_details.pressed.connect(func():
		if _selected_id != "" and not _details.disabled:
			details_requested.emit(_selected_id))
	buttons.add_child(_details)
	_open_market.name = "OpenMarketButton"
	_open_market.text = _t("ui.places.open_market")
	_open_market.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_open_market.disabled = true
	_open_market.pressed.connect(func():
		if not _open_market.disabled:
			action_requested.emit("market"))
	buttons.add_child(_open_market)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and not _compact_explicit:
		var eff: bool = _effective_compact()
		if eff != _last_effective_compact:
			_apply_compact()
			if visible and not _rows.is_empty():
				_fill()


## Opens the panel. [param here_name] is the current place; [param here_actions] the free action kinds there (with
## [param locked] true while a blocking event locks them); [param rows] the known places
## ([{id, name, region, kind, danger, match, holder, people, market, sect, actions, here}]); [param clue_lines] the
## active clues ([] when none). [param opener] gets focus back on close.
func open_panel(here_name: String, here_actions: Array, locked: bool, rows: Array, clue_lines: Array, opener: Control) -> void:
	_opener = opener
	_here_name = here_name
	_here_actions = here_actions.duplicate()
	_here_locked = locked
	_clue_lines = clue_lines.duplicate()
	_sync_here_and_clues()
	_rows = rows
	_by_id.clear()
	for r in _rows:
		r["seasons"] = float(r.get("seasons", -1.0))
		_by_id[str(r.id)] = r
	_active_filter = "all"
	_selected_id = ""
	_search.text = ""
	_apply_compact()
	_sync_filter_chips()
	_fill(true)
	visible = true
	_reset_scroll_top()
	_focus_initial_deferred.call_deferred(_scroll_reset_token)


func _sync_here_and_clues() -> void:
	_here.text = _t("ui.places.you_are_here") + " " + _here_name
	_clear_children(_actions)
	for k in _here_actions:
		var kind_s: String = str(k)
		var b := Button.new()
		b.name = "HereAction_" + kind_s
		b.text = _kind_word(kind_s) + ((" [" + _t("ui.common.locked") + "]") if _here_locked else "")
		TooltipLayer.set_tip(b, _t("ui.map.locked_while_an_event_waits_look_only") if _here_locked else "")
		b.pressed.connect(func(): action_requested.emit(kind_s))
		_actions.add_child(b)
	_actions.visible = not _here_actions.is_empty()
	_clues.text = (_t("ui.places.clue_search_areas") + "\n" + "\n".join(_clue_lines)) if not _clue_lines.is_empty() else ""
	_clues_box.visible = not _clue_lines.is_empty()


## Refreshes panel chrome, filter chips, footer buttons, and active rows in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	_title.text = _t("ui.outliner.places")
	_close.accessibility_name = _t("ui.focus.close")
	TooltipLayer.set_tip(_close, _t("ui.focus.close_esc"))
	_search.placeholder_text = _t("ui.places.search_places_ctrl_f")
	_search.accessibility_name = _t("ui.places.search_places")
	for spec in FILTER_CHIPS:
		var key: String = str(spec[0])
		var chip: Button = _chip_buttons.get(key) as Button
		if chip != null and is_instance_valid(chip):
			var lbl: String = _t_dyn(str(spec[1]))
			chip.text = lbl
			chip.accessibility_name = _t("ui.places.filter", {"p0": lbl})
	_travel.text = _t("ui.map.travel_here")
	_details.text = _t("ui.places.details_enter")
	_open_market.text = _t("ui.places.open_market")
	if _here_name != "" or not _here_actions.is_empty() or not _clue_lines.is_empty():
		_sync_here_and_clues()
	if not _rows.is_empty():
		_fill(false)


## Fills in a row's route time once it is worked out ([param seasons] -1 when there is no route).
func set_seasons(place_id: String, seasons: float) -> void:
	var r: Dictionary = _find(place_id)
	if r.is_empty():
		return
	r["seasons"] = seasons
	r["seasons_known"] = true
	if _row_nodes.has(place_id):
		var entry: Dictionary = _row_nodes[place_id]
		var sub: Label = entry.sub
		var sub_text: String = _row_sub_text(r)
		sub.text = sub_text
		sub.visible = sub_text != ""
		var card: Control = entry.card
		TooltipLayer.set_tip(card, _row_tooltip(r))
		card.accessibility_name = _row_accessibility_name(r)
	if _selected_id == place_id:
		_update_route_card(r)


## The name of the place the panel was opened at ("You are here").
func here_name() -> String:
	return _here_name


## The ids of rows still waiting for a route time, in list order.
func pending_ids() -> Array:
	return _rows.filter(func(r): return not bool(r.get("seasons_known", false))).map(func(r): return r.id)


## Selects the row of [param place_id] (keyboard, tests, the demo) and emits [signal place_selected].
func select_place(place_id: String) -> void:
	if not _shown.has(place_id):
		return
	_scroll_reset_token += 1
	_apply_selection(place_id, true)
	if _row_nodes.has(place_id):
		_scroll_card_into_view(_row_nodes[place_id].card)


## Returns the currently selected place id ("" when none).
func selected_place_id() -> String:
	return _selected_id


## Returns the active quick-filter key ("all", "seats", "towns", "markets", "natural").
func active_filter() -> String:
	return _active_filter


## Activates quick-filter [param filter_key] and refreshes the visible place list.
func set_filter(filter_key: String) -> void:
	if not _chip_buttons.has(filter_key):
		return
	_active_filter = filter_key
	_sync_filter_chips()
	_fill(true)


## Returns the visible place ids in display order.
func visible_place_ids() -> Array:
	return _shown.duplicate()


## Returns the row card control for [param place_id], or null when not currently displayed.
func row_of(place_id: String) -> Control:
	return _row_nodes[place_id].card if _row_nodes.has(place_id) else null


## Returns the Great Project jump Button inside [param place_id]'s row, or null when that place has no Great Project.
func gp_jump_button(place_id: String) -> Button:
	if not _row_nodes.has(place_id):
		return null
	return (_row_nodes[place_id] as Dictionary).get("gp_btn", null) as Button


## Closes the panel and returns focus to its opener.
func close_panel() -> void:
	if not visible:
		return
	visible = false
	if _opener != null and is_instance_valid(_opener):
		_opener.grab_focus()
	closed.emit()


func _effective_compact() -> bool:
	if _compact_explicit:
		return _compact
	return is_inside_tree() and anchor_right > 0.0 and get_viewport_rect().size.x > 0.0 and get_viewport_rect().size.x < 1500.0


func _apply_compact() -> void:
	var c: bool = _effective_compact()
	_last_effective_compact = c
	_outer.add_theme_constant_override("separation", 4 if c else 6)
	_here_col.add_theme_constant_override("separation", 3 if c else 4)
	_here_card.add_theme_stylebox_override("panel", Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.78), 1, 4.0 if c else 6.0, 3))
	_list_box.add_theme_constant_override("separation", 3 if c else 4)
	_list_well.add_theme_stylebox_override("panel", Illustrated.recess(WELL_BG, Color(Illustrated.SEPIA, 0.72), 1, 3.0 if c else 4.0, 3))
	_route_box.add_theme_stylebox_override("panel", Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.72), 1, 4.0 if c else 5.0, 3))
	_close.custom_minimum_size = Vector2(26, 26) if c else Vector2(30, 30)
	_style_filter_chips()


func _on_filter_chip(key: String) -> void:
	_active_filter = key
	_sync_filter_chips()
	_fill(true)


func _sync_filter_chips() -> void:
	for k in _chip_buttons:
		var b: Button = _chip_buttons[k]
		b.set_pressed_no_signal(str(k) == _active_filter)


func _style_filter_chips() -> void:
	var c: bool = _effective_compact()
	var hpad: float = 6.0 if c else 8.0
	var vpad: float = 2.0 if c else 3.0
	var fs: int = 13 if c else 14
	var normal := StyleBoxFlat.new()
	normal.bg_color = Illustrated.PAPER_TILE
	normal.border_color = Color(Illustrated.BRASS_DIM, 0.78)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(3)
	normal.content_margin_left = hpad
	normal.content_margin_right = hpad
	normal.content_margin_top = vpad
	normal.content_margin_bottom = vpad
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = ROW_HOVER_BG
	hover.border_color = Illustrated.BRASS
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color("#2A1A12")
	pressed.border_color = Illustrated.BRASS
	var ring := RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER)
	for k in _chip_buttons:
		var b: Button = _chip_buttons[k]
		b.add_theme_stylebox_override(&"normal", normal)
		b.add_theme_stylebox_override(&"hover", hover)
		b.add_theme_stylebox_override(&"pressed", pressed)
		b.add_theme_stylebox_override(&"hover_pressed", pressed)
		b.add_theme_stylebox_override(&"focus", ring)
		b.add_theme_color_override(&"font_color", Illustrated.INK)
		b.add_theme_color_override(&"font_hover_color", Illustrated.INK)
		b.add_theme_color_override(&"font_focus_color", Illustrated.INK)
		b.add_theme_color_override(&"font_pressed_color", Color("#F2E0B6"))
		b.add_theme_color_override(&"font_hover_pressed_color", Color("#F2E0B6"))
		b.add_theme_font_size_override(&"font_size", fs)


func _fill(reset_scroll: bool = false) -> void:
	var q: String = _fold_text(_search.text.strip_edges())
	_clear_children(_list_box)
	_shown = []
	_row_nodes.clear()

	var has_here_region: bool = false
	var here_region: String = ""
	var reg_fold_cache: Dictionary = {}
	var name_fold_cache: Dictionary = {}
	for r in _rows:
		var reg: String = str(r.get("region", ""))
		if not reg_fold_cache.has(reg):
			reg_fold_cache[reg] = _fold_text(reg)
		var nm: String = str(r.get("name", ""))
		if not name_fold_cache.has(nm):
			name_fold_cache[nm] = _fold_text(nm)
		if not has_here_region and bool(r.get("here", false)):
			has_here_region = true
			here_region = reg

	var sorted: Array = _rows.duplicate()
	sorted.sort_custom(func(a, b):
		var ra: String = str(a.get("region", ""))
		var rb: String = str(b.get("region", ""))
		if ra != rb:
			if has_here_region:
				var a_cur: bool = ra == here_region
				var b_cur: bool = rb == here_region
				if a_cur != b_cur:
					return a_cur
			if (ra == "") != (rb == ""):
				return rb == ""
			var rfa: String = str(reg_fold_cache.get(ra, ""))
			var rfb: String = str(reg_fold_cache.get(rb, ""))
			if rfa != rfb:
				return rfa < rfb
			return ra < rb
		var ah: bool = bool(a.get("here", false))
		var bh: bool = bool(b.get("here", false))
		if ah != bh:
			return ah
		var na: String = str(a.get("name", ""))
		var nb: String = str(b.get("name", ""))
		var nfa: String = str(name_fold_cache.get(na, ""))
		var nfb: String = str(name_fold_cache.get(nb, ""))
		if nfa != nfb:
			return nfa < nfb
		if na != nb:
			return na < nb
		return str(a.get("id", "")) < str(b.get("id", "")))

	var matched: Array = []
	for r in sorted:
		if not _matches_filter(r, _active_filter):
			continue
		if q != "" and not _matches_search(r, q):
			continue
		matched.append(r)

	if _rows.is_empty():
		_count.text = ""
	elif matched.size() == _rows.size():
		_count.text = _t("ui.places.places", {"p0": matched.size()})
	else:
		_count.text = _t("ui.places.label", {"p0": matched.size(), "p1": _rows.size()})

	if matched.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.name = "EmptyLabel"
		empty_lbl.text = _t("ui.places.no_places_match_this_filter")
		empty_lbl.theme_type_variation = &"RowLabel"
		empty_lbl.add_theme_color_override("font_color", Color(Illustrated.INK, 0.78))
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.custom_minimum_size = Vector2(0, 48)
		empty_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_list_box.add_child(empty_lbl)
		_selected_id = ""
		_travel.disabled = true
		_details.disabled = true
		_open_market.disabled = true
		_route.text = ""
		_route_box.visible = false
		if reset_scroll:
			_reset_scroll_top()
		return

	var region_counts: Dictionary = {}
	for r in matched:
		var reg: String = str(r.get("region", ""))
		region_counts[reg] = int(region_counts.get(reg, 0)) + 1

	var current_region: String = "~"
	var region_idx: int = 0
	var here_visible_id: String = ""
	for r in matched:
		var reg: String = str(r.get("region", ""))
		if reg != current_region:
			current_region = reg
			_list_box.add_child(_build_region_header(reg, int(region_counts.get(reg, 0)), region_idx))
			region_idx += 1
		var pid: String = str(r.id)
		var built: Dictionary = _build_place_row(r)
		_list_box.add_child(built.card)
		_row_nodes[pid] = built
		_shown.append(pid)
		if bool(r.get("here", false)) and here_visible_id == "":
			here_visible_id = pid

	# Preserve selection if still visible; otherwise auto-select player's current place or first visible place.
	var next_id: String = ""
	if _selected_id != "" and _shown.has(_selected_id):
		next_id = _selected_id
	elif here_visible_id != "":
		next_id = here_visible_id
	elif not _shown.is_empty():
		next_id = str(_shown[0])
	if next_id != "":
		_apply_selection(next_id, false)
	if reset_scroll:
		_reset_scroll_top()


func _build_region_header(region: String, count: int, idx: int) -> PanelContainer:
	var c: bool = _effective_compact()
	var band := PanelContainer.new()
	band.name = "RegionHeader_" + str(idx)
	band.set_meta("region_name", region)
	band.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = REGION_BAND_BG
	sb.border_color = Illustrated.BRASS_DIM
	sb.border_width_left = 3
	sb.border_width_bottom = 1
	sb.border_width_top = 0
	sb.border_width_right = 0
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 7.0 if c else 8.0
	sb.content_margin_right = 7.0 if c else 8.0
	sb.content_margin_top = 2.0 if c else 3.0
	sb.content_margin_bottom = 2.0 if c else 3.0
	band.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	band.add_child(row)
	var lbl := Label.new()
	lbl.name = "RegionTitle"
	lbl.text = region if region != "" else _t("ui.places.uncharted")
	lbl.theme_type_variation = &"RowLabel"
	lbl.add_theme_color_override("font_color", Illustrated.INK)
	lbl.add_theme_font_size_override("font_size", 13 if c else 14)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)
	var cnt := Label.new()
	cnt.name = "RegionCount"
	cnt.text = str(count)
	cnt.theme_type_variation = &"RowLabel"
	cnt.add_theme_color_override("font_color", Color(Illustrated.INK, 0.72))
	cnt.add_theme_font_size_override("font_size", 12 if c else 13)
	cnt.size_flags_horizontal = Control.SIZE_SHRINK_END
	row.add_child(cnt)
	return band


func _build_place_row(r: Dictionary) -> Dictionary:
	var c: bool = _effective_compact()
	var pid: String = str(r.id)
	var is_here: bool = bool(r.get("here", false))
	var card := PanelContainer.new()
	card.name = "PlaceRow_" + pid
	card.set_meta("place_id", pid)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.focus_mode = Control.FOCUS_ALL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2 if c else 3)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(col)

	# Line 1: Place title (bold ink) + compact kind pill (+ Here highlight pill) | right-aligned Qi & Danger tags.
	var line1 := HBoxContainer.new()
	line1.name = "Line1"
	line1.add_theme_constant_override("separation", 4 if c else 6)
	line1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(line1)

	var left_flow := HFlowContainer.new()
	left_flow.add_theme_constant_override("h_separation", 4 if c else 5)
	left_flow.add_theme_constant_override("v_separation", 2)
	left_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line1.add_child(left_flow)

	var title := Label.new()
	title.name = "PlaceName"
	title.text = str(r.get("name", pid))
	title.theme_type_variation = &"RowLabel"
	title.add_theme_color_override("font_color", Illustrated.INK)
	title.add_theme_font_size_override("font_size", 14 if c else 15)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_flow.add_child(title)

	var kind_label: String = _human_kind(str(r.get("kind", "")))
	if kind_label != "":
		left_flow.add_child(_make_pill("KindPill", kind_label, Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.72), Color(Illustrated.INK, 0.88), c))

	if is_here:
		left_flow.add_child(_make_pill("HerePill", _t("ui.places.here"), Illustrated.CINNABAR, Illustrated.BRASS, Illustrated.BONE, c))

	var tags := HBoxContainer.new()
	tags.name = "StatTags"
	tags.add_theme_constant_override("separation", 4)
	tags.size_flags_horizontal = Control.SIZE_SHRINK_END
	tags.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line1.add_child(tags)

	var qi_text: String = _t("ui.places.qi", {"p0": ("%.2f" % (float(r.get("match", 0.0))))})
	tags.add_child(_make_pill("QiTag", qi_text, QI_PILL_BG, Color(QI_PILL_INK, 0.45), QI_PILL_INK, c))

	var danger: int = int(r.get("danger", 0))
	var d_bg: Color = DANGER_HIGH_BG if danger >= 4 else (DANGER_MID_BG if danger >= 2 else DANGER_LOW_BG)
	var d_ink: Color = DANGER_HIGH_INK if danger >= 4 else (DANGER_MID_INK if danger >= 2 else Illustrated.INK)
	tags.add_child(_make_pill("DangerTag", _t("ui.places.danger", {"p0": danger}), d_bg, Color(d_ink, 0.45), d_ink, c))

	# Line 2: Muted ink held by ... + route info when computed + mission/event markers if present.
	var sub := Label.new()
	sub.name = "PlaceSub"
	var sub_text: String = _row_sub_text(r)
	sub.text = sub_text
	sub.visible = sub_text != ""
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub.add_theme_color_override("font_color", Color(Illustrated.INK, 0.78))
	sub.add_theme_font_size_override("font_size", 12 if c else 13)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(sub)

	# Line 3 (optional): Great Project text-mode summary & jump link (AC-HUD-GP-06 screen-reader / keyboard parity).
	var gp_btn: Button = null
	var gp_v: Variant = r.get("great_project", null)
	if gp_v is Dictionary and str((gp_v as Dictionary).get("kind", "")) != "":
		var gp: Dictionary = (gp_v as Dictionary).duplicate(true)
		var gp_row := HBoxContainer.new()
		gp_row.name = "GpSummaryRow"
		gp_row.add_theme_constant_override("separation", 6)
		gp_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(gp_row)

		var gp_lbl := Label.new()
		gp_lbl.name = "GpSummaryLabel"
		gp_lbl.text = _gp_summary_text(gp)
		gp_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		gp_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gp_lbl.add_theme_color_override("font_color", Illustrated.INK)
		gp_lbl.add_theme_font_size_override("font_size", 12 if c else 13)
		gp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gp_row.add_child(gp_lbl)

		var jump_txt: String = _t("ui.hud.gp.jump_abode") if str(gp.get("holder_kind", "")) == "player" else _t("ui.hud.gp.jump_works")
		gp_btn = Button.new()
		gp_btn.name = "GpJumpButton_" + pid
		gp_btn.text = jump_txt
		gp_btn.focus_mode = Control.FOCUS_ALL
		gp_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		gp_btn.add_theme_font_size_override("font_size", 12 if c else 13)
		gp_btn.accessibility_name = "%s: %s" % [str(r.get("name", pid)), jump_txt]
		TooltipLayer.set_tip(gp_btn, {
			"id": "places_gp_jump:" + pid,
			"title": _gp_summary_text(gp),
			"summary": jump_txt,
		})
		gp_btn.pressed.connect(func(): great_project_requested.emit(pid, gp.duplicate(true)))
		gp_row.add_child(gp_btn)

	card.accessibility_name = _row_accessibility_name(r)
	TooltipLayer.set_tip(card, _row_tooltip(r))
	card.gui_input.connect(_on_row_gui_input.bind(pid))
	card.mouse_entered.connect(_on_row_hover.bind(pid, true))
	card.mouse_exited.connect(_on_row_hover.bind(pid, false))

	var entry := {"card": card, "sub": sub, "gp_btn": gp_btn, "hovered": false, "here": is_here}
	_style_row_card(card, false, false, is_here)
	return entry


func _make_pill(node_name: String, text: String, bg: Color, edge: Color, fg: Color, is_compact: bool) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.name = node_name
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 4.0 if is_compact else 6.0
	sb.content_margin_right = 4.0 if is_compact else 6.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 1.0
	pill.add_theme_stylebox_override("panel", sb)
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_color_override("font_color", fg)
	lbl.add_theme_font_size_override("font_size", 12 if is_compact else 13)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(lbl)
	return pill


func _style_row_card(card: PanelContainer, selected: bool, hovered: bool, is_here: bool) -> void:
	var c: bool = _effective_compact()
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 6.0 if c else 8.0
	sb.content_margin_right = 6.0 if c else 8.0
	sb.content_margin_top = 4.0 if c else 5.0
	sb.content_margin_bottom = 4.0 if c else 5.0
	if selected:
		sb.bg_color = ROW_SELECTED_BG
		sb.border_color = ROW_SELECTED_RIM
		sb.set_border_width_all(2)
		sb.border_width_left = 4
	elif hovered:
		sb.bg_color = ROW_HOVER_BG
		sb.border_color = Illustrated.BRASS
		sb.set_border_width_all(1)
		if is_here:
			sb.border_width_left = 3
	else:
		sb.bg_color = ROW_BG
		sb.border_color = Color(Illustrated.CINNABAR, 0.78) if is_here else Color(Illustrated.BRASS_DIM, 0.55)
		sb.set_border_width_all(1)
		if is_here:
			sb.border_width_left = 3
	card.add_theme_stylebox_override("panel", sb)


func _on_row_hover(place_id: String, hovered: bool) -> void:
	if not _row_nodes.has(place_id):
		return
	var entry: Dictionary = _row_nodes[place_id]
	entry.hovered = hovered
	_style_row_card(entry.card, place_id == _selected_id, hovered, bool(entry.here))


func _on_row_gui_input(event: InputEvent, place_id: String) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_scroll_reset_token += 1
			_apply_selection(place_id, true)
			if _row_nodes.has(place_id):
				(_row_nodes[place_id].card as Control).grab_focus()
			if mb.double_click:
				details_requested.emit(place_id)
			accept_event()
	elif event is InputEventKey:
		var ke := event as InputEventKey
		if not ke.pressed or ke.echo:
			return
		match ke.keycode:
			KEY_ENTER, KEY_KP_ENTER:
				if _selected_id != place_id:
					_apply_selection(place_id, true)
				details_requested.emit(place_id)
				accept_event()
			KEY_SPACE:
				_apply_selection(place_id, true)
				accept_event()
			KEY_DOWN:
				_move_selection(1)
				accept_event()
			KEY_UP:
				_move_selection(-1)
				accept_event()
			KEY_HOME:
				if not _shown.is_empty():
					_focus_and_select(str(_shown[0]))
				accept_event()
			KEY_END:
				if not _shown.is_empty():
					_focus_and_select(str(_shown[-1]))
				accept_event()


func _move_selection(delta: int) -> void:
	if _shown.is_empty():
		return
	var idx: int = _shown.find(_selected_id)
	var target: int = clampi((0 if idx < 0 else idx + delta), 0, _shown.size() - 1)
	_focus_and_select(str(_shown[target]))


func _focus_and_select(place_id: String) -> void:
	_scroll_reset_token += 1
	_apply_selection(place_id, true)
	if _row_nodes.has(place_id):
		var card: Control = _row_nodes[place_id].card
		card.grab_focus()
		_scroll_card_into_view(card)


func _apply_selection(place_id: String, emit_signal: bool) -> void:
	if not _row_nodes.has(place_id):
		return
	var prev: String = _selected_id
	_selected_id = place_id
	if prev != "" and prev != place_id and _row_nodes.has(prev):
		var pe: Dictionary = _row_nodes[prev]
		_style_row_card(pe.card, false, bool(pe.hovered), bool(pe.here))
	var cur: Dictionary = _row_nodes[place_id]
	_style_row_card(cur.card, true, bool(cur.hovered), bool(cur.here))
	var r: Dictionary = _find(place_id)
	var is_here: bool = bool(r.get("here", false))
	var has_mkt: bool = bool(r.get("market", false)) or Array(r.get("actions", [])).has("market")
	_travel.disabled = is_here
	_details.disabled = false
	_open_market.disabled = not (is_here and has_mkt)
	var mkt_tip: String = _t("ui.places.open_the_local_market_window") if (is_here and has_mkt) else (_t("ui.places.travel_here_to_open_this_market") if has_mkt else _t("ui.places.no_market_at_this_place"))
	TooltipLayer.set_tip(_open_market, {"title": _t("ui.places.open_market"), "summary": mkt_tip})
	_update_route_card(r)
	if emit_signal:
		place_selected.emit(place_id)


func _update_route_card(r: Dictionary) -> void:
	var route: String = _route_summary_text(r)
	_route.text = route
	_route_box.visible = route != ""


func _route_summary_text(r: Dictionary) -> String:
	if bool(r.get("here", false)):
		return _t("ui.abode.you_are_here")
	if not bool(r.get("seasons_known", false)):
		return ""
	var s: float = float(r.get("seasons", -1.0))
	if s < 0.0:
		return _t("ui.places.no_route_you_know_of")
	var text: String = _t("ui.places.route") + " %s, %s %d" % [_format_route_duration(r), _t("ui.places.danger_2"), int(r.get("danger", 0))]
	if int(r.get("fee", -1)) >= 0:
		text += ", " + _t("ui.places.teleport_fee") + " %d %s" % [int(r.fee), _t("ui.places.linh_thach")]
	return text


func _format_route_duration(r: Dictionary) -> String:
	var s: float = float(r.get("seasons", -1.0))
	var unit: String = _t("ui.abode.season_2") if absf(s - 1.0) < 0.05 else _t("ui.map.seasons")
	var base: String = "%.1f %s" % [s, unit]
	var hops: int = int(r.get("hops", -1))
	if hops > 0:
		base += " (%d %s)" % [hops, _t("ui.places.hop") if hops == 1 else _t("ui.places.hops")]
	return base


func _row_sub_text(r: Dictionary) -> String:
	var parts: PackedStringArray = []
	var holder: String = str(r.get("holder", "")).strip_edges()
	if holder != "":
		parts.append(_t("ui.places.held_by", {"p0": holder}))
	if not bool(r.get("here", false)) and bool(r.get("seasons_known", false)):
		var s: float = float(r.get("seasons", -1.0))
		if s < 0.0:
			parts.append(_t("ui.places.no_route"))
		else:
			parts.append(_format_route_duration(r))
	var people: int = int(r.get("people", -1))
	if people >= 0:
		parts.append(_t("ui.places.d_person" if people == 1 else "ui.places.d_people", {"p0": people}))
	var markers: PackedStringArray = _row_markers(r, people >= 0)
	if not markers.is_empty():
		parts.append(" · ".join(markers))
	return " · ".join(parts)


func _row_markers(r: Dictionary, has_people_count: bool) -> PackedStringArray:
	var out: PackedStringArray = []
	var seen: Dictionary = {}
	for k in Array(r.get("actions", [])):
		var ks: String = str(k)
		if ks == "people" and has_people_count:
			continue
		var label: String = _kind_word(ks)
		if label != "" and not seen.has(label):
			seen[label] = true
			out.append(label)
	var mission_v: Variant = r.get("mission", "")
	if (mission_v is String and str(mission_v) != "") or bool(r.get("has_mission", false)) or int(r.get("missions", 0)) > 0:
		var m_lbl: String = str(mission_v) if (mission_v is String and str(mission_v) != "") else _t("ui.places.missions")
		if not seen.has(m_lbl) and not seen.has(_t("ui.places.missions")):
			seen[m_lbl] = true
			out.append(m_lbl)
	var event_v: Variant = r.get("event", "")
	if (event_v is String and str(event_v) != "") or bool(r.get("has_event", false)):
		var e_lbl: String = str(event_v) if (event_v is String and str(event_v) != "") else _t("ui.places.event")
		if not seen.has(e_lbl):
			seen[e_lbl] = true
			out.append(e_lbl)
	return out


func _row_tooltip(r: Dictionary) -> Dictionary:
	var lines: Array = []
	if str(r.get("region", "")) != "":
		lines.append(_t("ui.places.region", {"p0": str(r.region)}))
	var kind_s: String = _human_kind(str(r.get("kind", "")))
	if kind_s != "":
		lines.append(_t("ui.places.kind", {"p0": kind_s}))
	lines.append(_t("ui.places.danger_qi", {"p0": int(r.get("danger", 0)), "p1": ("%.2f" % (float(r.get("match", 0.0))))}))
	if str(r.get("holder", "")) != "":
		lines.append(_t("ui.places.held_by_2", {"p0": str(r.holder)}))
	if bool(r.get("here", false)):
		lines.append(_t("ui.abode.you_are_here"))
	elif bool(r.get("seasons_known", false)):
		var s: float = float(r.get("seasons", -1.0))
		lines.append(_t("ui.places.route_2", {"p0": (_t("ui.places.no_route") if s < 0.0 else _format_route_duration(r))}))
	var people: int = int(r.get("people", -1))
	if people >= 0:
		lines.append(_t("ui.places.known_people", {"p0": people}))
	var markers: PackedStringArray = _row_markers(r, false)
	if not markers.is_empty():
		lines.append(_t("ui.places.available", {"p0": ", ".join(markers)}))
	var gp_v: Variant = r.get("great_project", null)
	if gp_v is Dictionary and str((gp_v as Dictionary).get("kind", "")) != "":
		lines.append(_gp_summary_text(gp_v as Dictionary))
	return {"id": str(r.id), "title": str(r.get("name", r.id)), "lines": lines}


func _row_accessibility_name(r: Dictionary) -> String:
	var bits: PackedStringArray = [str(r.get("name", r.id))]
	if bool(r.get("here", false)):
		bits.append(_t("ui.places.here"))
	var k: String = _human_kind(str(r.get("kind", "")))
	if k != "":
		bits.append(k)
	bits.append(_t("ui.places.qi", {"p0": ("%.2f" % (float(r.get("match", 0.0))))}))
	bits.append(_t("ui.places.danger", {"p0": int(r.get("danger", 0))}))
	var sub: String = _row_sub_text(r)
	if sub != "":
		bits.append(sub)
	var gp_v: Variant = r.get("great_project", null)
	if gp_v is Dictionary and str((gp_v as Dictionary).get("kind", "")) != "":
		bits.append(_gp_summary_text(gp_v as Dictionary))
	return ", ".join(bits)


func _gp_summary_text(gp: Dictionary) -> String:
	var kind: String = str(gp.get("kind", ""))
	var nkey: String = str(gp.get("name_key", ("gp.kind.%s.name" % kind) if kind != "" else ""))
	var proj_name: String = _t(nkey) if nkey != "" else str(gp.get("name", kind))
	var stg: int = int(gp.get("stage", 0))
	var max_s: int = maxi(1, int(gp.get("max_stages", 1)))
	var ref_i: int = int(gp.get("refinement", 0))
	var base: String = _t("ui.hud.gp.places_summary", {"project": proj_name, "stage": stg, "max_stages": max_s})
	if ref_i > 0:
		base += " +%d" % ref_i
	var parts: PackedStringArray = PackedStringArray([base])
	var ss: String = str(gp.get("standing_state", ""))
	if ss != "":
		parts.append(_t("gp.state." + ss))
	var wp: String = str(gp.get("work_phase", "idle"))
	if wp == "building":
		parts.append(_t("gp.work.building") + " " + _t("ui.hud.gp.building_short", {"seasons": maxi(1, int(gp.get("seasons_left", 1)))}))
	elif wp == "funding":
		parts.append(_t("gp.work.funding"))
	if bool(gp.get("is_patron", false)):
		parts.append(_t("ui.province.gp.patron.badge"))
	return " · ".join(parts)


func _matches_filter(r: Dictionary, key: String) -> bool:
	if key == "" or key == "all":
		return true
	var k: String = str(r.get("kind", "")).to_lower()
	match key:
		"seats":
			return k in SEAT_KINDS
		"towns":
			return k in TOWN_KINDS
		"markets":
			return k == "market" or bool(r.get("market", false)) or Array(r.get("actions", [])).has("market")
		"natural":
			return k in NATURAL_KINDS or (k != "" and not (k in SEAT_KINDS) and not (k in TOWN_KINDS) and k != "market")
	return true


func _matches_search(r: Dictionary, q_folded: String) -> bool:
	if _fold_text(str(r.get("name", ""))).contains(q_folded) \
		or _fold_text(str(r.get("region", ""))).contains(q_folded) \
		or _fold_text(str(r.get("holder", ""))).contains(q_folded) \
		or _fold_text(_human_kind(str(r.get("kind", "")))).contains(q_folded):
		return true
	var gp_v: Variant = r.get("great_project", null)
	if gp_v is Dictionary and str((gp_v as Dictionary).get("kind", "")) != "":
		var gp: Dictionary = gp_v as Dictionary
		if _fold_text(_gp_summary_text(gp)).contains(q_folded) or _fold_text(str(gp.get("name_han", ""))).contains(q_folded):
			return true
	return false


static func _fold_text(s: String) -> String:
	return TextNorm.fold(s)


func _human_kind(kind: String) -> String:
	if kind == "":
		return ""
	if KIND_LABELS.has(kind):
		return _t_dyn(str(KIND_LABELS[kind]))
	var pretty: String = kind.replace("_", " ")
	return pretty.substr(0, 1).to_upper() + pretty.substr(1)


func _kind_word(kind: String) -> String:
	match kind:
		"market": return _t("ui.map.market")
		"sect": return _t("ui.map.sect")
		"work": return _t("ui.places.missions")
		"people": return _t("ui.map.people_here")
		"explore": return _t("ui.map.explore")
		"refining": return _t("ui.places.artifact_refining")
	return kind


func _find(place_id: String) -> Dictionary:
	return _by_id.get(place_id, {})


func _reset_scroll_top() -> void:
	_scroll_reset_token += 1
	_scroll.scroll_vertical = 0
	if is_inside_tree():
		_apply_scroll_top_deferred.call_deferred(_scroll_reset_token, 2)


func _apply_scroll_top_deferred(token: int, remaining: int) -> void:
	if token != _scroll_reset_token or not is_inside_tree():
		return
	_scroll.scroll_vertical = 0
	if remaining > 1:
		_apply_scroll_top_deferred.call_deferred(token, remaining - 1)


func _focus_initial_deferred(token: int) -> void:
	if token != _scroll_reset_token or not is_inside_tree() or not visible:
		return
	if _selected_id != "" and _row_nodes.has(_selected_id):
		var card: Control = _row_nodes[_selected_id].card
		if is_instance_valid(card) and card.is_inside_tree() and card.is_visible_in_tree():
			card.grab_focus()
	elif is_instance_valid(_search) and _search.is_inside_tree() and _search.is_visible_in_tree():
		_search.grab_focus()


func _scroll_card_into_view(card: Control) -> void:
	if not is_instance_valid(card) or card.is_queued_for_deletion():
		return
	if _scroll.is_ancestor_of(card):
		_scroll.ensure_control_visible(card)


static func _clear_children(parent: Node) -> void:
	for c in parent.get_children():
		parent.remove_child(c)
		c.free()


static func _style_chrome_button(b: Button) -> void:
	b.custom_minimum_size = Vector2(30, 30)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("#2A1A12")
	normal.border_color = Illustrated.BRASS
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(3)
	normal.content_margin_left = 4.0
	normal.content_margin_right = 4.0
	normal.content_margin_top = 2.0
	normal.content_margin_bottom = 2.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color("#3B251A")
	hover.border_color = Color("#E6C882")
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color("#1C110B")
	b.add_theme_stylebox_override(&"normal", normal)
	b.add_theme_stylebox_override(&"hover", hover)
	b.add_theme_stylebox_override(&"pressed", pressed)
	b.add_theme_stylebox_override(&"hover_pressed", pressed)
	b.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	b.add_theme_color_override(&"font_color", Illustrated.BONE)
	b.add_theme_color_override(&"font_hover_color", Color("#F6ECD4"))
	b.add_theme_color_override(&"font_focus_color", Illustrated.BONE)
	b.add_theme_color_override(&"font_pressed_color", Illustrated.BRASS)


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.is_pressed() or ke.is_echo():
		return
	if ke.ctrl_pressed and ke.physical_keycode == KEY_F:
		_search.grab_focus()
		get_viewport().set_input_as_handled()
	elif ke.keycode in [KEY_ENTER, KEY_KP_ENTER] and _selected_id != "":
		var owner_ctl: Control = get_viewport().gui_get_focus_owner()
		if owner_ctl != null and (owner_ctl == self or is_ancestor_of(owner_ctl)) \
				and not InputGuards.is_text_input_active(get_viewport()) and not (owner_ctl is Button):
			details_requested.emit(_selected_id)
			get_viewport().set_input_as_handled()
