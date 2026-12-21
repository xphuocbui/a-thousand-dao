class_name CharacterFinderWindow
extends GameWindow
## Continent-wide cultivator directory (`design/ux/observer-and-chronicle.md` Surface 8,
## `ADR-0006`, `ADR-0010`, `ADR-0017` 2026-12-16 Addendum).
##
## Displays a 50-row paged table backed strictly by read-only [method GameQuery.find_characters]
## with `TextNorm.fold()` diacritic-insensitive search, Living-only filter, Realm & Sect filters,
## Sort selector, 4 Quick Preset Chips (`top_titans`, `rising_prodigies`, `in_active_drama`,
## `free_agents`), painted portrait medallions, and inline `[Watch]`, `[Locate]`, `[Intervene]`
## row actions. Supports compact clamped mode (`<= 540 px` beside `GodModeDrawer` on `< 1600 px`
## viewports) with zero horizontal overflow, zero raw Unicode chrome, and 100% EN/VI/`en_PSEUDO`
## localization via [method Loc.load_overlay_document].

## Emitted when the player clicks a cultivator's name or portrait to open their sheet.
signal character_selected(person_id: String)
## Emitted when the player clicks `[Watch]` to toggle Watchlist tracking for [param person_id].
signal watch_toggled(person_id: String)
## Emitted when the player clicks `[Locate]` to pan the continent map camera to [param person_id].
signal locate_requested(person_id: String)
## Emitted when the player clicks `[Intervene]` to open the Thiên Đạo drawer targeted to [param person_id].
signal intervene_requested(person_id: String)

const L10N_DOMAIN := "character_finder"
const PAGE_SIZE: int = 50
const COMPACT_WIDTH_MAX: float = 540.0
const SEARCH_MIN_WIDTH: float = 148.0
const SEARCH_DEBOUNCE_SEC: float = 0.15
const REALM_COUNT: int = 5
const SECT_LOOSE_FILTER := "__loose__"

# Shared wide-mode column widths so header labels align 1-to-1 over every table row cell.
const COL_W_PORTRAIT: float = 32.0
const COL_W_NAME_MIN: float = 148.0
const COL_W_REALM: float = 210.0
const COL_W_SECT: float = 136.0
const COL_W_AGE: float = 74.0
const COL_W_ARC: float = 212.0
const COL_W_MEMORIES: float = 68.0
const COL_W_ACTIONS_OBS: float = 270.0
const COL_W_ACTIONS_MORTAL: float = 168.0

const PRESET_IDS: Array[String] = [
	"top_titans",
	"rising_prodigies",
	"in_active_drama",
	"free_agents",
]

const PRESET_ICONS := {
	"top_titans": "medal_observer_elite",
	"rising_prodigies": "badge_cat_realm",
	"in_active_drama": "badge_cat_duel",
	"free_agents": "badge_cat_bond",
}

const SORT_IDS: Array[String] = [
	"realm_power",
	"momentum",
	"age",
	"memories",
	"name",
]

const TRAIT_FILTER_IDS: Array[String] = [
	"",
	"ambitious",
	"reclusive",
	"vengeful",
	"righteous",
	"greedy",
	"scholarly",
	"martial",
	"craftsman",
]

## Optional read-only busy-state probe (`func() -> bool`) checked before mutating actions or reads.
var is_busy_fn: Callable = Callable()

var _session: GameSession = null
var _fallback_loc: Loc = null
var _busy: bool = false
var _pending_refresh: bool = false
var _observer_mode: bool = false
var _sandbox_mode: bool = false
var _syncing_controls: bool = false
var _search_debounce_timer: Timer = null

# Query filter / sort / pagination state
var _search_text: String = ""
var _living_only: bool = true
var _realm_filter: int = -1
var _sect_filter: String = ""
var _trait_filter: String = ""
var _drama_only: bool = false
var _sort_by: String = "realm_power"
var _sort_dir: String = "desc"
var _preset_id: String = ""
var _page: int = 0
var _total_count: int = 0
var _total_pages: int = 0
var _rows: Array[Dictionary] = []
var _sect_options: Array[Dictionary] = []
var _sect_options_loaded: bool = false

# Persistent keeper containers & controls (always parented except transiently during GameWindow.show_view)
var _controls_root: VBoxContainer = null
var _search_row: HBoxContainer = null
var _search_icon: TextureRect = null
var _search_edit: LineEdit = null
var _living_check: CheckBox = null
var _filter_sort_row: HFlowContainer = null
var _realm_opt: OptionButton = null
var _sect_opt: OptionButton = null
var _trait_opt: OptionButton = null
var _sort_opt: OptionButton = null
var _drama_chip: Button = null
var _match_lbl: Label = null
var _preset_row: HFlowContainer = null
var _preset_buttons: Dictionary = {}  # preset_id -> Button

var _pag_root: HBoxContainer = null
var _prev_btn: Button = null
var _page_lbl: Label = null
var _next_btn: Button = null

# Transient body widgets rebuilt per page
var _table_col: VBoxContainer = null
var _row_controls: Array[Control] = []
var _mutating_buttons: Array[BaseButton] = []


func _init() -> void:
	super._init()
	name = "CharacterFinderWindow"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	_build_persistent_chrome()
	_attach_persistent_chrome()
	_refresh_chrome_texts()
	_sync_controls_from_state()
	_render_table()


## Window kind identifier for [WindowHost] routing (`"character_finder"`).
func kind() -> String:
	return "character_finder"


## Localized title for [WindowHost] header chrome.
func window_title(_v: Dictionary) -> String:
	return _cf("window_title")


## Keeps the pinned bottom pagination bar visible inside [WindowHost].
func hide_empty_bar() -> bool:
	return false


## Focuses the sticky search field when the window opens.
func first_focus() -> Control:
	if _search_edit != null and is_instance_valid(_search_edit) and _search_edit.is_inside_tree():
		return _search_edit
	return super.first_focus()


## Injects localization service [param loc_svc] and refreshes all visible labels in place.
func setup(loc_svc: Loc) -> void:
	loc = loc_svc
	refresh_locale()


## Updates the concurrency busy state so mutating row buttons disable cleanly with static tooltips
## while keeping scrolling, filtering, and inspection interactive. Flushes any deferred filter/sort/
## search/page refresh as soon as the worker becomes idle.
func set_busy(busy: bool) -> void:
	_busy = busy
	_apply_busy_to_row_buttons()
	if not _is_busy() and _pending_refresh and _session != null:
		_pending_refresh = false
		if not _sect_options_loaded:
			_load_sect_options(_session)
		_query_and_render()


## Binds [param session] context without triggering an extra query prior to [method show_view].
func bind_session_context(session: GameSession) -> void:
	var switched: bool = _session != session
	_session = session
	if switched:
		_sect_options_loaded = false
	if _session != null:
		_observer_mode = _session.is_observer_mode()
		_sandbox_mode = _session.is_sandbox_mode()


## Returns the desired host width in pixels (`<= 540 px` when [member compact] is active so
## [CharacterFinderWindow] and `GodModeDrawer` coexist with a `>= 300 px` map corridor on `< 1600 px` viewports).
func desired_width_px(viewport_w: float) -> float:
	if compact:
		return minf(COMPACT_WIDTH_MAX, maxf(360.0, viewport_w - 32.0))
	return 0.0


## Refreshes directory results from live [param session] using read-only [method GameQuery.find_characters]
## and updates Observer/Sandbox action visibility, sect filter options, rows, and pagination.
func refresh_view(session: GameSession) -> void:
	if session != null:
		var switched: bool = _session != session
		_session = session
		if switched:
			_sect_options_loaded = false
	if _session == null:
		return
	if _is_busy():
		_pending_refresh = true
		return
	_pending_refresh = false
	_observer_mode = _session.is_observer_mode()
	_sandbox_mode = _session.is_sandbox_mode()
	if not _sect_options_loaded:
		_load_sect_options(_session)
	_query_and_render()


## Toggles compact clamped layout (`<= 540 px` beside `GodModeDrawer` on `< 1600 px` viewports)
## and rebuilds table columns cleanly with zero horizontal overflow or mid-word clipping.
func set_compact_mode(is_compact: bool) -> void:
	var changed: bool = compact != is_compact
	compact = is_compact
	_apply_compact_layout_constraints()
	if changed or not _rows.is_empty():
		_refresh_chrome_texts()
		_render_table()


## Activates Quick Preset [param preset_id] (`"top_titans"`, `"rising_prodigies"`,
## `"in_active_drama"`, `"free_agents"`, or `""` to clear), resets to page 0, and re-queries.
func apply_preset(preset_id: String) -> void:
	var norm: String = preset_id.strip_edges().to_lower()
	if norm != "" and not (norm in PRESET_IDS):
		return
	_preset_id = norm
	if _preset_id != "":
		_living_only = true
	_page = 0
	_sync_controls_from_state()
	if _session != null:
		if _is_busy():
			_pending_refresh = true
		else:
			_query_and_render()
	else:
		_render_table()


