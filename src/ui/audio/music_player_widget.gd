class_name MusicPlayerWidget
extends PanelContainer
## Compact carved-rosewood HUD Music Player widget (System #38 Audio, ADR-0005, ADR-0006, ADR-0010).
## Displays the live "Now Playing" track title, play/pause, skip, collapse/expand pill toggle,
## mute toggle, and music volume controls synced bidirectionally with [PlayerSettings] (`audio_music`,
## `audio_mute`) and [AudioManager]. Pure Presentation-layer: zero simulation imports, zero RNG
## draws, zero `_process()` polling, and zero built-in Godot tooltips.

## Emitted when the widget collapses to its icon pill or expands to full controls.
signal layout_changed(expanded: bool)

const _W := preload("res://src/ui/windows/window_ui_helpers.gd")

## Expanded single-line HUD pill width in layout pixels (keeps NE coastline clear at 1280x720 and 1920x1080).
const EXPANDED_WIDTH: float = 216.0
## Docked top-bar pill width on desktop (1600x900+) so full track titles fit without mid-word truncation.
const DOCKED_WIDTH: float = 296.0
## Docked top-bar ultra-compact icon-strip width at 1280x720 (`[♪ ⏸ ⏭ 🔊 ▾]`).
const DOCKED_COMPACT_WIDTH: float = 116.0
## Single-line pill height in layout pixels when docked into the Z1 top-bar fretwork.
const DOCKED_HEIGHT: float = 28.0
## Collapsed icon pill width/height in layout pixels.
const COLLAPSED_SIZE: float = 32.0
## Music volume increment/decrement applied by the `-` and `+` buttons.
const VOLUME_STEP: int = 10

const _COL_WOOD_BG := Color("#22140D", 0.95)
const _COL_BRASS := Color("#C9A25A")
const _COL_BRASS_LIGHT := Color("#F6DC8A")
const _COL_BRASS_DIM := Color("#8C6A36")
const _COL_BONE := Color("#E8D9B5")
const _COL_BONE_MUTED := Color("#A89878")
const _COL_MUTE_ALERT := Color("#E08A72")

static var _grabber_norm: ImageTexture = null
static var _grabber_hi: ImageTexture = null

## Dependency-injected localization runtime (falls back to HudReadouts.default_loc()).
var loc: Loc = null

var _audio: AudioManager = null
var _settings: PlayerSettings = null
var _expanded: bool = true
var _docked: bool = false
var _compact_720p: bool = false
var _volume_open: bool = false
var _paused: bool = false
var _muted: bool = false
var _volume_pct: int = 80
var _current_track: Dictionary = {}
var _title_vi_by_id: Dictionary = {}
var _title_vi_by_en: Dictionary = {}
var _active_pool: String = ""
var _syncing_settings: bool = false

var _root_vbox := VBoxContainer.new()
var _top_row := HBoxContainer.new()
var _volume_row := HBoxContainer.new()
var _vol_drawer := HBoxContainer.new()
var _toggle_btn := Button.new()
var _toggle_glyph := Control.new()
var _track_label := Label.new()
var _popover_track_label := Label.new()
var _play_pause_btn := Button.new()
var _play_pause_glyph := Control.new()
var _skip_btn := Button.new()
var _skip_glyph := Control.new()
var _mute_btn := Button.new()
var _mute_glyph := Control.new()
var _vol_drawer_btn := Button.new()
var _vol_drawer_glyph := Control.new()
var _vol_down_btn := Button.new()
var _vol_slider := HSlider.new()
var _vol_up_btn := Button.new()
var _vol_pct_label := Label.new()
var _sb_expanded: StyleBoxFlat = null
var _sb_collapsed: StyleBoxFlat = null
var _sb_docked: StyleBoxFlat = null
var _sb_docked_collapsed: StyleBoxFlat = null


func _init() -> void:
	name = "HudMusicPlayer"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_apply_expanded_state(false)
	refresh_locale()


func _exit_tree() -> void:
	_disconnect_sources()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_disconnect_sources()


