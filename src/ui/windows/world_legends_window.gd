class_name WorldLegendsWindow
extends Control
## World Legends (*Thiên Hạ Sử Ký*) unified history chronicle window (design/ux/observer-and-chronicle.md
## Surface 7.1, ADR-0006, ADR-0010, ADR-0017 Decision 6).
##
## Displays 4 paginated historical ledger tabs strictly via [method GameQuery.world_ledgers]:
## 1. Era Timeline (`"eras"`): Century Density Sparkline, data-driven Era Jump dropdown, paginated timeline
##    rows with causal `"Why did this happen?"` breadcrumbs and a full Back navigation stack.
## 2. Wars & Treaties (`"wars"`): filterable war archive plus the read-only Borders Over the Centuries
##    time-lapse slider emitting [signal border_scrubber_changed].
## 3. Sect Dynasties (`"dynasties"`): chronological reign lists per sect with explicit archival rows for
##    `earlier_lineage_lost == true` and painted Fallen sect badges.
## 4. Artifact Provenance (`"artifacts"`): legendary relic ownership chains with clickable entity links.
##
## Supports diacritic-insensitive search via [method GameQuery.world_ledgers] `query` opt and Pinned
## Fast-Forward Reading via [method notify_new_entries] (preserving scroll anchored by event ID with a
## jump-to-top `"+N new entries"` badge).

## Emitted when the player closes the World Legends window.
signal closed
## Emitted when the player activates an entity link (`"person"`, `"sect"`, `"place"`, or `"item"`).
signal entity_clicked(kind: String, entity_id: String)
## Emitted when the read-only Borders Over the Centuries scrubber moves to [param year], [param season].
signal border_scrubber_changed(year: int, season: int)
## Emitted when the player toggles `[Watch Arc]` on a Live Drama card (`"arcs"` tab).
signal watch_arc_requested(arc_id: String, watched: bool)
## Emitted when the player clicks `[Watch All Leads]` on a Live Drama card (`"arcs"` tab).
signal watch_all_leads_requested(pids: Array)

const _UI := preload("res://src/ui/windows/window_ui_helpers.gd")
const _ChartCanvas := preload("res://src/ui/widgets/historical_chart_canvas.gd")

## Canonical ordered ledger tabs (`"eras"`, `"wars"`, `"dynasties"`, `"artifacts"`, `"arcs"`, `"ledger"`).
const TABS := ["eras", "wars", "dynasties", "artifacts", "arcs", "ledger"]
## Canonical 8 emergent arc families for Tab 5 (`Live Dramas`).
const ARC_FAMILIES: Array[String] = [
	"blood_vendetta",
	"forbidden_bond",
	"relic_scramble",
	"mentor_betrayal",
	"prodigy_rivalry",
	"sect_schism",
	"fallen_sect_revival",
	"hermit_inheritance",
]
const ARC_FAMILY_FALLBACKS := {
	"blood_vendetta": "Blood Vendetta",
	"forbidden_bond": "Forbidden Bond",
	"relic_scramble": "Relic Scramble",
	"mentor_betrayal": "Mentor Betrayal",
	"prodigy_rivalry": "Prodigy Rivalry",
	"sect_schism": "Sect Schism",
	"fallen_sect_revival": "Fallen Sect Revival",
	"hermit_inheritance": "Hermit Inheritance",
}
## Default entries per page for ledger pagination.
const DEFAULT_PAGE_SIZE := 20
## Maximum causal Back stack depth.
const MAX_BACK_STACK := 32

static var _art_cache: Dictionary = {}
static var _banner_scrim_tex: GradientTexture2D = null


