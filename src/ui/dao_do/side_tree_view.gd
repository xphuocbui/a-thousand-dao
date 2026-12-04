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

func _t_dyn(raw: String) -> String:
	return HudReadouts.t_dyn(raw, _loc())

signal plan_changed()
## Emitted when the player clicks/hovers the graph so transient TooltipLayer hover tips close cleanly.
signal graph_interacted()

const BG_GROUND := Color("#090C14")
const BG_GLOW := Color("#161E30")
const BORDER_BRASS := Color("#C9A25A")
const LINK_LOCKED := Color("#5A4E3D")
const LINK_OPEN := Color("#E3B860")
const LINK_PLAN := Color("#9FD3FF")
const CARD_BG := Color(0.11, 0.07, 0.05, 0.96)
const CLASS_COLOURS := {
	"root": Color("#F4F1EA"),
	"minor": Color("#E8D9B5"),
	"notable": Color("#E9C46A"),
	"keystone": Color("#FF8A5C"),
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
	"tho": Color("#C99B4E"),
}
## Red-green colorblind Wood/Fire high-distinction Okabe-Ito swap (`dao-do-view.md`).
const ELEMENT_COLOURS_CB := {
	"kim": Color("#E3C77A"),
	"moc": Color("#56B4E9"),
	"thuy": Color("#4C79C8"),
	"hoa": Color("#E69F00"),
	"tho": Color("#C99B4E"),
}
const ELEMENT_NAMES := {
	"kim": "Metal (Kim)",
	"moc": "Wood (Mộc)",
	"thuy": "Water (Thủy)",
	"hoa": "Fire (Hỏa)",
	"tho": "Earth (Thổ)",
}

var compact: bool = false
var reduced_motion: bool = false
var colourblind: bool = false
var locked: bool = false

var _data: Dictionary = {}
var _trees: Array = []
var _active_tree_id: String = ""
var _selected_node_id: String = ""
var _hovered_node_id: String = ""
## Pending ordered allocations for the active tree: Array[String] of node IDs (+1 rank per entry).
var _plan_tree_id: String = ""
var _plan: Array = []

var _switcher_panel := PanelContainer.new()
var _switcher_title := Label.new()
var _switcher_sub := Label.new()
var _switcher_list := VBoxContainer.new()
var _switcher_count := Label.new()
var _header_title := Label.new()
var _header_sub := Label.new()
var _header_badge := Label.new()
var _graph: _SideTreeCanvas = null
var _inspector := PanelContainer.new()
var _insp_title := Label.new()
var _insp_meta := Label.new()
var _insp_desc := Label.new()
var _insp_mods := VBoxContainer.new()
var _insp_status := Label.new()
var _btn_add_rank := Button.new()
var _btn_sub_rank := Button.new()
var _empty_label := Label.new()


func _init() -> void:
	name = "SideTreeView"
	add_theme_constant_override("separation", 12)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_layout()


