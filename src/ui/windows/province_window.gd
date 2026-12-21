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
	"access": "res://assets/icons/ui/prov_access.png"
}
## Painted 15x15 symbol IDs for the five sticky section jump tabs.
const SECTION_TAB_ICONS := {
	"overview": "win_provinces",
	"places": "win_places",
	"economy": "win_economy",
	"works": "bubble_work",
	"modifiers": "badge_star_dao",
}

## Signals emitted for Great Projects cross-screen navigation, live-map focus, & EU4 slide-out wing resizing.
signal open_abode_monument_requested
signal great_project_camera_jump(place_id: String)
signal great_project_card_focused(place_id: String)
signal preferred_width_changed
signal works_wing_toggled(is_open: bool)
## Emitted in Observer / Sandbox Mode when the player clicks Weave / Qi in the province header strip.
signal intervene_place_requested(place_id: String)

const _ELEMENT_LABELS := {"kim": "Kim", "moc": "Mộc", "thuy": "Thủy", "hoa": "Hỏa", "tho": "Thổ"}
const _NARROW_STACK_WIDTH := 900.0
const _STAT_TILE_MIN_W_COMPACT := 115.0
const _STAT_TILE_MIN_W_WIDE := 140.0
const _STAT_TILE_MIN_W := _STAT_TILE_MIN_W_WIDE
const _UNDISCOVERED_INK := Color("#624D36")
const _UNDISCOVERED_DESC_INK := Color("#5E4B35")
const _UNDISCOVERED_CARD_BG := Color("#DDD0B1")
const _UNDISCOVERED_BADGE_BG := Color("#D6C8A8")
const _UNDISCOVERED_BADGE_FG := Color("#5A4428")
const _INCOMING_TRAVELERS_PAGE_CAP := 10
const _INCOMING_TRAVELERS_EXPANDED_CAP := 30
const _LINK_GILT_HOVER := Color("#5E4316")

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
var _stat_strip_grid: GridContainer = null
var _active_tab_key: String = "overview"
var _texts: Dictionary = {}  # section key -> its RichTextLabel (when built as BBCode)
var _section_boxes: Dictionary = {}  # section key -> its inset VBoxContainer
var _tab_buttons: Dictionary = {}  # section key -> its sticky jump Button
var _gp_card_headings: Dictionary = {}  # place_id -> focusable Great Project card heading Control
var _gp_trigger_btns: Dictionary = {}  # return-focus key -> Control
var _pledge_open_for: String = ""  # place_id whose inline Pledge Stepper is expanded
var _pledge_amounts: Dictionary = {}  # place_id -> int current stepper amount
var _commission_open_for: String = ""  # place_id whose inline Commission Kind Picker is expanded
var _armed: Dictionary = {}  # {key, action, args, text, confirm_label, return_key}
var _last_province_id: int = -999999
var _pending_focus_place_id: String = ""
var _session_ref: GameSession = null
var _observer_mode: bool = false
var _sandbox_mode: bool = false
var _observer_busy: bool = false
var _incoming_travelers_expanded: bool = false
var _incoming_travelers_user_toggled: bool = false
var _incoming_travelers_show_all: bool = false
var _incoming_travelers_list: VBoxContainer = null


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
	_UI.ctl(_eu4_stage, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_EXPAND_FILL})
	_eu4_stage.clip_contents = false
	add_child(_eu4_stage)
	move_child(_eu4_stage, 0)
	_eu4_row.name = "Eu4LayoutRow"
	_UI.ctl(_eu4_row, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_EXPAND_FILL})
	_eu4_row.clip_contents = true
	_eu4_row.add_theme_constant_override("separation", 6)
	_eu4_stage.add_child(_eu4_row)
	_left_col.name = "ProvinceMainColumn"
	_UI.ctl(_left_col, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_EXPAND_FILL})
	_left_col.clip_contents = true
	_left_col.size_flags_stretch_ratio = 1.24
	_left_col.add_theme_constant_override("separation", 6)
	_eu4_row.add_child(_left_col)
	_left_col.add_child(header)
	_left_col.add_child(hdr_sep)
	_left_col.add_child(b_area)
	# Slide-out Buildings & Great Projects Wing (carved rosewood & antique-brass frame with 2 px left brass divider).
	_wing_panel.name = "WorksWing"
	_UI.ctl(_wing_panel, {"vis": false, "sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_EXPAND_FILL})
	_wing_panel.size_flags_stretch_ratio = 1.0
	var wsb := Illustrated.box(Color("#24160F"), Illustrated.BRASS, 2, 6.0, 3)
	wsb.border_width_left = 2
	_wing_panel.add_theme_stylebox_override(&"panel", wsb)
	_eu4_row.add_child(_wing_panel)
	_wing_scroll.name = "WorksWingScroll"
	_wing_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_wing_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_UI.ctl(_wing_scroll, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_EXPAND_FILL})
	_wing_panel.add_child(_wing_scroll)
	_wing_box.name = "WorksWingBody"
	_wing_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wing_box.add_theme_constant_override("separation", 4)
	_wing_scroll.add_child(_wing_box)
	# Unclipped exterior overlay hosting WorksWingToggle outside the right outer border of WindowHost (or self).
	_wing_overlay.name = "WorksWingOverlay"
	_wing_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wing_overlay.clip_contents = false
	_UI.ctl(_wing_overlay, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_EXPAND_FILL})
	_wing_overlay.item_rect_changed.connect(_position_wing_toggle)
	_eu4_stage.add_child(_wing_overlay)
	_wing_toggle.name = "WorksWingToggle"
	_UI.ctl(_wing_toggle, {"toggle": true, "vis": false, "mf": Control.MOUSE_FILTER_STOP})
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
			_sync_stat_strip_columns()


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
	if (
		_bound_frame != null
		and is_instance_valid(_bound_frame)
		and _bound_frame.item_rect_changed.is_connected(_position_wing_toggle)
	):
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
		var target_y: float = (
			frame_rect.position.y + clampf(frame_rect.size.y * 0.40 - tab_sz.y * 0.5, avail_top, avail_bot)
		)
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


## Loads the painted 128x128 building icon for [param kind] via [UiSymbols] / ResourceLoader (with unimported-PNG fallback).
static func building_icon_texture(kind: String) -> Texture2D:
	if kind == "":
		return null
	var sym_tex: Texture2D = UiSymbols.tex("building:" + kind)
	if sym_tex != null:
		return sym_tex
	return _load_art_texture(building_icon_path(kind))


## Resolves the backgroundless 128x128 trade-good icon path for [param good_id], falling back to the
## [param fallback_class] summary icon when [param good_id] is blank.
static func trade_good_icon_path(good_id: String, fallback_class: String = "") -> String:
	if good_id != "":
		return "res://assets/icons/trade_goods/%s.png" % good_id
	if fallback_class != "":
		return "res://assets/icons/trade_goods/class_%s.png" % fallback_class
	return ""


## Loads the backgroundless 128x128 trade-good icon via [UiSymbols] / ResourceLoader (with unimported-PNG fallback),
## trying [param good_id] first and falling back to [code]class_<fallback_class>.png[/code].
static func trade_good_icon_texture(good_id: String, fallback_class: String = "") -> Texture2D:
	if good_id != "":
		var sym_tex: Texture2D = UiSymbols.tex("good:" + good_id)
		if sym_tex != null:
			return sym_tex
		var tex: Texture2D = _load_art_texture("res://assets/icons/trade_goods/%s.png" % good_id)
		if tex != null:
			return tex
	if fallback_class != "":
		var cls_sym: Texture2D = UiSymbols.tex("good:" + fallback_class)
		if cls_sym != null:
			return cls_sym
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
			return 796.0
		return 798.0
	if compact or (viewport_w >= 480.0 and viewport_w < 1500.0):
		return 432.0
	return 428.0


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
	_sync_stat_strip_columns()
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
	_wing_panel.custom_minimum_size = Vector2(316 if compact else 348, 0) if _wing_panel.visible else Vector2.ZERO
	_style_hinge_button(_wing_toggle, compact)
	_wing_toggle.button_pressed = _works_wing_open
	_wing_toggle.text = "<" if _works_wing_open else ">"
	var works_lbl: String = _t("ui.province.works")
	_wing_toggle.accessibility_name = "%s %s" % [works_lbl, _wing_toggle.text]
	TooltipLayer.set_tip(
		_wing_toggle,
		{
			"title": "%s & %s" % [_t("ui.province.buildings"), _t("ui.province.gp.section_title")],
			"summary": _t("ui.province.jump_to", {"p0": works_lbl})
		}
	)
	if _tab_buttons.has("works"):
		var wb: Button = _tab_buttons["works"] as Button
		if is_instance_valid(wb):
			wb.text = works_lbl
	_position_wing_toggle()
	if is_inside_tree():
		_position_wing_toggle.call_deferred()


static func _style_hinge_button(b: Button, is_compact: bool) -> void:
	b.custom_minimum_size = Vector2(28 if is_compact else 30, 84 if is_compact else 104)
	var norm := _UI.sb(Color("#2A1A12"), Illustrated.BRASS, 0, 0, 3.0, 4.0, 3, Color(0.05, 0.03, 0.02, 0.45))
	norm.border_width_top = 2
	norm.border_width_bottom = 2
	norm.border_width_right = 2
	norm.border_width_left = 0
	norm.corner_radius_top_left = 0
	norm.corner_radius_bottom_left = 0
	norm.corner_radius_top_right = 6
	norm.corner_radius_bottom_right = 6
	norm.shadow_offset = Vector2(2, 1)
	var hov := _UI.sb_dup(norm, Color("#3D2619"), Color("#F0CF78"))
	var prs := _UI.sb_dup(norm, Color("#4A2E1C"), Color("#F0CF78"))
	_UI.apply_btn_styles(b, norm, hov, prs, null, true, {}, 0, hov)
	_UI.ctl(b, {"fs": 14 if is_compact else 16, "fc": Illustrated.BRASS})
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


func _is_compact_height() -> bool:
	if is_inside_tree():
		var vp_h: float = get_viewport_rect().size.y
		if vp_h >= 300.0 and vp_h <= 800.0:
			return true
	if size.y >= 200.0 and size.y <= 560.0:
		return true
	return false


func _sync_scroll_and_host_layout() -> void:
	if scroll != null and is_instance_valid(scroll):
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		scroll.custom_minimum_size.y = 0.0
		scroll.queue_sort()
		_UI.sync_scroll_fade(scroll)
	if _left_col != null and is_instance_valid(_left_col):
		_left_col.queue_sort()
	if _eu4_row != null and is_instance_valid(_eu4_row):
		_eu4_row.queue_sort()
	var frame: Control = _exterior_frame_control()
	if frame is WindowHost and frame.has_method(&"_sync_holder_layout"):
		frame.call(&"_sync_holder_layout", self)
	elif get_parent() is Container:
		(get_parent() as Container).queue_sort()


func _rebuild_in_place() -> void:
	var y: int = scroll.scroll_vertical
	var wy: int = _wing_scroll.scroll_vertical
	super.show_view(view, "", locked)
	_sync_scroll_and_host_layout()
	scroll.set_deferred("scroll_vertical", y)
	_wing_scroll.set_deferred("scroll_vertical", wy)


## Clears cross-session Works wing widgets, inline pickers, pledge/commission/armed state on Load / New Game.
func reset_session() -> void:
	_UI.clear(_wing_box)
	_works_wing_open = false
	_UI.ctl(_wing_panel, {"vis": false, "min": Vector2.ZERO})
	_UI.ctl(_wing_toggle, {"pressed": false, "vis": false})
	_wing_scroll.scroll_vertical = 0
	_gp_active_index = 0
	_selected_building_key = ""
	_build_picker_open = false
	_picture = null
	_stat_strip_grid = null
	_active_tab_key = "overview"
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
	_session_ref = null
	_observer_mode = false
	_sandbox_mode = false
	_observer_busy = false
	_incoming_travelers_expanded = false
	_incoming_travelers_user_toggled = false
	_incoming_travelers_show_all = false
	_incoming_travelers_list = null
	super.reset_session()


## Binds a read-only [GameSession] reference for Observer / Sandbox mode detection (ADR-0006).
func bind_session_context(s: GameSession) -> void:
	_session_ref = s
	if s != null:
		_observer_mode = s.is_observer_mode()
		_sandbox_mode = s.is_sandbox_mode()
	else:
		_observer_mode = false
		_sandbox_mode = false


## Explicitly sets Observer / Sandbox presentation flags when no [GameSession] is bound directly.
func set_observer_context(is_observer: bool, is_sandbox: bool = false) -> void:
	var changed: bool = (_observer_mode != is_observer) or (_sandbox_mode != is_sandbox)
	_observer_mode = is_observer
	_sandbox_mode = is_sandbox
	if changed and not view.is_empty():
		_rebuild_in_place()


## Locks or unlocks Observer / God-Mode contextual province controls while a background season tick
## is resolving (`TurnController.resolving == true`), matching the zero-queue safety contract.
func set_observer_busy(busy: bool) -> void:
	_observer_busy = busy
	_apply_observer_busy_state()


## Renders the province panel from [param v], resetting Great Project pledge state when the province changes.
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	if v.has("observer_mode"):
		_observer_mode = bool(v.get("observer_mode", _observer_mode))
	if v.has("sandbox_mode"):
		_sandbox_mode = bool(v.get("sandbox_mode", _sandbox_mode))
	var pid_num: int = int(v.get("id", -1))
	if pid_num != _last_province_id:
		_last_province_id = pid_num
		_active_tab_key = "overview"
		_gp_active_index = 0
		_pledge_open_for = ""
		_commission_open_for = ""
		_selected_building_key = ""
		_build_picker_open = false
		_armed = {}
		_pledge_amounts.clear()
		_incoming_travelers_expanded = false
		_incoming_travelers_user_toggled = false
		_incoming_travelers_show_all = false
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
		_sync_scroll_and_host_layout()
		scroll.scroll_vertical = y
	else:
		super.refresh_locale()
		_sync_wing_chrome()


static func _section_label(key: String, loc: Loc) -> String:
	if loc == null:
		return key.capitalize()
	match key:
		"overview":
			return loc.t("ui.province.section.overview")
		"places":
			return loc.t("ui.province.section.places")
		"economy":
			return loc.t("ui.province.section.economy")
		"works":
			return loc.t("ui.province.works")
		"modifiers":
			return loc.t("ui.province.section.modifiers")
	return key.capitalize()


static func _kind_label(kind_key: String, loc: Loc, fallback_key: String = "") -> String:
	if loc == null:
		return fallback_key if fallback_key != "" else kind_key.capitalize()
	match kind_key:
		"great_seat":
			return loc.t("ui.province.kind.great_seat")
		"minor_seat":
			return loc.t("ui.province.kind.minor_seat")
		"city":
			return loc.t("ui.province.kind.city")
		"town":
			return loc.t("ui.province.kind.town")
		"sect_hall":
			return loc.t("ui.province.kind.sect_hall")
		"market":
			return loc.t("ui.province.kind.market")
		"village":
			return loc.t("ui.province.kind.village")
		"mine":
			return loc.t("ui.province.kind.mine")
		"ruin":
			return loc.t("ui.province.kind.ruin")
		"peak":
			return loc.t("ui.province.kind.peak")
		"spirit_vein":
			return loc.t("ui.province.kind.spirit_vein")
		"hot_spring":
			return loc.t("ui.province.kind.hot_spring")
		"lake":
			return loc.t("ui.province.kind.lake")
		"forest":
			return loc.t("ui.province.kind.forest")
		"beast_lair":
			return loc.t("ui.province.kind.beast_lair")
		"gorge":
			return loc.t("ui.province.kind.gorge")
		"volcano":
			return loc.t("ui.province.kind.volcano")
		"lava_vent":
			return loc.t("ui.province.kind.lava_vent")
		"lightning_wood":
			return loc.t("ui.province.kind.lightning_wood")
		"island":
			return loc.t("ui.province.kind.island")
	if fallback_key != "":
		return loc.t(fallback_key)
	return kind_key.capitalize()


static func _state_label(state_key: String, loc: Loc) -> String:
	if loc == null:
		return state_key.capitalize()
	match state_key:
		"normal":
			return loc.t("ui.province.state.normal")
		"under_connected":
			return loc.t("ui.province.state.under_connected")
		"struck":
			return loc.t("ui.province.state.struck")
		"war_touched":
			return loc.t("ui.province.state.war_touched")
	return HudReadouts.t_dyn(state_key, loc)


static func _good_kind_label(kind_key: String, loc: Loc) -> String:
	if loc == null:
		return kind_key.capitalize()
	match kind_key:
		"herb":
			return loc.t("ui.province.good_kind.herb")
		"ore":
			return loc.t("ui.province.good_kind.ore")
		"beast":
			return loc.t("ui.province.good_kind.beast")
		"special":
			return loc.t("ui.province.good_kind.special")
	return HudReadouts.t_dyn(kind_key, loc)


func _gp_work_label(wp: String) -> String:
	match wp:
		"building":
			return _t("gp.work.building")
		"funding":
			return _t("gp.work.funding")
		"idle":
			return _t("gp.work.idle")
		"refinement":
			return _t("gp.work.refinement")
		"repair":
			return _t("gp.work.repair")
		"stage":
			return _t("gp.work.stage")
	return _t_dyn(wp)


func _gp_maintenance_label(m: String) -> String:
	match m:
		"permanent":
			return _t("gp.maintenance.permanent")
		"upkept":
			return _t("gp.maintenance.upkept")
	return _t_dyn(m)


## Window kind identifier for WindowHost routing (`"provinces"`).
func kind() -> String:
	return "provinces"


## Localized title for the province panel (or fallback unnamed-land label).
func window_title(v: Dictionary) -> String:
	var name: String = str(v.get("name", ""))
	return name if name != "" else _t("ui.province.unnamed_land")


## Hides the unused bottom separator and empty action bar on compact-height viewports to reclaim vertical scroll space.
func hide_empty_bar() -> bool:
	return _is_compact_height()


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
		if (
			skip_first_heading
			and c is Label
			and (c as Label).theme_type_variation == &"RowLabel"
			and out.is_empty()
			and c.get_index() == 0
		):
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
	_active_tab_key = key
	if key == "works" and not _is_stacked_wing():
		set_works_wing_open(true)
	for k in _tab_buttons:
		var b: Button = _tab_buttons[k]
		if is_instance_valid(b):
			var is_sel: bool = str(k) == key
			b.button_pressed = is_sel
			_style_tab_button(b, compact or _is_compact_height(), is_sel)
			b.accessibility_name = (
				(_t("ui.province.jump_to", {"p0": b.text})) + ((", " + _t("ui.dao_do.selected")) if is_sel else "")
			)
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
	_stat_strip_grid = null
	_incoming_travelers_list = null
	_UI.clear(_wing_box)
	var v: Dictionary = view
	var compact_h: bool = _is_compact_height()
	add_theme_constant_override("separation", 2 if compact_h else 6)
	_left_col.add_theme_constant_override("separation", 2 if compact_h else 6)
	header.add_theme_constant_override("separation", 2 if compact_h else 6)
	body.add_theme_constant_override("separation", 4 if compact_h else 6)
	if v.is_empty() or bool(v.get("gone", false)):
		_wing_panel.visible = false
		_wing_toggle.visible = false
		var unavail_lbl: Label = _UI.wlbl(body, _t("ui.province.record_unavailable"), 0, null, &"", "ProvinceUnavailable")
		_UI.apply_surface_ink(unavail_lbl, &"paper")
		return
	_build_banner(v)
	header.add_child(_stat_strip(v))
	header.add_child(_build_section_tabs())
	var g: VBoxContainer = Illustrated.ground(body, 4 if compact else 8)
	if compact and g.get_parent() is PanelContainer:
		(g.get_parent() as PanelContainer).add_theme_stylebox_override(
			"panel", Illustrated.box(Illustrated.GROUND, Illustrated.BRASS_DIM, 1, 4.0, 3)
		)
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
	var kind_s: String = (
		_t("ui.province.wilderness")
		if str(v.get("kind", "")) == "wilderness"
		else _kind_label(str(v.get("seat_kind", "")), _loc(), "ui.province.kind.settlement")
	)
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
	var compact_h: bool = _is_compact_height()
	var group := _UI.vbox(header, 0, "ProvinceBannerGroup", true)
	var plate := _UI.panel(null, null, "BannerPlate", true)
	var psb := _UI.sb(Color("#261710"), Illustrated.BRASS, 0, 0, 6.0 if compact_h else 10.0, 2.0 if compact_h else 5.0)
	psb.border_width_top = 2
	psb.border_width_left = 2
	psb.border_width_right = 2
	psb.border_width_bottom = 2 if compact_h else 1
	psb.corner_radius_top_left = 3
	psb.corner_radius_top_right = 3
	psb.corner_radius_bottom_left = 3 if compact_h else 0
	psb.corner_radius_bottom_right = 3 if compact_h else 0
	plate.add_theme_stylebox_override("panel", psb)
	var plate_row := _UI.hbox(plate, 6 if compact_h else 8, "BannerPlateRow", true)
	var pc := _UI.vbox(plate_row, 0 if compact_h else 1, "BannerPlateText", true)
	if han != "" or gloss != "":
		_UI.wlbl(
			pc,
			han + ("  ·  " + gloss if gloss != "" else ""),
			12 if compact_h else 15,
			Color("#F6EAD0"),
			&"WoodLabel",
			"BannerHan",
			true
		)
	var sub := _UI.lbl(
		null, sub_text, 11 if compact_h else 13, Color(Illustrated.BONE, 0.88), false, &"WoodLabel", "BannerSub"
	)
	if compact_h:
		sub.add_theme_constant_override("line_spacing", -1)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_child(sub)
	if _is_observer_or_sandbox(v):
		var active_pid: String = _resolve_active_place_id(v)
		if active_pid != "":
			var wq_lbl: String = _t_or("ui.god.btn_weave_qi", "Weave / Qi", "Dệt Mệnh / Linh Khí")
			var wq_tip: Dictionary = {
				"title": wq_lbl,
				"summary": _t_or(
					"ui.god.btn_weave_qi_tip",
					"Open the Thiên Đạo drawer targeted to this place's fate and Spirit Qi.",
					"Mở ngăn kéo Thiên Đạo hướng tới vận mệnh và linh khí của địa danh này."
				),
			}
			var wq_btn := _UI.btn(
				plate_row,
				wq_lbl,
				func() -> void:
					if _observer_busy:
						return
					intervene_place_requested.emit(active_pid),
				"ObserverWeaveQiBtn",
				&"",
				Vector2(0.0, 26.0 if compact else 28.0),
				wq_tip,
				false,
				12 if compact else 13
			)
			wq_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var wq_ic: String = "seal_thien_dao" if UiSymbols.tex("seal_thien_dao") != null else "badge_star_dao"
			_set_btn_icon(wq_btn, wq_ic, 14 if compact else 15, 4)
			_UI.style_wood_btn(wq_btn, false)
			wq_btn.set_meta(&"_obs_base_tip", wq_tip)
			wq_btn.accessibility_name = wq_lbl
			_apply_observer_busy_state()
	group.add_child(plate)
	var h: float = 88.0 if compact_h else (155.0 if compact else 210.0)
	_picture = Illustrated.framed(tex, Vector2(0, h), _t("ui.illus.no_painting_yet"), false, _loc(), true)
	_picture.name = "Banner"
	_picture.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var fsb := _UI.sb(Color("#1A110B"), Illustrated.BRASS, 0, 0, 2.0)
	fsb.border_width_top = 2 if compact_h else 1
	fsb.border_width_left = 2
	fsb.border_width_right = 2
	fsb.border_width_bottom = 2
	fsb.corner_radius_top_left = 3 if compact_h else 0
	fsb.corner_radius_top_right = 3 if compact_h else 0
	fsb.corner_radius_bottom_left = 3
	fsb.corner_radius_bottom_right = 3
	_picture.add_theme_stylebox_override("panel", fsb)
	if compact_h:
		# On compact-height viewports (<= 800 px), place the unobstructed hero painting at the top of the
		# scrolling body so switching to Places / scrolling to Incoming Travelers reclaims the full 92 px height.
		body.add_child(_picture)
	else:
		group.add_child(_picture)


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
	for pk in params:
		out = out.replace("{%s}" % str(pk), str(params[pk]))
	return out


