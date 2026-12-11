class_name PlacesPanel
extends PanelContainer
## The Places panel (design/ux/hud.md, Places panel): every place the player knows as a searchable, filterable
## Rosewood & Brass browser grouped by region, the keyboard and screen-reader path to the custom-drawn map. Selecting
## a row centres the map on it and shows its route as text; "Travel here" opens the focus comparison; Enter, double-
## click, or Details opens the place's details. The current place's free actions sit in the top card. Display only:
## every action is a request through a signal.

## The player selected [param place_id] (the screen centres the map on it).
## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
const _UI := preload("res://src/ui/windows/window_ui_helpers.gd")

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
## "Teleport" via array to [param place_id] (MP-18).
signal teleport_requested(place_id: String)
## "Blink" via Capability #21 to visited [param place_id] (MP-18).
signal blink_requested(place_id: String)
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
	["all", "All"], ["seats", "Seats"], ["towns", "Towns"], ["markets", "Markets"], ["natural", "Natural"]
]
const SORT_MODES := [
	["default", "ui.sort.default"],
	["distance", "ui.sort.distance"],
	["qi", "ui.sort.qi"],
	["development", "ui.sort.development"],
	["danger", "ui.sort.danger"],
]
const KIND_DEV_FALLBACK := {
	"great_seat": 5,
	"minor_seat": 4,
	"city": 4,
	"sect_hall": 3,
	"market": 3,
	"town": 2,
	"village": 1,
}

