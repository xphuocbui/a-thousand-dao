class_name DaoDoScreen
extends GameWindow
## The Đạo Đồ full screen (`design/ux/dao-do-view.md`, `m2-gd-007`), laid out like Path of Exile's passive tree:
## - `D1` grouped carved-rosewood header bar hosting the `Tab bar` (`Đạo Đồ` + `Side-Trees`; `#39` The Way hidden
##   until M3), unified shared `Points` counter with rich `TooltipLayer` tooltip (next point sources, pending-plan
##   net stats, `bt_tree` curve, held/suppressed capabilities), Search, Plan (`Apply` / `Reset`), View, and no-start
##   Start chooser with `9`-point neighbourhood previews (`preview_9pt`).
## - `D2` zoomable canvas ([DaoDoCanvas]: frozen v5 map, 8,051 nodes / 7,289 Dao marks, red-green colourblind
##   Wood/Fire swap, Godot 4.7 widened lines) + corner [DaoDoMinimap] (compact-scaled & non-overlapping).
## - Dedicated `Side-Trees` tab ([SideTreeView]) for cultivation-technique & tree-bearing item mini-trees sharing
##   the single Đạo Đồ point pool (`side_tree_apply`).
## - `D3` floating mouse-transparent Node card (`AccessibilityServer.LIVE_POLITE`, `>= 4.5:1` WCAG text contrast).
## - `D4` reply strip (`AccessibilityServer.LIVE_POLITE`, apply results, mid-plan refusal, v5 migration refund).
## - Canonical Partial Gamepad bindings (`Left stick` pan, `LT`/`RT` zoom, `D-pad` spatial step, `A` plan, `Y` tooltip,
##   `B` back) and `FEATURE_IME`-guarded text/hotkey safety.

## The leave prompt was answered: [param go] true to go back to the map (keep or discard), false to stay.
signal leave_decided(go: bool)
## Emitted when the active D1 tab switches (`"dao_do"`, `"side_trees"`, or `"the_way"`).
signal tab_changed(tab_id: String)

## Reads one Đạo Đồ node: func(node_id: int, pending: Array) -> Dictionary (GameQuery.dao_do_node).
var node_reader: Callable = func(_id: int, _p: Array) -> Dictionary: return {}
## Reads aggregated net stats for a pending main-tree plan: func(pending: Array) -> Array.
var plan_summary_reader: Callable = func(_p: Array) -> Array: return []
## Reads all held Side-Trees: func() -> Dictionary (GameQuery.side_trees).
var side_trees_reader: Callable = func() -> Dictionary: return {}
## Reads glimpsed Ways & shared-pool Way state: func() -> Dictionary (GameQuery.dao_ways).
var ways_reader: Callable = func() -> Dictionary: return {}
## Reads one Cluster Mastery popover DTO:
## func(cluster_id: int, pending_nodes: Array, pending_masteries: Dictionary) -> Dictionary (GameQuery.dao_do_cluster_mastery).
var mastery_reader: Callable = func(_cid: int, _pn: Array, _pm: Dictionary) -> Dictionary: return {}
## Read-only Effect rule lookup (`effect_name -> rule_text`) injected from frozen GameData for WayGraphView.
var way_effect_rules: Dictionary = {}
## Optional callback fired when hovering a canvas node so transient TooltipLayer hover tips close cleanly.
var on_canvas_hover: Callable = Callable()

var _minimap := DaoDoMinimap.new()   # the corner overview (weak-point review 2026-11-24 #11)
## The static map (DaoDoTree), set once by the map screen.
var tree: DaoDoTree = null
## ui_windows.json dao_do (families, colours, open_scale, icons).
var cfg: Dictionary = {}
## Accessibility flags propagated from PlayerSettings / MapScreen.
var reduced_motion: bool = false
var colourblind: bool = false

const TAB_DAO_DO := "dao_do"
const TAB_SIDE_TREES := "side_trees"
const TAB_THE_WAY := "the_way"
const CARD_BG := Color(0.11, 0.07, 0.05, 0.96)
const CLASS_COLOURS := {"notable": Color("#E9C46A"), "keystone": Color("#FF8A5C"), "start": Color("#F4F1EA"),
	"small": Color("#E8D9B5"), "road": Color("#C9B997")}
const STAT_COLOUR := Color("#E8C678")      # warm antique gold for stat bonuses on dark rosewood (~11.4:1)
const AFFINITY_COLOUR := Color("#7EC8A4")  # muted jade for element affinity, purity scale and capabilities (~9.5:1)
const HINT_COLOUR := Color("#D7C29E")      # warm parchment/brass for subtle action hints (~10.5:1)
const NOTE_COLOUR := Color("#C9B99A")      # warm stone parchment for notes/rule text (~9.4:1)
const WARN_COLOUR := Color("#FF8A5C")      # bright vermilion-coral for warnings/closings (~8.1:1)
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

var _holder: Control = null
var _canvas := DaoDoCanvas.new()
var _side_tree_view := SideTreeView.new()
var _way_graph_view := WayGraphView.new()
var _card := PanelContainer.new()
var _card_box := VBoxContainer.new()
var _mastery_popover := PanelContainer.new()
var _mastery_scroll := ScrollContainer.new()
var _mastery_box := VBoxContainer.new()
var _mastery_badge := Button.new()
var _mastery_mode: bool = false
var _search := LineEdit.new()
var _count := Label.new()
var _apply := Button.new()
var _reset := Button.new()
var _counters := Label.new()
var _plan: Array = []          # pending main-tree node ids, in the order they will open
var _mastery_plan: Dictionary = {}   # str(cluster_id) -> mastery_id staged for Apply
var _mastery_open_cid: int = -1      # cluster id currently open in the Mastery Picker popover (-1 closed)
var _hover_mastery_cid: int = -1
var _sel: int = -1
var _card_id: int = -2
var _matches: Array = []
var _match_at: int = -1
var _armed: String = ""        # "apply", "leave", "start:<key>", "switch_tab:<tab>"
var _active_tab: String = TAB_DAO_DO
var _side_view_data: Dictionary = {}
var _ways_view_data: Dictionary = {}
var _set_up: bool = false
var _canvas_initialized: bool = false
var _names: Dictionary = {}    # node id -> folded name + stat words, for search
var _migration_notice_shown: bool = false


## Window kind identifier for FullScreenHost routing (`"dao_do"`).
func kind() -> String:
	return "dao_do"


## Localized title for the active D1 tab (`Đạo Đồ`, `Side-Trees`, or `The Way`).
func window_title(_v: Dictionary) -> String:
	if _active_tab == TAB_SIDE_TREES:
		return _t("ui.dao_do.ao_o_side_trees")
	if _active_tab == TAB_THE_WAY:
		return _t("ui.dao_do.ao_o_the_way")
	return _t("ui.dao_do.ao_o")


## Requests full-width FullScreenHost layout instead of a centered parchment column.
func full_width() -> bool:
	return true


## Returns the D1 shared points counter label control (for focus and tooltip anchoring).
func points_counter_control() -> Label:
	return _counters


## Active D1 tab (`"dao_do"`, `"side_trees"`, or `"the_way"`).
func active_tab() -> String:
	return _active_tab


## The main-tree plan (pending node ids), for tests and the leave prompt.
func plan() -> Array:
	return _plan.duplicate()


## The staged Cluster Mastery picks (`str(cluster_id) -> mastery_id`), for tests and the leave prompt.
func mastery_plan() -> Dictionary:
	return _mastery_plan.duplicate()


## The Cluster Mastery picker popover PanelContainer (for tests).
func mastery_popover() -> PanelContainer:
	return _mastery_popover


## True while the Cluster Mastery picker popover is open.
func is_mastery_popover_open() -> bool:
	return _mastery_popover.visible and _mastery_open_cid >= 0


## Cluster ID currently displayed in the Mastery picker popover, or -1 if closed.
func open_mastery_popover_cluster() -> int:
	return _mastery_open_cid if _mastery_popover.visible else -1


## Current text of the toolbar Cluster Mastery points badge (for tests).
func mastery_badge_text() -> String:
	return _mastery_badge.text


## True while interactive Cluster Mastery Mode is active on the Đạo Đồ canvas.
func is_mastery_mode() -> bool:
	return _mastery_mode


## Toggles interactive Cluster Mastery Mode on or off.
func set_mastery_mode(on: bool) -> void:
	var want: bool = on and (_active_tab == TAB_DAO_DO)
	if _mastery_mode == want:
		_mastery_badge.set_pressed_no_signal(_mastery_mode)
		return
	_mastery_mode = want
	_mastery_badge.set_pressed_no_signal(_mastery_mode)
	if _mastery_mode:
		_hide_card()
		_canvas.set_route([])
		_sel = -1
		_canvas.select(-1)
	else:
		close_mastery_popover()
		_hover_mastery_cid = -1
		_hide_card()
	_canvas.set_mastery_mode(_mastery_mode)
	_build_bar()


func _on_mastery_badge_pressed() -> void:
	set_mastery_mode(not _mastery_mode)


## The pending side-tree allocations for the active side tree, for tests.
func side_tree_plan() -> Array:
	return _side_tree_view.plan()


## The pending Way node allocations for the active Way, for tests.
func way_plan() -> Array:
	return _way_graph_view.plan()


## True while any of the three D1 tabs holds uncommitted edits (hud.md).
func has_uncommitted() -> bool:
	return not _plan.is_empty() or not _mastery_plan.is_empty() or _side_tree_view.has_uncommitted() or _way_graph_view.has_uncommitted()


## Clears the active tab's pending plan (Reset, or Discard).
func reset_plan() -> void:
	if _active_tab == TAB_SIDE_TREES:
		_side_tree_view.reset_plan()
		_build_bar()
		return
	if _active_tab == TAB_THE_WAY:
		_way_graph_view.reset_plan()
		_build_bar()
		return
	_plan.clear()
	_mastery_plan.clear()
	_refresh_state()
	_build_bar()
	if is_mastery_popover_open():
		_refresh_open_mastery_popover()


## Clears all three tabs' pending plans (Discard on leaving).
func reset_all_plans() -> void:
	_plan.clear()
	_mastery_plan.clear()
	close_mastery_popover()
	_side_tree_view.reset_plan()
	_way_graph_view.reset_plan()
	_refresh_state()
	_build_bar()


## The canvas (for tests and the shot arguments).
func canvas() -> DaoDoCanvas:
	return _canvas


## The Side-Trees tab view (for tests and the shot arguments).
func side_tree_view() -> SideTreeView:
	return _side_tree_view


## The Way (`Đạo`) tab view (for tests and the shot arguments).
func way_graph_view() -> WayGraphView:
	return _way_graph_view


## The hover card's text (for tests): every Label in it.
func card_text() -> String:
	var out: PackedStringArray = []
	for l in _card_box.find_children("*", "Label", true, false):
		out.append((l as Label).text)
	return "\n".join(out)


## Propagates reduced-motion and red-green colourblind accessibility settings to canvas, SideTreeView, & WayGraphView.
func set_accessibility(reduced_on: bool, colourblind_on: bool) -> void:
	reduced_motion = reduced_on
	colourblind = colourblind_on
	var eff_reduced: bool = reduced_motion or (DisplayServer.accessibility_should_reduce_animation() == 1)
	_canvas.set_accessibility(eff_reduced, colourblind)
	_side_tree_view.set_accessibility(eff_reduced, colourblind)
	_way_graph_view.set_accessibility(eff_reduced, colourblind)


## Sets red-green colourblind mode (Wood/Fire land swap).
func set_colourblind(on: bool) -> void:
	set_accessibility(reduced_motion, on)


## True when OS/TSF IME composition is active (routed through [InputGuards]).
static func is_ime_active() -> bool:
	return InputGuards.is_ime_composing()


## Computes WCAG 2.1 relative contrast ratio between [param fg] and [param bg] (for contrast checks/tests).
static func contrast_ratio(fg: Color, bg: Color) -> float:
	var l1: float = _rel_luminance(fg)
	var l2: float = _rel_luminance(bg)
	var hi: float = maxf(l1, l2)
	var lo: float = minf(l1, l2)
	return (hi + 0.05) / (lo + 0.05)


static func _rel_luminance(c: Color) -> float:
	var r: float = _srgb_lin(c.r)
	var g: float = _srgb_lin(c.g)
	var b: float = _srgb_lin(c.b)
	return 0.2126 * r + 0.7152 * g + 0.0722 * b


static func _srgb_lin(v: float) -> float:
	return v / 12.92 if v <= 0.03928 else pow((v + 0.055) / 1.055, 2.4)


## Returns the initial focus control for the currently active D1 tab.
func first_focus() -> Control:
	if _active_tab == TAB_SIDE_TREES:
		return _side_tree_view.first_focus()
	if _active_tab == TAB_THE_WAY:
		return _way_graph_view.first_focus()
	return _canvas