func _build_layout() -> void:
	# Left column: Switcher panel listing all cultivated techniques & tree-bearing items
	_switcher_panel.name = "SideTreeSwitcher"
	_switcher_panel.custom_minimum_size = Vector2(276, 0)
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
	_switcher_title.text = _t("ui.side_tree.side_trees")
	_switcher_title.theme_type_variation = &"WoodHeading"
	_switcher_title.add_theme_font_size_override("font_size", 16)
	_switcher_title.add_theme_color_override("font_color", Illustrated.BONE)
	_switcher_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sw_top.add_child(_switcher_title)
	_switcher_count.add_theme_font_size_override("font_size", 15)
	_switcher_count.add_theme_color_override("font_color", STAT_COLOUR)
	sw_top.add_child(_switcher_count)

	_switcher_sub.text = _t("ui.side_tree.cultivation_techniques_tree_bearing_items")
	_switcher_sub.add_theme_font_size_override("font_size", 14)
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

	_switcher_list.name = "SideTreeList"
	_switcher_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_switcher_list.add_theme_constant_override("separation", 6)
	sw_scroll.add_child(_switcher_list)

	# Right column: Tree header + Graph canvas + Bottom node inspector
	var right := VBoxContainer.new()
	right.name = "SideTreeBoard"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	add_child(right)

	var hdr_plate := PanelContainer.new()
	hdr_plate.name = "SideTreeHeader"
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
	_header_title.add_theme_font_size_override("font_size", 18)
	_header_title.add_theme_color_override("font_color", Illustrated.BONE)
	hdr_left.add_child(_header_title)
	_header_sub.add_theme_font_size_override("font_size", 14)
	_header_sub.add_theme_color_override("font_color", NOTE_COLOUR)
	hdr_left.add_child(_header_sub)
	_header_badge.add_theme_font_size_override("font_size", 16)
	_header_badge.add_theme_color_override("font_color", STAT_COLOUR)
	_header_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hdr_row.add_child(_header_badge)

	_graph = _SideTreeCanvas.new(self)
	_graph.name = "SideTreeGraph"
	_graph.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_graph.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_graph)

	_empty_label.name = "SideTreeEmpty"
	_empty_label.text = _t("ui.side_tree.no_side_trees_unlocked_yet_learn_a_cultivati")
	_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty_label.add_theme_font_size_override("font_size", 17)
	_empty_label.add_theme_color_override("font_color", NOTE_COLOUR)
	_empty_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_empty_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_empty_label.visible = false
	_graph.add_child(_empty_label)

	# Bottom Node Detail Card (AccessKit LIVE_POLITE, >= 4.5:1 contrast)
	_inspector.name = "SideTreeInspector"
	_inspector.accessibility_live = AccessibilityServer.LIVE_POLITE
	var insp_sb := StyleBoxFlat.new()
	insp_sb.bg_color = CARD_BG
	insp_sb.border_color = BORDER_BRASS
	insp_sb.set_border_width_all(2)
	insp_sb.set_corner_radius_all(3)
	insp_sb.content_margin_left = 12.0
	insp_sb.content_margin_right = 12.0
	insp_sb.content_margin_top = 8.0
	insp_sb.content_margin_bottom = 8.0
	_inspector.add_theme_stylebox_override(&"panel", insp_sb)
	right.add_child(_inspector)

	var insp_row := HBoxContainer.new()
	insp_row.add_theme_constant_override("separation", 16)
	_inspector.add_child(insp_row)

	var col_info := VBoxContainer.new()
	col_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_info.add_theme_constant_override("separation", 2)
	insp_row.add_child(col_info)
	_insp_title.add_theme_font_size_override("font_size", 18)
	_insp_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col_info.add_child(_insp_title)
	_insp_meta.add_theme_font_size_override("font_size", 15)
	_insp_meta.add_theme_color_override("font_color", AFFINITY_COLOUR)
	col_info.add_child(_insp_meta)
	_insp_desc.add_theme_font_size_override("font_size", 15)
	_insp_desc.add_theme_color_override("font_color", NOTE_COLOUR)
	_insp_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col_info.add_child(_insp_desc)

	var vsep1 := VSeparator.new()
	insp_row.add_child(vsep1)

	_insp_mods.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_insp_mods.add_theme_constant_override("separation", 2)
	insp_row.add_child(_insp_mods)

	var vsep2 := VSeparator.new()
	insp_row.add_child(vsep2)

	var col_act := VBoxContainer.new()
	col_act.custom_minimum_size = Vector2(215, 0)
	col_act.add_theme_constant_override("separation", 6)
	insp_row.add_child(col_act)
	_insp_status.add_theme_font_size_override("font_size", 15)
	_insp_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col_act.add_child(_insp_status)

	var act_btns := HBoxContainer.new()
	act_btns.add_theme_constant_override("separation", 8)
	col_act.add_child(act_btns)
	_btn_add_rank.name = "SideTreeAddRank"
	_btn_add_rank.text = _t("ui.side_tree.n_1_rank")
	_btn_add_rank.custom_minimum_size = Vector2(96, 34)
	_btn_add_rank.pressed.connect(func(): if _selected_node_id != "": plan_add_rank(_selected_node_id))
	TooltipLayer.set_tip(_btn_add_rank, {"title": _t("ui.side_tree.plan_1_rank"), "summary": _t("ui.side_tree.queues_one_rank_upgrade_on_the_selected_node")})
	act_btns.add_child(_btn_add_rank)

	_btn_sub_rank.name = "SideTreeSubRank"
	_btn_sub_rank.text = _t("ui.side_tree.n_1_planned")
	_btn_sub_rank.custom_minimum_size = Vector2(104, 34)
	_btn_sub_rank.pressed.connect(func(): if _selected_node_id != "": plan_remove_rank(_selected_node_id))
	TooltipLayer.set_tip(_btn_sub_rank, {"title": _t("ui.side_tree.remove_planned_rank"), "summary": _t("ui.side_tree.removes_the_latest_planned_rank_on_this_node")})
	act_btns.add_child(_btn_sub_rank)