func _is_observer_or_sandbox(v: Dictionary = view) -> bool:
	if _observer_mode or _sandbox_mode:
		return true
	if bool(v.get("observer_mode", false)) or bool(v.get("sandbox_mode", false)):
		return true
	if _session_ref != null and (_session_ref.is_observer_mode() or _session_ref.is_sandbox_mode()):
		return true
	return false


func _resolve_active_place_id(v: Dictionary) -> String:
	for k in ["active_place_id", "place_id", "seat_place_id"]:
		var direct: String = str(v.get(k, "")).strip_edges()
		if direct != "":
			return direct
	var ids: Dictionary = v.get("place_ids", {}) if v.get("place_ids") is Dictionary else {}
	if v.has("seat_place") and v.get("seat_place") != null:
		var seat_cid: String = str(int(v.get("seat_place", -1)))
		var seat_pid: String = str(ids.get(seat_cid, "")).strip_edges()
		if seat_pid != "":
			return seat_pid
	for raw_p in Array(v.get("places", [])):
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		var pid_s: String = str(p.get("place_id", "")).strip_edges()
		if pid_s != "":
			return pid_s
		if p.has("id"):
			var mapped: String = str(ids.get(str(int(p.get("id", -1))), "")).strip_edges()
			if mapped != "":
				return mapped
	for k in ids:
		var mapped_any: String = str(ids[k]).strip_edges()
		if mapped_any != "":
			return mapped_any
	if v.has("id"):
		return "prov:" + str(int(v.get("id", 0)))
	return ""


func _finishing_season_tip() -> String:
	var l: Loc = _loc()
	if l != null:
		if l.has_key("ui.observer.finishing_season"):
			return l.t("ui.observer.finishing_season")
		if l.has_key("ui.observer.busy_finishing_season"):
			return l.t("ui.observer.busy_finishing_season")
	return _t_or("ui.observer.finishing_season", "Finishing current season…", "Đang hoàn tất mùa hiện tại…")


func _apply_observer_busy_state() -> void:
	var btn: Button = find_child("ObserverWeaveQiBtn", true, false) as Button
	if btn == null or not is_instance_valid(btn):
		return
	if _observer_busy:
		btn.disabled = true
		TooltipLayer.set_tip(btn, _finishing_season_tip())
	else:
		btn.disabled = false
		var base_tip: Variant = btn.get_meta(&"_obs_base_tip", null)
		if base_tip != null:
			TooltipLayer.set_tip(btn, base_tip)


static func _set_btn_icon(b: Button, sym_id: String, px: int = 15, sep: int = 4) -> void:
	if b == null or sym_id == "":
		return
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t == null:
		return
	b.icon = t
	b.add_theme_constant_override(&"icon_max_width", px)
	b.add_theme_constant_override(&"h_separation", sep)


static func _add_sym_icon(parent: Control, sym_id: String, px: int = 15, node_name: String = "") -> TextureRect:
	if sym_id == "":
		return null
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t == null:
		return null
	var tr: TextureRect = _UI.tex_rect(
		parent, t, Vector2(px, px), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, node_name
	)
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


static func _add_corner_flourishes(host: Control) -> void:
	var c_tex: Texture2D = UiSymbols.ornament_tex("corner_flourish_brass", true)
	if c_tex == null:
		return
	var corners := Control.new()
	corners.name = "CornerFlourishes"
	corners.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	corners.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for spec in [
		["CornerTL", 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 20.0, 20.0, false, false],
		["CornerTR", 1.0, 0.0, 1.0, 0.0, -20.0, 0.0, 0.0, 20.0, true, false],
		["CornerBL", 0.0, 1.0, 0.0, 1.0, 0.0, -20.0, 20.0, 0.0, false, true],
		["CornerBR", 1.0, 1.0, 1.0, 1.0, -20.0, -20.0, 0.0, 0.0, true, true],
	]:
		var c := TextureRect.new()
		c.name = str(spec[0])
		c.texture = c_tex
		c.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		c.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		c.anchor_left = float(spec[1])
		c.anchor_top = float(spec[2])
		c.anchor_right = float(spec[3])
		c.anchor_bottom = float(spec[4])
		c.offset_left = float(spec[5])
		c.offset_top = float(spec[6])
		c.offset_right = float(spec[7])
		c.offset_bottom = float(spec[8])
		c.flip_h = bool(spec[9])
		c.flip_v = bool(spec[10])
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		corners.add_child(c)
	host.add_child(corners)


static func _decorate_gp_line(raw: String, fs: int, fallback_sym: String = "", add_time_eta: bool = false) -> String:
	var bb: String = UiSymbols.auto_decorate_line(raw, fs, true, false)
	var px: int = UiSymbols.icon_px(fs)
	if fallback_sym != "" and not bb.contains("[img "):
		var ic: String = UiSymbols.bb(fallback_sym, px)
		if ic != "":
			bb = "%s %s" % [ic, bb]
	if add_time_eta and not bb.contains("sym_time.png"):
		var t_ic: String = UiSymbols.bb("sym_time", px)
		if t_ic != "":
			var eta_pos: int = bb.find("(~")
			if eta_pos >= 0:
				bb = bb.substr(0, eta_pos + 1) + t_ic + " " + bb.substr(eta_pos + 1)
			else:
				var slash_s: int = bb.to_lower().find("/season")
				if slash_s >= 0:
					bb = bb.substr(0, slash_s + 1) + t_ic + " " + bb.substr(slash_s + 1)
				else:
					var slash_m: int = bb.to_lower().find("/mùa")
					if slash_m >= 0:
						bb = bb.substr(0, slash_m + 1) + t_ic + " " + bb.substr(slash_m + 1)
	return bb


static func _decorate_bbcode_lines(raw_lines: Array, key: String, fs: int) -> String:
	var px: int = UiSymbols.icon_px(fs)
	var lt_ic: String = UiSymbols.bb("lt", px)
	var acc_ic: String = UiSymbols.bb("prov_access", px)
	var land_ic: String = UiSymbols.bb("win_places", px)
	var out: PackedStringArray = PackedStringArray()
	for raw in raw_lines:
		var ln: String = str(raw)
		var low: String = ln.to_lower()
		if key == "overview" and ln.begins_with("[b]") and land_ic != "":
			out.append("%s %s" % [land_ic, ln])
		elif (
			(low.contains("infrastructure") or low.contains("hạ tầng") or low.contains("market access") or low.contains("tiếp cận"))
			and acc_ic != ""
		):
			out.append("%s %s" % [acc_ic, ln])
		elif (low.contains("linh thạch") or low.contains(" lt") or low.contains("spirit stone")) and lt_ic != "":
			out.append("%s %s" % [lt_ic, ln])
		else:
			out.append(ln)
	return "\n".join(out)


static func _art_socket(
	parent: Control,
	tex: Texture2D,
	icon_px: Vector2,
	icon_name: String = "",
	cover: bool = false,
	border_col: Color = Illustrated.BRASS_DIM,
	tint: Color = Color.WHITE
) -> PanelContainer:
	var sock := PanelContainer.new()
	sock.name = (icon_name + "Socket") if icon_name != "" else "ArtSocket"
	sock.add_theme_stylebox_override(&"panel", Illustrated.recess(Color("#22150E"), border_col, 1, 2.0, 3))
	sock.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	sock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tr: TextureRect = _UI.tex_rect(
		sock,
		tex,
		icon_px,
		TextureRect.STRETCH_KEEP_ASPECT_COVERED if cover else TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
		icon_name
	)
	tr.clip_contents = cover
	tr.modulate = tint
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if parent != null:
		parent.add_child(sock)
	return sock


func _build_section_tabs() -> HBoxContainer:
	var active_k: String = _active_tab_key if _active_tab_key in SECTIONS else "overview"
	var tab_specs: Array = []
	for key in SECTIONS:
		var lbl_s: String = _section_label(key, _loc())
		var is_act: bool = key == active_k
		tab_specs.append(
			{
				"id": key,
				"label": lbl_s,
				"name": "Tab_" + key,
				"icon_id": str(SECTION_TAB_ICONS.get(key, "")),
				"a11y": _t("ui.province.jump_to", {"p0": lbl_s}) + ((", " + _t("ui.dao_do.selected")) if is_act else ""),
			}
		)
	var compact_h: bool = _is_compact_height()
	var tmp_strip: Control = _UI.tab_strip(null, tab_specs, active_k, jump_to, compact or compact_h)
	var btn_map: Dictionary = Dictionary(tmp_strip.get_meta(&"tab_buttons", {}))
	var row := _UI.hbox(null, 2 if (compact or compact_h) else 3, "SectionTabs", true)
	for key in SECTIONS:
		var b: Button = btn_map.get(key, null) as Button
		if b == null:
			continue
		tmp_strip.remove_child(b)
		var is_act: bool = key == active_k
		_UI.ctl(
			b,
			{
				"toggle": true,
				"pressed": is_act,
				"sfh": Control.SIZE_EXPAND_FILL,
				"fs": 11 if (compact or compact_h) else 13,
				"min": Vector2(0.0, 24.0 if compact_h else (26.0 if compact else 30.0)),
			}
		)
		b.clip_text = false
		b.add_theme_constant_override(&"icon_max_width", 12 if (compact or compact_h) else 14)
		b.add_theme_constant_override(&"h_separation", 2 if (compact or compact_h) else 4)
		_style_tab_button(b, compact or compact_h, is_act)
		row.add_child(b)
		_tab_buttons[key] = b
	tmp_strip.free()
	return row


## Styles a section jump tab through [method WindowUiHelpers.style_active_tab] (R-3 SSOT) while keeping compact
## horizontal density and the 2 px antique-brass pressed-state contract for active tabs.
static func _style_tab_button(b: Button, is_compact: bool = false, is_active: bool = false) -> void:
	_UI.style_active_tab(b, is_active, is_compact)
	var pad_x: float = 3.0 if is_compact else 6.0
	var pad_y: float = 2.0 if is_compact else 4.0
	for sb_name in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		var sb: StyleBox = b.get_theme_stylebox(sb_name)
		if sb is StyleBoxFlat:
			var flat: StyleBoxFlat = sb as StyleBoxFlat
			flat.content_margin_left = pad_x
			flat.content_margin_right = pad_x
			flat.content_margin_top = pad_y
			flat.content_margin_bottom = pad_y
	for rail_name in ["ActiveTabTopGilt", "ActiveTabUnderline"]:
		var old_rail: Node = b.find_child(rail_name, false, false)
		if old_rail != null:
			b.remove_child(old_rail)
			old_rail.free()
	if is_active:
		var act_prs := _UI.sb(
			Color("#422819"),
			Illustrated.BRASS,
			2,
			3,
			pad_x,
			pad_y,
			1,
			Color(0.06, 0.03, 0.01, 0.35)
		)
		b.add_theme_stylebox_override(&"pressed", act_prs)
		b.add_theme_color_override(&"font_pressed_color", Color("#FFF4D8"))
		b.add_theme_color_override(&"font_hover_pressed_color", Color("#FFF9E8"))
		for rail_spec in [
			["ActiveTabTopGilt", Control.PRESET_TOP_WIDE, 0.0, 2.0],
			["ActiveTabUnderline", Control.PRESET_BOTTOM_WIDE, -2.0, 0.0],
		]:
			var rail := ColorRect.new()
			rail.name = str(rail_spec[0])
			rail.color = Color("#E8C166")
			rail.set_anchors_preset(rail_spec[1] as Control.LayoutPreset)
			rail.offset_top = float(rail_spec[2])
			rail.offset_bottom = float(rail_spec[3])
			rail.offset_left = 2.0
			rail.offset_right = -2.0
			rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(rail)


func _build_bbcode_section(v: Dictionary, key: String, box: VBoxContainer) -> void:
	var fs: int = 14 if compact else 15
	var decorated: String = _decorate_bbcode_lines(section_lines(v, key, _loc()), key, fs)
	var t := _UI.rtl(box, decorated, Illustrated.INK, fs, "", true)
	t.add_theme_font_size_override("bold_font_size", fs)
	t.meta_clicked.connect(_on_link)
	_texts[key] = t


func _build_places(v: Dictionary, box: VBoxContainer) -> void:
	var places: Array = Array(v.get("places", []))
	if places.is_empty():
		_UI.wlbl(
			box,
			_t("ui.province.no_named_places_recorded_in_this_province"),
			13 if compact else 14,
			Color(Illustrated.INK, 0.78),
			&"",
			"",
			true
		)
	else:
		var ids: Dictionary = v.get("place_ids", {})
		for pi in places.size():
			var p: Dictionary = places[pi] if places[pi] is Dictionary else {}
			var is_known: bool = p.has("id") and ids.has(str(int(p.id)))
			var pkey: String = str(int(p.id)) if p.has("id") else str(p.get("slot", str(pi)))
			var card := PanelContainer.new()
			card.name = "PlaceCard_" + pkey
			var csb := Illustrated.recess(
				Illustrated.PAPER_TILE if is_known else _UNDISCOVERED_CARD_BG,
				Color(Illustrated.BRASS_DIM, 0.65) if is_known else Color(Illustrated.SEPIA, 0.50),
				1,
				5.0 if compact else 6.0,
				2
			)
			if compact:
				csb.content_margin_top = 4.0
				csb.content_margin_bottom = 4.0
			_UI.ctl(card, {"sb": csb, "sfh": Control.SIZE_EXPAND_FILL})
			box.add_child(card)
			var card_row := _UI.hbox(card, 6 if compact else 8, "", true)
			var place_tex: Texture2D = PortraitPicker.place_painting(int(p.id)) if p.has("id") else null
			var has_vista: bool = place_tex != null
			if place_tex == null:
				place_tex = UiSymbols.tex("place_kind:" + str(p.get("kind", "")))
			if place_tex != null:
				var thumb_sz: Vector2 = (
					(Vector2(42, 32) if compact else Vector2(48, 36))
					if has_vista
					else (Vector2(26, 26) if compact else Vector2(30, 30))
				)
				var thumb_tint: Color = Color.WHITE if is_known else Color(0.78, 0.72, 0.64, 0.85)
				var thumb_border: Color = Illustrated.BRASS if is_known else Illustrated.SEPIA
				var thumb_sock := _art_socket(
					card_row, place_tex, thumb_sz, "PlaceThumb_" + pkey, has_vista, thumb_border, thumb_tint
				)
				thumb_sock.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			var col := _UI.vbox(card_row, 2 if compact else 3, "", true)
			var head := _UI.hbox(col, 4 if compact else 6)
			var title_flow := _UI.hflow(head if is_known else col, 4 if compact else 6, 2)
			title_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var nm: String = str(p.get("name", ""))
			if nm == "":
				nm = _t("ui.province.unnamed")
			var han: String = str(p.get("name_han", ""))
			var kind_s: String = _kind_label(str(p.get("kind", "")), _loc())
			var title_s: String = nm + ((" (" + han + ")") if han != "" else "")
			if is_known:
				var cid_s: String = str(int(p.id))
				var lb := _UI.link(null, title_s, Callable(), "PlaceLink_" + cid_s)
				LinkStyle.apply(lb, "person", "neutral", "paper")
				for cname in [&"font_color", &"font_focus_color", &"font_pressed_color"]:
					lb.add_theme_color_override(cname, Illustrated.CINNABAR)
				for cname in [&"font_hover_color", &"font_hover_pressed_color"]:
					lb.add_theme_color_override(cname, Illustrated.INK)
				_UI.ctl(lb, {"fs": 14 if compact else 15, "sfv": Control.SIZE_SHRINK_CENTER})
				lb.underline = LinkButton.UNDERLINE_MODE_ALWAYS
				var gloss_s: String = str(p.get("gloss", "")).strip_edges()
				TooltipLayer.set_tip(
					lb,
					{
						"title": title_s,
						"fact": kind_s,
						"summary": gloss_s if gloss_s != "" else _t("ui.places.details_enter")
					}
				)
				lb.pressed.connect(_on_link.bind(cid_s))
				title_flow.add_child(lb)
			else:
				var nl := _UI.wlbl(
					head, title_s, 14 if compact else 15, _UNDISCOVERED_INK, &"", "PlaceName_" + pkey, true
				)
				nl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var kind_col: Color = Color(Illustrated.INK, 0.78) if is_known else _UNDISCOVERED_INK
			var kl := _UI.lbl(title_flow, "— " + kind_s, 12 if compact else 13, kind_col, false, &"RowLabel")
			kl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			if not is_known:
				var undisc_lbl: String = _t("ui.province.undiscovered")
				var undisc_b := _badge(
					undisc_lbl, _UNDISCOVERED_BADGE_BG, _UNDISCOVERED_BADGE_FG, compact, Illustrated.SEPIA
				)
				undisc_b.name = "UndiscoveredBadge_" + pkey
				undisc_b.mouse_filter = Control.MOUSE_FILTER_IGNORE
				title_flow.add_child(undisc_b)
				card.mouse_filter = Control.MOUSE_FILTER_PASS
				card.focus_mode = Control.FOCUS_ALL
				card.accessibility_name = "%s — %s (%s)" % [title_s, kind_s, undisc_lbl]
				TooltipLayer.set_tip(
					card,
					{
						"title": title_s,
						"fact": "%s · %s" % [kind_s, undisc_lbl],
						"summary": _t("ui.province.undiscovered_tip")
					}
				)
			if bool(p.get("new", false)):
				var new_b := _badge(_t("ui.province.new"), Illustrated.CINNABAR, Illustrated.BONE, compact)
				new_b.size_flags_horizontal = Control.SIZE_SHRINK_END
				head.add_child(new_b)
			var desc_bb: String = _place_desc_bbcode(p)
			if desc_bb != "":
				var desc_col: Color = Color(Illustrated.INK, 0.92) if is_known else _UNDISCOVERED_DESC_INK
				var dt := _UI.rtl(col, desc_bb, desc_col, 13 if compact else 14, "", true)
				dt.add_theme_font_size_override("italics_font_size", 13 if compact else 14)
				if not is_known:
					dt.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var pid_resolved: String = str(p.get("place_id", ""))
			if pid_resolved == "" and p.has("id"):
				pid_resolved = str(ids.get(str(int(p.id)), ""))
			if pid_resolved != "":
				_build_place_perk_banner(v, pid_resolved, col)
	_build_incoming_travelers_section(v, box)