## Switches between `"dao_do"`, `"side_trees"`, and `"the_way"`. If the current tab has an uncommitted plan and
## [param force] is false, arms the inline Keep / Discard / Cancel guard instead of switching immediately.
func switch_tab(target_tab: String, force: bool = false) -> bool:
	if target_tab != TAB_DAO_DO and target_tab != TAB_SIDE_TREES and target_tab != TAB_THE_WAY:
		return false
	if target_tab == _active_tab:
		return true
	var current_dirty: bool = false
	if _active_tab == TAB_DAO_DO:
		current_dirty = not _plan.is_empty() or not _mastery_plan.is_empty()
	elif _active_tab == TAB_SIDE_TREES:
		current_dirty = _side_tree_view.has_uncommitted()
	elif _active_tab == TAB_THE_WAY:
		current_dirty = _way_graph_view.has_uncommitted()
	if current_dirty and not force:
		_armed = "switch_tab:" + target_tab
		_build_bar()
		return false
	_armed = ""
	_active_tab = target_tab
	if _active_tab != TAB_DAO_DO and _mastery_mode:
		_mastery_mode = false
		_mastery_badge.set_pressed_no_signal(false)
		_hover_mastery_cid = -1
		_canvas.set_mastery_mode(false)
	_hide_card()
	close_mastery_popover()
	_way_graph_view.clear_selection()
	_sync_tab_visibility()
	if _active_tab == TAB_SIDE_TREES:
		_refresh_side_trees()
	elif _active_tab == TAB_THE_WAY:
		_refresh_ways()
	elif _active_tab == TAB_DAO_DO and not _canvas_initialized:
		_ensure_main_canvas_setup()
		_refresh_state()
		_canvas.centre_on_set(Array(view.get("open", [])), float(cfg.get("open_scale", 18.0)))
	_build_bar()
	tab_changed.emit(_active_tab)
	var f: Control = first_focus()
	if f != null:
		focus_later(f)
	return true


## Cancels active inline states (IME preedit, search focus, mastery popover, armed confirmation, mastery mode, or node selection).
func cancel_inline() -> bool:
	if InputGuards.is_ime_composing():
		InputGuards.cancel_text_input(get_viewport())
		return true
	if _search.has_focus():
		_search.release_focus()
		return true
	if is_mastery_popover_open():
		close_mastery_popover()
		return true
	if _armed != "":
		_armed = ""
		_build_bar()
		return true
	if _mastery_mode:
		set_mastery_mode(false)
		return true
	if _active_tab == TAB_THE_WAY and _way_graph_view.clear_selection():
		return true
	if _sel >= 0:
		_sel = -1
		_canvas.select(-1)
		_hide_card()
		return true
	return false


## Renders the Đạo Đồ screen from [param v], switching to [param section] if given and locking edits when [param is_locked].
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	view = v
	locked = is_locked or bool(v.get("event_waiting", false))
	if not _set_up:
		_set_up_layout()
	refresh_chrome_locale()
	if section == TAB_SIDE_TREES:
		_active_tab = TAB_SIDE_TREES
	elif section == TAB_THE_WAY:
		_active_tab = TAB_THE_WAY
	elif section == TAB_DAO_DO:
		_active_tab = TAB_DAO_DO
	if _active_tab != TAB_DAO_DO and _mastery_mode:
		_mastery_mode = false
		_mastery_badge.set_pressed_no_signal(false)
		_hover_mastery_cid = -1
		_canvas.set_mastery_mode(false)
	var open: Array = Array(v.get("open", []))
	_plan = _plan.filter(func(n): return not open.has(int(n)))   # marks opened meanwhile drop out of the plan
	_prune_mastery_plan()
	_refresh_side_trees()
	_refresh_ways()
	if _active_tab == TAB_DAO_DO:
		_ensure_main_canvas_setup()
	_refresh_state()
	_sync_tab_visibility()
	_update_minimap_size()
	_build_bar()
	_hide_card()
	if is_mastery_popover_open():
		_refresh_open_mastery_popover()
	if section == "" and _active_tab == TAB_DAO_DO:
		_canvas.centre_on_set(open, float(cfg.get("open_scale", 18.0)))
	var refund_pts: int = int(v.get("migration_refund_pts", 0))
	if refund_pts > 0 and not _migration_notice_shown:
		_migration_notice_shown = true
		show_reply([_t("ui.dao_do.ao_o_updated_to_v5_refunded", {"p0": points_text(refund_pts, _loc())})])


func _set_up_layout() -> void:
	_set_up = true
	# Ensure Gamepad Y is wired into TooltipLayer's tooltip_open action (dao-do-view.md Partial Gamepad).
	_ensure_gamepad_tooltip_binding()
	# Godot 4.7.1 AccessKit polite live region on D4 Reply strip and D3 Node card (ADR-0005 / ADR-0010).
	_reply_text.accessibility_live = AccessibilityServer.LIVE_POLITE
	_card.accessibility_live = AccessibilityServer.LIVE_POLITE

	# the canvas fills the body instead of the scrolling column: the whole body area (scroll and side pane) is hidden
	# and the canvas takes its place (scroll alone is nested in that area since the side pane, 2026-11-24)
	body_area().visible = false
	var holder := Control.new()   # the canvas with the hover card floating over it, plus the Side-Trees tab view
	holder.name = "CanvasHolder"
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(holder)
	move_child(holder, body_area().get_index())
	_holder = holder
	_canvas.loc = _loc()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.colours = cfg.get("colours", {})
	_canvas.families = cfg.get("families", {})
	_canvas.set_accessibility(reduced_motion or (DisplayServer.accessibility_should_reduce_animation() == 1), colourblind)
	holder.add_child(_canvas)

	_side_tree_view.loc = _loc()
	_side_tree_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_side_tree_view.visible = false
	_side_tree_view.plan_changed.connect(_on_side_tree_plan_changed)
	_side_tree_view.graph_interacted.connect(_close_transient_hover_tips)
	holder.add_child(_side_tree_view)

	_way_graph_view.loc = _loc()
	_way_graph_view.effect_rules = way_effect_rules
	_way_graph_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_way_graph_view.visible = false
	_way_graph_view.plan_changed.connect(_on_way_plan_changed)
	_way_graph_view.graph_interacted.connect(_close_transient_hover_tips)
	holder.add_child(_way_graph_view)

	# the Rosewood-and-Brass hover card: dark rosewood plate with brass border; ignores mouse so it never blocks the tree
	var sb := StyleBoxFlat.new()
	sb.bg_color = CARD_BG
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

	# the minimap in the bottom-right corner (weak-point review 2026-11-24 #11); scales down on compact 1280x720
	_minimap.name = "Minimap"
	_minimap.loc = _loc()
	_minimap.canvas = _canvas
	_minimap.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_update_minimap_size()
	holder.add_child(_minimap)

	# Carved-rosewood & brass Cluster Mastery picker popover (sits above canvas & minimap; blocks click-through)
	_mastery_popover.name = "MasteryPopover"
	var msb := StyleBoxFlat.new()
	msb.bg_color = CARD_BG
	msb.border_color = Illustrated.BRASS
	msb.set_border_width_all(2)
	msb.set_corner_radius_all(4)
	msb.set_content_margin_all(12)
	_mastery_popover.add_theme_stylebox_override(&"panel", msb)
	_mastery_popover.mouse_filter = Control.MOUSE_FILTER_STOP
	_mastery_popover.visible = false
	_mastery_popover.accessibility_live = AccessibilityServer.LIVE_POLITE
	_mastery_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_mastery_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_mastery_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mastery_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_mastery_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mastery_box.add_theme_constant_override("separation", 6)
	_mastery_scroll.add_child(_mastery_box)
	_mastery_popover.add_child(_mastery_scroll)
	holder.add_child(_mastery_popover)

	_canvas.hovered.connect(_on_hover)
	_canvas.selected.connect(_on_click)
	_canvas.mastery_hovered.connect(_on_mastery_hover)
	_canvas.mastery_sigil_clicked.connect(_on_mastery_sigil_clicked)
	_canvas.mastery_cluster_clicked.connect(_on_mastery_cluster_clicked)
	_canvas.gui_input.connect(_canvas_keys)
	_search.placeholder_text = _t("ui.dao_do.search_ctrl_f")
	_search.accessibility_name = _t("ui.dao_do.search_the_ao_o")
	_search.custom_minimum_size = Vector2(210, TOOLBAR_CONTROL_H)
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
	TooltipLayer.set_tip(_search, _t("ui.dao_do.search_marks_by_name_stat_or_capability_ctrl"))
	_search.text_changed.connect(_on_search)
	_search.text_submitted.connect(_on_search_enter)
	set_process(true)


## Refreshes static chrome labels and child tooltips in place for the active [Loc].
func refresh_chrome_locale() -> void:
	_canvas.loc = _loc()
	_minimap.loc = _loc()
	_side_tree_view.loc = _loc()
	_way_graph_view.loc = _loc()
	_canvas.refresh_locale()
	_minimap.refresh_locale()
	_side_tree_view.refresh_chrome_locale()
	_way_graph_view.refresh_chrome_locale()


## Refreshes Đạo Đồ chrome, canvas/minimap tooltips, and active tab views on [signal Loc.locale_changed].
func refresh_locale() -> void:
	refresh_chrome_locale()
	_side_tree_view.refresh_locale()
	_way_graph_view.refresh_locale()
	if _set_up:
		_search.placeholder_text = _t("ui.dao_do.search_ctrl_f")
		_search.accessibility_name = _t("ui.dao_do.search_the_ao_o")
		TooltipLayer.set_tip(_search, _t("ui.dao_do.search_marks_by_name_stat_or_capability_ctrl"))
		_build_bar()
		if not view.is_empty():
			_refresh_side_trees()
			_refresh_ways()
			_refresh_state()
			if is_mastery_popover_open():
				_refresh_open_mastery_popover()


func _detach_keepers() -> void:
	for keep in [_search, _count, _counters, _mastery_badge, _apply, _reset]:
		if keep != null and is_instance_valid(keep) and keep.get_parent() != null:
			keep.get_parent().remove_child(keep)


## Clears per-session Đạo Đồ state (including one-shot migration notice flag) on Load / New Game.
func reset_session() -> void:
	_migration_notice_shown = false
	_plan.clear()
	_mastery_plan.clear()
	_mastery_open_cid = -1
	_hover_mastery_cid = -1
	_sel = -1
	_card_id = -2
	_matches.clear()
	_match_at = -1
	_armed = ""
	_active_tab = TAB_DAO_DO
	_side_view_data.clear()
	_ways_view_data.clear()
	_names.clear()
	_mastery_mode = false
	_detach_keepers()
	if _set_up:
		_hide_card()
		close_mastery_popover()
	if is_instance_valid(_search):
		_search.text = ""
	if is_instance_valid(_count):
		_count.text = ""
	super.reset_session()


static func _ensure_gamepad_tooltip_binding() -> void:
	TooltipLayer.ensure_action()
	var has_y: bool = false
	for ev in InputMap.action_get_events(TooltipLayer.ACTION):
		if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index == JOY_BUTTON_Y:
			has_y = true
			break
	if not has_y:
		var ev_y := InputEventJoypadButton.new()
		ev_y.button_index = JOY_BUTTON_Y
		InputMap.action_add_event(TooltipLayer.ACTION, ev_y)


func _update_minimap_size() -> void:
	var vw: float = get_viewport_rect().size.x
	var is_compact: bool = compact or (vw > 0.0 and vw < 1500.0)
	var mpx: float = 160.0 if is_compact else float(cfg.get("minimap_px", 220.0))
	_minimap.offset_left = -mpx - 14.0
	_minimap.offset_top = -mpx - 14.0
	_minimap.offset_right = -14.0
	_minimap.offset_bottom = -14.0


func _sync_tab_visibility() -> void:
	var is_main: bool = (_active_tab == TAB_DAO_DO)
	var is_side: bool = (_active_tab == TAB_SIDE_TREES)
	var is_way: bool = (_active_tab == TAB_THE_WAY)
	_canvas.visible = is_main
	_minimap.visible = is_main
	_side_tree_view.visible = is_side
	_way_graph_view.visible = is_way
	if not is_main:
		_card.visible = false
		close_mastery_popover()


func _refresh_side_trees() -> void:
	if side_trees_reader.is_valid():
		var sd: Dictionary = side_trees_reader.call()
		if sd is Dictionary and not (sd as Dictionary).is_empty():
			_side_view_data = sd
	if _active_tab != TAB_SIDE_TREES:
		return
	var vw: float = get_viewport_rect().size.x
	_side_tree_view.compact = compact or (vw > 0.0 and vw < 1500.0)
	_side_tree_view.set_accessibility(reduced_motion or (DisplayServer.accessibility_should_reduce_animation() == 1), colourblind)
	_side_tree_view.set_view(_side_view_data, locked)


func _refresh_ways() -> void:
	if ways_reader.is_valid():
		var wd: Dictionary = ways_reader.call()
		if wd is Dictionary and not (wd as Dictionary).is_empty():
			_ways_view_data = wd
	if _active_tab != TAB_THE_WAY:
		return
	var vw: float = get_viewport_rect().size.x
	_way_graph_view.compact = compact or (vw > 0.0 and vw < 1500.0)
	_way_graph_view.effect_rules = way_effect_rules
	_way_graph_view.set_accessibility(reduced_motion or (DisplayServer.accessibility_should_reduce_animation() == 1), colourblind)
	_way_graph_view.set_view(_ways_view_data, locked)