## Wires [param audio] ([AudioManager]), [param settings] ([PlayerSettings]), and optional
## [param localization] ([Loc]), initializing live track, pause, mute, and volume readouts.
func configure(audio: AudioManager, settings: PlayerSettings, localization: Loc = null) -> void:
	_disconnect_sources()
	_audio = audio
	_settings = settings
	if localization != null:
		loc = localization

	if _audio != null:
		if not _audio.music_track_started.is_connected(_on_track_started):
			_audio.music_track_started.connect(_on_track_started)
		if not _audio.music_pool_changed.is_connected(_on_pool_changed):
			_audio.music_pool_changed.connect(_on_pool_changed)
		_current_track = _audio.current_music_track()
		_paused = _audio.is_music_paused()
		if _audio.music != null:
			_active_pool = _audio.music.active_pool()
		if _active_pool == "" and _current_track.has("pool"):
			_active_pool = str(_current_track.get("pool", ""))
	else:
		_current_track = {}
		_active_pool = ""
		_paused = false

	if _settings != null:
		if not _settings.changed.is_connected(_on_setting_changed):
			_settings.changed.connect(_on_setting_changed)
		_volume_pct = _read_music_volume_from_settings()
		_muted = _read_mute_from_settings()
	else:
		_volume_pct = 80
		_muted = false

	_sync_volume_controls()
	_sync_playback_controls()
	refresh_locale()


## Sets whether the music player is expanded (full controls) or collapsed (compact music-note pill).
func set_expanded(expanded: bool) -> void:
	if _expanded == expanded:
		return
	_expanded = expanded
	_apply_expanded_state(true)


## Returns true when the full music player controls are visible.
func is_expanded() -> bool:
	return _expanded


## Toggles between expanded full controls and the collapsed music-note icon pill.
func toggle_expanded() -> void:
	set_expanded(not _expanded)


## Expands or collapses the secondary volume-slider drawer underneath the single-line pill.
func set_volume_open(open: bool) -> void:
	if _volume_open == open:
		return
	_volume_open = open
	if _volume_open and not _expanded:
		_expanded = true
	_apply_expanded_state(true)


## Returns true when the secondary volume-slider drawer is expanded beneath the pill.
func is_volume_open() -> bool:
	return _volume_open


## Toggles the secondary volume-slider drawer beneath the single-line pill.
func toggle_volume_open() -> void:
	set_volume_open(not _volume_open)


## Returns the target horizontal width in layout pixels for the current expanded/collapsed and docked state.
func preferred_width() -> float:
	if not _expanded:
		return DOCKED_HEIGHT if _docked else COLLAPSED_SIZE
	if _docked:
		if _compact_720p:
			return EXPANDED_WIDTH if _volume_open else DOCKED_COMPACT_WIDTH
		return DOCKED_WIDTH
	return EXPANDED_WIDTH


## Switches between standalone floating mode (`docked = false`, default for unit tests) and sleek Z1 top-bar
## fretwork docking (`docked = true`), with an ultra-compact icon strip when [param compact_720p] is true.
func set_topbar_docked(docked: bool, compact_720p: bool = false) -> void:
	if _docked == docked and _compact_720p == compact_720p:
		return
	_docked = docked
	_compact_720p = compact_720p
	_apply_expanded_state(false)


## Returns true when the music player is docked into the Z1 top-bar fretwork.
func is_topbar_docked() -> bool:
	return _docked


## Returns true when top-bar docking is in compact 1280x720 icon-strip mode.
func is_compact_720p() -> bool:
	return _compact_720p


## Returns the currently rendered track title line text.
func current_track_title() -> String:
	return _track_label.text


## Returns the active music volume percentage (`0..100`).
func volume_percent() -> int:
	return _volume_pct


## Returns true when global audio mute (`audio_mute`) is active.
func is_muted() -> bool:
	return _muted


## Refreshes all localized labels, tooltips (`TooltipLayer`), and accessibility names for the active locale.
func refresh_locale() -> void:
	_sync_playback_controls()
	_sync_volume_readout()
	_sync_tooltips_and_a11y()


func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()


