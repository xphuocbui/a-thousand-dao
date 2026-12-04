class_name ProvinceWindow
extends GameWindow
## The province window (design/ux/province-panel.md; user 2026-11-23: "Design a panel for provinces, learn from eu4 or
## eu5 ... use the unique place catalogue images"; moved into the window host 2026-11-24). EU4's province view and
## EU5's location panel lead its shape: a hero banner with overlaid name/holder cartouche, four painted Illustrated stat
## tiles (population, development, market access, main good), sticky section jump tabs, and five parchment insets on a
## carved rosewood ground (overview, places, economy, works, modifiers). It shows GameQuery.province's copy (Provinces
## rule 3's inventory) and never changes the world. A known place opens its place panel; a Fund action asks for
## fund_building through action_requested.

## The sections, in order (keys are jump targets).
const SECTIONS := ["overview", "places", "economy", "works", "modifiers"]
## Painted medallion icons for the four header stat tiles.
const STAT_ICONS := {
	"population": "res://assets/icons/ui/prov_pop.png",
	"development": "res://assets/icons/ui/prov_dev.png",
	"access": "res://assets/icons/ui/prov_access.png",
}

## Signals emitted for Great Projects cross-screen navigation, live-map focus, & EU4 slide-out wing resizing.
signal open_abode_monument_requested()
signal great_project_camera_jump(place_id: String)
signal great_project_card_focused(place_id: String)
signal preferred_width_changed()
signal works_wing_toggled(is_open: bool)

const _ELEMENT_LABELS := {"kim": "Kim", "moc": "Mộc", "thuy": "Thủy", "hoa": "Hỏa", "tho": "Thổ"}
const _NARROW_STACK_WIDTH := 900.0

## Mortals per settlement unit for the display (ui_hud.json greybox.mortals_per_unit; user decision 2026-11-24).
var mortals_per_unit: float = 1000.0
## Optional layout width override (<= 0 reads viewport width; headless dummy viewports < 480 px default to 1920).
var layout_w: float = 0.0
static var _art_tex_cache: Dictionary = {}  # res:// path -> Texture2D or null
var _eu4_stage := MarginContainer.new()
var _eu4_row := HBoxContainer.new()
var _left_col := VBoxContainer.new()
var _wing_overlay := Control.new()
var _wing_toggle := Button.new()
var _wing_panel := PanelContainer.new()
var _wing_scroll := ScrollContainer.new()
var _wing_box := VBoxContainer.new()
var _bound_frame: Control = null
var _positioning_toggle: bool = false
var _works_wing_open: bool = false
var _gp_active_index: int = 0
var _selected_building_key: String = ""
var _build_picker_open: bool = false
var _picture: Control = null
var _texts: Dictionary = {}          # section key -> its RichTextLabel (when built as BBCode)
var _section_boxes: Dictionary = {}  # section key -> its inset VBoxContainer
var _tab_buttons: Dictionary = {}    # section key -> its sticky jump Button
var _gp_card_headings: Dictionary = {}  # place_id -> focusable Great Project card heading Control
var _gp_trigger_btns: Dictionary = {}   # return-focus key -> Control
var _pledge_open_for: String = ""       # place_id whose inline Pledge Stepper is expanded
var _pledge_amounts: Dictionary = {}    # place_id -> int current stepper amount
var _commission_open_for: String = ""   # place_id whose inline Commission Kind Picker is expanded
var _armed: Dictionary = {}             # {key, action, args, text, confirm_label, return_key}
var _last_province_id: int = -999999
var _pending_focus_place_id: String = ""


func _init() -> void:
	super._init()
	clip_contents = false
	# Reparent GameWindow's header, separator, and scrolling body into the left column of an EU4 side-by-side layout.
	# Eu4LayoutRow holds ONLY [ProvinceMainColumn, WorksWing]; the antique-brass pull-tab sits in an unclipped exterior
	# overlay protruding outside the right border of WindowHost so it steals zero horizontal space from main content.
	var hdr_sep: Node = get_child(1)
	var b_area: Control = body_area()
	remove_child(header)
	remove_child(hdr_sep)
	remove_child(b_area)
	_eu4_stage.name = "Eu4LayoutStage"
	_eu4_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_eu4_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_eu4_stage.clip_contents = false
	add_child(_eu4_stage)
	move_child(_eu4_stage, 0)
	_eu4_row.name = "Eu4LayoutRow"
	_eu4_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_eu4_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_eu4_row.add_theme_constant_override("separation", 6)
	_eu4_stage.add_child(_eu4_row)
	_left_col.name = "ProvinceMainColumn"
	_left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_left_col.size_flags_stretch_ratio = 1.08
	_left_col.add_theme_constant_override("separation", 6)
	_eu4_row.add_child(_left_col)
	_left_col.add_child(header)
	_left_col.add_child(hdr_sep)
	_left_col.add_child(b_area)
	# Slide-out Buildings & Great Projects Wing (carved rosewood & antique-brass frame with 2 px left brass divider).
	_wing_panel.name = "WorksWing"
	_wing_panel.visible = false
	_wing_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wing_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_wing_panel.size_flags_stretch_ratio = 1.0
	var wsb := Illustrated.box(Color("#24160F"), Illustrated.BRASS, 2, 6.0, 3)
	wsb.border_width_left = 2
	_wing_panel.add_theme_stylebox_override(&"panel", wsb)
	_eu4_row.add_child(_wing_panel)
	_wing_scroll.name = "WorksWingScroll"
	_wing_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_wing_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_wing_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wing_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_wing_panel.add_child(_wing_scroll)
	_wing_box.name = "WorksWingBody"
	_wing_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wing_box.add_theme_constant_override("separation", 4)
	_wing_scroll.add_child(_wing_box)
	# Unclipped exterior overlay hosting WorksWingToggle outside the right outer border of WindowHost (or self).
	_wing_overlay.name = "WorksWingOverlay"
	_wing_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wing_overlay.clip_contents = false
	_wing_overlay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wing_overlay.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_wing_overlay.item_rect_changed.connect(_position_wing_toggle)
	_eu4_stage.add_child(_wing_overlay)
	_wing_toggle.name = "WorksWingToggle"
	_wing_toggle.toggle_mode = true
	_wing_toggle.visible = false
	_wing_toggle.mouse_filter = Control.MOUSE_FILTER_STOP
	_wing_toggle.pressed.connect(func(): set_works_wing_open(not _works_wing_open))
	_style_hinge_button(_wing_toggle, false)
	_wing_overlay.add_child(_wing_toggle)
	set_notify_transform(true)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_ENTER_TREE:
			_bind_exterior_frame()
			_position_wing_toggle()
			_position_wing_toggle.call_deferred()
		NOTIFICATION_EXIT_TREE:
			_unbind_exterior_frame()
			_wing_toggle.visible = false
		NOTIFICATION_VISIBILITY_CHANGED:
			_bind_exterior_frame()
			_position_wing_toggle()
			if is_inside_tree() and is_visible_in_tree():
				_position_wing_toggle.call_deferred()
		NOTIFICATION_RESIZED, NOTIFICATION_TRANSFORM_CHANGED:
			_position_wing_toggle()


func _exterior_frame_control() -> Control:
	var n: Node = get_parent()
	while n != null:
		if n is WindowHost:
			return n as Control
		n = n.get_parent()
	return self


func _bind_exterior_frame() -> void:
	var target: Control = _exterior_frame_control()
	if _bound_frame == target:
		return
	_unbind_exterior_frame()
	_bound_frame = target
	if _bound_frame != null and not _bound_frame.item_rect_changed.is_connected(_position_wing_toggle):
		_bound_frame.item_rect_changed.connect(_position_wing_toggle)


func _unbind_exterior_frame() -> void:
	if _bound_frame != null and is_instance_valid(_bound_frame) and _bound_frame.item_rect_changed.is_connected(_position_wing_toggle):
		_bound_frame.item_rect_changed.disconnect(_position_wing_toggle)
	_bound_frame = null


func _should_show_wing_toggle() -> bool:
	if not is_inside_tree() or not is_visible_in_tree():
		return false
	if view.is_empty() or bool(view.get("gone", false)):
		return false
	return not _is_stacked_wing()


## Repositions and syncs visibility of the exterior right-edge Works Wing pull-tab (called by [WindowHost] on width sync).
func sync_exterior_chrome() -> void:
	_bind_exterior_frame()
	_position_wing_toggle()


func _position_wing_toggle() -> void:
	if _positioning_toggle:
		return
	_positioning_toggle = true
	var show_tab: bool = _should_show_wing_toggle()
	_wing_toggle.visible = show_tab
	if show_tab:
		var frame: Control = _exterior_frame_control()
		var frame_rect: Rect2 = frame.get_global_rect()
		var tab_sz: Vector2 = _wing_toggle.custom_minimum_size
		var target_x: float = frame_rect.end.x - 2.0
		var avail_top: float = minf(48.0, maxf(0.0, frame_rect.size.y - tab_sz.y))
		var avail_bot: float = maxf(avail_top, frame_rect.size.y - tab_sz.y - 16.0)
		var target_y: float = frame_rect.position.y + clampf(frame_rect.size.y * 0.40 - tab_sz.y * 0.5, avail_top, avail_bot)
		_wing_toggle.size = tab_sz
		_wing_toggle.global_position = Vector2(target_x, target_y)
	_positioning_toggle = false


static func _art_path_exists(path: String) -> bool:
	if path == "":
		return false
	if ResourceLoader.exists(path):
		return true
	var abs_p: String = ProjectSettings.globalize_path(path)
	if abs_p == "":
		return false
	var dir := DirAccess.open(abs_p.get_base_dir())
	return dir != null and dir.file_exists(abs_p.get_file())


static func _load_art_texture(path: String) -> Texture2D:
	if path == "":
		return null
	if _art_tex_cache.has(path):
		return _art_tex_cache[path] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	else:
		var abs_p: String = ProjectSettings.globalize_path(path)
		if abs_p != "":
			var dir := DirAccess.open(abs_p.get_base_dir())
			if dir != null and dir.file_exists(abs_p.get_file()):
				var img := Image.load_from_file(abs_p)
				if img != null and not img.is_empty():
					img.generate_mipmaps()
					tex = ImageTexture.create_from_image(img)
	_art_tex_cache[path] = tex
	return tex


## Resolves the painted building icon path for [param kind] (empty when blank).
static func building_icon_path(kind: String) -> String:
	return ("res://assets/icons/buildings/%s.png" % kind) if kind != "" else ""


## Loads the painted 128x128 building icon for [param kind] via ResourceLoader (with unimported-PNG headless fallback).
static func building_icon_texture(kind: String) -> Texture2D:
	return _load_art_texture(building_icon_path(kind))


## Resolves the backgroundless 128x128 trade-good icon path for [param good_id], falling back to the
## [param fallback_class] summary icon when [param good_id] is blank.
static func trade_good_icon_path(good_id: String, fallback_class: String = "") -> String:
	if good_id != "":
		return "res://assets/icons/trade_goods/%s.png" % good_id
	if fallback_class != "":
		return "res://assets/icons/trade_goods/class_%s.png" % fallback_class
	return ""


## Loads the backgroundless 128x128 trade-good icon via ResourceLoader (with unimported-PNG headless fallback),
## trying [param good_id] first and falling back to [code]class_<fallback_class>.png[/code].
static func trade_good_icon_texture(good_id: String, fallback_class: String = "") -> Texture2D:
	if good_id != "":
		var tex: Texture2D = _load_art_texture("res://assets/icons/trade_goods/%s.png" % good_id)
		if tex != null:
			return tex
	if fallback_class != "":
		return _load_art_texture("res://assets/icons/trade_goods/class_%s.png" % fallback_class)
	return null


## Resolves the stage-reactive panoramic banner path for a Great Project (falls back to <kind>.png).
static func great_project_banner_path(kind: String, stage: int, standing_state: String = "intact") -> String:
	if kind == "":
		return ""
	var display_stage: int = maxi(0, stage - 1) if standing_state == "damaged" else maxi(0, stage)
	var stage_path: String = "res://assets/illustrations/great_projects/%s_s%d.png" % [kind, display_stage]
	if _art_path_exists(stage_path):
		return stage_path
	var fallback_path: String = "res://assets/illustrations/great_projects/%s.png" % kind
	if _art_path_exists(fallback_path):
		return fallback_path
	return ""


## Loads the stage-reactive panoramic Great Project banner via ResourceLoader (with unimported-PNG headless fallback).
static func great_project_banner_texture(kind: String, stage: int, standing_state: String = "intact") -> Texture2D:
	return _load_art_texture(great_project_banner_path(kind, stage, standing_state))


## True when the EU4 Buildings & Great Projects side wing is currently expanded.
func is_works_wing_open() -> bool:
	return _works_wing_open


## Returns the slide-out Works Wing container (for tests and layout inspection).
func works_wing() -> PanelContainer:
	return _wing_panel


## Desired layout pixel width reported to [WindowHost] so toggling the side wing resizes cleanly without clipping.
func desired_width_px(viewport_w: float) -> float:
	if viewport_w >= 480.0 and viewport_w < _NARROW_STACK_WIDTH:
		return clampf(viewport_w - 32.0, 320.0, 410.0)
	if _works_wing_open:
		if compact or (viewport_w >= 480.0 and viewport_w < 1500.0):
			return 746.0
		return 780.0
	if compact or (viewport_w >= 480.0 and viewport_w < 1500.0):
		return 392.0
	return 408.0


func _is_stacked_wing() -> bool:
	var vp_w: float = layout_w
	if vp_w <= 0.0 and is_inside_tree():
		vp_w = get_viewport_rect().size.x
	return vp_w >= 480.0 and vp_w < _NARROW_STACK_WIDTH


## Opens or closes the EU4 Buildings & Great Projects slide-out wing and notifies [WindowHost] to resize.
func set_works_wing_open(open_now: bool) -> void:
	var stacked: bool = _is_stacked_wing()
	var target: bool = open_now and not stacked
	var changed: bool = _works_wing_open != target
	_works_wing_open = target
	if not _works_wing_open:
		_pledge_open_for = ""
		_commission_open_for = ""
		_build_picker_open = false
		_selected_building_key = ""
		if str(_armed.get("key", "")).begins_with("gp_") or str(_armed.get("key", "")).begins_with("fund:"):
			_armed = {}
	_sync_wing_chrome()
	if changed:
		works_wing_toggled.emit(_works_wing_open)
		preferred_width_changed.emit()
	_position_wing_toggle()
	if is_inside_tree():
		_position_wing_toggle.call_deferred()


## Selects the Great Project at [param place_id] inside the Works Wing banner (for multi-project provinces).
func select_great_project(place_id: String) -> void:
	if place_id == "":
		return
	var gps: Array = Array(view.get("great_projects", []))
	for i in gps.size():
		if gps[i] is Dictionary and str((gps[i] as Dictionary).get("place_id", "")) == place_id:
			if _gp_active_index != i:
				_gp_active_index = i
				_rebuild_in_place()
			return


func _sync_wing_chrome() -> void:
	var stacked: bool = _is_stacked_wing()
	_eu4_row.add_theme_constant_override("separation", 4 if compact else 6)
	_wing_panel.visible = _works_wing_open and not stacked
	_wing_panel.custom_minimum_size = Vector2(332 if compact else 348, 0) if _wing_panel.visible else Vector2.ZERO
	_style_hinge_button(_wing_toggle, compact)
	_wing_toggle.button_pressed = _works_wing_open
	_wing_toggle.text = "◀" if _works_wing_open else "▶"
	var works_lbl: String = _t("ui.province.works")
	_wing_toggle.accessibility_name = "%s %s" % [works_lbl, _wing_toggle.text]
	TooltipLayer.set_tip(_wing_toggle, {
		"title": "%s & %s" % [_t("ui.province.buildings"), _t("ui.province.gp.section_title")],
		"summary": _t("ui.province.jump_to", {"p0": works_lbl}),
	})
	if _tab_buttons.has("works"):
		var wb: Button = _tab_buttons["works"] as Button
		if is_instance_valid(wb):
			wb.text = works_lbl + (" ◀" if _works_wing_open else " ▶")
	_position_wing_toggle()
	if is_inside_tree():
		_position_wing_toggle.call_deferred()


static func _style_hinge_button(b: Button, is_compact: bool) -> void:
	b.custom_minimum_size = Vector2(28 if is_compact else 30, 84 if is_compact else 104)
	var norm := StyleBoxFlat.new()
	norm.bg_color = Color("#2A1A12")
	norm.border_color = Illustrated.BRASS
	norm.border_width_top = 2
	norm.border_width_bottom = 2
	norm.border_width_right = 2
	norm.border_width_left = 0
	norm.corner_radius_top_left = 0
	norm.corner_radius_bottom_left = 0
	norm.corner_radius_top_right = 6
	norm.corner_radius_bottom_right = 6
	norm.content_margin_left = 3.0
	norm.content_margin_right = 3.0
	norm.content_margin_top = 4.0
	norm.content_margin_bottom = 4.0
	norm.shadow_color = Color(0.05, 0.03, 0.02, 0.45)
	norm.shadow_size = 3
	norm.shadow_offset = Vector2(2, 1)
	var hov := norm.duplicate() as StyleBoxFlat
	hov.bg_color = Color("#3D2619")
	hov.border_color = Color("#F0CF78")
	var prs := norm.duplicate() as StyleBoxFlat
	prs.bg_color = Color("#4A2E1C")
	prs.border_color = Color("#F0CF78")
	b.add_theme_stylebox_override(&"normal", norm)
	b.add_theme_stylebox_override(&"hover", hov)
	b.add_theme_stylebox_override(&"pressed", prs)
	b.add_theme_stylebox_override(&"hover_pressed", hov)
	b.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	b.add_theme_font_size_override(&"font_size", 14 if is_compact else 16)
	b.add_theme_color_override(&"font_color", Illustrated.BRASS)
	b.add_theme_color_override(&"font_hover_color", Color("#FFF3D0"))
	b.add_theme_color_override(&"font_pressed_color", Color("#FFF5D6"))
	b.add_theme_color_override(&"font_hover_pressed_color", Color("#FFF5D6"))


## The armed Cancel-first confirm's action ("" when none), for tests and EscRouter.
func armed() -> String:
	return str(_armed.get("action", ""))


## True when any inline drawer (Pledge Stepper, Commission Kind Picker, or Visual Build Picker) is expanded.
func has_open_drawer() -> bool:
	return _pledge_open_for != "" or _commission_open_for != "" or _build_picker_open


## Opens the EU4 Works Wing (or scrolls to stacked Works on narrow viewports) and focuses the matching Great Project
## when [param focus_place_id] is provided (far-map emblem & Chronicle deep-link arrival).
func scroll_to_works(focus_place_id: String = "") -> void:
	_pending_focus_place_id = focus_place_id
	if focus_place_id != "":
		select_great_project(focus_place_id)
	if not _is_stacked_wing():
		set_works_wing_open(true)
	jump_to("works")
	if focus_place_id != "" and _gp_card_headings.has(focus_place_id):
		var target: Control = _gp_card_headings[focus_place_id] as Control
		if is_instance_valid(target):
			_wing_scroll.scroll_vertical = 0
			target.grab_focus()
			if is_inside_tree():
				await get_tree().process_frame
				await get_tree().process_frame
				if is_instance_valid(target) and target.is_inside_tree():
					target.grab_focus()


## Runs the 6-step ProvinceWindow EscRouter unwind:
## 1. Blur/cancel focused Pledge SpinBox or active IME (leaving stepper open).
## 2. Close top TooltipLayer level (when [param tooltip_layer] is supplied).
## 3. Disarm any armed Cancel-first Confirm in place (returning focus to parent trigger).
## 4. Collapse any open inline Pledge Stepper, Commission Kind Picker, Visual Build Picker, or building selection.
## 5. Close the EU4 Works Wing (returning focus to the hinged brass toggle tab).
## 6. Return false so the host closes ProvinceWindow.
func handle_escape(tooltip_layer: TooltipLayer = null) -> bool:
	var vp: Viewport = get_viewport()
	if InputGuards.is_text_input_active(vp):
		return InputGuards.cancel_text_input(vp)
	if tooltip_layer != null and tooltip_layer.is_open():
		tooltip_layer.close_top()
		return true
	return cancel_inline()


## Disarms an armed Cancel-first Confirm in place first, then collapses any open inline chooser/stepper,
## then closes the open Works Wing. Returns true when one layer was unwound without closing ProvinceWindow.
func cancel_inline() -> bool:
	if not _armed.is_empty():
		var ret_key: String = str(_armed.get("return_key", ""))
		_armed = {}
		_rebuild_in_place()
		_focus_trigger_key(ret_key)
		return true
	if _pledge_open_for != "":
		var pid: String = _pledge_open_for
		_pledge_open_for = ""
		_rebuild_in_place()
		_focus_trigger_key("pledge:" + pid)
		return true
	if _commission_open_for != "":
		var pid: String = _commission_open_for
		_commission_open_for = ""
		_rebuild_in_place()
		_focus_trigger_key("work:" + pid)
		return true
	if _build_picker_open:
		_build_picker_open = false
		_rebuild_in_place()
		_focus_trigger_key("empty_slot")
		return true
	if _selected_building_key != "":
		_selected_building_key = ""
		_rebuild_in_place()
		return true
	if _works_wing_open:
		set_works_wing_open(false)
		focus_later(_wing_toggle)
		return true
	return false


func _focus_trigger_key(ret_key: String) -> void:
	if ret_key == "" or not _gp_trigger_btns.has(ret_key):
		return
	var ctl: Control = _gp_trigger_btns[ret_key] as Control
	if is_instance_valid(ctl):
		focus_later(ctl)


func _rebuild_in_place() -> void:
	var y: int = scroll.scroll_vertical
	var wy: int = _wing_scroll.scroll_vertical
	super.show_view(view, "", locked)
	scroll.set_deferred("scroll_vertical", y)
	_wing_scroll.set_deferred("scroll_vertical", wy)


## Clears cross-session Works wing widgets, inline pickers, pledge/commission/armed state on Load / New Game.
func reset_session() -> void:
	for c in _wing_box.get_children():
		_wing_box.remove_child(c)
		c.queue_free()
	_works_wing_open = false
	_wing_panel.visible = false
	_wing_panel.custom_minimum_size = Vector2.ZERO
	_wing_toggle.button_pressed = false
	_wing_toggle.visible = false
	_wing_scroll.scroll_vertical = 0
	_gp_active_index = 0
	_selected_building_key = ""
	_build_picker_open = false
	_picture = null
	_texts.clear()
	_section_boxes.clear()
	_tab_buttons.clear()
	_gp_card_headings.clear()
	_gp_trigger_btns.clear()
	_pledge_open_for = ""
	_pledge_amounts.clear()
	_commission_open_for = ""
	_armed.clear()
	_last_province_id = -999999
	_pending_focus_place_id = ""
	super.reset_session()


## Renders the province panel from [param v], resetting Great Project pledge state when the province changes.
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	var pid_num: int = int(v.get("id", -1))
	if pid_num != _last_province_id:
		_last_province_id = pid_num
		_gp_active_index = 0
		_pledge_open_for = ""
		_commission_open_for = ""
		_selected_building_key = ""
		_build_picker_open = false
		_armed = {}
		_pledge_amounts.clear()
	if section == "works" and not _is_stacked_wing():
		_works_wing_open = true
	super.show_view(v, section, is_locked)
	_sync_wing_chrome()


## Refreshes localized province headers, section tabs, and Works Wing chrome in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	if not view.is_empty():
		var y: int = scroll.scroll_vertical
		super.show_view(view, "", locked)
		_sync_wing_chrome()
		scroll.scroll_vertical = y
	else:
		super.refresh_locale()
		_sync_wing_chrome()


static func _section_label(key: String, loc: Loc) -> String:
	if loc == null:
		return key.capitalize()
	match key:
		"overview": return loc.t("ui.province.section.overview")
		"places": return loc.t("ui.province.section.places")
		"economy": return loc.t("ui.province.section.economy")
		"works": return loc.t("ui.province.works")
		"modifiers": return loc.t("ui.province.section.modifiers")
	return key.capitalize()


