class_name MapContextMenu
extends Control
## Rosewood & Brass side-of-cursor context menu for right-clicking the continent map (Place / Country / Province / Tile).
## Pure presentation widget: zero gameplay state, zero WorldDB access (ADR-0006), zero built-in Godot `tooltip_text`
## (all tooltips route through [TooltipLayer], ADR-0005), full keyboard navigation (Up/Down/Enter/Space/Esc),
## viewport-clamped positioning with edge flipping, and zero orphan nodes on close or teardown.

const _UI := preload("res://src/ui/windows/window_ui_helpers.gd")

const CARD_BG := Color("#2A1F18")
const HEADER_BG := Color("#24150E")
const ROW_BG := Color("#32241B")
const ROW_HOVER_BG := Color("#453022")
const ROW_PRESS_BG := Color("#1C130E")
const ROW_DISABLED_BG := Color("#231913")
const TAG_BG := Color("#1B120D")
const TAG_BORDER := Color("#9A7B43")
const TAG_TEXT := Color("#E6C882")
const PLACE_TAG_BG := Color("#3E1A16")
const PLACE_TAG_BORDER := Color("#C97B5A")
const PLACE_TAG_TEXT := Color("#F7D4B6")
const COUNTRY_TAG_BG := Color("#352714")
const COUNTRY_TAG_BORDER := Color("#D8B05B")
const COUNTRY_TAG_TEXT := Color("#F7E0A3")
const PROVINCE_TAG_BG := Color("#1E2F26")
const PROVINCE_TAG_BORDER := Color("#6E9A7D")
const PROVINCE_TAG_TEXT := Color("#CFE6D3")

const CURSOR_OFFSET := Vector2(12.0, 8.0)
const EDGE_MARGIN := 8.0
const MIN_CARD_WIDTH := 296.0
const MAX_CARD_WIDTH := 360.0
const RIGHT_DRAG_THRESHOLD := 10.0

const ACTION_ICONS := {
	"inspect": "win_places",
	"place": "win_places",
	"details": "win_places",
	"province": "win_provinces",
	"region": "win_provinces",
	"country": "win_sect",
	"tile": "prov_access",
	"travel": "sym_travel",
	"teleport": "sym_travel",
	"blink": "sym_travel",
	"open_abode": "win_abode",
	"search": "bubble_explore",
	"market": "bubble_market",
	"people": "bubble_people",
	"sect": "bubble_sect",
	"abode": "bubble_abode",
	"pin": "status_star",
	"unpin": "status_star",
	"explore": "bubble_explore",
	"work": "bubble_work",
	"missions": "bubble_work",
}

## Emitted when the player picks an option row ([param action] is the item's `id`, [param payload] its payload copy).
signal option_selected(action: String, payload: Dictionary)
## Emitted when the menu closes (outside click, Esc, or programmatic [method close_menu]).
signal dismissed
## Emitted when the player right-clicks outside the open menu so the map can open a fresh menu at [param screen_pos].
signal right_clicked_outside(screen_pos: Vector2)

var _backdrop := Control.new()
var _card := PanelContainer.new()
var _card_col := VBoxContainer.new()
var _header_box := PanelContainer.new()
var _header_row := HBoxContainer.new()
var _header_emblem_frame := PanelContainer.new()
var _header_emblem := TextureRect.new()
var _header_col := VBoxContainer.new()
var _title_lbl := Label.new()
var _sub_lbl := Label.new()
var _header_rule := ColorRect.new()
var _rows_box := VBoxContainer.new()

var _option_buttons: Array[Button] = []
var _last_screen_pos := Vector2.ZERO
var _last_viewport_size := Vector2(1280.0, 720.0)
var _bg_r_pressed: bool = false
var _bg_r_press_pos := Vector2.ZERO
var _open: bool = false


