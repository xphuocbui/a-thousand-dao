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
## Keys: Space play / pause, . and , next and previous event, 1 / 2 / 3 speed, S skip to the end, L toggle log mode,
## Esc closes once the fight has ended. What is still missing, and why, is listed in production/plans/ui-greybox-build.md.

## Esc mid-fight: the map screen opens the settings-only game menu (design/ux/game-menu.md).
## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
var loc: Loc = null

func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()

func _tr(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	var l: Loc = _loc()
	return l.t(key, params, ctx) if l != null else key

func _t_dyn(raw: String) -> String:
	return HudReadouts.t_dyn(raw, _loc())

signal settings_requested
## The player closed the screen after the fight.
signal closed
## The player toggled between the combat formation diagram and classic combat art boxes.
signal formation_diagram_toggled(shown: bool)
## Player changed an Offense/Defense Fight Preparation talisman or Phù Bảo Safety Latch (`action`, `params`).
signal fight_prep_changed(action: String, params: Variant)
## Player confirmed Fight Preparation and wants to enter the fight.
signal fight_prep_confirmed

const SPEEDS := [1.0, 2.0, 4.0]
const ICONS := "res://assets/icons/"
const BLIND_BADGE_TEXT := "Blind · Prep OFF"
const BLOOD_ESSENCE_COLOR := Color("#E88A78")
const PB_WINDUP_FILL := Color("#C9A25A")
const NON_FIRE_REASON_LABELS := {
	"safety_latch_safe": "Safety Latch SAFE",
	"blind_auto_arm_off": "Blind Auto-Arm OFF",
	"readiness_timer": "Readiness timer not elapsed",
	"guard_false": "Guard not met",
	"curse_blocked": "Blocked by Curse (Silence / Charmed / Sleep)",
	"no_qi_or_hp": "Insufficient Spiritual Power / Health for Blood-Essence",
	"pb_interrupted": "Interrupted during windup",
	"out_of_stock": "Stock exhausted",
}
const CALLOUT_BG := Color("#1A0F0A")
const CALLOUT_BLOCKED_TEXT := Color("#E8D9B5")
const CALLOUT_BLOCKED_BORDER := Color("#8A6D3B")
const CALLOUT_HIT_BORDER := Color("#E88A78")
const CB_BUFF := Color("#2B7BBA")
const CB_DEBUFF := Color("#D55E00")
const CB_OVERLOAD_PAPER := Color("#8F3500")
const CB_WARD := Color("#56B4E9")
const CB_QI := Color("#1F5498")
const CB_SIDE_A_WOOD := Color("#56B4E9")
const CB_SIDE_B_WOOD := Color("#F09248")
const CB_SIDE_A_PAPER := Color("#1B5A8C")
const CB_SIDE_B_PAPER := Color("#B34700")
const QI_TEXT := Color("#F8F4EC")
const TRAY_PAPER_BG := Color("#ECE5D3")
const TRAY_HAIRLINE := Color(0.45, 0.35, 0.22, 0.42)
const LOG_INSET_BG := Color("#EFE9D8")
const LOG_MUTED_INK := Color("#5A4E40")
const LOG_EMPTY_INK := Color("#685A48")
const LOG_ACCENT_A := Color("#284177")
const LOG_ACCENT_B := Color("#8C3318")
const FLOAT_OUTLINE := Color("#140D08")
const FLOAT_SHADOW := Color("#0B0604")
const FLOAT_HEAL_COLOR := Color("#5BD66B")
const ART_FILTER_BANNER_BG := Color("#E6DCC2")
const ART_FILTER_BANNER_BORDER := Color("#6E4B2A")
const BREAKDOWN_HEADER_BG := Color("#1E140D")
const BREAKDOWN_BRASS := Color("#C9A25A")
const BREAKDOWN_TITLE := Color("#E8D2A0")
const BREAKDOWN_SUBTITLE := Color("#D4C4A8")
const BREAKDOWN_BODY_BG := Color("#EFE9D8")
const BREAKDOWN_INK := Color("#1E1812")
const BREAKDOWN_MUTED := Color("#5A4E3E")
const BREAKDOWN_DIVIDER := Color(0.541, 0.451, 0.333, 0.40)   # #8A7355 @ 40%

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
var _art_filter: Dictionary = {}
var _expanded: Dictionary = {}
## Shown line id -> the entry it stands for (expand and detail on activation).
var _line_entries: Dictionary = {}
var _icon_cache: Dictionary = {}
var _effect_icon_cache: Dictionary = {}
var _engine_rules: Dictionary = {}
var _effect_icon_patterns: Array[String] = [
	"res://assets/icons/status/effect_%s.png",
	"res://assets/icons/effects/%s.png",
]
var _a11y_live_region := Label.new()

var _situation := Label.new()
var _blind_badge := PanelContainer.new()
var _blind_badge_lbl := Label.new()
var _trib_badge := PanelContainer.new()
var _trib_badge_lbl := Label.new()
var _inspect_badge := PanelContainer.new()
var _inspect_badge_lbl := Label.new()
var _inspect_mode: bool = false
var _clock := Label.new()
var _pulse := Label.new()
var _playback_pill := PanelContainer.new()
var _playback_state := Label.new()
var _diagram_toggle := Button.new()
var _foe_realm := Label.new()
var _cols := {}
var _art_filter_banner := PanelContainer.new()
var _art_filter_label := Label.new()
var _art_filter_clear_btn := Button.new()
var _log := FightLogView.new()
var _talismans_used_btn := Button.new()
var _talismans_used_panel := PanelContainer.new()
var _talismans_used_box := VBoxContainer.new()
var _talismans_used_open: bool = true
var _prep_overlay := PanelContainer.new()
var _prep_ctx: Dictionary = {}
var _prep_open: bool = false
var _prep_offense_on: String = ""
var _prep_defense_on: String = ""
var _prep_pb_armed: bool = false
var _prep_odds_busy: bool = false
var _prep_choices_state: Dictionary = {}
var _filter_buttons: Dictionary = {}
var _overlay := Control.new()
var _float_overlay := Control.new()
var _breakdown_panel := PanelContainer.new()
var _breakdown_open: bool = false
var _breakdown_row: Dictionary = {}
var _board := TextureRect.new()
var _log_title: Label = null
var _log_show_lbl: Label = null
var _prev_btn: Button = null
var _next_btn: Button = null
var _skip_btn: Button = null
var _play := Button.new()
var _speed_buttons: Array[Button] = []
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
	_a11y_live_region.name = "FightLiveRegion"
	_a11y_live_region.visible = true
	_a11y_live_region.modulate.a = 0.0
	_a11y_live_region.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_a11y_live_region.focus_mode = Control.FOCUS_NONE
	_a11y_live_region.custom_minimum_size = Vector2(1.0, 1.0)
	_a11y_live_region.size = Vector2(1.0, 1.0)
	_a11y_live_region.position = Vector2(-10000.0, -10000.0)
	_a11y_live_region.accessibility_live = AccessibilityServer.LIVE_POLITE
	add_child(_a11y_live_region)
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
	# Compact <= 24-char Blind encounter header badge ("Blind · Prep OFF"; full notice in Combat Log).
	var bb_sb := StyleBoxFlat.new()
	bb_sb.bg_color = Color("#2C1810")
	bb_sb.border_color = Color("#B08D57")
	bb_sb.set_border_width_all(1)
	bb_sb.set_corner_radius_all(4)
	bb_sb.content_margin_left = 8
	bb_sb.content_margin_right = 8
	bb_sb.content_margin_top = 2
	bb_sb.content_margin_bottom = 2
	_blind_badge.name = "BlindBadge"
	_blind_badge.add_theme_stylebox_override(&"panel", bb_sb)
	_blind_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_blind_badge.visible = false
	_blind_badge_lbl.name = "BlindBadgeLabel"
	_blind_badge_lbl.text = _blind_badge_text()
	_blind_badge_lbl.add_theme_font_size_override("font_size", 12)
	_blind_badge_lbl.add_theme_color_override("font_color", Color("#F4E5C0"))
	_blind_badge.add_child(_blind_badge_lbl)
	TooltipLayer.set_tip(_blind_badge, {
		"title": _tr("ui.fight.blind_encounter_prep_off"),
		"summary": _tr("ui.fight.fight_preparation_talismans_are_skipped_in_b"),
	})
	head.add_child(_blind_badge)
	# Heavenly Tribulation wave & live Phù Bảo charge header badge.
	var tb_sb := bb_sb.duplicate() as StyleBoxFlat
	tb_sb.bg_color = Color("#1F1815")
	tb_sb.border_color = Color("#D8CFC0")
	_trib_badge.name = "TribulationWaveBadge"
	_trib_badge.add_theme_stylebox_override(&"panel", tb_sb)
	_trib_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_trib_badge.visible = false
	_trib_badge_lbl.name = "TribulationWaveLabel"
	_trib_badge_lbl.add_theme_font_size_override("font_size", 12)
	_trib_badge_lbl.add_theme_color_override("font_color", Color("#F4F1E8"))
	_trib_badge.add_child(_trib_badge_lbl)
	head.add_child(_trib_badge)
	# Gamepad R3 Inspect mode indicator.
	var ib_sb := bb_sb.duplicate() as StyleBoxFlat
	ib_sb.bg_color = Color("#1D2A38")
	ib_sb.border_color = Color("#E8D9B5")
	_inspect_badge.name = "InspectModeBadge"
	_inspect_badge.add_theme_stylebox_override(&"panel", ib_sb)
	_inspect_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_inspect_badge.visible = false
	_inspect_badge_lbl.name = "InspectModeLabel"
	_inspect_badge_lbl.text = _tr("ui.fight.inspect_r3")
	_inspect_badge_lbl.add_theme_font_size_override("font_size", 12)
	_inspect_badge_lbl.add_theme_color_override("font_color", Color("#F4F1E8"))
	_inspect_badge.add_child(_inspect_badge_lbl)
	head.add_child(_inspect_badge)
	for l in [_clock, _pulse]:
		l.theme_type_variation = &"WoodLabel"
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(l)
	TooltipLayer.set_tip(_clock, _tr("ui.fight.the_fight_clock_seconds_since_the_fight_bega"))
	TooltipLayer.set_tip(_pulse, _tr("ui.fight.pulses_so_far_once_a_second_each_side_regene"))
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
	TooltipLayer.set_tip(_diagram_toggle, _tr("ui.fight.toggle_between_the_combat_formation_diagram"))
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
	_foe_realm.visible = false
	_foe_realm.text = ""
	head.add_child(_foe_realm)
	var mid := HBoxContainer.new()
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 12)
	root.add_child(mid)
	_cols["A"] = _column_shell(mid)
	var log_window := PanelContainer.new()   # the log is a parchment window (art bible 7.10)
	log_window.theme_type_variation = &"WindowPanel"
	log_window.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_window.size_flags_stretch_ratio = 0.95
	mid.add_child(log_window)
	var centre := VBoxContainer.new()
	centre.add_theme_constant_override("separation", 6)
	log_window.add_child(centre)
	var title_row := HBoxContainer.new()   # "FIGHT LOG" with the Summary / Full mode beside it (fight-screen.md)
	centre.add_child(title_row)
	var lt := Label.new()
	lt.text = _tr("ui.fight.fight_log").to_upper()
	lt.theme_type_variation = &"HeadingLabel"
	lt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(lt)
	_log_title = lt
	_build_log_filters(centre, title_row)
	# Compact removable banner shown above FightLogView when an art node/slot filters the log.
	_art_filter_banner.name = "LogArtFilterBanner"
	_art_filter_banner.visible = false
	var afb_sb := StyleBoxFlat.new()
	afb_sb.bg_color = ART_FILTER_BANNER_BG
	afb_sb.border_color = ART_FILTER_BANNER_BORDER
	afb_sb.set_border_width_all(1)
	afb_sb.set_corner_radius_all(3)
	afb_sb.content_margin_left = 8
	afb_sb.content_margin_right = 6
	afb_sb.content_margin_top = 4
	afb_sb.content_margin_bottom = 4
	_art_filter_banner.add_theme_stylebox_override(&"panel", afb_sb)
	var afb_row := HBoxContainer.new()
	afb_row.add_theme_constant_override("separation", 8)
	_art_filter_banner.add_child(afb_row)
	_art_filter_label.name = "LogArtFilterLabel"
	_art_filter_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_art_filter_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_art_filter_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_art_filter_label.add_theme_font_size_override("font_size", 13)
	_art_filter_label.add_theme_color_override("font_color", BREAKDOWN_INK)
	afb_row.add_child(_art_filter_label)
	_art_filter_clear_btn.name = "LogArtFilterClearBtn"
	_art_filter_clear_btn.text = _tr("ui.fight.show_all")
	_art_filter_clear_btn.custom_minimum_size = Vector2(76, 32)
	_art_filter_clear_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_art_filter_clear_btn.add_theme_font_size_override("font_size", 13)
	var clr_sb := StyleBoxFlat.new()
	clr_sb.bg_color = Color("#4A3828")
	clr_sb.border_color = Color("#B08D57")
	clr_sb.set_border_width_all(1)
	clr_sb.set_corner_radius_all(3)
	clr_sb.content_margin_left = 10
	clr_sb.content_margin_right = 10
	clr_sb.content_margin_top = 4
	clr_sb.content_margin_bottom = 4
	var clr_hover := clr_sb.duplicate() as StyleBoxFlat
	clr_hover.bg_color = clr_sb.bg_color.lightened(0.10)
	clr_hover.border_color = Color("#E6C882")
	var clr_press := clr_sb.duplicate() as StyleBoxFlat
	clr_press.bg_color = Color("#342419")
	_art_filter_clear_btn.add_theme_stylebox_override(&"normal", clr_sb)
	_art_filter_clear_btn.add_theme_stylebox_override(&"hover", clr_hover)
	_art_filter_clear_btn.add_theme_stylebox_override(&"pressed", clr_press)
	for ck in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"]:
		_art_filter_clear_btn.add_theme_color_override(ck, Color("#F4EEDB"))
	TooltipLayer.set_tip(_art_filter_clear_btn, _tr("ui.fight.clear_the_art_filter_and_show_all_fight_log"))
	_art_filter_clear_btn.pressed.connect(clear_art_filter)
	afb_row.add_child(_art_filter_clear_btn)
	centre.add_child(_art_filter_banner)
	var log_inset := PanelContainer.new()
	log_inset.name = "LogParchmentInset"
	log_inset.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var lisb := StyleBoxFlat.new()
	lisb.bg_color = LOG_INSET_BG
	lisb.border_color = TRAY_HAIRLINE
	lisb.set_border_width_all(1)
	lisb.set_corner_radius_all(3)
	lisb.content_margin_left = 6
	lisb.content_margin_right = 6
	lisb.content_margin_top = 5
	lisb.content_margin_bottom = 5
	log_inset.add_theme_stylebox_override(&"panel", lisb)
	centre.add_child(log_inset)
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.line_activated.connect(_on_line_activated)
	log_inset.add_child(_log)
	# Post-Fight "Talismans Used" collapsible summary panel (visible once fight ends when talisman data exists).
	_talismans_used_btn.name = "TalismansUsedBtn"
	_talismans_used_btn.text = _tr("ui.fight.talismans_used")
	_talismans_used_btn.visible = false
	_talismans_used_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_talismans_used_btn.add_theme_font_size_override("font_size", 13)
	TooltipLayer.set_tip(_talismans_used_btn, {
		"title": _tr("ui.fight.talismans_used_2"),
		"summary": _tr("ui.fight.shows_fired_combat_talismans_preserved_units"),
	})
	_talismans_used_btn.pressed.connect(func():
		_talismans_used_open = not _talismans_used_open
		_render_talismans_used())
	centre.add_child(_talismans_used_btn)
	_talismans_used_panel.name = "TalismansUsedPanel"
	_talismans_used_panel.visible = false
	var tu_sb := StyleBoxFlat.new()
	tu_sb.bg_color = Color("#1A130E")
	tu_sb.border_color = Color("#B08D57")
	tu_sb.set_border_width_all(1)
	tu_sb.set_corner_radius_all(4)
	tu_sb.content_margin_left = 8
	tu_sb.content_margin_right = 8
	tu_sb.content_margin_top = 6
	tu_sb.content_margin_bottom = 6
	_talismans_used_panel.add_theme_stylebox_override(&"panel", tu_sb)
	_talismans_used_box.name = "TalismansUsedList"
	_talismans_used_box.add_theme_constant_override("separation", 3)
	_talismans_used_panel.add_child(_talismans_used_box)
	centre.add_child(_talismans_used_panel)
	_cols["B"] = _column_shell(mid)
	var bar: HBoxContainer = _strip_row(root)   # the playback controls on the same carved strip
	bar.add_theme_constant_override("separation", 8)
	_prev_btn = _button(bar, "◀◀", _tr("ui.fight.previous_event"), func(): _step(-1))
	_play.text = _tr("ui.fight.play")
	TooltipLayer.set_tip(_play, _tr("ui.fight.play_pause_space"))
	_play.pressed.connect(_toggle)
	bar.add_child(_play)
	_next_btn = _button(bar, "▶▶", _tr("ui.fight.next_event"), func(): _step(1))
	var speed_group := ButtonGroup.new()
	var spd_on := StyleBoxFlat.new()
	spd_on.bg_color = Color("#6E4B18")
	spd_on.border_color = Color("#F2DC9B")
	spd_on.set_border_width_all(2)
	spd_on.set_corner_radius_all(3)
	spd_on.content_margin_left = 10
	spd_on.content_margin_right = 10
	spd_on.content_margin_top = 4
	spd_on.content_margin_bottom = 4
	var spd_on_hover := spd_on.duplicate() as StyleBoxFlat
	spd_on_hover.bg_color = spd_on.bg_color.lightened(0.08)
	for i in SPEEDS.size():
		var sp: float = SPEEDS[i]
		var sp_btn := Button.new()
		sp_btn.name = "SpeedBtn_%dx" % int(sp)
		sp_btn.text = "%d×" % int(sp)
		sp_btn.toggle_mode = true
		sp_btn.button_group = speed_group
		sp_btn.button_pressed = is_equal_approx(_speed, sp)
		sp_btn.add_theme_stylebox_override(&"pressed", spd_on)
		sp_btn.add_theme_stylebox_override(&"hover_pressed", spd_on_hover)
		sp_btn.add_theme_color_override(&"font_pressed_color", Color("#FFF6E0"))
		sp_btn.add_theme_color_override(&"font_hover_pressed_color", Color("#FFF6E0"))
		TooltipLayer.set_tip(sp_btn, _tr("ui.fight.speed", {"p0": (i + 1)}))
		sp_btn.pressed.connect(func(): _set_speed(sp))
		bar.add_child(sp_btn)
		_speed_buttons.append(sp_btn)
	_skip_btn = _button(bar, _tr("ui.fight.skip_to_result"), _tr("ui.fight.skip_to_the_end_s"), _skip)
	_scrub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scrub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_scrub.step = 1.0
	_scrub.value_changed.connect(func(val: float): if not _syncing: _seek(val))
	TooltipLayer.set_tip(_scrub, _tr("ui.fight.the_timeline_drag_to_any_moment_of_the_fight"))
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
	_back.text = _tr("ui.fight.back_to_the_map_esc")
	_back.visible = false
	_back.pressed.connect(close_screen)
	bar.add_child(_back)
	# CalloutLane plates (Blocked, Blood-Essence) and feed link lines, drawn above the columns
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	_overlay.resized.connect(_overlay.queue_redraw)
	add_child(_overlay)
	# Smooth rising floating damage & heal pop-up numbers drawn above bars and columns
	_float_overlay.name = "FloatNumOverlay"
	_float_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_float_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_float_overlay.z_index = 5
	_float_overlay.clip_contents = false
	_float_overlay.draw.connect(_draw_float_overlay)
	_float_overlay.resized.connect(_float_overlay.queue_redraw)
	add_child(_float_overlay)
	# Styled Hit Breakdown panel (Carved Rosewood & Brass header + Xuan Parchment 2-column step breakdown)
	_breakdown_panel.name = "HitBreakdownPanel"
	_breakdown_panel.visible = false
	_breakdown_panel.z_index = 20
	_breakdown_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_breakdown_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_breakdown_panel.grow_vertical = Control.GROW_DIRECTION_END
	_breakdown_panel.offset_top = 215
	_breakdown_panel.custom_minimum_size = Vector2(420, 0)
	_breakdown_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var bdsb := StyleBoxFlat.new()
	bdsb.bg_color = BREAKDOWN_HEADER_BG
	bdsb.border_color = BREAKDOWN_BRASS
	bdsb.set_border_width_all(2)
	bdsb.set_corner_radius_all(4)
	bdsb.set_content_margin_all(0)
	bdsb.shadow_color = Color(0.04, 0.02, 0.01, 0.55)
	bdsb.shadow_size = 10
	bdsb.shadow_offset = Vector2(0, 4)
	_breakdown_panel.add_theme_stylebox_override(&"panel", bdsb)
	add_child(_breakdown_panel)
	# Fight Preparation overlay (Foreseen / Ambush / Heavenly Tribulation; skipped in Blind encounters).
	_prep_overlay.name = "FightPrepOverlay"
	_prep_overlay.visible = false
	_prep_overlay.set_anchors_preset(Control.PRESET_CENTER)
	_prep_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color("#1C130E", 0.98)
	psb.border_color = Color("#C9A25A")
	psb.set_border_width_all(2)
	psb.set_corner_radius_all(6)
	psb.content_margin_left = 18
	psb.content_margin_right = 18
	psb.content_margin_top = 14
	psb.content_margin_bottom = 14
	_prep_overlay.add_theme_stylebox_override(&"panel", psb)
	add_child(_prep_overlay)
	resized.connect(_on_resized)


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
	var er_v: Variant = cfg.get("engine_rules", null)
	if er_v is Dictionary and not (er_v as Dictionary).is_empty():
		_engine_rules = (er_v as Dictionary).duplicate(true)
	_log.configure(cfg.get("log", {}))
	_log_opts = FightLog.default_options(cfg.get("log", {}))
	for side in ["A", "B"]:
		if _cols.has(side) and _cols[side].has("hp") and _cols[side].hp is FightStatBar:
			var hp_b: FightStatBar = _cols[side].hp as FightStatBar
			hp_b.lag_hold_sec = float(_cfg.get("hp_lag_hold_ms", 150)) / 1000.0
			hp_b.lag_drain_sec = float(_cfg.get("hp_lag_drain_ms", 600)) / 1000.0


## Refreshes all FightScreen chrome, filter chips, columns, log, and prep overlay on [signal Loc.locale_changed].
func refresh_locale() -> void:
	_blind_badge_lbl.text = _blind_badge_text()
	TooltipLayer.set_tip(_blind_badge, {
		"title": _tr("ui.fight.blind_encounter_prep_off"),
		"summary": _tr("ui.fight.fight_preparation_talismans_are_skipped_in_b"),
	})
	_inspect_badge_lbl.text = _tr("ui.fight.inspect_r3")
	TooltipLayer.set_tip(_clock, _tr("ui.fight.the_fight_clock_seconds_since_the_fight_bega"))
	TooltipLayer.set_tip(_pulse, _tr("ui.fight.pulses_so_far_once_a_second_each_side_regene"))
	TooltipLayer.set_tip(_diagram_toggle, _tr("ui.fight.toggle_between_the_combat_formation_diagram"))
	_sync_diagram_toggle_ui()
	if _log_title != null and is_instance_valid(_log_title):
		_log_title.text = _tr("ui.fight.fight_log").to_upper()
	if _log_show_lbl != null and is_instance_valid(_log_show_lbl):
		_log_show_lbl.text = _tr("ui.fight.show")
	_art_filter_clear_btn.text = _tr("ui.fight.show_all")
	TooltipLayer.set_tip(_art_filter_clear_btn, _tr("ui.fight.clear_the_art_filter_and_show_all_fight_log"))
	_talismans_used_btn.text = _tr("ui.fight.talismans_used")
	TooltipLayer.set_tip(_talismans_used_btn, {
		"title": _tr("ui.fight.talismans_used_2"),
		"summary": _tr("ui.fight.shows_fired_combat_talismans_preserved_units"),
	})
	if _prev_btn != null and is_instance_valid(_prev_btn):
		TooltipLayer.set_tip(_prev_btn, _tr("ui.fight.previous_event"))
	if _next_btn != null and is_instance_valid(_next_btn):
		TooltipLayer.set_tip(_next_btn, _tr("ui.fight.next_event"))
	if _skip_btn != null and is_instance_valid(_skip_btn):
		_skip_btn.text = _tr("ui.fight.skip_to_result")
		TooltipLayer.set_tip(_skip_btn, _tr("ui.fight.skip_to_the_end_s"))
	_play.text = _tr("ui.fight.pause") if _playing else _tr("ui.fight.play")
	TooltipLayer.set_tip(_play, _tr("ui.fight.play_pause_space"))
	for i in _speed_buttons.size():
		if is_instance_valid(_speed_buttons[i]):
			TooltipLayer.set_tip(_speed_buttons[i], _tr("ui.fight.speed", {"p0": (i + 1)}))
	TooltipLayer.set_tip(_scrub, _tr("ui.fight.the_timeline_drag_to_any_moment_of_the_fight"))
	_back.text = _tr("ui.fight.back_to_the_map_esc")
	_refresh_filter_buttons_locale()
	if not _fight.is_empty() and _pb != null:
		for side in ["A", "B"]:
			_build_column(side, _fight.a if side == "A" else _fight.b)
		_log_key = ""
		_render()
		if _breakdown_open and not _breakdown_row.is_empty():
			open_hit_breakdown(_breakdown_row)
	if _prep_open and not _prep_ctx.is_empty():
		_rebuild_fight_prep_overlay()


