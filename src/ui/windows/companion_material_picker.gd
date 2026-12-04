class_name CompanionMaterialPicker
extends PanelContainer
## Reusable Z7 Decision Window Multi-Item Material Picker for Spirit Beast Advancement
## (`advance_beast`) and Spirit Insect Devouring Evolution (`evolve_swarm`)
## (design/ux/beasts-window.md §5.2 Wireframe C, §5.4–5.5, §7.2–7.3, AC-BW-02, AC-BW-08).
##
## Strictly stateless presentation control (ADR-0006): holds zero GameSession or WorldDB
## references; receives a pure-peek [method GameQuery.companion_materials] deep copy and emits
## [signal committed] with `material_selection: Array[{id: String, qty: int}]` or [signal cancelled].
## Uses [TooltipLayer.set_tip] exclusively (zero built-in `tooltip_text`, ADR-0005),
## `ScrollContainer.SCROLL_MODE_SHOW_NEVER`, `context_menu_enabled = false` on text/numeric inputs,
## foundation [TextNorm.fold] search, and Godot 4.7.1 [enum AccessibilityServer.AccessibilityLiveMode].

## Player confirmed the material selection (`target_kind`: "beast" | "colony").
## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
var loc: Loc = null

func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()

func _t(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	var l: Loc = _loc()
	return l.t(key, params, ctx) if l != null else key

func _t_dyn(raw: String) -> String:
	return HudReadouts.t_dyn(raw, _loc())

signal committed(target_kind: String, target_id: String, material_selection: Array)
## Player cancelled or pressed Esc.
signal cancelled

const _RefiningWindow := preload("res://src/ui/windows/refining_window.gd")

const PILL_CINNABAR := Color("#84191B")
const PILL_JADE := Color("#14523B")
const PILL_LAPIS := Color("#1F4580")
const PILL_GILT := Color("#5E4316")
const PILL_WOOD := Color("#2A1A12")

## Optional layout width override (<= 0 reads viewport width); used by tests and layout checks.
var layout_w: float = 0.0
## Reduced motion flag (also checks DisplayServer.accessibility_should_reduce_animation() == 1).
var reduced_motion: bool = false
## Colourblind swap palette flag (PlayerSettings.colourblind == "red_green").
var colourblind: bool = false
## True while a BackgroundCall job runs or actions are locked.
var busy: bool = false

var _data: Dictionary = {}
var _context: Dictionary = {}
var _selected: Dictionary = {}        # item_id -> qty: int
var _opener: Control = null
var _search_text: String = ""
var _spin_edit_active: SpinBox = null

var _title_lbl := Label.new()
var _sub_lbl := Label.new()
var _req_box := VBoxContainer.new()
var _bar: ProgressBar = null
var _bar_lbl := Label.new()
var _search := LineEdit.new()
var _search_lbl := Label.new()
var _list_scroll := ScrollContainer.new()
var _list_box := VBoxContainer.new()
var _preview_box := VBoxContainer.new()
var _cancel_btn := Button.new()
var _commit_btn := Button.new()
var _row_controls: Dictionary = {}    # item_id -> {row, check, spin, sub, search_folded, eligible}


func _init() -> void:
	visible = false
	name = "CompanionMaterialPicker"
	theme_type_variation = &"WindowPanel"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_shell()


## Computes canonical Z7 modal width: clamp(int(0.40 * w), min(480, w - 32), 768).
static func modal_width_for(viewport_w: int) -> int:
	var w: int = maxi(320, viewport_w)
	var min_w: int = mini(480, maxi(280, w - 32))
	var raw_w: int = int(floor(0.40 * float(w)))
	return clampi(raw_w, min_w, 768)


## True when Reduced Motion is active via settings or OS tri-state query (`== 1`, Godot 4.7.1).
func is_reduced_motion() -> bool:
	return reduced_motion or DisplayServer.accessibility_should_reduce_animation() == 1


## Opens the picker for [param materials_data] (`GameQuery.companion_materials`) and optional
## display [param ctx] (`{name, realm_from, realm_to, current_count, purse_lt, locked, focus_low, ...}`).
## Focuses `[Cancel]` immediately; closing returns focus to [param opener].
func open_picker(materials_data: Dictionary, ctx: Dictionary = {}, opener: Control = null) -> void:
	_data = materials_data.duplicate(true)
	_context = ctx.duplicate(true)
	_selected.clear()
	_search_text = ""
	_spin_edit_active = null
	_opener = opener
	_search.text = ""
	_apply_size()
	_populate()
	visible = true
	_focus_later(_cancel_btn)


## Refreshes localized chrome, rows, and outcome preview in place on [signal Loc.locale_changed] while preserving selection.
func refresh_locale(fresh_data: Dictionary = {}) -> void:
	if not fresh_data.is_empty():
		_data = fresh_data.duplicate(true)
	_search_lbl.text = _t("ui.mat_pick.eligible_inventory")
	_search.placeholder_text = _t("ui.mat_pick.search_materials_ctrl_f")
	_search.accessibility_name = _t("ui.mat_pick.search_eligible_materials")
	_cancel_btn.text = _t("ui.dao_do.cancel")
	_cancel_btn.accessibility_name = _t("ui.mat_pick.cancel_and_close_material_picker")
	if not _data.is_empty():
		_populate()
		_apply_search_filter()


## Closes the picker without committing and restores focus to the launching control.
func close_picker(emit_cancel: bool = true) -> void:
	if not visible:
		return
	visible = false
	_spin_edit_active = null
	var back: Control = _opener
	_opener = null
	if back != null and is_instance_valid(back) and back.is_inside_tree() and back.is_visible_in_tree():
		_focus_later(back)
	if emit_cancel:
		cancelled.emit()


## Updates busy state (disables commit while a BackgroundCall runs).
func set_busy(on: bool) -> void:
	busy = on
	if visible:
		_sync_totals()


## Returns the currently chosen material_selection payload: `Array[{id: String, qty: int}]`.
func current_selection() -> Array:
	var out: Array = []
	var ids: Array = _selected.keys()
	ids.sort()
	for raw_id in ids:
		var q: int = int(_selected.get(raw_id, 0))
		if q > 0:
			out.append({"id": str(raw_id), "qty": q})
	return out


## Returns the running selected credit value (materials at base_value, herbs at herb_credit).
func selected_credit_value() -> int:
	var total: int = 0
	for raw_it in Array(_data.get("items", [])):
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		var iid: String = str(it.get("id", ""))
		var q: int = int(_selected.get(iid, 0))
		if q > 0:
			total += q * int(it.get("credit_value", 1))
	return total


## True when at least one selected material satisfies `is_beast_catalyst` (`resource_kind == "beast"`).
func has_selected_beast_catalyst() -> bool:
	for raw_it in Array(_data.get("items", [])):
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		var iid: String = str(it.get("id", ""))
		if int(_selected.get(iid, 0)) > 0 and bool(it.get("is_beast_catalyst", false)):
			return true
	return false


## Sets quantity [param qty] for item [param item_id] programmatically (used by UI and tests).
func set_item_qty(item_id: String, qty: int) -> void:
	if not _row_controls.has(item_id):
		return
	var rc: Dictionary = _row_controls[item_id]
	if not bool(rc.get("eligible", false)):
		return
	var max_q: int = int(rc.get("max_qty", 0))
	var clamped: int = clampi(qty, 0, max_q)
	if clamped > 0:
		_selected[item_id] = clamped
	else:
		_selected.erase(item_id)
	var cb: CheckBox = rc.get("check") as CheckBox
	var sp: SpinBox = rc.get("spin") as SpinBox
	if cb != null:
		cb.set_pressed_no_signal(clamped > 0)
	if sp != null and int(sp.value) != clamped:
		sp.set_value_no_signal(float(clamped))
	var sub: Label = rc.get("sub") as Label
	if sub != null:
		sub.text = "= %s" % HudReadouts.stones_text(float(clamped * int(rc.get("credit_value", 1))))
	_sync_totals()


## Applies search query [param text] via foundation [TextNorm.fold] (diacritic-folded).
func set_search_query(text: String) -> void:
	_search_text = text
	if _search.text != text:
		_search.text = text
	_apply_search_filter()


## Returns the search LineEdit (for focus & keyboard tests).
func search_input() -> LineEdit:
	return _search


## Returns the Cancel button (initial focus target).
func cancel_button() -> Button:
	return _cancel_btn


## Returns the primary cinnabar Commit button.
func commit_button() -> Button:
	return _commit_btn


## Returns visible item row IDs after applying the current search filter (for tests).
func visible_item_ids() -> Array:
	var out: Array = []
	for raw_id in _row_controls.keys():
		var rc: Dictionary = _row_controls[raw_id]
		var row_node: Control = rc.get("row") as Control
		if row_node != null and row_node.visible:
			out.append(str(raw_id))
	return out


## Handles Esc strictly one layer at a time: active text/SpinBox edit -> cancel modal.
func handle_escape() -> bool:
	if not visible:
		return false
	var owner_ctl: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	if _spin_edit_active != null and is_instance_valid(_spin_edit_active):
		var sp := _spin_edit_active
		_spin_edit_active = null
		sp.get_line_edit().release_focus()
		sp.grab_focus()
		return true
	if owner_ctl != null and (owner_ctl == _search or owner_ctl is LineEdit or owner_ctl is TextEdit):
		if _search.text != "" and owner_ctl == _search:
			set_search_query("")
			return true
		owner_ctl.release_focus()
		_cancel_btn.grab_focus()
		return true
	close_picker(true)
	return true


func _ready() -> void:
	if get_viewport() != null and not get_viewport().size_changed.is_connected(_apply_size):
		get_viewport().size_changed.connect(_apply_size)


func _apply_size() -> void:
	var vw: float = layout_w
	if vw <= 0.0 and is_inside_tree():
		vw = get_viewport_rect().size.x
	if vw <= 0.0:
		vw = 1280.0
	var vh: float = get_viewport_rect().size.y if is_inside_tree() else 720.0
	if vh <= 0.0:
		vh = 720.0
	var mw: int = modal_width_for(int(vw))
	custom_minimum_size = Vector2(float(mw), 0.0)
	var list_h: float = clampf(vh * 0.20, 112.0, 210.0)
	_list_scroll.custom_minimum_size = Vector2(float(mw - 44), list_h)
	var is_short: bool = vh <= 760.0
	var root_box: VBoxContainer = find_child("PickerRoot", false, false) as VBoxContainer
	if root_box != null:
		root_box.add_theme_constant_override(&"separation", 5 if is_short else 8)
	_cancel_btn.custom_minimum_size = Vector2(110, 34 if is_short else 44)
	_commit_btn.custom_minimum_size = Vector2(180, 34 if is_short else 44)


func _build_shell() -> void:
	var root := VBoxContainer.new()
	root.name = "PickerRoot"
	root.add_theme_constant_override(&"separation", 8)
	add_child(root)

	_title_lbl.name = "PickerTitle"
	_title_lbl.theme_type_variation = &"HeadingLabel"
	_title_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(_title_lbl)

	_sub_lbl.name = "SpendsSeasonBanner"
	_sub_lbl.theme_type_variation = &"RowLabel"
	_sub_lbl.add_theme_color_override(&"font_color", Illustrated.CINNABAR)
	_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(_sub_lbl)

	var top_rule := ColorRect.new()
	top_rule.color = Illustrated.BRASS_DIM
	top_rule.custom_minimum_size = Vector2(0, 1)
	top_rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top_rule)

	_req_box.name = "RequirementsBox"
	_req_box.add_theme_constant_override(&"separation", 4)
	root.add_child(_req_box)

	var bar_row := VBoxContainer.new()
	bar_row.name = "ValueBarBox"
	bar_row.add_theme_constant_override(&"separation", 3)
	root.add_child(bar_row)
	_bar = Illustrated.gauge(0.0, Illustrated.BRASS, 14.0)
	_bar.name = "ValueProgressBar"
	bar_row.add_child(_bar)
	_bar_lbl.name = "ValueProgressLabel"
	_bar_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bar_lbl.accessibility_live = AccessibilityServer.LIVE_POLITE
	bar_row.add_child(_bar_lbl)

	var search_row := HBoxContainer.new()
	search_row.add_theme_constant_override(&"separation", 6)
	root.add_child(search_row)
	_search_lbl.text = _t("ui.mat_pick.eligible_inventory")
	_search_lbl.theme_type_variation = &"RowLabel"
	_search_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	search_row.add_child(_search_lbl)
	_search.name = "MaterialSearch"
	_search.placeholder_text = _t("ui.mat_pick.search_materials_ctrl_f")
	_search.accessibility_name = _t("ui.mat_pick.search_eligible_materials")
	_search.context_menu_enabled = false
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.text_changed.connect(func(t: String):
		_search_text = t
		_apply_search_filter())
	search_row.add_child(_search)

	var well := PanelContainer.new()
	well.name = "InventoryWell"
	well.add_theme_stylebox_override(&"panel", Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.72), 1, 6.0, 2))
	well.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(well)

	_list_scroll.name = "MaterialListScroll"
	_list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_list_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_list_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	well.add_child(_list_scroll)

	_list_box.name = "MaterialList"
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override(&"separation", 4)
	_list_scroll.add_child(_list_box)

	var prev_well := PanelContainer.new()
	prev_well.name = "OutcomePreviewWell"
	prev_well.add_theme_stylebox_override(&"panel", Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.72), 1, 8.0, 2))
	prev_well.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(prev_well)
	_preview_box.name = "OutcomePreviewBox"
	_preview_box.add_theme_constant_override(&"separation", 4)
	prev_well.add_child(_preview_box)

	var foot_rule := ColorRect.new()
	foot_rule.color = Color(Illustrated.BRASS_DIM, 0.6)
	foot_rule.custom_minimum_size = Vector2(0, 1)
	foot_rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(foot_rule)

	var foot := HBoxContainer.new()
	foot.name = "PickerFooter"
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_theme_constant_override(&"separation", 10)
	root.add_child(foot)

	_cancel_btn.name = "CancelButton"
	_cancel_btn.text = _t("ui.dao_do.cancel")
	_cancel_btn.custom_minimum_size = Vector2(120, 44)
	_cancel_btn.accessibility_name = _t("ui.mat_pick.cancel_and_close_material_picker")
	_cancel_btn.pressed.connect(func(): close_picker(true))
	foot.add_child(_cancel_btn)

	_commit_btn.name = "CommitButton"
	_commit_btn.text = _t("ui.mat_pick.advance_realm")
	_commit_btn.theme_type_variation = &"CommitButton"
	_commit_btn.custom_minimum_size = Vector2(190, 44)
	_commit_btn.pressed.connect(_on_commit_pressed)
	foot.add_child(_commit_btn)


