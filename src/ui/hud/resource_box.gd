class_name ResourceBox
extends Button
## One top-bar resource box (design/ux/hud.md, HUD Element Specifications: Resource box; art bible 7.13): the
## resource's icon, its tabular number and the change since the last End turn as a ▲ / ▼ mark with a sign, at a fixed
## width so a changing number never moves the bar. One focusable control: Q or hover opens its tooltip (set by the
## screen through TooltipLayer.set_tip), Enter or a click emits [signal pressed] (the screen opens the window).
##
## var box := ResourceBox.new("Linh thạch", "◆", 144)
## box.show_value("1,240", "▲ +30", "Linh thạch 1,240, up 30 this season")

const _W := preload("res://src/ui/windows/window_ui_helpers.gd")

## The resource's name ("Linh thạch"), the start of the accessible name.
var resource_name: String = ""
## The cultivation box's progress bar (null for other boxes).
var bar: ProgressBar = null

var _icon := Label.new()  # the glyph stand-in, shown until set_art gives the painted icon
var _socket := TextureRect.new()  # the brass socket (art bible 7.13), holding the medallion icon
var _art := TextureRect.new()
var _number := Label.new()
var _change := Label.new()
var _change_wrap := MarginContainer.new()
var _text_col: VBoxContainer = null
var _row := HBoxContainer.new()
var _compact: bool = false
var _icon_only: bool = false
var _base_width: float = 144.0
var _icon_px: float = 32.0
var _collapse_when_empty: bool = false
var _leading_divider: Control = null


