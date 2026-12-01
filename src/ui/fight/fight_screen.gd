class_name FightScreen
extends ColorRect
## The fight screen (design/ux/fight-screen.md), greybox: plays back a recorded fight ([method GameQuery.practice_fight])
## in the approved layout: a header (situation, clock, pulse, the foe's realm); two mirrored columns, each with a
## portrait, name, realm and roots, the stat bars (health, body shield, ward shield, linh lực with its reserved share),
## the FORMATION row of art slots (painted icons, cooldown fill, fire flash, step and empowered badges, a dim veil when it
## cannot be paid), WARDS, ITEMS, BUFFS, DEBUFFS and STATUS; the fight log in the middle ([FightLog], [FightLogView]):
## newest at the top, coloured by side, Summary (folded repeats) or Full (one line per pulse), filter chips by side and
## kind, and the result-and-reasons line first once the fight has ended; one floating number per side per pulse over
## the struck side's health bar and a link line along each feed; and the playback bar.
## Every slot, chip and bar has a tooltip. The outcome is fixed before playback; the screen computes no combat
## ([FightPlayback] only adds up recorded events).
##
## Keys: Space play / pause, . and , next and previous event, 1 / 2 / 3 speed, S skip to the end, Esc closes once the
## fight has ended. What is still missing, and why, is listed in production/plans/ui-greybox-build.md.

## Esc mid-fight: the map screen opens the settings-only game menu (design/ux/game-menu.md).
signal settings_requested
## The player closed the screen after the fight.
signal closed
## The player toggled between the combat formation diagram and classic combat art boxes.
signal formation_diagram_toggled(shown: bool)

const SPEEDS := [1.0, 2.0, 4.0]
const ICONS := "res://assets/icons/"
const CALLOUT_BG := Color("#1A0F0A")
const CALLOUT_BLOCKED_TEXT := Color("#E8D9B5")
const CALLOUT_BLOCKED_BORDER := Color("#8A6D3B")
const CALLOUT_HIT_BORDER := Color("#84191B")
const CB_BUFF := Color("#2B7BBA")
const CB_DEBUFF := Color("#D55E00")
const CB_WARD := Color("#56B4E9")
const CB_QI := Color("#1F5498")
const CB_SIDE_A_WOOD := Color("#56B4E9")
const CB_SIDE_B_WOOD := Color("#F09248")
const CB_SIDE_A_PAPER := Color("#1B5A8C")
const CB_SIDE_B_PAPER := Color("#B34700")
const QI_TEXT := Color("#F8F4EC")
const QI_OUTLINE := Color("#140D08")

## Optional gate checked before handling fight hotkeys (returns true when a modal or locked tooltip owns input).
var modal_open_check: Callable = Callable()

var _cfg: Dictionary = {}
var _colourblind: bool = false
var _fight: Dictionary = {}
var _pb: FightPlayback = null
var _state: Dictionary = {}
var _t: float = 0.0
var _playing: bool = false
var _speed: float = 1.0
var _log_key: String = ""
var _show_formation_diagram: bool = true
var _reduced_motion: bool = false
var _flash_timestamps_ms: Array[int] = []
var _last_comp_hit_ms: Dictionary = {}   # "A:<comp_id>" -> last t_ms flashed
## The log's mode ("summary" or "full"), its filters ([method FightLog.default_options]) and the expanded entries.
var _log_mode: String = "summary"
var _log_opts: Dictionary = {}
var _expanded: Dictionary = {}
## Shown line id -> the entry it stands for (expand and detail on activation).
var _line_entries: Dictionary = {}
var _icon_cache: Dictionary = {}
var _effect_icon_cache: Dictionary = {}
var _effect_icon_patterns: Array[String] = [
	"res://assets/icons/status/effect_%s.png",
	"res://assets/icons/effects/%s.png",
]

var _situation := Label.new()
var _clock := Label.new()
var _pulse := Label.new()
var _playback_pill := PanelContainer.new()
var _playback_state := Label.new()
var _diagram_toggle := Button.new()
var _foe_realm := Label.new()
var _cols := {}
var _log := FightLogView.new()
var _filter_buttons: Dictionary = {}
var _overlay := Control.new()
var _board := TextureRect.new()
var _play := Button.new()
var _time := Label.new()
var _scrub := HSlider.new()
var _result := Label.new()
var _back := Button.new()
var _syncing: bool = false
var _strips: Array[TextureRect] = []   # the carved strips behind the header and the playback bar (the top bar's)
var _vignette := TextureRect.new()     # a soft darkening at the board's edges (depth, as in the picked mock-up)
var _plate := StyleBoxFlat.new()       # the floating numbers' plate (fight-screen.md Accessibility)


func _init() -> void:
	visible = false
	color = Color("#2A1A12")   # the rosewood board under the tiled texture (art bible Section 2, fight replay)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_board.stretch_mode = TextureRect.STRETCH_TILE
	_board.set_anchors_preset(Control.PRESET_FULL_RECT)
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_board)
	var grad := Gradient.new()
	grad.set_color(0, Color(0, 0, 0, 0.0))
	grad.set_color(1, Color(0, 0, 0, 0.5))
	grad.add_point(0.6, Color(0, 0, 0, 0.08))
	var vt := GradientTexture2D.new()
	vt.gradient = grad
	vt.fill = GradientTexture2D.FILL_RADIAL
	vt.fill_from = Vector2(0.5, 0.5)
	vt.fill_to = Vector2(1.15, 1.15)
	_vignette.texture = vt
	_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_vignette)
	_plate.bg_color = Color(0.08, 0.05, 0.03, 0.78)
	_plate.set_corner_radius_all(4)
	_plate.set_border_width_all(1)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 12
	root.offset_top = 10
	root.offset_right = -12
	root.offset_bottom = -10
	root.add_theme_constant_override("separation", 6)
	add_child(root)
	var head: HBoxContainer = _strip_row(root)   # the header on the top bar's carved strip
	head.add_theme_constant_override("separation", 12)
	_situation.theme_type_variation = &"WoodHeading"
	head.add_child(_situation)
	for l in [_clock, _pulse]:
		l.theme_type_variation = &"WoodLabel"
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(l)
	TooltipLayer.set_tip(_clock, tr("The fight clock: seconds since the fight began"))
	TooltipLayer.set_tip(_pulse, tr("Pulses so far: once a second each side regenerates and its ticks resolve"))
	var pb_sb := StyleBoxFlat.new()
	pb_sb.bg_color = Color("#1A0F0A")
	pb_sb.border_color = Color("#C9A25A")
	pb_sb.set_border_width_all(1)
	pb_sb.set_corner_radius_all(4)
	pb_sb.content_margin_left = 10
	pb_sb.content_margin_right = 10
	pb_sb.content_margin_top = 2
	pb_sb.content_margin_bottom = 2
	_playback_pill.name = "PlaybackPill"
	_playback_pill.add_theme_stylebox_override(&"panel", pb_sb)
	_playback_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_playback_state.name = "PlaybackState"
	_playback_state.theme_type_variation = &"WoodLabel"
	_playback_state.add_theme_font_size_override("font_size", 14)
	_playback_state.add_theme_color_override("font_color", Color("#E8D9B5"))
	_playback_pill.add_child(_playback_state)
	head.add_child(_playback_pill)
	_diagram_toggle.name = "DiagramToggle"
	_diagram_toggle.toggle_mode = true
	_diagram_toggle.button_pressed = _show_formation_diagram
	_diagram_toggle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	TooltipLayer.set_tip(_diagram_toggle, tr("Toggle between the combat formation diagram and classic combat art boxes"))
	_diagram_toggle.toggled.connect(_on_diagram_toggle_pressed)
	_sync_diagram_toggle_ui()
	head.add_child(_diagram_toggle)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	# the result sits in the header strip, centred, so the ending costs no height (the playback bar stays on screen)
	_result.theme_type_variation = &"WoodHeading"
	_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_result)
	var spacer2 := Control.new()
	spacer2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer2)
	_foe_realm.theme_type_variation = &"WoodLabel"
	_foe_realm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_foe_realm)
	var mid := HBoxContainer.new()
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 12)
	root.add_child(mid)
	_cols["A"] = _column_shell(mid)
	var log_window := PanelContainer.new()   # the log is a parchment window (art bible 7.10)
	log_window.theme_type_variation = &"WindowPanel"
	log_window.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_window.size_flags_stretch_ratio = 0.8
	mid.add_child(log_window)
	var centre := VBoxContainer.new()
	centre.add_theme_constant_override("separation", 6)
	log_window.add_child(centre)
	var title_row := HBoxContainer.new()   # "FIGHT LOG" with the Summary / Full mode beside it (fight-screen.md)
	centre.add_child(title_row)
	var lt := Label.new()
	lt.text = tr("Fight log").to_upper()
	lt.theme_type_variation = &"HeadingLabel"
	lt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(lt)
	_build_log_filters(centre, title_row)
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.line_activated.connect(_on_line_activated)
	centre.add_child(_log)
	_cols["B"] = _column_shell(mid)
	var bar: HBoxContainer = _strip_row(root)   # the playback controls on the same carved strip
	bar.add_theme_constant_override("separation", 8)
	_button(bar, "◀◀", tr("Previous event (,)"), func(): _step(-1))
	_play.text = tr("Play")
	TooltipLayer.set_tip(_play, tr("Play / pause (Space)"))
	_play.pressed.connect(_toggle)
	bar.add_child(_play)
	_button(bar, "▶▶", tr("Next event (.)"), func(): _step(1))
	for i in SPEEDS.size():
		var sp: float = SPEEDS[i]
		_button(bar, "%d×" % int(sp), tr("Speed (%d)") % (i + 1), func(): _speed = sp)
	_button(bar, tr("Skip to result"), tr("Skip to the end (S)"), _skip)
	_scrub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scrub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_scrub.step = 1.0
	_scrub.value_changed.connect(func(val: float): if not _syncing: _seek(val))
	TooltipLayer.set_tip(_scrub, tr("The timeline: drag to any moment of the fight"))
	bar.add_child(_scrub)
	_time.theme_type_variation = &"WoodLabel"
	var time_box := PanelContainer.new()   # the time in a small dark frame
	var tb := StyleBoxFlat.new()
	tb.bg_color = Color(0.1, 0.06, 0.04, 0.9)
	tb.border_color = Color(0.79, 0.64, 0.35, 0.8)
	tb.set_border_width_all(1)
	tb.set_corner_radius_all(3)
	tb.content_margin_left = 10
	tb.content_margin_right = 10
	tb.content_margin_top = 2
	tb.content_margin_bottom = 2
	time_box.add_theme_stylebox_override(&"panel", tb)
	time_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	time_box.add_child(_time)
	bar.add_child(time_box)
	_back.text = tr("Back to the map (Esc)")
	_back.visible = false
	_back.pressed.connect(close_screen)
	bar.add_child(_back)
	# floating numbers and link lines, drawn above the columns
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	_overlay.resized.connect(_overlay.queue_redraw)
	add_child(_overlay)


## Applies the Rosewood theme ([method RosewoodTheme.build]) and the board's wood texture ([param wood], a tiled
## texture path from ui_hud.json "theme").
func apply_theme(t: Theme, wood: String, strip: String = "") -> void:
	theme = t
	if wood != "" and ResourceLoader.exists(wood):
		_board.texture = load(wood)
	if strip != "" and ResourceLoader.exists(strip):   # the top bar's carved strip (art bible 7.13)
		var tex: Texture2D = load(strip)
		for r in _strips:
			r.texture = tex
	# the timeline: a brass line with a brass diamond to drag (the picked mock-up)
	var line := StyleBoxFlat.new()
	line.bg_color = Color(0.79, 0.64, 0.35, 0.85)
	line.content_margin_top = 2
	line.content_margin_bottom = 2
	var area := line.duplicate() as StyleBoxFlat
	area.bg_color = Color(0.93, 0.78, 0.45)
	_scrub.add_theme_stylebox_override(&"slider", line)
	_scrub.add_theme_stylebox_override(&"grabber_area", area)
	_scrub.add_theme_stylebox_override(&"grabber_area_highlight", area)
	var d: ImageTexture = _diamond_texture(20, Color(0.85, 0.68, 0.36), Color(0.16, 0.1, 0.06))
	_scrub.add_theme_icon_override(&"grabber", d)
	_scrub.add_theme_icon_override(&"grabber_highlight", _diamond_texture(20, Color(0.98, 0.84, 0.5), Color(0.16, 0.1, 0.06)))


