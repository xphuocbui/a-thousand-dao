class_name SideTreeView
extends HBoxContainer
## Dedicated Side-Tree tab view inside [DaoDoScreen] (`m2-gd-007`, `design/ux/dao-do-view.md`,
## `design/research/side-trees-thoughts.md`).
##
## Displays a left switcher listing every cultivated technique and tree-bearing item held by the player,
## a PoE-Ascendancy-style ranked node graph on a dark rosewood/navy plate, and a high-contrast
## AccessKit `LIVE_POLITE` node inspector strip below. All pending rank plans stay in UI-session
## memory here until confirmed Apply via [DaoDoScreen]; zero `GameSession`, `WorldDB`, or `FileAccess`
## references (ADR-0006, ADR-0012).

## Emitted whenever the pending side-tree plan or active tree changes so DaoDoScreen refreshes D1.
## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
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


signal plan_changed
## Emitted when the player clicks/hovers the graph so transient TooltipLayer hover tips close cleanly.
signal graph_interacted
## Emitted when the player commits a Side-Tree action (e.g. `side_tree_unallocate`) to route through [DaoDoScreen].
signal action_requested(action: String, args: Array)

const _W := preload("res://src/ui/windows/window_ui_helpers.gd")
const BG_GROUND := Color("#090C14")
const BG_GLOW := Color("#161E30")
const BORDER_BRASS := Color("#C9A25A")
const LINK_LOCKED := Color("#5A4E3D")
const LINK_OPEN := Color("#E3B860")
const LINK_PLAN := Color("#9FD3FF")
const CARD_BG := Color(0.11, 0.07, 0.05, 0.96)
const CLASS_COLOURS := {
	"root": Color("#F4F1EA"), "minor": Color("#E8D9B5"), "notable": Color("#E9C46A"), "keystone": Color("#FF8A5C")
}
const STAT_COLOUR := Color("#E8C678")
const AFFINITY_COLOUR := Color("#7EC8A4")
const HINT_COLOUR := Color("#D7C29E")
const NOTE_COLOUR := Color("#C9B99A")
const ERR_COLOUR := Color("#FF8A5C")
const ELEMENT_COLOURS := {
	"kim": Color("#E3C77A"),
	"moc": Color("#5AC27E"),
	"thuy": Color("#63A4E8"),
	"hoa": Color("#E86A4A"),
	"tho": Color("#C99B4E")
}
## Red-green colorblind Wood/Fire high-distinction Okabe-Ito swap (`dao-do-view.md`).
const ELEMENT_COLOURS_CB := {
	"kim": Color("#E3C77A"),
	"moc": Color("#56B4E9"),
	"thuy": Color("#4C79C8"),
	"hoa": Color("#E69F00"),
	"tho": Color("#C99B4E")
}
const ELEMENT_NAMES := {
	"kim": "Metal (Kim)", "moc": "Wood (Mộc)", "thuy": "Water (Thủy)", "hoa": "Fire (Hỏa)", "tho": "Earth (Thổ)"
}
const BAGUA_WATERMARK_PATH := "res://assets/ui/ornaments/watermark_bagua.png"

static var _bagua_checked: bool = false
static var _bagua_tex: Texture2D = null

var compact: bool = false
var reduced_motion: bool = false
var colourblind: bool = false
var locked: bool = false
var realm_index: int = 0
var respec_cost_lt_override: int = -1
## Optional read-only pre-commit build delta reader: func(change: Dictionary) -> Dictionary (GameQuery.build_delta).
var build_delta_reader: Callable = Callable()

var _has_respec_pills_override: bool = false
var _respec_pills_override: int = 0
var _armed_refund_node: String = ""
var _data: Dictionary = {}
var _trees: Array = []
var _active_tree_id: String = ""
var _selected_node_id: String = ""
var _hovered_node_id: String = ""
## Pending ordered allocations for the active tree: Array[String] of node IDs (+1 rank per entry).
var _plan_tree_id: String = ""
var _plan: Array = []
var _delta_cache_key: String = ""
var _delta_cache_val: Dictionary = {}

var _switcher_panel := PanelContainer.new()
var _switcher_title := Label.new()
var _switcher_sub := Label.new()
var _switcher_list := VBoxContainer.new()
var _switcher_count := Label.new()
var _header_title := Label.new()
var _header_type_icon := TextureRect.new()
var _header_sub := Label.new()
var _header_elem_icon := TextureRect.new()
var _header_badge := Label.new()
var _inactive_banner := PanelContainer.new()
var _inactive_banner_lbl := Label.new()
var _graph: _SideTreeCanvas = null
var _inspector := PanelContainer.new()
var _insp_title := Label.new()
var _insp_meta := Label.new()
var _insp_desc := Label.new()
var _insp_mods := VBoxContainer.new()
var _insp_delta_ribbon := Label.new()
var _insp_status := Label.new()
var _btn_add_rank := Button.new()
var _btn_sub_rank := Button.new()
var _respec_hint := Label.new()
var _btn_refund := Button.new()
var _refund_confirm_box := VBoxContainer.new()
var _refund_confirm_lbl := Label.new()
var _btn_refund_stones := Button.new()
var _btn_refund_pill := Button.new()
var _btn_refund_cancel := Button.new()
var _empty_label := Label.new()


func _init() -> void:
	name = "SideTreeView"
	add_theme_constant_override("separation", 12)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_layout()


