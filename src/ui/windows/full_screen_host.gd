class_name FullScreenHost
extends PanelContainer
## A full screen (design/ux/hud.md Layout Zones: "Full screens ... replace the map and all zones except Z1"): a board
## over everything below the top bar, a "← Back to map" button (HUD element 26) and one [GameWindow] centred in a
## parchment column. Like [WindowHost] it never reads the session: [member reader] returns the view. Esc inside the
## screen cancels an armed confirm first, then goes back.

## The player asked to go back to the map.
## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
var loc: Loc = null

func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()

func _t(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	var l: Loc = _loc()
	return l.t(key, params, ctx) if l != null else key

func _t_dyn(raw: String) -> String:
	return HudReadouts.t_dyn(raw, _loc())

signal back_requested
## The screen's window asked for a session command.
signal action_requested(kind: String, action: String, args: Array)
## The screen's window asked for another window (a link).
signal open_requested(kind: String, subject: String, section: String)
## The screen's window asked to update a presentation setting (e.g. spirit_stone_format).
signal setting_changed(key: String, value: Variant)

## Returns the view of the screen's window: func(kind, subject) -> Dictionary.
var reader: Callable = func(_k: String, _s: String) -> Dictionary: return {}
## Returns true while an event waits (look-only).
var is_locked: Callable = func() -> bool: return false
## Returns true while a background worker job owns the session (matches [WindowHost.is_busy]).
var is_busy: Callable = func() -> bool: return false
## Explicit container injected by [MapScreen] to host the opaque full-bleed backdrop behind Z1 (avoids anchor heuristics).
var backdrop_parent: Control = null

var _screens: Dictionary = {}
var _current: GameWindow = null
var _subject: String = ""
var _title := Label.new()
var _back := Button.new()
var _box := VBoxContainer.new()
var _column := PanelContainer.new()
var _backdrop: ColorRect = null
var _syncing_width: bool = false


const BACKDROP := Color("#1A0F0A")
const TOP_BAR_BOTTOM := 72.0   # Z1 top bar (BAR_TOP 16 + bar_h 56): flush below it with zero map bleed


func _init() -> void:
	visible = false
	clip_contents = true
	theme_type_variation = &"WoodPanel"   # opaque: the map and the other zones are hidden behind it (hud.md full screens)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := StyleBoxFlat.new()   # opaque dark rosewood backdrop edge-to-edge (eliminates outer sea bleed)
	bg.bg_color = BACKDROP
	bg.border_color = Illustrated.BRASS_DIM
	bg.border_width_top = 1
	bg.content_margin_left = 14
	bg.content_margin_right = 14
	bg.content_margin_top = 10
	bg.content_margin_bottom = 12
	add_theme_stylebox_override(&"panel", bg)
	_box.add_theme_constant_override("separation", 8)
	_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_box)
	var top := HBoxContainer.new()
	_box.add_child(top)
	_back.text = "← " + _t("ui.fullhost.back_to_map")
	_back.accessibility_name = _t("ui.fullhost.back_to_the_map")
	TooltipLayer.set_tip(_back, _t("ui.fight.back_to_the_map_esc"))
	_back.pressed.connect(request_back)
	top.add_child(_back)
	_title.theme_type_variation = &"WoodHeading"
	_title.add_theme_color_override("font_color", Illustrated.BONE)   # crisp 12:1 contrast on dark rosewood
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_title)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(_back.get_minimum_size().x + 120, 0)
	top.add_child(spacer)
	var centre := HBoxContainer.new()   # the parchment column, centred and as tall as the screen
	centre.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_box.add_child(centre)
	for i in 2:
		var pad := Control.new()
		pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		centre.add_child(pad)
	_column.theme_type_variation = &"WindowPanel"
	_column.clip_contents = true
	_column.custom_minimum_size = Vector2(900, 0)
	_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	centre.add_child(_column)
	centre.move_child(_column, 1)
	resized.connect(_on_host_resized)


## Adds the full screen [param w] under its kind.
func register(w: GameWindow) -> void:
	_screens[w.kind()] = w
	if loc != null:
		w.loc = loc
	w.visible = false
	_column.add_child(w)
	var k: String = w.kind()
	w.action_requested.connect(func(a: String, args: Array): action_requested.emit(k, a, args))
	w.open_requested.connect(func(kind: String, sub: String, sec: String): open_requested.emit(kind, sub, sec))
	if w.has_signal("setting_changed"):
		w.connect("setting_changed", func(key: String, val: Variant): setting_changed.emit(key, val))
	if w.has_signal("title_changed"):
		w.connect("title_changed", sync_title)
	if w.has_signal("leave_decided") and not w.is_connected("leave_decided", _on_leave_decided):
		w.connect("leave_decided", _on_leave_decided)