## Refreshes static Side-Trees chrome labels and button tooltips in place for the active [Loc].
func refresh_chrome_locale() -> void:
	_switcher_title.text = _t("ui.side_tree.side_trees")
	_switcher_sub.text = _t("ui.side_tree.cultivation_techniques_tree_bearing_items")
	_empty_label.text = _t("ui.side_tree.no_side_trees_unlocked_yet_learn_a_cultivati")
	_btn_add_rank.text = _t("ui.side_tree.n_1_rank")
	TooltipLayer.set_tip(_btn_add_rank, {"title": _t("ui.side_tree.plan_1_rank"), "summary": _t("ui.side_tree.queues_one_rank_upgrade_on_the_selected_node")})
	_btn_sub_rank.text = _t("ui.side_tree.n_1_planned")
	TooltipLayer.set_tip(_btn_sub_rank, {"title": _t("ui.side_tree.remove_planned_rank"), "summary": _t("ui.side_tree.removes_the_latest_planned_rank_on_this_node")})


## Refreshes static chrome, switcher, header, inspector, and graph canvas on [signal Loc.locale_changed].
func refresh_locale() -> void:
	refresh_chrome_locale()
	if not _data.is_empty():
		_rebuild_switcher()
		_sync_header_and_inspector()
		if _graph != null:
			_graph.queue_redraw()


## Refreshes the view from [param side_data] (output of [method GameQuery.side_trees]).
func set_view(side_data: Dictionary, is_locked: bool) -> void:
	refresh_chrome_locale()
	_data = side_data.duplicate(true)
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


## Selects side tree [param tree_id] (clears pending plan only if user explicitly discarded).
func select_tree(tree_id: String) -> void:
	if tree_id == _active_tree_id:
		return
	_active_tree_id = tree_id
	var td: Dictionary = active_tree()
	var nodes_a: Array = Array(td.get("nodes", []))
	_selected_node_id = str((nodes_a[0] as Dictionary).get("id", "")) if not nodes_a.is_empty() else ""
	_hovered_node_id = ""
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


## Clears the pending side-tree plan.
func reset_plan() -> void:
	_plan.clear()
	_plan_tree_id = ""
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
	for c in _switcher_list.get_children():
		_switcher_list.remove_child(c)
		c.queue_free()
	_switcher_count.text = "(%d)" % _trees.size()
	if _trees.is_empty():
		var none := Label.new()
		none.text = _t("ui.side_tree.no_cultivated_techniques_or_tree_bearing_ite")
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		none.add_theme_font_size_override("font_size", 15)
		none.add_theme_color_override("font_color", NOTE_COLOUR)
		_switcher_list.add_child(none)
		return
	for i in _trees.size():
		var td: Dictionary = _trees[i] as Dictionary
		var tid: String = str(td.get("tree_id", ""))
		var is_sel: bool = (tid == _active_tree_id)
		var spent: int = int(td.get("points_spent", 0))
		var max_p: int = int(td.get("max_points", 0))
		var planned_n: int = _plan.size() if _plan_tree_id == tid else 0
		var btn := Button.new()
		btn.name = "SideTreeBtn_%d" % i
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.custom_minimum_size = Vector2(0, 56)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var kind_tag: String = str(td.get("badge", "Technique" if str(td.get("kind", "")) == "technique" else "Item"))
		var pts_tag: String = "%d/%d pts" % [spent, max_p] + ((" (+%d)" % planned_n) if planned_n > 0 else "")
		btn.text = "%s\n%s · %s" % [str(td.get("name", tid)), kind_tag, pts_tag]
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
		btn.add_theme_color_override(&"font_color", Illustrated.BONE)
		btn.add_theme_color_override(&"font_hover_color", Illustrated.BONE)
		btn.accessibility_name = "%s, %s, %s" % [str(td.get("name", tid)), kind_tag, pts_tag]
		TooltipLayer.set_tip(btn, {
			"title": str(td.get("name", tid)),
			"fact": "%s · %s" % [kind_tag, pts_tag],
			"summary": str(td.get("subtitle", "")),
		})
		btn.pressed.connect(select_tree.bind(tid))
		_switcher_list.add_child(btn)