## Updates the diacritic-insensitive search string (`TextNorm.fold()`), resets to page 0, and re-queries.
func set_search_text(q: String) -> void:
	if _search_debounce_timer != null and is_instance_valid(_search_debounce_timer):
		_search_debounce_timer.stop()
	_search_text = q.strip_edges()
	_page = 0
	_sync_controls_from_state()
	if _session != null:
		if _is_busy():
			_pending_refresh = true
		else:
			_query_and_render()
	else:
		_render_table()


## Toggles Living-only filtering (clears active preset if switched off so fallen cultivators appear).
func set_living_only(enabled: bool) -> void:
	_living_only = enabled
	if not _living_only and _preset_id != "":
		_preset_id = ""
	_page = 0
	_sync_controls_from_state()
	if _session != null:
		if _is_busy():
			_pending_refresh = true
		else:
			_query_and_render()


## Filters by exact cultivation realm index (`0..4`), or `-1` for all realms.
func set_realm_filter(realm_index: int) -> void:
	_realm_filter = clampi(realm_index, 0, REALM_COUNT - 1) if realm_index >= 0 else -1
	_page = 0
	_sync_controls_from_state()
	if _session != null:
		if _is_busy():
			_pending_refresh = true
		else:
			_query_and_render()


## Filters by [param sect_id] (`""` for all sects, `"__loose__"` for loose cultivators, or a sect ID).
func set_sect_filter(sect_id: String) -> void:
	_sect_filter = sect_id.strip_edges()
	_page = 0
	_sync_controls_from_state()
	if _session != null:
		if _is_busy():
			_pending_refresh = true
		else:
			_query_and_render()


## Filters by character trait ID (`""` for any trait, or one of [constant TRAIT_FILTER_IDS]).
func set_trait_filter(trait_id: String) -> void:
	var norm: String = trait_id.strip_edges().to_lower()
	if norm != "" and not (norm in TRAIT_FILTER_IDS):
		norm = ""
	_trait_filter = norm
	_page = 0
	_sync_controls_from_state()
	if _session != null:
		if _is_busy():
			_pending_refresh = true
		else:
			_query_and_render()


## Toggles Active Drama filtering (`drama_only: true`) showing only cultivators in an active arc or milestone.
func set_drama_only(enabled: bool) -> void:
	_drama_only = enabled
	if _drama_only:
		_living_only = true
	_page = 0
	_sync_controls_from_state()
	if _session != null:
		if _is_busy():
			_pending_refresh = true
		else:
			_query_and_render()


## Updates the active sort field (`"realm_power"`, `"momentum"`, `"age"`, `"memories"`, `"name"`) and optional direction.
func set_sort(sort_by: String, sort_dir: String = "") -> void:
	var norm: String = sort_by.strip_edges().to_lower()
	if not (norm in SORT_IDS):
		norm = "realm_power"
	_sort_by = norm
	var default_dir: String = "asc" if _sort_by == "name" else "desc"
	var norm_dir: String = sort_dir.strip_edges().to_lower()
	_sort_dir = norm_dir if (norm_dir == "asc" or norm_dir == "desc") else default_dir
	_page = 0
	_sync_controls_from_state()
	if _session != null:
		if _is_busy():
			_pending_refresh = true
		else:
			_query_and_render()


## Navigates to 0-based [param page_idx] clamped to available pages and re-queries.
func set_page(page_idx: int) -> void:
	var max_p: int = maxi(0, _total_pages - 1)
	var target: int = clampi(page_idx, 0, max_p)
	if target == _page and not _rows.is_empty():
		return
	_page = target
	if _session != null:
		if _is_busy():
			_pending_refresh = true
			_sync_pagination_ui()
		else:
			_query_and_render()
	else:
		_sync_pagination_ui()


## Advances to the next 50-row page when available.
func next_page() -> void:
	if _total_pages > 0 and _page < _total_pages - 1:
		set_page(_page + 1)


## Returns to the previous 50-row page when available.
func prev_page() -> void:
	if _page > 0:
		set_page(_page - 1)


## Returns the number of rendered cultivator row controls currently displayed in the table.
func get_visible_row_count() -> int:
	return _row_controls.size()


## Returns how many rendered cultivator rows fit completely inside the visible [member scroll]
## viewport at the current control geometry (used by 720p compact density verification).
func get_viewport_visible_row_count() -> int:
	if scroll == null or not is_instance_valid(scroll) or _row_controls.is_empty():
		return 0
	var vp_h: float = scroll.size.y
	if vp_h <= 0.0:
		return 0
	var vis_bottom: float = scroll.global_position.y + vp_h + 1.0
	var vis_top: float = scroll.global_position.y - 1.0
	var full_rows: int = 0
	for rc in _row_controls:
		if rc == null or not is_instance_valid(rc):
			continue
		var r_top: float = rc.global_position.y
		var r_bot: float = r_top + rc.size.y
		if rc.size.y > 0.0 and r_top >= vis_top and r_bot <= vis_bottom:
			full_rows += 1
	return full_rows


## Returns a read-only deep-copied summary of the finder's current filters, pagination, and mode
## for [MapScreen], [WindowHost], `crawl_ui.gd`, and automated verification.
func get_state_summary() -> Dictionary:
	return {
		"search_text": _search_text,
		"folded_search": TextNorm.fold(_search_text) if _search_text != "" else "",
		"living_only": _living_only,
		"realm_filter": _realm_filter,
		"sect_filter": _sect_filter,
		"trait_filter": _trait_filter,
		"drama_only": _drama_only,
		"preset_id": _preset_id,
		"sort_by": _sort_by,
		"sort_dir": _sort_dir,
		"page": _page,
		"page_size": PAGE_SIZE,
		"total_count": _total_count,
		"total_pages": _total_pages,
		"visible_rows": _row_controls.size(),
		"compact": compact,
		"observer_mode": _observer_mode,
		"sandbox_mode": _sandbox_mode,
		"busy": _is_busy(),
	}


## Refreshes all localized labels, dropdowns, presets, and rows in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	_refresh_chrome_texts()
	if _session != null:
		if _is_busy():
			_pending_refresh = true
			_render_table()
			_sync_pagination_ui()
		else:
			_query_and_render()
	else:
		_render_table()
		_sync_pagination_ui()


## Clears bound session, cached sect options, search/filter state, and rendered rows cleanly.
func reset_session() -> void:
	_session = null
	_busy = false
	_pending_refresh = false
	if _search_debounce_timer != null and is_instance_valid(_search_debounce_timer):
		_search_debounce_timer.stop()
	_observer_mode = false
	_sandbox_mode = false
	_search_text = ""
	_living_only = true
	_realm_filter = -1
	_sect_filter = ""
	_trait_filter = ""
	_drama_only = false
	_sort_by = "realm_power"
	_sort_dir = "desc"
	_preset_id = ""
	_page = 0
	_total_count = 0
	_total_pages = 0
	_rows.clear()
	_sect_options.clear()
	_sect_options_loaded = false
	_row_controls.clear()
	_mutating_buttons.clear()
	super.reset_session()
	_attach_persistent_chrome()
	_refresh_chrome_texts()
	_sync_controls_from_state()
	_render_table()


func _detach_keepers() -> void:
	for k in [_controls_root, _pag_root]:
		if k != null and is_instance_valid(k) and k.get_parent() != null:
			k.get_parent().remove_child(k)


func _build() -> void:
	_attach_persistent_chrome()
	_apply_compact_layout_constraints()
	if not view.is_empty():
		if view.has("observer_mode"):
			_observer_mode = bool(view.get("observer_mode", _observer_mode))
		if view.has("sandbox_mode"):
			_sandbox_mode = bool(view.get("sandbox_mode", _sandbox_mode))
		var req_preset: String = str(view.get("preset", "")).strip_edges().to_lower()
		if req_preset != "" and req_preset in PRESET_IDS:
			_preset_id = req_preset
			_living_only = true
			_page = 0
		if view.get("sects", null) is Array and not (view["sects"] as Array).is_empty():
			_set_sect_options_from_array(view["sects"] as Array)
		if view.get("rows", null) is Array:
			_apply_query_payload(view)
			return
	if _session != null:
		if _is_busy():
			_pending_refresh = true
			_refresh_chrome_texts()
			_render_table()
			_sync_pagination_ui()
		else:
			if not _sect_options_loaded:
				_load_sect_options(_session)
			_query_and_render()
	else:
		_refresh_chrome_texts()
		_render_table()
		_sync_pagination_ui()


