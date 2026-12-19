class_name FullScreenHost
extends PanelContainer
## A full screen (design/ux/hud.md Layout Zones: "Full screens ... replace the map and all zones except Z1"): a board
## over everything below the top bar, a "← Back to map" button (HUD element 26) and one [GameWindow] centred in a
## parchment column. Like [WindowHost] it never reads the session: [member reader] returns the view. Esc inside the
## screen cancels an armed confirm first, then goes back.

## The player asked to go back to the map.
## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
const _UI := preload("res://src/ui/windows/window_ui_helpers.gd")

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
## Emitted when a full screen becomes active via [method open] or [method open_view].
signal opened(kind: String, subject: String)
## Emitted when the full-screen host transitions from visible to hidden via [method close_screen] or [method reset_session].
signal closed(kind: String)

## Returns the view of the screen's window: func(kind, subject) -> Dictionary.
var reader: Callable = func(_k: String, _s: String) -> Dictionary: return {}
## Returns true while an event waits (look-only).
var is_locked: Callable = func() -> bool: return false
## Returns true while a background worker job owns the session (matches [WindowHost.is_busy]).
var is_busy: Callable = func() -> bool: return false
## Explicit container injected by [MapScreen] to host the opaque full-bleed backdrop behind Z1 (avoids anchor heuristics).
var backdrop_parent: Control = null
## Reduced-motion flag propagated from PlayerSettings (bypasses entrance fade when true).
var reduced_motion: bool = false

var _screens: Dictionary = {}
var _current: GameWindow = null
var _subject: String = ""
var _top_bar := PanelContainer.new()
var _screen_icon_frame := PanelContainer.new()
var _screen_icon := TextureRect.new()
var _title := Label.new()
var _back := Button.new()
var _res_pill := PanelContainer.new()
var _stones_box := HBoxContainer.new()
var _stones_lbl := Label.new()
var _res_sep := ColorRect.new()
var _season_box := HBoxContainer.new()
var _season_icon := TextureRect.new()
var _season_lbl := Label.new()
var _context_box := HBoxContainer.new()
var _context_icon := TextureRect.new()
var _context_lbl := Label.new()
var _context_active: bool = false
var _context_explicit: bool = false
var _cached_season_text: String = ""
var _cached_season_idx: int = 0
var _box := VBoxContainer.new()
var _column := PanelContainer.new()
var _backdrop: ColorRect = null
var _syncing_width: bool = false
var _exit_tween: Tween = null
var _exiting: bool = false
var _exit_blocker := Control.new()

const BACKDROP := Color("#1A0F0A")
const EXIT_FADE_SEC: float = UiMotion.EXIT_SEC
const ROSEWOOD_TEX_PATH := "res://assets/ui/textures/tex_rosewood.png"
const BACKDROP_WOOD_MODULATE := Color(0.32, 0.25, 0.20, 0.96)
const SEASON_SYM_IDS := ["season_spring", "season_summer", "season_autumn", "season_winter"]
const TOP_BAR_BOTTOM := 72.0  # Z1 top bar (BAR_TOP 16 + bar_h 56): flush below it with zero map bleed


static func _rosewood_tex() -> Texture2D:
	return load(ROSEWOOD_TEX_PATH) as Texture2D if ResourceLoader.exists(ROSEWOOD_TEX_PATH) else null