const SEAT_KINDS := ["great_seat", "minor_seat", "sect_hall"]
const TOWN_KINDS := ["city", "town", "village"]
const NATURAL_KINDS := [
	"peak",
	"spirit_vein",
	"hot_spring",
	"lake",
	"forest",
	"beast_lair",
	"gorge",
	"volcano",
	"lava_vent",
	"lightning_wood",
	"island",
	"mine",
	"ruin"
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

const ACTION_ICONS := {
	"abode": "bubble_abode",
	"explore": "bubble_explore",
	"market": "bubble_market",
	"people": "bubble_people",
	"sect": "bubble_sect",
	"work": "bubble_work",
	"travel": "sym_travel",
	"province": "win_provinces",
	"provinces": "win_provinces",
	"refining": "sym_forge",
}

static var _map_symbol_cache: Dictionary = {}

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
var _sort_lbl := Label.new()
var _sort_option := OptionButton.new()
var _filter_row := HFlowContainer.new()
var _chip_buttons: Dictionary = {}  # filter_key -> Button
var _list_well := PanelContainer.new()
var _scroll := ScrollContainer.new()
var _list_box := VBoxContainer.new()
var _route_box := PanelContainer.new()
var _route := Label.new()
var _travel := Button.new()
var _teleport := Button.new()
var _blink := Button.new()
var _search_wilds := Button.new()
var _details := Button.new()
var _open_market := Button.new()

var _rows: Array = []  # [{id, name, region, kind, danger, match, holder, ...}]
var _by_id: Dictionary = {}  # place_id -> row Dictionary
var _shown: Array = []  # visible place_ids in display order (no empty region placeholders)
var _row_nodes: Dictionary = {}  # place_id -> {card: PanelContainer, sub: Label, hovered: bool}
var _active_filter: String = "all"
var _sort_mode: String = "default"
var _selected_id: String = ""
var _opener: Control = null
var _here_name: String = ""
var _here_actions: Array = []
var _here_locked: bool = false
var _clue_lines: Array = []
var _scroll_reset_token: int = 0
var _distance_resort_queued: bool = false


func _init() -> void:
	visible = false
	_outer.name = "PlacesRoot"
	_outer.add_theme_constant_override("separation", 6)
	add_child(_outer)
	var head := _UI.hbox(_outer, 6, "HeaderRow")
	var head_icon_tex: Texture2D = UiSymbols.tex("win_places")
	if head_icon_tex != null:
		var head_ic: TextureRect = _UI.tex_rect(
			head, head_icon_tex, Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "HeaderIcon"
		)
		head_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.name = "TitleLabel"
	_title.text = _t("ui.outliner.places")
	_title.theme_type_variation = &"HeadingLabel"
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	_count.name = "CountLabel"
	_count.theme_type_variation = &"RowLabel"
	_UI.ctl(_count, {"fc": Color(Illustrated.INK, 0.78), "sfv": Control.SIZE_SHRINK_CENTER})
	_count.accessibility_live = AccessibilityServer.LIVE_POLITE
	head.add_child(_count)
	_close.name = "CloseButton"
	_close.text = "×"
	_UI.ctl(_close, {"a11y": _t("ui.focus.close"), "tip": _t("ui.focus.close_esc")})
	_style_chrome_button(_close)
	_close.pressed.connect(close_panel)
	head.add_child(_close)
	var head_rule := ColorRect.new()
	head_rule.color = Color(Illustrated.BRASS_DIM, 0.55)
	head_rule.custom_minimum_size = Vector2(0, 1)
	_outer.add_child(head_rule)
	_here_card.name = "HereCard"
	_here_card.add_theme_stylebox_override(
		"panel", Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.78), 1, 6.0, 3)
	)
	_outer.add_child(_here_card)
	_here_col.add_theme_constant_override("separation", 4)
	_here_card.add_child(_here_col)
	var here_row := _UI.hbox(_here_col, 5, "HereHeaderRow", true)
	here_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var here_ic_tex: Texture2D = UiSymbols.tex("win_places")
	if here_ic_tex != null:
		var here_ic: TextureRect = _UI.tex_rect(
			here_row, here_ic_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "HereIcon"
		)
		here_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		here_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_here.name = "HereLabel"
	_here.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_here.theme_type_variation = &"RowLabel"
	_here.add_theme_color_override("font_color", Illustrated.INK)
	_here.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	here_row.add_child(_here)
	_actions.name = "HereActions"
	_actions.add_theme_constant_override("h_separation", 6)
	_actions.add_theme_constant_override("v_separation", 4)
	_here_col.add_child(_actions)
	_clues_box.name = "CluesCard"
	_UI.ctl(
		_clues_box,
		{"sb": Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.65), 1, 5.0, 2), "vis": false}
	)
	var clues_col := _UI.vbox(_clues_box, 4, "CluesCardCol")
	_clues.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_clues.theme_type_variation = &"RowLabel"
	_clues.add_theme_color_override("font_color", Illustrated.INK)
	clues_col.add_child(_clues)
	_search_wilds.name = "SearchWildsButton"
	_search_wilds.text = _t("ui.places.search_wilds_btn")
	_search_wilds.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_set_btn_icon(_search_wilds, "bubble_explore", 16, 5)
	_search_wilds.pressed.connect(func(): action_requested.emit("search"))
	TooltipLayer.set_tip(
		_search_wilds,
		{"title": _t("ui.places.search_wilds_btn"), "summary": _t("ui.places.search_wilds_tip")}
	)
	clues_col.add_child(_search_wilds)
	_outer.add_child(_clues_box)
	var search_row := _UI.hbox(_outer, 6, "SearchSortRow")
	_search.name = "SearchInput"
	_search.placeholder_text = _t("ui.places.search_places_ctrl_f")
	_search.accessibility_name = _t("ui.places.search_places")
	_search.clear_button_enabled = true
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.custom_minimum_size = Vector2(110, 28)
	_search.text_changed.connect(func(_t: String): _fill(true))
	search_row.add_child(_search)
	_sort_lbl.name = "SortLabel"
	_sort_lbl.text = _t("ui.sort.label")
	_sort_lbl.add_theme_font_size_override(&"font_size", 13)
	_sort_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
	_sort_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	search_row.add_child(_sort_lbl)
	_sort_option.name = "PlacesSortOption"
	_sort_option.custom_minimum_size = Vector2(112, 28)
	_sort_option.size_flags_horizontal = Control.SIZE_SHRINK_END
	_sort_option.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_UI.style_sort_option(_sort_option, false, 13)
	_UI.ctl(
		_sort_option,
		{
			"a11y": _t("ui.sort.tooltip_title"),
			"tip": {"title": _t("ui.sort.tooltip_title"), "summary": _t("ui.sort.tooltip_summary")},
		}
	)
	_sort_option.item_selected.connect(_on_sort_selected)
	_sync_sort_option()
	search_row.add_child(_sort_option)
	_filter_row.name = "FilterChips"
	_filter_row.add_theme_constant_override("h_separation", 4)
	_filter_row.add_theme_constant_override("v_separation", 4)
	_outer.add_child(_filter_row)
	for spec in FILTER_CHIPS:
		var key: String = str(spec[0])
		var chip := _UI.btn(_filter_row, _t_dyn(str(spec[1])), _on_filter_chip.bind(key), "Filter_" + key)
		_UI.ctl(
			chip,
			{
				"toggle": true,
				"pressed": key == _active_filter,
				"a11y": _t("ui.places.filter", {"p0": _t_dyn(str(spec[1]))})
			}
		)
		_chip_buttons[key] = chip
	_style_filter_chips()
	_list_well.name = "ListWell"
	_UI.ctl(
		_list_well,
		{
			"sfv": Control.SIZE_EXPAND_FILL,
			"sfh": Control.SIZE_EXPAND_FILL,
			"min": Vector2(0, 120),
			"sb": Illustrated.recess(WELL_BG, Color(Illustrated.SEPIA, 0.72), 1, 4.0, 3)
		}
	)
	_outer.add_child(_list_well)
	_scroll.name = "PlaceScroll"
	_UI.ctl(_scroll, {"sfv": Control.SIZE_EXPAND_FILL, "sfh": Control.SIZE_EXPAND_FILL})
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.follow_focus = false
	_list_well.add_child(_scroll)
	_list_box.name = "PlaceList"
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 4)
	_scroll.add_child(_list_box)
	_route_box.name = "RouteCard"
	_UI.ctl(
		_route_box,
		{"sb": Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.72), 1, 5.0, 3), "vis": false}
	)
	var route_row := _UI.hbox(_route_box, 6, "RouteRow", true)
	route_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var route_ic_tex: Texture2D = UiSymbols.tex("sym_travel")
	if route_ic_tex != null:
		var route_ic: TextureRect = _UI.tex_rect(
			route_row, route_ic_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "RouteIcon"
		)
		route_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		route_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_route.name = "RouteLabel"
	_route.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_route.theme_type_variation = &"RowLabel"
	_route.add_theme_color_override("font_color", Illustrated.INK)
	_route.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	route_row.add_child(_route)
	_outer.add_child(_route_box)
	var buttons := _UI.hbox(_outer, 8, "FooterActions")
	_travel.name = "TravelButton"
	_travel.text = _t("ui.map.travel_here")
	_travel.theme_type_variation = &"CommitButton"
	_travel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_travel.disabled = true
	_set_btn_icon(_travel, "sym_travel", 16, 5)
	_travel.pressed.connect(
		func():
			if _selected_id != "" and not _travel.disabled:
				travel_requested.emit(_selected_id)
	)
	buttons.add_child(_travel)
	_teleport.name = "TeleportButton"
	_teleport.text = _t("ui.places.teleport_btn")
	_teleport.visible = false
	_teleport.disabled = true
	_set_btn_icon(_teleport, "sym_travel", 15, 4)
	_teleport.pressed.connect(
		func():
			if _selected_id != "" and not _teleport.disabled:
				teleport_requested.emit(_selected_id)
	)
	buttons.add_child(_teleport)
	_blink.name = "BlinkButton"
	_blink.text = _t("ui.places.blink_btn")
	_blink.visible = false
	_blink.disabled = true
	_set_btn_icon(_blink, "sym_travel", 15, 4)
	_blink.pressed.connect(
		func():
			if _selected_id != "" and not _blink.disabled:
				blink_requested.emit(_selected_id)
	)
	buttons.add_child(_blink)
	_details.name = "DetailsButton"
	_details.text = _t("ui.places.details_enter")
	_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details.disabled = true
	_set_btn_icon(_details, "win_places", 16, 5)
	_details.pressed.connect(
		func():
			if _selected_id != "" and not _details.disabled:
				details_requested.emit(_selected_id)
	)
	buttons.add_child(_details)
	_open_market.name = "OpenMarketButton"
	_open_market.text = _t("ui.places.open_market")
	_open_market.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_open_market.disabled = true
	_set_btn_icon(_open_market, "bubble_market", 16, 5)
	_open_market.pressed.connect(
		func():
			if not _open_market.disabled:
				action_requested.emit("market")
	)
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
func open_panel(
	here_name: String, here_actions: Array, locked: bool, rows: Array, clue_lines: Array, opener: Control
) -> void:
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
	_sort_mode = "default"
	_distance_resort_queued = false
	_selected_id = ""
	_search.text = ""
	_apply_compact()
	_sync_filter_chips()
	_sync_sort_option()
	_fill(true)
	visible = true
	_reset_scroll_top()
	_focus_initial_deferred.call_deferred(_scroll_reset_token)


