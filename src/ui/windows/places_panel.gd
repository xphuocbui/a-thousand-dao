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
const _UiThemeAssets := preload("res://src/ui/theme/ui_theme_assets.gd")
const _QueryGreatProjects := preload("res://src/gameplay/session/query_great_projects.gd")

var loc: Loc = null


func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()


func _t(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	var l: Loc = _loc()
	return l.t(key, params, ctx) if l != null else key


func _tf(key: String, fallback: String, params: Dictionary = {}) -> String:
	var l: Loc = _loc()
	if l != null:
		if l.has_key(key):
			return l.t(key, params)
		return l.substitute_tokens(fallback, params)
	var out: String = fallback
	for k in params:
		out = out.replace("{%s}" % str(k), str(params[k]))
	return out


func _fmt_dec(x: float, decimals: int = 2) -> String:
	var l: Loc = _loc()
	if l != null and l.fmt != null:
		return l.fmt.format_decimal(x, decimals)
	return ("%." + str(decimals) + "f") % x


func _t_or(key: String, en_fallback: String, vi_fallback: String, params: Dictionary = {}) -> String:
	var l: Loc = _loc()
	if l != null:
		if key != "" and l.has_key(key):
			return l.t(key, params)
		var code: String = l.active_locale()
		var base: String = vi_fallback if code == "vi" else en_fallback
		if code == Loc.PSEUDO_LOCALE:
			base = l.pseudo_transform(base)
		return l.substitute_tokens(base, params)
	var out: String = en_fallback
	for k in params:
		out = out.replace("{%s}" % str(k), str(params[k]))
	return out


func _t_dyn(raw: String) -> String:
	return HudReadouts.t_dyn(raw, _loc())


signal place_selected(place_id: String)
## "Travel here" on [param place_id].
signal travel_requested(place_id: String)
## Travel posture toggled (`true` = Safest Roads, `false` = Fastest).
signal travel_posture_changed(safe_roads: bool)
## Player clicked Corroborate Clue on [param clue_id] with local contact [param contact_npc_id].
signal clue_corroborate_requested(clue_id: String, contact_npc_id: String)
## Player clicked Discard Clue on [param clue_id].
signal clue_discard_requested(clue_id: String)
## Player clicked 1-click Set Rumor Inquiry on multi-piece artifact set [param set_id] (`T2-06`).
signal set_rumor_requested(set_id: String)
## Generic session action request with args (e.g. `"track_set_rumor"`, `[set_id]`).
signal session_action_requested(action: String, args: Array)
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
	"travel": "building:road",
	"province": "win_provinces",
	"provinces": "win_provinces",
	"refining": "building:artifact_forge",
}
const GP_BUILDING_ICON := {
	"ho_thanh_dai_tran": "building:warding_wall",
	"tu_linh_dai_tran": "building:gathering_array",
	"dan_lo": "building:alchemy_hall",
	"tang_kinh_cac": "building:scripture_pavilion",
	"thuong_hoi_quan": "building:market_hall",
	"tinh_that": "building:meditation_chamber",
	"linh_dien": "building:spirit_fields",
	"linh_mach_cu": "building:vein_dressing",
	"hai_de": "building:landing",
	"thien_the": "building:formation_hall",
}
const PAGE_SIZE: int = 40
const ROMAN_STAGES := ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]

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
var _header_banner := PanelContainer.new()
var _header_icon: TextureRect = null
var _title := Label.new()
var _count_pill := PanelContainer.new()
var _count := Label.new()
var _close := Button.new()
var _here_card := PanelContainer.new()
var _here_col := VBoxContainer.new()
var _here := Label.new()
var _actions := HFlowContainer.new()
var _clues_box := PanelContainer.new()
var _clues := Label.new()
var _clue_entries_box := VBoxContainer.new()
var _set_rumor_box := VBoxContainer.new()
var _search_wilds_hint := Label.new()
var _search := LineEdit.new()
var _sort_lbl := Label.new()
var _sort_option := OptionButton.new()
var _filter_strip: Control = null
var _chip_buttons: Dictionary = {}  # filter_key -> Button
var _list_well := PanelContainer.new()
var _scroll := ScrollContainer.new()
var _list_box := VBoxContainer.new()
var _pager_row := HBoxContainer.new()
var _pager_prev := Button.new()
var _pager_lbl := Label.new()
var _pager_next := Button.new()
var _route_box := PanelContainer.new()
var _route := Label.new()
var _posture_row := HBoxContainer.new()
var _posture_lbl := Label.new()
var _posture_fastest := Button.new()
var _posture_safest := Button.new()
var _route_compare_lbl := Label.new()
var _footer_actions := HFlowContainer.new()
var _travel := Button.new()
var _teleport := Button.new()
var _blink := Button.new()
var _search_wilds := Button.new()
var _details := Button.new()
var _open_market := Button.new()

var _rows: Array = []  # [{id, name, region, kind, danger, match, holder, ...}]
var _by_id: Dictionary = {}  # place_id -> row Dictionary
var _matched_ids: Array = []  # all matched place_ids in sorted order across all pages
var _shown: Array = []  # visible place_ids on the active page in display order (no empty region placeholders)
var _row_nodes: Dictionary = {}  # place_id -> {card: PanelContainer, sub: Label, hovered: bool}
var _active_filter: String = "all"
var _sort_mode: String = "default"
var _page: int = 0
var _total_pages: int = 1
var _selected_id: String = ""
var _opener: Control = null
var _here_name: String = ""
var _here_actions: Array = []
var _here_locked: bool = false
var _clue_lines: Array = []
var _clue_entries: Array = []
var _has_searchable_in_region: bool = true
var _has_structured_clues: bool = false
var _local_contacts: Array = []
var _selected_clue_contact: Dictionary = {}  # clue_id -> chosen witness npc_id
var _held_sets: Array = []  # Array[Dictionary] from GameQuery.player_held_sets_for_rumor()
var _travel_safe_roads: bool = false
var _route_comparisons: Dictionary = {}  # place_id -> {fastest: Dictionary, safest: Dictionary}
var _scroll_reset_token: int = 0
var _distance_resort_queued: bool = false
var _bound_tips: TooltipLayer = null
var _applied_avoid_rect: Rect2 = Rect2()