func _on_side_tree_plan_changed() -> void:
	_build_bar()


func _on_way_plan_changed() -> void:
	_build_bar()


func _close_transient_hover_tips() -> void:
	if on_canvas_hover.is_valid():
		on_canvas_hover.call()


func _build() -> void:
	pass   # the bar is built by _build_bar; the canvas lives outside the body


## Builds the rich `TooltipLayer` content dictionary for the `D1 Points` counter badge
## (unified `unspent · Đạo Đồ · Side · Way` shared pool, next point sources, pending-plan net stats,
## `bt_tree` curve, held/suppressed capabilities, and glimpsed Ways).
func points_tooltip_content(_at: Vector2 = Vector2.INF) -> Dictionary:
	var v: Dictionary = view
	var pts: int = int(v.get("points", 0))
	var open_marks: int = int(v.get("open_marks_count", maxi(0, Array(v.get("open", [])).size() - 1)))
	var side_spent: int = int(v.get("side_tree_points_spent", _side_view_data.get("side_tree_points_spent", 0)))
	var way_spent: int = int(v.get("way_points_spent", _ways_view_data.get("way_points_spent", 0)))
	var total_pts: int = int(v.get("points_total", pts + open_marks + side_spent + way_spent))
	var next_line: String = str(v.get("next_points", ""))
	var summary_s: String = next_line if next_line != "" else _t("ui.way.shared_pool_summary")
	var lines: Array = []
	lines.append(_t("ui.way.shared_pool_line", {"total": total_pts, "dao": open_marks, "side": side_spent, "way": way_spent, "unspent": pts}))
	# 1. Next point sources breakdown
	var next_srcs: Array = Array(v.get("next_sources", []))
	if not next_srcs.is_empty():
		var src_parts: PackedStringArray = []
		for ns in next_srcs:
			if ns is Dictionary:
				src_parts.append("%s (+%d)" % [str((ns as Dictionary).get("label", "")), int((ns as Dictionary).get("points", 0))])
		if not src_parts.is_empty():
			lines.append(_t("ui.dao_do.next_sources", {"p0": ", ".join(src_parts)}))
	# 2. Aggregated pending-plan net stat summary
	if _active_tab == TAB_DAO_DO and not _plan.is_empty():
		var psum: Array = plan_summary_reader.call(_plan) if plan_summary_reader.is_valid() else []
		lines.append(_t("ui.dao_do.pending_ao_o_plan_pts", {"p0": _plan.size()}))
		if psum.is_empty():
			lines.append("  " + _t("ui.dao_do.travel_effect_marks_queued"))
		else:
			for pl in psum.slice(0, 6):
				lines.append("  " + str(pl))
	elif _active_tab == TAB_SIDE_TREES and _side_tree_view.has_uncommitted():
		var ssum: Array = _side_tree_view.pending_plan_stat_lines()
		lines.append(_t("ui.dao_do.pending_side_tree_plan_pts", {"p0": _side_tree_view.plan().size()}))
		for sl in ssum.slice(0, 6):
			lines.append("  " + str(sl))
	elif _active_tab == TAB_THE_WAY and _way_graph_view.has_uncommitted():
		var wsum: Array = _way_graph_view.pending_plan_stat_lines()
		lines.append(_t("ui.way.pending_way_plan_pts", {"nodes": _way_graph_view.plan_node_count(), "pts": _way_graph_view.plan_cost()}))
		for wl in wsum.slice(0, 6):
			lines.append("  " + str(wl))
	# 3. Breakthrough curve (bt_tree) summary
	var bt: Dictionary = Dictionary(v.get("bt_tree_summary", {}))
	var raw_bt: float = float(bt.get("raw_sum", 0.0))
	var curved_bt: float = float(bt.get("curved_bt_tree", 0.0))
	var k_bt: float = float(bt.get("k", 8.0))
	lines.append(_t("ui.dao_do.breakthrough_curve_bt_tree_raw_curved_k", {"p0": ("%.1f" % (raw_bt)), "p1": ("%.1f" % (curved_bt)), "p2": ("%.0f" % (k_bt))}))
	# 4. Held / suppressed capabilities list with reasons
	var caps: Array = Array(v.get("capabilities", []))
	if caps.is_empty():
		lines.append(_t("ui.dao_do.capabilities_none_held_yet"))
	else:
		lines.append(_t("ui.dao_do.held_capabilities", {"p0": caps.size()}))
		for raw_cap in caps:
			if not (raw_cap is Dictionary):
				continue
			var cap_d: Dictionary = raw_cap as Dictionary
			var cname: String = str(cap_d.get("name_en", cap_d.get("name", "?")))
			var rtxt: String = str(cap_d.get("rule_text", ""))
			if bool(cap_d.get("suppressed", false)):
				var why_s: String = str(cap_d.get("reason", _t("ui.dao_do.suppressed")))
				lines.append("  • %s [SUPPRESSED — %s]" % [cname, why_s])
			else:
				lines.append("  • %s: %s" % [cname, rtxt])
	return {
		"id": "dao_do_points_summary",
		"title": _t("ui.dao_do.ao_o_points_shared_pool"),
		"fact": _t("ui.way.shared_pool_fact", {"unspent": points_text(pts, _loc()), "dao": open_marks, "side": side_spent, "way": way_spent}),
		"summary": summary_s,
		"lines": lines,
	}


