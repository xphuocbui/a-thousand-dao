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
const _UI := preload("res://src/ui/windows/window_ui_helpers.gd")
const _UiThemeAssets := preload("res://src/ui/theme/ui_theme_assets.gd")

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
## Reduced-motion flag propagated from PlayerSettings (bypasses entrance fade when true).
var reduced_motion: bool = false

const EXIT_FADE_SEC: float = UiMotion.EXIT_SEC
## Opt-out metadata key a [GameWindow] (or its [member GameWindow.scroll]) may set to `true`
## so [WindowHost] preserves its custom vertical scroll policy instead of enforcing `SCROLL_MODE_AUTO`.
const META_KEEP_SCROLL_POLICY := &"window_host_keep_scroll_policy"

var _windows: Dictionary = {}  # kind -> GameWindow
var _shown_subject: Dictionary = {}  # kind -> subject currently rendered in _windows[kind]
var _history: Array = []  # [{kind, subject, section}]
var _history_titles: Array[String] = []  # parallel localized titles for dynamic Back/Forward tips
var _at: int = -1
var _opener: Control = null
var _exit_tween: Tween = null
var _exiting: bool = false
var _saved_mouse_filter: Control.MouseFilter = Control.MOUSE_FILTER_STOP
class _ClampedHolder extends Container:
	## Holds registered [GameWindow] panels strictly inside Z6's anchored slot without letting a tall
	## child's minimum size expand [WindowHost] past Z6's bottom anchor (Z3/Z4 or viewport bottom),
	## and without letting an unexpectedly wide child blow [WindowHost] past its allocated width ceiling.
	var max_width_px: float = -1.0

	func _get_minimum_size() -> Vector2:
		var max_x: float = 0.0
		for c in get_children():
			if c is Control and (c as Control).visible:
				max_x = maxf(max_x, (c as Control).get_combined_minimum_size().x)
		if max_width_px >= 0.0:
			max_x = minf(max_x, max_width_px)
		return Vector2(max_x, 0.0)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_SORT_CHILDREN:
			var rect := Rect2(Vector2.ZERO, size)
			for c in get_children():
				if c is Control and (c as Control).visible:
					fit_child_in_rect(c as Control, rect)


var _header_banner := PanelContainer.new()
var _back := Button.new()
var _fwd := Button.new()
var _win_icon_frame := PanelContainer.new()
var _win_icon := TextureRect.new()
var _title := Label.new()
var _close := Button.new()
var _holder := _ClampedHolder.new()
var _exit_blocker := Control.new()


func _init() -> void:
	visible = false
	clip_contents = false
	var box := _UI.vbox(null, 6)
	box.clip_contents = false
	add_child(box)
	_header_banner.name = "HeaderBanner"
	_header_banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	refresh_theme_chrome()
	box.add_child(_header_banner)
	var frame := _UI.hbox(_header_banner, 6, "HeaderRow", true)
	_back.text = "<"
	_UI.ctl(_back, {"a11y": _t("ui.menu.back"), "tip": _t("ui.host.back_alt")})
	_style_chrome_button(_back)
	WindowUiHelpers.set_ui_audio_silent(_back)
	_back.pressed.connect(back)
	frame.add_child(_back)
	_fwd.text = ">"
	_UI.ctl(_fwd, {"a11y": _t("ui.host.forward"), "tip": _t("ui.host.forward_alt")})
	_style_chrome_button(_fwd)
	WindowUiHelpers.set_ui_audio_silent(_fwd)
	_fwd.pressed.connect(forward)
	frame.add_child(_fwd)
	_win_icon_frame.name = "WindowIconFrame"
	_win_icon_frame.add_theme_stylebox_override(&"panel", _UI.sb(Color("#1A0F0A"), Illustrated.BRASS, 1, 3, 2.0, 2.0))
	_win_icon_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_win_icon_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_win_icon_frame.visible = false
	_win_icon.name = "WindowIcon"
	_win_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_win_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_win_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_win_icon.custom_minimum_size = Vector2(28, 28)
	_win_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_win_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_win_icon_frame.add_child(_win_icon)
	frame.add_child(_win_icon_frame)
	_title.name = "WindowTitle"
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_title.theme_type_variation = &"WoodHeading"
	_title.add_theme_color_override(&"font_color", Illustrated.BONE)
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	frame.add_child(_title)
	_close.text = "×"
	_UI.ctl(_close, {"a11y": _t("ui.focus.close"), "tip": _t("ui.focus.close_esc")})
	_style_chrome_button(_close)
	WindowUiHelpers.set_ui_audio_silent(_close)
	_close.pressed.connect(close_panel)
	frame.add_child(_close)
	_holder.name = "WindowContentHolder"
	_holder.clip_contents = true
	_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_holder)
	_exit_blocker.name = "ExitFadeInputBlocker"
	_exit_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	_exit_blocker.focus_mode = Control.FOCUS_NONE
	_exit_blocker.visible = false
	add_child(_exit_blocker)