func _init() -> void:
	visible = false
	clip_contents = true
	theme_type_variation = &"WoodPanel"  # opaque: the map and the other zones are hidden behind it (hud.md full screens)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var rw_tex: Texture2D = _rosewood_tex()
	if rw_tex != null:
		var bg_tex := StyleBoxTexture.new()
		bg_tex.texture = rw_tex
		bg_tex.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
		bg_tex.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
		bg_tex.modulate_color = BACKDROP_WOOD_MODULATE
		bg_tex.content_margin_left = 14.0
		bg_tex.content_margin_right = 14.0
		bg_tex.content_margin_top = 4.0
		bg_tex.content_margin_bottom = 10.0
		add_theme_stylebox_override(&"panel", bg_tex)
	else:
		var bg := _UI.sb(BACKDROP, Illustrated.BRASS_DIM)
		bg.border_width_top = 1
		bg.content_margin_left = 14
		bg.content_margin_right = 14
		bg.content_margin_top = 4
		bg.content_margin_bottom = 10
		add_theme_stylebox_override(&"panel", bg)
	_box.add_theme_constant_override("separation", 6)
	_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_box)
	_top_bar.name = "FullScreenTopBar"
	_top_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var top_sb := _UI.sb(Color("#24150E"), Illustrated.BRASS, 1, 3, 10.0, 2.0, 2, Color(0.05, 0.03, 0.02, 0.35))
	top_sb.border_width_bottom = 2
	_top_bar.add_theme_stylebox_override(&"panel", top_sb)
	_box.add_child(_top_bar)
	var top := _UI.hbox(_top_bar, 10, "TopBarRow", true)
	var left_slot := _UI.hbox(top, 6, "TopLeftSlot", true)
	left_slot.alignment = BoxContainer.ALIGNMENT_BEGIN
	_back.text = "← " + _t("ui.fullhost.back_to_map")
	_back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_back.custom_minimum_size = Vector2(0, 28)
	_UI.ctl(_back, {"a11y": _t("ui.fullhost.back_to_the_map"), "tip": _t("ui.fight.back_to_the_map_esc")})
	WindowUiHelpers.set_ui_audio_silent(_back)
	_back.pressed.connect(request_back)
	left_slot.add_child(_back)
	var center_slot := _UI.hbox(top, 8, "TopCenterSlot")
	center_slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	center_slot.alignment = BoxContainer.ALIGNMENT_CENTER
	_screen_icon_frame.name = "ScreenCrestFrame"
	_screen_icon_frame.add_theme_stylebox_override(&"panel", _UI.sb(Color("#1A0F0A"), Illustrated.BRASS, 1, 3, 2.0, 2.0))
	_screen_icon_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_screen_icon_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen_icon_frame.visible = false
	_screen_icon.name = "ScreenCrest"
	_screen_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_screen_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_screen_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_screen_icon.custom_minimum_size = Vector2(24, 24)
	_screen_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_screen_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen_icon_frame.add_child(_screen_icon)
	center_slot.add_child(_screen_icon_frame)
	_title.name = "FullScreenTitle"
	_title.theme_type_variation = &"WoodHeading"
	_UI.ctl(_title, {"fc": Illustrated.BONE, "sfv": Control.SIZE_SHRINK_CENTER, "halign": HORIZONTAL_ALIGNMENT_CENTER})
	center_slot.add_child(_title)
	var right_slot := _UI.hbox(top, 6, "TopRightSlot", true)
	right_slot.alignment = BoxContainer.ALIGNMENT_END
	_res_pill.name = "HeaderResourcesPill"
	_res_pill.add_theme_stylebox_override(&"panel", _UI.sb(Color("#1A0F0A"), Illustrated.BRASS_DIM, 1, 3, 8.0, 3.0))
	_res_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_res_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_res_pill.visible = false
	var res_row := _UI.hbox(_res_pill, 10, "HeaderResourcesRow")
	res_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stones_box.name = "HeaderStones"
	_stones_box.add_theme_constant_override(&"separation", 4)
	_stones_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var stone_tex: Texture2D = UiSymbols.tex("linh_thach")
	if stone_tex != null:
		var stone_ic: TextureRect = _UI.tex_rect(
			_stones_box, stone_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "StonesIcon"
		)
		stone_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		stone_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stones_lbl.name = "StonesLabel"
	_stones_lbl.add_theme_font_size_override(&"font_size", 14)
	_stones_lbl.add_theme_color_override(&"font_color", Illustrated.BONE)
	_stones_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_stones_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stones_box.add_child(_stones_lbl)
	res_row.add_child(_stones_box)
	_res_sep.name = "HeaderResSep"
	_res_sep.color = Color(Illustrated.BRASS_DIM, 0.65)
	_res_sep.custom_minimum_size = Vector2(1, 14)
	_res_sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_res_sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	res_row.add_child(_res_sep)
	_season_box.name = "HeaderSeason"
	_season_box.add_theme_constant_override(&"separation", 4)
	_season_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_season_icon.name = "SeasonIcon"
	_season_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_season_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_season_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_season_icon.custom_minimum_size = Vector2(16, 16)
	_season_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_season_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_season_box.add_child(_season_icon)
	_season_lbl.name = "SeasonLabel"
	_season_lbl.add_theme_font_size_override(&"font_size", 14)
	_season_lbl.add_theme_color_override(&"font_color", Illustrated.BONE)
	_season_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_season_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_season_box.add_child(_season_lbl)
	res_row.add_child(_season_box)
	_stones_box.visible = false
	_res_sep.visible = false
	_season_box.visible = false
	_context_box.name = "HeaderContext"
	_context_box.add_theme_constant_override(&"separation", 5)
	_context_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_context_box.visible = false
	_context_icon.name = "ContextIcon"
	_context_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_context_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_context_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_context_icon.custom_minimum_size = Vector2(16, 16)
	_context_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_context_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_context_icon.visible = false
	_context_box.add_child(_context_icon)
	_context_lbl.name = "ContextLabel"
	_context_lbl.add_theme_font_size_override(&"font_size", 13)
	_context_lbl.add_theme_color_override(&"font_color", Illustrated.BONE)
	_context_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_context_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_context_lbl.clip_text = false
	_context_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_context_box.add_child(_context_lbl)
	res_row.add_child(_context_box)
	right_slot.add_child(_res_pill)
	var centre := _UI.hbox(_box)
	centre.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for i in 2:
		var pad := Control.new()
		_UI.ctl(pad, {"sfh": Control.SIZE_EXPAND_FILL, "mf": Control.MOUSE_FILTER_IGNORE})
		centre.add_child(pad)
	_column.theme_type_variation = &"WindowPanel"
	_column.clip_contents = true
	_UI.ctl(_column, {"min": Vector2(900, 0), "sfv": Control.SIZE_EXPAND_FILL})
	centre.add_child(_column)
	centre.move_child(_column, 1)
	_exit_blocker.name = "ExitFadeInputBlocker"
	_exit_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	_exit_blocker.focus_mode = Control.FOCUS_NONE
	_exit_blocker.visible = false
	add_child(_exit_blocker)
	resized.connect(_on_host_resized)


