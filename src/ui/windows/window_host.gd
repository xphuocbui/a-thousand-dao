class_name WindowHost
extends PanelContainer
## HUD Z6's window host (design/ux/hud.md Layout Zones; interaction-patterns.md Side panel with history): one window
## at a time over the left of the map, a frame with back / forward / title / close, a browser-like history of the
## last [member history_max] windows (opening a new window after going back drops the forward entries), focus moved
## into the window on open and back to the opener on close.
##
## The host never reads the session: [member reader] (set by the map screen) returns a window's view, a GameQuery
## copy, or {} when it cannot be read now (a job runs). Windows' action requests come out as [signal action_requested].

## A window asked for a session command; the map screen runs it as a job and calls [method refresh] after.
## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
var loc: Loc = null

func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()

func _t(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	var l: Loc = _loc()
	return l.t(key, params, ctx) if l != null else key

func _t_dyn(raw: String) -> String:
	return HudReadouts.t_dyn(raw, _loc())

signal action_requested(kind: String, action: String, args: Array)
## A window asked to update a presentation setting (e.g. spirit_stone_format).
signal setting_changed(key: String, value: Variant)
## A window became active (through open, back, forward, or refresh).
signal shown(kind: String, subject: String)
## The host was closed.
signal closed
## A window kind the host does not have was asked for (e.g. a full screen the map screen owns).
signal unknown_requested(kind: String, subject: String, section: String)
## Emitted immediately before stepping Back/Forward away from the current history entry (non-blocking job invalidation).
signal navigating_away(from_kind: String, from_subject: String)

## Returns the view of window [param kind] about [param subject]: func(kind, subject) -> Dictionary.
var reader: Callable = func(_k: String, _s: String) -> Dictionary: return {}
## Returns true while an event waits (windows go look-only).
var is_locked: Callable = func() -> bool: return false
## Returns true while a background job is running (prevents history steps from overwriting cached views with gone=true).
var is_busy: Callable = func() -> bool: return false
## The history length (ui_windows.json history_max; hud.md: 20).
var history_max: int = 20
## The host's width as a share of the screen per window kind (ui_windows.json widths; the illustrated windows of the
## round-3 mock-ups are wider than the default third); kinds not named use [member default_share].
var widths: Dictionary = {}
## The width share for kinds not in [member widths] (ui_windows.json panel_share).
var default_share: float = 0.33

var _windows: Dictionary = {}   # kind -> GameWindow
var _history: Array = []        # [{kind, subject, section}]
var _at: int = -1
var _opener: Control = null
var _back := Button.new()
var _fwd := Button.new()
var _title := Label.new()
var _close := Button.new()
var _holder := MarginContainer.new()


func _init() -> void:
	visible = false
	clip_contents = false
	var box := VBoxContainer.new()
	box.clip_contents = false
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	var frame := HBoxContainer.new()
	frame.add_theme_constant_override("separation", 4)
	box.add_child(frame)
	_back.text = "<"
	_back.accessibility_name = _t("ui.menu.back")
	TooltipLayer.set_tip(_back, _t("ui.host.back_alt"))
	_style_chrome_button(_back)
	_back.pressed.connect(back)
	frame.add_child(_back)
	_fwd.text = ">"
	_fwd.accessibility_name = _t("ui.host.forward")
	TooltipLayer.set_tip(_fwd, _t("ui.host.forward_alt"))
	_style_chrome_button(_fwd)
	_fwd.pressed.connect(forward)
	frame.add_child(_fwd)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.theme_type_variation = &"HeadingLabel"
	_title.clip_text = true
	frame.add_child(_title)
	_close.text = "×"
	_close.accessibility_name = _t("ui.focus.close")
	TooltipLayer.set_tip(_close, _t("ui.focus.close_esc"))
	_style_chrome_button(_close)
	_close.pressed.connect(close_panel)
	frame.add_child(_close)
	_holder.clip_contents = false
	_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_holder)