## Custom rosewood/brass century density sparkline rendered via [method Control._draw].
## Clicking a century bar emits [signal century_selected] with `[start_year, end_year]`.
class CenturySparkline extends Control:

	## Emitted when a user clicks or activates a century bucket on the sparkline.
	signal century_selected(start_year: int, end_year: int)

	var _buckets: Array[Dictionary] = []  # [{start_year, end_year, count}]
	var _selected_start: int = -1
	var _hover_idx: int = -1
	var _bar_rects: Array[Rect2] = []


	func _init() -> void:
		custom_minimum_size = Vector2(0.0, 54.0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_STOP
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


	## Sets the century buckets `[{start_year: int, end_year: int, count: int}]` and active selection.
	func set_buckets(buckets: Array[Dictionary], selected_start: int = -1) -> void:
		_buckets = buckets.duplicate(true)
		_selected_start = selected_start
		queue_redraw()


	## Returns the currently rendered century buckets (for inspection and tests).
	func get_buckets() -> Array[Dictionary]:
		return _buckets.duplicate(true)


	func _draw() -> void:
		_bar_rects.clear()
		var w: float = size.x
		var h: float = size.y
		if w <= 8.0 or h <= 8.0:
			return
		# Parchment recess background + iron-gall ink baseline.
		draw_rect(Rect2(Vector2.ZERO, size), Color("#E3D4AE"), true)
		draw_rect(Rect2(Vector2.ZERO, size), Color(Illustrated.SEPIA, 0.78), false, 1.0)
		var pad_x: float = 8.0
		var pad_top: float = 6.0
		var label_h: float = 14.0
		var plot_h: float = maxf(10.0, h - pad_top - label_h - 4.0)
		var base_y: float = pad_top + plot_h
		draw_line(
			Vector2(pad_x, base_y),
			Vector2(w - pad_x, base_y),
			Color(Illustrated.INK, 0.55),
			1.0
		)
		var n: int = _buckets.size()
		if n <= 0:
			return
		var max_c: int = 1
		for b in _buckets:
			max_c = maxi(max_c, int(b.get("count", 0)))
		var avail_w: float = maxf(16.0, w - pad_x * 2.0)
		var slot_w: float = avail_w / float(n)
		var gap: float = clampf(slot_w * 0.16, 1.0, 4.0)
		var bar_w: float = maxf(3.0, slot_w - gap)
		var font: Font = get_theme_default_font()
		var label_step: int = maxi(1, int(ceilf(float(n) / 6.0)))
		for i in n:
			var b: Dictionary = _buckets[i]
			var cnt: int = int(b.get("count", 0))
			var sy: int = int(b.get("start_year", i * 100))
			var ratio: float = float(cnt) / float(max_c) if max_c > 0 else 0.0
			var bh: float = maxf(3.0 if cnt > 0 else 1.0, plot_h * ratio)
			var bx: float = pad_x + float(i) * slot_w + gap * 0.5
			var by: float = base_y - bh
			var hit_rect := Rect2(bx, pad_top, bar_w, plot_h)
			_bar_rects.append(hit_rect)
			var is_sel: bool = _selected_start == sy
			var is_hov: bool = _hover_idx == i
			var col: Color = (
				Color("#5E4316")
				if is_sel
				else (Color("#84191B") if is_hov else (Color("#7A5C38") if cnt > 0 else Color("#B8A582")))
			)
			draw_rect(Rect2(bx, by, bar_w, bh), col, true)
			if is_sel or is_hov:
				draw_rect(Rect2(bx, by, bar_w, bh), Illustrated.INK, false, 1.0)
			if font != null and (i % label_step == 0 or i == n - 1):
				var ytxt: String = "Y%d" % sy
				draw_string(
					font,
					Vector2(bx, h - 3.0),
					ytxt,
					HORIZONTAL_ALIGNMENT_LEFT,
					slot_w * float(label_step),
					10,
					Illustrated.INK
				)
		if has_focus():
			draw_rect(Rect2(Vector2(1.0, 1.0), size - Vector2(2.0, 2.0)), Illustrated.BONE, false, 2.0)
			draw_rect(Rect2(Vector2(3.0, 3.0), size - Vector2(6.0, 6.0)), Illustrated.INK, false, 1.0)


	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			var pos: Vector2 = (event as InputEventMouseMotion).position
			var idx: int = _hit_bucket(pos)
			if idx != _hover_idx:
				_hover_idx = idx
				queue_redraw()
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				var idx2: int = _hit_bucket(mb.position)
				if idx2 >= 0 and idx2 < _buckets.size():
					var b: Dictionary = _buckets[idx2]
					century_selected.emit(int(b.get("start_year", 0)), int(b.get("end_year", 99)))
					accept_event()


	func _hit_bucket(pos: Vector2) -> int:
		for i in _bar_rects.size():
			if _bar_rects[i].has_point(pos):
				return i
		return -1


## Optional read-only busy-state probe (`func() -> bool`) checked before every `GameQuery` call
## so World Legends never reads `WorldDB` while a background simulation worker is mutating it.
var is_busy_fn: Callable = Callable()

var _loc: Loc = null
var _session: GameSession = null
var _busy: bool = false
var _deferred_refresh_needed: bool = false
var _is_open: bool = false
var _tab: String = "eras"
var _era_sort: String = "newest"  # "newest" | "oldest"
var _page: int = 1
var _page_size: int = DEFAULT_PAGE_SIZE
var _total_items: int = 0
var _total_pages: int = 0
var _search_query: String = ""
var _cause_event_id_filter: String = ""
var _sub_filter: String = "all"
var _era_year_range: Dictionary = {}  # {} or {min_year: int, max_year: int, era_id: String}
var _era_spans: Array[Dictionary] = []
var _last_payload: Dictionary = {}
var _era_meta_session_ref: WeakRef = null
var _era_meta_rev: int = -1
var _era_meta_locale: String = ""
var _era_meta_buckets: Array[Dictionary] = []
var _scrubber_meta_session_ref: WeakRef = null
var _scrubber_meta_rev: int = -1
var _arc_person_cache: Dictionary = {}  # pid -> lightweight GameQuery.person dict per refresh

# Tab 5 (Live Dramas / Arc Board) state & pure-presentation provider/DTO overrides
var _active_arcs_provider: Callable = Callable()
var _external_arcs_dto: Dictionary = {}
var _use_external_arcs_dto: bool = false
var _arc_family_filter: String = ""
var _arc_stage_filter: int = 0
var _arc_sort: String = "stage"
var _syncing_arc_controls: bool = false
var _arc_mutating_btns: Array[BaseButton] = []

# Tab 6 (Historical Ledger / World Ledger) state & pure-presentation provider/DTO overrides
var _ledger_provider: Callable = Callable()
var _external_ledger_dto: Dictionary = {}
var _use_external_ledger_dto: bool = false
var _chart_mode: String = _ChartCanvas.MODE_POP_REALMS
var _chart_canvas: Control = null
var _chart_mode_btns: Dictionary = {}

# Causal navigation Back stack: [{tab, query, cause_event_id, sub_filter, era_sort, era_year_range, page, scroll_y, focus_id}]
var _back_stack: Array[Dictionary] = []

# Pinned Fast-Forward Reading state
var _pending_new_entries: int = 0
var _pinned_event_id: String = ""
var _pinned_scroll_y: int = 0
var _row_anchors: Dictionary = {}  # event/item id -> Control

# Borders Over the Centuries read-only scrubber state
var _scrubber_min_year: int = 1200
var _scrubber_max_year: int = 1200
var _scrubber_year: int = 1200
var _scrubber_season: int = 0
var _syncing_scrubber: bool = false

# Persistent UI widgets
var _frame: PanelContainer = null
var _title_lbl: Label = null
var _snapshot_lbl: Label = null
var _back_btn: Button = null
var _new_entries_btn: Button = null
var _close_btn: Button = null
var _tab_row: Control = null
var _tab_buttons: Dictionary = {}
var _tool_row: HBoxContainer = null
var _banner_panel: PanelContainer = null
var _banner_art: TextureRect = null
var _banner_title_lbl: Label = null
var _banner_count_pill: PanelContainer = null
var _banner_count_lbl: Label = null
var _search_edit: LineEdit = null
var _era_jump_opt: OptionButton = null
var _sort_box: HBoxContainer = null
var _sort_newest_btn: Button = null
var _sort_oldest_btn: Button = null
var _filter_row: HFlowContainer = null
var _arcs_toolbar: HFlowContainer = null
var _arc_family_opt: OptionButton = null
var _arc_stage_opt: OptionButton = null
var _arc_sort_opt: OptionButton = null
var _arc_count_lbl: Label = null
var _sparkline_box: PanelContainer = null
var _sparkline: CenturySparkline = null
var _sparkline_hint: Label = null
var _scrubber_box: PanelContainer = null
var _scrubber_slider: HSlider = null
var _scrubber_season_opt: OptionButton = null
var _scrubber_readout: Label = null
var _scroll: ScrollContainer = null
var _list_box: VBoxContainer = null
var _pag_bar: HBoxContainer = null
var _prev_btn: Button = null
var _next_btn: Button = null
var _page_lbl: Label = null


func _init() -> void:
	name = "WorldLegendsWindow"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_shell()
	resized.connect(_sync_tab_labels_for_width)


## Injects the localization service [param loc_svc] and refreshes chrome labels.
func setup(loc_svc: Loc) -> void:
	if _loc != null and _loc.locale_changed.is_connected(_on_locale_changed):
		_loc.locale_changed.disconnect(_on_locale_changed)
	_loc = loc_svc
	if _loc != null and not _loc.locale_changed.is_connected(_on_locale_changed):
		_loc.locale_changed.connect(_on_locale_changed)
	_refresh_chrome_texts()
	if _is_open and _session != null:
		refresh_from_session(_session)
func _exit_tree() -> void:
	if _loc != null and _loc.locale_changed.is_connected(_on_locale_changed): _loc.locale_changed.disconnect(_on_locale_changed)
func _on_locale_changed(_new_locale: String) -> void: refresh_locale()


## Updates the concurrency busy state so World Legends skips `WorldDB` queries while a background
## simulation worker is running; refreshes automatically once unbusy if a refresh was deferred.
func set_busy(busy: bool) -> void:
	_busy = busy
	_apply_busy_to_arc_buttons()
	if not _is_busy() and _deferred_refresh_needed and _is_open and (_session != null or _active_arcs_provider.is_valid()):
		_deferred_refresh_needed = false
		refresh_from_session(_session)


## Registers a pure-presentation provider `func(opts: Dictionary) -> Dictionary` returning a
## [method GameQuery.active_arcs] DTO for Tab 5 (`Live Dramas`), avoiding direct session coupling.
func set_active_arcs_provider(fn: Callable) -> void:
	_active_arcs_provider = fn


## Pushes a pre-fetched [method GameQuery.active_arcs] DTO directly into Tab 5 (`Live Dramas`)
## for pure-presentation rendering without accessing [GameSession].
func refresh_active_arcs(dto: Dictionary) -> void:
	_external_arcs_dto = dto.duplicate(true)
	_use_external_arcs_dto = true
	if _tab == "arcs":
		_apply_arcs_payload(_external_arcs_dto, _pinned_event_id, _pinned_scroll_y)


## Registers a pure-presentation provider `func(opts: Dictionary) -> Dictionary` returning a
## [method GameQuery.world_ledgers] (`{"tab": "ledger"}`) DTO for Tab 6 (`"ledger"`).
func set_ledger_provider(fn: Callable) -> void:
	_ledger_provider = fn


## Pushes a pre-fetched Tab 6 `"ledger"` DTO directly for pure-presentation rendering.
func refresh_ledger_dto(dto: Dictionary) -> void:
	_external_ledger_dto = dto.duplicate(true)
	_use_external_ledger_dto = true
	if _tab == "ledger":
		_apply_ledger_payload(_external_ledger_dto)


## Switches the active ledger tab cleanly to [param tab_id] (`"eras"`, `"wars"`, `"dynasties"`,
## `"artifacts"`, `"arcs"`, or `"ledger"`) for `MapScreen` / `crawl_ui.gd` callers.
func select_tab(tab_id: String) -> void:
	var norm: String = tab_id.strip_edges().to_lower()
	if not (norm in TABS):
		norm = "eras"
	if norm != _tab:
		_tab = norm
		_page = 1
		_sub_filter = "all"
		_cause_event_id_filter = ""
		_era_year_range.clear()
		_pinned_event_id = ""
		_pinned_scroll_y = 0
	_sync_tab_styles()
	if _can_refresh_current_tab():
		refresh_from_session(_session)
	if _scroll != null:
		_scroll.scroll_vertical = 0


## Switches the Tab 6 Historical Chart mode (`"pop_realms"`, `"top_sects"`, or `"economy_wars"`).
func set_ledger_chart_mode(mode_id: String) -> void:
	var norm: String = mode_id.strip_edges().to_lower()
	if not _ChartCanvas.VALID_MODES.has(norm):
		norm = _ChartCanvas.MODE_POP_REALMS
	_chart_mode = norm
	if _chart_canvas != null and is_instance_valid(_chart_canvas):
		_chart_canvas.set_mode(_chart_mode)
	_sync_chart_mode_buttons()


## Returns the active Tab 6 [HistoricalChartCanvas] widget (or `null` when another tab is open).
func get_ledger_chart_canvas() -> Control:
	if _chart_canvas != null and is_instance_valid(_chart_canvas):
		return _chart_canvas
	return null


func _can_refresh_current_tab() -> bool:
	if _session != null:
		return true
	if _tab == "arcs" and (_active_arcs_provider.is_valid() or _use_external_arcs_dto):
		return true
	if _tab == "ledger" and (_ledger_provider.is_valid() or _use_external_ledger_dto):
		return true
	return false


func _is_busy() -> bool:
	if _busy:
		return true
	if is_busy_fn.is_valid():
		return bool(is_busy_fn.call())
	return false


## Clears the bound session reference, navigation back stack, search/filter state, and closes cleanly.
func reset_session() -> void:
	_session = null
	_busy = false
	_deferred_refresh_needed = false
	_back_stack.clear()
	_search_query = ""
	_cause_event_id_filter = ""
	_sub_filter = "all"
	_era_sort = "newest"
	_era_year_range.clear()
	_era_spans.clear()
	_era_meta_session_ref = null
	_era_meta_rev = -1
	_era_meta_locale = ""
	_era_meta_buckets.clear()
	_scrubber_meta_session_ref = null
	_scrubber_meta_rev = -1
	_arc_person_cache.clear()
	_arc_family_filter = ""
	_arc_stage_filter = 0
	_arc_sort = "stage"
	_external_arcs_dto = {}
	_use_external_arcs_dto = false
	_arc_mutating_btns.clear()
	_external_ledger_dto = {}
	_use_external_ledger_dto = false
	_chart_canvas = null
	_chart_mode_btns.clear()
	_page = 1
	_total_items = 0
	_total_pages = 0
	_pending_new_entries = 0
	_pinned_event_id = ""
	_pinned_scroll_y = 0
	_last_payload = {}
	_row_anchors.clear()
	if _search_edit != null and is_instance_valid(_search_edit):
		_search_edit.text = ""
	if _list_box != null and is_instance_valid(_list_box):
		_UI.clear(_list_box)
	_sync_new_entries_badge()
	_sync_back_button()
	if _is_open or visible:
		_is_open = false
		visible = false
		closed.emit()


## Opens World Legends on [param tab_id] (`"eras"`, `"wars"`, `"dynasties"`, or `"artifacts"`)
## backed by pure read-only [method GameQuery.world_ledgers] queries on [param session].
func open_tab(tab_id: String, session: GameSession) -> void:
	var norm: String = tab_id.strip_edges().to_lower()
	if not (norm in TABS):
		norm = "eras"
	var tab_changed: bool = norm != _tab
	_tab = norm
	if tab_changed:
		_page = 1
		_sub_filter = "all"
		_cause_event_id_filter = ""
		_era_year_range.clear()
	_session = session
	_is_open = true
	visible = true
	_pending_new_entries = 0
	_pinned_event_id = ""
	_pinned_scroll_y = 0
	_sync_new_entries_badge()
	refresh_from_session(session)


## Refreshes the active ledger tab from [param session] using [method GameQuery.world_ledgers]
## (or [method GameQuery.active_arcs] / registered provider for Tab 5 `"arcs"`).
## Preserves the pinned reading anchor when [member _pinned_event_id] is set during fast-forward.
func refresh_from_session(session: GameSession) -> void:
	if session != null:
		_session = session
	if not _can_refresh_current_tab():
		return
	if _is_busy():
		_deferred_refresh_needed = true
		return
	_deferred_refresh_needed = false
	var restore_anchor: String = _pinned_event_id
	var restore_scroll: int = _pinned_scroll_y
	_update_snapshot_label()
	_sync_tab_styles()
	if _tool_row != null:
		_tool_row.visible = _tab != "ledger"
	if _search_edit != null:
		_search_edit.placeholder_text = (
			_t("ui.arcs.search_placeholder", "Search drama title, cultivator, or place…")
			if _tab == "arcs"
			else _t("ui.legends.search_placeholder", "Search names, sects, places, relics...")
		)
	if _tab == "eras":
		_refresh_era_metadata()
	elif _tab == "wars":
		_refresh_scrubber_bounds()
	if _tab != "ledger":
		_rebuild_filter_chips()
	_filter_row.visible = _tab != "arcs" and _tab != "ledger"
	if _arcs_toolbar != null:
		_arcs_toolbar.visible = _tab == "arcs"
		if _tab == "arcs":
			_sync_arcs_toolbar_controls()
	_sparkline_box.visible = _tab == "eras"
	_era_jump_opt.visible = _tab == "eras"
	if _sort_box != null:
		_sort_box.visible = _tab == "eras"
		_sync_sort_buttons()
	_scrubber_box.visible = _tab == "wars"

	if _tab == "ledger":
		var l_opts: Dictionary = {"tab": "ledger"}
		if _loc != null:
			l_opts["locale"] = _loc.active_locale()
			l_opts["loc"] = _loc
		var l_payload: Dictionary = {}
		if _ledger_provider.is_valid():
			var lv: Variant = _ledger_provider.call(l_opts)
			if lv is Dictionary:
				l_payload = lv as Dictionary
		elif _use_external_ledger_dto:
			l_payload = _external_ledger_dto.duplicate(true)
		elif _session != null:
			l_payload = GameQuery.world_ledgers(_session, l_opts)
		_apply_ledger_payload(l_payload)
		return

	if _tab == "arcs":
		var arc_opts: Dictionary = {
			"family": _arc_family_filter,
			"stage": _arc_stage_filter,
			"climax_only": _arc_stage_filter == 3,
			"search": _search_query,
			"sort": _arc_sort,
			"page": _page,
			"page_size": _page_size,
		}
		if _loc != null:
			arc_opts["locale"] = _loc.active_locale()
			arc_opts["loc"] = _loc
		var arc_payload: Dictionary = {}
		if _active_arcs_provider.is_valid():
			var prov_v: Variant = _active_arcs_provider.call(arc_opts)
			if prov_v is Dictionary:
				arc_payload = prov_v as Dictionary
		elif _use_external_arcs_dto:
			arc_payload = _external_arcs_dto.duplicate(true)
		elif _session != null:
			arc_payload = GameQuery.active_arcs(_session, arc_opts)
		_apply_arcs_payload(arc_payload, restore_anchor, restore_scroll)
		return

	var opts: Dictionary = {
		"page": _page,
		"page_size": _page_size,
		"query": _search_query,
		"filter": _build_query_filter(),
		"sort": _era_sort if _tab == "eras" else ("newest" if _tab == "wars" else ""),
	}
	if _loc != null:
		opts["locale"] = _loc.active_locale()
	var payload: Dictionary = GameQuery.world_ledgers(_session, _tab, opts)
	if _tab == "eras":
		_refresh_era_metadata(payload)
	elif _tab == "wars":
		_refresh_scrubber_bounds(payload)
	var items_arr: Array = Array(payload.get("items", []))
	if _tab == "eras" and _cause_event_id_filter != "":
		var exact_matches: Array = _filter_items_by_event_id(items_arr, _cause_event_id_filter)
		if exact_matches.is_empty() and items_arr.size() != 1:
			var lookup_opts: Dictionary = opts.duplicate(true)
			lookup_opts["page"] = 1
			lookup_opts["page_size"] = 50
			lookup_opts["query"] = _cause_event_id_filter
			var lookup_res: Dictionary = GameQuery.world_ledgers(_session, "eras", lookup_opts)
			var lookup_items: Array = Array(lookup_res.get("items", []))
			exact_matches = _filter_items_by_event_id(lookup_items, _cause_event_id_filter)
			if exact_matches.is_empty() and not lookup_items.is_empty():
				exact_matches = lookup_items
		if not exact_matches.is_empty():
			items_arr = exact_matches
			payload["items"] = items_arr
			payload["total"] = items_arr.size()
			payload["total_pages"] = 1
	_last_payload = payload
	_total_items = int(payload.get("total", 0))
	_total_pages = int(payload.get("total_pages", 0))
	if _total_pages > 0 and _page > _total_pages:
		_page = _total_pages
		opts["page"] = _page
		payload = GameQuery.world_ledgers(_session, _tab, opts)
		items_arr = Array(payload.get("items", []))
		_last_payload = payload
		_total_items = int(payload.get("total", 0))
		_total_pages = int(payload.get("total_pages", 0))

	_update_tab_banner(str(_total_items))
	_render_rows(items_arr)
	_update_pagination_ui()
	_sync_back_button()
	if restore_anchor != "" and _row_anchors.has(restore_anchor):
		var target_ctl: Control = _row_anchors[restore_anchor] as Control
		if target_ctl != null and is_instance_valid(target_ctl):
			_scroll.set_deferred("scroll_vertical", int(target_ctl.position.y))
	elif restore_scroll > 0 and _pending_new_entries > 0:
		_scroll.set_deferred("scroll_vertical", restore_scroll)


static func _filter_items_by_event_id(items: Array, target_id: String) -> Array:
	var out: Array = []
	var norm_id: String = target_id.strip_edges()
	if norm_id == "":
		return out
	for raw_it in items:
		if not (raw_it is Dictionary):
			continue
		var d: Dictionary = raw_it as Dictionary
		if (
			str(d.get("event_id", "")).strip_edges() == norm_id
			or str(d.get("source_id", "")).strip_edges() == norm_id
			or str(d.get("era_id", "")).strip_edges() == norm_id
			or str(d.get("id", "")).strip_edges() == norm_id
			or str(d.get("cause_ref", "")).strip_edges() == norm_id
		):
			out.append(d)
	return out


## Pinned Fast-Forward Reading: records [param count] newly arrived chronicle entries while holding
## the reader's current scroll position anchored by top visible event ID and showing a `"+N new entries"` badge.
func notify_new_entries(count: int) -> void:
	if count <= 0:
		return
	if _pending_new_entries == 0:
		_capture_scroll_anchor()
	_pending_new_entries += count
	_sync_new_entries_badge()


## True while the World Legends window is open and visible.
func is_open() -> bool:
	return _is_open and visible


## Closes the World Legends window cleanly and emits [signal closed].
func close_window() -> void:
	if not _is_open and not visible:
		return
	_is_open = false
	visible = false
	closed.emit()


## Returns the active ledger tab identifier (`"eras"`, `"wars"`, `"dynasties"`, or `"artifacts"`).
func active_tab() -> String:
	return _tab


## Returns the currently displayed 1-based page number.
func current_page() -> int:
	return _page


## Returns the count of buffered fast-forward entries awaiting refresh on the jump-to-top badge.
func pending_new_entries() -> int:
	return _pending_new_entries


## Returns the number of saved navigation frames on the causal Back stack.
func back_stack_depth() -> int:
	return _back_stack.size()


## Pops the top causal Back frame and restores exact `(tab, search, filter, page, scroll, focus)`.
func navigate_back() -> bool:
	if _back_stack.is_empty():
		return false
	if _is_busy():
		return false
	var snap: Dictionary = _back_stack.pop_back() as Dictionary
	_tab = str(snap.get("tab", "eras"))
	_search_query = str(snap.get("query", ""))
	_cause_event_id_filter = str(snap.get("cause_event_id", ""))
	if _search_edit != null and is_instance_valid(_search_edit):
		_search_edit.text = _search_query
	_sub_filter = str(snap.get("sub_filter", "all"))
	_era_sort = str(snap.get("era_sort", "newest"))
	_arc_family_filter = str(snap.get("arc_family_filter", ""))
	_arc_stage_filter = clampi(int(snap.get("arc_stage_filter", 0)), 0, 4)
	_arc_sort = str(snap.get("arc_sort", "stage"))
	var yr_v: Variant = snap.get("era_year_range", {})
	_era_year_range = (yr_v as Dictionary).duplicate(true) if yr_v is Dictionary else {}
	_page = maxi(1, int(snap.get("page", 1)))
	var saved_scroll: int = maxi(0, int(snap.get("scroll_y", 0)))
	var saved_focus_id: String = str(snap.get("focus_id", ""))
	_pinned_event_id = ""
	_pinned_scroll_y = 0
	if _can_refresh_current_tab():
		refresh_from_session(_session)
	_scroll.set_deferred("scroll_vertical", saved_scroll)
	if saved_focus_id != "" and _row_anchors.has(saved_focus_id):
		var fctl: Control = _row_anchors[saved_focus_id] as Control
		if fctl != null and is_instance_valid(fctl) and fctl.focus_mode != Control.FOCUS_NONE:
			fctl.call_deferred("grab_focus")
	_sync_back_button()
	return true


## Programmatically updates the diacritic-insensitive search query and reloads page 1.
func set_search_query(q: String) -> void:
	_search_query = q.strip_edges()
	if _search_edit != null and is_instance_valid(_search_edit) and _search_edit.text != _search_query:
		_search_edit.text = _search_query
	_page = 1
	if _session != null or (_tab == "arcs" and (_active_arcs_provider.is_valid() or _use_external_arcs_dto)):
		refresh_from_session(_session)


## Returns the active read-only year on the Borders Over the Centuries scrubber.
func border_scrubber_year() -> int:
	return _scrubber_year


## Returns the active read-only season (`0..3`) on the Borders Over the Centuries scrubber.
func border_scrubber_season() -> int:
	return _scrubber_season


## Moves the read-only Borders Over the Centuries scrubber to [param year], [param season] and emits
## [signal border_scrubber_changed] without mutating any session state.
func set_border_scrubber(year: int, season: int = 0) -> void:
	var cy: int = clampi(year, _scrubber_min_year, maxi(_scrubber_min_year, _scrubber_max_year))
	var cs: int = clampi(season, 0, 3)
	_scrubber_year = cy
	_scrubber_season = cs
	_sync_scrubber_controls()
	border_scrubber_changed.emit(_scrubber_year, _scrubber_season)


## Refreshes all localized chrome and ledger rows in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	_refresh_chrome_texts()
	if _is_open and _can_refresh_current_tab():
		refresh_from_session(_session)


# --- Localization & Icon Helpers -------------------------------------------------


func _loc_ref() -> Loc:
	return _loc if _loc != null else HudReadouts.default_loc()


func _t(key: String, fallback: String, params: Dictionary = {}) -> String:
	var l: Loc = _loc_ref()
	if l != null:
		if l.has_key(key):
			return l.t(key, params)
		return l.substitute_tokens(fallback, params) if not params.is_empty() else fallback
	var out: String = fallback
	for pk in params:
		out = out.replace("{%s}" % str(pk), str(params[pk]))
	return out


func _gl(record_id: String, fallback: String, params: Dictionary = {}, field: String = "name") -> String:
	var l: Loc = _loc_ref()
	if l != null and record_id != "":
		var hit: String = l.resolve_optional_data("grand_sim_ledger", record_id, field)
		if hit != "":
			return l.substitute_tokens(hit, params) if not params.is_empty() else hit
	var tpl: String = fallback
	if l != null:
		if l.active_locale() == Loc.PSEUDO_LOCALE:
			tpl = l.pseudo_transform(tpl)
		if not params.is_empty():
			return l.substitute_tokens(tpl, params)
		return tpl
	for pk in params:
		tpl = tpl.replace("{%s}" % str(pk), str(params[pk]))
	return tpl


func _is_vi() -> bool:
	var l: Loc = _loc_ref()
	return l != null and l.active_locale() == "vi"


static func _load_png_cached(res_path: String) -> Texture2D:
	if res_path == "":
		return null
	if _art_cache.has(res_path):
		return _art_cache[res_path] as Texture2D
	var loaded: Texture2D = null
	if ResourceLoader.exists(res_path, "Texture2D"):
		loaded = load(res_path) as Texture2D
	if loaded == null and FileAccess.file_exists(res_path):
		var img: Image = Image.load_from_file(ProjectSettings.globalize_path(res_path))
		if img != null and not img.is_empty():
			loaded = ImageTexture.create_from_image(img)
	if loaded != null:
		_art_cache[res_path] = loaded
	return loaded


static func _banner_tex(banner_name: String) -> Texture2D:
	if banner_name == "":
		return null
	return _load_png_cached("res://assets/art/ui_banners/%s.png" % banner_name)


static func _scrim_texture() -> GradientTexture2D:
	if _banner_scrim_tex == null:
		var grad := Gradient.new()
		grad.colors = PackedColorArray([Color(0.06, 0.03, 0.02, 0.08), Color(0.06, 0.03, 0.02, 0.88)])
		grad.offsets = PackedFloat32Array([0.0, 1.0])
		_banner_scrim_tex = GradientTexture2D.new()
		_banner_scrim_tex.gradient = grad
		_banner_scrim_tex.width = 4
		_banner_scrim_tex.height = 64
		_banner_scrim_tex.fill_from = Vector2(0.5, 0.0)
		_banner_scrim_tex.fill_to = Vector2(0.5, 1.0)
	return _banner_scrim_tex


static func _ui_tex(ids: Array) -> Texture2D:
	for raw_sid in ids:
		var sid: String = str(raw_sid)
		var t: Texture2D = UiSymbols.tex(sid)
		if t != null:
			return t
		var direct: Texture2D = _load_png_cached("res://assets/icons/ui/%s.png" % sid)
		if direct != null:
			return direct
	return null


static func _make_medallion_socket(ids: Array, px: float = 36.0, ctl_name: String = "MedallionSocket") -> PanelContainer:
	var sock := PanelContainer.new()
	sock.name = ctl_name
	sock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sock.add_theme_stylebox_override(
		&"panel", _UI.sb(Color("#24150E"), Illustrated.BRASS_DIM, 1, 4, 2.0, 2.0)
	)
	var t: Texture2D = _ui_tex(ids)
	var tr := _UI.tex_rect(
		sock,
		t if t != null else PlaceholderArt.texture(),
		Vector2(px, px),
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
		"MedallionIcon"
	)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return sock


static func _era_medallion_ids(e: Dictionary) -> Array:
	var kind_s: String = str(e.get("kind", "")).to_lower()
	var ev_type: String = str(e.get("event_type", e.get("type", ""))).to_lower()
	var combined: String = kind_s + " " + ev_type
	if combined.contains("death") or combined.contains("fall") or combined.contains("execution"):
		return ["medallion_legend_death", "badge_cat_death", "badge_cat_era"]
	if combined.contains("war") or combined.contains("duel") or combined.contains("battle") or combined.contains("siege") or combined.contains("raid"):
		return ["medallion_battle_clash", "badge_war_banner", "badge_cat_duel"]
	if combined.contains("breakthrough") or combined.contains("ascension") or combined.contains("tribulation"):
		return ["medallion_breakthrough", "badge_cat_realm", "badge_cat_era"]
	if combined.contains("artifact") or combined.contains("relic") or combined.contains("treasure") or combined.contains("forge") or combined.contains("item_"):
		return ["medallion_relic_spark", "badge_cat_relic", "badge_cat_era"]
	if combined.contains("sect") or combined.contains("headship") or combined.contains("pact") or combined.contains("council") or combined.contains("compact"):
		return ["medallion_sect_politics", "win_sect", "badge_cat_era"]
	if combined.contains("divine") or combined.contains("intervention") or combined.contains("edict"):
		return ["medallion_divine_decree", "seal_thien_dao", "badge_cat_era"]
	return ["medallion_world_happenings", "badge_cat_era", "badge_biography_scroll"]


static func _make_stage_track(stage_i: int, climax: bool, aid: String) -> HBoxContainer:
	var track := HBoxContainer.new()
	track.name = "ArcStageTrack_" + aid
	track.add_theme_constant_override(&"separation", 2)
	track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	const ROMANS := ["I", "II", "III", "IV"]
	for i in 4:
		var lit: bool = (i + 1) <= stage_i
		var is_climax_pip: bool = climax and (i + 1) == stage_i
		var bg: Color = (
			Illustrated.CINNABAR
			if is_climax_pip
			else (Color("#5E3D1E") if lit else Color("#CBB994"))
		)
		var bd: Color = (
			Color("#F0C86B")
			if is_climax_pip
			else (Illustrated.BRASS if lit else Color(Illustrated.SEPIA, 0.55))
		)
		var pip := PanelContainer.new()
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pip.custom_minimum_size = Vector2(20.0, 18.0)
		pip.add_theme_stylebox_override(&"panel", _UI.sb(bg, bd, 1, 2, 3.0, 0.0))
		var pl := Label.new()
		pl.text = ROMANS[i]
		pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		pl.add_theme_font_size_override(&"font_size", 10)
		pl.add_theme_color_override(&"font_color", Color("#FFF4D4") if lit else Color("#6C5840"))
		pip.add_child(pl)
		track.add_child(pip)
		if i < 3:
			var dash := ColorRect.new()
			dash.mouse_filter = Control.MOUSE_FILTER_IGNORE
			dash.custom_minimum_size = Vector2(6.0, 2.0)
			dash.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			dash.color = Illustrated.BRASS if (i + 1) < stage_i else Color(Illustrated.SEPIA, 0.45)
			track.add_child(dash)
	return track


static func _set_btn_icon(btn: Button, ids: Array, px: int = 16) -> void:
	if btn == null:
		return
	var t: Texture2D = _ui_tex(ids)
	if t != null:
		btn.icon = t
		btn.add_theme_constant_override(&"icon_max_width", px)
		btn.add_theme_constant_override(&"h_separation", 5)


func _season_name(season_idx: int) -> String:
	var s: int = posmod(season_idx, 4)
	var l: Loc = _loc_ref()
	if l != null and l.fmt != null:
		var fmt_s: String = l.fmt.season_name(s)
		if fmt_s != "":
			return fmt_s
	const KEYS := ["ui.season.spring", "ui.season.summer", "ui.season.autumn", "ui.season.winter"]
	const EN := ["Spring", "Summer", "Autumn", "Winter"]
	const VI := ["Xuân", "Hạ", "Thu", "Đông"]
	return _t(KEYS[s], VI[s] if _is_vi() else EN[s])


func _format_snapshot_date(yr: int, season_idx: int) -> String:
	var s_name: String = _season_name(season_idx)
	var l: Loc = _loc_ref()
	var loc_code: String = l.active_locale().to_lower() if l != null else "en"
	if loc_code.begins_with("vi"):
		return "%s, năm %d" % [s_name, yr]
	if loc_code.begins_with("zh"):
		return "%d年%s" % [yr, s_name]
	return "%s, Y%d" % [s_name, yr]


func _format_year_season(yr: int, season_idx: int) -> String:
	return _t("ui.legends.year_season", "Y{year} {season}", {"year": yr, "season": _season_name(season_idx)})


# --- Static Shell Construction ---------------------------------------------------


func _build_shell() -> void:
	_frame = PanelContainer.new()
	_frame.name = "WorldLegendsFrame"
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame.add_theme_stylebox_override(&"panel", Illustrated.box(Color("#2A1A12"), Illustrated.BRASS, 2, 10.0, 4))
	add_child(_frame)

	var root := _UI.vbox(_frame, 6, "WorldLegendsRoot", true)
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL

	# 1. Header Strip (Back, Icon + Title, Snapshot Date, +N New Entries badge, Close)
	var hrow := _UI.hbox(root, 8, "LegendsHeaderRow", true)
	_back_btn = _UI.btn(hrow, "Back", func(): navigate_back(), "LegendsBackBtn", &"", Vector2(66, 30), null, true)
	_UI.style_chrome_btn(_back_btn, Vector2(66, 30), true)

	var title_ic_tex: Texture2D = _ui_tex(["badge_world_legends", "badge_biography_scroll", "win_news"])
	if title_ic_tex != null:
		var tic: TextureRect = _UI.tex_rect(
			hrow, title_ic_tex, Vector2(20, 20), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "LegendsTitleIcon"
		)
		tic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tic.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_title_lbl = _UI.lbl(hrow, "World Legends", 16, Illustrated.BONE, false, &"WoodHeading", "LegendsTitleLabel", true)
	_title_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_title_lbl.clip_text = true
	_title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	var snap_pill := _UI.panel(
		hrow,
		_UI.sb(Color("#352117"), Illustrated.BRASS_DIM, 1, 3, 8.0, 3.0),
		"LegendsSnapshotPill"
	)
	snap_pill.size_flags_horizontal = Control.SIZE_SHRINK_END
	snap_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_snapshot_lbl = _UI.lbl(snap_pill, "", 12, Illustrated.BRASS, false, &"WoodRowLabel", "LegendsSnapshotLabel")
	_snapshot_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_snapshot_lbl.clip_text = false

	_new_entries_btn = _UI.btn(
		hrow,
		"+0 new entries",
		_on_jump_new_entries_pressed,
		"NewEntriesBadge",
		&"",
		Vector2(0, 28)
	)
	_new_entries_btn.visible = false
	var nsb := _UI.sb(Color("#4D301C"), Illustrated.BRASS, 1, 4, 10.0, 3.0)
	_UI.apply_btn_styles(
		_new_entries_btn,
		nsb,
		_UI.sb_dup(nsb, Color("#5E3B23"), Color("#F5D684")),
		_UI.sb_dup(nsb, Color("#3A2314"), Illustrated.BRASS),
		null,
		true,
		{"all": Color("#FFF4D8")},
		12
	)

	_close_btn = _UI.btn(hrow, "Close", close_window, "LegendsCloseBtn", &"", Vector2(64, 30))
	_UI.style_chrome_btn(_close_btn, Vector2(64, 30), false)

	# 2. Tab Bar (6 Ledger Tabs via R-3 WindowUiHelpers.tab_strip() SSOT — zero clipped tabs at 720p)
	var tab_icons := {
		"eras": ["badge_cat_era", "badge_biography_scroll", "win_news"],
		"wars": ["badge_war_banner", "badge_combat_jian", "status_combat"],
		"dynasties": ["win_sect", "sect_members"],
		"artifacts": ["badge_cat_relic", "win_inventory"],
		"arcs": ["seal_thien_dao", "badge_observer_eye", "win_news"],
		"ledger": ["badge_world_legends", "medal_rank_1_gold", "win_rankings"],
	}
	var tab_specs: Array = []
	for tid in TABS:
		var ic_tex: Texture2D = _ui_tex(tab_icons[tid])
		tab_specs.append({
			"id": tid,
			"label": _tab_button_label(tid),
			"name": "LegendsTab_" + tid,
			"icon": ic_tex,
			"tip": _tab_title(tid),
		})
	_tab_row = _UI.tab_strip(root, tab_specs, _tab, _on_tab_clicked, true)
	_tab_row.name = "LegendsTabBar"
	var raw_tmap: Dictionary = Dictionary(_tab_row.get_meta(&"tab_buttons", {}))
	for tid in TABS:
		var tb: Button = raw_tmap.get(tid, null) as Button
		if tb != null:
			tb.clip_text = false
			tb.add_theme_font_size_override(&"font_size", 12)
			_tab_buttons[tid] = tb

	# 2b. Illustrated Tab Header Banner (76 px painted banner + bottom scrim + gilt title & live count pill)
	_banner_panel = PanelContainer.new()
	_banner_panel.name = "LegendsTabBanner"
	_banner_panel.clip_contents = true
	_banner_panel.custom_minimum_size = Vector2(0.0, 76.0)
	_banner_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_banner_panel.add_theme_stylebox_override(
		&"panel", _UI.sb(Color("#1A110B"), Illustrated.BRASS, 2, 3, 0.0, 0.0)
	)
	root.add_child(_banner_panel)

	var b_host := Control.new()
	b_host.name = "BannerArtHost"
	b_host.clip_contents = true
	b_host.custom_minimum_size = Vector2(0.0, 72.0)
	b_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_panel.add_child(b_host)

	_banner_art = TextureRect.new()
	_banner_art.name = "BannerArtTex"
	_banner_art.texture = _banner_tex("observer_chronicle_header")
	_banner_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_banner_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_banner_art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_banner_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b_host.add_child(_banner_art)

	var b_scrim := TextureRect.new()
	b_scrim.name = "BannerScrim"
	b_scrim.texture = _scrim_texture()
	b_scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	b_scrim.stretch_mode = TextureRect.STRETCH_SCALE
	b_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b_scrim.anchor_left = 0.0
	b_scrim.anchor_right = 1.0
	b_scrim.anchor_top = 0.28
	b_scrim.anchor_bottom = 1.0
	b_scrim.offset_left = 0.0
	b_scrim.offset_right = 0.0
	b_scrim.offset_top = 0.0
	b_scrim.offset_bottom = 0.0
	b_host.add_child(b_scrim)

	var b_pad := MarginContainer.new()
	b_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b_pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b_pad.add_theme_constant_override(&"margin_left", 12)
	b_pad.add_theme_constant_override(&"margin_right", 12)
	b_pad.add_theme_constant_override(&"margin_bottom", 7)
	b_host.add_child(b_pad)

	var b_row := HBoxContainer.new()
	b_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	b_row.size_flags_vertical = Control.SIZE_SHRINK_END
	b_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b_row.add_theme_constant_override(&"separation", 8)
	b_pad.add_child(b_row)

	_banner_title_lbl = Label.new()
	_banner_title_lbl.name = "BannerTabTitle"
	_banner_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_banner_title_lbl.clip_text = true
	_banner_title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_banner_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_title_lbl.add_theme_font_size_override(&"font_size", 17)
	_banner_title_lbl.add_theme_color_override(&"font_color", Color("#FFF3D0"))
	_banner_title_lbl.add_theme_color_override(&"font_outline_color", Color("#140B07"))
	_banner_title_lbl.add_theme_constant_override(&"outline_size", 3)
	b_row.add_child(_banner_title_lbl)

	_banner_count_pill = PanelContainer.new()
	_banner_count_pill.name = "BannerCountPill"
	_banner_count_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_banner_count_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_count_pill.add_theme_stylebox_override(&"panel", _UI.sb(Color("#2A1A12", 0.92), Illustrated.BRASS, 1, 4, 8.0, 2.0))
	_banner_count_pill.visible = false
	b_row.add_child(_banner_count_pill)

	_banner_count_lbl = Label.new()
	_banner_count_lbl.name = "BannerCountLabel"
	_banner_count_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_count_lbl.add_theme_font_size_override(&"font_size", 12)
	_banner_count_lbl.add_theme_color_override(&"font_color", Illustrated.BRASS)
	_banner_count_pill.add_child(_banner_count_lbl)

	# 3. Era Century Density Sparkline (Eras tab only)
	_sparkline_box = _UI.panel(
		root,
		Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 6.0, 3),
		"CenturySparklinePanel",
		true
	)
	var sp_col := _UI.vbox(_sparkline_box, 3, "CenturySparklineBox", true)
	var sp_head := _UI.hbox(sp_col, 6, "CenturySparklineHead", true)
	var sp_title := _UI.lbl(
		sp_head, "CENTURY DENSITY", 11, Illustrated.GILT, false, &"RowLabel", "CenturySparklineTitle"
	)
	sp_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sparkline_hint = _UI.lbl(
		sp_head, "", 11, Color(Illustrated.INK, 0.78), false, &"RowLabel", "CenturySparklineHint", true
	)
	_sparkline_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_sparkline = CenturySparkline.new()
	_sparkline.name = "CenturySparkline"
	_sparkline.century_selected.connect(_on_sparkline_century_selected)
	sp_col.add_child(_sparkline)

	# 4. Search, Sort & Era Jump Toolbar
	_tool_row = _UI.hbox(root, 6, "LegendsToolbarRow", true)
	var tool_row: HBoxContainer = _tool_row
	var search_ic_tex: Texture2D = _ui_tex(["badge_search_lens", "badge_biography_scroll", "win_wiki"])
	if search_ic_tex != null:
		var sic: TextureRect = _UI.tex_rect(
			tool_row, search_ic_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "LegendsSearchIcon"
		)
		sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sic.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_search_edit = LineEdit.new()
	_search_edit.name = "LegendsSearchInput"
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_edit.custom_minimum_size = Vector2(140.0, 32.0)
	_search_edit.clear_button_enabled = true
	_search_edit.text_changed.connect(_on_search_changed)
	tool_row.add_child(_search_edit)

	_sort_box = _UI.hbox(tool_row, 2, "EraSortToggle")
	_sort_newest_btn = _UI.btn(
		_sort_box,
		"Newest",
		func(): _on_era_sort_selected("newest"),
		"EraSortNewestBtn",
		&"",
		Vector2(62, 30)
	)
	_sort_oldest_btn = _UI.btn(
		_sort_box,
		"Oldest",
		func(): _on_era_sort_selected("oldest"),
		"EraSortOldestBtn",
		&"",
		Vector2(58, 30)
	)

	_era_jump_opt = OptionButton.new()
	_era_jump_opt.name = "EraJumpOption"
	_era_jump_opt.custom_minimum_size = Vector2(165.0, 30.0)
	_era_jump_opt.clip_text = true
	_era_jump_opt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_era_jump_opt.get_popup().max_size = Vector2i(360, 320)
	_era_jump_opt.item_selected.connect(_on_era_jump_selected)
	tool_row.add_child(_era_jump_opt)

	# 5. Sub-filter Row
	_filter_row = _UI.hflow(root, 6, 4, "LegendsFilterRow")
	_filter_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	# 5b. Live Dramas (Tab 5) Filter & Sort Toolbar (wraps cleanly at compact 1280x720 widths)
	_arcs_toolbar = _UI.hflow(root, 6, 4, "LegendsArcsToolbar")
	_arcs_toolbar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_arcs_toolbar.visible = false

	_arc_family_opt = OptionButton.new()
	_arc_family_opt.name = "ArcFamilyOption"
	_arc_family_opt.custom_minimum_size = Vector2(128.0, 32.0)
	_arc_family_opt.clip_text = true
	_arc_family_opt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_arc_family_opt.get_popup().max_size = Vector2i(300, 320)
	_arc_family_opt.item_selected.connect(_on_arc_family_selected)
	_arcs_toolbar.add_child(_arc_family_opt)

	_arc_stage_opt = OptionButton.new()
	_arc_stage_opt.name = "ArcStageOption"
	_arc_stage_opt.custom_minimum_size = Vector2(118.0, 32.0)
	_arc_stage_opt.clip_text = true
	_arc_stage_opt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_arc_stage_opt.get_popup().max_size = Vector2i(260, 260)
	_arc_stage_opt.item_selected.connect(_on_arc_stage_selected)
	_arcs_toolbar.add_child(_arc_stage_opt)

	_arc_sort_opt = OptionButton.new()
	_arc_sort_opt.name = "ArcSortOption"
	_arc_sort_opt.custom_minimum_size = Vector2(138.0, 32.0)
	_arc_sort_opt.clip_text = true
	_arc_sort_opt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_arc_sort_opt.get_popup().max_size = Vector2i(280, 220)
	_arc_sort_opt.item_selected.connect(_on_arc_sort_selected)
	_arcs_toolbar.add_child(_arc_sort_opt)

	_arc_count_lbl = _UI.lbl(
		_arcs_toolbar, "", 12, Illustrated.BRASS, false, &"WoodRowLabel", "ArcActiveCountLabel"
	)
	_arc_count_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	# 6. Borders Over the Centuries Scrubber (Wars tab only, read-only)
	_scrubber_box = _UI.panel(
		root,
		Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 8.0, 3),
		"BordersScrubberPanel",
		true
	)
	_scrubber_box.visible = false
	var sc_col := _UI.vbox(_scrubber_box, 4, "BordersScrubberCol", true)
	var sc_hdr := _UI.hbox(sc_col, 8, "BordersScrubberHeader", true)
	var sc_ic: Texture2D = _ui_tex(["badge_observer_eye", "win_provinces", "win_places"])
	if sc_ic != null:
		var sic2: TextureRect = _UI.tex_rect(
			sc_hdr, sc_ic, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "BordersScrubberIcon"
		)
		sic2.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sic2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.lbl(
		sc_hdr,
		"BORDERS OVER THE CENTURIES",
		12,
		Illustrated.GILT,
		false,
		&"RowLabel",
		"BordersScrubberTitle"
	)
	_scrubber_readout = _UI.lbl(
		sc_hdr, "Y1200", 12, Illustrated.INK, false, &"HeadingLabel", "BordersScrubberReadout", true
	)
	_scrubber_readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	var sc_ctrl := _UI.hbox(sc_col, 8, "BordersScrubberControls", true)
	var prev_y_btn := _UI.btn(
		sc_ctrl,
		"-1Y",
		func(): set_border_scrubber(_scrubber_year - 1, _scrubber_season),
		"BorderPrevYearBtn",
		&"",
		Vector2(44, 28)
	)
	_UI.style_wood_btn(prev_y_btn, true)
	_scrubber_slider = HSlider.new()
	_scrubber_slider.name = "BorderYearSlider"
	_scrubber_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scrubber_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_scrubber_slider.min_value = 1200.0
	_scrubber_slider.max_value = 1200.0
	_scrubber_slider.step = 1.0
	_scrubber_slider.value = 1200.0
	_scrubber_slider.value_changed.connect(_on_scrubber_slider_changed)
	sc_ctrl.add_child(_scrubber_slider)

	var next_y_btn := _UI.btn(
		sc_ctrl,
		"+1Y",
		func(): set_border_scrubber(_scrubber_year + 1, _scrubber_season),
		"BorderNextYearBtn",
		&"",
		Vector2(44, 28)
	)
	_UI.style_wood_btn(next_y_btn, true)

	_scrubber_season_opt = OptionButton.new()
	_scrubber_season_opt.name = "BorderSeasonOption"
	_scrubber_season_opt.custom_minimum_size = Vector2(96.0, 28.0)
	_scrubber_season_opt.item_selected.connect(_on_scrubber_season_selected)
	sc_ctrl.add_child(_scrubber_season_opt)

	# 7. Scrollable Chronicle Body
	var ground_panel := _UI.panel(
		root,
		Illustrated.recess(Illustrated.GROUND, Illustrated.SEPIA, 1, 6.0, 3),
		"LegendsBodyGround",
		true
	)
	ground_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll = ScrollContainer.new()
	_scroll.name = "LegendsScroll"
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	ground_panel.add_child(_scroll)
	_list_box = _UI.vbox(_scroll, 6, "LegendsListBox", true)
	_UI.add_scroll_fade(_scroll, Illustrated.GROUND)

	# 8. Pagination Footer Bar
	_pag_bar = _UI.hbox(root, 10, "LegendsPaginationBar", true)
	_prev_btn = _UI.btn(_pag_bar, "Prev", _on_prev_page, "LegendsPrevPageBtn", &"", Vector2(84, 30), null, true)
	_UI.style_wood_btn(_prev_btn, true)
	_page_lbl = _UI.lbl(_pag_bar, "", 12, Illustrated.BONE, false, &"WoodRowLabel", "LegendsPageLabel", true)
	_page_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_page_lbl.accessibility_live = AccessibilityServer.LIVE_POLITE
	_next_btn = _UI.btn(_pag_bar, "Next", _on_next_page, "LegendsNextPageBtn", &"", Vector2(84, 30), null, true)
	_UI.style_wood_btn(_next_btn, true)

	_refresh_chrome_texts()