func _populate() -> void:
	for box in [_req_box, _list_box, _preview_box]:
		for c in (box as Control).get_children():
			box.remove_child(c)
			c.queue_free()
	_row_controls.clear()

	var tkind: String = str(_data.get("target_kind", "beast"))
	var is_beast: bool = tkind == "beast"
	var tname: String = str(_context.get("name", _data.get("target_id", "")))
	var from_s: String = str(_context.get("from_label", ""))
	var to_s: String = str(_context.get("to_label", ""))
	var trans_s: String = (" (%s → %s)" % [from_s, to_s]) if (from_s != "" and to_s != "") else ""

	var custom_title: String = str(_context.get("title", "")).strip_edges()
	if is_beast:
		_title_lbl.text = custom_title if custom_title != "" else (_t("ui.mat_pick.beast_advancement_thu_ot_pha", {"p0": tname, "p1": trans_s}))
		_commit_btn.text = _t("ui.mat_pick.advance_realm")
	else:
		_title_lbl.text = custom_title if custom_title != "" else (_t("ui.mat_pick.devouring_evolution_thon_phe_tien_hoa", {"p0": tname, "p1": trans_s}))
		_commit_btn.text = _t("ui.mat_pick.devouring_evolution")

	var fuel: int = int(_data.get("fuel_lt", 0))
	_sub_lbl.text = _t("ui.mat_pick.spends_1_season_fuel_linh_thach_craft_fuel", {"p0": HudReadouts.stones_text(float(fuel))})

	# Requirements strip
	var min_r: int = int(_data.get("min_rarity", 1))
	var rword: String = RosewoodTheme.RARITY_WORDS[clampi(min_r - 1, 0, RosewoodTheme.RARITY_WORDS.size() - 1)]
	var req_flow := HFlowContainer.new()
	req_flow.name = "ReqBadges"
	req_flow.add_theme_constant_override(&"h_separation", 8)
	req_flow.add_theme_constant_override(&"v_separation", 4)
	_req_box.add_child(req_flow)

	var min_pill := _make_pill(_t("ui.mat_pick.min_rarity_itemrarity", {"p0": min_r, "p1": rword}), PILL_LAPIS)
	min_pill.name = "MinRarityPill"
	req_flow.add_child(min_pill)

	if bool(_data.get("needs_beast_catalyst", false)):
		var cat_pill := _make_pill(_t("ui.mat_pick.needs_1_beast_material_resource_kind_beast"), PILL_CINNABAR)
		cat_pill.name = "CatalystCheckPill"
		req_flow.add_child(cat_pill)

	var excl_note := Label.new()
	excl_note.text = _t("ui.mat_pick.excludes_linh_thach_khoang_bound_reserved_pl")
	excl_note.add_theme_font_size_override(&"font_size", 13)
	excl_note.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.78))
	excl_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_req_box.add_child(excl_note)

	# Eligible & ineligible items
	var items: Array = Array(_data.get("items", []))
	var any_eligible: bool = false
	for raw_it in items:
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		if bool(it.get("eligible", false)):
			any_eligible = true
		_add_item_row(it)

	if not any_eligible:
		var empty_l := Label.new()
		empty_l.name = "NoEligibleMaterials"
		empty_l.text = _t("ui.mat_pick.no_eligible_materials_of_itemrarity_in_inven", {"p0": min_r})
		empty_l.add_theme_color_override(&"font_color", Illustrated.CINNABAR)
		empty_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list_box.add_child(empty_l)
		_list_box.move_child(empty_l, 0)

	# Odds & Outcome preview
	_build_outcome_preview(is_beast)
	_sync_totals()