func _refresh_filter_buttons_locale() -> void:
	var mode_specs := {
		"summary": [_tr("ui.fight.summary"), _tr("ui.fight.one_line_per_event_repeats_fold_click_a_line")],
		"full": [_tr("ui.fight.full"), _tr("ui.fight.one_line_per_pulse_arts_damage_by_type_healt")],
		"A": [_tr("ui.fight.you"), _tr("ui.fight.show_your_lines")],
		"B": [_tr("ui.fight.foe"), _tr("ui.fight.show_the_foe_s_lines")],
	}
	var names := {
		"damage": _tr("ui.fight.damage_2"), "arts": _tr("ui.fight.arts"), "companions": _tr("ui.fight.companions"),
		"stacks": _tr("ui.fight.stacks_2"), "status": _tr("ui.fight.status"), "feeds": _tr("ui.fight.feeds_2"),
		"qi": _tr("ui.fight.linh_luc_2"),
	}
	for k in mode_specs:
		var b: Button = _filter_buttons.get(k) as Button
		if b != null and is_instance_valid(b):
			b.text = str(mode_specs[k][0])
			TooltipLayer.set_tip(b, str(mode_specs[k][1]))
	for g in FightLog.FILTER_GROUPS:
		var b: Button = _filter_buttons.get(g) as Button
		if b != null and is_instance_valid(b):
			var label_g: String = str(names.get(g, g))
			b.text = label_g
			TooltipLayer.set_tip(b, _tr("ui.fight.show_or_hide_lines", {"kind": label_g.to_lower()}))


func _blind_badge_text() -> String:
	var cfg_txt: String = str(_cfg.get("talisman_tiles", {}).get("blind_badge_text", ""))
	if cfg_txt != "" and cfg_txt != BLIND_BADGE_TEXT:
		return cfg_txt
	return _tr("ui.fight.blind_prep_off")


func _focus_play_if_ready() -> void:
	if is_instance_valid(_play) and _play.is_visible_in_tree():
		_play.grab_focus()


## Shows [param fight] (a [method GameQuery.practice_fight] result) from the start, paused.
func open_fight(fight: Dictionary, situation: String) -> void:
	_fight = fight
	var er_v: Variant = fight.get("engine_rules", null)
	if er_v is Dictionary and not (er_v as Dictionary).is_empty():
		_engine_rules = (er_v as Dictionary).duplicate(true)
	_pb = FightPlayback.from_fight(fight)
	_scrub.max_value = float(_pb.end_ms)
	_situation.text = situation
	_foe_realm.visible = false
	_foe_realm.text = ""
	_blind_badge.visible = _is_blind_fight(situation)
	_blind_badge_lbl.text = _blind_badge_text()
	_update_tribulation_badge()
	_inspect_mode = false
	_inspect_badge.visible = false
	_prep_open = false
	_prep_overlay.visible = false
	_art_filter = {}
	_art_filter_banner.visible = false
	close_hit_breakdown()
	_talismans_used_open = true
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
	_snap_hp_lags()
	visible = true
	_focus_play_if_ready.call_deferred()


## True when the current fight is a Blind encounter (skips Fight Prep; shows compact <=24-char header badge + full log notice).
func _is_blind_fight(situation_override: String = "") -> bool:
	var sit: String = (situation_override if situation_override != "" else _situation.text).strip_edges().to_lower()
	return bool(_fight.get("blind", false)) or sit == "blind" or sit.contains("blind")


## Updates the Heavenly Tribulation wave & live Phù Bảo charges header badge when present.
func _update_tribulation_badge() -> void:
	var wave: int = int(_fight.get("tribulation_wave", _fight.get("wave", 0)))
	var wcnt: int = int(_fight.get("tribulation_wave_count", _fight.get("wave_count", 0)))
	if wave <= 0 and wcnt <= 0:
		_trib_badge.visible = false
		return
	var pb_a: Dictionary = _side_phu_bao(_fight.get("a", {}))
	var pb_txt: String = ""
	if not pb_a.is_empty():
		var cur_c: int = _live_pb_charges("A", pb_a)
		var max_c: int = maxi(1, int(pb_a.get("max_charges", 3)))
		pb_txt = " · PB %d/%d" % [cur_c, max_c]
	_trib_badge_lbl.text = _tr("ui.fight.wave", {"p0": maxi(1, wave), "p1": maxi(1, wcnt), "p2": pb_txt})
	_trib_badge.visible = true


## Opens the Fight Preparation modal overlay for Foreseen, Ambush, or Heavenly Tribulation encounters.
## Automatically skipped in Blind encounters (emits `fight_prep_confirmed` immediately).
## Explicitly allowed in-context during blocking events (not disabled by Look-only lock).
func open_fight_prep(prep_ctx: Dictionary) -> void:
	_prep_ctx = prep_ctx.duplicate(true)
	var sit: String = str(prep_ctx.get("situation", "foreseen")).strip_edges().to_lower()
	if sit == "blind":
		_prep_open = false
		_prep_overlay.visible = false
		fight_prep_confirmed.emit()
		return
	var fp: Dictionary = Dictionary(prep_ctx.get("fight_prep", {}))
	_prep_offense_on = str(Dictionary(fp.get("offense_prep", {})).get("template", ""))
	_prep_defense_on = str(Dictionary(fp.get("defense_prep", {})).get("template", ""))
	# Phù Bảo Safety Latch ALWAYS defaults to SAFE (false) unless explicitly armed for this encounter.
	_prep_pb_armed = bool(fp.get("phu_bao_armed", false))
	_prep_choices_state.clear()
	var dao_prep: Dictionary = Dictionary(prep_ctx.get("dao_prep_choices", prep_ctx.get("prep_choices", {})))
	var active_pc: Variant = dao_prep.get("active", null)
	if active_pc is Dictionary:
		_prep_choices_state = (active_pc as Dictionary).duplicate(true)
	for raw_ch in Array(dao_prep.get("choices", [])):
		if raw_ch is Dictionary:
			var chd: Dictionary = raw_ch as Dictionary
			var ch_id: String = str(chd.get("id", ""))
			if ch_id != "" and not _prep_choices_state.has(ch_id):
				var cur_v: Variant = chd.get("current_value", chd.get("default"))
				_prep_choices_state[ch_id] = cur_v.duplicate(true) if cur_v is Array else cur_v
	_rebuild_fight_prep_overlay()
	_prep_open = true
	_prep_overlay.visible = true
	visible = true


## Returns a deep copy of the active R8 Dao Preparation Choice values in the overlay.
func dao_prep_choices_state() -> Dictionary:
	return _prep_choices_state.duplicate(true)


## True when the R8 Dao Preparation Choices section is currently rendered inside the overlay.
func has_dao_prep_section() -> bool:
	return _prep_overlay.find_child("DaoPrepSection", true, false) != null


## Closes the Fight Preparation modal overlay.
func close_fight_prep() -> void:
	_prep_open = false
	_prep_odds_busy = false
	_prep_overlay.visible = false


## Updates the Fight Preparation odds/band preview block asynchronously (e.g. after an off-thread
## [method GameSession.preview_event_choice_job] recompute) without closing the overlay.
func set_fight_prep_odds(odds_preview: Dictionary, is_busy: bool = false) -> void:
	_prep_odds_busy = is_busy
	if not odds_preview.is_empty():
		_prep_ctx["odds_preview"] = odds_preview.duplicate(true)
	if _prep_open:
		_rebuild_fight_prep_overlay()


## True while the Fight Preparation overlay is visible.
func is_fight_prep_open() -> bool:
	return _prep_open


## Toggles Gamepad R3 Inspect mode (pauses playback, focuses the first interactive loadout slot, announces politely).
func toggle_inspect_mode() -> void:
	_inspect_mode = not _inspect_mode
	_inspect_badge.visible = _inspect_mode
	if _inspect_mode:
		_playing = false
		var slots_a: Array = Array(_cols.get("A", {}).get("slots", []))
		if not slots_a.is_empty() and slots_a[0] is Control:
			var slot0 := slots_a[0] as Control
			if is_instance_valid(slot0) and slot0.is_inside_tree() and slot0.is_visible_in_tree():
				slot0.grab_focus()
		if is_instance_valid(_a11y_live_region):
			_a11y_live_region.accessibility_live = AccessibilityServer.LIVE_POLITE
			_a11y_live_region.text = _tr("ui.fight.inspect_r3")
	_render()


## True while Gamepad R3 Inspect mode is active.
func is_inspect_mode() -> bool:
	return _inspect_mode


func _rebuild_fight_prep_overlay() -> void:
	for c in _prep_overlay.get_children():
		_prep_overlay.remove_child(c)
		c.queue_free()
	var col := VBoxContainer.new()
	col.name = "FightPrepBody"
	col.custom_minimum_size = Vector2(520, 0)
	col.add_theme_constant_override("separation", 10)
	_prep_overlay.add_child(col)
	var title := Label.new()
	title.name = "FightPrepTitle"
	title.text = _tr("ui.fight.fight_preparation", {"p0": str(_prep_ctx.get("situation", "Foreseen")).capitalize()})
	title.theme_type_variation = &"WoodHeading"
	title.add_theme_color_override("font_color", Color("#F4E5C0"))
	col.add_child(title)
	var sub := Label.new()
	sub.text = _tr("ui.fight.all_preparation_talismans_default_off_phu_ba")
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", Color("#D8CFC0"))
	col.add_child(sub)
	_build_fight_prep_odds_panel(col)
	var held_prep: Array = Array(_prep_ctx.get("held_prep", []))
	var has_shield: bool = bool(_prep_ctx.get("has_slotted_shield_ward", false))
	# Offense Prep (max 1)
	var off_h := Label.new()
	off_h.text = _tr("ui.fight.offense_preparation_max_1_default_off")
	off_h.add_theme_font_size_override("font_size", 11)
	off_h.add_theme_color_override("font_color", Color("#C9A25A"))
	col.add_child(off_h)
	var off_row := HFlowContainer.new()
	off_row.name = "OffensePrepRow"
	off_row.add_theme_constant_override("h_separation", 8)
	col.add_child(off_row)
	var off_count: int = 0
	for raw_p in held_prep:
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if str(p.get("category", "")) != "prep_offense":
			continue
		off_count += 1
		var tmpl: String = str(p.get("template", ""))
		var nm: String = str(p.get("name", tmpl))
		var tier: int = int(p.get("tier", 0))
		var qty: int = int(p.get("qty", 1))
		var btn := Button.new()
		btn.name = "OffensePrep_" + tmpl
		btn.toggle_mode = true
		btn.button_pressed = (_prep_offense_on == tmpl)
		btn.text = "%s (T%d · ×%d): %s" % [nm, tier, qty, _tr("ui.fight.on") if btn.button_pressed else _tr("ui.fight.off")]
		TooltipLayer.set_tip(btn, {"title": nm, "fact": _tr("ui.fight.offense_prep_t_owned", {"p0": tier, "p1": qty}), "summary": _tr("ui.fight.consumed_at_fight_start_if_on_defaults_off")})
		btn.toggled.connect(func(on: bool):
			_prep_offense_on = tmpl if on else ""
			fight_prep_changed.emit("set_fight_prep_talisman", {"kind": "offense_prep", "template_id": tmpl if on else "", "tier": tier, "on": on})
			_rebuild_fight_prep_overlay())
		off_row.add_child(btn)
	if off_count == 0:
		var none_o := Label.new()
		none_o.text = _tr("ui.fight.none_held")
		none_o.add_theme_color_override("font_color", Color("#D8CFC0", 0.65))
		off_row.add_child(none_o)
	# Defense Prep (max 1) — `huyen_thuan_phu` disabled when `not has_slotted_shield_ward`
	var def_h := Label.new()
	def_h.text = _tr("ui.fight.defense_preparation_max_1_default_off")
	def_h.add_theme_font_size_override("font_size", 11)
	def_h.add_theme_color_override("font_color", Color("#C9A25A"))
	col.add_child(def_h)
	var def_row := HFlowContainer.new()
	def_row.name = "DefensePrepRow"
	def_row.add_theme_constant_override("h_separation", 8)
	col.add_child(def_row)
	var def_count: int = 0
	for raw_p in held_prep:
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if str(p.get("category", "")) != "prep_defense":
			continue
		def_count += 1
		var tmpl: String = str(p.get("template", ""))
		var nm: String = str(p.get("name", tmpl))
		var tier: int = int(p.get("tier", 0))
		var qty: int = int(p.get("qty", 1))
		var needs_shield: bool = (tmpl == "huyen_thuan_phu" and not has_shield)
		var btn := Button.new()
		btn.name = "DefensePrep_" + tmpl
		btn.toggle_mode = true
		btn.disabled = needs_shield
		btn.button_pressed = (not needs_shield and _prep_defense_on == tmpl)
		btn.text = "%s (T%d · ×%d): %s" % [nm, tier, qty, _tr("ui.fight.unavailable") if needs_shield else (_tr("ui.fight.on") if btn.button_pressed else _tr("ui.fight.off"))]
		var dtip: Dictionary = {
			"title": nm,
			"fact": _tr("ui.fight.defense_prep_t_owned", {"p0": tier, "p1": qty}),
			"summary": _tr("ui.fight.requires_a_slotted_shield_ward_no_shield_war") if needs_shield else _tr("ui.fight.consumed_at_fight_start_if_on_defaults_off"),
		}
		TooltipLayer.set_tip(btn, dtip)
		btn.accessibility_name = "%s%s" % [btn.text, (", " + _tr("ui.fight.requires_a_slotted_shield_ward")) if needs_shield else ""]
		btn.toggled.connect(func(on: bool):
			_prep_defense_on = tmpl if on else ""
			fight_prep_changed.emit("set_fight_prep_talisman", {"kind": "defense_prep", "template_id": tmpl if on else "", "tier": tier, "on": on})
			_rebuild_fight_prep_overlay())
		def_row.add_child(btn)
		if needs_shield:
			var r_lbl := Label.new()
			r_lbl.name = "HuyenThuanReason"
			r_lbl.text = _tr("ui.fight.requires_a_slotted_shield_ward")
			r_lbl.add_theme_font_size_override("font_size", 11)
			r_lbl.add_theme_color_override("font_color", Color("#E88A78"))
			def_row.add_child(r_lbl)
	if def_count == 0:
		var none_d := Label.new()
		none_d.text = _tr("ui.fight.none_held")
		none_d.add_theme_color_override("font_color", Color("#D8CFC0", 0.65))
		def_row.add_child(none_d)
	# Phù Bảo Safety Latch (`SAFE` default <-> `ARMED`)
	var pb_h := Label.new()
	pb_h.text = _tr("ui.fight.phu_bao_safety_latch_default_safe")
	pb_h.add_theme_font_size_override("font_size", 11)
	pb_h.add_theme_color_override("font_color", Color("#C9A25A"))
	col.add_child(pb_h)
	var spb: Dictionary = Dictionary(_prep_ctx.get("slotted_phu_bao", {}))
	var pb_ok: bool = not spb.is_empty() and int(spb.get("charges", 0)) > 0
	var latch_row := HBoxContainer.new()
	latch_row.add_theme_constant_override("separation", 10)
	col.add_child(latch_row)
	var latch := Button.new()
	latch.name = "PhuBaoSafetyLatchBtn"
	latch.toggle_mode = true
	latch.disabled = not pb_ok
	latch.button_pressed = pb_ok and _prep_pb_armed
	latch.text = (_tr("ui.fight.armed") if latch.button_pressed else _tr("ui.fight.safe")) if pb_ok else _tr("ui.fight.safe_no_phu_bao")
	var latch_icon_p: String = "res://assets/icons/ui/status_combat.png" if (pb_ok and latch.button_pressed) else "res://assets/icons/ui/status_shield.png"
	if ResourceLoader.exists(latch_icon_p):
		latch.icon = load(latch_icon_p) as Texture2D
		latch.expand_icon = true
	latch.add_theme_font_size_override("font_size", 14)
	latch.add_theme_color_override("font_color", Color("#F4E5C0") if latch.button_pressed else Color("#D8CFC0"))
	var lsb := StyleBoxFlat.new()
	lsb.bg_color = Color("#5C1E1A") if latch.button_pressed else Color("#1D2227")
	lsb.border_color = Color("#E88A78") if latch.button_pressed else Color("#9E9689")
	lsb.set_border_width_all(2)
	lsb.set_corner_radius_all(4)
	lsb.content_margin_left = 12
	lsb.content_margin_right = 12
	lsb.content_margin_top = 6
	lsb.content_margin_bottom = 6
	for st in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		latch.add_theme_stylebox_override(st, lsb)
	var pb_gap: int = maxi(0, int(spb.get("tier", 0)) - int(_prep_ctx.get("realm_index", 0))) if pb_ok else 0
	var pb_risk: String = _tr("ui.fight.gap_pb_windup_channel_spiritual_power_qi_cos", {"p0": pb_gap}) if pb_gap >= 1 else _tr("ui.fight.safe_prevents_spending_a_phu_bao_charge_in_t")
	TooltipLayer.set_tip(latch, {
		"title": "%s (%d/%d)" % [str(spb.get("name", "Phù Bảo")), int(spb.get("charges", 0)), maxi(1, int(spb.get("max_charges", 3)))] if pb_ok else _tr("ui.fight.phu_bao_safety_latch"),
		"fact": _tr("ui.fight.state", {"p0": (_tr("ui.fight.armed") if latch.button_pressed else _tr("ui.fight.safe"))}),
		"summary": pb_risk,
	})
	latch.toggled.connect(func(on: bool):
		_prep_pb_armed = on
		fight_prep_changed.emit("set_phu_bao_safety_latch", on)
		_rebuild_fight_prep_overlay())
	latch_row.add_child(latch)
	var pb_desc := Label.new()
	pb_desc.name = "PhuBaoLatchSummary"
	pb_desc.text = ("%s · %d/%d · %s" % [str(spb.get("name", "Phù Bảo")), int(spb.get("charges", 0)), maxi(1, int(spb.get("max_charges", 3))), pb_risk]) if pb_ok else _tr("ui.fight.no_charged_phu_bao_slotted")
	pb_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pb_desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pb_desc.add_theme_font_size_override("font_size", 12)
	pb_desc.add_theme_color_override("font_color", Color("#E88A78") if pb_gap >= 1 else Color("#D8CFC0"))
	latch_row.add_child(pb_desc)
	_build_dao_prep_choices_section(col)
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 8)
	col.add_child(footer)
	var go := Button.new()
	go.name = "BeginFightBtn"
	go.text = _tr("ui.fight.begin_fight")
	go.theme_type_variation = &"CommitButton"
	go.pressed.connect(func():
		close_fight_prep()
		fight_prep_confirmed.emit())
	footer.add_child(go)


func _build_dao_prep_choices_section(parent: Control) -> void:
	var dao_prep: Dictionary = Dictionary(_prep_ctx.get("dao_prep_choices", _prep_ctx.get("prep_choices", {})))
	var raw_choices: Array = Array(dao_prep.get("choices", []))
	if raw_choices.is_empty():
		return
	var sit: String = str(_prep_ctx.get("situation", dao_prep.get("situation", "foreseen"))).strip_edges().to_lower()
	if sit == "":
		sit = "foreseen"
	var visible_choices: Array = []
	for raw_c in raw_choices:
		if not (raw_c is Dictionary):
			continue
		var cd: Dictionary = raw_c as Dictionary
		var allowed: Array = Array(cd.get("allowed_situations", []))
		if not allowed.is_empty() and not allowed.has(sit):
			continue
		visible_choices.append(cd)
	if visible_choices.is_empty():
		return

	var sec := VBoxContainer.new()
	sec.name = "DaoPrepSection"
	sec.add_theme_constant_override("separation", 6)
	parent.add_child(sec)

	var hdr_row := HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 8)
	sec.add_child(hdr_row)

	var sec_h := Label.new()
	sec_h.name = "DaoPrepHeading"
	sec_h.text = _tr("ui.fight.dao_prep_heading")
	sec_h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sec_h.add_theme_font_size_override("font_size", 11)
	sec_h.add_theme_color_override("font_color", Color("#C9A25A"))
	hdr_row.add_child(sec_h)

	var adv_btn := Button.new()
	adv_btn.name = "AdvisorPrepPresetBtn"
	adv_btn.text = _tr("ui.fight.dao_prep_advisor_btn")
	adv_btn.add_theme_font_size_override("font_size", 11)
	TooltipLayer.set_tip(adv_btn, {
		"title": _tr("ui.fight.dao_prep_advisor_btn"),
		"summary": _tr("ui.fight.dao_prep_advisor_tip"),
	})
	var rec_map: Dictionary = Dictionary(dao_prep.get("recommended", {}))
	adv_btn.pressed.connect(func():
		for rk in rec_map.keys():
			var rv: Variant = rec_map[rk]
			_prep_choices_state[str(rk)] = rv.duplicate(true) if rv is Array else rv
		fight_prep_changed.emit("apply_advisor_prep_preset", {"situation": sit})
		_rebuild_fight_prep_overlay())
	hdr_row.add_child(adv_btn)

	for raw_ch in visible_choices:
		var ch: Dictionary = raw_ch as Dictionary
		var sid: String = str(ch.get("id", ""))
		if sid == "":
			continue
		var wname: String = str(ch.get("way_name", ch.get("way", sid)))
		var eff_name: String = str(ch.get("requires_effect", sid))
		var mode_s: String = str(ch.get("mode", "single"))

		var card := PanelContainer.new()
		card.name = "DaoPrepRow_" + sid
		var csb := StyleBoxFlat.new()
		csb.bg_color = Color("#1B130E")
		csb.border_color = Color("#7A6136")
		csb.set_border_width_all(1)
		csb.set_corner_radius_all(3)
		csb.content_margin_left = 8
		csb.content_margin_right = 8
		csb.content_margin_top = 5
		csb.content_margin_bottom = 5
		card.add_theme_stylebox_override(&"panel", csb)
		sec.add_child(card)

		var row_box := VBoxContainer.new()
		row_box.add_theme_constant_override("separation", 4)
		card.add_child(row_box)

		var top_r := HBoxContainer.new()
		top_r.add_theme_constant_override("separation", 8)
		row_box.add_child(top_r)

		var name_lbl := Label.new()
		name_lbl.text = "%s · %s" % [wname, eff_name]
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_font_size_override("font_size", 12)
		name_lbl.add_theme_color_override("font_color", Color("#F4E5C0"))
		TooltipLayer.set_tip(name_lbl, {
			"title": eff_name,
			"summary": _tr("ui.fight.dao_prep_choice_tip", {"way": wname, "effect": eff_name, "mode": mode_s}),
		})
		top_r.add_child(name_lbl)

		if mode_s == "int_range":
			var lo: int = int(ch.get("min", 0))
			var hi: int = int(ch.get("max", 0))
			var cur_i: int = clampi(int(_prep_choices_state.get(sid, ch.get("current_value", ch.get("default", lo)))), lo, hi)
			_prep_choices_state[sid] = cur_i

			var dec_btn := Button.new()
			dec_btn.name = "DaoPrepDec_" + sid
			dec_btn.text = "-"
			dec_btn.disabled = cur_i <= lo
			dec_btn.custom_minimum_size = Vector2(28, 24)
			dec_btn.pressed.connect(func():
				var nxt: int = maxi(lo, cur_i - 1)
				_prep_choices_state[sid] = nxt
				fight_prep_changed.emit("set_fight_prep_choice", {"source_id": sid, "value": nxt})
				_rebuild_fight_prep_overlay())
			top_r.add_child(dec_btn)

			var val_lbl := Label.new()
			val_lbl.name = "DaoPrepVal_" + sid
			val_lbl.text = _tr("ui.fight.dao_prep_range", {"value": cur_i, "max": hi})
			val_lbl.add_theme_font_size_override("font_size", 12)
			val_lbl.add_theme_color_override("font_color", Color("#E8C678"))
			top_r.add_child(val_lbl)

			var inc_btn := Button.new()
			inc_btn.name = "DaoPrepInc_" + sid
			inc_btn.text = "+"
			inc_btn.disabled = cur_i >= hi
			inc_btn.custom_minimum_size = Vector2(28, 24)
			inc_btn.pressed.connect(func():
				var nxt: int = mini(hi, cur_i + 1)
				_prep_choices_state[sid] = nxt
				fight_prep_changed.emit("set_fight_prep_choice", {"source_id": sid, "value": nxt})
				_rebuild_fight_prep_overlay())
			top_r.add_child(inc_btn)
		elif mode_s == "single":
			var cur_s: String = str(_prep_choices_state.get(sid, ch.get("current_value", ch.get("default", ""))))
			_prep_choices_state[sid] = cur_s
			var opt_flow := HFlowContainer.new()
			opt_flow.add_theme_constant_override("h_separation", 6)
			opt_flow.add_theme_constant_override("v_separation", 4)
			row_box.add_child(opt_flow)
			for raw_opt in Array(ch.get("options", [])):
				var opt_id: String = str(raw_opt)
				var obtn := Button.new()
				obtn.name = "DaoPrepOpt_%s_%s" % [sid, opt_id]
				obtn.toggle_mode = true
				obtn.button_pressed = (cur_s == opt_id)
				obtn.text = opt_id.replace("_", " ").capitalize()
				obtn.add_theme_font_size_override("font_size", 11)
				obtn.toggled.connect(func(on: bool):
					if not on and cur_s == opt_id:
						obtn.set_pressed_no_signal(true)
						return
					_prep_choices_state[sid] = opt_id
					fight_prep_changed.emit("set_fight_prep_choice", {"source_id": sid, "value": opt_id})
					_rebuild_fight_prep_overlay())
				opt_flow.add_child(obtn)
		else:
			var max_p: int = maxi(1, int(ch.get("max_picks", 1)))
			var min_p: int = maxi(0, int(ch.get("min_picks", 0)))
			var raw_cur: Variant = _prep_choices_state.get(sid, ch.get("current_value", ch.get("default", [])))
			var cur_arr: Array = Array(raw_cur).duplicate() if raw_cur is Array else []
			_prep_choices_state[sid] = cur_arr

			var cnt_lbl := Label.new()
			cnt_lbl.name = "DaoPrepCount_" + sid
			cnt_lbl.text = _tr("ui.fight.dao_prep_picks", {"count": cur_arr.size(), "max": max_p})
			cnt_lbl.add_theme_font_size_override("font_size", 11)
			cnt_lbl.add_theme_color_override("font_color", Color("#E8C678"))
			top_r.add_child(cnt_lbl)

			var opt_flow := HFlowContainer.new()
			opt_flow.add_theme_constant_override("h_separation", 6)
			opt_flow.add_theme_constant_override("v_separation", 4)
			row_box.add_child(opt_flow)
			for raw_opt in Array(ch.get("options", [])):
				var opt_id: String = str(raw_opt)
				var is_on: bool = cur_arr.has(opt_id)
				var obtn := Button.new()
				obtn.name = "DaoPrepOpt_%s_%s" % [sid, opt_id]
				obtn.toggle_mode = true
				obtn.button_pressed = is_on
				obtn.disabled = (not is_on and cur_arr.size() >= max_p) or (is_on and cur_arr.size() <= min_p)
				obtn.text = opt_id.replace("_", " ").capitalize()
				obtn.add_theme_font_size_override("font_size", 11)
				obtn.toggled.connect(func(on: bool):
					var nxt_arr: Array = cur_arr.duplicate()
					if on:
						if not nxt_arr.has(opt_id) and nxt_arr.size() < max_p:
							nxt_arr.append(opt_id)
					else:
						if nxt_arr.size() > min_p:
							nxt_arr.erase(opt_id)
					_prep_choices_state[sid] = nxt_arr
					fight_prep_changed.emit("set_fight_prep_choice", {"source_id": sid, "value": nxt_arr})
					_rebuild_fight_prep_overlay())
				opt_flow.add_child(obtn)