func _refresh_chrome_texts() -> void:
	if _title_lbl != null:
		_title_lbl.text = _t("ui.legends.title", "World Legends — Thiên Hạ Sử Ký")
	if _back_btn != null:
		_back_btn.text = _t("ui.common.back", "Back")
		TooltipLayer.set_tip(_back_btn, _t("ui.legends.back_tip", "Return to previous chronicle tab, filter, scroll position, and focus."))
	if _close_btn != null:
		_close_btn.text = _t("ui.common.close", "Close")
		TooltipLayer.set_tip(_close_btn, _t("ui.legends.close_tip", "Close World Legends"))
	if _search_edit != null:
		_search_edit.placeholder_text = _t("ui.legends.search_placeholder", "Search names, sects, places, relics...")
		_search_edit.accessibility_name = _t("ui.legends.search_a11y", "Search World Legends")
		TooltipLayer.set_tip(_search_edit, _t("ui.legends.search_tip", "Diacritic-insensitive search across chronicles."))
	if _era_jump_opt != null:
		_era_jump_opt.accessibility_name = _t("ui.legends.era_jump_a11y", "Jump to Era")
		TooltipLayer.set_tip(_era_jump_opt, _t("ui.legends.era_jump_tip", "Filter timeline to a specific historical era."))
	if _sparkline != null:
		TooltipLayer.set_tip(_sparkline, {"title": _t("ui.legends.sparkline_title", "Century Density"), "summary": _t("ui.legends.sparkline_tip", "Click any century bar to jump directly to that era's chronicles.")})
	if _sparkline_hint != null:
		_sparkline_hint.text = _t("ui.legends.sparkline_click_hint", "Click a century bar to filter")
	if _scrubber_slider != null:
		TooltipLayer.set_tip(_scrubber_slider, {"title": _t("ui.legends.borders_scrubber_title", "Borders Over the Centuries"), "summary": _t("ui.legends.borders_scrubber_tip", "Read-only historical map border preview. Never alters world state.")})
	if _scrubber_season_opt != null:
		var keep_s: int = _scrubber_season
		_scrubber_season_opt.clear()
		for i in 4:
			_scrubber_season_opt.add_item(_season_name(i), i)
		_scrubber_season_opt.select(clampi(keep_s, 0, 3))
	for tid in TABS:
		var tb: Button = _tab_buttons.get(tid, null) as Button
		if tb != null:
			tb.text = _tab_button_label(tid)
			TooltipLayer.set_tip(tb, _tab_title(tid))
	if _prev_btn != null:
		_prev_btn.text = _t("ui.legends.prev", "Prev")
	if _next_btn != null:
		_next_btn.text = _t("ui.legends.next", "Next")
	if _sort_newest_btn != null:
		_sort_newest_btn.text = _t("ui.legends.sort_newest", "Newest")
		TooltipLayer.set_tip(_sort_newest_btn, _t("ui.legends.sort_newest_tip", "Show most recent chronicles first."))
	if _sort_oldest_btn != null:
		_sort_oldest_btn.text = _t("ui.legends.sort_oldest", "Oldest")
		TooltipLayer.set_tip(_sort_oldest_btn, _t("ui.legends.sort_oldest_tip", "Show earliest chronicles first."))
	_sync_sort_buttons()
	_sync_arcs_toolbar_controls()
	_sync_new_entries_badge()
	_sync_scrubber_controls()