## Adds the full screen [param w] under its kind.
func register(w: GameWindow) -> void:
	_screens[w.kind()] = w
	if loc != null:
		w.loc = loc
	w.visible = false
	_column.add_child(w)
	var k: String = w.kind()
	w.action_requested.connect(
		func(a: String, args: Array):
			if not _exiting:
				action_requested.emit(k, a, args)
	)
	w.open_requested.connect(
		func(kind: String, sub: String, sec: String):
			if not _exiting:
				open_requested.emit(kind, sub, sec)
	)
	if w.has_signal("setting_changed"):
		w.connect(
			"setting_changed",
			func(key: String, val: Variant):
				if not _exiting:
					setting_changed.emit(key, val)
		)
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
		if not _context_explicit:
			_apply_default_header_context(_current.kind(), _current.view)


func _restore_scroll(w: GameWindow, y: int) -> void:
	if is_instance_valid(w) and is_instance_valid(w.scroll):
		w.scroll.scroll_vertical = y


func _refresh_chrome_locale() -> void:
	_back.text = "← " + _t("ui.fullhost.back_to_map")
	_UI.ctl(_back, {"a11y": _t("ui.fullhost.back_to_the_map"), "tip": _t("ui.fight.back_to_the_map_esc")})


## Shows or hides the top-left `← Back to map` button (hidden during post-death SuccessionScreen; MP-33).
func set_back_visible(on: bool) -> void:
	_back.visible = on
	_back.disabled = not on


## True when the top-left `← Back to map` button is currently visible.
func is_back_visible() -> bool:
	return _back.visible


## Backwards-compatibility hook; Z1 top bar already displays global Spirit Stones and Season Date
## directly above this host, so duplicate global values stay hidden (use [method set_header_context]
## for screen-specific contextual metrics). Caches the season label as a fallback badge when a screen
## supplies no screen-specific context metric.
func set_header_resources(_stones_text: String, season_text: String = "", season_idx: int = 0) -> void:
	_cached_season_text = season_text.strip_edges()
	_cached_season_idx = season_idx
	_stones_lbl.text = ""
	_stones_box.visible = false
	_season_lbl.text = ""
	_season_box.visible = false
	_season_icon.texture = null
	_season_icon.visible = false
	_res_sep.visible = false
	if not _context_active:
		if _current != null and visible and not _context_explicit:
			_apply_default_header_context(_current.kind(), _current.view)
		if not _context_active:
			_res_pill.visible = false
			_res_pill.accessibility_name = ""