## Styles header chrome icon buttons (<, >, ×) as uniform carved rosewood and antique-brass buttons in all states,
## including disabled, so history arrows match the close button instead of fading into pale rectangles on parchment.
static func _style_chrome_button(b: Button) -> void:
	b.custom_minimum_size = Vector2(30, 30)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("#2A1A12")
	normal.border_color = Illustrated.BRASS
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(3)
	normal.content_margin_left = 4.0
	normal.content_margin_right = 4.0
	normal.content_margin_top = 2.0
	normal.content_margin_bottom = 2.0
	normal.shadow_color = Color(0.06, 0.03, 0.02, 0.35)
	normal.shadow_size = 1
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color("#3B251A")
	hover.border_color = Color("#E6C882")
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color("#1C110B")
	pressed.border_color = Illustrated.BRASS
	pressed.content_margin_top = 3.0
	pressed.content_margin_bottom = 1.0
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color("#241710")
	disabled.border_color = Illustrated.SEPIA
	disabled.shadow_size = 0
	b.add_theme_stylebox_override(&"normal", normal)
	b.add_theme_stylebox_override(&"hover", hover)
	b.add_theme_stylebox_override(&"pressed", pressed)
	b.add_theme_stylebox_override(&"hover_pressed", pressed)
	b.add_theme_stylebox_override(&"disabled", disabled)
	b.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	b.add_theme_color_override(&"font_color", Illustrated.BONE)
	b.add_theme_color_override(&"font_hover_color", Color("#F6ECD4"))
	b.add_theme_color_override(&"font_focus_color", Illustrated.BONE)
	b.add_theme_color_override(&"font_pressed_color", Illustrated.BRASS)
	b.add_theme_color_override(&"font_hover_pressed_color", Illustrated.BRASS)
	b.add_theme_color_override(&"font_disabled_color", Color("#9E8E72"))


## Adds window [param w] under its kind.
func register(w: GameWindow) -> void:
	_windows[w.kind()] = w
	if loc != null:
		w.loc = loc
	w.visible = false
	_holder.add_child(w)
	var k: String = w.kind()
	w.action_requested.connect(func(action: String, args: Array): action_requested.emit(k, action, args))
	w.open_requested.connect(func(kind: String, subject: String, sect: String): open(kind, subject, sect))
	for sig_name in ["tab_selected", "book_selected", "filter_selected"]:
		if w.has_signal(sig_name):
			w.connect(sig_name, func(_sub: String): sync_title())
	if w.has_signal("setting_changed"):
		w.connect("setting_changed", func(key: String, val: Variant): setting_changed.emit(key, val))
	if w.has_signal("preferred_width_changed"):
		w.connect("preferred_width_changed", func():
			if visible and current() == w:
				_apply_window_width(w))


## Injects [param l] onto this host and every registered [GameWindow].
func set_loc(l: Loc) -> void:
	loc = l
	for k in _windows:
		var w: GameWindow = _windows[k] as GameWindow
		if w != null:
			w.loc = l
	_refresh_chrome_locale()


## Refreshes host chrome and the mounted window in place on [signal Loc.locale_changed]
## without emitting [signal shown] or incrementing onboarding open counters.
func refresh_locale() -> void:
	_refresh_chrome_locale()
	for k in _windows:
		var win_k: GameWindow = _windows[k] as GameWindow
		if win_k != null and win_k.has_method("refresh_chrome_locale"):
			win_k.call("refresh_chrome_locale")
	var w: GameWindow = current()
	if visible and w != null:
		if _at >= 0 and _at < _history.size() and not bool(is_busy.call()):
			var entry: Dictionary = _history[_at]
			var kind_s: String = str(entry.kind)
			var subj: String = str(entry.subject)
			var y: int = w.scroll.scroll_vertical
			var fresh: Dictionary = reader.call(kind_s, subj)
			if not fresh.is_empty():
				w.show_view(fresh, "", bool(is_locked.call()))
				_restore_scroll.call_deferred(w, y)
			else:
				w.refresh_locale()
		else:
			w.refresh_locale()
		sync_title()


func _refresh_chrome_locale() -> void:
	_back.accessibility_name = _t("ui.menu.back")
	TooltipLayer.set_tip(_back, _t("ui.host.back_alt"))
	_fwd.accessibility_name = _t("ui.host.forward")
	TooltipLayer.set_tip(_fwd, _t("ui.host.forward_alt"))
	_close.accessibility_name = _t("ui.focus.close")
	TooltipLayer.set_tip(_close, _t("ui.focus.close_esc"))