func _add_item_row(it: Dictionary) -> void:
	var iid: String = str(it.get("id", ""))
	var iname: String = str(it.get("name", iid))
	var kind: String = str(it.get("kind", "material"))
	var elem: String = str(it.get("element", ""))
	var irar: int = int(it.get("item_rarity", 1))
	var ridx: int = clampi(irar - 1, 0, RosewoodTheme.RARITY_WORDS.size() - 1)
	var rword: String = RosewoodTheme.RARITY_WORDS[ridx]
	var cval: int = int(it.get("credit_value", 1))
	var qty: int = maxi(1, int(it.get("qty", 1)))
	var elig: bool = bool(it.get("eligible", false))
	var is_cat: bool = bool(it.get("is_beast_catalyst", false))

	var row_panel := PanelContainer.new()
	row_panel.name = "MatRow_" + iid
	row_panel.add_theme_stylebox_override(
		&"panel",
		Illustrated.recess(Illustrated.PAPER if elig else Color("#D2C39F"), Color(Illustrated.SEPIA, 0.55), 1, 6.0, 2)
	)
	row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_child(row_panel)

	var h := HBoxContainer.new()
	h.add_theme_constant_override(&"separation", 6)
	row_panel.add_child(h)

	var cb := CheckBox.new()
	cb.name = "MatCheck_" + iid
	cb.disabled = not elig
	cb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cb.accessibility_name = _t("ui.mat_pick.select", {"p0": iname})
	h.add_child(cb)

	if elem != "":
		var e_chip := RosewoodTheme.make_element_chip(elem, false, "", colourblind, _loc())
		e_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(e_chip)

	var info_col := VBoxContainer.new()
	info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_col.add_theme_constant_override(&"separation", 1)
	h.add_child(info_col)

	var name_l := Label.new()
	name_l.text = "%s (%s · R%d)" % [iname, rword, irar]
	name_l.add_theme_color_override(&"font_color", RosewoodTheme.rarity_color_paper(ridx, colourblind) if elig else Color(Illustrated.INK, 0.58))
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_col.add_child(name_l)

	var detail_l := Label.new()
	detail_l.add_theme_font_size_override(&"font_size", 13)
	detail_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if elig:
		var val_part: String = (_t("ui.mat_pick.herb_credit_age_yr", {"p0": cval, "p1": ("%.0f" % (float(it.get("age", 0.0))))})) if kind == "herb" else (_t("ui.mat_pick.val", {"p0": cval}))
		var cat_part: String = (" · " + _t("ui.mat_pick.beast_catalyst")) if is_cat else ""
		detail_l.text = "%s%s  ·  %s %d" % [val_part, cat_part, _t("ui.mat_pick.held"), qty]
		detail_l.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.85))
	else:
		detail_l.text = _format_ineligible_reason(str(it.get("ineligible_reason", "")), int(_data.get("min_rarity", 1)))
		detail_l.add_theme_color_override(&"font_color", Illustrated.CINNABAR)
	info_col.add_child(detail_l)

	var sp: SpinBox = null
	var sub_l: Label = null
	if elig:
		sp = SpinBox.new()
		sp.name = "MatQty_" + iid
		sp.min_value = 0
		sp.max_value = qty
		sp.step = 1
		sp.value = 0
		sp.custom_minimum_size = Vector2(72, 28)
		sp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sp.accessibility_name = _t("ui.mat_pick.quantity_of_0_to", {"p0": iname, "p1": qty})
		var sle: LineEdit = sp.get_line_edit()
		if sle != null:
			sle.context_menu_enabled = false
		sp.value_changed.connect(func(v: float):
			set_item_qty(iid, int(roundf(v))))
		sp.gui_input.connect(_on_spin_gui_input.bind(sp))
		h.add_child(sp)

		var cap_l := Label.new()
		cap_l.text = "/ %d" % qty
		cap_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(cap_l)

		sub_l = Label.new()
		sub_l.name = "MatSub_" + iid
		sub_l.text = "= 0"
		sub_l.custom_minimum_size = Vector2(64, 0)
		sub_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		sub_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(sub_l)

		cb.toggled.connect(func(on: bool):
			if on:
				var cur: int = int(_selected.get(iid, 0))
				set_item_qty(iid, maxi(1, cur))
			else:
				set_item_qty(iid, 0))

	var tip_lines: Array = [
		_t("ui.mat_pick.rarity_itemrarity", {"p0": rword, "p1": irar}),
		_t("ui.mat_pick.credit_value_held_value", {"p0": cval, "p1": int(it.get("held_value", cval))}),
	]
	if kind == "herb":
		tip_lines.append(_t("ui.mat_pick.herb_credit_max_1_floor_base_value_min_1_0_e"))
	if is_cat:
		tip_lines.append(_t("ui.mat_pick.counts_as_beast_catalyst_resource_kind_beast"))
	if not elig:
		tip_lines.append(_t("ui.mat_pick.ineligible", {"p0": detail_l.text}))
	TooltipLayer.set_tip(row_panel, {"id": "picker_mat:" + iid, "title": iname, "lines": tip_lines})

	_row_controls[iid] = {
		"row": row_panel,
		"check": cb,
		"spin": sp,
		"sub": sub_l,
		"max_qty": qty,
		"credit_value": cval,
		"eligible": elig,
		"search_folded": TextNorm.fold(iname + " " + rword + " " + kind + " " + elem + " " + str(it.get("template", ""))),
	}