func _sync_here_and_clues() -> void:
	_here.text = _t("ui.places.you_are_here") + " " + _here_name
	_clear_children(_actions)
	for k in _here_actions:
		var kind_s: String = str(k)
		var abtn: Button = _UI.btn(
			_actions,
			_kind_word(kind_s) + ((" [" + _t("ui.common.locked") + "]") if _here_locked else ""),
			func(): action_requested.emit(kind_s),
			"HereAction_" + kind_s,
			&"",
			Vector2.ZERO,
			_t("ui.map.locked_while_an_event_waits_look_only") if _here_locked else ""
		)
		_set_btn_icon(abtn, _action_icon_id(kind_s), 18, 6)
	_actions.visible = not _here_actions.is_empty()
	_clues.text = (
		(_t("ui.places.clue_search_areas") + "\n" + "\n".join(_clue_lines)) if not _clue_lines.is_empty() else ""
	)
	_search_wilds.disabled = _here_locked
	_clues_box.visible = not _clue_lines.is_empty()


## Refreshes panel chrome, filter chips, footer buttons, and active rows in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	_title.text = _t("ui.outliner.places")
	_UI.ctl(_close, {"a11y": _t("ui.focus.close"), "tip": _t("ui.focus.close_esc")})
	_search.placeholder_text = _t("ui.places.search_places_ctrl_f")
	_search.accessibility_name = _t("ui.places.search_places")
	_sort_lbl.text = _t("ui.sort.label")
	_UI.ctl(
		_sort_option,
		{
			"a11y": _t("ui.sort.tooltip_title"),
			"tip": {"title": _t("ui.sort.tooltip_title"), "summary": _t("ui.sort.tooltip_summary")},
		}
	)
	_sync_sort_option()
	for spec in FILTER_CHIPS:
		var key: String = str(spec[0])
		var chip: Button = _chip_buttons.get(key) as Button
		if chip != null and is_instance_valid(chip):
			var lbl: String = _t_dyn(str(spec[1]))
			chip.text = lbl
			chip.accessibility_name = _t("ui.places.filter", {"p0": lbl})
	_travel.text = _t("ui.map.travel_here")
	_teleport.text = _t("ui.places.teleport_btn")
	_blink.text = _t("ui.places.blink_btn")
	_search_wilds.text = _t("ui.places.search_wilds_btn")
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
		var sub_rich: RichTextLabel = entry.get("sub_rich") as RichTextLabel
		if sub_rich != null:
			var sub_bb: String = _row_sub_bbcode(r)
			sub_rich.text = sub_bb
			sub_rich.visible = sub_bb != ""
		var card: Control = entry.card
		_UI.ctl(card, {"tip": _row_tooltip(r), "a11y": _row_accessibility_name(r)})
	if _selected_id == place_id:
		_update_route_card(r)
	if _sort_mode == "distance" and not _distance_resort_queued:
		_distance_resort_queued = true
		_flush_distance_resort.call_deferred()