# --- Localization & Formatting Helpers ------------------------------------------


func _loc_svc() -> Loc:
	var l: Loc = _loc()
	if l != null:
		return l
	if _fallback_loc == null:
		_fallback_loc = Loc.new()
	return _fallback_loc


func _cf(record_id: String, params: Dictionary = {}, field: String = "text") -> String:
	var l: Loc = _loc_svc()
	var tpl: String = ""
	if l != null:
		var doc: Dictionary = l.load_overlay_document(L10N_DOMAIN)
		var recs_v: Variant = doc.get("records", null)
		if recs_v is Dictionary:
			var rec_v: Variant = (recs_v as Dictionary).get(record_id, null)
			if rec_v is Dictionary:
				var rd: Dictionary = rec_v as Dictionary
				tpl = str(rd.get(field, rd.get("text", "")))
			elif rec_v is String:
				tpl = str(rec_v)
	if tpl == "":
		tpl = "[MISSING:%s.%s]" % [L10N_DOMAIN, record_id]
	if l != null:
		if l.active_locale() == Loc.PSEUDO_LOCALE and not tpl.begins_with("[MISSING:"):
			tpl = l.pseudo_transform(tpl)
		if not params.is_empty():
			return l.substitute_tokens(tpl, params)
		return tpl
	for pk in params:
		tpl = tpl.replace("{%s}" % str(pk), str(params[pk]))
	return tpl


func _fmt_int(v: int) -> String:
	var l: Loc = _loc_svc()
	if l != null and l.fmt != null:
		return l.fmt.format_int(v)
	return str(v)


func _realm_name(r_idx: int, short_form: bool = false) -> String:
	var clamped: int = clampi(r_idx, 0, REALM_COUNT - 1)
	return _cf(("realm_short_%d" if short_form else "realm_%d") % clamped)


func _format_realm_stage(r_idx: int, stage: int, short_form: bool = false) -> String:
	var clamped_r: int = clampi(r_idx, 0, REALM_COUNT - 1)
	if clamped_r == 0:
		var rname0: String = _realm_name(clamped_r, short_form)
		var layer_n: int = maxi(1, stage if stage > 0 else 1)
		return _cf("realm_stage_fmt", {"realm": rname0, "stage": _fmt_int(layer_n)})
	var st_idx: int = clampi(stage, 0, 3)
	if short_form:
		return _cf(
			"realm_compact_stage_fmt",
			{"realm": _cf("realm_compact_%d" % clamped_r), "stage": _cf("stage_lc_%d" % st_idx)}
		)
	var rname: String = _realm_name(clamped_r, false)
	var st_txt: String = _cf("stage_%d" % st_idx)
	return _cf("realm_stage_fmt", {"realm": rname, "stage": st_txt})


func _is_busy() -> bool:
	if _busy:
		return true
	if is_busy_fn.is_valid():
		return bool(is_busy_fn.call())
	return false


func _can_intervene() -> bool:
	return _observer_mode or _sandbox_mode


func _can_watch() -> bool:
	return _observer_mode or _sandbox_mode


# --- Persistent Chrome Construction ---------------------------------------------


func _build_persistent_chrome() -> void:
	header.add_theme_constant_override(&"separation", 4)
	_controls_root = _UI.vbox(null, 5, "FinderControlsRoot", true)

	# Row 1: Search LineEdit (min_w >= 148 px, R-6) + Living-only toggle
	_search_row = _UI.hbox(_controls_root, 6, "FinderSearchRow", true)
	var search_tex: Texture2D = UiSymbols.tex("badge_search_lens")
	if search_tex != null:
		_search_icon = _UI.tex_rect(
			_search_row, search_tex, Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "SearchLensIcon"
		)
		_search_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_search_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_search_edit = LineEdit.new()
	_search_edit.name = "FinderSearchEdit"
	_search_edit.custom_minimum_size = Vector2(SEARCH_MIN_WIDTH, 32.0)
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_edit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_search_edit.clear_button_enabled = true
	_search_edit.text_changed.connect(_on_search_text_changed)
	_search_edit.text_submitted.connect(_on_search_text_submitted)
	_search_row.add_child(_search_edit)

	_search_debounce_timer = Timer.new()
	_search_debounce_timer.name = "FinderSearchDebounceTimer"
	_search_debounce_timer.one_shot = true
	_search_debounce_timer.wait_time = SEARCH_DEBOUNCE_SEC
	_search_debounce_timer.timeout.connect(_on_search_debounce_timeout)
	_controls_root.add_child(_search_debounce_timer)

	_living_check = CheckBox.new()
	_living_check.name = "FinderLivingOnlyToggle"
	_living_check.button_pressed = _living_only
	_living_check.custom_minimum_size = Vector2(0.0, 32.0)
	_living_check.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_living_check.focus_mode = Control.FOCUS_ALL
	_living_check.add_theme_color_override(&"font_color", Illustrated.BONE)
	_living_check.add_theme_color_override(&"font_hover_color", Color("#FFF4D8"))
	_living_check.add_theme_color_override(&"font_pressed_color", Illustrated.BONE)
	_living_check.add_theme_color_override(&"font_hover_pressed_color", Color("#FFF4D8"))
	_living_check.add_theme_color_override(&"font_focus_color", Color("#FFF4D8"))
	_living_check.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	_living_check.toggled.connect(_on_living_only_toggled)
	_search_row.add_child(_living_check)

	# Row 2: Realm filter + Sect filter + Sort selector + Match counter (wraps cleanly in compact mode)
	_filter_sort_row = _UI.hflow(_controls_root, 6, 4, "FinderFilterSortRow")
	_filter_sort_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_realm_opt = _make_option_button("FinderRealmFilter", 118.0)
	_realm_opt.item_selected.connect(_on_realm_selected)
	_filter_sort_row.add_child(_realm_opt)

	_sect_opt = _make_option_button("FinderSectFilter", 122.0)
	_sect_opt.item_selected.connect(_on_sect_selected)
	_filter_sort_row.add_child(_sect_opt)

	_trait_opt = _make_option_button("FinderTraitFilter", 106.0)
	_trait_opt.item_selected.connect(_on_trait_selected)
	_filter_sort_row.add_child(_trait_opt)

	_sort_opt = _make_option_button("FinderSortOption", 126.0)
	_sort_opt.item_selected.connect(_on_sort_selected)
	_filter_sort_row.add_child(_sort_opt)

	_drama_chip = Button.new()
	_drama_chip.name = "FinderActiveDramaToggle"
	_drama_chip.toggle_mode = true
	_drama_chip.button_pressed = _drama_only
	_drama_chip.focus_mode = Control.FOCUS_ALL
	_drama_chip.custom_minimum_size = Vector2(0.0, 32.0)
	_drama_chip.add_theme_font_size_override(&"font_size", 12)
	var dr_tex: Texture2D = UiSymbols.tex("badge_cat_duel")
	if dr_tex != null:
		_drama_chip.icon = dr_tex
		_drama_chip.add_theme_constant_override(&"icon_max_width", 14)
		_drama_chip.add_theme_constant_override(&"h_separation", 4)
	_UI.style_active_tab(_drama_chip, false, true)
	_drama_chip.toggled.connect(_on_drama_only_toggled)
	_filter_sort_row.add_child(_drama_chip)

	_match_lbl = _UI.lbl(_filter_sort_row, "", 13, Illustrated.GILT, false, &"RowLabel", "FinderMatchCounter")
	_match_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_match_lbl.accessibility_live = AccessibilityServer.LIVE_POLITE
	_UI.apply_surface_ink(_match_lbl, &"paper", true)

	# Row 3: 4 Quick Preset Chips (burnished-wood active / recessed rosewood inactive, R-3)
	_preset_row = _UI.hflow(_controls_root, 6, 4, "FinderPresetRow")
	_preset_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for pid in PRESET_IDS:
		var chip := Button.new()
		chip.name = "PresetChip_" + pid
		chip.toggle_mode = true
		chip.button_pressed = false
		chip.focus_mode = Control.FOCUS_ALL
		chip.custom_minimum_size = Vector2(0.0, 32.0)
		chip.add_theme_font_size_override(&"font_size", 13)
		var ic_tex: Texture2D = UiSymbols.tex(str(PRESET_ICONS.get(pid, "")))
		if ic_tex != null:
			chip.icon = ic_tex
			chip.add_theme_constant_override(&"icon_max_width", 16)
			chip.add_theme_constant_override(&"h_separation", 5)
		_UI.style_active_tab(chip, false, compact)
		chip.pressed.connect(_on_preset_chip_pressed.bind(pid))
		_preset_row.add_child(chip)
		_preset_buttons[pid] = chip

	# Pinned Bottom Pagination Bar (in GameWindow.bar)
	_pag_root = _UI.hbox(null, 8, "FinderPaginationBar", true)
	_prev_btn = _UI.btn(_pag_root, "", prev_page, "FinderPrevBtn", &"", Vector2(72, 32), null, true)
	_UI.style_wood_btn(_prev_btn, false)
	var sp_l := Control.new()
	sp_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pag_root.add_child(sp_l)

	_page_lbl = _UI.lbl(_pag_root, "", 13, Illustrated.INK, false, &"", "FinderPageLabel")
	_page_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_page_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page_lbl.accessibility_live = AccessibilityServer.LIVE_POLITE
	_UI.apply_surface_ink(_page_lbl, &"paper", false)

	var sp_r := Control.new()
	sp_r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pag_root.add_child(sp_r)

	_next_btn = _UI.btn(_pag_root, "", next_page, "FinderNextBtn", &"", Vector2(72, 32), null, true)
	_UI.style_wood_btn(_next_btn, false)