static func _kind_label(kind_key: String, loc: Loc, fallback_key: String = "") -> String:
	if loc == null:
		return fallback_key if fallback_key != "" else kind_key.capitalize()
	match kind_key:
		"great_seat": return loc.t("ui.province.kind.great_seat")
		"minor_seat": return loc.t("ui.province.kind.minor_seat")
		"city": return loc.t("ui.province.kind.city")
		"town": return loc.t("ui.province.kind.town")
		"sect_hall": return loc.t("ui.province.kind.sect_hall")
		"market": return loc.t("ui.province.kind.market")
		"village": return loc.t("ui.province.kind.village")
		"mine": return loc.t("ui.province.kind.mine")
		"ruin": return loc.t("ui.province.kind.ruin")
		"peak": return loc.t("ui.province.kind.peak")
		"spirit_vein": return loc.t("ui.province.kind.spirit_vein")
		"hot_spring": return loc.t("ui.province.kind.hot_spring")
		"lake": return loc.t("ui.province.kind.lake")
		"forest": return loc.t("ui.province.kind.forest")
		"beast_lair": return loc.t("ui.province.kind.beast_lair")
		"gorge": return loc.t("ui.province.kind.gorge")
		"volcano": return loc.t("ui.province.kind.volcano")
		"lava_vent": return loc.t("ui.province.kind.lava_vent")
		"lightning_wood": return loc.t("ui.province.kind.lightning_wood")
		"island": return loc.t("ui.province.kind.island")
	if fallback_key != "":
		return loc.t(fallback_key)
	return kind_key.capitalize()


static func _state_label(state_key: String, loc: Loc) -> String:
	if loc == null:
		return state_key.capitalize()
	match state_key:
		"normal": return loc.t("ui.province.state.normal")
		"under_connected": return loc.t("ui.province.state.under_connected")
		"struck": return loc.t("ui.province.state.struck")
		"war_touched": return loc.t("ui.province.state.war_touched")
	return HudReadouts.t_dyn(state_key, loc)


static func _good_kind_label(kind_key: String, loc: Loc) -> String:
	if loc == null:
		return kind_key.capitalize()
	match kind_key:
		"herb": return loc.t("ui.province.good_kind.herb")
		"ore": return loc.t("ui.province.good_kind.ore")
		"beast": return loc.t("ui.province.good_kind.beast")
		"special": return loc.t("ui.province.good_kind.special")
	return HudReadouts.t_dyn(kind_key, loc)


func _gp_work_label(wp: String) -> String:
	match wp:
		"building": return _t("gp.work.building")
		"funding": return _t("gp.work.funding")
		"idle": return _t("gp.work.idle")
		"refinement": return _t("gp.work.refinement")
		"repair": return _t("gp.work.repair")
		"stage": return _t("gp.work.stage")
	return _t_dyn(wp)


func _gp_maintenance_label(m: String) -> String:
	match m:
		"permanent": return _t("gp.maintenance.permanent")
		"upkept": return _t("gp.maintenance.upkept")
	return _t_dyn(m)


## Window kind identifier for WindowHost routing (`"provinces"`).
func kind() -> String:
	return "provinces"


## Localized title for the province panel (or fallback unnamed-land label).
func window_title(v: Dictionary) -> String:
	var name: String = str(v.get("name", ""))
	return name if name != "" else _t("ui.province.unnamed_land")


## Whether the picture is the missing-art placeholder (no painting for this province; tests).
func shows_placeholder() -> bool:
	return _picture != null and _picture.get_children().any(func(c): return bool(c.get_meta("placeholder", false)))


## The text of section [param key] without markup (tests).
func section_text(key: String) -> String:
	var box: Control = _section_boxes.get(key)
	if box != null:
		var parts: Array = []
		_collect_text(box, parts, true)
		return "\n".join(parts)
	var t: RichTextLabel = _texts.get(key)
	return t.get_parsed_text() if t != null else ""


static func _collect_text(node: Node, out: Array, skip_first_heading: bool = false) -> void:
	for c in node.get_children():
		if skip_first_heading and c is Label and (c as Label).theme_type_variation == &"RowLabel" and out.is_empty() and c.get_index() == 0:
			continue
		if c is RichTextLabel:
			var txt: String = (c as RichTextLabel).get_parsed_text().strip_edges()
			if txt != "":
				out.append(txt)
		elif c is LinkButton:
			var txt: String = (c as LinkButton).text.strip_edges()
			if txt != "":
				out.append(txt)
		elif c is Button:
			var txt: String = (c as Button).text.strip_edges()
			if txt != "":
				out.append(txt)
		elif c is Label:
			var txt: String = (c as Label).text.strip_edges()
			if txt != "":
				out.append(txt)
		else:
			_collect_text(c, out, false)


## Opens the Works wing if needed on non-stacked layouts and scrolls to section [param key].
func jump_to(key: String) -> void:
	if key == "works" and not _is_stacked_wing():
		set_works_wing_open(true)
	for k in _tab_buttons:
		var b: Button = _tab_buttons[k]
		if is_instance_valid(b):
			var is_sel: bool = str(k) == key
			b.button_pressed = is_sel
			b.accessibility_name = (_t("ui.province.jump_to", {"p0": b.text})) + ((", " + _t("ui.dao_do.selected")) if is_sel else "")
	if key == "works" and not _is_stacked_wing():
		_wing_scroll.scroll_vertical = 0
		var wh: Control = _headings.get("works") as Control
		if wh != null and is_instance_valid(wh) and wh.is_visible_in_tree():
			wh.grab_focus()
		return
	super.jump_to(key)


func _build() -> void:
	_texts.clear()
	_section_boxes.clear()
	_tab_buttons.clear()
	_gp_card_headings.clear()
	_gp_trigger_btns.clear()
	for c in _wing_box.get_children():
		_wing_box.remove_child(c)
		c.queue_free()
	var v: Dictionary = view
	add_theme_constant_override("separation", 3 if compact else 6)
	_left_col.add_theme_constant_override("separation", 3 if compact else 6)
	header.add_theme_constant_override("separation", 2 if compact else 6)
	if v.is_empty() or bool(v.get("gone", false)):
		_wing_panel.visible = false
		_wing_toggle.visible = false
		var msg := Label.new()
		msg.name = "ProvinceUnavailable"
		msg.text = _t("ui.province.record_unavailable")
		msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(msg)
		return
	_build_banner(v)
	header.add_child(_stat_strip(v))
	header.add_child(_build_section_tabs())
	var g: VBoxContainer = Illustrated.ground(body, 4 if compact else 8)
	if compact and g.get_parent() is PanelContainer:
		(g.get_parent() as PanelContainer).add_theme_stylebox_override("panel", Illustrated.box(Illustrated.GROUND, Illustrated.BRASS_DIM, 1, 4.0, 3))
	var stacked: bool = _is_stacked_wing()
	for key in SECTIONS:
		if key == "works" and not stacked:
			# Mount P3 Works inside the EU4 side-by-side slide-out wing; register heading/order for section_keys().
			_build_works_wing(v, _wing_box)
			_section_boxes["works"] = _wing_box
			continue
		var box: VBoxContainer = section_in(g, key, _section_label(key, _loc()))
		if compact:
			box.add_theme_constant_override("separation", 3)
			if box.get_parent() is PanelContainer:
				var sb := Illustrated.box(Illustrated.PAPER, Illustrated.BRASS_DIM, 1, 5.0, 2)
				sb.content_margin_top = 4.0
				sb.content_margin_bottom = 4.0
				(box.get_parent() as PanelContainer).add_theme_stylebox_override("panel", sb)
		_section_boxes[key] = box
		match key:
			"places":
				_build_places(v, box)
			"economy":
				_build_economy(v, box)
			"works":
				_build_works_wing(v, box)
			"modifiers":
				_build_modifiers(v, box)
			_:
				_build_bbcode_section(v, key, box)
	_sync_wing_chrome()


func _build_banner(v: Dictionary) -> void:
	var han: String = str(v.get("name_han", ""))
	var gloss: String = str(v.get("gloss", ""))
	var kind_s: String = _t("ui.province.wilderness") if str(v.get("kind", "")) == "wilderness" else _kind_label(str(v.get("seat_kind", "")), _loc(), "ui.province.kind.settlement")
	var bits: Array = [kind_s]
	if str(v.get("region_name", "")) != "":
		bits.append(_t("ui.province.in", {"p0": str(v.region_name)}))
	if str(v.get("holder_name", "")) != "":
		bits.append(_t("ui.map_view.held_by", {"p0": str(v.holder_name)}))
	var sub_text: String = " · ".join(bits)
	var tex: Texture2D = null
	for cid in v.get("art_order", []):
		tex = PortraitPicker.place_painting(int(cid))
		if tex != null:
			break
	# Unified 2-band EU4-style province header: carved rosewood title bar ABOVE 100% unobstructed landscape painting.
	var group := VBoxContainer.new()
	group.name = "ProvinceBannerGroup"
	group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	group.add_theme_constant_override("separation", 0)
	header.add_child(group)

	var plate := PanelContainer.new()
	plate.name = "BannerPlate"
	plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color("#261710")
	psb.border_color = Illustrated.BRASS
	psb.border_width_top = 2
	psb.border_width_left = 2
	psb.border_width_right = 2
	psb.border_width_bottom = 1
	psb.corner_radius_top_left = 3
	psb.corner_radius_top_right = 3
	psb.corner_radius_bottom_left = 0
	psb.corner_radius_bottom_right = 0
	psb.content_margin_left = 7.0 if compact else 10.0
	psb.content_margin_right = 7.0 if compact else 10.0
	psb.content_margin_top = 3.0 if compact else 5.0
	psb.content_margin_bottom = 3.0 if compact else 5.0
	plate.add_theme_stylebox_override("panel", psb)
	var pc := VBoxContainer.new()
	pc.add_theme_constant_override("separation", 0 if compact else 1)
	plate.add_child(pc)
	if han != "" or gloss != "":
		var hl := Label.new()
		hl.name = "BannerHan"
		hl.text = han + ("  ·  " + gloss if gloss != "" else "")
		hl.theme_type_variation = &"WoodLabel"
		hl.add_theme_color_override("font_color", Color("#F6EAD0"))
		hl.add_theme_font_size_override("font_size", 13 if compact else 15)
		hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pc.add_child(hl)
	var sub := Label.new()
	sub.name = "BannerSub"
	sub.text = sub_text
	sub.theme_type_variation = &"WoodLabel"
	sub.add_theme_color_override("font_color", Color(Illustrated.BONE, 0.88))
	sub.add_theme_font_size_override("font_size", 11 if compact else 13)
	if compact:
		sub.add_theme_constant_override("line_spacing", -1)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_child(sub)
	group.add_child(plate)

	var h: float = 155.0 if compact else 210.0
	_picture = Illustrated.framed(tex, Vector2(0, h), _t("ui.illus.no_painting_yet"))
	_picture.name = "Banner"
	_picture.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var fsb := StyleBoxFlat.new()
	fsb.bg_color = Color("#1A110B")
	fsb.border_color = Illustrated.BRASS
	fsb.border_width_top = 1
	fsb.border_width_left = 2
	fsb.border_width_right = 2
	fsb.border_width_bottom = 2
	fsb.corner_radius_top_left = 0
	fsb.corner_radius_top_right = 0
	fsb.corner_radius_bottom_left = 3
	fsb.corner_radius_bottom_right = 3
	fsb.set_content_margin_all(2.0)
	_picture.add_theme_stylebox_override("panel", fsb)
	group.add_child(_picture)


func _build_section_tabs() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "SectionTabs"
	row.add_theme_constant_override("separation", 2 if compact else 4)
	for i in SECTIONS.size():
		var key: String = str(SECTIONS[i])
		var b := Button.new()
		b.name = "Tab_" + key
		b.text = _section_label(key, _loc())
		b.toggle_mode = true
		b.button_pressed = i == 0
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 12 if compact else 14)
		if compact:
			b.custom_minimum_size = Vector2(0, 24)
		b.clip_text = false
		b.accessibility_name = (_t("ui.province.jump_to", {"p0": b.text})) + ((", " + _t("ui.dao_do.selected")) if b.button_pressed else "")
		_style_tab_button(b, compact)
		b.pressed.connect(jump_to.bind(key))
		row.add_child(b)
		_tab_buttons[key] = b
	return row


## Styles a section jump tab so the active section shows a crisp 2 px antique-brass (#C9A25A) border and lit wood fill.
static func _style_tab_button(b: Button, is_compact: bool = false) -> void:
	var hpad: float = 4.0 if is_compact else 8.0
	var vpad: float = 2.0 if is_compact else 4.0
	var norm := StyleBoxFlat.new()
	norm.bg_color = Color("#24160F")
	norm.border_color = Illustrated.BRASS_DIM
	norm.set_border_width_all(1)
	norm.set_corner_radius_all(3)
	norm.content_margin_left = hpad
	norm.content_margin_right = hpad
	norm.content_margin_top = vpad
	norm.content_margin_bottom = vpad
	var hov := norm.duplicate() as StyleBoxFlat
	hov.bg_color = Color("#362116")
	hov.border_color = Color("#DFB967")
	var prs := norm.duplicate() as StyleBoxFlat
	prs.bg_color = Color("#422819")
	prs.border_color = Illustrated.BRASS
	prs.set_border_width_all(2)
	var hov_prs := prs.duplicate() as StyleBoxFlat
	hov_prs.bg_color = Color("#4C2F1E")
	b.add_theme_stylebox_override(&"normal", norm)
	b.add_theme_stylebox_override(&"hover", hov)
	b.add_theme_stylebox_override(&"pressed", prs)
	b.add_theme_stylebox_override(&"hover_pressed", hov_prs)
	b.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	b.add_theme_color_override(&"font_color", Illustrated.BONE)
	b.add_theme_color_override(&"font_hover_color", Color("#FFF3D0"))
	b.add_theme_color_override(&"font_focus_color", Color("#FFF3D0"))
	b.add_theme_color_override(&"font_pressed_color", Color("#FFF5D6"))
	b.add_theme_color_override(&"font_hover_pressed_color", Color("#FFF5D6"))


func _build_bbcode_section(v: Dictionary, key: String, box: VBoxContainer) -> void:
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.fit_content = true
	t.scroll_active = false
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_theme_color_override("default_color", Illustrated.INK)
	t.add_theme_font_size_override("normal_font_size", 14 if compact else 15)
	t.add_theme_font_size_override("bold_font_size", 14 if compact else 15)
	t.text = "\n".join(section_lines(v, key, _loc()))
	t.meta_clicked.connect(_on_link)
	box.add_child(t)
	_texts[key] = t


func _build_places(v: Dictionary, box: VBoxContainer) -> void:
	var places: Array = Array(v.get("places", []))
	if places.is_empty():
		var empty := Label.new()
		empty.text = _t("ui.province.no_named_places_recorded_in_this_province")
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		empty.add_theme_color_override("font_color", Color(Illustrated.INK, 0.78))
		empty.add_theme_font_size_override("font_size", 13 if compact else 14)
		box.add_child(empty)
		return
	var ids: Dictionary = v.get("place_ids", {})
	for p in places:
		var card := PanelContainer.new()
		var csb := Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.65), 1, 5.0 if compact else 6.0, 2)
		if compact:
			csb.content_margin_top = 4.0
			csb.content_margin_bottom = 4.0
		card.add_theme_stylebox_override("panel", csb)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(card)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 2 if compact else 3)
		card.add_child(col)
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 4 if compact else 6)
		col.add_child(head)
		var title_flow := HFlowContainer.new()
		title_flow.add_theme_constant_override("h_separation", 4 if compact else 6)
		title_flow.add_theme_constant_override("v_separation", 2)
		title_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(title_flow)
		var nm: String = str(p.get("name", ""))
		if nm == "":
			nm = _t("ui.province.unnamed")
		var han: String = str(p.get("name_han", ""))
		var kind_s: String = _kind_label(str(p.get("kind", "")), _loc())
		var title_s: String = nm + ((" (" + han + ")") if han != "" else "")
		if p.has("id") and ids.has(str(int(p.id))):
			var cid_s: String = str(int(p.id))
			var lb := LinkButton.new()
			lb.name = "PlaceLink_" + cid_s
			lb.text = title_s
			LinkStyle.apply(lb, "person", "neutral", "paper")
			if not lb.has_theme_color_override(&"font_color"):
				for cname in [&"font_color", &"font_focus_color", &"font_pressed_color"]:
					lb.add_theme_color_override(cname, Illustrated.CINNABAR)
				for cname in [&"font_hover_color", &"font_hover_pressed_color"]:
					lb.add_theme_color_override(cname, Illustrated.INK)
			lb.add_theme_font_size_override("font_size", 14 if compact else 15)
			lb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			lb.underline = LinkButton.UNDERLINE_MODE_ALWAYS
			lb.pressed.connect(_on_link.bind(cid_s))
			title_flow.add_child(lb)
		else:
			var nl := Label.new()
			nl.text = title_s
			nl.add_theme_color_override("font_color", Illustrated.INK)
			nl.add_theme_font_size_override("font_size", 14 if compact else 15)
			nl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			title_flow.add_child(nl)
		var kl := Label.new()
		kl.text = "— " + kind_s
		kl.theme_type_variation = &"RowLabel"
		kl.add_theme_color_override("font_color", Color(Illustrated.INK, 0.78))
		kl.add_theme_font_size_override("font_size", 12 if compact else 13)
		kl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		title_flow.add_child(kl)
		if bool(p.get("new", false)):
			var new_b := _badge(_t("ui.province.new"), Illustrated.CINNABAR, Illustrated.BONE, compact)
			new_b.size_flags_horizontal = Control.SIZE_SHRINK_END
			head.add_child(new_b)
		var desc_bb: String = _place_desc_bbcode(p)
		if desc_bb != "":
			var dt := RichTextLabel.new()
			dt.bbcode_enabled = true
			dt.fit_content = true
			dt.scroll_active = false
			dt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			dt.add_theme_color_override("default_color", Color(Illustrated.INK, 0.92))
			dt.add_theme_font_size_override("normal_font_size", 13 if compact else 14)
			dt.add_theme_font_size_override("italics_font_size", 13 if compact else 14)
			dt.text = desc_bb
			col.add_child(dt)
		var pid_resolved: String = str(p.get("place_id", ""))
		if pid_resolved == "" and p.has("id"):
			pid_resolved = str(ids.get(str(int(p.id)), ""))
		if pid_resolved != "":
			_build_place_perk_banner(v, pid_resolved, col)


func _build_economy(v: Dictionary, box: VBoxContainer) -> void:
	var st: Dictionary = v.get("stats", {})
	var prod: Dictionary = st.get("production", {})
	var own: Dictionary = st.get("own_output", {})
	var card_pad: float = 4.0 if compact else 5.0
	var body_fs: int = 13 if compact else 14
	var sub_fs: int = 12 if compact else 13
	var market_id: String = str(v.get("market_id", ""))
	var main_item_id: String = str(st.get("main_good_item", ""))

	if str(v.get("kind", "")) == "wilderness":
		box.add_child(_build_economy_header(_t("ui.province.output_gathered_by_its_neighbours"), market_id, main_item_id, body_fs))
		var own_goods: Array = Array(st.get("own_goods", []))
		var by_cls: Dictionary = Dictionary(st.get("goods_by_class", {}))
		var class_totals: Dictionary = own.duplicate()
		if class_totals.is_empty() and not own_goods.is_empty():
			for raw_og in own_goods:
				if raw_og is Dictionary:
					var og: Dictionary = raw_og as Dictionary
					var gc: String = str(og.get("good_class", ""))
					if gc != "":
						class_totals[gc] = float(class_totals.get(gc, 0.0)) + float(og.get("value", og.get("own_value", 0.0)))
		if class_totals.is_empty():
			var none_o := Label.new()
			none_o.text = _t("ui.province.no_recorded_output")
			none_o.add_theme_color_override("font_color", Color(Illustrated.INK, 0.78))
			none_o.add_theme_font_size_override("font_size", body_fs)
			box.add_child(none_o)
		else:
			var sorted_own: Array[String] = _sorted_class_keys(class_totals)
			var max_own: float = 1.0
			for ck in sorted_own:
				max_own = maxf(max_own, float(class_totals[ck]))
			for ck in sorted_own:
				var cval: float = float(class_totals[ck])
				var cgoods: Array = _class_goods_for(ck, own_goods, by_cls, true)
				box.add_child(_build_class_production_card(ck, cval, max_own, 0.0, cgoods, card_pad, body_fs, sub_fs))
		var to: Array = Array(v.get("passes_to", []))
		if not to.is_empty():
			var sep := ColorRect.new()
			sep.color = Color(Illustrated.BRASS_DIM, 0.45)
			sep.custom_minimum_size = Vector2(0, 1)
			box.add_child(sep)
			var ph := Label.new()
			ph.text = _t("ui.province.passed_on_to")
			ph.theme_type_variation = &"RowLabel"
			ph.add_theme_font_size_override("font_size", body_fs)
			box.add_child(ph)
			for t in to:
				var pcard := PanelContainer.new()
				pcard.add_theme_stylebox_override("panel", Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.55), 1, card_pad, 2))
				pcard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				box.add_child(pcard)
				var pcol := VBoxContainer.new()
				pcol.add_theme_constant_override("separation", 2 if compact else 3)
				pcard.add_child(pcol)
				var who: String = str(t.get("name", "")) if str(t.get("name", "")) != "" else str(t.get("province", ""))
				var share_f: float = float(t.get("share", 0.0))
				var pl := Label.new()
				pl.text = "%s  %d %%" % [who, int(round(share_f * 100.0))]
				pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				pl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				pl.add_theme_color_override("font_color", Illustrated.INK)
				pl.add_theme_font_size_override("font_size", body_fs)
				pcol.add_child(pl)
				pcol.add_child(Illustrated.gauge(share_f, Illustrated.BRASS, 5.0 if compact else 6.0))
		return

	box.add_child(_build_economy_header(_t("ui.province.production_a_season"), market_id, main_item_id, body_fs))
	if prod.is_empty():
		var none_p := Label.new()
		none_p.text = _t("ui.province.no_recorded_output")
		none_p.add_theme_color_override("font_color", Color(Illustrated.INK, 0.78))
		none_p.add_theme_font_size_override("font_size", body_fs)
		box.add_child(none_p)
	else:
		var prod_goods: Array = Array(st.get("production_goods", []))
		var by_cls: Dictionary = Dictionary(st.get("goods_by_class", {}))
		var sorted_prod: Array[String] = _sorted_class_keys(prod)
		var max_prod: float = 1.0
		for ck in sorted_prod:
			max_prod = maxf(max_prod, float(prod[ck]))
		for ck in sorted_prod:
			var cval: float = float(prod[ck])
			var from_wild: float = cval - float(own.get(ck, 0.0))
			var cgoods: Array = _class_goods_for(ck, prod_goods, by_cls, false)
			box.add_child(_build_class_production_card(ck, cval, max_prod, from_wild, cgoods, card_pad, body_fs, sub_fs))
	var sec_items: Array = Array(st.get("secondary_good_items", []))
	var sec_classes: Array = Array(st.get("secondary_goods", []))
	if not sec_items.is_empty() or not sec_classes.is_empty():
		_build_secondary_goods_strip(sec_items, sec_classes, box, sub_fs)
	var sep := ColorRect.new()
	sep.color = Color(Illustrated.BRASS_DIM, 0.45)
	sep.custom_minimum_size = Vector2(0, 1)
	box.add_child(sep)
	var mh := Label.new()
	mh.text = _t("ui.province.market_access")
	mh.theme_type_variation = &"RowLabel"
	mh.add_theme_font_size_override("font_size", body_fs)
	box.add_child(mh)
	var mcard := PanelContainer.new()
	mcard.add_theme_stylebox_override("panel", Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.6), 1, card_pad, 2))
	mcard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(mcard)
	var mcol := VBoxContainer.new()
	mcol.add_theme_constant_override("separation", 2 if compact else 3)
	mcard.add_child(mcol)
	var il := Label.new()
	il.text = _t("ui.province.infrastructure_against_usage", {"p0": int(st.get("infrastructure", 0)), "p1": int(st.get("usage", 0))})
	il.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	il.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	il.add_theme_color_override("font_color", Illustrated.INK)
	il.add_theme_font_size_override("font_size", body_fs)
	mcol.add_child(il)
	if int(st.get("infra_old", 0)) > 0:
		var ol := Label.new()
		ol.text = _t("ui.province.of_which_old_roads_and_porters", {"p0": int(st.infra_old)})
		ol.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ol.add_theme_color_override("font_color", Color(Illustrated.INK, 0.78))
		ol.add_theme_font_size_override("font_size", sub_fs)
		mcol.add_child(ol)
	var acc: Variant = st.get("access", null)
	if acc != null:
		var acc_f: float = clampf(float(acc), 0.0, 1.0)
		var fill_c: Color = Color("#2E6B5E") if acc_f >= 0.8 else (Illustrated.BRASS if acc_f >= 0.5 else Illustrated.CINNABAR)
		mcol.add_child(Illustrated.gauge(acc_f, fill_c, 6.0 if compact else 8.0))