## Refreshes the frame title from the currently shown window (e.g. after switching a sub-tab).
func sync_title() -> void:
	var w: GameWindow = current()
	if w == null:
		return
	_title.text = w.window_title(w.view)
	accessibility_name = _title.text


## True when the host has a window of [param kind].
func has_kind(kind: String) -> bool:
	return _windows.has(kind)


## The window of [param kind] (null when none).
func window(kind: String) -> GameWindow:
	return _windows.get(kind)


## Opens window [param kind] about [param subject], scrolled to [param section]; [param opener] gets focus back on
## close (kept from the first open while the host stays open). Returns false when it could not be read.
func open(kind: String, subject: String = "", section: String = "", opener: Control = null) -> bool:
	if not _windows.has(kind):
		unknown_requested.emit(kind, subject, section)
		return false
	if not _show(kind, subject, section):
		return false
	if not visible or opener != null:
		_opener = opener if opener != null else _opener
	# History: drop forward entries, then append (a repeat of the current entry only updates its section).
	var entry := {"kind": kind, "subject": subject, "section": section}
	if _at >= 0 and _at < _history.size() and _history[_at].kind == kind and _history[_at].subject == subject:
		_history[_at] = entry
	else:
		_history = _history.slice(0, _at + 1)
		_history.append(entry)
		while _history.size() > history_max:
			_history.pop_front()
		_at = _history.size() - 1
	_sync_arrows()
	visible = true
	var f: Control = _windows[kind].first_focus()
	if f != null:
		(_windows[kind] as GameWindow).focus_later(f)
	return true


## Opens window [param kind] with a prepared view dictionary [param v] (for display-only screenshot fixtures).
func open_view(kind: String, v: Dictionary, section: String = "", opener: Control = null) -> bool:
	if not _windows.has(kind) or v.is_empty():
		return false
	for k in _windows:
		(_windows[k] as Control).visible = k == kind
	var w: GameWindow = _windows[kind]
	w.show_view(v, section, bool(is_locked.call()))
	_apply_window_width(w)
	_title.text = w.window_title(v)
	accessibility_name = _title.text
	if not visible or opener != null:
		_opener = opener if opener != null else _opener
	var entry := {"kind": kind, "subject": "", "section": section}
	_history = _history.slice(0, _at + 1)
	_history.append(entry)
	while _history.size() > history_max:
		_history.pop_front()
	_at = _history.size() - 1
	_sync_arrows()
	visible = true
	shown.emit(kind, "")
	return true


## Re-reads and rebuilds the current window in place (after a job); keeps its scroll position.
func refresh() -> void:
	if not visible or _at < 0:
		return
	var e: Dictionary = _history[_at]
	var w: GameWindow = _windows[e.kind]
	var y: int = w.scroll.scroll_vertical
	if _show(str(e.kind), str(e.subject), "", true):
		_restore_scroll.call_deferred(w, y)


## Steps back in the history.
func back() -> void:
	if _at > 0:
		var prev_e: Dictionary = _history[_at]
		navigating_away.emit(str(prev_e.kind), str(prev_e.subject))
		_at -= 1
		_step()


## Steps forward in the history.
func forward() -> void:
	if _at < _history.size() - 1:
		var prev_e: Dictionary = _history[_at]
		navigating_away.emit(str(prev_e.kind), str(prev_e.subject))
		_at += 1
		_step()


## Closes the host and returns focus to the opener.
func close_panel() -> void:
	if not visible:
		return
	visible = false
	if _opener != null and is_instance_valid(_opener) and _opener.is_inside_tree() and _opener.is_visible_in_tree():
		_opener.grab_focus()
	_opener = null
	closed.emit()


## Clears navigation history, opener focus target, and all cached window views on Load / New Game.
func reset_session() -> void:
	var was_open: bool = visible
	visible = false
	_opener = null
	_history.clear()
	_at = -1
	_title.text = ""
	accessibility_name = ""
	_sync_arrows()
	for k in _windows:
		var w: GameWindow = _windows[k] as GameWindow
		if w != null:
			w.visible = false
			w.reset_session()
	if was_open:
		closed.emit()


## The shown window's kind ("" when closed).
func current_kind() -> String:
	return str(_history[_at].kind) if visible and _at >= 0 else ""