func _flush_distance_resort() -> void:
	_distance_resort_queued = false
	if visible and _sort_mode == "distance" and not _rows.is_empty():
		var keep_y: int = _scroll.scroll_vertical
		_fill(false)
		_scroll.scroll_vertical = keep_y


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


## Returns the active place sort mode (`"default"`, `"distance"`, `"qi"`, `"development"`, `"danger"`).
func sort_mode() -> String:
	return _sort_mode


## Sets the active place sort mode and refreshes the visible place list.
func set_sort_mode(mode: String) -> void:
	var normalized: String = "default"
	for spec in SORT_MODES:
		if str(spec[0]) == mode:
			normalized = mode
			break
	if _sort_mode == normalized:
		return
	_sort_mode = normalized
	_sync_sort_option()
	if not _rows.is_empty():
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
	_distance_resort_queued = false
	if not visible:
		return
	visible = false
	if _opener != null and is_instance_valid(_opener):
		_opener.grab_focus()
	closed.emit()


func _effective_compact() -> bool:
	if _compact_explicit:
		return _compact
	return (
		is_inside_tree()
		and anchor_right > 0.0
		and get_viewport_rect().size.x > 0.0
		and get_viewport_rect().size.x < 1500.0
	)


func _apply_compact() -> void:
	var c: bool = _effective_compact()
	_last_effective_compact = c
	_outer.add_theme_constant_override("separation", 4 if c else 6)
	_here_col.add_theme_constant_override("separation", 3 if c else 4)
	_here_card.add_theme_stylebox_override(
		"panel", Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.78), 1, 4.0 if c else 6.0, 3)
	)
	_list_box.add_theme_constant_override("separation", 3 if c else 4)
	_list_well.add_theme_stylebox_override(
		"panel", Illustrated.recess(WELL_BG, Color(Illustrated.SEPIA, 0.72), 1, 3.0 if c else 4.0, 3)
	)
	_route_box.add_theme_stylebox_override(
		"panel", Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.72), 1, 4.0 if c else 5.0, 3)
	)
	_close.custom_minimum_size = Vector2(26, 26) if c else Vector2(30, 30)
	_sort_lbl.visible = not c
	_sort_option.custom_minimum_size = Vector2(104, 26) if c else Vector2(124, 28)
	_UI.style_sort_option(_sort_option, c, 12 if c else 13)
	_style_filter_chips()


func _sync_sort_option() -> void:
	_sort_option.clear()
	var sel_idx: int = 0
	for i in SORT_MODES.size():
		var spec: Array = SORT_MODES[i]
		_sort_option.add_item(_t(str(spec[1])), i)
		if str(spec[0]) == _sort_mode:
			sel_idx = i
	_sort_option.select(sel_idx)


func _on_sort_selected(index: int) -> void:
	if index >= 0 and index < SORT_MODES.size():
		set_sort_mode(str(SORT_MODES[index][0]))