func _build_economy_header(title_text: String, market_id: String, main_item_id: String, body_fs: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "EconomyHeaderRow"
	row.add_theme_constant_override("separation", 6)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hdr := Label.new()
	hdr.name = "EconomyHeading"
	hdr.text = title_text
	hdr.theme_type_variation = &"RowLabel"
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hdr.add_theme_font_size_override("font_size", body_fs)
	row.add_child(hdr)
	var econ_btn := Button.new()
	econ_btn.name = "OpenWorldEconomyBtn"
	econ_btn.text = _t("ui.economy.title_world") + " ›"
	econ_btn.custom_minimum_size = Vector2(0, 32)
	econ_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	econ_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	econ_btn.add_theme_font_size_override(&"font_size", 11 if compact else 12)
	econ_btn.accessibility_name = _t("ui.economy.title_world")
	_style_compact_brass_button(econ_btn)
	TooltipLayer.set_tip(econ_btn, {
		"title": _t("ui.economy.title_world"),
		"summary": _t("ui.province.world_economy_tip"),
	})
	econ_btn.pressed.connect(func(): open_requested.emit("economy", market_id, main_item_id))
	row.add_child(econ_btn)
	return row


static func _sorted_class_keys(totals: Dictionary) -> Array[String]:
	var keys: Array[String] = []
	for k in totals:
		keys.append(str(k))
	keys.sort_custom(func(a: String, b: String) -> bool:
		var va: float = float(totals.get(a, 0.0))
		var vb: float = float(totals.get(b, 0.0))
		if not is_equal_approx(va, vb):
			return va > vb
		return a < b)
	return keys


static func _class_goods_for(class_id: String, flat_goods: Array, by_cls: Dictionary, prefer_flat: bool) -> Array:
	if not prefer_flat and by_cls.has(class_id):
		var bucket: Array = Array(by_cls[class_id])
		if not bucket.is_empty():
			return bucket
	var filtered: Array = []
	for raw_g in flat_goods:
		if raw_g is Dictionary and str((raw_g as Dictionary).get("good_class", "")) == class_id:
			filtered.append(raw_g)
	if not filtered.is_empty():
		return filtered
	if prefer_flat and by_cls.has(class_id):
		return Array(by_cls[class_id])
	return []


func _build_class_production_card(
	class_id: String,
	class_val: float,
	max_class_val: float,
	from_wild: float,
	class_goods: Array,
	card_pad: float,
	body_fs: int,
	sub_fs: int
) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "ClassProdCard_" + class_id
	card.add_theme_stylebox_override("panel", Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.6), 1, card_pad, 2))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2 if compact else 3)
	card.add_child(col)

	var row := HBoxContainer.new()
	row.name = "ClassHeader_" + class_id
	row.add_theme_constant_override("separation", 6 if compact else 8)
	col.add_child(row)
	var cls_tex: Texture2D = trade_good_icon_texture("", class_id)
	if cls_tex != null:
		var cls_px: float = 24.0 if compact else 28.0
		var ic := TextureRect.new()
		ic.name = "ClassIcon_" + class_id
		ic.texture = cls_tex
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		ic.custom_minimum_size = Vector2(cls_px, cls_px)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(ic)
	var gl := Label.new()
	gl.text = good_name(class_id)
	gl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gl.add_theme_color_override("font_color", Illustrated.INK)
	gl.add_theme_font_size_override("font_size", body_fs)
	row.add_child(gl)
	var vl := Label.new()
	vl.text = "%s LT" % _fmt_int(int(round(class_val)))
	vl.theme_type_variation = &"RowLabel"
	vl.add_theme_color_override("font_color", Color("#6E4600"))
	vl.add_theme_font_size_override("font_size", body_fs)
	vl.size_flags_horizontal = Control.SIZE_SHRINK_END
	vl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(vl)

	var share: float = clampf(class_val / maxf(1.0, max_class_val), 0.0, 1.0)
	var gauge: ProgressBar = Illustrated.gauge(share, Illustrated.BRASS, 4.0 if compact else 5.0)
	gauge.name = "ClassShareGauge_" + class_id
	col.add_child(gauge)

	if from_wild > 0.5:
		var wl := Label.new()
		wl.text = _t("ui.province.from_the_wilds", {"p0": _fmt_int(int(round(from_wild)))})
		wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		wl.add_theme_color_override("font_color", Color(Illustrated.INK, 0.78))
		wl.add_theme_font_size_override("font_size", sub_fs)
		col.add_child(wl)

	if not class_goods.is_empty():
		var glist := VBoxContainer.new()
		glist.name = "ClassGoodsList_" + class_id
		glist.add_theme_constant_override("separation", 2 if compact else 3)
		glist.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(glist)
		for raw_g in class_goods:
			if raw_g is Dictionary:
				glist.add_child(_build_trade_good_row(raw_g as Dictionary, sub_fs))
	return card


func _build_trade_good_row(g: Dictionary, sub_fs: int) -> PanelContainer:
	var gid: String = str(g.get("id", ""))
	var gname: String = str(g.get("name", gid))
	var gclass: String = str(g.get("good_class", ""))
	var gval: float = float(g.get("value", g.get("own_value", 0.0)))
	var units_est: float = float(g.get("units_est", 0.0))
	var is_spec: bool = bool(g.get("is_specialty", false))
	var icon_path: String = str(g.get("icon", ""))
	var gtex: Texture2D = _load_art_texture(icon_path) if icon_path != "" else null
	if gtex == null:
		gtex = trade_good_icon_texture(gid, gclass)

	var wrap := PanelContainer.new()
	wrap.name = "TradeGoodItem_" + gid
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())

	var btn := Button.new()
	btn.name = "TradeGoodRow_" + gid
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 32)
	_style_trade_good_row_btn(btn)
	var val_fmt: String = _fmt_int(int(round(gval)))
	btn.accessibility_name = "%s · %s LT%s" % [gname, val_fmt, (" · " + _t("ui.province.specialty_pill") if is_spec else "")]
	var tip: Dictionary = _trade_good_tooltip(g)
	TooltipLayer.set_tip(btn, tip)
	btn.pressed.connect(func(): open_requested.emit("economy", "good:" + gid, ""))
	wrap.add_child(btn)

	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_left", 5)
	pad.add_theme_constant_override("margin_right", 6)
	pad.add_theme_constant_override("margin_top", 2)
	pad.add_theme_constant_override("margin_bottom", 2)
	wrap.add_child(pad)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 5 if compact else 6)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_child(row)

	if gtex != null:
		var ic := TextureRect.new()
		ic.name = "GoodIcon"
		ic.texture = gtex
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		ic.custom_minimum_size = Vector2(22, 22)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(ic)

	var nl := Label.new()
	nl.name = "GoodName"
	nl.text = gname
	nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nl.clip_text = true
	nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nl.add_theme_color_override("font_color", Illustrated.INK)
	nl.add_theme_font_size_override("font_size", sub_fs)
	nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(nl)

	if is_spec:
		var sp := _make_specialty_pill(compact)
		sp.name = "SpecialtyBadge"
		row.add_child(sp)

	var out_s: String = "%s LT" % val_fmt
	if units_est >= 0.5:
		out_s += " (≈%s)" % _fmt_int(int(round(units_est)))
	var vl := Label.new()
	vl.name = "GoodOutput"
	vl.text = out_s
	vl.theme_type_variation = &"RowLabel"
	vl.add_theme_color_override("font_color", Color("#6E4600"))
	vl.add_theme_font_size_override("font_size", 11 if compact else 12)
	vl.size_flags_horizontal = Control.SIZE_SHRINK_END
	vl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(vl)
	return wrap


func _build_secondary_goods_strip(sec_items: Array, sec_classes: Array, box: VBoxContainer, sub_fs: int) -> void:
	var wrap := VBoxContainer.new()
	wrap.name = "SecondaryGoodsSection"
	wrap.add_theme_constant_override("separation", 3)
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(wrap)

	var lbl := Label.new()
	lbl.text = _t("ui.province.also_known_for_label")
	lbl.add_theme_color_override("font_color", Color(Illustrated.INK, 0.85))
	lbl.add_theme_font_size_override("font_size", sub_fs)
	wrap.add_child(lbl)

	var flow := HFlowContainer.new()
	flow.name = "SecondaryGoodsChips"
	flow.add_theme_constant_override("h_separation", 5)
	flow.add_theme_constant_override("v_separation", 4)
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.add_child(flow)

	if not sec_items.is_empty():
		for raw_si in sec_items:
			if not (raw_si is Dictionary):
				continue
			var si: Dictionary = raw_si as Dictionary
			var sid: String = str(si.get("id", ""))
			var sname: String = str(si.get("name", sid))
			var scls: String = str(si.get("good_class", ""))
			var is_spec: bool = bool(si.get("is_specialty", false))
			var sicon_p: String = str(si.get("icon", ""))
			var stex: Texture2D = _load_art_texture(sicon_p) if sicon_p != "" else null
			if stex == null:
				stex = trade_good_icon_texture(sid, scls)

			var chip := PanelContainer.new()
			chip.name = "SecondaryGoodChip_" + sid
			chip.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
			var cbtn := Button.new()
			cbtn.name = "SecondaryGoodBtn_" + sid
			cbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cbtn.size_flags_vertical = Control.SIZE_EXPAND_FILL
			cbtn.custom_minimum_size = Vector2(0, 32)
			_style_trade_good_row_btn(cbtn)
			cbtn.accessibility_name = sname
			var ctip: Dictionary = _trade_good_tooltip(si)
			TooltipLayer.set_tip(cbtn, ctip)
			cbtn.pressed.connect(func(): open_requested.emit("economy", "good:" + sid, ""))
			chip.add_child(cbtn)

			var cpad := MarginContainer.new()
			cpad.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cpad.add_theme_constant_override("margin_left", 5)
			cpad.add_theme_constant_override("margin_right", 6)
			cpad.add_theme_constant_override("margin_top", 2)
			cpad.add_theme_constant_override("margin_bottom", 2)
			chip.add_child(cpad)

			var crow := HBoxContainer.new()
			crow.mouse_filter = Control.MOUSE_FILTER_IGNORE
			crow.add_theme_constant_override("separation", 4)
			cpad.add_child(crow)
			if stex != null:
				var cic := TextureRect.new()
				cic.name = "ChipIcon"
				cic.texture = stex
				cic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				cic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				cic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
				cic.custom_minimum_size = Vector2(18, 18)
				cic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				cic.mouse_filter = Control.MOUSE_FILTER_IGNORE
				crow.add_child(cic)
			var cl := Label.new()
			cl.text = ("✦ " + sname) if is_spec else sname
			cl.add_theme_color_override("font_color", Illustrated.CINNABAR if is_spec else Illustrated.INK)
			cl.add_theme_font_size_override("font_size", 11 if compact else 12)
			cl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			crow.add_child(cl)
			flow.add_child(chip)
	else:
		for raw_sc in sec_classes:
			var sc: String = str(raw_sc)
			var stex: Texture2D = trade_good_icon_texture("", sc)
			var chip := PanelContainer.new()
			chip.name = "SecondaryClassChip_" + sc
			var csb := Illustrated.recess(Color("#EFE4C6"), Color(Illustrated.BRASS_DIM, 0.55), 1, 3.0, 3)
			csb.content_margin_left = 5.0
			csb.content_margin_right = 6.0
			csb.content_margin_top = 2.0
			csb.content_margin_bottom = 2.0
			chip.add_theme_stylebox_override(&"panel", csb)
			var crow := HBoxContainer.new()
			crow.add_theme_constant_override("separation", 4)
			chip.add_child(crow)
			if stex != null:
				var cic := TextureRect.new()
				cic.name = "ChipIcon"
				cic.texture = stex
				cic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				cic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				cic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
				cic.custom_minimum_size = Vector2(18, 18)
				cic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				cic.mouse_filter = Control.MOUSE_FILTER_IGNORE
				crow.add_child(cic)
			var cl := Label.new()
			cl.text = good_name(sc)
			cl.add_theme_color_override("font_color", Illustrated.INK)
			cl.add_theme_font_size_override("font_size", 11 if compact else 12)
			cl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			crow.add_child(cl)
			flow.add_child(chip)


static func _style_trade_good_row_btn(b: Button) -> void:
	var norm := StyleBoxFlat.new()
	norm.bg_color = Color("#EDE2C4")
	norm.border_color = Color(Illustrated.BRASS_DIM, 0.45)
	norm.set_border_width_all(1)
	norm.set_corner_radius_all(3)
	var hov := norm.duplicate() as StyleBoxFlat
	hov.bg_color = Color("#F5EBD0")
	hov.border_color = Color("#6E4600")
	var prs := norm.duplicate() as StyleBoxFlat
	prs.bg_color = Color("#E1D2AA")
	prs.border_color = Color("#6E4600")
	b.add_theme_stylebox_override(&"normal", norm)
	b.add_theme_stylebox_override(&"hover", hov)
	b.add_theme_stylebox_override(&"pressed", prs)
	b.add_theme_stylebox_override(&"hover_pressed", prs)
	b.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))


func _make_specialty_pill(is_compact: bool) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#F5E2B8")
	sb.border_color = Illustrated.CINNABAR
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 4.0
	sb.content_margin_right = 4.0
	sb.content_margin_top = 0.0
	sb.content_margin_bottom = 0.0
	p.add_theme_stylebox_override(&"panel", sb)
	var l := Label.new()
	l.text = _t("ui.province.specialty_pill")
	l.add_theme_color_override("font_color", Illustrated.CINNABAR)
	l.add_theme_font_size_override("font_size", 10 if is_compact else 11)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(l)
	return p


func _trade_good_tooltip(g: Dictionary) -> Dictionary:
	var gname: String = str(g.get("name", g.get("id", "")))
	var gclass: String = str(g.get("good_class", ""))
	var gval: float = float(g.get("value", g.get("own_value", 0.0)))
	var own_v: float = float(g.get("own_value", gval))
	var wild_v: float = float(g.get("from_wilds", 0.0))
	var unit_v: float = float(g.get("unit_value", 0.0))
	var units_est: float = float(g.get("units_est", 0.0))
	var rarity: int = int(g.get("rarity", 0))
	var elem_k: String = str(g.get("element", "")).to_lower()
	var elem_lbl: String = str(_ELEMENT_LABELS.get(elem_k, elem_k.capitalize())) if elem_k != "" else ""
	var is_spec: bool = bool(g.get("is_specialty", false))
	var lines: Array[String] = []
	if unit_v > 0.0:
		lines.append(_t("ui.province.good_unit_value", {"p0": _fmt_int(int(round(unit_v)))}))
	if rarity > 0 or elem_lbl != "":
		var re_bits: Array[String] = []
		if rarity > 0:
			re_bits.append(_t("ui.province.good_rarity", {"p0": rarity}))
		if elem_lbl != "":
			re_bits.append(_t("ui.province.good_element", {"p0": elem_lbl}))
		lines.append(" · ".join(re_bits))
	if wild_v > 0.5:
		lines.append(_t("ui.province.good_own_and_wilds", {
			"p0": _fmt_int(int(round(own_v))),
			"p1": _fmt_int(int(round(wild_v))),
		}))
	elif own_v > 0.0:
		lines.append(_t("ui.province.good_own_output_season", {"p0": _fmt_int(int(round(own_v)))}))
	if is_spec:
		lines.append(_t("ui.province.good_regional_specialty_desc"))
	lines.append(_t("ui.province.good_inspect_world_tip"))
	var gval_fmt: String = _fmt_int(int(round(gval)))
	var fact_s: String = _t("ui.province.good_output_season_units", {
		"p0": gval_fmt,
		"p1": _fmt_int(int(round(units_est))),
	}) if units_est >= 0.5 else _t("ui.province.good_output_season", {"p0": gval_fmt})
	return {
		"title": gname + (" ✦" if is_spec else ""),
		"fact": fact_s if gval > 0.0 else good_name(gclass),
		"summary": good_name(gclass) if gclass != "" else gname,
		"lines": lines,
	}


## Collapses identical duplicate building entries (same kind, name, level, state, target) into grouped rows in
## first-seen order: [{item: Dictionary, count: int}, ...].
static func group_buildings(buildings: Array) -> Array:
	var groups: Array = []
	var index_by_key: Dictionary = {}
	for raw in buildings:
		var it: Dictionary = raw if raw is Dictionary else {}
		var gk: String = "%s|%s|%d|%s|%d" % [
			str(it.get("kind", "")),
			str(it.get("name", it.get("kind", ""))),
			int(it.get("level", 1)),
			str(it.get("state", "active")),
			int(it.get("target", 0)),
		]
		if index_by_key.has(gk):
			var pos: int = int(index_by_key[gk])
			groups[pos]["count"] = int(groups[pos]["count"]) + 1
		else:
			index_by_key[gk] = groups.size()
			groups.append({"item": it, "count": 1})
	return groups


## Builds the EU4-style Buildings & Great Projects wing (3 stacked sections: Great Projects, 4-col Buildings,
## and 2x3 Province Values) inside [param box]. Registers the "works" heading for [method section_keys].
func _build_works_wing(v: Dictionary, box: VBoxContainer) -> void:
	# Wing heading bar (registers "works" in section_keys() and gives a crisp EU4 brass title + close button)
	var wh_row := HBoxContainer.new()
	wh_row.name = "WorksWingHeader"
	wh_row.add_theme_constant_override("separation", 6)
	box.add_child(wh_row)
	var wh := Label.new()
	wh.name = "WorksWingTitle"
	wh.text = ("%s & %s" % [_t("ui.province.buildings"), _t("ui.province.works")]).to_upper()
	wh.theme_type_variation = &"RowLabel"
	wh.focus_mode = Control.FOCUS_ALL
	wh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wh.add_theme_color_override(&"font_color", Illustrated.BRASS)
	wh.add_theme_font_size_override(&"font_size", 12 if compact else 13)
	wh.accessibility_name = _t("ui.province.works")
	wh_row.add_child(wh)
	if not _headings.has("works"):
		_headings["works"] = wh
		_heading_order.append("works")
	if not _is_stacked_wing():
		var close_w := Button.new()
		close_w.name = "WorksWingCloseBtn"
		close_w.text = "◀"
		close_w.custom_minimum_size = Vector2(24, 24)
		close_w.accessibility_name = _t("ui.focus.close")
		TooltipLayer.set_tip(close_w, {"title": _t("ui.province.works"), "summary": _t("ui.focus.close_esc")})
		_style_compact_brass_button(close_w)
		close_w.pressed.connect(func(): set_works_wing_open(false))
		wh_row.add_child(close_w)

	var wing_rule := ColorRect.new()
	wing_rule.color = Color(Illustrated.BRASS, 0.55)
	wing_rule.custom_minimum_size = Vector2(0, 1)
	box.add_child(wing_rule)

	# Section A (Top): Great Projects — omitted at 0 px when great_projects is empty
	_build_great_projects(v, box)

	# Section B (Middle): 4-Column Illustrated Buildings Slot Grid + Inline Action Strip / Visual Build Picker
	_build_buildings_section(v, box)

	# Section C (Bottom): 2x3 Compact Province Values Stat Grid
	_build_province_values_section(v, box)


static func _style_compact_brass_button(b: Button) -> void:
	var norm := StyleBoxFlat.new()
	norm.bg_color = Color("#2A1A12")
	norm.border_color = Illustrated.BRASS
	norm.set_border_width_all(1)
	norm.set_corner_radius_all(3)
	norm.content_margin_left = 5.0
	norm.content_margin_right = 5.0
	norm.content_margin_top = 2.0
	norm.content_margin_bottom = 2.0
	var hov := norm.duplicate() as StyleBoxFlat
	hov.bg_color = Color("#3D2619")
	hov.border_color = Color("#F0CF78")
	var prs := norm.duplicate() as StyleBoxFlat
	prs.bg_color = Color("#1C110B")
	var dis := norm.duplicate() as StyleBoxFlat
	dis.bg_color = Color("#21150F")
	dis.border_color = Color(Illustrated.SEPIA, 0.7)
	b.add_theme_stylebox_override(&"normal", norm)
	b.add_theme_stylebox_override(&"hover", hov)
	b.add_theme_stylebox_override(&"pressed", prs)
	b.add_theme_stylebox_override(&"hover_pressed", prs)
	b.add_theme_stylebox_override(&"disabled", dis)
	b.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	b.add_theme_color_override(&"font_color", Illustrated.BONE)
	b.add_theme_color_override(&"font_hover_color", Color("#FFF3D0"))
	b.add_theme_color_override(&"font_pressed_color", Illustrated.BRASS)
	b.add_theme_color_override(&"font_disabled_color", Color("#9E8E72"))


func _build_buildings_section(v: Dictionary, box: VBoxContainer) -> void:
	var st: Dictionary = v.get("stats", {})
	var b: Array = Array(st.get("buildings", []))
	var slots: int = int(st.get("slots", 0))
	var orders: Array = Array(v.get("orders", []))
	var orders_by_kind: Dictionary = {}
	for raw_o in orders:
		if raw_o is Dictionary:
			var od: Dictionary = raw_o as Dictionary
			orders_by_kind[str(od.get("kind", ""))] = od
	var over_cap: bool = b.size() > slots
	var body_fs: int = 12 if compact else 13
	var sub_fs: int = 11 if compact else 12

	var sec_panel := PanelContainer.new()
	sec_panel.name = "BuildingsSection"
	sec_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var spsb := Illustrated.recess(Illustrated.PAPER, Color(Illustrated.BRASS_DIM, 0.85), 1, 5.0 if compact else 6.0, 3)
	sec_panel.add_theme_stylebox_override(&"panel", spsb)
	box.add_child(sec_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4 if compact else 5)
	sec_panel.add_child(col)

	# Header: BUILDINGS + used / slots + optional OverCap badge
	var hdr_row := HBoxContainer.new()
	hdr_row.name = "BuildingsHeader"
	hdr_row.add_theme_constant_override("separation", 6)
	col.add_child(hdr_row)
	var hdr := Label.new()
	hdr.name = "BuildingsCount"
	hdr.text = "%s  %d / %d" % [_t("ui.province.buildings").to_upper(), b.size(), slots]
	hdr.theme_type_variation = &"RowLabel"
	hdr.add_theme_font_size_override(&"font_size", body_fs)
	hdr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_row.add_child(hdr)
	if over_cap:
		var severe: bool = slots <= 0 or b.size() >= slots * 2
		var over_col: Color = Illustrated.CINNABAR if severe else Color("#7A4A10")
		hdr.add_theme_color_override(&"font_color", over_col)
		var over_badge := _badge(_t("ui.province.over_cap"), over_col, Illustrated.BONE, compact)
		over_badge.name = "OverCapBadge"
		TooltipLayer.set_tip(over_badge, {
			"title": _t("ui.province.buildings_over_cap"),
			"fact": "%d / %d (+%d)" % [b.size(), slots, b.size() - slots],
			"summary": _t("ui.province.this_province_holds_more_buildings_than_its"),
		})
		hdr_row.add_child(over_badge)

	# 4-Column EU4 Illustrated Building Slot Grid
	var tile_px: int = 54 if compact else 62
	var grid := GridContainer.new()
	grid.name = "BuildingsGrid"
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 4 if compact else 5)
	grid.add_theme_constant_override("v_separation", 4 if compact else 5)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(grid)

	var grouped: Array = group_buildings(b)
	var selected_entry: Dictionary = {}
	for gi in grouped.size():
		var entry: Dictionary = grouped[gi]
		var it: Dictionary = entry["item"]
		var count: int = int(entry["count"])
		var bkey: String = "%s|%d|%s|%d" % [str(it.get("kind", "")), int(it.get("level", 1)), str(it.get("state", "active")), gi]
		var is_sel: bool = _selected_building_key == bkey
		if is_sel:
			selected_entry = {"entry": entry, "key": bkey, "index": gi}
		var tile: Control = _make_building_tile(it, count, gi, bkey, is_sel, tile_px, orders_by_kind)
		grid.add_child(tile)

	var open_empty: int = maxi(0, slots - b.size())
	for ei in open_empty:
		var etile: Control = _make_empty_slot_tile(ei, tile_px)
		grid.add_child(etile)

	# Fill remaining cells cleanly to 8 (or 12) locked future slots like EU4
	var shown_count: int = grouped.size() + open_empty
	var target_total: int = 8 if shown_count <= 8 else (12 if shown_count <= 12 else ((shown_count + 3) / 4) * 4)
	var locked_count: int = maxi(0, target_total - shown_count)
	var base_dev: int = int(st.get("development", 0))
	for li in locked_count:
		var req_dev: int = maxi(base_dev + (li + 1) * 5, (slots + li + 1) * 5)
		grid.add_child(_make_locked_slot_tile(li, req_dev, tile_px))

	# Inline Selected Building Action Strip (shown right under the 4-col grid when a built tile is clicked)
	var selected_kind: String = ""
	if not selected_entry.is_empty():
		selected_kind = str((selected_entry["entry"] as Dictionary).get("item", {}).get("kind", ""))
		_build_selected_building_strip(v, selected_entry["entry"] as Dictionary, orders_by_kind, col)

	# Visual Build Picker (toggled when clicking an empty '+' slot)
	if _build_picker_open:
		_build_visual_build_picker(v, orders, col)
	elif not orders.is_empty():
		_build_fund_orders_strip(v, orders, col, selected_kind)

	var infra := Label.new()
	infra.name = "WorksRoadRiverNote"
	infra.text = _t("ui.province.road_tiles_river_tiles", {"p0": int(v.get("road_tiles", 0)), "p1": int(v.get("river_tiles", 0))})
	infra.theme_type_variation = &"RowLabel"
	infra.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	infra.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	infra.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.78))
	infra.add_theme_font_size_override(&"font_size", sub_fs)
	col.add_child(infra)


