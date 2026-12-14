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


func _tf(key: String, fallback: String, params: Dictionary = {}) -> String:
	var l: Loc = _loc()
	if l != null:
		if l.has_key(key):
			return l.t(key, params)
		return l.substitute_tokens(fallback, params) if not params.is_empty() else fallback
	var out: String = fallback
	for pk in params:
		out = out.replace("{%s}" % str(pk), str(params[pk]))
	return out


func _t_dyn(raw: String) -> String:
	return HudReadouts.t_dyn(raw, _loc())


## Emitted whenever the pending Way plan or active Way changes so DaoDoScreen refreshes D1.
signal plan_changed
## Emitted when hovering or clicking the graph canvas so transient TooltipLayer hover tips close cleanly.
signal graph_interacted
## Emitted when the player commits a Way node action (e.g. `unallocate_way_node`) to route through [DaoDoScreen].
signal action_requested(action: String, args: Array)

const _W := preload("res://src/ui/windows/window_ui_helpers.gd")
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
	"capstone": Color("#FF8A5C")
}
const STATE_COLOURS := {"glimpsed": Color("#D7C29E"), "keystoned": Color("#E9C46A"), "mastered": Color("#7EC8A4")}
const STAT_COLOUR := Color("#E8C678")
const AFFINITY_COLOUR := Color("#7EC8A4")
const HINT_COLOUR := Color("#D7C29E")
const NOTE_COLOUR := Color("#C9B99A")
const WARN_COLOUR := Color("#FF8A5C")
const RIVAL_COLOUR := Color("#E05A47")
const MINOR_DUP_COLOUR := Color("#C48CE8")
const SHORTFALL_COLOUR := Color("#E89A5A")
const FRONTIER_RING := Color("#F2E0A2")
const MATCH_COLOUR := Color("#5FD0B4")
const CB_AFFINITY_COLOUR := Color("#56B4E9")
const CB_RIVAL_COLOUR := Color("#FF8826")
const CB_WARN_COLOUR := Color("#FF9642")
const CB_CAPSTONE_COLOUR := Color("#FF9E44")
const CB_SHORTFALL_COLOUR := Color("#E091BD")
const CB_MATCH_COLOUR := Color("#56B4E9")

## Optional read-only Effect rule lookup (`effect_name -> rule_text`) injected from frozen GameData.
var effect_rules: Dictionary = {}
## Out-of-fight capstone effects that ARE actively wired in non-combat systems (distinct from unimplemented `not_run`).
const OUT_OF_FIGHT_LIVE_EFFECTS: PackedStringArray = [
	"Innate Understanding",
	"The Avatar Walks",
	"Every Move Was Planned",
]

## Optional read-only Effect `not_run` lookup (`effect_name -> {not_run, out_of_fight_live}` or bool)
## injected from [method GameQuery.way_effect_not_run_map].
var effect_not_run: Dictionary = {}
## Optional read-only pre-commit build delta reader: func(change: Dictionary) -> Dictionary (GameQuery.build_delta).
var build_delta_reader: Callable = Callable()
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
var _card_pinned: bool = false
var _armed_refund_node: int = -1
var _has_respec_pills_override: bool = false
var _respec_pills_override: int = 0
## Pending ordered node allocations for one Way at a time (UI-session memory only).
var _plan_way_id: String = ""
var _plan: Array = []  # Array[int]
var _delta_cache_key: String = ""
var _delta_cache_val: Dictionary = {}
var _matches: Array = []  # Array[int]
var _match_at: int = -1
var _search_query: String = ""
var _node_map_cache: Dictionary = {}  # node_id -> node Dictionary for active Way
var _adj_cache: Dictionary = {}  # node_id -> PackedInt32Array for active Way
var _search_index: Dictionary = {}  # node_id -> folded searchable text for active Way
var _search_index_dirty: bool = false
var _prev_open_by_way: Dictionary = {}  # way_id -> Dictionary{node_id: true} for auto-awakening diffs

var _switcher_panel := PanelContainer.new()
var _switcher_icon := TextureRect.new()
var _switcher_title := Label.new()
var _switcher_list := VBoxContainer.new()
var _switcher_count := Label.new()
var _header_panel := PanelContainer.new()
var _header_right: HBoxContainer = null
var _header_watermark := TextureRect.new()
var _header_badge_slot := CenterContainer.new()
var _header_title := Label.new()
var _header_cat_pill := PanelContainer.new()
var _header_cat_label := Label.new()
var _header_gloss := Label.new()
var _header_quote := RichTextLabel.new()
var _header_sub := Label.new()
var _header_stats_row := HBoxContainer.new()
var _header_progress_pill := PanelContainer.new()
var _header_state_icon := TextureRect.new()
var _header_state := Label.new()
var _header_cap_bar := ProgressBar.new()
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
var _avoid_rects: Array = []
var _switcher_cards: Dictionary = {}  # way_id -> PanelContainer


func _init() -> void:
	name = "WayGraphView"
	add_theme_constant_override("separation", 10)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_layout()