func _init() -> void:
	name = "MapContextMenu"
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_backdrop.name = "ContextBackdrop"
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.gui_input.connect(_on_backdrop_gui_input)
	add_child(_backdrop)

	_card.name = "ContextCard"
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	var card_sb := _UI.sb(CARD_BG, Illustrated.BRASS, 2, 4, 0.0, 0.0, 6, Color(0.03, 0.02, 0.01, 0.55))
	_card.add_theme_stylebox_override(&"panel", card_sb)
	_card.custom_minimum_size = Vector2(MIN_CARD_WIDTH, 0.0)
	add_child(_card)

	_card_col.name = "ContextCardCol"
	_card_col.add_theme_constant_override("separation", 0)
	_card_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card.add_child(_card_col)

	_header_box.name = "ContextHeader"
	var hdr_sb := _UI.sb(HEADER_BG, Illustrated.BRASS, 0, 0, 10.0, 7.0)
	hdr_sb.border_width_bottom = 2
	hdr_sb.corner_radius_top_left = 2
	hdr_sb.corner_radius_top_right = 2
	_header_box.add_theme_stylebox_override(&"panel", hdr_sb)
	_header_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_col.add_child(_header_box)

	_header_row.name = "ContextHeaderRow"
	_header_row.add_theme_constant_override("separation", 8)
	_header_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_box.add_child(_header_row)

	_header_emblem_frame.name = "ContextHeaderEmblemFrame"
	_header_emblem_frame.add_theme_stylebox_override(
		&"panel", _UI.sb(Color("#180D08"), Illustrated.BRASS_DIM, 1, 3, 2.0, 2.0)
	)
	_header_emblem_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header_emblem_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_row.add_child(_header_emblem_frame)

	_header_emblem.name = "ContextHeaderEmblem"
	_header_emblem.texture = UiSymbols.tex("win_places")
	_header_emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_header_emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_header_emblem.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_header_emblem.custom_minimum_size = Vector2(18, 18)
	_header_emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header_emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_emblem_frame.add_child(_header_emblem)

	_header_col.name = "ContextHeaderCol"
	_header_col.add_theme_constant_override("separation", 2)
	_header_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_row.add_child(_header_col)

	_title_lbl.name = "ContextHeaderTitle"
	_title_lbl.add_theme_font_size_override("font_size", 14)
	_title_lbl.add_theme_color_override("font_color", Illustrated.BONE)
	_title_lbl.add_theme_color_override("font_outline_color", Color("#120A05"))
	_title_lbl.add_theme_constant_override("outline_size", 1)
	_title_lbl.theme_type_variation = &"WoodHeading"
	_title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_col.add_child(_title_lbl)

	_sub_lbl.name = "ContextHeaderSub"
	_sub_lbl.add_theme_font_size_override("font_size", 11)
	_sub_lbl.add_theme_color_override("font_color", Color("#D8C49B", 0.84))
	_sub_lbl.theme_type_variation = &"WoodLabel"
	_sub_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_sub_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_col.add_child(_sub_lbl)

	_header_rule.name = "ContextHeaderRule"
	_header_rule.color = Color(Illustrated.BRASS_DIM, 0.45)
	_header_rule.custom_minimum_size = Vector2(0, 1)
	_header_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_col.add_child(_header_rule)

	var body_pad := MarginContainer.new()
	body_pad.name = "ContextBodyPad"
	body_pad.add_theme_constant_override("margin_left", 6)
	body_pad.add_theme_constant_override("margin_right", 6)
	body_pad.add_theme_constant_override("margin_top", 6)
	body_pad.add_theme_constant_override("margin_bottom", 6)
	body_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_col.add_child(body_pad)

	_rows_box.name = "ContextRows"
	_rows_box.add_theme_constant_override("separation", 4)
	_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body_pad.add_child(_rows_box)