static func _append_incoming_rows(raw: Variant, seen: Dictionary, out: Array) -> void:
	var list: Array = []
	if raw is Array:
		list = raw as Array
	elif raw is Dictionary:
		var d: Dictionary = raw as Dictionary
		if d.get("travelers", null) is Array:
			list = d["travelers"] as Array
		else:
			for sub_v in d.values():
				_append_incoming_rows(sub_v, seen, out)
			return
	else:
		return
	for item in list:
		if not (item is Dictionary):
			continue
		var row: Dictionary = item as Dictionary
		var pid: String = str(row.get("pid", "")).strip_edges()
		var key: String = pid if pid != "" else ("%s|%s" % [str(row.get("name", "")), str(row.get("origin_id", ""))])
		if key == "" or seen.has(key):
			continue
		seen[key] = true
		out.append(row)


static func _collect_incoming_travelers(v: Dictionary) -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	_append_incoming_rows(v.get("incoming_travelers", null), seen, out)
	for raw_p in Array(v.get("places", [])):
		if raw_p is Dictionary:
			_append_incoming_rows((raw_p as Dictionary).get("incoming_travelers", null), seen, out)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var wa: int = 1 if bool(a.get("watched", false)) else 0
		var wb: int = 1 if bool(b.get("watched", false)) else 0
		if wa != wb:
			return wa > wb
		var aa: int = 1 if bool(a.get("is_arc_lead", false)) else 0
		var ab: int = 1 if bool(b.get("is_arc_lead", false)) else 0
		if aa != ab:
			return aa > ab
		var ela: int = 1 if bool(a.get("is_elite", false)) else 0
		var elb: int = 1 if bool(b.get("is_elite", false)) else 0
		if ela != elb:
			return ela > elb
		var ra: int = int(a.get("realm_index", 0))
		var rb: int = int(b.get("realm_index", 0))
		if ra != rb:
			return ra > rb
		var ea: int = int(a.get("eta_seasons", 999))
		var eb: int = int(b.get("eta_seasons", 999))
		if ea != eb:
			return ea < eb
		return str(a.get("pid", "")) < str(b.get("pid", ""))
	)
	return out


static func _draw_fold_chevron(btn: Button) -> void:
	if btn == null or not is_instance_valid(btn):
		return
	var sz: Vector2 = btn.size
	if sz.x < 24.0 or sz.y < 12.0:
		return
	var cx: float = sz.x - 13.0
	var cy: float = sz.y * 0.5
	var pts: PackedVector2Array
	if btn.button_pressed:
		pts = PackedVector2Array([
			Vector2(cx - 4.0, cy - 2.0),
			Vector2(cx, cy + 2.5),
			Vector2(cx + 4.0, cy - 2.0),
		])
	else:
		pts = PackedVector2Array([
			Vector2(cx - 2.0, cy - 4.0),
			Vector2(cx + 2.5, cy),
			Vector2(cx - 2.0, cy + 4.0),
		])
	btn.draw_polyline(pts, Illustrated.INK, 1.8, true)


func _build_incoming_travelers_section(v: Dictionary, box: VBoxContainer) -> void:
	var is_obs: bool = _observer_mode or bool(v.get("observer_mode", false))
	var rows: Array = _collect_incoming_travelers(v)
	var count: int = rows.size()
	if not is_obs and count <= 0:
		return
	if not _incoming_travelers_user_toggled:
		_incoming_travelers_expanded = count > 0

	var compact_h: bool = _is_compact_height()
	var card := PanelContainer.new()
	card.name = "IncomingTravelersCard"
	var card_sb := Illustrated.recess(
		Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.72), 1, 4.0 if compact_h else (5.0 if compact else 6.0), 3
	)
	_UI.ctl(card, {"sb": card_sb, "sfh": Control.SIZE_EXPAND_FILL})
	box.add_child(card)

	var list_sep: int = 3 if compact_h else 4
	var card_col := _UI.vbox(card, list_sep, "IncomingTravelersCol", true)
	var title_txt: String = _t("ui.province.incoming_travelers_title", {"n": count})
	var hdr_btn := Button.new()
	hdr_btn.name = "IncomingTravelersToggleBtn"
	hdr_btn.toggle_mode = true
	hdr_btn.set_pressed_no_signal(_incoming_travelers_expanded)
	hdr_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	hdr_btn.text = title_txt
	hdr_btn.accessibility_name = title_txt
	hdr_btn.custom_minimum_size = Vector2(0, 32)
	hdr_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hdr_ic: String = "badge_cat_travel" if UiSymbols.tex("badge_cat_travel") != null else "win_places"
	_set_btn_icon(hdr_btn, hdr_ic, 15 if compact else 16, 6)
	var hdr_norm := Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.55), 1, 4.0, 2)
	hdr_norm.content_margin_left = 8.0
	hdr_norm.content_margin_right = 24.0
	var hdr_hov := _UI.sb_dup(hdr_norm, Color("#EDE1C3"), Illustrated.GILT)
	var hdr_prs := _UI.sb_dup(hdr_norm, Color("#E3D3AE"), Illustrated.INK)
	_UI.apply_btn_styles(
		hdr_btn,
		hdr_norm,
		hdr_hov,
		hdr_prs,
		null,
		false,
		{
			"c": Illustrated.INK,
			"h": Illustrated.INK,
			"p": Illustrated.INK,
			"hp": Illustrated.INK,
		}
	)
	hdr_btn.add_theme_font_size_override(&"font_size", 13 if compact else 14)
	hdr_btn.draw.connect(_draw_fold_chevron.bind(hdr_btn))
	TooltipLayer.set_tip(hdr_btn, title_txt)
	hdr_btn.pressed.connect(
		func():
			if not is_instance_valid(hdr_btn) or not is_instance_valid(card_col):
				return
			_incoming_travelers_user_toggled = true
			_incoming_travelers_expanded = not _incoming_travelers_expanded
			hdr_btn.set_pressed_no_signal(_incoming_travelers_expanded)
			hdr_btn.text = title_txt
			hdr_btn.accessibility_name = title_txt
			hdr_btn.queue_redraw()
			if _incoming_travelers_expanded:
				if _incoming_travelers_list == null or not is_instance_valid(_incoming_travelers_list):
					_incoming_travelers_list = _UI.vbox(card_col, list_sep, "IncomingTravelersList", true)
					_populate_incoming_travelers_list(_incoming_travelers_list, rows)
				_incoming_travelers_list.visible = true
			elif _incoming_travelers_list != null and is_instance_valid(_incoming_travelers_list):
				_incoming_travelers_list.visible = false
			_sync_scroll_and_host_layout()
	)
	card_col.add_child(hdr_btn)

	if not _incoming_travelers_expanded:
		_incoming_travelers_list = null
		return

	_incoming_travelers_list = _UI.vbox(card_col, list_sep, "IncomingTravelersList", true)
	_populate_incoming_travelers_list(_incoming_travelers_list, rows)


func _populate_incoming_travelers_list(list_box: VBoxContainer, rows: Array) -> void:
	_UI.clear(list_box)
	var total: int = rows.size()
	if total == 0:
		var empty_lbl := _UI.wlbl(
			list_box,
			_t("ui.province.incoming_travelers_empty"),
			12 if compact else 13,
			Color("#4E3E2E"),
			&"",
			"IncomingTravelersEmptyLabel",
			true
		)
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		return

	var compact_h: bool = _is_compact_height()
	var shown_cap: int = (
		mini(total, _INCOMING_TRAVELERS_EXPANDED_CAP)
		if _incoming_travelers_show_all
		else mini(total, _INCOMING_TRAVELERS_PAGE_CAP)
	)
	var sub_ink := Color("#4E3E2E")
	for idx in shown_cap:
		var row: Dictionary = rows[idx] as Dictionary
		var pid: String = str(row.get("pid", "")).strip_edges()
		var nm: String = str(row.get("name", pid)).strip_edges()
		if nm == "":
			nm = pid
		var realm_s: String = Loc.en_realm(str(row.get("realm_name", "")).strip_edges(), _loc())
		var origin_s: String = str(row.get("origin_name", row.get("origin_id", ""))).strip_edges()
		var eta_i: int = int(row.get("eta_seasons", 0))
		var goal_s: String = str(row.get("goal_label", "")).strip_edges()
		var eta_txt: String = (
			_t("ui.province.incoming_eta_one")
			if eta_i <= 1
			else _t("ui.province.incoming_eta", {"eta": eta_i})
		)

		var row_card := PanelContainer.new()
		row_card.name = "IncomingTravelerRow_" + (pid if pid != "" else nm)
		var row_sb := Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.48), 1, 5.0, 2)
		if compact_h:
			row_sb.content_margin_top = 3.0
			row_sb.content_margin_bottom = 3.0
		_UI.ctl(row_card, {"sb": row_sb, "sfh": Control.SIZE_EXPAND_FILL})
		list_box.add_child(row_card)

		var row_col := _UI.vbox(row_card, 1 if compact_h else 2, "", true)
		var top_flow := _UI.hflow(row_col, 4 if compact_h else 6, 2)
		top_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var name_btn := Button.new()
		name_btn.name = "IncomingTravelerBtn_" + (pid if pid != "" else nm)
		name_btn.text = nm
		name_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_btn.custom_minimum_size = Vector2(0, 32)
		name_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var nb_norm := Illustrated.recess(Color(0.90, 0.84, 0.69, 0.45), Color(Illustrated.SEPIA, 0.40), 1, 4.0, 2)
		nb_norm.content_margin_left = 6.0 if compact_h else 7.0
		nb_norm.content_margin_right = 6.0 if compact_h else 7.0
		if compact_h:
			nb_norm.content_margin_top = 2.0
			nb_norm.content_margin_bottom = 2.0
		var nb_hov := _UI.sb_dup(nb_norm, Color("#EDE0BF"), Illustrated.GILT)
		var nb_prs := _UI.sb_dup(nb_norm, Color("#E0CFA6"), Illustrated.INK)
		_UI.apply_btn_styles(
			name_btn,
			nb_norm,
			nb_hov,
			nb_prs,
			null,
			false,
			{
				"c": Illustrated.INK,
				"h": _LINK_GILT_HOVER,
				"p": Illustrated.INK,
				"hp": _LINK_GILT_HOVER,
			}
		)
		name_btn.add_theme_font_size_override(&"font_size", 13 if (compact or compact_h) else 14)
		name_btn.accessibility_name = "%s · %s" % [nm, eta_txt]
		TooltipLayer.set_tip(name_btn, "%s — %s" % [nm, eta_txt])
		if pid != "":
			name_btn.pressed.connect(func(): open_requested.emit("person", pid, ""))
		else:
			name_btn.disabled = true
		top_flow.add_child(name_btn)

		if realm_s != "":
			var rb := _badge(
				realm_s, Illustrated.PAPER_TILE, Illustrated.INK, compact or compact_h, Color(Illustrated.SEPIA, 0.65)
			)
			rb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			top_flow.add_child(rb)

		var eb := _badge(
			eta_txt, Color("#DFCFA8"), Illustrated.GILT, compact or compact_h, Color(Illustrated.SEPIA, 0.70)
		)
		eb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_flow.add_child(eb)

		var detail_parts: PackedStringArray = PackedStringArray()
		if origin_s != "":
			detail_parts.append(_t("ui.province.incoming_from", {"origin": origin_s}))
		if goal_s != "":
			detail_parts.append(goal_s)
		if not detail_parts.is_empty():
			var dl := _UI.wlbl(
				row_col,
				" · ".join(detail_parts),
				11 if compact_h else (12 if compact else 13),
				sub_ink,
				&"",
				"",
				true
			)
			dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	if total > _INCOMING_TRAVELERS_PAGE_CAP:
		var more_btn := Button.new()
		more_btn.name = "IncomingTravelersMoreBtn"
		more_btn.custom_minimum_size = Vector2(0, 32)
		more_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var more_txt: String = (
			_t_or("ui.province.incoming_show_less", "Show less", "Thu gọn")
			if _incoming_travelers_show_all
			else _t_or(
				"ui.province.incoming_show_more",
				"Show {n} more",
				"Xem thêm {n}",
				{"n": total - shown_cap}
			)
		)
		more_btn.text = more_txt
		more_btn.accessibility_name = more_txt
		var mb_norm := Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.55), 1, 4.0, 2)
		mb_norm.content_margin_left = 8.0
		mb_norm.content_margin_right = 8.0
		var mb_hov := _UI.sb_dup(mb_norm, Color("#EDE1C3"), Illustrated.GILT)
		var mb_prs := _UI.sb_dup(mb_norm, Color("#E3D3AE"), Illustrated.INK)
		_UI.apply_btn_styles(
			more_btn,
			mb_norm,
			mb_hov,
			mb_prs,
			null,
			false,
			{
				"c": Illustrated.INK,
				"h": _LINK_GILT_HOVER,
				"p": Illustrated.INK,
				"hp": _LINK_GILT_HOVER,
			}
		)
		more_btn.add_theme_font_size_override(&"font_size", 12 if compact else 13)
		more_btn.pressed.connect(
			func():
				if not is_instance_valid(list_box):
					return
				_incoming_travelers_show_all = not _incoming_travelers_show_all
				_populate_incoming_travelers_list(list_box, rows)
				_sync_scroll_and_host_layout()
		)
		list_box.add_child(more_btn)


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
		box.add_child(
			_build_economy_header(_t("ui.province.output_gathered_by_its_neighbours"), market_id, main_item_id, body_fs)
		)
		var own_goods: Array = Array(st.get("own_goods", []))
		var by_cls: Dictionary = Dictionary(st.get("goods_by_class", {}))
		var class_totals: Dictionary = own.duplicate()
		if class_totals.is_empty() and not own_goods.is_empty():
			for raw_og in own_goods:
				if raw_og is Dictionary:
					var og: Dictionary = raw_og as Dictionary
					var gc: String = str(og.get("good_class", ""))
					if gc != "":
						class_totals[gc] = (
							float(class_totals.get(gc, 0.0)) + float(og.get("value", og.get("own_value", 0.0)))
						)
		if class_totals.is_empty():
			_UI.wlbl(box, _t("ui.province.no_recorded_output"), body_fs, Color(Illustrated.INK, 0.78), &"", "", true)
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
			var passed_lbl := _UI.wlbl(box, _t("ui.province.passed_on_to"), body_fs, null, &"RowLabel", "", true)
			_UI.apply_surface_ink(passed_lbl, &"paper", true)
			for t in to:
				var pcol := _UI.panel_vbox(
					box,
					Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.55), 1, card_pad, 2),
					2 if compact else 3,
					"",
					true
				)
				var who: String = str(t.get("name", "")) if str(t.get("name", "")) != "" else str(t.get("province", ""))
				var share_f: float = float(t.get("share", 0.0))
				_UI.wlbl(
					pcol, "%s  %d %%" % [who, int(round(share_f * 100.0))], body_fs, Illustrated.INK, &"", "", true
				)
				pcol.add_child(Illustrated.gauge(share_f, Illustrated.BRASS, 5.0 if compact else 6.0))
		return
	box.add_child(_build_economy_header(_t("ui.province.production_a_season"), market_id, main_item_id, body_fs))
	if prod.is_empty():
		_UI.wlbl(box, _t("ui.province.no_recorded_output"), body_fs, Color(Illustrated.INK, 0.78), &"", "", true)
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
			box.add_child(
				_build_class_production_card(ck, cval, max_prod, from_wild, cgoods, card_pad, body_fs, sub_fs)
			)
	var sec_items: Array = Array(st.get("secondary_good_items", []))
	var sec_classes: Array = Array(st.get("secondary_goods", []))
	if not sec_items.is_empty() or not sec_classes.is_empty():
		_build_secondary_goods_strip(sec_items, sec_classes, box, sub_fs)
	var sep := ColorRect.new()
	sep.color = Color(Illustrated.BRASS_DIM, 0.45)
	sep.custom_minimum_size = Vector2(0, 1)
	box.add_child(sep)
	var acc_hdr := _UI.header_meta_bar(box, &"paper")
	acc_hdr.add_theme_constant_override(&"separation", 5)
	_add_sym_icon(acc_hdr, "prov_access", 16)
	var acc_lbl := _UI.wlbl(acc_hdr, _t("ui.province.market_access"), body_fs, null, &"RowLabel", "", true)
	_UI.apply_surface_ink(acc_lbl, &"paper", true)
	var mcol := _UI.panel_vbox(
		box,
		Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.6), 1, card_pad, 2),
		2 if compact else 3,
		"",
		true
	)
	var infra_txt: String = _t(
		"ui.province.infrastructure_against_usage",
		{"p0": int(st.get("infrastructure", 0)), "p1": int(st.get("usage", 0))}
	)
	var infra_bb: String = _decorate_gp_line(infra_txt, body_fs, "prov_access")
	_UI.rtxt(mcol, infra_bb, body_fs, Illustrated.INK, true, "", false, infra_txt)
	if int(st.get("infra_old", 0)) > 0:
		_UI.wlbl(
			mcol,
			_t("ui.province.of_which_old_roads_and_porters", {"p0": int(st.infra_old)}),
			sub_fs,
			Color(Illustrated.INK, 0.78),
			&"",
			"",
			true
		)
	var acc: Variant = st.get("access", null)
	if acc != null:
		var acc_f: float = clampf(float(acc), 0.0, 1.0)
		var fill_c: Color = (
			Color("#2E6B5E") if acc_f >= 0.8 else (Illustrated.BRASS if acc_f >= 0.5 else Illustrated.CINNABAR)
		)
		mcol.add_child(Illustrated.gauge(acc_f, fill_c, 6.0 if compact else 8.0))


func _build_economy_header(title_text: String, market_id: String, main_item_id: String, body_fs: int) -> HBoxContainer:
	var row := _UI.header_meta_bar(null, &"paper")
	row.name = "EconomyHeaderRow"
	row.add_theme_constant_override(&"separation", 6)
	var hdr := _UI.wlbl(row, title_text, body_fs, null, &"RowLabel", "EconomyHeading", true)
	_UI.apply_surface_ink(hdr, &"paper", true)
	hdr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var econ_btn := _UI.btn(
		row,
		_t("ui.economy.title_world") + " ›",
		func(): open_requested.emit("economy", market_id, main_item_id),
		"OpenWorldEconomyBtn",
		&"",
		Vector2(0, 32),
		{"title": _t("ui.economy.title_world"), "summary": _t("ui.province.world_economy_tip")},
		false,
		11 if compact else 12
	)
	_UI.ctl(
		econ_btn,
		{"sfh": Control.SIZE_SHRINK_END, "sfv": Control.SIZE_SHRINK_CENTER, "a11y": _t("ui.economy.title_world")}
	)
	_style_compact_brass_button(econ_btn)
	return row


