class_name InputGuards
extends RefCounted
## Godot 4.7.1 AccessKit tri-state accessibility queries and Vietnamese IME / focus input guards.
##
## Design: [code]design/gdd/localization.md[/code] Rules 8, 12; [code]AC-L10N-16[/code], [code]AC-L10N-20[/code];
## [code]docs/architecture/adr-0010-string-externalization.md[/code] Decision 5 (Probes #4).
##
## Critical Godot 4.7.1 invariants:
## 1. [code]DisplayServer.accessibility_*()[/code] returns tri-state [int] ([code]1[/code] enabled,
##    [code]0[/code] disabled, [code]-1[/code] unknown/headless). Because [code]-1[/code] is truthy
##    in GDScript, every helper strictly compares against [code]== 1[/code].
## 2. [code]DisplayServer.ime_get_text()[/code] and [code]ime_get_selection()[/code] log engine
##    [code]ERROR[/code]s in headless CI unless strictly guarded by
##    [code]DisplayServer.has_feature(DisplayServer.FEATURE_IME)[/code].
## 3. On Windows, Unikey and EVKey bypass TSF preedit and inject synthetic [code]Backspace[/code] +
##    [code]WM_CHAR[/code], making the [LineEdit]/[TextEdit] focus owner check authoritative alongside
##    the [code]FEATURE_IME[/code]-gated preedit check.

## Optional headless test hooks for simulating active OS/TSF IME composition without platform IME support.
static var _test_ime_active: bool = false
static var _test_ime_text: String = ""
static var _test_ime_selection: Vector2i = Vector2i.ZERO


## Returns true ONLY when AccessKit reports a screen reader is explicitly active ([code]== 1[/code]).
## Never treats unknown/headless [code]-1[/code] as truthy.
static func is_screen_reader_active() -> bool:
	return DisplayServer.accessibility_screen_reader_active() == 1


## Returns true ONLY when the OS explicitly requests increased contrast ([code]== 1[/code]).
## Never treats unknown/headless [code]-1[/code] as truthy.
static func should_increase_contrast() -> bool:
	return DisplayServer.accessibility_should_increase_contrast() == 1


## Returns true ONLY when the OS explicitly requests reduced animation ([code]== 1[/code]).
## Never treats unknown/headless [code]-1[/code] as truthy.
static func should_reduce_animation() -> bool:
	return DisplayServer.accessibility_should_reduce_animation() == 1


## Returns true ONLY when the OS explicitly requests reduced transparency ([code]== 1[/code]).
## Never treats unknown/headless [code]-1[/code] as truthy.
static func should_reduce_transparency() -> bool:
	return DisplayServer.accessibility_should_reduce_transparency() == 1


## Returns true when the main window exists and currently holds OS input focus.
## Godot 4.7.1 [code]DisplayServer.ime_get_text()[/code] / [code]ime_get_selection()[/code] index
## [code]windows[focused_window][/code] inside [code]DisplayServerWindows[/code] without checking
## existence, triggering a fatal [code]RBMap::operator[][/code] crash (signal 4) when unfocused.
static func _has_focused_main_window() -> bool:
	return (
		DisplayServer.get_window_list().has(DisplayServer.MAIN_WINDOW_ID)
		and DisplayServer.window_is_focused(DisplayServer.MAIN_WINDOW_ID)
	)


## Returns true when OS/TSF IME preedit composition is active, strictly gated by
## [constant DisplayServer.FEATURE_IME] and a focused main window so headless CI logs zero errors
## and unfocused Windows captures never hit Godot 4.7.1's [code]DisplayServerWindows[/code] RBMap crash.
static func is_ime_composing() -> bool:
	if _test_ime_active and (not _test_ime_text.is_empty() or _test_ime_selection.y > 0):
		return true
	if DisplayServer.has_feature(DisplayServer.FEATURE_IME) and _has_focused_main_window():
		if not DisplayServer.ime_get_text().is_empty() or DisplayServer.ime_get_selection().y > 0:
			return true
	return false


## Returns true whenever [param viewport] has a focused [LineEdit] or [TextEdit] (authoritative
## Windows guard for Unikey/EVKey) OR [method is_ime_composing] is true.
## Suppresses single-letter window hotkeys and arms first-Esc blur-before-close.
static func is_text_input_active(viewport: Viewport) -> bool:
	if viewport != null:
		var fo: Control = viewport.gui_get_focus_owner()
		if fo is LineEdit or fo is TextEdit or fo is SpinBox:
			return true
	return is_ime_composing()


## Convenience overload checking an explicit [Control] focus owner plus [method is_ime_composing].
static func is_control_text_input(owner_ctl: Control) -> bool:
	if owner_ctl is LineEdit or owner_ctl is TextEdit or owner_ctl is SpinBox:
		return true
	return is_ime_composing()


## Handles first-Esc blur/cancel: clears active test/IME composition and/or releases focus from a
## focused [LineEdit]/[TextEdit]/[SpinBox]. Returns true when an active text input or composition was cancelled.
static func cancel_text_input(viewport: Viewport) -> bool:
	var cancelled: bool = false
	if is_ime_composing():
		_test_ime_active = false
		_test_ime_text = ""
		_test_ime_selection = Vector2i.ZERO
		if DisplayServer.has_feature(DisplayServer.FEATURE_IME) and _has_focused_main_window():
			DisplayServer.window_set_ime_active(false)
			DisplayServer.window_set_ime_active(true)
		cancelled = true
	if viewport != null:
		var fo: Control = viewport.gui_get_focus_owner()
		if fo is LineEdit or fo is TextEdit or fo is SpinBox:
			fo.release_focus()
			cancelled = true
	return cancelled


## Sets deterministic simulated IME preedit state for headless GdUnit4 tests.
static func set_test_ime_preedit(text: String, selection: Vector2i = Vector2i.ZERO) -> void:
	_test_ime_text = text
	_test_ime_selection = selection
	_test_ime_active = (not text.is_empty()) or (selection.y > 0)


## Clears any simulated IME preedit state after headless tests.
static func clear_test_ime_preedit() -> void:
	_test_ime_active = false
	_test_ime_text = ""
	_test_ime_selection = Vector2i.ZERO