## Opens the context menu beside [param screen_pos] with [param header_title], optional [param header_sub],
## and option [param items] (`[{id, label, tag, payload, disabled?, tip?}]`), clamped within [param viewport_size].
func open_at(
	screen_pos: Vector2,
	header_title: String,
	header_sub: String,
	items: Array,
	viewport_size: Vector2
) -> void:
	_clear_rows(true)
	_bg_r_pressed = false
	_last_screen_pos = screen_pos
	_last_viewport_size = viewport_size if (viewport_size.x > 0.0 and viewport_size.y > 0.0) else _fallback_viewport()

	var clean_title: String = header_title.strip_edges()
	var clean_sub: String = header_sub.strip_edges()
	_title_lbl.text = clean_title
	_title_lbl.visible = clean_title != ""
	_sub_lbl.text = clean_sub
	_sub_lbl.visible = clean_sub != ""
	_header_box.visible = _title_lbl.visible or _sub_lbl.visible
	_header_rule.visible = _header_box.visible
	var hdr_tex: Texture2D = UiSymbols.tex(_header_emblem_id(items))
	_header_emblem.texture = hdr_tex
	_header_emblem_frame.visible = hdr_tex != null

	var header_has_coords: bool = _has_coords(clean_title) or _has_coords(clean_sub)
	var first_enabled: Button = null
	for idx in items.size():
		if not (items[idx] is Dictionary):
			continue
		var item: Dictionary = items[idx] as Dictionary
		var action_id: String = str(item.get("id", ""))
		var label_txt: String = str(item.get("label", "")).strip_edges()
		if action_id == "tile" and header_has_coords:
			label_txt = _strip_trailing_coords(label_txt)
		var tag_txt: String = str(item.get("tag", "")).strip_edges()
		var payload_copy: Dictionary = Dictionary(item.get("payload", {})).duplicate(true)
		var is_disabled: bool = bool(item.get("disabled", false))
		var icon_override: String = str(item.get("icon", "")).strip_edges()
		var btn: Button = _build_option_button(
			idx, action_id, label_txt, tag_txt, payload_copy, is_disabled, item.get("tip", null), icon_override
		)
		_rows_box.add_child(btn)
		_option_buttons.append(btn)
		if first_enabled == null and not is_disabled:
			first_enabled = btn

	_open = true
	visible = true
	_place_card()
	if is_inside_tree():
		_place_card.call_deferred()
		if first_enabled != null:
			first_enabled.grab_focus.call_deferred()


## Closes the context menu cleanly, clearing option rows and emitting [signal dismissed] if it was open.
func close_menu() -> void:
	var was_open: bool = _open or visible
	_open = false
	_bg_r_pressed = false
	visible = false
	_clear_rows(true)
	if was_open:
		dismissed.emit()


## Returns true while the context menu is currently open and visible.
func is_open() -> bool:
	return _open and visible


## Returns the menu card control (for layout checks and tests).
func card() -> PanelContainer:
	return _card


## Returns the current option row buttons in display order (for keyboard/tests).
func option_buttons() -> Array[Button]:
	return _option_buttons.duplicate()


## Returns the placed menu card rectangle in layout coordinates.
func card_rect() -> Rect2:
	return Rect2(_card.position, _card.size)


func _input(event: InputEvent) -> void:
	if not is_open():
		return
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		var ke := event as InputEventKey
		match ke.keycode:
			KEY_ESCAPE:
				close_menu()
				_mark_input_handled()
			KEY_DOWN:
				_move_focus(1)
				_mark_input_handled()
			KEY_UP:
				_move_focus(-1)
				_mark_input_handled()
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				var focused: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
				if focused is Button and _option_buttons.has(focused as Button) and not (focused as Button).disabled:
					(focused as Button).pressed.emit()
					_mark_input_handled()


func _mark_input_handled() -> void:
	var vp: Viewport = get_viewport()
	if vp != null:
		vp.set_input_as_handled()


func _move_focus(step: int) -> void:
	var enabled: Array[Button] = []
	for b in _option_buttons:
		if is_instance_valid(b) and not b.disabled:
			enabled.append(b)
	if enabled.is_empty():
		return
	var focused: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	var idx: int = enabled.find(focused as Button) if focused is Button else -1
	var next_idx: int = 0 if idx < 0 else posmod(idx + step, enabled.size())
	enabled[next_idx].grab_focus()