static func _sorted_class_keys(totals: Dictionary) -> Array[String]:
	var keys: Array[String] = []
	for k in totals:
		keys.append(str(k))
	keys.sort_custom(
		func(a: String, b: String) -> bool:
			var va: float = float(totals.get(a, 0.0))
			var vb: float = float(totals.get(b, 0.0))
			if not is_equal_approx(va, vb):
				return va > vb
			return a < b
	)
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
	var card := _UI.panel(
		null,
		Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.6), 1, card_pad, 2),
		"ClassProdCard_" + class_id,
		true
	)
	var col := _UI.vbox(card, 2 if compact else 3)
	var row := _UI.hbox(col, 6 if compact else 8, "ClassHeader_" + class_id)
	var cls_tex: Texture2D = trade_good_icon_texture("", class_id)
	if cls_tex != null:
		var cls_px: float = 24.0 if compact else 28.0
		_art_socket(row, cls_tex, Vector2(cls_px, cls_px), "ClassIcon_" + class_id, false, Illustrated.BRASS_DIM)
	var gl := _UI.wlbl(row, good_name(class_id), body_fs, Illustrated.INK, &"", "", true)
	gl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var cls_val_s: String = "%s stones" % _fmt_int(int(round(class_val)))
	var cls_val_rt: RichTextLabel = _UI.rtxt(
		row,
		UiSymbols.stat_bb("lt", cls_val_s, body_fs),
		body_fs,
		Color("#6E4600"),
		false,
		"",
		false,
		cls_val_s
	)
	_UI.ctl(cls_val_rt, {"sfh": Control.SIZE_SHRINK_END, "sfv": Control.SIZE_SHRINK_CENTER})
	var share: float = clampf(class_val / maxf(1.0, max_class_val), 0.0, 1.0)
	var gauge: ProgressBar = Illustrated.gauge(share, Illustrated.BRASS, 4.0 if compact else 5.0)
	gauge.name = "ClassShareGauge_" + class_id
	col.add_child(gauge)
	if from_wild > 0.5:
		var wild_txt: String = _t("ui.province.from_the_wilds", {"p0": _fmt_int(int(round(from_wild)))})
		_UI.rtxt(
			col,
			_decorate_gp_line(wild_txt, sub_fs, "lt"),
			sub_fs,
			Color(Illustrated.INK, 0.78),
			true,
			"",
			false,
			wild_txt
		)
	if not class_goods.is_empty():
		var glist := _UI.vbox(col, 2 if compact else 3, "ClassGoodsList_" + class_id, true)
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
	var wrap := _UI.panel(null, StyleBoxEmpty.new(), "TradeGoodItem_" + gid, true)
	var btn := _UI.btn(wrap, "", Callable(), "TradeGoodRow_" + gid, &"", Vector2(0, 32))
	_UI.ctl(btn, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_EXPAND_FILL})
	_style_trade_good_row_btn(btn)
	var val_fmt: String = _fmt_int(int(round(gval)))
	btn.accessibility_name = (
		"%s · %s stones%s" % [gname, val_fmt, " · " + _t("ui.province.specialty_pill") if is_spec else ""]
	)
	var tip: Dictionary = _trade_good_tooltip(g)
	TooltipLayer.set_tip(btn, tip)
	btn.pressed.connect(func(): open_requested.emit("economy", "good:" + gid, ""))
	var pad := _UI.margin(wrap, 5, 6, 2, 2, true)
	var row := _UI.hbox(pad, 5 if compact else 6, "", true)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if gtex != null:
		var g_px: float = 24.0 if compact else 28.0
		_art_socket(row, gtex, Vector2(g_px, g_px), "GoodIcon", false, Illustrated.BRASS_DIM)
	_UI.ctl(
		_UI.lbl(row, gname, sub_fs, Illustrated.INK, false, &"", "GoodName", true),
		{
			"sfv": Control.SIZE_SHRINK_CENTER,
			"clip": true,
			"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS,
			"mf": Control.MOUSE_FILTER_IGNORE
		}
	)
	if is_spec:
		var sp := _make_specialty_pill(compact)
		sp.name = "SpecialtyBadge"
		row.add_child(sp)
	var out_s: String = "%s stones" % val_fmt
	if units_est >= 0.5:
		out_s += " (≈%s)" % _fmt_int(int(round(units_est)))
	var out_box := _UI.hbox(row, 3)
	_UI.ctl(out_box, {"sfh": Control.SIZE_SHRINK_END, "sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	_add_sym_icon(out_box, "lt", 13 if compact else 14)
	_UI.ctl(
		_UI.lbl(out_box, out_s, 12, Color("#6E4600"), false, &"RowLabel", "GoodOutput"),
		{"sfh": Control.SIZE_SHRINK_END, "sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE}
	)
	return wrap


func _build_secondary_goods_strip(sec_items: Array, sec_classes: Array, box: VBoxContainer, sub_fs: int) -> void:
	var wrap := _UI.vbox(box, 3, "SecondaryGoodsSection", true)
	_UI.wlbl(wrap, _t("ui.province.also_known_for_label"), sub_fs, Color(Illustrated.INK, 0.85), &"", "", true)
	var flow := _UI.hflow(wrap, 5, 4, "SecondaryGoodsChips")
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
			var chip := _UI.panel(null, StyleBoxEmpty.new(), "SecondaryGoodChip_" + sid)
			var cbtn := _UI.btn(chip, "", Callable(), "SecondaryGoodBtn_" + sid, &"", Vector2(0, 32))
			_UI.ctl(cbtn, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_EXPAND_FILL})
			_style_trade_good_row_btn(cbtn)
			cbtn.accessibility_name = sname
			var ctip: Dictionary = _trade_good_tooltip(si)
			TooltipLayer.set_tip(cbtn, ctip)
			cbtn.pressed.connect(func(): open_requested.emit("economy", "good:" + sid, ""))
			var cpad := _UI.margin(chip, 5, 6, 2, 2, true)
			var crow := _UI.hbox(cpad, 4)
			crow.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if stex != null:
				var cic := _UI.tex_rect(
					crow, stex, Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "ChipIcon"
				)
				_UI.ctl(cic, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
			if is_spec:
				_add_sym_icon(crow, "badge_star_dao", 12 if compact else 13, "ChipSpecialtyIcon")
			var cl := _UI.lbl(
				crow,
				sname,
				11 if compact else 12,
				Illustrated.CINNABAR if is_spec else Illustrated.INK
			)
			_UI.ctl(cl, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
			flow.add_child(chip)
	else:
		for raw_sc in sec_classes:
			var sc: String = str(raw_sc)
			var stex: Texture2D = trade_good_icon_texture("", sc)
			var chip := _UI.panel(null, null, "SecondaryClassChip_" + sc)
			var csb := Illustrated.recess(Color("#EFE4C6"), Color(Illustrated.BRASS_DIM, 0.55), 1, 3.0, 3)
			csb.content_margin_left = 5.0
			csb.content_margin_right = 6.0
			csb.content_margin_top = 2.0
			csb.content_margin_bottom = 2.0
			chip.add_theme_stylebox_override(&"panel", csb)
			var crow := _UI.hbox(chip, 4)
			if stex != null:
				_UI.ctl(
					_UI.tex_rect(crow, stex, Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "ChipIcon"),
					{"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE}
				)
			var cl := _UI.lbl(crow, good_name(sc), 11 if compact else 12, Illustrated.INK)
			cl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			flow.add_child(chip)


static func _style_trade_good_row_btn(b: Button) -> void:
	var norm := _UI.sb(Color("#EDE2C4"), Color(Illustrated.BRASS_DIM, 0.45), 1, 3)
	var hov := _UI.sb_dup(norm, Color("#F5EBD0"), Color("#6E4600"))
	var prs := _UI.sb_dup(norm, Color("#E1D2AA"), Color("#6E4600"))
	_UI.apply_btn_styles(b, norm, hov, prs)


func _make_specialty_pill(is_compact: bool) -> PanelContainer:
	var p := PanelContainer.new()
	_UI.ctl(p, {"mf": Control.MOUSE_FILTER_IGNORE, "sfv": Control.SIZE_SHRINK_CENTER})
	var sb := _UI.sb(Color("#F5E2B8"), Illustrated.CINNABAR, 1, 3, 4.0, 0.0)
	p.add_theme_stylebox_override(&"panel", sb)
	var l := _UI.lbl(p, _t("ui.province.specialty_pill"), 10 if is_compact else 11, Illustrated.CINNABAR)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
		lines.append(
			_t(
				"ui.province.good_own_and_wilds",
				{"p0": _fmt_int(int(round(own_v))), "p1": _fmt_int(int(round(wild_v)))}
			)
		)
	elif own_v > 0.0:
		lines.append(_t("ui.province.good_own_output_season", {"p0": _fmt_int(int(round(own_v)))}))
	if is_spec:
		lines.append(_t("ui.province.good_regional_specialty_desc"))
	lines.append(_t("ui.province.good_inspect_world_tip"))
	var gval_fmt: String = _fmt_int(int(round(gval)))
	var fact_s: String = (
		_t("ui.province.good_output_season_units", {"p0": gval_fmt, "p1": _fmt_int(int(round(units_est)))})
		if units_est >= 0.5
		else _t("ui.province.good_output_season", {"p0": gval_fmt})
	)
	return {
		"title": gname,
		"fact": fact_s if gval > 0.0 else good_name(gclass),
		"summary": good_name(gclass) if gclass != "" else gname,
		"lines": lines
	}


## Collapses identical duplicate building entries (same kind, name, level, state, target) into grouped rows in
## first-seen order: [{item: Dictionary, count: int}, ...].
static func group_buildings(buildings: Array) -> Array:
	var groups: Array = []
	var index_by_key: Dictionary = {}
	for raw in buildings:
		var it: Dictionary = raw if raw is Dictionary else {}
		var gk: String = (
			"%s|%s|%d|%s|%d"
			% [
				str(it.get("kind", "")),
				str(it.get("name", it.get("kind", ""))),
				int(it.get("level", 1)),
				str(it.get("state", "active")),
				int(it.get("target", 0))
			]
		)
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
	var wh_row := _UI.header_meta_bar(box, &"wood")
	wh_row.name = "WorksWingHeader"
	wh_row.add_theme_constant_override(&"separation", 6)
	_add_sym_icon(wh_row, "bubble_work", 16)
	var wh := _UI.lbl(
		wh_row,
		("%s & %s" % [_t("ui.province.buildings"), _t("ui.province.works")]).to_upper(),
		12 if compact else 13,
		Illustrated.BRASS,
		false,
		&"RowLabel",
		"WorksWingTitle",
		true
	)
	_UI.apply_surface_ink(wh, &"wood", true)
	_UI.ctl(wh, {"fm": Control.FOCUS_ALL, "a11y": _t("ui.province.works")})
	if not _headings.has("works"):
		_headings["works"] = wh
		_heading_order.append("works")
	if not _is_stacked_wing():
		var close_w := _UI.btn(
			wh_row,
			"×",
			func(): set_works_wing_open(false),
			"WorksWingCloseBtn",
			&"",
			Vector2(24, 24),
			{"title": _t("ui.province.works"), "summary": _t("ui.focus.close_esc")}
		)
		close_w.accessibility_name = _t("ui.focus.close")
		_style_compact_brass_button(close_w)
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
	var norm := _UI.sb(Color("#2A1A12"), Illustrated.BRASS, 1, 3, 5.0, 2.0)
	var hov := _UI.sb_dup(norm, Color("#3D2619"), Color("#F0CF78"))
	var prs := _UI.sb_dup(norm, Color("#1C110B"))
	var dis := _UI.sb_dup(norm, Color("#21150F"), Color(Illustrated.SEPIA, 0.7))
	_UI.apply_btn_styles(
		b,
		norm,
		hov,
		prs,
		dis,
		true,
		{"c": Illustrated.BONE, "h": Color("#FFF3D0"), "p": Illustrated.BRASS, "d": Color("#9E8E72")}
	)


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
	var sec_panel := _UI.panel(box, null, "BuildingsSection", true)
	var spsb := Illustrated.recess(Illustrated.PAPER, Color(Illustrated.BRASS_DIM, 0.85), 1, 5.0 if compact else 6.0, 3)
	sec_panel.add_theme_stylebox_override(&"panel", spsb)
	var col := _UI.vbox(sec_panel, 4 if compact else 5)

	# Header: BUILDINGS + used / slots + optional OverCap badge
	var hdr_row := _UI.header_meta_bar(col, &"paper")
	hdr_row.name = "BuildingsHeader"
	hdr_row.add_theme_constant_override(&"separation", 6)
	var hdr := _UI.lbl(
		hdr_row,
		"%s  %d / %d" % [_t("ui.province.buildings").to_upper(), b.size(), slots],
		body_fs,
		null,
		false,
		&"RowLabel",
		"BuildingsCount",
		true
	)
	_UI.apply_surface_ink(hdr, &"paper", true)
	hdr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if over_cap:
		var severe: bool = slots <= 0 or b.size() >= slots * 2
		var over_col: Color = Illustrated.CINNABAR if severe else Color("#7A4A10")
		hdr.add_theme_color_override(&"font_color", over_col)
		var over_badge := _badge(_t("ui.province.over_cap"), over_col, Illustrated.BONE, compact)
		over_badge.name = "OverCapBadge"
		TooltipLayer.set_tip(
			over_badge,
			{
				"title": _t("ui.province.buildings_over_cap"),
				"fact": "%d / %d (+%d)" % [b.size(), slots, b.size() - slots],
				"summary": _t("ui.province.this_province_holds_more_buildings_than_its")
			}
		)
		hdr_row.add_child(over_badge)

	# 4-Column EU4 Illustrated Building Slot Grid
	var tile_px: int = 54 if compact else 62
	var grid := _UI.grid(col, 4, 4 if compact else 5, 4 if compact else 5, "BuildingsGrid", true)
	var grouped: Array = group_buildings(b)
	var selected_entry: Dictionary = {}
	for gi in grouped.size():
		var entry: Dictionary = grouped[gi]
		var it: Dictionary = entry["item"]
		var count: int = int(entry["count"])
		var bkey: String = (
			"%s|%d|%s|%d" % [str(it.get("kind", "")), int(it.get("level", 1)), str(it.get("state", "active")), gi]
		)
		var is_sel: bool = _selected_building_key == bkey
		if is_sel:
			selected_entry = {"entry": entry, "key": bkey, "index": gi}
		grid.add_child(_make_building_tile(it, count, gi, bkey, is_sel, tile_px, orders_by_kind))
	var open_empty: int = maxi(0, slots - b.size())
	for ei in open_empty:
		grid.add_child(_make_empty_slot_tile(ei, tile_px))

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
	_UI.wlbl(
		col,
		_t(
			"ui.province.road_tiles_river_tiles",
			{"p0": int(v.get("road_tiles", 0)), "p1": int(v.get("river_tiles", 0))}
		),
		sub_fs,
		Color(Illustrated.INK, 0.78),
		&"RowLabel",
		"WorksRoadRiverNote",
		true
	)


func _make_building_tile(
	it: Dictionary, count: int, gi: int, bkey: String, is_sel: bool, tile_px: int, orders_by_kind: Dictionary
) -> PanelContainer:
	var bkind: String = str(it.get("kind", ""))
	var bname: String = _t_dyn(str(it.get("name", bkind)))
	var lv: int = int(it.get("level", 1))
	var state_s: String = str(it.get("state", "active"))
	var target_lv: int = int(it.get("target", lv + 1))
	var border_c: Color = Color("#F0CF78") if is_sel else Illustrated.BRASS
	var bg_c: Color = Color("#342115") if is_sel else Color("#241710")
	var status_glyph: String = ""
	var status_bg: Color = RosewoodTheme.semantic_good_paper()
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
				border_c = RosewoodTheme.semantic_bad_bar()
			status_glyph = "✗"
			status_bg = RosewoodTheme.semantic_bad_paper()
	var tile := _UI.panel(null, null, "BuildingTile_%d" % gi, true)
	_UI.ctl(tile, {"min": Vector2(tile_px, tile_px), "sfv": Control.SIZE_SHRINK_CENTER})
	var tsb := Illustrated.box(bg_c, border_c, 2 if (is_sel or state_s != "active") else 1, 2.0, 4)
	tile.add_theme_stylebox_override(&"panel", tsb)
	var overlay := Control.new()
	_UI.ctl(overlay, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_EXPAND_FILL})
	overlay.clip_contents = true
	tile.add_child(overlay)

	# Clickable transparent hit button spanning tile
	var hit := _UI.btn(overlay, "", Callable(), "BuildingTileBtn_%d" % gi)
	hit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hit.flat = true
	var empty_sb := StyleBoxEmpty.new()
	var hov_sb := _UI.sb(Color(0.95, 0.85, 0.62, 0.14))
	_UI.apply_btn_styles(hit, empty_sb, hov_sb, hov_sb)
	hit.accessibility_name = "%s · %s" % [bname, _t("ui.abode.level", {"p0": lv})]
	hit.pressed.connect(
		func():
			_selected_building_key = "" if _selected_building_key == bkey else bkey
			_build_picker_open = false
			_rebuild_in_place()
	)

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
		var mult := _UI.panel(overlay, null, "CountBadge")
		mult.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mult.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		mult.offset_left = 2.0
		mult.offset_top = 2.0
		var msb := Illustrated.recess(Color("#5E4316"), Illustrated.BRASS, 1, 2.0, 2)
		msb.content_margin_left = 3.0
		msb.content_margin_right = 3.0
		msb.content_margin_top = 0.0
		msb.content_margin_bottom = 0.0
		mult.add_theme_stylebox_override(&"panel", msb)
		var ml := _UI.lbl(mult, "×%d" % count, 12, Color("#FFF5D6"))
		ml.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Top-right non-colour status badge (building / unpaid / ruined)
	if status_glyph != "":
		var st_p := _UI.panel(overlay, null, "BuildingStateGlyph")
		st_p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		st_p.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		st_p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		st_p.offset_right = -2.0
		st_p.offset_top = 2.0
		var ssb := Illustrated.recess(status_bg, Illustrated.BRASS_DIM, 1, 2.0, 2)
		ssb.content_margin_left = 3.0
		ssb.content_margin_right = 3.0
		ssb.content_margin_top = 0.0
		ssb.content_margin_bottom = 0.0
		st_p.add_theme_stylebox_override(&"panel", ssb)
		var sl := _UI.lbl(st_p, status_glyph, 12, Illustrated.BONE)
		sl.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Bottom-right level badge (Lv N)
	var lv_p := _UI.panel(overlay, null, "BuildingLevelBadge")
	lv_p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lv_p.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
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
	var lvl_lbl := _UI.lbl(lv_p, "Lv %d" % lv, 12, Illustrated.BONE)
	lvl_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Structured TooltipLayer breakdown on hover/focus
	var st_plain: String = _state_plain(it)
	var tip_lines: Array[String] = ["%s  %s" % [_t("ui.abode.level", {"p0": lv}), level_pips(lv)]]
	if st_plain != "":
		tip_lines.append(st_plain)
	if orders_by_kind.has(bkind):
		var od: Dictionary = orders_by_kind[bkind] as Dictionary
		var owhat: String = _t(
			"ui.province.repair_level_d" if bool(od.get("repair", false)) else "ui.province.level_d",
			{"p0": int(od.get("level", 1))}
		)
		tip_lines.append(
			(
				"%s: %s (%s)"
				% [_t("ui.province.fund"), owhat, _t("ui.province.linh_thach", {"p0": int(od.get("cost", 0))})]
			)
		)
	var tip_dict := {
		"title": bname + ((" ×%d" % count) if count > 1 else ""),
		"fact": "Lv %d" % lv,
		"summary": st_plain if st_plain != "" else _t("ui.province.buildings"),
		"lines": tip_lines
	}
	TooltipLayer.set_tip(tile, tip_dict)
	TooltipLayer.set_tip(hit, tip_dict)
	return tile


func _make_empty_slot_tile(ei: int, tile_px: int) -> PanelContainer:
	var tile := _UI.panel(null, null, "EmptySlotTile_%d" % ei, true)
	_UI.ctl(tile, {"min": Vector2(tile_px, tile_px), "sfv": Control.SIZE_SHRINK_CENTER})
	var border_c: Color = Illustrated.BRASS if _build_picker_open else Color(Illustrated.BRASS_DIM, 0.75)
	var tsb := Illustrated.recess(Color("#241710"), border_c, 2 if _build_picker_open else 1, 2.0, 4)
	tile.add_theme_stylebox_override(&"panel", tsb)
	var btn := _UI.btn(null, "+", Callable(), "EmptySlotBtn_%d" % ei)
	_UI.ctl(btn, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_EXPAND_FILL})
	btn.flat = true
	var empty_sb := StyleBoxEmpty.new()
	var hov_sb := _UI.sb(Color(0.79, 0.64, 0.35, 0.16))
	_UI.apply_btn_styles(btn, empty_sb, hov_sb, hov_sb)
	_UI.ctl(btn, {"fs": 22 if compact else 26, "fc": Illustrated.BRASS})
	btn.add_theme_color_override(&"font_hover_color", Color("#FFF3D0"))
	btn.accessibility_name = _t("ui.province.empty_slot")
	var etip := {"title": _t("ui.province.empty_slot"), "summary": _t("ui.province.fund_for_your_sect")}
	TooltipLayer.set_tip(btn, etip)
	TooltipLayer.set_tip(tile, etip)
	btn.pressed.connect(
		func():
			_build_picker_open = not _build_picker_open
			_selected_building_key = ""
			_rebuild_in_place()
	)
	if ei == 0:
		_gp_trigger_btns["empty_slot"] = btn
	tile.add_child(btn)
	return tile


func _make_locked_slot_tile(li: int, req_dev: int, tile_px: int) -> PanelContainer:
	var tile := _UI.panel(null, null, "LockedSlotTile_%d" % li, true)
	_UI.ctl(tile, {"min": Vector2(tile_px, tile_px), "sfv": Control.SIZE_SHRINK_CENTER, "fm": Control.FOCUS_ALL})
	var tsb := Illustrated.recess(Color("#1A110C"), Color(Illustrated.SEPIA, 0.45), 1, 4.0, 4)
	tile.add_theme_stylebox_override(&"panel", tsb)
	var col := _UI.vbox(tile, 2)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	var lock_tex: Texture2D = UiSymbols.tex("badge_lock_brass")
	if lock_tex == null:
		lock_tex = UiSymbols.tex("status_lock")
	var lock_ic := _UI.tex_rect(
		col,
		lock_tex,
		Vector2(18 if compact else 22, 18 if compact else 22),
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
		"LockedSlotIcon"
	)
	lock_ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lock_ic.modulate = Color(Illustrated.BRASS_DIM, 0.72)
	lock_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var req_lbl := _UI.lbl(
		col, "%s %d" % [_t("ui.province.dev"), req_dev], 10, Color(Illustrated.BONE, 0.55), false, &"", "LockedSlotReq"
	)
	req_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_UI.ctl(
		tile,
		{
			"a11y": "%s (%s %d)" % [_t("ui.common.locked"), _t("ui.province.development"), req_dev],
			"tip":
			{
				"title": _t("ui.common.locked"),
				"fact": "%s %d" % [_t("ui.province.development"), req_dev],
				"summary": _t("ui.province.built_levels_plus_population_units_a_display")
			}
		}
	)
	return tile


func _build_selected_building_strip(
	v: Dictionary, entry: Dictionary, orders_by_kind: Dictionary, parent: Control
) -> void:
	var it: Dictionary = entry["item"]
	var count: int = int(entry["count"])
	var bkind: String = str(it.get("kind", ""))
	var bname: String = _t_dyn(str(it.get("name", bkind)))
	var lv: int = int(it.get("level", 1))
	var state_s: String = str(it.get("state", "active"))
	var body_fs: int = 12 if compact else 13
	var sub_fs: int = 11 if compact else 12
	var scol := _UI.panel_vbox(
		parent, Illustrated.recess(Color("#EDE1BE"), Illustrated.BRASS, 1, 6.0, 3), 4, "BuildingActionStrip", true
	)
	var top := _UI.hbox(scol, 6)
	var sel_btex: Texture2D = building_icon_texture(bkind)
	if sel_btex == null:
		sel_btex = UiSymbols.tex("win_provinces")
	if sel_btex != null:
		_art_socket(top, sel_btex, Vector2(28, 28), "SelectedBuildingIcon", false, Illustrated.BRASS)
	var info := _UI.vbox(top, 1, "", true)
	var nm_row := _UI.hbox(info, 5)
	var nm := _UI.lbl(
		nm_row, bname + ((" ×%d" % count) if count > 1 else ""), body_fs, Illustrated.INK, false, &"", "BuildingName"
	)
	nm.autowrap_mode = TextServer.AUTOWRAP_OFF
	_UI.lbl(
		info,
		"%s  %s" % [_t("ui.abode.level", {"p0": lv}), level_pips(lv)],
		sub_fs,
		Illustrated.GILT,
		false,
		&"",
		"BuildingPips"
	)
	if state_s != "active":
		var st_lbl: String = _state_plain(it)
		var bg: Color = Illustrated.CINNABAR if state_s in ["ruined", "unpaid"] else Color("#5E4316")
		var badge := _badge(st_lbl, bg, Illustrated.BONE, compact)
		badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		scol.add_child(badge)
	if state_s == "active" and bkind == "talisman_hall":
		var open_ts := _UI.btn(
			scol,
			_t("ui.abode.open_talisman_workshop"),
			func(): open_requested.emit("talismans", "tab:0|return:map", ""),
			"OpenTalismanWorkshop_talisman_hall",
			&"TextButton",
			Vector2.ZERO,
			{
				"title": _t("ui.abode.talisman_workshop"),
				"summary": _t("ui.province.open_the_talisman_workshop_tab_1_with_this_t")
			}
		)
		_UI.ctl(
			open_ts,
			{"sfh": Control.SIZE_SHRINK_BEGIN, "a11y": _t("ui.province.open_talisman_workshop_from_talisman_hall")}
		)
	if orders_by_kind.has(bkind):
		var od: Dictionary = orders_by_kind[bkind] as Dictionary
		_build_fund_order_row(v, od, scol, "SelectedFund_")


func _build_visual_build_picker(v: Dictionary, orders: Array, parent: Control) -> void:
	var sub_fs: int = 11 if compact else 12
	var pcol := _UI.panel_vbox(
		parent, Illustrated.recess(Color("#EDE1BE"), Illustrated.BRASS, 1, 6.0, 3), 5, "VisualBuildPicker", true
	)
	var phdr := _UI.header_meta_bar(pcol, &"paper")
	phdr.add_theme_constant_override(&"separation", 6)
	var plbl := _UI.lbl(phdr, _t("ui.province.fund_for_your_sect"), 12 if compact else 13, null, false, &"RowLabel", "", true)
	_UI.apply_surface_ink(plbl, &"paper", true)
	var pclose := _UI.btn(phdr, "×", Callable(), "CloseBuildPickerBtn", &"", Vector2(24, 24))
	pclose.accessibility_name = _t("ui.common.dismiss")
	_style_compact_brass_button(pclose)
	pclose.pressed.connect(
		func():
			_build_picker_open = false
			_rebuild_in_place()
	)
	if orders.is_empty():
		_UI.lbl(pcol, _t("ui.province.empty_slot"), sub_fs, Color(Illustrated.INK, 0.78))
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
	var fh_lbl := _UI.lbl(
		parent,
		_t("ui.province.fund_for_your_sect"),
		12 if compact else 13,
		null,
		false,
		&"RowLabel",
		"FundOrdersHeading"
	)
	_UI.apply_surface_ink(fh_lbl, &"paper", true)
	for o in visible_orders:
		_build_fund_order_row(v, o as Dictionary, parent, "Fund_")


func _build_fund_order_row(v: Dictionary, o: Dictionary, parent: Control, btn_prefix: String) -> void:
	var body_fs: int = 12 if compact else 13
	var sub_fs: int = 11 if compact else 12
	var okind: String = str(o.get("kind", ""))
	var ocard := PanelContainer.new()
	var osb := Illustrated.recess(
		Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.7), 1, 4.0 if compact else 5.0, 2
	)
	_UI.ctl(ocard, {"sb": osb, "sfh": Control.SIZE_EXPAND_FILL})
	parent.add_child(ocard)
	var orow := _UI.hbox(ocard, 6)
	var ob_tex: Texture2D = building_icon_texture(okind)
	if ob_tex == null:
		ob_tex = UiSymbols.tex("win_provinces")
	if ob_tex != null:
		_art_socket(orow, ob_tex, Vector2(28, 28), "OrderBuildingIcon_" + okind, false, Illustrated.BRASS_DIM)
	var info := _UI.vbox(orow, 1, "", true)
	var what: String = _t(
		"ui.province.repair_level_d" if bool(o.get("repair", false)) else "ui.province.level_d",
		{"p0": int(o.get("level", 1))}
	)
	var price: String = _t("ui.province.linh_thach", {"p0": int(o.get("cost", 0))})
	_UI.wlbl(info, "%s, %s" % [_t_dyn(str(o.get("name", okind))), what], body_fs, Illustrated.INK)
	_UI.rtxt(info, _decorate_gp_line(price, sub_fs, "lt"), sub_fs, Illustrated.GILT, true, "", false, price)
	var affordable: bool = bool(o.get("affordable", false))
	var fund_key: String = "fund:" + okind
	if str(_armed.get("key", "")) == fund_key:
		var fwrap := _UI.vbox(orow, 4, "", true)
		_build_confirm_in_place(fwrap)
	else:
		var btn := _UI.btn(
			null,
			_t("ui.province.fund") if affordable else _t("ui.province.too_costly"),
			Callable(),
			btn_prefix + okind,
			&"CommitButton" if affordable and not locked else &"",
			Vector2(68 if compact else 82, 30),
			null,
			locked or not affordable,
			sub_fs
		)
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if not affordable:
			TooltipLayer.set_tip(
				btn,
				{"title": _t("ui.province.fund"), "summary": _t("ui.province.not_enough_linh_thach", {"p0": price})}
			)
		elif locked:
			TooltipLayer.set_tip(btn, {"title": _t("ui.province.fund"), "summary": _t("ui.window.locked_event_waits")})
		var prov_rid: String = Provinces.rid(int(v.get("id", 0)))
		var order_title: String = "%s, %s" % [_t_dyn(str(o.get("name", okind))), what]
		var confirm_prompt: String = "%s — %s" % [order_title, price]
		btn.pressed.connect(
			_arm_confirm.bind(
				{
					"key": fund_key,
					"action": "fund_building",
					"args": [prov_rid, okind],
					"text": confirm_prompt,
					"confirm_label": _t("ui.dao_do.confirm"),
					"return_key": fund_key
				}
			)
		)
		_gp_trigger_btns[fund_key] = btn
		if locked and affordable:
			var lrow := _UI.hbox(orow, 4, "LockedFundRow_" + okind)
			lrow.add_child(btn)
			var lbadge: PanelContainer = lock_badge(
				{"title": _t("ui.province.fund"), "summary": _t("ui.window.locked_event_waits")}, _loc()
			)
			lrow.add_child(lbadge)
			btn.set_meta(&"lock_badge", lbadge)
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
	var col := _UI.panel_vbox(
		box,
		Illustrated.recess(Illustrated.PAPER, Color(Illustrated.BRASS_DIM, 0.85), 1, 6.0 if compact else 7.0, 3),
		4 if compact else 5,
		"ProvinceValuesSection",
		true
	)
	var pv_hdr := _UI.lbl(
		col,
		_t("ui.province.values_heading").to_upper(),
		12 if compact else 13,
		null,
		false,
		&"RowLabel",
		"ProvinceValuesHeading"
	)
	_UI.apply_surface_ink(pv_hdr, &"paper", true)
	var grid := _UI.grid(col, 3, 4 if compact else 5, 4 if compact else 5, "ProvinceValuesGrid", true)
	var items: Array = [
		[
			"slots",
			_t("ui.abode.slots"),
			"%d/%d" % [b.size(), slots],
			"res://assets/icons/ui/win_provinces.png",
			{
				"title": _t("ui.abode.slots"),
				"fact": "%d / %d" % [b.size(), slots],
				"summary": _t("ui.province.buildings")
			}
		],
		[
			"upkeep",
			_t("ui.abode.upkeep"),
			"%s/s" % _fmt_int(total_upkeep),
			"res://assets/icons/hud/res_linh_thach.png",
			{
				"title": _t("ui.abode.upkeep"),
				"fact": _t("ui.province.linh_thach", {"p0": total_upkeep}),
				"summary": _t("ui.province.gp.upkeep_priority_note")
			}
		],
		[
			"infra",
			_t("ui.province.infra"),
			"—" if wild else "%d/%d" % [infra_n, usage_n],
			"res://assets/icons/buildings/road.png",
			{
				"title": _t("ui.province.market_access"),
				"fact": "%d / %d" % [infra_n, usage_n],
				"summary": _t("ui.province.infrastructure_against_usage", {"p0": infra_n, "p1": usage_n})
			}
		],
		[
			"access",
			_t("ui.province.access"),
			acc_txt,
			"res://assets/icons/ui/prov_access.png",
			{
				"title": _t("ui.province.market_access"),
				"fact": acc_txt,
				"summary": _t("ui.province.market_access_infrastructure_usage_at_most_1")
			}
		],
		[
			"qi",
			_t("ui.abode.density"),
			qi_val_txt,
			"res://assets/icons/hud/res_cultivation.png",
			{
				"title": _t("ui.abode.density"),
				"fact": qi_val_txt,
				"summary": _t("ui.abode.the_qi_density_you_cultivate_in_at_home_the"),
				"lines": qi_tip_lines
			}
		],
		[
			"dev",
			_t("ui.province.dev"),
			str(dev_n),
			"res://assets/icons/ui/prov_dev.png",
			{
				"title": _t("ui.province.development"),
				"fact": str(dev_n),
				"summary": _t("ui.province.built_levels_plus_population_units_a_display")
			}
		],
	]
	for it in items:
		grid.add_child(
			_make_province_value_tile(
				str(it[0]), str(it[1]), str(it[2]), _load_art_texture(str(it[3])), it[4] as Dictionary
			)
		)


func _make_province_value_tile(
	key: String, label_s: String, value_s: String, icon_tex: Texture2D, tip: Dictionary
) -> PanelContainer:
	var tile := _UI.panel(null, null, "PvTile_" + key, true)
	tile.focus_mode = Control.FOCUS_ALL
	var tsb := Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.72), 1, 4.0, 2)
	tsb.content_margin_top = 3.0
	tsb.content_margin_bottom = 3.0
	tile.add_theme_stylebox_override(&"panel", tsb)
	var col := _UI.vbox(tile, 1)
	var hrow := _UI.hbox(col, 3)
	if icon_tex != null:
		var ic := _UI.tex_rect(hrow, icon_tex, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "TileIcon")
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var ll := _UI.lbl(hrow, label_s, 12, null, false, &"RowLabel", "TileLabel", true)
	_UI.apply_surface_ink(ll, &"paper", true)
	ll.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var vl := _UI.lbl(
		col,
		value_s,
		12 if (value_s.length() >= 8 or compact) else 13,
		Illustrated.INK,
		false,
		&"HeadingLabel",
		"TileValue",
		true
	)
	vl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_UI.ctl(tile, {"a11y": "%s %s" % [label_s, value_s], "tip": tip})
	return tile