func _build_fight_prep_odds_panel(parent: Control) -> void:
	var odds: Dictionary = Dictionary(_prep_ctx.get("odds_preview", {}))
	if odds.is_empty() and not _prep_odds_busy:
		return
	var panel := PanelContainer.new()
	panel.name = "FightPrepOddsPanel"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#140E0B")
	sb.border_color = Color("#9E7F45")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	panel.add_theme_stylebox_override(&"panel", sb)
	parent.add_child(panel)
	var row := HFlowContainer.new()
	row.name = "FightPrepOddsRow"
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 4)
	panel.add_child(row)
	var mode: String = str(odds.get("mode", "")).strip_edges().to_lower()
	var sit: String = str(_prep_ctx.get("situation", odds.get("situation", "foreseen"))).strip_edges().to_lower()
	var is_foreseen: bool = (mode == "trial_fights") or (mode == "" and sit == "foreseen" and odds.has("p_hat"))
	var badge := PanelContainer.new()
	badge.name = "FightPrepOddsBadge"
	var bsb := StyleBoxFlat.new()
	bsb.set_border_width_all(1)
	bsb.set_corner_radius_all(3)
	bsb.content_margin_left = 8
	bsb.content_margin_right = 8
	bsb.content_margin_top = 3
	bsb.content_margin_bottom = 3
	var blbl := Label.new()
	blbl.name = "FightPrepOddsLabel"
	blbl.add_theme_font_size_override("font_size", 13)
	if is_foreseen:
		var fmt: Dictionary = HudReadouts.format_foreseen_odds(odds)
		var pct_txt: String = str(fmt.get("text", "50%"))
		bsb.bg_color = Color("#2C2014")
		bsb.border_color = Color("#E3B860")
		blbl.text = "%s%s" % [str(fmt.get("pill_text", "◆ " + pct_txt)), (" · " + _tr("ui.fight.recalculating")) if _prep_odds_busy else ""]
		blbl.add_theme_color_override("font_color", Color("#F4E5C0"))
		TooltipLayer.set_tip(badge, {
			"title": _tr("ui.fight.foreseen_fight_odds", {"p0": pct_txt}),
			"fact": str(fmt.get("fact_text", "")),
			"summary": _tr("ui.fight.simulated_trial_fights_using_your_current_pr"),
			"lines": Array(fmt.get("tooltip_lines", [])),
		})
	else:
		# Ambush / Blind: qualitative rating band ONLY — strictly zero '%' characters.
		var qfmt: Dictionary = HudReadouts.format_qualitative_band(odds)
		bsb.bg_color = Color("#241912")
		bsb.border_color = Color("#D8A657")
		blbl.text = str(qfmt.get("pill_text", "◆ Even · Ambush"))
		blbl.add_theme_color_override("font_color", Color("#F4EEDB"))
		TooltipLayer.set_tip(badge, {
			"title": _tr("ui.fight.encounter_estimate", {"p0": str(qfmt.get("band_display", "◆ Even"))}),
			"fact": _tr("ui.fight.qualitative_estimate_only", {"p0": str(qfmt.get("sit_word", "Ambush"))}),
			"summary": _tr("ui.fight.surprised_or_blind_encounters_show_a_qualita"),
			"lines": Array(qfmt.get("tooltip_lines", [])),
		})
	badge.add_theme_stylebox_override(&"panel", bsb)
	badge.add_child(blbl)
	row.add_child(badge)
	if bool(odds.get("alarm_stepped", false)):
		var ab := PanelContainer.new()
		ab.name = "FightPrepAlarmBadge"
		var asb := StyleBoxFlat.new()
		asb.bg_color = Color("#1A2D26")
		asb.border_color = Color("#6EC29C")
		asb.set_border_width_all(1)
		asb.set_corner_radius_all(3)
		asb.content_margin_left = 7
		asb.content_margin_right = 7
		asb.content_margin_top = 3
		asb.content_margin_bottom = 3
		ab.add_theme_stylebox_override(&"panel", asb)
		var al := Label.new()
		al.text = _tr("ui.fight.alarm_array_stepped_up")
		al.add_theme_font_size_override("font_size", 12)
		al.add_theme_color_override("font_color", Color("#CFEFE0"))
		ab.add_child(al)
		TooltipLayer.set_tip(ab, {
			"title": _tr("ui.fight.alarm_array_step_up"),
			"fact": _tr("ui.fight.encounter_readiness_upgraded"),
			"summary": _tr("ui.fight.your_alarm_array_warned_you_in_time_stepping"),
		})
		row.add_child(ab)
	if bool(odds.get("enemy_talisman_caution", false)):
		var wc := PanelContainer.new()
		wc.name = "FightPrepW6Chip"
		var wsb := StyleBoxFlat.new()
		wsb.bg_color = Color("#3A2414")
		wsb.border_color = Color("#E8A444")
		wsb.set_border_width_all(1)
		wsb.set_corner_radius_all(3)
		wsb.content_margin_left = 7
		wsb.content_margin_right = 7
		wsb.content_margin_top = 3
		wsb.content_margin_bottom = 3
		wc.add_theme_stylebox_override(&"panel", wsb)
		var wl := Label.new()
		wl.name = "FightPrepW6Label"
		wl.text = _tr("ui.fight.talisman_caution")
		wl.add_theme_font_size_override("font_size", 12)
		wl.add_theme_color_override("font_color", Color("#FFE4B5"))
		wc.add_child(wl)
		wc.accessibility_name = _tr("ui.fight.talisman_caution_opponent_may_carry_hidden_c")
		TooltipLayer.set_tip(wc, {
			"title": _tr("ui.fight.combat_talisman_caution"),
			"fact": _tr("ui.fight.non_spoiler_warning"),
			"summary": _tr("ui.fight.this_opponent_is_seasoned_enough_to_carry_co"),
		})
		row.add_child(wc)


## True once playback has reached the end.
func ended() -> bool:
	return _pb != null and _t >= float(_pb.end_ms)


## The art slots of [param side] ("A" or "B"), in loadout order (for the demo checks).
func art_slots(side: String) -> Array:
	return _cols[side].slots


## The chips shown in [param side]'s row [param row] ("buffs", "debuffs", "status").
func chips(side: String, row: String) -> Array:
	return _cols[side][row].get_children()


## Sets reduced-motion mode (suppresses companion strike flashes, floating rise, and HP lag animations).
func set_reduced_motion(on: bool) -> void:
	_reduced_motion = on
	if on:
		_snap_hp_lags()
	_overlay.queue_redraw()
	_float_overlay.queue_redraw()


## Advances both fighters' trailing HP damage-lag bars by [param delta] seconds (deterministic helper for tests & playback).
func step_hp_lag(delta: float) -> void:
	var reduced: bool = _effective_reduced_motion()
	for side in ["A", "B"]:
		if _cols.has(side) and _cols[side].has("hp") and _cols[side].hp is FightStatBar:
			(_cols[side].hp as FightStatBar).step_lag(delta, reduced)


func _snap_hp_lags() -> void:
	for side in ["A", "B"]:
		if _cols.has(side) and _cols[side].has("hp") and _cols[side].hp is FightStatBar:
			(_cols[side].hp as FightStatBar).snap_lag()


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


## Closes the fight replay screen, clears active hit breakdowns, and emits [signal closed].
func close_screen() -> void:
	if not visible:
		return
	close_hit_breakdown()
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
	step_hp_lag(delta)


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
	_diagram_toggle.text = _tr("ui.fight.diagram_on") if _show_formation_diagram else _tr("ui.fight.diagram_off")
	_diagram_toggle.accessibility_name = _tr("ui.fight.show_formation_diagram_on") if _show_formation_diagram else _tr("ui.fight.show_formation_diagram_off")
	_diagram_toggle.custom_minimum_size = Vector2(0, 32)
	_diagram_toggle.add_theme_font_size_override("font_size", 13)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#3A2518") if _show_formation_diagram else Color("#1A0F0A")
	sb.border_color = Color("#C9A25A") if _show_formation_diagram else Color("#8A6D3B")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	var hover := sb.duplicate() as StyleBoxFlat
	hover.bg_color = sb.bg_color.lightened(0.10)
	hover.border_color = Color("#E6C882")
	for st in [&"normal", &"pressed"]:
		_diagram_toggle.add_theme_stylebox_override(st, sb)
	for st in [&"hover", &"hover_pressed"]:
		_diagram_toggle.add_theme_stylebox_override(st, hover)
	var txt_col := Color("#E8D9B5") if _show_formation_diagram else Color("#B8A583")
	for ck in [&"font_color", &"font_pressed_color", &"font_hover_color", &"font_hover_pressed_color", &"font_focus_color"]:
		_diagram_toggle.add_theme_color_override(ck, txt_col)


func _set_speed(sp: float) -> void:
	_speed = sp
	for i in mini(_speed_buttons.size(), SPEEDS.size()):
		_speed_buttons[i].set_pressed_no_signal(is_equal_approx(_speed, SPEEDS[i]))


## The screen's keys are read before the focused button sees them, so Space on a focused Play button toggles once.
func _input(event: InputEvent) -> void:
	if not visible or (modal_open_check.is_valid() and bool(modal_open_check.call())):
		return
	if event is InputEventJoypadButton and event.pressed and not event.echo:
		if (event as InputEventJoypadButton).button_index == JOY_BUTTON_RIGHT_STICK:
			toggle_inspect_mode()
			get_viewport().set_input_as_handled()
			return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match (event as InputEventKey).physical_keycode:
		KEY_SPACE:
			var foc: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
			if foc is FightSlot and (foc as FightSlot).clickable:
				return
			_toggle()
		KEY_PERIOD:
			_step(1)
		KEY_COMMA:
			_step(-1)
		KEY_1:
			_set_speed(SPEEDS[0])
		KEY_2:
			_set_speed(SPEEDS[1])
		KEY_3:
			_set_speed(SPEEDS[2])
		KEY_S:
			_skip()
		KEY_L:
			set_log_mode("full" if _log_mode == "summary" else "summary")
		KEY_ESCAPE:
			if _breakdown_open:
				close_hit_breakdown()
			elif ended():
				close_screen()
			else:
				settings_requested.emit()   # no exit mid-fight: Esc opens the settings-only menu (hud.md Esc rules)
		_:
			return
	get_viewport().set_input_as_handled()


func _toggle() -> void:
	var restarted: bool = false
	if ended():
		_t = 0.0
		restarted = true
	_playing = not _playing
	_render()
	if restarted:
		_snap_hp_lags()


func _skip() -> void:
	_t = float(_pb.end_ms)
	_playing = false
	_render()
	_snap_hp_lags()


func _seek(t_ms: float) -> void:
	var prev_t: float = _t
	_t = clampf(t_ms, 0.0, float(_pb.end_ms))
	_playing = false
	_render()
	if _t < prev_t or absf(_t - prev_t) > 1500.0:
		_snap_hp_lags()


## Moves to the next (or previous) event time.
func _step(dir: int) -> void:
	var prev_t: float = _t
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
	if dir < 0 or absf(_t - prev_t) > 1500.0:
		_snap_hp_lags()


# --- Rendering --------------------------------------------------------------------------------------------------------

func _render() -> void:
	_state = _pb.state_at(_t, float(_cfg.get("recent_ms", 900)))
	_render_log()
	for side in ["A", "B"]:
		_render_column(side)
	_clock.text = "%.1f\u00a0s" % (_t / 1000.0)
	_pulse.text = "%s\u00a0%d" % [_tr("ui.fight.pulse"), int(_state.pulses)]
	_syncing = true
	_scrub.value = _t
	_syncing = false
	_time.text = "%.1f / %.1f\u00a0s" % [_t / 1000.0, float(_pb.end_ms) / 1000.0]
	_play.text = _tr("ui.fight.pause") if _playing else _tr("ui.fight.play")
	_playback_state.text = _tr("ui.fight.ended") if ended() else (_tr("ui.fight.playing") if _playing else _tr("ui.fight.paused"))
	if ended():
		var w: String = str(_fight.get("winner", ""))
		var who: String = _tr("ui.fight.you_won") if w == "A" else (_tr("ui.fight.you_lost") if w == "B" else _tr("ui.fight.no_winner"))
		_result.text = "%s: %s" % [_t_dyn(str(_fight.get("ending", "")).capitalize()), who]
	else:
		_result.text = ""
	_back.visible = ended()
	_update_tribulation_badge()
	_render_talismans_used()
	_overlay.queue_redraw()
	_float_overlay.queue_redraw()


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
		if _effective_reduced_motion():
			slot.flash = 0.0
		elif last >= 0.0 and (_t - last) <= flash_ms:
			var fkey: String = "art:%s:%s" % [side, id]
			var prev_f: float = float(_last_comp_hit_ms.get(fkey, -1.0))
			if absf(last - prev_f) > 0.5:
				if _try_consume_flash_slot(Time.get_ticks_msec()):
					_last_comp_hit_ms[fkey] = last
					slot.flash = clampf(1.0 - (_t - last) / flash_ms, 0.0, 1.0)
				else:
					slot.flash = 0.0
			else:
				slot.flash = clampf(1.0 - (_t - last) / flash_ms, 0.0, 1.0)
		else:
			slot.flash = 0.0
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
	var pb_wu: Dictionary = _active_pb_windup(side)
	if not pb_wu.is_empty():
		var rem_s: float = maxf(0.0, (float(pb_wu.until_ms) - _t) / 1000.0)
		var prog: float = float(pb_wu.progress)
		var wu_lines: Array = [
			_tr("ui.fight.spiritual_power_paid", {"p0": _amount(float(pb_wu.qi_paid))}),
			_tr("ui.fight.remaining_channel_s", {"p0": ("%.1f" % (rem_s))}),
			_tr("ui.fight.interrupted_on_stun_down_costs_are_unrefunde"),
		]
		if float(pb_wu.hp_blood) > 0.0:
			wu_lines.insert(1, _tr("ui.fight.blood_essence_paid_hp", {"p0": _amount(float(pb_wu.hp_blood))}))
		status.append({
			"key": "pb_windup:" + side,
			"icon": null,
			"count": "%.1fs" % rem_s,
			"polarity": "neutral",
			"short": _tr("ui.fight.pb_windup"),
			"tint": PB_WINDUP_FILL,
			"progress": prog,
			"progress_color": PB_WINDUP_FILL,
			"tip": {
				"title": _tr("ui.fight.phu_bao_channel_pb_windup"),
				"fact": "%.0f%% · %.1f s left" % [prog * 100.0, rem_s],
				"summary": _tr("ui.fight.channeling_a_higher_tier_phu_bao_seal"),
				"lines": wu_lines,
			},
		})
	for sid in st.statuses:
		status.append(_status_chip(sid, st.statuses[sid]))
	for eid in st.effects:
		status.append(_effect_chip(side, eid, int(st.effects[eid]), st.bank.get(eid, null)))
	_set_chips(col.status, status)
	_render_talisman_tiles(side, col, info)
	col.down.text = _tr("ui.fight.down") if bool(st.down) else ""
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
				cd_lbl.text = "%.1fs" % rem if rem > 0.05 else _tr("ui.fight.ready")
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


func _get_engine_rules() -> Dictionary:
	if _engine_rules.is_empty():
		var er_v: Variant = _fight.get("engine_rules", null)
		if er_v is Dictionary and not (er_v as Dictionary).is_empty():
			_engine_rules = (er_v as Dictionary).duplicate(true)
		else:
			_engine_rules = GameQuery.default_combat_engine_rules()
	return _engine_rules


static func _fmt_pct(v: float) -> String:
	var p: float = v * 100.0
	if is_equal_approx(p, roundf(p)):
		return "%d%%" % int(round(p))
	var s: String = "%.3f" % p
	while s.ends_with("0"):
		s = s.left(s.length() - 1)
	if s.ends_with("."):
		s = s.left(s.length() - 1)
	return s + "%"


static func _fmt_dec(v: float) -> String:
	if is_equal_approx(v, roundf(v)):
		return str(int(round(v)))
	var s: String = "%.2f" % v
	while s.ends_with("0"):
		s = s.left(s.length() - 1)
	if s.ends_with("."):
		s = s.left(s.length() - 1)
	return s


func _dtype_label(dtype: String) -> String:
	match dtype.to_lower():
		"phys":
			return _tr("ui.fight.dtype.phys")
		"fire":
			return _tr("ui.fight.dtype.fire")
		"cold":
			return _tr("ui.fight.dtype.cold")
		"lightning":
			return _tr("ui.fight.dtype.lightning")
		"force":
			return _tr("ui.fight.dtype.force")
		"chaos":
			return _tr("ui.fight.dtype.chaos")
		"soul":
			return _tr("ui.fight.dtype.soul")
		"light":
			return _tr("ui.fight.dtype.light")
		_:
			return _t_dyn(dtype.capitalize())


func _stack_rule_parts(el: String, buff: bool, mult: float = 1.0) -> Array[String]:
	var parts: Array[String] = []
	var rules: Dictionary = _get_engine_rules()
	var block: Dictionary = Dictionary(rules.get("BUFF" if buff else "DEBUFF", {}))
	var entry: Dictionary = Dictionary(block.get(el.to_lower(), {}))
	if entry.is_empty():
		return parts
	var tick_types: Dictionary = Dictionary(rules.get("TICK_TYPE", {}))
	if buff:
		if entry.has("dmg"):
			parts.append(_tr("ui.fight.rule.dmg_up", {"pct": _fmt_pct(float(entry["dmg"]) * mult)}))
		if entry.has("dmg_phys"):
			parts.append(_tr("ui.fight.rule.dmg_phys_up", {"pct": _fmt_pct(float(entry["dmg_phys"]) * mult)}))
		if entry.has("phys_dampen"):
			parts.append(_tr("ui.fight.rule.phys_dampen", {"pct": _fmt_pct(float(entry["phys_dampen"]) * mult)}))
		if entry.has("qi_max"):
			parts.append(_tr("ui.fight.rule.qi_max_up", {"pct": _fmt_pct(float(entry["qi_max"]) * mult)}))
		if entry.has("regen"):
			parts.append(_tr("ui.fight.rule.qi_regen_up", {"pct": _fmt_pct(float(entry["regen"]) * mult)}))
		if entry.has("hregen"):
			parts.append(_tr("ui.fight.rule.hp_regen_up", {"pct": _fmt_pct(float(entry["hregen"]) * mult)}))
		if entry.has("acc"):
			parts.append(_tr("ui.fight.rule.acc_up", {"pct": _fmt_pct(float(entry["acc"]) * mult)}))
		if entry.has("crit"):
			parts.append(_tr("ui.fight.rule.crit_up", {"pct": _fmt_pct(float(entry["crit"]) * mult)}))
		if entry.has("speed"):
			parts.append(_tr("ui.fight.rule.speed_up", {"pct": _fmt_pct(float(entry["speed"]) * mult)}))
		if entry.has("evade"):
			parts.append(_tr("ui.fight.rule.evade_up", {"pct": _fmt_pct(float(entry["evade"]) * mult)}))
	else:
		if entry.has("burn"):
			var dt: String = _dtype_label(str(tick_types.get(el.to_lower(), "fire")))
			parts.append(_tr("ui.fight.rule.tick_dmg_pulse_u", {"dtype": dt, "pct": _fmt_pct(float(entry["burn"]) * mult)}))
		if entry.has("poison"):
			var dt2: String = _dtype_label(str(tick_types.get(el.to_lower(), "chaos")))
			parts.append(_tr("ui.fight.rule.tick_dmg_pulse_u", {"dtype": dt2, "pct": _fmt_pct(float(entry["poison"]) * mult)}))
		if entry.has("acc_down"):
			parts.append(_tr("ui.fight.rule.acc_down", {"pct": _fmt_pct(float(entry["acc_down"]) * mult)}))
		if entry.has("phys_taken"):
			parts.append(_tr("ui.fight.rule.phys_taken_up", {"pct": _fmt_pct(float(entry["phys_taken"]) * mult)}))
		if entry.has("cost_up"):
			parts.append(_tr("ui.fight.rule.cost_up", {"pct": _fmt_pct(float(entry["cost_up"]) * mult)}))
		if entry.has("crit_taken"):
			parts.append(_tr("ui.fight.rule.crit_taken_up", {"pct": _fmt_pct(float(entry["crit_taken"]) * mult)}))
		if entry.has("critdmg_taken"):
			parts.append(_tr("ui.fight.rule.critdmg_taken_up", {"pct": _fmt_pct(float(entry["critdmg_taken"]) * mult)}))
		if entry.has("evade_down"):
			parts.append(_tr("ui.fight.rule.evade_down", {"pct": _fmt_pct(float(entry["evade_down"]) * mult)}))
		if entry.has("chaos_soul_taken"):
			parts.append(_tr("ui.fight.rule.chaos_soul_taken_up", {"pct": _fmt_pct(float(entry["chaos_soul_taken"]) * mult)}))
		if entry.has("heal_taken_down"):
			parts.append(_tr("ui.fight.rule.heal_taken_down", {"pct": _fmt_pct(float(entry["heal_taken_down"]) * mult)}))
	return parts


func _stack_rule_summary(el: String, buff: bool) -> String:
	var parts: Array[String] = _stack_rule_parts(el, buff, 1.0)
	if parts.is_empty():
		return _tr("ui.fight.element_stacks_each_stack_strengthens_its_ho")
	var joined: String = ", ".join(parts)
	return _tr("ui.fight.rule.per_stack_sentence", {"effects": joined})