func _build_outcome_preview(is_beast: bool) -> void:
	var h := Label.new()
	h.text = _t("ui.mat_pick.odds_outcome_preview")
	h.theme_type_variation = &"RowLabel"
	_preview_box.add_child(h)

	var odds_bd: Dictionary = Dictionary(_data.get("odds_breakdown", {}))
	var chance_pct: float = float(odds_bd.get("total", 0.0)) * 100.0
	var odds_row := HBoxContainer.new()
	odds_row.name = "OddsBreakdownStop"
	odds_row.focus_mode = Control.FOCUS_ALL
	odds_row.mouse_filter = Control.MOUSE_FILTER_STOP
	var odds_l := Label.new()
	odds_l.name = "OddsChanceLabel"
	odds_l.text = _t("ui.mat_pick.success_chance_hover_or_press_q_f2_for_break", {"p0": ("%.1f" % (chance_pct))})
	odds_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	odds_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	odds_row.add_child(odds_l)
	var bd_lines: Array = _RefiningWindow.format_breakdown_steps(odds_bd, _loc())
	TooltipLayer.set_tip(odds_row, {
		"id": "picker_f2_odds",
		"title": str(odds_bd.get("label", _t("ui.mat_pick.f2_success_odds_breakdown"))),
		"fact": "%.1f%%" % chance_pct,
		"lines": bd_lines,
	})
	odds_row.accessibility_name = _t("ui.mat_pick.success_chance_percent_press_q_or_f2_for_bre", {"p0": ("%.1f" % (chance_pct))})
	_preview_box.add_child(odds_row)

	if is_beast:
		var suc := Label.new()
		suc.name = "BeastSuccessPreview"
		suc.text = _t("ui.mat_pick.on_success_advances_1_realm_resets_stage_to")
		suc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_preview_box.add_child(suc)
		var fail := Label.new()
		fail.name = "BeastFailPreview"
		fail.text = _t("ui.mat_pick.on_failure_alive_injured_2_seasons_15_pp_ins")
		fail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_preview_box.add_child(fail)
	else:
		var cur_n: int = maxi(1, int(_context.get("current_count", _data.get("current_count", 1))))
		var suc_n: int = int(_data.get("preview_success_count", 1))
		var fail_n: int = int(_data.get("preview_fail_count", 1))
		var suc := Label.new()
		suc.name = "ColonySuccessPreview"
		suc.text = _t("ui.mat_pick.on_success_0_20_tier_1_survivors_insects", {"p0": cur_n, "p1": suc_n})
		suc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_preview_box.add_child(suc)

		var sov := Label.new()
		sov.name = "SovereignPreview"
		if bool(_data.get("already_sovereign", false)):
			sov.text = _t("ui.mat_pick.swarm_sovereign_already_awakened_preserved")
			sov.add_theme_color_override(&"font_color", PILL_LAPIS)
		else:
			var p_sov: float = float(_data.get("p_sovereign", 0.0)) * 100.0
			sov.text = _t("ui.mat_pick.swarm_sovereign_awakening_roll_permanent_if", {"p0": ("%.1f" % (p_sov))})
		sov.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_preview_box.add_child(sov)

		var fail := Label.new()
		fail.name = "ColonyFailPreview"
		fail.text = _t("ui.mat_pick.on_failure_0_60_tier_unchanged_survivors_ins", {"p0": cur_n, "p1": fail_n})
		fail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_preview_box.add_child(fail)