func _init() -> void:
	visible = false
	_outer.name = "PlacesRoot"
	_outer.add_theme_constant_override("separation", 6)
	add_child(_outer)
	_header_banner.name = "HeaderBanner"
	_header_banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	refresh_theme_chrome()
	_outer.add_child(_header_banner)
	var head := _UI.hbox(_header_banner, 6, "HeaderRow", true)
	var head_icon_tex: Texture2D = UiSymbols.tex("win_places")
	if head_icon_tex != null:
		var icon_frame := _UI.panel(
			head, _UI.sb(Color("#1A0F0A"), Illustrated.BRASS, 1, 3, 2.0, 2.0), "WindowIconFrame"
		)
		icon_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_header_icon = _UI.tex_rect(
			icon_frame, head_icon_tex, Vector2(24, 24), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "HeaderIcon"
		)
		_header_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_header_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.name = "TitleLabel"
	_title.text = _t("ui.outliner.places")
	_title.theme_type_variation = &"WoodHeading"
	_title.add_theme_color_override(&"font_color", Illustrated.BONE)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(_title)
	_count_pill.name = "CountPill"
	_count_pill.add_theme_stylebox_override(
		&"panel", _UI.sb(Color("#1A0F0A"), Color(Illustrated.BRASS, 0.72), 1, 3, 6.0, 2.0)
	)
	_count_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_count_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_count_pill.visible = false
	head.add_child(_count_pill)
	_count.name = "CountLabel"
	_UI.apply_surface_ink(_count, &"wood", true)
	_count.add_theme_font_size_override(&"font_size", 12)
	_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_count.accessibility_live = AccessibilityServer.LIVE_POLITE
	_count_pill.add_child(_count)
	_close.name = "CloseButton"
	_close.text = "×"
	_UI.ctl(_close, {"a11y": _t("ui.focus.close"), "tip": _t("ui.focus.close_esc")})
	_style_chrome_button(_close)
	_close.pressed.connect(close_panel)
	head.add_child(_close)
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
	_UI.apply_surface_ink(_here, &"paper", false)
	_here.theme_type_variation = &"RowLabel"
	_here.add_theme_color_override(&"font_color", Illustrated.INK)
	_here.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	here_row.add_child(_here)
	_actions.name = "HereActions"
	_actions.add_theme_constant_override("h_separation", 5)
	_actions.add_theme_constant_override("v_separation", 4)
	_here_col.add_child(_actions)
	_clues_box.name = "CluesCard"
	_UI.ctl(
		_clues_box,
		{"sb": Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.65), 1, 5.0, 2), "vis": false}
	)
	var clues_col := _UI.vbox(_clues_box, 4, "CluesCardCol")
	_clues.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_UI.apply_surface_ink(_clues, &"paper", false)
	_clues.theme_type_variation = &"RowLabel"
	_clues.add_theme_color_override(&"font_color", Illustrated.INK)
	clues_col.add_child(_clues)
	_clue_entries_box.name = "ClueEntriesBox"
	_clue_entries_box.add_theme_constant_override(&"separation", 4)
	_clue_entries_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clue_entries_box.visible = false
	clues_col.add_child(_clue_entries_box)
	_set_rumor_box.name = "SetRumorTrackingStrip"
	_set_rumor_box.add_theme_constant_override(&"separation", 4)
	_set_rumor_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_set_rumor_box.visible = false
	clues_col.add_child(_set_rumor_box)
	var search_wilds_row := _UI.hbox(clues_col, 6, "SearchWildsRow", true)
	_search_wilds.name = "SearchWildsButton"
	_search_wilds.text = _t("ui.places.search_wilds_btn")
	_search_wilds.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_set_btn_icon(_search_wilds, "bubble_explore", 16, 5)
	_search_wilds.pressed.connect(func(): action_requested.emit("search"))
	TooltipLayer.set_tip(
		_search_wilds,
		{"title": _t("ui.places.search_wilds_btn"), "summary": _t("ui.places.search_wilds_tip")}
	)
	search_wilds_row.add_child(_search_wilds)
	_UI.icon_pill(
		search_wilds_row,
		"sym_time",
		_tf("ui.turn.season_cost_one", "1 season"),
		Color("#E4CE9C"),
		Color(Illustrated.BRASS_DIM, 0.78),
		Illustrated.GILT,
		11,
		14,
		"SearchWildsTimeCostBadge"
	)
	_search_wilds_hint.name = "SearchWildsHint"
	_search_wilds_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_UI.apply_surface_ink(_search_wilds_hint, &"paper", false)
	_search_wilds_hint.add_theme_font_size_override(&"font_size", 11)
	_search_wilds_hint.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.78))
	_search_wilds_hint.visible = false
	clues_col.add_child(_search_wilds_hint)
	_outer.add_child(_clues_box)
	var search_row := _UI.hbox(_outer, 6, "SearchSortRow")
	_search.name = "SearchInput"
	_search.placeholder_text = _t("ui.places.search_places_ctrl_f")
	_search.accessibility_name = _t("ui.places.search_places")
	_search.clear_button_enabled = true
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.custom_minimum_size = Vector2(148, 28)
	_search.text_changed.connect(
		func(_t: String):
			_page = 0
			_fill(true)
	)
	search_row.add_child(_search)
	_sort_lbl.name = "SortLabel"
	_sort_lbl.text = _t("ui.sort.label")
	_UI.apply_surface_ink(_sort_lbl, &"paper", false)
	_sort_lbl.add_theme_font_size_override(&"font_size", 13)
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
	var tab_specs: Array = []
	for spec in FILTER_CHIPS:
		var key: String = str(spec[0])
		var lbl: String = _t_dyn(str(spec[1]))
		tab_specs.append(
			{
				"id": key,
				"label": lbl,
				"name": "Filter_" + key,
				"a11y": _t("ui.places.filter", {"p0": lbl}),
			}
		)
	_filter_strip = _UI.tab_strip(_outer, tab_specs, _active_filter, _on_filter_chip, false)
	_filter_strip.name = "FilterChips"
	_chip_buttons = Dictionary(_filter_strip.get_meta(&"tab_buttons", {}))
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
	_UI.style_scrollbar(_scroll.get_v_scroll_bar())
	_list_well.add_child(_scroll)
	_list_box.name = "PlaceList"
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 4)
	_scroll.add_child(_list_box)
	_UI.add_scroll_fade(_scroll, WELL_BG)
	_pager_row.name = "PlacesPagerRow"
	_pager_row.add_theme_constant_override(&"separation", 6)
	_pager_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_pager_row.visible = false
	_pager_prev.name = "PlacesPagerPrev"
	_pager_prev.text = _t_or("ui.common.prev", "Prev", "Trước")
	_pager_prev.custom_minimum_size = Vector2(64, 26)
	_pager_prev.pressed.connect(func(): set_page(_page - 1))
	_pager_row.add_child(_pager_prev)
	_pager_lbl.name = "PlacesPagerLabel"
	_pager_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pager_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pager_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_UI.apply_surface_ink(_pager_lbl, &"paper", false)
	_pager_lbl.add_theme_font_size_override(&"font_size", 12)
	_pager_row.add_child(_pager_lbl)
	_pager_next.name = "PlacesPagerNext"
	_pager_next.text = _t_or("ui.common.next", "Next", "Tiếp")
	_pager_next.custom_minimum_size = Vector2(64, 26)
	_pager_next.pressed.connect(func(): set_page(_page + 1))
	_pager_row.add_child(_pager_next)
	_outer.add_child(_pager_row)
	_route_box.name = "RouteCard"
	_UI.ctl(
		_route_box,
		{"sb": Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.72), 1, 5.0, 3), "vis": false}
	)
	var route_col := _UI.vbox(_route_box, 4, "RouteCardCol", true)
	var route_row := _UI.hbox(route_col, 6, "RouteRow", true)
	route_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var route_ic_tex: Texture2D = UiSymbols.tex("building:road")
	if route_ic_tex == null:
		route_ic_tex = UiSymbols.tex("win_places")
	if route_ic_tex != null:
		var route_ic: TextureRect = _UI.tex_rect(
			route_row, route_ic_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "RouteIcon"
		)
		route_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		route_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_route.name = "RouteLabel"
	_route.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_UI.apply_surface_ink(_route, &"paper", false)
	_route.theme_type_variation = &"RowLabel"
	_route.add_theme_color_override(&"font_color", Illustrated.INK)
	_route.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	route_row.add_child(_route)
	_posture_row.name = "TravelPostureRow"
	_posture_row.add_theme_constant_override(&"separation", 5)
	_posture_row.visible = false
	route_col.add_child(_posture_row)
	_posture_lbl.name = "TravelPostureLabel"
	_posture_lbl.text = _tf("ui.places.travel_posture_label", "Route posture:")
	_UI.apply_surface_ink(_posture_lbl, &"paper", false)
	_posture_lbl.add_theme_font_size_override(&"font_size", 12)
	_posture_lbl.add_theme_color_override(&"font_color", Illustrated.GILT)
	_posture_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_posture_row.add_child(_posture_lbl)
	_posture_fastest.name = "PostureFastestBtn"
	_posture_fastest.text = _tf("ui.places.posture_fastest", "Fastest")
	_posture_fastest.toggle_mode = true
	_posture_fastest.button_pressed = true
	_posture_fastest.pressed.connect(func(): _set_travel_posture_from_ui(false))
	_posture_row.add_child(_posture_fastest)
	_posture_safest.name = "PostureSafestBtn"
	_posture_safest.text = _tf("ui.places.posture_safest", "Safest Roads")
	_posture_safest.toggle_mode = true
	_posture_safest.button_pressed = false
	_posture_safest.pressed.connect(func(): _set_travel_posture_from_ui(true))
	_posture_row.add_child(_posture_safest)
	_route_compare_lbl.name = "RouteComparisonLabel"
	_route_compare_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_UI.apply_surface_ink(_route_compare_lbl, &"paper", false)
	_route_compare_lbl.add_theme_font_size_override(&"font_size", 11)
	_route_compare_lbl.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.84))
	_route_compare_lbl.visible = false
	route_col.add_child(_route_compare_lbl)
	_sync_posture_buttons()
	_outer.add_child(_route_box)
	_UI.filigree_rule(_outer, 6.0, "FooterDivider")
	_footer_actions.name = "FooterActions"
	_footer_actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer_actions.add_theme_constant_override(&"h_separation", 6)
	_footer_actions.add_theme_constant_override(&"v_separation", 4)
	_outer.add_child(_footer_actions)
	_travel.name = "TravelButton"
	_travel.text = _t("ui.map.travel_here")
	_travel.theme_type_variation = &"CommitButton"
	_travel.disabled = true
	_set_btn_icon(_travel, "building:road", 15, 4)
	_travel.pressed.connect(
		func():
			if _selected_id != "" and not _travel.disabled:
				travel_requested.emit(_selected_id)
	)
	_footer_actions.add_child(_travel)
	_teleport.name = "TeleportButton"
	_teleport.text = _t("ui.places.teleport_btn")
	_teleport.visible = false
	_teleport.disabled = true
	_set_btn_icon(_teleport, "building:formation_hall", 15, 4)
	_teleport.pressed.connect(
		func():
			if _selected_id != "" and not _teleport.disabled:
				teleport_requested.emit(_selected_id)
	)
	_footer_actions.add_child(_teleport)
	_blink.name = "BlinkButton"
	_blink.text = _t("ui.places.blink_btn")
	_blink.visible = false
	_blink.disabled = true
	_set_btn_icon(_blink, "building:gathering_array", 15, 4)
	_blink.pressed.connect(
		func():
			if _selected_id != "" and not _blink.disabled:
				blink_requested.emit(_selected_id)
	)
	_footer_actions.add_child(_blink)
	_details.name = "DetailsButton"
	_details.text = _t("ui.places.details_enter")
	_details.disabled = true
	_set_btn_icon(_details, "win_places", 15, 4)
	_details.pressed.connect(
		func():
			if _selected_id != "" and not _details.disabled:
				details_requested.emit(_selected_id)
	)
	_footer_actions.add_child(_details)
	_open_market.name = "OpenMarketButton"
	_open_market.text = _t("ui.places.open_market")
	_open_market.disabled = true
	_set_btn_icon(_open_market, "bubble_market", 15, 4)
	_open_market.pressed.connect(
		func():
			if not _open_market.disabled:
				action_requested.emit("market")
	)
	_footer_actions.add_child(_open_market)
	_style_footer_buttons()


## Rebuilds HiDPI-sensitive carved rosewood header banner chrome to match [WindowHost] across scale changes.
func refresh_theme_chrome() -> void:
	var banner_sb: StyleBox = RosewoodTheme.header_ribbon_stylebox()
	if banner_sb is StyleBoxTexture or banner_sb is _UiThemeAssets.HiDpiNineSliceStyleBox:
		banner_sb.content_margin_left = 12.0
		banner_sb.content_margin_right = 12.0
		banner_sb.content_margin_top = 5.0
		banner_sb.content_margin_bottom = 5.0
	elif banner_sb is StyleBoxFlat:
		var flat_sb := banner_sb as StyleBoxFlat
		flat_sb.bg_color = Color("#24150E")
		flat_sb.border_color = Illustrated.BRASS
		flat_sb.set_border_width_all(1)
		flat_sb.border_width_bottom = 2
		flat_sb.set_corner_radius_all(3)
		flat_sb.content_margin_left = 8.0
		flat_sb.content_margin_right = 8.0
		flat_sb.content_margin_top = 5.0
		flat_sb.content_margin_bottom = 5.0
	_header_banner.add_theme_stylebox_override(&"panel", banner_sb)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_RESIZED:
			if not _compact_explicit:
				var eff: bool = _effective_compact()
				if eff != _last_effective_compact:
					_apply_compact()
					if visible and not _rows.is_empty():
						_fill()
			if visible:
				_sync_tooltip_avoid_rect(true)
		NOTIFICATION_VISIBILITY_CHANGED:
			_sync_tooltip_avoid_rect(visible)
		NOTIFICATION_EXIT_TREE:
			_sync_tooltip_avoid_rect(false)


func _find_host_tooltip_layer() -> TooltipLayer:
	var parent_n: Node = get_parent()
	if parent_n == null:
		return null
	var canvas: Node = parent_n.find_child("TooltipCanvasLayer", false, false)
	if canvas != null:
		for ch in canvas.get_children():
			if ch is TooltipLayer:
				return ch as TooltipLayer
	for sib in parent_n.get_children():
		if sib is TooltipLayer:
			return sib as TooltipLayer
	return null


func _bottom_map_bar_rect() -> Rect2:
	if not is_inside_tree():
		return Rect2()
	var vp_sz: Vector2 = get_viewport_rect().size
	if vp_sz.x <= 0.0 or vp_sz.y <= 120.0:
		return Rect2()
	var parent_n: Node = get_parent()
	if parent_n != null:
		for sib in parent_n.get_children():
			if sib is Control and sib != self and (sib as Control).visible:
				if sib.find_child("Z4ModeZoomDivider", false, false) != null:
					var br: Rect2 = (sib as Control).get_global_rect()
					if br.size.y > 0.0 and br.position.y > vp_sz.y * 0.5:
						var top_y: float = maxf(0.0, br.position.y - 6.0)
						return Rect2(0.0, top_y, vp_sz.x, vp_sz.y - top_y)
	return Rect2(0.0, vp_sz.y - 60.0, vp_sz.x, 60.0)


func _sync_tooltip_avoid_rect(active: bool) -> void:
	if _bound_tips != null and is_instance_valid(_bound_tips) and _applied_avoid_rect.has_area():
		var cleaned: Array = []
		for r in _bound_tips.avoid_rects:
			if r is Rect2 and (r as Rect2) == _applied_avoid_rect:
				continue
			cleaned.append(r)
		_bound_tips.avoid_rects = cleaned
	_applied_avoid_rect = Rect2()
	if active and is_inside_tree() and visible:
		_bound_tips = _find_host_tooltip_layer()
		if _bound_tips != null:
			var bar_rect: Rect2 = _bottom_map_bar_rect()
			if bar_rect.has_area():
				var next_avoid: Array = _bound_tips.avoid_rects.duplicate()
				next_avoid.append(bar_rect)
				_bound_tips.avoid_rects = next_avoid
				_applied_avoid_rect = bar_rect
	else:
		_bound_tips = null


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
	_clue_entries.clear()
	_has_structured_clues = false
	_has_searchable_in_region = true
	_local_contacts.clear()
	_route_comparisons.clear()
	_sync_here_and_clues()
	_rows = rows
	_by_id.clear()
	for r in _rows:
		r["seasons"] = float(r.get("seasons", -1.0))
		r["_name_fold"] = _fold_text(str(r.get("name", "")))
		r["_reg_fold"] = _fold_text(str(r.get("region", "")))
		_by_id[str(r.id)] = r
	_active_filter = "all"
	_sort_mode = "default"
	_page = 0
	_total_pages = 1
	_distance_resort_queued = false
	_selected_id = ""
	_search.text = ""
	_apply_compact()
	_sync_filter_chips()
	_sync_sort_option()
	_fill(true)
	visible = true
	_sync_tooltip_avoid_rect(true)
	_sync_tooltip_avoid_rect.call_deferred(true)
	_reset_scroll_top()
	_focus_initial_deferred.call_deferred(_scroll_reset_token)


func _sync_here_and_clues() -> void:
	var c: bool = _effective_compact()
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
		_style_compact_wood_btn(abtn, c)
		_set_btn_icon(abtn, _action_icon_id(kind_s), 15 if c else 17, 4 if c else 5)
	_actions.visible = not _here_actions.is_empty()
	_clues.text = (
		(_t("ui.places.clue_search_areas") + "\n" + "\n".join(_clue_lines)) if not _clue_lines.is_empty() else ""
	)
	_clues.visible = (not _has_structured_clues) and (not _clue_lines.is_empty())
	_clue_entries_box.visible = _has_structured_clues and not _clue_entries.is_empty()
	_set_rumor_box.visible = not _held_sets.is_empty()
	_search_wilds.disabled = _here_locked or (_has_structured_clues and not _has_searchable_in_region)
	if _has_structured_clues:
		_sync_search_wilds_hint()
	else:
		_search_wilds_hint.visible = false
	_clues_box.visible = (not _clue_lines.is_empty()) or (not _clue_entries.is_empty()) or (not _held_sets.is_empty())