func _build_modifiers(v: Dictionary, box: VBoxContainer) -> void:
	var st: Dictionary = v.get("stats", {})
	var states: Array = Array(st.get("states", []))
	var body_fs: int = 13 if compact else 14
	var sub_fs: int = 12 if compact else 13
	if not states.is_empty():
		var srow := _UI.hflow(null, 5 if compact else 6, 3 if compact else 4)
		var sl := _UI.lbl(srow, _t("ui.province.state") + ":", sub_fs, Illustrated.INK, false, &"RowLabel")
		sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for x in states:
			var xs: String = str(x)
			var sname: String = _state_label(xs, _loc())
			var bg: Color = (
				RosewoodTheme.semantic_bad_paper()
				if xs in ["struck", "war_touched"]
				else (Color("#6E4600") if xs == "under_connected" else Color("#4A3623"))
			)
			srow.add_child(_badge(sname, bg, Illustrated.BONE, compact))
		box.add_child(srow)
	var mods: Array = Array(st.get("modifiers", []))
	if mods.is_empty():
		_UI.wlbl(
			box,
			_t("ui.province.no_modifiers_no_works_scars_events_or_polici"),
			body_fs,
			Color(Illustrated.INK, 0.80),
			&"",
			"",
			true
		)
		return
	for m in mods:
		var card := PanelContainer.new()
		var msb := Illustrated.recess(
			Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.6), 1, 4.0 if compact else 5.0, 2
		)
		msb.border_width_left = 3
		msb.content_margin_left = 6.0 if compact else 7.0
		msb.content_margin_right = 6.0 if compact else 7.0
		_UI.ctl(card, {"sb": msb, "sfh": Control.SIZE_EXPAND_FILL})
		var mod_txt: String = "%s — %s" % [str(m.get("text", "")), str(m.get("source", ""))]
		_UI.rtxt(
			card,
			UiSymbols.auto_decorate_line(mod_txt, body_fs, true, false),
			body_fs,
			Illustrated.INK,
			true,
			"",
			false,
			mod_txt
		)
		box.add_child(card)


static func _badge(
	text: String, bg: Color, fg: Color, is_compact: bool = false, border: Color = Illustrated.BRASS_DIM
) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := Illustrated.recess(bg, border, 1, 3.0, 3)
	sb.content_margin_left = 5.0 if is_compact else 6.0
	sb.content_margin_right = 5.0 if is_compact else 6.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 1.0
	_UI.ctl(p, {"sb": sb, "sfv": Control.SIZE_SHRINK_CENTER})
	_UI.lbl(p, text, 12, fg)
	return p


func _on_link(meta: Variant) -> void:
	if str(meta).begins_with("fund:"):  # Stage 8: Provinces rule 9, the player funds a building for their sect
		action_requested.emit("fund_building", [Provinces.rid(int(view.get("id", 0))), str(meta).substr(5)])
		return
	var sid: String = str(Dictionary(view.get("place_ids", {})).get(str(meta), ""))
	if sid != "":
		open_requested.emit("place", sid, "")


func _stat_strip(v: Dictionary) -> GridContainer:
	var st: Dictionary = v.get("stats", {})
	var wild: bool = str(v.get("kind", "")) == "wilderness"
	var acc: Variant = st.get("access", null)
	var good_raw: Variant = st.get("main_good", "")
	var good: String = str(good_raw) if good_raw != null else ""
	var main_item_id: String = str(st.get("main_good_item", ""))
	var main_item_name: String = str(st.get("main_good_item_name", ""))
	var main_icon_path: String = str(st.get("main_good_icon", ""))
	var main_display: String = (
		main_item_name if main_item_name != "" else (good_name(good) if good != "" else _t("ui.fight.none"))
	)
	var main_tex: Texture2D = _load_art_texture(main_icon_path) if main_icon_path != "" else null
	if main_tex == null:
		main_tex = trade_good_icon_texture(main_item_id, good)
	var main_tip: Dictionary = _main_good_tooltip(st, good, main_item_id, main_display)
	var pop_lbl: String = _t("ui.province.population")
	var pop_val: String = (
		"—"
		if wild
		else (
			"%s / %s"
			% [
				people(float(st.get("population", 0)), mortals_per_unit, _loc()),
				people(float(st.get("capacity", 0)), mortals_per_unit, _loc())
			]
		)
	)
	var dev_lbl: String = _t("ui.province.development")
	var dev_val: String = str(int(st.get("development", 0)))
	var acc_lbl: String = _t("ui.province.access")
	var acc_val: String = "—" if acc == null else "%d %%" % int(round(float(acc) * 100.0))
	var good_lbl: String = _t("ui.province.main_good")
	var stat_items: Array = [
		{
			"name": "Stat_population",
			"icon": Illustrated.tex(str(STAT_ICONS["population"])),
			"label": pop_lbl,
			"value": pop_val,
			"a11y": "%s %s" % [pop_lbl, pop_val],
			"tip":
			{
				"title": pop_lbl,
				"fact": pop_val,
				"summary":
				_t(
					"ui.province.mortals_now_capacity_provinces_f3_one_settle",
					{"p0": people(1.0, mortals_per_unit, _loc())}
				)
			}
		},
		{
			"name": "Stat_development",
			"icon": Illustrated.tex(str(STAT_ICONS["development"])),
			"label": dev_lbl,
			"value": dev_val,
			"a11y": "%s %s" % [dev_lbl, dev_val],
			"tip":
			{
				"title": dev_lbl,
				"fact": dev_val,
				"summary": _t("ui.province.built_levels_plus_population_units_a_display")
			}
		},
		{
			"name": "Stat_access",
			"icon": Illustrated.tex(str(STAT_ICONS["access"])),
			"label": acc_lbl,
			"value": acc_val,
			"a11y": "%s %s" % [acc_lbl, acc_val],
			"tip":
			{
				"title": acc_lbl,
				"fact": acc_val,
				"summary": _t("ui.province.market_access_infrastructure_usage_at_most_1")
			}
		},
		{
			"name": "Stat_main_good",
			"icon": main_tex,
			"label": good_lbl,
			"value": main_display,
			"a11y": "%s %s" % [good_lbl, main_display],
			"tip": main_tip
		},
	]
	var compact_h: bool = _is_compact_height()
	var tile_min_w: float = _STAT_TILE_MIN_W_COMPACT if (compact or compact_h) else _STAT_TILE_MIN_W_WIDE
	var avail_w: float = _stat_strip_available_width()
	var strip: GridContainer = Illustrated.responsive_stat_grid(null, stat_items, avail_w, tile_min_w, 4)
	strip.name = "StatStrip"
	strip.set_meta(&"tile_min_w", tile_min_w)
	strip.add_theme_constant_override(&"h_separation", 3 if compact_h else (4 if compact else 6))
	strip.add_theme_constant_override(&"v_separation", 2 if compact_h else (4 if compact else 6))
	var ic_px: float = 20.0 if compact_h else (24.0 if compact else 28.0)
	for ch in strip.get_children():
		if not (ch is PanelContainer):
			continue
		var tile := ch as PanelContainer
		tile.custom_minimum_size = Vector2(tile_min_w, 32.0 if compact_h else (40.0 if compact else 46.0))
		if compact or compact_h:
			var tsb: StyleBox = tile.get_theme_stylebox(&"panel")
			if tsb is StyleBoxFlat:
				var fsb_t := (tsb as StyleBoxFlat).duplicate() as StyleBoxFlat
				fsb_t.content_margin_left = 5.0 if compact_h else 6.0
				fsb_t.content_margin_right = 5.0 if compact_h else 6.0
				fsb_t.content_margin_top = 2.0 if compact_h else 3.0
				fsb_t.content_margin_bottom = 2.0 if compact_h else 3.0
				tile.add_theme_stylebox_override(&"panel", fsb_t)
			for sub_c in tile.get_children():
				if sub_c is HBoxContainer:
					(sub_c as HBoxContainer).add_theme_constant_override(&"separation", 4 if compact_h else 6)
					for inner_c in sub_c.get_children():
						if inner_c is VBoxContainer:
							(inner_c as VBoxContainer).add_theme_constant_override(&"separation", 0)
		var ic: TextureRect = tile.find_child("StatIcon", true, false) as TextureRect
		if ic != null:
			ic.name = "TileIcon"
			ic.custom_minimum_size = Vector2(ic_px, ic_px)
		var ll: Label = tile.find_child("StatLabel", true, false) as Label
		if ll != null:
			ll.name = "TileLabel"
			ll.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
			ll.add_theme_font_size_override(&"font_size", 11 if (compact or compact_h) else 12)
			_UI.apply_surface_ink(ll, &"paper", true)
		var vl: Label = tile.find_child("StatValue", true, false) as Label
		if vl != null:
			vl.name = "TileValue"
			vl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
			var v_fs: int = (
				(12 if (compact_h or vl.text.length() >= 12) else 13)
				if (compact or compact_h)
				else (14 if vl.text.length() >= 12 else 15)
			)
			vl.add_theme_font_size_override(&"font_size", v_fs)
			_UI.apply_surface_ink(vl, &"paper", false)
	_stat_strip_grid = strip
	if _eu4_stage != null and not _eu4_stage.resized.is_connected(_sync_stat_strip_columns):
		_eu4_stage.resized.connect(_sync_stat_strip_columns)
	return strip


