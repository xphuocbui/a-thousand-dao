class_name FightScreen
extends ColorRect
## The fight screen (design/ux/fight-screen.md, D2 Duel Scroll + 2-Column Build Engine & Hidden Log Drawer):
## plays back a recorded fight ([method GameQuery.practice_fight]) with a header strip; a panoramic Duel Scroll
## hosting darkened place-art / Thiên Kiếp storm backdrops, tall top-cropped vertical portraits, unobstructed vitals
## over a rosewood scrim, Ward Mandala & Sidekick anchors, open Clash Stage VFX layers, and Post-Fight Result Overlay;
## a 2-column outer-mirrored Build Engine (full-height FormationBoard beside LowerTrays with 720p scroll safety, or
## compact full-width CombatArtsSection in Diagram: Off so Duel Scroll expands); a hidden-until-opened Parchment Log
## Drawer ([FightLog], [FightLogView]); floating numbers & feed link overlays; and the playback strip.
## Every slot, chip and bar has a tooltip. The outcome is fixed before playback; the screen computes no combat
## ([FightPlayback] only adds up recorded events).
##
## Keys: Space play / pause, . and , next and previous event, 1 / 2 / 3 / 4 speed, S skip to the end, L toggle Fight Log
## drawer, M or Shift+L toggle Summary / Full log mode, Esc closes HitBreakdown -> LogDrawer -> screen (when ended) -> settings.

## Esc mid-fight: the map screen opens the settings-only game menu (design/ux/game-menu.md).
## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
var loc: Loc = null


func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()


func _tr(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	var l: Loc = _loc()
	return l.t(key, params, ctx) if l != null else key


func _tr_or(key: String, fallback: String, params: Dictionary = {}) -> String:
	var l: Loc = _loc()
	if l != null and l.has_key(key):
		var out: String = l.t(key, params)
		if out != key and not out.begins_with("[MISSING:"):
			return out
	var fb: String = fallback
	for k in params.keys():
		fb = fb.replace("{%s}" % str(k), str(params[k]))
	return fb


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
## Player changed the fight playback speed multiplier.
signal speed_changed(speed: float)
## The post-fight verdict (ResultOverlayBanner) became visible for the first time this fight (FP-06).
## [param won] is true when side A (the player) won. Emitted exactly once per [method open_fight]; listeners play the
## win / loss sting on this beat rather than on [signal closed].
signal fight_verdict_shown(won: bool)
## Player clicked the Autopsy Missed-Cast action to edit a specific art's guard or priority in CharacterWindow.
signal loadout_edit_requested(art_id: String)
## Emitted when exiting an Observer Mode spectator replay so listeners can reveal spoiler-deferred banner rows.
signal spectator_replay_closed(replay_id: String)

const _W := preload("res://src/ui/windows/window_ui_helpers.gd")
const DUEL_BACKDROP_SHADER := preload("res://src/ui/fight/shaders/duel_scroll_backdrop.gdshader")
## The one shared playback speed list (FP-07); keys 1-4 and the PlaybackStrip buttons map onto it in order.
const SPEEDS := [0.5, 1.0, 2.0, 4.0]
## Fallback for ui_hud.json `fight_screen.verdict_delay_ms`: how long the verdict card waits after a live KO so the
## 840 ms Heaven-Shatter flipbook and the winner's Dao-seal flare play uncovered (FP-06 / SJ-03).
const VERDICT_DELAY_MS_DEFAULT: int = 850
## Fallback for ui_hud.json `fight_screen.hit_stop_time_scale`: the fight-clock rate while a hit-stop freeze is
## active (FP-06 / SJ-04).
const HIT_STOP_TIME_SCALE_DEFAULT: float = 0.08
const PORTRAIT_SIZE_1080 := Vector2(200, 250)
const PORTRAIT_SIZE_720 := Vector2(145, 180)
const DUEL_MARGIN_H_1080: int = 40
const DUEL_MARGIN_H_720: int = 24
const DUEL_MARGIN_TOP_1080: int = 42
const DUEL_MARGIN_TOP_720: int = 18
const WARD_FRAME_GROW_1080: float = 14.0
const WARD_FRAME_GROW_720: float = 10.0
const FIGHTER_BAY_SEP_1080: int = 16
const FIGHTER_BAY_SEP_720: int = 12
const DUEL_SCROLL_BG := Color("#1A110B")
const DUEL_SCROLL_RIM := Color("#C9A25A")
const UNIT_SCRIM_BG := Color(0.086, 0.055, 0.035, 0.72)  # #160E09 @ 72%
const UNIT_SCRIM_RIM := Color(0.541, 0.427, 0.231, 0.48)
const VITALS_HUD_BG := Color(0.086, 0.055, 0.035, 0.90)
const VITALS_HUD_RIM := Color(0.541, 0.427, 0.231, 0.72)
const VITALS_DIVIDER_W_1080: float = 44.0
const VITALS_DIVIDER_W_720: float = 38.0
const LOG_DRAWER_SCRIM_BG := Color(0.05, 0.03, 0.02, 0.55)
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
const TRAY_PLATE_BG := Color("#221610")
const TRAY_PLATE_BORDER := Color("#8C6B38")
const TRAY_HEADER_GILT := Color("#C9A25A")
const TRAY_VALUE_BONE := Color("#EFE3C8")
const TRAY_EMPTY_MUTED := Color("#8E7B60", 0.55)
const DEFEATED_BORDER := Color("#6B2A26")
const DEFEATED_BADGE_BG := Color("#4A1416", 0.96)
const DEFEATED_BADGE_RIM := Color("#C9524C")
const DEFEATED_SEAL_BG := Color("#5C1417", 0.96)
const DEFEATED_SEAL_RIM := Color("#D8B164")
const ARENA_BACKDROP_TRIBULATION := "res://assets/art/ui_banners/arena_tribulation_sky.png"
const ARENA_BACKDROP_SECT := "res://assets/art/ui_banners/arena_sect_courtyard.png"
const ARENA_BACKDROP_PINE := "res://assets/art/ui_banners/arena_pine_ridge.png"
const ARENA_BACKDROP_MODULATE := Color(0.58, 0.54, 0.52, 0.92)
const VERDICT_PANEL_BG := Color("#1D110E", 0.96)
const SEAL_JADE_PATH := "res://assets/ui/ornaments/seal_jade.png"
const SEAL_VERMILION_PATH := "res://assets/ui/ornaments/seal_vermilion.png"
const LOG_INSET_BG := Color("#EFE9D8")
const LOG_MUTED_INK := Color("#5A4E40")
const LOG_EMPTY_INK := Color("#685A48")
const LOG_ACCENT_A := Color("#284177")
const LOG_ACCENT_B := Color("#8C3318")
const FLOAT_OUTLINE := Color("#140D08")
const FLOAT_SHADOW := Color("#0B0604")
const FLOAT_HEAL_COLOR := Color("#5EE37B")
const ART_FILTER_BANNER_BG := Color("#E6DCC2")
const ART_FILTER_BANNER_BORDER := Color("#6E4B2A")
const BREAKDOWN_HEADER_BG := Color("#1E140D")
const BREAKDOWN_BRASS := Color("#C9A25A")
const BREAKDOWN_TITLE := Color("#E8D2A0")
const BREAKDOWN_SUBTITLE := Color("#D4C4A8")
const BREAKDOWN_BODY_BG := Color("#EFE9D8")
const BREAKDOWN_INK := Color("#1E1812")
const BREAKDOWN_MUTED := Color("#5A4E3E")
const BREAKDOWN_DIVIDER := Color(0.541, 0.451, 0.333, 0.40)  # #8A7355 @ 40%

## Optional gate checked before handling fight hotkeys (returns true when a modal or locked tooltip owns input).
var modal_open_check: Callable = Callable()
## MP-01: when true, live fights (`fight.is_live_fight == true`) auto-start playback on open (Skip S & Pause Space intact).
var auto_play_live_fights: bool = true

var _cfg: Dictionary = {}
var _gd: GameData = null
var _settings: PlayerSettings = null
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
var _last_comp_hit_ms: Dictionary = {}  # "A:<comp_id>" -> last t_ms flashed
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
var _a11y_live_region: Label = null

var _situation := Label.new()
var _blind_badge := PanelContainer.new()
var _blind_badge_lbl := Label.new()
var _trib_badge := PanelContainer.new()
var _trib_badge_lbl := Label.new()
var _inspect_badge := PanelContainer.new()
var _inspect_badge_lbl := Label.new()
var _inspect_mode: bool = false
var _spectator_badge := PanelContainer.new()
var _spectator_badge_lbl := Label.new()
var _spectator_mode: bool = false
var _spectator_replay_id: String = ""
var _spectator_replay_kind: String = ""
var _entering_spectator_replay: bool = false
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
var _prep_belt_pill: Dictionary = {}
var _prep_belt_pills: Array = []
var _prep_busy: bool = false
var _prep_odds_busy: bool = false
var _prep_pending_edits: bool = false
var _prep_choices_state: Dictionary = {}
var _prep_beast_active: Dictionary = {}
var _prep_colony_deploy: Dictionary = {}
var _prep_formation_preset_id: String = ""
var _prep_saved_scroll_v: int = 0
var _filter_buttons: Dictionary = {}
var _overlay := Control.new()
var _float_overlay := Control.new()
var _breakdown_panel := PanelContainer.new()
var _breakdown_open: bool = false
var _breakdown_row: Dictionary = {}
var _board := TextureRect.new()
var _root_vbox: VBoxContainer = null
var _header_strip: Control = null
var _vitals_hud_bar := PanelContainer.new()
var _vitals_hud_row := HBoxContainer.new()
var _vitals_host_a := VBoxContainer.new()
var _vitals_divider := PanelContainer.new()
var _vitals_divider_lbl := Label.new()
var _vitals_host_b := VBoxContainer.new()
var _playback_strip: Control = null
var _duel_scroll := PanelContainer.new()
var _place_backdrop := TextureRect.new()
var _arena_backdrop := TextureRect.new()
var _arena_vignette := TextureRect.new()
var _backdrop_mat: ShaderMaterial = null
var _backdrop_white_tex: ImageTexture = null
var _backdrop_mode: String = "wash"
var _domain_layer := Control.new()
var _duel_margins := MarginContainer.new()
var _duel_content := HBoxContainer.new()
var _fighter_bay_a := HBoxContainer.new()
var _fighter_bay_b := HBoxContainer.new()
var _portrait_col_a := VBoxContainer.new()
var _portrait_col_b := VBoxContainer.new()
var _clash_spacer := Control.new()
var _portrait_stage_a := Control.new()
var _portrait_stage_b := Control.new()
var _ward_barrier_layer := Control.new()
var _ward_ring_a := Control.new()
var _ward_ring_b := Control.new()
var _portrait_a := Control.new()
var _portrait_b := Control.new()
var _sidekick_a := VBoxContainer.new()
var _sidekick_b := VBoxContainer.new()
var _vfx_stage := Control.new()
var _ribbon_layer := Control.new()
var _cutin_layer := Control.new()
var _result_overlay := PanelContainer.new()
var _result_overlay_key: String = ""
var _autopsy_tab: int = 0
var _act_transitions: Array[Dictionary] = []
var _act_ribbon: FightHudTelegraphs.ActTransitionRibbon = null
var _act_ribbon_active: Dictionary = {}
var _act_ribbon_timer: float = 0.0
var _build_engine_row := HBoxContainer.new()
var _log_drawer := Control.new()
var _log_drawer_scrim := ColorRect.new()
var _log_window: PanelContainer = null
var _log_close_btn: Button = null
var _log_drawer_btn := Button.new()
var _log_open: bool = false
var _log_title: Label = null
var _log_show_lbl: Label = null
var _prev_btn: Button = null
var _next_btn: Button = null
var _skip_btn: Button = null
var _autopsy_back_btn: Button = null
var _play := Button.new()
var _speed_buttons: Array[Button] = []
var _auto_pace: bool = true
var _auto_pace_effective_speed: float = 1.0
var _auto_pace_btn := Button.new()
var _time := Label.new()
var _scrub := HSlider.new()
var _scrub_markers_bar := Control.new()
var _result := Label.new()
var _back := Button.new()
var _syncing: bool = false
var _live_render_tick: bool = false
var _strips: Array[TextureRect] = []  # the carved strips behind the header and the playback bar (the top bar's)
var _vignette := TextureRect.new()  # a soft darkening at the board's edges (depth, as in the picked mock-up)
var _plate: StyleBoxFlat = null  # the floating numbers' plate (fight-screen.md Accessibility)
var _vfx_layer := FightVfxLayer.new()
var _sfx_mixer := CombatSfxMixer.new()
var _audio_manager: AudioManager = null
var _vfx_recipes: Dictionary = {}
var _sfx_recipes: Dictionary = {}
var _vfx_last_t: float = 0.0
var _vfx_last_row_idx: int = -1
var _ward_prev_active: Dictionary = {"A": false, "B": false}
var _ward_prev_ratio: Dictionary = {"A": 0.0, "B": 0.0}
var _ward_prev_count: Dictionary = {"A": 0, "B": 0}
var _ward_prev_outer_id: Dictionary = {"A": "", "B": ""}
var _state_callouts: Array[Dictionary] = []
var _ko_climax_played: bool = false
var _duel_momentum: String = "opening"
## Seconds left before the verdict card may appear after a live KO (0 = no hold pending).
var _verdict_delay_remaining: float = 0.0
## True once [signal fight_verdict_shown] fired for the current fight.
var _verdict_emitted: bool = false
## Cached `--shots` / `--shot-and-quit` detection (-1 unknown, 0 no, 1 yes).
var _shot_run_cache: int = -1
## Forces the live KO verdict hold even headless or in shot runs (deterministic tests of the hold itself).
var force_verdict_delay: bool = false


func _init() -> void:
	visible = false
	color = Color("#2A1A12")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_board.name = "BoardTexture"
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
	_vignette.name = "BoardVignette"
	_vignette.texture = vt
	_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_vignette)
	_a11y_live_region = _W.make_live_label(self, "FightLiveRegion", AccessibilityServer.LIVE_POLITE)
	_a11y_live_region.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_a11y_live_region.custom_minimum_size = Vector2(1.0, 1.0)
	_a11y_live_region.offset_left = -10000.0
	_a11y_live_region.offset_top = -10000.0
	_a11y_live_region.offset_right = -9999.0
	_a11y_live_region.offset_bottom = -9999.0
	_plate = _W.sb(Color(0.08, 0.05, 0.03, 0.78), Color.WHITE, 1, 4, 0, 0)

	# 1x1 white fallback texture so PlaceBackdropRect shader always executes even without a place painting
	var wimg := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	wimg.fill(Color.WHITE)
	_backdrop_white_tex = ImageTexture.create_from_image(wimg)

	_root_vbox = _W.vbox(self, 6, "RootVBox")
	_root_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_vbox.offset_left = 12
	_root_vbox.offset_top = 10
	_root_vbox.offset_right = -12
	_root_vbox.offset_bottom = -10
	_root_vbox.minimum_size_changed.connect(_clamp_root_vbox.call_deferred)

	# --- 1. Header Strip ---
	var head: HBoxContainer = _strip_row(_root_vbox, "HeaderStrip")
	_header_strip = head.get_parent() as Control
	head.add_theme_constant_override("separation", 10)
	var sit_tex: Texture2D = UiSymbols.tex("badge_combat_jian")
	if sit_tex != null:
		var sit_ic := _W.tex_rect(head, sit_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "SituationIcon")
		sit_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sit_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_situation.theme_type_variation = &"WoodHeading"
	head.add_child(_situation)
	_setup_hdr_badge(
		head,
		_blind_badge,
		_blind_badge_lbl,
		"BlindBadge",
		"BlindBadgeLabel",
		TRAY_PLATE_BG,
		TRAY_PLATE_BORDER,
		Color("#F4E5C0"),
		12,
		8,
		false,
		_blind_badge_text(),
		{
			"title": _tr("ui.fight.blind_encounter_prep_off"),
			"summary": _tr("ui.fight.fight_preparation_talismans_are_skipped_in_b")
		},
		"status_warn"
	)
	_setup_hdr_badge(
		head,
		_trib_badge,
		_trib_badge_lbl,
		"TribulationWaveBadge",
		"TribulationWaveLabel",
		TRAY_PLATE_BG,
		Color("#C9A25A"),
		Color("#F4F1E8"),
		12,
		8,
		false,
		"",
		null,
		"trait:tribulation_survivor"
	)
	_setup_hdr_badge(
		head,
		_inspect_badge,
		_inspect_badge_lbl,
		"InspectModeBadge",
		"InspectModeLabel",
		Color("#1D2A38"),
		Color("#E8D9B5"),
		Color("#F4F1E8"),
		12,
		8,
		false,
		_tr("ui.fight.inspect_r3"),
		null,
		"badge_star_dao"
	)
	var spec_ic_id: String = "badge_observer_eye" if UiSymbols.tex("badge_observer_eye") != null else "badge_star_dao"
	_setup_hdr_badge(
		head,
		_spectator_badge,
		_spectator_badge_lbl,
		"SpectatorModeBadge",
		"SpectatorModeLabel",
		Color("#2C2115"),
		Color("#C9A25A"),
		Color("#F4E5C0"),
		12,
		8,
		false,
		"",
		null,
		spec_ic_id
	)
	for pair in [
		[_clock, "ui.fight.the_fight_clock_seconds_since_the_fight_bega"],
		[_pulse, "ui.fight.pulses_so_far_once_a_second_each_side_regene"]
	]:
		var l: Label = pair[0]
		l.theme_type_variation = &"WoodLabel"
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		TooltipLayer.set_tip(l, _tr(pair[1]))
		head.add_child(l)
	_pulse.visible = false
	_playback_state.theme_type_variation = &"WoodLabel"
	_setup_hdr_badge(
		head,
		_playback_pill,
		_playback_state,
		"PlaybackPill",
		"PlaybackState",
		TRAY_PLATE_BG,
		Color("#C9A25A"),
		Color("#EFE3C8"),
		14,
		10,
		true
	)
	_diagram_toggle.name = "DiagramToggle"
	_W.ctl(
		_diagram_toggle,
		{
			"toggle": true,
			"pressed": _show_formation_diagram,
			"sfv": Control.SIZE_SHRINK_CENTER,
			"tip": _tr("ui.fight.toggle_between_the_combat_formation_diagram")
		}
	)
	_diagram_toggle.toggled.connect(_on_diagram_toggle_pressed)
	_sync_diagram_toggle_ui()
	head.add_child(_diagram_toggle)
	head.add_child(_W.ctl(Control.new(), {"sfh": Control.SIZE_EXPAND_FILL}))
	_result.theme_type_variation = &"WoodHeading"
	_W.ctl(_result, {"halign": HORIZONTAL_ALIGNMENT_CENTER, "sfv": Control.SIZE_SHRINK_CENTER})
	head.add_child(_result)
	head.add_child(_W.ctl(Control.new(), {"sfh": Control.SIZE_EXPAND_FILL}))
	_foe_realm.theme_type_variation = &"WoodLabel"
	_foe_realm.text = ""
	_W.ctl(_foe_realm, {"sfv": Control.SIZE_SHRINK_CENTER, "vis": false})
	head.add_child(_foe_realm)

	# --- 1B. Fighting-Game Top Vitals HUD Bar (directly above DuelScrollPanel) ---
	_vitals_hud_bar.name = "FightVitalsHudBar"
	_vitals_hud_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vitals_hud_bar.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_vitals_hud_bar.mouse_filter = Control.MOUSE_FILTER_PASS
	_vitals_hud_bar.add_theme_stylebox_override(&"panel", _W.sb(VITALS_HUD_BG, VITALS_HUD_RIM, 1, 3, 6, 2))
	_vitals_hud_bar.item_rect_changed.connect(_overlay.queue_redraw)
	_vitals_hud_bar.item_rect_changed.connect(_float_overlay.queue_redraw)
	_root_vbox.add_child(_vitals_hud_bar)

	_vitals_hud_row.name = "FightVitalsHudRow"
	_vitals_hud_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vitals_hud_row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_vitals_hud_row.add_theme_constant_override("separation", 8)
	_vitals_hud_row.mouse_filter = Control.MOUSE_FILTER_PASS
	_vitals_hud_bar.add_child(_vitals_hud_row)

	_vitals_host_a.name = "VitalsHostA"
	_vitals_host_a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vitals_host_a.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_vitals_host_a.add_theme_constant_override("separation", 0)
	_vitals_host_a.mouse_filter = Control.MOUSE_FILTER_PASS
	_vitals_hud_row.add_child(_vitals_host_a)

	_vitals_divider.name = "VitalsCenterDivider"
	_vitals_divider.custom_minimum_size = Vector2(VITALS_DIVIDER_W_1080, 34.0)
	_vitals_divider.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_vitals_divider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_vitals_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vitals_divider.add_theme_stylebox_override(&"panel", _W.sb(Color("#1A0F0A", 0.96), DUEL_SCROLL_RIM, 2, 4, 4, 2))
	_vitals_divider_lbl.name = "VitalsVsLabel"
	_vitals_divider_lbl.text = "VS"
	_vitals_divider_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vitals_divider_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_vitals_divider_lbl.theme_type_variation = &"WoodHeading"
	_vitals_divider_lbl.add_theme_font_size_override("font_size", 14)
	_vitals_divider_lbl.add_theme_color_override("font_color", Color("#F2DC9B"))
	_vitals_divider_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vitals_divider.add_child(_vitals_divider_lbl)
	_vitals_hud_row.add_child(_vitals_divider)

	_vitals_host_b.name = "VitalsHostB"
	_vitals_host_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vitals_host_b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_vitals_host_b.add_theme_constant_override("separation", 0)
	_vitals_host_b.mouse_filter = Control.MOUSE_FILTER_PASS
	_vitals_hud_row.add_child(_vitals_host_b)

	# --- 2. Duel Scroll Panel (Top Stage) ---
	_duel_scroll.name = "DuelScrollPanel"
	_duel_scroll.clip_contents = true
	_duel_scroll.z_index = 0
	_duel_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_duel_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_duel_scroll.size_flags_stretch_ratio = 1.06
	_duel_scroll.accessibility_name = _tr("ui.fight.duel_scroll_a11y")
	_duel_scroll.add_theme_stylebox_override(&"panel", _W.sb(DUEL_SCROLL_BG, DUEL_SCROLL_RIM, 2, 3, 2, 2))
	_duel_scroll.item_rect_changed.connect(_layout_ward_barriers)
	_duel_scroll.item_rect_changed.connect(_float_overlay.queue_redraw)
	_root_vbox.add_child(_duel_scroll)

	# Backdrop texture + ShaderMaterial (z=0)
	_place_backdrop.name = "PlaceBackdropRect"
	_place_backdrop.texture = _backdrop_white_tex
	_place_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_place_backdrop.stretch_mode = TextureRect.STRETCH_SCALE
	_place_backdrop.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_place_backdrop.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_place_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place_backdrop.z_as_relative = false
	_place_backdrop.z_index = 0
	_backdrop_mat = ShaderMaterial.new()
	_backdrop_mat.shader = DUEL_BACKDROP_SHADER
	_place_backdrop.material = _backdrop_mat
	_duel_scroll.add_child(_place_backdrop)

	# Painted Duel Arena Backdrop (z=0, shown behind portraits & VFX when no place painting is loaded)
	_arena_backdrop.name = "ArenaBackdropRect"
	_arena_backdrop.visible = false
	_arena_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_arena_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_arena_backdrop.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_arena_backdrop.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_arena_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arena_backdrop.self_modulate = ARENA_BACKDROP_MODULATE
	_arena_backdrop.z_as_relative = false
	_arena_backdrop.z_index = 0
	var arena_grad := Gradient.new()
	arena_grad.set_color(0, Color(0.071, 0.043, 0.027, 0.0))
	arena_grad.set_color(1, Color(0.071, 0.043, 0.027, 0.78))
	arena_grad.add_point(0.52, Color(0.071, 0.043, 0.027, 0.16))
	var avt := GradientTexture2D.new()
	avt.gradient = arena_grad
	avt.fill = GradientTexture2D.FILL_RADIAL
	avt.fill_from = Vector2(0.5, 0.5)
	avt.fill_to = Vector2(1.08, 1.08)
	_arena_vignette.name = "ArenaBackdropVignette"
	_arena_vignette.texture = avt
	_arena_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_arena_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_arena_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_arena_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arena_backdrop.add_child(_arena_vignette)
	_duel_scroll.add_child(_arena_backdrop)

	# DomainBackdropLayer (z=1)
	_domain_layer.name = "DomainBackdropLayer"
	_domain_layer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_domain_layer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_domain_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_domain_layer.z_as_relative = false
	_domain_layer.z_index = 1
	_duel_scroll.add_child(_domain_layer)

	# DuelScrollContent inside margins (z=2)
	_duel_margins.name = "DuelScrollMargins"
	_duel_margins.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_duel_margins.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_duel_margins.mouse_filter = Control.MOUSE_FILTER_PASS
	_duel_margins.z_as_relative = false
	_duel_margins.z_index = 2
	_duel_margins.add_theme_constant_override("margin_left", DUEL_MARGIN_H_1080)
	_duel_margins.add_theme_constant_override("margin_right", DUEL_MARGIN_H_1080)
	_duel_margins.add_theme_constant_override("margin_top", DUEL_MARGIN_TOP_1080)
	_duel_margins.add_theme_constant_override("margin_bottom", 12)
	_duel_scroll.add_child(_duel_margins)

	_duel_content.name = "DuelScrollContent"
	_duel_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_duel_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_duel_content.add_theme_constant_override("separation", 6)
	_duel_content.mouse_filter = Control.MOUSE_FILTER_PASS
	_duel_margins.add_child(_duel_content)

	_fighter_bay_a.name = "FighterBayA"
	_fighter_bay_a.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_fighter_bay_a.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_fighter_bay_a.add_theme_constant_override("separation", FIGHTER_BAY_SEP_1080)
	_fighter_bay_a.mouse_filter = Control.MOUSE_FILTER_PASS
	_fighter_bay_a.item_rect_changed.connect(_overlay.queue_redraw)
	_fighter_bay_a.item_rect_changed.connect(_float_overlay.queue_redraw)
	_fighter_bay_a.item_rect_changed.connect(_layout_ward_barriers)
	_duel_content.add_child(_fighter_bay_a)

	_clash_spacer.name = "ClashStageSpacer"
	_clash_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clash_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_clash_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_duel_content.add_child(_clash_spacer)

	_fighter_bay_b.name = "FighterBayB"
	_fighter_bay_b.size_flags_horizontal = Control.SIZE_SHRINK_END
	_fighter_bay_b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_fighter_bay_b.add_theme_constant_override("separation", FIGHTER_BAY_SEP_1080)
	_fighter_bay_b.mouse_filter = Control.MOUSE_FILTER_PASS
	_fighter_bay_b.item_rect_changed.connect(_overlay.queue_redraw)
	_fighter_bay_b.item_rect_changed.connect(_float_overlay.queue_redraw)
	_fighter_bay_b.item_rect_changed.connect(_layout_ward_barriers)
	_duel_content.add_child(_fighter_bay_b)

	# Initialize PortraitStages & persistent VFX anchor hosts for Side A and Side B
	_setup_portrait_stage("A", _portrait_stage_a, _portrait_a, _sidekick_a)
	_portrait_stage_a.item_rect_changed.connect(_layout_ward_barriers)
	_portrait_stage_a.item_rect_changed.connect(_float_overlay.queue_redraw)
	_portrait_col_a.name = "PortraitColA"
	_portrait_col_a.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_portrait_col_a.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_portrait_col_a.alignment = BoxContainer.ALIGNMENT_BEGIN
	_portrait_col_a.add_theme_constant_override("separation", FIGHTER_BAY_SEP_1080)
	_portrait_col_a.mouse_filter = Control.MOUSE_FILTER_PASS
	_portrait_col_a.item_rect_changed.connect(_layout_ward_barriers)
	_portrait_col_a.item_rect_changed.connect(_float_overlay.queue_redraw)
	_portrait_col_a.add_child(_portrait_stage_a)
	_portrait_col_a.add_child(_sidekick_a)
	_fighter_bay_a.add_child(_portrait_col_a)

	_setup_portrait_stage("B", _portrait_stage_b, _portrait_b, _sidekick_b)
	_portrait_stage_b.item_rect_changed.connect(_layout_ward_barriers)
	_portrait_stage_b.item_rect_changed.connect(_float_overlay.queue_redraw)
	_portrait_col_b.name = "PortraitColB"
	_portrait_col_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_portrait_col_b.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_portrait_col_b.alignment = BoxContainer.ALIGNMENT_BEGIN
	_portrait_col_b.add_theme_constant_override("separation", FIGHTER_BAY_SEP_1080)
	_portrait_col_b.mouse_filter = Control.MOUSE_FILTER_PASS
	_portrait_col_b.item_rect_changed.connect(_layout_ward_barriers)
	_portrait_col_b.item_rect_changed.connect(_float_overlay.queue_redraw)
	_portrait_col_b.add_child(_portrait_stage_b)
	_portrait_col_b.add_child(_sidekick_b)
	_fighter_bay_b.add_child(_portrait_col_b)

	# Option B Rectangular Portrait Ward Barrier Layer (z=4, wraps outer edge of PortraitAnchorA/B)
	_ward_barrier_layer.name = "WardBarrierLayer"
	_ward_barrier_layer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ward_barrier_layer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_ward_barrier_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ward_barrier_layer.z_as_relative = false
	_ward_barrier_layer.z_index = 4
	_ward_barrier_layer.resized.connect(_layout_ward_barriers)
	_ward_barrier_layer.item_rect_changed.connect(_layout_ward_barriers)
	_duel_scroll.add_child(_ward_barrier_layer)
	_setup_ward_barrier_anchor("A", _ward_ring_a)
	_setup_ward_barrier_anchor("B", _ward_ring_b)
	_layout_ward_barriers()

	# VfxStage (z=5)
	_vfx_stage.name = "VfxStage"
	_vfx_stage.clip_contents = true
	_vfx_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vfx_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_vfx_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vfx_stage.z_as_relative = false
	_vfx_stage.z_index = 5
	_duel_scroll.add_child(_vfx_stage)

	# CalligraphyRibbonLayer (z=7, upper Clash Stage horizontal band)
	_ribbon_layer.name = "CalligraphyRibbonLayer"
	_ribbon_layer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ribbon_layer.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_ribbon_layer.custom_minimum_size = Vector2(0, 72)
	_ribbon_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ribbon_layer.z_as_relative = false
	_ribbon_layer.z_index = 7
	_duel_scroll.add_child(_ribbon_layer)
	_act_ribbon = FightHudTelegraphs.ActTransitionRibbon.new()
	_act_ribbon.visible = false
	_ribbon_layer.add_child(_act_ribbon)

	# Tier3CutInLayer (z=8)
	_cutin_layer.name = "Tier3CutInLayer"
	_cutin_layer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cutin_layer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_cutin_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cutin_layer.z_as_relative = false
	_cutin_layer.z_index = 8
	_duel_scroll.add_child(_cutin_layer)

	# ResultOverlayBanner (z=9, centered inside DuelScrollPanel when ended() && !is_log_open())
	_result_overlay.name = "ResultOverlayBanner"
	_result_overlay.visible = false
	_result_overlay.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_result_overlay.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_result_overlay.custom_minimum_size = Vector2(400, 0)
	_result_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_result_overlay.z_as_relative = false
	_result_overlay.z_index = 9
	var rsb := _W.sb(VERDICT_PANEL_BG, Color("#C9A25A"), 2, 4, 20, 14, 12, Color(0.03, 0.015, 0.008, 0.72))
	rsb.shadow_offset = Vector2(0, 4)
	_result_overlay.add_theme_stylebox_override(&"panel", rsb)
	_result_overlay.draw.connect(_draw_result_flourishes)
	_duel_scroll.add_child(_result_overlay)

	# --- 3. Bottom 2-Column Outer-Mirrored Build Engine ---
	_build_engine_row.name = "BuildEngineRow"
	_build_engine_row.add_theme_constant_override("separation", 12)
	_build_engine_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build_engine_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_engine_row.size_flags_stretch_ratio = 1.0
	_build_engine_row.z_index = 2
	_build_engine_row.item_rect_changed.connect(_overlay.queue_redraw)
	_root_vbox.add_child(_build_engine_row)
	_cols["A"] = _column_shell(_build_engine_row, "PlayerBay")
	_cols["B"] = _column_shell(_build_engine_row, "FoeBay")

	# --- 4. Playback Strip ---
	var bar: HBoxContainer = _strip_row(_root_vbox, "PlaybackStrip")
	_playback_strip = bar.get_parent() as Control
	bar.add_theme_constant_override("separation", 6)
	_prev_btn = _button(bar, "◀◀", _tr("ui.fight.previous_event"), func(): _step(-1))
	_style_playback_btn(_prev_btn, false, 6.0)
	_play.text = _tr("ui.fight.play")
	TooltipLayer.set_tip(_play, _tr("ui.fight.play_pause_space"))
	_play.pressed.connect(_toggle)
	_style_playback_btn(_play, true, 10.0)
	bar.add_child(_play)
	_next_btn = _button(bar, "▶▶", _tr("ui.fight.next_event"), func(): _step(1))
	_style_playback_btn(_next_btn, false, 6.0)
	var speed_group := ButtonGroup.new()
	for i in SPEEDS.size():
		var sp: float = SPEEDS[i]
		var sp_label: String = ("%.1f×" % sp) if sp < 1.0 else ("%d×" % int(sp))
		var sp_name: String = "SpeedBtn_05x" if is_equal_approx(sp, 0.5) else ("SpeedBtn_%dx" % int(sp))
		var sp_btn := _W.btn(
			bar,
			sp_label,
			func(): _set_speed(sp),
			sp_name,
			&"",
			Vector2(0, 32),
			_tr("ui.fight.speed", {"p0": i + 1})
		)
		sp_btn.toggle_mode = true
		sp_btn.button_group = speed_group
		sp_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sp_btn.button_pressed = is_equal_approx(_speed, sp)
		_W.style_active_tab(sp_btn, sp_btn.button_pressed, true)
		_speed_buttons.append(sp_btn)
	_auto_pace_btn.name = "AutoPaceBtn"
	_W.ctl(
		_auto_pace_btn,
		{
			"toggle": true,
			"pressed": _auto_pace,
			"min": Vector2(168, 32),
			"sfv": Control.SIZE_SHRINK_CENTER,
			"tip": _tr_or(
				"ui.fight.auto_pace_tip",
				"Automatically cruises at 2.5x during quiet intervals and eases to 1.0x for major casts and act transitions."
			),
		}
	)
	_auto_pace_btn.toggled.connect(func(on: bool): set_auto_pace(on))
	_sync_auto_pace_ui()
	bar.add_child(_auto_pace_btn)
	_skip_btn = _button(bar, _tr("ui.fight.skip_to_result"), _tr("ui.fight.skip_to_the_end_s"), _skip)
	_style_playback_btn(_skip_btn, false, 8.0)
	_autopsy_back_btn = _button(
		bar,
		_tr_or("ui.fight.return_to_autopsy", "Autopsy"),
		_tr_or("ui.fight.return_to_autopsy_tip", "Return to the Post-Fight Autopsy Scorecard (S)."),
		_skip
	)
	_autopsy_back_btn.name = "ReturnToAutopsyBtn"
	_style_playback_btn(_autopsy_back_btn, false, 8.0)
	_autopsy_back_btn.visible = false
	var scrub_box := VBoxContainer.new()
	scrub_box.name = "ScrubTimelineBox"
	scrub_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scrub_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	scrub_box.add_theme_constant_override(&"separation", 1)
	bar.add_child(scrub_box)
	_W.ctl(
		_scrub,
		{
			"sfh": Control.SIZE_EXPAND_FILL,
			"sfv": Control.SIZE_SHRINK_CENTER,
			"tip": _tr("ui.fight.the_timeline_drag_to_any_moment_of_the_fight")
		}
	)
	_scrub.set_meta(&"ui_audio_silent", true)
	_scrub.step = 1.0
	_scrub.value_changed.connect(
		func(val: float):
			if not _syncing:
				_seek(val)
	)
	scrub_box.add_child(_scrub)
	_scrub_markers_bar.name = "ScrubTurningPointsBar"
	_scrub_markers_bar.custom_minimum_size = Vector2(0, 8)
	_scrub_markers_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scrub_markers_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_scrub_markers_bar.mouse_filter = Control.MOUSE_FILTER_PASS
	_scrub_markers_bar.draw.connect(_draw_scrub_turning_points)
	scrub_box.add_child(_scrub_markers_bar)
	_time.theme_type_variation = &"WoodLabel"
	var time_box := _W.panel(bar, _W.sb(Color(0.1, 0.06, 0.04, 0.9), Color(0.79, 0.64, 0.35, 0.8), 1, 3, 10, 2))
	time_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	time_box.add_child(_time)
	_log_drawer_btn.name = "LogDrawerBtn"
	_W.ctl(
		_log_drawer_btn,
		{
			"toggle": true,
			"pressed": false,
			"min": Vector2(0, 32),
			"sfv": Control.SIZE_SHRINK_CENTER,
			"tip": _tr("ui.fight.open_log_tip")
		}
	)
	_log_drawer_btn.toggled.connect(func(on: bool): set_log_open(on))
	_sync_log_drawer_btn()
	bar.add_child(_log_drawer_btn)
	_back.text = _back_button_label()
	_back.visible = true
	_style_playback_btn(_back, false, 10.0)
	_back.pressed.connect(close_screen)
	bar.add_child(_back)

	# --- 5. Full-Screen Overlays (LinkOverlay z=10, FloatNumOverlay z=15) ---
	for ov_spec in [[_overlay, "LinkOverlay", 10, _draw_overlay], [_float_overlay, "FloatNumOverlay", 15, _draw_float_overlay]]:
		var ov: Control = ov_spec[0]
		ov.name = ov_spec[1]
		ov.set_anchors_preset(Control.PRESET_FULL_RECT)
		ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ov.z_as_relative = false
		ov.z_index = ov_spec[2]
		ov.clip_contents = false
		ov.draw.connect(ov_spec[3])
		ov.resized.connect(ov.queue_redraw)
		add_child(ov)

	# --- 6. Hidden-Until-Opened Parchment Log Drawer (z=18) ---
	_build_log_drawer()

	# --- 7. HitBreakdownPanel (z=20, cleanly above LogDrawer) ---
	_breakdown_panel.name = "HitBreakdownPanel"
	_breakdown_panel.visible = false
	_breakdown_panel.z_as_relative = false
	_breakdown_panel.z_index = 20
	_breakdown_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_breakdown_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_breakdown_panel.grow_vertical = Control.GROW_DIRECTION_END
	_breakdown_panel.offset_top = 120
	_breakdown_panel.custom_minimum_size = Vector2(420, 0)
	_breakdown_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var bdsb := _W.sb(BREAKDOWN_HEADER_BG, BREAKDOWN_BRASS, 2, 4, 0, 0, 10, Color(0.04, 0.02, 0.01, 0.55))
	bdsb.shadow_offset = Vector2(0, 4)
	_breakdown_panel.add_theme_stylebox_override(&"panel", bdsb)
	add_child(_breakdown_panel)

	# --- 8. FightPrepOverlay (z=25) ---
	_prep_overlay.name = "FightPrepOverlay"
	_prep_overlay.visible = false
	_prep_overlay.z_as_relative = false
	_prep_overlay.z_index = 25
	_prep_overlay.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_prep_overlay.grow_horizontal = Control.GROW_DIRECTION_END
	_prep_overlay.grow_vertical = Control.GROW_DIRECTION_END
	_prep_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_prep_overlay.add_theme_stylebox_override(&"panel", _W.sb(Color("#1C130E", 0.98), Color("#C9A25A"), 2, 6, 18, 14))
	add_child(_prep_overlay)
	_vfx_layer.name = "FightVfxLayer"
	add_child(_vfx_layer)
	_vfx_layer.configure(vfx_anchors(), _vfx_recipes)
	_bind_vfx_camera_and_signals()
	_sfx_mixer.name = "CombatSfxMixer"
	add_child(_sfx_mixer)
	_sfx_mixer.configure(_sfx_recipes, _audio_manager)
	resized.connect(_on_resized)


func _setup_portrait_stage(
	side: String,
	stage: Control,
	portrait_anchor: Control,
	sidekick_anchor: VBoxContainer
) -> void:
	stage.name = "PortraitStage" + side
	stage.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	stage.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	stage.custom_minimum_size = PORTRAIT_SIZE_1080
	stage.clip_contents = false
	stage.z_index = -1  # portrait_anchor at z=2 lands globally at z=3 (between UnitInfoScrim z=2 and WardBarrier z=4)
	stage.mouse_filter = Control.MOUSE_FILTER_PASS

	portrait_anchor.name = "PortraitAnchor" + side
	portrait_anchor.set_anchors_preset(Control.PRESET_FULL_RECT)
	portrait_anchor.mouse_filter = Control.MOUSE_FILTER_PASS
	portrait_anchor.z_index = 2
	stage.add_child(portrait_anchor)

	sidekick_anchor.name = "SidekickAnchor" + side
	sidekick_anchor.visible = false
	sidekick_anchor.custom_minimum_size = Vector2.ZERO
	sidekick_anchor.size_flags_horizontal = Control.SIZE_SHRINK_END if side == "B" else Control.SIZE_SHRINK_BEGIN
	sidekick_anchor.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	sidekick_anchor.mouse_filter = Control.MOUSE_FILTER_PASS
	sidekick_anchor.z_as_relative = false
	sidekick_anchor.z_index = 4


func _setup_ward_barrier_anchor(side: String, ward_ring: Control) -> void:
	ward_ring.name = "WardRingAnchor" + side
	ward_ring.set_anchors_preset(Control.PRESET_TOP_LEFT)
	ward_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ward_ring.z_as_relative = false
	ward_ring.z_index = 4
	ward_ring.visible = false
	var init_sz := PORTRAIT_SIZE_1080 + Vector2(WARD_FRAME_GROW_1080 * 2.0, WARD_FRAME_GROW_1080 * 2.0)
	ward_ring.custom_minimum_size = init_sz
	ward_ring.offset_left = 0.0
	ward_ring.offset_top = 0.0
	ward_ring.offset_right = init_sz.x
	ward_ring.offset_bottom = init_sz.y
	_ward_barrier_layer.add_child(ward_ring)


## Positions Option B Rectangular Portrait Ward Barrier Frames symmetrically around the outer edge
## of PortraitAnchorA / PortraitAnchorB (grow +14 px @1080p, +10 px @720p, z=4, zero UnitInfoScrim overlap).
func _layout_ward_barriers() -> void:
	if not is_instance_valid(_ward_barrier_layer):
		return
	var short: bool = _is_short_screen()
	var grow_px: float = WARD_FRAME_GROW_720 if short else WARD_FRAME_GROW_1080
	var psz: Vector2 = _portrait_size()
	var margin_x: float = float(DUEL_MARGIN_H_720 if short else DUEL_MARGIN_H_1080)

	var layer_sz: Vector2 = _ward_barrier_layer.size
	if layer_sz.x <= 1.0 or layer_sz.y <= 1.0:
		layer_sz = _duel_scroll.size
	if layer_sz.x <= 1.0 or layer_sz.y <= 1.0:
		layer_sz = Vector2(1256.0, 294.0) if short else Vector2(1892.0, 472.0)

	var fallback_y: float = float(DUEL_MARGIN_TOP_720 if short else DUEL_MARGIN_TOP_1080)
	var fallback_rects: Dictionary = {
		"A": Rect2(Vector2(margin_x, fallback_y), psz).grow(grow_px),
		"B": Rect2(Vector2(layer_sz.x - margin_x - psz.x, fallback_y), psz).grow(grow_px),
	}

	var inv := Transform2D.IDENTITY
	var can_project: bool = _ward_barrier_layer.is_inside_tree()
	if can_project:
		inv = _ward_barrier_layer.get_global_transform().affine_inverse()

	for pair in [["A", _portrait_a, _ward_ring_a], ["B", _portrait_b, _ward_ring_b]]:
		var side_k: String = str(pair[0])
		var pstage: Control = pair[1] as Control
		var wr: Control = pair[2] as Control
		var target_rect: Rect2 = fallback_rects[side_k] as Rect2
		if can_project and is_instance_valid(pstage) and pstage.is_inside_tree() and pstage.size.x > 1.0 and pstage.size.y > 1.0:
			var pr_g: Rect2 = pstage.get_global_rect()
			var tl: Vector2 = inv * pr_g.position
			var br: Vector2 = inv * pr_g.end
			target_rect = Rect2(tl, br - tl).grow(grow_px)
		var snapped_sz := Vector2(roundf(target_rect.size.x), roundf(target_rect.size.y))
		var snapped_pos := Vector2(roundf(target_rect.position.x), roundf(target_rect.position.y))
		wr.custom_minimum_size = snapped_sz
		if wr.is_node_ready():
			wr.size = snapped_sz
			wr.position = snapped_pos
		else:
			wr.set_anchors_preset(Control.PRESET_TOP_LEFT)
			wr.offset_left = snapped_pos.x
			wr.offset_top = snapped_pos.y
			wr.offset_right = snapped_pos.x + snapped_sz.x
			wr.offset_bottom = snapped_pos.y + snapped_sz.y


func _build_log_drawer() -> void:
	_log_drawer.name = "LogDrawer"
	_log_drawer.visible = false
	_log_drawer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_log_drawer.mouse_filter = Control.MOUSE_FILTER_STOP
	_log_drawer.z_as_relative = false
	_log_drawer.z_index = 18
	add_child(_log_drawer)

	_log_drawer_scrim.name = "LogDrawerScrim"
	_log_drawer_scrim.color = LOG_DRAWER_SCRIM_BG
	_log_drawer_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_log_drawer_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_log_drawer_scrim.gui_input.connect(
		func(ev: InputEvent):
			if (
				ev is InputEventMouseButton
				and ev.pressed
				and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
			):
				set_log_open(false)
				_log_drawer_scrim.accept_event()
	)
	_log_drawer.add_child(_log_drawer_scrim)

	_log_window = _W.panel(_log_drawer, null, "LogWindow", false)
	_log_window.theme_type_variation = &"WindowPanel"
	_log_window.clip_contents = true
	_log_window.mouse_filter = Control.MOUSE_FILTER_STOP

	var centre := _W.vbox(_log_window, 6)
	var title_row := _W.hbox(centre, 8)
	_log_title = _W.lbl(title_row, _tr("ui.fight.fight_log").to_upper(), 0, null, false, &"HeadingLabel", "FightLogTitle", true)
	_build_log_filters(centre, title_row)
	_log_close_btn = _W.btn(
		title_row,
		_tr("ui.fight.close_log"),
		func(): set_log_open(false),
		"LogCloseBtn",
		&"",
		Vector2(32, 32),
		_tr("ui.fight.open_log_tip")
	)
	_log_close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_log_close_btn.accessibility_name = _tr("ui.fight.close_log")
	var close_sb := _W.sb(Color("#2C1C13"), Color("#8A6D3B"), 1, 3, 10, 4)
	_W.apply_btn_styles(
		_log_close_btn,
		close_sb,
		_W.sb_dup(close_sb, Color("#3D271B"), Color("#C9A25A")),
		_W.sb_dup(close_sb, Color("#1C110B"), Color("#C9A25A")),
		null,
		false,
		{"all": Color("#E8D9B5")},
		13
	)
	_W.filigree_rule(centre, 8.0, "LogHeaderFiligree")

	_art_filter_banner.name = "LogArtFilterBanner"
	_art_filter_banner.visible = false
	var afb_sb := _W.sb(ART_FILTER_BANNER_BG, ART_FILTER_BANNER_BORDER, 1, 3, 8, 4)
	afb_sb.content_margin_right = 6
	_art_filter_banner.add_theme_stylebox_override(&"panel", afb_sb)
	var afb_row := _W.hbox(_art_filter_banner, 8)
	_art_filter_label.name = "LogArtFilterLabel"
	_art_filter_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_W.ctl(
		_art_filter_label,
		{"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_SHRINK_CENTER, "fs": 13, "fc": BREAKDOWN_INK}
	)
	afb_row.add_child(_art_filter_label)
	_art_filter_clear_btn.name = "LogArtFilterClearBtn"
	_art_filter_clear_btn.text = _tr("ui.fight.show_all")
	_W.ctl(
		_art_filter_clear_btn,
		{
			"min": Vector2(76, 32),
			"sfv": Control.SIZE_SHRINK_CENTER,
			"tip": _tr("ui.fight.clear_the_art_filter_and_show_all_fight_log")
		}
	)
	var clr_sb := _W.sb(Color("#4A3828"), Color("#B08D57"), 1, 3, 10, 4)
	_W.apply_btn_styles(
		_art_filter_clear_btn,
		clr_sb,
		_W.sb_dup(clr_sb, clr_sb.bg_color.lightened(0.10), Color("#E6C882")),
		_W.sb_dup(clr_sb, Color("#342419"), Color("#B08D57")),
		null,
		false,
		{"all": Color("#F4EEDB")},
		13
	)
	_art_filter_clear_btn.pressed.connect(clear_art_filter)
	afb_row.add_child(_art_filter_clear_btn)
	centre.add_child(_art_filter_banner)

	var log_inset := _W.panel(centre, _W.sb(LOG_INSET_BG, TRAY_HAIRLINE, 1, 3, 6, 5), "LogParchmentInset", false, true)
	log_inset.clip_contents = true
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.line_activated.connect(_on_line_activated)
	log_inset.add_child(_log)

	_talismans_used_btn.name = "TalismansUsedBtn"
	_talismans_used_btn.text = _tr("ui.fight.talismans_used")
	_W.ctl(
		_talismans_used_btn,
		{
			"vis": false,
			"align": HORIZONTAL_ALIGNMENT_LEFT,
			"fs": 13,
			"tip":
			{
				"title": _tr("ui.fight.talismans_used_2"),
				"summary": _tr("ui.fight.shows_fired_combat_talismans_preserved_units")
			}
		}
	)
	_talismans_used_btn.pressed.connect(
		func():
			_talismans_used_open = not _talismans_used_open
			_render_talismans_used()
	)
	centre.add_child(_talismans_used_btn)
	_talismans_used_panel.name = "TalismansUsedPanel"
	_talismans_used_panel.visible = false
	_talismans_used_panel.add_theme_stylebox_override(&"panel", _W.sb(Color("#1A130E"), Color("#B08D57"), 1, 4, 8, 6))
	_talismans_used_box.name = "TalismansUsedList"
	_talismans_used_box.add_theme_constant_override("separation", 3)
	_talismans_used_panel.add_child(_talismans_used_box)
	centre.add_child(_talismans_used_panel)
	_layout_log_drawer()


func _setup_hdr_badge(
	parent: Control,
	badge: PanelContainer,
	lbl: Label,
	bname: String,
	lname: String,
	bg: Color,
	border: Color,
	fg: Color,
	fs: int,
	pad_x: int,
	show_init: bool,
	text: String = "",
	tip: Variant = null,
	icon_id: String = ""
) -> void:
	badge.name = bname
	badge.add_theme_stylebox_override(&"panel", _W.sb(bg, border, 1, 3, pad_x, 2))
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.visible = show_init
	lbl.name = lname
	if text != "":
		lbl.text = text
	lbl.add_theme_font_size_override("font_size", fs)
	lbl.add_theme_color_override("font_color", fg)
	var ic_tex: Texture2D = UiSymbols.tex(icon_id) if icon_id != "" else null
	if ic_tex != null:
		var hb := _W.hbox(badge, 5, bname + "Row")
		hb.alignment = BoxContainer.ALIGNMENT_CENTER
		var tr := _W.tex_rect(hb, ic_tex, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, bname + "Icon")
		tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(lbl)
	else:
		badge.add_child(lbl)
	if tip != null:
		TooltipLayer.set_tip(badge, tip)
	parent.add_child(badge)


## Applies the Rosewood theme ([method RosewoodTheme.build]) and the board's wood texture ([param wood], a tiled
## texture path from ui_hud.json "theme").
func apply_theme(t: Theme, wood: String, strip: String = "") -> void:
	theme = t
	if wood != "" and ResourceLoader.exists(wood):
		_board.texture = load(wood)
	if strip != "" and ResourceLoader.exists(strip):  # the top bar's carved strip (art bible 7.13)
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
	_scrub.add_theme_icon_override(
		&"grabber_highlight", _diamond_texture(20, Color(0.98, 0.84, 0.5), Color(0.16, 0.1, 0.06))
	)


## A row on a carved strip (the header and the playback bar): the strip behind, the row's controls on it.
func _strip_row(parent: Control, strip_name: String = "") -> HBoxContainer:
	var holder := Control.new()
	if strip_name != "":
		holder.name = strip_name
	holder.custom_minimum_size = Vector2(0, 50)
	parent.add_child(holder)
	var bg := TextureRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.stretch_mode = TextureRect.STRETCH_TILE
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(bg)
	_strips.append(bg)
	var scrim := Panel.new()  # continuous dark rosewood scrim so bar text separates cleanly from the carved fret strip
	scrim.name = "StripScrim"
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.offset_left = 6
	scrim.offset_right = -6
	scrim.offset_top = 5
	scrim.offset_bottom = -5
	scrim.add_theme_stylebox_override(
		&"panel", _W.sb(Color(CALLOUT_BG, 0.88), Color(CALLOUT_BLOCKED_BORDER, 0.55), 1, 3, 0, 0)
	)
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


## Sets the screen's knobs (ui_hud.json "fight_screen") and optional [param gd] ([GameData]) providing
## `vfx_recipes.json` and `sfx_recipes.json` for [FightVfxLayer] and [CombatSfxMixer].
func configure(cfg: Dictionary, gd: GameData = null) -> void:
	_cfg = cfg
	_gd = gd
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
	var next_vfx: Dictionary = {}
	var next_sfx: Dictionary = {}
	if gd != null and gd.registry != null:
		if gd.registry.has_file("vfx_recipes"):
			var vr_v: Variant = gd.file("vfx_recipes")
			if vr_v is Dictionary:
				next_vfx = vr_v as Dictionary
		if gd.registry.has_file("sfx_recipes"):
			var sr_v: Variant = gd.file("sfx_recipes")
			if sr_v is Dictionary:
				next_sfx = sr_v as Dictionary
	if cfg.has("vfx_recipes") and cfg["vfx_recipes"] is Dictionary:
		next_vfx = cfg["vfx_recipes"] as Dictionary
	if cfg.has("sfx_recipes") and cfg["sfx_recipes"] is Dictionary:
		next_sfx = cfg["sfx_recipes"] as Dictionary
	_vfx_recipes = next_vfx
	_sfx_recipes = next_sfx
	_vfx_layer.configure(vfx_anchors(), _vfx_recipes)
	_bind_vfx_camera_and_signals()
	_vfx_layer.set_speed(_speed)
	_vfx_layer.set_reduced_motion(_reduced_motion)
	_vfx_layer.set_colourblind(_colourblind)
	_vfx_layer.set_suppressed(_log_open)
	_sfx_mixer.configure(_sfx_recipes, _audio_manager)
	_sfx_mixer.set_speed(_speed)


## Refreshes all FightScreen chrome, filter chips, columns, log, and prep overlay on [signal Loc.locale_changed].
func refresh_locale() -> void:
	_blind_badge_lbl.text = _blind_badge_text()
	(
		TooltipLayer
		. set_tip(
			_blind_badge,
			{
				"title": _tr("ui.fight.blind_encounter_prep_off"),
				"summary": _tr("ui.fight.fight_preparation_talismans_are_skipped_in_b"),
			}
		)
	)
	_inspect_badge_lbl.text = _tr("ui.fight.inspect_r3")
	if _spectator_mode:
		_sync_spectator_badge()
	TooltipLayer.set_tip(_clock, _tr("ui.fight.the_fight_clock_seconds_since_the_fight_bega"))
	TooltipLayer.set_tip(_pulse, _tr("ui.fight.pulses_so_far_once_a_second_each_side_regene"))
	TooltipLayer.set_tip(_diagram_toggle, _tr("ui.fight.toggle_between_the_combat_formation_diagram"))
	_sync_diagram_toggle_ui()
	_duel_scroll.accessibility_name = _tr("ui.fight.duel_scroll_a11y")
	if _log_title != null and is_instance_valid(_log_title):
		_log_title.text = _tr("ui.fight.fight_log").to_upper()
	if _log_close_btn != null and is_instance_valid(_log_close_btn):
		_log_close_btn.text = _tr("ui.fight.close_log")
		_log_close_btn.accessibility_name = _tr("ui.fight.close_log")
		TooltipLayer.set_tip(_log_close_btn, _tr("ui.fight.open_log_tip"))
	TooltipLayer.set_tip(_log_drawer_btn, _tr("ui.fight.open_log_tip"))
	_sync_log_drawer_btn()
	if _log_show_lbl != null and is_instance_valid(_log_show_lbl):
		_log_show_lbl.text = _tr("ui.fight.show")
	_art_filter_clear_btn.text = _tr("ui.fight.show_all")
	TooltipLayer.set_tip(_art_filter_clear_btn, _tr("ui.fight.clear_the_art_filter_and_show_all_fight_log"))
	_talismans_used_btn.text = _tr("ui.fight.talismans_used")
	(
		TooltipLayer
		. set_tip(
			_talismans_used_btn,
			{
				"title": _tr("ui.fight.talismans_used_2"),
				"summary": _tr("ui.fight.shows_fired_combat_talismans_preserved_units"),
			}
		)
	)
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
			TooltipLayer.set_tip(_speed_buttons[i], _tr("ui.fight.speed", {"p0": i + 1}))
	_sync_auto_pace_ui()
	TooltipLayer.set_tip(_scrub, _tr("ui.fight.the_timeline_drag_to_any_moment_of_the_fight"))
	_back.text = _back_button_label()
	_refresh_filter_buttons_locale()
	if not _fight.is_empty() and _pb != null:
		for side in ["A", "B"]:
			_build_column(side, _fight.a if side == "A" else _fight.b)
		_log_key = ""
		_result_overlay_key = ""
		_render()
		_overlay.queue_redraw.call_deferred()
		_float_overlay.queue_redraw.call_deferred()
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
		"damage": _tr("ui.fight.damage_2"),
		"arts": _tr("ui.fight.arts"),
		"companions": _tr("ui.fight.companions"),
		"stacks": _tr("ui.fight.stacks_2"),
		"status": _tr("ui.fight.status"),
		"feeds": _tr("ui.fight.feeds_2"),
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


## Enables or disables automatic playback on live fight open (MP-01).
func set_auto_play_live_fights(on: bool) -> void:
	auto_play_live_fights = on


## True while the fight replay clock is actively advancing.
func is_playing() -> bool:
	return _playing


## Shows [param fight] (a [method GameQuery.practice_fight] or live fight DTO) from the start.
## Pass [param auto_play] = true (or set `fight.auto_play` / `fight.is_live_fight`) to start playback immediately (MP-01);
## leaving it null with neither flag preserves paused-on-open behavior for practice fights, showcases, and unit tests.
func open_fight(fight: Dictionary, situation: String, auto_play: Variant = null) -> void:
	_fight = fight
	var er_v: Variant = fight.get("engine_rules", null)
	if er_v is Dictionary and not (er_v as Dictionary).is_empty():
		_engine_rules = (er_v as Dictionary).duplicate(true)
	var art_tiers_map: Dictionary = {}
	var vfx_arts_tbl: Dictionary = _vfx_recipes.get("arts", {}) as Dictionary if _vfx_recipes.get("arts", {}) is Dictionary else {}
	for side_k in ["a", "b"]:
		var s_info_v: Variant = fight.get(side_k, {})
		if s_info_v is Dictionary:
			for raw_art in Array((s_info_v as Dictionary).get("arts", [])):
				if raw_art is Dictionary:
					var ad_t: Dictionary = raw_art as Dictionary
					var aid_t: String = str(ad_t.get("id", "")).strip_edges()
					if aid_t == "":
						continue
					if ad_t.has("tier") or ad_t.has("vfx_tier"):
						art_tiers_map[aid_t] = int(ad_t.get("tier", ad_t.get("vfx_tier", 1)))
					elif vfx_arts_tbl.has(aid_t) and vfx_arts_tbl[aid_t] is Dictionary:
						art_tiers_map[aid_t] = int((vfx_arts_tbl[aid_t] as Dictionary).get("tier", 1))
	_pb = FightPlayback.from_fight(fight, art_tiers_map)
	_scrub.max_value = float(_pb.end_ms)
	_situation.text = situation
	_foe_realm.visible = false
	_foe_realm.text = ""
	var is_blind_now: bool = _is_blind_fight(situation)
	_blind_badge.visible = is_blind_now
	_blind_badge_lbl.text = _blind_badge_text()
	# Avoid rendering a redundant bare "Blind" heading directly next to the "Blind · Prep OFF" pill.
	_situation.visible = not (is_blind_now and situation.strip_edges().to_lower() == "blind")
	_update_tribulation_badge()
	_inspect_mode = false
	_inspect_badge.visible = false
	if not _entering_spectator_replay:
		_spectator_mode = false
		_spectator_replay_id = ""
		_spectator_replay_kind = ""
		_spectator_badge.visible = false
	_prep_open = false
	_prep_busy = false
	_prep_odds_busy = false
	_prep_pending_edits = false
	_prep_overlay.visible = false
	_art_filter = {}
	_art_filter_banner.visible = false
	close_hit_breakdown()
	set_log_open(false)
	_talismans_used_open = true
	_autopsy_tab = 0
	_result_overlay_key = ""
	_W.clear(_result_overlay)
	_result_overlay.visible = false
	_result_overlay.size = Vector2.ZERO
	_act_transitions = FightHudTelegraphs.derive_act_transitions(fight, _pb.rows)
	_act_ribbon_active = {}
	_act_ribbon_timer = 0.0
	if _act_ribbon != null and is_instance_valid(_act_ribbon):
		_act_ribbon.visible = false
	_auto_pace_effective_speed = _recommended_auto_pace_at(0.0) if _auto_pace else _speed
	_sync_auto_pace_ui()
	_refresh_scrub_turning_points()
	_update_duel_backdrop()
	for side in ["A", "B"]:
		_build_column(side, fight.a if side == "A" else fight.b)
	_sync_tribulation_boss_themes()
	_sync_arena_weather()
	_t = 0.0
	var should_play: bool = false
	if auto_play is bool:
		should_play = bool(auto_play)
	elif fight.has("auto_play"):
		should_play = bool(fight.get("auto_play", false))
	elif bool(fight.get("is_live_fight", false)):
		should_play = auto_play_live_fights and not bool(fight.get("pause_on_open", false))
	_playing = should_play and _pb != null and _pb.end_ms > 0
	_log_key = ""
	_expanded = {}
	_flash_timestamps_ms.clear()
	_last_comp_hit_ms.clear()
	_state_callouts.clear()
	_ko_climax_played = false
	_verdict_delay_remaining = 0.0
	_verdict_emitted = false
	_duel_momentum = "opening"
	if _log_opts.is_empty():
		_log_opts = FightLog.default_options({})
	_apply_unit_frame_responsive()
	_vfx_layer.preload_fight_assets(_collect_fight_vfx_asset_ids(fight))
	_render()
	_reset_vfx_sfx_for_scrub(true)
	_snap_hp_lags()
	visible = true
	_clamp_root_vbox.call_deferred()
	_overlay.queue_redraw.call_deferred()
	_float_overlay.queue_redraw.call_deferred()
	_focus_play_if_ready.call_deferred()


## Launches [FightScreen] in zero-mutation Spectator Replay mode from a [method GameSession.replay_spectator_fight]
## result dictionary (or pre-serialized replay payload). Displays a painted `"Authoritative"` vs `"Reenactment"`
## header badge, keeps **Skip to Result** immediately available, and emits [signal spectator_replay_closed] on exit.
func open_spectator_replay(replay_result: Dictionary) -> void:
	var fight_dict: Dictionary = FightPlayback.spectator_replay_to_fight_dict(replay_result)
	var rid: String = str(fight_dict.get("replay_id", replay_result.get("replay_id", ""))).strip_edges()
	var rkind: String = str(fight_dict.get("replay_kind", replay_result.get("replay_kind", "reenactment"))).strip_edges().to_lower()
	if rkind != "authoritative":
		rkind = "reenactment"
	var a_nm: String = str(Dictionary(fight_dict.get("a", {})).get("name", "")).strip_edges()
	if a_nm == "":
		a_nm = _tr_or("ui.fight.fighter_a", "Fighter A")
	var b_nm: String = str(Dictionary(fight_dict.get("b", {})).get("name", "")).strip_edges()
	if b_nm == "":
		b_nm = _tr_or("ui.fight.fighter_b", "Fighter B")
	var sit_title: String = (
		_tr_or("ui.fight.spectator_lethal_title", "{a} vs {b} (Lethal Duel)", {"a": a_nm, "b": b_nm})
		if bool(fight_dict.get("lethal", false))
		else _tr_or("ui.fight.spectator_duel_title", "{a} vs {b}", {"a": a_nm, "b": b_nm})
	)
	_entering_spectator_replay = true
	_spectator_mode = true
	_spectator_replay_id = rid
	_spectator_replay_kind = rkind
	var has_timeline: bool = not bool(fight_dict.get("spectator_fallback", false)) and not Array(fight_dict.get("rows", [])).is_empty()
	open_fight(fight_dict, sit_title, has_timeline)
	_entering_spectator_replay = false
	if _pb != null:
		_pb.is_spectator_replay = true
		_pb.replay_id = rid
		_pb.replay_kind = rkind
		_pb.spectator_fallback = not has_timeline
	_sync_spectator_badge()
	if _skip_btn != null and is_instance_valid(_skip_btn):
		_skip_btn.visible = true
		_skip_btn.disabled = false
	if not has_timeline:
		_skip()


## True while [FightScreen] is displaying a zero-mutation Observer Mode spectator replay.
func is_spectator_replay() -> bool:
	return _spectator_mode


## Returns the active spectator replay identifier (`""` when not in spectator mode).
func spectator_replay_id() -> String:
	return _spectator_replay_id


## Returns the active spectator replay authenticity kind (`"authoritative"`, `"reenactment"`, or `""`).
func spectator_replay_kind() -> String:
	return _spectator_replay_kind


## Jumps playback straight to the fight outcome summary without mutating any session state.
func skip_to_result() -> void:
	_skip()


func _sync_spectator_badge() -> void:
	if not _spectator_mode:
		_spectator_badge.visible = false
		return
	var is_auth: bool = _spectator_replay_kind == "authoritative"
	var label_txt: String = (
		_tr_or("ui.fight.spectator_authoritative", "Authoritative")
		if is_auth
		else _tr_or("ui.fight.spectator_reenactment", "Reenactment")
	)
	_spectator_badge_lbl.text = label_txt
	_spectator_badge.accessibility_name = label_txt
	var bg_col: Color = Color("#1C2E24") if is_auth else Color("#2C2115")
	var rim_col: Color = Color("#C9A25A")
	_spectator_badge.add_theme_stylebox_override(&"panel", _W.sb(bg_col, rim_col, 1, 3, 8, 2))
	var icon_rect: TextureRect = _spectator_badge.find_child("SpectatorModeBadgeIcon", true, false) as TextureRect
	if icon_rect != null:
		var ic_tex: Texture2D = (
			UiSymbols.tex("badge_verdict_yes") if is_auth else UiSymbols.tex("badge_observer_eye")
		)
		if ic_tex == null:
			ic_tex = UiSymbols.tex("badge_star_dao")
		if ic_tex != null:
			icon_rect.texture = ic_tex
	var tip_sum: String = (
		_tr_or(
			"ui.fight.spectator_authoritative_tip",
			"Exact recorded combat playback. Read-only spectator view — zero mutation to world state."
		)
		if is_auth
		else _tr_or(
			"ui.fight.spectator_reenactment_tip",
			"Outcome-conditioned deterministic reenactment matching the recorded winner. Read-only spectator view — zero mutation to world state."
		)
	)
	TooltipLayer.set_tip(_spectator_badge, {"title": label_txt, "summary": tip_sum})
	_spectator_badge.visible = true


## True when the current fight is a Blind encounter (skips Fight Prep; shows compact <=24-char header badge + full log notice).
func _is_blind_fight(situation_override: String = "") -> bool:
	var sit: String = (situation_override if situation_override != "" else _situation.text).strip_edges().to_lower()
	return bool(_fight.get("blind", false)) or sit == "blind" or sit.contains("blind")


## Updates the Heavenly Tribulation wave header badge and moves Phù Bảo charges into its tooltip.
func _update_tribulation_badge() -> void:
	var wave: int = int(_fight.get("tribulation_wave", _fight.get("wave", 0)))
	var wcnt: int = int(_fight.get("tribulation_wave_count", _fight.get("wave_count", 0)))
	if wave <= 0 and wcnt <= 0:
		_trib_badge.visible = false
		return
	var w_cur: int = maxi(1, wave)
	var w_tot: int = maxi(1, wcnt)
	var wave_lbl: String = _tr("ui.fight.wave", {"p0": w_cur, "p1": w_tot, "p2": ""})
	_trib_badge_lbl.text = wave_lbl
	var pb_a: Dictionary = _side_phu_bao(_fight.get("a", {}))
	if not pb_a.is_empty():
		var cur_c: int = _live_pb_charges("A", pb_a)
		var max_c: int = maxi(1, int(pb_a.get("max_charges", 3)))
		TooltipLayer.set_tip(
			_trib_badge,
			{
				"title": wave_lbl,
				"fact": "Phù Bảo %d/%d" % [cur_c, max_c],
				"summary": FightHudTelegraphs.tr_hud(
					_loc(),
					"ui.fight.tribulation_wave_tip",
					"Heavenly Tribulation wave progress. Phù Bảo charges carry over across waves."
				),
			}
		)
	else:
		TooltipLayer.set_tip(_trib_badge, "")
	_trib_badge.visible = true


static func _prep_talisman_key(tmpl: String, tier: int) -> String:
	var t: String = tmpl.strip_edges()
	if t == "":
		return ""
	return "%s:%d" % [t, tier]


## Opens the Fight Preparation modal overlay for Foreseen, Ambush, or Heavenly Tribulation encounters.
## Automatically skipped in Blind encounters (emits `fight_prep_confirmed` immediately).
## Explicitly allowed in-context during blocking events (not disabled by Look-only lock).
func open_fight_prep(prep_ctx: Dictionary) -> void:
	var was_open: bool = _prep_open
	_prep_ctx = prep_ctx.duplicate(true)
	var sit: String = str(prep_ctx.get("situation", "foreseen")).strip_edges().to_lower()
	if sit == "blind":
		_prep_open = false
		_prep_busy = false
		_prep_odds_busy = false
		_prep_pending_edits = false
		_prep_overlay.visible = false
		fight_prep_confirmed.emit()
		return
	if not was_open:
		_prep_pending_edits = false
		_prep_saved_scroll_v = 0
	var fp: Dictionary = Dictionary(prep_ctx.get("fight_prep", {}))
	var off_d: Dictionary = Dictionary(fp.get("offense_prep", {}))
	var def_d: Dictionary = Dictionary(fp.get("defense_prep", {}))
	_prep_offense_on = _prep_talisman_key(str(off_d.get("template", "")), int(off_d.get("tier", 0)))
	_prep_defense_on = _prep_talisman_key(str(def_d.get("template", "")), int(def_d.get("tier", 0)))
	# Phù Bảo Safety Latch ALWAYS defaults to SAFE (false) unless explicitly armed for this encounter.
	_prep_pb_armed = bool(fp.get("phu_bao_armed", false))
	var slot_cap: int = maxi(1, int(prep_ctx.get("combat_belt_slot_cap", 1)))
	_prep_belt_pills.clear()
	var raw_bps: Variant = fp.get("combat_belt_pills", prep_ctx.get("combat_belt_pills", []))
	if raw_bps is Array and not (raw_bps as Array).is_empty():
		for raw_entry in raw_bps as Array:
			if _prep_belt_pills.size() >= slot_cap:
				break
			if raw_entry is Dictionary and not (raw_entry as Dictionary).is_empty():
				_prep_belt_pills.append((raw_entry as Dictionary).duplicate(true))
	else:
		var raw_bp: Variant = fp.get("combat_belt_pill", {})
		if raw_bp is Dictionary and not (raw_bp as Dictionary).is_empty():
			_prep_belt_pills.append((raw_bp as Dictionary).duplicate(true))
	_prep_belt_pill = (_prep_belt_pills[0] as Dictionary).duplicate(true) if not _prep_belt_pills.is_empty() else {}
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
	if _is_prep_pure_arena():
		_prep_offense_on = ""
		_prep_defense_on = ""
		_prep_pb_armed = false
		_prep_belt_pills.clear()
		_prep_belt_pill = {}
		_prep_choices_state.clear()
	_prep_beast_active.clear()
	_prep_colony_deploy.clear()
	var comp_ctx: Dictionary = Dictionary(prep_ctx.get("companions", {}))
	var raw_ba: Variant = comp_ctx.get("beast_active", fp.get("beast_active", {}))
	if raw_ba is Dictionary:
		for bk in (raw_ba as Dictionary).keys():
			_prep_beast_active[str(bk)] = bool((raw_ba as Dictionary)[bk])
	for raw_b in Array(comp_ctx.get("beasts", [])):
		if raw_b is Dictionary:
			var bd: Dictionary = raw_b as Dictionary
			var bid: String = str(bd.get("id", ""))
			if bid != "" and not _prep_beast_active.has(bid):
				_prep_beast_active[bid] = bool(bd.get("active", true))
	var raw_dep: Variant = comp_ctx.get("deploy_overrides", fp.get("deploy_overrides", {}))
	if raw_dep is Dictionary:
		for ck in (raw_dep as Dictionary).keys():
			_prep_colony_deploy[str(ck)] = int((raw_dep as Dictionary)[ck])
	for raw_sw in Array(comp_ctx.get("swarms", [])):
		if raw_sw is Dictionary:
			var swd: Dictionary = raw_sw as Dictionary
			var cid: String = str(swd.get("id", ""))
			if cid != "" and not _prep_colony_deploy.has(cid):
				_prep_colony_deploy[cid] = int(swd.get("deploy_count", 0))
	_prep_formation_preset_id = ""
	for raw_fp in Array(prep_ctx.get("formation_presets", [])):
		if raw_fp is Dictionary and bool((raw_fp as Dictionary).get("is_active", false)):
			_prep_formation_preset_id = str((raw_fp as Dictionary).get("id", ""))
			break
	_rebuild_fight_prep_overlay()
	_prep_open = true
	_prep_overlay.visible = true
	visible = true
	_center_fight_prep_overlay()
	_center_fight_prep_overlay.call_deferred()


## Returns a deep copy of the active R8 Dao Preparation Choice values in the overlay.
func dao_prep_choices_state() -> Dictionary:
	return _prep_choices_state.duplicate(true)


## Returns a deep copy of the armed primary Combat Belt Pill selection in FightPrepOverlay (MP-30).
func combat_belt_pill_state() -> Dictionary:
	return _prep_belt_pill.duplicate(true)


## Returns a deep copy of all armed Combat Belt Pill selections (up to `combat_belt_slot_cap`).
func combat_belt_pills_state() -> Array:
	return _prep_belt_pills.duplicate(true)


## True when the R8 Dao Preparation Choices section is currently rendered inside the overlay.
func has_dao_prep_section() -> bool:
	return _prep_overlay.find_child("DaoPrepSection", true, false) != null


## Closes the Fight Preparation modal overlay.
func close_fight_prep() -> void:
	_prep_open = false
	_prep_busy = false
	_prep_odds_busy = false
	_prep_pending_edits = false
	_prep_overlay.visible = false


## Sets the unified Fight Preparation busy guard covering both inline prep edits and odds recomputations,
## locking all editable War Room controls and Begin/Enter confirmation while an async job is in flight.
func set_fight_prep_busy(busy: bool) -> void:
	if _prep_busy == busy:
		return
	_prep_busy = busy
	if _prep_open:
		_rebuild_fight_prep_overlay()


## Marks queued rapid War Room prep edits as still draining (Codex NEW-P1-01): flags odds as recalculating/stale
## and disables Begin Fight / Enter confirmation until MapScreen finishes draining its prep edit queue.
func set_prep_pending_edits(pending: bool) -> void:
	if _prep_pending_edits == pending:
		return
	_prep_pending_edits = pending
	if _prep_open:
		_rebuild_fight_prep_overlay()


## True while queued rapid War Room prep mutations are still draining before fight confirmation.
func is_prep_pending_edits() -> bool:
	return _prep_pending_edits


## True when the current Fight Preparation overlay is running under Pure-Duel Arena rules
## (`pure_arena == true` or `exclude_consumables == true`), hiding consumables while keeping
## Scouting, Formation Diagram Presets, Art Guards, and Companions live.
func is_fight_prep_pure_arena() -> bool:
	return _is_prep_pure_arena()


func _is_prep_pure_arena() -> bool:
	var fp: Dictionary = Dictionary(_prep_ctx.get("fight_prep", {}))
	return (
		bool(_prep_ctx.get("pure_arena", false))
		or bool(_prep_ctx.get("exclude_consumables", false))
		or bool(fp.get("pure_arena", false))
		or bool(fp.get("exclude_consumables", false))
	)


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


## True while any Fight Preparation edit or odds preview recomputation is in flight.
func is_fight_prep_busy() -> bool:
	return _prep_busy or _prep_odds_busy


## True while the Fight Preparation odds preview is recomputing off-thread.
func is_fight_prep_odds_busy() -> bool:
	return _prep_odds_busy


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


func _prep_overlay_body_width(vp: Vector2) -> float:
	if vp.x >= 960.0:
		return minf(980.0, maxf(760.0, vp.x - 80.0))
	return minf(560.0, maxf(340.0, vp.x - 48.0))


func _restore_prep_scroll(target_v: int) -> void:
	if not is_instance_valid(_prep_overlay):
		return
	var sc: ScrollContainer = _prep_overlay.find_child("FightPrepScroll", true, false) as ScrollContainer
	if sc != null:
		sc.scroll_vertical = maxi(0, target_v)


func _center_fight_prep_overlay() -> void:
	if not is_instance_valid(_prep_overlay):
		return
	var vp: Vector2 = size if (size.x > 64.0 and size.y > 64.0) else (get_viewport_rect().size if is_inside_tree() else Vector2(1280.0, 720.0))
	if vp.x <= 64.0 or vp.y <= 64.0:
		vp = Vector2(1280.0, 720.0)
	var body_w: float = _prep_overlay_body_width(vp)
	var sc: ScrollContainer = _prep_overlay.find_child("FightPrepScroll", true, false) as ScrollContainer
	var sec: Control = _prep_overlay.find_child("FightPrepSections", true, false) as Control
	if sc != null and sec != null:
		var max_scroll_h: float = maxf(180.0, vp.y - 190.0)
		var sec_h: float = sec.get_combined_minimum_size().y
		sc.custom_minimum_size = Vector2(body_w, clampf(sec_h, 120.0, max_scroll_h))
	var max_w: float = maxf(320.0, vp.x - 32.0)
	var max_h: float = maxf(240.0, vp.y - 32.0)
	var ms: Vector2 = _prep_overlay.get_combined_minimum_size()
	var w: float = clampf(ms.x, 320.0, max_w)
	var h: float = clampf(ms.y, 160.0, max_h)
	_prep_overlay.size = Vector2(w, h)
	_prep_overlay.position = Vector2(
		clampf(roundf((vp.x - w) * 0.5), 16.0, maxf(16.0, vp.x - w - 16.0)),
		clampf(roundf((vp.y - h) * 0.5), 16.0, maxf(16.0, vp.y - h - 16.0))
	)


func _rebuild_fight_prep_overlay() -> void:
	if _prep_open:
		var old_sc: ScrollContainer = _prep_overlay.find_child("FightPrepScroll", true, false) as ScrollContainer
		if old_sc != null:
			_prep_saved_scroll_v = maxi(0, old_sc.scroll_vertical)
	else:
		_prep_saved_scroll_v = 0
	var prev_scroll_v: int = _prep_saved_scroll_v
	var is_pure_arena: bool = _is_prep_pure_arena()
	_W.clear(_prep_overlay)
	var vp: Vector2 = size if (size.x > 64.0 and size.y > 64.0) else (get_viewport_rect().size if is_inside_tree() else Vector2(1280.0, 720.0))
	if vp.x <= 64.0 or vp.y <= 64.0:
		vp = Vector2(1280.0, 720.0)
	var is_two_col: bool = vp.x >= 960.0
	var body_w: float = _prep_overlay_body_width(vp)
	var outer := _W.vbox(_prep_overlay, 8, "FightPrepBody")
	outer.custom_minimum_size = Vector2(body_w, 0)
	var prep_title_row := _W.hbox(outer, 8, "FightPrepTitleRow")
	var prep_ic_tex: Texture2D = UiSymbols.tex("badge_combat_jian")
	if prep_ic_tex != null:
		var prep_ic := _W.tex_rect(
			prep_title_row, prep_ic_tex, Vector2(20, 20), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "FightPrepTitleIcon"
		)
		prep_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		prep_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_W.wlbl(
		prep_title_row,
		_tr("ui.fight.fight_preparation", {"p0": str(_prep_ctx.get("situation", "Foreseen")).capitalize()}),
		0,
		Color("#F4E5C0"),
		&"WoodHeading",
		"FightPrepTitle",
		true
	)
	_W.wlbl(
		outer,
		(
			_tr_or(
				"ui.fight.pure_arena_subtitle",
				"Pure-Duel Arena Rules: consumables, talismans, Phù Bảo, Dao prep, and paid formation laying are disabled. Scouting, Formation Presets, Art Guards, and Companions remain live."
			)
			if is_pure_arena
			else _tr("ui.fight.all_preparation_talismans_default_off_phu_ba")
		),
		12,
		Color("#E8C882") if is_pure_arena else Color("#D8CFC0"),
		&"",
		"FightPrepSubtitle",
		true
	)
	_W.filigree_rule(outer, 8.0, "FightPrepHeaderDivider")
	var scroll := ScrollContainer.new()
	scroll.name = "FightPrepScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(scroll)
	var sections_root: Control = null
	var left_col: Control = null
	var right_col: Control = null
	if is_two_col:
		var two_col := _W.hbox(scroll, 14, "FightPrepSections")
		two_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		two_col.custom_minimum_size = Vector2(body_w - 8.0, 0)
		var l_col := _W.vbox(two_col, 8, "FightPrepLeftCol")
		l_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var vdiv := ColorRect.new()
		vdiv.name = "FightPrepColDivider"
		vdiv.color = Color("#7A6136", 0.50)
		vdiv.custom_minimum_size = Vector2(1.0, 120.0)
		vdiv.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vdiv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		two_col.add_child(vdiv)
		var r_col := _W.vbox(two_col, 8, "FightPrepRightCol")
		r_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sections_root = two_col
		left_col = l_col
		right_col = r_col
	else:
		var col := _W.vbox(scroll, 8, "FightPrepSections")
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.custom_minimum_size = Vector2(body_w - 8.0, 0)
		sections_root = col
		left_col = col
		right_col = col
	_build_fight_prep_enemy_intel_panel(left_col)
	_build_fight_prep_odds_panel(left_col)
	_build_fight_prep_formation_section(left_col)
	_build_fight_prep_companions_section(left_col)
	if is_pure_arena:
		_build_fight_prep_pure_arena_banner(right_col)
	else:
		var held_prep: Array = Array(_prep_ctx.get("held_prep", []))
		var has_shield: bool = bool(_prep_ctx.get("has_slotted_shield_ward", false))
		_add_prep_group(
			right_col,
			_tr("ui.fight.offense_preparation_max_1_default_off"),
			"OffensePrepRow",
			"prep_offense",
			false,
			held_prep,
			has_shield
		)
		_add_prep_group(
			right_col,
			_tr("ui.fight.defense_preparation_max_1_default_off"),
			"DefensePrepRow",
			"prep_defense",
			true,
			held_prep,
			has_shield
		)
		# Phù Bảo Safety Latch (`SAFE` default <-> `ARMED`)
		_W.lbl(right_col, _tr("ui.fight.phu_bao_safety_latch_default_safe"), 11, Color("#C9A25A"))
		var spb: Dictionary = Dictionary(_prep_ctx.get("slotted_phu_bao", {}))
		var pb_ok: bool = not spb.is_empty() and int(spb.get("charges", 0)) > 0
		var prep_busy_now: bool = is_fight_prep_busy()
		var latch_row := _W.hbox(right_col, 10)
		var latch := Button.new()
		latch.name = "PhuBaoSafetyLatchBtn"
		latch.toggle_mode = true
		latch.disabled = (not pb_ok) or prep_busy_now
		latch.button_pressed = pb_ok and _prep_pb_armed
		latch.text = (
			(_tr("ui.fight.armed") if latch.button_pressed else _tr("ui.fight.safe"))
			if pb_ok
			else _tr("ui.fight.safe_no_phu_bao")
		)
		var latch_tex: Texture2D = UiSymbols.tex("badge_combat_jian" if (pb_ok and latch.button_pressed) else "status_shield")
		if latch_tex != null:
			latch.icon = latch_tex
			latch.expand_icon = true
		var lsb := _W.sb(
			Color("#5C1E1A") if latch.button_pressed else Color("#1D2227"),
			Color("#E88A78") if latch.button_pressed else Color("#9E9689"),
			2,
			4,
			12,
			6
		)
		_W.apply_btn_styles(
			latch, lsb, lsb, lsb, lsb, false, {"c": Color("#F4E5C0") if latch.button_pressed else Color("#D8CFC0")}, 14, lsb
		)
		var pb_gap: int = maxi(0, int(spb.get("tier", 0)) - int(_prep_ctx.get("realm_index", 0))) if pb_ok else 0
		var pb_risk: String = (
			_tr("ui.fight.gap_pb_windup_channel_spiritual_power_qi_cos", {"p0": pb_gap})
			if pb_gap >= 1
			else _tr("ui.fight.safe_prevents_spending_a_phu_bao_charge_in_t")
		)
		TooltipLayer.set_tip(
			latch,
			{
				"title":
				(
					(
						"%s (%d/%d)"
						% [
							str(spb.get("name", "Phù Bảo")),
							int(spb.get("charges", 0)),
							maxi(1, int(spb.get("max_charges", 3)))
						]
					)
					if pb_ok
					else _tr("ui.fight.phu_bao_safety_latch")
				),
				"fact":
				_tr("ui.fight.state", {"p0": _tr("ui.fight.armed") if latch.button_pressed else _tr("ui.fight.safe")}),
				"summary": pb_risk
			}
		)
		latch.toggled.connect(
			func(on: bool):
				if is_fight_prep_busy():
					return
				_prep_pb_armed = on
				fight_prep_changed.emit("set_phu_bao_safety_latch", on)
				_rebuild_fight_prep_overlay()
		)
		latch_row.add_child(latch)
		_W.wlbl(
			latch_row,
			(
				(
					"%s · %d/%d · %s"
					% [
						str(spb.get("name", "Phù Bảo")),
						int(spb.get("charges", 0)),
						maxi(1, int(spb.get("max_charges", 3))),
						pb_risk
					]
				)
				if pb_ok
				else _tr("ui.fight.no_charged_phu_bao_slotted")
			),
			12,
			Color("#E88A78") if pb_gap >= 1 else Color("#D8CFC0"),
			&"",
			"PhuBaoLatchSummary",
			true
		)
		_build_combat_belt_pill_section(right_col)
		_build_dao_prep_choices_section(right_col)
	var max_scroll_h: float = maxf(180.0, vp.y - 190.0)
	var inner_h: float = sections_root.get_combined_minimum_size().y
	scroll.custom_minimum_size = Vector2(body_w, minf(inner_h, max_scroll_h))
	scroll.scroll_vertical = prev_scroll_v
	_W.filigree_rule(outer, 8.0, "FightPrepFooterDivider")
	var footer := _W.hbox(outer, 8)
	footer.alignment = BoxContainer.ALIGNMENT_END
	var cancel_prep_btn: Button = _W.btn(
		footer,
		_tr("ui.common.cancel"),
		func():
			close_screen(),
		"CancelFightPrepBtn"
	)
	_style_playback_btn(cancel_prep_btn, false, 12.0)
	var confirm_blocked: bool = is_fight_prep_busy() or _prep_pending_edits
	var begin_btn: Button = _W.btn(
		footer,
		_tr("ui.fight.begin_fight"),
		func():
			if is_fight_prep_busy() or _prep_pending_edits:
				return
			close_fight_prep()
			fight_prep_confirmed.emit(),
		"BeginFightBtn",
		&"CommitButton"
	)
	var begin_ic: Texture2D = UiSymbols.tex("badge_combat_jian")
	if begin_ic != null:
		begin_btn.icon = begin_ic
		begin_btn.expand_icon = true
		begin_btn.add_theme_constant_override(&"icon_max_width", 16)
	begin_btn.disabled = confirm_blocked
	_prep_overlay.reset_size()
	_center_fight_prep_overlay()
	_center_fight_prep_overlay.call_deferred()
	_restore_prep_scroll.call_deferred(prev_scroll_v)


func _build_fight_prep_pure_arena_banner(parent: Control) -> void:
	var panel := _W.panel(
		parent,
		_W.sb(Color("#1A140C"), Color("#C9A25A"), 2, 5, 12, 10),
		"FightPrepPureArenaBanner"
	)
	var vbox := _W.vbox(panel, 6, "FightPrepPureArenaVBox")
	var hrow := _W.hbox(vbox, 8, "FightPrepPureArenaHeader")
	var ic_tex: Texture2D = UiSymbols.tex("status_shield")
	if ic_tex != null:
		var ic := _W.tex_rect(
			hrow, ic_tex, Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "FightPrepPureArenaIcon"
		)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_W.wlbl(
		hrow,
		_tr_or("ui.fight.pure_arena_rules_title", "Pure-Duel Arena Rules"),
		14,
		Color("#F4E5C0"),
		&"WoodHeading",
		"FightPrepPureArenaTitle",
		true
	)
	_W.wlbl(
		vbox,
		_tr_or(
			"ui.fight.pure_arena_rules_body",
			"Consumables (Combat Belt Pills, Preparation Talismans, Phù Bảo Safety Latch, Dao Prep) and paid Formation Laying are excluded under tournament rules."
		),
		12,
		Color("#D8CFC0"),
		&"",
		"FightPrepPureArenaBody",
		true
	)
	_W.wlbl(
		vbox,
		_tr_or(
			"ui.fight.pure_arena_rules_live",
			"Active in this match: Opponent Scouting, Formation Diagram Preset swap, Art Guards, and Companions."
		),
		11,
		Color("#9EE2B8"),
		&"",
		"FightPrepPureArenaLiveNote",
		true
	)


func _add_prep_group(
	col: Control, heading: String, row_name: String, category: String, is_def: bool, held_prep: Array, has_shield: bool
) -> void:
	_W.lbl(col, heading, 11, Color("#C9A25A"))
	var row := _W.hflow(col, 8, -1, row_name)
	var prep_busy: bool = is_fight_prep_busy()
	var tmpl_counts: Dictionary = {}
	for raw_pc in held_prep:
		if raw_pc is Dictionary and str((raw_pc as Dictionary).get("category", "")) == category:
			var t_c: String = str((raw_pc as Dictionary).get("template", ""))
			tmpl_counts[t_c] = int(tmpl_counts.get(t_c, 0)) + 1
	var count: int = 0
	for raw_p in held_prep:
		if not (raw_p is Dictionary) or str((raw_p as Dictionary).get("category", "")) != category:
			continue
		count += 1
		var p: Dictionary = raw_p as Dictionary
		var tmpl: String = str(p.get("template", ""))
		var nm: String = str(p.get("name", tmpl))
		var tier: int = int(p.get("tier", 0))
		var qty: int = int(p.get("qty", 1))
		var tkey: String = _prep_talisman_key(tmpl, tier)
		var needs_shield: bool = is_def and tmpl == "huyen_thuan_phu" and not has_shield
		var active: String = _prep_defense_on if is_def else _prep_offense_on
		var btn := Button.new()
		var base_prefix: String = "DefensePrep_" if is_def else "OffensePrep_"
		btn.name = (
			"%s%s_T%d" % [base_prefix, tmpl, tier]
			if int(tmpl_counts.get(tmpl, 0)) > 1
			else base_prefix + tmpl
		)
		btn.set_meta(&"prep_talisman_key", tkey)
		btn.toggle_mode = true
		btn.disabled = needs_shield or prep_busy
		btn.button_pressed = (not needs_shield and active == tkey)
		var st_txt: String = (
			_tr("ui.fight.unavailable")
			if needs_shield
			else (_tr("ui.fight.on") if btn.button_pressed else _tr("ui.fight.off"))
		)
		btn.text = "%s (T%d · ×%d): %s" % [nm, tier, qty, st_txt]
		_W.style_active_tab(btn, btn.button_pressed, true)
		TooltipLayer.set_tip(
			btn,
			{
				"title": nm,
				"fact":
				_tr(
					"ui.fight.defense_prep_t_owned" if is_def else "ui.fight.offense_prep_t_owned",
					{"p0": tier, "p1": qty}
				),
				"summary":
				(
					_tr("ui.fight.requires_a_slotted_shield_ward_no_shield_war")
					if needs_shield
					else _tr("ui.fight.consumed_at_fight_start_if_on_defaults_off")
				)
			}
		)
		if is_def:
			btn.accessibility_name = (
				"%s%s" % [btn.text, (", " + _tr("ui.fight.requires_a_slotted_shield_ward")) if needs_shield else ""]
			)
		btn.toggled.connect(
			func(on: bool):
				if is_fight_prep_busy():
					return
				if is_def:
					_prep_defense_on = tkey if on else ""
				else:
					_prep_offense_on = tkey if on else ""
				fight_prep_changed.emit(
					"set_fight_prep_talisman",
					{
						"kind": "defense_prep" if is_def else "offense_prep",
						"template_id": tmpl if on else "",
						"tier": tier,
						"on": on
					}
				)
				_rebuild_fight_prep_overlay()
		)
		row.add_child(btn)
		if needs_shield:
			_W.lbl(
				row,
				_tr("ui.fight.requires_a_slotted_shield_ward"),
				11,
				Color("#E88A78"),
				false,
				&"",
				"HuyenThuanReason"
			)
	if count == 0:
		_W.lbl(row, _tr("ui.fight.none_held"), 0, Color("#D8CFC0", 0.65))


static func _belt_pill_matches(entry: Dictionary, iid: String, rid: String) -> bool:
	var e_iid: String = str(entry.get("item_id", ""))
	var e_rid: String = str(entry.get("recipe_id", ""))
	return (e_iid != "" and iid != "" and e_iid == iid) or ((e_iid == "" or iid == "") and e_rid != "" and e_rid == rid)


func _belt_pill_index(iid: String, rid: String) -> int:
	for i in _prep_belt_pills.size():
		if _prep_belt_pills[i] is Dictionary and _belt_pill_matches(_prep_belt_pills[i] as Dictionary, iid, rid):
			return i
	return -1


func _belt_pill_last_index(iid: String, rid: String) -> int:
	for i in range(_prep_belt_pills.size() - 1, -1, -1):
		if _prep_belt_pills[i] is Dictionary and _belt_pill_matches(_prep_belt_pills[i] as Dictionary, iid, rid):
			return i
	return -1


func _belt_pill_count(iid: String, rid: String) -> int:
	var n: int = 0
	for raw_e in _prep_belt_pills:
		if raw_e is Dictionary and _belt_pill_matches(raw_e as Dictionary, iid, rid):
			n += 1
	return n


func _emit_belt_pills_changed() -> void:
	_prep_belt_pill = (
		(_prep_belt_pills[0] as Dictionary).duplicate(true) if not _prep_belt_pills.is_empty() else {}
	)
	fight_prep_changed.emit(
		"set_combat_belt_pill",
		{
			"item_id": str(_prep_belt_pill.get("item_id", "")),
			"recipe_id": str(_prep_belt_pill.get("recipe_id", "")),
			"quality": int(_prep_belt_pill.get("quality", 0)),
			"on": not _prep_belt_pills.is_empty(),
			"pills": _prep_belt_pills.duplicate(true),
		}
	)
	_rebuild_fight_prep_overlay()


func _build_combat_belt_pill_section(parent: Control) -> void:
	var slot_cap: int = maxi(1, int(_prep_ctx.get("combat_belt_slot_cap", 1)))
	var heading_txt: String = _tr_or("ui.fight.combat_belt_pill_heading", "Combat Belt Pill (max 1 · default OFF)")
	if slot_cap > 1:
		heading_txt = "%s [%d/%d]" % [heading_txt.replace("1", str(slot_cap)), _prep_belt_pills.size(), slot_cap]
	_W.lbl(parent, heading_txt, 11, Color("#C9A25A"))
	var row := _W.hflow(parent, 8, -1, "CombatBeltPillRow")
	var prep_busy: bool = is_fight_prep_busy()
	var held_pills: Array = Array(_prep_ctx.get("held_belt_pills", []))
	var count: int = 0
	for raw_bp in held_pills:
		if not (raw_bp is Dictionary):
			continue
		var bp: Dictionary = raw_bp as Dictionary
		var rid: String = str(bp.get("recipe_id", ""))
		if rid == "":
			continue
		count += 1
		var iid: String = str(bp.get("item_id", ""))
		var nm: String = str(bp.get("name", rid))
		var qual: int = clampi(int(bp.get("quality", 0)), 0, 3)
		var qty: int = maxi(1, int(bp.get("qty", 1)))
		var trig: String = str(bp.get("trigger", ""))
		var thr: float = float(bp.get("threshold", 0.0))
		var dd: int = int(bp.get("dan_doc", 0))
		var armed_count: int = _belt_pill_count(iid, rid)
		var is_on: bool = armed_count > 0
		var at_cap: bool = slot_cap > 1 and (not is_on) and _prep_belt_pills.size() >= slot_cap
		var btn := Button.new()
		btn.name = "BeltPill_" + rid
		btn.toggle_mode = true
		btn.button_pressed = is_on
		btn.disabled = at_cap or prep_busy
		var st_txt: String = _tr("ui.fight.off")
		if is_on:
			st_txt = _tr("ui.fight.on") if armed_count <= 1 else ("%s ×%d" % [_tr("ui.fight.on"), armed_count])
		btn.text = "%s (Q%d · ×%d): %s" % [nm, qual, qty, st_txt]
		_W.style_active_tab(btn, btn.button_pressed, true)
		var trig_desc: String = ""
		match trig:
			"hp_below":
				trig_desc = _tr_or("ui.fight.combat_belt_trigger_hp", "Triggers at HP <= {p0}%", {"p0": roundi(thr * 100.0)})
			"qi_below":
				trig_desc = _tr_or("ui.fight.combat_belt_trigger_qi", "Triggers at Qi <= {p0}%", {"p0": roundi(thr * 100.0)})
			"debuffs_gte":
				trig_desc = _tr_or("ui.fight.combat_belt_trigger_debuffs", "Triggers at >= {p0} debuffs", {"p0": int(thr)})
		var fact_txt: String = trig_desc if dd <= 0 else ("%s · +%d Đan Độc" % [trig_desc, dd])
		var pill_tip := {
			"title": "%s (Q%d)" % [nm, qual],
			"fact": fact_txt,
			"summary": _tr_or(
				"ui.fight.combat_belt_pill_tip",
				"Auto-triggers once when threshold is met during combat; consumed on trigger with minor post-fight Pill Toxicity."
			),
		}
		TooltipLayer.set_tip(btn, pill_tip)
		btn.toggled.connect(
			func(on: bool):
				if is_fight_prep_busy():
					return
				var entry := {"item_id": iid, "recipe_id": rid, "quality": qual}
				if slot_cap <= 1:
					_prep_belt_pills.clear()
					if on:
						_prep_belt_pills.append(entry)
				else:
					if on:
						if _belt_pill_count(iid, rid) == 0 and _prep_belt_pills.size() < slot_cap:
							_prep_belt_pills.append(entry)
					else:
						for rm_i in range(_prep_belt_pills.size() - 1, -1, -1):
							if _prep_belt_pills[rm_i] is Dictionary and _belt_pill_matches(_prep_belt_pills[rm_i] as Dictionary, iid, rid):
								_prep_belt_pills.remove_at(rm_i)
				_emit_belt_pills_changed()
		)
		if slot_cap >= 2 and qty >= 2:
			var grp := HBoxContainer.new()
			grp.name = "BeltPillGroup_" + rid
			grp.add_theme_constant_override(&"separation", 2)
			grp.add_child(btn)
			var dec_btn := Button.new()
			dec_btn.name = "BeltPillDec_" + rid
			dec_btn.text = "-"
			dec_btn.custom_minimum_size = Vector2(26, 0)
			dec_btn.disabled = armed_count <= 0 or prep_busy
			dec_btn.accessibility_name = "%s (-1)" % nm
			TooltipLayer.set_tip(dec_btn, pill_tip)
			dec_btn.pressed.connect(
				func():
					if is_fight_prep_busy():
						return
					var rm_idx: int = _belt_pill_last_index(iid, rid)
					if rm_idx >= 0:
						_prep_belt_pills.remove_at(rm_idx)
						_emit_belt_pills_changed()
			)
			grp.add_child(dec_btn)
			var inc_btn := Button.new()
			inc_btn.name = "BeltPillInc_" + rid
			inc_btn.text = "+"
			inc_btn.custom_minimum_size = Vector2(26, 0)
			var can_add: bool = armed_count < qty and _prep_belt_pills.size() < slot_cap
			inc_btn.disabled = (not can_add) or prep_busy
			inc_btn.accessibility_name = "%s (+1)" % nm
			TooltipLayer.set_tip(inc_btn, pill_tip)
			inc_btn.pressed.connect(
				func():
					if is_fight_prep_busy():
						return
					if _belt_pill_count(iid, rid) < qty and _prep_belt_pills.size() < slot_cap:
						_prep_belt_pills.append({"item_id": iid, "recipe_id": rid, "quality": qual})
						_emit_belt_pills_changed()
			)
			grp.add_child(inc_btn)
			row.add_child(grp)
		else:
			row.add_child(btn)
	if count == 0:
		row.visible = false
		_W.wlbl(
			parent,
			_tr_or(
				"ui.fight.combat_belt_none_held",
				"None held (brew Hồi Xuân, Tụ Khí, Thanh Độc, or Tĩnh Tâm pills in Abode)"
			),
			12,
			Color("#D8CFC0", 0.65),
			&"",
			"CombatBeltNoneHeld",
			true
		)


func _emit_prep_choice(sid: String, val: Variant) -> void:
	if is_fight_prep_busy():
		return
	_prep_choices_state[sid] = val
	fight_prep_changed.emit("set_fight_prep_choice", {"source_id": sid, "value": val})
	_rebuild_fight_prep_overlay()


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
		if raw_c is Dictionary:
			var allowed: Array = Array((raw_c as Dictionary).get("allowed_situations", []))
			if allowed.is_empty() or allowed.has(sit):
				visible_choices.append(raw_c)
	if visible_choices.is_empty():
		return
	var prep_busy: bool = is_fight_prep_busy()
	var sec := _W.vbox(parent, 6, "DaoPrepSection")
	var hdr_row := _W.hbox(sec, 8)
	_W.lbl(hdr_row, _tr("ui.fight.dao_prep_heading"), 11, Color("#C9A25A"), false, &"", "DaoPrepHeading", true)
	var rec_map: Dictionary = Dictionary(dao_prep.get("recommended", {}))
	_W.btn(
		hdr_row,
		_tr("ui.fight.dao_prep_advisor_btn"),
		func():
			if is_fight_prep_busy():
				return
			for rk in rec_map.keys():
				var rv: Variant = rec_map[rk]
				_prep_choices_state[str(rk)] = rv.duplicate(true) if rv is Array else rv
			fight_prep_changed.emit("apply_advisor_prep_preset", {"situation": sit})
			_rebuild_fight_prep_overlay(),
		"AdvisorPrepPresetBtn",
		&"",
		Vector2.ZERO,
		{"title": _tr("ui.fight.dao_prep_advisor_btn"), "summary": _tr("ui.fight.dao_prep_advisor_tip")},
		prep_busy,
		11
	)
	var csb := _W.sb(Color("#1B130E"), Color("#7A6136"), 1, 3, 8, 5)
	for raw_ch in visible_choices:
		var ch: Dictionary = raw_ch as Dictionary
		var sid: String = str(ch.get("id", ""))
		if sid == "":
			continue
		var wname: String = str(ch.get("way_name", ch.get("way", sid)))
		var eff_name: String = str(ch.get("requires_effect", sid))
		var mode_s: String = str(ch.get("mode", "single"))
		var row_box := _W.panel_vbox(sec, csb, 4, "DaoPrepRow_" + sid)
		var top_r := _W.hbox(row_box, 8)
		var name_lbl := _W.lbl(top_r, "%s · %s" % [wname, eff_name], 12, Color("#F4E5C0"), false, &"", "", true)
		TooltipLayer.set_tip(
			name_lbl,
			{
				"title": eff_name,
				"summary": _tr("ui.fight.dao_prep_choice_tip", {"way": wname, "effect": eff_name, "mode": mode_s})
			}
		)
		if mode_s == "int_range":
			var lo: int = int(ch.get("min", 0))
			var hi: int = int(ch.get("max", 0))
			var cur_i: int = clampi(
				int(_prep_choices_state.get(sid, ch.get("current_value", ch.get("default", lo)))), lo, hi
			)
			_prep_choices_state[sid] = cur_i
			_W.btn(
				top_r,
				"-",
				func(): _emit_prep_choice(sid, maxi(lo, cur_i - 1)),
				"DaoPrepDec_" + sid,
				&"",
				Vector2(28, 24),
				null,
				cur_i <= lo or prep_busy
			)
			_W.lbl(
				top_r,
				_tr("ui.fight.dao_prep_range", {"value": cur_i, "max": hi}),
				12,
				Color("#E8C678"),
				false,
				&"",
				"DaoPrepVal_" + sid
			)
			_W.btn(
				top_r,
				"+",
				func(): _emit_prep_choice(sid, mini(hi, cur_i + 1)),
				"DaoPrepInc_" + sid,
				&"",
				Vector2(28, 24),
				null,
				cur_i >= hi or prep_busy
			)
		elif mode_s == "single":
			var cur_s: String = str(_prep_choices_state.get(sid, ch.get("current_value", ch.get("default", ""))))
			_prep_choices_state[sid] = cur_s
			var opt_flow := _W.hflow(row_box, 6, 4)
			for raw_opt in Array(ch.get("options", [])):
				var opt_id: String = str(raw_opt)
				var obtn := _make_prep_opt_btn(opt_flow, sid, opt_id, cur_s == opt_id, prep_busy)
				obtn.toggled.connect(
					func(on: bool):
						if is_fight_prep_busy():
							return
						if not on and cur_s == opt_id:
							obtn.set_pressed_no_signal(true)
							return
						_emit_prep_choice(sid, opt_id)
				)
		else:
			var max_p: int = maxi(1, int(ch.get("max_picks", 1)))
			var min_p: int = maxi(0, int(ch.get("min_picks", 0)))
			var raw_cur: Variant = _prep_choices_state.get(sid, ch.get("current_value", ch.get("default", [])))
			var cur_arr: Array = Array(raw_cur).duplicate() if raw_cur is Array else []
			_prep_choices_state[sid] = cur_arr
			_W.lbl(
				top_r,
				_tr("ui.fight.dao_prep_picks", {"count": cur_arr.size(), "max": max_p}),
				11,
				Color("#E8C678"),
				false,
				&"",
				"DaoPrepCount_" + sid
			)
			var opt_flow := _W.hflow(row_box, 6, 4)
			for raw_opt in Array(ch.get("options", [])):
				var opt_id: String = str(raw_opt)
				var is_on: bool = cur_arr.has(opt_id)
				var obtn := _make_prep_opt_btn(
					opt_flow,
					sid,
					opt_id,
					is_on,
					((not is_on and cur_arr.size() >= max_p) or (is_on and cur_arr.size() <= min_p)) or prep_busy
				)
				obtn.toggled.connect(
					func(on: bool):
						if is_fight_prep_busy():
							return
						var nxt_arr: Array = cur_arr.duplicate()
						if on:
							if not nxt_arr.has(opt_id) and nxt_arr.size() < max_p:
								nxt_arr.append(opt_id)
						elif nxt_arr.size() > min_p:
							nxt_arr.erase(opt_id)
						_emit_prep_choice(sid, nxt_arr)
				)


func _make_prep_opt_btn(parent: Control, sid: String, opt_id: String, is_on: bool, dis: bool) -> Button:
	var b := _W.btn(
		parent,
		opt_id.replace("_", " ").capitalize(),
		Callable(),
		"DaoPrepOpt_%s_%s" % [sid, opt_id],
		&"",
		Vector2.ZERO,
		null,
		dis,
		11
	)
	b.toggle_mode = true
	b.button_pressed = is_on
	_W.style_active_tab(b, is_on, true)
	return b


func _add_prep_badge(
	row: Control,
	bname: String,
	lname: String,
	text: String,
	bg: Color,
	border: Color,
	fg: Color,
	fs: int,
	pad_x: int,
	tip: Dictionary,
	a11y: String = "",
	icon_id: String = ""
) -> void:
	var clean_txt: String = text.strip_edges().trim_prefix("◆ ").trim_prefix("◆")
	var p := _W.panel(row, _W.sb(bg, border, 1, 3, pad_x, 3), bname)
	var ic_tex: Texture2D = UiSymbols.tex(icon_id) if icon_id != "" else null
	if ic_tex != null:
		var hb := _W.hbox(p, 5, bname + "Row")
		hb.alignment = BoxContainer.ALIGNMENT_CENTER
		var tr := _W.tex_rect(hb, ic_tex, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, bname + "Icon")
		tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_W.lbl(hb, clean_txt, fs, fg, false, &"", lname)
	else:
		_W.lbl(p, clean_txt, fs, fg, false, &"", lname)
	if a11y != "":
		p.accessibility_name = a11y
	TooltipLayer.set_tip(p, tip)


func _build_fight_prep_odds_panel(parent: Control) -> void:
	var odds: Dictionary = Dictionary(_prep_ctx.get("odds_preview", {}))
	var odds_stale: bool = _prep_odds_busy or _prep_pending_edits
	if odds.is_empty() and not odds_stale:
		return
	var panel := _W.panel(parent, _W.sb(Color("#140E0B"), Color("#9E7F45"), 1, 4, 10, 6), "FightPrepOddsPanel")
	var row := _W.hflow(panel, 8, 4, "FightPrepOddsRow")
	var mode: String = str(odds.get("mode", "")).strip_edges().to_lower()
	var sit: String = str(_prep_ctx.get("situation", odds.get("situation", "foreseen"))).strip_edges().to_lower()
	var odds_sit: String = str(odds.get("situation", sit)).strip_edges().to_lower()
	# FP-19: any foreseen-style fight (foreseen, spar, challenge, quest...) shows its % when p_hat is passed;
	# Ambush / Blind stay qualitative-only.
	var qualitative_only: bool = sit in ["ambush", "blind"] or odds_sit in ["ambush", "blind"]
	if odds.is_empty():
		# Busy with no previous preview yet: a neutral recalculating chip, never a guessed band.
		var busy_txt: String = _tr("ui.fight.recalculating")
		_add_prep_badge(
			row,
			"FightPrepOddsBadge",
			"FightPrepOddsLabel",
			busy_txt,
			Color("#241912"),
			Color("#9E7F45"),
			Color("#F4EEDB"),
			13,
			8,
			{"title": busy_txt, "summary": _tr("ui.fight.simulated_trial_fights_using_your_current_pr")},
			"",
			"badge_star_dao"
		)
	elif (mode == "trial_fights") or (mode == "" and not qualitative_only and odds.has("p_hat")):
		var fmt: Dictionary = HudReadouts.format_foreseen_odds(odds)
		var pct_txt: String = str(fmt.get("text", "50%"))
		_add_prep_badge(
			row,
			"FightPrepOddsBadge",
			"FightPrepOddsLabel",
			(
				"%s%s"
				% [
					str(fmt.get("pill_text", pct_txt)),
					(" · " + _tr("ui.fight.recalculating")) if odds_stale else ""
				]
			),
			Color("#2C2014"),
			Color("#E3B860"),
			Color("#F4E5C0"),
			13,
			8,
			{
				"title": _tr("ui.fight.foreseen_fight_odds", {"p0": pct_txt}),
				"fact": str(fmt.get("fact_text", "")),
				"summary": _tr("ui.fight.simulated_trial_fights_using_your_current_pr"),
				"lines": Array(fmt.get("tooltip_lines", []))
			},
			"",
			"badge_star_dao"
		)
	else:
		# Ambush / Blind: qualitative rating band ONLY — strictly zero '%' characters.
		var qfmt: Dictionary = HudReadouts.format_qualitative_band(odds)
		var band_disp: String = str(qfmt.get("band_display", "Even")).strip_edges().trim_prefix("◆ ").trim_prefix("◆")
		_add_prep_badge(
			row,
			"FightPrepOddsBadge",
			"FightPrepOddsLabel",
			(
				"%s%s"
				% [
					str(qfmt.get("pill_text", "Even · Ambush")),
					(" · " + _tr("ui.fight.recalculating")) if odds_stale else ""
				]
			),
			Color("#241912"),
			Color("#D8A657"),
			Color("#F4EEDB"),
			13,
			8,
			{
				"title": _tr("ui.fight.encounter_estimate", {"p0": band_disp}),
				"fact": _tr("ui.fight.qualitative_estimate_only", {"p0": str(qfmt.get("sit_word", "Ambush"))}),
				"summary": _tr("ui.fight.surprised_or_blind_encounters_show_a_qualita"),
				"lines": Array(qfmt.get("tooltip_lines", []))
			},
			"",
			"badge_star_dao"
		)
	if bool(odds.get("alarm_stepped", false)):
		_add_prep_badge(
			row,
			"FightPrepAlarmBadge",
			"",
			_tr("ui.fight.alarm_array_stepped_up"),
			Color("#1A2D26"),
			Color("#6EC29C"),
			Color("#CFEFE0"),
			12,
			7,
			{
				"title": _tr("ui.fight.alarm_array_step_up"),
				"fact": _tr("ui.fight.encounter_readiness_upgraded"),
				"summary": _tr("ui.fight.your_alarm_array_warned_you_in_time_stepping")
			},
			"",
			"status_shield"
		)
	if bool(odds.get("enemy_talisman_caution", false)):
		_add_prep_badge(
			row,
			"FightPrepW6Chip",
			"FightPrepW6Label",
			_tr("ui.fight.talisman_caution"),
			Color("#3A2414"),
			Color("#E8A444"),
			Color("#FFE4B5"),
			12,
			7,
			{
				"title": _tr("ui.fight.combat_talisman_caution"),
				"fact": _tr("ui.fight.non_spoiler_warning"),
				"summary": _tr("ui.fight.this_opponent_is_seasoned_enough_to_carry_co")
			},
			_tr("ui.fight.talisman_caution_opponent_may_carry_hidden_c"),
			"status_warn"
		)


func _build_fight_prep_enemy_intel_panel(parent: Control) -> void:
	var raw_intel: Variant = _prep_ctx.get("enemy_intel", null)
	if not (raw_intel is Dictionary) or (raw_intel as Dictionary).is_empty():
		return
	var intel: Dictionary = raw_intel as Dictionary
	var sit: String = str(_prep_ctx.get("situation", "foreseen")).strip_edges().to_lower()
	var intel_lvl: String = str(intel.get("intel_level", sit)).strip_edges().to_lower()
	var is_hidden: bool = (
		bool(intel.get("hidden", false))
		or bool(intel.get("boss_secrecy_preserved", false))
		or bool(_prep_ctx.get("boss_secrecy_preserved", false))
		or intel_lvl in ["secret", "blind"]
		or sit == "blind"
	)
	var panel := _W.panel(parent, _W.sb(Color("#150F0B"), Color("#8C6B38"), 1, 4, 10, 6), "FightPrepIntelPanel")
	var vbox := _W.vbox(panel, 4, "FightPrepIntelVBox")

	# Case 1: Hidden / Secret Boss / Blind — strict secrecy (NEVER read or show enemy_id, name, or stats!)
	if is_hidden:
		var hrow := _W.hbox(vbox, 6, "FightPrepIntelVeiled")
		var ic_tex: Texture2D = UiSymbols.tex("status_warn", _colourblind)
		if ic_tex != null:
			var ic := _W.tex_rect(hrow, ic_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "IntelVeiledIcon")
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_W.lbl(
			hrow,
			_tr_or("ui.fight.intel_veiled_title", "Veiled Adversary"),
			13,
			Color("#E8C882"),
			false,
			&"RowLabel",
			"FightPrepIntelTitle"
		)
		_W.wlbl(
			vbox,
			_tr_or(
				"ui.fight.intel_veiled_body",
				"Aura concealed — opponent identity, realm, and techniques cannot be scouted before battle."
			),
			11,
			Color("#D8CFC0"),
			&"",
			"FightPrepIntelVeiledBody",
			true
		)
		return

	# Case 2: Ambush — name & realm ONLY (zero tactical stats / offense layers / curses)
	if sit == "ambush" or intel_lvl == "ambush" or not bool(intel.get("available", false)):
		var foe_nm_a: String = str(intel.get("name", "")).strip_edges()
		if foe_nm_a == "":
			foe_nm_a = _tr_or("ui.fight.intel_unknown_foe", "Unknown Opponent")
		var realm_a: String = Loc.en_realm(str(intel.get("realm_label", "")).strip_edges(), _loc())
		var hdr_a: String = "%s · %s" % [foe_nm_a, realm_a] if realm_a != "" else foe_nm_a
		var arow := _W.hbox(vbox, 6, "FightPrepIntelAmbush")
		_W.lbl(arow, _tr_or("ui.fight.intel_heading", "OPPONENT INTEL"), 10, Color("#C9A25A"))
		_W.lbl(arow, hdr_a, 13, Color("#F4E5C0"), false, &"RowLabel", "FightPrepIntelTitle")
		_W.wlbl(
			vbox,
			_tr_or("ui.fight.intel_ambush_note", "Ambush — only name and realm are visible before clash."),
			11,
			Color("#C9B99C"),
			&"",
			"FightPrepIntelAmbushNote",
			true
		)
		return

	# Case 3: Foreseen — full tactical scouting strip (style, threats, sustain risk, realm delta)
	var foe_nm: String = str(intel.get("name", "")).strip_edges()
	var realm_lbl: String = Loc.en_realm(str(intel.get("realm_label", "")).strip_edges(), _loc())
	var top_row := _W.hbox(vbox, 8, "FightPrepIntelForeseen")
	_W.lbl(top_row, _tr_or("ui.fight.intel_heading", "OPPONENT INTEL"), 10, Color("#C9A25A"))
	_W.lbl(
		top_row,
		("%s · %s" % [foe_nm, realm_lbl]) if (foe_nm != "" and realm_lbl != "") else (foe_nm if foe_nm != "" else realm_lbl),
		13,
		Color("#F4E5C0"),
		false,
		&"RowLabel",
		"FightPrepIntelTitle",
		true
	)
	var p_realm: int = int(_prep_ctx.get("realm_index", -1))
	var e_realm: int = int(intel.get("realm_index", -1))
	if p_realm >= 0 and e_realm >= 0:
		var r_delta: int = e_realm - p_realm
		var d_txt: String = (
			_tr_or("ui.fight.intel_realm_higher", "+{p0} Realm", {"p0": r_delta})
			if r_delta > 0
			else (
				_tr_or("ui.fight.intel_realm_lower", "{p0} Realm", {"p0": r_delta})
				if r_delta < 0
				else _tr_or("ui.fight.intel_realm_even", "Even Realm")
			)
		)
		var d_col: Color = Color("#E87A68") if r_delta > 0 else (Color("#6ED6A0") if r_delta < 0 else Color("#E8C882"))
		var d_pill := _W.panel(top_row, _W.sb(Color("#1C130E"), d_col, 1, 3, 6, 1), "IntelRealmDeltaBadge")
		_W.lbl(d_pill, d_txt, 11, d_col, false, &"RowLabel", "IntelRealmDeltaLabel")

	var chips_flow := _W.hflow(vbox, 6, 4, "FightPrepIntelChips")
	# Offense style layers (Body / Qi / Soul)
	var layers: Dictionary = Dictionary(intel.get("offense_layers", {}))
	var style_parts: PackedStringArray = PackedStringArray()
	var body_p: float = float(layers.get("body_pct", 0.0))
	var qi_p: float = float(layers.get("qi_pct", 0.0))
	var soul_p: float = float(layers.get("soul_pct", 0.0))
	if body_p >= 1.0:
		style_parts.append("%s %.0f%%" % [_tr_or("ui.fight.intel_layer_body", "Body"), body_p])
	if qi_p >= 1.0:
		style_parts.append("%s %.0f%%" % [_tr_or("ui.fight.intel_layer_qi", "Qi"), qi_p])
	if soul_p >= 1.0:
		style_parts.append("%s %.0f%%" % [_tr_or("ui.fight.intel_layer_soul", "Soul"), soul_p])
	if not style_parts.is_empty():
		var st_p := _W.panel(chips_flow, _W.sb(Color("#201711"), Color("#9E7F45"), 1, 3, 6, 2), "IntelStyleChip")
		_W.lbl(st_p, "%s: %s" % [_tr_or("ui.fight.intel_style", "Style"), " / ".join(style_parts)], 11, Color("#EFE3C8"))

	# Dominant elements
	var dom_els: Array = Array(intel.get("dominant_elements", []))
	if not dom_els.is_empty():
		var el_names: PackedStringArray = PackedStringArray()
		for raw_el in dom_els:
			if raw_el is Dictionary:
				var el_l: String = str((raw_el as Dictionary).get("label", (raw_el as Dictionary).get("id", "")))
				if el_l != "":
					el_names.append(el_l)
			elif raw_el is String and str(raw_el) != "":
				el_names.append(str(raw_el))
		if not el_names.is_empty():
			var el_p := _W.panel(chips_flow, _W.sb(Color("#1A1724"), Color("#7B8FD6"), 1, 3, 6, 2), "IntelElementsChip")
			_W.lbl(el_p, ", ".join(el_names), 11, Color("#D8E2FF"))

	# Ward / defense intent & sustain risk
	var w_intent: String = str(intel.get("ward_intent", "none")).strip_edges().to_lower()
	var w_pts: float = float(intel.get("ward_pts", 0.0))
	var bs_pct: float = float(intel.get("body_shield_pct", 0.0))
	var ward_txt: String = _intel_ward_label(w_intent, w_pts, bs_pct)
	if ward_txt != "":
		var w_p := _W.panel(chips_flow, _W.sb(Color("#142220"), Color("#54B8A8"), 1, 3, 6, 2), "IntelWardChip")
		_W.lbl(w_p, ward_txt, 11, Color("#D2F4EE"))

	# Sustain risk summary (explicit field or derived from heavy ward / soul pressure / multi-curse)
	var sustain_txt: String = str(intel.get("sustain_risk", "")).strip_edges()
	if sustain_txt == "":
		if w_intent in ["heavy_ward", "cleanse_ward"] or w_pts >= 400.0:
			sustain_txt = _tr_or("ui.fight.intel_sustain_attrition", "Sustain Risk: Ward Attrition")
		elif soul_p >= 25.0:
			sustain_txt = _tr_or("ui.fight.intel_sustain_soul", "Sustain Risk: Soul Pressure")
		elif Array(intel.get("curse_tags", [])).size() >= 2:
			sustain_txt = _tr_or("ui.fight.intel_sustain_curse", "Sustain Risk: Heavy Curses")
	if sustain_txt != "":
		var sus_p := _W.panel(chips_flow, _W.sb(Color("#2D1912"), Color("#E89B48"), 1, 3, 6, 2), "IntelSustainChip")
		_W.lbl(sus_p, sustain_txt, 11, Color("#FFE2B8"))

	# Threat / curse tags
	var curses: Array = Array(intel.get("curse_tags", []))
	if not curses.is_empty():
		var c_names: PackedStringArray = PackedStringArray()
		for raw_c in curses:
			var cs: String = FightLog.humanize_id(str(raw_c))
			if cs != "":
				c_names.append(cs)
		if not c_names.is_empty():
			var c_p := _W.panel(chips_flow, _W.sb(Color("#2E1414"), Color("#D65A52"), 1, 3, 6, 2), "IntelThreatsChip")
			_W.lbl(c_p, "%s: %s" % [_tr_or("ui.fight.intel_threats", "Threats"), ", ".join(c_names)], 11, Color("#FFD6D0"))


func _intel_ward_label(ward_intent: String, w_pts: float, bs_pct: float) -> String:
	match ward_intent:
		"heavy_ward":
			return _tr_or("ui.fight.intel_ward_heavy", "Heavy Ward ({p0})", {"p0": _amount(w_pts)})
		"light_ward":
			return _tr_or("ui.fight.intel_ward_light", "Ward ({p0})", {"p0": _amount(w_pts)})
		"body_shield":
			return _tr_or("ui.fight.intel_ward_body", "Body Shield ({p0}%)", {"p0": "%.0f" % bs_pct})
		"cleanse_ward":
			return _tr_or("ui.fight.intel_ward_cleanse", "Cleanse Ward")
		"extra_wards":
			return _tr_or("ui.fight.intel_ward_extra", "Layered Wards")
		_:
			return ""


func _build_fight_prep_formation_section(parent: Control) -> void:
	var presets: Array = Array(_prep_ctx.get("formation_presets", []))
	if presets.is_empty():
		return
	var sit: String = str(_prep_ctx.get("situation", "foreseen")).strip_edges().to_lower()
	var is_foreseen: bool = sit == "" or sit == "foreseen"
	var any_switch: bool = false
	for raw_p in presets:
		if raw_p is Dictionary and is_foreseen and bool((raw_p as Dictionary).get("can_switch", false)):
			any_switch = true
			break
	var sec := _W.vbox(parent, 5, "FightPrepFormationPanel")
	var hdr_row := _W.hbox(sec, 6, "PrepFormationHeaderRow")
	var hdr_txt: String = (
		_tr_or("ui.fight.prep_formation_heading", "Foreseen Formation Preset")
		if any_switch
		else _tr_or("ui.fight.prep_formation_locked_heading", "Formation Preset (Locked)")
	)
	_W.lbl(hdr_row, hdr_txt, 11, Color("#C9A25A"), false, &"", "PrepFormationHeading")
	if not any_switch:
		_W.lbl(
			hdr_row,
			_tr_or("ui.fight.prep_formation_locked_note", "Read-only in Ambush / Blind"),
			10,
			Color("#B8A583"),
			false,
			&"",
			"PrepFormationLockedNote"
		)
	var row := _W.hflow(sec, 6, 4, "PrepFormationPresetsRow")
	var prep_busy: bool = is_fight_prep_busy()
	for raw_p in presets:
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		var pid: String = str(p.get("id", ""))
		var name_key: String = str(p.get("name_key", "")).strip_edges()
		var pname: String = ""
		if name_key != "" and _loc() != null and _loc().has_key(name_key):
			pname = _tr(name_key)
		elif pid == "":
			pname = (
				_tr("ui.formation.plain_row")
				if (_loc() != null and _loc().has_key("ui.formation.plain_row"))
				else _tr("ui.fight.plain_row")
			)
		else:
			var fallback_nm: String = str(p.get("name", "")).strip_edges()
			if _loc() != null:
				var base_rec: Dictionary = p.duplicate()
				if fallback_nm == "":
					base_rec["name"] = FightLog.humanize_id(pid)
				pname = _loc().resolve_data("crafting_diagrams", pid, "name", base_rec, "en")
				if pname.begins_with("[MISSING:"):
					pname = fallback_nm
			else:
				pname = fallback_nm
			if pname == "":
				pname = FightLog.humanize_id(pid)
		var is_sel: bool = pid == _prep_formation_preset_id
		var can_sel: bool = (
			any_switch
			and bool(p.get("can_switch", false))
			and bool(p.get("can_select", true))
		)
		var btn_txt: String = pname
		if pid != "":
			var lv_i: int = int(p.get("level_eff", p.get("level", 1)))
			var fuel_i: int = int(p.get("fuel", 0))
			btn_txt = "%s (Lv%d%s)" % [pname, lv_i, (" · %d" % fuel_i) if fuel_i > 0 else ""]
		var btn := Button.new()
		btn.name = "PrepFormationPreset_" + (pid if pid != "" else "plain")
		btn.toggle_mode = true
		btn.button_pressed = is_sel
		btn.disabled = (not can_sel) or prep_busy
		btn.text = btn_txt
		_W.style_active_tab(btn, is_sel, true)
		var rsn: String = str(p.get("reason", ""))
		TooltipLayer.set_tip(
			btn,
			{
				"title": pname,
				"fact": _tr_or(
					"ui.fight.prep_formation_fact",
					"Nodes: {p0} · Fuel: {p1}",
					{"p0": int(p.get("open_nodes", 0)), "p1": int(p.get("fuel", 0))}
				),
				"summary": (
					_tr_or("ui.fight.prep_formation_locked_tip", "Formation presets cannot be switched during Ambush or Blind encounters.")
					if not any_switch
					else (rsn if rsn != "" else _tr_or("ui.fight.prep_formation_tip", "Select this saved formation preset for the upcoming Foreseen fight."))
				),
			}
		)
		btn.pressed.connect(
			func():
				if not can_sel or is_fight_prep_busy():
					return
				_prep_formation_preset_id = pid
				fight_prep_changed.emit("set_diagram_preset", {"slot": "foreseen", "preset_id": pid, "diagram_id": pid})
				_rebuild_fight_prep_overlay()
		)
		row.add_child(btn)


func _build_fight_prep_companions_section(parent: Control) -> void:
	var sit: String = str(_prep_ctx.get("situation", "foreseen")).strip_edges().to_lower()
	if sit != "" and sit != "foreseen":
		return
	var comp_d: Dictionary = Dictionary(_prep_ctx.get("companions", {}))
	if comp_d.is_empty():
		return
	var beasts: Array = Array(comp_d.get("beasts", []))
	var swarms: Array = Array(comp_d.get("swarms", []))
	var overload_notes: Array = Array(comp_d.get("overload_notes", []))
	if beasts.is_empty() and swarms.is_empty():
		return
	var sec := _W.vbox(parent, 5, "FightPrepCompanionsPanel")
	_W.lbl(
		sec,
		_tr_or("ui.fight.prep_companions_heading", "Companions & Swarms (Foreseen War Room)"),
		11,
		Color("#C9A25A"),
		false,
		&"",
		"PrepCompanionsHeading"
	)

	# Spirit Beasts interactive toggles
	var prep_busy: bool = is_fight_prep_busy()
	if not beasts.is_empty():
		var b_row := _W.hflow(sec, 6, 4, "PrepBeastsRow")
		for raw_b in beasts:
			if not (raw_b is Dictionary):
				continue
			var b: Dictionary = raw_b as Dictionary
			var bid: String = str(b.get("id", ""))
			if bid == "":
				continue
			var bname: String = str(b.get("name", bid))
			var is_act: bool = bool(_prep_beast_active.get(bid, b.get("active", true)))
			var can_tog: bool = bool(b.get("can_toggle", true))
			var loyal: bool = bool(b.get("loyal", true))
			var f6_loss_p: float = float(b.get("f6_loss_risk_pct", 0.0))
			var st_word: String = (
				_tr_or("ui.fight.prep_beast_active", "Active")
				if is_act
				else _tr_or("ui.fight.prep_beast_benched", "Benched")
			)
			var btn := Button.new()
			btn.name = "PrepBeastToggle_" + bid
			btn.toggle_mode = true
			btn.button_pressed = is_act
			btn.disabled = (not can_tog) or prep_busy
			btn.text = "%s: %s" % [bname, st_word]
			_W.style_active_tab(btn, is_act, true)
			var tip_sum: String = (
				_tr_or("ui.fight.prep_beast_low_loyalty", "Loyalty too low to toggle for this fight.")
				if not loyal
				else (
					_tr_or(
						"ui.fight.prep_beast_f6_tip",
						"F6 injury risk on defeat: {p0}%. Bench to protect your Spirit Beast.",
						{"p0": "%.0f" % f6_loss_p}
					)
					if f6_loss_p > 0.0
					else _tr_or("ui.fight.prep_beast_tip", "Toggle whether this Spirit Beast joins the upcoming battle.")
				)
			)
			TooltipLayer.set_tip(btn, {"title": bname, "fact": Loc.en_realm(str(b.get("realm_label", "")), _loc()), "summary": tip_sum})
			btn.toggled.connect(
				func(next_on: bool):
					if is_fight_prep_busy():
						return
					_prep_beast_active[bid] = next_on
					fight_prep_changed.emit("set_fight_prep_beast_active", {"beast_id": bid, "active": next_on})
					_rebuild_fight_prep_overlay()
			)
			b_row.add_child(btn)
			if is_act and f6_loss_p > 0.0:
				_W.lbl(
					b_row,
					_tr_or("ui.fight.prep_f6_injury_warn", "F6 injury risk {p0}%", {"p0": "%.0f" % f6_loss_p}),
					11,
					Color("#E89B48"),
					false,
					&"",
					"PrepBeastF6Warn_" + bid
				)

	# Spirit Insect Swarms / Colonies deployment controls
	var csb := _W.sb(Color("#1A120D"), Color("#7A6136"), 1, 3, 8, 5)
	for raw_sw in swarms:
		if not (raw_sw is Dictionary):
			continue
		var sw: Dictionary = raw_sw as Dictionary
		var cid: String = str(sw.get("id", ""))
		if cid == "":
			continue
		var sp_id: String = str(sw.get("species_id", "")).strip_edges()
		var sw_fallback: String = str(sw.get("name", "")).strip_edges()
		if sw_fallback == "":
			sw_fallback = FightLog.humanize_id(sp_id if sp_id != "" else cid)
		var sw_nm: String = sw_fallback
		if sp_id != "" and _loc() != null:
			var resolved_sw: String = _loc().resolve_data("creatures_linh_trung", sp_id, "name", {"name": sw_fallback})
			if not resolved_sw.is_empty() and not resolved_sw.begins_with("[MISSING:"):
				sw_nm = resolved_sw
		var total_cnt: int = maxi(0, int(sw.get("count", 0)))
		var cur_dep: int = clampi(int(_prep_colony_deploy.get(cid, sw.get("deploy_count", 0))), 0, total_cnt)
		_prep_colony_deploy[cid] = cur_dep
		var lock_key: String = str(sw.get("deploy_locked_reason_key", sw.get("locked_reason_key", ""))).strip_edges()
		var lock_tip: String = ""
		if lock_key != "":
			lock_tip = _tr_or(
				lock_key,
				str(
					sw.get(
						"deploy_locked_reason",
						_tr_or("ui.fight.prep_swarm_deploy_locked", "Colony deployment is locked at your current realm or tier.")
					)
				)
			)
		elif str(sw.get("deploy_locked_reason", "")).strip_edges() != "":
			lock_tip = str(sw.get("deploy_locked_reason", "")).strip_edges()
		var is_dep_locked: bool = bool(sw.get("deploy_locked", false)) or bool(sw.get("over_tier", false)) or lock_key != ""
		var can_dep: bool = bool(sw.get("can_deploy", true)) and total_cnt > 0 and not is_dep_locked
		var max_dep: int = clampi(int(sw.get("max_deploy_count", total_cnt)), 0, total_cnt)
		var can_reduce: bool = (not prep_busy) and (not bool(sw.get("dormant", false))) and cur_dep > 0
		var can_increase: bool = (not prep_busy) and can_dep and cur_dep < max_dep
		var n_eff: int = int(sw.get("n_eff", cur_dep))
		var est_loss: int = int(sw.get("est_loss_on_defeat", 0))
		var attr_pct: float = float(sw.get("attrition_risk_pct", 0.0))
		var step: int = 1 if total_cnt <= 10 else (5 if total_cnt <= 50 else 10)

		var row_box := _W.panel_vbox(sec, csb, 3, "PrepSwarmRow_" + cid)
		var top_r := _W.hbox(row_box, 6)
		var sw_lbl: Label = _W.lbl(
			top_r,
			"%s (%d/%d)" % [sw_nm, cur_dep, total_cnt],
			12,
			Color("#F4E5C0"),
			false,
			&"RowLabel",
			"PrepSwarmLabel_" + cid,
			true
		)
		var lock_tip_dict: Variant = {"title": sw_nm, "summary": lock_tip} if lock_tip != "" else null
		if lock_tip_dict != null:
			TooltipLayer.set_tip(sw_lbl, lock_tip_dict)
		var set_deploy_cb := func(nxt_val: int):
			if is_fight_prep_busy():
				return
			var cl: int = clampi(nxt_val, 0, max_dep if nxt_val > cur_dep else total_cnt)
			_prep_colony_deploy[cid] = cl
			fight_prep_changed.emit("set_fight_prep_colony_deploy", {"colony_id": cid, "count": cl})
			_rebuild_fight_prep_overlay()
		_W.btn(
			top_r,
			"0",
			func(): set_deploy_cb.call(0),
			"PrepSwarmZero_" + cid,
			&"",
			Vector2(26, 24),
			null,
			not can_reduce,
			11
		)
		_W.btn(
			top_r,
			"-",
			func(): set_deploy_cb.call(cur_dep - step),
			"PrepSwarmDec_" + cid,
			&"",
			Vector2(26, 24),
			null,
			not can_reduce,
			11
		)
		_W.lbl(top_r, str(cur_dep), 12, Color("#E8C678"), false, &"", "PrepSwarmVal_" + cid)
		_W.btn(
			top_r,
			"+",
			func(): set_deploy_cb.call(cur_dep + step),
			"PrepSwarmInc_" + cid,
			&"",
			Vector2(26, 24),
			lock_tip_dict,
			not can_increase,
			11
		)
		_W.btn(
			top_r,
			_tr_or("ui.fight.prep_swarm_max", "Max"),
			func(): set_deploy_cb.call(max_dep),
			"PrepSwarmMax_" + cid,
			&"",
			Vector2(38, 24),
			lock_tip_dict,
			not can_increase,
			11
		)
		var warn_parts: PackedStringArray = PackedStringArray()
		if cur_dep > 0 and n_eff > 0 and n_eff < cur_dep:
			warn_parts.append(
				_tr_or("ui.fight.prep_swarm_trimmed", "Trimmed to {p0} effective by budget", {"p0": n_eff})
			)
		if cur_dep > 0 and (est_loss > 0 or attr_pct > 0.0):
			warn_parts.append(
				_tr_or(
					"ui.fight.prep_swarm_f6_attrition",
					"F6 attrition on defeat: ~{p0} lost ({p1}%)",
					{"p0": est_loss, "p1": "%.0f" % attr_pct}
				)
			)
		if bool(sw.get("dormant", false)):
			warn_parts.append(_tr_or("ui.fight.prep_swarm_dormant", "Dormant colony cannot deploy"))
		elif lock_tip != "":
			warn_parts.append(lock_tip)
		if not warn_parts.is_empty():
			_W.wlbl(row_box, " · ".join(warn_parts), 11, Color("#E88A78"), &"", "PrepSwarmWarn_" + cid, true)

	# Global F6 swarm budget trim / overload warnings
	var sw_budget: int = int(comp_d.get("swarm_budget", 0))
	var sw_load: int = int(comp_d.get("swarm_raw_load", 0))
	if (sw_budget > 0 and sw_load > sw_budget) or not overload_notes.is_empty():
		var w_panel := _W.panel(sec, _W.sb(Color("#2E1612"), Color("#D66A48"), 1, 3, 8, 4), "PrepSwarmTrimWarning")
		var w_row := _W.hbox(w_panel, 6)
		var w_ic_tex: Texture2D = UiSymbols.tex("status_warn", _colourblind)
		if w_ic_tex != null:
			var w_ic := _W.tex_rect(w_row, w_ic_tex, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "PrepTrimWarnIcon")
			w_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			w_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var note_parts: PackedStringArray = PackedStringArray()
		if sw_budget > 0 and sw_load > sw_budget:
			note_parts.append(
				_tr_or(
					"ui.fight.prep_swarm_budget_exceeded",
					"Swarm load {p0}/{p1} exceeds control budget — excess insects trimmed.",
					{"p0": sw_load, "p1": sw_budget}
				)
			)
		for raw_n in overload_notes:
			var ns: String = str(raw_n).strip_edges()
			if ns != "":
				note_parts.append(ns)
		_W.wlbl(w_row, " | ".join(note_parts), 11, Color("#FFD4B8"), &"", "PrepSwarmTrimWarningLabel", true)


## True once playback has reached the end.
func ended() -> bool:
	return _pb != null and _t >= float(_pb.end_ms)


## The art slots of [param side] ("A" or "B"), in loadout order (for the demo checks).
func art_slots(side: String) -> Array:
	return _cols[side].slots


## The chips shown in [param side]'s row [param row] ("buffs", "debuffs", "status").
func chips(side: String, row: String) -> Array:
	return _cols[side][row].get_children()


## Returns the named VFX and UI anchor controls inside the Duel Scroll and full-screen overlays for Phase 2
## [FightVfxLayer] binding. Keys: vfx_stage, domain_backdrop, portrait_a, portrait_b, portrait_stage_a,
## portrait_stage_b, ward_ring_a, ward_ring_b, sidekick_a, sidekick_b, ribbon_layer, cutin_layer, link_overlay,
## float_overlay.
func vfx_anchors() -> Dictionary:
	return {
		"vfx_stage": _vfx_stage,
		"domain_backdrop": _domain_layer,
		"portrait_a": _portrait_a,
		"portrait_b": _portrait_b,
		"portrait_stage_a": _portrait_stage_a,
		"portrait_stage_b": _portrait_stage_b,
		"ward_ring_a": _ward_ring_a,
		"ward_ring_b": _ward_ring_b,
		"sidekick_a": _sidekick_a,
		"sidekick_b": _sidekick_b,
		"ribbon_layer": _ribbon_layer,
		"cutin_layer": _cutin_layer,
		"link_overlay": _overlay,
		"float_overlay": _float_overlay,
	}


## Returns the mounted [FightVfxLayer] driving multi-beat combat VFX choreography and persistent Ward Mandalas.
func vfx_layer() -> FightVfxLayer:
	return _vfx_layer


## Returns the mounted [CombatSfxMixer] driving layered combat SFX stems and Tier-3 music ducking.
func sfx_mixer() -> CombatSfxMixer:
	return _sfx_mixer


## Binds the Presentation-layer [AudioManager] so Tier-3 ultimates can temporarily duck the `"Music"` bus.
func set_audio_manager(am: AudioManager) -> void:
	_audio_manager = am
	_sfx_mixer.configure(_sfx_recipes, _audio_manager)
	_sfx_mixer.set_speed(_speed)


## Opens or closes the centered Parchment Log Drawer overlay (z_index = 18).
func set_log_open(open: bool) -> void:
	_log_open = open
	_log_drawer.visible = open
	_vfx_layer.set_suppressed(open)
	if open:
		_state_callouts.clear()
		_layout_log_drawer()
		_float_overlay.queue_redraw()
	else:
		_sync_persistent_vfx()
	_sync_log_drawer_btn()
	_render_result_overlay()


## True while the Parchment Log Drawer overlay is open.
func is_log_open() -> bool:
	return _log_open


## Returns the PlaybackStrip button toggling the centered Parchment Log Drawer.
func log_drawer_button() -> Button:
	return _log_drawer_btn


## Returns the active Duel Scroll backdrop mode ("tribulation", "place", or "wash") for inspection and tests.
func duel_backdrop_mode() -> String:
	return _backdrop_mode


## Returns the fighting-game Top Vitals HUD bar sitting directly above the Duel Scroll.
func vitals_hud_bar() -> PanelContainer:
	return _vitals_hud_bar


## Returns [param side]'s live Tier 4 Combat HUD Telegraph snapshot (`E12, E14, E15, E16`).
func hud_telegraph_state(side: String) -> Dictionary:
	return Dictionary(_cols.get(side, {}).get("hud_telegraph_state", {})).duplicate(true)


## Returns [param side]'s Health [FightStatBar] (or null before open_fight).
func hp_bar(side: String) -> FightStatBar:
	return _cols.get(side, {}).get("hp", null) as FightStatBar


## Returns [param side]'s Linh Lực [FightStatBar] (or null before open_fight).
func qi_bar(side: String) -> FightStatBar:
	return _cols.get(side, {}).get("qi", null) as FightStatBar


## Returns [param side]'s parallel Indigo Soul Integrity [FightStatBar] (`E16`).
func soul_bar(side: String) -> FightStatBar:
	return _cols.get(side, {}).get("soul", null) as FightStatBar


## Returns [param side]'s compact Tier 4 Telegraph Strip container (`E14/E15/E16`).
func telegraph_strip(side: String) -> Control:
	return _cols.get(side, {}).get("telegraph_row", null) as Control


## Returns [param side]'s active Coexisting Stance Banner control (`E15`), or null when inactive.
func stance_banner(side: String) -> Control:
	return _cols.get(side, {}).get("stance_banner", null) as Control


## Returns [param side]'s Ward-Intent corner/HUD badge controls (`E16`).
func ward_intent_badges(side: String) -> Array:
	return Array(_cols.get(side, {}).get("ward_intent_badges", [])).duplicate()


## Sets reduced-motion mode (suppresses companion strike flashes, floating rise, HP lag, and backdrop drift).
func set_reduced_motion(on: bool) -> void:
	_reduced_motion = on
	if _backdrop_mat != null:
		_backdrop_mat.set_shader_parameter("reduced_motion", _effective_reduced_motion())
	_vfx_layer.set_reduced_motion(on)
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


## Returns the active Heavenly Tribulation visual portrait phase (1 = stormy-sky vortex, 2 = manifested avatar)
## for fighter [param side] ("A" or "B"). Non-tribulation fighters return 1.
func side_portrait_phase(side: String) -> int:
	if not _cols.has(side):
		return 1
	return int((_cols[side] as Dictionary).get("portrait_phase", 1))


## Returns the currently rendered portrait texture for fighter [param side] ("A" or "B"), or null.
func side_portrait_texture(side: String) -> Texture2D:
	if not _cols.has(side):
		return null
	var p: Variant = (_cols[side] as Dictionary).get("portrait", null)
	var tex: Texture2D = null
	if p is TextureRect:
		tex = (p as TextureRect).texture
	elif p is Control:
		var art: Node = (p as Control).get_node_or_null("Art")
		if art == null:
			art = (p as Control).find_child("Art", true, false)
		if art is TextureRect:
			tex = (art as TextureRect).texture
	if tex is AtlasTexture and (tex as AtlasTexture).atlas != null:
		return (tex as AtlasTexture).atlas
	return tex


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


## Closes the fight replay screen, clears active prep/hit breakdowns and log drawer, and emits [signal closed].
func close_screen() -> void:
	if not visible:
		return
	# Closing during the KO hold still delivers the verdict beat once (the sting must not be lost).
	if _verdict_delay_remaining > 0.0:
		_verdict_delay_remaining = 0.0
		_emit_verdict_shown_once()
	var was_spectator: bool = _spectator_mode
	var closed_replay_id: String = _spectator_replay_id
	_spectator_mode = false
	_spectator_replay_id = ""
	_spectator_replay_kind = ""
	_spectator_badge.visible = false
	close_fight_prep()
	close_hit_breakdown()
	set_log_open(false)
	_playing = false
	_reset_vfx_sfx_for_scrub(false)
	visible = false
	closed.emit()
	if was_spectator:
		spectator_replay_closed.emit(closed_replay_id)


func _process(delta: float) -> void:
	if not visible:
		return
	if not _state_callouts.is_empty():
		_step_state_callouts(delta)
	if _act_ribbon_timer > 0.0:
		_act_ribbon_timer = maxf(0.0, _act_ribbon_timer - maxf(0.0, delta))
		if _act_ribbon_timer <= 0.0:
			_hide_act_ribbon()
	if _verdict_delay_remaining > 0.0:
		_verdict_delay_remaining = maxf(0.0, _verdict_delay_remaining - maxf(0.0, delta))
		if _verdict_delay_remaining <= 0.0:
			_render_result_overlay()
	if not _playing or _pb == null:
		return
	var prev_t: float = _t
	var was_playing: bool = _playing
	var was_ended: bool = ended()
	var eff_speed: float = _speed
	if _auto_pace:
		var target_sp: float = _recommended_auto_pace_at(_t)
		var blend: float = 1.0 if delta >= 0.25 else clampf(delta * 8.0, 0.0, 1.0)
		_auto_pace_effective_speed = lerpf(_auto_pace_effective_speed, target_sp, blend)
		eff_speed = _auto_pace_effective_speed
		_vfx_layer.set_speed(eff_speed)
		_sfx_mixer.set_speed(eff_speed)
		_update_auto_pace_btn_text()
	var play_dt: float = hit_stop_dilated_delta(delta)
	_t = minf(float(_pb.end_ms), _t + play_dt * 1000.0 * eff_speed)
	if ended():
		_playing = false
	# Live KO: hold the verdict card so the KO climax (triggered below) plays uncovered (FP-06).
	if was_playing and not was_ended and ended() and not _ko_climax_played and not _log_open:
		_verdict_delay_remaining = _verdict_delay_sec()
	_live_render_tick = was_playing and _t > prev_t
	_render()
	_live_render_tick = false
	if was_playing and delta > 0.0 and delta <= 1.5 and _t > prev_t:
		_dispatch_forward_vfx_sfx(prev_t, _t)
	if was_playing and not was_ended and ended() and not _ko_climax_played and not _log_open:
		# No KO to show (no loser): drop the hold and reveal the verdict now.
		if not _trigger_live_ko_climax() and _verdict_delay_remaining > 0.0:
			_verdict_delay_remaining = 0.0
			_render_result_overlay()
	step_hp_lag(delta)


## Returns the fight-clock [param delta] (seconds) after hit-stop time dilation (FP-06 / SJ-04): the slice of
## [param delta] covered by [method FightVfxLayer.current_hit_stop_remaining] advances at `hit_stop_time_scale`
## (0.08) so heavy impacts freeze for real. Unscaled at >= 3.5x speed, under reduced motion or with the log open.
func hit_stop_dilated_delta(delta: float) -> float:
	if delta <= 0.0 or effective_playback_speed() >= 3.5 or _log_open or _effective_reduced_motion():
		return delta
	var hs: float = _vfx_layer.current_hit_stop_remaining() if _vfx_layer != null else 0.0
	if hs <= 0.0:
		return delta
	var hs_scale: float = clampf(float(_cfg.get("hit_stop_time_scale", HIT_STOP_TIME_SCALE_DEFAULT)), 0.0, 1.0)
	var frozen: float = minf(hs, delta)
	return frozen * hs_scale + (delta - frozen)


## Seconds the verdict card is held after a live KO: ui_hud.json `fight_screen.verdict_delay_ms` (850 ms default);
## 0 under reduced motion, headless runs and `--shots` / `--shot-and-quit` (unless [member force_verdict_delay]).
func _verdict_delay_sec() -> float:
	var ms: float = maxf(0.0, float(_cfg.get("verdict_delay_ms", VERDICT_DELAY_MS_DEFAULT)))
	if ms <= 0.0 or _effective_reduced_motion():
		return 0.0
	if not force_verdict_delay and (DisplayServer.get_name() == "headless" or _is_shot_run()):
		return 0.0
	return ms / 1000.0


func _is_shot_run() -> bool:
	if _shot_run_cache < 0:
		_shot_run_cache = 0
		var args: PackedStringArray = OS.get_cmdline_args()
		args.append_array(OS.get_cmdline_user_args())
		for a in args:
			if a == "--shots" or a.begins_with("--shots=") or a == "--shot-and-quit" or a.begins_with("--shot-and-quit="):
				_shot_run_cache = 1
				break
	return _shot_run_cache == 1


## True while the verdict card is being held back after a live KO (FP-06).
func is_verdict_pending() -> bool:
	return _verdict_delay_remaining > 0.0


## Drops any pending KO verdict hold (S skip, scrub, step, restart) so the card shows on the next render.
func _cancel_verdict_delay() -> void:
	_verdict_delay_remaining = 0.0


func _emit_verdict_shown_once() -> void:
	if _verdict_emitted or _fight.is_empty():
		return
	_verdict_emitted = true
	fight_verdict_shown.emit(str(_fight.get("winner", "")).strip_edges().to_upper() == "A")


## Toggles Okabe-Ito red-green colourblind-safe accents (#2B7BBA sky-blue vs #D55E00 vermilion) with explicit borders.
func set_colourblind(on: bool) -> void:
	if _colourblind == on:
		return
	_colourblind = on
	_vfx_layer.set_colourblind(on)
	_apply_colourblind_styles()
	if _pb != null:
		_log_key = ""
		_refresh_scrub_turning_points()
		_render()


## True when red-green colourblind-safe accents are active on the fight screen.
func is_colourblind() -> bool:
	return _colourblind


## Switches between the combat formation diagram and classic box-in-section combat art slots; rebuilds open columns
## in place without disturbing playback time or log state.
func set_show_formation_diagram(on: bool) -> void:
	if _show_formation_diagram == on:
		_sync_diagram_toggle_ui()
		_sync_layout_ratios()
		return
	_show_formation_diagram = on
	_sync_diagram_toggle_ui()
	_sync_layout_ratios()
	if not _fight.is_empty() and _pb != null:
		for side in ["A", "B"]:
			_build_column(side, _fight.a if side == "A" else _fight.b)
		_render()
		_overlay.queue_redraw.call_deferred()
		_float_overlay.queue_redraw.call_deferred()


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
	_diagram_toggle.accessibility_name = (
		_tr("ui.fight.show_formation_diagram_on")
		if _show_formation_diagram
		else _tr("ui.fight.show_formation_diagram_off")
	)
	_diagram_toggle.custom_minimum_size = Vector2(0, 32)
	var sb := _W.sb(
		Color("#3A2518") if _show_formation_diagram else Color("#1A0F0A"),
		Color("#C9A25A") if _show_formation_diagram else Color("#8A6D3B"),
		1,
		4,
		8,
		4
	)
	var hover := _W.sb_dup(sb, sb.bg_color.lightened(0.10), Color("#E6C882"))
	_W.apply_btn_styles(
		_diagram_toggle,
		sb,
		hover,
		sb,
		null,
		false,
		{"all": Color("#E8D9B5") if _show_formation_diagram else Color("#B8A583")},
		13,
		hover
	)


## Binds [PlayerSettings] to persist `fight_speed` and `fight_auto_pace` across fights and sessions (W2-08 / T1-02e).
func set_settings(ps: PlayerSettings) -> void:
	_settings = ps
	if _settings != null:
		var raw_sp: Variant = _settings.value("fight_speed")
		if raw_sp is float or raw_sp is int:
			var saved_sp: float = float(raw_sp)
			if saved_sp > 0.0:
				_set_speed(nearest_speed(saved_sp), false)
		var raw_ap: Variant = _settings.value("fight_auto_pace")
		if raw_ap is bool:
			set_auto_pace(bool(raw_ap), false)


## Snaps [param sp] onto the shared [constant SPEEDS] list (FP-07), so a legacy saved 1.5x / 3x lands on a real button.
static func nearest_speed(sp: float) -> float:
	var best: float = float(SPEEDS[1])
	var best_d: float = INF
	for raw_s in SPEEDS:
		var d: float = absf(float(raw_s) - sp)
		if d < best_d - 0.0001:
			best_d = d
			best = float(raw_s)
	return best


## Sets the fight playback speed multiplier, persisting to [PlayerSettings] when [param persist] is true.
func set_speed(sp: float, persist: bool = true) -> void:
	_set_speed(sp, persist)


## Returns the current fight playback speed multiplier.
func speed() -> float:
	return _speed


func _auto_pace_params() -> Dictionary:
	var ap_raw: Variant = _cfg.get("auto_pace", {})
	var ap: Dictionary = ap_raw as Dictionary if ap_raw is Dictionary else {}
	var cfg_quiet: float = maxf(1.0, float(ap.get("quiet_speed", 2.5)))
	return {
		"quiet_speed": maxf(cfg_quiet, _speed),
		"action_speed": clampf(float(ap.get("action_speed", 1.0)), 0.5, cfg_quiet),
		"lead_ms": maxf(0.0, float(ap.get("lead_ms", 350.0))),
		"trail_ms": maxf(0.0, float(ap.get("trail_ms", 650.0))),
		"ramp_ms": maxf(0.0, float(ap.get("ramp_ms", 400.0))),
	}


func _recommended_auto_pace_at(t_ms: float) -> float:
	if _pb == null:
		return 1.0
	var p: Dictionary = _auto_pace_params()
	return _pb.recommended_pace(
		t_ms,
		float(p["quiet_speed"]),
		float(p["action_speed"]),
		float(p["lead_ms"]),
		float(p["trail_ms"]),
		float(p["ramp_ms"])
	)


## Enables or disables Auto-Pace mode (`max(quiet_speed, _speed)` during quiet stretches, easing smoothly to
## `action_speed` on Tier 3-4 arts, crits, ward breaks, death refusal, and act transitions), persisting when requested.
func set_auto_pace(on: bool, persist: bool = true) -> void:
	_auto_pace = on
	if _auto_pace:
		_auto_pace_effective_speed = _recommended_auto_pace_at(_t) if _pb != null else 1.0
		_vfx_layer.set_speed(_auto_pace_effective_speed)
		_sfx_mixer.set_speed(_auto_pace_effective_speed)
	else:
		_auto_pace_effective_speed = _speed
		_vfx_layer.set_speed(_speed)
		_sfx_mixer.set_speed(_speed)
	if persist and _settings != null:
		var cur_ap: Variant = _settings.value("fight_auto_pace")
		if not (cur_ap is bool) or bool(cur_ap) != _auto_pace:
			_settings.set_value("fight_auto_pace", _auto_pace)
	_sync_auto_pace_ui()


## True when Auto-Pace dynamic speed mode is active.
func is_auto_pace() -> bool:
	return _auto_pace


## Returns the live effective playback speed multiplier (Auto-Pace speed when active, else fixed [method speed]).
func effective_playback_speed() -> float:
	if _auto_pace and _pb != null:
		return _auto_pace_effective_speed
	return _speed


## Returns the PlaybackStrip Auto-Pace toggle button.
func auto_pace_button() -> Button:
	return _auto_pace_btn


## Returns the timeline turning-point tick bar rendered beneath the scrub slider.
func scrub_turning_points_bar() -> Control:
	return _scrub_markers_bar


## Returns deterministic sorted timeline turning-point tick markers for the current fight
## (`qi_exhausted`, `ward_broken`, `fatigue_onset`, `combat_belt`, `first_missed_art`).
func turning_point_markers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _pb == null or _pb.end_ms <= 0:
		return out
	for ev in _act_transitions:
		var k: String = str(ev.get("kind", ""))
		var t_v: float = float(ev.get("t_ms", -1.0))
		var s_v: String = str(ev.get("side", "A"))
		if t_v < 0.0:
			continue
		match k:
			"qi_exhausted":
				out.append({
					"t_ms": t_v,
					"kind": k,
					"side": s_v,
					"label": _tr_or("ui.fight.marker_qi_dry", "Qi Exhausted ({side})", {"side": _who(s_v)}),
					"color": CB_WARD if _colourblind else Color("#5AA8F5"),
				})
			"ward_broken":
				out.append({
					"t_ms": t_v,
					"kind": k,
					"side": s_v,
					"label": _tr_or("ui.fight.marker_ward_break", "Ward Broken ({side})", {"side": _who(s_v)}),
					"color": Color("#E69F00") if _colourblind else Color("#F0C050"),
				})
			"fatigue_onset":
				out.append({
					"t_ms": t_v,
					"kind": k,
					"side": s_v,
					"label": _tr_or("ui.fight.marker_fatigue", "Fatigue Onset"),
					"color": CB_DEBUFF if _colourblind else Color("#E05248"),
				})
	for raw_r in _pb.rows:
		if raw_r is Dictionary and str((raw_r as Dictionary).get("kind", "")).to_lower() == "effect":
			var eff_aid: String = str((raw_r as Dictionary).get("art", ""))
			if eff_aid.begins_with("combat_belt:"):
				var b_side: String = str((raw_r as Dictionary).get("side", "A"))
				out.append({
					"t_ms": float((raw_r as Dictionary).get("t_ms", 0.0)),
					"kind": "combat_belt",
					"side": b_side,
					"label": _tr_or("ui.fight.marker_belt_pill", "Belt Pill ({pill})", {"pill": _combat_belt_pill_name(b_side, eff_aid)}),
					"color": Color("#009E73") if _colourblind else Color("#5EE37B"),
				})
	var missed_a: Array[Dictionary] = FightPlayback.collect_missed_casts(_fight, "A")
	if not missed_a.is_empty():
		var fm: Dictionary = missed_a[0]
		out.append({
			"t_ms": float(fm.get("first_t_ms", 0)),
			"kind": "first_missed_art",
			"side": "A",
			"label": _tr_or("ui.fight.marker_first_miss", "First Held Art ({art})", {"art": str(fm.get("art_name", ""))}),
			"color": Color("#CC79A7") if _colourblind else Color("#E0A040"),
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.get("t_ms", 0.0)) < float(b.get("t_ms", 0.0)))
	return out


func _refresh_scrub_turning_points() -> void:
	if _scrub_markers_bar == null or not is_instance_valid(_scrub_markers_bar):
		return
	var marks: Array[Dictionary] = turning_point_markers()
	if marks.is_empty():
		TooltipLayer.set_tip(_scrub_markers_bar, null)
	else:
		var lines: PackedStringArray = PackedStringArray()
		for m in marks:
			lines.append("%.1f s · %s" % [float(m.get("t_ms", 0.0)) / 1000.0, str(m.get("label", ""))])
		TooltipLayer.set_tip(
			_scrub_markers_bar,
			{
				"title": _tr_or("ui.fight.turning_points_tip_title", "Timeline Turning Points"),
				"summary": "\n".join(lines),
			}
		)
	_scrub_markers_bar.queue_redraw()


func _draw_scrub_turning_points() -> void:
	if _pb == null or _pb.end_ms <= 0:
		return
	var w: float = _scrub_markers_bar.size.x
	var h: float = _scrub_markers_bar.size.y
	if w <= 8.0 or h <= 2.0:
		return
	var end_f: float = maxf(1.0, float(_pb.end_ms))
	var pad_x: float = 6.0
	var span: float = maxf(1.0, w - pad_x * 2.0)
	_scrub_markers_bar.draw_rect(Rect2(pad_x, floorf(h * 0.5) - 0.5, span, 1.0), Color("#7A6136", 0.35), true)
	for m in turning_point_markers():
		var frac: float = clampf(float(m.get("t_ms", 0.0)) / end_f, 0.0, 1.0)
		var x: float = pad_x + frac * span
		var col: Color = m.get("color", Color("#E0A040")) as Color
		_scrub_markers_bar.draw_rect(Rect2(x - 1.5, 0.5, 3.0, maxf(4.0, h - 1.0)), col, true)


func _update_auto_pace_btn_text() -> void:
	if _auto_pace_btn == null or not is_instance_valid(_auto_pace_btn):
		return
	var base_lbl: String = _tr_or("ui.fight.auto_pace", "Auto-Pace")
	var next_txt: String = (
		("%s · %.1f×" % [base_lbl, _auto_pace_effective_speed])
		if (_auto_pace and _pb != null)
		else base_lbl
	)
	if _auto_pace_btn.text != next_txt:
		_auto_pace_btn.text = next_txt
		_auto_pace_btn.accessibility_name = next_txt


func _sync_auto_pace_ui() -> void:
	if _auto_pace_btn == null or not is_instance_valid(_auto_pace_btn):
		return
	_auto_pace_btn.set_pressed_no_signal(_auto_pace)
	_auto_pace_btn.custom_minimum_size = Vector2(maxf(168.0, _auto_pace_btn.custom_minimum_size.x), 32.0)
	_update_auto_pace_btn_text()
	TooltipLayer.set_tip(_auto_pace_btn, _tr("ui.fight.auto_pace_tip"))
	_W.style_active_tab(_auto_pace_btn, _auto_pace, true)


## Public seek helper (used by Post-Fight Autopsy Missed-Cast Jump rows and timeline tests).
func seek_to_ms(t_ms: float) -> void:
	_seek(t_ms)


## Returns a copy of the currently displayed Act-Transition Ribbon descriptor (empty when hidden).
func active_act_ribbon() -> Dictionary:
	return _act_ribbon_active.duplicate(true)


func _set_speed(sp: float, persist: bool = true) -> void:
	if persist and _auto_pace:
		set_auto_pace(false, true)
	_speed = sp
	if not _auto_pace:
		_auto_pace_effective_speed = sp
		_vfx_layer.set_speed(_speed)
		_sfx_mixer.set_speed(_speed)
	for i in mini(_speed_buttons.size(), SPEEDS.size()):
		var is_on: bool = is_equal_approx(_speed, SPEEDS[i])
		_speed_buttons[i].set_pressed_no_signal(is_on)
		_W.style_active_tab(_speed_buttons[i], is_on, true)
	if persist:
		if _settings != null:
			var cur_v: Variant = _settings.value("fight_speed")
			if not (cur_v is float or cur_v is int) or not is_equal_approx(float(cur_v), _speed):
				_settings.set_value("fight_speed", _speed)
		speed_changed.emit(_speed)


## The screen's keys are read before the focused button sees them, so Space on a focused Play button toggles once.
func _input(event: InputEvent) -> void:
	if not visible or (modal_open_check.is_valid() and bool(modal_open_check.call())):
		return
	if _prep_open:
		var vp_p: Viewport = get_viewport()
		if event is InputEventJoypadButton and event.pressed and not event.echo:
			var jbtn_p: JoyButton = (event as InputEventJoypadButton).button_index
			if jbtn_p == JOY_BUTTON_B:
				close_screen()
			if vp_p != null:
				vp_p.set_input_as_handled()
			return
		if event is InputEventKey and event.pressed and not event.echo:
			var kev_p: InputEventKey = event as InputEventKey
			var pk_p: Key = kev_p.physical_keycode if kev_p.physical_keycode != KEY_NONE else kev_p.keycode
			if pk_p == KEY_ESCAPE:
				close_screen()
				if vp_p != null:
					vp_p.set_input_as_handled()
				return
			if pk_p in [KEY_ENTER, KEY_KP_ENTER]:
				if not is_fight_prep_busy() and not _prep_pending_edits and (vp_p == null or not InputGuards.is_text_input_active(vp_p)):
					close_fight_prep()
					fight_prep_confirmed.emit()
				if vp_p != null:
					vp_p.set_input_as_handled()
				return
			if pk_p == KEY_SPACE:
				var fo_p: Control = vp_p.gui_get_focus_owner() if vp_p != null else null
				# FP-19: Space reaches a focused prep toggle (Phù Bảo latch, R8 choice, belt pill) so it switches by keyboard.
				if (
					fo_p is BaseButton
					and fo_p.name != "BeginFightBtn"
					and is_instance_valid(_prep_overlay)
					and _prep_overlay.is_ancestor_of(fo_p)
					and not (fo_p as BaseButton).disabled
				):
					return
				if (
					not is_fight_prep_busy()
					and not _prep_pending_edits
					and fo_p != null
					and fo_p.name == "BeginFightBtn"
					and (vp_p == null or not InputGuards.is_text_input_active(vp_p))
				):
					close_fight_prep()
					fight_prep_confirmed.emit()
				if vp_p != null:
					vp_p.set_input_as_handled()
				return
			if pk_p in [KEY_S, KEY_PERIOD, KEY_COMMA, KEY_1, KEY_2, KEY_3, KEY_4, KEY_L, KEY_M]:
				if vp_p != null:
					vp_p.set_input_as_handled()
				return
		return
	if event is InputEventJoypadButton and event.pressed and not event.echo:
		var jbtn: JoyButton = (event as InputEventJoypadButton).button_index
		if jbtn == JOY_BUTTON_RIGHT_STICK:
			toggle_inspect_mode()
			get_viewport().set_input_as_handled()
			return
		if jbtn == JOY_BUTTON_BACK:
			set_log_open(not _log_open)
			get_viewport().set_input_as_handled()
			return
		if jbtn == JOY_BUTTON_B:
			if _breakdown_open:
				close_hit_breakdown()
				get_viewport().set_input_as_handled()
				return
			if _log_open:
				set_log_open(false)
				get_viewport().set_input_as_handled()
				return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var kev: InputEventKey = event as InputEventKey
	var fk: Key = kev.physical_keycode if kev.physical_keycode != KEY_NONE else kev.keycode
	match fk:
		KEY_SPACE:
			if _log_open and ended():
				return
			var foc: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
			if foc is FightSlot and (foc as FightSlot).clickable:
				return
			# FP-34: Space pauses/resumes live combat; never accidentally restarts an ended fight (R replays).
			if ended():
				get_viewport().set_input_as_handled()
				return
			_toggle()
		KEY_R:
			if kev.ctrl_pressed or kev.alt_pressed or kev.meta_pressed or not ended() or _log_open:
				return
			_replay()
		KEY_ENTER, KEY_KP_ENTER:
			if kev.ctrl_pressed or kev.alt_pressed or kev.meta_pressed:
				return
			if _breakdown_open:
				close_hit_breakdown()
			elif is_verdict_pending():
				if _log_open:
					return
				_cancel_verdict_delay()
				_render_result_overlay()
			elif ended():
				if _log_open:
					return
				var foc_ent: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
				if foc_ent is BaseButton and foc_ent != _back and foc_ent.name != "ResultBackBtn":
					return
				close_screen()
			else:
				return
		KEY_PERIOD:
			if _log_open:
				return
			_step(1)
		KEY_COMMA:
			if _log_open:
				return
			_step(-1)
		KEY_1:
			if _log_open:
				return
			_set_speed(SPEEDS[0])
		KEY_2:
			if _log_open:
				return
			_set_speed(SPEEDS[1])
		KEY_3:
			if _log_open:
				return
			_set_speed(SPEEDS[2])
		KEY_4:
			if _log_open:
				return
			_set_speed(SPEEDS[3])
		KEY_A:
			if _log_open or _breakdown_open or kev.ctrl_pressed or kev.alt_pressed or kev.meta_pressed:
				return
			set_auto_pace(not _auto_pace)
		KEY_S:
			if _log_open:
				return
			_skip()
		KEY_L:
			if kev.shift_pressed:
				set_log_mode("full" if _log_mode == "summary" else "summary")
			else:
				set_log_open(not _log_open)
		KEY_M:
			set_log_mode("full" if _log_mode == "summary" else "summary")
		KEY_ESCAPE:
			if _breakdown_open:
				close_hit_breakdown()
			elif _log_open:
				set_log_open(false)
			elif is_verdict_pending():
				_cancel_verdict_delay()
				_render_result_overlay()
			elif ended() or bool(_fight.get("debug_showcase", false)):
				close_screen()
			else:
				settings_requested.emit()  # no exit mid-fight: Esc opens the settings-only menu (hud.md Esc rules)
		_:
			return
	get_viewport().set_input_as_handled()


func _toggle() -> void:
	if _pb == null:
		return
	_cancel_verdict_delay()
	var restarted: bool = false
	if ended():
		_t = 0.0
		restarted = true
	_playing = not _playing
	_render()
	if restarted:
		_reset_vfx_sfx_for_scrub(true)
		_snap_hp_lags()


## Replays a finished fight from t = 0 without affecting live pause/resume Space behavior (FP-34).
func _replay() -> void:
	if _pb == null:
		return
	_cancel_verdict_delay()
	_t = 0.0
	_playing = true
	_render()
	_reset_vfx_sfx_for_scrub(true)
	_snap_hp_lags()


func _skip() -> void:
	if _pb == null:
		return
	_cancel_verdict_delay()
	_t = float(_pb.end_ms)
	_playing = false
	_render()
	_reset_vfx_sfx_for_scrub(false)
	_snap_hp_lags()


func _seek(t_ms: float) -> void:
	if _pb == null:
		return
	_cancel_verdict_delay()
	var prev_t: float = _t
	_t = clampf(t_ms, 0.0, float(_pb.end_ms))
	_playing = false
	_render()
	_reset_vfx_sfx_for_scrub(false)
	if _t < prev_t or absf(_t - prev_t) > 1500.0:
		_snap_hp_lags()


## Moves to the next (or previous) event time.
func _step(dir: int) -> void:
	if _pb == null:
		return
	_cancel_verdict_delay()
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
	if dir < 0:
		_reset_vfx_sfx_for_scrub(false)
	else:
		_vfx_last_t = _t
		_vfx_last_row_idx = _row_index_at_or_before(_t)
		_sfx_mixer.stop_all()
		_snapshot_ward_prev_state()
	if dir < 0 or absf(_t - prev_t) > 1500.0:
		_snap_hp_lags()


# --- VFX / SFX Event Dispatch & Scrub-Safe Ward Sync -----------------------------------------------------------------


func _row_index_at_or_before(t_ms: float) -> int:
	if _pb == null:
		return -1
	var last_idx: int = -1
	for i in _pb.rows.size():
		var r: Dictionary = _pb.rows[i] as Dictionary
		if float(r.get("t_ms", 0.0)) <= t_ms:
			last_idx = i
		else:
			break
	return last_idx


func _reset_vfx_sfx_for_scrub(reset_to_start: bool) -> void:
	_vfx_last_t = _t
	_vfx_last_row_idx = -1 if reset_to_start else _row_index_at_or_before(_t)
	_state_callouts.clear()
	_ko_climax_played = false
	_duel_momentum = "opening"
	_vfx_layer.clear_transient()
	_sfx_mixer.stop_all()
	_snapshot_ward_prev_state()
	_sync_persistent_vfx()
	_float_overlay.queue_redraw()


func _bind_vfx_camera_and_signals() -> void:
	_vfx_layer.set_camera_targets([
		_place_backdrop,
		_domain_layer,
		_duel_margins,
		_ward_barrier_layer,
		_vfx_stage,
	])
	if not _vfx_layer.mid_stage_clash_triggered.is_connected(_on_mid_stage_clash):
		_vfx_layer.mid_stage_clash_triggered.connect(_on_mid_stage_clash)


func _on_mid_stage_clash(is_tier3: bool) -> void:
	if not is_tier3 or not _playing or _log_open or _sfx_mixer == null:
		return
	_sfx_mixer.play_cinema_cue("t3_clash")


func _update_duel_momentum(hp_ratio_a: float, hp_ratio_b: float, force_climax: bool = false) -> void:
	if not _playing or _log_open or ended():
		return
	var min_hp: float = minf(hp_ratio_a, hp_ratio_b)
	if force_climax or (min_hp > 0.0 and min_hp < 0.30):
		if _duel_momentum != "climax":
			_duel_momentum = "climax"
			if _sfx_mixer != null:
				_sfx_mixer.play_cinema_cue("climax_pulse")
	elif min_hp < 0.65 and _duel_momentum == "opening":
		_duel_momentum = "heated"


func _snapshot_ward_prev_state() -> void:
	for side in ["A", "B"]:
		var ws: Dictionary = _compute_ward_state(side)
		_ward_prev_active[side] = bool(ws.get("active", false))
		_ward_prev_ratio[side] = float(ws.get("ratio", 0.0))
		_ward_prev_count[side] = Array(ws.get("wards", [])).size()
		_ward_prev_outer_id[side] = str(ws.get("ward_id", ""))


func _sync_ward_mandalas() -> void:
	if _pb == null or _state.is_empty():
		for side in ["A", "B"]:
			_vfx_layer.sync_ward_stack(side, [])
			_update_ward_stack_badge(side, {"wards": [], "active": false})
		return
	for side in ["A", "B"]:
		var ws: Dictionary = _compute_ward_state(side)
		_vfx_layer.sync_ward_stack(side, Array(ws.get("wards", [])))
		_update_ward_stack_badge(side, ws)


func _update_ward_stack_badge(side: String, ws: Dictionary) -> void:
	if not _cols.has(side):
		return
	var col: Dictionary = _cols[side] as Dictionary
	var badge_v: Variant = col.get("ward_stack_badge", null)
	var badge_lbl_v: Variant = col.get("ward_stack_badge_lbl", null)
	if not (badge_v is Control) or not is_instance_valid(badge_v as Control):
		return
	var badge: Control = badge_v as Control
	var active_wards: Array = Array(ws.get("wards", []))
	var cnt: int = active_wards.size()
	badge.visible = cnt > 1
	if not badge.visible:
		return
	if badge_lbl_v is Label and is_instance_valid(badge_lbl_v as Label):
		(badge_lbl_v as Label).text = "×%d" % cnt
	var lines: Array[String] = []
	for i in range(active_wards.size() - 1, -1, -1):
		var raw_w: Variant = active_wards[i]
		if not (raw_w is Dictionary):
			continue
		var wd: Dictionary = raw_w as Dictionary
		var wid: String = str(wd.get("ward_id", "")).strip_edges()
		var pct: int = int(round(clampf(float(wd.get("ratio", 1.0)), 0.0, 1.0) * 100.0))
		var layer_tag: String = "Outer" if i == active_wards.size() - 1 else ("Inner" if i == 0 else "Layer %d" % (i + 1))
		var label_name: String = _pretty(wid) if wid != "" else _tr("ui.fight.ward")
		if bool(wd.get("is_talisman", false)):
			label_name += " [Talisman]"
		lines.append("%s: %s (%d%%)" % [layer_tag, label_name, pct])
	TooltipLayer.set_tip(badge, {
		"title": "%s ×%d" % [_tr("ui.fight.wards"), cnt],
		"fact": "Stacked Protective Wards (Outer Absorbs First)",
		"lines": lines,
	})


static func _classify_lingering_affliction(raw_key: String) -> String:
	var k: String = raw_key.strip_edges().to_lower()
	if (
		k.contains("burn") or k.contains("fire") or k == "hoa"
		or k.contains("scorch") or k.contains("ember") or k.contains("ignite") or k.contains("flame")
	):
		return "burn"
	if (
		k.contains("frost") or k.contains("cold") or k.contains("chill") or k.contains("ice")
		or k == "bang" or k.contains("freez") or k.contains("slow") or k == "water" or k == "thuy"
	):
		return "frost"
	if (
		k.contains("bound") or k.contains("bind") or k.contains("sunder") or k.contains("stagnat")
		or k.contains("root") or k.contains("lock") or k.contains("seal") or k.contains("off_guard")
		or k == "earth" or k == "tho" or k == "metal" or k == "kim"
	):
		return "bind"
	return "curse"


func _art_has_flipbook_override(side: String, art_id: String, row: Dictionary = {}) -> bool:
	var row_fb: Variant = row.get("flipbook_override", null)
	if row_fb is Dictionary and str((row_fb as Dictionary).get("path", "")).strip_edges() != "":
		return true
	var info: Dictionary = _fight.get("a" if side == "A" else "b", {}) as Dictionary
	for raw_a in Array(info.get("arts", [])):
		if raw_a is Dictionary and str((raw_a as Dictionary).get("id", "")) == art_id:
			var ad_fb: Variant = (raw_a as Dictionary).get("flipbook_override", null)
			if ad_fb is Dictionary and str((ad_fb as Dictionary).get("path", "")).strip_edges() != "":
				return true
			break
	return false


func _art_icon_for(side: String, art_id: String) -> Texture2D:
	if art_id == "":
		return null
	if _cols.has(side):
		var info: Dictionary = _fight.get("a" if side == "A" else "b", {}) as Dictionary
		var arts_arr: Array = Array(info.get("arts", []))
		var slots: Array = Array((_cols[side] as Dictionary).get("slots", []))
		for i in mini(arts_arr.size(), slots.size()):
			var a_dict: Variant = arts_arr[i]
			if a_dict is Dictionary and str((a_dict as Dictionary).get("id", "")) == art_id:
				if slots[i] is FightSlot and (slots[i] as FightSlot).icon != null:
					return (slots[i] as FightSlot).icon
				break
	var tex: Texture2D = _icon("arts/art_%s.png" % _file_id(art_id))
	if tex != null:
		return tex
	var vfx_arts: Variant = _vfx_recipes.get("arts", {})
	if vfx_arts is Dictionary and (vfx_arts as Dictionary).has(art_id):
		var ip: String = str(((vfx_arts as Dictionary)[art_id] as Dictionary).get("icon_path", "")).strip_edges()
		if ip != "":
			return _icon(ip)
	return null


func _find_active_stance_for_side(side: String) -> Dictionary:
	var all_st: Array[Dictionary] = _find_active_stances_for_side(side)
	return all_st[0] if not all_st.is_empty() else {"active": false}


## Finds 1 or 2 simultaneous active stances on [param side] (Sprint 3 E5 legal dual-stance coexistence).
func _find_active_stances_for_side(side: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _pb == null:
		return out
	var info: Dictionary = _fight.get("a" if side == "A" else "b", {})
	var vfx_arts: Variant = _vfx_recipes.get("arts", {})
	var arts_dict: Dictionary = vfx_arts as Dictionary if vfx_arts is Dictionary else {}
	var active_slots: Array[Dictionary] = []
	for raw_r in _pb.rows:
		if not (raw_r is Dictionary):
			continue
		var r: Dictionary = raw_r as Dictionary
		var tm: float = float(r.get("t_ms", 0.0))
		if tm > _t:
			break
		if str(r.get("kind", "")).to_lower() != "art" or str(r.get("side", "")) != side:
			continue
		var aid: String = str(r.get("art", ""))
		if aid == "":
			continue
		var vrec: Dictionary = arts_dict.get(aid, {}) as Dictionary if arts_dict.has(aid) else {}
		var is_stance: bool = (
			str(vrec.get("linger_kind", "")) == "stance"
			or str(vrec.get("cast_role", "")) == "self_stance"
			or FightHudTelegraphs.COMPOSED_STANCE_IDS.has(aid.to_lower())
		)
		if not is_stance:
			continue
		if _art_has_flipbook_override(side, aid, r):
			active_slots.clear()
			continue
		var dur_s: float = float(vrec.get("linger_duration_s", -1.0 if FightHudTelegraphs.COMPOSED_STANCE_IDS.has(aid.to_lower()) else 10.0))
		# Prune expired slots at timestamp tm
		var kept: Array[Dictionary] = []
		for sl in active_slots:
			var sl_dur: float = float(sl.get("dur_s", -1.0))
			if sl_dur < 0.0 or tm <= float(sl.get("t_ms", 0.0)) + sl_dur * 1000.0:
				kept.append(sl)
		active_slots = kept
		# Firing the same held/toggleable stance again toggles it off
		var same_idx: int = -1
		for idx in active_slots.size():
			if str(active_slots[idx].get("art_id", "")) == aid:
				same_idx = idx
				break
		if same_idx >= 0:
			if dur_s < 0.0:
				active_slots.remove_at(same_idx)
			else:
				active_slots[same_idx]["t_ms"] = tm
				active_slots[same_idx]["dur_s"] = dur_s
			continue
		var new_entry := {
			"art_id": aid,
			"t_ms": tm,
			"elem": str(vrec.get("element", "")),
			"dur_s": dur_s,
		}
		# Keep existing stances only if they can legally coexist with the new stance (max 2 simultaneous)
		var next_slots: Array[Dictionary] = []
		for sl in active_slots:
			if FightHudTelegraphs.stances_can_coexist(str(sl.get("art_id", "")), aid, info):
				next_slots.append(sl)
		if next_slots.size() >= 2:
			next_slots = [next_slots[next_slots.size() - 1]]
		next_slots.append(new_entry)
		active_slots = next_slots

	for sl in active_slots:
		var aid2: String = str(sl.get("art_id", ""))
		var dur_s2: float = float(sl.get("dur_s", -1.0))
		var t_ms2: float = float(sl.get("t_ms", 0.0))
		var is_held: bool = dur_s2 < 0.0
		var until_ms: float = -1.0
		var rem_s: float = -1.0
		if not is_held:
			until_ms = t_ms2 + dur_s2 * 1000.0
			if _t > until_ms:
				continue
			rem_s = maxf(0.0, (until_ms - _t) / 1000.0)
		var elem2: String = str(sl.get("elem", ""))
		var pal: Dictionary = _vfx_layer.resolved_art_palette(aid2, {"element": elem2})
		out.append({
			"active": true,
			"held": is_held,
			"art_id": aid2,
			"name": _art_name(side, aid2),
			"element": elem2,
			"t_ms": t_ms2,
			"until_ms": until_ms,
			"rem_s": rem_s,
			"composed": FightHudTelegraphs.COMPOSED_STANCE_IDS.has(aid2.to_lower()),
			"tint": pal.get("primary", Color.WHITE),
			"core": pal.get("highlight", Color.WHITE),
		})
	return out


func _find_active_hots_for_side(side: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _pb == null:
		return out
	var vfx_arts: Variant = _vfx_recipes.get("arts", {})
	if not (vfx_arts is Dictionary):
		return out
	var arts_dict: Dictionary = vfx_arts as Dictionary
	var latest: Dictionary = {}
	var order: Array[String] = []
	for raw_r in _pb.rows:
		if not (raw_r is Dictionary):
			continue
		var r: Dictionary = raw_r as Dictionary
		var tm: float = float(r.get("t_ms", 0.0))
		if tm > _t:
			break
		if str(r.get("kind", "")).to_lower() != "art" or str(r.get("side", "")) != side:
			continue
		var aid: String = str(r.get("art", ""))
		if aid == "" or not arts_dict.has(aid):
			continue
		var vrec: Dictionary = arts_dict[aid] as Dictionary
		if str(vrec.get("linger_kind", "")) != "hot":
			continue
		var dur_s: float = float(vrec.get("linger_duration_s", 5.0))
		var is_held: bool = dur_s < 0.0
		var elem: String = str(vrec.get("element", ""))
		if not latest.has(aid):
			order.append(aid)
		latest[aid] = {
			"art_id": aid,
			"element": elem,
			"held": is_held,
			"t_ms": tm,
			"until_ms": -1.0 if is_held else (tm + dur_s * 1000.0),
		}
	for aid in order:
		var rec: Dictionary = latest[aid] as Dictionary
		var is_held: bool = bool(rec.get("held", false))
		var until_ms: float = float(rec.get("until_ms", 0.0))
		if not is_held and _t > until_ms:
			continue
		var elem: String = str(rec.get("element", ""))
		var pal: Dictionary = _vfx_layer.resolved_art_palette(aid, {"element": elem})
		out.append({
			"art_id": aid,
			"name": _art_name(side, aid),
			"element": elem,
			"held": is_held,
			"t_ms": float(rec.get("t_ms", 0.0)),
			"until_ms": until_ms,
			"rem_s": -1.0 if is_held else maxf(0.0, (until_ms - _t) / 1000.0),
			"tint": pal.get("primary", Color("#5EE37B")),
			"core": pal.get("highlight", Color("#DDFCE5")),
		})
	return out


func _find_active_self_buffs_for_side(side: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _pb == null:
		return out
	var vfx_arts: Variant = _vfx_recipes.get("arts", {})
	if not (vfx_arts is Dictionary):
		return out
	var arts_dict: Dictionary = vfx_arts as Dictionary
	var side_cds: Dictionary = _pb.cooldowns.get(side, {}) as Dictionary
	var latest: Dictionary = {}
	var order: Array[String] = []
	for raw_r in _pb.rows:
		if not (raw_r is Dictionary):
			continue
		var r: Dictionary = raw_r as Dictionary
		var tm: float = float(r.get("t_ms", 0.0))
		if tm > _t:
			break
		if str(r.get("kind", "")).to_lower() != "art" or str(r.get("side", "")) != side:
			continue
		var aid: String = str(r.get("art", ""))
		if aid == "" or not arts_dict.has(aid):
			continue
		var vrec: Dictionary = arts_dict[aid] as Dictionary
		var is_buff: bool = (
			str(vrec.get("linger_kind", "")) == "buff"
			or str(vrec.get("cast_role", "")) == "self_buff"
		)
		if not is_buff:
			continue
		var is_held: bool = false
		var dur_ms: float = 8000.0
		if vrec.has("linger_duration_s"):
			var cfg_dur_s: float = float(vrec.get("linger_duration_s", 8.0))
			if cfg_dur_s < 0.0:
				is_held = true
				dur_ms = -1.0
			else:
				dur_ms = cfg_dur_s * 1000.0
		elif side_cds.has(aid):
			var cd_s: float = float(side_cds[aid])
			if cd_s > 0.0:
				dur_ms = clampf(cd_s * 1000.0, 6000.0, 9000.0)
		var elem: String = str(vrec.get("element", ""))
		if not latest.has(aid):
			order.append(aid)
		latest[aid] = {
			"art_id": aid,
			"element": elem,
			"held": is_held,
			"t_ms": tm,
			"until_ms": -1.0 if is_held else (tm + dur_ms),
		}
	for aid in order:
		var rec: Dictionary = latest[aid] as Dictionary
		var is_held: bool = bool(rec.get("held", false))
		var until_ms: float = float(rec.get("until_ms", 0.0))
		if not is_held and _t > until_ms:
			continue
		var elem: String = str(rec.get("element", ""))
		var pal: Dictionary = _vfx_layer.resolved_art_palette(aid, {"element": elem})
		out.append({
			"art_id": aid,
			"name": _art_name(side, aid),
			"element": elem,
			"held": is_held,
			"t_ms": float(rec.get("t_ms", 0.0)),
			"until_ms": until_ms,
			"rem_s": -1.0 if is_held else maxf(0.0, (until_ms - _t) / 1000.0),
			"tint": pal.get("primary", Color.WHITE),
			"core": pal.get("highlight", Color.WHITE),
		})
	return out


func _sync_persistent_vfx() -> void:
	if _pb == null or _state.is_empty() or _log_open or ended():
		var empty_fx := {
			"buff_strength": 0.0,
			"buff_element": "",
			"regen": 0.0,
			"regen_tint": Color("#5EE37B"),
			"burn": 0.0,
			"frost": 0.0,
			"bind": 0.0,
			"curse": 0.0,
			"stance_active": false,
			"silent": true,
		}
		for side in ["A", "B"]:
			_vfx_layer.sync_persistent_effects(side, empty_fx)
			_vfx_layer.sync_status_auras(side, [])
			_vfx_layer.sync_buff_aura_state(side, 0, "", Color.WHITE, Color.WHITE, false)
			_vfx_layer.sync_charge_anticipation(side, "", 0.0, Color.WHITE, 0)
		_vfx_layer.sync_battle_momentum(1.0, 1.0)
		_vfx_layer.sync_hp_ratios(1.0, 1.0)
		_vfx_layer.set_combat_live(false)
		return

	var sides_dict: Dictionary = _state.get("sides", {}) as Dictionary
	var hp_ratios: Dictionary = {"A": 1.0, "B": 1.0}
	for side in ["A", "B"]:
		var st_side: Dictionary = sides_dict.get(side, {}) as Dictionary
		var cur_hp: float = maxf(0.0, float(st_side.get("hp", 0.0)))
		var max_hp_s: float = maxf(1.0, float(_pb.max_hp.get(side, 1.0)))
		hp_ratios[side] = clampf(cur_hp / max_hp_s, 0.0, 1.0)
		var buff_n: float = 0.0
		var buff_el: String = ""
		var best_buff_n: float = 0.0
		var any_empowered: bool = false
		var stack_count_i: int = 0

		var buff_totals: Variant = st_side.get("buff_totals", {})
		if buff_totals is Dictionary:
			for raw_el in (buff_totals as Dictionary):
				var entry: Dictionary = (buff_totals as Dictionary)[raw_el] as Dictionary
				var until_v: float = float(entry.get("until", -1.0))
				var n_v: float = float(entry.get("n", 0.0))
				if n_v > 0.0 and (until_v < 0.0 or until_v > _t):
					buff_n += n_v
					stack_count_i += maxi(1, int(round(n_v)))
					if n_v > best_buff_n:
						best_buff_n = n_v
						buff_el = str(raw_el)

		var arts_state: Variant = st_side.get("arts", {})
		if arts_state is Dictionary:
			for raw_aid in (arts_state as Dictionary):
				var a_st: Dictionary = (arts_state as Dictionary)[raw_aid] as Dictionary
				if bool(a_st.get("empowered", false)):
					any_empowered = true
					buff_n += 1.5
					stack_count_i += 1
					if buff_el == "":
						buff_el = _element_of_art(str(raw_aid))

		var active_self_buffs: Array[Dictionary] = _find_active_self_buffs_for_side(side)
		for sb in active_self_buffs:
			buff_n += 1.25
			stack_count_i += 1
			var sb_el: String = str(sb.get("element", ""))
			if sb_el != "" and (buff_el == "" or best_buff_n < 1.25):
				buff_el = sb_el

		var burn_n: float = 0.0
		var frost_n: float = 0.0
		var bind_n: float = 0.0
		var curse_n: float = 0.0

		var debuff_totals: Variant = st_side.get("debuff_totals", {})
		if debuff_totals is Dictionary:
			for raw_del in (debuff_totals as Dictionary):
				var dentry: Dictionary = (debuff_totals as Dictionary)[raw_del] as Dictionary
				var d_until: float = float(dentry.get("until", -1.0))
				var d_n: float = float(dentry.get("n", 0.0))
				if d_n > 0.0 and (d_until < 0.0 or d_until > _t):
					match _classify_lingering_affliction(str(raw_del)):
						"burn":
							burn_n += d_n
						"frost":
							frost_n += d_n
						"bind":
							bind_n += d_n
						_:
							curse_n += d_n

		var statuses: Variant = st_side.get("statuses", {})
		if statuses is Dictionary:
			for raw_sid in (statuses as Dictionary):
				var srec: Dictionary = (statuses as Dictionary)[raw_sid] as Dictionary
				var s_until: float = float(srec.get("until", -1.0))
				var s_n: float = maxf(1.0, float(srec.get("stacks", 1.0)))
				if s_until < 0.0 or s_until > _t:
					match _classify_lingering_affliction(str(raw_sid)):
						"burn":
							burn_n += s_n
						"frost":
							frost_n += s_n
						"bind":
							bind_n += s_n
						_:
							curse_n += s_n

		var stance_info: Dictionary = _find_active_stance_for_side(side)
		var active_hots: Array[Dictionary] = _find_active_hots_for_side(side)
		var regen_str: float = 0.0 if active_hots.is_empty() else clampf(0.55 + float(active_hots.size()) * 0.20, 0.55, 1.0)
		var regen_tint: Color = (
			active_hots[active_hots.size() - 1].get("tint", Color("#5EE37B")) as Color
			if not active_hots.is_empty()
			else Color("#5EE37B")
		)
		var buff_str: float = 0.0
		if buff_n > 0.0:
			var min_buff_str: float = 0.65 if not active_self_buffs.is_empty() else 0.45
			buff_str = clampf(0.42 + buff_n * 0.22, min_buff_str, 1.0)
		var payload := {
			"buff_strength": buff_str,
			"buff_element": buff_el,
			"regen": regen_str,
			"regen_tint": regen_tint,
			"burn": 0.0 if burn_n <= 0.0 else clampf(0.44 + burn_n * 0.22, 0.46, 1.0),
			"frost": 0.0 if frost_n <= 0.0 else clampf(0.44 + frost_n * 0.22, 0.46, 1.0),
			"bind": 0.0 if bind_n <= 0.0 else clampf(0.44 + bind_n * 0.22, 0.46, 1.0),
			"curse": 0.0 if curse_n <= 0.0 else clampf(0.44 + curse_n * 0.22, 0.46, 1.0),
			"stance_active": bool(stance_info.get("active", false)),
			"stance_element": str(stance_info.get("element", "")),
			"stance_tint": stance_info.get("tint", Color.WHITE),
			"stance_core": stance_info.get("core", Color.WHITE),
		}
		_vfx_layer.sync_persistent_effects(side, payload)
		if bool(st_side.get("down", false)):
			_vfx_layer.sync_status_auras(side, [])
		else:
			var aura_keys: Array[String] = _derive_status_aura_keys(side, st_side, any_empowered, stack_count_i, active_hots)
			_vfx_layer.sync_status_auras(side, aura_keys)
		var eff_buff_el: String = buff_el if buff_el != "" else (str(stance_info.get("element", "")) if bool(stance_info.get("active", false)) else "light")
		var buff_tint_c: Color = _vfx_layer.palette_color_for(eff_buff_el)
		var buff_core_c: Color = buff_tint_c.lerp(Color("#F4E8CF"), 0.68)
		_vfx_layer.sync_buff_aura_state(side, stack_count_i, eff_buff_el, buff_tint_c, buff_core_c, any_empowered)
	_vfx_layer.sync_battle_momentum(float(hp_ratios["A"]), float(hp_ratios["B"]))
	_vfx_layer.sync_hp_ratios(float(hp_ratios["A"]), float(hp_ratios["B"]))
	_update_duel_momentum(float(hp_ratios["A"]), float(hp_ratios["B"]))
	_vfx_layer.set_combat_live(_playing and not ended() and not _log_open)
	_sync_charge_anticipation()


func _derive_status_aura_keys(
	side: String,
	st_side: Dictionary,
	any_empowered: bool,
	stack_count_i: int,
	active_hots: Array[Dictionary]
) -> Array[String]:
	var out: Array[String] = []
	var seen: Dictionary = {}
	var add_key := func(raw: String) -> void:
		var canon: String = FightVfxLayer._normalize_status_aura_key(raw)
		if canon != "" and not seen.has(canon) and out.size() < FightVfxLayer.MAX_STATUS_AURAS:
			seen[canon] = true
			out.append(canon)

	# 1. Explicit statuses on the side (burn, bleed, frost, poison, shadow_curse, sealed_bound, etc.).
	var statuses: Variant = st_side.get("statuses", {})
	if statuses is Dictionary:
		var s_keys: Array = (statuses as Dictionary).keys()
		s_keys.sort()
		for raw_sid in s_keys:
			var srec: Dictionary = (statuses as Dictionary)[raw_sid] as Dictionary
			var s_until: float = float(srec.get("until", -1.0))
			if s_until < 0.0 or s_until > _t:
				add_key.call(str(raw_sid))

	# 2. Active elemental debuff_totals.
	var debuff_totals: Variant = st_side.get("debuff_totals", {})
	if debuff_totals is Dictionary:
		var d_keys: Array = (debuff_totals as Dictionary).keys()
		d_keys.sort()
		for raw_del in d_keys:
			var dentry: Dictionary = (debuff_totals as Dictionary)[raw_del] as Dictionary
			var d_until: float = float(dentry.get("until", -1.0))
			if float(dentry.get("n", 0.0)) > 0.0 and (d_until < 0.0 or d_until > _t):
				add_key.call(str(raw_del))

	# 3. Empowered arts, active bank, or high buff stacks (>= 2).
	var has_bank: bool = false
	var bank_v: Variant = st_side.get("bank", {})
	if bank_v is Dictionary:
		for bk in (bank_v as Dictionary):
			if float((bank_v as Dictionary)[bk]) > 0.0:
				has_bank = true
				break
	if any_empowered or has_bank or stack_count_i >= 2:
		add_key.call("empowered")

	# 4. Active HoTs or recent heal_events on this side.
	var has_recent_heal: bool = not active_hots.is_empty()
	if not has_recent_heal:
		for raw_he in Array(_state.get("heal_events", [])):
			if raw_he is Dictionary and str((raw_he as Dictionary).get("side", "")) == side and float((raw_he as Dictionary).get("amount", 0.0)) >= 1.0:
				has_recent_heal = true
				break
	if has_recent_heal:
		add_key.call("regen_vitality")
	return out


func _sync_charge_anticipation() -> void:
	if _pb == null or _state.is_empty() or _log_open or ended() or not _playing:
		for s in ["A", "B"]:
			_vfx_layer.sync_charge_anticipation(s, "", 0.0, Color.WHITE, 0)
		return
	for side in ["A", "B"]:
		var info: Dictionary = _fight.get("a" if side == "A" else "b", {}) as Dictionary
		var best_aid: String = ""
		var best_ch: float = 0.0
		var best_tier: int = -1
		var best_elem: String = "light"
		for raw_a in Array(info.get("arts", [])):
			if not (raw_a is Dictionary):
				continue
			var ad: Dictionary = raw_a as Dictionary
			var aid: String = str(ad.get("id", "")).strip_edges()
			if aid == "":
				continue
			var fire_times: Array = _pb.fires.get(side, {}).get(aid, [])
			var has_future_fire: bool = false
			for tm_v in fire_times:
				if float(tm_v) > _t:
					has_future_fire = true
					break
			if not has_future_fire:
				continue
			var ch: float = _pb.charge(side, aid, _t)
			if ch < 0.75:
				continue
			var rec: Dictionary = _vfx_layer.recipe_for(aid)
			var a_tier: int = int(rec.get("tier", 0))
			if ch > best_ch + 0.02 or (absf(ch - best_ch) <= 0.02 and a_tier > best_tier):
				best_aid = aid
				best_ch = ch
				best_tier = a_tier
				best_elem = str(rec.get("element", ad.get("element", ad.get("dtype", "light"))))
		if best_aid != "":
			var pal_d: Dictionary = _vfx_layer.resolved_art_palette(best_aid, {"element": best_elem})
			var ca_tint: Color = pal_d.get("primary", _vfx_layer.palette_color_for(best_elem)) as Color
			_vfx_layer.sync_charge_anticipation(side, best_aid, best_ch, ca_tint, maxi(0, best_tier))
		else:
			_vfx_layer.sync_charge_anticipation(side, "", 0.0, Color.WHITE, 0)


## Plays the live KO climax (loser shatter, winner flare, KO sting and callout); false when there is no loser to show.
func _trigger_live_ko_climax() -> bool:
	_ko_climax_played = true
	var winner_s: String = str(_fight.get("winner", "")).strip_edges().to_upper()
	var loser_s: String = ""
	if winner_s == "A":
		loser_s = "B"
	elif winner_s == "B":
		loser_s = "A"
	else:
		var sides_d: Dictionary = _state.get("sides", {}) as Dictionary
		if bool((sides_d.get("A", {}) as Dictionary).get("down", false)):
			loser_s = "A"
			winner_s = "B"
		elif bool((sides_d.get("B", {}) as Dictionary).get("down", false)):
			loser_s = "B"
			winner_s = "A"
	if loser_s == "":
		return false
	_vfx_layer.play_ko_climax(loser_s, winner_s)
	if _sfx_mixer != null:
		_sfx_mixer.play_cinema_cue("ko_finisher")
	emit_state_callout(loser_s, "KO!", Color("#FF5C3E"), true)
	return true


func _active_ward_id(side: String) -> String:
	var info: Dictionary = _fight.get("a" if side == "A" else "b", {}) as Dictionary
	var wards: Array = Array(info.get("wards", []))
	var fallback_id: String = ""
	for raw_w in wards:
		if not (raw_w is Dictionary):
			continue
		var wd: Dictionary = raw_w as Dictionary
		var wid: String = str(wd.get("id", ""))
		if wid == "":
			continue
		if fallback_id == "":
			fallback_id = wid
		if float(wd.get("shield", 0.0)) > 0.0 or str(wd.get("model", "")).to_lower() == "shield":
			return wid
	return fallback_id


func _compute_ward_state(side: String) -> Dictionary:
	if _pb == null or _state.is_empty() or _fight.is_empty():
		return {"ward_id": "", "ratio": 0.0, "active": false, "ward_max": 0.0, "ward_cur": 0.0, "wards": []}
	var info: Dictionary = _fight.get("a" if side == "A" else "b", {}) as Dictionary
	var end_s: Dictionary = Dictionary(_fight.get("a_end" if side == "A" else "b_end", {}))
	var qi_base: float = float(end_s.get("linh_luc_base", end_s.get("qi_base", 0.0)))
	if qi_base <= 0.0:
		qi_base = float(_pb.max_qi.get(side, 0.0))
	var st: Dictionary = _state.get("sides", {}).get(side, {}) as Dictionary
	var fallback_ward_id: String = _active_ward_id(side)
	var tracker: Dictionary = FightHudTelegraphs.new_ward_layer_tracker(info, qi_base, fallback_ward_id)
	var log_rows: Array = Array(_state.get("log", []))
	var defend_ts: Dictionary = {}
	for raw_d in log_rows:
		if (
			raw_d is Dictionary
			and str((raw_d as Dictionary).get("kind", "")).to_lower() == "defend"
			and str((raw_d as Dictionary).get("side", "")).to_upper() == side
		):
			defend_ts[int(round(float((raw_d as Dictionary).get("t_ms", 0.0))))] = true

	# Replay deterministic combat log up to current scrub timestamp via shared layer-aware shield tracker.
	for raw_r in log_rows:
		if raw_r is Dictionary:
			FightHudTelegraphs.ward_tracker_apply_row(tracker, raw_r as Dictionary, side, defend_ts)

	FightHudTelegraphs.ward_tracker_expire(tracker, _t)
	var stack: Array = tracker.get("stack", [])
	var total_ward_max: float = float(tracker.get("total_ward_max", 0.0))
	var ward_broken_all: bool = bool(tracker.get("ward_broken_all", false))
	var last_ward_id: String = str(tracker.get("last_ward_id", fallback_ward_id))
	if bool(st.get("down", false)):
		return {
			"ward_id": last_ward_id,
			"ratio": 0.0,
			"active": false,
			"ward_max": total_ward_max,
			"ward_cur": 0.0,
			"wards": [],
		}

	var max_q: float = float(_pb.max_qi.get(side, 1.0))
	var cur_q: float = float(st.get("qi", max_q))
	var q_ratio: float = clampf(cur_q / max_q, 0.0, 1.0) if max_q > 1.0 else 1.0

	var active_wards: Array[Dictionary] = []
	var ward_cur: float = 0.0
	var active_sh_max: float = 0.0
	for layer in stack:
		if not bool(layer.get("active", false)):
			continue
		var l_max: float = float(layer.get("max", 0.0))
		var l_cur: float = float(layer.get("cur", 0.0))
		var l_ratio: float = 0.0
		if l_max > 0.0:
			l_ratio = clampf(l_cur / l_max, 0.0, 1.0)
			ward_cur += l_cur
			active_sh_max += l_max
		else:
			l_ratio = q_ratio
		if l_ratio <= 0.0:
			continue
		active_wards.append({
			"ward_id": str(layer.get("ward_id", "")),
			"ratio": l_ratio,
			"active": true,
			"cur": l_cur,
			"max": l_max,
			"is_shield": l_max > 0.0,
			"is_talisman": bool(layer.get("is_talisman", false)),
			"model": str(layer.get("model", "")),
		})

	if active_wards.is_empty() or ward_broken_all:
		return {
			"ward_id": last_ward_id,
			"ratio": 0.0,
			"active": false,
			"ward_max": total_ward_max,
			"ward_cur": 0.0,
			"wards": [],
		}

	var outer_w: Dictionary = active_wards[active_wards.size() - 1]
	var out_ward_id: String = str(outer_w.get("ward_id", last_ward_id))
	var agg_ratio: float = (
		clampf(ward_cur / total_ward_max, 0.0, 1.0)
		if total_ward_max > 0.0
		else float(outer_w.get("ratio", q_ratio))
	)
	return {
		"ward_id": out_ward_id,
		"ratio": agg_ratio,
		"active": true,
		"ward_max": total_ward_max,
		"ward_cur": ward_cur,
		"wards": active_wards,
	}


func _is_tribulation_fight() -> bool:
	var wave: int = int(_fight.get("tribulation_wave", _fight.get("wave", 0)))
	return bool(_fight.get("is_tribulation", false)) or wave > 0


func _is_tribulation_strike_row(r: Dictionary) -> bool:
	var kind: String = str(r.get("kind", "")).to_lower()
	if kind in ["tribulation", "tribulation_strike"]:
		return true
	if str(r.get("hit_kind", "")).to_lower() == "tribulation":
		return true
	var raw_aid: String = str(r.get("art", ""))
	var aid: String = raw_aid.to_lower()
	var arts_tbl: Variant = _vfx_recipes.get("arts", {})
	var is_known_art: bool = raw_aid != "" and arts_tbl is Dictionary and (arts_tbl as Dictionary).has(raw_aid)
	if aid.contains("tribulation") and not is_known_art:
		return true
	if _is_tribulation_fight() and str(r.get("side", "")) == "B" and not is_known_art:
		return true
	return false


func _tribulation_boss_id_for_side(side: String) -> String:
	if _cols.has(side):
		var col_d: Dictionary = _cols[side] as Dictionary
		var p_info_v: Variant = col_d.get("portrait_info", {})
		if p_info_v is Dictionary:
			var col_bid: String = str((p_info_v as Dictionary).get("tribulation", "")).strip_edges()
			if col_bid != "":
				return col_bid
	var side_key: String = "a" if side == "A" else "b"
	var info_v: Variant = _fight.get(side_key, {})
	if info_v is Dictionary:
		var info_d: Dictionary = info_v as Dictionary
		var port_v: Variant = info_d.get("portrait", {})
		if port_v is Dictionary:
			var p_bid: String = str((port_v as Dictionary).get("tribulation", "")).strip_edges()
			if p_bid != "":
				return p_bid
		var direct_bid: String = str(info_d.get("tribulation", info_d.get("boss_id", ""))).strip_edges()
		if direct_bid != "":
			return direct_bid
	if side == "B":
		var f_bid: String = str(_fight.get("boss_id", "")).strip_edges()
		if f_bid != "":
			return f_bid
	return ""


func _sync_tribulation_boss_themes() -> void:
	if _vfx_layer == null:
		return
	for side in ["A", "B"]:
		var bid: String = _tribulation_boss_id_for_side(side)
		var ph: int = int((_cols[side] as Dictionary).get("portrait_phase", 1)) if _cols.has(side) else 1
		_vfx_layer.set_tribulation_boss_theme(side, bid, ph)


func _tribulation_meta(r: Dictionary) -> Dictionary:
	var wave: int = int(_fight.get("tribulation_wave", _fight.get("wave", 1)))
	var info_b: Dictionary = _fight.get("b", {}) as Dictionary
	var boss_id: String = _tribulation_boss_id_for_side("B")
	if boss_id == "":
		boss_id = _tribulation_boss_id_for_side("A")
	var art_id: String = str(r.get("art", ""))
	var art_name: String = (
		FightLog.humanize_id(art_id)
		if art_id != ""
		else _tr("ui.map.heavenly_tribulation_2")
	)
	var out: Dictionary = {
		"art_name": art_name,
		"caster_name": str(info_b.get("name", _tr("ui.map.heavenly_tribulation_2"))),
		"element": "thunder",
		"wave": maxi(1, wave),
	}
	if boss_id != "":
		out["boss_id"] = boss_id
	return out


func _build_art_vfx_meta(caster_side: String, art_id: String, row: Dictionary = {}) -> Dictionary:
	var info: Dictionary = _fight.get("a" if caster_side == "A" else "b", {}) as Dictionary
	var arts: Array = Array(info.get("arts", []))
	var art_name: String = ""
	var element: String = "phys"
	var slot_idx: int = -1
	var fb_override: Dictionary = {}
	for i in arts.size():
		if arts[i] is Dictionary and str((arts[i] as Dictionary).get("id", "")) == art_id:
			var ad: Dictionary = arts[i] as Dictionary
			art_name = str(ad.get("name", ""))
			element = str(ad.get("element", ad.get("dtype", "phys")))
			if element == "":
				element = str(ad.get("dtype", "phys"))
			var raw_fb: Variant = ad.get("flipbook_override", null)
			if raw_fb is Dictionary and not (raw_fb as Dictionary).is_empty():
				fb_override = (raw_fb as Dictionary).duplicate(true)
			slot_idx = i
			break
	var row_fb: Variant = row.get("flipbook_override", null)
	if row_fb is Dictionary and not (row_fb as Dictionary).is_empty():
		fb_override = (row_fb as Dictionary).duplicate(true)
	if art_name == "":
		art_name = FightLog.humanize_id(art_id) if art_id != "" else "Basic Attack"
	if element == "":
		element = "phys"
	var meta: Dictionary = {
		"art_name": art_name,
		"caster_name": str(info.get("name", "")),
		"element": element,
	}
	var row_vals: Array = Array(row.get("values", []))
	if (
		bool(row.get("is_crit", false))
		or bool(row.get("crit", false))
		or (row_vals.size() >= 7 and float(row_vals[6]) >= 0.5)
	):
		meta["is_crit"] = true
	if not fb_override.is_empty():
		meta["flipbook_override"] = fb_override
	var art_icon: Texture2D = null
	if slot_idx >= 0 and _cols.has(caster_side):
		var slots: Array = Array(_cols[caster_side].get("slots", []))
		if slot_idx < slots.size() and slots[slot_idx] is Control:
			var slot_ctl: Control = slots[slot_idx] as Control
			if slot_ctl is FightSlot and (slot_ctl as FightSlot).icon != null:
				art_icon = (slot_ctl as FightSlot).icon
			if is_instance_valid(slot_ctl) and slot_ctl.is_inside_tree():
				var srect: Rect2 = slot_ctl.get_global_rect()
				if srect.size.x > 0.0 and srect.size.y > 0.0:
					meta["slot_global_center"] = srect.get_center()
	if art_icon == null and art_id != "":
		art_icon = _icon("arts/art_%s.png" % _file_id(art_id))
	if art_icon != null:
		meta["art_icon"] = art_icon
	return meta


func _collect_fight_vfx_asset_ids(fight: Dictionary) -> Array:
	var seen: Dictionary = {}
	var out: Array = []
	var add_id := func(raw_id: String) -> void:
		var cid: String = raw_id.strip_edges()
		if cid != "" and not seen.has(cid):
			seen[cid] = true
			out.append(cid)

	for side_k in ["a", "b"]:
		var info_v: Variant = fight.get(side_k, {})
		if not (info_v is Dictionary):
			continue
		var info: Dictionary = info_v as Dictionary
		for raw_a in Array(info.get("arts", [])):
			if raw_a is Dictionary:
				add_id.call(str((raw_a as Dictionary).get("id", "")))
		for raw_t in Array(info.get("slotted_combat", [])):
			if raw_t is Dictionary:
				var td: Dictionary = raw_t as Dictionary
				var tid: String = str(td.get("template_id", td.get("id", ""))).strip_edges()
				if tid != "":
					add_id.call(tid if tid.begins_with("tal:") else ("tal:" + tid + ":t1"))
		for raw_it in Array(info.get("items", [])):
			if raw_it is Dictionary:
				var itd: Dictionary = raw_it as Dictionary
				var it_id: String = str(itd.get("template_id", itd.get("id", ""))).strip_edges()
				if it_id.begins_with("tal:"):
					add_id.call(it_id)
		var pb_d: Dictionary = _side_phu_bao(info)
		if not pb_d.is_empty():
			add_id.call("pb_start")
			add_id.call("pb_interrupt")
			add_id.call("phu_bao")
			var sealed: String = str(pb_d.get("sealed_art_id", "")).strip_edges()
			if sealed != "":
				add_id.call(sealed)
			var pb_el: String = str(pb_d.get("element", "")).strip_edges().to_lower()
			if pb_el != "":
				add_id.call("phu_bao_" + pb_el)

	var rows_arr: Array = _pb.rows if _pb != null else Array(fight.get("rows", []))
	for raw_r in rows_arr:
		if not (raw_r is Dictionary):
			continue
		var r: Dictionary = raw_r as Dictionary
		var rk: String = str(r.get("kind", "")).strip_edges().to_lower()
		var r_art: String = str(r.get("art", "")).strip_edges()
		if r_art != "":
			add_id.call(r_art)
		if rk == "pb_start":
			add_id.call("pb_start")
		elif rk == "pb_interrupt":
			add_id.call("pb_interrupt")
		if str(r.get("hit_kind", "")).strip_edges().to_lower() == "phu_bao":
			add_id.call("phu_bao")
			var rs_id: String = str(r.get("sealed_art_id", "")).strip_edges()
			if rs_id != "":
				add_id.call(rs_id)
			var r_el: String = str(r.get("element", "")).strip_edges().to_lower()
			if r_el != "":
				add_id.call("phu_bao_" + r_el)
	for side_tb in ["A", "B"]:
		var tb_id: String = _tribulation_boss_id_for_side(side_tb)
		if tb_id != "":
			add_id.call("trib_boss:" + tb_id)
	if _is_tribulation_fight():
		add_id.call("tribulation_strike")
	return out


func _build_phu_bao_vfx_meta(caster_side: String, art_id: String, row: Dictionary) -> Dictionary:
	var info: Dictionary = _fight.get("a" if caster_side == "A" else "b", {}) as Dictionary
	var side_pb: Dictionary = _side_phu_bao(info)
	var sealed_id: String = str(row.get("sealed_art_id", side_pb.get("sealed_art_id", ""))).strip_edges()
	var elem: String = str(row.get("element", side_pb.get("element", ""))).strip_edges().to_lower()
	if elem == "" and sealed_id != "":
		elem = _element_of_art(sealed_id)
	var pb_tier: int = int(row.get("tier", side_pb.get("tier", side_pb.get("pb_tier", 2))))
	var pb_name: String = str(row.get("art_name", side_pb.get("sealed_art_name", side_pb.get("name", "")))).strip_edges()
	if pb_name == "":
		pb_name = FightLog.humanize_id(sealed_id) if sealed_id != "" else (FightLog.humanize_id(art_id) if art_id != "" else "Phù Bảo")
	var meta: Dictionary = {
		"hit_kind": "phu_bao",
		"sealed_art_id": sealed_id,
		"element": elem if elem != "" else "phys",
		"tier": pb_tier,
		"art_name": pb_name,
		"caster_name": str(info.get("name", "")),
	}
	var pb_slot: FightSlot = phu_bao_slot(caster_side)
	if is_instance_valid(pb_slot) and pb_slot.is_inside_tree():
		var srect: Rect2 = pb_slot.get_global_rect()
		if srect.size.x > 0.0 and srect.size.y > 0.0:
			meta["slot_global_center"] = srect.get_center()
		if pb_slot.icon != null:
			meta["art_icon"] = pb_slot.icon
	return meta


func _element_of_art(art_id: String) -> String:
	var clean_id: String = art_id.strip_edges()
	if clean_id != "":
		var arts_tbl: Variant = _vfx_recipes.get("arts", {})
		if arts_tbl is Dictionary and (arts_tbl as Dictionary).has(clean_id):
			var rec: Variant = (arts_tbl as Dictionary)[clean_id]
			if rec is Dictionary:
				var rel: String = str((rec as Dictionary).get("element", "")).strip_edges().to_lower()
				if rel != "":
					return rel
		for side_k in ["a", "b"]:
			var info: Dictionary = _fight.get(side_k, {}) as Dictionary
			for raw_a in Array(info.get("arts", [])):
				if raw_a is Dictionary and str((raw_a as Dictionary).get("id", "")) == clean_id:
					var el: String = str((raw_a as Dictionary).get("element", (raw_a as Dictionary).get("dtype", ""))).strip_edges().to_lower()
					if el != "":
						return el
		var low: String = clean_id.to_lower()
		if low in ["metal", "wood", "water", "fire", "earth", "ice", "cold", "lightning", "thunder", "wind", "light", "dark", "chaos", "soul", "phys", "blood", "heal"]:
			return low
	return "metal"


func _companion_vfx_info(caster_side: String, comp_id: String) -> Dictionary:
	var info: Dictionary = _fight.get("a" if caster_side == "A" else "b", {}) as Dictionary
	var comps: Array = Array(info.get("companions", []))
	var is_swarm: bool = (
		comp_id.to_lower().contains("swarm")
		or comp_id.to_lower().contains("insect")
		or comp_id.to_lower().contains("colony")
	)
	var cname: String = FightLog.humanize_id(comp_id) if comp_id != "" else "Companion"
	var elem: String = "phys"
	var family: String = ""
	var species: String = ""
	var ckind: String = ""
	var tags: Array = []
	for raw_c in comps:
		if not (raw_c is Dictionary):
			continue
		var cd: Dictionary = raw_c as Dictionary
		var cid: String = str(cd.get("id", cd.get("comp_id", "")))
		if cid == comp_id:
			ckind = str(cd.get("kind", cd.get("type", cd.get("category", "")))).to_lower()
			if ckind.contains("swarm") or ckind.contains("insect") or ckind.contains("colony"):
				is_swarm = true
			cname = str(cd.get("name", cname))
			elem = str(cd.get("element", cd.get("dtype", elem)))
			family = str(cd.get("family", ""))
			species = str(cd.get("species", ""))
			tags = Array(cd.get("tags", []))
			break
	var arch: String = "insect_swarm_cloud" if is_swarm else "spirit_beast_swoop"
	return {
		"archetype": arch,
		"is_swarm": is_swarm,
		"name": cname,
		"family": family,
		"species": species,
		"kind": ckind,
		"tags": tags,
		"element": elem if elem != "" else ("wood" if is_swarm else "phys"),
		"meta": {
			"art_name": cname,
			"caster_name": str(info.get("name", "")),
			"element": elem if elem != "" else ("wood" if is_swarm else "phys"),
			"archetype": arch,
			"tier_override": 1,
			"tier": 1,
		},
	}


func _dispatch_forward_vfx_sfx(prev_t: float, cur_t: float) -> void:
	if _pb == null or cur_t <= prev_t:
		return
	var dispatched_arts: Dictionary = {}
	var dispatched_tribs: Dictionary = {}
	var cur_wards: Dictionary = {
		"A": _compute_ward_state("A"),
		"B": _compute_ward_state("B"),
	}
	var start_idx: int = maxi(0, _vfx_last_row_idx + 1)
	for i in range(start_idx, _pb.rows.size()):
		var raw_r: Variant = _pb.rows[i]
		if not (raw_r is Dictionary):
			continue
		var r: Dictionary = raw_r as Dictionary
		var tm: float = float(r.get("t_ms", 0.0))
		if tm > cur_t:
			break
		_vfx_last_row_idx = i
		if tm < prev_t - 0.001 and not (prev_t <= 0.0 and tm <= 0.0):
			continue

		var kind: String = str(r.get("kind", "")).to_lower()
		var side: String = str(r.get("side", "A"))
		var other: String = str(r.get("other", ""))
		var target_side: String = other if other in ["A", "B"] else FightPlayback.foe_of(side)
		var art_id: String = str(r.get("art", ""))
		var tm_key: int = int(round(tm))

		match kind:
			"tribulation", "tribulation_strike":
				var t_tgt: String = other if other in ["A", "B"] else ("A" if side == "B" else target_side)
				var tm_direct: Dictionary = _tribulation_meta(r)
				_vfx_layer.play_tribulation_strike(t_tgt, tm_direct)
				_sfx_mixer.play_tribulation_strike(_tribulation_sfx_boss_id(str(tm_direct.get("boss_id", ""))))
				dispatched_tribs["%s|%d" % [t_tgt, tm_key]] = true
			"pb_start":
				var pb_meta_s: Dictionary = _build_phu_bao_vfx_meta(side, art_id, r)
				_vfx_layer.play_pb_start(side, art_id, pb_meta_s)
				_sfx_mixer.play_pb_start(art_id)
			"pb_interrupt":
				var pb_meta_i: Dictionary = _build_phu_bao_vfx_meta(side, art_id, r)
				_vfx_layer.play_pb_interrupt(side, art_id, pb_meta_i)
				_sfx_mixer.play_pb_interrupt(art_id)
			"talisman":
				var t_meta: Dictionary = _build_art_vfx_meta(side, art_id, r)
				if _art_absorbed_by_ward_at(_pb.rows, i, tm_key, side, art_id, target_side, cur_wards[target_side] as Dictionary):
					t_meta["absorbed_by_ward"] = true
				if _art_is_crit_at(_pb.rows, i, tm_key, side, art_id):
					t_meta["is_crit"] = true
				_vfx_layer.play_art(art_id, side, target_side, t_meta)
				_sfx_mixer.play_art(art_id, t_meta)
				dispatched_arts["%s|%s|%d" % [side, art_id, tm_key]] = true
			"art":
				if _is_tribulation_strike_row(r):
					var tm_art: Dictionary = _tribulation_meta(r)
					_vfx_layer.play_tribulation_strike(target_side, tm_art)
					_sfx_mixer.play_tribulation_strike(_tribulation_sfx_boss_id(str(tm_art.get("boss_id", ""))))
					dispatched_tribs["%s|%d" % [target_side, tm_key]] = true
				else:
					var meta: Dictionary = _build_art_vfx_meta(side, art_id, r)
					if _art_absorbed_by_ward_at(_pb.rows, i, tm_key, side, art_id, target_side, cur_wards[target_side] as Dictionary):
						meta["absorbed_by_ward"] = true
					if _art_is_crit_at(_pb.rows, i, tm_key, side, art_id):
						meta["is_crit"] = true
					var art_res: Dictionary = _vfx_layer.play_art(art_id, side, target_side, meta)
					_sfx_mixer.play_art(art_id, meta)
					var boss_caster: String = _tribulation_boss_id_for_side(side)
					if boss_caster != "" and int(art_res.get("tier", 0)) >= 2:
						_sfx_mixer.play_tribulation_boss_cue(_tribulation_sfx_boss_id(boss_caster))
				dispatched_arts["%s|%s|%d" % [side, art_id, tm_key]] = true
			"hit":
				var hit_kind: String = str(r.get("hit_kind", "")).to_lower()
				var hit_absorbed: bool = _hit_absorbed_by_ward(r, target_side, cur_wards[target_side] as Dictionary)
				var h_vals: Array = Array(r.get("values", []))
				var hit_is_crit: bool = (
					bool(r.get("is_crit", false))
					or bool(r.get("crit", false))
					or (h_vals.size() >= 7 and float(h_vals[6]) >= 0.5)
				)
				if hit_kind == "companion":
					var cinfo: Dictionary = _companion_vfx_info(side, art_id)
					var c_arch: String = str(cinfo["archetype"])
					var c_is_swarm: bool = bool(cinfo.get("is_swarm", c_arch == "insect_swarm_cloud"))
					var c_payload: Dictionary = cinfo.duplicate(true)
					if hit_absorbed:
						c_payload["absorbed_by_ward"] = true
					if hit_is_crit:
						c_payload["is_crit"] = true
					_vfx_layer.play_companion_strike(side, art_id, c_payload)
					_sfx_mixer.play_companion_strike(art_id, c_is_swarm, cinfo)
				elif hit_kind == "phu_bao":
					var pb_ak: String = "%s|%s|%d" % [side, art_id, tm_key]
					if not dispatched_arts.has(pb_ak):
						var meta_pb: Dictionary = _build_phu_bao_vfx_meta(side, art_id, r)
						if hit_absorbed:
							meta_pb["absorbed_by_ward"] = true
						if hit_is_crit:
							meta_pb["is_crit"] = true
						var pb_key: String = art_id if art_id != "" else "phu_bao"
						_vfx_layer.play_art(pb_key, side, target_side, meta_pb)
						_sfx_mixer.play_art(pb_key, meta_pb)
						dispatched_arts[pb_ak] = true
				elif _is_tribulation_strike_row(r):
					var tk: String = "%s|%d" % [target_side, tm_key]
					if not dispatched_tribs.has(tk):
						var tm_hit: Dictionary = _tribulation_meta(r)
						_vfx_layer.play_tribulation_strike(target_side, tm_hit)
						_sfx_mixer.play_tribulation_strike(_tribulation_sfx_boss_id(str(tm_hit.get("boss_id", ""))))
						dispatched_tribs[tk] = true
				else:
					var ak: String = "%s|%s|%d" % [side, art_id, tm_key]
					if not dispatched_arts.has(ak):
						if art_id != "":
							var meta_h: Dictionary = _build_art_vfx_meta(side, art_id, r)
							if hit_absorbed:
								meta_h["absorbed_by_ward"] = true
							if hit_is_crit:
								meta_h["is_crit"] = true
							var hit_res: Dictionary = _vfx_layer.play_art(art_id, side, target_side, meta_h)
							_sfx_mixer.play_art(art_id, meta_h)
							var hit_boss: String = _tribulation_boss_id_for_side(side)
							if hit_boss != "" and int(hit_res.get("tier", 0)) >= 2:
								_sfx_mixer.play_tribulation_boss_cue(_tribulation_sfx_boss_id(hit_boss))
						else:
							var basic_meta := {
								"art_name": "Basic Attack",
								"element": "phys",
								"archetype": "single_slash",
								"tier_override": 0,
								"tier": 0,
								"absorbed_by_ward": hit_absorbed,
								"is_crit": hit_is_crit,
							}
							var side_w_cls: String = _infer_side_weapon_class(side)
							if side_w_cls != "":
								basic_meta["weapon_class"] = side_w_cls
							_vfx_layer.play_art("basic_attack", side, target_side, basic_meta)
							_sfx_mixer.play_art("basic_attack", basic_meta)
						dispatched_arts[ak] = true
				_dispatch_ward_soak_from_hit(r, target_side, cur_wards[target_side] as Dictionary)
			"defend":
				if float(r.get("ward_sh", 0.0)) > 0.0 and side in ["A", "B"]:
					_dispatch_ward_soak_from_hit(r, side, cur_wards[side] as Dictionary)
			"ward_absorb":
				if side in ["A", "B"]:
					var wid_a: String = art_id if art_id != "" else _active_ward_id(side)
					_vfx_layer.trigger_ward_absorb(side)
					_sfx_mixer.play_ward_event(wid_a, "absorb")
					emit_state_callout(side, "BLOCKED", Color("#9ED8E8"), false)
			"ward_break", "ward_shatter":
				if side in ["A", "B"]:
					var wid_b: String = art_id if art_id != "" else str(_ward_prev_outer_id.get(side, _active_ward_id(side)))
					_vfx_layer.trigger_ward_shatter(side, wid_b)
					_sfx_mixer.play_ward_event(wid_b, "shatter")
					emit_state_callout(side, "WARD SHATTERED!", Color("#F5B756"), true)
					_trigger_act_ribbon("ward_broken", side, tm)
					var ws_b: Dictionary = cur_wards[side] as Dictionary
					_ward_prev_active[side] = bool(ws_b.get("active", false))
					_ward_prev_ratio[side] = float(ws_b.get("ratio", 0.0))
					_ward_prev_count[side] = Array(ws_b.get("wards", [])).size()
					_ward_prev_outer_id[side] = str(ws_b.get("ward_id", ""))
			"tal_ward", "ward_raise":
				if side in ["A", "B"]:
					var wid_r: String = art_id if art_id != "" else ("kim_cuong" if kind == "tal_ward" else _active_ward_id(side))
					_vfx_layer.trigger_ward_raise(side, wid_r)
					_sfx_mixer.play_ward_event(wid_r, "raise")
					_ward_prev_active[side] = true
			"pulse":
				if side in ["A", "B"]:
					for raw_he in Array(_state.get("heal_events", [])):
						if raw_he is Dictionary:
							var he: Dictionary = raw_he as Dictionary
							if str(he.get("side", "")) == side and str(he.get("kind", "")) == "pulse" and absf(float(he.get("t_ms", -999.0)) - tm) < 1.0 and float(he.get("amount", 0.0)) >= 1.0:
								var h_amt_p: float = float(he.get("amount", 0.0))
								var h_max_p: float = maxf(1.0, float(_pb.max_hp.get(side, 1.0)))
								_vfx_layer.play_status_pulse(side, "heal_pulse", "regen", true, side)
								_vfx_layer.play_heal_wash(side, h_amt_p, h_max_p)
								if h_amt_p / h_max_p >= 0.06:
									_sfx_mixer.play_mechanic_cue("heal")
								break
			"heal", "heal_restored":
				var h_tgt: String = other if other in ["A", "B"] else side
				var v_hl: Array = Array(r.get("values", []))
				var h_amt: float = float(r.get("amount", float(v_hl[0]) if v_hl.size() > 0 else 0.0))
				if h_tgt in ["A", "B"] and h_amt > 0.0:
					var h_max: float = maxf(1.0, float(_pb.max_hp.get(h_tgt, 1.0)))
					_vfx_layer.play_heal_wash(h_tgt, h_amt, h_max)
					if h_amt / h_max >= 0.06:
						_sfx_mixer.play_mechanic_cue("heal")
			"cull":
				_vfx_layer.play_cull_execute(side, target_side)
				_sfx_mixer.play_mechanic_cue("cull")
				emit_state_callout(target_side, "CULL!", Color("#F26444"), true)
			"feed":
				var v_fd: Array = Array(r.get("values", []))
				var f_from: int = int(v_fd[0]) if v_fd.size() > 0 else 0
				var f_to: int = int(v_fd[1]) if v_fd.size() > 1 else 1
				_vfx_layer.play_engine_feed(side, f_from, f_to)
			"bank":
				var v_bk: Array = Array(r.get("values", []))
				var bk_scale: float = float(v_bk[0]) if v_bk.size() > 0 else 1.0
				_vfx_layer.play_engine_bank(side, bk_scale)
			"step":
				var v_sp: Array = Array(r.get("values", []))
				var step_n: int = int(v_sp[0]) if v_sp.size() > 0 else 1
				_vfx_layer.play_combo_step(side, step_n)
				_sfx_mixer.play_mechanic_cue("combo_step")
			"escape":
				var esc_sub: String = art_id.strip_edges().to_lower()
				if esc_sub == "failed":
					_vfx_layer.play_status_pulse(side, "escape_failed", "escape_failed", false, side)
					_sfx_mixer.play_mechanic_cue("reflect")
					emit_state_callout(
						side,
						_tr_or("ui.fight.callout_escape_failed", "ESCAPE BLOCKED!"),
						Color("#E86A58"),
						true
					)
				else:
					_vfx_layer.play_escape_vanish(side)
					_sfx_mixer.play_mechanic_cue("escape")
					emit_state_callout(
						side,
						_tr_or("ui.fight.callout_escape_fled", "ESCAPED"),
						Color("#B4D4DC"),
						false
					)
			"down":
				var down_sub: String = art_id.strip_edges().to_lower()
				if down_sub == "refused" and side in ["A", "B"]:
					_vfx_layer.play_empower_glow(side, Color("#F2C45A"))
					_sfx_mixer.play_mechanic_cue("death_refusal_trigger")
					emit_state_callout(
						side,
						_tr_or("ui.fight.callout_death_refused", "DEATH REFUSED!"),
						Color("#F7D272"),
						true
					)
				elif down_sub == "window" and side in ["A", "B"]:
					_vfx_layer.play_empower_glow(side, Color("#E87A48"))
					_sfx_mixer.play_mechanic_cue("death_refusal_trigger")
					emit_state_callout(
						side,
						_tr_or("ui.fight.callout_last_stand", "LAST STAND!"),
						Color("#F29B4B"),
						true
					)
			"evade":
				var ev_side: String = other if other in ["A", "B"] else side
				if ev_side in ["A", "B"]:
					var ev_hk: String = str(r.get("hit_kind", "evade")).strip_edges().to_lower()
					if ev_hk == "":
						ev_hk = "evade"
					_vfx_layer.play_evade_step(ev_side, ev_hk)
					_sfx_mixer.play_mechanic_cue("escape")
					var ev_lbl: String = (
						_tr_or("ui.fight.callout_decoy", "DECOY")
						if ev_hk == "decoy"
						else (
							_tr_or("ui.fight.callout_untargetable", "PHASED")
							if ev_hk == "untargetable"
							else _tr_or("ui.fight.callout_evade", "EVADE")
						)
					)
					var ev_col: Color = Color("#9BE0D8") if ev_hk == "decoy" else (Color("#C5B4F0") if ev_hk == "untargetable" else Color("#B4E2F0"))
					emit_state_callout(ev_side, ev_lbl, ev_col, false)
			"movement":
				var v_mv: Array = Array(r.get("values", []))
				var mv_stance: String = str(r.get("stance", r.get("art", str(v_mv[0]) if v_mv.size() > 0 else "composed")))
				_vfx_layer.play_movement_shift(side, mv_stance)
			"stacks":
				var v_st: Array = Array(r.get("values", []))
				var is_buff: bool = v_st.size() >= 3 and float(v_st[2]) >= 0.5
				var tgt_st: String = other if other in ["A", "B"] else (side if is_buff else FightPlayback.foe_of(side))
				_vfx_layer.play_status_pulse(tgt_st, "stacks", art_id, is_buff, side)
			"status":
				var tgt_su: String = other if other in ["A", "B"] else FightPlayback.foe_of(side)
				_vfx_layer.play_status_pulse(tgt_su, "status", art_id, false, side)
			"cleanse":
				_vfx_layer.play_status_pulse(side, "cleanse", art_id, true, side)
				_sfx_mixer.play_mechanic_cue("cleanse")
				emit_state_callout(side, "CLEANSED!", Color("#7EE3A0"), false)
			"empower":
				_vfx_layer.play_status_pulse(side, "empower", art_id, true, side)
				_vfx_layer.play_empower_glow(side)
				_sfx_mixer.play_mechanic_cue("empower")
				emit_state_callout(side, "EMPOWERED!", Color("#F7D272"), false)
			"tick", "qi_tick", "soul":
				var tgt_tk: String = other if other in ["A", "B"] else FightPlayback.foe_of(side)
				_vfx_layer.play_status_pulse(tgt_tk, kind, art_id, false, side)
			"reflect", "return":
				var tgt_rf: String = other if other in ["A", "B"] else FightPlayback.foe_of(side)
				_vfx_layer.play_reflect_counter(side, tgt_rf, _element_of_art(art_id))
				_sfx_mixer.play_mechanic_cue("reflect")
				emit_state_callout(side, "REFLECT!", Color("#F0E6CC"), false)
			"effect":
				var eff_low: String = art_id.strip_edges().to_lower()
				if (eff_low == "ward_raise" or eff_low.begins_with("ward_raise:")) and side in ["A", "B"]:
					var eff_vals: Array = Array(r.get("values", []))
					var is_fresh_raise: bool = eff_vals.size() < 5 or float(eff_vals[4]) >= 0.5
					if is_fresh_raise:
						var tag_eff: String = (
							art_id.substr(11).strip_edges()
							if eff_low.begins_with("ward_raise:")
							else ""
						)
						var tag_eff_l: String = tag_eff.to_lower()
						var wid_eff: String = (
							_active_ward_id(side)
							if (
								tag_eff == ""
								or tag_eff_l == "standing"
								or tag_eff_l.begins_with("standing:")
								or tag_eff_l.begins_with("sh:")
							)
							else tag_eff
						)
						_vfx_layer.trigger_ward_raise(side, wid_eff)
						_sfx_mixer.play_ward_event(wid_eff, "raise")
					_ward_prev_active[side] = true
				elif art_id.begins_with("combat_belt:") and side in ["A", "B"]:
					var pill_nm: String = _combat_belt_pill_name(side, art_id)
					_vfx_layer.play_elixir_shimmer(side, art_id)
					# FP-47: through the mixer (voice cap, cooldown, speed, scrub silence); "heal" if the cue is missing.
					var bp_res: Dictionary = _sfx_mixer.play_mechanic_cue("belt_pill")
					if str(bp_res.get("reason", "")) == "unknown_cue":
						_sfx_mixer.play_mechanic_cue("heal")
					var belt_callout: String = _tr("ui.fight.belt_pill_triggered", {"p0": pill_nm})
					if belt_callout == "ui.fight.belt_pill_triggered" or belt_callout.begins_with("[MISSING:"):
						belt_callout = pill_nm
					emit_state_callout(side, belt_callout, Color("#6FE6A6"), false)
			"fatigue":
				if _pb != null and side in ["A", "B"]:
					_vfx_layer.play_status_pulse(side, "fatigue", "fatigue", false, side)
					var f_start: int = int(_pb.fatigue_start_ms.get(side, -1))
					if f_start >= 0 and absf(tm - float(f_start)) < 1.0:
						_trigger_act_ribbon("fatigue_onset", side, tm)

	# Trigger Qi Exhausted act-transition ribbon when crossing exact dry_at_ms
	for act_ev in _act_transitions:
		if str(act_ev.get("kind", "")) == "qi_exhausted":
			var dry_t: float = float(act_ev.get("t_ms", -1.0))
			if dry_t >= 0.0 and prev_t < dry_t and cur_t >= dry_t:
				_trigger_act_ribbon("qi_exhausted", str(act_ev.get("side", "A")), dry_t)

	_vfx_last_t = cur_t
	for s in ["A", "B"]:
		var ws_now: Dictionary = cur_wards[s] as Dictionary
		_ward_prev_active[s] = bool(ws_now.get("active", false))
		_ward_prev_ratio[s] = float(ws_now.get("ratio", 0.0))
		_ward_prev_count[s] = Array(ws_now.get("wards", [])).size()
		_ward_prev_outer_id[s] = str(ws_now.get("ward_id", ""))


func _hit_absorbed_by_ward(r: Dictionary, target_side: String, ws_now: Dictionary) -> bool:
	if not (target_side in ["A", "B"]):
		return false
	var was_active: bool = bool(_ward_prev_active.get(target_side, false))
	var explicit_soak: float = float(r.get("ward_sh", 0.0))
	if explicit_soak > 0.0:
		return true
	if was_active and float(ws_now.get("ward_max", 0.0)) > 0.0:
		var vals: Array = Array(r.get("values", []))
		if vals.size() >= 2 and float(vals[0]) - float(vals[1]) > 0.0:
			return true
	return false


func _tribulation_sfx_boss_id(boss_id: String) -> String:
	var clean_id: String = boss_id.strip_edges()
	if clean_id == "" or _vfx_layer == null:
		return clean_id
	var theme: Dictionary = _vfx_layer.tribulation_boss_theme(clean_id)
	var mapped: String = str(theme.get("sfx_boss_id", "")).strip_edges()
	return mapped if mapped != "" else clean_id


func _art_is_crit_at(
	rows: Array,
	art_idx: int,
	tm_key: int,
	caster_side: String,
	art_id: String
) -> bool:
	var limit: int = mini(rows.size(), art_idx + 8)
	for j in range(art_idx + 1, limit):
		var raw_next: Variant = rows[j]
		if not (raw_next is Dictionary):
			continue
		var nr: Dictionary = raw_next as Dictionary
		if int(round(float(nr.get("t_ms", 0.0)))) != tm_key:
			break
		var nkind: String = str(nr.get("kind", "")).to_lower()
		if nkind == "hit" and str(nr.get("side", "")) == caster_side and str(nr.get("art", "")) == art_id:
			var nvals: Array = Array(nr.get("values", []))
			if (
				bool(nr.get("is_crit", false))
				or bool(nr.get("crit", false))
				or (nvals.size() >= 7 and float(nvals[6]) >= 0.5)
			):
				return true
	return false


func _art_absorbed_by_ward_at(
	rows: Array,
	art_idx: int,
	tm_key: int,
	caster_side: String,
	art_id: String,
	target_side: String,
	ws_now: Dictionary
) -> bool:
	var limit: int = mini(rows.size(), art_idx + 5)
	for j in range(art_idx + 1, limit):
		var raw_next: Variant = rows[j]
		if not (raw_next is Dictionary):
			continue
		var nr: Dictionary = raw_next as Dictionary
		if int(round(float(nr.get("t_ms", 0.0)))) != tm_key:
			break
		var nkind: String = str(nr.get("kind", "")).to_lower()
		if nkind == "hit" and str(nr.get("side", "")) == caster_side and str(nr.get("art", "")) == art_id:
			return _hit_absorbed_by_ward(nr, target_side, ws_now)
	return false


func _dispatch_ward_soak_from_hit(r: Dictionary, target_side: String, ws_now: Dictionary) -> void:
	if not (target_side in ["A", "B"]):
		return
	var was_active: bool = bool(_ward_prev_active.get(target_side, false))
	var explicit_soak: float = float(r.get("ward_sh", 0.0))
	var vals: Array = Array(r.get("values", []))
	var inferred_soak: float = 0.0
	if explicit_soak <= 0.0 and was_active and float(ws_now.get("ward_max", 0.0)) > 0.0 and vals.size() >= 2:
		inferred_soak = maxf(0.0, float(vals[0]) - float(vals[1]))
	if explicit_soak <= 0.0 and inferred_soak <= 0.0:
		return
	var wid: String = str(ws_now.get("ward_id", ""))
	if wid == "":
		wid = _active_ward_id(target_side)
	var now_active: bool = bool(ws_now.get("active", false))
	var prev_cnt: int = int(_ward_prev_count.get(target_side, 1 if was_active else 0))
	var now_cnt: int = Array(ws_now.get("wards", [])).size()
	if (was_active and not now_active) or (prev_cnt > now_cnt and prev_cnt > 0):
		var broken_id: String = str(_ward_prev_outer_id.get(target_side, wid))
		if broken_id == "":
			broken_id = wid
		_vfx_layer.trigger_ward_shatter(target_side, broken_id)
		_sfx_mixer.play_ward_event(broken_id, "shatter")
		emit_state_callout(target_side, "WARD SHATTERED!", Color("#F5B756"), true)
		_trigger_act_ribbon("ward_broken", target_side, _t)
		_ward_prev_active[target_side] = now_active
		_ward_prev_ratio[target_side] = float(ws_now.get("ratio", 0.0))
		_ward_prev_count[target_side] = now_cnt
		_ward_prev_outer_id[target_side] = wid
	elif now_active or explicit_soak > 0.0:
		_vfx_layer.trigger_ward_absorb(target_side)
		_sfx_mixer.play_ward_event(wid, "absorb")
		emit_state_callout(target_side, "BLOCKED", Color("#9ED8E8"), false)


# --- Rendering --------------------------------------------------------------------------------------------------------


func _render() -> void:
	_state = _pb.state_at(_t, float(_cfg.get("recent_ms", 900)))
	_render_log()
	for side in ["A", "B"]:
		_render_column(side)
	_clock.text = "%.1f\u00a0s" % (_t / 1000.0)
	_pulse.text = "%s\u00a0%d" % [_tr("ui.fight.pulse"), int(_state.pulses)]
	TooltipLayer.set_tip(
		_clock,
		{
			"title": _clock.text,
			"fact": _pulse.text,
			"summary": _tr("ui.fight.the_fight_clock_seconds_since_the_fight_bega"),
		}
	)
	_syncing = true
	_scrub.value = _t
	_syncing = false
	if _autopsy_back_btn != null and is_instance_valid(_autopsy_back_btn):
		_autopsy_back_btn.visible = _verdict_emitted and not ended()
	_time.text = "%.1f / %.1f\u00a0s" % [_t / 1000.0, float(_pb.end_ms) / 1000.0]
	_play.text = _tr("ui.fight.pause") if _playing else _tr("ui.fight.play")
	_playback_state.text = (
		_tr("ui.fight.ended") if ended() else (_tr("ui.fight.playing") if _playing else _tr("ui.fight.paused"))
	)
	if ended():
		var w: String = str(_fight.get("winner", ""))
		var who: String = (
			_tr("ui.fight.you_won")
			if w == "A"
			else (_tr("ui.fight.you_lost") if w == "B" else _tr("ui.fight.no_winner"))
		)
		_result.text = "%s: %s" % [_t_dyn(str(_fight.get("ending", "")).capitalize()), who]
	else:
		_result.text = ""
	_back.visible = true
	_back.text = _back_button_label()
	_sync_log_drawer_btn()
	_render_result_overlay()
	_update_tribulation_badge()
	_render_talismans_used()
	_sync_ward_mandalas()
	_sync_persistent_vfx()
	_sync_act_ribbon()
	_overlay.queue_redraw()
	_float_overlay.queue_redraw()


func _trigger_act_ribbon(kind: String, side: String, at_ms: float) -> void:
	if _act_ribbon == null or not is_instance_valid(_act_ribbon) or _log_open or ended():
		return
	var who_s: String = _who(side)
	var title_s: String = ""
	var sub_s: String = ""
	var accent: Color = FightHudTelegraphs.COL_BRASS
	var icon_id: String = ""
	match kind:
		"qi_exhausted":
			title_s = _tr_or("ui.fight_hud.act_qi_exhausted", "QI EXHAUSTED")
			sub_s = _tr_or(
				"ui.fight_hud.act_qi_exhausted_sub",
				"{who} ran dry at {t} s",
				{"who": who_s, "t": "%.1f" % (at_ms / 1000.0)}
			)
			accent = Color("#56B4E9") if _colourblind else Color("#5C9CE6")
			icon_id = "cult"
		"ward_broken":
			title_s = _tr_or("ui.fight_hud.act_ward_broken", "WARD BROKEN")
			sub_s = _tr_or("ui.fight_hud.act_ward_broken_sub", "{who}'s protective ward shattered", {"who": who_s})
			accent = Color("#E69F00") if _colourblind else Color("#F5B756")
			icon_id = "status_shield"
		"fatigue_onset":
			title_s = _tr_or("ui.fight_hud.act_fatigue_onset", "FATIGUE SETS IN")
			sub_s = _tr_or(
				"ui.fight_hud.act_fatigue_onset_sub",
				"Endurance drain begins at {t} s",
				{"t": "%.1f" % (at_ms / 1000.0)}
			)
			accent = Color("#D55E00") if _colourblind else Color("#D65A52")
			icon_id = "status_warn"
		_:
			return
	var ic_tex: Texture2D = UiSymbols.tex(icon_id, _colourblind) if icon_id != "" else null
	_act_ribbon.configure_ribbon(kind, side, title_s, sub_s, accent, ic_tex, _is_short_screen())
	_act_ribbon.visible = true
	_act_ribbon_timer = 2.4
	_act_ribbon_active = {
		"kind": kind,
		"side": side,
		"t_ms": at_ms,
		"title": title_s,
		"subtitle": sub_s,
	}
	_layout_act_ribbon()


func _hide_act_ribbon() -> void:
	_act_ribbon_active = {}
	_act_ribbon_timer = 0.0
	if _act_ribbon != null and is_instance_valid(_act_ribbon):
		_act_ribbon.visible = false


func _layout_act_ribbon() -> void:
	if _act_ribbon == null or not is_instance_valid(_act_ribbon) or not is_instance_valid(_ribbon_layer):
		return
	var ms: Vector2 = _act_ribbon.get_combined_minimum_size()
	var lw: float = _ribbon_layer.size.x if _ribbon_layer.size.x > 40.0 else 640.0
	_act_ribbon.size = ms
	_act_ribbon.position = Vector2(maxf(8.0, roundf((lw - ms.x) * 0.5)), 6.0)


func _sync_act_ribbon() -> void:
	if _act_ribbon == null or not is_instance_valid(_act_ribbon):
		return
	if _log_open or ended() or _pb == null:
		_hide_act_ribbon()
		return
	var best: Dictionary = {}
	for ev in _act_transitions:
		var ev_t: float = float(ev.get("t_ms", -1.0))
		if ev_t >= 0.0 and _t >= ev_t and (_t - ev_t) <= 2400.0:
			best = ev
	if not best.is_empty():
		var b_kind: String = str(best.get("kind", ""))
		var b_side: String = str(best.get("side", "A"))
		var b_t: float = float(best.get("t_ms", 0.0))
		if (
			str(_act_ribbon_active.get("kind", "")) != b_kind
			or str(_act_ribbon_active.get("side", "")) != b_side
			or absf(float(_act_ribbon_active.get("t_ms", -1.0)) - b_t) > 1.0
			or not _act_ribbon.visible
		):
			_trigger_act_ribbon(b_kind, b_side, b_t)
		else:
			_layout_act_ribbon()
	elif _act_ribbon_timer <= 0.0:
		_hide_act_ribbon()


func _back_button_label() -> String:
	if ended():
		return _tr("ui.fight.back_to_the_map_esc")
	if bool(_fight.get("debug_showcase", false)):
		return "× %s" % _tr("ui.dyn.close_esc")
	return "× %s" % _tr("ui.menu.back")


func _check_flash_active(fkey: String, event_t: float, flash_ms: float, now_wall: int) -> bool:
	if event_t < 0.0 or (_t - event_t) > flash_ms or _effective_reduced_motion():
		return false
	if absf(event_t - float(_last_comp_hit_ms.get(fkey, -1.0))) > 0.5:
		if not _try_consume_flash_slot(now_wall):
			return false
		_last_comp_hit_ms[fkey] = event_t
	return true


func _render_column(side: String) -> void:
	var col: Dictionary = _cols[side]
	var st: Dictionary = _state.sides[side]
	var info: Dictionary = _fight.a if side == "A" else _fight.b
	var foe_side: String = FightPlayback.foe_of(side)
	var foe_info: Dictionary = _fight.a if foe_side == "A" else _fight.b
	var foe_st: Dictionary = _state.sides[foe_side]
	col.hp.set_reading(float(st.hp), float(_pb.max_hp[side]))
	_sync_tribulation_portrait_phase(side, float(st.hp), float(_pb.max_hp[side]), _playing)
	col.qi.set_reading(float(st.qi), float(_pb.max_qi[side]), _reserved_amount(info, float(_pb.max_qi[side])))
	_render_hud_telegraphs(side, col, info, st, foe_info, foe_st)
	var flash_ms: float = float(_cfg.get("flash_ms", 350))
	var now_wall: int = Time.get_ticks_msec()
	var art_holds: Dictionary = st.get("art_holds", {}) as Dictionary if st.get("art_holds") is Dictionary else {}
	for i in col.slots.size():
		var slot: FightSlot = col.slots[i]
		var art: Dictionary = info.arts[i]
		var id: String = str(art.id)
		var a: Dictionary = st.arts.get(id, {})
		slot.charge = _pb.charge(side, id, _t)
		var last: float = _last_fire(side, id)
		slot.flash = (
			clampf(1.0 - (_t - last) / flash_ms, 0.0, 1.0)
			if _check_flash_active("art:%s:%s" % [side, id], last, flash_ms, now_wall)
			else 0.0
		)
		slot.step = int(a.get("step", 0))
		slot.empowered = bool(a.get("empowered", false))
		slot.affordable = float(st.qi) >= float(art.get("cost", 0.0)) or str(art.get("pool", "qi")) != "qi"
		var hold_rsn: String = ""
		if art_holds.has(id) and art_holds[id] is Dictionary:
			var hd: Dictionary = art_holds[id] as Dictionary
			var h_t: float = float(hd.get("t_ms", -9999.0))
			if (_t - h_t) <= 3500.0 or slot.charge >= 0.99:
				hold_rsn = str(hd.get("reason", ""))
		if hold_rsn == "" and not slot.affordable:
			hold_rsn = "oom"
		if hold_rsn != "":
			var h_cls: Dictionary = FightHudTelegraphs.classify_hold_reason(hold_rsn, _loc(), _colourblind)
			slot.hold_reason = str(h_cls.get("tag", ""))
			slot.hold_color = h_cls.get("color", FightHudTelegraphs.COL_BRASS) as Color
		else:
			slot.hold_reason = ""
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
			_tr("ui.fight.remaining_channel_s", {"p0": "%.1f" % rem_s}),
			_tr("ui.fight.interrupted_on_stun_down_costs_are_unrefunde")
		]
		if float(pb_wu.hp_blood) > 0.0:
			wu_lines.insert(1, _tr("ui.fight.blood_essence_paid_hp", {"p0": _amount(float(pb_wu.hp_blood))}))
		status.append(
			{
				"key": "pb_windup:" + side,
				"icon": null,
				"count": "%.1fs" % rem_s,
				"polarity": "neutral",
				"short": _tr("ui.fight.pb_windup"),
				"tint": PB_WINDUP_FILL,
				"progress": prog,
				"progress_color": PB_WINDUP_FILL,
				"tip":
				{
					"title": _tr("ui.fight.phu_bao_channel_pb_windup"),
					"fact": "%.0f%% · %.1f s left" % [prog * 100.0, rem_s],
					"summary": _tr("ui.fight.channeling_a_higher_tier_phu_bao_seal"),
					"lines": wu_lines
				}
			}
		)
	var stance_info: Dictionary = _find_active_stance_for_side(side)
	if bool(stance_info.get("active", false)):
		var st_aid: String = str(stance_info.get("art_id", ""))
		var st_name: String = str(stance_info.get("name", _art_name(side, st_aid)))
		var st_held: bool = bool(stance_info.get("held", false))
		var st_rem_s: float = maxf(0.0, float(stance_info.get("rem_s", 0.0)))
		var st_tint: Color = stance_info.get("tint", Color("#C9A25A")) as Color
		status.append(
			{
				"key": "lingering_stance:%s:%s" % [side, st_aid],
				"icon": _art_icon_for(side, st_aid),
				"count": "Held" if st_held else ("%.1fs" % st_rem_s),
				"polarity": "buff",
				"short": st_name,
				"tint": st_tint,
				"tip":
				{
					"title": st_name,
					"fact": "Held Stance · Active" if st_held else ("Active Stance · %.1f s left" % st_rem_s),
					"summary": "Lingering combat stance active on this cultivator.",
				}
			}
		)
	for hot in _find_active_hots_for_side(side):
		var h_aid: String = str(hot.get("art_id", ""))
		var h_name: String = str(hot.get("name", _art_name(side, h_aid)))
		var h_held: bool = bool(hot.get("held", false))
		var h_rem_s: float = maxf(0.0, float(hot.get("rem_s", 0.0)))
		var h_tint: Color = hot.get("tint", Color("#5EE37B")) as Color
		status.append(
			{
				"key": "lingering_hot:%s:%s" % [side, h_aid],
				"icon": _art_icon_for(side, h_aid),
				"count": "Held" if h_held else ("%.1fs" % h_rem_s),
				"polarity": "buff",
				"short": h_name,
				"tint": h_tint,
				"tip":
				{
					"title": h_name,
					"fact": "Active Regeneration · Active" if h_held else ("Active Regeneration · %.1f s left" % h_rem_s),
					"summary": "Lingering vitality regeneration active on this cultivator.",
				}
			}
		)
	for sb in _find_active_self_buffs_for_side(side):
		var sb_aid: String = str(sb.get("art_id", ""))
		var sb_name: String = str(sb.get("name", _art_name(side, sb_aid)))
		var sb_held: bool = bool(sb.get("held", false))
		var sb_rem_s: float = maxf(0.0, float(sb.get("rem_s", 0.0)))
		var sb_tint: Color = sb.get("tint", Color("#C9A25A")) as Color
		status.append(
			{
				"key": "lingering_buff:%s:%s" % [side, sb_aid],
				"icon": _art_icon_for(side, sb_aid),
				"count": "Held" if sb_held else ("%.1fs" % sb_rem_s),
				"polarity": "buff",
				"short": sb_name,
				"tint": sb_tint,
				"tip":
				{
					"title": sb_name,
					"fact": "Held Self-Buff · Active" if sb_held else ("Active Self-Buff · %.1f s left" % sb_rem_s),
					"summary": "Lingering self-buff active on this cultivator.",
				}
			}
		)
	for sid in st.statuses:
		status.append(_status_chip(sid, st.statuses[sid]))
	for eid in st.effects:
		status.append(_effect_chip(side, eid, int(st.effects[eid]), st.bank.get(eid, null)))
	_set_chips(col.status, status)
	if col.get("status_row") is Control:
		var hud_items: Array = []
		hud_items.append_array(status)
		hud_items.append_array(buffs)
		hud_items.append_array(debuffs)
		_set_hud_status_chips(col.status_row as Control, hud_items)
	_render_talisman_tiles(side, col, info)
	var is_defeated: bool = _is_side_defeated(side, st)
	var is_last_stand: bool = (not is_defeated) and bool(st.get("last_act_window", false))
	col.down.text = (
		_tr("ui.fight.down")
		if is_defeated
		else (_tr_or("ui.fight.last_stand", "LAST STAND") if is_last_stand else "")
	)
	if col.get("defeated_seal") is Label:
		(col.defeated_seal as Label).text = (
			FightHudTelegraphs.tr_hud(_loc(), "ui.fight.defeated_seal", "DEFEATED")
			if is_defeated
			else (_tr_or("ui.fight.last_stand", "LAST STAND") if is_last_stand else "")
		)
	if col.has("down_pill"):
		(col.down_pill as Control).visible = is_defeated or is_last_stand
	if col.get("portrait") is Control:
		(col.portrait as Control).modulate = Color(0.55, 0.48, 0.46, 1.0) if is_defeated else Color.WHITE
		if col.portrait is PanelContainer:
			var p_sb: StyleBoxFlat = (col.portrait as PanelContainer).get_theme_stylebox(&"panel") as StyleBoxFlat
			if p_sb != null:
				p_sb.border_color = (
					DEFEATED_BORDER
					if is_defeated
					else (Color("#E6A23C") if is_last_stand else DUEL_SCROLL_RIM.lerp(_side_colour(side), 0.25))
				)
	if col.get("portrait_wrap") is Control:
		var pw: Control = col.portrait_wrap as Control
		var was_def: bool = bool(pw.get_meta(&"defeated_active", false))
		pw.set_meta(&"defeated_active", is_defeated)
		pw.set_meta(&"last_stand_active", is_last_stand)
		if is_defeated:
			pw.set_meta(&"composed_active", false)
		if was_def != is_defeated and col.get("ring_overlay") is Control:
			(col.ring_overlay as Control).queue_redraw()
	_render_companion_strip(side, col, info, flash_ms)


## True when [param side] is genuinely down, has reached 0 HP outside Last Stand, or lost at fight end.
func _is_side_defeated(side: String, st: Dictionary) -> bool:
	if bool(st.get("down", false)):
		return true
	if bool(st.get("last_act_window", false)):
		return false
	if _pb != null and float(_pb.max_hp.get(side, 0.0)) > 0.0 and float(st.get("hp", 1.0)) <= 0.0:
		return true
	if ended():
		var w: String = str(_fight.get("winner", ""))
		if w in ["A", "B"] and w != side:
			return true
	return false


func _merge_telegraph_override(info: Dictionary, st: Dictionary) -> Dictionary:
	var raw_ov: Variant = info.get("hud_telegraphs", null)
	if not (raw_ov is Dictionary) or (raw_ov as Dictionary).is_empty():
		return st
	var out: Dictionary = st.duplicate(true)
	var ov: Dictionary = raw_ov as Dictionary
	for k in ov.keys():
		if k == "counters" and ov[k] is Dictionary:
			var merged_c: Dictionary = Dictionary(out.get("counters", {})).duplicate()
			merged_c.merge(ov[k] as Dictionary, true)
			out["counters"] = merged_c
		else:
			out[k] = ov[k]
	return out


func _derive_ward_intents_for_side(info: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen: Dictionary = {}
	for raw_w in Array(info.get("wards", [])):
		if not (raw_w is Dictionary):
			continue
		var wd: Dictionary = raw_w as Dictionary
		var cls: Dictionary = FightHudTelegraphs.classify_ward_intent(wd, _loc(), _colourblind)
		cls["ward_id"] = str(wd.get("id", ""))
		cls["ward_name"] = _pretty(str(wd.get("name", wd.get("id", ""))))
		var sig: String = str(cls.get("intent", "")) + ":" + str(cls.get("ward_id", ""))
		if not seen.has(sig):
			seen[sig] = true
			out.append(cls)
	return out


## Updates all Tier 4 Live Combat HUD Telegraphs (`E12, E14, E15, E16`) for [param side].
func _render_hud_telegraphs(
	side: String,
	col: Dictionary,
	info: Dictionary,
	st: Dictionary,
	foe_info: Dictionary,
	foe_st: Dictionary
) -> void:
	var eff_st: Dictionary = _merge_telegraph_override(info, st)
	var foe_eff_st: Dictionary = _merge_telegraph_override(foe_info, foe_st)
	var short: bool = _is_short_screen()
	var mirror: bool = side == "B"

	# E12: Calibrated HP/Qi threshold notches + shattering 1-HP Death-Refusal pip
	var notches: Dictionary = FightHudTelegraphs.derive_threshold_notches(info, eff_st)
	var hp_notches: PackedFloat32Array = notches.get("hp", PackedFloat32Array())
	var qi_notches: PackedFloat32Array = notches.get("qi", PackedFloat32Array())
	var refusal: Dictionary = FightHudTelegraphs.derive_death_refusal_state(info, eff_st)
	var hp_b: FightStatBar = col.hp as FightStatBar
	var qi_b: FightStatBar = col.qi as FightStatBar
	hp_b.colourblind = _colourblind
	hp_b.set_threshold_notches(hp_notches)
	hp_b.set_death_refusal(int(refusal.get("state", 0)))
	qi_b.set_threshold_notches(qi_notches)
	if int(refusal.get("state", 0)) > 0:
		var ref_status: String = (
			FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.refusal_armed", "1-HP Death-Refusal Armed")
			if bool(refusal.get("armed", false))
			else FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.refusal_spent", "1-HP Death-Refusal Shattered (Spent)")
		)
		TooltipLayer.set_tip(hp_b, {
			"title": _tr("ui.fight.health_2"),
			"fact": "%s · %s" % [ref_status, str(refusal.get("source", ""))],
			"summary": _tr("ui.fight.health_at_0_this_side_is_down"),
		})

	# E16: Parallel Indigo Soul Integrity Bar with min(HP%, Soul%) parity notches
	var soul_track: Dictionary = FightHudTelegraphs.derive_soul_track(
		info, eff_st, foe_info, foe_eff_st, float(st.hp), float(_pb.max_hp[side])
	)
	var soul_b: FightStatBar = col.get("soul", null) as FightStatBar
	if soul_b != null and is_instance_valid(soul_b):
		var show_soul: bool = bool(soul_track.get("visible", false))
		soul_b.visible = show_soul
		if show_soul:
			var parity_sh: float = float(soul_track.get("parity_share", 1.0))
			soul_b.title = FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.soul_bar", "Soul")
			soul_b.fill = FightHudTelegraphs.COL_INDIGO_SOUL_CB if _colourblind else FightHudTelegraphs.COL_INDIGO_SOUL
			soul_b.colourblind = _colourblind
			soul_b.set_reading(float(soul_track.get("soul_cur", 1.0)), float(soul_track.get("soul_max", 1.0)))
			soul_b.set_threshold_notches(hp_notches)
			soul_b.set_parity_notch(parity_sh)
			hp_b.set_parity_notch(parity_sh)
			TooltipLayer.set_tip(soul_b, {
				"title": FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.soul_integrity_title", "Soul Integrity"),
				"fact": FightHudTelegraphs.tr_hud(
					_loc(),
					"ui.fight_hud.soul_parity_fact",
					"Soul {soul}% · Parity min(HP%, Soul%) = {parity}%",
					{
						"soul": int(round(float(soul_track.get("soul_share", 1.0)) * 100.0)),
						"parity": int(round(parity_sh * 100.0)),
					}
				),
				"summary": FightHudTelegraphs.tr_hud(
					_loc(),
					"ui.fight_hud.soul_integrity_summary",
					"Parallel Soul track; Broken and threshold checks read min(HP%, Soul%)."
				),
			})
		else:
			hp_b.set_parity_notch(-1.0)

	# E15: Composed Stillness Halo + Dual Coexisting Stances + [WALL]/[FUSE] + [HELD REST +35% DR]
	var active_stances: Array[Dictionary] = _find_active_stances_for_side(side)
	var is_def: bool = _is_side_defeated(side, st)
	if is_def:
		eff_st = eff_st.duplicate()
		eff_st["down"] = true
	var modes: Dictionary = FightHudTelegraphs.derive_stillness_and_modes(info, eff_st, active_stances, _t)
	var wrap: Control = col.get("portrait_wrap", null) as Control
	var ring_ov: Control = col.get("ring_overlay", null) as Control
	if wrap != null and is_instance_valid(wrap):
		var was_comp: bool = bool(wrap.get_meta(&"composed_active", false))
		var was_press: bool = bool(wrap.get_meta(&"pressing_active", false))
		var was_def: bool = bool(wrap.get_meta(&"defeated_active", false))
		var now_comp: bool = (not is_def) and bool(modes.get("composed", false))
		var now_press: bool = (not is_def) and (not now_comp) and bool(modes.get("pressing", false))
		wrap.set_meta(&"composed_active", now_comp)
		wrap.set_meta(&"pressing_active", now_press)
		wrap.set_meta(&"rhythm_state", str(modes.get("rhythm_state", "neutral")))
		wrap.set_meta(&"defeated_active", is_def)
		wrap.set_meta(&"composed_sec", float(modes.get("composed_sec", 0.0)))
		if (was_comp != now_comp or was_press != now_press or was_def != is_def) and ring_ov != null and is_instance_valid(ring_ov):
			ring_ov.queue_redraw()

	# E14: Max-6-slot Resource Pips, 7-Star Dipper Constellation & Queued Empower Reticle
	var slots: Array[Dictionary] = FightHudTelegraphs.derive_telegraph_slots(info, eff_st, _loc())
	var ward_intents: Array[Dictionary] = _derive_ward_intents_for_side(info)

	# Populate compact TelegraphStrip inside UnitInfoVBox (zero overflow at 1280x720)
	_render_telegraph_strip(side, col, modes, slots, ward_intents, short, mirror)

	var prev_tele: Dictionary = (
		col.get("hud_telegraph_state", {}) as Dictionary
		if col.get("hud_telegraph_state") is Dictionary
		else {}
	)
	var next_tele: Dictionary = {
		"notches": {"hp": Array(hp_notches), "qi": Array(qi_notches)},
		"death_refusal": refusal,
		"soul_track": soul_track,
		"modes": modes,
		"slots": slots,
		"ward_intents": ward_intents,
	}
	col.hud_telegraph_state = next_tele
	if (_playing or _live_render_tick) and not _log_open and _sfx_mixer != null and _t >= _vfx_last_t and not prev_tele.is_empty():
		for cue_k in FightHudTelegraphs.detect_telegraph_transitions(prev_tele, next_tele):
			_sfx_mixer.play_mechanic_cue(cue_k)
			if cue_k == "death_refusal_trigger":
				emit_state_callout(side, "DEATH REFUSED!", Color("#F5C85B"), true)
			elif cue_k == "dipper_7":
				emit_state_callout(side, "7-STAR DIPPER!", Color("#F5C85B"), true)


func _render_telegraph_strip(
	side: String,
	col: Dictionary,
	modes: Dictionary,
	slots: Array[Dictionary],
	ward_intents: Array[Dictionary],
	short: bool,
	mirror: bool
) -> void:
	var row: HFlowContainer = col.get("telegraph_row", null) as HFlowContainer
	if row == null or not is_instance_valid(row):
		return
	var stances: Array = Array(modes.get("stances", []))
	var bind_mode: String = str(modes.get("bind_flame_mode", ""))
	var held_rest: bool = bool(modes.get("held_rest", false))
	var silenced: bool = bool(modes.get("silenced", false))
	var pressing: bool = bool(modes.get("pressing", false))
	var has_anything: bool = (
		not stances.is_empty()
		or bind_mode != ""
		or held_rest
		or silenced
		or pressing
		or not slots.is_empty()
		or not ward_intents.is_empty()
	)
	if not has_anything:
		row.visible = false
		col.stance_banner = null
		if row.get_child_count() > 0:
			_W.clear(row)
		return

	# Build a deterministic signature so we only rebuild controls when state actually changes
	var sig_parts: PackedStringArray = PackedStringArray([
		"s:" + str(short),
		"cb:" + str(_colourblind),
		"bm:" + bind_mode,
		"hr:" + str(held_rest),
		"si:" + str(silenced),
		"pr:" + str(pressing),
	])
	for st_i in stances:
		if st_i is Dictionary:
			sig_parts.append("st:" + str((st_i as Dictionary).get("art_id", "")) + ":" + str((st_i as Dictionary).get("name", "")))
	for sl in slots:
		sig_parts.append("p:" + str(sl.get("key", "")) + ":" + str(sl.get("stars", sl.get("cur", sl.get("count", 0)))) + ":" + str(sl.get("lost", sl.get("pulse_gold", false))))
	for wi in ward_intents:
		sig_parts.append("w:" + str(wi.get("intent", "")) + ":" + str(wi.get("short_tag", "")))
	var new_sig: String = "|".join(sig_parts)
	if str(row.get_meta(&"telegraph_sig", "")) == new_sig and row.visible:
		return
	row.set_meta(&"telegraph_sig", new_sig)
	_W.clear(row)
	row.visible = true
	row.alignment = FlowContainer.ALIGNMENT_END if mirror else FlowContainer.ALIGNMENT_BEGIN
	col.stance_banner = null

	var added: Array[Control] = []
	var font_sz: int = 10 if short else 11

	# 0. Native LK_RHYTHM Pressing Crest pill (Codex GP05)
	if pressing:
		var press_col: Color = FightHudTelegraphs.COL_PRESSING_CB if _colourblind else FightHudTelegraphs.COL_PRESSING
		var ptxt: String = FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.pressing_crest", "PRESSING")
		var ppill := PanelContainer.new()
		ppill.name = "RhythmCrestPill" + side
		ppill.mouse_filter = Control.MOUSE_FILTER_PASS
		ppill.add_theme_stylebox_override(&"panel", _W.sb(Color("#24140A", 0.95), press_col, 1, 3, 5, 1))
		var plbl := _W.lbl(ppill, ptxt, font_sz, press_col.lightened(0.35), false, &"RowLabel", "RhythmCrestLabel")
		plbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		TooltipLayer.set_tip(ppill, {
			"title": ptxt,
			"fact": FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.rhythm_native_fact", "Combat Rhythm (GP05)"),
			"summary": FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.pressing_summary", "Pressing momentum active from aggressive cadence."),
		})
		added.append(ppill)

	# 1. E15 Coexisting Stance Banner (1 or 2 simultaneous stances with emerald "Coexists" link dot)
	if not stances.is_empty():
		var coex: bool = stances.size() >= 2
		var jade_c: Color = FightHudTelegraphs.COL_JADE_CB if _colourblind else FightHudTelegraphs.COL_JADE
		var sbanner := PanelContainer.new()
		sbanner.name = "StanceBanner" + side
		sbanner.mouse_filter = Control.MOUSE_FILTER_PASS
		sbanner.add_theme_stylebox_override(
			&"panel",
			_W.sb(Color("#121D19", 0.94) if coex else Color("#1A130D", 0.92), jade_c if coex else FightHudTelegraphs.COL_BRASS, 1, 4, 5, 1)
		)
		var shbox := _W.hbox(sbanner, 4)
		shbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var first_nm: String = _short_stance_name(str((stances[0] as Dictionary).get("name", "")), short)
		var l1 := _W.lbl(shbox, first_nm, font_sz, FightHudTelegraphs.COL_BONE_TEXT, false, &"RowLabel", "StancePrimaryLbl")
		l1.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if coex:
			var coex_row := _W.hbox(shbox, 3, "StanceCoexistsBadge")
			coex_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			coex_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var coex_ic_tex: Texture2D = UiSymbols.tex("badge_star_dao", _colourblind)
			if coex_ic_tex != null:
				var coex_ic := _W.tex_rect(
					coex_row, coex_ic_tex, Vector2(12, 12), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "StanceCoexistsIcon"
				)
				coex_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				coex_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var dot_lbl := _W.lbl(
				coex_row,
				FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.coexists", "Coexists"),
				9 if short else 10,
				jade_c,
				false,
				&"RowLabel",
				"StanceCoexistsLbl"
			)
			dot_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var second_nm: String = _short_stance_name(str((stances[1] as Dictionary).get("name", "")), short)
			var l2 := _W.lbl(shbox, second_nm, font_sz, FightHudTelegraphs.COL_BONE_TEXT, false, &"RowLabel", "StanceSecondaryLbl")
			l2.mouse_filter = Control.MOUSE_FILTER_IGNORE
			TooltipLayer.set_tip(sbanner, {
				"title": FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.dual_stance_title", "Coexisting Stances"),
				"fact": "%s · %s" % [str((stances[0] as Dictionary).get("name", "")), str((stances[1] as Dictionary).get("name", ""))],
				"summary": FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.dual_stance_summary", "Two compatible martial stances running simultaneously without displacing each other."),
			})
		else:
			TooltipLayer.set_tip(sbanner, {
				"title": str((stances[0] as Dictionary).get("name", "")),
				"fact": FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.active_stance_fact", "Active Stance"),
				"summary": FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.active_stance_summary", "Currently held martial stance on this cultivator."),
			})
		col.stance_banner = sbanner
		added.append(sbanner)

	# 2. E15 Explicit [WALL] / [FUSE] mode pill for bind-the-flame (Sprint 2A E4)
	if bind_mode == "wall" or bind_mode == "fuse":
		var is_fuse: bool = bind_mode == "fuse"
		var mode_col: Color = FightHudTelegraphs.COL_FUSE_FLAME if is_fuse else FightHudTelegraphs.COL_WALL_AMBER
		var mode_txt: String = (
			FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.mode_fuse", "[FUSE]")
			if is_fuse
			else FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.mode_wall", "[WALL]")
		)
		var mpill := PanelContainer.new()
		mpill.name = "ModePill" + side
		mpill.mouse_filter = Control.MOUSE_FILTER_PASS
		mpill.add_theme_stylebox_override(&"panel", _W.sb(Color("#24120B", 0.95) if is_fuse else Color("#20180C", 0.95), mode_col, 1, 3, 5, 1))
		var mlbl := _W.lbl(mpill, mode_txt, font_sz, mode_col.lightened(0.35), false, &"RowLabel", "ModePillLabel")
		mlbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		TooltipLayer.set_tip(mpill, {
			"title": FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.bind_flame_title", "Bind the Flame Mode"),
			"fact": mode_txt,
			"summary": (
				FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.mode_fuse_summary", "Fuse Mode: The Lamp Flares strikes twice as hard while each Seal turns 1 fewer blow.")
				if is_fuse
				else FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.mode_wall_summary", "Wall Mode: Ward Seals never burn out; each turned blow costs a 0.15 Soul self-hit.")
			),
		})
		added.append(mpill)

	# 3. E15 Crimson [HELD REST +35% DR] / Silence pill
	if held_rest or silenced:
		var rest_col: Color = FightHudTelegraphs.COL_CRIMSON_REST_CB if _colourblind else FightHudTelegraphs.COL_CRIMSON_REST
		var rtxt: String = (
			FightHudTelegraphs.tr_hud(
				_loc(),
				"ui.fight_hud.held_rest_pill",
				"[HELD REST +{dr}% DR]",
				{"dr": int(modes.get("held_rest_dr_pct", 35))}
			)
			if held_rest
			else FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.silenced_pill", "[SILENCED]")
		)
		var rpill := PanelContainer.new()
		rpill.name = "HeldRestPill" + side
		rpill.mouse_filter = Control.MOUSE_FILTER_PASS
		rpill.add_theme_stylebox_override(&"panel", _W.sb(rest_col.darkened(0.45), rest_col.lightened(0.25), 1, 3, 5, 1))
		var rlbl := _W.lbl(rpill, rtxt, font_sz, Color("#FFEAE6"), false, &"RowLabel", "HeldRestLabel")
		rlbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		TooltipLayer.set_tip(rpill, {
			"title": FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.held_rest_title", "Held Rest — Voluntary Silence") if held_rest else FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.silenced_title", "Silenced"),
			"fact": rtxt,
			"summary": (
				FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.held_rest_summary", "Voluntarily holding Song arts grants +35% damage reduction and banks +30% MORE damage per second onto the next Song art.")
				if held_rest
				else FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.silenced_summary", "Unable to cast arts while Silenced.")
			),
		})
		added.append(rpill)

	# 4. E14 Max-6-Slot Resource Pips (Dipper 7-Star Constellation, Empower Reticle, Pre-Cashout Fractions)
	var pip_count: int = 0
	for sl in slots:
		if pip_count >= FightHudTelegraphs.MAX_TELEGRAPH_SLOTS:
			break
		var kind: String = str(sl.get("kind", ""))
		if kind == "dipper":
			var dip := FightHudTelegraphs.DipperBadge.new()
			dip.name = "DipperBadge" + side
			dip.configure_dipper(int(sl.get("stars", 0)), bool(sl.get("lost", false)), short, _colourblind)
			TooltipLayer.set_tip(dip, sl.get("tip", {}))
			added.append(dip)
			pip_count += 1
		elif kind == "empower":
			var emp := FightHudTelegraphs.EmpowerReticleBadge.new()
			emp.name = "EmpowerReticle" + side
			emp.configure_empower(str(sl.get("short_label" if short else "label", "Empower Ready")), short)
			TooltipLayer.set_tip(emp, sl.get("tip", {}))
			added.append(emp)
			pip_count += 1
		elif kind == "counter":
			var cpip := FightHudTelegraphs.CounterPipBadge.new()
			cpip.name = "CounterPip_%s_%d" % [side, pip_count]
			cpip.configure_counter(
				str(sl.get("label", "")),
				int(sl.get("cur", 0)),
				int(sl.get("cap", 1)),
				sl.get("color", FightHudTelegraphs.COL_BRASS) as Color,
				bool(sl.get("pulse_gold", false)),
				short
			)
			TooltipLayer.set_tip(cpip, sl.get("tip", {}))
			added.append(cpip)
			pip_count += 1

	# 5. E16 Compact Active Ward-Intent Badges (max 2 in top HUD strip so 720p stays clean)
	var shown_w: int = 0
	for wi in ward_intents:
		if shown_w >= 2:
			break
		var wb := FightHudTelegraphs.WardIntentBadge.new()
		wb.name = "HudWardIntent_%s_%d" % [side, shown_w]
		var wtag: String = str(wi.get("short_tag" if short else "label", wi.get("short_tag", "WARD")))
		wb.configure_intent(str(wi.get("glyph", "cast")), wtag, wi.get("color", FightHudTelegraphs.COL_BRASS) as Color, short, false)
		TooltipLayer.set_tip(wb, {
			"title": str(wi.get("ward_name", wi.get("label", "Ward"))),
			"fact": str(wi.get("label", "")),
			"summary": str(wi.get("summary", "")),
		})
		added.append(wb)
		shown_w += 1

	for ctrl in added:
		row.add_child(ctrl)


static func _short_stance_name(raw_name: String, compact: bool) -> String:
	var s: String = raw_name.strip_edges()
	var paren: int = s.find(" (")
	if paren > 0:
		s = s.left(paren).strip_edges()
	var limit: int = 14 if compact else 20
	if s.length() > limit:
		return s.left(limit - 1).strip_edges() + "…"
	return s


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
			if (
				str(r.get("kind", "")) == "hit"
				and str(r.get("hit_kind", "")) == "companion"
				and str(r.get("side", "")) == side
				and str(r.get("art", "")) == cid
			):
				last_hit = maxf(last_hit, float(r.get("t_ms", 0.0)))
		var cd_lbl: Label = tile.get_meta(&"cd_label", null) as Label
		if cd_lbl != null:
			var rem: float = maxf(0.0, interval_s - (_t - last_hit) / 1000.0) if last_hit >= 0.0 else interval_s
			cd_lbl.text = (
				"%.1fs" % interval_s if last_hit < 0.0 else ("%.1fs" % rem if rem > 0.05 else _tr("ui.fight.ready"))
			)
		var is_flashing: bool = _check_flash_active("%s:%s" % [side, cid], last_hit, flash_ms, now_wall)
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
	return ("%d%%" % int(round(p))) if is_equal_approx(p, roundf(p)) else (("%.3f" % p).rstrip("0").rstrip(".") + "%")


static func _fmt_dec(v: float) -> String:
	return str(int(round(v))) if is_equal_approx(v, roundf(v)) else ("%.2f" % v).rstrip("0").rstrip(".")


func _dtype_label(dtype: String) -> String:
	var k: String = dtype.to_lower()
	if k in ["phys", "fire", "cold", "lightning", "force", "chaos", "soul", "light"]:
		return _tr("ui.fight.dtype." + k)
	return _t_dyn(dtype.capitalize())


func _stack_rule_parts(el: String, buff: bool, mult: float = 1.0) -> Array[String]:
	var parts: Array[String] = []
	var rules: Dictionary = _get_engine_rules()
	var entry: Dictionary = Dictionary(Dictionary(rules.get("BUFF" if buff else "DEBUFF", {})).get(el.to_lower(), {}))
	if entry.is_empty():
		return parts
	if buff:
		for pair in [
			["dmg", "dmg_up"],
			["dmg_phys", "dmg_phys_up"],
			["phys_dampen", "phys_dampen"],
			["qi_max", "qi_max_up"],
			["regen", "qi_regen_up"],
			["hregen", "hp_regen_up"],
			["acc", "acc_up"],
			["crit", "crit_up"],
			["speed", "speed_up"],
			["evade", "evade_up"]
		]:
			if entry.has(pair[0]):
				parts.append(_tr("ui.fight.rule." + pair[1], {"pct": _fmt_pct(float(entry[pair[0]]) * mult)}))
	else:
		var tick_types: Dictionary = Dictionary(rules.get("TICK_TYPE", {}))
		for tpair in [["burn", "fire"], ["poison", "chaos"]]:
			if entry.has(tpair[0]):
				parts.append(
					_tr(
						"ui.fight.rule.tick_dmg_pulse_u",
						{
							"dtype": _dtype_label(str(tick_types.get(el.to_lower(), tpair[1]))),
							"pct": _fmt_pct(float(entry[tpair[0]]) * mult)
						}
					)
				)
		for pair in [
			["acc_down", "acc_down"],
			["phys_taken", "phys_taken_up"],
			["cost_up", "cost_up"],
			["crit_taken", "crit_taken_up"],
			["critdmg_taken", "critdmg_taken_up"],
			["evade_down", "evade_down"],
			["chaos_soul_taken", "chaos_soul_taken_up"],
			["heal_taken_down", "heal_taken_down"]
		]:
			if entry.has(pair[0]):
				parts.append(_tr("ui.fight.rule." + pair[1], {"pct": _fmt_pct(float(entry[pair[0]]) * mult)}))
	return parts


func _stack_rule_summary(el: String, buff: bool) -> String:
	var parts: Array[String] = _stack_rule_parts(el, buff, 1.0)
	if parts.is_empty():
		return _tr("ui.fight.element_stacks_each_stack_strengthens_its_ho")
	return _tr("ui.fight.rule.per_stack_sentence", {"effects": ", ".join(parts)})


func _status_rule_summary(sid: String) -> String:
	var rules: Dictionary = _get_engine_rules()
	var k_cfg: Dictionary = Dictionary(rules.get("K", {}))
	var st: Dictionary = Dictionary(Dictionary(rules.get("STATUS", {})).get(sid.to_lower(), {}))
	if st.is_empty():
		return _tr("ui.fight.a_status_on_this_side_status_catalogue")
	var cap_v: Variant = st.get("cap", 1)
	var stacks_multi: bool = (cap_v == null or int(cap_v) > 1) and str(st.get("stacking", "")) != "none"
	var per_s: String = (" " + _tr("ui.fight.rule.per_stack")) if stacks_multi else ""
	var per_slash: String = _tr("ui.fight.rule.slash_stack") if stacks_multi else ""
	if str(st.get("kind", "")) == "tick":
		var dt_s: String = _dtype_label(str(st.get("dtype", "")))
		if bool(st.get("on_qi", false)):
			if st.has("qi_pct"):
				return _tr("ui.fight.rule.drains_qi_pct", {"pct": _fmt_pct(float(st["qi_pct"])), "per": per_s})
			if st.has("c_tick"):
				return _tr(
					"ui.fight.rule.drains_qi_tick",
					{"dtype": dt_s, "val": _fmt_dec(float(st["c_tick"])), "per": per_slash}
				)
			return _tr("ui.fight.rule.drains_qi_plain")
		var tick_parts: Array[String] = []
		if st.has("c_tick"):
			tick_parts.append("%s× U%s" % [_fmt_dec(float(st["c_tick"])), per_slash])
		if st.has("standing"):
			tick_parts.append(_tr("ui.fight.rule.max_hp_standing", {"pct": _fmt_pct(float(st["standing"]))}))
		return (
			_tr("ui.fight.rule.tick_dmg_pulse_detail", {"dtype": dt_s, "detail": ", ".join(tick_parts)})
			if not tick_parts.is_empty()
			else _tr("ui.fight.rule.tick_dmg_pulse", {"dtype": dt_s})
		)

	var parts: Array[String] = []
	if sid == "silence":
		parts.append(_tr("ui.fight.rule.blocks_arts"))
	elif sid == "sealed_meridian":
		parts.append(_tr("ui.fight.rule.seals_meridians"))
	for k in ["res_pts", "res_all", "soul_res"]:
		if st.has(k):
			parts.append(_tr("ui.fight.rule." + k, {"val": "%+d" % int(st[k]), "per": per_s}))
	for pair in [["regen_dampen", "regen_dampen"], ["cost_up", "status_cost_up"], ["bill_up", "ward_upkeep_up"]]:
		if st.has(pair[0]):
			parts.append(_tr("ui.fight.rule." + pair[1], {"pct": _fmt_pct(float(st[pair[0]])), "per": per_s}))
	if st.has("heal_taken"):
		var ht: float = float(st["heal_taken"])
		parts.append(
			_tr("ui.fight.rule.heal_taken", {"sign": "-" if ht < 0.0 else "+", "pct": _fmt_pct(absf(ht)), "per": per_s})
		)
	if st.has("slow"):
		var slow_v: float = float(st["slow"])
		parts.append(
			_tr(
				"ui.fight.rule.art_speed_down",
				{
					"pct":
					_fmt_pct(float(k_cfg.get("slowed_time_pct", 0.06)) * slow_v if sid == "slowed_time" else slow_v),
					"per": per_s
				}
			)
		)
	for pair in [
		["art_speed_down", "art_speed_down"],
		["acc_down", "status_acc_down"],
		["crit_down", "crit_down"],
		["evade_down", "status_evade_down"]
	]:
		if st.has(pair[0]):
			parts.append(_tr("ui.fight.rule." + pair[1], {"pct": _fmt_pct(float(st[pair[0]])), "per": per_s}))
	if st.has("foe_acc_down"):
		parts.append(_tr("ui.fight.rule.foe_acc_down", {"pct": _fmt_pct(float(st["foe_acc_down"]))}))
	if st.has("ward_shield_stop_down"):
		parts.append(
			_tr("ui.fight.rule.ward_stop_down", {"pct": _fmt_pct(float(st["ward_shield_stop_down"])), "per": per_s})
		)
	for bpair in [
		["no_flee", "prevents_escape"],
		["off_guard", "evade_zero"],
		["ignore_block", "ignore_block"],
		["hold_arts", "holds_arts"],
		["clock_stop", "stops_clock"]
	]:
		if bool(st.get(bpair[0], false)):
			parts.append(_tr("ui.fight.rule." + bpair[1]))
	if st.has("qi_spend_cap_pulse"):
		parts.append(_tr("ui.fight.rule.qi_spend_cap", {"pct": _fmt_pct(float(st["qi_spend_cap_pulse"]))}))
	if st.has("hesitate_every"):
		parts.append(
			_tr(
				"ui.fight.rule.hesitate_every",
				{"n": int(st["hesitate_every"]), "sec": _fmt_dec(float(st.get("hesitate_delay", 0.5)))}
			)
		)
	if st.has("self_echo_share"):
		parts.append(_tr("ui.fight.rule.self_echo", {"pct": _fmt_pct(float(st["self_echo_share"]))}))
	if st.has("water_taken") and st.has("water_taken_at"):
		parts.append(
			_tr(
				"ui.fight.rule.water_taken_at",
				{"pct": _fmt_pct(float(st["water_taken"])), "n": int(st["water_taken_at"])}
			)
		)
	if bool(st.get("ends_on_own_hit", false)):
		parts.append(_tr("ui.fight.rule.ends_own_hit"))
	var eoh: String = str(st.get("ends_on_hit", ""))
	if eoh == "caster_direct":
		parts.append(_tr("ui.fight.rule.ends_caster_direct"))
	elif eoh == "any_direct":
		parts.append(
			(
				_tr("ui.fight.rule.wakes_on_hit_cut", {"pct": _fmt_pct(float(st["wake_cut"]))})
				if st.has("wake_cut")
				else _tr("ui.fight.rule.ends_any_direct")
			)
		)
	return ("; ".join(parts) + ".") if not parts.is_empty() else _tr("ui.fight.a_status_on_this_side_status_catalogue")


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
	var left: String = (
		_tr("ui.fight.no_time_limit")
		if float(tot.until) < 0.0
		else _tr("ui.fight.s_left", {"p0": "%.1f" % ((float(tot.until) - _t) / 1000.0)})
	)
	var word: String = _tr("ui.fight.buff") if buff else _tr("ui.fight.debuff")
	var lines: Array[String] = []
	if n_int > 0:
		var tot_parts: Array[String] = _stack_rule_parts(el, buff, float(n_int))
		if not tot_parts.is_empty():
			lines.append(_tr("ui.fight.rule.current_total", {"n": n_int, "effects": ", ".join(tot_parts)}))
	lines.append(_tr("ui.fight.counted_from_the_record_caps_and_merges_insi"))
	return {
		"key": "%s:%s" % ["b" if buff else "d", el],
		"icon": _icon("status/%s_%s.png" % ["buff" if buff else "debuff", _file_id(el)]),
		"count": str(n_int),
		"polarity": "buff" if buff else "debuff",
		"short": _pretty(el),
		"tip":
		{
			"title": "%s %s ×%d" % [_pretty(el), _tr("ui.fight.stacks"), n_int],
			"fact": "%s · %s" % [word, left],
			"summary": _stack_rule_summary(el, buff),
			"lines": lines
		}
	}


func _status_chip(sid: String, st: Dictionary) -> Dictionary:
	var n_int: int = int(round(float(st.stacks)))
	var left: String = (
		_tr("ui.fight.no_time_limit")
		if float(st.until) < 0.0
		else _tr("ui.fight.s_left", {"p0": "%.1f" % ((float(st.until) - _t) / 1000.0)})
	)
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
	return {
		"key": "s:" + sid,
		"icon": _status_icon(sid),
		"count": str(n_int),
		"polarity": pol,
		"short": _pretty(sid),
		"tip": tip_d
	}


func _effect_chip(side: String, eid: String, n: int, bank: Variant) -> Dictionary:
	var info: Dictionary = _effect_info(side, eid)
	var lines: Array = [_tr("ui.fight.fired_times_so_far", {"p0": n})]
	if bank != null:
		lines.append(_tr("ui.fight.stored", {"p0": HudReadouts.stones_text(float(bank))}))
	return {
		"key": "e:" + eid,
		"icon": _effect_icon(eid, info),
		"count": str(n),
		"polarity": "neutral",
		"short": str(info.name),
		"tint": _effect_tint(eid, str(info.name)),
		"tip":
		{
			"title": str(info.name),
			"fact": _tr("ui.dao_do.effect"),
			"summary":
			str(info.rule) if str(info.rule) != "" else _tr("ui.fight.an_effect_of_this_side_s_build_that_has_fire"),
			"lines": lines
		}
	}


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
	for pair in [
		[["seed", "wood", "sap", "root", "garden"], Color("#22B07A")],
		[["fire", "ember", "ash", "heat", "flame", "furnace"], Color("#FF7A1A")],
		[["water", "tide", "wave"], Color("#4A8CE6")],
		[["metal", "whet", "sheath", "sword", "blade"], Color("#D6DCE5")],
		[["earth", "mountain", "strata"], Color("#B47A40")],
		[["ice", "frost", "cold"], Color("#C8F8FF")],
		[["thunder", "lightning", "storm"], Color("#B060FF")],
		[["wind", "gale"], Color("#B5F5E0")],
		[["dark", "shadow", "shade", "veil", "night", "moon", "ghost"], Color("#9B59E0")],
	]:
		for kw in pair[0]:
			if key.contains(kw):
				return pair[1]
	return Color("#C9A25A")


## Resolves a `combat_belt:<rid>` effect id into its localized pill recipe name (never raw `combat_belt:<rid>`).
func _combat_belt_pill_name(side: String, eid: String) -> String:
	var raw_rid: String = (
		eid.substr("combat_belt:".length()).strip_edges() if eid.begins_with("combat_belt:") else eid.strip_edges()
	)
	var rid: String = raw_rid
	var hash_pos: int = rid.find("#")
	if hash_pos >= 0:
		rid = rid.substr(0, hash_pos).strip_edges()
	var side_d: Dictionary = (_fight.get("a", {}) if side == "A" else _fight.get("b", {})) as Dictionary
	var info: Dictionary = Dictionary(side_d.get("effect_info", {})).get(eid, {}) as Dictionary
	var raw_info_nm: String = str(info.get("name", "")).strip_edges()
	if raw_info_nm != "" and not raw_info_nm.begins_with("combat_belt:") and raw_info_nm != rid and raw_info_nm != raw_rid:
		return _t_dyn(raw_info_nm)
	var l: Loc = _loc()
	if l != null and rid != "":
		var loc_nm: String = l.resolve_optional_data("items_recipes", rid, "name")
		if loc_nm != "":
			return loc_nm
	if _gd != null and _gd.registry != null and _gd.registry.has_file("items_recipes") and rid != "":
		var rec_file: Variant = _gd.file("items_recipes")
		if rec_file is Dictionary:
			for raw_rec in Array((rec_file as Dictionary).get("recipes", [])):
				if raw_rec is Dictionary and str((raw_rec as Dictionary).get("id", "")) == rid:
					var base_nm: String = str((raw_rec as Dictionary).get("name", "")).strip_edges()
					if base_nm != "":
						if l != null:
							var resolved_nm: String = l.resolve_data("items_recipes", rid, "name", raw_rec as Dictionary)
							if not resolved_nm.is_empty():
								return resolved_nm
						return base_nm
	var used_bp: Variant = _fight.get("belt_pill_used", null)
	if used_bp is Dictionary:
		var ubd: Dictionary = used_bp as Dictionary
		if str(ubd.get("recipe_id", "")) == rid and str(ubd.get("name", "")).strip_edges() != "":
			return _t_dyn(str(ubd.get("name", "")).strip_edges())
	return FightLog.humanize_id(rid if rid != "" else eid)


## Infers the attacker's weapon class token for weapon-aware basic-attack choreography (W2-18).
func _infer_side_weapon_class(side: String) -> String:
	var side_d: Dictionary = (_fight.get("a", {}) if side == "A" else _fight.get("b", {})) as Dictionary
	if side_d.is_empty():
		return ""
	for wk in ["weapon_class", "weapon_kind", "weapon", "weapon_tags"]:
		if side_d.has(wk):
			var probe: Dictionary = {wk: side_d[wk]}
			if FightVfxLayer._meta_has_weapon_hint(probe):
				var r0: String = FightVfxLayer.resolve_basic_choreography(probe, 0)
				var r1: String = FightVfxLayer.resolve_basic_choreography(probe, 1)
				if r0 == r1:
					return r0
	var hints: Array[String] = []
	for raw_a in Array(side_d.get("arts", [])):
		if raw_a is Dictionary:
			var ad: Dictionary = raw_a as Dictionary
			var aid: String = str(ad.get("id", "")).strip_edges().to_lower()
			if aid != "":
				hints.append(aid)
			for t in Array(ad.get("tags", [])):
				var ts: String = str(t).strip_edges().to_lower()
				if ts != "":
					hints.append(ts)
	for raw_t in Array(side_d.get("techniques", [])):
		var tn: String = str(raw_t).strip_edges().to_lower()
		if tn != "":
			hints.append(tn)
	if hints.is_empty():
		return ""
	var probe_hay: String = " ".join(hints)
	for kw in ["staff", "polearm", "spear", "halberd", "lance", "thuong", "con"]:
		if FightVfxLayer._contains_word_token(probe_hay, kw):
			return "staff"
	for kw in ["saber", "sabre", "cleaver", "axe"]:
		if FightVfxLayer._contains_word_token(probe_hay, kw):
			return "saber"
	for kw in ["sword", "blade", "kiem", "dagger"]:
		if FightVfxLayer._contains_word_token(probe_hay, kw):
			return "sword"
	for kw in ["unarmed", "palm", "fist", "claw", "chuong", "quyen"]:
		if FightVfxLayer._contains_word_token(probe_hay, kw):
			return "palm"
	return ""


## The Effect a fight record id belongs to ({name, rule, art_id, art_icon}, from the fight's effect_info), always humanized for players.
func _effect_info(side: String, eid: String) -> Dictionary:
	var side_d: Dictionary = (_fight.get("a", {}) if side == "A" else _fight.get("b", {})) as Dictionary
	var info: Dictionary = Dictionary(side_d.get("effect_info", {})).get(eid, {}) as Dictionary
	if eid.begins_with("combat_belt:"):
		var belt_out: Dictionary = {
			"name": _combat_belt_pill_name(side, eid),
			"rule": str(info.get("rule", "")),
		}
		if str(info.get("art_id", "")) != "":
			belt_out["art_id"] = str(info.get("art_id", ""))
		if str(info.get("art_icon", "")) != "":
			belt_out["art_icon"] = str(info.get("art_icon", ""))
		return belt_out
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
		var chip_k: String = str(x.get("key", "")).to_lower()
		var pol_s: String = str(x.polarity)
		if chip_k.contains("ward") or chip_k.contains("shield"):
			chip.fallback_icon_id = "status_shield"
		elif chip_k.contains("pb_") or chip_k.contains("windup"):
			chip.fallback_icon_id = "badge_combat_jian"
		elif pol_s == "debuff":
			chip.fallback_icon_id = "status_warn"
		elif pol_s == "buff":
			chip.fallback_icon_id = "status_shield"
		else:
			chip.fallback_icon_id = "badge_star_dao"
		chip.count = str(x.count)
		chip.polarity = pol_s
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
		if _is_short_screen() and chip.icon == null:
			chip.custom_minimum_size.x = minf(chip.custom_minimum_size.x, 136.0)
		var a11y_title: String = chip.short
		if a11y_title == "" and x.tip is Dictionary:
			a11y_title = str((x.tip as Dictionary).get("title", ""))
		chip.accessibility_name = (
			("%s (%s, %s)" % [a11y_title, chip.polarity, chip.count])
			if chip.count != ""
			else ("%s (%s)" % [a11y_title, chip.polarity])
		)
		TooltipLayer.set_tip(chip, x.tip)
		chip.queue_redraw()


func _set_hud_status_chips(flow: Control, items: Array) -> void:
	if items.is_empty():
		flow.visible = false
		flow.custom_minimum_size = Vector2.ZERO
		if flow.get_child_count() > 0:
			_W.clear(flow)
		return
	flow.visible = true
	flow.custom_minimum_size = Vector2.ZERO
	var max_items: int = mini(items.size(), 8)
	var keys: Array = []
	for i in max_items:
		keys.append(str((items[i] as Dictionary).get("key", "")))
	var have: Array = []
	for c in flow.get_children():
		have.append(str(c.get_meta(&"key", "")))
	if keys != have:
		_W.clear(flow)
		for i in max_items:
			var x: Dictionary = items[i] as Dictionary
			var pill := PanelContainer.new()
			pill.name = "HudStatusChip_%d" % i
			pill.set_meta(&"key", str(x.get("key", "")))
			pill.mouse_filter = Control.MOUSE_FILTER_PASS
			var row := _W.hbox(pill, 3)
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var ic_rect := TextureRect.new()
			ic_rect.name = "Icon"
			ic_rect.custom_minimum_size = Vector2(14, 14)
			ic_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(ic_rect)
			var lbl := Label.new()
			lbl.name = "Text"
			lbl.add_theme_font_size_override("font_size", 11 if _is_short_screen() else 12)
			lbl.add_theme_color_override("font_color", Color("#FFF8E8"))
			lbl.add_theme_color_override("font_outline_color", Color("#080402"))
			lbl.add_theme_constant_override("outline_size", 2)
			lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(lbl)
			pill.set_meta(&"ic", ic_rect)
			pill.set_meta(&"lbl", lbl)
			flow.add_child(pill)
	var kids: Array = flow.get_children()
	var short_cap: int = 16 if _is_short_screen() else 22
	var chip_fs: int = 11 if _is_short_screen() else 12
	for i in mini(max_items, kids.size()):
		var pill: PanelContainer = kids[i] as PanelContainer
		var x: Dictionary = items[i] as Dictionary
		var pol: String = str(x.get("polarity", "neutral"))
		var rim_col: Color = x.get("tint", Color("#C9A25A")) as Color
		if pol == "buff":
			rim_col = CB_BUFF if _colourblind else Color("#5BD66B")
		elif pol == "debuff":
			rim_col = CB_DEBUFF if _colourblind else Color("#E86A58")
		var rim_w: int = 2 if (_colourblind and pol in ["buff", "debuff"]) else 1
		pill.add_theme_stylebox_override(&"panel", _W.sb(Color("#140B07", 0.96), rim_col, rim_w, 3, 5, 1))
		var ic_rect: TextureRect = pill.get_meta(&"ic", null) as TextureRect
		var tex: Texture2D = x.get("icon", null) as Texture2D
		if ic_rect != null:
			ic_rect.texture = tex
			ic_rect.visible = tex != null
		var lbl: Label = pill.get_meta(&"lbl", null) as Label
		if lbl != null:
			lbl.add_theme_font_size_override("font_size", chip_fs)
			var short_txt: String = str(x.get("short", "")).strip_edges()
			if short_txt.length() > short_cap:
				short_txt = short_txt.left(short_cap - 1).strip_edges() + "…"
			var cnt_txt: String = str(x.get("count", "")).strip_edges()
			if tex != null and cnt_txt != "":
				lbl.text = cnt_txt
			elif cnt_txt != "":
				lbl.text = "%s %s" % [short_txt, cnt_txt]
			else:
				lbl.text = short_txt
		if x.has("tip"):
			TooltipLayer.set_tip(pill, x.tip)


const _SIMPLE_LINE_TPLS := {
	"art": "ui.fight.label",
	"tick": "ui.fight.ticks_on",
	"reflect": "ui.fight.reflects_back_at",
	"return": "ui.fight.strikes_back_at",
	"step": "ui.fight.reaches_step",
	"empower": "ui.fight.empowered",
	"status": "ui.fight.on_3",
	"cleanse": "ui.fight.cleanses_stacks",
	"cull": "ui.fight.culls",
	"talisman": "ui.fight.triggers",
	"pulse": "ui.fight.pulse_2",
}


## One recorded row as a log line, built from a tr() template with named slots (Log list pattern).
func _line(r: Dictionary) -> String:
	var v: Array = Array(r.values)
	var kind: String = str(r.kind)
	var target: String = str(r.other) if str(r.get("other", "")) in ["A", "B"] else FightPlayback.foe_of(str(r.side))
	var slots := {
		"t": "%5.1f" % (float(r.t_ms) / 1000.0),
		"who": _who(str(r.side)),
		"target": _who(target),
		"art": _art_name(str(r.side), str(r.art)),
		"id": _pretty(str(r.art)),
		"dealt": _amount(FightLog.dealt(r)),
		"n": str(int(v[0])) if v.size() > 0 else "0"
	}
	if _SIMPLE_LINE_TPLS.has(kind):
		return _tr(str(_SIMPLE_LINE_TPLS[kind])).format(slots)
	match kind:
		"hit":
			slots.art = slots.art if str(r.art) != "" else _hit_kind_name(str(r.get("hit_kind", "")))
			return _tr("ui.fight.hits_with").format(slots)
		"qi_tick":
			slots.n = _amount(float(v[0]) if v.size() > 0 else 0.0)
			return _tr("ui.fight.drains_linh_luc_from").format(slots)
		"soul":
			slots.qi = _amount(float(v[1]) if v.size() > 1 else 0.0)
			return _tr("ui.fight.soul_hit_on_health_linh_luc").format(slots)
		"feed":
			slots.to = _slot_art(str(r.side), int(v[1]) if v.size() > 1 else -1)
			slots.s = "%.1f" % ((float(v[2]) if v.size() > 2 else 0.0) / 1000.0)
			slots.art = _slot_art(str(r.side), int(v[0]) if v.size() > 0 else -1)
			return _tr("ui.fight.feeds_s").format(slots)
		"stacks":
			slots.kind = _tr("ui.fight.buff_2") if v.size() > 2 and float(v[2]) > 0.5 else _tr("ui.fight.debuff_2")
			return _tr("ui.fight.on_2").format(slots)
		"effect":
			var eff_raw: String = str(r.art).strip_edges().to_lower()
			if eff_raw == "ward_raise" or eff_raw.begins_with("ward_raise:"):
				var w_amt: String = _amount(float(v[0]) if v.size() > 0 else 0.0)
				var is_recharge_tick: bool = v.size() >= 5 and float(v[4]) < 0.5
				return "%s  %s %s (%s)" % [
					slots.t,
					slots.who,
					(
						_tr_or("ui.fight.log_ward_recharged", "recharges shield ward")
						if is_recharge_tick
						else _tr_or("ui.fight.log_ward_raised", "raises shield ward")
					),
					w_amt,
				]
			slots.id = str(_effect_info(str(r.side), str(r.art)).name)
			return _tr("ui.fight.fires").format(slots)
		"down":
			var dn_sub: String = str(r.get("art", "")).strip_edges().to_lower()
			if dn_sub == "refused":
				return "%s  %s %s" % [slots.t, slots.who, _tr_or("ui.fight.log_down_refused", "refuses defeat!")]
			if dn_sub == "window":
				return "%s  %s %s" % [slots.t, slots.who, _tr_or("ui.fight.log_down_window", "enters Last Stand!")]
			return _tr("ui.fight.is_down").format(slots)
		"escape":
			var es_sub: String = str(r.get("art", "")).strip_edges().to_lower()
			if es_sub == "failed":
				return "%s  %s %s" % [slots.t, slots.who, _tr_or("ui.fight.log_escape_failed", "fails to escape!")]
			return "%s  %s %s" % [slots.t, slots.who, _tr_or("ui.fight.log_escape_fled", "escapes the fight")]
		"bank":
			slots.id = str(_effect_info(str(r.side), str(r.art)).name)
			slots.n = HudReadouts.stones_text(float(v[0]) if v.size() > 0 else 0.0)
			return _tr("ui.fight.stores").format(slots)
		"overload":
			return _tr("ui.fight.label_2").format(
				{"t": slots.t, "who": slots.who, "note": str(r.get("text", _tr("alert.swarm_overload.title")))}
			)
		"pb_start":
			var hp_b: float = float(v[1]) if v.size() > 1 else 0.0
			return _tr("ui.fight.channels_phu_bao_linh_luc_completes_at_s").format(
				{
					"t": slots.t,
					"who": slots.who,
					"qi": _amount(float(v[0]) if v.size() > 0 else 0.0),
					"hp_part": (", −%s %s" % [_amount(hp_b), _tr("ui.fight.blood_essence")]) if hp_b > 0.0 else "",
					"until": "%.1f" % (float(v[2]) / 1000.0 if v.size() > 2 else 0.0)
				}
			)
		"pb_interrupt":
			return _tr("ui.fight.s_phu_bao_channel_interrupted_costs_unrefund").format(
				{"t": slots.t, "who": slots.who, "ready": "%.1f" % (float(v[0]) / 1000.0 if v.size() > 0 else 0.0)}
			)
		"heal", "heal_restored":
			return _tr("ui.fight.restores_health").format(
				{
					"t": slots.t,
					"who": slots.who,
					"n": _amount(float(r.get("amount", float(v[0]) if v.size() > 0 else 0.0)))
				}
			)
		"fatigue":
			return "%s  %s %s %s" % [
				slots.t,
				slots.who,
				_tr_or("ui.fight.log_fatigue_takes", "suffers fatigue damage:"),
				_amount(float(v[0]) if v.size() > 0 else 0.0),
			]
		"evade":
			var ev_hk: String = str(r.get("hit_kind", "")).strip_edges().to_lower()
			var ev_lbl: String = (
				_tr_or("ui.fight.log_evade_decoy", "evades via decoy")
				if ev_hk == "decoy"
				else _tr_or("ui.fight.log_evade", "evades")
			)
			return "%s  %s %s" % [slots.t, slots.who, ev_lbl]
		"rhythm":
			var r_st: String = str(r.get("art", "neutral")).strip_edges().to_lower()
			var r_lbl: String = (
				FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.composed_crest", "COMPOSED")
				if r_st == "composed"
				else (
					FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.pressing_crest", "PRESSING")
					if r_st == "pressing"
					else _tr_or("ui.fight.rhythm_neutral", "Neutral")
				)
			)
			return "%s  %s: %s" % [slots.t, slots.who, r_lbl]
		"miss":
			var m_cls: Dictionary = FightHudTelegraphs.classify_hold_reason(str(r.get("hit_kind", "")), _loc(), _colourblind)
			return "%s  %s %s %s (%s)" % [
				slots.t,
				slots.who,
				_tr_or("ui.fight.log_art_held", "holds"),
				slots.art,
				str(m_cls.get("tag", str(r.get("hit_kind", "")))),
			]
	slots.kind = kind
	return _tr("ui.fight.label_3").format(slots)


## A Summary entry's line: a fired art with what its hits dealt; a folded entry with its count and total.
func _entry_text(e: Dictionary) -> String:
	var rows: Array = _state.log
	var slots := {
		"t": "%5.1f" % (float(e.t_last) / 1000.0),
		"who": _who(str(e.side)),
		"art": _art_name(str(e.side), str(e.art)),
		"dealt": _amount(float(e.total)),
		"n": str(int(e.count)),
		"hits": str(int(e.hits))
	}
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
		slots.line = _line(rows[int(e.rows[0])]).substr(7)  # the first repeat's line without its time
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
		var slots := {
			"who": _who(side),
			"arts": ", ".join(arts) if not arts.is_empty() else _tr("ui.fight.no_art_fired"),
			"dealt": _amount(float(s.total)),
			"types": ", ".join(by_type),
			"hp": _amount(maxf(0.0, float(s.hp))) if bool(s.seen) else "?",
			"qi": _amount(maxf(0.0, float(s.qi))) if bool(s.seen) else "?"
		}
		var tpl: String = _tr("ui.fight.after_health_linh_luc")
		if not by_type.is_empty():
			tpl = _tr("ui.fight.dealt_after_health_linh_luc")
		parts.append(tpl.format(slots))
	return "%5.1f  %s" % [float(e.t_ms) / 1000.0, "  │  ".join(parts)]


## Computes structured ending heading and up to three recorded summary reasons (shared by FightLogView & ResultOverlayBanner).
func _result_parts() -> Dictionary:
	var res: Dictionary = FightLog.result(_fight, _type_of(), 3, float(_cfg.get("log", {}).get("qi_low_share", 0.5)))
	var w: String = str(res.winner)
	var who: String = ""
	if _spectator_mode:
		var a_nm_res: String = str(Dictionary(_fight.get("a", {})).get("name", "")).strip_edges()
		if a_nm_res == "":
			a_nm_res = _tr_or("ui.fight.fighter_a", "Fighter A")
		var b_nm_res: String = str(Dictionary(_fight.get("b", {})).get("name", "")).strip_edges()
		if b_nm_res == "":
			b_nm_res = _tr_or("ui.fight.fighter_b", "Fighter B")
		if w == "A":
			who = _tr_or("ui.fight.spectator_side_won", "{name} won", {"name": a_nm_res})
		elif w == "B":
			who = _tr_or("ui.fight.spectator_side_won", "{name} won", {"name": b_nm_res})
		else:
			who = _tr("ui.fight.no_winner")
	else:
		who = (
			_tr("ui.fight.you_won") if w == "A" else (_tr("ui.fight.you_lost") if w == "B" else _tr("ui.fight.no_winner"))
		)
	var head: String = _tr("ui.fight.at_s").format(
		{"ending": _t_dyn(str(res.ending).capitalize()), "s": "%.1f" % float(res.seconds), "result": who}
	)
	var subj: String = str(res.subject)
	var whose: String = _tr("ui.fight.your") if subj == "A" else _tr("ui.fight.s").format({"name": str(_fight.b.name)})
	var said: PackedStringArray = []
	var saw_zero_dealt_taken: bool = false
	for r in res.reasons:
		var line_s: String = ""
		match str(r.key):
			"qi_low":
				line_s = _tr("ui.fight.linh_luc_was_below_the_cheapest_art_s_cost_f").format(
					{"whose": whose, "share": "%d" % roundi(float(r.share) * 100.0)}
				)
			"taken_share":
				line_s = _tr("ui.fight.of_the_damage_took_was").format(
					{
						"share": "%d" % roundi(float(r.share) * 100.0),
						"who": _who(subj),
						"label": _type_name(str(r.label))
					}
				)
			"top_source":
				var src: String = str(r.art)
				var src_name: String = _art_name(str(r.side), src)
				if src == "" or src == "basic":
					src_name = _tr("ui.fight.basic_attacks")
				elif src.contains(":"):
					src_name = _pretty(src.get_slice(":", 1))
				line_s = _tr("ui.fight.dealt_of_it").format(
					{"art": src_name, "share": "%d" % roundi(float(r.share) * 100.0)}
				)
			"dealt_taken":
				if float(r.dealt) <= 0.001 and float(r.taken) <= 0.001:
					saw_zero_dealt_taken = true
				else:
					line_s = _tr("ui.fight.dealt_and_took").format(
						{"who": _who(subj), "dealt": _amount(float(r.dealt)), "taken": _amount(float(r.taken))}
					)
		if line_s != "":
			said.append(line_s.replace(" %", "%").replace("\u00a0%", "%"))
	if said.is_empty() and saw_zero_dealt_taken:
		said.append(_tr("ui.fight.decisive_clash_log"))
	return {"head": head, "reasons": said, "winner": w}


## The result-and-reasons line (only once playback has ended): the ending and who won, then up to three recorded facts.
func _result_line() -> String:
	var parts: Dictionary = _result_parts()
	var head: String = str(parts.head)
	var said: PackedStringArray = parts.reasons as PackedStringArray
	if said.is_empty():
		return head + "."
	var body: String = "; ".join(said)
	return "%s. %s." % [head, body.left(1).to_upper() + body.substr(1)]


func _draw_result_flourishes() -> void:
	var tex: Texture2D = UiSymbols.ornament_tex("corner_flourish_brass", true)
	if tex == null or _result_overlay.size.x < 40.0 or _result_overlay.size.y < 40.0:
		return
	var sz := Vector2(18.0, 18.0)
	var pad: float = 4.0
	var w: float = _result_overlay.size.x
	var h: float = _result_overlay.size.y
	var tint := Color(1.0, 0.96, 0.85, 0.88)
	_result_overlay.draw_texture_rect(tex, Rect2(Vector2(pad, pad), sz), false, tint)
	_result_overlay.draw_texture_rect(tex, Rect2(Vector2(w - pad, pad), Vector2(-sz.x, sz.y)), false, tint)
	_result_overlay.draw_texture_rect(tex, Rect2(Vector2(pad, h - pad), Vector2(sz.x, -sz.y)), false, tint)
	_result_overlay.draw_texture_rect(tex, Rect2(Vector2(w - pad, h - pad), Vector2(-sz.x, -sz.y)), false, tint)


static func _verdict_elem_tokens() -> Array:
	return [
		["Wood", "elem:moc"], ["Mộc", "elem:moc"],
		["Fire", "elem:hoa"], ["Hỏa", "elem:hoa"],
		["Water", "elem:thuy"], ["Thủy", "elem:thuy"],
		["Earth", "elem:tho"], ["Thổ", "elem:tho"],
		["Metal", "elem:kim"], ["Kim", "elem:kim"],
		["Ice", "elem:bang"], ["Băng", "elem:bang"],
		["Thunder", "elem:loi"], ["Lightning", "elem:loi"], ["Lôi", "elem:loi"],
		["Wind", "elem:phong"], ["Phong", "elem:phong"],
		["Light", "elem:quang"], ["Quang", "elem:quang"],
		["Darkness", "elem:am"], ["Dark", "elem:am"], ["Ám", "elem:am"],
		["Chaos", "elem:hon_don"], ["Hỗn Độn", "elem:hon_don"],
		["Physical", "dmg_physical"], ["Vật lý", "dmg_physical"],
		["Force", "dmg_force"], ["Soul", "dmg_soul"], ["Thần hồn", "dmg_soul"],
	]


func _decorate_verdict_line(raw: String, font_size: int) -> String:
	var bb: String = UiSymbols.auto_decorate_line(raw, font_size, false, _colourblind)
	var px: int = clampi(font_size + 2, 14, 18)
	for pair in _verdict_elem_tokens():
		var word: String = str(pair[0])
		var idx: int = bb.find(word)
		if idx >= 0:
			var before_ok: bool = idx == 0 or not _is_ascii_letter(bb.unicode_at(idx - 1))
			var after_i: int = idx + word.length()
			var after_ok: bool = after_i >= bb.length() or not _is_ascii_letter(bb.unicode_at(after_i))
			if before_ok and after_ok:
				var ic: String = UiSymbols.bb(str(pair[1]), px, _colourblind)
				if ic != "":
					bb = bb.substr(0, idx) + ic + " " + bb.substr(idx)
					break
	return "[center]%s[/center]" % bb


static func _is_ascii_letter(ch: int) -> bool:
	return (ch >= 65 and ch <= 90) or (ch >= 97 and ch <= 122)


## Switches the active tab on the 2-Tab Post-Fight Autopsy Scorecard (`0` = Verdict & Turning Points, `1` = Breakdown).
func set_autopsy_tab(tab_idx: int) -> void:
	var clamped: int = clampi(tab_idx, 0, 1)
	if _autopsy_tab == clamped:
		return
	_autopsy_tab = clamped
	_result_overlay_key = ""
	_render_result_overlay()


## Returns the active tab index on the Post-Fight Autopsy Scorecard (`0` or `1`).
func autopsy_tab() -> int:
	return _autopsy_tab


func _render_result_overlay() -> void:
	if _pb == null or _fight.is_empty() or not ended() or _log_open or _verdict_delay_remaining > 0.0:
		_result_overlay.visible = false
		return
	var short: bool = _is_short_screen()
	var card_w: float = 460.0 if short else 540.0
	_result_overlay.custom_minimum_size = Vector2(card_w, 0)
	var key: String = "%s|%s|%s|%s|%s|%d" % [
		str(_fight.get("winner", "")),
		str(_fight.get("ending", "")),
		str(_pb.end_ms),
		"short" if short else "full",
		"cb" if _colourblind else "std",
		_autopsy_tab,
	]
	if key != _result_overlay_key:
		_result_overlay_key = key
		_W.clear(_result_overlay)
		var parts: Dictionary = _result_parts()
		var winner_s: String = str(parts.get("winner", ""))
		var col := _W.vbox(_result_overlay, 5 if short else 7, "ResultOverlayBody")
		col.custom_minimum_size = Vector2(card_w - 40.0, 0)
		var title_row := _W.hbox(col, 8, "ResultOverlayTitleRow")
		title_row.alignment = BoxContainer.ALIGNMENT_CENTER
		var seal_path: String = SEAL_JADE_PATH if winner_s == "A" else (SEAL_VERMILION_PATH if winner_s == "B" else "")
		var seal_tex: Texture2D = _load_texture(seal_path) if seal_path != "" else UiSymbols.tex("badge_combat_jian")
		if seal_tex != null:
			var sl := _W.tex_rect(title_row, seal_tex, Vector2(28, 28) if short else Vector2(32, 32), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "ResultSealLeft")
			sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var title := _W.lbl(
			title_row,
			str(parts.head),
			15 if short else 18,
			Color("#F4E5C0"),
			false,
			&"WoodHeading",
			"ResultOverlayTitle"
		)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if seal_tex != null:
			var sr := _W.tex_rect(title_row, seal_tex, Vector2(28, 28) if short else Vector2(32, 32), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "ResultSealRight")
			sr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			sr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_W.filigree_rule(col, 8.0, "ResultOverlayDivider")

		# 2-Tab Autopsy Bar (Tab 0: Verdict & Turning Points, Tab 1: Damage, Incoming & Qi Breakdown)
		var tab_bar := _W.hbox(col, 6, "AutopsyTabBar")
		tab_bar.alignment = BoxContainer.ALIGNMENT_CENTER
		var tab_specs: Array = [
			[0, "AutopsyTabVerdictBtn", _tr_or("ui.fight.autopsy_tab_verdict", "Verdict & Turning Points")],
			[1, "AutopsyTabBreakdownBtn", _tr_or("ui.fight.autopsy_tab_breakdown", "Damage, Incoming & Qi")],
		]
		for tspec in tab_specs:
			var tidx: int = int(tspec[0])
			var tbtn := _W.btn(
				tab_bar,
				str(tspec[2]),
				func(): set_autopsy_tab(tidx),
				str(tspec[1]),
				&"",
				Vector2(0, 26 if short else 30),
				null,
				false,
				12 if short else 13
			)
			tbtn.toggle_mode = true
			tbtn.set_pressed_no_signal(_autopsy_tab == tidx)
			_W.style_active_tab(tbtn, _autopsy_tab == tidx, true)

		# Scroll-safe tab body (guarantees zero DuelScrollPanel overflow at 1280x720)
		var tab_scroll := ScrollContainer.new()
		tab_scroll.name = "AutopsyTabScroll"
		tab_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		tab_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab_scroll.custom_minimum_size = Vector2(card_w - 44.0, 124.0 if short else 224.0)
		col.add_child(tab_scroll)
		var tab_host := _W.vbox(tab_scroll, 6, "AutopsyTabHost")
		tab_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab_host.custom_minimum_size = Vector2(card_w - 56.0, 0)

		if _autopsy_tab == 0:
			_build_autopsy_verdict_tab(tab_host, parts, short, card_w - 58.0)
		else:
			_build_autopsy_breakdown_tab(tab_host, short, card_w - 58.0)

		var actions := _W.hbox(col, 10, "ResultOverlayActions")
		actions.alignment = BoxContainer.ALIGNMENT_CENTER
		var open_log_btn := _W.btn(
			actions,
			_tr("ui.fight.open_fight_log_l"),
			func(): set_log_open(true),
			"ResultOpenLogBtn",
			&"",
			Vector2(0, 30 if short else 32),
			_tr("ui.fight.open_log_tip")
		)
		var log_sb := _W.sb(Color("#3A2518"), Color("#C9A25A"), 1, 4, 12, 4)
		_W.apply_btn_styles(
			open_log_btn,
			log_sb,
			_W.sb_dup(log_sb, log_sb.bg_color.lightened(0.10), Color("#E6C882")),
			_W.sb_dup(log_sb, Color("#24160E"), Color("#C9A25A")),
			null,
			false,
			{"all": Color("#F4E5C0")},
			12 if short else 13
		)
		var back_btn := _W.btn(
			actions,
			_tr("ui.fight.back_to_the_map_esc"),
			close_screen,
			"ResultBackBtn",
			&"CommitButton",
			Vector2(0, 30 if short else 32)
		)
		back_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_result_overlay.visible = true
	_result_overlay.queue_redraw()
	_emit_verdict_shown_once()


func _build_autopsy_verdict_tab(parent: Control, parts: Dictionary, short: bool, inner_w: float) -> void:
	var tab := _W.vbox(parent, 5 if short else 6, "AutopsyVerdictTab")
	tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var reasons: PackedStringArray = parts.reasons as PackedStringArray
	if not reasons.is_empty():
		var rbox := _W.vbox(tab, 2, "ResultOverlayReasons")
		var rfs: int = 11 if short else 12
		for i in mini(3, reasons.size()):
			var raw_r: String = str(reasons[i])
			var cap_r: String = raw_r.left(1).to_upper() + raw_r.substr(1) if raw_r.length() > 0 else raw_r
			var numbered: String = "%d. %s" % [i + 1, cap_r]
			var rl := _W.rtl(rbox, _decorate_verdict_line(numbered, rfs), Color("#EFE3C8"), rfs, "", true)
			rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			rl.selection_enabled = false
			rl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			rl.custom_minimum_size = Vector2(inner_w - 4.0, 0.0)
			rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	# Turning-point metrics grid from GameQuery.serialize_fight_view() autopsy DTO
	var autopsy: Dictionary = Dictionary(_fight.get("autopsy_summary", _fight.get("autopsy", {})))
	var aut_a: Dictionary = Dictionary(autopsy.get("a", {}))
	var aut_b: Dictionary = Dictionary(autopsy.get("b", {}))
	var a_end: Dictionary = Dictionary(_fight.get("a_end", {}))

	var dry_ms: int = int(aut_a.get("dry_at_ms", autopsy.get("dry_at_ms", a_end.get("dry_at_ms", -1))))
	var ward_paid_v: float = float(aut_a.get("ward_paid", autopsy.get("ward_paid", a_end.get("ward_paid", 0.0))))
	var ward_drain_v: float = float(aut_a.get("ward_drain", autopsy.get("ward_drain", 0.0)))
	var ward_qi_spent: float = float(autopsy.get("ward_qi_spent", maxf(ward_paid_v, ward_drain_v)))
	var fat_ticks: int = int(autopsy.get("fatigue_ticks", aut_a.get("fatigue_ticks", -1)))
	var fat_start_ms: int = int(autopsy.get("fatigue_start_ms", aut_a.get("fatigue_start_ms", _pb.fatigue_start_ms.get("A", -1))))
	if fat_ticks < 0:
		fat_ticks = 0
		for raw_r in _pb.rows:
			if raw_r is Dictionary and str((raw_r as Dictionary).get("kind", "")).to_lower() == "fatigue" and str((raw_r as Dictionary).get("side", "")).to_upper() == "A":
				fat_ticks += 1
	var fat_dmg: float = float(aut_a.get("total_fatigue_damage", autopsy.get("total_fatigue_damage", a_end.get("fatigue", 0.0))))
	var ev_a: int = int(autopsy.get("evade_count", aut_a.get("evade_count", 0)))
	var ev_b: int = int(autopsy.get("foe_evade_count", aut_b.get("evade_count", 0)))
	var ev_rolled: int = int(autopsy.get("evade_rolled_count", aut_a.get("evade_rolled_count", 0)))
	var ev_decoy: int = int(autopsy.get("evade_decoy_count", aut_a.get("evade_decoy_count", 0)))

	var grid := GridContainer.new()
	grid.name = "AutopsyMetricsGrid"
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override(&"h_separation", 6)
	grid.add_theme_constant_override(&"v_separation", 5)
	tab.add_child(grid)

	# 1. Qi Exhaustion
	var qi_val: String = (
		_tr_or("ui.fight.autopsy_dry_at", "Dry at {p0} s", {"p0": "%.1f" % (float(dry_ms) / 1000.0)})
		if dry_ms >= 0
		else _tr_or("ui.fight.autopsy_qi_sustained", "Sustained")
	)
	_add_autopsy_metric_card(
		grid,
		"AutopsyMetricQiDry",
		_tr_or("ui.fight.autopsy_qi_exhaustion", "Qi Exhaustion"),
		qi_val,
		Color("#7AC2FF") if dry_ms >= 0 else Color("#6FE6A6"),
		func():
			if dry_ms >= 0:
				seek_to_ms(float(dry_ms)),
		dry_ms >= 0
	)

	# 2. Ward Qi Spent
	_add_autopsy_metric_card(
		grid,
		"AutopsyMetricWardQi",
		_tr_or("ui.fight.autopsy_ward_qi", "Ward Qi Spent"),
		_amount(ward_qi_spent) if ward_qi_spent > 0.0 else _tr_or("ui.fight.autopsy_none", "None"),
		Color("#8AE2D8"),
		Callable(),
		false
	)

	# 3. Fatigue Onset / Ticks
	var fat_val: String = _tr_or("ui.fight.autopsy_none", "None")
	if fat_ticks > 0 or fat_dmg > 0.0:
		if fat_start_ms >= 0:
			fat_val = _tr_or(
				"ui.fight.autopsy_fatigue_onset_ticks",
				"{t} s · {ticks} ticks ({dmg})",
				{"t": "%.1f" % (float(fat_start_ms) / 1000.0), "ticks": fat_ticks, "dmg": _amount(fat_dmg)}
			)
		else:
			fat_val = _tr_or(
				"ui.fight.autopsy_fatigue_ticks",
				"{ticks} ticks ({dmg})",
				{"ticks": fat_ticks, "dmg": _amount(fat_dmg)}
			)
	_add_autopsy_metric_card(
		grid,
		"AutopsyMetricFatigue",
		_tr_or("ui.fight.autopsy_fatigue", "Fatigue"),
		fat_val,
		Color("#E88A78") if (fat_ticks > 0 or fat_dmg > 0.0) else Color("#C9B99C"),
		func():
			if fat_start_ms >= 0:
				seek_to_ms(float(fat_start_ms)),
		fat_start_ms >= 0
	)

	# 4. Evades (You vs Foe, with rolled/decoy detail)
	var ev_val: String = _tr_or(
		"ui.fight.autopsy_evades_pair",
		"You {a} / Foe {b}",
		{"a": ev_a, "b": ev_b}
	)
	if ev_a > 0 and (ev_rolled > 0 or ev_decoy > 0):
		ev_val += " (%d/%d)" % [ev_rolled, ev_decoy]
	_add_autopsy_metric_card(
		grid,
		"AutopsyMetricEvades",
		_tr_or("ui.fight.autopsy_evades", "Evades"),
		ev_val,
		Color("#E8D2A0"),
		Callable(),
		false,
		_tr_or(
			"ui.fight.autopsy_evades_tip",
			"Your evades: {a} ({rolled} rolled, {decoy} decoy) · Foe evades: {b}",
			{"a": ev_a, "rolled": ev_rolled, "decoy": ev_decoy, "b": ev_b}
		)
	)

	# Missed-Cast Jump rows (clickable to seek FightPlayback to exact miss timestamp!)
	var missed: Array[Dictionary] = FightPlayback.collect_missed_casts(_fight, "A")
	if not missed.is_empty():
		var mbox := _W.vbox(tab, 3, "AutopsyMissedCastsBox")
		mbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_W.lbl(
			mbox,
			_tr_or("ui.fight.autopsy_missed_casts_heading", "Missed-Cast Jump (click to seek)"),
			11,
			Color("#C9A25A"),
			false,
			&"",
			"AutopsyMissedCastsHeading"
		)
		for mc in missed:
			var aid_m: String = str(mc.get("art_id", ""))
			var anm_m: String = _art_name("A", aid_m)
			if anm_m == "" or anm_m == aid_m:
				anm_m = str(mc.get("art_name", FightLog.humanize_id(aid_m)))
			var t_m: int = int(mc.get("first_t_ms", 0))
			var dom_rsn: String = str(mc.get("dominant_reason", mc.get("first_reason", "")))
			var dom_cnt: int = maxi(1, int(mc.get("dominant_count", mc.get("total_count", 1))))
			var tot_cnt: int = maxi(dom_cnt, int(mc.get("total_count", dom_cnt)))
			var by_rsn: Dictionary = Dictionary(mc.get("by_reason", {}))
			var distinct_rsns: int = maxi(int(mc.get("reason_count", by_rsn.size())), 1)
			var h_cls: Dictionary = FightHudTelegraphs.classify_hold_reason(dom_rsn, _loc(), _colourblind)
			var tag_m: String = str(h_cls.get("tag", dom_rsn))
			var col_m: Color = h_cls.get("color", FightHudTelegraphs.COL_BRASS) as Color
			var breakdown_parts: PackedStringArray = PackedStringArray()
			var br_keys: Array = by_rsn.keys()
			br_keys.sort_custom(func(a, b): return int(by_rsn[a]) > int(by_rsn[b]))
			for rk in br_keys:
				var r_cnt: int = int(by_rsn[rk])
				if r_cnt <= 0:
					continue
				var rc_cls: Dictionary = FightHudTelegraphs.classify_hold_reason(str(rk), _loc(), _colourblind)
				breakdown_parts.append("%s ×%d" % [str(rc_cls.get("label", rk)), r_cnt])
			var miss_summary_txt: String = _tr_or("ui.fight.autopsy_miss_jump_tip", "Jump playback directly to the first time this art was held.")
			if not breakdown_parts.is_empty():
				miss_summary_txt = "%s\n%s" % [
					_tr_or("ui.fight.autopsy_hold_breakdown", "Hold reasons ({total} total): {list}", {"total": tot_cnt, "list": " · ".join(breakdown_parts)}),
					miss_summary_txt,
				]
			var miss_tip := {
				"title": anm_m,
				"fact": "%s ×%d · %.1f s" % [str(h_cls.get("label", tag_m)), dom_cnt, float(t_m) / 1000.0],
				"summary": miss_summary_txt,
			}
			var mrow_panel := _W.panel(
				mbox,
				_W.sb(Color("#1A120D"), Color(col_m, 0.72), 1, 3, 8, 3),
				"AutopsyMissRow_" + aid_m
			)
			mrow_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			TooltipLayer.set_tip(mrow_panel, miss_tip)
			var mrow := _W.hbox(mrow_panel, 5, "AutopsyMissHBox_" + aid_m, true)
			_W.lbl(mrow, "%.1f s" % (float(t_m) / 1000.0), 11, Color("#C9B99C"), false, &"", "AutopsyMissTime_" + aid_m)
			_W.lbl(mrow, anm_m, 11, Color("#F4E5C0"), false, &"RowLabel", "AutopsyMissArt_" + aid_m, true)
			var pill_bg: Color = Color(col_m.r * 0.28, col_m.g * 0.28, col_m.b * 0.28, 0.96)
			var pill_p := _W.panel(
				mrow,
				_W.sb(pill_bg, col_m, 1, 3, 6, 1),
				"AutopsyMissReasonPill_" + aid_m
			)
			pill_p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var pill_txt: String = tag_m + ((" ×%d" % dom_cnt) if dom_cnt > 1 else "")
			_W.lbl(pill_p, pill_txt, 10, col_m.lightened(0.45), false, &"RowLabel", "AutopsyMissReasonLbl_" + aid_m)
			if distinct_rsns > 1:
				var mix_p := _W.panel(
					mrow,
					_W.sb(Color("#261B12"), Color("#C9A25A", 0.78), 1, 3, 5, 1),
					"AutopsyMissMixedBadge_" + aid_m
				)
				mix_p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				TooltipLayer.set_tip(mix_p, miss_tip)
				_W.lbl(
					mix_p,
					_tr_or("ui.fight.autopsy_mixed_reasons_badge", "+{n}", {"n": distinct_rsns - 1}),
					10,
					Color("#E8D2A0"),
					false,
					&"RowLabel",
					"AutopsyMissMixedLbl_" + aid_m
				)
			var jbtn := _W.btn(
				mrow,
				_tr_or("ui.fight.autopsy_seek", "Seek"),
				func(): seek_to_ms(float(t_m)),
				"AutopsyMissJump_" + aid_m,
				&"",
				Vector2(44, 22),
				miss_tip,
				false,
				11
			)
			jbtn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var jsb := _W.sb(Color("#24170E"), col_m, 1, 3, 7, 1)
			_W.apply_btn_styles(
				jbtn,
				jsb,
				_W.sb_dup(jsb, Color("#342216"), col_m.lightened(0.20)),
				_W.sb_dup(jsb, Color("#120B07"), col_m),
				null,
				false,
				{"all": Color("#F4E5C0")},
				11
			)
			var edit_tip := {
				"title": _tr_or("ui.fight.autopsy_edit_loadout", "Set guard / reorder"),
				"summary": _tr_or(
					"ui.fight.autopsy_edit_loadout_tip",
					"Open your Combat Loadout focused on {art} to adjust its guard or firing priority.",
					{"art": anm_m}
				),
			}
			var ebtn := _W.btn(
				mrow,
				_tr_or("ui.fight.autopsy_edit_loadout", "Set guard / reorder"),
				func(): loadout_edit_requested.emit(aid_m),
				"AutopsyMissEdit_" + aid_m,
				&"",
				Vector2(0, 22),
				edit_tip,
				false,
				10
			)
			ebtn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var esb := _W.sb(Color("#2A1B11"), Color("#C9A25A", 0.85), 1, 3, 6, 1)
			_W.apply_btn_styles(
				ebtn,
				esb,
				_W.sb_dup(esb, Color("#3D2818"), Color("#E8C882")),
				_W.sb_dup(esb, Color("#1A100A"), Color("#C9A25A")),
				null,
				false,
				{"all": Color("#F4E5C0")},
				10
			)


func _add_autopsy_metric_card(
	parent: Control,
	node_name: String,
	heading: String,
	value_txt: String,
	val_col: Color,
	on_click: Callable,
	clickable: bool,
	tip_summary: String = ""
) -> void:
	var card := _W.panel(parent, _W.sb(Color("#140D09"), Color("#7A6136"), 1, 3, 7, 4), node_name)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var vbox := _W.vbox(card, 1)
	_W.lbl(vbox, heading, 10, Color("#C9A25A"), false, &"", node_name + "_Heading")
	if clickable and on_click.is_valid():
		var vbtn := _W.btn(vbox, value_txt, on_click, node_name + "_Btn", &"", Vector2(0, 20), null, false, 12)
		vbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var bsb := _W.sb(Color("#1E1510"), val_col, 1, 3, 6, 1)
		_W.apply_btn_styles(vbtn, bsb, _W.sb_dup(bsb, Color("#2B1F16"), val_col.lightened(0.2)), bsb, null, false, {"all": val_col}, 11)
		if tip_summary != "":
			TooltipLayer.set_tip(vbtn, tip_summary)
	else:
		_W.lbl(vbox, value_txt, 12, val_col, false, &"RowLabel", node_name + "_Value")
	if tip_summary != "":
		TooltipLayer.set_tip(card, tip_summary)


func _build_autopsy_breakdown_tab(parent: Control, short: bool, inner_w: float) -> void:
	var tab := _W.vbox(parent, 6 if short else 8, "AutopsyBreakdownTab")
	tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bd: Dictionary = FightPlayback.compute_autopsy_breakdowns(_fight, _loc())
	var totals: Dictionary = Dictionary(bd.get("totals", {}))
	var dealt_col: Color = CB_SIDE_A_WOOD if _colourblind else Color("#C9A25A")
	var inc_col: Color = CB_DEBUFF if _colourblind else Color("#C9524C")
	var qi_col: Color = CB_WARD if _colourblind else Color("#4A8CE6")
	var sustain_col: Color = Color("#009E73") if _colourblind else Color("#4EC88A")
	_build_autopsy_bar_group(
		tab,
		"AutopsyBreakdownDealt",
		_tr_or("ui.fight.autopsy_damage_dealt", "Damage Dealt"),
		Array(bd.get("dealt", [])),
		float(totals.get("dealt", 0.0)),
		dealt_col,
		inner_w
	)
	_build_autopsy_bar_group(
		tab,
		"AutopsyBreakdownIncoming",
		_tr_or("ui.fight.autopsy_damage_incoming", "Incoming Damage"),
		Array(bd.get("incoming", [])),
		float(totals.get("incoming", 0.0)),
		inc_col,
		inner_w
	)
	_build_autopsy_bar_group(
		tab,
		"AutopsyBreakdownQi",
		_tr_or("ui.fight.autopsy_qi_spent", "Spiritual Power (Qi) Spent"),
		Array(bd.get("qi_spent", [])),
		float(totals.get("qi_spent", 0.0)),
		qi_col,
		inner_w
	)
	_build_autopsy_bar_group(
		tab,
		"AutopsyBreakdownSustain",
		_tr_or("ui.fight.autopsy_mitigation_sustain", "Mitigation & Sustain"),
		Array(bd.get("mitigation_sustain", [])),
		float(totals.get("mitigation_sustain", 0.0)),
		sustain_col,
		inner_w
	)


func _build_autopsy_bar_group(
	parent: Control,
	node_name: String,
	heading: String,
	rows_list: Array,
	total_amt: float,
	bar_col: Color,
	inner_w: float
) -> void:
	var box := _W.vbox(parent, 3, node_name)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hdr := _W.hbox(box, 6)
	_W.lbl(hdr, heading, 11, Color("#C9A25A"), false, &"RowLabel", node_name + "_Title", true)
	_W.lbl(hdr, _amount(total_amt), 11, Color("#F4E5C0"), false, &"RowLabel", node_name + "_Total")
	if rows_list.is_empty() or total_amt <= 0.0:
		_W.lbl(box, _tr_or("ui.fight.autopsy_none", "None"), 11, Color("#C9B99C", 0.72), false, &"", node_name + "_Empty")
		return
	var max_bar_w: float = maxf(80.0, inner_w - 20.0)
	for i in mini(5, rows_list.size()):
		if not (rows_list[i] is Dictionary):
			continue
		var item: Dictionary = rows_list[i] as Dictionary
		var item_id: String = str(item.get("id", "")).strip_edges().to_lower()
		var nm: String = str(item.get("name", ""))
		if item_id == "fatigue":
			nm = _tr_or("ui.fight.autopsy_fatigue", "Fatigue")
		elif item_id == "__ward__":
			nm = _tr_or("ui.fight.ward", "Ward")
		var amt: float = float(item.get("amount", 0.0))
		var share: float = clampf(float(item.get("share", 0.0)), 0.0, 1.0)
		var row_v := _W.vbox(box, 1, "%s_Row_%d" % [node_name, i])
		var lrow := _W.hbox(row_v, 6)
		_W.lbl(lrow, nm, 11, Color("#EFE3C8"), false, &"", "", true)
		_W.lbl(lrow, "%s (%.0f%%)" % [_amount(amt), share * 100.0], 11, bar_col.lightened(0.25))
		var trough := ColorRect.new()
		trough.color = Color("#120B07")
		trough.custom_minimum_size = Vector2(max_bar_w, 6.0)
		trough.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		trough.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row_v.add_child(trough)
		var fill := ColorRect.new()
		fill.color = bar_col
		fill.anchor_left = 0.0
		fill.anchor_top = 0.0
		fill.anchor_bottom = 1.0
		fill.anchor_right = clampf(share, 0.02, 1.0)
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		trough.add_child(fill)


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
			return (
				"%s %s %s:\u00a0%s" % [who_bb, _bb_muted(_tr("ui.fight.hits_with_2")), _bb_name(nm), _bb_dmg(dealt_raw)]
			)
		"tick":
			return (
				"%s %s %s:\u00a0%s"
				% [_bb_name(id_raw), _bb_muted(_tr("ui.fight.ticks_on_2")), tgt_bb, _bb_dmg(dealt_raw)]
			)
		"qi_tick":
			var qn: String = _amount(float(v[0]) if v.size() > 0 else 0.0)
			var qi_ic: String = UiSymbols.bb("cult", 14, _colourblind)
			var qi_pfx: String = (qi_ic + " ") if qi_ic != "" else ""
			return (
				"%s: %s %s %s[b][color=#1F5498]%s[/color][/b] %s %s"
				% [
					who_bb,
					_bb_name(id_raw),
					_bb_muted(_tr("ui.fight.drains")),
					qi_pfx,
					_bb_esc(qn),
					_bb_muted(_tr("ui.fight.linh_luc_from")),
					tgt_bb
				]
			)
		"soul":
			var qi_raw: String = _amount(float(v[1]) if v.size() > 1 else 0.0)
			var hp_ic_s: String = UiSymbols.bb("tp_can_cot", 14, _colourblind)
			var qi_ic_s: String = UiSymbols.bb("cult", 14, _colourblind)
			return (
				"%s %s: %s%s %s, %s[b][color=#1F5498]−%s[/color][/b] %s"
				% [
					_bb_name(_tr("ui.fight.soul_hit_on")),
					tgt_bb,
					(hp_ic_s + " ") if hp_ic_s != "" else "",
					_bb_dmg("−" + dealt_raw),
					_bb_muted(_tr("ui.fight.health")),
					(qi_ic_s + " ") if qi_ic_s != "" else "",
					_bb_esc(qi_raw),
					_bb_muted(_tr("ui.fight.linh_luc"))
				]
			)
		"reflect":
			return (
				"%s %s %s %s %s"
				% [
					who_bb,
					_bb_muted(_tr("ui.fight.reflects")),
					_bb_dmg(dealt_raw),
					_bb_muted(_tr("ui.fight.back_at")),
					tgt_bb
				]
			)
		"return":
			return (
				"%s %s %s:\u00a0%s" % [who_bb, _bb_muted(_tr("ui.fight.strikes_back_at_2")), tgt_bb, _bb_dmg(dealt_raw)]
			)
		"step":
			return (
				"%s: %s %s [b][color=#6E4600]%s[/color][/b]"
				% [who_bb, _bb_name(art_raw), _bb_muted(_tr("ui.fight.reaches_step_2")), _bb_esc(n_raw)]
			)
		"empower":
			return (
				"%s: %s [b][color=#8A5A10]◆ %s[/color][/b]"
				% [who_bb, _bb_name(art_raw), _bb_esc(_tr("ui.fight.empowered_2"))]
			)
		"feed":
			var from_nm: String = _slot_art(side, int(v[0]) if v.size() > 0 else -1)
			var to_nm: String = _slot_art(side, int(v[1]) if v.size() > 1 else -1)
			var sec_s: String = "%.1f" % ((float(v[2]) if v.size() > 2 else 0.0) / 1000.0)
			return (
				"%s: %s %s %s [b][color=#245C8C]−%s\u00a0s[/color][/b]"
				% [who_bb, _bb_name(from_nm), _bb_muted(_tr("ui.fight.feeds")), _bb_name(to_nm), _bb_esc(sec_s)]
			)
		"stacks":
			var is_buff: bool = v.size() > 2 and float(v[2]) > 0.5
			var skind: String = _tr("ui.fight.buff_2") if is_buff else _tr("ui.fight.debuff_2")
			var sc: String = (
				("1B5A8C" if _colourblind else "1E6B3A") if is_buff else ("A34000" if _colourblind else "8C2318")
			)
			return (
				"%s: [b][color=#%s]+%s[/color][/b] %s %s %s %s"
				% [
					who_bb,
					sc,
					_bb_esc(n_raw),
					_bb_name(id_raw),
					_bb_muted(skind),
					_bb_muted(_tr("ui.fight.on_4")),
					tgt_bb
				]
			)
		"status":
			var st_hex: String = "A34000" if _colourblind else "8C2318"
			return (
				"%s: %s [b][color=#%s]×%s[/color][/b] %s %s"
				% [who_bb, _bb_name(id_raw), st_hex, _bb_esc(n_raw), _bb_muted(_tr("ui.fight.on_4")), tgt_bb]
			)
		"cleanse":
			var cl_hex: String = "1B5A8C" if _colourblind else "1E6B3A"
			return (
				"%s %s [b][color=#%s]%s[/color][/b] %s"
				% [
					who_bb,
					_bb_muted(_tr("ui.fight.cleanses")),
					cl_hex,
					_bb_esc(n_raw),
					_bb_muted(_tr("ui.fight.stacks"))
				]
			)
		"effect":
			var eff_bb_raw: String = str(r.art).strip_edges().to_lower()
			if eff_bb_raw == "ward_raise" or eff_bb_raw.begins_with("ward_raise:"):
				var wr_amt: String = _amount(float(v[0]) if v.size() > 0 else 0.0)
				var is_bb_recharge: bool = v.size() >= 5 and float(v[4]) < 0.5
				return "%s %s [b][color=#245C8C](%s)[/color][/b]" % [
					who_bb,
					_bb_muted(
						_tr_or("ui.fight.log_ward_recharged", "recharges shield ward")
						if is_bb_recharge
						else _tr_or("ui.fight.log_ward_raised", "raises shield ward")
					),
					_bb_esc(wr_amt),
				]
			var en: String = str(_effect_info(side, str(r.art)).name)
			return "%s: %s %s" % [who_bb, _bb_name(en), _bb_muted(_tr("ui.fight.fires_2"))]
		"bank":
			var bn: String = str(_effect_info(side, str(r.art)).name)
			var bv: String = HudReadouts.stones_text(float(v[0]) if v.size() > 0 else 0.0)
			return (
				"%s: %s %s [b][color=#6E4600]%s[/color][/b]"
				% [who_bb, _bb_name(bn), _bb_muted(_tr("ui.fight.stores_2")), _bb_esc(bv)]
			)
		"cull":
			var cu_hex: String = "8F3500" if _colourblind else "84191B"
			return "%s [b][color=#%s]%s[/color][/b]" % [who_bb, cu_hex, _bb_esc(_tr("ui.fight.culls_2"))]
		"down":
			var dn_sub_bb: String = str(r.get("art", "")).strip_edges().to_lower()
			if dn_sub_bb == "refused":
				return "%s [b][color=#8A6010]%s[/color][/b]" % [who_bb, _bb_esc(_tr_or("ui.fight.log_down_refused", "refuses defeat!"))]
			if dn_sub_bb == "window":
				return "%s [b][color=#B34700]%s[/color][/b]" % [who_bb, _bb_esc(_tr_or("ui.fight.log_down_window", "enters Last Stand!"))]
			var dn_hex: String = "8F3500" if _colourblind else "84191B"
			return "%s [b][color=#%s]%s[/color][/b]" % [who_bb, dn_hex, _bb_esc(_tr("ui.fight.is_down_2"))]
		"escape":
			var es_sub_bb: String = str(r.get("art", "")).strip_edges().to_lower()
			if es_sub_bb == "failed":
				var ef_hex: String = "A34000" if _colourblind else "8C2318"
				return "%s [b][color=#%s]%s[/color][/b]" % [who_bb, ef_hex, _bb_esc(_tr_or("ui.fight.log_escape_failed", "fails to escape!"))]
			return "%s [b][color=#245C8C]%s[/color][/b]" % [who_bb, _bb_esc(_tr_or("ui.fight.log_escape_fled", "escapes the fight"))]
		"overload":
			var ovc: String = (CB_OVERLOAD_PAPER if _colourblind else Color("#84191B")).to_html(false)
			return (
				"[b][color=#%s][!] %s: %s[/color][/b]"
				% [ovc, _bb_esc(_who(side)), _bb_esc(str(r.get("text", _tr("alert.swarm_overload.title"))))]
			)
		"talisman":
			return "%s %s %s" % [who_bb, _bb_muted(_tr("ui.fight.triggers_2")), _bb_name(art_raw)]
		"heal", "heal_restored":
			var hamt_bb: float = float(r.get("amount", float(v[0]) if v.size() > 0 else 0.0))
			var hp_ic: String = UiSymbols.bb("tp_can_cot", 14, _colourblind)
			return (
				"%s %s %s%s %s"
				% [
					who_bb,
					_bb_muted(_tr("ui.fight.restores")),
					(hp_ic + " ") if hp_ic != "" else "",
					_bb_dmg("+" + _amount(hamt_bb), true),
					_bb_muted(_tr("ui.fight.health"))
				]
			)
		"fatigue":
			var f_amt_bb: String = _amount(float(v[0]) if v.size() > 0 else 0.0)
			return "%s %s %s" % [who_bb, _bb_muted(_tr_or("ui.fight.log_fatigue_takes", "suffers fatigue damage:")), _bb_dmg(f_amt_bb)]
		"evade":
			var ev_hk_bb: String = str(r.get("hit_kind", "")).strip_edges().to_lower()
			var ev_txt_bb: String = (
				_tr_or("ui.fight.log_evade_decoy", "evades via decoy")
				if ev_hk_bb == "decoy"
				else _tr_or("ui.fight.log_evade", "evades")
			)
			return "%s [b][color=#245C8C]%s[/color][/b]" % [who_bb, _bb_esc(ev_txt_bb)]
		"rhythm":
			var r_st_bb: String = str(r.get("art", "neutral")).strip_edges().to_lower()
			var r_lbl_bb: String = (
				FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.composed_crest", "COMPOSED")
				if r_st_bb == "composed"
				else (
					FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.pressing_crest", "PRESSING")
					if r_st_bb == "pressing"
					else _tr_or("ui.fight.rhythm_neutral", "Neutral")
				)
			)
			var r_hex: String = "1E6B3A" if r_st_bb == "composed" else ("B34700" if r_st_bb == "pressing" else "5A4E40")
			return "%s: [b][color=#%s]%s[/color][/b]" % [who_bb, r_hex, _bb_esc(r_lbl_bb)]
		"miss":
			var m_cls_bb: Dictionary = FightHudTelegraphs.classify_hold_reason(str(r.get("hit_kind", "")), _loc(), _colourblind)
			return "%s %s %s [b][color=#8A5A10](%s)[/color][/b]" % [
				who_bb,
				_bb_muted(_tr_or("ui.fight.log_art_held", "holds")),
				_bb_name(art_raw),
				_bb_esc(str(m_cls_bb.get("tag", ""))),
			]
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
			return (
				"%s%s [color=#7A6240]◈[/color] %s:\u00a0%s %s"
				% [
					mark_bb,
					who_bb,
					_bb_name(art_raw),
					_bb_dmg(dealt_raw),
					_bb_muted(_tr("ui.fight.in_hits_2", {"p0": int(e.hits)}))
				]
			)
		if int(e.hits) == 1:
			return (
				"%s%s [color=#7A6240]◈[/color] %s:\u00a0%s" % [mark_bb, who_bb, _bb_name(art_raw), _bb_dmg(dealt_raw)]
			)
		return "%s%s [color=#7A6240]◈[/color] %s" % [mark_bb, who_bb, _bb_name(art_raw)]
	if int(e.count) > 1:
		if FightLog.DEALT_AT.has(str(e.kind)):
			var nm: String = (
				(_hit_kind_name(str(e.hit_kind)) if str(e.art) == "" else art_raw)
				if str(e.kind) == "hit"
				else _pretty(str(e.art))
			)
			return (
				"%s%s: %s %s, %s %s"
				% [
					mark_bb,
					who_bb,
					_bb_name(nm),
					_bb_muted("×%d" % int(e.count)),
					_bb_dmg(dealt_raw),
					_bb_muted(_tr("ui.fight.total_2"))
				]
			)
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
			arts.append(
				(
					_bb_name(_art_name(side, str(id)))
					+ (_bb_muted(" ×%d" % int(s.arts[id])) if int(s.arts[id]) > 1 else "")
				)
			)
		var arts_bb: String = ", ".join(arts) if not arts.is_empty() else _bb_muted(_tr("ui.fight.no_art_fired"))
		var by_type: PackedStringArray = []
		for label in s.dealt:
			var t_sym: String = _elem_symbol_for_type(str(label))
			var t_ic: String = UiSymbols.bb(t_sym, 14, _colourblind) if t_sym != "" else ""
			var t_txt: String = "%s %s" % [_type_name(str(label)), _amount(float(s.dealt[label]))]
			by_type.append((t_ic + " " + _bb_muted(t_txt)) if t_ic != "" else _bb_muted(t_txt))
		var hp_s: String = _amount(maxf(0.0, float(s.hp))) if bool(s.seen) else "?"
		var qi_s: String = _amount(maxf(0.0, float(s.qi))) if bool(s.seen) else "?"
		var hp_ic_p: String = UiSymbols.bb("tp_can_cot", 14, _colourblind)
		var qi_ic_p: String = UiSymbols.bb("cult", 14, _colourblind)
		var after_bb: String = (
			"%s %s%s %s, %s%s"
			% [
				_bb_muted("· " + _tr("ui.fight.after")),
				(hp_ic_p + " ") if hp_ic_p != "" else "",
				_bb_muted("%s %s" % [hp_s, _tr("ui.fight.health")]),
				"",
				(qi_ic_p + " ") if qi_ic_p != "" else "",
				_bb_muted("%s %s" % [qi_s, _tr("ui.fight.linh_luc")])
			]
		).replace(" ,", ",")
		if not by_type.is_empty():
			parts.append(
				(
					"%s: %s · %s %s (%s) %s"
					% [
						_bb_who(side),
						arts_bb,
						_bb_muted(_tr("ui.fight.dealt")),
						_bb_dmg(_amount(float(s.total))),
						", ".join(by_type),
						after_bb
					]
				)
			)
		else:
			parts.append("%s: %s %s" % [_bb_who(side), arts_bb, after_bb])
	return "%s%s" % [mark_bb, "  [color=#786A56]│[/color]  ".join(parts)]


static func _elem_symbol_for_type(raw_type: String) -> String:
	var k: String = raw_type.strip_edges().to_lower()
	match k:
		"metal", "kim":
			return "elem:kim"
		"wood", "moc", "mộc":
			return "elem:moc"
		"water", "thuy", "thủy":
			return "elem:thuy"
		"fire", "hoa", "hỏa":
			return "elem:hoa"
		"earth", "tho", "thổ":
			return "elem:tho"
		"ice", "bang", "băng":
			return "elem:bang"
		"thunder", "lightning", "loi", "lôi":
			return "elem:loi"
		"wind", "phong":
			return "elem:phong"
		"light", "quang":
			return "elem:quang"
		"dark", "darkness", "am", "ám":
			return "elem:am"
		"chaos", "hon_don", "hỗn độn":
			return "elem:hon_don"
		"phys", "physical":
			return "dmg_physical"
		"force":
			return "dmg_force"
		"soul":
			return "dmg_soul"
	return ""


func _log_icon_id_for_row(r: Dictionary) -> String:
	var kind: String = str(r.get("kind", ""))
	var v: Array = Array(r.get("values", []))
	match kind:
		"art", "hit", "return", "cull":
			var t_lbl: String = str(_type_of().call(r))
			var es: String = _elem_symbol_for_type(t_lbl)
			return es if es != "" else "badge_combat_jian"
		"talisman":
			return "trait:talisman_maker"
		"reflect":
			return "status_shield"
		"heal", "heal_restored":
			return "tp_can_cot"
		"qi_tick":
			return "cult"
		"soul":
			return "tp_than_hon"
		"stacks":
			var is_buff: bool = v.size() > 2 and float(v[2]) > 0.5
			return "badge_star_dao" if is_buff else "status_warn"
		"status":
			return "status_warn"
		"cleanse":
			return "seal_way_glimpsed"
		"empower", "step", "feed":
			return "badge_star_dao"
		"effect", "bank":
			return "win_codex"
		"down":
			return "badge_combat_jian"
		"overload":
			return "status_warn"
		"tick":
			var es_t: String = _elem_symbol_for_type(str(r.get("art", "")))
			return es_t if es_t != "" else "badge_combat_jian"
	return "badge_combat_jian"


func _log_icon_id_for_entry(e: Dictionary, rows: Array) -> String:
	var e_rows: Array = Array(e.get("rows", []))
	if not e_rows.is_empty():
		var idx: int = int(e_rows[0])
		if idx >= 0 and idx < rows.size():
			return _log_icon_id_for_row(rows[idx] as Dictionary)
	return _log_icon_id_for_row(e)


## Rebuilds the log's lines when the rows shown, the mode, a filter, an expansion or the ending changed.
func _render_log() -> void:
	var rows: Array = _state.log
	var key: String = (
		"%d|%s|%s|%s|%s|%s|%s:%s"
		% [
			rows.size(),
			_log_mode,
			str(_log_opts.sides),
			str(_log_opts.groups),
			str(_expanded.keys()),
			str(ended()),
			str(_art_filter.get("side", "")),
			str(_art_filter.get("art_id", ""))
		]
	)
	if key == _log_key:
		return
	_log_key = key
	var lines: Array = []
	_line_entries = {}
	var result_colour: Color = Color.from_string(
		str(_cfg.get("log", {}).get("result_color", "#84191B")), Color("#84191B")
	)
	var full_colour: Color = Color.from_string(str(_cfg.get("log", {}).get("full_color", "#2B2118")), Color("#2B2118"))
	if ended():
		var res_plain: String = _result_line()
		var win_side: String = str(_fight.get("winner", ""))
		lines.append(
			{
				"id": "result",
				"text": res_plain,
				"color": result_colour,
				"time": "",
				"bbcode": _result_bbcode(res_plain),
				"side_accent": Color("#84191B"),
				"is_result": true,
				"icon_id": "badge_star_dao" if win_side == "A" else "badge_combat_jian",
				"colourblind": _colourblind
			}
		)
	if _is_blind_fight():
		lines.append(
			{
				"id": "blind_notice",
				"text": _tr("ui.fight.blind_encounter_fight_preparation_talismans"),
				"color": Color("#6E4600"),
				"bg": Color("#E6D7B6", 0.65),
				"time": "",
				"side_accent": Color("#8A6D3B"),
				"icon_id": "status_warn",
				"colourblind": _colourblind,
				"bbcode":
				(
					"[color=#5C3B00][b]%s[/b] %s[/color]"
					% [
						_bb_esc(_tr("ui.fight.blind_encounter")),
						_bb_esc(_tr("ui.fight.fight_preparation_talismans_are_off_blind_pr"))
					]
				)
			}
		)
	var overload_colour: Color = CB_OVERLOAD_PAPER if _colourblind else Color("#84191B")
	var overload_idx: int = 0
	if _art_filter.is_empty():
		for ov in FightLog.overload_rows(_fight):
			if FightLog.passes(ov, _log_opts):
				var oid: String = "ov:%d" % overload_idx
				_line_entries[oid] = ov
				lines.append(
					{
						"id": oid,
						"text": "  " + _line(ov),
						"color": overload_colour,
						"time": "%.1f" % (float(ov.t_ms) / 1000.0),
						"side_accent": overload_colour,
						"icon_id": "status_warn",
						"colourblind": _colourblind,
						"bbcode": _line_bbcode(ov)
					}
				)
			overload_idx += 1
	var entries: Array = (
		FightLog.summary(rows, _log_opts) if _log_mode == "summary" else FightLog.full(rows, _log_opts, _type_of())
	)
	if not _art_filter.is_empty():
		entries = entries.filter(func(e): return _entry_matches_art_filter(e, rows))
	var is_full: bool = _log_mode == "full"
	var prefix: String = "f:" if is_full else "s:"
	for k in range(entries.size() - 1, -1, -1):
		var e: Dictionary = entries[k]
		var id: String = prefix + str(e.id)
		_line_entries[id] = e
		var open: bool = _expanded.has(id)
		var mark: String = ("▾ " if open else "▸ ") if _expandable(e) else "  "
		var mark_bb: String = ("[color=#6A5C4A]%s[/color]" % mark) if _expandable(e) else ""
		lines.append(
			{
				"id": id,
				"text": mark + (_pulse_text(e) if is_full else _entry_text(e)),
				"color": full_colour if is_full else _side_paper(str(e.side)),
				"time": "%.1f" % ((float(e.t_ms) if is_full else float(e.t_last)) / 1000.0),
				"side_accent": Color(LOG_EMPTY_INK, 0.45) if is_full else _log_side_accent(str(e.side)),
				"icon_id": "badge_star_dao" if is_full else _log_icon_id_for_entry(e, rows),
				"colourblind": _colourblind,
				"bbcode": _pulse_bbcode(e, mark_bb) if is_full else _entry_bbcode(e, mark_bb)
			}
		)
		if open:
			for child in _expansion(e):
				var ch_side: String = str(child.side)
				var ch_plain: String = str(child.text)
				var ch_row: int = int(child.row)
				var has_row_time: bool = (
					ch_row >= 0 and ch_row < rows.size() and ch_plain.length() > 7 and ch_plain.substr(5, 2) == "  "
				)
				lines.append(
					{
						"id": "%s>%d" % [id, ch_row],
						"text": "      " + ch_plain,
						"color": _side_paper(ch_side).lightened(0.15),
						"time": ("%.1f" % (float(rows[ch_row].t_ms) / 1000.0)) if has_row_time else "",
						"side_accent": Color(_log_side_accent(ch_side), 0.42),
						"icon_id": _log_icon_id_for_row(rows[ch_row] as Dictionary) if has_row_time else "",
						"colourblind": _colourblind,
						"bbcode": _line_bbcode(rows[ch_row]) if has_row_time else _bb_muted(ch_plain),
						"indent": true
					}
				)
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
			out.append(
				{
					"row": int(i),
					"side": str(r.side),
					"text":
					tpl.format(
						{
							"before": _amount(float(v[0]) if v.size() > 0 else 0.0),
							"dealt": _amount(FightLog.dealt(r)),
							"target": _who(FightPlayback.foe_of(str(r.side))),
							"hp": _amount(float(v[2]) if v.size() > 2 else 0.0)
						}
					)
				}
			)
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
## Activating a filter automatically opens the centered Parchment Log Drawer focused on that art.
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
	set_log_open(true)


## Clears the active Fight Log art filter, hides the filter banner, and clears slot selection outlines.
func clear_art_filter() -> void:
	_art_filter = {}
	_art_filter_banner.visible = false
	_sync_art_slot_selection()
	_log_key = ""
	if _pb != null:
		_render_log()
	_sync_log_drawer_btn()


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
	_position_hit_breakdown()
	_position_hit_breakdown.call_deferred()


func _position_hit_breakdown() -> void:
	if not is_instance_valid(_breakdown_panel):
		return
	var vp: Vector2 = size if (size.x > 0.0 and size.y > 0.0) else (get_viewport_rect().size if is_inside_tree() else Vector2(1920.0, 1080.0))
	if vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	var min_sz: Vector2 = _breakdown_panel.get_combined_minimum_size()
	var panel_h: float = maxf(min_sz.y, 260.0)
	var max_top: float = maxf(54.0, vp.y - panel_h - 58.0)
	var desired_top: float = roundf(vp.y * 0.14)
	_breakdown_panel.offset_top = clampf(desired_top, 54.0, max_top)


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
	_W.clear(_breakdown_panel)
	var r: Dictionary = _breakdown_row
	var is_defend: bool = r.has("from") and r.has("raw")
	var att_side: String = str(r.get("from", r.get("side", "A")))
	var def_side: String = (
		str(r.get("side", FightPlayback.foe_of(att_side)))
		if is_defend
		else (str(r.get("other", "")) if str(r.get("other", "")) in ["A", "B"] else FightPlayback.foe_of(att_side))
	)
	var art_id: String = str(r.get("art_id", r.get("art", "")))
	var art_label: String = _art_name(att_side, art_id) if art_id != "" else _hit_kind_name(str(r.get("hit_kind", "")))
	var def_name: String = _who(def_side)
	var t_ms: float = float(r.get("t_ms", r.get("t", 0.0)))
	var v: Array = Array(r.get("values", []))
	var raw_in: float = float(r.get("raw", float(v[0]) if v.size() > 0 else 0.0))
	var ward_sh: float = float(r.get("ward_sh", 0.0))
	var body_sh: float = float(r.get("body_sh", r.get("body", 0.0)))
	var hp_lost: float = float(r.get("hp", 0.0)) if (is_defend and r.has("hp")) else FightLog.dealt(r)
	var stopped: float = maxf(0.0, raw_in - ward_sh - body_sh - hp_lost)
	var drain: float = float(r.get("ward_drain", r.get("drain", 0.0)))
	var has_shields: bool = is_defend or r.has("ward_sh") or r.has("body_sh") or r.has("body")
	var has_drain: bool = is_defend or r.has("ward_drain") or r.has("drain")
	var def_hp: float = float(v[2]) if (not is_defend and v.size() > 2) else -1.0

	var outer_col := _W.vbox(_breakdown_panel, 0, "HitBreakdownRoot")
	# Carved Rosewood header strip with 2 px antique-brass bottom trim
	var hsb := _W.sb(BREAKDOWN_HEADER_BG, BREAKDOWN_BRASS, 0, 0, 14, 10)
	hsb.border_width_bottom = 2
	hsb.content_margin_right = 10
	var hrow := _W.panel_hbox(outer_col, hsb, 10, "HitBreakdownHeader")
	var bd_ic_tex: Texture2D = UiSymbols.tex("badge_combat_jian")
	if bd_ic_tex != null:
		var bd_ic := _W.tex_rect(
			hrow, bd_ic_tex, Vector2(20, 20), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "HitBreakdownIcon"
		)
		bd_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bd_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var htitles := _W.vbox(hrow, 2, "", true)
	_W.wlbl(htitles, "%s → %s" % [art_label, def_name], 19, BREAKDOWN_TITLE, &"HeadingLabel", "HitBreakdownTitle")
	_W.lbl(
		htitles,
		"%.2f\u00a0s · %s %s" % [t_ms / 1000.0, _type_name(_row_dtype(r)), _tr("ui.fight.damage")],
		12,
		BREAKDOWN_SUBTITLE,
		false,
		&"",
		"HitBreakdownSubtitle"
	)
	var close_btn := _W.btn(
		hrow,
		"×",
		close_hit_breakdown,
		"HitBreakdownCloseBtn",
		&"",
		Vector2(32, 32),
		_tr("ui.fight.close_hit_breakdown_esc")
	)
	close_btn.accessibility_name = _tr("ui.fight.close_hit_breakdown")
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var csb := _W.sb(Color("#2C1C13"), Color("#8A6D3B"), 1, 3, 0, 0)
	_W.apply_btn_styles(
		close_btn,
		csb,
		_W.sb_dup(csb, Color("#3D271B"), BREAKDOWN_BRASS),
		csb,
		null,
		false,
		{"all": BREAKDOWN_TITLE},
		18
	)

	# Xuan Parchment body with 2-column structured step rows
	var bsb := _W.sb(BREAKDOWN_BODY_BG, Color.TRANSPARENT, 0, 0, 14, 10)
	bsb.corner_radius_bottom_left = 2
	bsb.corner_radius_bottom_right = 2
	bsb.content_margin_bottom = 12
	var body := _W.panel(outer_col, bsb, "HitBreakdownBody")
	var rows_box := _W.vbox(body, 6, "HitBreakdownRows")
	var add_step := func(
		desc: String,
		val: String,
		col: Color = BREAKDOWN_INK,
		fs: int = 13,
		val_col: Variant = null,
		row_name: String = ""
	) -> void:
		var line := _W.hbox(rows_box, 12, row_name)
		var vname: StringName = &"RowLabel" if row_name == "HitBreakdownTotalRow" else &""
		_W.wlbl(line, desc, fs, col, vname, "", true)
		var rv := _W.lbl(line, val, fs, val_col as Color if val_col is Color else col, false, vname)
		rv.size_flags_horizontal = Control.SIZE_SHRINK_END
		rv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var add_div := func(h: float = 1.0, col: Color = BREAKDOWN_DIVIDER) -> void: _W.rule(rows_box, col, h)
	add_step.call(_tr("ui.fight.incoming_after_offence_and_crit"), _amount(raw_in))
	add_div.call()
	add_step.call(_tr("ui.fight.stopped_by_resistance_and_block"), "−%s" % _amount(stopped))
	if has_shields:
		add_div.call()
		add_step.call(_tr("ui.fight.soaked_by_ward_shields"), "−%s" % _amount(ward_sh))
		add_div.call()
		add_step.call(_tr("ui.fight.soaked_by_the_body_shield"), "−%s" % _amount(body_sh))
	add_div.call(1.5, Color(0.541, 0.451, 0.333, 0.72))
	add_step.call(
		_tr("ui.fight.health_lost"),
		_amount(hp_lost),
		BREAKDOWN_INK,
		14,
		Color("#8F3500") if _colourblind else Color("#84191B"),
		"HitBreakdownTotalRow"
	)
	if has_drain:
		add_div.call()
		add_step.call(_tr("ui.fight.linh_luc_paid_to_the_ward_drain"), _amount(drain), BREAKDOWN_MUTED, 12)
	if def_hp >= 0.0:
		add_div.call()
		add_step.call(_tr("ui.fight.health_after_hit", {"p0": def_name}), _amount(def_hp), BREAKDOWN_MUTED, 12)
	if not has_shields:
		_W.wlbl(
			rows_box,
			_tr("ui.fight.detailed_ward_and_body_shield_splits_are_not"),
			11,
			BREAKDOWN_MUTED,
			&"",
			"HitBreakdownNote"
		)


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
	var group := ButtonGroup.new()  # the mode: a small two-part switch beside the title
	var seg := _W.hbox(title_row, 0)
	_filter_button(
		seg, "summary", _tr("ui.fight.summary"), _tr("ui.fight.one_line_per_event_repeats_fold_click_a_line"), group
	)
	_filter_button(
		seg, "full", _tr("ui.fight.full"), _tr("ui.fight.one_line_per_pulse_arts_damage_by_type_healt"), group
	)
	var flow := _W.hflow(parent, 3, 4, "LogFilterFlow")  # the filters: light chips by side and by kind
	_log_show_lbl = _W.lbl(flow, _tr("ui.fight.show"), 0, null, false, &"RowLabel")
	_log_show_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_filter_button(flow, "A", _tr("ui.fight.you"), _tr("ui.fight.show_your_lines"), null)
	_filter_button(flow, "B", _tr("ui.fight.foe"), _tr("ui.fight.show_the_foe_s_lines"), null)
	var names := {
		"damage": _tr("ui.fight.damage_2"),
		"arts": _tr("ui.fight.arts"),
		"companions": _tr("ui.fight.companions"),
		"stacks": _tr("ui.fight.stacks_2"),
		"status": _tr("ui.fight.status"),
		"feeds": _tr("ui.fight.feeds_2"),
		"qi": _tr("ui.fight.linh_luc_2")
	}
	for g in FightLog.FILTER_GROUPS:
		_filter_button(
			flow, g, str(names[g]), _tr("ui.fight.show_or_hide_lines", {"kind": str(names[g]).to_lower()}), null
		)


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
	var brass := Color("#B08D57")
	var hpad: int = 8 if mode else 5
	var rad: int = 0 if mode else 3
	var off := Color("#E6DEC8")
	var on := Color("#5E4316") if mode else Color("#4A3828")
	_W.apply_btn_styles(
		b,
		_W.sb(off, Color("#7A5C38"), 1, rad, hpad, 4),
		_W.sb(off.lightened(0.05), Color("#5E4316"), 1, rad, hpad, 4),
		_W.sb(on, brass, 1, rad, hpad, 4),
		null,
		false,
		{
			"c": Color("#4A3D2F"),
			"h": Color("#4A3D2F"),
			"f": Color("#4A3D2F"),
			"p": Color("#F4EEDB"),
			"hp": Color("#F4EEDB")
		},
		0,
		_W.sb(on.lightened(0.08), brass.lightened(0.12), 1, rad, hpad, 4)
	)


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


func _draw_callout_plate(
	side: String, font: Font, text: String, fs: int, txt_col: Color, bg_col: Color, edge_col: Color, rise: float
) -> void:
	var col_t: Dictionary = _cols[side]
	var bar: Control = col_t.hp as Control
	var lane: Control = col_t.get("callout_lane", null) as Control
	var rect := Rect2(bar.get_global_rect().position - _overlay.global_position, bar.get_global_rect().size)
	var lrect := (
		Rect2(lane.get_global_rect().position - _overlay.global_position, lane.get_global_rect().size)
		if lane != null
		else rect
	)
	var ph: float = font.get_height(fs) + 4.0
	var pw: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 16.0
	var px_raw: float = lrect.position.x if side == "B" else lrect.end.x - pw
	var min_x: float = minf(lrect.position.x, rect.position.x)
	var px: float = clampf(px_raw, min_x, maxf(min_x, maxf(lrect.end.x, rect.end.x) - pw))
	var top: float = (
		(lrect.position.y + (lrect.size.y - ph) * 0.5 - rise) if lane != null else (rect.position.y - 3.0 - rise - ph)
	)
	_plate.bg_color = bg_col
	_plate.border_color = edge_col
	_overlay.draw_style_box(_plate, Rect2(Vector2(px, top), Vector2(pw, ph)))
	draw_string_outline_on(
		font, Vector2(px + 8.0, top + (ph + font.get_ascent(fs) - font.get_descent(fs)) * 0.5), text, fs, txt_col
	)


func _draw_overlay() -> void:
	if _pb == null or _state.is_empty():
		return
	var recent_ms: float = float(_cfg.get("recent_ms", 900))
	var link_ms: float = float(_cfg.get("link_ms", 700))
	var font: Font = get_theme_default_font()
	var group_ms: float = float(_cfg.get("float_group_ms", 1000))
	var groups := {}
	for r in _state.recent:
		var kind0: String = str(r.kind)
		if kind0 != "hit" and kind0 != "tick":
			continue
		var target: String = (
			str(r.other) if (kind0 == "tick" and str(r.other) in ["A", "B"]) else FightPlayback.foe_of(str(r.side))
		)
		var gk: String = "%s|%d" % [target, int(float(r.t_ms) / group_ms)]
		var g: Dictionary = groups.get(
			gk, {"target": target, "sum": 0.0, "t": 0.0, "big": -1.0, "row": r, "hit": false}
		)
		var d: float = FightLog.dealt(r)
		g.sum = float(g.sum) + d
		g.t = maxf(float(g.t), float(r.t_ms))
		g.hit = bool(g.hit) or kind0 == "hit"
		if d > float(g.big):
			g.big = d
			g.row = r
		groups[gk] = g
	var reduced: bool = _effective_reduced_motion()
	for gk in groups:
		var g: Dictionary = groups[gk]
		if float(g.sum) > 0.0:
			continue
		var share: float = clampf((_t - float(g.t)) / recent_ms, 0.0, 1.0)
		var alpha: float = 1.0 if ended() else clampf(1.0 - maxf(0.0, share - 0.78) / 0.22, 0.0, 1.0)
		if alpha <= 0.02:
			continue
		var spec: Dictionary = _callout_spec(g, alpha)
		_draw_callout_plate(
			str(g.target),
			font,
			str(spec.text),
			int(spec.font_size),
			spec.text_color,
			spec.bg_color,
			spec.border_color,
			0.0 if (ended() or reduced) else share * 2.0
		)
	for r in _state.recent:
		var age: float = _t - float(r.t_ms)
		var kind: String = str(r.kind)
		var v: Array = Array(r.values)
		if kind == "pb_start" and v.size() > 1 and float(v[1]) > 0.0:
			var s_side: String = str(r.side)
			if _cols.has(s_side) and _cols[s_side].has("hp"):
				var share_b: float = clampf(age / recent_ms, 0.0, 1.0)
				var alpha_b: float = 1.0 if ended() else clampf(1.0 - maxf(0.0, share_b - 0.78) / 0.22, 0.0, 1.0)
				if alpha_b > 0.02:
					_draw_callout_plate(
						s_side,
						font,
						"-%s %s" % [HudReadouts.stones_text(float(v[1])), _tr("ui.fight.blood_essence")],
						14,
						Color(BLOOD_ESSENCE_COLOR, alpha_b),
						Color(CALLOUT_BG, 0.95 * alpha_b),
						Color(BLOOD_ESSENCE_COLOR, 0.95 * alpha_b),
						0.0 if (ended() or reduced) else share_b * 3.0
					)
		if kind == "feed" and age <= link_ms:
			var slots: Array = _cols[str(r.side)].slots
			var i: int = int(v[0]) if v.size() > 0 else -1
			var j: int = int(v[1]) if v.size() > 1 else -1
			if i >= 0 and j >= 0 and i < slots.size() and j < slots.size():
				var sa: Control = slots[i] as Control
				var sb_c: Control = slots[j] as Control
				if sa.size.x <= 1.0 or sb_c.size.x <= 1.0:
					continue
				var a: Vector2 = sa.get_global_rect().get_center() - _overlay.global_position
				var b: Vector2 = sb_c.get_global_rect().get_center() - _overlay.global_position
				if a.distance_to(b) < 2.0:
					continue
				var c2 := Color(0.95, 0.85, 0.4, 0.85 if reduced else (1.0 - age / link_ms))
				_overlay.draw_line(a, b, c2, 3.0)
				var dir: Vector2 = (b - a).normalized()
				_overlay.draw_line(b - dir * 14.0, b - dir * 24.0 + dir.orthogonal() * 7.0, c2, 3.0)
				_overlay.draw_line(b - dir * 14.0, b - dir * 24.0 - dir.orthogonal() * 7.0, c2, 3.0)
				draw_string_outline_on(
					font,
					b + Vector2(-16, -30),
					"−%.1f\u00a0s" % ((float(v[2]) if v.size() > 2 else 0.0) / 1000.0),
					14,
					c2
				)


## Builds the text, colours and font size for one CalloutLane damage or blocked pill.
func _callout_spec(g: Dictionary, alpha: float) -> Dictionary:
	var dealt_sum: float = float(g.sum)
	if dealt_sum > 0.0:
		var prefix: String = _tr("ui.fight.hit") if bool(g.hit) else _tr("ui.fight.tick")
		var c: Color = _hit_colour(g.row).lightened(0.18)
		c.a = alpha
		var hit_edge: Color = CB_DEBUFF if _colourblind else CALLOUT_HIT_BORDER
		return {
			"text": "%s −%s" % [prefix, HudReadouts.stones_text(dealt_sum)],
			"text_color": c,
			"bg_color": Color(CALLOUT_BG, 0.94 * alpha),
			"border_color": Color(hit_edge, 0.95 * alpha),
			"font_size": 16 if bool(g.hit) else 14
		}
	var blk_edge: Color = CB_BUFF if _colourblind else CALLOUT_BLOCKED_BORDER
	return {
		"text": _tr("ui.fight.blocked"),
		"text_color": Color(CALLOUT_BLOCKED_TEXT, alpha),
		"bg_color": Color(CALLOUT_BG, 0.94 * alpha),
		"border_color": Color(blk_edge, 0.95 * alpha),
		"font_size": 14
	}


## Draws [param text] with a 5 px dark outline on the combat callout overlay at [param at].
func draw_string_outline_on(font: Font, at: Vector2, text: String, fs: int, c: Color) -> void:
	_overlay.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0, 0, 0, c.a))
	_overlay.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)


## A hit's colour: its art's damage type (art bible 7.5), physical for a basic attack; a tick's its element.
func _hit_colour(r: Dictionary) -> Color:
	var cols: Dictionary = _cfg.get("dtype_colors", {})
	if str(r.kind) == "tick":
		return Color.from_string(
			str(_cfg.get("element_colors", {}).get(str(r.art), "#DDDDDD")), Color(0.87, 0.87, 0.87)
		)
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
	if kind == "fatigue":
		return "fatigue"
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
		return (
			CB_WARD
			if _colourblind
			else Color.from_string(str(_cfg.get("dtype_colors", {}).get("heal", "#5EE37B")), FLOAT_HEAL_COLOR)
		)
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
			"fatigue": Color("#E67A45"),
		}
		return cb_map.get(dt, Color("#F2E6D0"))
	if dt == "fatigue":
		return Color("#E07868")
	var cols: Dictionary = _cfg.get("dtype_colors", {})
	var raw_hex: String = str(cols.get(dt, _cfg.get("element_colors", {}).get(dt, "#E8DEC8")))
	var c: Color = Color.from_string(raw_hex, Color("#E8DEC8"))
	var lum: float = FightStatBar.relative_luminance(c)
	if lum < 0.36:
		var lift: float = clampf((0.36 - lum) / maxf(0.01, 0.92 - lum), 0.32, 0.68)
		c = c.lerp(Color("#FFF6E4"), lift)
		if FightStatBar.relative_luminance(c) < 0.36:
			c = c.lerp(Color("#FFF6E4"), 0.45)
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
	var seen_explicit_heal := {}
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
		if kind in ["hit", "tick", "soul", "reflect", "return", "defend", "fatigue"]:
			var dmg: float = (
				(float(r.get("hp", 0.0)) + float(r.get("body", 0.0)) + float(r.get("ward_sh", 0.0)))
				if kind == "defend"
				else FightLog.dealt(r)
			)
			var target: String = (
				str(r.get("side", ""))
				if kind in ["defend", "fatigue"]
				else (
					str(r.get("other", ""))
					if (kind in ["tick", "soul"] and str(r.get("other", "")) in ["A", "B"])
					else FightPlayback.foe_of(str(r.get("side", "A")))
				)
			)
			if dmg < 0.5 or not (target in ["A", "B"]):
				continue
			var dtype: String = _row_dtype(r)
			var is_crit_r: bool = (
				bool(r.get("crit", false))
				or bool(r.get("is_crit", false))
				or (kind == "hit" and v.size() >= 7 and float(v[6]) >= 0.5)
			)
			var art_id_r: String = str(r.get("art", "")).strip_edges()
			var rec_tier_r: int = int(_vfx_layer.recipe_for(art_id_r).get("tier", 0)) if art_id_r != "" else 0
			var target_max_hp: float = maxf(1.0, float(_pb.max_hp.get(target, 1.0)))
			var is_heavy_r: bool = is_crit_r or rec_tier_r >= 3 or (dmg / target_max_hp) >= 0.18
			var bkey: String = (
				("%s|%d" % [target, int(floor(ev_t / 1000.0))])
				if fast_budget
				else ("%s|%s|%d" % [target, dtype, int(floor(ev_t / 100.0))])
			)
			if not dmg_groups.has(bkey):
				dmg_groups[bkey] = {
					"side": target,
					"dtype": dtype,
					"amount": dmg,
					"big": dmg,
					"event_t": ev_t,
					"is_heal": false,
					"is_heavy": is_heavy_r,
					"is_crit": is_crit_r,
				}
			else:
				var g: Dictionary = dmg_groups[bkey]
				g.amount = float(g.amount) + dmg
				g.event_t = maxf(float(g.event_t), ev_t)
				g["is_heavy"] = bool(g.get("is_heavy", false)) or is_heavy_r or (float(g.amount) / target_max_hp) >= 0.18
				g["is_crit"] = bool(g.get("is_crit", false)) or is_crit_r
				if dmg > float(g.big):
					g.big = dmg
					g.dtype = dtype
		elif kind in ["heal", "heal_restored"]:
			var amt: float = float(r.get("amount", float(v[0]) if v.size() > 0 else 0.0))
			var htarget: String = (
				str(r.get("other", "")) if str(r.get("other", "")) in ["A", "B"] else str(r.get("side", ""))
			)
			if amt < 0.5 or not (htarget in ["A", "B"]):
				continue
			var hkey: String = "%s|%d" % [htarget, int(floor(ev_t / 100.0))]
			seen_explicit_heal[hkey] = true
			if not heal_groups.has(hkey):
				heal_groups[hkey] = {
					"side": htarget, "dtype": "heal", "amount": amt, "big": amt, "event_t": ev_t, "is_heal": true
				}
			else:
				var hg: Dictionary = heal_groups[hkey]
				hg.amount = float(hg.amount) + amt
				hg.event_t = maxf(float(hg.event_t), ev_t)

	# Also emit crisp green +NNN heal popups for positive HP deltas on "art"/"pulse" rows & self_heal heal_amt.
	for raw_he in Array(_state.get("heal_events", [])):
		if not (raw_he is Dictionary):
			continue
		var he: Dictionary = raw_he as Dictionary
		var he_t: float = float(he.get("t_ms", 0.0))
		var he_age: float = _t - he_t
		if he_age < -0.001 or he_age > float_ms:
			continue
		var he_kind: String = str(he.get("kind", ""))
		if he_kind in ["heal", "heal_restored"]:
			continue
		var he_side: String = str(he.get("side", ""))
		var he_amt: float = float(he.get("amount", 0.0))
		if he_amt < 1.0 or not (he_side in ["A", "B"]):
			continue
		var he_key: String = "%s|%d" % [he_side, int(floor(he_t / 100.0))]
		if seen_explicit_heal.has(he_key):
			continue
		if not heal_groups.has(he_key):
			heal_groups[he_key] = {
				"side": he_side, "dtype": "heal", "amount": he_amt, "big": he_amt, "event_t": he_t, "is_heal": true
			}
		else:
			var hg2: Dictionary = heal_groups[he_key]
			hg2.amount = float(hg2.amount) + he_amt
			hg2.event_t = maxf(float(hg2.event_t), he_t)
	var all_groups: Array = dmg_groups.values() + heal_groups.values()
	all_groups.sort_custom(
		func(a, b):
			return (
				float(a.event_t) < float(b.event_t)
				or (is_equal_approx(float(a.event_t), float(b.event_t)) and str(a.side) < str(b.side))
			)
	)
	for g in all_groups:
		var ev_t2: float = float(g.event_t)
		var p: float = clampf(clampf(_t - ev_t2, 0.0, float_ms) / float_ms, 0.0, 1.0)
		var alpha: float = clampf(1.0 - pow(p, 1.4), 0.0, 1.0)
		if alpha <= 0.01:
			continue
		var side_s: String = str(g.side)
		var dt_s: String = str(g.dtype)
		var is_h: bool = bool(g.is_heal)
		var hval: int = _deterministic_hash("%s|%d|%s|%s" % [side_s, int(round(ev_t2)), dt_s, "h" if is_h else "d"])
		var amt_val: float = float(g.amount)
		var is_heavy_v: bool = (not is_h) and bool(g.get("is_heavy", false))
		var is_crit_v: bool = (not is_h) and bool(g.get("is_crit", false))
		var base_col: Color = _float_color(dt_s, is_h)
		if is_heavy_v and not _colourblind:
			base_col = Color("#FFD670") if is_crit_v else base_col.lerp(Color("#FF6448"), 0.38)
		var pop_scale: float = 1.0
		if is_heavy_v:
			if reduced:
				pop_scale = 1.56
			elif p < 0.22:
				var k_h: float = p / 0.22
				pop_scale = lerpf(1.88, 1.58, k_h * k_h)
			else:
				pop_scale = 1.58
		else:
			if reduced:
				pop_scale = 1.0
			elif p < 0.20:
				var k_n: float = p / 0.20
				pop_scale = lerpf(1.32, 1.0, k_n * k_n)
			else:
				pop_scale = 1.0
		var bounce_dy: float = 0.0
		if not reduced:
			var rise_e: float = 1.0 - pow(1.0 - p, 2.0)
			var pop_hop: float = -sin(minf(1.0, p / 0.24) * PI) * (10.0 if is_heavy_v else 5.0)
			bounce_dy = -rise_px * rise_e + pop_hop
		var scatter_dx: float = 0.0 if reduced else (((float((hval >> 8) % 21) - 10.0) * 1.1) * minf(1.0, p * 2.2))
		out.append(
			{
				"side": side_s,
				"text": ("+%d" % int(round(amt_val))) if is_h else ("−" + HudReadouts.stones_text(amt_val) + ("!" if is_crit_v else "")),
				"color": base_col,
				"dtype": dt_s,
				"is_heal": is_h,
				"is_heavy": is_heavy_v,
				"is_crit": is_crit_v,
				"scale": pop_scale,
				"outline_size": 5 if is_heavy_v else 4,
				"dx": scatter_dx,
				"event_t": ev_t2,
				"amount": amt_val,
				"p": p,
				"dy": bounce_dy,
				"alpha": alpha,
				"x_frac": 0.25 + (float(hval % 1001) / 1000.0) * 0.50
			}
		)
	return out


## Emits a bold Song-Ming state callout (`WARD SHATTERED!`, `BLOCKED`, `REFLECT!`,
## `CLEANSED!`, `EMPOWERED!`, `KO!`) rendered cleanly in high contrast above/beside [param side]'s portrait.
func emit_state_callout(
	side: String,
	label: String,
	accent: Color = Color("#F4E5C0"),
	is_major: bool = false
) -> void:
	var s: String = side.strip_edges().to_upper()
	if not (s in ["A", "B"]) or label.strip_edges() == "" or _log_open:
		return
	var eff_accent: Color = accent
	if _colourblind:
		eff_accent = CB_WARD if label.contains("BLOCK") or label.contains("CLEANSE") else (Color("#F0E442") if is_major else Color("#F4E5C0"))
	# De-duplicate rapid identical callouts on the same side within 180 ms.
	for c in _state_callouts:
		if str(c.get("side", "")) == s and str(c.get("label", "")) == label and float(c.get("elapsed", 1.0)) < 0.18:
			c["elapsed"] = 0.0
			return
	_state_callouts.append({
		"side": s,
		"label": label,
		"accent": eff_accent,
		"is_major": is_major,
		"elapsed": 0.0,
		"duration": 1.45 if is_major else 1.05,
	})
	if _state_callouts.size() > 8:
		_state_callouts.remove_at(0)
	_float_overlay.queue_redraw()


func _step_state_callouts(delta: float) -> void:
	if _state_callouts.is_empty():
		return
	var kept: Array[Dictionary] = []
	for c in _state_callouts:
		var el: float = float(c.get("elapsed", 0.0)) + delta
		var dur: float = maxf(0.25, float(c.get("duration", 1.05)))
		c["elapsed"] = el
		if el < dur:
			kept.append(c)
	_state_callouts = kept
	_float_overlay.queue_redraw()


## Computes the vertical spawn baseline (in [member _float_overlay] local pixels) for floating
## damage/heal numbers on [param side] ("A" or "B"), anchored cleanly above the fighter's Portrait
## inside `DuelScrollPanel` so numbers never float over the Top Vitals HUD Bar or clip off-stage.
func float_number_origin_y(side: String, font_height: float = 18.0) -> float:
	var lift_px: float = 16.0 if _is_short_screen() else 24.0
	var top_ref_y: float = -1.0
	var pstage: Control = _portrait_stage_a if side == "A" else _portrait_stage_b
	if is_instance_valid(pstage) and pstage.is_inside_tree():
		var prect: Rect2 = pstage.get_global_rect()
		if prect.size.y > 1.0:
			top_ref_y = prect.position.y - _float_overlay.global_position.y
	if top_ref_y < 0.0 and _cols.has(side) and _cols[side].has("hp") and _cols[side].hp is Control:
		var hrect: Rect2 = (_cols[side].hp as Control).get_global_rect()
		if hrect.size.y > 1.0:
			top_ref_y = hrect.position.y - _float_overlay.global_position.y
	var min_y: float = font_height + 4.0
	var max_y: float = 10000.0
	var duel_rect: Rect2 = _duel_scroll.get_global_rect()
	if duel_rect.size.y > font_height + 12.0:
		var duel_top_local: float = duel_rect.position.y - _float_overlay.global_position.y
		min_y = maxf(min_y, duel_top_local + font_height + 6.0)
		max_y = maxf(min_y, duel_top_local + duel_rect.size.y - 10.0)
	if top_ref_y < 0.0:
		return clampf(maxf(font_height + 4.0, 48.0), min_y, max_y)
	return clampf(top_ref_y - lift_px, min_y, max_y)


func _draw_float_overlay() -> void:
	if _pb == null or _state.is_empty():
		return
	var items: Array[Dictionary] = compute_float_numbers()
	if items.is_empty() and _state_callouts.is_empty():
		return
	var font: Font = (
		get_theme_font(&"bold_font", &"RichTextLabel")
		if has_theme_font(&"bold_font", &"RichTextLabel")
		else get_theme_default_font()
	)
	if font == null:
		return
	var base_fs: int = 17
	var base_fh: float = font.get_height(base_fs)
	var min_y: float = base_fh + 4.0
	var duel_rect: Rect2 = _duel_scroll.get_global_rect()
	var duel_left_local: float = 8.0
	var duel_right_local: float = maxf(64.0, _float_overlay.size.x - 8.0)
	if duel_rect.size.y > base_fh + 12.0:
		min_y = maxf(min_y, (duel_rect.position.y - _float_overlay.global_position.y) + base_fh + 6.0)
	if duel_rect.size.x > 64.0:
		duel_left_local = (duel_rect.position.x - _float_overlay.global_position.x) + 8.0
		duel_right_local = (duel_rect.end.x - _float_overlay.global_position.x) - 8.0
	var placed: Dictionary = {"A": [], "B": []}
	var ink_outline := Color(0.03, 0.02, 0.01, 0.98)
	for it in items:
		var side_s: String = str(it.side)
		if not _cols.has(side_s):
			continue
		var pstage: Control = _portrait_stage_a if side_s == "A" else _portrait_stage_b
		var anchor_rect: Rect2 = (
			pstage.get_global_rect()
			if (is_instance_valid(pstage) and pstage.is_inside_tree() and pstage.size.x > 1.0)
			else ((_cols[side_s].hp as Control).get_global_rect() if _cols[side_s].has("hp") else Rect2())
		)
		var rect := Rect2(anchor_rect.position - _float_overlay.global_position, anchor_rect.size)
		if rect.size.x <= 1.0:
			continue
		var txt: String = str(it.text)
		var col: Color = it.color as Color
		var alpha: float = float(it.alpha)
		var item_scale: float = float(it.get("scale", 1.0))
		var fs_item: int = clampi(int(round(float(base_fs) * item_scale)), 14, 34)
		var fh: float = font.get_height(fs_item)
		var out_sz: int = int(it.get("outline_size", 3))
		var tw: float = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_item).x
		var inner_reach: float = 44.0 if _is_short_screen() else 64.0
		# FP-41 / UV-09: numbers lean toward the arena (inner) side, never over the outer half of the portrait;
		# when the duel-top clamp would drop them onto the portrait's top bezel, they move to the inner edge (±18 px).
		var outer_skip: float = rect.size.x * 0.38
		var span_left: float = maxf(duel_left_local, rect.position.x + (outer_skip if side_s == "A" else -inner_reach))
		var span_right: float = minf(duel_right_local, rect.end.x + (inner_reach if side_s == "A" else -outer_skip))
		var origin_y: float = float_number_origin_y(side_s, fh)
		var base_y: float = maxf(min_y, origin_y + float(it.dy))
		if base_y - fh * 0.30 > rect.position.y:
			if side_s == "A":
				span_left = maxf(duel_left_local, rect.end.x - 18.0)
				span_right = minf(duel_right_local, maxf(span_right, span_left + tw + 8.0))
			else:
				span_right = minf(duel_right_local, rect.position.x + 18.0)
				span_left = maxf(duel_left_local, minf(span_left, span_right - tw - 8.0))
		var max_x: float = maxf(span_left, span_right - tw)
		var tx: float = clampf(lerpf(span_left, span_right, float(it.x_frac)) + float(it.get("dx", 0.0)) - tw * 0.5, span_left, max_x)
		var box := Rect2(Vector2(tx - 4.0, base_y - fh), Vector2(tw + 8.0, fh + 4.0))
		var side_placed: Array = placed.get(side_s, [])
		for prev_r in side_placed:
			if box.intersects(prev_r as Rect2):
				var pr: Rect2 = prev_r as Rect2
				if pr.end.x + 6.0 <= max_x:
					tx = pr.end.x + 6.0
				elif pr.position.x - tw - 6.0 >= span_left:
					tx = pr.position.x - tw - 6.0
				else:
					base_y = maxf(min_y, base_y - (fh + 2.0))
				box = Rect2(Vector2(tx - 4.0, base_y - fh), Vector2(tw + 8.0, fh + 4.0))
		side_placed.append(box)
		placed[side_s] = side_placed
		var pos := Vector2(tx, base_y)
		_float_overlay.draw_string(
			font, pos + Vector2(1.0, 2.5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_item, Color(FLOAT_SHADOW, 0.88 * alpha)
		)
		_float_overlay.draw_string_outline(
			font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_item, out_sz, Color(ink_outline.r, ink_outline.g, ink_outline.b, ink_outline.a * alpha)
		)
		_float_overlay.draw_string(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_item, Color(col.r, col.g, col.b, alpha))

	# Bold high-contrast Song-Ming state callouts above/beside the affected portrait inside DuelScrollPanel.
	if not _state_callouts.is_empty():
		var reduced: bool = _effective_reduced_motion()
		var stack_idx := {"A": 0, "B": 0}
		for c in _state_callouts:
			var cs: String = str(c.get("side", "A"))
			var p_anchor: Control = _portrait_stage_a if cs == "A" else _portrait_stage_b
			if not is_instance_valid(p_anchor) or not p_anchor.is_inside_tree():
				continue
			var prect_g: Rect2 = p_anchor.get_global_rect()
			if prect_g.size.x <= 1.0 or prect_g.size.y <= 1.0:
				continue
			var prect := Rect2(prect_g.position - _float_overlay.global_position, prect_g.size)
			var el: float = float(c.get("elapsed", 0.0))
			var dur: float = maxf(0.25, float(c.get("duration", 1.05)))
			var p: float = clampf(el / dur, 0.0, 1.0)
			var alpha: float = clampf(minf(1.0, p / 0.12) * (1.0 - smoothstep(0.68, 1.0, p)), 0.0, 1.0)
			if alpha <= 0.01:
				continue
			var is_maj: bool = bool(c.get("is_major", false))
			var pop: float = 1.0 if reduced else (lerpf(1.36, 1.0, clampf(p / 0.18, 0.0, 1.0)) if is_maj else lerpf(1.22, 1.0, clampf(p / 0.16, 0.0, 1.0)))
			var cfs: int = clampi(int(round((22.0 if is_maj else 16.0) * pop)), 14, 32)
			var label_s: String = str(c.get("label", ""))
			var accent_c: Color = c.get("accent", Color("#F4E5C0")) as Color
			var csz: Vector2 = font.get_string_size(label_s, HORIZONTAL_ALIGNMENT_LEFT, -1, cfs)
			var cfh: float = font.get_height(cfs)
			var idx_i: int = int(stack_idx.get(cs, 0))
			stack_idx[cs] = idx_i + 1
			var drift_y: float = 0.0 if reduced else (-22.0 * p)
			var pad_x: float = 10.0 if is_maj else 8.0
			var pad_y: float = 4.0
			var cx_raw: float = prect.get_center().x - csz.x * 0.5
			var cx: float = clampf(cx_raw, duel_left_local + pad_x, maxf(duel_left_local + pad_x, duel_right_local - csz.x - pad_x))
			var cy: float = maxf(min_y + cfh * 0.5, prect.position.y + 18.0 + float(idx_i) * (cfh + 6.0) + drift_y)
			var pill := Rect2(Vector2(cx - pad_x, cy - cfh + 2.0 - pad_y), Vector2(csz.x + pad_x * 2.0, cfh + pad_y * 2.0))
			_float_overlay.draw_rect(pill, Color(0.08, 0.045, 0.03, 0.84 * alpha), true)
			_float_overlay.draw_rect(pill, Color(accent_c.r, accent_c.g, accent_c.b, 0.90 * alpha), false, 2.0 if is_maj else 1.5)
			var cpos := Vector2(cx, cy)
			_float_overlay.draw_string_outline(
				font, cpos, label_s, HORIZONTAL_ALIGNMENT_LEFT, -1, cfs, 4, Color(ink_outline.r, ink_outline.g, ink_outline.b, ink_outline.a * alpha)
			)
			_float_overlay.draw_string(font, cpos, label_s, HORIZONTAL_ALIGNMENT_LEFT, -1, cfs, Color(accent_c.r, accent_c.g, accent_c.b, alpha))


# --- Building ---------------------------------------------------------------------------------------------------------


func _column_shell(parent: Control, bay_name: String = "") -> Dictionary:
	var frame := PanelContainer.new()  # a carved frame over the wood board (art bible 7.10)
	if bay_name != "":
		frame.name = bay_name
	frame.theme_type_variation = &"BoardPanel"
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.size_flags_stretch_ratio = 1.0
	parent.add_child(frame)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.add_child(box)
	return {"frame": frame, "box": box, "slots": []}


func _is_short_screen() -> bool:
	var h: float = size.y if size.y > 0.0 else (get_viewport_rect().size.y if is_inside_tree() else 0.0)
	# Headless default 1152x648 or 0x0 dummy viewports default to desktop (1080p); real game floor is 1280x720.
	return h >= 700.0 and h < float(_cfg.get("band_stack_min_h", 900))


func _portrait_size() -> Vector2:
	return PORTRAIT_SIZE_720 if _is_short_screen() else PORTRAIT_SIZE_1080


func _chip_px() -> int:
	if _is_short_screen():
		return int(_cfg.get("chip_px_short", 26))
	return int(_cfg.get("chip_px", 32))


func _clamp_root_vbox() -> void:
	if _root_vbox == null or not is_instance_valid(_root_vbox):
		return
	var short: bool = _is_short_screen()
	var mx: float = 10.0 if short else 12.0
	var my: float = 8.0 if short else 10.0
	var vp: Vector2 = size if (size.x > 0.0 and size.y > 0.0) else (get_viewport_rect().size if is_inside_tree() else Vector2.ZERO)
	_root_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_vbox.offset_left = mx
	_root_vbox.offset_right = -mx
	_root_vbox.offset_top = my
	_root_vbox.offset_bottom = -my
	if _root_vbox.is_inside_tree() and _root_vbox.is_node_ready() and vp.x > mx * 2.0 and vp.y > my * 2.0:
		_root_vbox.set_deferred(&"size", Vector2(vp.x - mx * 2.0, vp.y - my * 2.0))


func _ready() -> void:
	_on_resized()


func _on_resized() -> void:
	var psz: Vector2 = _portrait_size()
	if is_instance_valid(_portrait_stage_a):
		_portrait_stage_a.custom_minimum_size = psz
	if is_instance_valid(_portrait_stage_b):
		_portrait_stage_b.custom_minimum_size = psz
	_apply_unit_frame_responsive()
	_clamp_root_vbox()
	_layout_ward_barriers()
	_layout_log_drawer()
	if _breakdown_open:
		_position_hit_breakdown()
	if _prep_open:
		_center_fight_prep_overlay()
	_overlay.queue_redraw()
	_float_overlay.queue_redraw()


func _sync_bay_frame_padding() -> void:
	var compact_off: bool = _is_short_screen() and not _show_formation_diagram
	for side in ["A", "B"]:
		var frame: PanelContainer = _cols.get(side, {}).get("frame", null) as PanelContainer
		if frame == null or not is_instance_valid(frame):
			continue
		if compact_off:
			frame.remove_theme_stylebox_override(&"panel")
			var base_sb: StyleBox = frame.get_theme_stylebox(&"panel")
			if base_sb != null:
				var tight_sb: StyleBox = base_sb.duplicate()
				tight_sb.content_margin_top = 8.0
				tight_sb.content_margin_bottom = 8.0
				frame.add_theme_stylebox_override(&"panel", tight_sb)
		else:
			frame.remove_theme_stylebox_override(&"panel")


func _sync_layout_ratios() -> void:
	var short: bool = _is_short_screen()
	if _show_formation_diagram:
		_duel_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_duel_scroll.size_flags_stretch_ratio = 1.04 if short else 1.08
		_build_engine_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_build_engine_row.size_flags_stretch_ratio = 1.0
	else:
		_duel_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_duel_scroll.size_flags_stretch_ratio = 1.0
		_build_engine_row.size_flags_vertical = Control.SIZE_FILL
	_sync_bay_frame_padding()


func _layout_log_drawer() -> void:
	if _log_window == null or not is_instance_valid(_log_window):
		return
	var vp: Vector2 = size if (size.x > 0.0 and size.y > 0.0) else (get_viewport_rect().size if is_inside_tree() else Vector2(1920.0, 1080.0))
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	var short: bool = _is_short_screen()
	# ~740 px at 1080p fits LogFilterFlow in 1 row; ~460 px at 720p wraps cleanly into 2 balanced rows.
	var win_w: float = clampf(vp.x * 0.36, 430.0, 468.0) if (short or vp.x < 1500.0) else clampf(vp.x * 0.40, 700.0, 780.0)
	var win_h: float = clampf(roundf(vp.y * 0.78), 380.0, maxf(380.0, vp.y - 96.0))
	var margin_x: float = roundf((vp.x - win_w) * 0.5)
	var margin_y: float = roundf((vp.y - win_h) * 0.5)
	_log_window.set_anchors_preset(Control.PRESET_FULL_RECT)
	_log_window.custom_minimum_size = Vector2.ZERO
	_log_window.offset_left = margin_x
	_log_window.offset_right = -margin_x
	_log_window.offset_top = margin_y
	_log_window.offset_bottom = -margin_y


func _sync_log_drawer_btn() -> void:
	if not is_instance_valid(_log_drawer_btn):
		return
	var has_indicator: bool = (ended() or not _art_filter.is_empty()) and not _log_open
	var base_txt: String = "%s (L)" % _tr("ui.fight.open_log")
	_log_drawer_btn.text = ("● " + base_txt) if has_indicator else base_txt
	_log_drawer_btn.accessibility_name = _tr("ui.fight.open_log_tip")
	_log_drawer_btn.set_pressed_no_signal(_log_open)
	var bg_col: Color = Color("#5E3E16") if _log_open else (Color("#3C2416") if has_indicator else Color("#24160F"))
	var rim_col: Color = Color("#F2DC9B") if _log_open else (Color("#E88A78") if has_indicator else Color("#C9A25A"))
	var sb := _W.sb(bg_col, rim_col, 2 if (_log_open or has_indicator) else 1, 4, 10, 4)
	var hov := _W.sb_dup(sb, sb.bg_color.lightened(0.10), Color("#F2DC9B"))
	_W.apply_btn_styles(
		_log_drawer_btn,
		sb,
		hov,
		sb,
		null,
		false,
		{"all": Color("#FFF6E0") if _log_open else Color("#F4E5C0")},
		13,
		hov
	)


static func _region_tint_for(region_id: String) -> Color:
	var rk: String = region_id.strip_edges().to_lower()
	if rk == "":
		return Color("#261B14")
	for pair in [
		[["north", "bac", "ice", "frost", "snow", "bang", "tuyet"], Color("#1D2838")],
		[["south", "nam", "fire", "flame", "hoa", "viem", "volcan"], Color("#341E16")],
		[["east", "dong", "wood", "forest", "jade", "moc", "lam", "thanh"], Color("#1A2B22")],
		[["west", "tay", "gold", "metal", "desert", "kim", "sa"], Color("#2E2418")],
		[["sea", "water", "lake", "river", "hai", "thuy", "giang"], Color("#192634")],
		[["shadow", "dark", "ghost", "ma", "am", "u"], Color("#241C2B")],
	]:
		for kw in pair[0]:
			if rk.contains(kw):
				return pair[1]
	var h: int = _deterministic_hash(rk)
	var palette := [Color("#261B14"), Color("#1E242B"), Color("#24291E"), Color("#2B211A"), Color("#221E2A")]
	return palette[h % palette.size()]


func _choose_arena_backdrop_path(is_trib: bool) -> String:
	if is_trib or _is_blind_fight():
		return ARENA_BACKDROP_TRIBULATION
	var sit: String = _situation.text.strip_edges().to_lower()
	var ending: String = str(_fight.get("ending", "")).strip_edges().to_lower()
	if (
		sit.contains("practice")
		or sit.contains("sect")
		or sit.contains("spar")
		or sit.contains("duel")
		or sit.contains("tournament")
		or sit.contains("courtyard")
		or ending == "practice"
	):
		return ARENA_BACKDROP_SECT
	return ARENA_BACKDROP_PINE


func _update_duel_backdrop() -> void:
	_sync_tribulation_boss_themes()
	if _backdrop_mat == null:
		return
	var reduced: bool = _effective_reduced_motion()
	var wave: int = int(_fight.get("tribulation_wave", _fight.get("wave", 0)))
	var is_trib: bool = bool(_fight.get("is_tribulation", false)) or wave > 0
	if is_trib:
		_backdrop_mode = "tribulation"
		_place_backdrop.texture = _backdrop_white_tex
		_place_backdrop.stretch_mode = TextureRect.STRETCH_SCALE
		_backdrop_mat.set_shader_parameter("is_tribulation", true)
		_backdrop_mat.set_shader_parameter("use_texture", false)
		_backdrop_mat.set_shader_parameter("reduced_motion", reduced)
		var trib_bid: String = _tribulation_boss_id_for_side("B")
		if trib_bid == "":
			trib_bid = _tribulation_boss_id_for_side("A")
		var trib_theme: Dictionary = _vfx_layer.tribulation_boss_theme(trib_bid) if (_vfx_layer != null and trib_bid != "") else {}
		if not trib_theme.is_empty():
			_backdrop_mat.set_shader_parameter("trib_primary_color", trib_theme.get("backdrop_primary", Color(0.56, 0.36, 0.88, 1.0)))
			_backdrop_mat.set_shader_parameter("trib_shadow_color", trib_theme.get("backdrop_shadow", Color(0.08, 0.05, 0.16, 1.0)))
		else:
			_backdrop_mat.set_shader_parameter("trib_primary_color", Color(0.56, 0.36, 0.88, 1.0))
			_backdrop_mat.set_shader_parameter("trib_shadow_color", Color(0.08, 0.05, 0.16, 1.0))
		var arena_trib_tex: Texture2D = _load_texture(ARENA_BACKDROP_TRIBULATION)
		_arena_backdrop.texture = arena_trib_tex
		_arena_backdrop.visible = arena_trib_tex != null
		return
	var cid: int = int(_fight.get("place_continent_id", -1))
	var ptex: Texture2D = PortraitPicker.place_painting(cid) if cid >= 0 else null
	if ptex != null:
		_backdrop_mode = "place"
		_place_backdrop.texture = ptex
		_place_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_backdrop_mat.set_shader_parameter("is_tribulation", false)
		_backdrop_mat.set_shader_parameter("use_texture", true)
		_backdrop_mat.set_shader_parameter("reduced_motion", reduced)
		_arena_backdrop.texture = null
		_arena_backdrop.visible = false
		return
	_backdrop_mode = "wash"
	_place_backdrop.texture = _backdrop_white_tex
	_place_backdrop.stretch_mode = TextureRect.STRETCH_SCALE
	_backdrop_mat.set_shader_parameter("is_tribulation", false)
	_backdrop_mat.set_shader_parameter("use_texture", false)
	_backdrop_mat.set_shader_parameter("region_tint", _region_tint_for(str(_fight.get("region_id", ""))))
	_backdrop_mat.set_shader_parameter("reduced_motion", reduced)
	var arena_tex: Texture2D = _load_texture(_choose_arena_backdrop_path(false))
	_arena_backdrop.texture = arena_tex
	_arena_backdrop.visible = arena_tex != null


func _sync_arena_weather() -> void:
	if _vfx_layer == null:
		return
	if _is_tribulation_fight():
		_vfx_layer.set_arena_weather("none")
		return
	var scores := {
		"snow": 0,
		"rain": 0,
		"embers": 0,
		"sword_motes": 0,
		"mist": 0,
	}
	for side_k in ["a", "b"]:
		var info_v: Variant = _fight.get(side_k, {})
		if not (info_v is Dictionary):
			continue
		var info: Dictionary = info_v as Dictionary
		var hay: String = (
			"%s %s %s %s" % [
				str(info.get("sect", "")),
				str(info.get("sect_name", "")),
				str(info.get("roots", "")),
				str(info.get("name", "")),
			]
		).to_lower()
		if hay.contains("băng") or hay.contains("bang tam") or hay.contains("ice") or hay.contains("frost"):
			scores["snow"] += 3
		if hay.contains("thính vũ") or hay.contains("thủy") or hay.contains("phong") or hay.contains("water") or hay.contains("wind"):
			scores["rain"] += 3
		if hay.contains("phượng minh") or hay.contains("hỏa") or hay.contains("fire") or hay.contains("flame"):
			scores["embers"] += 3
		if hay.contains("thiên xu") or hay.contains("kiếm") or hay.contains("kim") or hay.contains("metal") or hay.contains("sword"):
			scores["sword_motes"] += 3
		if hay.contains("tùng đào") or hay.contains("thúy vi") or hay.contains("mộc") or hay.contains("thổ") or hay.contains("wood") or hay.contains("earth"):
			scores["mist"] += 2
		for raw_a in Array(info.get("arts", [])):
			if not (raw_a is Dictionary):
				continue
			var ad: Dictionary = raw_a as Dictionary
			var el: String = str(ad.get("element", ad.get("dtype", ""))).strip_edges().to_lower()
			var aid: String = str(ad.get("id", "")).strip_edges().to_lower()
			if el in ["ice", "bang", "cold"] or aid.contains("ice") or aid.contains("frost") or aid.contains("snow"):
				scores["snow"] += 2
			elif el in ["water", "thuy", "wind", "phong"]:
				scores["rain"] += 2
			elif el in ["fire", "hoa"]:
				scores["embers"] += 2
			elif el in ["metal", "kim"] or aid.contains("sword") or aid.contains("blade"):
				scores["sword_motes"] += 2
			elif el in ["wood", "moc", "earth", "tho"]:
				scores["mist"] += 1
	var best_k: String = "mist"
	var best_v: int = 0
	for k in ["snow", "rain", "embers", "sword_motes", "mist"]:
		var sc: int = int(scores[k])
		if sc > best_v:
			best_v = sc
			best_k = k
	_vfx_layer.set_arena_weather(best_k)


## Updates the Top Vitals HUD Bar, Duel Scroll portraits, margins, and lower tray sizing when the viewport crosses 1080p <-> 720p.
func _apply_unit_frame_responsive() -> void:
	var short: bool = _is_short_screen()
	var psz: Vector2 = _portrait_size()
	var inner_psz := Vector2(maxf(0.0, psz.x - 4.0), maxf(0.0, psz.y - 4.0))
	var hp_h: int = 18 if short else 22
	var sub_h: int = 14 if short else 16
	var cpx: int = _chip_px()
	var csep: int = 4 if short else 6
	var epx: int = 28 if short else 36

	if _root_vbox != null:
		_root_vbox.add_theme_constant_override("separation", 4 if short else 6)
		_clamp_root_vbox()
	if _header_strip != null:
		_header_strip.custom_minimum_size = Vector2(0, 42 if short else 50)
	if _playback_strip != null:
		_playback_strip.custom_minimum_size = Vector2(0, 42 if short else 50)
	_vitals_hud_bar.add_theme_stylebox_override(&"panel", _W.sb(VITALS_HUD_BG, VITALS_HUD_RIM, 1, 3, 4 if short else 6, 1 if short else 2))
	_vitals_hud_row.add_theme_constant_override("separation", 6 if short else 8)
	_vitals_divider.custom_minimum_size = Vector2(VITALS_DIVIDER_W_720 if short else VITALS_DIVIDER_W_1080, 28.0 if short else 34.0)
	_vitals_divider_lbl.add_theme_font_size_override("font_size", 12 if short else 14)
	_duel_margins.add_theme_constant_override("margin_left", DUEL_MARGIN_H_720 if short else DUEL_MARGIN_H_1080)
	_duel_margins.add_theme_constant_override("margin_right", DUEL_MARGIN_H_720 if short else DUEL_MARGIN_H_1080)
	_duel_margins.add_theme_constant_override("margin_top", DUEL_MARGIN_TOP_720 if short else DUEL_MARGIN_TOP_1080)
	_duel_margins.add_theme_constant_override("margin_bottom", 8 if short else 12)
	_duel_content.add_theme_constant_override("separation", 4 if short else 6)
	_portrait_col_a.add_theme_constant_override("separation", FIGHTER_BAY_SEP_720 if short else FIGHTER_BAY_SEP_1080)
	_portrait_col_b.add_theme_constant_override("separation", FIGHTER_BAY_SEP_720 if short else FIGHTER_BAY_SEP_1080)
	_build_engine_row.add_theme_constant_override("separation", 8 if short else 12)
	_sync_layout_ratios()
	_layout_ward_barriers()
	_layout_ward_barriers.call_deferred()

	for stage in [_portrait_stage_a, _portrait_stage_b]:
		stage.custom_minimum_size = psz

	for side in ["A", "B"]:
		var col: Dictionary = _cols.get(side, {})
		if not col.has("portrait_wrap"):
			continue
		var bay_sep: int = FIGHTER_BAY_SEP_720 if short else FIGHTER_BAY_SEP_1080
		for sp in [["header_row", bay_sep], ["unit_info", 1 if short else 2]]:
			if col.get(sp[0]) is BoxContainer:
				(col[sp[0]] as BoxContainer).add_theme_constant_override("separation", sp[1])
		if col.get("unit_scrim") is PanelContainer:
			(col.unit_scrim as PanelContainer).add_theme_stylebox_override(
				&"panel", _W.sb(UNIT_SCRIM_BG, UNIT_SCRIM_RIM, 1, 4, 6 if short else 8, 1 if short else 2)
			)
		var sh_val: int = 13 if short else 16
		for sz in [
			["portrait_wrap", psz],
			["portrait", psz],
			["unit_scrim", Vector2.ZERO],
			["callout_lane", Vector2(84.0 if short else 110.0, 16.0 if short else 18.0)],
			["hp", Vector2(0, hp_h)],
			["soul", Vector2(0, sh_val)],
			["qi", Vector2(0, sub_h)]
		]:
			if col.get(sz[0]) is Control:
				(col[sz[0]] as Control).custom_minimum_size = sz[1]
		if col.get("telegraph_row") is Control:
			(col.telegraph_row as Control).set_meta(&"telegraph_sig", "")
		var port_frame: Control = col.get("portrait") as Control
		if port_frame != null and port_frame.get_child_count() > 0:
			var art_child: Control = port_frame.get_child(0) as Control
			if art_child != null:
				art_child.custom_minimum_size = inner_psz
		var sidekick_anc: Control = _sidekick_a if side == "A" else _sidekick_b
		if sidekick_anc.visible and sidekick_anc.get_child_count() > 0:
			var srow: Control = sidekick_anc.get_child(0) as Control
			if srow != null:
				for emb in srow.get_children():
					if emb is Control:
						(emb as Control).custom_minimum_size = Vector2(epx, epx)
		var nm_lbl: Label = col.get("name_lbl") as Label
		if nm_lbl != null:
			nm_lbl.add_theme_font_size_override("font_size", 14 if short else 16)
		var sub_lbl: Label = col.get("subtitle_lbl") as Label
		if sub_lbl != null:
			sub_lbl.add_theme_font_size_override("font_size", 11 if short else 12)
		if col.get("down") is Label:
			(col.down as Label).add_theme_font_size_override("font_size", 12 if short else 14)
		if col.get("defeated_seal") is Label:
			(col.defeated_seal as Label).add_theme_font_size_override("font_size", 12 if short else 14)
		var body_b: FightStatBar = col.get("body") as FightStatBar
		var ward_b: FightStatBar = col.get("ward") as FightStatBar
		var both_sh: bool = body_b != null and ward_b != null and body_b.visible and ward_b.visible
		for sb_spec in [
			[body_b, "ui.fight.body", "ui.fight.body_shield"], [ward_b, "ui.fight.ward", "ui.fight.ward_shield"]
		]:
			var sb_bar: FightStatBar = sb_spec[0]
			if sb_bar != null:
				sb_bar.custom_minimum_size = Vector2(0, sub_h)
				sb_bar.title = _tr(sb_spec[1] if both_sh else sb_spec[2])
				sb_bar.note = "" if (both_sh or short) else _tr("ui.fight.start")
				sb_bar.queue_redraw()
		for pk_sep in ["pair1", "pair2", "pair3"]:
			if col.get(pk_sep) is BoxContainer:
				(col[pk_sep] as BoxContainer).add_theme_constant_override("separation", 3 if short else 4)
		if col.get("key_numbers") is HBoxContainer:
			var kn_box: HBoxContainer = col.key_numbers as HBoxContainer
			kn_box.add_theme_constant_override("separation", 2 if short else 3)
			kn_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL if short else Control.SIZE_FILL
			kn_box.size_flags_stretch_ratio = 1.35 if short else 1.0
			for kt in kn_box.get_children():
				if kt is Control:
					(kt as Control).custom_minimum_size = Vector2.ZERO if short else Vector2(68, 0)
		for pair_k in [["buffs", "buffs_title"], ["debuffs", "debuffs_title"], ["status", "status_title"]]:
			var flow_c: HFlowContainer = col.get(pair_k[0]) as HFlowContainer
			if flow_c != null:
				flow_c.add_theme_constant_override("h_separation", csep)
				flow_c.add_theme_constant_override("v_separation", csep)
				flow_c.custom_minimum_size = Vector2(0, float(cpx + FightChip.COUNT_BAND_H))
				for ch in flow_c.get_children():
					if ch is FightChip:
						var fc_ch: FightChip = ch as FightChip
						fc_ch.fit_size(cpx)
						if short and fc_ch.icon == null:
							fc_ch.custom_minimum_size.x = minf(fc_ch.custom_minimum_size.x, 116.0)
						fc_ch.queue_redraw()
			var t_lbl: Label = col.get(pair_k[1]) as Label
			if t_lbl != null:
				if short:
					t_lbl.add_theme_font_size_override("font_size", 11)
				elif t_lbl.has_theme_font_size_override("font_size"):
					t_lbl.remove_theme_font_size_override("font_size")
		var ft_lbl: Label = col.get("form_title") as Label
		if ft_lbl != null:
			var ft_txt: String = str(col.get("form_title_compact" if short else "form_title_full", ft_lbl.text))
			if ft_txt != "":
				ft_lbl.text = ft_txt
			if short:
				ft_lbl.add_theme_font_size_override("font_size", 11)
			elif ft_lbl.has_theme_font_size_override("font_size"):
				ft_lbl.remove_theme_font_size_override("font_size")
		if _pb != null and not _state.is_empty() and _fight.has("a") and _fight.has("b"):
			var f_side: String = FightPlayback.foe_of(side)
			var info_s: Dictionary = _fight.a if side == "A" else _fight.b
			var foe_s: Dictionary = _fight.a if f_side == "A" else _fight.b
			_render_hud_telegraphs(side, col, info_s, _state.sides[side], foe_s, _state.sides[f_side])


## Builds [param side]'s fighting-game Top Vitals HUD panel (`UnitInfoScrim` in `VitalsHostA/B`),
## unobstructed Duel Scroll portrait stage (`PortraitStage` + `SidekickAnchor` only), and bottom
## Build Engine bay (outer-mirrored FormationBoard + LowerTraysScroll, or compact Diagram: Off).
func _build_column(side: String, info: Dictionary) -> void:
	var col: Dictionary = _cols[side]
	var box: VBoxContainer = col.box
	_W.clear(box)
	var mirror: bool = side == "B"
	var short: bool = _is_short_screen()
	var psz: Vector2 = _portrait_size()
	var hp_h: int = 18 if short else 22
	var sub_h: int = 14 if short else 16

	# --- A. Duel Scroll Fighter Bay (PortraitStage + SidekickAnchor ONLY -> wide open Clash Stage) ---
	var fighter_bay: HBoxContainer = _fighter_bay_b if mirror else _fighter_bay_a
	var portrait_col: VBoxContainer = _portrait_col_b if mirror else _portrait_col_a
	var portrait_stage: Control = _portrait_stage_b if mirror else _portrait_stage_a
	var portrait_anchor: Control = _portrait_b if mirror else _portrait_a
	var sidekick_anchor: VBoxContainer = _sidekick_b if mirror else _sidekick_a
	var vitals_host: VBoxContainer = _vitals_host_b if mirror else _vitals_host_a
	fighter_bay.add_theme_constant_override("separation", FIGHTER_BAY_SEP_720 if short else FIGHTER_BAY_SEP_1080)
	fighter_bay.alignment = BoxContainer.ALIGNMENT_END if mirror else BoxContainer.ALIGNMENT_BEGIN
	portrait_col.add_theme_constant_override("separation", FIGHTER_BAY_SEP_720 if short else FIGHTER_BAY_SEP_1080)
	# Cleanly free previous UnitInfoScrim children of VitalsHostA/B (zero orphans on rebuild)
	_W.clear(vitals_host)
	# Preserve persistent PortraitCol/PortraitStage/SidekickAnchor; free any stray children in fighter_bay
	for ch in fighter_bay.get_children():
		if ch != portrait_col:
			fighter_bay.remove_child(ch)
			ch.queue_free()
	var keep_status_auras: Array = []
	var keep_juice_rims: Array = []
	for pch in portrait_anchor.get_children():
		var pname: String = str(pch.name)
		if pname.begins_with("StatusAura_"):
			keep_status_auras.append(pch)
		elif pname.begins_with("PortraitJuiceRim_"):
			keep_juice_rims.append(pch)
	_W.clear(portrait_anchor, keep_status_auras + keep_juice_rims)
	portrait_stage.custom_minimum_size = psz
	col.header_row = fighter_bay
	col.sidekick_anchor = sidekick_anchor
	var prev_tw: Variant = col.get("_phase_tween", null)
	if prev_tw is Tween and (prev_tw as Tween).is_valid():
		(prev_tw as Tween).kill()
	col.erase("_phase_tween")

	var p_info: Dictionary = Dictionary(info.get("portrait", {})).duplicate()
	if side == "B" and p_info.is_empty() and bool(_fight.get("is_tribulation", false)):
		var fb_boss_id: String = str(_fight.get("boss_id", "")).strip_edges()
		if fb_boss_id != "":
			p_info = {"tribulation": fb_boss_id, "phase": 1}
	var ptex: Texture2D = PortraitPicker.texture_for(p_info)
	var portrait_wrap := Control.new()
	portrait_wrap.name = "PortraitWrap"
	portrait_wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
	_W.ctl(
		portrait_wrap,
		{
			"min": psz,
			"sfh": Control.SIZE_SHRINK_CENTER,
			"sfv": Control.SIZE_SHRINK_CENTER,
			"fm": Control.FOCUS_ALL,
			"mf": Control.MOUSE_FILTER_STOP,
			"a11y": "%s — %s" % [str(info.name), _tr("ui.fight.fighter_dossier")]
		}
	)
	var portrait: PanelContainer = _make_portrait_frame(
		side, ptex, psz, str(info.name), _resolve_fighter_realm_index(info)
	)
	portrait_wrap.add_child(portrait)

	var ring_overlay := Control.new()
	ring_overlay.name = "PortraitRingOverlay"
	ring_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring_overlay.draw.connect(_draw_portrait_ring.bind(portrait_wrap, ring_overlay))
	portrait_wrap.add_child(ring_overlay)
	portrait_wrap.mouse_entered.connect(
		func():
			portrait_wrap.set_meta(&"hover_portrait", true)
			ring_overlay.queue_redraw()
	)
	portrait_wrap.mouse_exited.connect(
		func():
			portrait_wrap.set_meta(&"hover_portrait", false)
			ring_overlay.queue_redraw()
	)
	portrait_wrap.focus_entered.connect(ring_overlay.queue_redraw)
	portrait_wrap.focus_exited.connect(ring_overlay.queue_redraw)

	var down_pill := _W.panel(
		portrait_wrap,
		_W.sb(DEFEATED_SEAL_BG, DEFEATED_SEAL_RIM, 2, 4, 12, 3, 6, Color(0.03, 0.01, 0.01, 0.65)),
		"DownPill"
	)
	down_pill.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	down_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	down_pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
	down_pill.offset_bottom = -6.0
	_W.ctl(down_pill, {"mf": Control.MOUSE_FILTER_IGNORE, "vis": false})
	col.down_pill = down_pill
	col.down = _W.lbl(down_pill, "", 12 if short else 14, Color("#F6E7C3"), false, &"HeadingLabel")
	col.down.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.down.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.down.visible = false
	col.defeated_seal = _W.lbl(
		down_pill, "", 12 if short else 14, Color("#F6E7C3"), false, &"HeadingLabel", "DefeatedSealLabel"
	)
	col.defeated_seal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.defeated_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_anchor.add_child(portrait_wrap)
	for aura_node in keep_status_auras:
		if is_instance_valid(aura_node) and aura_node.get_parent() == portrait_anchor:
			portrait_anchor.move_child(aura_node, portrait_anchor.get_child_count() - 1)
	for rim_node in keep_juice_rims:
		if is_instance_valid(rim_node) and rim_node.get_parent() == portrait_anchor:
			portrait_anchor.move_child(rim_node, portrait_anchor.get_child_count() - 1)

	_build_sidekick_emblems(side, sidekick_anchor, info, mirror, short)

	# --- A2. Fighting-Game Top Vitals HUD Bar (`UnitInfoScrim` inside `VitalsHostA` / `VitalsHostB`) ---
	var unit_scrim := PanelContainer.new()
	unit_scrim.name = "UnitInfoScrim"
	unit_scrim.custom_minimum_size = Vector2.ZERO
	unit_scrim.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	unit_scrim.size_flags_vertical = Control.SIZE_EXPAND_FILL
	unit_scrim.mouse_filter = Control.MOUSE_FILTER_PASS
	unit_scrim.add_theme_stylebox_override(&"panel", _W.sb(UNIT_SCRIM_BG, UNIT_SCRIM_RIM, 1, 4, 6 if short else 8, 1 if short else 2))
	unit_scrim.item_rect_changed.connect(_layout_ward_barriers)
	var unit_info := _W.vbox(unit_scrim, 1 if short else 2, "UnitInfoVBox", true)
	unit_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	unit_info.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	# Row 1: Name + Realm/Roots subtitle + CalloutLane on one crisp horizontal line
	var name_row := _W.hbox(unit_info, 6, "NameCalloutRow")
	name_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var names := _W.vbox(null, 0, "FighterNames")
	names.size_flags_horizontal = Control.SIZE_SHRINK_END if mirror else Control.SIZE_SHRINK_BEGIN
	names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var full_nm: String = str(info.name) + ("  " + _tr("ui.fight.you_2") if side == "A" else "")
	var nm := _W.lbl(
		names,
		full_nm,
		14 if short else 16,
		_side_colour(side),
		false,
		&"WoodHeading",
		"FighterNameLabel"
	)
	_W.ctl(
		nm,
		{"halign": HORIZONTAL_ALIGNMENT_RIGHT if mirror else HORIZONTAL_ALIGNMENT_LEFT, "mf": Control.MOUSE_FILTER_STOP}
	)
	if full_nm.length() > 26:
		nm.clip_text = true
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nm.custom_minimum_size = Vector2(180.0 if short else 240.0, 0.0)
	nm.mouse_entered.connect(
		func():
			portrait_wrap.set_meta(&"hover_name", true)
			ring_overlay.queue_redraw()
	)
	nm.mouse_exited.connect(
		func():
			portrait_wrap.set_meta(&"hover_name", false)
			ring_overlay.queue_redraw()
	)

	var realm_raw_s: String = str(info.get("realm", "")).strip_edges()
	var realm_s: String = Loc.en_realm(realm_raw_s, _loc())
	var roots_s: String = str(info.get("roots", "")).strip_edges()
	var realm_tex: Texture2D = UiSymbols.realm_tex(int(info.get("realm_index", 0))) if info.has("realm_index") else null
	if realm_tex == null and realm_raw_s != "":
		realm_tex = UiSymbols.tex("realm:" + realm_raw_s, _colourblind)
	var realm_crest: Control = _make_hud_realm_medallion(realm_tex, 20.0 if short else 24.0) if realm_tex != null else null
	var primary_way: Dictionary = _resolve_side_primary_way(info)
	var way_badge: PanelContainer = null
	if not primary_way.is_empty():
		way_badge = Illustrated.dao_way_badge(primary_way, 22.0 if short else 24.0, _gd)
		way_badge.name = "FighterDaoWayBadge"
		way_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		way_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var subtitle_strip := HBoxContainer.new()
	subtitle_strip.name = "FighterSubtitleStrip"
	subtitle_strip.add_theme_constant_override("separation", 5)
	subtitle_strip.alignment = BoxContainer.ALIGNMENT_END if mirror else BoxContainer.ALIGNMENT_BEGIN
	subtitle_strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	subtitle_strip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	subtitle_strip.size_flags_stretch_ratio = 1.0
	subtitle_strip.clip_contents = true
	subtitle_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var subtitle_lbl := Label.new()
	subtitle_lbl.name = "FighterSubtitleLabel"
	subtitle_lbl.text = realm_s
	subtitle_lbl.visible = realm_s != ""
	subtitle_lbl.clip_text = true
	subtitle_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	subtitle_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if mirror else HORIZONTAL_ALIGNMENT_LEFT
	subtitle_lbl.size_flags_horizontal = Control.SIZE_SHRINK_END if mirror else Control.SIZE_SHRINK_BEGIN
	subtitle_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	subtitle_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	subtitle_lbl.add_theme_font_size_override("font_size", 11 if short else 12)
	subtitle_lbl.add_theme_color_override("font_color", Color("#D8CFC0", 0.88))

	var root_chips: Array[Dictionary] = _extract_root_emblems(info, roots_s)
	var roots_box: HBoxContainer = null
	if not root_chips.is_empty():
		roots_box = HBoxContainer.new()
		roots_box.name = "FighterRootsEmblems"
		roots_box.add_theme_constant_override("separation", 5)
		roots_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		roots_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for rc in root_chips:
			var chip_h := HBoxContainer.new()
			chip_h.add_theme_constant_override("separation", 2)
			chip_h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			chip_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var etex: Texture2D = UiSymbols.tex("elem:" + str(rc.id), _colourblind)
			if etex != null:
				var etr := _W.tex_rect(chip_h, etex, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
				etr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				etr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var val_s: String = str(rc.val)
			if val_s != "":
				var vl := _W.lbl(chip_h, val_s, 11 if short else 12, Color("#EFE3C8", 0.92))
				vl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				vl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			roots_box.add_child(chip_h)
	if root_chips.is_empty() and roots_s != "":
		subtitle_lbl.text = (realm_s + " · " + roots_s) if realm_s != "" else roots_s
		subtitle_lbl.visible = true
		subtitle_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if mirror:
		if roots_box != null:
			subtitle_strip.add_child(roots_box)
		subtitle_strip.add_child(subtitle_lbl)
	else:
		subtitle_strip.add_child(subtitle_lbl)
		if roots_box != null:
			subtitle_strip.add_child(roots_box)
	subtitle_strip.visible = subtitle_lbl.visible or roots_box != null

	var callout_lane := Control.new()
	callout_lane.name = "CalloutLane"
	_W.ctl(
		callout_lane,
		{
			"sfh": Control.SIZE_EXPAND_FILL,
			"sfv": Control.SIZE_SHRINK_CENTER,
			"min": Vector2(84.0 if short else 110.0, 16.0 if short else 18.0),
			"mf": Control.MOUSE_FILTER_IGNORE
		}
	)
	callout_lane.size_flags_stretch_ratio = 0.45
	callout_lane.item_rect_changed.connect(_overlay.queue_redraw)
	var row_children: Array = []
	if mirror:
		row_children = [callout_lane, subtitle_strip, names]
		if way_badge != null:
			row_children.append(way_badge)
		if realm_crest != null:
			row_children.append(realm_crest)
	else:
		if realm_crest != null:
			row_children.append(realm_crest)
		if way_badge != null:
			row_children.append(way_badge)
		row_children.append_array([names, subtitle_strip, callout_lane])
	for child in row_children:
		name_row.add_child(child)
	col.callout_lane = callout_lane
	col.portrait_wrap = portrait_wrap
	col.portrait = portrait
	col.ring_overlay = ring_overlay
	col.portrait_info = p_info
	col.portrait_phase = int(p_info.get("phase", 1))
	col.name_lbl = nm
	col.subtitle_lbl = subtitle_lbl
	col.unit_info = unit_info
	col.unit_scrim = unit_scrim
	var dossier_tip := func(_at: Vector2) -> Dictionary: return _sheet_tip(side, info)
	TooltipLayer.set_tip(portrait_wrap, dossier_tip)
	TooltipLayer.set_tip(nm, dossier_tip)

	# Row 2a: Wide, clear fighting-game Health bar
	var bc: Dictionary = _cfg.get("bar_colors", {})
	col.hp = _bar(
		unit_info,
		_tr("ui.fight.health_2"),
		str(bc.get("health", "#C04040")),
		mirror,
		_tr("ui.fight.health_at_0_this_side_is_down")
	)
	col.hp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.hp.custom_minimum_size = Vector2(0, hp_h)
	col.hp.lag_enabled = true
	col.hp.lag_hold_sec = float(_cfg.get("hp_lag_hold_ms", 150)) / 1000.0
	col.hp.lag_drain_sec = float(_cfg.get("hp_lag_drain_ms", 600)) / 1000.0
	col.hp.item_rect_changed.connect(_overlay.queue_redraw)
	col.hp.item_rect_changed.connect(_float_overlay.queue_redraw)
	col.hp_bar = col.hp

	# Row 2a2: Parallel Indigo Soul Integrity Bar (E16 — visible only when Soul arts or Soul bar damage exist)
	var soul_bar_ctl := _bar(
		unit_info,
		FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.soul_bar", "Soul"),
		"#" + FightHudTelegraphs.COL_INDIGO_SOUL.to_html(false),
		mirror,
		FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.soul_integrity_summary", "Parallel Soul track; Broken and threshold checks read min(HP%, Soul%).")
	)
	soul_bar_ctl.name = "SoulIntegrityBar" + side
	soul_bar_ctl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	soul_bar_ctl.custom_minimum_size = Vector2(0, 13 if short else 16)
	soul_bar_ctl.add_theme_color_override(&"text", QI_TEXT)
	soul_bar_ctl.visible = false
	col.soul = soul_bar_ctl
	col.soul_bar = soul_bar_ctl

	# Row 2b: Compact Qi + Shield sub-bars side-by-side (zero height jump when shields appear/disappear)
	var sub_bars_row := _W.hbox(unit_info, 4, "SubBarsRow")
	sub_bars_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.sub_bars_row = sub_bars_row

	col.qi = _bar(
		sub_bars_row,
		_tr("ui.char.vital_short.linh_luc"),
		str(bc.get("qi", "#1F5498")),
		mirror,
		_tr("ui.fight.linh_luc_pays_for_arts_and_wards_the_hatched")
	)
	col.qi.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.qi.size_flags_stretch_ratio = 1.15
	col.qi.custom_minimum_size = Vector2(0, sub_h)
	col.qi.add_theme_color_override(&"text", QI_TEXT)
	col.qi_bar = col.qi

	var shield_row := _W.hbox(sub_bars_row, 4, "ShieldBarsRow")
	shield_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shield_row.size_flags_stretch_ratio = 0.85
	var body: float = float(info.get("body_shield", 0.0))
	var ward_total: float = 0.0
	for sh in Array(info.get("shields", [])):
		if not bool(sh.get("body", false)):
			ward_total += float(sh.get("size", 0.0))
	var both_shields: bool = body > 0.0 and ward_total > 0.0
	var body_col: Color = Color.from_string(str(bc.get("body", "#735022")), Color("#735022"))
	if FightStatBar.relative_luminance(body_col) > 0.16:
		body_col = body_col.darkened(0.34)
	var body_bar := _bar(
		shield_row,
		_tr("ui.fight.body" if both_shields else "ui.fight.body_shield"),
		"#" + body_col.to_html(false),
		mirror,
		_tr("ui.fight.the_body_shield_sits_over_health_chaos_and_s")
	)
	body_bar.add_theme_color_override(&"text", QI_TEXT)
	var ward_bar := _bar(
		shield_row,
		_tr("ui.fight.ward" if both_shields else "ui.fight.ward_shield"),
		str(bc.get("ward", "#7AB8D8")),
		mirror,
		_tr("ui.fight.ward_shields_in_slot_order_their_soaking_is")
	)
	ward_bar.add_theme_color_override(&"text", QI_TEXT)
	ward_bar.hatched = true
	for sb_s in [
		[body_bar, "BodyShieldBar", body > 0.0, body * float(_pb.max_hp[side])],
		[ward_bar, "WardShieldBar", ward_total > 0.0, ward_total]
	]:
		var b_i: FightStatBar = sb_s[0]
		b_i.name = sb_s[1]
		b_i.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b_i.custom_minimum_size = Vector2(0, sub_h)
		b_i.note = "" if (both_shields or short) else _tr("ui.fight.start")
		b_i.visible = sb_s[2]
		if sb_s[2]:
			b_i.set_reading(float(sb_s[3]), float(sb_s[3]))
	if mirror:
		shield_row.move_child(ward_bar, 0)
		sub_bars_row.move_child(shield_row, 0)
	shield_row.visible = body_bar.visible or ward_bar.visible
	col.body = body_bar
	col.ward = ward_bar
	col.ward_bar = ward_bar
	col.shield_row = shield_row

	# Row 2c: Compact Tier 4 Live Combat Telegraph Strip (E14/E15/E16; 0 px height when empty, clipped for 720p safety)
	var telegraph_row := HFlowContainer.new()
	telegraph_row.name = "TelegraphStrip" + side
	telegraph_row.alignment = FlowContainer.ALIGNMENT_END if mirror else FlowContainer.ALIGNMENT_BEGIN
	telegraph_row.add_theme_constant_override("h_separation", 3 if short else 4)
	telegraph_row.add_theme_constant_override("v_separation", 2)
	telegraph_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	telegraph_row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	telegraph_row.clip_contents = true
	telegraph_row.custom_minimum_size = Vector2.ZERO
	telegraph_row.visible = false
	unit_info.add_child(telegraph_row)
	col.telegraph_row = telegraph_row
	col.stance_banner = null
	col.hud_telegraph_state = {}

	# Row 3: Compact wrapping Status Chips row (0 px height when empty so idle HUD stays sleek)
	var hud_status_row := HFlowContainer.new()
	hud_status_row.name = "HudStatusRow"
	hud_status_row.alignment = FlowContainer.ALIGNMENT_END if mirror else FlowContainer.ALIGNMENT_BEGIN
	hud_status_row.add_theme_constant_override("h_separation", 3)
	hud_status_row.add_theme_constant_override("v_separation", 2)
	hud_status_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_status_row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	hud_status_row.custom_minimum_size = Vector2.ZERO
	hud_status_row.visible = false
	unit_info.add_child(hud_status_row)
	col.status_row = hud_status_row

	vitals_host.add_child(unit_scrim)
	_layout_ward_barriers.call_deferred()

	# --- B. Bottom 2-Column Outer-Mirrored Build Engine Bay ---
	var dg: Dictionary = info.get("diagram", {})
	var share: float = float(dg.get("share", 1.0))
	var ftitle: String = (
		_tr(
			"ui.fight.formation",
			{
				"p0": str(dg.name),
				"p1": _tr("ui.fight.laid" if share >= 1.0 else "ui.fight.carried"),
				"p2": "%.0f" % (share * 100.0)
			}
		)
		if not dg.is_empty()
		else _tr("ui.fight.formation_plain_row")
	)
	var ftitle_compact: String = (
		"%s · %s · %.0f%%" % [_tr("ui.fight_card.formation"), str(dg.name), share * 100.0]
		if not dg.is_empty()
		else _tr("ui.fight.formation_plain_row")
	)
	var ftitle_shown: String = ftitle_compact if short else ftitle
	var ftitle_tip: String = (
		_tr("ui.fight.label_6", {"p0": str(dg.name), "p1": str(dg.get("name_vi", "")), "p2": str(dg.get("idea", ""))})
		if not dg.is_empty()
		else _tr("ui.fight.plain_slots_no_formation_set_no_rules_no_res")
	)
	col.form_title_full = ftitle
	col.form_title_compact = ftitle_compact
	col.slots = []
	col.board = null
	col.board_cb_overlay = null
	col.arts_section = null
	var spx: int = int(_cfg.get("slot_px", 48))
	var trays_host: VBoxContainer = null

	if _show_formation_diagram:
		box.add_theme_constant_override("separation", 4)
		var split := _W.hbox(box, 6 if short else 8, "BaySplit" + side)
		split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		split.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var form_pane := _W.vbox(null, 4, "FormationPane" + side)
		form_pane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		form_pane.size_flags_vertical = Control.SIZE_EXPAND_FILL
		form_pane.size_flags_stretch_ratio = 0.44 if short else 0.46
		form_pane.custom_minimum_size = Vector2(210.0 if short else 270.0, 0.0)
		var fh := _row_title(form_pane, ftitle_shown, mirror, &"WoodRowLabel", ftitle_tip)
		fh.name = "FormationTitle"
		_clip_formation_title(fh, ftitle, ftitle_tip)
		if short:
			fh.add_theme_font_size_override("font_size", 11)
		col.form_title = fh
		var board: FormationBoard = null
		var node_of_slot: Dictionary = {}
		if dg.is_empty() and not Array(info.arts).is_empty():
			var pn: Array = []
			for i in Array(info.arts).size():
				pn.append(
					{
						"n": i + 1,
						"polarity": "",
						"words": _tr("ui.fight.a_plain_slot_no_rule"),
						"pos": [i, 0],
						"open": true,
						"unlock": 1,
						"art": "",
						"art_name": "",
						"icon": "",
						"slot": i
					}
				)
			dg = {
				"plain": true,
				"name": _tr("ui.fight.plain_row"),
				"nodes": pn,
				"links": [],
				"figure":
				[{"shape": "poly", "points": [[-0.6, 0], [Array(info.arts).size() - 0.4, 0]], "closed": false}]
			}
		if not dg.is_empty():
			board = FormationBoard.new()
			board.name = "FormationBoard"
			board.draw_icons = false
			board.node_px = (
				maxf(34.0, float(_cfg.get("formation_node_px", 34.0)))
				if not short
				else maxf(21.0, float(_cfg.get("formation_node_px_short", 21.0)))
			)
			board.dim = 1.0 if share >= 1.0 else 0.78
			board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			board.size_flags_vertical = Control.SIZE_EXPAND_FILL
			board.custom_minimum_size = Vector2(0, 96 if short else 148)
			board.show_view(dg)
			var cb_overlay := Control.new()
			cb_overlay.name = "FormationCbOverlay"
			cb_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
			cb_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cb_overlay.draw.connect(_draw_formation_cb_overlay.bind(board, cb_overlay))
			board.add_child(cb_overlay)
			board.resized.connect(cb_overlay.queue_redraw)
			board.resized.connect(_overlay.queue_redraw)
			board.item_rect_changed.connect(_overlay.queue_redraw)
			form_pane.add_child(board)
			col.board = board
			col.board_cb_overlay = cb_overlay
			for nd in Array(dg.nodes):
				if int(nd.get("slot", -1)) >= 0:
					node_of_slot[int(nd.slot)] = int(nd.n)
		var arts_flow := _flow(form_pane, mirror)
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

		# 720p last-resort scroll safety guard around inner LowerTrays
		var trays_scroll := ScrollContainer.new()
		trays_scroll.name = "LowerTraysScroll"
		trays_scroll.clip_contents = true
		trays_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		trays_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		trays_scroll.size_flags_stretch_ratio = 0.56 if short else 0.54
		trays_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		trays_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		_W.style_scrollbar(trays_scroll.get_v_scroll_bar())
		trays_host = _W.vbox(trays_scroll, 4, "LowerTrays", true)
		trays_host.size_flags_vertical = Control.SIZE_FILL
		# Outer-edge mirroring: PlayerBay -> [FormationPaneA | LowerTraysScroll]; FoeBay -> [LowerTraysScroll | FormationPaneB]
		for pane in [trays_scroll, form_pane] if mirror else [form_pane, trays_scroll]:
			split.add_child(pane)
	else:
		box.add_theme_constant_override("separation", 2 if short else 4)
		var fh := _row_title(box, ftitle_shown, mirror, &"WoodRowLabel", ftitle_tip)
		fh.name = "FormationTitle"
		_clip_formation_title(fh, ftitle, ftitle_tip)
		if short:
			fh.add_theme_font_size_override("font_size", 11)
		col.form_title = fh
		var arts_flow: HFlowContainer = _slot_row(box, _tr("ui.fight.arts_2"), mirror, ftitle_tip, false, false, short, false, "badge_combat_jian")
		var section: PanelContainer = arts_flow.get_meta(&"rim") as PanelContainer
		section.name = "CombatArtsSection"
		section.size_flags_vertical = Control.SIZE_FILL
		col.arts_section = section
		var arts_arr: Array = Array(info.arts)
		if arts_arr.is_empty():
			arts_flow.add_child(_make_empty_slot(spx, _tr("ui.fight.no_combat_arts_equipped")))
		else:
			for i in arts_arr.size():
				var art: Dictionary = arts_arr[i]
				var slot := FightSlot.new()
				slot.set_px(spx)
				slot.frame = "art"
				slot.dark_plate = true
				slot.icon = _icon("arts/art_%s.png" % _file_id(str(art.id)))
				_wire_art_slot(slot, side, art, i)
				arts_flow.add_child(slot)
				col.slots.append(slot)
		# Collapsed 0 px ClassicModeSpacer directly above LowerTrays so DuelScrollPanel expands dynamically
		var spc := Control.new()
		spc.name = "ClassicModeSpacer"
		spc.custom_minimum_size = Vector2.ZERO
		_W.ctl(spc, {"sfv": Control.SIZE_FILL, "mf": Control.MOUSE_FILTER_IGNORE})
		box.add_child(spc)
		trays_host = _W.vbox(box, 2 if short else 4, "LowerTrays", true)
		trays_host.size_flags_vertical = Control.SIZE_FILL

	# Build LowerTrays: in Diagram: Off, combine TrayPair1 + TrayPair2 side-by-side across full bay width
	var p12_parent: Control = trays_host
	var compact_row1: HBoxContainer = null
	var tray_sep: int = 3 if short else 4
	if not _show_formation_diagram:
		compact_row1 = _W.hbox(trays_host, tray_sep, "CompactTraysRow1")
		compact_row1.custom_minimum_size.x = 0.0
		compact_row1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		compact_row1.size_flags_vertical = Control.SIZE_FILL
		p12_parent = compact_row1
	var pair1 := _W.hbox(p12_parent, tray_sep, "TrayPair1")
	pair1.custom_minimum_size.x = 0.0
	pair1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pair1.size_flags_vertical = Control.SIZE_FILL
	col.pair1 = pair1
	var compact_top_lbl: bool = short
	var wflow := _slot_row(
		pair1, _tr("ui.fight.wards"), mirror, _tr("ui.fight.ward_slots_up_down_and_broken_states_are_not"), false, compact_top_lbl, compact_top_lbl, false, "status_shield"
	)
	var ward_title_row: Variant = wflow.get_meta(&"title_row", null)
	var ward_title_lbl: Variant = wflow.get_meta(&"title_lbl", null)
	if ward_title_row is HBoxContainer and is_instance_valid(ward_title_row as HBoxContainer):
		var hdr_hbox: HBoxContainer = ward_title_row as HBoxContainer
		hdr_hbox.name = "WardTitleRow_" + side
		var stack_badge := PanelContainer.new()
		stack_badge.name = "WardStackBadge" + side
		stack_badge.visible = false
		stack_badge.mouse_filter = Control.MOUSE_FILTER_STOP
		stack_badge.add_theme_stylebox_override(&"panel", _W.sb(Color("#2D1F12", 0.94), Color("#D8B064"), 1, 4, 5, 1))
		var stack_badge_lbl := Label.new()
		stack_badge_lbl.name = "WardStackBadgeLbl" + side
		stack_badge_lbl.text = "×2"
		stack_badge_lbl.add_theme_font_size_override("font_size", 11)
		stack_badge_lbl.add_theme_color_override("font_color", Color("#F6DF9C"))
		stack_badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stack_badge.add_child(stack_badge_lbl)
		hdr_hbox.add_child(stack_badge)
		if mirror:
			hdr_hbox.move_child(stack_badge, 0)
		col.ward_stack_badge = stack_badge
		col.ward_stack_badge_lbl = stack_badge_lbl
	elif ward_title_lbl is Control and is_instance_valid(ward_title_lbl as Control):
		var wt_parent: Node = (ward_title_lbl as Control).get_parent()
		if wt_parent != null:
			var wt_idx: int = (ward_title_lbl as Control).get_index()
			var hdr_hbox := HBoxContainer.new()
			hdr_hbox.name = "WardTitleRow_" + side
			hdr_hbox.add_theme_constant_override("separation", 5)
			hdr_hbox.alignment = BoxContainer.ALIGNMENT_END if mirror else BoxContainer.ALIGNMENT_BEGIN
			hdr_hbox.mouse_filter = Control.MOUSE_FILTER_PASS
			wt_parent.remove_child(ward_title_lbl as Control)
			var stack_badge := PanelContainer.new()
			stack_badge.name = "WardStackBadge" + side
			stack_badge.visible = false
			stack_badge.mouse_filter = Control.MOUSE_FILTER_STOP
			stack_badge.add_theme_stylebox_override(&"panel", _W.sb(Color("#2D1F12", 0.94), Color("#D8B064"), 1, 4, 5, 1))
			var stack_badge_lbl := Label.new()
			stack_badge_lbl.name = "WardStackBadgeLbl" + side
			stack_badge_lbl.text = "×2"
			stack_badge_lbl.add_theme_font_size_override("font_size", 11)
			stack_badge_lbl.add_theme_color_override("font_color", Color("#F6DF9C"))
			stack_badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			stack_badge.add_child(stack_badge_lbl)
			if mirror:
				hdr_hbox.add_child(stack_badge)
				hdr_hbox.add_child(ward_title_lbl as Control)
			else:
				hdr_hbox.add_child(ward_title_lbl as Control)
				hdr_hbox.add_child(stack_badge)
			wt_parent.add_child(hdr_hbox)
			wt_parent.move_child(hdr_hbox, wt_idx)
			col.ward_stack_badge = stack_badge
			col.ward_stack_badge_lbl = stack_badge_lbl
	var wpx: int = mini(32, int(_cfg.get("ward_px", 40))) if short else int(_cfg.get("ward_px", 40))
	var wards: Array = Array(info.get("wards", []))
	var side_pb: Dictionary = _side_phu_bao(info)
	col.talisman_slots = {}
	col.phu_bao_slot = null
	col.ward_intent_badges = []
	var ward_tals: Array = []
	var item_tals: Array = []
	for raw_t in _side_talismans(info):
		if raw_t is Dictionary:
			var td: Dictionary = raw_t as Dictionary
			(ward_tals if str(td.get("template", td.get("id", ""))) == "kim_cuong" else item_tals).append(td)
	if wards.is_empty() and ward_tals.is_empty():
		wflow.add_child(_make_empty_slot(wpx, _tr("ui.fight.no_ward_in_this_slot")))
	for w in wards:
		var ws := FightSlot.new()
		ws.set_px(wpx)
		ws.frame = "ward"
		ws.dark_plate = true
		ws.icon = _ward_icon(w)
		var wi_cls: Dictionary = FightHudTelegraphs.classify_ward_intent(w, _loc(), _colourblind)
		var wi_corner := FightHudTelegraphs.WardIntentBadge.new()
		wi_corner.name = "WardIntentCorner"
		wi_corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wi_corner.configure_intent(str(wi_cls.get("glyph", "cast")), str(wi_cls.get("short_tag", "")), wi_cls.get("color", FightHudTelegraphs.COL_BRASS) as Color, short, true)
		wi_corner.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		wi_corner.offset_left = -wi_corner.custom_minimum_size.x
		wi_corner.offset_top = -wi_corner.custom_minimum_size.y
		wi_corner.offset_right = 0.0
		wi_corner.offset_bottom = 0.0
		wi_corner.set_meta(&"ward_dict", w)
		ws.add_child(wi_corner)
		col.ward_intent_badges.append(wi_corner)
		TooltipLayer.set_tip(
			ws,
			{
				"title": _pretty(str(w.get("id", ""))),
				"fact": "%s · %s · %s" % [_tr("ui.fight.ward"), _pretty(str(w.get("model", ""))), str(wi_cls.get("label", ""))],
				"summary": str(wi_cls.get("summary", "")),
				"lines":
				[
					"%s %s" % [_tr("ui.fight.cost"), HudReadouts.stones_text(float(w.get("cost", 0.0)))],
					"%s %s" % [_tr("ui.fight.drain"), HudReadouts.stones_text(float(w.get("drain", 0.0)))],
					(
						"%s %.1f\u00a0s · %s %.1f\u00a0s"
						% [_tr("ui.fight.cooldown"), float(w.get("cooldown", 0.0)), _tr("ui.fight.up"), float(w.get("up", 0.0))]
					),
					(
						"%s %s · %s %s"
						% [
							_tr("ui.fight.shield"),
							HudReadouts.stones_text(float(w.get("shield", 0.0))),
							_tr("ui.fight.block"),
							HudReadouts.stones_text(float(w.get("block", 0.0)))
						]
					)
				]
			}
		)
		wflow.add_child(ws)
	for wt in ward_tals:
		var ts := _make_talisman_slot(wt, wpx, side)
		wflow.add_child(ts)
		col.talisman_slots[str(wt.get("template", wt.get("id", "")))] = ts
	var iflow := _slot_row(
		pair1, _tr("ui.fight.items"), mirror, _tr("ui.fight.combat_talismans_and_phu_bao_carried_into_th"), false, compact_top_lbl, compact_top_lbl, false, "win_inventory"
	)
	if item_tals.is_empty() and side_pb.is_empty():
		for _i in int(_cfg.get("item_slots", 2)):
			iflow.add_child(_make_empty_slot(wpx, _tr("ui.fight.item_slot_no_combat_talismans_slotted")))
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
	var pair2 := _W.hbox(p12_parent, tray_sep, "TrayPair2")
	pair2.custom_minimum_size.x = 0.0
	pair2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pair2.size_flags_vertical = Control.SIZE_FILL
	col.pair2 = pair2
	col.buffs = _slot_row(
		pair2, _tr("ui.fight.buffs"), mirror, _tr("ui.fight.element_stacks_that_help_this_side_icon_and"), true, false, compact_top_lbl, false, "badge_star_dao"
	)
	col.buffs_rim = col.buffs.get_meta(&"rim")
	col.buffs_title = col.buffs.get_meta(&"title_lbl")
	col.debuffs = _slot_row(
		pair2, _tr("ui.fight.debuffs"), mirror, _tr("ui.fight.element_stacks_that_hurt_this_side_icon_and"), true, false, compact_top_lbl, false, "status_warn"
	)
	col.debuffs_rim = col.debuffs.get_meta(&"rim")
	col.debuffs_title = col.debuffs.get_meta(&"title_lbl")
	if mirror and pair2.get_child_count() >= 2:
		pair2.move_child(pair2.get_child(1), 0)
	if compact_row1 != null and mirror and compact_row1.get_child_count() >= 2:
		compact_row1.move_child(pair2, 0)
	var pair3 := _W.hbox(trays_host, tray_sep, "TrayPair3")
	pair3.custom_minimum_size.x = 0.0
	pair3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pair3.size_flags_vertical = Control.SIZE_FILL
	col.pair3 = pair3
	col.status = _slot_row(
		pair3, _tr("ui.fight.status_2"), mirror, _tr("ui.fight.statuses_on_this_side_and_the_build_s_effect"), true, false, compact_top_lbl, compact_top_lbl and not _show_formation_diagram, "status_warn"
	)
	col.status_title = col.status.get_meta(&"title_lbl")
	var nums := _W.hbox(pair3, 2 if short else 3, "KeyNumbers")
	nums.custom_minimum_size = Vector2.ZERO
	nums.size_flags_horizontal = Control.SIZE_EXPAND_FILL if short else Control.SIZE_FILL
	nums.size_flags_vertical = Control.SIZE_FILL
	if short:
		nums.size_flags_stretch_ratio = 1.35
	col.key_numbers = nums
	if mirror and pair3.get_child_count() >= 2:
		pair3.move_child(nums, 0)
	var sh: Dictionary = info.get("sheet", {})
	var tsb := _W.sb(TRAY_PLATE_BG, TRAY_PLATE_BORDER, 1, 3, 3 if short else 6, 3 if short else 4)
	var block_sym: String = "status_shield"
	for kv in [
		[_tr("ui.fight.ward"), _amount(float(sh.get("ward_pts", 0.0))), "status_shield"],
		[_tr("ui.fight.block_2"), "%.2f" % float(info.get("block", 0.0)), block_sym],
		[_tr("ui.fight.evade"), "%.0f%%" % (float(info.get("evade", 0.0)) * 100.0), "tp_khi_van"],
		[_tr("ui.fight.crit"), "%.0f%%" % (float(info.get("crit", 0.0)) * 100.0), "badge_combat_jian"]
	]:
		var tp := _W.panel(nums, tsb)
		_W.ctl(tp, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_FILL, "min": Vector2.ZERO if short else Vector2(68, 0)})
		var tv := _W.vbox(tp, 1 if short else 2)
		tv.alignment = BoxContainer.ALIGNMENT_CENTER
		var ktex: Texture2D = UiSymbols.tex(str(kv[2]), _colourblind)
		if short:
			if ktex != null:
				var ktr := _W.tex_rect(tv, ktex, Vector2(12, 12), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
				ktr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
				ktr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				ktr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_W.ctl(
				_W.lbl(tv, str(kv[0]), 11, TRAY_HEADER_GILT, false, &"RowLabel"),
				{"halign": HORIZONTAL_ALIGNMENT_CENTER}
			)
		else:
			var hdr_h := _W.hbox(tv, 3)
			hdr_h.alignment = BoxContainer.ALIGNMENT_CENTER
			if ktex != null:
				var ktr := _W.tex_rect(hdr_h, ktex, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
				ktr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				ktr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_W.ctl(
				_W.lbl(hdr_h, str(kv[0]), 12, TRAY_HEADER_GILT, false, &"RowLabel"),
				{"halign": HORIZONTAL_ALIGNMENT_CENTER}
			)
		_W.ctl(_W.lbl(tv, str(kv[1]), 13 if short else 14, TRAY_VALUE_BONE), {"halign": HORIZONTAL_ALIGNMENT_CENTER})
	_build_companion_strip(side, col, trays_host, info, mirror)
	_apply_colourblind_styles()


func _build_sidekick_emblems(
	side: String, anchor: VBoxContainer, info: Dictionary, mirror: bool, short: bool
) -> void:
	_W.clear(anchor)
	var comps: Array = Array(info.get("companions", []))
	if comps.is_empty():
		anchor.visible = false
		anchor.custom_minimum_size = Vector2.ZERO
		anchor.size = Vector2.ZERO
		return
	anchor.visible = true
	var epx: int = 28 if short else 36
	var row := _W.hbox(anchor, 4, "SidekickRow_" + side)
	row.alignment = BoxContainer.ALIGNMENT_END if mirror else BoxContainer.ALIGNMENT_BEGIN
	for i in mini(3, comps.size()):
		var cd: Dictionary = comps[i] as Dictionary
		var cid: String = str(cd.get("id", cd.get("comp_id", "")))
		var cname: String = str(cd.get("name", cid if cid != "" else _tr("ui.fight.companion")))
		var cnt: int = int(cd.get("count", 0))
		var emb := _W.panel(row, _W.sb(Color("#1C130E"), DUEL_SCROLL_RIM, 1, 3, 1, 1), "SidekickEmblem_%s_%d" % [side, i])
		emb.custom_minimum_size = Vector2(epx, epx)
		emb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		emb.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		emb.clip_contents = true
		emb.focus_mode = Control.FOCUS_ALL
		emb.mouse_filter = Control.MOUSE_FILTER_STOP
		emb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		emb.accessibility_name = "%s: %s" % [_tr("ui.fight.sidekick_emblems"), cname]
		var tex: Texture2D = _companion_icon(cd)
		if tex != null:
			var tr_ic := TextureRect.new()
			tr_ic.name = "SidekickArt"
			tr_ic.texture = Illustrated.top_crop_square(tex)
			tr_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr_ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			tr_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			emb.add_child(tr_ic)
		else:
			var init_lbl := _W.lbl(emb, cname.left(2), 11, Color("#E8D9B5"))
			init_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			init_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			init_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if cnt > 1:
			var badge_holder := Control.new()
			badge_holder.set_anchors_preset(Control.PRESET_FULL_RECT)
			badge_holder.custom_minimum_size = Vector2.ZERO
			badge_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
			emb.add_child(badge_holder)
			var cnt_plate := _W.panel(badge_holder, _W.sb(Color("#140C08", 0.94), Color("#C9A25A"), 1, 2, 2, 0))
			cnt_plate.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
			cnt_plate.grow_horizontal = Control.GROW_DIRECTION_BEGIN
			cnt_plate.grow_vertical = Control.GROW_DIRECTION_BEGIN
			cnt_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_W.lbl(cnt_plate, "×%d" % cnt, 9 if short else 10, Color("#FFF2D0"))
		var tip_lines: Array = [
			"%s · %s" % [_t_dyn(str(cd.get("kind", "companion")).capitalize()), _type_name(str(cd.get("dtype", "phys")))],
			_tr("ui.fight.interval_s", {"p0": "%.1f" % float(cd.get("interval", cd.get("cd", 2.0)))}),
		]
		if cnt > 0:
			tip_lines.append(_tr("ui.fight.deployed", {"p0": cnt}))
		TooltipLayer.set_tip(emb, {"title": cname, "fact": _tr("ui.fight.sidekick_emblems"), "lines": tip_lines})
		if cid != "":
			TooltipLayer.set_clickable(emb, true)
			var sd: String = side
			emb.gui_input.connect(
				func(ev: InputEvent):
					if (
						ev is InputEventMouseButton
						and ev.pressed
						and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
					):
						toggle_art_filter(sd, cid, cname)
						emb.accept_event()
			)
	if comps.size() > 3:
		var extra: int = comps.size() - 3
		var pip := _W.panel(row, _W.sb(Color("#2A1A12"), DUEL_SCROLL_RIM, 1, 2, 3, 1), "SidekickOverflow_" + side)
		pip.custom_minimum_size = Vector2(epx, epx)
		var pl := _W.lbl(pip, "+%d" % extra, 11, Color("#E8D9B5"))
		pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var extra_lines: Array = []
		for j in range(3, comps.size()):
			var ec: Dictionary = comps[j] as Dictionary
			var ename: String = str(ec.get("name", ec.get("id", "Companion")))
			var ecnt: int = int(ec.get("count", 0))
			extra_lines.append(("%s ×%d" % [ename, ecnt]) if ecnt > 1 else ename)
		TooltipLayer.set_tip(pip, {"title": _tr("ui.fight.more_companions", {"p0": extra}), "lines": extra_lines})


func _make_empty_slot(px: int, tip: String) -> FightSlot:
	var s := FightSlot.new()
	s.set_px(px)
	s.frame = "empty"
	s.dark_plate = true
	TooltipLayer.set_tip(s, tip)
	return s


## Extracts structured [{id, val}] element emblem chips from `info.roots_list` or a raw roots string.
static func _extract_root_emblems(info: Dictionary, roots_s: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen: Dictionary = {}
	var rlist: Array = Array(info.get("roots_list", []))
	for raw_r in rlist:
		if not (raw_r is Dictionary):
			continue
		var rd: Dictionary = raw_r as Dictionary
		var eid: String = str(rd.get("id", "")).strip_edges().to_lower()
		if eid == "" or seen.has(eid) or UiSymbols.path("elem:" + eid) == "":
			continue
		seen[eid] = true
		var pur: float = float(rd.get("purity", -1.0))
		var val_s: String = ("%d" % roundi(pur)) if pur >= 0.0 else str(rd.get("label", ""))
		out.append({"id": eid, "val": val_s})
	if not out.is_empty():
		return out
	if roots_s == "":
		return out
	const ROOT_PATTERNS := [
		["hon_don", ["hỗn độn", "hon don", "chaos"]],
		["hu_khong", ["hư không", "hu khong", "void"]],
		["kim", ["kim", "metal"]],
		["moc", ["mộc", "moc", "wood"]],
		["thuy", ["thủy", "thuy", "water"]],
		["hoa", ["hỏa", "hoa", "fire"]],
		["tho", ["thổ", "tho", "earth"]],
		["bang", ["băng", "bang", "ice"]],
		["loi", ["lôi", "loi", "thunder", "lightning"]],
		["phong", ["phong", "wind"]],
		["quang", ["quang", "light"]],
		["am", ["ám", "darkness", "dark"]],
		["huyet", ["huyết", "huyet", "blood"]],
	]
	var chunks: PackedStringArray = roots_s.replace("·", ",").replace(";", ",").split(",")
	for raw_ch in chunks:
		var seg: String = raw_ch.strip_edges()
		if seg == "":
			continue
		var colon_i: int = seg.find(":")
		if colon_i >= 0:
			seg = seg.substr(colon_i + 1).strip_edges()
		var low: String = seg.to_lower()
		var matched_id: String = ""
		for pair in ROOT_PATTERNS:
			for kw in Array(pair[1]):
				if low.contains(str(kw)):
					matched_id = str(pair[0])
					break
			if matched_id != "":
				break
		if matched_id == "" or seen.has(matched_id) or UiSymbols.path("elem:" + matched_id) == "":
			continue
		seen[matched_id] = true
		var num_s: String = ""
		var cur_digits: String = ""
		for ci in seg.length():
			var code: int = seg.unicode_at(ci)
			if code >= 48 and code <= 57:
				cur_digits += seg.substr(ci, 1)
			elif cur_digits != "":
				num_s = cur_digits
				break
		if num_s == "" and cur_digits != "":
			num_s = cur_digits
		out.append({"id": matched_id, "val": num_s})
	return out


func _build_companion_strip(side: String, col: Dictionary, box: Control, info: Dictionary, mirror: bool) -> void:
	var comps: Array = Array(info.get("companions", []))
	var short: bool = _is_short_screen()
	var strip := _W.panel(
		box, _W.sb(TRAY_PLATE_BG, TRAY_PLATE_BORDER, 1, 3, 5 if short else 6, 3 if short else 4), "CompanionsStrip_" + side
	)
	strip.visible = not comps.is_empty()
	col.comp_strip = strip
	col.comp_tiles = []
	col.comp_overflow = null
	if comps.is_empty():
		return
	var row := _W.hflow(strip, 4, 4)
	row.alignment = FlowContainer.ALIGNMENT_END if mirror else FlowContainer.ALIGNMENT_BEGIN
	var hdr := _W.lbl(row, _tr("ui.fight.companions_2"), 11, TRAY_HEADER_GILT)
	hdr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for i in mini(4, comps.size()):
		var cd: Dictionary = comps[i] as Dictionary
		var cid: String = str(cd.get("id", cd.get("comp_id", "")))
		var tsb := _W.sb(Color("#1C130E"), Color("#6E5432"), 1, 3, 3 if short else 4, 2, 1, Color(0.0, 0.0, 0.0, 0.45))
		tsb.shadow_offset = Vector2(0, 1)
		tsb.content_margin_right = 5
		var tile := _W.panel(row, tsb, "CompanionTile_%s_%d" % [side, i])
		tile.focus_mode = Control.FOCUS_ALL
		tile.mouse_filter = Control.MOUSE_FILTER_STOP
		tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var trw := _W.hbox(tile, 4)
		var sock := _W.panel(trw, _W.sb(Color("#140C08"), DUEL_SCROLL_RIM, 1, 2, 1, 1), "CompanionArtSocket")
		sock.custom_minimum_size = Vector2(28, 28)
		sock.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		sock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sock.clip_contents = true
		sock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tex: Texture2D = _companion_icon(cd)
		if tex != null:
			var tr_ic := TextureRect.new()
			tr_ic.name = "CompanionArt"
			tr_ic.texture = Illustrated.top_crop_square(tex)
			tr_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr_ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			tr_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sock.add_child(tr_ic)
		else:
			var init_l := _W.lbl(sock, str(cd.get("name", "C")).left(2), 10, Color("#E8D9B5"))
			init_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			init_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			init_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tcol := _W.vbox(trw, 0)
		var cname: String = str(cd.get("name", cd.get("id", "Companion")))
		var cnt: int = int(cd.get("count", 0))
		_W.lbl(tcol, ("%s ×%d" % [cname, cnt]) if cnt > 1 else cname, 11, Color("#E8D9B5"))
		var cd_l := _W.lbl(
			tcol, "%.1fs" % float(cd.get("interval", cd.get("cd", 2.0))), 10, Color("#C9A25A"), false, &"", "CdLabel"
		)
		tile.set_meta(&"cd_label", cd_l)
		var tip_lines: Array = [
			(
				"%s · %s"
				% [_t_dyn(str(cd.get("kind", "companion")).capitalize()), _type_name(str(cd.get("dtype", "phys")))]
			),
			_tr("ui.fight.interval_s", {"p0": "%.1f" % (float(cd.get("interval", cd.get("cd", 2.0))))}),
		]
		if cnt > 0:
			tip_lines.append(_tr("ui.fight.deployed", {"p0": cnt}))
		if float(cd.get("dmg", 0.0)) > 0.0:
			tip_lines.append(_tr("ui.fight.base_strike", {"p0": _amount(float(cd.get("dmg", 0.0)))}))
		TooltipLayer.set_tip(
			tile, {"title": cname, "fact": str(cd.get("role", _tr("ui.fight.companion"))), "lines": tip_lines}
		)
		if cid != "":
			TooltipLayer.set_clickable(tile, true)
			var sd: String = side
			tile.gui_input.connect(
				func(ev: InputEvent):
					if (
						ev is InputEventMouseButton
						and ev.pressed
						and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
					):
						toggle_art_filter(sd, cid, cname)
						tile.accept_event()
			)
		col.comp_tiles.append(tile)
	if comps.size() > 4:
		var extra: int = comps.size() - 4
		var ov := _W.panel(row, _W.sb(Color("#2A1A12"), Color("#C9A25A"), 1, 3, 6, 3), "CompanionOverflow_" + side)
		ov.custom_minimum_size = Vector2(32, 32)
		var ol := _W.lbl(ov, "+%d" % extra, 12, Color("#E8D9B5"))
		ol.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ol.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var extra_lines: Array = []
		for j in range(4, comps.size()):
			var ec: Dictionary = comps[j] as Dictionary
			var ename: String = str(ec.get("name", ec.get("id", "Companion")))
			var ecnt: int = int(ec.get("count", 0))
			extra_lines.append(("%s ×%d" % [ename, ecnt]) if ecnt > 1 else ename)
		TooltipLayer.set_tip(ov, {"title": _tr("ui.fight.more_companions", {"p0": extra}), "lines": extra_lines})
		col.comp_overflow = ov


func _resolve_fighter_realm_index(info: Dictionary) -> int:
	return UiSymbols.realm_index_of(info)


## Builds a styled Duel Scroll vertical bust portrait frame for [param side], accented with a realm portrait frame
## and a 2 px side-coloured underline that survives realm-frame attachment cleanly.
func _make_portrait_frame(
	side: String, tex: Texture2D, psz: Vector2, fallback_name: String, realm_index: int = -1
) -> PanelContainer:
	var portrait: PanelContainer = Illustrated.portrait_frame(tex, psz, fallback_name, _loc())
	portrait.set_anchors_preset(Control.PRESET_FULL_RECT)
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for pc in portrait.get_children():
		if pc is Control:
			(pc as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	Illustrated.attach_realm_portrait_frame(portrait, realm_index)
	var side_layer := Control.new()
	side_layer.name = "PortraitSideAccentBadge"
	side_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side_layer.custom_minimum_size = Vector2.ZERO
	side_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	portrait.add_child(side_layer)
	var side_bar := ColorRect.new()
	side_bar.name = "PortraitSideAccent"
	side_bar.color = DUEL_SCROLL_RIM.lerp(_side_colour(side), 0.65)
	side_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side_bar.anchor_left = 0.08
	side_bar.anchor_right = 0.92
	side_bar.anchor_top = 1.0
	side_bar.anchor_bottom = 1.0
	side_bar.offset_top = -2.0
	side_bar.offset_bottom = 0.0
	side_layer.add_child(side_bar)
	return portrait


static func _make_hud_realm_medallion(realm_tex: Texture2D, px: float = 24.0) -> Control:
	var sz: float = maxf(px, 18.0)
	var root := Control.new()
	root.name = "FighterRealmSocket"
	root.custom_minimum_size = Vector2(sz, sz)
	root.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	root.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inset_px: float = 0.0
	var sock_tex: Texture2D = UiSymbols.ornament_tex("crest_socket_realm", true)
	if sock_tex != null:
		var sock := _W.tex_rect(
			root, sock_tex, Vector2.ZERO, TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "FighterRealmSocketRim"
		)
		sock.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		sock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inset_px = roundf(sz * 0.16)
	var crest := _W.tex_rect(
		root, realm_tex, Vector2.ZERO, TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "FighterRealmCrest"
	)
	crest.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	crest.offset_left = inset_px
	crest.offset_top = inset_px
	crest.offset_right = -inset_px
	crest.offset_bottom = -inset_px
	crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return root


static func _resolve_side_primary_way(info: Dictionary) -> Dictionary:
	for k in ["primary_way", "dao_way", "way", "school_way"]:
		var raw: Variant = info.get(k, null)
		if raw is Dictionary and not (raw as Dictionary).is_empty():
			return raw as Dictionary
		if raw is String and str(raw).strip_edges() != "":
			return {"id": str(raw).strip_edges()}
	for arr_k in ["dao_ways", "ways"]:
		var raw_arr: Variant = info.get(arr_k, null)
		if raw_arr is Array:
			for entry in raw_arr as Array:
				if entry is Dictionary and not (entry as Dictionary).is_empty():
					return entry as Dictionary
				if entry is String and str(entry).strip_edges() != "":
					return {"id": str(entry).strip_edges()}
	return {}


## Swaps a Heavenly Tribulation boss portrait between Phase 1 (stormy-sky vortex, HP > 50%) and Phase 2
## (manifested avatar, HP <= 50%) during playback and timeline scrubbing, preserving z-order behind overlays.
func _sync_tribulation_portrait_phase(side: String, hp_cur: float, hp_max: float, animate: bool) -> void:
	if not _cols.has(side):
		return
	var col: Dictionary = _cols[side]
	var p_info_v: Variant = col.get("portrait_info", {})
	if not (p_info_v is Dictionary):
		return
	var p_info: Dictionary = p_info_v as Dictionary
	var boss_id: String = str(p_info.get("tribulation", ""))
	if boss_id == "":
		return
	var min_phase: int = clampi(int(p_info.get("min_phase", 1)), 1, 2)
	var want_phase: int = 2 if (min_phase >= 2 or (hp_max > 0.0 and (hp_cur / hp_max) <= 0.50)) else 1
	var prev_phase: int = int(col.get("portrait_phase", 1))
	if want_phase == prev_phase:
		return
	col.portrait_phase = want_phase
	p_info["phase"] = want_phase
	var info_side: Dictionary = {}
	if _fight.has("a") and side == "A" and _fight.a is Dictionary:
		info_side = _fight.a
	elif _fight.has("b") and side == "B" and _fight.b is Dictionary:
		info_side = _fight.b
	var boss_name: String = str(info_side.get("name", ""))
	if _vfx_layer != null:
		_vfx_layer.set_tribulation_boss_theme(side, boss_id, want_phase)
	var new_tex: Texture2D = PortraitPicker.tribulation_texture(boss_id, want_phase)
	var wrap: Control = col.get("portrait_wrap", null) as Control
	if new_tex != null and wrap != null and is_instance_valid(wrap):
		var psz: Vector2 = (
			wrap.custom_minimum_size
			if (wrap.custom_minimum_size.x > 0.0 and wrap.custom_minimum_size.y > 0.0)
			else _portrait_size()
		)
		var new_frame: PanelContainer = _make_portrait_frame(
			side, new_tex, psz, boss_name, _resolve_fighter_realm_index(info_side)
		)
		var old_frame: Variant = col.get("portrait", null)
		if old_frame is Control and is_instance_valid(old_frame as Control):
			if (old_frame as Control).get_parent() == wrap:
				wrap.remove_child(old_frame as Control)
			(old_frame as Control).queue_free()
		wrap.add_child(new_frame)
		wrap.move_child(new_frame, 0)
		col.portrait = new_frame
	var ov: Control = col.get("ring_overlay", null) as Control
	if ov != null and is_instance_valid(ov):
		ov.queue_redraw()
	var prev_tw: Variant = col.get("_phase_tween", null)
	if prev_tw is Tween and (prev_tw as Tween).is_valid():
		(prev_tw as Tween).kill()
	col.erase("_phase_tween")
	if animate and prev_phase == 1 and want_phase == 2:
		var theme_core: Color = Color("#FFE8A6")
		if _vfx_layer != null:
			var th: Dictionary = _vfx_layer.tribulation_boss_theme(boss_id)
			if th.has("core") and th["core"] is Color:
				theme_core = th["core"] as Color
			_vfx_layer.play_tribulation_phase2_awakening(side, boss_id, boss_name)
		if _sfx_mixer != null:
			_sfx_mixer.play_tribulation_transition("trib_phase2_manifest")
		_update_duel_momentum(0.0, 0.0, true)
		emit_state_callout(side, "PHASE II · AWAKENED!", theme_core, true)
	if wrap != null and is_instance_valid(wrap):
		wrap.scale = Vector2.ONE
		wrap.modulate = Color.WHITE
		if animate and prev_phase == 1 and want_phase == 2 and not _effective_reduced_motion() and wrap.is_inside_tree():
			wrap.pivot_offset = wrap.size * 0.5
			var tw: Tween = wrap.create_tween()
			if tw != null:
				col["_phase_tween"] = tw
				tw.set_parallel(true)
				tw.tween_property(wrap, "scale", Vector2(1.08, 1.08), 0.10).from(Vector2.ONE).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				tw.tween_property(wrap, "modulate", Color(1.35, 1.25, 1.05, 1.0), 0.10).from(Color.WHITE)
				tw.chain().set_parallel(true)
				tw.tween_property(wrap, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
				tw.tween_property(wrap, "modulate", Color.WHITE, 0.15)


## Draws the Defeated crimson-lacquer stamp, Jade Composed Stillness Halo (`E15`), antique-brass hover glow, or Rosewood double focus ring around the portrait frame.
func _draw_portrait_ring(wrap: Control, ov: Control) -> void:
	if ov.size.x <= 2.0 or ov.size.y <= 2.0:
		return
	var outer_r := Rect2(Vector2(-1.5, -1.5), ov.size + Vector2(3.0, 3.0))
	var inner_r := Rect2(Vector2(1.0, 1.0), ov.size - Vector2(2.0, 2.0))
	if bool(wrap.get_meta(&"defeated_active", false)):
		ov.draw_rect(outer_r, Color(DEFEATED_BORDER, 0.85), false, 2.5)
		ov.draw_rect(inner_r, Color("#1E1210", 0.90), false, 1.5)
	elif bool(wrap.get_meta(&"composed_active", false)):
		var jade: Color = FightHudTelegraphs.COL_JADE_CB if _colourblind else FightHudTelegraphs.COL_JADE
		# Smooth outer radial jade Stillness Halo framing the portrait (draw_center = false -> 100% unobstructed face)
		for ring_spec in [
			[7.5, 4, 11, 0.16],
			[4.5, 3, 9, 0.34],
			[2.0, 2, 6, 0.92],
		]:
			var hsb := StyleBoxFlat.new()
			hsb.draw_center = false
			hsb.border_color = Color(jade, float(ring_spec[3]))
			hsb.set_border_width_all(int(ring_spec[1]))
			hsb.set_corner_radius_all(int(ring_spec[2]))
			ov.draw_style_box(hsb, outer_r.grow(float(ring_spec[0])))
		# Subtle jade cardinal breath ticks at the 4 midpoints of the halo frame
		var mid_x: float = ov.size.x * 0.5
		var mid_y: float = ov.size.y * 0.5
		for pt in [
			Vector2(outer_r.position.x - 4.0, mid_y),
			Vector2(outer_r.end.x + 4.0, mid_y),
			Vector2(mid_x, outer_r.end.y + 4.0),
		]:
			ov.draw_circle(pt, 2.6, jade.lightened(0.25))
		# Crisp top-center jade "COMPOSED" micro-crest
		var font: Font = ov.get_theme_default_font()
		if font != null:
			var ctxt: String = FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.composed_crest", "COMPOSED")
			var fs: int = 9 if _is_short_screen() else 10
			var tw: float = font.get_string_size(ctxt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var pw: float = tw + 12.0
			var ph: float = 15.0 if _is_short_screen() else 16.0
			var pr := Rect2(Vector2((ov.size.x - pw) * 0.5, -ph * 0.5 - 2.0), Vector2(pw, ph))
			ov.draw_rect(pr, Color("#0E1D18", 0.96))
			ov.draw_rect(pr, jade, false, 1.3)
			var ty: float = pr.position.y + (ph + font.get_ascent(fs) - font.get_descent(fs)) * 0.5
			ov.draw_string(font, Vector2(pr.position.x + 6.0, ty), ctxt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, jade.lightened(0.35))
	elif bool(wrap.get_meta(&"pressing_active", false)):
		var press_c: Color = FightHudTelegraphs.COL_PRESSING_CB if _colourblind else FightHudTelegraphs.COL_PRESSING
		for ring_spec_p in [
			[6.0, 3, 10, 0.18],
			[3.5, 2, 8, 0.36],
			[1.8, 2, 6, 0.90],
		]:
			var psb := StyleBoxFlat.new()
			psb.draw_center = false
			psb.border_color = Color(press_c, float(ring_spec_p[3]))
			psb.set_border_width_all(int(ring_spec_p[1]))
			psb.set_corner_radius_all(int(ring_spec_p[2]))
			ov.draw_style_box(psb, outer_r.grow(float(ring_spec_p[0])))
		var font_p: Font = ov.get_theme_default_font()
		if font_p != null:
			var ptxt: String = FightHudTelegraphs.tr_hud(_loc(), "ui.fight_hud.pressing_crest", "PRESSING")
			var fsp: int = 9 if _is_short_screen() else 10
			var twp: float = font_p.get_string_size(ptxt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsp).x
			var pwp: float = twp + 12.0
			var php: float = 15.0 if _is_short_screen() else 16.0
			var prp := Rect2(Vector2((ov.size.x - pwp) * 0.5, -php * 0.5 - 2.0), Vector2(pwp, php))
			ov.draw_rect(prp, Color("#24130A", 0.96))
			ov.draw_rect(prp, press_c, false, 1.3)
			var typ: float = prp.position.y + (php + font_p.get_ascent(fsp) - font_p.get_descent(fsp)) * 0.5
			ov.draw_string(font_p, Vector2(prp.position.x + 6.0, typ), ptxt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsp, press_c.lightened(0.35))
	if wrap.has_focus():
		ov.draw_rect(outer_r, RosewoodTheme.FOCUS_OUTER, false, 2.2)
		ov.draw_rect(inner_r, RosewoodTheme.FOCUS_INNER, false, 2.0)
	elif bool(wrap.get_meta(&"hover_portrait", false)) or bool(wrap.get_meta(&"hover_name", false)):
		ov.draw_rect(outer_r, Color("#F6E4BE", 0.55), false, 3.0)
		ov.draw_rect(inner_r, Color("#C9A25A", 0.95), false, 1.8)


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
		body_shield_val = (
			"%s (%.0f%%)" % [_amount(body_share * hp_max), body_share * 100.0]
			if hp_max > 0.0
			else ("%.0f%%" % (body_share * 100.0))
		)
	var dg: Dictionary = info.get("diagram", {})
	var form_label: String = _tr("ui.fight.plain_row")
	if not dg.is_empty() and not bool(dg.get("plain", false)):
		var share: float = float(dg.get("share", 1.0))
		form_label = (
			"%s · %s\u00a0%.0f\u00a0%%"
			% [
				str(dg.get("name", "")),
				_tr("ui.fight.laid") if share >= 1.0 else _tr("ui.fight.carried"),
				share * 100.0
			]
		)
	var lines: Array = [
		_tr("ui.fight.health_linh_luc").format(
			{"hp": "%s / %s" % [_amount(hp_cur), _amount(hp_max)], "qi": "%s / %s" % [_amount(qi_cur), _amount(qi_max)]}
		),
		_tr("ui.fight.ward_points_layer_drain").format(
			{
				"pts": _amount(float(sh.get("ward_pts", 0.0))),
				"layer": "%.2f" % float(sh.get("ward_layer", 1.0)),
				"drain": _amount(float(sh.get("drain", 0.0)))
			}
		),
		_tr("ui.fight.body_shield_of_health_block_points").format(
			{"share": "%.0f" % (body_share * 100.0), "block": _amount(float(info.get("block", 0.0)))}
		),
		_tr("ui.fight.crit_evade").format(
			{
				"crit": "%.0f" % (float(info.get("crit", 0.0)) * 100.0),
				"mult": "%.2f" % float(sh.get("crit_mult", 1.7)),
				"evade": "%.0f" % (float(info.get("evade", 0.0)) * 100.0)
			}
		)
	]
	var res: Dictionary = sh.get("resist", {})
	if not res.is_empty():
		var parts: PackedStringArray = []
		for k in res:
			parts.append("%s\u00a0%s" % [_type_name(str(k)), _amount(float(res[k]))])
		lines.append(_tr("ui.fight.resistance").format({"list": ", ".join(parts)}))
	else:
		lines.append(_tr("ui.fight.resistance_none_by_type"))
	lines.append(
		_tr("ui.fight.than_thuc_soul_resistance").format(
			{"ds": "%.2f" % float(sh.get("divine_sense", 1.0)), "soul": _amount(float(sh.get("soul_res", 0.0)))}
		)
	)
	var fact: String = "%s · %s" % [str(info.realm), str(info.get("roots", ""))]
	if str(sh.get("power", "")) != "":
		fact += " · " + str(sh.power)
	var col_tip: Dictionary = _cols.get(side, {})
	var tip_portrait: Dictionary = (
		(col_tip["portrait_info"] as Dictionary).duplicate()
		if (col_tip.has("portrait_info") and col_tip["portrait_info"] is Dictionary)
		else Dictionary(info.get("portrait", {})).duplicate()
	)
	var sect_name: String = str(info.get("sect_name", ""))
	var tele_st: Dictionary = col_tip.get("hud_telegraph_state", {}) as Dictionary
	var soul_t: Dictionary = tele_st.get("soul_track", {}) as Dictionary
	var ref_t: Dictionary = tele_st.get("death_refusal", {}) as Dictionary
	var modes_t: Dictionary = tele_st.get("modes", {}) as Dictionary
	var fc_payload: Dictionary = {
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
		"portrait": tip_portrait,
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
		"has_soul_bar": bool(soul_t.get("visible", false)),
		"soul_share": float(soul_t.get("soul_share", 1.0)),
		"soul_cur": float(soul_t.get("soul_cur", hp_max)),
		"soul_max": float(soul_t.get("soul_max", hp_max)),
		"parity_share": float(soul_t.get("parity_share", 1.0)),
		"death_refusal_state": int(ref_t.get("state", 0)),
		"death_refusal_source": str(ref_t.get("source", "")),
		"composed": bool(modes_t.get("composed", false)),
		"pressing": bool(modes_t.get("pressing", false)),
		"rhythm_state": str(modes_t.get("rhythm_state", "neutral")),
		"active_stances": Array(modes_t.get("stances", [])).duplicate(true),
		"bind_flame_mode": str(modes_t.get("bind_flame_mode", "")),
		"held_rest": bool(modes_t.get("held_rest", false)),
		"held_rest_dr_pct": int(modes_t.get("held_rest_dr_pct", 35)),
		"ward_intents": Array(tele_st.get("ward_intents", [])).duplicate(true),
	}
	if info.has("realm_index"):
		fc_payload["realm_index"] = int(info.get("realm_index", 0))
	var tip_way: Dictionary = _resolve_side_primary_way(info)
	if not tip_way.is_empty():
		fc_payload["primary_way"] = tip_way.duplicate(true)
	return {
		"id": "fighter:" + side,
		"title": str(info.name),
		"fact": fact,
		"summary": sect_name if sect_name != "" else _tr("ui.fight.rogue_cultivator"),
		"lines": lines,
		"fighter_card": fc_payload,
	}


func _art_tip(side: String, i: int) -> Dictionary:
	var info: Dictionary = _fight.a if side == "A" else _fight.b
	var art: Dictionary = info.arts[i]
	var a: Dictionary = _state.get("sides", {}).get(side, {}).get("arts", {}).get(str(art.id), {})
	var lines: Array = [
		(
			"%s\u00a0%d · %s\u00a0%s"
			% [
				_tr("ui.fight.fired"),
				int(a.get("count", 0)),
				_tr("ui.fight.damage_so_far"),
				HudReadouts.stones_text(float(a.get("dmg", 0.0)))
			]
		),
		"%s %.0f\u00a0%%" % [_tr("ui.fight.charged"), _pb.charge(side, str(art.id), _t) * 100.0]
	]
	if int(art.get("steps", 0)) > 0:
		lines.append("%s %d / %d" % [_tr("ui.fight.step"), int(a.get("step", 0)), int(art.steps)])
	if bool(a.get("empowered", false)):
		lines.append(_tr("ui.fight.empowered_for_its_next_firing"))
	var slot_arr: Array = Array(_cols.get(side, {}).get("slots", []))
	if i >= 0 and i < slot_arr.size() and slot_arr[i] is FightSlot:
		var hr_tag: String = str((slot_arr[i] as FightSlot).hold_reason)
		if hr_tag != "":
			lines.append(_tr_or("ui.fight_hud.slot_held_line", "Held: {reason}", {"reason": hr_tag}))
	var kind: String = _pretty(str(art.get("dtype", "phys")))
	if str(art.get("element", "")) != "":
		kind = "%s · %s" % [_pretty(str(art.element)), kind]
	if str(art.get("rule", "")) != "":
		lines.push_front(str(art.rule))
	var l: Loc = _loc()
	var art_lore: String = l.resolve_optional_data("combat_library", str(art.id), "lore") if l != null else ""
	var tip := {
		"id": "%s:%d" % [side, i],
		"title": _art_name(side, str(art.id)),
		"fact":
		(
			"%s %.1f\u00a0s · %s %s %s"
			% [
				_tr("ui.fight.cooldown"),
				float(art.cd),
				_tr("ui.fight.costs"),
				HudReadouts.stones_text(float(art.cost)),
				_tr("ui.fight.linh_luc")
			]
		),
		"summary": kind,
		"lines": lines
	}
	if art_lore != "":
		tip["lore"] = art_lore
	return tip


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


## FP-41 / UV-09: locks a formation header to one ellipsis-clipped line so both bays stay level, and puts the full
## title on the hover tooltip (title) above the formation's description (summary).
func _clip_formation_title(fh: Label, full_title: String, desc_tip: String) -> void:
	fh.autowrap_mode = TextServer.AUTOWRAP_OFF
	fh.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	fh.clip_text = true
	fh.max_lines_visible = 1
	fh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fh.custom_minimum_size.x = 0.0
	TooltipLayer.set_tip(fh, {"title": full_title, "summary": desc_tip})
	fh.accessibility_name = full_title


## One compact slot row as a carved dark-lacquer smoked-bronze combat plate (`#221610`, 1px `#8C6B38` antique-brass
## border, 3px corner radius) with warm gilt small-caps header and optional 14×14 inline symbol icon. When
## [param show_empty_label] is true, a muted high-contrast "none" label sits in the band wrapper OUTSIDE the HFlowContainer.
func _slot_row(
	box: Control,
	text: String,
	mirror: bool,
	tip: String,
	show_empty_label: bool = false,
	force_top_label: bool = false,
	tight_pad: bool = false,
	force_side_label: bool = false,
	icon_id: String = ""
) -> HFlowContainer:
	var line := _W.sb(Color.TRANSPARENT, TRAY_PLATE_BORDER, 1, 3, 1, 1)
	line.draw_center = false
	var rim := _W.panel(box, line, "", true)
	rim.custom_minimum_size.x = 0.0
	rim.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rim.size_flags_vertical = Control.SIZE_FILL
	var band := _W.panel(rim, _W.sb(TRAY_PLATE_BG, Color.TRANSPARENT, 0, 3, 4 if tight_pad else 6, 2 if tight_pad else 5))
	band.custom_minimum_size.x = 0.0
	band.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var compact: bool = _is_short_screen()
	var side_label: bool = force_side_label or (compact and not show_empty_label and not force_top_label)
	var inner: BoxContainer = HBoxContainer.new() if side_label else VBoxContainer.new()
	inner.add_theme_constant_override("separation", 6 if side_label else (1 if tight_pad else 2))
	band.add_child(inner)
	var title_tex: Texture2D = UiSymbols.tex(icon_id, _colourblind) if icon_id != "" else null
	var title_row: HBoxContainer = null
	var l: Label = null
	if title_tex != null:
		title_row = HBoxContainer.new()
		title_row.add_theme_constant_override("separation", 3 if tight_pad else 4)
		title_row.alignment = BoxContainer.ALIGNMENT_END if mirror else BoxContainer.ALIGNMENT_BEGIN
		title_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		title_row.mouse_filter = Control.MOUSE_FILTER_PASS
		inner.add_child(title_row)
		var tic_sz: Vector2 = Vector2(12, 12) if tight_pad else Vector2(14, 14)
		var tic := _W.tex_rect(title_row, title_tex, tic_sz, TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		tic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l = _row_title(title_row, text, mirror, &"RowLabel", tip)
		if mirror:
			title_row.move_child(l, 0)
		if side_label:
			title_row.custom_minimum_size.x = float(64 if force_side_label else _cfg.get("row_label_px", 82))
	else:
		l = _row_title(inner, text, mirror, &"RowLabel", tip)
		if side_label:
			l.custom_minimum_size.x = float(52 if force_side_label else _cfg.get("row_label_px", 76))
	l.add_theme_color_override("font_color", TRAY_HEADER_GILT)
	if side_label:
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if force_side_label:
			l.add_theme_font_size_override("font_size", 11)
	elif compact and (show_empty_label or force_top_label):
		l.add_theme_font_size_override("font_size", 11)
	var f: HFlowContainer = null
	var slot_holder: Control = null
	if show_empty_label:
		var wrap := _W.panel(inner, StyleBoxEmpty.new(), "", true)
		f = _flow(wrap, mirror)
		f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var csep: int = 4 if compact else 6
		f.add_theme_constant_override("h_separation", csep)
		f.add_theme_constant_override("v_separation", csep)
		f.custom_minimum_size = Vector2(0, float(_chip_px() + FightChip.COUNT_BAND_H))
		var empty_lbl := _W.lbl(wrap, "—", 13, TRAY_EMPTY_MUTED, false, &"", "EmptyTrayLabel")
		_W.ctl(
			empty_lbl,
			{
				"mf": Control.MOUSE_FILTER_IGNORE,
				"halign": HORIZONTAL_ALIGNMENT_RIGHT if mirror else HORIZONTAL_ALIGNMENT_LEFT,
				"valign": VERTICAL_ALIGNMENT_CENTER,
				"a11y": _tr("ui.fight.none")
			}
		)
		f.set_meta(&"empty_lbl", empty_lbl)
		slot_holder = wrap
	else:
		f = _flow(inner, mirror)
		f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot_holder = f
	f.set_meta(&"rim", rim)
	f.set_meta(&"title_lbl", l)
	if title_row != null:
		f.set_meta(&"title_row", title_row)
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
		var paren_idx: int = wid.find(" (")
		if paren_idx > 0:
			var base_slug: String = _file_id(wid.substr(0, paren_idx).strip_edges().replace(" ", "_"))
			candidates.append("wards/ward_%s.png" % base_slug)
	var model: String = str(w.get("model", "")).to_lower()
	if model.contains("shield"):
		candidates.append("wards/ward_shield.png")
	elif model.contains("resist"):
		candidates.append("wards/ward_resist.png")
	candidates.append("wards/ward_default.png")
	return _first_icon(candidates)


## Resolves a painted portrait or species icon texture for a Spirit Beast or Spirit Insect Swarm companion dict
## without ever falling back to neon-magenta [PlaceholderArt].
func _companion_icon(cd: Dictionary) -> Texture2D:
	for pk in ["portrait_path", "icon_path", "icon", "portrait", "family_portrait_path"]:
		var raw_p: String = str(cd.get(pk, "")).strip_edges()
		if raw_p != "":
			var explicit_tex: Texture2D = _icon(raw_p)
			if explicit_tex != null:
				return explicit_tex
	var cid: String = str(cd.get("id", cd.get("comp_id", ""))).strip_edges()
	var kind_s: String = str(cd.get("kind", "")).strip_edges().to_lower()
	var fam_s: String = str(cd.get("family_id", cd.get("family", ""))).strip_edges().to_lower()
	var sp_s: String = str(cd.get("species_id", cd.get("species", ""))).strip_edges().to_lower()
	var tags: Array = Array(cd.get("tags", []))
	var is_swarm: bool = (
		kind_s.contains("swarm")
		or kind_s.contains("insect")
		or kind_s.contains("colony")
		or fam_s.contains("insect")
		or fam_s.contains("swarm")
		or cid.to_lower().begins_with("colony:")
		or cid.to_lower().contains("insect")
		or cid.to_lower().contains("swarm")
		or tags.has("insect")
		or tags.has("swarm")
	)
	if is_swarm:
		var insect_candidates: Array[String] = []
		for raw_sid in [sp_s, cid.trim_prefix("colony:"), str(cd.get("key", ""))]:
			var s_clean: String = _file_id(raw_sid.strip_edges())
			if s_clean != "" and not insect_candidates.has(s_clean):
				insect_candidates.append(s_clean)
		for t in tags:
			var ts: String = _file_id(str(t).strip_edges())
			if ts != "" and not (ts in ["companion", "insect", "swarm"]) and not insect_candidates.has(ts):
				insect_candidates.append(ts)
		for sid in insect_candidates:
			var itex: Texture2D = _load_texture("res://assets/icons/insects/%s.png" % sid)
			if itex != null:
				return itex
		var swarm_fb: Texture2D = _load_texture("res://assets/icons/insects/thiet_khai.png")
		if swarm_fb != null:
			return swarm_fb
		return UiSymbols.tex("win_beasts", _colourblind)
	var beast_slugs: Array[String] = []
	for raw_bk in [
		str(cd.get("cast_key", "")),
		str(cd.get("key", "")),
		str(cd.get("codex_key", "")),
		sp_s,
		cid.trim_prefix("beast:"),
	]:
		var bk: String = _file_id(raw_bk.strip_edges())
		if bk != "" and not beast_slugs.has(bk):
			beast_slugs.append(bk)
	for bk in beast_slugs:
		var btex: Texture2D = _load_texture("res://assets/portraits/beasts/%s.webp" % bk)
		if btex != null:
			return btex
	var fam_slug: String = _file_id(fam_s)
	if fam_slug != "":
		var ftex: Texture2D = _load_texture("res://assets/portraits/beasts/family_%s.webp" % fam_slug)
		if ftex != null:
			return ftex
	var name_low: String = str(cd.get("name", "")).to_lower()
	for pair in [
		[["báo", "hổ", "lynx", "tiger"], "family_lynx_tiger"],
		[["hạc", "ưng", "crane", "raptor"], "family_crane_raptor"],
		[["điểu", "chim", "bird", "loan"], "family_spirit_bird"],
		[["lang", "khuyển", "wolf", "hound"], "family_wolf_hound"],
		[["mã", "ngựa", "steed", "horse"], "family_spirit_steed"],
		[["điêu", "thử", "sable", "marten"], "family_sable_marten"],
		[["ngưu", "quy", "cattle", "turtle", "ox"], "family_cattle_turtle"],
		[["thủy", "giao", "seal", "aquatic"], "family_seal_aquatic"],
	]:
		for kw in Array(pair[0]):
			if name_low.contains(str(kw)):
				var hinted_tex: Texture2D = _load_texture("res://assets/portraits/beasts/%s.webp" % str(pair[1]))
				if hinted_tex != null:
					return hinted_tex
	var beast_fb: Texture2D = _load_texture("res://assets/portraits/beasts/family_lynx_tiger.webp")
	if beast_fb != null:
		return beast_fb
	return UiSymbols.tex("win_beasts", _colourblind)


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
			overlay.draw_string(
				font,
				Vector2(bp.x - ms.x * 0.5, my),
				mark,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				pip_fs,
				Color(FormationBoard.PIP_INK, a)
			)


## Applies or clears red-green colourblind-safe Okabe-Ito accents across bars, formation nodes, buff/debuff bands, chips and headers.
func _apply_colourblind_styles() -> void:
	var bc: Dictionary = _cfg.get("bar_colors", {})
	_foe_realm.add_theme_color_override("font_color", _side_colour("B"))
	for side in ["A", "B"]:
		var col: Dictionary = _cols.get(side, {})
		if not col.has("hp"):
			continue
		for bspec in [
			["hp", CB_DEBUFF, "health", "#C04040"], ["ward", CB_WARD, "ward", "#7AB8D8"], ["qi", CB_QI, "qi", "#1F5498"]
		]:
			var bar: FightStatBar = col.get(bspec[0]) as FightStatBar
			if bar != null:
				bar.fill = (
					bspec[1] if _colourblind else Color.from_string(str(bc.get(bspec[2], bspec[3])), Color(bspec[3]))
				)
				bar.colourblind = _colourblind
				bar.queue_redraw()
		if col.get("soul") is FightStatBar:
			var sb_soul: FightStatBar = col.soul as FightStatBar
			sb_soul.fill = FightHudTelegraphs.COL_INDIGO_SOUL_CB if _colourblind else FightHudTelegraphs.COL_INDIGO_SOUL
			sb_soul.colourblind = _colourblind
			sb_soul.queue_redraw()
		if col.get("ring_overlay") is Control:
			(col.ring_overlay as Control).queue_redraw()
		if col.get("telegraph_row") is Control:
			(col.telegraph_row as Control).set_meta(&"telegraph_sig", "")
		for raw_wb in Array(col.get("ward_intent_badges", [])):
			if raw_wb is FightHudTelegraphs.WardIntentBadge and is_instance_valid(raw_wb):
				var wb_c: FightHudTelegraphs.WardIntentBadge = raw_wb as FightHudTelegraphs.WardIntentBadge
				var wd_m: Variant = wb_c.get_meta(&"ward_dict", null)
				if wd_m is Dictionary:
					var wi_r: Dictionary = FightHudTelegraphs.classify_ward_intent(wd_m as Dictionary, _loc(), _colourblind)
					wb_c.configure_intent(str(wi_r.get("glyph", "cast")), str(wi_r.get("short_tag", "")), wi_r.get("color", FightHudTelegraphs.COL_BRASS) as Color, _is_short_screen(), true)
		if col.has("name_lbl"):
			(col.name_lbl as Label).add_theme_color_override("font_color", _side_colour(side))
		if col.get("portrait") is PanelContainer:
			var psb: StyleBoxFlat = (col.portrait as PanelContainer).get_theme_stylebox(&"panel") as StyleBoxFlat
			if psb != null:
				var is_def_cb: bool = col.get("portrait_wrap") is Control and bool((col.portrait_wrap as Control).get_meta(&"defeated_active", false))
				psb.border_color = DEFEATED_BORDER if is_def_cb else DUEL_SCROLL_RIM.lerp(_side_colour(side), 0.25)
		for rspec in [
			["buffs_rim", "buffs_title", CB_BUFF, "ui.fight.buffs_2", "ui.fight.buffs"],
			["debuffs_rim", "debuffs_title", CB_DEBUFF, "ui.fight.debuffs_2", "ui.fight.debuffs"]
		]:
			if col.has(rspec[0]):
				var rsb: StyleBoxFlat = (col[rspec[0]] as PanelContainer).get_theme_stylebox(&"panel") as StyleBoxFlat
				if rsb != null:
					rsb.border_color = rspec[2] if _colourblind else TRAY_PLATE_BORDER
					rsb.set_border_width_all(2 if _colourblind else 1)
				var rlbl: Label = col[rspec[1]]
				rlbl.text = _tr(rspec[3]) if _colourblind else _tr(rspec[4])
				rlbl.add_theme_color_override("font_color", (rspec[2] as Color).lightened(0.30) if _colourblind else TRAY_HEADER_GILT)
		if col.has("down_pill"):
			var dsb: StyleBoxFlat = (col.down_pill as PanelContainer).get_theme_stylebox(&"panel") as StyleBoxFlat
			if dsb != null:
				dsb.bg_color = CB_DEBUFF.darkened(0.35) if _colourblind else DEFEATED_SEAL_BG
				dsb.border_color = DEFEATED_SEAL_RIM
		for k in ["board", "board_cb_overlay"]:
			if col.get(k) != null:
				(col[k] as Control).queue_redraw()
		for raw_s in Array(col.get("slots", [])):
			if raw_s is FightSlot:
				(raw_s as FightSlot).select_accent = _side_colour(side)
				(raw_s as FightSlot).queue_redraw()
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
	var names: Dictionary = {
		"phys": _tr("ui.fight.physical"),
		"fire": _tr("ui.fight.fire"),
		"cold": _tr("ui.fight.cold"),
		"lightning": _tr("ui.fight.lightning"),
		"force": _tr("ui.fight.force"),
		"chaos": _tr("ui.fight.chaos"),
		"soul": _tr("ui.fight.soul")
	}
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


## Styles a PlaybackStrip / FightPrep action button in unified carved rosewood & antique-brass chrome without
## overriding `&"focus"` so [RosewoodTheme]'s double focus ring is inherited cleanly.
func _style_playback_btn(b: Button, emphasis: bool = false, pad_x: float = 8.0) -> void:
	b.custom_minimum_size = Vector2(b.custom_minimum_size.x, 32.0)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bg: Color = Color("#3A2416") if emphasis else Color("#24160F")
	var rim: Color = Illustrated.BRASS if emphasis else Color("#8A6D3B")
	var norm := _W.sb(bg, rim, 1, 3, pad_x, 4.0)
	var hov := _W.sb_dup(norm, bg.lightened(0.10), Color("#E6C882"))
	var prs := _W.sb_dup(norm, Color("#1C110B"), Illustrated.BRASS)
	var dis := _W.sb_dup(norm, Color("#1D130D"), Color("#5A452A"))
	_W.apply_btn_styles(
		b,
		norm,
		hov,
		prs,
		dis,
		false,
		{
			"c": Color("#FFF4D8") if emphasis else Color("#E8D9B5"),
			"h": Color("#FFF9E8"),
			"f": Color("#FFF4D8") if emphasis else Color("#E8D9B5"),
			"p": Color("#F2DC9B"),
			"hp": Color("#FFF9E8"),
			"d": Color("#8E7E64"),
		},
		13
	)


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
	s.dark_plate = true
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
	(
		TooltipLayer
		. set_tip(
			s,
			{
				"title": "%s (T%d)" % [nm, int(td.get("tier", 0))],
				"fact": _tr("ui.fight.remaining_combat_talisman", {"p0": maxi(0, rem)}),
				"summary": str(td.get("summary", _tr("ui.fight.fires_automatically_when_its_guard_is_met_an"))),
			}
		)
	)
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
	s.dark_plate = true
	s.talisman_kind = "phu_bao"
	# 11 px tabular numeral ONLY on combat tile — NO `● ● ○` pips!
	s.corner_numeral = "%d/%d" % [maxi(0, chg), max_chg]
	s.unarmed = not armed
	s.exhausted = chg <= 0
	var risk_line: String = (
		_tr("ui.fight.gap_pb_windup_channel_spiritual_power_qi_cos_2", {"p0": gap})
		if gap >= 1
		else _tr("ui.fight.same_tier_seal_instant_activation_when_guard")
	)
	var state_str: String = (
		_tr("ui.fight.exhausted_0", {"p0": max_chg})
		if chg <= 0
		else (
			_tr("ui.fight.armed_2", {"p0": chg, "p1": max_chg})
			if armed
			else _tr("ui.fight.safe_unarmed", {"p0": chg, "p1": max_chg})
		)
	)
	s.accessibility_name = "%s, %s. %s" % [nm, state_str, risk_line]
	(
		TooltipLayer
		. set_tip(
			s,
			{
				"title": "%s · %d/%d" % [nm, maxi(0, chg), max_chg],
				"fact": state_str,
				"summary": risk_line,
			}
		)
	)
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
		elif (
			k == "pb_interrupt"
			or ((k == "talisman" or k == "art") and str(r.get("art", "")).to_lower().begins_with("pb"))
		):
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
		var seen_tal_instants: Dictionary = {}
		for r in Array(_state.get("log", [])):
			if str(r.get("side", "")) != side:
				continue
			var r_kind: String = str(r.get("kind", "")).to_lower()
			var raw_aid: String = str(r.get("art", "")).strip_edges()
			var is_tal_row: bool = (
				r_kind == "talisman"
				or r_kind == "tal_ward"
				or (r_kind == "art" and (raw_aid.begins_with("tal:") or raw_aid == "tal_ward"))
			)
			if not is_tal_row:
				continue
			var norm_tmpl: String = raw_aid
			if raw_aid.begins_with("tal:"):
				var tparts: PackedStringArray = raw_aid.split(":")
				if tparts.size() >= 2 and tparts[1].strip_edges() != "":
					norm_tmpl = tparts[1].strip_edges()
			elif raw_aid == "" and r_kind == "tal_ward":
				norm_tmpl = "kim_cuong"
			# Avoid double-counting when FightCore logs both LK_TAL_WARD and LK_ART for the same talisman cast.
			var inst_key: String = "%d|%s" % [int(r.get("t_ms", 0)), norm_tmpl]
			if seen_tal_instants.has(inst_key):
				continue
			seen_tal_instants[inst_key] = true
			fired_counts[norm_tmpl] = int(fired_counts.get(norm_tmpl, 0)) + 1
			if raw_aid != "" and raw_aid != norm_tmpl:
				fired_counts[raw_aid] = int(fired_counts.get(raw_aid, 0)) + 1
		for raw_t in _side_talismans(info):
			if not (raw_t is Dictionary):
				continue
			var td: Dictionary = raw_t as Dictionary
			var tmpl: String = str(td.get("template", td.get("id", "")))
			var slot: FightSlot = tslots.get(tmpl, null) as FightSlot
			if slot == null:
				continue
			var base_rem: int = int(run_rem.get(tmpl, td.get("remaining", td.get("uses", td.get("qty", 1)))))
			var fired_n: int = int(fired_counts.get(tmpl, 0))
			if fired_n == 0:
				var explicit_aid: String = str(td.get("art_id", "")).strip_edges()
				if explicit_aid != "":
					fired_n = int(fired_counts.get(explicit_aid, 0))
			var live_rem: int = maxi(0, base_rem - fired_n)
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
	if NON_FIRE_REASON_LABELS.has(code):
		return _tr("ui.fight.non_fire." + code)
	return _t_dyn(code)


func _render_talismans_used() -> void:
	var raw_usages: Variant = _fight.get("talisman_usages", [])
	var usages: Array = (
		raw_usages as Array
		if raw_usages is Array
		else (
			Array((raw_usages as Dictionary).get("A", []))
			if raw_usages is Dictionary and (raw_usages as Dictionary).get("A") is Array
			else []
		)
	)
	var raw_reasons: Variant = _fight.get("talisman_non_fire_reasons", [])
	var reasons_list: Array = []
	if raw_reasons is Array:
		for x in raw_reasons as Array:
			reasons_list.append(str(x))
	elif raw_reasons is Dictionary:
		var rd: Dictionary = raw_reasons as Dictionary
		if rd.get("A") is Array:
			for x in rd["A"] as Array:
				reasons_list.append(str(x))
		else:
			for rk in rd.keys():
				reasons_list.append("%s — %s" % [_pretty(str(rk)), _non_fire_reason_label(str(rd[rk]))])
	var raw_pb_used: Variant = _fight.get("phu_bao_charges_used", 0)
	var pb_used: int = int((raw_pb_used as Dictionary).get("A", 0)) if raw_pb_used is Dictionary else int(raw_pb_used)
	var raw_blood: Variant = _fight.get("blood_essence_hp_paid", 0.0)
	var blood_paid: float = (
		float((raw_blood as Dictionary).get("A", 0.0)) if raw_blood is Dictionary else float(raw_blood)
	)
	var pb_a: Dictionary = _side_phu_bao(_fight.get("a", {}))
	if (
		not ended()
		or (usages.is_empty() and reasons_list.is_empty() and pb_used <= 0 and blood_paid <= 0.0 and pb_a.is_empty())
	):
		_talismans_used_btn.visible = false
		_talismans_used_panel.visible = false
		return
	_talismans_used_btn.visible = true
	_talismans_used_btn.text = (
		_tr("ui.fight.talismans_used") if _talismans_used_open else _tr("ui.fight.talismans_used_3")
	)
	_talismans_used_panel.visible = _talismans_used_open
	if not _talismans_used_open:
		return
	_W.clear(_talismans_used_box)
	for raw_u in usages:
		if raw_u is Dictionary:
			var u: Dictionary = raw_u as Dictionary
			var kept: int = int(u.get("preserved", u.get("kept", 0)))
			_W.wlbl(
				_talismans_used_box,
				_tr(
					"ui.fight.talisman_fired_row",
					{
						"name": str(u.get("name", _pretty(str(u.get("template", "talisman"))))),
						"count": int(u.get("fired", u.get("count", 1))),
						"keep":
						(
							_tr("ui.fight.preserved_p_keep", {"p0": kept}).replace(" (p_keep)", "").replace("(p_keep)", "")
							if kept > 0
							else ""
						)
					}
				),
				12,
				Color("#F4E5C0")
			)
	if not pb_a.is_empty() or pb_used > 0:
		var max_c: int = maxi(1, int(pb_a.get("max_charges", 3)))
		var before_c: int = int(pb_a.get("start_charges", pb_a.get("charges", max_c)))
		var after_c: int = maxi(0, before_c - pb_used)
		_W.wlbl(
			_talismans_used_box,
			_tr("ui.fight.phu_bao_charges", {"p0": before_c, "p1": max_c, "p2": after_c, "p3": max_c}),
			12,
			Color("#D8CFC0")
		)
		if after_c <= 0 and pb_used > 0:
			_W.wlbl(
				_talismans_used_box,
				_tr("ui.fight.phu_bao_burned_to_ash_0_charges_remaining", {"p0": max_c}),
				12,
				BLOOD_ESSENCE_COLOR
			)
	if blood_paid > 0.0:
		_W.wlbl(
			_talismans_used_box,
			_tr("ui.fight.blood_essence_paid_hp_2", {"p0": HudReadouts.stones_text(blood_paid)}),
			12,
			BLOOD_ESSENCE_COLOR
		)
	for r_line in reasons_list:
		_W.wlbl(_talismans_used_box, "• %s" % _t_dyn(str(r_line)), 12, Color("#D8CFC0", 0.85))