func _sync_sort_buttons() -> void:
	if _sort_newest_btn != null:
		_UI.style_tab_active(_sort_newest_btn, _era_sort == "newest", 6.0, 2.0, false)
	if _sort_oldest_btn != null:
		_UI.style_tab_active(_sort_oldest_btn, _era_sort == "oldest", 6.0, 2.0, false)


func _on_era_sort_selected(sort_dir: String) -> void:
	var norm: String = "oldest" if sort_dir == "oldest" else "newest"
	if _era_sort == norm:
		return
	if _is_busy():
		return
	_era_sort = norm
	_page = 1
	_pinned_event_id = ""
	_sync_sort_buttons()
	if _session != null:
		refresh_from_session(_session)
	if _scroll != null:
		_scroll.scroll_vertical = 0


func _tab_title(tid: String) -> String:
	match tid:
		"eras":
			return _t("ui.legends.tab.eras", "Era Timeline")
		"wars":
			return _t("ui.legends.tab.wars", "Wars & Treaties")
		"dynasties":
			return _t("ui.legends.tab.dynasties", "Sect Dynasties")
		"artifacts":
			return _t("ui.legends.tab.artifacts", "Artifact Provenance")
		"arcs":
			return _t("ui.arcs.tab_title", "Live Dramas")
		"ledger":
			return _gl("tab_ledger", "World Ledger")
	return tid.capitalize()


func _is_compact_tabs() -> bool:
	if size.x > 1.0:
		return size.x < 860.0
	if is_inside_tree():
		var vp: Viewport = get_viewport()
		if vp != null:
			return vp.get_visible_rect().size.x < 1440.0
	return false


func _tab_button_label(tid: String) -> String:
	if _is_compact_tabs():
		match tid:
			"eras":
				return _t("ui.legends.tab.eras_short", "Eras")
			"wars":
				return _t("ui.legends.tab.wars_short", "Wars")
			"dynasties":
				return _t("ui.legends.tab.dynasties_short", "Dynasties")
			"artifacts":
				return _t("ui.legends.tab.artifacts_short", "Artifacts")
			"arcs":
				return _t("ui.arcs.tab_short", "Dramas")
			"ledger":
				return _gl("tab_ledger", "Ledger", {}, "short_name")
	return _tab_title(tid)


func _sync_tab_labels_for_width() -> void:
	for tid in TABS:
		var tb: Button = _tab_buttons.get(tid, null) as Button
		if tb != null and is_instance_valid(tb):
			tb.text = _tab_button_label(tid)
			TooltipLayer.set_tip(tb, _tab_title(tid))


func _arc_family_label(family_id: String) -> String:
	var fam: String = family_id.strip_edges().to_lower()
	if fam == "":
		return ""
	const _ARC_FAMILY_KEYS := {
		"blood_vendetta": "ui.arcs.family_blood_vendetta",
		"forbidden_bond": "ui.arcs.family_forbidden_bond",
		"relic_scramble": "ui.arcs.family_relic_scramble",
		"mentor_betrayal": "ui.arcs.family_mentor_betrayal",
		"prodigy_rivalry": "ui.arcs.family_prodigy_rivalry",
		"sect_schism": "ui.arcs.family_sect_schism",
		"fallen_sect_revival": "ui.arcs.family_fallen_sect_revival",
		"hermit_inheritance": "ui.arcs.family_hermit_inheritance",
	}
	var fallback: String = str(ARC_FAMILY_FALLBACKS.get(fam, fam.replace("_", " ").capitalize()))
	var key: String = str(_ARC_FAMILY_KEYS.get(fam, ""))
	if key == "":
		return fallback
	return _t(key, fallback)


func _sync_arcs_toolbar_controls() -> void:
	if _arc_family_opt == null or _arc_stage_opt == null or _arc_sort_opt == null:
		return
	_syncing_arc_controls = true
	_arc_family_opt.clear()
	_arc_family_opt.add_item(_t("ui.arcs.filter_all_families", "All Families"), 0)
	var sel_fam: int = 0
	for i in ARC_FAMILIES.size():
		var fid: String = ARC_FAMILIES[i]
		_arc_family_opt.add_item(_arc_family_label(fid), i + 1)
		if fid == _arc_family_filter:
			sel_fam = i + 1
	_arc_family_opt.select(sel_fam)
	TooltipLayer.set_tip(_arc_family_opt, _t("ui.arcs.filter_all_families", "All Families"))

	_arc_stage_opt.clear()
	_arc_stage_opt.add_item(_t("ui.arcs.filter_all_stages", "All Stages"), 0)
	for s_i in range(1, 5):
		if s_i == 3:
			_arc_stage_opt.add_item(
				"%s · %s" % [
					_t("ui.arcs.stage_badge", "Stage {stage}/4", {"stage": 3}),
					_t("ui.arcs.climax_imminent", "Climax Imminent"),
				],
				3
			)
		else:
			_arc_stage_opt.add_item(_t("ui.arcs.stage_badge", "Stage {stage}/4", {"stage": s_i}), s_i)
	_arc_stage_opt.select(clampi(_arc_stage_filter, 0, 4))
	TooltipLayer.set_tip(_arc_stage_opt, _t("ui.arcs.filter_all_stages", "All Stages"))

	_arc_sort_opt.clear()
	var sort_specs := [
		["stage", _t("ui.arcs.sort_stage", "Sort: Stage (Climax First)")],
		["recent", _t("ui.arcs.sort_recent", "Sort: Recently Updated")],
		["family", _t("ui.arcs.sort_family", "Sort: Family")],
	]
	var sel_sort: int = 0
	for si in sort_specs.size():
		_arc_sort_opt.add_item(str(sort_specs[si][1]), si)
		if str(sort_specs[si][0]) == _arc_sort:
			sel_sort = si
	_arc_sort_opt.select(sel_sort)
	TooltipLayer.set_tip(_arc_sort_opt, str(sort_specs[sel_sort][1]))
	_syncing_arc_controls = false


func _is_arcs_mortal_fog_empty() -> bool:
	if _tab != "arcs":
		return false
	var mortal_fog: bool = bool(_last_payload.get("mortal_fog", not bool(_last_payload.get("is_observer", false))))
	var tot_all: int = int(_last_payload.get("total_all", _total_items))
	return mortal_fog and _total_items == 0 and tot_all == 0


func _banner_name_for_current_tab() -> String:
	match _tab:
		"eras":
			return "observer_chronicle_header"
		"wars":
			return "observer_war_header"
		"dynasties":
			return "event_sect"
		"artifacts":
			return "arc_relic_scramble"
		"arcs":
			if _arc_family_filter != "":
				var fam_tex: Texture2D = _banner_tex("arc_" + _arc_family_filter)
				if fam_tex != null:
					return "arc_" + _arc_family_filter
			return "arc_prodigy_rivalry"
	return "observer_chronicle_header"


func _update_tab_banner(count_text: String = "") -> void:
	if _banner_art != null:
		var tex: Texture2D = _banner_tex(_banner_name_for_current_tab())
		_banner_art.texture = tex
		_banner_art.visible = tex != null
	if _banner_title_lbl != null:
		var t_lbl: String = _tab_title(_tab)
		if _tab == "arcs" and _arc_family_filter != "":
			t_lbl = "%s — %s" % [t_lbl, _arc_family_label(_arc_family_filter)]
		_banner_title_lbl.text = t_lbl
	if _banner_count_lbl != null:
		var c_str: String = count_text.strip_edges()
		if c_str == "":
			c_str = _t("ui.arcs.veiled_count", "Veiled") if _is_arcs_mortal_fog_empty() else (str(_total_items) if _tab != "ledger" else "")
		_banner_count_lbl.text = c_str
		if _banner_count_pill != null: _banner_count_pill.visible = c_str != ""


func _apply_arcs_payload(payload: Dictionary, restore_anchor: String, restore_scroll: int) -> void:
	_last_payload = payload.duplicate(true)
	var rows_arr: Array = Array(payload.get("rows", []))
	_total_items = int(payload.get("total", rows_arr.size()))
	_total_pages = int(payload.get("total_pages", 1 if _total_items > 0 else 0))
	var cur_p: int = int(payload.get("page", _page))
	if _total_pages > 0:
		_page = clampi(cur_p, 1, _total_pages)
	var count_banner_txt: String = ""
	if _arc_count_lbl != null:
		if _is_arcs_mortal_fog_empty():
			count_banner_txt = _t("ui.arcs.veiled_count", "Veiled")
			_arc_count_lbl.text = count_banner_txt
		else:
			var tot_all: int = int(payload.get("total_all", _total_items))
			count_banner_txt = _t("ui.arcs.count_fmt", "{count} Active Dramas", {"count": tot_all})
			_arc_count_lbl.text = count_banner_txt
	_update_tab_banner(count_banner_txt)
	_render_rows(rows_arr)
	_update_pagination_ui()
	_sync_back_button()
	if restore_anchor != "" and _row_anchors.has(restore_anchor):
		var target_ctl: Control = _row_anchors[restore_anchor] as Control
		if target_ctl != null and is_instance_valid(target_ctl):
			_scroll.set_deferred("scroll_vertical", int(target_ctl.position.y))
	elif restore_scroll > 0 and _pending_new_entries > 0:
		_scroll.set_deferred("scroll_vertical", restore_scroll)


func _apply_busy_to_arc_buttons() -> void:
	var busy_now: bool = _is_busy()
	var busy_tip: String = _t("ui.observer.busy_finishing", "Finishing current season...")
	for btn in _arc_mutating_btns:
		if btn == null or not is_instance_valid(btn):
			continue
		var cap_dis: bool = bool(btn.get_meta(&"_arc_cap_disabled", false))
		btn.disabled = busy_now or cap_dis
		if busy_now:
			TooltipLayer.set_tip(btn, busy_tip)
		elif cap_dis and btn.has_meta(&"_arc_cap_tip"):
			TooltipLayer.set_tip(btn, btn.get_meta(&"_arc_cap_tip"))
		elif btn.has_meta(&"_arc_normal_tip"):
			TooltipLayer.set_tip(btn, btn.get_meta(&"_arc_normal_tip"))


# --- Session Queries & Metadata --------------------------------------------------


func _update_snapshot_label() -> void:
	if _snapshot_lbl == null or _session == null or _is_busy():
		return
	var clk_d: Dictionary = GameQuery.clock(_session)
	var date_txt: String = ""
	if not clk_d.is_empty():
		var yr: int = int(clk_d.get("year", 1200))
		var sea: int = int(clk_d.get("season", 0))
		date_txt = _format_snapshot_date(yr, sea)
	else:
		var abs_s: int = _session.season_index()
		date_txt = _format_snapshot_date(int(abs_s / 4), posmod(abs_s, 4))
	_snapshot_lbl.text = _t("ui.legends.snapshot_date", "Snapshot: {date}", {"date": date_txt})


func _refresh_era_metadata(payload: Dictionary = {}) -> void:
	if _session == null or _is_busy():
		return
	var cur_yr: int = maxi(1200, int(_session.season_index() / 4))
	var sel_start: int = int(_era_year_range.get("min_year", -1)) if not _era_year_range.is_empty() else -1

	# Fast path (zero extra queries, zero 12-page loop): consume precomputed histogram / chapters from payload.
	var has_precomputed: bool = payload.has("year_histogram") or payload.has("era_chapters")
	if has_precomputed:
		var counts_by_century: Dictionary = {}
		var min_yr: int = int(payload.get("min_year", 0))
		var max_yr: int = maxi(cur_yr, int(payload.get("max_year", 1200)))
		var hist_v: Variant = payload.get("year_histogram", null)
		if hist_v is Dictionary:
			for k in (hist_v as Dictionary):
				var yk: int = int(str(k))
				var c_st: int = int(floorf(float(yk) / 100.0)) * 100
				min_yr = mini(min_yr, c_st)
				max_yr = maxi(max_yr, c_st)
				counts_by_century[c_st] = int(counts_by_century.get(c_st, 0)) + int((hist_v as Dictionary)[k])
		elif hist_v is Array:
			for raw_b in hist_v as Array:
				if raw_b is Dictionary:
					var bd: Dictionary = raw_b as Dictionary
					var sy_b: int = int(bd.get("start_year", bd.get("year", 0)))
					var c_st2: int = int(floorf(float(sy_b) / 100.0)) * 100
					min_yr = mini(min_yr, c_st2)
					max_yr = maxi(max_yr, c_st2)
					counts_by_century[c_st2] = int(counts_by_century.get(c_st2, 0)) + int(bd.get("count", 0))
		var spans_fast: Array[Dictionary] = []
		var seen_fast: Dictionary = {}
		for raw_ch in Array(payload.get("era_chapters", [])):
			if not (raw_ch is Dictionary):
				continue
			var ch: Dictionary = raw_ch as Dictionary
			var sp_id: String = str(ch.get("era_id", ch.get("source_id", ch.get("id", ""))))
			if sp_id != "" and seen_fast.has(sp_id):
				continue
			if sp_id != "":
				seen_fast[sp_id] = true
			var sy_c: int = int(ch.get("start_year", ch.get("year", 0)))
			var ey_c: int = maxi(sy_c, int(ch.get("end_year", sy_c)))
			min_yr = mini(min_yr, sy_c)
			max_yr = maxi(max_yr, ey_c)
			spans_fast.append({
				"era_id": sp_id,
				"title": str(ch.get("title", ch.get("name", ""))),
				"start_year": sy_c,
				"end_year": ey_c,
			})
		var buckets_fast: Array[Dictionary] = _build_century_buckets(min_yr, max_yr, counts_by_century)
		_era_meta_buckets = buckets_fast
		_era_spans = spans_fast
		_apply_era_metadata_ui(buckets_fast, spans_fast, sel_start)
		return

	# Cached fallback path when backend has not yet embedded year_histogram: run at most 1 query per revision.
	var cur_rev: int = _session.get_state_revision()
	var cur_loc: String = _loc.active_locale() if _loc != null else ""
	var same_era_session: bool = _era_meta_session_ref != null and is_same(_era_meta_session_ref.get_ref(), _session)
	if (
		same_era_session
		and cur_rev == _era_meta_rev
		and cur_loc == _era_meta_locale
		and not _era_meta_buckets.is_empty()
	):
		_apply_era_metadata_ui(_era_meta_buckets, _era_spans, sel_start)
		return

	var base_opts := {"page": 1, "page_size": 200, "sort": "oldest"}
	if _loc != null:
		base_opts["locale"] = cur_loc

	var min_yr2: int = 0
	var max_yr2: int = maxi(1200, cur_yr)
	var counts_by_century2: Dictionary = {}
	var spans2: Array[Dictionary] = []
	var seen_span_ids: Dictionary = {}

	var first_page: Dictionary = GameQuery.world_ledgers(_session, "eras", base_opts)
	for raw_e in Array(first_page.get("items", [])):
		if not (raw_e is Dictionary):
			continue
		var e: Dictionary = raw_e as Dictionary
		var y: int = int(e.get("start_year", e.get("year", 0)))
		var ey: int = int(e.get("end_year", y))
		min_yr2 = mini(min_yr2, y)
		max_yr2 = maxi(max_yr2, maxi(y, ey))
		var c_start: int = int(floorf(float(y) / 100.0)) * 100
		counts_by_century2[c_start] = int(counts_by_century2.get(c_start, 0)) + 1
		var k: String = str(e.get("kind", "")).to_lower()
		if k == "boundary" or k == "living_era" or k == "scripted_era":
			var sp_id2: String = str(e.get("era_id", e.get("source_id", "")))
			if sp_id2 != "" and seen_span_ids.has(sp_id2):
				continue
			if sp_id2 != "":
				seen_span_ids[sp_id2] = true
			spans2.append({
				"era_id": sp_id2,
				"title": str(e.get("title", e.get("name", ""))),
				"start_year": y,
				"end_year": maxi(y, ey),
			})
	var buckets2: Array[Dictionary] = _build_century_buckets(min_yr2, max_yr2, counts_by_century2)
	_era_meta_session_ref = weakref(_session)
	_era_meta_rev = cur_rev
	_era_meta_locale = cur_loc
	_era_meta_buckets = buckets2
	_era_spans = spans2
	_apply_era_metadata_ui(buckets2, spans2, sel_start)


static func _build_century_buckets(min_yr: int, max_yr: int, counts_by_century: Dictionary) -> Array[Dictionary]:
	var start_c: int = int(floorf(float(min_yr) / 100.0)) * 100
	var end_c: int = int(floorf(float(max_yr) / 100.0)) * 100
	var buckets: Array[Dictionary] = []
	var c: int = start_c
	while c <= end_c:
		buckets.append({
			"start_year": c,
			"end_year": c + 99,
			"count": int(counts_by_century.get(c, 0)),
		})
		c += 100
	return buckets


func _apply_era_metadata_ui(buckets: Array[Dictionary], spans: Array[Dictionary], sel_start: int) -> void:
	_sparkline.set_buckets(buckets, sel_start)
	_era_jump_opt.clear()
	_era_jump_opt.add_item(_t("ui.legends.era_all", "All Eras"), 0)
	_era_jump_opt.set_item_metadata(0, {})
	var sel_idx: int = 0
	var cur_eid: String = str(_era_year_range.get("era_id", ""))
	for i in spans.size():
		var sp: Dictionary = spans[i]
		var sy: int = int(sp["start_year"])
		var ey2: int = int(sp["end_year"])
		var lbl: String = ("%s (Y%d–Y%d)" % [str(sp["title"]), sy, ey2]) if ey2 > sy else ("%s (Y%d)" % [str(sp["title"]), sy])
		_era_jump_opt.add_item(lbl, i + 1)
		_era_jump_opt.set_item_metadata(i + 1, sp)
		if cur_eid != "" and cur_eid == str(sp["era_id"]):
			sel_idx = i + 1
	_era_jump_opt.select(sel_idx)


func _refresh_scrubber_bounds(payload: Dictionary = {}) -> void:
	if _session == null or _is_busy():
		return
	var cur_yr: int = maxi(1200, int(_session.season_index() / 4))
	if payload.has("min_year") and payload.has("max_year"):
		_scrubber_min_year = mini(1200, int(payload.get("min_year", 1200)))
		_scrubber_max_year = maxi(_scrubber_min_year, maxi(cur_yr, int(payload.get("max_year", cur_yr))))
		_scrubber_year = clampi(_scrubber_year, _scrubber_min_year, _scrubber_max_year)
		_sync_scrubber_controls()
		return
	var cur_rev: int = _session.get_state_revision()
	var same_scrubber_session: bool = (
		_scrubber_meta_session_ref != null and is_same(_scrubber_meta_session_ref.get_ref(), _session)
	)
	if same_scrubber_session and cur_rev == _scrubber_meta_rev:
		_sync_scrubber_controls()
		return
	var min_y: int = 1200
	var max_y: int = cur_yr
	var scan_items: Array = []
	if _sub_filter == "all" and _search_query == "" and payload.has("items"):
		scan_items = Array(payload.get("items", []))
	else:
		var wars_all: Dictionary = GameQuery.world_ledgers(_session, "wars", {"page": 1, "page_size": 200})
		scan_items = Array(wars_all.get("items", []))
	for raw_w in scan_items:
		if raw_w is Dictionary:
			var w: Dictionary = raw_w as Dictionary
			var sy: int = int(w.get("start_year", 1200))
			var ey: int = int(w.get("end_year", -1))
			if sy > 0:
				min_y = mini(min_y, sy)
				max_y = maxi(max_y, sy)
			if ey > 0:
				max_y = maxi(max_y, ey)
	_scrubber_meta_session_ref = weakref(_session)
	_scrubber_meta_rev = cur_rev
	_scrubber_min_year = min_y
	_scrubber_max_year = maxi(min_y, max_y)
	_scrubber_year = clampi(_scrubber_year, _scrubber_min_year, _scrubber_max_year)
	_sync_scrubber_controls()