func _status_rule_summary(sid: String) -> String:
	var rules: Dictionary = _get_engine_rules()
	var k_cfg: Dictionary = Dictionary(rules.get("K", {}))
	var statuses: Dictionary = Dictionary(rules.get("STATUS", {}))
	var st: Dictionary = Dictionary(statuses.get(sid.to_lower(), {}))
	if st.is_empty():
		return _tr("ui.fight.a_status_on_this_side_status_catalogue")
	var cap_v: Variant = st.get("cap", 1)
	var stacks_multi: bool = (cap_v == null or int(cap_v) > 1) and str(st.get("stacking", "")) != "none"
	var per_s: String = (" " + _tr("ui.fight.rule.per_stack")) if stacks_multi else ""
	var per_slash: String = _tr("ui.fight.rule.slash_stack") if stacks_multi else ""
	var kind_s: String = str(st.get("kind", ""))
	if kind_s == "tick":
		var dt_s: String = _dtype_label(str(st.get("dtype", "")))
		if bool(st.get("on_qi", false)):
			if st.has("qi_pct"):
				return _tr("ui.fight.rule.drains_qi_pct", {"pct": _fmt_pct(float(st["qi_pct"])), "per": per_s})
			if st.has("c_tick"):
				return _tr("ui.fight.rule.drains_qi_tick", {"dtype": dt_s, "val": _fmt_dec(float(st["c_tick"])), "per": per_slash})
			return _tr("ui.fight.rule.drains_qi_plain")
		var tick_parts: Array[String] = []
		if st.has("c_tick"):
			tick_parts.append("%s× U%s" % [_fmt_dec(float(st["c_tick"])), per_slash])
		if st.has("standing"):
			tick_parts.append(_tr("ui.fight.rule.max_hp_standing", {"pct": _fmt_pct(float(st["standing"]))}))
		if not tick_parts.is_empty():
			return _tr("ui.fight.rule.tick_dmg_pulse_detail", {"dtype": dt_s, "detail": ", ".join(tick_parts)})
		return _tr("ui.fight.rule.tick_dmg_pulse", {"dtype": dt_s})

	var parts: Array[String] = []
	if sid == "silence":
		parts.append(_tr("ui.fight.rule.blocks_arts"))
	elif sid == "sealed_meridian":
		parts.append(_tr("ui.fight.rule.seals_meridians"))
	if st.has("res_pts"):
		parts.append(_tr("ui.fight.rule.res_pts", {"val": "%+d" % int(st["res_pts"]), "per": per_s}))
	if st.has("res_all"):
		parts.append(_tr("ui.fight.rule.res_all", {"val": "%+d" % int(st["res_all"]), "per": per_s}))
	if st.has("soul_res"):
		parts.append(_tr("ui.fight.rule.soul_res", {"val": "%+d" % int(st["soul_res"]), "per": per_s}))
	if st.has("regen_dampen"):
		parts.append(_tr("ui.fight.rule.regen_dampen", {"pct": _fmt_pct(float(st["regen_dampen"])), "per": per_s}))
	if st.has("cost_up"):
		parts.append(_tr("ui.fight.rule.status_cost_up", {"pct": _fmt_pct(float(st["cost_up"])), "per": per_s}))
	if st.has("bill_up"):
		parts.append(_tr("ui.fight.rule.ward_upkeep_up", {"pct": _fmt_pct(float(st["bill_up"])), "per": per_s}))
	if st.has("heal_taken"):
		var ht: float = float(st["heal_taken"])
		parts.append(_tr("ui.fight.rule.heal_taken", {"sign": "-" if ht < 0.0 else "+", "pct": _fmt_pct(absf(ht)), "per": per_s}))
	if st.has("slow"):
		var slow_v: float = float(st["slow"])
		var slow_pct: float = float(k_cfg.get("slowed_time_pct", 0.06)) * slow_v if sid == "slowed_time" else slow_v
		parts.append(_tr("ui.fight.rule.art_speed_down", {"pct": _fmt_pct(slow_pct), "per": per_s}))
	if st.has("art_speed_down"):
		parts.append(_tr("ui.fight.rule.art_speed_down", {"pct": _fmt_pct(float(st["art_speed_down"])), "per": per_s}))
	if st.has("acc_down"):
		parts.append(_tr("ui.fight.rule.status_acc_down", {"pct": _fmt_pct(float(st["acc_down"])), "per": per_s}))
	if st.has("crit_down"):
		parts.append(_tr("ui.fight.rule.crit_down", {"pct": _fmt_pct(float(st["crit_down"])), "per": per_s}))
	if st.has("evade_down"):
		parts.append(_tr("ui.fight.rule.status_evade_down", {"pct": _fmt_pct(float(st["evade_down"])), "per": per_s}))
	if st.has("foe_acc_down"):
		parts.append(_tr("ui.fight.rule.foe_acc_down", {"pct": _fmt_pct(float(st["foe_acc_down"]))}))
	if st.has("ward_shield_stop_down"):
		parts.append(_tr("ui.fight.rule.ward_stop_down", {"pct": _fmt_pct(float(st["ward_shield_stop_down"])), "per": per_s}))
	if bool(st.get("no_flee", false)):
		parts.append(_tr("ui.fight.rule.prevents_escape"))
	if bool(st.get("off_guard", false)):
		parts.append(_tr("ui.fight.rule.evade_zero"))
	if bool(st.get("ignore_block", false)):
		parts.append(_tr("ui.fight.rule.ignore_block"))
	if bool(st.get("hold_arts", false)):
		parts.append(_tr("ui.fight.rule.holds_arts"))
	if bool(st.get("clock_stop", false)):
		parts.append(_tr("ui.fight.rule.stops_clock"))
	if st.has("qi_spend_cap_pulse"):
		parts.append(_tr("ui.fight.rule.qi_spend_cap", {"pct": _fmt_pct(float(st["qi_spend_cap_pulse"]))}))
	if st.has("hesitate_every"):
		parts.append(_tr("ui.fight.rule.hesitate_every", {"n": int(st["hesitate_every"]), "sec": _fmt_dec(float(st.get("hesitate_delay", 0.5)))}))
	if st.has("self_echo_share"):
		parts.append(_tr("ui.fight.rule.self_echo", {"pct": _fmt_pct(float(st["self_echo_share"]))}))
	if st.has("water_taken") and st.has("water_taken_at"):
		parts.append(_tr("ui.fight.rule.water_taken_at", {"pct": _fmt_pct(float(st["water_taken"])), "n": int(st["water_taken_at"])}))
	if bool(st.get("ends_on_own_hit", false)):
		parts.append(_tr("ui.fight.rule.ends_own_hit"))
	var eoh: String = str(st.get("ends_on_hit", ""))
	if eoh == "caster_direct":
		parts.append(_tr("ui.fight.rule.ends_caster_direct"))
	elif eoh == "any_direct":
		if st.has("wake_cut"):
			parts.append(_tr("ui.fight.rule.wakes_on_hit_cut", {"pct": _fmt_pct(float(st["wake_cut"]))}))
		else:
			parts.append(_tr("ui.fight.rule.ends_any_direct"))
	if parts.is_empty():
		return _tr("ui.fight.a_status_on_this_side_status_catalogue")
	return "; ".join(parts) + "."


func _status_rule_lines(sid: String) -> Array[String]:
	var out: Array[String] = []
	var rules: Dictionary = _get_engine_rules()
	var statuses: Dictionary = Dictionary(rules.get("STATUS", {}))
	var st: Dictionary = Dictionary(statuses.get(sid.to_lower(), {}))
	if st.is_empty():
		return out
	var meta: Array[String] = []
	var dur_v: Variant = st.get("dur", null)
	if dur_v == null:
		meta.append(_tr("ui.fight.rule.lasts_until_cleansed"))
	else:
		meta.append(_tr("ui.fight.rule.base_duration_pulses", {"n": int(dur_v)}))
	var cap_v: Variant = st.get("cap", null)
	if str(st.get("stacking", "")) == "none":
		meta.append(_tr("ui.fight.rule.does_not_stack"))
	elif cap_v != null:
		meta.append(_tr("ui.fight.rule.cap_n", {"n": int(cap_v)}))
	if st.has("lockout"):
		meta.append(_tr("ui.fight.rule.lockout_pulses", {"n": int(st["lockout"])}))
	if not meta.is_empty():
		out.append(" · ".join(meta))
	return out


func _stack_chip(side: String, el: String, tot: Dictionary, buff: bool) -> Dictionary:
	var n_int: int = int(round(float(tot.n)))
	var left: String = _tr("ui.fight.no_time_limit") if float(tot.until) < 0.0 else _tr("ui.fight.s_left", {"p0": ("%.1f" % (((float(tot.until) - _t) / 1000.0)))})
	var word: String = _tr("ui.fight.buff") if buff else _tr("ui.fight.debuff")
	var lines: Array[String] = []
	if n_int > 0:
		var tot_parts: Array[String] = _stack_rule_parts(el, buff, float(n_int))
		if not tot_parts.is_empty():
			lines.append(_tr("ui.fight.rule.current_total", {"n": n_int, "effects": ", ".join(tot_parts)}))
	lines.append(_tr("ui.fight.counted_from_the_record_caps_and_merges_insi"))
	return {"key": "%s:%s" % ["b" if buff else "d", el], "icon": _icon("status/%s_%s.png" % ["buff" if buff else "debuff", _file_id(el)]),
		"count": str(n_int), "polarity": "buff" if buff else "debuff", "short": _pretty(el),
		"tip": {"title": "%s %s ×%d" % [_pretty(el), _tr("ui.fight.stacks"), n_int],
			"fact": "%s · %s" % [word, left],
			"summary": _stack_rule_summary(el, buff),
			"lines": lines}}


func _status_chip(sid: String, st: Dictionary) -> Dictionary:
	var n_int: int = int(round(float(st.stacks)))
	var left: String = _tr("ui.fight.no_time_limit") if float(st.until) < 0.0 else _tr("ui.fight.s_left", {"p0": ("%.1f" % (((float(st.until) - _t) / 1000.0)))})
	var rules: Dictionary = _get_engine_rules()
	var st_rule: Dictionary = Dictionary(Dictionary(rules.get("STATUS", {})).get(sid.to_lower(), {}))
	var pol: String = "buff" if str(st_rule.get("kind", "")) == "buff" else "debuff"
	var tip_d: Dictionary = {
		"title": _pretty(sid),
		"fact": "%s ×%d · %s" % [_tr("ui.fight.status"), n_int, left],
		"summary": _status_rule_summary(sid),
	}
	var rule_lines: Array[String] = _status_rule_lines(sid)
	if not rule_lines.is_empty():
		tip_d["lines"] = rule_lines
	return {"key": "s:" + sid, "icon": _status_icon(sid),
		"count": str(n_int), "polarity": pol, "short": _pretty(sid),
		"tip": tip_d}