## A row on a carved strip (the header and the playback bar): the strip behind, the row's controls on it.
func _strip_row(parent: Control) -> HBoxContainer:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(0, 52)
	parent.add_child(holder)
	var bg := TextureRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.stretch_mode = TextureRect.STRETCH_TILE
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(bg)
	_strips.append(bg)
	var scrim := Panel.new()   # continuous dark rosewood scrim so bar text separates cleanly from the carved fret strip
	scrim.name = "StripScrim"
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.offset_left = 6
	scrim.offset_right = -6
	scrim.offset_top = 5
	scrim.offset_bottom = -5
	var ssb := StyleBoxFlat.new()
	ssb.bg_color = Color(CALLOUT_BG, 0.88)
	ssb.border_color = Color(CALLOUT_BLOCKED_BORDER, 0.55)
	ssb.set_border_width_all(1)
	ssb.set_corner_radius_all(3)
	scrim.add_theme_stylebox_override(&"panel", ssb)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(scrim)
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 14
	row.offset_right = -14
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	holder.add_child(row)
	return row


## A small diamond of [param px] in [param fill] with a [param edge] outline (the timeline's handle).
static func _diamond_texture(px: int, fill: Color, edge: Color) -> ImageTexture:
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	var c: float = (px - 1) * 0.5
	for y in px:
		for x in px:
			var d: float = absf(x - c) + absf(y - c)
			if d <= c - 1.5:
				img.set_pixel(x, y, fill if d < c - 4.0 else fill.darkened(0.25))
			elif d <= c:
				img.set_pixel(x, y, edge)
	return ImageTexture.create_from_image(img)


## Sets the screen's knobs (ui_hud.json "fight_screen").
func configure(cfg: Dictionary) -> void:
	_cfg = cfg
	_effect_icon_cache.clear()
	_log.configure(cfg.get("log", {}))
	_log_opts = FightLog.default_options(cfg.get("log", {}))


## Shows [param fight] (a [method GameQuery.practice_fight] result) from the start, paused.
func open_fight(fight: Dictionary, situation: String) -> void:
	_fight = fight
	_pb = FightPlayback.from_fight(fight)
	_scrub.max_value = float(_pb.end_ms)
	_situation.text = situation
	_foe_realm.text = "%s: %s" % [tr("Foe"), str(fight.b.realm)]
	_foe_realm.add_theme_color_override("font_color", _side_colour("B"))
	for side in ["A", "B"]:
		_build_column(side, fight.a if side == "A" else fight.b)
	_t = 0.0
	_playing = false
	_log_key = ""
	_expanded = {}
	_flash_timestamps_ms.clear()
	_last_comp_hit_ms.clear()
	if _log_opts.is_empty():
		_log_opts = FightLog.default_options({})
	_render()
	visible = true
	_play.grab_focus.call_deferred()


## True once playback has reached the end.
func ended() -> bool:
	return _pb != null and _t >= float(_pb.end_ms)


## The art slots of [param side] ("A" or "B"), in loadout order (for the demo checks).
func art_slots(side: String) -> Array:
	return _cols[side].slots


## The chips shown in [param side]'s row [param row] ("buffs", "debuffs", "status").
func chips(side: String, row: String) -> Array:
	return _cols[side][row].get_children()


## Sets reduced-motion mode (suppresses companion strike flashes).
func set_reduced_motion(on: bool) -> void:
	_reduced_motion = on


## The bottom Companions Strip container for [param side] ("A" or "B"), or null.
func companion_strip(side: String) -> Control:
	return _cols.get(side, {}).get("comp_strip", null) as Control


## The visible companion tile nodes for [param side] ("A" or "B") (up to 4).
func companion_tiles(side: String) -> Array:
	return Array(_cols.get(side, {}).get("comp_tiles", []))


## The "+N" companion overflow chip for [param side] ("A" or "B"), or null when <= 4 companions.
func companion_overflow_chip(side: String) -> Control:
	return _cols.get(side, {}).get("comp_overflow", null) as Control


## Screen-wide flash timestamps recorded in the last 1000 ms (for rate-limiter tests; max 3/s).
func recent_companion_flash_count() -> int:
	return _flash_timestamps_ms.size()


func _effective_reduced_motion() -> bool:
	return _reduced_motion or DisplayServer.accessibility_should_reduce_animation() == 1


func _try_consume_flash_slot(now_ms: int) -> bool:
	if _effective_reduced_motion():
		return false
	var kept: Array[int] = []
	for ts in _flash_timestamps_ms:
		if now_ms - ts < 1000 and now_ms >= ts:
			kept.append(ts)
	_flash_timestamps_ms = kept
	if _flash_timestamps_ms.size() >= 3:
		return false
	_flash_timestamps_ms.append(now_ms)
	return true


func close_screen() -> void:
	if not visible:
		return
	visible = false
	_playing = false
	closed.emit()


func _process(delta: float) -> void:
	if not visible or not _playing or _pb == null:
		return
	_t = minf(float(_pb.end_ms), _t + delta * 1000.0 * _speed)
	if ended():
		_playing = false
	_render()


## Toggles Okabe-Ito red-green colourblind-safe accents (#2B7BBA sky-blue vs #D55E00 vermilion) with explicit borders.
func set_colourblind(on: bool) -> void:
	if _colourblind == on:
		return
	_colourblind = on
	_apply_colourblind_styles()
	if _pb != null:
		_log_key = ""
		_render()


## True when red-green colourblind-safe accents are active on the fight screen.
func is_colourblind() -> bool:
	return _colourblind


## Switches between the combat formation diagram and classic box-in-section combat art slots; rebuilds open columns
## in place without disturbing playback time or log state.
func set_show_formation_diagram(on: bool) -> void:
	if _show_formation_diagram == on:
		_sync_diagram_toggle_ui()
		return
	_show_formation_diagram = on
	_sync_diagram_toggle_ui()
	if not _fight.is_empty() and _pb != null:
		for side in ["A", "B"]:
			_build_column(side, _fight.a if side == "A" else _fight.b)
		_render()


## True when the fight screen displays arts on the formation diagram rather than classic box slots.
func is_showing_formation_diagram() -> bool:
	return _show_formation_diagram


## The header button toggling between the formation diagram and classic box slots.
func diagram_toggle_button() -> Button:
	return _diagram_toggle


func _on_diagram_toggle_pressed(on: bool) -> void:
	set_show_formation_diagram(on)
	formation_diagram_toggled.emit(on)


func _sync_diagram_toggle_ui() -> void:
	_diagram_toggle.set_pressed_no_signal(_show_formation_diagram)
	_diagram_toggle.text = tr("Diagram: On") if _show_formation_diagram else tr("Diagram: Off")
	_diagram_toggle.accessibility_name = tr("Show formation diagram, on") if _show_formation_diagram else tr("Show formation diagram, off")
	_diagram_toggle.add_theme_font_size_override("font_size", 13)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#3A2518") if _show_formation_diagram else Color("#1A0F0A")
	sb.border_color = Color("#C9A25A") if _show_formation_diagram else Color("#8A6D3B")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	var hover := sb.duplicate() as StyleBoxFlat
	hover.bg_color = sb.bg_color.lightened(0.10)
	hover.border_color = Color("#E6C882")
	for st in [&"normal", &"pressed", &"focus"]:
		_diagram_toggle.add_theme_stylebox_override(st, sb)
	for st in [&"hover", &"hover_pressed"]:
		_diagram_toggle.add_theme_stylebox_override(st, hover)
	var txt_col := Color("#E8D9B5") if _show_formation_diagram else Color("#B8A583")
	for ck in [&"font_color", &"font_pressed_color", &"font_hover_color", &"font_hover_pressed_color", &"font_focus_color"]:
		_diagram_toggle.add_theme_color_override(ck, txt_col)


## The screen's keys are read before the focused button sees them, so Space on a focused Play button toggles once.
func _input(event: InputEvent) -> void:
	if not visible or (modal_open_check.is_valid() and bool(modal_open_check.call())):
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match (event as InputEventKey).physical_keycode:
		KEY_SPACE:
			_toggle()
		KEY_PERIOD:
			_step(1)
		KEY_COMMA:
			_step(-1)
		KEY_1:
			_speed = SPEEDS[0]
		KEY_2:
			_speed = SPEEDS[1]
		KEY_3:
			_speed = SPEEDS[2]
		KEY_S:
			_skip()
		KEY_ESCAPE:
			if ended():
				close_screen()
			else:
				settings_requested.emit()   # no exit mid-fight: Esc opens the settings-only menu (hud.md Esc rules)
		_:
			return
	get_viewport().set_input_as_handled()


func _toggle() -> void:
	if ended():
		_t = 0.0
	_playing = not _playing
	_render()


func _skip() -> void:
	_t = float(_pb.end_ms)
	_playing = false
	_render()


func _seek(t_ms: float) -> void:
	_t = clampf(t_ms, 0.0, float(_pb.end_ms))
	_playing = false
	_render()


## Moves to the next (or previous) event time.
func _step(dir: int) -> void:
	_playing = false
	var target: float = _t if dir > 0 else 0.0
	for r in _pb.rows:
		var tm: float = float(r.t_ms)
		if dir > 0 and tm > _t + 0.5:
			target = tm
			break
		if dir < 0 and tm < _t - 0.5:
			target = tm
	_t = target
	_render()


# --- Rendering --------------------------------------------------------------------------------------------------------

func _render() -> void:
	_state = _pb.state_at(_t, float(_cfg.get("recent_ms", 900)))
	_render_log()
	for side in ["A", "B"]:
		_render_column(side)
	_clock.text = "%.1f\u00a0s" % (_t / 1000.0)
	_pulse.text = "%s\u00a0%d" % [tr("pulse"), int(_state.pulses)]
	_syncing = true
	_scrub.value = _t
	_syncing = false
	_time.text = "%.1f / %.1f\u00a0s" % [_t / 1000.0, float(_pb.end_ms) / 1000.0]
	_play.text = tr("Pause") if _playing else tr("Play")
	_playback_state.text = tr("Ended") if ended() else (tr("Playing") if _playing else tr("Paused"))
	if ended():
		var w: String = str(_fight.get("winner", ""))
		var who: String = tr("you won") if w == "A" else (tr("you lost") if w == "B" else tr("no winner"))
		_result.text = "%s: %s" % [tr(str(_fight.get("ending", "")).capitalize()), who]
	else:
		_result.text = ""
	_back.visible = ended()
	_overlay.queue_redraw()


func _render_column(side: String) -> void:
	var col: Dictionary = _cols[side]
	var st: Dictionary = _state.sides[side]
	var info: Dictionary = _fight.a if side == "A" else _fight.b
	col.hp.set_reading(float(st.hp), float(_pb.max_hp[side]))
	col.qi.set_reading(float(st.qi), float(_pb.max_qi[side]), _reserved_amount(info, float(_pb.max_qi[side])))
	var flash_ms: float = float(_cfg.get("flash_ms", 350))
	for i in col.slots.size():
		var slot: FightSlot = col.slots[i]
		var art: Dictionary = info.arts[i]
		var id: String = str(art.id)
		var a: Dictionary = st.arts.get(id, {})
		slot.charge = _pb.charge(side, id, _t)
		var last: float = _last_fire(side, id)
		slot.flash = clampf(1.0 - (_t - last) / flash_ms, 0.0, 1.0) if last >= 0.0 else 0.0
		slot.step = int(a.get("step", 0))
		slot.empowered = bool(a.get("empowered", false))
		slot.affordable = float(st.qi) >= float(art.get("cost", 0.0)) or str(art.get("pool", "qi")) != "qi"
		slot.queue_redraw()
	var buffs: Array = []
	for el in st.buff_totals:
		buffs.append(_stack_chip(side, el, st.buff_totals[el], true))
	_set_chips(col.buffs, buffs)
	var debuffs: Array = []
	for el in st.debuff_totals:
		debuffs.append(_stack_chip(side, el, st.debuff_totals[el], false))
	_set_chips(col.debuffs, debuffs)
	var status: Array = []
	for sid in st.statuses:
		status.append(_status_chip(sid, st.statuses[sid]))
	for eid in st.effects:
		status.append(_effect_chip(side, eid, int(st.effects[eid]), st.bank.get(eid, null)))
	_set_chips(col.status, status)
	col.down.text = tr("DOWN") if bool(st.down) else ""
	if col.has("down_pill"):
		(col.down_pill as Control).visible = bool(st.down)
	_render_companion_strip(side, col, info, flash_ms)