func _sync_totals() -> void:
	var target_v: int = maxi(1, int(_data.get("target_value", 1)))
	var cur_v: int = selected_credit_value()
	var needs_cat: bool = bool(_data.get("needs_beast_catalyst", false))
	var has_cat: bool = has_selected_beast_catalyst()
	var share: float = clampf(float(cur_v) / float(target_v), 0.0, 1.0)
	_bar.value = share

	var delta: int = cur_v - target_v
	var bar_kind: String = "V_core" if str(_data.get("target_kind", "beast")) == "beast" else "V_evolve"
	if delta >= 0:
		_bar_lbl.text = _t("ui.mat_pick.material_value_overshoot", {"p0": bar_kind, "p1": HudReadouts.stones_text(float(cur_v)), "p2": HudReadouts.stones_text(float(target_v)), "p3": HudReadouts.stones_text(float(delta))})
	else:
		_bar_lbl.text = _t("ui.mat_pick.material_value_needs_more", {"p0": bar_kind, "p1": HudReadouts.stones_text(float(cur_v)), "p2": HudReadouts.stones_text(float(target_v)), "p3": HudReadouts.stones_text(float(-delta))})

	var cat_pill: PanelContainer = _req_box.find_child("CatalystCheckPill", true, false) as PanelContainer
	if cat_pill != null:
		var clbl: Label = cat_pill.find_child("PillLabel", true, false) as Label
		if clbl != null:
			clbl.text = _t("ui.mat_pick.beast_catalyst_selected_resource_kind_beast") if has_cat else _t("ui.mat_pick.needs_1_beast_material_resource_kind_beast")
		_recolor_pill(cat_pill, PILL_JADE if has_cat else PILL_CINNABAR)

	var why: String = ""
	if busy:
		why = _t("ui.beasts.the_world_turns")
	elif bool(_context.get("locked", false)):
		why = _t("ui.beasts.locked_while_an_event_waits_look_only")
	elif bool(_context.get("focus_low", false)):
		why = _t("ui.beasts.requires_50_season_focus_remaining")
	elif cur_v < target_v:
		why = _t("ui.mat_pick.select_materials_totalling_at_least", {"p0": HudReadouts.stones_text(float(target_v)), "p1": bar_kind})
	elif needs_cat and not has_cat:
		why = _t("ui.mat_pick.include_at_least_1_beast_material_resource_k")

	_commit_btn.disabled = why != ""
	if why != "":
		TooltipLayer.set_tip(_commit_btn, {"title": _commit_btn.text, "summary": why})
		_commit_btn.accessibility_name = "%s: %s" % [_commit_btn.text, why]
	else:
		TooltipLayer.set_tip(_commit_btn, {
			"title": _commit_btn.text,
			"fact": _t("ui.mat_pick.spends_1_season_linh_thach", {"p0": HudReadouts.stones_text(float(_data.get("fuel_lt", 0)))}),
			"summary": _t("ui.mat_pick.commits_the_selected_materials_and_resolves"),
		})
		_commit_btn.accessibility_name = _commit_btn.text