## Rebuilds HiDPI-sensitive host chrome (e.g. header ribbon nine-slice when UiScale crosses 1.5x live).
func refresh_theme_chrome() -> void:
	var banner_sb: StyleBox = RosewoodTheme.header_ribbon_stylebox()
	if banner_sb is StyleBoxTexture or banner_sb is _UiThemeAssets.HiDpiNineSliceStyleBox:
		banner_sb.content_margin_left = 14.0
		banner_sb.content_margin_right = 14.0
		banner_sb.content_margin_top = 5.0
		banner_sb.content_margin_bottom = 5.0
	elif banner_sb is StyleBoxFlat:
		var flat_sb := banner_sb as StyleBoxFlat
		flat_sb.bg_color = Color("#24150E")
		flat_sb.border_color = Illustrated.BRASS
		flat_sb.set_border_width_all(1)
		flat_sb.border_width_bottom = 2
		flat_sb.set_corner_radius_all(3)
		flat_sb.content_margin_left = 8.0
		flat_sb.content_margin_right = 8.0
		flat_sb.content_margin_top = 5.0
		flat_sb.content_margin_bottom = 5.0
	_header_banner.add_theme_stylebox_override(&"panel", banner_sb)


## Styles header chrome icon buttons (<, >, ×) as uniform carved rosewood and antique-brass buttons in all states,
## including disabled, so history arrows match the close button instead of fading into pale rectangles on parchment.
static func _style_chrome_button(b: Button) -> void:
	_UI.style_chrome_btn(b)


## Adds window [param w] under its kind.
func register(w: GameWindow) -> void:
	_windows[w.kind()] = w
	if loc != null:
		w.loc = loc
	w.visible = false
	w.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	w.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_holder.add_child(w)
	var k: String = w.kind()
	w.action_requested.connect(
		func(action: String, args: Array):
			if not _exiting:
				action_requested.emit(k, action, args)
	)
	w.open_requested.connect(
		func(kind: String, subject: String, sect: String):
			if not _exiting:
				open(kind, subject, sect)
	)
	for sig_name in ["tab_selected", "book_selected", "filter_selected"]:
		if w.has_signal(sig_name):
			w.connect(sig_name, func(_sub: String): sync_title())
	if w.has_signal("setting_changed"):
		w.connect(
			"setting_changed",
			func(key: String, val: Variant):
				if not _exiting:
					setting_changed.emit(key, val)
		)
	if w.has_signal("preferred_width_changed"):
		w.connect(
			"preferred_width_changed",
			func():
				if visible and current() == w:
					_apply_window_width(w)
		)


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
		_history_titles.clear()
		for _i in _history.size():
			_history_titles.append("")
		sync_title()
		_sync_arrows()