## Populates structured discovery clues with interactive Corroborate Clue and Discard Clue buttons,
## and updates Search the Wilds availability and guidance using [param has_searchable_in_region]
## (`GameQuery.has_clues_in_current_region`). Optionally accepts [param held_sets] from
## [method GameQuery.player_held_sets_for_rumor].
func set_discovery_clues(
	clue_entries: Array, has_searchable_in_region: bool, local_contacts: Array = [], held_sets: Array = []
) -> void:
	_clue_entries = clue_entries.duplicate(true)
	_has_searchable_in_region = has_searchable_in_region
	_local_contacts = local_contacts.duplicate(true)
	_has_structured_clues = true
	if not held_sets.is_empty():
		_held_sets = held_sets.duplicate(true)
	_rebuild_clue_entries_ui()
	_rebuild_set_rumor_ui()
	_sync_search_wilds_hint()
	_clues.visible = false
	_clue_entries_box.visible = not _clue_entries.is_empty()
	_set_rumor_box.visible = not _held_sets.is_empty()
	_search_wilds.disabled = _here_locked or not _has_searchable_in_region
	_clues_box.visible = (not _clue_entries.is_empty()) or (not _clue_lines.is_empty()) or (not _held_sets.is_empty())


## Populates the compact Set Rumor Tracking strip from [method GameQuery.player_held_sets_for_rumor].
func set_held_sets_for_rumor(held_sets: Array) -> void:
	_held_sets = held_sets.duplicate(true)
	_rebuild_set_rumor_ui()
	_set_rumor_box.visible = not _held_sets.is_empty()
	_clues_box.visible = (not _clue_entries.is_empty()) or (not _clue_lines.is_empty()) or (not _held_sets.is_empty())


## Convenience setter accepting a full [method GameQuery.discovery_clues_view] dictionary and optional
## [method GameQuery.player_held_sets_for_rumor] array.
func set_discovery_clues_view(view_d: Dictionary, held_sets: Array = []) -> void:
	set_discovery_clues(
		Array(view_d.get("clues", [])),
		bool(view_d.get("has_searchable_clues_in_region", false)),
		Array(view_d.get("contacts", [])),
		held_sets
	)
	if held_sets.is_empty() and view_d.has("player_held_sets_for_rumor"):
		set_held_sets_for_rumor(Array(view_d.get("player_held_sets_for_rumor", [])))


## Sets the active travel posture (`true` = Safest Roads, `false` = Fastest) without emitting [signal travel_posture_changed].
func set_travel_posture(safe_roads: bool) -> void:
	_travel_safe_roads = safe_roads
	_sync_posture_buttons()
	if _selected_id != "":
		var r: Dictionary = _find(_selected_id)
		if not r.is_empty():
			_update_route_card(r)


## Returns true when the active travel posture is Safest Roads (`false` = Fastest).
func is_safe_roads_posture() -> bool:
	return _travel_safe_roads


## Supplies live `Travel.estimate_journey_risk` summaries for both Fastest and Safest Roads routes to [param place_id],
## displaying route seasons & ambush risk side by side inside the route card.
func set_route_comparison(place_id: String, fastest: Dictionary, safest: Dictionary) -> void:
	if place_id == "":
		return
	_route_comparisons[place_id] = {
		"fastest": fastest.duplicate(true),
		"safest": safest.duplicate(true),
	}
	if _selected_id == place_id:
		var r: Dictionary = _find(place_id)
		if not r.is_empty():
			_update_route_card(r)


func _set_travel_posture_from_ui(safe_roads: bool) -> void:
	if _travel_safe_roads == safe_roads:
		_sync_posture_buttons()
		return
	_travel_safe_roads = safe_roads
	_sync_posture_buttons()
	if _selected_id != "":
		var r: Dictionary = _find(_selected_id)
		if not r.is_empty():
			_update_route_card(r)
	travel_posture_changed.emit(_travel_safe_roads)


func _sync_posture_buttons() -> void:
	var c: bool = _effective_compact()
	_posture_fastest.set_pressed_no_signal(not _travel_safe_roads)
	_posture_safest.set_pressed_no_signal(_travel_safe_roads)
	if _travel_safe_roads:
		_style_compact_wood_btn(_posture_fastest, c)
		_style_compact_commit_btn(_posture_safest, c)
	else:
		_style_compact_commit_btn(_posture_fastest, c)
		_style_compact_wood_btn(_posture_safest, c)


func _sync_search_wilds_hint() -> void:
	if _has_searchable_in_region:
		_search_wilds_hint.text = _tf(
			"ui.places.search_wilds_has_leads",
			"Active leads in this region — searching the wilds spends 1 season."
		)
		_search_wilds_hint.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.80))
		TooltipLayer.set_tip(
			_search_wilds,
			{"title": _t("ui.places.search_wilds_btn"), "summary": _t("ui.places.search_wilds_tip")}
		)
	else:
		_search_wilds_hint.text = _tf(
			"ui.places.search_wilds_no_leads_here",
			"No active searchable leads in this region — travel to a clue's region or discard debunked leads."
		)
		_search_wilds_hint.add_theme_color_override(&"font_color", DANGER_MID_INK)
		TooltipLayer.set_tip(
			_search_wilds,
			{
				"title": _t("ui.places.search_wilds_btn"),
				"summary": _tf(
					"ui.places.search_wilds_no_leads_here",
					"No active searchable leads in this region — travel to a clue's region or discard debunked leads."
				),
			}
		)
	_search_wilds_hint.visible = true


func _clue_eligible_quotes(clue: Dictionary) -> Array:
	var raw_quotes: Array = Array(clue.get("contact_quotes", []))
	var elig_ids: Array = Array(clue.get("eligible_contact_ids", []))
	if not raw_quotes.is_empty():
		var out: Array = []
		for raw_q in raw_quotes:
			if not (raw_q is Dictionary):
				continue
			var qd: Dictionary = raw_q as Dictionary
			var qid: String = str(qd.get("id", ""))
			if qid == "":
				continue
			var is_elig: bool = bool(qd.get("eligible", elig_ids.has(qid) if not elig_ids.is_empty() else str(qd.get("unavailable_reason", "")) == ""))
			if is_elig:
				out.append(qd)
		return out
	# Legacy fallback when contact_quotes is not supplied on the clue DTO
	if clue.has("in_current_region") and not bool(clue.get("in_current_region", true)):
		return []
	var by_ids: Array = Array(clue.get("corroborated_by_ids", []))
	var clue_reg: String = str(clue.get("region_id", clue.get("region", "")))
	var fallback_out: Array = []
	for raw_n in _local_contacts:
		if not (raw_n is Dictionary):
			continue
		var nd: Dictionary = raw_n as Dictionary
		var nid: String = str(nd.get("id", ""))
		if nid == "" or by_ids.has(nid):
			continue
		if not elig_ids.is_empty() and not elig_ids.has(nid):
			continue
		var nreg: String = str(nd.get("region_id", ""))
		var is_local: bool = bool(nd.get("at_here", true)) or (clue_reg != "" and nreg == clue_reg)
		if not is_local:
			continue
		var att: int = int(nd.get("attitude", 0))
		if att <= -30:
			continue
		var fav_free: bool = bool(nd.get("favor_free", att >= 30))
		fallback_out.append(
			{
				"id": nid,
				"name": str(nd.get("name", nid)),
				"attitude": att,
				"favor_free": fav_free,
				"quoted_cost_lt": int(nd.get("quoted_cost_lt", 0 if fav_free else 5)),
				"season_cost": float(nd.get("season_cost", clue.get("season_cost", 0.15))),
				"accuracy_pct": float(nd.get("accuracy_pct", clue.get("accuracy_pct", 62.0))),
				"is_certain_tie": bool(nd.get("is_certain_tie", false)),
				"certainty_reason": str(nd.get("certainty_reason", clue.get("certainty_reason", ""))),
				"eligible": true,
				"unavailable_reason": "",
			}
		)
	fallback_out.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if bool(a.get("is_certain_tie", false)) != bool(b.get("is_certain_tie", false)):
				return bool(a.get("is_certain_tie", false))
			if bool(a.get("favor_free", false)) != bool(b.get("favor_free", false)):
				return bool(a.get("favor_free", false))
			return int(a.get("attitude", 0)) > int(b.get("attitude", 0))
	)
	return fallback_out


func _pick_corroboration_contact(clue: Dictionary) -> Dictionary:
	var elig: Array = _clue_eligible_quotes(clue)
	if elig.is_empty():
		return {}
	var cid: String = str(clue.get("id", "%s|%s" % [str(clue.get("slot", "")), str(clue.get("region_id", clue.get("region", "")))]))
	var chosen_id: String = str(_selected_clue_contact.get(cid, ""))
	if chosen_id != "":
		for raw_q in elig:
			if str((raw_q as Dictionary).get("id", "")) == chosen_id:
				return raw_q as Dictionary
	var best_id: String = str(clue.get("best_contact_id", ""))
	if best_id != "":
		for raw_q in elig:
			if str((raw_q as Dictionary).get("id", "")) == best_id:
				return raw_q as Dictionary
	return elig[0] as Dictionary


func _certainty_indicator_text(cert_reason: String, is_certain_tie: bool) -> String:
	if is_certain_tie or cert_reason.begins_with("trusted_tie"):
		return _t_or(
			"ui.places.clue_certain_pinned_friend",
			"100% Certain (Pinned Bond)",
			"Chắc chắn 100% (Cố nhân tin cậy)"
		)
	if cert_reason == "second_local_witness":
		return _t_or(
			"ui.places.clue_certain_two_witnesses",
			"100% Certain (2nd Local Witness)",
			"Chắc chắn 100% (Nhân chứng thứ 2)"
		)
	return ""


func _clue_unavailable_text(reason: String, reg_name: String, cost_lt: int) -> String:
	match reason:
		"not_in_clue_region":
			return _t_or(
				"ui.places.clue_unavail_not_in_region",
				"Travel to {p0} to corroborate this clue with local witnesses.",
				"Cần di chuyển tới {p0} để kiểm chứng manh mối với nhân chứng địa phương.",
				{"p0": reg_name}
			)
		"no_contacts_here":
			return _t_or(
				"ui.places.clue_unavail_no_contacts",
				"No living local contacts at this location to question.",
				"Không có nhân sĩ địa phương tại đây để hỏi thăm."
			)
		"contact_hostile":
			return _t_or(
				"ui.places.clue_unavail_hostile",
				"Local contacts here are hostile and refuse to corroborate.",
				"Nhân sĩ tại đây đang thù địch, từ chối kiểm chứng."
			)
		"insufficient_stones":
			return _t_or(
				"ui.places.clue_unavail_stones",
				"Need {p0} to pay a non-friendly witness.",
				"Cần {p0} để trả phí hỏi thăm nhân chứng chưa thân thiết.",
				{"p0": HudReadouts.stones_text(float(cost_lt))}
			)
		"insufficient_season_time":
			return _t_or(
				"ui.places.clue_unavail_season_time",
				"Not enough remaining time this season to corroborate this clue.",
				"Không đủ thời gian còn lại trong mùa này để kiểm chứng manh mối."
			)
		"repeat_witness":
			return _t_or(
				"ui.places.clue_unavail_repeat",
				"All local witnesses here were already consulted on this clue.",
				"Mọi nhân chứng tại đây đều đã được hỏi về manh mối này."
			)
		"already_verified":
			return _t_or(
				"ui.places.clue_verified_tip",
				"Already corroborated with certainty.",
				"Manh mối đã được kiểm chứng chắc chắn."
			)
		"already_debunked":
			return _t_or(
				"ui.places.clue_debunked_tip",
				"This rumour has been debunked and can be discarded.",
				"Tin đồn này đã bị bác bỏ và có thể xóa."
			)
		"already_found":
			return _t_or(
				"ui.places.clue_already_found_tip",
				"This hidden site has already been found.",
				"Bí cảnh này đã được phát hiện."
			)
		_:
			return _tf(
				"ui.places.clue_need_contact_tip",
				"Requires a living non-hostile local contact in the clue's region."
			)