func _effect_chip(side: String, eid: String, n: int, bank: Variant) -> Dictionary:
	var info: Dictionary = _effect_info(side, eid)
	var lines: Array = [_tr("ui.fight.fired_times_so_far", {"p0": n})]
	if bank != null:
		lines.append(_tr("ui.fight.stored", {"p0": HudReadouts.stones_text(float(bank))}))
	return {"key": "e:" + eid, "icon": _effect_icon(eid, info),
		"count": str(n), "polarity": "neutral", "short": str(info.name), "tint": _effect_tint(eid, str(info.name)),
		"tip": {"title": str(info.name), "fact": _tr("ui.dao_do.effect"), "summary": str(info.rule) if str(info.rule) != "" else _tr("ui.fight.an_effect_of_this_side_s_build_that_has_fire"),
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
	if key.contains("dark") or key.contains("shadow") or key.contains("shade") or key.contains("veil") or key.contains("night") or key.contains("moon") or key.contains("ghost"):
		return Color("#9B59E0")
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
	var empty_lbl: Label = flow.get_meta(&"empty_lbl", null) as Label
	if empty_lbl != null:
		empty_lbl.visible = items.is_empty()
	var px: int = _chip_px()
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
		chip.colourblind = _colourblind
		var default_tint: Color = x.get("tint", Color("#C9A25A"))
		if _colourblind and chip.polarity == "buff":
			chip.tint = CB_BUFF
		elif _colourblind and chip.polarity == "debuff":
			chip.tint = CB_DEBUFF
		else:
			chip.tint = default_tint
		chip.progress = float(x.get("progress", -1.0))
		chip.progress_color = x.get("progress_color", PB_WINDUP_FILL)
		chip.fit_size(px)
		var a11y_title: String = chip.short
		if a11y_title == "" and x.tip is Dictionary:
			a11y_title = str((x.tip as Dictionary).get("title", ""))
		chip.accessibility_name = ("%s (%s, %s)" % [a11y_title, chip.polarity, chip.count]) if chip.count != "" else ("%s (%s)" % [a11y_title, chip.polarity])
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
			return _tr("ui.fight.label").format(slots)
		"hit":
			slots.art = slots.art if str(r.art) != "" else _hit_kind_name(str(r.get("hit_kind", "")))
			return _tr("ui.fight.hits_with").format(slots)
		"tick":
			return _tr("ui.fight.ticks_on").format(slots)
		"qi_tick":
			slots.n = _amount(float(v[0]) if v.size() > 0 else 0.0)
			return _tr("ui.fight.drains_linh_luc_from").format(slots)
		"soul":
			slots.qi = _amount(float(v[1]) if v.size() > 1 else 0.0)
			return _tr("ui.fight.soul_hit_on_health_linh_luc").format(slots)
		"reflect":
			return _tr("ui.fight.reflects_back_at").format(slots)
		"return":
			return _tr("ui.fight.strikes_back_at").format(slots)
		"step":
			return _tr("ui.fight.reaches_step").format(slots)
		"empower":
			return _tr("ui.fight.empowered").format(slots)
		"feed":
			slots.to = _slot_art(str(r.side), int(v[1]) if v.size() > 1 else -1)
			slots.s = "%.1f" % ((float(v[2]) if v.size() > 2 else 0.0) / 1000.0)
			slots.art = _slot_art(str(r.side), int(v[0]) if v.size() > 0 else -1)
			return _tr("ui.fight.feeds_s").format(slots)
		"stacks":
			slots.kind = _tr("ui.fight.buff_2") if v.size() > 2 and float(v[2]) > 0.5 else _tr("ui.fight.debuff_2")
			return _tr("ui.fight.on_2").format(slots)
		"status":
			return _tr("ui.fight.on_3").format(slots)
		"cleanse":
			return _tr("ui.fight.cleanses_stacks").format(slots)
		"effect":
			slots.id = str(_effect_info(str(r.side), str(r.art)).name)
			return _tr("ui.fight.fires").format(slots)
		"bank":
			slots.id = str(_effect_info(str(r.side), str(r.art)).name)
			slots.n = HudReadouts.stones_text(float(v[0]) if v.size() > 0 else 0.0)
			return _tr("ui.fight.stores").format(slots)
		"cull":
			return _tr("ui.fight.culls").format(slots)
		"down":
			return _tr("ui.fight.is_down").format(slots)
		"overload":
			return _tr("ui.fight.label_2").format({"t": slots.t, "who": slots.who, "note": str(r.get("text", _tr("alert.swarm_overload.title")))})
		"pb_start":
			var qi_p: float = float(v[0]) if v.size() > 0 else 0.0
			var hp_b: float = float(v[1]) if v.size() > 1 else 0.0
			var wu_until: float = float(v[2]) / 1000.0 if v.size() > 2 else 0.0
			var hp_part: String = (", −%s Blood-Essence" % _amount(hp_b)) if hp_b > 0.0 else ""
			return _tr("ui.fight.channels_phu_bao_linh_luc_completes_at_s").format({
				"t": slots.t, "who": slots.who, "qi": _amount(qi_p), "hp_part": hp_part, "until": "%.1f" % wu_until})
		"pb_interrupt":
			var ready_s: float = float(v[0]) / 1000.0 if v.size() > 0 else 0.0
			return _tr("ui.fight.s_phu_bao_channel_interrupted_costs_unrefund").format({
				"t": slots.t, "who": slots.who, "ready": "%.1f" % ready_s})
		"talisman":
			return _tr("ui.fight.triggers").format(slots)
		"heal", "heal_restored":
			var hamt: float = float(r.get("amount", float(v[0]) if v.size() > 0 else 0.0))
			return _tr("ui.fight.restores_health").format({"t": slots.t, "who": slots.who, "n": _amount(hamt)})
		"pulse":
			return _tr("ui.fight.pulse_2").format(slots)
	slots.kind = str(r.kind)
	return _tr("ui.fight.label_3").format(slots)


## A Summary entry's line: a fired art with what its hits dealt; a folded entry with its count and total.
func _entry_text(e: Dictionary) -> String:
	var rows: Array = _state.log
	var slots := {"t": "%5.1f" % (float(e.t_last) / 1000.0), "who": _who(str(e.side)), "art": _art_name(str(e.side), str(e.art)),
		"dealt": _amount(float(e.total)), "n": str(int(e.count)), "hits": str(int(e.hits))}
	if str(e.kind) == "art":
		if int(e.hits) > 1:
			return _tr("ui.fight.in_hits").format(slots)
		if int(e.hits) == 1:
			return _tr("ui.fight.label_4").format(slots)
		return _tr("ui.fight.label").format(slots)
	if int(e.count) > 1:
		if FightLog.DEALT_AT.has(str(e.kind)):
			if str(e.kind) == "hit":
				slots.name = _hit_kind_name(str(e.hit_kind)) if str(e.art) == "" else slots.art
			else:
				slots.name = _pretty(str(e.art))
			return _tr("ui.fight.total").format(slots)
		slots.line = _line(rows[int(e.rows[0])]).substr(7)   # the first repeat's line without its time
		return _tr("ui.fight.label_5").format(slots)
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
		var slots := {"who": _who(side), "arts": ", ".join(arts) if not arts.is_empty() else _tr("ui.fight.no_art_fired"),
			"dealt": _amount(float(s.total)), "types": ", ".join(by_type),
			"hp": _amount(maxf(0.0, float(s.hp))) if bool(s.seen) else "?", "qi": _amount(maxf(0.0, float(s.qi))) if bool(s.seen) else "?"}
		var tpl: String = _tr("ui.fight.after_health_linh_luc")
		if not by_type.is_empty():
			tpl = _tr("ui.fight.dealt_after_health_linh_luc")
		parts.append(tpl.format(slots))
	return "%5.1f  %s" % [float(e.t_ms) / 1000.0, "  │  ".join(parts)]


## The result-and-reasons line (only once playback has ended): the ending and who won, then up to three recorded facts.
func _result_line() -> String:
	var res: Dictionary = FightLog.result(_fight, _type_of(), 3, float(_cfg.get("log", {}).get("qi_low_share", 0.5)))
	var w: String = str(res.winner)
	var who: String = _tr("ui.fight.you_won") if w == "A" else (_tr("ui.fight.you_lost") if w == "B" else _tr("ui.fight.no_winner"))
	var head: String = _tr("ui.fight.at_s").format({"ending": _t_dyn(str(res.ending).capitalize()),
		"s": "%.1f" % float(res.seconds), "result": who})
	var subj: String = str(res.subject)
	var whose: String = _tr("ui.fight.your") if subj == "A" else _tr("ui.fight.s").format({"name": str(_fight.b.name)})
	var said: PackedStringArray = []
	for r in res.reasons:
		match str(r.key):
			"qi_low":
				said.append(_tr("ui.fight.linh_luc_was_below_the_cheapest_art_s_cost_f").format(
					{"whose": whose, "share": "%d" % roundi(float(r.share) * 100.0)}))
			"taken_share":
				said.append(_tr("ui.fight.of_the_damage_took_was").format(
					{"share": "%d" % roundi(float(r.share) * 100.0), "who": _who(subj), "label": _type_name(str(r.label))}))
			"top_source":
				var src: String = str(r.art)
				var src_name: String = _art_name(str(r.side), src)
				if src == "" or src == "basic":
					src_name = _tr("ui.fight.basic_attacks")
				elif src.contains(":"):
					src_name = _pretty(src.get_slice(":", 1))
				said.append(_tr("ui.fight.dealt_of_it").format({"art": src_name, "share": "%d" % roundi(float(r.share) * 100.0)}))
			"dealt_taken":
				said.append(_tr("ui.fight.dealt_and_took").format(
					{"who": _who(subj), "dealt": _amount(float(r.dealt)), "taken": _amount(float(r.taken))}))
	if said.is_empty():
		return head + "."
	var body: String = "; ".join(said)
	return "%s. %s." % [head, body.left(1).to_upper() + body.substr(1)]


## Escapes square brackets for Godot RichTextLabel BBCode.
static func _bb_esc(s: String) -> String:
	return s.replace("[", "[lb]")


func _log_side_accent(side: String) -> Color:
	if side == "A":
		return CB_SIDE_A_PAPER if _colourblind else LOG_ACCENT_A
	if side == "B":
		return CB_SIDE_B_PAPER if _colourblind else LOG_ACCENT_B
	return Color(LOG_EMPTY_INK, 0.5)


func _bb_who(side: String) -> String:
	return "[color=#%s]%s[/color]" % [_side_paper(side).to_html(false), _bb_esc(_who(side))]


func _bb_name(s: String) -> String:
	return "[b][color=#1E1710]%s[/color][/b]" % _bb_esc(s)


func _bb_dmg(s: String, heal: bool = false) -> String:
	var hex: String = ("1B5A8C" if _colourblind else "1E6B3A") if heal else ("A34000" if _colourblind else "8C2318")
	return "[b][color=#%s]%s[/color][/b]" % [hex, _bb_esc(s)]


func _bb_muted(s: String) -> String:
	return "[color=#%s]%s[/color]" % [LOG_MUTED_INK.to_html(false), _bb_esc(s)]


func _result_bbcode(plain: String) -> String:
	var idx: int = plain.find(". ")
	if idx > 0:
		var head: String = plain.left(idx + 1)
		var tail: String = plain.substr(idx + 1)
		return "[b][color=#7A1618]%s[/color][/b][color=#2B2118]%s[/color]" % [_bb_esc(head), _bb_esc(tail)]
	return "[b][color=#7A1618]%s[/color][/b]" % _bb_esc(plain)


func _line_bbcode(r: Dictionary) -> String:
	var v: Array = Array(r.values)
	var side: String = str(r.side)
	var target: String = str(r.other) if str(r.get("other", "")) in ["A", "B"] else FightPlayback.foe_of(side)
	var who_bb: String = _bb_who(side)
	var tgt_bb: String = _bb_who(target)
	var art_raw: String = _art_name(side, str(r.art))
	var id_raw: String = _pretty(str(r.art))
	var dealt_raw: String = _amount(FightLog.dealt(r))
	var n_raw: String = str(int(v[0])) if v.size() > 0 else "0"
	match str(r.kind):
		"art":
			return "%s [color=#7A6240]◈[/color] %s" % [who_bb, _bb_name(art_raw)]
		"hit":
			var nm: String = art_raw if str(r.art) != "" else _hit_kind_name(str(r.get("hit_kind", "")))
			return "%s %s %s:\u00a0%s" % [who_bb, _bb_muted(_tr("ui.fight.hits_with_2")), _bb_name(nm), _bb_dmg(dealt_raw)]
		"tick":
			return "%s %s %s:\u00a0%s" % [_bb_name(id_raw), _bb_muted(_tr("ui.fight.ticks_on_2")), tgt_bb, _bb_dmg(dealt_raw)]
		"qi_tick":
			var qn: String = _amount(float(v[0]) if v.size() > 0 else 0.0)
			return "%s: %s %s [b][color=#1F5498]%s[/color][/b] %s %s" % [who_bb, _bb_name(id_raw), _bb_muted(_tr("ui.fight.drains")), _bb_esc(qn), _bb_muted(_tr("ui.fight.linh_luc_from")), tgt_bb]
		"soul":
			var qi_raw: String = _amount(float(v[1]) if v.size() > 1 else 0.0)
			return "%s %s: %s %s, [b][color=#1F5498]−%s[/color][/b] %s" % [_bb_name(_tr("ui.fight.soul_hit_on")), tgt_bb, _bb_dmg("−" + dealt_raw), _bb_muted(_tr("ui.fight.health")), _bb_esc(qi_raw), _bb_muted(_tr("ui.fight.linh_luc"))]
		"reflect":
			return "%s %s %s %s %s" % [who_bb, _bb_muted(_tr("ui.fight.reflects")), _bb_dmg(dealt_raw), _bb_muted(_tr("ui.fight.back_at")), tgt_bb]
		"return":
			return "%s %s %s:\u00a0%s" % [who_bb, _bb_muted(_tr("ui.fight.strikes_back_at_2")), tgt_bb, _bb_dmg(dealt_raw)]
		"step":
			return "%s: %s %s [b][color=#6E4600]%s[/color][/b]" % [who_bb, _bb_name(art_raw), _bb_muted(_tr("ui.fight.reaches_step_2")), _bb_esc(n_raw)]
		"empower":
			return "%s: %s [b][color=#8A5A10]◆ %s[/color][/b]" % [who_bb, _bb_name(art_raw), _bb_esc(_tr("ui.fight.empowered_2"))]
		"feed":
			var from_nm: String = _slot_art(side, int(v[0]) if v.size() > 0 else -1)
			var to_nm: String = _slot_art(side, int(v[1]) if v.size() > 1 else -1)
			var sec_s: String = "%.1f" % ((float(v[2]) if v.size() > 2 else 0.0) / 1000.0)
			return "%s: %s %s %s [b][color=#245C8C]−%s\u00a0s[/color][/b]" % [who_bb, _bb_name(from_nm), _bb_muted(_tr("ui.fight.feeds")), _bb_name(to_nm), _bb_esc(sec_s)]
		"stacks":
			var is_buff: bool = v.size() > 2 and float(v[2]) > 0.5
			var skind: String = _tr("ui.fight.buff_2") if is_buff else _tr("ui.fight.debuff_2")
			var sc: String = ("1B5A8C" if _colourblind else "1E6B3A") if is_buff else ("A34000" if _colourblind else "8C2318")
			return "%s: [b][color=#%s]+%s[/color][/b] %s %s %s %s" % [who_bb, sc, _bb_esc(n_raw), _bb_name(id_raw), _bb_muted(skind), _bb_muted(_tr("ui.fight.on_4")), tgt_bb]
		"status":
			var st_hex: String = "A34000" if _colourblind else "8C2318"
			return "%s: %s [b][color=#%s]×%s[/color][/b] %s %s" % [who_bb, _bb_name(id_raw), st_hex, _bb_esc(n_raw), _bb_muted(_tr("ui.fight.on_4")), tgt_bb]
		"cleanse":
			var cl_hex: String = "1B5A8C" if _colourblind else "1E6B3A"
			return "%s %s [b][color=#%s]%s[/color][/b] %s" % [who_bb, _bb_muted(_tr("ui.fight.cleanses")), cl_hex, _bb_esc(n_raw), _bb_muted(_tr("ui.fight.stacks"))]
		"effect":
			var en: String = str(_effect_info(side, str(r.art)).name)
			return "%s: %s %s" % [who_bb, _bb_name(en), _bb_muted(_tr("ui.fight.fires_2"))]
		"bank":
			var bn: String = str(_effect_info(side, str(r.art)).name)
			var bv: String = HudReadouts.stones_text(float(v[0]) if v.size() > 0 else 0.0)
			return "%s: %s %s [b][color=#6E4600]%s[/color][/b]" % [who_bb, _bb_name(bn), _bb_muted(_tr("ui.fight.stores_2")), _bb_esc(bv)]
		"cull":
			var cu_hex: String = "8F3500" if _colourblind else "84191B"
			return "%s [b][color=#%s]%s[/color][/b]" % [who_bb, cu_hex, _bb_esc(_tr("ui.fight.culls_2"))]
		"down":
			var dn_hex: String = "8F3500" if _colourblind else "84191B"
			return "%s [b][color=#%s]%s[/color][/b]" % [who_bb, dn_hex, _bb_esc(_tr("ui.fight.is_down_2"))]
		"overload":
			var ovc: String = (CB_OVERLOAD_PAPER if _colourblind else Color("#84191B")).to_html(false)
			return "[b][color=#%s][!] %s: %s[/color][/b]" % [ovc, _bb_esc(_who(side)), _bb_esc(str(r.get("text", _tr("alert.swarm_overload.title"))))]
		"talisman":
			return "%s %s %s" % [who_bb, _bb_muted(_tr("ui.fight.triggers_2")), _bb_name(art_raw)]
		"heal", "heal_restored":
			var hamt_bb: float = float(r.get("amount", float(v[0]) if v.size() > 0 else 0.0))
			return "%s %s %s %s" % [who_bb, _bb_muted(_tr("ui.fight.restores")), _bb_dmg("+" + _amount(hamt_bb), true), _bb_muted(_tr("ui.fight.health"))]
	var plain: String = _line(r)
	var body: String = plain.substr(7) if plain.length() > 7 else plain
	return "[color=#%s]%s[/color]" % [_side_paper(side).to_html(false), _bb_esc(body)]


func _entry_bbcode(e: Dictionary, mark_bb: String) -> String:
	var rows: Array = _state.log
	var side: String = str(e.side)
	var who_bb: String = _bb_who(side)
	var art_raw: String = _art_name(side, str(e.art))
	var dealt_raw: String = _amount(float(e.total))
	if str(e.kind) == "art":
		if int(e.hits) > 1:
			return "%s%s [color=#7A6240]◈[/color] %s:\u00a0%s %s" % [mark_bb, who_bb, _bb_name(art_raw), _bb_dmg(dealt_raw), _bb_muted(_tr("ui.fight.in_hits_2", {"p0": int(e.hits)}))]
		if int(e.hits) == 1:
			return "%s%s [color=#7A6240]◈[/color] %s:\u00a0%s" % [mark_bb, who_bb, _bb_name(art_raw), _bb_dmg(dealt_raw)]
		return "%s%s [color=#7A6240]◈[/color] %s" % [mark_bb, who_bb, _bb_name(art_raw)]
	if int(e.count) > 1:
		if FightLog.DEALT_AT.has(str(e.kind)):
			var nm: String = (_hit_kind_name(str(e.hit_kind)) if str(e.art) == "" else art_raw) if str(e.kind) == "hit" else _pretty(str(e.art))
			return "%s%s: %s %s, %s %s" % [mark_bb, who_bb, _bb_name(nm), _bb_muted("×%d" % int(e.count)), _bb_dmg(dealt_raw), _bb_muted(_tr("ui.fight.total_2"))]
		return "%s%s  %s" % [mark_bb, _line_bbcode(rows[int(e.rows[0])]), _bb_muted("×%d" % int(e.count))]
	return "%s%s" % [mark_bb, _line_bbcode(rows[int(e.rows[0])])]


func _pulse_bbcode(e: Dictionary, mark_bb: String) -> String:
	var parts: PackedStringArray = []
	for side in ["A", "B"]:
		if not bool(_log_opts.sides.get(side, true)):
			continue
		var s: Dictionary = e.sides[side]
		var arts: PackedStringArray = []
		for id in s.arts:
			arts.append(_bb_name(_art_name(side, str(id))) + (_bb_muted(" ×%d" % int(s.arts[id])) if int(s.arts[id]) > 1 else ""))
		var arts_bb: String = ", ".join(arts) if not arts.is_empty() else _bb_muted(_tr("ui.fight.no_art_fired"))
		var by_type: PackedStringArray = []
		for label in s.dealt:
			by_type.append("%s %s" % [_type_name(str(label)), _amount(float(s.dealt[label]))])
		var hp_s: String = _amount(maxf(0.0, float(s.hp))) if bool(s.seen) else "?"
		var qi_s: String = _amount(maxf(0.0, float(s.qi))) if bool(s.seen) else "?"
		var after_bb: String = _bb_muted("· %s %s %s, %s %s" % [_tr("ui.fight.after"), hp_s, _tr("ui.fight.health"), qi_s, _tr("ui.fight.linh_luc")])
		if not by_type.is_empty():
			parts.append("%s: %s · %s %s %s %s" % [_bb_who(side), arts_bb, _bb_muted(_tr("ui.fight.dealt")), _bb_dmg(_amount(float(s.total))), _bb_muted("(%s)" % ", ".join(by_type)), after_bb])
		else:
			parts.append("%s: %s %s" % [_bb_who(side), arts_bb, after_bb])
	return "%s%s" % [mark_bb, "  [color=#786A56]│[/color]  ".join(parts)]


## Rebuilds the log's lines when the rows shown, the mode, a filter, an expansion or the ending changed.
func _render_log() -> void:
	var rows: Array = _state.log
	var art_key: String = "%s:%s" % [str(_art_filter.get("side", "")), str(_art_filter.get("art_id", ""))]
	var key: String = "%d|%s|%s|%s|%s|%s|%s" % [rows.size(), _log_mode, str(_log_opts.sides), str(_log_opts.groups),
		str(_expanded.keys()), str(ended()), art_key]
	if key == _log_key:
		return
	_log_key = key
	var lines: Array = []
	_line_entries = {}
	var result_colour: Color = Color.from_string(str(_cfg.get("log", {}).get("result_color", "#84191B")), Color("#84191B"))
	var full_colour: Color = Color.from_string(str(_cfg.get("log", {}).get("full_color", "#2B2118")), Color("#2B2118"))
	if ended():
		var res_plain: String = _result_line()
		lines.append({
			"id": "result",
			"text": res_plain,
			"color": result_colour,
			"time": "",
			"bbcode": _result_bbcode(res_plain),
			"side_accent": Color("#84191B"),
			"is_result": true,
		})
	if _is_blind_fight():
		var blind_plain: String = _tr("ui.fight.blind_encounter_fight_preparation_talismans")
		lines.append({
			"id": "blind_notice",
			"text": blind_plain,
			"color": Color("#6E4600"),
			"bg": Color("#E6D7B6", 0.65),
			"time": "",
			"side_accent": Color("#8A6D3B"),
			"bbcode": "[color=#5C3B00][b]%s[/b] %s[/color]" % [_bb_esc(_tr("ui.fight.blind_encounter")), _bb_esc(_tr("ui.fight.fight_preparation_talismans_are_off_blind_pr"))],
		})
	var overload_colour: Color = Color("#84191B") if not _colourblind else CB_OVERLOAD_PAPER
	var overload_idx: int = 0
	if _art_filter.is_empty():
		for ov in FightLog.overload_rows(_fight):
			if FightLog.passes(ov, _log_opts):
				var oid: String = "ov:%d" % overload_idx
				_line_entries[oid] = ov
				lines.append({
					"id": oid,
					"text": "  " + _line(ov),
					"color": overload_colour,
					"time": "%.1f" % (float(ov.t_ms) / 1000.0),
					"side_accent": overload_colour,
					"bbcode": _line_bbcode(ov),
				})
			overload_idx += 1
	var entries: Array = FightLog.summary(rows, _log_opts) if _log_mode == "summary" else FightLog.full(rows, _log_opts, _type_of())
	if not _art_filter.is_empty():
		entries = entries.filter(func(e): return _entry_matches_art_filter(e, rows))
	var prefix: String = "s:" if _log_mode == "summary" else "f:"
	for k in range(entries.size() - 1, -1, -1):   # newest at the top
		var e: Dictionary = entries[k]
		var id: String = prefix + str(e.id)
		_line_entries[id] = e
		var open: bool = _expanded.has(id)
		var mark: String = "  "
		var mark_bb: String = ""
		if _expandable(e):
			mark = "▾ " if open else "▸ "
			mark_bb = "[color=#6A5C4A]%s[/color]" % ("▾ " if open else "▸ ")
		var text: String = _pulse_text(e) if _log_mode == "full" else _entry_text(e)
		var colour: Color = _side_paper(str(e.side)) if _log_mode == "summary" else full_colour
		var t_val: float = float(e.t_ms) if _log_mode == "full" else float(e.t_last)
		var bb: String = _pulse_bbcode(e, mark_bb) if _log_mode == "full" else _entry_bbcode(e, mark_bb)
		var accent: Color = Color(LOG_EMPTY_INK, 0.45) if _log_mode == "full" else _log_side_accent(str(e.side))
		lines.append({
			"id": id,
			"text": mark + text,
			"color": colour,
			"time": "%.1f" % (t_val / 1000.0),
			"side_accent": accent,
			"bbcode": bb,
		})
		if open:
			for child in _expansion(e):
				var ch_side: String = str(child.side)
				var ch_plain: String = str(child.text)
				var ch_row: int = int(child.row)
				var ch_time: String = ""
				var ch_bb: String = _bb_muted(ch_plain)
				if ch_row >= 0 and ch_row < rows.size() and ch_plain.length() > 7 and ch_plain.substr(5, 2) == "  ":
					ch_time = "%.1f" % (float(rows[ch_row].t_ms) / 1000.0)
					ch_bb = _line_bbcode(rows[ch_row])
				lines.append({
					"id": "%s>%d" % [id, ch_row],
					"text": "      " + ch_plain,
					"color": _side_paper(ch_side).lightened(0.15),
					"time": ch_time,
					"side_accent": Color(_log_side_accent(ch_side), 0.42),
					"bbcode": ch_bb,
					"indent": true,
				})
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
			var tpl: String = _tr("ui.fight.before_defence_dealt_at_health_the_defence_s")
			out.append({"row": int(i), "side": str(r.side), "text": tpl.format({"before": _amount(float(v[0]) if v.size() > 0 else 0.0),
				"dealt": _amount(FightLog.dealt(r)), "target": _who(FightPlayback.foe_of(str(r.side))),
				"hp": _amount(float(v[2]) if v.size() > 2 else 0.0)})})
		return out
	for k in range(idx.size() - 1, -1, -1):
		var r2: Dictionary = rows[int(idx[k])]
		out.append({"row": int(idx[k]), "side": str(r2.side), "text": _line(r2)})
	return out


## Clicking or pressing Enter on a line pauses playback, toggles inline expansion, and opens the styled Hit Breakdown for hit entries.
func _on_line_activated(id: String) -> void:
	_playing = false
	var base: String = id.get_slice(">", 0)
	var opened_now: bool = false
	var is_child: bool = id.contains(">")
	if _line_entries.has(base) and _expandable(_line_entries[base]):
		if is_child:
			opened_now = true
		elif _expanded.has(base):
			_expanded.erase(base)
		else:
			_expanded[base] = true
			opened_now = true
	var hit_row: Dictionary = _hit_row_for_activation(base, id)
	if opened_now and not hit_row.is_empty():
		open_hit_breakdown(hit_row)
	elif not is_child and not opened_now and _breakdown_open:
		close_hit_breakdown()
	_render()
	_log.select_id(base)


## Returns the active art filter ({side, art_id, art_name}), or {} when unfiltered.
func art_filter() -> Dictionary:
	return _art_filter.duplicate()


## Toggles filtering the Fight Log to [param side]'s art [param art_id]; clicking the active art clears the filter.
func toggle_art_filter(side: String, art_id: String, art_name: String = "") -> void:
	if str(_art_filter.get("side", "")) == side and str(_art_filter.get("art_id", "")) == art_id:
		clear_art_filter()
		return
	var disp: String = art_name if art_name != "" else _art_name(side, art_id)
	_art_filter = {"side": side, "art_id": art_id, "art_name": disp}
	_art_filter_label.text = _tr("ui.fight.showing_only", {"p0": disp})
	_art_filter_banner.visible = true
	_sync_art_slot_selection()
	_log_key = ""
	if _pb != null:
		_render_log()


## Clears the active Fight Log art filter, hides the filter banner, and clears slot selection outlines.
func clear_art_filter() -> void:
	_art_filter = {}
	_art_filter_banner.visible = false
	_sync_art_slot_selection()
	_log_key = ""
	if _pb != null:
		_render_log()


func _sync_art_slot_selection() -> void:
	var f_side: String = str(_art_filter.get("side", ""))
	var f_art: String = str(_art_filter.get("art_id", ""))
	for side in ["A", "B"]:
		if not _cols.has(side):
			continue
		for raw_s in Array(_cols[side].get("slots", [])):
			var slot: FightSlot = raw_s as FightSlot
			if slot == null:
				continue
			var match_on: bool = f_side == side and f_art != "" and str(slot.get_meta(&"art_id", "")) == f_art
			slot.set_selected(match_on)


func _row_matches_art_filter(r: Dictionary) -> bool:
	if _art_filter.is_empty():
		return true
	var f_side: String = str(_art_filter.get("side", ""))
	var f_art: String = str(_art_filter.get("art_id", ""))
	var r_side: String = str(r.get("side", ""))
	var r_from: String = str(r.get("from", ""))
	var r_art: String = str(r.get("art_id", r.get("art", "")))
	var r_src: String = str(r.get("src", ""))
	if r_side == f_side:
		if r_art == f_art or r_src == f_art:
			return true
		var r_kind: String = str(r.get("kind", ""))
		if r_kind in ["effect", "bank"]:
			var einfo: Dictionary = _effect_info(r_side, r_art)
			if str(einfo.get("art_id", "")) == f_art:
				return true
		elif r_kind == "feed":
			var info: Dictionary = _fight.a if r_side == "A" else _fight.b
			var arts: Array = Array(info.get("arts", []))
			var v: Array = Array(r.get("values", []))
			for si in [int(v[0]) if v.size() > 0 else -1, int(v[1]) if v.size() > 1 else -1]:
				if si >= 0 and si < arts.size() and str(arts[si].get("id", "")) == f_art:
					return true
	if r_from == f_side and r_art == f_art:
		return true
	return false


func _entry_matches_art_filter(e: Dictionary, rows: Array) -> bool:
	if _art_filter.is_empty():
		return true
	for raw_idx in Array(e.get("rows", [])):
		var idx: int = int(raw_idx)
		if idx >= 0 and idx < rows.size() and _row_matches_art_filter(rows[idx]):
			return true
	return false


func _hit_row_for_activation(base: String, id: String) -> Dictionary:
	if _state.is_empty() or not _line_entries.has(base):
		return {}
	var rows: Array = Array(_state.get("log", []))
	if id.contains(">"):
		var r_idx: int = int(id.get_slice(">", 1))
		if r_idx >= 0 and r_idx < rows.size():
			var cr: Dictionary = rows[r_idx]
			if str(cr.get("kind", "")) in ["hit", "defend"]:
				return cr
		return {}
	var e: Dictionary = _line_entries[base]
	var ekind: String = str(e.get("kind", ""))
	if ekind == "hit" or (ekind == "art" and int(e.get("hits", 0)) > 0):
		for raw_idx in Array(e.get("rows", [])):
			var idx: int = int(raw_idx)
			if idx >= 0 and idx < rows.size() and str(rows[idx].get("kind", "")) in ["hit", "defend"]:
				return rows[idx]
	return {}


## Opens the styled Hit Breakdown panel (Carved Rosewood & Brass header + Xuan Parchment 2-column step breakdown) for [param row].
func open_hit_breakdown(row: Dictionary) -> void:
	if row.is_empty():
		return
	_breakdown_row = row.duplicate(true)
	_rebuild_hit_breakdown()
	_breakdown_open = true
	_breakdown_panel.visible = true


## Closes the styled Hit Breakdown panel.
func close_hit_breakdown() -> void:
	_breakdown_open = false
	_breakdown_panel.visible = false
	_breakdown_row = {}


## True while the Hit Breakdown panel is open.
func is_hit_breakdown_open() -> bool:
	return _breakdown_open


## Returns the Hit Breakdown PanelContainer (for tests and inspection).
func hit_breakdown_panel() -> PanelContainer:
	return _breakdown_panel


func _rebuild_hit_breakdown() -> void:
	for c in _breakdown_panel.get_children():
		_breakdown_panel.remove_child(c)
		c.queue_free()
	var r: Dictionary = _breakdown_row
	var is_defend: bool = r.has("from") and r.has("raw")
	var att_side: String = str(r.get("from", r.get("side", "A")))
	var def_side: String = str(r.get("side", FightPlayback.foe_of(att_side))) if is_defend else (
		str(r.get("other", "")) if str(r.get("other", "")) in ["A", "B"] else FightPlayback.foe_of(att_side))
	var art_id: String = str(r.get("art_id", r.get("art", "")))
	var art_label: String = _art_name(att_side, art_id) if art_id != "" else _hit_kind_name(str(r.get("hit_kind", "")))
	var def_name: String = _who(def_side)
	var t_ms: float = float(r.get("t_ms", r.get("t", 0.0)))
	var dtype_label: String = _type_name(_row_dtype(r))
	var v: Array = Array(r.get("values", []))
	var raw_in: float = float(r.get("raw", float(v[0]) if v.size() > 0 else 0.0))
	var ward_sh: float = float(r.get("ward_sh", 0.0))
	var body_sh: float = float(r.get("body", 0.0))
	var hp_lost: float = float(r.get("hp", FightLog.dealt(r))) if is_defend else FightLog.dealt(r)
	var stopped: float = maxf(0.0, raw_in - ward_sh - body_sh - hp_lost)
	var drain: float = float(r.get("drain", 0.0))
	var has_shields: bool = is_defend or r.has("ward_sh") or r.has("body")
	var has_drain: bool = is_defend or r.has("drain")
	var def_hp: float = float(v[2]) if (not is_defend and v.size() > 2) else -1.0

	var outer_col := VBoxContainer.new()
	outer_col.name = "HitBreakdownRoot"
	outer_col.add_theme_constant_override("separation", 0)
	_breakdown_panel.add_child(outer_col)

	# Carved Rosewood header strip with 2 px antique-brass bottom trim
	var hdr := PanelContainer.new()
	hdr.name = "HitBreakdownHeader"
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = BREAKDOWN_HEADER_BG
	hsb.border_color = BREAKDOWN_BRASS
	hsb.border_width_top = 0
	hsb.border_width_left = 0
	hsb.border_width_right = 0
	hsb.border_width_bottom = 2
	hsb.content_margin_left = 14
	hsb.content_margin_right = 10
	hsb.content_margin_top = 10
	hsb.content_margin_bottom = 10
	hdr.add_theme_stylebox_override(&"panel", hsb)
	outer_col.add_child(hdr)

	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 10)
	hdr.add_child(hrow)

	var htitles := VBoxContainer.new()
	htitles.add_theme_constant_override("separation", 2)
	htitles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hrow.add_child(htitles)

	var title_lbl := Label.new()
	title_lbl.name = "HitBreakdownTitle"
	title_lbl.text = "%s → %s" % [art_label, def_name]
	title_lbl.theme_type_variation = &"HeadingLabel"
	title_lbl.add_theme_font_size_override("font_size", 19)
	title_lbl.add_theme_color_override("font_color", BREAKDOWN_TITLE)
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	htitles.add_child(title_lbl)

	var sub_lbl := Label.new()
	sub_lbl.name = "HitBreakdownSubtitle"
	sub_lbl.text = "%.2f\u00a0s · %s %s" % [t_ms / 1000.0, dtype_label, _tr("ui.fight.damage")]
	sub_lbl.add_theme_font_size_override("font_size", 12)
	sub_lbl.add_theme_color_override("font_color", BREAKDOWN_SUBTITLE)
	htitles.add_child(sub_lbl)

	var close_btn := Button.new()
	close_btn.name = "HitBreakdownCloseBtn"
	close_btn.text = "×"
	close_btn.accessibility_name = _tr("ui.fight.close_hit_breakdown")
	close_btn.custom_minimum_size = Vector2(32, 32)
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	close_btn.add_theme_font_size_override("font_size", 18)
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color("#2C1C13")
	csb.border_color = Color("#8A6D3B")
	csb.set_border_width_all(1)
	csb.set_corner_radius_all(3)
	var chov := csb.duplicate() as StyleBoxFlat
	chov.bg_color = Color("#3D271B")
	chov.border_color = BREAKDOWN_BRASS
	close_btn.add_theme_stylebox_override(&"normal", csb)
	close_btn.add_theme_stylebox_override(&"hover", chov)
	close_btn.add_theme_stylebox_override(&"pressed", csb)
	for ck in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"]:
		close_btn.add_theme_color_override(ck, BREAKDOWN_TITLE)
	TooltipLayer.set_tip(close_btn, _tr("ui.fight.close_hit_breakdown_esc"))
	close_btn.pressed.connect(close_hit_breakdown)
	hrow.add_child(close_btn)

	# Xuan Parchment body with 2-column structured step rows
	var body := PanelContainer.new()
	body.name = "HitBreakdownBody"
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = BREAKDOWN_BODY_BG
	bsb.set_border_width_all(0)
	bsb.corner_radius_bottom_left = 2
	bsb.corner_radius_bottom_right = 2
	bsb.content_margin_left = 14
	bsb.content_margin_right = 14
	bsb.content_margin_top = 10
	bsb.content_margin_bottom = 12
	body.add_theme_stylebox_override(&"panel", bsb)
	outer_col.add_child(body)

	var rows_box := VBoxContainer.new()
	rows_box.name = "HitBreakdownRows"
	rows_box.add_theme_constant_override("separation", 6)
	body.add_child(rows_box)

	var add_step := func(desc: String, val: String, col: Color = BREAKDOWN_INK, fs: int = 13, val_col: Variant = null, row_name: String = "") -> void:
		var line := HBoxContainer.new()
		if row_name != "":
			line.name = row_name
		line.add_theme_constant_override("separation", 12)
		var l := Label.new()
		l.text = desc
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_font_size_override("font_size", fs)
		l.add_theme_color_override("font_color", col)
		if row_name == "HitBreakdownTotalRow":
			l.theme_type_variation = &"RowLabel"
			l.add_theme_font_size_override("font_size", fs)
			l.add_theme_color_override("font_color", col)
		line.add_child(l)
		var rv := Label.new()
		rv.text = val
		rv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		rv.size_flags_horizontal = Control.SIZE_SHRINK_END
		rv.add_theme_font_size_override("font_size", fs)
		rv.add_theme_color_override("font_color", val_col as Color if val_col is Color else col)
		if row_name == "HitBreakdownTotalRow":
			rv.theme_type_variation = &"RowLabel"
			rv.add_theme_font_size_override("font_size", fs)
			rv.add_theme_color_override("font_color", val_col as Color if val_col is Color else col)
		line.add_child(rv)
		rows_box.add_child(line)

	var add_div := func(h: float = 1.0, col: Color = BREAKDOWN_DIVIDER) -> void:
		var d := ColorRect.new()
		d.color = col
		d.custom_minimum_size = Vector2(0, h)
		d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rows_box.add_child(d)

	add_step.call(_tr("ui.fight.incoming_after_offence_and_crit"), _amount(raw_in))
	add_div.call()
	add_step.call(_tr("ui.fight.stopped_by_resistance_and_block"), "−%s" % _amount(stopped))
	if has_shields:
		add_div.call()
		add_step.call(_tr("ui.fight.soaked_by_ward_shields"), "−%s" % _amount(ward_sh))
		add_div.call()
		add_step.call(_tr("ui.fight.soaked_by_the_body_shield"), "−%s" % _amount(body_sh))
	add_div.call(1.5, Color(0.541, 0.451, 0.333, 0.72))
	var loss_col: Color = Color("#8F3500") if _colourblind else Color("#84191B")
	add_step.call(_tr("ui.fight.health_lost"), _amount(hp_lost), BREAKDOWN_INK, 14, loss_col, "HitBreakdownTotalRow")
	if has_drain:
		add_div.call()
		add_step.call(_tr("ui.fight.linh_luc_paid_to_the_ward_drain"), _amount(drain), BREAKDOWN_MUTED, 12)
	if def_hp >= 0.0:
		add_div.call()
		add_step.call(_tr("ui.fight.health_after_hit", {"p0": def_name}), _amount(def_hp), BREAKDOWN_MUTED, 12)
	if not has_shields:
		var note_lbl := Label.new()
		note_lbl.name = "HitBreakdownNote"
		note_lbl.text = _tr("ui.fight.detailed_ward_and_body_shield_splits_are_not")
		note_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note_lbl.add_theme_font_size_override("font_size", 11)
		note_lbl.add_theme_color_override("font_color", BREAKDOWN_MUTED)
		rows_box.add_child(note_lbl)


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
	_filter_button(seg, "summary", _tr("ui.fight.summary"), _tr("ui.fight.one_line_per_event_repeats_fold_click_a_line"), group)
	_filter_button(seg, "full", _tr("ui.fight.full"), _tr("ui.fight.one_line_per_pulse_arts_damage_by_type_healt"), group)
	var flow := HFlowContainer.new()   # the filters: light chips by side and by kind (interaction-patterns.md)
	flow.name = "LogFilterFlow"
	flow.add_theme_constant_override("h_separation", 3)
	flow.add_theme_constant_override("v_separation", 4)
	parent.add_child(flow)
	var show := Label.new()
	show.text = _tr("ui.fight.show")
	show.theme_type_variation = &"RowLabel"
	show.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	flow.add_child(show)
	_log_show_lbl = show
	_filter_button(flow, "A", _tr("ui.fight.you"), _tr("ui.fight.show_your_lines"), null)
	_filter_button(flow, "B", _tr("ui.fight.foe"), _tr("ui.fight.show_the_foe_s_lines"), null)
	var names := {"damage": _tr("ui.fight.damage_2"), "arts": _tr("ui.fight.arts"), "companions": _tr("ui.fight.companions"), "stacks": _tr("ui.fight.stacks_2"), "status": _tr("ui.fight.status"),
		"feeds": _tr("ui.fight.feeds_2"), "qi": _tr("ui.fight.linh_luc_2")}
	for g in FightLog.FILTER_GROUPS:
		_filter_button(flow, g, str(names[g]), _tr("ui.fight.show_or_hide_lines", {"kind": str(names[g]).to_lower()}), null)


func _filter_button(flow: Control, key: String, text: String, tip: String, grp: ButtonGroup) -> void:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_group = grp
	b.button_pressed = key != "full"
	b.custom_minimum_size = Vector2(32, 32)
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


## A calm parchment chip (a filter) or part of the mode switch: active filters render as refined warm espresso-sepia
## chips with subtle antique-brass rim and warm ivory text; inactive filters render as solid pale parchment with
## WCAG AA ink and border (no alpha dimming).
func _chip_style(b: Button, mode: bool) -> void:
	var ink := Color("#4A3D2F")
	var ivory := Color("#F4EEDB")
	var brass := Color("#B08D57")
	var hpad: int = 8 if mode else 5
	var mk := func(bg: Color, border: Color) -> StyleBoxFlat:
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg
		sb.border_color = border
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(0 if mode else 3)
		sb.content_margin_left = hpad
		sb.content_margin_right = hpad
		sb.content_margin_top = 4
		sb.content_margin_bottom = 4
		return sb
	var off: Color = Color("#E6DEC8")
	var off_edge: Color = Color("#7A5C38")
	var on: Color = Color("#5E4316") if mode else Color("#4A3828")
	var on_edge: Color = brass
	b.add_theme_stylebox_override(&"normal", mk.call(off, off_edge))
	b.add_theme_stylebox_override(&"hover", mk.call(off.lightened(0.05), Color("#5E4316")))
	b.add_theme_stylebox_override(&"pressed", mk.call(on, on_edge))
	b.add_theme_stylebox_override(&"hover_pressed", mk.call(on.lightened(0.08), brass.lightened(0.12)))
	for k: StringName in [&"font_color", &"font_hover_color", &"font_focus_color"]:
		b.add_theme_color_override(k, ink)
	for k: StringName in [&"font_pressed_color", &"font_hover_pressed_color"]:
		b.add_theme_color_override(k, ivory)


## Keeps inactive filter chips at full opacity so solid parchment + ink stay >= 4.5:1 WCAG AA.
func _dim_off(b: Button) -> void:
	if b.button_group == null:
		b.modulate.a = 1.0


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
	return _tr("ui.fight.a_companion") if kind == "companion" else _tr("ui.fight.a_basic_attack")


## The art in [param side]'s slot [param i] (feeds name slots).
func _slot_art(side: String, i: int) -> String:
	var arts: Array = Array((_fight.a if side == "A" else _fight.b).get("arts", []))
	if i >= 0 and i < arts.size():
		return _art_name(side, str(arts[i].id))
	return _tr("ui.fight.slot").format({"n": i + 1})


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
		if float(g.sum) > 0.0:
			continue   # positive damage now renders smoothly via FloatNumOverlay above the struck Health bar
		var col_t: Dictionary = _cols[str(g.target)]
		var bar: Control = col_t.hp as Control
		var lane: Control = col_t.get("callout_lane", null) as Control
		var bar_grect: Rect2 = bar.get_global_rect()
		var rect: Rect2 = Rect2(bar_grect.position - _overlay.global_position, bar_grect.size)
		var lane_rect: Rect2 = Rect2(lane.get_global_rect().position - _overlay.global_position, lane.get_global_rect().size) if lane != null else rect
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
		# Docked cleanly in CalloutLane on the Name row beside the fighter's name (never overlapping Name or Health bar)
		var mirrored: bool = str(g.target) == "B"
		var px_raw: float = lane_rect.position.x if mirrored else lane_rect.end.x - pw
		var min_px: float = minf(lane_rect.position.x, rect.position.x)
		var max_px: float = maxf(min_px, maxf(lane_rect.end.x, rect.end.x) - pw)
		var px: float = clampf(px_raw, min_px, max_px)
		var rise: float = 0.0 if (ended() or _effective_reduced_motion()) else share * 2.0
		var plate_top: float = (lane_rect.position.y + (lane_rect.size.y - ph) * 0.5 - rise) if lane != null else (rect.position.y - 3.0 - rise - ph)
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
		if kind == "pb_start" and v.size() > 1 and float(v[1]) > 0.0:
			var hp_blood: float = float(v[1])
			var s_side: String = str(r.side)
			if _cols.has(s_side) and _cols[s_side].has("hp"):
				var col_b: Dictionary = _cols[s_side]
				var bar_b: Control = col_b.hp as Control
				var lane_b: Control = col_b.get("callout_lane", null) as Control
				var rect_b: Rect2 = Rect2(bar_b.get_global_rect().position - _overlay.global_position, bar_b.get_global_rect().size)
				var lrect_b: Rect2 = Rect2(lane_b.get_global_rect().position - _overlay.global_position, lane_b.get_global_rect().size) if lane_b != null else rect_b
				var share_b: float = clampf(age / recent_ms, 0.0, 1.0)
				var alpha_b: float = 1.0 if ended() else clampf(1.0 - maxf(0.0, share_b - 0.78) / 0.22, 0.0, 1.0)
				if alpha_b > 0.02:
					var b_txt: String = "-%s Blood-Essence" % HudReadouts.stones_text(hp_blood)
					var bfs: int = 14
					var btw: float = font.get_string_size(b_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, bfs).x
					var bph: float = font.get_height(bfs) + 4.0
					var bpw: float = btw + 16.0
					var mirrored_b: bool = s_side == "B"
					var bpx_raw: float = lrect_b.position.x if mirrored_b else lrect_b.end.x - bpw
					var bmin_x: float = minf(lrect_b.position.x, rect_b.position.x)
					var bmax_x: float = maxf(bmin_x, maxf(lrect_b.end.x, rect_b.end.x) - bpw)
					var bpx: float = clampf(bpx_raw, bmin_x, bmax_x)
					var brise: float = 0.0 if (ended() or _effective_reduced_motion()) else share_b * 3.0
					var btop: float = (lrect_b.position.y + (lrect_b.size.y - bph) * 0.5 - brise) if lane_b != null else (rect_b.position.y - 3.0 - brise - bph)
					var bplate := Rect2(Vector2(bpx, btop), Vector2(bpw, bph))
					var bat := Vector2(bpx + 8.0, btop + (bph + font.get_ascent(bfs) - font.get_descent(bfs)) * 0.5)
					_plate.bg_color = Color(CALLOUT_BG, 0.95 * alpha_b)
					_plate.border_color = Color(BLOOD_ESSENCE_COLOR, 0.95 * alpha_b)
					_overlay.draw_style_box(_plate, bplate)
					draw_string_outline_on(font, bat, b_txt, bfs, Color(BLOOD_ESSENCE_COLOR, alpha_b))
		if kind == "feed" and age <= link_ms:
			var slots: Array = _cols[str(r.side)].slots
			var i: int = int(v[0]) if v.size() > 0 else -1
			var j: int = int(v[1]) if v.size() > 1 else -1
			if i >= 0 and j >= 0 and i < slots.size() and j < slots.size():
				var a: Vector2 = (slots[i] as Control).get_global_rect().get_center() - _overlay.global_position
				var b: Vector2 = (slots[j] as Control).get_global_rect().get_center() - _overlay.global_position
				var link_a: float = 0.85 if _effective_reduced_motion() else (1.0 - age / link_ms)
				var c2 := Color(0.95, 0.85, 0.4, link_a)
				_overlay.draw_line(a, b, c2, 3.0)
				var dir: Vector2 = (b - a).normalized()
				_overlay.draw_line(b - dir * 14.0, b - dir * 24.0 + dir.orthogonal() * 7.0, c2, 3.0)
				_overlay.draw_line(b - dir * 14.0, b - dir * 24.0 - dir.orthogonal() * 7.0, c2, 3.0)
				draw_string_outline_on(font, b + Vector2(-16, -30), "−%.1f\u00a0s" % ((float(v[2]) if v.size() > 2 else 0.0) / 1000.0), 14, c2)


## Builds the text, colours and font size for one CalloutLane damage or blocked pill.
func _callout_spec(g: Dictionary, alpha: float) -> Dictionary:
	var dealt_sum: float = float(g.sum)
	if dealt_sum > 0.0:
		var prefix: String = _tr("ui.fight.hit") if bool(g.hit) else _tr("ui.fight.tick")
		var c: Color = _hit_colour(g.row).lightened(0.18)
		c.a = alpha
		var hit_edge: Color = CB_DEBUFF if _colourblind else CALLOUT_HIT_BORDER
		return {"text": "%s −%s" % [prefix, HudReadouts.stones_text(dealt_sum)], "text_color": c,
			"bg_color": Color(CALLOUT_BG, 0.94 * alpha), "border_color": Color(hit_edge, 0.95 * alpha),
			"font_size": 16 if bool(g.hit) else 14}
	var blk_edge: Color = CB_BUFF if _colourblind else CALLOUT_BLOCKED_BORDER
	return {"text": _tr("ui.fight.blocked"), "text_color": Color(CALLOUT_BLOCKED_TEXT, alpha),
		"bg_color": Color(CALLOUT_BG, 0.94 * alpha), "border_color": Color(blk_edge, 0.95 * alpha),
		"font_size": 14}


## Draws [param text] with a 5 px dark outline on the combat callout overlay at [param at].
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


## Deterministic FNV-1a-style 32-bit string hash (never uses unseeded RNG).
static func _deterministic_hash(text: String) -> int:
	var h: int = 2166136261
	for i in text.length():
		h = int(((h ^ text.unicode_at(i)) * 16777619) & 0x7FFFFFFF)
	return h


## Resolves the damage type of a combat row for floating numbers and Hit Breakdown subtitles.
func _row_dtype(r: Dictionary) -> String:
	var explicit: String = str(r.get("dtype", "")).strip_edges().to_lower()
	if explicit != "":
		return explicit
	var kind: String = str(r.get("kind", ""))
	if kind == "soul":
		return "soul"
	if kind == "tick":
		var el: String = str(r.get("art", "")).strip_edges().to_lower()
		if el in ["fire", "cold", "lightning", "force", "chaos", "soul", "phys"]:
			return el
		if el == "burn":
			return "fire"
		if el == "frost" or el == "chill" or el == "ice":
			return "cold"
		return el if el != "" else "phys"
	if kind == "reflect" or kind == "return":
		return "phys"
	var att_side: String = str(r.get("from", r.get("side", "A")))
	var info: Dictionary = _fight.get("a" if att_side == "A" else "b", {})
	var aid: String = str(r.get("art_id", r.get("art", "")))
	if str(r.get("hit_kind", "")) == "companion":
		for raw_c in Array(info.get("companions", [])):
			if raw_c is Dictionary:
				var cd: Dictionary = raw_c as Dictionary
				if str(cd.get("id", cd.get("comp_id", ""))) == aid:
					var cdt: String = str(cd.get("dtype", "phys")).to_lower()
					return cdt if cdt != "" else "phys"
		return "phys"
	for art in Array(info.get("arts", [])):
		if art is Dictionary and str(art.get("id", "")) == aid:
			var dt: String = str(art.get("dtype", "phys")).to_lower()
			return dt if dt != "" else "phys"
	return "phys"


## Resolves a crisp high-contrast colour for a floating damage or heal number (respecting colourblind mode).
func _float_color(dtype: String, is_heal: bool) -> Color:
	if is_heal:
		return CB_BUFF if _colourblind else Color.from_string(str(_cfg.get("dtype_colors", {}).get("heal", "#5BD66B")), FLOAT_HEAL_COLOR)
	var dt: String = dtype.to_lower()
	if _colourblind:
		var cb_map := {
			"phys": Color("#F2E6D0"),
			"fire": Color("#FF9428"),
			"cold": Color("#D6F8FF"),
			"ice": Color("#D6F8FF"),
			"lightning": Color("#F0E442"),
			"force": Color("#9AD0EC"),
			"chaos": Color("#F27AD0"),
			"soul": Color("#DDD0FF"),
		}
		return cb_map.get(dt, Color("#F2E6D0"))
	var cols: Dictionary = _cfg.get("dtype_colors", {})
	var raw_hex: String = str(cols.get(dt, _cfg.get("element_colors", {}).get(dt, "#E8DEC8")))
	var c: Color = Color.from_string(raw_hex, Color("#E8DEC8"))
	if c.get_luminance() < 0.25:
		c = c.lightened(0.28)
	return c


## Deterministically computes active floating damage & heal pop-ups at current playback time [member _t].
## Each item: {side, text, color, dtype, is_heal, event_t, amount, p, dy, alpha, x_frac}.
func compute_float_numbers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _pb == null or _state.is_empty():
		return out
	var float_ms: float = maxf(1.0, float(_cfg.get("float_ms", 750.0)))
	var rise_px: float = float(_cfg.get("float_rise_px", 34.0))
	var reduced: bool = _effective_reduced_motion()
	var fast_budget: bool = _speed >= 4.0
	var dmg_groups: Dictionary = {}
	var heal_groups: Dictionary = {}
	var rows: Array = Array(_state.get("log", []))
	for i in range(rows.size() - 1, -1, -1):
		var r: Dictionary = rows[i]
		var ev_t: float = float(r.get("t_ms", r.get("t", 0.0)))
		var age: float = _t - ev_t
		if age < -0.001:
			continue
		if age > float_ms:
			break
		var kind: String = str(r.get("kind", r.get("ev", "")))
		var v: Array = Array(r.get("values", []))
		if kind in ["hit", "tick", "soul", "reflect", "return", "defend"]:
			var dmg: float = 0.0
			var target: String = ""
			if kind == "defend":
				dmg = float(r.get("hp", 0.0)) + float(r.get("body", 0.0)) + float(r.get("ward_sh", 0.0))
				target = str(r.get("side", ""))
			else:
				dmg = FightLog.dealt(r)
				target = FightPlayback.foe_of(str(r.get("side", "A")))
				if kind in ["tick", "soul"] and str(r.get("other", "")) in ["A", "B"]:
					target = str(r.get("other", ""))
			if dmg < 0.5 or not (target in ["A", "B"]):
				continue
			var dtype: String = _row_dtype(r)
			var bkey: String = ("%s|%d" % [target, int(floor(ev_t / 1000.0))]) if fast_budget else ("%s|%s|%d" % [target, dtype, int(floor(ev_t / 100.0))])
			if not dmg_groups.has(bkey):
				dmg_groups[bkey] = {"side": target, "dtype": dtype, "amount": dmg, "big": dmg, "event_t": ev_t, "is_heal": false}
			else:
				var g: Dictionary = dmg_groups[bkey]
				g.amount = float(g.amount) + dmg
				g.event_t = maxf(float(g.event_t), ev_t)
				if dmg > float(g.big):
					g.big = dmg
					g.dtype = dtype
		elif kind in ["heal", "heal_restored"]:
			var amt: float = float(r.get("amount", float(v[0]) if v.size() > 0 else 0.0))
			if amt < 0.5:
				continue
			var htarget: String = str(r.get("other", "")) if str(r.get("other", "")) in ["A", "B"] else str(r.get("side", ""))
			if not (htarget in ["A", "B"]):
				continue
			var hkey: String = "%s|%d" % [htarget, int(floor(ev_t / 100.0))]
			if not heal_groups.has(hkey):
				heal_groups[hkey] = {"side": htarget, "dtype": "heal", "amount": amt, "big": amt, "event_t": ev_t, "is_heal": true}
			else:
				var hg: Dictionary = heal_groups[hkey]
				hg.amount = float(hg.amount) + amt
				hg.event_t = maxf(float(hg.event_t), ev_t)
	var all_groups: Array = []
	for gk in dmg_groups:
		all_groups.append(dmg_groups[gk])
	for hk in heal_groups:
		all_groups.append(heal_groups[hk])
	all_groups.sort_custom(func(a, b): return float(a.event_t) < float(b.event_t) or (is_equal_approx(float(a.event_t), float(b.event_t)) and str(a.side) < str(b.side)))
	for g in all_groups:
		var ev_t2: float = float(g.event_t)
		var age2: float = clampf(_t - ev_t2, 0.0, float_ms)
		var p: float = clampf(age2 / float_ms, 0.0, 1.0)
		var ease_out: float = 1.0 - pow(1.0 - p, 2.0)
		var dy: float = 0.0 if reduced else -rise_px * ease_out
		var alpha: float = clampf(1.0 - pow(p, 1.4), 0.0, 1.0)
		if alpha <= 0.01:
			continue
		var side_s: String = str(g.side)
		var dt_s: String = str(g.dtype)
		var is_h: bool = bool(g.is_heal)
		var hval: int = _deterministic_hash("%s|%d|%s|%s" % [side_s, int(round(ev_t2)), dt_s, "h" if is_h else "d"])
		var x_frac: float = 0.25 + (float(hval % 1001) / 1000.0) * 0.50
		var amt_val: float = float(g.amount)
		var txt: String = ("+%s" % HudReadouts.stones_text(amt_val)) if is_h else ("−%s" % HudReadouts.stones_text(amt_val))
		out.append({
			"side": side_s,
			"text": txt,
			"color": _float_color(dt_s, is_h),
			"dtype": dt_s,
			"is_heal": is_h,
			"event_t": ev_t2,
			"amount": amt_val,
			"p": p,
			"dy": dy,
			"alpha": alpha,
			"x_frac": x_frac,
		})
	return out


func _draw_float_overlay() -> void:
	if _pb == null or _state.is_empty():
		return
	var items: Array[Dictionary] = compute_float_numbers()
	if items.is_empty():
		return
	var font: Font = get_theme_font(&"bold_font", &"RichTextLabel") if has_theme_font(&"bold_font", &"RichTextLabel") else get_theme_default_font()
	if font == null:
		return
	var fs: int = 17
	var fh: float = font.get_height(fs)
	var placed: Dictionary = {"A": [], "B": []}
	for it in items:
		var side_s: String = str(it.side)
		if not _cols.has(side_s) or not _cols[side_s].has("hp"):
			continue
		var bar: Control = _cols[side_s].hp as Control
		var bar_rect: Rect2 = bar.get_global_rect()
		var rect := Rect2(bar_rect.position - _float_overlay.global_position, bar_rect.size)
		if rect.size.x <= 1.0:
			continue
		var txt: String = str(it.text)
		var col: Color = it.color as Color
		var alpha: float = float(it.alpha)
		var dy: float = float(it.dy)
		var tw: float = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var span_left: float = rect.position.x + 2.0
		var span_right: float = rect.end.x - 2.0
		var lane: Control = _cols[side_s].get("callout_lane", null) as Control
		if lane != null:
			var lrect: Rect2 = lane.get_global_rect()
			if lrect.size.x >= tw + 8.0:
				span_left = lrect.position.x - _float_overlay.global_position.x + 4.0
				span_right = span_left + lrect.size.x - 8.0
		var cx: float = lerpf(span_left, span_right, float(it.x_frac))
		var min_x: float = span_left
		var max_x: float = maxf(min_x, span_right - tw)
		var tx: float = clampf(cx - tw * 0.5, min_x, max_x)
		var base_y: float = maxf(fh + 4.0, rect.position.y - 4.0 + dy)
		var box := Rect2(Vector2(tx - 4.0, base_y - fh), Vector2(tw + 8.0, fh + 4.0))
		var side_placed: Array = placed.get(side_s, [])
		for prev_r in side_placed:
			if box.intersects(prev_r as Rect2):
				var pr: Rect2 = prev_r as Rect2
				var right_x: float = pr.end.x + 6.0
				var left_x: float = pr.position.x - tw - 6.0
				if right_x <= max_x:
					tx = right_x
				elif left_x >= min_x:
					tx = left_x
				else:
					base_y -= fh + 2.0
				box = Rect2(Vector2(tx - 4.0, base_y - fh), Vector2(tw + 8.0, fh + 4.0))
		side_placed.append(box)
		placed[side_s] = side_placed
		var pos := Vector2(tx, base_y)
		# Drop shadow + crisp 2 px #140D08 outline + high-contrast bold tabular numeral
		_float_overlay.draw_string(font, pos + Vector2(0.0, 2.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(FLOAT_SHADOW, 0.72 * alpha))
		_float_overlay.draw_string_outline(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(FLOAT_OUTLINE, alpha))
		_float_overlay.draw_string(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col.r, col.g, col.b, alpha))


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


func _is_short_screen() -> bool:
	var h: float = size.y if size.y > 0.0 else get_viewport_rect().size.y
	# Headless default 1152x648 or 0x0 dummy viewports default to desktop (1080p); real game floor is 1280x720.
	return h >= 700.0 and h < float(_cfg.get("band_stack_min_h", 900))


func _chip_px() -> int:
	if _is_short_screen():
		return int(_cfg.get("chip_px_short", 26))
	return int(_cfg.get("chip_px", 32))


func _on_resized() -> void:
	_apply_unit_frame_responsive()
	_overlay.queue_redraw()
	_float_overlay.queue_redraw()


## Updates the symmetric side-by-side Unit Frame portrait and bar sizing when the viewport crosses 1080p <-> 720p.
func _apply_unit_frame_responsive() -> void:
	var short: bool = _is_short_screen()
	var px: int = int(_cfg.get("portrait_px", 120)) if not short else 92
	var hp_h: int = 22 if short else 24
	var shield_h: int = 16 if short else 18
	var qi_h: int = 20 if short else 22
	var lane_h: int = 22 if short else 24
	for side in ["A", "B"]:
		if not _cols.has(side):
			continue
		var col: Dictionary = _cols[side]
		if not col.has("portrait_wrap"):
			continue
		var top_row: HBoxContainer = col.get("header_row") as HBoxContainer
		if top_row != null:
			top_row.add_theme_constant_override("separation", 8 if short else 10)
		var pw: Control = col.get("portrait_wrap") as Control
		if pw != null:
			pw.custom_minimum_size = Vector2(px, px)
		var p_med: Control = col.get("portrait") as Control
		if p_med != null:
			p_med.custom_minimum_size = Vector2(px, px)
		var uinfo: VBoxContainer = col.get("unit_info") as VBoxContainer
		if uinfo != null:
			uinfo.add_theme_constant_override("separation", 3 if short else 4)
		var nm_lbl: Label = col.get("name_lbl") as Label
		if nm_lbl != null:
			if short:
				nm_lbl.add_theme_font_size_override("font_size", 19)
			elif nm_lbl.has_theme_font_size_override("font_size"):
				nm_lbl.remove_theme_font_size_override("font_size")
		var down_lbl: Label = col.get("down") as Label
		if down_lbl != null:
			down_lbl.add_theme_font_size_override("font_size", 15 if short else 18)
		var lane: Control = col.get("callout_lane") as Control
		if lane != null:
			lane.custom_minimum_size = Vector2(0, lane_h)
		var hp_b: FightStatBar = col.get("hp") as FightStatBar
		if hp_b != null:
			hp_b.custom_minimum_size = Vector2(0, hp_h)
		var body_b: FightStatBar = col.get("body") as FightStatBar
		var ward_b: FightStatBar = col.get("ward") as FightStatBar
		var both_sh: bool = body_b != null and ward_b != null and body_b.visible and ward_b.visible
		if body_b != null:
			body_b.custom_minimum_size = Vector2(0, shield_h)
			body_b.title = _tr("ui.fight.body") if both_sh else _tr("ui.fight.body_shield")
			body_b.note = "" if (both_sh or short) else _tr("ui.fight.start")
			body_b.queue_redraw()
		if ward_b != null:
			ward_b.custom_minimum_size = Vector2(0, shield_h)
			ward_b.title = _tr("ui.fight.ward") if both_sh else _tr("ui.fight.ward_shield")
			ward_b.note = "" if (both_sh or short) else _tr("ui.fight.start")
			ward_b.queue_redraw()
		var qi_b: FightStatBar = col.get("qi") as FightStatBar
		if qi_b != null:
			qi_b.custom_minimum_size = Vector2(0, qi_h)
		var cpx: int = _chip_px()
		var csep: int = 4 if short else 6
		for pair_k in [["buffs", "buffs_title"], ["debuffs", "debuffs_title"], ["status", "status_title"]]:
			var flow_c: HFlowContainer = col.get(pair_k[0]) as HFlowContainer
			if flow_c != null:
				flow_c.add_theme_constant_override("h_separation", csep)
				flow_c.add_theme_constant_override("v_separation", csep)
				flow_c.custom_minimum_size = Vector2(0, float(cpx + FightChip.COUNT_BAND_H))
				for ch in flow_c.get_children():
					if ch is FightChip:
						(ch as FightChip).fit_size(cpx)
						(ch as FightChip).queue_redraw()
			var t_lbl: Label = col.get(pair_k[1]) as Label
			if t_lbl != null:
				if short:
					t_lbl.add_theme_font_size_override("font_size", 11)
				elif t_lbl.has_theme_font_size_override("font_size"):
					t_lbl.remove_theme_font_size_override("font_size")


## Builds [param side]'s column from its loadout [param info].
func _build_column(side: String, info: Dictionary) -> void:
	var col: Dictionary = _cols[side]
	var box: VBoxContainer = col.box
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	var mirror: bool = side == "B"
	var short: bool = _is_short_screen()   # 1280x720: everything fits cleanly with >= 280 px bar width
	# Symmetric Unit Frame Header: Portrait beside UnitInfoVBox (Name + CalloutLane / Health / Body & Ward Shields / Linh lực)
	var top := HBoxContainer.new()
	top.name = "FighterHeaderRow"
	top.add_theme_constant_override("separation", 8 if short else 10)
	top.alignment = BoxContainer.ALIGNMENT_END if mirror else BoxContainer.ALIGNMENT_BEGIN
	box.add_child(top)
	col.header_row = top
	var px: int = int(_cfg.get("portrait_px", 120)) if not short else 92
	# the painted portrait in a round brass medallion (the user's pick 2026-11-24, mock-up r5-fight-b2); a person with
	# no portrait shows the placeholder (ui-code.md)
	var ptex: Texture2D = PortraitPicker.texture_for(info.get("portrait", {}))
	var portrait_wrap := Control.new()
	portrait_wrap.name = "PortraitWrap"
	portrait_wrap.custom_minimum_size = Vector2(px, px)
	portrait_wrap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	portrait_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	portrait_wrap.focus_mode = Control.FOCUS_ALL
	portrait_wrap.mouse_filter = Control.MOUSE_FILTER_STOP
	portrait_wrap.accessibility_name = "%s — %s" % [str(info.name), _tr("ui.fight.fighter_dossier")]
	var portrait: Control = Illustrated.medallion(ptex if ptex != null else PlaceholderArt.texture(), float(px))
	portrait.set_anchors_preset(Control.PRESET_FULL_RECT)
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_wrap.add_child(portrait)
	var ring_overlay := Control.new()
	ring_overlay.name = "PortraitRingOverlay"
	ring_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring_overlay.draw.connect(_draw_portrait_ring.bind(portrait_wrap, ring_overlay))
	portrait_wrap.add_child(ring_overlay)
	portrait_wrap.mouse_entered.connect(func():
		portrait_wrap.set_meta(&"hover_portrait", true)
		ring_overlay.queue_redraw())
	portrait_wrap.mouse_exited.connect(func():
		portrait_wrap.set_meta(&"hover_portrait", false)
		ring_overlay.queue_redraw())
	portrait_wrap.focus_entered.connect(ring_overlay.queue_redraw)
	portrait_wrap.focus_exited.connect(ring_overlay.queue_redraw)
	# DOWN indicator overlaid at bottom-center of portrait medallion (0 px column shift; art bible §4 cinnabar plaque)
	var down_pill := PanelContainer.new()
	down_pill.name = "DownPill"
	down_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	down_pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	down_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	down_pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
	down_pill.offset_bottom = -2.0
	var dsb := StyleBoxFlat.new()
	dsb.bg_color = Color("#84191B")
	dsb.border_color = Color("#C9A25A")
	dsb.set_border_width_all(1)
	dsb.set_corner_radius_all(3)
	dsb.content_margin_left = 8
	dsb.content_margin_right = 8
	dsb.content_margin_top = 1
	dsb.content_margin_bottom = 1
	down_pill.add_theme_stylebox_override(&"panel", dsb)
	down_pill.visible = false
	portrait_wrap.add_child(down_pill)
	col.down_pill = down_pill
	col.down = Label.new()
	col.down.theme_type_variation = &"HeadingLabel"
	col.down.add_theme_font_size_override("font_size", 15 if short else 18)
	col.down.add_theme_color_override("font_color", Color("#E8D9B5"))
	col.down.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	down_pill.add_child(col.down)
	# Side-by-side unit info stack: Row 1 Name + CalloutLane, Row 2 Health, Row 3 Body & Ward Shields, Row 4 Linh lực
	var unit_info := VBoxContainer.new()
	unit_info.name = "UnitInfoVBox"
	unit_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	unit_info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	unit_info.add_theme_constant_override("separation", 3 if short else 4)
	var name_row := HBoxContainer.new()
	name_row.name = "NameCalloutRow"
	name_row.add_theme_constant_override("separation", 6)
	unit_info.add_child(name_row)
	var names := VBoxContainer.new()
	names.name = "FighterNames"
	names.size_flags_horizontal = Control.SIZE_SHRINK_END if mirror else Control.SIZE_SHRINK_BEGIN
	names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var nm := Label.new()
	nm.name = "FighterNameLabel"
	nm.text = str(info.name) + ("  " + _tr("ui.fight.you_2") if side == "A" else "")
	nm.theme_type_variation = &"WoodHeading"
	if short:
		nm.add_theme_font_size_override("font_size", 19)
	nm.add_theme_color_override("font_color", _side_colour(side))
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if mirror else HORIZONTAL_ALIGNMENT_LEFT
	nm.mouse_filter = Control.MOUSE_FILTER_STOP
	nm.mouse_entered.connect(func():
		portrait_wrap.set_meta(&"hover_name", true)
		ring_overlay.queue_redraw())
	nm.mouse_exited.connect(func():
		portrait_wrap.set_meta(&"hover_name", false)
		ring_overlay.queue_redraw())
	names.add_child(nm)
	# Dedicated callout lane on the Name row so Blocked / Blood-Essence pills sit beside the name without adding vertical height
	var callout_lane := Control.new()
	callout_lane.name = "CalloutLane"
	callout_lane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	callout_lane.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	callout_lane.custom_minimum_size = Vector2(0, 24 if not short else 22)
	callout_lane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	callout_lane.item_rect_changed.connect(_overlay.queue_redraw)
	if mirror:
		name_row.add_child(callout_lane)
		name_row.add_child(names)
	else:
		name_row.add_child(names)
		name_row.add_child(callout_lane)
	col.callout_lane = callout_lane
	var dossier_side: String = side
	var info_ref: Dictionary = info
	var dossier_tip := func(_at: Vector2) -> Dictionary: return _sheet_tip(dossier_side, info_ref)
	TooltipLayer.set_tip(portrait_wrap, dossier_tip)
	TooltipLayer.set_tip(nm, dossier_tip)
	col.portrait_wrap = portrait_wrap
	col.portrait = portrait
	col.name_lbl = nm
	col.unit_info = unit_info
	# Row 2 — Health bar
	var bc: Dictionary = _cfg.get("bar_colors", {})
	col.hp = _bar(unit_info, _tr("ui.fight.health_2"), str(bc.get("health", "#C04040")), mirror, _tr("ui.fight.health_at_0_this_side_is_down"))
	col.hp.custom_minimum_size = Vector2(0, 24 if not short else 22)
	col.hp.lag_enabled = true
	col.hp.lag_hold_sec = float(_cfg.get("hp_lag_hold_ms", 150)) / 1000.0
	col.hp.lag_drain_sec = float(_cfg.get("hp_lag_drain_ms", 600)) / 1000.0
	col.hp.item_rect_changed.connect(_overlay.queue_redraw)
	col.hp.item_rect_changed.connect(_float_overlay.queue_redraw)
	# Row 3 — Body Shield & Ward Shield side-by-side (hidden when neither shield exists)
	var shield_row := HBoxContainer.new()
	shield_row.name = "ShieldBarsRow"
	shield_row.add_theme_constant_override("separation", 4)
	unit_info.add_child(shield_row)
	var body: float = float(info.get("body_shield", 0.0))
	var ward_total: float = 0.0
	for sh in Array(info.get("shields", [])):
		if not bool(sh.get("body", false)):
			ward_total += float(sh.get("size", 0.0))
	var has_body: bool = body > 0.0
	var has_ward: bool = ward_total > 0.0
	var both_shields: bool = has_body and has_ward
	var shield_h: int = 18 if not short else 16
	var body_bar := _bar(shield_row, _tr("ui.fight.body") if both_shields else _tr("ui.fight.body_shield"), str(bc.get("body", "#B08A5A")), mirror,
		_tr("ui.fight.the_body_shield_sits_over_health_chaos_and_s"))
	body_bar.name = "BodyShieldBar"
	body_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_bar.custom_minimum_size = Vector2(0, shield_h)
	body_bar.note = "" if (both_shields or short) else _tr("ui.fight.start")
	body_bar.visible = has_body
	if has_body:
		var body_max: float = body * float(_pb.max_hp[side])
		body_bar.set_reading(body_max, body_max)
	var ward_bar := _bar(shield_row, _tr("ui.fight.ward") if both_shields else _tr("ui.fight.ward_shield"), str(bc.get("ward", "#7AB8D8")), mirror,
		_tr("ui.fight.ward_shields_in_slot_order_their_soaking_is"))
	ward_bar.name = "WardShieldBar"
	ward_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ward_bar.custom_minimum_size = Vector2(0, shield_h)
	ward_bar.hatched = true
	ward_bar.note = "" if (both_shields or short) else _tr("ui.fight.start")
	ward_bar.visible = has_ward
	if has_ward:
		ward_bar.set_reading(ward_total, ward_total)
	if mirror:
		shield_row.move_child(ward_bar, 0)
	shield_row.visible = body_bar.visible or ward_bar.visible
	col.body = body_bar
	col.ward = ward_bar
	col.shield_row = shield_row
	# Row 4 — Linh lực bar
	col.qi = _bar(unit_info, _tr("ui.fight.linh_luc_2"), str(bc.get("qi", "#1F5498")), mirror,
		_tr("ui.fight.linh_luc_pays_for_arts_and_wards_the_hatched"))
	col.qi.custom_minimum_size = Vector2(0, 22 if not short else 20)
	col.qi.add_theme_color_override(&"text", QI_TEXT)
	if mirror:
		top.add_child(unit_info)
		top.add_child(portrait_wrap)
	else:
		top.add_child(portrait_wrap)
		top.add_child(unit_info)
	# the formation (Formations rule 11; the user's pick 2026-11-24, mock-up r5-fight-b2): the side's formation drawn on
	# its board with the live art slots on its nodes, plain slots under it; the Plain Row is a row of slots
	var dg: Dictionary = info.get("diagram", {})
	var share: float = float(dg.get("share", 1.0))
	var ftitle: String = (_tr("ui.fight.formation", {"p0": str(dg.name), "p1": _tr("ui.fight.laid") if share >= 1.0 else _tr("ui.fight.carried"), "p2": ("%.0f" % (share * 100.0))})) if not dg.is_empty() else (_tr("ui.fight.formation_plain_row"))
	var ftitle_tip: String = (_tr("ui.fight.label_6", {"p0": str(dg.name), "p1": str(dg.get("name_vi", "")), "p2": str(dg.get("idea", ""))})) if not dg.is_empty() else _tr("ui.fight.plain_slots_no_formation_set_no_rules_no_res")
	var fh := _row_title(box, ftitle, mirror, &"WoodRowLabel", ftitle_tip)
	fh.name = "FormationTitle"
	fh.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
				pn.append({"n": i + 1, "polarity": "", "words": _tr("ui.fight.a_plain_slot_no_rule"), "pos": [i, 0], "open": true, "unlock": 1, "art": "", "art_name": "", "icon": "", "slot": i})
			dg = {"plain": true, "name": _tr("ui.fight.plain_row"), "nodes": pn, "links": [], "figure": [{"shape": "poly", "points": [[-0.6, 0], [Array(info.arts).size() - 0.4, 0]], "closed": false}]}
		if not dg.is_empty():
			board = FormationBoard.new()
			board.name = "FormationBoard"
			board.draw_icons = false
			board.node_px = maxf(34.0, float(_cfg.get("formation_node_px", 34.0))) if not short else maxf(21.0, float(_cfg.get("formation_node_px_short", 21.0)))
			board.dim = 1.0 if share >= 1.0 else 0.78   # a carried formation is drawn a little dimmer (GDD Visual)
			board.size_flags_vertical = Control.SIZE_EXPAND_FILL
			board.custom_minimum_size = Vector2(0, 148 if not short else 96)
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
			_wire_art_slot(slot, side, art, i)
			if board != null and node_of_slot.has(i):
				slot.frame = "node"
				board.attach(int(node_of_slot[i]), slot)
			else:
				slot.set_px(spx)
				arts_flow.add_child(slot)
			col.slots.append(slot)
		if board != null and col.board_cb_overlay != null:
			board.move_child(col.board_cb_overlay as Control, board.get_child_count() - 1)
		arts_flow.visible = arts_flow.get_child_count() > 0
	else:
		var arts_flow: HFlowContainer = _slot_row(box, _tr("ui.fight.arts_2"), mirror, ftitle_tip)
		var section: PanelContainer = arts_flow.get_meta(&"rim") as PanelContainer
		section.name = "CombatArtsSection"
		section.size_flags_vertical = Control.SIZE_FILL
		col.arts_section = section
		var arts_arr: Array = Array(info.arts)
		if arts_arr.is_empty():
			var empty_art := FightSlot.new()
			empty_art.set_px(spx)
			empty_art.frame = "empty"
			TooltipLayer.set_tip(empty_art, _tr("ui.fight.no_combat_arts_equipped"))
			arts_flow.add_child(empty_art)
		else:
			for i in arts_arr.size():
				var art: Dictionary = arts_arr[i]
				var slot := FightSlot.new()
				slot.set_px(spx)
				slot.frame = "art"
				slot.icon = _icon("arts/art_%s.png" % _file_id(str(art.id)))
				_wire_art_slot(slot, side, art, i)
				arts_flow.add_child(slot)
				col.slots.append(slot)
	# wards, items — compact natural-height trays seated cleanly at the bottom of the column
	var outer_box: VBoxContainer = box
	if col.get("board") == null:
		var classic_spacer := Control.new()
		classic_spacer.name = "ClassicModeSpacer"
		classic_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		classic_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		outer_box.add_child(classic_spacer)
	var rows := VBoxContainer.new()
	rows.name = "LowerTrays"
	rows.add_theme_constant_override("separation", 4)
	rows.size_flags_vertical = Control.SIZE_FILL
	outer_box.add_child(rows)
	box = rows
	var pair1 := HBoxContainer.new()
	pair1.name = "TrayPair1"
	pair1.add_theme_constant_override("separation", 4)
	pair1.size_flags_vertical = Control.SIZE_FILL
	box.add_child(pair1)
	col.pair1 = pair1
	var wflow := _slot_row(pair1, _tr("ui.fight.wards"), mirror, _tr("ui.fight.ward_slots_up_down_and_broken_states_are_not"))
	var wpx: int = int(_cfg.get("ward_px", 40))
	var wards: Array = Array(info.get("wards", []))
	var side_tals: Array = _side_talismans(info)
	var side_pb: Dictionary = _side_phu_bao(info)
	col.talisman_slots = {}
	col.phu_bao_slot = null
	var ward_tals: Array = []
	var item_tals: Array = []
	for raw_t in side_tals:
		if not (raw_t is Dictionary):
			continue
		var td: Dictionary = raw_t as Dictionary
		if str(td.get("template", td.get("id", ""))) == "kim_cuong":
			ward_tals.append(td)
		else:
			item_tals.append(td)
	if wards.is_empty() and ward_tals.is_empty():
		var empty := FightSlot.new()
		empty.set_px(wpx)
		empty.frame = "empty"
		TooltipLayer.set_tip(empty, _tr("ui.fight.no_ward_in_this_slot"))
		wflow.add_child(empty)
	for w in wards:
		var ws := FightSlot.new()
		ws.set_px(wpx)
		ws.frame = "ward"
		ws.icon = _ward_icon(w)
		TooltipLayer.set_tip(ws, {"title": _pretty(str(w.id)), "fact": "%s · %s" % [_tr("ui.fight.ward"), _pretty(str(w.model))],
			"lines": ["%s %s" % [_tr("ui.fight.cost"), HudReadouts.stones_text(float(w.cost))], "%s %s" % [_tr("ui.fight.drain"), HudReadouts.stones_text(float(w.drain))],
				"%s %.1f\u00a0s · %s %.1f\u00a0s" % [_tr("ui.fight.cooldown"), float(w.cooldown), _tr("ui.fight.up"), float(w.up)],
				"%s %s · %s %s" % [_tr("ui.fight.shield"), HudReadouts.stones_text(float(w.shield)), _tr("ui.fight.block"), HudReadouts.stones_text(float(w.block))]]})
		wflow.add_child(ws)
	for wt in ward_tals:
		var ts := _make_talisman_slot(wt, wpx, side)
		wflow.add_child(ts)
		col.talisman_slots[str(wt.get("template", wt.get("id", "")))] = ts
	var iflow := _slot_row(pair1, _tr("ui.fight.items"), mirror, _tr("ui.fight.combat_talismans_and_phu_bao_carried_into_th"))
	if item_tals.is_empty() and side_pb.is_empty():
		for _i in int(_cfg.get("item_slots", 2)):
			var it := FightSlot.new()
			it.set_px(wpx)
			it.frame = "empty"
			TooltipLayer.set_tip(it, _tr("ui.fight.item_slot_no_combat_talismans_slotted"))
			iflow.add_child(it)
	else:
		for it_t in item_tals:
			var ts2 := _make_talisman_slot(it_t, wpx, side)
			iflow.add_child(ts2)
			col.talisman_slots[str(it_t.get("template", it_t.get("id", "")))] = ts2
		if not side_pb.is_empty():
			var pbs := _make_phu_bao_slot(side_pb, wpx, side)
			iflow.add_child(pbs)
			col.phu_bao_slot = pbs
	if mirror and pair1.get_child_count() >= 2:
		pair1.move_child(pair1.get_child(1), 0)
	# buffs, debuffs, status
	var pair2 := HBoxContainer.new()
	pair2.name = "TrayPair2"
	pair2.add_theme_constant_override("separation", 4)
	pair2.size_flags_vertical = Control.SIZE_FILL
	box.add_child(pair2)
	col.pair2 = pair2
	col.buffs = _slot_row(pair2, _tr("ui.fight.buffs"), mirror, _tr("ui.fight.element_stacks_that_help_this_side_icon_and"), true)
	col.buffs_rim = col.buffs.get_meta(&"rim")
	col.buffs_title = col.buffs.get_meta(&"title_lbl")
	col.debuffs = _slot_row(pair2, _tr("ui.fight.debuffs"), mirror, _tr("ui.fight.element_stacks_that_hurt_this_side_icon_and"), true)
	col.debuffs_rim = col.debuffs.get_meta(&"rim")
	col.debuffs_title = col.debuffs.get_meta(&"title_lbl")
	if mirror and pair2.get_child_count() >= 2:
		pair2.move_child(pair2.get_child(1), 0)
	var pair3 := HBoxContainer.new()
	pair3.name = "TrayPair3"
	pair3.add_theme_constant_override("separation", 4)
	pair3.size_flags_vertical = Control.SIZE_FILL
	box.add_child(pair3)
	col.pair3 = pair3
	col.status = _slot_row(pair3, _tr("ui.fight.status_2"), mirror, _tr("ui.fight.statuses_on_this_side_and_the_build_s_effect"), true)
	col.status_title = col.status.get_meta(&"title_lbl")
	var nums := HBoxContainer.new()   # the fighter's key numbers (B2's slim row): the full sheet is the portrait's tooltip
	nums.name = "KeyNumbers"
	nums.add_theme_constant_override("separation", 3)
	nums.size_flags_vertical = Control.SIZE_FILL
	pair3.add_child(nums)
	if mirror and pair3.get_child_count() >= 2:
		pair3.move_child(nums, 0)
	var sh: Dictionary = info.get("sheet", {})
	for kv in [[_tr("ui.fight.ward"), _amount(float(sh.get("ward_pts", 0.0)))], [_tr("ui.fight.block_2"), "%.2f" % float(info.get("block", 0.0))],
			[_tr("ui.fight.evade"), "%.0f\u00a0%%" % (float(info.get("evade", 0.0)) * 100.0)], [_tr("ui.fight.crit"), "%.0f\u00a0%%" % (float(info.get("crit", 0.0)) * 100.0)]]:
		var t := PanelContainer.new()
		var tsb := StyleBoxFlat.new()
		tsb.bg_color = TRAY_PAPER_BG
		tsb.border_color = TRAY_HAIRLINE
		tsb.set_border_width_all(1)
		tsb.set_corner_radius_all(2)
		tsb.content_margin_left = 4 if short else 6
		tsb.content_margin_right = 4 if short else 6
		tsb.content_margin_top = 4
		tsb.content_margin_bottom = 4
		t.add_theme_stylebox_override(&"panel", tsb)
		t.size_flags_vertical = Control.SIZE_FILL
		var tv := VBoxContainer.new()
		tv.add_theme_constant_override("separation", 1)
		tv.alignment = BoxContainer.ALIGNMENT_CENTER
		t.add_child(tv)
		var tl := Label.new()
		tl.text = str(kv[0])
		tl.theme_type_variation = &"RowLabel"
		tl.add_theme_font_size_override("font_size", 12)
		tl.add_theme_color_override("font_color", Illustrated.GILT)
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var vl := Label.new()
		vl.text = str(kv[1])
		vl.add_theme_font_size_override("font_size", 14)
		vl.add_theme_color_override("font_color", Color("#231A12"))
		vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tv.add_child(tl)
		tv.add_child(vl)
		t.custom_minimum_size = Vector2(50 if short else 64, 0)
		nums.add_child(t)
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
	hdr.text = _tr("ui.fight.companions_2")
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
			"%s · %s" % [_t_dyn(str(cd.get("kind", "companion")).capitalize()), _type_name(str(cd.get("dtype", "phys")))],
			_tr("ui.fight.interval_s", {"p0": ("%.1f" % (float(cd.get("interval", cd.get("cd", 2.0)))))}),
		]
		if cnt > 0:
			tip_lines.append(_tr("ui.fight.deployed", {"p0": cnt}))
		if float(cd.get("dmg", 0.0)) > 0.0:
			tip_lines.append(_tr("ui.fight.base_strike", {"p0": _amount(float(cd.get("dmg", 0.0)))}))
		TooltipLayer.set_tip(tile, {"title": cname, "fact": str(cd.get("role", _tr("ui.fight.companion"))), "lines": tip_lines})
		row.add_child(tile)
		col.comp_tiles.append(tile)
	if comps.size() > 4:
		var extra: int = comps.size() - 4
		var ov := PanelContainer.new()
		ov.name = "CompanionOverflow_" + side
		ov.custom_minimum_size = Vector2(32, 32)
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
		ol.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ol.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ol.add_theme_font_size_override("font_size", 12)
		ol.add_theme_color_override("font_color", Color("#E8D9B5"))
		ov.add_child(ol)
		var extra_lines: Array = []
		for j in range(4, comps.size()):
			var ec: Dictionary = comps[j] as Dictionary
			var ename: String = str(ec.get("name", ec.get("id", "Companion")))
			var ecnt: int = int(ec.get("count", 0))
			extra_lines.append(("%s ×%d" % [ename, ecnt]) if ecnt > 1 else ename)
		TooltipLayer.set_tip(ov, {"title": _tr("ui.fight.more_companions", {"p0": extra}), "lines": extra_lines})
		row.add_child(ov)
		col.comp_overflow = ov