func _make_building_tile(it: Dictionary, count: int, gi: int, bkey: String, is_sel: bool, tile_px: int, orders_by_kind: Dictionary) -> PanelContainer:
	var bkind: String = str(it.get("kind", ""))
	var bname: String = _t_dyn(str(it.get("name", bkind)))
	var lv: int = int(it.get("level", 1))
	var state_s: String = str(it.get("state", "active"))
	var target_lv: int = int(it.get("target", lv + 1))

	var border_c: Color = Color("#F0CF78") if is_sel else Illustrated.BRASS
	var bg_c: Color = Color("#342115") if is_sel else Color("#241710")
	var status_glyph: String = ""
	var status_bg: Color = Color("#14523B")
	match state_s:
		"building":
			if not is_sel:
				border_c = Color("#5A9BE0")
			status_glyph = "%ds" % maxi(1, target_lv - lv)
			status_bg = Color("#1F4580")
		"unpaid":
			if not is_sel:
				border_c = Color("#D48B28")
			status_glyph = "!"
			status_bg = Color("#6E4600")
		"ruined":
			if not is_sel:
				border_c = Color("#B52B2B")
			status_glyph = "✗"
			status_bg = Illustrated.CINNABAR

	var tile := PanelContainer.new()
	tile.name = "BuildingTile_%d" % gi
	tile.custom_minimum_size = Vector2(tile_px, tile_px)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var tsb := Illustrated.box(bg_c, border_c, 2 if (is_sel or state_s != "active") else 1, 2.0, 4)
	tile.add_theme_stylebox_override(&"panel", tsb)

	var overlay := Control.new()
	overlay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	overlay.size_flags_vertical = Control.SIZE_EXPAND_FILL
	overlay.clip_contents = true
	tile.add_child(overlay)

	# Clickable transparent hit button spanning tile
	var hit := Button.new()
	hit.name = "BuildingTileBtn_%d" % gi
	hit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hit.flat = true
	var empty_sb := StyleBoxEmpty.new()
	var hov_sb := StyleBoxFlat.new()
	hov_sb.bg_color = Color(0.95, 0.85, 0.62, 0.14)
	hit.add_theme_stylebox_override(&"normal", empty_sb)
	hit.add_theme_stylebox_override(&"hover", hov_sb)
	hit.add_theme_stylebox_override(&"pressed", hov_sb)
	hit.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	hit.accessibility_name = "%s · %s" % [bname, _t("ui.abode.level", {"p0": lv})]
	hit.pressed.connect(func():
		_selected_building_key = "" if _selected_building_key == bkey else bkey
		_build_picker_open = false
		_rebuild_in_place())
	overlay.add_child(hit)

	# Painted 128x128 building icon (strict ResourceLoader; clean tinted fallback if missing)
	var icon_tex: Texture2D = building_icon_texture(bkind)
	var icon_rect := TextureRect.new()
	icon_rect.name = "BuildingIcon"
	icon_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon_rect.offset_left = 4.0
	icon_rect.offset_top = 4.0
	icon_rect.offset_right = -4.0
	icon_rect.offset_bottom = -4.0
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if icon_tex != null:
		icon_rect.texture = icon_tex
		if state_s == "ruined":
			icon_rect.modulate = Color(0.70, 0.45, 0.45, 0.90)
		elif state_s == "unpaid":
			icon_rect.modulate = Color(0.75, 0.68, 0.55, 0.88)
	else:
		icon_rect.texture = Illustrated.tex("res://assets/icons/ui/win_provinces.png")
		icon_rect.modulate = Color(Illustrated.BRASS, 0.72)
	overlay.add_child(icon_rect)

	# Top-left grouped multiplier badge (xN when count > 1)
	if count > 1:
		var mult := PanelContainer.new()
		mult.name = "CountBadge"
		mult.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mult.set_anchors_preset(Control.PRESET_TOP_LEFT)
		mult.offset_left = 2.0
		mult.offset_top = 2.0
		var msb := Illustrated.recess(Color("#5E4316"), Illustrated.BRASS, 1, 2.0, 2)
		msb.content_margin_left = 3.0
		msb.content_margin_right = 3.0
		msb.content_margin_top = 0.0
		msb.content_margin_bottom = 0.0
		mult.add_theme_stylebox_override(&"panel", msb)
		var ml := Label.new()
		ml.text = "×%d" % count
		ml.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ml.add_theme_font_size_override(&"font_size", 10)
		ml.add_theme_color_override(&"font_color", Color("#FFF5D6"))
		mult.add_child(ml)
		overlay.add_child(mult)

	# Top-right non-colour status badge (building / unpaid / ruined)
	if status_glyph != "":
		var st_p := PanelContainer.new()
		st_p.name = "BuildingStateGlyph"
		st_p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		st_p.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		st_p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		st_p.offset_right = -2.0
		st_p.offset_top = 2.0
		var ssb := Illustrated.recess(status_bg, Illustrated.BRASS_DIM, 1, 2.0, 2)
		ssb.content_margin_left = 3.0
		ssb.content_margin_right = 3.0
		ssb.content_margin_top = 0.0
		ssb.content_margin_bottom = 0.0
		st_p.add_theme_stylebox_override(&"panel", ssb)
		var sl := Label.new()
		sl.text = status_glyph
		sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sl.add_theme_font_size_override(&"font_size", 10)
		sl.add_theme_color_override(&"font_color", Illustrated.BONE)
		st_p.add_child(sl)
		overlay.add_child(st_p)

	# Bottom-right level badge (Lv N)
	var lv_p := PanelContainer.new()
	lv_p.name = "BuildingLevelBadge"
	lv_p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lv_p.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	lv_p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	lv_p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	lv_p.offset_right = -2.0
	lv_p.offset_bottom = -2.0
	var lsb := Illustrated.recess(Color(0.10, 0.06, 0.04, 0.90), Illustrated.BRASS_DIM, 1, 2.0, 2)
	lsb.content_margin_left = 4.0
	lsb.content_margin_right = 4.0
	lsb.content_margin_top = 0.0
	lsb.content_margin_bottom = 0.0
	lv_p.add_theme_stylebox_override(&"panel", lsb)
	var lvl_lbl := Label.new()
	lvl_lbl.text = "Lv %d" % lv
	lvl_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lvl_lbl.add_theme_font_size_override(&"font_size", 10)
	lvl_lbl.add_theme_color_override(&"font_color", Illustrated.BONE)
	lv_p.add_child(lvl_lbl)
	overlay.add_child(lv_p)

	# Structured TooltipLayer breakdown on hover/focus
	var st_plain: String = _state_plain(it)
	var tip_lines: Array[String] = [
		"%s  %s" % [_t("ui.abode.level", {"p0": lv}), level_pips(lv)],
	]
	if st_plain != "":
		tip_lines.append(st_plain)
	if orders_by_kind.has(bkind):
		var od: Dictionary = orders_by_kind[bkind] as Dictionary
		var owhat: String = _t("ui.province.repair_level_d" if bool(od.get("repair", false)) else "ui.province.level_d", {"p0": int(od.get("level", 1))})
		tip_lines.append("%s: %s (%s)" % [_t("ui.province.fund"), owhat, _t("ui.province.linh_thach", {"p0": int(od.get("cost", 0))})])
	var tip_dict := {
		"title": bname + ((" ×%d" % count) if count > 1 else ""),
		"fact": "Lv %d" % lv,
		"summary": st_plain if st_plain != "" else _t("ui.province.buildings"),
		"lines": tip_lines,
	}
	TooltipLayer.set_tip(tile, tip_dict)
	TooltipLayer.set_tip(hit, tip_dict)
	return tile


func _make_empty_slot_tile(ei: int, tile_px: int) -> PanelContainer:
	var tile := PanelContainer.new()
	tile.name = "EmptySlotTile_%d" % ei
	tile.custom_minimum_size = Vector2(tile_px, tile_px)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var border_c: Color = Illustrated.BRASS if _build_picker_open else Color(Illustrated.BRASS_DIM, 0.75)
	var tsb := Illustrated.recess(Color("#241710"), border_c, 2 if _build_picker_open else 1, 2.0, 4)
	tile.add_theme_stylebox_override(&"panel", tsb)
	var btn := Button.new()
	btn.name = "EmptySlotBtn_%d" % ei
	btn.text = "+"
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	btn.flat = true
	var empty_sb := StyleBoxEmpty.new()
	var hov_sb := StyleBoxFlat.new()
	hov_sb.bg_color = Color(0.79, 0.64, 0.35, 0.16)
	btn.add_theme_stylebox_override(&"normal", empty_sb)
	btn.add_theme_stylebox_override(&"hover", hov_sb)
	btn.add_theme_stylebox_override(&"pressed", hov_sb)
	btn.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	btn.add_theme_font_size_override(&"font_size", 22 if compact else 26)
	btn.add_theme_color_override(&"font_color", Illustrated.BRASS)
	btn.add_theme_color_override(&"font_hover_color", Color("#FFF3D0"))
	btn.accessibility_name = _t("ui.province.empty_slot")
	var etip := {
		"title": _t("ui.province.empty_slot"),
		"summary": _t("ui.province.fund_for_your_sect"),
	}
	TooltipLayer.set_tip(btn, etip)
	TooltipLayer.set_tip(tile, etip)
	btn.pressed.connect(func():
		_build_picker_open = not _build_picker_open
		_selected_building_key = ""
		_rebuild_in_place())
	if ei == 0:
		_gp_trigger_btns["empty_slot"] = btn
	tile.add_child(btn)
	return tile


func _make_locked_slot_tile(li: int, req_dev: int, tile_px: int) -> PanelContainer:
	var tile := PanelContainer.new()
	tile.name = "LockedSlotTile_%d" % li
	tile.custom_minimum_size = Vector2(tile_px, tile_px)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tile.focus_mode = Control.FOCUS_ALL
	var tsb := Illustrated.recess(Color("#1A110C"), Color(Illustrated.SEPIA, 0.45), 1, 4.0, 4)
	tile.add_theme_stylebox_override(&"panel", tsb)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 2)
	tile.add_child(col)
	var lock_ic := TextureRect.new()
	lock_ic.name = "LockedSlotIcon"
	lock_ic.texture = Illustrated.tex("res://assets/icons/ui/status_lock.png")
	lock_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lock_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	lock_ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	lock_ic.custom_minimum_size = Vector2(18 if compact else 22, 18 if compact else 22)
	lock_ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lock_ic.modulate = Color(Illustrated.BRASS_DIM, 0.72)
	lock_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(lock_ic)
	var req_lbl := Label.new()
	req_lbl.name = "LockedSlotReq"
	req_lbl.text = "%s %d" % [_t("ui.province.dev"), req_dev]
	req_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	req_lbl.add_theme_font_size_override(&"font_size", 10)
	req_lbl.add_theme_color_override(&"font_color", Color(Illustrated.BONE, 0.55))
	col.add_child(req_lbl)
	tile.accessibility_name = "%s (%s %d)" % [_t("ui.common.locked"), _t("ui.province.development"), req_dev]
	TooltipLayer.set_tip(tile, {
		"title": _t("ui.common.locked"),
		"fact": "%s %d" % [_t("ui.province.development"), req_dev],
		"summary": _t("ui.province.built_levels_plus_population_units_a_display"),
	})
	return tile


func _build_selected_building_strip(v: Dictionary, entry: Dictionary, orders_by_kind: Dictionary, parent: Control) -> void:
	var it: Dictionary = entry["item"]
	var count: int = int(entry["count"])
	var bkind: String = str(it.get("kind", ""))
	var bname: String = _t_dyn(str(it.get("name", bkind)))
	var lv: int = int(it.get("level", 1))
	var state_s: String = str(it.get("state", "active"))
	var body_fs: int = 12 if compact else 13
	var sub_fs: int = 11 if compact else 12

	var strip := PanelContainer.new()
	strip.name = "BuildingActionStrip"
	strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip.add_theme_stylebox_override(&"panel", Illustrated.recess(Color("#EDE1BE"), Illustrated.BRASS, 1, 6.0, 3))
	parent.add_child(strip)
	var scol := VBoxContainer.new()
	scol.add_theme_constant_override("separation", 4)
	strip.add_child(scol)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	scol.add_child(top)
	var ic := TextureRect.new()
	ic.texture = building_icon_texture(bkind) if building_icon_texture(bkind) != null else Illustrated.tex("res://assets/icons/ui/win_provinces.png")
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.custom_minimum_size = Vector2(28, 28)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(ic)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 1)
	top.add_child(info)
	var nm_row := HBoxContainer.new()
	nm_row.add_theme_constant_override("separation", 5)
	info.add_child(nm_row)
	var nm := Label.new()
	nm.name = "BuildingName"
	nm.text = bname + ((" ×%d" % count) if count > 1 else "")
	nm.autowrap_mode = TextServer.AUTOWRAP_OFF
	nm.add_theme_color_override(&"font_color", Illustrated.INK)
	nm.add_theme_font_size_override(&"font_size", body_fs)
	nm_row.add_child(nm)
	var pips := Label.new()
	pips.name = "BuildingPips"
	pips.text = "%s  %s" % [_t("ui.abode.level", {"p0": lv}), level_pips(lv)]
	pips.add_theme_color_override(&"font_color", Illustrated.GILT)
	pips.add_theme_font_size_override(&"font_size", sub_fs)
	info.add_child(pips)

	if state_s != "active":
		var st_lbl: String = _state_plain(it)
		var bg: Color = Illustrated.CINNABAR if state_s in ["ruined", "unpaid"] else Color("#5E4316")
		var badge := _badge(st_lbl, bg, Illustrated.BONE, compact)
		badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		scol.add_child(badge)

	if state_s == "active" and bkind == "talisman_hall":
		var open_ts := Button.new()
		open_ts.name = "OpenTalismanWorkshop_talisman_hall"
		open_ts.text = _t("ui.abode.open_talisman_workshop")
		open_ts.theme_type_variation = &"TextButton"
		open_ts.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		open_ts.accessibility_name = _t("ui.province.open_talisman_workshop_from_talisman_hall")
		TooltipLayer.set_tip(open_ts, {
			"title": _t("ui.abode.talisman_workshop"),
			"summary": _t("ui.province.open_the_talisman_workshop_tab_1_with_this_t"),
		})
		open_ts.pressed.connect(func(): open_requested.emit("talismans", "tab:0|return:map", ""))
		scol.add_child(open_ts)

	if orders_by_kind.has(bkind):
		var od: Dictionary = orders_by_kind[bkind] as Dictionary
		_build_fund_order_row(v, od, scol, "SelectedFund_")


func _build_visual_build_picker(v: Dictionary, orders: Array, parent: Control) -> void:
	var sub_fs: int = 11 if compact else 12
	var picker := PanelContainer.new()
	picker.name = "VisualBuildPicker"
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.add_theme_stylebox_override(&"panel", Illustrated.recess(Color("#EDE1BE"), Illustrated.BRASS, 1, 6.0, 3))
	parent.add_child(picker)
	var pcol := VBoxContainer.new()
	pcol.add_theme_constant_override("separation", 5)
	picker.add_child(pcol)
	var phdr := HBoxContainer.new()
	phdr.add_theme_constant_override("separation", 6)
	pcol.add_child(phdr)
	var pt := Label.new()
	pt.text = _t("ui.province.fund_for_your_sect")
	pt.theme_type_variation = &"RowLabel"
	pt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pt.add_theme_font_size_override(&"font_size", 12 if compact else 13)
	phdr.add_child(pt)
	var pclose := Button.new()
	pclose.name = "CloseBuildPickerBtn"
	pclose.text = "×"
	pclose.custom_minimum_size = Vector2(24, 24)
	pclose.accessibility_name = _t("ui.common.dismiss")
	_style_compact_brass_button(pclose)
	pclose.pressed.connect(func():
		_build_picker_open = false
		_rebuild_in_place())
	phdr.add_child(pclose)
	if orders.is_empty():
		var none_l := Label.new()
		none_l.text = _t("ui.province.empty_slot")
		none_l.add_theme_font_size_override(&"font_size", sub_fs)
		none_l.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.78))
		pcol.add_child(none_l)
		return
	for o in orders:
		if o is Dictionary:
			_build_fund_order_row(v, o as Dictionary, pcol, "Fund_")


func _build_fund_orders_strip(v: Dictionary, orders: Array, parent: Control, skip_kind: String = "") -> void:
	var visible_orders: Array = []
	for o in orders:
		if o is Dictionary and (skip_kind == "" or str((o as Dictionary).get("kind", "")) != skip_kind):
			visible_orders.append(o)
	if visible_orders.is_empty():
		return
	var sep := ColorRect.new()
	sep.color = Color(Illustrated.BRASS_DIM, 0.45)
	sep.custom_minimum_size = Vector2(0, 1)
	parent.add_child(sep)
	var oh := Label.new()
	oh.name = "FundOrdersHeading"
	oh.text = _t("ui.province.fund_for_your_sect")
	oh.theme_type_variation = &"RowLabel"
	oh.add_theme_font_size_override(&"font_size", 12 if compact else 13)
	parent.add_child(oh)
	for o in visible_orders:
		_build_fund_order_row(v, o as Dictionary, parent, "Fund_")


func _build_fund_order_row(v: Dictionary, o: Dictionary, parent: Control, btn_prefix: String) -> void:
	var body_fs: int = 12 if compact else 13
	var sub_fs: int = 11 if compact else 12
	var okind: String = str(o.get("kind", ""))
	var ocard := PanelContainer.new()
	var osb := Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.7), 1, 4.0 if compact else 5.0, 2)
	ocard.add_theme_stylebox_override(&"panel", osb)
	ocard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(ocard)
	var orow := HBoxContainer.new()
	orow.add_theme_constant_override("separation", 6)
	ocard.add_child(orow)
	var oic := TextureRect.new()
	oic.texture = building_icon_texture(okind) if building_icon_texture(okind) != null else Illustrated.tex("res://assets/icons/ui/win_provinces.png")
	oic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	oic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	oic.custom_minimum_size = Vector2(28, 28)
	oic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	orow.add_child(oic)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 1)
	orow.add_child(info)
	var what: String = _t("ui.province.repair_level_d" if bool(o.get("repair", false)) else "ui.province.level_d", {"p0": int(o.get("level", 1))})
	var price: String = _t("ui.province.linh_thach", {"p0": int(o.get("cost", 0))})
	var title := Label.new()
	title.text = "%s, %s" % [_t_dyn(str(o.get("name", okind))), what]
	title.add_theme_color_override(&"font_color", Illustrated.INK)
	title.add_theme_font_size_override(&"font_size", body_fs)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(title)
	var cost_l := Label.new()
	cost_l.text = price
	cost_l.theme_type_variation = &"RowLabel"
	cost_l.add_theme_color_override(&"font_color", Illustrated.GILT)
	cost_l.add_theme_font_size_override(&"font_size", sub_fs)
	info.add_child(cost_l)
	var affordable: bool = bool(o.get("affordable", false))
	var fund_key: String = "fund:" + okind
	if str(_armed.get("key", "")) == fund_key:
		var fwrap := VBoxContainer.new()
		fwrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fwrap.add_theme_constant_override("separation", 4)
		orow.add_child(fwrap)
		_build_confirm_in_place(fwrap)
	else:
		var btn := Button.new()
		btn.name = btn_prefix + okind
		btn.text = _t("ui.province.fund") if affordable else _t("ui.province.too_costly")
		btn.theme_type_variation = &"CommitButton" if affordable and not locked else &""
		btn.disabled = locked or not affordable
		btn.custom_minimum_size = Vector2(68 if compact else 82, 30)
		btn.add_theme_font_size_override(&"font_size", sub_fs)
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if not affordable:
			TooltipLayer.set_tip(btn, {"title": _t("ui.province.fund"), "summary": _t("ui.province.not_enough_linh_thach", {"p0": price})})
		elif locked:
			TooltipLayer.set_tip(btn, {"title": _t("ui.province.fund"), "summary": _t("ui.window.locked_event_waits")})
		var prov_rid: String = Provinces.rid(int(v.get("id", 0)))
		var order_title: String = "%s, %s" % [_t_dyn(str(o.get("name", okind))), what]
		var confirm_prompt: String = "%s — %s" % [order_title, price]
		btn.pressed.connect(_arm_confirm.bind({
			"key": fund_key,
			"action": "fund_building",
			"args": [prov_rid, okind],
			"text": confirm_prompt,
			"confirm_label": _t("ui.dao_do.confirm"),
			"return_key": fund_key,
		}))
		_gp_trigger_btns[fund_key] = btn
		if locked and affordable:
			var lrow := HBoxContainer.new()
			lrow.name = "LockedFundRow_" + okind
			lrow.add_theme_constant_override("separation", 4)
			lrow.add_child(btn)
			var lbadge: PanelContainer = lock_badge({"title": _t("ui.province.fund"), "summary": _t("ui.window.locked_event_waits")}, _loc())
			lrow.add_child(lbadge)
			btn.set_meta(&"lock_badge", lbadge)
			orow.add_child(lrow)
		else:
			orow.add_child(btn)


func _build_province_values_section(v: Dictionary, box: VBoxContainer) -> void:
	var st: Dictionary = v.get("stats", {})
	var b: Array = Array(st.get("buildings", []))
	var slots: int = int(st.get("slots", 0))
	var gps: Array = Array(v.get("great_projects", []))
	var gp_upkeep: int = 0
	for raw_gp in gps:
		if raw_gp is Dictionary:
			gp_upkeep += int((raw_gp as Dictionary).get("upkeep_season", 0))
	var bld_upkeep: int = int(st.get("upkeep", st.get("buildings_upkeep", 0)))
	for raw_b in b:
		if raw_b is Dictionary:
			bld_upkeep += int((raw_b as Dictionary).get("upkeep", 0))
	var total_upkeep: int = gp_upkeep + bld_upkeep
	var infra_n: int = int(st.get("infrastructure", 0))
	var usage_n: int = int(st.get("usage", 0))
	var wild: bool = str(v.get("kind", "")) == "wilderness"
	var acc: Variant = st.get("access", null)
	var acc_txt: String = "—" if acc == null else "%d%%" % int(round(float(acc) * 100.0))
	var dev_n: int = int(st.get("development", 0))

	# Spirit-Qi summary: prefer explicit density/prebuilt_density, else dominant land_qi element
	var qi_val_txt: String = "—"
	var qi_tip_lines: Array[String] = []
	if st.has("density") or v.has("density"):
		var dv: float = float(st.get("density", v.get("density", 0.0)))
		qi_val_txt = _loc().fmt.format_decimal(dv, 2)
	elif st.has("prebuilt_density"):
		qi_val_txt = "+%s" % _loc().fmt.format_decimal(float(st.get("prebuilt_density", 0.0)), 2)
	elif v.get("land_qi", null) is Dictionary and not (v["land_qi"] as Dictionary).is_empty():
		var lqi: Dictionary = v["land_qi"] as Dictionary
		var best_k: String = ""
		var best_v: float = -1.0
		for ek in ["kim", "moc", "thuy", "hoa", "tho"]:
			if lqi.has(ek):
				var ev: float = float(lqi[ek])
				qi_tip_lines.append("%s: %d%%" % [str(_ELEMENT_LABELS.get(ek, ek)), int(round(ev))])
				if ev > best_v:
					best_v = ev
					best_k = ek
		if best_k != "":
			qi_val_txt = "%s %d%%" % [str(_ELEMENT_LABELS.get(best_k, best_k)), int(round(best_v))]

	var panel := PanelContainer.new()
	panel.name = "ProvinceValuesSection"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override(&"panel", Illustrated.recess(Illustrated.PAPER, Color(Illustrated.BRASS_DIM, 0.85), 1, 6.0 if compact else 7.0, 3))
	box.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4 if compact else 5)
	panel.add_child(col)
	var hdr := Label.new()
	hdr.name = "ProvinceValuesHeading"
	hdr.text = _t("ui.province.values_heading").to_upper()
	hdr.theme_type_variation = &"RowLabel"
	hdr.add_theme_font_size_override(&"font_size", 12 if compact else 13)
	col.add_child(hdr)

	var grid := GridContainer.new()
	grid.name = "ProvinceValuesGrid"
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 4 if compact else 5)
	grid.add_theme_constant_override("v_separation", 4 if compact else 5)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(grid)

	var items: Array = [
		["slots", _t("ui.abode.slots"), "%d/%d" % [b.size(), slots], "res://assets/icons/ui/win_provinces.png",
			{"title": _t("ui.abode.slots"), "fact": "%d / %d" % [b.size(), slots], "summary": _t("ui.province.buildings")}],
		["upkeep", _t("ui.abode.upkeep"), "%s/s" % _fmt_int(total_upkeep), "res://assets/icons/hud/res_linh_thach.png",
			{"title": _t("ui.abode.upkeep"), "fact": _t("ui.province.linh_thach", {"p0": total_upkeep}),
				"summary": _t("ui.province.gp.upkeep_priority_note")}],
		["infra", _t("ui.province.infra"), "—" if wild else "%d/%d" % [infra_n, usage_n], "res://assets/icons/buildings/road.png",
			{"title": _t("ui.province.market_access"),
				"fact": "%d / %d" % [infra_n, usage_n],
				"summary": _t("ui.province.infrastructure_against_usage", {"p0": infra_n, "p1": usage_n})}],
		["access", _t("ui.province.access"), acc_txt, "res://assets/icons/ui/prov_access.png",
			{"title": _t("ui.province.market_access"), "fact": acc_txt,
				"summary": _t("ui.province.market_access_infrastructure_usage_at_most_1")}],
		["qi", _t("ui.abode.density"), qi_val_txt, "res://assets/icons/hud/res_cultivation.png",
			{"title": _t("ui.abode.density"), "fact": qi_val_txt,
				"summary": _t("ui.abode.the_qi_density_you_cultivate_in_at_home_the"), "lines": qi_tip_lines}],
		["dev", _t("ui.province.dev"), str(dev_n), "res://assets/icons/ui/prov_dev.png",
			{"title": _t("ui.province.development"), "fact": str(dev_n),
				"summary": _t("ui.province.built_levels_plus_population_units_a_display")}],
	]
	for it in items:
		var cell := _make_province_value_tile(str(it[0]), str(it[1]), str(it[2]), _load_art_texture(str(it[3])), it[4] as Dictionary)
		grid.add_child(cell)