func _render_companion_strip(side: String, col: Dictionary, info: Dictionary, flash_ms: float) -> void:
	var tiles: Array = Array(col.get("comp_tiles", []))
	if tiles.is_empty():
		return
	var comps: Array = Array(info.get("companions", []))
	var now_wall: int = Time.get_ticks_msec()
	for i in tiles.size():
		var tile: PanelContainer = tiles[i] as PanelContainer
		if tile == null or i >= comps.size():
			continue
		var cd: Dictionary = comps[i] as Dictionary
		var cid: String = str(cd.get("id", cd.get("comp_id", "")))
		var interval_s: float = maxf(0.1, float(cd.get("interval", cd.get("cd", 2.0))))
		var last_hit: float = -1.0
		for r in _state.log:
			if str(r.get("kind", "")) == "hit" and str(r.get("hit_kind", "")) == "companion" and str(r.get("side", "")) == side and str(r.get("art", "")) == cid:
				last_hit = maxf(last_hit, float(r.get("t_ms", 0.0)))
		var cd_lbl: Label = tile.get_meta(&"cd_label", null) as Label
		if cd_lbl != null:
			if last_hit < 0.0:
				cd_lbl.text = "%.1fs" % interval_s
			else:
				var rem: float = maxf(0.0, interval_s - (_t - last_hit) / 1000.0)
				cd_lbl.text = "%.1fs" % rem if rem > 0.05 else tr("Ready")
		var key: String = "%s:%s" % [side, cid]
		var is_flashing: bool = false
		if last_hit >= 0.0 and (_t - last_hit) <= flash_ms and not _effective_reduced_motion():
			var prev_hit: float = float(_last_comp_hit_ms.get(key, -1.0))
			if absf(last_hit - prev_hit) > 0.5:
				if _try_consume_flash_slot(now_wall):
					_last_comp_hit_ms[key] = last_hit
					is_flashing = true
			else:
				is_flashing = true
		var sb: StyleBoxFlat = tile.get_theme_stylebox(&"panel") as StyleBoxFlat
		if sb != null:
			sb.border_color = Color("#E6C882") if is_flashing else Color("#6E5432")
			sb.set_border_width_all(2 if is_flashing else 1)


func _last_fire(side: String, art_id: String) -> float:
	var last: float = -1.0
	for tm in _pb.fires[side].get(art_id, []):
		if float(tm) <= _t:
			last = float(tm)
	return last


static func _reserved_amount(info: Dictionary, qi_max: float) -> float:
	var r: float = float(info.get("reserved", 0.0))
	return r * qi_max if r <= 1.0 else r


func _stack_chip(side: String, el: String, tot: Dictionary, buff: bool) -> Dictionary:
	var left: String = tr("no time limit") if float(tot.until) < 0.0 else tr("%.1f\u00a0s left") % ((float(tot.until) - _t) / 1000.0)
	var word: String = tr("Buff") if buff else tr("Debuff")
	return {"key": "%s:%s" % ["b" if buff else "d", el], "icon": _icon("status/%s_%s.png" % ["buff" if buff else "debuff", el]),
		"count": str(int(round(float(tot.n)))), "polarity": "buff" if buff else "debuff", "short": _pretty(el),
		"tip": {"title": "%s %s ×%d" % [_pretty(el), tr("stacks"), int(round(float(tot.n)))],
			"fact": "%s · %s" % [word, left],
			"summary": tr("Element stacks: each stack strengthens its holder (buff) or weakens them (debuff) by its element's rule."),
			"lines": [tr("Counted from the record: caps and merges inside the engine are not shown yet.")]}}


func _status_chip(sid: String, st: Dictionary) -> Dictionary:
	var left: String = tr("no time limit") if float(st.until) < 0.0 else tr("%.1f\u00a0s left") % ((float(st.until) - _t) / 1000.0)
	return {"key": "s:" + sid, "icon": _status_icon(sid),
		"count": str(int(round(float(st.stacks)))), "polarity": "debuff", "short": _pretty(sid),
		"tip": {"title": _pretty(sid), "fact": "%s ×%d · %s" % [tr("Status"), int(round(float(st.stacks))), left],
			"summary": tr("A status on this side (Status Catalogue).")}}


func _effect_chip(side: String, eid: String, n: int, bank: Variant) -> Dictionary:
	var info: Dictionary = _effect_info(side, eid)
	var lines: Array = [tr("Fired %d times so far") % n]
	if bank != null:
		lines.append(tr("Stored %s") % HudReadouts.stones_text(float(bank)))
	return {"key": "e:" + eid, "icon": _effect_icon(eid, info),
		"count": str(n), "polarity": "neutral", "short": str(info.name), "tint": _effect_tint(eid, str(info.name)),
		"tip": {"title": str(info.name), "fact": tr("Effect"), "summary": str(info.rule) if str(info.rule) != "" else tr("An Effect of this side's build that has fired."),
			"lines": lines}}


## Cached 3-tier effect icon resolver:
## 1) ui_hud.json fight_screen.effect_icons override (by display name or raw id)
## 2) Auto-probe res://assets/icons/status/effect_<slug>.png and res://assets/icons/effects/<slug>.png
## 3) Parent art icon from info["art_icon"] (e.g. res://assets/icons/arts/art_seed_of_spring.png)
func _effect_icon(eid: String, info: Dictionary) -> Texture2D:
	var ename: String = str(info.get("name", ""))
	var art_path: String = str(info.get("art_icon", ""))
	var cache_key: String = "%s|%s|%s" % [eid, ename, art_path]
	if _effect_icon_cache.has(cache_key):
		return _effect_icon_cache[cache_key] as Texture2D
	var tex: Texture2D = null
	# Tier 1: explicit override in ui_hud.json fight_screen.effect_icons
	var overrides: Dictionary = _cfg.get("effect_icons", {})
	var clean_id: String = eid.trim_prefix("eff:")
	var rel: String = str(overrides.get(ename, overrides.get(eid, overrides.get(clean_id, ""))))
	if rel != "":
		tex = _icon(rel)
	# Tier 2: auto-probe effect_<slug>.png under status/ and <slug>.png under effects/
	if tex == null:
		var slugs: Array[String] = []
		for candidate in [clean_id, ename]:
			var slug: String = _effect_slug(str(candidate))
			if slug != "" and not slugs.has(slug):
				slugs.append(slug)
		for slug in slugs:
			for pattern in _effect_icon_patterns:
				tex = _load_texture(pattern % slug)
				if tex != null:
					break
			if tex != null:
				break
	# Tier 3: parent art icon fallback (inline art effects such as Seed Sow / Seed Bank)
	if tex == null and art_path != "":
		tex = _icon(art_path)
	_effect_icon_cache[cache_key] = tex
	return tex


static func _effect_slug(raw: String) -> String:
	var s: String = raw.trim_prefix("eff:").strip_edges().to_lower()
	var out: String = ""
	var prev_us: bool = true
	for i in s.length():
		var cp: int = s.unicode_at(i)
		var is_alnum: bool = (cp >= 97 and cp <= 122) or (cp >= 48 and cp <= 57)
		if is_alnum:
			out += s.substr(i, 1)
			prev_us = false
		elif not prev_us:
			out += "_"
			prev_us = true
	if out.ends_with("_"):
		out = out.left(out.length() - 1)
	return out


## Subtle elemental/semantic tint for an un-iconed effect fallback pill.
func _effect_tint(eid: String, ename: String) -> Color:
	var key: String = (eid + " " + ename).to_lower()
	if key.contains("seed") or key.contains("wood") or key.contains("sap") or key.contains("root") or key.contains("garden"):
		return Color("#22B07A")
	if key.contains("fire") or key.contains("ember") or key.contains("ash") or key.contains("heat") or key.contains("flame") or key.contains("furnace"):
		return Color("#FF7A1A")
	if key.contains("water") or key.contains("tide") or key.contains("wave"):
		return Color("#4A8CE6")
	if key.contains("metal") or key.contains("whet") or key.contains("sheath") or key.contains("sword") or key.contains("blade"):
		return Color("#D6DCE5")
	if key.contains("earth") or key.contains("mountain") or key.contains("strata"):
		return Color("#B47A40")
	if key.contains("ice") or key.contains("frost") or key.contains("cold"):
		return Color("#C8F8FF")
	if key.contains("thunder") or key.contains("lightning") or key.contains("storm"):
		return Color("#B060FF")
	if key.contains("wind") or key.contains("gale"):
		return Color("#B5F5E0")
	return Color("#C9A25A")


## The Effect a fight record id belongs to ({name, rule, art_id, art_icon}, from the fight's effect_info), always humanized for players.
func _effect_info(side: String, eid: String) -> Dictionary:
	var info: Dictionary = (_fight.a if side == "A" else _fight.b).get("effect_info", {}).get(eid, {})
	if info.is_empty():
		return {"name": FightLog.humanize_id(eid), "rule": ""}
	var nm: String = str(info.get("name", ""))
	var out: Dictionary = {"name": FightLog.humanize_id(nm if nm != "" else eid), "rule": str(info.get("rule", ""))}
	if str(info.get("art_id", "")) != "":
		out["art_id"] = str(info.get("art_id", ""))
	if str(info.get("art_icon", "")) != "":
		out["art_icon"] = str(info.get("art_icon", ""))
	return out


## A status's icon: the status_icons table (ui_hud.json) where an engine id and its icon file differ, else
## status/status_<id>.png.
func _status_icon(sid: String) -> Texture2D:
	var rel: String = str(_cfg.get("status_icons", {}).get(sid, "status/status_%s.png" % _file_id(sid)))
	return _icon(rel)


## Shows [param items] in [param flow]; rebuilds the chips only when the set changes, else updates them in place.
func _set_chips(flow: Control, items: Array) -> void:
	var px: int = int(_cfg.get("chip_px", 32))
	var keys: Array = items.map(func(x): return str(x.key))
	var have: Array = flow.get_children().map(func(c): return str(c.get_meta("key", "")))
	if keys != have:
		for c in flow.get_children():
			flow.remove_child(c)
			c.queue_free()
		for x in items:
			var chip := FightChip.new()
			chip.custom_minimum_size = Vector2(px, px)
			chip.set_meta("key", str(x.key))
			chip.draw.connect(_draw_chip_cb_overlay.bind(chip))
			flow.add_child(chip)
	var kids: Array = flow.get_children()
	for i in items.size():
		var chip: FightChip = kids[i]
		var x: Dictionary = items[i]
		chip.icon = x.icon
		chip.count = str(x.count)
		chip.polarity = str(x.polarity)
		chip.short = str(x.short)
		var default_tint: Color = x.get("tint", Color("#C9A25A"))
		if _colourblind and chip.polarity == "buff":
			chip.tint = CB_BUFF
		elif _colourblind and chip.polarity == "debuff":
			chip.tint = CB_DEBUFF
		else:
			chip.tint = default_tint
		chip.fit_size(px)
		TooltipLayer.set_tip(chip, x.tip)
		chip.queue_redraw()


## One recorded row as a log line, built from a tr() template with named slots (Log list pattern).
func _line(r: Dictionary) -> String:
	var v: Array = Array(r.values)
	var target: String = str(r.other) if str(r.get("other", "")) in ["A", "B"] else FightPlayback.foe_of(str(r.side))
	var slots := {"t": "%5.1f" % (float(r.t_ms) / 1000.0), "who": _who(str(r.side)), "target": _who(target),
		"art": _art_name(str(r.side), str(r.art)), "id": _pretty(str(r.art)), "dealt": _amount(FightLog.dealt(r)),
		"n": str(int(v[0])) if v.size() > 0 else "0"}
	match str(r.kind):
		"art":
			return tr("{t}  {who} ◈ {art}").format(slots)
		"hit":
			slots.art = slots.art if str(r.art) != "" else _hit_kind_name(str(r.get("hit_kind", "")))
			return tr("{t}  {who} hits with {art}:\u00a0{dealt}").format(slots)
		"tick":
			return tr("{t}  {id} ticks on {target}:\u00a0{dealt}").format(slots)
		"qi_tick":
			slots.n = _amount(float(v[0]) if v.size() > 0 else 0.0)
			return tr("{t}  {who}: {id} drains {n} linh lực from {target}").format(slots)
		"soul":
			slots.qi = _amount(float(v[1]) if v.size() > 1 else 0.0)
			return tr("{t}  Soul hit on {target}: −{dealt} health, −{qi} linh lực").format(slots)
		"reflect":
			return tr("{t}  {who} reflects {dealt} back at {target}").format(slots)
		"return":
			return tr("{t}  {who} strikes back at {target}:\u00a0{dealt}").format(slots)
		"step":
			return tr("{t}  {who}: {art} reaches step\u00a0{n}").format(slots)
		"empower":
			return tr("{t}  {who}: {art} ◆ empowered").format(slots)
		"feed":
			slots.to = _slot_art(str(r.side), int(v[1]) if v.size() > 1 else -1)
			slots.s = "%.1f" % ((float(v[2]) if v.size() > 2 else 0.0) / 1000.0)
			slots.art = _slot_art(str(r.side), int(v[0]) if v.size() > 0 else -1)
			return tr("{t}  {who}: {art} feeds {to}  −{s}\u00a0s").format(slots)
		"stacks":
			slots.kind = tr("buff") if v.size() > 2 and float(v[2]) > 0.5 else tr("debuff")
			return tr("{t}  {who}: +{n} {id} {kind} on {target}").format(slots)
		"status":
			return tr("{t}  {who}: {id} ×{n} on {target}").format(slots)
		"cleanse":
			return tr("{t}  {who} cleanses {n} stacks").format(slots)
		"effect":
			slots.id = str(_effect_info(str(r.side), str(r.art)).name)
			return tr("{t}  {who}: {id} fires").format(slots)
		"bank":
			slots.id = str(_effect_info(str(r.side), str(r.art)).name)
			slots.n = HudReadouts.stones_text(float(v[0]) if v.size() > 0 else 0.0)
			return tr("{t}  {who}: {id} stores\u00a0{n}").format(slots)
		"cull":
			return tr("{t}  {who} culls").format(slots)
		"down":
			return tr("{t}  {who} is down").format(slots)
		"overload":
			return tr("{t}  ⚠ {who}: {note}").format({"t": slots.t, "who": slots.who, "note": str(r.get("text", tr("Swarm Overload")))})
		"pulse":
			return tr("{t}  {who}: pulse").format(slots)
	slots.kind = str(r.kind)
	return tr("{t}  {who}: {kind}").format(slots)