func _sync_scrubber_controls() -> void:
	if _scrubber_slider == null or _scrubber_readout == null:
		return
	_syncing_scrubber = true
	_scrubber_slider.min_value = float(_scrubber_min_year)
	_scrubber_slider.max_value = float(maxi(_scrubber_min_year, _scrubber_max_year))
	_scrubber_slider.value = float(_scrubber_year)
	if _scrubber_season_opt != null and _scrubber_season_opt.item_count >= 4:
		_scrubber_season_opt.select(clampi(_scrubber_season, 0, 3))
	_scrubber_readout.text = _format_year_season(_scrubber_year, _scrubber_season)
	_syncing_scrubber = false


func _build_query_filter() -> Variant:
	if _tab == "eras":
		var d: Dictionary = {}
		if _cause_event_id_filter != "":
			d["event_id"] = _cause_event_id_filter
		if _sub_filter != "" and _sub_filter != "all":
			d["kind"] = _sub_filter
		if not _era_year_range.is_empty():
			d["min_year"] = int(_era_year_range.get("min_year", 0))
			d["max_year"] = int(_era_year_range.get("max_year", 999999))
		return d if not d.is_empty() else ""
	if _tab == "wars":
		if _sub_filter == "active" or _sub_filter == "ended":
			return _sub_filter
		return ""
	if _tab == "dynasties":
		if _sub_filter == "active" or _sub_filter == "fallen":
			return _sub_filter
		return ""
	if _tab == "artifacts":
		if _sub_filter == "held" or _sub_filter == "lost":
			return _sub_filter
		return ""
	return ""


func _rebuild_filter_chips() -> void:
	_UI.clear(_filter_row)
	var specs: Array = []
	match _tab:
		"eras":
			specs = [
				["all", _t("ui.legends.filter.all", "All")],
				["boundary", _t("ui.legends.filter.boundaries", "Eras")],
				["living_era", _t("ui.legends.filter.living_eras", "Living Eras")],
				["history", _t("ui.legends.filter.history", "History")],
			]
		"wars":
			specs = [
				["all", _t("ui.legends.filter.all", "All")],
				["active", _t("ui.legends.filter.active_wars", "Active")],
				["ended", _t("ui.legends.filter.ended_wars", "Ended")],
				["treaty", _t("ui.legends.filter.treaties", "Treaties")],
			]
		"dynasties":
			specs = [
				["all", _t("ui.legends.filter.all", "All")],
				["active", _t("ui.legends.filter.active_sects", "Active Sects")],
				["fallen", _t("ui.legends.filter.fallen_sects", "Fallen Sects")],
			]
		"artifacts":
			specs = [
				["all", _t("ui.legends.filter.all", "All")],
				["held", _t("ui.legends.filter.held", "Held")],
				["lost", _t("ui.legends.filter.lost", "Lost")],
			]
	for sp in specs:
		var fid: String = str(sp[0])
		var flbl: String = str(sp[1])
		var active: bool = _sub_filter == fid
		var b := _UI.btn(
			_filter_row,
			flbl,
			func(): _on_filter_selected(fid),
			"FilterChip_" + fid,
			&"",
			Vector2(0, 26)
		)
		_UI.style_tab_active(b, active, 8.0, 2.0, true)
		TooltipLayer.set_tip(b, flbl)
	if _tab == "eras" and _cause_event_id_filter != "":
		var clear_cause_btn := _UI.btn(
			_filter_row,
			_t("ui.legends.clear_cause_filter", "Origin Trace · Clear"),
			func():
				_cause_event_id_filter = ""
				_page = 1
				if _session != null:
					refresh_from_session(_session),
			"ClearCauseFilterBtn",
			&"",
			Vector2(0, 26)
		)
		_UI.style_tab_active(clear_cause_btn, true, 8.0, 2.0, true)
		TooltipLayer.set_tip(
			clear_cause_btn,
			_t("ui.legends.clear_cause_filter_tip", "Clear causal origin filter and return to full timeline.")
		)


func _sync_tab_styles() -> void:
	if _tab_row != null and is_instance_valid(_tab_row):
		_UI.set_tab_strip_active(_tab_row, _tab)
	for tid in TABS:
		var tb: Button = _tab_buttons.get(tid, null) as Button
		if tb != null:
			var act: bool = tid == _tab
			tb.button_pressed = act
			_UI.style_active_tab(tb, act, true)
			tb.add_theme_font_size_override(&"font_size", 12)
			tb.accessibility_name = tb.text + (", " + _t("ui.dao_do.selected", "selected") if act else "")


func _sync_back_button() -> void:
	if _back_btn != null:
		_back_btn.disabled = _back_stack.is_empty()


func _sync_new_entries_badge() -> void:
	if _new_entries_btn == null:
		return
	_new_entries_btn.visible = _pending_new_entries > 0
	if _pending_new_entries > 0:
		var txt: String = _t(
			"ui.legends.new_entries_badge",
			"+{n} new entries",
			{"n": _pending_new_entries}
		)
		_new_entries_btn.text = txt
		_new_entries_btn.accessibility_name = txt
		TooltipLayer.set_tip(
			_new_entries_btn,
			_t("ui.legends.new_entries_tip", "Refresh and jump to the latest chronicle entries.")
		)


func _capture_scroll_anchor() -> void:
	_pinned_scroll_y = _scroll.scroll_vertical if _scroll != null else 0
	_pinned_event_id = ""
	if _scroll == null or _row_anchors.is_empty():
		return
	var top_y: float = float(_scroll.scroll_vertical)
	var best_id: String = ""
	var best_dist: float = INF
	for aid in _row_anchors:
		var ctl: Control = _row_anchors[aid] as Control
		if ctl == null or not is_instance_valid(ctl):
			continue
		var dist: float = absf(ctl.position.y - top_y)
		if dist < best_dist:
			best_dist = dist
			best_id = str(aid)
	_pinned_event_id = best_id


# --- Row Rendering Per Tab -------------------------------------------------------


func _render_rows(items: Array) -> void:
	_UI.clear(_list_box)
	_row_anchors.clear()
	_arc_mutating_btns.clear()
	var shown_items: Array = items
	if _tab == "wars" and _sub_filter == "treaty":
		shown_items = items.filter(
			func(raw_w):
				return raw_w is Dictionary and str((raw_w as Dictionary).get("treaty_kind", "")).strip_edges() != ""
		)
	if shown_items.is_empty():
		var empty_card := _make_parchment_card("EmptyLedgerCard")
		_UI.wlbl(
			empty_card,
			_empty_state_text(),
			13,
			Color(Illustrated.INK, 0.78),
			&"RowLabel",
			"EmptyLedgerLabel",
			true
		)
		_UI.sync_scroll_fade(_scroll)
		return

	match _tab:
		"eras":
			for raw_e in shown_items:
				if raw_e is Dictionary:
					_render_era_row(raw_e as Dictionary)
		"wars":
			for raw_w in shown_items:
				if raw_w is Dictionary:
					_render_war_row(raw_w as Dictionary)
		"dynasties":
			for raw_d in shown_items:
				if raw_d is Dictionary:
					_render_dynasty_card(raw_d as Dictionary)
		"artifacts":
			for raw_a in shown_items:
				if raw_a is Dictionary:
					_render_artifact_card(raw_a as Dictionary)
		"arcs":
			_arc_person_cache.clear()
			var is_obs: bool = bool(_last_payload.get("is_observer", false))
			var w_cnt: int = int(_last_payload.get("watched_count", 0))
			var w_cap: int = maxi(1, int(_last_payload.get("watched_cap", 16)))
			for raw_arc in shown_items:
				if raw_arc is Dictionary:
					_render_arc_card(raw_arc as Dictionary, is_obs, w_cnt, w_cap)
			_apply_busy_to_arc_buttons()
	_UI.sync_scroll_fade(_scroll)


func _empty_state_text() -> String:
	match _tab:
		"eras":
			return _t("ui.legends.empty.eras", "No chronicles match your filter.")
		"wars":
			return _t("ui.legends.empty.wars", "No sect wars recorded yet.")
		"dynasties":
			return _t("ui.legends.empty.dynasties", "Founding lineage unavailable.")
		"artifacts":
			return _t("ui.legends.empty.artifacts", "No legendary artifacts recorded.")
		"arcs":
			var is_obs: bool = bool(_last_payload.get("is_observer", false))
			var tot_all: int = int(_last_payload.get("total_all", 0))
			var has_filter: bool = (
				_search_query != "" or _arc_family_filter != "" or _arc_stage_filter > 0
			)
			if not is_obs and tot_all == 0 and not has_filter:
				return _t(
					"ui.arcs.empty_mortal_fog",
					"Distant continent dramas remain veiled in mortal play — gather rumours or observe the world."
				)
			if tot_all == 0 and not has_filter:
				return _t("ui.arcs.empty_none", "No emergent dramas are active across the continent right now.")
			return _t("ui.arcs.empty_filtered", "No active dramas match the current filters.")
	return _t("ui.legends.empty.generic", "No records available.")


func _make_parchment_card(ctl_name: String) -> VBoxContainer:
	var p := _UI.panel(
		_list_box,
		Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 8.0, 3),
		ctl_name,
		true
	)
	p.focus_mode = Control.FOCUS_ALL
	return _UI.vbox(p, 4, ctl_name + "_Col", true)


static func _looks_like_raw_id(title_s: String, era_id: String, src_id: String) -> bool:
	var s: String = title_s.strip_edges()
	if s == "" or s == era_id or s == src_id:
		return true
	if s.begins_with("hist_event:") or s.begins_with("w_living_eras:") or s.begins_with("era_boundary:"):
		return true
	if s.begins_with("N-") and not s.contains(" "):
		return true
	if s.length() >= 2 and s.length() <= 6 and not s.contains(" "):
		var head: String = s.substr(0, 1)
		if head in ["C", "A", "E", "e"] and s.substr(1).is_valid_int():
			return true
	return false


static func _fallback_headline_from_text(text_s: String) -> String:
	var s: String = text_s.strip_edges()
	if s == "":
		return ""
	for delim in ["; ", ". ", " — "]:
		var idx: int = s.find(delim)
		if idx >= 18 and idx <= 76:
			return s.substr(0, idx).strip_edges()
	if s.length() <= 76:
		return s.trim_suffix(".")
	var cut: int = s.rfind(" ", 76)
	if cut < 24:
		cut = 76
	return s.substr(0, cut).strip_edges().trim_suffix(",").trim_suffix(";") + "..."


func _render_era_row(e: Dictionary) -> void:
	var eid: String = str(e.get("event_id", e.get("era_id", e.get("source_id", ""))))
	var src_id: String = str(e.get("source_id", "")).strip_edges()
	var era_id: String = str(e.get("era_id", "")).strip_edges()
	var card := _make_parchment_card("EraRow_" + (eid if eid != "" else str(_row_anchors.size())))
	if eid != "":
		_row_anchors[eid] = card.get_parent() as Control
	var outer := _UI.hbox(card, 10, "", true)
	outer.add_child(_make_medallion_socket(_era_medallion_ids(e), 36.0, "EraMedallion"))
	var body_col := _UI.vbox(outer, 3, "", true)
	var top := _UI.hbox(body_col, 6, "", true)
	var yr: int = int(e.get("year", e.get("start_year", 0)))
	var sy: int = int(e.get("start_year", yr))
	var ey: int = int(e.get("end_year", sy))
	var season_i: int = int(e.get("season", 0))
	var date_s: String = ""
	if ey > sy:
		date_s = "Y%d–Y%d" % [sy, ey]
	elif src_id.begins_with("hist_event:"):
		date_s = "Y%d" % yr
	else:
		date_s = _format_year_season(yr, season_i)
	_UI.lbl(top, date_s, 12, Illustrated.GILT, false, &"HeadingLabel", "", false)

	var title_s: String = str(e.get("title", e.get("headline", e.get("name", "")))).strip_edges()
	var text_s: String = str(e.get("text", "")).strip_edges()
	if _looks_like_raw_id(title_s, era_id, src_id):
		title_s = _fallback_headline_from_text(text_s)
		if title_s == "":
			title_s = _t("ui.legends.chronicle_entry", "Historical Chronicle")
	if title_s != "":
		_UI.wlbl(top, title_s, 13, Illustrated.INK, &"HeadingLabel", "", true)
	if text_s != "" and text_s != title_s:
		_UI.wlbl(body_col, text_s, 12, Illustrated.INK, &"", "", true)

	# Clickable entity links (people, sects, places)
	var link_flow := _UI.hflow(body_col, 8, 2)
	var added_links: bool = false
	added_links = _append_entity_links(
		link_flow, "person", Array(e.get("people", [])), Array(e.get("resolved_people", []))
	) or added_links
	added_links = _append_entity_links(
		link_flow, "sect", Array(e.get("sects", [])), Array(e.get("resolved_sects", []))
	) or added_links
	added_links = _append_entity_links(
		link_flow, "place", Array(e.get("places", [])), Array(e.get("resolved_places", []))
	) or added_links

	# Causal "Why did this happen?" breadcrumb link
	var cause_ref: String = str(e.get("cause_ref", "")).strip_edges()
	if cause_ref != "":
		var why_btn := _make_cause_breadcrumb_btn(cause_ref, eid)
		link_flow.add_child(why_btn)
		added_links = true
	if not added_links:
		link_flow.visible = false


func _render_war_row(w: Dictionary) -> void:
	var wid: String = str(w.get("war_id", ""))
	var card := _make_parchment_card("WarRow_" + (wid if wid != "" else str(_row_anchors.size())))
	if wid != "":
		_row_anchors[wid] = card.get_parent() as Control
	var outer := _UI.hbox(card, 10, "", true)
	outer.add_child(
		_make_medallion_socket(["medallion_battle_clash", "badge_war_banner", "badge_combat_jian"], 36.0, "WarMedallion")
	)
	var body_col := _UI.vbox(outer, 3, "", true)
	var top := _UI.hbox(body_col, 8, "", true)
	var wname: String = str(w.get("ordinal_name", wid))
	_UI.wlbl(top, wname, 14, Illustrated.INK, &"HeadingLabel", "", true)
	var st: String = str(w.get("status", "ended")).to_lower()
	var st_lbl: String = (
		_t("ui.legends.war_active", "Active") if st == "active" else _t("ui.legends.war_ended", "Ended")
	)
	var st_pill := _UI.panel(
		top,
		_UI.sb(Color("#6E1E16") if st == "active" else Color("#2A1A12"), Illustrated.BRASS, 1, 3, 6.0, 2.0)
	)
	st_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_UI.lbl(st_pill, st_lbl, 11, Illustrated.BONE, false, &"WoodLabel")

	var sy: int = int(w.get("start_year", 0))
	var ey: int = int(w.get("end_year", -1))
	var span_s: String = ("Y%d–Y%d" % [sy, ey]) if ey >= sy else ("Y%d–%s" % [sy, _t("ui.legends.present", "Present")])
	var cas: int = int(w.get("casualties", 0))
	var treaty: String = _format_treaty_kind(str(w.get("treaty_kind", "")).strip_edges())
	var outcome: String = _format_war_outcome(str(w.get("outcome", "")).strip_edges())
	var meta_parts: PackedStringArray = PackedStringArray([span_s])
	if outcome != "":
		meta_parts.append(outcome)
	if treaty != "":
		meta_parts.append(_t("ui.legends.treaty_label", "Treaty: {t}", {"t": treaty}))
	if cas > 0:
		meta_parts.append(_t("ui.legends.casualties_label", "Casualties: {n}", {"n": cas}))
	_UI.wlbl(body_col, " · ".join(meta_parts), 12, Illustrated.GILT, &"RowLabel", "", true)

	var sides_row := _UI.hflow(body_col, 6, 2)
	var aid: String = str(w.get("attacker_id", ""))
	var aname: String = str(w.get("attacker_name", aid))
	var did: String = str(w.get("defender_id", ""))
	var dname: String = str(w.get("defender_name", did))
	if aid != "":
		sides_row.add_child(_make_entity_link("sect", aid, aname))
	if aid != "" and did != "":
		var vs_l := _UI.lbl(sides_row, "vs", 12, Illustrated.GILT, false, &"RowLabel")
		vs_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if did != "":
		sides_row.add_child(_make_entity_link("sect", did, dname))

	var cmd_ids: Array = Array(w.get("commanders", []))
	var cmd_names: Array = Array(w.get("commander_names", []))
	if not cmd_ids.is_empty():
		var crow := _UI.hflow(body_col, 6, 2)
		_UI.lbl(crow, _t("ui.legends.commanders", "Commanders:"), 12, Illustrated.GILT, false, &"RowLabel")
		_append_entity_links(crow, "person", cmd_ids, cmd_names)

	var xfer: Array = Array(w.get("transferred_places", []))
	var archived_names: Dictionary = (
		w.get("archived_names", {}) as Dictionary if w.get("archived_names", null) is Dictionary else {}
	)
	if not xfer.is_empty():
		var resolved_places: Array = []
		for raw_tp in xfer:
			var pl_id: String = ""
			var pl_nm: String = ""
			if raw_tp is Dictionary:
				var tp: Dictionary = raw_tp as Dictionary
				pl_id = str(tp.get("place_id", tp.get("id", ""))).strip_edges()
				pl_nm = str(tp.get("place_name", tp.get("name", ""))).strip_edges()
			else:
				pl_id = str(raw_tp).strip_edges()
			if pl_id == "":
				continue
			if pl_nm == "" or pl_nm == pl_id or _looks_like_raw_place_id(pl_nm):
				pl_nm = _resolve_place_display_name(pl_id, archived_names)
			if pl_nm != "" and not _looks_like_raw_place_id(pl_nm):
				resolved_places.append({"id": pl_id, "name": pl_nm})
		if not resolved_places.is_empty():
			var prow := _UI.hflow(body_col, 6, 2)
			_UI.lbl(prow, _t("ui.legends.places_flipped", "Territory:"), 12, Illustrated.GILT, false, &"RowLabel")
			for rp in resolved_places:
				prow.add_child(_make_entity_link("place", str(rp["id"]), str(rp["name"])))

	var cause_ref: String = str(w.get("cause_ref", "")).strip_edges()
	if cause_ref != "":
		var cbox := _UI.hbox(body_col, 6)
		cbox.add_child(_make_cause_breadcrumb_btn(cause_ref, wid))