func _make_province_value_tile(key: String, label_s: String, value_s: String, icon_tex: Texture2D, tip: Dictionary) -> PanelContainer:
	var tile := PanelContainer.new()
	tile.name = "PvTile_" + key
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.focus_mode = Control.FOCUS_ALL
	var tsb := Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.72), 1, 4.0, 2)
	tsb.content_margin_top = 3.0
	tsb.content_margin_bottom = 3.0
	tile.add_theme_stylebox_override(&"panel", tsb)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	tile.add_child(col)
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 3)
	col.add_child(hrow)
	if icon_tex != null:
		var ic := TextureRect.new()
		ic.name = "TileIcon"
		ic.texture = icon_tex
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		ic.custom_minimum_size = Vector2(14, 14)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hrow.add_child(ic)
	var ll := Label.new()
	ll.name = "TileLabel"
	ll.text = label_s
	ll.theme_type_variation = &"RowLabel"
	ll.add_theme_font_size_override(&"font_size", 10 if compact else 11)
	ll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ll.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hrow.add_child(ll)
	var vl := Label.new()
	vl.name = "TileValue"
	vl.text = value_s
	vl.theme_type_variation = &"HeadingLabel"
	vl.add_theme_font_size_override(&"font_size", 11 if value_s.length() >= 8 else (12 if compact else 13))
	vl.add_theme_color_override(&"font_color", Illustrated.INK)
	vl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(vl)
	tile.accessibility_name = "%s %s" % [label_s, value_s]
	TooltipLayer.set_tip(tile, tip)
	return tile


func _build_modifiers(v: Dictionary, box: VBoxContainer) -> void:
	var st: Dictionary = v.get("stats", {})
	var states: Array = Array(st.get("states", []))
	var body_fs: int = 13 if compact else 14
	var sub_fs: int = 12 if compact else 13
	if not states.is_empty():
		var srow := HFlowContainer.new()
		srow.add_theme_constant_override("h_separation", 5 if compact else 6)
		srow.add_theme_constant_override("v_separation", 3 if compact else 4)
		var sl := Label.new()
		sl.text = _t("ui.province.state") + ":"
		sl.theme_type_variation = &"RowLabel"
		sl.add_theme_color_override("font_color", Illustrated.INK)
		sl.add_theme_font_size_override("font_size", sub_fs)
		sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		srow.add_child(sl)
		for x in states:
			var xs: String = str(x)
			var sname: String = _state_label(xs, _loc())
			var bg: Color = Illustrated.CINNABAR if xs in ["struck", "war_touched"] else (Color("#6E4600") if xs == "under_connected" else Color("#4A3623"))
			srow.add_child(_badge(sname, bg, Illustrated.BONE, compact))
		box.add_child(srow)
	var mods: Array = Array(st.get("modifiers", []))
	if mods.is_empty():
		var none_l := Label.new()
		none_l.text = _t("ui.province.no_modifiers_no_works_scars_events_or_polici")
		none_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		none_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		none_l.add_theme_color_override("font_color", Color(Illustrated.INK, 0.80))
		none_l.add_theme_font_size_override("font_size", body_fs)
		box.add_child(none_l)
		return
	for m in mods:
		var card := PanelContainer.new()
		var msb := Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.6), 1, 4.0 if compact else 5.0, 2)
		msb.border_width_left = 3
		msb.content_margin_left = 6.0 if compact else 7.0
		msb.content_margin_right = 6.0 if compact else 7.0
		card.add_theme_stylebox_override("panel", msb)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ml := Label.new()
		ml.text = "%s — %s" % [str(m.get("text", "")), str(m.get("source", ""))]
		ml.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ml.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ml.add_theme_color_override("font_color", Illustrated.INK)
		ml.add_theme_font_size_override("font_size", body_fs)
		card.add_child(ml)
		box.add_child(card)


static func _badge(text: String, bg: Color, fg: Color, is_compact: bool = false) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := Illustrated.recess(bg, Illustrated.BRASS_DIM, 1, 3.0, 3)
	sb.content_margin_left = 5.0 if is_compact else 6.0
	sb.content_margin_right = 5.0 if is_compact else 6.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 1.0
	p.add_theme_stylebox_override("panel", sb)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", fg)
	l.add_theme_font_size_override("font_size", 11 if is_compact else 12)
	p.add_child(l)
	return p


func _on_link(meta: Variant) -> void:
	if str(meta).begins_with("fund:"):   # Stage 8: Provinces rule 9, the player funds a building for their sect
		action_requested.emit("fund_building", [Provinces.rid(int(view.get("id", 0))), str(meta).substr(5)])
		return
	var sid: String = str(Dictionary(view.get("place_ids", {})).get(str(meta), ""))
	if sid != "":
		open_requested.emit("place", sid, "")


func _stat_strip(v: Dictionary) -> GridContainer:
	var strip := GridContainer.new()
	strip.name = "StatStrip"
	strip.columns = 4 if compact else 2
	strip.add_theme_constant_override("h_separation", 3 if compact else 6)
	strip.add_theme_constant_override("v_separation", 0 if compact else 6)
	strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var st: Dictionary = v.get("stats", {})
	var wild: bool = str(v.get("kind", "")) == "wilderness"
	var acc: Variant = st.get("access", null)
	var good_raw: Variant = st.get("main_good", "")
	var good: String = str(good_raw) if good_raw != null else ""
	var main_item_id: String = str(st.get("main_good_item", ""))
	var main_item_name: String = str(st.get("main_good_item_name", ""))
	var main_icon_path: String = str(st.get("main_good_icon", ""))
	var main_display: String = main_item_name if main_item_name != "" else (good_name(good) if good != "" else _t("ui.fight.none"))
	var main_tex: Texture2D = _load_art_texture(main_icon_path) if main_icon_path != "" else null
	if main_tex == null:
		main_tex = trade_good_icon_texture(main_item_id, good)
	var main_tip: Dictionary = _main_good_tooltip(st, good, main_item_id, main_display)
	var items: Array = [
		["population", _t("ui.province.population"), "—" if wild else "%s / %s" % [people(float(st.get("population", 0)), mortals_per_unit, _loc()),
				people(float(st.get("capacity", 0)), mortals_per_unit, _loc())],
			_t("ui.province.mortals_now_capacity_provinces_f3_one_settle", {"p0": people(1.0, mortals_per_unit, _loc())}),
			_t("ui.province.population")],
		["development", _t("ui.province.development"), str(int(st.get("development", 0))), _t("ui.province.built_levels_plus_population_units_a_display"),
			_t("ui.province.dev")],
		["access", _t("ui.province.access"), "—" if acc == null else "%d %%" % int(round(float(acc) * 100.0)),
			_t("ui.province.market_access_infrastructure_usage_at_most_1"),
			_t("ui.province.access")],
		["main_good", _t("ui.province.main_good"), main_display, _t("ui.province.the_class_with_the_largest_potential_provinc"),
			_t("ui.province.main_good")],
	]
	for it in items:
		var key_s: String = str(it[0])
		var icon_tex: Texture2D = main_tex if key_s == "main_good" else Illustrated.tex(str(STAT_ICONS.get(key_s, "")))
		var tile: PanelContainer
		if compact:
			tile = _compact_stat_cell(icon_tex, str(it[4]), str(it[2]), str(it[1]))
		else:
			tile = Illustrated.tile(icon_tex, str(it[1]), str(it[2]), "", 0.0)
		tile.name = "Stat_" + key_s
		var tip_d: Dictionary = main_tip if key_s == "main_good" else {"title": str(it[1]), "fact": str(it[2]), "summary": str(it[3])}
		TooltipLayer.set_tip(tile, tip_d)
		strip.add_child(tile)
	return strip


func _main_good_tooltip(st: Dictionary, good_class: String, main_item_id: String, display_name: String) -> Dictionary:
	var flagship: Dictionary = {}
	if main_item_id != "":
		for src_key in ["production_goods", "own_goods"]:
			for raw_g in Array(st.get(src_key, [])):
				if raw_g is Dictionary and str((raw_g as Dictionary).get("id", "")) == main_item_id:
					flagship = raw_g as Dictionary
					break
			if not flagship.is_empty():
				break
	var eff_class: String = str(flagship.get("good_class", good_class))
	var lines: Array[String] = []
	if eff_class != "":
		lines.append(_t("ui.province.good_class_line", {"p0": good_name(eff_class)}))
	if not flagship.is_empty():
		var rarity: int = int(flagship.get("rarity", 0))
		var elem_k: String = str(flagship.get("element", "")).to_lower()
		var elem_lbl: String = str(_ELEMENT_LABELS.get(elem_k, elem_k.capitalize())) if elem_k != "" else ""
		if rarity > 0 or elem_lbl != "":
			var re_bits: Array[String] = []
			if rarity > 0:
				re_bits.append(_t("ui.province.good_rarity", {"p0": rarity}))
			if elem_lbl != "":
				re_bits.append(_t("ui.province.good_element", {"p0": elem_lbl}))
			lines.append(" · ".join(re_bits))
		if bool(flagship.get("is_specialty", false)):
			lines.append(_t("ui.province.good_regional_specialty"))
		var val: float = float(flagship.get("value", flagship.get("own_value", 0.0)))
		var units_est: float = float(flagship.get("units_est", 0.0))
		if val > 0.0:
			var val_fmt: String = _fmt_int(int(round(val)))
			if units_est >= 0.5:
				lines.append(_t("ui.province.good_main_output_units", {
					"p0": val_fmt,
					"p1": _fmt_int(int(round(units_est))),
				}))
			else:
				lines.append(_t("ui.province.good_main_output", {"p0": val_fmt}))
	var tip: Dictionary = {
		"title": _t("ui.province.main_good"),
		"fact": display_name,
		"summary": _t("ui.province.the_class_with_the_largest_potential_provinc"),
	}
	if not lines.is_empty():
		tip["lines"] = lines
	return tip


func _compact_stat_cell(icon: Texture2D, label_s: String, value_s: String, full_label_s: String = "") -> PanelContainer:
	var tile := PanelContainer.new()
	var sb := Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.72), 1, 4.0, 2)
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	tile.add_theme_stylebox_override("panel", sb)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.focus_mode = Control.FOCUS_ALL
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	tile.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 3)
	col.add_child(head)
	if icon != null:
		var ic := TextureRect.new()
		ic.name = "TileIcon"
		ic.texture = icon
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		ic.custom_minimum_size = Vector2(14, 14)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(ic)
	var ll := Label.new()
	ll.name = "TileLabel"
	ll.text = label_s
	ll.theme_type_variation = &"RowLabel"
	ll.add_theme_font_size_override("font_size", 11)
	ll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ll.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(ll)
	var vl := Label.new()
	vl.name = "TileValue"
	vl.text = value_s
	vl.theme_type_variation = &"HeadingLabel"
	vl.add_theme_font_size_override("font_size", 10 if value_s.length() >= 18 else (11 if value_s.length() >= 13 else (12 if value_s.length() >= 9 else 14)))
	vl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(vl)
	var a11y_label: String = full_label_s if full_label_s != "" else label_s
	tile.accessibility_name = "%s %s" % [a11y_label, value_s]
	return tile


## A building's level as pips, five to a row's worth and a count past that (levels have no highest, 2026-11-24).
static func level_pips(lv: int) -> String:
	return "●".repeat(mini(lv, 5)) + "○".repeat(maxi(0, 5 - lv)) + ((" +%d" % (lv - 5)) if lv > 5 else "")


static func _state_plain(b: Dictionary, loc_override: Loc = null) -> String:
	var loc: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	match str(b.get("state", "active")):
		"building":
			return loc.t("ui.province.building_to_level", {"p0": int(b.get("target", 1))})
		"unpaid":
			return loc.t("ui.province.unpaid_counts_nothing")
		"ruined":
			return loc.t("ui.province.ruined_needs_repair")
	return ""


## A building's state in words, "" while active (Provinces States): building toward its target, unpaid, ruined.
static func state_text(b: Dictionary, loc_override: Loc = null) -> String:
	var plain: String = _state_plain(b, loc_override)
	return ("  [i]%s[/i]" % plain) if plain != "" else ""


static func _place_desc_bbcode(p: Dictionary) -> String:
	var gl: String = str(p.get("gloss", "")).strip_edges().trim_suffix(".")
	var body_bits: Array = []
	if str(p.get("look", "")).strip_edges() != "":
		body_bits.append(str(p.look).strip_edges())
	if str(p.get("lore", "")).strip_edges() != "":
		body_bits.append(str(p.lore).strip_edges())
	var rest: String = " ".join(body_bits)
	if gl != "" and rest != "":
		return "[i]%s[/i] — %s" % [gl, rest]
	if gl != "":
		return "[i]%s[/i]" % gl
	return rest


## A good class's display name: "herb2" -> "Herbs, rarity 3–4" (the kind and its rarity band).
static func good_name(c: String, loc_override: Loc = null) -> String:
	var loc: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	for k in ["herb", "ore", "beast", "special"]:
		if c.begins_with(k) and c.substr(k.length()).is_valid_int():
			var band: int = int(c.substr(k.length()))
			var rarity_txt: String = loc.t("ui.province.rarity", {"p0": band * 2 - 1, "p1": band * 2}) if loc != null else ("%d-%d" % [band * 2 - 1, band * 2])
			return "%s, %s" % [_good_kind_label(k, loc), rarity_txt]
	return c


## Mortals shown for [param units] settlement units (user decision 2026-11-24: population as people, 1 unit = 1,000
## mortals; the game computes in units), rounded to the hundred, formatted via [LocaleFormat] (ADR-0010).
static func people(units: float, per_unit: float = 1000.0, loc_override: Loc = null) -> String:
	var n: int = int(round(units * per_unit / 100.0)) * 100
	var loc: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	return loc.fmt.format_int(n) if loc != null else str(n)


## The BBCode lines of section [param key] for province view [param v] (overview, places, economy, works, modifiers).
## A known place's line is a link ([url=<continent id>]).
static func section_lines(v: Dictionary, key: String, loc_override: Loc = null) -> Array:
	var loc: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var st: Dictionary = v.get("stats", {})
	var lines: Array = []
	match key:
		"overview":   # the lore and the land
			if str(v.get("lore", "")) != "":
				lines.append(str(v.lore))
				lines.append("")
			lines.append("[b]%s[/b]" % loc.t("ui.province.land"))
			var land: Dictionary = v.get("land", {})
			for k in land:
				lines.append("  %s  %d %%" % [str(k).replace("_", " ").capitalize(), int(round(float(land[k]) * 100.0))])
			lines.append("  " + loc.t("ui.province.tiles_height", {"p0": int(v.get("tiles", 0)), "p1": int(float(v.get("elev_mean", 0))), "p2": int(float(v.get("elev_max", 0)))}))
			var water: Array = []
			if int(v.get("river_tiles", 0)) > 0:
				water.append(loc.t("ui.province.river_tiles", {"p0": int(v.river_tiles)}))
			if bool(v.get("coast", false)):
				water.append(loc.t("ui.province.the_coast"))
			if not water.is_empty():
				lines.append("  " + loc.t("ui.province.on_water", {"p0": loc.t("ui.province.and_conj").join(water)}))
			if str(v.get("lord_name", "")) != "":
				lines.append("")
				lines.append(loc.t("ui.province.local_lord", {"p0": str(v.lord_name)}))
		"places":
			var ids: Dictionary = v.get("place_ids", {})
			for p in v.get("places", []):
				var nm: String = str(p.get("name", ""))
				if nm == "":
					nm = loc.t("ui.province.unnamed")
				var kind_s: String = _kind_label(str(p.get("kind", "")), loc)
				var han: String = str(p.get("name_han", ""))
				var line: String = "%s %s — %s" % [nm, ("(" + han + ")") if han != "" else "", kind_s]
				if p.has("id") and ids.has(str(int(p.id))):   # a known place opens its panel
					line = "[color=#84191B][url=%d]%s[/url][/color]" % [int(p.id), line]
				if bool(p.get("new", false)):
					line += "  [color=#84191B][b]%s[/b][/color]" % loc.t("ui.province.new")
				lines.append(line)
				var desc_bb: String = _place_desc_bbcode(p)
				if desc_bb != "":
					lines.append("[font_size=13][indent]%s[/indent][/font_size]" % desc_bb)
				lines.append("")
		"economy":
			var prod: Dictionary = st.get("production", {})
			var own: Dictionary = st.get("own_output", {})
			if str(v.get("kind", "")) == "wilderness":
				lines.append("[b]%s[/b]" % loc.t("ui.province.output_gathered_by_its_neighbours"))
				for k in own:
					lines.append("  %s  %.0f" % [good_name(str(k), loc), float(own[k])])
				var to: Array = v.get("passes_to", [])
				if not to.is_empty():
					lines.append("")
					lines.append(loc.t("ui.province.passed_on_to"))
					for t in to:
						var who: String = str(t.get("name", "")) if str(t.get("name", "")) != "" else str(t.province)
						lines.append("  %s  %d %%" % [who, int(round(float(t.share) * 100.0))])
			else:
				lines.append("[b]%s[/b]" % loc.t("ui.province.production_a_season"))
				for k in prod:
					var from_wild: float = float(prod[k]) - float(own.get(k, 0.0))
					var extra: String = ("  (" + loc.t("ui.province.from_the_wilds", {"p0": "%.0f" % from_wild}) + ")") if from_wild > 0.5 else ""
					lines.append("  %s  %.0f%s" % [good_name(str(k), loc), float(prod[k]), extra])
				var sec: Array = st.get("secondary_goods", [])
				if not sec.is_empty():
					lines.append("")
					lines.append(loc.t("ui.province.also_known_for", {"p0": ", ".join(sec.map(func(g): return good_name(str(g), loc)))}))
				lines.append("")
				lines.append("[b]%s[/b]" % loc.t("ui.province.market_access"))
				lines.append("  " + loc.t("ui.province.infrastructure_against_usage", {"p0": int(st.get("infrastructure", 0)), "p1": int(st.get("usage", 0))}))
				if int(st.get("infra_old", 0)) > 0:
					lines.append("  " + loc.t("ui.province.of_which_old_roads_and_porters", {"p0": int(st.infra_old)}))
		"works":
			var b: Array = st.get("buildings", [])
			var cap_slots: int = int(st.get("slots", 0))
			var cap_note: String = (" (%s)" % loc.t("ui.province.over_cap")) if b.size() > cap_slots else ""
			lines.append("[b]%s[/b]  %d / %d%s" % [loc.t("ui.province.buildings"), b.size(), cap_slots, cap_note])
			for entry in group_buildings(b):
				var it: Dictionary = entry["item"]
				var cnt: int = int(entry["count"])
				var lv: int = int(it.get("level", 1))
				var mult: String = (" ×%d" % cnt) if cnt > 1 else ""
				lines.append("  %s%s · %s  %s%s" % [HudReadouts.t_dyn(str(it.get("name", it.get("kind", ""))), loc), mult, loc.t("ui.province.level_d", {"p0": lv}), level_pips(lv), state_text(it, loc)])
			for i in maxi(0, cap_slots - b.size()):
				lines.append("  [i]%s[/i]" % loc.t("ui.province.empty_slot"))
			var orders: Array = v.get("orders", [])
			if not orders.is_empty():   # Stage 8: what the player could fund for their sect here
				lines.append("")
				lines.append("[b]%s[/b]" % loc.t("ui.province.fund_for_your_sect"))
				for o in orders:
					var what: String = loc.t("ui.province.repair_level_d", {"p0": int(o.get("level", 1))}) if bool(o.get("repair", false)) else loc.t("ui.province.level_d", {"p0": int(o.get("level", 1))})
					var price: String = loc.t("ui.province.linh_thach", {"p0": int(o.get("cost", 0))})
					if bool(o.get("affordable", false)):
						lines.append("  [color=#84191B][url=fund:%s]%s[/url][/color]  %s, %s — %s" % [str(o.kind), loc.t("ui.province.fund"), HudReadouts.t_dyn(str(o.get("name", o.kind)), loc), what, price])
					else:
						lines.append("  [i]%s[/i]  %s, %s — %s" % [loc.t("ui.province.too_costly"), HudReadouts.t_dyn(str(o.get("name", o.kind)), loc), what, price])
			lines.append("")
			lines.append(loc.t("ui.province.road_tiles_river_tiles", {"p0": int(v.get("road_tiles", 0)), "p1": int(v.get("river_tiles", 0))}))
		"modifiers":
			var states: Array = st.get("states", [])
			if not states.is_empty():   # Stage 7-8: the province states (Provinces States table)
				lines.append("[b]%s[/b]  %s" % [loc.t("ui.province.state"), ", ".join(states.map(func(x): return _state_label(str(x), loc)))])
				lines.append("")
			var mods: Array = st.get("modifiers", [])
			if mods.is_empty():
				lines.append(loc.t("ui.province.no_modifiers_no_works_scars_events_or_polici"))
			for m in mods:
				lines.append("  %s — %s" % [str(m.get("text", "")), str(m.get("source", ""))])
	return lines


# --- Great Projects (System #49 — P3 Works & P3 Places) ---------------------------------------------------------

func _fmt_int(n: int) -> String:
	return _loc().fmt.format_int(n)


static func _gp_earth_discount_pct(gp: Dictionary) -> int:
	if gp.has("tho_cut"):
		return int(roundf(float(gp.get("tho_cut", 0.0)) * 100.0))
	var bd: Dictionary = Dictionary(gp.get("upkeep_breakdown", {}))
	for raw_s in Array(bd.get("steps", [])):
		if raw_s is Dictionary:
			var s: Dictionary = raw_s as Dictionary
			if str(s.get("op", "")) == "x" and s.has("pct") and float(s.get("pct", 0.0)) < 0.0:
				return int(roundf(absf(float(s.get("pct", 0.0)))))
	return 0


func _gp_resolve(key_or_fallback: String, fallback: String = "") -> String:
	var l: Loc = _loc()
	if key_or_fallback != "" and l != null and l.has_key(key_or_fallback):
		return l.t(key_or_fallback)
	return fallback if fallback != "" else key_or_fallback


func _gp_display_title(gp: Dictionary) -> String:
	var k: String = str(gp.get("kind", ""))
	if k == "":
		return _t("ui.province.gp.unbuilt_title")
	var en_s: String = _gp_resolve(str(gp.get("name_key", "gp.kind.%s.name" % k)), str(gp.get("name", k)))
	var han_s: String = _gp_resolve(str(gp.get("name_han_key", "gp.kind.%s.name_han" % k)), str(gp.get("name_han", "")))
	if han_s != "" and han_s != en_s:
		return "%s (%s)" % [en_s, han_s]
	return en_s