func _stat_strip_available_width() -> float:
	if size.x > 140.0:
		var outer_w: float = size.x
		if _works_wing_open and _wing_panel != null and _wing_panel.visible:
			outer_w = maxf(120.0, (size.x - 6.0) * (1.24 / 2.24))
		if _left_col != null and _left_col.size.x > 120.0:
			return minf(_left_col.size.x, outer_w)
		return outer_w
	if header != null and header.size.x > 120.0:
		return header.size.x
	return 380.0 if compact else 400.0


func _sync_stat_strip_columns() -> void:
	if _stat_strip_grid == null or not is_instance_valid(_stat_strip_grid):
		return
	var w: float = _stat_strip_available_width()
	if w <= 10.0:
		return
	var tile_min_w: float = float(
		_stat_strip_grid.get_meta(&"tile_min_w", _STAT_TILE_MIN_W_COMPACT if compact else _STAT_TILE_MIN_W_WIDE)
	)
	var h_sep: float = float(_stat_strip_grid.get_theme_constant(&"h_separation"))
	var needed_4: float = maxf(480.0, tile_min_w * 4.0 + h_sep * 3.0)
	var cap: int = int(floor((w + h_sep) / maxf(1.0, tile_min_w + h_sep)))
	var target_cols: int = 4 if (w >= needed_4 and cap >= 4) else (2 if cap >= 2 else 1)
	if _stat_strip_grid.columns != target_cols:
		_stat_strip_grid.columns = target_cols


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
				lines.append(
					_t("ui.province.good_main_output_units", {"p0": val_fmt, "p1": _fmt_int(int(round(units_est)))})
				)
			else:
				lines.append(_t("ui.province.good_main_output", {"p0": val_fmt}))
	var tip: Dictionary = {
		"title": _t("ui.province.main_good"),
		"fact": display_name,
		"summary": _t("ui.province.the_class_with_the_largest_potential_provinc")
	}
	if not lines.is_empty():
		tip["lines"] = lines
	return tip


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
			var rarity_txt: String = (
				loc.t("ui.province.rarity", {"p0": band * 2 - 1, "p1": band * 2})
				if loc != null
				else ("%d-%d" % [band * 2 - 1, band * 2])
			)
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
		"overview":  # the lore and the land
			if str(v.get("lore", "")) != "":
				lines.append(str(v.lore))
				lines.append("")
			lines.append("[b]%s[/b]" % loc.t("ui.province.land"))
			var land: Dictionary = v.get("land", {})
			for k in land:
				lines.append(
					"  %s  %d %%" % [str(k).replace("_", " ").capitalize(), int(round(float(land[k]) * 100.0))]
				)
			lines.append(
				(
					"  "
					+ loc.t(
						"ui.province.tiles_height",
						{
							"p0": int(v.get("tiles", 0)),
							"p1": int(float(v.get("elev_mean", 0))),
							"p2": int(float(v.get("elev_max", 0)))
						}
					)
				)
			)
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
				if p.has("id") and ids.has(str(int(p.id))):  # a known place opens its panel
					line = "[color=%s][url=%d]%s[/url][/color]" % [UiSymbols.bad_hex(true), int(p.id), line]
				else:
					var undisc_s: String = loc.t("ui.province.undiscovered") if loc != null else "Undiscovered"
					line = "[color=#624D36]%s  [%s][/color]" % [line, undisc_s]
				if bool(p.get("new", false)):
					line += "  [color=%s][b]%s[/b][/color]" % [UiSymbols.bad_hex(true), loc.t("ui.province.new")]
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
					var extra: String = (
						("  (" + loc.t("ui.province.from_the_wilds", {"p0": "%.0f" % from_wild}) + ")")
						if from_wild > 0.5
						else ""
					)
					lines.append("  %s  %.0f%s" % [good_name(str(k), loc), float(prod[k]), extra])
				var sec: Array = st.get("secondary_goods", [])
				if not sec.is_empty():
					lines.append("")
					lines.append(
						loc.t(
							"ui.province.also_known_for",
							{"p0": ", ".join(sec.map(func(g): return good_name(str(g), loc)))}
						)
					)
				lines.append("")
				lines.append("[b]%s[/b]" % loc.t("ui.province.market_access"))
				lines.append(
					(
						"  "
						+ loc.t(
							"ui.province.infrastructure_against_usage",
							{"p0": int(st.get("infrastructure", 0)), "p1": int(st.get("usage", 0))}
						)
					)
				)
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
				lines.append(
					(
						"  %s%s · %s  %s%s"
						% [
							HudReadouts.t_dyn(str(it.get("name", it.get("kind", ""))), loc),
							mult,
							loc.t("ui.province.level_d", {"p0": lv}),
							level_pips(lv),
							state_text(it, loc)
						]
					)
				)
			for i in maxi(0, cap_slots - b.size()):
				lines.append("  [i]%s[/i]" % loc.t("ui.province.empty_slot"))
			var orders: Array = v.get("orders", [])
			if not orders.is_empty():  # Stage 8: what the player could fund for their sect here
				lines.append("")
				lines.append("[b]%s[/b]" % loc.t("ui.province.fund_for_your_sect"))
				for o in orders:
					var what: String = (
						loc.t("ui.province.repair_level_d", {"p0": int(o.get("level", 1))})
						if bool(o.get("repair", false))
						else loc.t("ui.province.level_d", {"p0": int(o.get("level", 1))})
					)
					var price: String = loc.t("ui.province.linh_thach", {"p0": int(o.get("cost", 0))})
					if bool(o.get("affordable", false)):
						lines.append(
							(
								"  [color=%s][url=fund:%s]%s[/url][/color]  %s, %s — %s"
								% [
									UiSymbols.bad_hex(true),
									str(o.kind),
									loc.t("ui.province.fund"),
									HudReadouts.t_dyn(str(o.get("name", o.kind)), loc),
									what,
									price
								]
							)
						)
					else:
						lines.append(
							(
								"  [i]%s[/i]  %s, %s — %s"
								% [
									loc.t("ui.province.too_costly"),
									HudReadouts.t_dyn(str(o.get("name", o.kind)), loc),
									what,
									price
								]
							)
						)
			lines.append("")
			lines.append(
				loc.t(
					"ui.province.road_tiles_river_tiles",
					{"p0": int(v.get("road_tiles", 0)), "p1": int(v.get("river_tiles", 0))}
				)
			)
		"modifiers":
			var states: Array = st.get("states", [])
			if not states.is_empty():  # Stage 7-8: the province states (Provinces States table)
				lines.append(
					(
						"[b]%s[/b]  %s"
						% [loc.t("ui.province.state"), ", ".join(states.map(func(x): return _state_label(str(x), loc)))]
					)
				)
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


func _gp_resolve(key_or_fallback: String, fallback: String = "", params: Dictionary = {}) -> String:
	if not params.is_empty():
		var l: Loc = _loc()
		if key_or_fallback != "" and l != null and l.has_key(key_or_fallback):
			return l.t(key_or_fallback, params)
		var raw: String = fallback if fallback != "" else key_or_fallback
		return l.substitute_tokens(raw, params) if l != null else raw
	return _UI.gp_resolve(_loc(), key_or_fallback, fallback)


func _gp_display_title(gp: Dictionary) -> String:
	return _UI.gp_display_title(_loc(), gp)


func _gp_stage_pips(stage: int, max_stages: int, eff_stage: int, standing_state: String, damaged_stage: int) -> String:
	return _UI.gp_stage_pips(stage, max_stages, eff_stage, standing_state, damaged_stage)