func _refresh_chrome_locale() -> void:
	_UI.ctl(_back, {"a11y": _t("ui.menu.back")})
	_UI.ctl(_fwd, {"a11y": _t("ui.host.forward")})
	_UI.ctl(_close, {"a11y": _t("ui.focus.close"), "tip": _t("ui.focus.close_esc")})
	_sync_arrows()


func _sync_header_visuals(w: GameWindow, title_text: String) -> void:
	_title.text = title_text
	accessibility_name = title_text
	var icon_id: String = UiSymbols.window_icon_id(w.kind()) if w != null else ""
	var tex: Texture2D = UiSymbols.tex(icon_id) if icon_id != "" else null
	_win_icon.texture = tex
	_win_icon_frame.visible = tex != null
	if _at >= 0 and _at < _history_titles.size():
		_history_titles[_at] = title_text


## Refreshes the frame title and emblem from the currently shown window (e.g. after switching a sub-tab).
func sync_title() -> void:
	var w: GameWindow = current()
	if w == null:
		return
	_sync_header_visuals(w, w.window_title(w.view))


## True when the host has a window of [param kind].
func has_kind(kind: String) -> bool:
	return _windows.has(kind)


## The window of [param kind] (null when none).
func window(kind: String) -> GameWindow:
	return _windows.get(kind)