## Displays a screen-contextual metric pill on the right side of the sub-header (e.g. workshop
## furnace or seal status), or hides the right pill cleanly when [param text] is empty.
func set_header_context(text: String, icon_id: String = "") -> void:
	_context_explicit = text.strip_edges() != ""
	_apply_header_context_pill(text, icon_id)


func _apply_header_context_pill(text: String, icon_id: String = "") -> void:
	var clean: String = text.strip_edges()
	_stones_box.visible = false
	_res_sep.visible = false
	_season_box.visible = false
	_context_active = clean != ""
	_context_lbl.text = clean
	var c_tex: Texture2D = UiSymbols.tex(icon_id) if (_context_active and icon_id != "") else null
	_context_icon.texture = c_tex
	_context_icon.visible = c_tex != null
	_context_box.visible = _context_active
	_res_pill.visible = _context_active
	_res_pill.accessibility_name = clean


## Derives a concise, zero-overflow right-slot context badge from [param kind] and [param v] (MP-33 / UV-09).
func _apply_default_header_context(kind: String, v: Dictionary) -> void:
	var txt: String = ""
	var ic: String = UiSymbols.window_icon_id(kind)
	match kind:
		"abode":
			var slots_n: int = int(v.get("slots", 0))
			if slots_n > 0:
				var used_n: int = int(v.get("used", 0))
				var dens_d: Dictionary = v.get("density", {}) if v.get("density") is Dictionary else {}
				var dens_tot: float = float(dens_d.get("total", 1.0))
				txt = _t("ui.fullhost.ctx_abode", {"p0": used_n, "p1": slots_n, "p2": "%.2f" % dens_tot})
			elif str(v.get("place_name", "")) != "":
				txt = str(v.get("place_name", ""))
		"dao_do":
			if v.has("points"):
				txt = _t("ui.fullhost.ctx_dao_do", {"p0": int(v.get("points", 0))})
		"tribulation":
			var prev_d: Dictionary = v.get("preview", {}) if v.get("preview") is Dictionary else {}
			var asc_d: Dictionary = (
				v.get("ascension_preview", {}) if v.get("ascension_preview") is Dictionary else {}
			)
			var wc: int = int(
				prev_d.get(
					"wave_count",
					asc_d.get("wave_count", v.get("wave_count", Array(v.get("waves", [])).size()))
				)
			)
			if wc > 0:
				txt = _t("ui.fullhost.ctx_tribulation", {"p0": wc})
		_:
			var place_s: String = str(v.get("place_name", "")).strip_edges()
			if place_s != "":
				txt = place_s
			else:
				var realm_s: String = str(v.get("realm_label", "")).strip_edges()
				if realm_s != "":
					txt = realm_s
	if txt == "" and _cached_season_text != "":
		txt = _cached_season_text
		ic = SEASON_SYM_IDS[clampi(_cached_season_idx, 0, SEASON_SYM_IDS.size() - 1)]
	_apply_header_context_pill(txt, ic)


func _sync_header_crest(w: GameWindow) -> void:
	var icon_id: String = UiSymbols.window_icon_id(w.kind()) if w != null else ""
	var tex: Texture2D = UiSymbols.tex(icon_id) if icon_id != "" else null
	_screen_icon.texture = tex
	_screen_icon_frame.visible = tex != null


## Refreshes the full-screen header title and crest medallion from the active screen.
func sync_title() -> void:
	if _current == null:
		return
	_sync_header_crest(_current)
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
	_stop_exit_fade()
	_UI.stop_entrance_fade(self)
	if _backdrop != null and is_instance_valid(_backdrop):
		_UI.stop_entrance_fade(_backdrop)
		_backdrop.visible = false
		_backdrop.queue_free()
	_backdrop = null


func _is_reduced_motion() -> bool:
	var child_v: Variant = _current.get("reduced_motion") if _current != null else false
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
	_exiting = false
	_exit_blocker.visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	modulate.a = 1.0
	if _backdrop != null and is_instance_valid(_backdrop):
		_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
		_backdrop.modulate.a = 1.0


func _clear_active_screen_state() -> void:
	for k in _screens:
		var w: GameWindow = _screens[k] as GameWindow
		if w != null:
			w.visible = false
	_current = null
	_subject = ""
	_context_explicit = false


func _finish_exit_fade() -> void:
	_exit_tween = null
	_exiting = false
	_exit_blocker.visible = false
	visible = false
	modulate.a = 1.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	if _backdrop != null and is_instance_valid(_backdrop):
		_backdrop.visible = false
		_backdrop.modulate.a = 1.0
		_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_clear_active_screen_state()