func _rebuild_clue_entries_ui() -> void:
	_clear_children(_clue_entries_box)
	if _clue_entries.is_empty():
		return
	var c: bool = _effective_compact()
	_UI.lbl(
		_clue_entries_box,
		_t("ui.places.clue_search_areas"),
		12,
		Illustrated.GILT,
		false,
		&"RowLabel",
		"ClueEntriesHeading"
	)
	for i in _clue_entries.size():
		if not (_clue_entries[i] is Dictionary):
			continue
		var cl: Dictionary = _clue_entries[i] as Dictionary
		var cid: String = str(cl.get("id", "%s|%s" % [str(cl.get("slot", "")), str(cl.get("region_id", cl.get("region", "")))]))
		var safe_cid: String = cid.replace("|", "_").replace(":", "_").replace(" ", "_")
		var is_debunked: bool = bool(cl.get("debunked", false))
		var is_found: bool = bool(cl.get("found", false))
		var corr_st: String = str(cl.get("corroborated", ""))
		var corr_certain: bool = bool(cl.get("corroborated_certain", corr_st == "verified" and not cl.has("can_corroborate")))
		var row_panel := _UI.panel(
			_clue_entries_box,
			_UI.sb(
				DANGER_HIGH_BG if is_debunked else ROW_BG,
				Color(DANGER_HIGH_INK, 0.55) if is_debunked else Color(Illustrated.BRASS_DIM, 0.60),
				1,
				3,
				5.0,
				3.0
			),
			"ClueEntryRow_" + safe_cid
		)
		var rcol := _UI.vbox(row_panel, 3, "", true)
		var kind_s: String = str(cl.get("kind", "rumour")).capitalize()
		var target_s: String = str(cl.get("target_words", "hidden site"))
		var reg_s: String = str(cl.get("region_name", cl.get("region_id", "?")))
		var qual_v: float = float(cl.get("quality", 0.0))
		var cov_pct: int = roundi(clampf(float(cl.get("cumulative_coverage", 0.0)) * 100.0, 0.0, 100.0))
		var status_tag: String = ""
		if is_found:
			status_tag = _tf("ui.places.clue_status_found", "Found")
		elif is_debunked:
			status_tag = _tf("ui.places.clue_status_debunked", "Debunked")
		elif corr_st == "verified" and corr_certain:
			status_tag = _tf("ui.places.clue_status_verified", "Verified")
		elif corr_st == "verified":
			status_tag = _t_or("ui.places.clue_status_partial", "1 Witness", "1 Nhân chứng")
		var line_txt: String = "%s: %s (%s) · Q %.2f" % [kind_s, target_s, reg_s, qual_v]
		if cov_pct > 0:
			line_txt += " · %s" % _tf("ui.places.clue_searched_pct", "{pct}% searched", {"pct": cov_pct})
		if status_tag != "":
			line_txt += " [%s]" % status_tag
		_UI.wlbl(rcol, line_txt, 11 if c else 12, DANGER_HIGH_INK if is_debunked else Illustrated.INK, &"", "ClueEntryLabel", true)

		var elig_quotes: Array = _clue_eligible_quotes(cl)
		var contact: Dictionary = _pick_corroboration_contact(cl)
		var contact_id: String = str(contact.get("id", ""))
		var contact_name: String = str(contact.get("name", ""))
		var dto_can_corr: bool = (
			bool(cl.get("can_corroborate", false))
			if cl.has("can_corroborate")
			else ((not is_found) and (not is_debunked) and not corr_certain)
		)
		var can_corroborate: bool = (not _here_locked) and dto_can_corr and contact_id != ""
		var unavail_code: String = str(cl.get("unavailable_reason", ""))
		if unavail_code == "":
			if is_found:
				unavail_code = "already_found"
			elif is_debunked:
				unavail_code = "already_debunked"
			elif corr_certain:
				unavail_code = "already_verified"
			elif cl.has("in_current_region") and not bool(cl.get("in_current_region", true)):
				unavail_code = "not_in_clue_region"
			elif contact_id == "":
				unavail_code = "no_contacts_here"

		var quoted_lt: int = int(contact.get("quoted_cost_lt", cl.get("quoted_cost_lt", 5)))
		var season_cost: float = float(contact.get("season_cost", cl.get("season_cost", 0.15)))
		var acc_pct: float = float(contact.get("accuracy_pct", cl.get("accuracy_pct", 0.0)))
		var att_val: int = int(contact.get("attitude", 0))
		var favor_free: bool = bool(contact.get("favor_free", quoted_lt <= 0))
		var cert_reason: String = str(contact.get("certainty_reason", cl.get("certainty_reason", "")))
		var is_cert_tie: bool = bool(contact.get("is_certain_tie", false))
		var cert_txt: String = _certainty_indicator_text(cert_reason, is_cert_tie)

		var w_pick: OptionButton = null
		if elig_quotes.size() > 1 and dto_can_corr:
			var pick_row := _UI.hbox(rcol, 4, "ClueWitnessPickerRow_" + safe_cid)
			_UI.lbl(
				pick_row,
				_t_or("ui.places.clue_witness_label", "Witness:", "Nhân chứng:"),
				11,
				Color(Illustrated.INK, 0.85)
			)
			w_pick = OptionButton.new()
			w_pick.name = "CorroborateContactPick_" + safe_cid
			w_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			w_pick.clip_text = true
			w_pick.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			for qi in elig_quotes.size():
				var qd: Dictionary = elig_quotes[qi] as Dictionary
				var q_lt: int = int(qd.get("quoted_cost_lt", 5))
				var q_free: bool = bool(qd.get("favor_free", q_lt <= 0))
				var q_cost_s: String = (
					_t_or("ui.places.cost_free", "Free", "Miễn phí")
					if q_free
					else HudReadouts.stones_text(float(q_lt))
				)
				var q_lbl: String = _t_or(
					"ui.places.clue_witness_option",
					"{name} (Attitude {att} · {cost} · {acc}%)",
					"{name} (Thiện cảm {att} · {cost} · {acc}%)",
					{
						"name": str(qd.get("name", qd.get("id", ""))),
						"att": "%+d" % int(qd.get("attitude", 0)),
						"cost": q_cost_s,
						"acc": "%.0f" % float(qd.get("accuracy_pct", 62.0)),
					}
				)
				w_pick.add_item(q_lbl, qi)
				w_pick.set_item_metadata(qi, str(qd.get("id", "")))
				if str(qd.get("id", "")) == contact_id:
					w_pick.select(qi)
			pick_row.add_child(w_pick)

		var meta_lbl: Label = null
		if contact_id != "" and dto_can_corr:
			meta_lbl = _UI.wlbl(
				rcol,
				"",
				11,
				RosewoodTheme.semantic_good_paper() if cert_txt != "" else Color(Illustrated.INK, 0.85),
				&"",
				"ClueWitnessMeta_" + safe_cid,
				true
			)
		elif not can_corroborate and not is_found and not is_debunked and not corr_certain:
			var unavail_msg: String = _clue_unavailable_text(unavail_code, reg_s, quoted_lt)
			_UI.wlbl(
				rcol,
				unavail_msg,
				11,
				DANGER_MID_INK,
				&"",
				"ClueUnavailableReason_" + safe_cid,
				true
			)

		var btn_row := _UI.hflow(rcol, 5, 3, "ClueActionsRow")
		var active_contact: Dictionary = {"id": contact_id}
		var corr_btn := _UI.btn(
			btn_row,
			_tf("ui.places.corroborate_clue", "Corroborate Clue"),
			func(): clue_corroborate_requested.emit(cid, str(active_contact.get("id", ""))),
			"CorroborateClueBtn_" + safe_cid,
			&"",
			Vector2.ZERO,
			null
		)
		corr_btn.disabled = not can_corroborate
		_style_compact_wood_btn(corr_btn, true)

		var sync_witness_ui := func(ct: Dictionary) -> void:
			var ct_id: String = str(ct.get("id", ""))
			active_contact["id"] = ct_id
			var ct_name: String = str(ct.get("name", ""))
			var ct_lt: int = int(ct.get("quoted_cost_lt", cl.get("quoted_cost_lt", 5)))
			var ct_seasons: float = float(ct.get("season_cost", cl.get("season_cost", 0.15)))
			var ct_acc: float = float(ct.get("accuracy_pct", cl.get("accuracy_pct", 0.0)))
			var ct_att: int = int(ct.get("attitude", 0))
			var ct_free: bool = bool(ct.get("favor_free", ct_lt <= 0))
			var ct_cert_r: String = str(ct.get("certainty_reason", cl.get("certainty_reason", "")))
			var ct_cert_tie: bool = bool(ct.get("is_certain_tie", false))
			var ct_cert_txt: String = _certainty_indicator_text(ct_cert_r, ct_cert_tie)
			var cost_disp: String = (
				_t_or("ui.places.cost_free", "Free", "Miễn phí")
				if ct_free
				else HudReadouts.stones_text(float(ct_lt))
			)
			if meta_lbl != null and is_instance_valid(meta_lbl) and ct_id != "":
				var mline: String = _t_or(
					"ui.places.clue_witness_quote_line",
					"Witness: {name} (Attitude {att}) · {cost} · {seasons} season · {acc}% accuracy",
					"Nhân chứng: {name} (Thiện cảm {att}) · {cost} · {seasons} mùa · chính xác {acc}%",
					{
						"name": ct_name,
						"att": "%+d" % ct_att,
						"cost": cost_disp,
						"seasons": _fmt_dec(ct_seasons, 2),
						"acc": "%.0f" % ct_acc,
					}
				)
				if ct_cert_txt != "":
					mline += " · " + ct_cert_txt
				meta_lbl.text = mline
				meta_lbl.add_theme_color_override(
					&"font_color",
					RosewoodTheme.semantic_good_paper() if ct_cert_txt != "" else Color(Illustrated.INK, 0.85)
				)
			var c_tip: String = ""
			if not can_corroborate or ct_id == "":
				c_tip = (
					_t("ui.map.locked_while_an_event_waits_look_only")
					if _here_locked
					else _clue_unavailable_text(unavail_code, reg_s, ct_lt)
				)
				corr_btn.text = _tf("ui.places.corroborate_clue", "Corroborate Clue")
			else:
				c_tip = _t_or(
					"ui.places.clue_corroborate_quote_tip",
					"Ask {name} (Attitude {att}) to corroborate ({cost}, {seasons} season, {acc}% accuracy){cert}.",
					"Hỏi {name} (Thiện cảm {att}) kiểm chứng ({cost}, {seasons} mùa, chính xác {acc}%){cert}.",
					{
						"name": ct_name,
						"att": "%+d" % ct_att,
						"cost": cost_disp,
						"seasons": _fmt_dec(ct_seasons, 2),
						"acc": "%.0f" % ct_acc,
						"cert": (" — " + ct_cert_txt) if ct_cert_txt != "" else "",
					}
				)
				corr_btn.text = _t_or(
					"ui.places.corroborate_clue_short",
					"Corroborate ({cost} · {acc}%)",
					"Kiểm chứng ({cost} · {acc}%)",
					{
						"cost": _t_or("ui.places.cost_free", "Free", "Miễn phí") if ct_free else HudReadouts.stones_text(float(ct_lt)),
						"acc": "%.0f" % ct_acc,
					}
				)
			TooltipLayer.set_tip(
				corr_btn,
				{"title": _tf("ui.places.corroborate_clue", "Corroborate Clue"), "summary": c_tip}
			)

		sync_witness_ui.call(contact)
		if w_pick != null:
			w_pick.item_selected.connect(
				func(idx: int):
					var picked_id: String = str(w_pick.get_item_metadata(idx))
					_selected_clue_contact[cid] = picked_id
					for raw_q in elig_quotes:
						if raw_q is Dictionary and str((raw_q as Dictionary).get("id", "")) == picked_id:
							sync_witness_ui.call(raw_q as Dictionary)
							return
			)
		var disc_btn := _UI.btn(
			btn_row,
			_tf("ui.places.discard_clue", "Discard Clue"),
			func(): clue_discard_requested.emit(cid),
			"DiscardClueBtn_" + safe_cid,
			&"",
			Vector2.ZERO,
			{
				"title": _tf("ui.places.discard_clue", "Discard Clue"),
				"summary": _tf("ui.places.discard_clue_tip", "Strike this lead from your journal (0 seasons)."),
			}
		)
		disc_btn.disabled = _here_locked
		_style_compact_wood_btn(disc_btn, true)