## Injects [param l] onto this host and every registered full screen.
func set_loc(l: Loc) -> void:
	loc = l
	for k in _screens:
		var w: GameWindow = _screens[k] as GameWindow
		if w != null:
			w.loc = l
	_refresh_chrome_locale()


## Refreshes chrome and the active full screen in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	_refresh_chrome_locale()
	for k in _screens:
		var w: GameWindow = _screens[k] as GameWindow
		if w != null and w.has_method("refresh_chrome_locale"):
			w.call("refresh_chrome_locale")
	if visible and _current != null:
		var busy_now: bool = is_busy.is_valid() and bool(is_busy.call())
		var y: int = _current.scroll.scroll_vertical if is_instance_valid(_current.scroll) else 0
		if not busy_now and reader.is_valid():
			var fresh: Dictionary = reader.call(_current.kind(), _subject)
			if not fresh.is_empty():
				_current.view = fresh
				_current.locked = bool(is_locked.call()) if is_locked.is_valid() else false
		_current.refresh_locale()
		_restore_scroll.call_deferred(_current, y)
		sync_title()


func _restore_scroll(w: GameWindow, y: int) -> void:
	if is_instance_valid(w) and is_instance_valid(w.scroll):
		w.scroll.scroll_vertical = y


func _refresh_chrome_locale() -> void:
	_back.text = "← " + _t("ui.fullhost.back_to_map")
	_back.accessibility_name = _t("ui.fullhost.back_to_the_map")
	TooltipLayer.set_tip(_back, _t("ui.fight.back_to_the_map_esc"))


## Refreshes the full-screen header title from the active screen.
func sync_title() -> void:
	if _current == null:
		return
	_title.text = _current.window_title(_current.view)
	accessibility_name = _title.text


## The screen registered under [param kind] (null when none).
func window(kind: String) -> GameWindow:
	return _screens.get(kind)


## True when the host has a screen of [param kind].
func has_kind(kind: String) -> bool:
	return _screens.has(kind)


func _ready() -> void:
	_apply_full_bleed()
	_sync_backdrop()


func _exit_tree() -> void:
	if _backdrop != null and is_instance_valid(_backdrop):
		_backdrop.visible = false
		_backdrop.queue_free()
	_backdrop = null


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		if visible:
			_apply_full_bleed()
		_sync_backdrop()


## The opaque full-viewport backdrop behind Z1 (covers y = 0..H, x = 0..W so no map sliver leaks on any edge).
func backdrop() -> ColorRect:
	return _backdrop


## Anchors this host edge-to-edge horizontally and to the bottom, and flush below Z1 at the top, while the sibling
## backdrop extends opaque #1A0F0A all the way to y = 0 behind Z1 so zero blue map sea leaks on any of the 4 edges.
func _apply_full_bleed() -> void:
	custom_minimum_size = Vector2.ZERO
	if anchor_left == 0.0 and anchor_right == 1.0 and anchor_top == 0.0 and anchor_bottom == 1.0:
		offset_left = 0.0
		offset_right = 0.0
		offset_bottom = 0.0
		if offset_top > TOP_BAR_BOTTOM:
			offset_top = TOP_BAR_BOTTOM


func _sync_backdrop() -> void:
	if not visible:
		if _backdrop != null and is_instance_valid(_backdrop):
			_backdrop.visible = false
		return
	var host_parent: Node = backdrop_parent if (backdrop_parent != null and is_instance_valid(backdrop_parent)) else get_parent()
	if host_parent == null:
		return
	if not host_parent.is_node_ready():
		_sync_backdrop.call_deferred()
		return
	if _backdrop == null or not is_instance_valid(_backdrop):
		_backdrop = ColorRect.new()
		_backdrop.name = "FullScreenBackdrop"
		_backdrop.color = BACKDROP
		_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
		_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		host_parent.add_child(_backdrop)
	elif _backdrop.get_parent() != host_parent:
		if _backdrop.get_parent() != null:
			_backdrop.get_parent().remove_child(_backdrop)
		host_parent.add_child(_backdrop)
	_backdrop.color = BACKDROP
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.offset_left = 0.0
	_backdrop.offset_right = 0.0
	_backdrop.offset_top = 0.0
	_backdrop.offset_bottom = 0.0
	if backdrop_parent == null or not is_instance_valid(backdrop_parent):
		var target_idx: int = get_index()
		if _backdrop.get_index() > target_idx:
			host_parent.move_child(_backdrop, target_idx)
		elif _backdrop.get_index() < target_idx - 1:
			host_parent.move_child(_backdrop, target_idx - 1)
	_backdrop.visible = true