func _apply_search_filter() -> void:
	var q: String = TextNorm.fold(_search_text.strip_edges())
	for raw_id in _row_controls.keys():
		var rc: Dictionary = _row_controls[raw_id]
		var row_node: Control = rc.get("row") as Control
		if row_node == null:
			continue
		var hay: String = str(rc.get("search_folded", ""))
		row_node.visible = (q == "" or hay.contains(q))


func _on_commit_pressed() -> void:
	if _commit_btn.disabled:
		return
	var sel: Array = current_selection()
	var tk: String = str(_data.get("target_kind", "beast"))
	var tid: String = str(_data.get("target_id", ""))
	close_picker(false)
	committed.emit(tk, tid, sel)


func _on_spin_gui_input(event: InputEvent, sp: SpinBox) -> void:
	if event is InputEventJoypadButton and event.is_pressed():
		var jb := event as InputEventJoypadButton
		if jb.button_index == JOY_BUTTON_A:
			_spin_edit_active = sp
			sp.get_line_edit().grab_focus()
			sp.accept_event()
		elif jb.button_index == JOY_BUTTON_B and _spin_edit_active == sp:
			_spin_edit_active = null
			sp.grab_focus()
			sp.accept_event()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		var ke := event as InputEventKey
		if ke.ctrl_pressed and ke.physical_keycode == KEY_F:
			_search.grab_focus()
			get_viewport().set_input_as_handled()
			return
		if ke.physical_keycode == KEY_F6:
			_trap_focus(ke.shift_pressed)
			get_viewport().set_input_as_handled()
			return
		if ke.physical_keycode == KEY_TAB:
			_trap_focus(ke.shift_pressed)
			get_viewport().set_input_as_handled()
			return