func _gp_progress_bar(pool_lt: int, target_cost: int, patron_frac_pos: float = -1.0, a11y_name: String = "") -> Control:
	var ratio: float = clampf(float(pool_lt) / float(maxi(1, target_cost)), 0.0, 1.0)
	var trough := _UI.panel(null, null, "PoolProgressBar", true)
	trough.custom_minimum_size = Vector2(0, 12 if compact else 14)
	var tsb := _UI.sb(Color("#1B120C"), Illustrated.BRASS_DIM, 1, 2, 1.0)
	_UI.ctl(trough, {"sb": tsb, "fm": Control.FOCUS_ALL, "a11y": a11y_name})
	var pb := ProgressBar.new()
	pb.min_value = 0.0
	pb.max_value = float(maxi(1, target_cost))
	pb.value = float(clampi(pool_lt, 0, maxi(1, target_cost)))
	pb.show_percentage = false
	_UI.ctl(pb, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_EXPAND_FILL})
	var bg_sb := _UI.sb(Color("#1B120C"))
	var fg_sb := _UI.sb(Color("#C9A25A") if ratio < 1.0 else RosewoodTheme.semantic_good_bar(), Color.TRANSPARENT, 0, 1)
	pb.add_theme_stylebox_override(&"background", bg_sb)
	pb.add_theme_stylebox_override(&"fill", fg_sb)
	pb.accessibility_name = a11y_name
	trough.add_child(pb)
	if patron_frac_pos > 0.0 and patron_frac_pos < 1.0:
		var notch_host := Control.new()
		_UI.ctl(
			notch_host,
			{"mf": Control.MOUSE_FILTER_IGNORE, "sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_EXPAND_FILL}
		)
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
	var box := _UI.panel(parent, null, "ConfirmInPlace")
	var sb := Illustrated.recess(Color("#EFE2BE"), Illustrated.CINNABAR, 1, 6.0 if compact else 8.0, 3)
	_UI.ctl(box, {"sb": sb, "sfh": Control.SIZE_EXPAND_FILL})
	var col := _UI.vbox(box, 5)
	var ask := _UI.wlbl(
		col, str(_armed.get("text", "")), 13 if compact else 14, Illustrated.INK, &"", "ConfirmPrompt", true
	)
	ask.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	var row_btns := _UI.hflow(col, 8, 4)
	# Cancel-first safety (UX B1 / AC-PP-GP-03): Cancel on left receives strict initial focus.
	var cancel := _UI.btn(
		row_btns, "", cancel_inline, "Cancel", &"", Vector2(80, 32), null, false, 13 if compact else 14
	)
	cancel.text = _t("ui.dao_do.cancel")
	_UI.btn(
		row_btns,
		str(_armed.get("confirm_label", _t("ui.dao_do.confirm"))),
		_commit_confirm,
		"Confirm",
		&"CommitButton",
		Vector2(96, 32),
		null,
		false,
		13 if compact else 14
	)
	focus_later(cancel)


func _build_great_projects(v: Dictionary, box: VBoxContainer) -> void:
	var gps: Array = Array(v.get("great_projects", []))
	if gps.is_empty():
		return
	_gp_active_index = clampi(_gp_active_index, 0, gps.size() - 1)
	var scol := _UI.panel_vbox(
		box,
		Illustrated.recess(Illustrated.PAPER, Color(Illustrated.BRASS, 0.85), 1, 5.0 if compact else 6.0, 3),
		3 if compact else 4,
		"GreatProjectsSection",
		true
	)
	var hdr_row := _UI.header_meta_bar(scol, &"paper")
	hdr_row.add_theme_constant_override(&"separation", 6)
	_add_sym_icon(hdr_row, "badge_star_dao", 15)
	var gp_hdr := _UI.lbl(
		hdr_row,
		_t("ui.province.gp.section_title"),
		11 if compact else 12,
		Illustrated.GILT,
		false,
		&"RowLabel",
		"GreatProjectsHeading",
		true
	)
	_UI.apply_surface_ink(gp_hdr, &"paper", true)
	var slot_note := _UI.wlbl(
		scol, "", 10 if compact else 11, Color(Illustrated.INK, 0.78), &"", "GreatProjectsSlotNote", true
	)
	slot_note.text = _t("ui.province.gp.slot_note")
	var active_gp_v: Variant = gps[_gp_active_index]
	if active_gp_v is Dictionary:
		_build_gp_card(v, active_gp_v as Dictionary, scol, _gp_active_index, gps.size())


## Builds the EU4 circular tier medallions row (1..max_stages + golden +{R} seal) for a Great Project banner.
func _build_gp_stage_medallions(gp: Dictionary, parent: Control) -> HBoxContainer:
	var pid: String = str(gp.get("place_id", ""))
	return _UI.gp_stage_medallions(
		gp,
		parent,
		compact,
		_loc(),
		"GpStageMedallions_" + pid,
		"GpStageMedallion_%s_" % pid,
		"GpRefinementBadge_" + pid,
		_gp_work_label
	)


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
	var sub_fs: int = 11 if compact else 12
	var title_s: String = _gp_display_title(gp)
	var place_nm: String = str(gp.get("place_name", pid))
	var holder_desc: String = (
		_t("ui.province.gp.holder_unheld")
		if hkind == "unheld"
		else (_t("ui.abode.monument.holder_own_ground") if is_player_ground else holder_name)
	)
	var card := _UI.vbox(parent, 4 if compact else 5, "GreatProjectCard_" + pid, true)

	# 1. Carved 3-band Monument Frame: Top Header Bar ABOVE art -> 100% unobstructed pure artwork -> Bottom Control Bar BELOW art.
	var banner := _UI.panel(card, null, "GreatProjectBanner_" + pid, true)
	var b_edge: Color = (
		Illustrated.CINNABAR if ss == "damaged" else (Illustrated.BRASS_DIM if ss == "unpaid" else Illustrated.BRASS)
	)
	banner.add_theme_stylebox_override(&"panel", Illustrated.box(Color("#1A110B"), b_edge, 2, 0.0, 3))
	var banner_col := _UI.vbox(banner, 0, "", true)

	# Band 1 (Top Header Bar, ABOVE art): Title, < 1/N > pager, Place link, Maintenance pill, Patron seal, Access badge.
	var top_bar := _UI.panel(banner_col, null, "GpBannerHeader_" + pid, true)
	var tsb := _UI.sb(Color("#261710"), Color(b_edge, 0.85), 0, 0, 7.0 if compact else 8.0, 4.0 if compact else 5.0)
	tsb.border_width_bottom = 1
	top_bar.add_theme_stylebox_override(&"panel", tsb)
	var top_vbox := _UI.vbox(top_bar, 2 if compact else 3, "", true)
	var title_row := _UI.hbox(top_vbox, 4)
	var title_lbl := _UI.wlbl(
		title_row, title_s, 12 if compact else 13, Color("#F6EAD0"), &"HeadingLabel", "GreatProjectHeading_" + pid, true
	)
	title_lbl.focus_mode = Control.FOCUS_ALL
	title_lbl.focus_entered.connect(func(): great_project_card_focused.emit(pid))
	TooltipLayer.set_tip(title_lbl, {"title": title_s, "fact": holder_desc, "summary": place_nm})
	_gp_card_headings[pid] = title_lbl
	if gp_total > 1:
		var prev_b := _UI.btn(title_row, "<", Callable(), "GpCyclePrev", &"", Vector2(22, 22))
		prev_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_style_compact_brass_button(prev_b)
		prev_b.pressed.connect(
			func():
				_gp_active_index = (gp_idx - 1 + gp_total) % gp_total
				_pledge_open_for = ""
				_commission_open_for = ""
				_armed = {}
				_rebuild_in_place()
		)
		var cyc_l := _UI.lbl(
			title_row, "%d/%d" % [gp_idx + 1, gp_total], 11, Illustrated.BONE, false, &"", "GpCycleLabel"
		)
		cyc_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var next_b := _UI.btn(title_row, ">", Callable(), "GpCycleNext", &"", Vector2(22, 22))
		next_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_style_compact_brass_button(next_b)
		next_b.pressed.connect(
			func():
				_gp_active_index = (gp_idx + 1) % gp_total
				_pledge_open_for = ""
				_commission_open_for = ""
				_armed = {}
				_rebuild_in_place()
		)
	var meta_flow := _UI.hflow(top_vbox, 5, 2)
	meta_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var place_link := _UI.link(null, place_nm + " ›", Callable(), "GpPlaceLink_" + pid)
	for cn in [&"font_color", &"font_focus_color", &"font_pressed_color"]:
		place_link.add_theme_color_override(cn, Color("#F0CF78"))
	for cn in [&"font_hover_color", &"font_hover_pressed_color"]:
		place_link.add_theme_color_override(cn, Color("#FFF7DF"))
	_UI.ctl(place_link, {"fs": 11 if compact else 12, "sfv": Control.SIZE_SHRINK_CENTER})
	place_link.underline = LinkButton.UNDERLINE_MODE_ALWAYS
	place_link.pressed.connect(func(): open_requested.emit("place", pid, ""))
	TooltipLayer.set_tip(
		place_link, {"title": place_nm, "fact": "#%d" % cid if cid >= 0 else pid, "summary": holder_desc}
	)
	meta_flow.add_child(place_link)
	if maint == "upkept":
		var mp := _UI.icon_pill(
			meta_flow,
			"lt",
			_t("gp.maintenance.upkept"),
			Color("#5E4316"),
			Illustrated.BRASS_DIM,
			Illustrated.BONE,
			11,
			13,
			"GpMaintPill_" + pid
		)
		mp.mouse_filter = Control.MOUSE_FILTER_STOP
		TooltipLayer.set_tip(
			mp, {"title": _t("gp.maintenance.upkept"), "summary": _t("ui.province.gp.upkeep_priority_note")}
		)
	elif maint == "permanent":
		var mp := _UI.icon_pill(
			meta_flow,
			"badge_star_dao",
			_t("gp.maintenance.permanent"),
			RosewoodTheme.semantic_good_paper(),
			Illustrated.BRASS_DIM,
			Illustrated.BONE,
			11,
			13,
			"GpMaintPill_" + pid
		)
		mp.mouse_filter = Control.MOUSE_FILTER_STOP
		TooltipLayer.set_tip(
			mp, {"title": _t("gp.maintenance.permanent"), "summary": _t("ui.province.gp.upkeep_permanent")}
		)
	if is_patron:
		var pat := _UI.icon_pill(
			meta_flow,
			"badge_star_dao",
			_t("ui.province.gp.patron.badge"),
			Illustrated.CINNABAR,
			Illustrated.BRASS_DIM,
			Illustrated.BONE,
			11,
			13,
			"GpPatronSeal_" + pid
		)
		pat.mouse_filter = Control.MOUSE_FILTER_STOP
		TooltipLayer.set_tip(
			pat, {"title": _t("ui.province.gp.patron.badge"), "summary": _t("ui.province.gp.patron.tooltip")}
		)
	var acc_map: Dictionary = Dictionary(v.get("great_project_access", {}))
	var acc_d: Dictionary = Dictionary(acc_map.get(pid, {}))
	if not acc_d.is_empty() and str(acc_d.get("access_status", "")) != "":
		var acc_st: String = str(acc_d.get("access_status", ""))
		var fee: int = int(acc_d.get("access_fee", 0))
		var acc_bg: Color = (
			RosewoodTheme.semantic_bad_paper()
			if acc_st.begins_with("refused")
			else (Color("#5E4316") if acc_st == "outsider_fee" else RosewoodTheme.semantic_good_paper())
		)
		var acc_badge := _badge("✓" if not acc_st.begins_with("refused") else "✗", acc_bg, Illustrated.BONE, true)
		acc_badge.name = "GpBannerAccessBadge_" + pid
		_UI.ctl(
			acc_badge,
			{
				"sfh": Control.SIZE_SHRINK_BEGIN,
				"tip": {"title": place_nm, "summary": _gp_resolve("gp.access." + acc_st, acc_st, {"fee": _fmt_int(fee)})}
			}
		)
		meta_flow.add_child(acc_badge)

	# Band 2 (Middle Pure Artwork — 100% unobstructed panoramic painting, ZERO overlaid text/boxes/medallions/buttons!)
	var art_box := Control.new()
	art_box.name = "GpBannerArtBox_" + pid
	_UI.ctl(art_box, {"sfh": Control.SIZE_EXPAND_FILL, "min": Vector2(0, 136 if compact else 144)})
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
	_add_corner_flourishes(art_box)

	# Band 3 (Bottom Control Bar, DIRECTLY BELOW art): Circular stage medallions left + compact framed actions right (wrapping cleanly if narrow).
	var bot_bar := _UI.panel(banner_col, null, "GpBannerControls_" + pid, true)
	var bsb := _UI.sb(Color("#24160F"), Color(b_edge, 0.85), 0, 0, 7.0 if compact else 8.0, 4.0 if compact else 5.0)
	bsb.border_width_top = 1
	bot_bar.add_theme_stylebox_override(&"panel", bsb)
	var ctrl_flow := _UI.hflow(bot_bar, 6, 4)
	ctrl_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if max_stages > 0:
		var med_slot := _UI.hbox(ctrl_flow, -1, "", true)
		med_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_build_gp_stage_medallions(gp, med_slot)
	var action_stack := _UI.hbox(ctrl_flow, 4, "GpBannerActions_" + pid)
	_UI.ctl(
		action_stack,
		{
			"sfh": Control.SIZE_SHRINK_END if max_stages > 0 else Control.SIZE_EXPAND_FILL,
			"sfv": Control.SIZE_SHRINK_CENTER
		}
	)
	var jump_btn := _UI.btn(
		action_stack,
		"",
		func(): great_project_camera_jump.emit(pid),
		"GpCameraJump_" + pid,
		&"",
		Vector2(26 if compact else 28, 28 if compact else 30),
		{"title": place_nm, "summary": title_s}
	)
	_set_btn_icon(jump_btn, "zoom_fit", 15 if compact else 16, 0)
	_UI.ctl(jump_btn, {"sfv": Control.SIZE_SHRINK_CENTER, "a11y": "%s: %s" % [place_nm, title_s]})
	_style_compact_brass_button(jump_btn)

	# 2. Compact Status & Progress Strip directly below the banner
	var col := _UI.panel_vbox(
		card,
		Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 4.0 if compact else 5.0, 2),
		2 if compact else 3,
		"GpStatusStrip_" + pid,
		true
	)

	# Orthogonal State Pills + Stage Pips + Holder on one compact flow row
	var pills := _UI.hflow(col, 4, 2, "GpStatePills_" + pid)
	match ss:
		"unbuilt":
			pills.add_child(_badge("○ " + _t("gp.state.unbuilt"), Color("#2A1A12"), Illustrated.BONE, true))
		"intact":
			pills.add_child(_badge("✓ " + _t("gp.state.intact"), RosewoodTheme.semantic_good_paper(), Illustrated.BONE, true))
		"unpaid":
			var ubg: Color = RosewoodTheme.semantic_bad_paper() if unpaid_s >= maxi(1, ruin_s - 1) else Color("#5E4316")
			var up_pill := _UI.icon_pill(
				pills,
				"status_warn",
				"%s (%d/%d)" % [_t("gp.state.unpaid"), unpaid_s, ruin_s],
				ubg,
				Illustrated.BRASS_DIM,
				Illustrated.BONE,
				11,
				13,
				"GpUnpaidPill_" + pid
			)
			up_pill.mouse_filter = Control.MOUSE_FILTER_STOP
			TooltipLayer.set_tip(
				up_pill, {"title": _t("gp.state.unpaid"), "summary": _t("ui.province.gp.stage_paused_unpaid")}
			)
		"damaged":
			var dm_pill := _badge(
				"✗ %s (%s %d)" % [_t("gp.state.damaged"), _t("gp.work.stage"), damaged_s],
				RosewoodTheme.semantic_bad_paper(),
				Illustrated.BONE,
				true
			)
			dm_pill.name = "GpDamagedPill_" + pid
			TooltipLayer.set_tip(
				dm_pill,
				{"title": _t("gp.state.damaged"), "summary": _t("ui.province.gp.stage_damaged_eff", {"eff": eff_stage})}
			)
			pills.add_child(dm_pill)
	if wp == "funding":
		var f_text: String = _t("gp.work.funding")
		var f_bg: Color = Color("#1F4580")
		if wm == "stage":
			f_text = "%s %s %d" % [_t("gp.work.funding"), _t("gp.work.stage"), stage + 1]
		elif wm == "refinement":
			f_text = "%s %s +%d" % [_t("gp.work.funding"), _t("gp.work.refinement"), refinement + 1]
		elif wm == "repair":
			f_text = "%s %s" % [_t("gp.work.funding"), _t("gp.work.repair")]
			f_bg = Color("#5E4316")
		_UI.icon_pill(
			pills, "lt", f_text, f_bg, Illustrated.BRASS_DIM, Illustrated.BONE, 11, 13, "GpWorkPill_" + pid
		)
	elif wp == "building":
		var paused_u: bool = bool(gp.get("work_paused_unpaid", false)) or ss == "unpaid"
		var b_text: String = (
			("%s (%s, %d)" % [_t("gp.work.building"), _t("gp.state.unpaid"), seas_left])
			if paused_u
			else ("%s (%d)" % [_t("gp.work.building"), seas_left])
		)
		_UI.icon_pill(
			pills,
			"status_warn" if paused_u else "bubble_work",
			b_text,
			Color("#5E4316") if paused_u else RosewoodTheme.semantic_good_paper(),
			Illustrated.BRASS_DIM,
			Illustrated.BONE,
			11,
			13,
			"GpWorkPill_" + pid
		)
	if max_stages > 0:
		var stage_row := _UI.hbox(null, 4, "GpStageStrip_" + pid)
		_UI.ctl(stage_row, {"fm": Control.FOCUS_ALL, "sfv": Control.SIZE_SHRINK_CENTER})
		_UI.lbl(
			stage_row,
			_t("ui.province.gp.stage_label", {"stage": stage, "max_stages": max_stages}),
			11,
			Illustrated.INK,
			false,
			&"",
			"GpStageText_" + pid
		)
		_UI.lbl(
			stage_row,
			_gp_stage_pips(stage, max_stages, eff_stage, ss, damaged_s),
			12,
			Illustrated.GILT,
			false,
			&"",
			"GpStagePips_" + pid
		)
		if holder_desc != "":
			_UI.lbl(stage_row, "· " + holder_desc, 12, Color(Illustrated.INK, 0.78), false, &"", "GpHolderLabel_" + pid)
		pills.add_child(stage_row)

	# Shared Construction Pool (visible whenever work_phase == "funding", even if unpaid or own-ground read-only)
	if wp == "funding":
		var t_cost: int = int(gp.get("target_cost", 0))
		var p_lt: int = int(gp.get("pool_lt", 0))
		var pct: int = int(floor(float(p_lt) * 100.0 / float(maxi(1, t_cost))))
		var pool_txt: String = _t(
			"ui.province.gp.pool_progress", {"pool": _fmt_int(p_lt), "target": _fmt_int(t_cost), "pct": pct}
		)
		var patron_notch: float = -1.0
		if hkind == "sect" and not is_patron and t_cost > 0:
			var p_abs: int = int(gp.get("patron_lt_abs", 10000))
			var p_frac: float = float(gp.get("patron_threshold_frac", 0.25))
			var thr: int = mini(p_abs, int(ceil(p_frac * float(t_cost) - 1e-9)))
			patron_notch = float(thr) / float(t_cost)
		col.add_child(_gp_progress_bar(p_lt, t_cost, patron_notch, pool_txt))
		var meta_fs: int = 10 if compact else 11
		_UI.rtxt(col, _decorate_gp_line(pool_txt, meta_fs, "lt"), meta_fs, Illustrated.INK, true, "GpPoolLabel_" + pid, false, pool_txt)
		if not is_player_ground:
			var npc_alloc: int = int(gp.get("npc_alloc", 0))
			var est_s: int = int(gp.get("est_seasons_left", -1))
			var pace_txt: String = ""
			if npc_alloc > 0 and est_s >= 0:
				pace_txt = _t("ui.province.gp.holder_pace", {"alloc": _fmt_int(npc_alloc), "seasons": est_s})
			else:
				var why_p: String = _t("gp.state.unpaid") if ss == "unpaid" else _t("ui.province.gp.holder_unheld")
				pace_txt = _t("ui.province.gp.holder_pace_paused", {"reason": why_p})
			_UI.rtxt(
				col,
				_decorate_gp_line(pace_txt, meta_fs, "lt" if npc_alloc > 0 else "sym_time", true),
				meta_fs,
				Color(Illustrated.INK, 0.84),
				true,
				"GpHolderPace_" + pid,
				false,
				pace_txt
			)
			var p_tot: int = int(gp.get("player_pledged_total", 0))
			var p_stg: int = int(gp.get("player_pledged_stage", 0))
			var pledges_txt: String = _t(
				"ui.province.gp.pledge.your_total", {"total": _fmt_int(p_tot), "stage": _fmt_int(p_stg)}
			)
			_UI.rtxt(
				col,
				_decorate_gp_line(pledges_txt, meta_fs, "lt"),
				meta_fs,
				Illustrated.INK,
				true,
				"GpYourPledges_" + pid,
				false,
				pledges_txt
			)
			if hkind == "sect":
				var ptr_txt: String = ""
				var ptr_bb: String = ""
				var ptr_col: Color = Illustrated.GILT
				if is_patron:
					ptr_txt = _t("ui.province.gp.patron.earned")
					ptr_bb = "%s %s" % [UiSymbols.bb("badge_star_dao", UiSymbols.icon_px(meta_fs)), UiSymbols.escape_bbcode(ptr_txt)]
					ptr_col = Illustrated.CINNABAR
				else:
					ptr_txt = _t(
						"ui.province.gp.patron.tracker", {"needed": _fmt_int(int(gp.get("patron_needed_lt", 0)))}
					)
					ptr_bb = _decorate_gp_line(ptr_txt, meta_fs, "lt")
				var ptr_rt: RichTextLabel = _UI.rtxt(
					col, ptr_bb, meta_fs, ptr_col, true, "GpPatronTracker_" + pid, false, ptr_txt
				)
				ptr_rt.mouse_filter = Control.MOUSE_FILTER_STOP
				ptr_rt.focus_mode = Control.FOCUS_ALL
				TooltipLayer.set_tip(
					ptr_rt,
					{"title": _t("ui.province.gp.patron.badge"), "summary": _t("ui.province.gp.patron.tooltip")}
				)
			if p_stg > 0:
				_UI.wlbl(col, _t("ui.province.gp.pledge.survives_note"), 10, Color(Illustrated.INK, 0.75))

	# Standing state notices, levers, perk, upkeep & D4/D7 concise note
	if ss == "unpaid":
		_UI.warn_banner(col, _t("ui.province.gp.stage_paused_unpaid"), sub_fs, "GpUnpaidNotice_" + pid)
	elif ss == "damaged":
		_UI.warn_banner(col, _t("ui.province.gp.stage_damaged_eff", {"eff": eff_stage}), sub_fs, "GpDamagedNotice_" + pid)
	for raw_lv in Array(gp.get("lever_breakdowns", [])):
		if not (raw_lv is Dictionary):
			continue
		var lv_d: Dictionary = raw_lv as Dictionary
		var lv_lbl_s: String = _gp_resolve(str(lv_d.get("label_key", "")), str(lv_d.get("label", "")))
		var lv_val_s: String = str(lv_d.get("value_text", ""))
		var lv_txt: String = ("%s: %s" % [lv_lbl_s, lv_val_s]) if lv_val_s != "" else lv_lbl_s
		var lv_row: RichTextLabel = _UI.rtxt(
			col, _decorate_gp_line(lv_txt, sub_fs, "sym_qi"), sub_fs, Illustrated.INK, true, "", false, lv_txt
		)
		lv_row.mouse_filter = Control.MOUSE_FILTER_STOP
		lv_row.focus_mode = Control.FOCUS_ALL
		var bd_src: Variant = lv_d.get("breakdown", lv_d)
		TooltipLayer.set_tip(lv_row, structured_breakdown_tip(lv_lbl_s, bd_src, "", _loc()))
	if kind_s != "":
		var perk_nm: String = _gp_resolve(str(gp.get("perk_name", "gp.kind.%s.perk_name" % kind_s)), kind_s)
		var perk_desc: String = _gp_resolve(str(gp.get("perk_desc", "gp.kind.%s.perk_desc" % kind_s)), "")
		var perk_unlocked: bool = bool(gp.get("perk_unlocked", false))
		var perk_plain: String = ""
		var perk_bb: String = ""
		var perk_col: Color = Color(Illustrated.INK, 0.82)
		var perk_px: int = UiSymbols.icon_px(sub_fs)
		if perk_unlocked:
			perk_plain = "%s — %s" % [perk_nm, perk_desc]
			perk_bb = "%s %s" % [UiSymbols.bb("badge_star_dao", perk_px), UiSymbols.escape_bbcode(perk_plain)]
			perk_col = RosewoodTheme.semantic_good_paper()
		else:
			perk_plain = _t("ui.province.gp.perk_locked", {"max_stages": max_stages, "perk_name": perk_nm})
			perk_bb = "%s %s" % [UiSymbols.bb("badge_lock_brass", perk_px), UiSymbols.escape_bbcode(perk_plain)]
		var perk_rt: RichTextLabel = _UI.rtxt(
			col, perk_bb, sub_fs, perk_col, true, "GpPerkLine_" + pid, false, perk_plain
		)
		perk_rt.mouse_filter = Control.MOUSE_FILTER_STOP
		perk_rt.focus_mode = Control.FOCUS_ALL
		TooltipLayer.set_tip(
			perk_rt, structured_breakdown_tip(perk_nm, gp.get("perk_breakdown", {}), perk_desc, _loc())
		)
		if stage >= 1 or maint != "":
			var up_txt: String = ""
			var up_tip: Dictionary = {}
			if maint == "upkept":
				var up_tot: int = int(gp.get("upkeep_season", 0))
				if is_player_ground:
					var earth_pct: int = _gp_earth_discount_pct(gp)
					up_txt = _t(
						"ui.abode.monument.upkeep_earth_line", {"upkeep": _fmt_int(up_tot), "earth_pct": earth_pct}
					)
				else:
					up_txt = _t(
						"ui.province.gp.upkeep_line",
						{
							"total": _fmt_int(up_tot),
							"cash": _fmt_int(int(gp.get("upkeep_cash", 0))),
							"kind": _fmt_int(int(gp.get("upkeep_kind", 0)))
						}
					)
				up_tip = structured_breakdown_tip(
					_t("gp.maintenance.upkept"),
					gp.get("upkeep_breakdown", {}),
					_t("ui.province.gp.upkeep_priority_note"),
					_loc()
				)
			else:
				up_txt = _t("ui.province.gp.upkeep_permanent")
				up_tip = {"title": _t("gp.maintenance.permanent"), "summary": _t("ui.province.gp.upkeep_permanent")}
			var up_rt: RichTextLabel = _UI.rtxt(
				col,
				_decorate_gp_line(up_txt, sub_fs, "lt" if maint == "upkept" else "sym_check_ok", true),
				sub_fs,
				Illustrated.INK,
				true,
				"GpUpkeepLine_" + pid,
				false,
				up_txt
			)
			up_rt.mouse_filter = Control.MOUSE_FILTER_STOP
			up_rt.focus_mode = Control.FOCUS_ALL
			TooltipLayer.set_tip(up_rt, up_tip)
		if stage >= 1 or wp != "idle":
			_UI.wlbl(
				col, _t("ui.province.gp.lag_note"), 10, Color(Illustrated.INK, 0.74), &"", "GpLagNote_" + pid, true
			)

	# 3. Right-edge action buttons + Expandable Inline Drawer (below progress strip, hidden until clicked)
	if is_player_ground:
		# UX B2 Option A: Phase-2 Own-Ground strictly read-only -> [Open Abode Monument ›]
		var open_ab := _UI.btn(
			action_stack,
			_t("ui.province.gp.open_abode_monument"),
			Callable(),
			"GpOpenAbodeMonument_" + pid,
			&"CommitButton",
			Vector2(82, 30),
			null,
			false,
			11 if compact else 12
		)
		open_ab.accessibility_name = open_ab.text
		open_ab.pressed.connect(
			func():
				open_abode_monument_requested.emit()
				open_requested.emit("abode", "", "monument")
		)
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
	var can_pledge: bool = (
		bool(gp.get("can_pledge", false)) and not look_locked and max_allowed >= min_allowed and min_allowed > 0
	)
	var refusal_key: String = str(gp.get("pledge_refusal_reason", ""))
	if look_locked:
		refusal_key = "gp.refusal.look_only_lock"
	elif not can_pledge and refusal_key == "" and player_lt < min_allowed:
		refusal_key = "gp.refusal.insufficient_stones"
	var sub_fs: int = 11 if compact else 12
	var is_open: bool = _pledge_open_for == pid and can_pledge
	var pbtn := _UI.btn(
		null,
		_t("ui.province.gp.pledge.btn"),
		Callable(),
		"GpPledgeToggle_" + pid,
		&"",
		Vector2(78 if compact else 88, 30),
		null,
		not can_pledge,
		sub_fs
	)
	if can_pledge:
		pbtn.theme_type_variation = &"CommitButton"
	else:
		_style_compact_brass_button(pbtn)
	if refusal_key != "":
		var rtxt: String = _gp_resolve(refusal_key, refusal_key)
		_UI.ctl(
			pbtn,
			{
				"a11y": "%s: %s" % [_t("ui.province.gp.pledge.btn"), rtxt],
				"tip": {"title": _t("ui.province.gp.pledge.btn"), "summary": rtxt}
			}
		)
	else:
		pbtn.accessibility_name = _t("ui.province.gp.pledge.btn")
	pbtn.pressed.connect(
		func():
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
			_rebuild_in_place()
	)
	_gp_trigger_btns["pledge:" + pid] = pbtn
	action_stack.add_child(pbtn)
	if look_locked:
		var lb: PanelContainer = lock_badge(
			{"title": _t("ui.province.gp.pledge.btn"), "summary": _t("gp.refusal.look_only_lock")}, _loc()
		)
		action_stack.add_child(lb)
		pbtn.set_meta(&"lock_badge", lb)
	elif not can_pledge and refusal_key != "":
		_UI.wlbl(
			drawer_parent,
			_gp_resolve(refusal_key, refusal_key),
			11,
			Illustrated.CINNABAR,
			&"",
			"GpPledgeRefusal_" + pid,
			true
		)
	if not is_open:
		return
	var cur_amt: int = clampi(int(_pledge_amounts.get(pid, min_allowed)), min_allowed, max_allowed)
	_pledge_amounts[pid] = cur_amt
	var dcol := _UI.panel_vbox(
		drawer_parent,
		Illustrated.recess(Color("#EDE1BE"), Illustrated.BRASS, 1, 6.0 if compact else 7.0, 3),
		4,
		"GpPledgeStepper_" + pid,
		true
	)

	# SpinBox row with explicit >= 32x32 [-] / [+] buttons & IME-safe LineEdit (context_menu_enabled = false)
	var spin_row := _UI.hbox(dcol, 4)
	var minus_btn := _UI.btn(spin_row, "−", Callable(), "GpPledgeMinus_" + pid, &"", Vector2(32, 32))
	var spin := SpinBox.new()
	spin.name = "GpPledgeSpin_" + pid
	spin.min_value = float(min_allowed)
	spin.max_value = float(max_allowed)
	spin.step = 1.0
	spin.rounded = true
	spin.value = float(cur_amt)
	_UI.ctl(spin, {"min": Vector2(90, 32), "sfh": Control.SIZE_EXPAND_FILL})
	var sle: LineEdit = spin.get_line_edit()
	if sle != null:
		sle.context_menu_enabled = false
		sle.add_theme_color_override(&"font_color", Illustrated.INK)
		sle.add_theme_color_override(&"font_uneditable_color", Color("#4A3A2A"))
	spin_row.add_child(spin)
	var plus_btn := _UI.btn(spin_row, "+", Callable(), "GpPledgePlus_" + pid, &"", Vector2(32, 32))

	# Preset Chips (HFlowContainer, >= 32x32)
	var presets := _UI.hflow(dcol, 4, 4, "GpPledgePresets_" + pid)
	_UI.btn(
		presets,
		_t("ui.province.gp.pledge.preset_min"),
		func(): spin.value = float(min_allowed),
		"GpPresetMin_" + pid,
		&"",
		Vector2(44, 32),
		null,
		false,
		sub_fs
	)
	if hkind == "sect":
		var patron_needed: int = int(gp.get("patron_needed_lt", 0))
		var p_pat := _UI.btn(
			null,
			_t("ui.province.gp.pledge.preset_patron"),
			Callable(),
			"GpPresetPatron_" + pid,
			&"",
			Vector2(54, 32),
			null,
			false,
			sub_fs
		)
		var pat_ok: bool = (
			(not is_patron) and patron_needed > 0 and patron_needed <= player_lt and patron_needed <= rem_lt
		)
		p_pat.disabled = not pat_ok
		if is_patron:
			TooltipLayer.set_tip(
				p_pat,
				{"title": _t("ui.province.gp.pledge.preset_patron"), "summary": _t("ui.province.gp.patron.earned")}
			)
		elif patron_needed > player_lt:
			TooltipLayer.set_tip(
				p_pat,
				{"title": _t("ui.province.gp.pledge.preset_patron"), "summary": _t("gp.refusal.insufficient_stones")}
			)
		elif patron_needed > rem_lt:
			TooltipLayer.set_tip(
				p_pat,
				{"title": _t("ui.province.gp.pledge.preset_patron"), "summary": _t("gp.refusal.exceeds_remaining")}
			)
		p_pat.pressed.connect(func(): spin.value = float(clampi(patron_needed, min_allowed, max_allowed)))
		presets.add_child(p_pat)
	var v25: int = clampi(int(ceil(0.25 * float(rem_lt))), min_allowed, max_allowed)
	_UI.btn(
		presets,
		_t("ui.province.gp.pledge.preset_25"),
		func(): spin.value = float(v25),
		"GpPreset25_" + pid,
		&"",
		Vector2(44, 32),
		null,
		false,
		sub_fs
	)
	var v50: int = clampi(int(ceil(0.50 * float(rem_lt))), min_allowed, max_allowed)
	_UI.btn(
		presets,
		_t("ui.province.gp.pledge.preset_50"),
		func(): spin.value = float(v50),
		"GpPreset50_" + pid,
		&"",
		Vector2(44, 32),
		null,
		false,
		sub_fs
	)
	var p_fin := _UI.btn(
		null,
		_t("ui.province.gp.pledge.preset_finish"),
		Callable(),
		"GpPresetFinish_" + pid,
		&"",
		Vector2(68, 32),
		null,
		false,
		sub_fs
	)
	var can_finish: bool = player_lt >= rem_lt
	p_fin.disabled = not can_finish
	if not can_finish:
		TooltipLayer.set_tip(
			p_fin, {"title": _t("ui.province.gp.pledge.preset_finish"), "summary": _t("gp.refusal.insufficient_stones")}
		)
	p_fin.pressed.connect(func(): spin.value = float(rem_lt))
	presets.add_child(p_fin)

	# Live Preview Labels (in-place <= 16 ms update without rebuilding the window)
	var cost_lbl := _UI.wlbl(dcol, "", sub_fs, Illustrated.INK, &"", "GpPreviewCost_" + pid)
	var cp_lbl := _UI.wlbl(dcol, "", sub_fs, Illustrated.INK, &"", "GpPreviewCp_" + pid)
	var st_lbl := _UI.wlbl(dcol, "", sub_fs, Illustrated.INK, &"", "GpPreviewSt_" + pid)
	var pat_callout := _UI.wlbl(dcol, "", sub_fs, Illustrated.CINNABAR, &"", "GpPreviewPatron_" + pid)
	pat_callout.accessibility_live = AccessibilityServer.LIVE_POLITE
	var fill_lbl := _UI.wlbl(dcol, "", sub_fs, RosewoodTheme.semantic_good_paper(), &"", "GpPreviewFill_" + pid)
	var arm_btn: Button = null
	var pledge_confirm_key: String = "gp_pledge:" + pid
	if str(_armed.get("key", "")) == pledge_confirm_key:
		_build_confirm_in_place(dcol)
	else:
		arm_btn = _UI.btn(
			dcol, "", Callable(), "GpPledgeArm_" + pid, &"CommitButton", Vector2(0, 32), null, false, sub_fs
		)
		arm_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var proj_title: String = _gp_display_title(gp)
		arm_btn.pressed.connect(
			func():
				var amt_now: int = clampi(int(round(spin.value)), min_allowed, max_allowed)
				_pledge_amounts[pid] = amt_now
				_arm_confirm(
					{
						"key": pledge_confirm_key,
						"action": "pledge_great_project",
						"args": [pid, amt_now],
						"text":
						_t(
							"ui.province.gp.pledge.confirm_prompt", {"amount": _fmt_int(amt_now), "project": proj_title}
						),
						"confirm_label": _t("ui.province.gp.pledge.confirm_btn"),
						"return_key": "pledge_arm:" + pid,
					}
				)
		)
		_gp_trigger_btns["pledge_arm:" + pid] = arm_btn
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
		cp_lbl.text = (
			_t("ui.province.gp.pledge.cp_member", {"cp": _fmt_int(int(floor(float(amt) * cp_per_lt)))})
			if is_own_sect
			else _t("ui.province.gp.pledge.cp_non_member")
		)
		if hkind == "sect":
			var raw_pts: int = int(floor(float(amt) / float(st_unit)))
			var eff_raw: int = mini(raw_pts, maxi(0, st_cap - st_used))
			var dim: float = maxf(0.0, 1.0 - maxf(0.0, player_st) / 100.0)
			var st_gain: float = float(eff_raw) * dim
			st_lbl.text = _t(
				"ui.province.gp.pledge.st_gain",
				{"st": _loc().fmt.format_decimal(st_gain, 1), "holder": holder_name, "used": st_used, "cap": st_cap}
			)
			st_lbl.add_theme_color_override(
				&"font_color", Color("#6E4600") if raw_pts > maxi(0, st_cap - st_used) else Illustrated.INK
			)
		else:
			st_lbl.text = _t("ui.province.gp.pledge.st_unheld")
		var grants_patron: bool = false
		if hkind == "sect" and not is_patron:
			var thr_stage: int = int(ceil(patron_frac * float(target_cost) - 1e-9)) if target_cost > 0 else patron_abs
			grants_patron = (pledged_total + amt >= patron_abs) or (pledged_stage + amt >= thr_stage)
		pat_callout.visible = grants_patron
		if grants_patron:
			pat_callout.text = _t("ui.province.gp.patron.grants")
		fill_lbl.visible = amt >= rem_lt
		if fill_lbl.visible:
			fill_lbl.text = _t("ui.province.gp.pledge.fills_pool", {"seasons": build_seas})
		if arm_btn != null and is_instance_valid(arm_btn):
			arm_btn.text = _t("ui.abode.monument.btn_pledge", {"amount": _fmt_int(amt)})
	refresh_preview.call(float(cur_amt))
	spin.value_changed.connect(refresh_preview)
	minus_btn.pressed.connect(
		func():
			var delta: int = 1000 if Input.is_key_pressed(KEY_SHIFT) else 100
			spin.value = float(clampi(int(round(spin.value)) - delta, min_allowed, max_allowed))
	)
	plus_btn.pressed.connect(
		func():
			var delta: int = 1000 if Input.is_key_pressed(KEY_SHIFT) else 100
			spin.value = float(clampi(int(round(spin.value)) + delta, min_allowed, max_allowed))
	)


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
		var cbtn := _UI.btn(
			null,
			_t("ui.province.gp.work_start.commission"),
			Callable(),
			"GpCommissionToggle_" + pid,
			&"",
			Vector2(84 if compact else 96, 30),
			null,
			not can_start,
			sub_fs
		)
		if can_start:
			cbtn.theme_type_variation = &"CommitButton"
		else:
			_style_compact_brass_button(cbtn)
		if refusal_key != "":
			var rtxt: String = _gp_resolve(refusal_key, refusal_key)
			_UI.ctl(
				cbtn,
				{
					"a11y": "%s: %s" % [_t("ui.province.gp.work_start.commission"), rtxt],
					"tip": {"title": _t("ui.province.gp.work_start.commission"), "summary": rtxt}
				}
			)
		cbtn.pressed.connect(
			func():
				_commission_open_for = "" if _commission_open_for == pid else pid
				_pledge_open_for = ""
				_armed = {}
				_rebuild_in_place()
		)
		_gp_trigger_btns["work:" + pid] = cbtn
		action_stack.add_child(cbtn)
		if look_locked or prov_busy:
			var lb: PanelContainer = lock_badge(
				{"title": _t("ui.province.gp.work_start.commission"), "summary": _gp_resolve(refusal_key, refusal_key)},
				_loc()
			)
			action_stack.add_child(lb)
			cbtn.set_meta(&"lock_badge", lb)
		if not can_start and refusal_key != "":
			_UI.wlbl(
				drawer_parent,
				_gp_resolve(refusal_key, refusal_key),
				11,
				Illustrated.CINNABAR,
				&"",
				"GpWorkRefusal_" + pid
			)
		if is_open:
			var picker := _UI.vbox(drawer_parent, 5, "GpCommissionPicker_" + pid)
			for raw_c in candidates:
				if not (raw_c is Dictionary):
					continue
				var cd: Dictionary = raw_c as Dictionary
				var ck: String = str(cd.get("kind", ""))
				var cname: String = _gp_display_title(cd)
				var ccost: int = int(cd.get("stage1_cost", 0))
				var cseas: int = int(cd.get("stage1_seasons", 1))
				var ccol := _UI.panel_vbox(
					picker,
					Illustrated.recess(Color("#EDE1BE"), Illustrated.BRASS_DIM, 1, 5.0, 2),
					3,
					"GpCandidate_" + ck
				)
				var crow := _UI.hbox(ccol, 6)
				var ctex: Texture2D = great_project_banner_texture(ck, 1, "intact")
				var has_cbanner: bool = ctex != null
				if ctex == null:
					ctex = UiSymbols.tex("gp:" + ck)
				if ctex != null:
					_art_socket(
						crow,
						ctex,
						Vector2(44, 30) if has_cbanner else Vector2(28, 28),
						"GpCandidateThumb_" + ck,
						has_cbanner,
						Illustrated.BRASS_DIM
					)
				var clbl := _UI.wlbl(
					crow,
					(
						"%s · %s · %s LT (%d)"
						% [
							cname,
							_gp_maintenance_label(str(cd.get("maintenance", "permanent"))),
							_fmt_int(ccost),
							cseas
						]
					),
					sub_fs,
					Illustrated.INK,
					&"",
					"",
					true
				)
				_UI.ctl(
					clbl,
					{
						"fm": Control.FOCUS_ALL,
						"tip":
						structured_breakdown_tip(
							cname, cd.get("cost_breakdown", {}), _gp_resolve(str(cd.get("perk_desc", "")), ""), _loc()
						)
					}
				)
				var ckey: String = "gp_work:%s:stage:%s" % [pid, ck]
				if str(_armed.get("key", "")) == ckey:
					_build_confirm_in_place(ccol)
				else:
					var pick_btn := _UI.btn(
						ccol,
						_t("ui.province.gp.work_start.commission"),
						Callable(),
						"GpPickKind_" + ck,
						&"",
						Vector2(0, 32),
						null,
						false,
						sub_fs
					)
					pick_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
					(
						pick_btn
						. pressed
						. connect(
							(
								_arm_confirm
								. bind(
									{
										"key": ckey,
										"action": "start_great_project_work",
										"args": [pid, "stage", ck],
										"text":
										_t(
											"ui.province.gp.work_start.confirm_prompt",
											{"project": cname, "cost": _fmt_int(ccost), "seasons": cseas}
										),
										"confirm_label": _t("ui.dao_do.confirm"),
										"return_key": ckey,
									}
								)
							)
						)
					)
					_gp_trigger_btns[ckey] = pick_btn
		return

	# Existing monument: Start Next Stage / Start Refinement / Open Repair -> canonical 3-arg start_great_project_work
	var mode_d: Dictionary = modes[0] as Dictionary if not modes.is_empty() and modes[0] is Dictionary else {}
	var wmode: String = str(
		mode_d.get("work_mode", "repair" if ss == "damaged" else ("stage" if stage < max_stages else "refinement"))
	)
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
	var wbtn := _UI.btn(
		null,
		btn_label,
		Callable(),
		"GpStartWork_" + pid,
		&"",
		Vector2(84 if compact else 96, 30),
		null,
		not can_start,
		sub_fs
	)
	if can_start:
		wbtn.theme_type_variation = &"CommitButton"
	else:
		_style_compact_brass_button(wbtn)
	var bd_tip: Dictionary = structured_breakdown_tip(
		btn_label, mode_d.get("cost_breakdown", {}), _gp_resolve(refusal_key, "") if refusal_key != "" else "", _loc()
	)
	TooltipLayer.set_tip(wbtn, bd_tip)
	(
		wbtn
		. pressed
		. connect(
			(
				_arm_confirm
				. bind(
					{
						"key": wkey,
						"action": "start_great_project_work",
						"args": [pid, wmode, kind_s],
						"text":
						_t(
							"ui.province.gp.work_start.confirm_prompt",
							{"project": _gp_display_title(gp), "cost": _fmt_int(tcost), "seasons": tseas}
						),
						"confirm_label": _t("ui.dao_do.confirm"),
						"return_key": "work:" + pid,
					}
				)
			)
		)
	)
	_gp_trigger_btns["work:" + pid] = wbtn
	action_stack.add_child(wbtn)
	if look_locked or prov_busy:
		var lb: PanelContainer = lock_badge(
			{"title": btn_label, "summary": _gp_resolve(refusal_key, refusal_key)}, _loc()
		)
		action_stack.add_child(lb)
		wbtn.set_meta(&"lock_badge", lb)
	if str(_armed.get("key", "")) == wkey:
		_build_confirm_in_place(drawer_parent)
	elif not can_start and refusal_key != "":
		_UI.wlbl(
			drawer_parent, _gp_resolve(refusal_key, refusal_key), 11, Illustrated.CINNABAR, &"", "GpWorkRefusal_" + pid
		)