func _gp_stage_pips(stage: int, max_stages: int, eff_stage: int, standing_state: String, damaged_stage: int) -> String:
	var out: String = ""
	for i in range(1, max_stages + 1):
		if standing_state == "damaged" and i == damaged_stage:
			out += "◈"
		elif standing_state == "unpaid" and i <= stage:
			out += "◇"
		elif i <= eff_stage:
			out += "●"
		else:
			out += "○"
	return out


func _gp_progress_bar(pool_lt: int, target_cost: int, patron_frac_pos: float = -1.0, a11y_name: String = "") -> Control:
	var ratio: float = clampf(float(pool_lt) / float(maxi(1, target_cost)), 0.0, 1.0)
	var trough := PanelContainer.new()
	trough.name = "PoolProgressBar"
	trough.custom_minimum_size = Vector2(0, 12 if compact else 14)
	trough.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color("#1B120C")
	tsb.border_color = Illustrated.BRASS_DIM
	tsb.set_border_width_all(1)
	tsb.set_corner_radius_all(2)
	tsb.set_content_margin_all(1.0)
	trough.add_theme_stylebox_override(&"panel", tsb)
	trough.focus_mode = Control.FOCUS_ALL
	trough.accessibility_name = a11y_name
	var pb := ProgressBar.new()
	pb.min_value = 0.0
	pb.max_value = float(maxi(1, target_cost))
	pb.value = float(clampi(pool_lt, 0, maxi(1, target_cost)))
	pb.show_percentage = false
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = Color("#1B120C")
	var fg_sb := StyleBoxFlat.new()
	fg_sb.bg_color = Color("#C9A25A") if ratio < 1.0 else Color("#1F6E4A")
	fg_sb.set_corner_radius_all(1)
	pb.add_theme_stylebox_override(&"background", bg_sb)
	pb.add_theme_stylebox_override(&"fill", fg_sb)
	pb.accessibility_name = a11y_name
	trough.add_child(pb)
	if patron_frac_pos > 0.0 and patron_frac_pos < 1.0:
		var notch_host := Control.new()
		notch_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
		notch_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		notch_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var notch := ColorRect.new()
		notch.name = "PatronNotch"
		notch.color = Illustrated.CINNABAR
		notch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		notch.anchor_left = clampf(patron_frac_pos, 0.02, 0.98)
		notch.anchor_right = notch.anchor_left
		notch.anchor_top = 0.0
		notch.anchor_bottom = 1.0
		notch.offset_left = -1.0
		notch.offset_right = 1.0
		notch_host.add_child(notch)
		trough.add_child(notch_host)
	return trough


func _arm_confirm(cfg: Dictionary) -> void:
	_armed = cfg
	_rebuild_in_place()


func _commit_confirm() -> void:
	var a: Dictionary = _armed
	_armed = {}
	var act: String = str(a.get("action", ""))
	var args: Array = Array(a.get("args", []))
	_rebuild_in_place()
	if act != "":
		action_requested.emit(act, args)


func _build_confirm_in_place(parent: Control) -> void:
	var box := PanelContainer.new()
	box.name = "ConfirmInPlace"
	var sb := Illustrated.recess(Color("#EFE2BE"), Illustrated.CINNABAR, 1, 6.0 if compact else 8.0, 3)
	box.add_theme_stylebox_override(&"panel", sb)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 5)
	box.add_child(col)
	var ask := Label.new()
	ask.name = "ConfirmPrompt"
	ask.text = str(_armed.get("text", ""))
	ask.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ask.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ask.add_theme_color_override(&"font_color", Illustrated.INK)
	ask.add_theme_font_size_override(&"font_size", 13 if compact else 14)
	ask.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	col.add_child(ask)
	var row_btns := HFlowContainer.new()
	row_btns.add_theme_constant_override("h_separation", 8)
	row_btns.add_theme_constant_override("v_separation", 4)
	col.add_child(row_btns)
	# Cancel-first safety (UX B1 / AC-PP-GP-03): Cancel on left receives strict initial focus.
	var cancel := Button.new()
	cancel.name = "Cancel"
	cancel.text = "● " + _t("ui.dao_do.cancel")
	cancel.custom_minimum_size = Vector2(80, 32)
	cancel.add_theme_font_size_override(&"font_size", 13 if compact else 14)
	cancel.pressed.connect(cancel_inline)
	row_btns.add_child(cancel)
	var ok := Button.new()
	ok.name = "Confirm"
	ok.text = str(_armed.get("confirm_label", _t("ui.dao_do.confirm")))
	ok.theme_type_variation = &"CommitButton"
	ok.custom_minimum_size = Vector2(96, 32)
	ok.add_theme_font_size_override(&"font_size", 13 if compact else 14)
	ok.pressed.connect(_commit_confirm)
	row_btns.add_child(ok)
	focus_later(cancel)


func _build_great_projects(v: Dictionary, box: VBoxContainer) -> void:
	var gps: Array = Array(v.get("great_projects", []))
	if gps.is_empty():
		return
	_gp_active_index = clampi(_gp_active_index, 0, gps.size() - 1)
	var sec := PanelContainer.new()
	sec.name = "GreatProjectsSection"
	sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sec.add_theme_stylebox_override(&"panel", Illustrated.recess(Illustrated.PAPER, Color(Illustrated.BRASS, 0.85), 1, 5.0 if compact else 6.0, 3))
	box.add_child(sec)
	var scol := VBoxContainer.new()
	scol.add_theme_constant_override("separation", 3 if compact else 4)
	sec.add_child(scol)
	var hdr_row := HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 6)
	scol.add_child(hdr_row)
	var hdr := Label.new()
	hdr.name = "GreatProjectsHeading"
	hdr.text = _t("ui.province.gp.section_title")
	hdr.theme_type_variation = &"RowLabel"
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_theme_font_size_override(&"font_size", 11 if compact else 12)
	hdr.add_theme_color_override(&"font_color", Illustrated.GILT)
	hdr_row.add_child(hdr)
	var slot_note := Label.new()
	slot_note.name = "GreatProjectsSlotNote"
	slot_note.text = _t("ui.province.gp.slot_note")
	slot_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	slot_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot_note.add_theme_font_size_override(&"font_size", 10 if compact else 11)
	slot_note.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.78))
	scol.add_child(slot_note)
	var active_gp_v: Variant = gps[_gp_active_index]
	if active_gp_v is Dictionary:
		_build_gp_card(v, active_gp_v as Dictionary, scol, _gp_active_index, gps.size())


## Builds the EU4 circular tier medallions row (1..max_stages + golden +{R} seal) for a Great Project banner.
func _build_gp_stage_medallions(gp: Dictionary, parent: Control) -> HBoxContainer:
	var pid: String = str(gp.get("place_id", ""))
	var kind_s: String = str(gp.get("kind", ""))
	var stage: int = int(gp.get("stage", 0))
	var max_stages: int = int(gp.get("max_stages", 0))
	var eff_stage: int = int(gp.get("effective_stage", 0))
	var refinement: int = int(gp.get("refinement", 0))
	var ss: String = str(gp.get("standing_state", "unbuilt"))
	var damaged_s: int = int(gp.get("damaged_stage", 0))
	var wp: String = str(gp.get("work_phase", "idle"))
	var wm: String = str(gp.get("work_mode", ""))
	var perk_nm: String = _gp_resolve(str(gp.get("perk_name", "gp.kind.%s.perk_name" % kind_s)), kind_s) if kind_s != "" else ""
	var perk_desc: String = _gp_resolve(str(gp.get("perk_desc", "gp.kind.%s.perk_desc" % kind_s)), "") if kind_s != "" else ""
	var lever_lines: Array[String] = []
	for raw_lv in Array(gp.get("lever_breakdowns", [])):
		if raw_lv is Dictionary:
			var lvd: Dictionary = raw_lv as Dictionary
			var lnm: String = _gp_resolve(str(lvd.get("label_key", "")), str(lvd.get("label", "")))
			var lval: String = str(lvd.get("value_text", ""))
			if lnm != "":
				lever_lines.append(("%s: %s" % [lnm, lval]) if lval != "" else lnm)

	var row := HBoxContainer.new()
	row.name = "GpStageMedallions_" + pid
	row.add_theme_constant_override("separation", 4 if compact else 5)
	parent.add_child(row)
	var diam: int = 24 if compact else 28
	for si in range(1, max_stages + 1):
		var med := PanelContainer.new()
		med.name = "GpStageMedallion_%s_%d" % [pid, si]
		med.custom_minimum_size = Vector2(diam, diam)
		med.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		med.focus_mode = Control.FOCUS_ALL
		med.mouse_filter = Control.MOUSE_FILTER_STOP
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(diam / 2)
		sb.set_content_margin_all(0.0)
		var fg_c: Color = Color("#C4B38B")
		var status_s: String = _t("gp.state.unbuilt")
		if ss == "damaged" and si == damaged_s:
			sb.bg_color = Color("#4D1515")
			sb.border_color = Color("#E05347")
			sb.set_border_width_all(2)
			fg_c = Illustrated.BONE
			status_s = _t("gp.state.damaged")
		elif wp in ["funding", "building"] and wm == "stage" and si == stage + 1:
			sb.bg_color = Color("#16325C")
			sb.border_color = Color("#74B8F5")
			sb.set_border_width_all(2)
			fg_c = Color("#EBF5FF")
			status_s = _gp_work_label(wp)
		elif si <= eff_stage:
			sb.bg_color = Color("#5E4316")
			sb.border_color = Color("#F0CF78")
			sb.set_border_width_all(2)
			fg_c = Color("#FFF4D2")
			status_s = _t("gp.state.intact")
		elif ss == "unpaid" and si <= stage:
			sb.bg_color = Color("#312418")
			sb.border_color = Illustrated.BRASS_DIM
			sb.set_border_width_all(2)
			fg_c = Color("#C9B48C")
			status_s = _t("gp.state.unpaid")
		else:
			sb.bg_color = Color("#1A120D")
			sb.border_color = Color("#5E4930")
			sb.set_border_width_all(1)
			fg_c = Color("#9B8667")
		med.add_theme_stylebox_override(&"panel", sb)
		var num_l := Label.new()
		num_l.text = str(si)
		num_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		num_l.add_theme_font_size_override(&"font_size", 11 if compact else 12)
		num_l.add_theme_color_override(&"font_color", fg_c)
		num_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		med.add_child(num_l)
		var sk: String = "gp.kind.%s.stage.%d" % [kind_s, si]
		var st_title: String = _gp_resolve(sk, _t("ui.province.gp.stage_label", {"stage": si, "max_stages": max_stages}))
		var tip_lines: Array[String] = lever_lines.duplicate()
		if si == max_stages and perk_nm != "":
			tip_lines.append("✦ %s — %s" % [perk_nm, perk_desc])
		med.accessibility_name = "%s (%s)" % [st_title, status_s]
		TooltipLayer.set_tip(med, {
			"title": "%d. %s" % [si, st_title],
			"fact": status_s,
			"summary": perk_desc if si == max_stages else "",
			"lines": tip_lines,
		})
		row.add_child(med)
	if refinement >= 1:
		var seal := PanelContainer.new()
		seal.name = "GpRefinementBadge_" + pid
		seal.custom_minimum_size = Vector2(diam + 4, diam)
		seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		seal.focus_mode = Control.FOCUS_ALL
		seal.mouse_filter = Control.MOUSE_FILTER_STOP
		var rsb := StyleBoxFlat.new()
		rsb.bg_color = Color("#6E4B12")
		rsb.border_color = Color("#F5D67B")
		rsb.set_border_width_all(2)
		rsb.set_corner_radius_all(diam / 2)
		rsb.content_margin_left = 5.0
		rsb.content_margin_right = 5.0
		seal.add_theme_stylebox_override(&"panel", rsb)
		var rl := Label.new()
		rl.text = "+%d" % refinement
		rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		rl.add_theme_font_size_override(&"font_size", 11 if compact else 12)
		rl.add_theme_color_override(&"font_color", Color("#FFF8DF"))
		rl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		seal.add_child(rl)
		TooltipLayer.set_tip(seal, {
			"title": "%s +%d" % [_t("gp.work.refinement"), refinement],
			"fact": "+%d" % refinement,
			"lines": lever_lines,
		})
		row.add_child(seal)
	return row