func _build_bar() -> void:
	_detach_keepers()
	for c in header.get_children():
		header.remove_child(c)
		c.queue_free()
	var v: Dictionary = view
	var is_main: bool = (_active_tab == TAB_DAO_DO)
	var is_side: bool = (_active_tab == TAB_SIDE_TREES)
	var is_way: bool = (_active_tab == TAB_THE_WAY)
	var node_cost: int = _plan.size()
	var mastery_cost: int = _mastery_plan.size()
	var cost: int = node_cost if is_main else (_side_tree_view.plan().size() if is_side else _way_graph_view.plan_cost())
	var pts: int = int(v.get("points", 0))
	var mastery_budget: int = int(v.get("mastery_budget", 0))
	var mastery_rem: int = int(v.get("mastery_remaining", 0))
	var mastery_rem_after: int = maxi(0, mastery_rem - mastery_cost)
	var open_marks: int = int(v.get("open_marks_count", maxi(0, Array(v.get("open", [])).size() - 1)))
	var side_spent: int = int(v.get("side_tree_points_spent", _side_view_data.get("side_tree_points_spent", 0)))
	var way_spent: int = int(v.get("way_points_spent", _ways_view_data.get("way_points_spent", 0)))
	var side_count: int = Array(_side_view_data.get("trees", [])).size()
	var way_count: int = Array(_ways_view_data.get("ways", [])).size()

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
	var use_flow: bool = vw > 0.0 and vw < 1640.0
	var row: Container = HFlowContainer.new() if use_flow else HBoxContainer.new()
	row.name = "ToolbarRow"
	if use_flow:
		(row as HFlowContainer).add_theme_constant_override("h_separation", 8)
		(row as HFlowContainer).add_theme_constant_override("v_separation", 6)
	else:
		(row as HBoxContainer).add_theme_constant_override("separation", 8)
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

	# D1 Tab bar (`Đạo Đồ` | `Side-Trees` | `The Way (Đạo)`)
	var g_tabs: HBoxContainer = group.call("tabs")
	g_tabs.name = "DaoDoTabBar"
	var way_tab_lbl: String = _t("ui.dao_do.tab.the_way_count", {"count": way_count}) if way_count > 0 else _t("ui.dao_do.tab.the_way")
	var has_fifth_slot: bool = bool(_ways_view_data.get("has_fifth_dao_slot", false)) or str(_ways_view_data.get("avatar_way_id", "")) != ""
	var way_tab_tip: String = ("%s %s" % [_t("ui.way.tab_tooltip"), _t("ui.way.avatar_stat_notice")]) if has_fifth_slot else _t("ui.way.tab_tooltip")
	for tab_spec in [
		[TAB_DAO_DO, _t("ui.dao_do.ao_o"), _t("ui.dao_do.main_frozen_v5_ao_o_passive_tree_8_051_nodes")],
		[TAB_SIDE_TREES, (_t("ui.dao_do.side_trees", {"p0": side_count})) if side_count > 0 else _t("ui.dao_do.side_trees_2"),
			_t("ui.dao_do.cultivation_technique_and_tree_bearing_item")],
		[TAB_THE_WAY, way_tab_lbl, way_tab_tip],
	]:
		var tid: String = str(tab_spec[0])
		var tb := Button.new()
		tb.name = "Tab_" + tid
		tb.text = str(tab_spec[1])
		tb.custom_minimum_size = Vector2(0, TOOLBAR_CONTROL_H)
		tb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var is_cur_tab: bool = (_active_tab == tid)
		tb.disabled = is_cur_tab
		if is_cur_tab:
			tb.set_meta(&"active_start", true)
			tb.accessibility_name = tb.text + ", " + _t("ui.dao_do.active_tab")
		else:
			tb.accessibility_name = _t("ui.dao_do.switch_to_tab", {"p0": tb.text})
			tb.pressed.connect(func(): switch_tab(tid))
		TooltipLayer.set_tip(tb, {"title": tb.text, "summary": str(tab_spec[2])})
		g_tabs.add_child(tb)

	# D1 Points group (unified across all three tabs: unspent · Đạo Đồ · Side · Way; focusable TooltipLayer stop)
	var g_pts: HBoxContainer = group.call("points")
	var pts_line: String = _t("ui.dao_do.unspent", {"p0": points_text(pts, _loc())}) + "  ·  " + _t("ui.way.points_breakdown_short", {"dao": open_marks, "side": side_spent, "way": way_spent})
	if cost > 0:
		pts_line += "  ·  " + _t("ui.dao_do.plan", {"p0": cost, "p1": _t("ui.dao_do.covered") if cost <= pts else _t("ui.dao_do.short", {"p0": (cost - pts)})})
	_counters.text = pts_line
	_counters.theme_type_variation = &"WoodHeading"
	_counters.add_theme_font_size_override("font_size", 16)
	_counters.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_counters.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_counters.mouse_filter = Control.MOUSE_FILTER_STOP
	_counters.focus_mode = Control.FOCUS_ALL
	_counters.accessibility_name = _counters.text + ". " + _t("ui.dao_do.press_q_or_f2_for_point_sources_breakthrough")
	TooltipLayer.set_tip(_counters, points_tooltip_content)
	g_pts.add_child(_counters)

	# D1 Cluster Mastery Points toggle button (`Đạo Đồ` tab; toggles interactive Mastery Mode)
	if is_main:
		var g_mast: HBoxContainer = group.call("mastery")
		var has_unlocked_clusters: bool = not _effective_unlocked_mastery_clusters().is_empty()
		_mastery_badge.name = "MasteryBadge"
		_mastery_badge.toggle_mode = true
		_mastery_badge.set_pressed_no_signal(_mastery_mode)
		_mastery_badge.custom_minimum_size = Vector2(0, TOOLBAR_CONTROL_H)
		_mastery_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_mastery_badge.mouse_filter = Control.MOUSE_FILTER_STOP
		_mastery_badge.focus_mode = Control.FOCUS_ALL
		if _mastery_mode:
			_mastery_badge.text = _t("ui.dao_do.mastery.mode_badge_staged", {
				"remaining": mastery_rem_after, "budget": mastery_budget, "staged": mastery_cost,
			}) if mastery_cost > 0 else _t("ui.dao_do.mastery.mode_badge", {
				"remaining": mastery_rem, "budget": mastery_budget,
			})
		else:
			_mastery_badge.text = _t("ui.dao_do.mastery.badge_staged", {
				"remaining": mastery_rem_after, "budget": mastery_budget, "staged": mastery_cost,
			}) if mastery_cost > 0 else _t("ui.dao_do.mastery.badge", {
				"remaining": mastery_rem, "budget": mastery_budget,
			})
		_mastery_badge.add_theme_font_size_override("font_size", 15)
		if _mastery_mode:
			var m_act := Illustrated.box(ACTIVE_START_BG, ACTIVE_START_BORDER, 2, 0.0, 3)
			m_act.content_margin_left = 10.0
			m_act.content_margin_right = 10.0
			m_act.content_margin_top = 4.0
			m_act.content_margin_bottom = 4.0
			var m_act_hov := Illustrated.box(Color("#422A1B"), Color("#F3CE74"), 2, 0.0, 3)
			m_act_hov.content_margin_left = 10.0
			m_act_hov.content_margin_right = 10.0
			m_act_hov.content_margin_top = 4.0
			m_act_hov.content_margin_bottom = 4.0
			_mastery_badge.add_theme_stylebox_override(&"normal", m_act)
			_mastery_badge.add_theme_stylebox_override(&"pressed", m_act)
			_mastery_badge.add_theme_stylebox_override(&"hover", m_act_hov)
			_mastery_badge.add_theme_stylebox_override(&"hover_pressed", m_act_hov)
			_mastery_badge.add_theme_color_override(&"font_color", Color("#FFE89C"))
			_mastery_badge.add_theme_color_override(&"font_pressed_color", Color("#FFE89C"))
			_mastery_badge.add_theme_color_override(&"font_hover_color", Illustrated.BONE)
			_mastery_badge.add_theme_color_override(&"font_hover_pressed_color", Illustrated.BONE)
		elif mastery_rem_after > 0 and has_unlocked_clusters:
			var m_ready := Illustrated.box(Color("#2B1C12"), Color("#D9B25F"), 1, 0.0, 3)
			m_ready.content_margin_left = 10.0
			m_ready.content_margin_right = 10.0
			m_ready.content_margin_top = 4.0
			m_ready.content_margin_bottom = 4.0
			var m_ready_hov := Illustrated.box(Color("#382417"), Color("#F2CE74"), 1, 0.0, 3)
			m_ready_hov.content_margin_left = 10.0
			m_ready_hov.content_margin_right = 10.0
			m_ready_hov.content_margin_top = 4.0
			m_ready_hov.content_margin_bottom = 4.0
			_mastery_badge.add_theme_stylebox_override(&"normal", m_ready)
			_mastery_badge.add_theme_stylebox_override(&"pressed", m_ready_hov)
			_mastery_badge.add_theme_stylebox_override(&"hover", m_ready_hov)
			_mastery_badge.add_theme_stylebox_override(&"hover_pressed", m_ready_hov)
			_mastery_badge.add_theme_color_override(&"font_color", STAT_COLOUR)
			_mastery_badge.add_theme_color_override(&"font_pressed_color", STAT_COLOUR)
			_mastery_badge.add_theme_color_override(&"font_hover_color", Illustrated.BONE)
			_mastery_badge.add_theme_color_override(&"font_hover_pressed_color", Illustrated.BONE)
		else:
			var m_idle := Illustrated.box(Color("#241710"), Color(Illustrated.BRASS_DIM, 0.85), 1, 0.0, 3)
			m_idle.content_margin_left = 10.0
			m_idle.content_margin_right = 10.0
			m_idle.content_margin_top = 4.0
			m_idle.content_margin_bottom = 4.0
			var m_idle_hov := Illustrated.box(Color("#322016"), Illustrated.BRASS, 1, 0.0, 3)
			m_idle_hov.content_margin_left = 10.0
			m_idle_hov.content_margin_right = 10.0
			m_idle_hov.content_margin_top = 4.0
			m_idle_hov.content_margin_bottom = 4.0
			_mastery_badge.add_theme_stylebox_override(&"normal", m_idle)
			_mastery_badge.add_theme_stylebox_override(&"pressed", m_idle_hov)
			_mastery_badge.add_theme_stylebox_override(&"hover", m_idle_hov)
			_mastery_badge.add_theme_stylebox_override(&"hover_pressed", m_idle_hov)
			_mastery_badge.add_theme_color_override(&"font_color", STAT_COLOUR if mastery_rem_after > 0 else HINT_COLOUR)
			_mastery_badge.add_theme_color_override(&"font_pressed_color", Illustrated.BONE)
			_mastery_badge.add_theme_color_override(&"font_hover_color", Illustrated.BONE)
			_mastery_badge.add_theme_color_override(&"font_hover_pressed_color", Illustrated.BONE)
		_mastery_badge.accessibility_name = _t("ui.dao_do.mastery.badge_a11y", {
			"remaining": mastery_rem_after, "budget": mastery_budget,
		})
		if not _mastery_badge.pressed.is_connected(_on_mastery_badge_pressed):
			_mastery_badge.pressed.connect(_on_mastery_badge_pressed)
		TooltipLayer.set_tip(_mastery_badge, mastery_badge_tooltip_content)
		g_mast.add_child(_mastery_badge)

	add_spacer.call()

	# D1 Search group (Đạo Đồ & The Way tabs; folded via TextNorm.fold())
	if is_main or is_way:
		var g_find: HBoxContainer = group.call("search")
		g_find.add_child(_search)
		_count.theme_type_variation = &"WoodLabel"
		_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_count.visible = _count.text != ""
		g_find.add_child(_count)

	# D1 Plan group (Apply + Reset; operates on active tab's pending plan)
	var g_plan: HBoxContainer = group.call("plan")
	if is_main and mastery_cost > 0 and node_cost == 0:
		_apply.text = _t("ui.dao_do.mastery.apply_btn", {"count": mastery_cost})
	elif is_main and mastery_cost > 0 and node_cost > 0:
		_apply.text = _t("ui.dao_do.mastery.apply_both_btn", {"marks": node_cost, "masteries": mastery_cost})
	else:
		_apply.text = _t("ui.dao_do.apply", {"p0": cost})
	var why: String = ""
	if locked:
		why = _t("ui.window.locked_event_waits")
	elif is_main:
		if node_cost == 0 and mastery_cost == 0:
			why = _t("ui.dao_do.click_marks_to_plan_a_route_first")
		elif node_cost > pts:
			why = _t("ui.dao_do.the_plan_costs_you_have_rule_3_nothing_is_sp", {"p0": points_text(node_cost, _loc()), "p1": pts})
		elif mastery_cost > mastery_rem:
			why = _t("ui.dao_do.mastery.shortfall", {"staged": mastery_cost, "remaining": mastery_rem})
	elif cost == 0:
		if is_side:
			why = _t("ui.dao_do.select_a_side_tree_node_to_plan_a_rank_first")
		else:
			why = _t("ui.way.click_nodes_to_plan_first")
	elif cost > pts:
		why = _t("ui.dao_do.the_plan_costs_you_have_rule_3_nothing_is_sp", {"p0": points_text(cost, _loc()), "p1": pts})
	_apply.disabled = why != ""
	_apply.theme_type_variation = &"CommitButton"
	_apply.custom_minimum_size = Vector2(0, TOOLBAR_CONTROL_H)
	_apply.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_apply.accessibility_name = _apply.text + ((": " + why) if why != "" else "")
	TooltipLayer.set_tip(_apply, _apply_tooltip.bind(why, _active_tab))
	if not _apply.pressed.is_connected(_arm_apply):
		_apply.pressed.connect(_arm_apply)
	g_plan.add_child(_apply)
	_reset.text = _t("ui.dao_do.reset")
	_reset.disabled = (node_cost == 0 and mastery_cost == 0) if is_main else (cost == 0)
	_reset.custom_minimum_size = Vector2(0, TOOLBAR_CONTROL_H)
	_reset.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	TooltipLayer.set_tip(_reset, _t("ui.dao_do.clears_the_current_uncommitted_plan"))
	if not _reset.pressed.is_connected(reset_plan):
		_reset.pressed.connect(reset_plan)
	g_plan.add_child(_reset)

	# D1 View group (Đạo Đồ & The Way tabs)
	if is_main or is_way:
		add_spacer.call()
		var g_view: HBoxContainer = group.call("view")
		var view_btns: Array = []
		if is_main:
			view_btns = [
				["−", func(): _canvas.zoom_by(1.0 / 1.4), _t("ui.dao_do.zoom_out")],
				["+", func(): _canvas.zoom_by(1.4), _t("ui.dao_do.zoom_in")],
				[_t("ui.dao_do.whole_tree"), func(): _canvas.fit(), _t("ui.dao_do.fit_the_whole_ao_o_0")],
				[_t("ui.dao_do.my_marks"), func(): _canvas.centre_on_set(Array(view.get("open", [])), float(cfg.get("open_scale", 18.0))), _t("ui.dao_do.centre_on_your_open_marks_home")],
			]
		else:
			view_btns = [
				["−", func(): _way_graph_view.zoom_by(1.0 / 1.35), _t("ui.dao_do.zoom_out")],
				["+", func(): _way_graph_view.zoom_by(1.35), _t("ui.dao_do.zoom_in")],
				[_t("ui.way.whole_way"), func(): _way_graph_view.fit_graph(), _t("ui.way.fit_whole_way_tip")],
				[_t("ui.way.my_nodes"), func(): _way_graph_view.centre_on_open(), _t("ui.way.centre_open_way_tip")],
			]
		for zb in view_btns:
			var b := Button.new()
			b.text = str(zb[0])
			b.custom_minimum_size = Vector2(TOOLBAR_CONTROL_H, TOOLBAR_CONTROL_H) if str(zb[0]).length() <= 1 else Vector2(0, TOOLBAR_CONTROL_H)
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			b.pressed.connect(zb[1])
			TooltipLayer.set_tip(b, str(zb[2]))
			g_view.add_child(b)

	# Confirm in place / Leave / Tab-switch prompts
	if _armed == "apply":
		if is_way:
			var wn_cnt: int = _way_graph_view.plan_node_count()
			_confirm_row(_t("ui.way.confirm_apply_prompt", {"nodes": wn_cnt, "pts": points_text(cost, _loc())}),
				[[_t("ui.dao_do.confirm"), "ConfirmApply", _apply_plan], [_t("ui.dao_do.cancel"), "CancelApply", cancel_inline]], strip_col)
		elif is_main and mastery_cost > 0 and node_cost == 0:
			var m_unit: String = _t("ui.dao_do.mastery.unit_one") if mastery_cost == 1 else _t("ui.dao_do.mastery.unit_many")
			_confirm_row(_t("ui.dao_do.mastery.confirm_apply_prompt", {"count": mastery_cost, "unit": m_unit}),
				[[_t("ui.dao_do.confirm"), "ConfirmApply", _apply_plan], [_t("ui.dao_do.cancel"), "CancelApply", cancel_inline]], strip_col)
		elif is_main and mastery_cost > 0 and node_cost > 0:
			var m_unit2: String = _t("ui.dao_do.mastery.unit_one") if mastery_cost == 1 else _t("ui.dao_do.mastery.unit_many")
			_confirm_row(_t("ui.dao_do.mastery.confirm_apply_both_prompt", {"marks": node_cost, "pts": points_text(node_cost, _loc()), "masteries": mastery_cost, "unit": m_unit2}),
				[[_t("ui.dao_do.confirm"), "ConfirmApply", _apply_plan], [_t("ui.dao_do.cancel"), "CancelApply", cancel_inline]], strip_col)
		else:
			var noun: String = (_t("ui.dao_do.mark") if cost == 1 else _t("ui.dao_do.marks")) if is_main else (_t("ui.dao_do.rank") if cost == 1 else _t("ui.dao_do.ranks"))
			_confirm_row(_t("ui.dao_do.open_for_permanent_the_ao_o_is_never_refunde", {"p0": cost, "p1": noun, "p2": points_text(cost, _loc())}),
				[[_t("ui.dao_do.confirm"), "ConfirmApply", _apply_plan], [_t("ui.dao_do.cancel"), "CancelApply", cancel_inline]], strip_col)
	elif _armed == "leave":
		var total_pending: int = _plan.size() + _side_tree_view.plan().size() + _way_graph_view.plan_cost()
		var leave_msg: String = _t("ui.dao_do.mastery.leave_prompt", {"marks": total_pending, "masteries": _mastery_plan.size()}) if not _mastery_plan.is_empty() else _t("ui.dao_do.you_have_a_pending_plan_of_keep_it_for_next", {"p0": total_pending, "p1": _t("ui.dao_do.point_2") if total_pending == 1 else _t("ui.dao_do.points")})
		_confirm_row(leave_msg,
			[[_t("ui.dao_do.keep_the_plan"), "Leave_keep", _leave_choice.bind("keep")], [_t("ui.dao_do.discard"), "Leave_discard", _leave_choice.bind("discard")],
			[_t("ui.dao_do.cancel"), "Leave_stay", _leave_choice.bind("stay")]], strip_col)
	elif _armed.begins_with("switch_tab:"):
		var target_tab: String = _armed.substr("switch_tab:".length())
		var tab_pending: int = (node_cost + mastery_cost) if is_main else cost
		_confirm_row(_t("ui.dao_do.you_have_an_uncommitted_plan_of_on_this_tab", {"p0": tab_pending, "p1": _t("ui.dao_do.point_2") if tab_pending == 1 else _t("ui.dao_do.points")}),
			[[_t("ui.dao_do.keep"), "Switch_keep", _switch_tab_choice.bind(target_tab, "keep")],
			[_t("ui.dao_do.discard"), "Switch_discard", _switch_tab_choice.bind(target_tab, "discard")],
			[_t("ui.dao_do.cancel"), "Switch_cancel", _switch_tab_choice.bind(target_tab, "cancel")]], strip_col)

	# Start chooser row (no-start / 0 marks only, Đạo Đồ tab) with 9-point neighbourhood previews (`preview_9pt`)
	var starts: Array = Array(v.get("starts", []))
	if is_main and bool(v.get("can_change_start", false)) and starts.size() > 1:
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
		sl.text = _t("ui.dao_do.start_until_your_first_mark")
		sl.theme_type_variation = &"WoodLabel"
		sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sr.add_child(sl)
		for st in starts:
			var st_d: Dictionary = st as Dictionary
			var is_current: bool = bool(st_d.get("current", false))
			var key: String = str(st_d.key)
			var b3 := Button.new()
			b3.name = "Start_" + key
			b3.text = str(st_d.name) + (" ✓" if is_current else "")
			b3.disabled = is_current or locked
			b3.custom_minimum_size = Vector2(0, TOOLBAR_CONTROL_H)
			b3.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			if is_current:
				b3.set_meta(&"active_start", true)
				b3.accessibility_name = str(st_d.name) + ", " + _t("ui.dao_do.selected")
			if _armed == "start:" + key:
				b3.text = _t("ui.dao_do.confirm_start_at", {"p0": str(st_d.name)})
				b3.pressed.connect(_choose_start.bind(key))
			else:
				b3.pressed.connect(_arm.bind("start:" + key))
			TooltipLayer.set_tip(b3, _start_preview_tip(st_d))
			sr.add_child(b3)
	_wood_disabled()