## The shown window (null when closed).
func current() -> GameWindow:
	return _windows.get(current_kind())


## The history as [{kind, subject, section}] and the current index (for tests).
func history() -> Dictionary:
	return {"entries": _history.duplicate(true), "at": _at}


## True when [param c] is the host or inside it.
func owns(c: Control) -> bool:
	return c != null and (c == self or is_ancestor_of(c))


## Shows [param lines] in the current window's reply strip.
func show_reply(lines: Array) -> void:
	var w: GameWindow = current()
	if w != null:
		w.show_reply(lines)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey or event is InputEventMouseButton) or not event.is_pressed():
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not get_global_rect().has_point(mb.global_position):
			return
		if mb.button_index == MOUSE_BUTTON_XBUTTON1:
			back()
		elif mb.button_index == MOUSE_BUTTON_XBUTTON2:
			forward()
		else:
			return
		get_viewport().set_input_as_handled()
	elif (event as InputEventKey).alt_pressed and owns(get_viewport().gui_get_focus_owner()):
		match (event as InputEventKey).physical_keycode:
			KEY_LEFT:
				back()
			KEY_RIGHT:
				forward()
			_:
				return
		get_viewport().set_input_as_handled()


func _step() -> void:
	var e: Dictionary = _history[_at]
	if not _show(str(e.kind), str(e.subject), str(e.section)):
		var w: GameWindow = _windows[e.kind]
		for k in _windows:
			(_windows[k] as Control).visible = k == str(e.kind)
		if not bool(is_busy.call()):
			w.show_view({"gone": true}, "", true)
		_apply_window_width(w)
		_title.text = w.window_title(w.view)
		accessibility_name = _title.text
		shown.emit(str(e.kind), str(e.subject))
	_sync_arrows()
	var f: Control = current().first_focus() if current() != null else null
	if f != null:
		current().focus_later(f)


func _show(kind: String, subject: String, section: String, is_refresh: bool = false) -> bool:
	var v: Dictionary = reader.call(kind, subject)
	if v.is_empty():
		return false
	for k in _windows:
		(_windows[k] as Control).visible = k == kind
	var w: GameWindow = _windows[kind]
	if not is_refresh and (subject != "" or section != "") and w.has_method("set_pending_focus"):
		w.call("set_pending_focus", subject, section)
	w.show_view(v, section, bool(is_locked.call()))
	_apply_window_width(w)
	_title.text = w.window_title(v)
	accessibility_name = _title.text
	shown.emit(kind, subject)
	return true


## Recomputes [member anchor_right] for the active window (called on viewport resize or when a side wing toggles).
func sync_width() -> void:
	var w: GameWindow = current()
	if w != null:
		_apply_window_width(w)


func _apply_window_width(w: GameWindow) -> void:
	if w == null:
		return
	var fallback_share: float = 0.68 if w.kind() == "economy" else default_share
	var base_share: float = float(widths.get(w.kind(), fallback_share))
	if w.has_method("desired_width_px"):
		var vp_w: float = get_viewport_rect().size.x if is_inside_tree() else 1920.0
		if vp_w < 480.0:
			vp_w = 1920.0
		var req_px: float = float(w.call("desired_width_px", vp_w))
		if req_px > 0.0:
			var left_px: float = maxf(0.0, offset_left)
			var max_right_px: float = maxf(320.0, vp_w - 16.0)
			var desired_right_px: float = clampf(left_px + req_px, left_px + 320.0, max_right_px)
			anchor_right = clampf(desired_right_px / vp_w, 0.25, 0.96)
			if w.has_method("sync_exterior_chrome"):
				w.call("sync_exterior_chrome")
				if w.is_inside_tree():
					w.call_deferred("sync_exterior_chrome")
			return
	anchor_right = base_share
	if w.has_method("sync_exterior_chrome"):
		w.call("sync_exterior_chrome")
		if w.is_inside_tree():
			w.call_deferred("sync_exterior_chrome")


func _sync_arrows() -> void:
	_back.disabled = _at <= 0
	_fwd.disabled = _at >= _history.size() - 1


func _restore_scroll(w: GameWindow, y: int) -> void:
	if is_instance_valid(w) and is_instance_valid(w.scroll):
		w.scroll.scroll_vertical = y