func _build_gp_card(v: Dictionary, gp: Dictionary, parent: Control, gp_idx: int, gp_total: int) -> void:
	var pid: String = str(gp.get("place_id", ""))
	var cid: int = int(gp.get("continent_id", -1))
	var kind_s: String = str(gp.get("kind", ""))
	var maint: String = str(gp.get("maintenance", ""))
	var hkind: String = str(gp.get("holder_kind", "unheld"))
	var holder_name: String = str(gp.get("holder_name", ""))
	var is_player_ground: bool = hkind == "player"
	var is_patron: bool = bool(gp.get("is_patron", false)) and not is_player_ground
	var stage: int = int(gp.get("stage", 0))
	var max_stages: int = int(gp.get("max_stages", 0))
	var refinement: int = int(gp.get("refinement", 0))
	var eff_stage: int = int(gp.get("effective_stage", 0))
	var ss: String = str(gp.get("standing_state", "unbuilt"))
	var unpaid_s: int = int(gp.get("unpaid_seasons", 0))
	var ruin_s: int = int(gp.get("ruin_seasons", 4))
	var damaged_s: int = int(gp.get("damaged_stage", 0))
	var wp: String = str(gp.get("work_phase", "idle"))
	var wm: String = str(gp.get("work_mode", ""))
	var seas_left: int = int(gp.get("seasons_left", 0))
	var look_locked: bool = locked or bool(gp.get("look_only_locked", false))
	var body_fs: int = 12 if compact else 13
	var sub_fs: int = 11 if compact else 12
	var title_s: String = _gp_display_title(gp)
	var place_nm: String = str(gp.get("place_name", pid))
	var holder_desc: String = _t("ui.province.gp.holder_unheld") if hkind == "unheld" else (_t("ui.abode.monument.holder_own_ground") if is_player_ground else holder_name)

	var card := VBoxContainer.new()
	card.name = "GreatProjectCard_" + pid
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_constant_override("separation", 4 if compact else 5)
	parent.add_child(card)

	# 1. Carved 3-band Monument Frame: Top Header Bar ABOVE art -> 100% unobstructed pure artwork -> Bottom Control Bar BELOW art.
	var banner := PanelContainer.new()
	banner.name = "GreatProjectBanner_" + pid
	banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var b_edge: Color = Illustrated.CINNABAR if ss == "damaged" else (Illustrated.BRASS_DIM if ss == "unpaid" else Illustrated.BRASS)
	banner.add_theme_stylebox_override(&"panel", Illustrated.box(Color("#1A110B"), b_edge, 2, 0.0, 3))
	card.add_child(banner)

	var banner_col := VBoxContainer.new()
	banner_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	banner_col.add_theme_constant_override("separation", 0)
	banner.add_child(banner_col)

	# Band 1 (Top Header Bar, ABOVE art): Title, < 1/N > pager, Place link, Maintenance pill, Patron seal, Access badge.
	var top_bar := PanelContainer.new()
	top_bar.name = "GpBannerHeader_" + pid
	top_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color("#261710")
	tsb.border_color = Color(b_edge, 0.85)
	tsb.border_width_bottom = 1
	tsb.content_margin_left = 7.0 if compact else 8.0
	tsb.content_margin_right = 7.0 if compact else 8.0
	tsb.content_margin_top = 4.0 if compact else 5.0
	tsb.content_margin_bottom = 4.0 if compact else 5.0
	top_bar.add_theme_stylebox_override(&"panel", tsb)
	banner_col.add_child(top_bar)

	var top_vbox := VBoxContainer.new()
	top_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_vbox.add_theme_constant_override("separation", 2 if compact else 3)
	top_bar.add_child(top_vbox)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 4)
	top_vbox.add_child(title_row)
	var title_lbl := Label.new()
	title_lbl.name = "GreatProjectHeading_" + pid
	title_lbl.text = title_s
	title_lbl.focus_mode = Control.FOCUS_ALL
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_lbl.theme_type_variation = &"HeadingLabel"
	title_lbl.add_theme_color_override(&"font_color", Color("#F6EAD0"))
	title_lbl.add_theme_font_size_override(&"font_size", 12 if compact else 13)
	title_lbl.focus_entered.connect(func(): great_project_card_focused.emit(pid))
	TooltipLayer.set_tip(title_lbl, {"title": title_s, "fact": holder_desc, "summary": place_nm})
	title_row.add_child(title_lbl)
	_gp_card_headings[pid] = title_lbl

	if gp_total > 1:
		var prev_b := Button.new()
		prev_b.name = "GpCyclePrev"
		prev_b.text = "<"
		prev_b.custom_minimum_size = Vector2(22, 22)
		prev_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_style_compact_brass_button(prev_b)
		prev_b.pressed.connect(func():
			_gp_active_index = (gp_idx - 1 + gp_total) % gp_total
			_pledge_open_for = ""
			_commission_open_for = ""
			_armed = {}
			_rebuild_in_place())
		title_row.add_child(prev_b)
		var cyc_l := Label.new()
		cyc_l.name = "GpCycleLabel"
		cyc_l.text = "%d/%d" % [gp_idx + 1, gp_total]
		cyc_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cyc_l.add_theme_font_size_override(&"font_size", 11)
		cyc_l.add_theme_color_override(&"font_color", Illustrated.BONE)
		title_row.add_child(cyc_l)
		var next_b := Button.new()
		next_b.name = "GpCycleNext"
		next_b.text = ">"
		next_b.custom_minimum_size = Vector2(22, 22)
		next_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_style_compact_brass_button(next_b)
		next_b.pressed.connect(func():
			_gp_active_index = (gp_idx + 1) % gp_total
			_pledge_open_for = ""
			_commission_open_for = ""
			_armed = {}
			_rebuild_in_place())
		title_row.add_child(next_b)

	var meta_flow := HFlowContainer.new()
	meta_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meta_flow.add_theme_constant_override("h_separation", 5)
	meta_flow.add_theme_constant_override("v_separation", 2)
	top_vbox.add_child(meta_flow)
	var place_link := LinkButton.new()
	place_link.name = "GpPlaceLink_" + pid
	place_link.text = place_nm + " ›"
	for cn in [&"font_color", &"font_focus_color", &"font_pressed_color"]:
		place_link.add_theme_color_override(cn, Color("#F0CF78"))
	for cn in [&"font_hover_color", &"font_hover_pressed_color"]:
		place_link.add_theme_color_override(cn, Color("#FFF7DF"))
	place_link.add_theme_font_size_override(&"font_size", 11 if compact else 12)
	place_link.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	place_link.underline = LinkButton.UNDERLINE_MODE_ALWAYS
	place_link.pressed.connect(func(): open_requested.emit("place", pid, ""))
	TooltipLayer.set_tip(place_link, {"title": place_nm, "fact": "#%d" % cid if cid >= 0 else pid, "summary": holder_desc})
	meta_flow.add_child(place_link)

	if maint == "upkept":
		var mp := _badge("❖ " + _t("gp.maintenance.upkept"), Color("#5E4316"), Illustrated.BONE, true)
		mp.name = "GpMaintPill_" + pid
		TooltipLayer.set_tip(mp, {"title": _t("gp.maintenance.upkept"), "summary": _t("ui.province.gp.upkeep_priority_note")})
		meta_flow.add_child(mp)
	elif maint == "permanent":
		var mp := _badge("◆ " + _t("gp.maintenance.permanent"), Color("#14523B"), Illustrated.BONE, true)
		mp.name = "GpMaintPill_" + pid
		TooltipLayer.set_tip(mp, {"title": _t("gp.maintenance.permanent"), "summary": _t("ui.province.gp.upkeep_permanent")})
		meta_flow.add_child(mp)

	if is_patron:
		var pat := _badge("✦ " + _t("ui.province.gp.patron.badge"), Illustrated.CINNABAR, Illustrated.BONE, true)
		pat.name = "GpPatronSeal_" + pid
		TooltipLayer.set_tip(pat, {"title": _t("ui.province.gp.patron.badge"), "summary": _t("ui.province.gp.patron.tooltip")})
		meta_flow.add_child(pat)

	var acc_map: Dictionary = Dictionary(v.get("great_project_access", {}))
	var acc_d: Dictionary = Dictionary(acc_map.get(pid, {}))
	if not acc_d.is_empty() and str(acc_d.get("access_status", "")) != "":
		var acc_st: String = str(acc_d.get("access_status", ""))
		var acc_bg: Color = Illustrated.CINNABAR if acc_st.begins_with("refused") else (Color("#5E4316") if acc_st == "outsider_fee" else Color("#14523B"))
		var acc_badge := _badge("✓" if not acc_st.begins_with("refused") else "✗", acc_bg, Illustrated.BONE, true)
		acc_badge.name = "GpBannerAccessBadge_" + pid
		acc_badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		TooltipLayer.set_tip(acc_badge, {"title": place_nm, "summary": _gp_resolve("gp.access." + acc_st, acc_st)})
		meta_flow.add_child(acc_badge)

	# Band 2 (Middle Pure Artwork — 100% unobstructed panoramic painting, ZERO overlaid text/boxes/medallions/buttons!)
	var art_box := Control.new()
	art_box.name = "GpBannerArtBox_" + pid
	art_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	art_box.custom_minimum_size = Vector2(0, 136 if compact else 144)
	art_box.clip_contents = true
	banner_col.add_child(art_box)

	var art_kind: String = kind_s
	if art_kind == "":
		var cands: Array = Array(gp.get("candidate_kinds", []))
		if not cands.is_empty() and cands[0] is Dictionary:
			art_kind = str((cands[0] as Dictionary).get("kind", ""))
	var banner_tex: Texture2D = great_project_banner_texture(art_kind, stage, ss)
	var art_rect := TextureRect.new()
	art_rect.name = "GpBannerArt_" + pid
	art_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	art_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art_rect.texture = banner_tex
	if ss == "unpaid":
		art_rect.modulate = Color(0.76, 0.68, 0.54, 1.0)
	elif ss == "damaged":
		art_rect.modulate = Color(0.76, 0.58, 0.56, 1.0)
	elif kind_s == "":
		art_rect.modulate = Color(0.65, 0.58, 0.50, 0.88)
	art_box.add_child(art_rect)

	if ss == "damaged":
		var dmg_tint := ColorRect.new()
		dmg_tint.name = "GpDamagedVignette_" + pid
		dmg_tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		dmg_tint.color = Color(0.38, 0.09, 0.08, 0.16)
		dmg_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art_box.add_child(dmg_tint)

	# Band 3 (Bottom Control Bar, DIRECTLY BELOW art): Circular stage medallions left + compact framed actions right (wrapping cleanly if narrow).
	var bot_bar := PanelContainer.new()
	bot_bar.name = "GpBannerControls_" + pid
	bot_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color("#24160F")
	bsb.border_color = Color(b_edge, 0.85)
	bsb.border_width_top = 1
	bsb.content_margin_left = 7.0 if compact else 8.0
	bsb.content_margin_right = 7.0 if compact else 8.0
	bsb.content_margin_top = 4.0 if compact else 5.0
	bsb.content_margin_bottom = 4.0 if compact else 5.0
	bot_bar.add_theme_stylebox_override(&"panel", bsb)
	banner_col.add_child(bot_bar)

	var ctrl_flow := HFlowContainer.new()
	ctrl_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctrl_flow.add_theme_constant_override("h_separation", 6)
	ctrl_flow.add_theme_constant_override("v_separation", 4)
	bot_bar.add_child(ctrl_flow)

	if max_stages > 0:
		var med_slot := HBoxContainer.new()
		med_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		med_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ctrl_flow.add_child(med_slot)
		_build_gp_stage_medallions(gp, med_slot)

	var action_stack := HBoxContainer.new()
	action_stack.name = "GpBannerActions_" + pid
	action_stack.size_flags_horizontal = Control.SIZE_SHRINK_END if max_stages > 0 else Control.SIZE_EXPAND_FILL
	action_stack.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	action_stack.add_theme_constant_override("separation", 4)
	ctrl_flow.add_child(action_stack)

	var jump_btn := Button.new()
	jump_btn.name = "GpCameraJump_" + pid
	jump_btn.text = "◈"
	jump_btn.custom_minimum_size = Vector2(26 if compact else 28, 28 if compact else 30)
	jump_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	jump_btn.accessibility_name = "%s: %s" % [place_nm, title_s]
	TooltipLayer.set_tip(jump_btn, {"title": place_nm, "summary": title_s})
	_style_compact_brass_button(jump_btn)
	jump_btn.pressed.connect(func(): great_project_camera_jump.emit(pid))
	action_stack.add_child(jump_btn)

	# 2. Compact Status & Progress Strip directly below the banner
	var strip := PanelContainer.new()
	strip.name = "GpStatusStrip_" + pid
	strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip.add_theme_stylebox_override(&"panel", Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 4.0 if compact else 5.0, 2))
	card.add_child(strip)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2 if compact else 3)
	strip.add_child(col)

	# Orthogonal State Pills + Stage Pips + Holder on one compact flow row
	var pills := HFlowContainer.new()
	pills.name = "GpStatePills_" + pid
	pills.add_theme_constant_override("h_separation", 4)
	pills.add_theme_constant_override("v_separation", 2)
	col.add_child(pills)
	match ss:
		"unbuilt":
			pills.add_child(_badge("○ " + _t("gp.state.unbuilt"), Color("#2A1A12"), Illustrated.BONE, true))
		"intact":
			pills.add_child(_badge("✓ " + _t("gp.state.intact"), Color("#14523B"), Illustrated.BONE, true))
		"unpaid":
			var ubg: Color = Illustrated.CINNABAR if unpaid_s >= maxi(1, ruin_s - 1) else Color("#5E4316")
			var up_pill := _badge("[!] %s (%d/%d)" % [_t("gp.state.unpaid"), unpaid_s, ruin_s], ubg, Illustrated.BONE, true)
			up_pill.name = "GpUnpaidPill_" + pid
			TooltipLayer.set_tip(up_pill, {"title": _t("gp.state.unpaid"), "summary": _t("ui.province.gp.stage_paused_unpaid")})
			pills.add_child(up_pill)
		"damaged":
			var dm_pill := _badge("✗ %s (%s %d)" % [_t("gp.state.damaged"), _t("gp.work.stage"), damaged_s], Illustrated.CINNABAR, Illustrated.BONE, true)
			dm_pill.name = "GpDamagedPill_" + pid
			TooltipLayer.set_tip(dm_pill, {"title": _t("gp.state.damaged"), "summary": _t("ui.province.gp.stage_damaged_eff", {"eff": eff_stage})})
			pills.add_child(dm_pill)
	if wp == "funding":
		var f_text: String = _t("gp.work.funding")
		var f_bg: Color = Color("#1F4580")
		if wm == "stage":
			f_text = "◆ %s %s %d" % [_t("gp.work.funding"), _t("gp.work.stage"), stage + 1]
		elif wm == "refinement":
			f_text = "◆ %s %s +%d" % [_t("gp.work.funding"), _t("gp.work.refinement"), refinement + 1]
		elif wm == "repair":
			f_text = "◆ %s %s" % [_t("gp.work.funding"), _t("gp.work.repair")]
			f_bg = Color("#5E4316")
		var fp := _badge(f_text, f_bg, Illustrated.BONE, true)
		fp.name = "GpWorkPill_" + pid
		pills.add_child(fp)
	elif wp == "building":
		var paused_u: bool = bool(gp.get("work_paused_unpaid", false)) or ss == "unpaid"
		var b_text: String = ("[!] %s (%s, %d)" % [_t("gp.work.building"), _t("gp.state.unpaid"), seas_left]) if paused_u else ("▸ %s (%d)" % [_t("gp.work.building"), seas_left])
		var bp := _badge(b_text, Color("#5E4316") if paused_u else Color("#14523B"), Illustrated.BONE, true)
		bp.name = "GpWorkPill_" + pid
		pills.add_child(bp)

	if max_stages > 0:
		var stage_row := HBoxContainer.new()
		stage_row.name = "GpStageStrip_" + pid
		stage_row.focus_mode = Control.FOCUS_ALL
		stage_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		stage_row.add_theme_constant_override("separation", 4)
		var st_lbl := Label.new()
		st_lbl.name = "GpStageText_" + pid
		st_lbl.text = _t("ui.province.gp.stage_label", {"stage": stage, "max_stages": max_stages})
		st_lbl.add_theme_font_size_override(&"font_size", 11)
		st_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
		stage_row.add_child(st_lbl)
		var pips_lbl := Label.new()
		pips_lbl.name = "GpStagePips_" + pid
		pips_lbl.text = _gp_stage_pips(stage, max_stages, eff_stage, ss, damaged_s)
		pips_lbl.add_theme_font_size_override(&"font_size", 11)
		pips_lbl.add_theme_color_override(&"font_color", Illustrated.GILT)
		stage_row.add_child(pips_lbl)
		if holder_desc != "":
			var hl := Label.new()
			hl.name = "GpHolderLabel_" + pid
			hl.text = "· " + holder_desc
			hl.add_theme_font_size_override(&"font_size", 11)
			hl.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.78))
			stage_row.add_child(hl)
		pills.add_child(stage_row)

	# Shared Construction Pool (visible whenever work_phase == "funding", even if unpaid or own-ground read-only)
	if wp == "funding":
		var t_cost: int = int(gp.get("target_cost", 0))
		var p_lt: int = int(gp.get("pool_lt", 0))
		var pct: int = int(floor(float(p_lt) * 100.0 / float(maxi(1, t_cost))))
		var pool_txt: String = _t("ui.province.gp.pool_progress", {"pool": _fmt_int(p_lt), "target": _fmt_int(t_cost), "pct": pct})
		var patron_notch: float = -1.0
		if hkind == "sect" and not is_patron and t_cost > 0:
			var p_abs: int = int(gp.get("patron_lt_abs", 10000))
			var p_frac: float = float(gp.get("patron_threshold_frac", 0.25))
			var thr: int = mini(p_abs, int(ceil(p_frac * float(t_cost) - 1e-9)))
			patron_notch = float(thr) / float(t_cost)
		col.add_child(_gp_progress_bar(p_lt, t_cost, patron_notch, pool_txt))
		var pool_meta := HFlowContainer.new()
		pool_meta.add_theme_constant_override("h_separation", 8)
		pool_meta.add_theme_constant_override("v_separation", 1)
		col.add_child(pool_meta)
		var pl_lbl := Label.new()
		pl_lbl.name = "GpPoolLabel_" + pid
		pl_lbl.text = pool_txt
		pl_lbl.add_theme_font_size_override(&"font_size", 10 if compact else 11)
		pl_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
		pool_meta.add_child(pl_lbl)

		if not is_player_ground:
			var npc_alloc: int = int(gp.get("npc_alloc", 0))
			var est_s: int = int(gp.get("est_seasons_left", -1))
			var pace_lbl := Label.new()
			pace_lbl.name = "GpHolderPace_" + pid
			pace_lbl.add_theme_font_size_override(&"font_size", 10 if compact else 11)
			pace_lbl.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.84))
			if npc_alloc > 0 and est_s >= 0:
				pace_lbl.text = _t("ui.province.gp.holder_pace", {"alloc": _fmt_int(npc_alloc), "seasons": est_s})
			else:
				var why_p: String = _t("gp.state.unpaid") if ss == "unpaid" else _t("ui.province.gp.holder_unheld")
				pace_lbl.text = _t("ui.province.gp.holder_pace_paused", {"reason": why_p})
			pool_meta.add_child(pace_lbl)

			var pledge_row := HFlowContainer.new()
			pledge_row.add_theme_constant_override("h_separation", 8)
			pledge_row.add_theme_constant_override("v_separation", 1)
			col.add_child(pledge_row)

			var p_tot: int = int(gp.get("player_pledged_total", 0))
			var p_stg: int = int(gp.get("player_pledged_stage", 0))
			var contrib_lbl := Label.new()
			contrib_lbl.name = "GpYourPledges_" + pid
			contrib_lbl.text = _t("ui.province.gp.pledge.your_total", {"total": _fmt_int(p_tot), "stage": _fmt_int(p_stg)})
			contrib_lbl.add_theme_font_size_override(&"font_size", 10 if compact else 11)
			contrib_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
			pledge_row.add_child(contrib_lbl)

			if hkind == "sect":
				var ptr_lbl := Label.new()
				ptr_lbl.name = "GpPatronTracker_" + pid
				ptr_lbl.add_theme_font_size_override(&"font_size", 10 if compact else 11)
				if is_patron:
					ptr_lbl.text = "✦ " + _t("ui.province.gp.patron.earned") + " ✓"
					ptr_lbl.add_theme_color_override(&"font_color", Illustrated.CINNABAR)
				else:
					ptr_lbl.text = _t("ui.province.gp.patron.tracker", {"needed": _fmt_int(int(gp.get("patron_needed_lt", 0)))})
					ptr_lbl.add_theme_color_override(&"font_color", Illustrated.GILT)
				TooltipLayer.set_tip(ptr_lbl, {"title": _t("ui.province.gp.patron.badge"), "summary": _t("ui.province.gp.patron.tooltip")})
				pledge_row.add_child(ptr_lbl)

			if p_stg > 0:
				var surv := Label.new()
				surv.text = _t("ui.province.gp.pledge.survives_note")
				surv.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				surv.add_theme_font_size_override(&"font_size", 10)
				surv.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.75))
				col.add_child(surv)

	# Standing state notices, levers, perk, upkeep & D4/D7 concise note
	if ss == "unpaid":
		var pl := Label.new()
		pl.text = _t("ui.province.gp.stage_paused_unpaid")
		pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		pl.add_theme_font_size_override(&"font_size", sub_fs)
		pl.add_theme_color_override(&"font_color", Color("#6E4600"))
		col.add_child(pl)
	elif ss == "damaged":
		var dl := Label.new()
		dl.text = _t("ui.province.gp.stage_damaged_eff", {"eff": eff_stage})
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.add_theme_font_size_override(&"font_size", sub_fs)
		dl.add_theme_color_override(&"font_color", Illustrated.CINNABAR)
		col.add_child(dl)

	for raw_lv in Array(gp.get("lever_breakdowns", [])):
		if not (raw_lv is Dictionary):
			continue
		var lv_d: Dictionary = raw_lv as Dictionary
		var lv_lbl_s: String = _gp_resolve(str(lv_d.get("label_key", "")), str(lv_d.get("label", "")))
		var lv_val_s: String = str(lv_d.get("value_text", ""))
		var lv_row := Label.new()
		lv_row.text = ("%s: %s" % [lv_lbl_s, lv_val_s]) if lv_val_s != "" else lv_lbl_s
		lv_row.focus_mode = Control.FOCUS_ALL
		lv_row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lv_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lv_row.add_theme_font_size_override(&"font_size", sub_fs)
		lv_row.add_theme_color_override(&"font_color", Illustrated.INK)
		var bd_src: Variant = lv_d.get("breakdown", lv_d)
		TooltipLayer.set_tip(lv_row, structured_breakdown_tip(lv_lbl_s, bd_src, "", _loc()))
		col.add_child(lv_row)

	if kind_s != "":
		var perk_nm: String = _gp_resolve(str(gp.get("perk_name", "gp.kind.%s.perk_name" % kind_s)), kind_s)
		var perk_desc: String = _gp_resolve(str(gp.get("perk_desc", "gp.kind.%s.perk_desc" % kind_s)), "")
		var perk_unlocked: bool = bool(gp.get("perk_unlocked", false))
		var perk_lbl := Label.new()
		perk_lbl.name = "GpPerkLine_" + pid
		perk_lbl.focus_mode = Control.FOCUS_ALL
		perk_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		perk_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		perk_lbl.add_theme_font_size_override(&"font_size", sub_fs)
		if perk_unlocked:
			perk_lbl.text = "✦ %s — %s" % [perk_nm, perk_desc]
			perk_lbl.add_theme_color_override(&"font_color", Color("#14523B"))
		else:
			perk_lbl.text = "◈ " + _t("ui.province.gp.perk_locked", {"max_stages": max_stages, "perk_name": perk_nm})
			perk_lbl.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.82))
		TooltipLayer.set_tip(perk_lbl, structured_breakdown_tip(perk_nm, gp.get("perk_breakdown", {}), perk_desc, _loc()))
		col.add_child(perk_lbl)

		if stage >= 1 or maint != "":
			var up_lbl := Label.new()
			up_lbl.name = "GpUpkeepLine_" + pid
			up_lbl.focus_mode = Control.FOCUS_ALL
			up_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			up_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			up_lbl.add_theme_font_size_override(&"font_size", sub_fs)
			up_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
			if maint == "upkept":
				var up_tot: int = int(gp.get("upkeep_season", 0))
				if is_player_ground:
					var earth_pct: int = _gp_earth_discount_pct(gp)
					up_lbl.text = _t("ui.abode.monument.upkeep_earth_line", {"upkeep": _fmt_int(up_tot), "earth_pct": earth_pct})
				else:
					up_lbl.text = _t("ui.province.gp.upkeep_line", {
						"total": _fmt_int(up_tot),
						"cash": _fmt_int(int(gp.get("upkeep_cash", 0))),
						"kind": _fmt_int(int(gp.get("upkeep_kind", 0))),
					})
				TooltipLayer.set_tip(up_lbl, structured_breakdown_tip(_t("gp.maintenance.upkept"), gp.get("upkeep_breakdown", {}), _t("ui.province.gp.upkeep_priority_note"), _loc()))
			else:
				up_lbl.text = _t("ui.province.gp.upkeep_permanent")
				TooltipLayer.set_tip(up_lbl, {"title": _t("gp.maintenance.permanent"), "summary": _t("ui.province.gp.upkeep_permanent")})
			col.add_child(up_lbl)

		if stage >= 1 or wp != "idle":
			var lag_lbl := Label.new()
			lag_lbl.name = "GpLagNote_" + pid
			lag_lbl.text = _t("ui.province.gp.lag_note")
			lag_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lag_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lag_lbl.add_theme_font_size_override(&"font_size", 10)
			lag_lbl.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.74))
			col.add_child(lag_lbl)

	# 3. Right-edge action buttons + Expandable Inline Drawer (below progress strip, hidden until clicked)
	if is_player_ground:
		# UX B2 Option A: Phase-2 Own-Ground strictly read-only -> [Open Abode Monument ›]
		var open_ab := Button.new()
		open_ab.name = "GpOpenAbodeMonument_" + pid
		open_ab.text = _t("ui.province.gp.open_abode_monument")
		open_ab.theme_type_variation = &"CommitButton"
		open_ab.custom_minimum_size = Vector2(82, 30)
		open_ab.add_theme_font_size_override(&"font_size", 11 if compact else 12)
		open_ab.accessibility_name = open_ab.text
		open_ab.pressed.connect(func():
			open_abode_monument_requested.emit()
			open_requested.emit("abode", "", "monument"))
		action_stack.add_child(open_ab)
		return

	if wp == "funding" and int(gp.get("rem_lt", 0)) > 0:
		_build_gp_pledge_stepper(gp, action_stack, card, look_locked)
	elif wp == "idle":
		_build_gp_work_controls(gp, action_stack, card, look_locked)


func _build_gp_pledge_stepper(gp: Dictionary, action_stack: Control, drawer_parent: Control, look_locked: bool) -> void:
	var pid: String = str(gp.get("place_id", ""))
	var hkind: String = str(gp.get("holder_kind", "unheld"))
	var holder_name: String = str(gp.get("holder_name", ""))
	var is_own_sect: bool = bool(gp.get("is_own_sect_holder", false))
	var is_patron: bool = bool(gp.get("is_patron", false))
	var rem_lt: int = int(gp.get("rem_lt", 0))
	var target_cost: int = int(gp.get("target_cost", 0))
	var player_lt: int = int(gp.get("player_linh_thach", 0))
	var base_min: int = maxi(1, int(gp.get("min_pledge", 100)))
	var min_allowed: int = mini(rem_lt, base_min)
	var max_allowed: int = mini(rem_lt, player_lt)
	var can_pledge: bool = bool(gp.get("can_pledge", false)) and not look_locked and max_allowed >= min_allowed and min_allowed > 0
	var refusal_key: String = str(gp.get("pledge_refusal_reason", ""))
	if look_locked:
		refusal_key = "gp.refusal.look_only_lock"
	elif not can_pledge and refusal_key == "" and player_lt < min_allowed:
		refusal_key = "gp.refusal.insufficient_stones"
	var sub_fs: int = 11 if compact else 12
	var is_open: bool = _pledge_open_for == pid and can_pledge

	var pbtn := Button.new()
	pbtn.name = "GpPledgeToggle_" + pid
	pbtn.text = _t("ui.province.gp.pledge.btn") + (" ▲" if is_open else " ▾")
	pbtn.custom_minimum_size = Vector2(78 if compact else 88, 30)
	pbtn.add_theme_font_size_override(&"font_size", sub_fs)
	pbtn.disabled = not can_pledge
	if can_pledge:
		pbtn.theme_type_variation = &"CommitButton"
	else:
		_style_compact_brass_button(pbtn)
	if refusal_key != "":
		var rtxt: String = _gp_resolve(refusal_key, refusal_key)
		pbtn.accessibility_name = "%s: %s" % [_t("ui.province.gp.pledge.btn"), rtxt]
		TooltipLayer.set_tip(pbtn, {"title": _t("ui.province.gp.pledge.btn"), "summary": rtxt})
	else:
		pbtn.accessibility_name = _t("ui.province.gp.pledge.btn")
	pbtn.pressed.connect(func():
		if _pledge_open_for == pid:
			_pledge_open_for = ""
			_armed = {}
		else:
			_pledge_open_for = pid
			_commission_open_for = ""
			_armed = {}
			if not _pledge_amounts.has(pid):
				_pledge_amounts[pid] = min_allowed
			else:
				_pledge_amounts[pid] = clampi(int(_pledge_amounts[pid]), min_allowed, max_allowed)
		_rebuild_in_place())
	_gp_trigger_btns["pledge:" + pid] = pbtn
	action_stack.add_child(pbtn)
	if look_locked:
		var lb: PanelContainer = lock_badge({"title": _t("ui.province.gp.pledge.btn"), "summary": _t("gp.refusal.look_only_lock")}, _loc())
		action_stack.add_child(lb)
		pbtn.set_meta(&"lock_badge", lb)
	elif not can_pledge and refusal_key != "":
		var rl := Label.new()
		rl.name = "GpPledgeRefusal_" + pid
		rl.text = _gp_resolve(refusal_key, refusal_key)
		rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rl.add_theme_font_size_override(&"font_size", 11)
		rl.add_theme_color_override(&"font_color", Illustrated.CINNABAR)
		drawer_parent.add_child(rl)

	if not is_open:
		return

	var cur_amt: int = clampi(int(_pledge_amounts.get(pid, min_allowed)), min_allowed, max_allowed)
	_pledge_amounts[pid] = cur_amt

	var drawer := PanelContainer.new()
	drawer.name = "GpPledgeStepper_" + pid
	drawer.add_theme_stylebox_override(&"panel", Illustrated.recess(Color("#EDE1BE"), Illustrated.BRASS, 1, 6.0 if compact else 7.0, 3))
	drawer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	drawer_parent.add_child(drawer)
	var dcol := VBoxContainer.new()
	dcol.add_theme_constant_override("separation", 4)
	drawer.add_child(dcol)

	# SpinBox row with explicit >= 32x32 [-] / [+] buttons & IME-safe LineEdit (context_menu_enabled = false)
	var spin_row := HBoxContainer.new()
	spin_row.add_theme_constant_override("separation", 4)
	dcol.add_child(spin_row)
	var minus_btn := Button.new()
	minus_btn.name = "GpPledgeMinus_" + pid
	minus_btn.text = "−"
	minus_btn.custom_minimum_size = Vector2(32, 32)
	spin_row.add_child(minus_btn)
	var spin := SpinBox.new()
	spin.name = "GpPledgeSpin_" + pid
	spin.min_value = float(min_allowed)
	spin.max_value = float(max_allowed)
	spin.step = 1.0
	spin.rounded = true
	spin.value = float(cur_amt)
	spin.custom_minimum_size = Vector2(90, 32)
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sle: LineEdit = spin.get_line_edit()
	if sle != null:
		sle.context_menu_enabled = false
		sle.add_theme_color_override(&"font_color", Illustrated.INK)
		sle.add_theme_color_override(&"font_uneditable_color", Color("#4A3A2A"))
	spin_row.add_child(spin)
	var plus_btn := Button.new()
	plus_btn.name = "GpPledgePlus_" + pid
	plus_btn.text = "+"
	plus_btn.custom_minimum_size = Vector2(32, 32)
	spin_row.add_child(plus_btn)

	# Preset Chips (HFlowContainer, >= 32x32)
	var presets := HFlowContainer.new()
	presets.name = "GpPledgePresets_" + pid
	presets.add_theme_constant_override("h_separation", 4)
	presets.add_theme_constant_override("v_separation", 4)
	dcol.add_child(presets)
	var p_min := Button.new()
	p_min.name = "GpPresetMin_" + pid
	p_min.text = _t("ui.province.gp.pledge.preset_min")
	p_min.custom_minimum_size = Vector2(44, 32)
	p_min.add_theme_font_size_override(&"font_size", sub_fs)
	p_min.pressed.connect(func(): spin.value = float(min_allowed))
	presets.add_child(p_min)

	if hkind == "sect":
		var patron_needed: int = int(gp.get("patron_needed_lt", 0))
		var p_pat := Button.new()
		p_pat.name = "GpPresetPatron_" + pid
		p_pat.text = _t("ui.province.gp.pledge.preset_patron")
		p_pat.custom_minimum_size = Vector2(54, 32)
		p_pat.add_theme_font_size_override(&"font_size", sub_fs)
		var pat_ok: bool = (not is_patron) and patron_needed > 0 and patron_needed <= player_lt and patron_needed <= rem_lt
		p_pat.disabled = not pat_ok
		if is_patron:
			TooltipLayer.set_tip(p_pat, {"title": _t("ui.province.gp.pledge.preset_patron"), "summary": _t("ui.province.gp.patron.earned")})
		elif patron_needed > player_lt:
			TooltipLayer.set_tip(p_pat, {"title": _t("ui.province.gp.pledge.preset_patron"), "summary": _t("gp.refusal.insufficient_stones")})
		elif patron_needed > rem_lt:
			TooltipLayer.set_tip(p_pat, {"title": _t("ui.province.gp.pledge.preset_patron"), "summary": _t("gp.refusal.exceeds_remaining")})
		p_pat.pressed.connect(func(): spin.value = float(clampi(patron_needed, min_allowed, max_allowed)))
		presets.add_child(p_pat)

	var v25: int = clampi(int(ceil(0.25 * float(rem_lt))), min_allowed, max_allowed)
	var p_25 := Button.new()
	p_25.name = "GpPreset25_" + pid
	p_25.text = _t("ui.province.gp.pledge.preset_25")
	p_25.custom_minimum_size = Vector2(44, 32)
	p_25.add_theme_font_size_override(&"font_size", sub_fs)
	p_25.pressed.connect(func(): spin.value = float(v25))
	presets.add_child(p_25)

	var v50: int = clampi(int(ceil(0.50 * float(rem_lt))), min_allowed, max_allowed)
	var p_50 := Button.new()
	p_50.name = "GpPreset50_" + pid
	p_50.text = _t("ui.province.gp.pledge.preset_50")
	p_50.custom_minimum_size = Vector2(44, 32)
	p_50.add_theme_font_size_override(&"font_size", sub_fs)
	p_50.pressed.connect(func(): spin.value = float(v50))
	presets.add_child(p_50)

	var p_fin := Button.new()
	p_fin.name = "GpPresetFinish_" + pid
	p_fin.text = _t("ui.province.gp.pledge.preset_finish")
	p_fin.custom_minimum_size = Vector2(68, 32)
	p_fin.add_theme_font_size_override(&"font_size", sub_fs)
	var can_finish: bool = player_lt >= rem_lt
	p_fin.disabled = not can_finish
	if not can_finish:
		TooltipLayer.set_tip(p_fin, {"title": _t("ui.province.gp.pledge.preset_finish"), "summary": _t("gp.refusal.insufficient_stones")})
	p_fin.pressed.connect(func(): spin.value = float(rem_lt))
	presets.add_child(p_fin)

	# Live Preview Labels (in-place <= 16 ms update without rebuilding the window)
	var cost_lbl := Label.new()
	cost_lbl.name = "GpPreviewCost_" + pid
	cost_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cost_lbl.add_theme_font_size_override(&"font_size", sub_fs)
	cost_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
	dcol.add_child(cost_lbl)

	var cp_lbl := Label.new()
	cp_lbl.name = "GpPreviewCp_" + pid
	cp_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cp_lbl.add_theme_font_size_override(&"font_size", sub_fs)
	cp_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
	dcol.add_child(cp_lbl)

	var st_lbl := Label.new()
	st_lbl.name = "GpPreviewSt_" + pid
	st_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	st_lbl.add_theme_font_size_override(&"font_size", sub_fs)
	st_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
	dcol.add_child(st_lbl)

	var pat_callout := Label.new()
	pat_callout.name = "GpPreviewPatron_" + pid
	pat_callout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pat_callout.add_theme_font_size_override(&"font_size", sub_fs)
	pat_callout.add_theme_color_override(&"font_color", Illustrated.CINNABAR)
	pat_callout.accessibility_live = AccessibilityServer.LIVE_POLITE
	dcol.add_child(pat_callout)

	var fill_lbl := Label.new()
	fill_lbl.name = "GpPreviewFill_" + pid
	fill_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fill_lbl.add_theme_font_size_override(&"font_size", sub_fs)
	fill_lbl.add_theme_color_override(&"font_color", Color("#14523B"))
	dcol.add_child(fill_lbl)

	var arm_btn: Button = null
	var pledge_confirm_key: String = "gp_pledge:" + pid
	if str(_armed.get("key", "")) == pledge_confirm_key:
		_build_confirm_in_place(dcol)
	else:
		arm_btn = Button.new()
		arm_btn.name = "GpPledgeArm_" + pid
		arm_btn.theme_type_variation = &"CommitButton"
		arm_btn.custom_minimum_size = Vector2(0, 32)
		arm_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		arm_btn.add_theme_font_size_override(&"font_size", sub_fs)
		var proj_title: String = _gp_display_title(gp)
		arm_btn.pressed.connect(func():
			var amt_now: int = clampi(int(round(spin.value)), min_allowed, max_allowed)
			_pledge_amounts[pid] = amt_now
			_arm_confirm({
				"key": pledge_confirm_key,
				"action": "pledge_great_project",
				"args": [pid, amt_now],
				"text": _t("ui.province.gp.pledge.confirm_prompt", {"amount": _fmt_int(amt_now), "project": proj_title}),
				"confirm_label": _t("ui.province.gp.pledge.confirm_btn"),
				"return_key": "pledge_arm:" + pid,
			}))
		_gp_trigger_btns["pledge_arm:" + pid] = arm_btn
		dcol.add_child(arm_btn)

	var cp_per_lt: float = float(gp.get("gp_cp_per_lt", 0.5))
	var st_unit: int = maxi(1, int(gp.get("gp_st_lt_unit", 1000)))
	var st_cap: int = int(gp.get("gp_st_cap_season", 10))
	var st_used: int = int(gp.get("gp_st_raw_used", 0))
	var player_st: float = float(gp.get("player_st", 0.0))
	var pledged_total: int = int(gp.get("player_pledged_total", 0))
	var pledged_stage: int = int(gp.get("player_pledged_stage", 0))
	var patron_abs: int = int(gp.get("patron_lt_abs", 10000))
	var patron_frac: float = float(gp.get("patron_threshold_frac", 0.25))
	var build_seas: int = maxi(1, int(gp.get("seasons_left", 1)))

	var refresh_preview := func(raw_val: float) -> void:
		var amt: int = clampi(int(round(raw_val)), min_allowed, max_allowed)
		_pledge_amounts[pid] = amt
		cost_lbl.text = _t("ui.province.gp.pledge.cost_burn", {"amount": _fmt_int(amt)})
		if is_own_sect:
			cp_lbl.text = _t("ui.province.gp.pledge.cp_member", {"cp": _fmt_int(int(floor(float(amt) * cp_per_lt)))})
		else:
			cp_lbl.text = _t("ui.province.gp.pledge.cp_non_member")
		if hkind == "sect":
			var raw_pts: int = int(floor(float(amt) / float(st_unit)))
			var eff_raw: int = mini(raw_pts, maxi(0, st_cap - st_used))
			var dim: float = maxf(0.0, 1.0 - maxf(0.0, player_st) / 100.0)
			var st_gain: float = float(eff_raw) * dim
			st_lbl.text = _t("ui.province.gp.pledge.st_gain", {
				"st": _loc().fmt.format_decimal(st_gain, 1),
				"holder": holder_name,
				"used": st_used,
				"cap": st_cap,
			})
			st_lbl.add_theme_color_override(&"font_color", Color("#6E4600") if raw_pts > maxi(0, st_cap - st_used) else Illustrated.INK)
		else:
			st_lbl.text = _t("ui.province.gp.pledge.st_unheld")
		var grants_patron: bool = false
		if hkind == "sect" and not is_patron:
			var thr_stage: int = int(ceil(patron_frac * float(target_cost) - 1e-9)) if target_cost > 0 else patron_abs
			grants_patron = (pledged_total + amt >= patron_abs) or (pledged_stage + amt >= thr_stage)
		pat_callout.visible = grants_patron
		if grants_patron:
			pat_callout.text = "✦ " + _t("ui.province.gp.patron.grants") + " ✓"
		fill_lbl.visible = amt >= rem_lt
		if fill_lbl.visible:
			fill_lbl.text = _t("ui.province.gp.pledge.fills_pool", {"seasons": build_seas})
		if arm_btn != null and is_instance_valid(arm_btn):
			arm_btn.text = _t("ui.abode.monument.btn_pledge", {"amount": _fmt_int(amt)})

	refresh_preview.call(float(cur_amt))
	spin.value_changed.connect(refresh_preview)
	minus_btn.pressed.connect(func():
		var delta: int = 1000 if Input.is_key_pressed(KEY_SHIFT) else 100
		spin.value = float(clampi(int(round(spin.value)) - delta, min_allowed, max_allowed)))
	plus_btn.pressed.connect(func():
		var delta: int = 1000 if Input.is_key_pressed(KEY_SHIFT) else 100
		spin.value = float(clampi(int(round(spin.value)) + delta, min_allowed, max_allowed)))