func _render_dynasty_card(d: Dictionary) -> void:
	var sid: String = str(d.get("sect_id", ""))
	var sname: String = str(d.get("sect_name", sid))
	var status_s: String = str(d.get("sect_status", "active")).to_lower()
	var is_fallen: bool = status_s == "fallen"
	var card := _make_parchment_card("DynastyCard_" + (sid if sid != "" else str(_row_anchors.size())))
	if sid != "":
		_row_anchors[sid] = card.get_parent() as Control
	var head_row := _UI.hbox(card, 10, "", true)
	head_row.add_child(
		_make_medallion_socket(
			["medallion_legend_death", "badge_cat_death"] if is_fallen else ["medallion_sect_politics", "win_sect", "sect_members"],
			36.0,
			"DynastyMedallion"
		)
	)
	var head_col := _UI.vbox(head_row, 2, "", true)
	var top := _UI.hbox(head_col, 8, "", true)
	top.add_child(_make_entity_link("sect", sid, sname))
	if is_fallen:
		var fpill := _UI.panel(
			top,
			_UI.sb(Color("#4A1416"), Color("#C9524C"), 1, 3, 6.0, 2.0),
			"FallenSectBadge_" + sid
		)
		fpill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var frow := _UI.hbox(fpill, 4)
		var ftex: Texture2D = _ui_tex(["badge_cat_death", "badge_memorial_tablet", "status_warn"])
		if ftex != null:
			var fic := _UI.tex_rect(frow, ftex, Vector2(12, 12))
			fic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			fic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_UI.lbl(frow, _t("ui.legends.sect_fallen", "Fallen"), 11, Illustrated.BONE, false, &"WoodLabel")
		TooltipLayer.set_tip(fpill, _t("ui.legends.sect_fallen_tip", "This sect has fallen in continental history."))

	var fy: int = int(d.get("founded_year", 0))
	var fell_y: int = int(d.get("fell_year", -1))
	var span_txt: String = (
		_t("ui.legends.founded_fell", "Founded Y{f} · Fell Y{e}", {"f": fy, "e": fell_y})
		if (is_fallen and fell_y >= 0)
		else _t("ui.legends.founded_only", "Founded Y{f}", {"f": fy})
	)
	_UI.wlbl(head_col, span_txt, 12, Illustrated.GILT, &"RowLabel", "", true)
	_UI.rule(card, Color(Illustrated.BRASS_DIM, 0.45), 1.0)

	var tenures: Array = Array(d.get("tenures", []))
	var reign_num: int = 0
	for raw_t in tenures:
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t as Dictionary
		if bool(t.get("earlier_lineage_lost", false)):
			var lost_row := _UI.hbox(card, 6, "LostLineageRow_" + sid, true)
			var lost_lbl := _UI.wlbl(
				lost_row,
				_t("ui.legends.earlier_lineage_lost", "— Earlier lineage lost to history —"),
				12,
				Color(Illustrated.INK, 0.72),
				&"RowLabel",
				"LostLineageLabel",
				true
			)
			lost_lbl.accessibility_name = lost_lbl.text
			continue
		reign_num += 1
		var trow := _UI.hbox(card, 6, "", true)
		var lid: String = str(t.get("leader_id", ""))
		var lname: String = str(t.get("leader_name", lid))
		var tsy: int = int(t.get("start_year", 0))
		var tey: int = int(t.get("end_year", -1))
		var rspan: String = ("Y%d–Y%d" % [tsy, tey]) if tey >= 0 else ("Y%d–%s" % [tsy, _t("ui.legends.present", "Present")])
		_UI.lbl(trow, "#%d" % reign_num, 12, Illustrated.GILT, false, &"RowLabel")
		if lid != "":
			trow.add_child(_make_entity_link("person", lid, lname))
		else:
			_UI.lbl(trow, lname, 12, Illustrated.INK)
		var reason_s: String = Loc.en_inline_realms(str(t.get("end_reason", "")).strip_edges(), _loc)
		var tail: String = rspan + ((" · " + reason_s.replace("_", " ")) if reason_s != "" else "")
		_UI.wlbl(trow, tail, 12, Color(Illustrated.INK, 0.78), &"RowLabel", "", true)


func _render_artifact_card(a: Dictionary) -> void:
	var iid: String = str(a.get("item_id", ""))
	var aname: String = str(a.get("name", iid))
	var han: String = str(a.get("name_han", "")).strip_edges()
	var status_s: String = str(a.get("status", "unknown")).to_lower()
	var card := _make_parchment_card("ArtifactCard_" + (iid if iid != "" else str(_row_anchors.size())))
	if iid != "":
		_row_anchors[iid] = card.get_parent() as Control
	var head_row := _UI.hbox(card, 10, "", true)
	head_row.add_child(
		_make_medallion_socket(["medallion_relic_spark", "badge_cat_relic", "win_inventory"], 36.0, "ArtifactMedallion")
	)
	var head_col := _UI.vbox(head_row, 2, "", true)
	var top := _UI.hbox(head_col, 8, "", true)
	var head_txt: String = ("%s (%s)" % [aname, han]) if han != "" else aname
	_UI.wlbl(top, head_txt, 14, Illustrated.INK, &"HeadingLabel", "", true)

	var st_lbl: String = (
		_t("ui.legends.artifact_held", "Held")
		if status_s == "held"
		else (_t("ui.legends.artifact_lost", "Lost") if status_s == "lost" else _t("ui.legends.artifact_unknown", "Unknown"))
	)
	var st_pill := _UI.panel(
		top,
		_UI.sb(Color("#1F3326") if status_s == "held" else Color("#3A2314"), Illustrated.BRASS, 1, 3, 6.0, 2.0)
	)
	st_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_UI.lbl(st_pill, st_lbl, 11, Illustrated.BONE, false, &"WoodLabel")

	# Current Holder / Place row
	var cur_row := _UI.hflow(head_col, 8, 2)
	var hid: String = str(a.get("current_holder_id", ""))
	var hname: String = str(a.get("current_holder_name", hid))
	var plid: String = str(a.get("current_place_id", ""))
	var plname: String = str(a.get("current_place_name", plid))
	if hid != "":
		_UI.lbl(cur_row, _t("ui.legends.current_holder", "Holder:"), 12, Illustrated.GILT, false, &"RowLabel")
		cur_row.add_child(_make_entity_link("person", hid, hname))
	if plid != "":
		_UI.lbl(cur_row, _t("ui.legends.location", "Location:"), 12, Illustrated.GILT, false, &"RowLabel")
		cur_row.add_child(_make_entity_link("place", plid, plname))
	_UI.rule(card, Color(Illustrated.BRASS_DIM, 0.45), 1.0)

	# Provenance chain: forged -> claimed/looted/transferred -> current holder/lost
	var events: Array = Array(a.get("events", []))
	if events.is_empty():
		_UI.wlbl(
			card,
			_t("ui.legends.provenance_unrecorded", "— Earlier provenance unrecorded —"),
			12,
			Color(Illustrated.INK, 0.72),
			&"RowLabel",
			"",
			true
		)
	else:
		for raw_ev in events:
			if not (raw_ev is Dictionary):
				continue
			var ev: Dictionary = raw_ev as Dictionary
			var erow := _UI.hflow(card, 6, 2)
			var yr: int = int(ev.get("year", 0))
			var sn: int = int(ev.get("season", 0))
			var ekind: String = str(ev.get("kind", "")).strip_edges().capitalize()
			_UI.lbl(erow, "%s · %s" % [_format_year_season(yr, sn), ekind], 12, Illustrated.GILT, false, &"RowLabel")
			var pid: String = str(ev.get("person_id", ""))
			var pnm: String = str(ev.get("person_name", pid))
			if pid != "":
				erow.add_child(_make_entity_link("person", pid, pnm))
			var esid: String = str(ev.get("sect_id", ""))
			var esnm: String = str(ev.get("sect_name", esid))
			if esid != "":
				erow.add_child(_make_entity_link("sect", esid, esnm))
			var eplid: String = str(ev.get("place_id", ""))
			var eplnm: String = str(ev.get("place_name", eplid))
			if eplid != "":
				erow.add_child(_make_entity_link("place", eplid, eplnm))
			var note: String = str(ev.get("note", "")).strip_edges()
			if note != "":
				var note_margin := MarginContainer.new()
				note_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				note_margin.add_theme_constant_override(&"margin_left", 12)
				card.add_child(note_margin)
				var note_lbl := _UI.wlbl(note_margin, note, 12, Color(Illustrated.INK, 0.80), &"", "", true)
				note_lbl.custom_minimum_size.x = 0.0


func _resolve_arc_lead_info(pd: Dictionary) -> Dictionary:
	var pid: String = str(pd.get("id", "")).strip_edges()
	var cached_p: Dictionary = {}
	if pid != "":
		if _arc_person_cache.has(pid):
			cached_p = _arc_person_cache[pid] as Dictionary
		elif _session != null and not _is_busy():
			cached_p = GameQuery.person(_session, pid)
			_arc_person_cache[pid] = cached_p
	var p_tex: Texture2D = null
	var raw_port: Variant = cached_p.get("portrait", pd.get("portrait", null))
	if raw_port is Texture2D:
		p_tex = raw_port as Texture2D
	elif raw_port is Dictionary and not (raw_port as Dictionary).is_empty():
		p_tex = PortraitPicker.texture_for(raw_port as Dictionary)
	var r_idx: int = UiSymbols.realm_index_of(cached_p, UiSymbols.realm_index_of(pd, -1))
	if p_tex == null and pid != "":
		var sex_raw: String = str(cached_p.get("gender", pd.get("gender", "m"))).strip_edges().to_lower()
		var sex_s: String = "f" if sex_raw in ["f", "female", "nu", "nữ", "woman"] else "m"
		p_tex = PortraitPicker.texture_for({
			"id": pid,
			"sex": sex_s,
			"look": "prime",
			"dress": "loose",
			"tier": "high" if r_idx >= 2 else "low",
			"realm": maxi(0, r_idx),
		})
	var realm_lbl: String = Loc.en_realm(str(cached_p.get("realm_label", pd.get("realm_label", ""))).strip_edges(), _loc_ref())
	return {
		"tex": p_tex,
		"realm_index": r_idx,
		"realm_label": realm_lbl,
	}


func _render_arc_card(arc: Dictionary, is_observer: bool, watched_count: int, watched_cap: int) -> void:
	var aid: String = str(arc.get("arc_id", arc.get("id", ""))).strip_edges()
	var card := _make_parchment_card("ArcCard_" + (aid if aid != "" else str(_row_anchors.size())))
	if aid != "":
		_row_anchors[aid] = card.get_parent() as Control
	var fam: String = str(arc.get("family", "")).strip_edges().to_lower()
	var fam_lbl: String = str(arc.get("family_label", "")).strip_edges()
	if fam_lbl == "" and fam != "":
		fam_lbl = _arc_family_label(fam)
	var title_s: String = str(arc.get("title", "")).strip_edges()
	if title_s == "":
		title_s = fam_lbl if fam_lbl != "" else aid
	var stg_i: int = clampi(int(arc.get("stage", 1)), 1, 4)
	var climax: bool = bool(arc.get("climax_imminent", stg_i == 3))

	# Outer 2-column Xianxia Drama Card: Left framed family illustration (112x64, or 48x48 compact), Right details
	var outer := _UI.hbox(card, 10, "ArcCardRow", true)
	var compact_card: bool = size.x > 1.0 and size.x < 680.0
	var fam_banner: Texture2D = _banner_tex("arc_" + fam) if fam != "" else null
	if not compact_card and fam_banner != null:
		var art_frame := PanelContainer.new()
		art_frame.name = "ArcIllustration_" + aid
		art_frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		art_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art_frame.add_theme_stylebox_override(
			&"panel",
			_UI.sb(
				Color("#1A110B"),
				Illustrated.CINNABAR if climax else Illustrated.BRASS,
				2,
				3,
				2.0,
				2.0
			)
		)
		var art_rect := _UI.tex_rect(
			art_frame,
			fam_banner,
			Vector2(112, 64),
			TextureRect.STRETCH_KEEP_ASPECT_COVERED,
			"ArcArtImg"
		)
		art_rect.clip_contents = true
		art_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		outer.add_child(art_frame)
	else:
		var med_sock := _make_medallion_socket(
			["medallion_drama_climax", "seal_thien_dao", "badge_observer_eye"], 48.0, "ArcIllustration_" + aid
		)
		med_sock.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		outer.add_child(med_sock)

	var body := _UI.vbox(outer, 4, "ArcCardBody", true)

	# Header row: Bold drama title + Stage Visual Progress Track (I — II — III — IV) + Stage/Climax pill
	var top := _UI.hbox(body, 6, "", true)
	_UI.wlbl(top, title_s, 14, Illustrated.INK, &"HeadingLabel", "", true)

	top.add_child(_make_stage_track(stg_i, climax, aid))

	var st_pill := _UI.panel(
		top,
		_UI.sb(
			Illustrated.CINNABAR if climax else Color("#2A1A12"),
			Illustrated.BRASS if climax else Illustrated.BRASS_DIM,
			1,
			3,
			6.0,
			2.0
		),
		"ArcStagePill_" + aid
	)
	st_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var st_txt: String = (
		_t("ui.arcs.climax_imminent", "Climax Imminent")
		if climax
		else _t("ui.arcs.stage_badge", "Stage {stage}/4", {"stage": stg_i})
	)
	_UI.lbl(st_pill, st_txt, 11, Illustrated.BONE, false, &"WoodLabel")

	# Family badge + clickable Place chip
	var meta_flow := _UI.hflow(body, 8, 2)
	if fam_lbl != "":
		var fam_pill := _UI.panel(
			meta_flow,
			_UI.sb(Color("#D8C7A0"), Illustrated.GILT, 1, 3, 6.0, 2.0)
		)
		fam_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_UI.lbl(fam_pill, fam_lbl, 11, Illustrated.GILT, false, &"RowLabel")
	var pl_id: String = str(arc.get("place_id", "")).strip_edges()
	var pl_name: String = str(arc.get("place_name", "")).strip_edges()
	if pl_id != "" and pl_name != "":
		var pl_label: String = _t("ui.arcs.place_fmt", "At {place}", {"place": pl_name})
		meta_flow.add_child(_make_entity_link("place", pl_id, pl_label))
	elif pl_name != "":
		_UI.lbl(meta_flow, _t("ui.arcs.place_fmt", "At {place}", {"place": pl_name}), 12, Illustrated.GILT, false, &"RowLabel")

	# Lead Cultivators row: Real 44x44 framed portraits beside clickable lead names + realm badge
	var parts: Array = Array(arc.get("participants", []))
	var unwatched_leads: Array = []
	var living_leads: int = 0
	if not parts.is_empty():
		var p_flow := _UI.hflow(body, 10, 4)
		for raw_p in parts:
			if not (raw_p is Dictionary):
				continue
			var pd: Dictionary = raw_p as Dictionary
			var pid: String = str(pd.get("id", "")).strip_edges()
			var pnm: String = str(pd.get("name", pid)).strip_edges()
			var palive: bool = bool(pd.get("alive", true))
			var pwatched: bool = bool(pd.get("watched", false))
			if pid != "":
				if palive:
					living_leads += 1
					if not pwatched:
						unwatched_leads.append(pid)
				var lead_info: Dictionary = _resolve_arc_lead_info(pd)
				var lead_box := _UI.panel(
					p_flow,
					_UI.sb(Color("#D9C9A3"), Color(Illustrated.SEPIA, 0.55), 1, 4, 6.0, 3.0)
				)
				var lrow := _UI.hbox(lead_box, 6)
				var lmed: Control = Illustrated.medallion(
					lead_info["tex"] as Texture2D,
					44.0,
					not palive,
					_loc_ref(),
					int(lead_info["realm_index"])
				)
				lmed.mouse_filter = Control.MOUSE_FILTER_IGNORE
				lrow.add_child(lmed)
				var lcol := _UI.vbox(lrow, 1)
				lcol.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				lcol.add_child(_make_entity_link("person", pid, pnm))
				var r_txt: String = str(lead_info["realm_label"])
				if r_txt != "":
					_UI.lbl(lcol, r_txt, 10, Illustrated.GILT, false, &"RowLabel")
			elif pnm != "":
				_UI.lbl(p_flow, pnm, 12, Illustrated.GILT, false, &"RowLabel")

	# Latest Beat 1-line narrative headline (when available)
	var headline_s: String = str(arc.get("latest_headline", "")).strip_edges()
	if headline_s != "":
		var hl_lbl := _UI.lbl(
			body,
			headline_s,
			12,
			Color(Illustrated.INK, 0.82),
			false,
			&"RowLabel",
			"ArcHeadline_" + aid,
			true
		)
		hl_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		hl_lbl.clip_text = true
		hl_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		hl_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hl_lbl.mouse_filter = Control.MOUSE_FILTER_PASS
		TooltipLayer.set_tip(hl_lbl, headline_s)

	# Next Beat summary
	var beat_s: String = str(arc.get("next_beat_label", "")).strip_edges()
	if beat_s != "":
		_UI.wlbl(
			body,
			_t("ui.arcs.next_beat_fmt", "Next: {beat}", {"beat": beat_s}),
			12,
			Illustrated.GILT,
			&"RowLabel",
			"",
			true
		)

	# Action bar: Fly to Map + Watch Arc + Watch All Leads (Observer Mode) + Causal Why breadcrumb
	var cause_ref: String = str(arc.get("cause_ref", "")).strip_edges()
	if cause_ref == "bootstrap_y1200":
		cause_ref = ""
	if is_observer or pl_id != "" or cause_ref != "":
		var act_flow := _UI.hflow(body, 6, 4)
		if pl_id != "":
			var cap_pl: String = pl_id
			var fly_btn := _UI.btn(
				act_flow,
				_t("ui.arcs.fly_to_map", "Fly to Map"),
				func(): entity_clicked.emit("place", cap_pl),
				"BtnLegendsFlyMap_" + aid,
				&"",
				Vector2(94, 32)
			)
			_UI.style_wood_btn(fly_btn, false)
			_set_btn_icon(fly_btn, ["win_places", "badge_observer_eye"], 14)
			TooltipLayer.set_tip(
				fly_btn,
				_t("ui.arcs.locate_place_tip", "Locate on map: {place}", {"place": pl_name if pl_name != "" else pl_id})
			)
		if is_observer and aid != "":
			var is_watched: bool = bool(arc.get("watched", false))
			var cap_locked: bool = (not is_watched) and (watched_count >= watched_cap)
			var watch_btn := _UI.btn(
				act_flow,
				_t("ui.arcs.unwatch_arc", "Watching Arc") if is_watched else _t("ui.arcs.watch_arc", "Watch Arc"),
				func():
					if _is_busy() or cap_locked:
						return
					watch_arc_requested.emit(aid, not is_watched),
				"BtnLegendsWatchArc_" + aid,
				&"",
				Vector2(104, 32)
			)
			_UI.style_wood_btn(watch_btn, true)
			_UI.style_tab_active(watch_btn, is_watched, 8.0, 4.0, true)
			watch_btn.add_theme_font_size_override(&"font_size", 12)
			_set_btn_icon(watch_btn, ["badge_watch_star_double" if is_watched else "badge_watch_star"], 14)
			watch_btn.set_meta(
				&"_arc_normal_tip",
				_t("ui.arcs.unwatch_arc", "Watching Arc") if is_watched else _t("ui.arcs.watch_arc", "Watch Arc")
			)
			watch_btn.set_meta(&"_arc_cap_disabled", cap_locked)
			watch_btn.set_meta(
				&"_arc_cap_tip",
				_t("ui.observer.tab_arcs", "Dramas ({n}/{cap})", {"n": watched_count, "cap": watched_cap})
			)
			_arc_mutating_btns.append(watch_btn)

			var leads_disabled: bool = living_leads == 0 or unwatched_leads.is_empty()
			var cap_leads: Array = unwatched_leads.duplicate()
			var leads_btn := _UI.btn(
				act_flow,
				_t("ui.arcs.watch_all_leads", "Watch All Leads"),
				func():
					if _is_busy() or cap_leads.is_empty():
						return
					watch_all_leads_requested.emit(cap_leads),
				"BtnLegendsWatchLeads_" + aid,
				&"",
				Vector2(124, 32)
			)
			_UI.style_wood_btn(leads_btn, true)
			_set_btn_icon(leads_btn, ["badge_observer_eye"], 14)
			leads_btn.set_meta(&"_arc_normal_tip", _t("ui.arcs.watch_all_leads", "Watch All Leads"))
			leads_btn.set_meta(&"_arc_cap_disabled", leads_disabled)
			leads_btn.set_meta(&"_arc_cap_tip", _t("ui.observer.watching", "Watched"))
			_arc_mutating_btns.append(leads_btn)

		if cause_ref != "":
			act_flow.add_child(_make_cause_breadcrumb_btn(cause_ref, aid))