func _apply_tooltip(_at: Vector2, why: String, tab_id: String) -> Dictionary:
	if why != "":
		return {"title": _t("ui.dao_do.apply_the_plan"), "summary": why}
	var lines: Array = []
	var sum_s: String = _t("ui.dao_do.opens_the_planned_marks_in_order_permanent_t")
	if tab_id == TAB_DAO_DO and plan_summary_reader.is_valid():
		lines = plan_summary_reader.call(_plan)
	elif tab_id == TAB_SIDE_TREES:
		lines = _side_tree_view.pending_plan_stat_lines()
		sum_s = _t("ui.dao_do.commits_the_planned_side_tree_ranks_from_the")
	elif tab_id == TAB_THE_WAY:
		lines = _way_graph_view.pending_plan_stat_lines()
		sum_s = _t("ui.way.apply_plan_tip", {"cost": _way_graph_view.node_cost()})
	return {
		"title": _t("ui.dao_do.apply_the_plan"),
		"summary": sum_s,
		"lines": lines,
	}


func _start_preview_tip(st: Dictionary) -> Dictionary:
	var prev: Dictionary = Dictionary(st.get("preview_9pt", {}))
	var land_s: String = area_label(str(st.get("land", "el:" + str(st.get("key", "")))), _loc())
	var lines: Array = []
	var notables: Array = Array(prev.get("notables", []))
	var keystones: Array = Array(prev.get("keystones", []))
	var fams: Array = Array(prev.get("stat_families", []))
	if int(prev.get("node_count", 0)) > 0:
		lines.append(_t("ui.dao_do.within_9_pts_marks_across_clusters", {"p0": int(prev.get("node_count", 0)), "p1": int(prev.get("clusters", 0))}))
	if not notables.is_empty():
		lines.append(_t("ui.dao_do.nearby_notables", {"p0": ", ".join(PackedStringArray(notables))}))
	if not keystones.is_empty():
		lines.append(_t("ui.dao_do.nearby_keystone", {"p0": ", ".join(PackedStringArray(keystones))}))
	if not fams.is_empty():
		lines.append(_t("ui.dao_do.stat_focus", {"p0": ", ".join(PackedStringArray(fams))}))
	return {
		"id": "start_preview_" + str(st.get("key", "")),
		"title": str(st.get("name", "")),
		"fact": land_s,
		"summary": str(prev.get("summary", _t("ui.dao_do.choose_your_starting_homeland_on_the_ao_o_pe"))),
		"lines": lines,
	}


# The bar sits on the full screen's dark wood, but the screen takes the parchment theme: its disabled buttons get the
# wood look (an opaque dim plaque with muted bone text), or their ink-on-parchment disabled text would vanish.
# The active Start / Tab option keeps a bright antique-brass accent border and full bone text so it reads as selected.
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
			btn.add_theme_color_override(&"font_disabled_color", Color(Illustrated.BONE, 0.72))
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
	if not has_uncommitted():
		return false
	_armed = "leave"
	_build_bar()
	return true


func _leave_choice(choice: String) -> void:
	_armed = ""
	if choice == "discard":
		reset_all_plans()
	_build_bar()
	leave_decided.emit(choice != "stay")


func _switch_tab_choice(target_tab: String, choice: String) -> void:
	_armed = ""
	if choice == "cancel":
		_build_bar()
		return
	if choice == "discard":
		reset_plan()
	switch_tab(target_tab, true)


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
	if _active_tab == TAB_SIDE_TREES:
		var tid: String = _side_tree_view.plan_tree_id()
		var allocs: Array = _side_tree_view.plan()
		_side_tree_view.reset_plan()
		_build_bar()
		if tid != "" and not allocs.is_empty():
			action_requested.emit("side_tree_apply", [tid, allocs])
		return
	if _active_tab == TAB_THE_WAY:
		var wid: String = _way_graph_view.plan_way_id()
		var nids: Array = _way_graph_view.plan()
		_way_graph_view.reset_plan()
		_build_bar()
		if wid != "" and not nids.is_empty():
			action_requested.emit("way_apply", [wid, nids])
		return
	var ids: Array = _plan.duplicate()
	var picks: Dictionary = _mastery_plan.duplicate()
	close_mastery_popover()
	_build_bar()
	if ids.is_empty() and not picks.is_empty():
		action_requested.emit("tree_mastery_apply", [picks])
	elif not ids.is_empty() and not picks.is_empty():
		action_requested.emit("tree_apply", [ids, picks])
	elif not ids.is_empty():
		action_requested.emit("tree_apply", [ids])


## A click: plan the route to an unplanned mark; on a planned mark, take it and the marks planned after it back out.
func _on_click(id: int) -> void:
	if is_mastery_popover_open():
		close_mastery_popover()
	_sel = id
	if id < 0 or locked:
		return
	var at: int = _plan.find(id)
	if at >= 0:
		_plan = _plan.slice(0, at)
		_prune_mastery_plan()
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
		show_reply([str(nd.get("reason", _t("ui.dao_do.that_mark_cannot_be_planned")))])
		return
	for n in Array(nd.get("route", [])):
		if not _plan.has(int(n)):
			_plan.append(int(n))
	_refresh_state()
	_build_bar()
	_card_id = -2
	_show_card(id, _canvas.screen_pos_of(id))


func _ensure_main_canvas_setup() -> void:
	if _canvas_initialized:
		return
	_canvas_initialized = true
	if tree != null:
		_canvas.setup(tree)
		_canvas.load_icons(str(cfg.get("icons", "res://assets/icons/dao_do/game/icons.json")))


func _refresh_state() -> void:
	if not _canvas_initialized:
		return
	_canvas.set_state(Array(view.get("open", [])), Array(view.get("frontier", [])), _plan)
	var unlocked: Array = _effective_unlocked_mastery_clusters()
	var committed: Dictionary = Dictionary(view.get("masteries", {}))
	var rem_after: int = maxi(0, int(view.get("mastery_remaining", 0)) - _mastery_plan.size())
	_canvas.set_mastery_state(unlocked, committed, _mastery_plan, rem_after)


func _effective_unlocked_mastery_clusters() -> Array:
	var seen: Dictionary = {}
	var out: Array = []
	for raw_cid in Array(view.get("unlocked_mastery_clusters", [])):
		var cid: int = int(raw_cid)
		if not seen.has(cid):
			seen[cid] = true
			out.append(cid)
	if tree != null:
		for raw_nid in _plan:
			var nd: Dictionary = tree.node(int(raw_nid))
			if str(nd.get("kind", "")) == "notable" and nd.has("cluster") and nd["cluster"] != null:
				var pcid: int = int(nd["cluster"])
				if not seen.has(pcid) and DaoDoMastery.cluster_group(tree, pcid) != "":
					seen[pcid] = true
					out.append(pcid)
	return out


func _prune_mastery_plan() -> void:
	if _mastery_plan.is_empty():
		return
	var committed: Dictionary = Dictionary(view.get("masteries", {}))
	var committed_mids: Dictionary = {}
	for ck in committed:
		var mv: String = str(committed[ck]).strip_edges()
		if mv != "":
			committed_mids[mv] = true
	var unlocked_set: Dictionary = {}
	for ucid in _effective_unlocked_mastery_clusters():
		unlocked_set[str(int(ucid))] = true
	var allow_realloc: bool = bool(view.get("mastery_allow_reallocate", false))
	var drop_keys: Array = []
	for pk in _mastery_plan:
		var pks: String = str(pk)
		var pmid: String = str(_mastery_plan[pk]).strip_edges()
		if pmid == "":
			drop_keys.append(pk)
		elif committed.has(pks) and (not allow_realloc or str(committed[pks]) == pmid):
			drop_keys.append(pk)
		elif committed_mids.has(pmid) and str(committed.get(pks, "")) != pmid:
			drop_keys.append(pk)
		elif not unlocked_set.is_empty() and not unlocked_set.has(pks):
			drop_keys.append(pk)
	for dk in drop_keys:
		_mastery_plan.erase(dk)


func _on_hover(id: int, at: Vector2) -> void:
	if id < 0:
		if _hover_mastery_cid < 0:
			_hide_card()
		return
	_hover_mastery_cid = -1
	if is_mastery_popover_open():
		return
	_close_transient_hover_tips()
	_show_card(id, at)


func _on_mastery_hover(cluster_id: int, at: Vector2) -> void:
	if is_mastery_popover_open():
		return
	if cluster_id < 0:
		if _hover_mastery_cid >= 0:
			_hover_mastery_cid = -1
			_hide_card()
		return
	_hover_mastery_cid = cluster_id
	_close_transient_hover_tips()
	_show_mastery_card(cluster_id, at)


func _on_mastery_sigil_clicked(cluster_id: int) -> void:
	if _mastery_mode or cluster_id < 0 or _active_tab != TAB_DAO_DO:
		return
	_close_transient_hover_tips()
	var at: Vector2 = _mastery_popover_anchor(cluster_id)
	open_mastery_popover(cluster_id, at)


func _on_mastery_cluster_clicked(cluster_id: int, at: Vector2) -> void:
	if _active_tab != TAB_DAO_DO:
		return
	if cluster_id < 0:
		close_mastery_popover()
		return
	_close_transient_hover_tips()
	open_mastery_popover(cluster_id, at)


func _mastery_popover_anchor(cluster_id: int) -> Vector2:
	return _canvas.mastery_sigil_screen_pos(cluster_id) if _canvas.show_mastery_sigils else _canvas.cluster_screen_anchor(cluster_id)


## Opens the Cluster Mastery Picker popover for [param cluster_id] beside [param at] (canvas coords).
## Returns true when opened for a valid unlocked or committed cluster; for locked clusters shows an
## inline D3 info card and returns false.
func open_mastery_popover(cluster_id: int, at: Vector2 = Vector2.INF) -> bool:
	if not mastery_reader.is_valid() or cluster_id < 0:
		return false
	var dto: Dictionary = mastery_reader.call(cluster_id, _plan, _mastery_plan)
	if dto.is_empty() or not bool(dto.get("valid", false)):
		return false
	var pos_at: Vector2 = at if at != Vector2.INF else _mastery_popover_anchor(cluster_id)
	var unlocked: bool = bool(dto.get("unlocked", false))
	var chosen: String = str(dto.get("chosen_mastery_id", ""))
	if not unlocked and chosen == "":
		if is_mastery_popover_open():
			close_mastery_popover()
			_canvas.select_mastery(cluster_id)
		_show_mastery_card(cluster_id, pos_at)
		return false
	_hide_card()
	_hover_mastery_cid = -1
	_mastery_open_cid = cluster_id
	_canvas.select_mastery(cluster_id)
	_build_mastery_popover(dto, pos_at)
	return true


## Dismisses the Cluster Mastery Picker popover. Returns true if it was open.
func close_mastery_popover() -> bool:
	var was_open: bool = _mastery_popover.visible or _mastery_open_cid >= 0
	_mastery_popover.visible = false
	_mastery_open_cid = -1
	_canvas.select_mastery(-1)
	return was_open


## Stages [param mastery_id] for [param cluster_id] in the pending Mastery plan (or clears when empty / already staged).
## Returns true when the staged plan changed.
func stage_mastery(cluster_id: int, mastery_id: String) -> bool:
	if locked or cluster_id < 0 or not mastery_reader.is_valid():
		return false
	var ckey: String = str(cluster_id)
	var mid: String = mastery_id.strip_edges()
	if mid == "" or str(_mastery_plan.get(ckey, "")) == mid:
		return unstage_mastery(cluster_id)
	var dto: Dictionary = mastery_reader.call(cluster_id, _plan, _mastery_plan)
	if dto.is_empty() or not bool(dto.get("valid", false)):
		return false
	var opt_ok: bool = false
	var refuse_msg: String = ""
	for raw_opt in Array(dto.get("options", [])):
		if not (raw_opt is Dictionary):
			continue
		var od: Dictionary = raw_opt as Dictionary
		if str(od.get("id", "")) == mid:
			if bool(od.get("selectable", false)) and not bool(od.get("taken_elsewhere", false)) and not bool(od.get("committed", false)):
				opt_ok = true
			else:
				refuse_msg = str(od.get("disable_reason", ""))
			break
	if not opt_ok:
		if refuse_msg != "":
			show_reply([refuse_msg])
		return false
	_mastery_plan[ckey] = mid
	_card_id = -2
	_refresh_state()
	_build_bar()
	if is_mastery_popover_open():
		_refresh_open_mastery_popover()
	return true