func _sync_header_and_inspector() -> void:
	var td: Dictionary = active_tree()
	if td.is_empty():
		_header_title.text = _t("ui.side_tree.no_side_tree_selected")
		_header_sub.text = _t("ui.side_tree.cultivation_techniques_and_tree_bearing_item")
		_header_badge.text = ""
		_empty_label.visible = true
		_inspector.visible = false
		return
	_empty_label.visible = false
	_inspector.visible = true
	var tid: String = str(td.get("tree_id", ""))
	var el: String = str(td.get("element", "kim"))
	var el_lbl: String = str(ELEMENT_NAMES.get(el, el.capitalize()))
	var spent: int = int(td.get("points_spent", 0))
	var max_p: int = int(td.get("max_points", 0))
	var pl_n: int = _plan.size() if _plan_tree_id == tid else 0
	_header_title.text = "%s  —  %s" % [str(td.get("name", "")), str(td.get("template_title", ""))]
	_header_sub.text = "%s  ·  %s" % [str(td.get("badge", "")), str(td.get("subtitle", ""))]
	_header_badge.text = "%s  ·  %d/%d pts%s" % [el_lbl, spent, max_p, (" (+%d planned)" % pl_n) if pl_n > 0 else ""]
	_header_badge.add_theme_color_override("font_color", _element_colour(el))

	var inspect_id: String = _hovered_node_id if _hovered_node_id != "" else _selected_node_id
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
	var kind_word: String = {"root": _t("ui.side_tree.root"), "minor": _t("ui.side_tree.minor"), "notable": _t("ui.dao_do.notable"), "keystone": _t("ui.dao_do.keystone")}.get(k, k.capitalize())
	_insp_meta.text = "%s  ·  Rank %d / %d%s" % [kind_word, base_r, mr, ("  (Planned: %d/%d)" % [eff_r, mr]) if pl_r > 0 else ""]
	_insp_desc.text = str(nd.get("desc", ""))

	for ch in _insp_mods.get_children():
		_insp_mods.remove_child(ch)
		ch.queue_free()
	var per_lines: Array = Array(nd.get("mod_lines_per_rank", []))
	var hdr_m := Label.new()
	hdr_m.text = _t("ui.side_tree.per_rank") if mr > 1 else _t("ui.side_tree.bonus")
	hdr_m.add_theme_font_size_override("font_size", 14)
	hdr_m.add_theme_color_override("font_color", HINT_COLOUR)
	_insp_mods.add_child(hdr_m)
	for line in per_lines:
		var ml := Label.new()
		ml.text = "  " + str(line)
		ml.add_theme_font_size_override("font_size", 15)
		ml.add_theme_color_override("font_color", STAT_COLOUR)
		ml.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_insp_mods.add_child(ml)
	var active_lines: Array = Array(nd.get("mod_lines_active", []))
	if base_r > 0 and not active_lines.is_empty():
		var act_l := Label.new()
		act_l.text = _t("ui.side_tree.active_r", {"p0": base_r, "p1": ", ".join(PackedStringArray(active_lines))})
		act_l.add_theme_font_size_override("font_size", 14)
		act_l.add_theme_color_override("font_color", AFFINITY_COLOUR)
		act_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_insp_mods.add_child(act_l)

	var check: Dictionary = _can_plan_node(td, nid)
	var can_add: bool = not locked and bool(check.get("ok", false))
	var can_sub: bool = not locked and pl_r > 0
	_btn_add_rank.disabled = not can_add
	_btn_sub_rank.disabled = not can_sub
	if locked:
		_insp_status.text = _t("ui.side_tree.locked_while_an_event_waits")
		_insp_status.add_theme_color_override("font_color", ERR_COLOUR)
	elif can_add:
		_insp_status.text = _t("ui.side_tree.click_node_or_press_enter_1_rank_1_shared_pt")
		_insp_status.add_theme_color_override("font_color", HINT_COLOUR)
	elif eff_r >= mr:
		_insp_status.text = _t("ui.side_tree.maximum_rank", {"p0": eff_r, "p1": mr})
		_insp_status.add_theme_color_override("font_color", AFFINITY_COLOUR)
	else:
		_insp_status.text = "✗ " + str(check.get("reason", ""))
		_insp_status.add_theme_color_override("font_color", ERR_COLOUR)

	_inspector.accessibility_name = "%s. %s. %s. %s" % [_insp_title.text, _insp_meta.text, ", ".join(PackedStringArray(per_lines)), _insp_status.text]


func _element_colour(el: String) -> Color:
	var table: Dictionary = ELEMENT_COLOURS_CB if colourblind else ELEMENT_COLOURS
	return table.get(el, Color("#E3C77A"))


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