func _build_gp_work_controls(gp: Dictionary, action_stack: Control, drawer_parent: Control, look_locked: bool) -> void:
	var pid: String = str(gp.get("place_id", ""))
	var kind_s: String = str(gp.get("kind", ""))
	var ss: String = str(gp.get("standing_state", "unbuilt"))
	var stage: int = int(gp.get("stage", 0))
	var max_stages: int = int(gp.get("max_stages", 0))
	var refinement: int = int(gp.get("refinement", 0))
	var damaged_s: int = int(gp.get("damaged_stage", 0))
	var prov_busy: bool = bool(gp.get("province_project_busy", false))
	var can_start: bool = bool(gp.get("can_start_work", false)) and not look_locked and not prov_busy
	var refusal_key: String = str(gp.get("start_work_refusal_reason", ""))
	if look_locked:
		refusal_key = "gp.refusal.look_only_lock"
	elif prov_busy:
		refusal_key = "gp.refusal.province_project_busy"
	var modes: Array = Array(gp.get("start_work_modes", []))
	var candidates: Array = Array(gp.get("candidate_kinds", []))
	var sub_fs: int = 11 if compact else 12

	if modes.is_empty() and candidates.is_empty() and refusal_key == "":
		return

	if ss == "unbuilt":
		var is_open: bool = _commission_open_for == pid and can_start
		var cbtn := Button.new()
		cbtn.name = "GpCommissionToggle_" + pid
		cbtn.text = _t("ui.province.gp.work_start.commission") + (" ▲" if is_open else " ▾")
		cbtn.custom_minimum_size = Vector2(84 if compact else 96, 30)
		cbtn.add_theme_font_size_override(&"font_size", sub_fs)
		cbtn.disabled = not can_start
		if can_start:
			cbtn.theme_type_variation = &"CommitButton"
		else:
			_style_compact_brass_button(cbtn)
		if refusal_key != "":
			var rtxt: String = _gp_resolve(refusal_key, refusal_key)
			cbtn.accessibility_name = "%s: %s" % [_t("ui.province.gp.work_start.commission"), rtxt]
			TooltipLayer.set_tip(cbtn, {"title": _t("ui.province.gp.work_start.commission"), "summary": rtxt})
		cbtn.pressed.connect(func():
			_commission_open_for = "" if _commission_open_for == pid else pid
			_pledge_open_for = ""
			_armed = {}
			_rebuild_in_place())
		_gp_trigger_btns["work:" + pid] = cbtn
		action_stack.add_child(cbtn)
		if look_locked or prov_busy:
			var lb: PanelContainer = lock_badge({"title": _t("ui.province.gp.work_start.commission"), "summary": _gp_resolve(refusal_key, refusal_key)}, _loc())
			action_stack.add_child(lb)
			cbtn.set_meta(&"lock_badge", lb)
		if not can_start and refusal_key != "":
			var rl := Label.new()
			rl.name = "GpWorkRefusal_" + pid
			rl.text = _gp_resolve(refusal_key, refusal_key)
			rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			rl.add_theme_font_size_override(&"font_size", 11)
			rl.add_theme_color_override(&"font_color", Illustrated.CINNABAR)
			drawer_parent.add_child(rl)
		if is_open:
			var picker := VBoxContainer.new()
			picker.name = "GpCommissionPicker_" + pid
			picker.add_theme_constant_override("separation", 5)
			drawer_parent.add_child(picker)
			for raw_c in candidates:
				if not (raw_c is Dictionary):
					continue
				var cd: Dictionary = raw_c as Dictionary
				var ck: String = str(cd.get("kind", ""))
				var cname: String = _gp_display_title(cd)
				var ccost: int = int(cd.get("stage1_cost", 0))
				var cseas: int = int(cd.get("stage1_seasons", 1))
				var ccard := PanelContainer.new()
				ccard.name = "GpCandidate_" + ck
				ccard.add_theme_stylebox_override(&"panel", Illustrated.recess(Color("#EDE1BE"), Illustrated.BRASS_DIM, 1, 5.0, 2))
				picker.add_child(ccard)
				var ccol := VBoxContainer.new()
				ccol.add_theme_constant_override("separation", 3)
				ccard.add_child(ccol)
				var clbl := Label.new()
				clbl.text = "%s · %s · %s LT (%d)" % [cname, _gp_maintenance_label(str(cd.get("maintenance", "permanent"))), _fmt_int(ccost), cseas]
				clbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				clbl.focus_mode = Control.FOCUS_ALL
				clbl.add_theme_font_size_override(&"font_size", sub_fs)
				clbl.add_theme_color_override(&"font_color", Illustrated.INK)
				TooltipLayer.set_tip(clbl, structured_breakdown_tip(cname, cd.get("cost_breakdown", {}), _gp_resolve(str(cd.get("perk_desc", "")), ""), _loc()))
				ccol.add_child(clbl)
				var ckey: String = "gp_work:%s:stage:%s" % [pid, ck]
				if str(_armed.get("key", "")) == ckey:
					_build_confirm_in_place(ccol)
				else:
					var pick_btn := Button.new()
					pick_btn.name = "GpPickKind_" + ck
					pick_btn.text = _t("ui.province.gp.work_start.commission")
					pick_btn.custom_minimum_size = Vector2(0, 32)
					pick_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
					pick_btn.add_theme_font_size_override(&"font_size", sub_fs)
					pick_btn.pressed.connect(_arm_confirm.bind({
						"key": ckey,
						"action": "start_great_project_work",
						"args": [pid, "stage", ck],
						"text": _t("ui.province.gp.work_start.confirm_prompt", {"project": cname, "cost": _fmt_int(ccost), "seasons": cseas}),
						"confirm_label": _t("ui.dao_do.confirm"),
						"return_key": ckey,
					}))
					_gp_trigger_btns[ckey] = pick_btn
					ccol.add_child(pick_btn)
		return

	# Existing monument: Start Next Stage / Start Refinement / Open Repair -> canonical 3-arg start_great_project_work
	var mode_d: Dictionary = modes[0] as Dictionary if not modes.is_empty() and modes[0] is Dictionary else {}
	var wmode: String = str(mode_d.get("work_mode", "repair" if ss == "damaged" else ("stage" if stage < max_stages else "refinement")))
	var tcost: int = int(mode_d.get("target_cost", 0))
	var tseas: int = int(mode_d.get("seasons", 1))
	var btn_label: String = ""
	if wmode == "repair":
		btn_label = _t("ui.province.gp.work_start.repair", {"stage": damaged_s})
	elif wmode == "refinement":
		btn_label = _t("ui.province.gp.work_start.refine", {"refinement": refinement + 1})
	else:
		btn_label = _t("ui.province.gp.work_start.next_stage", {"stage": stage + 1})
	var wkey: String = "gp_work:%s:%s:%s" % [pid, wmode, kind_s]
	var wbtn := Button.new()
	wbtn.name = "GpStartWork_" + pid
	wbtn.text = btn_label
	wbtn.custom_minimum_size = Vector2(84 if compact else 96, 30)
	wbtn.add_theme_font_size_override(&"font_size", sub_fs)
	wbtn.disabled = not can_start
	if can_start:
		wbtn.theme_type_variation = &"CommitButton"
	else:
		_style_compact_brass_button(wbtn)
	var bd_tip: Dictionary = structured_breakdown_tip(btn_label, mode_d.get("cost_breakdown", {}), _gp_resolve(refusal_key, "") if refusal_key != "" else "", _loc())
	TooltipLayer.set_tip(wbtn, bd_tip)
	wbtn.pressed.connect(_arm_confirm.bind({
		"key": wkey,
		"action": "start_great_project_work",
		"args": [pid, wmode, kind_s],
		"text": _t("ui.province.gp.work_start.confirm_prompt", {"project": _gp_display_title(gp), "cost": _fmt_int(tcost), "seasons": tseas}),
		"confirm_label": _t("ui.dao_do.confirm"),
		"return_key": "work:" + pid,
	}))
	_gp_trigger_btns["work:" + pid] = wbtn
	action_stack.add_child(wbtn)
	if look_locked or prov_busy:
		var lb: PanelContainer = lock_badge({"title": btn_label, "summary": _gp_resolve(refusal_key, refusal_key)}, _loc())
		action_stack.add_child(lb)
		wbtn.set_meta(&"lock_badge", lb)
	if str(_armed.get("key", "")) == wkey:
		_build_confirm_in_place(drawer_parent)
	elif not can_start and refusal_key != "":
		var rl := Label.new()
		rl.name = "GpWorkRefusal_" + pid
		rl.text = _gp_resolve(refusal_key, refusal_key)
		rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rl.add_theme_font_size_override(&"font_size", 11)
		rl.add_theme_color_override(&"font_color", Illustrated.CINNABAR)
		drawer_parent.add_child(rl)


func _build_place_perk_banner(v: Dictionary, pid: String, parent: Control) -> void:
	var access_map: Dictionary = Dictionary(v.get("great_project_access", {}))
	var acc: Dictionary = Dictionary(access_map.get(pid, {}))
	var sub_fs: int = 12 if compact else 13
	if acc.is_empty():
		# Check if a completed intact passive landmark stands at pid in great_projects
		for raw_gp in Array(v.get("great_projects", [])):
			if raw_gp is Dictionary:
				var gp: Dictionary = raw_gp as Dictionary
				if str(gp.get("place_id", "")) == pid and bool(gp.get("perk_unlocked", false)) and str(gp.get("standing_state", "")) == "intact":
					var pbanner := PanelContainer.new()
					pbanner.name = "GpPerkBanner_" + pid
					pbanner.add_theme_stylebox_override(&"panel", Illustrated.recess(Color("#EFE2BE"), Illustrated.BRASS_DIM, 1, 5.0, 2))
					parent.add_child(pbanner)
					var pcol := VBoxContainer.new()
					pcol.add_theme_constant_override("separation", 3)
					pbanner.add_child(pcol)
					var pill := _badge("✓ " + _t("ui.province.gp.perk_passive_free"), Color("#14523B"), Illustrated.BONE, compact)
					pill.name = "GpPassivePerkPill_" + pid
					pcol.add_child(pill)
					var pnm: String = _gp_resolve(str(gp.get("perk_name", "")), "")
					var pdesc: String = _gp_resolve(str(gp.get("perk_desc", "")), "")
					var pl := Label.new()
					pl.text = "%s — %s" % [pnm, pdesc]
					pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					pl.focus_mode = Control.FOCUS_ALL
					pl.add_theme_font_size_override(&"font_size", sub_fs)
					pl.add_theme_color_override(&"font_color", Illustrated.INK)
					TooltipLayer.set_tip(pl, structured_breakdown_tip(pnm, gp.get("perk_breakdown", {}), pdesc, _loc()))
					pcol.add_child(pl)
					return
		return

	if not bool(acc.get("perk_active", false)) and str(acc.get("access_status", "")) == "":
		return

	var banner := PanelContainer.new()
	banner.name = "GpPerkBanner_" + pid
	banner.add_theme_stylebox_override(&"panel", Illustrated.recess(Color("#EFE2BE"), Illustrated.BRASS, 1, 6.0 if compact else 7.0, 3))
	banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(banner)
	var bcol := VBoxContainer.new()
	bcol.add_theme_constant_override("separation", 4)
	banner.add_child(bcol)

	var perk_nm: String = _gp_resolve(str(acc.get("perk_name", "")), str(acc.get("kind", "")))
	var perk_desc: String = _gp_resolve(str(acc.get("perk_desc", "")), "")
	var has_active: bool = bool(acc.get("has_active_perk", false))

	if not has_active:
		var ppill := _badge("✓ " + _t("ui.province.gp.perk_passive_free"), Color("#14523B"), Illustrated.BONE, compact)
		ppill.name = "GpPassivePerkPill_" + pid
		bcol.add_child(ppill)
		var pinfo := Label.new()
		pinfo.text = "✦ %s — %s" % [perk_nm, perk_desc]
		pinfo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		pinfo.focus_mode = Control.FOCUS_ALL
		pinfo.add_theme_font_size_override(&"font_size", sub_fs)
		pinfo.add_theme_color_override(&"font_color", Illustrated.INK)
		TooltipLayer.set_tip(pinfo, structured_breakdown_tip(perk_nm, acc.get("perk_breakdown", {}), perk_desc, _loc()))
		bcol.add_child(pinfo)
		return

	# Active Signature Landmark Perk Banner
	var hdr := Label.new()
	hdr.text = "✦ %s" % perk_nm
	hdr.focus_mode = Control.FOCUS_ALL
	hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hdr.add_theme_font_size_override(&"font_size", 13 if compact else 14)
	hdr.add_theme_color_override(&"font_color", Illustrated.INK)
	TooltipLayer.set_tip(hdr, structured_breakdown_tip(perk_nm, acc.get("perk_breakdown", {}), perk_desc, _loc()))
	bcol.add_child(hdr)

	var fee: int = int(acc.get("access_fee", 0))
	var status: String = str(acc.get("access_status", ""))
	var pill_text: String = ""
	var pill_bg: Color = Color("#14523B")
	var pill_tip: Variant = structured_breakdown_tip(perk_nm, acc.get("fee_breakdown", {}), perk_desc, _loc())
	match status:
		"free_member":
			pill_text = "✓ " + _t("gp.access.free_member")
			pill_bg = Color("#14523B")
		"free_patron":
			pill_text = "✦ " + _t("gp.access.free_patron")
			pill_bg = Illustrated.CINNABAR
			pill_tip = {"title": _t("gp.access.free_patron"), "summary": _t("ui.province.gp.patron.tooltip")}
		"free_unheld":
			pill_text = "✓ " + _t("gp.access.free_unheld")
			pill_bg = Color("#14523B")
		"free_honored":
			pill_text = "✓ " + _t("gp.access.free_honored")
			pill_bg = Color("#14523B")
		"outsider_fee":
			pill_text = "◈ " + _t("gp.access.outsider_fee", {"fee": _fmt_int(fee)})
			pill_bg = Color("#5E4316")
		"refused_closed":
			pill_text = "✗ " + _t("gp.access.refused_closed")
			pill_bg = Illustrated.CINNABAR
			pill_tip = {"title": _t("gp.access.refused_closed"), "summary": _t("gp.refusal.sect_closed")}
		"refused_hostile":
			pill_text = "✗ " + _t("gp.access.refused_hostile")
			pill_bg = Illustrated.CINNABAR
			pill_tip = {"title": _t("gp.access.refused_hostile"), "summary": _t("gp.refusal.hostile_or_war")}
	if pill_text != "":
		var pill_flow := HFlowContainer.new()
		pill_flow.add_theme_constant_override("h_separation", 5)
		pill_flow.add_theme_constant_override("v_separation", 3)
		bcol.add_child(pill_flow)
		var apill := _badge(pill_text, pill_bg, Illustrated.BONE, compact)
		apill.name = "GpAccessPill_" + pid
		apill.focus_mode = Control.FOCUS_ALL
		TooltipLayer.set_tip(apill, pill_tip)
		pill_flow.add_child(apill)

	var desc_lbl := Label.new()
	desc_lbl.text = perk_desc
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.add_theme_font_size_override(&"font_size", 12 if compact else 13)
	desc_lbl.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.88))
	bcol.add_child(desc_lbl)

	var cadence: String = str(acc.get("perk_cadence", ""))
	if cadence == "per_use":
		var pu := Label.new()
		pu.name = "GpPerUseNote_" + pid
		pu.text = _t("ui.province.gp.access.per_use_note")
		pu.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		pu.add_theme_font_size_override(&"font_size", 12)
		pu.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.80))
		bcol.add_child(pu)
	elif cadence in ["per_season", "yearly_array", "seasonal"]:
		var pass_on: bool = bool(acc.get("pass_enabled", false))
		var can_tog: bool = bool(acc.get("can_toggle", false)) and not locked
		var tog_ref: String = "gp.refusal.look_only_lock" if locked else str(acc.get("toggle_refusal_reason", ""))
		var akey: String = "gp_access:" + pid
		if str(_armed.get("key", "")) == akey:
			_build_confirm_in_place(bcol)
		else:
			var trow := HBoxContainer.new()
			trow.add_theme_constant_override("separation", 6)
			bcol.add_child(trow)
			var tbtn := Button.new()
			tbtn.name = "GpPassToggle_" + pid
			tbtn.custom_minimum_size = Vector2(0, 32)
			tbtn.add_theme_font_size_override(&"font_size", sub_fs)
			if pass_on:
				tbtn.text = "✓ " + _t("ui.province.gp.access.disable_pass")
			elif fee <= 0:
				tbtn.text = _t("ui.province.gp.access.enable_free_pass")
			elif cadence == "yearly_array":
				tbtn.text = _t("ui.province.gp.access.enable_yearly_pass", {"fee": _fmt_int(fee)})
			else:
				tbtn.text = _t("ui.province.gp.access.enable_season_pass", {"fee": _fmt_int(fee)})
			tbtn.disabled = not can_tog
			if tog_ref != "":
				var trtxt: String = _gp_resolve(tog_ref, tog_ref)
				TooltipLayer.set_tip(tbtn, {"title": tbtn.text, "summary": trtxt})
				tbtn.accessibility_name = "%s: %s" % [tbtn.text, trtxt]
			else:
				TooltipLayer.set_tip(tbtn, pill_tip)
			var holder_nm: String = str(acc.get("holder_name", ""))
			tbtn.pressed.connect(func():
				if pass_on:
					action_requested.emit("toggle_great_project_access", [pid, false])
				elif fee > 0:
					_arm_confirm({
						"key": akey,
						"action": "toggle_great_project_access",
						"args": [pid, true],
						"text": _t("ui.province.gp.access.confirm_pass", {"perk": perk_nm, "fee": _fmt_int(fee), "holder": holder_nm}),
						"confirm_label": _t("ui.dao_do.confirm"),
						"return_key": akey,
					})
				else:
					action_requested.emit("toggle_great_project_access", [pid, true]))
			_gp_trigger_btns[akey] = tbtn
			trow.add_child(tbtn)
			if locked:
				var lb: PanelContainer = lock_badge({"title": tbtn.text, "summary": _t("gp.refusal.look_only_lock")}, _loc())
				trow.add_child(lb)
				tbtn.set_meta(&"lock_badge", lb)
		# Inline zero-debt auto-pause disclosure (UX R7 — always printed beneath the toggle, never hover-only)
		var ap_note := Label.new()
		ap_note.name = "GpAutoPauseNote_" + pid
		ap_note.text = _t("ui.province.gp.access.auto_pause_note")
		ap_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ap_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ap_note.add_theme_font_size_override(&"font_size", 11 if compact else 12)
		ap_note.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.80))
		bcol.add_child(ap_note)
		if bool(acc.get("auto_paused", false)):
			var ap_reason_k: String = str(acc.get("auto_pause_reason", ""))
			var ap_banner := Label.new()
			ap_banner.name = "GpAutoPauseBanner_" + pid
			ap_banner.text = "[!] " + _t("ui.province.gp.access.auto_pause_banner", {"reason": _gp_resolve(ap_reason_k, ap_reason_k)})
			ap_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ap_banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ap_banner.add_theme_font_size_override(&"font_size", sub_fs)
			ap_banner.add_theme_color_override(&"font_color", Color("#6E4600"))
			ap_banner.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
			bcol.add_child(ap_banner)