## Removes any staged Cluster Mastery pick for [param cluster_id]. Returns true if removed.
func unstage_mastery(cluster_id: int) -> bool:
	var ckey: String = str(cluster_id)
	if not _mastery_plan.has(ckey):
		return false
	_mastery_plan.erase(ckey)
	_card_id = -2
	_refresh_state()
	_build_bar()
	if is_mastery_popover_open():
		_refresh_open_mastery_popover()
	return true


func _refresh_open_mastery_popover() -> void:
	if _mastery_open_cid < 0 or not mastery_reader.is_valid():
		close_mastery_popover()
		return
	var dto: Dictionary = mastery_reader.call(_mastery_open_cid, _plan, _mastery_plan)
	if dto.is_empty() or not bool(dto.get("valid", false)):
		close_mastery_popover()
		return
	var pos_at: Vector2 = _mastery_popover_anchor(_mastery_open_cid)
	_build_mastery_popover(dto, pos_at)


## Builds the rich TooltipLayer content dictionary for the D1 Cluster Mastery badge.
func mastery_badge_tooltip_content(_at: Vector2 = Vector2.INF) -> Dictionary:
	var v: Dictionary = view
	var budget: int = int(v.get("mastery_budget", 0))
	var spent: int = int(v.get("mastery_spent", 0))
	var rem: int = int(v.get("mastery_remaining", 0))
	var staged: int = _mastery_plan.size()
	var rem_after: int = maxi(0, rem - staged)
	var fact_s: String = _t("ui.dao_do.mastery.tip_fact_staged", {
		"remaining": rem_after, "staged": staged, "spent": spent, "budget": budget,
	}) if staged > 0 else _t("ui.dao_do.mastery.tip_fact", {
		"remaining": rem, "spent": spent, "budget": budget,
	})
	var lines: Array = []
	lines.append(_t("ui.dao_do.mastery.mode_hint"))
	var curve_arr: Array = Array(v.get("mastery_budget_by_realm", [0, 1, 2, 4, 8]))
	var curve_parts: PackedStringArray = []
	for cv in curve_arr:
		curve_parts.append(str(int(cv)))
	lines.append(_t("ui.dao_do.mastery.tip_curve", {"curve": " / ".join(curve_parts)}))
	var active_entries: Array = []
	for raw_mc in Array(v.get("mastery_clusters", [])):
		if not (raw_mc is Dictionary):
			continue
		var mc: Dictionary = raw_mc as Dictionary
		if str(mc.get("mastery_id", "")) != "":
			active_entries.append("  ◆ %s: %s" % [str(mc.get("group_name", "")), str(mc.get("mastery_name", mc.get("mastery_id", "")))])
	if active_entries.is_empty() and staged == 0:
		lines.append(_t("ui.dao_do.mastery.tip_none"))
	else:
		if not active_entries.is_empty():
			lines.append(_t("ui.dao_do.mastery.tip_active_hdr", {"count": active_entries.size()}))
			for ae in active_entries.slice(0, 8):
				lines.append(ae)
		if staged > 0:
			lines.append(_t("ui.dao_do.mastery.tip_staged_hdr", {"count": staged}))
			for pk in _mastery_plan:
				var pmid: String = str(_mastery_plan[pk])
				var p_label: String = pmid
				if mastery_reader.is_valid() and str(pk).is_valid_int():
					var pdto: Dictionary = mastery_reader.call(str(pk).to_int(), _plan, _mastery_plan)
					for ro in Array(pdto.get("options", [])):
						if ro is Dictionary and str((ro as Dictionary).get("id", "")) == pmid:
							p_label = "%s: %s" % [str(pdto.get("group_name", "")), str((ro as Dictionary).get("name", pmid))]
							break
				lines.append("  ◈ " + p_label)
	return {
		"id": "dao_do_mastery_summary",
		"title": _t("ui.dao_do.mastery.tip_title"),
		"fact": fact_s,
		"summary": _t("ui.dao_do.mastery.tip_summary"),
		"lines": lines,
	}


func _show_mastery_card(cluster_id: int, at: Vector2) -> void:
	if not mastery_reader.is_valid():
		return
	var dto: Dictionary = mastery_reader.call(cluster_id, _plan, _mastery_plan)
	if dto.is_empty() or not bool(dto.get("valid", false)):
		_hide_card()
		return
	_card_id = -10000 - cluster_id
	for c in _card_box.get_children():
		_card_box.remove_child(c)
		c.queue_free()
	var gname: String = str(dto.get("group_name", ""))
	var chosen: String = str(dto.get("chosen_mastery_id", ""))
	var planned: String = str(dto.get("planned_mastery_id", ""))
	var unlocked: bool = bool(dto.get("unlocked", false))
	var rem_after: int = int(dto.get("remaining_after_plan", 0))
	_card_label("◆ " + gname, CLASS_COLOURS["notable"], 19)
	_card_label(_t("ui.dao_do.mastery.card_subtitle"), AFFINITY_COLOUR, 15)
	_card_box.add_child(HSeparator.new())
	var spoken: PackedStringArray = [gname]
	var show_opt_id: String = chosen if chosen != "" else planned
	if show_opt_id != "":
		for raw_opt in Array(dto.get("options", [])):
			if raw_opt is Dictionary and str((raw_opt as Dictionary).get("id", "")) == show_opt_id:
				var od: Dictionary = raw_opt as Dictionary
				var oname: String = str(od.get("name", show_opt_id))
				_card_label(("◆ " if chosen != "" else "◈ ") + oname, STAT_COLOUR, 16)
				spoken.append(oname)
				var osum: String = str(od.get("summary", ""))
				if osum != "":
					_card_label(osum, STAT_COLOUR, 15)
				else:
					for ml in Array(od.get("mod_lines", [])):
						_card_label(str(ml), STAT_COLOUR, 15)
				break
		_card_box.add_child(HSeparator.new())
		var hint_s: String = _t("ui.dao_do.mastery.card_active_hint") if chosen != "" else _t("ui.dao_do.mastery.card_staged_hint")
		_card_label(hint_s, HINT_COLOUR, 15)
		spoken.append(hint_s)
	elif unlocked:
		if rem_after > 0:
			var ch_key: String = "ui.dao_do.mastery.card_click_cluster" if _mastery_mode else "ui.dao_do.mastery.card_click_choose"
			var ch_s: String = _t(ch_key, {"remaining": rem_after})
			_card_label(ch_s, HINT_COLOUR, 15)
			spoken.append(ch_s)
		else:
			var np_s: String = _t("ui.dao_do.mastery.card_no_points")
			_card_label(np_s, WARN_COLOUR, 15)
			spoken.append(np_s)
	else:
		var opts: Array = Array(dto.get("options", []))
		var shown_opts: int = 0
		for raw_opt in opts:
			if raw_opt is Dictionary:
				var oname: String = str((raw_opt as Dictionary).get("name", ""))
				if oname != "":
					_card_label("  ◇ " + oname, NOTE_COLOUR, 14)
					spoken.append(oname)
					shown_opts += 1
		if shown_opts > 0:
			_card_box.add_child(HSeparator.new())
		var lk_s: String = _t("ui.dao_do.mastery.card_locked", {"group": gname})
		_card_label(lk_s, HINT_COLOUR, 15)
		spoken.append(lk_s)
	_card.accessibility_name = ". ".join(spoken)
	_card.reset_size()
	_card.visible = true
	_position_floating_panel(_card, at, Vector2(22, 18))