## A Summary entry's line: a fired art with what its hits dealt; a folded entry with its count and total.
func _entry_text(e: Dictionary) -> String:
	var rows: Array = _state.log
	var slots := {"t": "%5.1f" % (float(e.t_last) / 1000.0), "who": _who(str(e.side)), "art": _art_name(str(e.side), str(e.art)),
		"dealt": _amount(float(e.total)), "n": str(int(e.count)), "hits": str(int(e.hits))}
	if str(e.kind) == "art":
		if int(e.hits) > 1:
			return tr("{t}  {who} ◈ {art}:\u00a0{dealt} in {hits}\u00a0hits").format(slots)
		if int(e.hits) == 1:
			return tr("{t}  {who} ◈ {art}:\u00a0{dealt}").format(slots)
		return tr("{t}  {who} ◈ {art}").format(slots)
	if int(e.count) > 1:
		if FightLog.DEALT_AT.has(str(e.kind)):
			if str(e.kind) == "hit":
				slots.name = _hit_kind_name(str(e.hit_kind)) if str(e.art) == "" else slots.art
			else:
				slots.name = _pretty(str(e.art))
			return tr("{t}  {who}: {name} ×{n}, {dealt} total").format(slots)
		slots.line = _line(rows[int(e.rows[0])]).substr(7)   # the first repeat's line without its time
		return tr("{t}  {line}  ×{n}").format(slots)
	return _line(rows[int(e.rows[0])])


## A Full entry's line: per shown side, the arts fired, damage dealt by type and health / linh lực after the pulse.
func _pulse_text(e: Dictionary) -> String:
	var parts: PackedStringArray = []
	for side in ["A", "B"]:
		if not bool(_log_opts.sides.get(side, true)):
			continue
		var s: Dictionary = e.sides[side]
		var arts: PackedStringArray = []
		for id in s.arts:
			arts.append(_art_name(side, str(id)) + (" ×%d" % int(s.arts[id]) if int(s.arts[id]) > 1 else ""))
		var by_type: PackedStringArray = []
		for label in s.dealt:
			by_type.append("%s %s" % [_type_name(str(label)), _amount(float(s.dealt[label]))])
		var slots := {"who": _who(side), "arts": ", ".join(arts) if not arts.is_empty() else tr("no art fired"),
			"dealt": _amount(float(s.total)), "types": ", ".join(by_type),
			"hp": _amount(maxf(0.0, float(s.hp))) if bool(s.seen) else "?", "qi": _amount(maxf(0.0, float(s.qi))) if bool(s.seen) else "?"}
		var tpl: String = tr("{who}: {arts} · after {hp} health, {qi} linh lực")
		if not by_type.is_empty():
			tpl = tr("{who}: {arts} · dealt {dealt} ({types}) · after {hp} health, {qi} linh lực")
		parts.append(tpl.format(slots))
	return "%5.1f  %s" % [float(e.t_ms) / 1000.0, "  │  ".join(parts)]


## The result-and-reasons line (only once playback has ended): the ending and who won, then up to three recorded facts.
func _result_line() -> String:
	var res: Dictionary = FightLog.result(_fight, _type_of(), 3, float(_cfg.get("log", {}).get("qi_low_share", 0.5)))
	var w: String = str(res.winner)
	var who: String = tr("you won") if w == "A" else (tr("you lost") if w == "B" else tr("no winner"))
	var head: String = tr("{ending} at {s}\u00a0s: {result}").format({"ending": tr(str(res.ending).capitalize()),
		"s": "%.1f" % float(res.seconds), "result": who})
	var subj: String = str(res.subject)
	var whose: String = tr("your") if subj == "A" else tr("{name}'s").format({"name": str(_fight.b.name)})
	var said: PackedStringArray = []
	for r in res.reasons:
		match str(r.key):
			"qi_low":
				said.append(tr("{whose} linh lực was below the cheapest art's cost for {share}\u00a0% of the fight").format(
					{"whose": whose, "share": "%d" % roundi(float(r.share) * 100.0)}))
			"taken_share":
				said.append(tr("{share}\u00a0% of the damage {who} took was {label}").format(
					{"share": "%d" % roundi(float(r.share) * 100.0), "who": _who(subj), "label": _type_name(str(r.label))}))
			"top_source":
				var src: String = str(r.art)
				var src_name: String = _art_name(str(r.side), src)
				if src == "" or src == "basic":
					src_name = tr("Basic attacks")
				elif src.contains(":"):
					src_name = _pretty(src.get_slice(":", 1))
				said.append(tr("{art} dealt {share}\u00a0% of it").format({"art": src_name, "share": "%d" % roundi(float(r.share) * 100.0)}))
			"dealt_taken":
				said.append(tr("{who} dealt {dealt} and took {taken}").format(
					{"who": _who(subj), "dealt": _amount(float(r.dealt)), "taken": _amount(float(r.taken))}))
	if said.is_empty():
		return head + "."
	var body: String = "; ".join(said)
	return "%s. %s." % [head, body.left(1).to_upper() + body.substr(1)]


## Rebuilds the log's lines when the rows shown, the mode, a filter, an expansion or the ending changed.
func _render_log() -> void:
	var rows: Array = _state.log
	var key: String = "%d|%s|%s|%s|%s|%s" % [rows.size(), _log_mode, str(_log_opts.sides), str(_log_opts.groups),
		str(_expanded.keys()), str(ended())]
	if key == _log_key:
		return
	_log_key = key
	var lines: Array = []
	_line_entries = {}
	var result_colour: Color = Color.from_string(str(_cfg.get("log", {}).get("result_color", "#F2CC73")), Color(0.95, 0.8, 0.45))
	var full_colour: Color = Color.from_string(str(_cfg.get("log", {}).get("full_color", "#DCDEE6")), Color(0.86, 0.87, 0.9))
	if ended():
		lines.append({"id": "result", "text": _result_line(), "color": result_colour})
	var overload_colour: Color = Color("#84191B") if not _colourblind else CB_DEBUFF
	var overload_idx: int = 0
	for ov in FightLog.overload_rows(_fight):
		if FightLog.passes(ov, _log_opts):
			var oid: String = "ov:%d" % overload_idx
			_line_entries[oid] = ov
			lines.append({"id": oid, "text": "  " + _line(ov), "color": overload_colour})
		overload_idx += 1
	var entries: Array = FightLog.summary(rows, _log_opts) if _log_mode == "summary" else FightLog.full(rows, _log_opts, _type_of())
	var prefix: String = "s:" if _log_mode == "summary" else "f:"
	for k in range(entries.size() - 1, -1, -1):   # newest at the top
		var e: Dictionary = entries[k]
		var id: String = prefix + str(e.id)
		_line_entries[id] = e
		var open: bool = _expanded.has(id)
		var mark: String = "  "
		if _expandable(e):
			mark = "▾ " if open else "▸ "
		var text: String = _pulse_text(e) if _log_mode == "full" else _entry_text(e)
		var colour: Color = _side_paper(str(e.side)) if _log_mode == "summary" else full_colour
		lines.append({"id": id, "text": mark + text, "color": colour})
		if open:
			for child in _expansion(e):
				lines.append({"id": "%s>%d" % [id, int(child.row)], "text": "      " + str(child.text),
					"color": _side_paper(str(child.side)).lightened(0.15)})
	_log.set_lines(lines)


## True when activating the entry shows more: a folded entry's rows, a pulse's rows, or a hit's recorded amounts.
func _expandable(e: Dictionary) -> bool:
	return str(e.kind) in ["pulse", "hit"] or int(e.get("count", 1)) > 1 or int(e.get("hits", 0)) > 0


## The lines an expanded entry opens: its rows newest first, and for a single hit (or a fired art's hits) the amounts
## the record holds. The defence steps are not recorded yet, so this is not the Breakdown.
func _expansion(e: Dictionary) -> Array:
	var rows: Array = _state.log
	var out: Array = []
	var idx: Array = Array(e.rows)
	var single_hit: bool = str(e.kind) == "hit" and int(e.get("count", 1)) == 1
	if single_hit or (str(e.kind) == "art" and int(e.get("hits", 0)) > 0):
		for i in idx:
			var r: Dictionary = rows[int(i)]
			if str(r.kind) != "hit":
				continue
			var v: Array = Array(r.values)
			var tpl: String = tr("{before} before defence, {dealt} dealt; {target} at {hp} health. The defence steps are not recorded yet.")
			out.append({"row": int(i), "side": str(r.side), "text": tpl.format({"before": _amount(float(v[0]) if v.size() > 0 else 0.0),
				"dealt": _amount(FightLog.dealt(r)), "target": _who(FightPlayback.foe_of(str(r.side))),
				"hp": _amount(float(v[2]) if v.size() > 2 else 0.0)})})
		return out
	for k in range(idx.size() - 1, -1, -1):
		var r2: Dictionary = rows[int(idx[k])]
		out.append({"row": int(idx[k]), "side": str(r2.side), "text": _line(r2)})
	return out


## Clicking or pressing Enter on a line pauses playback and opens or closes what the line holds.
func _on_line_activated(id: String) -> void:
	_playing = false
	var base: String = id.get_slice(">", 0)
	if _line_entries.has(base) and _expandable(_line_entries[base]):
		if _expanded.has(base):
			_expanded.erase(base)
		else:
			_expanded[base] = true
	_render()
	_log.select_id(base)


## Switches the log to [param mode] ("summary" or "full").
func set_log_mode(mode: String) -> void:
	_log_mode = mode
	_expanded = {}
	for m in ["summary", "full"]:
		(_filter_buttons[m] as Button).set_pressed_no_signal(m == mode)
	if _pb != null:
		_render()


## Shows or hides [param key] in the log: a side ("A", "B") or a group (FightLog.FILTER_GROUPS).
func set_log_filter(key: String, on: bool) -> void:
	if key in ["A", "B"]:
		_log_opts.sides[key] = on
	else:
		_log_opts.groups[key] = on
	(_filter_buttons[key] as Button).set_pressed_no_signal(on)
	_dim_off(_filter_buttons[key])
	if _pb != null:
		_render()


## The log's list (for the demo checks).
func log_view() -> FightLogView:
	return _log


## The side ("A" or "B") whose entry the shown log line [param id] stands for, "" for the result line and expansions.
func log_line_side(id: String) -> String:
	return str(_line_entries[id].get("side", "")) if _line_entries.has(id) else ""


## The log's filter button for [param key] (a mode, a side or a group; for the demo checks).
func log_button(key: String) -> Button:
	return _filter_buttons.get(key)


func _build_log_filters(parent: Control, title_row: Control) -> void:
	var group := ButtonGroup.new()   # the mode: a small two-part switch beside the title
	var seg := HBoxContainer.new()
	seg.add_theme_constant_override("separation", 0)
	title_row.add_child(seg)
	_filter_button(seg, "summary", tr("Summary"), tr("One line per event; repeats fold (click a line to open it)"), group)
	_filter_button(seg, "full", tr("Full"), tr("One line per pulse: arts, damage by type, health and linh lực after"), group)
	var flow := HFlowContainer.new()   # the filters: light chips by side and by kind (interaction-patterns.md)
	flow.name = "LogFilterFlow"
	flow.add_theme_constant_override("h_separation", 3)
	flow.add_theme_constant_override("v_separation", 4)
	parent.add_child(flow)
	var show := Label.new()
	show.text = tr("Show:")
	show.theme_type_variation = &"RowLabel"
	show.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	flow.add_child(show)
	_filter_button(flow, "A", tr("You"), tr("Show your lines"), null)
	_filter_button(flow, "B", tr("Foe"), tr("Show the foe's lines"), null)
	var names := {"damage": tr("Damage"), "arts": tr("Arts"), "companions": tr("Companions"), "stacks": tr("Stacks"), "status": tr("Status"),
		"feeds": tr("Feeds"), "qi": tr("Linh lực")}
	for g in FightLog.FILTER_GROUPS:
		_filter_button(flow, g, str(names[g]), tr("Show or hide {kind} lines").format({"kind": str(names[g]).to_lower()}), null)