func _rebuild_set_rumor_ui() -> void:
	_clear_children(_set_rumor_box)
	if _held_sets.is_empty():
		return
	var c: bool = _effective_compact()
	_UI.lbl(
		_set_rumor_box,
		_t_or("ui.places.set_rumor_heading", "Set Rumor Tracking", "Truy Tung Bộ Pháp Bảo"),
		12,
		Illustrated.GILT,
		false,
		&"RowLabel",
		"SetRumorHeading"
	)
	for raw_st in _held_sets:
		if not (raw_st is Dictionary):
			continue
		var st: Dictionary = raw_st as Dictionary
		var sid: String = str(st.get("set_id", "")).strip_edges()
		if sid == "":
			continue
		var sname: String = str(st.get("set_name", sid))
		var held_n: int = Array(st.get("held_pieces", [])).size()
		var total_n: int = maxi(held_n, int(st.get("total_pieces", held_n + Array(st.get("missing_pieces", [])).size())))
		var cost_lt: int = maxi(0, int(st.get("inquire_cost_lt", 5)))
		var season_c: float = maxf(0.0, float(st.get("inquire_season_cost", 0.15)))
		var affordable: bool = bool(st.get("affordable", true))
		var miss_names: Array = Array(st.get("missing_piece_names", st.get("missing_pieces", [])))
		var miss_preview: String = ", ".join(miss_names.slice(0, 2).map(func(x): return str(x)))

		var row_p := _UI.panel(
			_set_rumor_box,
			_UI.sb(ROW_BG, Color(Illustrated.BRASS_DIM, 0.65), 1, 3, 5.0, 3.0),
			"SetRumorRow_" + sid
		)
		var rcol := _UI.vbox(row_p, 2, "", true)
		var top_r := _UI.hbox(rcol, 6, "", true)
		var lbl_txt: String = "%s (%d/%d)" % [sname, held_n, total_n]
		_UI.wlbl(top_r, lbl_txt, 11 if c else 12, Illustrated.INK, &"RowLabel", "SetRumorName_" + sid, true)
		var season_disp: String = _fmt_dec(season_c, 2)
		var btn_txt: String = _t_or(
			"ui.places.track_set_rumor_btn",
			"Inquire ({lt} Spirit Stones · {seasons} season)",
			"Hỏi tin ({lt} Linh thạch · {seasons} mùa)",
			{"lt": cost_lt, "seasons": season_disp}
		)
		var tip_sum: String = (
			_t_or(
				"ui.places.track_set_rumor_tip",
				"Spend {lt} Spirit Stones and {seasons} season to gather a regional or venue rumour lead for a missing piece of {name}.",
				"Chi {lt} Linh thạch và {seasons} mùa để hỏi manh mối về mảnh còn thiếu của bộ {name}.",
				{"lt": cost_lt, "seasons": season_disp, "name": sname}
			)
			if affordable
			else _t_or(
				"ui.places.track_set_rumor_unaffordable",
				"Need {lt} Spirit Stones to inquire about rumours for {name}.",
				"Cần {lt} Linh thạch để hỏi tin đồn về bộ {name}.",
				{"lt": cost_lt, "name": sname}
			)
		)
		var inq_btn := _UI.btn(
			top_r,
			btn_txt,
			func():
				set_rumor_requested.emit(sid)
				session_action_requested.emit("track_set_rumor", [sid]),
			"TrackSetRumorBtn_" + sid,
			&"",
			Vector2.ZERO,
			{"title": sname, "fact": "%d/%d" % [held_n, total_n], "summary": tip_sum},
			_here_locked or not affordable
		)
		inq_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
		_style_compact_wood_btn(inq_btn, true)
		if miss_preview != "":
			_UI.wlbl(
				rcol,
				_t_or("ui.places.set_rumor_missing", "Seeking: {p0}", "Đang tìm: {p0}", {"p0": miss_preview}),
				10 if c else 11,
				Color(Illustrated.INK, 0.78),
				&"",
				"SetRumorMissing_" + sid,
				true
			)


## Refreshes panel chrome, filter chips, footer buttons, and active rows in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	_title.text = _t("ui.outliner.places")
	_UI.ctl(_close, {"a11y": _t("ui.focus.close"), "tip": _t("ui.focus.close_esc")})
	_pager_prev.text = _t_or("ui.common.prev", "Prev", "Trước")
	_pager_next.text = _t_or("ui.common.next", "Next", "Tiếp")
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
	TooltipLayer.set_tip(
		_search_wilds,
		{"title": _t("ui.places.search_wilds_btn"), "summary": _t("ui.places.search_wilds_tip")}
	)
	_details.text = _t("ui.places.details_enter")
	_open_market.text = _t("ui.places.open_market")
	_posture_lbl.text = _tf("ui.places.travel_posture_label", "Route posture:")
	_posture_fastest.text = _tf("ui.places.posture_fastest", "Fastest")
	_posture_safest.text = _tf("ui.places.posture_safest", "Safest Roads")
	if _has_structured_clues:
		_rebuild_clue_entries_ui()
		_sync_search_wilds_hint()
	if not _held_sets.is_empty():
		_rebuild_set_rumor_ui()
	if _here_name != "" or not _here_actions.is_empty() or not _clue_lines.is_empty() or not _clue_entries.is_empty() or not _held_sets.is_empty():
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
			var line2_ctl: Control = entry.get("line2") as Control
			if line2_ctl != null:
				line2_ctl.visible = bool(entry.get("has_line2_badges", false)) or sub_bb != ""
		var card: Control = entry.card
		_UI.ctl(card, {"a11y": _row_accessibility_name(r), "tip": _row_tooltip(r)})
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


## Selects the row of [param place_id] (keyboard, tests, the demo), navigating to its page if matched,
## and emits [signal place_selected].
func select_place(place_id: String) -> void:
	if not _ensure_page_for(place_id):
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
	_page = 0
	_sync_filter_chips()
	_fill(true)


## Returns the current 0-based page index for the places list.
func active_page() -> int:
	return _page


## Returns the total page count for the current filtered places list.
func total_pages() -> int:
	return _total_pages


## Navigates to 0-based page [param next_page] and rebuilds visible rows.
func set_page(next_page: int) -> void:
	var clamped: int = clampi(next_page, 0, maxi(0, _total_pages - 1))
	if clamped == _page:
		return
	_page = clamped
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
	_page = 0
	_sync_sort_option()
	if not _rows.is_empty():
		_fill(true)


## Returns the visible place ids in display order.
func visible_place_ids() -> Array:
	return _shown.duplicate()


func _ensure_page_for(place_id: String) -> bool:
	if _row_nodes.has(place_id):
		return true
	var idx: int = _matched_ids.find(place_id)
	if idx < 0:
		return false
	var target_page: int = idx / PAGE_SIZE
	if target_page != _page:
		_page = target_page
		_fill(true)
	return _row_nodes.has(place_id)


## Returns the row card control for [param place_id] (navigating to its page if matched on another page),
## or null when filtered out or unknown.
func row_of(place_id: String) -> Control:
	if not _ensure_page_for(place_id):
		return null
	return _row_nodes[place_id].card


## Returns the Great Project jump Button inside [param place_id]'s row (navigating to its page if matched),
## or null when that place is filtered out or has no Great Project.
func gp_jump_button(place_id: String) -> Button:
	if not _ensure_page_for(place_id):
		return null
	return (_row_nodes[place_id] as Dictionary).get("gp_btn", null) as Button


## Closes the panel and returns focus to its opener.
func close_panel() -> void:
	_distance_resort_queued = false
	_sync_tooltip_avoid_rect(false)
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
	if _header_icon != null:
		_header_icon.custom_minimum_size = Vector2(22, 22) if c else Vector2(26, 26)
	_close.custom_minimum_size = Vector2(26, 26) if c else Vector2(30, 30)
	_sort_lbl.visible = not c
	_sort_option.custom_minimum_size = Vector2(104, 26) if c else Vector2(124, 28)
	_UI.style_sort_option(_sort_option, c, 12 if c else 13)
	_style_filter_chips()
	_style_footer_buttons()
	_style_compact_wood_btn(_pager_prev, c)
	_style_compact_wood_btn(_pager_next, c)
	for ch in _actions.get_children():
		if ch is Button:
			var b := ch as Button
			_style_compact_wood_btn(b, c)
			b.add_theme_constant_override(&"icon_max_width", 15 if c else 17)
			b.add_theme_constant_override(&"h_separation", 4 if c else 5)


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
	_page = 0
	_sync_filter_chips()
	_fill(true)


func _sync_filter_chips() -> void:
	if _filter_strip != null:
		_UI.set_tab_strip_active(_filter_strip, _active_filter)


func _style_filter_chips() -> void:
	var c: bool = _effective_compact()
	if _filter_strip != null:
		_filter_strip.set_meta(&"tab_compact", c)
		_filter_strip.add_theme_constant_override(&"h_separation", 4 if c else 6)
		_filter_strip.add_theme_constant_override(&"v_separation", 4)
	var fs: int = 12 if c else 13
	var min_h: float = 26.0 if c else 30.0
	for k in _chip_buttons:
		var b: Button = _chip_buttons[k] as Button
		if b == null:
			continue
		b.custom_minimum_size = Vector2(0.0, min_h)
		b.add_theme_font_size_override(&"font_size", fs)
		_UI.style_active_tab(b, str(k) == _active_filter, c)


func _style_footer_buttons() -> void:
	var c: bool = _effective_compact()
	_footer_actions.add_theme_constant_override(&"h_separation", 5 if c else 8)
	_footer_actions.add_theme_constant_override(&"v_separation", 4)
	var icon_px: int = 14 if c else 16
	var sep_px: int = 4 if c else 5
	_style_compact_commit_btn(_travel, c)
	_travel.add_theme_constant_override(&"icon_max_width", icon_px)
	_travel.add_theme_constant_override(&"h_separation", sep_px)
	for b in [_teleport, _blink, _details, _open_market]:
		_style_compact_wood_btn(b, c)
		b.add_theme_constant_override(&"icon_max_width", icon_px)
		b.add_theme_constant_override(&"h_separation", sep_px)


static func _style_compact_wood_btn(b: Button, is_compact: bool) -> void:
	var pad_x: float = 7.0 if is_compact else 9.0
	var pad_y: float = 4.0 if is_compact else 5.0
	var fs: int = 12 if is_compact else 13
	var norm := _UI.sb(_UI.ROSEWOOD_BG, Illustrated.BRASS_DIM, 1, 3, pad_x, pad_y)
	var hov := _UI.sb_dup(norm, Color("#3B251A"), Illustrated.BRASS)
	var prs := _UI.sb_dup(norm, Color("#1E120C"), Illustrated.BRASS)
	var dis := _UI.sb(RosewoodTheme.DISABLED_PAPER_BG, Color(RosewoodTheme.SEPIA_LINE, 0.55), 1, 3, pad_x, pad_y)
	_UI.apply_btn_styles(
		b,
		norm,
		hov,
		prs,
		dis,
		true,
		{
			"c": Illustrated.BONE,
			"h": Color("#FFF3D4"),
			"f": Illustrated.BONE,
			"p": Illustrated.BRASS,
			"hp": Illustrated.BRASS,
			"d": RosewoodTheme.DISABLED_PAPER_INK,
		},
		fs
	)