func _make_option_button(node_name: String, min_w: float) -> OptionButton:
	var opt := OptionButton.new()
	opt.name = node_name
	opt.custom_minimum_size = Vector2(min_w, 32.0)
	opt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	opt.focus_mode = Control.FOCUS_ALL
	opt.clip_text = true
	opt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	opt.add_theme_font_size_override(&"font_size", 13)
	opt.add_theme_constant_override(&"icon_max_width", 16)
	opt.get_popup().max_size = Vector2i(320, 320)
	_UI.style_wood_btn(opt, false)
	return opt


func _attach_persistent_chrome() -> void:
	if _controls_root != null and is_instance_valid(_controls_root) and _controls_root.get_parent() != header:
		if _controls_root.get_parent() != null:
			_controls_root.get_parent().remove_child(_controls_root)
		header.add_child(_controls_root)
	if _pag_root != null and is_instance_valid(_pag_root) and _pag_root.get_parent() != bar:
		if _pag_root.get_parent() != null:
			_pag_root.get_parent().remove_child(_pag_root)
		bar.add_child(_pag_root)


func _apply_compact_layout_constraints() -> void:
	var ctrl_h: float = 24.0 if compact else 32.0
	var font_sz: int = 11 if compact else 13
	header.add_theme_constant_override(&"separation", 2 if compact else 4)
	if _controls_root != null and is_instance_valid(_controls_root):
		_controls_root.add_theme_constant_override(&"separation", 2 if compact else 5)
	if _filter_sort_row != null and is_instance_valid(_filter_sort_row):
		_filter_sort_row.add_theme_constant_override(&"h_separation", 4 if compact else 6)
		_filter_sort_row.add_theme_constant_override(&"v_separation", 2 if compact else 4)
	if _preset_row != null and is_instance_valid(_preset_row):
		_preset_row.add_theme_constant_override(&"h_separation", 4 if compact else 6)
		_preset_row.add_theme_constant_override(&"v_separation", 2 if compact else 4)
	if _search_edit != null and is_instance_valid(_search_edit):
		_search_edit.custom_minimum_size = Vector2(SEARCH_MIN_WIDTH, ctrl_h)
		_search_edit.add_theme_font_size_override(&"font_size", 12 if compact else 14)
	if _living_check != null and is_instance_valid(_living_check):
		_living_check.custom_minimum_size = Vector2(0.0, ctrl_h)
		_living_check.add_theme_font_size_override(&"font_size", font_sz)
	if _realm_opt != null and is_instance_valid(_realm_opt):
		_realm_opt.custom_minimum_size = Vector2(84.0 if compact else 124.0, ctrl_h)
		_realm_opt.add_theme_font_size_override(&"font_size", font_sz)
	if _sect_opt != null and is_instance_valid(_sect_opt):
		_sect_opt.custom_minimum_size = Vector2(84.0 if compact else 132.0, ctrl_h)
		_sect_opt.add_theme_font_size_override(&"font_size", font_sz)
	if _trait_opt != null and is_instance_valid(_trait_opt):
		_trait_opt.custom_minimum_size = Vector2(82.0 if compact else 112.0, ctrl_h)
		_trait_opt.add_theme_font_size_override(&"font_size", font_sz)
	if _sort_opt != null and is_instance_valid(_sort_opt):
		_sort_opt.custom_minimum_size = Vector2(92.0 if compact else 136.0, ctrl_h)
		_sort_opt.add_theme_font_size_override(&"font_size", font_sz)
	if _drama_chip != null and is_instance_valid(_drama_chip):
		_drama_chip.custom_minimum_size = Vector2(0.0, ctrl_h)
		_drama_chip.add_theme_font_size_override(&"font_size", font_sz)
		_UI.style_active_tab(_drama_chip, _drama_only, true)
	if _match_lbl != null and is_instance_valid(_match_lbl):
		_match_lbl.add_theme_font_size_override(&"font_size", 11 if compact else 13)
		var target_parent: Node = _search_row if compact else _filter_sort_row
		if target_parent != null and is_instance_valid(target_parent) and _match_lbl.get_parent() != target_parent:
			if _match_lbl.get_parent() != null:
				_match_lbl.get_parent().remove_child(_match_lbl)
			target_parent.add_child(_match_lbl)
	for pid in PRESET_IDS:
		var chip: Button = _preset_buttons.get(pid, null) as Button
		if chip != null and is_instance_valid(chip):
			chip.custom_minimum_size = Vector2(0.0, 20.0 if compact else 32.0)
			chip.add_theme_font_size_override(&"font_size", 10 if compact else 13)
			chip.add_theme_constant_override(&"icon_max_width", 12 if compact else 16)
			_UI.style_active_tab(chip, _preset_id == pid, compact)
	if _prev_btn != null and is_instance_valid(_prev_btn):
		_prev_btn.custom_minimum_size = Vector2(60.0 if compact else 72.0, 24.0 if compact else 32.0)
	if _next_btn != null and is_instance_valid(_next_btn):
		_next_btn.custom_minimum_size = Vector2(60.0 if compact else 72.0, 24.0 if compact else 32.0)


func _refresh_chrome_texts() -> void:
	_syncing_controls = true
	if _search_edit != null and is_instance_valid(_search_edit):
		_search_edit.placeholder_text = _cf("search_placeholder")
		_search_edit.accessibility_name = _cf("search_a11y")
	if _living_check != null and is_instance_valid(_living_check):
		_living_check.text = _cf("living_only_label")
		_living_check.accessibility_name = _cf("living_only_label")
		TooltipLayer.set_tip(_living_check, _cf("living_only_tip"))

	_rebuild_realm_dropdown()
	_rebuild_sect_dropdown()
	_rebuild_trait_dropdown()
	_rebuild_sort_dropdown()

	if _drama_chip != null and is_instance_valid(_drama_chip):
		var dr_lbl: String = _cf("drama_only_label")
		_drama_chip.text = dr_lbl
		_drama_chip.accessibility_name = dr_lbl
		_drama_chip.button_pressed = _drama_only
		_UI.style_active_tab(_drama_chip, _drama_only, true)
		TooltipLayer.set_tip(_drama_chip, _cf("drama_only_tip"))

	for pid in PRESET_IDS:
		var chip: Button = _preset_buttons.get(pid, null) as Button
		if chip != null and is_instance_valid(chip):
			var p_lbl: String = _cf("preset_" + pid)
			var p_tip: String = _cf("preset_" + pid + "_tip")
			chip.text = p_lbl
			chip.accessibility_name = p_lbl
			TooltipLayer.set_tip(chip, {"title": p_lbl, "summary": p_tip})
			var is_act: bool = _preset_id == pid
			chip.button_pressed = is_act
			_UI.style_active_tab(chip, is_act, compact)

	if _prev_btn != null and is_instance_valid(_prev_btn):
		_prev_btn.text = _cf("btn_prev")
		_prev_btn.accessibility_name = _cf("btn_prev")
	if _next_btn != null and is_instance_valid(_next_btn):
		_next_btn.text = _cf("btn_next")
		_next_btn.accessibility_name = _cf("btn_next")
	_syncing_controls = false
	_sync_pagination_ui()


func _rebuild_realm_dropdown() -> void:
	if _realm_opt == null or not is_instance_valid(_realm_opt):
		return
	_realm_opt.clear()
	_realm_opt.accessibility_name = _cf("realm_filter_a11y")
	_realm_opt.add_item(_cf("realm_filter_all"), 0)
	_realm_opt.set_item_metadata(0, -1)
	var sel_idx: int = 0
	for r_i in REALM_COUNT:
		var idx: int = r_i + 1
		_realm_opt.add_item(_realm_name(r_i, compact), idx)
		var rtex: Texture2D = UiSymbols.realm_tex(r_i)
		if rtex != null:
			_realm_opt.set_item_icon(idx, rtex)
			_realm_opt.get_popup().set_item_icon_max_width(idx, 16)
		_realm_opt.set_item_metadata(idx, r_i)
		if _realm_filter == r_i:
			sel_idx = idx
	_realm_opt.select(sel_idx)