## Draws a subtle warm antique-brass hover glow or Rosewood double focus ring around the fighter portrait medallion.
func _draw_portrait_ring(wrap: Control, ov: Control) -> void:
	var c: Vector2 = ov.size * 0.5
	var r: float = minf(ov.size.x, ov.size.y) * 0.5
	if r <= 1.0:
		return
	if wrap.has_focus():
		ov.draw_arc(c, r + 1.5, 0.0, TAU, 48, RosewoodTheme.FOCUS_OUTER, 2.2, true)
		ov.draw_arc(c, r - 0.6, 0.0, TAU, 48, RosewoodTheme.FOCUS_INNER, 2.0, true)
	elif bool(wrap.get_meta(&"hover_portrait", false)) or bool(wrap.get_meta(&"hover_name", false)):
		ov.draw_arc(c, r + 1.0, 0.0, TAU, 48, Color("#F6E4BE", 0.55), 3.0, true)
		ov.draw_arc(c, r - 1.0, 0.0, TAU, 48, Color("#C9A25A", 0.95), 1.8, true)


## The portrait's tooltip: live Fighter Dossier Hover Card (`fighter_card`) plus fallback text fields.
func _sheet_tip(side: String, info: Dictionary) -> Dictionary:
	var sh: Dictionary = info.get("sheet", {})
	var hp_max: float = float(_pb.max_hp[side]) if _pb != null else 0.0
	var qi_max: float = float(_pb.max_qi[side]) if _pb != null else 0.0
	var st_side: Dictionary = _state.get("sides", {}).get(side, {})
	var hp_cur: float = maxf(0.0, float(st_side.get("hp", hp_max)))
	var qi_cur: float = maxf(0.0, float(st_side.get("qi", qi_max)))
	var res_amt: float = _reserved_amount(info, qi_max)
	var reserved_pct: float = (res_amt / qi_max * 100.0) if qi_max > 0.0 else 0.0
	var body_share: float = float(info.get("body_shield", 0.0))
	var body_shield_val: String = "—"
	if body_share > 0.0:
		body_shield_val = "%s (%.0f%%)" % [_amount(body_share * hp_max), body_share * 100.0] if hp_max > 0.0 else ("%.0f%%" % (body_share * 100.0))
	var dg: Dictionary = info.get("diagram", {})
	var form_label: String = _tr("ui.fight.plain_row")
	if not dg.is_empty() and not bool(dg.get("plain", false)):
		var share: float = float(dg.get("share", 1.0))
		form_label = "%s · %s\u00a0%.0f\u00a0%%" % [str(dg.get("name", "")), _tr("ui.fight.laid") if share >= 1.0 else _tr("ui.fight.carried"), share * 100.0]
	var lines: Array = [
		_tr("ui.fight.health_linh_luc").format({"hp": "%s / %s" % [_amount(hp_cur), _amount(hp_max)], "qi": "%s / %s" % [_amount(qi_cur), _amount(qi_max)]}),
		_tr("ui.fight.ward_points_layer_drain").format({"pts": _amount(float(sh.get("ward_pts", 0.0))),
			"layer": "%.2f" % float(sh.get("ward_layer", 1.0)), "drain": _amount(float(sh.get("drain", 0.0)))}),
		_tr("ui.fight.body_shield_of_health_block_points").format({"share": "%.0f" % (body_share * 100.0),
			"block": _amount(float(info.get("block", 0.0)))}),
		_tr("ui.fight.crit_evade").format({"crit": "%.0f" % (float(info.get("crit", 0.0)) * 100.0),
			"mult": "%.2f" % float(sh.get("crit_mult", 1.7)), "evade": "%.0f" % (float(info.get("evade", 0.0)) * 100.0)})]
	var res: Dictionary = sh.get("resist", {})
	if not res.is_empty():
		var parts: PackedStringArray = []
		for k in res:
			parts.append("%s\u00a0%s" % [_type_name(str(k)), _amount(float(res[k]))])
		lines.append(_tr("ui.fight.resistance").format({"list": ", ".join(parts)}))
	else:
		lines.append(_tr("ui.fight.resistance_none_by_type"))
	lines.append(_tr("ui.fight.than_thuc_soul_resistance").format({"ds": "%.2f" % float(sh.get("divine_sense", 1.0)),
		"soul": _amount(float(sh.get("soul_res", 0.0)))}))
	var fact: String = "%s · %s" % [str(info.realm), str(info.get("roots", ""))]
	if str(sh.get("power", "")) != "":
		fact += " · " + str(sh.power)
	var sect_name: String = str(info.get("sect_name", ""))
	return {
		"id": "fighter:" + side,
		"title": str(info.name),
		"fact": fact,
		"summary": sect_name if sect_name != "" else _tr("ui.fight.rogue_cultivator"),
		"lines": lines,
		"fighter_card": {
			"hp_cur": hp_cur,
			"hp_max": hp_max,
			"qi_cur": qi_cur,
			"qi_max": qi_max,
			"reserved_pct": reserved_pct,
			"side": side,
			"is_player": side == "A",
			"name": str(info.get("name", "")),
			"realm": str(info.get("realm", "")),
			"sect_name": sect_name,
			"power": str(sh.get("power", "")),
			"portrait": info.get("portrait", {}),
			"roots": str(info.get("roots", "")),
			"roots_grade": str(info.get("roots_grade", "")),
			"roots_list": Array(info.get("roots_list", [])).duplicate(true),
			"ward_pts": float(sh.get("ward_pts", 0.0)),
			"ward_layer": float(sh.get("ward_layer", 1.0)),
			"drain": float(sh.get("drain", 0.0)),
			"body_shield_val": body_shield_val,
			"block": float(info.get("block", 0.0)),
			"evade": float(info.get("evade", 0.0)),
			"crit": float(info.get("crit", 0.0)),
			"crit_mult": float(sh.get("crit_mult", 1.7)),
			"divine_sense": float(sh.get("divine_sense", 1.0)),
			"resist": res.duplicate(),
			"soul_res": float(sh.get("soul_res", 0.0)),
			"techniques": Array(info.get("techniques", [])).duplicate(),
			"formation_label": form_label,
			"colourblind": _colourblind,
		},
	}