func _filter_button(flow: Control, key: String, text: String, tip: String, grp: ButtonGroup) -> void:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_group = grp
	b.button_pressed = key != "full"
	b.add_theme_font_size_override("font_size", int(_cfg.get("log", {}).get("chip_font_px", 14)))
	_chip_style(b, grp != null)
	TooltipLayer.set_tip(b, tip)
	if grp != null:
		b.pressed.connect(func(): set_log_mode(key))
	else:
		b.toggled.connect(func(on: bool): set_log_filter(key, on))
	_filter_buttons[key] = b
	flow.add_child(b)
	_dim_off(b)


## A light parchment chip (a filter) or a part of the mode switch: active filters render as lit dark-wood plaques with
## brass rims and bone text; inactive filters render as recessed parchment chips with ink text for unmistakable contrast.
func _chip_style(b: Button, mode: bool) -> void:
	var ink := Color("#2B2118")
	var bone := Color("#E8D9B5")
	var brass := Color("#C9A25A")
	var hpad: int = 8 if mode else 5
	var mk := func(bg: Color, border: Color) -> StyleBoxFlat:
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg
		sb.border_color = border
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(0 if mode else 3)
		sb.content_margin_left = hpad
		sb.content_margin_right = hpad
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		return sb
	var off: Color = Color("#D8C7A0")
	var on: Color = Color("#5E4316") if mode else Color("#2A1A12")
	var on_edge: Color = Color("#C9A25A") if not mode else Color(0.37, 0.26, 0.09, 0.95)
	b.add_theme_stylebox_override(&"normal", mk.call(off, Color(0.37, 0.26, 0.09, 0.55)))
	b.add_theme_stylebox_override(&"hover", mk.call(off.lightened(0.08), Color(0.37, 0.26, 0.09, 0.85)))
	b.add_theme_stylebox_override(&"pressed", mk.call(on, on_edge))
	b.add_theme_stylebox_override(&"hover_pressed", mk.call(on.lightened(0.08), brass))
	for k: StringName in [&"font_color", &"font_hover_color", &"font_focus_color"]:
		b.add_theme_color_override(k, ink)
	for k: StringName in [&"font_pressed_color", &"font_hover_pressed_color"]:
		b.add_theme_color_override(k, bone)


## An off filter is drawn slightly recessed as well as unpressed, while staying readable.
func _dim_off(b: Button) -> void:
	if b.button_group == null:
		b.modulate.a = 1.0 if b.button_pressed else 0.72


func _type_of() -> Callable:
	var arts_of := {"A": Array(_fight.a.get("arts", [])), "B": Array(_fight.b.get("arts", []))}
	var comps_of := {"A": Array(_fight.a.get("companions", [])), "B": Array(_fight.b.get("companions", []))}
	return func(r: Dictionary) -> String: return FightLog.type_label(r, arts_of, comps_of)


func _who(side: String) -> String:
	if side == "A":
		return str(_fight.a.name)
	if side == "B":
		return str(_fight.b.name)
	return "?"


func _amount(x: float) -> String:
	return HudReadouts.stones_text(x)


func _hit_kind_name(kind: String) -> String:
	return tr("a companion") if kind == "companion" else tr("a basic attack")


## The art in [param side]'s slot [param i] (feeds name slots).
func _slot_art(side: String, i: int) -> String:
	var arts: Array = Array((_fight.a if side == "A" else _fight.b).get("arts", []))
	if i >= 0 and i < arts.size():
		return _art_name(side, str(arts[i].id))
	return tr("slot {n}").format({"n": i + 1})


# --- Overlay: floating numbers and link lines -------------------------------------------------------------------------

func _draw_overlay() -> void:
	if _pb == null or _state.is_empty():
		return
	var recent_ms: float = float(_cfg.get("recent_ms", 900))
	var link_ms: float = float(_cfg.get("link_ms", 700))
	var font: Font = get_theme_default_font()
	# One floating number per side per pulse (AC 22): the hits and ticks a side took in a pulse add up into one number,
	# coloured by the largest part, rising from that pulse's latest hit.
	var group_ms: float = float(_cfg.get("float_group_ms", 1000))
	var groups := {}
	for r in _state.recent:
		var kind0: String = str(r.kind)
		if kind0 != "hit" and kind0 != "tick":
			continue
		var target: String = FightPlayback.foe_of(str(r.side))
		if kind0 == "tick" and str(r.other) in ["A", "B"]:
			target = str(r.other)
		var gk: String = "%s|%d" % [target, int(float(r.t_ms) / group_ms)]
		var g: Dictionary = groups.get(gk, {"target": target, "sum": 0.0, "t": 0.0, "big": -1.0, "row": r, "hit": false})
		var d: float = FightLog.dealt(r)
		g.sum = float(g.sum) + d
		g.t = maxf(float(g.t), float(r.t_ms))
		g.hit = bool(g.hit) or kind0 == "hit"
		if d > float(g.big):
			g.big = d
			g.row = r
		groups[gk] = g
	for gk in groups:
		var g: Dictionary = groups[gk]
		var bar: Control = _cols[str(g.target)].hp
		var rect: Rect2 = Rect2(bar.global_position - _overlay.global_position, bar.size)
		var share: float = clampf((_t - float(g.t)) / recent_ms, 0.0, 1.0)
		var alpha: float = 1.0 if ended() else clampf(1.0 - maxf(0.0, share - 0.78) / 0.22, 0.0, 1.0)
		if alpha <= 0.02:
			continue
		var spec: Dictionary = _callout_spec(g, alpha)
		var text: String = str(spec.text)
		var c: Color = spec.text_color
		var fs: int = int(spec.font_size)
		var tw: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var ph: float = font.get_height(fs) + 4.0
		var pw: float = tw + 16.0
		# Docked cleanly ABOVE the struck Health bar in its dedicated callout lane (never overlapping the Health bar)
		var mirrored: bool = str(g.target) == "B"
		var px_raw: float = rect.position.x if mirrored else rect.end.x - pw
		var px: float = clampf(px_raw, rect.position.x, maxf(rect.position.x, rect.end.x - pw))
		var rise: float = 0.0 if ended() else share * 4.0
		var plate_bottom: float = rect.position.y - 3.0 - rise
		var plate_top: float = plate_bottom - ph
		var plate := Rect2(Vector2(px, plate_top), Vector2(pw, ph))
		var at := Vector2(px + 8.0, plate_top + (ph + font.get_ascent(fs) - font.get_descent(fs)) * 0.5)
		_plate.bg_color = spec.bg_color
		_plate.border_color = spec.border_color
		_overlay.draw_style_box(_plate, plate)
		draw_string_outline_on(font, at, text, fs, c)
	for r in _state.recent:
		var age: float = _t - float(r.t_ms)
		var kind: String = str(r.kind)
		var v: Array = Array(r.values)
		if kind == "feed" and age <= link_ms:
			var slots: Array = _cols[str(r.side)].slots
			var i: int = int(v[0]) if v.size() > 0 else -1
			var j: int = int(v[1]) if v.size() > 1 else -1
			if i >= 0 and j >= 0 and i < slots.size() and j < slots.size():
				var a: Vector2 = (slots[i] as Control).get_global_rect().get_center() - _overlay.global_position
				var b: Vector2 = (slots[j] as Control).get_global_rect().get_center() - _overlay.global_position
				var c2 := Color(0.95, 0.85, 0.4, 1.0 - age / link_ms)
				_overlay.draw_line(a, b, c2, 3.0)
				var dir: Vector2 = (b - a).normalized()
				_overlay.draw_line(b - dir * 14.0, b - dir * 24.0 + dir.orthogonal() * 7.0, c2, 3.0)
				_overlay.draw_line(b - dir * 14.0, b - dir * 24.0 - dir.orthogonal() * 7.0, c2, 3.0)
				draw_string_outline_on(font, b + Vector2(-16, -30), "−%.1f\u00a0s" % ((float(v[2]) if v.size() > 2 else 0.0) / 1000.0), 14, c2)


## Builds the text, colours and font size for one CalloutLane damage or blocked pill.
func _callout_spec(g: Dictionary, alpha: float) -> Dictionary:
	var dealt_sum: float = float(g.sum)
	if dealt_sum > 0.0:
		var prefix: String = tr("Hit") if bool(g.hit) else tr("Tick")
		var c: Color = _hit_colour(g.row).lightened(0.18)
		c.a = alpha
		var hit_edge: Color = CB_DEBUFF if _colourblind else CALLOUT_HIT_BORDER
		return {"text": "%s −%s" % [prefix, HudReadouts.stones_text(dealt_sum)], "text_color": c,
			"bg_color": Color(CALLOUT_BG, 0.94 * alpha), "border_color": Color(hit_edge, 0.95 * alpha),
			"font_size": 16 if bool(g.hit) else 14}
	var blk_edge: Color = CB_BUFF if _colourblind else CALLOUT_BLOCKED_BORDER
	return {"text": tr("Blocked"), "text_color": Color(CALLOUT_BLOCKED_TEXT, alpha),
		"bg_color": Color(CALLOUT_BG, 0.94 * alpha), "border_color": Color(blk_edge, 0.95 * alpha),
		"font_size": 14}


func draw_string_outline_on(font: Font, at: Vector2, text: String, fs: int, c: Color) -> void:
	_overlay.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0, 0, 0, c.a))
	_overlay.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)


## A hit's colour: its art's damage type (art bible 7.5), physical for a basic attack; a tick's its element.
func _hit_colour(r: Dictionary) -> Color:
	var cols: Dictionary = _cfg.get("dtype_colors", {})
	if str(r.kind) == "tick":
		return Color.from_string(str(_cfg.get("element_colors", {}).get(str(r.art), "#DDDDDD")), Color(0.87, 0.87, 0.87))
	var info: Dictionary = _fight.a if str(r.side) == "A" else _fight.b
	var dtype: String = "phys"
	for art in info.arts:
		if str(art.id) == str(r.art):
			dtype = str(art.get("dtype", "phys"))
	if _colourblind and dtype == "heal":
		return CB_BUFF
	return Color.from_string(str(cols.get(dtype, "#DDDDDD")), Color(0.87, 0.87, 0.87))


# --- Building ---------------------------------------------------------------------------------------------------------

func _column_shell(parent: Control) -> Dictionary:
	var frame := PanelContainer.new()   # a carved frame over the wood board (art bible 7.10, the picked mock-up)
	frame.theme_type_variation = &"BoardPanel"
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(frame)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	frame.add_child(box)
	return {"box": box, "slots": []}