func _build_layout() -> void:
	_switcher_panel.name = "SideTreeSwitcher"
	_W.ctl(
		_switcher_panel,
		{
			"min": Vector2(276, 0),
			"sfv": Control.SIZE_EXPAND_FILL,
			"sb": _W.sb(Color("#1A100B"), Illustrated.BRASS_DIM, 1, 3, 10.0, 10.0)
		}
	)
	add_child(_switcher_panel)
	var sw_col := _W.vbox(_switcher_panel, 6, "", false, true)
	var sw_top := _W.hbox(sw_col)
	_switcher_title.text = _t("ui.side_tree.side_trees")
	_switcher_title.theme_type_variation = &"WoodHeading"
	_W.ctl(_switcher_title, {"fs": 16, "fc": Illustrated.BONE, "sfh": Control.SIZE_EXPAND_FILL})
	sw_top.add_child(_switcher_title)
	_W.ctl(_switcher_count, {"fs": 15, "fc": STAT_COLOUR})
	sw_top.add_child(_switcher_count)
	_switcher_sub.text = _t("ui.side_tree.cultivation_techniques_tree_bearing_items")
	_switcher_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_W.ctl(_switcher_sub, {"fs": 14, "fc": NOTE_COLOUR})
	sw_col.add_child(_switcher_sub)
	_W.rule(sw_col, Color(Illustrated.BRASS_DIM, 0.55), 1.0)
	var sw_scroll := _W.scroll(sw_col, "", ScrollContainer.SCROLL_MODE_DISABLED)
	_switcher_list.name = "SideTreeList"
	_switcher_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_switcher_list.add_theme_constant_override("separation", 6)
	sw_scroll.add_child(_switcher_list)

	var right := _W.vbox(self, 8, "SideTreeBoard", true, true)
	var hdr_row := _W.panel_hbox(
		right, _W.sb(Color("#1E120C"), Color(Illustrated.BRASS_DIM, 0.85), 1, 3, 12.0, 6.0), 12, "SideTreeHeader"
	)
	var hdr_left := _W.vbox(hdr_row, 2, "", true)
	_W.ctl(_header_title, {"fs": 18, "fc": Illustrated.BONE})
	hdr_left.add_child(_header_title)
	var hdr_sub_row := _W.hbox(hdr_left, 5)
	_header_type_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_header_type_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_header_type_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_header_type_icon.custom_minimum_size = Vector2(14, 14)
	_header_type_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header_type_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_type_icon.visible = false
	hdr_sub_row.add_child(_header_type_icon)
	_W.ctl(_header_sub, {"fs": 14, "fc": NOTE_COLOUR})
	hdr_sub_row.add_child(_header_sub)
	var hdr_right := _W.hbox(hdr_row, 6)
	hdr_right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header_elem_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_header_elem_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_header_elem_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_header_elem_icon.custom_minimum_size = Vector2(18, 18)
	_header_elem_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header_elem_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_elem_icon.visible = false
	hdr_right.add_child(_header_elem_icon)
	_W.ctl(_header_badge, {"fs": 16, "fc": STAT_COLOUR, "valign": VERTICAL_ALIGNMENT_CENTER})
	hdr_right.add_child(_header_badge)

	_inactive_banner.name = "SideTreeInactiveBanner"
	_W.ctl(
		_inactive_banner,
		{
			"sb": _W.sb(Color("#362210"), Color("#E0A43E"), 1, 3, 10.0, 5.0),
			"vis": false,
		}
	)
	var inact_row := _W.hbox(_inactive_banner, 8, "SideTreeInactiveRow", true)
	var inact_tex: Texture2D = UiSymbols.tex("status_warn", colourblind)
	if inact_tex != null:
		var inact_ic := _W.tex_rect(inact_row, inact_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "SideTreeInactiveIcon")
		inact_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		inact_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inactive_banner_lbl.name = "SideTreeInactiveLabel"
	_inactive_banner_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_W.ctl(_inactive_banner_lbl, {"fs": 13, "fc": Color("#FFF0CC"), "sfh": Control.SIZE_EXPAND_FILL})
	inact_row.add_child(_inactive_banner_lbl)
	right.add_child(_inactive_banner)

	_graph = _SideTreeCanvas.new(self)
	_graph.name = "SideTreeGraph"
	_W.ctl(_graph, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_EXPAND_FILL})
	right.add_child(_graph)

	_empty_label.name = "SideTreeEmpty"
	_empty_label.text = _t("ui.side_tree.no_side_trees_unlocked_yet_learn_a_cultivati")
	_empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_W.ctl(
		_empty_label,
		{
			"halign": HORIZONTAL_ALIGNMENT_CENTER,
			"valign": VERTICAL_ALIGNMENT_CENTER,
			"fs": 17,
			"fc": NOTE_COLOUR,
			"mf": Control.MOUSE_FILTER_IGNORE,
			"vis": false
		}
	)
	_empty_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_graph.add_child(_empty_label)

	_inspector.name = "SideTreeInspector"
	_inspector.accessibility_live = AccessibilityServer.LIVE_POLITE
	_inspector.add_theme_stylebox_override(&"panel", _W.sb(CARD_BG, BORDER_BRASS, 2, 3, 12.0, 8.0))
	right.add_child(_inspector)
	var insp_row := _W.hbox(_inspector, 16)
	var col_info := _W.vbox(insp_row, 2, "", true)
	_insp_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_insp_title.add_theme_font_size_override("font_size", 18)
	col_info.add_child(_insp_title)
	_W.ctl(_insp_meta, {"fs": 15, "fc": AFFINITY_COLOUR})
	col_info.add_child(_insp_meta)
	_insp_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_W.ctl(_insp_desc, {"fs": 15, "fc": NOTE_COLOUR})
	col_info.add_child(_insp_desc)
	_insp_delta_ribbon.name = "SideTreeBuildDeltaRibbon"
	_insp_delta_ribbon.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_W.ctl(_insp_delta_ribbon, {"fs": 13, "fc": STAT_COLOUR, "vis": false})
	col_info.add_child(_insp_delta_ribbon)

	insp_row.add_child(VSeparator.new())
	_insp_mods.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_insp_mods.add_theme_constant_override("separation", 2)
	insp_row.add_child(_insp_mods)
	insp_row.add_child(VSeparator.new())

	var col_act := _W.vbox(insp_row, 6)
	col_act.custom_minimum_size = Vector2(228, 0)
	_insp_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_insp_status.add_theme_font_size_override("font_size", 15)
	col_act.add_child(_insp_status)

	var act_btns := _W.hbox(col_act, 8)
	_btn_add_rank.name = "SideTreeAddRank"
	_btn_add_rank.text = _t("ui.side_tree.n_1_rank")
	_W.ctl(
		_btn_add_rank,
		{
			"min": Vector2(96, 34),
			"tip":
			{
				"title": _t("ui.side_tree.plan_1_rank"),
				"summary": _t("ui.side_tree.queues_one_rank_upgrade_on_the_selected_node")
			}
		}
	)
	_btn_add_rank.pressed.connect(
		func():
			if _selected_node_id != "":
				plan_add_rank(_selected_node_id)
	)
	act_btns.add_child(_btn_add_rank)

	_btn_sub_rank.name = "SideTreeSubRank"
	_btn_sub_rank.text = _t("ui.side_tree.n_1_planned")
	_W.ctl(
		_btn_sub_rank,
		{
			"min": Vector2(104, 34),
			"tip":
			{
				"title": _t("ui.side_tree.remove_planned_rank"),
				"summary": _t("ui.side_tree.removes_the_latest_planned_rank_on_this_node")
			}
		}
	)
	_btn_sub_rank.pressed.connect(
		func():
			if _selected_node_id != "":
				plan_remove_rank(_selected_node_id)
	)
	act_btns.add_child(_btn_sub_rank)

	_respec_hint.name = "SideTreeRefundHint"
	_respec_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_W.ctl(_respec_hint, {"fs": 12, "fc": NOTE_COLOUR, "vis": false})
	col_act.add_child(_respec_hint)

	_btn_refund.name = "SideTreeRefundBtn"
	_btn_refund.text = _t("ui.dao_do.unallocate_node")
	_W.ctl(_btn_refund, {"min": Vector2(0, 30), "sfh": Control.SIZE_EXPAND_FILL, "vis": false})
	_apply_refund_btn_style(_btn_refund)
	_btn_refund.pressed.connect(_arm_refund_selected)
	col_act.add_child(_btn_refund)

	_refund_confirm_box.name = "SideTreeRefundConfirm"
	_refund_confirm_box.add_theme_constant_override("separation", 4)
	_refund_confirm_box.visible = false
	col_act.add_child(_refund_confirm_box)

	_refund_confirm_lbl.name = "SideTreeRefundConfirmLabel"
	_refund_confirm_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_W.ctl(_refund_confirm_lbl, {"fs": 13, "fc": STAT_COLOUR})
	_refund_confirm_box.add_child(_refund_confirm_lbl)

	_btn_refund_stones.name = "SideTreeRefundStonesBtn"
	_btn_refund_stones.theme_type_variation = &"CommitButton"
	_W.ctl(_btn_refund_stones, {"min": Vector2(0, 28), "sfh": Control.SIZE_EXPAND_FILL})
	_btn_refund_stones.pressed.connect(_commit_refund_selected.bind(false))
	_refund_confirm_box.add_child(_btn_refund_stones)

	_btn_refund_pill.name = "SideTreeRefundPillBtn"
	_btn_refund_pill.text = _t("ui.dao_do.refund_pill_btn")
	_W.ctl(_btn_refund_pill, {"min": Vector2(0, 28), "sfh": Control.SIZE_EXPAND_FILL})
	_btn_refund_pill.pressed.connect(_commit_refund_selected.bind(true))
	_refund_confirm_box.add_child(_btn_refund_pill)

	_btn_refund_cancel.name = "SideTreeRefundCancelBtn"
	_btn_refund_cancel.text = _t("ui.dao_do.cancel")
	_W.ctl(_btn_refund_cancel, {"min": Vector2(0, 26), "sfh": Control.SIZE_EXPAND_FILL})
	_btn_refund_cancel.pressed.connect(_cancel_refund)
	_refund_confirm_box.add_child(_btn_refund_cancel)


## Refreshes static Side-Trees chrome labels and button tooltips in place for the active [Loc].
func refresh_chrome_locale() -> void:
	_switcher_title.text = _t("ui.side_tree.side_trees")
	_switcher_sub.text = _t("ui.side_tree.cultivation_techniques_tree_bearing_items")
	_empty_label.text = _t("ui.side_tree.no_side_trees_unlocked_yet_learn_a_cultivati")
	_btn_add_rank.text = _t("ui.side_tree.n_1_rank")
	TooltipLayer.set_tip(
		_btn_add_rank,
		{
			"title": _t("ui.side_tree.plan_1_rank"),
			"summary": _t("ui.side_tree.queues_one_rank_upgrade_on_the_selected_node")
		}
	)
	_btn_sub_rank.text = _t("ui.side_tree.n_1_planned")
	TooltipLayer.set_tip(
		_btn_sub_rank,
		{
			"title": _t("ui.side_tree.remove_planned_rank"),
			"summary": _t("ui.side_tree.removes_the_latest_planned_rank_on_this_node")
		}
	)
	_btn_refund.text = _t("ui.dao_do.unallocate_node")
	_btn_refund_pill.text = _t("ui.dao_do.refund_pill_btn")
	_btn_refund_cancel.text = _t("ui.dao_do.cancel")


## Refreshes static chrome, switcher, header, inspector, and graph canvas on [signal Loc.locale_changed].
func refresh_locale() -> void:
	refresh_chrome_locale()
	if not _data.is_empty():
		_rebuild_switcher()
		_sync_header_and_inspector()
		if _graph != null:
			_graph.queue_redraw()


## Overrides the known respec pill count forwarded by [DaoDoScreen] (`< 0` clears override).
func set_respec_pills(count: int) -> void:
	_has_respec_pills_override = count >= 0
	_respec_pills_override = maxi(0, count)


## Clears any forwarded respec pill count override (falls back to side-tree DTO or fail-closed false).
func clear_respec_pills_override() -> void:
	_has_respec_pills_override = false
	_respec_pills_override = 0


## Selects node [param node_id] on the active side tree and refreshes the inspector panel.
func select_node(node_id: String) -> void:
	_selected_node_id = node_id
	_hovered_node_id = ""
	if _armed_refund_node != node_id:
		_armed_refund_node = ""
	_sync_header_and_inspector()
	if _graph != null:
		_graph.queue_redraw()