func _art_tip(side: String, i: int) -> Dictionary:
	var info: Dictionary = _fight.a if side == "A" else _fight.b
	var art: Dictionary = info.arts[i]
	var a: Dictionary = _state.get("sides", {}).get(side, {}).get("arts", {}).get(str(art.id), {})
	var lines: Array = [
		"%s\u00a0%d · %s\u00a0%s" % [_tr("ui.fight.fired"), int(a.get("count", 0)), _tr("ui.fight.damage_so_far"), HudReadouts.stones_text(float(a.get("dmg", 0.0)))],
		"%s %.0f\u00a0%%" % [_tr("ui.fight.charged"), _pb.charge(side, str(art.id), _t) * 100.0]]
	if int(art.get("steps", 0)) > 0:
		lines.append("%s %d / %d" % [_tr("ui.fight.step"), int(a.get("step", 0)), int(art.steps)])
	if bool(a.get("empowered", false)):
		lines.append(_tr("ui.fight.empowered_for_its_next_firing"))
	var kind: String = _pretty(str(art.get("dtype", "phys")))
	if str(art.get("element", "")) != "":
		kind = "%s · %s" % [_pretty(str(art.element)), kind]
	if str(art.get("rule", "")) != "":
		lines.push_front(str(art.rule))
	return {"id": "%s:%d" % [side, i], "title": _art_name(side, str(art.id)),
		"fact": "%s %.1f\u00a0s · %s %s %s" % [_tr("ui.fight.cooldown"), float(art.cd), _tr("ui.fight.costs"), HudReadouts.stones_text(float(art.cost)), _tr("ui.fight.linh_luc")],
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


## One compact slot row as a warm Xuan-ivory parchment tray in a thin sepia hairline (r5-fight-b2 proportions):
## the title sits above its slots on tall screens (beside them below 900 px) at natural compact height so the
## FormationBoard commands the centre of the column. When [param show_empty_label] is true, a subtle muted "none"
## label sits in the band wrapper OUTSIDE the HFlowContainer (never added as a child of the flow).
func _slot_row(box: Control, text: String, mirror: bool, tip: String, show_empty_label: bool = false) -> HFlowContainer:
	var rim := PanelContainer.new()
	var line := StyleBoxFlat.new()
	line.draw_center = false
	line.border_color = TRAY_HAIRLINE
	line.set_border_width_all(1)
	line.set_corner_radius_all(2)
	line.content_margin_left = 1
	line.content_margin_right = 1
	line.content_margin_top = 1
	line.content_margin_bottom = 1
	rim.add_theme_stylebox_override(&"panel", line)
	rim.size_flags_vertical = Control.SIZE_FILL
	rim.size_flags_horizontal = Control.SIZE_EXPAND_FILL   # paired bands share their row (B2)
	box.add_child(rim)
	var band := PanelContainer.new()
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = TRAY_PAPER_BG
	bsb.set_corner_radius_all(2)
	bsb.content_margin_left = 6
	bsb.content_margin_right = 6
	bsb.content_margin_top = 5
	bsb.content_margin_bottom = 5
	band.add_theme_stylebox_override(&"panel", bsb)
	rim.add_child(band)
	# Chip trays (BUFFS, DEBUFFS, STATUS; show_empty_label=true) always keep their title above the flow so short
	# 1280x720 screens do not lose ~84 px of horizontal chip width to a side label; slot trays (WARDS/ITEMS) stack beside.
	var compact: bool = _is_short_screen()
	var side_label: bool = compact and not show_empty_label
	var inner: BoxContainer = HBoxContainer.new() if side_label else VBoxContainer.new()
	inner.add_theme_constant_override("separation", 8 if side_label else 2)
	band.add_child(inner)
	var l := _row_title(inner, text, mirror, &"RowLabel", tip)
	if side_label:
		l.custom_minimum_size.x = float(_cfg.get("row_label_px", 76))
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	elif compact and show_empty_label:
		l.add_theme_font_size_override("font_size", 11)
	var f: HFlowContainer = null
	var slot_holder: Control = null
	if show_empty_label:
		var wrap := PanelContainer.new()
		wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var empty_sb := StyleBoxEmpty.new()
		wrap.add_theme_stylebox_override(&"panel", empty_sb)
		inner.add_child(wrap)
		f = _flow(wrap, mirror)
		f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cpx: int = _chip_px()
		var csep: int = 4 if compact else 6
		f.add_theme_constant_override("h_separation", csep)
		f.add_theme_constant_override("v_separation", csep)
		f.custom_minimum_size = Vector2(0, float(cpx + FightChip.COUNT_BAND_H))
		var empty_lbl := Label.new()
		empty_lbl.name = "EmptyTrayLabel"
		empty_lbl.text = _tr("ui.fight.none")
		empty_lbl.add_theme_font_size_override("font_size", 13)
		empty_lbl.add_theme_color_override("font_color", LOG_EMPTY_INK)
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if mirror else HORIZONTAL_ALIGNMENT_LEFT
		empty_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		empty_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wrap.add_child(empty_lbl)
		f.set_meta(&"empty_lbl", empty_lbl)
		slot_holder = wrap
	else:
		f = _flow(inner, mirror)
		f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot_holder = f
	f.set_meta(&"rim", rim)
	f.set_meta(&"title_lbl", l)
	if side_label and mirror:
		inner.move_child(slot_holder, 0)
	return f


func _flow(box: Control, mirror: bool) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.alignment = FlowContainer.ALIGNMENT_END if mirror else FlowContainer.ALIGNMENT_BEGIN
	f.add_theme_constant_override("h_separation", 6)
	f.add_theme_constant_override("v_separation", 6)
	f.custom_minimum_size = Vector2(0, 32)
	box.add_child(f)
	return f


func _load_texture(path: String) -> Texture2D:
	if path == "":
		return null
	if _icon_cache.has(path):
		return _icon_cache[path] as Texture2D
	var tex: Texture2D = null
	var abs_p: String = ProjectSettings.globalize_path(path)
	var use_disk_image: bool = false
	if ResourceLoader.exists(path):
		# If a loose source PNG on disk is newer than its .import sidecar (replaced before editor reimport),
		# load the fresh disk image directly so updated transparency/art takes effect immediately.
		var abs_imp: String = ProjectSettings.globalize_path(path + ".import")
		if abs_p != "" and abs_imp != "" and FileAccess.file_exists(abs_p) and FileAccess.file_exists(abs_imp):
			var src_mtime: int = FileAccess.get_modified_time(abs_p)
			var imp_mtime: int = FileAccess.get_modified_time(abs_imp)
			if src_mtime > 0 and imp_mtime > 0 and src_mtime > imp_mtime:
				use_disk_image = true
		if not use_disk_image:
			tex = load(path) as Texture2D
	if tex == null and abs_p != "":
		var dir := DirAccess.open(abs_p.get_base_dir())
		if dir != null and dir.file_exists(abs_p.get_file()):
			var img := Image.load_from_file(abs_p)
			if img != null and not img.is_empty():
				img.generate_mipmaps()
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


## Draws Okabe-Ito sky-blue (#2B7BBA) vs vermilion (#D55E00) border on un-iconed fallback buff/debuff pills
## in colourblind mode when FightChip.colourblind is not already active (iconed chips remain borderless & arrow-free).
func _draw_chip_cb_overlay(chip: FightChip) -> void:
	if not _colourblind or chip.colourblind or not (chip.polarity in ["buff", "debuff"]) or chip.icon != null:
		return
	var c: Color = CB_BUFF if chip.polarity == "buff" else CB_DEBUFF
	chip.draw_rect(Rect2(Vector2.ZERO, chip.size), c, false, 2.0)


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
## when red-green colourblind mode is active (kept last on FormationBoard so it renders strictly above attached slots).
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
		overlay.draw_arc(c, r + 1.5, 0.0, TAU, 40, col, 2.6, true)
		var pip_r: float = clampf(r * 0.34, 6.5, 8.5) + 0.5
		var pip_fs: int = 12 if r < 23.0 else 14
		var bp: Vector2 = c + Vector2(r * 0.74, -r * 0.74)
		overlay.draw_circle(bp, pip_r + 1.0, Color(FormationBoard.COLLAR_OBSIDIAN, 0.90 * a))
		overlay.draw_circle(bp, pip_r, col)
		if font != null:
			var mark: String = "+" if pol_key == "+" else "−"
			var ms: Vector2 = font.get_string_size(mark, HORIZONTAL_ALIGNMENT_LEFT, -1, pip_fs)
			var my: float = bp.y + (font.get_ascent(pip_fs) - font.get_descent(pip_fs)) * 0.5
			overlay.draw_string(font, Vector2(bp.x - ms.x * 0.5, my), mark, HORIZONTAL_ALIGNMENT_LEFT, -1, pip_fs, Color(FormationBoard.PIP_INK, a))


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
				bsb.border_color = CB_BUFF if _colourblind else TRAY_HAIRLINE
				bsb.set_border_width_all(2 if _colourblind else 1)
			var blbl: Label = col.buffs_title
			blbl.text = _tr("ui.fight.buffs_2") if _colourblind else _tr("ui.fight.buffs")
			if _colourblind:
				blbl.add_theme_color_override("font_color", CB_BUFF.darkened(0.25))
			else:
				blbl.remove_theme_color_override("font_color")
		if col.has("debuffs_rim"):
			var dsb_rim: StyleBoxFlat = (col.debuffs_rim as PanelContainer).get_theme_stylebox(&"panel") as StyleBoxFlat
			if dsb_rim != null:
				dsb_rim.border_color = CB_DEBUFF if _colourblind else TRAY_HAIRLINE
				dsb_rim.set_border_width_all(2 if _colourblind else 1)
			var dlbl: Label = col.debuffs_title
			dlbl.text = _tr("ui.fight.debuffs_2") if _colourblind else _tr("ui.fight.debuffs")
			if _colourblind:
				dlbl.add_theme_color_override("font_color", CB_DEBUFF.darkened(0.25))
			else:
				dlbl.remove_theme_color_override("font_color")
		if col.has("down_pill"):
			var dsb: StyleBoxFlat = (col.down_pill as PanelContainer).get_theme_stylebox(&"panel") as StyleBoxFlat
			if dsb != null:
				dsb.bg_color = CB_DEBUFF.darkened(0.35) if _colourblind else Color("#84191B")
		if col.get("board") != null:
			(col.board as Control).queue_redraw()
		if col.get("board_cb_overlay") != null:
			(col.board_cb_overlay as Control).queue_redraw()
		for raw_s in Array(col.get("slots", [])):
			if raw_s is FightSlot:
				var sl: FightSlot = raw_s as FightSlot
				sl.select_accent = _side_colour(side)
				sl.queue_redraw()
		for row_key in ["buffs", "debuffs", "status"]:
			if col.has(row_key):
				for c in (col[row_key] as Control).get_children():
					if c is FightChip:
						(c as FightChip).colourblind = _colourblind
					(c as Control).queue_redraw()
	if _breakdown_open and not _breakdown_row.is_empty():
		_rebuild_hit_breakdown()
	_overlay.queue_redraw()
	_float_overlay.queue_redraw()


## Wires tooltip, click/keyboard Fight Log filtering, and selection highlight on one art [FightSlot].
func _wire_art_slot(slot: FightSlot, side: String, art: Dictionary, idx: int) -> void:
	var sd: String = side
	var aid: String = str(art.get("id", ""))
	slot.clickable = true
	slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	slot.select_accent = _side_colour(sd)
	slot.set_meta(&"art_side", sd)
	slot.set_meta(&"art_id", aid)
	slot.accessibility_name = "%s — %s" % [_art_name(sd, aid), _tr("ui.fight.click_to_filter_fight_log")]
	slot.set_selected(str(_art_filter.get("side", "")) == sd and str(_art_filter.get("art_id", "")) == aid)
	TooltipLayer.set_tip(slot, func(_at: Vector2) -> Dictionary: return _art_tip(sd, idx))
	slot.slot_activated.connect(func(): toggle_art_filter(sd, aid, _art_name(sd, aid)))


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
	var names: Dictionary = {"phys": _tr("ui.fight.physical"), "fire": _tr("ui.fight.fire"), "cold": _tr("ui.fight.cold"), "lightning": _tr("ui.fight.lightning"),
		"force": _tr("ui.fight.force"), "chaos": _tr("ui.fight.chaos"), "soul": _tr("ui.fight.soul")}
	return str(names.get(label, _pretty(label)))


## An art's shown name: its library name, else the id made readable; a basic attack's, companion's or trigger's name.
func _art_name(side: String, id: String) -> String:
	if id == "basic":
		return _tr("ui.fight.basic_attack")
	if id == "companion":
		return _tr("ui.fight.companion_2")
	if id.to_lower() == "trigger":
		return _tr("ui.fight.a_triggered_effect")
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


# --- Talisman & Phù Bảo Combat Helpers --------------------------------------------------------------------------------

## Returns combat talisman slots for [param side] ("A" or "B") keyed by template id (for tests).
func talisman_slots(side: String) -> Dictionary:
	return Dictionary(_cols.get(side, {}).get("talisman_slots", {}))


## Returns the Phù Bảo FightSlot for [param side] ("A" or "B"), or null (for tests).
func phu_bao_slot(side: String) -> FightSlot:
	return _cols.get(side, {}).get("phu_bao_slot", null) as FightSlot


## Returns the rendered lines of the Post-Fight "Talismans Used" panel (for tests).
func talismans_used_lines() -> Array[String]:
	var out: Array[String] = []
	for c in _talismans_used_box.get_children():
		if c is Label:
			out.append((c as Label).text)
	return out


func _side_talismans(info: Dictionary) -> Array:
	if info.get("talismans") is Array and not (info.get("talismans") as Array).is_empty():
		return Array(info.get("talismans", []))
	if info.get("slotted_combat") is Array:
		return Array(info.get("slotted_combat", []))
	return []


func _side_phu_bao(info: Dictionary) -> Dictionary:
	if info.get("phu_bao") is Dictionary and not (info.get("phu_bao") as Dictionary).is_empty():
		return info.get("phu_bao") as Dictionary
	if info.get("slotted_phu_bao") is Dictionary and not (info.get("slotted_phu_bao") as Dictionary).is_empty():
		return info.get("slotted_phu_bao") as Dictionary
	return {}


func _make_talisman_slot(td: Dictionary, px: int, side: String) -> FightSlot:
	var tmpl: String = str(td.get("template", td.get("id", "")))
	var nm: String = str(td.get("name", _pretty(tmpl)))
	var rem: int = int(td.get("remaining", td.get("uses", td.get("qty", 1))))
	var s := FightSlot.new()
	s.name = "TalismanSlot_%s_%s" % [side, tmpl]
	s.set_px(px)
	s.frame = "ward" if tmpl == "kim_cuong" else "art"
	s.talisman_kind = tmpl if (tmpl == "kim_cuong" or tmpl == "than_hanh") else "talisman"
	var icon_rel: String = str(td.get("icon", "items/talisman_%s.png" % _file_id(tmpl)))
	s.icon = _icon(icon_rel)
	if s.icon == null:
		s.icon = _icon("items/item_talisman_%s.png" % _file_id(tmpl))
	if s.icon == null:
		s.icon = _icon("items/artifact_phu.png")
	var el: String = str(td.get("element", "")).to_lower()
	var el_hex: String = str(_cfg.get("element_colors", {}).get(el, ""))
	if el_hex != "":
		s.element_hue = Color.from_string(el_hex, Color.TRANSPARENT)
	s.corner_numeral = "×%d" % maxi(0, rem)
	s.exhausted = rem <= 0
	s.accessibility_name = "%s, %d remaining" % [nm, maxi(0, rem)]
	TooltipLayer.set_tip(s, {
		"title": "%s (T%d)" % [nm, int(td.get("tier", 0))],
		"fact": _tr("ui.fight.remaining_combat_talisman", {"p0": maxi(0, rem)}),
		"summary": str(td.get("summary", _tr("ui.fight.fires_automatically_when_its_guard_is_met_an"))),
	})
	return s


func _make_phu_bao_slot(pb: Dictionary, px: int, side: String) -> FightSlot:
	var nm: String = str(pb.get("name", _tr("ui.fight.talisman_treasure")))
	var chg: int = int(pb.get("charges", pb.get("run_pb_charges", 3)))
	var max_chg: int = maxi(1, int(pb.get("max_charges", 3)))
	var armed: bool = bool(pb.get("armed", true))
	var gap: int = int(pb.get("gap", maxi(0, int(pb.get("tier", 0)) - int(pb.get("owner_realm", 0)))))
	var s := FightSlot.new()
	s.name = "PhuBaoFightSlot_%s" % side
	s.set_px(px)
	s.frame = "art"
	s.talisman_kind = "phu_bao"
	# 11 px tabular numeral ONLY on combat tile — NO `● ● ○` pips!
	s.corner_numeral = "%d/%d" % [maxi(0, chg), max_chg]
	s.unarmed = not armed
	s.exhausted = chg <= 0
	var risk_line: String = _tr("ui.fight.gap_pb_windup_channel_spiritual_power_qi_cos_2", {"p0": gap}) if gap >= 1 else _tr("ui.fight.same_tier_seal_instant_activation_when_guard")
	var state_str: String = _tr("ui.fight.exhausted_0", {"p0": max_chg}) if chg <= 0 else (_tr("ui.fight.armed_2", {"p0": chg, "p1": max_chg}) if armed else _tr("ui.fight.safe_unarmed", {"p0": chg, "p1": max_chg}))
	s.accessibility_name = "%s, %s. %s" % [nm, state_str, risk_line]
	TooltipLayer.set_tip(s, {
		"title": "%s · %d/%d" % [nm, maxi(0, chg), max_chg],
		"fact": state_str,
		"summary": risk_line,
	})
	return s


func _live_pb_charges(side: String, pb: Dictionary) -> int:
	var start_c: int = int(pb.get("start_charges", pb.get("charges", pb.get("run_pb_charges", 3))))
	var spent: int = 0
	for r in Array(_state.get("log", [])):
		if str(r.get("side", "")) != side:
			continue
		var k: String = str(r.get("kind", ""))
		var aid: String = str(r.get("art", "")).to_lower()
		if (k == "talisman" or k == "art") and (aid == "phu_bao" or aid.begins_with("pb:")):
			spent += 1
	return maxi(0, start_c - spent)


func _active_pb_windup(side: String) -> Dictionary:
	var latest: Dictionary = {}
	for r in Array(_state.get("log", [])):
		if str(r.get("side", "")) != side:
			continue
		var k: String = str(r.get("kind", ""))
		if k == "pb_start":
			var v: Array = Array(r.get("values", []))
			var t0: float = float(r.get("t_ms", 0.0))
			var until_ms: float = float(v[2]) if v.size() > 2 else t0 + 1500.0
			latest = {
				"start_ms": t0,
				"until_ms": until_ms,
				"qi_paid": float(v[0]) if v.size() > 0 else 0.0,
				"hp_blood": float(v[1]) if v.size() > 1 else 0.0,
			}
		elif k == "pb_interrupt" or ((k == "talisman" or k == "art") and str(r.get("art", "")).to_lower().begins_with("pb")):
			latest = {}
	if latest.is_empty():
		return {}
	var start_ms: float = float(latest.start_ms)
	var until_ms: float = float(latest.until_ms)
	if _t < start_ms or _t >= until_ms:
		return {}
	var dur: float = maxf(1.0, until_ms - start_ms)
	latest["progress"] = clampf((_t - start_ms) / dur, 0.0, 1.0)
	return latest


func _render_talisman_tiles(side: String, col: Dictionary, info: Dictionary) -> void:
	var tslots: Dictionary = Dictionary(col.get("talisman_slots", {}))
	if not tslots.is_empty():
		var run_rem: Dictionary = Dictionary(info.get("run_remaining", {}))
		var fired_counts: Dictionary = {}
		for r in Array(_state.get("log", [])):
			if str(r.get("side", "")) == side and str(r.get("kind", "")) == "talisman":
				var aid: String = str(r.get("art", ""))
				fired_counts[aid] = int(fired_counts.get(aid, 0)) + 1
		for raw_t in _side_talismans(info):
			if not (raw_t is Dictionary):
				continue
			var td: Dictionary = raw_t as Dictionary
			var tmpl: String = str(td.get("template", td.get("id", "")))
			var slot: FightSlot = tslots.get(tmpl, null) as FightSlot
			if slot == null:
				continue
			var base_rem: int = int(run_rem.get(tmpl, td.get("remaining", td.get("uses", td.get("qty", 1)))))
			var live_rem: int = maxi(0, base_rem - int(fired_counts.get(tmpl, 0)))
			slot.corner_numeral = "×%d" % live_rem
			slot.exhausted = live_rem <= 0
			slot.queue_redraw()
	var pb_slot: FightSlot = col.get("phu_bao_slot", null) as FightSlot
	var side_pb: Dictionary = _side_phu_bao(info)
	if pb_slot != null and not side_pb.is_empty():
		var live_c: int = _live_pb_charges(side, side_pb)
		var max_c: int = maxi(1, int(side_pb.get("max_charges", 3)))
		pb_slot.corner_numeral = "%d/%d" % [live_c, max_c]
		pb_slot.exhausted = live_c <= 0
		pb_slot.unarmed = not bool(side_pb.get("armed", true))
		pb_slot.queue_redraw()


func _non_fire_reason_label(code: String) -> String:
	match code:
		"safety_latch_safe":
			return _tr("ui.fight.non_fire.safety_latch_safe")
		"blind_auto_arm_off":
			return _tr("ui.fight.non_fire.blind_auto_arm_off")
		"readiness_timer":
			return _tr("ui.fight.non_fire.readiness_timer")
		"guard_false":
			return _tr("ui.fight.non_fire.guard_false")
		"curse_blocked":
			return _tr("ui.fight.non_fire.curse_blocked")
		"no_qi_or_hp":
			return _tr("ui.fight.non_fire.no_qi_or_hp")
		"pb_interrupted":
			return _tr("ui.fight.non_fire.pb_interrupted")
		"out_of_stock":
			return _tr("ui.fight.non_fire.out_of_stock")
		_:
			return _t_dyn(str(NON_FIRE_REASON_LABELS.get(code, code)))


func _render_talismans_used() -> void:
	var raw_usages: Variant = _fight.get("talisman_usages", [])
	var usages: Array = []
	if raw_usages is Array:
		usages = raw_usages as Array
	elif raw_usages is Dictionary and (raw_usages as Dictionary).get("A") is Array:
		usages = Array((raw_usages as Dictionary).get("A", []))
	var raw_reasons: Variant = _fight.get("talisman_non_fire_reasons", [])
	var reasons_list: Array = []
	if raw_reasons is Array:
		for x in raw_reasons as Array:
			reasons_list.append(str(x))
	elif raw_reasons is Dictionary:
		var rd: Dictionary = raw_reasons as Dictionary
		if rd.has("A") and rd["A"] is Array:
			for x in rd["A"] as Array:
				reasons_list.append(str(x))
		else:
			for rk in rd.keys():
				var code: String = str(rd[rk])
				reasons_list.append("%s — %s" % [_pretty(str(rk)), _non_fire_reason_label(code)])
	var raw_pb_used: Variant = _fight.get("phu_bao_charges_used", 0)
	var pb_used: int = int((raw_pb_used as Dictionary).get("A", 0)) if raw_pb_used is Dictionary else int(raw_pb_used)
	var raw_blood: Variant = _fight.get("blood_essence_hp_paid", 0.0)
	var blood_paid: float = float((raw_blood as Dictionary).get("A", 0.0)) if raw_blood is Dictionary else float(raw_blood)
	var pb_a: Dictionary = _side_phu_bao(_fight.get("a", {}))
	var has_data: bool = (not usages.is_empty()) or (not reasons_list.is_empty()) or pb_used > 0 or blood_paid > 0.0 or not pb_a.is_empty()
	if not ended() or not has_data:
		_talismans_used_btn.visible = false
		_talismans_used_panel.visible = false
		return
	_talismans_used_btn.visible = true
	_talismans_used_btn.text = _tr("ui.fight.talismans_used") if _talismans_used_open else _tr("ui.fight.talismans_used_3")
	_talismans_used_panel.visible = _talismans_used_open
	if not _talismans_used_open:
		return
	for c in _talismans_used_box.get_children():
		_talismans_used_box.remove_child(c)
		c.queue_free()
	var add_row := func(text: String, col: Color = Color("#F4F1E8")) -> void:
		var l := Label.new()
		l.text = text
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_font_size_override("font_size", 12)
		l.add_theme_color_override("font_color", col)
		_talismans_used_box.add_child(l)
	for raw_u in usages:
		if not (raw_u is Dictionary):
			continue
		var u: Dictionary = raw_u as Dictionary
		var nm: String = str(u.get("name", _pretty(str(u.get("template", "talisman")))))
		var fired: int = int(u.get("fired", u.get("count", 1)))
		var kept: int = int(u.get("preserved", u.get("kept", 0)))
		var keep_part: String = (_tr("ui.fight.preserved_p_keep", {"p0": kept})) if kept > 0 else ""
		add_row.call(_tr("ui.fight.talisman_fired_row", {"name": nm, "count": fired, "keep": keep_part}), Color("#F4E5C0"))
	if not pb_a.is_empty() or pb_used > 0:
		var max_c: int = maxi(1, int(pb_a.get("max_charges", 3)))
		var before_c: int = int(pb_a.get("start_charges", pb_a.get("charges", max_c)))
		var after_c: int = maxi(0, before_c - pb_used)
		add_row.call(_tr("ui.fight.phu_bao_charges", {"p0": before_c, "p1": max_c, "p2": after_c, "p3": max_c}), Color("#D8CFC0"))
		if after_c <= 0 and pb_used > 0:
			add_row.call(_tr("ui.fight.phu_bao_burned_to_ash_0_charges_remaining", {"p0": max_c}), BLOOD_ESSENCE_COLOR)
	if blood_paid > 0.0:
		add_row.call(_tr("ui.fight.blood_essence_paid_hp_2", {"p0": HudReadouts.stones_text(blood_paid)}), BLOOD_ESSENCE_COLOR)
	for r_line in reasons_list:
		add_row.call("• %s" % _t_dyn(str(r_line)), Color("#D8CFC0", 0.85))