## Opens screen [param kind] about [param subject]. Returns false when it could not be read.
func open(kind: String, subject: String = "", section: String = "") -> bool:
	if not _screens.has(kind):
		return false
	var v: Dictionary = reader.call(kind, subject)
	if v.is_empty():
		return false
	_apply_full_bleed()
	_show(kind, v, section)
	_subject = subject
	visible = true
	_sync_backdrop()
	var f: Control = _current.first_focus()
	_current.focus_later(f if f != null else _back)
	return true


## Shows screen [param kind] from a view given directly (the fixture shots: nothing is read).
func open_view(kind: String, v: Dictionary) -> void:
	_apply_full_bleed()
	_show(kind, v, "")
	visible = true
	_sync_backdrop()


## Re-reads the shown screen (after a job).
func refresh() -> void:
	if not visible or _current == null:
		return
	var v: Dictionary = reader.call(_current.kind(), _subject)
	if not v.is_empty():
		var y: int = _current.scroll.scroll_vertical
		_show(_current.kind(), v, "")
		_restore_scroll.call_deferred(_current, y)


## The shown screen (null when closed).
func current() -> GameWindow:
	return _current if visible else null


## Shows [param lines] in the screen's reply strip.
func show_reply(lines: Array) -> void:
	if _current != null:
		_current.show_reply(lines)


## Esc: an armed confirm or open chooser first, then back. Returns true when it handled it.
func escape() -> bool:
	if not visible:
		return false
	if _current != null and _current.has_method("cancel_inline") and _current.call("cancel_inline"):
		return true
	request_back()
	return true


## Back to the map; a screen with uncommitted edits asks first (hud.md: keep, discard or cancel).
func request_back() -> void:
	if _current != null and _current.has_method("ask_leave") and _current.call("ask_leave"):
		if not _current.is_connected("leave_decided", _on_leave_decided):
			_current.connect("leave_decided", _on_leave_decided)
		return
	back_requested.emit()


func _on_leave_decided(go: bool) -> void:
	if go:
		back_requested.emit()


## Hides the full-screen host immediately without firing back-navigation prompts.
func close_screen() -> void:
	visible = false


## Clears active full-screen state and resets every registered full screen on Load / New Game.
func reset_session() -> void:
	visible = false
	_sync_backdrop()
	_current = null
	_subject = ""
	_title.text = ""
	accessibility_name = ""
	for k in _screens:
		var w: GameWindow = _screens[k] as GameWindow
		if w != null:
			w.visible = false
			w.reset_session()


func _on_host_resized() -> void:
	if visible and not _syncing_width:
		sync_width()


## Recomputes column width clamping and compact layout across registered full screens on resize.
func sync_width(compact_width: float = 1500.0) -> void:
	if _syncing_width:
		return
	_syncing_width = true
	var vw_f: float = get_viewport_rect().size.x if is_inside_tree() else 1920.0
	if vw_f <= 0.0:
		vw_f = 1920.0
	var is_compact: bool = vw_f < compact_width
	var compact_flipped: bool = false
	for k in _screens:
		var w: GameWindow = _screens[k] as GameWindow
		if w != null:
			if w.compact != is_compact:
				w.compact = is_compact
				if visible and _current == w:
					compact_flipped = true
			if "layout_w" in w:
				w.set("layout_w", vw_f)
	if _current != null:
		_apply_column_width(_current)
		if visible and compact_flipped and not _current.view.is_empty():
			var y: int = _current.scroll.scroll_vertical
			_show(_current.kind(), _current.view, "")
			_restore_scroll.call_deferred(_current, y)
	if visible:
		_apply_full_bleed()
	_syncing_width = false


func _apply_column_width(w: GameWindow) -> void:
	if w == null:
		return
	var vw: int = int(get_viewport_rect().size.x) if is_inside_tree() else 0
	var col_w: int = w.column_width() if vw <= 0 else mini(w.column_width(), maxi(320, vw - 48))
	_column.custom_minimum_size = Vector2(0 if w.full_width() else col_w, 0)
	if w.full_width():
		_column.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	else:
		_column.remove_theme_stylebox_override("panel")
	_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL if w.full_width() else Control.SIZE_FILL
	for pad in _column.get_parent().get_children():
		if pad != _column:
			(pad as Control).visible = not w.full_width()


func _show(kind: String, v: Dictionary, section: String) -> void:
	for k in _screens:
		(_screens[k] as Control).visible = k == kind
	_current = _screens[kind]
	_apply_column_width(_current)
	_current.scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_current.scroll.custom_minimum_size.y = 0.0
	_current.show_view(v, section, bool(is_locked.call()))
	_title.text = _current.window_title(v)
	accessibility_name = _title.text