func _on_backdrop_gui_input(event: InputEvent) -> void:
	if not is_open():
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_bg_r_pressed = true
				_bg_r_press_pos = mb.position
			else:
				var was_click: bool = _bg_r_pressed and mb.position.distance_to(_bg_r_press_pos) <= RIGHT_DRAG_THRESHOLD
				var next_pos: Vector2 = global_position + mb.position
				_bg_r_pressed = false
				close_menu()
				if was_click:
					right_clicked_outside.emit(next_pos)
			_backdrop.accept_event()
		elif mb.pressed:
			close_menu()
			_backdrop.accept_event()
	elif event is InputEventMouseMotion and _bg_r_pressed:
		var mm := event as InputEventMouseMotion
		if mm.position.distance_to(_bg_r_press_pos) > RIGHT_DRAG_THRESHOLD:
			_bg_r_pressed = false


func _build_option_button(
	idx: int,
	action_id: String,
	label_txt: String,
	tag_txt: String,
	payload: Dictionary,
	is_disabled: bool,
	tip_v: Variant,
	icon_override: String = ""
) -> Button:
	var btn := Button.new()
	btn.name = "ContextOption_%s_%d" % [action_id if action_id != "" else "item", idx]
	btn.text = ""
	btn.disabled = is_disabled
	btn.focus_mode = Control.FOCUS_NONE if is_disabled else Control.FOCUS_ALL
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(MIN_CARD_WIDTH - 16.0, 34.0)
	btn.mouse_default_cursor_shape = Control.CURSOR_ARROW if is_disabled else Control.CURSOR_POINTING_HAND
	btn.accessibility_name = label_txt if tag_txt == "" else ("%s — %s" % [label_txt, tag_txt])

	var norm := _UI.sb(ROW_BG, Color(Illustrated.BRASS_DIM, 0.42), 1, 3, 10.0, 6.0)
	var hov := _UI.sb(ROW_HOVER_BG, Color("#E4C174"), 1, 3, 10.0, 6.0)
	var prs := _UI.sb(ROW_PRESS_BG, Illustrated.BRASS, 1, 3, 10.0, 6.0)
	var dis := _UI.sb(ROW_DISABLED_BG, Color(Illustrated.SEPIA, 0.30), 1, 3, 10.0, 6.0)
	_UI.apply_btn_styles(btn, norm, hov, prs, dis, true)

	var content := HBoxContainer.new()
	content.name = "OptionContent"
	content.set_anchors_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 10.0
	content.offset_right = -10.0
	content.offset_top = 4.0
	content.offset_bottom = -4.0
	content.add_theme_constant_override("separation", 8)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(content)

	var icon_id: String = icon_override if icon_override != "" else _action_icon_id(action_id, label_txt)
	var icon_tex: Texture2D = UiSymbols.tex(icon_id)
	if icon_tex != null:
		var opt_ic: TextureRect = _UI.tex_rect(
			content, icon_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "OptionIcon"
		)
		opt_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		opt_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if is_disabled:
			opt_ic.modulate = Color(1.0, 1.0, 1.0, 0.45)

	var lbl := Label.new()
	lbl.name = "OptionLabel"
	lbl.text = label_txt
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override(
		"font_color", Color("#8E7E67") if is_disabled else Color("#F4E7C8")
	)
	lbl.theme_type_variation = &"WoodLabel"
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(lbl)

	if tag_txt != "":
		var pal: Dictionary = _tag_palette(action_id)
		var tag_panel := PanelContainer.new()
		tag_panel.name = "OptionTag"
		tag_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tag_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag_panel.add_theme_stylebox_override(
			&"panel",
			_UI.sb(
				Color(pal["bg"], 0.65 if is_disabled else 1.0),
				Color(pal["border"], 0.45 if is_disabled else 0.90),
				1,
				3,
				6.0,
				2.0
			)
		)
		var tag_fg: Color = Color("#8E7E67") if is_disabled else (pal["fg"] as Color)
		var qi_tex: Texture2D = UiSymbols.tex("sym_qi") if action_id == "tile" else null
		var qi_idx: int = _find_qi_token_index(tag_txt) if qi_tex != null else -1
		if qi_tex != null and qi_idx >= 0:
			var tag_row := _UI.hbox(tag_panel, 3, "OptionTagRow")
			tag_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var prefix_s: String = tag_txt.substr(0, qi_idx).strip_edges()
			var qi_s: String = tag_txt.substr(qi_idx).strip_edges()
			if prefix_s != "":
				var pre_lbl := Label.new()
				pre_lbl.name = "OptionTagPrefix"
				pre_lbl.text = prefix_s
				pre_lbl.add_theme_font_size_override("font_size", 11)
				pre_lbl.add_theme_color_override("font_color", tag_fg)
				pre_lbl.theme_type_variation = &"WoodLabel"
				pre_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				pre_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				tag_row.add_child(pre_lbl)
			var qi_ic: TextureRect = _UI.tex_rect(
				tag_row, qi_tex, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "OptionTagQiIcon"
			)
			qi_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			qi_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if is_disabled:
				qi_ic.modulate = Color(1.0, 1.0, 1.0, 0.45)
			var tag_lbl := Label.new()
			tag_lbl.name = "OptionTagLabel"
			tag_lbl.text = qi_s
			tag_lbl.add_theme_font_size_override("font_size", 11)
			tag_lbl.add_theme_color_override("font_color", tag_fg)
			tag_lbl.theme_type_variation = &"WoodLabel"
			tag_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tag_row.add_child(tag_lbl)
		else:
			var tag_lbl := Label.new()
			tag_lbl.name = "OptionTagLabel"
			tag_lbl.text = tag_txt
			tag_lbl.add_theme_font_size_override("font_size", 11)
			tag_lbl.add_theme_color_override("font_color", tag_fg)
			tag_lbl.theme_type_variation = &"WoodLabel"
			tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tag_panel.add_child(tag_lbl)
		content.add_child(tag_panel)

	TooltipLayer.set_clickable(btn, not is_disabled)
	if tip_v != null:
		if (tip_v is String and str(tip_v).strip_edges() != "") or (tip_v is Dictionary and not (tip_v as Dictionary).is_empty()):
			TooltipLayer.set_tip(btn, tip_v)

	btn.pressed.connect(
		func():
			if is_disabled:
				return
			var act: String = action_id
			var pl: Dictionary = payload.duplicate(true)
			close_menu()
			option_selected.emit(act, pl)
	)
	return btn