func _t(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	var l: Loc = _loc()
	return l.t(key, params, ctx) if l != null else key


func _disconnect_sources() -> void:
	if _audio != null and is_instance_valid(_audio):
		if _audio.music_track_started.is_connected(_on_track_started):
			_audio.music_track_started.disconnect(_on_track_started)
		if _audio.music_pool_changed.is_connected(_on_pool_changed):
			_audio.music_pool_changed.disconnect(_on_pool_changed)
	if _settings != null and is_instance_valid(_settings):
		if _settings.changed.is_connected(_on_setting_changed):
			_settings.changed.disconnect(_on_setting_changed)


func _build_ui() -> void:
	_sb_expanded = _W.sb(_COL_WOOD_BG, _COL_BRASS, 1, 14, 6.0, 3.0, 5, Color(0.05, 0.03, 0.02, 0.52))
	_sb_expanded.border_width_top = 2
	_sb_collapsed = _W.sb(_COL_WOOD_BG, _COL_BRASS, 1, 14, 3.0, 3.0, 5, Color(0.05, 0.03, 0.02, 0.52))
	_sb_collapsed.border_width_top = 2
	_sb_docked = _W.sb(Color("#1A0F0A", 0.94), Color("#B89149", 0.90), 1, 14, 6.0, 2.0, 4, Color(0.04, 0.02, 0.01, 0.45))
	_sb_docked_collapsed = _W.sb(
		Color("#1A0F0A", 0.94), Color("#B89149", 0.90), 1, 14, 2.0, 2.0, 4, Color(0.04, 0.02, 0.01, 0.45)
	)

	_root_vbox.name = "MusicPlayerVBox"
	_root_vbox.add_theme_constant_override("separation", 4)
	add_child(_root_vbox)

	# Row 1 (single-line pill): [♪] [Track Title (clipped)] [⏸] [⏭] [🔊] [▾]
	_top_row.name = "MusicTopRow"
	_top_row.add_theme_constant_override("separation", 3)
	_top_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_root_vbox.add_child(_top_row)

	_toggle_btn.name = "MusicToggleBtn"
	_toggle_btn.custom_minimum_size = Vector2(22, 22)
	_toggle_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_icon_button(_toggle_btn, false)
	_attach_glyph(_toggle_btn, _toggle_glyph, _draw_note_glyph)
	_toggle_btn.pressed.connect(toggle_expanded)
	_top_row.add_child(_toggle_btn)

	_track_label.name = "MusicTrackLabel"
	_track_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_track_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_track_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_track_label.clip_text = true
	_track_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_track_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_track_label.add_theme_font_size_override(&"font_size", 11)
	_track_label.add_theme_color_override(&"font_color", _COL_BONE)
	_top_row.add_child(_track_label)

	_play_pause_btn.name = "MusicPlayPauseBtn"
	_play_pause_btn.custom_minimum_size = Vector2(22, 22)
	_play_pause_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_icon_button(_play_pause_btn, false)
	_attach_glyph(_play_pause_btn, _play_pause_glyph, _draw_play_pause_glyph)
	_play_pause_btn.pressed.connect(_on_play_pause_pressed)
	_top_row.add_child(_play_pause_btn)

	_skip_btn.name = "MusicSkipBtn"
	_skip_btn.custom_minimum_size = Vector2(22, 22)
	_skip_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_icon_button(_skip_btn, false)
	_attach_glyph(_skip_btn, _skip_glyph, _draw_skip_glyph)
	_skip_btn.pressed.connect(_on_skip_pressed)
	_top_row.add_child(_skip_btn)

	# Inline volume cluster on the single-line pill: Mute toggle + Volume slider drawer chevron
	_volume_row.name = "MusicVolumeRow"
	_volume_row.add_theme_constant_override("separation", 2)
	_volume_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_top_row.add_child(_volume_row)

	_mute_btn.name = "MusicMuteBtn"
	_mute_btn.toggle_mode = true
	_mute_btn.custom_minimum_size = Vector2(22, 22)
	_mute_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_icon_button(_mute_btn, true)
	_attach_glyph(_mute_btn, _mute_glyph, _draw_mute_glyph)
	_mute_btn.toggled.connect(_on_mute_toggled)
	_volume_row.add_child(_mute_btn)

	_vol_drawer_btn.name = "MusicVolDrawerBtn"
	_vol_drawer_btn.toggle_mode = true
	_vol_drawer_btn.custom_minimum_size = Vector2(16, 22)
	_vol_drawer_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_icon_button(_vol_drawer_btn, false)
	_attach_glyph(_vol_drawer_btn, _vol_drawer_glyph, _draw_vol_drawer_glyph)
	_vol_drawer_btn.pressed.connect(toggle_volume_open)
	_volume_row.add_child(_vol_drawer_btn)

	# Popover track title line (visible only when compact 720p top-bar strip expands its click popover)
	_popover_track_label.name = "MusicPopoverTrackLabel"
	_popover_track_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_popover_track_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_popover_track_label.clip_text = true
	_popover_track_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_popover_track_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popover_track_label.add_theme_font_size_override(&"font_size", 11)
	_popover_track_label.add_theme_color_override(&"font_color", _COL_BONE)
	_popover_track_label.visible = false
	_root_vbox.add_child(_popover_track_label)

	# Collapsible Row 2 drawer (hidden by default): Volume Down (-) + HSlider (0..100) + Volume Up (+) + %
	_vol_drawer.name = "MusicVolumeDrawer"
	_vol_drawer.add_theme_constant_override("separation", 4)
	_vol_drawer.alignment = BoxContainer.ALIGNMENT_CENTER
	_vol_drawer.visible = false
	_root_vbox.add_child(_vol_drawer)

	_vol_down_btn.name = "MusicVolDownBtn"
	_vol_down_btn.text = "−"
	_vol_down_btn.custom_minimum_size = Vector2(20, 20)
	_vol_down_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_step_button(_vol_down_btn)
	_vol_down_btn.pressed.connect(_step_volume.bind(-VOLUME_STEP))
	_vol_drawer.add_child(_vol_down_btn)

	_vol_slider.name = "MusicVolSlider"
	_vol_slider.min_value = 0.0
	_vol_slider.max_value = 100.0
	_vol_slider.step = 1.0
	_vol_slider.value = float(_volume_pct)
	_vol_slider.custom_minimum_size = Vector2(96, 18)
	_vol_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vol_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_volume_slider(_vol_slider)
	_vol_slider.value_changed.connect(_on_slider_value_changed)
	_vol_drawer.add_child(_vol_slider)

	_vol_up_btn.name = "MusicVolUpBtn"
	_vol_up_btn.text = "+"
	_vol_up_btn.custom_minimum_size = Vector2(20, 20)
	_vol_up_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_step_button(_vol_up_btn)
	_vol_up_btn.pressed.connect(_step_volume.bind(VOLUME_STEP))
	_vol_drawer.add_child(_vol_up_btn)

	_vol_pct_label.name = "MusicVolPctLabel"
	_vol_pct_label.custom_minimum_size = Vector2(34, 0)
	_vol_pct_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_vol_pct_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_vol_pct_label.add_theme_font_size_override(&"font_size", 11)
	_vol_pct_label.add_theme_color_override(&"font_color", Color("#DFC896"))
	_vol_drawer.add_child(_vol_pct_label)


func _apply_expanded_state(emit_sig: bool) -> void:
	var hide_inline_track: bool = _docked and _compact_720p
	_track_label.visible = _expanded and not hide_inline_track
	_play_pause_btn.visible = _expanded
	_skip_btn.visible = _expanded
	_volume_row.visible = _expanded
	_vol_drawer.visible = _expanded and _volume_open
	_popover_track_label.visible = _expanded and _volume_open and hide_inline_track
	_vol_drawer_btn.set_pressed_no_signal(_volume_open)
	var icon_side: float = 20.0 if _docked else 22.0
	for b in [_toggle_btn, _play_pause_btn, _skip_btn, _mute_btn]:
		(b as Button).custom_minimum_size = Vector2(icon_side, icon_side)
	_vol_drawer_btn.custom_minimum_size = Vector2(14.0 if _docked else 16.0, icon_side)
	_top_row.add_theme_constant_override("separation", 2 if hide_inline_track else 3)
	var r: int = 8 if _vol_drawer.visible else 14
	for sb_exp in [_sb_expanded, _sb_docked]:
		if sb_exp != null:
			(sb_exp as StyleBoxFlat).corner_radius_top_left = r
			(sb_exp as StyleBoxFlat).corner_radius_top_right = r
			(sb_exp as StyleBoxFlat).corner_radius_bottom_left = r
			(sb_exp as StyleBoxFlat).corner_radius_bottom_right = r
	if _sb_docked != null:
		var pad_x: float = 4.0 if (hide_inline_track and not _volume_open) else 6.0
		_sb_docked.content_margin_left = pad_x
		_sb_docked.content_margin_right = pad_x
	var active_sb: StyleBoxFlat = (
		(_sb_docked if _expanded else _sb_docked_collapsed)
		if _docked
		else (_sb_expanded if _expanded else _sb_collapsed)
	)
	add_theme_stylebox_override(&"panel", active_sb)
	var target_w: float = preferred_width()
	var target_h: float = (
		(DOCKED_HEIGHT if not _vol_drawer.visible else 0.0)
		if _docked
		else (0.0 if _expanded else COLLAPSED_SIZE)
	)
	custom_minimum_size = Vector2(target_w, target_h)
	_toggle_glyph.queue_redraw()
	_vol_drawer_glyph.queue_redraw()
	_sync_tooltips_and_a11y()
	reset_size()
	if emit_sig:
		layout_changed.emit(_expanded)


func _read_music_volume_from_settings() -> int:
	if _settings == null or _settings.def("audio_music").is_empty():
		return _volume_pct
	return clampi(int(round(float(_settings.value("audio_music")))), 0, 100)


func _read_mute_from_settings() -> bool:
	if _settings == null or _settings.def("audio_mute").is_empty():
		return _muted
	return bool(_settings.value("audio_mute"))


func _on_track_started(track: Dictionary) -> void:
	_current_track = track.duplicate(true)
	var pid: String = str(_current_track.get("pool", "")).strip_edges()
	if pid != "":
		_active_pool = pid
	if _audio != null:
		_paused = _audio.is_music_paused()
	_sync_playback_controls()
	_sync_tooltips_and_a11y()


func _on_pool_changed(pool_id: String) -> void:
	_active_pool = pool_id.strip_edges()
	_sync_tooltips_and_a11y()


func _on_setting_changed(key: String, val: Variant) -> void:
	if key == "audio_music":
		_volume_pct = clampi(int(round(float(val))), 0, 100)
		_sync_volume_controls()
		_sync_tooltips_and_a11y()
	elif key == "audio_mute":
		_muted = bool(val)
		_sync_volume_controls()
		_sync_tooltips_and_a11y()


func _on_play_pause_pressed() -> void:
	var next_paused: bool = not _paused
	if _audio != null:
		_audio.set_music_paused(next_paused)
		_paused = _audio.is_music_paused()
	else:
		_paused = next_paused
	_sync_playback_controls()
	_sync_tooltips_and_a11y()


func _on_skip_pressed() -> void:
	if _audio != null:
		_audio.skip_music()
		_current_track = _audio.current_music_track()
		_paused = _audio.is_music_paused()
		if _audio.music != null and _audio.music.active_pool() != "":
			_active_pool = _audio.music.active_pool()
	_sync_playback_controls()
	_sync_tooltips_and_a11y()


func _on_mute_toggled(pressed: bool) -> void:
	if _syncing_settings:
		return
	_muted = pressed
	if _settings != null and not _settings.def("audio_mute").is_empty():
		_settings.set_value("audio_mute", _muted)
		_muted = _read_mute_from_settings()
	_sync_volume_controls()
	_sync_tooltips_and_a11y()


func _step_volume(delta: int) -> void:
	var cur: int = _read_music_volume_from_settings() if _settings != null else _volume_pct
	var next_pct: int = clampi(cur + delta, 0, 100)
	_volume_pct = next_pct
	if _settings != null and not _settings.def("audio_music").is_empty():
		_settings.set_value("audio_music", next_pct)
		_volume_pct = _read_music_volume_from_settings()
	_sync_volume_controls()
	_sync_tooltips_and_a11y()


func _on_slider_value_changed(val: float) -> void:
	if _syncing_settings:
		return
	var next_pct: int = clampi(int(round(val)), 0, 100)
	_volume_pct = next_pct
	_sync_volume_readout()
	if _settings != null and not _settings.def("audio_music").is_empty():
		if _read_music_volume_from_settings() != next_pct:
			_settings.set_value("audio_music", next_pct)
			_volume_pct = _read_music_volume_from_settings()
	_sync_tooltips_and_a11y()


## Registers Vietnamese track title lookup tables (`track_id -> title_vi`, `en_title_lower -> title_vi`)
## so track display and tooltips always localize in VI regardless of signal connection order.
func set_localized_title_maps(by_id: Dictionary, by_en: Dictionary) -> void:
	_title_vi_by_id = by_id.duplicate()
	_title_vi_by_en = by_en.duplicate()
	_sync_playback_controls()
	_sync_tooltips_and_a11y()


func _display_track_title(track: Dictionary) -> String:
	var en_title: String = str(track.get("title", "")).strip_edges()
	var l: Loc = _loc()
	if l == null or not l.active_locale().strip_edges().to_lower().begins_with("vi"):
		return en_title
	var direct_vi: String = str(track.get("title_vi", "")).strip_edges()
	if direct_vi != "":
		return direct_vi
	var tid: String = str(track.get("id", "")).strip_edges()
	if tid != "" and _title_vi_by_id.has(tid):
		return str(_title_vi_by_id[tid])
	if en_title != "" and _title_vi_by_en.has(en_title.to_lower()):
		return str(_title_vi_by_en[en_title.to_lower()])
	return en_title


func _sync_playback_controls() -> void:
	var raw_title: String = _display_track_title(_current_track)
	if _paused:
		_track_label.text = _t("ui.audio.paused_track", {"title": raw_title}) if raw_title != "" else _t("ui.audio.paused")
		_track_label.add_theme_color_override(&"font_color", _COL_BONE_MUTED)
		_popover_track_label.add_theme_color_override(&"font_color", _COL_BONE_MUTED)
	elif raw_title != "":
		_track_label.text = raw_title
		_track_label.add_theme_color_override(&"font_color", _COL_BONE)
		_popover_track_label.add_theme_color_override(&"font_color", _COL_BONE)
	else:
		_track_label.text = _t("ui.audio.idle")
		_track_label.add_theme_color_override(&"font_color", _COL_BONE_MUTED)
		_popover_track_label.add_theme_color_override(&"font_color", _COL_BONE_MUTED)
	_popover_track_label.text = _track_label.text
	_play_pause_glyph.queue_redraw()
	_skip_glyph.queue_redraw()


func _sync_volume_controls() -> void:
	_syncing_settings = true
	_vol_slider.set_value_no_signal(float(_volume_pct))
	_mute_btn.set_pressed_no_signal(_muted)
	_syncing_settings = false
	_sync_volume_readout()
	_mute_glyph.queue_redraw()


func _sync_volume_readout() -> void:
	_vol_pct_label.text = "%d%%" % _volume_pct
	_vol_pct_label.add_theme_color_override(&"font_color", _COL_MUTE_ALERT if _muted else Color("#DFC896"))


func _sync_tooltips_and_a11y() -> void:
	TooltipLayer.set_tip(self, _build_track_tooltip)
	var toggle_a11y: String = _t("ui.audio.collapse") if _expanded else _t("ui.audio.expand")
	_toggle_btn.accessibility_name = toggle_a11y
	TooltipLayer.set_tip(_toggle_btn, _build_toggle_tooltip)

	_track_label.accessibility_name = _track_label.text
	TooltipLayer.set_tip(_track_label, _build_track_tooltip)

	var pp_txt: String = _t("ui.audio.resume") if _paused else _t("ui.audio.pause")
	_play_pause_btn.accessibility_name = pp_txt
	TooltipLayer.set_tip(_play_pause_btn, pp_txt)

	var skip_txt: String = _t("ui.audio.skip")
	_skip_btn.accessibility_name = skip_txt
	TooltipLayer.set_tip(_skip_btn, skip_txt)

	var mute_txt: String = _t("ui.audio.unmute") if _muted else _t("ui.audio.mute")
	_mute_btn.accessibility_name = mute_txt
	TooltipLayer.set_tip(_mute_btn, mute_txt)

	var vd_txt: String = _t("ui.audio.volume_down")
	_vol_down_btn.accessibility_name = vd_txt
	TooltipLayer.set_tip(_vol_down_btn, vd_txt)

	var vu_txt: String = _t("ui.audio.volume_up")
	_vol_up_btn.accessibility_name = vu_txt
	TooltipLayer.set_tip(_vol_up_btn, vu_txt)

	var sl_txt: String = _t("ui.audio.volume_slider", {"pct": _volume_pct})
	_vol_slider.accessibility_name = sl_txt
	TooltipLayer.set_tip(_vol_slider, sl_txt)
	_vol_drawer_btn.accessibility_name = sl_txt
	TooltipLayer.set_tip(_vol_drawer_btn, sl_txt)


func _build_toggle_tooltip(_local_pos: Vector2) -> Dictionary:
	if _expanded:
		if _docked and _compact_720p:
			var compact_tip: Dictionary = _build_track_tooltip(Vector2.ZERO)
			var prev_s: String = str(compact_tip.get("summary", ""))
			var col_line: String = _t("ui.audio.collapse")
			compact_tip["summary"] = (prev_s + "\n" + col_line) if prev_s != "" else col_line
			return compact_tip
		return {"title": _t("ui.audio.collapse")}
	var tip: Dictionary = _build_track_tooltip(Vector2.ZERO)
	var prev_summary: String = str(tip.get("summary", ""))
	var expand_line: String = _t("ui.audio.expand")
	tip["summary"] = (prev_summary + "\n" + expand_line) if prev_summary != "" else expand_line
	return tip


func _build_track_tooltip(_local_pos: Vector2) -> Dictionary:
	var raw_title: String = _display_track_title(_current_track)
	var title_str: String = raw_title if raw_title != "" else _t("ui.audio.player_title")
	var fact_str: String = ""
	if _paused:
		fact_str = _t("ui.audio.paused")
	elif raw_title != "":
		fact_str = _t("ui.audio.status_playing")
	else:
		fact_str = _t("ui.audio.idle")
	var pool_id: String = _active_pool if _active_pool != "" else str(_current_track.get("pool", "")).strip_edges()
	var summary_str: String = ""
	if pool_id != "":
		summary_str = _t("ui.audio.pool_line", {"pool": _pool_display_name(pool_id)})
	return {
		"title": title_str,
		"fact": fact_str,
		"summary": summary_str,
	}


func _pool_display_name(pool_id: String) -> String:
	match pool_id:
		"menu":
			return _t("ui.audio.pool.menu")
		"event_special":
			return _t("ui.audio.pool.event_special")
		"tribulation":
			return _t("ui.audio.pool.tribulation")
		"calamity":
			return _t("ui.audio.pool.calamity")
		"war":
			return _t("ui.audio.pool.war")
		"sect_theme":
			return _t("ui.audio.pool.sect_theme")
		"map_peace":
			return _t("ui.audio.pool.map_peace")
		"map_peace_solo":
			return _t("ui.audio.pool.map_peace_solo")
		"map_peace_medieval":
			return _t("ui.audio.pool.map_peace_medieval")
		_:
			return pool_id.replace("_", " ").capitalize()


func _style_icon_button(b: Button, is_mute_toggle: bool) -> void:
	var norm := _W.sb(Color("#2A1910", 0.96), _COL_BRASS_DIM, 1, 3, 2.0, 2.0)
	var hov := _W.sb_dup(norm, Color("#3D2518", 0.98), _COL_BRASS_LIGHT)
	var prs := _W.sb_dup(
		norm,
		Color("#4A1B18", 0.98) if is_mute_toggle else Color("#1B100A", 0.98),
		_COL_MUTE_ALERT if is_mute_toggle else Color("#DFB967")
	)
	var hov_prs := _W.sb_dup(prs, Color("#5A231E", 0.98), _COL_BRASS_LIGHT) if is_mute_toggle else prs
	_W.apply_btn_styles(b, norm, hov, prs, null, true, {}, 0, hov_prs)


func _style_step_button(b: Button) -> void:
	var norm := _W.sb(Color("#2A1910", 0.96), _COL_BRASS_DIM, 1, 3, 2.0, 0.0)
	var hov := _W.sb_dup(norm, Color("#3D2518", 0.98), _COL_BRASS_LIGHT)
	var prs := _W.sb_dup(norm, Color("#1B100A", 0.98), Color("#DFB967"))
	_W.apply_btn_styles(
		b,
		norm,
		hov,
		prs,
		null,
		true,
		{"c": _COL_BONE, "h": Color("#FFF4D4"), "f": _COL_BONE, "p": _COL_BRASS_LIGHT},
		12
	)


func _style_volume_slider(sl: HSlider) -> void:
	var trough := _W.sb(Color("#140C08", 0.96), _COL_BRASS_DIM, 1, 3, 2.0, 3.0)
	var fill := _W.sb(_COL_BRASS, Color("#E6C882"), 1, 3, 2.0, 3.0)
	sl.add_theme_stylebox_override(&"slider", trough)
	sl.add_theme_stylebox_override(&"grabber_area", fill)
	sl.add_theme_stylebox_override(&"grabber_area_highlight", _W.sb_dup(fill, _COL_BRASS_LIGHT, Color("#FFF4D4")))
	sl.add_theme_icon_override(&"grabber", _slider_grabber_icon(false))
	sl.add_theme_icon_override(&"grabber_highlight", _slider_grabber_icon(true))


static func _slider_grabber_icon(highlighted: bool) -> ImageTexture:
	if highlighted and _grabber_hi != null:
		return _grabber_hi
	if not highlighted and _grabber_norm != null:
		return _grabber_norm
	const W := 10
	const H := 14
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var fill_col: Color = Color("#F6DC8A") if highlighted else Color("#E8D9B5")
	var edge_col: Color = Color("#FFF4D4") if highlighted else Color("#C9A25A")
	var dark_col := Color("#1A0F0A")
	for y in H:
		for x in W:
			var corner: bool = (x == 0 or x == W - 1) and (y == 0 or y == H - 1)
			if corner:
				continue
			if x == 0 or x == W - 1 or y == 0 or y == H - 1:
				img.set_pixel(x, y, dark_col)
			elif x == 1 or x == W - 2 or y == 1 or y == H - 2:
				img.set_pixel(x, y, edge_col)
			else:
				img.set_pixel(x, y, fill_col)
	var tex := ImageTexture.create_from_image(img)
	if highlighted:
		_grabber_hi = tex
	else:
		_grabber_norm = tex
	return tex


func _attach_glyph(b: Button, glyph: Control, draw_cb: Callable) -> void:
	glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glyph.draw.connect(draw_cb)
	for sig in [b.mouse_entered, b.mouse_exited, b.focus_entered, b.focus_exited]:
		sig.connect(glyph.queue_redraw)
	b.add_child(glyph)


func _glyph_color(b: Button, alert: bool = false) -> Color:
	if alert:
		return _COL_MUTE_ALERT
	return _COL_BRASS_LIGHT if (b.is_hovered() or b.has_focus()) else _COL_BONE


func _draw_note_glyph() -> void:
	var c: Vector2 = _toggle_glyph.size * 0.5
	var col: Color = _glyph_color(_toggle_btn)
	# Antique-brass eighth-note icon (zero Unicode tofu risk)
	_toggle_glyph.draw_circle(c + Vector2(-2.2, 4.2), 2.7, col, true, -1.0, true)
	_toggle_glyph.draw_line(c + Vector2(0.2, 3.8), c + Vector2(0.2, -5.8), col, 1.7, true)
	_toggle_glyph.draw_line(c + Vector2(0.2, -5.8), c + Vector2(4.8, -3.4), col, 1.8, true)
	_toggle_glyph.draw_line(c + Vector2(0.2, -3.3), c + Vector2(4.2, -1.2), _COL_BRASS, 1.4, true)


func _draw_play_pause_glyph() -> void:
	var c: Vector2 = _play_pause_glyph.size * 0.5
	var col: Color = _glyph_color(_play_pause_btn)
	if _paused:
		var tri := PackedVector2Array([
			c + Vector2(-3.5, -5.0),
			c + Vector2(5.0, 0.0),
			c + Vector2(-3.5, 5.0),
		])
		_play_pause_glyph.draw_colored_polygon(tri, col)
	else:
		_play_pause_glyph.draw_rect(Rect2(c + Vector2(-4.2, -4.8), Vector2(2.8, 9.6)), col)
		_play_pause_glyph.draw_rect(Rect2(c + Vector2(1.4, -4.8), Vector2(2.8, 9.6)), col)


func _draw_skip_glyph() -> void:
	var c: Vector2 = _skip_glyph.size * 0.5
	var col: Color = _glyph_color(_skip_btn)
	var tri := PackedVector2Array([
		c + Vector2(-4.8, -4.6),
		c + Vector2(2.2, 0.0),
		c + Vector2(-4.8, 4.6),
	])
	_skip_glyph.draw_colored_polygon(tri, col)
	_skip_glyph.draw_rect(Rect2(c + Vector2(3.0, -4.6), Vector2(2.0, 9.2)), col)


func _draw_mute_glyph() -> void:
	var c: Vector2 = _mute_glyph.size * 0.5
	var col: Color = _glyph_color(_mute_btn, _muted)
	var body := PackedVector2Array([
		c + Vector2(-5.5, -2.2),
		c + Vector2(-2.5, -2.2),
		c + Vector2(1.2, -5.0),
		c + Vector2(1.2, 5.0),
		c + Vector2(-2.5, 2.2),
		c + Vector2(-5.5, 2.2),
	])
	_mute_glyph.draw_colored_polygon(body, col)
	if _muted:
		_mute_glyph.draw_line(c + Vector2(2.8, -3.2), c + Vector2(6.5, 3.2), _COL_MUTE_ALERT, 1.8, true)
		_mute_glyph.draw_line(c + Vector2(6.5, -3.2), c + Vector2(2.8, 3.2), _COL_MUTE_ALERT, 1.8, true)
	else:
		_mute_glyph.draw_arc(c + Vector2(1.5, 0.0), 3.0, -0.75, 0.75, 8, _COL_BRASS, 1.3, true)
		_mute_glyph.draw_arc(c + Vector2(1.5, 0.0), 5.2, -0.75, 0.75, 8, col, 1.3, true)


func _draw_vol_drawer_glyph() -> void:
	var c: Vector2 = _vol_drawer_glyph.size * 0.5
	var col: Color = _glyph_color(_vol_drawer_btn)
	var dy: float = -2.2 if _volume_open else 2.2
	_vol_drawer_glyph.draw_line(c + Vector2(-3.4, -dy * 0.7), c + Vector2(0.0, dy), col, 1.6, true)
	_vol_drawer_glyph.draw_line(c + Vector2(0.0, dy), c + Vector2(3.4, -dy * 0.7), col, 1.6, true)