## Builds [param side]'s column from its loadout [param info].
func _build_column(side: String, info: Dictionary) -> void:
	var col: Dictionary = _cols[side]
	var box: VBoxContainer = col.box
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	var mirror: bool = side == "B"
	# portrait, name, realm and roots
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	top.alignment = BoxContainer.ALIGNMENT_END if mirror else BoxContainer.ALIGNMENT_BEGIN
	box.add_child(top)
	var short: bool = get_viewport_rect().size.y < float(_cfg.get("band_stack_min_h", 900))   # 1280x720: everything fits
	var px: int = int(_cfg.get("portrait_px", 84)) if not short else 72
	# the painted portrait in a round brass medallion (the user's pick 2026-11-24, mock-up r5-fight-b2); a person with
	# no portrait shows the placeholder (ui-code.md)
	var ptex: Texture2D = PortraitPicker.texture_for(info.get("portrait", {}))
	var portrait: Control = Illustrated.medallion(ptex if ptex != null else PlaceholderArt.texture(), float(px))
	portrait.mouse_filter = Control.MOUSE_FILTER_STOP
	TooltipLayer.set_tip(portrait, _sheet_tip(side, info))
	var names := VBoxContainer.new()
	var nm := Label.new()
	nm.text = str(info.name) + ("  " + tr("(You)") if side == "A" else "")
	nm.theme_type_variation = &"WoodHeading"
	nm.add_theme_color_override("font_color", _side_colour(side))
	col.name_lbl = nm
	var rl := Label.new()
	rl.text = "%s · %s" % [str(info.realm), str(info.get("roots", ""))]
	rl.theme_type_variation = &"WoodLabel"
	rl.add_theme_font_size_override("font_size", 14)
	rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # never truncated (Localization)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for l in [nm, rl]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if mirror else HORIZONTAL_ALIGNMENT_LEFT
		names.add_child(l)
	if mirror:
		top.add_child(names)
		top.add_child(portrait)
	else:
		top.add_child(portrait)
		top.add_child(names)
	# dedicated callout lane above Health so floating damage/blocked plates never overlap the Health bar or roots text
	var callout_lane := Control.new()
	callout_lane.name = "CalloutLane"
	callout_lane.custom_minimum_size = Vector2(0, 26 if not short else 24)
	callout_lane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(callout_lane)
	# bars
	var bc: Dictionary = _cfg.get("bar_colors", {})
	col.hp = _bar(box, tr("Health"), str(bc.get("health", "#C04040")), mirror, tr("Health: at 0 this side is down."))
	col.hp.item_rect_changed.connect(_overlay.queue_redraw)
	var body: float = float(info.get("body_shield", 0.0))
	if body > 0.0:
		var b := _bar(box, tr("Body shield"), str(bc.get("body", "#B08A5A")), mirror,
			tr("The body shield sits over health; chaos and Soul pass it. Its drain is not in the record yet."))
		b.note = tr("(start)")
		b.set_reading(body * float(_pb.max_hp[side]), body * float(_pb.max_hp[side]))
	var ward_total: float = 0.0
	for sh in Array(info.get("shields", [])):
		if not bool(sh.get("body", false)):
			ward_total += float(sh.get("size", 0.0))
	col.ward = null
	if ward_total > 0.0:
		var w := _bar(box, tr("Ward shield"), str(bc.get("ward", "#7AB8D8")), mirror,
			tr("Ward shields in slot order. Their soaking is not in the record yet."))
		w.hatched = true
		w.note = tr("(start)")
		w.set_reading(ward_total, ward_total)
		col.ward = w
	col.qi = _bar(box, tr("Linh lực"), str(bc.get("qi", "#1F5498")), mirror,
		tr("Linh lực pays for arts and wards; the hatched end is reserved (wards and formation)."))
	col.qi.add_theme_color_override(&"text", QI_TEXT)
	col.qi.draw.connect(_draw_qi_outline.bind(col.qi))
	# the formation (Formations rule 11; the user's pick 2026-11-24, mock-up r5-fight-b2): the side's formation drawn on
	# its board with the live art slots on its nodes, plain slots under it; the Plain Row is a row of slots
	var dg: Dictionary = info.get("diagram", {})
	var share: float = float(dg.get("share", 1.0))
	var ftitle: String = (tr("FORMATION · %s · %s\u00a0%.0f\u00a0%%") % [str(dg.name), tr("laid") if share >= 1.0 else tr("carried"), share * 100.0]) if not dg.is_empty() else (tr("FORMATION · Plain Row"))
	var ftitle_tip: String = (tr("%s (%s): %s") % [str(dg.name), str(dg.get("name_vi", "")), str(dg.get("idea", ""))]) if not dg.is_empty() else tr("Plain slots: no formation set, no rules, no reservation.")
	var fh := _row_title(box, ftitle, mirror, &"WoodRowLabel", ftitle_tip)
	fh.name = "FormationTitle"
	col.slots = []
	col.board = null
	col.board_cb_overlay = null
	col.arts_section = null
	var spx: int = int(_cfg.get("slot_px", 48))
	if _show_formation_diagram:
		var board: FormationBoard = null
		var node_of_slot: Dictionary = {}   # art index -> formation node (1-based)
		if dg.is_empty() and not Array(info.arts).is_empty():   # the Plain Row on the same board: a straight row of plain nodes
			var pn: Array = []
			for i in Array(info.arts).size():
				pn.append({"n": i + 1, "polarity": "", "words": tr("a plain slot: no rule"), "pos": [i, 0], "open": true, "unlock": 1, "art": "", "art_name": "", "icon": "", "slot": i})
			dg = {"plain": true, "name": tr("Plain Row"), "nodes": pn, "links": [], "figure": [{"shape": "poly", "points": [[-0.6, 0], [Array(info.arts).size() - 0.4, 0]], "closed": false}]}
		if not dg.is_empty():
			board = FormationBoard.new()
			board.name = "FormationBoard"
			board.draw_icons = false
			board.node_px = float(_cfg.get("formation_node_px", 20.0)) if not short else float(_cfg.get("formation_node_px_short", 16.0))
			board.dim = 1.0 if share >= 1.0 else 0.78   # a carried formation is drawn a little dimmer (GDD Visual)
			board.size_flags_vertical = Control.SIZE_FILL
			board.custom_minimum_size = Vector2(0, int(_cfg.get("formation_board_h", 148)) if not short else int(_cfg.get("formation_board_h_short", 96)))
			board.show_view(dg)
			var cb_overlay := Control.new()
			cb_overlay.name = "FormationCbOverlay"
			cb_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
			cb_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cb_overlay.draw.connect(_draw_formation_cb_overlay.bind(board, cb_overlay))
			board.add_child(cb_overlay)
			board.resized.connect(cb_overlay.queue_redraw)
			box.add_child(board)
			col.board = board
			col.board_cb_overlay = cb_overlay
			for nd in Array(dg.nodes):
				if int(nd.get("slot", -1)) >= 0:
					node_of_slot[int(nd.slot)] = int(nd.n)
		var arts_flow := _flow(box, mirror)
		for i in Array(info.arts).size():
			var art: Dictionary = info.arts[i]
			var slot := FightSlot.new()
			slot.icon = _icon("arts/art_%s.png" % _file_id(str(art.id)))
			var sd: String = side
			var idx: int = i
			TooltipLayer.set_tip(slot, func(_at: Vector2) -> Dictionary: return _art_tip(sd, idx))
			if board != null and node_of_slot.has(i):
				slot.frame = "node"
				board.attach(int(node_of_slot[i]), slot)
			else:
				slot.set_px(spx)
				arts_flow.add_child(slot)
			col.slots.append(slot)
		arts_flow.visible = arts_flow.get_child_count() > 0
	else:
		var arts_flow: HFlowContainer = _slot_row(box, tr("ARTS"), mirror, ftitle_tip)
		var section: PanelContainer = arts_flow.get_meta(&"rim") as PanelContainer
		section.name = "CombatArtsSection"
		section.size_flags_vertical = Control.SIZE_FILL
		col.arts_section = section
		var arts_arr: Array = Array(info.arts)
		if arts_arr.is_empty():
			var empty_art := FightSlot.new()
			empty_art.set_px(spx)
			empty_art.frame = "empty"
			TooltipLayer.set_tip(empty_art, tr("No combat arts equipped"))
			arts_flow.add_child(empty_art)
		else:
			for i in arts_arr.size():
				var art: Dictionary = arts_arr[i]
				var slot := FightSlot.new()
				slot.set_px(spx)
				slot.frame = "art"
				slot.icon = _icon("arts/art_%s.png" % _file_id(str(art.id)))
				var sd: String = side
				var idx: int = i
				TooltipLayer.set_tip(slot, func(_at: Vector2) -> Dictionary: return _art_tip(sd, idx))
				arts_flow.add_child(slot)
				col.slots.append(slot)
	# wards, items
	var rows := VBoxContainer.new()   # one parchment band per row, together filling the column (the picked mock-up)
	rows.add_theme_constant_override("separation", 4)
	rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(rows)
	box = rows
	var pair1 := HBoxContainer.new()
	pair1.add_theme_constant_override("separation", 4)
	pair1.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(pair1)
	var wflow := _slot_row(pair1, tr("WARDS"), mirror, tr("Ward slots: up, down and broken states are not in the record yet."))
	var wpx: int = int(_cfg.get("ward_px", 40))
	var wards: Array = Array(info.get("wards", []))
	if wards.is_empty():
		var empty := FightSlot.new()
		empty.set_px(wpx)
		empty.frame = "empty"
		TooltipLayer.set_tip(empty, tr("No ward in this slot"))
		wflow.add_child(empty)
	for w in wards:
		var ws := FightSlot.new()
		ws.set_px(wpx)
		ws.frame = "ward"
		ws.icon = _ward_icon(w)
		TooltipLayer.set_tip(ws, {"title": _pretty(str(w.id)), "fact": "%s · %s" % [tr("Ward"), _pretty(str(w.model))],
			"lines": ["%s %s" % [tr("Cost"), HudReadouts.stones_text(float(w.cost))], "%s %s" % [tr("Drain"), HudReadouts.stones_text(float(w.drain))],
				"%s %.1f\u00a0s · %s %.1f\u00a0s" % [tr("Cooldown"), float(w.cooldown), tr("up"), float(w.up)],
				"%s %s · %s %s" % [tr("Shield"), HudReadouts.stones_text(float(w.shield)), tr("block"), HudReadouts.stones_text(float(w.block))]]})
		wflow.add_child(ws)
	var iflow := _slot_row(pair1, tr("ITEMS"), mirror, tr("Fight items are not in the game yet."))
	for _i in int(_cfg.get("item_slots", 2)):
		var it := FightSlot.new()
		it.set_px(wpx)
		it.frame = "empty"
		TooltipLayer.set_tip(it, tr("Item slot: fight items are not in the game yet"))
		iflow.add_child(it)
	if mirror and pair1.get_child_count() >= 2:
		pair1.move_child(pair1.get_child(1), 0)
	# buffs, debuffs, status
	var pair2 := HBoxContainer.new()
	pair2.add_theme_constant_override("separation", 4)
	pair2.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(pair2)
	col.buffs = _slot_row(pair2, tr("BUFFS"), mirror, tr("Element stacks that help this side: icon and count, green halo, ↑"))
	col.buffs_rim = col.buffs.get_meta(&"rim")
	col.buffs_title = col.buffs.get_meta(&"title_lbl")
	col.debuffs = _slot_row(pair2, tr("DEBUFFS"), mirror, tr("Element stacks that hurt this side: icon and count, red dashed halo, ↓"))
	col.debuffs_rim = col.debuffs.get_meta(&"rim")
	col.debuffs_title = col.debuffs.get_meta(&"title_lbl")
	if mirror and pair2.get_child_count() >= 2:
		pair2.move_child(pair2.get_child(1), 0)
	var pair3 := HBoxContainer.new()
	pair3.add_theme_constant_override("separation", 4)
	pair3.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(pair3)
	col.status = _slot_row(pair3, tr("STATUS"), mirror, tr("Statuses on this side, and the build's Effects that have fired"))
	var nums := HBoxContainer.new()   # the fighter's key numbers (B2's slim row): the full sheet is the portrait's tooltip
	nums.name = "KeyNumbers"
	nums.add_theme_constant_override("separation", 3)
	nums.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pair3.add_child(nums)
	if mirror and pair3.get_child_count() >= 2:
		pair3.move_child(nums, 0)
	var sh: Dictionary = info.get("sheet", {})
	for kv in [[tr("Ward"), _amount(float(sh.get("ward_pts", 0.0)))], [tr("Block"), "%.2f" % float(info.get("block", 0.0))],
			[tr("Evade"), "%.0f\u00a0%%" % (float(info.get("evade", 0.0)) * 100.0)], [tr("Crit"), "%.0f\u00a0%%" % (float(info.get("crit", 0.0)) * 100.0)]]:
		var t := PanelContainer.new()
		t.theme_type_variation = &"PaperPanel"
		var tv := VBoxContainer.new()
		tv.add_theme_constant_override("separation", 0)
		t.add_child(tv)
		var tl := Label.new()
		tl.text = str(kv[0])
		tl.theme_type_variation = &"RowLabel"
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var vl := Label.new()
		vl.text = str(kv[1])
		vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tv.add_child(tl)
		tv.add_child(vl)
		t.custom_minimum_size = Vector2(64, 0)
		nums.add_child(t)
	# DOWN indicator: bone #E8D9B5 on cinnabar #84191B seal plaque (7.0:1; never cinnabar text on rosewood, art bible §4)
	var down_row := HBoxContainer.new()
	down_row.alignment = BoxContainer.ALIGNMENT_END if mirror else BoxContainer.ALIGNMENT_BEGIN
	box.add_child(down_row)
	var down_pill := PanelContainer.new()
	down_pill.name = "DownPill"
	var dsb := StyleBoxFlat.new()
	dsb.bg_color = Color("#84191B")
	dsb.border_color = Color("#C9A25A")
	dsb.set_border_width_all(1)
	dsb.set_corner_radius_all(3)
	dsb.content_margin_left = 10
	dsb.content_margin_right = 10
	dsb.content_margin_top = 2
	dsb.content_margin_bottom = 2
	down_pill.add_theme_stylebox_override(&"panel", dsb)
	down_pill.visible = false
	down_row.add_child(down_pill)
	col.down_pill = down_pill
	col.down = Label.new()
	col.down.theme_type_variation = &"HeadingLabel"
	col.down.add_theme_color_override("font_color", Color("#E8D9B5"))
	col.down.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	down_pill.add_child(col.down)
	_build_companion_strip(side, col, box, info, mirror)
	_apply_colourblind_styles()