func _rebuild_sect_dropdown() -> void:
	if _sect_opt == null or not is_instance_valid(_sect_opt):
		return
	_sect_opt.clear()
	_sect_opt.accessibility_name = _cf("sect_filter_a11y")
	_sect_opt.add_item(_cf("sect_filter_all"), 0)
	_sect_opt.set_item_metadata(0, "")
	_sect_opt.add_item(_cf("sect_filter_loose"), 1)
	_sect_opt.set_item_metadata(1, SECT_LOOSE_FILTER)
	var sel_idx: int = 1 if _sect_filter == SECT_LOOSE_FILTER else 0
	for i in _sect_options.size():
		var sd: Dictionary = _sect_options[i]
		var sid: String = str(sd.get("id", "")).strip_edges()
		var sname: String = str(sd.get("name", sid)).strip_edges()
		if sid == "":
			continue
		var item_idx: int = _sect_opt.item_count
		_sect_opt.add_item(sname, item_idx)
		_sect_opt.set_item_metadata(item_idx, sid)
		if _sect_filter == sid:
			sel_idx = item_idx
	_sect_opt.select(sel_idx)


func _rebuild_trait_dropdown() -> void:
	if _trait_opt == null or not is_instance_valid(_trait_opt):
		return
	_trait_opt.clear()
	_trait_opt.accessibility_name = _cf("trait_filter_a11y")
	var sel_idx: int = 0
	for i in TRAIT_FILTER_IDS.size():
		var tid: String = TRAIT_FILTER_IDS[i]
		var lbl: String = _cf("trait_filter_any") if tid == "" else _cf("trait_" + tid)
		_trait_opt.add_item(lbl, i)
		_trait_opt.set_item_metadata(i, tid)
		if _trait_filter == tid:
			sel_idx = i
	_trait_opt.select(sel_idx)


func _rebuild_sort_dropdown() -> void:
	if _sort_opt == null or not is_instance_valid(_sort_opt):
		return
	_sort_opt.clear()
	_sort_opt.accessibility_name = _cf("sort_a11y")
	var sel_idx: int = 0
	for i in SORT_IDS.size():
		var sid: String = SORT_IDS[i]
		_sort_opt.add_item(_cf("sort_" + sid), i)
		_sort_opt.set_item_metadata(i, sid)
		if _sort_by == sid:
			sel_idx = i
	_sort_opt.select(sel_idx)


func _sync_controls_from_state() -> void:
	_syncing_controls = true
	if _search_edit != null and is_instance_valid(_search_edit) and _search_edit.text != _search_text:
		_search_edit.text = _search_text
	if _living_check != null and is_instance_valid(_living_check):
		_living_check.button_pressed = _living_only
	if _realm_opt != null and is_instance_valid(_realm_opt):
		for i in _realm_opt.item_count:
			if int(_realm_opt.get_item_metadata(i)) == _realm_filter:
				_realm_opt.select(i)
				break
	if _sect_opt != null and is_instance_valid(_sect_opt):
		var matched_sect: bool = false
		for i in _sect_opt.item_count:
			if str(_sect_opt.get_item_metadata(i)) == _sect_filter:
				_sect_opt.select(i)
				matched_sect = true
				break
		if not matched_sect and _sect_opt.item_count > 0:
			_sect_opt.select(0)
	if _trait_opt != null and is_instance_valid(_trait_opt):
		for i in _trait_opt.item_count:
			if str(_trait_opt.get_item_metadata(i)) == _trait_filter:
				_trait_opt.select(i)
				break
	if _drama_chip != null and is_instance_valid(_drama_chip):
		_drama_chip.button_pressed = _drama_only
		_UI.style_active_tab(_drama_chip, _drama_only, true)
	if _sort_opt != null and is_instance_valid(_sort_opt):
		for i in _sort_opt.item_count:
			if str(_sort_opt.get_item_metadata(i)) == _sort_by:
				_sort_opt.select(i)
				break
	for pid in PRESET_IDS:
		var chip: Button = _preset_buttons.get(pid, null) as Button
		if chip != null and is_instance_valid(chip):
			var is_act: bool = _preset_id == pid
			chip.button_pressed = is_act
			_UI.style_active_tab(chip, is_act, compact)
	_syncing_controls = false


# --- Querying via GameQuery (ADR-0006 Strict Read-Only) -------------------------


func _load_sect_options(session: GameSession) -> void:
	_sect_options.clear()
	_sect_options_loaded = true
	var raw_sects: Array = GameQuery.god_mode_picker_candidates(session, "sect", "", 128)
	_set_sect_options_from_array(raw_sects)


func _set_sect_options_from_array(raw_sects: Array) -> void:
	_sect_options.clear()
	var seen: Dictionary = {}
	for raw_s in raw_sects:
		if not (raw_s is Dictionary):
			continue
		var sd: Dictionary = raw_s as Dictionary
		var sid: String = str(sd.get("id", sd.get("sect_id", ""))).strip_edges()
		if sid == "" or seen.has(sid):
			continue
		seen[sid] = true
		var sname: String = str(sd.get("name", sid)).strip_edges()
		_sect_options.append({"id": sid, "name": sname if sname != "" else sid})
	_sect_options.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			return TextNorm.fold(str(a["name"])) < TextNorm.fold(str(b["name"]))
	)
	_syncing_controls = true
	_rebuild_sect_dropdown()
	_syncing_controls = false


func _build_query_filters() -> Dictionary:
	var filters: Dictionary = {
		"living_only": _living_only,
		"page_size": PAGE_SIZE,
	}
	if _preset_id != "":
		filters["preset"] = _preset_id
	if _drama_only:
		filters["drama_only"] = true
	if _realm_filter >= 0:
		filters["realm_min"] = _realm_filter
		filters["realm_max"] = _realm_filter
	if _sect_filter != "":
		filters["sect_id"] = _sect_filter
	if _trait_filter != "":
		filters["trait"] = _trait_filter
	if _search_text != "":
		filters["search_text"] = _search_text
	var l: Loc = _loc_svc()
	if l != null:
		filters["loc"] = l
		filters["locale"] = l.active_locale()
	return filters


func _build_query_sort() -> Dictionary:
	return {
		"by": _sort_by,
		"dir": _sort_dir,
	}


func _query_and_render() -> void:
	if _session == null or _is_busy():
		return
	var filters: Dictionary = _build_query_filters()
	var sort_d: Dictionary = _build_query_sort()
	var payload: Dictionary = GameQuery.find_characters(_session, filters, sort_d, _page)
	var tp: int = int(payload.get("total_pages", 0))
	if tp > 0 and _page >= tp:
		_page = tp - 1
		payload = GameQuery.find_characters(_session, filters, sort_d, _page)
	elif tp == 0 and _page != 0:
		_page = 0
	_apply_query_payload(payload)


func _apply_query_payload(payload: Dictionary) -> void:
	_total_count = maxi(0, int(payload.get("total_count", 0)))
	_total_pages = maxi(0, int(payload.get("total_pages", 0)))
	_page = maxi(0, int(payload.get("page", _page)))
	_rows.clear()
	var raw_rows: Variant = payload.get("rows", [])
	if raw_rows is Array:
		for raw_r in raw_rows as Array:
			if raw_r is Dictionary:
				_rows.append((raw_r as Dictionary).duplicate(true))
	_render_table()
	_sync_pagination_ui()
	scroll.scroll_vertical = 0
	_UI.sync_scroll_fade(scroll)


# --- Table Rendering (Wide 1080p & Compact <= 540 px) ---------------------------


func _render_table() -> void:
	_row_controls.clear()
	_mutating_buttons.clear()
	_UI.clear(body)

	var g: VBoxContainer = Illustrated.ground(body, 2 if compact else 4)
	_table_col = Illustrated.inset(g, "")
	_table_col.name = "FinderTableInset"
	_table_col.add_theme_constant_override(&"separation", 2 if compact else 3)

	_build_column_header(_table_col)

	if _rows.is_empty():
		var empty_lbl := _UI.wlbl(_table_col, _cf("empty_results"), 14, Illustrated.GILT, &"RowLabel", "FinderEmptyLabel", true)
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.custom_minimum_size = Vector2(0.0, 48.0)
		empty_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		return

	for i in _rows.size():
		var row_ctl: Control = _build_row(_rows[i], i)
		_table_col.add_child(row_ctl)
		_row_controls.append(row_ctl)

	_apply_busy_to_row_buttons()