static func _has_coords(text: String) -> bool:
	var re := RegEx.new()
	re.compile("\\(\\s*-?\\d+\\s*,\\s*-?\\d+\\s*\\)")
	return re.search(text) != null


static func _strip_trailing_coords(text: String) -> String:
	var re := RegEx.new()
	re.compile("\\s*\\(\\s*-?\\d+\\s*,\\s*-?\\d+\\s*\\)\\s*$")
	var stripped: String = re.sub(text, "", false).strip_edges()
	return stripped if stripped != "" else text


static func _find_qi_token_index(text: String) -> int:
	var re := RegEx.new()
	re.compile("(?i)(?:\\bqi\\b|linh\\s+khí|灵气)")
	var m: RegExMatch = re.search(text)
	return m.get_start() if m != null else -1


static func _header_emblem_id(items: Array) -> String:
	var has_province: bool = false
	for raw in items:
		if not (raw is Dictionary):
			continue
		var aid: String = str((raw as Dictionary).get("id", "")).strip_edges().to_lower()
		if aid == "place" or aid == "inspect":
			return "win_places"
		if aid == "province" or aid == "region":
			has_province = true
	return "win_provinces" if has_province else "win_places"


static func _action_icon_id(action_id: String, label_txt: String = "") -> String:
	var key: String = action_id.strip_edges().to_lower()
	if ACTION_ICONS.has(key):
		return str(ACTION_ICONS[key])
	var low: String = (key + " " + label_txt).to_lower()
	if low.contains("travel"):
		return "sym_travel"
	if low.contains("market"):
		return "bubble_market"
	if low.contains("people"):
		return "bubble_people"
	if low.contains("abode"):
		return "bubble_abode"
	if low.contains("explore"):
		return "bubble_explore"
	if low.contains("work") or low.contains("mission"):
		return "bubble_work"
	if low.contains("sect"):
		return "bubble_sect"
	if low.contains("pin"):
		return "status_star"
	if low.contains("province") or low.contains("region"):
		return "win_provinces"
	if low.contains("inspect"):
		return "win_places"
	return "win_places"