func _build_companion_strip(side: String, col: Dictionary, box: Control, info: Dictionary, mirror: bool) -> void:
	var comps: Array = Array(info.get("companions", []))
	var strip := PanelContainer.new()
	strip.name = "CompanionsStrip_" + side
	var ssb := StyleBoxFlat.new()
	ssb.bg_color = Color("#16191D")
	ssb.border_color = Color("#6E5432")
	ssb.set_border_width_all(1)
	ssb.set_corner_radius_all(3)
	ssb.content_margin_left = 6
	ssb.content_margin_right = 6
	ssb.content_margin_top = 4
	ssb.content_margin_bottom = 4
	strip.add_theme_stylebox_override(&"panel", ssb)
	strip.visible = not comps.is_empty()
	box.add_child(strip)
	col.comp_strip = strip
	col.comp_tiles = []
	col.comp_overflow = null
	if comps.is_empty():
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_END if mirror else BoxContainer.ALIGNMENT_BEGIN
	strip.add_child(row)
	var hdr := Label.new()
	hdr.text = tr("COMPANIONS")
	hdr.add_theme_font_size_override("font_size", 11)
	hdr.add_theme_color_override("font_color", Color("#C9A25A"))
	hdr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(hdr)
	var shown_count: int = mini(4, comps.size())
	for i in shown_count:
		var cd: Dictionary = comps[i] as Dictionary
		var tile := PanelContainer.new()
		tile.name = "CompanionTile_%s_%d" % [side, i]
		var tsb := StyleBoxFlat.new()
		tsb.bg_color = Color("#1E2227")   # Art Bible §7.6 dark tile, 1 px drop shadow, no outer glow
		tsb.border_color = Color("#6E5432")
		tsb.set_border_width_all(1)
		tsb.set_corner_radius_all(3)
		tsb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
		tsb.shadow_size = 1
		tsb.shadow_offset = Vector2(0, 1)
		tsb.content_margin_left = 4
		tsb.content_margin_right = 5
		tsb.content_margin_top = 2
		tsb.content_margin_bottom = 2
		tile.add_theme_stylebox_override(&"panel", tsb)
		var trw := HBoxContainer.new()
		trw.add_theme_constant_override("separation", 4)
		tile.add_child(trw)
		var icon_path: String = str(cd.get("icon", cd.get("portrait", "")))
		var tex: Texture2D = _icon(icon_path) if icon_path != "" else null
		if tex != null:
			var ic := TextureRect.new()
			ic.texture = tex
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.custom_minimum_size = Vector2(22, 22)
			trw.add_child(ic)
		else:
			var ph := PlaceholderArt.make(Vector2(22, 22), str(cd.get("name", "C")).left(2))
			trw.add_child(ph)
		var tcol := VBoxContainer.new()
		tcol.add_theme_constant_override("separation", 0)
		trw.add_child(tcol)
		var nm_l := Label.new()
		var cname: String = str(cd.get("name", cd.get("id", "Companion")))
		var cnt: int = int(cd.get("count", 0))
		nm_l.text = ("%s ×%d" % [cname, cnt]) if cnt > 1 else cname
		nm_l.add_theme_font_size_override("font_size", 11)
		nm_l.add_theme_color_override("font_color", Color("#E8D9B5"))
		tcol.add_child(nm_l)
		var cd_l := Label.new()
		cd_l.name = "CdLabel"
		cd_l.text = "%.1fs" % float(cd.get("interval", cd.get("cd", 2.0)))
		cd_l.add_theme_font_size_override("font_size", 10)
		cd_l.add_theme_color_override("font_color", Color("#C9A25A"))
		tcol.add_child(cd_l)
		tile.set_meta(&"cd_label", cd_l)
		var tip_lines: Array = [
			"%s · %s" % [tr(str(cd.get("kind", "companion")).capitalize()), _type_name(str(cd.get("dtype", "phys")))],
			tr("Interval %.1f s") % float(cd.get("interval", cd.get("cd", 2.0))),
		]
		if cnt > 0:
			tip_lines.append(tr("Deployed: %d") % cnt)
		if float(cd.get("dmg", 0.0)) > 0.0:
			tip_lines.append(tr("Base strike: %s") % _amount(float(cd.get("dmg", 0.0))))
		TooltipLayer.set_tip(tile, {"title": cname, "fact": str(cd.get("role", tr("Companion"))), "lines": tip_lines})
		row.add_child(tile)
		col.comp_tiles.append(tile)
	if comps.size() > 4:
		var extra: int = comps.size() - 4
		var ov := PanelContainer.new()
		ov.name = "CompanionOverflow_" + side
		var osb := StyleBoxFlat.new()
		osb.bg_color = Color("#2A1A12")
		osb.border_color = Color("#C9A25A")
		osb.set_border_width_all(1)
		osb.set_corner_radius_all(3)
		osb.content_margin_left = 6
		osb.content_margin_right = 6
		osb.content_margin_top = 3
		osb.content_margin_bottom = 3
		ov.add_theme_stylebox_override(&"panel", osb)
		var ol := Label.new()
		ol.text = "+%d" % extra
		ol.add_theme_font_size_override("font_size", 12)
		ol.add_theme_color_override("font_color", Color("#E8D9B5"))
		ov.add_child(ol)
		var extra_lines: Array = []
		for j in range(4, comps.size()):
			var ec: Dictionary = comps[j] as Dictionary
			var ename: String = str(ec.get("name", ec.get("id", "Companion")))
			var ecnt: int = int(ec.get("count", 0))
			extra_lines.append(("%s ×%d" % [ename, ecnt]) if ecnt > 1 else ename)
		TooltipLayer.set_tip(ov, {"title": tr("+%d more companions") % extra, "lines": extra_lines})
		row.add_child(ov)
		col.comp_overflow = ov


## The portrait's tooltip: the side's fight sheet (spec Component Inventory, Portrait) as the fight record has it.
func _sheet_tip(side: String, info: Dictionary) -> Dictionary:
	var sh: Dictionary = info.get("sheet", {})
	var lines: Array = [
		tr("Health\u00a0{hp} · linh lực\u00a0{qi}").format({"hp": _amount(float(_pb.max_hp[side])), "qi": _amount(float(_pb.max_qi[side]))}),
		tr("Ward\u00a0{pts} points, layer\u00a0{layer}, drain\u00a0{drain}").format({"pts": _amount(float(sh.get("ward_pts", 0.0))),
			"layer": "%.2f" % float(sh.get("ward_layer", 1.0)), "drain": _amount(float(sh.get("drain", 0.0)))}),
		tr("Body shield {share}\u00a0% of health · block\u00a0{block} points").format({"share": "%.0f" % (float(info.get("body_shield", 0.0)) * 100.0),
			"block": _amount(float(info.get("block", 0.0)))}),
		tr("Crit {crit}\u00a0% (×{mult}) · evade {evade}\u00a0%").format({"crit": "%.0f" % (float(info.get("crit", 0.0)) * 100.0),
			"mult": "%.2f" % float(sh.get("crit_mult", 1.7)), "evade": "%.0f" % (float(info.get("evade", 0.0)) * 100.0)})]
	var res: Dictionary = sh.get("resist", {})
	if not res.is_empty():
		var parts: PackedStringArray = []
		for k in res:
			parts.append("%s\u00a0%s" % [_type_name(str(k)), _amount(float(res[k]))])
		lines.append(tr("Resistance: {list}").format({"list": ", ".join(parts)}))
	else:
		lines.append(tr("Resistance: none by type"))
	lines.append(tr("Thần thức\u00a0{ds} · soul resistance\u00a0{soul}").format({"ds": "%.2f" % float(sh.get("divine_sense", 1.0)),
		"soul": _amount(float(sh.get("soul_res", 0.0)))}))
	var fact: String = "%s · %s" % [str(info.realm), str(info.get("roots", ""))]
	if str(sh.get("power", "")) != "":
		fact += " · " + str(sh.power)
	return {"title": str(info.name), "fact": fact, "lines": lines}


func _art_tip(side: String, i: int) -> Dictionary:
	var info: Dictionary = _fight.a if side == "A" else _fight.b
	var art: Dictionary = info.arts[i]
	var a: Dictionary = _state.get("sides", {}).get(side, {}).get("arts", {}).get(str(art.id), {})
	var lines: Array = [
		"%s\u00a0%d · %s\u00a0%s" % [tr("Fired"), int(a.get("count", 0)), tr("damage so far"), HudReadouts.stones_text(float(a.get("dmg", 0.0)))],
		"%s %.0f\u00a0%%" % [tr("Charged"), _pb.charge(side, str(art.id), _t) * 100.0]]
	if int(art.get("steps", 0)) > 0:
		lines.append("%s %d / %d" % [tr("Step"), int(a.get("step", 0)), int(art.steps)])
	if bool(a.get("empowered", false)):
		lines.append(tr("Empowered for its next firing"))
	var kind: String = _pretty(str(art.get("dtype", "phys")))
	if str(art.get("element", "")) != "":
		kind = "%s · %s" % [_pretty(str(art.element)), kind]
	if str(art.get("rule", "")) != "":
		lines.push_front(str(art.rule))
	return {"id": "%s:%d" % [side, i], "title": _art_name(side, str(art.id)),
		"fact": "%s %.1f\u00a0s · %s %s %s" % [tr("Cooldown"), float(art.cd), tr("costs"), HudReadouts.stones_text(float(art.cost)), tr("linh lực")],
		"summary": kind, "lines": lines}


func _bar(box: Control, title: String, colour: String, mirror: bool, tip: String) -> FightStatBar:
	var b := FightStatBar.new()
	b.title = title
	b.fill = Color.from_string(colour, Color(0.7, 0.3, 0.3))
	b.mirrored = mirror
	TooltipLayer.set_tip(b, tip)
	box.add_child(b)
	return b