func _build_place_perk_banner(v: Dictionary, pid: String, parent: Control) -> void:
	var access_map: Dictionary = Dictionary(v.get("great_project_access", {}))
	var acc: Dictionary = Dictionary(access_map.get(pid, {}))
	var sub_fs: int = 12 if compact else 13
	if acc.is_empty():
		# Check if a completed intact passive landmark stands at pid in great_projects
		for raw_gp in Array(v.get("great_projects", [])):
			if raw_gp is Dictionary:
				var gp: Dictionary = raw_gp as Dictionary
				if (
					str(gp.get("place_id", "")) == pid
					and bool(gp.get("perk_unlocked", false))
					and str(gp.get("standing_state", "")) == "intact"
				):
					var pcol := _UI.panel_vbox(
						parent,
						Illustrated.recess(Color("#EFE2BE"), Illustrated.BRASS_DIM, 1, 5.0, 2),
						3,
						"GpPerkBanner_" + pid
					)
					var pill := _badge(
						"✓ " + _t("ui.province.gp.perk_passive_free"), RosewoodTheme.semantic_good_paper(), Illustrated.BONE, compact
					)
					pill.name = "GpPassivePerkPill_" + pid
					pcol.add_child(pill)
					var pnm: String = _gp_resolve(str(gp.get("perk_name", "")), "")
					var pdesc: String = _gp_resolve(str(gp.get("perk_desc", "")), "")
					_UI.ctl(
						_UI.wlbl(pcol, "%s — %s" % [pnm, pdesc], sub_fs, Illustrated.INK),
						{
							"fm": Control.FOCUS_ALL,
							"tip": structured_breakdown_tip(pnm, gp.get("perk_breakdown", {}), pdesc, _loc())
						}
					)
					return
		return
	if not bool(acc.get("perk_active", false)) and str(acc.get("access_status", "")) == "":
		return
	var bcol := _UI.panel_vbox(
		parent,
		Illustrated.recess(Color("#EFE2BE"), Illustrated.BRASS, 1, 6.0 if compact else 7.0, 3),
		4,
		"GpPerkBanner_" + pid,
		true
	)
	var perk_nm: String = _gp_resolve(str(acc.get("perk_name", "")), str(acc.get("kind", "")))
	var perk_desc: String = _gp_resolve(str(acc.get("perk_desc", "")), "")
	var has_active: bool = bool(acc.get("has_active_perk", false))
	if not has_active:
		var ppill := _badge("✓ " + _t("ui.province.gp.perk_passive_free"), RosewoodTheme.semantic_good_paper(), Illustrated.BONE, compact)
		ppill.name = "GpPassivePerkPill_" + pid
		bcol.add_child(ppill)
		var pprow := _UI.hbox(bcol, 5)
		_add_sym_icon(pprow, "badge_star_dao", 14)
		_UI.ctl(
			_UI.wlbl(pprow, "%s — %s" % [perk_nm, perk_desc], sub_fs, Illustrated.INK, &"", "", true),
			{
				"fm": Control.FOCUS_ALL,
				"tip": structured_breakdown_tip(perk_nm, acc.get("perk_breakdown", {}), perk_desc, _loc())
			}
		)
		return

	# Active Signature Landmark Perk Banner
	var arow := _UI.hbox(bcol, 5)
	_add_sym_icon(arow, "badge_star_dao", 15)
	_UI.ctl(
		_UI.wlbl(arow, perk_nm, 13 if compact else 14, Illustrated.INK, &"", "", true),
		{
			"fm": Control.FOCUS_ALL,
			"tip": structured_breakdown_tip(perk_nm, acc.get("perk_breakdown", {}), perk_desc, _loc())
		}
	)
	var fee: int = int(acc.get("access_fee", 0))
	var status: String = str(acc.get("access_status", ""))
	var pill_text: String = ""
	var pill_sym: String = ""
	var pill_bg: Color = RosewoodTheme.semantic_good_paper()
	var pill_tip: Variant = structured_breakdown_tip(perk_nm, acc.get("fee_breakdown", {}), perk_desc, _loc())
	match status:
		"free_member":
			pill_text = "✓ " + _t("gp.access.free_member")
			pill_bg = RosewoodTheme.semantic_good_paper()
		"free_patron":
			pill_text = _t("gp.access.free_patron")
			pill_sym = "badge_star_dao"
			pill_bg = Illustrated.CINNABAR
			pill_tip = {"title": _t("gp.access.free_patron"), "summary": _t("ui.province.gp.patron.tooltip")}
		"free_unheld":
			pill_text = "✓ " + _t("gp.access.free_unheld")
			pill_bg = RosewoodTheme.semantic_good_paper()
		"free_honored":
			pill_text = "✓ " + _t("gp.access.free_honored")
			pill_bg = RosewoodTheme.semantic_good_paper()
		"outsider_fee":
			pill_text = _t("gp.access.outsider_fee", {"fee": _fmt_int(fee)})
			pill_sym = "lt"
			pill_bg = Color("#5E4316")
		"refused_closed":
			pill_text = "✗ " + _t("gp.access.refused_closed")
			pill_bg = RosewoodTheme.semantic_bad_paper()
			pill_tip = {"title": _t("gp.access.refused_closed"), "summary": _t("gp.refusal.sect_closed")}
		"refused_hostile":
			pill_text = "✗ " + _t("gp.access.refused_hostile")
			pill_bg = RosewoodTheme.semantic_bad_paper()
			pill_tip = {"title": _t("gp.access.refused_hostile"), "summary": _t("gp.refusal.hostile_or_war")}
	if pill_text != "":
		var pill_flow := _UI.hflow(bcol, 5, 3)
		var apill: PanelContainer
		if pill_sym != "":
			apill = _UI.icon_pill(
				pill_flow,
				pill_sym,
				pill_text,
				pill_bg,
				Illustrated.BRASS_DIM,
				Illustrated.BONE,
				12,
				13,
				"GpAccessPill_" + pid
			)
			apill.mouse_filter = Control.MOUSE_FILTER_STOP
		else:
			apill = _badge(pill_text, pill_bg, Illustrated.BONE, compact)
			apill.name = "GpAccessPill_" + pid
			pill_flow.add_child(apill)
		_UI.ctl(apill, {"fm": Control.FOCUS_ALL, "tip": pill_tip})
	_UI.wlbl(bcol, perk_desc, 12 if compact else 13, Color(Illustrated.INK, 0.88))
	var cadence: String = str(acc.get("perk_cadence", ""))
	if cadence == "per_use":
		_UI.wlbl(
			bcol, _t("ui.province.gp.access.per_use_note"), 12, Color(Illustrated.INK, 0.80), &"", "GpPerUseNote_" + pid
		)
	elif cadence in ["per_season", "yearly_array", "seasonal"]:
		var pass_on: bool = bool(acc.get("pass_enabled", false))
		var can_tog: bool = bool(acc.get("can_toggle", false)) and not locked
		var tog_ref: String = "gp.refusal.look_only_lock" if locked else str(acc.get("toggle_refusal_reason", ""))
		var akey: String = "gp_access:" + pid
		if str(_armed.get("key", "")) == akey:
			_build_confirm_in_place(bcol)
		else:
			var trow := _UI.hbox(bcol, 6)
			var tbtn := _UI.btn(null, "", Callable(), "GpPassToggle_" + pid, &"", Vector2(0, 32), null, false, sub_fs)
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
			tbtn.pressed.connect(
				func():
					if pass_on:
						action_requested.emit("toggle_great_project_access", [pid, false])
					elif fee > 0:
						_arm_confirm(
							{
								"key": akey,
								"action": "toggle_great_project_access",
								"args": [pid, true],
								"text":
								_t(
									"ui.province.gp.access.confirm_pass",
									{"perk": perk_nm, "fee": _fmt_int(fee), "holder": holder_nm}
								),
								"confirm_label": _t("ui.dao_do.confirm"),
								"return_key": akey
							}
						)
					else:
						action_requested.emit("toggle_great_project_access", [pid, true])
			)
			_gp_trigger_btns[akey] = tbtn
			trow.add_child(tbtn)
			if locked:
				var lb: PanelContainer = lock_badge(
					{"title": tbtn.text, "summary": _t("gp.refusal.look_only_lock")}, _loc()
				)
				trow.add_child(lb)
				tbtn.set_meta(&"lock_badge", lb)
		# Inline zero-debt auto-pause disclosure (UX R7 — always printed beneath the toggle, never hover-only)
		_UI.wlbl(
			bcol,
			_t("ui.province.gp.access.auto_pause_note"),
			11 if compact else 12,
			Color(Illustrated.INK, 0.80),
			&"",
			"GpAutoPauseNote_" + pid,
			true
		)
		if bool(acc.get("auto_paused", false)):
			var ap_reason_k: String = str(acc.get("auto_pause_reason", ""))
			var ap_banner: PanelContainer = _UI.warn_banner(
				bcol,
				_t("ui.province.gp.access.auto_pause_banner", {"reason": _gp_resolve(ap_reason_k, ap_reason_k)}),
				sub_fs,
				"GpAutoPauseBanner_" + pid
			)
			ap_banner.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