static func _place_dev_score(r: Dictionary) -> float:
	if r.has("development"):
		return float(r.get("development", 0.0))
	if r.has("dev"):
		return float(r.get("dev", 0.0))
	var stats_v: Variant = r.get("stats", null)
	if stats_v is Dictionary and (stats_v as Dictionary).has("development"):
		return float((stats_v as Dictionary).get("development", 0.0))
	return float(KIND_DEV_FALLBACK.get(str(r.get("kind", "")), 0))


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
	var normal := _UI.sb(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.78), 1, 3, hpad, vpad)
	var hover := _UI.sb_dup(normal, ROW_HOVER_BG, Illustrated.BRASS)
	var pressed := _UI.sb_dup(normal, Color("#2A1A12"), Illustrated.BRASS)
	var ring := RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER)
	for k in _chip_buttons:
		var b: Button = _chip_buttons[k]
		_UI.apply_btn_styles(b, normal, hover, pressed, null, false)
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
	var mode: String = _sort_mode
	sorted.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var na: String = str(a.get("name", ""))
			var nb: String = str(b.get("name", ""))
			var nfa: String = str(name_fold_cache.get(na, ""))
			var nfb: String = str(name_fold_cache.get(nb, ""))
			match mode:
				"distance":
					var ah_d: bool = bool(a.get("here", false))
					var bh_d: bool = bool(b.get("here", false))
					if ah_d != bh_d:
						return ah_d
					var sa: float = float(a.get("seasons", -1.0))
					var sb: float = float(b.get("seasons", -1.0))
					var a_ok: bool = sa >= 0.0
					var b_ok: bool = sb >= 0.0
					if a_ok != b_ok:
						return a_ok
					if a_ok and not is_equal_approx(sa, sb):
						return sa < sb
				"qi":
					var qa: float = float(a.get("match", 0.0))
					var qb: float = float(b.get("match", 0.0))
					if not is_equal_approx(qa, qb):
						return qa > qb
				"development":
					var dva: float = _place_dev_score(a)
					var dvb: float = _place_dev_score(b)
					if not is_equal_approx(dva, dvb):
						return dva > dvb
					var qa_d: float = float(a.get("match", 0.0))
					var qb_d: float = float(b.get("match", 0.0))
					if not is_equal_approx(qa_d, qb_d):
						return qa_d > qb_d
				"danger":
					var dga: int = int(a.get("danger", 0))
					var dgb: int = int(b.get("danger", 0))
					if dga != dgb:
						return dga < dgb
					var qa_g: float = float(a.get("match", 0.0))
					var qb_g: float = float(b.get("match", 0.0))
					if not is_equal_approx(qa_g, qb_g):
						return qa_g > qb_g
				_:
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
			if nfa != nfb:
				return nfa < nfb
			if na != nb:
				return na < nb
			return str(a.get("id", "")) < str(b.get("id", ""))
	)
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
		_UI.ctl(
			_UI.wlbl(
				_list_box,
				_t("ui.places.no_places_match_this_filter"),
				0,
				Color(Illustrated.INK, 0.78),
				&"RowLabel",
				"EmptyLabel"
			),
			{"halign": HORIZONTAL_ALIGNMENT_CENTER, "min": Vector2(0, 48), "valign": VERTICAL_ALIGNMENT_CENTER}
		)
		_selected_id = ""
		_travel.disabled = true
		_details.disabled = true
		_open_market.disabled = true
		_route.text = ""
		_route_box.visible = false
		if reset_scroll:
			_reset_scroll_top()
		return
	var group_by_region: bool = _sort_mode == "default"
	var region_counts: Dictionary = {}
	if group_by_region:
		for r in matched:
			var reg: String = str(r.get("region", ""))
			region_counts[reg] = int(region_counts.get(reg, 0)) + 1
	var current_region: String = "~"
	var region_idx: int = 0
	var here_visible_id: String = ""
	for r in matched:
		if group_by_region:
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
	var band := _UI.panel(null, null, "RegionHeader_" + str(idx), true)
	band.set_meta("region_name", region)
	var sb := _UI.sb(REGION_BAND_BG, Illustrated.BRASS_DIM, 0, 2, 7.0 if c else 8.0, 2.0 if c else 3.0)
	sb.border_width_left = 3
	sb.border_width_bottom = 1
	sb.border_width_top = 0
	sb.border_width_right = 0
	band.add_theme_stylebox_override("panel", sb)
	var row := _UI.hbox(band, 6)
	var reg_ic_tex: Texture2D = UiSymbols.tex("win_provinces")
	if reg_ic_tex != null:
		var reg_ic: TextureRect = _UI.tex_rect(
			row, reg_ic_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "RegionIcon"
		)
		reg_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		reg_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.lbl(
		row,
		region if region != "" else _t("ui.places.uncharted"),
		13 if c else 14,
		Illustrated.INK,
		false,
		&"RowLabel",
		"RegionTitle",
		true
	)
	var cnt_pill: PanelContainer = _UI.icon_pill(
		row,
		"win_places",
		str(count),
		Illustrated.PAPER_TILE,
		Color(Illustrated.SEPIA, 0.72),
		Illustrated.INK,
		11 if c else 12,
		13,
		"RegionCountPill"
	)
	cnt_pill.size_flags_horizontal = Control.SIZE_SHRINK_END
	return band