func _exit_tree() -> void:
	_stop_exit_fade()
	_UI.stop_entrance_fade(self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and (not visible or (is_inside_tree() and not is_visible_in_tree())):
		_stop_exit_fade()
		_UI.stop_entrance_fade(self)
	elif what == NOTIFICATION_RESIZED and _holder != null:
		_sync_holder_width_ceiling()
		_holder.queue_sort()


func _is_reduced_motion() -> bool:
	var w: GameWindow = current()
	var child_v: Variant = w.get("reduced_motion") if w != null else false
	var child_rm: bool = child_v is bool and (child_v as bool)
	return _UI.is_reduced_motion(reduced_motion or child_rm)


func _should_animate_exit() -> bool:
	if EXIT_FADE_SEC <= 0.0 or _is_reduced_motion():
		return false
	if _UI.is_headless_runtime() or _UI._is_screenshot_run():
		return false
	return is_inside_tree()


func _stop_exit_fade() -> void:
	if _exit_tween != null and _exit_tween.is_valid():
		_exit_tween.kill()
	_exit_tween = null
	_exit_blocker.visible = false
	if _exiting:
		_exiting = false
		mouse_filter = _saved_mouse_filter
	modulate.a = 1.0


func _finish_exit_fade() -> void:
	_exit_tween = null
	_exiting = false
	_exit_blocker.visible = false
	visible = false
	_sync_holder_layout(null)
	modulate.a = 1.0
	mouse_filter = _saved_mouse_filter


## True while the panel is running its 0.10 s exit fade-out (FP-48; ExitFadeInputBlocker blocks ghost clicks on fading buttons).
func is_exiting() -> bool:
	return _exiting


## Opens window [param kind] about [param subject], scrolled to [param section]; [param opener] gets focus back on
## close (kept from the first open while the host stays open). Returns false when it could not be read.
func open(kind: String, subject: String = "", section: String = "", opener: Control = null) -> bool:
	if not _windows.has(kind):
		unknown_requested.emit(kind, subject, section)
		return false
	var was_visible: bool = visible and not _exiting
	# Re-opened during the exit fade: resume from the current alpha instead of blinking back to 0 (motion review F3).
	var was_exiting: bool = _exiting
	var resume_alpha: float = modulate.a
	if not _show(kind, subject, section):
		return false
	_stop_exit_fade()
	if not was_visible or opener != null:
		_opener = opener if opener != null else _opener
	# History: drop forward entries, then append (a repeat of the current entry only updates its section).
	var entry := {"kind": kind, "subject": subject, "section": section}
	if _at >= 0 and _at < _history.size() and _history[_at].kind == kind and _history[_at].subject == subject:
		_history[_at] = entry
		while _history_titles.size() < _history.size():
			_history_titles.append("")
		_history_titles[_at] = _title.text
	else:
		_history = _history.slice(0, _at + 1)
		_history_titles = _history_titles.slice(0, mini(_at + 1, _history_titles.size()))
		while _history_titles.size() < _history.size():
			_history_titles.append("")
		_history.append(entry)
		_history_titles.append(_title.text)
		while _history.size() > history_max:
			_history.pop_front()
			if not _history_titles.is_empty():
				_history_titles.pop_front()
		_at = _history.size() - 1
	_sync_arrows()
	visible = true
	if was_exiting:
		_UI.resume_entrance_fade(self, resume_alpha, _is_reduced_motion())
	elif not was_visible:
		_UI.play_entrance_fade(self, _is_reduced_motion(), _UI.ENTRANCE_FADE_DEFAULT_SEC, Vector2(-8.0, 0.0))
	else:
		_UI.stop_entrance_fade(self)
	var f: Control = _windows[kind].first_focus()
	if f != null:
		(_windows[kind] as GameWindow).focus_later(f)
	return true


## Opens window [param kind] with a prepared view dictionary [param v] (for display-only screenshot fixtures).
func open_view(kind: String, v: Dictionary, section: String = "", opener: Control = null) -> bool:
	if not _windows.has(kind) or v.is_empty():
		return false
	_stop_exit_fade()
	_UI.stop_entrance_fade(self)
	for k in _windows:
		(_windows[k] as Control).visible = k == kind
	var w: GameWindow = _windows[kind]
	_sync_holder_layout(w)
	w.show_view(v, section, bool(is_locked.call()))
	_shown_subject[kind] = ""
	_sync_holder_layout(w)
	_apply_window_width(w)
	_sync_header_visuals(w, w.window_title(v))
	if not visible or opener != null:
		_opener = opener if opener != null else _opener
	var entry := {"kind": kind, "subject": "", "section": section}
	_history = _history.slice(0, _at + 1)
	_history_titles = _history_titles.slice(0, mini(_at + 1, _history_titles.size()))
	while _history_titles.size() < _history.size():
		_history_titles.append("")
	_history.append(entry)
	_history_titles.append(_title.text)
	while _history.size() > history_max:
		_history.pop_front()
		if not _history_titles.is_empty():
			_history_titles.pop_front()
	_at = _history.size() - 1
	_sync_arrows()
	visible = true
	shown.emit(kind, "")
	return true


## Re-reads and rebuilds the current window in place (after a job); keeps its scroll position.
func refresh() -> void:
	if not visible or _exiting or _at < 0:
		return
	var e: Dictionary = _history[_at]
	var w: GameWindow = _windows[e.kind]
	var y: int = w.scroll.scroll_vertical
	if _show(str(e.kind), str(e.subject), "", true):
		_restore_scroll.call_deferred(w, y)
	elif not bool(is_busy.call()):
		for k in _windows:
			(_windows[k] as Control).visible = k == str(e.kind)
		_shown_subject.erase(str(e.kind))
		_sync_holder_layout(w)
		w.show_view({"gone": true}, "", true)
		_sync_holder_layout(w)
		_apply_window_width(w)
		_sync_header_visuals(w, w.window_title(w.view))


## Steps back in the history.
func back() -> void:
	if _exiting:
		return
	if _at > 0:
		var prev_e: Dictionary = _history[_at]
		navigating_away.emit(str(prev_e.kind), str(prev_e.subject))
		_at -= 1
		_step()


## Steps forward in the history.
func forward() -> void:
	if _exiting:
		return
	if _at < _history.size() - 1:
		var prev_e: Dictionary = _history[_at]
		navigating_away.emit(str(prev_e.kind), str(prev_e.subject))
		_at += 1
		_step()


## Closes the host and returns focus to the opener (0.10 s fade in live interactive play;
## strictly 0 ms instant under reduced_motion, headless, or screenshot runs — FP-48).
func close_panel() -> void:
	if not visible or _exiting:
		return
	_UI.stop_entrance_fade(self)
	if _opener != null and is_instance_valid(_opener) and _opener.is_inside_tree() and _opener.is_visible_in_tree():
		_opener.grab_focus()
	elif is_inside_tree() and get_viewport() != null:
		var foc: Control = get_viewport().gui_get_focus_owner()
		if owns(foc):
			foc.release_focus()
	_opener = null
	if not _should_animate_exit():
		visible = false
		_sync_holder_layout(null)
		closed.emit()
		return
	# ExitFadeInputBlocker (MOUSE_FILTER_STOP) sits on top during the 0.10 s fade to block ghost clicks on fading buttons.
	_saved_mouse_filter = mouse_filter
	_exiting = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_exit_blocker.visible = true
	move_child(_exit_blocker, get_child_count() - 1)
	closed.emit()
	if not _exiting:
		return
	_exit_tween = create_tween()
	_exit_tween.tween_property(self, "modulate:a", 0.0, EXIT_FADE_SEC).set_custom_interpolator(UiMotion.ease_out)
	_exit_tween.tween_callback(_finish_exit_fade)


## Clears navigation history, opener focus target, and all cached window views on Load / New Game.
func reset_session() -> void:
	var was_open: bool = visible and not _exiting
	_stop_exit_fade()
	_UI.stop_entrance_fade(self)
	visible = false
	_opener = null
	_history.clear()
	_history_titles.clear()
	_shown_subject.clear()
	_at = -1
	_win_icon.texture = null
	_win_icon_frame.visible = false
	_title.text = ""
	accessibility_name = ""
	_sync_arrows()
	for k in _windows:
		var w: GameWindow = _windows[k] as GameWindow
		if w != null:
			w.visible = false
			w.reset_session()
	_sync_holder_layout(null)
	if was_open:
		closed.emit()


## The shown window's kind ("" when closed).
func current_kind() -> String:
	return str(_history[_at].kind) if (visible and not _exiting and _at >= 0) else ""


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
	if not visible or _exiting or not (event is InputEventKey or event is InputEventMouseButton) or not event.is_pressed():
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
	_stop_exit_fade()
	var e: Dictionary = _history[_at]
	if not _show(str(e.kind), str(e.subject), str(e.section)):
		var w: GameWindow = _windows[e.kind]
		for k in _windows:
			(_windows[k] as Control).visible = k == str(e.kind)
		var keep_cached: bool = (
			bool(is_busy.call())
			and _shown_subject.has(str(e.kind))
			and str(_shown_subject.get(str(e.kind), "")) == str(e.subject)
			and not w.view.is_empty()
		)
		if not keep_cached:
			_shown_subject.erase(str(e.kind))
			_sync_holder_layout(w)
			w.show_view({"gone": true}, "", true)
		_sync_holder_layout(w)
		_apply_window_width(w)
		_sync_header_visuals(w, w.window_title(w.view))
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
	_sync_holder_layout(w)
	w.show_view(v, section, bool(is_locked.call()))
	_shown_subject[kind] = subject
	_sync_holder_layout(w)
	_apply_window_width(w)
	_sync_header_visuals(w, w.window_title(v))
	shown.emit(kind, subject)
	return true


## Recomputes [member anchor_right] for the active window (called on viewport resize or when a side wing toggles).
func sync_width() -> void:
	var w: GameWindow = current()
	if w != null:
		_apply_window_width(w)


func _allocated_slot_width() -> float:
	var parent_w: float = 0.0
	var p: Node = get_parent()
	if p is Control:
		parent_w = (p as Control).size.x
	if parent_w <= 0.0 and is_inside_tree():
		parent_w = get_viewport_rect().size.x
	if parent_w <= 0.0:
		return 0.0
	return maxf(0.0, parent_w * (anchor_right - anchor_left) + offset_right - offset_left)


func _panel_horizontal_margin() -> float:
	var psb: StyleBox = get_theme_stylebox(&"panel")
	if psb != null:
		return maxf(0.0, psb.get_margin(SIDE_LEFT) + psb.get_margin(SIDE_RIGHT))
	return 0.0


func _sync_holder_width_ceiling() -> void:
	if _holder == null:
		return
	var slot_w: float = _allocated_slot_width()
	var cap: float = maxf(0.0, slot_w - _panel_horizontal_margin()) if slot_w > 0.0 else -1.0
	if not is_equal_approx(_holder.max_width_px, cap):
		_holder.max_width_px = cap
		_holder.update_minimum_size()


func _sync_holder_layout(w: GameWindow) -> void:
	# Clip inner window contents strictly to Z6's anchored slot so no dense table can bleed over Z3/Z4 or past
	# y = 720, while preserving exterior right-edge chrome (e.g. ProvinceWindow's WorksWingToggle) and host shadows.
	_holder.clip_contents = w == null or not w.has_method("sync_exterior_chrome")
	if w != null and w.scroll != null:
		var keep_scroll_policy: bool = (
			bool(w.get_meta(META_KEEP_SCROLL_POLICY, false))
			or bool(w.scroll.get_meta(META_KEEP_SCROLL_POLICY, false))
			or bool(w.get_meta(&"keep_scroll_policy", false))
			or bool(w.scroll.get_meta(&"keep_scroll_policy", false))
		)
		if not keep_scroll_policy:
			w.scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
			w.scroll.custom_minimum_size.y = 0.0
	_sync_holder_width_ceiling()
	_holder.queue_sort()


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
			_sync_holder_width_ceiling()
			if w.has_method("sync_exterior_chrome"):
				w.call("sync_exterior_chrome")
				if w.is_inside_tree():
					w.call_deferred("sync_exterior_chrome")
			return
	anchor_right = base_share
	_sync_holder_width_ceiling()
	if w.has_method("sync_exterior_chrome"):
		w.call("sync_exterior_chrome")
		if w.is_inside_tree():
			w.call_deferred("sync_exterior_chrome")


func _history_label(idx: int) -> String:
	if idx < 0 or idx >= _history.size():
		return ""
	if idx < _history_titles.size() and _history_titles[idx] != "":
		return _history_titles[idx]
	var e: Dictionary = _history[idx]
	var k: String = str(e.get("kind", ""))
	var w: GameWindow = _windows.get(k) as GameWindow
	if w != null:
		var wt: String = w.window_title(w.view)
		if wt != "":
			return wt
	return _t_dyn(k.capitalize())


func _nav_tip(base_alt: String, target_label: String) -> String:
	if target_label == "":
		return base_alt
	var paren_idx: int = base_alt.find(" (")
	if paren_idx > 0:
		return "%s: %s%s" % [base_alt.substr(0, paren_idx), target_label, base_alt.substr(paren_idx)]
	return "%s: %s" % [base_alt, target_label]


func _sync_arrows() -> void:
	_back.disabled = _at <= 0
	_fwd.disabled = _at >= _history.size() - 1
	var prev_lbl: String = _history_label(_at - 1) if _at > 0 else ""
	var next_lbl: String = _history_label(_at + 1) if (_at >= 0 and _at < _history.size() - 1) else ""
	TooltipLayer.set_tip(_back, _nav_tip(_t("ui.host.back_alt"), prev_lbl))
	TooltipLayer.set_tip(_fwd, _nav_tip(_t("ui.host.forward_alt"), next_lbl))


func _restore_scroll(w: GameWindow, y: int) -> void:
	if is_instance_valid(w) and is_instance_valid(w.scroll):
		w.scroll.scroll_vertical = y