func _build_column_header(parent: Control) -> void:
	# Mirror row_panel horizontal padding (5 px compact / 6 px wide) so every header sits 1-to-1 over its cell.
	var hdr_wrap := _UI.panel(
		parent,
		_UI.sb(Color.TRANSPARENT, Color.TRANSPARENT, 1, 0, 5.0 if compact else 6.0, 0.0),
		"FinderColumnHeadWrap",
		true
	)
	var h := _UI.hbox(hdr_wrap, 5, "FinderColumnHead", true)
	if compact:
		var spacer_p := Control.new()
		spacer_p.custom_minimum_size = Vector2(30.0, 0.0)
		spacer_p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(spacer_p)
		var name_h := _UI.lbl(h, _cf("col_name"), 12, Illustrated.GILT, false, &"RowLabel", "ColHead_name", true)
		name_h.clip_text = true
		name_h.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var act_h := _UI.lbl(h, _cf("col_actions"), 12, Illustrated.GILT, false, &"RowLabel", "ColHead_actions")
		act_h.custom_minimum_size = Vector2(114.0 if _can_intervene() else 74.0, 0.0)
		act_h.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		act_h.clip_text = true
		act_h.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	else:
		var specs: Array = [
			["portrait", "", COL_W_PORTRAIT, false],
			["name", _cf("col_name"), 0.0, false],
			["realm", _cf("col_realm"), COL_W_REALM, false],
			["sect", _cf("col_sect"), COL_W_SECT, false],
			["age", _cf("col_age"), COL_W_AGE, true],
			["arc", _cf("col_arc"), COL_W_ARC, false],
			["memories", _cf("col_memories"), COL_W_MEMORIES, true],
			["actions", _cf("col_actions"), COL_W_ACTIONS_OBS if _can_intervene() else COL_W_ACTIONS_MORTAL, true],
		]
		for sp in specs:
			var cid: String = str(sp[0])
			var ctxt: String = str(sp[1])
			var cw: float = float(sp[2])
			var cright: bool = bool(sp[3])
			var l := _UI.lbl(h, ctxt, 12, Illustrated.GILT, false, &"RowLabel", "ColHead_" + cid)
			l.clip_text = true
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			if cright:
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			if cw > 0.0:
				l.custom_minimum_size = Vector2(cw, 0.0)
			else:
				l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				l.custom_minimum_size = Vector2(COL_W_NAME_MIN, 0.0)
	_UI.rule(parent, Color(Illustrated.BRASS_DIM, 0.65), 1.0, "FinderColumnHeadRule")