## True while the host is running its 0.10 s exit fade-out (FP-48; ExitFadeInputBlocker blocks ghost clicks on fading buttons).
func is_exiting() -> bool:
	return _exiting


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		if visible:
			_apply_full_bleed()
		if not visible or (is_inside_tree() and not is_visible_in_tree()):
			var was_exiting: bool = _exiting
			_stop_exit_fade()
			if was_exiting:
				_clear_active_screen_state()
			_UI.stop_entrance_fade(self)
			if _backdrop != null and is_instance_valid(_backdrop):
				_UI.stop_entrance_fade(_backdrop)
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
	var host_parent: Node = (
		backdrop_parent if (backdrop_parent != null and is_instance_valid(backdrop_parent)) else get_parent()
	)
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
		var grain_tex: Texture2D = _rosewood_tex()
		if grain_tex != null:
			var grain := TextureRect.new()
			grain.name = "BackdropWoodGrain"
			grain.texture = grain_tex
			grain.stretch_mode = TextureRect.STRETCH_TILE
			grain.modulate = BACKDROP_WOOD_MODULATE
			grain.mouse_filter = Control.MOUSE_FILTER_IGNORE
			grain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			_backdrop.add_child(grain)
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
	var was_visible: bool = visible and not _exiting
	# Re-opened during the exit fade: resume from the current alpha instead of blinking back to 0 (motion review F3).
	var was_exiting: bool = _exiting
	var resume_alpha: float = modulate.a
	var resume_backdrop_alpha: float = _backdrop.modulate.a if _backdrop != null and is_instance_valid(_backdrop) else 1.0
	_stop_exit_fade()
	set_back_visible(true)
	_apply_full_bleed()
	_show(kind, v, section)
	_subject = subject
	visible = true
	_sync_backdrop()
	var rm: bool = _is_reduced_motion()
	if was_exiting:
		_UI.resume_entrance_fade(self, resume_alpha, rm)
		if _backdrop != null and is_instance_valid(_backdrop):
			_UI.resume_entrance_fade(_backdrop, resume_backdrop_alpha, rm)
	elif not was_visible:
		# FP-48: fade FullScreenBackdrop in lockstep with the screen so no opaque black flash precedes the fade.
		_UI.play_entrance_fade(self, rm)
		if _backdrop != null and is_instance_valid(_backdrop):
			_UI.play_entrance_fade(_backdrop, rm)
	else:
		_UI.stop_entrance_fade(self)
		if _backdrop != null and is_instance_valid(_backdrop):
			_UI.stop_entrance_fade(_backdrop)
	var f: Control = _current.first_focus()
	_current.focus_later(f if f != null else _back)
	opened.emit(kind, subject)
	return true


## Shows screen [param kind] from a view given directly (the fixture shots: nothing is read).
func open_view(kind: String, v: Dictionary) -> void:
	_stop_exit_fade()
	_UI.stop_entrance_fade(self)
	if _backdrop != null and is_instance_valid(_backdrop):
		_UI.stop_entrance_fade(_backdrop)
	set_back_visible(true)
	_apply_full_bleed()
	_show(kind, v, "")
	visible = true
	_sync_backdrop()
	opened.emit(kind, "")


## Re-reads the shown screen (after a job).
func refresh() -> void:
	if not visible or _exiting or _current == null:
		return
	var v: Dictionary = reader.call(_current.kind(), _subject)
	if not v.is_empty():
		var y: int = _current.scroll.scroll_vertical
		_show(_current.kind(), v, "")
		_restore_scroll.call_deferred(_current, y)


## The shown screen (null when closed).
func current() -> GameWindow:
	return _current if (visible and not _exiting) else null


## True when a screen is loaded in the host and not exiting (even if temporarily hidden, e.g. suspended for Wiki).
func has_suspended_screen() -> bool:
	return _current != null and not _exiting


## Shows [param lines] in the screen's reply strip.
func show_reply(lines: Array) -> void:
	if _current != null:
		_current.show_reply(lines)


## Esc: an armed confirm or open chooser first, then back. Returns true when it handled it.
func escape() -> bool:
	if not visible or _exiting:
		return false
	if _current != null and _current.has_method("cancel_inline") and _current.call("cancel_inline"):
		return true
	request_back()
	return true