static func _tag_palette(action_id: String) -> Dictionary:
	match action_id:
		"place":
			return {"bg": PLACE_TAG_BG, "border": PLACE_TAG_BORDER, "fg": PLACE_TAG_TEXT}
		"country":
			return {"bg": COUNTRY_TAG_BG, "border": COUNTRY_TAG_BORDER, "fg": COUNTRY_TAG_TEXT}
		"province":
			return {"bg": PROVINCE_TAG_BG, "border": PROVINCE_TAG_BORDER, "fg": PROVINCE_TAG_TEXT}
		_:
			return {"bg": TAG_BG, "border": TAG_BORDER, "fg": TAG_TEXT}


func _place_card() -> void:
	var vp: Vector2 = _last_viewport_size
	if is_inside_tree():
		var live_vp: Vector2 = get_viewport_rect().size
		if live_vp.x > 0.0 and live_vp.y > 0.0 and _last_viewport_size == Vector2.ZERO:
			vp = live_vp
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1280.0, 720.0)

	var est_w: float = MIN_CARD_WIDTH
	var min_sz: Vector2 = _card.get_combined_minimum_size()
	est_w = clampf(maxf(MIN_CARD_WIDTH, min_sz.x), MIN_CARD_WIDTH, MAX_CARD_WIDTH)
	var est_h: float = min_sz.y
	if est_h <= 10.0:
		var hdr_h: float = (42.0 if _sub_lbl.visible else 28.0) if _header_box.visible else 0.0
		est_h = hdr_h + 14.0 + float(_option_buttons.size()) * 38.0
	var card_sz := Vector2(est_w, maxf(est_h, 48.0))
	_card.size = card_sz

	var x: float = _last_screen_pos.x + CURSOR_OFFSET.x
	if x + card_sz.x > vp.x - EDGE_MARGIN:
		x = _last_screen_pos.x - card_sz.x - CURSOR_OFFSET.x
	var y: float = _last_screen_pos.y + CURSOR_OFFSET.y
	if y + card_sz.y > vp.y - EDGE_MARGIN:
		y = _last_screen_pos.y - card_sz.y - CURSOR_OFFSET.y

	var max_x: float = maxf(EDGE_MARGIN, vp.x - card_sz.x - EDGE_MARGIN)
	var max_y: float = maxf(EDGE_MARGIN, vp.y - card_sz.y - EDGE_MARGIN)
	_card.position = Vector2(clampf(x, EDGE_MARGIN, max_x), clampf(y, EDGE_MARGIN, max_y))


func _fallback_viewport() -> Vector2:
	if is_inside_tree():
		var r: Vector2 = get_viewport_rect().size
		if r.x > 0.0 and r.y > 0.0:
			return r
	return Vector2(1280.0, 720.0)


func _clear_rows(defer: bool = false) -> void:
	_option_buttons.clear()
	for c in _rows_box.get_children():
		if c is CanvasItem:
			(c as CanvasItem).visible = false
		if defer or c.is_queued_for_deletion():
			if not c.is_queued_for_deletion():
				c.queue_free()
		else:
			_rows_box.remove_child(c)
			c.free()