func _build_place_row(r: Dictionary) -> Dictionary:
	var c: bool = _effective_compact()
	var pid: String = str(r.id)
	var is_here: bool = bool(r.get("here", false))
	var card := _UI.panel(null, null, "PlaceRow_" + pid, true)
	card.set_meta("place_id", pid)
	_UI.ctl(card, {"fm": Control.FOCUS_ALL, "mf": Control.MOUSE_FILTER_STOP})
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var row_shell := _UI.hbox(card, 6 if c else 8, "RowShell", true)
	row_shell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row_shell.add_child(_build_place_thumb(r, is_here))
	var col := _UI.vbox(row_shell, 2 if c else 3, "", true)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Line 1: Place title (bold ink) + compact kind pill (+ Here highlight pill) | right-aligned Qi & Danger tags.
	var line1 := _UI.hbox(col, 4 if c else 6, "Line1", true)
	line1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var left_flow := _UI.hflow(line1, 4 if c else 5, 2)
	_UI.ctl(left_flow, {"sfh": Control.SIZE_EXPAND_FILL, "mf": Control.MOUSE_FILTER_IGNORE})
	var title := _UI.lbl(
		left_flow, str(r.get("name", pid)), 14 if c else 15, Illustrated.INK, false, &"RowLabel", "PlaceName"
	)
	_UI.ctl(title, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var kind_label: String = _human_kind(str(r.get("kind", "")))
	if kind_label != "":
		left_flow.add_child(
			_make_pill(
				"KindPill",
				kind_label,
				Illustrated.PAPER_TILE,
				Color(Illustrated.SEPIA, 0.72),
				Color(Illustrated.INK, 0.88),
				c
			)
		)
	if is_here:
		left_flow.add_child(
			_make_pill("HerePill", _t("ui.places.here"), Illustrated.CINNABAR, Illustrated.BRASS, Illustrated.BONE, c)
		)
	var tags := _UI.hbox(line1, 4, "StatTags")
	_UI.ctl(tags, {"sfh": Control.SIZE_SHRINK_END, "sfv": Control.SIZE_SHRINK_BEGIN, "mf": Control.MOUSE_FILTER_IGNORE})
	var qi_text: String = _t("ui.places.qi", {"p0": "%.2f" % (float(r.get("match", 0.0)))})
	tags.add_child(_make_rtxt_pill("QiTag", "cult", qi_text, QI_PILL_BG, Color(QI_PILL_INK, 0.45), QI_PILL_INK, c))
	var danger: int = int(r.get("danger", 0))
	var d_bg: Color = DANGER_HIGH_BG if danger >= 4 else (DANGER_MID_BG if danger >= 2 else DANGER_LOW_BG)
	var d_ink: Color = DANGER_HIGH_INK if danger >= 4 else (DANGER_MID_INK if danger >= 2 else Illustrated.INK)
	var d_sym: String = "status_combat" if danger >= 4 else ("status_warn" if danger >= 2 else "status_shield")
	tags.add_child(
		_make_rtxt_pill("DangerTag", d_sym, _t("ui.places.danger", {"p0": danger}), d_bg, Color(d_ink, 0.45), d_ink, c)
	)

	# Line 2: Unified inline icon subtitle (faction, travel time once, fee, people, market/actions).
	var sub_bb: String = _row_sub_bbcode(r)
	var sub_rich: RichTextLabel = _UI.rtxt(
		col, sub_bb, 12 if c else 13, Color(Illustrated.INK, 0.82), true, "PlaceSubRich", true
	)
	sub_rich.visible = sub_bb != ""
	# Hidden plain-text mirror keeps the PlaceSub Label contract for unit tests without duplicating display text.
	var sub := _UI.lbl(col, _row_sub_text(r), 0, null, false, &"", "PlaceSub")
	sub.visible = false
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Line 3 (optional): Great Project text-mode summary & jump link (AC-HUD-GP-06 screen-reader / keyboard parity).
	var gp_btn: Button = null
	var gp_v: Variant = r.get("great_project", null)
	if gp_v is Dictionary and str((gp_v as Dictionary).get("kind", "")) != "":
		var gp: Dictionary = (gp_v as Dictionary).duplicate(true)
		var gp_row := _UI.hbox(col, 6, "GpSummaryRow", true)
		var gp_lbl := _UI.wlbl(
			gp_row, _gp_summary_text(gp), 12 if c else 13, Illustrated.INK, &"", "GpSummaryLabel", true
		)
		gp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var jump_txt: String = (
			_t("ui.hud.gp.jump_abode") if str(gp.get("holder_kind", "")) == "player" else _t("ui.hud.gp.jump_works")
		)
		gp_btn = _UI.btn(
			gp_row,
			jump_txt,
			func(): great_project_requested.emit(pid, gp.duplicate(true)),
			"GpJumpButton_" + pid,
			&"",
			Vector2.ZERO,
			{"id": "places_gp_jump:" + pid, "title": _gp_summary_text(gp), "summary": jump_txt},
			false,
			12 if c else 13
		)
		_UI.ctl(
			gp_btn,
			{
				"fm": Control.FOCUS_ALL,
				"sfv": Control.SIZE_SHRINK_CENTER,
				"a11y": "%s: %s" % [str(r.get("name", pid)), jump_txt]
			}
		)
	_UI.ctl(card, {"a11y": _row_accessibility_name(r), "tip": _row_tooltip(r)})
	TooltipLayer.set_clickable(card, true)
	card.gui_input.connect(_on_row_gui_input.bind(pid))
	card.mouse_entered.connect(_on_row_hover.bind(pid, true))
	card.mouse_exited.connect(_on_row_hover.bind(pid, false))
	var entry := {
		"card": card,
		"sub": sub,
		"sub_rich": sub_rich,
		"gp_btn": gp_btn,
		"hovered": false,
		"here": is_here
	}
	_style_row_card(card, false, false, is_here)
	return entry


func _make_pill(node_name: String, text: String, bg: Color, edge: Color, fg: Color, is_compact: bool) -> PanelContainer:
	return _UI.pill(text, bg, edge, fg, 12 if is_compact else 13, 4.0 if is_compact else 6.0, 1.0, &"", node_name)


func _make_rtxt_pill(
	node_name: String, sym_id: String, text: String, bg: Color, edge: Color, fg: Color, is_compact: bool
) -> PanelContainer:
	var fs: int = 12 if is_compact else 13
	var p := _UI.panel(null, _UI.sb(bg, edge, 1, 3, 4.0 if is_compact else 6.0, 1.0), node_name)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bb_str: String = UiSymbols.stat_bb(sym_id, text, fs) if text != "" else ""
	var rt: RichTextLabel = _UI.rtxt(p, bb_str, fs, fg, false, node_name + "_Text")
	rt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.accessibility_name = text
	return p


static func _build_place_thumb(r: Dictionary, is_here: bool) -> PanelContainer:
	var frame := _UI.panel(
		null,
		_UI.sb(Color("#1E130D"), Illustrated.BRASS if is_here else Illustrated.BRASS_DIM, 1, 2, 1.0),
		"PlaceThumb"
	)
	frame.custom_minimum_size = Vector2(44, 28)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.clip_contents = true
	var resolved: Dictionary = _resolve_place_thumb(r)
	var thumb_tex: Texture2D = resolved.get("tex") as Texture2D
	if thumb_tex != null:
		var is_painting: bool = bool(resolved.get("is_painting", false))
		var tr := _UI.tex_rect(
			frame,
			thumb_tex,
			Vector2(42, 26) if is_painting else Vector2(24, 24),
			TextureRect.STRETCH_KEEP_ASPECT_COVERED if is_painting else TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
			"PlaceThumbArt" if is_painting else "PlaceThumbSymbol"
		)
		tr.clip_contents = true
		tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL if is_painting else Control.SIZE_SHRINK_CENTER
		tr.size_flags_vertical = Control.SIZE_EXPAND_FILL if is_painting else Control.SIZE_SHRINK_CENTER
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return frame


static func _resolve_place_thumb(r: Dictionary) -> Dictionary:
	var paint_v: Variant = r.get("painting", null)
	if paint_v is Texture2D:
		return {"tex": paint_v as Texture2D, "is_painting": true}
	if paint_v is String and str(paint_v).strip_edges() != "":
		var p_tex: Texture2D = Illustrated.tex(str(paint_v).strip_edges())
		if p_tex != null:
			return {"tex": p_tex, "is_painting": true}
	if r.has("continent_id"):
		var cid: int = int(r.get("continent_id", -1))
		if cid >= 0:
			var cp_tex: Texture2D = PortraitPicker.place_painting(cid)
			if cp_tex != null:
				return {"tex": cp_tex, "is_painting": true}
	var kind_s: String = str(r.get("kind", "")).strip_edges().to_lower()
	if kind_s != "":
		var sym_path: String = "res://assets/map/symbols/%s.png" % kind_s
		if not _map_symbol_cache.has(sym_path):
			_map_symbol_cache[sym_path] = (
				load(sym_path) as Texture2D if ResourceLoader.exists(sym_path) else null
			)
		var sym_tex: Texture2D = _map_symbol_cache[sym_path] as Texture2D
		if sym_tex != null:
			return {"tex": sym_tex, "is_painting": false}
		var kind_ui: Texture2D = UiSymbols.tex("place_kind:" + kind_s)
		if kind_ui != null:
			return {"tex": kind_ui, "is_painting": false}
	return {"tex": UiSymbols.tex("win_places"), "is_painting": false}


static func _action_icon_id(kind: String) -> String:
	var k: String = kind.strip_edges().to_lower()
	if ACTION_ICONS.has(k):
		return str(ACTION_ICONS[k])
	return "win_places"


static func _set_btn_icon(b: Button, sym_id: String, px: int = 18, sep: int = 6) -> void:
	if b == null or sym_id == "":
		return
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t == null:
		return
	b.icon = t
	b.add_theme_constant_override(&"icon_max_width", px)
	b.add_theme_constant_override(&"h_separation", sep)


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
	var target: int = clampi(0 if idx < 0 else idx + delta, 0, _shown.size() - 1)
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
	var fee_i: int = int(r.get("fee", -1))
	var can_blink: bool = bool(r.get("can_blink", false))
	_travel.disabled = is_here
	_teleport.visible = (not is_here) and fee_i >= 0
	_teleport.disabled = is_here or fee_i < 0 or _here_locked
	if fee_i >= 0:
		_teleport.text = _t("ui.places.teleport_fee_btn", {"p0": HudReadouts.stones_text(float(fee_i))})
		TooltipLayer.set_tip(
			_teleport,
			{"title": _t("ui.places.teleport_btn"), "summary": _t("ui.text_panel.teleport_tip_summary")}
		)
	_blink.visible = (not is_here) and can_blink
	_blink.disabled = is_here or not can_blink or _here_locked
	TooltipLayer.set_tip(
		_blink,
		{"title": _t("ui.places.blink_btn"), "summary": _t("ui.text_panel.blink_tip_summary")}
	)
	_details.disabled = false
	_open_market.disabled = not (is_here and has_mkt)
	var mkt_tip: String = (
		_t("ui.places.open_the_local_market_window")
		if (is_here and has_mkt)
		else (_t("ui.places.travel_here_to_open_this_market") if has_mkt else _t("ui.places.no_market_at_this_place"))
	)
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
	var text: String = (
		_t("ui.places.route")
		+ " %s, %s %d" % [_format_route_duration(r), _t("ui.places.danger_2"), int(r.get("danger", 0))]
	)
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


func _row_sub_bbcode(r: Dictionary) -> String:
	var parts: PackedStringArray = []
	var holder: String = str(r.get("holder", "")).strip_edges()
	if holder != "":
		parts.append(_inline_sym_segment("win_sect", _t("ui.places.held_by", {"p0": holder})))
	if not bool(r.get("here", false)) and bool(r.get("seasons_known", false)):
		var s: float = float(r.get("seasons", -1.0))
		if s < 0.0:
			parts.append(UiSymbols.escape_bbcode(_t("ui.places.no_route")))
		else:
			parts.append(_inline_sym_segment("sym_time", _format_route_duration(r)))
	var fee_val: int = int(r.get("fee", -1))
	if fee_val >= 0:
		parts.append(_inline_sym_segment("lt", str(fee_val)))
	var people: int = int(r.get("people", -1))
	if people >= 0:
		parts.append(
			_inline_sym_segment(
				"bubble_people", _t("ui.places.d_person" if people == 1 else "ui.places.d_people", {"p0": people})
			)
		)
	for m in _row_marker_entries(r, people >= 0):
		var md: Dictionary = m as Dictionary
		parts.append(_inline_sym_segment(str(md.get("sym", "")), str(md.get("label", ""))))
	return " · ".join(parts)


static func _inline_sym_segment(sym_id: String, text: String) -> String:
	var escaped: String = UiSymbols.escape_bbcode(text)
	if sym_id == "":
		return escaped
	var ic: String = UiSymbols.bb(sym_id, 14)
	return ("%s %s" % [ic, escaped]) if ic != "" else escaped


func _row_marker_entries(r: Dictionary, has_people_count: bool) -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	for k in Array(r.get("actions", [])):
		var ks: String = str(k)
		if ks == "people" and has_people_count:
			continue
		var label: String = _kind_word(ks)
		if label != "" and not seen.has(label):
			seen[label] = true
			out.append({"label": label, "sym": _action_icon_id(ks)})
	var mission_v: Variant = r.get("mission", "")
	if (
		(mission_v is String and str(mission_v) != "")
		or bool(r.get("has_mission", false))
		or int(r.get("missions", 0)) > 0
	):
		var m_lbl: String = (
			str(mission_v) if (mission_v is String and str(mission_v) != "") else _t("ui.places.missions")
		)
		if not seen.has(m_lbl) and not seen.has(_t("ui.places.missions")):
			seen[m_lbl] = true
			out.append({"label": m_lbl, "sym": "bubble_work"})
	var event_v: Variant = r.get("event", "")
	if (event_v is String and str(event_v) != "") or bool(r.get("has_event", false)):
		var e_lbl: String = str(event_v) if (event_v is String and str(event_v) != "") else _t("ui.places.event")
		if not seen.has(e_lbl):
			seen[e_lbl] = true
			out.append({"label": e_lbl, "sym": "sym_event"})
	return out


func _row_markers(r: Dictionary, has_people_count: bool) -> PackedStringArray:
	var out: PackedStringArray = []
	for m in _row_marker_entries(r, has_people_count):
		out.append(str((m as Dictionary).get("label", "")))
	return out


func _row_tooltip(r: Dictionary) -> Dictionary:
	var lines: Array = []
	if str(r.get("region", "")) != "":
		lines.append(_t("ui.places.region", {"p0": str(r.region)}))
	var kind_s: String = _human_kind(str(r.get("kind", "")))
	if kind_s != "":
		lines.append(_t("ui.places.kind", {"p0": kind_s}))
	lines.append(
		_t("ui.places.danger_qi", {"p0": int(r.get("danger", 0)), "p1": "%.2f" % (float(r.get("match", 0.0)))})
	)
	if str(r.get("holder", "")) != "":
		lines.append(_t("ui.places.held_by_2", {"p0": str(r.holder)}))
	if bool(r.get("here", false)):
		lines.append(_t("ui.abode.you_are_here"))
	elif bool(r.get("seasons_known", false)):
		var s: float = float(r.get("seasons", -1.0))
		lines.append(
			_t("ui.places.route_2", {"p0": _t("ui.places.no_route") if s < 0.0 else _format_route_duration(r)})
		)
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
	bits.append(_t("ui.places.qi", {"p0": "%.2f" % (float(r.get("match", 0.0)))}))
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
		parts.append(
			(
				_t("gp.work.building")
				+ " "
				+ _t("ui.hud.gp.building_short", {"seasons": maxi(1, int(gp.get("seasons_left", 1)))})
			)
		)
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
	if (
		_fold_text(str(r.get("name", ""))).contains(q_folded)
		or _fold_text(str(r.get("region", ""))).contains(q_folded)
		or _fold_text(str(r.get("holder", ""))).contains(q_folded)
		or _fold_text(_human_kind(str(r.get("kind", "")))).contains(q_folded)
	):
		return true
	var gp_v: Variant = r.get("great_project", null)
	if gp_v is Dictionary and str((gp_v as Dictionary).get("kind", "")) != "":
		var gp: Dictionary = gp_v as Dictionary
		if (
			_fold_text(_gp_summary_text(gp)).contains(q_folded)
			or _fold_text(str(gp.get("name_han", ""))).contains(q_folded)
		):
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
		"market":
			return _t("ui.map.market")
		"sect":
			return _t("ui.map.sect")
		"work":
			return _t("ui.places.missions")
		"people":
			return _t("ui.map.people_here")
		"explore":
			return _t("ui.map.explore")
		"refining":
			return _t("ui.places.artifact_refining")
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
	_UI.style_chrome_btn(b, Vector2(30, 30), false)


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
		if (
			owner_ctl != null
			and (owner_ctl == self or is_ancestor_of(owner_ctl))
			and not InputGuards.is_text_input_active(get_viewport())
			and not (owner_ctl is Button)
		):
			details_requested.emit(_selected_id)
			get_viewport().set_input_as_handled()