## Evaluates whether dropping 1 committed rank of [param node_id] in [param tree_id] (default: active tree)
## preserves DAG root connectivity (`MP-16b`). Returns `{ok, reason_code, cost_lt, refunds_shared}`.
func can_unallocate_node(node_id: String, tree_id: String = "") -> Dictionary:
	var td: Dictionary = active_tree() if tree_id == "" else _tree_by_id(tree_id)
	return _eval_unallocate_step(td, node_id)


## Refreshes the view from [param side_data] (output of [method GameQuery.side_trees]).
func set_view(side_data: Dictionary, is_locked: bool) -> void:
	refresh_chrome_locale()
	_data = side_data.duplicate(true)
	_delta_cache_key = ""
	_delta_cache_val.clear()
	_armed_refund_node = ""
	if _data.has("realm"):
		realm_index = int(_data.get("realm", realm_index))
	locked = is_locked or bool(_data.get("event_waiting", false))
	_trees = Array(_data.get("trees", []))
	_switcher_panel.custom_minimum_size.x = 224.0 if compact else 284.0
	var active_found: bool = false
	for td in _trees:
		if str((td as Dictionary).get("tree_id", "")) == _active_tree_id:
			active_found = true
			break
	if not active_found:
		_active_tree_id = str((_trees[0] as Dictionary).get("tree_id", "")) if not _trees.is_empty() else ""
	# Prune any pending plan that no longer matches a held tree or is already committed
	if _plan_tree_id != "" and _plan_tree_id != _active_tree_id:
		var still_exists: bool = false
		for td in _trees:
			if str((td as Dictionary).get("tree_id", "")) == _plan_tree_id:
				still_exists = true
				break
		if not still_exists:
			_plan_tree_id = ""
			_plan.clear()
	_revalidate_plan()
	var active_td: Dictionary = active_tree()
	var has_sel: bool = false
	for nd in Array(active_td.get("nodes", [])):
		if str((nd as Dictionary).get("id", "")) == _selected_node_id:
			has_sel = true
			break
	if not has_sel:
		var nodes_a: Array = Array(active_td.get("nodes", []))
		_selected_node_id = str((nodes_a[0] as Dictionary).get("id", "")) if not nodes_a.is_empty() else ""
	_rebuild_switcher()
	_sync_header_and_inspector()
	_graph.queue_redraw()


## Applies reduced-motion and red-green colourblind settings.
func set_accessibility(reduced_on: bool, colourblind_on: bool) -> void:
	reduced_motion = reduced_on or (DisplayServer.accessibility_should_reduce_animation() == 1)
	colourblind = colourblind_on
	_sync_header_and_inspector()
	_graph.queue_redraw()


## Currently selected side-tree descriptor, or `{}`.
func active_tree() -> Dictionary:
	for td in _trees:
		if str((td as Dictionary).get("tree_id", "")) == _active_tree_id:
			return td as Dictionary
	return {}


## Currently active tree ID (`"tech:<key>"` or `"item:<id>"`, or `""`).
func active_tree_id() -> String:
	return _active_tree_id


## Returns the pending Side-Tree rank map (`{tree_id: {node_id: target_rank}}`) for [method GameQuery.build_delta],
## optionally including +1 rank on [param hover_node_id] when upgradeable.
func pending_side_ranks_change(hover_node_id: String = "") -> Dictionary:
	var tid: String = _plan_tree_id if (_plan_tree_id != "" and not _plan.is_empty()) else _active_tree_id
	if tid == "":
		return {}
	var td: Dictionary = {}
	for raw_t in _trees:
		if raw_t is Dictionary and str((raw_t as Dictionary).get("tree_id", "")) == tid:
			td = raw_t as Dictionary
			break
	if td.is_empty():
		return {}
	var has_plan_for_tid: bool = _plan_tree_id == tid and not _plan.is_empty()
	var include_hover: bool = hover_node_id != "" and bool(_can_plan_node(td, hover_node_id).get("ok", false))
	if not has_plan_for_tid and not include_hover:
		return {}
	var ranks: Dictionary = _effective_ranks(td)
	if include_hover:
		ranks[hover_node_id] = int(ranks.get(hover_node_id, 0)) + 1
	return {tid: ranks}


## Queries [member build_delta_reader] for the pending Side-Tree plan plus optional hovered [param hover_node_id].
func build_delta_preview_for(hover_node_id: String = "") -> Dictionary:
	if not build_delta_reader.is_valid():
		return {}
	var change_ranks: Dictionary = pending_side_ranks_change(hover_node_id)
	if change_ranks.is_empty():
		return {}
	var key_s: String = str(change_ranks)
	if _delta_cache_key == key_s and not _delta_cache_val.is_empty():
		return _delta_cache_val
	var raw: Variant = build_delta_reader.call({"pending_side_ranks": change_ranks})
	var out: Dictionary = (raw as Dictionary).duplicate(true) if raw is Dictionary else {}
	_delta_cache_key = key_s
	_delta_cache_val = out
	return out


func _sync_build_delta_ribbon(td: Dictionary, inspect_nid: String, can_add: bool) -> void:
	if not build_delta_reader.is_valid() or td.is_empty():
		_insp_delta_ribbon.text = ""
		_insp_delta_ribbon.visible = false
		return
	var delta: Dictionary = build_delta_preview_for(inspect_nid if can_add else "")
	var ribbon_s: String = DaoDoScreen.format_build_delta_ribbon(delta, _loc())
	if ribbon_s == "":
		_insp_delta_ribbon.text = ""
		_insp_delta_ribbon.visible = false
		return
	var dp_s: float = float(delta.get("delta_power", 0.0))
	var col_r: Color = (
		(Color("#5AB4E8") if colourblind else AFFINITY_COLOUR)
		if dp_s > 0.5
		else ((Color("#F08A38") if colourblind else ERR_COLOUR) if dp_s < -0.5 else STAT_COLOUR)
	)
	_insp_delta_ribbon.text = ribbon_s
	_insp_delta_ribbon.add_theme_color_override("font_color", col_r)
	_insp_delta_ribbon.visible = true


## Selects side tree [param tree_id] (clears pending plan only if user explicitly discarded).
func select_tree(tree_id: String) -> void:
	if tree_id == _active_tree_id:
		return
	_active_tree_id = tree_id
	_delta_cache_key = ""
	_delta_cache_val.clear()
	var td: Dictionary = active_tree()
	var nodes_a: Array = Array(td.get("nodes", []))
	_selected_node_id = str((nodes_a[0] as Dictionary).get("id", "")) if not nodes_a.is_empty() else ""
	_hovered_node_id = ""
	_armed_refund_node = ""
	_rebuild_switcher()
	_sync_header_and_inspector()
	_graph.queue_redraw()
	plan_changed.emit()


## Returns the ordered pending node ID allocations for the active plan (copy).
func plan() -> Array:
	return _plan.duplicate()


## Returns the tree ID that owns the pending plan (`""` if no plan).
func plan_tree_id() -> String:
	return _plan_tree_id if not _plan.is_empty() else ""


## True if any side-tree rank upgrade is uncommitted.
func has_uncommitted() -> bool:
	return not _plan.is_empty()


## Cancels an armed inline Side-Tree refund prompt if open. Returns true when handled.
func cancel_inline() -> bool:
	if _armed_refund_node != "":
		_armed_refund_node = ""
		_sync_header_and_inspector()
		return true
	return false


## Clears the pending side-tree plan.
func reset_plan() -> void:
	_plan.clear()
	_plan_tree_id = ""
	_armed_refund_node = ""
	_delta_cache_key = ""
	_delta_cache_val.clear()
	_rebuild_switcher()
	_sync_header_and_inspector()
	_graph.queue_redraw()
	plan_changed.emit()


## Returns aggregated net stat lines for the current pending side-tree plan (for D1 Points tooltip).
func pending_plan_stat_lines() -> Array:
	if _plan.is_empty() or _plan_tree_id == "":
		return []
	var td: Dictionary = _tree_by_id(_plan_tree_id)
	if td.is_empty():
		return []
	var node_map: Dictionary = {}
	for raw_n in Array(td.get("nodes", [])):
		var nd: Dictionary = raw_n as Dictionary
		node_map[str(nd.get("id", ""))] = nd
	var counts: Dictionary = {}
	var order: Array[String] = []
	for raw_nid in _plan:
		var nid: String = str(raw_nid)
		if not counts.has(nid):
			counts[nid] = 0
			order.append(nid)
		counts[nid] = int(counts[nid]) + 1
	var lines: Array = []
	for nid in order:
		var nd: Dictionary = node_map.get(nid, {}) as Dictionary
		var per: Array = Array(nd.get("mod_lines_per_rank", []))
		var cnt: int = int(counts[nid])
		var nname: String = _short_name(str(nd.get("name", nid)))
		lines.append("%s (+%d): %s" % [nname, cnt, ", ".join(PackedStringArray(per))])
	return lines