func _trap_focus(reverse: bool) -> void:
	var stops: Array[Control] = []
	_collect_focusables(self, stops)
	if stops.is_empty():
		return
	var cur: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	var idx: int = stops.find(cur)
	if idx < 0:
		stops[0].grab_focus()
		return
	var nxt: int = posmod(idx + (-1 if reverse else 1), stops.size())
	stops[nxt].grab_focus()


func _collect_focusables(node: Node, out: Array[Control]) -> void:
	for c in node.get_children():
		if c is Control:
			var ctl := c as Control
			if not ctl.visible:
				continue
			var disabled_ctl: bool = (ctl is BaseButton and (ctl as BaseButton).disabled)
			if ctl.focus_mode != Control.FOCUS_NONE and not disabled_ctl:
				out.append(ctl)
			_collect_focusables(ctl, out)


func _focus_later(c: Control) -> void:
	_focus_now.bind(c).call_deferred()


func _focus_now(c: Control) -> void:
	if is_instance_valid(c) and c.is_inside_tree() and c.is_visible_in_tree():
		c.grab_focus()


static func _make_pill(text: String, bg: Color) -> PanelContainer:
	var p := PanelContainer.new()
	_recolor_pill(p, bg)
	var l := Label.new()
	l.name = "PillLabel"
	l.text = text
	l.add_theme_font_size_override(&"font_size", 14)
	l.add_theme_color_override(&"font_color", Illustrated.BONE)
	p.add_child(l)
	return p


static func _recolor_pill(p: PanelContainer, bg: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Illustrated.BRASS
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	p.add_theme_stylebox_override(&"panel", sb)


static func _format_ineligible_reason(reason: String, min_rarity: int) -> String:
	match reason:
		"low_rarity":
			return "Below min rarity (needs ItemRarity ≥ %d)" % min_rarity
		"element_mismatch":
			return "Element mismatch"
		"diet_mismatch":
			return "Not in colony diet"
		"bound_item":
			return "Bound item (excluded)"
		"reserved_item":
			return "Reserved item (excluded)"
		"planted_herb":
			return "Planted herb (excluded)"
		"breakthrough_herb":
			return "Breakthrough main herb (excluded)"
		"forbidden_material":
			return "Spirit stone ore (linh_thach_khoang) excluded"
	return reason.replace("_", " ").capitalize() if reason != "" else "Ineligible"