func _build_row(r: Dictionary, idx: int) -> Control:
	var pid: String = str(r.get("person_id", r.get("id", ""))).strip_edges()
	var pname: String = str(r.get("name", pid)).strip_edges()
	var is_alive: bool = bool(r.get("alive", not bool(r.get("dead", false))))
	var is_dead: bool = not is_alive
	var r_idx: int = int(r.get("realm_index", 0))
	var stg: int = int(r.get("stage", 0))
	var realm_disp: String = _format_realm_stage(r_idx, stg, compact)
	var realm_full: String = _format_realm_stage(r_idx, stg, false)
	var sid: String = str(r.get("sect_id", "")).strip_edges()
	var sect_disp: String = str(r.get("sect_name", "")).strip_edges()
	if sid == "" or sect_disp == "":
		sect_disp = _cf("loose_sect")
	var age_i: int = int(roundf(float(r.get("age", 0.0))))
	var span_i: int = maxi(1, int(roundf(float(r.get("lifespan", 90.0)))))
	var age_disp: String = _cf("age_span_fmt", {"age": _fmt_int(age_i), "lifespan": _fmt_int(span_i)})
	var place_name: String = str(r.get("place_name", "")).strip_edges()
	var arc_label: String = str(r.get("active_arc_label", "")).strip_edges()
	var ms_label: String = str(r.get("active_milestone_label", "")).strip_edges()
	var extra_drama_label: String = str(r.get("drama_label", "")).strip_edges()
	var drama_disp: String = arc_label
	if drama_disp == "":
		drama_disp = ms_label
	if drama_disp == "":
		drama_disp = extra_drama_label
	var row_has_drama: bool = bool(r.get("has_drama", false))
	var has_drama: bool = drama_disp != "" or row_has_drama
	var is_secondary_drama: bool = arc_label == "" and ms_label == "" and has_drama
	if drama_disp == "" and row_has_drama:
		drama_disp = _cf("drama_active_fallback")
	var drama_text: String = drama_disp if has_drama else _cf("arc_none")
	var mem_cnt: int = maxi(0, int(r.get("memory_count", 0)))
	var mom_reason: String = str(r.get("momentum_reason", "")).strip_edges()
	if mom_reason == "" and _sort_by == "momentum":
		if arc_label != "":
			mom_reason = arc_label
		elif ms_label != "":
			mom_reason = ms_label
		elif extra_drama_label != "":
			mom_reason = extra_drama_label
		elif r_idx >= 2 and age_i < 60:
			mom_reason = _cf("momentum_reason_young_realm", {"realm": _realm_name(r_idx, true)})
		else:
			var m_sc: float = float(r.get("momentum_score", 0.0))
			if m_sc > 0.0:
				mom_reason = _cf("momentum_reason_score_fmt", {"score": _fmt_int(int(roundf(m_sc)))})
	var is_watched: bool = bool(r.get("watched", false))
	var pf_v: Variant = r.get("portrait_fields", r.get("portrait", {}))
	var pf: Dictionary = pf_v as Dictionary if pf_v is Dictionary else {}

	var bg_col: Color = Color("#DDD0AD") if (idx % 2 == 1) else Illustrated.PAPER
	if is_watched:
		bg_col = Color("#E8D8AE")
	var border_col: Color = Color(Illustrated.GILT, 0.55) if is_watched else Color(Illustrated.SEPIA, 0.25)
	var row_sb := _UI.sb(bg_col, border_col, 1, 3, 5.0 if compact else 6.0, 2.0 if compact else 3.0)
	var row_panel := _UI.panel(null, row_sb, "FinderRow_" + pid, true)
	row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_panel.set_meta(&"person_id", pid)
	row_panel.accessibility_name = _cf(
		"row_a11y",
		{
			"name": pname,
			"realm": realm_full,
			"sect": sect_disp,
			"age": _fmt_int(age_i),
			"lifespan": _fmt_int(span_i),
		}
	)

	var h := _UI.hbox(row_panel, 5, "RowContent", true)
	h.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	# 1. Painted Portrait Medallion (R-4, clickable -> character_selected)
	var med_d: float = 24.0 if compact else COL_W_PORTRAIT
	var p_tex: Texture2D = PortraitPicker.texture_for(pf)
	var med: Control = Illustrated.medallion(p_tex, med_d, is_dead, _loc_svc(), r_idx)
	med.name = "RowPortraitMedallion"
	med.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	med.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	med.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	med.mouse_filter = Control.MOUSE_FILTER_STOP
	med.gui_input.connect(
		func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton:
				var mb := ev as InputEventMouseButton
				if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
					character_selected.emit(pid)
					med.accept_event()
	)
	h.add_child(med)

	var tip_summary: String = _cf(
		"row_tip_summary",
		{
			"place": place_name if place_name != "" else _cf("unknown_place"),
			"memories": _fmt_int(mem_cnt),
		}
	)
	if mom_reason != "":
		tip_summary += "\n" + _cf("momentum_reason_tip_fmt", {"reason": mom_reason})
	var tip_dict: Dictionary = {
		"title": pname,
		"fact": _cf(
			"row_tip_fact",
			{"realm": realm_full, "sect": sect_disp, "age": _fmt_int(age_i), "lifespan": _fmt_int(span_i)}
		),
		"summary": tip_summary,
	}

	if compact:
		# Compact clamped mode (<= 540 px): tight 2-line row (<= 44 px tall) so >= 4 full rows fit at 720p beside GodModeDrawer
		var info_col := _UI.vbox(h, 0, "CompactInfoCol", true)
		info_col.custom_minimum_size = Vector2(120.0, 0.0)
		info_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER

		var name_btn: Button = _make_person_link(pname, is_dead, pid, 12, tip_dict)
		name_btn.custom_minimum_size = Vector2(0.0, 18.0)
		info_col.add_child(name_btn)

		var sub_row := _UI.hbox(info_col, 6, "CompactSubRow", true)
		var sub1_txt: String = _cf(
			"compact_sub_fmt",
			{"realm": realm_disp, "sect": sect_disp, "age": _fmt_int(age_i), "lifespan": _fmt_int(span_i)}
		)
		var sub1 := _UI.lbl(sub_row, sub1_txt, 10, Illustrated.GILT, false, &"RowLabel", "CompactSubPrimary", true)
		sub1.size_flags_stretch_ratio = 1.65
		sub1.clip_text = true
		sub1.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		sub1.mouse_filter = Control.MOUSE_FILTER_STOP
		TooltipLayer.set_tip(
			sub1,
			{
				"title": _cf("col_realm"),
				"summary": _cf(
					"row_tip_fact",
					{"realm": realm_full, "sect": sect_disp, "age": _fmt_int(age_i), "lifespan": _fmt_int(span_i)}
				),
			}
		)

		var compact_sec_lead: String = mom_reason if (_sort_by == "momentum" and mom_reason != "") else drama_text
		var sub2_txt: String = _cf(
			"compact_sub_arc_fmt",
			{"arc": compact_sec_lead, "memories_lbl": _cf("col_memories"), "memories": _fmt_int(mem_cnt)}
		)
		var sub2_col: Color = (
			Color("#235D43")
			if (_sort_by == "momentum" and mom_reason != "")
			else (RosewoodTheme.semantic_warn_paper() if has_drama else Illustrated.GILT)
		)
		var sub2 := _UI.lbl(sub_row, sub2_txt, 10, sub2_col, false, &"RowLabel", "CompactSubSecondary", true)
		sub2.size_flags_stretch_ratio = 1.0
		sub2.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		sub2.clip_text = true
		sub2.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if mom_reason != "":
			sub2.mouse_filter = Control.MOUSE_FILTER_STOP
			TooltipLayer.set_tip(sub2, {"title": _cf("sort_momentum"), "summary": mom_reason})
	else:
		# Wide desktop mode (1080p): full multi-column directory row aligned 1-to-1 with headers
		var name_col := _UI.vbox(h, 0, "NameCol", true)
		name_col.custom_minimum_size = Vector2(COL_W_NAME_MIN, 0.0)
		name_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var name_wrap := _UI.hbox(name_col, 4, "NameTopRow", true)
		name_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var name_btn_w: Button = _make_person_link(pname, is_dead, pid, 14, tip_dict)
		name_wrap.add_child(name_btn_w)
		if is_dead:
			var fallen_badge := _UI.panel(
				name_wrap, _UI.sb(Color("#352117"), Illustrated.BRASS_DIM, 1, 3, 5.0, 1.0), "FallenBadge"
			)
			fallen_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var f_lbl := _UI.lbl(fallen_badge, _cf("fallen_tag"), 11, Illustrated.BONE, false, &"WoodLabel", "FallenLbl")
			f_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if _sort_by == "momentum" and mom_reason != "":
			var mom_lbl := _UI.lbl(name_col, mom_reason, 10, Color("#235D43"), false, &"RowLabel", "MomentumReasonLabel", true)
			mom_lbl.clip_text = true
			mom_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			mom_lbl.mouse_filter = Control.MOUSE_FILTER_STOP
			TooltipLayer.set_tip(mom_lbl, {"title": _cf("sort_momentum"), "summary": mom_reason})

		# Realm cell with painted realm crest (218 px wide so full EN/VI realm + stage names never clip awkwardly)
		var realm_cell := _UI.hbox(h, 4, "RealmCol")
		realm_cell.custom_minimum_size = Vector2(COL_W_REALM, 0.0)
		realm_cell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		realm_cell.clip_contents = true
		var r_tex: Texture2D = UiSymbols.realm_tex(r_idx)
		if r_tex != null:
			var r_ic: TextureRect = _UI.tex_rect(
				realm_cell, r_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "RealmCrestIcon"
			)
			r_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			r_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var r_lbl := _UI.lbl(realm_cell, realm_disp, 12, Illustrated.INK, false, &"", "RealmLabel", true)
		r_lbl.clip_text = true
		r_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		r_lbl.mouse_filter = Control.MOUSE_FILTER_STOP
		TooltipLayer.set_tip(r_lbl, {"title": _cf("col_realm"), "summary": realm_full})

		# Sect cell
		var sect_lbl := _UI.lbl(h, sect_disp, 13, Illustrated.INK if sid != "" else Illustrated.GILT, false, &"", "SectLabel")
		sect_lbl.custom_minimum_size = Vector2(COL_W_SECT, 0.0)
		sect_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sect_lbl.clip_text = true
		sect_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		sect_lbl.mouse_filter = Control.MOUSE_FILTER_STOP
		TooltipLayer.set_tip(sect_lbl, {"title": _cf("col_sect"), "summary": sect_disp})

		# Age / Lifespan cell (tabular numerals — widened to 78 px so 520/1,000 never ellipsizes)
		var age_lbl := _UI.lbl(h, age_disp, 13, Illustrated.INK, false, &"", "AgeSpanLabel")
		age_lbl.custom_minimum_size = Vector2(COL_W_AGE, 0.0)
		age_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		age_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		age_lbl.clip_text = true
		age_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		age_lbl.mouse_filter = Control.MOUSE_FILTER_STOP
		TooltipLayer.set_tip(age_lbl, {"title": _cf("col_age"), "summary": age_disp})

		# Active Arc / Ambition / Drama cell — unified bordered pill for ALL active drama tags
		var arc_col_c: Color = RosewoodTheme.semantic_warn_paper() if has_drama else Illustrated.GILT
		if has_drama:
			var pill_bg: Color = Color("#E6D4A8") if is_secondary_drama else Color("#EAD7A4")
			var pill_bd: Color = Color(Illustrated.GILT, 0.65) if is_secondary_drama else Color(Illustrated.GILT, 0.78)
			var drama_pill := _UI.panel(
				h,
				_UI.sb(pill_bg, pill_bd, 1, 3, 6.0, 2.0),
				"DramaPill"
			)
			drama_pill.custom_minimum_size = Vector2(COL_W_ARC, 22.0)
			drama_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			drama_pill.mouse_filter = Control.MOUSE_FILTER_STOP
			TooltipLayer.set_tip(drama_pill, {"title": _cf("col_arc"), "summary": drama_disp})
			var pill_lbl := _UI.lbl(drama_pill, drama_text, 11, arc_col_c, false, &"RowLabel", "ArcLabel")
			pill_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pill_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pill_lbl.clip_text = true
			pill_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			pill_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		else:
			var arc_lbl := _UI.lbl(h, drama_text, 12, arc_col_c, false, &"RowLabel", "ArcLabel")
			arc_lbl.custom_minimum_size = Vector2(COL_W_ARC, 0.0)
			arc_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			arc_lbl.clip_text = true
			arc_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

		# Memories count badge (painted biography scroll + tabular count)
		var mem_badge := _UI.panel(
			h,
			_UI.sb(Color("#2A1A12") if mem_cnt > 0 else Color("#D4C39A"), Illustrated.BRASS_DIM, 1, 3, 5.0, 2.0),
			"MemoriesBadge"
		)
		mem_badge.custom_minimum_size = Vector2(COL_W_MEMORIES, 24.0)
		mem_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mem_badge.mouse_filter = Control.MOUSE_FILTER_STOP
		TooltipLayer.set_tip(mem_badge, _cf("mem_count_tip", {"count": _fmt_int(mem_cnt)}))
		var mem_row := _UI.hbox(mem_badge, 3, "MemoriesRow")
		mem_row.alignment = BoxContainer.ALIGNMENT_CENTER
		mem_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m_tex: Texture2D = UiSymbols.tex("badge_biography_scroll")
		if m_tex != null:
			var m_ic: TextureRect = _UI.tex_rect(
				mem_row, m_tex, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "MemoriesIcon"
			)
			m_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			m_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m_lbl := _UI.lbl(
			mem_row,
			_fmt_int(mem_cnt),
			12,
			Illustrated.BONE if mem_cnt > 0 else Illustrated.INK,
			false,
			&"WoodLabel" if mem_cnt > 0 else &"",
			"MemoriesCountLabel"
		)
		m_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		m_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Row Action Buttons: [Watch], [Locate], [Intervene]
	var act_row := _UI.hbox(h, 4, "RowActions")
	act_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	act_row.alignment = BoxContainer.ALIGNMENT_END
	if not compact:
		act_row.custom_minimum_size = Vector2(COL_W_ACTIONS_OBS if _can_intervene() else COL_W_ACTIONS_MORTAL, 0.0)

	# [Watch] button (toggleable burnished-wood highlight; centered icon-only in compact 720p with full tooltip)
	var watch_txt: String = "" if compact else _cf("btn_watched" if is_watched else "btn_watch")
	var watch_tip: String = (
		_cf("btn_watch_tip", {"name": pname})
		if _can_watch()
		else _cf("mortal_watch_locked_tip")
	)
	var watch_btn := _make_row_action_btn(
		act_row,
		"WatchBtn_" + pid,
		watch_txt,
		"badge_watch_star_double" if is_watched else "badge_watch_star",
		is_watched,
		not _can_watch(),
		watch_tip,
		_cf("btn_watched" if is_watched else "btn_watch") + " " + pname,
		func() -> void:
			if _is_busy() or not _can_watch():
				return
			watch_toggled.emit(pid),
		84.0
	)
	watch_btn.toggle_mode = true
	watch_btn.button_pressed = is_watched
	watch_btn.set_meta(&"base_disabled", not _can_watch())
	watch_btn.set_meta(&"base_tip", watch_tip)
	_mutating_buttons.append(watch_btn)

	# [Locate] button (always read-only camera pan; centered icon-only in compact 720p with full tooltip)
	var loc_txt: String = "" if compact else _cf("btn_locate")
	var loc_tip: String = (
		_cf("btn_locate_tip", {"name": pname, "place": place_name})
		if place_name != ""
		else _cf("btn_locate_tip_no_place", {"name": pname})
	)
	_make_row_action_btn(
		act_row,
		"LocateBtn_" + pid,
		loc_txt,
		"badge_observer_eye",
		false,
		false,
		loc_tip,
		_cf("btn_locate") + " " + pname,
		func() -> void:
			locate_requested.emit(pid),
		80.0
	)

	# [Intervene] button (quiet wood/brass launcher — NEVER cinnabar; hidden in pure Mortal without sandbox)
	var show_intervene: bool = _can_intervene()
	var int_txt: String = "" if compact else _cf("btn_intervene")
	var int_tip: String = _cf("btn_intervene_tip", {"name": pname})
	var int_btn := _make_row_action_btn(
		act_row,
		"InterveneBtn_" + pid,
		int_txt,
		"seal_thien_dao",
		false,
		not show_intervene,
		int_tip,
		_cf("btn_intervene") + " " + pname,
		func() -> void:
			if _is_busy() or not _can_intervene():
				return
			intervene_requested.emit(pid),
		98.0
	)
	int_btn.visible = show_intervene
	int_btn.set_meta(&"base_disabled", not show_intervene)
	int_btn.set_meta(&"base_tip", int_tip)
	_mutating_buttons.append(int_btn)

	return row_panel