## Adds +1 planned rank to [param node_id] on the active tree if legal (returns true on success).
func plan_add_rank(node_id: String) -> bool:
	if locked or _active_tree_id == "":
		return false
	# One tree's pending plan at a time so Apply emits a single clean side_tree_apply(tree_id, allocations)
	if _plan_tree_id != "" and _plan_tree_id != _active_tree_id:
		_plan.clear()
	var td: Dictionary = active_tree()
	if td.is_empty():
		return false
	var check: Dictionary = _can_plan_node(td, node_id)
	if not bool(check.get("ok", false)):
		return false
	_plan_tree_id = _active_tree_id
	_plan.append(node_id)
	_selected_node_id = node_id
	if _armed_refund_node != "" and _armed_refund_node != node_id:
		_armed_refund_node = ""
	_rebuild_switcher()
	_sync_header_and_inspector()
	_graph.queue_redraw()
	plan_changed.emit()
	return true


## Removes the last planned rank on [param node_id] (and prunes any later planned nodes whose parent
## adjacency would break). Returns true if the plan changed.
func plan_remove_rank(node_id: String) -> bool:
	if _plan.is_empty() or _plan_tree_id != _active_tree_id:
		return false
	var idx: int = -1
	for i in range(_plan.size() - 1, -1, -1):
		if str(_plan[i]) == node_id:
			idx = i
			break
	if idx < 0:
		return false
	_plan.remove_at(idx)
	_revalidate_plan()
	if _plan.is_empty():
		_plan_tree_id = ""
	_rebuild_switcher()
	_sync_header_and_inspector()
	_graph.queue_redraw()
	plan_changed.emit()
	return true


## Moves node selection spatially in [param dir] (Arrow keys / D-pad) on the active side-tree graph.
func step_selection(dir: Vector2) -> void:
	var td: Dictionary = active_tree()
	var nodes_a: Array = Array(td.get("nodes", []))
	if nodes_a.is_empty():
		return
	var cur_nd: Dictionary = {}
	for raw_n in nodes_a:
		if str((raw_n as Dictionary).get("id", "")) == _selected_node_id:
			cur_nd = raw_n as Dictionary
			break
	if cur_nd.is_empty():
		_selected_node_id = str((nodes_a[0] as Dictionary).get("id", ""))
		_sync_header_and_inspector()
		_graph.queue_redraw()
		return
	var p0 := Vector2(float(cur_nd.get("x", 0.5)), float(cur_nd.get("y", 0.5)))
	var best_id: String = ""
	var best_score: float = -INF
	for raw_n in nodes_a:
		var nd: Dictionary = raw_n as Dictionary
		var nid: String = str(nd.get("id", ""))
		if nid == _selected_node_id:
			continue
		var d := Vector2(float(nd.get("x", 0.5)), float(nd.get("y", 0.5))) - p0
		var dist: float = d.length()
		if dist < 1e-4:
			continue
		var align: float = d.normalized().dot(dir)
		if align <= 0.25:
			continue
		var score: float = align / maxf(0.08, dist)
		if score > best_score:
			best_score = score
			best_id = nid
	if best_id != "":
		_selected_node_id = best_id
		_hovered_node_id = ""
		_sync_header_and_inspector()
		_graph.queue_redraw()


## Returns the inspector card text (for automated tests).
func inspector_text() -> String:
	var out: PackedStringArray = []
	for l in _inspector.find_children("*", "Label", true, false):
		var t: String = (l as Label).text
		if t != "":
			out.append(t)
	for r in _inspector.find_children("*", "RichTextLabel", true, false):
		var rt: String = (r as RichTextLabel).get_parsed_text()
		if rt != "":
			out.append(rt)
	return "\n".join(out)


## Returns the first focusable control on this view (the graph canvas).
func first_focus() -> Control:
	return _graph


## Returns the effective rank map (committed + planned) for [param td].
func _effective_ranks(td: Dictionary) -> Dictionary:
	var ranks: Dictionary = {}
	for raw_n in Array(td.get("nodes", [])):
		var nd: Dictionary = raw_n as Dictionary
		var r: int = int(nd.get("rank", 0))
		if r > 0:
			ranks[str(nd.get("id", ""))] = r
	if _plan_tree_id == str(td.get("tree_id", "")):
		for raw_nid in _plan:
			var nid: String = str(raw_nid)
			ranks[nid] = int(ranks.get(nid, 0)) + 1
	return ranks


func _planned_count_for(tree_id: String, node_id: String) -> int:
	if _plan_tree_id != tree_id:
		return 0
	var c: int = 0
	for raw_nid in _plan:
		if str(raw_nid) == node_id:
			c += 1
	return c


func _can_plan_node(td: Dictionary, node_id: String) -> Dictionary:
	var node_map: Dictionary = {}
	for raw_n in Array(td.get("nodes", [])):
		var nd: Dictionary = raw_n as Dictionary
		node_map[str(nd.get("id", ""))] = nd
	if not node_map.has(node_id):
		return {"ok": false, "reason": _t("ui.side_tree.unknown_node")}
	var nd: Dictionary = node_map[node_id] as Dictionary
	var ranks: Dictionary = _effective_ranks(td)
	var cur: int = int(ranks.get(node_id, 0))
	var mr: int = maxi(1, int(nd.get("max_rank", 1)))
	if cur >= mr:
		return {"ok": false, "reason": _t("ui.side_tree.maximum_rank_reached", {"p0": cur, "p1": mr})}
	var parents: Array = Array(nd.get("parents", []))
	if not parents.is_empty():
		var ok_p: bool = false
		for p in parents:
			if int(ranks.get(str(p), 0)) >= 1:
				ok_p = true
				break
		if not ok_p:
			return {"ok": false, "reason": _t("ui.side_tree.requires_an_adjacent_parent_node_first")}
	return {"ok": true, "reason": ""}


func _revalidate_plan() -> void:
	if _plan.is_empty() or _plan_tree_id == "":
		return
	var td: Dictionary = _tree_by_id(_plan_tree_id)
	if td.is_empty():
		_plan.clear()
		_plan_tree_id = ""
		return
	var node_map: Dictionary = {}
	var sim_ranks: Dictionary = {}
	for raw_n in Array(td.get("nodes", [])):
		var nd: Dictionary = raw_n as Dictionary
		var nid: String = str(nd.get("id", ""))
		node_map[nid] = nd
		var r: int = int(nd.get("rank", 0))
		if r > 0:
			sim_ranks[nid] = r
	var kept: Array = []
	for raw_nid in _plan:
		var nid: String = str(raw_nid)
		if not node_map.has(nid):
			continue
		var nd: Dictionary = node_map[nid] as Dictionary
		var cur: int = int(sim_ranks.get(nid, 0))
		var mr: int = maxi(1, int(nd.get("max_rank", 1)))
		if cur >= mr:
			continue
		var parents: Array = Array(nd.get("parents", []))
		var ok_p: bool = parents.is_empty()
		for p in parents:
			if int(sim_ranks.get(str(p), 0)) >= 1:
				ok_p = true
				break
		if not ok_p:
			continue
		sim_ranks[nid] = cur + 1
		kept.append(nid)
	_plan = kept
	if _plan.is_empty():
		_plan_tree_id = ""


func _tree_by_id(tid: String) -> Dictionary:
	for td in _trees:
		if str((td as Dictionary).get("tree_id", "")) == tid:
			return td as Dictionary
	return {}