static func _style_compact_commit_btn(b: Button, is_compact: bool) -> void:
	var pad_x: float = 7.0 if is_compact else 10.0
	var pad_y: float = 4.0 if is_compact else 5.0
	var fs: int = 12 if is_compact else 13
	var norm := _UI.sb(Illustrated.CINNABAR, Illustrated.BRASS, 1, 3, pad_x, pad_y)
	var hov := _UI.sb_dup(norm, Illustrated.CINNABAR.lightened(0.10), Color("#E8C166"))
	var prs := _UI.sb_dup(norm, Illustrated.CINNABAR.darkened(0.16), Illustrated.BRASS)
	var dis := _UI.sb(RosewoodTheme.DISABLED_PAPER_BG, Color(RosewoodTheme.SEPIA_LINE, 0.55), 1, 3, pad_x, pad_y)
	_UI.apply_btn_styles(
		b,
		norm,
		hov,
		prs,
		dis,
		true,
		{
			"c": Color("#FFF4D8"),
			"h": Color("#FFF9E8"),
			"f": Color("#FFF4D8"),
			"p": Illustrated.BRASS,
			"hp": Illustrated.BRASS,
			"d": RosewoodTheme.DISABLED_PAPER_INK,
		},
		fs
	)


func _fill(reset_scroll: bool = false) -> void:
	var q: String = _fold_text(_search.text.strip_edges())
	_clear_children(_list_box)
	_matched_ids = []
	_shown = []
	_row_nodes.clear()
	var has_here_region: bool = false
	var here_region: String = ""
	for r in _rows:
		if not r.has("_reg_fold"):
			r["_reg_fold"] = _fold_text(str(r.get("region", "")))
		if not r.has("_name_fold"):
			r["_name_fold"] = _fold_text(str(r.get("name", "")))
		if not has_here_region and bool(r.get("here", false)):
			has_here_region = true
			here_region = str(r.get("region", ""))
	var sorted: Array = _rows.duplicate()
	var mode: String = _sort_mode
	sorted.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var na: String = str(a.get("name", ""))
			var nb: String = str(b.get("name", ""))
			var nfa: String = str(a.get("_name_fold", ""))
			var nfb: String = str(b.get("_name_fold", ""))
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
						var rfa: String = str(a.get("_reg_fold", ""))
						var rfb: String = str(b.get("_reg_fold", ""))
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
		_matched_ids.append(str(r.id))
	if _rows.is_empty():
		_count.text = ""
	elif matched.size() == _rows.size():
		_count.text = _t("ui.places.places", {"p0": matched.size()})
	else:
		_count.text = _t("ui.places.label", {"p0": matched.size(), "p1": _rows.size()})
	_count_pill.visible = _count.text != ""
	if matched.is_empty():
		_total_pages = 1
		_page = 0
		_pager_row.visible = false
		var empty_lbl: Label = _UI.wlbl(
			_list_box,
			_t("ui.places.no_places_match_this_filter"),
			0,
			Color(Illustrated.INK, 0.78),
			&"RowLabel",
			"EmptyLabel"
		)
		_UI.apply_surface_ink(empty_lbl, &"paper", false)
		empty_lbl.theme_type_variation = &"RowLabel"
		empty_lbl.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.78))
		_UI.ctl(empty_lbl, {"halign": HORIZONTAL_ALIGNMENT_CENTER, "min": Vector2(0, 48), "valign": VERTICAL_ALIGNMENT_CENTER})
		_selected_id = ""
		_travel.disabled = true
		_details.disabled = true
		_open_market.disabled = true
		_route.text = ""
		_route_box.visible = false
		if reset_scroll:
			_reset_scroll_top()
		_UI.sync_scroll_fade(_scroll)
		return
	var matched_n: int = matched.size()
	_total_pages = maxi(1, int(ceili(float(matched_n) / float(PAGE_SIZE))))
	_page = clampi(_page, 0, _total_pages - 1)
	var page_start: int = _page * PAGE_SIZE
	var page_end: int = mini(matched_n, page_start + PAGE_SIZE)
	var page_rows: Array = matched.slice(page_start, page_end) if matched_n > PAGE_SIZE else matched
	_pager_row.visible = matched_n > PAGE_SIZE
	if _pager_row.visible:
		_pager_prev.disabled = _page <= 0
		_pager_next.disabled = _page >= _total_pages - 1
		_pager_lbl.text = _t_or(
			"ui.common.pager_showing",
			"Page {page} / {pages} — showing {start}–{end} of {total}",
			"Trang {page} / {pages} — hiển thị {start}–{end} / {total}",
			{
				"page": _page + 1,
				"pages": _total_pages,
				"start": page_start + 1,
				"end": page_end,
				"total": matched_n,
			}
		)
	var group_by_region: bool = _sort_mode == "default"
	var region_counts: Dictionary = {}
	if group_by_region:
		for r in matched:
			var reg: String = str(r.get("region", ""))
			region_counts[reg] = int(region_counts.get(reg, 0)) + 1
	var current_region: String = "~"
	var region_idx: int = 0
	var here_visible_id: String = ""
	for r in page_rows:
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
	_UI.sync_scroll_fade(_scroll)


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
	var reg_lbl: Label = _UI.lbl(
		row,
		region if region != "" else _t("ui.places.uncharted"),
		13 if c else 14,
		Illustrated.INK,
		false,
		&"RowLabel",
		"RegionTitle",
		true
	)
	_UI.apply_surface_ink(reg_lbl, &"paper", false)
	reg_lbl.theme_type_variation = &"RowLabel"
	reg_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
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

	# Line 1: Place title (bold ink, expanding) + right-aligned Qi & Danger tags (Here pill sits on Line 2 so Row 1 never clips).
	var line1 := _UI.hbox(col, 4 if c else 6, "Line1", true)
	line1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := _UI.lbl(
		line1, str(r.get("name", pid)), 14 if c else 15, Illustrated.INK, false, &"RowLabel", "PlaceName", true
	)
	_UI.apply_surface_ink(title, &"paper", false)
	title.theme_type_variation = &"RowLabel"
	title.add_theme_color_override(&"font_color", Illustrated.INK)
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_UI.ctl(title, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var tags := _UI.hbox(line1, 4, "StatTags")
	_UI.ctl(tags, {"sfh": Control.SIZE_SHRINK_END, "sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var qi_text: String = _t("ui.places.qi", {"p0": "%.2f" % (float(r.get("match", 0.0)))})
	tags.add_child(_make_rtxt_pill("QiTag", "cult", qi_text, QI_PILL_BG, Color(QI_PILL_INK, 0.45), QI_PILL_INK, c))
	var danger: int = int(r.get("danger", 0))
	var d_bg: Color = DANGER_HIGH_BG if danger >= 4 else (DANGER_MID_BG if danger >= 2 else DANGER_LOW_BG)
	var d_ink: Color = DANGER_HIGH_INK if danger >= 4 else (DANGER_MID_INK if danger >= 2 else Illustrated.INK)
	var d_sym: String = "badge_combat_jian" if danger >= 4 else ("rating" if danger >= 2 else "building:warding_wall")
	tags.add_child(
		_make_rtxt_pill("DangerTag", d_sym, _t("ui.places.danger", {"p0": danger}), d_bg, Color(d_ink, 0.45), d_ink, c)
	)

	# Line 2: Compact Kind, Here & Black Market pills + unified inline icon subtitle (faction, travel time, fee, people, actions).
	var kind_label: String = _human_kind(str(r.get("kind", "")))
	var bm_resolved: Dictionary = _resolve_row_black_market(r)
	var has_bm: bool = str(bm_resolved.get("name", "")) != ""
	var has_line2_badges: bool = is_here or kind_label != "" or has_bm
	var sub_bb: String = _row_sub_bbcode(r)
	var line2 := _UI.hbox(col, 4 if c else 5, "Line2", true)
	line2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line2.visible = has_line2_badges or sub_bb != ""
	if kind_label != "":
		var kind_pill: PanelContainer = _make_pill(
			"KindPill",
			kind_label,
			Illustrated.PAPER_TILE,
			Color(Illustrated.SEPIA, 0.72),
			Color(Illustrated.INK, 0.88),
			c
		)
		kind_pill.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		line2.add_child(kind_pill)
	if is_here:
		var here_pill: PanelContainer = _make_pill(
			"HerePill", _t("ui.places.here"), Illustrated.CINNABAR, Illustrated.BRASS, Illustrated.BONE, c
		)
		here_pill.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		line2.add_child(here_pill)
	if has_bm:
		var bm_pill: PanelContainer = _make_pill(
			"BlackMarketPill",
			_t("ui.places.black_market_badge"),
			Color("#2A1A12"),
			Illustrated.BRASS,
			Illustrated.BONE,
			c
		)
		bm_pill.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		line2.add_child(bm_pill)
	var sub_rich: RichTextLabel = _UI.rtxt(
		line2, sub_bb, 12 if c else 13, Color(Illustrated.INK, 0.82), true, "PlaceSubRich", true
	)
	sub_rich.size_flags_vertical = Control.SIZE_SHRINK_CENTER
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
		var gp_row := _UI.hbox(col, 5, "GpSummaryRow", true)
		var gp_ic_tex: Texture2D = UiSymbols.tex(_gp_icon_id(str(gp.get("kind", ""))))
		if gp_ic_tex != null:
			var gp_ic: TextureRect = _UI.tex_rect(
				gp_row, gp_ic_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "GpSummaryIcon"
			)
			gp_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			gp_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var gp_lbl := _UI.wlbl(
			gp_row, _gp_summary_text(gp), 12 if c else 13, Illustrated.INK, &"", "GpSummaryLabel", true
		)
		_UI.apply_surface_ink(gp_lbl, &"paper", false)
		gp_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		gp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var jump_txt: String = (
			_t("ui.hud.gp.jump_abode") if str(gp.get("holder_kind", "")) == "player" else _t("ui.hud.gp.jump_works")
		)
		var gp_lore: String = _gp_display_lore(gp)
		var gp_tip_summary: String = ("%s\n%s" % [gp_lore, jump_txt]) if gp_lore != "" else jump_txt
		gp_btn = _UI.btn(
			gp_row,
			jump_txt,
			func(): great_project_requested.emit(pid, gp.duplicate(true)),
			"GpJumpButton_" + pid,
			&"",
			Vector2.ZERO,
			{"id": "places_gp_jump:" + pid, "title": _gp_summary_text(gp), "summary": gp_tip_summary},
			false,
			11 if c else 12
		)
		_style_compact_wood_btn(gp_btn, true)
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
		"line2": line2,
		"has_line2_badges": has_line2_badges,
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
	frame.custom_minimum_size = Vector2(44, 32)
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
			Vector2(42, 30) if is_painting else Vector2(24, 24),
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
	var pid: String = str(r.get("id", "")).strip_edges()
	if pid != "":
		var pid_path: String = "res://assets/art/places/%s.webp" % pid
		if ResourceLoader.exists(pid_path):
			var pid_tex: Texture2D = Illustrated.tex(pid_path)
			if pid_tex != null:
				return {"tex": pid_tex, "is_painting": true}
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


static func _resolve_place_vista_path(r: Dictionary) -> String:
	var paint_v: Variant = r.get("painting", null)
	if paint_v is String:
		var ps: String = str(paint_v).strip_edges()
		if ps != "" and ResourceLoader.exists(ps):
			return ps
	elif paint_v is Texture2D:
		var rp: String = (paint_v as Texture2D).resource_path.strip_edges()
		if rp != "" and ResourceLoader.exists(rp):
			return rp
	if r.has("continent_id"):
		var cid: int = int(r.get("continent_id", -1))
		if cid >= 0:
			var cid_path: String = "res://assets/art/places/%d.webp" % cid
			if ResourceLoader.exists(cid_path):
				return cid_path
	var pid: String = str(r.get("id", "")).strip_edges()
	if pid != "":
		var pid_path: String = "res://assets/art/places/%s.webp" % pid
		if ResourceLoader.exists(pid_path):
			return pid_path
	var kind_s: String = str(r.get("kind", "")).strip_edges().to_lower()
	if kind_s != "":
		var sym_path: String = "res://assets/map/symbols/%s.png" % kind_s
		if ResourceLoader.exists(sym_path):
			return sym_path
		var pk_path: String = UiSymbols.path("place_kind:" + kind_s)
		if pk_path != "":
			return pk_path
	return UiSymbols.path("win_places")


static func _gp_icon_id(gp_kind: String) -> String:
	var k: String = gp_kind.strip_edges().to_lower()
	if k != "" and GP_BUILDING_ICON.has(k):
		var mapped: String = str(GP_BUILDING_ICON[k])
		if UiSymbols.path(mapped) != "":
			return mapped
	if k != "" and UiSymbols.path("gp:" + k) != "":
		return "gp:" + k
	return "prov_dev"


static func _roman_stage(stage: int) -> String:
	if stage <= 0:
		return ""
	if stage < ROMAN_STAGES.size():
		return str(ROMAN_STAGES[stage])
	return str(stage)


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
	var is_here: bool = bool(r.get("here", false))
	var pid: String = str(r.get("id", ""))
	var cmp: Dictionary = Dictionary(_route_comparisons.get(pid, {}))
	_route.text = route
	_posture_row.visible = (not is_here) and (route != "" or not cmp.is_empty())
	_sync_posture_buttons()
	if (not is_here) and not cmp.is_empty():
		var f_d: Dictionary = Dictionary(cmp.get("fastest", {}))
		var s_d: Dictionary = Dictionary(cmp.get("safest", {}))
		var parts: PackedStringArray = PackedStringArray()
		if bool(f_d.get("ok", false)):
			var fs: float = float(f_d.get("seasons", 0.0))
			var fr: int = roundi(clampf(float(f_d.get("encounter_chance", f_d.get("journey_risk", 0.0))) * 100.0, 0.0, 100.0))
			var f_lbl: String = _tf(
				"ui.places.posture_compare_fastest",
				"Fastest: {seasons}s · {risk}% ambush risk",
				{"seasons": "%.1f" % fs, "risk": fr}
			)
			parts.append(("[%s]" % f_lbl) if not _travel_safe_roads else f_lbl)
		if bool(s_d.get("ok", false)):
			var ss: float = float(s_d.get("seasons", 0.0))
			var sr: int = roundi(clampf(float(s_d.get("encounter_chance", s_d.get("journey_risk", 0.0))) * 100.0, 0.0, 100.0))
			var s_lbl: String = _tf(
				"ui.places.posture_compare_safest",
				"Safest Roads: {seasons}s · {risk}% ambush risk",
				{"seasons": "%.1f" % ss, "risk": sr}
			)
			parts.append(("[%s]" % s_lbl) if _travel_safe_roads else s_lbl)
		_route_compare_lbl.text = "  |  ".join(parts)
		_route_compare_lbl.visible = not parts.is_empty()
	else:
		_route_compare_lbl.text = ""
		_route_compare_lbl.visible = false
	_route_box.visible = route != "" or _route_compare_lbl.visible


func _route_summary_text(r: Dictionary) -> String:
	if bool(r.get("here", false)):
		return _t("ui.abode.you_are_here")
	if not bool(r.get("seasons_known", false)):
		return ""
	var s: float = float(r.get("seasons", -1.0))
	if s < 0.0:
		return _t("ui.places.no_route_you_know_of")
	var dr: Dictionary = _resolve_row_direct_route(r)
	var dr_nm: String = str(dr.get("name", "")).strip_edges()
	var dur_s: String = _format_route_duration(r)
	var text: String = (
		"%s, %s %d"
		% [_t("ui.places.route_via", {"p0": dur_s, "p1": dr_nm}), _t("ui.places.danger_2"), int(r.get("danger", 0))]
		if dr_nm != ""
		else _t("ui.places.route") + " %s, %s %d" % [dur_s, _t("ui.places.danger_2"), int(r.get("danger", 0))]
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
			parts.append(_inline_sym_segment("building:road", _format_route_duration(r)))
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
			out.append({"label": e_lbl, "sym": "badge_star_dao"})
	return out


func _row_markers(r: Dictionary, has_people_count: bool) -> PackedStringArray:
	var out: PackedStringArray = []
	for m in _row_marker_entries(r, has_people_count):
		out.append(str((m as Dictionary).get("label", "")))
	return out


func _row_tooltip(r: Dictionary) -> Dictionary:
	var lines: Array = []
	var region_s: String = str(r.get("region", "")).strip_edges()
	if region_s != "":
		lines.append(_t("ui.places.region", {"p0": region_s}))
	var kind_s: String = _human_kind(str(r.get("kind", "")))
	if kind_s != "":
		lines.append(_t("ui.places.kind", {"p0": kind_s}))
	var danger_i: int = int(r.get("danger", 0))
	var match_v: float = float(r.get("match", 0.0))
	lines.append(_t("ui.places.danger_qi", {"p0": danger_i, "p1": "%.2f" % match_v}))
	var holder_s: String = str(r.get("holder", "")).strip_edges()
	if holder_s != "":
		lines.append(_t("ui.places.held_by_2", {"p0": holder_s}))
	var is_here: bool = bool(r.get("here", false))
	var route_footer_s: String = ""
	if is_here:
		route_footer_s = _t("ui.abode.you_are_here")
		lines.append(route_footer_s)
	elif bool(r.get("seasons_known", false)):
		var s: float = float(r.get("seasons", -1.0))
		var dr_tip: Dictionary = _resolve_row_direct_route(r)
		var dr_tip_nm: String = str(dr_tip.get("name", "")).strip_edges()
		if s >= 0.0 and dr_tip_nm != "":
			route_footer_s = _t("ui.places.route_via", {"p0": _format_route_duration(r), "p1": dr_tip_nm})
		else:
			route_footer_s = _t("ui.places.route_2", {"p0": _t("ui.places.no_route") if s < 0.0 else _format_route_duration(r)})
		lines.append(route_footer_s)
	var people: int = int(r.get("people", -1))
	if people >= 0:
		lines.append(_t("ui.places.known_people", {"p0": people}))
	var marker_entries: Array = _row_marker_entries(r, false)
	var markers: PackedStringArray = PackedStringArray()
	for m in marker_entries:
		markers.append(str((m as Dictionary).get("label", "")))
	if not markers.is_empty():
		lines.append(_t("ui.places.available", {"p0": ", ".join(markers)}))
	var gp_dict: Dictionary = {}
	var has_extra_lore: bool = false
	var lore_prov: String = ""
	var lore_short: String = ""
	var gp_v: Variant = r.get("great_project", null)
	if gp_v is Dictionary and str((gp_v as Dictionary).get("kind", "")) != "":
		gp_dict = gp_v as Dictionary
		lines.append(_gp_summary_text(gp_dict))
		var gp_lore: String = _gp_display_lore(gp_dict)
		if gp_lore != "":
			lines.append(gp_lore)
			has_extra_lore = true
			lore_prov = _gp_display_name(gp_dict)
			lore_short = _first_sentence(gp_lore)
	var bm_tip: Dictionary = _resolve_row_black_market(r)
	var bm_tip_nm: String = str(bm_tip.get("name", "")).strip_edges()
	if bm_tip_nm != "":
		lines.append(_t("ui.places.black_market_tip", {"p0": bm_tip_nm}))
		var bm_tip_lr: String = str(bm_tip.get("lore", "")).strip_edges()
		if bm_tip_lr != "":
			lines.append(bm_tip_lr)
			has_extra_lore = true
			if lore_short == "":
				lore_prov = bm_tip_nm
				lore_short = _first_sentence(bm_tip_lr)
	var compact_feats: PackedStringArray = PackedStringArray()
	var feat_list: Variant = r.get("features", null)
	if feat_list is Array:
		var row_cid: int = int(r.get("continent_id", -1))
		var row_pid: String = str(r.get("id", ""))
		for raw_ft in feat_list as Array:
			if not (raw_ft is Dictionary):
				continue
			var ft: Dictionary = _resolve_row_feature(raw_ft as Dictionary)
			var fnm: String = str(ft.get("name", "")).strip_edges()
			var fgl: String = str(ft.get("gloss", "")).strip_edges()
			var flr: String = str(ft.get("lore", "")).strip_edges()
			var is_place_specific: bool = _is_place_specific_feature(ft, row_cid, row_pid)
			if fnm != "":
				var feat_title: String = "%s (%s)" % [fnm, fgl] if (fgl != "" and fgl != fnm) else fnm
				lines.append(feat_title)
				if is_place_specific and flr != "":
					lines.append(flr)
					has_extra_lore = true
					# Place-specific spirit vein / landmark lore takes precedence in Band 4 lore inset.
					if lore_prov == "" or lore_prov == bm_tip_nm:
						lore_prov = feat_title
						lore_short = _first_sentence(flr)
				elif compact_feats.size() < 2:
					compact_feats.append(feat_title)
	var resolved_routes: Array = _resolve_row_named_routes(r)
	var route_chips: PackedStringArray = PackedStringArray()
	if not resolved_routes.is_empty():
		var direct_rt_id: String = str(_resolve_row_direct_route(r).get("id", "")).strip_edges()
		lines.append(_t("ui.places.named_routes_heading"))
		for rt_idx in resolved_routes.size():
			var rt_d: Dictionary = resolved_routes[rt_idx] as Dictionary
			var rnm: String = str(rt_d.get("name", "")).strip_edges()
			var rgl: String = str(rt_d.get("gloss", "")).strip_edges()
			var rlr: String = str(rt_d.get("lore", "")).strip_edges()
			if rnm != "":
				var rt_title: String = "%s (%s)" % [rnm, rgl] if (rgl != "" and rgl != rnm) else rnm
				lines.append(rt_title)
				route_chips.append(rt_title)
				if rlr != "":
					var is_direct_rt: bool = (
						direct_rt_id != "" and str(rt_d.get("id", "")).strip_edges() == direct_rt_id
					)
					if is_direct_rt or (direct_rt_id == "" and not has_extra_lore and rt_idx == 0):
						var rt_sent: String = _first_sentence(rlr)
						lines.append(rt_sent)
						if lore_short == "":
							lore_prov = rt_title
							lore_short = rt_sent
	var vista_path: String = _resolve_place_vista_path(r)
	var place_card: Dictionary = _build_place_tooltip_card(
		r,
		vista_path,
		region_s,
		kind_s,
		holder_s,
		danger_i,
		match_v,
		is_here,
		people,
		marker_entries,
		gp_dict,
		bm_tip_nm,
		route_chips,
		compact_feats,
		lore_prov,
		lore_short,
		route_footer_s
	)
	var tip: Dictionary = {
		"id": str(r.id),
		"title": str(r.get("name", r.id)),
		"lines": lines,
		"item_card": place_card,
	}
	if vista_path != "":
		tip["icon"] = vista_path
	return tip


func _build_place_tooltip_card(
	r: Dictionary,
	vista_path: String,
	region_s: String,
	kind_s: String,
	holder_s: String,
	danger_i: int,
	match_v: float,
	is_here: bool,
	people: int,
	marker_entries: Array,
	gp_dict: Dictionary,
	bm_tip_nm: String,
	route_chips: PackedStringArray,
	compact_feats: PackedStringArray,
	lore_prov: String,
	lore_short: String,
	route_footer_s: String
) -> Dictionary:
	# Band 1: 72 px painted place vista + bone title + region/holder subtitle in carved brass header.
	var sub_parts: PackedStringArray = PackedStringArray()
	if region_s != "":
		sub_parts.append(region_s)
	if holder_s != "":
		sub_parts.append(_t("ui.places.held_by", {"p0": holder_s}))
	var hdr: Dictionary = {
		"name": str(r.get("name", r.id)),
		"subtitle": " · ".join(sub_parts),
		"rarity": 0,
		"unique": false,
	}
	if vista_path != "":
		hdr["icon"] = vista_path

	# Band 2: Compact stat pill strip (Kind, Here, Black Market, Danger, Qi, Known People).
	var flags: Array = []
	if kind_s != "":
		flags.append({"label": kind_s, "tone": "role"})
	if is_here:
		flags.append({"label": _t("ui.places.here"), "tone": "equipped"})
	if bm_tip_nm != "":
		flags.append({"label": _t("ui.places.black_market_badge"), "tone": "unique"})
	var d_tone: String = "warn" if danger_i >= 4 else ("reserved" if danger_i >= 2 else "bound")
	flags.append({"label": _t("ui.places.danger", {"p0": danger_i}), "tone": d_tone})
	flags.append(
		{
			"label": _t("ui.places.qi", {"p0": "%.2f" % match_v}),
			"tone": "info" if match_v >= 1.0 else "bound",
		}
	)
	if people >= 0:
		flags.append(
			{
				"label": _t("ui.places.d_person" if people == 1 else "ui.places.d_people", {"p0": people}),
				"tone": "known",
			}
		)

	# Band 3: Facilities, Great Project / Wonders, Black Market, Named Routes & Regional Features with painted icons.
	var notes: Array = []
	if not marker_entries.is_empty():
		var fac_parts: PackedStringArray = PackedStringArray()
		for m in marker_entries:
			var md: Dictionary = m as Dictionary
			var sym_s: String = str(md.get("sym", ""))
			var lbl_s: String = str(md.get("label", ""))
			if lbl_s != "":
				fac_parts.append(("{sym:%s} %s" % [sym_s, lbl_s]) if sym_s != "" else lbl_s)
		if not fac_parts.is_empty():
			notes.append("  ·  ".join(fac_parts))
	if not gp_dict.is_empty():
		var gp_sym: String = _gp_icon_id(str(gp_dict.get("kind", "")))
		notes.append("{sym:%s} {b:%s}" % [gp_sym, _gp_card_summary_text(gp_dict)])
	if bm_tip_nm != "":
		notes.append("{sym:bubble_market} {gold:%s}" % bm_tip_nm)
	if not route_chips.is_empty():
		notes.append("{sym:building:road} {b:%s} %s" % [_t("ui.places.named_routes_heading"), " · ".join(route_chips)])
	if not compact_feats.is_empty():
		notes.append("{sym:badge_star_dao} %s" % " · ".join(compact_feats))

	# Band 4: Pinned route / teleport fee footer + trimmed 1-sentence provenance/lore inset.
	var fee_i: int = int(r.get("fee", -1))
	var footer_right: String = (
		"{sym:linh_thach} %d %s" % [fee_i, _t("ui.places.linh_thach")]
		if fee_i >= 0
		else ("{sym:cult} %s" % _t("ui.places.qi", {"p0": "%.2f" % match_v}))
	)
	var card: Dictionary = {
		"kind": "place",
		"header": hdr,
		"flags": flags,
		"notes": notes,
		"footer": {"left": route_footer_s, "right": footer_right},
	}
	if lore_prov != "":
		card["provenance"] = lore_prov
	if lore_short != "":
		card["lore"] = lore_short
	return card


func _gp_display_name(gp: Dictionary) -> String:
	var wid: Dictionary = _QueryGreatProjects.resolve_wonder_identity(null, gp, _loc())
	if bool(wid.get("has_custom_name", false)):
		var cname: String = str(wid.get("name", "")).strip_edges()
		if cname != "":
			return cname
	var kind: String = str(gp.get("kind", ""))
	var nkey: String = str(gp.get("name_key", ("gp.kind.%s.name" % kind) if kind != "" else ""))
	return _t(nkey) if nkey != "" else str(gp.get("name", kind))


func _gp_display_lore(gp: Dictionary) -> String:
	var wid: Dictionary = _QueryGreatProjects.resolve_wonder_identity(null, gp, _loc())
	if bool(wid.get("has_custom_lore", false)):
		return str(wid.get("lore", "")).strip_edges()
	return ""


func _gp_card_summary_text(gp: Dictionary) -> String:
	var proj_name: String = _gp_display_name(gp)
	var stg: int = int(gp.get("stage", 0))
	var max_s: int = maxi(1, int(gp.get("max_stages", 1)))
	var ref_i: int = int(gp.get("refinement", 0))
	var roman: String = _roman_stage(stg)
	var stage_s: String = ("%s (%d/%d)" % [roman, stg, max_s]) if roman != "" else ("%d/%d" % [stg, max_s])
	if ref_i > 0:
		stage_s += " +%d" % ref_i
	var parts: PackedStringArray = PackedStringArray([proj_name, stage_s])
	var ss: String = str(gp.get("standing_state", ""))
	if ss != "":
		parts.append(_t("gp.state." + ss))
	var wp: String = str(gp.get("work_phase", "idle"))
	if wp == "building":
		parts.append(
			_t("gp.work.building") + " " + _t("ui.hud.gp.building_short", {"seasons": maxi(1, int(gp.get("seasons_left", 1)))})
		)
	elif wp == "funding":
		parts.append(_t("gp.work.funding"))
	if bool(gp.get("is_patron", false)):
		parts.append(_t("ui.province.gp.patron.badge"))
	return " · ".join(parts)


func _resolve_row_black_market(r: Dictionary) -> Dictionary:
	var bm_d: Dictionary = Dictionary(r.get("black_market", {})) if r.get("black_market") is Dictionary else {}
	var bm_id: String = str(r.get("black_market_id", bm_d.get("id", ""))).strip_edges()
	var nm: String = str(r.get("black_market_name", bm_d.get("name", ""))).strip_edges()
	var lr: String = str(r.get("black_market_lore", bm_d.get("lore", ""))).strip_edges()
	var op: String = str(r.get("black_market_opening", bm_d.get("opening_condition", ""))).strip_edges()
	var l: Loc = _loc()
	if l != null and bm_id != "":
		var rec_key: String = "black_market." + bm_id
		var ov_nm: String = l.resolve_optional_data("economy", rec_key, "name")
		if ov_nm != "":
			nm = ov_nm
		var ov_lr: String = l.resolve_optional_data("economy", rec_key, "lore")
		if ov_lr != "":
			lr = ov_lr
		var ov_op: String = l.resolve_optional_data("economy", rec_key, "opening")
		if ov_op != "":
			op = ov_op
	return {"id": bm_id, "name": nm, "lore": lr, "opening": op}


func _resolve_row_feature(ft: Dictionary) -> Dictionary:
	var out: Dictionary = ft.duplicate(false)
	var fid: String = str(ft.get("id", "")).strip_edges()
	var l: Loc = _loc()
	if l != null and fid != "":
		var rec_key: String = "feature." + fid
		var ov_nm: String = l.resolve_optional_data("world_continent", rec_key, "name")
		if ov_nm != "":
			out["name"] = ov_nm
		var ov_gl: String = l.resolve_optional_data("world_continent", rec_key, "gloss")
		if ov_gl != "":
			out["gloss"] = ov_gl
		var ov_lr: String = l.resolve_optional_data("world_continent", rec_key, "lore")
		if ov_lr != "":
			out["lore"] = ov_lr
	return out


func _resolve_row_route(rt: Dictionary) -> Dictionary:
	var out: Dictionary = rt.duplicate(false)
	var rid: String = str(rt.get("id", "")).strip_edges()
	var l: Loc = _loc()
	if l != null and rid != "":
		var rec_key: String = "route." + rid
		var ov_nm: String = l.resolve_optional_data("world_continent", rec_key, "name")
		if ov_nm != "":
			out["name"] = ov_nm
		var ov_gl: String = l.resolve_optional_data("world_continent", rec_key, "gloss")
		if ov_gl != "":
			out["gloss"] = ov_gl
		var ov_lr: String = l.resolve_optional_data("world_continent", rec_key, "lore")
		if ov_lr != "":
			out["lore"] = ov_lr
	return out


func _resolve_row_direct_route(r: Dictionary) -> Dictionary:
	var dr_v: Variant = r.get("direct_route", null)
	if not (dr_v is Dictionary) or (dr_v as Dictionary).is_empty():
		return {}
	return _resolve_row_route(dr_v as Dictionary)


func _resolve_row_named_routes(r: Dictionary) -> Array:
	var out: Array = []
	var seen := {}
	var dr: Dictionary = _resolve_row_direct_route(r)
	var dr_id: String = str(dr.get("id", "")).strip_edges()
	var dr_nm: String = str(dr.get("name", "")).strip_edges()
	if dr_nm != "":
		if dr_id != "":
			seen[dr_id] = true
		out.append(dr)
	var nr_v: Variant = r.get("named_routes", null)
	if nr_v is Array:
		for raw_rt in nr_v as Array:
			if out.size() >= 2:
				break
			if not (raw_rt is Dictionary):
				continue
			var rt: Dictionary = _resolve_row_route(raw_rt as Dictionary)
			var rid: String = str(rt.get("id", "")).strip_edges()
			var rnm: String = str(rt.get("name", "")).strip_edges()
			if rnm == "" or (rid != "" and seen.has(rid)):
				continue
			if rid != "":
				seen[rid] = true
			out.append(rt)
	return out


func _resolve_row_all_named_routes(r: Dictionary) -> Array:
	var out: Array = []
	var seen := {}
	var dr: Dictionary = _resolve_row_direct_route(r)
	var dr_id: String = str(dr.get("id", "")).strip_edges()
	var dr_nm: String = str(dr.get("name", "")).strip_edges()
	if dr_nm != "":
		if dr_id != "":
			seen[dr_id] = true
		out.append(dr)
	var src_v: Variant = r.get("all_named_routes", null)
	if not (src_v is Array) or (src_v as Array).is_empty():
		src_v = r.get("named_routes", null)
	if src_v is Array:
		for raw_rt in src_v as Array:
			if not (raw_rt is Dictionary):
				continue
			var rt: Dictionary = _resolve_row_route(raw_rt as Dictionary)
			var rid: String = str(rt.get("id", "")).strip_edges()
			var rnm: String = str(rt.get("name", "")).strip_edges()
			if rnm == "" or (rid != "" and seen.has(rid)):
				continue
			if rid != "":
				seen[rid] = true
			out.append(rt)
	return out


static func _first_sentence(text: String) -> String:
	var s: String = text.strip_edges()
	if s == "":
		return ""
	var best: int = -1
	for sep in [". ", "! ", "? ", ".\n", "!\n", "?\n"]:
		var pos: int = s.find(sep)
		if pos >= 0 and (best < 0 or pos < best):
			best = pos
	return s.substr(0, best + 1).strip_edges() if best >= 0 else s


static func _is_place_specific_feature(ft: Dictionary, row_cid: int, row_pid: String) -> bool:
	var f_scope: String = str(ft.get("scope", "")).strip_edges().to_lower()
	if f_scope == "place":
		return true
	if f_scope == "region":
		return false
	var f_pid_v: Variant = ft.get("place_id", null)
	if f_pid_v == null:
		return false
	if f_pid_v is int or f_pid_v is float:
		var f_pid_i: int = int(f_pid_v)
		if f_pid_i <= 0:
			return false
		return row_cid <= 0 or f_pid_i == row_cid
	if f_pid_v is String:
		var f_pid_s: String = str(f_pid_v).strip_edges()
		return f_pid_s != "" and f_pid_s != "0" and (row_pid == "" or f_pid_s == row_pid)
	return false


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
	var proj_name: String = _gp_display_name(gp)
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
	var n_fold: String = str(r["_name_fold"]) if r.has("_name_fold") else _fold_text(str(r.get("name", "")))
	var r_fold: String = str(r["_reg_fold"]) if r.has("_reg_fold") else _fold_text(str(r.get("region", "")))
	if (
		n_fold.contains(q_folded)
		or r_fold.contains(q_folded)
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
	for raw_rt in _resolve_row_all_named_routes(r):
		var rt_d: Dictionary = raw_rt as Dictionary
		if (
			_fold_text(str(rt_d.get("name", ""))).contains(q_folded)
			or _fold_text(str(rt_d.get("gloss", ""))).contains(q_folded)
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