## Back to the map; a screen with uncommitted edits asks first (hud.md: keep, discard or cancel).
func request_back() -> void:
	if _exiting:
		return
	if _current != null and _current.has_method("ask_leave") and _current.call("ask_leave"):
		if not _current.is_connected("leave_decided", _on_leave_decided):
			_current.connect("leave_decided", _on_leave_decided)
		return
	back_requested.emit()


func _on_leave_decided(go: bool) -> void:
	if _exiting:
		return
	if go:
		back_requested.emit()


## Hides the full-screen host without firing back-navigation prompts (0.10 s fade in live interactive play;
## strictly 0 ms instant under reduced_motion, headless, or screenshot runs — FP-48).
func close_screen() -> void:
	set_back_visible(true)
	if _exiting:
		return
	if not visible:
		# Clear a suspended screen (e.g. F1 Wiki suspended _full before another window opened) cleanly.
		if _current != null:
			var suspended_kind: String = _current.kind()
			_UI.stop_entrance_fade(self)
			if _backdrop != null and is_instance_valid(_backdrop):
				_UI.stop_entrance_fade(_backdrop)
				_backdrop.visible = false
			_clear_active_screen_state()
			closed.emit(suspended_kind)
		return
	var prev_kind: String = _current.kind() if _current != null else ""
	_UI.stop_entrance_fade(self)
	if _backdrop != null and is_instance_valid(_backdrop):
		_UI.stop_entrance_fade(_backdrop)
	if is_inside_tree() and get_viewport() != null:
		var foc: Control = get_viewport().gui_get_focus_owner()
		if foc != null and (foc == self or is_ancestor_of(foc)):
			foc.release_focus()
	if not _should_animate_exit():
		_clear_active_screen_state()
		visible = false
		closed.emit(prev_kind)
		return
	# ExitFadeInputBlocker (MOUSE_FILTER_STOP) sits on top during the 0.10 s fade to block ghost clicks on fading buttons.
	_exiting = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_exit_blocker.visible = true
	move_child(_exit_blocker, get_child_count() - 1)
	if _backdrop != null and is_instance_valid(_backdrop):
		_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	closed.emit(prev_kind)
	if not _exiting:
		return
	_exit_tween = create_tween()
	_exit_tween.set_parallel(true)
	_exit_tween.tween_property(self, "modulate:a", 0.0, EXIT_FADE_SEC).set_custom_interpolator(UiMotion.ease_out)
	if _backdrop != null and is_instance_valid(_backdrop) and _backdrop.visible:
		_exit_tween.tween_property(_backdrop, "modulate:a", 0.0, EXIT_FADE_SEC).set_custom_interpolator(UiMotion.ease_out)
	_exit_tween.chain().tween_callback(_finish_exit_fade)


## Clears active full-screen state and resets every registered full screen on Load / New Game.
func reset_session() -> void:
	var was_open: bool = visible and not _exiting
	var prev_kind: String = _current.kind() if _current != null else ""
	_stop_exit_fade()
	_UI.stop_entrance_fade(self)
	if _backdrop != null and is_instance_valid(_backdrop):
		_UI.stop_entrance_fade(_backdrop)
	visible = false
	_sync_backdrop()
	_current = null
	_subject = ""
	_screen_icon.texture = null
	_screen_icon_frame.visible = false
	_title.text = ""
	accessibility_name = ""
	_context_explicit = false
	_cached_season_text = ""
	_cached_season_idx = 0
	set_back_visible(true)
	set_header_context("")
	set_header_resources("", "", 0)
	for k in _screens:
		var w: GameWindow = _screens[k] as GameWindow
		if w != null:
			w.visible = false
			w.reset_session()
	if was_open:
		closed.emit(prev_kind)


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
	var switching_kind: bool = _current == null or _current.kind() != kind
	if switching_kind:
		_context_explicit = false
		_apply_header_context_pill("")
	for k in _screens:
		(_screens[k] as Control).visible = k == kind
	_current = _screens[kind]
	_apply_column_width(_current)
	_current.scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_current.scroll.custom_minimum_size.y = 0.0
	_current.show_view(v, section, bool(is_locked.call()))
	_sync_header_crest(_current)
	_title.text = _current.window_title(v)
	accessibility_name = _title.text
	if not _context_explicit:
		_apply_default_header_context(kind, v)