func _build_mastery_popover(dto: Dictionary, at: Vector2) -> void:
	for c in _mastery_box.get_children():
		_mastery_box.remove_child(c)
		c.queue_free()
	var cid: int = int(dto.get("cluster_id", -1))
	var gid: String = str(dto.get("group_id", ""))
	var gname: String = str(dto.get("group_name", gid))
	var accent: Color = _canvas.mastery_accent_colour(gid, str(dto.get("accent", "#E9C46A")))
	var budget: int = int(dto.get("budget", 0))
	var rem_after: int = int(dto.get("remaining_after_plan", 0))
	var unlocked_committed: bool = bool(dto.get("unlocked_committed", false))
	var chosen_id: String = str(dto.get("chosen_mastery_id", ""))
	var planned_id: String = str(dto.get("planned_mastery_id", ""))
	var allow_realloc: bool = bool(dto.get("allow_reallocate", false))

	# Header row: accent bar + title/points + close button
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bar := ColorRect.new()
	bar.color = accent
	bar.custom_minimum_size = Vector2(4, 34)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr.add_child(bar)
	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 2)
	var title_lbl := Label.new()
	title_lbl.name = "MasteryGroupTitle"
	title_lbl.text = "◆ " + gname
	title_lbl.add_theme_color_override("font_color", CLASS_COLOURS["notable"])
	title_lbl.add_theme_font_size_override("font_size", 18)
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_col.add_child(title_lbl)
	var sub_lbl := Label.new()
	sub_lbl.name = "MasteryPointsSub"
	sub_lbl.text = _t("ui.dao_do.mastery.popover_points", {"remaining": rem_after, "budget": budget})
	sub_lbl.add_theme_color_override("font_color", AFFINITY_COLOUR if rem_after > 0 else HINT_COLOUR)
	sub_lbl.add_theme_font_size_override("font_size", 14)
	title_col.add_child(sub_lbl)
	hdr.add_child(title_col)
	var close_btn := Button.new()
	close_btn.name = "MasteryCloseBtn"
	close_btn.text = "✗"
	close_btn.custom_minimum_size = Vector2(32, 32)
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_btn.accessibility_name = _t("ui.dao_do.mastery.close_tip")
	TooltipLayer.set_tip(close_btn, _t("ui.dao_do.mastery.close_tip"))
	close_btn.pressed.connect(close_mastery_popover)
	hdr.add_child(close_btn)
	_mastery_box.add_child(hdr)

	if not unlocked_committed and chosen_id == "":
		var pend_lbl := Label.new()
		pend_lbl.text = "▸ " + _t("ui.dao_do.mastery.popover_pending_unlock")
		pend_lbl.add_theme_color_override("font_color", HINT_COLOUR)
		pend_lbl.add_theme_font_size_override("font_size", 13)
		pend_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_mastery_box.add_child(pend_lbl)
	elif chosen_id != "" and not allow_realloc:
		var comm_lbl := Label.new()
		comm_lbl.text = "◆ " + _t("ui.dao_do.mastery.popover_committed_note")
		comm_lbl.add_theme_color_override("font_color", STAT_COLOUR)
		comm_lbl.add_theme_font_size_override("font_size", 13)
		comm_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_mastery_box.add_child(comm_lbl)

	_mastery_box.add_child(HSeparator.new())

	# Five Mastery option rows
	var first_action_btn: Button = null
	for raw_opt in Array(dto.get("options", [])):
		if not (raw_opt is Dictionary):
			continue
		var od: Dictionary = raw_opt as Dictionary
		var opt_id: String = str(od.get("id", ""))
		var opt_name: String = str(od.get("name", opt_id))
		var opt_sum: String = str(od.get("summary", ""))
		var mod_lines: Array = Array(od.get("mod_lines", []))
		var amp_pct: float = float(od.get("cluster_amp_pct", 0.0))
		var is_committed: bool = bool(od.get("committed", false))
		var is_planned: bool = bool(od.get("planned", false))
		var is_taken_other: bool = bool(od.get("taken_elsewhere", false))
		var is_selectable: bool = bool(od.get("selectable", false)) and not locked
		var disable_reason: String = str(od.get("disable_reason", ""))

		var row_panel := PanelContainer.new()
		row_panel.name = "MasteryOpt_" + opt_id
		row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_panel.custom_minimum_size = Vector2(390, 42)
		var rsb := StyleBoxFlat.new()
		rsb.set_corner_radius_all(3)
		rsb.set_content_margin_all(7)
		if is_committed:
			rsb.bg_color = Color("#2C1E12")
			rsb.border_color = Color("#F3CE74")
			rsb.set_border_width_all(2)
		elif is_planned:
			rsb.bg_color = Color("#162534")
			rsb.border_color = Color("#9FD3FF")
			rsb.set_border_width_all(2)
		elif is_taken_other or not is_selectable:
			rsb.bg_color = Color("#160F0C")
			rsb.border_color = Color(Illustrated.BRASS_DIM, 0.45)
			rsb.set_border_width_all(1)
		else:
			rsb.bg_color = Color("#22150E")
			rsb.border_color = Color(Illustrated.BRASS_DIM, 0.78)
			rsb.set_border_width_all(1)
		row_panel.add_theme_stylebox_override(&"panel", rsb)

		var row_col := VBoxContainer.new()
		row_col.add_theme_constant_override("separation", 2)
		row_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_panel.add_child(row_col)

		var top_h := HBoxContainer.new()
		top_h.add_theme_constant_override("separation", 8)
		top_h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var prefix: String = "◆ " if is_committed else ("◈ " if is_planned else ("✗ " if (is_taken_other or not is_selectable) else "◇ "))
		var name_lbl := Label.new()
		name_lbl.text = prefix + opt_name
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_lbl.add_theme_font_size_override("font_size", 15)
		name_lbl.add_theme_color_override("font_color",
			CLASS_COLOURS["notable"] if is_committed else (
				Color("#BFE3FF") if is_planned else (
					NOTE_COLOUR if (is_taken_other or not is_selectable) else Illustrated.BONE
				)
			)
		)
		top_h.add_child(name_lbl)

		var btn := Button.new()
		btn.name = "MasteryOptBtn_" + opt_id
		btn.custom_minimum_size = Vector2(88, 32)
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if is_committed:
			btn.text = _t("ui.dao_do.mastery.status_active")
			btn.disabled = true
			btn.set_meta(&"active_start", true)
		elif is_planned:
			btn.text = _t("ui.dao_do.mastery.status_staged")
			btn.disabled = locked
			btn.pressed.connect(unstage_mastery.bind(cid))
		elif is_taken_other:
			btn.text = _t("ui.dao_do.mastery.status_taken")
			btn.disabled = true
		elif not is_selectable:
			btn.text = _t("ui.dao_do.mastery.status_unavailable")
			btn.disabled = true
		else:
			btn.text = _t("ui.dao_do.mastery.action_select")
			btn.disabled = false
			btn.pressed.connect(stage_mastery.bind(cid, opt_id))
			if first_action_btn == null:
				first_action_btn = btn
		top_h.add_child(btn)
		row_col.add_child(top_h)

		if opt_sum != "":
			var sum_lbl := Label.new()
			sum_lbl.text = opt_sum
			sum_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			sum_lbl.add_theme_font_size_override("font_size", 13)
			sum_lbl.add_theme_color_override("font_color", STAT_COLOUR if (is_selectable or is_committed or is_planned) else NOTE_COLOUR)
			row_col.add_child(sum_lbl)
		else:
			var detail_parts: PackedStringArray = []
			if amp_pct > 0.0:
				detail_parts.append(_t("ui.dao_do.mastery.cluster_amp_line", {"pct": ("%.0f" % amp_pct)}))
			for ml in mod_lines:
				detail_parts.append(str(ml))
			if not detail_parts.is_empty():
				var mod_lbl := Label.new()
				mod_lbl.text = " · ".join(detail_parts)
				mod_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				mod_lbl.add_theme_font_size_override("font_size", 13)
				mod_lbl.add_theme_color_override("font_color", STAT_COLOUR if (is_selectable or is_committed or is_planned) else Color(STAT_COLOUR, 0.72))
				row_col.add_child(mod_lbl)

		if not is_committed and not is_planned and (is_taken_other or not is_selectable):
			var reason_txt: String = disable_reason
			if reason_txt == "" and is_taken_other:
				reason_txt = _t("ui.dao_do.mastery.taken_elsewhere")
			if reason_txt != "":
				var dis_lbl := Label.new()
				dis_lbl.name = "MasteryOptReason_" + opt_id
				dis_lbl.text = "✗ " + reason_txt
				dis_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				dis_lbl.add_theme_font_size_override("font_size", 13)
				dis_lbl.add_theme_color_override("font_color", WARN_COLOUR)
				row_col.add_child(dis_lbl)

		_mastery_box.add_child(row_panel)

	_mastery_box.add_child(HSeparator.new())

	# Footer: Clear Planned / Apply Mastery / Cancel
	var ftr := HBoxContainer.new()
	ftr.add_theme_constant_override("separation", 8)
	ftr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var clear_btn := Button.new()
	clear_btn.name = "MasteryClearBtn"
	clear_btn.text = _t("ui.dao_do.mastery.action_clear")
	clear_btn.custom_minimum_size = Vector2(0, TOOLBAR_CONTROL_H)
	clear_btn.disabled = planned_id == "" or locked
	clear_btn.pressed.connect(unstage_mastery.bind(cid))
	ftr.add_child(clear_btn)

	var fsp := Control.new()
	fsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ftr.add_child(fsp)

	var apply_btn := Button.new()
	apply_btn.name = "MasteryApplyBtn"
	apply_btn.text = _t("ui.dao_do.mastery.action_apply")
	apply_btn.theme_type_variation = &"CommitButton"
	apply_btn.custom_minimum_size = Vector2(0, TOOLBAR_CONTROL_H)
	var can_apply_now: bool = not _mastery_plan.is_empty() and not locked \
		and _mastery_plan.size() <= int(view.get("mastery_remaining", 0)) \
		and _plan.size() <= int(view.get("points", 0))
	apply_btn.disabled = not can_apply_now
	if not _plan.is_empty():
		TooltipLayer.set_tip(apply_btn, _t("ui.dao_do.mastery.apply_needs_route_tip"))
	apply_btn.pressed.connect(func():
		close_mastery_popover()
		_arm_apply()
	)
	ftr.add_child(apply_btn)

	var cancel_btn := Button.new()
	cancel_btn.name = "MasteryCancelBtn"
	cancel_btn.text = _t("ui.dao_do.mastery.action_cancel")
	cancel_btn.custom_minimum_size = Vector2(0, TOOLBAR_CONTROL_H)
	cancel_btn.pressed.connect(close_mastery_popover)
	ftr.add_child(cancel_btn)
	_mastery_box.add_child(ftr)

	_style_wood_buttons(_mastery_popover)
	_mastery_popover.accessibility_name = _t("ui.dao_do.mastery.popover_a11y", {"group": gname})
	var area: Vector2 = _canvas.size
	if area.x < 480.0:
		area = Vector2(1280.0, 640.0)
	var pop_w: float = clampf(448.0, 380.0, area.x - 24.0)
	var max_h: float = clampf(area.y - 24.0, 320.0, 720.0)
	_mastery_popover.custom_minimum_size = Vector2(pop_w, 0.0)
	_mastery_popover.reset_size()
	var content_h: float = _mastery_box.get_combined_minimum_size().y + 28.0
	var pop_h: float = minf(max_h, maxf(240.0, content_h))
	_mastery_popover.size = Vector2(pop_w, pop_h)
	_mastery_popover.visible = true
	_position_floating_panel(_mastery_popover, at, Vector2(24, -48), Vector2(pop_w, pop_h))
	if first_action_btn != null:
		focus_later(first_action_btn)
	else:
		focus_later(cancel_btn)


func _style_wood_buttons(root_ctl: Control) -> void:
	for b in root_ctl.find_children("*", "Button", true, false):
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
			btn.add_theme_color_override(&"font_disabled_color", Color(Illustrated.BONE, 0.72))
			btn.add_theme_stylebox_override(&"disabled", Illustrated.box(Color("#241810"), Illustrated.BRASS_DIM, 1, 6.0, 3))


func _position_floating_panel(panel: Control, at: Vector2, offset: Vector2, size_override: Vector2 = Vector2.ZERO) -> void:
	var area: Vector2 = _canvas.size
	if area.x <= 0.0 or area.y <= 0.0:
		area = Vector2(1280.0, 640.0)
	var cs: Vector2 = size_override if size_override != Vector2.ZERO else panel.get_combined_minimum_size()
	var pos: Vector2 = at + offset
	if pos.x + cs.x > area.x - 8.0:
		pos.x = at.x - cs.x - absf(offset.x)
	if pos.y + cs.y > area.y - 8.0:
		pos.y = maxf(8.0, area.y - cs.y - 8.0)
	pos = pos.max(Vector2(8.0, 8.0))
	if _minimap.visible:
		var mrect: Rect2 = _minimap.get_rect().grow(8.0)
		var crect := Rect2(pos, cs)
		if crect.intersects(mrect):
			var left_x: float = mrect.position.x - cs.x - 10.0
			var above_y: float = mrect.position.y - cs.y - 10.0
			if above_y >= 8.0:
				pos.y = above_y
			elif left_x >= 8.0:
				pos.x = left_x
	panel.position = pos.max(Vector2(8.0, 8.0))


func _hide_card() -> void:
	_card.visible = false
	_card_id = -2
	_canvas.set_route([])


## The PoE-style D3 Node card for node [param id] beside [param at] (canvas coordinates):
## full-size icon, name in class colour, class & land, scaled stats (>= 4.5:1 contrast), capability/Effect
## & suppression/rival warnings, aggregated route net stat gains, and cost/status line. Avoids overlapping Minimap.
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
			title = {"small": _t("ui.dao_do.small_mark_ao_van"), "road": _t("ui.dao_do.road"), "notable": _t("ui.dao_do.notable"), "keystone": _t("ui.dao_do.keystone")}.get(k, _t("ui.dao_do.mark_2"))
		_card_label(title, CLASS_COLOURS.get(k, Color("#E8D9B5")), 20 if k in ["notable", "keystone", "start"] else 17)
		var area_s: String = "%s · %s" % [_t_dyn(k).capitalize(), _area_words(str(nd.get("area", "")))]
		_card_label(area_s, AFFINITY_COLOUR, 16)
		_card_box.add_child(HSeparator.new())
		var spoken: PackedStringArray = [title, area_s]
		for st in Array(nd.get("stats", [])):
			_card_label(str(st), STAT_COLOUR, 16)
			spoken.append(str(st))
		if Array(nd.get("stats", [])).is_empty() and int(nd.get("cap", 0)) == 0 and str(nd.get("effect", "")) == "":
			_card_label(_t("ui.dao_do.no_stats"), NOTE_COLOUR, 16)
		if not is_equal_approx(float(nd.get("scale", 1.0)), 1.0):
			_card_label(_t("ui.dao_do.from_your_root_s_purity_in_this_land", {"p0": ("%.2f" % (float(nd.scale)))}), AFFINITY_COLOUR, 16)
		if int(nd.get("cap", 0)) > 0:
			var cap_line: String = _t("ui.dao_do.capability", {"p0": str(nd.cap_name)})
			_card_label(cap_line, AFFINITY_COLOUR, 16)
			spoken.append(cap_line)
			if str(nd.get("cap_desc", "")) != "":
				_card_label(str(nd.cap_desc), NOTE_COLOUR, 16)
			if bool(nd.get("cap_suppressed", false)) and str(nd.get("cap_reason", "")) != "":
				_card_label(_t("ui.dao_do.suppressed_2", {"p0": str(nd.get("cap_reason", ""))}), WARN_COLOUR, 16)
				spoken.append(str(nd.get("cap_reason", "")))
		if str(nd.get("effect", "")) != "":
			_card_label("%s: %s" % [_t("ui.dao_do.keystone") if k == "keystone" else _t("ui.dao_do.effect"), str(nd.effect)], Color("#E8A878"), 16)
			spoken.append(str(nd.effect))
			if str(nd.get("effect_rule", "")) != "":
				_card_label(str(nd.effect_rule), NOTE_COLOUR, 16)
		if str(nd.get("closes", "")) != "":
			_card_label(_t("ui.dao_do.price", {"p0": str(nd.closes)}), WARN_COLOUR, 16)
		# Aggregated route net stat summary (`dao-do-view.md`, `dao-do.md:925`)
		var route_net: Array = Array(nd.get("route_net_stats", []))
		if not bool(nd.get("open", false)) and not bool(nd.get("planned", false)) and bool(nd.get("ok", false)) and not route_net.is_empty():
			_card_box.add_child(HSeparator.new())
			_card_label(_t("ui.dao_do.route_gain", {"p0": points_text(int(nd.get("cost", 0)), _loc())}), HINT_COLOUR, 16)
			for rn in route_net.slice(0, 5):
				_card_label("  " + str(rn), STAT_COLOUR, 15)
		_card_box.add_child(HSeparator.new())
		var status_s: String = ""
		if bool(nd.get("open", false)):
			status_s = _t("ui.dao_do.allocated")
			_card_label(status_s, STAT_COLOUR, 16)
		elif bool(nd.get("planned", false)):
			status_s = _t("ui.dao_do.in_the_plan_click_to_take_it_out")
			_card_label(status_s, HINT_COLOUR, 16)
		elif not bool(nd.get("ok", false)):
			status_s = "✗ " + str(nd.get("reason", ""))
			_card_label(status_s, WARN_COLOUR, 16)
		else:
			status_s = _t("ui.dao_do.click_to_plan", {"p0": points_text(int(nd.cost), _loc())})+ ((" " + _t("ui.dao_do.after_the_plan")) if not _plan.is_empty() else "")
			_card_label(status_s, HINT_COLOUR, 16)
			var gains: Dictionary = nd.get("gains", {})
			var now_p: Dictionary = nd.get("purity_now", {})
			for e in gains:
				_card_label("  %s %s → %s" % [str(e), LinhCan.fmt(float(now_p.get(e, 0.0))), LinhCan.fmt(float(now_p.get(e, 0.0)) + float(gains[e]))], AFFINITY_COLOUR, 16)
		spoken.append(status_s)
		if mastery_reader.is_valid():
			var mcid: int = _canvas.node_cluster_id(id)
			if mcid >= 0:
				var mdto: Dictionary = mastery_reader.call(mcid, _plan, _mastery_plan)
				if not mdto.is_empty() and bool(mdto.get("valid", false)):
					var m_chosen: String = str(mdto.get("chosen_mastery_id", ""))
					var m_planned: String = str(mdto.get("planned_mastery_id", ""))
					var m_opt_id: String = m_chosen if m_chosen != "" else m_planned
					if m_opt_id != "":
						_card_box.add_child(HSeparator.new())
						var m_name: String = m_opt_id
						var m_sum: String = ""
						for ro in Array(mdto.get("options", [])):
							if ro is Dictionary and str((ro as Dictionary).get("id", "")) == m_opt_id:
								var od: Dictionary = ro as Dictionary
								m_name = str(od.get("name", m_opt_id))
								m_sum = str(od.get("summary", ""))
								if m_sum == "":
									var mls: Array = Array(od.get("mod_lines", []))
									if not mls.is_empty():
										m_sum = str(mls[0])
								break
						var m_hdr: String = _t("ui.dao_do.mastery.node_card_active", {"name": m_name}) if m_chosen != "" else _t("ui.dao_do.mastery.node_card_staged", {"name": m_name})
						var m_col: Color = STAT_COLOUR if m_chosen != "" else Color("#9FD3FF")
						_card_label(m_hdr, m_col, 15)
						spoken.append(m_hdr)
						if m_sum != "":
							_card_label(m_sum, m_col if m_chosen != "" else Color("#BFE3FF"), 14)
							spoken.append(m_sum)
					elif bool(mdto.get("unlocked", false)) and int(mdto.get("remaining_after_plan", 0)) > 0:
						var avail_s: String = _t("ui.dao_do.mastery.node_card_available", {"remaining": int(mdto.get("remaining_after_plan", 0))})
						_card_label(avail_s, HINT_COLOUR, 14)
						spoken.append(avail_s)
		_card.accessibility_name = ". ".join(spoken)
		_card.reset_size()
	_card.visible = true
	var area: Vector2 = _canvas.size
	var cs: Vector2 = _card.get_combined_minimum_size()
	var pos: Vector2 = at + Vector2(22, 18)
	if pos.x + cs.x > area.x - 8.0:
		pos.x = at.x - cs.x - 22.0
	if pos.y + cs.y > area.y - 8.0:
		pos.y = maxf(8.0, area.y - cs.y - 8.0)
	pos = pos.max(Vector2(8.0, 8.0))
	# Prevent overlap with DaoDoMinimap in the bottom-right corner (critical on compact 1280x720)
	if _minimap.visible:
		var mrect: Rect2 = _minimap.get_rect().grow(8.0)
		var crect := Rect2(pos, cs)
		if crect.intersects(mrect):
			var left_x: float = mrect.position.x - cs.x - 10.0
			var above_y: float = mrect.position.y - cs.y - 10.0
			if above_y >= 8.0:
				pos.y = above_y
			elif left_x >= 8.0:
				pos.x = left_x
	_card.position = pos.max(Vector2(8.0, 8.0))