func _rebuild_switcher() -> void:
	_W.clear(_switcher_list)
	_switcher_count.text = "(%d)" % _trees.size()
	if _trees.is_empty():
		_W.wlbl(_switcher_list, _t("ui.side_tree.no_cultivated_techniques_or_tree_bearing_ite"), 15, NOTE_COLOUR)
		return
	for i in _trees.size():
		var td: Dictionary = _trees[i] as Dictionary
		var tid: String = str(td.get("tree_id", ""))
		var tname: String = str(td.get("name", tid))
		var el: String = str(td.get("element", "kim"))
		var is_tech: bool = str(td.get("kind", "")) == "technique"
		var is_sel: bool = tid == _active_tree_id
		var is_active: bool = bool(td.get("active", true))
		var inact_reason: String = str(td.get("inactive_reason", "")).strip_edges()
		var spent_n: int = int(td.get("points_spent", 0))
		var planned_n: int = _plan.size() if _plan_tree_id == tid else 0
		var kind_tag: String = str(td.get("badge", "Technique" if is_tech else "Item"))
		var status_tag: String = (
			_tf("ui.side_tree.status_active", "Active")
			if is_active
			else _tf("ui.side_tree.status_dormant", "Dormant")
		)
		var pts_tag: String = (
			"%d/%d pts" % [spent_n, int(td.get("max_points", 0))]
			+ ((" (+%d)" % planned_n) if planned_n > 0 else "")
		)
		var tip_sum: String = str(td.get("subtitle", ""))
		if not is_active:
			var dormant_note: String = (
				inact_reason
				if inact_reason != ""
				else _tf("ui.side_tree.dormant_default_reason", "Temporarily inactive; allocated ranks are preserved.")
			)
			tip_sum = (tip_sum + "  " if tip_sum != "" else "") + _tf(
				"ui.side_tree.dormant_preserved_tip",
				"{reason} ({pts} rank(s) preserved.)",
				{"reason": dormant_note, "pts": spent_n}
			)
		var btn := (
			_W
			. btn(
				_switcher_list,
				"",
				select_tree.bind(tid),
				"SideTreeBtn_%d" % i,
				&"",
				Vector2(0, 62),
				{
					"title": tname,
					"fact": "%s · %s · %s" % [kind_tag, status_tag, pts_tag],
					"summary": tip_sum,
				},
				false,
				14
			)
		)
		_W.ctl(
			btn,
			{
				"align": HORIZONTAL_ALIGNMENT_LEFT,
				"sfh": Control.SIZE_EXPAND_FILL,
				"a11y": "%s, %s, %s, %s" % [tname, kind_tag, status_tag, pts_tag]
			}
		)
		var card_row := _W.hbox(btn, 8)
		card_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		card_row.offset_left = 10.0
		card_row.offset_right = -10.0
		card_row.offset_top = 6.0
		card_row.offset_bottom = -6.0
		card_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var el_tex: Texture2D = UiSymbols.tex("elem:" + el, colourblind)
		if el_tex != null:
			var el_sock := _W.panel(card_row, _W.sb(Color("#150D09"), Color(_element_colour(el), 0.70), 1, 3, 3.0, 3.0))
			el_sock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			el_sock.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var el_tr := _W.tex_rect(el_sock, el_tex, Vector2(20, 20), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
			el_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var txt_col := _W.vbox(card_row, 2, "", true)
		txt_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		txt_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var card_tname: String = _short_name(tname)
		var name_lbl := _W.lbl(txt_col, card_tname, 14, Illustrated.BONE)
		name_lbl.clip_text = true
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var meta_row := _W.hbox(txt_col, 4)
		meta_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var type_tex: Texture2D = UiSymbols.tex("sym_scroll" if is_tech else "sym_artifact", colourblind)
		if type_tex != null:
			var t_tr := _W.tex_rect(meta_row, type_tex, Vector2(13, 13), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
			t_tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			t_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var meta_lbl := _W.lbl(
			meta_row,
			"%s · %s · %s" % [kind_tag, status_tag, pts_tag],
			12,
			(Color("#F2C46D") if not is_active else (STAT_COLOUR if is_sel else NOTE_COLOUR))
		)
		meta_lbl.clip_text = true
		meta_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		meta_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meta_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := Illustrated.box(
			Color("#342116") if is_sel else Color("#22150E"),
			Illustrated.BRASS if is_sel else Illustrated.BRASS_DIM,
			2 if is_sel else 1,
			0.0,
			3
		)
		sb.content_margin_left = 10.0
		sb.content_margin_right = 10.0
		sb.content_margin_top = 6.0
		sb.content_margin_bottom = 6.0
		_W.apply_btn_styles(
			btn,
			sb,
			Illustrated.box(Color("#3D271A"), Illustrated.BRASS, 2 if is_sel else 1, 8.0, 3),
			sb,
			null,
			false,
			{"c": Illustrated.BONE, "h": Illustrated.BONE}
		)


func _sync_header_and_inspector() -> void:
	var td: Dictionary = active_tree()
	if td.is_empty():
		_header_title.text = _t("ui.side_tree.no_side_tree_selected")
		_header_sub.text = _t("ui.side_tree.cultivation_techniques_and_tree_bearing_item")
		_header_badge.text = ""
		_header_type_icon.visible = false
		_header_elem_icon.visible = false
		_inactive_banner.visible = false
		_empty_label.visible = true
		_inspector.visible = false
		return
	_empty_label.visible = false
	_inspector.visible = true
	var tid: String = str(td.get("tree_id", ""))
	var el: String = str(td.get("element", "kim"))
	var is_tech_hdr: bool = str(td.get("kind", "")) == "technique"
	var is_active_tree: bool = bool(td.get("active", true))
	var inact_reason_hdr: String = str(td.get("inactive_reason", "")).strip_edges()
	var spent_hdr: int = int(td.get("points_spent", 0))
	var pl_n: int = _plan.size() if _plan_tree_id == tid else 0
	_header_title.text = "%s  —  %s" % [str(td.get("name", "")), str(td.get("template_title", ""))]
	_header_sub.text = "%s  ·  %s" % [str(td.get("badge", "")), str(td.get("subtitle", ""))]
	var h_type_tex: Texture2D = UiSymbols.tex("sym_scroll" if is_tech_hdr else "sym_artifact", colourblind)
	_header_type_icon.texture = h_type_tex
	_header_type_icon.visible = h_type_tex != null
	var h_el_tex: Texture2D = UiSymbols.tex("elem:" + el, colourblind)
	_header_elem_icon.texture = h_el_tex
	_header_elem_icon.visible = h_el_tex != null
	var hdr_state_word: String = (
		_tf("ui.side_tree.status_active", "Active")
		if is_active_tree
		else _tf("ui.side_tree.status_dormant", "Dormant")
	)
	_header_badge.text = (
		"%s  ·  %s  ·  %d/%d pts%s"
		% [
			hdr_state_word,
			str(ELEMENT_NAMES.get(el, el.capitalize())),
			spent_hdr,
			int(td.get("max_points", 0)),
			(" (+%d planned)" % pl_n) if pl_n > 0 else ""
		]
	)
	_header_badge.add_theme_color_override("font_color", _element_colour(el) if is_active_tree else Color("#F2C46D"))
	_inactive_banner.visible = not is_active_tree
	if not is_active_tree:
		var reason_disp: String = (
			inact_reason_hdr
			if inact_reason_hdr != ""
			else _tf("ui.side_tree.dormant_default_reason", "Temporarily inactive; allocated ranks are preserved.")
		)
		_inactive_banner_lbl.text = _tf(
			"ui.side_tree.dormant_banner",
			"Dormant ({pts} rank(s) preserved) — {reason}",
			{"pts": spent_hdr, "reason": reason_disp}
		)

	var inspect_id: String = (
		_selected_node_id
		if _armed_refund_node != ""
		else (_hovered_node_id if _hovered_node_id != "" else _selected_node_id)
	)
	var nd: Dictionary = {}
	for raw_n in Array(td.get("nodes", [])):
		if str((raw_n as Dictionary).get("id", "")) == inspect_id:
			nd = raw_n as Dictionary
			break
	if nd.is_empty():
		return
	var nid: String = str(nd.get("id", ""))
	var k: String = str(nd.get("kind", "minor"))
	var base_r: int = int(nd.get("rank", 0))
	var pl_r: int = _planned_count_for(tid, nid)
	var eff_r: int = base_r + pl_r
	var mr: int = maxi(1, int(nd.get("max_rank", 1)))
	_insp_title.text = str(nd.get("name", nid))
	_insp_title.add_theme_color_override("font_color", CLASS_COLOURS.get(k, Illustrated.BONE))
	var kind_word: String = (
		{
			"root": _t("ui.side_tree.root"),
			"minor": _t("ui.side_tree.minor"),
			"notable": _t("ui.dao_do.notable"),
			"keystone": _t("ui.dao_do.keystone")
		}
		. get(k, k.capitalize())
	)
	_insp_meta.text = (
		"%s  ·  Rank %d / %d%s" % [kind_word, base_r, mr, ("  (Planned: %d/%d)" % [eff_r, mr]) if pl_r > 0 else ""]
	)
	_insp_desc.text = str(nd.get("desc", ""))

	_W.clear(_insp_mods)
	var per_lines: Array = Array(nd.get("mod_lines_per_rank", []))
	_W.lbl(_insp_mods, _t("ui.side_tree.per_rank") if mr > 1 else _t("ui.side_tree.bonus"), 14, HINT_COLOUR)
	for line in per_lines:
		var line_s: String = str(line)
		var bb_s: String = _decorate_mod_line(line_s, 15, el)
		var rtl := _W.rtl(_insp_mods, bb_s, STAT_COLOUR, 15, "", true)
		rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rtl.selection_enabled = false
		rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var active_lines: Array = Array(nd.get("mod_lines_active", []))
	if base_r > 0 and not active_lines.is_empty():
		var act_raw: String = (
			_t("ui.side_tree.active_r", {"p0": base_r, "p1": ", ".join(PackedStringArray(active_lines))})
			if is_active_tree
			else _tf(
				"ui.side_tree.preserved_r",
				"Preserved (R{rank}, dormant): {mods}",
				{"rank": base_r, "mods": ", ".join(PackedStringArray(active_lines))}
			)
		)
		var act_rtl := _W.rtl(
			_insp_mods,
			_decorate_mod_line(act_raw, 14, el),
			AFFINITY_COLOUR if is_active_tree else Color("#F2C46D"),
			14,
			"",
			true
		)
		act_rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		act_rtl.selection_enabled = false
		act_rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var check: Dictionary = _can_plan_node(td, nid)
	var can_add: bool = not locked and bool(check.get("ok", false))
	_btn_add_rank.disabled = not can_add
	_btn_sub_rank.disabled = locked or pl_r <= 0
	var st_col: Color = ERR_COLOUR
	if locked:
		_insp_status.text = _t("ui.side_tree.locked_while_an_event_waits")
	elif can_add:
		_insp_status.text = _t("ui.side_tree.click_node_or_press_enter_1_rank_1_shared_pt")
		st_col = HINT_COLOUR
	elif eff_r >= mr:
		_insp_status.text = _t("ui.side_tree.maximum_rank", {"p0": eff_r, "p1": mr})
		st_col = AFFINITY_COLOUR
	else:
		_insp_status.text = "✗ " + str(check.get("reason", ""))
	_insp_status.add_theme_color_override("font_color", st_col)
	_sync_build_delta_ribbon(td, nid, can_add)
	_sync_refund_controls(td, nd, base_r)
	_inspector.accessibility_name = (
		"%s. %s. %s. %s"
		% [_insp_title.text, _insp_meta.text, ", ".join(PackedStringArray(per_lines)), _insp_status.text]
	)


func _respec_cost_lt(td: Dictionary) -> int:
	if respec_cost_lt_override >= 0:
		return respec_cost_lt_override
	if _data.has("respec_cost_lt") and int(_data.get("respec_cost_lt", -1)) >= 0:
		return int(_data.get("respec_cost_lt", 0))
	if td.has("respec_cost_lt") and int(td.get("respec_cost_lt", -1)) >= 0:
		return int(td.get("respec_cost_lt", 0))
	var r: int = clampi(realm_index, 0, DaoDoTree.RESPEC_COST_LT_BY_REALM.size() - 1)
	return int(DaoDoTree.RESPEC_COST_LT_BY_REALM[r])


func _can_offer_respec_pill() -> bool:
	if _data.has("respec_pills"):
		return int(_data.get("respec_pills", 0)) > 0
	if _has_respec_pills_override:
		return _respec_pills_override > 0
	return false


func _eval_unallocate_step(td: Dictionary, node_id: String) -> Dictionary:
	if td.is_empty() or node_id == "":
		return {"ok": false, "reason_code": "unknown_tree", "cost_lt": 0, "refunds_shared": false}
	var node_map: Dictionary = {}
	var children_map: Dictionary = {}
	var roots: Array[String] = []
	var ranks: Dictionary = {}
	for raw_n in Array(td.get("nodes", [])):
		if not (raw_n is Dictionary):
			continue
		var nd: Dictionary = raw_n as Dictionary
		var nid: String = str(nd.get("id", ""))
		node_map[nid] = nd
		var rk: int = maxi(0, int(nd.get("rank", 0)))
		if rk > 0:
			ranks[nid] = rk
		var ps: Array = Array(nd.get("parents", []))
		if ps.is_empty():
			roots.append(nid)
		for p in ps:
			var ps_id: String = str(p)
			if not children_map.has(ps_id):
				children_map[ps_id] = []
			(children_map[ps_id] as Array).append(nid)
	if not node_map.has(node_id):
		return {"ok": false, "reason_code": "unknown_node", "cost_lt": 0, "refunds_shared": false}
	var target_nd: Dictionary = node_map[node_id] as Dictionary
	if target_nd.has("can_unallocate"):
		var ok_ovr: bool = bool(target_nd.get("can_unallocate", false))
		var ref_sh: bool = bool(target_nd.get("refunds_shared", true))
		var cost_ovr: int = int(target_nd.get("respec_cost_lt", _respec_cost_lt(td) if ref_sh else 0)) if ok_ovr else 0
		return {
			"ok": ok_ovr,
			"reason_code": "" if ok_ovr else "would_disconnect",
			"cost_lt": cost_ovr,
			"refunds_shared": ref_sh,
		}
	var cur_rank: int = maxi(0, int(ranks.get(node_id, 0)))
	if cur_rank <= 0:
		return {"ok": false, "reason_code": "not_allocated", "cost_lt": 0, "refunds_shared": false}
	if cur_rank == 1:
		var remain: Dictionary = {}
		for k in ranks:
			var ks: String = str(k)
			if ks != node_id and int(ranks[k]) >= 1:
				remain[ks] = true
		if not remain.is_empty():
			var visited: Dictionary = {}
			var queue: Array[String] = []
			for rid in roots:
				if remain.has(rid) and not visited.has(rid):
					visited[rid] = true
					queue.append(rid)
			var qh: int = 0
			while qh < queue.size():
				var cur: String = queue[qh]
				qh += 1
				for raw_ch in Array(children_map.get(cur, [])):
					var ch: String = str(raw_ch)
					if remain.has(ch) and not visited.has(ch):
						visited[ch] = true
						queue.append(ch)
			if visited.size() < remain.size():
				return {
					"ok": false,
					"reason_code": "would_disconnect",
					"disconnected": remain.size() - visited.size(),
					"cost_lt": 0,
					"refunds_shared": false,
				}
	var spent: int = int(td.get("points_spent", 0))
	if spent <= 0:
		for k in ranks:
			spent += int(ranks[k])
	var free_allow: int = int(td.get("free_allowance", 0))
	var free_rem: int = int(td.get("free_remaining", free_allow))
	var free_spent: int = maxi(0, free_allow - free_rem)
	var refunds_shared: bool = spent > free_spent
	var fee_lt: int = _respec_cost_lt(td) if refunds_shared else 0
	return {
		"ok": true,
		"reason_code": "",
		"cost_lt": fee_lt,
		"refunds_shared": refunds_shared,
	}


func _sync_refund_controls(td: Dictionary, nd: Dictionary, base_r: int) -> void:
	var nid: String = str(nd.get("id", ""))
	if base_r <= 0:
		_respec_hint.visible = false
		_btn_refund.visible = false
		_refund_confirm_box.visible = false
		return
	var chk: Dictionary = _eval_unallocate_step(td, nid)
	if not bool(chk.get("ok", false)):
		_btn_refund.visible = false
		_refund_confirm_box.visible = false
		_respec_hint.visible = true
		_respec_hint.text = _t("ui.dao_do.unallocate_not_leaf")
		_respec_hint.add_theme_color_override("font_color", NOTE_COLOUR)
		return
	var fee_lt: int = int(chk.get("cost_lt", 0))
	var refunds_shared: bool = bool(chk.get("refunds_shared", true))
	var offer_pill: bool = refunds_shared and fee_lt > 0 and _can_offer_respec_pill()
	var hint_s: String = _t(
		"ui.dao_do.unallocate_hint_pill" if offer_pill else "ui.dao_do.unallocate_hint_stones",
		{"p0": fee_lt}
	)
	_respec_hint.visible = true
	_respec_hint.text = hint_s
	_respec_hint.add_theme_color_override("font_color", HINT_COLOUR)
	var is_armed: bool = _armed_refund_node == nid and _selected_node_id == nid
	if is_armed:
		_btn_refund.visible = false
		_refund_confirm_box.visible = true
		var short_nm: String = _short_name(str(nd.get("name", nid)))
		_refund_confirm_lbl.text = _t("ui.dao_do.unallocate_confirm", {"p0": short_nm})
		_btn_refund_stones.text = _t("ui.dao_do.refund_stones_btn", {"p0": fee_lt})
		_btn_refund_stones.disabled = locked
		TooltipLayer.set_tip(_btn_refund_stones, {"title": _t("ui.dao_do.unallocate_node"), "summary": hint_s})
		_btn_refund_pill.visible = offer_pill
		_btn_refund_pill.text = _t("ui.dao_do.refund_pill_btn")
		_btn_refund_pill.disabled = locked
		TooltipLayer.set_tip(_btn_refund_pill, {"title": _t("ui.dao_do.refund_pill_btn"), "summary": hint_s})
		_btn_refund_cancel.text = _t("ui.dao_do.cancel")
	else:
		_refund_confirm_box.visible = false
		_btn_refund.visible = true
		_btn_refund.text = _t("ui.dao_do.unallocate_node")
		_btn_refund.disabled = locked
		TooltipLayer.set_tip(
			_btn_refund,
			{
				"title": _t("ui.dao_do.unallocate_node"),
				"summary": _t("ui.side_tree.locked_while_an_event_waits") if locked else hint_s
			}
		)


func _arm_refund_selected() -> void:
	if locked or _selected_node_id == "":
		return
	_armed_refund_node = _selected_node_id
	_hovered_node_id = ""
	_sync_header_and_inspector()


func _cancel_refund() -> void:
	_armed_refund_node = ""
	_sync_header_and_inspector()


func _commit_refund_selected(use_pill: bool) -> void:
	if locked or _active_tree_id == "" or _selected_node_id == "":
		return
	var tid: String = _active_tree_id
	var nid: String = _selected_node_id
	_armed_refund_node = ""
	_sync_header_and_inspector()
	action_requested.emit("side_tree_unallocate", [tid, nid, use_pill])


static func _apply_refund_btn_style(btn: Button) -> void:
	btn.set_meta(&"keep_custom_style", true)
	var norm := _W.sb(Color("#3A1B16"), Illustrated.CINNABAR, 1, 3, 10.0, 4.0)
	var hov := _W.sb(Color("#4D231C"), Color("#E68B78"), 1, 3, 10.0, 4.0)
	var dis := _W.sb(Color("#241810"), Illustrated.BRASS_DIM, 1, 3, 10.0, 4.0)
	_W.apply_btn_styles(
		btn,
		norm,
		hov,
		norm,
		dis,
		false,
		{"c": Illustrated.BONE, "h": Color("#FFF5E6"), "p": Illustrated.BONE, "d": Color(Illustrated.BONE, 0.55)},
		13,
		hov
	)


func _element_colour(el: String) -> Color:
	var table: Dictionary = ELEMENT_COLOURS_CB if colourblind else ELEMENT_COLOURS
	return table.get(el, Color("#E3C77A"))


static func _bagua_watermark() -> Texture2D:
	if not _bagua_checked:
		_bagua_checked = true
		if ResourceLoader.exists(BAGUA_WATERMARK_PATH):
			_bagua_tex = load(BAGUA_WATERMARK_PATH) as Texture2D
	return _bagua_tex


static func _stat_symbol_for_text(text: String) -> String:
	var low: String = text.to_lower()
	if low.contains("crit") or low.contains("bạo kích"):
		return "sym_crit"
	if low.contains("pierce") or low.contains("penetration") or low.contains("xuyên"):
		return "sym_penetration"
	if low.contains("ward") or low.contains("shield") or low.contains("hộ thuẫn"):
		return "sym_ward"
	if low.contains("speed") or low.contains("tốc"):
		return "sym_speed"
	if low.contains("dodge") or low.contains("evade") or low.contains("né"):
		return "sym_dodge"
	if low.contains("block") or low.contains("def") or low.contains("resist") or low.contains("kháng") or low.contains("phòng"):
		return "sym_def"
	if low.contains("regen") or low.contains("heal") or low.contains("hồi"):
		return "sym_regen"
	if low.contains("hp") or low.contains("health") or low.contains("vitality") or low.contains("khí huyết"):
		return "sym_hp"
	if low.contains("qi") or low.contains("linh lực") or low.contains("spiritual power"):
		return "sym_qi"
	if low.contains("damage") or low.contains("attack") or low.contains("sword") or low.contains("sát thương") or low.contains("công"):
		return "sym_atk"
	return ""


func _decorate_mod_line(raw: String, font_size: int, fallback_elem: String = "") -> String:
	var bb: String = UiSymbols.auto_decorate_line(raw, font_size, false, colourblind)
	if not bb.contains("[img"):
		var sid: String = _stat_symbol_for_text(raw)
		if sid == "" and fallback_elem != "":
			sid = "elem:" + fallback_elem
		if sid != "":
			var ic: String = UiSymbols.bb(sid, UiSymbols.icon_px(font_size), colourblind)
			if ic != "":
				bb = "%s %s" % [ic, bb]
	return bb


func _node_glyph_tex(td: Dictionary, nd: Dictionary) -> Texture2D:
	var k: String = str(nd.get("kind", "minor"))
	var el: String = str(td.get("element", "kim"))
	if k == "root":
		var t_root: Texture2D = UiSymbols.tex("elem:" + el, colourblind)
		return t_root if t_root != null else UiSymbols.tex("sym_dao_mark", colourblind)
	var probe_txt: String = str(nd.get("name", "")) + " " + " ".join(PackedStringArray(Array(nd.get("mod_lines_per_rank", []))))
	var sym: String = _stat_symbol_for_text(probe_txt)
	if sym == "":
		sym = "sym_mastery" if k == "keystone" else ("elem:" + el if el != "" else "sym_dao_mark")
	var t: Texture2D = UiSymbols.tex(sym, colourblind)
	return t if t != null else UiSymbols.tex("elem:" + el, colourblind)


static func _short_name(full_name: String) -> String:
	var idx: int = full_name.find(" (")
	return full_name.substr(0, idx) if idx > 0 else full_name


func _on_graph_hover(node_id: String) -> void:
	if node_id != _hovered_node_id:
		_hovered_node_id = node_id
		if node_id != "":
			graph_interacted.emit()
		_sync_header_and_inspector()
		_graph.queue_redraw()


func _on_graph_click(node_id: String, right_click: bool) -> void:
	graph_interacted.emit()
	if node_id == "":
		return
	_selected_node_id = node_id
	if _armed_refund_node != "" and _armed_refund_node != node_id:
		_armed_refund_node = ""
	if right_click:
		plan_remove_rank(node_id)
		return
	if not plan_add_rank(node_id):
		# If already at max rank due to pending plan, clicking removes one planned rank cleanly
		if _planned_count_for(_active_tree_id, node_id) > 0:
			plan_remove_rank(node_id)
		else:
			_sync_header_and_inspector()
			_graph.queue_redraw()


class _SideTreeCanvas:
	extends Control
	var _owner_view: SideTreeView = null

	func _init(owner_view: SideTreeView) -> void:
		_owner_view = owner_view
		clip_contents = true
		focus_mode = Control.FOCUS_ALL
		mouse_filter = Control.MOUSE_FILTER_STOP
		accessibility_name = (
			_owner_view._t("ui.side_tree.side_tree_node_graph_arrow_keys_select_nodes") if _owner_view != null else ""
		)

	func _node_screen_pos(nd: Dictionary) -> Vector2:
		var is_tight: bool = size.y < 380.0
		var pad_x: float = minf(68.0 if is_tight else 96.0, size.x * 0.08)
		var pad_top: float = 22.0 if is_tight else 38.0
		var pad_bot: float = 28.0 if is_tight else 46.0
		var usable_w: float = maxf(60.0, size.x - pad_x * 2.0)
		var usable_h: float = maxf(60.0, size.y - pad_top - pad_bot)
		return Vector2(pad_x + float(nd.get("x", 0.5)) * usable_w, pad_top + float(nd.get("y", 0.5)) * usable_h)

	func _node_radius(kind: String) -> float:
		var scale_f: float = 0.72 if size.y < 380.0 else 1.0
		match kind:
			"keystone":
				return 24.0 * scale_f
			"notable":
				return 20.0 * scale_f
			"root":
				return 20.0 * scale_f
			_:
				return 17.0 * scale_f

	func _node_at(p: Vector2) -> String:
		if _owner_view == null:
			return ""
		var td: Dictionary = _owner_view.active_tree()
		var best: String = ""
		var best_d: float = INF
		for raw_n in Array(td.get("nodes", [])):
			var nd: Dictionary = raw_n as Dictionary
			var sp: Vector2 = _node_screen_pos(nd)
			var r: float = _node_radius(str(nd.get("kind", "minor"))) + 8.0
			var d: float = sp.distance_to(p)
			if d <= r and d < best_d:
				best_d = d
				best = str(nd.get("id", ""))
		return best

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), SideTreeView.BG_GROUND)
		if _owner_view == null:
			return
		var td: Dictionary = _owner_view.active_tree()
		var center: Vector2 = size * 0.5
		var glow_r: float = minf(size.x, size.y) * 0.55
		var el_col: Color = _owner_view._element_colour(str(td.get("element", "kim")))
		for k in 4:
			draw_circle(center, glow_r * (1.0 - float(k) * 0.18), Color(SideTreeView.BG_GLOW.lerp(el_col, 0.12), 0.12))
		var bagua: Texture2D = SideTreeView._bagua_watermark()
		if bagua != null:
			var bsz: float = minf(size.x, size.y) * 0.78
			draw_texture_rect(
				bagua,
				Rect2(center - Vector2(bsz, bsz) * 0.5, Vector2(bsz, bsz)),
				false,
				Color(1.0, 0.92, 0.72, 0.55)
			)
		draw_rect(Rect2(Vector2.ONE, size - Vector2(2, 2)), Color("#8A6D3B"), false, 2.0)
		if td.is_empty():
			return
		var nodes_a: Array = Array(td.get("nodes", []))
		var pos_map: Dictionary = {}
		var base_ranks: Dictionary = {}
		for raw_n in nodes_a:
			var nd: Dictionary = raw_n as Dictionary
			var nid: String = str(nd.get("id", ""))
			pos_map[nid] = _node_screen_pos(nd)
			base_ranks[nid] = int(nd.get("rank", 0))
		var eff_ranks: Dictionary = _owner_view._effective_ranks(td)
		var tid: String = str(td.get("tree_id", ""))

		# 1. Draw parent -> child links (widened >= 2.5px for Godot 4.7 non-feathered lines)
		for raw_n in nodes_a:
			var nd: Dictionary = raw_n as Dictionary
			var nid: String = str(nd.get("id", ""))
			var child_p: Vector2 = pos_map[nid]
			var cb: int = int(base_ranks.get(nid, 0))
			var ce: int = int(eff_ranks.get(nid, 0))
			for raw_p in Array(nd.get("parents", [])):
				var pid: String = str(raw_p)
				if not pos_map.has(pid):
					continue
				var par_p: Vector2 = pos_map[pid]
				var pb: int = int(base_ranks.get(pid, 0))
				var pe: int = int(eff_ranks.get(pid, 0))
				if cb > 0 and pb > 0:
					draw_line(par_p, child_p, Color(SideTreeView.LINK_OPEN, 0.30), 6.5)
					draw_line(par_p, child_p, SideTreeView.LINK_OPEN, 3.2)
				elif ce > 0 and pe > 0:
					draw_line(par_p, child_p, SideTreeView.LINK_PLAN, 3.2)
				else:
					draw_line(par_p, child_p, SideTreeView.LINK_LOCKED, 2.5)

		# 2. Draw nodes and compact name/rank labels
		var font: Font = get_theme_default_font()
		var is_tight: bool = size.y < 380.0
		var lbl_size: int = 11 if is_tight else 13
		var rank_size: int = 11 if is_tight else 13
		for raw_n in nodes_a:
			var nd: Dictionary = raw_n as Dictionary
			var nid: String = str(nd.get("id", ""))
			var k: String = str(nd.get("kind", "minor"))
			var sp: Vector2 = pos_map[nid]
			var r: float = _node_radius(k)
			var base_r: int = int(base_ranks.get(nid, 0))
			var eff_r: int = int(eff_ranks.get(nid, 0))
			var mr: int = maxi(1, int(nd.get("max_rank", 1)))
			var pl_r: int = _owner_view._planned_count_for(tid, nid)
			var can_add: bool = bool(_owner_view._can_plan_node(td, nid).get("ok", false))
			var is_sel: bool = nid == _owner_view._selected_node_id
			var is_hov: bool = nid == _owner_view._hovered_node_id

			var fill_c: Color = Color("#1B1410")
			var rim_c: Color = Color("#8E7A5B")
			if base_r > 0:
				fill_c = Color("#342415").lerp(el_col, 0.28)
				rim_c = SideTreeView.LINK_OPEN
			elif pl_r > 0:
				fill_c = Color("#1C2C3D")
				rim_c = SideTreeView.LINK_PLAN
			elif can_add:
				fill_c = Color("#261D15")
				rim_c = Color("#D9C58F")

			var is_capstone: bool = bool(nd.get("is_capstone", false)) or k == "keystone"
			if is_capstone:
				draw_circle(sp, r + 13.0, Color("#E6C068", 0.14))
				draw_arc(sp, r + 10.0, 0.0, TAU, 36, Color("#E6C068", 0.24), 2.8)
				draw_arc(sp, r + 5.5, 0.0, TAU, 36, Color("#F5DF99", 0.45), 2.0)

			if base_r > 0 or pl_r > 0:
				draw_circle(sp, r + 5.0, Color(rim_c, 0.24))

			if k in ["root", "keystone", "notable"]:
				var pts := PackedVector2Array()
				var n: int = 4 if k == "root" else (16 if k == "keystone" else 8)
				var rot: float = -PI * 0.5 if k != "notable" else PI / 8.0
				for si in n:
					var ang: float = float(si) * TAU / float(n) + rot
					var rad: float = (r if (si % 2 == 0) else r * 0.78) if k == "keystone" else r
					pts.append(sp + Vector2(cos(ang), sin(ang)) * rad)
				draw_colored_polygon(pts, fill_c)
				pts.append(pts[0])
				draw_polyline(pts, rim_c, 2.6 if k == "notable" else 2.8)
			else:
				draw_circle(sp, r, fill_c)
				draw_arc(sp, r, 0.0, TAU, 28, rim_c, 2.4)

			if is_sel or is_hov:
				draw_arc(sp, r + 5.5, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, 0.95 if is_sel else 0.65), 2.4)

			# Painted elemental / martial glyph centered inside the node circle/polygon
			var glyph_tex: Texture2D = _owner_view._node_glyph_tex(td, nd)
			if glyph_tex != null:
				var gsz: float = r * (1.16 if k == "keystone" else 1.18)
				var gtint: Color = (
					Color.WHITE
					if (base_r > 0 or pl_r > 0)
					else (Color(0.92, 0.87, 0.78, 0.90) if can_add else Color(0.68, 0.62, 0.56, 0.66))
				)
				draw_texture_rect(glyph_tex, Rect2(sp - Vector2(gsz, gsz) * 0.5, Vector2(gsz, gsz)), false, gtint)

			if font != null:
				var rtxt: String = "%d/%d" % [eff_r, mr]
				var rcol: Color = (
					SideTreeView.LINK_PLAN if pl_r > 0 else (Illustrated.BONE if eff_r > 0 else Color("#D6CBB8"))
				)
				var pip_fs: int = maxi(9, rank_size - 2)
				var rsz: Vector2 = font.get_string_size(rtxt, HORIZONTAL_ALIGNMENT_CENTER, -1, pip_fs)
				var pip_w: float = rsz.x + 8.0
				var pip_h: float = rsz.y + 2.0
				var pip_x: float = sp.x + r * 0.34
				var pip_y: float = sp.y + r * 0.34
				var pip_r := Rect2(Vector2(pip_x, pip_y), Vector2(pip_w, pip_h))
				var pip_rim: Color = (
					SideTreeView.LINK_PLAN
					if pl_r > 0
					else (SideTreeView.LINK_OPEN if eff_r > 0 else Color("#8C6B38"))
				)
				draw_rect(pip_r, Color("#140D09", 0.95))
				draw_rect(pip_r, pip_rim, false, 1.2)
				draw_string(
					font,
					Vector2(pip_r.position.x + 4.0, pip_r.position.y + pip_h - 3.0),
					rtxt,
					HORIZONTAL_ALIGNMENT_LEFT,
					-1,
					pip_fs,
					rcol
				)

				var short_lbl: String = SideTreeView._short_name(str(nd.get("name", nid)))
				var max_lbl_w: float = clampf(size.x * 0.17, 134.0, 220.0)
				var lsz: Vector2 = font.get_string_size(short_lbl, HORIZONTAL_ALIGNMENT_CENTER, -1, lbl_size)
				while lsz.x > max_lbl_w and short_lbl.length() > 6:
					short_lbl = short_lbl.substr(0, short_lbl.length() - 2) + "…"
					lsz = font.get_string_size(short_lbl, HORIZONTAL_ALIGNMENT_CENTER, -1, lbl_size)
				var pill_w: float = lsz.x + 10.0
				var pill_h: float = lsz.y + 3.0
				var px: float = clampf(sp.x - pill_w * 0.5, 6.0, maxf(6.0, size.x - pill_w - 6.0))
				var py: float = minf(size.y - pill_h - 3.0, sp.y + r + 8.0)
				# On tight vertical viewports (720p), place top-row keystone label neatly to the right so row 2 stays 100% clear
				if is_tight and k == "keystone":
					px = minf(size.x - pill_w - 8.0, sp.x + r + 8.0)
					py = clampf(sp.y - pill_h * 0.5, 4.0, size.y - pill_h - 4.0)
				draw_rect(Rect2(px, py, pill_w, pill_h), Color(0.06, 0.04, 0.03, 0.90))
				var name_col: Color = (
					SideTreeView.CLASS_COLOURS.get(k, Illustrated.BONE)
					if (eff_r > 0 or can_add or is_sel)
					else Color("#C9B99A")
				)
				draw_string(
					font,
					Vector2(px + 5.0, py + pill_h - 3.5),
					short_lbl,
					HORIZONTAL_ALIGNMENT_LEFT,
					-1,
					lbl_size,
					name_col
				)

	func _gui_input(event: InputEvent) -> void:
		if _owner_view == null:
			return
		if event is InputEventMouseMotion:
			var mm := event as InputEventMouseMotion
			_owner_view._on_graph_hover(_node_at(mm.position))
		elif event is InputEventMouseButton and event.is_pressed():
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
				var hit: String = _node_at(mb.position)
				if hit != "":
					_owner_view._on_graph_click(hit, mb.button_index == MOUSE_BUTTON_RIGHT)
				grab_focus()
				accept_event()
		elif event is InputEventKey and event.is_pressed():
			var ke := event as InputEventKey
			match ke.physical_keycode:
				KEY_LEFT:
					_owner_view.step_selection(Vector2.LEFT)
				KEY_RIGHT:
					_owner_view.step_selection(Vector2.RIGHT)
				KEY_UP:
					_owner_view.step_selection(Vector2.UP)
				KEY_DOWN:
					_owner_view.step_selection(Vector2.DOWN)
				KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_P:
					if _owner_view._selected_node_id != "":
						_owner_view.plan_add_rank(_owner_view._selected_node_id)
				KEY_BACKSPACE, KEY_DELETE:
					if _owner_view._selected_node_id != "":
						_owner_view.plan_remove_rank(_owner_view._selected_node_id)
				_:
					return
			accept_event()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_EXIT and _owner_view != null:
			_owner_view._on_graph_hover("")