func _row_title(box: Control, text: String, mirror: bool, variation: StringName, tip: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if mirror else HORIZONTAL_ALIGNMENT_LEFT
	TooltipLayer.set_tip(l, tip)
	box.add_child(l)
	return l


## One slot row as its own parchment band in a thin gilt line (the picked mock-up): the title above its slots, on the
## outer side (mirrored for the foe); the bands share the column's height, so five rows fit at 1280x720 and no empty
## parchment is left at 1920x1080 (fight-screen.md AC 15).
func _slot_row(box: Control, text: String, mirror: bool, tip: String) -> HFlowContainer:
	var rim := PanelContainer.new()
	var line := StyleBoxFlat.new()
	line.draw_center = false
	line.border_color = Color(0.37, 0.26, 0.09, 0.6)
	line.set_border_width_all(1)
	line.content_margin_left = 1
	line.content_margin_right = 1
	line.content_margin_top = 1
	line.content_margin_bottom = 1
	rim.add_theme_stylebox_override(&"panel", line)
	rim.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rim.size_flags_horizontal = Control.SIZE_EXPAND_FILL   # paired bands share their row (B2)
	box.add_child(rim)
	var band := PanelContainer.new()
	band.theme_type_variation = &"PaperPanel"
	rim.add_child(band)
	# tall screens: the title above the slots; below 900 px the title sits beside them, so five bands still fit
	var compact: bool = get_viewport_rect().size.y < float(_cfg.get("band_stack_min_h", 900))
	var inner: BoxContainer = HBoxContainer.new() if compact else VBoxContainer.new()
	inner.add_theme_constant_override("separation", 8 if compact else 2)
	band.add_child(inner)
	var l := _row_title(inner, text, mirror, &"RowLabel", tip)
	if compact:
		l.custom_minimum_size.x = float(_cfg.get("row_label_px", 76))
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var f := _flow(inner, mirror)
	f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f.set_meta(&"rim", rim)
	f.set_meta(&"title_lbl", l)
	if compact and mirror:
		inner.move_child(f, 0)
	return f


func _flow(box: Control, mirror: bool) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.alignment = FlowContainer.ALIGNMENT_END if mirror else FlowContainer.ALIGNMENT_BEGIN
	f.add_theme_constant_override("h_separation", 6)
	f.add_theme_constant_override("v_separation", 4)
	f.custom_minimum_size = Vector2(0, 32)
	box.add_child(f)
	return f


func _load_texture(path: String) -> Texture2D:
	if path == "":
		return null
	if _icon_cache.has(path):
		return _icon_cache[path] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	elif FileAccess.file_exists(path):
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img != null and not img.is_empty():
			tex = ImageTexture.create_from_image(img)
	_icon_cache[path] = tex
	return tex


func _icon(rel: String) -> Texture2D:
	if rel == "":
		return null
	if rel.begins_with("res://") or rel.begins_with("user://"):
		return _load_texture(rel)
	if _icon_cache.has(rel):
		return _icon_cache[rel] as Texture2D
	var tex: Texture2D = _load_texture(ICONS + rel)
	_icon_cache[rel] = tex
	return tex


func _first_icon(rels: Array) -> Texture2D:
	for rel in rels:
		var t: Texture2D = _icon(str(rel))
		if t != null:
			return t
	return null


## Resolves a ward's painted icon: ui_hud.json fight_screen.ward_icons override, then wards/ward_<id>.png,
## then model fallback (wards/ward_shield.png / wards/ward_resist.png), then wards/ward_default.png.
func _ward_icon(w: Dictionary) -> Texture2D:
	var wid: String = str(w.get("id", ""))
	var overrides: Dictionary = _cfg.get("ward_icons", {})
	var candidates: Array = []
	var mapped: String = str(overrides.get(wid, overrides.get(_file_id(wid), "")))
	if mapped != "":
		candidates.append(mapped)
	if wid != "":
		candidates.append("wards/ward_%s.png" % _file_id(wid))
	var model: String = str(w.get("model", "")).to_lower()
	if model.contains("shield"):
		candidates.append("wards/ward_shield.png")
	elif model.contains("resist"):
		candidates.append("wards/ward_resist.png")
	candidates.append("wards/ward_default.png")
	return _first_icon(candidates)


## Draws a crisp 2 px dark outline behind the Linh lực bar readout so white numerals exceed 4.5:1 over azure fill.
func _draw_qi_outline(bar: FightStatBar) -> void:
	var font: Font = bar.get_theme_default_font()
	if font == null:
		return
	var fs: int = 14
	var text: String = "%s  %s / %s%s" % [bar.title, HudReadouts.stones_text(bar.value), HudReadouts.stones_text(bar.max_value),
		("   " + bar.note) if bar.note != "" else ""]
	var tw: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var tx: float = bar.size.x - tw - 6.0 if bar.mirrored else 6.0
	var ty: float = (bar.size.y + font.get_ascent(fs) - font.get_descent(fs)) * 0.5
	bar.draw_string_outline(font, Vector2(tx, ty), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 2, QI_OUTLINE)
	bar.draw_string(font, Vector2(tx, ty), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, QI_TEXT)


## Draws Okabe-Ito sky-blue (#2B7BBA) vs vermilion (#D55E00) ring + ↑/↓ badge overlays on buff/debuff chips in colourblind mode.
func _draw_chip_cb_overlay(chip: FightChip) -> void:
	if not _colourblind or not (chip.polarity in ["buff", "debuff"]):
		return
	var is_buff: bool = chip.polarity == "buff"
	var c: Color = CB_BUFF if is_buff else CB_DEBUFF
	var glyph: String = "↑" if is_buff else "↓"
	var font: Font = chip.get_theme_default_font()
	if chip.icon != null:
		if is_buff:
			chip.draw_arc(chip.size * 0.5, chip.size.x * 0.5 - 1.0, 0.0, TAU, 32, Color(c, 0.98), 2.0, true)
		else:
			for i in 12:
				var a0: float = TAU * i / 12.0
				chip.draw_arc(chip.size * 0.5, chip.size.x * 0.5 - 1.0, a0, a0 + TAU / 24.0, 4, Color(c, 0.98), 2.2, true)
		var pr := Rect2(Vector2(0, 0), Vector2(13, 15))
		chip.draw_rect(pr, Color(0.043, 0.051, 0.063, 0.95))
		chip.draw_rect(pr, c, false, 1.5)
		if font != null:
			chip.draw_string(font, Vector2(2, 12), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, c.lightened(0.35))
	else:
		chip.draw_rect(Rect2(Vector2.ZERO, chip.size), c, false, 2.0)
		if font != null:
			var cy: float = (chip.size.y + font.get_ascent(12) - font.get_descent(12)) * 0.5
			chip.draw_string(font, Vector2(6.0, cy), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, c.lightened(0.35))


## Polarity ring/pip colour for open FormationBoard nodes: Okabe-Ito sky-blue (#2B7BBA) / vermilion (#D55E00) in
## colourblind mode, or standard FormationBoard.POL colours otherwise.
func _formation_polarity_color(polarity: String) -> Color:
	if _colourblind:
		if polarity == "+":
			return CB_BUFF
		if polarity == "-":
			return CB_DEBUFF
	return FormationBoard.POL.get(polarity, FormationBoard.GOLD)


## Overlays Okabe-Ito sky-blue (#2B7BBA) and vermilion (#D55E00) rings and +/− pips over open FormationBoard nodes
## when red-green colourblind mode is active (drawn on a child Control so it renders strictly after FormationBoard._draw).
func _draw_formation_cb_overlay(board: FormationBoard, overlay: Control) -> void:
	if not _colourblind or board.thumb or board.view.is_empty():
		return
	var font: Font = board.get_theme_default_font()
	var a: float = board.dim
	for nd in Array(board.view.get("nodes", [])):
		if not bool(nd.get("open", false)):
			continue
		var pol_key: String = str(nd.get("polarity", ""))
		if pol_key != "+" and pol_key != "-":
			continue
		var nr: Rect2 = board.node_rect(int(nd.get("n", 0)))
		if nr.size.x <= 0.0:
			continue
		var c: Vector2 = nr.get_center()
		var r: float = nr.size.x * 0.5
		# Opaque lerp against BOARD prevents any underlying green/red ring or pip pixels from bleeding through.
		var col: Color = FormationBoard.BOARD.lerp(_formation_polarity_color(pol_key), a)
		overlay.draw_arc(c, r, 0.0, TAU, 40, col, 3.2 if r < 24.0 else 3.6, true)
		var pip_r: float = clampf(r * 0.34, 6.5, 8.5) + 0.5
		var pip_fs: int = 12 if r < 23.0 else 14
		var bp: Vector2 = c + Vector2(r * 0.74, -r * 0.74)
		overlay.draw_circle(bp, pip_r, col)
		if font != null:
			var mark: String = "+" if pol_key == "+" else "−"
			var ms: Vector2 = font.get_string_size(mark, HORIZONTAL_ALIGNMENT_LEFT, -1, pip_fs)
			var my: float = bp.y + (font.get_ascent(pip_fs) - font.get_descent(pip_fs)) * 0.5
			overlay.draw_string(font, Vector2(bp.x - ms.x * 0.5, my), mark, HORIZONTAL_ALIGNMENT_LEFT, -1, pip_fs, Color(1, 0.98, 0.92, a))


## Applies or clears red-green colourblind-safe Okabe-Ito accents across bars, formation nodes, buff/debuff bands, chips and headers.
func _apply_colourblind_styles() -> void:
	var bc: Dictionary = _cfg.get("bar_colors", {})
	_foe_realm.add_theme_color_override("font_color", _side_colour("B"))
	for side in ["A", "B"]:
		if not _cols.has(side):
			continue
		var col: Dictionary = _cols[side]
		if not col.has("hp"):
			continue
		var hp_bar: FightStatBar = col.hp
		hp_bar.fill = CB_DEBUFF if _colourblind else Color.from_string(str(bc.get("health", "#C04040")), Color("#C04040"))
		hp_bar.queue_redraw()
		if col.get("ward") != null:
			var ward_bar: FightStatBar = col.ward
			ward_bar.fill = CB_WARD if _colourblind else Color.from_string(str(bc.get("ward", "#7AB8D8")), Color("#7AB8D8"))
			ward_bar.queue_redraw()
		if col.has("qi"):
			var qi_bar: FightStatBar = col.qi
			qi_bar.fill = CB_QI if _colourblind else Color.from_string(str(bc.get("qi", "#1F5498")), CB_QI)
			qi_bar.queue_redraw()
		if col.has("name_lbl"):
			(col.name_lbl as Label).add_theme_color_override("font_color", _side_colour(side))
		if col.has("buffs_rim"):
			var bsb: StyleBoxFlat = (col.buffs_rim as PanelContainer).get_theme_stylebox(&"panel") as StyleBoxFlat
			if bsb != null:
				bsb.border_color = CB_BUFF if _colourblind else Color(0.37, 0.26, 0.09, 0.6)
				bsb.set_border_width_all(2 if _colourblind else 1)
			var blbl: Label = col.buffs_title
			blbl.text = tr("BUFFS ↑") if _colourblind else tr("BUFFS")
			if _colourblind:
				blbl.add_theme_color_override("font_color", CB_BUFF.darkened(0.25))
			else:
				blbl.remove_theme_color_override("font_color")
		if col.has("debuffs_rim"):
			var dsb_rim: StyleBoxFlat = (col.debuffs_rim as PanelContainer).get_theme_stylebox(&"panel") as StyleBoxFlat
			if dsb_rim != null:
				dsb_rim.border_color = CB_DEBUFF if _colourblind else Color(0.37, 0.26, 0.09, 0.6)
				dsb_rim.set_border_width_all(2 if _colourblind else 1)
			var dlbl: Label = col.debuffs_title
			dlbl.text = tr("DEBUFFS ↓") if _colourblind else tr("DEBUFFS")
			if _colourblind:
				dlbl.add_theme_color_override("font_color", CB_DEBUFF.darkened(0.25))
			else:
				dlbl.remove_theme_color_override("font_color")
		if col.has("down_pill"):
			var dsb: StyleBoxFlat = (col.down_pill as PanelContainer).get_theme_stylebox(&"panel") as StyleBoxFlat
			if dsb != null:
				dsb.bg_color = CB_DEBUFF.darkened(0.15) if _colourblind else Color("#84191B")
		if col.get("board") != null:
			(col.board as Control).queue_redraw()
		if col.get("board_cb_overlay") != null:
			(col.board_cb_overlay as Control).queue_redraw()
		for row_key in ["buffs", "debuffs", "status"]:
			if col.has(row_key):
				for c in (col[row_key] as Control).get_children():
					(c as Control).queue_redraw()
	_overlay.queue_redraw()


## A side's colour on wood (names, the header), from fight_screen "side_colors".
func _side_colour(side: String) -> Color:
	if _colourblind:
		return CB_SIDE_A_WOOD if side == "A" else CB_SIDE_B_WOOD
	return Color.from_string(str(_cfg.get("side_colors", {}).get(side, "#DDDDDD")), Color(0.87, 0.87, 0.87))


## A side's colour on parchment (log lines), from fight_screen "side_colors_paper" (art bible Section 4).
func _side_paper(side: String) -> Color:
	if _colourblind:
		return CB_SIDE_A_PAPER if side == "A" else CB_SIDE_B_PAPER
	return Color.from_string(str(_cfg.get("side_colors_paper", {}).get(side, "#2B2118")), Color("#2B2118"))


## An engine id as an icon file name (ids use dashes, icon files underscores).
static func _file_id(id: String) -> String:
	return id.replace("-", "_").to_lower()


## A damage label's shown name: a damage type's name (art bible 7.5), else the element or status id made readable.
func _type_name(label: String) -> String:
	var names: Dictionary = {"phys": tr("Physical"), "fire": tr("Fire"), "cold": tr("Cold"), "lightning": tr("Lightning"),
		"force": tr("Force"), "chaos": tr("Chaos"), "soul": tr("Soul")}
	return str(names.get(label, _pretty(label)))


## An art's shown name: its library name, else the id made readable; a basic attack's, companion's or trigger's name.
func _art_name(side: String, id: String) -> String:
	if id == "basic":
		return tr("basic attack")
	if id == "companion":
		return tr("companion")
	if id.to_lower() == "trigger":
		return tr("a triggered effect")
	var info: Dictionary = _fight.a if side == "A" else _fight.b
	for art in info.get("arts", []):
		if str(art.id) == id and str(art.get("name", "")) != "":
			return str(art.name)
	for raw_c in Array(info.get("companions", [])):
		if raw_c is Dictionary:
			var cd: Dictionary = raw_c as Dictionary
			if str(cd.get("id", cd.get("comp_id", ""))) == id and str(cd.get("name", "")) != "":
				return str(cd.name)
	return _pretty(id)


static func _pretty(id: String) -> String:
	return FightLog.humanize_id(id)


func _button(parent: Control, text: String, tip: String, fn: Callable) -> Button:
	var b := Button.new()
	b.text = text
	TooltipLayer.set_tip(b, tip)
	b.pressed.connect(fn)
	parent.add_child(b)
	return b