func _card_label(text: String, col: Color, px: int) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(280, 0)
	l.add_theme_color_override("font_color", col)
	l.add_theme_font_size_override("font_size", px)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_box.add_child(l)


## Formats a point count with proper singular/plural wording via [method Loc.tn].
static func points_text(n: int, loc_override: Loc = null) -> String:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	if l == null:
		return "%d pt" % n if n == 1 else "%d pts" % n
	return l.tn("ui.dao_do.point", "ui.dao_do.points", n, {"n": n})


## Turns a raw area key ("el:kim", "var:loi", "border:kim:thuy", "chaos") into player-facing text.
static func area_label(area: String, loc_override: Loc = null) -> String:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	if l == null:
		return area
	var a: String = area.strip_edges()
	if a == "chaos":
		return l.t("ui.dao_do.chaos_land")
	if a == "exact" or a == "":
		return l.t("ui.dao_do.neutral")
	if a.begins_with("el:") or a.begins_with("var:"):
		var k: String = a.get_slice(":", 1).to_lower()
		return _land_phrase(k, l)
	if a.begins_with("border:"):
		var k1: String = a.get_slice(":", 1).to_lower()
		var k2: String = a.get_slice(":", 2).to_lower()
		return l.t("ui.dao_do.border_of", {"a": _element_label(k1, l), "b": _element_label(k2, l)})
	return _land_phrase(a.to_lower(), l) if LAND_LABELS.has(a.to_lower()) else a


static func _element_label(key: String, loc_override: Loc = null) -> String:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	if l != null and l.fmt != null:
		var disp: String = l.fmt.element_display(key, "rich_header")
		if disp != key:
			return disp
	return str(LAND_LABELS.get(key, key.replace("_", " ").replace("-", " ").capitalize()))


static func _land_phrase(key: String, loc_override: Loc = null) -> String:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	if l == null:
		return str(LAND_LABELS.get(key, key.capitalize()))
	if key == "chaos":
		return l.t("ui.dao_do.chaos_land")
	if key == "hub":
		return l.t("ui.dao_do.central_hub")
	var el_base: String = l.fmt.element_display(key, "tight_hud")
	var el_rich: String = _element_label(key, l)
	if el_base != key and el_rich.begins_with(el_base) and el_rich.length() > el_base.length():
		return l.t("ui.dao_do.element_land", {"element": el_base}) + el_rich.substr(el_base.length())
	return l.t("ui.dao_do.element_land", {"element": el_rich})


func _area_words(area: String) -> String:
	return area_label(area, _loc())


func _ensure_search_names() -> void:
	if not _names.is_empty() or tree == null:
		return
	for id in tree.nodes:
		var nd: Dictionary = tree.nodes[id]
		var words: String = str(nd.get("name", ""))
		for m in Array(nd.get("mods", [])):
			words += " " + str(m.get("stat", "")).replace("_", " ")
		if str(nd.get("effect", "")) != "":
			words += " " + str(nd.get("effect", ""))
		_names[int(id)] = TextNorm.fold(words)


func _on_search(text: String) -> void:
	if _active_tab == TAB_THE_WAY:
		var wq: String = text.strip_edges()
		var wcnt: int = _way_graph_view.apply_search(text)
		_count.text = "" if wq == "" else ("%d %s" % [wcnt, _t("ui.dao_do.match") if wcnt == 1 else _t("ui.dao_do.matches")])
		_count.visible = _count.text != ""
		return
	var q: String = TextNorm.fold(text.strip_edges())
	_matches = []
	if q.length() >= 2:
		_ensure_search_names()
		for id in _names:
			if str(_names[id]).contains(q):
				_matches.append(int(id))
	_matches.sort()
	_match_at = -1
	_canvas.set_matches(_matches)
	_count.text = "" if q == "" else ("%d %s" % [_matches.size(), _t("ui.dao_do.match") if _matches.size() == 1 else _t("ui.dao_do.matches")])
	_count.visible = _count.text != ""


func _on_search_enter(_t: String) -> void:
	if _active_tab == TAB_THE_WAY:
		_way_graph_view.next_match()
		return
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
	if _search.has_focus() or is_ime_active():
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


## Canonical Partial Gamepad axis handling (`Left stick` pan, `LT`/`RT` zoom) on Đạo Đồ and The Way canvases.
func _process(delta: float) -> void:
	if not is_visible_in_tree() or (_active_tab != TAB_DAO_DO and _active_tab != TAB_THE_WAY):
		return
	var pads: Array = Input.get_connected_joypads()
	if pads.is_empty():
		return
	var dev: int = int(pads[0])
	var sx: float = Input.get_joy_axis(dev, JOY_AXIS_LEFT_X)
	var sy: float = Input.get_joy_axis(dev, JOY_AXIS_LEFT_Y)
	var stick := Vector2(sx if absf(sx) > 0.22 else 0.0, sy if absf(sy) > 0.22 else 0.0)
	if stick != Vector2.ZERO:
		if _active_tab == TAB_THE_WAY:
			_way_graph_view.pan(-stick * 420.0 * delta)
		else:
			_canvas.pan(-stick * 420.0 * delta)
	var lt: float = Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_LEFT)
	var rt: float = Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_RIGHT)
	if rt > 0.25:
		if _active_tab == TAB_THE_WAY:
			_way_graph_view.zoom_by(1.0 + rt * 1.4 * delta)
		else:
			_canvas.zoom_by(1.0 + rt * 1.4 * delta)
	elif lt > 0.25:
		if _active_tab == TAB_THE_WAY:
			_way_graph_view.zoom_by(1.0 / (1.0 + lt * 1.4 * delta))
		else:
			_canvas.zoom_by(1.0 / (1.0 + lt * 1.4 * delta))


## Handles Partial Gamepad button events (`D-pad` spatial step, `A` plan/unplan) and `Ctrl+F` search focus.
## Public helper [method handle_gamepad_button] allows unit/integration tests to verify bindings deterministically.
func handle_gamepad_button(button_index: int) -> bool:
	if not is_visible_in_tree():
		return false
	match button_index:
		JOY_BUTTON_DPAD_LEFT:
			if _active_tab == TAB_DAO_DO:
				_step_selection(Vector2.LEFT)
			elif _active_tab == TAB_THE_WAY:
				_way_graph_view.step_selection(Vector2.LEFT)
			else:
				_side_tree_view.step_selection(Vector2.LEFT)
			return true
		JOY_BUTTON_DPAD_RIGHT:
			if _active_tab == TAB_DAO_DO:
				_step_selection(Vector2.RIGHT)
			elif _active_tab == TAB_THE_WAY:
				_way_graph_view.step_selection(Vector2.RIGHT)
			else:
				_side_tree_view.step_selection(Vector2.RIGHT)
			return true
		JOY_BUTTON_DPAD_UP:
			if _active_tab == TAB_DAO_DO:
				_step_selection(Vector2.UP)
			elif _active_tab == TAB_THE_WAY:
				_way_graph_view.step_selection(Vector2.UP)
			else:
				_side_tree_view.step_selection(Vector2.UP)
			return true
		JOY_BUTTON_DPAD_DOWN:
			if _active_tab == TAB_DAO_DO:
				_step_selection(Vector2.DOWN)
			elif _active_tab == TAB_THE_WAY:
				_way_graph_view.step_selection(Vector2.DOWN)
			else:
				_side_tree_view.step_selection(Vector2.DOWN)
			return true
		JOY_BUTTON_A:
			var fo: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
			if _active_tab == TAB_DAO_DO and (fo == null or fo == _canvas):
				if _sel >= 0:
					_on_click(_sel)
					return true
			elif _active_tab == TAB_SIDE_TREES and (fo == null or fo == _side_tree_view.first_focus()):
				if _side_tree_view._selected_node_id != "":
					_side_tree_view.plan_add_rank(_side_tree_view._selected_node_id)
					return true
			elif _active_tab == TAB_THE_WAY and (fo == null or fo == _way_graph_view.first_focus()):
				if _way_graph_view._selected_node_id >= 0:
					_way_graph_view.click_node(_way_graph_view._selected_node_id)
					return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.is_pressed() and not ke.is_echo() and ke.physical_keycode == KEY_ESCAPE:
			if InputGuards.is_text_input_active(get_viewport()):
				if InputGuards.cancel_text_input(get_viewport()):
					get_viewport().set_input_as_handled()
					return
			if is_mastery_popover_open():
				close_mastery_popover()
				get_viewport().set_input_as_handled()
				return
			if _mastery_mode:
				set_mastery_mode(false)
				get_viewport().set_input_as_handled()
				return
		if ke.is_pressed() and not ke.is_echo() and not ke.ctrl_pressed and not ke.alt_pressed and not ke.meta_pressed and ke.physical_keycode == KEY_M:
			if _active_tab == TAB_DAO_DO and not _search.has_focus() and not is_ime_active() and _armed == "":
				set_mastery_mode(not _mastery_mode)
				get_viewport().set_input_as_handled()
				return
		if ke.is_pressed() and not ke.is_echo() and ke.ctrl_pressed and ke.physical_keycode == KEY_F:
			if _active_tab == TAB_DAO_DO or _active_tab == TAB_THE_WAY:
				_search.grab_focus()
				get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.is_pressed():
		var jb := event as InputEventJoypadButton
		if handle_gamepad_button(jb.button_index):
			get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _set_up:
		_update_minimap_size()
	elif what == NOTIFICATION_PREDELETE:
		for c in [_search, _count, _counters, _mastery_badge, _apply, _reset, _side_tree_view, _way_graph_view, _canvas, _minimap, _card, _card_box, _mastery_popover, _mastery_scroll, _mastery_box]:
			if is_instance_valid(c) and c.get_parent() == null:
				c.free()