## A box for [param title] with icon glyph [param icon] (a stand-in for the painted icon) at [param width] layout px;
## [param with_bar] adds a thin progress strip under the text (the cultivation box).
func _init(title: String = "", icon: String = "", width: float = 144.0, with_bar: bool = false) -> void:
	resource_name = title
	_base_width = width
	clip_contents = true
	_W.ctl(self, {"fm": Control.FOCUS_ALL, "min": Vector2(width, 0)})
	_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_row.offset_left = 6
	_row.offset_right = -6
	_row.add_theme_constant_override("separation", 6)
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_row)
	_icon.text = icon
	for st: StringName in [&"normal", &"pressed", &"disabled"]:
		add_theme_stylebox_override(st, StyleBoxEmpty.new())
	add_theme_stylebox_override(&"hover", _W.sb(Color(0.79, 0.64, 0.35, 0.12), Color.TRANSPARENT, 0, 3))
	for tr in [_socket, _art]:
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_W.ctl(_socket, {"vis": false, "sfv": Control.SIZE_SHRINK_CENTER})
	_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_socket.add_child(_art)
	_row.add_child(_socket)
	_W.ctl(_icon, {"valign": VERTICAL_ALIGNMENT_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	_row.add_child(_icon)
	_text_col = _W.vbox(_row, 1, "", true)
	_text_col.alignment = BoxContainer.ALIGNMENT_CENTER
	_text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_number.autowrap_mode = TextServer.AUTOWRAP_OFF
	_W.ctl(
		_number,
		{
			"sfh": Control.SIZE_SHRINK_BEGIN,
			"clip": false,
			"overrun": TextServer.OVERRUN_NO_TRIMMING,
			"valign": VERTICAL_ALIGNMENT_CENTER,
			"mf": Control.MOUSE_FILTER_IGNORE
		}
	)
	_text_col.add_child(_number)
	if with_bar:
		bar = ProgressBar.new()
		bar.show_percentage = false
		_W.ctl(
			bar,
			{
				"sfh": Control.SIZE_EXPAND_FILL,
				"min": Vector2(0, 5),
				"mf": Control.MOUSE_FILTER_IGNORE,
				"fm": Control.FOCUS_NONE
			}
		)
		var trough := _W.sb(Color(0.08, 0.05, 0.03, 0.9), Color(0.62, 0.48, 0.25, 0.85), 1)
		trough.content_margin_top = 0
		trough.content_margin_bottom = 0
		bar.add_theme_stylebox_override(&"background", trough)
		bar.add_theme_stylebox_override(&"fill", _W.sb(Color(0.85, 0.68, 0.35)))
		_text_col.add_child(bar)
	_change.autowrap_mode = TextServer.AUTOWRAP_OFF
	_W.ctl(
		_change,
		{
			"halign": HORIZONTAL_ALIGNMENT_RIGHT,
			"valign": VERTICAL_ALIGNMENT_CENTER,
			"sfh": Control.SIZE_SHRINK_END,
			"clip": false,
			"overrun": TextServer.OVERRUN_NO_TRIMMING,
			"mf": Control.MOUSE_FILTER_IGNORE
		}
	)
	_change_wrap.name = "ChangeWrap"
	_change_wrap.visible = false
	_change_wrap.size_flags_horizontal = Control.SIZE_SHRINK_END
	_change_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_change_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_change_wrap.add_theme_constant_override(&"margin_left", 2)
	_change_wrap.add_theme_constant_override(&"margin_right", 0)
	_change_wrap.add_theme_constant_override(&"margin_top", 0)
	_change_wrap.add_theme_constant_override(&"margin_bottom", 0)
	_change_wrap.add_child(_change)
	_row.add_child(_change_wrap)


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE or what == NOTIFICATION_THEME_CHANGED:
		_sync_dynamic_width()


## The painted medallion [param icon] (shown at [param icon_px]) in the brass [param socket]; the glyph stand-in hides.
## A null icon keeps the glyph (a missing file is reported by the screen, never silent).
func set_art(icon: Texture2D, socket: Texture2D, icon_px: float) -> void:
	_icon_px = icon_px
	if icon == null:
		return
	_icon.visible = false
	_socket.visible = true
	_socket.texture = socket
	_art.texture = icon
	_apply_chrome_layout()


## Applies compact chrome tightening (market.md F5 / AC-MK-10a): horizontal padding 6 -> 4 px (8 px total),
## row separation 6 -> 4 px (8 px across 2 gaps), and direct 32x32 brass socket override (vs 40x40 at 1.25x)
## so a 112 px compact box reserves 60 px chrome (incl. ~12 px change mark) and 52 px text budget.
func set_compact(on: bool) -> void:
	_compact = on
	_apply_chrome_layout()


func _apply_chrome_layout() -> void:
	var hpad: float = 4.0 if _compact else 6.0
	var sep: int = 4 if _compact else 6
	_row.offset_left = hpad
	_row.offset_right = -hpad
	_row.add_theme_constant_override("separation", sep)
	_change_wrap.add_theme_constant_override(&"margin_left", 2)
	var sock_px: float = _icon_px if _compact else _icon_px * 1.25
	var inset: float = (_icon_px * 0.0625) if _compact else (_icon_px * 0.125)
	_socket.custom_minimum_size = Vector2(sock_px, sock_px)
	_art.offset_left = inset
	_art.offset_top = inset
	_art.offset_right = -inset
	_art.offset_bottom = -inset
	_sync_dynamic_width()


## Remaining horizontal text budget in layout px (accounting for padding, socket, 2 gaps, and ~12 px change mark).
func text_budget_px(change_mark_px: float = 12.0) -> float:
	var hpad: float = 4.0 if _compact else 6.0
	var sep: float = 4.0 if _compact else 6.0
	var sock_px: float = _icon_px if _compact else _icon_px * 1.25
	var chrome: float = hpad * 2.0 + sock_px + sep * 2.0 + change_mark_px
	return maxf(0.0, custom_minimum_size.x - chrome)


## The number in [param strong] (the bold face) and the change at [param small_px] (the smaller face).
func set_faces(strong: Font, small_px: int) -> void:
	if strong != null:
		_number.add_theme_font_override("font", strong)
	_change.add_theme_font_size_override("font_size", small_px)
	_sync_dynamic_width()


## Shows [param number] and [param change] (HudReadouts.change_text, or the mark alone in the compact layout; "" for
## none), and sets the accessible name to [param spoken].
func show_value(number: String, change: String, spoken: String) -> void:
	var disp_num: String = HudReadouts.compact_value_for_delta(number, change)
	_number.text = disp_num
	_change.text = change
	var has_change: bool = change != ""
	_change.visible = has_change
	_change_wrap.visible = has_change
	if change.begins_with("▲"):
		_change.add_theme_color_override("font_color", RosewoodTheme.semantic_good_wood())
	elif change.begins_with("▼"):
		_change.add_theme_color_override("font_color", RosewoodTheme.semantic_bad_wood())
	else:
		_change.remove_theme_color_override("font_color")
	accessibility_name = spoken
	_sync_empty_visibility()
	_sync_dynamic_width()


## Enables or disables auto-collapsing this chip (and its leading divider) when its value is empty or untracked (`—`).
func set_collapse_when_empty(on: bool) -> void:
	_collapse_when_empty = on
	_sync_empty_visibility()


## Returns true when this chip automatically hides on empty/untracked (`—`) values.
func is_collapse_when_empty() -> bool:
	return _collapse_when_empty


## Binds the optional leading top-bar [param divider] so collapsing this chip hides its divider too.
func set_leading_divider(divider: Control) -> void:
	_leading_divider = divider
	_sync_empty_visibility()


## Returns true when the current displayed number is empty or an untracked placeholder (`—` / `-`) with no change.
func is_empty_value() -> bool:
	var t: String = _number.text.strip_edges()
	return (t == "" or t == "—" or t == "-") and _change.text.strip_edges() == ""


func _sync_empty_visibility() -> void:
	if not _collapse_when_empty:
		return
	var show_now: bool = not is_empty_value()
	visible = show_now
	if _leading_divider != null and is_instance_valid(_leading_divider):
		_leading_divider.visible = show_now


## Updates [member resource_name] live on locale switch (ADR-0010, AC-L10N-12, AC-L10N-20),
## refreshing [member accessibility_name] immediately when no custom spoken string has replaced it.
func set_resource_name(title: String) -> void:
	var prev: String = resource_name
	resource_name = title
	if accessibility_name == "" or accessibility_name == prev:
		accessibility_name = title
	elif prev != "" and accessibility_name.begins_with(prev):
		accessibility_name = title + accessibility_name.substr(prev.length())


## The shown number (for checks and tests).
func number_text() -> String:
	return _number.text


## The shown change (for checks and tests).
func change_text() -> String:
	return _change.text


## Colours the number (the amber lifespan); [param on] false restores the theme colour.
func set_warning(on: bool, warn_color: Color) -> void:
	if on:
		_number.add_theme_color_override("font_color", warn_color)
	else:
		_number.remove_theme_color_override("font_color")


## Icon and change mark only, the number in the tooltip and the accessible name (Visual Budget drop order step 5).
func set_icon_only(on: bool) -> void:
	_icon_only = on
	_number.visible = not on
	if _text_col != null:
		_text_col.visible = (not on) or (bar != null)
	_sync_dynamic_width()


## Sets the box's width floor (base or compact, Visual Budget drop order step 4); the box grows dynamically when
## unclipped value + delta content exceeds this floor.
func set_width(width: float) -> void:
	_base_width = width
	_sync_dynamic_width()


func _sync_dynamic_width() -> void:
	if _icon_only:
		custom_minimum_size.x = _base_width
		return
	if _number.text.is_empty() and _change.text.is_empty():
		custom_minimum_size.x = _base_width
		return
	var hpad: float = 4.0 if _compact else 6.0
	var sep: float = 4.0 if _compact else 6.0
	var lead_w: float = 0.0
	if _socket.visible:
		lead_w = _socket.custom_minimum_size.x
	elif _icon.visible:
		lead_w = _icon.get_combined_minimum_size().x
	var num_w: float = _number.get_combined_minimum_size().x if _number.visible else 0.0
	var chg_w: float = (_change.get_combined_minimum_size().x + 2.0) if _change_wrap.visible else 0.0
	var vis_cols: int = 0
	if lead_w > 0.0:
		vis_cols += 1
	if _text_col != null and _text_col.visible:
		vis_cols += 1
	if _change_wrap.visible:
		vis_cols += 1
	var manual_row: float = lead_w + num_w + chg_w + float(maxi(0, vis_cols - 1)) * sep
	var row_w: float = maxf(_row.get_combined_minimum_size().x, manual_row)
	var needed: float = ceilf(row_w + hpad * 2.0 + 4.0)
	custom_minimum_size.x = maxf(_base_width, needed)