class _SideTreeCanvas extends Control:
	var _owner_view: SideTreeView = null

	func _init(owner_view: SideTreeView) -> void:
		_owner_view = owner_view
		clip_contents = true
		focus_mode = Control.FOCUS_ALL
		mouse_filter = Control.MOUSE_FILTER_STOP
		accessibility_name = _owner_view._t("ui.side_tree.side_tree_node_graph_arrow_keys_select_nodes") if _owner_view != null else ""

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
			var is_sel: bool = (nid == _owner_view._selected_node_id)
			var is_hov: bool = (nid == _owner_view._hovered_node_id)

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

			if base_r > 0 or pl_r > 0:
				draw_circle(sp, r + 5.0, Color(rim_c, 0.24))

			if k == "root":
				var pts := PackedVector2Array([sp + Vector2(0, -r), sp + Vector2(r, 0), sp + Vector2(0, r), sp + Vector2(-r, 0)])
				draw_colored_polygon(pts, fill_c)
				draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), rim_c, 2.8)
			elif k == "keystone":
				var star := PackedVector2Array()
				for si in 16:
					var ang: float = float(si) * TAU / 16.0 - PI * 0.5
					var rad: float = r if (si % 2 == 0) else r * 0.78
					star.append(sp + Vector2(cos(ang), sin(ang)) * rad)
				draw_colored_polygon(star, fill_c)
				star.append(star[0])
				draw_polyline(star, rim_c, 2.8)
			elif k == "notable":
				var oct := PackedVector2Array()
				for oi in 8:
					var ang: float = float(oi) * TAU / 8.0 + PI / 8.0
					oct.append(sp + Vector2(cos(ang), sin(ang)) * r)
				draw_colored_polygon(oct, fill_c)
				oct.append(oct[0])
				draw_polyline(oct, rim_c, 2.6)
			else:
				draw_circle(sp, r, fill_c)
				draw_arc(sp, r, 0.0, TAU, 28, rim_c, 2.4)

			if is_sel or is_hov:
				draw_arc(sp, r + 5.5, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, 0.95 if is_sel else 0.65), 2.4)

			if font != null:
				var rtxt: String = "%d/%d" % [eff_r, mr]
				var rcol: Color = SideTreeView.LINK_PLAN if pl_r > 0 else (Illustrated.BONE if eff_r > 0 else Color("#D6CBB8"))
				var rsz: Vector2 = font.get_string_size(rtxt, HORIZONTAL_ALIGNMENT_CENTER, -1, rank_size)
				draw_string(font, Vector2(sp.x - rsz.x * 0.5, sp.y + rsz.y * 0.30), rtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, rank_size, rcol)

				var short_lbl: String = SideTreeView._short_name(str(nd.get("name", nid)))
				var max_lbl_w: float = clampf(size.x * 0.17, 134.0, 220.0)
				var lsz: Vector2 = font.get_string_size(short_lbl, HORIZONTAL_ALIGNMENT_CENTER, -1, lbl_size)
				while lsz.x > max_lbl_w and short_lbl.length() > 6:
					short_lbl = short_lbl.substr(0, short_lbl.length() - 2) + "…"
					lsz = font.get_string_size(short_lbl, HORIZONTAL_ALIGNMENT_CENTER, -1, lbl_size)
				var pill_w: float = lsz.x + 10.0
				var pill_h: float = lsz.y + 3.0
				var px: float = clampf(sp.x - pill_w * 0.5, 6.0, maxf(6.0, size.x - pill_w - 6.0))
				var py: float = minf(size.y - pill_h - 3.0, sp.y + r + 3.0)
				# On tight vertical viewports (720p), place top-row keystone label neatly to the right so row 2 stays 100% clear
				if is_tight and k == "keystone":
					px = minf(size.x - pill_w - 8.0, sp.x + r + 8.0)
					py = clampf(sp.y - pill_h * 0.5, 4.0, size.y - pill_h - 4.0)
				draw_rect(Rect2(px, py, pill_w, pill_h), Color(0.06, 0.04, 0.03, 0.90))
				var name_col: Color = SideTreeView.CLASS_COLOURS.get(k, Illustrated.BONE) if (eff_r > 0 or can_add or is_sel) else Color("#C9B99A")
				draw_string(font, Vector2(px + 5.0, py + pill_h - 3.5), short_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, lbl_size, name_col)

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