func _make_person_link(
	pname: String, is_dead: bool, pid: String, font_sz: int, tip_dict: Dictionary
) -> Button:
	var b := Button.new()
	b.name = "NameBtn_" + pid
	b.text = pname
	b.flat = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.custom_minimum_size = Vector2(0.0, 22.0)
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty_sb := StyleBoxEmpty.new()
	b.add_theme_stylebox_override(&"normal", empty_sb)
	b.add_theme_stylebox_override(&"hover", empty_sb)
	b.add_theme_stylebox_override(&"pressed", empty_sb)
	b.add_theme_stylebox_override(&"hover_pressed", empty_sb)
	b.add_theme_stylebox_override(&"disabled", empty_sb)
	b.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	LinkStyle.apply(b, "person", "neutral", "paper")
	if is_dead:
		b.add_theme_color_override(&"font_color", Illustrated.GILT)
	b.add_theme_font_size_override(&"font_size", font_sz)
	b.accessibility_name = pname
	TooltipLayer.set_tip(b, tip_dict)
	b.pressed.connect(func() -> void: character_selected.emit(pid))
	return b


func _make_row_action_btn(
	parent: Control,
	node_name: String,
	label_txt: String,
	icon_id: String,
	active_style: bool,
	disabled_state: bool,
	tip_txt: String,
	a11y_txt: String,
	on_pressed: Callable,
	wide_min_w: float = 84.0
) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = label_txt
	b.disabled = disabled_state
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(28.0, 24.0) if compact else Vector2(wide_min_w, 28.0)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.add_theme_font_size_override(&"font_size", 11 if compact else 12)
	var ic_tex: Texture2D = UiSymbols.tex(icon_id)
	if ic_tex != null:
		b.icon = ic_tex
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER if compact else HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_constant_override(&"icon_max_width", 14 if compact else 15)
		b.add_theme_constant_override(&"h_separation", 0 if compact else 4)
	if active_style:
		_UI.style_active_tab(b, true, true)
	else:
		_UI.style_wood_btn(b, false)
	if not compact:
		for st_k in [&"normal", &"hover", &"pressed", &"disabled"]:
			var cur_sb: StyleBox = b.get_theme_stylebox(st_k)
			if cur_sb is StyleBoxFlat:
				var sb_c: StyleBoxFlat = (cur_sb as StyleBoxFlat).duplicate()
				sb_c.content_margin_left = 5.0
				sb_c.content_margin_right = 5.0
				b.add_theme_stylebox_override(st_k, sb_c)
	b.accessibility_name = a11y_txt
	TooltipLayer.set_tip(b, tip_txt)
	b.pressed.connect(on_pressed)
	parent.add_child(b)
	return b


func _apply_busy_to_row_buttons() -> void:
	var busy_now: bool = _is_busy()
	var busy_tip_s: String = _cf("busy_tip")
	for btn in _mutating_buttons:
		if btn == null or not is_instance_valid(btn):
			continue
		var base_dis: bool = bool(btn.get_meta(&"base_disabled", false))
		btn.disabled = busy_now or base_dis
		var tip_s: String = busy_tip_s if busy_now else str(btn.get_meta(&"base_tip", ""))
		if tip_s != "":
			TooltipLayer.set_tip(btn, tip_s)


func _sync_pagination_ui() -> void:
	if _match_lbl != null and is_instance_valid(_match_lbl):
		if _total_count <= 0 or _rows.is_empty():
			_match_lbl.text = _cf("match_zero")
		else:
			var from_i: int = _page * PAGE_SIZE + 1
			var to_i: int = mini(_total_count, from_i + _rows.size() - 1)
			_match_lbl.text = _cf(
				"match_range",
				{
					"from": _fmt_int(from_i),
					"to": _fmt_int(to_i),
					"total": _fmt_int(_total_count),
				}
			)
		_match_lbl.accessibility_name = _match_lbl.text

	if _page_lbl != null and is_instance_valid(_page_lbl):
		if _total_pages <= 0:
			_page_lbl.text = _cf("page_label_empty")
		else:
			_page_lbl.text = _cf(
				"page_label",
				{
					"page": _fmt_int(_page + 1),
					"pages": _fmt_int(_total_pages),
				}
			)
		_page_lbl.accessibility_name = _page_lbl.text

	if _prev_btn != null and is_instance_valid(_prev_btn):
		_prev_btn.disabled = _page <= 0 or _total_pages <= 1
	if _next_btn != null and is_instance_valid(_next_btn):
		_next_btn.disabled = _total_pages <= 1 or _page >= _total_pages - 1


# --- Control Signal Callbacks ---------------------------------------------------


func _on_search_text_changed(new_text: String) -> void:
	if _syncing_controls:
		return
	_search_text = new_text.strip_edges()
	_page = 0
	if _search_debounce_timer != null and is_instance_valid(_search_debounce_timer) and _search_debounce_timer.is_inside_tree():
		_search_debounce_timer.start(SEARCH_DEBOUNCE_SEC)
		return
	if _session != null:
		if _is_busy():
			_pending_refresh = true
		else:
			_query_and_render()


func _on_search_text_submitted(new_text: String) -> void:
	if _syncing_controls:
		return
	if _search_debounce_timer != null and is_instance_valid(_search_debounce_timer):
		_search_debounce_timer.stop()
	_search_text = new_text.strip_edges()
	_page = 0
	if _session != null:
		if _is_busy():
			_pending_refresh = true
		else:
			_query_and_render()


func _on_search_debounce_timeout() -> void:
	if _session == null:
		return
	if _is_busy():
		_pending_refresh = true
	else:
		_query_and_render()


func _on_living_only_toggled(pressed_on: bool) -> void:
	if _syncing_controls:
		return
	set_living_only(pressed_on)


func _on_realm_selected(idx: int) -> void:
	if _syncing_controls or _realm_opt == null:
		return
	set_realm_filter(int(_realm_opt.get_item_metadata(idx)))


func _on_sect_selected(idx: int) -> void:
	if _syncing_controls or _sect_opt == null:
		return
	set_sect_filter(str(_sect_opt.get_item_metadata(idx)))


func _on_trait_selected(idx: int) -> void:
	if _syncing_controls or _trait_opt == null:
		return
	set_trait_filter(str(_trait_opt.get_item_metadata(idx)))


func _on_drama_only_toggled(pressed_on: bool) -> void:
	if _syncing_controls:
		return
	set_drama_only(pressed_on)


func _on_sort_selected(idx: int) -> void:
	if _syncing_controls or _sort_opt == null:
		return
	set_sort(str(_sort_opt.get_item_metadata(idx)))


func _on_preset_chip_pressed(pid: String) -> void:
	if _syncing_controls:
		return
	var next_preset: String = "" if _preset_id == pid else pid
	apply_preset(next_preset)