func _build_layout() -> void:
	_switcher_panel.name = "WaySwitcher"
	_W.ctl(
		_switcher_panel,
		{
			"min": Vector2(264, 0),
			"sfv": Control.SIZE_EXPAND_FILL,
			"sb": _W.sb(Color("#1A100B"), Illustrated.BRASS_DIM, 1, 3, 8.0, 8.0)
		}
	)
	add_child(_switcher_panel)
	var sw_col := _W.vbox(_switcher_panel, 6, "", false, true)
	var sw_top := _W.hbox(sw_col, 6, "WaySwitcherHeader")
	sw_top.alignment = BoxContainer.ALIGNMENT_CENTER
	_switcher_icon.name = "WaySwitcherIcon"
	_switcher_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_switcher_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_switcher_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_switcher_icon.custom_minimum_size = Vector2(16.0, 16.0)
	_switcher_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_switcher_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sw_ic_tex: Texture2D = UiSymbols.tex("badge_star_dao", colourblind)
	_switcher_icon.texture = sw_ic_tex
	_switcher_icon.visible = sw_ic_tex != null
	sw_top.add_child(_switcher_icon)
	_switcher_title.name = "WaySwitcherTitle"
	_switcher_title.text = _t("ui.way.switcher_title")
	_switcher_title.theme_type_variation = &"WoodHeading"
	_W.ctl(_switcher_title, {"fs": 15, "fc": Illustrated.BONE, "sfh": Control.SIZE_EXPAND_FILL})
	sw_top.add_child(_switcher_title)
	_W.ctl(_switcher_count, {"fs": 14, "fc": STAT_COLOUR})
	sw_top.add_child(_switcher_count)
	_W.rule(sw_col, Color(Illustrated.BRASS_DIM, 0.55), 1.0)
	var sw_scroll := _W.scroll(sw_col, "", ScrollContainer.SCROLL_MODE_DISABLED)
	_switcher_list.name = "WaySwitcherList"
	_switcher_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_switcher_list.add_theme_constant_override("separation", 6)
	sw_scroll.add_child(_switcher_list)

	var right := _W.vbox(self, 6, "WayBoard", true, true)
	_header_panel.name = "WayHeader"
	_header_panel.clip_contents = true
	_W.ctl(
		_header_panel,
		{
			"sb": _W.sb(Color("#1E120C"), Color(Illustrated.BRASS_DIM, 0.85), 1, 3, 10.0, 5.0),
			"sfh": Control.SIZE_EXPAND_FILL
		}
	)
	right.add_child(_header_panel)

	var wm_host := Control.new()
	wm_host.name = "WayHeaderWatermarkHost"
	wm_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wm_host.clip_contents = true
	wm_host.set_anchors_preset(Control.PRESET_FULL_RECT)
	_header_watermark.name = "WayHeaderWatermark"
	_header_watermark.texture = UiSymbols.ornament_texture("watermark_bagua", true)
	_header_watermark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_header_watermark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_header_watermark.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_header_watermark.modulate = Color(1.0, 0.94, 0.78, 0.05)
	_header_watermark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_watermark.anchor_left = 0.62
	_header_watermark.anchor_right = 1.0
	_header_watermark.anchor_top = 0.0
	_header_watermark.anchor_bottom = 1.0
	_header_watermark.offset_left = 0.0
	_header_watermark.offset_right = 16.0
	_header_watermark.offset_top = -24.0
	_header_watermark.offset_bottom = 24.0
	wm_host.add_child(_header_watermark)
	_header_panel.add_child(wm_host)

	var hdr_row := _W.hbox(_header_panel, 10, "WayHeaderRow", true)
	hdr_row.alignment = BoxContainer.ALIGNMENT_CENTER

	_header_badge_slot.name = "WayHeaderBadgeSlot"
	_header_badge_slot.custom_minimum_size = Vector2(56.0, 56.0)
	_header_badge_slot.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_header_badge_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header_badge_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr_row.add_child(_header_badge_slot)

	var hdr_center := _W.vbox(hdr_row, 2, "WayHeaderCenter", true)
	hdr_center.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var line1 := _W.hbox(hdr_center, 8, "WayHeaderLine1", true)
	line1.alignment = BoxContainer.ALIGNMENT_BEGIN
	_header_title.name = "WayHeaderTitle"
	_W.ctl(_header_title, {"fs": 17, "fc": Illustrated.BONE, "sfv": Control.SIZE_SHRINK_CENTER})
	line1.add_child(_header_title)

	_header_cat_pill.name = "WayHeaderCategoryPill"
	_header_cat_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header_cat_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_cat_pill.visible = false
	var cat_sb := Illustrated.recess(Color("#2A1B12"), Illustrated.BRASS_DIM, 1, 0.0, 3)
	cat_sb.content_margin_left = 7.0
	cat_sb.content_margin_right = 7.0
	cat_sb.content_margin_top = 1.0
	cat_sb.content_margin_bottom = 1.0
	_header_cat_pill.add_theme_stylebox_override(&"panel", cat_sb)
	_header_cat_label.name = "WayHeaderCategoryLabel"
	_W.ctl(_header_cat_label, {"fs": 11, "fc": Color("#F0DCB2"), "mf": Control.MOUSE_FILTER_IGNORE})
	_header_cat_pill.add_child(_header_cat_label)
	line1.add_child(_header_cat_pill)

	_header_gloss.name = "WayHeaderGloss"
	_header_gloss.clip_text = true
	_header_gloss.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_W.ctl(
		_header_gloss,
		{"fs": 12, "fc": NOTE_COLOUR, "sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_SHRINK_CENTER}
	)
	line1.add_child(_header_gloss)

	_header_quote.name = "WayHeaderQuote"
	_header_quote.bbcode_enabled = true
	_header_quote.fit_content = true
	_header_quote.scroll_active = false
	_header_quote.selection_enabled = false
	_header_quote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_header_quote.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_quote.visible = false
	_header_quote.add_theme_color_override(&"default_color", Color("#E2CCA2"))
	_header_quote.add_theme_font_size_override(&"normal_font_size", 12)
	_header_quote.add_theme_font_size_override(&"italics_font_size", 12)
	hdr_center.add_child(_header_quote)

	_header_sub.name = "WayHeaderSub"
	_header_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_W.ctl(
		_header_sub,
		{"fs": 12, "fc": NOTE_COLOUR, "sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_SHRINK_CENTER}
	)
	hdr_center.add_child(_header_sub)
	_header_stats_row.name = "WayHeaderThemeStats"
	_header_stats_row.add_theme_constant_override(&"separation", 4)
	_header_stats_row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_header_stats_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr_center.add_child(_header_stats_row)

	_header_right = _W.hbox(hdr_row, 8, "WayHeaderRight")
	_header_right.alignment = BoxContainer.ALIGNMENT_END
	_header_right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header_right.visible = false

	_header_progress_pill.name = "WayHeaderProgressPill"
	_header_progress_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var prog_sb := Illustrated.recess(Color("#251710"), Color(Illustrated.BRASS_DIM, 0.85), 1, 0.0, 3)
	prog_sb.content_margin_left = 8.0
	prog_sb.content_margin_right = 8.0
	prog_sb.content_margin_top = 4.0
	prog_sb.content_margin_bottom = 4.0
	_header_progress_pill.add_theme_stylebox_override(&"panel", prog_sb)
	var prog_col := _W.vbox(_header_progress_pill, 3, "WayHeaderProgressCol")
	var prog_row := _W.hbox(prog_col, 6, "WayHeaderProgressRow")
	prog_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_header_state_icon.name = "WayHeaderStateIcon"
	_header_state_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_header_state_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_header_state_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_header_state_icon.custom_minimum_size = Vector2(18.0, 18.0)
	_header_state_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header_state_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prog_row.add_child(_header_state_icon)
	_header_state.name = "WayHeaderState"
	_W.ctl(_header_state, {"fs": 13, "fc": STAT_COLOUR, "valign": VERTICAL_ALIGNMENT_CENTER})
	prog_row.add_child(_header_state)
	_header_cap_bar.name = "WayHeaderCapBar"
	_header_cap_bar.min_value = 0.0
	_header_cap_bar.max_value = 20.0
	_header_cap_bar.value = 0.0
	_header_cap_bar.show_percentage = false
	_header_cap_bar.custom_minimum_size = Vector2(132.0, 3.0)
	_header_cap_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_cap_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_cap_bar.add_theme_stylebox_override(&"background", _W.sb(Color("#120B07"), Color(Illustrated.BRASS_DIM, 0.4), 0, 1))
	_header_cap_bar.add_theme_stylebox_override(&"fill", _W.sb(Illustrated.BRASS, Color.TRANSPARENT, 0, 1))
	prog_col.add_child(_header_cap_bar)
	_header_right.add_child(_header_progress_pill)

	_btn_capstones.name = "WayCapstonesTipBtn"
	_btn_capstones.text = _clean_capstones_btn_text()
	_sync_capstones_btn_icon()
	_W.ctl(
		_btn_capstones,
		{"min": Vector2(0, 32), "sfv": Control.SIZE_SHRINK_CENTER, "fs": 13, "tip": capstone_tooltip_content}
	)
	var cb_sb := Illustrated.box(Color("#2A1B12"), Illustrated.BRASS, 1, 0.0, 3)
	cb_sb.content_margin_left = 10.0
	cb_sb.content_margin_right = 10.0
	cb_sb.content_margin_top = 4.0
	cb_sb.content_margin_bottom = 4.0
	_W.apply_btn_styles(
		_btn_capstones,
		cb_sb,
		Illustrated.box(Color("#3C2719"), Illustrated.BRASS, 2, 6.0, 3),
		cb_sb,
		null,
		false,
		{"c": Illustrated.BONE, "h": Illustrated.BONE}
	)
	_header_right.add_child(_btn_capstones)

	_advisor_strip.name = "WayAdvisorStrip"
	_W.ctl(_advisor_strip, {"sb": _W.sb(Color("#241910"), Color("#C9A25A", 0.85), 1, 3, 10.0, 4.0), "vis": false})
	_advisor_label.name = "WayAdvisorLabel"
	_advisor_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_W.ctl(_advisor_label, {"fs": 14, "fc": Color("#F3DFA8")})
	_advisor_strip.add_child(_advisor_label)
	right.add_child(_advisor_strip)

	_canvas_holder.name = "WayCanvasHolder"
	_W.ctl(_canvas_holder, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_EXPAND_FILL})
	right.add_child(_canvas_holder)

	_canvas = _WayCanvas.new(self)
	_canvas.name = "WayGraphCanvas"
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas_holder.add_child(_canvas)

	_node_card.name = "WayNodeCard"
	_node_card.accessibility_live = AccessibilityServer.LIVE_POLITE
	_W.ctl(
		_node_card,
		{"sb": _W.sb(CARD_BG, BORDER_BRASS, 2, 3, 10.0, 10.0), "mf": Control.MOUSE_FILTER_IGNORE, "vis": false}
	)
	_node_card_box.add_theme_constant_override("separation", 2)
	_node_card_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_node_card.add_child(_node_card_box)
	_canvas_holder.add_child(_node_card)

	_empty_panel.name = "WayEmptyPanel"
	_W.ctl(
		_empty_panel,
		{
			"sb": _W.sb(Color("#16100C", 0.94), Illustrated.BRASS_DIM, 1, 4, 18.0, 18.0),
			"min": Vector2(520, 0),
			"mf": Control.MOUSE_FILTER_IGNORE,
			"vis": false
		}
	)
	_empty_panel.set_anchors_preset(Control.PRESET_CENTER)
	_empty_panel.offset_left = -260.0
	_empty_panel.offset_right = 260.0
	_empty_panel.offset_top = -90.0
	_empty_panel.offset_bottom = 90.0
	var emp_col := _W.vbox(_empty_panel, 8)
	_empty_title.name = "WayEmptyTitle"
	_W.ctl(_empty_title, {"halign": HORIZONTAL_ALIGNMENT_CENTER, "fs": 19, "fc": STAT_COLOUR})
	emp_col.add_child(_empty_title)
	_empty_body.name = "WayEmptyBody"
	_empty_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_W.ctl(_empty_body, {"halign": HORIZONTAL_ALIGNMENT_CENTER, "fs": 15, "fc": NOTE_COLOUR})
	emp_col.add_child(_empty_body)
	_canvas_holder.add_child(_empty_panel)


func _clean_capstones_btn_text() -> String:
	return _t("ui.way.capstones_info").replace("◈", "").replace("◆", "").strip_edges()


func _sync_capstones_btn_icon() -> void:
	var cap_tex: Texture2D = UiSymbols.tex("seal_way_keystoned", colourblind)
	if cap_tex == null:
		cap_tex = UiSymbols.tex("badge_star_dao", colourblind)
	_btn_capstones.icon = cap_tex
	if cap_tex != null:
		_btn_capstones.expand_icon = false
		_btn_capstones.add_theme_constant_override(&"icon_max_width", 16)
		_btn_capstones.add_theme_constant_override(&"h_separation", 6)


## Refreshes static Way view chrome labels in place for the active [Loc].
func refresh_chrome_locale() -> void:
	_switcher_title.text = _t("ui.way.switcher_title")
	_btn_capstones.text = _clean_capstones_btn_text()
	_sync_capstones_btn_icon()
	var sw_ic_tex: Texture2D = UiSymbols.tex("badge_star_dao", colourblind)
	_switcher_icon.texture = sw_ic_tex
	_switcher_icon.visible = sw_ic_tex != null


## Returns the global [Rect2] of the graph canvas viewport so external overlays (zoom bar) dock strictly inside it.
func canvas_holder_global_rect() -> Rect2:
	if _canvas_holder != null and is_instance_valid(_canvas_holder):
		return _canvas_holder.get_global_rect()
	return get_global_rect()


## Updates canvas-local [Rect2] regions (e.g. bottom-left zoom bar) avoided by the floating D3 Node card (`R-9`).
func set_avoid_rects(rects: Array) -> void:
	_avoid_rects = rects.duplicate()
	if _node_card.visible and _card_node_id >= 0 and _canvas != null:
		_place_node_card(_canvas.screen_pos_of(_card_node_id))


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
	_delta_cache_key = ""
	_delta_cache_val.clear()
	locked = is_locked or bool(_data.get("event_waiting", false))
	_node_cost = maxi(1, int(_data.get("node_cost", 2)))
	_ways = Array(_data.get("ways", []))
	_switcher_panel.custom_minimum_size.x = 240.0 if compact else 268.0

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
	_canvas.set_accessibility(
		reduced_motion or (DisplayServer.accessibility_should_reduce_animation() == 1), colourblind
	)
	if prev_active != _active_way_id:
		_canvas.clear_transient_vfx()
	if _active_way_id != "" and not active_w.is_empty():
		var cur_open: Dictionary = {}
		for raw_oid in Array(active_w.get("open_nodes", [])):
			cur_open[int(raw_oid)] = true
		if _prev_open_by_way.has(_active_way_id) and prev_active == _active_way_id:
			var prev_open: Dictionary = _prev_open_by_way[_active_way_id] as Dictionary
			if not prev_open.is_empty():
				var seen_edges: Dictionary = {}
				for raw_nid in cur_open:
					var nid: int = int(raw_nid)
					if not prev_open.has(nid):
						_canvas.trigger_node_awakening(nid, seen_edges)
		_prev_open_by_way[_active_way_id] = cur_open
	if prev_active != _active_way_id or not _canvas.is_fitted():
		_canvas.fit()
	if _search_query != "":
		apply_search(_search_query)
	_rebuild_switcher()
	_sync_header_and_empty()
	_hide_card()
	_canvas.redraw_all()


## Triggers a PoE-style radial awakening shockwave and molten-gold edge pulses on Way node [param node_id].
func trigger_way_node_awakening(node_id: int) -> void:
	if _canvas != null:
		_canvas.trigger_node_awakening(node_id, {})


## Number of currently playing Way node awakening bursts (for tests).
func active_awakening_count() -> int:
	return _canvas.active_burst_count() if _canvas != null else 0


## Number of currently playing Way travelling edge pulses (for tests).
func active_edge_pulse_count() -> int:
	return _canvas.active_edge_pulse_count() if _canvas != null else 0


## Clears tracked open-node diff snapshots and transient Way VFX (call on Load / New Game).
func reset_vfx_state() -> void:
	_prev_open_by_way.clear()
	if _canvas != null:
		_canvas.clear_transient_vfx()


## Applies reduced-motion and red-green colourblind settings.
func set_accessibility(reduced_on: bool, colourblind_on: bool) -> void:
	var cb_changed: bool = colourblind != colourblind_on
	reduced_motion = reduced_on or (DisplayServer.accessibility_should_reduce_animation() == 1)
	colourblind = colourblind_on
	if _canvas != null:
		_canvas.set_accessibility(reduced_motion, colourblind)
	if cb_changed and not _data.is_empty():
		_sync_capstones_btn_icon()
		_rebuild_switcher()
		_sync_header_and_empty()
		if _node_card.visible and _card_node_id >= 0:
			var refresh_id: int = _card_node_id
			_card_node_id = -2
			_show_card(refresh_id, _canvas.screen_pos_of(refresh_id) if _canvas != null else Vector2.ZERO)


func _state_colour(state: String) -> Color:
	if colourblind and state == "mastered":
		return CB_AFFINITY_COLOUR
	return STATE_COLOURS.get(state, STAT_COLOUR)


func _class_colour(k: String) -> Color:
	if colourblind and k == "capstone":
		return CB_CAPSTONE_COLOUR
	return CLASS_COLOURS.get(k, Illustrated.BONE)


func _affinity_colour() -> Color:
	return CB_AFFINITY_COLOUR if colourblind else AFFINITY_COLOUR


func _warn_colour() -> Color:
	return CB_WARN_COLOUR if colourblind else WARN_COLOUR


func _rival_colour() -> Color:
	return CB_RIVAL_COLOUR if colourblind else RIVAL_COLOUR


func _shortfall_colour() -> Color:
	return CB_SHORTFALL_COLOUR if colourblind else SHORTFALL_COLOUR


func _match_colour() -> Color:
	return CB_MATCH_COLOUR if colourblind else MATCH_COLOUR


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
	_canvas.clear_transient_vfx()
	_canvas.setup_way(w)
	if not w.is_empty():
		var cur_open_sw: Dictionary = {}
		for raw_oid in Array(w.get("open_nodes", [])):
			cur_open_sw[int(raw_oid)] = true
		_prev_open_by_way[_active_way_id] = cur_open_sw
	_canvas.fit()
	if _search_query != "":
		apply_search(_search_query)
	_rebuild_switcher()
	_sync_header_and_empty()
	_canvas.redraw_all()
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
	_delta_cache_key = ""
	_delta_cache_val.clear()
	_hide_card()
	_rebuild_switcher()
	_sync_header_and_empty()
	if _canvas != null:
		_canvas.set_route([])
		_canvas.queue_redraw()
	plan_changed.emit()


## Overrides the known respec pill count forwarded by [DaoDoScreen] (`< 0` clears override).
func set_respec_pills(count: int) -> void:
	_has_respec_pills_override = count >= 0
	_respec_pills_override = maxi(0, count)


## Clears any forwarded respec pill count override.
func clear_respec_pills_override() -> void:
	_has_respec_pills_override = false
	_respec_pills_override = 0


## Cancels an armed inline leaf-node unallocate prompt if open. Returns true when handled.
func cancel_inline() -> bool:
	if _armed_refund_node >= 0:
		var nid: int = _armed_refund_node
		_armed_refund_node = -1
		if _card_pinned and nid >= 0 and _node_map_cache.has(nid):
			_refresh_node_card(nid)
		return true
	return false


static func _is_truthy_not_run(v: Variant) -> bool:
	if v is bool:
		return v as bool
	if v is String:
		var s: String = (v as String).strip_edges().to_lower()
		return s != "" and s != "false" and s != "0"
	if v is int:
		return int(v) != 0
	return false


## True when [param nd]'s effect is an active out-of-fight rule (`Innate Understanding`, `The Avatar Walks`,
## or `out_of_fight_live == true` in `effect_not_run` from [method GameQuery.way_effect_not_run_map]).
func is_node_out_of_fight_live(nd: Dictionary) -> bool:
	if bool(nd.get("out_of_fight_live", false)):
		return true
	var eff: String = str(nd.get("effect", "")).strip_edges()
	if eff == "":
		return false
	if effect_not_run.has(eff):
		var raw_e: Variant = effect_not_run[eff]
		if raw_e is Dictionary:
			return bool((raw_e as Dictionary).get("out_of_fight_live", false))
	return OUT_OF_FIGHT_LIVE_EFFECTS.has(eff)


## True when [param nd]'s combat effect is genuinely unimplemented (`not_run` without `out_of_fight_live`).
func is_node_not_run(nd: Dictionary) -> bool:
	if is_node_out_of_fight_live(nd):
		return false
	if _is_truthy_not_run(nd.get("not_run", false)):
		return true
	var eff: String = str(nd.get("effect", "")).strip_edges()
	if eff == "":
		return false
	if effect_not_run.has(eff):
		var raw_e: Variant = effect_not_run[eff]
		if raw_e is Dictionary:
			var ed: Dictionary = raw_e as Dictionary
			return _is_truthy_not_run(ed.get("not_run", false)) and not bool(ed.get("out_of_fight_live", false))
		return _is_truthy_not_run(raw_e)
	return false


func _way_respec_cost_lt(nd: Dictionary = {}) -> int:
	if nd.has("respec_cost_lt") and int(nd.get("respec_cost_lt", -1)) >= 0:
		return int(nd.get("respec_cost_lt", 0))
	if _data.has("way_respec_cost_lt") and int(_data.get("way_respec_cost_lt", -1)) >= 0:
		return int(_data.get("way_respec_cost_lt", 0))
	var realm_i: int = clampi(int(_data.get("realm", 0)), 0, DaoDoTree.RESPEC_COST_LT_BY_REALM.size() - 1)
	var mult: int = maxi(1, int(_data.get("way_respec_cost_mult", DaoWay.respec_cost_mult(null))))
	return int(DaoDoTree.RESPEC_COST_LT_BY_REALM[realm_i]) * mult


func _can_offer_respec_pill() -> bool:
	if _data.has("respec_pills"):
		return int(_data.get("respec_pills", 0)) > 0
	if _has_respec_pills_override:
		return _respec_pills_override > 0
	return false


## Evaluates whether open node [param node_id] in [param way_id] (default: active Way) is a
## connectivity-safe leaf eligible for within-Way respec (`DaoWay.can_unallocate_way_node` parity).
func can_unallocate_node(node_id: int, way_id: String = "") -> Dictionary:
	var wid: String = way_id if way_id != "" else _active_way_id
	var w: Dictionary = _way_by_id(wid)
	if w.is_empty():
		return {"ok": false, "reason_code": "unknown_way", "cost_lt": 0}
	var built: Array = _build_way_graph(w, true) if wid != _active_way_id else [_node_map_cache, _adj_cache]
	var nmap: Dictionary = built[0] as Dictionary
	var adj: Dictionary = built[1] as Dictionary
	if not nmap.has(node_id):
		return {"ok": false, "reason_code": "unknown_node", "cost_lt": 0}
	var nd: Dictionary = nmap[node_id] as Dictionary
	if nd.has("can_unallocate"):
		var ok_ovr: bool = bool(nd.get("can_unallocate", false))
		return {
			"ok": ok_ovr,
			"reason_code": str(nd.get("unallocate_reason_code", "" if ok_ovr else "would_disconnect")),
			"cost_lt": _way_respec_cost_lt(nd) if ok_ovr else 0,
			"refunded_points": _node_cost if ok_ovr else 0,
		}
	var start_id: int = int(w.get("start_id", 0))
	if node_id == start_id:
		return {"ok": false, "reason_code": "root_node", "cost_lt": 0}
	var open_set: Dictionary = {}
	for raw_oid in Array(w.get("open_nodes", [])):
		open_set[int(raw_oid)] = true
	if not open_set.has(node_id):
		return {"ok": false, "reason_code": "not_allocated", "cost_lt": 0}
	if (
		wid == DaoWay.AVATAR_WAY_ID
		and str(nd.get("effect", "")) == DaoWay.AVATAR_CAPSTONE_EFFECT
		and (
			str(_data.get("avatar_way_id", "")) != ""
			or Array(_data.get("ways_unlocked", [])).size() > DaoWay.BASE_MAX_WAYS
		)
	):
		return {"ok": false, "reason_code": "avatar_fifth_way_bound", "cost_lt": 0}
	var remain_set: Dictionary = {}
	for raw_oid in open_set.keys():
		var oid: int = int(raw_oid)
		if oid != node_id:
			remain_set[oid] = true
	if remain_set.has(start_id):
		var visited: Dictionary = {start_id: true}
		var queue: Array[int] = [start_id]
		var qh: int = 0
		while qh < queue.size():
			var cur: int = queue[qh]
			qh += 1
			for nb in adj.get(cur, PackedInt32Array()) as PackedInt32Array:
				var nbi: int = int(nb)
				if remain_set.has(nbi) and not visited.has(nbi):
					visited[nbi] = true
					queue.append(nbi)
		var disconnected: int = remain_set.size() - visited.size()
		if disconnected > 0:
			return {
				"ok": false,
				"reason_code": "would_disconnect",
				"disconnected": disconnected,
				"cost_lt": 0,
			}
	return {
		"ok": true,
		"reason_code": "",
		"cost_lt": _way_respec_cost_lt(nd),
		"refunded_points": _node_cost,
	}


func _arm_refund_node(node_id: int) -> void:
	if locked:
		return
	_armed_refund_node = node_id
	_card_pinned = true
	_refresh_node_card(node_id)


func _cancel_refund_node(node_id: int) -> void:
	_armed_refund_node = -1
	if _card_pinned and _node_map_cache.has(node_id):
		_refresh_node_card(node_id)


func _commit_unallocate_way_node(node_id: int, use_pill: bool) -> void:
	if locked or _active_way_id == "":
		return
	var wid: String = _active_way_id
	_armed_refund_node = -1
	_card_pinned = false
	_hide_card()
	action_requested.emit("unallocate_way_node", [wid, node_id, use_pill])


## Clears the current keyboard/click node selection and hides the floating D3 Node card.
func clear_selection() -> bool:
	if _selected_node_id >= 0 or _node_card.visible or _card_pinned or _armed_refund_node >= 0:
		_selected_node_id = -1
		_hovered_node_id = -1
		_card_pinned = false
		_armed_refund_node = -1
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
## and everything planned after it if already in `_plan`, or pins the D3 card for an open node so
## eligible leaf nodes can be unallocated (`session.unallocate_way_node`). Returns true when `_plan` changed.
func click_node(node_id: int) -> bool:
	graph_interacted.emit()
	if node_id < 0 or not _node_map_cache.has(node_id):
		return false
	_selected_node_id = node_id
	var nd: Dictionary = _node_map_cache[node_id] as Dictionary
	if bool(nd.get("open", false)):
		if _armed_refund_node != node_id:
			_armed_refund_node = -1
		_card_pinned = true
		_refresh_node_card(node_id)
		return false
	_card_pinned = false
	_armed_refund_node = -1
	if locked:
		_refresh_node_card(node_id)
		return false
	if _plan_way_id == _active_way_id:
		var idx: int = _plan.find(node_id)
		if idx >= 0:
			_plan = _plan.slice(0, idx)
			if _plan.is_empty():
				_plan_way_id = ""
			_rebuild_switcher()
			_sync_header_and_empty()
			_refresh_node_card(node_id)
			plan_changed.emit()
			return true
	return plan_route_to(node_id)


func _refresh_node_card(node_id: int) -> void:
	_card_node_id = -2
	if _canvas != null:
		_show_card(node_id, _canvas.screen_pos_of(node_id))
		_canvas.queue_redraw()


## Plans the shortest legal route to [param node_id] on the active Way. Returns true if nodes were added.
func plan_route_to(node_id: int) -> bool:
	if locked or _active_way_id == "" or not _node_map_cache.has(node_id):
		return false
	if _plan_way_id != "" and _plan_way_id != _active_way_id:
		_plan.clear()
		_plan_way_id = ""
	var route_info: Dictionary = compute_route(node_id)
	if not bool(route_info.get("ok", false)):
		_refresh_node_card(node_id)
		return false
	var r: Array = Array(route_info.get("route", []))
	if r.is_empty():
		return false
	_plan_way_id = _active_way_id
	for raw_n in r:
		if not _plan.has(int(raw_n)):
			_plan.append(int(raw_n))
	_selected_node_id = node_id
	_rebuild_switcher()
	_sync_header_and_empty()
	_refresh_node_card(node_id)
	plan_changed.emit()
	return true


## Computes the shortest legal BFS route from `open ∪ active_plan` to [param target_id] inside the active Way.
## Returns `{ok, route, cost, shortfall, reason, route_stats}`.
func compute_route(target_id: int) -> Dictionary:
	var fail := func(msg: String) -> Dictionary:
		return {"ok": false, "route": [], "cost": 0, "shortfall": 0, "reason": msg, "route_stats": []}
	var w: Dictionary = active_way()
	if w.is_empty() or not _node_map_cache.has(target_id):
		return fail.call(_t("ui.way.err.unknown_node"))
	var nd: Dictionary = _node_map_cache[target_id] as Dictionary
	if bool(nd.get("open", false)):
		return fail.call(_t("ui.dao_do.allocated"))
	if _plan_way_id == _active_way_id and _plan.has(target_id):
		return fail.call(_t("ui.dao_do.in_the_plan_click_to_take_it_out"))
	if bool(nd.get("rival_locked", false)):
		return fail.call(str(nd.get("lock_reason", _t("ui.way.err.rival_locked"))))
	if bool(nd.get("dead_end", false)):
		return fail.call(str(nd.get("lock_reason", _t("ui.way.err.shared_minor_held"))))
	var plan_rival_msg: String = _plan_rival_conflict_reason(nd)
	if plan_rival_msg != "":
		return fail.call(plan_rival_msg)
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
		parent[int(oid)] = int(oid)
		queue.append(int(oid))
	var head: int = 0
	var found: bool = false
	while head < queue.size() and not found:
		var u: int = queue[head]
		head += 1
		for v in _adj_cache.get(u, PackedInt32Array()) as PackedInt32Array:
			if parent.has(v):
				continue
			if v != target_id:
				var vnd: Dictionary = _node_map_cache.get(v, {}) as Dictionary
				if (
					vnd.is_empty()
					or bool(vnd.get("rival_locked", false))
					or bool(vnd.get("dead_end", false))
					or _plan_rival_conflict_reason(vnd) != ""
				):
					continue
			parent[v] = u
			if v == target_id:
				found = true
				break
			queue.append(v)
	if not found:
		return fail.call(_t("ui.way.err.no_legal_route"))
	var rev: Array = []
	var cur: int = target_id
	while not owned.has(cur):
		rev.append(cur)
		cur = int(parent[cur])
	rev.reverse()
	var route_cost: int = rev.size() * _node_cost
	return {
		"ok": true,
		"route": rev,
		"cost": route_cost,
		"shortfall": maxi(0, route_cost - maxi(0, int(_data.get("points", 0)) - plan_cost())),
		"reason": "",
		"route_stats": _summarize_nodes(rev)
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
	var world_dir := Vector2(dir.x, -dir.y).normalized()
	var p0 := Vector2(float(from_nd.get("x", 0.0)), float(from_nd.get("y", 0.0)))
	var best: int = -1
	var best_score: float = -INF
	for nb in _adj_cache.get(from_id, PackedInt32Array()) as PackedInt32Array:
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
		return {"id": "way_capstones_empty", "title": _t("ui.way.capstones_title"), "summary": _t("ui.way.empty_short")}
	var lines: Array = []
	var cap_count: int = 0
	for raw_n in Array(w.get("nodes", [])):
		if not (raw_n is Dictionary) or str((raw_n as Dictionary).get("kind", "")) != "capstone":
			continue
		var nd: Dictionary = raw_n as Dictionary
		cap_count += 1
		var status_tag: String = (
			(" [" + _t("ui.dao_do.allocated") + "]")
			if bool(nd.get("open", false))
			else ((" [" + _t("ui.way.rival_locked_tag") + "]") if bool(nd.get("rival_locked", false)) else "")
		)
		var rivals: Array = Array(nd.get("rivals", []))
		var riv_part: String = (
			(
				" · %s: %s"
				% [
					_t("ui.way.rivals_label"),
					", ".join(PackedStringArray(rivals.map(func(x): return _format_rival_ref(str(x), true))))
				]
			)
			if not rivals.is_empty()
			else ""
		)
		var closes: String = str(nd.get("closes", ""))
		var nr_tag: String = (
			(" [" + _tf("ui.way.not_run_short", "Out-of-fight · not yet active") + "]")
			if is_node_not_run(nd)
			else ""
		)
		lines.append(
			(
				"• %s%s%s — %s%s"
				% [
					str(nd.get("name", "#%d" % int(nd.get("id", -1)))),
					status_tag,
					nr_tag,
					("%s: %s" % [_t("ui.way.closes_label"), closes]) if closes != "" else "",
					riv_part
				]
			)
		)
	return {
		"id": "way_capstones:" + _active_way_id,
		"title": "%s — %s" % [str(w.get("name", _active_way_id)), _t("ui.way.capstones_title")],
		"fact":
		(
			"%s · %s · %d %s"
			% [
				str(w.get("title", "")),
				_state_label(str(w.get("state", "glimpsed"))),
				cap_count,
				_t("ui.way.capstones_word")
			]
		),
		"summary": "",
		"lines": lines
	}


## Builds rich `TooltipLayer` content for a single Way node (capstone, Effect, rivals, curved marginal gains).
func node_tooltip_content(node_id: int) -> Dictionary:
	var nd: Dictionary = _node_map_cache.get(node_id, {}) as Dictionary
	if nd.is_empty():
		return {}
	var l_ref: Loc = _loc()
	var lines: Array = Array(nd.get("mod_lines", [])).map(func(ml): return DaoDoScreen.format_stat_line(str(ml), l_ref))
	for mg in Array(nd.get("marginal_gains", [])):
		if mg is Dictionary:
			var mline: String = _format_marginal_line(mg as Dictionary)
			if mline != "":
				lines.append(mline)
	var eff: String = str(nd.get("effect", ""))
	if eff != "":
		lines.append("%s: %s" % [_t("ui.dao_do.effect"), eff])
		if str(effect_rules.get(eff, "")) != "":
			lines.append(str(effect_rules[eff]))
	if is_node_out_of_fight_live(nd):
		lines.append(_tf("ui.way.out_of_fight_active_badge", "Out-of-fight rule — active"))
	elif is_node_not_run(nd):
		lines.append(_tf("ui.way.not_run_badge", "Out-of-fight rule — not yet active"))
	if str(nd.get("closes", "")) != "":
		lines.append(_t("ui.dao_do.price", {"p0": str(nd.get("closes", ""))}))
	if bool(nd.get("rival_locked", false)):
		lines.append("✗ " + str(nd.get("lock_reason", "")))
	elif bool(nd.get("shared_minor_duplicate", false)):
		lines.append(str(nd.get("lock_reason", _t("ui.way.shared_minor_suppressed"))))
	if str(nd.get("kind", "small")) != "start":
		lines.append(
			_tf(
				"ui.way.respec_policy_note",
				"Way slots are permanent; leaf nodes within a Way can be unallocated ({cost} LT or Tẩy Mạch Đan).",
				{"cost": _way_respec_cost_lt(nd)}
			)
		)
	return {
		"id": "way_node:%s:%d" % [_active_way_id, node_id],
		"title": str(nd.get("name", "#%d" % node_id)),
		"fact":
		(
			"%s · %s · %d pts"
			% [
				_kind_label(str(nd.get("kind", "small")), str(nd.get("effect_tier", ""))),
				_facet_label(str(nd.get("facet", ""))),
				int(nd.get("cost", _node_cost))
			]
		),
		"summary": str(nd.get("advisor_text", "")),
		"lines": lines
	}


func _way_by_id(wid: String) -> Dictionary:
	for raw_w in _ways:
		if raw_w is Dictionary and str((raw_w as Dictionary).get("id", "")) == wid:
			return raw_w as Dictionary
	return {}


static func _build_way_graph(w: Dictionary, dedup: bool = true) -> Array:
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
			for pair in [[u, v], [v, u]]:
				if adj.has(pair[0]):
					var arr: PackedInt32Array = adj[pair[0]] as PackedInt32Array
					if not dedup or not arr.has(pair[1]):
						arr.append(pair[1])
						adj[pair[0]] = arr
	return [nmap, adj]


func _rebuild_active_caches(w: Dictionary) -> void:
	_node_map_cache.clear()
	_adj_cache.clear()
	_search_index.clear()
	_search_index_dirty = true
	if w.is_empty():
		return
	var built: Array = _build_way_graph(w, true)
	_node_map_cache = built[0]
	_adj_cache = built[1]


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
		var eff: String = str(nd.get("effect", ""))
		var words := PackedStringArray(
			[
				str(nd.get("name", "")),
				str(nd.get("kind", "")),
				str(facet_names.get(str(nd.get("facet", "")), "")),
				eff,
				str(nd.get("closes", "")),
				str(effect_rules.get(eff, ""))
			]
		)
		for ml in Array(nd.get("mod_lines", [])):
			words.append(str(ml))
		for raw_m in Array(nd.get("mods", [])):
			if raw_m is Dictionary:
				words.append(str((raw_m as Dictionary).get("stat", "")).replace("_", " "))
		_search_index[int(nd.get("id", -1))] = TextNorm.fold(" ".join(words))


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
	var built: Array = _build_way_graph(w, false)
	var nmap: Dictionary = built[0]
	var adj: Dictionary = built[1]
	var kept: Array = []
	for raw_p in _plan:
		var nid: int = int(raw_p)
		if open_set.has(nid) or not nmap.has(nid):
			continue
		var nd: Dictionary = nmap[nid] as Dictionary
		if bool(nd.get("rival_locked", false)) or bool(nd.get("dead_end", false)):
			continue
		var has_nb: bool = false
		for nb in adj.get(nid, PackedInt32Array()) as PackedInt32Array:
			if open_set.has(nb):
				has_nb = true
				break
		if has_nb:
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
		if my_rivals.has(pref) or Array(pnd.get("rivals", [])).has(my_ref):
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
			var entry: String = (
				"%s: %s"
				% [
					_t("ui.way.kind.capstone" if str(nd.get("kind", "")) == "capstone" else "ui.dao_do.effect"),
					str(nd.get("name", eff))
				]
			)
			if not lines.has(entry):
				lines.append(entry)
		for raw_ml in Array(nd.get("mod_lines", [])):
			var ml: String = str(raw_ml)
			if not stat_counts.has(ml):
				stat_counts[ml] = 0
				order.append(ml)
			stat_counts[ml] = int(stat_counts[ml]) + 1
	for ml in order:
		lines.append(("%s (×%d)" % [ml, int(stat_counts[ml])]) if int(stat_counts[ml]) > 1 else ml)
	return lines


static func _state_seal_id(state: String) -> String:
	match state.strip_edges().to_lower():
		"mastered":
			return "seal_way_mastered"
		"keystoned":
			return "seal_way_keystoned"
	return "seal_way_glimpsed"


func _category_label(cat: String) -> String:
	var c: String = cat.strip_edges().to_lower()
	if c == "":
		return ""
	var l: Loc = _loc()
	if l != null:
		var ck: String = "ui.way.category." + c
		if l.has_key(ck):
			return l.t(ck)
		var ov: String = l.resolve_optional_data("dao_categories", c, "name")
		if ov != "":
			return ov
	return _t_dyn(c.capitalize())


func _stat_pill_label(stat_id: String) -> String:
	var s: String = stat_id.strip_edges()
	if s == "":
		return ""
	var l: Loc = _loc()
	if l != null:
		if l.fmt != null:
			var disp: String = l.fmt.stat_name(s)
			if disp != "" and disp != s:
				return disp
		var ov: String = l.resolve_optional_data("character_stat_labels", s, "name")
		if ov != "":
			return ov
	return s.trim_suffix("_pct").replace("_", " ").capitalize()


func _accent_for_display(w: Dictionary) -> Color:
	var acc: Color = DaoWayIcons.accent_color(w)
	if colourblind and acc.g > acc.r + 0.12 and acc.g > acc.b + 0.12:
		return CB_AFFINITY_COLOUR
	return acc


func _on_switcher_card_input(event: InputEvent, wid: String) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			select_way(wid)
			var card: Control = _switcher_cards.get(wid) as Control
			if card != null and is_instance_valid(card):
				card.grab_focus()
			accept_event()
	elif event is InputEventKey:
		var ke := event as InputEventKey
		if (
			ke.pressed
			and not ke.echo
			and (
				ke.physical_keycode == KEY_ENTER
				or ke.physical_keycode == KEY_KP_ENTER
				or ke.physical_keycode == KEY_SPACE
			)
		):
			select_way(wid)
			accept_event()
	elif event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		if jb.pressed and jb.button_index == JOY_BUTTON_A:
			select_way(wid)
			accept_event()


func _style_switcher_card(card: PanelContainer, is_sel: bool, is_hov: bool, is_foc: bool, accent: Color) -> void:
	var bg: Color = Color("#342116") if is_sel else (Color("#2D1C13") if is_hov else Color("#22150E"))
	var bd: Color = (
		Illustrated.BRASS.lerp(accent, 0.35)
		if is_sel
		else (Illustrated.BRASS if (is_hov or is_foc) else Color(Illustrated.BRASS_DIM, 0.72))
	)
	var sb := Illustrated.box(bg, bd, 2 if is_sel else 1, 0.0, 3)
	sb.content_margin_left = 0.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 0.0
	sb.content_margin_bottom = 0.0
	card.add_theme_stylebox_override(&"panel", sb)


func _on_switcher_card_state(wid: String, meta_key: StringName, on: bool) -> void:
	var card: PanelContainer = _switcher_cards.get(wid) as PanelContainer
	if card == null or not is_instance_valid(card):
		return
	card.set_meta(meta_key, on)
	var is_sel: bool = wid == _active_way_id
	var is_hov: bool = bool(card.get_meta(&"hovered", false))
	var is_foc: bool = bool(card.get_meta(&"focused", false))
	var acc: Color = card.get_meta(&"way_accent", DaoWayIcons.DEFAULT_ACCENT) as Color
	_style_switcher_card(card, is_sel, is_hov, is_foc, acc)


func _rebuild_switcher() -> void:
	_W.clear(_switcher_list)
	_switcher_cards.clear()
	_switcher_count.text = (
		"(%d/%d)" % [_ways.size(), maxi(DaoWay.BASE_MAX_WAYS, int(_data.get("max_ways", DaoWay.BASE_MAX_WAYS)))]
	)
	if _ways.is_empty():
		_W.wlbl(_switcher_list, _t("ui.way.no_ways_glimpsed_short"), 14, NOTE_COLOUR)
		return
	var unique_icons: Dictionary = DaoWayIcons.icon_textures_unique(_ways)
	var cap_threshold: float = maxf(1.0, float(10 * _node_cost))
	for raw_w in _ways:
		var w: Dictionary = raw_w as Dictionary
		var wid: String = str(w.get("id", ""))
		var wname: String = str(w.get("name", wid))
		var wtitle: String = str(w.get("title", ""))
		var state: String = str(w.get("state", "glimpsed"))
		var is_avatar: bool = bool(w.get("is_avatar_dao", false))
		var state_lbl: String = _state_label(state)
		var open_n: int = Array(w.get("open_nodes", [])).size()
		var total_n: int = Array(w.get("nodes", [])).size()
		var pts_spent: int = int(w.get("points_spent", 0))
		var planned_pts: int = plan_cost() if _plan_way_id == wid else 0
		var is_sel: bool = wid == _active_way_id
		var pts_s: String = "%d pts" % pts_spent + ((" (+%d)" % planned_pts) if planned_pts > 0 else "")
		var av_tag: String = (" · " + _t("ui.way.avatar_badge")) if is_avatar else ""
		var facet_list := PackedStringArray()
		for raw_f in Array(w.get("facets", [])):
			if raw_f is Dictionary:
				facet_list.append(
					(
						"%s (%s)"
						% [str((raw_f as Dictionary).get("name", "")), str((raw_f as Dictionary).get("gloss", ""))]
					)
				)
		var tip_lines: Array = [_t("ui.way.facets_prefix", {"facets": ", ".join(facet_list)})]
		if is_avatar:
			tip_lines.append(_t("ui.way.avatar_stat_notice"))
		var wquote_sw: String = _resolve_way_quote(wid, w)
		var sw_tip: Dictionary = {
			"id": "way_switch:" + wid,
			"title": "%s — %s" % [wname, wtitle],
			"fact": "%s%s · %d/%d nodes · %s" % [state_lbl, av_tag, open_n, total_n, pts_s],
			"summary": "%s — %s" % [str(w.get("gloss", "")), str(w.get("summary", ""))],
			"lines": tip_lines
		}
		if wquote_sw != "":
			sw_tip["epigraph"] = wquote_sw

		var acc_col: Color = _accent_for_display(w)
		var card := PanelContainer.new()
		card.name = "WayBtn_" + wid
		_W.ctl(
			card,
			{
				"min": Vector2(0.0, 72.0),
				"sfh": Control.SIZE_EXPAND_FILL,
				"fm": Control.FOCUS_ALL,
				"mf": Control.MOUSE_FILTER_STOP,
				"tip": sw_tip,
				"a11y":
				(
					"%s, %s%s, %d of %d nodes, %s"
					% [
						wname,
						state_lbl,
						(", " + _t("ui.way.avatar_badge")) if is_avatar else "",
						open_n,
						total_n,
						pts_s
					]
				)
			}
		)
		card.set_meta(&"way_id", wid)
		card.set_meta(&"way_accent", acc_col)
		card.set_meta(&"hovered", false)
		card.set_meta(&"focused", false)
		_style_switcher_card(card, is_sel, false, false, acc_col)

		var outer_row := _W.hbox(card, 0, "WayCardRow", true)
		outer_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		outer_row.size_flags_vertical = Control.SIZE_EXPAND_FILL

		var stripe := ColorRect.new()
		stripe.name = "WayAccentStripe"
		stripe.color = acc_col if is_sel else Color(acc_col, 0.78)
		stripe.custom_minimum_size = Vector2(3.0, 0.0)
		stripe.size_flags_vertical = Control.SIZE_EXPAND_FILL
		stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		outer_row.add_child(stripe)

		var pad_m := _W.margin(outer_row, 8, 5, 2, 5, true)
		pad_m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pad_m.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var content_row := _W.hbox(pad_m, 8, "WayCardContent", true)
		content_row.alignment = BoxContainer.ALIGNMENT_CENTER
		content_row.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var badge_tex: Texture2D = unique_icons.get(wid, null) as Texture2D
		var badge: PanelContainer = Illustrated.dao_way_badge(w, 36.0, null, badge_tex)
		badge.name = "WayCardBadge"
		content_row.add_child(badge)

		var info_col := _W.vbox(content_row, 2, "WayCardInfo", true)
		info_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		info_col.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var title_row := _W.hbox(info_col, 4, "WayCardTitleRow", true)
		title_row.alignment = BoxContainer.ALIGNMENT_CENTER
		title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var name_lbl := _W.lbl(
			title_row,
			wname,
			14,
			_state_colour(state) if is_sel else Illustrated.BONE,
			false,
			&"",
			"WayCardName"
		)
		name_lbl.clip_text = true
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var seal_tex: Texture2D = UiSymbols.tex(_state_seal_id(state), colourblind)
		if seal_tex != null:
			var seal_ic := _W.tex_rect(
				title_row, seal_tex, Vector2(16.0, 16.0), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "WayStateSeal"
			)
			seal_ic.size_flags_horizontal = Control.SIZE_SHRINK_END
			seal_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			seal_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE

		if wtitle != "":
			var sub_lbl := _W.lbl(
				info_col,
				wtitle,
				11,
				NOTE_COLOUR,
				false,
				&"",
				"WayCardSubtitle"
			)
			sub_lbl.clip_text = true
			sub_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			sub_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var meta_lbl := _W.lbl(
			info_col,
			"%d/%d · %s%s" % [open_n, total_n, pts_s, av_tag],
			11,
			STAT_COLOUR if is_sel else Color("#DEC48D"),
			false,
			&"",
			"WayCardMeta"
		)
		meta_lbl.clip_text = true
		meta_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		meta_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meta_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var bar := ProgressBar.new()
		bar.name = "WayCardProgress"
		bar.min_value = 0.0
		bar.max_value = cap_threshold
		bar.value = clampf(float(pts_spent + planned_pts), 0.0, cap_threshold)
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0.0, 3.0)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var reached_cap: bool = state in ["keystoned", "mastered"] or float(pts_spent) >= cap_threshold
		var fill_col: Color = _affinity_colour() if reached_cap else Illustrated.BRASS
		bar.add_theme_stylebox_override(&"background", _W.sb(Color("#120B07"), Color.TRANSPARENT, 0, 1))
		bar.add_theme_stylebox_override(&"fill", _W.sb(fill_col, Color.TRANSPARENT, 0, 1))
		info_col.add_child(bar)

		TooltipLayer.set_clickable(card, true)
		card.gui_input.connect(_on_switcher_card_input.bind(wid))
		card.mouse_entered.connect(_on_switcher_card_state.bind(wid, &"hovered", true))
		card.mouse_exited.connect(_on_switcher_card_state.bind(wid, &"hovered", false))
		card.focus_entered.connect(_on_switcher_card_state.bind(wid, &"focused", true))
		card.focus_exited.connect(_on_switcher_card_state.bind(wid, &"focused", false))
		_switcher_list.add_child(card)
		_switcher_cards[wid] = card


func _resolve_way_quote(way_id: String, w: Dictionary = {}) -> String:
	var l: Loc = _loc()
	if l != null and way_id != "":
		var ov: String = l.resolve_optional_data("dao", way_id, "dao_quote")
		if ov != "":
			return ov
	return str(w.get("dao_quote", "")).strip_edges()


func _sync_header_and_empty() -> void:
	var unspent: int = int(_data.get("points", 0))
	var realm_i: int = int(_data.get("realm", 0))
	var realm_min: int = int(_data.get("glimpse_realm_min", 1))
	var adv_params := {"unspent": unspent, "cost": _node_cost, "cap_pts": 10 * _node_cost}
	var adv_text: String = (
		_t(
			(
				"ui.way.advisor_avatar_glimpse"
				if str(_data.get("glimpse_slot_key", "")) == DaoWay.AVATAR_GLIMPSE_KEY
				else "ui.way.advisor_unused_glimpse"
			),
			adv_params
		)
		if (bool(_data.get("can_glimpse", false)) and realm_i >= realm_min)
		else ""
	)
	_advisor_label.text = adv_text
	_advisor_strip.visible = adv_text != "" and not _ways.is_empty()
	_W.clear(_header_badge_slot)
	_W.clear(_header_stats_row)
	var w: Dictionary = active_way()
	if w.is_empty():
		_header_badge_slot.visible = false
		_header_cat_pill.visible = false
		_header_gloss.visible = false
		_header_stats_row.visible = false
		_header_progress_pill.visible = false
		_header_right.visible = false
		_header_title.text = _t("ui.way.no_way_glimpsed_title")
		_header_quote.text = ""
		_header_quote.visible = false
		_header_sub.text = _t("ui.way.no_way_glimpsed_sub")
		_header_state.text = ""
		_btn_capstones.visible = false
		_empty_panel.visible = true
		_empty_title.text = _t("ui.way.no_way_glimpsed_title")
		_empty_body.text = (
			adv_text
			if adv_text != ""
			else (
				_t("ui.way.empty_pre_foundation", adv_params)
				if realm_i < realm_min
				else _t("ui.way.empty_glimpse_spent", {"unspent": unspent})
			)
		)
		return
	_empty_panel.visible = false
	_header_badge_slot.visible = true
	_header_right.visible = true
	_header_progress_pill.visible = true
	_btn_capstones.visible = true

	var unique_icons: Dictionary = DaoWayIcons.icon_textures_unique(_ways)
	var active_tex: Texture2D = unique_icons.get(_active_way_id, null) as Texture2D
	var hdr_badge: PanelContainer = Illustrated.dao_way_badge(w, 56.0, null, active_tex)
	hdr_badge.name = "WayHeaderBadge"
	_header_badge_slot.add_child(hdr_badge)

	var acc_col: Color = _accent_for_display(w)
	var state: String = str(w.get("state", "glimpsed"))
	var is_avatar: bool = bool(w.get("is_avatar_dao", false))
	var pts_spent: int = int(w.get("points_spent", 0))
	var pl_pts: int = plan_cost() if _plan_way_id == _active_way_id else 0
	var cap_threshold: float = maxf(1.0, float(10 * _node_cost))

	var wname: String = str(w.get("name", _active_way_id))
	var wtitle: String = str(w.get("title", ""))
	_header_title.text = "%s · %s" % [wname, wtitle] if wtitle != "" else wname

	var cat_lbl: String = _category_label(str(w.get("category", "")))
	if cat_lbl != "":
		_header_cat_label.text = cat_lbl
		var cat_sb := Illustrated.recess(Color("#2A1B12"), acc_col.lerp(Illustrated.BRASS, 0.45), 1, 0.0, 3)
		cat_sb.content_margin_left = 7.0
		cat_sb.content_margin_right = 7.0
		cat_sb.content_margin_top = 1.0
		cat_sb.content_margin_bottom = 1.0
		_header_cat_pill.add_theme_stylebox_override(&"panel", cat_sb)
		_header_cat_pill.visible = true
	else:
		_header_cat_pill.visible = false

	var wgloss: String = str(w.get("gloss", "")).strip_edges()
	_header_gloss.text = wgloss
	_header_gloss.visible = wgloss != ""

	var wquote_hdr: String = _resolve_way_quote(_active_way_id, w)
	if wquote_hdr != "":
		_header_quote.text = "[i]%s[/i]" % wquote_hdr.replace("[", "[lb]")
		_header_quote.visible = true
	else:
		_header_quote.text = ""
		_header_quote.visible = false

	var wsum: String = str(w.get("summary", "")).strip_edges()
	var pillar_txt: String = wsum if wsum != "" else wgloss
	_header_sub.text = ("%s · %s" % [_t("ui.way.avatar_stat_notice"), pillar_txt]) if is_avatar else pillar_txt

	var theme_stats: Array = Array(w.get("theme_stats", []))
	var pill_count: int = 0
	for raw_st in theme_stats:
		if pill_count >= 3:
			break
		var st_lbl: String = _stat_pill_label(str(raw_st))
		if st_lbl == "":
			continue
		var st_pill := PanelContainer.new()
		st_pill.name = "WayThemeStat_%d" % pill_count
		var st_sb := Illustrated.recess(Color("#251811"), Color(Illustrated.BRASS_DIM, 0.72), 1, 0.0, 3)
		st_sb.content_margin_left = 6.0
		st_sb.content_margin_right = 6.0
		st_sb.content_margin_top = 0.0
		st_sb.content_margin_bottom = 0.0
		st_pill.add_theme_stylebox_override(&"panel", st_sb)
		st_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		st_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sl := _W.lbl(st_pill, st_lbl, 11, STAT_COLOUR)
		sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_header_stats_row.add_child(st_pill)
		pill_count += 1
	_header_stats_row.visible = pill_count > 0

	var seal_tex: Texture2D = UiSymbols.tex(_state_seal_id(state), colourblind)
	_header_state_icon.texture = seal_tex
	_header_state_icon.visible = seal_tex != null
	_header_state.text = (
		"%s%s · %d/%d · %d pts%s"
		% [
			_state_label(state),
			(" · " + _t("ui.way.avatar_badge")) if is_avatar else "",
			Array(w.get("open_nodes", [])).size(),
			Array(w.get("nodes", [])).size(),
			pts_spent,
			(" (+%d)" % pl_pts) if pl_pts > 0 else ""
		]
	)
	_header_state.add_theme_color_override("font_color", _state_colour(state))
	_header_cap_bar.max_value = cap_threshold
	_header_cap_bar.value = clampf(float(pts_spent + pl_pts), 0.0, cap_threshold)
	var cap_reached: bool = state in ["keystoned", "mastered"] or float(pts_spent) >= cap_threshold
	_header_cap_bar.add_theme_stylebox_override(
		&"fill", _W.sb(_affinity_colour() if cap_reached else Illustrated.BRASS, Color.TRANSPARENT, 0, 1)
	)
	_btn_capstones.text = _clean_capstones_btn_text()
	_sync_capstones_btn_icon()


## Returns the pending Way allocation map (`{way_id: [node_ids]}`) for [method GameQuery.build_delta], or `{}` when none.
func pending_way_nodes_change() -> Dictionary:
	if _plan_way_id == "" or _plan.is_empty():
		return {}
	return {_plan_way_id: _plan.duplicate()}


## Queries [member build_delta_reader] for the pending Way plan plus hovering/planning [param node_id].
func build_delta_preview_for(node_id: int, route_ids: Array = []) -> Dictionary:
	if not build_delta_reader.is_valid() or _active_way_id == "":
		return {}
	var combined: Array = []
	if _plan_way_id == _active_way_id:
		for pid in _plan:
			var pi: int = int(pid)
			if not combined.has(pi):
				combined.append(pi)
	if not route_ids.is_empty():
		for rid in route_ids:
			var ri: int = int(rid)
			if not combined.has(ri):
				combined.append(ri)
	elif node_id >= 0:
		var nd: Dictionary = _node_map_cache.get(node_id, {}) as Dictionary
		if not nd.is_empty() and not bool(nd.get("open", false)) and not combined.has(node_id):
			combined.append(node_id)
	if combined.is_empty():
		return {}
	var key_s: String = "%s|%s" % [_active_way_id, str(combined)]
	if _delta_cache_key == key_s and not _delta_cache_val.is_empty():
		return _delta_cache_val
	var raw: Variant = build_delta_reader.call({"pending_way_nodes": {_active_way_id: combined}})
	var out: Dictionary = (raw as Dictionary).duplicate(true) if raw is Dictionary else {}
	_delta_cache_key = key_s
	_delta_cache_val = out
	return out


func _on_canvas_hover(node_id: int, at: Vector2) -> void:
	if _card_pinned:
		return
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
	_node_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_node_card_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_node_id = -2
	_card_pinned = false
	_armed_refund_node = -1
	if _canvas != null:
		_canvas.set_route([])


func _show_card(node_id: int, at: Vector2) -> void:
	var nd: Dictionary = _node_map_cache.get(node_id, {}) as Dictionary
	if nd.is_empty():
		_hide_card()
		return
	if node_id != _card_node_id:
		_card_node_id = node_id
		_W.clear(_node_card_box)
		var k: String = str(nd.get("kind", "small"))
		var title: String = str(nd.get("name", "#%d" % node_id))
		var facet_lbl: String = _facet_label(str(nd.get("facet", "")))
		var kind_lbl: String = _kind_label(k, str(nd.get("effect_tier", "")))
		var is_open: bool = bool(nd.get("open", false))
		var is_planned: bool = _plan_way_id == _active_way_id and _plan.has(node_id)
		var route_info: Dictionary = {} if (is_open or is_planned) else compute_route(node_id)
		var route_ids: Array = Array(route_info.get("route", []))
		if _canvas != null:
			_canvas.set_route(route_ids)
		var spoken: Array[String] = [title]
		var add_line := func(txt: String, col: Color, px: int, speak: bool = true) -> void:
			_add_card_label(txt, col, px)
			if speak:
				spoken.append(txt)
		_node_card.mouse_filter = Control.MOUSE_FILTER_STOP if _card_pinned else Control.MOUSE_FILTER_IGNORE
		_node_card_box.mouse_filter = Control.MOUSE_FILTER_PASS if _card_pinned else Control.MOUSE_FILTER_IGNORE
		if _card_pinned:
			var hdr_row := _W.hbox(_node_card_box, 6, "WayCardHeaderRow", true)
			var tl := _W.wlbl(hdr_row, title, 19 if k in ["capstone", "notable", "start"] else 16, _class_colour(k), &"", "", true)
			_W.ctl(tl, {"mf": Control.MOUSE_FILTER_IGNORE})
			var cls_btn := _W.btn(
				hdr_row,
				"×",
				func(): clear_selection(),
				"WayCardCloseBtn",
				&"",
				Vector2(26, 26),
				_t("ui.dao_do.cancel")
			)
			cls_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		else:
			_add_card_label(
				title, _class_colour(k), 19 if k in ["capstone", "notable", "start"] else 16
			)
		add_line.call("%s · %s" % [kind_lbl, facet_lbl] if facet_lbl != "" else kind_lbl, _affinity_colour(), 15)
		_node_card_box.add_child(HSeparator.new())
		var mod_lines: Array = Array(nd.get("mod_lines", []))
		for ml in mod_lines:
			add_line.call(DaoDoScreen.format_stat_line(str(ml), _loc()), STAT_COLOUR, 15)
		for raw_mg in Array(nd.get("marginal_gains", [])):
			if raw_mg is Dictionary:
				var mg_s: String = _format_marginal_line(raw_mg as Dictionary)
				if mg_s != "":
					add_line.call(
						mg_s,
						_warn_colour() if bool((raw_mg as Dictionary).get("above_cap", false)) else _affinity_colour(),
						14
					)
		var eff: String = str(nd.get("effect", ""))
		if eff != "":
			add_line.call("%s: %s" % [kind_lbl, eff], Color("#F0B27A"), 15)
			if str(effect_rules.get(eff, "")) != "":
				add_line.call(str(effect_rules[eff]), NOTE_COLOUR, 14)
		if is_node_out_of_fight_live(nd):
			var live_txt: String = _tf("ui.way.out_of_fight_active_badge", "Out-of-fight rule — active")
			var live_pill: PanelContainer = _W.icon_pill(
				_node_card_box,
				"badge_star_dao",
				live_txt,
				Color("#133226"),
				Color("#4FD69A") if not colourblind else Color("#56B4E9"),
				Color("#DDFCEB"),
				12,
				15,
				"WayOutOfFightActiveBadge"
			)
			live_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
			spoken.append(live_txt)
		elif is_node_not_run(nd):
			var nr_txt: String = _tf("ui.way.not_run_badge", "Out-of-fight rule — not yet active")
			var nr_pill: PanelContainer = _W.icon_pill(
				_node_card_box,
				"status_warn",
				nr_txt,
				Color("#3A2710"),
				_warn_colour(),
				Color("#FFF0CC"),
				12,
				15,
				"WayNotRunBadge"
			)
			nr_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
			spoken.append(nr_txt)
		if str(nd.get("closes", "")) != "":
			add_line.call(_t("ui.dao_do.price", {"p0": str(nd.get("closes", ""))}), _warn_colour(), 14)
		var rivals: Array = Array(nd.get("rivals", []))
		if not rivals.is_empty():
			add_line.call(
				(
					"%s: %s"
					% [
						_t("ui.way.rivals_label"),
						", ".join(PackedStringArray(rivals.map(func(rv): return _format_rival_ref(str(rv)))))
					]
				),
				_warn_colour() if bool(nd.get("rival_locked", false)) else HINT_COLOUR,
				14
			)
		if bool(nd.get("shared_minor_duplicate", false)):
			var sm_s: String = str(nd.get("lock_reason", _t("ui.way.shared_minor_suppressed")))
			if sm_s == "" and str(nd.get("shared_minor_source_way", "")) != "":
				sm_s = _t("ui.way.shared_minor_from", {"way": str(nd.get("shared_minor_source_way", ""))})
			add_line.call(sm_s, _warn_colour() if bool(nd.get("dead_end", false)) else MINOR_DUP_COLOUR, 14)
		var art_v: Variant = nd.get("art", null)
		if art_v != null and str(art_v) != "":
			add_line.call(_t("ui.way.grants_art", {"art": str(art_v)}), _affinity_colour(), 14)
		if mod_lines.is_empty() and eff == "" and (art_v == null or str(art_v) == ""):
			_add_card_label(_t("ui.way.start_node_free" if k == "start" else "ui.dao_do.no_stats"), NOTE_COLOUR, 14)
		if not is_open and not is_planned and bool(route_info.get("ok", false)) and route_ids.size() > 1:
			var rstats: Array = Array(route_info.get("route_stats", []))
			if not rstats.is_empty():
				_node_card_box.add_child(HSeparator.new())
				_add_card_label(
					_t("ui.way.route_summary", {"nodes": route_ids.size(), "pts": int(route_info.get("cost", 0))}),
					HINT_COLOUR,
					14
				)
				for rs in rstats.slice(0, 4):
					_add_card_label("  " + DaoDoScreen.format_stat_line(str(rs), _loc()), STAT_COLOUR, 14)
		if not is_open and build_delta_reader.is_valid():
			var bd_prev: Dictionary = build_delta_preview_for(node_id, route_ids)
			var ribbon_s: String = DaoDoScreen.format_build_delta_ribbon(bd_prev, _loc())
			if ribbon_s != "":
				var dp_w: float = float(bd_prev.get("delta_power", 0.0))
				var r_bg: Color = Color("#173623") if dp_w > 0.5 else (Color("#3D1619") if dp_w < -0.5 else Color("#241911"))
				var r_bd: Color = Color("#55C280") if dp_w > 0.5 else (Color("#E06668") if dp_w < -0.5 else BORDER_BRASS)
				var r_fg: Color = Color("#DCFAEA") if dp_w > 0.5 else (Color("#FFE5E5") if dp_w < -0.5 else STAT_COLOUR)
				if colourblind:
					if dp_w > 0.5:
						r_bg = Color("#122B42")
						r_bd = Color("#5AB4E8")
						r_fg = Color("#E2F4FF")
					elif dp_w < -0.5:
						r_bg = Color("#42200C")
						r_bd = Color("#F08A38")
						r_fg = Color("#FFEAD6")
				var r_pill: PanelContainer = _W.icon_pill(
					_node_card_box, "rating", ribbon_s, r_bg, r_bd, r_fg, 12, 14, "WayBuildDeltaRibbon"
				)
				r_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
				spoken.append(ribbon_s)
		_node_card_box.add_child(HSeparator.new())
		if is_open:
			add_line.call(_t("ui.way.start_node_free" if k == "start" else "ui.dao_do.allocated"), STAT_COLOUR, 15)
			if k != "start":
				var respec: Dictionary = can_unallocate_node(node_id)
				if bool(respec.get("ok", false)):
					var fee_lt: int = int(respec.get("cost_lt", _way_respec_cost_lt(nd)))
					var offer_pill: bool = _can_offer_respec_pill()
					var hint_s: String = _tf(
						"ui.way.unallocate_hint_pill" if offer_pill else "ui.way.unallocate_hint_stones",
						(
							"Leaf node — unallocate (+{pts} pts) for {cost} LT or 1× Tẩy Mạch Đan."
							if offer_pill
							else "Leaf node — unallocate (+{pts} pts) for {cost} LT."
						),
						{"pts": _node_cost, "cost": fee_lt}
					)
					add_line.call(hint_s, HINT_COLOUR, 13)
					if _card_pinned:
						var respec_box := _W.vbox(_node_card_box, 4, "WayRefundActionBox", true)
						if _armed_refund_node == node_id:
							var conf_lbl := _W.wlbl(
								respec_box,
								_tf("ui.way.unallocate_confirm", "Unallocate {name} (+{pts} pts)?", {"name": title, "pts": _node_cost}),
								13,
								STAT_COLOUR,
								&"",
								"WayRefundConfirmLabel"
							)
							conf_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
							var stones_btn := _W.btn(
								respec_box,
								_tf("ui.way.refund_stones_btn", "Unallocate ({cost} LT)", {"cost": fee_lt}),
								_commit_unallocate_way_node.bind(node_id, false),
								"WayRefundStonesBtn",
								&"CommitButton",
								Vector2(0, 28),
								{"title": _tf("ui.way.unallocate_leaf_btn", "Unallocate Leaf Node"), "summary": hint_s},
								locked
							)
							stones_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
							if offer_pill:
								var pill_btn := _W.btn(
									respec_box,
									_t("ui.dao_do.refund_pill_btn"),
									_commit_unallocate_way_node.bind(node_id, true),
									"WayRefundPillBtn",
									&"",
									Vector2(0, 28),
									{"title": _t("ui.dao_do.refund_pill_btn"), "summary": hint_s},
									locked
								)
								pill_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
							var cancel_btn := _W.btn(
								respec_box,
								_t("ui.dao_do.cancel"),
								_cancel_refund_node.bind(node_id),
								"WayCancelRefundBtn",
								&"",
								Vector2(0, 26)
							)
							cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
						else:
							var refund_btn := _W.btn(
								respec_box,
								_tf("ui.way.unallocate_leaf_btn", "Unallocate Leaf Node"),
								_arm_refund_node.bind(node_id),
								"WayRefundNodeBtn",
								&"",
								Vector2(0, 30),
								{"title": _tf("ui.way.unallocate_leaf_btn", "Unallocate Leaf Node"), "summary": hint_s},
								locked
							)
							refund_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				else:
					var rc: String = str(respec.get("reason_code", ""))
					var why_s: String = (
						_tf("ui.way.unallocate_avatar_bound", "Locked: 5th Dao slot is already bound to this capstone.")
						if rc == "avatar_fifth_way_bound"
						else _tf("ui.way.unallocate_not_leaf", "Connected to downstream nodes — unallocate outer leaf nodes first.")
					)
					add_line.call(why_s, NOTE_COLOUR, 13)
		elif is_planned:
			add_line.call(_t("ui.dao_do.in_the_plan_click_to_take_it_out"), LINK_PLAN, 15)
		elif not bool(route_info.get("ok", false)):
			add_line.call("✗ " + str(route_info.get("reason", "")), _warn_colour(), 15)
		else:
			var rcost: int = int(route_info.get("cost", _node_cost))
			var rshort: int = int(route_info.get("shortfall", 0))
			if rshort > 0:
				add_line.call(_t("ui.way.click_to_plan_shortfall", {"pts": rcost, "short": rshort}), _warn_colour(), 15)
			else:
				add_line.call(_t("ui.way.click_to_plan_pts", {"pts": rcost, "cost": _node_cost}), HINT_COLOUR, 15)
		if k != "start":
			add_line.call(
				_tf(
					"ui.way.respec_policy_note",
					"Way slots are permanent; leaf nodes within a Way can be unallocated ({cost} LT or Tẩy Mạch Đan).",
					{"cost": _way_respec_cost_lt(nd)}
				),
				NOTE_COLOUR,
				13
			)
		_node_card.accessibility_name = ". ".join(spoken)
		_node_card.reset_size()
	_node_card.visible = true
	_place_node_card(at)


func _place_node_card(at: Vector2) -> void:
	var area: Vector2 = _canvas_holder.size
	if area.x <= 40.0 or area.y <= 40.0:
		area = Vector2(980.0, 560.0)
	var cs: Vector2 = _node_card.get_combined_minimum_size()
	var pos: Vector2 = at + Vector2(20.0, 16.0)
	if pos.x + cs.x > area.x - 8.0:
		pos.x = at.x - cs.x - 20.0
	if pos.y + cs.y > area.y - 8.0:
		pos.y = maxf(8.0, area.y - cs.y - 8.0)
	_node_card.position = TooltipLayer.clamp_rect_avoiding(cs, pos, area, _avoid_rects, 8.0)


func _add_card_label(text: String, col: Color, px: int) -> void:
	_W.ctl(
		_W.wlbl(_node_card_box, text, px, col),
		{"min": Vector2(268 if compact else 300, 0), "mf": Control.MOUSE_FILTER_IGNORE}
	)


func _state_label(state: String) -> String:
	return _t(
		{"mastered": "ui.way.state.mastered", "keystoned": "ui.way.state.keystoned"}.get(state, "ui.way.state.glimpsed")
	)


func _kind_label(kind: String, tier: String) -> String:
	if kind == "notable":
		return _t(
			{"major": "ui.way.kind.major_notable", "minor": "ui.way.kind.minor_notable"}.get(tier, "ui.dao_do.notable")
		)
	if kind == "capstone":
		return _t("ui.way.kind.enabler_capstone" if tier == "enabler" else "ui.way.kind.keystone_capstone")
	var k: String = {"start": "ui.way.kind.start", "road": "ui.dao_do.road", "small": "ui.way.kind.small"}.get(kind, "")
	return _t(k) if k != "" else kind.capitalize()


func _facet_label(facet_id: String) -> String:
	if facet_id == "" or facet_id == "root":
		return _t("ui.way.facet.root")
	for raw_f in Array(active_way().get("facets", [])):
		if raw_f is Dictionary and str((raw_f as Dictionary).get("id", "")) == facet_id:
			var fd: Dictionary = raw_f as Dictionary
			var fn: String = str(fd.get("name", facet_id))
			var fg: String = str(fd.get("gloss", ""))
			return "%s (%s)" % [fn, fg] if fg != "" else fn
	return facet_id.capitalize()


func _format_rival_ref(ref_s: String, short_same_way: bool = false) -> String:
	var parts: PackedStringArray = ref_s.split(":")
	if parts.size() != 2:
		return ref_s
	var rwid: String = parts[0]
	var rnid: int = int(parts[1])
	var rw: Dictionary = _way_by_id(rwid)
	for nv in Array(rw.get("nodes", [])):
		if nv is Dictionary and int((nv as Dictionary).get("id", -1)) == rnid:
			var nname: String = str((nv as Dictionary).get("name", ref_s))
			return (
				nname
				if (short_same_way and rwid == _active_way_id)
				else ("%s (%s)" % [nname, str(rw.get("name", rwid))])
			)
	return ref_s


func _format_marginal_line(mg: Dictionary) -> String:
	var above_cap: bool = bool(mg.get("above_cap", false))
	if not bool(mg.get("curved", false)) and not above_cap:
		return ""
	var l: Loc = _loc()
	var has_fmt: bool = l != null and l.fmt != null
	var raw_stat: String = str(mg.get("stat", ""))
	var stat_k: String = raw_stat.replace("_", " ").capitalize()
	if has_fmt and not raw_stat.is_empty():
		var resolved: String = l.fmt.stat_name(raw_stat)
		if not resolved.is_empty() and resolved != raw_stat:
			stat_k = resolved
	var raw_v: float = float(mg.get("raw", 0.0))
	var marg_v: float = float(mg.get("marginal", 0.0))
	return _t(
		"ui.way.marginal_cap_warn" if above_cap else "ui.way.marginal_curved",
		{
			"stat": stat_k,
			"raw": l.fmt.format_decimal(raw_v, 1) if has_fmt else ("%.1f" % raw_v),
			"marginal":
			(
				l.fmt.format_decimal(marg_v, 1 if above_cap else 2)
				if has_fmt
				else (("%.1f" if above_cap else "%.2f") % marg_v)
			)
		}
	)


# --- Interactive 2D Planar Way Graph Canvas -------------------------------------------------------


class _WayCanvas:
	extends Control
	const HALO_NOTABLE_PATH := "res://assets/vfx/dao_do/daodo_halo_starburst_gold.webp"
	const HALO_CAPSTONE_PATH := "res://assets/vfx/dao_do/daodo_halo_keystone_celestial.webp"
	const HALO_PULSE_PATH := "res://assets/vfx/dao_do/daodo_halo_60_awakening_pulse.webp"
	const MAX_BURSTS := 16
	const MAX_EDGE_PULSES := 32

	static var _tex_cache: Dictionary = {}

	var _owner_view: WayGraphView = null
	var _ids := PackedInt32Array()
	var _pos := PackedVector2Array()
	var _kind: Array = []
	var _tier: Array = []
	var _node_textures: Array = []
	var _index: Dictionary = {}
	var _edges := PackedVector2Array()
	var _edge_ids := PackedInt32Array()
	var _facet_anchors: Array = []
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
	var _anim_time: float = 0.0
	var _bursts: Array[Dictionary] = []
	var _edge_pulses: Array[Dictionary] = []
	var _sky_bg: _WaySkyLayer = null
	var _halo_layer: _WayHaloLayer = null
	var _burst_layer: _WayBurstLayer = null
	var reduced_motion: bool = false
	var colourblind: bool = false
	var draws: int = 0
	var drawn_nodes: int = 0
	var drawn_halos: int = 0
	var last_draw_ms: float = 0.0

	func _init(owner_view: WayGraphView) -> void:
		_owner_view = owner_view
		clip_contents = true
		focus_mode = Control.FOCUS_ALL
		mouse_filter = Control.MOUSE_FILTER_STOP
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		accessibility_name = _owner_view._t("ui.way.canvas_a11y") if _owner_view != null else ""
		_mount_vfx_layers()

	func _mount_vfx_layers() -> void:
		_sky_bg = _WaySkyLayer.new(self)
		_sky_bg.name = "WaySkyBg"
		_sky_bg.show_behind_parent = true
		_sky_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_sky_bg.focus_mode = Control.FOCUS_NONE
		_sky_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(_sky_bg)

		_halo_layer = _WayHaloLayer.new(self)
		_halo_layer.name = "WayHaloLayer"
		_halo_layer.show_behind_parent = true
		_halo_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_halo_layer.focus_mode = Control.FOCUS_NONE
		_halo_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_halo_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
		var mat_h := CanvasItemMaterial.new()
		mat_h.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_halo_layer.material = mat_h
		add_child(_halo_layer)

		_burst_layer = _WayBurstLayer.new(self)
		_burst_layer.name = "WayBurstLayer"
		_burst_layer.show_behind_parent = false
		_burst_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_burst_layer.focus_mode = Control.FOCUS_NONE
		_burst_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_burst_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
		var mat_b := CanvasItemMaterial.new()
		mat_b.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_burst_layer.material = mat_b
		add_child(_burst_layer)

	func _ready() -> void:
		set_process(_needs_process())

	static func _get_tex(path: String) -> Texture2D:
		if path == "":
			return null
		if _tex_cache.has(path):
			return _tex_cache[path] as Texture2D
		var tex: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
		_tex_cache[path] = tex
		return tex

	func redraw_all() -> void:
		queue_redraw()
		if _sky_bg != null:
			_sky_bg.queue_redraw()
		if _halo_layer != null:
			_halo_layer.queue_redraw()
		if _burst_layer != null:
			_burst_layer.queue_redraw()

	func is_fitted() -> bool:
		return _fitted

	func scale_px() -> float:
		return _scale

	func active_burst_count() -> int:
		return _bursts.size()

	func active_edge_pulse_count() -> int:
		return _edge_pulses.size()

	func clear_transient_vfx() -> void:
		_bursts.clear()
		_edge_pulses.clear()
		set_process(_needs_process())
		if _burst_layer != null:
			_burst_layer.queue_redraw()

	func _is_reduced_motion() -> bool:
		return reduced_motion or (DisplayServer.accessibility_should_reduce_animation() == 1)

	func _has_active_vfx() -> bool:
		return (not _bursts.is_empty()) or (not _edge_pulses.is_empty())

	func _has_open_nodes() -> bool:
		if _owner_view == null or _ids.is_empty():
			return false
		return not Array(_owner_view.active_way().get("open_nodes", [])).is_empty()

	func _needs_process() -> bool:
		if _has_active_vfx():
			return true
		if _is_reduced_motion():
			return false
		if not _matches.is_empty():
			return true
		return is_visible_in_tree() and _has_open_nodes()

	func set_accessibility(reduced_on: bool, colourblind_on: bool) -> void:
		var changed: bool = (reduced_motion != reduced_on) or (colourblind != colourblind_on)
		reduced_motion = reduced_on
		colourblind = colourblind_on
		if _is_reduced_motion():
			_edge_pulses.clear()
			for b in _bursts:
				b["reduced"] = true
				b["double_ring"] = false
				b["duration"] = minf(float(b.get("duration", 0.35)), 0.35)
		set_process(_needs_process())
		if changed:
			redraw_all()

	func trigger_node_awakening(node_id: int, seen_edges: Dictionary) -> void:
		if not _index.has(node_id):
			return
		var idx: int = int(_index[node_id])
		var k: String = str(_kind[idx])
		var is_rm: bool = _is_reduced_motion()
		var is_grand: bool = k == "capstone" or k == "start"
		var dur: float = 0.35 if is_rm else (0.95 if is_grand else (0.72 if k == "notable" else 0.55))
		var hpath: String = HALO_CAPSTONE_PATH if is_grand else (HALO_NOTABLE_PATH if k == "notable" else "")
		if _bursts.size() >= MAX_BURSTS:
			_bursts.remove_at(0)
		_bursts.append(
			{
				"world_pos": _pos[idx],
				"elapsed": 0.0,
				"duration": dur,
				"kind": k,
				"halo_path": hpath,
				"double_ring": is_grand and not is_rm,
				"reduced": is_rm,
			}
		)
		if not is_rm and _owner_view != null:
			var open_set: Dictionary = {}
			for raw_o in Array(_owner_view.active_way().get("open_nodes", [])):
				open_set[int(raw_o)] = true
			for nb in _owner_view._adj_cache.get(node_id, PackedInt32Array()) as PackedInt32Array:
				if not open_set.has(nb) or not _index.has(nb):
					continue
				var ek: int = mini(node_id, nb) * 100000 + maxi(node_id, nb)
				if seen_edges.has(ek):
					continue
				seen_edges[ek] = true
				if _edge_pulses.size() >= MAX_EDGE_PULSES:
					_edge_pulses.remove_at(0)
				_edge_pulses.append(
					{"from_w": _pos[int(_index[nb])], "to_w": _pos[idx], "elapsed": 0.0, "duration": 0.45}
				)
		set_process(_needs_process())
		if _burst_layer != null:
			_burst_layer.queue_redraw()

	func setup_way(w: Dictionary) -> void:
		for a in [_ids, _pos, _kind, _tier, _node_textures, _index, _edges, _edge_ids, _facet_anchors, _route]:
			a.clear()
		_hover = -1
		if w.is_empty():
			_bounds = Rect2(-10.0, -10.0, 20.0, 20.0)
			_accent = Color("#C8D6E5")
			queue_redraw()
			return
		_accent = DaoWayIcons.accent_color(w)
		var min_x: float = INF
		var max_x: float = -INF
		var min_y: float = INF
		var max_y: float = -INF
		var facet_pts: Dictionary = {}
		for raw_n in Array(w.get("nodes", [])):
			if not (raw_n is Dictionary):
				continue
			var nd: Dictionary = raw_n as Dictionary
			var nid: int = int(nd.get("id", -1))
			var x: float = float(nd.get("x", 0.0))
			var y: float = float(nd.get("y", 0.0))
			var p := Vector2(x, y)
			var nkind: String = str(nd.get("kind", "small"))
			_index[nid] = _ids.size()
			_ids.append(nid)
			_pos.append(p)
			_kind.append(nkind)
			_tier.append(str(nd.get("effect_tier", "")))
			_node_textures.append(
				DaoWayIcons.node_texture(nd, w) if nkind in ["start", "notable", "capstone"] else null
			)
			min_x = minf(min_x, x)
			max_x = maxf(max_x, x)
			min_y = minf(min_y, y)
			max_y = maxf(max_y, y)
			var fid: String = str(nd.get("facet", ""))
			if fid != "" and fid != "root":
				if not facet_pts.has(fid):
					facet_pts[fid] = []
				(facet_pts[fid] as Array).append(p)
		_bounds = (
			Rect2(Vector2(min_x, min_y), Vector2(max_x - min_x, max_y - min_y))
			if (min_x < max_x and min_y < max_y)
			else Rect2(-12.0, -12.0, 24.0, 24.0)
		)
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
			var out_dir: Vector2 = farthest - graph_center
			out_dir = out_dir.normalized() if out_dir.length() > 0.01 else Vector2(0.0, 1.0)
			var fn: String = str(fd.get("name", fid))
			var fg: String = str(fd.get("gloss", ""))
			_facet_anchors.append(
				{
					"label": "%s · %s" % [fn, fg] if fg != "" else fn,
					"pos": (sum_p / float(pts.size())).lerp(farthest, 0.72) + out_dir * 2.1
				}
			)
		for raw_e in Array(w.get("edges", [])):
			if raw_e is Array and (raw_e as Array).size() == 2:
				var u: int = int((raw_e as Array)[0])
				var v: int = int((raw_e as Array)[1])
				if _index.has(u) and _index.has(v):
					_edges.append(_pos[int(_index[u])])
					_edges.append(_pos[int(_index[v])])
					_edge_ids.append(u)
					_edge_ids.append(v)
		set_process(_needs_process())
		redraw_all()

	func set_matches(ids: Array) -> void:
		_matches.clear()
		for raw_id in ids:
			_matches[int(raw_id)] = true
		set_process(_needs_process())
		queue_redraw()

	func set_route(ids: Array) -> void:
		_route.clear()
		for raw_id in ids:
			_route[int(raw_id)] = true
		queue_redraw()

	func to_screen(world_p: Vector2) -> Vector2:
		return Vector2((world_p.x - _centre.x) * _scale + size.x * 0.5, (_centre.y - world_p.y) * _scale + size.y * 0.5)

	func to_world(screen_p: Vector2) -> Vector2:
		return Vector2(
			(screen_p.x - size.x * 0.5) / _scale + _centre.x, _centre.y - (screen_p.y - size.y * 0.5) / _scale
		)

	func screen_pos_of(node_id: int) -> Vector2:
		return to_screen(_pos[int(_index[node_id])]) if _index.has(node_id) else size * 0.5

	func fit() -> void:
		if size.x <= 10.0 or size.y <= 10.0:
			_fitted = false
			return
		var pad_bounds: Rect2 = _bounds.grow(3.2)
		_centre = pad_bounds.get_center()
		_scale = clampf(
			minf((size.x - 36.0) / maxf(1.0, pad_bounds.size.x), (size.y - 36.0) / maxf(1.0, pad_bounds.size.y)),
			5.0,
			48.0
		)
		_fitted = true
		redraw_all()

	func centre_on(node_id: int, target_scale: float = -1.0) -> void:
		if not _index.has(node_id):
			return
		_centre = _pos[int(_index[node_id])]
		if target_scale > 0.0:
			_scale = clampf(target_scale, 5.0, 56.0)
		_fitted = true
		redraw_all()

	func centre_on_open() -> void:
		if _owner_view == null:
			return
		var open_arr: Array = Array(_owner_view.active_way().get("open_nodes", []))
		if open_arr.is_empty():
			fit()
			return
		var sum_p := Vector2.ZERO
		var cnt: int = 0
		for raw_id in open_arr:
			if _index.has(int(raw_id)):
				sum_p += _pos[int(_index[int(raw_id)])]
				cnt += 1
		if cnt > 0:
			_centre = sum_p / float(cnt)
			_scale = clampf(maxf(_scale, 18.0), 14.0, 36.0)
			_fitted = true
			redraw_all()

	func zoom_by(factor: float, pivot: Vector2 = Vector2.INF) -> void:
		var p: Vector2 = pivot if pivot != Vector2.INF else (size * 0.5)
		var before: Vector2 = to_world(p)
		_scale = clampf(_scale * factor, 5.0, 56.0)
		_centre += before - to_world(p)
		_fitted = true
		redraw_all()

	func pan(delta: Vector2) -> void:
		_centre += Vector2(-delta.x / _scale, delta.y / _scale)
		_fitted = true
		redraw_all()

	func node_at(screen_p: Vector2) -> int:
		var best: int = -1
		var best_d: float = INF
		for i in _ids.size():
			var d: float = to_screen(_pos[i]).distance_to(screen_p)
			if d <= _node_radius_px(str(_kind[i])) + 7.0 and d < best_d:
				best_d = d
				best = _ids[i]
		return best

	func _node_radius_px(kind: String) -> float:
		return clampf(
			float({"start": 1.05, "capstone": 1.00, "notable": 0.76, "road": 0.36}.get(kind, 0.45)) * _scale,
			4.5,
			28.0
		)

	func _process(delta: float) -> void:
		var is_rm: bool = _is_reduced_motion()
		var vis: bool = is_visible_in_tree()
		var had_vfx: bool = _has_active_vfx()
		if had_vfx:
			var bi: int = _bursts.size() - 1
			while bi >= 0:
				var b: Dictionary = _bursts[bi]
				var el: float = float(b["elapsed"]) + delta
				if el >= float(b["duration"]):
					_bursts.remove_at(bi)
				else:
					b["elapsed"] = el
				bi -= 1
			var pi: int = _edge_pulses.size() - 1
			while pi >= 0:
				var ep: Dictionary = _edge_pulses[pi]
				var el2: float = float(ep["elapsed"]) + delta
				if el2 >= float(ep["duration"]):
					_edge_pulses.remove_at(pi)
				else:
					ep["elapsed"] = el2
				pi -= 1
			if vis and _burst_layer != null:
				_burst_layer.queue_redraw()
		if not is_rm:
			_anim_time += delta
			if vis:
				if not _matches.is_empty():
					_pulse = fmod(_pulse + delta, 1.0)
					queue_redraw()
				if _has_open_nodes() and _halo_layer != null:
					_halo_layer.queue_redraw()
		if not _needs_process():
			set_process(false)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			if not _fitted and size.x > 10.0 and size.y > 10.0:
				fit()
			else:
				redraw_all()
		elif what == NOTIFICATION_VISIBILITY_CHANGED:
			set_process(_needs_process())
			if is_visible_in_tree():
				redraw_all()
		elif what == NOTIFICATION_MOUSE_EXIT and _owner_view != null:
			if _hover != -1:
				_hover = -1
				queue_redraw()
			_owner_view._on_canvas_hover(-1, Vector2.ZERO)

	func _draw_sky_layer(layer: Control) -> void:
		layer.draw_rect(Rect2(Vector2.ZERO, layer.size), WayGraphView.BG_GROUND)
		var accent_c: Color = (
			Color("#56B4E9")
			if (colourblind and _accent.g > _accent.r + 0.12 and _accent.g > _accent.b + 0.12)
			else _accent
		)
		var glow_c: Vector2 = to_screen(_bounds.get_center())
		var glow_r: float = maxf(layer.size.x, layer.size.y) * 0.48
		for k in 5:
			layer.draw_circle(
				glow_c, glow_r * (1.0 - float(k) * 0.17), Color(WayGraphView.BG_GLOW.lerp(accent_c, 0.12), 0.10)
			)

	func _draw_halo_layer(layer: Control) -> void:
		drawn_halos = 0
		if _owner_view == null or _ids.is_empty() or layer.size.x <= 1.0 or layer.size.y <= 1.0:
			return
		var w: Dictionary = _owner_view.active_way()
		var open_set: Dictionary = {}
		for raw_o in Array(w.get("open_nodes", [])):
			open_set[int(raw_o)] = true
		if open_set.is_empty():
			return
		var tl_w: Vector2 = to_world(Vector2.ZERO)
		var br_w: Vector2 = to_world(layer.size)
		var view_w := Rect2(
			Vector2(minf(tl_w.x, br_w.x), minf(tl_w.y, br_w.y)),
			Vector2(absf(br_w.x - tl_w.x), absf(br_w.y - tl_w.y))
		).grow(4.5)
		var is_rm: bool = _is_reduced_motion()
		var t: float = 0.0 if is_rm else _anim_time

		# 1. Wide additive molten-gold allocated link glow
		var gold_bloom := PackedVector2Array()
		for i in range(0, _edges.size(), 2):
			var wa: Vector2 = _edges[i]
			var wb: Vector2 = _edges[i + 1]
			if not (view_w.has_point(wa) or view_w.has_point(wb)):
				continue
			if open_set.has(_edge_ids[i]) and open_set.has(_edge_ids[i + 1]):
				gold_bloom.append(to_screen(wa))
				gold_bloom.append(to_screen(wb))
		if not gold_bloom.is_empty():
			layer.draw_multiline(gold_bloom, Color("#FFBE44", 0.28), maxf(7.5, _scale * 0.72))
			layer.draw_multiline(gold_bloom, Color("#FFE08A", 0.34), maxf(4.6, _scale * 0.42))

		# 2. Additive PoE painted halos behind allocated Way nodes & Capstones
		for i in _ids.size():
			var nid: int = _ids[i]
			if not open_set.has(nid):
				continue
			var wp: Vector2 = _pos[i]
			if not view_w.has_point(wp):
				continue
			var k: String = str(_kind[i])
			var sp: Vector2 = to_screen(wp)
			var r: float = _node_radius_px(k)
			if k == "capstone" or k == "start":
				var tex_c: Texture2D = _get_tex(HALO_CAPSTONE_PATH)
				if tex_c != null:
					var dpx: float = r * 6.4
					var breath: float = 0.0 if is_rm else (0.05 * sin(t * 1.4 + float(i)))
					var rot: float = 0.0 if is_rm else (t * 0.12 * (1.0 if (i % 2 == 0) else -1.0))
					_draw_centered_halo(layer, tex_c, sp, dpx, rot, Color(1.0, 1.0, 1.0, 0.86 + breath))
					drawn_halos += 1
			elif k == "notable":
				var tex_n: Texture2D = _get_tex(HALO_NOTABLE_PATH)
				if tex_n != null:
					var dpx_n: float = r * 4.35
					var breath_n: float = 0.0 if is_rm else (0.05 * sin(t * 1.6 + float(i) * 1.3))
					_draw_centered_halo(layer, tex_n, sp, dpx_n, 0.0, Color(1.0, 1.0, 1.0, 0.80 + breath_n))
					drawn_halos += 1
			else:
				layer.draw_circle(sp, r * 1.6, Color("#EAB956", 0.22))

	func _draw_burst_layer(layer: Control) -> void:
		if (_bursts.is_empty() and _edge_pulses.is_empty()) or layer.size.x <= 1.0 or layer.size.y <= 1.0:
			return
		var pulse_tex: Texture2D = _get_tex(HALO_PULSE_PATH)
		for ep in _edge_pulses:
			var dur: float = maxf(0.01, float(ep["duration"]))
			var p: float = clampf(float(ep["elapsed"]) / dur, 0.0, 1.0)
			var ease_p: float = 1.0 - pow(1.0 - p, 2.2)
			var from_s: Vector2 = to_screen(ep["from_w"] as Vector2)
			var to_s: Vector2 = to_screen(ep["to_w"] as Vector2)
			var head_s: Vector2 = from_s.lerp(to_s, ease_p)
			var tail_s: Vector2 = from_s.lerp(to_s, maxf(0.0, ease_p - 0.36))
			var fade: float = sin(p * PI)
			if fade <= 0.01:
				continue
			layer.draw_line(tail_s, head_s, Color("#FFBE44", 0.58 * fade), maxf(4.2, _scale * 0.38), true)
			layer.draw_line(tail_s, head_s, Color("#FFF4CC", 0.92 * fade), maxf(2.0, _scale * 0.16), true)
			var head_r: float = maxf(3.2, _scale * 0.22)
			layer.draw_circle(head_s, head_r * 1.9, Color("#FFCA55", 0.45 * fade))
			layer.draw_circle(head_s, head_r, Color("#FFF9E0", 0.96 * fade))
		for b in _bursts:
			var dur: float = maxf(0.01, float(b["duration"]))
			var p: float = clampf(float(b["elapsed"]) / dur, 0.0, 1.0)
			var sp: Vector2 = to_screen(b["world_pos"] as Vector2)
			var base_d: float = maxf(14.0, _node_radius_px(str(b.get("kind", "small"))) * 2.0)
			if bool(b.get("reduced", false)):
				var rm_a: float = 0.38 * (1.0 - p)
				if pulse_tex != null:
					_draw_centered_halo(layer, pulse_tex, sp, base_d * 2.3, 0.0, Color(1.0, 0.94, 0.78, rm_a))
				else:
					layer.draw_arc(sp, base_d * 0.9, 0.0, TAU, 28, Color("#FFE89C", rm_a), 2.4, true)
				continue
			var ease_out: float = 1.0 - pow(1.0 - p, 2.4)
			var fade_b: float = pow(1.0 - p, 1.65)
			var is_double: bool = bool(b.get("double_ring", false))
			var max_mult: float = 5.0 if is_double else (4.2 if str(b.get("halo_path", "")) != "" else 3.6)
			if pulse_tex != null:
				_draw_centered_halo(
					layer,
					pulse_tex,
					sp,
					base_d * lerpf(0.9, max_mult, ease_out),
					ease_out * 0.35,
					Color(1.0, 1.0, 1.0, 0.95 * fade_b)
				)
			var sem_path: String = str(b.get("halo_path", ""))
			if sem_path != "":
				var sem_tex: Texture2D = _get_tex(sem_path)
				if sem_tex != null:
					_draw_centered_halo(
						layer,
						sem_tex,
						sp,
						base_d * lerpf(1.4, max_mult * 0.88, ease_out),
						-ease_out * 0.22,
						Color(1.0, 1.0, 1.0, 0.72 * fade_b)
					)
			if is_double and p > 0.14 and pulse_tex != null:
				var p2: float = clampf((p - 0.14) / 0.86, 0.0, 1.0)
				var ease2: float = 1.0 - pow(1.0 - p2, 2.2)
				var fade2: float = pow(1.0 - p2, 1.55)
				_draw_centered_halo(
					layer,
					pulse_tex,
					sp,
					base_d * lerpf(1.0, 5.4, ease2),
					-ease2 * 0.28,
					Color(1.0, 0.95, 0.82, 0.78 * fade2)
				)

	static func _draw_centered_halo(
		layer: Control, tex: Texture2D, center: Vector2, dpx: float, rot: float, tint: Color
	) -> void:
		var half: float = dpx * 0.5
		if absf(rot) > 1e-4:
			layer.draw_set_transform(center, rot, Vector2.ONE)
			layer.draw_texture_rect(tex, Rect2(-half, -half, dpx, dpx), false, tint)
			layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			layer.draw_texture_rect(tex, Rect2(center.x - half, center.y - half, dpx, dpx), false, tint)

	func _draw() -> void:
		var t0_usec: int = Time.get_ticks_usec()
		draws += 1
		drawn_nodes = 0
		var accent_c: Color = (
			Color("#56B4E9")
			if (colourblind and _accent.g > _accent.r + 0.12 and _accent.g > _accent.b + 0.12)
			else _accent
		)
		draw_rect(Rect2(Vector2.ONE, size - Vector2(2, 2)), Color("#8A6D3B", 0.75), false, 2.0)
		if _owner_view == null or _ids.is_empty():
			last_draw_ms = float(Time.get_ticks_usec() - t0_usec) / 1000.0
			return
		var w: Dictionary = _owner_view.active_way()
		var open_set: Dictionary = {}
		var plan_set: Dictionary = {}
		for raw_o in Array(w.get("open_nodes", [])):
			open_set[int(raw_o)] = true
		if _owner_view._plan_way_id == _owner_view._active_way_id:
			for raw_p in _owner_view._plan:
				plan_set[int(raw_p)] = true
		var owned_eff: Dictionary = open_set.duplicate()
		for pid in plan_set:
			owned_eff[pid] = true
		var tl_w: Vector2 = to_world(Vector2.ZERO)
		var br_w: Vector2 = to_world(size)
		var view_w := (
			Rect2(
				Vector2(minf(tl_w.x, br_w.x), minf(tl_w.y, br_w.y)),
				Vector2(absf(br_w.x - tl_w.x), absf(br_w.y - tl_w.y))
			)
			. grow(3.0)
		)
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
			var oa: bool = open_set.has(ia)
			var ob: bool = open_set.has(ib)
			var dst: PackedVector2Array = (
				gold_lines
				if (oa and ob)
				else (
					plan_lines
					if ((plan_set.has(ia) or oa) and (plan_set.has(ib) or ob))
					else (
						route_lines
						if (
							(_route.has(ia) or _route.has(ib))
							and (_route.has(ia) or owned_eff.has(ia))
							and (_route.has(ib) or owned_eff.has(ib))
						)
						else base_lines
					)
				)
			)
			dst.append(to_screen(wa))
			dst.append(to_screen(wb))
		if not base_lines.is_empty():
			draw_multiline(base_lines, WayGraphView.LINK_LOCKED, maxf(2.0, _scale * 0.13))
		if not route_lines.is_empty():
			draw_multiline(route_lines, WayGraphView.LINK_ROUTE, maxf(2.6, _scale * 0.20))
		if not plan_lines.is_empty():
			draw_multiline(plan_lines, Color(WayGraphView.LINK_PLAN, 0.35), maxf(5.0, _scale * 0.36))
			draw_multiline(plan_lines, WayGraphView.LINK_PLAN, maxf(2.8, _scale * 0.22))
		if not gold_lines.is_empty():
			draw_multiline(gold_lines, Color("#EAB956", 0.96), maxf(2.8, _scale * 0.25))
			draw_multiline(gold_lines, Color("#FFF2C8", 0.92), maxf(1.4, _scale * 0.11))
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
			var is_rival_locked: bool = (
				bool(nd.get("rival_locked", false)) or (_owner_view._plan_rival_conflict_reason(nd) != "")
			)
			var is_dead_end: bool = bool(nd.get("dead_end", false))
			var is_adj: bool = false
			if not is_open and not is_planned:
				for nb in _owner_view._adj_cache.get(nid, PackedInt32Array()) as PackedInt32Array:
					if owned_eff.has(nb):
						is_adj = true
						break
			var is_buyable: bool = is_adj and not is_rival_locked and not is_dead_end and unspent_left >= node_c
			var is_shortfall: bool = is_adj and not is_rival_locked and not is_dead_end and unspent_left < node_c
			var fill_c: Color = (
				Color("#2C1712")
				if k == "capstone"
				else (
					Color("#261D12")
					if k == "notable"
					else (Color("#2B2219").lerp(accent_c, 0.35) if k == "start" else Color("#1B1511"))
				)
			)
			var rim_c: Color = (
				_owner_view._class_colour("capstone")
				if k == "capstone"
				else (
					(_owner_view._affinity_colour() if tier == "minor" else _owner_view._class_colour("notable"))
					if k == "notable"
					else (_owner_view._class_colour("start") if k == "start" else Color("#8D7A5E"))
				)
			)
			var rival_c: Color = _owner_view._rival_colour()
			var shortfall_c: Color = _owner_view._shortfall_colour()
			var match_c: Color = _owner_view._match_colour()
			if is_open:
				fill_c = Color("#3A2A15").lerp(accent_c, 0.22)
				rim_c = WayGraphView.LINK_OPEN
				draw_circle(sp, r + 4.5, Color(WayGraphView.LINK_OPEN, 0.22))
			elif is_planned:
				fill_c = Color("#1B2D40")
				rim_c = WayGraphView.LINK_PLAN
				draw_circle(sp, r + 4.5, Color(WayGraphView.LINK_PLAN, 0.24))
			elif _route.has(nid):
				fill_c = Color("#1E2C3A")
				rim_c = WayGraphView.LINK_ROUTE
			elif is_rival_locked:
				fill_c = Color("#221010")
				rim_c = rival_c
			elif is_dead_end:
				fill_c = Color("#1F1526")
				rim_c = WayGraphView.MINOR_DUP_COLOUR
			elif is_buyable:
				fill_c = fill_c.lightened(0.14)
				rim_c = WayGraphView.FRONTIER_RING
			elif is_shortfall:
				rim_c = shortfall_c
			var ntex: Texture2D = (_node_textures[i] as Texture2D) if i < _node_textures.size() else null
			var icon_tint: Color = Color(0.78, 0.75, 0.70, 0.90)
			if is_open:
				icon_tint = Color(1.0, 1.0, 1.0, 1.0)
			elif is_planned:
				icon_tint = Color(0.92, 0.96, 1.0, 0.96)
			elif is_rival_locked:
				icon_tint = Color(0.55, 0.38, 0.38, 0.76)
			elif is_dead_end:
				icon_tint = Color(0.62, 0.52, 0.68, 0.80)
			elif is_buyable:
				icon_tint = Color(0.94, 0.91, 0.85, 0.94)
			elif _route.has(nid):
				icon_tint = Color(0.88, 0.94, 1.0, 0.94)
			_draw_node_shape(sp, r, k, fill_c, rim_c, ntex, icon_tint)
			if is_buyable:
				draw_arc(sp, r + 3.2, 0.0, TAU, 24, Color(WayGraphView.FRONTIER_RING, 0.85), 2.0)
			elif is_shortfall:
				draw_arc(sp, r + 3.2, 0.0, TAU, 24, Color(shortfall_c, 0.85), 2.0)
				if font != null and _scale >= 12.0:
					draw_string(
						font,
						sp + Vector2(r + 3.0, -r * 0.3),
						"-%d" % (node_c - unspent_left),
						HORIZONTAL_ALIGNMENT_LEFT,
						-1,
						12,
						shortfall_c
					)
			if is_rival_locked:
				var xr: float = r * 0.55
				draw_line(sp + Vector2(-xr, -xr), sp + Vector2(xr, xr), rival_c, 2.2)
				draw_line(sp + Vector2(xr, -xr), sp + Vector2(-xr, xr), rival_c, 2.2)
			elif bool(nd.get("shared_minor_duplicate", false)) and not is_open:
				draw_arc(sp, r + 2.5, 0.0, TAU, 20, WayGraphView.MINOR_DUP_COLOUR, 1.8)
			if _matches.has(nid):
				draw_arc(
					sp,
					r + 5.5,
					0.0,
					TAU,
					28,
					Color(
						match_c,
						1.0 if _is_reduced_motion() else (0.35 + 0.65 * absf(sin(_pulse * PI)))
					),
					2.4
				)
			if nid == _owner_view._selected_node_id or nid == _hover:
				draw_arc(
					sp,
					r + 4.5,
					0.0,
					TAU,
					28,
					Color(1.0, 1.0, 1.0, 0.95 if nid == _owner_view._selected_node_id else 0.68),
					2.4
				)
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
				draw_rect(Rect2(rx, ry, pw, ph), Color(0.08, 0.05, 0.04, 0.88))
				draw_rect(Rect2(rx, ry, pw, ph), Color(WayGraphView.BORDER_BRASS, 0.65), false, 1.0)
				draw_string(
					font,
					Vector2(rx + 7.0, ry + ph - 5.0),
					ftxt,
					HORIZONTAL_ALIGNMENT_LEFT,
					-1,
					flbl_sz,
					Color("#EFE2C4")
				)
		last_draw_ms = float(Time.get_ticks_usec() - t0_usec) / 1000.0

	func _draw_node_shape(
		sp: Vector2,
		r: float,
		kind: String,
		fill_c: Color,
		rim_c: Color,
		tex: Texture2D = null,
		icon_tint: Color = Color.WHITE
	) -> void:
		if kind in ["start", "capstone", "notable"]:
			# Recessed dark-lacquer medallion socket + painted packed-atlas medallion + subtle bronze/gilt/jade ring
			draw_circle(sp, r, Color("#110B08", 0.96))
			if tex != null:
				var half_ic: float = r * 0.95
				draw_texture_rect(
					tex, Rect2(sp.x - half_ic, sp.y - half_ic, half_ic * 2.0, half_ic * 2.0), false, icon_tint
				)
			else:
				draw_circle(sp, r * 0.88, fill_c)
			var frame_w: float = 2.6 if kind in ["start", "capstone"] else 2.2
			draw_arc(sp, r, 0.0, TAU, 28, rim_c, frame_w, true)
			draw_arc(sp, r * 0.86, 0.0, TAU, 24, Color(rim_c, 0.42), 1.0, true)
			if kind == "capstone":
				var pts := PackedVector2Array()
				var outer_r: float = r + 2.2
				var inner_r: float = r - 0.5
				for idx in 16:
					var ang: float = float(idx) * TAU / 16.0 - PI * 0.5
					pts.append(sp + Vector2(cos(ang), sin(ang)) * (outer_r if (idx % 2 == 0) else inner_r))
				pts.append(pts[0])
				draw_polyline(pts, Color(rim_c, 0.85), 1.4, true)
			elif kind == "start":
				var dpts := PackedVector2Array()
				var dr: float = r + 2.5
				for idx in 4:
					var ang: float = float(idx) * TAU / 4.0 - PI * 0.5
					dpts.append(sp + Vector2(cos(ang), sin(ang)) * dr)
				dpts.append(dpts[0])
				draw_polyline(dpts, Color(rim_c, 0.78), 1.5, true)
		else:
			draw_circle(sp, r, fill_c)
			if r >= 5.0:
				draw_circle(sp, r * 0.34, Color(rim_c, 0.35))
			draw_arc(sp, r, 0.0, TAU, 20, rim_c, 2.0, true)

	func _gui_input(event: InputEvent) -> void:
		if _owner_view == null:
			return
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
				zoom_by(1.2 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.2, mb.position)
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
		elif event is InputEventKey and event.is_pressed() and not DaoDoScreen.is_ime_active():
			var ke := event as InputEventKey
			var dir: Vector2 = (
				{KEY_LEFT: Vector2.LEFT, KEY_RIGHT: Vector2.RIGHT, KEY_UP: Vector2.UP, KEY_DOWN: Vector2.DOWN}
				. get(ke.physical_keycode, Vector2.ZERO)
			)
			if dir != Vector2.ZERO:
				if ke.shift_pressed:
					_owner_view.step_selection(dir)
				else:
					pan(-dir * 60.0)
			else:
				match ke.physical_keycode:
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
			accept_event()


class _WaySkyLayer:
	extends Control
	var _owner_canvas: _WayCanvas = null

	func _init(owner_canvas: _WayCanvas) -> void:
		_owner_canvas = owner_canvas

	func _draw() -> void:
		if _owner_canvas != null:
			_owner_canvas._draw_sky_layer(self)


class _WayHaloLayer:
	extends Control
	var _owner_canvas: _WayCanvas = null

	func _init(owner_canvas: _WayCanvas) -> void:
		_owner_canvas = owner_canvas

	func _draw() -> void:
		if _owner_canvas != null:
			_owner_canvas._draw_halo_layer(self)


class _WayBurstLayer:
	extends Control
	var _owner_canvas: _WayCanvas = null

	func _init(owner_canvas: _WayCanvas) -> void:
		_owner_canvas = owner_canvas

	func _draw() -> void:
		if _owner_canvas != null:
			_owner_canvas._draw_burst_layer(self)