func _append_entity_links(parent: Control, kind: String, ids: Array, names: Array) -> bool:
	var added: bool = false
	for i in ids.size():
		var eid: String = str(ids[i]).strip_edges()
		if eid == "":
			continue
		var nm: String = str(names[i]) if i < names.size() and str(names[i]).strip_edges() != "" else eid
		parent.add_child(_make_entity_link(kind, eid, nm))
		added = true
	return added


func _format_war_outcome(raw_outcome: String) -> String:
	var slug: String = raw_outcome.strip_edges().to_lower()
	if slug == "":
		return ""
	const OUTCOME_FALLBACKS := {
		"attacker_victory": "Attacker Victory",
		"defender_victory": "Defender Victory",
		"attacker_win": "Attacker Victory",
		"defender_win": "Defender Victory",
		"decisive_victory": "Decisive Victory",
		"stalemate": "Stalemate",
		"white_peace": "White Peace",
		"negotiated_peace": "Negotiated Peace",
		"peace": "Peace",
		"truce": "Truce",
		"annexation": "Territory Annexed",
		"tribute": "Tribute Exacted",
		"vassalage": "Vassalage Sworn",
		"sect_fallen": "Sect Fallen",
		"collapse": "Sect Collapsed",
		"draw": "Draw",
	}
	var fb: String = str(OUTCOME_FALLBACKS.get(slug, slug.replace("_", " ").capitalize()))
	return _t("ui.legends.war_outcome." + slug, fb)


func _format_treaty_kind(raw_treaty: String) -> String:
	var slug: String = raw_treaty.strip_edges().to_lower()
	if slug == "":
		return ""
	const TREATY_FALLBACKS := {
		"white_peace": "White Peace",
		"peace": "Peace Accord",
		"truce": "Truce",
		"tribute": "Tribute Pact",
		"vassalage": "Vassalage Treaty",
		"cession": "Territory Cession",
		"border_cession": "Border Cession",
		"alliance": "Alliance",
		"non_aggression": "Non-Aggression Pact",
	}
	var fb: String = str(TREATY_FALLBACKS.get(slug, slug.replace("_", " ").capitalize()))
	return _t("ui.legends.treaty." + slug, fb)


static func _looks_like_raw_place_id(s: String) -> bool:
	var t: String = s.strip_edges()
	if t == "":
		return true
	if t.contains(" "):
		return false
	if (t.begins_with("l") or t.begins_with("p") or t.begins_with("pl_")) and t.substr(1).replace("_", "").is_valid_int():
		return true
	if t.begins_with("place_") or t.begins_with("loc_"):
		return true
	return false


func _resolve_place_display_name(pl_id: String, archived_names: Dictionary) -> String:
	var arch_nm: String = str(archived_names.get(pl_id, "")).strip_edges()
	if arch_nm != "" and not _looks_like_raw_place_id(arch_nm):
		return arch_nm
	if _session != null and not _is_busy():
		var pinfo: Dictionary = GameQuery.place(_session, pl_id)
		var qnm: String = str(pinfo.get("name", "")).strip_edges()
		if qnm != "" and not _looks_like_raw_place_id(qnm):
			return qnm
	return ""


func _make_entity_link(kind: String, entity_id: String, label: String) -> LinkButton:
	var b := _UI.link(null, label, func(): entity_clicked.emit(kind, entity_id), "EntityLink_%s_%s" % [kind, entity_id])
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	LinkStyle.apply(b, kind, "neutral", "paper")
	if not b.has_theme_color_override(&"font_color"):
		var paper_col: Color = Color("#7A2E1D") if kind == "sect" else (Color("#5E4316") if kind == "place" else Illustrated.INK)
		for cn in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color", &"font_hover_pressed_color"]:
			b.add_theme_color_override(cn, paper_col)
	TooltipLayer.set_tip(b, "%s: %s" % [kind.capitalize(), label])
	return b


func _make_cause_breadcrumb_btn(cause_ref: String, anchor_id: String) -> Button:
	var b := _UI.btn(
		null,
		_t("ui.legends.why_happened", "Why did this happen?"),
		func(): _on_cause_ref_clicked(cause_ref, anchor_id),
		"CauseRefBtn_" + cause_ref,
		&"",
		Vector2(0, 32)
	)
	_set_btn_icon(b, ["badge_search_lens", "badge_biography_scroll"], 14)
	var csb := _UI.sb(Color("#D8C7A0"), Illustrated.GILT, 1, 3, 8.0, 4.0)
	_UI.apply_btn_styles(
		b,
		csb,
		_UI.sb_dup(csb, Color("#E8D9B5"), Illustrated.INK),
		_UI.sb_dup(csb, Color("#CBB890"), Illustrated.INK),
		null,
		true,
		{"all": Illustrated.GILT},
		12
	)
	TooltipLayer.set_tip(
		b,
		_t("ui.legends.why_happened_tip", "Trace the causal origin ({ref}) with Back history.", {"ref": cause_ref})
	)
	return b


func _update_pagination_ui() -> void:
	if _pag_bar != null:
		_pag_bar.visible = _tab != "ledger" and not _is_arcs_mortal_fog_empty()
	if _page_lbl == null:
		return
	var start_n: int = ((_page - 1) * _page_size + 1) if _total_items > 0 else 0
	var end_n: int = mini(_total_items, _page * _page_size)
	_page_lbl.text = _t(
		"ui.legends.page_status",
		"Page {page} of {pages} ({start}–{end} of {total})",
		{
			"page": _page if _total_pages > 0 else 0,
			"pages": _total_pages,
			"start": start_n,
			"end": end_n,
			"total": _total_items,
		}
	)
	_prev_btn.disabled = _page <= 1
	_next_btn.disabled = _total_pages <= 0 or _page >= _total_pages


# --- Interactive Callbacks -------------------------------------------------------


func _push_back_frame(focus_id: String = "") -> void:
	if _back_stack.size() >= MAX_BACK_STACK:
		_back_stack.remove_at(0)
	_back_stack.append({
		"tab": _tab,
		"query": _search_query,
		"cause_event_id": _cause_event_id_filter,
		"sub_filter": _sub_filter,
		"era_sort": _era_sort,
		"arc_family_filter": _arc_family_filter,
		"arc_stage_filter": _arc_stage_filter,
		"arc_sort": _arc_sort,
		"era_year_range": _era_year_range.duplicate(true),
		"page": _page,
		"scroll_y": _scroll.scroll_vertical if _scroll != null else 0,
		"focus_id": focus_id,
	})
	_sync_back_button()


func _on_tab_clicked(tid: String) -> void:
	if tid == _tab or _is_busy():
		return
	_push_back_frame()
	_tab = tid
	_page = 1
	_sub_filter = "all"
	_cause_event_id_filter = ""
	_era_year_range.clear()
	_pinned_event_id = ""
	_pinned_scroll_y = 0
	if _can_refresh_current_tab():
		refresh_from_session(_session)
	_scroll.scroll_vertical = 0


func _on_search_changed(new_text: String) -> void:
	_search_query = new_text.strip_edges()
	_cause_event_id_filter = ""
	_page = 1
	_pinned_event_id = ""
	if _session != null or (_tab == "arcs" and (_active_arcs_provider.is_valid() or _use_external_arcs_dto)):
		refresh_from_session(_session)


func _on_arc_family_selected(idx: int) -> void:
	if _syncing_arc_controls or _is_busy():
		return
	var next_fam: String = "" if idx <= 0 else (ARC_FAMILIES[idx - 1] if idx - 1 < ARC_FAMILIES.size() else "")
	if next_fam == _arc_family_filter:
		return
	_arc_family_filter = next_fam
	_page = 1
	_pinned_event_id = ""
	if _session != null or _active_arcs_provider.is_valid() or _use_external_arcs_dto:
		refresh_from_session(_session)
	_scroll.scroll_vertical = 0


func _on_arc_stage_selected(idx: int) -> void:
	if _syncing_arc_controls or _is_busy():
		return
	var next_stg: int = clampi(idx, 0, 4)
	if next_stg == _arc_stage_filter:
		return
	_arc_stage_filter = next_stg
	_page = 1
	_pinned_event_id = ""
	if _session != null or _active_arcs_provider.is_valid() or _use_external_arcs_dto:
		refresh_from_session(_session)
	_scroll.scroll_vertical = 0


func _on_arc_sort_selected(idx: int) -> void:
	if _syncing_arc_controls or _is_busy():
		return
	const SORTS := ["stage", "recent", "family"]
	var next_sort: String = SORTS[clampi(idx, 0, SORTS.size() - 1)]
	if next_sort == _arc_sort:
		return
	_arc_sort = next_sort
	_page = 1
	_pinned_event_id = ""
	if _session != null or _active_arcs_provider.is_valid() or _use_external_arcs_dto:
		refresh_from_session(_session)
	_scroll.scroll_vertical = 0


func _on_filter_selected(fid: String) -> void:
	if _sub_filter == fid or _is_busy():
		return
	_sub_filter = fid
	_cause_event_id_filter = ""
	_page = 1
	_pinned_event_id = ""
	if _session != null:
		refresh_from_session(_session)


func _on_era_jump_selected(idx: int) -> void:
	if idx < 0 or idx >= _era_jump_opt.item_count or _is_busy():
		return
	var meta_v: Variant = _era_jump_opt.get_item_metadata(idx)
	_push_back_frame()
	_cause_event_id_filter = ""
	if meta_v is Dictionary and not (meta_v as Dictionary).is_empty():
		var sp: Dictionary = meta_v as Dictionary
		_era_year_range = {
			"era_id": str(sp.get("era_id", "")),
			"min_year": int(sp.get("start_year", 0)),
			"max_year": int(sp.get("end_year", 999999)),
		}
	else:
		_era_year_range.clear()
	_page = 1
	_pinned_event_id = ""
	if _session != null:
		refresh_from_session(_session)
	_scroll.scroll_vertical = 0


func _on_sparkline_century_selected(start_year: int, end_year: int) -> void:
	if _is_busy():
		return
	_push_back_frame()
	_cause_event_id_filter = ""
	if int(_era_year_range.get("min_year", -1)) == start_year and int(_era_year_range.get("max_year", -1)) == end_year:
		_era_year_range.clear()
	else:
		_era_year_range = {"era_id": "", "min_year": start_year, "max_year": end_year}
	_page = 1
	_pinned_event_id = ""
	if _session != null:
		refresh_from_session(_session)
	_scroll.scroll_vertical = 0


func _on_cause_ref_clicked(cause_ref: String, anchor_id: String) -> void:
	if _is_busy():
		return
	_push_back_frame(anchor_id)
	_tab = "eras"
	_sub_filter = "all"
	_era_year_range.clear()
	_search_query = ""
	if _search_edit != null and is_instance_valid(_search_edit):
		_search_edit.text = ""
	_cause_event_id_filter = cause_ref.strip_edges()
	_page = 1
	_pinned_event_id = ""
	if _session != null:
		refresh_from_session(_session)
	_scroll.scroll_vertical = 0


func _on_jump_new_entries_pressed() -> void:
	if _is_busy():
		return
	_pending_new_entries = 0
	_pinned_event_id = ""
	_pinned_scroll_y = 0
	_cause_event_id_filter = ""
	if _tab == "eras":
		_era_sort = "newest"
	_page = 1
	_sync_new_entries_badge()
	if _session != null:
		refresh_from_session(_session)
	if _scroll != null:
		_scroll.scroll_vertical = 0


func _on_prev_page() -> void:
	if _page <= 1 or _is_busy():
		return
	_page -= 1
	_pinned_event_id = ""
	if _session != null or (_tab == "arcs" and (_active_arcs_provider.is_valid() or _use_external_arcs_dto)):
		refresh_from_session(_session)
	_scroll.scroll_vertical = 0


func _on_next_page() -> void:
	if (_total_pages > 0 and _page >= _total_pages) or _is_busy():
		return
	_page += 1
	_pinned_event_id = ""
	if _session != null or (_tab == "arcs" and (_active_arcs_provider.is_valid() or _use_external_arcs_dto)):
		refresh_from_session(_session)
	_scroll.scroll_vertical = 0


func _on_scrubber_slider_changed(val: float) -> void:
	if _syncing_scrubber:
		return
	var yr: int = int(roundf(val))
	if yr == _scrubber_year:
		return
	_scrubber_year = yr
	_scrubber_readout.text = _format_year_season(_scrubber_year, _scrubber_season)
	border_scrubber_changed.emit(_scrubber_year, _scrubber_season)


func _on_scrubber_season_selected(idx: int) -> void:
	if _syncing_scrubber:
		return
	var s: int = clampi(idx, 0, 3)
	if s == _scrubber_season:
		return
	_scrubber_season = s
	_scrubber_readout.text = _format_year_season(_scrubber_year, _scrubber_season)
	border_scrubber_changed.emit(_scrubber_year, _scrubber_season)


# --- Tab 6: Historical Ledger ("ledger") Rendering ------------------------------


func _apply_ledger_payload(payload: Dictionary) -> void:
	_last_payload = payload.duplicate(true)
	_total_items = 0
	_total_pages = 0
	_UI.clear(_list_box)
	_row_anchors.clear()
	_arc_mutating_btns.clear()
	_chart_canvas = null
	_chart_mode_btns.clear()

	_update_tab_banner("")
	_render_active_era_banner(payload)
	_render_ledger_chart_card(payload)
	_render_great_powers_card(payload)
	_render_ledger_summary_cards(payload)

	_update_pagination_ui()
	_sync_back_button()


func _render_active_era_banner(payload: Dictionary) -> void:
	var era_v: Variant = payload.get("active_era", null)
	var era: Dictionary = era_v as Dictionary if era_v is Dictionary else {}
	var card := _make_parchment_card("ActiveEraBannerCard")
	var hdr := _UI.hbox(card, 8, "ActiveEraBannerHeader", true)
	var era_ic: Texture2D = _ui_tex(["badge_cat_era", "badge_world_legends"])
	if era_ic != null:
		var tic := _UI.tex_rect(hdr, era_ic, Vector2(24, 24), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "ActiveEraIcon")
		tic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tic.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var title_col := _UI.vbox(hdr, 2, "ActiveEraTitleCol", true)
	_UI.lbl(
		title_col,
		_gl("era_banner_active", "ACTIVE DYNAMIC AGE"),
		11,
		Illustrated.GILT,
		false,
		&"RowLabel",
		"ActiveEraOverline"
	)
	var era_name: String = str(era.get("name", _gl("era_pill_default", "Great Compact"))).strip_edges()
	var era_hv: String = str(era.get("name_hv", "")).strip_edges()
	var era_han: String = str(era.get("name_han", "")).strip_edges()
	var full_title: String = era_name
	if era_hv != "" and era_hv.to_lower() != era_name.to_lower():
		full_title = "%s (%s)" % [era_name, era_hv]
	if era_han != "":
		full_title += " · " + era_han
	_UI.wlbl(title_col, full_title, 15, Illustrated.INK, &"HeadingLabel", "ActiveEraNameLabel", true)

	var yrs_active: int = maxi(0, int(era.get("years_active", 0)))
	var start_yr: int = int(era.get("start_year", 1200))
	var yrs_pill := _UI.panel(
		hdr,
		_UI.sb(Color("#2A1A12"), Illustrated.BRASS, 1, 3, 8.0, 3.0),
		"ActiveEraYearsPill"
	)
	yrs_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_UI.lbl(
		yrs_pill,
		_gl("era_years_active", "Active {n} yr (since Year {start})", {"n": yrs_active, "start": start_yr}),
		11,
		Illustrated.BONE,
		false,
		&"WoodLabel",
		"ActiveEraYearsLabel"
	)

	var desc_s: String = str(era.get("desc", "")).strip_edges()
	if desc_s != "":
		_UI.wlbl(card, desc_s, 12, Color(Illustrated.INK, 0.84), &"", "ActiveEraDescLabel", true)

	# Data-driven world modifiers directly from `active_era.modifiers` (sourced from `gd.dynamic_ages()`)
	var mods_v: Variant = era.get("modifiers", null)
	var mods: Dictionary = mods_v as Dictionary if mods_v is Dictionary else {}
	var mod_chips: Array[Dictionary] = []
	var mod_keys: Array = mods.keys()
	mod_keys.sort()
	for raw_k in mod_keys:
		var mk: String = str(raw_k).strip_edges()
		var mv: float = float(mods[raw_k])
		if is_equal_approx(mv, 1.0):
			continue
		var pct: int = int(roundf((mv - 1.0) * 100.0))
		if pct == 0:
			continue
		mod_chips.append({
			"key": mk,
			"pct": pct,
			"label": _format_era_modifier_text(mk, pct),
		})
	if not mod_chips.is_empty():
		var m_flow := _UI.hflow(card, 6, 4, "ActiveEraModifiersFlow")
		var m_hdr := _UI.lbl(
			m_flow,
			_gl("era_modifiers_heading", "World Modifiers") + ":",
			12,
			Illustrated.GILT,
			false,
			&"RowLabel"
		)
		m_hdr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for mc in mod_chips:
			var pct_i: int = int(mc["pct"])
			var mk_s: String = str(mc["key"])
			var is_good: bool = is_era_modifier_beneficial(mk_s, pct_i)
			var chip_col: Color = Color("#1F5A36") if is_good else Color("#84191B")
			var chip := _UI.panel(
				m_flow,
				_UI.sb(Color("#EDE2C8"), Color(Illustrated.SEPIA, 0.85), 1, 3, 6.0, 2.0),
				"EraModChip_" + mk_s
			)
			_UI.lbl(chip, str(mc["label"]), 11, chip_col, false, &"RowLabel")
	else:
		var mod_sum: String = str(era.get("modifier_summary", "")).strip_edges()
		if mod_sum != "":
			_UI.wlbl(card, mod_sum, 12, Illustrated.GILT, &"RowLabel", "ActiveEraModSummary", true)


const _ERA_MOD_LOWER_IS_BETTER: PackedStringArray = [
	"war_mult",
	"weariness_mult",
	"mortality_mult",
	"crisis_mult",
	"hazard_mult",
]


## Returns true when [param pct] (percentage delta from 1.0x) is beneficial for era modifier [param mod_key].
static func is_era_modifier_beneficial(mod_key: String, pct: int) -> bool:
	var k: String = mod_key.strip_edges().to_lower()
	if _ERA_MOD_LOWER_IS_BETTER.has(k):
		return pct < 0
	return pct > 0


func _format_era_modifier_text(mod_key: String, pct: int) -> String:
	var fallback_nm: String = mod_key.trim_suffix("_mult").replace("_", " ").capitalize()
	var lbl: String = _gl("era_mod_" + mod_key, fallback_nm)
	var sign_s: String = "+" if pct > 0 else ""
	return "%s %s%d%%" % [lbl, sign_s, pct]


func _render_ledger_chart_card(payload: Dictionary) -> void:
	var card := _make_parchment_card("LedgerChartCard")
	var hdr := _UI.hbox(card, 8, "LedgerChartHeader", true)
	var ic_tex: Texture2D = _ui_tex(["badge_world_legends", "win_economy"])
	if ic_tex != null:
		var ic := _UI.tex_rect(hdr, ic_tex, Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.wlbl(
		hdr,
		_gl("chart_heading", "Continental Historical Charts"),
		14,
		Illustrated.INK,
		&"HeadingLabel",
		"LedgerChartTitle",
		true
	)

	var mode_flow := _UI.hflow(card, 6, 4, "LedgerChartModeRow")
	var mode_specs := [
		[_ChartCanvas.MODE_POP_REALMS, _gl("chart_mode_pop", "Population & Realms")],
		[_ChartCanvas.MODE_HIGH_REALMS, _gl("chart_mode_high_realms", "High Realms (CF / NS / DT)")],
		[_ChartCanvas.MODE_FLOWS, _gl("chart_mode_flows", "Vital Flows")],
		[_ChartCanvas.MODE_TOP_SECTS, _gl("chart_mode_sects", "Great Power Sects")],
		[_ChartCanvas.MODE_ECONOMY_WARS, _gl("chart_mode_economy", "Economy & Wars")],
	]
	for ms in mode_specs:
		var mid: String = str(ms[0])
		var mlbl: String = str(ms[1])
		var btn := _UI.btn(
			mode_flow,
			mlbl,
			func(): set_ledger_chart_mode(mid),
			"BtnChartMode_" + mid,
			&"",
			Vector2(0, 30)
		)
		btn.toggle_mode = true
		btn.add_theme_font_size_override(&"font_size", 12)
		TooltipLayer.set_tip(btn, mlbl)
		_chart_mode_btns[mid] = btn
	_sync_chart_mode_buttons()

	_chart_canvas = _ChartCanvas.new()
	_chart_canvas.name = "HistoricalChartCanvas"
	_chart_canvas.custom_minimum_size = Vector2(320.0, 296.0)
	card.add_child(_chart_canvas)
	_chart_canvas.set_ledger_data(payload, _loc_ref())
	_chart_canvas.set_mode(_chart_mode)

	var ser_v: Variant = payload.get("annual_series", null)
	var yrs_arr: Array = Array((ser_v as Dictionary).get("years", [])) if ser_v is Dictionary else []
	if yrs_arr.is_empty():
		_UI.wlbl(
			card,
			_gl("ledger_empty", "Historical ledger records its first annual sample next Spring."),
			12,
			Color(Illustrated.INK, 0.78),
			&"RowLabel",
			"LedgerEmptySeriesNote",
			true
		)


func _sync_chart_mode_buttons() -> void:
	for mid in _chart_mode_btns:
		var b: Button = _chart_mode_btns[mid] as Button
		if b != null and is_instance_valid(b):
			var act: bool = str(mid) == _chart_mode
			b.button_pressed = act
			_UI.style_active_tab(b, act, true)
			b.add_theme_font_size_override(&"font_size", 12)


func _render_great_powers_card(payload: Dictionary) -> void:
	var gp_v: Variant = payload.get("great_powers", null)
	var gp: Dictionary = gp_v as Dictionary if gp_v is Dictionary else {}
	var ranked: Array = Array(gp.get("ranked", []))
	var max_rows: int = mini(6, ranked.size())
	var hegemon_id: String = str(gp.get("hegemon_id", "")).strip_edges()
	var heg_ratio: float = float(gp.get("hegemony_ratio", 1.0))

	var card := _make_parchment_card("GreatPowersCard")
	var hdr := _UI.hbox(card, 8, "GreatPowersHeader", true)
	var medal_tex: Texture2D = _ui_tex(["medal_rank_1_gold", "win_rankings"])
	if medal_tex != null:
		var mic := _UI.tex_rect(hdr, medal_tex, Vector2(20, 20), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		mic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gp_title: String = (
		_gl("gp_heading", "Continental Great Powers — Top 6")
		if max_rows == 6
		else _gl("gp_heading_count", "Continental Great Powers ({n})", {"n": max_rows})
	)
	_UI.wlbl(
		hdr,
		gp_title,
		14,
		Illustrated.INK,
		&"HeadingLabel",
		"GreatPowersHeading",
		true
	)
	if hegemon_id != "" and heg_ratio >= 1.50:
		var coal_pill := _UI.panel(
			hdr,
			_UI.sb(Color("#4A1416"), Illustrated.BRASS, 1, 3, 7.0, 2.0),
			"GreatPowersCoalitionPill"
		)
		coal_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_UI.lbl(
			coal_pill,
			_gl("gp_coalition_badge", "Coalition Friction"),
			11,
			Illustrated.BONE,
			false,
			&"WoodLabel"
		)

	if ranked.is_empty():
		_UI.wlbl(
			card,
			_gl("gp_empty", "No continental Great Powers ranked yet."),
			12,
			Color(Illustrated.INK, 0.78),
			&"RowLabel",
			"GreatPowersEmptyLabel",
			true
		)
		return

	# Table header strip (compact dark ink on slightly deeper parchment)
	var head_panel := _UI.panel(
		card,
		_UI.sb(Color("#D8C7A0"), Color(Illustrated.SEPIA, 0.65), 1, 2, 6.0, 3.0),
		"GreatPowersTableHead"
	)
	var th_row := _UI.hbox(head_panel, 4, "", true)
	var col_specs := [
		[_gl("gp_col_rank", "Rank"), 40.0, false],
		[_gl("gp_col_sect", "Sect"), 112.0, true],
		[_gl("gp_col_power", "Power"), 56.0, false],
		[_gl("gp_col_regions", "Regions"), 50.0, false],
		[_gl("gp_col_members", "Members"), 54.0, false],
		[_gl("gp_col_treasury", "Treasury"), 68.0, false],
		[_gl("gp_col_status", "Standing"), 104.0, false],
	]
	for cs in col_specs:
		var cl := _UI.lbl(th_row, str(cs[0]), 11, Illustrated.GILT, false, &"RowLabel", "", bool(cs[2]))
		cl.custom_minimum_size = Vector2(float(cs[1]), 0.0)

	var loc_r: Loc = _loc_ref()
	var top_pwr: float = float((ranked[0] as Dictionary).get("power_score", 0.0)) if (not ranked.is_empty() and ranked[0] is Dictionary) else 0.0
	var runner_up_pwr: float = float((ranked[1] as Dictionary).get("power_score", 0.0)) if (ranked.size() >= 2 and ranked[1] is Dictionary) else 0.0
	for i in max_rows:
		var rv: Variant = ranked[i]
		if not (rv is Dictionary):
			continue
		var r: Dictionary = rv as Dictionary
		var rank_no: int = int(r.get("rank", i + 1))
		var sid: String = str(r.get("sect_id", "")).strip_edges()
		var sname: String = str(r.get("sect_name", sid)).strip_edges()
		var pwr: int = int(roundf(float(r.get("power_score", 0.0))))
		var regs: int = int(r.get("regions", 0))
		var mems: int = int(r.get("members", 0))
		var treas: int = int(roundf(float(r.get("treasury", 0.0))))
		var is_heg: bool = (sid != "" and sid == hegemon_id and heg_ratio >= 1.50)

		var row_bg: Color = Color("#EDE2C8") if (i % 2 == 0) else Color("#E5D7B7")
		var rp := _UI.panel(
			card,
			_UI.sb(row_bg, Color(Illustrated.SEPIA, 0.45), 1, 2, 6.0, 4.0),
			"GreatPowerRow_%d" % rank_no
		)
		var rr := _UI.hbox(rp, 4, "", true)

		# Rank cell with top-3 painted medal icon
		var rank_cell := _UI.hbox(rr, 3)
		rank_cell.custom_minimum_size = Vector2(40.0, 24.0)
		rank_cell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var m_id: String = ""
		if rank_no == 1:
			m_id = "medal_rank_1_gold"
		elif rank_no == 2:
			m_id = "medal_rank_2_silver"
		elif rank_no == 3:
			m_id = "medal_rank_3_bronze"
		if m_id != "":
			var mtex: Texture2D = _ui_tex([m_id])
			if mtex != null:
				var mic2 := _UI.tex_rect(rank_cell, mtex, Vector2(15, 15))
				mic2.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				mic2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_UI.lbl(rank_cell, "#%d" % rank_no, 12, Illustrated.INK, false, &"HeadingLabel")

		# Clickable Sect Name cell (opens SectWindow via entity_clicked)
		var sect_cell := _UI.hbox(rr, 4, "", true)
		sect_cell.custom_minimum_size = Vector2(112.0, 24.0)
		sect_cell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if sid != "":
			var slink := _make_entity_link("sect", sid, sname)
			slink.name = "GreatPowerSectLink_" + sid
			sect_cell.add_child(slink)
		else:
			_UI.lbl(sect_cell, sname, 12, Illustrated.INK)

		var pwr_l := _UI.lbl(rr, _UI.fmt_int(pwr, loc_r), 12, Illustrated.INK, false, &"RowLabel")
		pwr_l.custom_minimum_size = Vector2(56.0, 0.0)
		pwr_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var reg_l := _UI.lbl(rr, str(regs), 12, Illustrated.INK, false, &"RowLabel")
		reg_l.custom_minimum_size = Vector2(50.0, 0.0)
		reg_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var mem_l := _UI.lbl(rr, _UI.fmt_int(mems, loc_r), 12, Illustrated.INK, false, &"RowLabel")
		mem_l.custom_minimum_size = Vector2(54.0, 0.0)
		mem_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var tr_cell := _UI.hbox(rr, 3)
		tr_cell.name = "GreatPowerTreasuryCell_%d" % rank_no
		tr_cell.custom_minimum_size = Vector2(68.0, 0.0)
		tr_cell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if treas <= 0:
			var tr_pill := _UI.panel(
				tr_cell,
				_UI.sb(Color("#F0D7CF"), Color("#84191B", 0.72), 1, 3, 5.0, 1.0),
				"GreatPowerDepletedTreasury_%d" % rank_no
			)
			var tr_warn_lbl := _UI.lbl(tr_pill, _UI.fmt_int(treas, loc_r), 11, Color("#84191B"), false, &"RowLabel")
			tr_warn_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var dep_tip: String = _gl(
				"gp_treasury_depleted_tip",
				"Treasury depleted (0 spirit stones) — likely post-war drain or upkeep shortfall."
			)
			tr_pill.mouse_filter = Control.MOUSE_FILTER_STOP
			TooltipLayer.set_tip(tr_pill, dep_tip)
			tr_cell.mouse_filter = Control.MOUSE_FILTER_STOP
			TooltipLayer.set_tip(tr_cell, dep_tip)
		else:
			_UI.lbl(tr_cell, _UI.fmt_int(treas, loc_r), 12, Illustrated.GILT, false, &"RowLabel")

		var st_box := _UI.hbox(rr, 4)
		st_box.custom_minimum_size = Vector2(104.0, 22.0)
		st_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var pct_of_top: int = int(roundf((float(pwr) / maxf(1.0, top_pwr)) * 100.0)) if top_pwr > 0.0 else 100
		var gap_from_top: int = maxi(0, int(roundf(top_pwr - float(pwr))))
		var badge_txt: String
		var badge_tip: String = ""
		var badge_bg: Color
		var badge_fg: Color = Illustrated.BONE
		if is_heg:
			badge_txt = _gl("gp_hegemon_badge", "Hegemon ({ratio}x)", {"ratio": "%.1f" % heg_ratio})
			badge_tip = _gl(
				"gp_standing_hegemon_tip",
				"Holds {ratio}x power over #2 ({power} vs {runner_up}). Triggers coalition friction.",
				{
					"ratio": "%.1f" % heg_ratio,
					"power": _UI.fmt_int(pwr, loc_r),
					"runner_up": _UI.fmt_int(int(roundf(runner_up_pwr)), loc_r),
				}
			)
			badge_bg = Color("#6E1E16")
		elif hegemon_id != "" and heg_ratio >= 1.50 and rank_no <= 6:
			if treas <= 0:
				badge_txt = _gl("gp_standing_strained_pct", "Strained · {pct}%", {"pct": pct_of_top})
				badge_bg = Color("#5C2418")
			elif pct_of_top >= 35:
				badge_txt = _gl("gp_standing_rival_pct", "Rival · {pct}%", {"pct": pct_of_top})
				badge_bg = Color("#3F2A1A")
			elif pct_of_top >= 20:
				badge_txt = _gl("gp_standing_friction_pct", "Friction · {pct}%", {"pct": pct_of_top})
				badge_bg = Color("#3A2314")
			else:
				badge_txt = _gl("gp_standing_minor_pct", "Trail · {pct}%", {"pct": pct_of_top})
				badge_bg = Color("#38312B")
			badge_tip = _gl(
				"gp_standing_gap_tip",
				"{pct}% of #1 power ({gap} behind). Coalition pressure rises above 1.5x hegemony.",
				{"pct": pct_of_top, "gap": _UI.fmt_int(gap_from_top, loc_r)}
			)
		elif rank_no == 1:
			if heg_ratio >= 1.15:
				badge_txt = _gl("gp_standing_lead_ratio", "Leader ({ratio}x)", {"ratio": "%.1f" % heg_ratio})
			else:
				badge_txt = _gl("gp_standing_coleader", "Co-Leader")
			badge_bg = Color("#2C3B2A")
		else:
			if treas <= 0:
				badge_txt = _gl("gp_standing_strained_pct", "Strained · {pct}%", {"pct": pct_of_top})
				badge_bg = Color("#5C2418")
			else:
				badge_txt = _gl("gp_standing_contender_pct", "Contender · {pct}%", {"pct": pct_of_top})
				badge_bg = Color("#2A1A12")
			badge_tip = _gl(
				"gp_standing_gap_tip",
				"{pct}% of #1 power ({gap} behind). Coalition pressure rises above 1.5x hegemony.",
				{"pct": pct_of_top, "gap": _UI.fmt_int(gap_from_top, loc_r)}
			)
		var sp := _UI.panel(st_box, _UI.sb(badge_bg, Illustrated.BRASS_DIM, 1, 3, 6.0, 2.0), "GreatPowerStanding_%d" % rank_no)
		var st_lbl := _UI.lbl(sp, badge_txt, 10, badge_fg, false, &"WoodLabel")
		st_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if badge_tip != "":
			sp.mouse_filter = Control.MOUSE_FILTER_STOP
			TooltipLayer.set_tip(sp, badge_tip)


func _render_ledger_summary_cards(payload: Dictionary) -> void:
	var ruins: Array = Array(payload.get("ruins", []))
	var lineages: Array = Array(payload.get("dao_lineages_top", []))

	var cols: int = 2 if size.x >= 860.0 else 1
	var grid := GridContainer.new()
	grid.name = "LedgerSummaryGrid"
	grid.columns = cols
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override(&"h_separation", 8)
	grid.add_theme_constant_override(&"v_separation", 8)
	_list_box.add_child(grid)

	# 1. Permanent Ruins Summary Card
	var r_panel := _UI.panel(
		grid,
		Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 8.0, 3),
		"LedgerRuinsSummaryCard",
		true
	)
	var r_col := _UI.vbox(r_panel, 4, "LedgerRuinsCol", true)
	var r_hdr := _UI.hbox(r_col, 6, "", true)
	var r_tex: Texture2D = _ui_tex(["badge_memorial_tablet", "win_places"])
	if r_tex != null:
		var ric := _UI.tex_rect(r_hdr, r_tex, Vector2(18, 18))
		ric.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ric.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.wlbl(
		r_hdr,
		_gl("ruins_summary_heading", "Permanent Ruins & Landmarks ({n})", {"n": ruins.size()}),
		13,
		Illustrated.INK,
		&"HeadingLabel",
		"LedgerRuinsTitle",
		true
	)
	if ruins.is_empty():
		_UI.wlbl(
			r_col,
			_gl("ruins_empty", "No permanent ruins scarred onto the continent yet."),
			12,
			Color(Illustrated.INK, 0.74),
			&"RowLabel",
			"",
			true
		)
	else:
		var r_take: int = mini(6, ruins.size())
		for ri in r_take:
			if not (ruins[ri] is Dictionary):
				continue
			var ru: Dictionary = ruins[ri] as Dictionary
			var rrow := _UI.hflow(r_col, 6, 2)
			var r_title: String = str(ru.get("title", ru.get("place_name", ru.get("id", ""))))
			var r_plid: String = str(ru.get("place_id", "")).strip_edges()
			if r_plid != "":
				rrow.add_child(_make_entity_link("place", r_plid, r_title))
			else:
				_UI.lbl(rrow, r_title, 12, Illustrated.INK)
			_UI.lbl(
				rrow,
				_gl(
					"ruin_meta_fmt",
					"Y{year} · Delves: {n}",
					{"year": int(ru.get("year", 1200)), "n": int(ru.get("delve_count", 0))}
				),
				11,
				Illustrated.GILT,
				false,
				&"RowLabel"
			)

	# 2. Top Dao Lineages Summary Card
	var l_panel := _UI.panel(
		grid,
		Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 8.0, 3),
		"LedgerLineagesSummaryCard",
		true
	)
	var l_col := _UI.vbox(l_panel, 4, "LedgerLineagesCol", true)
	var l_hdr := _UI.hbox(l_col, 6, "", true)
	var l_tex: Texture2D = _ui_tex(["badge_star_dao", "win_relationships"])
	if l_tex != null:
		var lic := _UI.tex_rect(l_hdr, l_tex, Vector2(18, 18))
		lic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.wlbl(
		l_hdr,
		_gl("lineages_summary_heading", "Top Dao Lineages ({n})", {"n": lineages.size()}),
		13,
		Illustrated.INK,
		&"HeadingLabel",
		"LedgerLineagesTitle",
		true
	)
	if lineages.is_empty():
		_UI.wlbl(
			l_col,
			_gl("lineages_empty", "No renowned Dao lineages have risen yet."),
			12,
			Color(Illustrated.INK, 0.74),
			&"RowLabel",
			"",
			true
		)
	else:
		var l_take: int = mini(6, lineages.size())
		for li in l_take:
			if not (lineages[li] is Dictionary):
				continue
			var ld: Dictionary = lineages[li] as Dictionary
			var lrow := _UI.vbox(l_col, 1, "", true)
			var ltop := _UI.hflow(lrow, 6, 2)
			var lname: String = str(ld.get("name", ld.get("id", "")))
			var fid: String = str(ld.get("founder_id", ld.get("heir_id", ""))).strip_edges()
			if fid != "":
				ltop.add_child(_make_entity_link("person", fid, lname))
			else:
				_UI.lbl(ltop, lname, 12, Illustrated.INK, false, &"HeadingLabel")
			if bool(ld.get("blessed", false)):
				var bp := _UI.panel(ltop, _UI.sb(Color("#4D301C"), Illustrated.BRASS, 1, 3, 5.0, 1.0))
				_UI.lbl(bp, _gl("lineage_blessed_tag", "Blessed"), 10, Illustrated.BONE, false, &"WoodLabel")
			var cult_pct: int = int(roundf(float(ld.get("cult_bonus", 0.0)) * 100.0))
			var bt_pct: int = int(roundf(float(ld.get("bt_bonus", 0.0)) * 100.0))
			_UI.wlbl(
				lrow,
				_gl(
					"lineage_row_meta",
					"Renown {renown} · {living}/{total} living · +{cult}% Cult / +{bt}% Bt",
					{
						"renown": int(roundf(float(ld.get("renown_points", ld.get("renown", 0))))),
						"living": int(ld.get("living_members", 0)),
						"total": int(ld.get("member_count", 0)),
						"cult": cult_pct,
						"bt": bt_pct,
					}
				),
				11,
				Illustrated.GILT,
				&"RowLabel",
				"",
				true
			)
